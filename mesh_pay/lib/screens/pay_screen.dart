import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../backend.dart';
import '../theme/neopop_theme.dart';
import '../widgets/neopop_components.dart';
import '../widgets/result_cards.dart';

enum _PaySessionPhase { idle, running, success, failed }

class PayScreen extends StatefulWidget {
  final VoidCallback onNavigateScan;
  final VoidCallback onNavigateHistory;
  final VoidCallback onNavigateFaq;
  final VoidCallback onNavigateMesh;
  final ValueChanged<bool> onSessionRunningChanged;

  const PayScreen({
    super.key,
    required this.onNavigateScan,
    required this.onNavigateHistory,
    required this.onNavigateFaq,
    required this.onNavigateMesh,
    required this.onSessionRunningChanged,
  });

  @override
  State<PayScreen> createState() => _PayScreenState();
}

class _PayScreenState extends State<PayScreen> {
  final _amtCtrl = TextEditingController();
  final _upiCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  final _pinCtrl = TextEditingController();
  final _pinFocus = FocusNode();
  final _scrollCtrl = ScrollController();

  bool _showPinSection = false;
  bool _showMoneyRain = false;
  int _wordmarkTaps = 0;
  DateTime _lastWordmarkTap = DateTime.fromMillisecondsSinceEpoch(0);

  String? _amtError;
  String? _upiError;
  String? _pinError;

  _PaySessionPhase _phase = _PaySessionPhase.idle;
  String? _activeTxId;
  bool _isOnlineSession = false;
  Timer? _autoFireTimer;

  @override
  void initState() {
    super.initState();
    B.addListener(_onBackendChanged);
  }

  @override
  void dispose() {
    B.removeListener(_onBackendChanged);
    _autoFireTimer?.cancel();
    _amtCtrl.dispose();
    _upiCtrl.dispose();
    _noteCtrl.dispose();
    _pinCtrl.dispose();
    _pinFocus.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _onBackendChanged() {
    if (!mounted) return;
    if (B.prefillUpi != null) {
      _upiCtrl.text = B.prefillUpi!;
      if (B.prefillAmt != null) {
        _amtCtrl.text = B.prefillAmt!.toStringAsFixed(B.prefillAmt! % 1 == 0 ? 0 : 2);
      }
      if (B.prefillMemo != null) {
        _noteCtrl.text = B.prefillMemo!;
      }
      B.prefillUpi = null;
      B.prefillAmt = null;
      B.prefillMemo = null;
      _amtError = null;
      _upiError = null;
      _pinError = null;
      _pinCtrl.clear();
      _showPinSection = false;
    }

    if (_phase == _PaySessionPhase.running && _activeTxId != null) {
      final idx = B.txns.indexWhere((t) => t.tx == _activeTxId);
      if (idx != -1) {
        final txn = B.txns[idx];
        if (txn.status == 'SUCCESS') {
          _transitionPhase(_PaySessionPhase.success);
          _clearPinSoon();
        } else if (txn.status == 'FAILED') {
          _transitionPhase(_PaySessionPhase.failed);
          _clearPinSoon();
        }
      }
    }
    setState(() {});
  }

  void _transitionPhase(_PaySessionPhase next) {
    _phase = next;
    widget.onSessionRunningChanged(next == _PaySessionPhase.running);
  }

  void _clearPinSoon() {
    Future.delayed(const Duration(milliseconds: 400), () {
      if (mounted) {
        setState(() => _pinCtrl.clear());
      }
    });
  }

  void _onWordmarkTap() {
    final now = DateTime.now();
    if (now.difference(_lastWordmarkTap).inMilliseconds < 1400) {
      _wordmarkTaps++;
    } else {
      _wordmarkTaps = 1;
    }
    _lastWordmarkTap = now;
    if (_wordmarkTaps >= 5) {
      _wordmarkTaps = 0;
      setState(() => _showMoneyRain = true);
    }
  }

  bool _validateForm({required bool checkPin}) {
    final amt = double.tryParse(_amtCtrl.text.trim()) ?? 0;
    final to = B.byUpi(_upiCtrl.text);

    String? amtErr;
    String? upiErr;
    String? pinErr;

    if (amt <= 0) {
      amtErr = 'Enter a valid amount';
    } else if (amt > B.cur.bal) {
      amtErr = 'Exceeds available balance';
    }

    if (_upiCtrl.text.trim().isEmpty) {
      upiErr = 'Enter a MeshPay UPI ID';
    } else if (to == null) {
      upiErr = 'Unknown UPI ID (try shubhanshu@meshpay or shikhar@meshpay)';
    } else if (to.id == B.me) {
      upiErr = 'You cannot pay yourself';
    }

    if (checkPin && _pinCtrl.text.length != 4) {
      pinErr = 'Enter your 4-digit UPI PIN';
    }

    setState(() {
      _amtError = amtErr;
      _upiError = upiErr;
      _pinError = pinErr;
    });

    return amtErr == null && upiErr == null && (!checkPin || pinErr == null);
  }

  void _onPrimaryButtonTap() {
    FocusScope.of(context).unfocus();
    if (!_validateForm(checkPin: false)) return;

    if (!_showPinSection) {
      setState(() => _showPinSection = true);
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        await Future.delayed(const Duration(milliseconds: 80));
        if (!mounted) return;
        _pinFocus.requestFocus();
        await Future.delayed(const Duration(milliseconds: 140));
        if (mounted && _scrollCtrl.hasClients) {
          _scrollCtrl.animateTo(
            _scrollCtrl.position.maxScrollExtent,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
          );
        }
      });
      return;
    }

