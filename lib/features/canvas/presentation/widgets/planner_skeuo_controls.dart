import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:varian/app/theme.dart';

/// Physical embossed push-button / keycap with vertical side lip, top specular
/// highlight, optional recessed LED indicator, and real press depression.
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
    this.lipDepth = 2.5,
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
    final depressed = _pressed && enabled;

    final darkPanel = const Color(0xFF1E293B);
    final accentFill = widget.forceDark
        ? const Color(0xFF2563EB)
        : tokens.accent;
    final accentFg = widget.forceDark ? Colors.white : tokens.accentForeground;
    final textMain = widget.forceDark ? const Color(0xFFE2E8F0) : tokens.text;
    final textMuted = widget.forceDark
        ? const Color(0xFF94A3B8)
        : tokens.textMuted;

    final baseFace = widget.accent
        ? accentFill
        : widget.active
        ? Color.alphaBlend(
            accentFill.withValues(alpha: isDark ? 0.24 : 0.14),
            widget.forceDark ? darkPanel : tokens.panelElevated,
          )
        : isDark
        ? Color.lerp(
            widget.forceDark ? darkPanel : tokens.panelElevated,
            Colors.white,
            _hovered ? 0.16 : 0.09,
          )!
        : Color.lerp(
            tokens.panelElevated,
            Colors.white,
            _hovered ? 0.96 : 0.85,
          )!;

    final topFace = Color.lerp(
      baseFace,
      Colors.white,
      widget.accent ? (isDark ? 0.16 : 0.18) : (isDark ? 0.09 : 0.65),
    )!;
    final bottomFace = Color.lerp(
      baseFace,
      const Color(0xFF020617),
      widget.accent ? 0.18 : (isDark ? 0.26 : 0.07),
    )!;
    final lipColor = widget.accent
        ? Color.lerp(accentFill, const Color(0xFF020617), 0.44)!
        : isDark
        ? const Color(0xFF090D16)
        : Color.lerp(tokens.text, Colors.white, 0.72)!;
    final rimColor = widget.accent
        ? Color.lerp(accentFill, const Color(0xFF020617), 0.28)!
        : widget.forceDark
        ? Colors.white.withValues(alpha: 0.14)
        : tokens.text.withValues(alpha: isDark ? 0.24 : 0.18);
    final labelColor = widget.accent
        ? accentFg
        : enabled
        ? textMain
        : textMuted.withValues(alpha: 0.5);

    final currentLip = depressed ? 0.5 : widget.lipDepth;
    final shiftY = depressed ? (widget.lipDepth - 0.5) : 0.0;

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
          child: SizedBox(
            height: widget.height + widget.lipDepth,
            child: Align(
              alignment: Alignment.topCenter,
              child: AnimatedContainer(
                duration: AppMotion.durationFor(
                  context,
                  const Duration(milliseconds: 70),
                ),
                curve: Curves.easeOut,
                margin: EdgeInsets.only(top: shiftY),
                height: widget.height,
                padding: EdgeInsets.symmetric(
                  horizontal: widget.horizontalPadding,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(7),
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [topFace, bottomFace],
                  ),
                  border: Border.all(color: rimColor, width: 1),
                  boxShadow: [
                    BoxShadow(color: lipColor, offset: Offset(0, currentLip)),
                    if (!depressed)
                      BoxShadow(
                        color: const Color(
                          0xFF020617,
                        ).withValues(alpha: isDark ? 0.34 : 0.14),
                        offset: Offset(0, currentLip + 1.5),
                        blurRadius: 3,
                      ),
                  ],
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
                              : tokens.textMuted.withValues(alpha: 0.35),
                          boxShadow: widget.active
                              ? [
                                  BoxShadow(
                                    color: widget.ledColor!.withValues(
                                      alpha: 0.65,
                                    ),
                                    blurRadius: 4,
                                  ),
                                ]
                              : null,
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
                        fontWeight: FontWeight.w700,
                        letterSpacing: AppTypography.sectionHeaderTracking,
                        height: 1.0,
                      ),
                    ),
                  ],
                ),
              ),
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

