import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Active interactive presenter tool during [DeckPresentOverlay].
enum DeckPresenterTool {
  navigate('Pointer', 'Navigate slides on click (V)'),
  laser('Laser', 'Point with fading laser beam (L)'),
  pen('Pen', 'Draw temporary ink notes (P)'),
  highlighter('Highlight', 'Highlight slide regions (H)'),
  spotlight('Spotlight', 'Focus audience attention (S)');

  final String label;
  final String tooltip;

  const DeckPresenterTool(this.label, this.tooltip);
}

/// Curated high-visibility colors for presenter laser and ink annotations.
abstract final class DeckPresenterColors {
  static const Color crimson = Color(0xFFEF4444);
  static const Color sky = Color(0xFF38BDF8);
  static const Color amber = Color(0xFFF59E0B);
  static const Color emerald = Color(0xFF10B981);
  static const Color snow = Color(0xFFF8FAFC);

  static const List<({String name, Color color})> laserOptions = [
    (name: 'Red laser', color: crimson),
    (name: 'Sky laser', color: sky),
    (name: 'Amber laser', color: amber),
  ];

  static const List<({String name, Color color})> inkOptions = [
    (name: 'Red ink', color: crimson),
    (name: 'Sky ink', color: sky),
    (name: 'Emerald ink', color: emerald),
    (name: 'Amber ink', color: amber),
    (name: 'White ink', color: snow),
  ];
}

/// Normalized (`0..1`) sample along the laser pointer's comet trail.
@immutable
class DeckLaserSample {
  final Offset normalizedPosition;
  final DateTime timestamp;

  const DeckLaserSample({
    required this.normalizedPosition,
    required this.timestamp,
  });
}

/// Ephemeral freehand presenter stroke stored in normalized (`0..1`) slide coordinates.
@immutable
class DeckPresenterStroke {
  final List<Offset> normalizedPoints;
  final Color color;
  final double strokeWidth;
  final bool isHighlighter;

  const DeckPresenterStroke({
    required this.normalizedPoints,
    required this.color,
    required this.strokeWidth,
    required this.isHighlighter,
  });

  DeckPresenterStroke copyWithPoint(Offset nextPoint) => DeckPresenterStroke(
    normalizedPoints: [...normalizedPoints, nextPoint],
    color: color,
    strokeWidth: strokeWidth,
    isHighlighter: isHighlighter,
  );
}

/// Renders ephemeral presenter pen and highlighter strokes over a slide stage.
class DeckInkPainter extends CustomPainter {
  final List<DeckPresenterStroke> strokes;
  final DeckPresenterStroke? activeStroke;

  const DeckInkPainter({required this.strokes, this.activeStroke});

  @override
  void paint(Canvas canvas, Size size) {
    for (final stroke in strokes) {
      _paintStroke(canvas, size, stroke);
    }
    if (activeStroke != null) {
      _paintStroke(canvas, size, activeStroke!);
    }
  }

  void _paintStroke(Canvas canvas, Size size, DeckPresenterStroke stroke) {
    if (stroke.normalizedPoints.isEmpty) return;
    final scaledWidth =
        stroke.strokeWidth *
        (math.min(size.width, size.height) / 540.0).clamp(0.75, 2.2);
    final paint = Paint()
      ..color = stroke.isHighlighter
          ? stroke.color.withValues(alpha: 0.36)
          : stroke.color
      ..strokeWidth = stroke.isHighlighter ? scaledWidth * 3.4 : scaledWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    if (stroke.normalizedPoints.length == 1) {
      final pt = Offset(
        stroke.normalizedPoints.first.dx * size.width,
        stroke.normalizedPoints.first.dy * size.height,
      );
      canvas.drawCircle(
        pt,
        paint.strokeWidth / 2,
        Paint()
          ..color = paint.color
          ..style = PaintingStyle.fill,
      );
      return;
    }

    final path = Path();
    final first = Offset(
      stroke.normalizedPoints.first.dx * size.width,
      stroke.normalizedPoints.first.dy * size.height,
    );
    path.moveTo(first.dx, first.dy);
    for (var i = 1; i < stroke.normalizedPoints.length; i++) {
      final prev = Offset(
        stroke.normalizedPoints[i - 1].dx * size.width,
        stroke.normalizedPoints[i - 1].dy * size.height,
      );
      final curr = Offset(
        stroke.normalizedPoints[i].dx * size.width,
        stroke.normalizedPoints[i].dy * size.height,
      );
      final mid = Offset((prev.dx + curr.dx) / 2, (prev.dy + curr.dy) / 2);
      path.quadraticBezierTo(prev.dx, prev.dy, mid.dx, mid.dy);
    }
    final last = Offset(
      stroke.normalizedPoints.last.dx * size.width,
      stroke.normalizedPoints.last.dy * size.height,
    );
    path.lineTo(last.dx, last.dy);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant DeckInkPainter oldDelegate) =>
      oldDelegate.strokes != strokes ||
      oldDelegate.activeStroke != activeStroke;
}

