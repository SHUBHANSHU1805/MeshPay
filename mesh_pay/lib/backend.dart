import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:cryptography/cryptography.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api_client.dart';
import 'device_crypto.dart';
import 'nearby_mesh.dart';

final aes = AesGcm.with256bits();
final pbkdf = Pbkdf2(macAlgorithm: Hmac.sha256(), iterations: 120000, bits: 256);

// ───────────────────────── models ─────────────────────────
class Packet {
  final String tx;
  final List<int> iv, ct, mac;
  final int ttl; // dropped by 1 per hop (idea from the reference repo)
  final String memo;

  Packet(this.tx, this.iv, this.ct, this.mac, {this.ttl = 5, this.memo = ''});

  Map<String, dynamic> toJson() => {
        'type': 'PACKET',
        'tx': tx,
        'iv': iv,
        'ct': ct,
        'mac': mac,
        'ttl': ttl,
        'memo': memo,
      };

  static Packet? fromJson(Map<String, dynamic> m) {
    try {
      return Packet(
        m['tx'] as String,
        (m['iv'] as List).cast<int>(),
        (m['ct'] as List).cast<int>(),
        (m['mac'] as List).cast<int>(),
        ttl: (m['ttl'] as num?)?.toInt() ?? 5,
        memo: (m['memo'] as String?) ?? '',
      );
    } catch (_) {
      return null;
    }
  }
}

class Account {
  final String id, name, upi;
  double bal;
  List<int>? salt, hash;
  Account(this.id, this.name, this.upi, this.bal);
}

class Txn {
  final String tx, from, to;
  final double amt;
  final DateTime time;
  String status, note, reply;
  String memo;

  Txn(
    this.tx,
    this.from,
    this.to,
    this.amt, [
    this.memo = '',
    DateTime? time,
    this.status = 'PENDING',
    this.note = 'Travelling through the mesh',
    this.reply = '',
  ]) : time = time ?? DateTime.now();

  Map<String, dynamic> toJson() => {
        'tx': tx,
        'from': from,
        'to': to,
        'amt': amt,
        'time': time.millisecondsSinceEpoch,
        'status': status,
        'note': note,
        'reply': reply,
        'memo': memo,
      };

  static Txn fromJson(Map<String, dynamic> m) => Txn(
        m['tx'] as String,
        m['from'] as String,
        m['to'] as String,
        (m['amt'] as num).toDouble(),
        (m['memo'] as String?) ?? '',
        DateTime.fromMillisecondsSinceEpoch((m['time'] as num).toInt()),
        (m['status'] as String?) ?? 'PENDING',
        (m['note'] as String?) ?? '',
        (m['reply'] as String?) ?? '',
      );
}

class Res {
  final int code;
  final String msg;
  Res(this.code, this.msg);
}

// ───────────────── backend: crypto + mesh + settlement ─────────────────
class Backend extends ChangeNotifier {
  static final i = Backend._();
  Backend._() {
    nearby.onLog = log;
    nearby.onStateChanged = notifyListeners;
    nearby.onPeerConnected = (epId, name) => _syncToPeer(epId);
    nearby.onJsonReceived = _onNearbyPayload;
  }

  static const _prefsKey = 'meshpay_state_v1';

  late SecretKey key;
  final rnd = Random.secure();
  final nearby = NearbyMeshService();
  final deviceCrypto = DeviceCrypto();
  final api = MeshPayApiClient();
  String? serverStatus;

  final acc = <String, Account>{
    'A': Account('A', 'Anjaney', 'anjaney@meshpay', 5000),
    'B': Account('B', 'Shubhanshu', 'shubhanshu@meshpay', 3000),
    'C': Account('C', 'Shikhar', 'shikhar@meshpay', 2000),
  };
  final nodes = ['Layer A', 'Layer B', 'Layer C', 'Bridge'];
  final inbox = List.generate(4, (_) => <Packet>[]);
  final relayPool = <Packet>[];
  final txns = <Txn>[];
  final logs = <String>[];
  final settled = <String>{}, inflight = <String>{}, uploaded = <String>{}, claimed = <String>{}, acked = <String>{};
  final tab = ValueNotifier<int>(0);
  String? prefillUpi;
  double? prefillAmt;
  String? prefillMemo;
  String? incomingBanner;
  DateTime? balChecked;
  bool online = false, _ticking = false, onboardingDone = false;
  int rounds = 0;
  Timer? timer;
  String me = 'A';
  Account get cur => acc[me]!;

