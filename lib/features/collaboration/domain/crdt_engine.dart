import 'dart:convert';

// ignore: depend_on_referenced_packages
import 'package:characters/characters.dart';
import 'package:flutter/material.dart';

import '../../../domain/models/collaboration.dart';
import '../../../domain/models/connector_edge.dart';
import '../../../domain/models/document.dart';
import '../../../domain/models/drawing_paper_payload.dart';
import '../../../domain/models/node.dart';
import '../../../domain/models/node_payload.dart';
import 'crdt_primitives.dart';
import 'crdt_text_sequence.dart';

export 'crdt_primitives.dart';

/// In-memory operation-based CRDT for one canvas document.
///
/// The engine owns merge semantics. Riverpod and Supabase adapters only move
/// materialized documents and validated operations across the seam.
class CrdtDocumentSession {
  final String projectId;
  final String actorId;
  final Map<String, CanvasNode> _nodes;
  final Map<String, CanvasEdge> _edges;
  final Map<String, CanvasComment> _comments = {};
  final Map<String, CrdtTextSequence> _text = {};
  final Set<String> _seededText = {};
  final Map<String, CrdtRegisterValue> _fieldRegisters = {};
  final Map<String, CrdtDot> _nodeDots = {};
  final Map<String, CrdtDot> _edgeDots = {};
  final Map<String, CrdtDot> _nodeTombstones = {};
  final Map<String, CrdtDot> _edgeTombstones = {};
  final Map<String, CrdtDot> _commentDots = {};
  final Map<String, CrdtDot> _commentTombstones = {};
  final Map<String, CrdtDot> _commentReplyDots = {};
  final Map<String, CrdtRegisterValue> _commentReactionRegisters = {};
  final Map<String, CrdtRegisterValue> _commentResolveRegisters = {};
  final Map<String, CrdtDot> _strokeDots = {};
  final Map<String, CrdtDot> _strokeTombstones = {};
  final Set<String> _seen = {};
  final List<CrdtOperation> _outbound = [];
  final List<CrdtOperation> _causalBuffer = [];
  final Map<String, List<Map<String, dynamic>>> _rasterOperations = {};

  CrdtVersionVector _clock = CrdtVersionVector();
  CanvasDocument _baseDocument;

  CrdtDocumentSession._({
    required CanvasDocument document,
    required this.actorId,
  }) : projectId = document.projectId,
       _baseDocument = document,
       _nodes = {for (final node in document.nodes) node.id: node},
       _edges = {for (final edge in document.edges) edge.id: edge};

  factory CrdtDocumentSession.fromDocument(
    CanvasDocument document, {
    required String actorId,
  }) {
    final session = CrdtDocumentSession._(document: document, actorId: actorId);
    session._seedTextForDocument(document);
    return session;
  }

  factory CrdtDocumentSession.fromSnapshot({
    required CanvasDocument document,
    required String actorId,
    required CrdtVersionVector version,
    Map<String, dynamic> state = const {},
    Iterable<CanvasComment> comments = const [],
  }) {
    final session = CrdtDocumentSession._(document: document, actorId: actorId);
    session._clock = version;
    session._restoreState(state);
    session.seedComments(comments);
    if (session._text.isEmpty) session._seedTextForDocument(document);
    return session;
  }

  CanvasDocument get document => _materializeDocument();

  CrdtVersionVector get version => _clock;

  int get pendingOperationCount => _outbound.length;

  bool get hasCausalBuffer => _causalBuffer.isNotEmpty;

  List<CrdtOperation> drainOutbound() {
    final operations = List<CrdtOperation>.unmodifiable(_outbound);
    _outbound.clear();
    return operations;
  }

  CrdtOperation upsertNode(CanvasNode node) => _emit(
    kind: CrdtOperationKind.nodeUpsert,
    targetId: node.id,
    value: {'node': node.toJson()},
  );

  CrdtOperation deleteNode(String nodeId) =>
      _emit(kind: CrdtOperationKind.nodeDelete, targetId: nodeId);

  CrdtOperation upsertEdge(CanvasEdge edge) => _emit(
    kind: CrdtOperationKind.edgeUpsert,
    targetId: edge.id,
    value: {'edge': edge.toJson()},
  );

  CrdtOperation deleteEdge(String edgeId) =>
      _emit(kind: CrdtOperationKind.edgeDelete, targetId: edgeId);

  CrdtOperation upsertStroke({
    required String nodeId,
    required String pageId,
    required String layerId,
    required DrawingStroke stroke,
  }) => _emit(
    kind: CrdtOperationKind.strokeUpsert,
    targetId: nodeId,
    value: {
      'pageId': pageId,
      'layerId': layerId,
      'strokeId': stroke.id,
      'stroke': stroke.toJson(),
    },
  );

