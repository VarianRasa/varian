import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:varian/app/widgets/forui_primitives.dart';
import 'package:varian/features/export/export_presets.dart';
import 'package:varian/features/export/presentation/export_center_dialog.dart';

import '../../test_app.dart';

void main() {
  testWidgets('renders initial target and delegates changed choices', (
    tester,
  ) async {
    ExportTarget? target;
    ExportPreset? preset;

    await tester.pumpWidget(
      testForuiApp(
        _DialogLauncher(
          dialog: ExportCenterDialog(
            initialPreset: ExportPresetRegistry.json,
            initialTarget: ExportTarget.selection,
            hasSelection: true,
            hasSelectedFrame: true,
            onExport: (selectedTarget, selectedPreset) async {
              target = selectedTarget;
              preset = selectedPreset;
              return ExportSaveOutcome.saved;
            },
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open export center'));
    await tester.pumpAndSettle();

    expect(find.text('EXPORT CENTER'), findsOneWidget);
    expect(find.text('Export JSON'), findsOneWidget);
    final radios = tester.widgetList<FRadio>(find.byType(FRadio)).toList();
    expect(radios[1].value, isTrue);

    await tester.tap(find.bySemanticsLabel('Current canvas').first);
    await tester.tap(find.text('Export JSON'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Export SVG Vector'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Save export'));
    await tester.pumpAndSettle();

    expect(target, ExportTarget.currentCanvas);
    expect(preset, same(ExportPresetRegistry.svg));
  });

  testWidgets('does not allow unavailable targets', (tester) async {
    ExportTarget? target;

    await tester.pumpWidget(
      testForuiApp(
        _DialogLauncher(
          dialog: ExportCenterDialog(
            onExport: (selectedTarget, _) async {
              target = selectedTarget;
              return ExportSaveOutcome.saved;
            },
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open export center'));
    await tester.pumpAndSettle();

    final radios = tester.widgetList<FRadio>(find.byType(FRadio)).toList();
    expect(radios[1].enabled, isFalse);
    expect(radios[2].enabled, isFalse);

    await tester.tap(find.bySemanticsLabel('Selection').first);
    await tester.tap(find.bySemanticsLabel('Selected frame').first);
    await tester.tap(find.bySemanticsLabel('Save export'));
    await tester.pumpAndSettle();

    expect(target, ExportTarget.currentCanvas);
  });

  testWidgets('shows loading state and closes with the save outcome', (
    tester,
  ) async {
    final saveCompleter = Completer<ExportSaveOutcome>();
    var calls = 0;

    await tester.pumpWidget(
      testForuiApp(
        _DialogLauncher(
          dialog: ExportCenterDialog(
            onExport: (_, _) {
              calls++;
              return saveCompleter.future;
            },
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open export center'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Save export'));
    await tester.pump();

    expect(calls, 1);
    expect(find.text('Saving...'), findsOneWidget);
    expect(find.bySemanticsLabel('Saving export'), findsWidgets);

    saveCompleter.complete(ExportSaveOutcome.saved);
    await tester.pumpAndSettle();
    expect(find.byType(FDialog), findsNothing);
  });

  testWidgets('catches export failures and keeps the dialog open', (
    tester,
  ) async {
    await tester.pumpWidget(
      testForuiApp(
        _DialogLauncher(
          dialog: ExportCenterDialog(
            onExport: (_, _) async {
              throw StateError('save failed');
            },
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open export center'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Save export'));
    await tester.pumpAndSettle();

    expect(find.byType(FDialog), findsOneWidget);
    expect(find.text('Export failed. Please try again.'), findsOneWidget);
    expect(find.bySemanticsLabel('Save export'), findsOneWidget);
  });
}

class _DialogLauncher extends StatelessWidget {
  final ExportCenterDialog dialog;

  const _DialogLauncher({required this.dialog});

  @override
  Widget build(BuildContext context) => UiButton(
    onPressed: () => showUiDialog<ExportSaveOutcome>(
      context: context,
      builder: (_) => dialog,
    ),
    child: const Text('Open export center'),
  );
}