  Future<void> init({bool loadPersisted = true}) async {
    // Deterministic shared cluster key kept only for legacy local P2P demo compatibility.
    // New backend/bridge flows authenticate via per-device Ed25519 signatures (deviceCrypto).
    final digest = await Sha256().hash(utf8.encode('meshpay-offline-cluster-v1-key'));
    key = SecretKey(digest.bytes);
    await deviceCrypto.init();
    if (loadPersisted) {
      await _loadState();
    }
  }

  Future<void> _loadState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);
      if (raw == null || raw.isEmpty) return;
      final data = jsonDecode(raw) as Map<String, dynamic>;
      final savedServer = data['serverUrl'] as String?;
      if (savedServer != null) api.baseUrl = savedServer;
      onboardingDone = (data['onboardingDone'] as bool?) ?? false;
      online = (data['online'] as bool?) ?? false;
      final savedMe = data['me'] as String?;
      if (savedMe != null && acc.containsKey(savedMe)) me = savedMe;

      final accMap = data['acc'] as Map<String, dynamic>?;
      if (accMap != null) {
        for (final entry in accMap.entries) {
          final a = acc[entry.key];
          if (a == null) continue;
          final v = entry.value as Map<String, dynamic>;
          a.bal = (v['bal'] as num).toDouble();
          a.salt = (v['salt'] as List?)?.cast<int>();
          a.hash = (v['hash'] as List?)?.cast<int>();
        }
      }

      txns
        ..clear()
        ..addAll(((data['txns'] as List?) ?? []).map((e) => Txn.fromJson(e as Map<String, dynamic>)));
      claimed
        ..clear()
        ..addAll(((data['claimed'] as List?) ?? []).cast<String>());
      settled
        ..clear()
        ..addAll(((data['settled'] as List?) ?? []).cast<String>());
      acked
        ..clear()
        ..addAll(((data['acked'] as List?) ?? []).cast<String>());
      relayPool
        ..clear()
        ..addAll(((data['relayPool'] as List?) ?? [])
            .map((e) => Packet.fromJson(e as Map<String, dynamic>))
            .whereType<Packet>());

      // Restore pending outbound packets into Layer A visually
      inbox[0].clear();
      for (final p in relayPool) {
        if (!settled.contains(p.tx) && !acked.contains(p.tx)) {
          inbox[0].add(p);
        }
      }
      notifyListeners();
    } catch (_) {
      // Safe fallback in environments without SharedPreferences (e.g., pure Dart tests)
    }
  }

  Future<void> _saveState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final payload = {
        'serverUrl': api.baseUrl,
        'onboardingDone': onboardingDone,
        'online': online,
        'me': me,
        'acc': {
          for (final e in acc.entries)
            e.key: {
              'bal': e.value.bal,
              'salt': e.value.salt,
              'hash': e.value.hash,
            },
        },
        'txns': txns.map((t) => t.toJson()).toList(),
        'claimed': claimed.toList(),
        'settled': settled.toList(),
        'acked': acked.toList(),
        'relayPool': relayPool.map((p) => p.toJson()).toList(),
      };
      await prefs.setString(_prefsKey, jsonEncode(payload));
    } catch (_) {}
  }

  Future<void> setServerUrl(String url) async {
    api.baseUrl = url.trim();
    serverStatus = api.isConfigured ? 'Checking…' : 'Offline only';
    notifyListeners();
    if (api.isConfigured) {
      final res = await api.getHealth();
      serverStatus = (res != null && res.ok) ? 'Connected' : 'Unreachable (using offline mesh)';
    }
    await _saveState();
    notifyListeners();
  }

  /// Signs a canonical payment envelope using this device's hardware-backed
  /// Ed25519 key (no PIN or PIN hash is ever included in the envelope).
  Future<Map<String, String>> createSignedMeshEnvelope({
    required String txId,
    required String recipientUpi,
    required int amountPaise,
    String memo = '',
    Duration ttl = const Duration(minutes: 5),
  }) async {
    final payloadJson = jsonEncode({
      'tx': txId,
      'from': cur.upi,
      'to': recipientUpi.trim().toLowerCase(),
      'amountPaise': amountPaise,
      'expiresAtMs': DateTime.now().add(ttl).millisecondsSinceEpoch,
      'memo': memo,
    });
    final sigB64 = await deviceCrypto.signBase64(utf8.encode(payloadJson));
    return {
      'payload': payloadJson,
      'signatureB64': sigB64,
      'senderPublicKeyB64': deviceCrypto.publicKeyB64 ?? '',
    };
  }

  Future<void> startNearbyIfPermitted() async {
    if (!nearby.isSupportedPlatform) return;
    if (await nearby.checkPermissions()) {
      await nearby.start('${cur.name} (${cur.upi})');
    }
  }

  Future<bool> enableNearbyMesh() async {
    final ok = await nearby.requestPermissions();
    if (ok) {
      await nearby.start('${cur.name} (${cur.upi})');
    }
    notifyListeners();
    return ok;
  }

  Account? byUpi(String s) {
    for (final a in acc.values) {
      if (a.upi == s.trim().toLowerCase()) return a;
    }
    return null;
  }

  void goPay(Txn t) {
    prefillUpi = acc[t.to]?.upi;
    prefillAmt = t.amt;
    prefillMemo = t.memo;
    tab.value = 0;
    notifyListeners();
  }

  void dismissIncomingBanner() {
    incomingBanner = null;
    notifyListeners();
  }

  /// Returns 0..4 indicating how far [tx] has progressed through the mesh:
  /// 0 = Layer A, 1 = Layer B, 2 = Layer C, 3 = Bridge, 4 = Uploading/Settling.
  int packetHopStage(String tx) {
    if (uploaded.contains(tx) || acked.contains(tx)) return 4;
    for (var i = 3; i >= 0; i--) {
      if (inbox[i].any((p) => p.tx == tx)) return i;
    }
    return 0;
  }

  void setOnline(bool value) {
    if (online == value) return;
    online = value;
    log('Internet ${online ? 'ON' : 'OFF'}');
    _saveState();
  }

  void selectAccount(String id) {
    me = id;
    balChecked = DateTime.now();
    tab.value = 0;
    _saveState();
    if (nearby.isRunning) {
      nearby.start('${cur.name} (${cur.upi})');
    }
    notifyListeners();
  }

  void completeOnboarding() {
    onboardingDone = true;
    _saveState();
    startNearbyIfPermitted();
    notifyListeners();
  }

  void replayOnboarding() {
    onboardingDone = false;
    _saveState();
    notifyListeners();
  }

  void clearHistory() {
    txns.removeWhere((t) => t.status != 'PENDING' && (t.from == me || t.to == me));
    _saveState();
    notifyListeners();
  }

  void deleteTransaction(String tx) {
    txns.removeWhere((t) => t.tx == tx && t.status != 'PENDING');
    _saveState();
    notifyListeners();
  }

  Future<bool> checkBalance(String pin) async {
    if (!await checkPin(me, pin)) return false;
    balChecked = DateTime.now();
    log('Balance checked for ${cur.name}');
    _saveState();
    return true;
  }

  List<int> rb(int n) => List.generate(n, (_) => rnd.nextInt(256));

  void log(String m) {
    final t = DateTime.now().toIso8601String().substring(11, 19);
    logs.insert(0, '$t  $m');
    if (logs.length > 150) logs.removeLast();
    notifyListeners();
  }

  // PIN: salted PBKDF2, constant-time compare
  Future<List<int>> hashPin(String pin, List<int> salt) async =>
      (await pbkdf.deriveKeyFromPassword(password: pin, nonce: salt)).extractBytes();

  Future<void> setPin(String id, String pin) async {
    final a = acc[id]!;
    a.salt = rb(16);
    a.hash = await hashPin(pin, a.salt!);
    _saveState();
    notifyListeners();
  }

  bool _constEq(List<int> a, List<int> b) {
    var d = a.length ^ b.length;
    for (var k = 0; k < a.length && k < b.length; k++) {
      d |= a[k] ^ b[k];
    }
    return d == 0;
  }

  Future<bool> checkPin(String id, String pin) async {
    final a = acc[id]!;
    if (a.hash == null || a.salt == null) return false;
    final h = await hashPin(pin, a.salt!);
    return _constEq(h, a.hash!);
  }

  // AES-256-GCM, tx id bound as AAD
  Future<Packet> seal(Map<String, dynamic> m, {String memo = ''}) async {
    final tx = m['tx'] as String;
    final box = await aes.encrypt(utf8.encode(jsonEncode(m)), secretKey: key, aad: utf8.encode(tx));
    return Packet(tx, box.nonce, box.cipherText, box.mac.bytes, memo: memo);
  }

  // Server-side / receiver settlement (Algorithm 3)
  Future<Res> settle(Packet p, {bool fromRemotePeer = false}) async {
    // Step 1 (reference repo): claim SHA-256(ciphertext) before spending any CPU on decryption
    final hex = (await Sha256().hash(p.ct)).bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    if (!claimed.add(hex)) return Res(409, 'Duplicate dropped (ciphertext hash already claimed)');
    Map<String, dynamic> m;
    try {
      final pt = await aes.decrypt(SecretBox(p.ct, nonce: p.iv, mac: Mac(p.mac)),
          secretKey: key, aad: utf8.encode(p.tx));
      m = jsonDecode(utf8.decode(pt)) as Map<String, dynamic>;
    } catch (_) {
      return Res(400, 'Tampered packet rejected (GCM tag failed)');
    }
    if (m['tx'] != p.tx) return Res(400, 'Transaction ID mismatch');
    if (DateTime.now().millisecondsSinceEpoch > (m['e'] as num).toInt()) return Res(410, 'Packet expired');
    if (settled.contains(p.tx) || !inflight.add(p.tx)) {
      return Res(409, 'Duplicate ignored, already settled');
    }
    try {
      final s = acc[m['s']]!;
      final r = acc[m['r']]!;
      final pin = m['pin'] as String;

      // Verify PBKDF2 PIN hash: against local account if set, or against sender's authenticated PBKDF2 hash inside the GCM payload.
      if (s.hash != null) {
        if (!await checkPin(s.id, pin)) return Res(401, 'Wrong UPI PIN');
      } else if (m['pinSalt'] != null && m['pinHash'] != null) {
        final remoteSalt = (m['pinSalt'] as List).cast<int>();
        final remoteHash = (m['pinHash'] as List).cast<int>();
        final derived = await hashPin(pin, remoteSalt);
        if (!_constEq(derived, remoteHash)) return Res(401, 'Wrong UPI PIN');
      } else {
        return Res(401, 'Wrong UPI PIN');
      }

      final a = (m['a'] as num).toDouble();
      if (s.bal < a) return Res(422, 'Insufficient balance');

      s.bal -= a;
      r.bal += a;
      settled.add(p.tx);

      if (fromRemotePeer) {
        final memo = (m['memo'] as String?) ?? p.memo;
        final existingIdx = txns.indexWhere((x) => x.tx == p.tx);
        final resOk = Res(200, 'Payment settled');
        if (existingIdx == -1) {
          final incoming = Txn(p.tx, s.id, r.id, a, memo);
          finish(incoming, resOk);
          txns.insert(0, incoming);
          if (r.id == me) {
            incomingBanner = 'Received ₹${a.toStringAsFixed(0)} from ${s.name} (${s.upi})';
          }
        } else {
          finish(txns[existingIdx], resOk);
        }
      }
      _saveState();
      return Res(200, 'Payment settled');
    } finally {
      inflight.remove(p.tx);
    }
  }

  void finish(Txn t, Res r) {
    t.status = r.code == 200 ? 'SUCCESS' : 'FAILED';
    t.note = r.msg;
    if (r.code == 200) {
      if (t.to == me) {
        t.reply =
            'Received Rs.${t.amt.toStringAsFixed(0)} from ${acc[t.from]!.name.toUpperCase()} (${acc[t.from]!.upi}) (RefId: ${t.tx}).';
      } else {
        t.reply =
            'Your payment to ${acc[t.to]!.name.toUpperCase()}, for Rs.${t.amt.toStringAsFixed(0)} is successful (RefId: ${t.tx}).\nSelect option to\n1. Save contact\n2. Exit';
      }
    } else {
      t.reply = r.msg;
    }
    log('${t.tx}: ${r.code} ${r.msg}');
  }

  Future<String> pay(String to, double amt, String pin, [String memo = '']) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final tx = rb(4).map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    final p = await seal(
      {
        'tx': tx,
        's': me,
        'r': to,
        'a': amt,
        't': now,
        'e': now + 300000,
        'n': rb(8).join(),
        'pin': pin,
        'pinSalt': cur.salt,
        'pinHash': cur.hash,
        'memo': memo,
      },
      memo: memo,
    );
    final t = Txn(tx, me, to, amt, memo);
    txns.insert(0, t);

    if (nearby.isRunning) {
      // Real Android P2P Nearby Connections mode: validate PIN & balance first
      if (!await checkPin(me, pin)) {
        finish(t, Res(401, 'Wrong UPI PIN'));
        _saveState();
        notifyListeners();
        return tx;
      }
      if (cur.bal < amt) {
        finish(t, Res(422, 'Insufficient balance'));
        _saveState();
        notifyListeners();
        return tx;
      }

      // Debit sender locally & store packet in relayPool for multi-phone P2P delivery
      cur.bal -= amt;
      settled.add(tx);
      final hex = (await Sha256().hash(p.ct)).bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
      claimed.add(hex);

      relayPool.add(p);
      inbox[0].add(p);
      t.note = nearby.connectedPeers.isEmpty
          ? 'Queued in Layer A — auto-syncs when ${acc[to]!.name} or a relay connects'
          : 'Broadcasting over Nearby mesh…';
      log('Nearby P2P: $tx encrypted, stored in Layer A, broadcasting to ${nearby.connectedPeers.length} peer(s)');
      await nearby.broadcastJson(p.toJson());
      _saveState();
      notifyListeners();
      return tx;
    }

    // Simulated mode (used when Nearby radio isn't running, e.g., unit tests / desktop)
    if (online) {
      log('Online: $tx sent straight to the server');
      finish(t, await settle(p));
    } else {
      inbox[0].add(p);
      relayPool.add(p);
      log('No internet: $tx encrypted and stored on Layer A');
      startMesh();
    }
    _saveState();
    notifyListeners();
    return tx;
  }

  Future<void> _syncToPeer(String endpointId) async {
    log('Syncing ${relayPool.length} packet(s) to peer');
    for (final p in List.of(relayPool)) {
      await nearby.sendJson(endpointId, p.toJson());
    }
    for (final tx in List.of(acked)) {
      await nearby.sendJson(endpointId, {'type': 'ACK', 'tx': tx});
    }
  }

  Future<void> _onNearbyPayload(String endpointId, Map<String, dynamic> msg) async {
    final type = msg['type'] as String?;
    if (type == 'PACKET') {
      final p = Packet.fromJson(msg);
      if (p == null || p.ttl <= 0) return;

      final alreadyInPool = relayPool.any((x) => x.tx == p.tx);
      if (!alreadyInPool) {
        final nextHop = Packet(p.tx, p.iv, p.ct, p.mac, ttl: p.ttl - 1, memo: p.memo);
        relayPool.add(nextHop);
        inbox[1].add(nextHop);
        rounds++;
        log('Nearby recv ${p.tx} (ttl=${p.ttl})');

        if (nextHop.ttl > 0) {
          await nearby.broadcastJson(nextHop.toJson(), excludeEndpointId: endpointId);
        }

        final res = await settle(p, fromRemotePeer: true);
        if (res.code == 200) {
          inbox[3].add(nextHop);
          acked.add(p.tx);
          await nearby.broadcastJson({'type': 'ACK', 'tx': p.tx});
          log('Settled incoming packet ${p.tx} -> ${res.msg}');
        } else {
          log('Incoming packet ${p.tx}: ${res.code} ${res.msg}');
        }
        _saveState();
        notifyListeners();
      }
    } else if (type == 'ACK') {
      final tx = msg['tx'] as String?;
      if (tx == null) return;
      if (acked.add(tx)) {
        for (final t in txns.where((x) => x.tx == tx && x.status == 'PENDING')) {
          finish(t, Res(200, 'Delivered via Nearby mesh'));
        }
        final matching = relayPool.where((p) => p.tx == tx).toList();
        for (final p in matching) {
          if (!inbox[3].any((x) => x.tx == tx)) inbox[3].add(p);
        }
        await nearby.broadcastJson({'type': 'ACK', 'tx': tx}, excludeEndpointId: endpointId);
        _saveState();
        notifyListeners();
      }
    }
  }

  // Automatic background gossip (simulation fallback)
  void startMesh() => timer ??= Timer.periodic(const Duration(milliseconds: 1500), (_) => tick());

  Future<void> tick() async {
    if (_ticking) return;
    _ticking = true;
    gossip();
    for (final p in List.of(inbox[3])) {
      if (uploaded.add(p.tx)) {
        log('Bridge has internet, uploading ${p.tx}');
        final r = await settle(p);
        for (final t in txns.where((x) => x.tx == p.tx)) {
          finish(t, r);
        }
      }
    }
    if (!txns.any((t) => t.status == 'PENDING')) {
      timer?.cancel();
      timer = null;
      log('All packets settled, mesh idle');
      _saveState();
    }
    _ticking = false;
    notifyListeners();
  }

  void gossip() {
    final snap = inbox.map((l) => List.of(l)).toList();
    var moved = 0;
    for (var v = 0; v < 4; v++) {
      for (final w in [v - 1, v + 1]) {
        if (w < 0 || w > 3) continue;
        for (final p in snap[v]) {
          if (p.ttl > 0 && !inbox[w].any((x) => x.tx == p.tx)) {
            inbox[w].add(Packet(p.tx, p.iv, p.ct, p.mac, ttl: p.ttl - 1, memo: p.memo));
            moved++;
          }
        }
      }
    }
    rounds++;
    log('Gossip round $rounds: $moved packet copy(ies) moved one hop');
  }

  Future<void> attack() async {
    final pool = inbox[3].isNotEmpty ? inbox[3] : relayPool;
    if (pool.isEmpty) return log('Attack test: no packet in the mesh yet');
    final p = pool.last;
    final bad = Packet(p.tx, p.iv, <int>[...p.ct]..[rnd.nextInt(p.ct.length)] ^= 1, p.mac);
    final r = await settle(bad);
    log('Attack test (1 bit flipped): ${r.code} ${r.msg}');
  }

  Future<void> duplicate() async {
    final pool = inbox[3].isNotEmpty ? inbox[3] : relayPool;
    if (pool.isEmpty) return log('Duplicate test: no packet in the mesh yet');
    final r = await settle(pool.last);
    log('Duplicate upload test: ${r.code} ${r.msg}');
  }
}

