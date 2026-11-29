import '../../../domain/models/connector_edge.dart';
import '../../../domain/models/node.dart';

abstract class EditorCommand {
  String get name;
  List<CanvasNode> execute(List<CanvasNode> currentNodes);
  List<CanvasNode> undo(List<CanvasNode> currentNodes);

  List<CanvasEdge> executeEdges(List<CanvasEdge> currentEdges) => currentEdges;

  List<CanvasEdge> undoEdges(List<CanvasEdge> currentEdges) => currentEdges;
}

class CreateNodeCommand extends EditorCommand {
  final CanvasNode node;

  CreateNodeCommand(this.node);

  @override
  String get name => 'Create Node';

  @override
  List<CanvasNode> execute(List<CanvasNode> currentNodes) {
    return [...currentNodes, node];
  }

  @override
  List<CanvasNode> undo(List<CanvasNode> currentNodes) {
    return currentNodes.where((n) => n.id != node.id).toList();
  }
}

class DeleteNodeCommand extends EditorCommand {
  final List<CanvasNode> deletedNodes;
  final List<CanvasEdge> deletedEdges;

  DeleteNodeCommand(this.deletedNodes, {this.deletedEdges = const []});

  @override
  String get name => 'Delete Node(s)';

  @override
  List<CanvasNode> execute(List<CanvasNode> currentNodes) {
    final deletedIds = deletedNodes.map((e) => e.id).toSet();
    return currentNodes.where((n) => !deletedIds.contains(n.id)).toList();
  }

  @override
  List<CanvasNode> undo(List<CanvasNode> currentNodes) {
    return [...currentNodes, ...deletedNodes];
  }

  @override
  List<CanvasEdge> executeEdges(List<CanvasEdge> currentEdges) {
    return _removeDeletedEdges(currentEdges, deletedEdges);
  }

  @override
  List<CanvasEdge> undoEdges(List<CanvasEdge> currentEdges) {
    return _restoreDeletedEdges(currentEdges, deletedEdges);
  }
}

class DeleteEdgesCommand extends EditorCommand {
  final List<CanvasEdge> deletedEdges;

  DeleteEdgesCommand(this.deletedEdges);

  @override
  String get name => 'Delete Connector(s)';

  @override
  List<CanvasNode> execute(List<CanvasNode> currentNodes) => currentNodes;

  @override
  List<CanvasNode> undo(List<CanvasNode> currentNodes) => currentNodes;

  @override
  List<CanvasEdge> executeEdges(List<CanvasEdge> currentEdges) {
    return _removeDeletedEdges(currentEdges, deletedEdges);
  }

  @override
  List<CanvasEdge> undoEdges(List<CanvasEdge> currentEdges) {
    return _restoreDeletedEdges(currentEdges, deletedEdges);
  }
}

List<CanvasEdge> _removeDeletedEdges(
  List<CanvasEdge> currentEdges,
  List<CanvasEdge> deletedEdges,
) {
  if (deletedEdges.isEmpty) return currentEdges;
  final deletedIds = deletedEdges.map((edge) => edge.id).toSet();
  return currentEdges.where((edge) => !deletedIds.contains(edge.id)).toList();
}

List<CanvasEdge> _restoreDeletedEdges(
  List<CanvasEdge> currentEdges,
  List<CanvasEdge> deletedEdges,
) {
  if (deletedEdges.isEmpty) return currentEdges;
  final existingIds = currentEdges.map((edge) => edge.id).toSet();
  return [
    ...currentEdges,
    ...deletedEdges.where((edge) => !existingIds.contains(edge.id)),
  ];
}

class ReassignParentCommand extends EditorCommand {
  final List<CanvasNode> childrenWithOldParent;
  final List<CanvasNode> childrenWithNewParent;

  ReassignParentCommand({
    required this.childrenWithOldParent,
    required this.childrenWithNewParent,
  });

  @override
  String get name => 'Update Frame Parenting';

  @override
  List<CanvasNode> execute(List<CanvasNode> currentNodes) {
    return _apply(currentNodes, childrenWithNewParent);
  }

  @override
  List<CanvasNode> undo(List<CanvasNode> currentNodes) {
    return _apply(currentNodes, childrenWithOldParent);
  }

  List<CanvasNode> _apply(
    List<CanvasNode> currentNodes,
    List<CanvasNode> replacements,
  ) {
    final byId = {for (final n in replacements) n.id: n};
    return currentNodes.map((n) => byId[n.id] ?? n).toList();
  }
}

class MoveNodeCommand extends EditorCommand {
  final List<String> nodeIds;
  final double dx;
  final double dy;

  MoveNodeCommand({required this.nodeIds, required this.dx, required this.dy});

  @override
  String get name => 'Move Node(s)';

  @override
  List<CanvasNode> execute(List<CanvasNode> currentNodes) {
    final targetIds = nodeIds.toSet();
    return currentNodes.map((n) {
      if (targetIds.contains(n.id)) {
        return n.copyWith(x: n.x + dx, y: n.y + dy);
      }
      return n;
    }).toList();
  }

  @override
  List<CanvasNode> undo(List<CanvasNode> currentNodes) {
    final targetIds = nodeIds.toSet();
    return currentNodes.map((n) {
      if (targetIds.contains(n.id)) {
        return n.copyWith(x: n.x - dx, y: n.y - dy);
      }
      return n;
    }).toList();
  }
}

class UpdateNodeCommand extends EditorCommand {
  final CanvasNode oldNode;
  final CanvasNode newNode;

  UpdateNodeCommand({required this.oldNode, required this.newNode});

