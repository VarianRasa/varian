import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Paints a broad arrowhead with a curved outline and a clear rear notch.
class ArrowheadPainter {
  const ArrowheadPainter._();

  /// Keeps the round shaft cap inside the filled marker near its tip.
  static double shaftInsetForStrokeWidth(double strokeWidth) {
    final safeStrokeWidth = strokeWidth.isFinite && strokeWidth > 0
        ? strokeWidth
        : 1.0;
    return math.max(1.0, safeStrokeWidth * 2.0);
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
    final length = math.max(12.0, safeStrokeWidth * 4.5);
    final halfWidth = math.max(safeStrokeWidth * 2.0, length * 0.38);
    final shaftHalfWidth = math.max(0.5, safeStrokeWidth / 2);
    final neckDistance = length * 0.56;
    final shoulderRadius = math.min(halfWidth * 0.16, length * 0.12);
    final tipRadius = math.min(shaftHalfWidth * 0.45, halfWidth * 0.06);
    final arcInset = tipRadius * (1 - math.sqrt(0.5));
    final arcHalfHeight = tipRadius * math.sqrt(0.5);

    // The open notch keeps the shaft visible through the rear of the head,
    // while curved shoulders preserve the familiar arrow silhouette.
    final path = Path()
      ..moveTo(-arcInset, arcHalfHeight)
      ..arcToPoint(
        Offset(-arcInset, -arcHalfHeight),
        radius: Radius.circular(tipRadius),
        clockwise: false,
      )
      ..cubicTo(
        -length * 0.24,
        -halfWidth * 0.18,
        -length,
        -halfWidth - shoulderRadius * 0.55,
        -length,
        -halfWidth,
      )
      ..cubicTo(
        -length,
        -halfWidth + shoulderRadius * 0.55,
        -length * 0.78,
        -shaftHalfWidth,
        -neckDistance,
        -shaftHalfWidth,
      )
      ..lineTo(-neckDistance, shaftHalfWidth)
      ..cubicTo(
        -length * 0.78,
        shaftHalfWidth,
        -length,
        halfWidth - shoulderRadius * 0.55,
        -length,
        halfWidth,
      )
      ..cubicTo(
        -length,
        halfWidth + shoulderRadius * 0.55,
        -length * 0.24,
        halfWidth * 0.18,
        -arcInset,
        arcHalfHeight,
      )
      ..close();

    canvas.save();
    canvas.translate(tip.dx, tip.dy);
    canvas.rotate(safeAngle);
    canvas.drawPath(
      path,
      Paint()
        ..isAntiAlias = true
        ..color = color
        ..style = PaintingStyle.fill,
    );
    canvas.restore();
  }
}
