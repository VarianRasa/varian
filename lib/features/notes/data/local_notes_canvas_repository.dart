import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/features/collaboration/domain/crdt_primitives.dart';
import 'package:varian/features/notes/data/notes_canvas_repository.dart';
import 'package:varian/features/notes/domain/notes_canvas_board.dart';
import 'package:varian/features/notes/domain/notes_canvas_document.dart';
import 'package:varian/features/notes/domain/notes_canvas_operation.dart';

const _canvasStoragePrefix = 'ccs_local_notes_canvas_v1_';

/// Local-only spatial Notes Canvas repository backed by [SharedPreferences].
class LocalNotesCanvasRepository implements NotesCanvasRepository {
  LocalNotesCanvasRepository({
    // Preserve this public named argument while the backing field stays private.
    required String? Function() resolveAccountId,
  }) : _resolveAccountId = // ignore: prefer_initializing_formals
           resolveAccountId; // ignore: prefer_initializing_formals // ignore: prefer_initializing_formals

  final String? Function() _resolveAccountId;
  Future<void> _queue = Future<void>.value();
  final Map<String, String> _memoryFallback = {};

  Future<SharedPreferences?> _safePrefs() async {
    try {
      return await SharedPreferences.getInstance();
    } catch (_) {
      return null;
    }
  }

  Future<T> _synchronized<T>(Future<T> Function() action) {
    final completer = Completer<T>();
    _queue = _queue.then((_) async {
      try {
        completer.complete(await action());
      } catch (error, stackTrace) {
        completer.completeError(error, stackTrace);
      }
    });
    return completer.future;
  }

  String _requireAccount(String? expectedAccountId) {
    final accountId = _resolveAccountId()?.trim();
    if (accountId == null || accountId.isEmpty) {
      throw StateError('Sign in to access Notes Canvas.');
    }
    if (expectedAccountId != null && accountId != expectedAccountId) {
      throw StateError('The signed-in account changed during this action.');
    }
    return accountId;
  }

  String _storageKey(String accountId) => '$_canvasStoragePrefix$accountId';