/// Physical sliding detent rocker switch on a recessed groove track.
/// Users can tap any detent OR drag the machined thumb horizontally.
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

    final trackBg = isDark
        ? Color.lerp(tokens.panelElevated, Colors.black, 0.35)!
        : Color.lerp(tokens.panelElevated, tokens.text, 0.09)!;
    final thumbTop = isDark
        ? Color.lerp(tokens.panelElevated, Colors.white, 0.2)!
        : Colors.white;
    final thumbBottom = isDark
        ? Color.lerp(tokens.panelElevated, Colors.white, 0.08)!
        : Color.lerp(tokens.panelElevated, tokens.text, 0.03)!;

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
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: tokens.text.withValues(alpha: isDark ? 0.2 : 0.14),
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(
                    0xFF020617,
                  ).withValues(alpha: isDark ? 0.45 : 0.08),
                  offset: const Offset(0, 1),
                  blurRadius: 2,
                ),
              ],
            ),
            child: Stack(
              children: [
                AnimatedPositioned(
                  duration: AppMotion.durationFor(
                    context,
                    const Duration(milliseconds: 160),
                  ),
                  curve: AppMotion.smoothCurve,
                  left: idx * segWidth,
                  top: 0,
                  bottom: 0,
                  width: segWidth,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(5.5),
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [thumbTop, thumbBottom],
                      ),
                      border: Border.all(
                        color: tokens.text.withValues(
                          alpha: isDark ? 0.24 : 0.16,
                        ),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(
                            0xFF020617,
                          ).withValues(alpha: isDark ? 0.4 : 0.14),
                          offset: const Offset(0, 1.5),
                          blurRadius: 2.5,
                        ),
                      ],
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
                                  ? FontWeight.w700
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

/// Hand-drawn animated graphite/red-pencil circle loop drawn around a
/// selected Calendar day, just like circling a date on a real desk calendar.
class PencilCircleOverlay extends StatefulWidget {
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
  State<PencilCircleOverlay> createState() => _PencilCircleOverlayState();
}

class _PencilCircleOverlayState extends State<PencilCircleOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 360),
      value: widget.active ? 1.0 : 0.0,
    );
  }

  @override
  void didUpdateWidget(PencilCircleOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active != oldWidget.active) {
      if (widget.active) {
        if (MediaQuery.disableAnimationsOf(context)) {
          _controller.value = 1.0;
        } else {
          _controller.forward(from: 0.0);
        }
      } else {
        _controller.value = 0.0;
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      children: [
        if (widget.active)
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: _controller,
                builder: (_, _) => CustomPaint(
                  painter: _PencilCirclePainter(
                    progress: Curves.easeOutCubic.transform(_controller.value),
                    color: widget.color,
                    seed: widget.seed,
                  ),
                ),
              ),
            ),
          ),
        widget.child,
      ],
    );
  }
}

class _PencilCirclePainter extends CustomPainter {
  const _PencilCirclePainter({
    required this.progress,
    required this.color,
    required this.seed,
  });

  final double progress;
  final Color color;
  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0.01) return;
    final center = size.center(Offset.zero);
    final rx = size.width * 0.44;
    final ry = size.height * 0.44;
    final wobblePhase = (seed % 7) * 0.55;

    final path = Path();
    const steps = 40;
    // Slight overshoot past 2*pi creates the authentic hand-drawn pencil loop.
    const totalAngle = math.pi * 2.18;
    for (var i = 0; i <= steps; i++) {
      final t = i / steps;
      final angle = -math.pi * 0.58 + totalAngle * t;
      final wobble =
          1.0 +
          0.055 * math.sin(angle * 3 + wobblePhase) +
          0.03 * math.cos(angle * 2 - wobblePhase);
      final overshootLift = t > 0.85 ? (t - 0.85) * 0.35 : 0.0;
      final x = center.dx + math.cos(angle) * rx * (wobble + overshootLift);
      final y =
          center.dy + math.sin(angle) * ry * (wobble - overshootLift * 0.4);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }

    final metric = path.computeMetrics().firstOrNull;
    if (metric == null) return;
    final drawn = metric.extractPath(0, metric.length * progress);

    // Primary graphite/red-pencil stroke.
    canvas.drawPath(
      drawn,
      Paint()
        ..color = color.withValues(alpha: 0.88)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    // Faint secondary offset tooth pass for real pencil lead texture.
    canvas.drawPath(
      drawn.shift(const Offset(0.6, 0.5)),
      Paint()
        ..color = color.withValues(alpha: 0.28)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_PencilCirclePainter old) =>
      old.progress != progress || old.color != color || old.seed != seed;
}

/// Hand-drawn animated pencil checkmark inside a recessed paper box.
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
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: boxColor,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: borderColor, width: 1.3),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF020617).withValues(alpha: 0.08),
            offset: const Offset(0, 1),
            blurRadius: 1,
          ),
        ],
      ),
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: checked ? 1.0 : 0.0),
        duration: AppMotion.durationFor(
          context,
          const Duration(milliseconds: 220),
        ),
        curve: Curves.easeOutCubic,
        builder: (_, p, _) => CustomPaint(
          painter: _PencilCheckPainter(progress: p, color: color),
        ),
      ),
    );
  }
}

