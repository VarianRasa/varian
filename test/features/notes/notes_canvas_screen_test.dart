import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/features/auth/state/auth_provider.dart';
import 'package:varian/features/notes/data/local_notes_canvas_repository.dart';
import 'package:varian/features/notes/data/notes_canvas_repository.dart';
import 'package:varian/features/notes/domain/notes_canvas_board.dart';
import 'package:varian/features/notes/domain/notes_canvas_board_state.dart';
import 'package:varian/features/notes/domain/notes_canvas_document.dart';
import 'package:varian/features/notes/domain/workspace_note.dart';
import 'package:varian/features/notes/presentation/notes_canvas_screen.dart';
import 'package:varian/features/notes/state/notes_canvas_provider.dart';
import 'package:varian/features/notes/state/notes_offline_provider.dart';
import 'package:varian/features/notes/state/workspace_notes_provider.dart';

class _WorkspaceNotes extends WorkspaceNotesNotifier {
  _WorkspaceNotes({List<WorkspaceNote> notes = const []}) : super(null, null) {
    if (notes.isNotEmpty) {
      state = WorkspaceNotesState(accountId: 'account-a', notes: notes);
    }
  }

  @override
  Future<void> load() async {}

  @override
  Future<void> hydrateAllNoteBodies({Iterable<String>? noteIds}) async {}
}

class _CanvasRepository extends NotesCanvasRepository {
  factory _CanvasRepository(Map<String, NotesCanvasBoard> boards) {
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-publishable-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    return _CanvasRepository._(boards, client);
  }

  _CanvasRepository._(this.boards, this.client) : super(client);

  final SupabaseClient client;
  final Map<String, NotesCanvasBoard> boards;
  final List<String> requestedAccounts = [];

  @override
  Future<NotesCanvasBoard> getBoard({
    required String boardId,
    required String expectedAccountId,
  }) async {
    requestedAccounts.add(expectedAccountId);
    return boards[expectedAccountId]!;
  }
}

NotesCanvasBoard _board({
  required String boardId,
  required String ownerId,
  required String title,
  String? projectId,
  Iterable<NotesCanvasCard> cards = const [],
  Iterable<NotesCanvasEdge> edges = const [],
}) {
  final document = NotesCanvasDocument.fromState(
    boardId,
    NotesCanvasBoardState(cards: cards, edges: edges),
  );
  final now = DateTime.utc(2026, 10, 21);
  return NotesCanvasBoard(
    id: boardId,
    ownerUserId: ownerId,
    createdBy: ownerId,
    projectId: projectId,
    title: title,
    state: document.boardState,
    crdtSnapshot: document.snapshotState(),
    versionVector: document.versionVector,
    revision: 1,
    snapshotServerSequence: 0,
    createdAt: now,
    updatedAt: now,
  );
}

User _user(String id) => User(
  id: id,
  appMetadata: const {},
  userMetadata: const {},
  aud: 'authenticated',
  createdAt: '2026-10-01T00:00:00Z',
  isAnonymous: false,
);

