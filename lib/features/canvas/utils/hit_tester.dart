import 'dart:math';
import 'dart:ui' hide TextStyle;
import 'package:flutter/painting.dart' show TextPainter, TextSpan, TextStyle;
import 'package:flutter/services.dart' show MouseCursor, SystemMouseCursors;
import '../../../domain/models/connector_edge.dart';
import '../../../domain/models/drawing_payload.dart';
import '../../../domain/models/vector_path_payload.dart';
import '../../../domain/models/node.dart';
import '../../../domain/models/node_payload.dart';
import '../domain/canvas_selection.dart';
import '../domain/canvas_node_hit_geometry.dart';
import '../../diagrams/domain/diagram_shape_catalog.dart';
import 'connector_router.dart';

export 'connector_router.dart' show ConnectorControlHit, ConnectorControlKind;

typedef VectorControlHit = ({
  int subpathIndex,
  int pointIndex,
  ResizeHandle handleKind,
});

enum ResizeHandle {
  topLeft,
  topCenter,
  topRight,
  centerRight,
  bottomRight,
  bottomCenter,
  bottomLeft,
  centerLeft,
  startPoint,
  endPoint,
  cornerRadius,
  arcStart,
  arcSweep,
  innerRadius,
  skewHandle,
  curveControl,
  drawingPoint,
  vectorAnchor,
  vectorHandleIn,
  vectorHandleOut,
  rotation,
  lineLabel,
  textPathLabel,
  // Stacki canvas handles (batch 9 completion): framed-device width
  // grip + clip vertex/radius drags. These are hit-tested by the
  // surface before the generic selection handles.
  stackiFrameGrip,
  clipVertex,
  clipRadius,
  clipEllipseX,
  clipEllipseY,
}

class CanvasSelectionGeometry {
  static const rotationHandleDistance = 24.0;
  static const selectionOutlineStrokeWidth = 0.85;
  static const selectionHandleRadius = 3.0;
  static const selectionHandleStrokeWidth = 0.85;
  static const rotationHandleRadius = 4.75;

  const CanvasSelectionGeometry._();

  static Offset rotationHandlePosition(
    CanvasNode node, {
    required double zoom,
  }) {
    final safeZoom = zoom.isFinite && zoom > 0 ? zoom : 1.0;
    final rotation = node.rotation.isFinite ? node.rotation : 0.0;
    final bounds = CanvasNodeHitGeometry.shapeSelectionLocalBounds(node);
    final center = Offset(node.width / 2, node.height / 2);
    final local = Offset(
      bounds.center.dx,
      bounds.top - rotationHandleDistance / safeZoom,
    );
    final offset = local - center;
    final cosine = cos(rotation);
    final sine = sin(rotation);
    return Offset(
      node.x + center.dx + offset.dx * cosine - offset.dy * sine,
      node.y + center.dy + offset.dx * sine + offset.dy * cosine,
    );
  }
}

class CanvasHitTester {
  static CanvasNode? hitTest(
    List<CanvasNode> nodes,
    Offset worldPoint, {
    double zoom = 1.0,
    bool Function(
      CanvasNode node,
      Offset worldPoint,
      Map<String, CanvasNode> nodesById,
    )?
    additionalHitTest,
  }) {
    final hits = CanvasSelectionMath.hitCandidates(
      nodes,
      worldPoint,
      zoom: zoom,
      additionalHitTest: additionalHitTest,
    );
    return hits.isEmpty ? null : hits.first;
  }

  static CanvasEdge? hitTestEdge(
    List<CanvasEdge> edges,
    Map<String, CanvasNode> nodeMap,
    Offset worldPoint, {
    double tolerance = 12.0,
  }) {
    for (final edge in edges.reversed) {
      final path = ConnectorRouter.clippedPathForEdge(edge, nodeMap);
      if (path == null) continue;

      final labelBounds = ConnectorRouter.labelBoundsForEdge(edge, nodeMap);
      if (labelBounds != null &&
          labelBounds.inflate(tolerance).contains(worldPoint)) {
        return edge;
      }
      final labelHandle = ConnectorRouter.labelHandlePointForEdge(
        edge,
        nodeMap,
      );
      if (labelHandle != null &&
          (labelHandle - worldPoint).distance <= tolerance) {
        return edge;
      }

      final metrics = path.computeMetrics();
      for (final metric in metrics) {
        final length = metric.length;
        const sampleStep = 4.0;
        for (double d = 0; d <= length; d += sampleStep) {
          final tangent = metric.getTangentForOffset(d);
          if (tangent != null) {
            if ((tangent.position - worldPoint).distance <= tolerance) {
              return edge;
            }
          }
        }
      }
    }
    return null;
  }