  CrdtOperation deleteStroke({
    required String nodeId,
    required String pageId,
    required String layerId,
    required String strokeId,
  }) => _emit(
    kind: CrdtOperationKind.strokeDelete,
    targetId: nodeId,
    value: {'pageId': pageId, 'layerId': layerId, 'strokeId': strokeId},
  );

  CrdtOperation setNodeField({
    required String nodeId,
    required String field,
    required Object? value,
  }) => _emit(
    kind: CrdtOperationKind.nodeFieldSet,
    targetId: nodeId,
    field: field,
    value: {'value': value},
  );

  /// Replaces a text value as a minimal sequence diff.
  ///
  /// Each inserted grapheme is an independent RGA atom. This is deliberately
  /// less clever than a diff library, but handles typing, paste, and deletion
  /// while keeping concurrent inserts mergeable and deterministic.
  List<CrdtOperation> replaceText({
    required String nodeId,
    required String field,
    required String value,
  }) {
    final sequence = _textSequenceFor(nodeId, field);
    final current = sequence.visibleText;
    final oldCharacters = current.characters.toList(growable: false);
    final newCharacters = value.characters.toList(growable: false);

    var prefix = 0;
    while (prefix < oldCharacters.length &&
        prefix < newCharacters.length &&
        oldCharacters[prefix] == newCharacters[prefix]) {
      prefix++;
    }

    var suffix = 0;
    while (suffix < oldCharacters.length - prefix &&
        suffix < newCharacters.length - prefix &&
        oldCharacters[oldCharacters.length - suffix - 1] ==
            newCharacters[newCharacters.length - suffix - 1]) {
      suffix++;
    }

    final operations = <CrdtOperation>[];
    final removed = sequence.atomsForRange(
      prefix,
      oldCharacters.length - suffix,
    );
    for (final atom in removed) {
      operations.add(
        _emit(
          kind: CrdtOperationKind.textDelete,
          targetId: nodeId,
          field: field,
          value: {'target': atom.id.toJson()},
        ),
      );
    }

    var after = sequence.visibleIdBefore(prefix);
    final inserted = newCharacters.sublist(
      prefix,
      newCharacters.length - suffix,
    );
    for (final character in inserted) {
      final operation = _emit(
        kind: CrdtOperationKind.textInsert,
        targetId: nodeId,
        field: field,
        value: {'after': after?.toJson(), 'text': character},
      );
      operations.add(operation);
      after = operation.dot;
    }
    return operations;
  }

  CrdtOperation formatText({
    required String nodeId,
    required String field,
    required int start,
    required int end,
    required String format,
    required Object? value,
  }) {
    final sequence = _textSequenceFor(nodeId, field);
    final atoms = sequence.atomsForRange(start, end);
    return _emit(
      kind: CrdtOperationKind.textFormat,
      targetId: nodeId,
      field: field,
      value: {
        'targets': atoms.map((atom) => atom.id.toJson()).toList(),
        'format': format,
        'value': value,
      },
    );
  }

  CrdtOperation upsertComment(CanvasComment comment) => _emit(
    kind: CrdtOperationKind.commentUpsert,
    targetId: comment.id,
    value: {'comment': comment.toJson()},
  );

  CrdtOperation deleteComment(String commentId) =>
      _emit(kind: CrdtOperationKind.commentDelete, targetId: commentId);

  CrdtOperation insertCommentReply({
    required String commentId,
    required CommentReply reply,
  }) => _emit(
    kind: CrdtOperationKind.commentReplyInsert,
    targetId: commentId,
    value: {'reply': reply.toJson()},
  );

  CrdtOperation setCommentReaction({
    required String commentId,
    required String userId,
    required String emoji,
    required bool active,
  }) => _emit(
    kind: CrdtOperationKind.commentReactionSet,
    targetId: commentId,
    value: {'userId': userId, 'emoji': emoji, 'active': active},
  );

  bool isCommentReactionActive({
    required String commentId,
    required String userId,
    required String emoji,
  }) => _commentReactionRegisters['$commentId|$userId|$emoji']?.value == true;

  CrdtOperation setCommentResolved({
    required String commentId,
    required bool resolved,
  }) => _emit(
    kind: CrdtOperationKind.commentResolveSet,
    targetId: commentId,
    value: {'resolved': resolved},
  );

  CrdtOperation addRasterOperation({
    required String nodeId,
    required Map<String, dynamic> operation,
  }) => _emit(
    kind: CrdtOperationKind.rasterOperation,
    targetId: nodeId,
    value: {'operation': operation},
  );

  CrdtApplyStatus applyRemote(CrdtOperation operation) {
    if (operation.projectId != projectId) return CrdtApplyStatus.rejected;
    if (_seen.contains(operation.opId) ||
        _clock[operation.dot.actorId] >= operation.dot.counter) {
      return CrdtApplyStatus.duplicate;
    }
    if (!_clock.satisfies(operation.dependencies)) {
      if (!_causalBuffer.any((item) => item.opId == operation.opId)) {
        _causalBuffer.add(operation);
      }
      return CrdtApplyStatus.buffered;
    }

    final status = _applyReady(operation);
    if (status != CrdtApplyStatus.applied) return status;
    _drainCausalBuffer();
    return CrdtApplyStatus.applied;
  }

