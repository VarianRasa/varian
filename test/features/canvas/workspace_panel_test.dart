import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:varian/features/auth/state/auth_provider.dart';
import 'package:varian/app/supabase_bootstrap.dart';
import 'package:varian/data/local/durable/durable_project_store.dart';
import 'package:varian/data/local/durable/project_session.dart';
import 'package:varian/data/local/local_storage_service.dart';
import 'package:varian/data/remote/supabase_service.dart';
import 'package:varian/domain/models/connector_edge.dart';
import 'package:varian/domain/models/document.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_surface.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/open_document_tabs_provider.dart';
import 'package:varian/features/canvas/state/selection_provider.dart';
import 'package:varian/features/notes/data/local_notes_vault_repository.dart';
import 'package:varian/features/notes/data/workspace_note_repository.dart';
import 'package:varian/features/notes/domain/note_bookmark.dart';
import 'package:varian/features/notes/domain/notes_canvas_bridge.dart';
import 'package:varian/features/notes/domain/workspace_note.dart';
import 'package:varian/features/notes/domain/workspace_note_folder.dart';
import 'package:varian/features/notes/state/workspace_notes_provider.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_panel_controller.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_services.dart';
import 'package:varian/features/canvas/state/autosave_controller.dart';
import 'package:varian/app/workspace_timestamp.dart';
import 'package:varian/features/home/state/home_provider.dart';
import '../../test_app.dart';

class _FakeWorkspaceNotesNotifier extends WorkspaceNotesNotifier {
  _FakeWorkspaceNotesNotifier(
    String? accountId, {
    bool listError = false,
    this._createError = false,
  }) : super(null, null) {
    state = WorkspaceNotesState(
      accountId: accountId,
      error: listError ? StateError('private backend detail') : null,
    );
  }

  final bool _createError;
  int createCalls = 0;
  int saveCalls = 0;
  int deleteCalls = 0;
  bool forceOpenReturnsNull = false;
  bool forceSaveReturnsUnavailable = false;
  WorkspaceNoteSaveOutcome? nextSaveOutcome;
  final WorkspaceNote createdNote = WorkspaceNote(
    id: 'workspace-created-note',
    ownerUserId: 'workspace-test-account',
    title: 'New Workspace Note',
    markdownContent: '',
    createdAt: DateTime.utc(2026, 10, 11),
    updatedAt: DateTime.utc(2026, 10, 11),
  );

  @override
  Future<WorkspaceNote?> createNote({
    String title = 'Untitled Note',
    String? projectId,
    String? folderId,
  }) async {
    createCalls++;
    if (_createError || state.accountId == null) {
      state = state.copyWith(error: StateError('private backend detail'));
      return null;
    }
    final note = title == 'Untitled Note'
        ? createdNote
        : WorkspaceNote(
            id: 'workspace-created-note-$createCalls',
            ownerUserId: state.accountId!,
            title: title,
            markdownContent: '',
            projectId: projectId,
            folderId: folderId,
            createdAt: DateTime.utc(2026, 10, 11),
            updatedAt: DateTime.utc(2026, 10, 11),
          );
    state = state.copyWith(notes: [note, ...state.notes], clearError: true);
    return note;
  }

  @override
  Future<WorkspaceNoteSaveOutcome?> saveNote(WorkspaceNote note) async {
    saveCalls++;
    if (forceSaveReturnsUnavailable) {
      return const WorkspaceNoteSaveUnavailable();
    }
    if (nextSaveOutcome != null) {
      final outcome = nextSaveOutcome!;
      nextSaveOutcome = null;
      return outcome;
    }
    final saved = note.copyWith(revision: note.revision + 1);
    state = state.copyWith(
      notes: [saved, ...state.notes.where((item) => item.id != saved.id)],
      clearError: true,
    );
    return WorkspaceNoteSaveSuccess(saved);
  }

  @override
  Future<WorkspaceNoteRenameOutcome?> renameNoteWithLinks({
    required String noteId,
    required String title,
  }) async {
    final target = state.notes.where((n) => n.id == noteId).firstOrNull;
    if (target == null) return const WorkspaceNoteRenameUnavailable();
    final renamed = target.copyWith(
      title: title,
      revision: target.revision + 1,
    );
    state = state.copyWith(
      notes: [for (final n in state.notes) n.id == noteId ? renamed : n],
      clearError: true,
    );
    return WorkspaceNoteRenameSuccess([renamed]);
  }

  @override
  Future<bool> deleteNote(WorkspaceNote note) async {
    deleteCalls++;
    if (state.accountId == null || note.ownerUserId != state.accountId) {
      return false;
    }
    state = state.copyWith(
      notes: state.notes.where((n) => n.id != note.id).toList(),
      trashNotes: [note, ...state.trashNotes],
    );
    return true;
  }

  @override
  Future<WorkspaceNote?> openNote(String noteId) async {
    if (forceOpenReturnsNull) return null;
    for (final note in state.notes) {
      if (note.id == noteId) return note;
    }
    return noteId == createdNote.id ? createdNote : null;
  }
}

class _FakeOpenNoteTabsNotifier extends OpenNoteTabsNotifier {
  _FakeOpenNoteTabsNotifier() : super(null);

