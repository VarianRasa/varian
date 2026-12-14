import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/component_payload.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/canvas_screen.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_services.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_surface.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_empty_context_menu.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_node_context_menu.dart';
import 'package:varian/features/canvas/state/canvas_precision_provider.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/selection_provider.dart';
import 'package:varian/features/canvas/state/viewport_provider.dart';
import 'package:varian/features/media/map_location_preview.dart';
import 'package:varian/features/notes/domain/notes_canvas_bridge.dart';
import 'package:varian/features/notes/domain/workspace_note.dart';
import '../../test_app.dart';

void main() {
  group('Context Menu Actions & Node Operations Tests', () {
    test(
      'Duplicate, lock, visibility, and z-index reordering work accurately in provider',
      () {
        final container = ProviderContainer();
        addTearDown(container.dispose);

        final node1 = CanvasNode(
          id: 'node_1',
          type: NodeType.rectangle,
          x: 10,
          y: 10,
          width: 100,
          height: 100,
          zIndex: 0,
          payload: ShapePayload(),
        );

        final node2 = CanvasNode(
          id: 'node_2',
          type: NodeType.text,
          x: 50,
          y: 50,
          width: 120,
          height: 40,
          zIndex: 1,
          payload: TextPayload(text: 'Initial Text'),
        );

        container.read(selectionProvider.notifier).select('stale-node');
        container.read(documentNodesProvider.notifier).setNodes([node1, node2]);
        expect(container.read(selectionProvider), isEmpty);

        // Test Duplicate
        final newIds = container
            .read(documentNodesProvider.notifier)
            .duplicateNodes(['node_1']);
        expect(newIds.length, 1);
        final currentNodes = container.read(documentNodesProvider);
        expect(currentNodes.length, 3);
        final duplicatedNode = currentNodes.firstWhere(
          (n) => n.id == newIds.first,
        );
        expect(duplicatedNode.x, 30.0);
        expect(duplicatedNode.y, 30.0);

        // Test Toggle Lock
        container.read(documentNodesProvider.notifier).toggleLock(['node_1']);
        expect(
          container
              .read(documentNodesProvider)
              .firstWhere((n) => n.id == 'node_1')
              .locked,
          isTrue,
        );

        // Test Toggle Visibility
        container.read(documentNodesProvider.notifier).toggleVisibility([
          'node_1',
        ]);
        expect(
          container
              .read(documentNodesProvider)
              .firstWhere((n) => n.id == 'node_1')
              .visible,
          isFalse,
        );

        // Test Send to Back / Bring to Front
        container.read(documentNodesProvider.notifier).bringToFront('node_1');
        expect(container.read(documentNodesProvider).last.id, 'node_1');
      },
    );

    testWidgets('keeps the context menu mounted while its popover hides', (
      tester,
    ) async {
      await tester.pumpWidget(testApp(const Scaffold(body: SizedBox.expand())));
      await tester.pump();

      final context = tester.element(find.byType(Scaffold));
      final menuFuture = showUiContextMenu<String>(
        context: context,
        position: const Offset(40, 40),
        semanticsLabel: 'Canvas context menu',
        items: [
          const UiMenuAction<String>(
            value: 'duplicate',
            label: 'Duplicate',
            icon: LucideIcons.copy,
          ),
        ],
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpAndSettle();

      expect(find.text('Duplicate'), findsOneWidget);
      await tester.tap(find.text('Duplicate'));
      await tester.pump();

      expect(find.text('Duplicate'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.text('Duplicate'), findsNothing);
      expect(await menuFuture, 'duplicate');

      final dismissedMenuFuture = showUiContextMenu<String>(
        context: context,
        position: const Offset(40, 40),
        semanticsLabel: 'Canvas context menu',
        items: [
          const UiMenuAction<String>(
            value: 'duplicate',
            label: 'Duplicate',
            icon: LucideIcons.copy,
          ),
        ],
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpAndSettle();

      await tester.tapAt(const Offset(300, 300));
      await tester.pump();
      expect(find.text('Duplicate'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.text('Duplicate'), findsNothing);
      expect(await dismissedMenuFuture, isNull);
    });

    test('z-order actions use visual order when state list is unsorted', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final back = CanvasNode(
        id: 'back',
        type: NodeType.rectangle,
        x: 0,
        y: 0,
        width: 100,
        height: 100,
        zIndex: 0,
        payload: ShapePayload(),
      );
      final middle = CanvasNode(
        id: 'middle',
        type: NodeType.rectangle,
        x: 0,
        y: 0,
        width: 100,
        height: 100,
        zIndex: 1,
        payload: ShapePayload(),
      );
      final front = CanvasNode(
        id: 'front',
        type: NodeType.rectangle,
        x: 0,
        y: 0,
        width: 100,
        height: 100,
        zIndex: 2,
        payload: ShapePayload(),
      );

      // The persisted list order can differ from the visual z-order.
      container.read(documentNodesProvider.notifier).setNodes([
        front,
        back,
        middle,
      ]);

      List<String> visualOrder() {
        final ordered = container.read(documentNodesProvider).toList()
          ..sort((a, b) => a.zIndex.compareTo(b.zIndex));
        return ordered.map((node) => node.id).toList();
      }

      expect(visualOrder(), ['back', 'middle', 'front']);

      container.read(documentNodesProvider.notifier).sendBackward('front');
      expect(visualOrder(), ['back', 'front', 'middle']);

      container.read(documentNodesProvider.notifier).bringForward('front');
      expect(visualOrder(), ['back', 'middle', 'front']);

      container.read(documentNodesProvider.notifier).sendToBack('front');
      expect(visualOrder(), ['front', 'back', 'middle']);

      container.read(documentNodesProvider.notifier).bringToFront('front');
      expect(visualOrder(), ['back', 'middle', 'front']);
    });

    testWidgets('renders live nodes in the same z-order as the canvas', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          child: testApp(
            const CanvasScreen(
              projectId: 'z-order-render-test',
              readOnly: true,
            ),
          ),
        ),
      );
      await tester.pump();

      final container = ProviderScope.containerOf(
        tester.element(find.byType(CanvasScreen)),
      );
      final shape = CanvasNode(
        id: 'shape-front',
        type: NodeType.rectangle,
        x: 80,
        y: 80,
        width: 220,
        height: 160,
        zIndex: 1,
        payload: ShapePayload(),
      );
      final map = CanvasNode(
        id: 'map-back',
        type: NodeType.mapCard,
        x: 120,
        y: 100,
        width: 220,
        height: 160,
        zIndex: 0,
        payload: MapPayload(locationTitle: '', address: ''),
      );
      container.read(documentNodesProvider.notifier).setNodes([shape, map]);
      await tester.pump();

      List<String> layerIds() {
        final stack = tester.widget<Stack>(
          find.byKey(const ValueKey('canvas-render-stack')),
        );
        return stack.children
            .whereType<Positioned>()
            .map((child) => child.key)
            .whereType<ValueKey<String>>()
            .where((key) => key.value.startsWith('canvas-node-layer-'))
            .map((key) => key.value)
            .toList();
      }

      expect(layerIds(), [
        'canvas-node-layer-map-back',
        'canvas-node-layer-shape-front',
      ]);
      expect(find.byType(MapLocationPreview), findsOneWidget);

      container.read(documentNodesProvider.notifier).bringToFront('map-back');
      await tester.pump();

      expect(layerIds(), [
        'canvas-node-layer-shape-front',
        'canvas-node-layer-map-back',
      ]);
    });

    testWidgets(
      'empty-canvas context menu shows grouped actions, quick-insert strip, and desktop flyout submenu without overflow',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          testApp(const Scaffold(body: SizedBox.expand())),
        );
        await tester.pump();

        final context = tester.element(find.byType(Scaffold));
        final actionFuture = showEmptyCanvasContextMenu(
          context: context,
          position: const Offset(1180, 740),
          data: const CanvasEmptyContextMenuData(
            canPaste: true,
            canUndo: true,
            canRedo: false,
            canSelectAll: true,
            canZoomToFit: true,
            gridVisible: true,
            rulersVisible: false,
            zoom: 1.25,
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('Note'), findsOneWidget);
        expect(find.text('Shape'), findsOneWidget);
        expect(find.text('Insert element'), findsOneWidget);
        expect(find.text('Templates'), findsOneWidget);
        expect(find.text('Paste here'), findsOneWidget);
        expect(find.text('Select all'), findsOneWidget);
        expect(find.text('Show grid'), findsOneWidget);
        expect(find.text('125%'), findsOneWidget);

        await tester.tap(find.text('Insert element'));
        await tester.pumpAndSettle();

        expect(find.text('Math Card'), findsOneWidget);
        expect(find.text('Table Matrix'), findsOneWidget);
        await tester.tap(find.text('Table Matrix'));
        await tester.pumpAndSettle();

        expect(await actionFuture, CanvasEmptyContextAction.addTableGrid);
      },
    );

    testWidgets(
      'empty-canvas context menu switches to inline drilldown on narrow screens and supports Back navigation',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          testApp(const Scaffold(body: SizedBox.expand())),
        );
        await tester.pump();

        final context = tester.element(find.byType(Scaffold));
        final actionFuture = showEmptyCanvasContextMenu(
          context: context,
          position: const Offset(200, 300),
          data: const CanvasEmptyContextMenuData(),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Templates'));
        await tester.pumpAndSettle();
        expect(find.text('Insert Flowchart Template'), findsOneWidget);
        expect(find.text('Paste here'), findsNothing);

        await tester.tap(find.text('Templates'));
        await tester.pumpAndSettle();
        expect(find.text('Paste here'), findsOneWidget);

        await tester.tap(find.text('Note'));
        await tester.pumpAndSettle();
        expect(await actionFuture, CanvasEmptyContextAction.addStickyNote);
      },
    );

    testWidgets(
      'right-clicking empty CanvasEditorSurface spawns node at pointer and toggles grid cleanly',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final container = ProviderContainer();
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: testApp(
              const CanvasEditorSurface(
                projectId: 'empty-context-menu-qa',
                services: CanvasEditorServices.embedded,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final canvasFinder = find.byType(CanvasEditorSurface);
        final center = tester.getCenter(canvasFinder);

        final rightClick1 = await tester.startGesture(
          center,
          kind: PointerDeviceKind.mouse,
          buttons: kSecondaryMouseButton,
        );
        await rightClick1.up();
        await tester.pumpAndSettle();

        expect(find.text('Insert element'), findsOneWidget);
        await tester.tap(find.text('Note'));
        await tester.pumpAndSettle();

        final nodes = container.read(documentNodesProvider);
        expect(nodes.length, 1);
        expect(nodes.first.type, NodeType.stickyNote);

        // Right-click a cleared spot well away from the spawned note to toggle grid.
        final clearPoint = center + const Offset(260, 180);
        final rightClick2 = await tester.startGesture(
          clearPoint,
          kind: PointerDeviceKind.mouse,
          buttons: kSecondaryMouseButton,
        );
        await rightClick2.up();
        await tester.pumpAndSettle();

        expect(find.text('Show grid'), findsOneWidget);
        final beforeGrid = container
            .read(canvasPrecisionProvider('empty-context-menu-qa'))
            .gridVisible;
        await tester.tap(find.text('Show grid'));
        await tester.pumpAndSettle();

        expect(
          container
              .read(canvasPrecisionProvider('empty-context-menu-qa'))
              .gridVisible,
          !beforeGrid,
        );
      },
    );

    test(
      'CanvasNodeToolMetadata covers every NodeType with non-empty labels',
      () {
        for (final type in NodeType.values) {
          final node = CanvasNode(
            id: 'meta-${type.name}',
            type: type,
            x: 0,
            y: 0,
            width: 120,
            height: 80,
            payload: ShapePayload(),
          );
          expect(
            CanvasNodeToolMetadata.labelForNode(node),
            isNotEmpty,
            reason: type.name,
          );
          expect(
            CanvasNodeToolMetadata.iconForNode(node),
            isNotNull,
            reason: type.name,
          );
        }
      },
    );

    testWidgets(
      'node context menu adapts options per tool and renders Arrange flyout cleanly',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          testApp(const Scaffold(body: SizedBox.expand())),
        );
        await tester.pump();
        final context = tester.element(find.byType(Scaffold));

        // 1. Curved arrow exposes arrow-specific controls + Reset Rotation.
        final arrow = CanvasNode(
          id: 'arrow-ctx',
          type: NodeType.arrow,
          x: 100,
          y: 100,
          width: 220,
          height: 60,
          rotation: math.pi / 4,
          payload: ShapePayload(lineRouting: LineRouting.curved),
        );
        final arrowFuture = showNodeContextMenu(
          context: context,
          position: const Offset(1150, 720),
          data: CanvasNodeContextMenuData(
            node: arrow,
            selectedCount: 1,
            worldBounds: const Rect.fromLTWH(100, 100, 220, 60),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('Arrow'), findsOneWidget);
        expect(find.text('220×60'), findsOneWidget);
        expect(find.text('Edit Arrow Label'), findsOneWidget);
        expect(find.text('Flip Direction'), findsOneWidget);
        expect(find.text('Switch Line Style'), findsOneWidget);
        expect(find.text('Reset Rotation'), findsOneWidget);
        expect(find.text('45°'), findsOneWidget);

        await tester.tap(find.text('Arrange'));
        await tester.pumpAndSettle();
        expect(find.text('Bring to Front'), findsOneWidget);
        await tester.tap(find.text('Bring to Front'));
        await tester.pumpAndSettle();
        expect(
          await arrowFuture,
          const CanvasNodeContextResult(CanvasNodeContextAction.bringToFront),
        );

        // 2. Image exposes Crop Image instead of generic Rename/Edit Text.
        final imageNode = CanvasNode(
          id: 'img-ctx',
          type: NodeType.image,
          x: 0,
          y: 0,
          width: 300,
          height: 200,
          payload: ImagePayload(),
        );
        final imageFuture = showNodeContextMenu(
          context: context,
          position: const Offset(120, 120),
          data: CanvasNodeContextMenuData(
            node: imageNode,
            selectedCount: 1,
            worldBounds: imageNode.bounds,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Crop Image'), findsOneWidget);
        expect(find.text('Flip Direction'), findsNothing);
        await tester.tap(find.text('Crop Image'));
        await tester.pumpAndSettle();
        expect(
          await imageFuture,
          const CanvasNodeContextResult(CanvasNodeContextAction.cropImage),
        );

        // 3. FlipCard and CodeBlock adapt their primary tool actions.
        final flipCard = CanvasNode(
          id: 'flip-ctx',
          type: NodeType.flipCard,
          x: 0,
          y: 0,
          width: 240,
          height: 160,
          payload: FlipCardPayload(isFlipped: false),
        );
        final flipFuture = showNodeContextMenu(
          context: context,
          position: const Offset(120, 120),
          data: CanvasNodeContextMenuData(
            node: flipCard,
            selectedCount: 1,
            worldBounds: flipCard.bounds,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Edit Card Text'), findsOneWidget);
        expect(find.text('Flip to Back'), findsOneWidget);
        await tester.tap(find.text('Flip to Back'));
        await tester.pumpAndSettle();
        expect(
          await flipFuture,
          const CanvasNodeContextResult(CanvasNodeContextAction.flipCardSide),
        );

        final drawingPaper = CanvasNode(
          id: 'paper-ctx',
          type: NodeType.drawingPaper,
          name: 'Ink Sheet',
          x: 0,
          y: 0,
          width: 600,
          height: 400,
          payload: DrawingPaperPayload(),
        );
        final paperFuture = showNodeContextMenu(
          context: context,
          position: const Offset(120, 120),
          data: CanvasNodeContextMenuData(
            node: drawingPaper,
            selectedCount: 1,
            worldBounds: drawingPaper.bounds,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Ink Sheet'), findsOneWidget);
        expect(find.text('Open Drawing Studio'), findsOneWidget);
        expect(find.text('Add Adjacent Page'), findsOneWidget);
        await tester.tap(find.text('Open Drawing Studio'));
        await tester.pumpAndSettle();
        expect(
          await paperFuture,
          const CanvasNodeContextResult(
            CanvasNodeContextAction.openDrawingStudio,
          ),
        );
      },
    );

    testWidgets(
      'node context menu supports narrow drill-down and multi-selection clustering',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          testApp(const Scaffold(body: SizedBox.expand())),
        );
        await tester.pump();
        final context = tester.element(find.byType(Scaffold));

        final comp = CanvasNode(
          id: 'comp-ctx',
          type: NodeType.component,
          x: 0,
          y: 0,
          width: 240,
          height: 120,
          payload: ComponentPayload(
            masterComponentId: 'comp-ctx',
            componentName: 'Button',
          ),
        );
        final multiFuture = showNodeContextMenu(
          context: context,
          position: const Offset(180, 260),
          data: CanvasNodeContextMenuData(
            node: comp,
            selectedCount: 2,
            worldBounds: comp.bounds,
            canCluster: true,
            clusterOptions: const [
              CanvasNodeClusterOption(name: 'topic', label: 'Cluster by Topic'),
            ],
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('2 elements selected'), findsOneWidget);
        expect(find.text('Group Selection'), findsOneWidget);
        expect(find.text('Delete (2)'), findsOneWidget);

        await tester.tap(find.text('Smart Cluster'));
        await tester.pumpAndSettle();
        expect(find.text('Cluster by Topic'), findsOneWidget);
        expect(find.text('Group Selection'), findsNothing);

        await tester.tap(find.text('Cluster by Topic'));
        await tester.pumpAndSettle();
        expect(
          await multiFuture,
          const CanvasNodeContextResult(
            CanvasNodeContextAction.clusterBy,
            clusterModeName: 'topic',
          ),
        );
      },
    );

    testWidgets(
      'right-clicking a tilted node on CanvasEditorSurface shows tool menu and resets rotation',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final container = ProviderContainer();
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: testApp(
              const CanvasEditorSurface(
                projectId: 'node-context-menu-qa',
                services: CanvasEditorServices.embedded,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final triangle = CanvasNode(
          id: 'tri-node-1',
          type: NodeType.rectangle,
          x: 200,
          y: 180,
          width: 180,
          height: 140,
          rotation: math.pi / 6,
          payload: ShapePayload(diagramShapeId: 'triangle'),
        );
        container.read(documentNodesProvider.notifier).setNodes([triangle]);
        container.read(selectionProvider.notifier).select(triangle.id);
        await tester.pump();

        final canvasFinder = find.byKey(
          const ValueKey('canvas-pointer-surface'),
        );
        final topLeft = tester.getTopLeft(canvasFinder);
        final vp = container.read(viewportProvider);
        final center =
            topLeft +
            Offset(
              vp.x + (triangle.x + triangle.width / 2) * vp.zoom,
              vp.y + (triangle.y + triangle.height / 2) * vp.zoom,
            );

        final rightClick = await tester.startGesture(
          center,
          kind: PointerDeviceKind.mouse,
          buttons: kSecondaryMouseButton,
        );
        await rightClick.up();
        await tester.pumpAndSettle();

        expect(find.text('Triangle'), findsAtLeastNWidgets(1));
        expect(find.text('Edit Shape Label'), findsOneWidget);
        expect(find.text('Reset Rotation'), findsOneWidget);

        await tester.tap(find.text('Reset Rotation'));
        await tester.pumpAndSettle();

        final updated = container
            .read(documentNodesProvider)
            .firstWhere((n) => n.id == triangle.id);
        expect(updated.rotation, 0.0);
      },
    );

    testWidgets(
      'node context menu exposes Open in Notes Vault for linked documents and Send Selection to Note',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          testApp(const Scaffold(body: SizedBox.expand())),
        );
        await tester.pump();
        final context = tester.element(find.byType(Scaffold));

        final linkedNote = WorkspaceNote(
          id: 'ctx-linked-note-1',
          ownerUserId: 'user-1',
          title: 'Linked Context Spec',
          markdownContent: '# Spec',
          createdAt: DateTime.utc(2026, 10, 11),
          updatedAt: DateTime.utc(2026, 10, 11),
        );
        final docNode = NotesCanvasBridge.noteToDocumentCanvasNode(
          note: linkedNote,
          center: const Offset(300, 300),
        );

        final linkedFuture = showNodeContextMenu(
          context: context,
          position: const Offset(160, 160),
          data: CanvasNodeContextMenuData(
            node: docNode,
            selectedCount: 1,
            worldBounds: docNode.bounds,
            canSendToNote: true,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Open in Notes Vault'), findsOneWidget);
        expect(find.text('Send Selection to Note'), findsOneWidget);
        await tester.tap(find.text('Open in Notes Vault'));
        await tester.pumpAndSettle();
        expect(
          await linkedFuture,
          const CanvasNodeContextResult(CanvasNodeContextAction.openLinkedNote),
        );

        final sendSingleFuture = showNodeContextMenu(
          context: context,
          position: const Offset(160, 160),
          data: CanvasNodeContextMenuData(
            node: docNode,
            selectedCount: 1,
            worldBounds: docNode.bounds,
            canSendToNote: true,
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Send Selection to Note'));
        await tester.pumpAndSettle();
        expect(
          await sendSingleFuture,
          const CanvasNodeContextResult(CanvasNodeContextAction.sendToNote),
        );

        final multiFuture = showNodeContextMenu(
          context: context,
          position: const Offset(160, 160),
          data: CanvasNodeContextMenuData(
            node: docNode,
            selectedCount: 2,
            worldBounds: docNode.bounds,
            canSendToNote: true,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Send Selection to Note'), findsOneWidget);
        await tester.tap(find.text('Send Selection to Note'));
        await tester.pumpAndSettle();
        expect(
          await multiFuture,
          const CanvasNodeContextResult(CanvasNodeContextAction.sendToNote),
        );

        // Read-only or canSendToNote=false hides Send Selection to Note.
        final readOnlyFuture = showNodeContextMenu(
          context: context,
          position: const Offset(160, 160),
          data: CanvasNodeContextMenuData(
            node: docNode,
            selectedCount: 1,
            worldBounds: docNode.bounds,
            readOnly: true,
            canSendToNote: false,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Open in Notes Vault'), findsOneWidget);
        expect(find.text('Send Selection to Note'), findsNothing);
        Navigator.of(context).pop();
        await tester.pumpAndSettle();
        await readOnlyFuture;
      },
    );
  });
}
