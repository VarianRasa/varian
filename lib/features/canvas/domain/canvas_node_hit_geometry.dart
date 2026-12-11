import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/painting.dart' show TextPainter, TextSpan, TextStyle;

import '../../../domain/models/drawing_payload.dart';
import '../../../domain/models/node.dart';
import '../../../domain/models/node_payload.dart';
import '../../../domain/models/vector_path_payload.dart';
import '../../diagrams/domain/diagram_shape_catalog.dart';
import '../utils/brush_path_smoother.dart';
import '../presentation/painters/stacki_style_painter.dart';
import 'frame_projection.dart';

class CanvasPathProjection {
  final Offset position;
  final double distance;
  final double distanceAlong;
  final double pathLength;
  final double signedNormalDistance;

  const CanvasPathProjection({
    required this.position,
    required this.distance,
    required this.distanceAlong,
    required this.pathLength,
    required this.signedNormalDistance,
  });
}

/// Shares the visible geometry used to pick canvas nodes.
///
/// Most nodes can be selected by their rectangular bounds. Brush strokes are
/// different: only their painted path should intercept a click, so an image
/// inside the empty area of a large stroke remains selectable.
class CanvasNodeHitGeometry {
  const CanvasNodeHitGeometry._();

  static const double _selectionSlopPixels = 8.0;
  static const double _lineSelectionSlopPixels = 10.0;
  static const int _maximumPathSamples = 8192;
  static const int _curvedLineSegments = 32;

