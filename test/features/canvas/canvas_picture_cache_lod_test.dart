import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/vector_path_payload.dart';
import 'package:varian/domain/models/viewport.dart' as model;
import 'package:varian/features/canvas/domain/moodboard_peek_state.dart';
import 'package:varian/features/canvas/domain/motion_timeline_engine.dart';
import 'package:varian/features/canvas/presentation/painters/canvas_painter.dart';
import 'package:varian/features/canvas/utils/canvas_image_cache.dart';

ui.Picture _recordRectPicture(Color color) {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawRect(const Rect.fromLTWH(0, 0, 20, 20), Paint()..color = color);
  return recorder.endRecording();
}

CanvasNode _rectNode(
  String id, {
  double x = 10,
  double y = 10,
  double width = 80,
  double height = 60,
  Color fill = const Color(0xFF3B82F6),
  int zIndex = 0,
}) {
  return CanvasNode(
    id: id,
    type: NodeType.rectangle,
    x: x,
    y: y,
    width: width,
    height: height,
    zIndex: zIndex,
    payload: ShapePayload(fill: fill, stroke: Colors.white, strokeWidth: 1),
  );
}

void _paintCanvas(CanvasPainter painter, {Size size = const Size(400, 400)}) {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  painter.paint(canvas, size);
  final picture = recorder.endRecording();
  picture.dispose();
}

Future<ui.Image> _renderToImage(
  CanvasPainter painter, {
  Size size = const Size(200, 200),
}) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  painter.paint(canvas, size);
  final picture = recorder.endRecording();
  final image = await picture.toImage(size.width.ceil(), size.height.ceil());
  picture.dispose();
  return image;
}

Future<Color> _pixel(ui.Image image, int x, int y) async {
  final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  final offset = (y * image.width + x) * 4;
  return Color.fromARGB(
    data!.getUint8(offset + 3),
    data.getUint8(offset),
    data.getUint8(offset + 1),
    data.getUint8(offset + 2),
  );
}

