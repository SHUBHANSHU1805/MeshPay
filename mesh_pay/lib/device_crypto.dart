import 'dart:convert';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Per-device asymmetric cryptography (Ed25519) backed by hardware-protected
/// storage (Android Keystore / iOS Keychain via `flutter_secure_storage`).
class DeviceCrypto {
  DeviceCrypto({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  static const _seedKey = 'meshpay_ed25519_seed_b64';
  static const _jwtKey = 'meshpay_jwt_token';

  final FlutterSecureStorage _storage;
  final Ed25519 _ed25519 = Ed25519();

  SimpleKeyPair? _keyPair;
  String? _publicKeyB64;
  String? _jwt;

  String? get publicKeyB64 => _publicKeyB64;
  String? get jwt => _jwt;

  Future<void> init() async {
    try {
      final savedSeed = await _storage.read(key: _seedKey);
      if (savedSeed != null && savedSeed.isNotEmpty) {
        final seed = base64Decode(savedSeed);
        _keyPair = await _ed25519.newKeyPairFromSeed(seed);
      } else {
        final generated = await _ed25519.newKeyPair();
        final seed = await generated.extractPrivateKeyBytes();
        _keyPair = generated;
        await _storage.write(key: _seedKey, value: base64Encode(seed));
      }
      _jwt = await _storage.read(key: _jwtKey);
    } catch (_) {
      // Safe fallback for unit tests / headless environments without Keystore channel.
      _keyPair ??= await _ed25519.newKeyPair();
    }
    final pub = await _keyPair!.extractPublicKey();
    _publicKeyB64 = base64Encode(pub.bytes);
  }

  Future<String> signBase64(List<int> messageBytes) async {
    if (_keyPair == null) await init();
    final sig = await _ed25519.sign(messageBytes, keyPair: _keyPair!);
    return base64Encode(sig.bytes);
  }

  Future<bool> verifyBase64({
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

  Future<void> saveJwt(String? token) async {
    _jwt = token;
    try {
      if (token == null || token.isEmpty) {
        await _storage.delete(key: _jwtKey);
      } else {
        await _storage.write(key: _jwtKey, value: token);
      }
    } catch (_) {}
  }
}
