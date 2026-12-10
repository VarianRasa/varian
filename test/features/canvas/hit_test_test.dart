import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/domain/canvas_node_hit_geometry.dart';
import 'package:varian/features/canvas/utils/canvas_spatial_index.dart';
import 'package:varian/features/canvas/utils/hit_tester.dart';
import 'package:varian/features/diagrams/domain/diagram_shape_catalog.dart';

void main() {
  group('CanvasHitTester Tests', () {
    final node1 = CanvasNode(
      id: '1',
      type: NodeType.rectangle,
      x: 100,
      y: 100,
      width: 100,
      height: 100,
      zIndex: 1,
      payload: ShapePayload(),
    );

    final node2 = CanvasNode(
      id: '2',
      type: NodeType.rectangle,
      x: 150,
      y: 150,
      width: 100,
      height: 100,
      zIndex: 2,
      payload: ShapePayload(),
    );

    test('Hit test single point returns topmost z-index node', () {
      final hit = CanvasHitTester.hitTest([
        node1,
        node2,
      ], const Offset(160, 160));
      expect(hit, isNotNull);
      expect(hit!.id, '2');
    });

    test('Hit test outside returns null', () {
      final hit = CanvasHitTester.hitTest([
        node1,
        node2,
      ], const Offset(500, 500));
      expect(hit, isNull);
    });

    test('Hit test marquee selects intersecting nodes', () {
      final hits = CanvasHitTester.hitTestMarquee([
        node1,
        node2,
      ], const Rect.fromLTWH(50, 50, 250, 250));
      expect(hits.length, 2);
    });

    test('Hit testing excludes locked and hidden nodes', () {
      final locked = node2.copyWith(locked: true);
      final hidden = node2.copyWith(id: 'hidden', visible: false);
      expect(CanvasHitTester.hitTest([locked], const Offset(160, 160)), isNull);
      expect(CanvasHitTester.hitTest([hidden], const Offset(160, 160)), isNull);
      expect(
        CanvasHitTester.hitTestMarquee([
          locked,
          hidden,
        ], const Rect.fromLTWH(100, 100, 200, 200)),
        isEmpty,
      );
    });

    test('Generic radius handle is available for polygonal diagram shapes', () {
      final definition = DiagramShapeCatalog.resolve('rhombus');
      final node = CanvasNode(
        id: 'rhombus-1',
        type: NodeType.diamond,
        x: 100,
        y: 100,
        width: 160,
        height: 100,
        zIndex: 1,
        payload: ShapePayload(diagramShapeId: 'rhombus', cornerRadius: 18),
      );
      final handle = definition.cornerRadiusHandlePosition(
        const Size(160, 100),
        18,
      )!;

      final hit = CanvasHitTester.hitTestHandle(
        [node],
        {'rhombus-1'},
        Offset(node.x + handle.dx, node.y + handle.dy),
        1.0,
      );

      expect(hit, ('rhombus-1', ResizeHandle.cornerRadius));
    });

    test('Intrinsic curves keep their specialized handles', () {
      for (final entry in [
        (id: 'ellipse', type: NodeType.ellipse),
        (id: 'circle', type: NodeType.ellipse),
        (id: 'cylinder', type: NodeType.cylinder),
        (id: 'cloud', type: NodeType.rectangle),
        (id: 'uml.actor', type: NodeType.rectangle),
      ]) {
        final node = CanvasNode(
          id: entry.id,
          type: entry.type,
          x: 100,
          y: 100,
          width: 160,
          height: 100,
          zIndex: 1,
          payload: ShapePayload(diagramShapeId: entry.id),
        );
        final hit = CanvasHitTester.hitTestHandle(
          [node],
          {entry.id},
          const Offset(114, 114),
          1.0,
        );
        expect(hit?.$2, isNot(ResizeHandle.cornerRadius), reason: entry.id);
      }
    });

    test('Radius drag math updates all corner values consistently', () {
      final definition = DiagramShapeCatalog.resolve('triangle');
      const size = Size(160, 100);
      final handle = definition.cornerRadiusHandlePosition(size, 18)!;
      final dragged = handle + const Offset(0, 10);
      final radius = definition.cornerRadiusFromHandle(size, dragged);
      final payload = ShapePayload(
        cornerRadius: 18,
      ).copyWith(cornerRadius: radius);

      expect(radius, closeTo(28, 0.01));
      expect(payload.topLeftRadius, closeTo(28, 0.01));
      expect(payload.topRightRadius, closeTo(28, 0.01));
      expect(payload.bottomRightRadius, closeTo(28, 0.01));
      expect(payload.bottomLeftRadius, closeTo(28, 0.01));
    });

    test('Clicking on a horizontal straight line selects it', () {
      final line = CanvasNode(
        id: 'line-flat',
        type: NodeType.line,
        x: 100,
        y: 200,
        width: 240,
        height: 0,
        zIndex: 1,
        payload: ShapePayload(
          startXRatio: 0.0,
          startYRatio: 0.0,
          endXRatio: 1.0,
          endYRatio: 0.0,
          strokeWidth: 2,
          lineRouting: LineRouting.straight,
        ),
      );

      final hitOnLine = CanvasHitTester.hitTest([line], const Offset(220, 204));
      final missFar = CanvasHitTester.hitTest([line], const Offset(220, 240));

      expect(hitOnLine?.id, 'line-flat');
      expect(missFar, isNull);
    });

    test('Clicking on curved arrow arc outside node.bounds selects it', () {
      // Horizontal chord from (100, 300) to (300, 300), bent upward (curveDepth = -1.0)
      // Midpoint on curve = (200, 300 + 200 * -1.0 * 0.5) = (200, 200)
      final curvedArrow = CanvasNode(
        id: 'arrow-curved',
        type: NodeType.arrow,
        x: 100,
        y: 300,
        width: 200,
        height: 0,
        zIndex: 1,
        payload: ShapePayload(
          startXRatio: 0.0,
          startYRatio: 0.0,
          endXRatio: 1.0,
          endYRatio: 0.0,
          strokeWidth: 2,
          lineRouting: LineRouting.curved,
          curveDepth: -1.0,
        ),
      );

      final hitOnApex = CanvasHitTester.hitTest([
        curvedArrow,
      ], const Offset(200, 200));
      final missOnChord = CanvasHitTester.hitTest([
        curvedArrow,
      ], const Offset(200, 300));

      expect(hitOnApex?.id, 'arrow-curved');
      expect(missOnChord, isNull);
    });

    test('Clicking on orthogonal line vertical segment selects it', () {
      final orthoLine = CanvasNode(
        id: 'line-ortho',
        type: NodeType.line,
        x: 100,
        y: 100,
        width: 200,
        height: 100,
        zIndex: 1,
        payload: ShapePayload(
          startXRatio: 0.0,
          startYRatio: 0.0,
          endXRatio: 1.0,
          endYRatio: 1.0,
          strokeWidth: 2,
          lineRouting: LineRouting.orthogonal,
        ),
      );

      // Middle vertical segment runs at x = 200 from y = 100 to y = 200
      final hitMiddle = CanvasHitTester.hitTest([
        orthoLine,
      ], const Offset(200, 150));
      // Empty corner inside bounding box should not hit
      final missCorner = CanvasHitTester.hitTest([
        orthoLine,
      ], const Offset(120, 180));

      expect(hitMiddle?.id, 'line-ortho');
      expect(missCorner, isNull);
    });

    test('visualWorldBounds expands upward for upward-curved lines', () {
      final curvedLine = CanvasNode(
        id: 'line-upward-curve',
        type: NodeType.line,
        x: 100,
        y: 300,
        width: 200,
        height: 60,
        zIndex: 1,
        payload: ShapePayload(
          startXRatio: 0.0,
          startYRatio: 1.0,
          endXRatio: 1.0,
          endYRatio: 0.0,
          strokeWidth: 2,
          lineRouting: LineRouting.curved,
          curveDepth: -0.9,
        ),
      );

      final visualBounds = CanvasNodeHitGeometry.visualWorldBounds(curvedLine);
      // Curve apex is well above node.y (300), so floating settings bar clears it
      expect(visualBounds.top, lessThan(curvedLine.y - 40));
      expect(visualBounds.left, lessThanOrEqualTo(curvedLine.x));
      expect(
        visualBounds.right,
        greaterThanOrEqualTo(curvedLine.x + curvedLine.width),
      );
    });

    test(
      'hitTest and spatial index respect rotated bounds across text, sticky, shape, card, and frame',
      () {
        const rotation = -math.pi / 4;
        final nodes = [
          CanvasNode(
            id: 'rot-text',
            type: NodeType.text,
            x: 320,
            y: 260,
            width: 473,
            height: 160,
            rotation: rotation,
            payload: TextPayload(text: 'adsfasdfasdfasdfasdf'),
          ),
          CanvasNode(
            id: 'rot-sticky',
            type: NodeType.stickyNote,
            x: 1100,
            y: 260,
            width: 300,
            height: 120,
            rotation: rotation,
            payload: StickyNotePayload(text: 'Rotated sticky'),
          ),
          CanvasNode(
            id: 'rot-shape',
            type: NodeType.rectangle,
            x: 1800,
            y: 260,
            width: 320,
            height: 120,
            rotation: rotation,
            payload: ShapePayload(diagramShapeId: 'triangle'),
          ),
          CanvasNode(
            id: 'rot-card',
            type: NodeType.todoList,
            x: 2500,
            y: 260,
            width: 320,
            height: 140,
            rotation: rotation,
            payload: TodoListPayload(title: 'Tasks'),
          ),
          CanvasNode(
            id: 'rot-frame',
            type: NodeType.frame,
            x: 3200,
            y: 260,
            width: 360,
            height: 160,
            rotation: rotation,
            payload: FramePayload(name: 'Rotated frame'),
          ),
        ];

        final index = CanvasSpatialIndex.build(nodes, cellSize: 256);

        for (final node in nodes) {
          // Far right end of the box (outside unrotated node.bounds when rotated -45 deg).
          final rotatedRightEnd = CanvasNodeHitGeometry.toWorld(
            node,
            Offset(node.width - 14, node.height / 2),
          );
          expect(
            node.bounds.contains(rotatedRightEnd),
            isFalse,
            reason: node.id,
          );

          final hit = CanvasHitTester.hitTest(
            nodes,
            rotatedRightEnd,
            zoom: 1.0,
          );
          expect(hit?.id, node.id, reason: 'hit edge of ${node.id}');

          // Top-left unrotated corner falls outside a -45 deg rotated rect.
          final unrotatedCorner = Offset(node.x + 8, node.y + 8);
          final miss = CanvasHitTester.hitTest(
            nodes,
            unrotatedCorner,
            zoom: 1.0,
          );
          expect(miss, isNull, reason: 'miss unrotated corner of ${node.id}');

          // Spatial index and marquee must include rotated world bounds.
          final queryRect = Rect.fromCircle(
            center: rotatedRightEnd,
            radius: 10,
          );
          expect(
            index.query(queryRect).map((n) => n.id),
            contains(node.id),
            reason: 'spatial query for ${node.id}',
          );
          expect(
            CanvasHitTester.hitTestMarquee(nodes, queryRect).map((n) => n.id),
            contains(node.id),
            reason: 'marquee query for ${node.id}',
          );
        }
      },
    );
  });
}
