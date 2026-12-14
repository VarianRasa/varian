import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/app/theme.dart';
import 'package:go_router/go_router.dart';
import 'package:varian/features/notes/domain/workspace_note.dart';
import 'package:varian/features/notes/presentation/notes_trash_screen.dart';
import 'package:varian/features/notes/state/workspace_notes_provider.dart';

class _TrashNotes extends WorkspaceNotesNotifier {
  _TrashNotes(WorkspaceNotesState initial) : super(null, null) {
    state = initial;
  }
  int loads = 0;
  bool restoreResult = true;
  bool permanentDeleteResult = true;
  bool emptyTrashResult = true;
  final List<String> permanentlyDeletedIds = [];
  int emptyTrashCalls = 0;
  @override
  Future<void> loadTrash() async {
    loads++;
  }

  @override
  Future<bool> restoreNote(WorkspaceNote note) async {
    if (!restoreResult) return false;
    state = state.copyWith(
      trashNotes: [],
      notes: [note.copyWith(clearDeletedAt: true)],
    );
    return true;
  }

  @override
  Future<bool> permanentlyDeleteNote(WorkspaceNote note) async {
    if (!permanentDeleteResult) return false;
    permanentlyDeletedIds.add(note.id);
    state = state.copyWith(
      trashNotes: state.trashNotes
          .where((item) => item.id != note.id)
          .toList(growable: false),
    );
    return true;
  }

  @override
  Future<bool> emptyTrash() async {
    if (!emptyTrashResult) return false;
    emptyTrashCalls++;
    state = state.copyWith(trashNotes: const []);
    return true;
  }
}

WorkspaceNote _deleted() => WorkspaceNote(
  id: 'n1',
  ownerUserId: 'u1',
  title: 'Deleted note',
  markdownContent: 'private body',
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
  revision: 4,
  deletedAt: DateTime.utc(2026, 1, 2),
);

void main() {
  testWidgets('renders loading, empty, and error retry states', (tester) async {
    final loading = _TrashNotes(
      const WorkspaceNotesState(accountId: 'u1', trashLoading: true),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [workspaceNotesProvider.overrideWith((ref) => loading)],
        child: MaterialApp(theme: AppTheme.darkTheme, home: NotesTrashScreen()),
      ),
    );
    expect(find.byType(CircularProgressIndicator), findsWidgets);
    final empty = _TrashNotes(const WorkspaceNotesState(accountId: 'u1'));
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [workspaceNotesProvider.overrideWith((ref) => empty)],
        child: MaterialApp(theme: AppTheme.darkTheme, home: NotesTrashScreen()),
      ),
    );
    await tester.pump();
    expect(find.text('Trash is empty.'), findsOneWidget);
    final failed = _TrashNotes(
      const WorkspaceNotesState(accountId: 'u1', trashError: 'failed'),
    );
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [workspaceNotesProvider.overrideWith((ref) => failed)],
        child: MaterialApp(theme: AppTheme.darkTheme, home: NotesTrashScreen()),
      ),
    );
    expect(find.text('Could not load Trash.'), findsOneWidget);
    final automaticLoadCount = failed.loads;
    await tester.tap(find.text('Retry'));
    expect(failed.loads, automaticLoadCount + 1);
  });

  testWidgets('restores a note and navigates back to active Library', (
    tester,
  ) async {
    final notifier = _TrashNotes(
      WorkspaceNotesState(accountId: 'u1', trashNotes: [_deleted()]),
    );
    final router = GoRouter(
      initialLocation: '/notes/trash',
      routes: [
        GoRoute(
          path: '/notes/trash',
          builder: (_, _) => const NotesTrashScreen(),
        ),
        GoRoute(
          path: '/notes',
          builder: (_, _) => const Text('Active Library'),
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [workspaceNotesProvider.overrideWith((ref) => notifier)],
        child: MaterialApp.router(
          theme: AppTheme.darkTheme,
          routerConfig: router,
        ),
      ),
    );
    await tester.tap(find.text('Restore'));
    await tester.pumpAndSettle();
    expect(find.text('Active Library'), findsOneWidget);
    expect(router.routeInformationProvider.value.uri.path, '/notes');
    router.dispose();
  });

  testWidgets('permanently deletes a single trashed note after confirmation', (
    tester,
  ) async {
    final notifier = _TrashNotes(
      WorkspaceNotesState(
        accountId: 'u1',
        trashNotes: [
          _deleted(),
          _deleted().copyWith(title: 'Second'),
        ],
      ),
    );
    // Keep distinct IDs.
    final second = WorkspaceNote(
      id: 'n2',
      ownerUserId: 'u1',
      title: 'Second trashed',
      markdownContent: 'body 2',
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
      deletedAt: DateTime.utc(2026, 1, 3),
    );
    notifier.state = WorkspaceNotesState(
      accountId: 'u1',
      trashNotes: [_deleted(), second],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [workspaceNotesProvider.overrideWith((ref) => notifier)],
        child: MaterialApp(theme: AppTheme.darkTheme, home: NotesTrashScreen()),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('delete-permanently-note-n1')));
    await tester.pumpAndSettle();
    expect(find.text('Delete permanently?'), findsOneWidget);

    await tester.tap(find.text('Delete permanently').last);
    await tester.pumpAndSettle();

    expect(notifier.permanentlyDeletedIds, ['n1']);
    expect(find.text('Deleted note'), findsNothing);
    expect(find.text('Second trashed'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('empties all trashed notes after confirmation', (tester) async {
    final notifier = _TrashNotes(
      WorkspaceNotesState(accountId: 'u1', trashNotes: [_deleted()]),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [workspaceNotesProvider.overrideWith((ref) => notifier)],
        child: MaterialApp(theme: AppTheme.darkTheme, home: NotesTrashScreen()),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('notes-trash-empty-action')));
    await tester.pumpAndSettle();
    expect(find.text('Empty Trash?'), findsOneWidget);
    await tester.tap(find.text('Empty Trash').last);
    await tester.pumpAndSettle();

    expect(notifier.emptyTrashCalls, 1);
    expect(find.text('Trash is empty.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
