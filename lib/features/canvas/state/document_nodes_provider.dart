import 'dart:math' as math;
import 'package:flutter/painting.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../../domain/models/connector_edge.dart';
import '../../../domain/models/node.dart';
import '../../../domain/models/node_payload.dart';
import 'document_edges_provider.dart';
import '../../history/history_provider.dart';
import '../commands/editor_commands.dart';
import '../utils/align_engine.dart';
import '../utils/auto_layout_engine.dart';
import '../../collaboration/state/collaboration_provider.dart';
import 'selection_provider.dart';

class HistoryState {
  final List<EditorCommand> undoStack;
  final List<EditorCommand> redoStack;

  const HistoryState({this.undoStack = const [], this.redoStack = const []});

  bool get canUndo => undoStack.isNotEmpty;
  bool get canRedo => redoStack.isNotEmpty;

  HistoryState copyWith({
    List<EditorCommand>? undoStack,
    List<EditorCommand>? redoStack,
  }) {
    return HistoryState(
      undoStack: undoStack ?? this.undoStack,
      redoStack: redoStack ?? this.redoStack,
    );
  }
}

final historyProvider = StateNotifierProvider<HistoryNotifier, HistoryState>((
  ref,
) {
  return HistoryNotifier();
});

class HistoryNotifier extends StateNotifier<HistoryState> {
  HistoryNotifier() : super(const HistoryState());

  void pushCommand(EditorCommand command) {
    final updatedUndo = [...state.undoStack, command];
    if (updatedUndo.length > 100) {
      updatedUndo.removeAt(0);
    }
    state = HistoryState(undoStack: updatedUndo, redoStack: const []);
  }

  EditorCommand? popUndo() {
    if (!state.canUndo) return null;
    final command = state.undoStack.last;
    final newUndo = List<EditorCommand>.from(state.undoStack)..removeLast();
    state = HistoryState(
      undoStack: newUndo,
      redoStack: [...state.redoStack, command],
    );
    return command;
  }

  EditorCommand? popRedo() {
    if (!state.canRedo) return null;
    final command = state.redoStack.last;
    final newRedo = List<EditorCommand>.from(state.redoStack)..removeLast();
    state = HistoryState(
      undoStack: [...state.undoStack, command],
      redoStack: newRedo,
    );
    return command;
  }

  void clear() {
    state = const HistoryState();
  }
}

final documentNodesProvider =
    StateNotifierProvider<DocumentNodesNotifier, List<CanvasNode>>((ref) {
      return DocumentNodesNotifier(ref);
    });

class DocumentNodesNotifier extends StateNotifier<List<CanvasNode>> {
  final Ref _ref;

  DocumentNodesNotifier(this._ref, {List<CanvasNode> initialNodes = const []})
    : super(List<CanvasNode>.unmodifiable(initialNodes));

  List<CanvasNode> get nodes => state;

  void setNodes(List<CanvasNode> nodes) {
    state = nodes;
    _ref.read(selectionProvider.notifier).clear();
  }

  void executeCommand(EditorCommand command) {
    state = command.execute(state);
    _applyEdgeTransform(command.executeEdges);
    _ref.read(historyProvider.notifier).pushCommand(command);
  }

  void undo() {
    final command = _ref.read(historyProvider.notifier).popUndo();
    if (command == null) return;

    state = command.undo(state);
    _applyEdgeTransform(command.undoEdges);
  }

  void redo() {
    final command = _ref.read(historyProvider.notifier).popRedo();
    if (command == null) return;

    state = command.execute(state);
    _applyEdgeTransform(command.executeEdges);
  }

  void _applyEdgeTransform(
    List<CanvasEdge> Function(List<CanvasEdge>) transform,
  ) {
    final currentEdges = _ref.read(documentEdgesProvider);
    final transformedEdges = transform(currentEdges);
    if (identical(currentEdges, transformedEdges)) return;
    _ref.read(documentEdgesProvider.notifier).setEdges(transformedEdges);
  }

