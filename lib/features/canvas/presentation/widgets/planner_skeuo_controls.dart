import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:varian/app/theme.dart';

/// Clean Varian design-system compact button used inside interactive canvas
/// cards (replacing legacy 3D extruded keycaps and drop shadows).
class TactileKeycapButton extends StatefulWidget {
  const TactileKeycapButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.tooltip,
    this.semanticLabel,
    this.active = false,
    this.accent = false,
    this.ledColor,
    this.forceDark = false,
    this.height = 28,
    this.horizontalPadding = 10,
    this.fontSize = AppTypography.compactMetadataSize,
    this.lipDepth = 0.0,
  });

  final String label;
  final VoidCallback? onPressed;
  final String? tooltip;
  final String? semanticLabel;
  final bool active;
  final bool accent;
  final Color? ledColor;
  final bool forceDark;
  final double height;
  final double horizontalPadding;
  final double fontSize;
  final double lipDepth;

  @override
  State<TactileKeycapButton> createState() => _TactileKeycapButtonState();
}

class _TactileKeycapButtonState extends State<TactileKeycapButton> {
  bool _pressed = false;
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final isDark =
        widget.forceDark || Theme.of(context).brightness == Brightness.dark;
    final enabled = widget.onPressed != null;

    final darkPanel = const Color(0xFF1E293B);
    final accentFill = widget.forceDark
        ? const Color(0xFF2563EB)
        : tokens.accent;
    final accentFg = widget.forceDark ? Colors.white : tokens.accentForeground;
    final textMain = widget.forceDark ? const Color(0xFFE2E8F0) : tokens.text;
    final textMuted = widget.forceDark
        ? const Color(0xFF94A3B8)
        : tokens.textMuted;

    final surface = widget.forceDark ? darkPanel : tokens.panelElevated;
    final baseFill = widget.accent
        ? accentFill
        : widget.active
        ? Color.alphaBlend(
            accentFill.withValues(alpha: isDark ? 0.20 : 0.12),
            surface,
          )
        : surface;
    final fill = !enabled
        ? baseFill.withValues(alpha: AppOpacity.disabled)
        : _pressed
        ? Color.alphaBlend(
            tokens.text.withValues(alpha: AppOpacity.focus),
            baseFill,
          )
        : _hovered
        ? Color.alphaBlend(
            tokens.text.withValues(alpha: AppOpacity.hover),
            baseFill,
          )
        : baseFill;

    final borderColor = widget.accent
        ? Colors.transparent
        : widget.active
        ? accentFill.withValues(alpha: 0.5)
        : widget.forceDark
        ? Colors.white.withValues(alpha: 0.14)
        : tokens.panelBorder;
    final labelColor = widget.accent
        ? accentFg
        : enabled
        ? textMain
        : textMuted.withValues(alpha: AppOpacity.disabled);

