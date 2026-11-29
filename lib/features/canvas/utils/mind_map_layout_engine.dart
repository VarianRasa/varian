import 'package:flutter/services.dart';
import 'package:varian/domain/models/connector_edge.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';

/// Deterministic top-down branch layout for native mind-map nodes.
class MindMapLayoutEngine {
  const MindMapLayoutEngine({this.horizontalGap = 72, this.verticalGap = 24});

  final double horizontalGap;
  final double verticalGap;

  Map<String, Offset> layout(List<CanvasNode> nodes) {
    final tree = _buildTree(nodes);
    final positions = <String, Offset>{};
    final visited = <String>{};

    double extent(CanvasNode node) {
      final descendants = tree.children[node.id] ?? const <CanvasNode>[];
      if (descendants.isEmpty) return node.height;
      return (descendants.fold<double>(0, (sum, child) => sum + extent(child)) +
              verticalGap * (descendants.length - 1))
          .clamp(node.height, double.infinity);
    }

    void place(CanvasNode node, double left, double centerY) {
      if (!visited.add(node.id)) return;
      positions[node.id] = Offset(left, centerY - node.height / 2);
      final descendants = tree.children[node.id] ?? const <CanvasNode>[];
      if (descendants.isEmpty) return;
      final total =
          descendants.fold<double>(0, (sum, child) => sum + extent(child)) +
          verticalGap * (descendants.length - 1);
      var cursor = centerY - total / 2;
      for (final child in descendants) {
        final childExtent = extent(child);
        place(
          child,
          left + node.width + horizontalGap,
          cursor + childExtent / 2,
        );
        cursor += childExtent + verticalGap;
      }
    }

    for (final root in tree.roots) {
      place(root, root.x, root.y + root.height / 2);
    }
    return positions;
  }

  List<CanvasEdge> connectors(List<CanvasNode> nodes) {
    final tree = _buildTree(nodes);
    final result = <CanvasEdge>[];
    for (final entry in tree.parents.entries) {
      final parentId = entry.value;
      if (parentId == null) continue;
      result.add(
        CanvasEdge(
          id: 'mindmap:$parentId:${entry.key}',
          sourceNodeId: parentId,
          targetNodeId: entry.key,
          routing: ConnectorRouting.curved,
          endMarker: LineMarker.none,
          strokeColor: const Color(0xFFB6C2FF),
          strokeWidth: 2,
        ),
      );
    }
    result.sort((a, b) => a.id.compareTo(b.id));
    return result;
  }

  _MindMapTree _buildTree(List<CanvasNode> nodes) {
    final byId = <String, CanvasNode>{};
    for (final node in nodes) {
      if (node.type == NodeType.mindMap && node.payload is MindMapPayload) {
        byId[node.id] = node;
      }
    }

    final parents = <String, String?>{};
    for (final entry in byId.entries) {
      final parentId = (entry.value.payload as MindMapPayload).parentNodeId;
      parents[entry.key] =
          parentId != null &&
              parentId != entry.key &&
              byId.containsKey(parentId)
          ? parentId
          : null;
    }

    // Imported documents can contain a self-reference or parent cycle. Break
    // each cycle at its lexicographically first ID so layout and edges agree.
    final completed = <String>{};
    final orderedIds = byId.keys.toList()..sort();
    for (final start in orderedIds) {
      final path = <String>[];
      final indexById = <String, int>{};
      var currentId = start;
      while (!completed.contains(currentId)) {
        final cycleStart = indexById[currentId];
        if (cycleStart != null) {
          final cycle = path.sublist(cycleStart)..sort();
          parents[cycle.first] = null;
          break;
        }
        indexById[currentId] = path.length;
        path.add(currentId);
        final parentId = parents[currentId];
        if (parentId == null) break;
        currentId = parentId;
      }
      completed.addAll(path);
    }

    final children = <String, List<CanvasNode>>{};
    final roots = <CanvasNode>[];
    for (final entry in byId.entries) {
      final parentId = parents[entry.key];
      if (parentId == null) {
        roots.add(entry.value);
      } else {
        children.putIfAbsent(parentId, () => []).add(entry.value);
      }
    }
    int order(CanvasNode node) => (node.payload as MindMapPayload).order;
    int compareNodes(CanvasNode a, CanvasNode b) {
      final byOrder = order(a).compareTo(order(b));
      return byOrder != 0 ? byOrder : a.id.compareTo(b.id);
    }

    for (final branch in children.values) {
      branch.sort(compareNodes);
    }
    roots.sort(compareNodes);
    return _MindMapTree(parents: parents, children: children, roots: roots);
  }
}

class _MindMapTree {
  const _MindMapTree({
    required this.parents,
    required this.children,
    required this.roots,
  });

  final Map<String, String?> parents;
  final Map<String, List<CanvasNode>> children;
  final List<CanvasNode> roots;
}

enum MindMapKeyAction { addChild, addSibling }

MindMapKeyAction? mindMapKeyAction(LogicalKeyboardKey key) => switch (key) {
  LogicalKeyboardKey.tab => MindMapKeyAction.addChild,
  LogicalKeyboardKey.enter => MindMapKeyAction.addSibling,
  _ => null,
};
