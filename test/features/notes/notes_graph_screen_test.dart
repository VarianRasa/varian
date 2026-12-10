import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/features/notes/presentation/notes_graph_screen.dart';
import 'package:varian/features/notes/state/workspace_notes_provider.dart';

import '../../test_app.dart';

void main() {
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
}

class _TestWorkspaceNotesNotifier extends WorkspaceNotesNotifier {
  _TestWorkspaceNotesNotifier(WorkspaceNotesState initialState)
    : super(null, null) {
    state = initialState;
  }

  int reloadCount = 0;

  @override
  Future<void> load() async {
    reloadCount++;
    state = state.copyWith(loading: false, clearError: true);
  }
}
