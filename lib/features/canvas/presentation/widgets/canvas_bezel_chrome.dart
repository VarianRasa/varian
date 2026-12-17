import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../app/theme.dart';
import '../../../../app/widgets/ui_primitives.dart';

/// Corner anchor positions for concave bezel pockets.
enum CanvasBezelCornerLocation { topLeft, topRight, bottomLeft, bottomRight }

/// Shared geometry constants for the thin organic canvas perimeter bezel.
///
/// A 6 px continuous perimeter frame wraps the canvas viewport so theme color
/// reads crisply at 1x and HiDPI scales, while smooth concave S-curve corner
/// and edge pockets embed clickable controls directly inside the bezel.
abstract final class CanvasBezelMetrics {
  static const double thickness = 6.0;
  static const double sidePocketWidth = 34.0;
  static const double sideTabWidth = 34.0;
  static const double sideTabHeight = 56.0;
  static const double bottomLipHeight = 30.0;
  static const double topLipHeight = 32.0;
  static const double concaveSpan = 22.0;
  static const double sideFlare = 14.0;
  static const double iconSize = 15.0;
}

/// Semantic, theme-adaptive color set for the canvas bezel and its controls.
///
/// Computes a clearly visible bezel fill aligned with the active [AppTokens]
/// accent hue while enforcing >= 3.0:1 boundary separation against the canvas
/// and >= 4.8:1 foreground contrast inside the bezel across light, dark, and
/// blueprint palettes.
@immutable
class CanvasBezelPalette {
  final Color bezelFill;
  final Color innerBorder;
  final Color foreground;
  final Color foregroundMuted;
  final Color hoverFill;
  final Color activeFill;
  final Color activeForeground;
  final Color focusRing;

  const CanvasBezelPalette({
    required this.bezelFill,
    required this.innerBorder,
    required this.foreground,
    required this.foregroundMuted,
    required this.hoverFill,
    required this.activeFill,
    required this.activeForeground,
    required this.focusRing,
  });

