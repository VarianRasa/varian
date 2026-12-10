import 'dart:math' as math;
import 'dart:ui';

import 'package:uuid/uuid.dart';
import 'package:varian/domain/models/connector_edge.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';

/// Pure layout and tree mutation helpers for native [NodeType.mindMapNode] trees.
abstract final class MindMapLayoutEngine {
  static const Uuid _uuid = Uuid();

  /// Six distinct, high-contrast branch colors cycled across depth-1 branches.
  static const List<Color> branchPalette = [
    Color(0xFF3B82F6), // Blue
    Color(0xFF10B981), // Emerald
    Color(0xFFF59E0B), // Amber
    Color(0xFF8B5CF6), // Violet
    Color(0xFFEC4899), // Pink
    Color(0xFF06B6D4), // Cyan
  ];

  static const double defaultRootWidth = 196.0;
  static const double defaultRootHeight = 58.0;
  static const double defaultChildWidth = 168.0;
  static const double defaultChildHeight = 48.0;
  static const double _defaultHorizontalGap = 72.0;

  /// Creates a new child mind-map node attached to [parent] and its curved
  /// connector edge.
  static ({CanvasNode node, CanvasEdge edge}) createChildNode({
    required CanvasNode parent,
    required List<CanvasNode> existingNodes,
    required int nextZIndex,
    String text = 'New Idea',
    String Function()? idGenerator,
  }) {
    final parentPayload = parent.payload is MindMapNodePayload
        ? parent.payload as MindMapNodePayload
        : MindMapNodePayload();

    final directChildren = existingNodes.where((candidate) {
      if (candidate.type != NodeType.mindMapNode ||
          candidate.payload is! MindMapNodePayload) {
        return false;
      }
      final payload = candidate.payload as MindMapNodePayload;
      return payload.parentMindMapNodeId == parent.id;
    }).toList();

    final depth = parentPayload.depth + 1;
    final isRootParent =
        parentPayload.depth == 0 || parentPayload.side == MindMapSide.root;
    final side = isRootParent
        ? (directChildren.length.isEven ? MindMapSide.right : MindMapSide.left)
        : parentPayload.side;

    final branchColor = depth == 1
        ? branchPalette[directChildren.length % branchPalette.length]
        : parentPayload.branchColor;

    final rootId = parentPayload.rootMindMapNodeId ?? parent.id;
    final generateId = idGenerator ?? _uuid.v4;
    final childId = generateId();
    final edgeId = generateId();

    final childWidth = defaultChildWidth;
    final childHeight = defaultChildHeight;
    final childX = side == MindMapSide.left
        ? parent.x - childWidth - _defaultHorizontalGap
        : parent.x + parent.width + _defaultHorizontalGap;
    final childY = parent.y + (parent.height - childHeight) / 2;

    final childNode = CanvasNode(
      id: childId,
      type: NodeType.mindMapNode,
      x: childX,
      y: childY,
      width: childWidth,
      height: childHeight,
      zIndex: nextZIndex,
      pageId: parent.pageId,
      payload: MindMapNodePayload(
        text: text,
        branchColor: branchColor,
        depth: depth,
        side: side,
        collapsed: false,
        parentMindMapNodeId: parent.id,
        rootMindMapNodeId: rootId,
      ),
    );

    final edge = CanvasEdge(
      id: edgeId,
      sourceNodeId: parent.id,
      sourceAnchor: side == MindMapSide.left
          ? AnchorPosition.left
          : AnchorPosition.right,
      targetNodeId: childId,
      targetAnchor: side == MindMapSide.left
          ? AnchorPosition.right
          : AnchorPosition.left,
      routing: ConnectorRouting.curved,
      strokeColor: branchColor,
      strokeWidth: 2.0,
      endMarker: LineMarker.none,
    );

    return (node: childNode, edge: edge);
  }

  /// Creates a sibling mind-map node next to [selected].
  ///
  /// When [selected] is the root node (no parent), delegates to
  /// [createChildNode] so pressing Enter on the root still adds a branch.
  static ({CanvasNode node, CanvasEdge edge})? createSiblingNode({
    required CanvasNode selected,
    required List<CanvasNode> existingNodes,
    required int nextZIndex,
    String text = 'New Idea',
    String Function()? idGenerator,
  }) {
    if (selected.type != NodeType.mindMapNode ||
        selected.payload is! MindMapNodePayload) {
      return null;
    }

    final selectedPayload = selected.payload as MindMapNodePayload;
    final parentId = selectedPayload.parentMindMapNodeId;
    if (parentId == null) {
      return createChildNode(
        parent: selected,
        existingNodes: existingNodes,
        nextZIndex: nextZIndex,
        text: text,
        idGenerator: idGenerator,
      );
    }

    CanvasNode? parent;
    for (final candidate in existingNodes) {
      if (candidate.id == parentId &&
          candidate.type == NodeType.mindMapNode &&
          candidate.payload is MindMapNodePayload) {
        parent = candidate;
        break;
      }
    }
    if (parent == null) {
      return null;
    }

    return createChildNode(
      parent: parent,
      existingNodes: existingNodes,
      nextZIndex: nextZIndex,
      text: text,
      idGenerator: idGenerator,
    );
  }

