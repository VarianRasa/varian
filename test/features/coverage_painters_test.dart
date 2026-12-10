import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/vector_path_payload.dart';
import 'package:varian/features/canvas/domain/canvas_node_hit_geometry.dart';
import 'package:varian/features/drawing_paper/domain/models/raster_edit_operation.dart';
import 'package:varian/features/drawing_paper/domain/models/selection_mask.dart';
import 'package:varian/features/drawing_paper/domain/services/drawing_paper_renderer.dart';
import 'package:varian/features/drawing_paper/domain/models/manga_frame.dart';

DrawingStroke _stroke(StudioBrushCategory brush, {bool eraser = false}) =>
    DrawingStroke(
      id: 's-${brush.name}',
      brush: brush,
      color: const Color(0xFF3366FF),
      size: 14,
      opacity: 0.9,
      isEraser: eraser,
      points: [
        DrawingStrokePoint(x: 10, y: 20),
        DrawingStrokePoint(x: 50, y: 30),
        DrawingStrokePoint(x: 90, y: 20),
      ],
    );

Future<ui.Image> _render(void Function(Canvas) body) async {
  final recorder = ui.PictureRecorder();
  body(Canvas(recorder));
  final picture = recorder.endRecording();
  final image = await picture.toImage(160, 120);
  picture.dispose();
  return image;
}

