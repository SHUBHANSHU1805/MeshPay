import 'dart:convert';
import 'dart:io';
import 'package:shelf/shelf_io.dart' as io;
import 'package:meshpay_backend/auth_crypto.dart';
import 'package:meshpay_backend/ledger_store.dart';
import 'package:meshpay_backend/server.dart';

Future<void> main() async {
  final port = int.tryParse(Platform.environment['PORT'] ?? '') ?? 8080;
  final secretEnv = Platform.environment['MESHPAY_JWT_SECRET'];
  final crypto = AuthCrypto(jwtSecret: secretEnv != null ? utf8.encode(secretEnv) : null);
  final store = LedgerStore(crypto);
  await store.seedSandboxUsers();

  final server = await io.serve(buildMeshPayHandler(crypto: crypto, store: store), InternetAddress.anyIPv4, port);
  stdout.writeln('MeshPay backend listening on http://${server.address.host}:${server.port}');
  if (secretEnv == null) {
    stdout.writeln('WARNING: Using default dev JWT secret. Set MESHPAY_JWT_SECRET in production.');
  }
}
