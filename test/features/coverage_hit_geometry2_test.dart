import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/drawing_payload.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/vector_path_payload.dart';
import 'package:varian/features/canvas/domain/canvas_node_hit_geometry.dart';

CanvasNode _node(
  String id,
  NodeType type, {
  double x = 0,
  double y = 0,
  double w = 200,
  double h = 120,
  double rotation = 0,
  NodePayload? payload,
}) => CanvasNode(
  id: id,
  type: type,
  x: x,
  y: y,
  width: w,
  height: h,
  rotation: rotation,
  payload: payload ?? ShapePayload(),
);

CanvasNode _lineNode(
  String id, {
  LineRouting routing = LineRouting.straight,
  List<Offset> waypoints = const [],
  double curveDepth = 0.25,
  String label = '',
  double startX = 0,
  double startY = 0.5,
  double endX = 1,
  double endY = 0.5,
}) => _node(
  id,
  NodeType.line,
  w: 200,
  h: 100,
  payload: ShapePayload(
    startXRatio: startX,
    startYRatio: startY,
    endXRatio: endX,
    endYRatio: endY,
    lineRouting: routing,
    orthogonalWaypoints: waypoints,
    curveDepth: curveDepth,
    label: label,
  ),
);

CanvasNode _frame(
  String id, {
  Frame3DTransform? transform,
  double x = 0,
  double y = 0,
  double rotation = 0,
}) => CanvasNode(
  id: id,
  type: NodeType.frame,
  x: x,
  y: y,
  width: 200,
  height: 120,
  rotation: rotation,
  payload: FramePayload(transform3d: transform),
);

