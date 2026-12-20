import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Paints a hand-drawn graphite/pencil arrow head and subtle organic wobbly
/// pencil shafts with dual-pass lead tooth texture (zero digital glow).
class ArrowheadPainter {
  const ArrowheadPainter._();

  /// Pencil arrows join cleanly at the vertex tip with minimal inset.
  static double shaftInsetForStrokeWidth(double strokeWidth) => 0.0;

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

  /// Adds a deterministic subtle hand-drawn wobble along [path] so straight
  /// or curved connectors read like real graphite pencil strokes.
  static Path pencilizePath(
    Path path, {
    int seed = 0,
    double amplitude = 0.75,
  }) {
    final result = Path();
    final metrics = path.computeMetrics().toList();
    if (metrics.isEmpty) return path;
    final phase = (seed & 0xFF) * 0.37;

    for (final metric in metrics) {
      final length = metric.length;
      if (length < 2.0) {
        result.addPath(metric.extractPath(0, length), Offset.zero);
        continue;
      }
      final step = math.max(8.0, math.min(20.0, length / 12.0));
      final count = math.max(2, (length / step).ceil());
      Offset? prev;
      for (var i = 0; i <= count; i++) {
        final t = i / count;
        final d = t * length;
        final tangent = metric.getTangentForOffset(d);
        if (tangent == null) continue;
        final normal = Offset(-tangent.vector.dy, tangent.vector.dx);
        // Pin endpoints so connectors always anchor flush onto card borders.
        final envelope = math.sin(t * math.pi);
        final wobble =
            envelope *
            amplitude *
            (0.65 * math.sin(t * length * 0.085 + phase) +
                0.35 * math.cos(t * length * 0.19 - phase));
        final point = tangent.position + normal * wobble;
        if (prev == null) {
          result.moveTo(point.dx, point.dy);
        } else {
          final mid = Offset(
            (prev.dx + point.dx) / 2,
            (prev.dy + point.dy) / 2,
          );
          result.quadraticBezierTo(prev.dx, prev.dy, mid.dx, mid.dy);
        }
        prev = point;
      }
      if (prev != null) {
        result.lineTo(prev.dx, prev.dy);
      }
    }
    return result;
  }

  /// Paints a dual-pass graphite pencil stroke along [path].
  static void paintPencilStroke(
    Canvas canvas,
    Path path, {
    required Color color,
    required double strokeWidth,
    int seed = 0,
  }) {
    final safeWidth = strokeWidth.isFinite && strokeWidth > 0
        ? strokeWidth
        : 1.5;
    final sketched = pencilizePath(
      path,
      seed: seed,
      amplitude: math.min(1.05, math.max(0.45, safeWidth * 0.38)),
    );
    final secondary = pencilizePath(
      path,
      seed: seed + 17,
      amplitude: math.min(1.3, math.max(0.55, safeWidth * 0.45)),
    ).shift(const Offset(0.55, 0.45));

    // Faint graphite tooth pass underneath.
    canvas.drawPath(
      secondary,
      Paint()
        ..isAntiAlias = true
        ..color = color.withValues(alpha: color.a * 0.28)
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(0.75, safeWidth * 0.62)
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    // Primary crisp hand-drawn pencil stroke.
    canvas.drawPath(
      sketched,
      Paint()
        ..isAntiAlias = true
        ..color = color.withValues(alpha: color.a * 0.9)
        ..style = PaintingStyle.stroke
        ..strokeWidth = safeWidth
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  /// Paints an open hand-sketched pencil chevron arrowhead with two slightly
  /// bowed strokes and a faint secondary graphite pass.
  static void paint(
    Canvas canvas, {
    required Offset tip,
    required double angle,
    required Color color,
    required double strokeWidth,
  }) {
    final safeStrokeWidth = strokeWidth.isFinite && strokeWidth > 0
        ? strokeWidth
        : 1.5;
    final safeAngle = angle.isFinite ? angle : 0.0;
    final length = math.max(10.5, safeStrokeWidth * 4.8);
    final spread = math.max(5.5, length * 0.48);

    // Two hand-drawn open strokes converging at the arrow tip.
    final upper = Path()
      ..moveTo(-length, -spread)
      ..quadraticBezierTo(-length * 0.46, -spread * 0.34, 0, 0);
    final lower = Path()
      ..moveTo(-length * 0.96, spread * 1.04)
      ..quadraticBezierTo(-length * 0.44, spread * 0.38, 0.2, 0.1);

    final primaryPaint = Paint()
      ..isAntiAlias = true
      ..color = color.withValues(alpha: color.a * 0.92)
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.2, safeStrokeWidth * 0.95)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final toothPaint = Paint()
      ..isAntiAlias = true
      ..color = color.withValues(alpha: color.a * 0.3)
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.75, safeStrokeWidth * 0.6)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    canvas.save();
    canvas.translate(tip.dx, tip.dy);
    canvas.rotate(safeAngle);

    canvas.drawPath(upper.shift(const Offset(0.5, 0.4)), toothPaint);
    canvas.drawPath(lower.shift(const Offset(-0.4, 0.5)), toothPaint);
    canvas.drawPath(upper, primaryPaint);
    canvas.drawPath(lower, primaryPaint);

    canvas.restore();
  }
}
