import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/app/workspace_timestamp.dart';
import 'package:go_router/go_router.dart';
import 'package:varian/data/local/local_storage_service.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_bezel_chrome.dart';
import 'package:varian/features/canvas/state/canvas_panel_preferences_provider.dart';
import 'package:varian/features/canvas/state/open_document_tabs_provider.dart';
import 'package:varian/features/home/state/home_provider.dart';
import 'package:varian/features/notes/data/workspace_note_repository.dart';
import 'package:varian/features/notes/domain/note_bookmark.dart';
import 'package:varian/features/notes/domain/notes_settings.dart';
import 'package:varian/features/notes/domain/workspace_note.dart';
import 'package:varian/features/notes/domain/workspace_note_folder.dart';
import 'package:varian/features/notes/domain/workspace_note_project_scope.dart';
import 'package:varian/features/notes/domain/workspace_note_scope_change_job.dart';
import 'package:varian/features/notes/presentation/notes_graph_screen.dart';
import 'package:varian/features/notes/presentation/notes_workspace_screen.dart';
import 'package:varian/features/notes/presentation/widgets/obsidian_left_sidebar.dart';
import 'package:varian/features/notes/presentation/widgets/obsidian_status_bar.dart';
import 'package:varian/features/auth/state/auth_provider.dart';
import 'package:varian/features/notes/state/notes_preferences_provider.dart';
import 'package:varian/features/notes/state/obsidian_workspace_state.dart';
import 'package:varian/features/notes/state/workspace_notes_provider.dart';
import 'package:varian/features/settings/domain/settings_models.dart';
import 'package:varian/features/settings/state/settings_controller.dart';

class _Notes extends WorkspaceNotesNotifier {
  _Notes(WorkspaceNotesState initial) : super(null, null) {
    state = initial;
  }

  int loadCount = 0;

  @override
  Future<void> load() async {
    loadCount++;
  }

  @override
  Future<WorkspaceNote?> openNote(String noteId) async {
    for (final note in state.notes) {
      if (note.id == noteId) return note;
    }
    return null;
  }
}

class _DailyNotes extends _Notes {
  _DailyNotes(super.initial);

  final List<(DateTime, String?)> requests = [];

  @override
  Future<WorkspaceNote?> getOrCreateDailyNote({
    required DateTime localDate,
    String? projectId,
  }) async {
    requests.add((localDate, projectId));
    final note = WorkspaceNote(
      id: 'daily-note',
      ownerUserId: state.accountId!,
      title: 'Daily note',
      markdownContent: '',
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
      projectId: projectId,
      dailyNoteDate: formatWorkspaceDateKey(localDate),
    );
    state = state.copyWith(notes: [note, ...state.notes]);
    return note;
  }
}

class _TabController extends ActiveDocumentTabController {
  _TabController(super.ref) : _ref = ref;

  @override
  Future<void> select(OpenDocumentTab tab) async {
    _ref.read(activeDocumentTabProvider.notifier).state = tab;
  }

  late final Ref _ref;
}

class _WritableNotes extends _Notes {
  _WritableNotes(super.initial);

  final List<({String title, String? projectId, String? folderId})>
  createRequests = [];
  final List<({String noteId, String title})> renameRequests = [];
  final List<String> deletedIds = [];
  int _seq = 0;

  @override
  Future<WorkspaceNote?> createNote({
    String title = 'Untitled Note',
    String? projectId,
    String? folderId,
  }) async {
    createRequests.add((
      title: title,
      projectId: projectId,
      folderId: folderId,
    ));
    final note = _note(
      id: 'created-${++_seq}',
      title: title,
      ownerId: state.accountId ?? 'owner-a',
      projectId: projectId,
      folderId: folderId,
    );
    state = state.copyWith(notes: [note, ...state.notes], clearError: true);
    return note;
  }

  @override
  Future<WorkspaceNoteSaveOutcome?> saveNote(WorkspaceNote note) async {
    final saved = note.copyWith(revision: note.revision + 1);
    state = state.copyWith(
      notes: [saved, ...state.notes.where((item) => item.id != saved.id)],
    );
    return WorkspaceNoteSaveSuccess(saved);
  }

  @override
  Future<WorkspaceNoteRenameOutcome?> renameNoteWithLinks({
    required String noteId,
    required String title,
  }) async {
    renameRequests.add((noteId: noteId, title: title));
    final updated = [
      for (final n in state.notes)
        if (n.id == noteId) n.copyWith(title: title) else n,
    ];
    state = state.copyWith(notes: updated);
    return WorkspaceNoteRenameSuccess(updated);
  }

  @override
  Future<bool> deleteNote(WorkspaceNote note) async {
    deletedIds.add(note.id);
    state = state.copyWith(
      notes: state.notes.where((item) => item.id != note.id).toList(),
    );
    return true;
  }
}

class _FakeHomeProjects extends HomeProjectsNotifier {
  _FakeHomeProjects(Ref ref, this._projects, {bool startLoading = false})
    : super(
        ref,
        LocalStorageService(),
        OpenDocumentTabsNotifier(LocalStorageService()),
      ) {
    state = startLoading ? const AsyncLoading() : AsyncData(_projects);
  }

  final List<LocalProjectMetadata> _projects;
  int loadCount = 0;

  @override
  Future<void> loadProjects() async {
    loadCount++;
    state = AsyncData(_projects);
  }
}

class _OrganizationRepository implements WorkspaceNoteRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
  final List<WorkspaceNoteFolder> folders = [];
  final List<WorkspaceNote> notes = [];
  Completer<List<WorkspaceNoteFolder>>? pendingFolders;
  Object? foldersError;
  final Set<String> pinnedIds = {};
  List<WorkspaceNoteProjectScope> editableProjectScopes = const [];
  bool canManageScope = true;
  int scopeEligibilityChecks = 0;
  final Map<String, String?> movedNotes = {};
  final Map<String, String?> movedNoteScopes = {};
  final Set<String> deletedFolders = {};
  final Map<String, String> renamedFolders = {};
  final Map<String, String?> movedFolders = {};
  WorkspaceNoteScopeChangeJob? scopeChangeStatus;
  int scopeChangeRetries = 0;
  final List<WorkspaceNoteBookmark> bookmarks = [];

  @override
  Future<List<WorkspaceNoteFolder>> listFolders({
    String? projectId,
    String? expectedAccountId,
  }) async {
    final error = foldersError;
    if (error != null) throw error;
    final pending = pendingFolders;
    if (pending != null) return pending.future;
    return folders
        .where((folder) => folder.projectId == projectId)
        .toList(growable: false);
  }

  @override
  Future<List<WorkspaceNote>> listPinnedNotes({
    String? expectedAccountId,
  }) async => notes
      .where((note) => pinnedIds.contains(note.id))
      .toList(growable: false);

  @override
  Future<WorkspaceNoteFolder> createFolder({
    required String name,
    String? projectId,
    String? parentFolderId,
    int sortOrder = 0,
    String? expectedAccountId,
  }) async {
    final now = DateTime.utc(2026);
    final folder = WorkspaceNoteFolder(
      id: 'folder-${folders.length}',
      ownerUserId: expectedAccountId ?? 'owner-a',
      projectId: projectId,
      parentFolderId: parentFolderId,
      name: name,
      sortOrder: sortOrder,
      createdAt: now,
      updatedAt: now,
    );
    folders.add(folder);
    return folder;
  }

  @override
  Future<void> renameFolder({
    required String folderId,
    required String name,
    String? expectedAccountId,
  }) async {
    renamedFolders[folderId] = name;
    final index = folders.indexWhere((folder) => folder.id == folderId);
    if (index >= 0) {
      final folder = folders[index];
      folders[index] = WorkspaceNoteFolder(
        id: folder.id,
        ownerUserId: folder.ownerUserId,
        projectId: folder.projectId,
        parentFolderId: folder.parentFolderId,
        name: name,
        sortOrder: folder.sortOrder,
        createdAt: folder.createdAt,
        updatedAt: folder.updatedAt,
      );
    }
  }

  @override
  Future<void> moveFolder({
    required String folderId,
    String? parentFolderId,
    String? expectedAccountId,
  }) async {
    movedFolders[folderId] = parentFolderId;
  }

  @override
  Future<void> deleteFolder({
    required String folderId,
    String? expectedAccountId,
  }) async {
    deletedFolders.add(folderId);
    final folder = folders.firstWhere((item) => item.id == folderId);
    for (var index = 0; index < notes.length; index++) {
      final note = notes[index];
      if (note.folderId == folderId) {
        notes[index] = _withFolder(note, folder.parentFolderId);
      }
    }
    folders.removeWhere((item) => item.id == folderId);
    for (var index = 0; index < folders.length; index++) {
      final child = folders[index];
      if (child.parentFolderId == folderId) {
        folders[index] = WorkspaceNoteFolder(
          id: child.id,
          ownerUserId: child.ownerUserId,
          projectId: child.projectId,
          parentFolderId: folder.parentFolderId,
          name: child.name,
          sortOrder: child.sortOrder,
          createdAt: child.createdAt,
          updatedAt: child.updatedAt,
        );
      }
    }
  }

  @override
  Future<void> moveNoteToFolder({
    required String noteId,
    String? folderId,
    String? expectedAccountId,
  }) async {
    movedNotes[noteId] = folderId;
    final index = notes.indexWhere((note) => note.id == noteId);
    if (index >= 0) notes[index] = _withFolder(notes[index], folderId);
  }

  @override
  Future<bool> canManageNoteScopeChange({
    required String noteId,
    String? expectedAccountId,
  }) async {
    scopeEligibilityChecks++;
    return canManageScope;
  }

  @override
  Future<List<WorkspaceNoteProjectScope>> listEditableNoteProjectScopes({
    String? expectedAccountId,
  }) async => editableProjectScopes;

  @override
  Future<String?> setNoteProject({
    required String noteId,
    required String? projectId,
    String? expectedAccountId,
  }) async {
    movedNoteScopes[noteId] = projectId;
    scopeChangeStatus = WorkspaceNoteScopeChangeJob(
      jobId: 'rehome-job-1',
      status: WorkspaceNoteScopeChangeStatus.pending,
    );
    return 'rehome-job-1';
  }

  @override
  Future<WorkspaceNoteScopeChangeJob?> getNoteScopeChangeStatus({
    required String noteId,
    String? expectedAccountId,
  }) async => scopeChangeStatus;

  @override
  Future<void> retryNoteScopeChange({
    required String jobId,
    String? expectedAccountId,
  }) async {
    scopeChangeRetries++;
    scopeChangeStatus = WorkspaceNoteScopeChangeJob(
      jobId: jobId,
      status: WorkspaceNoteScopeChangeStatus.copying,
    );
  }

  @override
  Future<List<WorkspaceNoteBookmark>> listBookmarks({
    String? expectedAccountId,
  }) async => bookmarks
      .where(
        (bookmark) =>
            bookmark.noteId == null ||
            notes.any(
              (note) => note.id == bookmark.noteId && note.deletedAt == null,
            ),
      )
      .toList(growable: false);

  @override
  Future<WorkspaceNoteBookmark> setBookmark({
    required WorkspaceNoteBookmark bookmark,
    String? expectedAccountId,
  }) async {
    if (!bookmark.isValid) {
      throw ArgumentError.value(bookmark, 'bookmark', 'Invalid bookmark.');
    }
    bookmarks.removeWhere((item) => item.identityKey == bookmark.identityKey);
    bookmarks.add(bookmark);
    return bookmark;
  }

  @override
  Future<void> removeBookmark({
    required String bookmarkId,
    String? expectedAccountId,
  }) async {
    bookmarks.removeWhere((item) => item.id == bookmarkId);
  }

  @override
  Future<void> setPinned({
    required String noteId,
    required bool pinned,
    String? expectedAccountId,
  }) async {
    if (pinned) {
      pinnedIds.add(noteId);
    } else {
      pinnedIds.remove(noteId);
    }
  }
}