  void seedComments(Iterable<CanvasComment> comments) {
    for (final comment in comments) {
      _comments[comment.id] = comment;
    }
  }

  List<Map<String, dynamic>> rasterOperationsFor(String nodeId) =>
      List.unmodifiable(_rasterOperations[nodeId] ?? const []);

  CrdtOperation _emit({
    required CrdtOperationKind kind,
    required String targetId,
    String? field,
    Map<String, dynamic> value = const {},
  }) {
    final dot = CrdtDot(actorId: actorId, counter: _clock[actorId] + 1);
    final operation = CrdtOperation.create(
      projectId: projectId,
      dot: dot,
      dependencies: _clock,
      kind: kind,
      targetId: targetId,
      field: field,
      value: value,
    );
    if (operation.encode().length > CrdtOperation.maxEncodedBytes) {
      throw const FormatException('CRDT operation is too large');
    }
    final status = _applyReady(operation);
    if (status != CrdtApplyStatus.applied) {
      throw StateError('Local CRDT operation was not applied: $status');
    }
    _outbound.add(operation);
    return operation;
  }

  CrdtApplyStatus _applyReady(CrdtOperation operation) {
    if (_seen.contains(operation.opId)) return CrdtApplyStatus.duplicate;
    if (!_clock.satisfies(operation.dependencies)) {
      return CrdtApplyStatus.buffered;
    }

    switch (operation.kind) {
      case CrdtOperationKind.nodeUpsert:
        _applyNodeUpsert(operation);
      case CrdtOperationKind.nodeDelete:
        _applyNodeDelete(operation);
      case CrdtOperationKind.edgeUpsert:
        _applyEdgeUpsert(operation);
      case CrdtOperationKind.edgeDelete:
        _applyEdgeDelete(operation);
      case CrdtOperationKind.nodeFieldSet:
        _applyNodeField(operation);
      case CrdtOperationKind.textInsert:
        _applyTextInsert(operation);
      case CrdtOperationKind.textDelete:
        _applyTextDelete(operation);
      case CrdtOperationKind.textFormat:
        _applyTextFormat(operation);
      case CrdtOperationKind.strokeUpsert:
        _applyStrokeUpsert(operation);
      case CrdtOperationKind.strokeDelete:
        _applyStrokeDelete(operation);
      case CrdtOperationKind.rasterOperation:
        _applyRasterOperation(operation);
      case CrdtOperationKind.commentUpsert:
        _applyCommentUpsert(operation);
      case CrdtOperationKind.commentDelete:
        _applyCommentDelete(operation);
      case CrdtOperationKind.commentReplyInsert:
        _applyCommentReplyInsert(operation);
      case CrdtOperationKind.commentReactionSet:
        _applyCommentReactionSet(operation);
      case CrdtOperationKind.commentResolveSet:
        _applyCommentResolveSet(operation);
    }

    _seen.add(operation.opId);
    _clock = _clock.advance(operation.dot);
    return CrdtApplyStatus.applied;
  }

  void _drainCausalBuffer() {
    var changed = true;
    while (changed) {
      changed = false;
      for (final operation in List<CrdtOperation>.from(_causalBuffer)) {
        if (_clock.satisfies(operation.dependencies)) {
          _causalBuffer.remove(operation);
          _applyReady(operation);
          changed = true;
        }
      }
    }
  }

  void _applyNodeUpsert(CrdtOperation operation) {
    final rawNode = operation.value['node'];
    if (rawNode is! Map) return;
    final node = CanvasNode.fromJson(Map<String, dynamic>.from(rawNode));
    final tombstone = _nodeTombstones[node.id];
    if (tombstone != null && tombstone.compareTo(operation.dot) >= 0) return;
    final previous = _nodeDots[node.id];
    if (previous != null && previous.compareTo(operation.dot) >= 0) return;
    _nodeTombstones.remove(node.id);
    _nodeDots[node.id] = operation.dot;
    _nodes[node.id] = node;
    _seedTextForNode(node);
    _reapplyNodeFields(node.id);
  }

  void _applyNodeDelete(CrdtOperation operation) {
    final previous = _nodeTombstones[operation.targetId];
    if (previous != null && previous.compareTo(operation.dot) >= 0) return;
    final nodeDot = _nodeDots[operation.targetId];
    if (nodeDot != null && nodeDot.compareTo(operation.dot) > 0) return;
    _nodeTombstones[operation.targetId] = operation.dot;
    _nodes.remove(operation.targetId);
  }

