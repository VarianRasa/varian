import 'package:flutter/services.dart';
import 'package:varian/features/home/presentation/widgets/note_deck_card.dart';
import 'package:varian/features/home/presentation/widgets/space_deck_card.dart';
import 'package:varian/features/home/presentation/widgets/trash_deck_card.dart';
import 'package:varian/features/notes/domain/workspace_note.dart';
import 'package:varian/features/notes/state/workspace_notes_provider.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:varian/data/remote/supabase_service.dart';
import 'package:varian/features/auth/state/auth_provider.dart';
import 'package:varian/app/responsive.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/app/widgets/varian_logo.dart';
import 'package:varian/data/local/local_storage_service.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_bezel_chrome.dart';
import 'package:varian/features/canvas/state/autosave_controller.dart';
import 'package:varian/features/canvas/state/open_document_tabs_provider.dart';
import 'package:varian/features/home/presentation/home_screen.dart';
import 'package:varian/features/home/state/home_provider.dart';
import 'package:drift/native.dart';
import 'package:varian/data/local/durable/durable_project_store.dart';
import 'package:varian/data/local/durable/project_session.dart';
import 'package:varian/domain/models/cloud_project_deletion.dart';
import 'package:varian/features/home/presentation/widgets/cloud_project_deletion_dialog.dart';
import '../../test_app.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  String encodeTestPart(Object value) =>
      base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');

  Future<void> authenticateTestClient(SupabaseClient client) async {
    final expiration =
        DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/
        1000;
    final token =
        '${encodeTestPart({'alg': 'HS256'})}.${encodeTestPart({'sub': 'account-1', 'exp': expiration})}.signature';
    await client.auth.recoverSession(
      jsonEncode({
        'access_token': token,
        'token_type': 'bearer',
        'expires_at': expiration,
        'expires_in': 3600,
        'refresh_token': 'refresh-token',
        'user': {
          'id': 'account-1',
          'app_metadata': {},
          'user_metadata': {},
          'aud': 'authenticated',
          'created_at': '2026-10-01T00:00:00Z',
        },
      }),
    );
  }

  Future<void> pumpHome(
    WidgetTester tester,
    List<LocalProjectMetadata> projects, {
    Locale locale = const Locale('en'),
    DurableProjectStore? durableStore,
    List<Override> providerOverrides = const [],
    ThemeData? materialTheme,
    Key? snapshotBoundaryKey,
  }) async {
    final overrides = [
      ...providerOverrides,
      if (durableStore != null)
        durableProjectStoreProvider.overrideWithValue(durableStore),
    ];
    final prefs = <String, Object>{
      'ccs_local_projects_list': jsonEncode(
        projects.map((project) => project.toJson()).toList(),
      ),
    };
    SharedPreferences.setMockInitialValues(prefs);
    Widget app = ProviderScope(
      overrides: overrides,
      child: testApp(
        const HomeScreen(),
        locale: locale,
        materialTheme: materialTheme,
      ),
    );
    if (snapshotBoundaryKey != null) {
      app = RepaintBoundary(key: snapshotBoundaryKey, child: app);
    }
    await tester.pumpWidget(app);
    await tester.pumpAndSettle();
  }

  LocalProjectMetadata project(
    String id,
    String name, {
    ProjectStatus status = ProjectStatus.active,
    bool pinned = false,
  }) {
    final created = DateTime(2026, 8, 25, 10);
    return LocalProjectMetadata(
      id: id,
      name: name,
      createdAt: created,
      updatedAt: created.add(Duration(hours: id.length)),
      status: status,
      isPinned: pinned,
    );
  }

  testWidgets(
    'default Blueprint project library matches its visual baseline',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1280, 900);
      addTearDown(tester.view.reset);
      await loadVarianGoldenAssets(tester);
      await (FontLoader('packages/shadcn_flutter/LucideIcons')..addFont(
            rootBundle.load(
              'packages/shadcn_flutter/lib/icons/LucideIcons.ttf',
            ),
          ))
          .load();
      await (FontLoader('Playfair Display')..addFont(
            rootBundle.load('assets/fonts/PlayfairDisplay-Italic-Variable.ttf'),
          ))
          .load();
      const key = ValueKey('home-library-blueprint-baseline');

      await pumpHome(
        tester,
        [project('blueprint-sample', 'Product Studio', pinned: true)],
        materialTheme: AppTheme.themeForPalette(AppColorTheme.blueprint),
        snapshotBoundaryKey: key,
      );

      expect(find.text('Product Studio'), findsOneWidget);
      expect(
        tester.widget<Text>(find.text('All Spaces')).style?.fontFamily,
        'Playfair Display',
      );
      expect(tester.takeException(), isNull);
      await expectLater(
        find.byKey(key),
        matchesGoldenFile('goldens/home_library_blueprint.png'),
      );
    },
    tags: ['golden'],
  );

  Future<void> switchView(WidgetTester tester, String view) async {
    await tester.tap(find.text(view));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'Spaces uses five desktop columns, Everything combines spaces, and Notes shuffles its deck',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1200, 800);
      addTearDown(tester.view.reset);
      final now = DateTime(2026, 12, 15, 12, 49);
      WorkspaceNote note(String id, String title, int hour) => WorkspaceNote(
        id: id,
        ownerUserId: 'local-user',
        title: title,
        markdownContent: 'Serendipity body for $title',
        createdAt: now.subtract(Duration(hours: hour + 2)),
        updatedAt: now.subtract(Duration(hours: hour)),
      );
      await pumpHome(
        tester,
        [
          for (var i = 0; i < 6; i++) project('p$i', 'Space $i'),
          project('archived', 'Old campaign', status: ProjectStatus.archived),
        ],
        providerOverrides: [
          workspaceNotesProvider.overrideWith(
            (ref) => _HomeNotesNotifier([
              note('n0', 'Morning notes', 0),
              note('n1', 'Evening notes', 1),
            ]),
          ),
        ],
      );
      expect(find.text('All Spaces'), findsOneWidget);
      expect(find.text('CREATE A NEW SPACE'), findsOneWidget);
      final decks = find.byType(SpaceDeckCard);
      expect(decks, findsNWidgets(6));
      expect(tester.getTopLeft(find.text('Spaces')).dy, lessThan(56));
      expect(
        tester.getTopLeft(decks.at(4)).dy,
        tester.getTopLeft(decks.first).dy,
      );
      expect(
        tester.getTopLeft(decks.last).dy,
        greaterThan(tester.getTopLeft(decks.first).dy),
      );

      await switchView(tester, 'Everything');
      expect(
        find.byKey(const ValueKey('everything-deck-grid')),
        findsOneWidget,
      );
      expect(find.byType(SpaceDeckCard), findsNWidgets(6));
      expect(find.byType(NoteDeckCard), findsNWidgets(2));
      expect(find.text('Saved locally'), findsNothing);
      expect(find.byKey(const ValueKey('project-search-field')), findsNothing);
      expect(find.text('Old campaign'), findsNothing);

      await switchView(tester, 'Notes');
      expect(find.text('Saved locally'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('home-notes-quick-entry')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('notes-deck-grid')), findsOneWidget);
      expect(find.byType(NoteDeckCard), findsNWidgets(2));
      expect(find.text('Morning notes'), findsWidgets);
      final firstTitle = tester
          .widgetList<Text>(find.text('Morning notes'))
          .first
          .data;
      expect(firstTitle, 'Morning notes');
      await tester.tap(find.byKey(const ValueKey('home-notes-shuffle')));
      await tester.pumpAndSettle();
      expect(find.byType(NoteDeckCard), findsNWidgets(2));
      expect(find.text('Old campaign'), findsNothing);

      await switchView(tester, 'Spaces');
      expect(decks, findsNWidgets(6));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Create a new space stores the project and opens its canvas', (
    tester,
  ) async {
    final store = DurableProjectStore(
      database: ProjectDurableDatabase(NativeDatabase.memory()),
    );
    addTearDown(store.close);
    final router = GoRouter(
      initialLocation: '/library',
      routes: [
        GoRoute(path: '/library', builder: (_, _) => const HomeScreen()),
        GoRoute(
          path: '/project/:id',
          builder: (_, state) =>
              Scaffold(body: Text(state.pathParameters['id']!)),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [durableProjectStoreProvider.overrideWithValue(store)],
        child: MaterialApp.router(
          theme: AppTheme.lightTheme,
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('CREATE A NEW SPACE'));
    await tester.pumpAndSettle();
    final projects = await LocalStorageService().getProjects();
    expect(projects, hasLength(1));
    expect(
      router.routeInformationProvider.value.uri.path,
      '/project/${projects.single.id}',
    );
    expect(find.text(projects.single.id), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'Tapping a space card updates route URI instead of staying on /library',
    (tester) async {
      final now = DateTime.utc(2026, 12, 17, 21, 25);
      final seeded = LocalProjectMetadata(
        id: 'space-2125',
        name: '2026-12-17 21:25',
        createdAt: now,
        updatedAt: now,
      );
      SharedPreferences.setMockInitialValues({
        'ccs_local_projects_list': jsonEncode([seeded.toJson()]),
      });
      final store = DurableProjectStore(
        database: ProjectDurableDatabase(NativeDatabase.memory()),
      );
      addTearDown(store.close);
      final router = GoRouter(
        initialLocation: '/library',
        routes: [
          GoRoute(path: '/library', builder: (_, _) => const HomeScreen()),
          GoRoute(
            path: '/project/:id',
            builder: (_, state) => Scaffold(
              body: Text('OpenedProject:${state.pathParameters['id']!}'),
            ),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [durableProjectStoreProvider.overrideWithValue(store)],
          child: MaterialApp.router(
            theme: AppTheme.lightTheme,
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('2026-12-17 21:25'));
      await tester.pumpAndSettle();

      expect(
        router.routeInformationProvider.value.uri.path,
        '/project/space-2125',
      );
      expect(find.text('OpenedProject:space-2125'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Capture Inbox opens from Spaces and returns to the input after scrolling Notes',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1100, 660);
      addTearDown(tester.view.reset);
      await pumpHome(tester, [
        for (var i = 0; i < 15; i++) project('p$i', 'Project $i'),
      ]);
      final inbox = find.byTooltip('Capture Inbox');
      final input = find.byKey(const ValueKey('capture-inbox-input'));
      await tester.tap(inbox);
      await tester.pumpAndSettle();
      expect(input.hitTestable(), findsOneWidget);
      await tester.enterText(input, 'Unsent capture');
      // Opening the inbox scrolls the library, which can push the view tabs
      // above the viewport; bring the tab back into view before tapping it.
      await tester.ensureVisible(find.text('Spaces'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Spaces'));
      await tester.pumpAndSettle();
      // The panel is preserved (maintainState -> Offstage) across tabs so
      // unsent text survives; while Spaces is active it is offstage, so the
      // default (skipOffstage) finder must not see the input at all.
      expect(find.byKey(const ValueKey('capture-inbox-input')), findsNothing);
      await tester.ensureVisible(find.text('Notes'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Notes'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(input);
      await tester.pumpAndSettle();
      final restoredField = tester.widget<UiTextField>(input);
      expect(restoredField.controller?.text, 'Unsent capture');
      await tester.tap(find.byTooltip('Collapse Capture Inbox'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Expand Capture Inbox'), findsOneWidget);
      await tester.ensureVisible(
        find.byKey(const ValueKey('capture-inbox-toggle')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Expand Capture Inbox'));
      await tester.pumpAndSettle();
      expect(input.hitTestable(), findsOneWidget);
      final reopenedField = tester.widget<UiTextField>(input);
      expect(reopenedField.controller?.text, 'Unsent capture');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('legacy default project titles use their creation timestamp', (
    tester,
  ) async {
    final created = DateTime(2026, 10, 2, 7, 4);
    final legacy = LocalProjectMetadata(
      id: 'legacy-default',
      name: 'Untitled Doc',
      createdAt: created,
      updatedAt: created,
    );
    final custom = project('custom-project', 'My canvas');

    await pumpHome(tester, [legacy, custom]);

    expect(find.text('2026-10-02 07:04'), findsOneWidget);
    expect(find.text('Untitled Doc'), findsNothing);
    expect(find.text('My canvas'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('project-library error icon uses the compact control token', (
    tester,
  ) async {
    final storage = LocalStorageService();
    final tabs = OpenDocumentTabsNotifier(storage);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localStorageServiceProvider.overrideWithValue(storage),
          openDocumentTabsProvider.overrideWith((ref) => tabs),
          homeProjectsProvider.overrideWith(
            (ref) => _FailedHomeProjectsNotifier(ref, storage, tabs),
          ),
        ],
        child: testApp(const HomeScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      tester.widget<Icon>(find.byIcon(LucideIcons.cloud)).size,
      AppControlSize.compact,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('requires confirmation before adopting a local project', (
    tester,
  ) async {
    final metadata = LocalProjectMetadata(
      id: 'adopt-project',
      name: 'Local canvas',
      createdAt: DateTime.utc(2026, 10, 1),
      updatedAt: DateTime.utc(2026, 10, 1),
    );
    final requests = <http.Request>[];
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-publishable-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async {
        requests.add(request);
        return switch (request.url.path) {
          '/rest/v1/projects' => http.Response(
            jsonEncode([]),
            200,
            headers: {
              'content-type': 'application/json',
              'content-range': '0-0/0',
            },
            request: request,
          ),
          _ => throw StateError('Unexpected cloud request: ${request.url}'),
        };
      }),
    );
    await authenticateTestClient(client);
    addTearDown(() => client.auth.stopAutoRefresh());
    final user = User(
      id: 'account-1',
      appMetadata: const {},
      userMetadata: const {},
      aud: 'authenticated',
      createdAt: '2026-10-01T00:00:00Z',
      isAnonymous: false,
    );
    final store = DurableProjectStore(
      database: ProjectDurableDatabase(NativeDatabase.memory()),
    );
    addTearDown(store.close);
    final prefs = <String, Object>{
      'ccs_local_projects_list': jsonEncode([metadata.toJson()]),
    };
    SharedPreferences.setMockInitialValues(prefs);
    final providers = [
      supabaseClientProvider.overrideWithValue(client),
      supabaseSyncServiceProvider.overrideWithValue(
        SupabaseSyncService(client),
      ),
      authUserProvider.overrideWith((ref) => Stream.value(user)),
    ];
    await pumpHome(
      tester,
      [metadata],
      durableStore: store,
      providerOverrides: providers,
    );

    final actions = find.byTooltip('Project actions');
    await tester.ensureVisible(actions);
    await tester.tap(actions);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Adopt to cloud'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text('Adopt project to cloud?'), findsOneWidget);
    expect(
      requests.any(
        (request) =>
            request.url.path == '/rest/v1/rpc/claim_canvas_project_ownership' ||
            request.method != 'GET',
      ),
      isFalse,
    );

    await tester.tap(find.text('CANCEL'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(
      requests.any(
        (request) =>
            request.url.path == '/rest/v1/rpc/claim_canvas_project_ownership' ||
            request.method != 'GET',
      ),
      isFalse,
    );
    expect(
      (await LocalStorageService().getProjects()).single.cloudOwnerId,
      isNull,
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('keeps archived documents discoverable through Spaces status', (
    tester,
  ) async {
    await pumpHome(tester, [
      project('active', 'Current brief'),
      project('archived', 'Old campaign', status: ProjectStatus.archived),
    ]);

    expect(find.text('Active (1)'), findsOneWidget);
    expect(find.text('Current brief'), findsOneWidget);
    expect(find.text('Old campaign'), findsNothing);

    await tester.tap(find.text('Active (1)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Archived (1)'));
    await tester.pumpAndSettle();

    expect(find.text('Old campaign'), findsOneWidget);
    expect(find.text('Archive is quiet'), findsNothing);
  });

  testWidgets('Trash tab shows trashed spaces in its own deck', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1100, 760);
    addTearDown(tester.view.reset);
    await pumpHome(tester, [
      project('active', 'Current brief'),
      project('trashed', 'Discarded draft', status: ProjectStatus.trashed),
    ]);

    await switchView(tester, 'Trash');
    expect(find.text('Trash'), findsWidgets);
    expect(find.byKey(const ValueKey('trash-deck-grid')), findsOneWidget);
    expect(find.byType(TrashDeckCard), findsOneWidget);
    expect(find.text('Discarded draft'), findsWidgets);
    expect(find.byKey(const ValueKey('empty-trash-button')), findsOneWidget);
    expect(find.text('Current brief'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Trash merges empty-trash into one action, selects via checkboxes, and deletes selected permanently',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1200, 850);
      addTearDown(tester.view.reset);
      final deletedAt = DateTime(2026, 12, 14, 9);
      final trashedNote = WorkspaceNote(
        id: 'note-trashed',
        ownerUserId: 'local-user',
        title: 'Old note',
        markdownContent: 'Old note body',
        createdAt: deletedAt.subtract(const Duration(days: 2)),
        updatedAt: deletedAt,
        deletedAt: deletedAt,
      );
      final notifier = _HomeTrashNotesNotifier([trashedNote]);
      await pumpHome(
        tester,
        [
          project('active', 'Current brief'),
          project('trashed', 'Discarded draft', status: ProjectStatus.trashed),
        ],
        providerOverrides: [
          workspaceNotesProvider.overrideWith((ref) => notifier),
        ],
      );

      await switchView(tester, 'Trash');
      expect(find.byType(TrashDeckCard), findsNWidgets(2));
      // Exactly one merged Empty Trash action covers spaces + notes.
      expect(find.byKey(const ValueKey('empty-trash-button')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('empty-trash-notes-button')),
        findsNothing,
      );
      // Empty checkboxes on every card (space + note) plus Select all.
      expect(
        find.byKey(const ValueKey('trash-select-Discarded draft')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('trash-select-Old note')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('trash-select-all')), findsOneWidget);
      // Bulk actions start disabled with nothing selected.
      expect(
        tester
            .widget<UiButton>(
              find.byKey(const ValueKey('trash-delete-selected-button')),
            )
            .onPressed,
        isNull,
      );

      // Select all checks both cards and enables the bulk actions.
      await tester.tap(find.byKey(const ValueKey('trash-select-all')));
      await tester.pumpAndSettle();
      expect(find.text('· 2 selected'), findsOneWidget);
      expect(
        tester
            .widget<UiButton>(
              find.byKey(const ValueKey('trash-delete-selected-button')),
            )
            .onPressed,
        isNotNull,
      );
      expect(
        tester
            .widget<UiCheckbox>(find.byKey(const ValueKey('trash-select-all')))
            .value,
        isTrue,
      );

      // Delete selected -> one plain confirmation (no typed DELETE field)
      // -> note permanently deleted and space purged.
      await tester.tap(
        find.byKey(const ValueKey('trash-delete-selected-button')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('bulk-delete-confirmation')),
        findsNothing,
      );
      expect(find.text('Delete permanently'), findsWidgets);
      await tester.tap(find.text('Delete permanently').last);
      await tester.pumpAndSettle();

      expect(notifier.permanentlyDeletedIds, ['note-trashed']);
      final remaining = await LocalStorageService().getProjects();
      expect(
        remaining.map((candidate) => candidate.id),
        isNot(contains('trashed')),
      );
      expect(find.byType(TrashDeckCard), findsNothing);
      expect(find.text('Trash is empty'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('does not move a document until delete is confirmed', (
    tester,
  ) async {
    await pumpHome(tester, [project('delete-me', 'Delete me')]);

    final actions = find.byTooltip('Project actions');
    await tester.ensureVisible(actions);
    await tester.tap(actions);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    expect(find.byType(UiDialog), findsAtLeastNWidgets(1));
    expect(find.text('Move to Trash?'), findsOneWidget);
    expect(
      (await LocalStorageService().getProjects()).single.status,
      ProjectStatus.active,
    );

    await tester.tap(find.text('MOVE TO TRASH'));
    await tester.pumpAndSettle();

    expect(
      (await LocalStorageService().getProjects()).single.status,
      ProjectStatus.trashed,
    );
  });

  test('deleting a document closes its open tab', () async {
    final document = project('delete-tab', 'Delete tab');
    SharedPreferences.setMockInitialValues({
      'ccs_local_projects_list': jsonEncode([document.toJson()]),
    });
    final storage = LocalStorageService();
    final tabs = OpenDocumentTabsNotifier(storage);
    await tabs.open(projectId: document.id, name: document.name);

    final container = ProviderContainer(
      overrides: [
        localStorageServiceProvider.overrideWithValue(storage),
        openDocumentTabsProvider.overrideWith((ref) => tabs),
      ],
    );
    addTearDown(container.dispose);
    await container.read(homeProjectsProvider.notifier).loadProjects();

    await container
        .read(homeProjectsProvider.notifier)
        .deleteProject(document.id);

    expect(tabs.state, isEmpty);
    expect((await storage.getProjects()).single.status, ProjectStatus.trashed);
  });

  testWidgets('cloud deletion requires confirmation and preserves local data', (
    tester,
  ) async {
    final metadata = LocalProjectMetadata(
      id: 'cloud-project',
      name: 'Cloud project',
      createdAt: DateTime.utc(2026, 10, 1),
      updatedAt: DateTime.utc(2026, 10, 1),
      cloudOwnerId: 'account-1',
    );
    final requests = <http.Request>[];
    var deletionStatusReads = 0;
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-publishable-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async {
        requests.add(request);
        if (request.url.path.endsWith('/projects')) {
          return http.Response(
            jsonEncode([]),
            200,
            headers: {'content-type': 'application/json'},
            request: request,
          );
        }
        if (request.url.path.endsWith(
          '/workspace_note_attachment_rehome_jobs',
        )) {
          deletionStatusReads++;
          return http.Response(
            jsonEncode(
              deletionStatusReads <= 2
                  ? []
                  : [
                      {
                        'id': 'rehome-job-1',
                        'requested_by': 'account-1',
                        'status': 'complete',
                        'attempt_count': 1,
                      },
                    ],
            ),
            200,
            headers: {'content-type': 'application/json'},
            request: request,
          );
        }
        if (request.url.path.endsWith(
          '/rpc/request_workspace_note_project_delete',
        )) {
          return http.Response(
            jsonEncode([
              {'status': 'pending', 'job_id': 'rehome-job-1'},
            ]),
            200,
            headers: {'content-type': 'application/json'},
            request: request,
          );
        }
        throw StateError('Unexpected cloud request: ${request.url}');
      }),
    );
    await authenticateTestClient(client);
    final sync = SupabaseSyncService(client);
    addTearDown(() {
      sync.dispose();
      client.dispose();
    });
    final user = User(
      id: 'account-1',
      appMetadata: const {},
      userMetadata: const {},
      aud: 'authenticated',
      createdAt: '2026-10-01T00:00:00Z',
      isAnonymous: false,
    );
    await pumpHome(
      tester,
      [metadata],
      providerOverrides: [
        supabaseClientProvider.overrideWithValue(client),
        supabaseSyncServiceProvider.overrideWithValue(sync),
        authUserProvider.overrideWith((ref) => Stream.value(user)),
      ],
    );

    final actions = find.byTooltip('Project actions');
    await tester.ensureVisible(actions);
    await tester.tap(actions);
    await tester.pumpAndSettle();
    expect(find.text('Delete from cloud'), findsOneWidget);
    await tester.tap(find.text('Delete from cloud'));
    await tester.pumpAndSettle();

    expect(find.text('Delete cloud project?'), findsOneWidget);
    expect(
      requests.any(
        (request) => request.url.path.endsWith(
          '/rpc/request_workspace_note_project_delete',
        ),
      ),
      isFalse,
    );
    await tester.tap(find.text('CANCEL'));
    await tester.pumpAndSettle();
    expect(requests.any((request) => request.method == 'DELETE'), isFalse);

    await tester.tap(actions);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete from cloud'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('DELETE FROM CLOUD'));
    await tester.pumpAndSettle();

    expect(find.text('Cloud deletion pending'), findsNWidgets(2));
    expect(
      requests.any(
        (request) => request.url.path.endsWith(
          '/rpc/request_workspace_note_project_delete',
        ),
      ),
      isTrue,
    );
    expect(requests.any((request) => request.method == 'DELETE'), isFalse);

    await tester.tap(find.text('CHECK STATUS'));
    await tester.pumpAndSettle();
    expect(find.text('Cloud deleted · local copy kept'), findsOneWidget);
    final local = (await LocalStorageService().getProjects()).single;
    expect(local.id, 'cloud-project');
    expect(local.cloudOwnerId, isNull);
    expect(local.cloudMetadataSyncPending, isFalse);
    expect(local.status, ProjectStatus.active);
    expect(tester.takeException(), isNull);
  });

  testWidgets('retries a failed cloud deletion and refreshes its status', (
    tester,
  ) async {
    String? retriedJobId;
    CloudProjectDeletionResult? changedStatus;
    await tester.pumpWidget(
      testApp(
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => CloudProjectDeletionStatusDialog(
                  initialResult: const CloudProjectDeletionResult(
                    status: CloudProjectDeletionStatus.failed,
                    jobId: 'rehome-job-2',
                    attemptCount: 8,
                  ),
                  loadStatus: () async => const CloudProjectDeletionResult(
                    status: CloudProjectDeletionStatus.pending,
                    jobId: 'rehome-job-2',
                  ),
                  retry: (jobId) async => retriedJobId = jobId,
                  onStatusChanged: (result) => changedStatus = result,
                  onCompleted: () async {},
                ),
              ),
              child: const Text('Open status'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open status'));
    await tester.pumpAndSettle();
    expect(find.text('Cloud deletion failed'), findsOneWidget);

    await tester.tap(find.text('RETRY CLOUD DELETION'));
    await tester.pumpAndSettle();

    expect(retriedJobId, 'rehome-job-2');
    expect(changedStatus?.status, CloudProjectDeletionStatus.pending);
    expect(find.text('Cloud deletion pending'), findsOneWidget);
    expect(find.text('Cloud deletion failed'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('requires confirmation before permanent deletion', (
    tester,
  ) async {
    await pumpHome(tester, [
      project('permanent', 'Old document', status: ProjectStatus.trashed),
    ]);

    await switchView(tester, 'Active (0)');
    await tester.tap(find.text('Trash (1)'));
    await tester.pumpAndSettle();
    final actions = find.byTooltip('Project actions');
    await tester.ensureVisible(actions);
    await tester.tap(actions);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete permanently'));
    await tester.pumpAndSettle();

    expect(find.text('Delete permanently?'), findsOneWidget);
    expect(
      (await LocalStorageService().getProjects()).single.name,
      'Old document',
    );

    await tester.tap(find.text('DELETE PERMANENTLY'));
    await tester.pumpAndSettle();

    expect(await LocalStorageService().getProjects(), isEmpty);
  });

  testWidgets('clears an in-page search filter', (tester) async {
    await pumpHome(tester, [
      project('brief', 'Campaign brief'),
      project('board', 'Moodboard'),
    ]);

    await tester.tap(find.byKey(const ValueKey('home-search-toggle')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('project-search-field')),
      'campaign',
    );
    await tester.pumpAndSettle();

    expect(find.text('Campaign brief'), findsOneWidget);
    expect(find.text('Moodboard'), findsNothing);
    expect(find.byKey(const ValueKey('clear-project-filters')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('clear-project-filters')));
    await tester.pumpAndSettle();

    expect(find.text('Campaign brief'), findsOneWidget);
    expect(find.text('Moodboard'), findsOneWidget);
  });

  testWidgets(
    'Home opens starter templates and wizard within a compact viewport',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await pumpHome(tester, []);

      final templateAction = find.byTooltip('TEMPLATE');
      expect(templateAction, findsOneWidget);
      await tester.tap(templateAction);
      await tester.pumpAndSettle();

      expect(find.text('TEMPLATES'), findsOneWidget);
      final dialog = tester.getRect(find.byType(UiDialog).last);
      expect(dialog.left, greaterThanOrEqualTo(0));
      expect(dialog.top, greaterThanOrEqualTo(0));
      expect(dialog.right, lessThanOrEqualTo(320));
      expect(dialog.bottom, lessThanOrEqualTo(568));
      expect(find.text('Flowchart'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Advanced wizard'));
      await tester.pumpAndSettle();

      expect(find.text('TEMPLATES'), findsNothing);
      expect(find.text('STARTER PROJECT WIZARD'), findsOneWidget);
      final wizard = tester.getRect(find.byType(UiDialog).last);
      expect(wizard.left, greaterThanOrEqualTo(0));
      expect(wizard.top, greaterThanOrEqualTo(0));
      expect(wizard.right, lessThanOrEqualTo(320));
      expect(wizard.bottom, lessThanOrEqualTo(568));
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('STARTER PROJECT WIZARD'), findsNothing);
      expect(find.byTooltip('TEMPLATE'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(templateAction);
      await tester.pumpAndSettle();
      expect(find.text('TEMPLATES'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('TEMPLATE'), findsOneWidget);
      expect(find.text('TEMPLATES'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('localizes project search and status controls in Indonesian', (
    tester,
  ) async {
    await pumpHome(tester, [
      project('brief', 'Campaign brief'),
    ], locale: const Locale('id'));

    expect(find.text('Semua yang lain'), findsNothing);
    expect(find.text('Aktif (1)'), findsOneWidget);
    await tester.tap(find.text('Aktif (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Arsip (0)'), findsOneWidget);
    expect(find.text('Sampah (0)'), findsOneWidget);

    final searchToggle = find.byKey(const ValueKey('home-search-toggle'));
    await tester.ensureVisible(searchToggle);
    await tester.pumpAndSettle();
    await tester.tap(searchToggle);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('project-search-field')), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('project-search-field')),
      'Campaign',
    );
    await tester.pumpAndSettle();
    await switchView(tester, 'Semua');
    expect(find.text('Semua'), findsWidgets);
    expect(find.text('Everything'), findsNothing);
    expect(find.text('Pustaka proyek'), findsOneWidget);
    expect(find.text('Campaign brief'), findsOneWidget);
  });
  testWidgets('localizes home action accessibility labels in Indonesian', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1024, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await pumpHome(tester, [], locale: const Locale('id'));
    expect(find.byTooltip('Gabung ke ruang kolaborasi'), findsNothing);
    expect(find.byTooltip('Integrasi backend'), findsOneWidget);
    expect(find.byTooltip('Masuk untuk berkolaborasi'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await pumpHome(
      tester,
      [],
      locale: const Locale('id'),
      providerOverrides: [
        authUserProvider.overrideWith(
          (ref) => Stream.value(
            User(
              id: 'home-test-user',
              appMetadata: const {},
              userMetadata: const {},
              aud: 'authenticated',
              createdAt: '2026-10-01T00:00:00Z',
              isAnonymous: false,
            ),
          ),
        ),
      ],
    );
    expect(find.byTooltip('Gabung ke ruang kolaborasi'), findsOneWidget);
    expect(find.byTooltip('Edit profil kolaborasi'), findsOneWidget);
    expect(find.byTooltip('Integrasi backend'), findsOneWidget);
  });

  testWidgets('compact home actions remain visible in the localized menu', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await pumpHome(tester, [], locale: const Locale('id'));
    final moreActions = find.byTooltip('Aksi lainnya');
    expect(moreActions, findsOneWidget);
    await tester.tap(moreActions);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Gabung ke ruang kolaborasi'), findsNothing);
    expect(find.text('Integrasi backend'), findsOneWidget);
    expect(find.text('Masuk untuk berkolaborasi'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await pumpHome(
      tester,
      [],
      locale: const Locale('id'),
      providerOverrides: [
        authUserProvider.overrideWith(
          (ref) => Stream.value(
            User(
              id: 'home-test-user',
              appMetadata: const {},
              userMetadata: const {},
              aud: 'authenticated',
              createdAt: '2026-10-01T00:00:00Z',
              isAnonymous: false,
            ),
          ),
        ),
      ],
    );
    await tester.tap(find.byTooltip('Aksi lainnya'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Gabung ke ruang kolaborasi'), findsOneWidget);
    expect(find.text('Edit profil kolaborasi'), findsOneWidget);
    expect(find.text('Integrasi backend'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('renders with the light Material theme without exceptions', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        child: testApp(const HomeScreen(), materialTheme: AppTheme.lightTheme),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });

  testWidgets('uses the shared narrow-header breakpoint for the brand title', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 900);
    addTearDown(tester.view.reset);

    await pumpHome(tester, []);

    expect(find.byType(VarianBrandMark), findsOneWidget);
    expect(find.text('CREATIVE WORKSTATION'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('home content uses shared page gutters and wide max width', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    tester.view.physicalSize = const Size(360, 640);
    await pumpHome(tester, []);
    final compactContext = tester.element(find.byType(HomeScreen));
    final compactPage = find.byWidgetPredicate(
      (widget) =>
          widget is SingleChildScrollView &&
          widget.padding ==
              AppResponsive.pagePadding(
                compactContext,
              ).copyWith(bottom: AppSpacing.lg),
    );
    expect(compactPage, findsOneWidget);
    expect(tester.takeException(), isNull);

    tester.view.physicalSize = const Size(1600, 900);
    await pumpHome(tester, []);
    final wideContext = tester.element(find.byType(HomeScreen));
    final widePage = find.byWidgetPredicate(
      (widget) =>
          widget is SingleChildScrollView &&
          widget.padding ==
              AppResponsive.pagePadding(
                wideContext,
              ).copyWith(bottom: AppSpacing.lg),
    );
    expect(widePage, findsOneWidget);

    final contentConstraint = find.byWidgetPredicate(
      (widget) =>
          widget is ConstrainedBox &&
          widget.constraints.maxWidth == AppBreakpoints.wide,
    );
    expect(contentConstraint, findsOneWidget);
    final contentRect = tester.getRect(contentConstraint);
    expect(contentRect.width, AppBreakpoints.wide);
    expect(contentRect.left, 80);
    expect(contentRect.right, 1520);
    expect(tester.takeException(), isNull);
  });
  testWidgets('home search and sort toolbar reflows at the medium breakpoint', (
    tester,
  ) async {
    Future<void> verifyLayout(Size viewport, {required bool compact}) async {
      tester.view.physicalSize = viewport;
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(const SizedBox.shrink());
      await pumpHome(tester, []);

      final searchToggle = find.byKey(const ValueKey('home-search-toggle'));
      await tester.ensureVisible(searchToggle);
      await tester.pumpAndSettle();
      await tester.tap(searchToggle);
      await tester.pumpAndSettle();
      final search = tester.getRect(
        find.byKey(const ValueKey('project-search-field')),
      );
      final sort = tester.getRect(
        find.byKey(const ValueKey('project-sort-select')),
      );
      if (compact) {
        expect(sort.top, greaterThan(search.bottom));
      } else {
        expect(sort.left, greaterThan(search.right));
        expect(sort.width, 168);
        expect(sort.center.dy, greaterThanOrEqualTo(search.top));
        expect(sort.center.dy, lessThanOrEqualTo(search.bottom));
      }
      expect(search.left, greaterThanOrEqualTo(0));
      expect(sort.right, lessThanOrEqualTo(viewport.width));
      expect(tester.takeException(), isNull);
    }

    addTearDown(tester.view.reset);
    await verifyLayout(const Size(839, 900), compact: true);
    await verifyLayout(const Size(840, 900), compact: false);
  });
  testWidgets('project deck cards preserve responsive grid bounds', (
    tester,
  ) async {
    addTearDown(tester.view.reset);

    Future<void> verifyCard(
      Size viewport,
      double expectedHeight, {
      required String tab,
    }) async {
      tester.view.physicalSize = viewport;
      tester.view.devicePixelRatio = 1;
      final store = DurableProjectStore(
        database: ProjectDurableDatabase(NativeDatabase.memory()),
      );
      try {
        final fixture = project('grid-${viewport.width}', 'Grid fixture');
        await pumpHome(tester, [fixture], durableStore: store);
        if (tab != 'Spaces') await switchView(tester, tab);
        final card = find.byKey(ValueKey(fixture.id));
        await tester.ensureVisible(card);
        final rect = tester.getRect(card);
        expect(rect.height, expectedHeight);
        expect(rect.left, greaterThanOrEqualTo(0));
        expect(rect.right, lessThanOrEqualTo(viewport.width));
        expect(rect.top, greaterThanOrEqualTo(0));
        expect(rect.bottom, lessThanOrEqualTo(viewport.height));
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await store.close();
      }
    }

    // Deck height is width-derived and clamped to 240 at wide widths; at
    // 360px with one column it resolves to the same 240 clamp because the
    // card spans nearly the full viewport width.
    await verifyCard(const Size(360, 900), 240, tab: 'Spaces');
    await verifyCard(const Size(1024, 900), 240, tab: 'Everything');
  });
  testWidgets('project grid keeps the shared 16 px card gap', (tester) async {
    tester.view.physicalSize = const Size(690, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = DurableProjectStore(
      database: ProjectDurableDatabase(NativeDatabase.memory()),
    );
    try {
      final projects = [
        project('grid-gap-a', 'First grid card'),
        project('grid-gap-b', 'Second grid card'),
      ];
      await pumpHome(tester, projects, durableStore: store);

      final first = tester.getRect(find.byKey(const ValueKey('grid-gap-a')));
      final second = tester.getRect(find.byKey(const ValueKey('grid-gap-b')));
      expect(first.top, second.top);
      expect(second.left - first.right, AppSpacing.md);
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await store.close();
    }
  });

  testWidgets('Notes search filters by title and body and clears', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1200, 860);
    addTearDown(tester.view.reset);
    final now = DateTime(2026, 12, 15, 12);
    WorkspaceNote note(String id, String title, String body, int hours) =>
        WorkspaceNote(
          id: id,
          ownerUserId: 'local-user',
          title: title,
          markdownContent: body,
          createdAt: now.subtract(Duration(hours: hours + 2)),
          updatedAt: now.subtract(Duration(hours: hours)),
        );
    await pumpHome(
      tester,
      [project('active', 'Current brief')],
      providerOverrides: [
        workspaceNotesProvider.overrideWith(
          (ref) => _HomeNotesNotifier([
            note('n0', 'Morning notes', 'plain body', 0),
            note('n1', 'Evening notes', 'contains harvest details', 1),
          ]),
        ),
      ],
    );

    await switchView(tester, 'Notes');
    expect(find.byType(NoteDeckCard), findsNWidgets(2));
    final toggle = find.byKey(const ValueKey('home-notes-search-toggle'));
    await tester.ensureVisible(toggle);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    final field = find.byKey(const ValueKey('notes-search-field'));
    expect(field, findsOneWidget);
    await tester.ensureVisible(field);
    await tester.enterText(field, 'harvest');
    await tester.pumpAndSettle();

    expect(find.byType(NoteDeckCard), findsOneWidget);
    expect(find.text('Morning notes'), findsNothing);
    expect(find.text('Evening notes'), findsWidgets);

    await tester.tap(find.byKey(const ValueKey('clear-notes-filters')));
    await tester.pumpAndSettle();
    expect(find.byType(NoteDeckCard), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Everything search narrows spaces and notes together', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1200, 860);
    addTearDown(tester.view.reset);
    final now = DateTime(2026, 12, 15, 12);
    await pumpHome(
      tester,
      [project('active', 'Harbor plan'), project('other', 'Quiet sketch')],
      providerOverrides: [
        workspaceNotesProvider.overrideWith(
          (ref) => _HomeNotesNotifier([
            WorkspaceNote(
              id: 'n0',
              ownerUserId: 'local-user',
              title: 'Harbor notes',
              markdownContent: 'body',
              createdAt: now,
              updatedAt: now,
            ),
            WorkspaceNote(
              id: 'n1',
              ownerUserId: 'local-user',
              title: 'Quiet notes',
              markdownContent: 'body',
              createdAt: now,
              updatedAt: now,
            ),
          ]),
        ),
      ],
    );

    await switchView(tester, 'Everything');
    expect(find.byType(SpaceDeckCard), findsNWidgets(2));
    expect(find.byType(NoteDeckCard), findsNWidgets(2));
    final toggle = find.byKey(const ValueKey('home-everything-search-toggle'));
    await tester.ensureVisible(toggle);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    final field = find.byKey(const ValueKey('everything-search-field'));
    expect(field, findsOneWidget);
    await tester.ensureVisible(field);
    await tester.enterText(field, 'harbor');
    await tester.pumpAndSettle();

    expect(find.byType(SpaceDeckCard), findsOneWidget);
    expect(find.byType(NoteDeckCard), findsOneWidget);
    expect(find.text('Quiet sketch'), findsNothing);
    expect(find.text('Quiet notes'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Trash search filters entries without narrowing global actions', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1200, 860);
    addTearDown(tester.view.reset);
    final deletedAt = DateTime(2026, 12, 14, 9);
    final trashedNote = WorkspaceNote(
      id: 'note-trashed',
      ownerUserId: 'local-user',
      title: 'Old note',
      markdownContent: 'Old note body',
      createdAt: deletedAt.subtract(const Duration(days: 2)),
      updatedAt: deletedAt,
      deletedAt: deletedAt,
    );
    await pumpHome(
      tester,
      [
        project('active', 'Current brief'),
        project('trashed', 'Discarded draft', status: ProjectStatus.trashed),
      ],
      providerOverrides: [
        workspaceNotesProvider.overrideWith(
          (ref) => _HomeTrashNotesNotifier([trashedNote]),
        ),
      ],
    );

    await switchView(tester, 'Trash');
    expect(find.byType(TrashDeckCard), findsNWidgets(2));
    final toggle = find.byKey(const ValueKey('home-trash-search-toggle'));
    await tester.ensureVisible(toggle);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    final field = find.byKey(const ValueKey('trash-search-field'));
    expect(field, findsOneWidget);
    await tester.ensureVisible(field);
    await tester.enterText(field, 'discarded');
    await tester.pumpAndSettle();

    expect(find.byType(TrashDeckCard), findsOneWidget);
    expect(find.text('Discarded draft'), findsWidgets);
    expect(find.text('Old note'), findsNothing);
    // Empty Trash remains the single global action, visible with a filter.
    expect(find.byKey(const ValueKey('empty-trash-button')), findsOneWidget);
    expect(find.byKey(const ValueKey('trash-select-all')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'quick-entry pills navigate to Notes Vault, Daily Note, Graph, and Canvas',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final store = DurableProjectStore(
        database: ProjectDurableDatabase(NativeDatabase.memory()),
      );
      final router = GoRouter(
        initialLocation: '/library',
        routes: [
          GoRoute(path: '/library', builder: (_, _) => const HomeScreen()),
          GoRoute(
            path: '/notes',
            builder: (_, state) => Scaffold(
              body: Text(
                state.uri.queryParameters['daily'] == '1'
                    ? 'DailyNoteRoute'
                    : 'NotesVaultRoute',
              ),
            ),
          ),
          GoRoute(
            path: '/notes/graph',
            builder: (_, _) => const Scaffold(body: Text('NotesGraphRoute')),
          ),
          GoRoute(
            path: '/notes/canvas',
            builder: (_, _) => const Scaffold(body: Text('NotesCanvasRoute')),
          ),
        ],
      );
      addTearDown(router.dispose);

      try {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [durableProjectStoreProvider.overrideWithValue(store)],
            child: MaterialApp.router(
              theme: AppTheme.darkTheme,
              routerConfig: router,
            ),
          ),
        );
        await tester.pumpAndSettle();

        Future<void> verifyPill(String key, String expectedText) async {
          await switchView(tester, 'Notes');
          await tester.tap(find.byKey(ValueKey(key)));
          await tester.pumpAndSettle();
          expect(find.text(expectedText), findsOneWidget);
          router.go('/library');
          await tester.pumpAndSettle();
        }

        await verifyPill('home-quick-notes-vault', 'NotesVaultRoute');
        await verifyPill('home-quick-daily-note', 'DailyNoteRoute');
        await verifyPill('home-quick-notes-graph', 'NotesGraphRoute');
        await verifyPill('home-quick-notes-canvas', 'NotesCanvasRoute');
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await store.close();
      }
    },
  );

  testWidgets(
    'desktop library docks navigation and workspace tools in hover-reveal bezel pockets and unpins on empty tap',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1280, 860);
      addTearDown(tester.view.reset);

      await pumpHome(tester, [
        project('bezel-space', 'Bezel Space'),
      ], providerOverrides: const []);

      expect(
        find.byKey(const ValueKey('canvas-bezel-perimeter')),
        findsOneWidget,
      );

      final revealKeys = [
        'home-bezel-reveal-top-left',
        'home-bezel-reveal-top-right',
        'home-bezel-reveal-left',
      ];
      for (final key in revealKeys) {
        final state = tester.state<CanvasBezelLiquidRevealState>(
          find.byKey(ValueKey(key)),
        );
        expect(state.progress, 0.0, reason: '$key starts retracted');
        expect(state.isPinned, isFalse, reason: '$key starts unpinned');
      }

      // Spaces header surfaces create-space and search directly.
      expect(
        find.byKey(const ValueKey('home-create-space-button')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('home-search-toggle')), findsOneWidget);

      // Hovering over the top-right Views pocket expands it smoothly.
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: const Offset(640, 430));
      await mouse.moveTo(
        tester.getCenter(find.byKey(const ValueKey('home-bezel-reveal-left'))),
      );
      await tester.pumpAndSettle();
      final leftState = tester.state<CanvasBezelLiquidRevealState>(
        find.byKey(const ValueKey('home-bezel-reveal-left')),
      );
      expect(leftState.progress, 1.0);
      expect(leftState.isPinned, isFalse);

      // Moving pointer back to empty space retracts the unpinned pocket.
      await mouse.moveTo(const Offset(640, 430));
      await tester.pumpAndSettle();
      expect(leftState.progress, 0.0);

      // Clicking inside the top-right Views pocket pins it open.
      await tester.tap(find.text('Everything'));
      await tester.pumpAndSettle();
      final topRightState = tester.state<CanvasBezelLiquidRevealState>(
        find.byKey(const ValueKey('home-bezel-reveal-top-right')),
      );
      expect(topRightState.isPinned, isTrue);
      expect(topRightState.progress, 1.0);

      // Tapping empty library space collapses pinned bezel bars.
      await tester.tapAt(const Offset(640, 650));
      await tester.pumpAndSettle();
      expect(topRightState.isPinned, isFalse);
      expect(topRightState.progress, 0.0);

      // Everything view exposes both create-note and create-space plus search.
      expect(
        find.byKey(const ValueKey('home-everything-create-note')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('home-everything-search-toggle')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('home-create-space-button')),
        findsOneWidget,
      );

      // Switching to Notes exposes create-note and notes search directly.
      await switchView(tester, 'Notes');
      expect(
        find.byKey(const ValueKey('home-create-note-button')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('home-notes-search-toggle')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Create a new note on Notes tab creates note and opens route', (
    tester,
  ) async {
    final store = DurableProjectStore(
      database: ProjectDurableDatabase(NativeDatabase.memory()),
    );
    addTearDown(store.close);
    final router = GoRouter(
      initialLocation: '/library',
      routes: [
        GoRoute(path: '/library', builder: (_, _) => const HomeScreen()),
        GoRoute(
          path: '/notes/:id',
          builder: (_, state) =>
              Scaffold(body: Text('OpenedNote:${state.pathParameters['id']!}')),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          durableProjectStoreProvider.overrideWithValue(store),
          workspaceNotesProvider.overrideWith((ref) => _HomeNotesNotifier([])),
        ],
        child: MaterialApp.router(
          theme: AppTheme.lightTheme,
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await switchView(tester, 'Notes');
    await tester.tap(find.byKey(const ValueKey('home-create-note-button')));
    await tester.pumpAndSettle();

    expect(find.text('OpenedNote:created-note-1'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

class _HomeNotesNotifier extends WorkspaceNotesNotifier {
  _HomeNotesNotifier(List<WorkspaceNote> notes) : super(null, null) {
    state = WorkspaceNotesState(accountId: 'local-user', notes: notes);
  }

  @override
  Future<void> load() async {}

  @override
  Future<void> loadTrash() async {}

  @override
  Future<WorkspaceNote?> createNote({
    String title = 'Untitled Note',
    String? projectId,
    String? folderId,
  }) async {
    final now = DateTime(2026, 12, 17, 18, 0);
    final created = WorkspaceNote(
      id: 'created-note-1',
      ownerUserId: 'local-user',
      title: title,
      markdownContent: '',
      createdAt: now,
      updatedAt: now,
    );
    state = state.copyWith(notes: [created, ...state.notes]);
    return created;
  }
}

/// Fake notes notifier for the Trash tab: carries trashed notes and records
/// bulk calls so the merged Empty Trash / delete-selected paths can be
/// asserted without a backend.
class _HomeTrashNotesNotifier extends WorkspaceNotesNotifier {
  _HomeTrashNotesNotifier(List<WorkspaceNote> trashNotes) : super(null, null) {
    state = WorkspaceNotesState(
      accountId: 'local-user',
      trashNotes: trashNotes,
    );
  }

  final List<String> permanentlyDeletedIds = [];
  int emptyTrashCalls = 0;

  @override
  Future<void> load() async {}

  @override
  Future<void> loadTrash() async {}

  @override
  Future<bool> permanentlyDeleteNote(WorkspaceNote note) async {
    permanentlyDeletedIds.add(note.id);
    state = state.copyWith(
      trashNotes: state.trashNotes
          .where((candidate) => candidate.id != note.id)
          .toList(),
    );
    return true;
  }

  @override
  Future<bool> emptyTrash() async {
    emptyTrashCalls++;
    state = state.copyWith(trashNotes: const []);
    return true;
  }
}

class _FailedHomeProjectsNotifier extends HomeProjectsNotifier {
  _FailedHomeProjectsNotifier(super.ref, super.storage, super.tabs);

  @override
  Future<void> loadProjects() async {
    state = AsyncValue.error(
      StateError('local fixture failure'),
      StackTrace.current,
    );
  }
}
