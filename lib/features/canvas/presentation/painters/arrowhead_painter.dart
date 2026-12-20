import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Paints a sleek, luminous optical-wedge arrowhead inspired by refined
/// fiber-optic canvas connectors, with a subtle atmospheric tip flare,
/// curved concave flanks, and a bright leading tip.
class ArrowheadPainter {
  const ArrowheadPainter._();

  /// Keeps the round shaft cap inside the filled marker near its tip.
  static double shaftInsetForStrokeWidth(double strokeWidth) {
    final safeStrokeWidth = strokeWidth.isFinite && strokeWidth > 0
        ? strokeWidth
        : 1.0;
    return math.max(1.0, safeStrokeWidth * 1.9);
  }

  /// Trims only endpoints with directional markers, preserving other ends.
  static Path trimShaft(
    Path path, {
    double startInset = 0,
    double endInset = 0,
  }) {
    if (startInset <= 0 && endInset <= 0) return path;

    final metrics = path.computeMetrics().toList();
    if (metrics.isEmpty) return path;

    final trimmedPath = Path();
    for (var i = 0; i < metrics.length; i++) {
      final metric = metrics[i];
      final start = i == 0 ? startInset.clamp(0.0, metric.length) : 0.0;
      final end = i == metrics.length - 1
          ? metric.length - endInset.clamp(0.0, metric.length)
          : metric.length;
      if (end <= start) continue;
      trimmedPath.addPath(metric.extractPath(start, end), Offset.zero);
    }
    return trimmedPath;
  }

  /// Paints a soft luminous port socket bead at a connector's origin edge.
  static void paintSourcePort(
    Canvas canvas, {
    required Offset point,
    required Color color,
    required double strokeWidth,
  }) {
    final safeWidth = strokeWidth.isFinite && strokeWidth > 0
        ? strokeWidth
        : 1.5;
    final haloRadius = math.max(5.5, safeWidth * 3.1);
    final coreRadius = math.max(2.2, safeWidth * 1.15);
    canvas.drawCircle(
      point,
      haloRadius,
      Paint()
        ..color = color.withValues(alpha: 0.24)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, haloRadius * 0.65),
    );
    canvas.drawCircle(
      point,
      coreRadius + 0.7,
      Paint()..color = color.withValues(alpha: 0.48),
    );
    canvas.drawCircle(
      point,
      coreRadius,
      Paint()..color = color.withValues(alpha: 0.94),
    );
    canvas.drawCircle(
      point,
      coreRadius * 0.46,
      Paint()..color = Colors.white.withValues(alpha: 0.85),
    );
  }

  static void paint(
    Canvas canvas, {
    required Offset tip,
    required double angle,
    required Color color,
    required double strokeWidth,
  }) {
    final safeStrokeWidth = strokeWidth.isFinite && strokeWidth > 0
        ? strokeWidth
        : 1.0;
    final safeAngle = angle.isFinite ? angle : 0.0;
    final length = math.max(12.5, safeStrokeWidth * 5.2);
    final halfWidth = math.max(safeStrokeWidth * 1.9, length * 0.36);
    final shaftHalfWidth = math.max(0.55, safeStrokeWidth * 0.45);
    final neckDistance = length * 0.62;
    final tipRadius = math.min(shaftHalfWidth * 0.4, halfWidth * 0.08);
    final arcInset = tipRadius * (1 - math.sqrt(0.5));
    final arcHalfHeight = tipRadius * math.sqrt(0.5);

    // Sleek optical-cone flare silhouette with smooth swept shoulders.
    final path = Path()
      ..moveTo(-arcInset, arcHalfHeight)
      ..arcToPoint(
        Offset(-arcInset, -arcHalfHeight),
        radius: Radius.circular(tipRadius),
        clockwise: false,
      )
      ..cubicTo(
        -length * 0.22,
        -halfWidth * 0.14,
        -length * 0.78,
        -halfWidth * 0.94,
        -length,
        -halfWidth,
      )
      ..quadraticBezierTo(
        -length * 0.82,
        -shaftHalfWidth * 1.15,
        -neckDistance,
        -shaftHalfWidth,
      )
      ..lineTo(-neckDistance, shaftHalfWidth)
      ..quadraticBezierTo(
        -length * 0.82,
        shaftHalfWidth * 1.15,
        -length,
        halfWidth,
      )
      ..cubicTo(
        -length * 0.78,
        halfWidth * 0.94,
        -length * 0.22,
        halfWidth * 0.14,
        -arcInset,
        arcHalfHeight,
      )
      ..close();

    // Soft prism glow behind the arrowhead tip for the light-pipe effect.
    final flareColor = Color.lerp(color, Colors.white, 0.25)!;
    final bodyShader = LinearGradient(
      begin: Alignment.centerLeft,
      end: Alignment.centerRight,
      colors: [
        color.withValues(alpha: 0.72),
        color.withValues(alpha: 0.96),
        flareColor,
      ],
      stops: const [0.0, 0.68, 1.0],
    ).createShader(Rect.fromLTWH(-length, -halfWidth, length, halfWidth * 2));

    canvas.save();
    canvas.translate(tip.dx, tip.dy);
    canvas.rotate(safeAngle);

    // Atmospheric light cone entering the target card edge.
    canvas.drawCircle(
      Offset(-length * 0.18, 0),
      halfWidth * 1.18,
      Paint()
        ..color = color.withValues(alpha: 0.22)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, halfWidth * 0.72),
    );
    canvas.drawPath(
      path,
      Paint()
        ..isAntiAlias = true
        ..shader = bodyShader
        ..style = PaintingStyle.fill,
    );
    // Subtle luminous core glint at the front tip.
    canvas.drawCircle(
      Offset(-length * 0.22, 0),
      math.max(0.9, safeStrokeWidth * 0.45),
      Paint()..color = Colors.white.withValues(alpha: 0.68),
    );
    canvas.restore();
  }
}
