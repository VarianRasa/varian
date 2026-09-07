import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:varian/data/local/local_storage_service.dart';
import 'package:varian/data/remote/supabase_service.dart';
import 'package:varian/domain/models/document.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/features/canvas/state/document_edges_provider.dart';
import 'package:varian/features/drawing_paper/domain/services/drawing_paper_renderer.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/viewport_provider.dart';
import 'package:varian/features/collaboration/state/collaboration_session_provider.dart';
import 'package:varian/features/history/history_provider.dart';

enum SyncStatus {
  localOnly,
  localSaved,
  localDegraded,
  syncing,
  synced,
  cloudPending,
  error,
}

class SyncState {
  final SyncStatus status;
  final String? errorMessage;
  final DateTime lastSyncedAt;

  const SyncState({
    this.status = SyncStatus.localOnly,
    this.errorMessage,
    required this.lastSyncedAt,
  });

  SyncState copyWith({
    SyncStatus? status,
    String? errorMessage,
    DateTime? lastSyncedAt,
  }) {
    return SyncState(
      status: status ?? this.status,
      errorMessage: errorMessage ?? this.errorMessage,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
    );
  }
}

final syncStatusProvider = StateProvider<SyncState>((ref) {
  return SyncState(status: SyncStatus.localOnly, lastSyncedAt: DateTime.now());
});

final localStorageServiceProvider = Provider<LocalStorageService>((ref) {
  return LocalStorageService();
});

final supabaseSyncServiceProvider = Provider<SupabaseSyncService>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return SupabaseSyncService(client);
});

final autosaveControllerProvider = Provider.autoDispose<AutosaveController>((
  ref,
) {
  final controller = AutosaveController(ref);
  ref.onDispose(() => controller.dispose());
  return controller;
});

class AutosaveController {
  final Ref _ref;
  Timer? _debounceTimer;
  Timer? _cloudRetryTimer;
  String? _activeProjectId;
  CanvasDocument? _pendingCloudDocument;
  int _cloudRetryCount = 0;
  bool _disposed = false;

  AutosaveController(this._ref);

  bool get isInitialized => _activeProjectId != null;

  void init(String projectId) {
    _disposed = false;
    _activeProjectId = projectId;
    _ref.read(boardHistoryProvider.notifier).clear();
    _ref.listen(documentNodesProvider, (previous, next) {
      _triggerDebouncedSave();
    });
    _ref.listen(documentEdgesProvider, (previous, next) {
      _triggerDebouncedSave();
    });
    _ref.listen(viewportProvider, (previous, next) {
      _triggerDebouncedSave();
    });
    _setStatus(SyncStatus.localOnly);
  }