    final button = MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() {
        _hovered = false;
        _pressed = false;
      }),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
        onTapUp: enabled ? (_) => setState(() => _pressed = false) : null,
        onTapCancel: enabled ? () => setState(() => _pressed = false) : null,
        onTap: widget.onPressed,
        child: Semantics(
          button: true,
          enabled: enabled,
          toggled: widget.active ? true : null,
          label: widget.semanticLabel ?? widget.tooltip ?? widget.label,
          child: AnimatedContainer(
            duration: AppMotion.durationFor(context, AppMotion.hover),
            curve: AppMotion.smoothCurve,
            height: widget.height,
            padding: EdgeInsets.symmetric(horizontal: widget.horizontalPadding),
            decoration: BoxDecoration(
              color: fill,
              borderRadius: BorderRadius.circular(AppRadius.control),
              border: Border.all(color: borderColor, width: AppBorder.thin),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (widget.ledColor != null) ...[
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: widget.active
                          ? widget.ledColor!
                          : textMuted.withValues(alpha: 0.35),
                    ),
                  ),
                  const SizedBox(width: 5),
                ],
                Text(
                  widget.label,
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(
                    color: labelColor,
                    fontSize: widget.fontSize,
                    fontWeight: FontWeight.w600,
                    letterSpacing: AppTypography.sectionHeaderTracking,
                    height: 1.0,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (widget.tooltip != null && widget.tooltip!.isNotEmpty) {
      return Tooltip(message: widget.tooltip!, child: button);
    }
    return button;
  }
}

/// Clean Apple-inspired segmented control used in Planner cards (replacing
/// legacy recessed skeuomorphic detent grooves).
class TactileDetentSlider<T> extends StatelessWidget {
  const TactileDetentSlider({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
    this.height = 28,
  });

  final List<(T value, String label)> options;
  final T value;
  final ValueChanged<T> onChanged;
  final double height;

  int get _selectedIndex {
    final idx = options.indexWhere((o) => o.$1 == value);
    return idx < 0 ? 0 : idx;
  }

  void _pickAt(double dx, double width) {
    if (options.isEmpty || width <= 0) return;
    final slot = ((dx / width) * options.length).floor().clamp(
      0,
      options.length - 1,
    );
    final next = options[slot].$1;
    if (next != value) onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final idx = _selectedIndex;

    final trackBg = tokens.text.withValues(alpha: isDark ? 0.08 : 0.05);
    final thumbBg = tokens.panelElevated;

    return LayoutBuilder(
      builder: (context, constraints) {
        final rawWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : options.length * 64.0;
        final innerWidth = math.max(40.0, rawWidth - 6);
        final segWidth = innerWidth / math.max(1, options.length);
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) => _pickAt(d.localPosition.dx - 3, innerWidth),
          onHorizontalDragUpdate: (d) =>
              _pickAt(d.localPosition.dx - 3, innerWidth),
          child: Container(
            height: height,
            width: rawWidth,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: trackBg,
              borderRadius: BorderRadius.circular(AppRadius.control),
              border: Border.all(color: tokens.panelBorder),
            ),
            child: Stack(
              children: [
                AnimatedPositioned(
                  duration: AppMotion.durationFor(context, AppMotion.hover),
                  curve: AppMotion.smoothCurve,
                  left: idx * segWidth,
                  top: 0,
                  bottom: 0,
                  width: segWidth,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: thumbBg,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: tokens.panelBorder),
                    ),
                  ),
                ),
                Row(
                  children: [
                    for (final (i, opt) in options.indexed)
                      Expanded(
                        child: Center(
                          child: Text(
                            opt.$2,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: i == idx
                                  ? FontWeight.w600
                                  : FontWeight.w500,
                              color: i == idx ? tokens.text : tokens.textMuted,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Clean geometric accent ring highlighting the selected Calendar day.
class PencilCircleOverlay extends StatelessWidget {
  const PencilCircleOverlay({
    super.key,
    required this.active,
    required this.color,
    required this.child,
    this.seed = 0,
  });

  final bool active;
  final Color color;
  final Widget child;
  final int seed;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: AppMotion.durationFor(context, AppMotion.hover),
      curve: AppMotion.smoothCurve,
      decoration: active
          ? BoxDecoration(
              shape: BoxShape.circle,
              color: color.withValues(alpha: 0.14),
              border: Border.all(color: color, width: 1.5),
            )
          : null,
      child: child,
    );
  }
}

/// Clean flat Varian checkbox used inside Planner tasks.
class PencilCheckBox extends StatelessWidget {
  const PencilCheckBox({
    super.key,
    required this.checked,
    required this.color,
    required this.boxColor,
    required this.borderColor,
    this.size = 18,
  });

  final bool checked;
  final Color color;
  final Color boxColor;
  final Color borderColor;
  final double size;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: AppMotion.durationFor(context, AppMotion.short),
      curve: AppMotion.smoothCurve,
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: checked ? color.withValues(alpha: 0.14) : boxColor,
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: checked ? color : borderColor, width: 1.2),
      ),
      child: checked
          ? CustomPaint(painter: _FlatCheckPainter(color: color))
          : null,
    );
  }
}

class _FlatCheckPainter extends CustomPainter {
  const _FlatCheckPainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(size.width * 0.22, size.height * 0.52)
      ..lineTo(size.width * 0.43, size.height * 0.74)
      ..lineTo(size.width * 0.80, size.height * 0.26);
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_FlatCheckPainter old) => old.color != color;
}

/// Clean task text with standard strikethrough when completed.
class PencilStrikeText extends StatelessWidget {
  const PencilStrikeText({
    super.key,
    required this.text,
    required this.struck,
    required this.style,
    required this.strikeColor,
    this.maxLines = 2,
  });

  final String text;
  final bool struck;
  final TextStyle style;
  final Color strikeColor;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      maxLines: maxLines,
      overflow: TextOverflow.ellipsis,
      style: struck
          ? style.copyWith(
              decoration: TextDecoration.lineThrough,
              decorationColor: strikeColor.withValues(alpha: 0.72),
            )
          : style,
    );
  }
}

/// Clean flat semantic status dot replacing the legacy 3D metallic push-pin.
class MagneticPinCap extends StatelessWidget {
  const MagneticPinCap({super.key, required this.color, this.size = 8});
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final dotSize = math.min(size, 8.0);
    return Container(
      width: dotSize,
      height: dotSize,
      decoration: BoxDecoration(shape: BoxShape.circle, color: color),
    );
  }
}

/// Legacy clipboard spring clip kept as an empty placeholder so Checklist cards
/// render with clean Varian card headers.
class ClipboardClipHeader extends StatelessWidget {
  const ClipboardClipHeader({super.key, required this.isDark});
  final bool isDark;

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

/// Legacy ruled notebook paper painter kept as a flat no-op.
class RuledPaperPainter extends CustomPainter {
  const RuledPaperPainter({
    required this.lineColor,
    required this.marginColor,
    this.spacing = 28,
    this.showMargin = true,
  });

  final Color lineColor;
  final Color marginColor;
  final double spacing;
  final bool showMargin;

  @override
  void paint(Canvas canvas, Size size) {}

  @override
  bool shouldRepaint(RuledPaperPainter old) => false;
}
