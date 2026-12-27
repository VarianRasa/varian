import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/domain/models/drawing_payload.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/vector_path_payload.dart';
import 'package:varian/features/canvas/domain/draw_shape_recognizer.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_services.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_surface.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_right_style_panel.dart';
import 'package:varian/features/canvas/presentation/widgets/object_context_toolbar.dart';
import 'package:varian/features/canvas/presentation/widgets/toolbar.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/selection_provider.dart';
import 'package:varian/features/canvas/state/tool_provider.dart';
import 'package:varian/features/canvas/state/workspace_studio_provider.dart';

import '../../test_app.dart';
import 'select_workspace_studio.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('DrawShapeRecognizer', () {
    test('snaps straight hand-drawn stroke to NodeType.line', () {
      final points = [
        for (var i = 0; i <= 12; i++) Offset(100.0 + i * 15.0, 200.0 + i * 3.0),
      ];
      final node = DrawShapeRecognizer.recognize(
        points,
        strokeColor: const Color(0xFF2563EB),
        strokeWidth: 4.0,
      );
      expect(node, isNotNull);
      expect(node!.type, NodeType.line);
      final shape = node.payload as ShapePayload;
      expect(shape.strokeWidth, 4.0);
      expect(shape.endMarker, LineMarker.none);
    });

    test('snaps circular loop to NodeType.ellipse', () {
      const cx = 300.0;
      const cy = 240.0;
      const r = 64.0;
      final points = [
        for (var i = 0; i <= 32; i++)
          Offset(
            cx + r * math.cos(i * 2 * math.pi / 32),
            cy + r * math.sin(i * 2 * math.pi / 32),
          ),
      ];
      final node = DrawShapeRecognizer.recognize(
        points,
        strokeColor: const Color(0xFF10B981),
        strokeWidth: 3.0,
      );
      expect(node, isNotNull);
      expect(node!.type, NodeType.ellipse);
      final shape = node.payload as ShapePayload;
      expect(shape.fill, Colors.transparent);
      expect(shape.strokeWidth, 3.0);
    });

    test('snaps rectangular loop to NodeType.rectangle', () {
      final points = <Offset>[
        for (var i = 0; i < 6; i++) Offset(100.0 + i * 24.0, 100.0),
        for (var i = 0; i < 5; i++) Offset(220.0, 100.0 + i * 20.0),
        for (var i = 0; i < 6; i++) Offset(220.0 - i * 24.0, 180.0),
        for (var i = 0; i <= 5; i++) Offset(100.0, 180.0 - i * 16.0),
      ];
      final node = DrawShapeRecognizer.recognize(
        points,
        strokeColor: const Color(0xFFF59E0B),
        strokeWidth: 5.0,
      );
      expect(node, isNotNull);
      expect(node!.type, NodeType.rectangle);
      final shape = node.payload as ShapePayload;
      expect(shape.fill, Colors.transparent);
      expect(shape.cornerRadius, 6.0);
    });

    test('preserves irregular squiggle as freehand drawing (returns null)', () {
      final points = <Offset>[
        for (var i = 0; i < 24; i++)
          Offset(50.0 + i * 10.0, 120.0 + math.sin(i * 1.1) * 42.0),
      ];
      final node = DrawShapeRecognizer.recognize(
        points,
        strokeColor: const Color(0xFF0F172A),
        strokeWidth: 3.0,
      );
      expect(node, isNull);
    });
  });

  group('Right style panel tool controls (moved out of bottom toolbar)', () {
    testWidgets(
      'keeps bottom toolbar clean while right panel exposes swatches, opacity, snap, and Paper Studio button at desktop and compact widths',
      (tester) async {
        for (final size in const [Size(1280, 800), Size(390, 844)]) {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;

          final container = ProviderContainer();
          container.read(workspaceStudioModeProvider.notifier).state =
              WorkspaceStudioMode.drawing;
          container.read(activeToolProvider.notifier).setTool(CanvasTool.brush);
          var paperStudioOpened = 0;

          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: container,
              child: testApp(
                Scaffold(
                  body: Stack(
                    children: [
                      Align(
                        alignment: Alignment.topRight,
                        child: CanvasRightStylePanel(
                          activeTool: CanvasTool.brush,
                          selectedNodes: const [],
                          collapsed: false,
                          onToggleCollapsed: () {},
                          onUpdateNode: (_) {},
                          onUpdateEdge: (_) {},
                          onOpenDrawingStudio: () => paperStudioOpened++,
                        ),
                      ),
                      Align(
                        alignment: Alignment.bottomCenter,
                        child: CanvasToolbar(
                          onOpenDrawingStudioPressed: () => paperStudioOpened++,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(
            find.byKey(const ValueKey('brush-settings-pill')),
            findsNothing,
          );
          expect(
            find.byKey(const ValueKey('drawing-paper-presets')),
            findsNothing,
          );
          expect(
            find.byKey(const ValueKey('brush-quick-swatch-2')),
            findsOneWidget,
          );
          final widthBoxRect = tester.getRect(
            find.byKey(const ValueKey('custom-brush-width-box')),
          );
          final editableRect = tester.getRect(
            find.descendant(
              of: find.byKey(const ValueKey('custom-brush-width')),
              matching: find.byType(EditableText),
            ),
          );
          expect(editableRect.center.dx, closeTo(widthBoxRect.center.dx, 0.5));
          expect(editableRect.center.dy, closeTo(widthBoxRect.center.dy, 0.5));
          expect(
            find.byKey(const ValueKey('brush-opacity-toggle')),
            findsOneWidget,
          );
          expect(
            find.byKey(const ValueKey('brush-shape-snap-toggle')),
            findsOneWidget,
          );
          expect(
            find.byKey(const ValueKey('draw-open-paper-studio')),
            findsOneWidget,
          );

          await tester.ensureVisible(
            find.byKey(const ValueKey('brush-quick-swatch-2')),
          );
          await tester.tap(find.byKey(const ValueKey('brush-quick-swatch-2')));
          await tester.pumpAndSettle();
          expect(
            container.read(activeBrushConfigProvider).color,
            const Color(0xFF2563EB),
          );

          await tester.ensureVisible(
            find.byKey(const ValueKey('brush-opacity-toggle')),
          );
          await tester.tap(find.byKey(const ValueKey('brush-opacity-toggle')));
          await tester.pumpAndSettle();
          expect(
            container.read(activeBrushConfigProvider).opacity,
            closeTo(0.75, 0.01),
          );
          expect(find.text('75%'), findsWidgets);

          await tester.ensureVisible(
            find.byKey(const ValueKey('brush-shape-snap-toggle')),
          );
          await tester.tap(
            find.byKey(const ValueKey('brush-shape-snap-toggle')),
          );
          await tester.pumpAndSettle();
          expect(container.read(drawAutoSnapShapeProvider), isTrue);

          await tester.ensureVisible(
            find.byKey(const ValueKey('draw-open-paper-studio')),
          );
          final panelScrollView = find
              .descendant(
                of: find.byKey(const ValueKey('canvas-right-style-panel')),
                matching: find.byType(SingleChildScrollView),
              )
              .first;
          await tester.drag(panelScrollView, const Offset(0, -120));
          await tester.pumpAndSettle();
          await tester.tap(
            find.byKey(const ValueKey('draw-open-paper-studio')),
          );
          await tester.pumpAndSettle();
          expect(paperStudioOpened, 1);

          expect(tester.takeException(), isNull);
          container.dispose();
        }
        addTearDown(tester.view.reset);
      },
    );

    testWidgets(
      'right style panel provides settings for all creation tools and hides bottom settings pills',
      (tester) async {
        expect(
          CanvasRightStylePanel.toolHasStyleSettings(CanvasTool.select),
          isFalse,
        );
        expect(
          CanvasRightStylePanel.toolHasStyleSettings(CanvasTool.hand),
          isFalse,
        );
        expect(
          CanvasRightStylePanel.toolHasStyleSettings(CanvasTool.zoom),
          isFalse,
        );
        for (final tool in CanvasTool.values) {
          if (tool == CanvasTool.select ||
              tool == CanvasTool.hand ||
              tool == CanvasTool.zoom) {
            continue;
          }
          expect(
            CanvasRightStylePanel.toolHasStyleSettings(tool),
            isTrue,
            reason: '${tool.name} should expose style settings in right panel',
          );
        }

        final container = ProviderContainer();
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: testApp(
              SizedBox(
                width: 1280,
                height: 800,
                child: Consumer(
                  builder: (context, ref, _) => Align(
                    alignment: Alignment.topRight,
                    child: CanvasRightStylePanel(
                      activeTool: ref.watch(activeToolProvider),
                      selectedNodes: const [],
                      collapsed: false,
                      onToggleCollapsed: () {},
                      onUpdateNode: (_) {},
                      onUpdateEdge: (_) {},
                      onOpenDrawingStudio: () {},
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        container
            .read(activeToolProvider.notifier)
            .setTool(CanvasTool.drawingPaper);
        await tester.pumpAndSettle();
        final secondPreset = PaperPresetSpec.presets[1];
        final presetBtn = find.byKey(
          ValueKey('right-style-paper-preset-${secondPreset.name}'),
        );
        expect(presetBtn, findsOneWidget);
        await tester.tap(presetBtn);
        await tester.pumpAndSettle();
        expect(
          container.read(activeDrawingPaperPresetProvider).name,
          secondPreset.name,
        );

        container
            .read(activeToolProvider.notifier)
            .setTool(CanvasTool.diagramShape);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('right-style-tool-diagram-shape-trigger')),
          findsOneWidget,
        );
        expect(find.text('Corner radius'), findsOneWidget);

        container.read(activeToolProvider.notifier).setTool(CanvasTool.chart);
        await tester.pumpAndSettle();
        expect(find.text('Chart Type'), findsOneWidget);
        expect(find.text('Opacity'), findsOneWidget);

        container
            .read(activeToolProvider.notifier)
            .setTool(CanvasTool.tableGrid);
        await tester.pumpAndSettle();
        expect(find.text('Stroke'), findsOneWidget);
        expect(find.text('Background'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('ObjectContextToolbar drawing & vector path controls', () {
    testWidgets(
      'cycles brush style, smooth curves, and opacity on selected DrawingPayload',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        var current = CanvasNode(
          id: 'draw-node-1',
          type: NodeType.drawing,
          x: 0,
          y: 0,
          width: 120,
          height: 80,
          payload: DrawingPayload(
            points: const [Offset.zero, Offset(80, 40)],
            strokeColor: const Color(0xFF0F172A),
            strokeWidth: 4,
            brushType: BrushType.ink,
            opacity: 1.0,
            isSmoothed: true,
          ),
        );

        await tester.pumpWidget(
          ProviderScope(
            child: testApp(
              Scaffold(
                body: Center(
                  child: StatefulBuilder(
                    builder: (context, setState) => CanvasObjectContextToolbar(
                      node: current,
                      readOnly: false,
                      canComment: false,
                      onUpdateNode: (next) => setState(() => current = next),
                      onAddComment: () {},
                      onToggleLock: () {},
                      onDuplicate: () {},
                      onDelete: () {},
                      onPrimaryEdit: () {},
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const ValueKey('context-bar-drawing-brush-style')),
        );
        await tester.pumpAndSettle();
        expect((current.payload as DrawingPayload).brushType, BrushType.gPen);

        await tester.tap(
          find.byKey(const ValueKey('context-bar-drawing-smooth')),
        );
        await tester.pumpAndSettle();
        expect((current.payload as DrawingPayload).isSmoothed, isFalse);

        await tester.tap(
          find.byKey(const ValueKey('context-bar-drawing-opacity')),
        );
        await tester.pumpAndSettle();
        expect(
          (current.payload as DrawingPayload).opacity,
          closeTo(0.75, 0.01),
        );
      },
    );

    testWidgets(
      'toggles open/closed path and fill on selected VectorPathPayload',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        var current = CanvasNode(
          id: 'vector-node-1',
          type: NodeType.vectorPath,
          x: 0,
          y: 0,
          width: 120,
          height: 120,
          payload: VectorPathPayload(
            points: const [
              BezierPoint(point: Offset(0, 60)),
              BezierPoint(point: Offset(60, 0)),
              BezierPoint(point: Offset(120, 60)),
            ],
            isClosed: false,
            fill: Colors.transparent,
            stroke: const Color(0xFF2563EB),
            strokeWidth: 3,
          ),
        );

        await tester.pumpWidget(
          ProviderScope(
            child: testApp(
              Scaffold(
                body: Center(
                  child: StatefulBuilder(
                    builder: (context, setState) => CanvasObjectContextToolbar(
                      node: current,
                      readOnly: false,
                      canComment: false,
                      onUpdateNode: (next) => setState(() => current = next),
                      onAddComment: () {},
                      onToggleLock: () {},
                      onDuplicate: () {},
                      onDelete: () {},
                      onPrimaryEdit: () {},
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const ValueKey('context-bar-vector-closed')),
        );
        await tester.pumpAndSettle();
        expect((current.payload as VectorPathPayload).isClosed, isTrue);

        await tester.tap(find.byKey(const ValueKey('context-bar-vector-fill')));
        await tester.pumpAndSettle();
        expect(
          (current.payload as VectorPathPayload).fill.a,
          greaterThan(0.05),
        );
      },
    );
  });

  group('CanvasEditorSurface Drawing mode integration', () {
    testWidgets(
      'auto-selects Brush when entering Drawing mode and shows Draw pill',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final container = ProviderContainer();
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: testApp(
              const CanvasEditorSurface(
                projectId: 'draw-mode-surface-test',
                services: CanvasEditorServices.embedded,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(container.read(activeToolProvider), CanvasTool.select);

        await selectWorkspaceStudio(tester, WorkspaceStudioMode.drawing);

        expect(container.read(activeToolProvider), CanvasTool.brush);
        expect(find.byKey(const ValueKey('brush-settings-pill')), findsNothing);
        expect(
          find.byKey(const ValueKey('drawing-paper-presets')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('canvas-right-style-panel')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('drawing-studio-inline-canvas-workspace')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('drawing-studio-pro-tools-button')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('right-drawing-studio-tabs')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('draw-open-paper-studio')),
          findsNothing,
        );

        // Switching away from Drawing Studio switches off brush controls
        // and keeps toolbar floating settings pills absent across all modes.
        for (final mode in const [
          WorkspaceStudioMode.canvas,
          WorkspaceStudioMode.drawing,
          WorkspaceStudioMode.motion,
          WorkspaceStudioMode.drawing,
          WorkspaceStudioMode.dev,
          WorkspaceStudioMode.drawing,
          WorkspaceStudioMode.decks,
          WorkspaceStudioMode.drawing,
          WorkspaceStudioMode.atelier,
        ]) {
          await selectWorkspaceStudio(tester, mode);
          final expectDrawingStudio = mode == WorkspaceStudioMode.drawing;
          expect(
            find.byKey(const ValueKey('brush-settings-pill')),
            findsNothing,
          );
          expect(
            find.byKey(
              const ValueKey('drawing-studio-inline-canvas-workspace'),
            ),
            expectDrawingStudio ? findsOneWidget : findsNothing,
          );
          expect(
            find.byKey(const ValueKey('drawing-studio-pro-tools-button')),
            expectDrawingStudio ? findsOneWidget : findsNothing,
          );
        }
      },
    );

    testWidgets(
      'selecting brush or another tool clears canvas selection and switches right panel to the active tool',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final container = ProviderContainer();
        addTearDown(container.dispose);

        final rect = CanvasNode(
          id: 'selected-rect-1',
          type: NodeType.rectangle,
          x: 240,
          y: 220,
          width: 282,
          height: 203,
          payload: ShapePayload(),
        );
        container.read(documentNodesProvider.notifier).setNodes([rect]);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: testApp(
              const CanvasEditorSurface(
                projectId: 'tool-switch-clears-selection-test',
                services: CanvasEditorServices.embedded,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        container.read(selectionProvider.notifier).select(rect.id);
        await tester.pumpAndSettle();

        expect(container.read(selectionProvider), {rect.id});
        expect(find.text('Add Label'), findsOneWidget);
        expect(find.text('Ink color'), findsNothing);

        // Switching to Drawing Studio while a node is selected clears selection
        // and updates the right panel to Brush / Freehand.
        await selectWorkspaceStudio(tester, WorkspaceStudioMode.drawing);

        expect(container.read(activeToolProvider), CanvasTool.brush);
        expect(container.read(selectionProvider), isEmpty);
        expect(find.text('Add Label'), findsNothing);
        expect(find.text('Brush / Freehand'), findsOneWidget);
        expect(find.text('Ink color'), findsOneWidget);
        expect(find.text('Brush library'), findsOneWidget);

        // Selecting a node while in Drawing Studio and clicking Brush on the toolbar
        // clears canvas selection and switches right panel to Brush settings.
        await tester.tap(
          find.byKey(const ValueKey('canvas-toolbar-tool-select')),
        );
        container.read(selectionProvider.notifier).select(rect.id);
        await tester.pumpAndSettle();
        expect(container.read(selectionProvider), {rect.id});
        expect(find.text('Add Label'), findsOneWidget);

        await tester.tap(
          find.byKey(const ValueKey('canvas-toolbar-tool-brush')),
        );
        await tester.pumpAndSettle();
        expect(container.read(activeToolProvider), CanvasTool.brush);
        expect(container.read(selectionProvider), isEmpty);
        expect(find.text('Add Label'), findsNothing);
        expect(find.text('Brush / Freehand'), findsOneWidget);

        // Clicking Eraser while a node is selected clears selection and shows Eraser settings.
        await tester.tap(
          find.byKey(const ValueKey('canvas-toolbar-tool-select')),
        );
        container.read(selectionProvider.notifier).select(rect.id);
        await tester.pumpAndSettle();
        expect(container.read(selectionProvider), {rect.id});
        expect(find.text('Add Label'), findsOneWidget);

        await tester.tap(
          find.byKey(const ValueKey('canvas-toolbar-tool-eraser')),
        );
        await tester.pumpAndSettle();
        expect(container.read(activeToolProvider), CanvasTool.eraser);
        expect(container.read(selectionProvider), isEmpty);
        expect(find.text('Add Label'), findsNothing);
        expect(find.text('Eraser mode'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