  void _applyEdgeUpsert(CrdtOperation operation) {
    final rawEdge = operation.value['edge'];
    if (rawEdge is! Map) return;
    final edge = CanvasEdge.fromJson(Map<String, dynamic>.from(rawEdge));
    final tombstone = _edgeTombstones[edge.id];
    if (tombstone != null && tombstone.compareTo(operation.dot) >= 0) return;
    final previous = _edgeDots[edge.id];
    if (previous != null && previous.compareTo(operation.dot) >= 0) return;
    _edgeTombstones.remove(edge.id);
    _edgeDots[edge.id] = operation.dot;
    _edges[edge.id] = edge;
  }

  void _applyEdgeDelete(CrdtOperation operation) {
    final previous = _edgeTombstones[operation.targetId];
    if (previous != null && previous.compareTo(operation.dot) >= 0) return;
    final edgeDot = _edgeDots[operation.targetId];
    if (edgeDot != null && edgeDot.compareTo(operation.dot) > 0) return;
    _edgeTombstones[operation.targetId] = operation.dot;
    _edges.remove(operation.targetId);
  }

  void _applyNodeField(CrdtOperation operation) {
    final node = _nodes[operation.targetId];
    if (node == null || operation.field == null) return;
    final key = '${operation.targetId}|${operation.field}';
    final previous = _fieldRegisters[key];
    if (previous != null && previous.dot.compareTo(operation.dot) >= 0) return;
    final value = operation.value['value'];
    _fieldRegisters[key] = CrdtRegisterValue(dot: operation.dot, value: value);
    _nodes[operation.targetId] = _setNodeField(node, operation.field!, value);
  }

  void _reapplyNodeFields(String nodeId) {
    final storedNode = _nodes[nodeId];
    if (storedNode == null) return;
    var node = storedNode;
    for (final entry in _fieldRegisters.entries) {
      if (!entry.key.startsWith('$nodeId|')) continue;
      final field = entry.key.substring(nodeId.length + 1);
      node = _setNodeField(node, field, entry.value.value);
    }
    _nodes[nodeId] = node;
  }

  void _applyTextInsert(CrdtOperation operation) {
    final field = operation.field;
    if (field == null) return;
    final sequence = _textSequenceFor(operation.targetId, field);
    final rawAfter = operation.value['after'];
    final after = rawAfter is Map
        ? CrdtDot.fromJson(Map<String, dynamic>.from(rawAfter))
        : null;
    final value = operation.value['text'];
    if (value is! String || value.isEmpty) return;
    sequence.insert(id: operation.dot, after: after, value: value);
    _materializeText(operation.targetId, field, sequence.visibleText);
  }

  void _applyTextDelete(CrdtOperation operation) {
    final field = operation.field;
    final rawTarget = operation.value['target'];
    if (field == null || rawTarget is! Map) return;
    final target = CrdtDot.fromJson(Map<String, dynamic>.from(rawTarget));
    final sequence = _textSequenceFor(operation.targetId, field);
    sequence.delete(target, operation.dot);
    _materializeText(operation.targetId, field, sequence.visibleText);
  }

  void _applyTextFormat(CrdtOperation operation) {
    final field = operation.field;
    final rawTargets = operation.value['targets'];
    final format = operation.value['format'];
    if (field == null || rawTargets is! List || format is! String) return;
    final sequence = _textSequenceFor(operation.targetId, field);
    for (final rawTarget in rawTargets) {
      if (rawTarget is Map) {
        sequence.format(
          target: CrdtDot.fromJson(Map<String, dynamic>.from(rawTarget)),
          dot: operation.dot,
          key: format,
          value: operation.value['value'],
        );
      }
    }
  }

  void _applyRasterOperation(CrdtOperation operation) {
    final raw = operation.value['operation'];
    if (raw is! Map) return;
    final operations = _rasterOperations.putIfAbsent(
      operation.targetId,
      () => [],
    );
    if (operations.any((item) => item['id'] == raw['id'])) return;
    operations.add(Map<String, dynamic>.from(raw));
  }

  void _applyStrokeUpsert(CrdtOperation operation) {
    final pageId = operation.value['pageId'];
    final layerId = operation.value['layerId'];
    final strokeId = operation.value['strokeId'];
    final rawStroke = operation.value['stroke'];
    if (pageId is! String ||
        layerId is! String ||
        strokeId is! String ||
        rawStroke is! Map ||
        !_hasDrawingLayer(
          nodeId: operation.targetId,
          pageId: pageId,
          layerId: layerId,
        )) {
      return;
    }
    final key = _strokeKey(
      nodeId: operation.targetId,
      pageId: pageId,
      layerId: layerId,
      strokeId: strokeId,
    );
    final tombstone = _strokeTombstones[key];
    if (tombstone != null && tombstone.compareTo(operation.dot) >= 0) return;
    final previous = _strokeDots[key];
    if (previous != null && previous.compareTo(operation.dot) >= 0) return;

    final stroke = DrawingStroke.fromJson(Map<String, dynamic>.from(rawStroke));
    if (stroke.id != strokeId) return;
    _strokeTombstones.remove(key);
    _strokeDots[key] = operation.dot;
    final updated = _updateDrawingPayload(
      nodeId: operation.targetId,
      pageId: pageId,
      update: (payload) => _updateLayerStrokes(
        payload,
        nodeId: operation.targetId,
        pageId: pageId,
        layerId: layerId,
        replace: stroke,
      ),
    );
    if (!updated) _strokeDots.remove(key);
  }