  /// Returns the visual bounding box of [node] in world coordinates.
  ///
  /// Curved lines, arrows, and vector paths can extend outside `node.bounds`.
  /// Using their painted geometry keeps floating toolbars and marquee
  /// selection aligned with the visible curve.
  static Rect visualWorldBounds(
    CanvasNode node, {
    List<CanvasNode> ancestors = const [],
  }) {
    if (node.type == NodeType.frame && node.payload is FramePayload) {
      final payload = node.payload as FramePayload;
      final projection = payload.transform3d ?? const Frame3DTransform();
      if (projection.rotationX != 0 ||
          projection.rotationY != 0 ||
          projection.perspective != 0) {
        return FrameProjection.bounds(
          FrameProjection.projectNodePolygon(node, ancestors),
        );
      }
      if (FrameProjection.hasSpatialAncestors(ancestors)) {
        return FrameProjection.bounds(
          FrameProjection.projectNodeLocalPolygon(node, ancestors),
        );
      }
    }
    if (FrameProjection.hasSpatialAncestors(ancestors)) {
      return FrameProjection.bounds(
        FrameProjection.projectNodeLocalPolygon(node, ancestors),
      );
    }
    if (node.type == NodeType.vectorPath && node.payload is VectorPathPayload) {
      final payload = node.payload as VectorPathPayload;
      if (payload.allSubpaths.isEmpty) return node.bounds;

      final localBounds = payload.toPath(closeOpenSubpaths: true).getBounds();
      final strokeWidth =
          payload.strokeWidth.isFinite && payload.strokeWidth > 0
          ? payload.strokeWidth
          : 0.0;
      return _toWorldBounds(node, localBounds, strokeWidth / 2);
    }

    if (node.type != NodeType.line && node.type != NodeType.arrow) {
      final shapeBounds = shapeSelectionLocalBounds(node);
      final fullBounds = Rect.fromLTWH(0, 0, node.width, node.height);
      final hasRotation = node.rotation.isFinite && node.rotation != 0;
      if (hasRotation || shapeBounds != fullBounds) {
        return _toWorldBounds(node, shapeBounds, 0.0);
      }
      return node.bounds;
    }

    final payload = node.payload is ShapePayload
        ? node.payload as ShapePayload
        : ShapePayload();
    final pStart = Offset(
      payload.startXRatio * node.width,
      payload.startYRatio * node.height,
    );
    final pEnd = Offset(
      payload.endXRatio * node.width,
      payload.endYRatio * node.height,
    );

    final criticalLocalPoints = <Offset>[pStart, pEnd];
    if (payload.lineRouting == LineRouting.orthogonal) {
      criticalLocalPoints.addAll(orthogonalRoutePoints(node));
    } else if (payload.lineRouting == LineRouting.curved) {
      final control = lineCurveControlPoint(
        pStart,
        pEnd,
        payload.curveDepth,
        curveTangentOffset: payload.curveTangentOffset,
      );
      criticalLocalPoints.add(_evalQuadraticBezier(pStart, control, pEnd, 0.5));

      final denomX = pStart.dx - 2 * control.dx + pEnd.dx;
      if (denomX.abs() > 1e-6) {
        final tx = (pStart.dx - control.dx) / denomX;
        if (tx > 0 && tx < 1) {
          criticalLocalPoints.add(
            _evalQuadraticBezier(pStart, control, pEnd, tx),
          );
        }
      }

      final denomY = pStart.dy - 2 * control.dy + pEnd.dy;
      if (denomY.abs() > 1e-6) {
        final ty = (pStart.dy - control.dy) / denomY;
        if (ty > 0 && ty < 1) {
          criticalLocalPoints.add(
            _evalQuadraticBezier(pStart, control, pEnd, ty),
          );
        }
      }
    }

    var minX = double.infinity;
    var minY = double.infinity;
    var maxX = double.negativeInfinity;
    var maxY = double.negativeInfinity;
    for (final localPt in criticalLocalPoints) {
      final worldPt = _toNodeWorld(node, localPt);
      if (worldPt.dx < minX) minX = worldPt.dx;
      if (worldPt.dy < minY) minY = worldPt.dy;
      if (worldPt.dx > maxX) maxX = worldPt.dx;
      if (worldPt.dy > maxY) maxY = worldPt.dy;
    }

    final strokePad = math.max(1.0, payload.strokeWidth) / 2;
    var bounds = Rect.fromLTRB(
      minX - strokePad,
      minY - strokePad,
      maxX + strokePad,
      maxY + strokePad,
    );
    if (payload.label.isNotEmpty) {
      final labelCenter = pointOnPathWithNormalOffset(
        node,
        payload.labelPosition,
        payload.labelOffset,
      );
      if (labelCenter != null) {
        final textPainter = TextPainter(
          text: TextSpan(
            text: payload.label,
            style: TextStyle(
              fontSize: payload.labelFontSize,
              fontWeight: FontWeight.w600,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        bounds = bounds.expandToInclude(
          Rect.fromCenter(
            center: labelCenter,
            width: textPainter.width,
            height: textPainter.height,
          ).inflate(strokePad),
        );
      }
    }
    return bounds;
  }

  static const Set<String> primitiveDiagramShapeIds = <String>{
    'rectangle',
    'roundedRectangle',
    'ellipse',
    'circle',
    'rhombus',
    'flowchart.decision',
    'mxgraph.bpmn.gateway',
    'cylinder',
    'database',
    'flowchart.storedData',
    'parallelogram',
    'flowchart.data',
  };

  /// Returns the local-space contour path for any shape node.
  static Path? shapeOutlinePath(CanvasNode node) {
    if (node.width <= 0 || node.height <= 0 || node.payload is! ShapePayload) {
      return null;
    }
    final payload = node.payload as ShapePayload;
    switch (node.type) {
      case NodeType.rectangle:
        return customDiagramShapePath(node, payload) ??
            shapeRectanglePath(node, payload);
      case NodeType.ellipse:
        return customDiagramShapePath(node, payload) ??
            shapeEllipsePath(node, payload);
      case NodeType.diamond:
        return customDiagramShapePath(node, payload) ??
            shapeDiamondPath(node, payload);
      case NodeType.cylinder:
        return customDiagramShapePath(node, payload) ??
            shapeCylinderPath(node, payload);
      case NodeType.parallelogram:
        return customDiagramShapePath(node, payload) ??
            shapeParallelogramPath(node, payload);
      default:
        return null;
    }
  }

  /// Returns the tight local-space selection bounds hugging a node's rendered edges.
  static Rect shapeSelectionLocalBounds(CanvasNode node) {
    final fullRect = Rect.fromLTWH(0, 0, node.width, node.height);
    final outlinePath = shapeOutlinePath(node);
    if (outlinePath == null) return fullRect;
    final tight = outlinePath.getBounds();
    if (!tight.isFinite || tight.width <= 1.0 || tight.height <= 1.0) {
      return fullRect;
    }
    return tight;
  }

  static Path? customDiagramShapePath(CanvasNode node, ShapePayload payload) {
    final shapeId = payload.diagramShapeId;
    if (shapeId == null || primitiveDiagramShapeIds.contains(shapeId)) {
      return null;
    }
    return DiagramShapeCatalog.buildEditablePath(
      shapeId,
      Size(node.width, node.height),
      cornerRadius: payload.cornerRadius,
      polygonSides: payload.polygonSides,
      starPointCount: payload.starPointCount,
      starInnerRadiusRatio: payload.starInnerRadiusRatio,
    );
  }

  static Offset _interpolateCornerOffset(
    Offset a,
    Offset b,
    double dist, {
    double maxFraction = 0.5,
  }) {
    final total = (b - a).distance;
    if (total == 0) return a;
    final t = (dist / total).clamp(0.0, maxFraction);
    return Offset(a.dx + (b.dx - a.dx) * t, a.dy + (b.dy - a.dy) * t);
  }

  static RRect shapeRectangleRRect(CanvasNode node, ShapePayload payload) {
    final rect = Rect.fromLTWH(0, 0, node.width, node.height);
    return payload.independentCorners
        ? RRect.fromRectAndCorners(
            rect,
            topLeft: Radius.circular(payload.topLeftRadius),
            topRight: Radius.circular(payload.topRightRadius),
            bottomRight: Radius.circular(payload.bottomRightRadius),
            bottomLeft: Radius.circular(payload.bottomLeftRadius),
          )
        : RRect.fromRectAndRadius(rect, Radius.circular(payload.cornerRadius));
  }

  static Path shapeRectanglePath(CanvasNode node, ShapePayload payload) =>
      Path()..addRRect(shapeRectangleRRect(node, payload));

  static Path shapeEllipsePath(CanvasNode node, ShapePayload payload) {
    final rect = Rect.fromLTWH(0, 0, node.width, node.height);
    final start = (payload.startAngle - 90.0) * math.pi / 180.0;
    final sweepDegrees = payload.sweepAngle.clamp(0.1, 360.0);
    final sweep = sweepDegrees * math.pi / 180.0;
    final innerRatio = payload.innerRadiusRatio.clamp(0.0, 0.99);
    final isFull = sweepDegrees >= 359.999;
    final path = Path();

    if (isFull && innerRatio == 0) {
      path.addOval(rect);
    } else if (innerRatio == 0) {
      path.moveTo(rect.center.dx, rect.center.dy);
      path.arcTo(rect, start, sweep, false);
      path.close();
    } else {
      final innerRect = Rect.fromCenter(
        center: rect.center,
        width: rect.width * innerRatio,
        height: rect.height * innerRatio,
      );
      path.arcTo(rect, start, sweep, true);
      final end = start + sweep;
      path.lineTo(
        innerRect.center.dx + math.cos(end) * innerRect.width / 2,
        innerRect.center.dy + math.sin(end) * innerRect.height / 2,
      );
      path.arcTo(innerRect, end, -sweep, false);
      path.close();
    }
    return path;
  }

  static Path shapeDiamondPath(CanvasNode node, ShapePayload payload) {
    final w = node.width;
    final h = node.height;
    final r = payload.cornerRadius.clamp(0.0, math.min(w, h) / 4);
    final path = Path();
    if (r <= 0) {
      path
        ..moveTo(w / 2, 0)
        ..lineTo(w, h / 2)
        ..lineTo(w / 2, h)
        ..lineTo(0, h / 2)
        ..close();
      return path;
    }

    final pT = Offset(w / 2, 0);
    final pR = Offset(w, h / 2);
    final pB = Offset(w / 2, h);
    final pL = Offset(0, h / 2);
    final start = _interpolateCornerOffset(pT, pR, r);
    final rightIn = _interpolateCornerOffset(pR, pT, r);
    final rightOut = _interpolateCornerOffset(pR, pB, r);
    final bottomIn = _interpolateCornerOffset(pB, pR, r);
    final bottomOut = _interpolateCornerOffset(pB, pL, r);
    final leftIn = _interpolateCornerOffset(pL, pB, r);
    final leftOut = _interpolateCornerOffset(pL, pT, r);
    final topIn = _interpolateCornerOffset(pT, pL, r);

    path
      ..moveTo(start.dx, start.dy)
      ..lineTo(rightIn.dx, rightIn.dy)
      ..quadraticBezierTo(pR.dx, pR.dy, rightOut.dx, rightOut.dy)
      ..lineTo(bottomIn.dx, bottomIn.dy)
      ..quadraticBezierTo(pB.dx, pB.dy, bottomOut.dx, bottomOut.dy)
      ..lineTo(leftIn.dx, leftIn.dy)
      ..quadraticBezierTo(pL.dx, pL.dy, leftOut.dx, leftOut.dy)
      ..lineTo(topIn.dx, topIn.dy)
      ..quadraticBezierTo(pT.dx, pT.dy, start.dx, start.dy)
      ..close();
    return path;
  }

  static Path shapeCylinderPath(CanvasNode node, ShapePayload payload) {
    final w = node.width;
    final h = node.height;
    final capRatio = payload.cylinderCapRatio.clamp(0.1, 0.5);
    final double capHeight = (h * capRatio).clamp(8.0, h * 0.45);
    final topCapRect = Rect.fromLTWH(0, 0, w, capHeight);
    final botCapRect = Rect.fromLTWH(0, h - capHeight, w, capHeight);
    return Path()
      ..moveTo(0, capHeight / 2)
      ..arcTo(topCapRect, math.pi, math.pi, false)
      ..lineTo(w, h - capHeight / 2)
      ..arcTo(botCapRect, 0, math.pi, false)
      ..close();
  }

  static double parallelogramTopLeftX(double w, ShapePayload payload) {
    final double skew = (payload.skewRatio * w).clamp(-w * 0.45, w * 0.45);
    return skew >= 0 ? skew : 0.0;
  }

  static Path shapeParallelogramPath(CanvasNode node, ShapePayload payload) {
    final w = node.width;
    final h = node.height;
    final double skew = (payload.skewRatio * w).clamp(-w * 0.45, w * 0.45);
    final p1 = Offset(parallelogramTopLeftX(w, payload), 0.0);
    final p2 = Offset(skew >= 0 ? w : w + skew, 0.0);
    final p3 = Offset(skew >= 0 ? w - skew : w, h);
    final p4 = Offset(skew >= 0 ? 0.0 : -skew, h);
    final r = payload.cornerRadius.clamp(0.0, math.min(w, h) / 4);
    if (r <= 0) {
      return Path()
        ..moveTo(p1.dx, p1.dy)
        ..lineTo(p2.dx, p2.dy)
        ..lineTo(p3.dx, p3.dy)
        ..lineTo(p4.dx, p4.dy)
        ..close();
    }

    final start = _interpolateCornerOffset(p1, p2, r, maxFraction: 0.45);
    final p2In = _interpolateCornerOffset(p2, p1, r, maxFraction: 0.45);
    final p2Out = _interpolateCornerOffset(p2, p3, r, maxFraction: 0.45);
    final p3In = _interpolateCornerOffset(p3, p2, r, maxFraction: 0.45);
    final p3Out = _interpolateCornerOffset(p3, p4, r, maxFraction: 0.45);
    final p4In = _interpolateCornerOffset(p4, p3, r, maxFraction: 0.45);
    final p4Out = _interpolateCornerOffset(p4, p1, r, maxFraction: 0.45);
    final p1In = _interpolateCornerOffset(p1, p4, r, maxFraction: 0.45);

    return Path()
      ..moveTo(start.dx, start.dy)
      ..lineTo(p2In.dx, p2In.dy)
      ..quadraticBezierTo(p2.dx, p2.dy, p2Out.dx, p2Out.dy)
      ..lineTo(p3In.dx, p3In.dy)
      ..quadraticBezierTo(p3.dx, p3.dy, p3Out.dx, p3Out.dy)
      ..lineTo(p4In.dx, p4In.dy)
      ..quadraticBezierTo(p4.dx, p4.dy, p4Out.dx, p4Out.dy)
      ..lineTo(p1In.dx, p1In.dy)
      ..quadraticBezierTo(p1.dx, p1.dy, start.dx, start.dy)
      ..close();
  }

  /// Returns the node's local line or vector path when it has one.
  static Path? pathForNode(CanvasNode node) {
    if (node.type == NodeType.vectorPath && node.payload is VectorPathPayload) {
      return (node.payload as VectorPathPayload).toPath();
    }
    if (node.type != NodeType.line && node.type != NodeType.arrow) {
      return null;
    }

    final payload = node.payload is ShapePayload
        ? node.payload as ShapePayload
        : ShapePayload();
    final start = Offset(
      payload.startXRatio * node.width,
      payload.startYRatio * node.height,
    );
    final end = Offset(
      payload.endXRatio * node.width,
      payload.endYRatio * node.height,
    );
    final path = Path()..moveTo(start.dx, start.dy);
    if (payload.lineRouting == LineRouting.orthogonal) {
      for (final point in orthogonalRoutePoints(node).skip(1)) {
        path.lineTo(point.dx, point.dy);
      }
    } else if (payload.lineRouting == LineRouting.curved) {
      final control = lineCurveControlPoint(
        start,
        end,
        payload.curveDepth,
        curveTangentOffset: payload.curveTangentOffset,
      );
      path.quadraticBezierTo(control.dx, control.dy, end.dx, end.dy);
    } else {
      path.lineTo(end.dx, end.dy);
    }
    return path;
  }

  /// Returns the orthogonal line's vertices in node-local coordinates.
  static List<Offset> orthogonalRoutePoints(CanvasNode node) {
    if (node.payload is! ShapePayload ||
        (node.type != NodeType.line && node.type != NodeType.arrow)) {
      return const [];
    }
    final payload = node.payload as ShapePayload;
    final start = Offset(
      payload.startXRatio * node.width,
      payload.startYRatio * node.height,
    );
    final end = Offset(
      payload.endXRatio * node.width,
      payload.endYRatio * node.height,
    );
    final route = <Offset>[start];
    if (payload.orthogonalWaypoints.isEmpty) {
      final elbowX = (start.dx + end.dx) / 2;
      route
        ..add(Offset(elbowX, start.dy))
        ..add(Offset(elbowX, end.dy));
    } else {
      route.addAll(
        payload.orthogonalWaypoints.map(
          (point) => Offset(point.dx * node.width, point.dy * node.height),
        ),
      );
    }
    route.add(end);
    return _normalizeOrthogonalRoute(route);
  }

  /// Returns one draggable handle at the middle of every orthogonal segment.
  static List<Offset> orthogonalSegmentHandlePoints(CanvasNode node) {
    final route = orthogonalRoutePoints(node);
    if (route.length < 2) return const [];
    return [
      for (var i = 0; i < route.length - 1; i++)
        Offset(
          (route[i].dx + route[i + 1].dx) / 2,
          (route[i].dy + route[i + 1].dy) / 2,
        ),
    ];
  }

  /// Finds the nearest orthogonal segment handle in world coordinates.
  static int? orthogonalSegmentHandleIndex(
    CanvasNode node,
    Offset worldPoint, {
    required double tolerance,
  }) {
    final handles = orthogonalSegmentHandlePoints(node);
    int? closestIndex;
    var closestDistanceSquared = tolerance * tolerance;
    for (var i = 0; i < handles.length; i++) {
      final handleWorld = _toNodeWorld(node, handles[i]);
      final distanceSquared = (worldPoint - handleWorld).distanceSquared;
      if (distanceSquared <= closestDistanceSquared) {
        closestDistanceSquared = distanceSquared;
        closestIndex = i;
      }
    }
    return closestIndex;
  }

  /// Translates one orthogonal segment perpendicular to itself, adding the
  /// necessary elbows while keeping both endpoints fixed.
  static List<Offset> offsetOrthogonalSegment(
    List<Offset> route,
    int segmentIndex,
    Offset dragDelta,
  ) {
    if (segmentIndex < 0 || segmentIndex >= route.length - 1) return route;
    final start = route[segmentIndex];
    final end = route[segmentIndex + 1];
    final segment = end - start;
    if (segment.distanceSquared <= 1e-8) return route;

    final shift = segment.dx.abs() >= segment.dy.abs()
        ? Offset(0, dragDelta.dy)
        : Offset(dragDelta.dx, 0);
    if (shift.distanceSquared <= 1e-8) return route;

    final movedRoute = <Offset>[
      ...route.take(segmentIndex + 1),
      start + shift,
      end + shift,
      ...route.skip(segmentIndex + 1),
    ];
    return _normalizeOrthogonalRoute(movedRoute);
  }

  static List<Offset> _normalizeOrthogonalRoute(List<Offset> route) {
    if (route.isEmpty) return const [];
    final orthogonal = <Offset>[route.first];
    for (final point in route.skip(1)) {
      final previous = orthogonal.last;
      final delta = point - previous;
      if (delta.distanceSquared <= 1e-8) continue;
      if (delta.dx.abs() > 1e-6 && delta.dy.abs() > 1e-6) {
        orthogonal.add(Offset(point.dx, previous.dy));
      }
      orthogonal.add(point);
    }

    final simplified = <Offset>[];
    for (final point in orthogonal) {
      if (simplified.isNotEmpty &&
          (point - simplified.last).distanceSquared <= 1e-8) {
        continue;
      }
      if (simplified.length >= 2) {
        final before = simplified[simplified.length - 2];
        final current = simplified.last;
        final sameX =
            (before.dx - current.dx).abs() <= 1e-6 &&
            (current.dx - point.dx).abs() <= 1e-6;
        final sameY =
            (before.dy - current.dy).abs() <= 1e-6 &&
            (current.dy - point.dy).abs() <= 1e-6;
        if (sameX || sameY) simplified.removeLast();
      }
      simplified.add(point);
    }
    return simplified;
  }

  /// Projects a world point onto the longest rendered contour of the node.
  static CanvasPathProjection? projectToPath(
    CanvasNode node,
    Offset worldPoint,
  ) {
    final path = pathForNode(node);
    if (path == null) return null;
    final metric = _longestMetric(path);
    if (metric == null || !metric.length.isFinite || metric.length <= 0) {
      return null;
    }

    final localPoint = _toNodeLocal(node, worldPoint);
    final hitStep = math.min(4.0, math.max(1.0, metric.length / 256));
    final sampleCount = math
        .max(1, math.min(_maximumPathSamples, (metric.length / hitStep).ceil()))
        .toInt();
    final sampleStep = metric.length / sampleCount;
    final firstPoint = metric.getTangentForOffset(0)?.position;
    if (firstPoint == null) return null;

    var previousPoint = firstPoint;
    var closest = firstPoint;
    var closestDistanceSquared = (localPoint - firstPoint).distanceSquared;
    var closestDistanceAlong = 0.0;
    for (var index = 1; index <= sampleCount; index++) {
      final currentDistance = sampleStep * index;
      final current = metric.getTangentForOffset(currentDistance)?.position;
      if (current == null) continue;

      final segment = current - previousPoint;
      final lengthSquared = segment.distanceSquared;
      final t = lengthSquared == 0
          ? 0.0
          : (((localPoint - previousPoint).dx * segment.dx +
                        (localPoint - previousPoint).dy * segment.dy) /
                    lengthSquared)
                .clamp(0.0, 1.0);
      final projected = previousPoint + segment * t;
      final distanceSquared = (localPoint - projected).distanceSquared;
      if (distanceSquared < closestDistanceSquared) {
        closest = projected;
        closestDistanceSquared = distanceSquared;
        closestDistanceAlong = currentDistance - sampleStep + sampleStep * t;
      }
      previousPoint = current;
    }

    final tangent = metric.getTangentForOffset(closestDistanceAlong);
    final normal = tangent == null
        ? Offset.zero
        : Offset(-math.sin(tangent.angle), math.cos(tangent.angle));
    final signedNormalDistance =
        (localPoint - closest).dx * normal.dx +
        (localPoint - closest).dy * normal.dy;
    return CanvasPathProjection(
      position: closest,
      distance: math.sqrt(closestDistanceSquared),
      distanceAlong: closestDistanceAlong,
      pathLength: metric.length,
      signedNormalDistance: signedNormalDistance,
    );
  }

  /// Returns a point on a node's longest path contour in world coordinates.
  static Offset? pointOnPath(CanvasNode node, double fraction) {
    final path = pathForNode(node);
    if (path == null) return null;
    final metric = _longestMetric(path);
    if (metric == null || metric.length <= 0) return null;
    final safeFraction = fraction.isFinite
        ? fraction.clamp(0.0, 1.0).toDouble()
        : 0.5;
    final tangent = metric.getTangentForOffset(metric.length * safeFraction);
    return tangent == null ? null : _toNodeWorld(node, tangent.position);
  }

  static Offset? pointOnPathWithNormalOffset(
    CanvasNode node,
    double fraction,
    double normalOffset,
  ) {
    final path = pathForNode(node);
    if (path == null) return null;
    final metric = _longestMetric(path);
    if (metric == null || metric.length <= 0) return null;
    final safeFraction = fraction.isFinite
        ? fraction.clamp(0.0, 1.0).toDouble()
        : 0.5;
    final tangent = metric.getTangentForOffset(metric.length * safeFraction);
    if (tangent == null) return null;
    final safeOffset = normalOffset.isFinite ? normalOffset : 0.0;
    final normal = Offset(-math.sin(tangent.angle), math.cos(tangent.angle));
    return _toNodeWorld(node, tangent.position + normal * safeOffset);
  }

  /// Places a draggable label control just before the rendered line label.
  static Offset? lineLabelHandlePosition(CanvasNode node) =>
      lineLabelHandleGeometry(node)?.handlePoint;

  static ({Offset pathPoint, Offset handlePoint})? lineLabelHandleGeometry(
    CanvasNode node,
  ) {
    if (node.payload is! ShapePayload) return null;
    final payload = node.payload as ShapePayload;
    if (payload.label.isEmpty) return null;

    final path = pathForNode(node);
    if (path == null) return null;
    final metric = _longestMetric(path);
    if (metric == null || metric.length <= 0) return null;

    final painter = TextPainter(
      text: TextSpan(
        text: payload.label,
        style: TextStyle(
          fontSize: payload.labelFontSize,
          fontWeight: FontWeight.w600,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final centerDistance = payload.labelPosition * metric.length;
    final handleDistance = (centerDistance - painter.width / 2 - 8.0)
        .clamp(0.0, metric.length)
        .toDouble();
    final tangent = metric.getTangentForOffset(handleDistance);
    if (tangent == null) return null;

    final normal = Offset(-math.sin(tangent.angle), math.cos(tangent.angle));
    return (
      pathPoint: _toNodeWorld(node, tangent.position),
      handlePoint: _toNodeWorld(
        node,
        tangent.position + normal * payload.labelOffset,
      ),
    );
  }

  static PathMetric? _longestMetric(Path path) {
    PathMetric? longest;
    for (final metric in path.computeMetrics()) {
      if (longest == null || metric.length > longest.length) longest = metric;
    }
    return longest;
  }

  static bool contains(
    CanvasNode node,
    Offset worldPoint, {
    double zoom = 1.0,
    List<CanvasNode> ancestors = const [],
  }) {
    // Stacki store: hidden display never hit-tests; a clip path
    // restricts hits to the clipped region (transform/padding are
    // approximated by inverting the parsed transform in _toNodeLocal).
    final stacki = node.payload.effectiveStackiStyle;
    if (StackiStylePainter.hidesNode(stacki)) return false;
    // display:contents generates no box of its own: the node itself
    // never hit-tests, but its children do (each contains() call is
    // per-node), so hits land on promoted children naturally.
    if (StackiStylePainter.isContents(stacki)) return false;
    final stackiClip = StackiStylePainter.clipPathFor(
      stacki,
      Size(node.width, node.height),
    );
    final stackiLocal = stackiClip == null
        ? null
        : _toNodeLocal(node, worldPoint);
    if (stackiLocal != null &&
        stackiClip != null &&
        !stackiClip.contains(stackiLocal)) {
      return false;
    }
    final hasOwnSpatialTransform =
        node.type == NodeType.frame &&
        node.payload is FramePayload &&
        FrameProjection.hasSpatialTransform(node, includeRotation: false);
    if (hasOwnSpatialTransform ||
        FrameProjection.hasSpatialAncestors(ancestors)) {
      final projectedNode = hasOwnSpatialTransform
          ? FrameProjection.projectNodePolygon(node, ancestors)
          : FrameProjection.projectNodeLocalPolygon(node, ancestors);
      if (!FrameProjection.bounds(projectedNode).contains(worldPoint) ||
          !FrameProjection.containsPoint(projectedNode, worldPoint)) {
        return false;
      }
      final localPoint = FrameProjection.unprojectThroughAncestors(
        worldPoint,
        ancestors,
      );
      if (localPoint == null) return false;
      if (hasOwnSpatialTransform && node.type == NodeType.frame) {
        final payload = node.payload as FramePayload;
        final transform = payload.transform3d ?? const Frame3DTransform();
        final frameLocal = FrameProjection.unprojectPoint(
          worldPoint,
          node,
          ancestors,
          transform,
        );
        if (frameLocal == null) return false;
        return frameLocal.dx >= 0 &&
            frameLocal.dy >= 0 &&
            frameLocal.dx <= node.width &&
            frameLocal.dy <= node.height;
      }
      final nodeLocalPoint = localPoint - Offset(node.x, node.y);
      final localBounds = Rect.fromLTWH(0, 0, node.width, node.height);
      if (!localBounds.contains(nodeLocalPoint)) return false;
      if (node.type == NodeType.rectangle && node.payload is ShapePayload) {
        final payload = node.payload as ShapePayload;
        final localCenter = Offset(node.width / 2, node.height / 2);
        var point = nodeLocalPoint;
        if (node.rotation != 0 && node.rotation.isFinite) {
          final delta = point - localCenter;
          final cosine = math.cos(node.rotation);
          final sine = math.sin(node.rotation);
          point =
              localCenter +
              Offset(
                delta.dx * cosine + delta.dy * sine,
                -delta.dx * sine + delta.dy * cosine,
              );
        }
        if (payload.independentCorners) {
          return RRect.fromRectAndCorners(
            localBounds,
            topLeft: Radius.circular(payload.topLeftRadius),
            topRight: Radius.circular(payload.topRightRadius),
            bottomRight: Radius.circular(payload.bottomRightRadius),
            bottomLeft: Radius.circular(payload.bottomLeftRadius),
          ).contains(point);
        }
        if (payload.cornerRadius > 0) {
          return RRect.fromRectAndRadius(
            localBounds,
            Radius.circular(payload.cornerRadius),
          ).contains(point);
        }
      }
      if (node.type == NodeType.rectangle && node.payload is ShapePayload) {
        return _containsRectangle(node, localPoint, worldPoint);
      }
      return true;
    }
    if (node.type == NodeType.line || node.type == NodeType.arrow) {
      return _containsLineOrArrow(node, worldPoint, zoom: zoom) ||
          _containsLineLabel(node, worldPoint, zoom: zoom);
    }

    if (node.type == NodeType.vectorPath && node.payload is VectorPathPayload) {
      return _containsVectorPath(
        node,
        node.payload as VectorPathPayload,
        worldPoint,
        zoom: zoom,
      );
    }

    if (node.type != NodeType.drawing || node.payload is! DrawingPayload) {
      final localPoint = _toNodeLocal(node, worldPoint);
      return shapeSelectionLocalBounds(node).contains(localPoint);
    }

    final payload = node.payload as DrawingPayload;
    if (payload.points.isEmpty || payload.brushType == BrushType.eraser) {
      return false;
    }

    final safeZoom = zoom.isFinite && zoom > 0 ? zoom : 1.0;
    final localPoint = _toNodeLocal(node, worldPoint);
    final path = payload.isSmoothed
        ? BrushPathSmoother.buildSmoothPath(
            payload.points,
            simplificationTolerance:
                BrushPathSmoother.defaultToleranceForStroke(
                  payload.strokeWidth,
                ),
          )
        : BrushPathSmoother.buildLinearPath(payload.points);
    final hitRadius = _brushRadius(payload) + _selectionSlopPixels / safeZoom;
    if (!path.getBounds().inflate(hitRadius).contains(localPoint)) return false;

    final hitRadiusSquared = hitRadius * hitRadius;
    for (final metric in path.computeMetrics()) {
      final length = metric.length;
      if (!length.isFinite || length <= 0) continue;

      final targetStep = math.min(4.0, math.max(1.0, hitRadius * 0.5));
      final sampleCount = math
          .max(1, math.min(_maximumPathSamples, (length / targetStep).ceil()))
          .toInt();
      final sampleStep = length / sampleCount;
      Offset? previous;

      for (var index = 0; index <= sampleCount; index++) {
        final tangent = metric.getTangentForOffset(
          sampleStep * index.toDouble(),
        );
        final current = tangent?.position;
        if (current == null) continue;

        if (previous != null) {
          final closest = _closestPointOnSegment(localPoint, previous, current);
          if ((localPoint - closest).distanceSquared <= hitRadiusSquared &&
              !_isErasedAt(payload, closest)) {
            return true;
          }
        } else if ((localPoint - current).distanceSquared <= hitRadiusSquared &&
            !_isErasedAt(payload, current)) {
          return true;
        }
        previous = current;
      }
    }
    return false;
  }

  static bool _containsRectangle(
    CanvasNode node,
    Offset localPoint,
    Offset worldPoint,
  ) {
    final payload = node.payload as ShapePayload;
    final canvasLocal = localPoint - Offset(node.x, node.y);
    final center = Offset(node.width / 2, node.height / 2);
    final offset = canvasLocal - center;
    final cosine = math.cos(node.rotation);
    final sine = math.sin(node.rotation);
    final point = Offset(
      offset.dx * cosine + offset.dy * sine + center.dx,
      -offset.dx * sine + offset.dy * cosine + center.dy,
    );
    final rect = Rect.fromLTWH(0, 0, node.width, node.height);
    if (payload.independentCorners) {
      return RRect.fromRectAndCorners(
        rect,
        topLeft: Radius.circular(payload.topLeftRadius),
        topRight: Radius.circular(payload.topRightRadius),
        bottomRight: Radius.circular(payload.bottomRightRadius),
        bottomLeft: Radius.circular(payload.bottomLeftRadius),
      ).contains(point);
    }
    if (payload.cornerRadius > 0) {
      return RRect.fromRectAndRadius(
        rect,
        Radius.circular(payload.cornerRadius),
      ).contains(point);
    }
    return true;
  }

  static bool _containsLineOrArrow(
    CanvasNode node,
    Offset worldPoint, {
    double zoom = 1.0,
  }) {
    final payload = node.payload is ShapePayload
        ? node.payload as ShapePayload
        : ShapePayload();
    final safeZoom = zoom.isFinite && zoom > 0 ? zoom : 1.0;
    final strokeWidth = payload.strokeWidth.isFinite && payload.strokeWidth > 0
        ? payload.strokeWidth
        : 2.0;
    final hitRadius =
        math.max(strokeWidth / 2, 2.0) + _lineSelectionSlopPixels / safeZoom;
    final hitRadiusSquared = hitRadius * hitRadius;

    final localPoint = _toNodeLocal(node, worldPoint);
    final pStart = Offset(
      payload.startXRatio * node.width,
      payload.startYRatio * node.height,
    );
    final pEnd = Offset(
      payload.endXRatio * node.width,
      payload.endYRatio * node.height,
    );

    if (payload.lineRouting == LineRouting.orthogonal) {
      final route = orthogonalRoutePoints(node);
      for (var i = 0; i < route.length - 1; i++) {
        final a = route[i];
        final b = route[i + 1];
        final closest = _closestPointOnSegment(localPoint, a, b);
        if ((localPoint - closest).distanceSquared <= hitRadiusSquared) {
          return true;
        }
      }
      return false;
    }

    if (payload.lineRouting == LineRouting.curved) {
      final control = lineCurveControlPoint(
        pStart,
        pEnd,
        payload.curveDepth,
        curveTangentOffset: payload.curveTangentOffset,
      );
      var previous = pStart;
      for (var i = 1; i <= _curvedLineSegments; i++) {
        final t = i / _curvedLineSegments;
        final current = _evalQuadraticBezier(pStart, control, pEnd, t);
        final closest = _closestPointOnSegment(localPoint, previous, current);
        if ((localPoint - closest).distanceSquared <= hitRadiusSquared) {
          return true;
        }
        previous = current;
      }
      return false;
    }

    final closest = _closestPointOnSegment(localPoint, pStart, pEnd);
    return (localPoint - closest).distanceSquared <= hitRadiusSquared;
  }

  static bool _containsLineLabel(
    CanvasNode node,
    Offset worldPoint, {
    required double zoom,
  }) {
    if (node.payload is! ShapePayload) return false;
    final payload = node.payload as ShapePayload;
    if (payload.label.isEmpty) return false;

    final projection = projectToPath(node, worldPoint);
    if (projection == null) return false;
    final textPainter = TextPainter(
      text: TextSpan(
        text: payload.label,
        style: TextStyle(
          fontSize: payload.labelFontSize,
          fontWeight: FontWeight.w600,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final safeZoom = zoom.isFinite && zoom > 0 ? zoom : 1.0;
    final hitRadius = _selectionSlopPixels / safeZoom;
    final labelDistance = payload.labelPosition * projection.pathLength;
    return (projection.distanceAlong - labelDistance).abs() <=
            textPainter.width / 2 + hitRadius &&
        (projection.signedNormalDistance - payload.labelOffset).abs() <=
            textPainter.height / 2 + hitRadius;
  }

  static bool _containsVectorPath(
    CanvasNode node,
    VectorPathPayload payload,
    Offset worldPoint, {
    required double zoom,
  }) {
    if (payload.allSubpaths.isEmpty) return false;

    final safeZoom = zoom.isFinite && zoom > 0 ? zoom : 1.0;
    final localPoint = _toNodeLocal(node, worldPoint);
    final fillPath = payload.toPath(closeOpenSubpaths: true);
    final hasVisibleFill = payload.isGradientFill
        ? payload.fill.a > 0 || payload.gradientEndColor.a > 0
        : payload.fill.a > 0;
    if (hasVisibleFill && fillPath.contains(localPoint)) return true;

    final strokeWidth = payload.strokeWidth.isFinite && payload.strokeWidth > 0
        ? payload.strokeWidth
        : 0.0;
    if (strokeWidth == 0 || payload.stroke.a == 0) return false;

    final hitRadius = strokeWidth / 2 + _selectionSlopPixels / safeZoom;
    final strokePath = payload.toPath();
    final bounds = strokePath.getBounds().inflate(hitRadius);
    if (!bounds.contains(localPoint)) return false;

    final hitRadiusSquared = hitRadius * hitRadius;
    for (final subpath in payload.allSubpaths) {
      if (subpath.length == 1 &&
          (localPoint - subpath.single.point).distanceSquared <=
              hitRadiusSquared) {
        return true;
      }
    }

    for (final metric in strokePath.computeMetrics()) {
      final length = metric.length;
      if (!length.isFinite || length <= 0) continue;

      final targetStep = math.min(4.0, math.max(1.0, hitRadius * 0.5));
      final sampleCount = math
          .max(1, math.min(_maximumPathSamples, (length / targetStep).ceil()))
          .toInt();
      final sampleStep = length / sampleCount;
      Offset? previous;

      for (var index = 0; index <= sampleCount; index++) {
        final tangent = metric.getTangentForOffset(
          sampleStep * index.toDouble(),
        );
        final current = tangent?.position;
        if (current == null) continue;

        if (previous != null) {
          final closest = _closestPointOnSegment(localPoint, previous, current);
          if ((localPoint - closest).distanceSquared <= hitRadiusSquared) {
            return true;
          }
        } else if ((localPoint - current).distanceSquared <= hitRadiusSquared) {
          return true;
        }
        previous = current;
      }
    }
    return false;
  }

  /// Computes the quadratic Bezier control point in the line's local basis
  /// using perpendicular [curveDepth] and tangential [curveTangentOffset].
  static Offset lineCurveControlPoint(
    Offset pStart,
    Offset pEnd,
    double curveDepth, {
    double curveTangentOffset = 0.0,
  }) {
    final midX = (pStart.dx + pEnd.dx) / 2;
    final midY = (pStart.dy + pEnd.dy) / 2;
    final dx = pEnd.dx - pStart.dx;
    final dy = pEnd.dy - pStart.dy;
    final offsetX = dx * curveTangentOffset - dy * curveDepth;
    final offsetY = dy * curveTangentOffset + dx * curveDepth;
    return Offset(midX + offsetX, midY + offsetY);
  }

  /// Solves `(curveDepth, curveTangentOffset)` so that a quadratic Bezier from
  /// [pStart] to [pEnd] passes its midpoint `B(0.5)` through [targetMidpoint].
  static ({double curveDepth, double curveTangentOffset, bool snapStraight})
  curveParamsForMidpoint(
    Offset pStart,
    Offset pEnd,
    Offset targetMidpoint, {
    bool snapToStraight = false,
    double maxRatio = 2.5,
  }) {
    final lineVec = pEnd - pStart;
    final lineLen = lineVec.distance;
    if (lineLen <= 1.0) {
      return (curveDepth: 0.0, curveTangentOffset: 0.0, snapStraight: false);
    }
    final mid = Offset((pStart.dx + pEnd.dx) / 2, (pStart.dy + pEnd.dy) / 2);
    final unitDir = Offset(lineVec.dx / lineLen, lineVec.dy / lineLen);
    final perpUnit = Offset(-unitDir.dy, unitDir.dx);
    final dragVec = targetMidpoint - mid;
    // Since B(0.5) = mid + 0.5 * (controlPt - mid), multiplying both
    // projections by 2.0 keeps the curve midpoint locked to targetMidpoint.
    final projectedPerp = dragVec.dx * perpUnit.dx + dragVec.dy * perpUnit.dy;
    final projectedTangent = dragVec.dx * unitDir.dx + dragVec.dy * unitDir.dy;
    final rawDepth = (2.0 * projectedPerp / lineLen).clamp(-maxRatio, maxRatio);
    final rawTangent = (2.0 * projectedTangent / lineLen).clamp(
      -maxRatio,
      maxRatio,
    );
    final snapStraight =
        snapToStraight && rawDepth.abs() < 0.03 && rawTangent.abs() < 0.03;
    return (
      curveDepth: snapStraight ? 0.0 : rawDepth.toDouble(),
      curveTangentOffset: snapStraight ? 0.0 : rawTangent.toDouble(),
      snapStraight: snapStraight,
    );
  }

  /// Returns the curve midpoint handle (B(0.5)) in world coordinates for a
  /// straight or curved line/arrow node.
  static Offset? curveMidpointHandle(CanvasNode node) {
    if (node.payload is! ShapePayload ||
        (node.type != NodeType.line && node.type != NodeType.arrow)) {
      return null;
    }
    final payload = node.payload as ShapePayload;
    if (payload.lineRouting == LineRouting.orthogonal) return null;
    final pStart = Offset(
      payload.startXRatio * node.width,
      payload.startYRatio * node.height,
    );
    final pEnd = Offset(
      payload.endXRatio * node.width,
      payload.endYRatio * node.height,
    );
    final localPoint = payload.lineRouting == LineRouting.curved
        ? _evalQuadraticBezier(
            pStart,
            lineCurveControlPoint(
              pStart,
              pEnd,
              payload.curveDepth,
              curveTangentOffset: payload.curveTangentOffset,
            ),
            pEnd,
            0.5,
          )
        : Offset((pStart.dx + pEnd.dx) / 2, (pStart.dy + pEnd.dy) / 2);
    return toWorld(node, localPoint);
  }

  static Offset _evalQuadraticBezier(
    Offset p0,
    Offset p1,
    Offset p2,
    double t,
  ) {
    final u = 1.0 - t;
    final uu = u * u;
    final tt = t * t;
    return Offset(
      uu * p0.dx + 2 * u * t * p1.dx + tt * p2.dx,
      uu * p0.dy + 2 * u * t * p1.dy + tt * p2.dy,
    );
  }

  static Offset _toNodeWorld(CanvasNode node, Offset localPoint) {
    final rotation = node.rotation;
    if (!rotation.isFinite || rotation == 0) {
      return Offset(node.x + localPoint.dx, node.y + localPoint.dy);
    }

    final center = Offset(node.width / 2, node.height / 2);
    final offset = localPoint - center;
    final cosine = math.cos(rotation);
    final sine = math.sin(rotation);
    final rotated = Offset(
      offset.dx * cosine - offset.dy * sine,
      offset.dx * sine + offset.dy * cosine,
    );
    return Offset(
      node.x + center.dx + rotated.dx,
      node.y + center.dy + rotated.dy,
    );
  }

  static Offset toWorld(CanvasNode node, Offset localPoint) =>
      _toNodeWorld(node, localPoint);

  static Offset toLocal(CanvasNode node, Offset worldPoint) =>
      _toNodeLocal(node, worldPoint);

  static Offset? projectedLocalPoint(
    CanvasNode node,
    Offset worldPoint,
    List<CanvasNode> ancestors,
  ) {
    if (node.type != NodeType.frame || node.payload is! FramePayload) {
      return _toNodeLocal(node, worldPoint);
    }
    final transform =
        (node.payload as FramePayload).transform3d ?? const Frame3DTransform();
    return FrameProjection.unprojectPoint(
      worldPoint,
      node,
      ancestors,
      transform,
    );
  }

  static Rect _toWorldBounds(
    CanvasNode node,
    Rect localBounds,
    double padding,
  ) {
    final worldCorners = [
      localBounds.topLeft,
      localBounds.topRight,
      localBounds.bottomRight,
      localBounds.bottomLeft,
    ].map((point) => _toNodeWorld(node, point));

    var minX = double.infinity;
    var minY = double.infinity;
    var maxX = double.negativeInfinity;
    var maxY = double.negativeInfinity;
    for (final point in worldCorners) {
      minX = math.min(minX, point.dx);
      minY = math.min(minY, point.dy);
      maxX = math.max(maxX, point.dx);
      maxY = math.max(maxY, point.dy);
    }
    return Rect.fromLTRB(minX, minY, maxX, maxY).inflate(padding);
  }

  static Offset _toNodeLocal(CanvasNode node, Offset worldPoint) {
    var local = worldPoint - Offset(node.x, node.y);
    final rotation = node.rotation;
    if (rotation.isFinite && rotation != 0) {
      final center = Offset(node.width / 2, node.height / 2);
      final offset = local - center;
      final cosine = math.cos(rotation);
      final sine = math.sin(rotation);
      local =
          center +
          Offset(
            offset.dx * cosine + offset.dy * sine,
            -offset.dx * sine + offset.dy * cosine,
          );
    }
    // CSS transform (Stacki store) is applied about the box center at
    // paint time; invert the full supported subset (translate/scale/
    // rotate/skew/matrix) about the same center so hit-testing
    // follows the painted geometry. Flow offsets (margin/position)
    // are intentionally NOT subtracted: StackiLayoutEngine already
    // baked them into stored x/y.
    final css = node.payload.effectiveStackiStyle.transformCss;
    if (css != null && css.trim().isNotEmpty) {
      local = _invertCssTransform(css, Size(node.width, node.height), local);
    }
    return local;
  }

  /// Inverts the supported CSS transform subset (translate/scale/
  /// rotate/skew/matrix/matrix3d about the box center) for a
  /// node-local point. Functions compose in document order at paint
  /// time, so the inverse applies them in reverse order about the
  /// center; `matrix3d` inverts the full centered 4×4 with a
  /// perspective divide. Failures are total: unparseable tokens are
  /// skipped, never thrown.
  static Offset _invertCssTransform(String css, Size box, Offset point) {
    final center = Offset(box.width / 2, box.height / 2);
    var p = point;
    final matches = RegExp(r'(\w+)\(([^)]*)\)').allMatches(css).toList();
    for (final match in matches.reversed) {
      final fn = match.group(1)!.toLowerCase();
      final args = match
          .group(2)!
          .split(',')
          .map((a) => a.trim())
          .where((a) => a.isNotEmpty)
          .toList();
      double len(String raw, double basis) =>
          StackiStylePainter.parseLength(raw, basis) ?? 0;
      switch (fn) {
        case 'translate':
          final x = args.isNotEmpty ? len(args[0], box.width) : 0.0;
          final y = args.length > 1 ? len(args[1], box.height) : 0.0;
          p -= Offset(x, y);
        case 'translatex':
          p -= Offset(args.isNotEmpty ? len(args[0], box.width) : 0, 0);
        case 'translatey':
          p -= Offset(0, args.isNotEmpty ? len(args[1], box.height) : 0);
        case 'translate3d':
          final x = args.isNotEmpty ? len(args[0], box.width) : 0.0;
          final y = args.length > 1 ? len(args[1], box.height) : 0.0;
          p -= Offset(x, y);
        case 'scale':
          final sx = args.isNotEmpty ? (double.tryParse(args[0]) ?? 1) : 1.0;
          final sy = args.length > 1 ? (double.tryParse(args[1]) ?? sx) : sx;
          p = _divideAboutCenter(p, center, sx == 0 ? 1 : sx, sy == 0 ? 1 : sy);
        case 'scalex':
          final sx = args.isNotEmpty ? (double.tryParse(args[0]) ?? 1) : 1.0;
          p = _divideAboutCenter(p, center, sx == 0 ? 1 : sx, 1);
        case 'scaley':
          final sy = args.isNotEmpty ? (double.tryParse(args[0]) ?? 1) : 1.0;
          p = _divideAboutCenter(p, center, 1, sy == 0 ? 1 : sy);
        case 'rotate':
          final deg = args.isNotEmpty ? _angleDeg(args[0]) : 0.0;
          final rad = -deg * math.pi / 180;
          final d = p - center;
          final c = math.cos(rad);
          final s = math.sin(rad);
          p = center + Offset(d.dx * c - d.dy * s, d.dx * s + d.dy * c);
        case 'skew':
          final ax = args.isNotEmpty ? _angleDeg(args[0]) : 0.0;
          final ay = args.length > 1 ? _angleDeg(args[1]) : 0.0;
          p = _apply2x3Inverse(
            p,
            center,
            1,
            math.tan(ay * math.pi / 180),
            math.tan(ax * math.pi / 180),
            1,
          );
        case 'skewx':
          final ax = args.isNotEmpty ? _angleDeg(args[0]) : 0.0;
          p = _apply2x3Inverse(
            p,
            center,
            1,
            0,
            math.tan(ax * math.pi / 180),
            1,
          );
        case 'skewy':
          final ay = args.isNotEmpty ? _angleDeg(args[0]) : 0.0;
          p = _apply2x3Inverse(
            p,
            center,
            1,
            math.tan(ay * math.pi / 180),
            0,
            1,
          );
        case 'matrix':
          final m = _matrixArgs(args);
          if (m != null && m.length >= 6) {
            // CSS matrix(a,b,c,d,e,f) is column-major 2x3; the inverse
            // is applied directly (translation included).
            p = _applyAffineInverseRaw(p, m[0], m[1], m[2], m[3], m[4], m[5]);
          }
        case 'matrix3d':
          final m = _matrixArgs(args);
          if (m != null && m.length >= 16) {
            // Full CSS matrix3d about the box center: compose the
            // centered homogeneous affine M' = T(center)·M·T(-center)
            // (paint applies translate(+center) → canvas.transform(M)
            // → translate(-center)), invert the 4×4, then divide by w.
            // A zero/degenerate w falls back to the pre-§2.7 2D part so
            // hit-testing never throws on hostile input.
            final inv = _invert4x4(_centeredHomogeneous(m, center));
            if (inv != null) {
              p = _applyHomogeneous(p, inv);
            } else {
              p = _applyAffineInverseRaw(
                p,
                m[0],
                m[1],
                m[4],
                m[5],
                m[12],
                m[13],
              );
            }
          }
        default:
          break;
      }
    }
    return p;
  }

  /// Applies the inverse of a linear map `[[a, c], [b, d]]` about
  /// [center] (no translation). Singular maps return the point.
  static Offset _apply2x3Inverse(
    Offset point,
    Offset center,
    double a,
    double b,
    double c,
    double d,
  ) {
    final det = a * d - b * c;
    if (det.abs() < 1e-12 || !det.isFinite) return point;
    final dx = point.dx - center.dx;
    final dy = point.dy - center.dy;
    return Offset(
      center.dx + (d * dx - c * dy) / det,
      center.dy + (-b * dx + a * dy) / det,
    );
  }

  /// Applies the inverse of an affine map (linear `[[a, c], [b, d]]`
  /// plus translation `(e, f)`) directly to [point]. Singular maps
  /// return the point unchanged.
  static Offset _applyAffineInverseRaw(
    Offset point,
    double a,
    double b,
    double c,
    double d,
    double e,
    double f,
  ) {
    final det = a * d - b * c;
    if (det.abs() < 1e-12 || !det.isFinite) return point;
    final dx = point.dx - e;
    final dy = point.dy - f;
    return Offset((d * dx - c * dy) / det, (-b * dx + a * dy) / det);
  }

  /// `T(center) · M · T(-center)` for a CSS column-major `matrix3d`
  /// argument list [m] (16 entries), returned row-major for inversion.
  static List<double> _centeredHomogeneous(List<double> m, Offset center) {
    // Row-major view of the CSS column-major matrix.
    final r = <double>[
      m[0],
      m[4],
      m[8],
      m[12],
      m[1],
      m[5],
      m[9],
      m[13],
      m[2],
      m[6],
      m[10],
      m[14],
      m[3],
      m[7],
      m[11],
      m[15],
    ];
    final cx = center.dx;
    final cy = center.dy;
    // M · T(-center): last column -= first two columns scaled.
    final afterNeg = List<double>.from(r);
    for (var row = 0; row < 4; row++) {
      afterNeg[row * 4 + 3] =
          r[row * 4 + 3] - r[row * 4] * cx - r[row * 4 + 1] * cy;
    }
    // T(center) · (...): row 0 += center.x * row 3; row 1 += center.y * row 3.
    final out = List<double>.from(afterNeg);
    for (var col = 0; col < 4; col++) {
      out[col] = afterNeg[col] + cx * afterNeg[12 + col];
      out[4 + col] = afterNeg[4 + col] + cy * afterNeg[12 + col];
    }
    return out;
  }

  /// Gauss–Jordan inverse of a row-major 4×4 [a] with partial pivoting.
  /// Returns null for a singular or non-finite matrix (callers fall
  /// back, never throw).
  static List<double>? _invert4x4(List<double> a) {
    if (a.length != 16 || a.any((v) => !v.isFinite)) return null;
    final m = <List<double>>[
      for (var i = 0; i < 4; i++)
        <double>[
          ...a.sublist(i * 4, i * 4 + 4),
          for (var j = 0; j < 4; j++)
            if (i == j) 1.0 else 0.0,
        ],
    ];
    for (var col = 0; col < 4; col++) {
      var pivot = col;
      var best = m[col][col].abs();
      for (var row = col + 1; row < 4; row++) {
        final v = m[row][col].abs();
        if (v > best) {
          best = v;
          pivot = row;
        }
      }
      if (!(best > 1e-12) || !best.isFinite) return null;
      if (pivot != col) {
        final tmp = m[col];
        m[col] = m[pivot];
        m[pivot] = tmp;
      }
      final d = m[col][col];
      for (var j = 0; j < 8; j++) {
        m[col][j] /= d;
      }
      for (var row = 0; row < 4; row++) {
        if (row == col) continue;
        final factor = m[row][col];
        if (factor == 0) continue;
        for (var j = 0; j < 8; j++) {
          m[row][j] -= factor * m[col][j];
        }
      }
    }
    final inv = <double>[];
    for (var i = 0; i < 4; i++) {
      inv.addAll(m[i].sublist(4));
    }
    return inv.any((v) => !v.isFinite) ? null : inv;
  }

  /// Applies a row-major homogeneous inverse [inv] to [p] with the
  /// perspective divide. A degenerate `w` (zero or non-finite) returns
  /// [p] unchanged rather than throwing.
  static Offset _applyHomogeneous(Offset p, List<double> inv) {
    final x = inv[0] * p.dx + inv[1] * p.dy + inv[2] * 0 + inv[3];
    final y = inv[4] * p.dx + inv[5] * p.dy + inv[6] * 0 + inv[7];
    final w = inv[12] * p.dx + inv[13] * p.dy + inv[14] * 0 + inv[15];
    if (w == 0 || !w.isFinite || !x.isFinite || !y.isFinite) return p;
    return Offset(x / w, y / w);
  }

  static List<double>? _matrixArgs(List<String> args) {
    if (args.isEmpty) return null;
    final values = <double>[];
    for (final a in args) {
      final v = double.tryParse(a.trim());
      if (v == null || !v.isFinite) return null;
      values.add(v);
    }
    return values;
  }

  /// Divides the vector from [center] to [point] component-wise by
  /// ([sx], [sy]) — the inverse of a CSS `scale()` about the center.
  static Offset _divideAboutCenter(
    Offset point,
    Offset center,
    double sx,
    double sy,
  ) => Offset(
    center.dx + (point.dx - center.dx) / sx,
    center.dy + (point.dy - center.dy) / sy,
  );

  static double _angleDeg(String raw) {
    final text = raw.trim().toLowerCase();
    if (text.endsWith('deg')) {
      return double.tryParse(text.substring(0, text.length - 3)) ?? 0;
    }
    if (text.endsWith('rad')) {
      final v = double.tryParse(text.substring(0, text.length - 3)) ?? 0;
      return v * 180 / math.pi;
    }
    return double.tryParse(text) ?? 0;
  }

  static double _brushRadius(DrawingPayload payload) {
    final strokeWidth = payload.strokeWidth.isFinite && payload.strokeWidth > 0
        ? payload.strokeWidth
        : 3.0;
    return switch (payload.brushType) {
      BrushType.highlighter => strokeWidth * 1.25,
      BrushType.watercolor => strokeWidth * 0.9,
      BrushType.airbrush => strokeWidth * 0.75,
      BrushType.fudeBrush => strokeWidth * 0.75,
      BrushType.oilPastel => strokeWidth * 0.68,
      BrushType.screentone => strokeWidth * 0.65,
      BrushType.calligraphy => strokeWidth / 2 + 1.5,
      BrushType.pencil => strokeWidth * 0.65,
      BrushType.maruPen => strokeWidth * 0.4,
      BrushType.eraser => 0,
      _ => strokeWidth / 2,
    };
  }

  static bool _isErasedAt(DrawingPayload payload, Offset point) => payload
      .cutouts
      .any((cutout) => (point - cutout.position).distance <= cutout.radius);

  static Offset _closestPointOnSegment(Offset point, Offset start, Offset end) {
    final segment = end - start;
    final lengthSquared = segment.distanceSquared;
    if (lengthSquared == 0) return start;

    final projection =
        ((point - start).dx * segment.dx + (point - start).dy * segment.dy) /
        lengthSquared;
    final t = projection.clamp(0.0, 1.0);
    return start + segment * t;
  }
}
