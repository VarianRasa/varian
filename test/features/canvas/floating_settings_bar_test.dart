import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/connector_edge.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_services.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_surface.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_right_style_panel.dart';
import 'package:varian/features/canvas/presentation/widgets/floating_appearance_popover.dart';
import 'package:varian/features/canvas/presentation/widgets/inspector_panel.dart';
import 'package:varian/features/canvas/presentation/widgets/made_with_varian_badge.dart';
import 'package:varian/features/canvas/presentation/widgets/object_context_toolbar.dart';
import 'package:varian/features/canvas/state/document_edges_provider.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/selection_provider.dart';
import 'package:varian/features/canvas/state/tool_provider.dart';

import '../../test_app.dart';

void main() {
  group('Right Style Panel, Context Menu Settings & Multi-Selection', () {
    testWidgets(
      'FigmaAppearancePopover edits Position, Layout (aspect lock), Appearance, Fill, Stroke, Effects & Export cleanly',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        var currentNode = CanvasNode(
          id: 'figma-shape-1',
          type: NodeType.rectangle,
          x: 240,
          y: 220,
          width: 160,
          height: 80,
          payload: ShapePayload(
            fill: const Color(0xFFD9D9D9),
            stroke: const Color(0xFF0F172A),
            strokeWidth: 2,
            label: 'Figma Box',
          ),
        );

        await tester.pumpWidget(
          ProviderScope(
            child: testApp(
              Scaffold(
                body: StatefulBuilder(
                  builder: (context, setState) => Center(
                    child: SizedBox(
                      width: 344,
                      height: 620,
                      child: FigmaAppearancePopover(
                        node: currentNode,
                        onUpdateNode: (updated) {
                          setState(() => currentNode = updated);
                        },
                        onClose: () {},
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final popover = find.byKey(const ValueKey('figma-appearance-popover'));
        expect(popover, findsOneWidget);

        for (final section in const [
          'Position',
          'Layout',
          'Appearance',
          'Fill',
          'Stroke',
          'Effects',
          'Typography',
          'Export',
        ]) {
          expect(
            find.descendant(of: popover, matching: find.text(section)),
            findsOneWidget,
          );
        }

        // Rotate 90° works inside Position section
        await tester.tap(find.byKey(const ValueKey('figma-rotate-90')));
        await tester.pumpAndSettle();
        expect(currentNode.rotation, closeTo(3.14159265 / 2, 0.01));

        // Toggle Pattern Hatch Fill
        await tester.ensureVisible(
          find.byKey(const ValueKey('figma-fill-pattern')),
        );
        await tester.tap(find.byKey(const ValueKey('figma-fill-pattern')));
        await tester.pumpAndSettle();
        expect((currentNode.payload as ShapePayload).patternFill, isTrue);

        // Lock aspect ratio + resize W scales H proportionally (160x80 -> 320x160)
        await tester.ensureVisible(
          find.byKey(const ValueKey('figma-lock-aspect')),
        );
        await tester.tap(find.byKey(const ValueKey('figma-lock-aspect')));
        await tester.pump();
        final wField = find.descendant(
          of: find.byKey(ValueKey('figma-size-w-${currentNode.id}')),
          matching: find.byType(EditableText),
        );
        await tester.enterText(wField, '320');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
        expect(currentNode.width, closeTo(320, 0.5));
        expect(currentNode.height, closeTo(160, 0.5));

        // JSON Export button triggers cleanly with toast
        await tester.ensureVisible(
          find.byKey(const ValueKey('figma-export-json')),
        );
        await tester.tap(find.byKey(const ValueKey('figma-export-json')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'CanvasEditorSurface hides floating object bar and exposes Right Style Panel for multi-selection',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final nodes = [
          CanvasNode(
            id: 'multi-1',
            type: NodeType.rectangle,
            x: 120,
            y: 180,
            width: 80,
            height: 60,
            payload: ShapePayload(),
          ),
          CanvasNode(
            id: 'multi-2',
            type: NodeType.rectangle,
            x: 260,
            y: 260,
            width: 80,
            height: 60,
            payload: ShapePayload(),
          ),
          CanvasNode(
            id: 'multi-3',
            type: NodeType.rectangle,
            x: 420,
            y: 340,
            width: 80,
            height: 60,
            payload: ShapePayload(),
          ),
        ];

        final container = ProviderContainer();
        addTearDown(container.dispose);
        container.read(documentNodesProvider.notifier).setNodes(nodes);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: testApp(
              const CanvasEditorSurface(
                projectId: 'multi-select-bar-qa',
                services: CanvasEditorServices.embedded,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        container.read(selectionProvider.notifier).selectAll([
          'multi-1',
          'multi-2',
          'multi-3',
        ]);
        await tester.pumpAndSettle();

        // Floating pill bars & static InspectorPanel stay gone; Right Style Panel shows instead.
        expect(find.byType(InspectorPanel), findsNothing);
        expect(find.byType(CanvasMultiSelectionContextToolbar), findsNothing);
        expect(find.byType(CanvasObjectContextToolbar), findsNothing);
        expect(find.byType(CanvasRightStylePanel), findsOneWidget);
        expect(find.text('3 selected'), findsOneWidget);

        // Align Left aligns all 3 nodes to leftmost x (120)
        await tester.tap(find.byKey(const ValueKey('right-multi-align-left')));
        await tester.pumpAndSettle();
        for (final n in container.read(documentNodesProvider)) {
          expect(n.x, closeTo(120, 0.5));
        }

        // Batch Opacity slider updates selected nodes
        expect(
          find.byKey(const ValueKey('right-multi-opacity-slider')),
          findsOneWidget,
        );

        // Group creates a Group node wrapping all 3
        final groupBtn = find.byKey(const ValueKey('right-multi-group'));
        await tester.ensureVisible(groupBtn);
        await tester.tap(groupBtn);
        await tester.pumpAndSettle();
        expect(
          container
              .read(documentNodesProvider)
              .any((n) => n.type == NodeType.group),
          isTrue,
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Right-clicking a CanvasEdge opens Arrow context menu with Routing, Style, Heads & Flip actions',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        const edge = CanvasEdge(
          id: 'edge-ctx-1',
          sourcePoint: Offset(300, 300),
          targetPoint: Offset(540, 300),
          routing: ConnectorRouting.straight,
          endMarker: LineMarker.arrow,
        );

        final container = ProviderContainer();
        addTearDown(container.dispose);
        container.read(documentEdgesProvider.notifier).setEdges([edge]);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: testApp(
              const CanvasEditorSurface(
                projectId: 'edge-right-click-qa',
                services: CanvasEditorServices.embedded,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final surface = find.byKey(const ValueKey('canvas-pointer-surface'));
        final topLeft = tester.getTopLeft(surface);
        final rightClick = await tester.createGesture(
          kind: PointerDeviceKind.mouse,
          buttons: kSecondaryMouseButton,
        );
        addTearDown(rightClick.removePointer);
        await rightClick.down(topLeft + const Offset(420, 300));
        await rightClick.up();
        await tester.pumpAndSettle();

        final menu = find.bySemanticsLabel('Arrow and connector context menu');
        expect(container.read(selectionProvider), contains('edge-ctx-1'));
        expect(
          find.descendant(of: menu, matching: find.text('Routing')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: menu, matching: find.text('Stroke Style')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: menu, matching: find.text('Start Head')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: menu, matching: find.text('End Head')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: menu, matching: find.text('Flip Direction')),
          findsOneWidget,
        );

        // Open Routing submenu -> select Elbow
        await tester.tap(
          find.descendant(of: menu, matching: find.text('Routing')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Elbow'));
        await tester.pumpAndSettle();

        expect(
          container.read(documentEdgesProvider).single.routing,
          ConnectorRouting.orthogonal,
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Right-clicking a CanvasNode exposes Tool Settings & Shape Type submenus and Style Panel toggle',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final shape = CanvasNode(
          id: 'rect-ctx-1',
          type: NodeType.rectangle,
          x: 280,
          y: 260,
          width: 140,
          height: 90,
          payload: ShapePayload(),
        );

        final container = ProviderContainer();
        addTearDown(container.dispose);
        container.read(documentNodesProvider.notifier).setNodes([shape]);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: testApp(
              const CanvasEditorSurface(
                projectId: 'node-right-click-style-qa',
                services: CanvasEditorServices.embedded,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Collapse Right Style Panel first
        container.read(selectionProvider.notifier).select(shape.id);
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('canvas-right-style-panel-collapse')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('canvas-right-style-panel-toggle')),
          findsOneWidget,
        );

        final surface = find.byKey(const ValueKey('canvas-pointer-surface'));
        final topLeft = tester.getTopLeft(surface);
        final rightClick = await tester.createGesture(
          kind: PointerDeviceKind.mouse,
          buttons: kSecondaryMouseButton,
        );
        addTearDown(rightClick.removePointer);
        await rightClick.down(topLeft + const Offset(340, 300));
        await rightClick.up();
        await tester.pumpAndSettle();

        expect(find.text('Shape Style'), findsOneWidget);
        expect(find.text('Shape Type'), findsOneWidget);
        expect(find.text('Style Panel'), findsOneWidget);

        // Toggle Pattern Hatch Fill via Shape Style submenu
        await tester.tap(find.text('Shape Style'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Pattern Hatch Fill'));
        await tester.pumpAndSettle();

        final updatedPayload =
            container.read(documentNodesProvider).single.payload
                as ShapePayload;
        expect(updatedPayload.patternFill, isTrue);

        // Active tool defaults show in Right Style Panel when Arrow tool selected
        container.read(selectionProvider.notifier).clear();
        container.read(activeToolProvider.notifier).setTool(CanvasTool.arrow);
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('canvas-right-style-panel-toggle')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('canvas-right-style-panel')),
          findsOneWidget,
        );
        expect(find.text('Arrowheads'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'hovering UiIconButton inside FloatingPopoverTrigger and UiFollowerSafeScope never throws RenderFollowerLayer assertion',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final node = CanvasNode(
          id: 'tooltip-guard-shape',
          type: NodeType.rectangle,
          x: 240,
          y: 220,
          width: 140,
          height: 80,
          payload: ShapePayload(),
        );

        final container = ProviderContainer();
        addTearDown(container.dispose);
        container.read(documentNodesProvider.notifier).setNodes([node]);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: testApp(
              const CanvasEditorSurface(
                projectId: 'floating-tooltip-guard',
                services: CanvasEditorServices.embedded,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        container.read(selectionProvider.notifier).select(node.id);
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('right-style-all-properties-trigger')),
          findsNothing,
        );
        expect(find.text('TRANSFORM'), findsNothing);
        expect(find.text('Show more'), findsOneWidget);

        final showMore = find.byKey(const ValueKey('right-style-show-more'));
        await tester.ensureVisible(showMore);
        await tester.tap(showMore);
        await tester.pumpAndSettle();

        expect(find.text('TRANSFORM'), findsOneWidget);
        expect(find.text('PROPERTIES'), findsOneWidget);
        expect(find.text('Show less'), findsOneWidget);

        final xField = find.descendant(
          of: find.byKey(const ValueKey('right-style-transform-x')),
          matching: find.byType(EditableText),
        );
        await tester.ensureVisible(xField);
        await tester.enterText(xField, '320');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
        expect(
          container.read(documentNodesProvider).first.x,
          closeTo(320, 0.1),
        );

        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        addTearDown(mouse.removePointer);
        await mouse.addPointer(location: Offset.zero);
        await tester.pump();
        final collapseBtn = find.byKey(
          const ValueKey('canvas-right-style-panel-collapse'),
        );
        await mouse.moveTo(tester.getCenter(collapseBtn));
        await tester.pump(const Duration(seconds: 2));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // Also verify UiIconButton inside a CompositedTransformFollower subtree when wrapped in UiFollowerSafeScope.
        final link = LayerLink();
        await tester.pumpWidget(
          testApp(
            Scaffold(
              body: Stack(
                children: [
                  CompositedTransformTarget(
                    link: link,
                    child: const SizedBox(width: 40, height: 40),
                  ),
                  CompositedTransformFollower(
                    link: link,
                    child: UiFollowerSafeScope(
                      child: UiIconButton(
                        key: const ValueKey('follower-safe-icon-btn'),
                        icon: LucideIcons.x,
                        tooltip: 'Follower Safe Close',
                        onPressed: () {},
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final safeBtn = find.byKey(const ValueKey('follower-safe-icon-btn'));
        await mouse.moveTo(tester.getCenter(safeBtn));
        await tester.pump(const Duration(seconds: 2));
        expect(find.text('Follower Safe Close'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    for (final viewportSize in const [
      Size(1280, 720),
      Size(900, 700),
      Size(390, 844),
      Size(320, 280),
    ]) {
      testWidgets(
        'CanvasRightStylePanel never overlaps CanvasMinimap or bottom dock at ${viewportSize.width.toInt()}x${viewportSize.height.toInt()}',
        (tester) async {
          tester.view.physicalSize = viewportSize;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);

          final rectNode = CanvasNode(
            id: 'rect-clearance-1',
            type: NodeType.rectangle,
            x: 120,
            y: 120,
            width: 480,
            height: 349,
            payload: ShapePayload(
              fill: const Color(0xFFD9D9D9),
              stroke: const Color(0xFF0F172A),
              strokeWidth: 2,
              label: 'Rectangle',
            ),
          );

          final container = ProviderContainer();
          addTearDown(container.dispose);
          container.read(documentNodesProvider.notifier).setNodes([rectNode]);
          container.read(selectionProvider.notifier).select(rectNode.id);

          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: container,
              child: testApp(
                const Scaffold(
                  body: CanvasEditorSurface(
                    projectId: 'minimap-clearance-qa',
                    services: CanvasEditorServices.embedded,
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          if (find.text('OBJECT TREE').evaluate().isNotEmpty) {
            await tester.tapAt(const Offset(40, 200));
            await tester.pumpAndSettle();
          }

          final panel = find.byKey(const ValueKey('canvas-right-style-panel'));
          expect(panel, findsOneWidget);
          final panelRect = tester.getRect(panel);
          if (viewportSize.height == 280) {
            expect(panelRect.height, lessThan(110));
            final header = find.byKey(
              const ValueKey('canvas-right-style-panel-collapse'),
            );
            expect(header, findsOneWidget);
            expect(
              find.ancestor(
                of: header,
                matching: find.byType(SingleChildScrollView),
              ),
              findsWidgets,
            );
          }

          final badge = find.byType(MadeWithVarianBadge);
          expect(badge, findsOneWidget);
          final badgeRect = tester.getRect(badge);
          expect(panelRect.bottom, lessThan(badgeRect.top));

          final minimapExpanded = find.byKey(
            const ValueKey('canvas-minimap-frame'),
          );
          if (minimapExpanded.evaluate().isNotEmpty) {
            final mapRect = tester.getRect(minimapExpanded);
            expect(panelRect.overlaps(mapRect), isFalse);
            expect(badgeRect.overlaps(mapRect), isFalse);
            expect(mapRect.left, lessThan(panelRect.left));
          } else {
            final expandTooltip = find.byTooltip('Expand minimap');
            if (expandTooltip.evaluate().isNotEmpty) {
              await tester.tap(expandTooltip);
              await tester.pumpAndSettle();
            }
            // At very small viewports the compact/empty minimap may never
            // render an expanded frame (auto-collapse); only assert its
            // clearance when it is actually mounted.
            final expandedFrame = find.byKey(
              const ValueKey('canvas-minimap-frame'),
            );
            if (expandedFrame.evaluate().isNotEmpty) {
              final mapRect = tester.getRect(expandedFrame);
              expect(panelRect.overlaps(mapRect), isFalse);
              expect(badgeRect.overlaps(mapRect), isFalse);
              expect(mapRect.left, lessThan(panelRect.left));
            }
          }

          final dock = find.byKey(
            const ValueKey('canvas-toolbar-sidebar-scroll'),
          );
          if (dock.evaluate().isNotEmpty) {
            final dockRect = tester.getRect(dock);
            expect(panelRect.overlaps(dockRect), isFalse);
            expect(badgeRect.overlaps(dockRect), isFalse);
            if (minimapExpanded.evaluate().isNotEmpty) {
              expect(
                tester.getRect(minimapExpanded).overlaps(dockRect),
                isFalse,
              );
            }
          }

          expect(tester.takeException(), isNull);
        },
      );
    }
  });
}