class UpiData {
  final String vpa;
  final String? payeeName;
  final String? amount;
  final String? note;
  const UpiData({required this.vpa, this.payeeName, this.amount, this.note});
}

/// Parses `upi://pay?pa=...&pn=...&am=...&tn=...` URIs or bare `user@bank` VPAs.
UpiData? parseUpiUri(String raw) {
  final s = raw.trim();
  if (s.isEmpty) return null;
  if (s.toLowerCase().startsWith('upi://pay')) {
    final uri = Uri.tryParse(s);
    if (uri == null) return null;
    final pa = uri.queryParameters['pa']?.trim();
    if (pa == null || !pa.contains('@')) return null;
    final amRaw = uri.queryParameters['am']?.trim();
    final amVal = amRaw != null ? double.tryParse(amRaw) : null;
    return UpiData(
      vpa: pa.toLowerCase(),
      payeeName: uri.queryParameters['pn']?.trim(),
      amount: (amVal != null && amVal > 0) ? amVal.toStringAsFixed(amVal % 1 == 0 ? 0 : 2) : null,
      note: uri.queryParameters['tn']?.trim(),
    );
  }
  if (s.contains('@') && !s.contains(' ')) {
    return UpiData(vpa: s.toLowerCase());
  }
  return null;
}

final B = Backend.i;
