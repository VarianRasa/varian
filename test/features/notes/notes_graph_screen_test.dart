import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/features/canvas/state/open_document_tabs_provider.dart';
import 'package:varian/features/notes/domain/workspace_note.dart';
import 'package:varian/features/notes/presentation/notes_graph_screen.dart';
import 'package:varian/features/notes/state/workspace_notes_provider.dart';

import '../../test_app.dart';

void main() {
  final now = DateTime.utc(2026);

  WorkspaceNote makeNote(String id, String title, {String markdown = ''}) =>
      WorkspaceNote(
        id: id,
        ownerUserId: 'account-a',
        title: title,
        markdownContent: markdown,
        createdAt: now,
        updatedAt: now,
      );

  testWidgets('graph filters and empty state fit a compact viewport', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final notifier = _TestWorkspaceNotesNotifier(const WorkspaceNotesState());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [workspaceNotesProvider.overrideWith((ref) => notifier)],
        child: testApp(const NotesGraphScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Knowledge graph'), findsOneWidget);
    expect(find.text('Filters'), findsOneWidget);
    expect(find.text('All tags'), findsAtLeastNWidgets(1));
    expect(find.text('All notes'), findsAtLeastNWidgets(1));
    expect(find.text('No notes to graph yet'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('graph copy follows the active locale', (tester) async {
    final notifier = _TestWorkspaceNotesNotifier(const WorkspaceNotesState());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [workspaceNotesProvider.overrideWith((ref) => notifier)],
        child: testApp(const NotesGraphScreen(), locale: const Locale('id')),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Graf pengetahuan'), findsOneWidget);
    expect(find.text('Semua tag'), findsAtLeastNWidgets(1));
    expect(find.text('Belum ada catatan untuk dipetakan'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('retry clears the notes graph error state', (tester) async {
    final notifier = _TestWorkspaceNotesNotifier(
      WorkspaceNotesState(error: StateError('offline')),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [workspaceNotesProvider.overrideWith((ref) => notifier)],
        child: testApp(const NotesGraphScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Notes could not be loaded'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(notifier.reloadCount, 1);
    expect(find.text('No notes to graph yet'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'supports focus deep link, local/global depth, tags/unresolved, drag, and click navigation',
    (tester) async {
      tester.view.physicalSize = const Size(1100, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final notes = [
        makeNote(
          'note-a',
          'Alpha',
          markdown: '---\ntags: [roadmap]\n---\n[[Beta]] [[Ghost Target]]',
        ),
        makeNote('note-b', 'Beta', markdown: '[[Gamma]]'),
        makeNote('note-c', 'Gamma', markdown: 'End of chain'),
      ];
      final notifier = _TestWorkspaceNotesNotifier(
        WorkspaceNotesState(accountId: 'account-a', notes: notes),
      );
      final routes = <String>[];
      final router = GoRouter(
        initialLocation: '/notes/graph?focus=note-a',
        routes: [
          GoRoute(
            path: '/notes/graph',
            builder: (context, state) => NotesGraphScreen(
              initialFocusNoteId: state.uri.queryParameters['focus'],
            ),
          ),
          GoRoute(
            path: '/notes',
            builder: (context, state) {
              routes.add(state.uri.toString());
              return const Scaffold(body: Text('Notes Search Route'));
            },
          ),
          GoRoute(
            path: '/notes/:id',
            builder: (context, state) {
              routes.add(state.uri.toString());
              return Scaffold(body: Text('Note ${state.pathParameters['id']}'));
            },
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            workspaceNotesProvider.overrideWith((ref) => notifier),
            activeDocumentTabControllerProvider.overrideWithValue(
              _NoopTabController(),
            ),
          ],
          child: MaterialApp.router(
            theme: AppTheme.lightTheme,
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Local mode starts at depth 1: Alpha and Beta visible, Gamma hidden.
      expect(find.byKey(const ValueKey('graph-node-note-a')), findsOneWidget);
      expect(find.byKey(const ValueKey('graph-node-note-b')), findsOneWidget);
      expect(find.byKey(const ValueKey('graph-node-note-c')), findsNothing);

      // Depth 2 reveals Gamma.
      await tester.tap(find.byKey(const ValueKey('graph-depth-2')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('graph-node-note-c')), findsOneWidget);

      // Toggle Tags and Unresolved nodes.
      await tester.tap(find.byKey(const ValueKey('graph-toggle-tags')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('graph-toggle-unresolved')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('graph-node-tag:roadmap')),
        findsOneWidget,
      );
      expect(
        find.byKey(
          const ValueKey(
            'graph-node-unresolved:private:account-a:ghost target',
          ),
        ),
        findsOneWidget,
      );

      // Hovering a node highlights it without throwing.
      final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(gesture.removePointer);
      await gesture.addPointer();
      await gesture.moveTo(
        tester.getCenter(find.byKey(const ValueKey('graph-node-note-a'))),
      );
      await tester.pumpAndSettle();

      // Dragging a node updates its position cleanly and settles.
      final beforeCenter = tester.getCenter(
        find.byKey(const ValueKey('graph-node-note-b')),
      );
      await tester.drag(
        find.byKey(const ValueKey('graph-node-note-b')),
        const Offset(60, 40),
      );
      await tester.pumpAndSettle();
      final afterCenter = tester.getCenter(
        find.byKey(const ValueKey('graph-node-note-b')),
      );
      expect(afterCenter, isNot(beforeCenter));

      // Clicking unresolved node creates the note and opens it.
      await tester.tap(
        find.byKey(
          const ValueKey(
            'graph-node-unresolved:private:account-a:ghost target',
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(notifier.createdTitles, ['Ghost Target']);
      expect(routes.last, contains('/notes/created-note-1'));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('clicking a tag node jumps to Notes search for tag:<tag>', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1100, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final notifier = _TestWorkspaceNotesNotifier(
      WorkspaceNotesState(
        accountId: 'account-a',
        notes: [makeNote('note-a', 'Alpha', markdown: 'Hello #architecture')],
      ),
    );
    final routes = <String>[];
    final router = GoRouter(
      initialLocation: '/notes/graph',
      routes: [
        GoRoute(
          path: '/notes/graph',
          builder: (context, state) => const NotesGraphScreen(),
        ),
        GoRoute(
          path: '/notes',
          builder: (context, state) {
            routes.add(state.uri.toString());
            return const Scaffold(body: Text('Notes Search'));
          },
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [workspaceNotesProvider.overrideWith((ref) => notifier)],
        child: MaterialApp.router(
          theme: AppTheme.lightTheme,
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('graph-toggle-tags')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('graph-node-tag:architecture')));
    await tester.pumpAndSettle();

    expect(routes, ['/notes?q=tag%3Aarchitecture']);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'creating an unresolved node aborts tab selection and navigation if accountId changes mid-flight',
    (tester) async {
      tester.view.physicalSize = const Size(1100, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final pendingCreate = Completer<WorkspaceNote?>();
      final notifier = _TestWorkspaceNotesNotifier(
        WorkspaceNotesState(
          accountId: 'account-a',
          notes: [
            makeNote('note-a', 'Alpha', markdown: 'Links to [[Ghost Target]]'),
          ],
        ),
        pendingCreate: pendingCreate,
      );
      final tabController = _RecordingTabController();
      final routes = <String>[];
      final router = GoRouter(
        initialLocation: '/notes/graph',
        routes: [
          GoRoute(
            path: '/notes/graph',
            builder: (context, state) => const NotesGraphScreen(),
          ),
          GoRoute(
            path: '/notes/:id',
            builder: (context, state) {
              routes.add(state.uri.toString());
              return const Scaffold(body: Text('Note Detail'));
            },
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            workspaceNotesProvider.overrideWith((ref) => notifier),
            activeDocumentTabControllerProvider.overrideWithValue(
              tabController,
            ),
          ],
          child: MaterialApp.router(
            theme: AppTheme.lightTheme,
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('graph-toggle-unresolved')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(
          const ValueKey(
            'graph-node-unresolved:private:account-a:ghost target',
          ),
        ),
      );
      await tester.pump();
      expect(notifier.createdTitles, ['Ghost Target']);

      // Account switches while createNote is awaiting completion.
      notifier.state = notifier.state.copyWith(accountId: 'account-b');
      pendingCreate.complete(makeNote('created-note-1', 'Ghost Target'));
      await tester.pumpAndSettle();

      expect(tabController.selectedTabs, isEmpty);
      expect(routes, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );
}

class _TestWorkspaceNotesNotifier extends WorkspaceNotesNotifier {
  _TestWorkspaceNotesNotifier(
    WorkspaceNotesState initialState, {
    this.pendingCreate,
  }) : super(null, null) {
    state = initialState;
  }

  final Completer<WorkspaceNote?>? pendingCreate;
  int reloadCount = 0;
  final List<String> createdTitles = [];

  @override
  Future<void> load() async {
    reloadCount++;
    state = state.copyWith(loading: false, clearError: true);
  }

  @override
  Future<WorkspaceNote?> createNote({
    String title = 'Untitled Note',
    String? projectId,
    String? folderId,
  }) async {
    createdTitles.add(title);
    if (pendingCreate != null) {
      return pendingCreate!.future;
    }
    final now = DateTime.utc(2026);
    final created = WorkspaceNote(
      id: 'created-note-${createdTitles.length}',
      ownerUserId: 'account-a',
      projectId: projectId,
      folderId: folderId,
      title: title,
      markdownContent: '',
      createdAt: now,
      updatedAt: now,
    );
    state = state.copyWith(notes: [...state.notes, created]);
    return created;
  }
}

class _RecordingTabController extends _NoopTabController {
  final List<OpenDocumentTab> selectedTabs = [];

  @override
  Future<void> select(OpenDocumentTab tab) async {
    selectedTabs.add(tab);
  }
}

class _NoopTabController implements ActiveDocumentTabController {
  @override
  OpenDocumentTab? get current => null;

  @override
  Future<void> select(OpenDocumentTab tab) async {}

  @override
  void clearIfActive(OpenDocumentTab tab) {}
}
