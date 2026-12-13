import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../backend.dart';
import '../theme/neopop_theme.dart';
import 'mesh_view.dart';
import 'neopop_components.dart';

/// Stepped in-progress card matching OffPay's SessionRunningCard, driven by
/// MeshPay's real-time AES-256-GCM sealing and gossip hop stage.
class SessionRunningCard extends StatelessWidget {
  final Txn txn;
  final bool isOnlineDirect;
  final VoidCallback onWatchInMesh;
  final VoidCallback? onContinueInBackground;

  const SessionRunningCard({
    super.key,
    required this.txn,
    required this.isOnlineDirect,
    required this.onWatchInMesh,
    this.onContinueInBackground,
  });

  @override
  Widget build(BuildContext context) {
    final stage = isOnlineDirect ? 4 : B.packetHopStage(txn.tx);
    const total = 5;
    final label = isOnlineDirect
        ? 'Settling directly with server'
        : switch (stage) {
            0 => 'Encrypted & stored on Layer A',
            1 => 'Gossiping to Layer B',
            2 => 'Gossiping to Layer C',
            3 => 'Reached Bridge node',
            _ => 'Bridge uploading & verifying on server',
          };
    final recipient = B.acc[txn.to]?.name ?? txn.to;

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              isOnlineDirect ? 'Direct payment in progress' : 'Mesh gossip in progress',
              style: NeoPopType.labelMedium.copyWith(color: NeoPopColors.accent),
            ),
          ),
          const SizedBox(height: 12),
          NeoPopCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: NeoPopType.headlineLarge),
                const SizedBox(height: 8),
                Text(
                  '₹${txn.amt.toStringAsFixed(0)} to $recipient · Step ${stage + 1} of $total',
                  style: NeoPopType.bodyMedium,
                ),
                const SizedBox(height: 18),
                LinearProgressIndicator(
                  value: ((stage + 1) / total).clamp(0.0, 1.0),
                  minHeight: 4,
                  color: NeoPopColors.accent,
                  backgroundColor: NeoPopColors.border,
                ),
                if (!isOnlineDirect) ...[
                  const SizedBox(height: 22),
                  MeshView(highlightTx: txn.tx),
                  const SizedBox(height: 12),
                  Text(
                    'AES-256-GCM sealed · Gossip rounds: ${B.rounds}',
                    style: NeoPopType.labelSmall.copyWith(color: NeoPopColors.textSecondary),
                  ),
                ],
              ],
            ),
          ),
          if (!isOnlineDirect) ...[
            const SizedBox(height: 20),
            NeoPopSecondaryButton(
              text: 'View Live Mesh Topology',
              leadingIcon: Icons.hub,
              onTap: onWatchInMesh,
            ),
            if (B.nearby.isRunning && onContinueInBackground != null) ...[
              const SizedBox(height: 10),
              NeoPopPrimaryButton(
                text: 'Done (Auto-Sync in Mesh)',
                onTap: onContinueInBackground,
              ),
            ],
          ],
        ],
      ),
    );
  }
}

/// OffPay-style animated NeoPOP success card with a stroke-drawn check,
/// geometric square confetti burst, breathing halo, and staggered reveal.
class SessionSuccessCard extends StatefulWidget {
  final String resultText;
  final VoidCallback onDone;

  const SessionSuccessCard({super.key, required this.resultText, required this.onDone});

  @override
  State<SessionSuccessCard> createState() => _SessionSuccessCardState();
}

class _SessionSuccessCardState extends State<SessionSuccessCard> with TickerProviderStateMixin {
  late final AnimationController _timeline;
  late final AnimationController _halo;
  late final List<_ConfettiParticle> _particles;

  @override
  void initState() {
    super.initState();
    _particles = _generateParticles();
    _timeline = AnimationController(vsync: this, duration: const Duration(milliseconds: 1700));
    _halo = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat(reverse: true);
    HapticFeedback.mediumImpact();
    Future.delayed(const Duration(milliseconds: 420), () {
      if (mounted) HapticFeedback.mediumImpact();
    });
    _timeline.forward();
  }

