import 'package:flutter/material.dart';
import '../backend.dart';
import '../theme/neopop_theme.dart';
import '../widgets/neopop_components.dart';
import 'onboarding_screen.dart';

class AccountSwitchScreen extends StatelessWidget {
  final VoidCallback onDone;

  const AccountSwitchScreen({super.key, required this.onDone});

  Future<void> _login(BuildContext context, Account a) async {
    if (a.hash == null) {
      final p1 = await showNeoPopPinDialog(context, 'Create your UPI PIN');
      if (p1 == null || !context.mounted) return;
      final p2 = await showNeoPopPinDialog(context, 'Confirm UPI PIN');
      if (!context.mounted) return;
      if (p2 != p1) {
        showNeoPopSnack(context, 'PINs did not match');
        return;
      }
      await B.setPin(a.id, p1);
    } else {
      final p = await showNeoPopPinDialog(context, 'Enter UPI PIN');
      if (p == null) return;
      if (!await B.checkPin(a.id, p)) {
        if (context.mounted) showNeoPopSnack(context, 'Wrong PIN');
        return;
      }
    }
    if (!context.mounted) return;
    B.selectAccount(a.id);
    onDone();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: B,
        builder: (context, _) => Scaffold(
          backgroundColor: NeoPopColors.black,
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      CornerIconButton(icon: Icons.close, onTap: onDone),
                      const SizedBox(width: 14),
                      const MeshPayWordmark(),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text('Offline UPI over a phone mesh', style: NeoPopType.bodyMedium),
                  const SizedBox(height: 32),
                  Text('SELECT ACCOUNT', style: NeoPopType.labelMedium.copyWith(color: NeoPopColors.accent)),
                  const SizedBox(height: 14),
                  for (final a in B.acc.values) ...[
                    GestureDetector(
                      onTap: () => _login(context, a),
                      child: NeoPopCard(
                        borderColor: a.id == B.me ? NeoPopColors.accent : NeoPopColors.border,
                        padding: const EdgeInsets.all(16),
                        child: Row(
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              color: NeoPopColors.accent,
                              alignment: Alignment.center,
                              child: Text(
                                a.name[0],
                                style: NeoPopType.headlineLarge.copyWith(color: NeoPopColors.black),
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(a.name, style: NeoPopType.titleMedium),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${a.upi}  ·  ${a.hash == null ? 'create PIN' : 'enter PIN'}',
                                    style: NeoPopType.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                            const Icon(Icons.chevron_right, color: NeoPopColors.accent),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                ],
              ),
            ),
          ),
        ),
      );
}