  void _applyStrokeDelete(CrdtOperation operation) {
    final pageId = operation.value['pageId'];
    final layerId = operation.value['layerId'];
    final strokeId = operation.value['strokeId'];
    if (pageId is! String ||
        layerId is! String ||
        strokeId is! String ||
        !_hasDrawingLayer(
          nodeId: operation.targetId,
          pageId: pageId,
          layerId: layerId,
        )) {
      return;
    }
    final key = _strokeKey(
      nodeId: operation.targetId,
      pageId: pageId,
      layerId: layerId,
      strokeId: strokeId,
    );
    final previous = _strokeTombstones[key];
    if (previous != null && previous.compareTo(operation.dot) >= 0) return;
    final strokeDot = _strokeDots[key];
    if (strokeDot != null && strokeDot.compareTo(operation.dot) > 0) return;

    _updateDrawingPayload(
      nodeId: operation.targetId,
      pageId: pageId,
      update: (payload) => _updateLayerStrokes(
        payload,
        nodeId: operation.targetId,
        pageId: pageId,
        layerId: layerId,
        deleteId: strokeId,
      ),
    );
    _strokeTombstones[key] = operation.dot;
  }

  String _strokeKey({
    required String nodeId,
    required String pageId,
    required String layerId,
    required String strokeId,
  }) => '$nodeId|$pageId|$layerId|$strokeId';

  bool _hasDrawingLayer({
    required String nodeId,
    required String pageId,
    required String layerId,
  }) {
    final node = _nodes[nodeId];
    final payload = node?.payload;
    if (payload is! DrawingPaperPayload) return false;
    final pagePayload = pageId == 'root-page'
        ? payload
        : payload.studioPages
              .where((page) => page.id == pageId)
              .map((page) => page.payload)
              .firstOrNull;
    return pagePayload?.layers.any((layer) => layer.id == layerId) ?? false;
  }

  bool _updateDrawingPayload({
    required String nodeId,
    required String pageId,
    required DrawingPaperPayload Function(DrawingPaperPayload payload) update,
  }) {
    final node = _nodes[nodeId];
    final payload = node?.payload;
    if (node == null || payload is! DrawingPaperPayload) return false;

    DrawingPaperPayload nextPayload;
    if (pageId == 'root-page') {
      nextPayload = update(payload);
    } else {
      final pageIndex = payload.studioPages.indexWhere(
        (page) => page.id == pageId,
      );
      if (pageIndex < 0) return false;
      final pages = List<DrawingPaperPage>.from(payload.studioPages);
      final page = pages[pageIndex];
      pages[pageIndex] = page.copyWith(payload: update(page.payload));
      nextPayload = payload.copyWith(studioPages: pages);
    }
    _nodes[nodeId] = node.copyWith(payload: nextPayload);
    return true;
  }

  DrawingPaperPayload _updateLayerStrokes(
    DrawingPaperPayload payload, {
    required String nodeId,
    required String pageId,
    required String layerId,
    DrawingStroke? replace,
    String? deleteId,
  }) {
    final layerIndex = payload.layers.indexWhere(
      (layer) => layer.id == layerId,
    );
    if (layerIndex < 0) return payload;
    final layer = payload.layers[layerIndex];
    final originalOrder = {
      for (var index = 0; index < layer.strokes.length; index++)
        layer.strokes[index].id: index,
    };
    final strokes = List<DrawingStroke>.from(layer.strokes);
    if (deleteId != null) {
      strokes.removeWhere((stroke) => stroke.id == deleteId);
    } else if (replace != null) {
      final index = strokes.indexWhere((stroke) => stroke.id == replace.id);
      if (index < 0) {
        strokes.add(replace);
      } else {
        strokes[index] = replace;
      }
    }
    strokes.sort((left, right) {
      final leftDot =
          _strokeDots[_strokeKey(
            nodeId: nodeId,
            pageId: pageId,
            layerId: layerId,
            strokeId: left.id,
          )];
      final rightDot =
          _strokeDots[_strokeKey(
            nodeId: nodeId,
            pageId: pageId,
            layerId: layerId,
            strokeId: right.id,
          )];
      if (leftDot == null && rightDot == null) {
        return (originalOrder[left.id] ?? 1 << 30).compareTo(
          originalOrder[right.id] ?? 1 << 30,
        );
      }
      if (leftDot == null) return -1;
      if (rightDot == null) return 1;
      return leftDot.compareTo(rightDot);
    });
    final layers = List<DrawingLayer>.from(payload.layers);
    layers[layerIndex] = layer.copyWith(strokes: strokes);
    return payload.copyWith(
      layers: layers,
      rasterRevision: payload.rasterRevision + 1,
    );
  }

