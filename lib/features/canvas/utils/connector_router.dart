import 'dart:math';
import 'dart:ui' show PathMetric, Tangent;
import 'package:flutter/material.dart';
import '../../../domain/models/connector_edge.dart';
import '../../../domain/models/node.dart';
import '../../../domain/models/node_payload.dart';
import '../domain/canvas_node_hit_geometry.dart';
import '../domain/canvas_selection.dart';
import '../../diagrams/domain/diagram_shape_catalog.dart';

enum ConnectorControlKind {
  sourceEndpoint,
  targetEndpoint,
  waypoint,
  midpoint,
  segment,
  label,
}

typedef ConnectorSnapTarget = ({
  String nodeId,
  AnchorPosition anchor,
  Offset normalizedAnchor,
  Offset snapPoint,
  bool isBorder,
});

typedef ResolvedConnectorGeometry = ({
  Offset logicalStart,
  Offset clippedStart,
  Offset logicalEnd,
  Offset clippedEnd,
  List<Offset> logicalPoints,
  List<Offset> clippedPoints,
  Path clippedPath,
  bool sourceClipped,
  bool targetClipped,
});

class ConnectorControlHit {
  final String edgeId;
  final ConnectorControlKind kind;
  final int? waypointIndex;
  final int? segmentIndex;

  const ConnectorControlHit({
    required this.edgeId,
    required this.kind,
    this.waypointIndex,
    this.segmentIndex,
  });
}

class ConnectorRouter {
  static Offset getAnchorPoint(CanvasNode node, AnchorPosition anchor) =>
      normalizedAnchorWorldPoint(node, anchorToNormalized(anchor));

  static List<({AnchorPosition anchor, Offset normalizedAnchor, Offset point})>
  cardinalPorts(CanvasNode node) {
    return [
      for (final anchor in AnchorPosition.values)
        (
          anchor: anchor,
          normalizedAnchor: anchorToNormalized(anchor),
          point: getAnchorPoint(node, anchor),
        ),
    ];
  }

  static AnchorPosition nearestAnchor(CanvasNode node, Offset point) {
    final anchors = {
      AnchorPosition.top: getAnchorPoint(node, AnchorPosition.top),
      AnchorPosition.right: getAnchorPoint(node, AnchorPosition.right),
      AnchorPosition.bottom: getAnchorPoint(node, AnchorPosition.bottom),
      AnchorPosition.left: getAnchorPoint(node, AnchorPosition.left),
    };
    return anchors.entries
        .reduce(
          (nearest, entry) =>
              (entry.value - point).distance < (nearest.value - point).distance
              ? entry
              : nearest,
        )
        .key;
  }

  static (AnchorPosition, Offset)? nearestAnchorWithin(
    CanvasNode node,
    Offset point, {
    double radius = 24.0,
  }) {
    final anchor = nearestAnchor(node, point);
    final anchorPoint = getAnchorPoint(node, anchor);
    return (anchorPoint - point).distance <= radius
        ? (anchor, anchorPoint)
        : null;
  }

  static Offset anchorToNormalized(AnchorPosition anchor) => switch (anchor) {
    AnchorPosition.top => const Offset(0.5, 0.0),
    AnchorPosition.right => const Offset(1.0, 0.5),
    AnchorPosition.bottom => const Offset(0.5, 1.0),
    AnchorPosition.left => const Offset(0.0, 0.5),
  };

  static Offset normalizedAnchorWorldPoint(
    CanvasNode node,
    Offset normalizedAnchor,
  ) {
    final nx = normalizedAnchor.dx.clamp(0.0, 1.0).toDouble();
    final ny = normalizedAnchor.dy.clamp(0.0, 1.0).toDouble();
    final local = Offset(node.x + node.width * nx, node.y + node.height * ny);
    if (node.rotation == 0) return local;
    final center = node.bounds.center;
    final delta = local - center;
    final c = cos(node.rotation);
    final s = sin(node.rotation);
    return center +
        Offset(delta.dx * c - delta.dy * s, delta.dx * s + delta.dy * c);
  }

  static Offset _worldToUnrotatedLocal(CanvasNode node, Offset worldPoint) {
    if (node.rotation == 0) return worldPoint;
    final center = node.bounds.center;
    final delta = worldPoint - center;
    final c = cos(-node.rotation);
    final s = sin(-node.rotation);
    return center +
        Offset(delta.dx * c - delta.dy * s, delta.dx * s + delta.dy * c);
  }