  @override
  Future<void> openTab(OpenDocumentTab tab) async {
    state = [...state.where((item) => item.identity != tab.identity), tab];
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    defaultSupabaseBootstrap.markUnavailable();
  });

  Future<
    ({
      DurableProjectStore store,
      ProviderContainer container,
      LocalStorageService storage,
      _FakeWorkspaceNotesNotifier notes,
    })
  >
  pumpWorkspace(
    WidgetTester tester, {
    Size size = const Size(1440, 900),
    String projectName = 'Panel Canvas',
    bool signedIn = true,
    bool notesLocalOnly = true,
    bool notesListError = false,
    bool notesCreateError = false,
    bool notesAccountUnavailable = false,
    String? notesAccountId,
    List<WorkspaceNoteFolder> folders = const [],
    List<WorkspaceNote> pinnedNotes = const [],
    List<WorkspaceNoteBookmark> bookmarks = const [],
    List<CanvasNode> initialNodes = const [],
    List<CanvasEdge> initialEdges = const [],
    bool readOnly = false,
    bool initialShowWorkspace = true,
    List<String> navigatedRoutes = const [],
    bool useRouter = false,
  }) async {
    final store = DurableProjectStore(
      database: ProjectDurableDatabase(NativeDatabase.memory()),
    );
    final storage = LocalStorageService();
    final panelController = CanvasEditorPanelController(
      initialShowLayers: false,
      initialShowInspector: false,
      initialShowWorkspace: initialShowWorkspace,
    );
    final resolvedNotesAccountId =
        notesAccountId ??
        (notesAccountUnavailable
            ? null
            : signedIn
            ? 'workspace-test-account'
            : (notesLocalOnly ? localNotesGuestAccountId : null));
    final notes = _FakeWorkspaceNotesNotifier(
      resolvedNotesAccountId,
      listError: notesListError,
      createError: notesCreateError,
    );
    final container = ProviderContainer(
      overrides: [
        durableProjectStoreProvider.overrideWithValue(store),
        notesLocalOnlyModeProvider.overrideWithValue(notesLocalOnly),
        workspaceNotesProvider.overrideWith((ref) => notes),
        if (resolvedNotesAccountId != null) ...[
          workspaceNoteFoldersProvider(
            resolvedNotesAccountId,
          ).overrideWith((ref) async => folders),
          workspaceScopedNoteFoldersProvider((
            resolvedNotesAccountId,
            'workspace-panel-project',
          )).overrideWith((ref) async => const []),
          workspacePinnedNotesProvider(
            resolvedNotesAccountId,
          ).overrideWith((ref) async => pinnedNotes),
          workspaceBookmarksProvider(
            resolvedNotesAccountId,
          ).overrideWith((ref) async => bookmarks),
        ],
        openNoteTabsProvider.overrideWith((ref) => _FakeOpenNoteTabsNotifier()),
        localStorageServiceProvider.overrideWithValue(storage),
        supabaseClientProvider.overrideWithValue(null),
        authUserProvider.overrideWith(
          (ref) => Stream.value(
            signedIn
                ? User(
                    id: 'workspace-test-account',
                    appMetadata: const {},
                    userMetadata: const {},
                    aud: 'authenticated',
                    createdAt: '2026-10-01T00:00:00Z',
                    isAnonymous: false,
                  )
                : null,
          ),
        ),
        autosaveControllerProvider.overrideWith(
          (ref) => AutosaveController(ref),
        ),
      ],
    );
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      container.dispose();
      panelController.dispose();
      await store.close();
    });
    final now = DateTime.now();
    await container
        .read(localStorageServiceProvider)
        .saveProjectMetadata(
          LocalProjectMetadata(
            id: 'workspace-panel-project',
            name: projectName,
            createdAt: now,
            updatedAt: now,
          ),
        );
    await container
        .read(localStorageServiceProvider)
        .saveDocument(
          CanvasDocument(
            projectId: 'workspace-panel-project',
            nodes: initialNodes,
            edges: initialEdges,
            updatedAt: now,
          ),
        );
    await container.read(homeProjectsProvider.notifier).loadProjects();

    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final initialDocument = (initialNodes.isNotEmpty || initialEdges.isNotEmpty)
        ? CanvasDocument(
            projectId: 'workspace-panel-project',
            nodes: initialNodes,
            edges: initialEdges,
            updatedAt: now,
          )
        : null;

    Widget buildSurface() => MediaQuery(
      data: MediaQueryData(size: size),
      child: CanvasEditorSurface(
        projectId: 'workspace-panel-project',
        projectName: projectName,
        initialDocument: initialDocument,
        readOnly: readOnly,
        panelController: panelController,
        services: const CanvasEditorServices(
          showProjectHeader: true,
          showLayersByDefault: false,
          enableAutosave: false,
          enableCloudSync: false,
          enableCollaboration: false,
          enableAiStudio: false,
          trackVideoObjectUrls: false,
          enableExport: false,
        ),
        onCreateProject: (context) async {},
        onSelectDocument: (context, tab) async {},
      ),
    );

    if (useRouter) {
      final router = GoRouter(
        initialLocation: '/project/workspace-panel-project',
        routes: [
          GoRoute(
            path: '/library',
            builder: (_, _) => const Scaffold(body: Text('Library route')),
          ),
          GoRoute(
            path: '/project/:id',
            builder: (context, state) => Scaffold(body: buildSurface()),
          ),
          GoRoute(
            path: '/notes/:noteId',
            builder: (context, state) {
              navigatedRoutes.add(state.uri.toString());
              return Scaffold(
                body: Center(
                  child: Text('Note Route: ${state.pathParameters['noteId']}'),
                ),
              );
            },
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            routerConfig: router,
            theme: ThemeData.dark(),
            builder: (context, child) => testApp(child ?? const SizedBox()),
          ),
        ),
      );
    } else {
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: testApp(buildSurface()),
        ),
      );
    }
    await tester.pumpAndSettle();
    return (store: store, container: container, storage: storage, notes: notes);
  }

  Future<void> verifyEmbeddedAuthPanelAtSize(
    WidgetTester tester,
    Size size,
  ) async {
    await pumpWorkspace(
      tester,
      size: size,
      signedIn: false,
      notesLocalOnly: false,
    );

    expect(find.text('Sign in to your canvas'), findsOneWidget);
    expect(find.byTooltip('Back to canvas'), findsNothing);
    expect(
      find.byKey(const ValueKey('canvas-panel-toggle-layers')),
      findsOneWidget,
    );
    expect(find.text('Continue with Google'), findsOneWidget);
    expect(tester.takeException(), isNull);

    final signUp = find.text('CREATE ACCOUNT').last;
    await tester.ensureVisible(signUp);
    await tester.pumpAndSettle();
    await tester.tap(signUp);
    await tester.pumpAndSettle();
    expect(find.text('Sign up with Google'), findsOneWidget);
    expect(tester.takeException(), isNull);

    final backToSignIn = find.text('SIGN IN').last;
    await tester.ensureVisible(backToSignIn);
    await tester.pumpAndSettle();
    await tester.tap(backToSignIn);
    await tester.pumpAndSettle();
    final forgotPassword = find.text('Forgot password?');
    await tester.ensureVisible(forgotPassword);
    await tester.pumpAndSettle();
    await tester.tap(forgotPassword);
    await tester.pumpAndSettle();
    expect(find.text('Reset your password'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
  }

  testWidgets('Home opens the library from the canvas header', (tester) async {
    await pumpWorkspace(tester, useRouter: true, initialShowWorkspace: false);
    await tester.tap(find.byKey(const ValueKey('canvas-home-spaces-button')));
    await tester.pumpAndSettle();
    expect(find.text('Library route'), findsOneWidget);
  });

  testWidgets('lists saved Canvas and opens the compact Workspace panel', (
    tester,
  ) async {
    await pumpWorkspace(tester, initialShowWorkspace: false);
    await tester.tap(find.bySemanticsLabel('Open Workspace panel'));
    await tester.pumpAndSettle();

    expect(find.text('WORKSPACE'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('workspace-canvas-workspace-panel-project')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('workspace-canvas-create')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('workspace-notes-refresh')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('workspace-notes-create')),
      findsOneWidget,
    );
    expect(find.byTooltip('Create Note'), findsOneWidget);
    expect(find.text('Panel Canvas'), findsNWidgets(2));
    expect(find.text('Notes'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('workspace project and Note names expose their full tooltip', (
    tester,
  ) async {
    const projectName =
        'A very long collaborative canvas name that cannot fit one compact row';
    const noteTitle =
        'Creative direction notes for the next collaborative canvas review';
    final workspace = await pumpWorkspace(
      tester,
      size: const Size(1280, 800),
      projectName: projectName,
    );
    workspace.notes.state = workspace.notes.state.copyWith(
      notes: [
        WorkspaceNote(
          id: 'long-workspace-note',
          ownerUserId: 'workspace-test-account',
          title: noteTitle,
          markdownContent: '',
          createdAt: DateTime.utc(2026, 10, 11),
          updatedAt: DateTime.utc(2026, 10, 11),
        ),
      ],
    );
    await tester.pumpAndSettle();

    expect(find.byTooltip(projectName), findsOneWidget);
    expect(find.byTooltip(noteTitle), findsOneWidget);
    expect(
      tester
          .getRect(
            find.byKey(const ValueKey('workspace-note-long-workspace-note')),
          )
          .bottom,
      lessThanOrEqualTo(tester.view.physicalSize.height),
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Workspace Notes create action opens the new private Note', (
    tester,
  ) async {
    final workspace = await pumpWorkspace(tester, notesListError: true);

    expect(find.text('Notes could not be loaded'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('workspace-notes-create')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('workspace-notes-create')));
    await tester.pumpAndSettle();

    expect(workspace.notes.createCalls, 1);
    expect(
      workspace.container.read(activeDocumentTabProvider),
      OpenDocumentTab.note(workspace.notes.createdNote),
    );
    expect(
      workspace.container.read(openNoteTabsProvider),
      contains(OpenDocumentTab.note(workspace.notes.createdNote)),
    );
    expect(
      find.byKey(const ValueKey('notes-editor-workspace-created-note')),
      findsNothing,
    );
    expect(find.byKey(const ValueKey('note-markdown-editor')), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Workspace Notes create reports a safe failure', (tester) async {
    final workspace = await pumpWorkspace(tester, notesCreateError: true);

    await tester.tap(find.byKey(const ValueKey('workspace-notes-create')));
    await tester.pumpAndSettle();

    expect(workspace.notes.createCalls, 1);
    expect(
      workspace.container.read(workspaceNotesProvider).error,
      isA<StateError>(),
    );
    expect(
      find.text('Could not create Note. Check your sign-in and try again.'),
      findsNothing,
    );
    expect(find.text('private backend detail'), findsNothing);
    expect(workspace.container.read(activeDocumentTabProvider), isNull);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'Workspace Notes create explains when the account is unavailable',
    (tester) async {
      final workspace = await pumpWorkspace(
        tester,
        notesAccountUnavailable: true,
      );

      await tester.tap(find.byKey(const ValueKey('workspace-notes-create')));
      await tester.pumpAndSettle();

      expect(workspace.notes.createCalls, 0);
      expect(find.text('Sign in to create private Notes.'), findsOneWidget);
      expect(workspace.container.read(activeDocumentTabProvider), isNull);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('embedded auth panel fits a narrow 264x320 Workspace', (
    tester,
  ) async {
    await verifyEmbeddedAuthPanelAtSize(tester, const Size(264, 320));
  });

  testWidgets('embedded auth panel fits a short 320x480 Workspace', (
    tester,
  ) async {
    await verifyEmbeddedAuthPanelAtSize(tester, const Size(320, 480));
  });

  testWidgets('new Workspace Canvas gets a timestamp title', (tester) async {
    final state = await pumpWorkspace(tester);

    await tester.tap(find.byKey(const ValueKey('workspace-canvas-create')));
    await tester.pumpAndSettle();

    final projects = await state.storage.getProjects();
    final created = projects.singleWhere(
      (project) => project.id != 'workspace-panel-project',
    );
    expect(created.name, formatWorkspaceTimestamp(created.createdAt));
    expect(created.name, isNot('Untitled Doc'));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Workspace controls stay aligned in a narrow panel', (
    tester,
  ) async {
    await pumpWorkspace(tester, size: const Size(274, 900));

    final panel = find.byKey(const ValueKey('canvas-workspace-panel'));
    expect(panel, findsOneWidget);
    expect(
      find.byKey(const ValueKey('workspace-canvas-create')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('workspace-canvas-template')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('workspace-canvas-sort')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('workspace-canvas-status-menu')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('workspace-notes-refresh')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);

    final panelRect = tester.getRect(panel);
    for (final key in [
      const ValueKey('workspace-canvas-create'),
      const ValueKey('workspace-canvas-template'),
      const ValueKey('workspace-canvas-sort'),
      const ValueKey('workspace-canvas-bulk-trash'),
      const ValueKey('workspace-canvas-status-menu'),
    ]) {
      final rect = tester.getRect(find.byKey(key));
      expect(rect.left, greaterThanOrEqualTo(panelRect.left));
      expect(rect.right, lessThanOrEqualTo(panelRect.right));
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('filters Canvas by status and supports archive actions', (
    tester,
  ) async {
    final state = await pumpWorkspace(tester);

    await tester.tap(
      find.byKey(
        const ValueKey('workspace-canvas-actions-workspace-panel-project'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Archive'));
    await tester.pumpAndSettle();
    expect(
      state.container.read(homeProjectsProvider).asData!.value.single.status,
      ProjectStatus.archived,
    );

    await tester.tap(
      find.byKey(const ValueKey('workspace-canvas-status-menu')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Archived').last);
    await tester.pumpAndSettle();
    expect(find.text('Panel Canvas'), findsNWidgets(2));

    await tester.tap(
      find.byKey(
        const ValueKey('workspace-canvas-actions-workspace-panel-project'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(
        const ValueKey('workspace-canvas-restore-workspace-panel-project'),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      state.container.read(homeProjectsProvider).asData!.value.single.status,
      ProjectStatus.active,
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'keeps the currently open Canvas project pinned at the top with active styling',
    (tester) async {
      final state = await pumpWorkspace(tester);
      final newerTime = DateTime.now().add(const Duration(minutes: 10));
      final olderTime = DateTime.now().subtract(const Duration(minutes: 10));

      await state.storage.saveProjectMetadata(
        LocalProjectMetadata(
          id: 'newer-pinned-project',
          name: 'AAA Newer Pinned Canvas',
          createdAt: newerTime,
          updatedAt: newerTime,
          isPinned: true,
        ),
      );
      await state.storage.saveProjectMetadata(
        LocalProjectMetadata(
          id: 'older-project',
          name: 'Older Canvas',
          createdAt: olderTime,
          updatedAt: olderTime,
        ),
      );
      await state.container.read(homeProjectsProvider.notifier).loadProjects();
      await tester.pumpAndSettle();

      final currentTileFinder = find.byKey(
        const ValueKey('workspace-canvas-workspace-panel-project'),
      );
      final newerTileFinder = find.byKey(
        const ValueKey('workspace-canvas-newer-pinned-project'),
      );
      final olderTileFinder = find.byKey(
        const ValueKey('workspace-canvas-older-project'),
      );

      expect(currentTileFinder, findsOneWidget);
      expect(newerTileFinder, findsOneWidget);
      expect(olderTileFinder, findsOneWidget);

      // Currently open project must always sit above newer/pinned projects.
      expect(
        tester.getTopLeft(currentTileFinder).dy,
        lessThan(tester.getTopLeft(newerTileFinder).dy),
      );
      expect(
        tester.getTopLeft(newerTileFinder).dy,
        lessThan(tester.getTopLeft(olderTileFinder).dy),
      );

      // Visual & semantic active distinction only on the currently open project.
      expect(
        (tester
                    .widget<AnimatedContainer>(
                      find
                          .ancestor(
                            of: currentTileFinder,
                            matching: find.byType(AnimatedContainer),
                          )
                          .first,
                    )
                    .decoration
                as BoxDecoration)
            .color,
        isNot(Colors.transparent),
      );
      expect(
        (tester
                    .widget<AnimatedContainer>(
                      find
                          .ancestor(
                            of: newerTileFinder,
                            matching: find.byType(AnimatedContainer),
                          )
                          .first,
                    )
                    .decoration
                as BoxDecoration)
            .color,
        Colors.transparent,
      );
      expect(
        find.byKey(
          const ValueKey(
            'workspace-canvas-active-indicator-workspace-panel-project',
          ),
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(
          const ValueKey(
            'workspace-canvas-active-indicator-newer-pinned-project',
          ),
        ),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'guest users see local vault Notes controls and can create a guest note without AuthScreen blocking',
    (tester) async {
      final workspace = await pumpWorkspace(
        tester,
        signedIn: false,
        notesLocalOnly: true,
      );
      final guestNote = WorkspaceNote(
        id: 'guest-sidebar-note',
        ownerUserId: localNotesGuestAccountId,
        title: 'Guest Scratchpad',
        markdownContent: '# Guest',
        createdAt: DateTime.utc(2026, 10, 11),
        updatedAt: DateTime.utc(2026, 10, 11),
      );
      workspace.notes.state = workspace.notes.state.copyWith(
        notes: [guestNote],
      );
      await tester.pumpAndSettle();

      expect(find.text('Sign in to your canvas'), findsNothing);
      expect(
        find.byKey(const ValueKey('workspace-guest-vault-banner')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('workspace-sign-in-action')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('workspace-notes-open-vault')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('workspace-notes-create')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('workspace-notes-refresh')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('workspace-note-guest-sidebar-note')),
        findsOneWidget,
      );

      // Tapping Sign in opens the embedded AuthScreen and closing returns to Notes.
      await tester.tap(find.byKey(const ValueKey('workspace-sign-in-action')));
      await tester.pumpAndSettle();
      expect(find.text('Sign in to your canvas'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('workspace-auth-back')));
      await tester.pumpAndSettle();
      expect(find.text('Sign in to your canvas'), findsNothing);
      expect(
        find.byKey(const ValueKey('workspace-notes-create')),
        findsOneWidget,
      );

      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Workspace Notes drawer filters by search, folder, and pinned, and shows badges/excerpts',
    (tester) async {
      final now = DateTime.utc(2026, 10, 11);
      final folderDesign = WorkspaceNoteFolder(
        id: 'folder-design',
        ownerUserId: 'workspace-test-account',
        name: 'Design',
        sortOrder: 0,
        createdAt: now,
        updatedAt: now,
      );
      final note1 = WorkspaceNote(
        id: 'note-alpha',
        ownerUserId: 'workspace-test-account',
        folderId: 'folder-design',
        title: 'Sprint Plan',
        markdownContent:
            '---\ntags: [roadmap, q4]\n---\n# Goals\nDeliver **Canvas** bridge.',
        createdAt: now,
        updatedAt: now,
      );
      final note2 = WorkspaceNote(
        id: 'note-beta',
        ownerUserId: 'workspace-test-account',
        title: 'Research Log',
        markdownContent: '# Findings\nExplore #obsidian workflows.',
        createdAt: now,
        updatedAt: now,
      );

      final workspace = await pumpWorkspace(
        tester,
        folders: [folderDesign],
        pinnedNotes: [note2],
      );
      workspace.notes.state = workspace.notes.state.copyWith(
        notes: [note1, note2],
      );
      await tester.pumpAndSettle();

      // Badges, tag pill, and sanitized excerpt are rendered.
      expect(find.text('Design'), findsOneWidget);
      expect(find.text('#q4 +1'), findsOneWidget);
      expect(find.text('#obsidian'), findsOneWidget);
      expect(find.textContaining('Deliver Canvas bridge.'), findsOneWidget);

      // Search by tag filters cleanly.
      await tester.enterText(
        find.byKey(const ValueKey('workspace-notes-search')),
        '#roadmap',
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('workspace-note-note-alpha')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('workspace-note-note-beta')),
        findsNothing,
      );

      // Search by body text.
      await tester.enterText(
        find.byKey(const ValueKey('workspace-notes-search')),
        'workflows',
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('workspace-note-note-alpha')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('workspace-note-note-beta')),
        findsOneWidget,
      );

      // Clear search, filter by folder.
      await tester.enterText(
        find.byKey(const ValueKey('workspace-notes-search')),
        '',
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('workspace-notes-folder-filter')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(MenuItemButton),
          matching: find.text('Design'),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('workspace-note-note-alpha')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('workspace-note-note-beta')),
        findsNothing,
      );

      // Reset folder to All folders, then toggle Pinned filter.
      await tester.tap(
        find.byKey(const ValueKey('workspace-notes-folder-filter')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(MenuItemButton),
          matching: find.text('All folders'),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey('workspace-notes-pinned-filter')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('workspace-note-note-alpha')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('workspace-note-note-beta')),
        findsOneWidget,
      );

      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Workspace Notes drawer supports Drop onto Canvas, Copy Wikilink, Rename, and Delete',
    (tester) async {
      final now = DateTime.utc(2026, 10, 11);
      final note = WorkspaceNote(
        id: 'drawer-note-1',
        ownerUserId: 'workspace-test-account',
        title: 'Design Brief',
        markdownContent: '# Brief\n- [ ] Ship drawer actions',
        createdAt: now,
        updatedAt: now,
      );
      String? copiedClipboardText;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copiedClipboardText = (call.arguments as Map)['text'] as String?;
          }
          return null;
        },
      );
      addTearDown(() {
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        );
      });

      final workspace = await pumpWorkspace(tester);
      workspace.notes.state = workspace.notes.state.copyWith(notes: [note]);
      await tester.pumpAndSettle();

      // Drop onto Canvas adds synced NodeType.document and selects it.
      await tester.tap(
        find.byKey(const ValueKey('workspace-note-drop-drawer-note-1')),
      );
      await tester.pumpAndSettle();
      final nodes = workspace.container.read(documentNodesProvider);
      expect(nodes, hasLength(1));
      expect(nodes.single.type, NodeType.document);
      expect(
        NotesCanvasBridge.extractLinkedNoteIdFromNode(nodes.single),
        'drawer-note-1',
      );
      expect(workspace.container.read(selectionProvider), {nodes.single.id});
      expect(find.text('Added note to canvas'), findsOneWidget);

      // Copy [[Wikilink]].
      await tester.tap(
        find.byKey(const ValueKey('workspace-note-actions-drawer-note-1')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Copy [[Wikilink]]'));
      await tester.pumpAndSettle();
      expect(copiedClipboardText, '[[Design Brief]]');
      expect(find.text('Copied [[Design Brief]]'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      // Rename via StatefulWidget dialog.
      await tester.tap(
        find.byKey(const ValueKey('workspace-note-actions-drawer-note-1')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rename'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('workspace-note-rename-dialog')),
        findsOneWidget,
      );
      await tester.enterText(
        find.byKey(const ValueKey('workspace-note-rename-input')),
        'Updated Brief',
      );
      await tester.tap(
        find.byKey(const ValueKey('workspace-note-rename-save')),
      );
      await tester.pumpAndSettle();
      expect(workspace.notes.state.notes.single.title, 'Updated Brief');
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      // Delete via confirmation dialog.
      await tester.tap(
        find.byKey(const ValueKey('workspace-note-actions-drawer-note-1')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Move to Trash'));
      await tester.pumpAndSettle();
      expect(workspace.notes.state.notes, isEmpty);

      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Open in Notes Vault navigates from linked document node and Send Selection to Note creates/appends Markdown notes',
    (tester) async {
      final now = DateTime.utc(2026, 10, 11);
      final linkedNote = WorkspaceNote(
        id: 'vault-target-1',
        ownerUserId: 'workspace-test-account',
        title: 'Target Vault Note',
        markdownContent: '# Existing Heading\nOriginal body.',
        createdAt: now,
        updatedAt: now,
      );
      final docNode = NotesCanvasBridge.noteToDocumentCanvasNode(
        note: linkedNote,
        center: const Offset(360, 440),
      );
      final stickyNode = CanvasNode(
        id: 'sticky-send-1',
        type: NodeType.stickyNote,
        x: 560,
        y: 380,
        width: 180,
        height: 140,
        payload: StickyNotePayload(text: 'Launch milestone'),
      );
      final edge = CanvasEdge(
        id: 'edge-send-1',
        sourceNodeId: docNode.id,
        targetNodeId: stickyNode.id,
        label: 'feeds into',
      );
      final navigatedRoutes = <String>[];

      final workspace = await pumpWorkspace(
        tester,
        initialShowWorkspace: false,
        initialNodes: [docNode, stickyNode],
        initialEdges: [edge],
        navigatedRoutes: navigatedRoutes,
        useRouter: true,
      );
      workspace.notes.state = workspace.notes.state.copyWith(
        notes: [linkedNote],
      );
      await tester.pumpAndSettle();

      // Select both nodes -> multi-select context bar exposes Send Selection to Note.
      workspace.container.read(selectionProvider.notifier).selectAll([
        docNode.id,
        stickyNode.id,
      ]);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('canvas-send-selection-to-note')),
        findsOneWidget,
      );

      // Tap Send Selection to Note and create a new formatted note.
      await tester.tap(
        find.byKey(const ValueKey('canvas-send-selection-to-note')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('send-selection-to-note-dialog')),
        findsOneWidget,
      );
      await tester.enterText(
        find.byKey(const ValueKey('send-selection-title-input')),
        'Canvas Export Summary',
      );
      await tester.tap(
        find.byKey(const ValueKey('send-selection-to-note-confirm')),
      );
      await tester.pumpAndSettle();

      final createdSummary = workspace.notes.state.notes
          .where((n) => n.title == 'Canvas Export Summary')
          .single;
      expect(createdSummary.markdownContent, contains('Launch milestone'));
      expect(
        createdSummary.markdownContent,
        contains('varian-canvas://workspace-panel-project'),
      );
      expect(createdSummary.markdownContent, contains('feeds into'));
      expect(find.text('Open Note'), findsOneWidget);

      // Append to existing note flow.
      await tester.tap(
        find.byKey(const ValueKey('canvas-send-selection-to-note')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('send-selection-mode-append')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('send-selection-target-vault-target-1')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('send-selection-to-note-confirm')),
      );
      await tester.pumpAndSettle();

      final appended = workspace.notes.state.notes
          .where((n) => n.id == 'vault-target-1')
          .single;
      expect(appended.markdownContent, contains('Original body.'));
      expect(appended.markdownContent, contains('Launch milestone'));
      expect(
        appended.markdownContent,
        contains('varian-canvas://workspace-panel-project'),
      );

      // Select single linked document node -> Open in Notes Vault navigates to /notes/<id>.
      workspace.container.read(selectionProvider.notifier).select(docNode.id);
      await tester.pumpAndSettle();
      final openVaultBtn = find.byKey(
        const ValueKey('right-style-document-open-note'),
      );
      await tester.ensureVisible(openVaultBtn);
      await tester.pumpAndSettle();
      expect(openVaultBtn, findsOneWidget);
      await tester.tap(openVaultBtn);
      await tester.pumpAndSettle();

      expect(navigatedRoutes, contains('/notes/vault-target-1'));
      expect(find.text('Note Route: vault-target-1'), findsOneWidget);

      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Local-guest Canvas <-> Notes actions work end-to-end with LocalNotesVaultRepository',
    (tester) async {
      final store = DurableProjectStore(
        database: ProjectDurableDatabase(NativeDatabase.memory()),
      );
      final storage = LocalStorageService();
      final panelController = CanvasEditorPanelController(
        initialShowLayers: false,
        initialShowInspector: false,
        initialShowWorkspace: true,
      );
      final guestRepo = LocalNotesVaultRepository(
        resolveAccountId: () => localNotesGuestAccountId,
      );
      final seededGuestNote = await guestRepo.create(
        title: 'Guest Idea',
        markdownContent: '# Guest\nLocal-first note',
        expectedAccountId: localNotesGuestAccountId,
      );

      final container = ProviderContainer(
        overrides: [
          durableProjectStoreProvider.overrideWithValue(store),
          notesLocalOnlyModeProvider.overrideWithValue(true),
          workspaceNoteRepositoryProvider.overrideWithValue(guestRepo),
          openNoteTabsProvider.overrideWith(
            (ref) => _FakeOpenNoteTabsNotifier(),
          ),
          localStorageServiceProvider.overrideWithValue(storage),
          supabaseClientProvider.overrideWithValue(null),
          authUserProvider.overrideWith((ref) => Stream.value(null)),
          autosaveControllerProvider.overrideWith(
            (ref) => AutosaveController(ref),
          ),
        ],
      );
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        container.dispose();
        panelController.dispose();
        await store.close();
      });

      final now = DateTime.now();
      await storage.saveProjectMetadata(
        LocalProjectMetadata(
          id: 'guest-canvas-proj',
          name: 'Guest Canvas',
          createdAt: now,
          updatedAt: now,
        ),
      );
      final guestDoc = CanvasDocument(
        projectId: 'guest-canvas-proj',
        nodes: [
          CanvasNode(
            id: 'guest-sticky-1',
            type: NodeType.stickyNote,
            x: 240,
            y: 220,
            width: 180,
            height: 120,
            payload: StickyNotePayload(text: 'Guest Canvas Idea'),
          ),
        ],
        updatedAt: now,
      );
      await storage.saveDocument(guestDoc);
      await container.read(homeProjectsProvider.notifier).loadProjects();
      await container.read(workspaceNotesProvider.notifier).load();

      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: testApp(
            CanvasEditorSurface(
              projectId: 'guest-canvas-proj',
              projectName: 'Guest Canvas',
              initialDocument: guestDoc,
              panelController: panelController,
              services: const CanvasEditorServices(
                showProjectHeader: true,
                showLayersByDefault: false,
                enableAutosave: false,
                enableCloudSync: false,
                enableCollaboration: false,
                enableAiStudio: false,
                trackVideoObjectUrls: false,
                enableExport: false,
              ),
              onCreateProject: (context) async {},
              onSelectDocument: (context, tab) async {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Guest can drop seeded guest note onto canvas.
      await tester.tap(
        find.byKey(ValueKey('workspace-note-drop-${seededGuestNote.id}')),
      );
      await tester.pumpAndSettle();
      final canvasNodes = container.read(documentNodesProvider);
      expect(
        canvasNodes.any(
          (n) =>
              NotesCanvasBridge.extractLinkedNoteIdFromNode(n) ==
              seededGuestNote.id,
        ),
        isTrue,
      );

      // Guest can send selection to a new local note and persist it.
      panelController.setWorkspace(false);
      container.read(selectionProvider.notifier).select('guest-sticky-1');
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('canvas-send-selection-to-note')),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('send-selection-title-input')),
        'Guest Selection Note',
      );
      await tester.tap(
        find.byKey(const ValueKey('send-selection-to-note-confirm')),
      );
      await tester.pumpAndSettle();

      final persistedGuestNotes = await guestRepo.list(
        expectedAccountId: localNotesGuestAccountId,
      );
      final savedGuest = persistedGuestNotes
          .where((n) => n.title == 'Guest Selection Note')
          .single;
      expect(savedGuest.ownerUserId, localNotesGuestAccountId);
      expect(savedGuest.markdownContent, contains('Guest Canvas Idea'));
      expect(
        savedGuest.markdownContent,
        contains('varian-canvas://guest-canvas-proj'),
      );

      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Append to Note aborts when summary note hydration returns null and New Note reports error when saveNote fails',
    (tester) async {
      final now = DateTime.utc(2026, 10, 11);
      final summaryNote = WorkspaceNote(
        id: 'summary-note-1',
        ownerUserId: 'workspace-test-account',
        title: 'Summary Target Note',
        markdownContent: '', // summary projection: hasMarkdownContent == false
        createdAt: now,
        updatedAt: now,
      );
      final stickyNode = CanvasNode(
        id: 'sticky-fail-1',
        type: NodeType.stickyNote,
        x: 340,
        y: 340,
        width: 180,
        height: 120,
        payload: StickyNotePayload(text: 'Important sticky'),
      );

      final workspace = await pumpWorkspace(
        tester,
        initialShowWorkspace: false,
        initialNodes: [stickyNode],
      );
      workspace.notes.state = workspace.notes.state.copyWith(
        notes: [summaryNote],
      );
      workspace.notes.forceOpenReturnsNull = true;
      await tester.pumpAndSettle();

      workspace.container
          .read(selectionProvider.notifier)
          .select(stickyNode.id);
      await tester.pumpAndSettle();

      // 1. Append to Note when openNote returns null must abort without calling saveNote.
      await tester.tap(
        find.byKey(const ValueKey('canvas-send-selection-to-note')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('send-selection-mode-append')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('send-selection-target-summary-note-1')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('send-selection-to-note-confirm')),
      );
      await tester.pumpAndSettle();

      expect(workspace.notes.saveCalls, 0);
      expect(
        find.text('Could not load note content before appending.'),
        findsOneWidget,
      );
      expect(
        workspace.notes.state.notes
            .where((n) => n.id == 'summary-note-1')
            .single
            .markdownContent,
        isEmpty,
      );

      // 2. New Note when saveNote returns conflict/unavailable shows error toast, not success.
      workspace.notes.nextSaveOutcome = WorkspaceNoteSaveConflict(summaryNote);
      await tester.tap(
        find.byKey(const ValueKey('canvas-send-selection-to-note')),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('send-selection-title-input')),
        'Failing Save Note',
      );
      await tester.tap(
        find.byKey(const ValueKey('send-selection-to-note-confirm')),
      );
      await tester.pumpAndSettle();

      expect(workspace.notes.saveCalls, 1);
      expect(
        find.text('Created note, but could not save selection content.'),
        findsOneWidget,
      );
      expect(find.text('Saved selection to "Failing Save Note"'), findsNothing);

      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Drawer handles long folder names without overflow, gates non-owner delete, and guards openNote null',
    (tester) async {
      final now = DateTime.utc(2026, 10, 11);
      final longFolder = WorkspaceNoteFolder(
        id: 'long-folder-1',
        ownerUserId: 'workspace-test-account',
        name:
            'Extremely Long Architecture & Cross-Functional Research Folder Name',
        sortOrder: 0,
        createdAt: now,
        updatedAt: now,
      );
      final foreignProjectNote = WorkspaceNote(
        id: 'shared-foreign-note',
        ownerUserId: 'another-owner',
        projectId: 'workspace-panel-project',
        folderId: 'long-folder-1',
        title: 'Shared Team Spec',
        markdownContent: '# Shared\n#alpha #beta\nSome collaborative text',
        createdAt: now,
        updatedAt: now,
      );
      final navigatedRoutes = <String>[];

      final workspace = await pumpWorkspace(
        tester,
        size: const Size(1440, 900),
        folders: [longFolder],
        navigatedRoutes: navigatedRoutes,
        useRouter: true,
      );
      workspace.notes.state = workspace.notes.state.copyWith(
        notes: [foreignProjectNote],
      );
      workspace.notes.forceOpenReturnsNull = true;
      await tester.pumpAndSettle();

      // Long folder badge fits inside 280px workspace panel without RenderFlex overflow.
      expect(
        find.byKey(const ValueKey('workspace-note-shared-foreign-note')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);

      // Tapping note when openNote returns null shows error toast and does NOT navigate.
      final foreignRowFinder = find.byKey(
        const ValueKey('workspace-note-shared-foreign-note'),
      );
      await tester.ensureVisible(foreignRowFinder);
      await tester.pumpAndSettle();
      await tester.tap(foreignRowFinder);
      await tester.pumpAndSettle();
      expect(find.text('Could not open note.'), findsOneWidget);
      expect(navigatedRoutes, isEmpty);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      // Non-owner Delete menu item is disabled and does not trigger deleteNote or dialog.
      final foreignActionsFinder = find.byKey(
        const ValueKey('workspace-note-actions-shared-foreign-note'),
      );
      await tester.ensureVisible(foreignActionsFinder);
      await tester.pumpAndSettle();
      await tester.tap(foreignActionsFinder);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(find.text('Move Note to Trash?'), findsNothing);
      expect(workspace.notes.deleteCalls, 0);

      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Send Selection to Note aborts cleanly if accountId changes while dialog is open',
    (tester) async {
      final stickyNode = CanvasNode(
        id: 'sticky-abort-1',
        type: NodeType.stickyNote,
        x: 240,
        y: 200,
        width: 180,
        height: 140,
        payload: StickyNotePayload(text: 'Draft idea'),
      );
      final workspace = await pumpWorkspace(
        tester,
        initialShowWorkspace: false,
        initialNodes: [stickyNode],
      );
      workspace.container
          .read(selectionProvider.notifier)
          .select(stickyNode.id);
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey('canvas-send-selection-to-note')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('send-selection-to-note-dialog')),
        findsOneWidget,
      );

      // Account switches while the dialog is open.
      workspace.notes.state = workspace.notes.state.copyWith(
        accountId: 'other-account',
      );
      await tester.pump();

      await tester.tap(
        find.byKey(const ValueKey('send-selection-to-note-confirm')),
      );
      await tester.pumpAndSettle();

      expect(workspace.notes.createCalls, 0);
      expect(workspace.notes.saveCalls, 0);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
