import 'dart:convert';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import 'auth_crypto.dart';
import 'ledger_store.dart';

Handler buildMeshPayHandler({
  required AuthCrypto crypto,
  required LedgerStore store,
}) {
  final router = Router();

  Response jsonResp(int status, Map<String, dynamic> body) => Response(
        status,
        body: jsonEncode(body),
        headers: const {'content-type': 'application/json'},
      );

  Future<Map<String, dynamic>?> requireAuth(Request req) async {
    final header = req.headers['authorization'] ?? '';
    if (!header.startsWith('Bearer ')) return null;
    final token = header.substring(7).trim();
    return crypto.verifyJwt(token);
  }

  router.get('/health', (Request _) => jsonResp(200, {'status': 'ok', 'service': 'meshpay-backend'}));

  router.post('/api/v1/auth/register', (Request req) async {
    try {
      final body = jsonDecode(await req.readAsString()) as Map<String, dynamic>;
      final name = (body['name'] as String?) ?? '';
      final upiId = (body['upiId'] as String?) ?? '';
      final pin = (body['pin'] as String?) ?? '';
      final phone = body['phone'] as String?;
      final pubKey = body['publicKeyB64'] as String?;
      if (name.trim().isEmpty || !upiId.contains('@') || pin.length != 4) {
        return jsonResp(400, {'error': 'Provide name, valid upiId, and 4-digit pin'});
      }
      final user = await store.registerUser(
        name: name,
        upiId: upiId,
        pin: pin,
        phone: phone,
        publicKeyB64: pubKey,
      );
      final token = await crypto.signJwt(userId: user.id, upiId: user.upiId);
      return jsonResp(201, {'token': token, 'user': user.toPublicJson()});
    } on StateError catch (e) {
      return jsonResp(409, {'error': e.message});
    } catch (_) {
      return jsonResp(400, {'error': 'Invalid request body'});
    }
  });

  router.post('/api/v1/auth/login', (Request req) async {
    try {
      final body = jsonDecode(await req.readAsString()) as Map<String, dynamic>;
      final upiId = (body['upiId'] as String?) ?? '';
      final pin = (body['pin'] as String?) ?? '';
      final user = await store.authenticate(upiId: upiId, pin: pin);
      if (user == null) {
        return jsonResp(401, {'error': 'Invalid UPI ID or PIN'});
      }
      final pubKey = body['publicKeyB64'] as String?;
      if (pubKey != null && pubKey.isNotEmpty) {
        store.registerDeviceKey(userId: user.id, publicKeyB64: pubKey);
      }
      final token = await crypto.signJwt(userId: user.id, upiId: user.upiId);
      return jsonResp(200, {'token': token, 'user': user.toPublicJson()});
    } catch (_) {
      return jsonResp(400, {'error': 'Invalid request body'});
    }
  });

  router.post('/api/v1/keys/register', (Request req) async {
    final claims = await requireAuth(req);
    if (claims == null) return jsonResp(401, {'error': 'Unauthorized'});
    try {
      final body = jsonDecode(await req.readAsString()) as Map<String, dynamic>;
      final pubKey = (body['publicKeyB64'] as String?) ?? '';
      if (pubKey.isEmpty) return jsonResp(400, {'error': 'publicKeyB64 required'});
      final ok = store.registerDeviceKey(userId: claims['sub'] as String, publicKeyB64: pubKey);
      return ok ? jsonResp(200, {'registered': true}) : jsonResp(404, {'error': 'User not found'});
    } catch (_) {
      return jsonResp(400, {'error': 'Invalid request body'});
    }
  });

  router.get('/api/v1/balance', (Request req) async {
    final claims = await requireAuth(req);
    if (claims == null) return jsonResp(401, {'error': 'Unauthorized'});
    final user = store.findById(claims['sub'] as String);
    if (user == null) return jsonResp(404, {'error': 'User not found'});
    return jsonResp(200, user.toPublicJson());
  });

  router.get('/api/v1/transactions', (Request req) async {
    final claims = await requireAuth(req);
    if (claims == null) return jsonResp(401, {'error': 'Unauthorized'});
    final list = store.transactionsFor(claims['sub'] as String).map((t) => t.toJson()).toList();
    return jsonResp(200, {'transactions': list});
  });

  router.post('/api/v1/payments/direct', (Request req) async {
    final claims = await requireAuth(req);
    if (claims == null) return jsonResp(401, {'error': 'Unauthorized'});
    try {
      final body = jsonDecode(await req.readAsString()) as Map<String, dynamic>;
      final result = await store.settleDirect(
        senderId: claims['sub'] as String,
        recipientUpi: (body['recipientUpi'] as String?) ?? '',
        amountPaise: (body['amountPaise'] as num?)?.toInt() ?? 0,
        pin: (body['pin'] as String?) ?? '',
        idempotencyKey: (body['idempotencyKey'] as String?) ?? '',
        memo: (body['memo'] as String?) ?? '',
      );
      return jsonResp(result.statusCode, result.toJson());
    } catch (_) {
      return jsonResp(400, {'error': 'Invalid request body'});
    }
  });

  router.post('/api/v1/mesh/settle', (Request req) async {
    try {
      final body = jsonDecode(await req.readAsString()) as Map<String, dynamic>;
      final payload = (body['payload'] as String?) ?? '';
      final sig = (body['signatureB64'] as String?) ?? '';
      final pubKey = (body['senderPublicKeyB64'] as String?) ?? '';
      if (payload.isEmpty || sig.isEmpty || pubKey.isEmpty) {
        return jsonResp(400, {'error': 'payload, signatureB64, and senderPublicKeyB64 required'});
      }
      final result = await store.settleMeshEnvelope(
        canonicalPayloadJson: payload,
        signatureB64: sig,
        senderPublicKeyB64: pubKey,
      );
      return jsonResp(result.statusCode, result.toJson());
    } catch (_) {
      return jsonResp(400, {'error': 'Invalid request body'});
    }
  });

  return const Pipeline().addMiddleware(logRequests()).addHandler(router.call);
}
