import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../backend.dart';
import '../theme/neopop_theme.dart';
import '../widgets/neopop_components.dart';

class OnboardingScreen extends StatefulWidget {
  final VoidCallback onComplete;

  const OnboardingScreen({super.key, required this.onComplete});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _pager = PageController();
  int _page = 0;
  bool _accountVerified = false;

  static const _totalPages = 4;

  @override
  void initState() {
    super.initState();
    _accountVerified = B.cur.hash != null;
  }

  @override
  void dispose() {
    _pager.dispose();
    super.dispose();
  }

  Future<void> _selectAndVerifyAccount(Account a) async {
    if (a.hash == null) {
      final p1 = await showNeoPopPinDialog(context, 'Create your 4-digit UPI PIN');
      if (p1 == null || !mounted) return;
      final p2 = await showNeoPopPinDialog(context, 'Confirm UPI PIN');
      if (!mounted) return;
      if (p2 != p1) {
        showNeoPopSnack(context, 'PINs did not match');
        return;
      }
      await B.setPin(a.id, p1);
    } else {
      final p = await showNeoPopPinDialog(context, 'Enter UPI PIN for ${a.name}');
      if (p == null || !mounted) return;
      if (!await B.checkPin(a.id, p)) {
        if (mounted) showNeoPopSnack(context, 'Wrong PIN');
        return;
      }
    }
    if (!mounted) return;
    B.selectAccount(a.id);
    setState(() => _accountVerified = true);
    _pager.animateToPage(3, duration: const Duration(milliseconds: 280), curve: Curves.easeOut);
  }

  void _onNext() {
    if (_page == 2 && !_accountVerified) {
      showNeoPopSnack(context, 'Select an account and verify your PIN to continue');
      return;
    }
    if (_page == _totalPages - 1) {
      widget.onComplete();
    } else {
      _pager.animateToPage(_page + 1, duration: const Duration(milliseconds: 280), curve: Curves.easeOut);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: NeoPopColors.black,
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: PageView(
                  controller: _pager,
                  physics: (_page == 2 && !_accountVerified) ? const NeverScrollableScrollPhysics() : null,
                  onPageChanged: (i) => setState(() => _page = i),
                  children: [
                    const _WelcomePage(),
                    const _MeshExplainerPage(),
                    _AccountSetupPage(
                      accountVerified: _accountVerified,
                      onSelect: _selectAndVerifyAccount,
                    ),
                    const _ReadyPage(),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              _PageIndicator(current: _page, total: _totalPages),
              const SizedBox(height: 16),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: NeoPopPrimaryButton(
                  text: switch (_page) {
                    0 => 'Continue',
                    1 => 'Got It',
                    2 => _accountVerified ? 'Next' : 'Select Account Above',
                    _ => "Let's Pay",
                  },
                  onTap: (_page == 2 && !_accountVerified) ? null : _onNext,
                ),
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      );
}

class _PageIndicator extends StatelessWidget {
  final int current;
  final int total;

  const _PageIndicator({required this.current, required this.total});

  @override
  Widget build(BuildContext context) => Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < total; i++) ...[
            AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOut,
              width: i == current ? 24 : 6,
              height: 6,
              color: i == current ? NeoPopColors.accent : NeoPopColors.border,
            ),
            if (i < total - 1) const SizedBox(width: 6),
          ],
        ],
      );
}

class _WelcomePage extends StatefulWidget {
  const _WelcomePage();

  @override
  State<_WelcomePage> createState() => _WelcomePageState();
}

class _WelcomePageState extends State<_WelcomePage> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))..repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                AnimatedBuilder(
                  animation: _pulse,
                  builder: (context, _) => Opacity(
                    opacity: 0.55 + 0.45 * _pulse.value,
                    child: Container(width: 14, height: 14, color: NeoPopColors.accent),
                  ),
                ),
                const SizedBox(width: 10),
                Text('OFFLINE MESH UPI', style: NeoPopType.labelMedium.copyWith(color: NeoPopColors.accent)),
              ],
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Text('Mesh', style: NeoPopType.displayLarge.copyWith(fontSize: 54, color: NeoPopColors.accent)),
                Text('Pay', style: NeoPopType.displayLarge.copyWith(fontSize: 54)),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'Pay over UPI without internet. Encrypted packets hop across nearby phones until a bridge reaches the server.',
              style: NeoPopType.bodyLarge.copyWith(color: NeoPopColors.textSecondary),
            ),
          ],
        ),
      );
}

class _MeshExplainerPage extends StatelessWidget {
  const _MeshExplainerPage();

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 24),
            Text('WHY MESH', style: NeoPopType.labelMedium.copyWith(color: NeoPopColors.accent)),
            const SizedBox(height: 8),
            Text('Gossip makes UPI work without data.', style: NeoPopType.displayMedium),
            const SizedBox(height: 20),
            NeoPopCard(
              child: Text(
                'Each offline payment is sealed with AES-256-GCM and gossiped hop-by-hop across nearby nodes (Layer A → B → C → Bridge). Relays only see ciphertext, TTL prevents infinite loops, and the server claims SHA-256(ciphertext) first so duplicates settle once.',
                style: NeoPopType.bodyLarge.copyWith(color: NeoPopColors.textSecondary),
              ),
            ),
            const SizedBox(height: 16),
            const Row(
              children: [
                Expanded(child: _FeaturePill('AES-256-GCM', true)),
                SizedBox(width: 12),
                Expanded(child: _FeaturePill('PBKDF2 PIN', true)),
              ],
            ),
            const SizedBox(height: 8),
            const Row(
              children: [
                Expanded(child: _FeaturePill('TTL GOSSIP', true)),
                SizedBox(width: 12),
                Expanded(child: _FeaturePill('SHA-256 DEDUP', true)),
              ],
            ),
          ],
        ),
      );
}

