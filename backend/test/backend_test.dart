import 'dart:convert';
import 'package:cryptography/cryptography.dart';
import 'package:meshpay_backend/auth_crypto.dart';
import 'package:meshpay_backend/ledger_store.dart';
import 'package:test/test.dart';

void main() {
  late AuthCrypto crypto;
  late LedgerStore store;

  setUp(() async {
    crypto = AuthCrypto();
    store = LedgerStore(crypto);
    await store.seedSandboxUsers();
  });

  test('login issues verifiable HS256 JWT and rejects wrong PIN', () async {
    final bad = await store.authenticate(upiId: 'anjaney@meshpay', pin: '0000');
    expect(bad, isNull);

    final user = await store.authenticate(upiId: 'anjaney@meshpay', pin: '1234');
    expect(user, isNotNull);
    final token = await crypto.signJwt(userId: user!.id, upiId: user.upiId);
    final claims = await crypto.verifyJwt(token);
    expect(claims?['upi'], 'anjaney@meshpay');
  });

  test('direct payment settles atomically and blocks duplicate idempotency key', () async {
    final sender = store.findByUpi('anjaney@meshpay')!;
    final r1 = await store.settleDirect(
      senderId: sender.id,
      recipientUpi: 'shubhanshu@meshpay',
      amountPaise: 25000,
      pin: '1234',
      idempotencyKey: 'tx_direct_1',
      memo: 'Lunch',
    );
    expect(r1.statusCode, 200);
    expect(store.findByUpi('anjaney@meshpay')!.balancePaise, 475000);
    expect(store.findByUpi('shubhanshu@meshpay')!.balancePaise, 325000);

    final r2 = await store.settleDirect(
      senderId: sender.id,
      recipientUpi: 'shubhanshu@meshpay',
      amountPaise: 25000,
      pin: '1234',
      idempotencyKey: 'tx_direct_1',
    );
    expect(r2.statusCode, 409);
  });

  test('Ed25519 signed mesh envelope settles without PIN, rejects tamper/replay/expired', () async {
    final ed = Ed25519();
    final keyPair = await ed.newKeyPair();
    final pubKey = await keyPair.extractPublicKey();
    final pubB64 = base64Encode(pubKey.bytes);

    final shubhanshu = store.findByUpi('shubhanshu@meshpay')!;
    store.registerDeviceKey(userId: shubhanshu.id, publicKeyB64: pubB64);

    final payload = jsonEncode({
      'tx': 'tx_mesh_1',
      'from': 'shubhanshu@meshpay',
      'to': 'anjaney@meshpay',
      'amountPaise': 50000,
      'expiresAtMs': DateTime.now().add(const Duration(minutes: 5)).millisecondsSinceEpoch,
      'memo': 'Offline chai',
    });
    final sig = await ed.sign(utf8.encode(payload), keyPair: keyPair);
    final sigB64 = base64Encode(sig.bytes);

    // Tampered payload rejected
    final tampered = payload.replaceFirst('50000', '90000');
    final tamperRes = await store.settleMeshEnvelope(
      canonicalPayloadJson: tampered,
      signatureB64: sigB64,
      senderPublicKeyB64: pubB64,
    );
    expect(tamperRes.statusCode, 401);

    // Legitimate signed envelope settles once
    final okRes = await store.settleMeshEnvelope(
      canonicalPayloadJson: payload,
      signatureB64: sigB64,
      senderPublicKeyB64: pubB64,
    );
    expect(okRes.statusCode, 200);
    expect(store.findByUpi('shubhanshu@meshpay')!.balancePaise, 250000);
    expect(store.findByUpi('anjaney@meshpay')!.balancePaise, 550000);

    // Replay rejected by SHA-256 envelope claim
    final replayRes = await store.settleMeshEnvelope(
      canonicalPayloadJson: payload,
      signatureB64: sigB64,
      senderPublicKeyB64: pubB64,
    );
    expect(replayRes.statusCode, 409);

    // Expired envelope rejected
    final expiredPayload = jsonEncode({
      'tx': 'tx_mesh_expired',
      'from': 'shubhanshu@meshpay',
      'to': 'anjaney@meshpay',
      'amountPaise': 1000,
      'expiresAtMs': DateTime.now().subtract(const Duration(minutes: 1)).millisecondsSinceEpoch,
    });
    final expSig = await ed.sign(utf8.encode(expiredPayload), keyPair: keyPair);
    final expRes = await store.settleMeshEnvelope(
      canonicalPayloadJson: expiredPayload,
      signatureB64: base64Encode(expSig.bytes),
      senderPublicKeyB64: pubB64,
    );
    expect(expRes.statusCode, 410);
  });
}
