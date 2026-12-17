import 'dart:math' as math;
import 'dart:ui';
import '../../../domain/models/drawing_payload.dart';
import '../../../domain/models/node.dart';
import '../../../domain/models/node_payload.dart';

class BrushEraserEngine {
  static double _effectiveStrokeHalfWidth(DrawingPayload payload) {
    final base = payload.strokeWidth.isFinite && payload.strokeWidth > 0
        ? payload.strokeWidth
        : 2.0;
    return switch (payload.brushType) {
      BrushType.highlighter ||
      BrushType.dryRoller ||
      BrushType.fxGlow => base * 1.25,
      BrushType.watercolor ||
      BrushType.airbrushLinear ||
      BrushType.bristlesLargeSmooth ||
      BrushType.bristlesGlaze ||
      BrushType.wetBristles ||
      BrushType.wetPaintPlus => base * 0.95,
      BrushType.fudeBrush ||
      BrushType.inkSumiE ||
      BrushType.bristlesFlatRough ||
      BrushType.bristlesFlat ||
      BrushType.rgbaImpasto ||
      BrushType.stampClouds => base * 0.85,
      BrushType.oilPastel ||
      BrushType.screentone ||
      BrushType.charcoalSoft ||
      BrushType.chalkGrainy ||
      BrushType.pencil4B ||
      BrushType.pencilTilted => base * 0.72,
      BrushType.maruPen ||
      BrushType.inkPrecision ||
      BrushType.basicDetails ||
      BrushType.pencilHard => base * 0.4,
      _ => base * 0.55,
    };
  }

  /// Check if an eraser point with given radius intersects a drawing node's stroke.
  static bool intersectsDrawingNode(
    CanvasNode node,
    Offset eraserWorldPos,
    double eraserRadius,
  ) {
    return intersectsSegment(
      node,
      eraserWorldPos,
      eraserWorldPos,
      eraserRadius,
    );
  }

  /// Check if an eraser drag segment [fromWorld] -> [toWorld] intersects a
  /// drawing node's stroke. Prevents fast drags from skipping over thin strokes.
  static bool intersectsSegment(
    CanvasNode node,
    Offset fromWorld,
    Offset toWorld,
    double eraserRadius,
  ) {
    if (node.type != NodeType.drawing || !node.visible || node.locked) {
      return false;
    }
    if (node.payload is! DrawingPayload) return false;
    final payload = node.payload as DrawingPayload;
    if (payload.points.isEmpty) return false;

    final effectiveRadius = eraserRadius + _effectiveStrokeHalfWidth(payload);
    final segmentBounds = Rect.fromPoints(
      fromWorld,
      toWorld,
    ).inflate(effectiveRadius);
    if (!segmentBounds.overlaps(node.bounds.inflate(effectiveRadius))) {
      return false;
    }

    final localFrom = Offset(fromWorld.dx - node.x, fromWorld.dy - node.y);
    final localTo = Offset(toWorld.dx - node.x, toWorld.dy - node.y);

    if (payload.points.length == 1) {
      return _pointToSegmentDistance(
            payload.points.first,
            localFrom,
            localTo,
          ) <=
          effectiveRadius;
    }

    for (int i = 0; i < payload.points.length - 1; i++) {
      final p1 = payload.points[i];
      final p2 = payload.points[i + 1];
      if (_segmentToSegmentDistance(localFrom, localTo, p1, p2) <=
          effectiveRadius) {
        return true;
      }
    }

    return false;
  }

  /// Shortest distance from [localPos] to any segment/point of [points].
  static double _distanceToStroke(Offset localPos, List<Offset> points) {
    if (points.isEmpty) return double.infinity;
    if (points.length == 1) {
      return (points.first - localPos).distance;
    }
    var minDist = double.infinity;
    for (int i = 0; i < points.length - 1; i++) {
      final d = _pointToSegmentDistance(localPos, points[i], points[i + 1]);
      if (d < minDist) minDist = d;
    }
    return minDist;
  }

  /// Calculates the shortest distance from point p to line segment v-w.
  static double _pointToSegmentDistance(Offset p, Offset v, Offset w) {
    final l2 = (v.dx - w.dx) * (v.dx - w.dx) + (v.dy - w.dy) * (v.dy - w.dy);
    if (l2 == 0.0) return (p - v).distance;
    final t = math.max(
      0.0,
      math.min(
        1.0,
        ((p.dx - v.dx) * (w.dx - v.dx) + (p.dy - v.dy) * (w.dy - v.dy)) / l2,
      ),
    );
    final projection = Offset(
      v.dx + t * (w.dx - v.dx),
      v.dy + t * (w.dy - v.dy),
    );
    return (p - projection).distance;
  }

  static double _cross(Offset a, Offset b, Offset c) {
    return (b.dx - a.dx) * (c.dy - a.dy) - (b.dy - a.dy) * (c.dx - a.dx);
  }

  static bool _onSegment(Offset a, Offset b, Offset p) {
    return p.dx >= math.min(a.dx, b.dx) - 1e-9 &&
        p.dx <= math.max(a.dx, b.dx) + 1e-9 &&
        p.dy >= math.min(a.dy, b.dy) - 1e-9 &&
        p.dy <= math.max(a.dy, b.dy) + 1e-9;
  }

