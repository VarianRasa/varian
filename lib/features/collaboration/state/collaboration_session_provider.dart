import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/remote/supabase_service.dart';
import '../../../domain/models/collaboration.dart';
import '../../../domain/models/connector_edge.dart';
import '../../../domain/models/document.dart';
import '../../../domain/models/drawing_paper_payload.dart';
import '../../../domain/models/node.dart';
import '../../../domain/models/node_payload.dart';
import '../../canvas/state/document_edges_provider.dart';
import '../../canvas/state/document_nodes_provider.dart';
import '../data/supabase_collaboration_transport.dart';
import '../domain/crdt_engine.dart';
import 'collaboration_provider.dart';

export '../data/supabase_collaboration_transport.dart';

final collaborationSessionProvider = StateNotifierProvider.autoDispose
    .family<CollaborationSessionController, CollaborationSessionState, String>(
      (ref, projectId) => CollaborationSessionController(ref, projectId),
    );

class CollaborationSessionState {
  final String projectId;
  final CollaborationConnectionState connection;
  final int pendingOperations;
  final Map<String, RemotePresence> collaborators;
  final String? errorMessage;

  const CollaborationSessionState({
    required this.projectId,
    this.connection = CollaborationConnectionState.disconnected,
    this.pendingOperations = 0,
    this.collaborators = const {},
    this.errorMessage,
  });

  bool get isLive => connection == CollaborationConnectionState.live;
  bool get isOffline => connection == CollaborationConnectionState.offline;

  CollaborationSessionState copyWith({
    CollaborationConnectionState? connection,
    int? pendingOperations,
    Map<String, RemotePresence>? collaborators,
    String? errorMessage,
    bool clearError = false,
  }) => CollaborationSessionState(
    projectId: projectId,
    connection: connection ?? this.connection,
    pendingOperations: pendingOperations ?? this.pendingOperations,
    collaborators: collaborators ?? this.collaborators,
    errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
  );
}

class RemotePresence {
  final String userId;
  final String userName;
  final Color userColor;
  final double x;
  final double y;
  final Set<String> selectedNodeIds;
  final String? activeNodeId;
  final bool editing;
  final DateTime lastActive;

  const RemotePresence({
    required this.userId,
    required this.userName,
    required this.userColor,
    required this.x,
    required this.y,
    this.selectedNodeIds = const {},
    this.activeNodeId,
    this.editing = false,
    required this.lastActive,
  });

  RemoteCursor get cursor => RemoteCursor(
    userId: userId,
    userName: userName,
    userColor: userColor,
    x: x,
    y: y,
    selectedNodeId: activeNodeId,
    lastActive: lastActive,
  );
}