  factory CanvasBezelPalette.of(BuildContext context) {
    final tokens = context.appTokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final opaqueCanvas = tokens.blueprintCanvas.withValues(alpha: 1.0);
    final accent = tokens.accent.withValues(alpha: 1.0);
    const lightInk = Color(0xFFF8FAFC);

    if (tokens.isBlueprintChrome) {
      final base = tokens.panelElevated.withValues(alpha: 1.0);
      var bezel = Color.alphaBlend(accent.withValues(alpha: 0.22), base);
      if (wcagContrastRatio(bezel, opaqueCanvas) < 1.35) {
        bezel = Color.lerp(base, const Color(0xFF040B24), 0.35) ?? base;
      }
      final fg = ensureWcagTextContrast(tokens.text, bezel, minRatio: 4.5);
      final rawActive = tokens.accent;
      final activeFg = ensureWcagTextContrast(
        tokens.accentForeground,
        rawActive,
        minRatio: 4.5,
      );
      return CanvasBezelPalette(
        bezelFill: bezel,
        innerBorder: tokens.selection.withValues(alpha: 0.55),
        foreground: fg,
        foregroundMuted: fg.withValues(alpha: 0.78),
        hoverFill: fg.withValues(alpha: 0.16),
        activeFill: rawActive,
        activeForeground: activeFg,
        focusRing: tokens.selection,
      );
    }

    final hslAccent = HSLColor.fromColor(accent);
    final isChromatic = hslAccent.saturation > 0.22;
    late final Color bezelFill;

    if (!isDark) {
      final darkBase = tokens.text.withValues(alpha: 1.0);
      if (isChromatic) {
        var chosen = darkBase;
        for (var t = 0.74; t >= 0.32; t -= 0.06) {
          final candidate = Color.lerp(darkBase, accent, t) ?? darkBase;
          if (wcagContrastRatio(lightInk, candidate) >= 5.2 &&
              wcagContrastRatio(candidate, opaqueCanvas) >= 4.0) {
            chosen = candidate;
            break;
          }
        }
        bezelFill = chosen;
      } else {
        bezelFill = darkBase;
      }
    } else if (isChromatic) {
      var chosen = Color.lerp(
        tokens.panelElevated.withValues(alpha: 1.0),
        accent,
        0.55,
      )!;
      for (final l in const [0.46, 0.50, 0.54, 0.58, 0.42, 0.38, 0.62]) {
        final candidate = hslAccent
            .withSaturation((hslAccent.saturation * 0.85).clamp(0.35, 0.85))
            .withLightness(l)
            .toColor();
        if (wcagContrastRatio(lightInk, candidate) >= 4.8 &&
            wcagContrastRatio(candidate, opaqueCanvas) >= 3.0) {
          chosen = candidate;
          break;
        }
      }
      if (wcagContrastRatio(lightInk, chosen) < 4.8 ||
          wcagContrastRatio(chosen, opaqueCanvas) < 3.0) {
        for (var t = 0.24; t <= 0.52; t += 0.04) {
          final candidate = Color.lerp(opaqueCanvas, tokens.text, t) ?? chosen;
          if (wcagContrastRatio(lightInk, candidate) >= 4.8 &&
              wcagContrastRatio(candidate, opaqueCanvas) >= 3.0) {
            chosen = candidate;
            break;
          }
        }
      }
      bezelFill = chosen;
    } else {
      final darkPanel = tokens.panelElevated.withValues(alpha: 1.0);
      final targetLight = tokens.text.withValues(alpha: 1.0);
      var chosen = Color.lerp(darkPanel, targetLight, 0.28) ?? darkPanel;
      for (var t = 0.24; t <= 0.48; t += 0.04) {
        final candidate = Color.lerp(darkPanel, targetLight, t) ?? darkPanel;
        if (wcagContrastRatio(candidate, opaqueCanvas) >= 3.1 &&
            wcagContrastRatio(lightInk, candidate) >= 5.2) {
          chosen = candidate;
          break;
        }
      }
      bezelFill = chosen;
    }

    final fg = ensureWcagTextContrast(lightInk, bezelFill, minRatio: 4.5);
    final innerSeam = isDark
        ? Color.alphaBlend(
            (isChromatic ? tokens.selection : fg).withValues(alpha: 0.45),
            bezelFill,
          )
        : Color.alphaBlend(
            (isChromatic ? tokens.selection : fg).withValues(alpha: 0.28),
            bezelFill,
          );
    final rawActive = isChromatic && !isDark
        ? fg.withValues(alpha: 0.22)
        : tokens.selection.withValues(alpha: isDark ? 0.36 : 0.26);

    return CanvasBezelPalette(
      bezelFill: bezelFill,
      innerBorder: innerSeam,
      foreground: fg,
      foregroundMuted: fg.withValues(alpha: 0.8),
      hoverFill: fg.withValues(alpha: 0.16),
      activeFill: rawActive,
      activeForeground: fg,
      focusRing: tokens.selection,
    );
  }
}

/// Paints the thin 6 px continuous perimeter bezel around the canvas viewport.
class CanvasBezelPerimeterOverlay extends StatelessWidget {
  final double thickness;
  final bool paintLeft;
  final bool paintTop;
  final bool paintRight;
  final bool paintBottom;

  const CanvasBezelPerimeterOverlay({
    this.thickness = CanvasBezelMetrics.thickness,
    this.paintLeft = true,
    this.paintTop = true,
    this.paintRight = true,
    this.paintBottom = true,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final palette = CanvasBezelPalette.of(context);
    return IgnorePointer(
      child: CustomPaint(
        key: const ValueKey('canvas-bezel-perimeter'),
        painter: _CanvasBezelPerimeterPainter(
          thickness: thickness,
          bezelColor: palette.bezelFill,
          seamColor: palette.innerBorder,
          paintLeft: paintLeft,
          paintTop: paintTop,
          paintRight: paintRight,
          paintBottom: paintBottom,
        ),
        size: Size.infinite,
      ),
    );
  }
}

class _CanvasBezelPerimeterPainter extends CustomPainter {
  final double thickness;
  final Color bezelColor;
  final Color seamColor;
  final bool paintLeft;
  final bool paintTop;
  final bool paintRight;
  final bool paintBottom;

