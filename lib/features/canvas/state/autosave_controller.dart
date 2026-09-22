import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:varian/data/local/local_storage_service.dart';
import 'package:varian/data/local/durable/project_session.dart';
import 'package:varian/data/remote/supabase_service.dart';
import 'package:varian/domain/models/document.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/features/canvas/state/document_edges_provider.dart';
import 'package:varian/features/drawing_paper/domain/services/drawing_paper_renderer.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/document_assets_provider.dart';
import 'package:varian/features/canvas/state/design_token_provider.dart';
import 'package:varian/features/canvas/state/viewport_provider.dart';
import 'package:varian/features/canvas/domain/canvas_navigation.dart';
import 'package:varian/features/collaboration/state/collaboration_session_provider.dart';
import 'package:varian/features/history/history_provider.dart';
import 'package:varian/features/history/snapshot_manager.dart';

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

final projectPersistenceSessionProvider = Provider.autoDispose
    .family<ProjectSession, String>((ref, projectId) {
      return ref.watch(projectSessionProvider(projectId));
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
  CanvasNavigationState? _navigationState;
  int _cloudRetryCount = 0;
  int _lifecycleGeneration = 0;
  bool _disposed = false;

  AutosaveController(this._ref);

  bool get isInitialized => _activeProjectId != null;

  void updateNavigation(
    CanvasNavigationState navigation, {
    bool scheduleSave = true,
  }) {
    _navigationState = navigation;
    if (scheduleSave && isInitialized) _triggerDebouncedSave();
  }

  void init(String projectId) {
    _lifecycleGeneration++;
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
    _ref.listen(designTokenSetProvider, (previous, next) {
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
      navigation: _navigationState?.toJson() ?? const {},
      assets: _ref.read(documentAssetsProvider),
      tokens: _ref.read(designTokenSetProvider),
      updatedAt: DateTime.now(),
    );
  }

  Future<void> restoreDocument(CanvasDocument document) async {
    if (_disposed || _activeProjectId != document.projectId) return;
    _ref.read(documentNodesProvider.notifier).setNodes(document.nodes);
    _ref.read(documentEdgesProvider.notifier).setEdges(document.edges);
    _ref.read(documentAssetsProvider.notifier).setManifest(document.assets);
    _ref.read(designTokenSetProvider.notifier).setSet(document.tokens);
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
    final generation = _lifecycleGeneration;
    final accountId = _currentAccountId();
    if (!_isCurrent(generation) || _activeProjectId == null) return;

    var doc = currentDocument();

    final localStorage = _ref.read(localStorageServiceProvider);
    final durableSession = _ref.read(
      projectPersistenceSessionProvider(doc.projectId),
    );
    try {
      doc = await localStorage.prepareDocument(doc);
    } catch (_) {
      // Local JSON and replayable edits remain the fallback when preview
      // generation is unavailable on the current platform.
    }
    if (!_isCurrent(generation)) return;
    LocalSaveResult? localResult;
    var durableSaved = false;
    try {
      await durableSession.saveDocument(doc, navigation: _navigationState);
      durableSaved = true;
    } catch (error) {
      if (!_isCurrent(generation)) return;
      debugPrint('[AutosaveController] Durable persistence failed: $error');
      // SharedPreferences remains a compatibility fallback, but it must not
      // become the authoritative write when the durable project store works.
    }
    if (!_isCurrent(generation)) return;

    try {
      localResult = await localStorage.saveDocument(
        doc,
        shouldWriteMetadata: () =>
            _isCurrent(generation) && _accountIsCurrent(accountId),
      );
    } on LocalStorageException catch (error) {
      if (!_isCurrent(generation)) return;
      if (!durableSaved) {
        _setStatus(
          SyncStatus.error,
          errorMessage: error.message,
        );
        return;
      }
      _setStatus(
        SyncStatus.localDegraded,
        errorMessage: 'Data durable tersimpan; fallback legacy gagal.',
      );
    } catch (_) {
      if (!_isCurrent(generation)) return;
      if (!durableSaved) {
        _setStatus(
          SyncStatus.error,
          errorMessage: 'Penyimpanan lokal gagal. Periksa ruang browser.',
        );
        return;
      }
      _setStatus(
        SyncStatus.localDegraded,
        errorMessage: 'Data durable tersimpan; fallback legacy gagal.',
      );
    }

    _ref.read(boardHistoryProvider.notifier).addSnapshot(doc);
    try {
      final commandReplay = _ref
          .read(historyProvider.notifier)
          .exportReplay(doc.projectId);
      await _ref
          .read(persistedAutoCheckpointsProvider(doc.projectId).notifier)
          .save(doc, commandReplay: commandReplay);
      final checkpoints = await durableSession.store.loadAutoCheckpoints(
        doc.projectId,
      );
      final latest = checkpoints.isEmpty ? null : checkpoints.last;
      final record =
          latest?.document.toJson().toString() == doc.toJson().toString()
          ? latest
          : DocumentSnapshotRecord(
              id: 'auto_${DateTime.now().microsecondsSinceEpoch}',
              description: 'Autosave checkpoint',
              timestamp: DateTime.now(),
              document: doc,
              commandReplay: commandReplay,
            );
      if (record != null && (latest == null || !identical(record, latest))) {
        final bounded = [...checkpoints, record];
        await durableSession.store.saveAutoCheckpoints(
          doc.projectId,
          bounded.length > LocalStorageService.maxVersions
              ? bounded.sublist(
                  bounded.length - LocalStorageService.maxVersions,
                )
              : bounded,
        );
      }
    } catch (error) {
      if (!_isCurrent(generation)) return;
      debugPrint(
        '[AutosaveController] Auto checkpoint persistence failed: $error',
      );
    }
    if (!_isCurrent(generation)) return;
    _pendingCloudDocument = doc;
    _cloudRetryCount = 0;
    _setStatus(
      !durableSaved ||
          localResult == null ||
          localResult == LocalSaveResult.degraded
          ? SyncStatus.localDegraded
          : SyncStatus.localSaved,
      errorMessage: !durableSaved
          ? 'Penyimpanan durable gagal. Data legacy tersimpan.'
          : localResult == LocalSaveResult.degraded
          ? 'Data gambar besar dilewati pada penyimpanan browser.'
          : null,
    );

    await _syncCloud(doc, generation: generation, accountId: accountId);
  }

  String? _currentAccountId() {
    final client = _ref.read(supabaseClientProvider);
    return client?.auth.currentUser?.id ?? client?.auth.currentSession?.user.id;
  }

  bool _accountIsCurrent(String? accountId) => _currentAccountId() == accountId;

  bool _isCurrent(int generation) =>
      !_disposed && generation == _lifecycleGeneration;

  Future<CanvasDocument> _prepareCloudDocument(
    CanvasDocument document,
    SupabaseSyncService sync, {
    required int generation,
    required String? accountId,
  }) async {
    final nodes = List.of(document.nodes);
    for (var index = 0; index < nodes.length; index++) {
      if (!_isCurrent(generation) || !_accountIsCurrent(accountId)) {
        return document;
      }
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
      if (!_isCurrent(generation) || !_accountIsCurrent(accountId)) {
        return document;
      }
      final remoteReference = await sync.uploadAsset(
        bucket: 'assets',
        path: path,
        bytes: bytes,
        contentType: 'image/png',
        expectedUserId: accountId,
      );
      if (!_isCurrent(generation) || !_accountIsCurrent(accountId)) {
        return document;
      }
      nodes[index] = node.copyWith(
        payload: payload.copyWith(compositePreviewRef: remoteReference),
      );
    }
    return document.copyWith(nodes: nodes);
  }

  Future<void> _syncCloud(
    CanvasDocument doc, {
    required int generation,
    required String? accountId,
  }) async {
    if (!_isCurrent(generation) || !_accountIsCurrent(accountId)) return;
    final supabaseSync = _ref.read(supabaseSyncServiceProvider);
    if (!supabaseSync.isConfigured) {
      if (_isCurrent(generation)) _setStatus(SyncStatus.localSaved);
      return;
    }
    if (!supabaseSync.isAuthenticated) {
      if (_isCurrent(generation)) _setStatus(SyncStatus.localSaved);
      return;
    }

    _setStatus(SyncStatus.syncing);
    try {
      final collaboration = _ref.read(
        collaborationSessionProvider(doc.projectId).notifier,
      );
      if (collaboration.isStarted) {
        if (!collaboration.canEditCanvas) {
          if (!_isCurrent(generation)) return;
          _pendingCloudDocument = null;
          _setStatus(SyncStatus.localSaved);
          return;
        }
        // Keep binary preview preparation on the existing asset path, but make
        // the CRDT snapshot the only document write for collaborative rooms.
        await _prepareCloudDocument(
          doc,
          supabaseSync,
          generation: generation,
          accountId: accountId,
        );
        if (!_isCurrent(generation) || !_accountIsCurrent(accountId)) return;
        final persisted = await collaboration.persistSnapshot();
        if (!_isCurrent(generation) || !_accountIsCurrent(accountId)) return;
        if (!persisted) {
          throw SyncException(
            'Collaboration room is offline; pending operations are queued.',
            collaboration.lastErrorMessage,
          );
        }
      } else {
        final cloudDocument = await _prepareCloudDocument(
          doc,
          supabaseSync,
          generation: generation,
          accountId: accountId,
        );
        if (!_isCurrent(generation) || !_accountIsCurrent(accountId)) return;
        await supabaseSync.syncDocumentSnapshot(
          cloudDocument,
          expectedUserId: accountId,
        );
        if (!_isCurrent(generation) || !_accountIsCurrent(accountId)) return;
      }
      _pendingCloudDocument = null;
      _cloudRetryTimer?.cancel();
      _cloudRetryCount = 0;
      _setStatus(SyncStatus.synced);
    } catch (error) {
      if (!_isCurrent(generation)) return;
      debugPrint('[AutosaveController] Remote sync failed: $error');
      _setStatus(
        SyncStatus.cloudPending,
        errorMessage: 'Cloud sync tertunda. Data lokal sudah tersimpan.',
      );
      if (_isRetryableCloudError(error)) {
        _scheduleCloudRetry(generation, accountId);
      }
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

  void _scheduleCloudRetry(int generation, String? accountId) {
    if (!_isCurrent(generation) ||
        !_accountIsCurrent(accountId) ||
        _cloudRetryCount >= 3 ||
        _pendingCloudDocument == null) {
      return;
    }
    _cloudRetryTimer?.cancel();
    const delays = [
      Duration(seconds: 2),
      Duration(seconds: 5),
      Duration(seconds: 15),
    ];
    final delay = delays[_cloudRetryCount++];
    _cloudRetryTimer = Timer(delay, () {
      if (!_isCurrent(generation) || !_accountIsCurrent(accountId)) return;
      final pending = _pendingCloudDocument;
      if (pending != null) {
        _syncCloud(pending, generation: generation, accountId: accountId);
      }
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
    _lifecycleGeneration++;
    _disposed = true;
    _debounceTimer?.cancel();
    _cloudRetryTimer?.cancel();
    _pendingCloudDocument = null;
  }
}
