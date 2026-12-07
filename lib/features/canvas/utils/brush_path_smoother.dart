import 'dart:math' as math;
import 'dart:ui';

class BrushPathSmoother {
  /// Removes micro-jitter points (such as 1px integer mouse staircases) using
  /// Ramer-Douglas-Peucker simplification while preserving endpoints and
  /// intentional corners.
  static List<Offset> simplifyPoints(
    List<Offset> points, {
    double tolerance = 0.85,
  }) {
    if (points.length <= 2 || !tolerance.isFinite || tolerance <= 0) {
      return points;
    }
    final keep = List<bool>.filled(points.length, false);
    keep[0] = true;
    keep[points.length - 1] = true;
    final stack = <(int, int)>[(0, points.length - 1)];
    final toleranceSq = tolerance * tolerance;

    while (stack.isNotEmpty) {
      final (start, end) = stack.removeLast();
      if (end - start <= 1) continue;
      final a = points[start];
      final b = points[end];
      var maxDistSq = -1.0;
      var maxIndex = -1;
      for (var i = start + 1; i < end; i++) {
        final distSq = _pointToSegmentDistanceSq(points[i], a, b);
        if (distSq > maxDistSq) {
          maxDistSq = distSq;
          maxIndex = i;
        }
      }
      if (maxIndex != -1 && maxDistSq > toleranceSq) {
        keep[maxIndex] = true;
        stack.add((start, maxIndex));
        stack.add((maxIndex, end));
      }
    }

    final result = <Offset>[];
    for (var i = 0; i < points.length; i++) {
      if (keep[i]) result.add(points[i]);
    }
    return result;
  }

  static double _pointToSegmentDistanceSq(Offset p, Offset a, Offset b) {
    final dx = b.dx - a.dx;
    final dy = b.dy - a.dy;
    final lenSq = dx * dx + dy * dy;
    if (lenSq <= 1e-12) {
      final px = p.dx - a.dx;
      final py = p.dy - a.dy;
      return px * px + py * py;
    }
    final t = (((p.dx - a.dx) * dx + (p.dy - a.dy) * dy) / lenSq).clamp(
      0.0,
      1.0,
    );
    final projX = a.dx + t * dx;
    final projY = a.dy + t * dy;
    final ex = p.dx - projX;
    final ey = p.dy - projY;
    return ex * ex + ey * ey;
  }

  /// Computes a smooth-curve simplification tolerance scaled to stroke width.
  static double defaultToleranceForStroke(double strokeWidth) {
    final safeWidth = strokeWidth.isFinite && strokeWidth > 0
        ? strokeWidth
        : 3.0;
    return math.min(1.5, math.max(0.8, safeWidth * 0.25));
  }

  /// Builds a smooth Path from points using quadratic Bézier curves with midpoint interpolation.
  static Path buildSmoothPath(
    List<Offset> points, {
    double simplificationTolerance = 0.0,
  }) {
    final path = Path();
    if (points.isEmpty) return path;
    final source = simplificationTolerance > 0 && points.length > 3
        ? simplifyPoints(points, tolerance: simplificationTolerance)
        : points;
    if (source.length == 1) {
      path.moveTo(source.first.dx, source.first.dy);
      path.lineTo(source.first.dx + 0.1, source.first.dy + 0.1);
      return path;
    }

    if (source.length == 2) {
      path.moveTo(source[0].dx, source[0].dy);
      path.lineTo(source[1].dx, source[1].dy);
      return path;
    }

    path.moveTo(source[0].dx, source[0].dy);

    for (int i = 1; i < source.length - 1; i++) {
      final p0 = source[i];
      final p1 = source[i + 1];
      final midX = (p0.dx + p1.dx) / 2.0;
      final midY = (p0.dy + p1.dy) / 2.0;
      path.quadraticBezierTo(p0.dx, p0.dy, midX, midY);
    }

    // Connect to final point
    final last = source.last;
    path.lineTo(last.dx, last.dy);

    return path;
  }

  /// Builds standard linear polyline path (without curve interpolation).
  static Path buildLinearPath(List<Offset> points) {
    final path = Path();
    if (points.isEmpty) return path;
    path.moveTo(points.first.dx, points.first.dy);
    for (int i = 1; i < points.length; i++) {
      path.lineTo(points[i].dx, points[i].dy);
    }
    return path;
  }
}
