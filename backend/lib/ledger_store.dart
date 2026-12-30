import 'dart:convert';
import 'auth_crypto.dart';
import 'models.dart';

/// In-memory implementation of the PostgreSQL double-entry ledger contract
/// defined in `sql/schema.sql`. Swap this class for a `package:postgres`
/// repository in production without changing any route handlers.
class LedgerStore {
  LedgerStore(this.crypto);

  final AuthCrypto crypto;
  final Map<String, UserRecord> _usersById = {};
  final Map<String, String> _userIdByUpi = {};
  final Set<String> _claimedHashes = {};
  final Set<String> _settledTxIds = {};
  final List<ApiTxn> _txns = [];
  int _nextId = 1;

  /// Seeds the 3 MeshPay sandbox accounts (default PIN `1234` for local dev).
  Future<void> seedSandboxUsers() async {
    await registerUser(name: 'Anjaney', upiId: 'anjaney@meshpay', pin: '1234', initialBalancePaise: 500000);
    await registerUser(name: 'Shubhanshu', upiId: 'shubhanshu@meshpay', pin: '1234', initialBalancePaise: 300000);
    await registerUser(name: 'Shikhar', upiId: 'shikhar@meshpay', pin: '1234', initialBalancePaise: 200000);
  }

  UserRecord? findById(String id) => _usersById[id];

  UserRecord? findByUpi(String upiId) {
    final id = _userIdByUpi[upiId.trim().toLowerCase()];
    return id != null ? _usersById[id] : null;
  }

  Future<UserRecord> registerUser({
    required String name,
    required String upiId,
    required String pin,
    String? phone,
    String? publicKeyB64,
    int initialBalancePaise = 500000,
  }) async {
    final normalized = upiId.trim().toLowerCase();
    if (_userIdByUpi.containsKey(normalized)) {
      throw StateError('UPI ID already registered');
    }
    final salt = crypto.randomBytes(16);
    final hash = await crypto.hashPin(pin, salt);
    final id = 'u_${_nextId++}';
    final user = UserRecord(
      id: id,
      name: name.trim(),
      upiId: normalized,
      phone: phone?.trim(),
      pinSalt: salt,
      pinHash: hash,
      balancePaise: initialBalancePaise,
      publicKeysB64: (publicKeyB64 != null && publicKeyB64.isNotEmpty) ? [publicKeyB64] : [],
    );
    _usersById[id] = user;
    _userIdByUpi[normalized] = id;
    return user;
  }

  Future<UserRecord?> authenticate({required String upiId, required String pin}) async {
    final user = findByUpi(upiId);
    if (user == null) return null;
    final derived = await crypto.hashPin(pin, user.pinSalt);
    if (!crypto.constantTimeEquals(derived, user.pinHash)) return null;
    return user;
  }

  bool registerDeviceKey({required String userId, required String publicKeyB64}) {
    final user = _usersById[userId];
    if (user == null || publicKeyB64.trim().isEmpty) return false;
    if (!user.publicKeysB64.contains(publicKeyB64)) {
      user.publicKeysB64.add(publicKeyB64);
    }
    return true;
  }

  List<ApiTxn> transactionsFor(String userId) =>
      _txns.where((t) => t.senderId == userId || t.recipientId == userId).toList();

  Future<SettlementResult> settleDirect({
    required String senderId,
    required String recipientUpi,
    required int amountPaise,
    required String pin,
    required String idempotencyKey,
    String memo = '',
  }) async {
    final sender = _usersById[senderId];
    final recipient = findByUpi(recipientUpi);
    if (sender == null) return const SettlementResult(401, 'Unknown sender');
    if (recipient == null) return const SettlementResult(404, 'Recipient UPI ID not found');
    if (sender.id == recipient.id) return const SettlementResult(400, 'Cannot pay yourself');
    if (amountPaise <= 0) return const SettlementResult(400, 'Amount must be positive');

    final keyHash = await crypto.sha256Hex(utf8.encode(idempotencyKey));
    if (!_claimedHashes.add(keyHash)) {
      return const SettlementResult(409, 'Duplicate payment ignored (idempotency key already claimed)');
    }

    final derived = await crypto.hashPin(pin, sender.pinSalt);
    if (!crypto.constantTimeEquals(derived, sender.pinHash)) {
      return const SettlementResult(401, 'Wrong UPI PIN');
    }
    if (sender.balancePaise < amountPaise) {
      return const SettlementResult(422, 'Insufficient balance');
    }

    return _applyTransfer(
      txId: idempotencyKey,
      sender: sender,
      recipient: recipient,
      amountPaise: amountPaise,
      memo: memo,
      channel: 'DIRECT',
    );
  }