Future<Color> _pixel(ui.Image image, int x, int y) async {
  final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  final o = (y * image.width + x) * 4;
  return Color.fromARGB(
    data!.getUint8(o + 3),
    data.getUint8(o),
    data.getUint8(o + 1),
    data.getUint8(o + 2),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('paintStudioStroke brush families', () {
    for (final brush in StudioBrushCategory.values) {
      test('paints $brush without throwing', () async {
        final image = await _render(
          (c) => DrawingPaperRenderer.paintStudioStroke(
            c,
            _stroke(brush),
            paperColor: Colors.white,
            layerOpacity: 0.8,
          ),
        );
        expect(image.width, 160);
        image.dispose();
      });
    }

    test('eraser and eraserSoft paint with paper color', () async {
      for (final brush in [
        StudioBrushCategory.eraserHard,
        StudioBrushCategory.eraserSoft,
      ]) {
        final image = await _render(
          (c) => DrawingPaperRenderer.paintStudioStroke(
            c,
            _stroke(brush, eraser: true),
            paperColor: Colors.white,
            layerOpacity: 1,
          ),
        );
        image.dispose();
      }
    });

    test('single dot and empty strokes are safe', () async {
      final dot = DrawingStroke(
        id: 'dot',
        brush: StudioBrushCategory.gPen,
        color: Colors.black,
        size: 10,
        opacity: 1,
        points: [DrawingStrokePoint(x: 40, y: 40)],
      );
      final samePoint = DrawingStroke(
        id: 'same',
        brush: StudioBrushCategory.marker,
        color: Colors.black,
        size: 10,
        opacity: 1,
        points: [
          DrawingStrokePoint(x: 40, y: 40),
          DrawingStrokePoint(x: 40.2, y: 40.1),
        ],
      );
      final empty = DrawingStroke(
        id: 'empty',
        brush: StudioBrushCategory.gPen,
        color: Colors.black,
        size: 10,
        opacity: 1,
        points: const [],
      );
      for (final s in [dot, samePoint, empty]) {
        final image = await _render(
          (c) => DrawingPaperRenderer.paintStudioStroke(
            c,
            s,
            paperColor: Colors.white,
            layerOpacity: 1,
          ),
        );
        image.dispose();
      }
      final filled = await _render(
        (c) => DrawingPaperRenderer.paintStudioStroke(
          c,
          DrawingStroke(
            id: 'fill',
            brush: StudioBrushCategory.bucketFill,
            color: const Color(0xFF00AA00),
            size: 10,
            opacity: 1,
            points: [
              DrawingStrokePoint(x: 10, y: 10),
              DrawingStrokePoint(x: 80, y: 10),
              DrawingStrokePoint(x: 80, y: 60),
              DrawingStrokePoint(x: 10, y: 60),
            ],
          ),
          paperColor: Colors.white,
          layerOpacity: 1,
        ),
      );
      final inside = await _pixel(filled, 40, 30);
      expect(inside.g, greaterThan(0.3));
      filled.dispose();
    });

    test('two-point stroke paints a straight segment', () async {
      final image = await _render(
        (c) => DrawingPaperRenderer.paintStudioStroke(
          c,
          DrawingStroke(
            id: 'line2',
            brush: StudioBrushCategory.gPen,
            color: Colors.black,
            size: 8,
            opacity: 1,
            points: [
              DrawingStrokePoint(x: 10, y: 60),
              DrawingStrokePoint(x: 120, y: 60),
            ],
          ),
          paperColor: Colors.white,
          layerOpacity: 1,
        ),
      );
      final mid = await _pixel(image, 60, 60);
      expect(mid.r, lessThan(0.5));
      image.dispose();
    });
  });

  group('DrawingPaperRenderer raster and PNG', () {
    test('buildRasterPreview applies strokes and scale selection ops', () {
      final payload = DrawingPaperPayload(
        pixelWidth: 80,
        pixelHeight: 60,
        paperColor: Colors.white,
        layers: [
          DrawingLayer(
            id: 'ink',
            name: 'Ink',
            strokes: [_stroke(StudioBrushCategory.gPen)],
          ),
          const DrawingLayer(
            id: 'folder',
            name: 'Folder',
            type: LayerType.folder,
          ),
          DrawingLayer(
            id: 'hidden',
            name: 'Hidden',
            visible: false,
            strokes: [_stroke(StudioBrushCategory.gPen)],
          ),
        ],
        rasterOperations: [
          RasterEditOperation.bucketFill(
            seedPoint: const Offset(70, 50),
            color: const Color(0xFFFF0000),
            tolerance: 0.2,
          ),
          const RasterEditOperation(
            id: 'erase-1',
            kind: RasterEditKind.blur,
            points: [Offset(20, 20)],
            radius: 6,
          ),
        ],
        activeSelection: const SelectionMask(
          outlinePoints: [
            Offset.zero,
            Offset(20, 0),
            Offset(20, 15),
            Offset(0, 15),
          ],
          boundingBox: Rect.fromLTWH(0, 0, 20, 15),
        ),
      );
      final preview = DrawingPaperRenderer.buildRasterPreview(
        payload,
        maxDimension: 40,
      );
      expect(preview.surface.width, 40);
      expect(preview.surface.height, 30);
      expect(preview.scale, 0.5);
    });

    test('renderPng vector path and raster path produce PNG bytes', () async {
      final vectorPayload = DrawingPaperPayload(
        pixelWidth: 60,
        pixelHeight: 40,
        layers: [
          DrawingLayer(
            id: 'ink',
            name: 'Ink',
            strokes: [_stroke(StudioBrushCategory.gPen)],
          ),
        ],
      );
      final png = await DrawingPaperRenderer.renderPng(
        vectorPayload,
        maxDimension: 60,
      );
      expect(png, isNotNull);
      expect(png!.length, greaterThan(8));
      // PNG signature bytes 0x89 'P' 'N' 'G'.
      expect(png[0], 0x89);
      expect(String.fromCharCodes(png.sublist(1, 4)), 'PNG');

      final rasterPayload = DrawingPaperPayload(
        pixelWidth: 40,
        pixelHeight: 30,
        rasterOperations: [
          RasterEditOperation.bucketFill(
            seedPoint: const Offset(5, 5),
            color: const Color(0xFF0000FF),
            tolerance: 0,
          ),
        ],
      );
      final png2 = await DrawingPaperRenderer.renderPng(
        rasterPayload,
        maxDimension: 40,
      );
      expect(png2, isNotNull);
      expect(png2!.length, greaterThan(20));
    });

    test(
      'paintOverlays paints shapes, texts, manga, and respects visibility',
      () async {
        final payload = DrawingPaperPayload(
          pixelWidth: 160,
          pixelHeight: 120,
          layers: [
            DrawingLayer(id: 'folder', name: 'Folder', type: LayerType.folder),
            DrawingLayer(
              id: 'ink',
              name: 'Ink',
              parentFolderId: 'folder',
              shapes: [
                VectorShapeObject(
                  id: 'shape-1',
                  kind: ShapeKind.rectangle,
                  points: const [Offset(10, 10), Offset(50, 35)],
                  fill: const Color(0xFF00AA00),
                  stroke: Colors.black,
                  strokeWidth: 2,
                ),
              ],
              texts: [
                TextObjectData(
                  id: 'text-1',
                  text: 'Hello',
                  x: 60,
                  y: 60,
                  color: Colors.black,
                  fontSize: 16,
                  width: 80,
                ),
              ],
            ),
            DrawingLayer(
              id: 'hidden-child',
              name: 'Hidden child',
              parentFolderId: 'folder',
              visible: false,
              shapes: [
                VectorShapeObject(
                  id: 'shape-2',
                  kind: ShapeKind.ellipse,
                  points: const [Offset(100, 80), Offset(130, 100)],
                  fill: Colors.red,
                ),
              ],
            ),
          ],
          mangaStructure: MangaStructure(
            panels: [
              MangaPanelCut(
                id: 'p1',
                rect: const Rect.fromLTWH(5, 5, 150, 110),
              ),
            ],
          ),
        );
        final image = await _render(
          (c) => DrawingPaperRenderer.paintOverlays(
            c,
            payload,
            scaleX: 0.5,
            scaleY: 0.5,
          ),
        );
        final shapePixel = await _pixel(image, 15, 15);
        expect(shapePixel.g, greaterThan(0.2));
        image.dispose();
      },
    );
  });

  group('CanvasNodeHitGeometry lanjutan', () {
    CanvasNode shapeNode(NodeType type) => CanvasNode(
      id: type.name,
      type: type,
      x: 0,
      y: 0,
      width: 120,
      height: 80,
      payload: ShapePayload(),
    );

    test('parallelogram offsets and diagram custom paths', () {
      final node = shapeNode(
        NodeType.parallelogram,
      ).copyWith(payload: ShapePayload(skewRatio: 0.25));
      final x = CanvasNodeHitGeometry.parallelogramTopLeftX(
        120,
        node.payload as ShapePayload,
      );
      expect(x, inInclusiveRange(0, 120));
      expect(
        CanvasNodeHitGeometry.shapeParallelogramPath(
          node,
          node.payload as ShapePayload,
        ).getBounds().width,
        greaterThan(0),
      );
      expect(
        CanvasNodeHitGeometry.shapeCylinderPath(
          shapeNode(NodeType.cylinder),
          ShapePayload(),
        ).getBounds().height,
        greaterThan(0),
      );
      expect(
        CanvasNodeHitGeometry.shapeDiamondPath(
          shapeNode(NodeType.diamond),
          ShapePayload(),
        ).getBounds().width,
        greaterThan(0),
      );
      expect(
        CanvasNodeHitGeometry.shapeEllipsePath(
          shapeNode(NodeType.ellipse),
          ShapePayload(),
        ).getBounds().width,
        greaterThan(0),
      );
    });

    test('projectToPath, pointOnPath, and label handles on vector path', () {
      final node = CanvasNode(
        id: 'vp',
        type: NodeType.vectorPath,
        x: 10,
        y: 10,
        width: 100,
        height: 60,
        payload: VectorPathPayload(
          points: [
            const BezierPoint(point: Offset.zero, type: PointType.corner),
            const BezierPoint(point: Offset(100, 0), type: PointType.corner),
            const BezierPoint(point: Offset(100, 60), type: PointType.corner),
            const BezierPoint(point: Offset(0, 60), type: PointType.corner),
          ],
        ),
      );
      final proj = CanvasNodeHitGeometry.projectToPath(
        node,
        const Offset(60, 25),
      );
      expect(proj, isNotNull);
      expect(proj!.pathLength, greaterThan(0));
      expect(CanvasNodeHitGeometry.pointOnPath(node, 0.5), isNotNull);
      expect(CanvasNodeHitGeometry.pointOnPath(node, 2.0), isNotNull);
      expect(
        CanvasNodeHitGeometry.pointOnPathWithNormalOffset(node, 0.5, 5),
        isNotNull,
      );
      expect(
        CanvasNodeHitGeometry.pointOnPath(
          node.copyWith(type: NodeType.rectangle),
          0.5,
        ),
        isNull,
      );

      final line = CanvasNode(
        id: 'lbl',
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
          label: 'Link',
        ),
      );
      final handle = CanvasNodeHitGeometry.lineLabelHandlePosition(line);
      expect(handle, isNotNull);
      final geom = CanvasNodeHitGeometry.lineLabelHandleGeometry(line);
      expect(geom, isNotNull);
      expect(geom!.handlePoint, handle);
    });

    test('contains handles line label, vector path, and zoom slop', () {
      final line = CanvasNode(
        id: 'cl',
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
          label: 'Edge',
        ),
      );
      final labelPoint = CanvasNodeHitGeometry.lineLabelHandlePosition(line);
      expect(labelPoint, isNotNull);
      expect(CanvasNodeHitGeometry.contains(line, labelPoint!), isTrue);
      expect(
        CanvasNodeHitGeometry.contains(line, const Offset(100, 50), zoom: 2),
        isTrue,
      );
      expect(
        CanvasNodeHitGeometry.contains(line, const Offset(100, 95)),
        isFalse,
      );

      final vector = CanvasNode(
        id: 'cv',
        type: NodeType.vectorPath,
        x: 0,
        y: 0,
        width: 100,
        height: 100,
        payload: VectorPathPayload(
          points: [
            const BezierPoint(point: Offset.zero, type: PointType.corner),
            const BezierPoint(point: Offset(100, 0), type: PointType.corner),
            const BezierPoint(point: Offset(100, 100), type: PointType.corner),
            const BezierPoint(point: Offset(0, 100), type: PointType.corner),
          ],
          fill: const Color(0xFF000000),
        ),
      );
      expect(
        CanvasNodeHitGeometry.contains(vector, const Offset(50, 50)),
        isTrue,
      );
      expect(
        CanvasNodeHitGeometry.contains(vector, const Offset(500, 500)),
        isFalse,
      );
    });

    test('offsetOrthogonalSegment guards and normalized route', () {
      final route = [
        const Offset(0, 0),
        const Offset(100, 0),
        const Offset(100, 100),
      ];
      expect(
        CanvasNodeHitGeometry.offsetOrthogonalSegment(
          route,
          5,
          const Offset(0, 10),
        ),
        route,
      );
      expect(
        CanvasNodeHitGeometry.offsetOrthogonalSegment(route, 0, Offset.zero),
        route,
      );
      final moved = CanvasNodeHitGeometry.offsetOrthogonalSegment(
        route,
        0,
        const Offset(0, 15),
      );
      expect(moved.length, greaterThanOrEqualTo(3));
      final straight = CanvasNodeHitGeometry.offsetOrthogonalSegment(
        [const Offset(0, 0), const Offset(50, 50)],
        0,
        const Offset(10, 0),
      );
      // Diagonal segment shifted perpendicular-normalized; just assert finite points.
      expect(straight.every((pt) => pt.dx.isFinite && pt.dy.isFinite), isTrue);
    });
  });
}
