import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/neopop_theme.dart';
import '../widgets/neopop_components.dart';

class LegalScreen extends StatefulWidget {
  final VoidCallback onClose;

  const LegalScreen({super.key, required this.onClose});

  @override
  State<LegalScreen> createState() => _LegalScreenState();
}

class _LegalScreenState extends State<LegalScreen> {
  bool _showTerms = false;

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
                    CornerIconButton(icon: Icons.close, onTap: widget.onClose),
                    const SizedBox(width: 12),
                    Text('Legal', style: NeoPopType.headlineLarge),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: _LegalTab(
                        label: 'Privacy Policy',
                        selected: !_showTerms,
                        onTap: () => setState(() => _showTerms = false),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _LegalTab(
                        label: 'Terms of Use',
                        selected: _showTerms,
                        onTap: () => setState(() => _showTerms = true),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Plain-language summary of how MeshPay handles local data and simulated mesh transfers.',
                          style: NeoPopType.bodyMedium),
                      const SizedBox(height: 20),
                      if (!_showTerms) ...const [
                        _LegalSection(
                          heading: 'The short version',
                          body: 'MeshPay runs locally on your device with zero tracking, zero ads, and no external third-party servers. All simulated accounts, keys, and mesh packets remain in process memory.',
                        ),
                        _LegalSection(
                          heading: 'PIN & Cryptography',
                          body: 'Your 4-digit UPI PIN is hashed with a 16-byte random salt using PBKDF2-HMAC-SHA256 (120,000 iterations) and compared in constant time. Payment payloads are sealed with AES-256-GCM bound to the transaction ID as AAD.',
                        ),
                        _LegalSection(
                          heading: 'Relay Privacy',
                          body: 'Intermediate nodes (Layer B, Layer C, Bridge) forward encrypted packets only and never receive plaintext amounts, sender/recipient identifiers, or PINs.',
                        ),
                      ] else ...const [
                        _LegalSection(
                          heading: 'About MeshPay',
                          body: 'MeshPay is an offline-first UPI mesh payment prototype demonstrating store-and-forward gossip delivery, cryptographic packet sealing, and duplicate settlement prevention.',
                        ),
                        _LegalSection(
                          heading: 'Simulated Ledger',
                          body: 'Balances, accounts, and gossip hops run inside the local MeshPay engine for demonstration and testing (including tamper and duplicate replay checks).',
                        ),
                        _LegalSection(
                          heading: 'Your Responsibilities',
                          body: 'Always verify the recipient UPI ID and amount before entering your PIN. Never share your PIN during screen sharing or recording.',
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
}

class _LegalTab extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _LegalTab({required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: Container(
          color: selected ? NeoPopColors.accent : NeoPopColors.surfaceHigh,
          padding: const EdgeInsets.symmetric(vertical: 10),
          alignment: Alignment.center,
          child: Text(
            label,
            style: NeoPopType.labelMedium.copyWith(color: selected ? NeoPopColors.black : NeoPopColors.textSecondary),
          ),
        ),
      );
}

class _LegalSection extends StatelessWidget {
  final String heading;
  final String body;

  const _LegalSection({required this.heading, required this.body});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: NeoPopCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(heading.toUpperCase(), style: NeoPopType.labelMedium.copyWith(color: NeoPopColors.accent)),
              const SizedBox(height: 10),
              Text(body, style: NeoPopType.bodyMedium.copyWith(color: NeoPopColors.textPrimary)),
            ],
          ),
        ),
      );
}
