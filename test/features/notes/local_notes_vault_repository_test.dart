import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/features/notes/data/local_notes_canvas_repository.dart';
import 'package:varian/features/notes/data/local_notes_vault_repository.dart';
import 'package:varian/features/notes/data/notes_import_service.dart';
import 'package:varian/features/notes/data/workspace_note_repository.dart';
import 'package:varian/features/notes/domain/note_bookmark.dart';
import 'package:varian/features/notes/domain/notes_canvas_board_state.dart';
import 'package:varian/features/notes/domain/notes_canvas_document.dart';
import 'package:varian/features/notes/domain/workspace_notes_index.dart';
import 'package:varian/features/notes/presentation/notes_trash_screen.dart';
import 'package:varian/features/notes/presentation/notes_workspace_screen.dart';

import '../../test_app.dart';

User _fakeUser(String id, {required bool isAnonymous}) => User(
  id: id,
  appMetadata: const {},
  userMetadata: const {},
  aud: 'authenticated',
  createdAt: '2026-12-07T00:00:00Z',
  isAnonymous: isAnonymous,
);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test(
    'resolves isolated local vault IDs for guest, anonymous, and signed-in users',
    () {
      expect(localNotesAccountIdForUser(null), localNotesGuestAccountId);
      expect(
        localNotesAccountIdForUser(_fakeUser('anon-1', isAnonymous: true)),
        localNotesGuestAccountId,
      );
      expect(
        localNotesAccountIdForUser(_fakeUser('user-a', isAnonymous: false)),
        'user-a',
      );
    },
  );

  test('isolates local vaults between guest and distinct accounts', () async {
    var activeAccount = localNotesGuestAccountId;
    final repo = LocalNotesVaultRepository(
      resolveAccountId: () => activeAccount,
    );

    final guestNote = await repo.create(
      title: 'Guest Scratchpad',
      markdownContent: '# Guest\nIdea',
      expectedAccountId: localNotesGuestAccountId,
    );

    activeAccount = 'user-a';
    expect(await repo.list(expectedAccountId: 'user-a'), isEmpty);
    final userANote = await repo.create(
      title: 'Architecture Note',
      markdownContent: '#graph',
      expectedAccountId: 'user-a',
    );

    activeAccount = 'user-b';
    expect(await repo.list(expectedAccountId: 'user-b'), isEmpty);

    activeAccount = localNotesGuestAccountId;
    final guestNotes = await repo.list(
      expectedAccountId: localNotesGuestAccountId,
    );
    expect(guestNotes.map((n) => n.id), [guestNote.id]);

    activeAccount = 'user-a';
    final userANotes = await repo.list(expectedAccountId: 'user-a');
    expect(userANotes.map((n) => n.id), [userANote.id]);
  });

  test(
    'supports Obsidian local vault lifecycle: save, history, backlink rename, folders, pins, daily note, trash, and import',
    () async {
      final repo = LocalNotesVaultRepository(resolveAccountId: () => 'user-a');

      final folder = await repo.createFolder(
        name: 'Research',
        expectedAccountId: 'user-a',
      );
      final target = await repo.create(
        title: 'Design System',
        markdownContent: 'Initial draft',
        expectedAccountId: 'user-a',
      );
      await repo.moveNoteToFolder(
        noteId: target.id,
        folderId: folder.id,
        expectedAccountId: 'user-a',
      );

      final savedOutcome = await repo.save(
        target.copyWith(
          markdownContent: '---\nstatus: active\n---\nBody #design',
        ),
        expectedAccountId: 'user-a',
      );
      expect(savedOutcome, isA<WorkspaceNoteSaveSuccess>());
      final savedTarget = (savedOutcome as WorkspaceNoteSaveSuccess).note;
      expect(savedTarget.revision, 2);

      final versions = await repo.listNoteVersions(target.id);
      expect(versions, hasLength(1));
      expect(versions.single.markdownContent, 'Initial draft');

      final source = await repo.create(
        title: 'Index Note',
        markdownContent:
            'See [[Design System]]<!--varian-note-id:${target.id}-->',
        expectedAccountId: 'user-a',
      );
      final snapshot = await repo.list(expectedAccountId: 'user-a');
      final plan = planWorkspaceNoteRename(
        activeNotes: snapshot,
        targetId: savedTarget.id,
        requestedTitle: 'Varian Design System',
      );
      final renamed = await repo.renameWithLinks(
        target: savedTarget,
        title: 'Varian Design System',
        snapshot: snapshot,
        markdownReplacements: plan.markdownReplacements,
        expectedAccountId: 'user-a',
      );
      expect(renamed.length, 2);
      final refreshedSource = await repo.get(
        source.id,
        expectedAccountId: 'user-a',
      );
      expect(
        refreshedSource.markdownContent,
        contains('[[Varian Design System'),
      );

      await repo.setPinned(
        noteId: target.id,
        pinned: true,
        expectedAccountId: 'user-a',
      );
      expect(
        (await repo.listPinnedNotes(
          expectedAccountId: 'user-a',
        )).map((n) => n.id),
        [target.id],
      );

      final today = DateTime(2026, 12, 7);
      final dailyA = await repo.getOrCreateDailyNote(
        localDate: today,
        expectedAccountId: 'user-a',
      );
      final dailyB = await repo.getOrCreateDailyNote(
        localDate: today,
        expectedAccountId: 'user-a',
      );
      expect(dailyB.id, dailyA.id);

      await repo.delete(refreshedSource, expectedAccountId: 'user-a');
      expect(
        (await repo.listTrash(expectedAccountId: 'user-a')).map((n) => n.id),
        [refreshedSource.id],
      );
      await repo.restore(refreshedSource, expectedAccountId: 'user-a');
      expect(await repo.listTrash(expectedAccountId: 'user-a'), isEmpty);

      final imported = await repo.importNotes(
        notes: [
          PreparedNoteImport(
            newId: const Uuid().v4(),
            sourcePath: 'Archive/2026/Imported Page.md',
            title: 'Imported Page',
            markdown: '# Hello',
            duplicateTitle: false,
            folderPath: 'Archive/2026',
          ),
        ],
        projectId: null,
        expectedAccountId: 'user-a',
      );
      expect(imported.single.folderId, isNotNull);
    },
  );

  group('local vault bookmarks', () {
    test(
      'CRUD, identity dedupe, search entries, delete cleanup, and validation',
      () async {
        final repo = LocalNotesVaultRepository(
          resolveAccountId: () => 'user-a',
        );
        final note = await repo.create(
          title: 'Plan',
          markdownContent: '# Plan\n## Intro\nBody',
          expectedAccountId: 'user-a',
        );
        final other = await repo.create(
          title: 'Other',
          markdownContent: 'Body',
          expectedAccountId: 'user-a',
        );

        expect(await repo.listBookmarks(expectedAccountId: 'user-a'), isEmpty);

        final fileBookmark = await repo.setBookmark(
          bookmark: WorkspaceNoteBookmark(
            id: 'b-file',
            type: WorkspaceNoteBookmarkType.file,
            noteId: note.id,
            label: 'Plan',
            createdAt: DateTime.utc(2026, 12, 8, 1),
          ),
          expectedAccountId: 'user-a',
        );
        expect(fileBookmark.createdAt, DateTime.utc(2026, 12, 8, 1));

        final heading = await repo.setBookmark(
          bookmark: WorkspaceNoteBookmark(
            id: 'b-heading',
            type: WorkspaceNoteBookmarkType.heading,
            noteId: note.id,
            fragment: 'intro',
            label: 'Intro',
          ),
          expectedAccountId: 'user-a',
        );
        expect(heading.createdAt, isNotNull);

        // Same identity replaces rather than duplicates.
        await repo.setBookmark(
          bookmark: heading.copyWith(label: 'Introduction'),
          expectedAccountId: 'user-a',
        );
        var bookmarks = await repo.listBookmarks(expectedAccountId: 'user-a');
        expect(bookmarks, hasLength(2));
        expect(
          bookmarks
              .singleWhere((b) => b.type == WorkspaceNoteBookmarkType.heading)
              .label,
          'Introduction',
        );

        final search = await repo.setBookmark(
          bookmark: const WorkspaceNoteBookmark(
            id: 'b-search',
            type: WorkspaceNoteBookmarkType.search,
            searchQuery: 'tag:work file:plan',
            label: 'Work plans',
          ),
          expectedAccountId: 'user-a',
        );
        expect(search.createdAt, isNotNull);

        // Normalized search identity dedupes reordered queries.
        await repo.setBookmark(
          bookmark: const WorkspaceNoteBookmark(
            id: 'b-search-2',
            type: WorkspaceNoteBookmarkType.search,
            searchQuery: 'file:plan tag:work',
            label: 'Renamed search',
          ),
          expectedAccountId: 'user-a',
        );
        bookmarks = await repo.listBookmarks(expectedAccountId: 'user-a');
        expect(
          bookmarks.where((b) => b.type == WorkspaceNoteBookmarkType.search),
          hasLength(1),
        );

        expect(
          () => repo.setBookmark(
            bookmark: WorkspaceNoteBookmark(
              id: 'b-invalid',
              type: WorkspaceNoteBookmarkType.file,
              noteId: note.id,
              fragment: 'intro',
              label: 'Bad',
            ),
            expectedAccountId: 'user-a',
          ),
          throwsArgumentError,
        );
        expect(
          () => repo.setBookmark(
            bookmark: WorkspaceNoteBookmark(
              id: 'b-missing',
              type: WorkspaceNoteBookmarkType.file,
              noteId: 'does-not-exist',
              label: 'Missing',
            ),
            expectedAccountId: 'user-a',
          ),
          throwsStateError,
        );

        await repo.setBookmark(
          bookmark: WorkspaceNoteBookmark(
            id: 'b-other',
            type: WorkspaceNoteBookmarkType.file,
            noteId: other.id,
            label: 'Other',
          ),
          expectedAccountId: 'user-a',
        );
        await repo.removeBookmark(
          bookmarkId: 'b-file',
          expectedAccountId: 'user-a',
        );
        bookmarks = await repo.listBookmarks(expectedAccountId: 'user-a');
        expect(bookmarks.map((b) => b.id), isNot(contains('b-file')));

        // Deleting a note removes only its bookmarks; search entries survive.
        await repo.delete(note, expectedAccountId: 'user-a');
        bookmarks = await repo.listBookmarks(expectedAccountId: 'user-a');
        expect(bookmarks.where((b) => b.noteId == note.id), isEmpty);
        expect(
          bookmarks.where((b) => b.type == WorkspaceNoteBookmarkType.search),
          hasLength(1),
        );
        expect(bookmarks.where((b) => b.noteId == other.id), hasLength(1));
      },
    );

    test(
      'loads legacy vault JSON without bookmarks key and skips bad entries',
      () async {
        final now = DateTime.utc(2026, 12, 7).toIso8601String();
        SharedPreferences.setMockInitialValues({
          'ccs_local_notes_vault_v1_user-a':
              '{"notes":[{"id":"n1","owner_user_id":"user-a","created_by":"user-a",'
              '"project_id":null,"folder_id":null,"daily_note_date":null,'
              '"title":"Legacy","markdown_content":"Body","revision":1,'
              '"created_at":"$now","updated_at":"$now","deleted_at":null}],'
              '"folders":[],"templates":[],"versions":{},"pinnedNoteIds":["n1"],'
              '"bookmarks":[{"id":"bad","type":"nope"},'
              '{"id":"b1","type":"search","searchQuery":"tag:work","label":"Work"}]}',
        });
        final repo = LocalNotesVaultRepository(
          resolveAccountId: () => 'user-a',
        );
        final bookmarks = await repo.listBookmarks(expectedAccountId: 'user-a');
        expect(bookmarks, hasLength(1));
        expect(bookmarks.single.id, 'b1');
        expect(
          (await repo.listPinnedNotes(
            expectedAccountId: 'user-a',
          )).map((n) => n.id),
          ['n1'],
        );
      },
    );

    test('loads vault JSON with no bookmarks key at all', () async {
      SharedPreferences.setMockInitialValues({
        'ccs_local_notes_vault_v1_user-a':
            '{"notes":[],"folders":[],"templates":[],"versions":{},"pinnedNoteIds":[]}',
      });
      final repo = LocalNotesVaultRepository(resolveAccountId: () => 'user-a');
      expect(await repo.listBookmarks(expectedAccountId: 'user-a'), isEmpty);
    });
  });

  test('persists local Notes Canvas boards and CRDT operations', () async {
    final repo = LocalNotesCanvasRepository(
      resolveAccountId: () => localNotesGuestAccountId,
    );
    final boardId = const Uuid().v4();
    final document = NotesCanvasDocument.fromState(
      boardId,
      NotesCanvasBoardState.empty(),
    );
    final created = await repo.createBoard(
      boardId: boardId,
      title: 'Local Idea Board',
      projectId: null,
      document: document,
      expectedAccountId: localNotesGuestAccountId,
    );
    expect(created.title, 'Local Idea Board');

    final cardOps = document.createTextCard(
      replicaId: localNotesGuestAccountId,
      card: NotesCanvasTextCard(
        id: const Uuid().v4(),
        x: 40,
        y: 60,
        width: 240,
        height: 160,
        markdown: 'Local card',
      ),
    );
    var seq = 0;
    for (final cardOp in cardOps) {
      seq = await repo.appendOperation(
        boardId: boardId,
        operation: cardOp,
        expectedAccountId: localNotesGuestAccountId,
      );
    }
    expect(seq, cardOps.length);
    final boards = await repo.listBoards(
      projectId: null,
      expectedAccountId: localNotesGuestAccountId,
    );
    expect(boards.single.state.cards, hasLength(1));
  });

  testWidgets(
    'NotesWorkspaceScreen uses local vault empty state without music icon or offline lock button',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 840);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(child: testApp(const NotesWorkspaceScreen())),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(shadcn.LucideIcons.music), findsNothing);
      expect(find.byIcon(shadcn.LucideIcons.fileText), findsWidgets);
      expect(find.byTooltip('Set up or unlock offline Notes'), findsNothing);
      expect(find.byTooltip('Back to Canvas'), findsOneWidget);
      expect(find.text('New note'), findsOneWidget);
      expect(find.text('Daily note'), findsOneWidget);
    },
  );

  testWidgets('NotesTrashScreen navigates back to Notes or Canvas main page', (
    tester,
  ) async {
    final router = GoRouter(
      initialLocation: '/notes/trash',
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(body: Text('Canvas Home')),
        ),
        GoRoute(
          path: '/notes',
          builder: (_, _) => const NotesWorkspaceScreen(),
        ),
        GoRoute(
          path: '/notes/trash',
          builder: (_, _) => const NotesTrashScreen(),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp.router(
          theme: AppTheme.darkTheme,
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byTooltip('Back to Notes'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('notes-trash-canvas-action')));
    await tester.pumpAndSettle();
    expect(find.text('Canvas Home'), findsOneWidget);
  });

  test(
    'LocalNotesVaultRepository permanently deletes trashed notes and empties trash',
    () async {
      SharedPreferences.setMockInitialValues({});
      final repo = LocalNotesVaultRepository(resolveAccountId: () => 'user-a');
      final first = await repo.create(
        title: 'First',
        markdownContent: 'One',
        expectedAccountId: 'user-a',
      );
      final second = await repo.create(
        title: 'Second',
        markdownContent: 'Two',
        expectedAccountId: 'user-a',
      );
      final third = await repo.create(
        title: 'Third',
        markdownContent: 'Three',
        expectedAccountId: 'user-a',
      );

      final trashedFirst = await repo.delete(
        first,
        expectedAccountId: 'user-a',
      );
      final trashedSecond = await repo.delete(
        second,
        expectedAccountId: 'user-a',
      );
      final trashedThird = await repo.delete(
        third,
        expectedAccountId: 'user-a',
      );

      await repo.deletePermanently(trashedFirst, expectedAccountId: 'user-a');
      var trash = await repo.listTrash(expectedAccountId: 'user-a');
      expect(
        trash.map((n) => n.id),
        unorderedEquals([trashedSecond.id, trashedThird.id]),
      );

      final emptied = await repo.emptyTrash(expectedAccountId: 'user-a');
      expect(emptied, 2);
      trash = await repo.listTrash(expectedAccountId: 'user-a');
      expect(trash, isEmpty);
    },
  );
}