  Future<_LocalCanvasStore> _readStore(String accountId) async {
    final key = _storageKey(accountId);
    final prefs = await _safePrefs();
    final raw = prefs?.getString(key) ?? _memoryFallback[key];
    if (raw == null || raw.isEmpty) return _LocalCanvasStore.empty();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return _LocalCanvasStore.fromJson(decoded);
      }
      if (decoded is Map) {
        return _LocalCanvasStore.fromJson(Map<String, dynamic>.from(decoded));
      }
    } catch (_) {
      // Ignore malformed stored state and start clean.
    }
    return _LocalCanvasStore.empty();
  }

  Future<void> _writeStore(String accountId, _LocalCanvasStore store) async {
    final key = _storageKey(accountId);
    final encoded = jsonEncode(store.toJson());
    _memoryFallback[key] = encoded;
    final prefs = await _safePrefs();
    await prefs?.setString(key, encoded);
  }

  @override
  Future<List<NotesCanvasBoard>> listBoards({
    required String? projectId,
    required String expectedAccountId,
  }) => _synchronized(() async {
    final accountId = _requireAccount(expectedAccountId);
    final store = await _readStore(accountId);
    final boards =
        store.boards.values
            .where(
              (board) =>
                  board.projectId == projectId &&
                  (projectId != null || board.ownerUserId == accountId),
            )
            .toList(growable: false)
          ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return boards;
  });

  @override
  Future<NotesCanvasBoard> getBoard({
    required String boardId,
    required String expectedAccountId,
  }) => _synchronized(() async {
    final accountId = _requireAccount(expectedAccountId);
    final store = await _readStore(accountId);
    final board = store.boards[boardId];
    if (board == null) throw const NotesCanvasUnavailableException();
    return board;
  });

  @override
  Future<NotesCanvasBoard> createBoard({
    required String boardId,
    required String title,
    required String? projectId,
    required NotesCanvasDocument document,
    required String expectedAccountId,
  }) => _synchronized(() async {
    final accountId = _requireAccount(expectedAccountId);
    if (document.boardId != boardId ||
        title.trim().isEmpty ||
        title.trim().length > 120) {
      throw const FormatException('Notes Canvas board input is invalid.');
    }
    document.boardState.validate();
    final store = await _readStore(accountId);
    final now = DateTime.now().toUtc();
    final board = NotesCanvasBoard(
      id: boardId,
      ownerUserId: accountId,
      createdBy: accountId,
      projectId: projectId,
      title: title.trim(),
      state: document.boardState,
      crdtSnapshot: Map.unmodifiable(document.snapshotState()),
      versionVector: document.versionVector,
      revision: 1,
      snapshotServerSequence: 0,
      createdAt: now,
      updatedAt: now,
    );
    store.boards[boardId] = board;
    store.operations[boardId] = [];
    await _writeStore(accountId, store);
    return board;
  });

  @override
  Future<int> appendOperation({
    required String boardId,
    required NotesCanvasOperation operation,
    required String expectedAccountId,
  }) => _synchronized(() async {
    final accountId = _requireAccount(expectedAccountId);
    operation.validate();
    if (operation.boardId != boardId) {
      throw const FormatException('Canvas operation targets another board.');
    }
    final store = await _readStore(accountId);
    final board = store.boards[boardId];
    if (board == null) throw const NotesCanvasUnavailableException();
    final ops = store.operations.putIfAbsent(boardId, () => []);
    final currentSequence = ops.isEmpty
        ? board.snapshotServerSequence
        : ops.last.serverSequence;
    final existing = ops
        .where((record) => record.operation.opId == operation.opId)
        .firstOrNull;
    if (existing != null) {
      return existing.serverSequence;
    }
    final document = NotesCanvasDocument.fromSnapshot(board.crdtSnapshot);
    if (document.applyRemoteOperation(operation) != CrdtApplyStatus.applied) {
      return currentSequence;
    }
    final nextSequence = currentSequence + 1;
    ops.add(
      NotesCanvasOperationRecord(
        serverSequence: nextSequence,
        operation: operation,
      ),
    );
    store.boards[boardId] = NotesCanvasBoard(
      id: board.id,
      ownerUserId: board.ownerUserId,
      createdBy: board.createdBy,
      projectId: board.projectId,
      title: board.title,
      state: document.boardState,
      crdtSnapshot: Map.unmodifiable(document.snapshotState()),
      versionVector: document.versionVector,
      revision: board.revision + 1,
      snapshotServerSequence: nextSequence,
      createdAt: board.createdAt,
      updatedAt: DateTime.now().toUtc(),
    );
    await _writeStore(accountId, store);
    return nextSequence;
  });

  @override
  Future<int> appendOperations({
    required String boardId,
    required List<NotesCanvasOperation> operations,
    required String expectedAccountId,
  }) => _synchronized(() async {
    final accountId = _requireAccount(expectedAccountId);
    if (operations.isEmpty) return 0;
    for (final operation in operations) {
      operation.validate();
      if (operation.boardId != boardId) {
        throw const FormatException('Canvas operation targets another board.');
      }
    }
    final store = await _readStore(accountId);
    final board = store.boards[boardId];
    if (board == null) throw const NotesCanvasUnavailableException();
    final ops = store.operations.putIfAbsent(boardId, () => []);
    var nextSequence = ops.isEmpty
        ? board.snapshotServerSequence
        : ops.last.serverSequence;
    final document = NotesCanvasDocument.fromSnapshot(board.crdtSnapshot);
    var appliedCount = 0;
    for (final operation in operations) {
      if (ops.any((record) => record.operation.opId == operation.opId)) {
        continue;
      }
      if (document.applyRemoteOperation(operation) != CrdtApplyStatus.applied) {
        continue;
      }
      nextSequence += 1;
      appliedCount += 1;
      ops.add(
        NotesCanvasOperationRecord(
          serverSequence: nextSequence,
          operation: operation,
        ),
      );
    }
    if (appliedCount == 0) {
      return nextSequence;
    }
    store.boards[boardId] = NotesCanvasBoard(
      id: board.id,
      ownerUserId: board.ownerUserId,
      createdBy: board.createdBy,
      projectId: board.projectId,
      title: board.title,
      state: document.boardState,
      crdtSnapshot: Map.unmodifiable(document.snapshotState()),
      versionVector: document.versionVector,
      revision: board.revision + appliedCount,
      snapshotServerSequence: nextSequence,
      createdAt: board.createdAt,
      updatedAt: DateTime.now().toUtc(),
    );
    await _writeStore(accountId, store);
    return nextSequence;
  });

  @override
  Future<List<NotesCanvasOperationRecord>> listOperations({
    required String boardId,
    required int afterSequence,
    required String expectedAccountId,
    int limit = 500,
  }) => _synchronized(() async {
    final accountId = _requireAccount(expectedAccountId);
    if (afterSequence < 0) {
      throw RangeError.value(afterSequence, 'afterSequence');
    }
    final store = await _readStore(accountId);
    final ops =
        store.operations[boardId] ?? const <NotesCanvasOperationRecord>[];
    return ops
        .where((record) => record.serverSequence > afterSequence)
        .take(limit.clamp(1, 1000))
        .toList(growable: false);
  });

  @override
  Future<NotesCanvasBoard> materializeSnapshot({
    required String boardId,
    required int expectedRevision,
    required int throughServerSequence,
    required NotesCanvasDocument document,
    required String expectedAccountId,
  }) => _synchronized(() async {
    final accountId = _requireAccount(expectedAccountId);
    if (document.boardId != boardId ||
        expectedRevision < 1 ||
        throughServerSequence < 0) {
      throw const FormatException('Canvas snapshot input is invalid.');
    }
    document.boardState.validate();
    final store = await _readStore(accountId);
    final board = store.boards[boardId];
    if (board == null) throw const NotesCanvasUnavailableException();
    if (board.revision != expectedRevision) {
      throw const NotesCanvasRevisionConflictException();
    }
    final updated = NotesCanvasBoard(
      id: board.id,
      ownerUserId: board.ownerUserId,
      createdBy: board.createdBy,
      projectId: board.projectId,
      title: board.title,
      state: document.boardState,
      crdtSnapshot: Map.unmodifiable(document.snapshotState()),
      versionVector: document.versionVector,
      revision: board.revision + 1,
      snapshotServerSequence: throughServerSequence,
      createdAt: board.createdAt,
      updatedAt: DateTime.now().toUtc(),
    );
    store.boards[boardId] = updated;
    await _writeStore(accountId, store);
    return updated;
  });

  @override
  Future<NotesCanvasBoard> renameBoard({
    required String boardId,
    required String title,
    required String expectedAccountId,
  }) => _synchronized(() async {
    final accountId = _requireAccount(expectedAccountId);
    final trimmed = title.trim();
    if (trimmed.isEmpty || trimmed.length > 120) {
      throw const FormatException('Notes Canvas board input is invalid.');
    }
    final store = await _readStore(accountId);
    final board = store.boards[boardId];
    if (board == null) throw const NotesCanvasUnavailableException();
    final updated = NotesCanvasBoard(
      id: board.id,
      ownerUserId: board.ownerUserId,
      createdBy: board.createdBy,
      projectId: board.projectId,
      title: trimmed,
      state: board.state,
      crdtSnapshot: board.crdtSnapshot,
      versionVector: board.versionVector,
      revision: board.revision + 1,
      snapshotServerSequence: board.snapshotServerSequence,
      createdAt: board.createdAt,
      updatedAt: DateTime.now().toUtc(),
    );
    store.boards[boardId] = updated;
    await _writeStore(accountId, store);
    return updated;
  });

  @override
  Future<void> deleteBoard({
    required String boardId,
    required String expectedAccountId,
  }) => _synchronized(() async {
    final accountId = _requireAccount(expectedAccountId);
    final store = await _readStore(accountId);
    final removed = store.boards.remove(boardId);
    if (removed == null) throw const NotesCanvasUnavailableException();
    store.operations.remove(boardId);
    await _writeStore(accountId, store);
  });
}