class _PencilCheckPainter extends CustomPainter {
  const _PencilCheckPainter({required this.progress, required this.color});
  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0.01) return;
    final path = Path()
      ..moveTo(size.width * 0.18, size.height * 0.52)
      ..lineTo(size.width * 0.42, size.height * 0.77)
      ..lineTo(size.width * 0.86, size.height * 0.22);
    final metric = path.computeMetrics().firstOrNull;
    if (metric == null) return;
    final drawn = metric.extractPath(0, metric.length * progress);
    canvas.drawPath(
      drawn,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_PencilCheckPainter old) =>
      old.progress != progress || old.color != color;
}

/// Task text with an animated hand-drawn pencil strikethrough when completed.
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
    return Stack(
      alignment: Alignment.centerLeft,
      children: [
        Text(
          text,
          maxLines: maxLines,
          overflow: TextOverflow.ellipsis,
          style: style,
        ),
        if (struck)
          Positioned.fill(
            child: IgnorePointer(
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0.0, end: 1.0),
                duration: AppMotion.durationFor(
                  context,
                  const Duration(milliseconds: 260),
                ),
                curve: Curves.easeOutCubic,
                builder: (_, p, _) => CustomPaint(
                  painter: _PencilStrikePainter(
                    progress: p,
                    color: strikeColor,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _PencilStrikePainter extends CustomPainter {
  const _PencilStrikePainter({required this.progress, required this.color});
  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0.01) return;
    final yStart = size.height * 0.54;
    final yEnd = size.height * 0.48;
    final path = Path()
      ..moveTo(0, yStart)
      ..quadraticBezierTo(
        size.width * 0.5,
        (yStart + yEnd) / 2 - 1.2,
        size.width,
        yEnd,
      );
    final metric = path.computeMetrics().firstOrNull;
    if (metric == null) return;
    final drawn = metric.extractPath(0, metric.length * progress);
    canvas.drawPath(
      drawn,
      Paint()
        ..color = color.withValues(alpha: 0.72)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_PencilStrikePainter old) =>
      old.progress != progress || old.color != color;
}

/// Realistic metallic magnetic push-pin anchoring a physical Kanban card.
class MagneticPinCap extends StatelessWidget {
  const MagneticPinCap({super.key, required this.color, this.size = 11});
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final highlight = Color.lerp(color, Colors.white, 0.55)!;
    final shade = Color.lerp(color, const Color(0xFF020617), 0.35)!;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          center: const Alignment(-0.32, -0.35),
          radius: 0.9,
          colors: [highlight, color, shade],
        ),
        border: Border.all(
          color: const Color(0xFF020617).withValues(alpha: 0.2),
          width: 0.7,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF020617).withValues(alpha: 0.28),
            offset: const Offset(0, 1.8),
            blurRadius: 2.2,
          ),
        ],
      ),
    );
  }
}

/// Brushed metal clipboard spring clip for the physical Checklist paper pad.
class ClipboardClipHeader extends StatelessWidget {
  const ClipboardClipHeader({super.key, required this.isDark});
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final metalLight = isDark
        ? const Color(0xFFCBD5E1)
        : const Color(0xFFF1F5F9);
    final metalMid = isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8);
    final metalDark = isDark
        ? const Color(0xFF334155)
        : const Color(0xFF475569);
    return SizedBox(
      height: 20,
      child: Center(
        child: Container(
          width: 112,
          height: 16,
          decoration: BoxDecoration(
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(6),
              bottom: Radius.circular(8),
            ),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [metalLight, metalMid, metalDark],
              stops: const [0.0, 0.55, 1.0],
            ),
            border: Border.all(
              color: const Color(0xFF020617).withValues(alpha: 0.35),
              width: 0.8,
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF020617).withValues(alpha: 0.24),
                offset: const Offset(0, 2),
                blurRadius: 3,
              ),
            ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (var i = 0; i < 2; i++)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        center: const Alignment(-0.3, -0.3),
                        colors: [metalLight, metalDark],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Subtle ruled notebook lines painter for physical Agenda / Checklist paper.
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
  void paint(Canvas canvas, Size size) {
    final rule = Paint()
      ..color = lineColor
      ..strokeWidth = 0.8;
    for (var y = spacing; y < size.height; y += spacing) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), rule);
    }
    if (showMargin) {
      canvas.drawLine(
        const Offset(34, 0),
        Offset(34, size.height),
        Paint()
          ..color = marginColor
          ..strokeWidth = 1.0,
      );
    }
  }

  @override
  bool shouldRepaint(RuledPaperPainter old) =>
      old.lineColor != lineColor ||
      old.marginColor != marginColor ||
      old.spacing != spacing ||
      old.showMargin != showMargin;
}
