import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/features/notes/data/notes_import_service.dart';
import 'package:varian/features/notes/domain/workspace_note.dart';
import 'package:varian/features/notes/presentation/notes_import_dialog.dart';

void main() {
  testWidgets('cancel does not call the import operation', (tester) async {
    var importCalls = 0;
    final preview = NotesImportPreview(
      notes: [
        const PreparedNoteImport(
          newId: 'new-note',
          sourcePath: 'folder/note.md',
          title: 'Imported note',
          markdown: '# Exact content\n',
          duplicateTitle: false,
          folderPath: 'folder',
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showDialog<void>(
              context: context,
              builder: (_) => NotesImportDialog(
                preview: preview,
                projectId: null,
                onImport: (_, _) async {
                  importCalls++;
                  return <WorkspaceNote>[];
                },
                onImported: (_) async {},
              ),
            ),
            child: const Text('Open import'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open import'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(importCalls, 0);
    expect(find.byType(NotesImportDialog), findsNothing);
  });

  testWidgets('requires collision choice before calling import', (
    tester,
  ) async {
    var importCalls = 0;
    final preview = NotesImportPreview(
      notes: [
        const PreparedNoteImport(
          newId: 'duplicate-note',
          sourcePath: 'note.md',
          title: 'Existing title',
          markdown: 'content',
          duplicateTitle: true,
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showDialog<void>(
              context: context,
              builder: (_) => NotesImportDialog(
                preview: preview,
                projectId: null,
                onImport: (_, _) async {
                  importCalls++;
                  return <WorkspaceNote>[];
                },
                onImported: (_) async {},
              ),
            ),
            child: const Text('Open import'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open import'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Import'));
    await tester.pumpAndSettle();

    expect(importCalls, 0);
    expect(
      find.text('Choose a new title or skip every duplicate-title note.'),
      findsOneWidget,
    );
  });

  testWidgets('import dialog keeps its footer reachable at 2x text scale', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final preview = NotesImportPreview(
      notes: [
        const PreparedNoteImport(
          newId: 'long-source-note',
          sourcePath:
              'Creative workspace/2026/Concept explorations/Board reviews/notes/long-imported-note.md',
          title:
              'A long imported note title that already exists in this workspace',
          markdown: '# Preserved source content\n',
          duplicateTitle: true,
          folderPath:
              'Creative workspace/2026/Concept explorations/Board reviews',
        ),
        for (var index = 1; index <= 5; index++)
          PreparedNoteImport(
            newId: 'imported-note-$index',
            sourcePath: 'notes/Imported entry $index.md',
            title: 'Imported entry $index',
            markdown: 'Content $index',
            duplicateTitle: false,
          ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showDialog<void>(
              context: context,
              builder: (_) => NotesImportDialog(
                preview: preview,
                projectId: null,
                onImport: (_, _) async => <WorkspaceNote>[],
                onImported: (_) async {},
              ),
            ),
            child: const Text('Open import'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open import'));
    await tester.pumpAndSettle();

    final dialogBounds = tester.getRect(find.byType(UiDialog));
    expect(dialogBounds.left, greaterThanOrEqualTo(0));
    expect(dialogBounds.top, greaterThanOrEqualTo(0));
    expect(dialogBounds.right, lessThanOrEqualTo(320));
    expect(dialogBounds.bottom, lessThanOrEqualTo(480));
    expect(
      find.textContaining(
        'A long imported note title that already exists in this workspace',
      ),
      findsOneWidget,
    );

    await tester.dragUntilVisible(
      find.text('Imported entry 5'),
      find.byType(ListView),
      const Offset(0, -160),
    );
    expect(find.text('Imported entry 5'), findsOneWidget);
    for (final action in [find.text('Cancel'), find.text('Import')]) {
      final bounds = tester.getRect(action);
      expect(bounds.left, greaterThanOrEqualTo(dialogBounds.left));
      expect(bounds.right, lessThanOrEqualTo(dialogBounds.right));
      expect(bounds.bottom, lessThanOrEqualTo(dialogBounds.bottom));
    }
    expect(tester.takeException(), isNull);
  });
}
