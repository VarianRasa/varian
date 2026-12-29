import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/painting.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../../domain/models/connector_edge.dart';
import '../../../domain/models/component_payload.dart';
import '../../../domain/models/node.dart';
import '../../../domain/models/node_payload.dart';
import '../../mermaid/data/mermaid_renderer.dart';
import '../../mermaid/domain/mermaid_conversion.dart';
import '../../mermaid/domain/mermaid_svg_native_converter.dart';
import '../../mermaid/domain/mermaid_renderer.dart';
import 'document_edges_provider.dart';
import '../../history/history_provider.dart';
import '../commands/editor_commands.dart';
import '../commands/command_replay.dart';
import '../domain/shape_boolean_engine.dart';
import '../domain/vector_path_editing.dart';
import '../utils/align_engine.dart';
import '../utils/auto_layout_engine.dart';
import '../utils/connector_router.dart';
import '../utils/hit_tester.dart';
import '../utils/transform_engine.dart';
import '../domain/canvas_precision.dart';
import '../domain/canvas_selection.dart';
import '../../collaboration/state/collaboration_provider.dart';
import 'selection_provider.dart';
import '../../../domain/models/stacki_style.dart';

class HistoryState {
  final List<EditorCommand> undoStack;
  final List<EditorCommand> redoStack;
  final List<CommandReplayEntry> replayEntries;

  const HistoryState({
    this.undoStack = const [],
    this.redoStack = const [],
    this.replayEntries = const [],
  });

  bool get canUndo => undoStack.isNotEmpty;
  bool get canRedo => redoStack.isNotEmpty;

