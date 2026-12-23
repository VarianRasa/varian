import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/features/drawing_paper/domain/models/ruler_guide.dart';

/// Live stroke snapping and symmetry mirroring driven by [RulerGuide] entries.
abstract final class RulerAssistService {
  /// Snaps a single [point] against active non-symmetry rulers.
  ///
  /// Uses [anchor] (usually the stroke start point) to lock onto the best
  /// perspective vanishing-point ray or radial-focus spoke so straight lines
  /// remain crisp across the whole stroke.
  static Offset snapPoint(
    Offset point,
    Iterable<RulerGuide> rulers, {
    Offset? anchor,
  }) {
    final active = rulers.where((r) => r.active && r.visible).toList();
    if (active.isEmpty) return point;

    for (final ruler in active) {
      switch (ruler.type) {
        case RulerType.straight:
          return _snapToLineSegment(point, ruler.origin, ruler.target);
        case RulerType.circular:
          final delta = point - ruler.origin;
          if (delta.distance == 0) {
            return ruler.origin + Offset(ruler.radius, 0);
          }
          return ruler.origin + delta / delta.distance * ruler.radius;
        case RulerType.radialFocus:
          final ref = anchor ?? point;
          final dir = ref - ruler.origin;
          if (dir.distance < 1e-4) return point;
          return _projectOntoRay(point, ruler.origin, dir / dir.distance);
        case RulerType.perspective1Point:
        case RulerType.perspective2Point:
        case RulerType.perspective3Point:
          final vps = _effectiveVanishingPoints(ruler);
          if (vps.isEmpty) return point;
          final ref = anchor ?? point;
          // Pick the vanishing point whose line aligns best with the drag direction,
          // falling back to closest VP for single taps.
          final strokeDelta = point - ref;
          if (strokeDelta.distance < 2.0) return point;
          final strokeDir = strokeDelta / strokeDelta.distance;
          Offset? bestDir;
          var bestScore = -1.0;
          for (final vp in vps) {
            final toVp = ref - vp;
            if (toVp.distance < 1e-4) continue;
            final rayDir = toVp / toVp.distance;
            final alignment =
                (strokeDir.dx * rayDir.dx + strokeDir.dy * rayDir.dy).abs();
            if (alignment > bestScore) {
              bestScore = alignment;
              bestDir = rayDir;
            }
          }
          // Also allow crisp horizontal/vertical axis lock in 1-point & 2-point modes.
          final horizAlign = strokeDir.dx.abs();
          final vertAlign = strokeDir.dy.abs();
          if (horizAlign > bestScore && horizAlign > 0.92) {
            return Offset(point.dx, ref.dy);
          }
          if (vertAlign > bestScore && vertAlign > 0.92) {
            return Offset(ref.dx, point.dy);
          }
          if (bestDir != null) {
            return _projectOntoInfiniteLine(point, ref, bestDir);
          }
          return point;
        case RulerType.symmetryMirror:
          continue;
      }
    }
    return point;
  }

  /// Snaps every point of [stroke] using its start point as the directional anchor.
  static DrawingStroke snapStroke(
    DrawingStroke stroke,
    Iterable<RulerGuide> rulers,
  ) {
    if (stroke.points.isEmpty) return stroke;
    final active = rulers.where((r) => r.active && r.visible).toList();
    if (active.isEmpty) return stroke;
    final anchor = stroke.points.first.offset;
    final snappedPoints = stroke.points
        .map((p) {
          final snapped = snapPoint(p.offset, active, anchor: anchor);
          return p.copyWith(x: snapped.dx, y: snapped.dy);
        })
        .toList(growable: false);
    return stroke.copyWith(points: snappedPoints);
  }

