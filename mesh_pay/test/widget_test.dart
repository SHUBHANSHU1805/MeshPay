import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mesh_pay/backend.dart';
import 'package:mesh_pay/main.dart';
import 'package:mesh_pay/widgets/neopop_components.dart';

void main() {
  group('UPI URI parser', () {
    test('parses full upi://pay URI', () {
      final parsed = parseUpiUri('upi://pay?pa=shubhanshu@meshpay&pn=Shubhanshu&am=250&tn=Coffee');
      expect(parsed, isNotNull);
      expect(parsed!.vpa, 'shubhanshu@meshpay');
      expect(parsed.payeeName, 'Shubhanshu');
      expect(parsed.amount, '250');
      expect(parsed.note, 'Coffee');
    });

    test('parses bare UPI ID and rejects invalid strings', () {
      expect(parseUpiUri('shikhar@meshpay')?.vpa, 'shikhar@meshpay');
      expect(parseUpiUri('not a valid upi'), isNull);
      expect(parseUpiUri(''), isNull);
    });
  });

  group('MeshPay backend crypto & settlement', () {
    setUp(() async {
      await B.init(loadPersisted: false);
      B.txns.clear();
      B.logs.clear();
      B.settled.clear();
      B.inflight.clear();
      B.uploaded.clear();
      B.claimed.clear();
      B.acked.clear();
      B.relayPool.clear();
      for (final box in B.inbox) {
        box.clear();
      }
      B.acc['A']!.bal = 5000;
      B.acc['B']!.bal = 3000;
      B.acc['B']!.salt = null;
      B.acc['B']!.hash = null;
      B.me = 'A';
      await B.setPin('A', '1234');
    });

    test('online direct payment settles and updates balances', () async {
      B.online = true;
      final txId = await B.pay('B', 200, '1234', 'Lunch');
      final txn = B.txns.firstWhere((t) => t.tx == txId);
      expect(txn.status, 'SUCCESS');
      expect(B.acc['A']!.bal, 4800);
      expect(B.acc['B']!.bal, 3200);
    });

    test('offline payment seals packet and rejects tamper & duplicate', () async {
      B.online = false;
      final txId = await B.pay('B', 150, '1234', 'Chai');
      final txn = B.txns.firstWhere((t) => t.tx == txId);
      expect(txn.status, 'PENDING');
      expect(B.inbox[0].length, 1);

      // Advance gossip manually until packet reaches Bridge (inbox[3])
      B.gossip();
      B.gossip();
      B.gossip();
      expect(B.inbox[3].any((p) => p.tx == txId), isTrue);

      // Tamper test on a cloned packet fails GCM tag check
      final p = B.inbox[3].firstWhere((x) => x.tx == txId);
      final bad = Packet(p.tx, p.iv, <int>[...p.ct]..[0] ^= 1, p.mac);
      final tamperRes = await B.settle(bad);
      expect(tamperRes.code, 400);

      // Legitimate settle succeeds once, duplicate fails with 409
      final okRes = await B.settle(p);
      expect(okRes.code, 200);
      final dupRes = await B.settle(p);
      expect(dupRes.code, 409);

      // Clean up periodic timer
      B.timer?.cancel();
      B.timer = null;
    });

    test('remote P2P packet from another phone credits Anjaney once and rejects replay', () async {
      // Simulate Phone 1 (Shubhanshu = B) sealing a packet with his own PBKDF2 hash
      final saltB = B.rb(16);
      final hashB = await B.hashPin('4321', saltB);
      final now = DateTime.now().millisecondsSinceEpoch;
      final pkt = await B.seal({
        'tx': 'deadbeef',
        's': 'B',
        'r': 'A',
        'a': 250,
        't': now,
        'e': now + 300000,
        'n': 'nonce1',
        'pin': '4321',
        'pinSalt': saltB,
        'pinHash': hashB,
        'memo': 'Dinner',
      }, memo: 'Dinner');

      // Phone 2 (logged in as Anjaney = A, without B's local PIN) receives pkt
      B.me = 'A';
      final res1 = await B.settle(pkt, fromRemotePeer: true);
      expect(res1.code, 200);
      expect(B.acc['A']!.bal, 5250);
      expect(B.acc['B']!.bal, 2750);
      expect(B.txns.any((t) => t.tx == 'deadbeef' && t.to == 'A' && t.status == 'SUCCESS'), isTrue);

      // Replaying the same packet is dropped
      final res2 = await B.settle(pkt, fromRemotePeer: true);
      expect(res2.code, 409);
      expect(B.acc['A']!.bal, 5250);
    });

    test('createSignedMeshEnvelope signs with Ed25519 without leaking PIN', () async {
      final env = await B.createSignedMeshEnvelope(
        txId: 'tx_sig_1',
        recipientUpi: 'anjaney@meshpay',
        amountPaise: 15000,
        memo: 'Auto',
      );
      expect(env['payload']!.contains('pin'), isFalse);
      final ok = await B.deviceCrypto.verifyBase64(
        messageBytes: env['payload']!.codeUnits,
        signatureB64: env['signatureB64']!,
        publicKeyB64: env['senderPublicKeyB64']!,
      );
      expect(ok, isTrue);
    });
  });

  testWidgets('MeshPayApp renders NeoPOP onboarding flow and all main screens without layout errors',
      (WidgetTester tester) async {
    await tester.runAsync(() async {
      await B.init(loadPersisted: false);
      B.txns.clear();
      B.logs.clear();
      B.settled.clear();
      B.claimed.clear();
      B.acked.clear();
      B.relayPool.clear();
      await B.setPin('A', '1234');
    });
    B.onboardingDone = false;

    await tester.pumpWidget(const MeshPayApp());
    expect(find.text('OFFLINE MESH UPI'), findsOneWidget);
    expect(find.text('Continue'), findsOneWidget);

    // Complete onboarding -> MainScaffold
    B.completeOnboarding();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(tester.takeException(), isNull);
    expect(find.text('Offline mesh ready'), findsOneWidget);
    expect(find.text('Continue'), findsOneWidget);

    // Switch bottom nav tabs: Mesh -> Balance -> Settings -> Pay
    await tester.tap(find.descendant(of: find.byType(NeoPopBottomNav), matching: find.text('Mesh')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(tester.takeException(), isNull);
    expect(find.text('Layer A'), findsOneWidget);
    expect(find.text('Layer B'), findsOneWidget);
    expect(find.text('Layer C'), findsOneWidget);
    expect(find.text('Phone A'), findsNothing);
    expect(find.text('Test tamper attack'), findsOneWidget);

    await tester.tap(find.descendant(of: find.byType(NeoPopBottomNav), matching: find.text('Balance')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(tester.takeException(), isNull);
    expect(find.text('Check Now'), findsOneWidget);
    // Balance is blurred/hidden until the user enters their UPI PIN
    expect(find.text('₹ 5000.00'), findsNothing);
    expect(find.byType(ImageFiltered), findsOneWidget);

    await tester.tap(find.descendant(of: find.byType(NeoPopBottomNav), matching: find.text('Settings')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(tester.takeException(), isNull);
    expect(find.text('Offline Mesh'), findsOneWidget);

    // Open FAQ & Legal from Settings
    await tester.ensureVisible(find.text('Help & FAQ'));
    await tester.tap(find.text('Help & FAQ'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(tester.takeException(), isNull);
    expect(find.text('HELP & FAQ'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    await tester.ensureVisible(find.text('Legal'));
    await tester.tap(find.text('Legal'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(tester.takeException(), isNull);
    expect(find.text('Privacy Policy'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    // Back to Pay -> open Scan & History
    await tester.tap(find.descendant(of: find.byType(NeoPopBottomNav), matching: find.text('Pay')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(tester.takeException(), isNull);

    await tester.tap(find.byIcon(Icons.history));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(tester.takeException(), isNull);
    expect(find.text('no transactions yet'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    await tester.ensureVisible(find.text('Scan QR / Pick Contact'));
    await tester.tap(find.text('Scan QR / Pick Contact'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(tester.takeException(), isNull);
    expect(find.text('SCAN MESH QR'), findsOneWidget);
  });

  testWidgets('MainScaffold lays out the inline status action', (WidgetTester tester) async {
    await tester.runAsync(() async {
      await B.init(loadPersisted: false);
    });
    B.tab.value = 0;
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final errors = <FlutterErrorDetails>[];
    final prevHandler = FlutterError.onError;
    FlutterError.onError = (d) => errors.add(d);
    try {
      await tester.pumpWidget(const MaterialApp(home: MainScaffold()));
      await tester.pump();
    } finally {
      FlutterError.onError = prevHandler;
    }
    expect(errors, isEmpty, reason: errors.map((e) => e.toString()).join('\n---\n'));
  });
}
