import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/app/theme.dart';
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

    test(
      'ShapePayload preserves dual endpoint bindings across JSON, clone, and explicit clear',
      () {
        final original = ShapePayload(
          lineRouting: LineRouting.curved,
          curveDepth: 0.35,
          endMarker: LineMarker.arrow,
          startBindingNodeId: 'tool-a',
          startBindingAnchor: const Offset(1.0, 0.5),
          endBindingNodeId: 'tool-b',
          endBindingAnchor: const Offset(0.0, 0.5),
        );

        final restored = ShapePayload.fromJson(original.toJson());
        expect(restored.startBindingNodeId, 'tool-a');
        expect(restored.startBindingAnchor, const Offset(1.0, 0.5));
        expect(restored.endBindingNodeId, 'tool-b');
        expect(restored.endBindingAnchor, const Offset(0.0, 0.5));

        final cloned = restored.clone();
        expect(cloned.startBindingNodeId, 'tool-a');
        expect(cloned.endBindingNodeId, 'tool-b');

        final clearedStart = cloned.copyWith(
          startBindingNodeId: null,
          startBindingAnchor: null,
        );
        expect(clearedStart.startBindingNodeId, isNull);
        expect(clearedStart.startBindingAnchor, isNull);
        expect(clearedStart.endBindingNodeId, 'tool-b');
        expect(clearedStart.endBindingAnchor, const Offset(0.0, 0.5));
      },
    );

    test(
      'ConnectorRouter.findSnapTarget supports all tool types, standalone frames, rotated cards, and cardinalPorts',
      () {
        final emptyFrame = CanvasNode(
          id: 'frame-card',
          type: NodeType.frame,
          x: 60,
          y: 80,
          width: 180,
          height: 120,
          payload: FramePayload(name: 'Card Frame'),
        );
        final textCard = CanvasNode(
          id: 'text-card',
          type: NodeType.text,
          x: 320,
          y: 120,
          width: 140,
          height: 40,
          payload: TextPayload(text: 'Label'),
        );
        final buttonCard = CanvasNode(
          id: 'btn-card',
          type: NodeType.actionButton,
          x: 540,
          y: 100,
          width: 140,
          height: 50,
          payload: ActionButtonPayload(),
        );
        final rotatedNote = CanvasNode(
          id: 'sticky-rot',
          type: NodeType.stickyNote,
          x: 300,
          y: 260,
          width: 120,
          height: 120,
          rotation: 1.5707963267948966, // 90 deg
          payload: StickyNotePayload(text: 'Note'),
        );
        final all = [emptyFrame, textCard, buttonCard, rotatedNote];

        // Empty frame interior snaps when allowEmptyFrameInterior is true.
        final frameSnap = ConnectorRouter.findSnapTarget(
          all,
          const Offset(150, 140),
          allowEmptyFrameInterior: true,
        )!;
        expect(frameSnap.nodeId, 'frame-card');

        // Text and ActionButton nodes snap cleanly across their ports & interior.
        final textSnap = ConnectorRouter.findSnapTarget(
          all,
          const Offset(320, 140),
        )!;
        expect(textSnap.nodeId, 'text-card');
        expect(textSnap.anchor, AnchorPosition.left);

        final btnSnap = ConnectorRouter.findSnapTarget(
          all,
          const Offset(610, 125),
        )!;
        expect(btnSnap.nodeId, 'btn-card');

        // cardinalPorts accounts for rotation cleanly.
        final rotatedPorts = ConnectorRouter.cardinalPorts(rotatedNote);
        expect(rotatedPorts, hasLength(4));
        // Unrotated top (360, 260) rotated +90deg around (360, 320) -> (420, 320).
        expect(rotatedPorts.first.point.dx, closeTo(420, 0.5));
        expect(rotatedPorts.first.point.dy, closeTo(320, 0.5));
      },
    );

    testWidgets(
      'Dragging both endpoints of a curved NodeType.arrow attaches to any tool/card like draw.io and follows moves & resizes',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 860);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final rectTool = CanvasNode(
          id: 'rect-tool',
          type: NodeType.rectangle,
          x: 120,
          y: 180,
          width: 140,
          height: 100,
          payload: ShapePayload(label: 'Rect'),
        );
        final frameTool = CanvasNode(
          id: 'frame-tool',
          type: NodeType.frame,
          x: 560,
          y: 160,
          width: 160,
          height: 120,
          payload: FramePayload(name: 'Frame'),
        );
        final textTool = CanvasNode(
          id: 'text-tool',
          type: NodeType.text,
          x: 560,
          y: 360,
          width: 160,
          height: 44,
          payload: TextPayload(text: 'Text Target'),
        );
        final arrowNode = CanvasNode(
          id: 'free-arrow',
          type: NodeType.arrow,
          x: 320,
          y: 230,
          width: 160,
          height: 80,
          payload: ShapePayload(
            startXRatio: 0.0,
            startYRatio: 0.0,
            endXRatio: 1.0,
            endYRatio: 1.0,
            endMarker: LineMarker.arrow,
            lineRouting: LineRouting.curved,
            curveDepth: 0.3,
          ),
        );

        final container = ProviderContainer();
        addTearDown(container.dispose);
        container.read(documentNodesProvider.notifier).setNodes([
          rectTool,
          frameTool,
          textTool,
          arrowNode,
        ]);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: testApp(
              const CanvasEditorSurface(
                projectId: 'arrow-node-dual-snap-test',
                services: CanvasEditorServices.embedded,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        container.read(selectionProvider.notifier).select('free-arrow');
        await tester.pumpAndSettle();

        final pointerSurface = find.byKey(
          const ValueKey('canvas-pointer-surface'),
        );
        final topLeft = tester.getTopLeft(pointerSurface);

        // 1. Drag arrow start handle (320, 230) onto rectTool's right port (260, 230).
        final startHandle = topLeft + const Offset(320, 230);
        final dragStart = await tester.startGesture(startHandle);
        await dragStart.moveBy(const Offset(-28, 0));
        await tester.pump();
        await dragStart.moveTo(topLeft + const Offset(262, 230));
        await tester.pump();

        // While dragging over target tool, CanvasPainter receives snap target for draw.io port rendering.
        final activeSnapPainters = tester
            .widgetList<CustomPaint>(find.byType(CustomPaint))
            .map((w) => w.painter)
            .whereType<dynamic>()
            .where(
              (p) =>
                  p.runtimeType.toString() == 'CanvasPainter' &&
                  p.connectorSnapNodeId == 'rect-tool',
            )
            .toList();
        expect(activeSnapPainters, isNotEmpty);

        await dragStart.up();
        await tester.pumpAndSettle();

        // 2. Drag arrow end handle onto frameTool's left port (560, 220).
        var currentArrow = container
            .read(documentNodesProvider)
            .firstWhere((n) => n.id == 'free-arrow');
        final currentEnd = ConnectorRouter.nodeEndpointWorld(
          currentArrow,
          isStart: false,
        )!;
        final dragEnd = await tester.startGesture(topLeft + currentEnd);
        await dragEnd.moveBy(const Offset(30, -25));
        await tester.pump();
        await dragEnd.moveTo(topLeft + const Offset(558, 220));
        await tester.pump();
        await dragEnd.up();
        await tester.pumpAndSettle();

        currentArrow = container
            .read(documentNodesProvider)
            .firstWhere((n) => n.id == 'free-arrow');
        var payload = currentArrow.payload as ShapePayload;
        expect(payload.startBindingNodeId, 'rect-tool');
        expect(payload.startBindingAnchor, const Offset(1.0, 0.5));
        expect(payload.endBindingNodeId, 'frame-tool');
        expect(payload.endBindingAnchor, const Offset(0.0, 0.5));

        // 3. Re-attach end handle onto Text tool left port to confirm all tools attach.
        final attachedEnd = ConnectorRouter.nodeEndpointWorld(
          currentArrow,
          isStart: false,
        )!;
        final dragToText = await tester.startGesture(topLeft + attachedEnd);
        await dragToText.moveBy(const Offset(0, 40));
        await tester.pump();
        await dragToText.moveTo(topLeft + const Offset(560, 382));
        await tester.pump();
        await dragToText.up();
        await tester.pumpAndSettle();

        currentArrow = container
            .read(documentNodesProvider)
            .firstWhere((n) => n.id == 'free-arrow');
        payload = currentArrow.payload as ShapePayload;
        expect(payload.startBindingNodeId, 'rect-tool');
        expect(payload.endBindingNodeId, 'text-tool');
        expect(payload.endBindingAnchor, const Offset(0.0, 0.5));

        // 4. Moving either bound target moves the attached arrow endpoint cleanly.
        container
            .read(documentNodesProvider.notifier)
            .moveSelection(nodeIds: const ['text-tool'], dx: 40, dy: -60);
        await tester.pumpAndSettle();
        currentArrow = container
            .read(documentNodesProvider)
            .firstWhere((n) => n.id == 'free-arrow');
        expect(
          ConnectorRouter.nodeEndpointWorld(currentArrow, isStart: false)!.dx,
          closeTo(600, 0.5),
        );
        expect(
          ConnectorRouter.nodeEndpointWorld(currentArrow, isStart: false)!.dy,
          closeTo(322, 0.5),
        );
        // Undo restores the moved text tool AND the attached arrow endpoint cleanly.
        container.read(documentNodesProvider.notifier).undo();
        await tester.pumpAndSettle();
        currentArrow = container
            .read(documentNodesProvider)
            .firstWhere((n) => n.id == 'free-arrow');
        expect(
          ConnectorRouter.nodeEndpointWorld(currentArrow, isStart: false)!.dy,
          closeTo(382, 0.5),
        );

        // 5. Resizing rectTool updates start endpoint cleanly.
        final updatedRect = container
            .read(documentNodesProvider)
            .firstWhere((n) => n.id == 'rect-tool')
            .copyWith(width: 200);
        container.read(documentNodesProvider.notifier).updateNode(updatedRect);
        await tester.pumpAndSettle();
        currentArrow = container
            .read(documentNodesProvider)
            .firstWhere((n) => n.id == 'free-arrow');
        expect(
          ConnectorRouter.nodeEndpointWorld(currentArrow, isStart: true)!.dx,
          closeTo(320, 0.5),
        );

        // 6. Deleting a bound tool clears only its binding cleanly; Undo restores it; detaching works.
        container.read(documentNodesProvider.notifier).deleteNodes(const [
          'rect-tool',
        ]);
        await tester.pumpAndSettle();
        currentArrow = container
            .read(documentNodesProvider)
            .firstWhere((n) => n.id == 'free-arrow');
        payload = currentArrow.payload as ShapePayload;
        expect(payload.startBindingNodeId, isNull);
        expect(payload.endBindingNodeId, 'text-tool');

        container.read(documentNodesProvider.notifier).undo();
        await tester.pumpAndSettle();
        currentArrow = container
            .read(documentNodesProvider)
            .firstWhere((n) => n.id == 'free-arrow');
        expect(
          (currentArrow.payload as ShapePayload).startBindingNodeId,
          'rect-tool',
        );

        container
            .read(documentNodesProvider.notifier)
            .detachSelectedArrowsForMove(
              nodeIds: const ['free-arrow'],
              movingNodeIds: const {'free-arrow'},
            );
        currentArrow = container
            .read(documentNodesProvider)
            .firstWhere((n) => n.id == 'free-arrow');
        payload = currentArrow.payload as ShapePayload;
        expect(payload.startBindingNodeId, isNull);
        expect(payload.endBindingNodeId, isNull);

        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Drawing Arrow on light theme uses high-contrast ink and labelColor instead of white-on-white',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 860);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final container = ProviderContainer();
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: testApp(
              const CanvasEditorSurface(
                projectId: 'light-theme-arrow-contrast-test',
                services: CanvasEditorServices.embedded,
              ),
              materialTheme: AppTheme.themeForPalette(
                AppColorTheme.slate,
                brightness: Brightness.light,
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
        final drag = await tester.startGesture(
          topLeft + const Offset(200, 260),
        );
        await drag.moveBy(const Offset(40, 20));
        await tester.pump();
        await drag.moveTo(topLeft + const Offset(440, 320));
        await tester.pump();
        await drag.up();
        await tester.pumpAndSettle();

        final nodes = container.read(documentNodesProvider);
        expect(nodes, hasLength(1));
        final arrow = nodes.single;
        expect(arrow.type, NodeType.arrow);
        final payload = arrow.payload as ShapePayload;
        final lightTokens = AppTokens.fromShadcn(
          shadcnColorSchemeFor(AppColorTheme.slate, Brightness.light),
        );
        expect(
          wcagContrastRatio(payload.stroke, lightTokens.blueprintCanvas),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          wcagContrastRatio(payload.labelColor, lightTokens.blueprintCanvas),
          greaterThanOrEqualTo(4.5),
        );
        expect(tester.takeException(), isNull);
      },
    );
  });
}