  /// Settles an offline signed mesh envelope sent by any Bridge device.
  /// No sender session token or UPI PIN ever travels through relays:
  /// authenticity is guaranteed by the sender's Ed25519 signature.
  Future<SettlementResult> settleMeshEnvelope({
    required String canonicalPayloadJson,
    required String signatureB64,
    required String senderPublicKeyB64,
  }) async {
    final payloadBytes = utf8.encode(canonicalPayloadJson);
    final envelopeHash = await crypto.sha256Hex(payloadBytes);

    // Step 1: claim SHA-256(payload) BEFORE parsing/verifying to drop duplicates cheaply.
    if (!_claimedHashes.add(envelopeHash)) {
      return const SettlementResult(409, 'Duplicate dropped (envelope hash already claimed)');
    }

    Map<String, dynamic> m;
    try {
      m = jsonDecode(canonicalPayloadJson) as Map<String, dynamic>;
    } catch (_) {
      return const SettlementResult(400, 'Malformed payload JSON');
    }

    final txId = m['tx'] as String?;
    final senderUpi = m['from'] as String?;
    final recipientUpi = m['to'] as String?;
    final amountPaise = (m['amountPaise'] as num?)?.toInt();
    final expiresAtMs = (m['expiresAtMs'] as num?)?.toInt();
    final memo = (m['memo'] as String?) ?? '';

    if (txId == null || senderUpi == null || recipientUpi == null || amountPaise == null || expiresAtMs == null) {
      return const SettlementResult(400, 'Missing required envelope fields');
    }
    if (DateTime.now().millisecondsSinceEpoch > expiresAtMs) {
      return const SettlementResult(410, 'Packet expired');
    }
    if (_settledTxIds.contains(txId)) {
      return const SettlementResult(409, 'Duplicate ignored, already settled');
    }

    final sender = findByUpi(senderUpi);
    final recipient = findByUpi(recipientUpi);
    if (sender == null || recipient == null) {
      return const SettlementResult(404, 'Sender or recipient UPI ID not found');
    }
    if (sender.id == recipient.id) {
      return const SettlementResult(400, 'Cannot pay yourself');
    }
    if (amountPaise <= 0) {
      return const SettlementResult(400, 'Amount must be positive');
    }

    // Verify the public key is registered to the sender AND the Ed25519 signature matches.
    if (!sender.publicKeysB64.contains(senderPublicKeyB64)) {
      return const SettlementResult(401, 'Unregistered sender device key');
    }
    final sigOk = await crypto.verifyEd25519(
      messageBytes: payloadBytes,
      signatureB64: signatureB64,
      publicKeyB64: senderPublicKeyB64,
    );
    if (!sigOk) {
      return const SettlementResult(401, 'Invalid Ed25519 signature');
    }

    if (sender.balancePaise < amountPaise) {
      return const SettlementResult(422, 'Insufficient balance');
    }

    return _applyTransfer(
      txId: txId,
      sender: sender,
      recipient: recipient,
      amountPaise: amountPaise,
      memo: memo,
      channel: 'MESH',
    );
  }

  SettlementResult _applyTransfer({
    required String txId,
    required UserRecord sender,
    required UserRecord recipient,
    required int amountPaise,
    required String memo,
    required String channel,
  }) {
    sender.balancePaise -= amountPaise;
    recipient.balancePaise += amountPaise;
    _settledTxIds.add(txId);

    final txn = ApiTxn(
      txId: txId,
      senderId: sender.id,
      senderUpi: sender.upiId,
      recipientId: recipient.id,
      recipientUpi: recipient.upiId,
      amountPaise: amountPaise,
      memo: memo,
      channel: channel,
      status: 'SUCCESS',
      reason: 'Payment settled',
      createdAt: DateTime.now(),
    );
    _txns.insert(0, txn);
    return SettlementResult(200, 'Payment settled', txn: txn);
  }
}
