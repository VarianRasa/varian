import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/vector_path_payload.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/features/canvas/domain/canvas_node_hit_geometry.dart';
import 'package:varian/features/drawing_paper/domain/services/drawing_paper_renderer.dart';

CanvasNode _rect(String id) => CanvasNode(
  id: id,
  type: NodeType.rectangle,
  x: 10,
  y: 20,
  width: 100,
  height: 60,
  payload: ShapePayload(),
);

CanvasNode _line(
  String id, {
  LineRouting routing = LineRouting.straight,
  double curveDepth = 0,
}) => CanvasNode(
  id: id,
  type: NodeType.line,
  x: 0,
  y: 0,
  width: 200,
  height: 100,
  payload: ShapePayload(
    startXRatio: 0,
    startYRatio: 0.5,
    endXRatio: 1,
    endYRatio: 0.5,
    lineRouting: routing,
    curveDepth: curveDepth,
  ),
);

void main() {
  group('DrawingPaperRenderer workspace geometry', () {
    test(
      'workspacePages strips nested studioPages and normalizes legacy lattice',
      () {
        final child = DrawingPaperPayload(
          presetName: 'Child',
          pixelWidth: 100,
          pixelHeight: 80,
        );
        final payload = DrawingPaperPayload(
          pixelWidth: 100,
          pixelHeight: 80,
          studioPages: [
            DrawingPaperPage(
              id: 'p1',
              position: const Offset(132, 112),
              payload: child,
            ),
            DrawingPaperPage(
              id: 'p2',
              position: const Offset(50, 30),
              payload: child,
            ),
          ],
        );
        final pages = DrawingPaperRenderer.workspacePages(payload);
        expect(pages, hasLength(3));
        expect(pages.first.id, 'root-page');
        expect(pages.first.position, Offset.zero);
        expect(pages.first.payload.studioPages, isEmpty);
        // 132 = 1*(100+32) legacy step -> normalized to 1*100
        expect(pages[1].position, const Offset(100, 80));
        // Non-lattice position preserved.
        expect(pages[2].position, const Offset(50, 30));
        expect(pages[1].payload.studioPages, isEmpty);
      },
    );

    test('workspaceBounds unions pages and handles empty input', () {
      final payload = DrawingPaperPayload(
        pixelWidth: 100,
        pixelHeight: 80,
        studioPages: [
          DrawingPaperPage(
            id: 'p1',
            position: const Offset(100, 80),
            payload: DrawingPaperPayload(pixelWidth: 50, pixelHeight: 40),
          ),
        ],
      );
      expect(
        DrawingPaperRenderer.workspaceBounds(payload),
        const Rect.fromLTWH(0, 0, 150, 120),
      );
      expect(DrawingPaperRenderer.workspaceBoundsForPages(const []), Rect.zero);
    });

    test('mapWorkspaceBoundsToCanvas scales offsets', () {
      final mapped = DrawingPaperRenderer.mapWorkspaceBoundsToCanvas(
        originalWorkspaceBounds: const Rect.fromLTWH(0, 0, 200, 100),
        updatedWorkspaceBounds: const Rect.fromLTWH(50, 25, 100, 50),
        canvasBounds: const Rect.fromLTWH(10, 20, 400, 200),
      );
      expect(mapped.left, closeTo(110, 0.001));
      expect(mapped.top, closeTo(70, 0.001));
      expect(mapped.width, closeTo(200, 0.001));
      expect(mapped.height, closeTo(100, 0.001));
    });

    test('buildWorkspacePreview scales down and composites pages', () {
      final payload = DrawingPaperPayload(
        pixelWidth: 40,
        pixelHeight: 20,
        paperColor: const Color(0xFFFFFFFF),
        layers: const [DrawingLayer(id: 'l', name: 'Base')],
        studioPages: [
          DrawingPaperPage(
            id: 'p1',
            position: const Offset(72, 52),
            payload: DrawingPaperPayload(
              pixelWidth: 40,
              pixelHeight: 20,
              paperColor: const Color(0xFFFF0000),
            ),
          ),
        ],
      );
      final preview = DrawingPaperRenderer.buildWorkspacePreview(payload);
      expect(preview.scale, 1.0);
      // Normalized legacy lattice: root 40 wide + page at x=40 (40 wide).
      expect(preview.surface.width, 80);
      expect(preview.surface.colorAt(5, 5), const Color(0xFFFFFFFF));
      // Legacy position normalized: 72 = 1*(40+32) -> 40.
      expect(preview.surface.colorAt(45, 35), const Color(0xFFFF0000));

      final scaled = DrawingPaperRenderer.buildWorkspacePreview(
        DrawingPaperPayload(pixelWidth: 4000, pixelHeight: 2000),
        maxDimension: 100,
      );
      expect(scaled.scale, closeTo(0.025, 0.001));
      expect(scaled.surface.width, 100);
    });

    test(
      'paintWorkspaceOverlays and paintWorkspaceVectorContent run without throwing',
      () async {
        final payload = DrawingPaperPayload(
          pixelWidth: 120,
          pixelHeight: 80,
          layers: [
            DrawingLayer(
              id: 'ink',
              name: 'Ink',
              strokes: [
                DrawingStroke(
                  id: 's1',
                  brush: StudioBrushCategory.gPen,
                  color: const Color(0xFF000000),
                  size: 6,
                  opacity: 1,
                  points: [
                    DrawingStrokePoint(x: 10, y: 10),
                    DrawingStrokePoint(x: 60, y: 10),
                  ],
                ),
              ],
            ),
          ],
        );
        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder);
        DrawingPaperRenderer.paintWorkspaceOverlays(canvas, payload);
        DrawingPaperRenderer.paintWorkspaceVectorContent(
          canvas,
          payload,
          bounds: const Rect.fromLTWH(0, 0, 120, 80),
          scaleX: 1,
          scaleY: 1,
        );
        final picture = recorder.endRecording();
        final image = await picture.toImage(120, 80);
        picture.dispose();
        image.dispose();
      },
    );
  });

  group('CanvasNodeHitGeometry', () {
    test(
      'visualWorldBounds covers rect, rotated, line, arrow, vector path',
      () {
        final rect = _rect('r');
        expect(CanvasNodeHitGeometry.visualWorldBounds(rect), rect.bounds);

        final rotated = _rect('rr').copyWith(rotation: math.pi / 4);
        final rotatedBounds = CanvasNodeHitGeometry.visualWorldBounds(rotated);
        expect(rotatedBounds.width, greaterThan(rotated.width));
        expect(rotatedBounds.height, greaterThan(rotated.height));

        final line = _line('l');
        final lineBounds = CanvasNodeHitGeometry.visualWorldBounds(line);
        expect(lineBounds.left, lessThanOrEqualTo(0));
        expect(lineBounds.right, greaterThanOrEqualTo(200));

        final curved = _line('c', routing: LineRouting.curved, curveDepth: 30);
        expect(
          CanvasNodeHitGeometry.visualWorldBounds(curved).height,
          greaterThan(0),
        );

        final vector = CanvasNode(
          id: 'v',
          type: NodeType.vectorPath,
          x: 5,
          y: 5,
          width: 50,
          height: 50,
          payload: VectorPathPayload(
            points: [
              const BezierPoint(point: Offset.zero, type: PointType.corner),
              const BezierPoint(point: Offset(50, 0), type: PointType.corner),
              const BezierPoint(point: Offset(50, 50), type: PointType.corner),
            ],
            strokeWidth: 4,
          ),
        );
        final vb = CanvasNodeHitGeometry.visualWorldBounds(vector);
        expect(vb.left, lessThanOrEqualTo(5));
        expect(vb.width, greaterThanOrEqualTo(50));
      },
    );

    test('shape paths and selection bounds for primitives', () {
      for (final type in [
        NodeType.rectangle,
        NodeType.ellipse,
        NodeType.diamond,
        NodeType.cylinder,
        NodeType.parallelogram,
      ]) {
        final node = CanvasNode(
          id: type.name,
          type: type,
          x: 0,
          y: 0,
          width: 120,
          height: 80,
          payload: ShapePayload(label: 'X'),
        );
        // pathForNode only returns paths for line/arrow/vectorPath;
        // primitives use shapeOutlinePath instead.
        expect(
          CanvasNodeHitGeometry.pathForNode(node),
          isNull,
          reason: type.name,
        );
        final outline = CanvasNodeHitGeometry.shapeOutlinePath(node);
        expect(outline, isNotNull, reason: type.name);
        expect(outline!.getBounds().width, greaterThan(0));
        final bounds = CanvasNodeHitGeometry.shapeSelectionLocalBounds(node);
        expect(bounds.width, greaterThan(0));
        expect(bounds.height, greaterThan(0));
        expect(
          CanvasNodeHitGeometry.shapeOutlinePath(node),
          isNotNull,
          reason: type.name,
        );
      }
      final text = CanvasNode(
        id: 't',
        type: NodeType.text,
        x: 0,
        y: 0,
        width: 100,
        height: 40,
        payload: TextPayload(text: 'hi'),
      );
      expect(CanvasNodeHitGeometry.pathForNode(text), isNull);
    });

    test('orthogonal routing helpers', () {
      final node = CanvasNode(
        id: 'o',
        type: NodeType.arrow,
        x: 0,
        y: 0,
        width: 200,
        height: 100,
        payload: ShapePayload(
          startXRatio: 0,
          startYRatio: 0.5,
          endXRatio: 1,
          endYRatio: 0.5,
          lineRouting: LineRouting.orthogonal,
          orthogonalWaypoints: const [Offset(0.5, 0.2)],
        ),
      );
      final route = CanvasNodeHitGeometry.orthogonalRoutePoints(node);
      expect(route.length, greaterThanOrEqualTo(3));
      final handles = CanvasNodeHitGeometry.orthogonalSegmentHandlePoints(node);
      expect(handles, isNotEmpty);
      final idx = CanvasNodeHitGeometry.orthogonalSegmentHandleIndex(
        node,
        handles.first,
        tolerance: 12,
      );
      expect(idx, isNotNull);
      final offset = CanvasNodeHitGeometry.offsetOrthogonalSegment(
        route,
        0,
        const Offset(10, 5),
      );
      expect(offset, isNotEmpty);
    });

    test('curve helpers produce finite geometry', () {
      final node = _line('curve', routing: LineRouting.curved, curveDepth: 25);
      final control = CanvasNodeHitGeometry.lineCurveControlPoint(
        const Offset(0, 50),
        const Offset(200, 50),
        25,
      );
      expect(control.dy, isNot(closeTo(50, 0.001)));
      final midpoint = CanvasNodeHitGeometry.curveMidpointHandle(node);
      expect(midpoint, isNotNull);
      expect(midpoint!.dx.isFinite && midpoint.dy.isFinite, isTrue);
      final snapped = CanvasNodeHitGeometry.curveParamsForMidpoint(
        const Offset(0, 50),
        const Offset(200, 50),
        const Offset(100, 80),
      );
      expect(snapped.curveDepth.isFinite, isTrue);
      expect(snapped.curveDepth, isNot(0.0));
    });

    test('contains picks rect interior and misses outside', () {
      final rect = _rect('pick');
      expect(
        CanvasNodeHitGeometry.contains(rect, const Offset(50, 50)),
        isTrue,
      );
      expect(
        CanvasNodeHitGeometry.contains(rect, const Offset(500, 500)),
        isFalse,
      );
      final line = _line('pick-line');
      expect(
        CanvasNodeHitGeometry.contains(line, const Offset(100, 50)),
        isTrue,
      );
      expect(
        CanvasNodeHitGeometry.contains(line, const Offset(100, 300)),
        isFalse,
      );
    });

    test('toWorld/toLocal round-trip rotated node', () {
      final node = _rect('rot').copyWith(rotation: 0.5);
      const local = Offset(20, 15);
      final world = CanvasNodeHitGeometry.toWorld(node, local);
      final back = CanvasNodeHitGeometry.toLocal(node, world);
      expect(back.dx, closeTo(local.dx, 0.01));
      expect(back.dy, closeTo(local.dy, 0.01));
    });
  });
}