void main() {
  const boardId = '70000000-0000-4000-8000-000000000001';

  testWidgets('reloads board data on account changes and gates locked edits', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final events = StreamController<User?>.broadcast();
    addTearDown(events.close);
    final repository = _CanvasRepository({
      'account-a': _board(
        boardId: boardId,
        ownerId: 'account-a',
        title: 'Account A board',
      ),
      'account-b': _board(
        boardId: boardId,
        ownerId: 'account-b',
        title: 'Account B board',
      ),
    });
    addTearDown(() => repository.client.auth.stopAutoRefresh());
    final container = ProviderContainer(
      overrides: [
        authUserProvider.overrideWith((ref) => events.stream),
        notesCanvasRepositoryProvider.overrideWithValue(repository),
        notesCanvasSyncRepositoryProvider.overrideWithValue(null),
        notesOfflineServiceProvider.overrideWithValue(null),
        workspaceNotesProvider.overrideWith((ref) => _WorkspaceNotes()),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const NotesCanvasScreen(boardId: boardId),
        ),
      ),
    );
    await tester.pump();
    events.add(_user('account-a'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();

    expect(find.text('Account A board'), findsOneWidget);
    expect(
      find.textContaining('Set up or unlock encrypted Notes storage'),
      findsOneWidget,
    );
    expect(
      tester
          .widget<UiIconButton>(
            find.byKey(const ValueKey('notes-canvas-add-text')),
          )
          .onPressed,
      isNull,
    );

    events.add(_user('account-b'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();

    expect(repository.requestedAccounts, ['account-a', 'account-b']);
    expect(find.text('Account A board'), findsNothing);
    expect(find.text('Account B board'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('clears a board when the requested project scope changes', (
    tester,
  ) async {
    final events = StreamController<User?>.broadcast();
    addTearDown(events.close);
    final repository = _CanvasRepository({
      'account-a': _board(
        boardId: boardId,
        ownerId: 'account-a',
        title: 'Project A board',
        projectId: 'project-a',
      ),
    });
    addTearDown(() => repository.client.auth.stopAutoRefresh());
    final container = ProviderContainer(
      overrides: [
        authUserProvider.overrideWith((ref) => events.stream),
        notesCanvasRepositoryProvider.overrideWithValue(repository),
        notesCanvasSyncRepositoryProvider.overrideWithValue(null),
        notesOfflineServiceProvider.overrideWithValue(null),
        workspaceNotesProvider.overrideWith((ref) => _WorkspaceNotes()),
      ],
    );
    addTearDown(container.dispose);
    var projectId = 'project-a';
    late StateSetter updateScope;

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: StatefulBuilder(
            builder: (context, setState) {
              updateScope = setState;
              return NotesCanvasScreen(boardId: boardId, projectId: projectId);
            },
          ),
        ),
      ),
    );
    await tester.pump();
    events.add(_user('account-a'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();
    expect(find.text('Project A board'), findsOneWidget);

    updateScope(() => projectId = 'project-b');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();

    expect(find.text('Project A board'), findsNothing);
    expect(
      find.text(
        'This board or one of its linked notes is unavailable in this scope.',
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'note cards render clean excerpts without raw UUIDs and text cards use MarkdownBody',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(900, 844);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const noteId = '20000000-0000-4000-8000-000000000001';
      const cardId = '20000000-0000-4000-8000-000000000002';
      const title =
          'A deliberately long workspace note title that spans more than four lines';
      final events = StreamController<User?>.broadcast();
      addTearDown(events.close);
      final repository = _CanvasRepository({
        'account-a': _board(
          boardId: boardId,
          ownerId: 'account-a',
          title: 'Notes board',
          cards: const [
            NotesCanvasNoteCard(
              id: cardId,
              noteId: noteId,
              x: 20,
              y: 20,
              width: 260,
              height: 220,
            ),
            NotesCanvasTextCard(
              id: '20000000-0000-4000-8000-000000000003',
              markdown: '**Bold** text card content',
              x: 300,
              y: 20,
              width: 260,
              height: 220,
            ),
          ],
        ),
      });
      addTearDown(() => repository.client.auth.stopAutoRefresh());
      final container = ProviderContainer(
        overrides: [
          authUserProvider.overrideWith((ref) => events.stream),
          notesCanvasRepositoryProvider.overrideWithValue(repository),
          notesCanvasSyncRepositoryProvider.overrideWithValue(null),
          notesOfflineServiceProvider.overrideWithValue(null),
          workspaceNotesProvider.overrideWith(
            (ref) => _WorkspaceNotes(
              notes: [
                WorkspaceNote(
                  id: noteId,
                  ownerUserId: 'account-a',
                  title: title,
                  markdownContent:
                      '---\ntags: [demo]\n---\nClean excerpt line for preview.',
                  createdAt: DateTime.utc(2026, 10, 21),
                  updatedAt: DateTime.utc(2026, 10, 21),
                ),
              ],
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const NotesCanvasScreen(boardId: boardId),
          ),
        ),
      );
      await tester.pump();
      events.add(_user('account-a'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();

      expect(
        find.byWidgetPredicate(
          (widget) => widget is Tooltip && widget.message == title,
        ),
        findsOneWidget,
      );
      // No raw UUID clutter shown on note card.
      expect(find.text(noteId), findsNothing);
      expect(find.textContaining('Clean excerpt line'), findsOneWidget);
      expect(find.text('Open in Notes'), findsOneWidget);
      // MarkdownBody is used for rendering text cards and note excerpts.
      expect(find.byType(MarkdownBody), findsNWidgets(2));
      expect(find.textContaining('Bold text card content'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'supports multiline text card creation, resize drag, color change, group/link cards, edge edit/delete, and board rename/delete',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1400, 900);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});

      final localRepo = LocalNotesCanvasRepository(
        resolveAccountId: () => 'account-a',
      );
      const cardAId = '30000000-0000-4000-8000-000000000001';
      const cardBId = '30000000-0000-4000-8000-000000000002';
      const edgeId = '30000000-0000-4000-8000-000000000003';
      final seededDoc = NotesCanvasDocument.fromState(
        boardId,
        NotesCanvasBoardState(
          cards: const [
            NotesCanvasTextCard(
              id: cardAId,
              markdown: 'Card Alpha',
              x: 60,
              y: 80,
              width: 240,
              height: 160,
            ),
            NotesCanvasTextCard(
              id: cardBId,
              markdown: 'Card Beta',
              x: 420,
              y: 80,
              width: 240,
              height: 160,
            ),
          ],
          edges: const [
            NotesCanvasEdge(id: edgeId, fromCardId: cardAId, toCardId: cardBId),
          ],
        ),
      );
      await localRepo.createBoard(
        boardId: boardId,
        title: 'Spatial Board',
        projectId: null,
        document: seededDoc,
        expectedAccountId: 'account-a',
      );

      final router = GoRouter(
        initialLocation: '/notes/canvas/$boardId',
        routes: [
          GoRoute(
            path: '/notes/canvas',
            builder: (context, state) => NotesCanvasScreen(
              projectId: state.uri.queryParameters['projectId'],
            ),
          ),
          GoRoute(
            path: '/notes/canvas/:boardId',
            builder: (context, state) => NotesCanvasScreen(
              boardId: state.pathParameters['boardId'],
              projectId: state.uri.queryParameters['projectId'],
            ),
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authUserProvider.overrideWith(
              (ref) => Stream.value(_user('account-a')),
            ),
            notesCanvasRepositoryProvider.overrideWithValue(localRepo),
            notesCanvasSyncRepositoryProvider.overrideWithValue(null),
            notesOfflineServiceProvider.overrideWithValue(null),
            workspaceNotesProvider.overrideWith((ref) => _WorkspaceNotes()),
          ],
          child: MaterialApp.router(
            theme: AppTheme.lightTheme,
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Multiline text card creation (> 120 chars and newlines).
      await tester.tap(find.byKey(const ValueKey('notes-canvas-add-text')));
      await tester.pumpAndSettle();
      final longMultiline =
          '# Multiline Title\n\n${List.filled(140, 'x').join()}';
      await tester.enterText(
        find.byKey(const ValueKey('notes-canvas-markdown-field')),
        longMultiline,
      );
      await tester.tap(
        find.byKey(const ValueKey('notes-canvas-markdown-save')),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Multiline Title'), findsOneWidget);

      // 2. Group card creation.
      await tester.tap(find.byKey(const ValueKey('notes-canvas-add-group')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('notes-canvas-group-label-field')),
        'Synthesis Cluster',
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Synthesis Cluster'), findsOneWidget);

      // 3. Link card creation.
      await tester.tap(find.byKey(const ValueKey('notes-canvas-add-link')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('notes-canvas-link-url-field')),
        'https://dart.dev',
      );
      await tester.enterText(
        find.byKey(const ValueKey('notes-canvas-link-label-field')),
        'Dart Docs',
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Dart Docs'), findsOneWidget);

      // 4. Select card A -> change color & drag resize handle.
      await tester.tap(find.text('Text').first);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('canvas-floating-bar')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('canvas-color-4')));
      await tester.pumpAndSettle();

      await tester.drag(
        find.byKey(const ValueKey('canvas-resize-handle-$cardAId')),
        const Offset(60, 40),
      );
      await tester.pumpAndSettle();

      var boardNow = await localRepo.getBoard(
        boardId: boardId,
        expectedAccountId: 'account-a',
      );
      final updatedCardA = boardNow.state.cards.firstWhere(
        (c) => c.id == cardAId,
      );
      expect(updatedCardA.color, '4');
      expect(updatedCardA.width, greaterThan(240));
      expect(updatedCardA.height, greaterThan(160));

      // 5. Edit edge label + bidirectional, then delete edge (tombstoneEdge).
      await tester.tap(find.byKey(const ValueKey('canvas-edge-$edgeId')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('notes-canvas-edge-label-field')),
        'relates to',
      );
      await tester.tap(find.byKey(const ValueKey('edge-dir-both')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('notes-canvas-save-edge')));
      await tester.pumpAndSettle();
      expect(find.text('relates to'), findsOneWidget);

      boardNow = await localRepo.getBoard(
        boardId: boardId,
        expectedAccountId: 'account-a',
      );
      expect(boardNow.state.edges.single.label, 'relates to');
      expect(boardNow.state.edges.single.isBidirectional, isTrue);

      await tester.tap(find.byKey(const ValueKey('canvas-edge-$edgeId')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('notes-canvas-delete-edge')));
      await tester.pumpAndSettle();

      boardNow = await localRepo.getBoard(
        boardId: boardId,
        expectedAccountId: 'account-a',
      );
      expect(boardNow.state.edges.single.tombstoned, isTrue);

      // 6. Board rename.
      await tester.tap(find.byKey(const ValueKey('notes-canvas-rename-board')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('notes-canvas-board-title-field')),
        'Renamed Spatial Board',
      );
      await tester.tap(find.text('Rename'));
      await tester.pumpAndSettle();
      expect(find.text('Renamed Spatial Board'), findsOneWidget);

      // 7. Board delete with confirmation returns to board library.
      await tester.tap(find.byKey(const ValueKey('notes-canvas-delete-board')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('notes-canvas-confirm-delete-board')),
      );
      await tester.pumpAndSettle();
      expect(find.text('No private boards yet.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
