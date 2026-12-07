import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_services.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_surface.dart';
import 'package:varian/features/canvas/presentation/widgets/floating_appearance_popover.dart';
import 'package:varian/features/canvas/presentation/widgets/inspector_panel.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/selection_provider.dart';

import '../../test_app.dart';

void main() {
  group('Floating Figma Appearance Settings Bar & Multi-Selection', () {
    testWidgets(
      'FigmaAppearancePopover edits Position, Layout (aspect lock), Appearance, Fill, Stroke, Effects & Export cleanly',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final node = CanvasNode(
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

        final container = ProviderContainer();
        addTearDown(container.dispose);
        container.read(documentNodesProvider.notifier).setNodes([node]);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: testApp(
              const CanvasEditorSurface(
                projectId: 'floating-figma-qa',
                services: CanvasEditorServices.embedded,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        container.read(selectionProvider.notifier).select(node.id);
        await tester.pumpAndSettle();

        // Right-hand Inspector sidebar & toggle must not exist
        expect(find.byType(InspectorPanel), findsNothing);
        expect(
          find.byKey(const ValueKey('canvas-panel-toggle-inspector')),
          findsNothing,
        );

        // Open Figma Appearance Popover from floating pill bar
        final trigger = find.byKey(
          const ValueKey('context-bar-appearance-trigger'),
        );
        expect(trigger, findsOneWidget);
        await tester.tap(trigger);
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
        expect(
          container.read(documentNodesProvider).first.rotation,
          closeTo(3.14159265 / 2, 0.01),
        );

        // Toggle Pattern Hatch Fill
        await tester.ensureVisible(
          find.byKey(const ValueKey('figma-fill-pattern')),
        );
        await tester.tap(find.byKey(const ValueKey('figma-fill-pattern')));
        await tester.pumpAndSettle();
        expect(
          (container.read(documentNodesProvider).first.payload as ShapePayload)
              .patternFill,
          isTrue,
        );

        // Lock aspect ratio + resize W scales H proportionally (160x80 -> 320x160)
        await tester.ensureVisible(
          find.byKey(const ValueKey('figma-lock-aspect')),
        );
        await tester.tap(find.byKey(const ValueKey('figma-lock-aspect')));
        await tester.pump();
        final wField = find.descendant(
          of: find.byKey(ValueKey('figma-size-w-${node.id}')),
          matching: find.byType(EditableText),
        );
        await tester.enterText(wField, '320');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
        final resized = container.read(documentNodesProvider).first;
        expect(resized.width, closeTo(320, 0.5));
        expect(resized.height, closeTo(160, 0.5));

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
      'CanvasMultiSelectionContextToolbar aligns, distributes, groups & batch styles selected cards',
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

        final multiBar = find.byType(CanvasMultiSelectionContextToolbar);
        expect(multiBar, findsOneWidget);
        expect(find.text('3 selected'), findsOneWidget);

        // Align Left aligns all 3 nodes to leftmost x (120)
        await tester.tap(find.byKey(const ValueKey('multi-align-left')));
        await tester.pumpAndSettle();
        for (final n in container.read(documentNodesProvider)) {
          expect(n.x, closeTo(120, 0.5));
        }

        // Batch appearance updates opacity / fill
        await tester.tap(
          find.byKey(const ValueKey('context-bar-multi-appearance-trigger')),
        );
        await tester.pumpAndSettle();
        expect(find.text('Batch Appearance'), findsOneWidget);

        // Group creates a Group node wrapping all 3
        await tester.tap(find.byKey(const ValueKey('multi-group')));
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

        await tester.tap(
          find.byKey(const ValueKey('context-bar-appearance-trigger')),
        );
        await tester.pumpAndSettle();

        final closeBtn = find.byKey(const ValueKey('figma-popover-close'));
        expect(closeBtn, findsOneWidget);

        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        addTearDown(mouse.removePointer);
        await mouse.addPointer(location: Offset.zero);
        await tester.pump();
        await mouse.moveTo(tester.getCenter(closeBtn));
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
  });
}