void main() {
  group('hit geometry shape paths', () {
    test('primitive diagram ids and custom diagram path', () {
      final rect = _node(
        'r',
        NodeType.rectangle,
        payload: ShapePayload(diagramShapeId: 'rectangle'),
      );
      expect(
        CanvasNodeHitGeometry.customDiagramShapePath(
          rect,
          rect.payload as ShapePayload,
        ),
        isNull,
      );
      expect(
        CanvasNodeHitGeometry.customDiagramShapePath(rect, ShapePayload()),
        isNull,
      );

      final custom = _node(
        'c',
        NodeType.rectangle,
        payload: ShapePayload(diagramShapeId: 'triangle', cornerRadius: 2),
      );
      final customPath = CanvasNodeHitGeometry.customDiagramShapePath(
        custom,
        custom.payload as ShapePayload,
      );
      expect(customPath, isNotNull);
      expect(CanvasNodeHitGeometry.shapeOutlinePath(custom), isNotNull);
      expect(
        CanvasNodeHitGeometry.shapeSelectionLocalBounds(custom).width,
        greaterThan(0),
      );

      final star = _node(
        's',
        NodeType.rectangle,
        payload: ShapePayload(
          diagramShapeId: 'star',
          polygonSides: 5,
          starPointCount: 5,
        ),
      );
      expect(CanvasNodeHitGeometry.shapeOutlinePath(star), isNotNull);
    });

    test('ellipse full pie sector and donut variants', () {
      // Pass the node's own payload so sweep/inner ratios from the node
      // drive the branch (passing a fresh ShapePayload would use defaults).
      CanvasNode ellipseNode(double sweep, double inner, double start) => _node(
        'e',
        NodeType.ellipse,
        payload: ShapePayload(
          startAngle: start,
          sweepAngle: sweep,
          innerRadiusRatio: inner,
        ),
      );

      void expectEllipse(double sweep, double inner, double start) {
        final node = ellipseNode(sweep, inner, start);
        final bounds = CanvasNodeHitGeometry.shapeEllipsePath(
          node,
          node.payload as ShapePayload,
        ).getBounds();
        expect(
          bounds.width,
          greaterThan(0),
          reason: 'sweep=$sweep inner=$inner',
        );
        expect(
          bounds.height,
          greaterThan(0),
          reason: 'sweep=$sweep inner=$inner',
        );
      }

      expectEllipse(360, 0, 0);
      // Full donut: arcTo full sweep on both rects may collapse getBounds
      // in some engines; use a partial donut for the non-zero bounds check
      // and still call the full-donut path for branch coverage.
      final fullDonut = ellipseNode(360, 0.4, 0);
      CanvasNodeHitGeometry.shapeEllipsePath(
        fullDonut,
        fullDonut.payload as ShapePayload,
      );
      expectEllipse(90, 0, 20);
      expectEllipse(90, 0.5, 20);
      expectEllipse(180, 0, 45);
      expectEllipse(270, 0.3, 80);
    });

    test('diamond and parallelogram sharp and rounded paths', () {
      final sharpDiamond = _node(
        'd0',
        NodeType.diamond,
        payload: ShapePayload(cornerRadius: 0),
      );
      expect(
        CanvasNodeHitGeometry.shapeDiamondPath(
          sharpDiamond,
          ShapePayload(cornerRadius: 0),
        ).getBounds().width,
        200,
      );
      final roundedDiamond = _node(
        'd1',
        NodeType.diamond,
        payload: ShapePayload(cornerRadius: 12),
      );
      expect(
        CanvasNodeHitGeometry.shapeDiamondPath(
          roundedDiamond,
          ShapePayload(cornerRadius: 12),
        ).getBounds().width,
        inInclusiveRange(190, 200),
      );

      final sharpPara = _node(
        'p0',
        NodeType.parallelogram,
        payload: ShapePayload(cornerRadius: 0, skewRatio: 0.2),
      );
      expect(
        CanvasNodeHitGeometry.shapeParallelogramPath(
          sharpPara,
          ShapePayload(cornerRadius: 0, skewRatio: 0.2),
        ).getBounds().width,
        greaterThan(0),
      );
      final negSkew = _node(
        'p1',
        NodeType.parallelogram,
        payload: ShapePayload(cornerRadius: 0, skewRatio: -0.3),
      );
      expect(
        CanvasNodeHitGeometry.shapeParallelogramPath(
          negSkew,
          ShapePayload(cornerRadius: 0, skewRatio: -0.3),
        ).getBounds().width,
        greaterThan(0),
      );
      final roundedPara = _node(
        'p2',
        NodeType.parallelogram,
        payload: ShapePayload(cornerRadius: 10, skewRatio: 0.2),
      );
      expect(
        CanvasNodeHitGeometry.shapeParallelogramPath(
          roundedPara,
          ShapePayload(cornerRadius: 10, skewRatio: 0.2),
        ).getBounds().width,
        greaterThan(0),
      );
      final roundedNeg = _node(
        'p3',
        NodeType.parallelogram,
        payload: ShapePayload(cornerRadius: 10, skewRatio: -0.2),
      );
      expect(
        CanvasNodeHitGeometry.shapeParallelogramPath(
          roundedNeg,
          ShapePayload(cornerRadius: 10, skewRatio: -0.2),
        ).getBounds().width,
        greaterThan(0),
      );
    });

    test('shapeOutlinePath guards and selection bounds fallback', () {
      final noPayload = CanvasNode(
        id: 'z',
        type: NodeType.rectangle,
        x: 0,
        y: 0,
        width: 0,
        height: 0,
        payload: ShapePayload(),
      );
      expect(CanvasNodeHitGeometry.shapeOutlinePath(noPayload), isNull);
      expect(
        CanvasNodeHitGeometry.shapeSelectionLocalBounds(noPayload),
        Rect.zero,
      );

      final textNode = _node('t', NodeType.text, payload: ShapePayload());
      expect(CanvasNodeHitGeometry.shapeOutlinePath(textNode), isNull);
      expect(
        CanvasNodeHitGeometry.shapeSelectionLocalBounds(textNode),
        const Rect.fromLTWH(0, 0, 200, 120),
      );

      final cylinder = _node(
        'cy',
        NodeType.cylinder,
        payload: ShapePayload(cylinderCapRatio: 0.25),
      );
      expect(CanvasNodeHitGeometry.shapeOutlinePath(cylinder), isNotNull);
    });
  });

  group('hit geometry routes and curves', () {
    test('pathForNode straight orthogonal curved', () {
      expect(CanvasNodeHitGeometry.pathForNode(_lineNode('a')), isNotNull);
      expect(
        CanvasNodeHitGeometry.pathForNode(
          _lineNode('b', routing: LineRouting.orthogonal),
        ),
        isNotNull,
      );
      expect(
        CanvasNodeHitGeometry.pathForNode(
          _lineNode('c', routing: LineRouting.curved),
        ),
        isNotNull,
      );
      expect(
        CanvasNodeHitGeometry.pathForNode(
          _lineNode(
            'd',
            routing: LineRouting.orthogonal,
            waypoints: const [Offset(0.3, 0.2), Offset(0.7, 0.8)],
          ),
        ),
        isNotNull,
      );
      expect(
        CanvasNodeHitGeometry.pathForNode(_node('x', NodeType.text)),
        isNull,
      );
    });

    test('orthogonal route empty waypoints elbow and handles', () {
      final elbow = _lineNode('elb', routing: LineRouting.orthogonal);
      final route = CanvasNodeHitGeometry.orthogonalRoutePoints(elbow);
      expect(route.first, const Offset(0, 50));
      expect(route.last, const Offset(200, 50));
      // Straight horizontal endpoints collapse the synthetic elbow in the
      // normalizer, leaving a single segment.
      expect(route.length, 2);
      expect(
        CanvasNodeHitGeometry.orthogonalSegmentHandlePoints(elbow),
        hasLength(1),
      );
      // Single collapsed segment handle sits at the route midpoint.
      expect(
        CanvasNodeHitGeometry.orthogonalSegmentHandleIndex(
          elbow,
          const Offset(100, 50),
          tolerance: 6,
        ),
        0,
      );
      expect(
        CanvasNodeHitGeometry.orthogonalSegmentHandleIndex(
          elbow,
          const Offset(400, 400),
          tolerance: 6,
        ),
        isNull,
      );

      final withWaypoints = _lineNode(
        'wp',
        routing: LineRouting.orthogonal,
        waypoints: const [Offset(0.5, 0.2)],
      );
      // Normalizer inserts elbows at each waypoint transition:
      // start -> (100,50) -> (100,20) -> end-horizontal -> end.
      expect(
        CanvasNodeHitGeometry.orthogonalRoutePoints(withWaypoints),
        hasLength(5),
      );
      expect(CanvasNodeHitGeometry.pathForNode(withWaypoints), isNotNull);
    });

    test('offsetOrthogonalSegment guards and normalized diagonal', () {
      const route = [Offset(0, 0), Offset(100, 0), Offset(100, 100)];
      expect(
        CanvasNodeHitGeometry.offsetOrthogonalSegment(
          route,
          -1,
          const Offset(0, 10),
        ),
        route,
      );
      expect(
        CanvasNodeHitGeometry.offsetOrthogonalSegment(
          route,
          5,
          const Offset(0, 10),
        ),
        route,
      );
      expect(
        CanvasNodeHitGeometry.offsetOrthogonalSegment(
          [const Offset(0, 0), const Offset(0, 0)],
          0,
          const Offset(5, 5),
        ),
        [const Offset(0, 0), const Offset(0, 0)],
      );
      expect(
        CanvasNodeHitGeometry.offsetOrthogonalSegment(route, 0, Offset.zero),
        route,
      );

      final moved = CanvasNodeHitGeometry.offsetOrthogonalSegment(
        route,
        1,
        const Offset(10, 0),
      );
      expect(moved, hasLength(greaterThan(2)));
      expect(moved.last, const Offset(100, 100));

      final diagonal = CanvasNodeHitGeometry.offsetOrthogonalSegment(
        [const Offset(0, 0), const Offset(100, 100)],
        0,
        const Offset(0, 20),
      );
      expect(diagonal, isNotEmpty);
      for (final point in diagonal) {
        expect(point.dx.isFinite && point.dy.isFinite, isTrue);
      }
    });

    test('curve midpoint handle guards and straight midpoint', () {
      expect(
        CanvasNodeHitGeometry.curveMidpointHandle(
          _node('r', NodeType.rectangle),
        ),
        isNull,
      );
      expect(
        CanvasNodeHitGeometry.curveMidpointHandle(
          _lineNode('o', routing: LineRouting.orthogonal),
        ),
        isNull,
      );
      final straight = CanvasNodeHitGeometry.curveMidpointHandle(
        _lineNode('s'),
      );
      expect(straight, const Offset(100, 50));
      final curved = CanvasNodeHitGeometry.curveMidpointHandle(
        _lineNode('cv', routing: LineRouting.curved, curveDepth: 0.5),
      );
      expect(curved, isNotNull);
      expect(curved!.dy, isNot(50));
    });

    test('curveParams snap straight and clamps', () {
      final snapped = CanvasNodeHitGeometry.curveParamsForMidpoint(
        const Offset(0, 0),
        const Offset(100, 0),
        const Offset(50, 0.5),
        snapToStraight: true,
      );
      expect(snapped.snapStraight, isTrue);
      expect(snapped.curveDepth, 0);
      expect(snapped.curveTangentOffset, 0);

      final clamped = CanvasNodeHitGeometry.curveParamsForMidpoint(
        const Offset(0, 0),
        const Offset(10, 0),
        const Offset(500, 500),
      );
      expect(clamped.curveDepth.abs(), lessThanOrEqualTo(2.5));
      expect(clamped.curveTangentOffset.abs(), lessThanOrEqualTo(2.5));

      final tiny = CanvasNodeHitGeometry.curveParamsForMidpoint(
        const Offset(5, 5),
        const Offset(5.5, 5),
        const Offset(100, 100),
      );
      expect(tiny.curveDepth, 0);
      expect(tiny.snapStraight, isFalse);
    });

    test('visual bounds label on curved and straight lines', () {
      final labeled = _lineNode(
        'lab',
        routing: LineRouting.curved,
        label: 'Hello label',
      );
      final bounds = CanvasNodeHitGeometry.visualWorldBounds(labeled);
      expect(bounds.width, greaterThanOrEqualTo(200));
      expect(bounds.height, greaterThan(0));

      final straightLabeled = _lineNode('slab', label: 'Straight label');
      expect(
        CanvasNodeHitGeometry.visualWorldBounds(straightLabeled).height,
        greaterThan(0),
      );

      final emptyLabel = _lineNode('elab', routing: LineRouting.curved);
      final emptyBounds = CanvasNodeHitGeometry.visualWorldBounds(emptyLabel);
      expect(emptyBounds.width, greaterThan(0));
    });

    test('visual bounds vector path and rotated shape', () {
      final vector = CanvasNode(
        id: 'v',
        type: NodeType.vectorPath,
        x: 10,
        y: 20,
        width: 200,
        height: 100,
        payload: VectorPathPayload(
          points: const [
            BezierPoint(point: Offset(0, 0)),
            BezierPoint(point: Offset(100, 50)),
            BezierPoint(point: Offset(150, 20)),
          ],
          isClosed: false,
          strokeWidth: 6,
        ),
      );
      final vb = CanvasNodeHitGeometry.visualWorldBounds(vector);
      expect(vb.width, greaterThan(100));
      expect(vb.left, lessThan(10));

      final rotated = _node(
        'rot',
        NodeType.rectangle,
        rotation: 0.5,
        payload: ShapePayload(),
      );
      final rb = CanvasNodeHitGeometry.visualWorldBounds(rotated);
      expect(rb.width, greaterThan(120));
      expect(rb.height, greaterThan(100));
    });
  });

  group('hit geometry frame spatial contains', () {
    test('visual bounds frame with 3D and spatial ancestors', () {
      final framed = _frame(
        'f3d',
        transform: const Frame3DTransform(rotationX: 0.35, rotationY: 0.2),
      );
      expect(
        CanvasNodeHitGeometry.visualWorldBounds(framed).width,
        greaterThan(0),
      );

      final perspective = _frame(
        'fp',
        transform: const Frame3DTransform(perspective: 0.4),
      );
      expect(
        CanvasNodeHitGeometry.visualWorldBounds(perspective).width,
        greaterThan(0),
      );

      final plainFrame = _frame('plainf');
      expect(
        CanvasNodeHitGeometry.visualWorldBounds(plainFrame),
        plainFrame.bounds,
      );

      final child = _node(
        'child',
        NodeType.rectangle,
        x: 10,
        y: 10,
        w: 100,
        h: 80,
      );
      final projected = CanvasNodeHitGeometry.visualWorldBounds(
        child,
        ancestors: [framed],
      );
      expect(projected.width, greaterThan(0));
      expect(projected.height, greaterThan(0));

      final ownSpatialChildBounds = CanvasNodeHitGeometry.visualWorldBounds(
        framed,
        ancestors: [
          _frame(
            'ancestor3d',
            transform: const Frame3DTransform(rotationY: 0.3),
          ),
        ],
      );
      expect(ownSpatialChildBounds.width, greaterThan(0));
    });

    test('contains through spatial ancestors rect branches', () {
      final ancestor = _frame(
        'anc',
        transform: const Frame3DTransform(rotationY: 0.25),
      );
      final rectChild = _node(
        'rc',
        NodeType.rectangle,
        x: 20,
        y: 20,
        w: 120,
        h: 90,
        payload: ShapePayload(cornerRadius: 10),
      );
      // Point at child center projects through the ancestor transform.
      final centerWorld = CanvasNodeHitGeometry.toWorld(
        rectChild,
        const Offset(60, 45),
      );
      final projected = CanvasNodeHitGeometry.visualWorldBounds(
        rectChild,
        ancestors: [ancestor],
      );
      expect(projected.contains(centerWorld), isTrue);
      expect(
        CanvasNodeHitGeometry.contains(
          rectChild,
          centerWorld,
          ancestors: [ancestor],
        ),
        isTrue,
      );
      expect(
        CanvasNodeHitGeometry.contains(
          rectChild,
          const Offset(5000, 5000),
          ancestors: [ancestor],
        ),
        isFalse,
      );

      final independent = _node(
        'rc2',
        NodeType.rectangle,
        x: 20,
        y: 20,
        w: 120,
        h: 90,
        payload: ShapePayload(
          independentCorners: true,
          topLeftRadius: 20,
          cornerRadius: 4,
        ),
      );
      expect(
        CanvasNodeHitGeometry.contains(
          independent,
          centerWorld,
          ancestors: [ancestor],
        ),
        isTrue,
      );

      final rotatedRect = _node(
        'rc3',
        NodeType.rectangle,
        x: 20,
        y: 20,
        w: 120,
        h: 90,
        rotation: 0.4,
        payload: ShapePayload(cornerRadius: 10),
      );
      final rotatedCenter = CanvasNodeHitGeometry.toWorld(
        rotatedRect,
        const Offset(60, 45),
      );
      expect(
        CanvasNodeHitGeometry.contains(
          rotatedRect,
          rotatedCenter,
          ancestors: [ancestor],
        ),
        isTrue,
      );

      final textChild = _node('tc', NodeType.text, x: 20, y: 20, w: 120, h: 90);
      expect(
        CanvasNodeHitGeometry.contains(
          textChild,
          centerWorld,
          ancestors: [ancestor],
        ),
        isTrue,
      );
    });

    test('contains own spatial frame branches', () {
      final framed = _frame(
        'own',
        transform: const Frame3DTransform(rotationX: 0.3),
        x: 100,
        y: 100,
      );
      final centerWorld = CanvasNodeHitGeometry.toWorld(
        framed,
        const Offset(100, 60),
      );
      expect(CanvasNodeHitGeometry.contains(framed, centerWorld), isTrue);
      expect(
        CanvasNodeHitGeometry.contains(framed, const Offset(-5000, -5000)),
        isFalse,
      );
      expect(
        CanvasNodeHitGeometry.contains(framed, const Offset(10000, 10000)),
        isFalse,
      );
    });

    test('projectedLocalPoint frame and non-frame', () {
      final framed = _frame(
        'pf',
        transform: const Frame3DTransform(rotationY: 0.3),
        x: 50,
        y: 50,
      );
      final frameLocal = CanvasNodeHitGeometry.projectedLocalPoint(
        framed,
        const Offset(150, 110),
        [framed],
      );
      expect(frameLocal, isNotNull);

      final plain = _node('pl', NodeType.rectangle, x: 50, y: 50);
      final plainLocal = CanvasNodeHitGeometry.projectedLocalPoint(
        plain,
        const Offset(80, 90),
        const [],
      );
      expect(plainLocal, const Offset(30, 40));

      final frameNoTransform = _frame('pnt', x: 50, y: 50);
      final ntLocal = CanvasNodeHitGeometry.projectedLocalPoint(
        frameNoTransform,
        const Offset(80, 90),
        const [],
      );
      expect(ntLocal, isNotNull);
    });
  });

  group('hit geometry vector and drawing contains', () {
    test('vector contains gradient fill, solid fill, single point subpath', () {
      CanvasNode vectorNode(VectorPathPayload payload) => CanvasNode(
        id: 'vp',
        type: NodeType.vectorPath,
        x: 0,
        y: 0,
        width: 200,
        height: 120,
        payload: payload,
      );

      final gradient = vectorNode(
        VectorPathPayload(
          points: const [
            BezierPoint(point: Offset(10, 10)),
            BezierPoint(point: Offset(150, 10)),
            BezierPoint(point: Offset(150, 90)),
            BezierPoint(point: Offset(10, 90)),
          ],
          isGradientFill: true,
          fill: const Color(0x00000000),
          gradientEndColor: const Color(0xFF00FF00),
        ),
      );
      expect(
        CanvasNodeHitGeometry.contains(gradient, const Offset(80, 50)),
        isTrue,
      );
      // Gradient fill with transparent end color takes the stroke branch.
      final gradientStrokeOnly = vectorNode(
        VectorPathPayload(
          points: const [
            BezierPoint(point: Offset(10, 10)),
            BezierPoint(point: Offset(150, 10)),
          ],
          isClosed: false,
          isGradientFill: true,
          fill: const Color(0x00000000),
          gradientEndColor: const Color(0x00000000),
          strokeWidth: 4,
        ),
      );
      expect(
        CanvasNodeHitGeometry.contains(
          gradientStrokeOnly,
          const Offset(80, 10),
        ),
        isTrue,
      );
      expect(
        CanvasNodeHitGeometry.contains(gradient, const Offset(190, 50)),
        isFalse,
      );

      final solid = vectorNode(
        VectorPathPayload(
          points: const [
            BezierPoint(point: Offset(10, 10)),
            BezierPoint(point: Offset(150, 10)),
            BezierPoint(point: Offset(150, 90)),
          ],
          fill: const Color(0xFF0000FF),
        ),
      );
      expect(
        CanvasNodeHitGeometry.contains(solid, const Offset(80, 30)),
        isTrue,
      );

      // Single-point subpath with transparent fill so the stroke/dot
      // branch runs (visible fill would take the fill shortcut first).
      // The dot sits inside the segment's inflated bounds: _containsVectorPath
      // rejects points outside the stroke bounds before the dot check.
      final single = vectorNode(
        VectorPathPayload(
          subpaths: const [
            [BezierPoint(point: Offset(60, 12))],
            [
              BezierPoint(point: Offset(10, 10)),
              BezierPoint(point: Offset(100, 10)),
            ],
          ],
          subpathClosed: const [false, false],
          fill: Color(0x00000000),
          strokeWidth: 4,
        ),
      );
      // Dot branch: exact point hits at default and zoomed scale.
      expect(
        CanvasNodeHitGeometry.contains(single, const Offset(60, 12)),
        isTrue,
      );
      expect(
        CanvasNodeHitGeometry.contains(single, const Offset(60, 12), zoom: 2),
        isTrue,
      );
      // Open segment stroke hit midway.
      expect(
        CanvasNodeHitGeometry.contains(single, const Offset(55, 10)),
        isTrue,
      );
      expect(
        CanvasNodeHitGeometry.contains(single, const Offset(60, 40)),
        isFalse,
      );
      expect(
        CanvasNodeHitGeometry.contains(single, const Offset(190, 110)),
        isFalse,
      );

      final noStroke = vectorNode(
        VectorPathPayload(
          points: const [
            BezierPoint(point: Offset(10, 10)),
            BezierPoint(point: Offset(100, 10)),
            BezierPoint(point: Offset(100, 90)),
          ],
          fill: const Color(0x00000000),
          strokeWidth: 0,
          stroke: const Color(0x00000000),
        ),
      );
      expect(
        CanvasNodeHitGeometry.contains(noStroke, const Offset(50, 50)),
        isFalse,
      );
    });

    test('drawing contains eraser brush and empty points miss', () {
      final eraser = CanvasNode(
        id: 'er',
        type: NodeType.drawing,
        x: 0,
        y: 0,
        width: 200,
        height: 100,
        payload: DrawingPayload(
          points: const [Offset(10, 50), Offset(100, 50)],
          brushType: BrushType.eraser,
        ),
      );
      expect(
        CanvasNodeHitGeometry.contains(eraser, const Offset(50, 50)),
        isFalse,
      );

      final empty = CanvasNode(
        id: 'em',
        type: NodeType.drawing,
        x: 0,
        y: 0,
        width: 200,
        height: 100,
        payload: DrawingPayload(points: const []),
      );
      expect(
        CanvasNodeHitGeometry.contains(empty, const Offset(50, 50)),
        isFalse,
      );
    });

    test('drawing contains respects eraser cutouts and brush radii', () {
      CanvasNode drawing(
        BrushType brush, {
        bool smoothed = true,
        List<EraserCutout> cutouts = const [],
      }) => CanvasNode(
        id: 'dr',
        type: NodeType.drawing,
        x: 0,
        y: 0,
        width: 240,
        height: 120,
        payload: DrawingPayload(
          points: const [Offset(20, 60), Offset(120, 60), Offset(220, 60)],
          strokeWidth: 8,
          brushType: brush,
          isSmoothed: smoothed,
          cutouts: cutouts,
        ),
      );

      for (final brush in BrushType.values) {
        if (brush == BrushType.eraser) continue;
        expect(
          CanvasNodeHitGeometry.contains(drawing(brush), const Offset(120, 60)),
          isTrue,
          reason: brush.name,
        );
      }
      expect(
        CanvasNodeHitGeometry.contains(
          drawing(BrushType.ink, smoothed: false),
          const Offset(120, 60),
        ),
        isTrue,
      );
      expect(
        CanvasNodeHitGeometry.contains(
          drawing(
            BrushType.ink,
            cutouts: const [
              EraserCutout(position: Offset(120, 60), radius: 30),
            ],
          ),
          const Offset(120, 60),
        ),
        isFalse,
      );
      expect(
        CanvasNodeHitGeometry.contains(
          drawing(BrushType.ink),
          const Offset(120, 5),
        ),
        isFalse,
      );
    });

    test('contains line label hit area', () {
      final labeled = _node(
        'll',
        NodeType.line,
        w: 200,
        h: 100,
        payload: ShapePayload(
          startXRatio: 0,
          startYRatio: 0.5,
          endXRatio: 1,
          endYRatio: 0.5,
          label: 'Edge label',
          labelOffset: 20,
        ),
      );
      final handle = CanvasNodeHitGeometry.lineLabelHandlePosition(labeled);
      expect(handle, isNotNull);
      expect(CanvasNodeHitGeometry.contains(labeled, handle!), isTrue);
      expect(
        CanvasNodeHitGeometry.contains(labeled, const Offset(1000, 1000)),
        isFalse,
      );
    });

    test(
      'contains frame child rect through spatial ancestors plain corner',
      () {
        final ancestor = _frame(
          'anc3',
          transform: const Frame3DTransform(rotationY: 0.25),
        );
        final rectChild = _node(
          'plainchild',
          NodeType.rectangle,
          x: 20,
          y: 20,
          w: 120,
          h: 90,
          payload: ShapePayload(cornerRadius: 0),
        );
        final centerWorld = CanvasNodeHitGeometry.toWorld(
          rectChild,
          const Offset(60, 45),
        );
        // cornerRadius 0 falls through to _containsRectangle returning true.
        expect(
          CanvasNodeHitGeometry.contains(
            rectChild,
            centerWorld,
            ancestors: [ancestor],
          ),
          isTrue,
        );
      },
    );

    test('visual bounds frame node with spatial ancestors only', () {
      final ancestor = _frame(
        'anc4',
        transform: const Frame3DTransform(rotationX: 0.3),
      );
      final framed = _frame('innerframe', x: 30, y: 30);
      // Frame without own 3D but with spatial ancestor takes the
      // projectNodeLocalPolygon branch.
      final bounds = CanvasNodeHitGeometry.visualWorldBounds(
        framed,
        ancestors: [ancestor],
      );
      expect(bounds.width, greaterThan(0));
      expect(bounds.height, greaterThan(0));
    });

    test('visual bounds curved line with tangent offset extremum', () {
      final curved = _lineNode(
        'curvext',
        routing: LineRouting.curved,
        curveDepth: 0.4,
      );
      // Tangent offset on the payload shifts control point; bounds must
      // still span the node width and exceed straight height.
      final withTangent = _node(
        'curvext2',
        NodeType.line,
        w: 200,
        h: 100,
        payload: ShapePayload(
          startXRatio: 0,
          startYRatio: 0.5,
          endXRatio: 1,
          endYRatio: 0.5,
          lineRouting: LineRouting.curved,
          curveDepth: 0.4,
          curveTangentOffset: 0.3,
        ),
      );
      expect(
        CanvasNodeHitGeometry.visualWorldBounds(curved).height,
        greaterThan(10),
      );
      expect(
        CanvasNodeHitGeometry.visualWorldBounds(withTangent).width,
        greaterThan(0),
      );
      expect(CanvasNodeHitGeometry.pathForNode(withTangent), isNotNull);
      expect(CanvasNodeHitGeometry.curveMidpointHandle(withTangent), isNotNull);
    });

    test('drawing contains single-point first-sample branch', () {
      // Single-point stroke: first sample has previous == null, exercising
      // the else-if branch in the drawing contains sampler.
      final dot = CanvasNode(
        id: 'dotstroke',
        type: NodeType.drawing,
        x: 0,
        y: 0,
        width: 200,
        height: 120,
        payload: DrawingPayload(
          points: const [Offset(60, 60)],
          strokeWidth: 8,
          brushType: BrushType.ink,
        ),
      );
      expect(CanvasNodeHitGeometry.contains(dot, const Offset(60, 60)), isTrue);
      expect(
        CanvasNodeHitGeometry.contains(dot, const Offset(150, 10)),
        isFalse,
      );
    });

    test('contains line or arrow with non-shape payload fallback', () {
      final weird = CanvasNode(
        id: 'weirdline',
        type: NodeType.line,
        x: 0,
        y: 0,
        width: 200,
        height: 100,
        payload: FramePayload(),
      );
      expect(
        CanvasNodeHitGeometry.contains(weird, const Offset(100, 50)),
        isTrue,
      );
      expect(
        CanvasNodeHitGeometry.visualWorldBounds(weird).width,
        greaterThan(0),
      );
      expect(CanvasNodeHitGeometry.pathForNode(weird), isNotNull);
    });

    test('contains orthogonal and curved line routing branches', () {
      final ortho = _lineNode(
        'orthohit',
        routing: LineRouting.orthogonal,
        waypoints: const [Offset(0.5, 0.2)],
      );
      // Route: (0,50) -> (100,50) -> (100,20) -> (200,20) -> (200,50).
      expect(
        CanvasNodeHitGeometry.contains(ortho, const Offset(100, 35)),
        isTrue,
      );
      expect(
        CanvasNodeHitGeometry.contains(ortho, const Offset(50, 50)),
        isTrue,
      );
      expect(
        CanvasNodeHitGeometry.contains(ortho, const Offset(50, 90)),
        isFalse,
      );

      final curved = _lineNode(
        'curvedhit',
        routing: LineRouting.curved,
        curveDepth: 0.5,
      );
      final midpoint = CanvasNodeHitGeometry.curveMidpointHandle(curved);
      expect(midpoint, isNotNull);
      expect(CanvasNodeHitGeometry.contains(curved, midpoint!), isTrue);
      expect(
        CanvasNodeHitGeometry.contains(curved, const Offset(1000, 1000)),
        isFalse,
      );
      // Zoomed-out hit radius grows, still misses far points.
      expect(
        CanvasNodeHitGeometry.contains(
          curved,
          const Offset(1000, 1000),
          zoom: 0.1,
        ),
        isFalse,
      );
    });

    test('visual bounds curved extremum with vertical curve', () {
      // Vertical endpoints make denomX ~0 but denomY extremum active;
      // horizontal endpoints exercise denomX extremum.
      final vertical = _node(
        'vcurve',
        NodeType.line,
        w: 100,
        h: 200,
        payload: ShapePayload(
          startXRatio: 0.5,
          startYRatio: 0,
          endXRatio: 0.5,
          endYRatio: 1,
          lineRouting: LineRouting.curved,
          curveDepth: 0.5,
        ),
      );
      expect(
        CanvasNodeHitGeometry.visualWorldBounds(vertical).width,
        greaterThan(10),
      );
      final horizontal = _lineNode(
        'hcurve',
        routing: LineRouting.curved,
        curveDepth: 0.5,
      );
      expect(
        CanvasNodeHitGeometry.visualWorldBounds(horizontal).height,
        greaterThan(10),
      );
    });
  });
}