  static ConnectorControlHit? hitTestConnectorControl(
    List<CanvasEdge> edges,
    Map<String, CanvasNode> nodeMap,
    Set<String> selectedEdgeIds,
    Offset worldPoint, {
    double zoom = 1.0,
  }) {
    final hitRadius = 10.0 / zoom;
    for (final edge in edges.reversed) {
      if (!selectedEdgeIds.contains(edge.id)) continue;
      final geom = ConnectorRouter.resolvedGeometry(edge, nodeMap);
      if (geom == null) continue;
      final points = geom.logicalPoints;

      if ((worldPoint - geom.logicalStart).distance <= hitRadius ||
          (geom.sourceClipped &&
              (worldPoint - geom.clippedStart).distance <= hitRadius)) {
        return ConnectorControlHit(
          edgeId: edge.id,
          kind: ConnectorControlKind.sourceEndpoint,
        );
      }
      if ((worldPoint - geom.logicalEnd).distance <= hitRadius ||
          (geom.targetClipped &&
              (worldPoint - geom.clippedEnd).distance <= hitRadius)) {
        return ConnectorControlHit(
          edgeId: edge.id,
          kind: ConnectorControlKind.targetEndpoint,
        );
      }

      final labelHandle = ConnectorRouter.labelHandlePointForEdge(
        edge,
        nodeMap,
      );
      if (labelHandle != null &&
          (worldPoint - labelHandle).distance <= hitRadius) {
        return ConnectorControlHit(
          edgeId: edge.id,
          kind: ConnectorControlKind.label,
        );
      }

      final labelBounds = ConnectorRouter.labelBoundsForEdge(edge, nodeMap);
      if (labelBounds != null &&
          labelBounds.inflate(hitRadius).contains(worldPoint)) {
        return ConnectorControlHit(
          edgeId: edge.id,
          kind: ConnectorControlKind.label,
        );
      }

      for (var index = 1; index < points.length - 1; index++) {
        if ((worldPoint - points[index]).distance <= hitRadius) {
          return ConnectorControlHit(
            edgeId: edge.id,
            kind: ConnectorControlKind.waypoint,
            waypointIndex: index - 1,
          );
        }
      }

      if (edge.waypoints.isEmpty &&
          (edge.routing == ConnectorRouting.straight ||
              edge.routing == ConnectorRouting.curved)) {
        final midpoint = ConnectorRouter.pointOnPath(geom.clippedPath, 0.5);
        if (midpoint != null && (worldPoint - midpoint).distance <= hitRadius) {
          return ConnectorControlHit(
            edgeId: edge.id,
            kind: ConnectorControlKind.midpoint,
          );
        }
      }

      if (edge.routing != ConnectorRouting.orthogonal) continue;
      for (var index = 0; index < points.length - 1; index++) {
        final distance = _distanceToSegment(
          worldPoint,
          points[index],
          points[index + 1],
        );
        if (distance <= hitRadius) {
          return ConnectorControlHit(
            edgeId: edge.id,
            kind: ConnectorControlKind.segment,
            segmentIndex: index,
          );
        }
      }
    }
    return null;
  }

  static double _distanceToSegment(Offset point, Offset start, Offset end) {
    final segment = end - start;
    final lengthSquared = segment.dx * segment.dx + segment.dy * segment.dy;
    if (lengthSquared == 0) return (point - start).distance;
    final projection =
        ((point - start).dx * segment.dx + (point - start).dy * segment.dy) /
        lengthSquared;
    final t = projection.clamp(0.0, 1.0);
    final closest = Offset(
      start.dx + segment.dx * t,
      start.dy + segment.dy * t,
    );
    return (point - closest).distance;
  }