  void _applyCommentUpsert(CrdtOperation operation) {
    final raw = operation.value['comment'];
    if (raw is! Map) return;
    final tombstone = _commentTombstones[operation.targetId];
    if (tombstone != null && tombstone.compareTo(operation.dot) >= 0) return;
    final previous = _commentDots[operation.targetId];
    if (previous != null && previous.compareTo(operation.dot) >= 0) return;
    _commentTombstones.remove(operation.targetId);
    _commentDots[operation.targetId] = operation.dot;
    final incoming = CanvasComment.fromJson(Map<String, dynamic>.from(raw));
    final existing = _comments[operation.targetId];
    final hasReplyOperations = _commentReplyDots.keys.any(
      (key) => key.startsWith('${operation.targetId}|'),
    );
    final hasReactionOperations = _commentReactionRegisters.keys.any(
      (key) => key.startsWith('${operation.targetId}|'),
    );
    _comments[operation.targetId] = incoming.copyWith(
      replies: hasReplyOperations
          ? existing?.replies ?? incoming.replies
          : null,
      reactions: hasReactionOperations
          ? existing?.reactions ?? incoming.reactions
          : null,
      resolved: _commentResolveRegisters[operation.targetId]?.value is bool
          ? _commentResolveRegisters[operation.targetId]!.value as bool
          : incoming.resolved,
    );
  }

  void _applyCommentDelete(CrdtOperation operation) {
    final previous = _commentTombstones[operation.targetId];
    if (previous != null && previous.compareTo(operation.dot) >= 0) return;
    final commentDot = _commentDots[operation.targetId];
    if (commentDot != null && commentDot.compareTo(operation.dot) > 0) return;
    _commentTombstones[operation.targetId] = operation.dot;
    _comments.remove(operation.targetId);
  }

  void _applyCommentReplyInsert(CrdtOperation operation) {
    final rawReply = operation.value['reply'];
    final comment = _comments[operation.targetId];
    if (rawReply is! Map || comment == null) return;
    final reply = CommentReply.fromJson(Map<String, dynamic>.from(rawReply));
    final key = '${operation.targetId}|${reply.id}';
    final previous = _commentReplyDots[key];
    if (previous != null && previous.compareTo(operation.dot) >= 0) return;
    _commentReplyDots[key] = operation.dot;
    final replies =
        comment.replies.where((existing) => existing.id != reply.id).toList()
          ..add(reply);
    replies.sort((left, right) {
      final leftDot = _commentReplyDots['${operation.targetId}|${left.id}'];
      final rightDot = _commentReplyDots['${operation.targetId}|${right.id}'];
      if (leftDot == null && rightDot == null) return 0;
      if (leftDot == null) return -1;
      if (rightDot == null) return 1;
      return leftDot.compareTo(rightDot);
    });
    _comments[operation.targetId] = comment.copyWith(replies: replies);
  }

  void _applyCommentReactionSet(CrdtOperation operation) {
    final comment = _comments[operation.targetId];
    final userId = operation.value['userId'];
    final emoji = operation.value['emoji'];
    final active = operation.value['active'];
    if (comment == null ||
        userId is! String ||
        emoji is! String ||
        active is! bool) {
      return;
    }
    final key = '${operation.targetId}|$userId|$emoji';
    final previous = _commentReactionRegisters[key];
    if (previous != null && previous.dot.compareTo(operation.dot) >= 0) return;
    final reactions = Map<String, int>.from(comment.reactions);
    final previousActive = previous?.value == true;
    if (previousActive) {
      reactions[emoji] = (reactions[emoji] ?? 1) - 1;
      if (reactions[emoji]! <= 0) reactions.remove(emoji);
    }
    if (active) reactions[emoji] = (reactions[emoji] ?? 0) + 1;
    _commentReactionRegisters[key] = CrdtRegisterValue(
      dot: operation.dot,
      value: active,
    );
    _comments[operation.targetId] = comment.copyWith(reactions: reactions);
  }

  void _applyCommentResolveSet(CrdtOperation operation) {
    final comment = _comments[operation.targetId];
    final resolved = operation.value['resolved'];
    if (comment == null || resolved is! bool) return;
    final previous = _commentResolveRegisters[operation.targetId];
    if (previous != null && previous.dot.compareTo(operation.dot) >= 0) return;
    _commentResolveRegisters[operation.targetId] = CrdtRegisterValue(
      dot: operation.dot,
      value: resolved,
    );
    _comments[operation.targetId] = comment.copyWith(resolved: resolved);
  }

  void _materializeText(String nodeId, String field, String value) {
    final node = _nodes[nodeId];
    if (node == null) return;
    _nodes[nodeId] = _setTextField(node, field, value);
  }

