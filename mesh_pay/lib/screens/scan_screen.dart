import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../backend.dart';
import '../theme/neopop_theme.dart';
import '../widgets/neopop_components.dart';

/// OffPay-style Scan screen adapted for MeshPay: animated NeoPOP viewfinder,
/// quick-scan MeshPay contact QRs, and `upi://pay?` URI parser.
class ScanScreen extends StatefulWidget {
  final ValueChanged<UpiData> onScanned;
  final VoidCallback onClose;
  final VoidCallback onOpenFaq;

  const ScanScreen({
    super.key,
    required this.onScanned,
    required this.onClose,
    required this.onOpenFaq,
  });

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _sweepCtrl;
  final _uriCtrl = TextEditingController();
  MobileScannerController? _camCtrl;
  String? _uriError;
  bool _detected = false;
  bool _cameraActive = false;

  @override
  void initState() {
    super.initState();
    _sweepCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 1900))..repeat(reverse: true);
  }

  @override
  void dispose() {
    _sweepCtrl.dispose();
    _camCtrl?.dispose();
    _uriCtrl.dispose();
    super.dispose();
  }

  void _toggleCamera() {
    setState(() {
      if (_cameraActive) {
        _camCtrl?.dispose();
        _camCtrl = null;
        _cameraActive = false;
      } else {
        _camCtrl = MobileScannerController(detectionSpeed: DetectionSpeed.noDuplicates);
        _cameraActive = true;
        _uriError = null;
      }
    });
  }

  Future<void> _acceptRaw(String raw) async {
    final parsed = parseUpiUri(raw);
    if (parsed == null) {
      setState(() => _uriError = 'Invalid UPI QR / URI (expected upi://pay?pa=... or name@meshpay)');
      return;
    }
    HapticFeedback.mediumImpact();
    setState(() {
      _detected = true;
      _uriError = null;
    });
    await Future.delayed(const Duration(milliseconds: 220));
    if (mounted) widget.onScanned(parsed);
  }

  @override
  Widget build(BuildContext context) {
    final contacts = B.acc.values.where((a) => a.id != B.me).toList();
    return Scaffold(
      backgroundColor: NeoPopColors.black,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CornerIconButton(icon: Icons.chevron_left, onTap: widget.onClose),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text('SCAN MESH QR', style: NeoPopType.labelMedium.copyWith(color: NeoPopColors.textPrimary)),
                  ),
                  CornerIconButton(icon: Icons.help_outline, onTap: widget.onOpenFaq),
                ],
              ),
              const SizedBox(height: 20),
              Center(
                child: SizedBox(
                  width: 240,
                  height: 240,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (_cameraActive && _camCtrl != null)
                        ClipRect(
                          child: MobileScanner(
                            controller: _camCtrl!,
                            onDetect: (capture) {
                              if (_detected) return;
                              final raw = capture.barcodes.firstOrNull?.rawValue;
                              if (raw != null && raw.isNotEmpty) {
                                _acceptRaw(raw);
                              }
                            },
                          ),
                        ),
                      IgnorePointer(
                        child: AnimatedBuilder(
                          animation: _sweepCtrl,
                          builder: (context, _) => CustomPaint(
                            painter: _ViewfinderPainter(
                              sweep: _sweepCtrl.value,
                              detected: _detected,
                            ),
                            child: _cameraActive
                                ? null
                                : Center(
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.qr_code_2,
                                          size: 72,
                                          color: _detected ? NeoPopColors.accent : NeoPopColors.textSecondary,
                                        ),
                                        const SizedBox(height: 8),
                                        Text(
                                          _detected ? 'QR DETECTED' : 'TAP CAMERA OR NODE QR',
                                          style: NeoPopType.labelSmall.copyWith(
                                            color: _detected ? NeoPopColors.accent : NeoPopColors.textMuted,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              NeoPopSecondaryButton(
                text: _cameraActive ? 'Stop Camera Scanner' : 'Open Camera Scanner',
                leadingIcon: _cameraActive ? Icons.videocam_off : Icons.camera_alt,
                onTap: _toggleCamera,
              ),
              const SizedBox(height: 24),
              Text('NEARBY MESHPAY NODES', style: NeoPopType.labelMedium.copyWith(color: NeoPopColors.accent)),
              const SizedBox(height: 10),
              for (final a in contacts) ...[
                GestureDetector(
                  onTap: () => _acceptRaw('upi://pay?pa=${a.upi}&pn=${Uri.encodeComponent(a.name)}'),
                  child: NeoPopCard(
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
                              Text(a.upi, style: NeoPopType.mono.copyWith(color: NeoPopColors.textSecondary)),
                            ],
                          ),
                        ),
                        const Icon(Icons.qr_code, color: NeoPopColors.accent, size: 20),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              const SizedBox(height: 14),
              Text('PASTE UPI QR PAYLOAD', style: NeoPopType.labelMedium.copyWith(color: NeoPopColors.textSecondary)),
              const SizedBox(height: 10),
              NeoPopTextField(
                controller: _uriCtrl,
                label: 'UPI URI or ID',
                placeholder: 'upi://pay?pa=shubhanshu@meshpay&am=250',
                error: _uriError,
                onChanged: (_) => setState(() => _uriError = null),
              ),
              const SizedBox(height: 16),
              NeoPopPrimaryButton(
                text: 'Decode & Autofill',
                leadingIcon: Icons.qr_code_scanner,
                onTap: () => _acceptRaw(_uriCtrl.text),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ViewfinderPainter extends CustomPainter {
  final double sweep;
  final bool detected;

  const _ViewfinderPainter({required this.sweep, required this.detected});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    canvas.drawRect(Rect.fromLTWH(0, 0, w, h), Paint()..color = NeoPopColors.surface);
    canvas.drawRect(
      Rect.fromLTWH(0, 0, w, h),
      Paint()
        ..color = NeoPopColors.border
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );

    final cornerColor = detected ? NeoPopColors.textPrimary : NeoPopColors.accent;
    final cp = Paint()
      ..color = cornerColor
      ..strokeWidth = 3.5
      ..strokeCap = StrokeCap.square;
    const len = 26.0;
    // Top-left
    canvas.drawLine(const Offset(0, 0), const Offset(len, 0), cp);
    canvas.drawLine(const Offset(0, 0), const Offset(0, len), cp);
    // Top-right
    canvas.drawLine(Offset(w - len, 0), Offset(w, 0), cp);
    canvas.drawLine(Offset(w, 0), Offset(w, len), cp);
    // Bottom-left
    canvas.drawLine(Offset(0, h), Offset(len, h), cp);
    canvas.drawLine(Offset(0, h - len), Offset(0, h), cp);
    // Bottom-right
    canvas.drawLine(Offset(w - len, h), Offset(w, h), cp);
    canvas.drawLine(Offset(w, h - len), Offset(w, h), cp);

    if (!detected) {
      final y = 14 + (h - 28) * sweep;
      canvas.drawLine(
        Offset(10, y),
        Offset(w - 10, y),
        Paint()
          ..color = NeoPopColors.accent
          ..strokeWidth = 2.5,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ViewfinderPainter old) => old.sweep != sweep || old.detected != detected;
}
