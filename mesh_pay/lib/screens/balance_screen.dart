import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../backend.dart';
import '../theme/neopop_theme.dart';
import '../widgets/neopop_components.dart';

enum _BalancePhase { idle, running, success, failed }

class BalanceScreen extends StatefulWidget {
  final VoidCallback onOpenHistory;
  final ValueChanged<bool> onSessionRunningChanged;

  const BalanceScreen({
    super.key,
    required this.onOpenHistory,
    required this.onSessionRunningChanged,
  });

  @override
  State<BalanceScreen> createState() => _BalanceScreenState();
}

class _BalanceScreenState extends State<BalanceScreen> {
  final _pinCtrl = TextEditingController();
  final _pinFocus = FocusNode();
  _BalancePhase _phase = _BalancePhase.idle;
  String? _pinError;
  String _failMessage = '';
  int _stepIndex = 0;
  Timer? _autoFireTimer;

  @override
  void dispose() {
    _autoFireTimer?.cancel();
    _pinCtrl.dispose();
    _pinFocus.dispose();
    super.dispose();
  }

  void _setPhase(_BalancePhase next) {
    _phase = next;
    widget.onSessionRunningChanged(next == _BalancePhase.running);
  }

  Future<void> _attemptCheck() async {
    if (_phase == _BalancePhase.running) return;
    if (_pinCtrl.text.length != 4) {
      setState(() => _pinError = 'Enter your 4-digit UPI PIN');
      return;
    }

    FocusScope.of(context).unfocus();
    final pin = _pinCtrl.text;
    setState(() {
      _pinError = null;
      _stepIndex = 0;
      _setPhase(_BalancePhase.running);
    });

    await Future.delayed(const Duration(milliseconds: 220));
    if (!mounted) return;
    setState(() => _stepIndex = 1);

    final ok = await B.checkBalance(pin);
    await Future.delayed(const Duration(milliseconds: 220));
    if (!mounted) return;

    setState(() {
      _pinCtrl.clear();
      if (ok) {
        _setPhase(_BalancePhase.success);
      } else {
        _failMessage = 'Wrong UPI PIN';
        _setPhase(_BalancePhase.failed);
      }
    });
  }

