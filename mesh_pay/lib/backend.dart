import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:cryptography/cryptography.dart';
import 'package:flutter/material.dart';

final aes = AesGcm.with256bits();
final pbkdf = Pbkdf2(macAlgorithm: Hmac.sha256(), iterations: 120000, bits: 256);

// ───────────────────────── models ─────────────────────────
class Packet {
  final String tx;
  final List<int> iv, ct, mac;
  final int ttl; // dropped by 1 per hop (idea from the reference repo)
  Packet(this.tx, this.iv, this.ct, this.mac, {this.ttl = 5});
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
  final DateTime time = DateTime.now();
  String status = 'PENDING', note = 'Travelling through the mesh', reply = '';
  String memo;
  Txn(this.tx, this.from, this.to, this.amt, [this.memo = '']);
}

class Res {
  final int code;
  final String msg;
  Res(this.code, this.msg);
}

// ───────────────── backend: crypto + mesh + settlement ─────────────────
class Backend extends ChangeNotifier {
  static final i = Backend._();
  Backend._();
  late SecretKey key;
  final rnd = Random.secure();
  final acc = <String, Account>{
    'A': Account('A', 'Anjaney', 'anjaney@meshpay', 5000),
    'B': Account('B', 'Shubhanshu', 'shubhanshu@meshpay', 3000),
    'C': Account('C', 'Shikhar', 'shikhar@meshpay', 2000),
  };
  final nodes = ['Layer A', 'Layer B', 'Layer C', 'Bridge'];
  final inbox = List.generate(4, (_) => <Packet>[]);
  final txns = <Txn>[];
  final logs = <String>[];
  final settled = <String>{}, inflight = <String>{}, uploaded = <String>{}, claimed = <String>{};
  final tab = ValueNotifier<int>(0);
  String? prefillUpi;
  double? prefillAmt;
  String? prefillMemo;
  DateTime? balChecked;
  bool online = false, _ticking = false, onboardingDone = false;
  int rounds = 0;
  Timer? timer;
  String me = 'A';
  Account get cur => acc[me]!;

  Future<void> init() async => key = await aes.newSecretKey();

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

  /// Returns 0..4 indicating how far [tx] has progressed through the mesh:
  /// 0 = Layer A, 1 = Layer B, 2 = Layer C, 3 = Bridge, 4 = Uploading/Settling.
  int packetHopStage(String tx) {
    if (uploaded.contains(tx)) return 4;
    for (var i = 3; i >= 0; i--) {
      if (inbox[i].any((p) => p.tx == tx)) return i;
    }
    return 0;
  }

  /// Sets whether payments route directly online or gossip through the mesh.
  void setOnline(bool value) {
    if (online == value) return;
    online = value;
    log('Internet ${online ? 'ON' : 'OFF'}');
  }

  /// Switches the active account after PIN verification.
  void selectAccount(String id) {
    me = id;
    balChecked = DateTime.now();
    tab.value = 0;
    notifyListeners();
  }

  void completeOnboarding() {
    onboardingDone = true;
    notifyListeners();
  }

  void replayOnboarding() {
    onboardingDone = false;
    notifyListeners();
  }

  void clearHistory() {
    txns.removeWhere((t) => t.status != 'PENDING' && (t.from == me || t.to == me));
    notifyListeners();
  }

  void deleteTransaction(String tx) {
    txns.removeWhere((t) => t.tx == tx && t.status != 'PENDING');
    notifyListeners();
  }

  Future<bool> checkBalance(String pin) async {
    if (!await checkPin(me, pin)) return false;
    balChecked = DateTime.now();
    log('Balance checked for ${cur.name}');
    return true;
  }
  List<int> rb(int n) => List.generate(n, (_) => rnd.nextInt(256));

  void log(String m) {
    final t = DateTime.now().toIso8601String().substring(11, 19);
    logs.insert(0, '$t  $m');
    notifyListeners();
  }

  // PIN: salted PBKDF2, constant-time compare
  Future<List<int>> hashPin(String pin, List<int> salt) async =>
      (await pbkdf.deriveKeyFromPassword(password: pin, nonce: salt)).extractBytes();

  Future<void> setPin(String id, String pin) async {
    final a = acc[id]!;
    a.salt = rb(16);
    a.hash = await hashPin(pin, a.salt!);
    notifyListeners();
  }