  /// Computes non-overlapping balanced left/right coordinates for every visible
  /// node in the mind-map tree rooted at [rootId].
  ///
  /// Descendants of any collapsed node are omitted from the returned map.
  static Map<String, Offset> computeTreeLayout({
    required String rootId,
    required List<CanvasNode> allNodes,
    double horizontalGap = 72.0,
    double verticalGap = 24.0,
  }) {
    final byId = _indexMindMapNodes(allNodes);
    final root = byId[rootId];
    if (root == null) return const {};

    final childrenByParent = _buildChildrenMap(byId);
    final positions = <String, Offset>{root.id: Offset(root.x, root.y)};
    final rootPayload = root.payload as MindMapNodePayload;
    if (rootPayload.collapsed) {
      return positions;
    }

    final visitedForExtent = <String>{root.id};
    final extentCache = <String, double>{};

    double subtreeExtent(CanvasNode node) {
      final cached = extentCache[node.id];
      if (cached != null) return cached;

      final payload = node.payload as MindMapNodePayload;
      if (payload.collapsed) {
        extentCache[node.id] = node.height;
        return node.height;
      }

      final children = (childrenByParent[node.id] ?? const <CanvasNode>[])
          .where((child) => visitedForExtent.add(child.id))
          .toList(growable: false);
      if (children.isEmpty) {
        extentCache[node.id] = node.height;
        return node.height;
      }

      var totalChildrenHeight = 0.0;
      for (final child in children) {
        totalChildrenHeight += subtreeExtent(child);
      }
      totalChildrenHeight += verticalGap * (children.length - 1);
      final extent = math.max(node.height, totalChildrenHeight);
      extentCache[node.id] = extent;
      return extent;
    }

    final placed = <String>{root.id};

    void placeBranch(
      List<CanvasNode> siblings, {
      required double anchorEdgeX,
      required double centerY,
      required bool expandRight,
    }) {
      if (siblings.isEmpty) return;

      final visibleSiblings = siblings
          .where((node) => !placed.contains(node.id))
          .toList(growable: false);
      if (visibleSiblings.isEmpty) return;

      var totalExtent = 0.0;
      for (final sibling in visibleSiblings) {
        totalExtent += subtreeExtent(sibling);
      }
      totalExtent += verticalGap * (visibleSiblings.length - 1);

      var cursorY = centerY - totalExtent / 2;
      for (final sibling in visibleSiblings) {
        if (!placed.add(sibling.id)) continue;
        final extent = subtreeExtent(sibling);
        final siblingCenterY = cursorY + extent / 2;
        final siblingX = expandRight
            ? anchorEdgeX + horizontalGap
            : anchorEdgeX - horizontalGap - sibling.width;
        final siblingY = siblingCenterY - sibling.height / 2;
        positions[sibling.id] = Offset(siblingX, siblingY);

        final payload = sibling.payload as MindMapNodePayload;
        if (!payload.collapsed) {
          final children = childrenByParent[sibling.id] ?? const <CanvasNode>[];
          if (children.isNotEmpty) {
            placeBranch(
              children,
              anchorEdgeX: expandRight ? siblingX + sibling.width : siblingX,
              centerY: siblingCenterY,
              expandRight: expandRight,
            );
          }
        }
        cursorY += extent + verticalGap;
      }
    }

    final rootChildren = childrenByParent[root.id] ?? const <CanvasNode>[];
    final rightChildren = <CanvasNode>[];
    final leftChildren = <CanvasNode>[];
    for (final child in rootChildren) {
      final payload = child.payload as MindMapNodePayload;
      if (payload.side == MindMapSide.left) {
        leftChildren.add(child);
      } else {
        rightChildren.add(child);
      }
    }

    final rootCenterY = root.y + root.height / 2;
    placeBranch(
      rightChildren,
      anchorEdgeX: root.x + root.width,
      centerY: rootCenterY,
      expandRight: true,
    );
    placeBranch(
      leftChildren,
      anchorEdgeX: root.x,
      centerY: rootCenterY,
      expandRight: false,
    );

    return positions;
  }

  /// Returns the IDs of all descendants hidden underneath any collapsed node
  /// in the mind-map tree rooted at [rootId].
  static Set<String> hiddenDescendantIds({
    required String rootId,
    required List<CanvasNode> allNodes,
  }) {
    final byId = _indexMindMapNodes(allNodes);
    final root = byId[rootId];
    if (root == null) return const {};

    final childrenByParent = _buildChildrenMap(byId);
    final hidden = <String>{};
    final visited = <String>{};

    void visit(CanvasNode node, {required bool ancestorCollapsed}) {
      if (!visited.add(node.id)) return;
      if (ancestorCollapsed) {
        hidden.add(node.id);
      }
      final payload = node.payload as MindMapNodePayload;
      final nextCollapsed = ancestorCollapsed || payload.collapsed;
      for (final child in childrenByParent[node.id] ?? const <CanvasNode>[]) {
        visit(child, ancestorCollapsed: nextCollapsed);
      }
    }

    visit(root, ancestorCollapsed: false);
    return hidden;
  }

  static Map<String, CanvasNode> _indexMindMapNodes(List<CanvasNode> allNodes) {
    final byId = <String, CanvasNode>{};
    for (final node in allNodes) {
      if (node.type == NodeType.mindMapNode &&
          node.payload is MindMapNodePayload) {
        byId[node.id] = node;
      }
    }
    return byId;
  }

  static Map<String, List<CanvasNode>> _buildChildrenMap(
    Map<String, CanvasNode> byId,
  ) {
    final childrenByParent = <String, List<CanvasNode>>{};
    for (final node in byId.values) {
      final payload = node.payload as MindMapNodePayload;
      final parentId = payload.parentMindMapNodeId;
      if (parentId == null ||
          parentId == node.id ||
          !byId.containsKey(parentId)) {
        continue;
      }
      childrenByParent.putIfAbsent(parentId, () => <CanvasNode>[]).add(node);
    }
    return childrenByParent;
  }
}
