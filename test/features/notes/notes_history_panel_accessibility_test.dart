import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/features/notes/domain/workspace_note_version.dart';
import 'package:varian/features/notes/presentation/notes_history_panel.dart';

import '../../test_app.dart';

void main() {
  testWidgets('long revision titles remain readable at 200% text scale', (
    tester,
  ) async {
    const title =
        'A detailed version title that needs more room in the history panel';
    final version = WorkspaceNoteVersion(
      id: 'version-1',
      noteId: 'note-1',
      revision: 3,
      title: title,
      markdownContent: '# Preserved note content',
      actorId: null,
      createdAt: DateTime.utc(2026, 11, 26),
    );
    await tester.pumpWidget(
      testApp(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(360, 640),
            devicePixelRatio: 1,
            textScaler: TextScaler.linear(2),
          ),
          child: SizedBox(
            width: 360,
            child: NotesHistoryPanel(
              versions: [version],
              loading: false,
              onRestore: (_) async => true,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    const fullTitle = 'Revision 3: $title';
    expect(find.byTooltip(fullTitle), findsOneWidget);
    expect(find.text(fullTitle), findsOneWidget);
    expect(tester.getSize(find.text(fullTitle)).height, greaterThan(24));
    expect(tester.takeException(), isNull);
  });
}