  void _triggerDebouncedSave() {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 800), () {
      saveImmediately();
    });
  }

  CanvasDocument currentDocument() {
    final projectId = _activeProjectId;
    if (projectId == null) {
      throw StateError('Autosave controller is not initialized.');
    }
    return CanvasDocument(
      projectId: projectId,
      nodes: _ref.read(documentNodesProvider),
      edges: _ref.read(documentEdgesProvider),
      viewport: _ref.read(viewportProvider),
      updatedAt: DateTime.now(),
    );
  }

  Future<void> restoreDocument(CanvasDocument document) async {
    if (_disposed || _activeProjectId != document.projectId) return;
    _ref.read(documentNodesProvider.notifier).setNodes(document.nodes);
    _ref.read(documentEdgesProvider.notifier).setEdges(document.edges);
    _ref
        .read(viewportProvider.notifier)
        .setPosition(document.viewport.x, document.viewport.y);
    _ref.read(viewportProvider.notifier).setZoom(document.viewport.zoom);
    _ref.read(historyProvider.notifier).clear();
    _ref.read(nodeHistoryProvider.notifier).clear();
    await saveImmediately();
  }

  Future<void> saveImmediately() async {
    _debounceTimer?.cancel();
    if (_disposed || _activeProjectId == null) return;

    var doc = currentDocument();

    final localStorage = _ref.read(localStorageServiceProvider);
    try {
      doc = await localStorage.prepareDocument(doc);
    } catch (_) {
      // Local JSON and replayable edits remain the fallback when preview
      // generation is unavailable on the current platform.
    }
    final LocalSaveResult localResult;
    try {
      localResult = await localStorage.saveDocument(doc);
    } on LocalStorageException catch (error) {
      _ref.read(syncStatusProvider.notifier).state = SyncState(
        status: SyncStatus.error,
        errorMessage: error.message,
        lastSyncedAt: DateTime.now(),
      );
      return;
    } catch (_) {
      _ref.read(syncStatusProvider.notifier).state = SyncState(
        status: SyncStatus.error,
        errorMessage: 'Penyimpanan lokal gagal. Periksa ruang browser.',
        lastSyncedAt: DateTime.now(),
      );
      return;
    }

    _ref.read(boardHistoryProvider.notifier).addSnapshot(doc);
    _pendingCloudDocument = doc;
    _cloudRetryCount = 0;
    _setStatus(
      localResult == LocalSaveResult.degraded
          ? SyncStatus.localDegraded
          : SyncStatus.localSaved,
      errorMessage: localResult == LocalSaveResult.degraded
          ? 'Data gambar besar dilewati pada penyimpanan browser.'
          : null,
    );

    await _syncCloud(doc);
  }

  Future<CanvasDocument> _prepareCloudDocument(
    CanvasDocument document,
    SupabaseSyncService sync,
  ) async {
    final nodes = List.of(document.nodes);
    for (var index = 0; index < nodes.length; index++) {
      final node = nodes[index];
      final payload = node.payload;
      if (payload is! DrawingPaperPayload) continue;
      Uint8List? bytes;
      try {
        bytes = await DrawingPaperRenderer.renderPng(payload);
      } catch (_) {
        bytes = null;
      }
      if (bytes == null) {
        nodes[index] = node.copyWith(
          payload: payload.copyWith(compositePreviewRef: null),
        );
        continue;
      }
      final documentId = payload.rasterDocumentId.isEmpty
          ? node.id
          : payload.rasterDocumentId;
      final path =
          'drawing-paper/${document.projectId}/$documentId/${payload.rasterRevision}.png';
      final remoteReference = await sync.uploadAsset(
        bucket: 'assets',
        path: path,
        bytes: bytes,
        contentType: 'image/png',
      );
      nodes[index] = node.copyWith(
        payload: payload.copyWith(compositePreviewRef: remoteReference),
      );
    }
    return document.copyWith(nodes: nodes);
  }

  Future<void> _syncCloud(CanvasDocument doc) async {
    if (_disposed) return;
    final supabaseSync = _ref.read(supabaseSyncServiceProvider);
    if (!supabaseSync.isConfigured) {
      _setStatus(SyncStatus.localSaved);
      return;
    }

    _setStatus(SyncStatus.syncing);
    try {
      final collaboration = _ref.read(
        collaborationSessionProvider(doc.projectId).notifier,
      );
      if (collaboration.isStarted) {
        // Keep binary preview preparation on the existing asset path, but make
        // the CRDT snapshot the only document write for collaborative rooms.
        await _prepareCloudDocument(doc, supabaseSync);
        final persisted = await collaboration.persistSnapshot();
        if (!persisted) {
          throw const SyncException(
            'Collaboration room is offline; pending operations are queued.',
          );
        }
      } else {
        final cloudDocument = await _prepareCloudDocument(doc, supabaseSync);
        await supabaseSync.syncDocumentSnapshot(cloudDocument);
      }
      _pendingCloudDocument = null;
      _cloudRetryTimer?.cancel();
      _cloudRetryCount = 0;
      _setStatus(SyncStatus.synced);
    } catch (error) {
      debugPrint('[AutosaveController] Remote sync failed: $error');
      _setStatus(
        SyncStatus.cloudPending,
        errorMessage: 'Cloud sync tertunda. Data lokal sudah tersimpan.',
      );
      if (_isRetryableCloudError(error)) _scheduleCloudRetry();
    }
  }

  bool _isRetryableCloudError(Object error) {
    final cause = error is SyncException ? error.cause : error;
    final text = cause?.toString().toLowerCase() ?? '';
    return cause is TimeoutException ||
        cause is http.ClientException ||
        text.contains('network') ||
        text.contains('timeout') ||
        text.contains('failed to fetch');
  }

  void _scheduleCloudRetry() {
    if (_cloudRetryCount >= 3 || _pendingCloudDocument == null) return;
    _cloudRetryTimer?.cancel();
    const delays = [
      Duration(seconds: 2),
      Duration(seconds: 5),
      Duration(seconds: 15),
    ];
    final delay = delays[_cloudRetryCount++];
    _cloudRetryTimer = Timer(delay, () {
      if (_disposed) return;
      final pending = _pendingCloudDocument;
      if (pending != null) _syncCloud(pending);
    });
  }

  void _setStatus(SyncStatus status, {String? errorMessage}) {
    _ref.read(syncStatusProvider.notifier).state = SyncState(
      status: status,
      errorMessage: errorMessage,
      lastSyncedAt: DateTime.now(),
    );
  }

  void dispose() {
    _disposed = true;
    _debounceTimer?.cancel();
    _cloudRetryTimer?.cancel();
    _pendingCloudDocument = null;
  }
}