/// Renders a crisp laser dot with a tapering, fading comet trail.
class DeckLaserPainter extends CustomPainter {
  final List<DeckLaserSample> samples;
  final Offset? currentNormalizedPosition;
  final Color color;
  final DateTime now;
  final Duration trailLifetime;

  const DeckLaserPainter({
    required this.samples,
    required this.currentNormalizedPosition,
    required this.color,
    required this.now,
    this.trailLifetime = const Duration(milliseconds: 650),
  });

  @override
  void paint(Canvas canvas, Size size) {
    final totalMs = trailLifetime.inMilliseconds.toDouble();
    if (samples.length >= 2) {
      for (var i = 1; i < samples.length; i++) {
        final prev = samples[i - 1];
        final curr = samples[i];
        final ageMs = now.difference(curr.timestamp).inMilliseconds.toDouble();
        final life = (1.0 - (ageMs / totalMs)).clamp(0.0, 1.0);
        if (life <= 0) continue;

        final p1 = Offset(
          prev.normalizedPosition.dx * size.width,
          prev.normalizedPosition.dy * size.height,
        );
        final p2 = Offset(
          curr.normalizedPosition.dx * size.width,
          curr.normalizedPosition.dy * size.height,
        );

        final glowPaint = Paint()
          ..color = color.withValues(alpha: 0.34 * life)
          ..strokeWidth = 9.0 * life + 2.0
          ..strokeCap = StrokeCap.round
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.0);
        canvas.drawLine(p1, p2, glowPaint);

        final corePaint = Paint()
          ..color = color.withValues(alpha: 0.88 * life)
          ..strokeWidth = 3.6 * life + 1.0
          ..strokeCap = StrokeCap.round;
        canvas.drawLine(p1, p2, corePaint);
      }
    }

    if (currentNormalizedPosition != null) {
      final center = Offset(
        currentNormalizedPosition!.dx * size.width,
        currentNormalizedPosition!.dy * size.height,
      );
      canvas.drawCircle(
        center,
        15,
        Paint()
          ..color = color.withValues(alpha: 0.28)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
      );
      canvas.drawCircle(center, 6.5, Paint()..color = color);
      canvas.drawCircle(center, 2.6, Paint()..color = Colors.white);
    }
  }

  @override
  bool shouldRepaint(covariant DeckLaserPainter oldDelegate) =>
      oldDelegate.samples != samples ||
      oldDelegate.currentNormalizedPosition != currentNormalizedPosition ||
      oldDelegate.color != color ||
      oldDelegate.now != now;
}

/// Dims the slide outside a movable circular spotlight beam.
class DeckSpotlightPainter extends CustomPainter {
  final Offset normalizedCenter;
  final double radiusFactor;
  final Color accentColor;

  const DeckSpotlightPainter({
    required this.normalizedCenter,
    required this.accentColor,
    this.radiusFactor = 0.17,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final center = Offset(
      normalizedCenter.dx * size.width,
      normalizedCenter.dy * size.height,
    );
    final radius = math.max(
      52.0,
      math.min(size.width, size.height) * radiusFactor,
    );

    canvas.saveLayer(rect, Paint());
    canvas.drawRect(
      rect,
      Paint()..color = Colors.black.withValues(alpha: 0.64),
    );
    canvas.drawCircle(
      center,
      radius * 1.18,
      Paint()
        ..blendMode = BlendMode.dstOut
        ..shader = RadialGradient(
          colors: [
            Colors.black,
            Colors.black.withValues(alpha: 0.92),
            Colors.transparent,
          ],
          stops: const [0.0, 0.72, 1.0],
        ).createShader(Rect.fromCircle(center: center, radius: radius * 1.18)),
    );
    canvas.restore();

    canvas.drawCircle(
      center,
      radius * 0.92,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = accentColor.withValues(alpha: 0.55),
    );
  }

  @override
  bool shouldRepaint(covariant DeckSpotlightPainter oldDelegate) =>
      oldDelegate.normalizedCenter != normalizedCenter ||
      oldDelegate.radiusFactor != radiusFactor ||
      oldDelegate.accentColor != accentColor;
}
