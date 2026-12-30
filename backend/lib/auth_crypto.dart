import 'dart:convert';
import 'dart:math';
import 'package:cryptography/cryptography.dart';

class AuthCrypto {
  AuthCrypto({List<int>? jwtSecret})
      : _jwtSecret = SecretKey(
          jwtSecret ?? utf8.encode('meshpay-dev-jwt-secret-change-in-production'),
        );

  final SecretKey _jwtSecret;
  final _hmac = Hmac.sha256();
  final _sha256 = Sha256();
  final _ed25519 = Ed25519();
  final _pbkdf2 = Pbkdf2(macAlgorithm: Hmac.sha256(), iterations: 120000, bits: 256);
  final _rnd = Random.secure();

  List<int> randomBytes(int n) => List<int>.generate(n, (_) => _rnd.nextInt(256));

  Future<List<int>> hashPin(String pin, List<int> salt) async {
    final key = await _pbkdf2.deriveKeyFromPassword(password: pin, nonce: salt);
    return key.extractBytes();
  }

  bool constantTimeEquals(List<int> a, List<int> b) {
    var diff = a.length ^ b.length;
    final len = a.length < b.length ? a.length : b.length;
    for (var i = 0; i < len; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }

  Future<String> sha256Hex(List<int> bytes) async {
    final digest = await _sha256.hash(bytes);
    return digest.bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  /// Verifies an Ed25519 signature over canonical UTF-8 payload bytes.
  Future<bool> verifyEd25519({
    required List<int> messageBytes,
    required String signatureB64,
    required String publicKeyB64,
  }) async {
    try {
      final sigBytes = base64Decode(signatureB64);
      final pubBytes = base64Decode(publicKeyB64);
      final pubKey = SimplePublicKey(pubBytes, type: KeyPairType.ed25519);
      return await _ed25519.verify(
        messageBytes,
        signature: Signature(sigBytes, publicKey: pubKey),
      );
    } catch (_) {
      return false;
    }
  }

  /// Signs a minimal HS256 JWT access token.
  Future<String> signJwt({
    required String userId,
    required String upiId,
    Duration ttl = const Duration(hours: 24),
  }) async {
    final header = _b64Url(utf8.encode(jsonEncode({'alg': 'HS256', 'typ': 'JWT'})));
    final exp = DateTime.now().add(ttl).millisecondsSinceEpoch ~/ 1000;
    final payload = _b64Url(utf8.encode(jsonEncode({'sub': userId, 'upi': upiId, 'exp': exp})));
    final signingInput = '$header.$payload';
    final mac = await _hmac.calculateMac(utf8.encode(signingInput), secretKey: _jwtSecret);
    return '$signingInput.${_b64Url(mac.bytes)}';
  }

  /// Verifies an HS256 JWT and returns its claims map, or null if invalid/expired.
  Future<Map<String, dynamic>?> verifyJwt(String token) async {
    final parts = token.split('.');
    if (parts.length != 3) return null;
    try {
      final signingInput = '${parts[0]}.${parts[1]}';
      final expectedMac = await _hmac.calculateMac(utf8.encode(signingInput), secretKey: _jwtSecret);
      final actualMac = base64Url.decode(_padB64Url(parts[2]));
      if (!constantTimeEquals(expectedMac.bytes, actualMac)) return null;

      final claims = jsonDecode(utf8.decode(base64Url.decode(_padB64Url(parts[1])))) as Map<String, dynamic>;
      final exp = (claims['exp'] as num?)?.toInt() ?? 0;
      final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      if (now >= exp) return null;
      return claims;
    } catch (_) {
      return null;
    }
  }

  String _b64Url(List<int> bytes) => base64UrlEncode(bytes).replaceAll('=', '');

  String _padB64Url(String input) {
    final rem = input.length % 4;
    if (rem == 0) return input;
    return input + ('=' * (4 - rem));
  }
}