  static bool _isLineLabelHit(
    CanvasNode node,
    ShapePayload payload,
    Offset worldPoint,
    double hitRadius,
  ) {
    final projection = CanvasNodeHitGeometry.projectToPath(node, worldPoint);
    if (projection == null) return false;
    final labelPainter = TextPainter(
      text: TextSpan(
        text: payload.label,
        style: TextStyle(
          fontSize: payload.labelFontSize,
          fontWeight: FontWeight.w600,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final labelDistance = payload.labelPosition * projection.pathLength;
    return (projection.distanceAlong - labelDistance).abs() <=
            labelPainter.width / 2 + hitRadius &&
        (projection.signedNormalDistance - payload.labelOffset).abs() <=
            labelPainter.height / 2 + hitRadius;
  }

  static List<CanvasNode> hitTestMarquee(
    List<CanvasNode> nodes,
    Rect worldRect,
  ) {
    return nodes.where((node) {
      if (!node.visible || node.locked) return false;
      return CanvasNodeHitGeometry.visualWorldBounds(node).overlaps(worldRect);
    }).toList();
  }

  /// Returns all visible [CanvasEdge]s whose rendered curve/segments or label
  /// intersect or lie inside [worldRect].
  static List<CanvasEdge> hitTestMarqueeEdges(
    List<CanvasEdge> edges,
    Map<String, CanvasNode> nodeMap,
    Rect worldRect,
  ) {
    final normalizedRect = Rect.fromLTRB(
      min(worldRect.left, worldRect.right),
      min(worldRect.top, worldRect.bottom),
      max(worldRect.left, worldRect.right),
      max(worldRect.top, worldRect.bottom),
    );
    final minExtent = min(normalizedRect.width, normalizedRect.height);
    final sampleStep = minExtent > 0
        ? min(6.0, max(1.0, minExtent * 0.5))
        : 4.0;
    final hits = <CanvasEdge>[];

    for (final edge in edges) {
      final source = edge.sourceNodeId == null
          ? null
          : nodeMap[edge.sourceNodeId];
      final target = edge.targetNodeId == null
          ? null
          : nodeMap[edge.targetNodeId];
      if (source != null && !source.visible) continue;
      if (target != null && !target.visible) continue;

      final labelBounds = ConnectorRouter.labelBoundsForEdge(edge, nodeMap);
      if (labelBounds != null && labelBounds.overlaps(normalizedRect)) {
        hits.add(edge);
        continue;
      }

      final path = ConnectorRouter.clippedPathForEdge(edge, nodeMap);
      if (path == null) continue;
      if (!path.getBounds().inflate(1.0).overlaps(normalizedRect)) {
        continue;
      }

      var matched = false;
      for (final metric in path.computeMetrics()) {
        final length = metric.length;
        for (double d = 0; d <= length; d += sampleStep) {
          final tangent = metric.getTangentForOffset(d);
          if (tangent != null && normalizedRect.contains(tangent.position)) {
            matched = true;
            break;
          }
        }
        if (!matched) {
          final endTangent = metric.getTangentForOffset(length);
          if (endTangent != null &&
              normalizedRect.contains(endTangent.position)) {
            matched = true;
          }
        }
        if (matched) break;
      }
      if (matched) {
        hits.add(edge);
      }
    }
    return hits;
  }

  /// Multi-subpath hit-test for a [NodeType.vectorPath] node's Bezier handles
  /// and anchor points. Handles are prioritized over anchors when offset.
  static VectorControlHit? hitTestVectorControl(
    CanvasNode node,
    Offset worldPoint, {
    double zoom = 1.0,
    double hitRadiusPx = 8.0,
  }) {
    if (node.type != NodeType.vectorPath ||
        node.payload is! VectorPathPayload ||
        !node.visible ||
        node.locked) {
      return null;
    }
    final safeZoom = zoom.isFinite && zoom > 0 ? zoom : 1.0;
    final hitRadius = hitRadiusPx / safeZoom;
    final localPoint = CanvasNodeHitGeometry.toLocal(node, worldPoint);
    final vp = node.payload as VectorPathPayload;
    final contours = vp.allSubpaths;

    VectorControlHit? bestHandle;
    var bestHandleDist = double.infinity;

    for (var s = 0; s < contours.length; s++) {
      final contour = contours[s];
      for (var p = 0; p < contour.length; p++) {
        final bp = contour[p];
        if (bp.handleOut != Offset.zero) {
          final dist = (localPoint - (bp.point + bp.handleOut)).distance;
          if (dist <= hitRadius && dist < bestHandleDist) {
            bestHandleDist = dist;
            bestHandle = (
              subpathIndex: s,
              pointIndex: p,
              handleKind: ResizeHandle.vectorHandleOut,
            );
          }
        }
        if (bp.handleIn != Offset.zero) {
          final dist = (localPoint - (bp.point + bp.handleIn)).distance;
          if (dist <= hitRadius && dist < bestHandleDist) {
            bestHandleDist = dist;
            bestHandle = (
              subpathIndex: s,
              pointIndex: p,
              handleKind: ResizeHandle.vectorHandleIn,
            );
          }
        }
      }
    }
    if (bestHandle != null) return bestHandle;

    VectorControlHit? bestAnchor;
    var bestAnchorDist = double.infinity;
    for (var s = 0; s < contours.length; s++) {
      final contour = contours[s];
      for (var p = 0; p < contour.length; p++) {
        final dist = (localPoint - contour[p].point).distance;
        if (dist <= hitRadius && dist < bestAnchorDist) {
          bestAnchorDist = dist;
          bestAnchor = (
            subpathIndex: s,
            pointIndex: p,
            handleKind: ResizeHandle.vectorAnchor,
          );
        }
      }
    }
    return bestAnchor;
  }

  static (String, ResizeHandle)? hitTestHandle(
    List<CanvasNode> nodes,
    Set<String> selectedIds,
    Offset worldPoint,
    double zoom, {
    bool Function(
      CanvasNode node,
      Offset worldPoint,
      Map<String, CanvasNode> nodesById,
    )?
    additionalHitTest,
  }) {
    if (selectedIds.isEmpty) return null;
    final hitRadius = 8.0 / zoom;
    final nodesById = {for (final node in nodes) node.id: node};

    for (final id in selectedIds) {
      final match = nodes
          .where(
            (n) => n.id == id && n.visible && !n.locked && !n.isPinnedFileCard,
          )
          .toList();
      if (match.isEmpty) continue;
      final node = match.first;

      if (node.type == NodeType.text &&
          node.payload is TextPayload &&
          (node.payload as TextPayload).textPathNodeId != null &&
          (additionalHitTest?.call(node, worldPoint, nodesById) ?? false)) {
        return (node.id, ResizeHandle.textPathLabel);
      }

      if (selectedIds.length == 1) {
        final rotationHandle = CanvasSelectionGeometry.rotationHandlePosition(
          node,
          zoom: zoom,
        );
        if ((worldPoint - rotationHandle).distance <= hitRadius) {
          return (node.id, ResizeHandle.rotation);
        }
      }

      if (node.type == NodeType.vectorPath &&
          node.payload is VectorPathPayload) {
        for (final linkedTextNode in nodes) {
          if (linkedTextNode.type != NodeType.text ||
              !linkedTextNode.visible ||
              linkedTextNode.locked ||
              linkedTextNode.payload is! TextPayload ||
              (linkedTextNode.payload as TextPayload).textPathNodeId !=
                  node.id) {
            continue;
          }
          if (additionalHitTest?.call(linkedTextNode, worldPoint, nodesById) ??
              false) {
            return (linkedTextNode.id, ResizeHandle.textPathLabel);
          }
        }

        final vectorHit = hitTestVectorControl(node, worldPoint, zoom: zoom);
        if (vectorHit != null) {
          return (node.id, vectorHit.handleKind);
        }
        // Fallback to bounding box handles if not hitting points directly
      }

      if (node.type == NodeType.drawing && node.payload is DrawingPayload) {
        final dp = node.payload as DrawingPayload;
        if (dp.points.isNotEmpty) {
          final start = Offset(
            node.x + dp.points.first.dx,
            node.y + dp.points.first.dy,
          );
          final end = Offset(
            node.x + dp.points.last.dx,
            node.y + dp.points.last.dy,
          );
          if ((worldPoint - start).distance <= hitRadius) {
            return (node.id, ResizeHandle.startPoint);
          }
          if ((worldPoint - end).distance <= hitRadius) {
            return (node.id, ResizeHandle.endPoint);
          }
          for (final idx in dp.controlPointIndices) {
            if (idx >= 0 && idx < dp.points.length) {
              final pt = Offset(
                node.x + dp.points[idx].dx,
                node.y + dp.points[idx].dy,
              );
              if ((worldPoint - pt).distance <= hitRadius) {
                return (node.id, ResizeHandle.drawingPoint);
              }
            }
          }
        }
        continue;
      }

      if (node.type == NodeType.line || node.type == NodeType.arrow) {
        final p = node.payload is ShapePayload
            ? node.payload as ShapePayload
            : null;
        final sx = p != null ? p.startXRatio : 0.0;
        final sy = p != null ? p.startYRatio : 0.0;
        final ex = p != null ? p.endXRatio : 1.0;
        final ey = p != null ? p.endYRatio : 1.0;
        final start = CanvasNodeHitGeometry.toWorld(
          node,
          Offset(sx * node.width, sy * node.height),
        );
        final end = CanvasNodeHitGeometry.toWorld(
          node,
          Offset(ex * node.width, ey * node.height),
        );
        if ((worldPoint - start).distance <= hitRadius) {
          return (node.id, ResizeHandle.startPoint);
        }
        if ((worldPoint - end).distance <= hitRadius) {
          return (node.id, ResizeHandle.endPoint);
        }
        final labelHandle = CanvasNodeHitGeometry.lineLabelHandlePosition(node);
        if (labelHandle != null &&
            (worldPoint - labelHandle).distance <= hitRadius) {
          return (node.id, ResizeHandle.lineLabel);
        }
        if (p?.lineRouting == LineRouting.orthogonal) {
          if (CanvasNodeHitGeometry.orthogonalSegmentHandleIndex(
                node,
                worldPoint,
                tolerance: hitRadius,
              ) !=
              null) {
            return (node.id, ResizeHandle.curveControl);
          }
        } else {
          final midHandlePt =
              CanvasNodeHitGeometry.curveMidpointHandle(node) ??
              CanvasNodeHitGeometry.pointOnPath(node, 0.5) ??
              Offset((start.dx + end.dx) / 2, (start.dy + end.dy) / 2);
          if ((worldPoint - midHandlePt).distance <= hitRadius) {
            return (node.id, ResizeHandle.curveControl);
          }
        }
        if (p != null &&
            p.label.isNotEmpty &&
            _isLineLabelHit(node, p, worldPoint, hitRadius)) {
          return (node.id, ResizeHandle.lineLabel);
        }
        continue;
      }

      final localPoint = CanvasNodeHitGeometry.toLocal(node, worldPoint);
      final localRect = CanvasNodeHitGeometry.shapeSelectionLocalBounds(node);

      final handles = <ResizeHandle, Offset>{
        ResizeHandle.topLeft: localRect.topLeft,
        ResizeHandle.topRight: localRect.topRight,
        ResizeHandle.bottomRight: localRect.bottomRight,
        ResizeHandle.bottomLeft: localRect.bottomLeft,
      };

      final shapePayload = node.payload is ShapePayload
          ? node.payload as ShapePayload
          : null;
      final diagramDefinition = shapePayload == null
          ? null
          : DiagramShapeCatalog.resolve(
              shapePayload.diagramShapeId ?? 'rectangle',
            );
      final cornerHandle = diagramDefinition?.cornerRadiusHandlePosition(
        Size(node.width, node.height),
        shapePayload?.cornerRadius ?? 0.0,
      );
      if (cornerHandle != null) {
        handles[ResizeHandle.cornerRadius] = cornerHandle;
      }

      if (node.type == NodeType.ellipse && node.payload is ShapePayload) {
        final payload = node.payload as ShapePayload;
        final center = localRect.center;
        Offset polar(double angle, double ratio) {
          final radians = (angle - 90.0) * pi / 180.0;
          return Offset(
            center.dx + cos(radians) * localRect.width / 2 * ratio,
            center.dy + sin(radians) * localRect.height / 2 * ratio,
          );
        }

        handles[ResizeHandle.arcStart] = polar(payload.startAngle, 1.0);
        handles[ResizeHandle.arcSweep] = polar(
          payload.startAngle + payload.sweepAngle,
          1.0,
        );
        handles[ResizeHandle.innerRadius] = polar(
          payload.startAngle + payload.sweepAngle / 2,
          payload.innerRadiusRatio,
        );
      } else if (node.type == NodeType.parallelogram &&
          node.payload is ShapePayload) {
        final payload = node.payload as ShapePayload;
        final skewOffset = (payload.skewRatio * node.width).clamp(
          -node.width * 0.48,
          node.width * 0.48,
        );
        final baseTopLeftX = skewOffset >= 0 ? skewOffset : 0.0;
        handles[ResizeHandle.skewHandle] = Offset(baseTopLeftX, 0);
      }

      for (final entry in handles.entries) {
        if ((localPoint - entry.value).distance <= hitRadius) {
          return (node.id, entry.key);
        }
      }

      // Full-length border edge hit-testing (top, bottom, left, right) so users
      // can resize directly from any point along the selection outline without
      // midpoint dots. Pick the closest matching edge for small nodes.
      ResizeHandle? closestEdgeHandle;
      double closestEdgeDistance = hitRadius;
      if (localPoint.dx >= localRect.left && localPoint.dx <= localRect.right) {
        final topDist = (localPoint.dy - localRect.top).abs();
        if (topDist <= closestEdgeDistance) {
          closestEdgeDistance = topDist;
          closestEdgeHandle = ResizeHandle.topCenter;
        }
        final bottomDist = (localPoint.dy - localRect.bottom).abs();
        if (bottomDist <= closestEdgeDistance) {
          closestEdgeDistance = bottomDist;
          closestEdgeHandle = ResizeHandle.bottomCenter;
        }
      }
      if (localPoint.dy >= localRect.top && localPoint.dy <= localRect.bottom) {
        final leftDist = (localPoint.dx - localRect.left).abs();
        if (leftDist <= closestEdgeDistance) {
          closestEdgeDistance = leftDist;
          closestEdgeHandle = ResizeHandle.centerLeft;
        }
        final rightDist = (localPoint.dx - localRect.right).abs();
        if (rightDist <= closestEdgeDistance) {
          closestEdgeDistance = rightDist;
          closestEdgeHandle = ResizeHandle.centerRight;
        }
      }
      if (closestEdgeHandle != null) {
        return (node.id, closestEdgeHandle);
      }
    }
    return null;
  }

  /// Resolves the appropriate mouse cursor for [handle], accounting for
  /// [rotationRadians] so directional resize cursors align with rotated nodes.
  static MouseCursor cursorForResizeHandle(
    ResizeHandle handle, {
    double rotationRadians = 0.0,
    bool dragging = false,
  }) {
    final double? baseAngle = switch (handle) {
      ResizeHandle.centerLeft ||
      ResizeHandle.centerRight ||
      ResizeHandle.stackiFrameGrip ||
      ResizeHandle.clipEllipseX => 0.0,
      ResizeHandle.clipEllipseY => pi / 2,
      ResizeHandle.topLeft || ResizeHandle.bottomRight => pi / 4,
      ResizeHandle.topCenter || ResizeHandle.bottomCenter => pi / 2,
      ResizeHandle.topRight || ResizeHandle.bottomLeft => 3 * pi / 4,
      _ => null,
    };
    if (baseAngle != null) {
      final safeRotation = rotationRadians.isFinite ? rotationRadians : 0.0;
      final normalized = ((baseAngle + safeRotation) % pi + pi) % pi;
      final sector = ((normalized / (pi / 4)).round()) % 4;
      return switch (sector) {
        0 => SystemMouseCursors.resizeLeftRight,
        1 => SystemMouseCursors.resizeUpLeftDownRight,
        2 => SystemMouseCursors.resizeUpDown,
        _ => SystemMouseCursors.resizeUpRightDownLeft,
      };
    }
    return dragging ? SystemMouseCursors.grabbing : SystemMouseCursors.grab;
  }
}