  static Path nodeWorldShapePath(CanvasNode node) {
    final size = Size(max(1.0, node.width), max(1.0, node.height));
    final payload = node.payload;
    Path localPath;
    if (payload is ShapePayload) {
      final shapeId =
          payload.diagramShapeId ??
          switch (node.type) {
            NodeType.ellipse => 'ellipse',
            NodeType.diamond => 'rhombus',
            NodeType.cylinder => 'cylinder',
            NodeType.parallelogram => 'parallelogram',
            _ => 'rectangle',
          };
      localPath = DiagramShapeCatalog.resolve(
        shapeId,
      ).buildPath(size, cornerRadius: payload.cornerRadius);
    } else if (node.type == NodeType.ellipse) {
      localPath = Path()..addOval(Offset.zero & size);
    } else {
      final radius = switch (payload) {
        FramePayload p => p.cornerRadius,
        ImagePayload p => p.cornerRadius,
        DocumentPayload p => p.cornerRadius,
        ColumnPayload p => p.cornerRadius,
        TablePayload p => p.cornerRadius,
        TodoListPayload p => p.cornerRadius,
        NestedBoardPayload p => p.cornerRadius,
        _ => 8.0,
      };
      localPath = Path()
        ..addRRect(
          RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)),
        );
    }
    var worldPath = localPath.shift(Offset(node.x, node.y));
    if (node.rotation != 0) {
      final center = node.bounds.center;
      final m = Matrix4.identity()
        ..translateByDouble(center.dx, center.dy, 0, 1)
        ..rotateZ(node.rotation)
        ..translateByDouble(-center.dx, -center.dy, 0, 1);
      worldPath = worldPath.transform(m.storage);
    }
    return worldPath;
  }

  static Offset clipToNodeBoundary(
    CanvasNode node,
    Offset interiorPoint,
    Offset towardPoint,
  ) {
    if ((towardPoint - interiorPoint).distanceSquared < 1e-4) {
      return interiorPoint;
    }
    final shapePath = nodeWorldShapePath(node);
    if (shapePath.contains(towardPoint)) {
      return interiorPoint;
    }
    if (!shapePath.contains(interiorPoint)) {
      return interiorPoint;
    }
    var lo = 0.0;
    var hi = 1.0;
    for (var i = 0; i < 16; i++) {
      final mid = (lo + hi) * 0.5;
      final probe = Offset.lerp(interiorPoint, towardPoint, mid)!;
      if (shapePath.contains(probe)) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    return Offset.lerp(interiorPoint, towardPoint, lo)!;
  }

  static ConnectorSnapTarget? findSnapTarget(
    List<CanvasNode> nodes,
    Offset worldPoint, {
    String? excludeNodeId,
    Set<String> excludeNodeIds = const {},
    double zoom = 1.0,
    bool allowEmptyFrameInterior = false,
  }) {
    final safeZoom = zoom.clamp(0.25, 4.0).toDouble();
    final portRadius = 22.0 / safeZoom;
    final borderTolerance = 16.0 / safeZoom;
    final centerSnapThreshold = 12.0 / safeZoom;

    final excluded = <String>{...excludeNodeIds, ?excludeNodeId};
    final nodeMap = {for (final n in nodes) n.id: n};
    final parentIds = CanvasSelectionMath.effectiveParentIds(nodes);
    final orderedReversed = CanvasSelectionMath.paintOrder(nodes).reversed;
    final parentIdsWithChildren = <String>{...parentIds.values};

    bool isSnapCandidate(CanvasNode node) =>
        !node.locked &&
        !excluded.contains(node.id) &&
        node.type != NodeType.line &&
        node.type != NodeType.arrow &&
        CanvasSelectionMath.isVisibleInTree(
          node,
          nodeMap,
          parentIds: parentIds,
        );

    bool isProtectedBodyFrame(CanvasNode node) =>
        node.payload.effectiveStackiStyle.settingsAttributes.tag
            .trim()
            .toLowerCase() ==
        'body';

    ConnectorSnapTarget? bestPort;
    var bestPortDist = portRadius;

    for (final node in orderedReversed) {
      if (!isSnapCandidate(node)) {
        continue;
      }
      final candidate = nearestAnchorWithin(
        node,
        worldPoint,
        radius: portRadius,
      );
      if (candidate != null) {
        final dist = (candidate.$2 - worldPoint).distance;
        if (dist <= bestPortDist) {
          bestPortDist = dist;
          bestPort = (
            nodeId: node.id,
            anchor: candidate.$1,
            normalizedAnchor: anchorToNormalized(candidate.$1),
            snapPoint: candidate.$2,
            isBorder: true,
          );
        }
      }
    }
    if (bestPort != null) return bestPort;

    for (final node in orderedReversed) {
      if (!isSnapCandidate(node)) {
        continue;
      }
      final inflated = node.bounds.inflate(borderTolerance);
      final unrotated = _worldToUnrotatedLocal(node, worldPoint);
      if (!inflated.contains(unrotated)) continue;
      // Attach arrows to frames along their perimeter border while keeping free
      // arrow creation/clicking inside frame interiors unobstructed. When
      // dragging an explicit endpoint handle over an empty standalone frame card,
      // allow dropping onto the frame interior too (never on body root or parent
      // frames containing child cards).
      final isFrameInterior =
          node.type == NodeType.frame &&
          node.bounds.deflate(borderTolerance).contains(unrotated);
      if (isFrameInterior) {
        final allowThisFrameInterior =
            allowEmptyFrameInterior &&
            !isProtectedBodyFrame(node) &&
            !parentIdsWithChildren.contains(node.id);
        if (!allowThisFrameInterior) {
          continue;
        }
      }

      final w = max(1.0, node.width);
      final h = max(1.0, node.height);
      var nx = ((unrotated.dx - node.x) / w).clamp(0.0, 1.0).toDouble();
      var ny = ((unrotated.dy - node.y) / h).clamp(0.0, 1.0).toDouble();

      if ((unrotated.dx - node.bounds.center.dx).abs() <= centerSnapThreshold) {
        nx = 0.5;
      }
      if ((unrotated.dy - node.bounds.center.dy).abs() <= centerSnapThreshold) {
        ny = 0.5;
      }

      final normalized = Offset(nx, ny);
      final anchorPoint = normalizedAnchorWorldPoint(node, normalized);
      final anchor = nearestAnchor(node, anchorPoint);
      final isBorder = !node.bounds
          .deflate(min(8.0, min(w, h) * 0.2))
          .contains(unrotated);

      return (
        nodeId: node.id,
        anchor: anchor,
        normalizedAnchor: normalized,
        snapPoint: anchorPoint,
        isBorder: isBorder,
      );
    }
    return null;
  }

  static Offset? endpointPointForEdge(
    CanvasEdge edge,
    Map<String, CanvasNode> nodeMap, {
    required bool source,
  }) {
    final explicitPoint = source ? edge.sourcePoint : edge.targetPoint;
    if (explicitPoint != null) return explicitPoint;

    final nodeId = source ? edge.sourceNodeId : edge.targetNodeId;
    final node = nodeId == null ? null : nodeMap[nodeId];
    if (node != null) {
      final normalized = source
          ? edge.sourceNormalizedAnchor
          : edge.targetNormalizedAnchor;
      if (normalized != null) {
        return normalizedAnchorWorldPoint(node, normalized);
      }
      return getAnchorPoint(
        node,
        source ? edge.sourceAnchor : edge.targetAnchor,
      );
    }
    return null;
  }

  static ResolvedConnectorGeometry? resolvedGeometry(
    CanvasEdge edge,
    Map<String, CanvasNode> nodeMap,
  ) {
    final logicalPoints = routePointsForEdge(edge, nodeMap);
    if (logicalPoints.length < 2) return null;

    final logicalStart = logicalPoints.first;
    final logicalEnd = logicalPoints.last;
    final source = edge.sourceNodeId == null
        ? null
        : nodeMap[edge.sourceNodeId];
    final target = edge.targetNodeId == null
        ? null
        : nodeMap[edge.targetNodeId];

    var clippedStart = logicalStart;
    var clippedEnd = logicalEnd;
    var sourceClipped = false;
    var targetClipped = false;

    if (source != null && edge.sourcePoint == null) {
      final toward = logicalPoints[1];
      final candidate = clipToNodeBoundary(source, logicalStart, toward);
      if ((candidate - logicalStart).distanceSquared > 0.25) {
        clippedStart = candidate;
        sourceClipped = true;
      }
    }
    if (target != null && edge.targetPoint == null) {
      final toward = logicalPoints[logicalPoints.length - 2];
      final candidate = clipToNodeBoundary(target, logicalEnd, toward);
      if ((candidate - logicalEnd).distanceSquared > 0.25) {
        clippedEnd = candidate;
        targetClipped = true;
      }
    }

    final clippedPoints = <Offset>[
      clippedStart,
      ...logicalPoints.skip(1).take(logicalPoints.length - 2),
      clippedEnd,
    ];
    final clippedPath = routeEdge(
      clippedStart,
      edge.sourceAnchor,
      clippedEnd,
      edge.targetAnchor,
      edge.routing,
      waypoints: edge.waypoints,
    );

    return (
      logicalStart: logicalStart,
      clippedStart: clippedStart,
      logicalEnd: logicalEnd,
      clippedEnd: clippedEnd,
      logicalPoints: logicalPoints,
      clippedPoints: clippedPoints,
      clippedPath: clippedPath,
      sourceClipped: sourceClipped,
      targetClipped: targetClipped,
    );
  }

  static Path? clippedPathForEdge(
    CanvasEdge edge,
    Map<String, CanvasNode> nodeMap,
  ) => resolvedGeometry(edge, nodeMap)?.clippedPath;

  static List<Offset> routePointsForEdge(
    CanvasEdge edge,
    Map<String, CanvasNode> nodeMap,
  ) {
    final start = endpointPointForEdge(edge, nodeMap, source: true);
    final end = endpointPointForEdge(edge, nodeMap, source: false);
    if (start == null || end == null) return const [];
    return _routePoints(
      start,
      edge.sourceAnchor,
      end,
      edge.targetAnchor,
      edge.routing,
      edge.waypoints,
    );
  }

  static Offset? labelPointForEdge(
    CanvasEdge edge,
    Map<String, CanvasNode> nodeMap,
  ) {
    if (edge.label == null || edge.label!.isEmpty) return null;
    final path = pathForEdge(edge, nodeMap);
    final tangent = path == null
        ? null
        : tangentOnPath(path, edge.normalizedLabelPosition);
    if (tangent == null) return null;
    final normal = Offset(-sin(tangent.angle), cos(tangent.angle));
    return tangent.position + normal * edge.labelNormalOffset;
  }

  static Rect? labelBoundsForEdge(
    CanvasEdge edge,
    Map<String, CanvasNode> nodeMap,
  ) {
    final center = labelPointForEdge(edge, nodeMap);
    if (center == null) return null;
    final textPainter = TextPainter(
      text: TextSpan(
        text: edge.label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    return Rect.fromCenter(
      center: center,
      width: textPainter.width + 12,
      height: textPainter.height + 6,
    );
  }

  static Offset? labelHandlePointForEdge(
    CanvasEdge edge,
    Map<String, CanvasNode> nodeMap,
  ) {
    if (edge.label == null || edge.label!.isEmpty) return null;
    final path = pathForEdge(edge, nodeMap);
    final metric = path == null ? null : _longestMetric(path);
    if (metric == null || metric.length <= 0) return null;

    final textPainter = TextPainter(
      text: TextSpan(
        text: edge.label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final centerDistance = edge.normalizedLabelPosition * metric.length;
    final handleDistance = (centerDistance - textPainter.width / 2 - 8.0)
        .clamp(0.0, metric.length)
        .toDouble();
    final tangent = metric.getTangentForOffset(handleDistance);
    if (tangent == null) return null;
    final normal = Offset(-sin(tangent.angle), cos(tangent.angle));
    return tangent.position + normal * edge.labelNormalOffset;
  }

  static Path? pathForEdge(CanvasEdge edge, Map<String, CanvasNode> nodeMap) {
    final start = endpointPointForEdge(edge, nodeMap, source: true);
    final end = endpointPointForEdge(edge, nodeMap, source: false);
    if (start == null || end == null) return null;
    return routeEdge(
      start,
      edge.sourceAnchor,
      end,
      edge.targetAnchor,
      edge.routing,
      waypoints: edge.waypoints,
    );
  }

  static Offset? pointOnPath(Path path, double fraction) {
    final metric = _longestMetric(path);
    if (metric == null || metric.length <= 0) return null;
    final safeFraction = _clampRouteFraction(fraction);
    return metric.getTangentForOffset(metric.length * safeFraction)?.position;
  }

  static double labelPositionForEdgePoint(
    CanvasEdge edge,
    Map<String, CanvasNode> nodeMap,
    Offset point,
  ) {
    final projection = projectPointToEdgePath(edge, nodeMap, point);
    if (projection == null || projection.pathLength <= 0) {
      return edge.normalizedLabelPosition;
    }
    return (projection.distanceAlong / projection.pathLength)
        .clamp(0.0, 1.0)
        .toDouble();
  }

  static ({
    double distanceAlong,
    double pathLength,
    double signedNormalDistance,
  })?
  projectPointToEdgePath(
    CanvasEdge edge,
    Map<String, CanvasNode> nodeMap,
    Offset point,
  ) {
    final path = pathForEdge(edge, nodeMap);
    final metric = path == null ? null : _longestMetric(path);
    if (metric == null || metric.length <= 0) {
      return null;
    }

    final sampleCount = max(1, (metric.length / 3.0).ceil());
    final sampleStep = metric.length / sampleCount;
    final first = metric.getTangentForOffset(0)?.position;
    if (first == null) return null;

    var previous = first;
    var closest = first;
    var closestDistanceSquared = double.infinity;
    var closestDistanceAlong = 0.0;
    for (var index = 1; index <= sampleCount; index++) {
      final currentDistance = sampleStep * index;
      final current = metric.getTangentForOffset(currentDistance)?.position;
      if (current == null) continue;
      final segment = current - previous;
      final lengthSquared = segment.distanceSquared;
      final t = lengthSquared <= 0
          ? 0.0
          : (((point - previous).dx * segment.dx +
                        (point - previous).dy * segment.dy) /
                    lengthSquared)
                .clamp(0.0, 1.0)
                .toDouble();
      final projected = previous + segment * t;
      final distanceSquared = (point - projected).distanceSquared;
      if (distanceSquared < closestDistanceSquared) {
        closestDistanceSquared = distanceSquared;
        closest = projected;
        closestDistanceAlong = currentDistance - sampleStep + sampleStep * t;
      }
      previous = current;
    }

    final tangent = metric.getTangentForOffset(closestDistanceAlong);
    final normal = tangent == null
        ? Offset.zero
        : Offset(-sin(tangent.angle), cos(tangent.angle));
    final signedNormalDistance =
        (point - closest).dx * normal.dx + (point - closest).dy * normal.dy;
    return (
      distanceAlong: closestDistanceAlong,
      pathLength: metric.length,
      signedNormalDistance: signedNormalDistance,
    );
  }

  static Tangent? tangentOnPath(Path path, double fraction) {
    final metric = _longestMetric(path);
    if (metric == null || metric.length <= 0) return null;
    return metric.getTangentForOffset(
      metric.length * _clampRouteFraction(fraction),
    );
  }

  static PathMetric? _longestMetric(Path path) {
    PathMetric? longest;
    for (final metric in path.computeMetrics()) {
      if (longest == null || metric.length > longest.length) longest = metric;
    }
    return longest;
  }

  static Path routeEdge(
    Offset start,
    AnchorPosition startAnchor,
    Offset end,
    AnchorPosition endAnchor,
    ConnectorRouting routing, {
    List<Offset> waypoints = const [],
  }) {
    final path = Path();
    path.moveTo(start.dx, start.dy);

    if (routing == ConnectorRouting.curved && waypoints.isEmpty) {
      final double dx = (end.dx - start.dx).abs() * 0.5;
      final double dy = (end.dy - start.dy).abs() * 0.5;
      final cp1 = _controlPoint(start, startAnchor, max(dx, 30), max(dy, 30));
      final cp2 = _controlPoint(end, endAnchor, max(dx, 30), max(dy, 30));
      path.cubicTo(cp1.dx, cp1.dy, cp2.dx, cp2.dy, end.dx, end.dy);
      return path;
    }

    final points = _routePoints(
      start,
      startAnchor,
      end,
      endAnchor,
      routing,
      waypoints,
    );
    if (routing == ConnectorRouting.curved && points.length >= 3) {
      addCatmullRomCurve(path, points);
      return path;
    }
    for (final point in points.skip(1)) {
      path.lineTo(point.dx, point.dy);
    }
    return path;
  }

  /// Appends a smooth Catmull-Rom spline passing through every point in
  /// [points] using uniform 1/6 cubic Bezier control handles.
  static void addCatmullRomCurve(
    Path path,
    List<Offset> points, {
    bool moveToFirst = false,
  }) {
    if (points.length < 2) return;
    if (moveToFirst) {
      path.moveTo(points.first.dx, points.first.dy);
    }
    if (points.length == 2) {
      path.lineTo(points[1].dx, points[1].dy);
      return;
    }
    for (var i = 0; i < points.length - 1; i++) {
      final p0 = i == 0 ? points[0] : points[i - 1];
      final p1 = points[i];
      final p2 = points[i + 1];
      final p3 = i + 2 < points.length ? points[i + 2] : points[i + 1];
      final cp1 = p1 + (p2 - p0) / 6.0;
      final cp2 = p2 - (p3 - p1) / 6.0;
      path.cubicTo(cp1.dx, cp1.dy, cp2.dx, cp2.dy, p2.dx, p2.dy);
    }
  }

  /// Returns the outward endpoint angle (in radians) at the start or end of
  /// [path], falling back to [fallback] if the path has zero length.
  static double endpointAngle(
    Path path, {
    required bool isStart,
    double fallback = 0.0,
  }) {
    final metrics = path.computeMetrics().toList();
    if (metrics.isEmpty) return fallback;
    final metric = isStart ? metrics.first : metrics.last;
    if (metric.length <= 0.001) return fallback;
    final tangent = metric.getTangentForOffset(isStart ? 0.0 : metric.length);
    if (tangent == null || tangent.vector.distance == 0) return fallback;
    final vec = isStart ? -tangent.vector : tangent.vector;
    return atan2(vec.dy, vec.dx);
  }

  static Offset pointAtRouteFraction(List<Offset> route, double fraction) {
    if (route.isEmpty) return Offset.zero;
    if (route.length == 1) return route.first;

    final totalLength = _routeLength(route);
    if (totalLength <= 0) return route.first;

    var remaining = totalLength * _clampRouteFraction(fraction);
    for (var index = 0; index < route.length - 1; index++) {
      final start = route[index];
      final end = route[index + 1];
      final segmentLength = (end - start).distance;
      if (segmentLength <= 0) continue;
      if (remaining <= segmentLength) {
        final ratio = remaining / segmentLength;
        return Offset.lerp(start, end, ratio)!;
      }
      remaining -= segmentLength;
    }
    return route.last;
  }

  static double routeFractionForPoint(List<Offset> route, Offset point) {
    if (route.length < 2 || !point.dx.isFinite || !point.dy.isFinite) {
      return 0.0;
    }

    final totalLength = _routeLength(route);
    if (totalLength <= 0) return 0.0;

    var distanceBefore = 0.0;
    var bestDistance = double.infinity;
    var bestDistanceAlongRoute = 0.0;
    for (var index = 0; index < route.length - 1; index++) {
      final start = route[index];
      final end = route[index + 1];
      final segment = end - start;
      final lengthSquared = segment.dx * segment.dx + segment.dy * segment.dy;
      if (lengthSquared <= 0) continue;

      final segmentLength = sqrt(lengthSquared);
      final projection =
          (((point - start).dx * segment.dx + (point - start).dy * segment.dy) /
                  lengthSquared)
              .clamp(0.0, 1.0)
              .toDouble();
      final projected = Offset.lerp(start, end, projection)!;
      final distance = (point - projected).distance;
      if (distance < bestDistance) {
        bestDistance = distance;
        bestDistanceAlongRoute = distanceBefore + segmentLength * projection;
      }
      distanceBefore += segmentLength;
    }

    return (bestDistanceAlongRoute / totalLength).clamp(0.0, 1.0).toDouble();
  }

  static double _routeLength(List<Offset> route) {
    var length = 0.0;
    for (var index = 0; index < route.length - 1; index++) {
      length += (route[index + 1] - route[index]).distance;
    }
    return length;
  }

  static double _clampRouteFraction(double fraction) {
    if (!fraction.isFinite) return 0.5;
    return fraction.clamp(0.0, 1.0).toDouble();
  }

  static List<(Offset, Offset)> segmentHandleGuides(
    Offset start,
    Offset end, {
    double length = 20.0,
    double separation = 6.0,
  }) {
    final delta = end - start;
    final segmentLength = delta.distance;
    if (!segmentLength.isFinite || segmentLength <= 0) return const [];
    if (!length.isFinite || length <= 0) return const [];
    if (!separation.isFinite || separation < 0) return const [];

    final direction = Offset(
      delta.dx / segmentLength,
      delta.dy / segmentLength,
    );
    final normal = Offset(-direction.dy, direction.dx);
    final center = Offset.lerp(start, end, 0.5)!;
    final halfLength = min(length / 2, segmentLength / 4);
    final halfLine = direction * halfLength;
    final offset = normal * (separation / 2);

    return [
      (center - halfLine + offset, center + halfLine + offset),
      (center - halfLine - offset, center + halfLine - offset),
    ];
  }

  static bool isRightAngle(
    Offset previous,
    Offset corner,
    Offset next, {
    double toleranceDegrees = 8.0,
    double minSegmentLength = 1.0,
  }) {
    if (!toleranceDegrees.isFinite ||
        toleranceDegrees < 0 ||
        !minSegmentLength.isFinite ||
        minSegmentLength <= 0) {
      return false;
    }

    final incoming = previous - corner;
    final outgoing = next - corner;
    final incomingLength = incoming.distance;
    final outgoingLength = outgoing.distance;
    if (!incomingLength.isFinite ||
        !outgoingLength.isFinite ||
        incomingLength < minSegmentLength ||
        outgoingLength < minSegmentLength) {
      return false;
    }

    final cosine =
        (incoming.dx * outgoing.dx + incoming.dy * outgoing.dy) /
        (incomingLength * outgoingLength);
    final tolerance = toleranceDegrees.clamp(0.0, 89.9).toDouble() * pi / 180.0;
    return cosine.abs() <= sin(tolerance);
  }

  static List<(Offset, Offset, Offset)> rightAngleCorners(
    List<Offset> route, {
    double toleranceDegrees = 8.0,
    double minSegmentLength = 8.0,
  }) {
    if (route.length < 3) return const [];

    final corners = <(Offset, Offset, Offset)>[];
    for (var index = 1; index < route.length - 1; index++) {
      final previous = route[index - 1];
      final corner = route[index];
      final next = route[index + 1];
      if (isRightAngle(
        previous,
        corner,
        next,
        toleranceDegrees: toleranceDegrees,
        minSegmentLength: minSegmentLength,
      )) {
        corners.add((previous, corner, next));
      }
    }
    return corners;
  }

  static Offset? snapCornerToRightAngle(
    Offset previous,
    Offset corner,
    Offset next, {
    double tolerance = 12.0,
    double minSegmentLength = 1.0,
  }) {
    if (!tolerance.isFinite ||
        tolerance < 0 ||
        !minSegmentLength.isFinite ||
        minSegmentLength <= 0) {
      return null;
    }

    final candidates = [
      Offset(previous.dx, next.dy),
      Offset(next.dx, previous.dy),
    ];
    Offset? closest;
    var closestDistance = double.infinity;
    for (final candidate in candidates) {
      final distance = (candidate - corner).distance;
      if (distance > tolerance || distance >= closestDistance) continue;
      if (!isRightAngle(
        previous,
        candidate,
        next,
        toleranceDegrees: 0,
        minSegmentLength: minSegmentLength,
      )) {
        continue;
      }
      closest = candidate;
      closestDistance = distance;
    }
    return closest;
  }

  static List<Offset> moveWaypoint(
    CanvasEdge edge,
    Map<String, CanvasNode> nodeMap, {
    required int waypointIndex,
    required Offset point,
  }) {
    final waypoints = edge.waypoints.isEmpty
        ? _generatedWaypoints(edge, nodeMap)
        : List<Offset>.from(edge.waypoints);
    if (waypointIndex < 0 || waypointIndex >= waypoints.length) {
      return waypoints;
    }
    waypoints[waypointIndex] = point;
    return waypoints;
  }

  static List<Offset> moveSegment(
    CanvasEdge edge,
    Map<String, CanvasNode> nodeMap, {
    required int segmentIndex,
    required Offset delta,
  }) {
    final route = routePointsForEdge(edge, nodeMap);
    if (segmentIndex < 0 || segmentIndex >= route.length - 1) {
      return List<Offset>.from(edge.waypoints);
    }

    final start = route[segmentIndex];
    final end = route[segmentIndex + 1];
    final isHorizontal = (end.dx - start.dx).abs() >= (end.dy - start.dy).abs();
    final normalDelta = isHorizontal
        ? Offset(0, delta.dy)
        : Offset(delta.dx, 0);
    final moved = edge.waypoints.isEmpty
        ? _generatedWaypoints(edge, nodeMap)
        : List<Offset>.from(edge.waypoints);

    const firstWaypointRouteIndex = 1;
    for (var routeIndex = 1; routeIndex < route.length - 1; routeIndex++) {
      if (routeIndex != segmentIndex && routeIndex != segmentIndex + 1) {
        continue;
      }
      final waypointIndex = routeIndex - firstWaypointRouteIndex;
      if (waypointIndex >= 0 && waypointIndex < moved.length) {
        moved[waypointIndex] += normalDelta;
      }
    }
    return moved;
  }

  static List<Offset> _routePoints(
    Offset start,
    AnchorPosition startAnchor,
    Offset end,
    AnchorPosition endAnchor,
    ConnectorRouting routing,
    List<Offset> waypoints,
  ) {
    if (waypoints.isNotEmpty || routing != ConnectorRouting.orthogonal) {
      return [start, ...waypoints, end];
    }
    return _orthogonalPoints(start, startAnchor, end, endAnchor);
  }

  static List<Offset> _orthogonalPoints(
    Offset start,
    AnchorPosition startAnchor,
    Offset end,
    AnchorPosition endAnchor,
  ) {
    final verticalAnchors = _isVertical(startAnchor) && _isVertical(endAnchor);
    final horizontalAnchors =
        _isHorizontal(startAnchor) && _isHorizontal(endAnchor);

    if (verticalAnchors) {
      if ((start.dx - end.dx).abs() < 0.1) return [start, end];
      final midY = (start.dy + end.dy) / 2;
      return [start, Offset(start.dx, midY), Offset(end.dx, midY), end];
    }
    if (horizontalAnchors) {
      if ((start.dy - end.dy).abs() < 0.1) return [start, end];
      final midX = (start.dx + end.dx) / 2;
      return [start, Offset(midX, start.dy), Offset(midX, end.dy), end];
    }

    if (_isHorizontal(startAnchor)) {
      return [start, Offset(end.dx, start.dy), end];
    }
    return [start, Offset(start.dx, end.dy), end];
  }

  static List<Offset> _generatedWaypoints(
    CanvasEdge edge,
    Map<String, CanvasNode> nodeMap,
  ) {
    final route = routePointsForEdge(
      edge.copyWith(waypoints: const []),
      nodeMap,
    );
    if (route.length < 3) return [];
    return route.sublist(1, route.length - 1);
  }

  static bool _isVertical(AnchorPosition anchor) =>
      anchor == AnchorPosition.top || anchor == AnchorPosition.bottom;

  static bool _isHorizontal(AnchorPosition anchor) => !_isVertical(anchor);

  static Offset _controlPoint(
    Offset point,
    AnchorPosition anchor,
    double dx,
    double dy,
  ) {
    switch (anchor) {
      case AnchorPosition.top:
        return Offset(point.dx, point.dy - dy);
      case AnchorPosition.right:
        return Offset(point.dx + dx, point.dy);
      case AnchorPosition.bottom:
        return Offset(point.dx, point.dy + dy);
      case AnchorPosition.left:
        return Offset(point.dx - dx, point.dy);
    }
  }

  /// Returns the current world coordinates of [node]'s start or end endpoint
  /// when [node] is a `line` or `arrow` backed by [ShapePayload].
  static Offset? nodeEndpointWorld(CanvasNode node, {required bool isStart}) {
    if (node.type != NodeType.line && node.type != NodeType.arrow) {
      return null;
    }
    final payload = node.payload;
    if (payload is! ShapePayload) return null;
    final rx = isStart ? payload.startXRatio : payload.endXRatio;
    final ry = isStart ? payload.startYRatio : payload.endYRatio;
    return CanvasNodeHitGeometry.toWorld(
      node,
      Offset(rx * node.width, ry * node.height),
    );
  }

  /// Resolves the world attachment coordinate on [targetNode] for a
  /// normalized anchor, clipping interior anchors (such as `(0.5, 0.5)`) to
  /// the perimeter toward [towardPoint] so arrows remain flush with the shape.
  static Offset boundEndpointWorld(
    CanvasNode targetNode,
    Offset normalizedAnchor, {
    Offset? towardPoint,
  }) {
    final anchorPoint = normalizedAnchorWorldPoint(
      targetNode,
      normalizedAnchor,
    );
    final nx = normalizedAnchor.dx.clamp(0.0, 1.0);
    final ny = normalizedAnchor.dy.clamp(0.0, 1.0);
    final isInterior = nx > 0.02 && nx < 0.98 && ny > 0.02 && ny < 0.98;
    if (isInterior && towardPoint != null) {
      return clipToNodeBoundary(targetNode, anchorPoint, towardPoint);
    }
    return anchorPoint;
  }

  /// Recomputes bounding box, normalized endpoint ratios, and optional curve
  /// parameters for a `line` or `arrow` node from [startWorld] and [endWorld].
  static CanvasNode updateArrowNodeEndpoints(
    CanvasNode node, {
    required Offset startWorld,
    required Offset endWorld,
    Offset? preservedCurveMidpointWorld,
    ShapePayload? payloadOverride,
  }) {
    final payload =
        payloadOverride ??
        (node.payload is ShapePayload
            ? node.payload as ShapePayload
            : ShapePayload());
    final minX = min(startWorld.dx, endWorld.dx);
    final minY = min(startWorld.dy, endWorld.dy);
    final rawW = (endWorld.dx - startWorld.dx).abs();
    final rawH = (endWorld.dy - startWorld.dy).abs();
    final width = rawW.clamp(0.01, double.infinity).toDouble();
    final height = rawH.clamp(0.01, double.infinity).toDouble();

    final double sxRatio = (rawW < 0.001)
        ? 0.0
        : (startWorld.dx <= endWorld.dx ? 0.0 : 1.0);
    final double syRatio = (rawH < 0.001)
        ? 0.0
        : (startWorld.dy <= endWorld.dy ? 0.0 : 1.0);
    final double exRatio = (rawW < 0.001)
        ? 1.0
        : (startWorld.dx <= endWorld.dx ? 1.0 : 0.0);
    final double eyRatio = (rawH < 0.001)
        ? 1.0
        : (startWorld.dy <= endWorld.dy ? 1.0 : 0.0);

    var updatedPayload = payload.copyWith(
      startXRatio: sxRatio,
      startYRatio: syRatio,
      endXRatio: exRatio,
      endYRatio: eyRatio,
    );
    if (updatedPayload.lineRouting == LineRouting.curved &&
        preservedCurveMidpointWorld != null) {
      final solved = CanvasNodeHitGeometry.curveParamsForMidpoint(
        startWorld,
        endWorld,
        preservedCurveMidpointWorld,
        maxRatio: 8.0,
      );
      updatedPayload = updatedPayload.copyWith(
        lineRouting: LineRouting.curved,
        curveDepth: solved.curveDepth,
        curveTangentOffset: solved.curveTangentOffset,
      );
    }

    return node.copyWith(
      x: minX,
      y: minY,
      width: width,
      height: height,
      rotation: 0.0,
      payload: updatedPayload,
    );
  }

  /// Synchronizes bound `line` and `arrow` nodes against updated target nodes.
  ///
  /// When [alreadyTranslatedIds] contains a node's id (for example during a
  /// multi-node move), endpoints bound to targets that moved together stay
  /// untouched so the arrow translates rigidly without precision drift.
  static List<CanvasNode> syncBoundArrowNodes(
    List<CanvasNode> nodes, {
    required Set<String> changedTargetIds,
    Set<String> alreadyTranslatedIds = const {},
  }) {
    if (changedTargetIds.isEmpty) return nodes;
    final hasAnyBoundArrow = nodes.any(
      (n) =>
          (n.type == NodeType.line || n.type == NodeType.arrow) &&
          n.payload is ShapePayload &&
          ((n.payload as ShapePayload).startBindingNodeId != null ||
              (n.payload as ShapePayload).endBindingNodeId != null),
    );
    if (!hasAnyBoundArrow) return nodes;

    final nodeMap = {for (final n in nodes) n.id: n};
    var changed = false;
    final result = List<CanvasNode>.generate(nodes.length, (index) {
      final node = nodes[index];
      final synced = syncSingleBoundArrowNode(
        node,
        nodeMap: nodeMap,
        changedTargetIds: changedTargetIds,
        alreadyTranslatedIds: alreadyTranslatedIds,
      );
      if (synced != null) {
        changed = true;
        return synced;
      }
      return node;
    }, growable: false);
    return changed ? result : nodes;
  }

  /// Returns an updated copy of [node] if it is a `line`/`arrow` with at
  /// least one binding in [changedTargetIds] needing synchronization, or null.
  static CanvasNode? syncSingleBoundArrowNode(
    CanvasNode node, {
    required Map<String, CanvasNode> nodeMap,
    required Set<String> changedTargetIds,
    Set<String> alreadyTranslatedIds = const {},
  }) {
    if (node.type != NodeType.line && node.type != NodeType.arrow) {
      return null;
    }
    final payload = node.payload;
    if (payload is! ShapePayload) return null;

    final startTargetId = payload.startBindingNodeId;
    final endTargetId = payload.endBindingNodeId;
    final nodeTranslated = alreadyTranslatedIds.contains(node.id);
    final syncStart =
        startTargetId != null &&
        changedTargetIds.contains(startTargetId) &&
        !nodeTranslated;
    final syncEnd =
        endTargetId != null &&
        changedTargetIds.contains(endTargetId) &&
        !nodeTranslated;
    if (!syncStart && !syncEnd) return null;

    final currentStart = nodeEndpointWorld(node, isStart: true);
    final currentEnd = nodeEndpointWorld(node, isStart: false);
    if (currentStart == null || currentEnd == null) return null;

    final startTarget = startTargetId != null ? nodeMap[startTargetId] : null;
    final endTarget = endTargetId != null ? nodeMap[endTargetId] : null;

    var nextStart = currentStart;
    var nextEnd = currentEnd;
    if (syncEnd && endTarget != null && payload.endBindingAnchor != null) {
      nextEnd = boundEndpointWorld(
        endTarget,
        payload.endBindingAnchor!,
        towardPoint: currentStart,
      );
    }
    if (syncStart &&
        startTarget != null &&
        payload.startBindingAnchor != null) {
      nextStart = boundEndpointWorld(
        startTarget,
        payload.startBindingAnchor!,
        towardPoint: nextEnd,
      );
    }
    if (syncEnd && endTarget != null && payload.endBindingAnchor != null) {
      nextEnd = boundEndpointWorld(
        endTarget,
        payload.endBindingAnchor!,
        towardPoint: nextStart,
      );
    }

    if ((nextStart - currentStart).distanceSquared < 1e-6 &&
        (nextEnd - currentEnd).distanceSquared < 1e-6) {
      return null;
    }
    return updateArrowNodeEndpoints(
      node,
      startWorld: nextStart,
      endWorld: nextEnd,
    );
  }
}