  /// Expands [stroke] into the primary stroke plus live mirrored/radial copies
  /// for every active [RulerType.symmetryMirror] ruler.
  static List<DrawingStroke> expandSymmetryStrokes(
    DrawingStroke stroke,
    Iterable<RulerGuide> rulers,
  ) {
    final mirrors = rulers
        .where(
          (r) => r.active && r.visible && r.type == RulerType.symmetryMirror,
        )
        .toList();
    if (mirrors.isEmpty || stroke.points.isEmpty) return [stroke];

    var result = <DrawingStroke>[stroke];
    for (final ruler in mirrors) {
      final slices = ruler.symmetrySlices.clamp(2, 16);
      final axis = ruler.target - ruler.origin;
      final baseAngle = axis.distance > 1e-4 ? axis.direction : math.pi / 2;
      final nextBatch = <DrawingStroke>[];
      for (final source in result) {
        nextBatch.add(source);
        if (slices == 2) {
          // Single-axis mirror across the ruler line.
          nextBatch.add(
            _transformStroke(
              source,
              '${source.id}_sym_m',
              (pt) => _reflectAcrossAxis(pt, ruler.origin, baseAngle),
            ),
          );
        } else {
          // Rotational mandala slices (plus optional reflection per sector when even).
          final step = (2 * math.pi) / slices;
          for (int i = 1; i < slices; i++) {
            final angle = step * i;
            nextBatch.add(
              _transformStroke(
                source,
                '${source.id}_sym_r$i',
                (pt) => _rotateAround(pt, ruler.origin, angle),
              ),
            );
          }
        }
      }
      result = nextBatch;
      // Cap total mirrored strokes defensively to avoid runaway blowup.
      if (result.length >= 64) {
        result = result.sublist(0, 64);
        break;
      }
    }
    return result;
  }

  /// Expands live preview points for drawing overlays before commit.
  static List<List<DrawingStrokePoint>> expandSymmetryPointLists(
    List<DrawingStrokePoint> points,
    Iterable<RulerGuide> rulers,
  ) {
    final mirrors = rulers
        .where(
          (r) => r.active && r.visible && r.type == RulerType.symmetryMirror,
        )
        .toList();
    if (mirrors.isEmpty || points.isEmpty) return [points];
    final dummy = DrawingStroke(
      id: 'preview',
      brush: StudioBrushCategory.gPen,
      color: Colors.black,
      size: 2,
      opacity: 1,
      points: points,
    );
    return expandSymmetryStrokes(
      dummy,
      mirrors,
    ).map((s) => s.points).toList(growable: false);
  }

  static List<Offset> _effectiveVanishingPoints(RulerGuide ruler) {
    if (ruler.vanishingPoints.isNotEmpty) return ruler.vanishingPoints;
    return switch (ruler.type) {
      RulerType.perspective1Point => [ruler.origin],
      RulerType.perspective2Point => [ruler.origin, ruler.target],
      RulerType.perspective3Point => [
        ruler.origin,
        ruler.target,
        Offset(
          (ruler.origin.dx + ruler.target.dx) / 2,
          ruler.origin.dy + (ruler.target - ruler.origin).distance * 0.75,
        ),
      ],
      _ => const [],
    };
  }

  static Offset _snapToLineSegment(Offset point, Offset a, Offset b) {
    final vector = b - a;
    final lenSq = vector.dx * vector.dx + vector.dy * vector.dy;
    if (lenSq <= 1e-6) return a;
    final t =
        (((point.dx - a.dx) * vector.dx) + ((point.dy - a.dy) * vector.dy)) /
        lenSq;
    return a + vector * t.clamp(0.0, 1.0).toDouble();
  }

  static Offset _projectOntoRay(Offset point, Offset origin, Offset unitDir) {
    final delta = point - origin;
    final proj = (delta.dx * unitDir.dx + delta.dy * unitDir.dy).clamp(
      0.0,
      double.infinity,
    );
    return origin + unitDir * proj;
  }

  static Offset _projectOntoInfiniteLine(
    Offset point,
    Offset linePoint,
    Offset unitDir,
  ) {
    final delta = point - linePoint;
    final proj = delta.dx * unitDir.dx + delta.dy * unitDir.dy;
    return linePoint + unitDir * proj;
  }

  static Offset _reflectAcrossAxis(Offset pt, Offset origin, double axisAngle) {
    final dx = pt.dx - origin.dx;
    final dy = pt.dy - origin.dy;
    final cos2 = math.cos(2 * axisAngle);
    final sin2 = math.sin(2 * axisAngle);
    return Offset(
      origin.dx + dx * cos2 + dy * sin2,
      origin.dy + dx * sin2 - dy * cos2,
    );
  }

  static Offset _rotateAround(Offset pt, Offset origin, double angle) {
    final dx = pt.dx - origin.dx;
    final dy = pt.dy - origin.dy;
    final c = math.cos(angle);
    final s = math.sin(angle);
    return Offset(origin.dx + dx * c - dy * s, origin.dy + dx * s + dy * c);
  }

  static DrawingStroke _transformStroke(
    DrawingStroke source,
    String id,
    Offset Function(Offset) mapPoint,
  ) {
    return source.copyWith(
      id: id,
      points: source.points
          .map((p) {
            final mapped = mapPoint(p.offset);
            return p.copyWith(x: mapped.dx, y: mapped.dy);
          })
          .toList(growable: false),
    );
  }
}