  CrdtTextSequence _textSequenceFor(String nodeId, String field) {
    final key = '$nodeId|$field';
    final existing = _text[key];
    if (existing != null) return existing;
    final node = _nodes[nodeId];
    final initial = node == null ? '' : _readTextField(node, field) ?? '';
    final sequence = CrdtTextSequence.seed(initial);
    _text[key] = sequence;
    _seededText.add(key);
    return sequence;
  }

  void _seedTextForDocument(CanvasDocument document) {
    for (final node in document.nodes) {
      _seedTextForNode(node);
    }
  }

  void _seedTextForNode(CanvasNode node) {
    for (final field in const ['payload.text', 'payload.label', 'name']) {
      final value = _readTextField(node, field);
      if (value == null) continue;
      final key = '${node.id}|$field';
      if (_seededText.contains(key)) continue;
      _text[key] = CrdtTextSequence.seed(value);
      _seededText.add(key);
    }
  }

  Map<String, dynamic> snapshotState() => {
    'nodes': _nodes.map((id, node) => MapEntry(id, node.toJson())),
    'edges': _edges.map((id, edge) => MapEntry(id, edge.toJson())),
    'nodeDots': _nodeDots.map((id, dot) => MapEntry(id, dot.toJson())),
    'edgeDots': _edgeDots.map((id, dot) => MapEntry(id, dot.toJson())),
    'nodeTombstones': _nodeTombstones.map(
      (id, dot) => MapEntry(id, dot.toJson()),
    ),
    'edgeTombstones': _edgeTombstones.map(
      (id, dot) => MapEntry(id, dot.toJson()),
    ),
    'commentDots': _commentDots.map((id, dot) => MapEntry(id, dot.toJson())),
    'commentTombstones': _commentTombstones.map(
      (id, dot) => MapEntry(id, dot.toJson()),
    ),
    'commentReplyDots': _commentReplyDots.map(
      (id, dot) => MapEntry(id, dot.toJson()),
    ),
    'commentReactionRegisters': _commentReactionRegisters.map(
      (id, register) => MapEntry(id, register.toJson()),
    ),
    'commentResolveRegisters': _commentResolveRegisters.map(
      (id, register) => MapEntry(id, register.toJson()),
    ),
    'strokeDots': _strokeDots.map((id, dot) => MapEntry(id, dot.toJson())),
    'strokeTombstones': _strokeTombstones.map(
      (id, dot) => MapEntry(id, dot.toJson()),
    ),
    'fieldRegisters': _fieldRegisters.map(
      (key, register) => MapEntry(key, register.toJson()),
    ),
    'text': _text.map((key, sequence) => MapEntry(key, sequence.toJson())),
    'rasterOperations': _rasterOperations,
  };

  void _restoreState(Map<String, dynamic> state) {
    void restoreNodes(Object? raw) {
      if (raw is! Map) return;
      _nodes.clear();
      for (final entry in raw.entries) {
        if (entry.value is Map) {
          final node = CanvasNode.fromJson(
            Map<String, dynamic>.from(entry.value as Map),
          );
          _nodes[entry.key as String] = node;
        }
      }
    }

    void restoreEdges(Object? raw) {
      if (raw is! Map) return;
      _edges.clear();
      for (final entry in raw.entries) {
        if (entry.value is Map) {
          final edge = CanvasEdge.fromJson(
            Map<String, dynamic>.from(entry.value as Map),
          );
          _edges[entry.key as String] = edge;
        }
      }
    }

    Map<String, CrdtDot> readDots(Object? raw) {
      if (raw is! Map) return {};
      return {
        for (final entry in raw.entries)
          if (entry.key is String && entry.value is Map)
            entry.key as String: CrdtDot.fromJson(
              Map<String, dynamic>.from(entry.value as Map),
            ),
      };
    }

    Map<String, CrdtRegisterValue> readRegisters(Object? raw) {
      if (raw is! Map) return {};
      return {
        for (final entry in raw.entries)
          if (entry.key is String && entry.value is Map)
            entry.key as String: CrdtRegisterValue.fromJson(
              Map<String, dynamic>.from(entry.value as Map),
            ),
      };
    }

    restoreNodes(state['nodes']);
    restoreEdges(state['edges']);
    _nodeDots
      ..clear()
      ..addAll(readDots(state['nodeDots']));
    _edgeDots
      ..clear()
      ..addAll(readDots(state['edgeDots']));
    _nodeTombstones
      ..clear()
      ..addAll(readDots(state['nodeTombstones']));
    _edgeTombstones
      ..clear()
      ..addAll(readDots(state['edgeTombstones']));
    _commentDots
      ..clear()
      ..addAll(readDots(state['commentDots']));
    _commentTombstones
      ..clear()
      ..addAll(readDots(state['commentTombstones']));
    _commentReplyDots
      ..clear()
      ..addAll(readDots(state['commentReplyDots']));
    _commentReactionRegisters
      ..clear()
      ..addAll(readRegisters(state['commentReactionRegisters']));
    _commentResolveRegisters
      ..clear()
      ..addAll(readRegisters(state['commentResolveRegisters']));
    _strokeDots
      ..clear()
      ..addAll(readDots(state['strokeDots']));
    _strokeTombstones
      ..clear()
      ..addAll(readDots(state['strokeTombstones']));

    final rawRegisters = state['fieldRegisters'];
    if (rawRegisters is Map) {
      _fieldRegisters
        ..clear()
        ..addAll({
          for (final entry in rawRegisters.entries)
            if (entry.key is String && entry.value is Map)
              entry.key as String: CrdtRegisterValue.fromJson(
                Map<String, dynamic>.from(entry.value as Map),
              ),
        });
    }

    final rawText = state['text'];
    if (rawText is Map) {
      _text
        ..clear()
        ..addAll({
          for (final entry in rawText.entries)
            if (entry.key is String && entry.value is Map)
              entry.key as String: CrdtTextSequence.fromJson(
                Map<String, dynamic>.from(entry.value as Map),
              ),
        });
      _seededText.addAll(_text.keys);
    }

    final rawRaster = state['rasterOperations'];
    if (rawRaster is Map) {
      _rasterOperations
        ..clear()
        ..addAll({
          for (final entry in rawRaster.entries)
            if (entry.key is String && entry.value is List)
              entry.key as String: [
                for (final value in entry.value)
                  if (value is Map) Map<String, dynamic>.from(value),
              ],
        });
    }
    for (final node in _nodes.values) {
      _reapplyNodeFields(node.id);
    }
  }

