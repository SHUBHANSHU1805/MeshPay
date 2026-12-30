import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../backend.dart';
import '../theme/neopop_theme.dart';
import '../widgets/neopop_components.dart';
import 'onboarding_screen.dart';

class SettingsScreen extends StatelessWidget {
  final VoidCallback onOpenHistory;
  final VoidCallback onOpenFaq;
  final VoidCallback onOpenLegal;
  final VoidCallback onSwitchAccount;
  final VoidCallback onReplayOnboarding;

  const SettingsScreen({
    super.key,
    required this.onOpenHistory,
    required this.onOpenFaq,
    required this.onOpenLegal,
    required this.onSwitchAccount,
    required this.onReplayOnboarding,
  });

  Future<void> _changePin(BuildContext context) async {
    final old = await showNeoPopPinDialog(context, 'Current UPI PIN');
    if (old == null || !context.mounted) return;
    if (!await B.checkPin(B.me, old)) {
      if (context.mounted) showNeoPopSnack(context, 'Wrong PIN');
      return;
    }
    if (!context.mounted) return;
    final next = await showNeoPopPinDialog(context, 'New 4-digit PIN');
    if (next == null || !context.mounted) return;
    await B.setPin(B.me, next);
    if (context.mounted) showNeoPopSnack(context, 'PIN changed');
  }