  void updateNode(CanvasNode updated) {
    final oldNode = state.firstWhere(
      (n) => n.id == updated.id,
      orElse: () => updated,
    );
    _ref.read(nodeHistoryProvider.notifier).recordSnapshot(oldNode);
    executeCommand(UpdateNodeCommand(oldNode: oldNode, newNode: updated));
  }

  void addNode(CanvasNode node) {
    final maxZ = state.isEmpty
        ? 0
        : state.map((n) => n.zIndex).reduce(math.max) + 1;
    final nodeWithTopZ = node.copyWith(zIndex: maxZ);
    final resolved = _resolveContainingParent(nodeWithTopZ);
    executeCommand(CreateNodeCommand(resolved));
  }

  void reparentNodes() {
    final changedOld = <CanvasNode>[];
    final changedNew = <CanvasNode>[];
    for (final node in state) {
      if (node.type == NodeType.frame) continue;
      final parentId = _containingFrameId(node);
      if (parentId != node.parentId) {
        changedOld.add(node);
        changedNew.add(node.copyWith(parentId: parentId));
      }
    }
    if (changedOld.isNotEmpty) {
      executeCommand(
        ReassignParentCommand(
          childrenWithOldParent: changedOld,
          childrenWithNewParent: changedNew,
        ),
      );
    }

    // Auto-layout reflow for frames
    _reflowAutoLayoutFrames();
  }

  void _reflowAutoLayoutFrames() {
    final framesWithAutoLayout = state.where((n) {
      if (n.type != NodeType.frame || n.payload is! FramePayload) return false;
      final p = n.payload as FramePayload;
      return p.layoutDirection != AutoLayoutDirection.none;
    }).toList();

    for (final frame in framesWithAutoLayout) {
      final children = state.where((n) => n.parentId == frame.id).toList();
      if (children.isEmpty) continue;
      final (_, updatedChildren) = AutoLayoutEngine.applyLayout(
        frameNode: frame,
        children: children,
      );
      for (final updated in updatedChildren) {
        final original = state.firstWhere((n) => n.id == updated.id);
        if (original.x != updated.x || original.y != updated.y) {
          updateNode(updated);
        }
      }
    }
  }

  void applyAutoLayoutToFrame(String frameId) {
    final frame = state.firstWhere(
      (n) => n.id == frameId,
      orElse: () => throw Exception('Frame not found'),
    );
    final children = state.where((n) => n.parentId == frameId).toList();
    if (children.isEmpty) return;

    final (_, updatedChildren) = AutoLayoutEngine.applyLayout(
      frameNode: frame,
      children: children,
    );
    for (final updated in updatedChildren) {
      updateNode(updated);
    }
  }

  CanvasNode _resolveContainingParent(CanvasNode node) {
    if (node.type == NodeType.frame) return node;
    final parentId = _containingFrameId(node);
    if (parentId == null) return node;
    if (node.parentId != null) return node;
    return node.copyWith(parentId: parentId);
  }

  String? _containingFrameId(CanvasNode node) {
    String? closest;
    double closestArea = double.infinity;
    for (final f in state) {
      if (f.type != NodeType.frame || !f.visible) continue;
      final frameRect = Rect.fromLTWH(f.x, f.y, f.width, f.height);
      final center = Offset(node.x + node.width / 2, node.y + node.height / 2);
      if (frameRect.contains(center)) {
        final area = f.width * f.height;
        if (area < closestArea) {
          closestArea = area;
          closest = f.id;
        }
      }
    }
    return closest;
  }

  void deleteNodes(List<String> ids) {
    final deletedIds = ids.toSet();
    final toDelete = state.where((n) => deletedIds.contains(n.id)).toList();
    if (toDelete.isEmpty) return;

    final deletedEdges = _ref
        .read(documentEdgesProvider)
        .where(
          (edge) =>
              deletedIds.contains(edge.sourceNodeId) ||
              deletedIds.contains(edge.targetNodeId),
        )
        .toList();
    executeCommand(DeleteNodeCommand(toDelete, deletedEdges: deletedEdges));
    _ref
        .read(commentsProvider.notifier)
        .deleteForNodes(toDelete.map((node) => node.id).toList());
  }

