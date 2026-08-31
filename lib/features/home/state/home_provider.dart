import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../../data/local/local_storage_service.dart';
import '../../canvas/state/autosave_controller.dart';
import '../../canvas/state/open_document_tabs_provider.dart';

final homeProjectsProvider =
    StateNotifierProvider<
      HomeProjectsNotifier,
      AsyncValue<List<LocalProjectMetadata>>
    >(
      (ref) => HomeProjectsNotifier(
        ref.read(localStorageServiceProvider),
        ref.read(openDocumentTabsProvider.notifier),
      ),
    );

final homeProjectStatusProvider = StateProvider<ProjectStatus>(
  (ref) => ProjectStatus.active,
);

class HomeProjectsNotifier
    extends StateNotifier<AsyncValue<List<LocalProjectMetadata>>> {
  final LocalStorageService _storageService;
  final OpenDocumentTabsNotifier _openDocumentTabs;

  HomeProjectsNotifier(this._storageService, this._openDocumentTabs)
    : super(const AsyncValue.loading()) {
    loadProjects();
  }

  Future<void> loadProjects() async {
    try {
      final list = await _storageService.getProjects();
      list.sort((a, b) {
        if (a.isPinned != b.isPinned) return a.isPinned ? -1 : 1;
        return b.updatedAt.compareTo(a.updatedAt);
      });
      state = AsyncValue.data(list);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<LocalProjectMetadata> createProject(String name) async {
    final meta = LocalProjectMetadata(
      id: const Uuid().v4(),
      name: name.trim().isEmpty ? 'Untitled Project' : name.trim(),
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );
    await _storageService.saveProjectMetadata(meta);
    await loadProjects();
    return meta;
  }

  Future<void> deleteProject(String id) async {
    await _storageService.deleteProject(id);
    await _openDocumentTabs.close(id);
    await loadProjects();
  }

  Future<void> togglePinned(String id) async {
    final project = await _findProject(id);
    await _storageService.setProjectPinned(id, !project.isPinned);
    await loadProjects();
  }

  Future<void> archiveProject(String id) async {
    await _storageService.archiveProject(id);
    await loadProjects();
  }

  Future<void> restoreProject(String id) async {
    await _storageService.restoreProject(id);
    await loadProjects();
  }

  Future<void> purgeProject(String id) async {
    await _storageService.purgeProject(id);
    await _openDocumentTabs.close(id);
    await loadProjects();
  }

  Future<LocalProjectMetadata> duplicateProject(String id) async {
    final duplicate = await _storageService.duplicateProject(id);
    await loadProjects();
    return duplicate;
  }

  Future<LocalProjectMetadata> _findProject(String id) async {
    final current = state.value ?? await _storageService.getProjects();
    return current.firstWhere(
      (project) => project.id == id,
      orElse: () => throw StateError('Project not found: $id'),
    );
  }

  Future<void> renameProject(String id, String newName) async {
    final normalizedName = newName.trim();
    if (normalizedName.isEmpty) {
      throw ArgumentError.value(newName, 'newName', 'Title cannot be empty.');
    }

    final current = state.value ?? await _storageService.getProjects();
    final matches = current.where((project) => project.id == id).toList();
    if (matches.isEmpty) {
      throw StateError('Project not found: $id');
    }
    final project = matches.first;
    final updated = project.copyWith(
      name: normalizedName,
      updatedAt: DateTime.now(),
    );
    await _storageService.saveProjectMetadata(updated);
    await loadProjects();
  }
}