class _FeaturePill extends StatelessWidget {
  final String name;
  final bool supported;

  const _FeaturePill(this.name, this.supported);

  @override
  Widget build(BuildContext context) => Container(
        color: NeoPopColors.surfaceHigh,
        padding: const EdgeInsets.symmetric(vertical: 14),
        alignment: Alignment.center,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(width: 8, height: 8, color: supported ? NeoPopColors.success : NeoPopColors.danger),
            const SizedBox(width: 8),
            Text(name, style: NeoPopType.labelMedium.copyWith(color: NeoPopColors.textPrimary)),
          ],
        ),
      );
}

class _AccountSetupPage extends StatelessWidget {
  final bool accountVerified;
  final ValueChanged<Account> onSelect;

  const _AccountSetupPage({required this.accountVerified, required this.onSelect});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: B,
        builder: (context, _) => SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                color: NeoPopColors.accent.withValues(alpha: 0.14),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                child: Text('⚡ ACCOUNT & PIN', style: NeoPopType.labelSmall.copyWith(color: NeoPopColors.accent)),
              ),
              const SizedBox(height: 12),
              Text('SELECT ACCOUNT', style: NeoPopType.labelMedium.copyWith(color: NeoPopColors.accent)),
              const SizedBox(height: 8),
              Text('Pick your MeshPay node and set your 4-digit PIN', style: NeoPopType.displayMedium),
              const SizedBox(height: 20),
              for (final a in B.acc.values) ...[
                GestureDetector(
                  onTap: () => onSelect(a),
                  child: NeoPopCard(
                    borderColor: (accountVerified && B.me == a.id) ? NeoPopColors.accent : NeoPopColors.border,
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          color: NeoPopColors.accent,
                          alignment: Alignment.center,
                          child: Text(a.name[0], style: NeoPopType.headlineLarge.copyWith(color: NeoPopColors.black)),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(a.name, style: NeoPopType.titleMedium),
                              const SizedBox(height: 2),
                              Text(
                                '${a.upi}  ·  ${a.hash == null ? 'create PIN' : (accountVerified && B.me == a.id ? 'verified' : 'enter PIN')}',
                                style: NeoPopType.bodySmall.copyWith(
                                  color: (accountVerified && B.me == a.id) ? NeoPopColors.success : NeoPopColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          (accountVerified && B.me == a.id) ? Icons.check_circle : Icons.chevron_right,
                          color: (accountVerified && B.me == a.id) ? NeoPopColors.success : NeoPopColors.accent,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
            ],
          ),
        ),
      );
}

class _ReadyPage extends StatelessWidget {
  const _ReadyPage();

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 96,
              height: 96,
              color: NeoPopColors.accent,
              alignment: Alignment.center,
              child: const Icon(Icons.check, color: NeoPopColors.black, size: 48),
            ),
            const SizedBox(height: 28),
            Text("YOU'RE SET", style: NeoPopType.labelMedium.copyWith(color: NeoPopColors.accent)),
            const SizedBox(height: 8),
            Text('Time to pay.', style: NeoPopType.displayLarge, textAlign: TextAlign.center),
          ],
        ),
      );
}

/// Shared NeoPOP 4-digit PIN dialog for account login, PIN creation, and PIN change.
Future<String?> showNeoPopPinDialog(BuildContext context, String title) {
  final ctl = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (dc) => StatefulBuilder(
      builder: (dc, setModalState) => AlertDialog(
        backgroundColor: NeoPopColors.surfaceHigh,
        shape: const RoundedRectangleBorder(side: BorderSide(color: NeoPopColors.border)),
        title: Text(title, style: NeoPopType.titleLarge),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            PinBoxes(value: ctl.text, length: 4),
            const SizedBox(height: 12),
            TextField(
              controller: ctl,
              autofocus: true,
              obscureText: true,
              maxLength: 4,
              keyboardType: TextInputType.number,
              textAlign: TextAlign.center,
              cursorColor: NeoPopColors.accent,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              onChanged: (v) {
                setModalState(() {});
                if (v.length == 4) {
                  Navigator.pop(dc, v);
                }
              },
              decoration: const InputDecoration(
                counterText: '',
                hintText: '4 digits',
                hintStyle: TextStyle(color: NeoPopColors.textMuted),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dc),
            child: Text('Cancel', style: NeoPopType.labelLarge.copyWith(color: NeoPopColors.textSecondary)),
          ),
          TextButton(
            onPressed: () {
              if (ctl.text.length == 4) Navigator.pop(dc, ctl.text);
            },
            child: Text('OK', style: NeoPopType.labelLarge.copyWith(color: NeoPopColors.accent)),
          ),
        ],
      ),
    ),
  );
}
