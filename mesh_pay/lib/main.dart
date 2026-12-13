import 'package:flutter/material.dart';
import 'backend.dart';
import 'screens/balance_screen.dart';
import 'screens/faq_screen.dart';
import 'screens/history_screen.dart';
import 'screens/legal_screen.dart';
import 'screens/login_screen.dart';
import 'screens/mesh_screen.dart';
import 'screens/onboarding_screen.dart';
import 'screens/pay_screen.dart';
import 'screens/scan_screen.dart';
import 'screens/settings_screen.dart';
import 'theme/neopop_theme.dart';
import 'widgets/neopop_components.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await B.init();
  runApp(const MeshPayApp());
}

class MeshPayApp extends StatelessWidget {
  const MeshPayApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'MeshPay',
        debugShowCheckedModeBanner: false,
        theme: buildNeoPopTheme(),
        home: ListenableBuilder(
          listenable: B,
          builder: (context, _) => B.onboardingDone
              ? const MainScaffold()
              : OnboardingScreen(onComplete: B.completeOnboarding),
        ),
      );
}

class MainScaffold extends StatefulWidget {
  const MainScaffold({super.key});

  @override
  State<MainScaffold> createState() => _MainScaffoldState();
}

class _MainScaffoldState extends State<MainScaffold> {
  static const _navItems = [
    NeoPopNavItem('Pay', Icons.payments),
    NeoPopNavItem('Mesh', Icons.hub),
    NeoPopNavItem('Balance', Icons.account_balance),
    NeoPopNavItem('Settings', Icons.settings),
  ];

  bool _payRunning = false;
  bool _balanceRunning = false;

  @override
  void initState() {
    super.initState();
    B.addListener(_onBackendUpdate);
    B.startNearbyIfPermitted();
  }

  @override
  void dispose() {
    B.removeListener(_onBackendUpdate);
    super.dispose();
  }

  void _onBackendUpdate() {
    final msg = B.incomingBanner;
    if (msg != null && mounted) {
      B.dismissIncomingBanner();
      showNeoPopSnack(context, msg);
    }
  }

  void _openHistory() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (rc) => HistoryScreen(
          onClose: () => Navigator.pop(rc),
          onPay: () {
            B.tab.value = 0;
            Navigator.pop(rc);
          },
          onPayAgain: (txn) {
            B.goPay(txn);
            Navigator.pop(rc);
          },
        ),
      ),
    );
  }

  void _openFaq() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (rc) => FaqScreen(
          onClose: () => Navigator.pop(rc),
          onReplayOnboarding: () {
            Navigator.pop(rc);
            B.replayOnboarding();
          },
        ),
      ),
    );
  }

  void _openLegal() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (rc) => LegalScreen(onClose: () => Navigator.pop(rc))),
    );
  }

  void _openScan() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (rc) => ScanScreen(
          onClose: () => Navigator.pop(rc),
          onOpenFaq: _openFaq,
          onScanned: (data) {
            B.prefillUpi = data.vpa;
            if (data.amount != null) B.prefillAmt = double.tryParse(data.amount!);
            if (data.note != null) B.prefillMemo = data.note;
            B.tab.value = 0;
            B.log('QR decoded: ${data.vpa}');
            Navigator.pop(rc);
          },
        ),
      ),
    );
  }

  void _openAccountSwitcher() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (rc) => AccountSwitchScreen(onDone: () => Navigator.pop(rc)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hideBottomNav = _payRunning || _balanceRunning;
    return ValueListenableBuilder<int>(
      valueListenable: B.tab,
      builder: (context, index, _) => Scaffold(
        backgroundColor: NeoPopColors.black,
        body: IndexedStack(
          index: index,
          children: [
            PayScreen(
              onNavigateScan: _openScan,
              onNavigateHistory: _openHistory,
              onNavigateFaq: _openFaq,
              onNavigateMesh: () => B.tab.value = 1,
              onSessionRunningChanged: (v) {
                if (_payRunning != v) setState(() => _payRunning = v);
              },
            ),
            const MeshScreen(),
            BalanceScreen(
              onOpenHistory: _openHistory,
              onSessionRunningChanged: (v) {
                if (_balanceRunning != v) setState(() => _balanceRunning = v);
              },
            ),
            SettingsScreen(
              onOpenHistory: _openHistory,
              onOpenFaq: _openFaq,
              onOpenLegal: _openLegal,
              onSwitchAccount: _openAccountSwitcher,
              onReplayOnboarding: B.replayOnboarding,
            ),
          ],
        ),
        bottomNavigationBar: hideBottomNav
            ? null
            : NeoPopBottomNav(
                items: _navItems,
                selectedIndex: index,
                onSelect: (i) => B.tab.value = i,
              ),
      ),
    );
  }
}
