import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:varian/data/local/local_storage_service.dart';
import 'package:varian/domain/models/document.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/features/history/snapshot_manager.dart';

class NodeHistoryEntry {
  final DateTime timestamp;
  final CanvasNode snapshot;

  const NodeHistoryEntry({required this.timestamp, required this.snapshot});
}

class NodeHistoryState {
  final Map<String, List<NodeHistoryEntry>> entriesByNodeId;

  const NodeHistoryState({this.entriesByNodeId = const {}});

  NodeHistoryState copyWith({
    Map<String, List<NodeHistoryEntry>>? entriesByNodeId,
  }) {
    return NodeHistoryState(
      entriesByNodeId: entriesByNodeId ?? this.entriesByNodeId,
    );
  }
}

final nodeHistoryProvider =
    StateNotifierProvider<NodeHistoryNotifier, NodeHistoryState>((ref) {
      return NodeHistoryNotifier();
    });

class NodeHistoryNotifier extends StateNotifier<NodeHistoryState> {
  static const int _maxEntriesPerNode = 50;

  NodeHistoryNotifier() : super(const NodeHistoryState());

  void recordSnapshot(CanvasNode node) {
    final map = Map<String, List<NodeHistoryEntry>>.from(state.entriesByNodeId);
    final list = List<NodeHistoryEntry>.from(map[node.id] ?? const []);
    list.add(
      NodeHistoryEntry(
        timestamp: DateTime.now(),
        snapshot: node.copyWith(payload: node.payload.clone()),
      ),
    );
    if (list.length > _maxEntriesPerNode) {
      list.removeAt(0);
    }
    map[node.id] = list;
    state = NodeHistoryState(entriesByNodeId: map);
  }

  List<NodeHistoryEntry> historyFor(String nodeId) {
    return state.entriesByNodeId[nodeId] ?? const [];
  }

  void clearNode(String nodeId) {
    final map = Map<String, List<NodeHistoryEntry>>.from(state.entriesByNodeId);
    map.remove(nodeId);
    state = NodeHistoryState(entriesByNodeId: map);
  }

  void clear() {
    state = const NodeHistoryState();
  }
}

class BoardHistoryState {
  final List<DocumentSnapshotRecord> snapshots;

  const BoardHistoryState({this.snapshots = const []});

  BoardHistoryState copyWith({List<DocumentSnapshotRecord>? snapshots}) {
    return BoardHistoryState(snapshots: snapshots ?? this.snapshots);
  }
}

final boardHistoryProvider =
    StateNotifierProvider<BoardHistoryNotifier, BoardHistoryState>((ref) {
      return BoardHistoryNotifier();
    });

class BoardHistoryNotifier extends StateNotifier<BoardHistoryState> {
  static const int _maxSnapshots = 20;

  BoardHistoryNotifier() : super(const BoardHistoryState());

  List<DocumentSnapshotRecord> get snapshots => state.snapshots;

  void addSnapshot(CanvasDocument document, {String? description}) {
    final list = List<DocumentSnapshotRecord>.from(state.snapshots);
    list.add(
      DocumentSnapshotRecord(
        id: 'snap_${DateTime.now().microsecondsSinceEpoch}',
        description: description ?? 'Autosave snapshot',
        timestamp: DateTime.now(),
        document: document,
      ),
    );
    if (list.length > _maxSnapshots) {
      list.removeAt(0);
    }
    state = BoardHistoryState(snapshots: list);
  }

  void clear() {
    state = const BoardHistoryState();
  }
}

final persistedVersionsProvider =
    StateNotifierProvider.family<
      PersistedVersionsNotifier,
      AsyncValue<List<DocumentSnapshotRecord>>,
      String
    >((ref, projectId) {
      return PersistedVersionsNotifier(LocalStorageService(), projectId);
    });

class PersistedVersionsNotifier
    extends StateNotifier<AsyncValue<List<DocumentSnapshotRecord>>> {
  final LocalStorageService _storage;
  final String projectId;

  PersistedVersionsNotifier(this._storage, this.projectId)
    : super(const AsyncValue.loading()) {
    load();
  }

  Future<void> load() async {
    try {
      state = AsyncValue.data(await _storage.loadVersions(projectId));
    } catch (error, stackTrace) {
      state = AsyncValue.error(error, stackTrace);
    }
  }

  Future<DocumentSnapshotRecord> save(
    CanvasDocument document, {
    required String description,
  }) async {
    final record = await _storage.saveVersion(
      projectId,
      document,
      description: description,
    );
    await load();
    return record;
  }

  Future<void> delete(String versionId) async {
    await _storage.deleteVersion(projectId, versionId);
    await load();
  }
}
