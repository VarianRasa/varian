import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/models/document.dart';
import '../../../features/canvas/domain/canvas_navigation.dart';
import 'durable_project_store.dart';

final durableProjectStoreProvider = Provider<DurableProjectStore>((ref) {
  final store = DurableProjectStore();
  ref.onDispose(() => unawaited(store.close()));
  return store;
});

final projectSessionProvider = Provider.autoDispose
    .family<ProjectSession, String>((ref, projectId) {
      final session = ProjectSession(
        projectId: projectId,
        store: ref.watch(durableProjectStoreProvider),
      );
      ref.onDispose(session.dispose);
      return session;
    });

final class ProjectSession {
  ProjectSession({required this.projectId, required this.store}) {
    if (projectId.trim().isEmpty || projectId != projectId.trim()) {
      throw ArgumentError.value(projectId, 'projectId');
    }
  }

  final String projectId;
  final DurableProjectStore store;
  int _generation = 0;
  bool _disposed = false;

  int get generation => _generation;
  bool get isDisposed => _disposed;

  Future<CanvasDocument?> loadDocument() async {
    _ensureActive();
    final generation = _generation;
    final document = await store.loadCanvasDocument(projectId);
    if (!_isCurrent(generation)) return null;
    return document;
  }

  Future<void> saveDocument(
    CanvasDocument document, {
    CanvasNavigationState? navigation,
  }) async {
    _ensureActive();
    if (document.projectId != projectId) {
      throw StateError(
        'Project session $projectId rejected document ${document.projectId}.',
      );
    }
    final generation = _generation;
    await store.saveCanvasDocument(document, navigation: navigation);
    if (!_isCurrent(generation)) {
      throw StateError('Project session changed while saving $projectId.');
    }
  }

  Future<String?> loadRecoveryPayload() async {
    _ensureActive();
    return store.readRecovery(projectId);
  }

  void switchGeneration() {
    _ensureActive();
    _generation++;
  }

  void dispose() {
    _generation++;
    _disposed = true;
  }

  bool _isCurrent(int generation) => !_disposed && generation == _generation;

  void _ensureActive() {
    if (_disposed) {
      throw StateError('Project session $projectId is disposed.');
    }
  }
}