class CollaborationSessionController
    extends StateNotifier<CollaborationSessionState> {
  final Ref _ref;
  final String projectId;
  late final SupabaseCollaborationTransport _transport;
  final List<CrdtOperation> _pending = [];
  Timer? _presenceTimer;
  bool _started = false;
  bool _disposed = false;
  bool _readOnly = false;
  bool _remoteApply = false;
  bool _flushing = false;
  CrdtDocumentSession? _session;
  String? _localUserId;
  String? _localUserName;
  Color? _localUserColor;

  CollaborationSessionController(this._ref, this.projectId)
    : super(CollaborationSessionState(projectId: projectId)) {
    _transport = SupabaseCollaborationTransport(
      _ref.read(supabaseClientProvider),
      onRemoteOperation: _handleRemoteOperation,
      onRemotePresence: _handleRemotePresence,
      onPresenceLeave: _removePresence,
      onConnectionStateChanged: _handleConnectionState,
    );
    _ref.listen<List<CanvasNode>>(documentNodesProvider, (previous, next) {
      _recordNodeTransition(previous ?? const [], next);
    });
    _ref.listen<List<CanvasEdge>>(documentEdgesProvider, (previous, next) {
      _recordEdgeTransition(previous ?? const [], next);
    });
  }

  Future<CanvasDocument?> start({
    required CanvasDocument initialDocument,
    required String userId,
    required String userName,
    required Color userColor,
    Iterable<CanvasComment> initialComments = const [],
    bool readOnly = false,
  }) async {
    if (_started) return _session?.document;
    _started = true;
    _readOnly = readOnly;
    _localUserId = userId;
    _localUserName = userName;
    _localUserColor = userColor;
    _session = CrdtDocumentSession.fromDocument(
      initialDocument,
      actorId: userId,
    )..seedComments(initialComments);
    if (!_transport.isConfigured) {
      _setConnection(
        CollaborationConnectionState.disconnected,
        clearError: true,
      );
      return _session!.document;
    }

    try {
      await _transport.join(
        projectId: projectId,
        userId: userId,
        userName: userName,
        userColor: userColor,
      );
      _setConnection(CollaborationConnectionState.catchingUp);
      final delta = await _transport.fetchDelta(
        projectId: projectId,
        version: _session!.version,
      );
      if (delta.document != null) {
        _session = CrdtDocumentSession.fromSnapshot(
          document: delta.document!,
          actorId: userId,
          version: delta.version,
          state: delta.state,
          comments: delta.comments,
        );
        _applyMaterializedState();
      } else {
        _session!.seedComments(delta.comments);
      }
      for (final operation in delta.operations) {
        applyRemoteOperation(operation);
      }
      _setConnection(CollaborationConnectionState.live, clearError: true);
      return _session!.document;
    } catch (error) {
      _setConnection(CollaborationConnectionState.offline, error: error);
      // Local editing remains available. Pending operations will be retried
      // after a later reconnect instead of being discarded.
      return _session!.document;
    }
  }

  SupabaseCollaborationTransport get _room => _transport;

  void _recordNodeTransition(List<CanvasNode> previous, List<CanvasNode> next) {
    final session = _session;
    if (!_started || _readOnly || _remoteApply || session == null) return;
    final before = {for (final node in previous) node.id: node};
    final after = {for (final node in next) node.id: node};

    for (final id in before.keys) {
      if (!after.containsKey(id)) session.deleteNode(id);
    }
    for (final entry in after.entries) {
      final oldNode = before[entry.key];
      if (oldNode == null) {
        session.upsertNode(entry.value);
        continue;
      }
      if (oldNode.toJson().toString() == entry.value.toJson().toString()) {
        continue;
      }
      if (_recordDrawingTransition(session, oldNode, entry.value)) {
        continue;
      }
      if (_recordTextTransition(session, oldNode, entry.value)) {
        continue;
      }
      session.upsertNode(entry.value);
    }
    _queueSessionOperations();
  }

  bool _recordDrawingTransition(
    CrdtDocumentSession session,
    CanvasNode before,
    CanvasNode after,
  ) {
    final beforePayload = before.payload;
    final afterPayload = after.payload;
    if (beforePayload is! DrawingPaperPayload ||
        afterPayload is! DrawingPaperPayload) {
      return false;
    }
    if (_strokeFreePayload(beforePayload).toJson().toString() !=
        _strokeFreePayload(afterPayload).toJson().toString()) {
      return false;
    }

    final upserts = <({String pageId, String layerId, DrawingStroke stroke})>[];
    final deletes = <({String pageId, String layerId, String strokeId})>[];

    void collectPage(
      String pageId,
      DrawingPaperPayload oldPage,
      DrawingPaperPayload newPage,
    ) {
      final oldLayerIds = oldPage.layers.map((layer) => layer.id).toList();
      final newLayerIds = newPage.layers.map((layer) => layer.id).toList();
      if (oldLayerIds.toString() != newLayerIds.toString()) return;
      final oldLayers = {for (final layer in oldPage.layers) layer.id: layer};
      final newLayers = {for (final layer in newPage.layers) layer.id: layer};
      for (final layerId in oldLayerIds) {
        final oldStrokes = {
          for (final stroke in oldLayers[layerId]!.strokes) stroke.id: stroke,
        };
        final newStrokes = {
          for (final stroke in newLayers[layerId]!.strokes) stroke.id: stroke,
        };
        for (final oldStroke in oldStrokes.entries) {
          if (!newStrokes.containsKey(oldStroke.key)) {
            deletes.add((
              pageId: pageId,
              layerId: layerId,
              strokeId: oldStroke.key,
            ));
          }
        }
        for (final newStroke in newStrokes.entries) {
          final oldStroke = oldStrokes[newStroke.key];
          if (oldStroke == null ||
              oldStroke.toJson().toString() !=
                  newStroke.value.toJson().toString()) {
            upserts.add((
              pageId: pageId,
              layerId: layerId,
              stroke: newStroke.value,
            ));
          }
        }
      }
    }

    collectPage('root-page', beforePayload, afterPayload);
    final oldPages = {
      for (final page in beforePayload.studioPages) page.id: page,
    };
    final newPages = {
      for (final page in afterPayload.studioPages) page.id: page,
    };
    final oldPageIds = beforePayload.studioPages
        .map((page) => page.id)
        .toList();
    final newPageIds = afterPayload.studioPages.map((page) => page.id).toList();
    if (oldPageIds.toString() != newPageIds.toString()) return false;
    for (final pageId in oldPageIds) {
      final oldPage = oldPages[pageId]!;
      final newPage = newPages[pageId]!;
      if (oldPage.position != newPage.position) return false;
      collectPage(pageId, oldPage.payload, newPage.payload);
    }

    for (final delete in deletes) {
      session.deleteStroke(
        nodeId: after.id,
        pageId: delete.pageId,
        layerId: delete.layerId,
        strokeId: delete.strokeId,
      );
    }
    for (final upsert in upserts) {
      session.upsertStroke(
        nodeId: after.id,
        pageId: upsert.pageId,
        layerId: upsert.layerId,
        stroke: upsert.stroke,
      );
    }
    return true;
  }

  DrawingPaperPayload _strokeFreePayload(DrawingPaperPayload payload) {
    return payload.copyWith(
      rasterRevision: 0,
      compositePreviewRef: null,
      layers: payload.layers
          .map((layer) => layer.copyWith(strokes: const []))
          .toList(),
      studioPages: payload.studioPages
          .map(
            (page) => page.copyWith(payload: _strokeFreePayload(page.payload)),
          )
          .toList(),
    );
  }

  bool _recordTextTransition(
    CrdtDocumentSession session,
    CanvasNode before,
    CanvasNode after,
  ) {
    final textFields = <String, (String, String)>{
      if (before.name != after.name && after.name != null)
        'name': (before.name ?? '', after.name!),
      if (before.payload is TextPayload && after.payload is TextPayload)
        if ((before.payload as TextPayload).text !=
            (after.payload as TextPayload).text)
          'payload.text': (
            (before.payload as TextPayload).text,
            (after.payload as TextPayload).text,
          ),
      if (before.payload is StickyNotePayload &&
          after.payload is StickyNotePayload)
        if ((before.payload as StickyNotePayload).text !=
            (after.payload as StickyNotePayload).text)
          'payload.text': (
            (before.payload as StickyNotePayload).text,
            (after.payload as StickyNotePayload).text,
          ),
      if (before.payload is ShapePayload && after.payload is ShapePayload)
        if ((before.payload as ShapePayload).label !=
            (after.payload as ShapePayload).label)
          'payload.label': (
            (before.payload as ShapePayload).label,
            (after.payload as ShapePayload).label,
          ),
    };
    if (textFields.isEmpty) return false;
    final changedFields = textFields.entries
        .where((entry) => entry.value.$1 != entry.value.$2)
        .toList();
    if (changedFields.length != 1) return false;
    final entry = changedFields.single;
    session.replaceText(
      nodeId: after.id,
      field: entry.key,
      value: entry.value.$2,
    );
    return true;
  }

  void _recordEdgeTransition(List<CanvasEdge> previous, List<CanvasEdge> next) {
    final session = _session;
    if (!_started || _readOnly || _remoteApply || session == null) return;
    final before = {for (final edge in previous) edge.id: edge};
    final after = {for (final edge in next) edge.id: edge};
    for (final id in before.keys) {
      if (!after.containsKey(id)) session.deleteEdge(id);
    }
    for (final entry in after.entries) {
      final oldEdge = before[entry.key];
      if (oldEdge == null ||
          oldEdge.toJson().toString() != entry.value.toJson().toString()) {
        session.upsertEdge(entry.value);
      }
    }
    _queueSessionOperations();
  }

  void _queueSessionOperations() {
    final session = _session;
    if (session == null) return;
    _pending.addAll(session.drainOutbound());
    state = state.copyWith(pendingOperations: _pending.length);
    unawaited(_flushPending());
  }

  void upsertComment(CanvasComment comment) {
    final session = _session;
    if (!_started || _readOnly || session == null) return;
    _ref.read(commentsProvider.notifier).upsertComment(comment);
    session.upsertComment(comment);
    _queueSessionOperations();
  }

  void deleteComment(String commentId) {
    final session = _session;
    if (!_started || _readOnly || session == null) return;
    _ref.read(commentsProvider.notifier).deleteComment(commentId);
    session.deleteComment(commentId);
    _queueSessionOperations();
  }

  void insertCommentReply({
    required String commentId,
    required CommentReply reply,
  }) {
    final session = _session;
    if (!_started || _readOnly || session == null) return;
    session.insertCommentReply(commentId: commentId, reply: reply);
    _updateMaterializedComment(commentId);
    _queueSessionOperations();
  }

  void setCommentReaction({
    required String commentId,
    required String userId,
    required String emoji,
    required bool active,
  }) {
    final session = _session;
    if (!_started || _readOnly || session == null) return;
    session.setCommentReaction(
      commentId: commentId,
      userId: userId,
      emoji: emoji,
      active: active,
    );
    _updateMaterializedComment(commentId);
    _queueSessionOperations();
  }

  bool isCommentReactionActive({
    required String commentId,
    required String userId,
    required String emoji,
  }) =>
      _session?.isCommentReactionActive(
        commentId: commentId,
        userId: userId,
        emoji: emoji,
      ) ??
      false;

  void setCommentResolved({required String commentId, required bool resolved}) {
    final session = _session;
    if (!_started || _readOnly || session == null) return;
    session.setCommentResolved(commentId: commentId, resolved: resolved);
    _updateMaterializedComment(commentId);
    _queueSessionOperations();
  }

  void _updateMaterializedComment(String commentId) {
    final comment = _session?.comments
        .where((candidate) => candidate.id == commentId)
        .firstOrNull;
    if (comment != null) {
      _ref.read(commentsProvider.notifier).upsertComment(comment);
    }
  }

  Future<void> _flushPending() async {
    if (_flushing || _pending.isEmpty || !_room.isConnected) return;
    _flushing = true;
    try {
      while (_pending.isNotEmpty && _room.isConnected) {
        final operation = _pending.first;
        await _room.publish(operation);
        _pending.removeAt(0);
        state = state.copyWith(pendingOperations: _pending.length);
      }
    } catch (error) {
      _setConnection(CollaborationConnectionState.offline, error: error);
    } finally {
      _flushing = false;
    }
  }

  void _handleRemoteOperation(CrdtOperation operation) {
    applyRemoteOperation(operation);
  }

  /// Applies a transport-delivered operation and reconciles all materialized
  /// state, including comments removed by a remote tombstone.
  void applyRemoteOperation(CrdtOperation operation) {
    final session = _session;
    if (session == null) return;
    final result = session.applyRemote(operation);
    if (result == CrdtApplyStatus.applied) {
      _applyMaterializedState();
      unawaited(
        _room.updateCheckpoint(projectId: projectId, version: session.version),
      );
    }
  }

  void _applyMaterializedState() {
    final session = _session;
    if (session == null) return;
    _remoteApply = true;
    try {
      _ref
          .read(documentNodesProvider.notifier)
          .setNodes(session.document.nodes, clearSelection: false);
      _ref
          .read(documentEdgesProvider.notifier)
          .setEdges(session.document.edges);
      _ref.read(commentsProvider.notifier).reconcile(session.comments);
    } finally {
      _remoteApply = false;
    }
  }

  void updatePresence({
    required Offset worldPosition,
    required Set<String> selectedNodeIds,
    String? activeNodeId,
    bool editing = false,
  }) {
    if (!_started || _localUserId == null || _localUserName == null) return;
    _presenceTimer?.cancel();
    _presenceTimer = Timer(const Duration(milliseconds: 33), () {
      unawaited(
        _room.trackPresence({
          'userId': _localUserId,
          'userName': _localUserName,
          'userColor': _localUserColor?.toARGB32() ?? 0xFFF97316,
          'x': worldPosition.dx,
          'y': worldPosition.dy,
          'selectedNodeIds': selectedNodeIds.toList(growable: false),
          'activeNodeId': activeNodeId,
          'editing': editing,
        }),
      );
    });
  }

  void _handleRemotePresence(Map<String, dynamic> payload) {
    if (_disposed) return;
    final userId = payload['userId']?.toString();
    if (userId == null || userId == _localUserId) return;
    final selected = payload['selectedNodeIds'];
    final presence = RemotePresence(
      userId: userId,
      userName: payload['userName']?.toString() ?? 'Collaborator',
      userColor: Color((payload['userColor'] as num?)?.toInt() ?? 0xFFF97316),
      x: (payload['x'] as num?)?.toDouble() ?? 0.0,
      y: (payload['y'] as num?)?.toDouble() ?? 0.0,
      selectedNodeIds: selected is List
          ? selected.map((value) => value.toString()).toSet()
          : const {},
      activeNodeId: payload['activeNodeId']?.toString(),
      editing: payload['editing'] as bool? ?? false,
      lastActive: DateTime.now(),
    );
    state = state.copyWith(
      collaborators: {...state.collaborators, userId: presence},
    );
    _ref
        .read(remoteCursorsProvider.notifier)
        .updateCursor(
          presence.userId,
          presence.userName,
          presence.userColor,
          presence.x,
          presence.y,
          selectedNodeId: presence.activeNodeId,
          selectedNodeIds: presence.selectedNodeIds,
        );
  }

  void _removePresence(String userId) {
    if (_disposed) return;
    final collaborators = {...state.collaborators}..remove(userId);
    state = state.copyWith(collaborators: collaborators);
    _ref.read(remoteCursorsProvider.notifier).removeCursor(userId);
  }

  void _handleConnectionState(
    CollaborationConnectionState connection,
    Object? error,
  ) {
    if (_disposed) return;
    _setConnection(connection, error: error);
    if (connection == CollaborationConnectionState.live) {
      unawaited(_flushPending());
    }
  }

  void _setConnection(
    CollaborationConnectionState connection, {
    Object? error,
    bool clearError = false,
  }) {
    if (_disposed) return;
    state = state.copyWith(
      connection: connection,
      errorMessage: error?.toString(),
      clearError: clearError,
    );
  }

  bool get isStarted => _started;

  Future<bool> persistSnapshot() async {
    final session = _session;
    if (!_started || session == null || !_room.isConnected) return false;
    await _flushPending();
    if (_pending.isNotEmpty) return false;
    final encoded = jsonDecode(session.encodeState());
    if (encoded is! Map) return false;
    await _room.saveSnapshot(
      projectId: projectId,
      state: Map<String, dynamic>.from(encoded),
      version: session.version,
    );
    await _room.updateCheckpoint(
      projectId: projectId,
      version: session.version,
    );
    return true;
  }

  Future<void> reconnect() async {
    final session = _session;
    final userId = _localUserId;
    final userName = _localUserName;
    final userColor = _localUserColor;
    if (session == null ||
        userId == null ||
        userName == null ||
        userColor == null) {
      return;
    }
    await _room.join(
      projectId: projectId,
      userId: userId,
      userName: userName,
      userColor: userColor,
    );
    final delta = await _room.fetchDelta(
      projectId: projectId,
      version: session.version,
    );
    for (final operation in delta.operations) {
      applyRemoteOperation(operation);
    }
    await _flushPending();
  }

  Future<void> leave() async {
    _presenceTimer?.cancel();
    await _room.leave();
    if (_disposed) return;
    _started = false;
    _session = null;
    _pending.clear();
    _ref.read(remoteCursorsProvider.notifier).clearCursors();
    _ref.read(commentsProvider.notifier).clear();
    state = state.copyWith(
      connection: CollaborationConnectionState.disconnected,
      pendingOperations: 0,
      collaborators: const {},
      clearError: true,
    );
  }

  @override
  void dispose() {
    _disposed = true;
    _started = false;
    _session = null;
    _pending.clear();
    _presenceTimer?.cancel();
    unawaited(_room.leave());
    super.dispose();
  }
}
