import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/document.dart';
import 'package:varian/features/export/export_presets.dart';
import 'package:varian/features/history/presentation/recovery_browser.dart';
import 'package:varian/features/history/snapshot_manager.dart';
import '../test_app.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('export preset registry resolves stable IDs and all capabilities', () {
    expect(
      ExportPresetRegistry.lookup(' SVG '),
      same(ExportPresetRegistry.svg),
    );
    expect(
      ExportPresetRegistry.lookup('text'),
      same(ExportPresetRegistry.plainText),
    );
    expect(ExportPresetRegistry.lookup('unknown'), isNull);
    expect(
      ExportPresetRegistry.byFormat(ExportPresetFormat.pdf),
      same(ExportPresetRegistry.pdf),
    );
    expect(
      ExportPresetRegistry.all.map((preset) => preset.id),
      containsAll(<String>['json', 'svg', 'png', 'markdown', 'text', 'pdf']),
    );
  });

  testWidgets('recovery browser renders loading and empty states', (
    tester,
  ) async {
    Widget wrap(Widget child) => testForuiApp(child);

    await tester.pumpWidget(
      wrap(const RecoveryBrowser(versions: AsyncValue.loading())),
    );
    expect(find.text('Loading recovery history'), findsOneWidget);
    expect(find.byType(FCircularProgress), findsOneWidget);

    await tester.pumpWidget(
      wrap(const RecoveryBrowser(versions: AsyncValue.data([]))),
    );
    expect(find.text('No saved versions'), findsOneWidget);
  });

  testWidgets('recovery browser delegates restore and delete records', (
    tester,
  ) async {
    final snapshot = DocumentSnapshotRecord(
      id: 'snapshot-1',
      description: 'Before import',
      timestamp: DateTime(2026, 8, 26, 9, 30),
      document: CanvasDocument(
        projectId: 'project-1',
        updatedAt: DateTime(2026, 8, 26),
      ),
    );
    DocumentSnapshotRecord? restored;
    DocumentSnapshotRecord? deleted;

    await tester.pumpWidget(
      testForuiApp(
        RecoveryBrowser(
          versions: AsyncValue.data([snapshot]),
          onRestore: (value) => restored = value,
          onDelete: (value) => deleted = value,
        ),
      ),
    );

    expect(find.text('Before import'), findsOneWidget);
    expect(find.text('1/20 saved'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Restore Before import'));
    await tester.tap(find.bySemanticsLabel('Delete Before import'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(restored, same(snapshot));
    expect(deleted, same(snapshot));
  });
}
