import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/neopop_theme.dart';

/// 3D NeoPOP button with slanted right & bottom parallelogram faces that
/// collapse inward when pressed.
class NeoPopButton extends StatefulWidget {
  final String text;
  final VoidCallback? onTap;
  final Color color;
  final Color rightColor;
  final Color bottomColor;
  final Color contentColor;
  final double depth;
  final bool expandWidth;
  final IconData? leadingIcon;
  final IconData? trailingIcon;
  final EdgeInsetsGeometry padding;

  const NeoPopButton({
    super.key,
    required this.text,
    required this.onTap,
    this.color = NeoPopColors.accent,
    this.rightColor = NeoPopColors.accentDim,
    this.bottomColor = NeoPopColors.accentDeep,
    this.contentColor = NeoPopColors.black,
    this.depth = 8,
    this.expandWidth = true,
    this.leadingIcon,
    this.trailingIcon,
    this.padding = const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
  });

  @override
  State<NeoPopButton> createState() => _NeoPopButtonState();
}

class _NeoPopButtonState extends State<NeoPopButton> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _press;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 90));
    _press = CurvedAnimation(parent: _ctrl, curve: Curves.easeOut);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  bool get _enabled => widget.onTap != null;

  @override
  Widget build(BuildContext context) {
    final face = _enabled ? widget.color : widget.color.withValues(alpha: 0.4);
    final right = _enabled ? widget.rightColor : widget.rightColor.withValues(alpha: 0.3);
    final bottom = _enabled ? widget.bottomColor : widget.bottomColor.withValues(alpha: 0.3);
    final fg = _enabled ? widget.contentColor : widget.contentColor.withValues(alpha: 0.65);

    return GestureDetector(
      onTapDown: _enabled ? (_) => _ctrl.forward() : null,
      onTapUp: _enabled
          ? (_) {
              _ctrl.reverse();
              HapticFeedback.selectionClick();
              widget.onTap?.call();
            }
          : null,
      onTapCancel: _enabled ? () => _ctrl.reverse() : null,
      child: AnimatedBuilder(
        animation: _press,
        builder: (context, child) {
          final p = _press.value;
          return CustomPaint(
            painter: _NeoPopDepthPainter(
              depth: widget.depth,
              progress: p,
              rightColor: right,
              bottomColor: bottom,
            ),
            child: Padding(
              padding: EdgeInsets.only(right: widget.depth, bottom: widget.depth),
              child: Transform.translate(
                offset: Offset(widget.depth * p, widget.depth * p),
                child: Container(
                  width: widget.expandWidth ? double.infinity : null,
                  color: face,
                  padding: widget.padding,
                  child: Row(
                    mainAxisSize: widget.expandWidth ? MainAxisSize.max : MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (widget.leadingIcon != null) ...[
                        Icon(widget.leadingIcon, size: 18, color: fg),
                        const SizedBox(width: 10),
                      ],
                      Flexible(
                        child: Text(
                          widget.text,
                          overflow: TextOverflow.ellipsis,
                          maxLines: 1,
                          style: NeoPopType.labelLarge.copyWith(color: fg),
                        ),
                      ),
                      if (widget.trailingIcon != null) ...[
                        const SizedBox(width: 10),
                        Icon(widget.trailingIcon, size: 18, color: fg),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _NeoPopDepthPainter extends CustomPainter {
  final double depth;
  final double progress;
  final Color rightColor;
  final Color bottomColor;

  const _NeoPopDepthPainter({
    required this.depth,
    required this.progress,
    required this.rightColor,
    required this.bottomColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final outerW = size.width;
    final outerH = size.height;
    final innerW = outerW - depth;
    final innerH = outerH - depth;
    final fx = depth * progress;
    final fy = depth * progress;

    final rightPath = Path()
      ..moveTo(innerW + fx, fy)
      ..lineTo(outerW, depth)
      ..lineTo(outerW, outerH)
      ..lineTo(innerW + fx, innerH + fy)
      ..close();
    canvas.drawPath(rightPath, Paint()..color = rightColor);

    final bottomPath = Path()
      ..moveTo(fx, innerH + fy)
      ..lineTo(innerW + fx, innerH + fy)
      ..lineTo(outerW, outerH)
      ..lineTo(depth, outerH)
      ..close();
    canvas.drawPath(bottomPath, Paint()..color = bottomColor);
  }

  @override
  bool shouldRepaint(covariant _NeoPopDepthPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.rightColor != rightColor ||
      oldDelegate.bottomColor != bottomColor ||
      oldDelegate.depth != depth;
}

class NeoPopPrimaryButton extends StatelessWidget {
  final String text;
  final VoidCallback? onTap;
  final IconData? leadingIcon;
  final IconData? trailingIcon;
  final double depth;

  const NeoPopPrimaryButton({
    super.key,
    required this.text,
    required this.onTap,
    this.leadingIcon,
    this.trailingIcon,
    this.depth = 8,
  });

  @override
  Widget build(BuildContext context) => NeoPopButton(
        text: text,
        onTap: onTap,
        leadingIcon: leadingIcon,
        trailingIcon: trailingIcon,
        depth: depth,
      );
}

class NeoPopSecondaryButton extends StatefulWidget {
  final String text;
  final VoidCallback? onTap;
  final IconData? leadingIcon;
  final IconData? trailingIcon;
  final EdgeInsetsGeometry padding;

  const NeoPopSecondaryButton({
    super.key,
    required this.text,
    required this.onTap,
    this.leadingIcon,
    this.trailingIcon,
    this.padding = const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
  });

  @override
  State<NeoPopSecondaryButton> createState() => _NeoPopSecondaryButtonState();
}

class _NeoPopSecondaryButtonState extends State<NeoPopSecondaryButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    final fg = enabled ? NeoPopColors.textPrimary : NeoPopColors.textMuted;
    return GestureDetector(
      onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
      onTapUp: enabled
          ? (_) {
              setState(() => _pressed = false);
              HapticFeedback.selectionClick();
              widget.onTap?.call();
            }
          : null,
      onTapCancel: enabled ? () => setState(() => _pressed = false) : null,
      child: AnimatedScale(
        scale: _pressed ? 0.97 : 1.0,
        duration: const Duration(milliseconds: 90),
        child: Container(
          width: double.infinity,
          padding: widget.padding,
          decoration: BoxDecoration(
            border: Border.all(color: fg, width: 1.5),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (widget.leadingIcon != null) ...[
                Icon(widget.leadingIcon, size: 18, color: fg),
                const SizedBox(width: 10),
              ],
              Flexible(
                child: Text(
                  widget.text,
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                  style: NeoPopType.labelLarge.copyWith(color: fg),
                ),
              ),
              if (widget.trailingIcon != null) ...[
                const SizedBox(width: 10),
                Icon(widget.trailingIcon, size: 18, color: fg),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class NeoPopDangerOutlinedButton extends StatefulWidget {
  final String text;
  final VoidCallback? onTap;

  const NeoPopDangerOutlinedButton({super.key, required this.text, required this.onTap});

  @override
  State<NeoPopDangerOutlinedButton> createState() => _NeoPopDangerOutlinedButtonState();
}

class _NeoPopDangerOutlinedButtonState extends State<NeoPopDangerOutlinedButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    return GestureDetector(
      onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
      onTapUp: enabled
          ? (_) {
              setState(() => _pressed = false);
              HapticFeedback.selectionClick();
              widget.onTap?.call();
            }
          : null,
      onTapCancel: enabled ? () => setState(() => _pressed = false) : null,
      child: AnimatedScale(
        scale: _pressed ? 0.97 : 1.0,
        duration: const Duration(milliseconds: 90),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          decoration: BoxDecoration(border: Border.all(color: NeoPopColors.danger, width: 1.5)),
          alignment: Alignment.center,
          child: Text(widget.text, style: NeoPopType.labelLarge.copyWith(color: NeoPopColors.danger)),
        ),
      ),
    );
  }
}

/// Static 3D NeoPOP card with 4dp side & bottom depth faces.
class NeoPopCard extends StatelessWidget {
  final Widget child;
  final Color surfaceColor;
  final Color rightColor;
  final Color bottomColor;
  final Color borderColor;
  final double depth;
  final double cornerRadius;
  final EdgeInsetsGeometry padding;

  const NeoPopCard({
    super.key,
    required this.child,
    this.surfaceColor = NeoPopColors.surfaceHigh,
    this.rightColor = NeoPopColors.surface,
    this.bottomColor = NeoPopColors.black,
    this.borderColor = NeoPopColors.border,
    this.depth = 4,
    this.cornerRadius = 8,
    this.padding = const EdgeInsets.all(20),
  });

  @override
  Widget build(BuildContext context) => CustomPaint(
        painter: _NeoPopDepthPainter(
          depth: depth,
          progress: 0,
          rightColor: rightColor,
          bottomColor: bottomColor,
        ),
        child: Padding(
          padding: EdgeInsets.only(right: depth, bottom: depth),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(cornerRadius),
            child: Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: surfaceColor,
                border: Border.all(color: borderColor, width: 1),
              ),
              padding: padding,
              child: child,
            ),
          ),
        ),
      );
}

class NeoPopAccentCard extends StatelessWidget {
  final Color accent;
  final Widget child;
  final EdgeInsetsGeometry padding;

  const NeoPopAccentCard({
    super.key,
    required this.accent,
    required this.child,
    this.padding = const EdgeInsets.all(20),
  });

  @override
  Widget build(BuildContext context) => NeoPopCard(
        surfaceColor: NeoPopColors.surfaceHigh,
        rightColor: accent.withValues(alpha: 0.4),
        bottomColor: accent.withValues(alpha: 0.7),
        borderColor: accent,
        padding: padding,
        child: child,
      );
}

/// Recessed ("punched-in") NeoPOP text field matching OffPay's input style.
class NeoPopTextField extends StatefulWidget {
  final TextEditingController controller;
  final String label;
  final String? placeholder;
  final IconData? leadingIcon;
  final TextInputType keyboardType;
  final String? error;
  final ValueChanged<String>? onChanged;
  final List<TextInputFormatter>? inputFormatters;

  const NeoPopTextField({
    super.key,
    required this.controller,
    required this.label,
    this.placeholder,
    this.leadingIcon,
    this.keyboardType = TextInputType.text,
    this.error,
    this.onChanged,
    this.inputFormatters,
  });

  @override
  State<NeoPopTextField> createState() => _NeoPopTextFieldState();
}

class _NeoPopTextFieldState extends State<NeoPopTextField> {
  final FocusNode _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hasError = widget.error != null && widget.error!.isNotEmpty;
    final focused = _focus.hasFocus;
    final floating = focused || widget.controller.text.isNotEmpty;
    final borderColor = hasError
        ? NeoPopColors.danger
        : focused
            ? NeoPopColors.accent
            : NeoPopColors.border;
    final labelColor = hasError
        ? NeoPopColors.danger
        : focused
            ? NeoPopColors.accent
            : NeoPopColors.textSecondary;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: NeoPopColors.black,
            border: Border(
              top: const BorderSide(color: NeoPopColors.surfaceHigher, width: 1.5),
              left: const BorderSide(color: NeoPopColors.surfaceHigher, width: 1.5),
              bottom: BorderSide(color: borderColor, width: 2.5),
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.label,
                style: floating ? NeoPopType.labelSmall.copyWith(color: labelColor) : NeoPopType.labelMedium.copyWith(color: labelColor),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  if (widget.leadingIcon != null) ...[
                    Icon(widget.leadingIcon, size: 18, color: NeoPopColors.textSecondary),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: TextField(
                      controller: widget.controller,
                      focusNode: _focus,
                      keyboardType: widget.keyboardType,
                      inputFormatters: widget.inputFormatters,
                      onChanged: widget.onChanged,
                      cursorColor: NeoPopColors.accent,
                      style: NeoPopType.bodyLarge,
                      decoration: InputDecoration(
                        isDense: true,
                        contentPadding: EdgeInsets.zero,
                        border: InputBorder.none,
                        hintText: widget.placeholder,
                        hintStyle: NeoPopType.bodyLarge.copyWith(color: NeoPopColors.textMuted),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (hasError) ...[
          const SizedBox(height: 6),
          Row(
            children: [
              const Icon(Icons.error, size: 14, color: NeoPopColors.danger),
              const SizedBox(width: 6),
              Expanded(
                child: Text(widget.error!, style: NeoPopType.bodySmall.copyWith(color: NeoPopColors.danger)),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

/// 4-digit (or configurable) sharp NeoPOP PIN boxes with pulsing active ring.
class PinBoxes extends StatefulWidget {
  final String value;
  final int length;

  const PinBoxes({super.key, required this.value, this.length = 4});

  @override
  State<PinBoxes> createState() => _PinBoxesState();
}

class _PinBoxesState extends State<PinBoxes> with SingleTickerProviderStateMixin {
  late final AnimationController _pulseCtrl;

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 700))..repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _pulseCtrl,
        builder: (context, _) {
          final pulseAlpha = 0.25 + (_pulseCtrl.value * 0.60);
          return Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var index = 0; index < widget.length; index++) ...[
                if (index > 0) const SizedBox(width: 10),
                _PinBox(
                  filled: index < widget.value.length,
                  isActive: index == widget.value.length,
                  pulseAlpha: pulseAlpha,
                ),
              ],
            ],
          );
        },
      );
}

class _PinBox extends StatelessWidget {
  final bool filled;
  final bool isActive;
  final double pulseAlpha;

  const _PinBox({required this.filled, required this.isActive, required this.pulseAlpha});

  @override
  Widget build(BuildContext context) {
    final borderColor = (filled || isActive) ? NeoPopColors.accent : NeoPopColors.borderStrong;
    final fillColor = filled ? NeoPopColors.accent.withValues(alpha: 0.18) : NeoPopColors.surfaceHigher;
    return Container(
      width: 52,
      height: 52,
      decoration: BoxDecoration(
        color: fillColor,
        border: Border.all(color: borderColor, width: 2),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (isActive)
            Container(
              margin: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                border: Border.all(color: NeoPopColors.accent.withValues(alpha: pulseAlpha), width: 1),
              ),
            ),
          if (filled)
            Container(
              width: 10,
              height: 10,
              color: NeoPopColors.textPrimary,
            ),
        ],
      ),
    );
  }
}

/// Top-of-screen status banner with left accent bar and inline mini-NeoPOP Fix CTA.
class StatusBanner extends StatelessWidget {
  final String title;
  final String message;
  final String actionLabel;
  final VoidCallback onAction;
  final Color accent;
  final IconData icon;

  const StatusBanner({
    super.key,
    required this.title,
    required this.message,
    required this.actionLabel,
    required this.onAction,
    this.accent = NeoPopColors.warn,
    this.icon = Icons.wifi_off,
  });

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: NeoPopColors.surfaceHigh,
          border: Border(
            left: BorderSide(color: accent, width: 3),
            top: const BorderSide(color: NeoPopColors.border, width: 1),
            right: const BorderSide(color: NeoPopColors.border, width: 1),
            bottom: const BorderSide(color: NeoPopColors.border, width: 1),
          ),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Icon(icon, color: accent, size: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: NeoPopType.labelMedium.copyWith(color: accent)),
                  const SizedBox(height: 2),
                  Text(message, style: NeoPopType.bodySmall.copyWith(color: NeoPopColors.textSecondary)),
                ],
              ),
            ),
            const SizedBox(width: 12),
            NeoPopButton(
              text: actionLabel,
              onTap: onAction,
              color: accent,
              rightColor: accent.withValues(alpha: 0.55),
              bottomColor: accent.withValues(alpha: 0.85),
              depth: 2,
              expandWidth: false,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            ),
          ],
        ),
      );
}

class NeoPopNavItem {
  final String label;
  final IconData icon;
  const NeoPopNavItem(this.label, this.icon);
}

class NeoPopBottomNav extends StatelessWidget {
  final List<NeoPopNavItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelect;

  const NeoPopBottomNav({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) => Container(
        decoration: const BoxDecoration(
          color: NeoPopColors.surface,
          border: Border(top: BorderSide(color: NeoPopColors.border, width: 1)),
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 64,
            child: Row(
              children: [
                for (var i = 0; i < items.length; i++)
                  Expanded(
                    child: InkWell(
                      onTap: () {
                        if (i != selectedIndex) {
                          HapticFeedback.selectionClick();
                          onSelect(i);
                        }
                      },
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          AnimatedOpacity(
                            opacity: i == selectedIndex ? 1 : 0,
                            duration: const Duration(milliseconds: 180),
                            child: Container(width: 20, height: 2, color: NeoPopColors.accent),
                          ),
                          const SizedBox(height: 8),
                          Icon(
                            items[i].icon,
                            size: 22,
                            color: i == selectedIndex ? NeoPopColors.accent : NeoPopColors.textMuted,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            items[i].label,
                            style: NeoPopType.labelSmall.copyWith(
                              color: i == selectedIndex ? NeoPopColors.accent : NeoPopColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
}

/// "MeshPay" wordmark matching OffPay's lime+white brand mark.
class MeshPayWordmark extends StatelessWidget {
  final String? suffix;
  final VoidCallback? onTap;

  const MeshPayWordmark({super.key, this.suffix, this.onTap});

  @override
  Widget build(BuildContext context) {
    final row = Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text('Mesh', style: NeoPopType.displayLarge.copyWith(color: NeoPopColors.accent)),
        Text('Pay', style: NeoPopType.displayLarge.copyWith(color: NeoPopColors.textPrimary)),
        if (suffix != null && suffix!.isNotEmpty) ...[
          const SizedBox(width: 10),
          Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: Text(suffix!, style: NeoPopType.headlineLarge.copyWith(color: NeoPopColors.textSecondary)),
          ),
        ],
      ],
    );
    if (onTap == null) return row;
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap!();
      },
      child: row,
    );
  }
}

class CornerIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final bool circle;
  final Color? tint;

  const CornerIconButton({
    super.key,
    required this.icon,
    required this.onTap,
    this.circle = false,
    this.tint,
  });

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: circle ? NeoPopColors.surfaceHigh : Colors.transparent,
            shape: circle ? BoxShape.circle : BoxShape.rectangle,
            border: Border.all(color: NeoPopColors.textPrimary.withValues(alpha: 0.12)),
          ),
          alignment: Alignment.center,
          child: Icon(icon, size: 18, color: tint ?? NeoPopColors.textPrimary),
        ),
      );
}

void showNeoPopSnack(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(
      SnackBar(
        backgroundColor: NeoPopColors.surfaceHigher,
        behavior: SnackBarBehavior.floating,
        shape: const RoundedRectangleBorder(
          side: BorderSide(color: NeoPopColors.accent, width: 1.5),
        ),
        content: Text(message, style: NeoPopType.bodyMedium.copyWith(color: NeoPopColors.textPrimary)),
      ),
    );
}