void main() {
  group('CanvasLodLevel resolution', () {
    test('maps zoom thresholds to full, medium, and silhouette', () {
      expect(resolveCanvasLodLevel(1.0), CanvasLodLevel.full);
      expect(resolveCanvasLodLevel(0.6), CanvasLodLevel.full);
      expect(resolveCanvasLodLevel(0.59), CanvasLodLevel.medium);
      expect(resolveCanvasLodLevel(0.25), CanvasLodLevel.medium);
      expect(resolveCanvasLodLevel(0.249), CanvasLodLevel.silhouette);
      expect(resolveCanvasLodLevel(0.1), CanvasLodLevel.silhouette);
      expect(resolveCanvasLodLevel(double.nan), CanvasLodLevel.full);
    });
  });

  group('CanvasNodePictureCache LRU & lifecycle', () {
    test(
      'evicts least-recently-used entries and tracks hit/miss/eviction metrics',
      () {
        final cache = CanvasNodePictureCache(maxEntries: 2);
        addTearDown(cache.dispose);

        cache.put('a', _recordRectPicture(Colors.red), nodeId: 'a');
        cache.put('b', _recordRectPicture(Colors.green), nodeId: 'b');
        expect(cache.length, 2);
        expect(cache.evictions, 0);

        // Promote 'a' so 'b' becomes LRU.
        expect(cache.get('a'), isNotNull);
        expect(cache.hits, 1);
        expect(cache.misses, 0);

        // Inserting 'c' evicts 'b'.
        cache.put('c', _recordRectPicture(Colors.blue), nodeId: 'c');
        expect(cache.length, 2);
        expect(cache.evictions, 1);
        expect(cache.get('b'), isNull);
        expect(cache.misses, 1);
        expect(cache.get('a'), isNotNull);
        expect(cache.get('c'), isNotNull);

        cache.invalidateNode('a');
        expect(cache.length, 1);
        expect(cache.get('a'), isNull);

        cache.clear();
        expect(cache.length, 0);
      },
    );

    test('dispose prevents further caching and disposes incoming pictures', () {
      final cache = CanvasNodePictureCache(maxEntries: 4);
      cache.put('a', _recordRectPicture(Colors.red), nodeId: 'a');
      cache.dispose();

      expect(cache.isDisposed, isTrue);
      expect(cache.length, 0);
      cache.put('b', _recordRectPicture(Colors.blue), nodeId: 'b');
      expect(cache.length, 0);
      expect(cache.get('b'), isNull);
    });
  });

  group('CanvasPainter caching, memoized paint order, bypasses & LOD', () {
    test(
      'caches static nodes across repaints and memoizes paintOrder/effectiveParentIds',
      () {
        final cache = CanvasNodePictureCache(maxEntries: 64);
        addTearDown(cache.dispose);

        final nodes = [
          _rectNode('n1', x: 10, y: 10),
          _rectNode('n2', x: 120, y: 10),
        ];

        _paintCanvas(
          CanvasPainter(
            nodes: nodes,
            viewport: const model.Viewport(zoom: 1.0),
            selectedNodeIds: const {},
            pictureCache: cache,
          ),
        );
        expect(cache.misses, 2);
        expect(cache.hits, 0);
        expect(cache.layoutMisses, 1);
        expect(cache.layoutHits, 0);

        // Repaint with same nodes at another zoom within CanvasLodLevel.full.
        _paintCanvas(
          CanvasPainter(
            nodes: nodes,
            viewport: const model.Viewport(zoom: 0.8),
            selectedNodeIds: const {},
            pictureCache: cache,
          ),
        );
        expect(cache.hits, 2);
        expect(cache.misses, 2);
        expect(cache.layoutHits, 1);
        expect(cache.layoutMisses, 1);

        // Mutating a node invalidates layout memo and creates a new picture for changed node only.
        final updatedNodes = [nodes[0], nodes[1].copyWith(x: 140)];
        _paintCanvas(
          CanvasPainter(
            nodes: updatedNodes,
            viewport: const model.Viewport(zoom: 0.8),
            selectedNodeIds: const {},
            pictureCache: cache,
          ),
        );
        expect(cache.layoutMisses, 2);
        // n1 hits cache, n2 misses because it was replaced via copyWith.
        expect(cache.hits, 3);
        expect(cache.misses, 3);
      },
    );

    test(
      'bypasses picture cache for editing, motion playback, vector mask, 3D, spinner, moodboard peek, and loading images',
      () {
        final cache = CanvasNodePictureCache(maxEntries: 64);
        addTearDown(cache.dispose);

        // 1. Editing node bypass
        final rect = _rectNode('edit-1');
        _paintCanvas(
          CanvasPainter(
            nodes: [rect],
            viewport: const model.Viewport(zoom: 1.0),
            selectedNodeIds: const {},
            editingNodeId: 'edit-1',
            pictureCache: cache,
          ),
        );
        expect(cache.length, 0);

        // 2. Motion playback bypass
        _paintCanvas(
          CanvasPainter(
            nodes: [rect],
            viewport: const model.Viewport(zoom: 1.0),
            selectedNodeIds: const {},
            motionTimeline: const MotionTimelineState(isPlaying: true),
            pictureCache: cache,
          ),
        );
        expect(cache.length, 0);

        // 3. Vector mask bypass
        final maskNode = CanvasNode(
          id: 'mask-1',
          type: NodeType.vectorPath,
          x: 0,
          y: 0,
          width: 80,
          height: 80,
          visible: false,
          payload: VectorPathPayload(
            points: const [
              BezierPoint(point: Offset(0, 0), type: PointType.corner),
              BezierPoint(point: Offset(80, 0), type: PointType.corner),
              BezierPoint(point: Offset(80, 80), type: PointType.corner),
              BezierPoint(point: Offset(0, 80), type: PointType.corner),
            ],
          ),
        );
        final maskedVector = CanvasNode(
          id: 'masked-1',
          type: NodeType.vectorPath,
          x: 0,
          y: 0,
          width: 80,
          height: 80,
          payload: VectorPathPayload(
            points: const [
              BezierPoint(point: Offset(0, 0), type: PointType.corner),
              BezierPoint(point: Offset(80, 0), type: PointType.corner),
              BezierPoint(point: Offset(80, 80), type: PointType.corner),
              BezierPoint(point: Offset(0, 80), type: PointType.corner),
            ],
            maskNodeId: 'mask-1',
          ),
        );
        _paintCanvas(
          CanvasPainter(
            nodes: [maskNode, maskedVector],
            viewport: const model.Viewport(zoom: 1.0),
            selectedNodeIds: const {},
            pictureCache: cache,
          ),
        );
        expect(cache.length, 0);

        // 4. 3D projection frame bypass
        final frame3d = CanvasNode(
          id: 'frame-3d',
          type: NodeType.frame,
          x: 10,
          y: 10,
          width: 120,
          height: 120,
          payload: FramePayload(
            transform3d: const Frame3DTransform(
              rotationX: 0.4,
              perspective: 800,
            ),
          ),
        );
        _paintCanvas(
          CanvasPainter(
            nodes: [frame3d],
            viewport: const model.Viewport(zoom: 1.0),
            selectedNodeIds: const {},
            pictureCache: cache,
          ),
        );
        expect(cache.length, 0);

        // 5. Spinner angle override bypass
        final spinner = CanvasNode(
          id: 'spin-1',
          type: NodeType.spinnerWheel,
          x: 10,
          y: 10,
          width: 120,
          height: 120,
          payload: SpinnerWheelPayload(),
        );
        _paintCanvas(
          CanvasPainter(
            nodes: [spinner],
            viewport: const model.Viewport(zoom: 1.0),
            selectedNodeIds: const {},
            spinnerAngleOverrides: const {'spin-1': 1.2},
            pictureCache: cache,
          ),
        );
        expect(cache.length, 0);

        // 6. Active moodboard peek bypass
        final peekNotifier = ValueNotifier<MoodboardPeekState>(
          const MoodboardPeekState(boardId: 'mb-1', progress: 0.5),
        );
        addTearDown(peekNotifier.dispose);
        _paintCanvas(
          CanvasPainter(
            nodes: [rect],
            viewport: const model.Viewport(zoom: 1.0),
            selectedNodeIds: const {},
            moodboardPeekState: peekNotifier,
            pictureCache: cache,
          ),
        );
        expect(cache.length, 0);

        // 7. Image node waiting on CanvasImageCache bypass
        final imgCache = CanvasImageCache.scoped();
        addTearDown(imgCache.dispose);
        final imgNode = CanvasNode(
          id: 'img-1',
          type: NodeType.image,
          x: 10,
          y: 10,
          width: 100,
          height: 100,
          payload: ImagePayload(url: 'https://example.com/photo.png'),
        );
        _paintCanvas(
          CanvasPainter(
            nodes: [imgNode],
            viewport: const model.Viewport(zoom: 1.0),
            selectedNodeIds: const {},
            imageCache: imgCache,
            pictureCache: cache,
          ),
        );
        expect(cache.length, 0);
      },
    );

    test(
      'silhouette LOD paints colored bounds and keeps selection overlays intact',
      () async {
        final cache = CanvasNodePictureCache(maxEntries: 32);
        addTearDown(cache.dispose);

        final node = _rectNode(
          'big-red',
          x: 100,
          y: 100,
          width: 500,
          height: 500,
          fill: const Color(0xFFEF4444),
        );

        final image = await _renderToImage(
          CanvasPainter(
            nodes: [node],
            viewport: const model.Viewport(zoom: 0.2),
            selectedNodeIds: {'big-red'},
            pictureCache: cache,
            renderEdges: false,
          ),
          size: const Size(200, 200),
        );

        // Silhouette LOD bypasses PictureCache (direct cheap drawRect).
        expect(cache.length, 0);

        // At zoom 0.2, world [100..600] maps to screen [20..120].
        final centerPixel = await _pixel(image, 70, 70);
        expect(centerPixel.r, greaterThan(0.8));
        expect(centerPixel.a, greaterThan(0.9));

        // Verify selection overlay still paints on the node border/corner (20, 20).
        final cornerPixel = await _pixel(image, 20, 20);
        expect(cornerPixel.a, greaterThan(0.8));
        image.dispose();
      },
    );
  });
}
