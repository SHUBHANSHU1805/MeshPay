import 'dart:convert';
import 'package:http/http.dart' as http;

class ApiResponse {
  final int statusCode;
  final Map<String, dynamic> body;

  const ApiResponse(this.statusCode, this.body);
  bool get ok => statusCode >= 200 && statusCode < 300;
}

/// REST client for the Phase 1 MeshPay backend service (`backend/`).
/// Uses short timeouts so offline devices fall back cleanly to Nearby P2P mesh.
class MeshPayApiClient {
  MeshPayApiClient({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  String baseUrl = '';
  Duration timeout = const Duration(seconds: 5);

  bool get isConfigured => baseUrl.trim().isNotEmpty;

  Uri _uri(String path) {
    final clean = baseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    return Uri.parse('$clean$path');
  }

  Map<String, String> _headers({String? jwt}) => {
        'content-type': 'application/json',
        if (jwt != null && jwt.isNotEmpty) 'authorization': 'Bearer $jwt',
      };

  Future<ApiResponse?> getHealth() => _get('/health');

  Future<ApiResponse?> login({
    required String upiId,
    required String pin,
    String? publicKeyB64,
  }) =>
      _post('/api/v1/auth/login', {
        'upiId': upiId,
        'pin': pin,
        if (publicKeyB64 != null) 'publicKeyB64': publicKeyB64,
      });

  Future<ApiResponse?> fetchBalance(String jwt) => _get('/api/v1/balance', jwt: jwt);

  Future<ApiResponse?> fetchTransactions(String jwt) => _get('/api/v1/transactions', jwt: jwt);

  Future<ApiResponse?> sendDirect({
    required String jwt,
    required String recipientUpi,
    required int amountPaise,
    required String pin,
    required String idempotencyKey,
    String memo = '',
  }) =>
      _post(
        '/api/v1/payments/direct',
        {
          'recipientUpi': recipientUpi,
          'amountPaise': amountPaise,
          'pin': pin,
          'idempotencyKey': idempotencyKey,
          'memo': memo,
        },
        jwt: jwt,
      );

  Future<ApiResponse?> settleMeshEnvelope({
    required String payloadJson,
    required String signatureB64,
    required String senderPublicKeyB64,
  }) =>
      _post('/api/v1/mesh/settle', {
        'payload': payloadJson,
        'signatureB64': signatureB64,
        'senderPublicKeyB64': senderPublicKeyB64,
      });

  Future<ApiResponse?> _get(String path, {String? jwt}) async {
    if (!isConfigured) return null;
    try {
      final resp = await _client.get(_uri(path), headers: _headers(jwt: jwt)).timeout(timeout);
      return ApiResponse(resp.statusCode, _decode(resp.body));
    } catch (_) {
      return null;
    }
  }

  Future<ApiResponse?> _post(String path, Map<String, dynamic> body, {String? jwt}) async {
    if (!isConfigured) return null;
    try {
      final resp = await _client
          .post(_uri(path), headers: _headers(jwt: jwt), body: jsonEncode(body))
          .timeout(timeout);
      return ApiResponse(resp.statusCode, _decode(resp.body));
    } catch (_) {
      return null;
    }
  }

  Map<String, dynamic> _decode(String raw) {
    if (raw.isEmpty) return const {};
    try {
      final d = jsonDecode(raw);
      return d is Map<String, dynamic> ? d : const {};
    } catch (_) {
      return const {};
    }
  }
}