  String _ago(DateTime? t) {
    if (t == null) return 'never';
    final delta = DateTime.now().difference(t);
    if (delta.inSeconds < 60) return 'just now';
    if (delta.inMinutes < 60) return '${delta.inMinutes}m ago';
    return '${delta.inHours}h ago';
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: B,
        builder: (context, _) {
          final recent = B.txns.where((t) => t.from == B.me || t.to == B.me).take(3).toList();
          return SafeArea(
            bottom: false,
            child: Stack(
              fit: StackFit.expand,
              children: [
                SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const MeshPayWordmark(suffix: 'balance'),
                      const SizedBox(height: 20),
                      switch (_phase) {
                        _BalancePhase.idle => _buildIdleHero(),
                        _BalancePhase.running => _buildRunning(),
                        _BalancePhase.success => _buildSuccessHero(),
                        _BalancePhase.failed => _buildFailedCard(),
                      },
                      const SizedBox(height: 16),
                      if (_phase == _BalancePhase.idle)
                        NeoPopPrimaryButton(text: 'Check Now', onTap: _attemptCheck),
                      if (_phase == _BalancePhase.success)
                        NeoPopPrimaryButton(
                          text: 'Check Again',
                          onTap: () => setState(() => _setPhase(_BalancePhase.idle)),
                        ),
                      if (_phase == _BalancePhase.idle && recent.isNotEmpty) ...[
                        const SizedBox(height: 28),
                        _RecentTransactionsSection(
                          txns: recent,
                          onOpenAll: widget.onOpenHistory,
                          ago: _ago,
                        ),
                      ],
                    ],
                  ),
                ),
                if (_phase == _BalancePhase.idle)
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: SizedBox(
                      width: 1,
                      height: 1,
                      child: Opacity(
                        opacity: 0,
                        child: TextField(
                          controller: _pinCtrl,
                          focusNode: _pinFocus,
                          maxLength: 4,
                          keyboardType: TextInputType.number,
                          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                          onChanged: (v) {
                            HapticFeedback.selectionClick();
                            setState(() => _pinError = null);
                            _autoFireTimer?.cancel();
                            if (v.length == 4) {
                              _autoFireTimer = Timer(const Duration(milliseconds: 250), () {
                                if (mounted && _pinCtrl.text.length == 4) {
                                  _attemptCheck();
                                }
                              });
                            }
                          },
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      );

  Widget _buildIdleHero() => Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(width: 10, height: 10, color: NeoPopColors.accent),
              const SizedBox(width: 8),
              Text('bank balance', style: NeoPopType.labelMedium),
            ],
          ),
          const SizedBox(height: 16),
          ImageFiltered(
            imageFilter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
            child: Text(
              '₹ 8,888.88',
              style: NeoPopType.monoLarge.copyWith(fontSize: 36),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Enter UPI PIN to reveal balance · last checked ${_ago(B.balChecked)}',
            style: NeoPopType.labelSmall,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 26),
          GestureDetector(
            onTap: () => _pinFocus.requestFocus(),
            child: NeoPopAccentCard(
              accent: NeoPopColors.accent,
              child: Column(
                children: [
                  Text('Enter UPI PIN', style: NeoPopType.labelLarge.copyWith(color: NeoPopColors.accent)),
                  const SizedBox(height: 14),
                  PinBoxes(value: _pinCtrl.text, length: 4),
                  const SizedBox(height: 10),
                  Text(
                    _pinError ?? 'tap any box to bring up the keyboard',
                    style: _pinError != null
                        ? NeoPopType.bodySmall.copyWith(color: NeoPopColors.danger)
                        : NeoPopType.labelSmall,
                  ),
                ],
              ),
            ),
          ),
        ],
      );

  Widget _buildRunning() => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Balance check in progress', style: NeoPopType.labelMedium.copyWith(color: NeoPopColors.accent)),
          const SizedBox(height: 12),
          NeoPopCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _stepIndex == 0 ? 'Verifying PBKDF2 PIN hash' : 'Reading account ledger',
                  style: NeoPopType.headlineLarge,
                ),
                const SizedBox(height: 8),
                Text('Step ${_stepIndex + 1} of 2', style: NeoPopType.bodyMedium),
                const SizedBox(height: 18),
                LinearProgressIndicator(
                  value: (_stepIndex + 1) / 2,
                  minHeight: 4,
                  color: NeoPopColors.accent,
                  backgroundColor: NeoPopColors.border,
                ),
              ],
            ),
          ),
        ],
      );

  Widget _buildSuccessHero() => Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(width: 10, height: 10, color: NeoPopColors.success),
              const SizedBox(width: 8),
              Text('bank balance', style: NeoPopType.labelMedium.copyWith(color: NeoPopColors.success)),
            ],
          ),
          const SizedBox(height: 20),
          Text('₹ ${B.cur.bal.toStringAsFixed(2)}', style: NeoPopType.monoLarge.copyWith(fontSize: 44)),
          const SizedBox(height: 16),
          Text(
            'Your account balance for ${B.cur.upi} is Rs.${B.cur.bal.toStringAsFixed(2)}',
            style: NeoPopType.mono.copyWith(color: NeoPopColors.textSecondary),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          Text('last checked · just now', style: NeoPopType.labelSmall),
        ],
      );

  Widget _buildFailedCard() => Column(
        children: [
          NeoPopAccentCard(
            accent: NeoPopColors.danger,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 48,
                  height: 48,
                  color: NeoPopColors.danger,
                  alignment: Alignment.center,
                  child: const Icon(Icons.error_outline, color: NeoPopColors.textPrimary),
                ),
                const SizedBox(height: 16),
                Text('Balance check failed', style: NeoPopType.labelMedium.copyWith(color: NeoPopColors.danger)),
                const SizedBox(height: 8),
                Text(_failMessage, style: NeoPopType.headlineLarge),
              ],
            ),
          ),
          const SizedBox(height: 20),
          NeoPopPrimaryButton(
            text: 'Try Again',
            onTap: () => setState(() => _setPhase(_BalancePhase.idle)),
          ),
        ],
      );
}

class _RecentTransactionsSection extends StatelessWidget {
  final List<Txn> txns;
  final VoidCallback onOpenAll;
  final String Function(DateTime?) ago;

  const _RecentTransactionsSection({
    required this.txns,
    required this.onOpenAll,
    required this.ago,
  });

  @override
  Widget build(BuildContext context) => Column(
        children: [
          GestureDetector(
            onTap: onOpenAll,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Expanded(child: Text('recent', style: NeoPopType.labelMedium.copyWith(color: NeoPopColors.accent))),
                  Text('see all →', style: NeoPopType.labelSmall.copyWith(color: NeoPopColors.textSecondary)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          for (final t in txns) ...[
            GestureDetector(
              onTap: onOpenAll,
              child: NeoPopCard(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      color: t.status == 'SUCCESS'
                          ? NeoPopColors.success
                          : t.status == 'FAILED'
                              ? NeoPopColors.danger
                              : NeoPopColors.warn,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            B.acc[t.from == B.me ? t.to : t.from]?.upi ?? '',
                            style: NeoPopType.mono.copyWith(fontSize: 13),
                          ),
                          const SizedBox(height: 2),
                          Text(ago(t.time), style: NeoPopType.bodySmall),
                        ],
                      ),
                    ),
                    Text(
                      '${t.from == B.me ? '' : '+'}₹${t.amt.toStringAsFixed(0)}',
                      style: NeoPopType.monoAmount,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
          ],
        ],
      );
}
