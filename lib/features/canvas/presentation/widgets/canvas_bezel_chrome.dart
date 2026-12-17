import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../../../../app/theme.dart';
import '../../../../app/widgets/ui_primitives.dart';

/// Corner anchor positions for concave bezel pockets.
enum CanvasBezelCornerLocation { topLeft, topRight, bottomLeft, bottomRight }

/// Shared geometry constants for the thin liquid perimeter bezel.
///
/// A 6 px continuous perimeter frame wraps the canvas viewport so theme color
/// reads crisply at 1x and HiDPI scales, while relaxed liquid S-curve corner
/// and edge pockets embed clickable controls directly inside the bezel.
abstract final class CanvasBezelMetrics {
  static const double thickness = 6.0;
  static const double sidePocketWidth = 38.0;
  static const double sideTabWidth = 38.0;
  static const double sideTabHeight = 56.0;
  static const double bottomLipHeight = 34.0;
  static const double topLipHeight = 34.0;
  static const double concaveSpan = 38.0;
  static const double cornerGusset = 16.0;
  static const double sideFlare = 26.0;
  static const double iconSize = 16.0;
}

/// Semantic, theme-adaptive color set for the canvas bezel and its controls.
///
/// Computes a clearly visible bezel fill aligned with the active [AppTokens]
/// accent hue while enforcing >= 3.0:1 boundary separation against the canvas
/// and >= 4.5:1 foreground contrast inside the bezel across light, dark, and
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
        ? fg.withValues(alpha: 0.24)
        : tokens.selection.withValues(alpha: isDark ? 0.38 : 0.28);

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

/// Paints the thin 6 px continuous perimeter bezel with softly filleted inner
/// corners around the canvas viewport.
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
      final cornerR = (inner.shortestSide * 0.25).clamp(0.0, 12.0);
      framePath.addRRect(
        RRect.fromRectAndCorners(
          inner,
          topLeft: paintTop && paintLeft
              ? Radius.circular(cornerR)
              : Radius.zero,
          topRight: paintTop && paintRight
              ? Radius.circular(cornerR)
              : Radius.zero,
          bottomLeft: paintBottom && paintLeft
              ? Radius.circular(cornerR)
              : Radius.zero,
          bottomRight: paintBottom && paintRight
              ? Radius.circular(cornerR)
              : Radius.zero,
        ),
      );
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
      final cornerR = (inner.shortestSide * 0.25).clamp(0.0, 12.0);
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          inner.deflate(0.5),
          topLeft: paintTop && paintLeft
              ? Radius.circular(cornerR)
              : Radius.zero,
          topRight: paintTop && paintRight
              ? Radius.circular(cornerR)
              : Radius.zero,
          bottomLeft: paintBottom && paintLeft
              ? Radius.circular(cornerR)
              : Radius.zero,
          bottomRight: paintBottom && paintRight
              ? Radius.circular(cornerR)
              : Radius.zero,
        ),
        seamPaint,
      );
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

/// Liquid concave S-curve corner bezel pocket tucked flush into a canvas
/// corner with tangential transitions into both horizontal and vertical rims.
class CanvasBezelConcaveCorner extends StatelessWidget {
  final CanvasBezelCornerLocation location;
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final double? minHeight;
  final double? fixedHeight;
  final double concaveSpan;
  final double cornerGusset;