  @override
  void dispose() {
    _timeline.dispose();
    _halo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: Listenable.merge([_timeline, _halo]),
        builder: (context, _) {
          final t = _timeline.value;
          final cardEnter = Curves.easeOutCubic.transform((t / 0.18).clamp(0.0, 1.0));
          final iconScale = Curves.easeOutBack.transform(((t - 0.05) / 0.20).clamp(0.0, 1.0));
          final borderSweep = ((t - 0.18) / 0.22).clamp(0.0, 1.0);
          final checkProgress = ((t - 0.36) / 0.20).clamp(0.0, 1.0);
          final confettiProgress = ((t - 0.46) / 0.54).clamp(0.0, 1.0);
          final labelAlpha = ((t - 0.55) / 0.18).clamp(0.0, 1.0);
          final resultAlpha = ((t - 0.68) / 0.20).clamp(0.0, 1.0);
          final ctaAlpha = ((t - 0.82) / 0.18).clamp(0.0, 1.0);
          final haloAlpha = (0.35 + 0.65 * _halo.value) * (t > 0.55 ? 1.0 : 0.0);

          return Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Transform.translate(
                  offset: Offset(0, (1 - cardEnter) * 48),
                  child: Opacity(
                    opacity: cardEnter,
                    child: NeoPopAccentCard(
                      accent: NeoPopColors.success,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            height: 112,
                            width: double.infinity,
                            child: Stack(
                              alignment: Alignment.centerLeft,
                              children: [
                                Positioned.fill(
                                  child: CustomPaint(
                                    painter: _ConfettiPainter(progress: confettiProgress, particles: _particles),
                                  ),
                                ),
                                Transform.scale(
                                  scale: iconScale,
                                  child: SizedBox(
                                    width: 76,
                                    height: 76,
                                    child: CustomPaint(
                                      painter: _SuccessHeroPainter(
                                        borderSweep: borderSweep,
                                        checkProgress: checkProgress,
                                        haloAlpha: haloAlpha,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 20),
                          Opacity(
                            opacity: labelAlpha,
                            child: Text(
                              'PAYMENT COMPLETE',
                              style: NeoPopType.labelSmall.copyWith(color: NeoPopColors.success, letterSpacing: 2.0),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Opacity(
                            opacity: resultAlpha,
                            child: Text(widget.resultText, style: NeoPopType.headlineLarge),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Opacity(
                  opacity: ctaAlpha,
                  child: NeoPopPrimaryButton(
                    text: 'Done',
                    onTap: ctaAlpha > 0.5 ? widget.onDone : null,
                  ),
                ),
              ],
            ),
          );
        },
      );
}

/// OffPay-style animated NeoPOP failure card with horizontal shake, glitch
/// scan-lines, stroke-drawn X, and "Why did this fail?" FAQ link.
class SessionFailedCard extends StatefulWidget {
  final String message;
  final String resultText;
  final VoidCallback onRetry;
  final VoidCallback onWhyFailed;

  const SessionFailedCard({
    super.key,
    required this.message,
    required this.resultText,
    required this.onRetry,
    required this.onWhyFailed,
  });

  @override
  State<SessionFailedCard> createState() => _SessionFailedCardState();
}

class _SessionFailedCardState extends State<SessionFailedCard> with TickerProviderStateMixin {
  late final AnimationController _timeline;
  late final AnimationController _glitch;
  late final Animation<double> _shake;

  @override
  void initState() {
    super.initState();
    _timeline = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));
    _glitch = AnimationController(vsync: this, duration: const Duration(milliseconds: 1300))..repeat();
    _shake = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 0, end: -14), weight: 12),
      TweenSequenceItem(tween: Tween(begin: -14, end: 12), weight: 14),
      TweenSequenceItem(tween: Tween(begin: 12, end: -9), weight: 14),
      TweenSequenceItem(tween: Tween(begin: -9, end: 6), weight: 14),
      TweenSequenceItem(tween: Tween(begin: 6, end: -3), weight: 16),
      TweenSequenceItem(tween: Tween(begin: -3, end: 0), weight: 30),
    ]).animate(CurvedAnimation(parent: _timeline, curve: const Interval(0.0, 0.42)));
    HapticFeedback.heavyImpact();
    _timeline.forward();
  }

  @override
  void dispose() {
    _timeline.dispose();
    _glitch.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: Listenable.merge([_timeline, _glitch]),
        builder: (context, _) {
          final t = _timeline.value;
          final cardEnter = Curves.easeOutCubic.transform((t / 0.18).clamp(0.0, 1.0));
          final iconScale = Curves.easeOutBack.transform(((t - 0.04) / 0.22).clamp(0.0, 1.0));
          final slashProgress = ((t - 0.22) / 0.30).clamp(0.0, 1.0);
          final labelAlpha = ((t - 0.48) / 0.18).clamp(0.0, 1.0);
          final msgAlpha = ((t - 0.62) / 0.18).clamp(0.0, 1.0);
          final secondaryAlpha = ((t - 0.78) / 0.16).clamp(0.0, 1.0);
          final ctaAlpha = ((t - 0.86) / 0.14).clamp(0.0, 1.0);

          return Transform.translate(
            offset: Offset(_shake.value, 0),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Transform.translate(
                    offset: Offset(0, (1 - cardEnter) * 24),
                    child: Opacity(
                      opacity: cardEnter,
                      child: NeoPopAccentCard(
                        accent: NeoPopColors.danger,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              height: 112,
                              width: double.infinity,
                              child: Stack(
                                alignment: Alignment.centerLeft,
                                children: [
                                  Positioned.fill(
                                    child: CustomPaint(
                                      painter: _GlitchScanPainter(
                                        phase: _glitch.value,
                                        visibility: (t.clamp(0.0, 0.75) / 0.75),
                                      ),
                                    ),
                                  ),
                                  Transform.scale(
                                    scale: iconScale,
                                    child: SizedBox(
                                      width: 76,
                                      height: 76,
                                      child: CustomPaint(
                                        painter: _FailedHeroPainter(
                                          slashProgress: slashProgress,
                                          glitchPhase: _glitch.value,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 20),
                            Opacity(
                              opacity: labelAlpha,
                              child: Text(
                                'PAYMENT FAILED',
                                style: NeoPopType.labelSmall.copyWith(color: NeoPopColors.danger, letterSpacing: 2.0),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Opacity(
                              opacity: msgAlpha,
                              child: Text(widget.message, style: NeoPopType.headlineLarge),
                            ),
                            if (widget.resultText.isNotEmpty && widget.resultText != widget.message) ...[
                              const SizedBox(height: 10),
                              Opacity(
                                opacity: secondaryAlpha,
                                child: Text(widget.resultText, style: NeoPopType.bodyMedium),
                              ),
                            ],
                            const SizedBox(height: 16),
                            Opacity(
                              opacity: secondaryAlpha,
                              child: GestureDetector(
                                onTap: secondaryAlpha > 0.5 ? widget.onWhyFailed : null,
                                child: Text(
                                  'Why did this fail?',
                                  style: NeoPopType.labelMedium.copyWith(color: NeoPopColors.accent),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Opacity(
                    opacity: ctaAlpha,
                    child: NeoPopPrimaryButton(
                      text: 'Try Again',
                      onTap: ctaAlpha > 0.5 ? widget.onRetry : null,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
}

class _SuccessHeroPainter extends CustomPainter {
  final double borderSweep;
  final double checkProgress;
  final double haloAlpha;

  const _SuccessHeroPainter({
    required this.borderSweep,
    required this.checkProgress,
    required this.haloAlpha,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    if (haloAlpha > 0) {
      canvas.drawRect(
        Rect.fromLTWH(-10, -10, w + 20, h + 20),
        Paint()
          ..color = NeoPopColors.success.withValues(alpha: 0.28 * haloAlpha)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5,
      );
    }
    canvas.drawRect(Rect.fromLTWH(0, 0, w, h), Paint()..color = NeoPopColors.success);

    if (borderSweep > 0) {
      final total = (w + h) * 2;
      var remaining = total * borderSweep;
      final p = Paint()
        ..color = NeoPopColors.successDeep
        ..strokeWidth = 4;
      final top = math.min(remaining, w);
      canvas.drawLine(const Offset(0, 2), Offset(top, 2), p);
      remaining -= top;
      if (remaining > 0) {
        final right = math.min(remaining, h);
        canvas.drawLine(Offset(w - 2, 0), Offset(w - 2, right), p);
        remaining -= right;
      }
      if (remaining > 0) {
        final bottom = math.min(remaining, w);
        canvas.drawLine(Offset(w, h - 2), Offset(w - bottom, h - 2), p);
        remaining -= bottom;
      }
      if (remaining > 0) {
        final left = math.min(remaining, h);
        canvas.drawLine(Offset(2, h), Offset(2, h - left), p);
      }
    }

    if (checkProgress > 0) {
      final a = Offset(w * 0.20, h * 0.52);
      final b = Offset(w * 0.42, h * 0.72);
      final c = Offset(w * 0.80, h * 0.30);
      final seg1 = (b - a).distance;
      final seg2 = (c - b).distance;
      final drawn = (seg1 + seg2) * checkProgress;
      final paint = Paint()
        ..color = NeoPopColors.black
        ..strokeWidth = 7
        ..strokeCap = StrokeCap.round;
      final firstT = (drawn.clamp(0.0, seg1) / seg1).clamp(0.0, 1.0);
      canvas.drawLine(a, Offset.lerp(a, b, firstT)!, paint);
      if (drawn > seg1) {
        final secondT = ((drawn - seg1) / seg2).clamp(0.0, 1.0);
        canvas.drawLine(b, Offset.lerp(b, c, secondT)!, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SuccessHeroPainter old) =>
      old.borderSweep != borderSweep || old.checkProgress != checkProgress || old.haloAlpha != haloAlpha;
}

class _FailedHeroPainter extends CustomPainter {
  final double slashProgress;
  final double glitchPhase;

  const _FailedHeroPainter({required this.slashProgress, required this.glitchPhase});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    canvas.drawRect(Rect.fromLTWH(0, 0, w, h), Paint()..color = NeoPopColors.danger);
    canvas.drawRect(
      Rect.fromLTWH(w * 0.08, h * 0.08, w * 0.84, h * 0.84),
      Paint()..color = NeoPopColors.dangerDeep.withValues(alpha: 0.55),
    );
    if (glitchPhase < 0.10 || (glitchPhase >= 0.52 && glitchPhase < 0.60)) {
      final y = (glitchPhase < 0.10 ? 0.30 : 0.65) * h;
      canvas.drawRect(
        Rect.fromLTWH(0, y, w, h * 0.06),
        Paint()..color = NeoPopColors.textPrimary.withValues(alpha: 0.22),
      );
    }
    final pad = w * 0.24;
    final p = Paint()
      ..color = NeoPopColors.textPrimary
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round;
    final t1 = (slashProgress / 0.55).clamp(0.0, 1.0);
    final t2 = ((slashProgress - 0.45) / 0.55).clamp(0.0, 1.0);
    if (t1 > 0) canvas.drawLine(Offset(pad, pad), Offset.lerp(Offset(pad, pad), Offset(w - pad, h - pad), t1)!, p);
    if (t2 > 0) canvas.drawLine(Offset(w - pad, pad), Offset.lerp(Offset(w - pad, pad), Offset(pad, h - pad), t2)!, p);
  }

  @override
  bool shouldRepaint(covariant _FailedHeroPainter old) =>
      old.slashProgress != slashProgress || old.glitchPhase != glitchPhase;
}

class _GlitchScanPainter extends CustomPainter {
  final double phase;
  final double visibility;

  const _GlitchScanPainter({required this.phase, required this.visibility});

  @override
  void paint(Canvas canvas, Size size) {
    if (visibility <= 0) return;
    final p = Paint()..color = NeoPopColors.danger.withValues(alpha: 0.12 * visibility);
    for (var i = 0; i < 3; i++) {
      final y = ((phase + i / 3.0) % 1.0) * size.height;
      canvas.drawRect(Rect.fromLTWH(0, y, size.width, 1.5), p);
    }
  }

  @override
  bool shouldRepaint(covariant _GlitchScanPainter old) => old.phase != phase || old.visibility != visibility;
}

class _ConfettiParticle {
  final double angleDeg;
  final double speed;
  final double size;
  final Color color;
  final double rotSpeed;
  final double phase;

  const _ConfettiParticle({
    required this.angleDeg,
    required this.speed,
    required this.size,
    required this.color,
    required this.rotSpeed,
    required this.phase,
  });
}

List<_ConfettiParticle> _generateParticles() {
  final rng = math.Random(42);
  const palette = [NeoPopColors.accent, NeoPopColors.success, NeoPopColors.textPrimary, NeoPopColors.successDim];
  return List.generate(26, (_) {
    return _ConfettiParticle(
      angleDeg: -55 + (rng.nextDouble() * 110 - 20),
      speed: 0.55 + rng.nextDouble() * 1.25,
      size: 4 + rng.nextDouble() * 8,
      color: palette[rng.nextInt(palette.length)],
      rotSpeed: (rng.nextDouble() - 0.5) * 6.0,
      phase: rng.nextDouble() * 0.18,
    );
  });
}

class _ConfettiPainter extends CustomPainter {
  final double progress;
  final List<_ConfettiParticle> particles;

  const _ConfettiPainter({required this.progress, required this.particles});

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0) return;
    final ox = size.height * 0.5;
    final oy = size.height * 0.5;
    final maxDist = size.width * 0.85;
    for (final p in particles) {
      final pt = ((progress - p.phase) / (1 - p.phase)).clamp(0.0, 1.0);
      if (pt <= 0) continue;
      final rad = p.angleDeg * math.pi / 180;
      final dist = pt * maxDist * p.speed;
      final x = ox + math.cos(rad) * dist;
      final y = oy + math.sin(rad) * dist + (pt * pt * 80);
      final alpha = (1 - pt * pt).clamp(0.0, 1.0);
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(p.rotSpeed * pt);
      canvas.drawRect(
        Rect.fromCenter(center: Offset.zero, width: p.size, height: p.size),
        Paint()..color = p.color.withValues(alpha: alpha),
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _ConfettiPainter old) => old.progress != progress;
}

/// Falling currency note easter egg triggered by 5 taps on the MeshPay wordmark.
class MoneyRainOverlay extends StatefulWidget {
  final VoidCallback onDone;

  const MoneyRainOverlay({super.key, required this.onDone});

  @override
  State<MoneyRainOverlay> createState() => _MoneyRainOverlayState();
}

class _MoneyRainOverlayState extends State<MoneyRainOverlay> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final List<_RainNote> _notes;

  @override
  void initState() {
    super.initState();
    final rng = math.Random();
    _notes = List.generate(26, (i) {
      return _RainNote(
        xFraction: rng.nextDouble(),
        swayAmp: rng.nextDouble() * 32 + 14,
        phase: rng.nextDouble() * 6.28,
        rotStart: rng.nextDouble() * 0.6 - 0.3,
        spinSpeed: (rng.nextDouble() * 2.5 + 1.0) * (rng.nextBool() ? 1 : -1),
        delay: rng.nextDouble() * 0.35,
        palette: i % 3,
      );
    });
    HapticFeedback.mediumImpact();
    _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 3400))
      ..addStatusListener((s) {
        if (s == AnimationStatus.completed && mounted) widget.onDone();
      })
      ..forward();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: AnimatedBuilder(
          animation: _ctrl,
          builder: (context, _) => CustomPaint(
            size: MediaQuery.of(context).size,
            painter: _MoneyRainPainter(progress: _ctrl.value, notes: _notes),
          ),
        ),
      );
}

class _RainNote {
  final double xFraction;
  final double swayAmp;
  final double phase;
  final double rotStart;
  final double spinSpeed;
  final double delay;
  final int palette;

  const _RainNote({
    required this.xFraction,
    required this.swayAmp,
    required this.phase,
    required this.rotStart,
    required this.spinSpeed,
    required this.delay,
    required this.palette,
  });
}

class _MoneyRainPainter extends CustomPainter {
  final double progress;
  final List<_RainNote> notes;

  const _MoneyRainPainter({required this.progress, required this.notes});

  @override
  void paint(Canvas canvas, Size size) {
    const noteW = 84.0;
    const noteH = 48.0;
    for (final n in notes) {
      final local = ((progress - n.delay) / (1 - n.delay)).clamp(0.0, 1.0);
      if (local <= 0) continue;
      final alpha = local < 0.08
          ? local / 0.08
          : local > 0.90
              ? ((1 - local) / 0.10).clamp(0.0, 1.0)
              : 1.0;
      final x = n.xFraction * (size.width - noteW) + n.swayAmp * math.sin(n.phase + local * 8);
      final y = -noteH + (size.height + noteH * 2) * local;
      final body = switch (n.palette) {
        1 => const Color(0xFFE8DDB6),
        2 => const Color(0xFF1F3F3A),
        _ => const Color(0xFF8AAB2C),
      };
      final ink = n.palette == 1 ? const Color(0xFF1A1A0F) : Colors.white;
      canvas.save();
      canvas.translate(x + noteW / 2, y + noteH / 2);
      canvas.rotate(n.rotStart + n.spinSpeed * local * 2);
      final rect = Rect.fromCenter(center: Offset.zero, width: noteW, height: noteH);
      canvas.drawRect(rect, Paint()..color = body.withValues(alpha: alpha));
      canvas.drawRect(
        rect,
        Paint()
          ..color = Colors.black.withValues(alpha: 0.45 * alpha)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
      canvas.drawCircle(
        const Offset(noteW * 0.24, 0),
        12,
        Paint()
          ..color = ink.withValues(alpha: 0.28 * alpha)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _MoneyRainPainter old) => old.progress != progress;
}