  static bool _segmentsIntersect(Offset a, Offset b, Offset c, Offset d) {
    final d1 = _cross(c, d, a);
    final d2 = _cross(c, d, b);
    final d3 = _cross(a, b, c);
    final d4 = _cross(a, b, d);

    if (((d1 > 0 && d2 < 0) || (d1 < 0 && d2 > 0)) &&
        ((d3 > 0 && d4 < 0) || (d3 < 0 && d4 > 0))) {
      return true;
    }
    if (d1.abs() < 1e-9 && _onSegment(c, d, a)) return true;
    if (d2.abs() < 1e-9 && _onSegment(c, d, b)) return true;
    if (d3.abs() < 1e-9 && _onSegment(a, b, c)) return true;
    if (d4.abs() < 1e-9 && _onSegment(a, b, d)) return true;
    return false;
  }

  /// Shortest distance between line segment a-b and line segment c-d.
  static double _segmentToSegmentDistance(
    Offset a,
    Offset b,
    Offset c,
    Offset d,
  ) {
    if (_segmentsIntersect(a, b, c, d)) return 0.0;
    final d1 = _pointToSegmentDistance(a, c, d);
    final d2 = _pointToSegmentDistance(b, c, d);
    final d3 = _pointToSegmentDistance(c, a, b);
    final d4 = _pointToSegmentDistance(d, a, b);
    return math.min(math.min(d1, d2), math.min(d3, d4));
  }

  /// Returns true when every sampled point along the drawing stroke is covered
  /// by at least one eraser cutout, meaning the stroke is completely invisible.
  static bool isFullyErased(CanvasNode node) {
    if (node.type != NodeType.drawing || node.payload is! DrawingPayload) {
      return false;
    }
    final payload = node.payload as DrawingPayload;
    if (payload.points.isEmpty) return true;
    if (payload.cutouts.isEmpty) return false;

    bool isPointCovered(Offset p) {
      for (final cut in payload.cutouts) {
        if ((p - cut.position).distance <= cut.radius + 0.5) {
          return true;
        }
      }
      return false;
    }

    final halfWidth = _effectiveStrokeHalfWidth(payload);
    if (payload.points.length == 1) {
      final center = payload.points.first;
      if (!isPointCovered(center)) return false;
      if (halfWidth > 2.0) {
        final offset = halfWidth * 0.65;
        if (!isPointCovered(center + Offset(offset, 0)) ||
            !isPointCovered(center + Offset(-offset, 0)) ||
            !isPointCovered(center + Offset(0, offset)) ||
            !isPointCovered(center + Offset(0, -offset))) {
          return false;
        }
      }
      return true;
    }

    final sampleStep = math.max(2.0, halfWidth);
    for (int i = 0; i < payload.points.length - 1; i++) {
      final p1 = payload.points[i];
      final p2 = payload.points[i + 1];
      final segLen = (p2 - p1).distance;
      final steps = math.max(1, (segLen / sampleStep).ceil());
      for (int s = 0; s <= steps; s++) {
        final t = s / steps;
        final sample = Offset.lerp(p1, p2, t)!;
        if (!isPointCovered(sample)) {
          return false;
        }
      }
    }
    return true;
  }

  /// Erase segments of a drawing node that fall within a single eraser circle.
  /// Adds exact pixel cutouts so any brush size is carved with sub-pixel precision.
  /// Returns `null` when the stroke becomes completely erased.
  static CanvasNode? applyCutout(
    CanvasNode node,
    Offset eraserWorldPos,
    double eraserRadius,
  ) {
    return applyCutoutSegment(
      node,
      eraserWorldPos,
      eraserWorldPos,
      eraserRadius,
    );
  }

  /// Smoothly interpolates cutout circles along [fromWorld] -> [toWorld] so fast
  /// eraser drags carve continuous, gap-free paths.
  /// Returns `null` when the stroke becomes completely erased (so callers can
  /// remove the ghost node), or the original [node] instance if unchanged.
  static CanvasNode? applyCutoutSegment(
    CanvasNode node,
    Offset fromWorld,
    Offset toWorld,
    double eraserRadius,
  ) {
    if (node.type != NodeType.drawing || node.payload is! DrawingPayload) {
      return node;
    }
    final payload = node.payload as DrawingPayload;
    if (payload.points.isEmpty) return node;

    final safeRadius = eraserRadius.isFinite && eraserRadius > 0
        ? eraserRadius
        : 2.0;
    final effectiveRadius = safeRadius + _effectiveStrokeHalfWidth(payload);

    final localFrom = Offset(fromWorld.dx - node.x, fromWorld.dy - node.y);
    final localTo = Offset(toWorld.dx - node.x, toWorld.dy - node.y);
    final dragDistance = (localTo - localFrom).distance;
    final stepSize = math.max(1.25, safeRadius * 0.35);
    final steps = dragDistance < 1e-6 ? 0 : (dragDistance / stepSize).ceil();

    final dedupeDist = math.max(0.5, safeRadius * 0.25);
    final newCutouts = List<EraserCutout>.from(payload.cutouts);
    var changed = false;

    for (int i = 0; i <= steps; i++) {
      final t = steps == 0 ? 1.0 : i / steps;
      final localPos = Offset.lerp(localFrom, localTo, t)!;

      // Only stamp cutouts near the stroke to avoid bloating cutout lists.
      if (_distanceToStroke(localPos, payload.points) > effectiveRadius) {
        continue;
      }

      final existsNearby = newCutouts.any(
        (c) =>
            (c.position - localPos).distance < dedupeDist &&
            c.radius >= safeRadius,
      );
      if (!existsNearby) {
        newCutouts.add(EraserCutout(position: localPos, radius: safeRadius));
        changed = true;
      }
    }

    if (!changed) return node;

    final updated = node.copyWith(
      payload: payload.copyWith(cutouts: newCutouts),
    );
    if (isFullyErased(updated)) {
      return null;
    }
    return updated;
  }
}