  const CanvasBezelConcaveCorner({
    required this.location,
    required this.child,
    this.padding,
    this.minHeight,
    this.fixedHeight,
    this.concaveSpan = CanvasBezelMetrics.concaveSpan,
    this.cornerGusset = CanvasBezelMetrics.cornerGusset,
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
    final paintHeight = fixedHeight != null
        ? fixedHeight! + cornerGusset
        : null;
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
                top: isTop ? 0 : (paintHeight == null ? -cornerGusset : null),
                bottom: !isTop
                    ? 0
                    : (paintHeight == null ? -cornerGusset : null),
                height: paintHeight,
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
                      cornerGusset: cornerGusset,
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
  final double cornerGusset;
  final double? pocketHeight;

  const _CanvasBezelCornerPainter({
    required this.location,
    required this.fillColor,
    required this.seamColor,
    required this.bezelThickness,
    required this.concaveSpan,
    required this.cornerGusset,
    this.pocketHeight,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final w = size.width;
    final gusset = cornerGusset.clamp(0.0, size.height * 0.35);
    final h = (pocketHeight ?? (size.height - gusset)).clamp(
      bezelThickness,
      size.height,
    );
    final span = concaveSpan.clamp(8.0, (w - bezelThickness).clamp(8.0, 56.0));
    final innerCornerR = (h - bezelThickness).clamp(0.0, 14.0);

    final fillPath = Path();
    final seamPath = Path();

    switch (location) {
      case CanvasBezelCornerLocation.topLeft:
        final shoulderX = (w - span).clamp(bezelThickness + innerCornerR, w);
        final vCurveX = bezelThickness + innerCornerR;
        final vTailY = (h + gusset).clamp(h, size.height);
        fillPath
          ..moveTo(0, 0)
          ..lineTo(w, 0)
          ..lineTo(w, bezelThickness)
          ..cubicTo(
            w - span * 0.64,
            bezelThickness,
            shoulderX + span * 0.36,
            h,
            shoulderX,
            h,
          )
          ..lineTo(vCurveX, h)
          ..quadraticBezierTo(bezelThickness, h, bezelThickness, vTailY)
          ..lineTo(0, vTailY)
          ..close();
        seamPath
          ..moveTo(bezelThickness, vTailY)
          ..quadraticBezierTo(bezelThickness, h, vCurveX, h)
          ..lineTo(shoulderX, h)
          ..cubicTo(
            shoulderX + span * 0.36,
            h,
            w - span * 0.64,
            bezelThickness,
            w,
            bezelThickness,
          );
      case CanvasBezelCornerLocation.topRight:
        final vCurveX = (w - bezelThickness - innerCornerR).clamp(0.0, w);
        final vTailY = (h + gusset).clamp(h, size.height);
        fillPath
          ..moveTo(0, 0)
          ..lineTo(w, 0)
          ..lineTo(w, vTailY)
          ..lineTo(w - bezelThickness, vTailY)
          ..quadraticBezierTo(w - bezelThickness, h, vCurveX, h)
          ..lineTo(span.clamp(0.0, vCurveX), h)
          ..cubicTo(
            span * 0.64,
            h,
            span * 0.36,
            bezelThickness,
            0,
            bezelThickness,
          )
          ..close();
        seamPath
          ..moveTo(0, bezelThickness)
          ..cubicTo(
            span * 0.36,
            bezelThickness,
            span * 0.64,
            h,
            span.clamp(0.0, vCurveX),
            h,
          )
          ..lineTo(vCurveX, h)
          ..quadraticBezierTo(
            w - bezelThickness,
            h,
            w - bezelThickness,
            vTailY,
          );
      case CanvasBezelCornerLocation.bottomLeft:
        final topY = (size.height - h).clamp(0.0, size.height);
        final rimY = (size.height - bezelThickness).clamp(topY, size.height);
        final shoulderX = (w - span).clamp(bezelThickness + innerCornerR, w);
        final vCurveX = bezelThickness + innerCornerR;
        final vTailY = (topY - gusset).clamp(0.0, topY);
        fillPath
          ..moveTo(0, size.height)
          ..lineTo(0, vTailY)
          ..lineTo(bezelThickness, vTailY)
          ..quadraticBezierTo(bezelThickness, topY, vCurveX, topY)
          ..lineTo(shoulderX, topY)
          ..cubicTo(
            shoulderX + span * 0.36,
            topY,
            w - span * 0.64,
            rimY,
            w,
            rimY,
          )
          ..lineTo(w, size.height)
          ..close();
        seamPath
          ..moveTo(bezelThickness, vTailY)
          ..quadraticBezierTo(bezelThickness, topY, vCurveX, topY)
          ..lineTo(shoulderX, topY)
          ..cubicTo(
            shoulderX + span * 0.36,
            topY,
            w - span * 0.64,
            rimY,
            w,
            rimY,
          );
      case CanvasBezelCornerLocation.bottomRight:
        final topY = (size.height - h).clamp(0.0, size.height);
        final rimY = (size.height - bezelThickness).clamp(topY, size.height);
        final vCurveX = (w - bezelThickness - innerCornerR).clamp(0.0, w);
        final vTailY = (topY - gusset).clamp(0.0, topY);
        fillPath
          ..moveTo(w, size.height)
          ..lineTo(0, size.height)
          ..lineTo(0, rimY)
          ..cubicTo(
            span * 0.64,
            rimY,
            span * 0.36,
            topY,
            span.clamp(0.0, vCurveX),
            topY,
          )
          ..lineTo(vCurveX, topY)
          ..quadraticBezierTo(
            w - bezelThickness,
            topY,
            w - bezelThickness,
            vTailY,
          )
          ..lineTo(w, vTailY)
          ..close();
        seamPath
          ..moveTo(0, rimY)
          ..cubicTo(
            span * 0.64,
            rimY,
            span * 0.36,
            topY,
            span.clamp(0.0, vCurveX),
            topY,
          )
          ..lineTo(vCurveX, topY)
          ..quadraticBezierTo(
            w - bezelThickness,
            topY,
            w - bezelThickness,
            vTailY,
          );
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
      oldDelegate.cornerGusset != cornerGusset ||
      oldDelegate.pocketHeight != pocketHeight;
}

/// Screen edge toward which a bezel pocket retracts when not hovered.
enum CanvasBezelEdgeAnchor { top, left, right, bottom }

/// Coordinates click-to-pin state across all canvas bezel bars and releases
/// them when the user taps on empty canvas.
class CanvasBezelLatchController extends ChangeNotifier {
  int _collapseGeneration = 0;
  final Map<UiDialogDockEdge, CanvasBezelLiquidRevealState> _reveals = {};

  /// Incremented every time empty-canvas tap requests all bezel bars to hide.
  int get collapseGeneration => _collapseGeneration;

  void _registerReveal(
    UiDialogDockEdge edge,
    CanvasBezelLiquidRevealState state,
  ) {
    _reveals[edge] = state;
  }

  void _unregisterReveal(
    UiDialogDockEdge edge,
    CanvasBezelLiquidRevealState state,
  ) {
    if (identical(_reveals[edge], state)) {
      _reveals.remove(edge);
    }
  }

  /// Whether an active [CanvasBezelLiquidReveal] is registered for [edge].
  bool hasReveal(UiDialogDockEdge edge) => _reveals[edge]?.mounted == true;

  /// Global bounds of an active expanded bezel bar at [edge], if visible.
  Rect? expandedRectForEdge(UiDialogDockEdge edge) {
    final state = _reveals[edge];
    if (state == null || !state.mounted) return null;
    if (state.progress < 0.2 && !state.isTargetExpanded) return null;
    final obj = state.context.findRenderObject();
    if (obj is! RenderBox || !obj.hasSize) return null;
    return obj.localToGlobal(Offset.zero) & obj.size;
  }

  /// Unpins all latched bezel bars so they retract smoothly when not hovered.
  void collapseAll() {
    _collapseGeneration += 1;
    notifyListeners();
  }
}

/// Inherited scope exposing [CanvasBezelLatchController] to nested bezel bars.
class CanvasBezelLatchScope
    extends InheritedNotifier<CanvasBezelLatchController> {
  const CanvasBezelLatchScope({
    required CanvasBezelLatchController controller,
    required super.child,
    super.key,
  }) : super(notifier: controller);

  static CanvasBezelLatchController? maybeOf(
    BuildContext context, {
    bool listen = true,
  }) {
    final scope = listen
        ? context.dependOnInheritedWidgetOfExactType<CanvasBezelLatchScope>()
        : context.getInheritedWidgetOfExactType<CanvasBezelLatchScope>();
    return scope?.notifier;
  }
}

/// Visual animation mode used by [CanvasBezelLiquidReveal].
enum CanvasBezelRevealStyle { liquidOpacity, rotationalWheel }

/// Auto-hiding liquid reveal container for bezel-attached pockets and bars.
///
/// At rest (not hovered, focused, pinned, or forced expanded), the full bar
/// retracts smoothly into the thin 6 px bezel leaving only a subtle carved
/// silhouette bar with mini feature lines and a compact label. Hovering opens
/// temporarily; clicking/interacting latches it open until empty canvas is
/// clicked via [CanvasBezelLatchController.collapseAll].
class CanvasBezelLiquidReveal extends StatefulWidget {
  final CanvasBezelEdgeAnchor anchor;
  final Alignment cornerAlignment;
  final String silhouetteLabel;
  final int featureTickCount;
  final bool hasActiveIndicator;
  final bool forceExpanded;
  final CanvasBezelRevealStyle revealStyle;
  final Widget child;

  const CanvasBezelLiquidReveal({
    required this.anchor,
    required this.cornerAlignment,
    required this.silhouetteLabel,
    this.featureTickCount = 3,
    this.hasActiveIndicator = false,
    this.forceExpanded = false,
    this.revealStyle = CanvasBezelRevealStyle.liquidOpacity,
    required this.child,
    super.key,
  });

  @override
  State<CanvasBezelLiquidReveal> createState() =>
      CanvasBezelLiquidRevealState();
}

class CanvasBezelLiquidRevealState extends State<CanvasBezelLiquidReveal>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  CanvasBezelLatchController? _latchController;
  int _lastCollapseGeneration = 0;
  bool _hovered = false;
  bool _focused = false;
  bool _pinned = false;
  bool _disableAnimations = false;

  /// Current expansion progress in `[0.0, 1.0]`.
  double get progress => _controller.value;

  /// Whether the reveal was clicked/latched to stay open until empty canvas tap.
  bool get isPinned => _pinned;

  /// Whether the reveal is currently targeting the expanded state.
  bool get isTargetExpanded =>
      widget.forceExpanded || _hovered || _focused || _pinned;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
      reverseDuration: const Duration(milliseconds: 300),
      value: widget.forceExpanded ? 1.0 : 0.0,
    );
  }

  UiDialogDockEdge get _resolvedDockEdge => switch (widget.anchor) {
    CanvasBezelEdgeAnchor.top =>
      widget.cornerAlignment.x <= 0
          ? UiDialogDockEdge.topLeft
          : UiDialogDockEdge.topRight,
    CanvasBezelEdgeAnchor.left => UiDialogDockEdge.left,
    CanvasBezelEdgeAnchor.right => UiDialogDockEdge.right,
    CanvasBezelEdgeAnchor.bottom =>
      widget.cornerAlignment.x.abs() < 0.01
          ? UiDialogDockEdge.bottomCenter
          : widget.cornerAlignment.x <= 0
          ? UiDialogDockEdge.bottomLeft
          : UiDialogDockEdge.bottomRight,
  };

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _disableAnimations = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final nextLatch = CanvasBezelLatchScope.maybeOf(context, listen: false);
    if (!identical(nextLatch, _latchController)) {
      _latchController?.removeListener(_handleLatchChange);
      _latchController?._unregisterReveal(_resolvedDockEdge, this);
      _latchController = nextLatch;
      if (nextLatch != null) {
        _lastCollapseGeneration = nextLatch.collapseGeneration;
        nextLatch.addListener(_handleLatchChange);
      }
    }
    nextLatch?._registerReveal(_resolvedDockEdge, this);
    _syncTarget();
  }

  void _handleLatchChange() {
    final controller = _latchController;
    if (!mounted || controller == null) return;
    if (controller.collapseGeneration != _lastCollapseGeneration) {
      _lastCollapseGeneration = controller.collapseGeneration;
      if (_pinned) {
        _pinned = false;
        _syncTarget();
      }
    }
  }

  void _pinFromInteraction() {
    if (!mounted || _pinned) return;
    _pinned = true;
    _syncTarget();
  }

  @override
  void didUpdateWidget(covariant CanvasBezelLiquidReveal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.forceExpanded != widget.forceExpanded) {
      _syncTarget();
    }
  }

