import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/connector_edge.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_services.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_surface.dart';
import 'package:varian/features/canvas/state/document_edges_provider.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/selection_provider.dart';
import 'package:varian/features/canvas/state/tool_provider.dart';
import 'package:varian/features/canvas/utils/connector_router.dart';
import 'package:varian/features/canvas/utils/hit_tester.dart';

import '../../test_app.dart';

void main() {
  group('Unified Shapes & Magnetic Arrow Binding', () {
    test(
      'CanvasEdge preserves normalized anchors across JSON serialization',
      () {
        const edge = CanvasEdge(
          id: 'edge-norm-1',
          sourceNodeId: 'a',
          sourceAnchor: AnchorPosition.top,
          sourceNormalizedAnchor: Offset(0.35, 0.52),
          targetNodeId: 'b',
          targetAnchor: AnchorPosition.bottom,
          targetNormalizedAnchor: Offset(0.8, 0.2),
          routing: ConnectorRouting.straight,
        );

        final restored = CanvasEdge.fromJson(edge.toJson());
        expect(restored.sourceNormalizedAnchor, const Offset(0.35, 0.52));
        expect(restored.targetNormalizedAnchor, const Offset(0.8, 0.2));
        expect(restored.routing, ConnectorRouting.straight);
      },
    );

    test(
      'ConnectorRouter clips interior normalized anchors flush to shape boundaries',
      () {
        final rectNode = CanvasNode(
          id: 'rect-1',
          type: NodeType.rectangle,
          x: 100,
          y: 200,
          width: 200,
          height: 100,
          payload: ShapePayload(diagramShapeId: 'rectangle'),
        );
        final diamondNode = CanvasNode(
          id: 'dia-1',
          type: NodeType.diamond,
          x: 100,
          y: 0,
          width: 200,
          height: 100,
          payload: ShapePayload(diagramShapeId: 'flowchart.decision'),
        );
        const edge = CanvasEdge(
          id: 'bound-edge',
          sourceNodeId: 'rect-1',
          sourceAnchor: AnchorPosition.top,
          sourceNormalizedAnchor: Offset(0.5, 0.5),
          targetNodeId: 'dia-1',
          targetAnchor: AnchorPosition.bottom,
          targetNormalizedAnchor: Offset(0.5, 0.5),
          routing: ConnectorRouting.straight,
        );
        final nodeMap = {'rect-1': rectNode, 'dia-1': diamondNode};
        final geom = ConnectorRouter.resolvedGeometry(edge, nodeMap)!;

        // Logical handles sit at node centers (0.5, 0.5).
        expect(geom.logicalStart, const Offset(200, 250));
        expect(geom.logicalEnd, const Offset(200, 50));
        expect(geom.sourceClipped, isTrue);
        expect(geom.targetClipped, isTrue);

        // Clipped endpoints land flush on the top of rectNode (y=200) and bottom of diamondNode (~y=98.2..100).
        expect(geom.clippedStart.dx, closeTo(200, 0.5));
        expect(geom.clippedStart.dy, closeTo(200, 0.5));
        expect(geom.clippedEnd.dx, closeTo(200, 0.5));
        expect(geom.clippedEnd.dy, closeTo(99, 2.0));
      },
    );

    test(
      'ConnectorRouter.findSnapTarget snaps ports and interior centers while honoring exclusion',
      () {
        final box = CanvasNode(
          id: 'box-1',
          type: NodeType.rectangle,
          x: 100,
          y: 100,
          width: 200,
          height: 100,
          payload: ShapePayload(),
        );

        // Near center snaps dead center (0.5, 0.5).
        final centerSnap = ConnectorRouter.findSnapTarget([
          box,
        ], const Offset(204, 152))!;
        expect(centerSnap.nodeId, 'box-1');
        expect(centerSnap.normalizedAnchor, const Offset(0.5, 0.5));
        expect(centerSnap.snapPoint, const Offset(200, 150));

        // Near left border snaps cleanly to left perimeter port.
        final leftSnap = ConnectorRouter.findSnapTarget([
          box,
        ], const Offset(104, 150))!;
        expect(leftSnap.anchor, AnchorPosition.left);
        expect(leftSnap.normalizedAnchor, const Offset(0.0, 0.5));
        expect(leftSnap.isBorder, isTrue);

        // Excluding box-1 returns null.
        expect(
          ConnectorRouter.findSnapTarget(
            [box],
            const Offset(200, 150),
            excludeNodeId: 'box-1',
          ),
          isNull,
        );
      },
    );

    testWidgets(
      'Shape Morpher morphs Rectangle to Diamond/Star via floating bar while preserving label, style & attached edges',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 860);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final shape = CanvasNode(
          id: 'morph-shape-1',
          type: NodeType.rectangle,
          x: 240,
          y: 240,
          width: 180,
          height: 100,
          payload: ShapePayload(
            label: 'Auth Gateway',
            fill: const Color(0xFFDBEAFE),
            stroke: const Color(0xFF2563EB),
            strokeWidth: 2.5,
          ),
        );
        const edge = CanvasEdge(
          id: 'morph-edge-1',
          sourceNodeId: 'morph-shape-1',
          sourceNormalizedAnchor: Offset(1.0, 0.5),
          targetPoint: Offset(620, 290),
          routing: ConnectorRouting.straight,
        );

        final container = ProviderContainer();
        addTearDown(container.dispose);
        container.read(documentNodesProvider.notifier).setNodes([shape]);
        container.read(documentEdgesProvider.notifier).setEdges([edge]);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: testApp(
              const CanvasEditorSurface(
                projectId: 'unified-shape-morph-test',
                services: CanvasEditorServices.embedded,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        container.read(selectionProvider.notifier).select(shape.id);
        await tester.pumpAndSettle();

        final morphTrigger = find.byKey(
          const ValueKey('right-style-shape-type-trigger'),
        );
        expect(morphTrigger, findsOneWidget);
        await tester.tap(morphTrigger);
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('shape-preset-morpher-popover')),
          findsOneWidget,
        );

        await tester.enterText(
          find.byKey(const ValueKey('shape-morpher-search')),
          'Decision',
        );
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const ValueKey('shape-morpher-option-flowchart.decision')),
        );
        await tester.pumpAndSettle();

        final morphed = container.read(documentNodesProvider).single;
        expect(morphed.id, shape.id);
        expect(morphed.type, NodeType.diamond);
        final payload = morphed.payload as ShapePayload;
        expect(payload.diagramShapeId, 'flowchart.decision');
        expect(payload.label, 'Auth Gateway');
        expect(payload.fill, const Color(0xFFDBEAFE));
        expect(payload.stroke, const Color(0xFF2563EB));
        expect(
          container.read(documentEdgesProvider).single.sourceNodeId,
          shape.id,
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Dragging Arrow tool from shape to shape creates a bound edge, exposes Edge floating bar, and updates on node drag',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 860);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final sourceShape = CanvasNode(
          id: 'src-box',
          type: NodeType.rectangle,
          x: 200,
          y: 260,
          width: 140,
          height: 80,
          payload: ShapePayload(label: 'Source'),
        );
        final targetShape = CanvasNode(
          id: 'dst-box',
          type: NodeType.rectangle,
          x: 520,
          y: 260,
          width: 140,
          height: 80,
          payload: ShapePayload(label: 'Target'),
        );

        final container = ProviderContainer();
        addTearDown(container.dispose);
        container.read(documentNodesProvider.notifier).setNodes([
          sourceShape,
          targetShape,
        ]);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: testApp(
              const CanvasEditorSurface(
                projectId: 'arrow-bind-test',
                services: CanvasEditorServices.embedded,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        container.read(activeToolProvider.notifier).setTool(CanvasTool.arrow);
        await tester.pump();

        final pointerSurface = find.byKey(
          const ValueKey('canvas-pointer-surface'),
        );
        final topLeft = tester.getTopLeft(pointerSurface);
        final startScreen = topLeft + sourceShape.bounds.center;
        final endScreen = topLeft + targetShape.bounds.center;

        final drag = await tester.startGesture(startScreen);
        await drag.moveBy(const Offset(32, 0));
        await tester.pump();
        await drag.moveTo(endScreen);
        await tester.pump();
        await drag.up();
        await tester.pumpAndSettle();

        final edges = container.read(documentEdgesProvider);
        expect(edges.length, 1);
        final boundEdge = edges.single;
        expect(boundEdge.sourceNodeId, 'src-box');
        expect(boundEdge.targetNodeId, 'dst-box');
        expect(boundEdge.sourceNormalizedAnchor, const Offset(0.5, 0.5));
        expect(boundEdge.targetNormalizedAnchor, const Offset(0.5, 0.5));

        // Bound edge is selected cleanly and shows Right Style Panel for Arrows.
        expect(
          find.byKey(const ValueKey('canvas-right-style-panel')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('right-style-edge-routing')),
          findsOneWidget,
        );

        // Moving targetShape dynamically updates the bound edge geometry flush to the new perimeter.
        final movedTarget = targetShape.copyWith(y: 420);
        container.read(documentNodesProvider.notifier).updateNode(movedTarget);
        await tester.pumpAndSettle();

        final nodeMap = {
          for (final n in container.read(documentNodesProvider)) n.id: n,
        };
        final updatedGeom = ConnectorRouter.resolvedGeometry(
          container.read(documentEdgesProvider).single,
          nodeMap,
        )!;
        expect(updatedGeom.logicalEnd, movedTarget.bounds.center);
        expect(
          updatedGeom.clippedEnd.dx,
          lessThan(movedTarget.x + movedTarget.width),
        );
        expect(updatedGeom.clippedEnd.dy, closeTo(420, 12));
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Single-click Text tool creates default-sized text node on canvas',
      (tester) async {
        tester.view.physicalSize = const Size(1400, 1000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final container = ProviderContainer();
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: testApp(
              const CanvasEditorSurface(
                projectId: 'single-click-text-test',
                services: CanvasEditorServices.embedded,
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        container.read(activeToolProvider.notifier).setTool(CanvasTool.text);
        await tester.pump();

        final pointerSurface = find.byKey(
          const ValueKey('canvas-pointer-surface'),
        );
        final topLeft = tester.getTopLeft(pointerSurface);
        final gesture = await tester.startGesture(
          topLeft + const Offset(400, 350),
        );
        await tester.pump();
        await gesture.up();
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pump();

        final nodes = container.read(documentNodesProvider);
        expect(nodes, hasLength(1));
        final textNode = nodes.single;
        expect(textNode.type, NodeType.text);
        expect((textNode.payload as TextPayload).text, isEmpty);
        expect(find.text('Hello Canvas'), findsNothing);
        expect(
          find.byKey(const ValueKey('inline-text-formatting-quick-bar')),
          findsNothing,
        );
        expect(textNode.width, 160);
        expect(textNode.height, inInclusiveRange(24.0, 48.0));
        expect(textNode.x, closeTo(320, 1.0));
        expect(textNode.y, closeTo(330, 1.0));
        expect(container.read(selectionProvider), contains(textNode.id));

        final inlineFieldFinder = find.byType(TextField);
        expect(inlineFieldFinder, findsOneWidget);
        final inlineField = tester.widget<TextField>(inlineFieldFinder);
        expect(inlineField.controller?.text, isEmpty);
        expect(inlineField.controller?.selection.isCollapsed, isTrue);
        expect(inlineField.showCursor, isTrue);

        // Selection box is suppressed on canvas while actively editing standalone Text.
        final matchingPainters = tester
            .widgetList<CustomPaint>(find.byType(CustomPaint))
            .map((w) => w.painter)
            .whereType<dynamic>()
            .where((p) => p.runtimeType.toString() == 'CanvasPainter')
            .where((p) => p.editingNodeId == textNode.id)
            .toList();
        expect(matchingPainters, isNotEmpty);

        // Typing commits actual user text cleanly.
        await tester.enterText(inlineFieldFinder, 'Clean Canvas Copy');
        await tester.pump();
        expect(
          (container.read(documentNodesProvider).single.payload as TextPayload)
              .text,
          'Clean Canvas Copy',
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Multi-click Arrow creates curved polyline edge and attaches to frame border & any node',
      (tester) async {
        tester.view.physicalSize = const Size(1400, 1000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final frameNode = CanvasNode(
          id: 'frame-attach',
          type: NodeType.frame,
          x: 200,
          y: 220,
          width: 180,
          height: 160,
          payload: FramePayload(name: 'Section Frame'),
        );
        final textNode = CanvasNode(
          id: 'text-attach',
          type: NodeType.text,
          x: 580,
          y: 360,
          width: 160,
          height: 40,
          payload: TextPayload(text: 'Target Label'),
        );

        final container = ProviderContainer();
        addTearDown(container.dispose);
        container.read(documentNodesProvider.notifier).setNodes([
          frameNode,
          textNode,
        ]);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: testApp(
              const CanvasEditorSurface(
                projectId: 'multi-click-arrow-test',
                services: CanvasEditorServices.embedded,
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        container.read(activeToolProvider.notifier).setTool(CanvasTool.arrow);
        await tester.pump();

        final pointerSurface = find.byKey(
          const ValueKey('canvas-pointer-surface'),
        );
        final topLeft = tester.getTopLeft(pointerSurface);

        Future<void> singleCanvasTap(Offset screenPos) async {
          final g = await tester.startGesture(screenPos);
          await tester.pump();
          await g.up();
          await tester.pump(const Duration(milliseconds: 300));
          await tester.pump(const Duration(milliseconds: 300));
          await tester.pump();
        }

        // Point 1: frame right border (380, 300)
        await singleCanvasTap(topLeft + const Offset(380, 300));

        // Point 2: intermediate bend vertex (440, 220)
        await singleCanvasTap(topLeft + const Offset(440, 220));

        // Point 3: intermediate bend vertex (500, 440)
        await singleCanvasTap(topLeft + const Offset(500, 440));

        // Point 4: target text node center, then double-tap same spot to finish
        final targetTap = topLeft + textNode.bounds.center;
        final g4a = await tester.startGesture(targetTap);
        await tester.pump();
        await g4a.up();
        await tester.pump(const Duration(milliseconds: 50));
        final g4b = await tester.startGesture(targetTap);
        await tester.pump();
        await g4b.up();
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pump();

        final edges = container.read(documentEdgesProvider);
        expect(edges, hasLength(1));
        final edge = edges.single;
        expect(edge.sourceNodeId, 'frame-attach');
        expect(edge.targetNodeId, 'text-attach');
        expect(edge.routing, ConnectorRouting.curved);
        expect(edge.waypoints, hasLength(2));
        expect(edge.endMarker, LineMarker.arrow);

        // Curved route path bends smoothly away from straight chord around waypoints.
        final path = ConnectorRouter.routeEdge(
          const Offset(380, 300),
          edge.sourceAnchor,
          textNode.bounds.center,
          edge.targetAnchor,
          edge.routing,
          waypoints: edge.waypoints,
        );
        final metric = path.computeMetrics().single;
        final sampleMid = metric
            .getTangentForOffset(metric.length * 0.5)!
            .position;
        expect(
          sampleMid,
          isNot(
            Offset.lerp(const Offset(380, 300), textNode.bounds.center, 0.5),
          ),
        );
        expect(tester.takeException(), isNull);
      },
    );

    test(
      'CanvasHitTester.hitTestMarqueeEdges matches curved edges intersecting marquee',
      () {
        const curved = CanvasEdge(
          id: 'curved-1',
          sourcePoint: Offset(100, 100),
          targetPoint: Offset(100, 340),
          waypoints: [Offset(260, 160), Offset(140, 240)],
          routing: ConnectorRouting.curved,
        );
        const distant = CanvasEdge(
          id: 'distant-1',
          sourcePoint: Offset(800, 800),
          targetPoint: Offset(900, 900),
          routing: ConnectorRouting.straight,
        );
        final hits = CanvasHitTester.hitTestMarqueeEdges(
          const [curved, distant],
          const {},
          const Rect.fromLTWH(80, 80, 240, 280),
        );
        expect(hits.map((e) => e.id), ['curved-1']);

        // Empty corner inside U/zig-zag curve's bounding box does not false-positive.
        final miss = CanvasHitTester.hitTestMarqueeEdges(
          const [curved],
          const {},
          const Rect.fromLTWH(102, 260, 12, 12),
        );
        expect(miss, isEmpty);
      },
    );

    testWidgets(
      'Marquee drag selects curved multi-point CanvasEdge and dragging shaft moves whole arrow',
      (tester) async {
        tester.view.physicalSize = const Size(1400, 1000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        const zigZag = CanvasEdge(
          id: 'zigzag-1',
          sourcePoint: Offset(360, 220),
          targetPoint: Offset(380, 440),
          waypoints: [Offset(520, 260), Offset(360, 320), Offset(520, 380)],
          routing: ConnectorRouting.curved,
          endMarker: LineMarker.arrow,
        );

        final container = ProviderContainer();
        addTearDown(container.dispose);
        container.read(documentEdgesProvider.notifier).setEdges([zigZag]);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: testApp(
              const CanvasEditorSurface(
                projectId: 'edge-marquee-and-move-test',
                services: CanvasEditorServices.embedded,
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        final pointerSurface = find.byKey(
          const ValueKey('canvas-pointer-surface'),
        );
        final topLeft = tester.getTopLeft(pointerSurface);

        // 1. Marquee drag surrounding the entire curved zig-zag arrow
        final marqueeDrag = await tester.startGesture(
          topLeft + const Offset(300, 180),
        );
        await tester.pump();
        await marqueeDrag.moveBy(const Offset(40, 40));
        await tester.pump();
        await marqueeDrag.moveTo(topLeft + const Offset(580, 480));
        await tester.pump();
        await marqueeDrag.up();
        await tester.pumpAndSettle();

        expect(container.read(selectionProvider), contains('zigzag-1'));

        // 2. Drag the selected arrow shaft directly (away from endpoint/waypoint handles)
        final shaftPoint = ConnectorRouter.pointOnPath(
          ConnectorRouter.clippedPathForEdge(zigZag, const {})!,
          0.12,
        )!;
        final moveDrag = await tester.startGesture(topLeft + shaftPoint);
        await tester.pump();
        await moveDrag.moveBy(const Offset(24, 0));
        await tester.pump();
        await moveDrag.moveBy(const Offset(60, 40));
        await tester.pump();
        await moveDrag.moveBy(const Offset(10, 5));
        await tester.pump();
        await moveDrag.up();
        await tester.pumpAndSettle();

        final moved = container.read(documentEdgesProvider).single;
        expect(moved.sourcePoint!.dx, greaterThan(zigZag.sourcePoint!.dx + 40));
        expect(moved.sourcePoint!.dy, greaterThan(zigZag.sourcePoint!.dy + 20));
        expect(moved.targetPoint!.dx, greaterThan(zigZag.targetPoint!.dx + 40));
        expect(moved.targetPoint!.dy, greaterThan(zigZag.targetPoint!.dy + 20));
        for (var i = 0; i < moved.waypoints.length; i++) {
          expect(
            moved.waypoints[i].dx - zigZag.waypoints[i].dx,
            closeTo(moved.sourcePoint!.dx - zigZag.sourcePoint!.dx, 0.5),
          );
          expect(
            moved.waypoints[i].dy - zigZag.waypoints[i].dy,
            closeTo(moved.sourcePoint!.dy - zigZag.sourcePoint!.dy, 0.5),
          );
        }

        // 3. Undo restores original coordinates cleanly in one step
        container.read(documentNodesProvider.notifier).undo();
        await tester.pump();
        final restored = container.read(documentEdgesProvider).single;
        expect(restored.sourcePoint, zigZag.sourcePoint);
        expect(restored.targetPoint, zigZag.targetPoint);
        expect(restored.waypoints, zigZag.waypoints);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
