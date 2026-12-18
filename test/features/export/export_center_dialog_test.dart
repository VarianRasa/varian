import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/document.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/domain/canvas_precision.dart';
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
      ProviderScope(
        child: testApp(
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
      ),
    );

    await tester.tap(find.text('Open export center'));
    await tester.pumpAndSettle();

    expect(find.text('EXPORT CENTER'), findsOneWidget);
    expect(find.text('Export JSON'), findsOneWidget);
    final radios = tester
        .widgetList<UiRadioChoice>(find.byType(UiRadioChoice))
        .toList();
    expect(radios[1].value, isTrue);

    await tester.tap(find.bySemanticsLabel('Current canvas').first);
    final formatSelector = find.byType(UiSelect<String>);
    await tester.ensureVisible(formatSelector);
    await tester.tap(formatSelector);
    await tester.pumpAndSettle();
    final svgOption = find.text('Export SVG Vector').last;
    await tester.ensureVisible(svgOption);
    await tester.tap(svgOption);
    await tester.pumpAndSettle();
    expect(find.text('Export SVG Vector'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Save export'));
    await tester.pumpAndSettle();

    expect(target, ExportTarget.currentCanvas);
    expect(preset, same(ExportPresetRegistry.svg));
  });

  testWidgets('does not allow unavailable targets', (tester) async {
    ExportTarget? target;

    await tester.pumpWidget(
      ProviderScope(
        child: testApp(
          _DialogLauncher(
            dialog: ExportCenterDialog(
              onExport: (selectedTarget, _) async {
                target = selectedTarget;
                return ExportSaveOutcome.saved;
              },
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open export center'));
    await tester.pumpAndSettle();

    final radios = tester
        .widgetList<UiRadioChoice>(find.byType(UiRadioChoice))
        .toList();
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
      ProviderScope(
        child: testApp(
          _DialogLauncher(
            dialog: ExportCenterDialog(
              onExport: (_, _) {
                calls++;
                return saveCompleter.future;
              },
            ),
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
    // .last on an empty finder throws during mismatch description;
    // assert via byType without .last.
    expect(find.byType(UiDialog), findsNothing);
  });

  testWidgets('catches export failures and keeps the dialog open', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        child: testApp(
          _DialogLauncher(
            dialog: ExportCenterDialog(
              onExport: (_, _) async {
                throw StateError('save failed');
              },
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open export center'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Save export'));
    await tester.pumpAndSettle();

    expect(find.byType(UiDialog).last, findsOneWidget);
    expect(find.text('Export failed. Please try again.'), findsOneWidget);
    expect(find.bySemanticsLabel('Save export'), findsOneWidget);
  });
  testWidgets('export dialog stays within compact viewport bounds', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        child: testApp(
          _DialogLauncher(
            dialog: ExportCenterDialog(
              onExport: (_, _) async => ExportSaveOutcome.canceled,
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open export center'));
    await tester.pumpAndSettle();

    final dialogRect = tester.getRect(find.byType(UiDialog).last);
    expect(dialogRect.left, greaterThanOrEqualTo(0));
    expect(dialogRect.right, lessThanOrEqualTo(320));
    expect(dialogRect.top, greaterThanOrEqualTo(0));
    expect(dialogRect.bottom, lessThanOrEqualTo(480));
    final saveAction = find.bySemanticsLabel('Save export');
    await tester.ensureVisible(saveAction);
    final saveRect = tester.getRect(saveAction);
    expect(saveRect.left, greaterThanOrEqualTo(dialogRect.left));
    expect(saveRect.right, lessThanOrEqualTo(dialogRect.right));
    expect(saveRect.bottom, lessThanOrEqualTo(dialogRect.bottom));
    expect(tester.takeException(), isNull);
  });
  testWidgets('export actions remain available on a compact viewport', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        child: testApp(
          _DialogLauncher(
            dialog: ExportCenterDialog(
              hasSelection: true,
              onExport: (_, _) async => ExportSaveOutcome.saved,
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open export center'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.bySemanticsLabel('Save export'));
    expect(find.bySemanticsLabel('Cancel export'), findsOneWidget);
    expect(find.bySemanticsLabel('Save export'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'shows live print preview, applies size/position templates, customizes region, and passes active canvas features',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      CanvasExportOptions? capturedOptions;
      ExportPreset? capturedPreset;

      final doc = CanvasDocument(
        projectId: 'p1',
        canvasId: 'c1',
        updatedAt: DateTime(2026),
        nodes: [
          CanvasNode(
            id: 'box-1',
            type: NodeType.rectangle,
            x: 100,
            y: 120,
            width: 300,
            height: 200,
            payload: ShapePayload(label: 'Preview Card'),
          ),
        ],
        edges: const [],
      );

      await tester.pumpWidget(
        ProviderScope(
          child: testApp(
            _DialogLauncher(
              dialog: ExportCenterDialog(
                previewDocument: doc,
                precision: const CanvasPrecisionState(
                  gridVisible: true,
                  gridPreset: CanvasGridPreset.lines,
                  gridSpacing: 24,
                  rulersVisible: true,
                ),
                onExport: (_, _) async => ExportSaveOutcome.saved,
                onExportConfigured: (options, preset) async {
                  capturedOptions = options;
                  capturedPreset = preset;
                  return ExportSaveOutcome.saved;
                },
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open export center'));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('export-preview-surface')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('export-preview-crop-box')),
        findsOneWidget,
      );
      expect(find.text('Grid (Lines · 24 px)'), findsOneWidget);

      // Select A4 Landscape size template.
      final sizeSelect = find.byKey(
        const ValueKey('export-size-template-select'),
      );
      await tester.ensureVisible(sizeSelect);
      await tester.tap(sizeSelect);
      await tester.pumpAndSettle();
      await tester.tap(find.text('A4 Landscape (297 × 210 mm)').last);
      await tester.pumpAndSettle();

      // Select Canvas origin (0, 0) position preset.
      final posSelect = find.byKey(
        const ValueKey('export-position-template-select'),
      );
      await tester.ensureVisible(posSelect);
      await tester.tap(posSelect);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Canvas origin (0, 0)').last);
      await tester.pumpAndSettle();

      // Customize scale to 2x and toggle off background for transparency.
      final scale2x = find.byKey(const ValueKey('export-scale-2.0'));
      await tester.ensureVisible(scale2x);
      await tester.tap(scale2x);
      await tester.pumpAndSettle();

      final bgSwitch = find.byKey(
        const ValueKey('export-include-background-switch'),
      );
      await tester.ensureVisible(bgSwitch);
      await tester.tap(bgSwitch);
      await tester.pumpAndSettle();

      await tester.tap(find.bySemanticsLabel('Save export'));
      await tester.pumpAndSettle();

      expect(capturedPreset, same(ExportPresetRegistry.png));
      expect(capturedOptions, isNotNull);
      expect(capturedOptions!.region, const Rect.fromLTWH(0, 0, 1123, 794));
      expect(capturedOptions!.scale, 2.0);
      expect(capturedOptions!.includeGrid, isTrue);
      expect(capturedOptions!.includeRulers, isTrue);
      expect(capturedOptions!.includeBackground, isFalse);
      expect(tester.takeException(), isNull);
    },
  );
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
