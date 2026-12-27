import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';

enum QuickShapeKind {
  line('Line'),
  ellipse('Ellipse'),
  rectangle('Rectangle'),
  triangle('Triangle');

  final String label;
  const QuickShapeKind(this.label);
}

class QuickShapeResult {
  final QuickShapeKind kind;
  final List<DrawingStrokePoint> points;

  const QuickShapeResult({required this.kind, required this.points});

  String get label => kind.label;
}

/// Procreate-style Draw-and-Hold QuickShape recognizer that converts a rough
/// freehand stroke into crisp geometric [DrawingStrokePoint] samples while
/// preserving average pressure and brush feel across all 6 brush engines.
abstract final class QuickShapeRecognizer {
  /// Attempts to recognize a geometric shape from [rawPoints]. Returns `null`
  /// if the stroke is too short or does not cleanly match a primitive.
  static QuickShapeResult? recognize(List<DrawingStrokePoint> rawPoints) {
    if (rawPoints.length < 6) return null;

    double pathLength = 0.0;
    double pressureSum = 0.0;
    double minX = double.infinity;
    double minY = double.infinity;
    double maxX = -double.infinity;
    double maxY = -double.infinity;

    for (var i = 0; i < rawPoints.length; i++) {
      final p = rawPoints[i];
      pressureSum += p.pressure;
      if (p.x < minX) minX = p.x;
      if (p.y < minY) minY = p.y;
      if (p.x > maxX) maxX = p.x;
      if (p.y > maxY) maxY = p.y;
      if (i > 0) {
        pathLength += (p.offset - rawPoints[i - 1].offset).distance;
      }
    }

    if (pathLength < 32.0) return null;

    final avgPressure = (pressureSum / rawPoints.length).clamp(0.15, 1.0);
    final first = rawPoints.first.offset;
    final last = rawPoints.last.offset;
    final chord = (last - first).distance;
    final bounds = Rect.fromLTRB(minX, minY, maxX, maxY);
    final diag = math.max(1.0, bounds.size.longestSide);

    // 1. Straight line check: path length closely tracks start->end chord and
    // max perpendicular deviation is small.
    if (chord >= 28.0 && pathLength / chord <= 1.14) {
      var maxDev = 0.0;
      for (final pt in rawPoints) {
        final dev = _distanceToSegment(pt.offset, first, last);
        if (dev > maxDev) maxDev = dev;
      }
      if (maxDev <= math.max(10.0, chord * 0.08)) {
        return QuickShapeResult(
          kind: QuickShapeKind.line,
          points: _samplePolyline(
            [first, last],
            pressure: avgPressure,
            step: 6.0,
          ),
        );
      }
    }

    // 2. Closed shape checks: start and end meet within 28% of bounding size.
    final closureDist = chord;
    if (closureDist > math.max(36.0, diag * 0.34)) return null;
    if (bounds.width < 16.0 || bounds.height < 16.0) return null;

    final center = bounds.center;
    final rx = bounds.width / 2.0;
    final ry = bounds.height / 2.0;

    // 2a. Ellipse / Circle fitness score (normalized radial error from ellipse).
    double ellipseErrSum = 0.0;
    for (final pt in rawPoints) {
      final nx = (pt.x - center.dx) / rx;
      final ny = (pt.y - center.dy) / ry;
      final r = math.sqrt(nx * nx + ny * ny);
      ellipseErrSum += (r - 1.0).abs();
    }
    final meanEllipseErr = ellipseErrSum / rawPoints.length;

    // 2b. Rectangle fitness score (normalized distance to bounding box edges).
    double rectErrSum = 0.0;
    for (final pt in rawPoints) {
      final dLeft = (pt.x - bounds.left).abs();
      final dRight = (bounds.right - pt.x).abs();
      final dTop = (pt.y - bounds.top).abs();
      final dBottom = (bounds.bottom - pt.y).abs();
      final minEdge = math.min(
        math.min(dLeft, dRight),
        math.min(dTop, dBottom),
      );
      rectErrSum += minEdge / math.max(1.0, math.min(rx, ry));
    }
    final meanRectErr = rectErrSum / rawPoints.length;

    // 2c. Simplified polygon check for Triangle (3 sharp vertices).
    final simplified = _rdpSimplify(
      rawPoints.map((p) => p.offset).toList(growable: false),
      math.max(8.0, diag * 0.09),
    );
    final uniqueCorners = <Offset>[];
    for (final v in simplified) {
      if (uniqueCorners.isEmpty ||
          (v - uniqueCorners.last).distance > diag * 0.12) {
        uniqueCorners.add(v);
      }
    }
    if (uniqueCorners.length >= 2 &&
        (uniqueCorners.first - uniqueCorners.last).distance < diag * 0.25) {
      uniqueCorners.removeLast();
    }

    if (uniqueCorners.length == 3 &&
        meanRectErr > 0.16 &&
        meanEllipseErr > 0.14) {
      final closed = [...uniqueCorners, uniqueCorners.first];
      return QuickShapeResult(
        kind: QuickShapeKind.triangle,
        points: _samplePolyline(closed, pressure: avgPressure, step: 6.0),
      );
    }

    if (meanRectErr < meanEllipseErr && meanRectErr < 0.22) {
      final corners = [
        bounds.topLeft,
        bounds.topRight,
        bounds.bottomRight,
        bounds.bottomLeft,
        bounds.topLeft,
      ];
      return QuickShapeResult(
        kind: QuickShapeKind.rectangle,
        points: _samplePolyline(corners, pressure: avgPressure, step: 6.0),
      );
    }

    if (meanEllipseErr < 0.25) {
      // Snap near-circles (aspect ratio within 15%) to a clean circle.
      final aspect = rx / ry;
      final finalRx = (aspect > 0.85 && aspect < 1.15) ? (rx + ry) / 2 : rx;
      final finalRy = (aspect > 0.85 && aspect < 1.15) ? (rx + ry) / 2 : ry;
      return QuickShapeResult(
        kind: QuickShapeKind.ellipse,
        points: _sampleEllipse(
          center: center,
          rx: finalRx,
          ry: finalRy,
          pressure: avgPressure,
        ),
      );
    }

    return null;
  }