  CanvasDocument _materializeDocument() {
    return _baseDocument.copyWith(
      nodes: List<CanvasNode>.unmodifiable(_nodes.values),
      edges: List<CanvasEdge>.unmodifiable(_edges.values),
      updatedAt: _baseDocument.updatedAt,
    );
  }

  String? _readTextField(CanvasNode node, String field) {
    if (field == 'name') return node.name;
    if (field == 'payload.text') {
      final payload = node.payload;
      if (payload is TextPayload) return payload.text;
      if (payload is StickyNotePayload) return payload.text;
    }
    if (field == 'payload.label' && node.payload is ShapePayload) {
      return (node.payload as ShapePayload).label;
    }
    return null;
  }

  CanvasNode _setTextField(CanvasNode node, String field, String value) {
    if (field == 'name') return node.copyWith(name: value);
    if (field == 'payload.text') {
      final payload = node.payload;
      if (payload is TextPayload) {
        return node.copyWith(payload: payload.copyWith(text: value));
      }
      if (payload is StickyNotePayload) {
        return node.copyWith(payload: payload.copyWith(text: value));
      }
    }
    if (field == 'payload.label' && node.payload is ShapePayload) {
      return node.copyWith(
        payload: (node.payload as ShapePayload).copyWith(label: value),
      );
    }
    return node;
  }

  CanvasNode _setNodeField(CanvasNode node, String field, Object? value) {
    switch (field) {
      case 'x':
        return node.copyWith(x: _doubleValue(value, node.x));
      case 'y':
        return node.copyWith(y: _doubleValue(value, node.y));
      case 'width':
        return node.copyWith(width: _doubleValue(value, node.width));
      case 'height':
        return node.copyWith(height: _doubleValue(value, node.height));
      case 'rotation':
        return node.copyWith(rotation: _doubleValue(value, node.rotation));
      case 'opacity':
        return node.copyWith(opacity: _doubleValue(value, node.opacity));
      case 'zIndex':
        return node.copyWith(zIndex: _intValue(value, node.zIndex));
      case 'visible':
        return node.copyWith(visible: value as bool? ?? node.visible);
      case 'locked':
        return node.copyWith(locked: value as bool? ?? node.locked);
      case 'parentId':
        return node.copyWith(parentId: value as String?);
      case 'name':
        return node.copyWith(name: value as String?);
      case 'payload':
        if (value is Map) {
          return node.copyWith(
            payload: NodePayload.fromJson(
              node.type,
              Map<String, dynamic>.from(value),
            ),
          );
        }
    }
    return node;
  }

  double _doubleValue(Object? value, double fallback) =>
      value is num && value.toDouble().isFinite ? value.toDouble() : fallback;

  int _intValue(Object? value, int fallback) =>
      value is num ? value.toInt() : fallback;
}

extension CrdtCanvasCommentSnapshot on CrdtDocumentSession {
  List<CanvasComment> get comments => List.unmodifiable(_comments.values);

  String encodeState() => jsonEncode({
    'projectId': projectId,
    'version': version.toJson(),
    'document': document.toJson(),
    'comments': comments.map((comment) => comment.toJson()).toList(),
    'crdt': snapshotState(),
  });
}