  @override
  String get name => 'Update Node';

  @override
  List<CanvasNode> execute(List<CanvasNode> currentNodes) {
    return currentNodes.map((n) => n.id == newNode.id ? newNode : n).toList();
  }

  @override
  List<CanvasNode> undo(List<CanvasNode> currentNodes) {
    return currentNodes.map((n) => n.id == oldNode.id ? oldNode : n).toList();
  }
}

class ReorderNodeCommand extends EditorCommand {
  final List<CanvasNode> previousOrder;
  final List<CanvasNode> newOrder;

  ReorderNodeCommand({required this.previousOrder, required this.newOrder});

  @override
  String get name => 'Reorder Layers';

  @override
  List<CanvasNode> execute(List<CanvasNode> currentNodes) => newOrder;

  @override
  List<CanvasNode> undo(List<CanvasNode> currentNodes) => previousOrder;
}

class AlignNodesCommand extends EditorCommand {
  final List<CanvasNode> previousNodes;
  final List<CanvasNode> alignedNodes;

  AlignNodesCommand({required this.previousNodes, required this.alignedNodes});

  @override
  String get name => 'Align / Distribute';

  @override
  List<CanvasNode> execute(List<CanvasNode> currentNodes) {
    final alignedMap = {for (final n in alignedNodes) n.id: n};
    return currentNodes.map((n) => alignedMap[n.id] ?? n).toList();
  }

  @override
  List<CanvasNode> undo(List<CanvasNode> currentNodes) {
    final prevMap = {for (final n in previousNodes) n.id: n};
    return currentNodes.map((n) => prevMap[n.id] ?? n).toList();
  }
}

class GroupNodesCommand extends EditorCommand {
  final CanvasNode groupNode;
  final List<CanvasNode> originalChildren;
  final List<CanvasNode> updatedChildren;

  GroupNodesCommand({
    required this.groupNode,
    required this.originalChildren,
    required this.updatedChildren,
  });

  @override
  String get name => 'Group Selection';

  @override
  List<CanvasNode> execute(List<CanvasNode> currentNodes) {
    final updatedMap = {for (final n in updatedChildren) n.id: n};
    final updatedList = currentNodes.map((n) => updatedMap[n.id] ?? n).toList();
    return [...updatedList, groupNode];
  }

  @override
  List<CanvasNode> undo(List<CanvasNode> currentNodes) {
    final origMap = {for (final n in originalChildren) n.id: n};
    return currentNodes
        .where((n) => n.id != groupNode.id)
        .map((n) => origMap[n.id] ?? n)
        .toList();
  }
}

class UngroupNodesCommand extends EditorCommand {
  final CanvasNode groupNode;
  final List<CanvasNode> childrenWithParent;
  final List<CanvasNode> childrenWithoutParent;

  UngroupNodesCommand({
    required this.groupNode,
    required this.childrenWithParent,
    required this.childrenWithoutParent,
  });

  @override
  String get name => 'Ungroup Selection';

  @override
  List<CanvasNode> execute(List<CanvasNode> currentNodes) {
    final updatedMap = {for (final n in childrenWithoutParent) n.id: n};
    return currentNodes
        .where((n) => n.id != groupNode.id)
        .map((n) => updatedMap[n.id] ?? n)
        .toList();
  }

  @override
  List<CanvasNode> undo(List<CanvasNode> currentNodes) {
    final prevMap = {for (final n in childrenWithParent) n.id: n};
    final restoredList = currentNodes.map((n) => prevMap[n.id] ?? n).toList();
    return [...restoredList, groupNode];
  }
}

class ClusterNodesCommand extends EditorCommand {
  final List<CanvasNode> framesToCreate;
  final Map<String, ({double x, double y, String? parentId})> originalPositions;
  final Map<String, ({double x, double y, String? parentId})> targetPositions;

  ClusterNodesCommand({
    required List<CanvasNode> framesToCreate,
    required Map<String, ({double x, double y, String? parentId})>
    originalPositions,
    required Map<String, ({double x, double y, String? parentId})>
    targetPositions,
  }) : framesToCreate = List<CanvasNode>.unmodifiable(framesToCreate),
       originalPositions =
           Map<String, ({double x, double y, String? parentId})>.unmodifiable(
             originalPositions,
           ),
       targetPositions =
           Map<String, ({double x, double y, String? parentId})>.unmodifiable(
             targetPositions,
           );

  String get description =>
      'Cluster ${targetPositions.length} nodes into ${framesToCreate.length} groups';

  @override
  String get name => description;

  @override
  List<CanvasNode> execute(List<CanvasNode> currentNodes) {
    final existingIds = currentNodes.map((node) => node.id).toSet();
    final updatedNodes = currentNodes
        .map((node) {
          final target = targetPositions[node.id];
          if (target == null) return node;
          return node.copyWith(
            x: target.x,
            y: target.y,
            parentId: target.parentId,
          );
        })
        .toList(growable: false);
    return [
      ...updatedNodes,
      ...framesToCreate.where((frame) => existingIds.add(frame.id)),
    ];
  }

  @override
  List<CanvasNode> undo(List<CanvasNode> currentNodes) {
    final createdFrameIds = framesToCreate.map((frame) => frame.id).toSet();
    return currentNodes
        .where((node) => !createdFrameIds.contains(node.id))
        .map((node) {
          final original = originalPositions[node.id];
          if (original == null) return node;
          return node.copyWith(
            x: original.x,
            y: original.y,
            parentId: original.parentId,
          );
        })
        .toList(growable: false);
  }
}