  static double _distanceToSegment(Offset p, Offset a, Offset b) {
    final ab = b - a;
    final lenSq = ab.dx * ab.dx + ab.dy * ab.dy;
    if (lenSq <= 1e-6) return (p - a).distance;
    final t = (((p.dx - a.dx) * ab.dx + (p.dy - a.dy) * ab.dy) / lenSq).clamp(
      0.0,
      1.0,
    );
    final proj = Offset(a.dx + ab.dx * t, a.dy + ab.dy * t);
    return (p - proj).distance;
  }

  static List<DrawingStrokePoint> _samplePolyline(
    List<Offset> vertices, {
    required double pressure,
    required double step,
  }) {
    final out = <DrawingStrokePoint>[];
    for (var i = 0; i + 1 < vertices.length; i++) {
      final a = vertices[i];
      final b = vertices[i + 1];
      final dist = (b - a).distance;
      final count = math.max(2, (dist / step).ceil());
      for (var j = (i == 0 ? 0 : 1); j <= count; j++) {
        final t = j / count;
        out.add(
          DrawingStrokePoint(
            x: a.dx + (b.dx - a.dx) * t,
            y: a.dy + (b.dy - a.dy) * t,
            pressure: pressure,
          ),
        );
      }
    }
    return out;
  }

  static List<DrawingStrokePoint> _sampleEllipse({
    required Offset center,
    required double rx,
    required double ry,
    required double pressure,
  }) {
    final circumference =
        math.pi * (3 * (rx + ry) - math.sqrt((3 * rx + ry) * (rx + 3 * ry)));
    final steps = (circumference / 6.0).ceil().clamp(32, 160);
    return List<DrawingStrokePoint>.generate(steps + 1, (i) {
      final angle = (i / steps) * math.pi * 2;
      return DrawingStrokePoint(
        x: center.dx + math.cos(angle) * rx,
        y: center.dy + math.sin(angle) * ry,
        pressure: pressure,
      );
    }, growable: false);
  }

  static List<Offset> _rdpSimplify(List<Offset> pts, double epsilon) {
    if (pts.length <= 2) return pts;
    var maxDist = 0.0;
    var index = 0;
    for (var i = 1; i < pts.length - 1; i++) {
      final d = _distanceToSegment(pts[i], pts.first, pts.last);
      if (d > maxDist) {
        maxDist = d;
        index = i;
      }
    }
    if (maxDist > epsilon) {
      final left = _rdpSimplify(pts.sublist(0, index + 1), epsilon);
      final right = _rdpSimplify(pts.sublist(index), epsilon);
      return [...left.sublist(0, left.length - 1), ...right];
    }
    return [pts.first, pts.last];
  }
}