WorkspaceNote _note({
  required String id,
  required String title,
  String markdown = '',
  String ownerId = 'owner-a',
  String? projectId,
  String? folderId,
}) => WorkspaceNote(
  id: id,
  ownerUserId: ownerId,
  projectId: projectId,
  folderId: folderId,
  title: title,
  markdownContent: markdown,
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
);

WorkspaceNote _withFolder(WorkspaceNote note, String? folderId) =>
    WorkspaceNote(
      id: note.id,
      ownerUserId: note.ownerUserId,
      projectId: note.projectId,
      folderId: folderId,
      createdBy: note.createdBy,
      title: note.title,
      markdownContent: note.markdownContent,
      createdAt: note.createdAt,
      updatedAt: note.updatedAt,
      revision: note.revision,
      deletedAt: note.deletedAt,
    );

GoRouter _router({String initialLocation = '/notes'}) => GoRouter(
  initialLocation: initialLocation,
  routes: [
    GoRoute(path: '/notes', builder: (_, _) => const NotesWorkspaceScreen()),
    GoRoute(path: '/notes/graph', builder: (_, _) => const NotesGraphScreen()),
    GoRoute(
      path: '/notes/canvas',
      builder: (_, state) =>
          Text('Canvas ${state.uri.queryParameters['projectId'] ?? 'private'}'),
    ),
    GoRoute(
      path: '/notes/canvas/:boardId',
      builder: (_, state) => Text('Board ${state.pathParameters['boardId']}'),
    ),
    GoRoute(
      path: '/notes/:noteId',
      builder: (_, state) =>
          NotesWorkspaceScreen(selectedNoteId: state.pathParameters['noteId']),
    ),
  ],
);