  void deleteEdges(List<String> ids) {
    final deletedIds = ids.toSet();
    final toDelete = _ref
        .read(documentEdgesProvider)
        .where((edge) => deletedIds.contains(edge.id))
        .toList();
    if (toDelete.isEmpty) return;

    executeCommand(DeleteEdgesCommand(toDelete));
  }

  void moveNodes(List<String> ids, double dx, double dy) {
    if (dx == 0 && dy == 0) return;
    final idsWithChildren = _expandWithDescendants(ids);
    executeCommand(MoveNodeCommand(nodeIds: idsWithChildren, dx: dx, dy: dy));
  }

  List<String> _expandWithDescendants(List<String> rootIds) {
    final all = state;
    final result = <String>{...rootIds};
    final byParent = <String, List<CanvasNode>>{};
    for (final n in all) {
      final p = n.parentId;
      if (p == null) continue;
      byParent.putIfAbsent(p, () => []).add(n);
    }
    var frontier = rootIds.toList();
    while (frontier.isNotEmpty) {
      final next = <String>[];
      for (final id in frontier) {
        for (final child in byParent[id] ?? const <CanvasNode>[]) {
          if (result.add(child.id)) {
            next.add(child.id);
          }
        }
      }
      frontier = next;
    }
    return result.toList();
  }

  void alignNodes(List<String> ids, AlignmentType alignment) {
    final targets = state.where((n) => ids.contains(n.id)).toList();
    if (targets.length <= 1) return;

    final aligned = AlignEngine.align(targets, alignment);
    executeCommand(
      AlignNodesCommand(previousNodes: targets, alignedNodes: aligned),
    );
  }

  void distributeNodes(List<String> ids, DistributionType type) {
    final targets = state.where((n) => ids.contains(n.id)).toList();
    if (targets.length <= 2) return;

    final distributed = AlignEngine.distribute(targets, type);
    executeCommand(
      AlignNodesCommand(previousNodes: targets, alignedNodes: distributed),
    );
  }

  String? groupNodes(List<String> ids) {
    final targets = state.where((n) => ids.contains(n.id)).toList();
    if (targets.length <= 1) return null;

    final bounds = AlignEngine.getSelectionBounds(targets);
    final groupId = const Uuid().v4();

    final groupNode = CanvasNode(
      id: groupId,
      type: NodeType.group,
      x: bounds.left,
      y: bounds.top,
      width: bounds.width,
      height: bounds.height,
      payload: GroupPayload(
        name: 'Group ${groupId.substring(0, 4)}',
        childNodeIds: targets.map((e) => e.id).toList(),
      ),
    );

    final updatedChildren = targets
        .map((c) => c.copyWith(parentId: groupId))
        .toList();

    executeCommand(
      GroupNodesCommand(
        groupNode: groupNode,
        originalChildren: targets,
        updatedChildren: updatedChildren,
      ),
    );

    return groupId;
  }

  void ungroupNodes(String groupId) {
    final groupNode = state.firstWhere(
      (n) => n.id == groupId && n.type == NodeType.group,
      orElse: () => throw ArgumentError('Group node not found'),
    );

    final children = state.where((n) => n.parentId == groupId).toList();
    final updatedChildren = children
        .map((c) => c.copyWith(parentId: null))
        .toList();

    executeCommand(
      UngroupNodesCommand(
        groupNode: groupNode,
        childrenWithParent: children,
        childrenWithoutParent: updatedChildren,
      ),
    );
  }

