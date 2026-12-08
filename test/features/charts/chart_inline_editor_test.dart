import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_services.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_surface.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_toolbar_editor_dock.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/tool_provider.dart';
import 'package:varian/features/charts/presentation/chart_inline_editor.dart';
import 'package:varian/features/charts/presentation/chart_node_widget.dart';
import 'package:varian/features/charts/presentation/chart_theme_colors.dart';

import '../../test_app.dart';

void main() {
  testWidgets('all 6 chart types support drag-to-size creation on canvas', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    for (final chartType in ChartType.values) {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: testApp(
            const CanvasEditorSurface(
              projectId: 'chart-drag-size-test',
              services: CanvasEditorServices.embedded,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      container.read(activeChartTypeProvider.notifier).state = chartType;
      container.read(activeToolProvider.notifier).setTool(CanvasTool.chart);
      await tester.pump();

      final surface = tester.getRect(
        find.byKey(const ValueKey('canvas-pointer-surface')),
      );
      final gesture = await tester.startGesture(
        surface.topLeft + const Offset(180, 140),
        kind: PointerDeviceKind.mouse,
      );
      await gesture.moveBy(const Offset(8, 8));
      await tester.pump();
      await gesture.moveBy(const Offset(412, 282));
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();

      final nodes = container.read(documentNodesProvider);
      expect(nodes, hasLength(1), reason: chartType.name);
      final node = nodes.single;
      expect(node.type, NodeType.chart);
      expect(node.width, closeTo(420, 12));
      expect(node.height, closeTo(290, 12));
      expect((node.payload as ChartPayload).chartType, chartType);
      expect(container.read(activeToolProvider), CanvasTool.select);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets(
    'double-clicking a chart card opens inline editor without docked widget panel',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: testApp(
            const CanvasEditorSurface(
              projectId: 'chart-inline-open-test',
              services: CanvasEditorServices.embedded,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final node = CanvasNode(
        id: 'chart-inline-1',
        type: NodeType.chart,
        x: 160,
        y: 120,
        width: 380,
        height: 280,
        payload: ChartPayload(
          title: 'Revenue Growth',
          chartType: ChartType.bar,
          categories: const ['Q1', 'Q2'],
          series: [
            ChartSeries(name: 'Revenue', values: const [12, 18]),
          ],
        ),
      );
      container.read(documentNodesProvider.notifier).addNode(node);
      await tester.pumpAndSettle();

      final nodeRect = tester.getRect(
        find.byKey(const ValueKey('canvas-node-layer-chart-inline-1')),
      );
      final t1 = await tester.startGesture(nodeRect.center);
      await t1.up();
      await tester.pump(const Duration(milliseconds: 50));
      final t2 = await tester.startGesture(nodeRect.center);
      await t2.up();
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('chart-inline-editor-chart-inline-1')),
        findsOneWidget,
      );
      final dock = tester.widget<CanvasToolbarEditorDock>(
        find.byType(CanvasToolbarEditorDock),
      );
      expect(dock.entry, isNull);

      await tester.enterText(
        find.byKey(const ValueKey('chart-inline-value-0-0')),
        '42',
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('chart-inline-save')));
      await tester.pumpAndSettle();

      final saved =
          container.read(documentNodesProvider).single.payload as ChartPayload;
      expect(saved.series.single.values.first, 42);
      expect(
        find.byKey(const ValueKey('chart-inline-editor-chart-inline-1')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'ChartNodeWidget and ChartInlineEditor align with theme palettes in Light and Dark modes',
    (tester) async {
      for (final (palette, brightness) in [
        (AppColorTheme.slate, Brightness.light),
        (AppColorTheme.rose, Brightness.dark),
      ]) {
        final theme = AppTheme.themeForPalette(palette, brightness: brightness);
        await tester.pumpWidget(
          testApp(
            Column(
              children: [
                SizedBox(
                  width: 320,
                  height: 220,
                  child: ChartNodeWidget(
                    key: const ValueKey('chart-preview-probe'),
                    payload: ChartPayload(
                      title: 'Theme Preview',
                      chartType: ChartType.line,
                    ),
                  ),
                ),
                SizedBox(
                  width: 340,
                  height: 300,
                  child: ChartInlineEditor(
                    key: const ValueKey('chart-editor-probe'),
                    payload: ChartPayload(
                      title: 'Theme Inline',
                      chartType: ChartType.line,
                    ),
                    onSave: (_) {},
                    onCancel: () {},
                  ),
                ),
              ],
            ),
            colorTheme: palette,
            materialTheme: theme,
          ),
        );
        await tester.pumpAndSettle();

        final ctx = tester.element(
          find.byKey(const ValueKey('chart-preview-probe')),
        );
        final tokens = AppTokens.of(ctx);
        final resolvedPalette = chartPaletteForContext(ctx);
        expect(resolvedPalette, hasLength(6));

        final previewSurface = tester.widget<UiSurface>(
          find
              .descendant(
                of: find.byKey(const ValueKey('chart-preview-probe')),
                matching: find.byType(UiSurface),
              )
              .first,
        );
        final editorSurface = tester.widget<UiSurface>(
          find
              .descendant(
                of: find.byKey(const ValueKey('chart-editor-probe')),
                matching: find.byType(UiSurface),
              )
              .first,
        );
        expect(previewSurface.color, tokens.panel);
        expect(editorSurface.color, tokens.panel);
        expect(tester.takeException(), isNull);
      }
    },
  );
}