  Future<void> _configureServer(BuildContext context) async {
    final ctrl = TextEditingController(text: B.api.baseUrl);
    final pubKey = B.deviceCrypto.publicKeyB64 ?? 'Not generated yet';
    final shortKey = pubKey.length > 20 ? '${pubKey.substring(0, 20)}…' : pubKey;
    final saved = await showDialog<String>(
      context: context,
      builder: (dc) => AlertDialog(
        backgroundColor: NeoPopColors.surfaceHigh,
        shape: const RoundedRectangleBorder(side: BorderSide(color: NeoPopColors.border)),
        title: Text('Backend Server & Key', style: NeoPopType.titleLarge),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Ed25519 Device Key: $shortKey', style: NeoPopType.mono.copyWith(fontSize: 11, color: NeoPopColors.accent)),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              cursorColor: NeoPopColors.accent,
              style: NeoPopType.bodyMedium.copyWith(color: NeoPopColors.textPrimary),
              decoration: const InputDecoration(
                labelText: 'Backend URL (optional)',
                hintText: 'http://192.168.1.10:8080',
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
            onPressed: () => Navigator.pop(dc, ctrl.text),
            child: Text('Save', style: NeoPopType.labelLarge.copyWith(color: NeoPopColors.accent)),
          ),
        ],
      ),
    );
    if (saved != null) {
      await B.setServerUrl(saved);
      if (context.mounted) {
        showNeoPopSnack(context, 'Server: ${B.serverStatus ?? 'Updated'}');
      }
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: B,
        builder: (context, _) => SafeArea(
          bottom: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Settings', style: NeoPopType.displayLarge),
                const SizedBox(height: 24),
                NeoPopCard(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        color: NeoPopColors.accent,
                        alignment: Alignment.center,
                        child: Text(
                          B.cur.name[0],
                          style: NeoPopType.headlineLarge.copyWith(color: NeoPopColors.black),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(B.cur.name, style: NeoPopType.titleLarge),
                            const SizedBox(height: 2),
                            Text(B.cur.upi, style: NeoPopType.mono.copyWith(color: NeoPopColors.textSecondary)),
                          ],
                        ),
                      ),
                      GestureDetector(
                        onTap: onSwitchAccount,
                        child: Container(
                          color: NeoPopColors.accent.withValues(alpha: 0.14),
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          child: Text('SWITCH', style: NeoPopType.labelSmall.copyWith(color: NeoPopColors.accent)),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 28),
                Text('MODE', style: NeoPopType.labelMedium.copyWith(color: NeoPopColors.accent)),
                const SizedBox(height: 12),
                _ModeOption(
                  label: 'Offline Mesh',
                  description: 'Default. Encrypts payments with AES-256-GCM and gossips across mesh layers (Layer A → B → C → Bridge).',
                  selected: !B.online,
                  onTap: () => B.setOnline(false),
                ),
                const SizedBox(height: 10),
                _ModeOption(
                  label: 'Online Direct',
                  description: 'Phone has internet. Settles encrypted transactions straight with the server without mesh hops.',
                  selected: B.online,
                  onTap: () => B.setOnline(true),
                ),
                const SizedBox(height: 28),
                const _Hairline(),
                const SizedBox(height: 24),
                _ShortcutRow(
                  icon: Icons.lock_outline,
                  title: 'Change UPI PIN',
                  subtitle: 'Salted PBKDF2 hash (120,000 rounds)',
                  onTap: () => _changePin(context),
                ),
                const SizedBox(height: 10),
                _ShortcutRow(
                  icon: Icons.cloud_sync_outlined,
                  title: 'Backend Server & Device Key',
                  subtitle: B.serverStatus ?? (B.api.isConfigured ? B.api.baseUrl : 'Offline only · Ed25519 key ready'),
                  onTap: () => _configureServer(context),
                ),
                const SizedBox(height: 10),
                _ShortcutRow(
                  icon: Icons.history,
                  title: 'Transaction History',
                  subtitle: 'Past payments & mesh replies',
                  onTap: onOpenHistory,
                ),
                const SizedBox(height: 24),
                const _Hairline(),
                const SizedBox(height: 24),
                _ShortcutRow(
                  icon: Icons.help_outline,
                  title: 'Help & FAQ',
                  subtitle: 'Mesh protocol, security & failure troubleshooting',
                  onTap: onOpenFaq,
                ),
                const SizedBox(height: 10),
                _ShortcutRow(
                  icon: Icons.privacy_tip_outlined,
                  title: 'Legal',
                  subtitle: 'Privacy Policy & Terms of Use',
                  onTap: onOpenLegal,
                ),
                const SizedBox(height: 10),
                _ShortcutRow(
                  icon: Icons.refresh,
                  title: 'Play Onboarding Again',
                  subtitle: 'Walk through the MeshPay intro & node picker',
                  onTap: onReplayOnboarding,
                ),
                const SizedBox(height: 28),
                const _Hairline(),
                const SizedBox(height: 24),
                Text('ABOUT', style: NeoPopType.labelMedium.copyWith(color: NeoPopColors.accent)),
                const SizedBox(height: 12),
                const MeshPayWordmark(),
                const SizedBox(height: 4),
                Text('Version 1.0.0 · Offline Mesh UPI', style: NeoPopType.bodySmall),
                const SizedBox(height: 16),
                NeoPopCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('HOW IT STAYS SAFE', style: NeoPopType.labelSmall.copyWith(color: NeoPopColors.accent)),
                      const SizedBox(height: 10),
                      Text(
                        '• AES-256-GCM with transaction ID AAD seals each payment; relays see only ciphertext.\n'
                        '• PINs are stored as salted PBKDF2-HMAC-SHA256 hashes (120,000 rounds) with constant-time compare.\n'
                        '• Server claims SHA-256(ciphertext) first, so duplicates settle once.\n'
                        '• Each packet carries a TTL that drops by 1 per hop.',
                        style: NeoPopType.bodySmall.copyWith(color: NeoPopColors.textSecondary, height: 1.6),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}

class _Hairline extends StatelessWidget {
  const _Hairline();

  @override
  Widget build(BuildContext context) => Container(height: 1, color: NeoPopColors.border);
}

class _ModeOption extends StatelessWidget {
  final String label;
  final String description;
  final bool selected;
  final VoidCallback onTap;

  const _ModeOption({
    required this.label,
    required this.description,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: () {
          if (!selected) {
            HapticFeedback.selectionClick();
            onTap();
          }
        },
        child: NeoPopCard(
          borderColor: selected ? NeoPopColors.accent : NeoPopColors.border,
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 20,
                height: 20,
                color: selected ? NeoPopColors.accent : NeoPopColors.surface,
                alignment: Alignment.center,
                child: selected ? Container(width: 10, height: 10, color: NeoPopColors.black) : null,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: NeoPopType.titleLarge),
                    const SizedBox(height: 2),
                    Text(description, style: NeoPopType.bodySmall),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
}

class _ShortcutRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _ShortcutRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: NeoPopCard(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                color: NeoPopColors.surface,
                alignment: Alignment.center,
                child: Icon(icon, size: 20, color: NeoPopColors.accent),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: NeoPopType.titleMedium),
                    const SizedBox(height: 2),
                    Text(subtitle, style: NeoPopType.bodySmall),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: NeoPopColors.textMuted),
            ],
          ),
        ),
      );
}