  HistoryState copyWith({
    List<EditorCommand>? undoStack,
    List<EditorCommand>? redoStack,
    List<CommandReplayEntry>? replayEntries,
  }) {
    return HistoryState(
      undoStack: undoStack ?? this.undoStack,
      redoStack: redoStack ?? this.redoStack,
      replayEntries: replayEntries ?? this.replayEntries,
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

  void recordReplay({
    required String phase,
    required EditorCommand command,
    required int nodeCountBefore,
    required int nodeCountAfter,
    required int edgeCountBefore,
    required int edgeCountAfter,
  }) {
    final entries = [
      ...state.replayEntries,
      CommandReplayEntry.fromCommand(
        sequence: state.replayEntries.length,
        phase: phase,
        command: command,
        timestamp: DateTime.now(),
        nodeCountBefore: nodeCountBefore,
        nodeCountAfter: nodeCountAfter,
        edgeCountBefore: edgeCountBefore,
        edgeCountAfter: edgeCountAfter,
      ),
    ];
    state = state.copyWith(
      replayEntries: entries.length > 500
          ? entries.sublist(entries.length - 500)
          : entries,
    );
  }

  CommandReplayLog exportReplay(String projectId) => CommandReplayLog(
    projectId: projectId,
    createdAt: DateTime.now(),
    entries: state.replayEntries,
  );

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

final mermaidConversionInFlightProvider = StateProvider<Set<String>>(
  (ref) => const <String>{},
);

final documentNodesProvider =
    StateNotifierProvider<DocumentNodesNotifier, List<CanvasNode>>((ref) {
      return DocumentNodesNotifier(ref);
    });

class DocumentNodesNotifier extends StateNotifier<List<CanvasNode>> {
  final Ref _ref;
  final MermaidRenderer _mermaidRenderer;
  final Set<String> _mermaidConversionsInFlight = <String>{};
  List<EditorCommand>? _transactionCommands;
  String? _transactionName;
  String? _activePageId;

  DocumentNodesNotifier(
    this._ref, {
    List<CanvasNode> initialNodes = const [],
    MermaidRenderer? mermaidRenderer,
  }) : _mermaidRenderer = mermaidRenderer ?? createPlatformMermaidRenderer(),
       super(List<CanvasNode>.unmodifiable(initialNodes));

  List<CanvasNode> get nodes => state;

  bool get hasActiveTransaction => _transactionCommands != null;

  void setActivePageId(String? pageId) {
    _activePageId = pageId;
  }

  void beginTransaction({required String name}) {
    if (_transactionCommands != null) return;
    _transactionCommands = <EditorCommand>[];
    _transactionName = name;
  }

  void commitTransaction() {
    final commands = _transactionCommands;
    final name = _transactionName;
    _transactionCommands = null;
    _transactionName = null;
    if (commands == null || commands.isEmpty) return;
    _ref
        .read(historyProvider.notifier)
        .pushCommand(
          CompositeEditorCommand(
            label: name ?? 'Canvas transaction',
            commands: commands,
          ),
        );
    // Reflow runs as its own command after the composite lands, so a
    // transaction's style edits still push siblings (see executeCommand).
    _reflowAutoLayoutFrames();
  }

  void cancelTransaction() {
    final commands = _transactionCommands;
    _transactionCommands = null;
    _transactionName = null;
    if (commands == null || commands.isEmpty) return;
    for (final command in commands.reversed) {
      state = command.undo(state);
      _applyEdgeTransform(command.undoEdges);
    }
  }

  void setNodes(List<CanvasNode> nodes, {bool clearSelection = true}) {
    state = nodes;
    if (clearSelection) {
      _ref.read(selectionProvider.notifier).clear();
    }
  }

  /// Applies live editor input without adding one undo entry per keystroke.
  void updateTransientNode(CanvasNode updated) {
    final index = state.indexWhere((node) => node.id == updated.id);
    if (index < 0) return;
    if (state[index].toJson().toString() == updated.toJson().toString()) {
      return;
    }
    final next = List<CanvasNode>.from(state)..[index] = updated;
    state = List<CanvasNode>.unmodifiable(next);
  }

  void executeCommand(EditorCommand command) {
    final beforeNodes = state.length;
    final beforeEdges = _ref.read(documentEdgesProvider).length;
    state = command.execute(state);
    _applyEdgeTransform(command.executeEdges);
    final afterEdges = _ref.read(documentEdgesProvider).length;
    _ref
        .read(historyProvider.notifier)
        .recordReplay(
          phase: 'execute',
          command: command,
          nodeCountBefore: beforeNodes,
          nodeCountAfter: state.length,
          edgeCountBefore: beforeEdges,
          edgeCountAfter: afterEdges,
        );
    final transaction = _transactionCommands;
    if (transaction != null) {
      transaction.add(command);
    } else {
      _ref.read(historyProvider.notifier).pushCommand(command);
    }
    // CSS flow reflow: a style edit (margin/track/area) must push
    // siblings in the same undo step. The panel applies through the
    // bare executeCommand seam, so hook here — reflow runs as its own
    // command immediately after, and inside the same transaction
    // when one is active. _reflowAutoLayoutFrames is a no-op when
    // nothing moved, so native commands pay only a scan.
    if (_transactionCommands == null) {
      _reflowAutoLayoutFrames();
    }
  }

  void undo() {
    final command = _ref.read(historyProvider.notifier).popUndo();
    if (command == null) return;

    final beforeNodes = state.length;
    final beforeEdges = _ref.read(documentEdgesProvider).length;
    state = command.undo(state);
    _applyEdgeTransform(command.undoEdges);
    _ref
        .read(historyProvider.notifier)
        .recordReplay(
          phase: 'undo',
          command: command,
          nodeCountBefore: beforeNodes,
          nodeCountAfter: state.length,
          edgeCountBefore: beforeEdges,
          edgeCountAfter: _ref.read(documentEdgesProvider).length,
        );
  }

  void redo() {
    final command = _ref.read(historyProvider.notifier).popRedo();
    if (command == null) return;

    final beforeNodes = state.length;
    final beforeEdges = _ref.read(documentEdgesProvider).length;
    state = command.execute(state);
    _applyEdgeTransform(command.executeEdges);
    _ref
        .read(historyProvider.notifier)
        .recordReplay(
          phase: 'redo',
          command: command,
          nodeCountBefore: beforeNodes,
          nodeCountAfter: state.length,
          edgeCountBefore: beforeEdges,
          edgeCountAfter: _ref.read(documentEdgesProvider).length,
        );
  }

  void _applyEdgeTransform(
    List<CanvasEdge> Function(List<CanvasEdge>) transform,
  ) {
    final currentEdges = _ref.read(documentEdgesProvider);
    final transformedEdges = transform(currentEdges);
    if (identical(currentEdges, transformedEdges)) return;
    _ref.read(documentEdgesProvider.notifier).setEdges(transformedEdges);
  }

  void updateNode(CanvasNode updated, {CanvasNode? historyFrom}) {
    final oldNode =
        historyFrom ??
        state.firstWhere((n) => n.id == updated.id, orElse: () => updated);
    final mermaidSource = _mermaidSourceForNode(updated.id);
    final additionalOldNodes = <CanvasNode>[];
    final additionalNewNodes = <CanvasNode>[];
    final additionalNodeIndexes = <String, int>{};
    final oldById = <String, CanvasNode>{updated.id: oldNode};
    final newById = <String, CanvasNode>{updated.id: updated};
    final pendingParentIds = <String>[updated.id];

    void setAdditionalNode(CanvasNode oldChild, CanvasNode newChild) {
      final existingIndex = additionalNodeIndexes[oldChild.id];
      if (existingIndex == null) {
        additionalNodeIndexes[oldChild.id] = additionalOldNodes.length;
        additionalOldNodes.add(oldChild);
        additionalNewNodes.add(newChild);
      } else {
        additionalNewNodes[existingIndex] = newChild;
      }
    }

    while (pendingParentIds.isNotEmpty) {
      final parentId = pendingParentIds.removeAt(0);
      final oldParent = oldById[parentId];
      final newParent = newById[parentId];
      if (oldParent == null || newParent == null) continue;

      for (final child in state.where((node) => node.parentId == parentId)) {
        if (oldById.containsKey(child.id)) continue;
        final CanvasNode resolved;
        if (child.constraints != null) {
          resolved = CanvasConstraintEngine.resolve(
            child,
            oldParent: oldParent.bounds,
            newParent: newParent.bounds,
          );
        } else {
          final dx = newParent.x - oldParent.x;
          final dy = newParent.y - oldParent.y;
          if (dx == 0 && dy == 0) continue;
          resolved = child.copyWith(x: child.x + dx, y: child.y + dy);
        }
        if (resolved.toJson().toString() == child.toJson().toString()) continue;
        oldById[child.id] = child;
        newById[child.id] = resolved;
        setAdditionalNode(child, resolved);
        pendingParentIds.add(child.id);
      }
    }

    final rotationDelta = _shortestRotationDelta(
      oldNode.rotation,
      updated.rotation,
    );
    if (oldNode.type == NodeType.frame &&
        updated.type == NodeType.frame &&
        rotationDelta.abs() > 0.0000001) {
      final frameCenter = oldNode.bounds.center;
      for (final descendant in _descendantsOf(updated.id)) {
        final oldDescendant = oldById[descendant.id] ?? descendant;
        final baseDescendant = newById[descendant.id] ?? descendant;
        final rotatedDescendant = CanvasTransformEngine.rotateNodeAround(
          baseDescendant,
          center: frameCenter,
          radians: rotationDelta,
        );
        oldById[descendant.id] = oldDescendant;
        newById[descendant.id] = rotatedDescendant;
        setAdditionalNode(oldDescendant, rotatedDescendant);
      }
    }

    if (mermaidSource != null && mermaidSource.id != updated.id) {
      final payload = mermaidSource.payload;
      if (payload is MermaidPayload &&
          payload.conversionStatus != MermaidConversionStatus.nativeEdited) {
        additionalOldNodes.add(mermaidSource);
        additionalNewNodes.add(
          mermaidSource.copyWith(
            payload: payload.copyWith(
              conversionStatus: MermaidConversionStatus.nativeEdited,
            ),
          ),
        );
      }
    }
    final updatedComponent = updated.payload;
    if (updated.type == NodeType.component &&
        updatedComponent is ComponentPayload &&
        updatedComponent.isMaster) {
      final availableMasters = [
        ...state.where((node) => node.id != updated.id),
        updated,
      ];
      final masterId = ComponentInstanceFactory.componentId(updated);
      for (final instance in state) {
        final instancePayload = instance.payload;
        if (instance.id == updated.id ||
            instance.type != NodeType.component ||
            instancePayload is! ComponentPayload ||
            instancePayload.isMaster ||
            instancePayload.masterComponentId != masterId) {
          continue;
        }
        final synchronized = ComponentInstanceFactory.synchronizeInstance(
          instance,
          master: updated,
          availableMasters: availableMasters,
        );
        if (synchronized.toJson().toString() == instance.toJson().toString()) {
          continue;
        }
        setAdditionalNode(instance, synchronized);
      }
    }
    final changedTargetIds = newById.keys.toSet();
    final updatedNodeMap = {
      for (final node in state) node.id: newById[node.id] ?? node,
    };
    for (final candidate in state) {
      if (oldById.containsKey(candidate.id)) continue;
      final synced = ConnectorRouter.syncSingleBoundArrowNode(
        candidate,
        nodeMap: updatedNodeMap,
        changedTargetIds: changedTargetIds,
      );
      if (synced != null) {
        oldById[candidate.id] = candidate;
        newById[candidate.id] = synced;
        setAdditionalNode(candidate, synced);
      }
    }
    _ref.read(nodeHistoryProvider.notifier).recordSnapshot(oldNode);
    for (final node in additionalOldNodes) {
      _ref.read(nodeHistoryProvider.notifier).recordSnapshot(node);
    }
    executeCommand(
      UpdateNodeCommand(
        oldNode: oldNode,
        newNode: updated,
        additionalOldNodes: additionalOldNodes,
        additionalNewNodes: additionalNewNodes,
      ),
    );
  }

  CanvasNode? createComponentInstance(String masterNodeId, {Offset? origin}) {
    final master = state.where((node) => node.id == masterNodeId).firstOrNull;
    final payload = master?.payload;
    if (master == null ||
        master.type != NodeType.component ||
        payload is! ComponentPayload ||
        !payload.isMaster) {
      return null;
    }
    final nextOrigin = origin ?? Offset(master.x + master.width + 32, master.y);
    final instance = ComponentInstanceFactory.createInstance(
      master,
      origin: nextOrigin,
    );
    executeCommand(CreateNodesCommand(nodes: [instance]));
    return instance;
  }

  void pushComponentInstanceChangesToMaster(String instanceNodeId) {
    final instance = state
        .where((node) => node.id == instanceNodeId)
        .firstOrNull;
    final instancePayload = instance?.payload;
    if (instance == null ||
        instance.type != NodeType.component ||
        instancePayload is! ComponentPayload ||
        instancePayload.isMaster) {
      return;
    }
    final master = state
        .where(
          (node) =>
              node.type == NodeType.component &&
              node.payload is ComponentPayload &&
              (node.payload as ComponentPayload).isMaster &&
              (node.id == instancePayload.masterComponentId ||
                  ComponentInstanceFactory.componentId(node) ==
                      instancePayload.masterComponentId),
        )
        .firstOrNull;
    if (master == null) return;

    final pushed = ComponentInstanceFactory.pushChangesToMaster(
      instance: instance,
      master: master,
      availableMasters: state,
    );
    final availableMasters = [
      ...state.where((node) => node.id != master.id),
      pushed.master,
    ];
    final masterId = ComponentInstanceFactory.componentId(pushed.master);
    final additionalOldNodes = <CanvasNode>[];
    final additionalNewNodes = <CanvasNode>[];
    if (pushed.instance.toJson().toString() != instance.toJson().toString()) {
      additionalOldNodes.add(instance);
      additionalNewNodes.add(pushed.instance);
    }
    for (final sibling in state) {
      final siblingPayload = sibling.payload;
      if (sibling.id == master.id ||
          sibling.id == instance.id ||
          sibling.type != NodeType.component ||
          siblingPayload is! ComponentPayload ||
          siblingPayload.isMaster ||
          siblingPayload.masterComponentId != masterId) {
        continue;
      }
      final rebased = ComponentInstanceFactory.rebaseNestedInstanceOverrides(
        sibling,
        previousMaster: master,
        nextMaster: pushed.master,
      );
      final synchronized = ComponentInstanceFactory.synchronizeInstance(
        rebased,
        master: pushed.master,
        availableMasters: availableMasters,
      );
      if (synchronized.toJson().toString() == sibling.toJson().toString()) {
        continue;
      }
      additionalOldNodes.add(sibling);
      additionalNewNodes.add(synchronized);
    }
    _ref.read(nodeHistoryProvider.notifier).recordSnapshot(master);
    for (final node in additionalOldNodes) {
      _ref.read(nodeHistoryProvider.notifier).recordSnapshot(node);
    }
    executeCommand(
      UpdateNodeCommand(
        oldNode: master,
        newNode: pushed.master,
        additionalOldNodes: additionalOldNodes,
        additionalNewNodes: additionalNewNodes,
      ),
    );
  }

  void detachComponentInstance(String nodeId) {
    final instance = state.where((node) => node.id == nodeId).firstOrNull;
    final payload = instance?.payload;
    if (instance == null ||
        instance.type != NodeType.component ||
        payload is! ComponentPayload ||
        payload.isMaster) {
      return;
    }

    final frame = instance.copyWith(
      type: NodeType.frame,
      payload: FramePayload(
        name: payload.componentName,
        background: payload.backgroundColor,
        cornerRadius: payload.cornerRadius,
        borderColor: payload.borderColor,
        borderWidth: payload.borderWidth,
        clipContent: payload.clipContent,
      ),
    );
    final children = ComponentInstanceFactory.materializedChildren(instance);
    final commands = <EditorCommand>[
      UpdateNodeCommand(oldNode: instance, newNode: frame),
      if (children.isNotEmpty) CreateNodesCommand(nodes: children),
    ];
    _ref.read(nodeHistoryProvider.notifier).recordSnapshot(instance);
    executeCommand(
      CompositeEditorCommand(
        label: 'Detach component instance',
        commands: commands,
      ),
    );
  }

  List<CanvasNode> _descendantsOf(String rootId) {
    final descendants = <CanvasNode>[];
    final pendingParentIds = <String>[rootId];
    final visited = <String>{rootId};

    while (pendingParentIds.isNotEmpty) {
      final parentId = pendingParentIds.removeAt(0);
      for (final node in state) {
        if (node.parentId != parentId || !visited.add(node.id)) continue;
        descendants.add(node);
        pendingParentIds.add(node.id);
      }
    }
    return descendants;
  }

  double _shortestRotationDelta(double from, double to) {
    if (!from.isFinite || !to.isFinite) return 0.0;
    var delta = (to - from) % (2 * math.pi);
    if (delta > math.pi) delta -= 2 * math.pi;
    if (delta < -math.pi) delta += 2 * math.pi;
    return delta;
  }

  void updateEdge(CanvasEdge updated) {
    if (!_isValidEdgeGeometry(updated)) return;
    final edges = _ref.read(documentEdgesProvider);
    final oldEdge = edges.where((edge) => edge.id == updated.id).firstOrNull;
    if (oldEdge == null ||
        oldEdge.toJson().toString() == updated.toJson().toString()) {
      return;
    }

    final mermaidSource = _mermaidSourceForEdge(oldEdge.id);
    CanvasNode? oldMermaidSource;
    CanvasNode? newMermaidSource;
    if (mermaidSource != null) {
      final payload = mermaidSource.payload as MermaidPayload;
      if (payload.conversionStatus != MermaidConversionStatus.nativeEdited) {
        oldMermaidSource = mermaidSource;
        newMermaidSource = mermaidSource.copyWith(
          payload: payload.copyWith(
            conversionStatus: MermaidConversionStatus.nativeEdited,
          ),
        );
        _ref.read(nodeHistoryProvider.notifier).recordSnapshot(mermaidSource);
      }
    }

    executeCommand(
      UpdateEdgeCommand(
        oldEdge: oldEdge,
        newEdge: updated,
        oldMermaidSource: oldMermaidSource,
        newMermaidSource: newMermaidSource,
      ),
    );
  }

  bool _isValidEdgeGeometry(CanvasEdge edge) {
    bool validPoint(Offset? point) =>
        point == null || (point.dx.isFinite && point.dy.isFinite);
    return edge.waypoints.length <= CanvasEdge.maxWaypoints &&
        validPoint(edge.sourcePoint) &&
        validPoint(edge.targetPoint) &&
        edge.waypoints.every(validPoint);
  }

  CanvasNode? _mermaidSourceForEdge(String edgeId) {
    for (final node in state) {
      if (node.type != NodeType.mermaid || node.payload is! MermaidPayload) {
        continue;
      }
      final payload = node.payload as MermaidPayload;
      if (payload.renderMode != MermaidRenderMode.native ||
          !payload.nativeEdgeIds.contains(edgeId)) {
        continue;
      }
      final edge = _ref
          .read(documentEdgesProvider)
          .where((candidate) => candidate.id == edgeId)
          .firstOrNull;
      if (edge == null ||
          edge.mermaidSourceId == null ||
          edge.mermaidSourceId == node.id) {
        return node;
      }
    }
    return null;
  }

  /// Updates derived render data without creating an editor undo step.
  ///
  /// Mermaid SVG is a cache artifact, not a user edit. Keeping it out of the
  /// command history prevents every asynchronous render from consuming an
  /// undo slot while still notifying autosave and canvas listeners.
  void updateDerivedNode(CanvasNode updated) {
    final index = state.indexWhere((node) => node.id == updated.id);
    if (index < 0) return;
    if (state[index].toJson().toString() == updated.toJson().toString()) return;

    final next = List<CanvasNode>.from(state)..[index] = updated;
    state = List<CanvasNode>.unmodifiable(next);
  }

  Future<MermaidConversionResult> convertMermaidNodeAsync(String nodeId) =>
      _convertMermaidNodeAsync(nodeId, regenerate: false);

  Future<MermaidConversionResult> regenerateMermaidNodeAsync(String nodeId) =>
      _convertMermaidNodeAsync(nodeId, regenerate: true);

  Future<MermaidConversionResult> _convertMermaidNodeAsync(
    String nodeId, {
    required bool regenerate,
  }) async {
    if (!_mermaidConversionsInFlight.add(nodeId)) {
      return const MermaidConversionResult.failure(
        MermaidDiagnostic(
          code: 'CONVERSION_IN_PROGRESS',
          message: 'This Mermaid diagram is already being converted.',
          severity: MermaidDiagnosticSeverity.info,
        ),
      );
    }
    _publishMermaidConversionState();

    try {
      final source = _mermaidSourceForNode(nodeId);
      if (source == null || source.id != nodeId) {
        return const MermaidConversionResult.failure(
          MermaidDiagnostic(
            code: 'MERMAID_SOURCE_NOT_FOUND',
            message: 'The selected object is not a Mermaid source node.',
          ),
        );
      }
      final payload = source.payload as MermaidPayload;
      if (regenerate && payload.renderMode != MermaidRenderMode.native) {
        return const MermaidConversionResult.failure(
          MermaidDiagnostic(
            code: 'NOT_NATIVE',
            message: 'Only a native Mermaid graph can be regenerated.',
            severity: MermaidDiagnosticSeverity.info,
          ),
        );
      }
      if (!regenerate && payload.renderMode == MermaidRenderMode.native) {
        return const MermaidConversionResult.failure(
          MermaidDiagnostic(
            code: 'ALREADY_NATIVE',
            message:
                'This Mermaid source is already converted to native objects.',
            severity: MermaidDiagnosticSeverity.info,
          ),
        );
      }

      final revision = payload.sourceRevision;
      final signature = _mermaidSourceSignature(payload);
      final config = MermaidRenderConfig(
        theme: payload.theme,
        direction: payload.direction,
        overrides: payload.config,
      );
      final cachedSvg = _matchingMermaidSvg(payload, config);
      final result = await MermaidNativeConverter(
        renderer: _mermaidRenderer,
      ).convert(source, cachedSvg: cachedSvg);

      final current = state.where((node) => node.id == nodeId).firstOrNull;
      if (current == null || current.payload is! MermaidPayload) {
        return const MermaidConversionResult.failure(
          MermaidDiagnostic(
            code: 'STALE_CONVERSION',
            message: 'The Mermaid source changed before conversion completed.',
          ),
        );
      }
      final currentPayload = current.payload as MermaidPayload;
      if (_mermaidSourceSignature(currentPayload) != signature ||
          currentPayload.sourceRevision != revision ||
          (regenerate &&
              currentPayload.renderMode != MermaidRenderMode.native) ||
          (!regenerate &&
              currentPayload.renderMode == MermaidRenderMode.native)) {
        return const MermaidConversionResult.failure(
          MermaidDiagnostic(
            code: 'STALE_CONVERSION',
            message: 'The Mermaid source changed before conversion completed.',
          ),
        );
      }
      if (!result.isSuccess) return result;
      return _commitMermaidConversion(
        source: current,
        result: result,
        action: regenerate ? 'Regenerate' : 'Convert',
        replaceExisting: regenerate,
      );
    } finally {
      _mermaidConversionsInFlight.remove(nodeId);
      _publishMermaidConversionState();
    }
  }

  void _publishMermaidConversionState() {
    _ref.read(mermaidConversionInFlightProvider.notifier).state =
        Set<String>.unmodifiable(_mermaidConversionsInFlight);
  }

  String? _matchingMermaidSvg(
    MermaidPayload payload,
    MermaidRenderConfig config,
  ) {
    final svg = payload.cachedSvg;
    if (svg == null || svg.isEmpty) return null;
    if (payload.cachedSvgRevision != payload.sourceRevision ||
        payload.cachedSvgConfigKey != config.cacheKey ||
        (_mermaidRenderer.rendererVersion != null &&
            payload.rendererVersion != _mermaidRenderer.rendererVersion)) {
      return null;
    }
    return svg;
  }

  String _mermaidSourceSignature(MermaidPayload payload) => jsonEncode({
    'source': payload.source,
    'revision': payload.sourceRevision,
    'theme': payload.theme.value,
    'direction': payload.direction?.value,
    'config': MermaidRenderConfig(overrides: payload.config).safeOverrides,
  });

  MermaidConversionResult _commitMermaidConversion({
    required CanvasNode source,
    required MermaidConversionResult result,
    required String action,
    required bool replaceExisting,
  }) {
    final oldNodeIds = replaceExisting
        ? _ownedMermaidNodeIds(source)
        : <String>{};
    final oldEdgeIds = replaceExisting
        ? _ownedMermaidEdgeIds(source)
        : <String>{};
    if (_hasMermaidIdConflict(
      result,
      ignoring: {...oldNodeIds, ...oldEdgeIds, source.id},
    )) {
      return const MermaidConversionResult.failure(
        MermaidDiagnostic(
          code: 'MERMAID_ID_CONFLICT',
          message: 'The generated Mermaid object IDs are already in use.',
        ),
      );
    }

    final payload = source.payload as MermaidPayload;
    final renderedSvg = result.renderedSvg;
    final renderConfig = MermaidRenderConfig(
      theme: payload.theme,
      direction: payload.direction,
      overrides: payload.config,
    );
    final nextSource = source.copyWith(
      visible: false,
      payload: payload.copyWith(
        diagramType: result.diagramType,
        renderMode: MermaidRenderMode.native,
        conversionStatus: MermaidConversionStatus.converted,
        nativeNodeIds: result.nativeNodeIds,
        nativeEdgeIds: result.nativeEdgeIds,
        cachedSvg: renderedSvg ?? payload.cachedSvg,
        cachedSvgRevision: renderedSvg == null
            ? payload.cachedSvgRevision
            : payload.sourceRevision,
        cachedSvgConfigKey: renderedSvg == null
            ? payload.cachedSvgConfigKey
            : renderConfig.cacheKey,
        rendererVersion: renderedSvg == null
            ? payload.rendererVersion
            : _mermaidRenderer.rendererVersion,
        lastError: null,
      ),
    );
    final remainingNodes = replaceExisting
        ? state.where((node) => !oldNodeIds.contains(node.id)).toList()
        : List<CanvasNode>.from(state);
    final remainingEdges = replaceExisting
        ? _ref
              .read(documentEdgesProvider)
              .where(
                (edge) =>
                    !oldEdgeIds.contains(edge.id) &&
                    !oldNodeIds.contains(edge.sourceNodeId) &&
                    !oldNodeIds.contains(edge.targetNodeId),
              )
              .toList()
        : List<CanvasEdge>.from(_ref.read(documentEdgesProvider));
    final generatedNodes = _withMermaidZOrder(result.nodes, remainingNodes);
    final nextNodes = [
      for (final node in remainingNodes)
        node.id == source.id ? nextSource : node,
      ...generatedNodes,
    ];
    _executeMermaidLifecycle(
      action: action,
      source: source,
      afterNodes: nextNodes,
      afterEdges: [...remainingEdges, ...result.edges],
    );
    return result;
  }

  MermaidConversionResult convertMermaidNode(String nodeId) {
    final source = _mermaidSourceForNode(nodeId);
    if (source == null || source.id != nodeId) {
      return const MermaidConversionResult.failure(
        MermaidDiagnostic(
          code: 'MERMAID_SOURCE_NOT_FOUND',
          message: 'The selected object is not a Mermaid source node.',
        ),
      );
    }
    final payload = source.payload as MermaidPayload;
    if (payload.renderMode == MermaidRenderMode.native) {
      return const MermaidConversionResult.failure(
        MermaidDiagnostic(
          code: 'ALREADY_NATIVE',
          message:
              'This Mermaid source is already converted to native objects.',
          severity: MermaidDiagnosticSeverity.info,
        ),
      );
    }

    final config = MermaidRenderConfig(
      theme: payload.theme,
      direction: payload.direction,
      overrides: payload.config,
    );
    final cachedSvg = _matchingMermaidSvg(payload, config);
    if (cachedSvg == null) {
      return const MermaidConversionResult.failure(
        MermaidDiagnostic(
          code: 'ASYNC_CONVERSION_REQUIRED',
          message:
              'Mermaid conversion requires a current rendered preview. Use the async conversion action.',
          severity: MermaidDiagnosticSeverity.info,
        ),
      );
    }
    final result = MermaidSvgNativeConverter.convert(source, cachedSvg);
    if (!result.isSuccess) return result;
    if (_hasMermaidIdConflict(result)) {
      return const MermaidConversionResult.failure(
        MermaidDiagnostic(
          code: 'MERMAID_ID_CONFLICT',
          message: 'The generated Mermaid object IDs are already in use.',
        ),
      );
    }

    final nextSource = source.copyWith(
      visible: false,
      payload: payload.copyWith(
        diagramType: 'flowchart',
        renderMode: MermaidRenderMode.native,
        conversionStatus: MermaidConversionStatus.converted,
        nativeNodeIds: result.nativeNodeIds,
        nativeEdgeIds: result.nativeEdgeIds,
        lastError: null,
      ),
    );
    final generatedNodes = _withMermaidZOrder(result.nodes, state);
    final nextNodes = [
      for (final node in state) node.id == source.id ? nextSource : node,
      ...generatedNodes,
    ];
    final nextEdges = [..._ref.read(documentEdgesProvider), ...result.edges];
    _executeMermaidLifecycle(
      action: 'Convert',
      source: source,
      afterNodes: nextNodes,
      afterEdges: nextEdges,
    );
    return result;
  }

  MermaidConversionResult regenerateMermaidNode(String nodeId) {
    final source = _mermaidSourceForNode(nodeId);
    if (source == null || source.id != nodeId) {
      return const MermaidConversionResult.failure(
        MermaidDiagnostic(
          code: 'MERMAID_SOURCE_NOT_FOUND',
          message: 'The Mermaid source node could not be found.',
        ),
      );
    }
    final payload = source.payload as MermaidPayload;
    if (payload.renderMode != MermaidRenderMode.native) {
      return const MermaidConversionResult.failure(
        MermaidDiagnostic(
          code: 'NOT_NATIVE',
          message: 'Only a native Mermaid graph can be regenerated.',
          severity: MermaidDiagnosticSeverity.info,
        ),
      );
    }

    final config = MermaidRenderConfig(
      theme: payload.theme,
      direction: payload.direction,
      overrides: payload.config,
    );
    final cachedSvg = _matchingMermaidSvg(payload, config);
    if (cachedSvg == null) {
      return const MermaidConversionResult.failure(
        MermaidDiagnostic(
          code: 'ASYNC_CONVERSION_REQUIRED',
          message:
              'Mermaid regeneration requires a current rendered preview. Use the async regeneration action.',
          severity: MermaidDiagnosticSeverity.info,
        ),
      );
    }
    final result = MermaidSvgNativeConverter.convert(source, cachedSvg);
    if (!result.isSuccess) return result;

    final oldNodeIds = _ownedMermaidNodeIds(source);
    final oldEdgeIds = _ownedMermaidEdgeIds(source);
    if (_hasMermaidIdConflict(
      result,
      ignoring: {...oldNodeIds, ...oldEdgeIds, source.id},
    )) {
      return const MermaidConversionResult.failure(
        MermaidDiagnostic(
          code: 'MERMAID_ID_CONFLICT',
          message: 'The generated Mermaid object IDs are already in use.',
        ),
      );
    }

    final remainingNodes = state
        .where((node) => !oldNodeIds.contains(node.id))
        .toList();
    final remainingEdges = _ref
        .read(documentEdgesProvider)
        .where(
          (edge) =>
              !oldEdgeIds.contains(edge.id) &&
              !oldNodeIds.contains(edge.sourceNodeId) &&
              !oldNodeIds.contains(edge.targetNodeId),
        )
        .toList();
    final nextSource = source.copyWith(
      visible: false,
      payload: payload.copyWith(
        diagramType: 'flowchart',
        renderMode: MermaidRenderMode.native,
        conversionStatus: MermaidConversionStatus.converted,
        nativeNodeIds: result.nativeNodeIds,
        nativeEdgeIds: result.nativeEdgeIds,
        lastError: null,
      ),
    );
    final generatedNodes = _withMermaidZOrder(result.nodes, remainingNodes);
    final nextNodes = [
      for (final node in remainingNodes)
        node.id == source.id ? nextSource : node,
      ...generatedNodes,
    ];
    final nextEdges = [...remainingEdges, ...result.edges];
    _executeMermaidLifecycle(
      action: 'Regenerate',
      source: source,
      afterNodes: nextNodes,
      afterEdges: nextEdges,
    );
    return result;
  }

  MermaidConversionResult revertMermaidToSource(String nodeId) {
    final source = _mermaidSourceForNode(nodeId);
    if (source == null || source.id != nodeId) {
      return const MermaidConversionResult.failure(
        MermaidDiagnostic(
          code: 'MERMAID_SOURCE_NOT_FOUND',
          message: 'The Mermaid source node could not be found.',
        ),
      );
    }
    final payload = source.payload as MermaidPayload;
    if (payload.renderMode != MermaidRenderMode.native) {
      return const MermaidConversionResult.failure(
        MermaidDiagnostic(
          code: 'NOT_NATIVE',
          message: 'This Mermaid node is already in source mode.',
          severity: MermaidDiagnosticSeverity.info,
        ),
      );
    }

    final nativeNodeIds = _ownedMermaidNodeIds(source);
    final nativeEdgeIds = _ownedMermaidEdgeIds(source);
    final nextSource = source.copyWith(
      visible: true,
      payload: payload.copyWith(
        renderMode: MermaidRenderMode.sourcePreview,
        conversionStatus: MermaidConversionStatus.notConverted,
        nativeNodeIds: const [],
        nativeEdgeIds: const [],
      ),
    );
    final nextNodes = [
      for (final node in state)
        if (node.id == source.id)
          nextSource
        else if (!nativeNodeIds.contains(node.id))
          node,
    ];
    final nextEdges = _ref
        .read(documentEdgesProvider)
        .where(
          (edge) =>
              !nativeEdgeIds.contains(edge.id) &&
              !nativeNodeIds.contains(edge.sourceNodeId) &&
              !nativeNodeIds.contains(edge.targetNodeId),
        )
        .toList();
    _executeMermaidLifecycle(
      action: 'Revert',
      source: source,
      afterNodes: nextNodes,
      afterEdges: nextEdges,
    );
    return const MermaidConversionResult();
  }

  void updateMermaidSource(String nodeId, MermaidPayload updatedPayload) {
    final source = _mermaidSourceForNode(nodeId);
    if (source == null || source.id != nodeId) return;
    final currentPayload = source.payload as MermaidPayload;
    if (MermaidSourceLimits.validate(updatedPayload.source) != null) return;
    if (currentPayload.renderMode != MermaidRenderMode.native ||
        updatedPayload.renderMode == MermaidRenderMode.native) {
      updateNode(source.copyWith(payload: updatedPayload));
      return;
    }

    final nativeNodeIds = currentPayload.nativeNodeIds.toSet();
    final nativeEdgeIds = currentPayload.nativeEdgeIds.toSet();
    final nextSource = source.copyWith(visible: true, payload: updatedPayload);
    final nextNodes = [
      for (final node in state)
        if (node.id == source.id)
          nextSource
        else if (!nativeNodeIds.contains(node.id))
          node,
    ];
    final nextEdges = _ref
        .read(documentEdgesProvider)
        .where(
          (edge) =>
              !nativeEdgeIds.contains(edge.id) &&
              !nativeNodeIds.contains(edge.sourceNodeId) &&
              !nativeNodeIds.contains(edge.targetNodeId),
        )
        .toList();
    _executeMermaidLifecycle(
      action: 'Edit Source',
      source: source,
      afterNodes: nextNodes,
      afterEdges: nextEdges,
    );
  }

  CanvasNode? _mermaidSourceForNode(String nodeId) {
    for (final node in state) {
      if (node.type != NodeType.mermaid || node.payload is! MermaidPayload) {
        continue;
      }
      if (node.id == nodeId || _ownedMermaidNodeIds(node).contains(nodeId)) {
        return node;
      }
    }
    return null;
  }

  Set<String> _ownedMermaidNodeIds(CanvasNode source) {
    final payload = source.payload as MermaidPayload;
    return payload.nativeNodeIds
        .where(
          (id) => state.any(
            (node) => node.id == id && _isOwnedMermaidNode(node, source.id, id),
          ),
        )
        .toSet();
  }

  Set<String> _ownedMermaidEdgeIds(CanvasNode source) {
    final payload = source.payload as MermaidPayload;
    final edges = _ref.read(documentEdgesProvider);
    return payload.nativeEdgeIds
        .where(
          (id) => edges.any(
            (edge) => edge.id == id && _isOwnedMermaidEdge(edge, source.id, id),
          ),
        )
        .toSet();
  }

  bool _isOwnedMermaidNode(CanvasNode node, String sourceId, String id) {
    final prefix = '${sourceId}__mermaid_node_';
    final generatedId =
        id.startsWith(prefix) &&
        int.tryParse(id.substring(prefix.length)) != null;
    return generatedId &&
        (node.mermaidSourceId == sourceId || node.mermaidSourceId == null);
  }

  bool _isOwnedMermaidEdge(CanvasEdge edge, String sourceId, String id) {
    final prefix = '${sourceId}__mermaid_edge_';
    final generatedId =
        id.startsWith(prefix) &&
        int.tryParse(id.substring(prefix.length)) != null;
    return generatedId &&
        (edge.mermaidSourceId == sourceId || edge.mermaidSourceId == null);
  }

  bool _hasMermaidIdConflict(
    MermaidConversionResult result, {
    Set<String> ignoring = const {},
  }) {
    final usedNodeIds = state.map((node) => node.id).toSet();
    final usedEdgeIds = _ref
        .read(documentEdgesProvider)
        .map((edge) => edge.id)
        .toSet();
    return result.nativeNodeIds.any(
          (id) => usedNodeIds.contains(id) && !ignoring.contains(id),
        ) ||
        result.nativeEdgeIds.any(
          (id) => usedEdgeIds.contains(id) && !ignoring.contains(id),
        );
  }

  List<CanvasNode> _withMermaidZOrder(
    List<CanvasNode> generated,
    List<CanvasNode> existing,
  ) {
    final nextZ = existing.isEmpty
        ? 0
        : existing.map((node) => node.zIndex).reduce(math.max) + 1;
    return [
      for (var index = 0; index < generated.length; index++)
        generated[index].copyWith(zIndex: nextZ + index),
    ];
  }

  void _executeMermaidLifecycle({
    required String action,
    required CanvasNode source,
    required List<CanvasNode> afterNodes,
    required List<CanvasEdge> afterEdges,
  }) {
    _ref.read(nodeHistoryProvider.notifier).recordSnapshot(source);
    executeCommand(
      MermaidLifecycleCommand(
        action: action,
        beforeNodes: List<CanvasNode>.unmodifiable(state),
        afterNodes: List<CanvasNode>.unmodifiable(afterNodes),
        beforeEdges: List<CanvasEdge>.unmodifiable(
          _ref.read(documentEdgesProvider),
        ),
        afterEdges: List<CanvasEdge>.unmodifiable(afterEdges),
      ),
    );
  }

  /// Grows block-flow ancestor frames vertically so newly inserted
  /// content remains visible inside its containing sections.
  void _expandBlockAncestors(CanvasNode node) {
    var parentId = node.parentId;
    final seen = <String>{};
    while (parentId != null && seen.add(parentId)) {
      final parent = state.where((n) => n.id == parentId).firstOrNull;
      if (parent == null || parent.locked || parent.payload is! FramePayload) {
        break;
      }
      final style = parent.payload.effectiveStackiStyle;
      if (style.display != StackiDisplay.block || style.heightCss != null) {
        break;
      }
      final frame = parent.payload as FramePayload;
      final siblings = state
          .where((n) => n.parentId == parentId && n.visible)
          .toList();
      final gap = style.gridGapY ?? style.gridGap ?? frame.itemSpacing;
      final height =
          siblings.fold<double>(frame.paddingTop + frame.paddingBottom, (
            sum,
            child,
          ) {
            final css = child.payload.effectiveStackiStyle;
            return sum + child.height + css.marginTop + css.marginBottom;
          }) +
          math.max(0, siblings.length - 1) * gap;
      if (height <= parent.height) break;
      executeCommand(
        UpdateNodeCommand(
          oldNode: parent,
          newNode: parent.copyWith(height: height),
        ),
      );
      parentId = parent.parentId;
    }
  }

  /// Inserts a pre-built multi-node hierarchy (e.g., Hero/Navbar/Feature Grid)
  /// without geometric reparenting, reflowing enclosing frames cleanly.
  void insertSectionTree(
    List<CanvasNode> nodes, {
    String transactionName = 'Insert section',
    String? activePageId,
  }) {
    if (nodes.isEmpty) return;
    var z = state.fold<int>(-1, (acc, n) => math.max(acc, n.zIndex));
    final ownsTransaction = _transactionCommands == null;
    if (ownsTransaction) beginTransaction(name: transactionName);
    CanvasNode? root;
    for (final node in nodes) {
      root ??= node;
      final resolvedPage = node.pageId ?? activePageId ?? _activePageId;
      executeCommand(
        CreateNodeCommand(node.copyWith(zIndex: ++z, pageId: resolvedPage)),
      );
    }
    if (root != null) {
      _expandBlockAncestors(root);
    }
    _reflowAutoLayoutFrames();
    if (ownsTransaction) commitTransaction();
  }

  /// Insert into an explicit page hierarchy. Geometric capture here would
  /// reparent overlapping siblings when adding a new container.
  void insertPageElement(
    CanvasNode node, {
    String? afterId,
    CanvasNode? newBody,
    List<CanvasNode> children = const [],
  }) {
    final maxZ = state.fold<int>(-1, (z, n) => math.max(z, n.zIndex));
    final page = node.pageId ?? _activePageId;
    final ownsTransaction = _transactionCommands == null;
    if (ownsTransaction) beginTransaction(name: 'Insert page element');
    var z = maxZ;
    if (newBody != null) {
      executeCommand(
        CreateNodeCommand(newBody.copyWith(zIndex: ++z, pageId: page)),
      );
    }
    executeCommand(
      CreateNodeCommand(
        node.copyWith(zIndex: z + 1, pageId: page),
        afterId: afterId,
      ),
    );
    for (final (index, child) in children.indexed) {
      executeCommand(
        CreateNodeCommand(
          child.copyWith(
            zIndex: z + 2 + index,
            pageId: page,
            parentId: node.id,
          ),
        ),
      );
    }
    _expandBlockAncestors(node);
    _reflowAutoLayoutFrames();
    if (ownsTransaction) commitTransaction();
  }

  void addNode(CanvasNode node, {bool adoptContainedNodes = true}) {
    final maxZ = state.isEmpty
        ? 0
        : state.map((n) => n.zIndex).reduce(math.max) + 1;
    final nodeWithTopZ = node.copyWith(zIndex: maxZ);
    final pageScopedNode = nodeWithTopZ.pageId == null && _activePageId != null
        ? nodeWithTopZ.copyWith(pageId: _activePageId)
        : nodeWithTopZ;
    final resolved = adoptContainedNodes
        ? _resolveContainingParent(pageScopedNode)
        : pageScopedNode;

    if (adoptContainedNodes && resolved.type == NodeType.frame) {
      final existingParentIds = CanvasSelectionMath.effectiveParentIds(state);
      final containedNodes = state
          .where((candidate) {
            if (candidate.id == resolved.id ||
                existingParentIds[candidate.id] != resolved.parentId ||
                (candidate.pageId != null &&
                    resolved.pageId != null &&
                    candidate.pageId != resolved.pageId)) {
              return false;
            }
            return CanvasSelectionMath.frameContainsPoint(
              resolved,
              candidate.bounds.center,
            );
          })
          .toList(growable: false);

      if (containedNodes.isNotEmpty) {
        executeCommand(
          CompositeEditorCommand(
            label: 'Create Frame',
            commands: [
              CreateNodeCommand(resolved),
              ReassignParentCommand(
                childrenWithOldParent: containedNodes,
                childrenWithNewParent: containedNodes
                    .map((child) => child.copyWith(parentId: resolved.id))
                    .toList(growable: false),
              ),
            ],
          ),
        );
        return;
      }
    }

    executeCommand(CreateNodeCommand(resolved));
  }

  void reparentNodes() {
    final changedOld = <CanvasNode>[];
    final changedNew = <CanvasNode>[];
    final nodesById = {for (final node in state) node.id: node};
    for (final node in state) {
      final currentParent = node.parentId == null
          ? null
          : nodesById[node.parentId];
      if (currentParent != null && currentParent.type != NodeType.frame) {
        continue;
      }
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
    final replacements = _autoLayoutReplacements(state);
    if (replacements.isEmpty) return;
    executeCommand(
      ReplaceNodesCommand(
        label: 'Reflow nested auto-layout',
        beforeNodes: replacements.map((entry) => entry.$1).toList(),
        afterNodes: replacements.map((entry) => entry.$2).toList(),
        beforeEdges: _ref.read(documentEdgesProvider),
        afterEdges: _ref.read(documentEdgesProvider),
      ),
    );
  }

  void applyAutoLayoutToFrame(String frameId) {
    state.firstWhere(
      (node) => node.id == frameId,
      orElse: () => throw Exception('Frame not found'),
    );
    final nextState = _reflowAutoLayoutState(state);
    final changes = _nodeChanges(state, nextState);
    if (changes.isEmpty) return;
    executeCommand(
      ReplaceNodesCommand(
        label: 'Apply auto-layout',
        beforeNodes: changes.map((change) => change.$1).toList(),
        afterNodes: changes.map((change) => change.$2).toList(),
        beforeEdges: _ref.read(documentEdgesProvider),
        afterEdges: _ref.read(documentEdgesProvider),
      ),
    );
  }

  void updateFrameLayout(String frameId, FramePayload nextPayload) {
    final frame = state.firstWhere(
      (node) => node.id == frameId && node.type == NodeType.frame,
      orElse: () => throw ArgumentError('Frame not found'),
    );
    final nextFrame = frame.copyWith(payload: nextPayload);
    final proposed = state
        .map((node) => node.id == frameId ? nextFrame : node)
        .toList(growable: false);
    final nextState = _reflowAutoLayoutState(proposed);
    final changes = _nodeChanges(state, nextState);
    if (changes.isEmpty) return;
    executeCommand(
      ReplaceNodesCommand(
        label: 'Update auto-layout',
        beforeNodes: changes.map((change) => change.$1).toList(),
        afterNodes: changes.map((change) => change.$2).toList(),
        beforeEdges: _ref.read(documentEdgesProvider),
        afterEdges: _ref.read(documentEdgesProvider),
      ),
    );
  }

  void applyLayoutPreset(String frameId, CanvasLayoutPreset preset) {
    final frame = state.firstWhere(
      (node) => node.id == frameId && node.type == NodeType.frame,
      orElse: () => throw ArgumentError('Frame not found'),
    );
    final payload = frame.payload;
    if (payload is! FramePayload) return;
    final children = state.where((node) => node.parentId == frameId).toList();
    if (children.isEmpty) return;

    final layout = AutoLayoutEngine.applyPreset(
      frameNode: frame,
      children: children,
      preset: preset,
    );
    final positionedById = {
      for (final child in layout.children) child.id: child,
    };
    final proposed = state
        .map(
          (node) => node.id == frameId
              ? frame.copyWith(payload: layout.framePayload)
              : positionedById[node.id] ?? node,
        )
        .toList(growable: false);
    final nextState = _reflowAutoLayoutState(proposed);
    final changes = _nodeChanges(state, nextState);
    if (changes.isEmpty) return;
    executeCommand(
      ReplaceNodesCommand(
        label: 'Apply layout preset',
        beforeNodes: changes.map((change) => change.$1).toList(),
        afterNodes: changes.map((change) => change.$2).toList(),
        beforeEdges: _ref.read(documentEdgesProvider),
        afterEdges: _ref.read(documentEdgesProvider),
      ),
    );
  }

  List<(CanvasNode, CanvasNode)> _autoLayoutReplacements(
    List<CanvasNode> source,
  ) {
    return _nodeChanges(source, _reflowAutoLayoutState(source));
  }

  List<(CanvasNode, CanvasNode)> _nodeChanges(
    Iterable<CanvasNode> before,
    Iterable<CanvasNode> after,
  ) {
    final beforeById = {for (final node in before) node.id: node};
    final changes = <(CanvasNode, CanvasNode)>[];
    for (final node in after) {
      final original = beforeById[node.id];
      if (original == null ||
          original.toJson().toString() == node.toJson().toString()) {
        continue;
      }
      changes.add((original, node));
    }
    return changes;
  }

  List<CanvasNode> _reflowAutoLayoutState(Iterable<CanvasNode> source) {
    final working = <String, CanvasNode>{
      for (final node in source) node.id: node,
    };
    final maxPasses = working.length + 2;
    for (var pass = 0; pass < maxPasses; pass++) {
      final byId = Map<String, CanvasNode>.from(working);
      final frames = working.values.where((node) {
        final payload = node.payload;
        if (node.type != NodeType.frame || payload is! FramePayload) {
          return false;
        }
        if (payload.effectiveFlow != FrameFlow.freeform) return true;
        // A freeform frame still reflows when the CSS store drives it:
        // any Stacki-styled child (margin/flex/grid edits) or a
        // flex/grid display on the frame itself.
        final style = payload.effectiveStackiStyle;
        final display = style.display;
        if (display == StackiDisplay.flex ||
            display == StackiDisplay.inlineFlex ||
            display == StackiDisplay.grid ||
            display == StackiDisplay.inlineGrid) {
          return true;
        }
        return working.values.any(
          (child) =>
              child.parentId == node.id &&
              child.payload.effectiveStackiStyle != StackiStyle.empty,
        );
      }).toList();
      frames.sort(
        (a, b) => CanvasSelectionMath.depthOf(
          a.id,
          byId,
        ).compareTo(CanvasSelectionMath.depthOf(b.id, byId)),
      );
      var changed = false;
      for (final frame in frames) {
        final currentFrame = working[frame.id] ?? frame;
        final children = working.values
            .where((node) => node.parentId == frame.id)
            .toList();
        if (children.isEmpty) continue;
        final (updatedFrame, updatedChildren) = AutoLayoutEngine.applyLayout(
          frameNode: currentFrame,
          children: children,
        );
        if (updatedFrame.width != currentFrame.width ||
            updatedFrame.height != currentFrame.height ||
            updatedFrame.x != currentFrame.x ||
            updatedFrame.y != currentFrame.y) {
          working[currentFrame.id] = updatedFrame;
          changed = true;
        }
        for (final updated in updatedChildren) {
          final original = working[updated.id];
          if (original == null ||
              (original.x == updated.x &&
                  original.y == updated.y &&
                  original.width == updated.width &&
                  original.height == updated.height)) {
            continue;
          }
          working[updated.id] = updated;
          changed = true;
        }
      }
      if (!changed) break;
    }
    return working.values.toList(growable: false);
  }

  CanvasNode _resolveContainingParent(CanvasNode node) {
    final parentId = _containingFrameId(node);
    if (parentId == null) return node;
    if (node.parentId != null) return node;
    return node.copyWith(parentId: parentId);
  }

  String? _containingFrameId(CanvasNode node) {
    String? closest;
    double closestArea = double.infinity;
    int? closestZIndex;
    for (final f in state) {
      if (f.id == node.id || f.type != NodeType.frame || !f.visible) continue;
      if (node.pageId != null && f.pageId != null && node.pageId != f.pageId) {
        continue;
      }
      final area = f.width * f.height;
      if (node.type == NodeType.frame && area <= node.width * node.height) {
        continue;
      }
      if (CanvasSelectionMath.frameContainsPoint(f, node.bounds.center)) {
        if (area < closestArea ||
            (area == closestArea &&
                (closestZIndex == null || f.zIndex > closestZIndex))) {
          closestArea = area;
          closestZIndex = f.zIndex;
          closest = f.id;
        }
      }
    }
    return closest;
  }

  void deleteNodes(List<String> ids, {bool deleteComments = true}) {
    final deletedIds = CanvasSelectionMath.safeDeleteIds(ids, state);
    if (deletedIds.isEmpty) return;
    for (final node in state) {
      if (!deletedIds.contains(node.id) ||
          node.type != NodeType.mermaid ||
          node.payload is! MermaidPayload) {
        continue;
      }
      deletedIds.addAll(_ownedMermaidNodeIds(node));
    }
    final toDelete = state.where((n) => deletedIds.contains(n.id)).toList();
    if (toDelete.isEmpty) return;

    final currentEdges = _ref.read(documentEdgesProvider);
    final deletedEdges = currentEdges
        .where(
          (edge) =>
              deletedIds.contains(edge.sourceNodeId) ||
              deletedIds.contains(edge.targetNodeId),
        )
        .toList();
    final deletedEdgeIds = deletedEdges.map((edge) => edge.id).toSet();
    final updatedSources = <CanvasNode>[];
    final originalSources = <CanvasNode>[];
    for (final node in state) {
      if (deletedIds.contains(node.id) ||
          node.type != NodeType.mermaid ||
          node.payload is! MermaidPayload) {
        continue;
      }
      final payload = node.payload as MermaidPayload;
      final nativeNodeIds = _ownedMermaidNodeIds(node);
      final nativeEdgeIds = _ownedMermaidEdgeIds(node);
      if (!nativeNodeIds.any(deletedIds.contains) &&
          !nativeEdgeIds.any(deletedEdgeIds.contains)) {
        continue;
      }
      final remainingNodeIds = payload.nativeNodeIds
          .where((id) => nativeNodeIds.contains(id) && !deletedIds.contains(id))
          .toList();
      final remainingEdgeIds = payload.nativeEdgeIds
          .where(
            (id) => nativeEdgeIds.contains(id) && !deletedEdgeIds.contains(id),
          )
          .toList();
      originalSources.add(node);
      updatedSources.add(
        node.copyWith(
          payload: payload.copyWith(
            conversionStatus: remainingNodeIds.isEmpty
                ? MermaidConversionStatus.notConverted
                : MermaidConversionStatus.nativeEdited,
            renderMode: remainingNodeIds.isEmpty
                ? MermaidRenderMode.sourcePreview
                : MermaidRenderMode.native,
            nativeNodeIds: remainingNodeIds,
            nativeEdgeIds: remainingEdgeIds,
          ),
          visible: remainingNodeIds.isEmpty ? true : node.visible,
        ),
      );
    }

    // Keep group child references in sync when a child is deleted independently.
    for (final node in state) {
      if (deletedIds.contains(node.id) || node.payload is! GroupPayload) {
        continue;
      }
      final payload = node.payload as GroupPayload;
      final remaining = payload.childNodeIds
          .where((childId) => !deletedIds.contains(childId))
          .toList(growable: false);
      if (remaining.length == payload.childNodeIds.length) continue;
      originalSources.add(node);
      updatedSources.add(
        node.copyWith(payload: payload.copyWith(childNodeIds: remaining)),
      );
    }

    // Detach any line/arrow endpoint binding pointing to a deleted target.
    for (final node in state) {
      if (deletedIds.contains(node.id) ||
          (node.type != NodeType.line && node.type != NodeType.arrow) ||
          node.payload is! ShapePayload) {
        continue;
      }
      final payload = node.payload as ShapePayload;
      final clearStart =
          payload.startBindingNodeId != null &&
          deletedIds.contains(payload.startBindingNodeId);
      final clearEnd =
          payload.endBindingNodeId != null &&
          deletedIds.contains(payload.endBindingNodeId);
      if (!clearStart && !clearEnd) continue;
      originalSources.add(node);
      updatedSources.add(
        node.copyWith(
          payload: payload.copyWith(
            startBindingNodeId: clearStart ? null : payload.startBindingNodeId,
            startBindingAnchor: clearStart ? null : payload.startBindingAnchor,
            endBindingNodeId: clearEnd ? null : payload.endBindingNodeId,
            endBindingAnchor: clearEnd ? null : payload.endBindingAnchor,
          ),
        ),
      );
    }
    executeCommand(
      DeleteNodeCommand(
        toDelete,
        deletedEdges: deletedEdges,
        updatedNodes: updatedSources,
        originalUpdatedNodes: originalSources,
      ),
    );
    if (deleteComments) {
      _ref
          .read(commentsProvider.notifier)
          .deleteForNodes(toDelete.map((node) => node.id).toList());
    }
  }

  void deleteEdges(List<String> ids) {
    final deletedIds = ids.toSet();
    final toDelete = _ref
        .read(documentEdgesProvider)
        .where((edge) => deletedIds.contains(edge.id))
        .toList();
    if (toDelete.isEmpty) return;

    final updatedSources = <CanvasNode>[];
    final originalSources = <CanvasNode>[];
    for (final node in state) {
      if (node.type != NodeType.mermaid || node.payload is! MermaidPayload) {
        continue;
      }
      final payload = node.payload as MermaidPayload;
      final nativeEdgeIds = _ownedMermaidEdgeIds(node);
      if (payload.renderMode != MermaidRenderMode.native ||
          !nativeEdgeIds.any(deletedIds.contains)) {
        continue;
      }
      originalSources.add(node);
      updatedSources.add(
        node.copyWith(
          payload: payload.copyWith(
            conversionStatus: MermaidConversionStatus.nativeEdited,
            nativeEdgeIds: payload.nativeEdgeIds
                .where(
                  (id) =>
                      nativeEdgeIds.contains(id) && !deletedIds.contains(id),
                )
                .toList(),
          ),
        ),
      );
    }
    executeCommand(
      DeleteEdgesCommand(
        toDelete,
        updatedNodes: updatedSources,
        originalUpdatedNodes: originalSources,
      ),
    );
  }

  /// Detaches any endpoint of a selected edge whose bound node is not included
  /// in [movingNodeIds], turning it into a world coordinate so the entire arrow
  /// can be dragged freely without remaining pinned to unselected nodes.
  void detachSelectedEdgesForMove({
    required List<String> edgeIds,
    required Set<String> movingNodeIds,
  }) {
    if (edgeIds.isEmpty) return;
    final selectedEdgeSet = edgeIds.toSet();
    final expandedMovingNodes = _expandWithDescendants(
      movingNodeIds.toList(growable: false),
    ).toSet();
    final nodeMap = {for (final node in state) node.id: node};
    final edges = _ref.read(documentEdgesProvider);
    for (final edge in edges) {
      if (!selectedEdgeSet.contains(edge.id)) continue;
      final detachSource =
          edge.sourceNodeId != null &&
          !expandedMovingNodes.contains(edge.sourceNodeId);
      final detachTarget =
          edge.targetNodeId != null &&
          !expandedMovingNodes.contains(edge.targetNodeId);
      if (!detachSource && !detachTarget) continue;
      final geom = ConnectorRouter.resolvedGeometry(edge, nodeMap);
      if (geom == null) continue;
      final updated = edge.copyWith(
        sourceNodeId: detachSource ? null : edge.sourceNodeId,
        sourceNormalizedAnchor: detachSource
            ? null
            : edge.sourceNormalizedAnchor,
        sourcePoint: detachSource ? geom.clippedStart : edge.sourcePoint,
        targetNodeId: detachTarget ? null : edge.targetNodeId,
        targetNormalizedAnchor: detachTarget
            ? null
            : edge.targetNormalizedAnchor,
        targetPoint: detachTarget ? geom.clippedEnd : edge.targetPoint,
      );
      updateEdge(updated);
    }
  }

  /// Detaches any endpoint of a moving `line`/`arrow` node whose bound target
  /// is not included in [movingNodeIds], allowing free repositioning without
  /// staying pinned to stationary targets.
  void detachSelectedArrowsForMove({
    required List<String> nodeIds,
    required Set<String> movingNodeIds,
  }) {
    if (nodeIds.isEmpty) return;
    final expandedMovingNodes = _expandWithDescendants(
      movingNodeIds.toList(growable: false),
    ).toSet();
    final movingSet = nodeIds.toSet();
    for (final node in state) {
      if (!movingSet.contains(node.id) ||
          (node.type != NodeType.line && node.type != NodeType.arrow) ||
          node.payload is! ShapePayload) {
        continue;
      }
      final payload = node.payload as ShapePayload;
      final detachStart =
          payload.startBindingNodeId != null &&
          !expandedMovingNodes.contains(payload.startBindingNodeId);
      final detachEnd =
          payload.endBindingNodeId != null &&
          !expandedMovingNodes.contains(payload.endBindingNodeId);
      if (!detachStart && !detachEnd) continue;
      updateNode(
        node.copyWith(
          payload: payload.copyWith(
            startBindingNodeId: detachStart ? null : payload.startBindingNodeId,
            startBindingAnchor: detachStart ? null : payload.startBindingAnchor,
            endBindingNodeId: detachEnd ? null : payload.endBindingNodeId,
            endBindingAnchor: detachEnd ? null : payload.endBindingAnchor,
          ),
        ),
      );
    }
  }

  void moveNodes(List<String> ids, double dx, double dy) {
    moveSelection(nodeIds: ids, dx: dx, dy: dy);
  }

  void moveSelection({
    List<String> nodeIds = const [],
    List<String> edgeIds = const [],
    required double dx,
    required double dy,
  }) {
    if (dx == 0 && dy == 0) return;
    final List<String> movableIds;
    if (nodeIds.isEmpty) {
      movableIds = const <String>[];
    } else {
      var hasPinned = false;
      for (final node in state) {
        if (node.isPinnedFileCard) {
          hasPinned = true;
          break;
        }
      }
      if (!hasPinned) {
        movableIds = nodeIds;
      } else {
        final pinnedIds = state
            .where((node) => node.isPinnedFileCard)
            .map((node) => node.id)
            .toSet();
        movableIds = nodeIds
            .where((id) => !pinnedIds.contains(id))
            .toList(growable: false);
      }
    }
    final List<String> movableEdgeIds;
    if (edgeIds.isEmpty) {
      movableEdgeIds = const <String>[];
    } else {
      final edgeIdSet = _ref
          .read(documentEdgesProvider)
          .map((edge) => edge.id)
          .toSet();
      movableEdgeIds = edgeIds
          .where(edgeIdSet.contains)
          .toList(growable: false);
    }
    if (movableIds.isEmpty && movableEdgeIds.isEmpty) return;
    final idsWithChildren = movableIds.isEmpty
        ? const <String>[]
        : _expandWithDescendants(movableIds);
    executeCommand(
      MoveNodeCommand(
        nodeIds: idsWithChildren,
        edgeIds: movableEdgeIds,
        dx: dx,
        dy: dy,
      ),
    );
  }

  void nudgeNodes(
    List<String> ids, {
    double dx = 0,
    double dy = 0,
    double step = 1,
  }) {
    if (dx == 0 && dy == 0 || ids.isEmpty) return;
    final idSet = ids.toSet();
    final nodeIds = state
        .where((node) => idSet.contains(node.id) && !node.isPinnedFileCard)
        .map((node) => node.id)
        .toList(growable: false);
    final edgeIds = _ref
        .read(documentEdgesProvider)
        .where((edge) => idSet.contains(edge.id))
        .map((edge) => edge.id)
        .toList(growable: false);
    if (nodeIds.isEmpty && edgeIds.isEmpty) return;
    final ownsTransaction =
        !hasActiveTransaction && (edgeIds.isNotEmpty || nodeIds.isNotEmpty);
    if (ownsTransaction) {
      beginTransaction(name: 'Nudge selection');
    }
    detachSelectedEdgesForMove(
      edgeIds: edgeIds,
      movingNodeIds: nodeIds.toSet(),
    );
    detachSelectedArrowsForMove(
      nodeIds: nodeIds,
      movingNodeIds: nodeIds.toSet(),
    );
    moveSelection(
      nodeIds: nodeIds,
      edgeIds: edgeIds,
      dx: dx * step,
      dy: dy * step,
    );
    if (ownsTransaction) {
      commitTransaction();
    }
  }

  void resizeNodeFromHandle(
    String id, {
    required ResizeHandle handle,
    required Offset delta,
    bool lockAspect = false,
    bool fromCenter = false,
  }) {
    final node = state.where((candidate) => candidate.id == id).firstOrNull;
    if (node == null || node.locked || node.isPinnedFileCard) return;
    final rect = CanvasTransformEngine.resizeRect(
      original: node.bounds,
      handle: handle,
      delta: delta,
      lockAspect: lockAspect,
      fromCenter: fromCenter,
    );
    final resized = CanvasTransformEngine.scaleNodeContent(
      node,
      width: rect.width,
      height: rect.height,
    ).copyWith(x: rect.left, y: rect.top);
    applyNodeTransforms({id: resized}, historyName: 'Resize selection');
  }

  void rotateNodes(
    List<String> ids,
    double radians, {
    bool snapToQuarterTurns = false,
  }) {
    final targets = state
        .where((node) => ids.contains(node.id) && !node.locked)
        .toList(growable: false);
    if (targets.isEmpty || radians == 0) return;
    final rotated = CanvasTransformEngine.rotateSelection(
      targets,
      radians,
      snapToQuarterTurns: snapToQuarterTurns,
    );
    applyNodeTransforms(
      Map.fromIterables(targets.map((node) => node.id), rotated),
      historyName: 'Rotate selection',
    );
  }

  void applyNodeTransforms(
    Map<String, CanvasNode> replacements, {
    String historyName = 'Transform selection',
  }) {
    if (replacements.isEmpty) return;
    final before = <CanvasNode>[];
    final after = <CanvasNode>[];
    for (final entry in replacements.entries) {
      final current = state.where((node) => node.id == entry.key).firstOrNull;
      if (current == null || current.locked) continue;
      if (current.toJson().toString() == entry.value.toJson().toString()) {
        continue;
      }
      before.add(current);
      after.add(entry.value);
    }
    if (before.isEmpty) return;
    final transformedById = {
      for (final node in state) node.id: node,
      for (final node in after) node.id: node,
    };
    final changedIds = {for (final node in after) node.id};
    for (final candidate in state) {
      if (changedIds.contains(candidate.id)) continue;
      final synced = ConnectorRouter.syncSingleBoundArrowNode(
        candidate,
        nodeMap: transformedById,
        changedTargetIds: changedIds,
      );
      if (synced != null) {
        before.add(candidate);
        after.add(synced);
      }
    }
    executeCommand(
      ReplaceNodesCommand(
        label: historyName,
        beforeNodes: before,
        afterNodes: after,
        beforeEdges: _ref.read(documentEdgesProvider),
        afterEdges: _ref.read(documentEdgesProvider),
      ),
    );
  }

  void renameNodes(Map<String, String> names) {
    final before = <CanvasNode>[];
    final after = <CanvasNode>[];
    for (final entry in names.entries) {
      final current = state.where((node) => node.id == entry.key).firstOrNull;
      final name = entry.value.trim();
      if (current == null || current.locked || name.isEmpty) continue;
      if (current.name == name) continue;
      before.add(current);
      after.add(current.copyWith(name: name));
    }
    if (before.isEmpty) return;
    final transformedById = {
      for (final node in state) node.id: node,
      for (final node in after) node.id: node,
    };
    final changedIds = {for (final node in after) node.id};
    for (final candidate in state) {
      if (changedIds.contains(candidate.id)) continue;
      final synced = ConnectorRouter.syncSingleBoundArrowNode(
        candidate,
        nodeMap: transformedById,
        changedTargetIds: changedIds,
      );
      if (synced != null) {
        before.add(candidate);
        after.add(synced);
      }
    }
    executeCommand(
      ReplaceNodesCommand(
        label: 'Batch rename layers',
        beforeNodes: before,
        afterNodes: after,
        beforeEdges: _ref.read(documentEdgesProvider),
        afterEdges: _ref.read(documentEdgesProvider),
      ),
    );
  }

  void setLayerColor(Iterable<String> ids, int? color) {
    final before = <CanvasNode>[];
    final after = <CanvasNode>[];
    for (final node in state) {
      if (!ids.contains(node.id) || node.locked || node.layerColor == color) {
        continue;
      }
      before.add(node);
      after.add(node.copyWith(layerColor: color));
    }
    if (before.isEmpty) return;
    final transformedById = {
      for (final node in state) node.id: node,
      for (final node in after) node.id: node,
    };
    final changedIds = {for (final node in after) node.id};
    for (final candidate in state) {
      if (changedIds.contains(candidate.id)) continue;
      final synced = ConnectorRouter.syncSingleBoundArrowNode(
        candidate,
        nodeMap: transformedById,
        changedTargetIds: changedIds,
      );
      if (synced != null) {
        before.add(candidate);
        after.add(synced);
      }
    }
    executeCommand(
      ReplaceNodesCommand(
        label: 'Set layer color',
        beforeNodes: before,
        afterNodes: after,
        beforeEdges: _ref.read(documentEdgesProvider),
        afterEdges: _ref.read(documentEdgesProvider),
      ),
    );
  }

  void updateNodes(
    Iterable<CanvasNode> replacements, {
    String historyName = 'Update selection',
    bool skipLocked = false,
  }) {
    final replacementById = {for (final node in replacements) node.id: node};
    if (replacementById.isEmpty) return;

    final before = <CanvasNode>[];
    final after = <CanvasNode>[];
    for (final node in state) {
      final replacement = replacementById[node.id];
      if (replacement == null || (skipLocked && node.locked)) continue;
      if (node.toJson().toString() == replacement.toJson().toString()) continue;
      before.add(node);
      after.add(replacement);
    }
    if (before.isEmpty) return;
    final transformedById = {
      for (final node in state) node.id: node,
      for (final node in after) node.id: node,
    };
    final changedIds = {for (final node in after) node.id};
    for (final candidate in state) {
      if (changedIds.contains(candidate.id)) continue;
      final synced = ConnectorRouter.syncSingleBoundArrowNode(
        candidate,
        nodeMap: transformedById,
        changedTargetIds: changedIds,
      );
      if (synced != null) {
        before.add(candidate);
        after.add(synced);
      }
    }
    executeCommand(
      ReplaceNodesCommand(
        label: historyName,
        beforeNodes: before,
        afterNodes: after,
        beforeEdges: _ref.read(documentEdgesProvider),
        afterEdges: _ref.read(documentEdgesProvider),
      ),
    );
  }

  void setLocked(Iterable<String> ids, bool locked) {
    final idSet = ids.toSet();
    updateNodes(
      state
          .where((node) => idSet.contains(node.id))
          .map((node) => node.copyWith(locked: locked)),
      historyName: locked ? 'Lock selection' : 'Unlock selection',
    );
  }

  void setVisible(Iterable<String> ids, bool visible) {
    final idSet = ids.toSet();
    updateNodes(
      state
          .where((node) => idSet.contains(node.id))
          .map((node) => node.copyWith(visible: visible)),
      historyName: visible ? 'Show selection' : 'Hide selection',
    );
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
    final targets = state
        .where((n) => ids.contains(n.id) && !n.locked && !n.isPinnedFileCard)
        .toList();
    if (targets.length <= 1) return;

    final aligned = AlignEngine.align(targets, alignment);
    executeCommand(
      AlignNodesCommand(previousNodes: targets, alignedNodes: aligned),
    );
  }

  void distributeNodes(List<String> ids, DistributionType type) {
    final targets = state
        .where((n) => ids.contains(n.id) && !n.locked && !n.isPinnedFileCard)
        .toList();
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

  /// Wraps [nodeIds] in a new Figma-style Frame (optionally enabling Auto
  /// Layout with inferred flow direction and gap). Used by Ctrl+Alt+G and
  /// Shift+A.
  String? wrapSelectionInFrame(
    List<String> nodeIds, {
    bool autoLayout = false,
    Color? background,
    Color? borderColor,
  }) {
    final targets = state
        .where((n) => nodeIds.contains(n.id) && !n.locked)
        .toList(growable: false);
    if (targets.isEmpty) return null;

    final sharedParents = targets.map((n) => n.parentId).toSet();
    final sharedParentId = sharedParents.length == 1
        ? sharedParents.first
        : null;
    final sharedPages = targets.map((n) => n.pageId).toSet();
    final sharedPageId = sharedPages.length == 1 ? sharedPages.first : null;
    final minZ = targets.map((n) => n.zIndex).reduce(math.min);

    final inferred = AutoLayoutEngine.inferFromSelection(targets);
    final rawBounds = AlignEngine.getSelectionBounds(targets);
    final frameBounds = autoLayout ? inferred.bounds : rawBounds;
    final frameId = const Uuid().v4();

    final framePayload = autoLayout
        ? FramePayload(
            name: 'Frame',
            background: background ?? const Color(0x00000000),
            borderColor: borderColor ?? const Color(0xFF6366F1),
            borderWidth: 0.0,
            clipContent: false,
            layoutDirection: inferred.direction,
            flow: inferred.direction == AutoLayoutDirection.horizontal
                ? FrameFlow.horizontal
                : FrameFlow.vertical,
            hasExplicitFlow: true,
            itemSpacing: inferred.itemSpacing,
            paddingLeft: inferred.paddingHorizontal,
            paddingRight: inferred.paddingHorizontal,
            paddingTop: inferred.paddingVertical,
            paddingBottom: inferred.paddingVertical,
            primaryAxisSizingMode: AutoLayoutSizingMode.hug,
            counterAxisSizingMode: AutoLayoutSizingMode.hug,
          )
        : FramePayload(
            name: 'Frame',
            background: background ?? const Color(0xFFFFFFFF),
            borderColor: borderColor ?? const Color(0xFFCBD5E1),
            borderWidth: 1.0,
            clipContent: true,
          );

    final frameNode = CanvasNode(
      id: frameId,
      type: NodeType.frame,
      name: 'Frame',
      x: frameBounds.left,
      y: frameBounds.top,
      width: math.max(24.0, frameBounds.width),
      height: math.max(24.0, frameBounds.height),
      zIndex: minZ - 1,
      parentId: sharedParentId,
      pageId: sharedPageId,
      payload: framePayload,
    );

    final reparentedChildren = targets
        .map((n) => n.copyWith(parentId: frameId))
        .toList(growable: false);

    final proposed = <CanvasNode>[
      for (final n in state)
        if (nodeIds.contains(n.id) && !n.locked)
          n.copyWith(parentId: frameId)
        else
          n,
      frameNode,
    ];
    final reflowed = autoLayout ? _reflowAutoLayoutState(proposed) : proposed;
    final reflowedById = {for (final n in reflowed) n.id: n};
    final finalFrame = reflowedById[frameId] ?? frameNode;
    final finalChildren = reparentedChildren
        .map((c) => reflowedById[c.id] ?? c)
        .toList(growable: false);

    final commands = <EditorCommand>[
      CreateNodesCommand(nodes: [finalFrame]),
      ReplaceNodesCommand(
        label: autoLayout ? 'Add auto layout' : 'Frame selection',
        beforeNodes: targets,
        afterNodes: finalChildren,
        beforeEdges: _ref.read(documentEdgesProvider),
        afterEdges: _ref.read(documentEdgesProvider),
      ),
    ];
    executeCommand(
      CompositeEditorCommand(
        label: autoLayout ? 'Add auto layout' : 'Frame selection',
        commands: commands,
      ),
    );
    return frameId;
  }

  /// Ungroups a Frame (Ctrl+Shift+G on a Frame), lifting its direct children
  /// out to the Frame's parent and removing the Frame wrapper in one undo step.
  List<String> ungroupFrame(String frameId) {
    final frameNode = state
        .where((n) => n.id == frameId && n.type == NodeType.frame && !n.locked)
        .firstOrNull;
    if (frameNode == null) return const [];

    final children = state
        .where((n) => n.parentId == frameId)
        .toList(growable: false);
    final lifted = children
        .map((c) => c.copyWith(parentId: frameNode.parentId))
        .toList(growable: false);
    final connectedEdges = _ref
        .read(documentEdgesProvider)
        .where((e) => e.sourceNodeId == frameId || e.targetNodeId == frameId)
        .toList(growable: false);

    executeCommand(
      DeleteNodeCommand(
        [frameNode],
        deletedEdges: connectedEdges,
        updatedNodes: lifted,
        originalUpdatedNodes: children,
      ),
    );
    return lifted.map((c) => c.id).toList(growable: false);
  }

  /// Figma Shift+A behavior:
  /// - Single Frame with Auto Layout active -> disable Auto Layout (Freeform).
  /// - Single Frame in Freeform -> enable Auto Layout (inferred from children).
  /// - Any non-Frame or multi-selection -> wrap in a new Auto Layout Frame.
  List<String> toggleAutoLayoutOnSelection(List<String> nodeIds) {
    final targets = state
        .where((n) => nodeIds.contains(n.id) && !n.locked)
        .toList(growable: false);
    if (targets.isEmpty) return const [];

    if (targets.length == 1 &&
        targets.first.type == NodeType.frame &&
        targets.first.payload is FramePayload) {
      final frame = targets.first;
      final payload = frame.payload as FramePayload;
      final isActive = payload.effectiveFlow != FrameFlow.freeform;
      if (isActive) {
        updateNode(
          frame.copyWith(
            payload: payload.copyWith(
              layoutDirection: AutoLayoutDirection.none,
              flow: FrameFlow.freeform,
              hasExplicitFlow: true,
              layoutWrap: false,
            ),
          ),
        );
        return [frame.id];
      }

      final children = state
          .where((n) => n.parentId == frame.id)
          .toList(growable: false);
      final inferred = AutoLayoutEngine.inferFromSelection(children);
      final nextPayload = payload.copyWith(
        layoutDirection: inferred.direction,
        flow: inferred.direction == AutoLayoutDirection.horizontal
            ? FrameFlow.horizontal
            : FrameFlow.vertical,
        hasExplicitFlow: true,
        itemSpacing: children.length > 1 ? inferred.itemSpacing : 12.0,
        paddingLeft: payload.paddingLeft == 0 ? 16.0 : payload.paddingLeft,
        paddingRight: payload.paddingRight == 0 ? 16.0 : payload.paddingRight,
        paddingTop: payload.paddingTop == 0 ? 16.0 : payload.paddingTop,
        paddingBottom: payload.paddingBottom == 0
            ? 16.0
            : payload.paddingBottom,
      );
      final updatedFrame = frame.copyWith(payload: nextPayload);
      final proposed = state
          .map((n) => n.id == frame.id ? updatedFrame : n)
          .toList(growable: false);
      final reflowed = _reflowAutoLayoutState(proposed);
      final changes = _nodeChanges(state, reflowed);
      if (changes.isNotEmpty) {
        executeCommand(
          ReplaceNodesCommand(
            label: 'Add auto layout',
            beforeNodes: changes.map((c) => c.$1).toList(),
            afterNodes: changes.map((c) => c.$2).toList(),
            beforeEdges: _ref.read(documentEdgesProvider),
            afterEdges: _ref.read(documentEdgesProvider),
          ),
        );
      }
      return [frame.id];
    }

    final wrappedId = wrapSelectionInFrame(nodeIds, autoLayout: true);
    return wrappedId != null ? [wrappedId] : nodeIds;
  }

  /// Figma Resize to Fit: shrinks or expands [frameId] tightly around its
  /// direct children (plus Auto Layout padding when active).
  void resizeFrameToFit(String frameId) {
    final frame = state
        .where((n) => n.id == frameId && n.type == NodeType.frame && !n.locked)
        .firstOrNull;
    if (frame == null) return;
    final children = state
        .where((n) => n.parentId == frameId)
        .toList(growable: false);
    if (children.isEmpty) return;

    final resized = AutoLayoutEngine.resizeFrameToFit(
      frame: frame,
      children: children,
    );
    if (resized.x == frame.x &&
        resized.y == frame.y &&
        resized.width == frame.width &&
        resized.height == frame.height) {
      return;
    }
    executeCommand(UpdateNodeCommand(oldNode: frame, newNode: resized));
  }

  /// Combines 2 or more selected closed Shapes or VectorPaths with Figma
  /// Boolean Operations (Union, Subtract, Intersect, Exclude) in one undo step.
  String? booleanCombineShapeNodes(
    List<String> nodeIds,
    VectorBooleanOperation operation,
  ) {
    final targets = state
        .where((n) => nodeIds.contains(n.id))
        .toList(growable: false);
    final combined = ShapeBooleanEngine.booleanCombineNodes(targets, operation);
    if (combined == null) return null;

    final targetIdSet = targets.map((n) => n.id).toSet();
    final connectedEdges = _ref
        .read(documentEdgesProvider)
        .where(
          (e) =>
              targetIdSet.contains(e.sourceNodeId) ||
              targetIdSet.contains(e.targetNodeId),
        )
        .toList(growable: false);

    executeCommand(
      CompositeEditorCommand(
        label: 'Boolean ${operation.name}',
        commands: [
          DeleteNodeCommand(targets, deletedEdges: connectedEdges),
          CreateNodesCommand(nodes: [combined]),
        ],
      ),
    );
    return combined.id;
  }

  /// Flattens one or more selected closed Shapes into editable VectorPath nodes.
  List<String> flattenShapesToVector(List<String> nodeIds) {
    final targets = state
        .where(
          (n) =>
              nodeIds.contains(n.id) &&
              ShapeBooleanEngine.supportsBooleanNode(n) &&
              n.type != NodeType.vectorPath,
        )
        .toList(growable: false);
    if (targets.isEmpty) return const [];

    final flattened = <CanvasNode>[];
    final originals = <CanvasNode>[];
    for (final node in targets) {
      final vectorNode = ShapeBooleanEngine.flattenToVectorNode(
        node,
        newId: node.id,
      );
      if (vectorNode != null) {
        originals.add(node);
        flattened.add(vectorNode);
      }
    }
    if (flattened.isEmpty) return const [];

    executeCommand(
      ReplaceNodesCommand(
        label: 'Flatten to vector',
        beforeNodes: originals,
        afterNodes: flattened,
        beforeEdges: _ref.read(documentEdgesProvider),
        afterEdges: _ref.read(documentEdgesProvider),
      ),
    );
    return flattened.map((n) => n.id).toList(growable: false);
  }

  List<String> duplicateNodes(List<String> ids) =>
      duplicateNodesWithMap(ids).values.toList(growable: false);

  Map<String, String> duplicateNodesWithMap(List<String> ids) {
    final targets = state.where((node) => ids.contains(node.id)).toList();
    if (targets.isEmpty) return const {};

    final targetIds = targets.map((node) => node.id).toSet();
    final idMap = <String, String>{};
    for (final node in targets) {
      idMap[node.id] = const Uuid().v4();
    }

    final baseZ = state.isEmpty
        ? 0
        : state.map((node) => node.zIndex).reduce(math.max) + 1;
    final newNodes = <CanvasNode>[];
    for (var index = 0; index < targets.length; index++) {
      final node = targets[index];
      var payload = node.payload.clone();
      if (payload is TodoListPayload && payload.plannerGroup.isNotEmpty) {
        payload = payload.copyWith(plannerGroup: '');
      }
      if (payload is GroupPayload) {
        payload = payload.copyWith(
          childNodeIds: payload.childNodeIds
              .map((childId) => idMap[childId] ?? childId)
              .toList(growable: false),
        );
      }
      newNodes.add(
        node.copyWith(
          id: idMap[node.id],
          x: node.x + 20,
          y: node.y + 20,
          zIndex: baseZ + index,
          parentId: node.parentId == null
              ? null
              : idMap[node.parentId] ?? node.parentId,
          payload: payload,
        ),
      );
    }

    final newEdges = <CanvasEdge>[];
    final currentEdges = _ref.read(documentEdgesProvider);
    for (final edge in currentEdges) {
      if (!targetIds.contains(edge.sourceNodeId) ||
          !targetIds.contains(edge.targetNodeId)) {
        continue;
      }
      newEdges.add(
        edge.copyWith(
          id: const Uuid().v4(),
          sourceNodeId: idMap[edge.sourceNodeId],
          targetNodeId: idMap[edge.targetNodeId],
          parentId: edge.parentId == null
              ? null
              : idMap[edge.parentId] ?? edge.parentId,
          waypoints: edge.waypoints
              .map((point) => point + const Offset(20, 20))
              .toList(growable: false),
        ),
      );
    }

    executeCommand(CreateNodesCommand(nodes: newNodes, edges: newEdges));
    return Map<String, String>.unmodifiable(idMap);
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
    if (targets.isEmpty) return;
    setLocked(ids, targets.any((node) => !node.locked));
  }

  void toggleVisibility(List<String> ids) {
    final targets = state.where((n) => ids.contains(n.id)).toList();
    if (targets.isEmpty) return;
    setVisible(ids, targets.any((node) => !node.visible));
  }
}