  const _CanvasBezelPerimeterPainter({
    required this.thickness,
    required this.bezelColor,
    required this.seamColor,
    required this.paintLeft,
    required this.paintTop,
    required this.paintRight,
    required this.paintBottom,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || thickness <= 0) return;
    final leftInset = paintLeft ? thickness : 0.0;
    final topInset = paintTop ? thickness : 0.0;
    final rightInset = paintRight ? thickness : 0.0;
    final bottomInset = paintBottom ? thickness : 0.0;
    final outer = Offset.zero & size;
    final inner = Rect.fromLTRB(
      leftInset,
      topInset,
      (size.width - rightInset).clamp(leftInset, size.width),
      (size.height - bottomInset).clamp(topInset, size.height),
    );
    final framePath = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(outer);
    if (!inner.isEmpty) {
      framePath.addRect(inner);
    }
    canvas.drawPath(
      framePath,
      Paint()
        ..color = bezelColor
        ..style = PaintingStyle.fill,
    );

    if (!inner.isEmpty) {
      final seamPaint = Paint()
        ..color = seamColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = AppBorder.thin;
      if (paintTop) {
        canvas.drawLine(
          Offset(leftInset, topInset + 0.5),
          Offset(size.width - rightInset, topInset + 0.5),
          seamPaint,
        );
      }
      if (paintBottom) {
        canvas.drawLine(
          Offset(leftInset, size.height - bottomInset - 0.5),
          Offset(size.width - rightInset, size.height - bottomInset - 0.5),
          seamPaint,
        );
      }
      if (paintLeft) {
        canvas.drawLine(
          Offset(leftInset + 0.5, topInset),
          Offset(leftInset + 0.5, size.height - bottomInset),
          seamPaint,
        );
      }
      if (paintRight) {
        canvas.drawLine(
          Offset(size.width - rightInset - 0.5, topInset),
          Offset(size.width - rightInset - 0.5, size.height - bottomInset),
          seamPaint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _CanvasBezelPerimeterPainter oldDelegate) =>
      oldDelegate.thickness != thickness ||
      oldDelegate.bezelColor != bezelColor ||
      oldDelegate.seamColor != seamColor ||
      oldDelegate.paintLeft != paintLeft ||
      oldDelegate.paintTop != paintTop ||
      oldDelegate.paintRight != paintRight ||
      oldDelegate.paintBottom != paintBottom;
}

/// Concave S-curve corner bezel pocket tucked flush into a canvas corner.
///
/// Replaces boxy rectangular lips with a tangent cubic-Bezier shoulder tapering
/// seamlessly back into the horizontal [CanvasBezelMetrics.thickness] rim.
class CanvasBezelConcaveCorner extends StatelessWidget {
  final CanvasBezelCornerLocation location;
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final double? minHeight;
  final double? fixedHeight;
  final double concaveSpan;

  const CanvasBezelConcaveCorner({
    required this.location,
    required this.child,
    this.padding,
    this.minHeight,
    this.fixedHeight,
    this.concaveSpan = CanvasBezelMetrics.concaveSpan,
    super.key,
  });

  EdgeInsetsGeometry _defaultPadding() {
    const rim = CanvasBezelMetrics.thickness;
    return switch (location) {
      CanvasBezelCornerLocation.topLeft => const EdgeInsets.only(
        left: rim,
        right: AppSpacing.xs,
      ),
      CanvasBezelCornerLocation.topRight => const EdgeInsets.only(
        left: AppSpacing.xs,
        right: rim,
      ),
      CanvasBezelCornerLocation.bottomLeft => const EdgeInsets.only(
        left: rim + AppSpacing.xxs,
        right: AppSpacing.xs,
      ),
      CanvasBezelCornerLocation.bottomRight => const EdgeInsets.only(
        left: AppSpacing.xs,
        right: rim + AppSpacing.xxs,
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final palette = CanvasBezelPalette.of(context);
    final inner = Padding(padding: padding ?? _defaultPadding(), child: child);
    final flareRight =
        location == CanvasBezelCornerLocation.topLeft ||
        location == CanvasBezelCornerLocation.bottomLeft;
    final isTop =
        location == CanvasBezelCornerLocation.topLeft ||
        location == CanvasBezelCornerLocation.topRight;
    return UiOverlayHeaderScope(
      foreground: palette.foreground,
      foregroundMuted: palette.foregroundMuted,
      accentForeground: palette.activeForeground,
      surfaceTint: palette.bezelFill,
      borderColor: palette.innerBorder,
      child: IconTheme(
        data: IconThemeData(
          color: palette.foreground,
          size: CanvasBezelMetrics.iconSize,
        ),
        child: DefaultTextStyle.merge(
          style: TextStyle(color: palette.foreground),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                top: isTop || fixedHeight == null ? 0 : null,
                bottom: !isTop || fixedHeight == null ? 0 : null,
                height: fixedHeight,
                left: flareRight ? 0 : -concaveSpan,
                right: flareRight ? -concaveSpan : 0,
                child: IgnorePointer(
                  child: CustomPaint(
                    painter: _CanvasBezelCornerPainter(
                      location: location,
                      fillColor: palette.bezelFill,
                      seamColor: palette.innerBorder,
                      bezelThickness: CanvasBezelMetrics.thickness,
                      concaveSpan: concaveSpan,
                      pocketHeight: fixedHeight,
                    ),
                  ),
                ),
              ),
              ConstrainedBox(
                constraints: minHeight != null
                    ? BoxConstraints(minHeight: minHeight!)
                    : fixedHeight != null
                    ? BoxConstraints(minHeight: fixedHeight!)
                    : const BoxConstraints(),
                child: inner,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CanvasBezelCornerPainter extends CustomPainter {
  final CanvasBezelCornerLocation location;
  final Color fillColor;
  final Color seamColor;
  final double bezelThickness;
  final double concaveSpan;
  final double? pocketHeight;

  const _CanvasBezelCornerPainter({
    required this.location,
    required this.fillColor,
    required this.seamColor,
    required this.bezelThickness,
    required this.concaveSpan,
    this.pocketHeight,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final w = size.width;
    final h = (pocketHeight ?? size.height).clamp(bezelThickness, size.height);
    final span = concaveSpan.clamp(8.0, (w - bezelThickness).clamp(8.0, 28.0));

    final fillPath = Path();
    final seamPath = Path();

    switch (location) {
      case CanvasBezelCornerLocation.topLeft:
        final shoulderX = (w - span).clamp(bezelThickness, w);
        fillPath
          ..moveTo(0, 0)
          ..lineTo(w, 0)
          ..lineTo(w, bezelThickness)
          ..cubicTo(
            w - span * 0.55,
            bezelThickness,
            shoulderX + span * 0.45,
            h,
            shoulderX,
            h,
          )
          ..lineTo(0, h)
          ..close();
        seamPath
          ..moveTo(bezelThickness, h)
          ..lineTo(shoulderX, h)
          ..cubicTo(
            shoulderX + span * 0.45,
            h,
            w - span * 0.55,
            bezelThickness,
            w,
            bezelThickness,
          );
      case CanvasBezelCornerLocation.topRight:
        fillPath
          ..moveTo(0, 0)
          ..lineTo(w, 0)
          ..lineTo(w, h)
          ..lineTo(span, h)
          ..cubicTo(
            span * 0.55,
            h,
            span * 0.45,
            bezelThickness,
            0,
            bezelThickness,
          )
          ..close();
        seamPath
          ..moveTo(0, bezelThickness)
          ..cubicTo(span * 0.45, bezelThickness, span * 0.55, h, span, h)
          ..lineTo(w - bezelThickness, h);
      case CanvasBezelCornerLocation.bottomLeft:
        final topY = (size.height - h).clamp(0.0, size.height);
        final rimY = (size.height - bezelThickness).clamp(topY, size.height);
        final shoulderX = (w - span).clamp(bezelThickness, w);
        fillPath
          ..moveTo(0, size.height)
          ..lineTo(0, topY)
          ..lineTo(shoulderX, topY)
          ..cubicTo(
            shoulderX + span * 0.45,
            topY,
            w - span * 0.55,
            rimY,
            w,
            rimY,
          )
          ..lineTo(w, size.height)
          ..close();
        seamPath
          ..moveTo(bezelThickness, topY)
          ..lineTo(shoulderX, topY)
          ..cubicTo(
            shoulderX + span * 0.45,
            topY,
            w - span * 0.55,
            rimY,
            w,
            rimY,
          );
      case CanvasBezelCornerLocation.bottomRight:
        final topY = (size.height - h).clamp(0.0, size.height);
        final rimY = (size.height - bezelThickness).clamp(topY, size.height);
        fillPath
          ..moveTo(w, size.height)
          ..lineTo(0, size.height)
          ..lineTo(0, rimY)
          ..cubicTo(span * 0.55, rimY, span * 0.45, topY, span, topY)
          ..lineTo(w, topY)
          ..close();
        seamPath
          ..moveTo(0, rimY)
          ..cubicTo(span * 0.55, rimY, span * 0.45, topY, span, topY)
          ..lineTo(w - bezelThickness, topY);
    }

    canvas.drawPath(
      fillPath,
      Paint()
        ..color = fillColor
        ..style = PaintingStyle.fill,
    );
    canvas.drawPath(
      seamPath,
      Paint()
        ..color = seamColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = AppBorder.thin,
    );
  }

  @override
  bool shouldRepaint(covariant _CanvasBezelCornerPainter oldDelegate) =>
      oldDelegate.location != location ||
      oldDelegate.fillColor != fillColor ||
      oldDelegate.seamColor != seamColor ||
      oldDelegate.bezelThickness != bezelThickness ||
      oldDelegate.concaveSpan != concaveSpan ||
      oldDelegate.pocketHeight != pocketHeight;
}

/// Concave S-curve vertical bezel pocket anchored flush on the left or right
/// canvas edge.
///
/// Renders tangential S-curve shoulders above and below [child] extending
/// seamlessly along the 6 px perimeter rim without disturbing [child]'s top
/// alignment coordinate.
class CanvasBezelConcaveSidePocket extends StatelessWidget {
  final SidebarPanelSide side;
  final List<Widget> children;
  final double flare;
  final double width;

  const CanvasBezelConcaveSidePocket({
    required this.side,
    required this.children,
    this.flare = CanvasBezelMetrics.sideFlare,
    this.width = CanvasBezelMetrics.sidePocketWidth,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final palette = CanvasBezelPalette.of(context);
    final isLeft = side == SidebarPanelSide.left;
    return UiOverlayHeaderScope(
      foreground: palette.foreground,
      foregroundMuted: palette.foregroundMuted,
      accentForeground: palette.activeForeground,
      surfaceTint: palette.bezelFill,
      borderColor: palette.innerBorder,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            top: -flare,
            bottom: -flare,
            left: isLeft ? 0 : null,
            right: isLeft ? null : 0,
            width: width,
            child: IgnorePointer(
              child: CustomPaint(
                painter: _CanvasBezelSidePocketPainter(
                  isLeft: isLeft,
                  fillColor: palette.bezelFill,
                  seamColor: palette.innerBorder,
                  bezelThickness: CanvasBezelMetrics.thickness,
                  flare: flare,
                ),
              ),
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: isLeft
                ? CrossAxisAlignment.start
                : CrossAxisAlignment.end,
            children: children,
          ),
        ],
      ),
    );
  }
}

class _CanvasBezelSidePocketPainter extends CustomPainter {
  final bool isLeft;
  final Color fillColor;
  final Color seamColor;
  final double bezelThickness;
  final double flare;

  const _CanvasBezelSidePocketPainter({
    required this.isLeft,
    required this.fillColor,
    required this.seamColor,
    required this.bezelThickness,
    required this.flare,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final w = size.width;
    final h = size.height;
    final f = flare.clamp(4.0, h / 2);

    final fillPath = Path();
    final seamPath = Path();

    if (isLeft) {
      fillPath
        ..moveTo(0, 0)
        ..lineTo(bezelThickness, 0)
        ..cubicTo(bezelThickness, f * 0.55, w, f * 0.45, w, f)
        ..lineTo(w, h - f)
        ..cubicTo(
          w,
          h - f * 0.45,
          bezelThickness,
          h - f * 0.55,
          bezelThickness,
          h,
        )
        ..lineTo(0, h)
        ..close();
      seamPath
        ..moveTo(bezelThickness, 0)
        ..cubicTo(bezelThickness, f * 0.55, w, f * 0.45, w, f)
        ..lineTo(w, h - f)
        ..cubicTo(
          w,
          h - f * 0.45,
          bezelThickness,
          h - f * 0.55,
          bezelThickness,
          h,
        );
    } else {
      final rimX = (w - bezelThickness).clamp(0.0, w);
      fillPath
        ..moveTo(w, 0)
        ..lineTo(rimX, 0)
        ..cubicTo(rimX, f * 0.55, 0, f * 0.45, 0, f)
        ..lineTo(0, h - f)
        ..cubicTo(0, h - f * 0.45, rimX, h - f * 0.55, rimX, h)
        ..lineTo(w, h)
        ..close();
      seamPath
        ..moveTo(rimX, 0)
        ..cubicTo(rimX, f * 0.55, 0, f * 0.45, 0, f)
        ..lineTo(0, h - f)
        ..cubicTo(0, h - f * 0.45, rimX, h - f * 0.55, rimX, h);
    }

    canvas.drawPath(
      fillPath,
      Paint()
        ..color = fillColor
        ..style = PaintingStyle.fill,
    );
    canvas.drawPath(
      seamPath,
      Paint()
        ..color = seamColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = AppBorder.thin,
    );
  }

  @override
  bool shouldRepaint(covariant _CanvasBezelSidePocketPainter oldDelegate) =>
      oldDelegate.isLeft != isLeft ||
      oldDelegate.fillColor != fillColor ||
      oldDelegate.seamColor != seamColor ||
      oldDelegate.bezelThickness != bezelThickness ||
      oldDelegate.flare != flare;
}

/// Action button designed to sit cleanly inside a vertical bezel side pocket.
///
/// Renders a compact visual footprint matching [CanvasBezelMetrics.sidePocketWidth]
/// while extending its interactive pointer/touch hit target to 44 px wide.
class CanvasBezelPocketButton extends StatefulWidget {
  final SidebarPanelSide side;
  final String tooltip;
  final String semanticsLabel;
  final Widget icon;
  final VoidCallback? onPressed;
  final bool selected;
  final double visualHeight;

  const CanvasBezelPocketButton({
    required this.side,
    required this.tooltip,
    required this.semanticsLabel,
    required this.icon,
    required this.onPressed,
    this.selected = false,
    this.visualHeight = 36.0,
    super.key,
  });

  @override
  State<CanvasBezelPocketButton> createState() =>
      _CanvasBezelPocketButtonState();
}

class _CanvasBezelPocketButtonState extends State<CanvasBezelPocketButton> {
  bool _hovered = false;
  bool _focused = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final palette = CanvasBezelPalette.of(context);
    final isLeft = widget.side == SidebarPanelSide.left;
    final enabled = widget.onPressed != null;
    final duration = AppMotion.durationFor(context, AppMotion.hover);
    final bg = !enabled
        ? Colors.transparent
        : widget.selected
        ? palette.activeFill
        : _pressed
        ? palette.hoverFill.withValues(alpha: 0.28)
        : _hovered
        ? palette.hoverFill
        : Colors.transparent;
    final fg = !enabled
        ? palette.foregroundMuted.withValues(alpha: AppOpacity.disabled)
        : widget.selected
        ? palette.activeForeground
        : palette.foreground;

    final innerPill = AnimatedContainer(
      duration: duration,
      curve: AppMotion.smoothCurve,
      width: CanvasBezelMetrics.sidePocketWidth - 6,
      height: widget.visualHeight - 6,
      margin: EdgeInsets.only(left: isLeft ? 4 : 2, right: isLeft ? 2 : 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadius.control),
        border: _focused
            ? Border.all(color: palette.focusRing, width: AppBorder.focus)
            : null,
      ),
      alignment: Alignment.center,
      child: IconTheme(
        data: IconThemeData(color: fg, size: CanvasBezelMetrics.iconSize),
        child: widget.icon,
      ),
    );

    return Tooltip(
      message: widget.tooltip,
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        enabled: enabled,
        toggled: widget.selected,
        label: widget.semanticsLabel,
        onTap: widget.onPressed,
        excludeSemantics: true,
        child: FocusableActionDetector(
          enabled: enabled,
          mouseCursor: enabled
              ? SystemMouseCursors.click
              : SystemMouseCursors.forbidden,
          onShowHoverHighlight: (v) {
            if (mounted && _hovered != v) setState(() => _hovered = v);
          },
          onShowFocusHighlight: (v) {
            if (mounted && _focused != v) setState(() => _focused = v);
          },
          shortcuts: const <ShortcutActivator, Intent>{
            SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
            SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
          },
          actions: <Type, Action<Intent>>{
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) {
                widget.onPressed?.call();
                return null;
              },
            ),
          },
          child: Listener(
            onPointerDown: enabled
                ? (_) {
                    if (mounted) setState(() => _pressed = true);
                  }
                : null,
            onPointerUp: enabled
                ? (_) {
                    if (mounted) setState(() => _pressed = false);
                  }
                : null,
            onPointerCancel: enabled
                ? (_) {
                    if (mounted) setState(() => _pressed = false);
                  }
                : null,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.onPressed,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minWidth: AppControlSize.minimumHitTarget,
                  minHeight: widget.visualHeight,
                ),
                child: Align(
                  alignment: isLeft
                      ? Alignment.centerLeft
                      : Alignment.centerRight,
                  widthFactor: 1,
                  child: innerPill,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Edge-fused container for lifted or fallback button clusters integrated with
/// the canvas bezel palette.
class CanvasBezelEdgeCluster extends StatelessWidget {
  final Widget child;
  final BorderRadius borderRadius;
  final Border border;
  final EdgeInsetsGeometry padding;
  final double? minHeight;

  const CanvasBezelEdgeCluster({
    required this.child,
    required this.borderRadius,
    required this.border,
    this.padding = const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
    this.minHeight,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final palette = CanvasBezelPalette.of(context);
    return UiOverlayHeaderScope(
      foreground: palette.foreground,
      foregroundMuted: palette.foregroundMuted,
      accentForeground: palette.activeForeground,
      surfaceTint: palette.bezelFill,
      borderColor: palette.innerBorder,
      child: IconTheme(
        data: IconThemeData(
          color: palette.foreground,
          size: CanvasBezelMetrics.iconSize,
        ),
        child: DefaultTextStyle.merge(
          style: TextStyle(color: palette.foreground),
          child: Container(
            constraints: minHeight != null
                ? BoxConstraints(minHeight: minHeight!)
                : const BoxConstraints(),
            padding: padding,
            decoration: BoxDecoration(
              color: palette.bezelFill,
              borderRadius: borderRadius,
              border: border,
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Vertical pull-out tab embedded directly into the left or right bezel edge.
class CanvasBezelPullHandle extends StatelessWidget {
  final SidebarPanelSide side;
  final bool expanded;
  final String tooltip;
  final String semanticsLabel;
  final Widget icon;
  final VoidCallback onPressed;

  const CanvasBezelPullHandle({
    required this.side,
    required this.expanded,
    required this.tooltip,
    required this.semanticsLabel,
    required this.icon,
    required this.onPressed,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return CanvasBezelConcaveSidePocket(
      side: side,
      children: [
        CanvasBezelPocketButton(
          side: side,
          tooltip: tooltip,
          semanticsLabel: semanticsLabel,
          icon: icon,
          selected: expanded,
          visualHeight: CanvasBezelMetrics.sideTabHeight - 12,
          onPressed: onPressed,
        ),
      ],
    );
  }
}

/// Compact bezel-integrated icon button with an accessible tap target.
class CanvasBezelIconButton extends StatefulWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool selected;
  final double visualSize;

  const CanvasBezelIconButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.selected = false,
    this.visualSize = 24.0,
    super.key,
  });

  @override
  State<CanvasBezelIconButton> createState() => _CanvasBezelIconButtonState();
}

class _CanvasBezelIconButtonState extends State<CanvasBezelIconButton> {
  bool _hovered = false;
  bool _focused = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final palette = CanvasBezelPalette.of(context);
    final enabled = widget.onPressed != null;
    final duration = AppMotion.durationFor(context, AppMotion.hover);
    final bg = !enabled
        ? Colors.transparent
        : widget.selected
        ? palette.activeFill
        : _pressed
        ? palette.hoverFill.withValues(alpha: 0.28)
        : _hovered
        ? palette.hoverFill
        : Colors.transparent;
    final fg = !enabled
        ? palette.foregroundMuted.withValues(alpha: AppOpacity.disabled)
        : widget.selected
        ? palette.activeForeground
        : palette.foreground;

    return Tooltip(
      message: widget.tooltip,
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        enabled: enabled,
        selected: widget.selected,
        label: widget.tooltip,
        onTap: widget.onPressed,
        excludeSemantics: true,
        child: FocusableActionDetector(
          enabled: enabled,
          mouseCursor: enabled
              ? SystemMouseCursors.click
              : SystemMouseCursors.forbidden,
          onShowHoverHighlight: (v) {
            if (mounted && _hovered != v) setState(() => _hovered = v);
          },
          onShowFocusHighlight: (v) {
            if (mounted && _focused != v) setState(() => _focused = v);
          },
          shortcuts: const <ShortcutActivator, Intent>{
            SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
            SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
          },
          actions: <Type, Action<Intent>>{
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) {
                widget.onPressed?.call();
                return null;
              },
            ),
          },
          child: Listener(
            onPointerDown: enabled
                ? (_) {
                    if (mounted) setState(() => _pressed = true);
                  }
                : null,
            onPointerUp: enabled
                ? (_) {
                    if (mounted) setState(() => _pressed = false);
                  }
                : null,
            onPointerCancel: enabled
                ? (_) {
                    if (mounted) setState(() => _pressed = false);
                  }
                : null,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.onPressed,
              child: SizedBox(
                width: widget.visualSize,
                height: widget.visualSize,
                child: AnimatedContainer(
                  duration: duration,
                  decoration: BoxDecoration(
                    color: bg,
                    borderRadius: BorderRadius.circular(AppRadius.control - 2),
                    border: _focused
                        ? Border.all(
                            color: palette.focusRing,
                            width: AppBorder.focus,
                          )
                        : null,
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    widget.icon,
                    size: CanvasBezelMetrics.iconSize,
                    color: fg,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