class _LocalCanvasStore {
  _LocalCanvasStore({required this.boards, required this.operations});

  final Map<String, NotesCanvasBoard> boards;
  final Map<String, List<NotesCanvasOperationRecord>> operations;

  factory _LocalCanvasStore.empty() =>
      _LocalCanvasStore(boards: {}, operations: {});

  factory _LocalCanvasStore.fromJson(Map<String, dynamic> json) {
    final boards = <String, NotesCanvasBoard>{};
    final rawBoards = json['boards'];
    if (rawBoards is List) {
      for (final item in rawBoards.whereType<Map>()) {
        final board = NotesCanvasBoard.fromJson(
          Map<String, dynamic>.from(item),
        );
        boards[board.id] = board;
      }
    }
    final operations = <String, List<NotesCanvasOperationRecord>>{};
    final rawOperations = json['operations'];
    if (rawOperations is Map) {
      for (final entry in rawOperations.entries) {
        if (entry.key is! String || entry.value is! List) continue;
        operations[entry.key as String] = (entry.value as List)
            .whereType<Map>()
            .map(
              (row) => NotesCanvasOperationRecord.fromJson(
                Map<String, dynamic>.from(row),
              ),
            )
            .toList();
      }
    }
    return _LocalCanvasStore(boards: boards, operations: operations);
  }

  Map<String, dynamic> toJson() => {
    'version': 1,
    'boards': [for (final board in boards.values) _boardToJson(board)],
    'operations': {
      for (final entry in operations.entries)
        entry.key: [
          for (final record in entry.value)
            {
              'server_sequence': record.serverSequence,
              'operation_json': record.operation.toJson(),
            },
        ],
    },
  };

  static Map<String, dynamic> _boardToJson(NotesCanvasBoard board) => {
    'id': board.id,
    'owner_user_id': board.ownerUserId,
    'created_by': board.createdBy,
    'project_id': board.projectId,
    'title': board.title,
    'state_json': board.state.toJson(),
    'crdt_snapshot_json': board.crdtSnapshot,
    'version_vector': board.versionVector.values,
    'revision': board.revision,
    'snapshot_server_sequence': board.snapshotServerSequence,
    'created_at': board.createdAt.toUtc().toIso8601String(),
    'updated_at': board.updatedAt.toUtc().toIso8601String(),
  };
}