    _submitPayment();
  }

  Future<void> _submitPayment() async {
    if (_phase == _PaySessionPhase.running) return;
    if (!_validateForm(checkPin: true)) return;

    FocusScope.of(context).unfocus();
    final amt = double.parse(_amtCtrl.text.trim());
    final to = B.byUpi(_upiCtrl.text)!;
    final pin = _pinCtrl.text;
    final note = _noteCtrl.text.trim();

    setState(() {
      _isOnlineSession = B.online;
      _transitionPhase(_PaySessionPhase.running);
    });

    final txId = await B.pay(to.id, amt, pin, note);
    if (!mounted) return;

    _activeTxId = txId;
    final txn = B.txns.firstWhere((t) => t.tx == txId);
    if (txn.status == 'SUCCESS') {
      await Future.delayed(const Duration(milliseconds: 450));
      if (!mounted) return;
      setState(() => _transitionPhase(_PaySessionPhase.success));
      _clearPinSoon();
    } else if (txn.status == 'FAILED') {
      await Future.delayed(const Duration(milliseconds: 450));
      if (!mounted) return;
      setState(() => _transitionPhase(_PaySessionPhase.failed));
      _clearPinSoon();
    } else {
      setState(() {});
    }
  }

  void _dismissResult({required bool clearAll}) {
    setState(() {
      _transitionPhase(_PaySessionPhase.idle);
      _activeTxId = null;
      _showPinSection = false;
      _pinCtrl.clear();
      _pinError = null;
      if (clearAll) {
        _amtCtrl.clear();
        _upiCtrl.clear();
        _noteCtrl.clear();
        _amtError = null;
        _upiError = null;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final activeTxn = _activeTxId != null ? B.txns.where((t) => t.tx == _activeTxId).firstOrNull : null;

    return Stack(
      fit: StackFit.expand,
      children: [
        SafeArea(
          bottom: false,
          child: switch (_phase) {
            _PaySessionPhase.idle => _buildForm(context),
            _PaySessionPhase.running when activeTxn != null => SessionRunningCard(
                txn: activeTxn,
                isOnlineDirect: _isOnlineSession,
                onWatchInMesh: () {
                  _dismissResult(clearAll: true);
                  widget.onNavigateMesh();
                },
                onContinueInBackground: () => _dismissResult(clearAll: true),
              ),
            _PaySessionPhase.success when activeTxn != null => SessionSuccessCard(
                resultText: activeTxn.reply,
                onDone: () => _dismissResult(clearAll: true),
              ),
            _PaySessionPhase.failed when activeTxn != null => SessionFailedCard(
                message: activeTxn.note,
                resultText: activeTxn.reply,
                onRetry: () => _dismissResult(clearAll: false),
                onWhyFailed: () {
                  _dismissResult(clearAll: false);
                  widget.onNavigateFaq();
                },
              ),
            _ => _buildForm(context),
          },
        ),
        if (_showMoneyRain)
          Positioned.fill(
            child: MoneyRainOverlay(onDone: () => setState(() => _showMoneyRain = false)),
          ),
      ],
    );
  }

  Widget _buildForm(BuildContext context) {
    final amtDisplay = _amtCtrl.text.trim().isEmpty ? '0' : _amtCtrl.text.trim();
    final primaryText = !_showPinSection
        ? 'Continue'
        : B.online
            ? 'Pay ₹$amtDisplay'
            : 'Pay ₹$amtDisplay offline';

    return Stack(
      fit: StackFit.expand,
      children: [
        SingleChildScrollView(
          controller: _scrollCtrl,
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(child: MeshPayWordmark(onTap: _onWordmarkTap)),
                  CornerIconButton(
                    icon: Icons.history,
                    circle: true,
                    tint: NeoPopColors.textSecondary,
                    onTap: widget.onNavigateHistory,
                  ),
                ],
              ),
              const SizedBox(height: 20),
              if (B.nearby.isSupportedPlatform && !B.nearby.isRunning) ...[
                StatusBanner(
                  title: 'Nearby P2P radio off',
                  message: 'Enable Bluetooth & Location to send/receive across phones offline.',
                  actionLabel: 'Enable',
                  accent: NeoPopColors.warn,
                  icon: Icons.bluetooth_searching,
                  onAction: () => B.enableNearbyMesh(),
                ),
                const SizedBox(height: 10),
              ],
              StatusBanner(
                title: B.online
                    ? 'Online direct mode'
                    : B.nearby.isRunning
                        ? 'Nearby mesh · ${B.nearby.connectedPeers.length} peer(s)'
                        : 'Offline mesh ready',
                message: B.online
                    ? 'Payments settle immediately with the server.'
                    : B.nearby.isRunning
                        ? 'P2P radio active (${B.cur.name}). Packets sync automatically.'
                        : 'No internet. Packets seal with AES-256-GCM and gossip via layers.',
                actionLabel: B.online ? 'Go Offline' : 'Go Online',
                accent: B.online ? NeoPopColors.success : NeoPopColors.accent,
                icon: B.online ? Icons.wifi : Icons.wifi_off,
                onAction: () => B.setOnline(!B.online),
              ),
              const SizedBox(height: 24),
              _AmountInput(
                controller: _amtCtrl,
                error: _amtError,
                onChanged: (_) {
                  setState(() {
                    _amtError = null;
                    if (_amtCtrl.text.trim().isEmpty) _showPinSection = false;
                  });
                },
              ),
              const SizedBox(height: 24),
              Text('to', style: NeoPopType.labelMedium),
              const SizedBox(height: 10),
              NeoPopTextField(
                controller: _upiCtrl,
                label: 'UPI ID',
                placeholder: 'name@meshpay',
                keyboardType: TextInputType.emailAddress,
                error: _upiError,
                onChanged: (_) {
                  setState(() {
                    _upiError = null;
                    if (!_upiCtrl.text.contains('@')) _showPinSection = false;
                  });
                },
              ),
              const SizedBox(height: 16),
              NeoPopTextField(
                controller: _noteCtrl,
                label: 'Note (optional)',
                placeholder: 'Coffee',
              ),
              const SizedBox(height: 20),
              AnimatedSize(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOut,
                child: _showPinSection
                    ? Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: GestureDetector(
                          onTap: () async {
                            _pinFocus.requestFocus();
                            await Future.delayed(const Duration(milliseconds: 120));
                            if (mounted && _scrollCtrl.hasClients) {
                              _scrollCtrl.animateTo(
                                _scrollCtrl.position.maxScrollExtent,
                                duration: const Duration(milliseconds: 200),
                                curve: Curves.easeOut,
                              );
                            }
                          },
                          child: NeoPopAccentCard(
                            accent: NeoPopColors.accent,
                            child: Column(
                              children: [
                                Text(
                                  'Enter UPI PIN',
                                  style: NeoPopType.labelLarge.copyWith(color: NeoPopColors.accent),
                                ),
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
                      )
                    : const SizedBox.shrink(),
              ),
              const SizedBox(height: 20),
              NeoPopPrimaryButton(
                text: primaryText,
                leadingIcon: Icons.lock,
                onTap: _onPrimaryButtonTap,
              ),
              const SizedBox(height: 12),
              NeoPopSecondaryButton(
                text: 'Scan QR / Pick Contact',
                leadingIcon: Icons.qr_code_scanner,
                onTap: widget.onNavigateScan,
              ),
            ],
          ),
        ),
        // Hidden PIN TextField kept outside the scroll column (mirrors OffPay)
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
                  if (v.length == 4 && _showPinSection) {
                    _autoFireTimer = Timer(const Duration(milliseconds: 250), () {
                      if (mounted && _pinCtrl.text.length == 4) {
                        _submitPayment();
                      }
                    });
                  }
                },
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _AmountInput extends StatelessWidget {
  final TextEditingController controller;
  final String? error;
  final ValueChanged<String> onChanged;

  const _AmountInput({
    required this.controller,
    required this.error,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final borderColor = error != null ? NeoPopColors.danger : NeoPopColors.accent;
    return Column(
      children: [
        Text('you pay', style: NeoPopType.labelMedium),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Text('₹', style: NeoPopType.monoLarge.copyWith(color: NeoPopColors.textSecondary, fontSize: 40)),
            const SizedBox(width: 8),
            SizedBox(
              width: 200,
              child: TextField(
                controller: controller,
                onChanged: onChanged,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d{0,5}(\.\d{0,2})?$'))],
                textAlign: TextAlign.center,
                cursorColor: NeoPopColors.accent,
                style: NeoPopType.monoLarge.copyWith(fontSize: 54, fontWeight: FontWeight.w900),
                decoration: InputDecoration(
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                  border: InputBorder.none,
                  hintText: '0',
                  hintStyle: NeoPopType.monoLarge.copyWith(
                    fontSize: 54,
                    fontWeight: FontWeight.w900,
                    color: NeoPopColors.textMuted,
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        FractionallySizedBox(
          widthFactor: 0.6,
          child: Container(height: 2, color: borderColor),
        ),
        const SizedBox(height: 8),
        Text(
          error ?? 'Enter amount in ₹',
          style: error != null
              ? NeoPopType.bodySmall.copyWith(color: NeoPopColors.danger)
              : NeoPopType.labelSmall,
        ),
      ],
    );
  }
}