  void _syncTarget() {
    if (!mounted) return;
    final shouldExpand = isTargetExpanded;
    if (_disableAnimations) {
      _controller.value = shouldExpand ? 1.0 : 0.0;
      return;
    }
    if (shouldExpand) {
      _controller.forward();
    } else {
      _controller.reverse();
    }
  }

  @override
  void dispose() {
    _latchController?.removeListener(_handleLatchChange);
    _latchController?._unregisterReveal(_resolvedDockEdge, this);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = CanvasBezelPalette.of(context);
    final isHorizontal =
        widget.anchor == CanvasBezelEdgeAnchor.top ||
        widget.anchor == CanvasBezelEdgeAnchor.bottom;
    final isCentered = isHorizontal && widget.cornerAlignment.x.abs() < 0.01;
    final isLeft = widget.cornerAlignment.x <= 0;
    final isTop = widget.anchor == CanvasBezelEdgeAnchor.top;

    return MouseRegion(
      hitTestBehavior: HitTestBehavior.deferToChild,
      onEnter: (_) {
        if (!_hovered) {
          _hovered = true;
          _syncTarget();
        }
      },
      onExit: (_) {
        if (_hovered) {
          _hovered = false;
          _syncTarget();
        }
      },
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onFocusChange: (focused) {
          if (_focused != focused) {
            _focused = focused;
            _syncTarget();
          }
        },
        child: Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (_) => _pinFromInteraction(),
          child: AnimatedBuilder(
            animation: _controller,
            child: widget.child,
            builder: (context, child) {
              final raw = _controller.value;
              final isReversing = _controller.status == AnimationStatus.reverse;
              final expandT = isReversing
                  ? Curves.easeInOutCubic.transform(raw)
                  : Curves.easeOutCubic.transform(raw);
              final isRotational =
                  widget.revealStyle == CanvasBezelRevealStyle.rotationalWheel;
              final contentOpacity = ((expandT - 0.18) / 0.82).clamp(0.0, 1.0);
              final waveOpacity = isRotational
                  ? (expandT < 0.28 ? 1.0 : 0.0)
                  : (1.0 - (expandT - 0.55).clamp(0.0, 0.45) / 0.45).clamp(
                      0.0,
                      1.0,
                    );
              final labelOpacity = isRotational
                  ? (expandT < 0.22 ? 1.0 : 0.0)
                  : (1.0 - expandT * 2.2).clamp(0.0, 1.0);

              final cueWidget = GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _pinFromInteraction,
                child: ExcludeSemantics(
                  child: Opacity(
                    opacity: waveOpacity,
                    child: _BezelSilhouetteCue(
                      anchor: widget.anchor,
                      cornerAlignment: widget.cornerAlignment,
                      palette: palette,
                      label: widget.silhouetteLabel,
                      featureTickCount: widget.featureTickCount,
                      hasActiveIndicator: widget.hasActiveIndicator,
                      expandT: expandT,
                      labelOpacity: labelOpacity,
                    ),
                  ),
                ),
              );

              return Stack(
                clipBehavior: Clip.none,
                children: [
                  if (waveOpacity > 0.01)
                    isCentered
                        ? Positioned(
                            top: isTop ? 0.0 : null,
                            bottom: isTop ? null : 0.0,
                            left: 0.0,
                            right: 0.0,
                            child: Center(child: cueWidget),
                          )
                        : Positioned(
                            top: isHorizontal ? (isTop ? 0.0 : null) : 4.0,
                            bottom: isHorizontal ? (!isTop ? 0.0 : null) : null,
                            left: !isHorizontal
                                ? (widget.anchor == CanvasBezelEdgeAnchor.left
                                      ? 0.0
                                      : null)
                                : (isLeft ? 0.0 : null),
                            right: !isHorizontal
                                ? (widget.anchor == CanvasBezelEdgeAnchor.right
                                      ? 0.0
                                      : null)
                                : (!isLeft ? 0.0 : null),
                            child: cueWidget,
                          ),
                  if (isRotational)
                    _RotationalBezelDialReveal(
                      progress: expandT,
                      reversing: isReversing,
                      child: child,
                    )
                  else
                    Opacity(
                      opacity: contentOpacity,
                      alwaysIncludeSemantics: true,
                      child: child,
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _BezelSilhouetteCue extends StatelessWidget {
  final CanvasBezelEdgeAnchor anchor;
  final Alignment cornerAlignment;
  final CanvasBezelPalette palette;
  final String label;
  final int featureTickCount;
  final bool hasActiveIndicator;
  final double expandT;
  final double labelOpacity;

  const _BezelSilhouetteCue({
    required this.anchor,
    required this.cornerAlignment,
    required this.palette,
    required this.label,
    required this.featureTickCount,
    required this.hasActiveIndicator,
    required this.expandT,
    required this.labelOpacity,
  });

  @override
  Widget build(BuildContext context) {
    final isHorizontal =
        anchor == CanvasBezelEdgeAnchor.top ||
        anchor == CanvasBezelEdgeAnchor.bottom;
    final lineColor = palette.foreground.withValues(alpha: 0.42);
    final labelColor = palette.foreground.withValues(alpha: 0.85);
    final dotColor = hasActiveIndicator
        ? palette.focusRing
        : palette.foreground.withValues(alpha: 0.55);

    if (isHorizontal) {
      final isCentered = cornerAlignment.x.abs() < 0.01;
      final isLeft = cornerAlignment.x <= 0;
      final isTop = anchor == CanvasBezelEdgeAnchor.top;
      final targetHeight = isTop
          ? CanvasBezelMetrics.topLipHeight
          : CanvasBezelMetrics.bottomLipHeight;
      final morphedHeight = 15.0 + (targetHeight - 15.0) * expandT;
      final ticks = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 16,
            height: 2,
            decoration: BoxDecoration(
              color: lineColor,
              borderRadius: BorderRadius.circular(AppRadius.pill),
            ),
          ),
          for (var i = 0; i < featureTickCount.clamp(1, 5); i++) ...[
            const SizedBox(width: 2.5),
            Container(
              width: 2.5,
              height: 2.5,
              decoration: BoxDecoration(
                color: i == 0 && hasActiveIndicator
                    ? dotColor
                    : palette.foreground.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(AppRadius.pill),
              ),
            ),
          ],
        ],
      );
      final labelWidget = Text(
        label,
        maxLines: 1,
        softWrap: false,
        style: TextStyle(
          color: labelColor,
          fontSize: 8.5,
          height: 1.0,
          letterSpacing: 0.85,
          fontWeight: FontWeight.w700,
        ),
      );
      return CustomPaint(
        painter: _SilhouetteLipPainter(
          isHorizontal: true,
          isStartEdge: isTop,
          isLeftCorner: isLeft,
          isCentered: isCentered,
          fillColor: palette.bezelFill,
          seamColor: palette.innerBorder,
          expandT: expandT,
        ),
        child: Container(
          height: morphedHeight,
          padding: EdgeInsets.only(
            left: isCentered
                ? 24.0 + 16.0 * expandT
                : isLeft
                ? CanvasBezelMetrics.thickness + 4
                : 16.0 + 10.0 * expandT,
            right: isCentered
                ? 24.0 + 16.0 * expandT
                : isLeft
                ? 16.0 + 10.0 * expandT
                : CanvasBezelMetrics.thickness + 4,
            top: isTop ? 2.0 : 0.0,
            bottom: isTop ? 0.0 : 2.0,
          ),
          alignment: Alignment.center,
          child: Opacity(
            opacity: labelOpacity,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: isCentered
                  ? [
                      Container(
                        width: 14,
                        height: 2,
                        decoration: BoxDecoration(
                          color: lineColor,
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                        ),
                      ),
                      const SizedBox(width: 6),
                      labelWidget,
                      const SizedBox(width: 6),
                      for (
                        var i = 0;
                        i < featureTickCount.clamp(1, 5);
                        i++
                      ) ...[
                        Container(
                          width: 2.5,
                          height: 2.5,
                          decoration: BoxDecoration(
                            color: i == 0 && hasActiveIndicator
                                ? dotColor
                                : palette.foreground.withValues(alpha: 0.35),
                            borderRadius: BorderRadius.circular(AppRadius.pill),
                          ),
                        ),
                        if (i < featureTickCount.clamp(1, 5) - 1)
                          const SizedBox(width: 2.5),
                      ],
                    ]
                  : isLeft
                  ? [ticks, const SizedBox(width: 6), labelWidget]
                  : [labelWidget, const SizedBox(width: 6), ticks],
            ),
          ),
        ),
      );
    }

    final isLeftSide = anchor == CanvasBezelEdgeAnchor.left;
    final morphedWidth =
        16.0 + (CanvasBezelMetrics.sidePocketWidth - 16.0) * expandT;
    return CustomPaint(
      painter: _SilhouetteLipPainter(
        isHorizontal: false,
        isStartEdge: isLeftSide,
        isLeftCorner: isLeftSide,
        fillColor: palette.bezelFill,
        seamColor: palette.innerBorder,
        expandT: expandT,
      ),
      child: Container(
        width: morphedWidth,
        padding: EdgeInsets.only(
          left: isLeftSide ? CanvasBezelMetrics.thickness : 2.0,
          right: isLeftSide ? 2.0 : CanvasBezelMetrics.thickness,
          top: 8.0 + 8.0 * expandT,
          bottom: 8.0 + 8.0 * expandT,
        ),
        child: Opacity(
          opacity: labelOpacity,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 2,
                height: 10,
                decoration: BoxDecoration(
                  color: lineColor,
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
              ),
              const SizedBox(height: 3),
              for (var i = 0; i < featureTickCount.clamp(1, 5); i++) ...[
                Container(
                  width: 6,
                  height: 1.5,
                  margin: const EdgeInsets.symmetric(vertical: 1.0),
                  decoration: BoxDecoration(
                    color: i == featureTickCount - 1 && hasActiveIndicator
                        ? dotColor
                        : palette.foreground.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                ),
              ],
              const SizedBox(height: 4),
              RotatedBox(
                quarterTurns: isLeftSide ? 3 : 1,
                child: Text(
                  label,
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(
                    color: labelColor,
                    fontSize: 7.5,
                    height: 1.0,
                    letterSpacing: 1.0,
                    fontWeight: FontWeight.w700,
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

class _SilhouetteLipPainter extends CustomPainter {
  final bool isHorizontal;
  final bool isStartEdge;
  final bool isLeftCorner;
  final bool isCentered;
  final Color fillColor;
  final Color seamColor;
  final double expandT;

  const _SilhouetteLipPainter({
    required this.isHorizontal,
    required this.isStartEdge,
    required this.isLeftCorner,
    this.isCentered = false,
    required this.fillColor,
    required this.seamColor,
    this.expandT = 0.0,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final w = size.width;
    final h = size.height;
    const rim = CanvasBezelMetrics.thickness;
    final path = Path();
    final seam = Path();

    if (isHorizontal) {
      final span = (14.0 + 18.0 * expandT).clamp(8.0, w);
      if (isCentered) {
        final wingSpan = math.min(w * 0.28, span * 1.15);
        final rimY = isStartEdge ? rim : (h - rim).clamp(0.0, h);
        final tipY = isStartEdge ? h : 0.0;
        final leftShoulderX = wingSpan;
        final rightShoulderX = w - wingSpan;
        path
          ..moveTo(0, isStartEdge ? 0 : h)
          ..lineTo(0, rimY)
          ..cubicTo(
            wingSpan * 0.42,
            rimY,
            wingSpan * 0.62,
            tipY,
            leftShoulderX,
            tipY,
          )
          ..lineTo(rightShoulderX, tipY)
          ..cubicTo(
            w - wingSpan * 0.62,
            tipY,
            w - wingSpan * 0.42,
            rimY,
            w,
            rimY,
          )
          ..lineTo(w, isStartEdge ? 0 : h)
          ..close();
        seam
          ..moveTo(0, rimY)
          ..cubicTo(
            wingSpan * 0.42,
            rimY,
            wingSpan * 0.62,
            tipY,
            leftShoulderX,
            tipY,
          )
          ..lineTo(rightShoulderX, tipY)
          ..cubicTo(
            w - wingSpan * 0.62,
            tipY,
            w - wingSpan * 0.42,
            rimY,
            w,
            rimY,
          );
      } else if (isStartEdge && isLeftCorner) {
        final shoulderX = (w - span).clamp(rim, w);
        path
          ..moveTo(0, 0)
          ..lineTo(w, 0)
          ..lineTo(w, rim)
          ..cubicTo(
            w - span * 0.6,
            rim,
            shoulderX + span * 0.4,
            h,
            shoulderX,
            h,
          )
          ..lineTo(0, h)
          ..close();
        seam
          ..moveTo(rim, h)
          ..lineTo(shoulderX, h)
          ..cubicTo(shoulderX + span * 0.4, h, w - span * 0.6, rim, w, rim);
      } else if (isStartEdge && !isLeftCorner) {
        path
          ..moveTo(0, 0)
          ..lineTo(w, 0)
          ..lineTo(w, h)
          ..lineTo(span.clamp(0.0, w), h)
          ..cubicTo(span * 0.6, h, span * 0.4, rim, 0, rim)
          ..close();
        seam
          ..moveTo(0, rim)
          ..cubicTo(span * 0.4, rim, span * 0.6, h, span.clamp(0.0, w), h)
          ..lineTo(w - rim, h);
      } else if (!isStartEdge && isLeftCorner) {
        final shoulderX = (w - span).clamp(rim, w);
        final rimY = (h - rim).clamp(0.0, h);
        path
          ..moveTo(0, h)
          ..lineTo(0, 0)
          ..lineTo(shoulderX, 0)
          ..cubicTo(shoulderX + span * 0.4, 0, w - span * 0.6, rimY, w, rimY)
          ..lineTo(w, h)
          ..close();
        seam
          ..moveTo(rim, 0)
          ..lineTo(shoulderX, 0)
          ..cubicTo(shoulderX + span * 0.4, 0, w - span * 0.6, rimY, w, rimY);
      } else {
        final rimY = (h - rim).clamp(0.0, h);
        path
          ..moveTo(w, h)
          ..lineTo(0, h)
          ..lineTo(0, rimY)
          ..cubicTo(span * 0.6, rimY, span * 0.4, 0, span.clamp(0.0, w), 0)
          ..lineTo(w, 0)
          ..close();
        seam
          ..moveTo(0, rimY)
          ..cubicTo(span * 0.6, rimY, span * 0.4, 0, span.clamp(0.0, w), 0)
          ..lineTo(w - rim, 0);
      }
    } else {
      const f = 14.0;
      if (isStartEdge) {
        path
          ..moveTo(0, 0)
          ..lineTo(rim, 0)
          ..cubicTo(rim, f * 0.6, w, f * 0.4, w, f)
          ..lineTo(w, h - f)
          ..cubicTo(w, h - f * 0.4, rim, h - f * 0.6, rim, h)
          ..lineTo(0, h)
          ..close();
        seam
          ..moveTo(rim, 0)
          ..cubicTo(rim, f * 0.6, w, f * 0.4, w, f)
          ..lineTo(w, h - f)
          ..cubicTo(w, h - f * 0.4, rim, h - f * 0.6, rim, h);
      } else {
        final rimX = (w - rim).clamp(0.0, w);
        path
          ..moveTo(w, 0)
          ..lineTo(rimX, 0)
          ..cubicTo(rimX, f * 0.6, 0, f * 0.4, 0, f)
          ..lineTo(0, h - f)
          ..cubicTo(0, h - f * 0.4, rimX, h - f * 0.6, rimX, h)
          ..lineTo(w, h)
          ..close();
        seam
          ..moveTo(rimX, 0)
          ..cubicTo(rimX, f * 0.6, 0, f * 0.4, 0, f)
          ..lineTo(0, h - f)
          ..cubicTo(0, h - f * 0.4, rimX, h - f * 0.6, rimX, h);
      }
    }

    canvas.drawPath(
      path,
      Paint()
        ..color = fillColor
        ..style = PaintingStyle.fill,
    );
    canvas.drawPath(
      seam,
      Paint()
        ..color = seamColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = AppBorder.thin,
    );
  }

  @override
  bool shouldRepaint(covariant _SilhouetteLipPainter oldDelegate) =>
      oldDelegate.isHorizontal != isHorizontal ||
      oldDelegate.isStartEdge != isStartEdge ||
      oldDelegate.isLeftCorner != isLeftCorner ||
      oldDelegate.isCentered != isCentered ||
      oldDelegate.fillColor != fillColor ||
      oldDelegate.seamColor != seamColor ||
      oldDelegate.expandT != expandT;
}

/// Sculpted S-curve bezel pocket that stays fused around both an expanded side
/// inspector panel and its persistent outer bezel action rail.
class CanvasBezelMergedSidePanel extends StatelessWidget {
  final SidebarPanelSide side;
  final List<Widget> railChildren;
  final Widget panel;
  final double flare;
  final double framePadding;

  const CanvasBezelMergedSidePanel({
    required this.side,
    required this.railChildren,
    required this.panel,
    this.flare = CanvasBezelMetrics.sideFlare,
    this.framePadding = 4.0,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final palette = CanvasBezelPalette.of(context);
    final isLeft = side == SidebarPanelSide.left;
    final innerRadius = BorderRadius.circular(AppRadius.panel - 2);
    final railColumn = SizedBox(
      width: CanvasBezelMetrics.sidePocketWidth,
      child: UiOverlayHeaderScope(
        foreground: palette.foreground,
        foregroundMuted: palette.foregroundMuted,
        accentForeground: palette.activeForeground,
        surfaceTint: palette.bezelFill,
        borderColor: palette.innerBorder,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: isLeft
                ? CrossAxisAlignment.start
                : CrossAxisAlignment.end,
            children: railChildren,
          ),
        ),
      ),
    );
    final cradledPanel = Padding(
      padding: EdgeInsets.only(
        left: isLeft ? 0.0 : framePadding,
        right: isLeft ? framePadding : 0.0,
        top: framePadding,
        bottom: framePadding,
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: innerRadius,
          border: Border.all(color: palette.innerBorder, width: AppBorder.thin),
        ),
        child: ClipRRect(borderRadius: innerRadius, child: panel),
      ),
    );

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          top: -flare,
          bottom: -flare,
          left: 0,
          right: 0,
          child: IgnorePointer(
            child: CustomPaint(
              painter: _MergedSidePanelBezelPainter(
                isLeft: isLeft,
                fillColor: palette.bezelFill,
                seamColor: palette.innerBorder,
                bezelThickness: CanvasBezelMetrics.thickness,
                flare: flare,
                cornerRadius: AppRadius.panel,
              ),
            ),
          ),
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: isLeft
              ? [railColumn, cradledPanel]
              : [cradledPanel, railColumn],
        ),
      ],
    );
  }
}

class _MergedSidePanelBezelPainter extends CustomPainter {
  final bool isLeft;
  final Color fillColor;
  final Color seamColor;
  final double bezelThickness;
  final double flare;
  final double cornerRadius;

  const _MergedSidePanelBezelPainter({
    required this.isLeft,
    required this.fillColor,
    required this.seamColor,
    required this.bezelThickness,
    required this.flare,
    required this.cornerRadius,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final w = size.width;
    final h = size.height;
    final f = flare.clamp(8.0, h * 0.35);
    final rim = bezelThickness.clamp(1.0, w * 0.4);
    final maxR = math.min(cornerRadius, math.min(w * 0.35, (h - f * 2) * 0.45));
    final bodyR = math.max(6.0, maxR);
    final shoulderAnchor = math.max(rim + 20.0, w - bodyR);

    final fillPath = Path();
    final seamPath = Path();
    if (isLeft) {
      final topCurveStartX = math.min(w - bodyR, rim + 24.0);
      fillPath
        ..moveTo(0, 0)
        ..lineTo(rim, 0)
        ..cubicTo(rim, f * 0.56, topCurveStartX * 0.5, f, topCurveStartX, f)
        ..lineTo(w - bodyR, f)
        ..quadraticBezierTo(w, f, w, f + bodyR)
        ..lineTo(w, h - f - bodyR)
        ..quadraticBezierTo(w, h - f, w - bodyR, h - f)
        ..lineTo(topCurveStartX, h - f)
        ..cubicTo(topCurveStartX * 0.5, h - f, rim, h - f * 0.56, rim, h)
        ..lineTo(0, h)
        ..close();

      seamPath
        ..moveTo(rim, 0)
        ..cubicTo(rim, f * 0.56, topCurveStartX * 0.5, f, topCurveStartX, f)
        ..lineTo(w - bodyR, f)
        ..quadraticBezierTo(w, f, w, f + bodyR)
        ..lineTo(w, h - f - bodyR)
        ..quadraticBezierTo(w, h - f, w - bodyR, h - f)
        ..lineTo(topCurveStartX, h - f)
        ..cubicTo(topCurveStartX * 0.5, h - f, rim, h - f * 0.56, rim, h);
    } else {
      final rightRim = w - rim;
      final topCurveStartX = math.max(bodyR, rightRim - 24.0);
      final shoulderX = math.min(shoulderAnchor, topCurveStartX);
      fillPath
        ..moveTo(w, 0)
        ..lineTo(rightRim, 0)
        ..cubicTo(
          rightRim,
          f * 0.56,
          rightRim - (rightRim - shoulderX) * 0.55,
          f,
          shoulderX,
          f,
        )
        ..lineTo(bodyR, f)
        ..quadraticBezierTo(0, f, 0, f + bodyR)
        ..lineTo(0, h - f - bodyR)
        ..quadraticBezierTo(0, h - f, bodyR, h - f)
        ..lineTo(shoulderX, h - f)
        ..cubicTo(
          rightRim - (rightRim - shoulderX) * 0.55,
          h - f,
          rightRim,
          h - f * 0.56,
          rightRim,
          h,
        )
        ..lineTo(w, h)
        ..close();

      seamPath
        ..moveTo(rightRim, 0)
        ..cubicTo(
          rightRim,
          f * 0.56,
          rightRim - (rightRim - shoulderX) * 0.55,
          f,
          shoulderX,
          f,
        )
        ..lineTo(bodyR, f)
        ..quadraticBezierTo(0, f, 0, f + bodyR)
        ..lineTo(0, h - f - bodyR)
        ..quadraticBezierTo(0, h - f, bodyR, h - f)
        ..lineTo(shoulderX, h - f)
        ..cubicTo(
          rightRim - (rightRim - shoulderX) * 0.55,
          h - f,
          rightRim,
          h - f * 0.56,
          rightRim,
          h,
        );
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
  bool shouldRepaint(covariant _MergedSidePanelBezelPainter oldDelegate) =>
      oldDelegate.isLeft != isLeft ||
      oldDelegate.fillColor != fillColor ||
      oldDelegate.seamColor != seamColor ||
      oldDelegate.bezelThickness != bezelThickness ||
      oldDelegate.flare != flare ||
      oldDelegate.cornerRadius != cornerRadius;
}

/// Sculpted concave bezel wing pair for seating the floating bottom toolbar
/// smoothly onto the 6 px bottom bezel rim.
class CanvasBezelDockCradleWing extends StatelessWidget {
  final bool isLeft;

  const CanvasBezelDockCradleWing({required this.isLeft, super.key});

  @override
  Widget build(BuildContext context) {
    final palette = CanvasBezelPalette.of(context);
    return IgnorePointer(
      child: CustomPaint(
        size: const Size(16, 12),
        painter: _CanvasBezelWingPainter(
          isLeft: isLeft,
          fillColor: palette.bezelFill,
        ),
      ),
    );
  }
}

class _CanvasBezelWingPainter extends CustomPainter {
  final bool isLeft;
  final Color fillColor;

  const _CanvasBezelWingPainter({
    required this.isLeft,
    required this.fillColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path();
    if (isLeft) {
      path
        ..moveTo(0, size.height)
        ..lineTo(size.width, size.height)
        ..lineTo(size.width, 0)
        ..cubicTo(
          size.width * 0.55,
          size.height,
          size.width * 0.25,
          size.height,
          0,
          size.height,
        )
        ..close();
    } else {
      path
        ..moveTo(0, size.height)
        ..lineTo(size.width, size.height)
        ..cubicTo(
          size.width * 0.75,
          size.height,
          size.width * 0.45,
          size.height,
          0,
          0,
        )
        ..close();
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = fillColor
        ..style = PaintingStyle.fill,
    );
  }

  @override
  bool shouldRepaint(covariant _CanvasBezelWingPainter oldDelegate) =>
      oldDelegate.isLeft != isLeft || oldDelegate.fillColor != fillColor;
}

/// Liquid concave S-curve vertical bezel pocket anchored flush on the left or
/// right canvas edge.
///
/// Renders relaxed tangential S-curve shoulders above and below [children]
/// extending along the 6 px perimeter rim without shifting child layout bounds.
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
          Padding(
            padding: const EdgeInsets.only(bottom: 2.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: isLeft
                  ? CrossAxisAlignment.start
                  : CrossAxisAlignment.end,
              children: children,
            ),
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
    final f = flare.clamp(8.0, h * 0.45);
    final bodyR = 8.0;

    final fillPath = Path();
    final seamPath = Path();

    if (isLeft) {
      fillPath
        ..moveTo(0, 0)
        ..lineTo(bezelThickness, 0)
        ..cubicTo(bezelThickness, f * 0.65, w, f * 0.35, w, f + bodyR)
        ..lineTo(w, h - f - bodyR)
        ..cubicTo(
          w,
          h - f * 0.35,
          bezelThickness,
          h - f * 0.65,
          bezelThickness,
          h,
        )
        ..lineTo(0, h)
        ..close();
      seamPath
        ..moveTo(bezelThickness, 0)
        ..cubicTo(bezelThickness, f * 0.65, w, f * 0.35, w, f + bodyR)
        ..lineTo(w, h - f - bodyR)
        ..cubicTo(
          w,
          h - f * 0.35,
          bezelThickness,
          h - f * 0.65,
          bezelThickness,
          h,
        );
    } else {
      final rimX = (w - bezelThickness).clamp(0.0, w);
      fillPath
        ..moveTo(w, 0)
        ..lineTo(rimX, 0)
        ..cubicTo(rimX, f * 0.65, 0, f * 0.35, 0, f + bodyR)
        ..lineTo(0, h - f - bodyR)
        ..cubicTo(0, h - f * 0.35, rimX, h - f * 0.65, rimX, h)
        ..lineTo(w, h)
        ..close();
      seamPath
        ..moveTo(rimX, 0)
        ..cubicTo(rimX, f * 0.65, 0, f * 0.35, 0, f + bodyR)
        ..lineTo(0, h - f - bodyR)
        ..cubicTo(0, h - f * 0.35, rimX, h - f * 0.65, rimX, h);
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

/// Tactile action button inside a vertical bezel side pocket with smooth
/// pill morphing, springy hover/press scale, and 44 px minimum hit width.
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
    final scale = !enabled
        ? 1.0
        : _pressed
        ? 0.92
        : _hovered
        ? 1.08
        : 1.0;

    final pillDiameter = (widget.visualHeight - 6).clamp(
      24.0,
      CanvasBezelMetrics.sidePocketWidth - 8,
    );
    final innerPill = AnimatedScale(
      scale: scale,
      duration: duration,
      curve: AppMotion.snappyCurve,
      child: AnimatedContainer(
        duration: duration,
        curve: AppMotion.smoothCurve,
        width: pillDiameter,
        height: pillDiameter,
        margin: EdgeInsets.only(left: isLeft ? 5 : 3, right: isLeft ? 3 : 5),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(AppRadius.pill),
          border: _focused
              ? Border.all(color: palette.focusRing, width: AppBorder.focus)
              : null,
        ),
        alignment: Alignment.center,
        child: IconTheme(
          data: IconThemeData(color: fg, size: CanvasBezelMetrics.iconSize),
          child: widget.icon,
        ),
      ),
    );

    return Tooltip(
      message: widget.tooltip,
      excludeFromSemantics: true,
      positionDelegate: (ctx) {
        final dy = (ctx.target.dy - ctx.tooltipSize.height / 2)
            .clamp(
              8.0,
              math.max(
                8.0,
                ctx.overlaySize.height - ctx.tooltipSize.height - 8.0,
              ),
            )
            .toDouble();
        final rawDx = isLeft
            ? ctx.target.dx + ctx.targetSize.width / 2 + 10.0
            : ctx.target.dx -
                  ctx.targetSize.width / 2 -
                  10.0 -
                  ctx.tooltipSize.width;
        final dx = rawDx
            .clamp(
              8.0,
              math.max(
                8.0,
                ctx.overlaySize.width - ctx.tooltipSize.width - 8.0,
              ),
            )
            .toDouble();
        return Offset(dx, dy);
      },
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

/// Compact bezel-integrated icon button with pill hover motion.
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
    final scale = !enabled
        ? 1.0
        : _pressed
        ? 0.92
        : _hovered
        ? 1.08
        : 1.0;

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
                child: AnimatedScale(
                  scale: scale,
                  duration: duration,
                  curve: AppMotion.snappyCurve,
                  child: AnimatedContainer(
                    duration: duration,
                    decoration: BoxDecoration(
                      color: bg,
                      borderRadius: BorderRadius.circular(AppRadius.pill),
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
                      size: CanvasBezelMetrics.iconSize - 1,
                      color: fg,
                    ),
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

/// Bezel-attached dialog host that cradles modals and popovers flush against a
/// perimeter bezel edge, open pocket rail, or trigger button instead of
/// floating centered over a dimmed canvas.
class CanvasBezelDockedDialogFrame extends StatelessWidget {
  final UiDialogDockEdge edge;
  final Rect? anchorRect;
  final Widget child;

  const CanvasBezelDockedDialogFrame({
    required this.edge,
    required this.anchorRect,
    required this.child,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final palette = CanvasBezelPalette.of(context);
    final tokens = context.appTokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    const rim = CanvasBezelMetrics.thickness;
    const sleeve = 4.0;

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxW = constraints.maxWidth;
        final maxH = constraints.maxHeight;
        final rect = anchorRect;

        final Alignment alignment;
        double topPad = 0;
        double bottomPad = 0;
        double leftPad = 0;
        double rightPad = 0;
        final EdgeInsets sleevePadding;
        final BorderRadius outerRadius;
        final BorderRadius innerRadius;
        final Border outerBorder;

        switch (edge) {
          case UiDialogDockEdge.topRight:
            alignment = Alignment.topRight;
            topPad = rect != null && rect.bottom <= maxH * 0.42
                ? math.max(rim, rect.bottom)
                : rim;
            rightPad = rim;
            if (rect != null && rect.right < maxW * 0.92 && maxW >= 720) {
              rightPad = math.max(
                rim,
                math.min(maxW - 360.0, maxW - rect.right),
              );
            }
            sleevePadding = const EdgeInsets.only(
              left: sleeve,
              right: sleeve,
              bottom: sleeve,
              top: 2.0,
            );
            outerRadius = const BorderRadius.vertical(
              bottom: Radius.circular(AppRadius.panel + 3),
            );
            innerRadius = const BorderRadius.vertical(
              bottom: Radius.circular(AppRadius.panel),
            );
            outerBorder = Border(
              left: BorderSide(
                color: palette.innerBorder,
                width: AppBorder.thin,
              ),
              right: BorderSide(
                color: palette.innerBorder,
                width: AppBorder.thin,
              ),
              bottom: BorderSide(
                color: palette.innerBorder,
                width: AppBorder.thin,
              ),
            );
          case UiDialogDockEdge.topLeft:
            alignment = Alignment.topLeft;
            topPad = rect != null && rect.bottom <= maxH * 0.42
                ? math.max(rim, rect.bottom)
                : rim;
            leftPad = rim;
            sleevePadding = const EdgeInsets.only(
              left: sleeve,
              right: sleeve,
              bottom: sleeve,
              top: 2.0,
            );
            outerRadius = const BorderRadius.vertical(
              bottom: Radius.circular(AppRadius.panel + 3),
            );
            innerRadius = const BorderRadius.vertical(
              bottom: Radius.circular(AppRadius.panel),
            );
            outerBorder = Border(
              left: BorderSide(
                color: palette.innerBorder,
                width: AppBorder.thin,
              ),
              right: BorderSide(
                color: palette.innerBorder,
                width: AppBorder.thin,
              ),
              bottom: BorderSide(
                color: palette.innerBorder,
                width: AppBorder.thin,
              ),
            );
          case UiDialogDockEdge.right:
            alignment = Alignment.topRight;
            final desiredRight =
                rect != null && (maxW - rect.left) <= maxW * 0.42
                ? math.max(rim, maxW - rect.left)
                : rim;
            rightPad = desiredRight;
            final rawTop =
                rect?.top ?? (CanvasBezelMetrics.topLipHeight + 12.0);
            topPad = rawTop.clamp(rim, math.max(rim, maxH - 220.0));
            sleevePadding = const EdgeInsets.only(
              left: sleeve,
              top: sleeve,
              bottom: sleeve,
              right: 2.0,
            );
            outerRadius = const BorderRadius.horizontal(
              left: Radius.circular(AppRadius.panel + 3),
            );
            innerRadius = const BorderRadius.horizontal(
              left: Radius.circular(AppRadius.panel),
            );
            outerBorder = Border(
              left: BorderSide(
                color: palette.innerBorder,
                width: AppBorder.thin,
              ),
              top: BorderSide(
                color: palette.innerBorder,
                width: AppBorder.thin,
              ),
              bottom: BorderSide(
                color: palette.innerBorder,
                width: AppBorder.thin,
              ),
            );
          case UiDialogDockEdge.left:
            alignment = Alignment.topLeft;
            final desiredLeft = rect != null && rect.right <= maxW * 0.45
                ? math.max(rim, rect.right)
                : rim;
            leftPad = desiredLeft;
            final rawTop =
                rect?.top ?? (CanvasBezelMetrics.topLipHeight + 12.0);
            topPad = rawTop.clamp(rim, math.max(rim, maxH - 220.0));
            sleevePadding = const EdgeInsets.only(
              right: sleeve,
              top: sleeve,
              bottom: sleeve,
              left: 2.0,
            );
            outerRadius = const BorderRadius.horizontal(
              right: Radius.circular(AppRadius.panel + 3),
            );
            innerRadius = const BorderRadius.horizontal(
              right: Radius.circular(AppRadius.panel),
            );
            outerBorder = Border(
              right: BorderSide(
                color: palette.innerBorder,
                width: AppBorder.thin,
              ),
              top: BorderSide(
                color: palette.innerBorder,
                width: AppBorder.thin,
              ),
              bottom: BorderSide(
                color: palette.innerBorder,
                width: AppBorder.thin,
              ),
            );
          case UiDialogDockEdge.bottomLeft:
            alignment = Alignment.bottomLeft;
            leftPad = rim;
            bottomPad = rect != null && (maxH - rect.top) <= maxH * 0.4
                ? math.max(rim, maxH - rect.top)
                : CanvasBezelMetrics.bottomLipHeight;
            sleevePadding = const EdgeInsets.only(
              top: sleeve,
              right: sleeve,
              left: sleeve,
              bottom: 2.0,
            );
            outerRadius = const BorderRadius.vertical(
              top: Radius.circular(AppRadius.panel + 3),
            );
            innerRadius = const BorderRadius.vertical(
              top: Radius.circular(AppRadius.panel),
            );
            outerBorder = Border(
              left: BorderSide(
                color: palette.innerBorder,
                width: AppBorder.thin,
              ),
              right: BorderSide(
                color: palette.innerBorder,
                width: AppBorder.thin,
              ),
              top: BorderSide(
                color: palette.innerBorder,
                width: AppBorder.thin,
              ),
            );
          case UiDialogDockEdge.bottomRight:
            alignment = Alignment.bottomRight;
            rightPad = rim;
            bottomPad = rect != null && (maxH - rect.top) <= maxH * 0.4
                ? math.max(rim, maxH - rect.top)
                : CanvasBezelMetrics.bottomLipHeight;
            sleevePadding = const EdgeInsets.only(
              top: sleeve,
              left: sleeve,
              right: sleeve,
              bottom: 2.0,
            );
            outerRadius = const BorderRadius.vertical(
              top: Radius.circular(AppRadius.panel + 3),
            );
            innerRadius = const BorderRadius.vertical(
              top: Radius.circular(AppRadius.panel),
            );
            outerBorder = Border(
              left: BorderSide(
                color: palette.innerBorder,
                width: AppBorder.thin,
              ),
              right: BorderSide(
                color: palette.innerBorder,
                width: AppBorder.thin,
              ),
              top: BorderSide(
                color: palette.innerBorder,
                width: AppBorder.thin,
              ),
            );
          case UiDialogDockEdge.bottomCenter:
            alignment = Alignment.bottomCenter;
            bottomPad = rect != null && (maxH - rect.top) <= maxH * 0.35
                ? math.max(rim, maxH - rect.top)
                : (rim + AppControlSize.minimumHitTarget);
            leftPad = rim;
            rightPad = rim;
            sleevePadding = const EdgeInsets.only(
              top: sleeve,
              left: sleeve,
              right: sleeve,
              bottom: 2.0,
            );
            outerRadius = const BorderRadius.vertical(
              top: Radius.circular(AppRadius.panel + 3),
            );
            innerRadius = const BorderRadius.vertical(
              top: Radius.circular(AppRadius.panel),
            );
            outerBorder = Border(
              left: BorderSide(
                color: palette.innerBorder,
                width: AppBorder.thin,
              ),
              right: BorderSide(
                color: palette.innerBorder,
                width: AppBorder.thin,
              ),
              top: BorderSide(
                color: palette.innerBorder,
                width: AppBorder.thin,
              ),
            );
        }

        final availW = math.max(120.0, maxW - leftPad - rightPad - sleeve * 2);
        final availH = math.max(120.0, maxH - topPad - bottomPad - sleeve * 2);

        return Align(
          alignment: alignment,
          child: Padding(
            padding: EdgeInsets.only(
              top: topPad,
              bottom: bottomPad,
              left: leftPad,
              right: rightPad,
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: availW, maxHeight: availH),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: palette.bezelFill,
                  borderRadius: outerRadius,
                  border: outerBorder,
                  boxShadow: AppShadows.popover(tokens, dark: isDark),
                ),
                child: Padding(
                  padding: sleevePadding,
                  child: UiDialogSurfaceContainer(
                    borderRadius: innerRadius,
                    child: child,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _RotationalBezelDialReveal extends SingleChildRenderObjectWidget {
  final double progress;
  final bool reversing;

  const _RotationalBezelDialReveal({
    required this.progress,
    required this.reversing,
    super.child,
  });

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderRotationalBezelDialReveal(
        progress: progress,
        reversing: reversing,
      );

  @override
  void updateRenderObject(
    BuildContext context,
    covariant _RenderRotationalBezelDialReveal renderObject,
  ) {
    renderObject
      ..progress = progress
      ..reversing = reversing;
  }
}

class _RenderRotationalBezelDialReveal extends RenderProxyBox {
  double _progress;
  bool _reversing;

  _RenderRotationalBezelDialReveal({
    required double progress,
    required bool reversing,
  }) : this._raw(progress, reversing);

  _RenderRotationalBezelDialReveal._raw(this._progress, this._reversing);

  double get progress => _progress;
  set progress(double value) {
    if (_progress == value) return;
    _progress = value;
    markNeedsPaint();
  }

  bool get reversing => _reversing;
  set reversing(bool value) {
    if (_reversing == value) return;
    _reversing = value;
    markNeedsPaint();
  }

  @override
  bool get alwaysNeedsCompositing => _progress < 0.999;

  @override
  void paint(PaintingContext context, Offset offset) {
    if (_progress >= 0.999) {
      super.paint(context, offset);
      return;
    }
    final bezelTop = offset.dy + size.height - CanvasBezelMetrics.thickness;
    final clipRect = Rect.fromLTRB(
      offset.dx - 36.0,
      offset.dy - 36.0,
      offset.dx + size.width + 36.0,
      bezelTop,
    );
    context.pushClipRect(needsCompositing, offset, clipRect, (clipCtx, _) {
      if (_progress <= 0.001) return;
      final angle = _reversing
          ? math.pi * (1.0 - _progress)
          : -math.pi * (1.0 - _progress);
      final pivotX = offset.dx + size.width / 2;
      final pivotY = bezelTop;
      final matrix = Matrix4.identity()
        ..translateByDouble(pivotX, pivotY, 0, 1)
        ..rotateZ(angle)
        ..translateByDouble(-pivotX, -pivotY, 0, 1);
      clipCtx.pushTransform(needsCompositing, Offset.zero, matrix, (txCtx, _) {
        super.paint(txCtx, offset);
      });
    });
  }
}
