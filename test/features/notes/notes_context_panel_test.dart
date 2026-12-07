import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/features/notes/domain/workspace_note.dart';
import 'package:varian/features/notes/domain/workspace_notes_index.dart';
import 'package:varian/features/notes/presentation/notes_context_panel.dart';

void main() {
  final target = WorkspaceNote(
    id: 'target',
    ownerUserId: 'owner',
    title: 'Target note',
    markdownContent: '''
---
tags: [research, canvas]
status: Draft
---
# Main idea
## Details
''',
    createdAt: DateTime.utc(2026),
    updatedAt: DateTime.utc(2026),
  );
  final source = WorkspaceNote(
    id: 'source',
    ownerUserId: 'owner',
    title: 'Source note',
    markdownContent: '[[Target note]]',
    createdAt: DateTime.utc(2026),
    updatedAt: DateTime.utc(2026),
  );

  testWidgets('renders compact sections and opens a backlink', (tester) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    WorkspaceNote? opened;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: Scaffold(
          body: SizedBox(
            width: 320,
            height: 480,
            child: NotesContextPanel(
              note: target,
              index: WorkspaceNotesIndex([target, source]),
              onOpen: (note) => opened = note,
            ),
          ),
        ),
      ),
    );

    expect(find.text('Backlinks (1)'), findsOneWidget);
    expect(find.text('Source note'), findsOneWidget);
    expect(find.text('Tags'), findsOneWidget);
    expect(find.text('Properties'), findsOneWidget);
    expect(find.text('Outline'), findsOneWidget);
    expect(find.byType(UiSectionHeader), findsNWidgets(4));
    expect(find.byType(UiBadge), findsNWidgets(2));

    await tester.ensureVisible(find.text('Source note'));
    await tester.tap(find.text('Source note'));
    expect(opened?.id, source.id);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reflows note metadata at 200% text scale', (tester) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: MediaQuery(
          data: MediaQueryData.fromView(
            tester.view,
          ).copyWith(textScaler: const TextScaler.linear(2)),
          child: Scaffold(
            body: SizedBox(
              width: 320,
              height: 480,
              child: NotesContextPanel(
                note: target,
                index: WorkspaceNotesIndex([target, source]),
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.text('Target note'), findsNothing);
    expect(find.text('status'), findsOneWidget);
    expect(find.text('Draft'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
