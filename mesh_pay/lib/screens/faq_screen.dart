import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/neopop_theme.dart';
import '../widgets/neopop_components.dart';

class FaqScreen extends StatelessWidget {
  final VoidCallback onClose;
  final VoidCallback onReplayOnboarding;

  const FaqScreen({
    super.key,
    required this.onClose,
    required this.onReplayOnboarding,
  });

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: NeoPopColors.black,
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 20, 8),
                child: Row(
                  children: [
                    CornerIconButton(icon: Icons.close, onTap: onClose),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text('HELP & FAQ', style: NeoPopType.labelMedium.copyWith(color: NeoPopColors.textPrimary)),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      RichText(
                        text: TextSpan(
                          style: NeoPopType.displayMedium.copyWith(fontSize: 24),
                          children: [
                            const TextSpan(text: "we know offline mesh is new. here's how "),
                            TextSpan(text: 'MeshPay', style: TextStyle(color: NeoPopColors.accent)),
                            const TextSpan(text: ' makes it work.'),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),
                      const _ExpandableQuestion(
                        question: 'How do offline mesh payments work?',
                        badge: 'CORE',
                        body: 'When internet is off, MeshPay seals your payment into an AES-256-GCM packet and drops it onto Layer A. Every 1.5 seconds, nodes gossip the packet (Layer A → Layer B → Layer C → Bridge). Once the Bridge receives it, it uploads the ciphertext to the server for settlement.',
                      ),
                      const _ExpandableQuestion(
                        question: 'Can relay phones read or tamper with my payment?',
                        body: 'No. Relays only handle encrypted ciphertext (AES-256-GCM) bound to the transaction ID via Additional Authenticated Data (AAD). Flipping even a single bit fails the GCM authentication tag and the server rejects the packet.',
                      ),
                      const _ExpandableQuestion(
                        question: 'What stops duplicate or replay uploads?',
                        body: 'Before decrypting, the server computes SHA-256(ciphertext) and claims that hash. Duplicate uploads from other relay paths are immediately rejected with HTTP 409, and each packet also carries an expiry timestamp and hop TTL (starting at 5).',
                      ),
                      const _ExpandableQuestion(
                        question: 'How is my UPI PIN protected?',
                        body: 'Your 4-digit PIN is hashed with a random 16-byte salt using PBKDF2-HMAC-SHA256 (120,000 rounds) and verified using constant-time comparison. The Pay and Balance screens clear PIN input after every session.',
                      ),
                      const _ExpandableQuestion(
                        question: 'Why did my payment fail?',
                        accentColor: NeoPopColors.danger,
                        body: 'Common reasons: wrong 4-digit UPI PIN (401), insufficient account balance (422), expired packet (410), duplicate ciphertext claim (409), or a tampered GCM authentication tag (400). You can test tamper and duplicate protections in the Mesh tab.',
                      ),
                      const _ExpandableQuestion(
                        question: 'What is the difference between Offline Mesh and Online Direct?',
                        body: 'In Offline Mesh mode, packets hop across Layer A → B → C → Bridge before settling. In Online Direct mode, your device connects straight to the server and settles immediately without gossip rounds.',
                      ),
                      const SizedBox(height: 20),
                      Container(height: 1, color: NeoPopColors.border),
                      const SizedBox(height: 20),
                      NeoPopSecondaryButton(
                        text: 'Play Onboarding Again',
                        leadingIcon: Icons.refresh,
                        onTap: onReplayOnboarding,
                      ),
                      const SizedBox(height: 24),
                      const _CookieEasterEgg(),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
}

class _ExpandableQuestion extends StatefulWidget {
  final String question;
  final String body;
  final String? badge;
  final Color accentColor;

  const _ExpandableQuestion({
    required this.question,
    required this.body,
    this.badge,
    this.accentColor = NeoPopColors.accent,
  });

  @override
  State<_ExpandableQuestion> createState() => _ExpandableQuestionState();
}

class _ExpandableQuestionState extends State<_ExpandableQuestion> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: NeoPopCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              GestureDetector(
                onTap: () {
                  HapticFeedback.selectionClick();
                  setState(() => _expanded = !_expanded);
                },
                child: Row(
                  children: [
                    Expanded(
                      child: Text(widget.question, style: NeoPopType.titleMedium.copyWith(color: widget.accentColor)),
                    ),
                    if (widget.badge != null) ...[
                      const SizedBox(width: 8),
                      Container(
                        color: widget.accentColor.withValues(alpha: 0.14),
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        child: Text(widget.badge!, style: NeoPopType.labelSmall.copyWith(color: widget.accentColor)),
                      ),
                    ],
                    const SizedBox(width: 8),
                    AnimatedRotation(
                      turns: _expanded ? 0.5 : 0.0,
                      duration: const Duration(milliseconds: 180),
                      child: const Icon(Icons.keyboard_arrow_down, color: NeoPopColors.textMuted),
                    ),
                  ],
                ),
              ),
              AnimatedSize(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOut,
                child: _expanded
                    ? Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Text(widget.body, style: NeoPopType.bodyMedium),
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      );
}

class _CookieEasterEgg extends StatefulWidget {
  const _CookieEasterEgg();

  @override
  State<_CookieEasterEgg> createState() => _CookieEasterEggState();
}

class _CookieEasterEggState extends State<_CookieEasterEgg> {
  bool _taken = false;

  @override
  Widget build(BuildContext context) => Column(
        children: [
          GestureDetector(
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() => _taken = !_taken);
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Text(
                _taken ? '(tap to put it back)' : "here's a cookie for you :)",
                style: NeoPopType.labelMedium.copyWith(color: NeoPopColors.accent),
              ),
            ),
          ),
          AnimatedScale(
            scale: _taken ? 1.0 : 0.0,
            duration: const Duration(milliseconds: 280),
            curve: Curves.elasticOut,
            child: _taken ? const Text('🍪', style: TextStyle(fontSize: 72)) : const SizedBox.shrink(),
          ),
        ],
      );
}