  Future<bool> checkPin(String id, String pin) async {
    final a = acc[id]!;
    if (a.hash == null) return false;
    final h = await hashPin(pin, a.salt!);
    var d = h.length ^ a.hash!.length;
    for (var k = 0; k < h.length && k < a.hash!.length; k++) {
      d |= h[k] ^ a.hash![k];
    }
    return d == 0;
  }

  // AES-256-GCM, tx id bound as AAD
  Future<Packet> seal(Map<String, dynamic> m) async {
    final tx = m['tx'] as String;
    final box = await aes.encrypt(utf8.encode(jsonEncode(m)), secretKey: key, aad: utf8.encode(tx));
    return Packet(tx, box.nonce, box.cipherText, box.mac.bytes);
  }

  // Server-side settlement (Algorithm 3)
  Future<Res> settle(Packet p) async {
    // Step 1 (reference repo): claim SHA-256(ciphertext) before spending any CPU on decryption
    final hex = (await Sha256().hash(p.ct)).bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    if (!claimed.add(hex)) return Res(409, 'Duplicate dropped (ciphertext hash already claimed)');
    Map m;
    try {
      final pt = await aes.decrypt(SecretBox(p.ct, nonce: p.iv, mac: Mac(p.mac)),
          secretKey: key, aad: utf8.encode(p.tx));
      m = jsonDecode(utf8.decode(pt));
    } catch (_) {
      return Res(400, 'Tampered packet rejected (GCM tag failed)');
    }
    if (m['tx'] != p.tx) return Res(400, 'Transaction ID mismatch');
    if (DateTime.now().millisecondsSinceEpoch > m['e']) return Res(410, 'Packet expired');
    if (settled.contains(p.tx) || !inflight.add(p.tx)) {
      return Res(409, 'Duplicate ignored, already settled');
    }
    try {
      final s = acc[m['s']]!, r = acc[m['r']]!;
      if (!await checkPin(s.id, m['pin'])) return Res(401, 'Wrong UPI PIN');
      final a = (m['a'] as num).toDouble();
      if (s.bal < a) return Res(422, 'Insufficient balance');
      s.bal -= a;
      r.bal += a;
      settled.add(p.tx);
      return Res(200, 'Payment settled');
    } finally {
      inflight.remove(p.tx);
    }
  }

  void finish(Txn t, Res r) {
    t.status = r.code == 200 ? 'SUCCESS' : 'FAILED';
    t.note = r.msg;
    t.reply = r.code == 200
        ? 'Your payment to ${acc[t.to]!.name.toUpperCase()}, for Rs.${t.amt.toStringAsFixed(0)} is successful (RefId: ${t.tx}).\nSelect option to\n1. Save contact\n2. Exit'
        : r.msg;
    log('${t.tx}: ${r.code} ${r.msg}');
  }

  Future<String> pay(String to, double amt, String pin, [String memo = '']) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final tx = rb(4).map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    final p = await seal({
      'tx': tx, 's': me, 'r': to, 'a': amt, 't': now,
      'e': now + 300000, 'n': rb(8).join(), 'pin': pin,
    });
    final t = Txn(tx, me, to, amt, memo);
    txns.insert(0, t);
    if (online) {
      log('Online: $tx sent straight to the server');
      finish(t, await settle(p));
    } else {
      inbox[0].add(p);
      log('No internet: $tx encrypted and stored on Layer A');
      startMesh();
    }
    notifyListeners();
    return tx;
  }

  // Automatic background gossip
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
            inbox[w].add(Packet(p.tx, p.iv, p.ct, p.mac, ttl: p.ttl - 1));
            moved++;
          }
        }
      }
    }
    rounds++;
    log('Gossip round $rounds: $moved packet copy(ies) moved one hop');
  }

  Future<void> attack() async {
    if (inbox[3].isEmpty) return log('Attack test: no packet at the bridge yet');
    final p = inbox[3].last;
    final bad = Packet(p.tx, p.iv, <int>[...p.ct]..[rnd.nextInt(p.ct.length)] ^= 1, p.mac);
    final r = await settle(bad);
    log('Attack test (1 bit flipped): ${r.code} ${r.msg}');
  }

  Future<void> duplicate() async {
    if (inbox[3].isEmpty) return log('Duplicate test: no packet at the bridge yet');
    final r = await settle(inbox[3].last);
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