  List<String> duplicateNodes(List<String> ids) {
    final targets = state.where((n) => ids.contains(n.id)).toList();
    if (targets.isEmpty) return [];

    final List<CanvasNode> newNodes = [];
    final List<String> newIds = [];

    for (final node in targets) {
      final newId = const Uuid().v4();
      final duplicated = node.copyWith(
        id: newId,
        x: node.x + 20,
        y: node.y + 20,
        zIndex: state.length + newNodes.length,
        payload: node.payload.clone(),
      );
      newNodes.add(duplicated);
      newIds.add(newId);
    }

    for (final node in newNodes) {
      addNode(node);
    }

    return newIds;
  }

  void reorderRootNodes(int oldIndex, int newIndex) {
    // In Object Tree, index 0 represents the topmost visible layer (highest zIndex).
    // Get all root nodes in their current Object Tree display order:
    final byId = {for (final n in state) n.id: n};
    final roots =
        state
            .where((n) => n.parentId == null || !byId.containsKey(n.parentId))
            .toList()
          ..sort((a, b) => b.zIndex.compareTo(a.zIndex));

    if (oldIndex < 0 || oldIndex >= roots.length) return;
    if (newIndex < 0 || newIndex >= roots.length) return;
    if (oldIndex == newIndex) return;

    final moved = roots.removeAt(oldIndex);
    roots.insert(newIndex, moved);

    // Reassign zIndex so that index 0 gets highest zIndex, index N gets lowest zIndex
    final count = roots.length;
    final updatedRoots = <String, int>{};
    for (int i = 0; i < roots.length; i++) {
      updatedRoots[roots[i].id] = count - 1 - i;
    }

    final newNodes = state.map((n) {
      if (updatedRoots.containsKey(n.id)) {
        return n.copyWith(zIndex: updatedRoots[n.id]!);
      }
      return n;
    }).toList();

    executeCommand(
      ReorderNodeCommand(previousOrder: state, newOrder: newNodes),
    );
  }

  List<CanvasNode> _nodesByZIndex() {
    return List<CanvasNode>.from(state)
      ..sort((a, b) => a.zIndex.compareTo(b.zIndex));
  }

  void _executeZOrder(List<CanvasNode> orderedNodes) {
    final newNodes = [
      for (int i = 0; i < orderedNodes.length; i++)
        orderedNodes[i].copyWith(zIndex: i),
    ];
    executeCommand(
      ReorderNodeCommand(previousOrder: state, newOrder: newNodes),
    );
  }

  void bringForward(String id) {
    final ordered = _nodesByZIndex();
    final index = ordered.indexWhere((n) => n.id == id);
    if (index < 0 || index >= ordered.length - 1) return;

    final item = ordered.removeAt(index);
    ordered.insert(index + 1, item);
    _executeZOrder(ordered);
  }

  void sendBackward(String id) {
    final ordered = _nodesByZIndex();
    final index = ordered.indexWhere((n) => n.id == id);
    if (index <= 0) return;

    final item = ordered.removeAt(index);
    ordered.insert(index - 1, item);
    _executeZOrder(ordered);
  }

  void bringToFront(String id) {
    final ordered = _nodesByZIndex();
    final index = ordered.indexWhere((n) => n.id == id);
    if (index < 0 || index == ordered.length - 1) return;

    final item = ordered.removeAt(index);
    ordered.add(item);
    _executeZOrder(ordered);
  }

  void sendToBack(String id) {
    final ordered = _nodesByZIndex();
    final index = ordered.indexWhere((n) => n.id == id);
    if (index <= 0) return;

    final item = ordered.removeAt(index);
    ordered.insert(0, item);
    _executeZOrder(ordered);
  }

  void toggleLock(List<String> ids) {
    final targets = state.where((n) => ids.contains(n.id)).toList();
    for (final node in targets) {
      updateNode(node.copyWith(locked: !node.locked));
    }
  }

  void toggleVisibility(List<String> ids) {
    final targets = state.where((n) => ids.contains(n.id)).toList();
    for (final node in targets) {
      updateNode(node.copyWith(visible: !node.visible));
    }
  }
}
