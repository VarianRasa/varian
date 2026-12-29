import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/component_payload.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/domain/vector_path_editing.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_services.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_surface.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_right_style_panel.dart';
import 'package:varian/features/canvas/presentation/widgets/figma_studio_sections.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/selection_provider.dart';
import 'package:varian/features/canvas/state/tool_provider.dart';
import 'package:varian/features/canvas/utils/frame_presets.dart';

import '../../test_app.dart';

void main() {
  group('Figma Studio UI Sections & Zero Overflow (Pillar 4)', () {
    testWidgets(
      'FigmaFramePresetsPanel, FigmaAutoLayoutControls, FigmaChildAutoLayoutSizingBar, FigmaMultiSelectActionsBar & FigmaComponentLifecycleCard render without overflow at 244px and 224px',
      (tester) async {
        for (final width in const [244.0, 224.0]) {
          tester.view.physicalSize = const Size(1280, 900);
          tester.view.devicePixelRatio = 1.0;

          FramePreset? spawnedPreset;
          CanvasNode frameNode = CanvasNode(
            id: 'f-ui',
            type: NodeType.frame,
            x: 0,
            y: 0,
            width: 300,
            height: 200,
            payload: FramePayload(
              name: 'Hero Frame',
              layoutDirection: AutoLayoutDirection.horizontal,
            ),
          );
          CanvasNode childNode = CanvasNode(
            id: 'c-ui',
            type: NodeType.rectangle,
            parentId: 'f-ui',
            x: 16,
            y: 16,
            width: 80,
            height: 40,
            payload: ShapePayload(),
          );
          final instanceNode = CanvasNode(
            id: 'inst-ui',
            type: NodeType.component,
            x: 0,
            y: 0,
            width: 180,
            height: 60,
            payload: ComponentPayload(
              masterComponentId: 'master-1',
              componentName: 'Primary Button',
              isMaster: false,
              variants: const [
                ComponentVariant(id: 'v1', name: 'Default', isDefault: true),
                ComponentVariant(id: 'v2', name: 'Hover'),
              ],
            ),
          );
          VectorBooleanOperation? lastOp;
          var detached = false;
          var resizedToFit = false;
          var framedSelection = false;

          await tester.pumpWidget(
            ProviderScope(
              child: testApp(
                Scaffold(
                  body: SingleChildScrollView(
                    child: SizedBox(
                      width: width,
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            FigmaFramePresetsPanel(
                              onSpawnPreset: (p) => spawnedPreset = p,
                            ),
                            const SizedBox(height: 12),
                            FigmaAutoLayoutControls(
                              node: frameNode,
                              payload: frameNode.payload as FramePayload,
                              hasChildren: true,
                              enabled: true,
                              onUpdateNode: (n) => frameNode = n,
                              onResizeToFit: () => resizedToFit = true,
                              onUngroupFrame: () {},
                            ),
                            const SizedBox(height: 12),
                            FigmaChildAutoLayoutSizingBar(
                              node: childNode,
                              enabled: true,
                              onUpdateNode: (n) => childNode = n,
                            ),
                            const SizedBox(height: 12),
                            FigmaMultiSelectActionsBar(
                              enabled: true,
                              supportsBoolean: true,
                              onFrameSelection: () => framedSelection = true,
                              onAddAutoLayout: () {},
                              onCreateComponent: () {},
                              onBooleanOp: (op) => lastOp = op,
                              onFlattenToVector: () {},
                            ),
                            const SizedBox(height: 12),
                            FigmaComponentLifecycleCard(
                              node: instanceNode,
                              payload: instanceNode.payload as ComponentPayload,
                              enabled: true,
                              onEditComponent: () {},
                              onGoToMain: () {},
                              onDetachInstance: () => detached = true,
                              onResetOverrides: () {},
                              onPushToMain: () {},
                              onSelectVariant: (_) {},
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);

          // Interact with each section
          final presetBtn = find.byKey(
            const ValueKey('figma-frame-preset-iphone_16_pro'),
          );
          await tester.ensureVisible(presetBtn);
          await tester.tap(presetBtn);
          await tester.pump();
          expect(spawnedPreset?.id, 'iphone_16_pro');

          final fitBtn = find.byKey(
            const ValueKey('figma-frame-resize-to-fit'),
          );
          await tester.ensureVisible(fitBtn);
          await tester.tap(fitBtn);
          await tester.pump();
          expect(resizedToFit, isTrue);

          final fillWBtn = find.byKey(const ValueKey('figma-child-fill-w'));
          await tester.ensureVisible(fillWBtn);
          await tester.tap(fillWBtn);
          await tester.pump();
          expect(childNode.constraints?.fillHorizontal, isTrue);

          final frameSelBtn = find.byKey(
            const ValueKey('figma-multi-frame-selection'),
          );
          await tester.ensureVisible(frameSelBtn);
          await tester.tap(frameSelBtn);
          await tester.pump();
          expect(framedSelection, isTrue);

          final unionBtn = find.byKey(const ValueKey('figma-boolean-union'));
          await tester.ensureVisible(unionBtn);
          await tester.tap(unionBtn);
          await tester.pump();
          expect(lastOp, VectorBooleanOperation.union);

          final detachBtn = find.byKey(
            const ValueKey('figma-component-detach'),
          );
          await tester.ensureVisible(detachBtn);
          await tester.tap(detachBtn);
          await tester.pump();
          expect(detached, isTrue);
        }
        addTearDown(tester.view.reset);
      },
    );

    testWidgets(
      'CanvasRightStylePanel renders Frame presets when Frame tool active and Boolean bar when 2 shapes selected',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        FramePreset? spawned;
        await tester.pumpWidget(
          ProviderScope(
            child: testApp(
              Scaffold(
                body: Align(
                  alignment: Alignment.topRight,
                  child: CanvasRightStylePanel(
                    activeTool: CanvasTool.frame,
                    selectedNodes: const [],
                    onToggleCollapsed: () {},
                    onUpdateNode: (_) {},
                    onUpdateEdge: (_) {},
                    onSpawnFramePreset: (p) => spawned = p,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('figma-frame-presets-panel')),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const ValueKey('figma-frame-preset-iphone_16_pro')),
        );
        await tester.pump();
        expect(spawned?.id, 'iphone_16_pro');

        // Multi-select of 2 shapes exposes Boolean operations
        final s1 = CanvasNode(
          id: 's1',
          type: NodeType.rectangle,
          x: 0,
          y: 0,
          width: 100,
          height: 100,
          payload: ShapePayload(),
        );
        final s2 = CanvasNode(
          id: 's2',
          type: NodeType.ellipse,
          x: 40,
          y: 0,
          width: 100,
          height: 100,
          payload: ShapePayload(),
        );
        VectorBooleanOperation? invokedOp;
        await tester.pumpWidget(
          ProviderScope(
            child: testApp(
              Scaffold(
                body: Align(
                  alignment: Alignment.topRight,
                  child: CanvasRightStylePanel(
                    activeTool: CanvasTool.select,
                    selectedNodes: [s1, s2],
                    onToggleCollapsed: () {},
                    onUpdateNode: (_) {},
                    onUpdateEdge: (_) {},
                    onFrameSelection: () {},
                    onToggleAutoLayout: () {},
                    onCreateComponent: () {},
                    onBooleanOperation: (op) => invokedOp = op,
                    onFlattenToVector: () {},
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('figma-boolean-union')),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const ValueKey('figma-boolean-subtract')));
        await tester.pump();
        expect(invokedOp, VectorBooleanOperation.difference);
      },
    );
  });

  group('Figma Canvas Studio Shortcuts & Lifecycle (Pillar 1)', () {
    testWidgets(
      'L selects Line, Shift+L selects Arrow, Shift+A adds Auto Layout, Enter drills into Frame, Shift+Enter returns to parent, Ctrl+Alt+B detaches Component Instance',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final container = ProviderContainer();
        addTearDown(container.dispose);

        final rect1 = CanvasNode(
          id: 'r1',
          type: NodeType.rectangle,
          x: 100,
          y: 100,
          width: 80,
          height: 60,
          zIndex: 1,
          payload: ShapePayload(),
        );
        final rect2 = CanvasNode(
          id: 'r2',
          type: NodeType.rectangle,
          x: 200,
          y: 100,
          width: 80,
          height: 60,
          zIndex: 2,
          payload: ShapePayload(),
        );
        final master = CanvasNode(
          id: 'm1',
          type: NodeType.component,
          x: 400,
          y: 100,
          width: 140,
          height: 60,
          zIndex: 3,
          payload: ComponentPayload(
            masterComponentId: 'm1',
            componentName: 'Chip',
            isMaster: true,
          ),
        );
        final inst = ComponentInstanceFactory.createInstance(
          master,
          origin: const Offset(400, 220),
        );
        container.read(documentNodesProvider.notifier).setNodes([
          rect1,
          rect2,
          master,
          inst,
        ]);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: testApp(
              const Scaffold(
                body: CanvasEditorSurface(
                  projectId: 'figma-shortcut-test',
                  services: CanvasEditorServices(
                    showProjectHeader: false,
                    showLayersByDefault: false,
                    enableAutosave: false,
                    enableCloudSync: false,
                    enableCollaboration: false,
                    enableAiStudio: false,
                    trackVideoObjectUrls: false,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // L -> Line tool; Shift+L -> Arrow tool
        await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
        await tester.pump();
        expect(container.read(activeToolProvider), CanvasTool.line);

        await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        await tester.pump();
        expect(container.read(activeToolProvider), CanvasTool.arrow);

        // Select r1 & r2, press Shift+A -> wraps in Auto Layout Frame
        container.read(selectionProvider.notifier).selectAll(['r1', 'r2']);
        await tester.pump();
        await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        await tester.pump();

        final selectedAfterAuto = container.read(selectionProvider);
        expect(selectedAfterAuto.length, 1);
        final frameId = selectedAfterAuto.single;
        final frame = container
            .read(documentNodesProvider)
            .firstWhere((n) => n.id == frameId);
        expect(frame.type, NodeType.frame);

        // Enter on Frame -> drills down to select its direct children (r1, r2)
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pump();
        expect(container.read(selectionProvider), containsAll(['r1', 'r2']));

        // Shift+Enter -> selects parent Frame again
        await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        await tester.pump();
        expect(container.read(selectionProvider), {frameId});

        // Ctrl+Shift+G on Frame -> ungroups Frame
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyG);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pump();
        expect(
          container.read(documentNodesProvider).any((n) => n.id == frameId),
          isFalse,
        );

        // Ctrl+Alt+B on Component Instance -> detaches into Frame
        container.read(selectionProvider.notifier).select(inst.id);
        await tester.pump();
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pump();

        final detached = container
            .read(documentNodesProvider)
            .firstWhere((n) => n.id == inst.id);
        expect(detached.type, NodeType.frame);
      },
    );
  });
}