void main() {
  testWidgets(
    'hydrates stored sidebar defaults but keeps the current session unchanged',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1440, 900);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      final preferences = await SharedPreferences.getInstance();
      final repository = SettingsRepository(preferences: preferences);
      await repository.update<NotesSettings>(
        scope: SettingsScope.user,
        subjectId: 'owner-a',
        fallback: NotesSettings.defaults,
        codec: const NotesSettingsCodec(),
        change: (_) => const NotesSettings(
          startWithLeftSidebarOpen: false,
          startWithRightSidebarOpen: false,
        ),
        setting: 'notes',
      );
      final note = _note(id: 'note-a', title: 'First note');
      final router = _router(initialLocation: '/notes/note-a');
      addTearDown(router.dispose);
      final container = ProviderContainer(
        overrides: [
          settingsRepositoryProvider.overrideWithValue(repository),
          authUserProvider.overrideWith(
            (ref) => Stream.value(
              User(
                id: 'owner-a',
                appMetadata: const {},
                userMetadata: const {},
                aud: 'authenticated',
                createdAt: '2026-10-01T00:00:00Z',
                isAnonymous: false,
              ),
            ),
          ),
          workspaceNotesProvider.overrideWith(
            (ref) => _Notes(
              WorkspaceNotesState(accountId: 'owner-a', notes: [note]),
            ),
          ),
          workspaceScopedNoteFoldersProvider.overrideWith(
            (ref, scope) async => const <WorkspaceNoteFolder>[],
          ),
          workspacePinnedNotesProvider.overrideWith(
            (ref, accountId) async => const <WorkspaceNote>[],
          ),
          workspaceBookmarksProvider.overrideWith(
            (ref, accountId) async => const <WorkspaceNoteBookmark>[],
          ),
          activeDocumentTabControllerProvider.overrideWith(
            (ref) => _TabController(ref),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            theme: AppTheme.darkTheme,
            routerConfig: router,
          ),
        ),
      );
      await container.read(notesSettingsProvider.notifier).ready;
      await tester.pumpAndSettle();
      final settings = container.read(notesSettingsProvider);
      expect(settings.startWithLeftSidebarOpen, isFalse);
      expect(settings.startWithRightSidebarOpen, isFalse);

      final workspaceState = container.read(obsidianWorkspaceProvider);
      expect(workspaceState.leftSidebarOpen, isFalse);
      expect(workspaceState.rightSidebarOpen, isFalse);
      expect(find.byKey(const ValueKey('obsidian-left-sidebar')), findsNothing);
      expect(
        find.byKey(const ValueKey('obsidian-right-sidebar')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('folder panel shows loading, empty, and error states', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1200, 800);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repository = _OrganizationRepository()
      ..pendingFolders = Completer<List<WorkspaceNoteFolder>>();
    final notifier = _Notes(const WorkspaceNotesState(accountId: 'owner-a'));
    final router = _router();
    addTearDown(router.dispose);
    final container = ProviderContainer(
      overrides: [
        workspaceNotesProvider.overrideWith((ref) => notifier),
        workspaceNoteRepositoryProvider.overrideWithValue(repository),
        workspaceScopedNoteFoldersProvider.overrideWith(
          (ref, scope) => repository.listFolders(
            projectId: scope.$2,
            expectedAccountId: scope.$1,
          ),
        ),
        workspacePinnedNotesProvider.overrideWith(
          (ref, accountId) =>
              repository.listPinnedNotes(expectedAccountId: accountId),
        ),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          theme: AppTheme.darkTheme,
          routerConfig: router,
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    repository.pendingFolders!.complete(const []);
    repository.pendingFolders = null;
    await tester.pumpAndSettle();
    expect(find.text('No folders in this scope yet.'), findsOneWidget);

    repository.foldersError = StateError('simulated folder failure');
    container.invalidate(workspaceScopedNoteFoldersProvider(('owner-a', null)));
    await tester.pumpAndSettle();
    expect(find.text('Could not load folders.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Daily Notes opens in the selected project scope', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1200, 800);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repository = _OrganizationRepository();
    final projectNote = _note(
      id: 'shared-note',
      title: 'Shared research',
      ownerId: 'owner-b',
      projectId: 'project-1',
    );
    repository.notes.add(projectNote);
    final notifier = _DailyNotes(
      WorkspaceNotesState(accountId: 'owner-a', notes: [projectNote]),
    );
    final router = _router();
    addTearDown(router.dispose);
    final container = ProviderContainer(
      overrides: [
        workspaceNotesProvider.overrideWith((ref) => notifier),
        workspaceNoteRepositoryProvider.overrideWithValue(repository),
        workspaceScopedNoteFoldersProvider.overrideWith(
          (ref, scope) => repository.listFolders(
            projectId: scope.$2,
            expectedAccountId: scope.$1,
          ),
        ),
        workspacePinnedNotesProvider.overrideWith(
          (ref, accountId) =>
              repository.listPinnedNotes(expectedAccountId: accountId),
        ),
        activeDocumentTabControllerProvider.overrideWith(
          (ref) => _TabController(ref),
        ),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          theme: AppTheme.darkTheme,
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('notes-scope-selector')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Shared project · project-1').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('notes-daily-note-action')));
    await tester.pumpAndSettle();

    expect(notifier.requests, hasLength(1));
    expect(notifier.requests.single.$1.isUtc, isFalse);
    expect(notifier.requests.single.$2, 'project-1');
    expect(router.routeInformationProvider.value.uri.path, '/notes/daily-note');
    expect(
      container.read(activeDocumentTabProvider),
      OpenDocumentTab.note(notifier.state.notes.first),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('opens scoped Notes Canvas on desktop and narrow layouts', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1200, 800);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repository = _OrganizationRepository();
    final projectNote = _note(
      id: 'shared-note',
      title: 'Shared research',
      ownerId: 'owner-b',
      projectId: 'project-1',
    );
    repository.notes.add(projectNote);
    final notifier = _Notes(
      WorkspaceNotesState(
        accountId: 'owner-a',
        notes: [
          _note(id: 'private-note', title: 'Private'),
          projectNote,
        ],
      ),
    );
    final router = _router();
    addTearDown(router.dispose);
    final container = ProviderContainer(
      overrides: [
        workspaceNotesProvider.overrideWith((ref) => notifier),
        workspaceNoteRepositoryProvider.overrideWithValue(repository),
        workspaceScopedNoteFoldersProvider.overrideWith(
          (ref, scope) => repository.listFolders(
            projectId: scope.$2,
            expectedAccountId: scope.$1,
          ),
        ),
        workspacePinnedNotesProvider.overrideWith(
          (ref, accountId) =>
              repository.listPinnedNotes(expectedAccountId: accountId),
        ),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          theme: AppTheme.darkTheme,
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('notes-canvas-action')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('notes-canvas-action')));
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/notes/canvas');
    expect(find.text('Canvas private'), findsOneWidget);

    Future<void> selectProjectScope() async {
      await tester.tap(find.byKey(const ValueKey('notes-scope-selector')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Shared project · project-1').last);
      await tester.pumpAndSettle();
    }

    router.go('/notes');
    await tester.pumpAndSettle();
    await selectProjectScope();
    await tester.tap(find.byKey(const ValueKey('notes-canvas-action')));
    await tester.pumpAndSettle();
    expect(
      router.routeInformationProvider.value.uri.queryParameters['projectId'],
      'project-1',
    );

    tester.view.physicalSize = const Size(390, 844);
    router.go('/notes');
    await tester.pumpAndSettle();
    await selectProjectScope();
    await tester.tap(find.byTooltip('More Notes actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Notes Canvas').last);
    await tester.pumpAndSettle();
    expect(
      router.routeInformationProvider.value.uri.queryParameters['projectId'],
      'project-1',
    );
    expect(find.text('Canvas project-1'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('project member can browse and open another member note', (
    tester,
  ) async {
    final repository = _OrganizationRepository();
    final projectNote = _note(
      id: 'shared-note',
      title: 'Shared research',
      ownerId: 'owner-b',
      projectId: 'project-1',
    );
    repository.notes.add(projectNote);
    final notifier = _Notes(
      WorkspaceNotesState(accountId: 'owner-a', notes: [projectNote]),
    );
    final router = _router();
    addTearDown(router.dispose);
    final container = ProviderContainer(
      overrides: [
        workspaceNotesProvider.overrideWith((ref) => notifier),
        workspaceNoteRepositoryProvider.overrideWithValue(repository),
        workspaceScopedNoteFoldersProvider.overrideWith(
          (ref, scope) => repository.listFolders(
            projectId: scope.$2,
            expectedAccountId: scope.$1,
          ),
        ),
        workspacePinnedNotesProvider.overrideWith(
          (ref, accountId) =>
              repository.listPinnedNotes(expectedAccountId: accountId),
        ),
        activeDocumentTabControllerProvider.overrideWith(
          (ref) => _TabController(ref),
        ),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          theme: AppTheme.darkTheme,
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Shared research'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('notes-scope-selector')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Shared project · project-1').last);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('workspace-note-shared-note')),
      findsOneWidget,
    );
    expect(find.text('Shared project'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('workspace-note-shared-note')));
    await tester.pumpAndSettle();
    expect(
      router.routeInformationProvider.value.uri.path,
      '/notes/shared-note',
    );
    expect(find.text('Shared project note'), findsOneWidget);
  });

  testWidgets('organizes folders, moves notes, and keeps bookmarks personal', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repository = _OrganizationRepository();
    final now = DateTime.utc(2026);
    repository.folders.addAll([
      WorkspaceNoteFolder(
        id: 'research',
        ownerUserId: 'owner-a',
        name: 'Research',
        sortOrder: 0,
        createdAt: now,
        updatedAt: now,
      ),
      WorkspaceNoteFolder(
        id: 'literature',
        ownerUserId: 'owner-a',
        parentFolderId: 'research',
        name: 'Literature',
        sortOrder: 0,
        createdAt: now,
        updatedAt: now,
      ),
    ]);
    final note = _note(
      id: 'note-1',
      title: 'Project notes',
      markdown: '# Keep this content',
      folderId: 'literature',
    );
    repository.notes.add(note);
    final router = _router();
    addTearDown(router.dispose);
    final container = ProviderContainer(
      overrides: [
        workspaceNotesProvider.overrideWith(
          (ref) =>
              _Notes(WorkspaceNotesState(accountId: 'owner-a', notes: [note])),
        ),
        workspaceNoteRepositoryProvider.overrideWithValue(repository),
        workspaceScopedNoteFoldersProvider.overrideWith(
          (ref, scope) => repository.listFolders(
            projectId: scope.$2,
            expectedAccountId: scope.$1,
          ),
        ),
        workspacePinnedNotesProvider.overrideWith(
          (ref, accountId) =>
              repository.listPinnedNotes(expectedAccountId: accountId),
        ),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          theme: AppTheme.darkTheme,
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('notes-folder-literature')),
      findsOneWidget,
    );
    expect(find.byTooltip('Research'), findsOneWidget);
    expect(find.byTooltip('Literature'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('notes-folder-literature')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('workspace-note-note-1')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('notes-actions-note-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Move to Research'));
    await tester.pumpAndSettle();
    expect(repository.movedNotes['note-1'], 'research');

    await tester.tap(find.byKey(const ValueKey('notes-actions-note-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add to Bookmarks'));
    await tester.pumpAndSettle();
    expect(repository.pinnedIds, {'note-1'});
    await tester.tap(find.byKey(const ValueKey('notes-bookmarks')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('workspace-note-note-1')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('notes-all-notes')));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Folder actions: Research'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rename'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(UiTextField).last, 'Studies');
    await tester.tap(find.text('Save').last);
    await tester.pumpAndSettle();
    expect(repository.renamedFolders['research'], 'Studies');

    await tester.tap(find.byTooltip('Folder actions: Literature'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Move folder'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Move to root'));
    await tester.pumpAndSettle();
    expect(repository.movedFolders['literature'], isNull);

    await tester.drag(
      find.byKey(const ValueKey('notes-folder-tree')),
      const Offset(0, -320),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('notes-new-folder')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(UiTextField).last, 'Field notes');
    await tester.tap(find.text('Save').last);
    await tester.pumpAndSettle();
    expect(
      repository.folders.any((folder) => folder.name == 'Field notes'),
      isTrue,
    );
    await tester.drag(
      find.byKey(const ValueKey('notes-folder-tree')),
      const Offset(0, 320),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Folder actions: Studies'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete folder'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Note content will be kept'), findsOneWidget);
    await tester.tap(find.text('Delete').last);
    await tester.pumpAndSettle();
    expect(repository.deletedFolders, {'research'});
    expect(repository.notes.single.markdownContent, '# Keep this content');
    expect(repository.notes.single.folderId, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('workspace search includes YAML and tags responsively', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1440, 900);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final note = _note(
      id: 'note-a',
      title: 'Planning note',
      markdown: '---\nproject: atlas-roadmap\ntags: [Research]\n---\n# Ideas',
    );
    final otherNote = _note(
      id: 'note-b',
      title: 'Other note',
      markdown: '---\ntags: [personal]\n---',
    );
    final router = _router();
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          workspaceNotesProvider.overrideWith(
            (ref) => _Notes(
              WorkspaceNotesState(
                accountId: 'owner-a',
                notes: [note, otherNote],
              ),
            ),
          ),
        ],
        child: MaterialApp.router(
          theme: AppTheme.darkTheme,
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Planning note'), findsOneWidget);
    expect(find.text('#Research'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('notes-bookmark-search-action')),
      findsNothing,
    );
    await tester.enterText(
      find.byKey(const ValueKey('notes-workspace-search')),
      'atlas-roadmap',
    );
    await tester.pump();
    expect(find.text('Planning note'), findsOneWidget);
    expect(find.text('Other note'), findsNothing);
    expect(
      find.byKey(const ValueKey('notes-bookmark-search-action')),
      findsOneWidget,
    );

    await tester.enterText(
      find.byKey(const ValueKey('notes-workspace-search')),
      '',
    );
    await tester.pump();
    await tester.tap(find.text('#Research'));
    await tester.pump();
    expect(find.text('Planning note'), findsOneWidget);
    expect(find.text('Other note'), findsNothing);

    final bookmark = WorkspaceNoteBookmark(
      id: 'saved-search-id',
      type: WorkspaceNoteBookmarkType.search,
      label: 'atlas-roadmap',
      searchQuery: 'file:planning tag:Research [project:atlas-roadmap]',
    );
    final sidebar = tester.widget<ObsidianLeftSidebar>(
      find.byType(ObsidianLeftSidebar),
    );
    sidebar.onRestoreSearchBookmark(bookmark);
    await tester.pump();
    expect(find.text('Search… (path: file: tag: [property])'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('notes-workspace-search')),
      'file:planning tag:Research [project:atlas-roadmap]',
    );
    await tester.pump();
    expect(find.text('Planning note'), findsOneWidget);
    expect(find.text('Other note'), findsNothing);

    tester.view.physicalSize = const Size(320, 844);
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('library separates recent notes from the full list', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1440, 900);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final notes = [
      for (var index = 0; index < 7; index++)
        _note(
          id: 'note-$index',
          title: 'Note $index',
        ).copyWith(updatedAt: DateTime.utc(2026, 10, 16, index)),
    ];
    final router = _router();
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          workspaceNotesProvider.overrideWith(
            (ref) =>
                _Notes(WorkspaceNotesState(accountId: 'owner-a', notes: notes)),
          ),
        ],
        child: MaterialApp.router(
          theme: AppTheme.darkTheme,
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Recent'), findsOneWidget);
    expect(find.byTooltip('Import Markdown notes'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('notes-templates-action')),
      findsOneWidget,
    );
    expect(find.byTooltip('Export notes'), findsOneWidget);
    expect(find.text('All notes'), findsWidgets);
    expect(find.byKey(const ValueKey('workspace-note-note-6')), findsOneWidget);
    expect(find.byKey(const ValueKey('workspace-note-note-2')), findsOneWidget);
    expect(find.byKey(const ValueKey('workspace-note-note-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('workspace-note-note-0')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('selected workspace shows backlinks, properties, and outline', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1440, 900);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const targetId = '123e4567-e89b-12d3-a456-426614174000';
    const sourceId = '123e4567-e89b-12d3-a456-426614174001';
    final target = _note(
      id: targetId,
      title: 'Target note',
      markdown:
          '---\nstatus: active\ntags: [research]\n---\n# Main idea\n## Detail\n'
          '[[Source note]]<!--varian-note-id:$sourceId-->',
    );
    final source = _note(
      id: sourceId,
      title: 'Source note',
      markdown: '[[Target note]]<!--varian-note-id:$targetId-->',
    );
    final router = _router(initialLocation: '/notes/$targetId');
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          workspaceNotesProvider.overrideWith(
            (ref) => _Notes(
              WorkspaceNotesState(
                accountId: 'owner-a',
                notes: [target, source],
              ),
            ),
          ),
          activeDocumentTabControllerProvider.overrideWith(
            (ref) => _TabController(ref),
          ),
        ],
        child: MaterialApp.router(
          theme: AppTheme.darkTheme,
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Linked mentions (1)'), findsOneWidget);
    expect(find.text('Unlinked mentions (0)'), findsOneWidget);
    expect(find.text('Source note'), findsWidgets);
    expect(find.text('Outgoing links (0)'), findsNothing);
    final outgoingTab = find.byKey(
      const ValueKey('obsidian-right-tab-outgoing'),
    );
    await tester.tap(outgoingTab);
    await tester.pumpAndSettle();
    expect(find.text('Outgoing links (1)'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('obsidian-outgoing-$sourceId')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('obsidian-right-tab-tags')));
    await tester.pumpAndSettle();
    expect(find.text('Properties'), findsWidgets);
    await tester.tap(outgoingTab);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('obsidian-outgoing-$sourceId')));
    await tester.pumpAndSettle();
    expect(find.text('Target note'), findsWidgets);
    expect(find.text('Source note'), findsWidgets);
    expect(find.text('Outgoing links (1)'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('obsidian-outgoing-$targetId')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('obsidian-tab-$targetId')));
    await tester.pumpAndSettle();
    expect(find.text('Target note'), findsWidgets);
    await tester.tap(find.byKey(const ValueKey('obsidian-right-tab-tags')));
    await tester.pumpAndSettle();
    expect(find.text('Properties'), findsWidgets);
    expect(find.text('status'), findsWidgets);
    expect(find.text('active'), findsWidgets);
    expect(find.text('research'), findsWidgets);
    await tester.tap(find.byKey(const ValueKey('obsidian-right-tab-outline')));
    await tester.pumpAndSettle();
    expect(find.text('Main idea'), findsWidgets);
    expect(find.text('Detail'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  Future<GoRouter> pumpObsidian(
    WidgetTester tester, {
    required String initialLocation,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1440, 900);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final noteA = _note(id: 'note-a', title: 'Alpha note');
    final noteB = _note(id: 'note-b', title: 'Beta note');
    final router = _router(initialLocation: initialLocation);
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          workspaceNotesProvider.overrideWith(
            (ref) => _Notes(
              WorkspaceNotesState(accountId: 'owner-a', notes: [noteA, noteB]),
            ),
          ),
          activeDocumentTabControllerProvider.overrideWith(
            (ref) => _TabController(ref),
          ),
        ],
        child: MaterialApp.router(
          theme: AppTheme.darkTheme,
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
    return router;
  }

  testWidgets('Obsidian tabs, history, and close work', (tester) async {
    final router = await pumpObsidian(tester, initialLocation: '/notes/note-a');
    expect(find.byKey(const ValueKey('obsidian-tab-note-a')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('obsidian-quick-switcher-btn')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('obsidian-quick-switcher-input')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('quick-switcher-note-note-b')));
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/notes/note-b');
    expect(find.byKey(const ValueKey('obsidian-tab-note-b')), findsOneWidget);
    expect(find.byKey(const ValueKey('obsidian-tab-note-a')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('obsidian-history-back')));
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/notes/note-a');

    await tester.tap(find.byKey(const ValueKey('obsidian-history-forward')));
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/notes/note-b');

    await tester.tap(find.byKey(const ValueKey('obsidian-close-tab-note-b')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('obsidian-tab-note-b')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Obsidian keyboard shortcuts open switcher and palette', (
    tester,
  ) async {
    await pumpObsidian(tester, initialLocation: '/notes/note-a');

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyO);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('obsidian-quick-switcher-input')),
      findsOneWidget,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyP);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('obsidian-command-palette-input')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('command palette lists pane, tab, and settings commands', (
    tester,
  ) async {
    await pumpObsidian(tester, initialLocation: '/notes/note-a');

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyP);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();

    // Palette rows build lazily in a ListView; filter by a word from each
    // label so the expected row is built.
    const queriesById = {
      'close-tab': 'Close current tab',
      'view-docs': 'Docs view',
      'view-editing': 'Source Markdown',
      'go-back': 'Go back in tab history',
      'go-forward': 'Go forward in tab history',
      'open-files': 'File Explorer pane',
      'open-search': 'Search pane',
      'open-bookmarks': 'Bookmarks pane',
      'open-outgoing': 'Outgoing links pane',
      'bookmark-heading': 'Bookmark heading under cursor',
      'open-backlinks': 'Backlinks pane',
      'open-outline': 'Outline pane',
      'open-tags': 'Tags & Properties pane',
      'new-folder': 'Create new folder',
      'toggle-sort': 'Toggle note sort order',
      'collapse-all-folders': 'Collapse all folders',
      'open-settings': 'Open Settings',
    };
    for (final entry in queriesById.entries) {
      await tester.enterText(
        find.byKey(const ValueKey('obsidian-command-palette-input')),
        entry.value,
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(ValueKey('command-palette-${entry.key}')),
        findsOneWidget,
        reason: entry.key,
      );
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('Ctrl+Tab cycles tabs and Ctrl+W closes the active tab', (
    tester,
  ) async {
    final router = await pumpObsidian(tester, initialLocation: '/notes/note-a');

    // Open note-b in a second tab via the quick switcher.
    await tester.tap(find.byKey(const ValueKey('obsidian-quick-switcher-btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('quick-switcher-note-note-b')));
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/notes/note-b');

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/notes/note-a');

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyW);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('obsidian-tab-note-a')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('command palette fuzzy-matches subsequence queries', (
    tester,
  ) async {
    await pumpObsidian(tester, initialLocation: '/notes/note-a');

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyP);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('obsidian-command-palette-input')),
      'hdleft',
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('command-palette-toggle-left')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Obsidian toggles between editing and reading', (tester) async {
    await pumpObsidian(tester, initialLocation: '/notes/note-a');
    expect(
      find.byKey(const ValueKey('note-docs-quill-editor')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('note-markdown-preview')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('note-source-preview-toggle')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('note-markdown-preview')), findsOneWidget);
    expect(find.byKey(const ValueKey('note-docs-quill-editor')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('note-source-preview-toggle')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('note-docs-quill-editor')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('narrow selected note exposes an explicit library action', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 844);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final note = _note(id: 'note-a', title: 'Planning note');
    final router = _router(initialLocation: '/notes/note-a');
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          workspaceNotesProvider.overrideWith(
            (ref) => _Notes(
              WorkspaceNotesState(accountId: 'owner-a', notes: [note]),
            ),
          ),
        ],
        child: MaterialApp.router(
          theme: AppTheme.darkTheme,
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byTooltip('All notes'), findsOneWidget);
    expect(tester.takeException(), isNull);
    for (final width in [390.0, 768.0, 1024.0, 1440.0]) {
      tester.view.physicalSize = Size(width, 844);
      await tester.pump();
      expect(tester.takeException(), isNull, reason: 'width $width');
    }
    tester.view.physicalSize = const Size(320, 844);
    await tester.pump();
    await tester.tap(find.byTooltip('All notes'));
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/notes');
    expect(find.text('Planning note'), findsOneWidget);
    await tester.tap(find.byTooltip('More Notes actions'));
    await tester.pumpAndSettle();
    expect(find.text('Manage templates'), findsOneWidget);
    expect(find.text('Notes Canvas'), findsOneWidget);
    expect(find.text('Offline recovery'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('moves a selected note and displays pending rehome status', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1200, 800);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repository = _OrganizationRepository()
      ..editableProjectScopes = const [
        WorkspaceNoteProjectScope(id: 'project-1', name: 'Project One'),
      ];
    final privateNote = _note(
      id: 'private-note',
      title: 'Private note',
      ownerId: 'owner-a',
    );
    final projectNote = _note(
      id: 'project-note',
      title: 'Project note',
      ownerId: 'owner-b',
      projectId: 'project-1',
    );
    repository.notes.addAll([privateNote, projectNote]);
    final notifier = _Notes(
      WorkspaceNotesState(
        accountId: 'owner-a',
        notes: [privateNote, projectNote],
      ),
    );
    final router = _router();
    addTearDown(router.dispose);
    final container = ProviderContainer(
      overrides: [
        workspaceNotesProvider.overrideWith((ref) => notifier),
        workspaceNoteRepositoryProvider.overrideWithValue(repository),
        workspaceScopedNoteFoldersProvider.overrideWith(
          (ref, scope) => repository.listFolders(
            projectId: scope.$2,
            expectedAccountId: scope.$1,
          ),
        ),
        workspacePinnedNotesProvider.overrideWith(
          (ref, accountId) =>
              repository.listPinnedNotes(expectedAccountId: accountId),
        ),
        activeDocumentTabControllerProvider.overrideWith(
          (ref) => _TabController(ref),
        ),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          theme: AppTheme.darkTheme,
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('workspace-note-private-note')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('notes-move-scope-action')));
    await tester.pumpAndSettle();
    expect(find.text('Move note to another scope'), findsOneWidget);
    await tester.tap(
      find.byKey(const ValueKey('notes-scope-target-project-1')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('MOVE NOTE'));
    await tester.pumpAndSettle();

    expect(repository.movedNoteScopes['private-note'], 'project-1');
    expect(find.text('Move pending'), findsOneWidget);

    repository.scopeChangeStatus = const WorkspaceNoteScopeChangeJob(
      jobId: 'rehome-job-1',
      status: WorkspaceNoteScopeChangeStatus.complete,
    );
    await tester.tap(find.text('CHECK STATUS'));
    await tester.pumpAndSettle();

    expect(find.text('Move complete'), findsOneWidget);
    expect(notifier.loadCount, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('hides Note scope changes from project members', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1200, 800);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repository = _OrganizationRepository()..canManageScope = false;
    final note = _note(
      id: 'project-note',
      title: 'Project note',
      ownerId: 'owner-b',
      projectId: 'project-1',
    );
    final notifier = _Notes(
      WorkspaceNotesState(accountId: 'owner-a', notes: [note]),
    );
    final router = _router();
    addTearDown(router.dispose);
    final container = ProviderContainer(
      overrides: [
        workspaceNotesProvider.overrideWith((ref) => notifier),
        workspaceNoteRepositoryProvider.overrideWithValue(repository),
        workspaceScopedNoteFoldersProvider.overrideWith(
          (ref, scope) => repository.listFolders(
            projectId: scope.$2,
            expectedAccountId: scope.$1,
          ),
        ),
        workspacePinnedNotesProvider.overrideWith(
          (ref, accountId) =>
              repository.listPinnedNotes(expectedAccountId: accountId),
        ),
        activeDocumentTabControllerProvider.overrideWith(
          (ref) => _TabController(ref),
        ),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          theme: AppTheme.darkTheme,
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('notes-scope-selector')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Shared project · project-1').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('workspace-note-project-note')));
    await tester.pumpAndSettle();

    expect(repository.scopeEligibilityChecks, greaterThan(0));
    expect(find.byKey(const ValueKey('notes-move-scope-action')), findsNothing);
    expect(find.byTooltip('More Notes actions'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('retries a failed Note scope rehome job', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1200, 800);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repository = _OrganizationRepository()
      ..scopeChangeStatus = const WorkspaceNoteScopeChangeJob(
        jobId: 'rehome-job-2',
        status: WorkspaceNoteScopeChangeStatus.failed,
        attemptCount: 8,
      );
    final note = _note(id: 'private-note', title: 'Private note');
    final notifier = _Notes(
      WorkspaceNotesState(accountId: 'owner-a', notes: [note]),
    );
    final router = _router();
    addTearDown(router.dispose);
    final container = ProviderContainer(
      overrides: [
        workspaceNotesProvider.overrideWith((ref) => notifier),
        workspaceNoteRepositoryProvider.overrideWithValue(repository),
        workspaceScopedNoteFoldersProvider.overrideWith(
          (ref, scope) => repository.listFolders(
            projectId: scope.$2,
            expectedAccountId: scope.$1,
          ),
        ),
        workspacePinnedNotesProvider.overrideWith(
          (ref, accountId) =>
              repository.listPinnedNotes(expectedAccountId: accountId),
        ),
        activeDocumentTabControllerProvider.overrideWith(
          (ref) => _TabController(ref),
        ),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          theme: AppTheme.darkTheme,
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('workspace-note-private-note')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('notes-move-scope-action')));
    await tester.pumpAndSettle();
    expect(find.text('Move failed'), findsOneWidget);
    await tester.tap(find.text('RETRY MOVE'));
    await tester.pumpAndSettle();

    expect(repository.scopeChangeRetries, 1);
    expect(find.text('Copying attachments'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('graph discloses its 500 rendered-node cap', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1024, 768);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final notes = [
      for (var index = 0; index < 501; index++)
        _note(id: 'note-$index', title: 'Note $index'),
    ];
    final router = _router();
    router.go('/notes/graph');
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          workspaceNotesProvider.overrideWith(
            (ref) =>
                _Notes(WorkspaceNotesState(accountId: 'owner-a', notes: notes)),
          ),
        ],
        child: MaterialApp.router(
          theme: AppTheme.darkTheme,
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('Showing 500 of 501 notes (500 node limit)'),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('graph-node-note-99')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('graph count and include-unlinked filter reflect the active set', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1024, 768);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const linkedId = '123e4567-e89b-12d3-a456-426614174000';
    const sourceId = '123e4567-e89b-12d3-a456-426614174001';
    final notes = [
      _note(
        id: sourceId,
        title: 'Source',
        markdown:
            '---\ntags: [shared]\n---\n[[Target]]<!--varian-note-id:$linkedId-->',
      ),
      _note(
        id: linkedId,
        title: 'Target',
        markdown: '---\ntags: [shared]\n---',
      ),
      _note(
        id: '123e4567-e89b-12d3-a456-426614174002',
        title: 'Isolated',
        markdown: '---\ntags: [other]\n---',
      ),
      _note(
        id: '123e4567-e89b-12d3-a456-426614174003',
        title: 'In Trash',
      ).copyWith(deletedAt: DateTime.utc(2026, 10, 16)),
    ];
    final router = _router();
    router.go('/notes/graph');
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          workspaceNotesProvider.overrideWith(
            (ref) =>
                _Notes(WorkspaceNotesState(accountId: 'owner-a', notes: notes)),
          ),
        ],
        child: MaterialApp.router(
          theme: AppTheme.darkTheme,
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Showing 3 of 3 notes'), findsOneWidget);
    await tester.tap(find.text('All notes').first);
    await tester.pumpAndSettle();
    expect(find.text('In Trash'), findsNothing);
    await tester.tap(find.text('All notes').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Include unlinked'));
    await tester.pump();
    expect(find.text('Showing 2 of 2 notes'), findsOneWidget);
    expect(find.byKey(ValueKey('graph-node-$sourceId')), findsOneWidget);
    expect(find.byKey(ValueKey('graph-node-$linkedId')), findsOneWidget);
    expect(
      find.byKey(
        const ValueKey('graph-node-123e4567-e89b-12d3-a456-426614174002'),
      ),
      findsNothing,
    );
    await tester.tap(find.text('Include unlinked'));
    await tester.pump();
    expect(find.text('Showing 3 of 3 notes'), findsOneWidget);

    await tester.tap(find.text('All tags').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('shared').last);
    await tester.pumpAndSettle();
    expect(find.text('Showing 2 of 2 notes'), findsOneWidget);
    expect(find.byKey(ValueKey('graph-node-$sourceId')), findsOneWidget);
    expect(find.byKey(ValueKey('graph-node-$linkedId')), findsOneWidget);

    await tester.tap(find.text('shared').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('other').last);
    await tester.pumpAndSettle();
    expect(find.text('Showing 1 of 1 notes'), findsOneWidget);
    expect(
      find.byKey(
        const ValueKey('graph-node-123e4567-e89b-12d3-a456-426614174002'),
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('other').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('All tags').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('All notes').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Target').last);
    await tester.pumpAndSettle();
    expect(find.text('Showing 2 of 2 notes'), findsOneWidget);
    expect(find.byKey(ValueKey('graph-node-$linkedId')), findsOneWidget);
    expect(
      find.byKey(
        const ValueKey('graph-node-123e4567-e89b-12d3-a456-426614174002'),
      ),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'ribbon icons are distinct, files clears folder scope, and search focuses input',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1440, 900);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repository = _OrganizationRepository();
      final now = DateTime.utc(2026);
      repository.folders.add(
        WorkspaceNoteFolder(
          id: 'folder-1',
          ownerUserId: 'owner-a',
          name: 'Work',
          sortOrder: 0,
          createdAt: now,
          updatedAt: now,
        ),
      );
      final noteInFolder = _note(
        id: 'note-in',
        title: 'In Folder',
        folderId: 'folder-1',
      );
      final rootNote = _note(id: 'note-root', title: 'Root Note');
      final router = _router();
      addTearDown(router.dispose);
      final container = ProviderContainer(
        overrides: [
          workspaceNotesProvider.overrideWith(
            (ref) => _Notes(
              WorkspaceNotesState(
                accountId: 'owner-a',
                notes: [noteInFolder, rootNote],
              ),
            ),
          ),
          workspaceNoteRepositoryProvider.overrideWithValue(repository),
          workspaceScopedNoteFoldersProvider.overrideWith(
            (ref, scope) => repository.listFolders(
              projectId: scope.$2,
              expectedAccountId: scope.$1,
            ),
          ),
          workspacePinnedNotesProvider.overrideWith(
            (ref, accountId) async => const <WorkspaceNote>[],
          ),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            theme: AppTheme.darkTheme,
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('obsidian-ribbon-search')),
        findsNothing,
      );
      expect(find.byKey(const ValueKey('obsidian-ribbon-files')), findsNothing);
      expect(
        find.byKey(const ValueKey('obsidian-ribbon-new-note')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('notes-sidebar-new-note')),
        findsOneWidget,
      );
      final quickSwitcherIcon = tester
          .widget<UiIconButton>(
            find.byKey(const ValueKey('obsidian-quick-switcher-btn')),
          )
          .icon;

      await tester.tap(find.byKey(const ValueKey('notes-folder-folder-1')));
      await tester.pumpAndSettle();
      expect(
        container.read(obsidianWorkspaceProvider).selectedFolderId,
        'folder-1',
      );

      // Collapse left sidebar -> ribbon search reveals; clicking it opens & focuses search.
      container
          .read(obsidianWorkspaceProvider.notifier)
          .setLeftSidebarOpen(false);
      await tester.pumpAndSettle();
      final ribbonSearchIcon = tester
          .widget<UiIconButton>(
            find.byKey(const ValueKey('obsidian-ribbon-search')),
          )
          .icon;
      expect(ribbonSearchIcon, shadcn.LucideIcons.search);
      expect(quickSwitcherIcon, isNot(ribbonSearchIcon));
      await tester.tap(find.byKey(const ValueKey('obsidian-ribbon-search')));
      await tester.pumpAndSettle();
      expect(
        container.read(obsidianWorkspaceProvider).leftTab,
        ObsidianLeftTab.search,
      );
      expect(container.read(obsidianWorkspaceProvider).leftSidebarOpen, isTrue);
      final searchField = tester.widget<UiTextField>(
        find.byKey(const ValueKey('notes-workspace-search')),
      );
      expect(searchField.focusNode?.hasFocus, isTrue);

      // Collapse left sidebar and click ribbon files -> clears selectedFolderId and reveals all notes.
      container
          .read(obsidianWorkspaceProvider.notifier)
          .setLeftSidebarOpen(false);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('obsidian-ribbon-files')));
      await tester.pumpAndSettle();
      expect(
        container.read(obsidianWorkspaceProvider).leftTab,
        ObsidianLeftTab.files,
      );
      expect(
        container.read(obsidianWorkspaceProvider).selectedFolderId,
        isNull,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'folder-scoped note creation, human project names, and A-Z sort label',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1440, 900);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repository = _OrganizationRepository();
      final now = DateTime.utc(2026);
      repository.folders.add(
        WorkspaceNoteFolder(
          id: 'folder-work',
          ownerUserId: 'owner-a',
          name: 'Work',
          sortOrder: 0,
          createdAt: now,
          updatedAt: now,
        ),
      );
      final notes = [
        for (var i = 0; i < 6; i++)
          _note(
            id: 'n-$i',
            title: 'Note ${String.fromCharCode(90 - i)}',
          ).copyWith(updatedAt: DateTime.utc(2026, 10, 1, i)),
        _note(
          id: 'proj-note',
          title: 'Project Doc',
          ownerId: 'owner-b',
          projectId: 'proj-uuid-1234',
        ),
      ];
      final writable = _WritableNotes(
        WorkspaceNotesState(accountId: 'owner-a', notes: notes),
      );
      final router = _router();
      addTearDown(router.dispose);
      final container = ProviderContainer(
        overrides: [
          workspaceNotesProvider.overrideWith((ref) => writable),
          workspaceNoteRepositoryProvider.overrideWithValue(repository),
          workspaceScopedNoteFoldersProvider.overrideWith(
            (ref, scope) => repository.listFolders(
              projectId: scope.$2,
              expectedAccountId: scope.$1,
            ),
          ),
          workspacePinnedNotesProvider.overrideWith(
            (ref, accountId) async => const <WorkspaceNote>[],
          ),
          activeDocumentTabControllerProvider.overrideWith(
            (ref) => _TabController(ref),
          ),
          homeProjectsProvider.overrideWith(
            (ref) => _FakeHomeProjects(ref, [
              LocalProjectMetadata(
                id: 'proj-uuid-1234',
                name: 'Apollo Design',
                createdAt: now,
                updatedAt: now,
              ),
            ]),
          ),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            theme: AppTheme.darkTheme,
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Project selector uses human-readable project name instead of raw UUID.
      expect(
        find.byKey(const ValueKey('notes-scope-selector')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('notes-scope-selector')));
      await tester.pumpAndSettle();
      expect(find.text('Shared project · Apollo Design'), findsOneWidget);
      expect(find.text('Shared project · proj-uuid-1234'), findsNothing);
      await tester.tap(find.text('Private notes').last);
      await tester.pumpAndSettle();

      // Toggling alphabetical sort removes "Recent" and labels "All Notes (A–Z)".
      expect(find.text('Recent'), findsOneWidget);
      await tester.tap(find.byTooltip('Sort alphabetically (A-Z)'));
      await tester.pumpAndSettle();
      expect(find.text('Recent'), findsNothing);
      expect(find.text('All Notes (A–Z)'), findsOneWidget);

      // Selecting a folder then tapping "New note here" creates note in that folder.
      await tester.tap(find.byKey(const ValueKey('notes-folder-folder-work')));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('New note here'));
      await tester.pumpAndSettle();
      expect(writable.createRequests, hasLength(1));
      expect(writable.createRequests.single.folderId, 'folder-work');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'bookmarks tab is full-height and filters rich bookmarks by active scope',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1440, 900);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repository = _OrganizationRepository();
      final privateNote = _note(id: 'priv-1', title: 'Private Note');
      final sharedNote = _note(
        id: 'shared-1',
        title: 'Shared Note',
        ownerId: 'owner-b',
        projectId: 'project-1',
      );
      repository.notes.addAll([privateNote, sharedNote]);
      repository.bookmarks.addAll([
        const WorkspaceNoteBookmark(
          id: 'bm-priv',
          type: WorkspaceNoteBookmarkType.file,
          label: 'Private Bookmark',
          noteId: 'priv-1',
        ),
        const WorkspaceNoteBookmark(
          id: 'bm-shared',
          type: WorkspaceNoteBookmarkType.file,
          label: 'Shared Bookmark',
          noteId: 'shared-1',
        ),
      ]);
      final router = _router();
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            workspaceNotesProvider.overrideWith(
              (ref) => _Notes(
                WorkspaceNotesState(
                  accountId: 'owner-a',
                  notes: [privateNote, sharedNote],
                ),
              ),
            ),
            workspaceNoteRepositoryProvider.overrideWithValue(repository),
            workspaceScopedNoteFoldersProvider.overrideWith(
              (ref, scope) async => const <WorkspaceNoteFolder>[],
            ),
            workspacePinnedNotesProvider.overrideWith(
              (ref, accountId) async => const <WorkspaceNote>[],
            ),
            workspaceBookmarksProvider.overrideWith(
              (ref, accountId) =>
                  repository.listBookmarks(expectedAccountId: accountId),
            ),
          ],
          child: MaterialApp.router(
            theme: AppTheme.darkTheme,
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('notes-bookmarks')));
      await tester.pumpAndSettle();
      // Full-height bookmarks view does not render the folder tree alongside it.
      expect(find.byKey(const ValueKey('notes-folder-tree')), findsNothing);
      expect(
        find.byKey(const ValueKey('rich-bookmark-bm-priv')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('rich-bookmark-bm-shared')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'new tab (+) opens empty tab without creating notes and Ctrl+Enter opens distinct tab',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1440, 900);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final noteA = _note(id: 'note-a', title: 'Alpha note');
      final noteB = _note(id: 'note-b', title: 'Beta note');
      final writable = _WritableNotes(
        WorkspaceNotesState(accountId: 'owner-a', notes: [noteA, noteB]),
      );
      final router = _router(initialLocation: '/notes/note-a');
      addTearDown(router.dispose);
      final container = ProviderContainer(
        overrides: [
          workspaceNotesProvider.overrideWith((ref) => writable),
          activeDocumentTabControllerProvider.overrideWith(
            (ref) => _TabController(ref),
          ),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            theme: AppTheme.darkTheme,
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Clicking '+' opens clean empty tab without creating any note in vault.
      await tester.tap(find.byKey(const ValueKey('obsidian-new-tab')));
      await tester.pumpAndSettle();
      expect(writable.createRequests, isEmpty);
      expect(find.byKey(const ValueKey('obsidian-empty-tab')), findsOneWidget);
      expect(find.byKey(const ValueKey('obsidian-tab-empty')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('obsidian-empty-open-recent')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('obsidian-empty-search-vault')),
        findsOneWidget,
      );

      // Re-open note-a from tab chip.
      await tester.tap(find.byKey(const ValueKey('obsidian-tab-note-a')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('obsidian-empty-tab')), findsNothing);

      // Open Quick Switcher and press Ctrl+Enter on first item (note-a) -> opens distinct tab!
      await tester.tap(
        find.byKey(const ValueKey('obsidian-quick-switcher-btn')),
      );
      await tester.pumpAndSettle();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(container.read(obsidianWorkspaceProvider).openTabIds, [
        'note-a',
        'note-a',
      ]);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'right sidebar opens as overlay at 960px and narrow pane keeps history and view mode',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(960, 840);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final noteA = _note(
        id: 'note-a',
        title: 'Alpha note',
        markdown: 'Hello world',
      );
      final router = _router(initialLocation: '/notes/note-a');
      addTearDown(router.dispose);
      final container = ProviderContainer(
        overrides: [
          workspaceNotesProvider.overrideWith(
            (ref) => _Notes(
              WorkspaceNotesState(accountId: 'owner-a', notes: [noteA]),
            ),
          ),
          activeDocumentTabControllerProvider.overrideWith(
            (ref) => _TabController(ref),
          ),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            theme: AppTheme.darkTheme,
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // At 960px, right sidebar is visible when open and toggles cleanly.
      expect(
        find.byKey(const ValueKey('obsidian-right-sidebar')),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const ValueKey('obsidian-toggle-right-sidebar')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('obsidian-right-sidebar')),
        findsNothing,
      );

      // Clicking status bar backlinks opens the right sidebar overlay again.
      await tester.tap(find.byKey(const ValueKey('obsidian-status-backlinks')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('obsidian-right-sidebar')),
        findsOneWidget,
      );

      // Resize to narrow (<840px): history & view mode controls remain accessible.
      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('obsidian-history-back')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('obsidian-history-forward')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('obsidian-view-mode-menu')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'backlink 1-click Link, unresolved outgoing link creation, clickable tag, and live status counts',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1440, 900);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const targetId = '123e4567-e89b-12d3-a456-426614174000';
      final target = _note(
        id: targetId,
        title: 'Target Note',
        markdown:
            '---\n# yaml comment should stay hidden\ntags: [design]\n---\n'
            'Body words <!--varian-note-id:$targetId-->\n[[Missing Note]]',
      );
      final source = _note(
        id: 'source-1',
        title: 'Source Note',
        markdown: 'We met about Target Note today.',
      );
      final writable = _WritableNotes(
        WorkspaceNotesState(accountId: 'owner-a', notes: [target, source]),
      );
      final router = _router(initialLocation: '/notes/$targetId');
      addTearDown(router.dispose);
      final container = ProviderContainer(
        overrides: [
          workspaceNotesProvider.overrideWith((ref) => writable),
          activeDocumentTabControllerProvider.overrideWith(
            (ref) => _TabController(ref),
          ),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            theme: AppTheme.darkTheme,
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Status bar strips YAML frontmatter and marker comments from counts.
      final stats = ObsidianStatusBar.countStats(target.markdownContent);
      expect(stats.words, 4);
      expect(stats.chars, 'Body words \n[[Missing Note]]'.length);
      expect(
        find.byKey(const ValueKey('obsidian-status-counts')),
        findsOneWidget,
      );

      // Unlinked mention shows 1-click Link button & snippet; clicking converts it.
      expect(find.text('Unlinked mentions (1)'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('obsidian-link-mention-source-1')),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const ValueKey('obsidian-link-mention-source-1')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Linked mentions (1)'), findsOneWidget);
      expect(find.text('Unlinked mentions (0)'), findsOneWidget);

      // Outline excludes YAML comment lines.
      await tester.tap(
        find.byKey(const ValueKey('obsidian-right-tab-outline')),
      );
      await tester.pumpAndSettle();
      expect(find.text('yaml comment should stay hidden'), findsNothing);

      // Clickable tag switches left sidebar to Search with tag:design.
      await tester.tap(find.byKey(const ValueKey('obsidian-right-tab-tags')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('obsidian-right-tag-design')));
      await tester.pumpAndSettle();
      expect(
        container.read(obsidianWorkspaceProvider).leftTab,
        ObsidianLeftTab.search,
      );
      expect(find.text('Target Note'), findsWidgets);
      expect(find.text('Source Note'), findsNothing);

      // Unresolved outgoing link shows Create note button.
      await tester.tap(
        find.byKey(const ValueKey('obsidian-right-tab-outgoing')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('obsidian-create-unresolved-Missing Note')),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const ValueKey('obsidian-create-unresolved-Missing Note')),
      );
      await tester.pumpAndSettle();
      expect(
        writable.createRequests.any((r) => r.title == 'Missing Note'),
        isTrue,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'live edits update Unsaved indicator, tab dirty dot, and status bar counts',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1440, 900);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final note = _note(
        id: 'note-a',
        title: 'Draft Note',
        markdown: 'Initial text',
      );
      final writable = _WritableNotes(
        WorkspaceNotesState(accountId: 'owner-a', notes: [note]),
      );
      final router = _router(initialLocation: '/notes/note-a');
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            workspaceNotesProvider.overrideWith((ref) => writable),
            obsidianWorkspaceProvider.overrideWith(
              (ref) =>
                  ObsidianWorkspaceController()
                    ..setViewMode(ObsidianViewMode.editing),
            ),
            activeDocumentTabControllerProvider.overrideWith(
              (ref) => _TabController(ref),
            ),
          ],
          child: MaterialApp.router(
            theme: AppTheme.darkTheme,
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('2 words · 12 characters'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('obsidian-unsaved-indicator')),
        findsNothing,
      );

      await tester.enterText(
        find.byKey(const ValueKey('note-markdown-editor')),
        '---\nowner: guest\n---\nOne two three four',
      );
      await tester.pump();

      expect(
        find.byKey(const ValueKey('obsidian-unsaved-indicator')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('obsidian-tab-dirty-note-a')),
        findsOneWidget,
      );
      expect(find.text('4 words · 18 characters'), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 750));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('obsidian-unsaved-indicator')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('note row secondary tap opens context menu with actions', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1440, 900);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final noteA = _note(id: 'note-a', title: 'Alpha note');
    final noteB = _note(id: 'note-b', title: 'Beta note');
    final router = _router(initialLocation: '/notes/note-a');
    addTearDown(router.dispose);
    final container = ProviderContainer(
      overrides: [
        workspaceNotesProvider.overrideWith(
          (ref) => _Notes(
            WorkspaceNotesState(accountId: 'owner-a', notes: [noteA, noteB]),
          ),
        ),
        activeDocumentTabControllerProvider.overrideWith(
          (ref) => _TabController(ref),
        ),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          theme: AppTheme.darkTheme,
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(
      find.byKey(const ValueKey('workspace-note-note-b')),
      buttons: kSecondaryButton,
    );
    await tester.pumpAndSettle();

    expect(find.text('Open in active tab'), findsOneWidget);
    expect(find.text('Open in new tab'), findsOneWidget);
    expect(find.text('Add to Bookmarks'), findsOneWidget);
    expect(find.text('Move to folder...'), findsOneWidget);
    expect(find.text('Rename'), findsOneWidget);
    expect(find.text('Move to Trash'), findsOneWidget);

    await tester.tap(find.text('Open in new tab'));
    await tester.pumpAndSettle();
    expect(container.read(obsidianWorkspaceProvider).openTabIds, [
      'note-a',
      'note-b',
    ]);
    expect(router.routeInformationProvider.value.uri.path, '/notes/note-b');
    expect(tester.takeException(), isNull);
  });

  testWidgets('rename dialog preserves edited text across rebuilds', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1440, 900);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final noteA = _note(id: 'note-a', title: 'Alpha note');
    final writable = _WritableNotes(
      WorkspaceNotesState(accountId: 'owner-a', notes: [noteA]),
    );
    final router = _router(initialLocation: '/notes/note-a');
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          workspaceNotesProvider.overrideWith((ref) => writable),
          activeDocumentTabControllerProvider.overrideWith(
            (ref) => _TabController(ref),
          ),
        ],
        child: MaterialApp.router(
          theme: AppTheme.darkTheme,
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(
      find.byKey(const ValueKey('workspace-note-note-a')),
      buttons: kSecondaryButton,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rename'));
    await tester.pumpAndSettle();

    final inputFinder = find.byKey(const ValueKey('notes-rename-input'));
    expect(inputFinder, findsOneWidget);
    await tester.enterText(inputFinder, 'Renamed Alpha');
    await tester.pump();

    // Trigger dialog rebuild via viewport resize; edited text must remain intact.
    tester.view.physicalSize = const Size(1180, 760);
    await tester.pumpAndSettle();
    expect(
      tester.widget<UiTextField>(inputFinder).controller?.text,
      'Renamed Alpha',
    );

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(writable.renameRequests, [
      (noteId: 'note-a', title: 'Renamed Alpha'),
    ]);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'direct NotesWorkspaceScreen mount loads homeProjectsProvider to resolve scope names',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1440, 900);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final now = DateTime.utc(2026);
      final sharedNote = _note(
        id: 'proj-note',
        title: 'Project Doc',
        ownerId: 'owner-b',
        projectId: 'proj-direct-123',
      );
      late _FakeHomeProjects projectsNotifier;
      final router = _router();
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            workspaceNotesProvider.overrideWith(
              (ref) => _Notes(
                WorkspaceNotesState(accountId: 'owner-a', notes: [sharedNote]),
              ),
            ),
            homeProjectsProvider.overrideWith((ref) {
              projectsNotifier = _FakeHomeProjects(ref, [
                LocalProjectMetadata(
                  id: 'proj-direct-123',
                  name: 'Direct Entry Project',
                  createdAt: now,
                  updatedAt: now,
                ),
              ], startLoading: true);
              return projectsNotifier;
            }),
          ],
          child: MaterialApp.router(
            theme: AppTheme.darkTheme,
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(projectsNotifier.loadCount, 1);
      await tester.tap(find.byKey(const ValueKey('notes-scope-selector')));
      await tester.pumpAndSettle();
      expect(
        find.text('Shared project · Direct Entry Project'),
        findsOneWidget,
      );
      expect(find.text('Shared project · proj-direct-123'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'workspace shortcuts: Ctrl+E toggles reading, Ctrl+Shift+F focuses search, Ctrl+G opens graph, Alt+Left/Right steps history',
    (tester) async {
      final router = _router(initialLocation: '/notes/note-a');
      addTearDown(router.dispose);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1440, 900);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final noteA = _note(id: 'note-a', title: 'Alpha note');
      final noteB = _note(id: 'note-b', title: 'Beta note');
      final notifier = _Notes(
        WorkspaceNotesState(accountId: 'owner-a', notes: [noteA, noteB]),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            workspaceNotesProvider.overrideWith((ref) => notifier),
            activeDocumentTabControllerProvider.overrideWith(
              (ref) => _TabController(ref),
            ),
          ],
          child: MaterialApp.router(
            theme: AppTheme.darkTheme,
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Open note-b so history has [note-a, note-b].
      await tester.tap(find.byKey(const ValueKey('workspace-note-note-b')));
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, '/notes/note-b');

      // Alt+Left goes back to note-a.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, '/notes/note-a');

      // Alt+Right goes forward to note-b.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, '/notes/note-b');

      // Ctrl+E toggles Reading mode and back.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyE);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('note-markdown-preview')),
        findsOneWidget,
      );

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyE);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('note-docs-quill-editor')),
        findsOneWidget,
      );

      // Ctrl+Shift+F opens and focuses Vault Search.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('notes-workspace-search')),
        findsOneWidget,
      );

      // Ctrl+G opens Graph View.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyG);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, '/notes/graph');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'pane action menu exports active note to Canvas MindMap and Frame projects',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1440, 900);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repo = _OrganizationRepository();
      final noteA = _note(
        id: 'note-a',
        title: 'Roadmap Note',
        markdown: '# Phase 1\n\n- [ ] Ship bridge',
      );
      final notes = _Notes(
        WorkspaceNotesState(accountId: 'owner-a', notes: [noteA]),
      );
      final router = GoRouter(
        initialLocation: '/notes/note-a',
        routes: [
          GoRoute(
            path: '/notes/:id',
            builder: (_, state) => NotesWorkspaceScreen(
              selectedNoteId: state.pathParameters['id'],
            ),
          ),
          GoRoute(
            path: '/project/:projectId',
            builder: (_, state) => Scaffold(
              body: Text('Canvas:${state.pathParameters['projectId']}'),
            ),
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            workspaceNotesProvider.overrideWith((_) => notes),
            workspaceNoteRepositoryProvider.overrideWithValue(repo),
            activeDocumentTabControllerProvider.overrideWith(
              (ref) => _TabController(ref),
            ),
          ],
          child: MaterialApp.router(
            theme: AppTheme.darkTheme,
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('notes-pane-actions-menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Export note to Canvas MindMap'));
      await tester.pumpAndSettle();

      expect(find.text('Exported to Canvas Studio'), findsOneWidget);
      final projects = await LocalStorageService().getProjects();
      expect(projects.any((p) => p.name == 'Roadmap Note (MindMap)'), isTrue);
      final mindMapProject = projects.firstWhere(
        (p) => p.name == 'Roadmap Note (MindMap)',
      );
      final doc = await LocalStorageService().loadDocument(mindMapProject.id);
      expect(doc, isNotNull);
      expect(doc!.nodes.length, 3);
      expect(doc.edges.length, 2);

      await tester.tap(find.byKey(const ValueKey('export-canvas-open-action')));
      await tester.pumpAndSettle();
      expect(find.text('Canvas:${mindMapProject.id}'), findsOneWidget);

      router.go('/notes/note-a');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('notes-pane-actions-menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Export note to Canvas Frame'));
      await tester.pumpAndSettle();

      expect(find.text('Exported to Canvas Studio'), findsOneWidget);
      final updatedProjects = await LocalStorageService().getProjects();
      final frameProject = updatedProjects.firstWhere(
        (p) => p.name == 'Roadmap Note (Frame)',
      );
      final frameDoc = await LocalStorageService().loadDocument(
        frameProject.id,
      );
      expect(frameDoc, isNotNull);
      expect(frameDoc!.nodes.first.type, NodeType.frame);
      expect(frameDoc.nodes.length, greaterThan(1));
      await tester.tap(find.text('Stay in Notes'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'hovering right sidebar mention displays debounced preview and openDailyNoteOnStart creates daily note',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1440, 900);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repo = _OrganizationRepository();
      final noteA = _note(
        id: 'note-a',
        title: 'Target Hub',
        markdown: 'Hub overview',
      );
      final noteB = _note(
        id: 'note-b',
        title: 'Source Mention',
        markdown: 'Backlink body referencing [[Target Hub]]',
      );
      final notes = _DailyNotes(
        WorkspaceNotesState(accountId: 'owner-a', notes: [noteA, noteB]),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            workspaceNotesProvider.overrideWith((_) => notes),
            workspaceNoteRepositoryProvider.overrideWithValue(repo),
            activeDocumentTabControllerProvider.overrideWith(
              (ref) => _TabController(ref),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            home: const NotesWorkspaceScreen(selectedNoteId: 'note-a'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final backlinkRow = find.byKey(const ValueKey('obsidian-mention-note-b'));
      expect(backlinkRow, findsOneWidget);
      final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await gesture.addPointer(location: Offset.zero);
      addTearDown(gesture.removePointer);
      await gesture.moveTo(tester.getCenter(backlinkRow));
      await tester.pump(const Duration(milliseconds: 300));

      expect(
        find.byKey(const ValueKey('note-hover-preview-note-b')),
        findsOneWidget,
      );
      expect(find.text('Backlink body referencing Target Hub'), findsOneWidget);
      await gesture.moveTo(Offset.zero);
      await tester.pump();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            workspaceNotesProvider.overrideWith((_) => notes),
            workspaceNoteRepositoryProvider.overrideWithValue(repo),
            activeDocumentTabControllerProvider.overrideWith(
              (ref) => _TabController(ref),
            ),
          ],
          child: MaterialApp.router(
            theme: AppTheme.darkTheme,
            routerConfig: GoRouter(
              initialLocation: '/notes?daily=1',
              routes: [
                GoRoute(
                  path: '/notes',
                  builder: (_, state) => NotesWorkspaceScreen(
                    openDailyNoteOnStart:
                        state.uri.queryParameters['daily'] == '1',
                  ),
                ),
                GoRoute(
                  path: '/notes/:id',
                  builder: (_, state) => NotesWorkspaceScreen(
                    selectedNoteId: state.pathParameters['id'],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(notes.requests, hasLength(1));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'hovering sidebar note row displays debounced hover preview and cleans up timer',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1440, 900);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repo = _OrganizationRepository();
      final noteA = _note(
        id: 'note-a',
        title: 'Alpha Plan',
        markdown: 'Alpha markdown summary body',
      );
      final notes = _Notes(
        WorkspaceNotesState(accountId: 'owner-a', notes: [noteA]),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            workspaceNotesProvider.overrideWith((_) => notes),
            workspaceNoteRepositoryProvider.overrideWithValue(repo),
            activeDocumentTabControllerProvider.overrideWith(
              (ref) => _TabController(ref),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            home: const NotesWorkspaceScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final row = find.byKey(const ValueKey('workspace-note-note-a')).first;
      final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await gesture.addPointer(location: Offset.zero);
      addTearDown(gesture.removePointer);
      await gesture.moveTo(tester.getCenter(row));
      await tester.pump(const Duration(milliseconds: 300));

      expect(
        find.byKey(const ValueKey('note-hover-preview-note-a')),
        findsOneWidget,
      );
      expect(find.text('Alpha markdown summary body'), findsOneWidget);

      await gesture.moveTo(Offset.zero);
      await tester.pump();
      expect(
        find.byKey(const ValueKey('note-hover-preview-note-a')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('non-owner shared note hides Delete in file row context menu', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1440, 900);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final now = DateTime.utc(2026);
    final sharedNote = _note(
      id: 'shared-1',
      title: 'Team Spec',
      ownerId: 'owner-b',
      projectId: 'proj-1',
    );
    final router = _router(initialLocation: '/notes');
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          workspaceNotesProvider.overrideWith(
            (ref) => _Notes(
              WorkspaceNotesState(accountId: 'owner-a', notes: [sharedNote]),
            ),
          ),
          homeProjectsProvider.overrideWith(
            (ref) => _FakeHomeProjects(ref, [
              LocalProjectMetadata(
                id: 'proj-1',
                name: 'Project Alpha',
                createdAt: now,
                updatedAt: now,
              ),
            ]),
          ),
          activeDocumentTabControllerProvider.overrideWith(
            (ref) => _TabController(ref),
          ),
        ],
        child: MaterialApp.router(
          theme: AppTheme.darkTheme,
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('notes-scope-selector')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Shared project · Project Alpha'));
    await tester.pumpAndSettle();

    await tester.tap(
      find.byKey(const ValueKey('workspace-note-shared-1')),
      buttons: kSecondaryButton,
    );
    await tester.pumpAndSettle();

    expect(find.text('Open in active tab'), findsOneWidget);
    expect(find.text('Open in new tab'), findsOneWidget);
    expect(find.text('Rename'), findsOneWidget);
    expect(find.text('Move to folder...'), findsOneWidget);
    expect(find.text('Delete'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('switching to an empty tab clears live dirty and markdown state', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1440, 900);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final noteA = _note(
      id: 'note-a',
      title: 'Alpha note',
      markdown: 'Original body',
    );
    final notes = _Notes(
      WorkspaceNotesState(accountId: 'owner-a', notes: [noteA]),
    );
    final router = _router(initialLocation: '/notes/note-a');
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          workspaceNotesProvider.overrideWith((_) => notes),
          obsidianWorkspaceProvider.overrideWith(
            (ref) =>
                ObsidianWorkspaceController()
                  ..setViewMode(ObsidianViewMode.editing),
          ),
          activeDocumentTabControllerProvider.overrideWith(
            (ref) => _TabController(ref),
          ),
        ],
        child: MaterialApp.router(
          theme: AppTheme.darkTheme,
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('note-markdown-editor')),
      'Unsaved draft text',
    );
    await tester.pump();
    expect(
      find.byKey(const ValueKey('obsidian-tab-dirty-note-a')),
      findsOneWidget,
    );

    // Opening a new empty tab clears live dirty/markdown state.
    await tester.tap(find.byKey(const ValueKey('obsidian-new-tab')));
    await tester.pumpAndSettle();
    expect(find.text('New note'), findsOneWidget);
    expect(find.byTooltip('Unsaved changes'), findsNothing);

    // Returning to note-a reloads persisted content without stale live draft.
    await tester.tap(find.byKey(const ValueKey('obsidian-tab-note-a')));
    await tester.pumpAndSettle();
    var editor = tester.widget<TextField>(
      find.byKey(const ValueKey('note-markdown-editor')),
    );
    expect(editor.controller!.text, 'Original body');
    expect(find.byTooltip('Unsaved changes'), findsNothing);

    // Switching to the existing empty tab via _selectTabById also clears live state.
    await tester.enterText(
      find.byKey(const ValueKey('note-markdown-editor')),
      'Second unsaved draft',
    );
    await tester.pump();
    expect(
      find.byKey(const ValueKey('obsidian-tab-dirty-note-a')),
      findsOneWidget,
    );

    await tester.tap(find.text('New tab'));
    await tester.pumpAndSettle();
    expect(find.text('New note'), findsOneWidget);
    expect(find.byTooltip('Unsaved changes'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('obsidian-tab-note-a')));
    await tester.pumpAndSettle();
    editor = tester.widget<TextField>(
      find.byKey(const ValueKey('note-markdown-editor')),
    );
    expect(editor.controller!.text, 'Original body');
    expect(find.byTooltip('Unsaved changes'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'accountId change force-reloads homeProjectsProvider even from AsyncData',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1440, 900);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final now = DateTime.utc(2026);
      final notes = _Notes(
        WorkspaceNotesState(
          accountId: 'owner-a',
          notes: [_note(id: 'note-a', title: 'Alpha')],
        ),
      );
      late _FakeHomeProjects projectsNotifier;
      final router = _router(initialLocation: '/notes');
      addTearDown(router.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            workspaceNotesProvider.overrideWith((_) => notes),
            homeProjectsProvider.overrideWith((ref) {
              projectsNotifier = _FakeHomeProjects(ref, [
                LocalProjectMetadata(
                  id: 'proj-1',
                  name: 'Account Project',
                  createdAt: now,
                  updatedAt: now,
                ),
              ], startLoading: false);
              return projectsNotifier;
            }),
            activeDocumentTabControllerProvider.overrideWith(
              (ref) => _TabController(ref),
            ),
          ],
          child: MaterialApp.router(
            theme: AppTheme.darkTheme,
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(projectsNotifier.loadCount, 0);

      notes.state = WorkspaceNotesState(
        accountId: 'owner-b',
        notes: [_note(id: 'note-b', title: 'Beta', ownerId: 'owner-b')],
      );
      await tester.pumpAndSettle();

      expect(projectsNotifier.loadCount, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'bezel minimize reveals side pockets, bottom status bar, and focus mode bars',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1440, 900);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final notes = _Notes(
        WorkspaceNotesState(
          accountId: 'owner-a',
          notes: [_note(id: 'note-a', title: 'Alpha')],
        ),
      );
      final router = _router(initialLocation: '/notes/note-a');
      addTearDown(router.dispose);
      final container = ProviderContainer(
        overrides: [
          workspaceNotesProvider.overrideWith((_) => notes),
          obsidianWorkspaceProvider.overrideWith(
            (ref) =>
                ObsidianWorkspaceController()
                  ..setViewMode(ObsidianViewMode.editing),
          ),
          activeDocumentTabControllerProvider.overrideWith(
            (ref) => _TabController(ref),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            theme: AppTheme.darkTheme,
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Perimeter bezel and minimized bottom status reveal are present.
      expect(
        find.byKey(const ValueKey('canvas-bezel-perimeter')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('notes-bezel-reveal-bottom')),
        findsOneWidget,
      );

      // Minimize left and right sidebars -> bezel edge reveals appear.
      await tester.tap(
        find.byKey(const ValueKey('obsidian-toggle-left-sidebar')),
      );
      await tester.tap(
        find.byKey(const ValueKey('obsidian-right-minimize-sidebar')),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('obsidian-left-sidebar')), findsNothing);
      expect(
        find.byKey(const ValueKey('obsidian-right-sidebar')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('notes-bezel-reveal-left')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('notes-bezel-reveal-right')),
        findsOneWidget,
      );

      // Default bezel mode keeps edge reveals auto-minimized until hovered/pinned.
      final rightReveal = tester.state<CanvasBezelLiquidRevealState>(
        find.byKey(const ValueKey('notes-bezel-reveal-right')),
      );
      expect(rightReveal.isTargetExpanded, isFalse);

      // Enabling keepBezelPanelsMaximized expands bezel reveals automatically.
      await container
          .read(canvasPanelPreferencesProvider.notifier)
          .setKeepBezelPanelsMaximized(true);
      await tester.pumpAndSettle();
      expect(rightReveal.isTargetExpanded, isTrue);

      // Clicking the right bezel expand handle restores the right context panel.
      await tester.tap(find.byKey(const ValueKey('notes-bezel-open-right')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('obsidian-right-sidebar')),
        findsOneWidget,
      );

      // Focus mode minimizes the top tab bar into top bezel corner reveals.
      await tester.tap(
        find.byKey(const ValueKey('obsidian-focus-mode-toggle')),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('obsidian-tab-bar')), findsNothing);
      expect(
        find.byKey(const ValueKey('notes-bezel-reveal-top-left')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('notes-bezel-reveal-top-right')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const ValueKey('obsidian-focus-mode-exit')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('obsidian-tab-bar')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('note row overflow menu exposes rename and move to trash', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1440, 900);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final notes = _WritableNotes(
      WorkspaceNotesState(
        accountId: 'owner-a',
        notes: [_note(id: 'note-a', title: 'Alpha')],
      ),
    );
    final router = _router(initialLocation: '/notes/note-a');
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          workspaceNotesProvider.overrideWith((_) => notes),
          obsidianWorkspaceProvider.overrideWith(
            (ref) =>
                ObsidianWorkspaceController()
                  ..setViewMode(ObsidianViewMode.editing),
          ),
          activeDocumentTabControllerProvider.overrideWith(
            (ref) => _TabController(ref),
          ),
        ],
        child: MaterialApp.router(
          theme: AppTheme.darkTheme,
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('notes-actions-note-a')));
    await tester.pumpAndSettle();

    expect(find.text('Rename'), findsOneWidget);
    expect(find.text('Move to Trash'), findsOneWidget);

    await tester.tap(find.text('Move to Trash'));
    await tester.pumpAndSettle();
    expect(find.text('Move Note to Trash?'), findsOneWidget);

    await tester.tap(find.widgetWithText(UiButton, 'Move to Trash'));
    await tester.pumpAndSettle();

    expect(notes.deletedIds, ['note-a']);
    expect(tester.takeException(), isNull);
  });
}
