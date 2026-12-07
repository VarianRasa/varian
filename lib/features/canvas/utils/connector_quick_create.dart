import 'dart:math' as math;
import 'dart:ui';

import 'package:uuid/uuid.dart';

import '../../../domain/models/connector_edge.dart';
import '../../../domain/models/node.dart';
import '../../../domain/models/node_payload.dart';
import '../domain/canvas_node_hit_geometry.dart';

class QuickCreateHandle {
  final AnchorPosition anchor;
  final Offset worldCenter;

  const QuickCreateHandle({required this.anchor, required this.worldCenter});

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is QuickCreateHandle &&
        other.anchor == anchor &&
        other.worldCenter == worldCenter;
  }

  @override
  int get hashCode => Object.hash(anchor, worldCenter);
}

class ConnectorQuickCreateEngine {
  const ConnectorQuickCreateEngine._();

  static const Set<NodeType> _supportedTypes = {
    NodeType.rectangle,
    NodeType.ellipse,
    NodeType.diamond,
    NodeType.cylinder,
    NodeType.parallelogram,
    NodeType.stickyNote,
    NodeType.mindMapNode,
  };

  static bool supportsQuickCreate(CanvasNode node) {
    return _supportedTypes.contains(node.type);
  }

  static AnchorPosition oppositeAnchor(AnchorPosition anchor) {
    return switch (anchor) {
      AnchorPosition.top => AnchorPosition.bottom,
      AnchorPosition.right => AnchorPosition.left,
      AnchorPosition.bottom => AnchorPosition.top,
      AnchorPosition.left => AnchorPosition.right,
    };
  }

  static List<QuickCreateHandle> handlesForNode(
    CanvasNode node, {
    double offset = 28.0,
  }) {
    final bounds = CanvasNodeHitGeometry.shapeSelectionLocalBounds(node);
    final cx = node.x + node.width / 2.0;
    final cy = node.y + node.height / 2.0;
    final boundsCenterX = node.x + bounds.center.dx;
    final boundsCenterY = node.y + bounds.center.dy;

    final rawPoints = <(AnchorPosition, Offset)>[
      (AnchorPosition.top, Offset(boundsCenterX, node.y + bounds.top - offset)),
      (
        AnchorPosition.right,
        Offset(node.x + bounds.right + offset, boundsCenterY),
      ),
      (
        AnchorPosition.bottom,
        Offset(boundsCenterX, node.y + bounds.bottom + offset),
      ),
      (
        AnchorPosition.left,
        Offset(node.x + bounds.left - offset, boundsCenterY),
      ),
    ];

    if (!node.rotation.isFinite || node.rotation == 0.0) {
      return rawPoints
          .map(
            (entry) =>
                QuickCreateHandle(anchor: entry.$1, worldCenter: entry.$2),
          )
          .toList(growable: false);
    }

    final cosR = math.cos(node.rotation);
    final sinR = math.sin(node.rotation);
    return rawPoints
        .map((entry) {
          final dx = entry.$2.dx - cx;
          final dy = entry.$2.dy - cy;
          final rotated = Offset(
            cx + dx * cosR - dy * sinR,
            cy + dx * sinR + dy * cosR,
          );
          return QuickCreateHandle(anchor: entry.$1, worldCenter: rotated);
        })
        .toList(growable: false);
  }

  static AnchorPosition? hitTestHandle(
    CanvasNode node,
    Offset worldPoint, {
    double offset = 28.0,
    double hitRadius = 14.0,
  }) {
    if (!supportsQuickCreate(node)) return null;
    final handles = handlesForNode(node, offset: offset);
    AnchorPosition? bestAnchor;
    double bestDistance = double.infinity;

    for (final handle in handles) {
      final distance = (worldPoint - handle.worldCenter).distance;
      if (distance <= hitRadius && distance < bestDistance) {
        bestDistance = distance;
        bestAnchor = handle.anchor;
      }
    }
    return bestAnchor;
  }

  static ({CanvasNode node, CanvasEdge edge}) buildConnectedNode({
    required CanvasNode source,
    required AnchorPosition direction,
    required int nextZIndex,
    double gap = 80.0,
    String Function()? idGenerator,
  }) {
    final generateId = idGenerator ?? const Uuid().v4;
    final newNodeId = generateId();
    final newEdgeId = generateId();

    final (double nextX, double nextY) = switch (direction) {
      AnchorPosition.right => (source.x + source.width + gap, source.y),
      AnchorPosition.left => (source.x - source.width - gap, source.y),
      AnchorPosition.bottom => (source.x, source.y + source.height + gap),
      AnchorPosition.top => (source.x, source.y - source.height - gap),
    };

    final newNode = CanvasNode(
      id: newNodeId,
      type: source.type,
      x: nextX,
      y: nextY,
      width: source.width,
      height: source.height,
      rotation: source.rotation,
      opacity: source.opacity,
      zIndex: nextZIndex,
      visible: true,
      locked: false,
      layerColor: source.layerColor,
      parentId: source.parentId,
      pageId: source.pageId,
      payload: source.payload.clone(),
    );

    final newEdge = CanvasEdge(
      id: newEdgeId,
      sourceNodeId: source.id,
      sourceAnchor: direction,
      targetNodeId: newNodeId,
      targetAnchor: oppositeAnchor(direction),
      routing: ConnectorRouting.orthogonal,
      parentId: source.parentId,
    );

    return (node: newNode, edge: newEdge);
  }
}
