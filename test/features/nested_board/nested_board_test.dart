import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/domain/moodboard_peek_state.dart';
import 'package:varian/features/canvas/presentation/painters/node_painter.dart';
import 'package:varian/features/canvas/utils/canvas_image_cache.dart';

void main() {
  test(
    'resizing a moodboard reflows its cover without stretching content',
    () async {
      final board = CanvasNode(
        id: 'cover',
        type: NodeType.nestedBoard,
        x: 0,
        y: 0,
        width: 180,
        height: 232,
        payload: NestedBoardPayload(isMoodboard: true, boardName: 'Studio'),
      );

      Future<List<bool>> coverPixels(int width, int height) async {
        final recorder = ui.PictureRecorder();
        final node = board.copyWith(
          width: width.toDouble(),
          height: height.toDouble(),
        );
        NodePainter.paint(Canvas(recorder), node);
        final picture = recorder.endRecording();
        final image = await picture.toImage(width, height);
        try {
          final bytes = (await image.toByteData())!;
          // Compare ink coverage, ignoring subpixel shading at the edges.
          bool hasInk(int x, int y) => bytes.getUint8(4 * (y * width + x)) > 96;
          final footer = NodePainter.moodboardFooterTop(
            node.bounds.size,
          ).round();
          expect(footer, height - 34);
          return [
            // The icon and count are anchored to the top left.
            for (var y = 18; y < 45; y++)
              for (var x = 10; x < 80; x++) hasInk(x, y),
            // The title stays at the lower left, above the divider.
            for (var y = footer - 35; y < footer - 5; y++)
              for (var x = 10; x < 142; x++) hasInk(x, y),
            // The action follows the bottom right corner.
            for (var y = footer + 4; y < footer + 25; y++)
              for (var x = width - 150; x < width - 30; x++) hasInk(x, y),
          ];
        } finally {
          image.dispose();
          picture.dispose();
        }
      }

      final original = await coverPixels(180, 232);
      expect(original, contains(true));
      expect(original, contains(false));
      for (final (width, height) in [(362, 250), (180, 480), (540, 120)]) {
        final resized = await coverPixels(width, height);
        final changedPixels = Iterable<int>.generate(
          original.length,
        ).where((index) => original[index] != resized[index]).length;
        // The chassis gradient changes with height and can move a few edge
        // pixels across the ink threshold without changing the layout.
        expect(changedPixels, lessThan(original.length * 0.01));
      }
    },
  );

  test(
    'moodboard peek omits popped-out stack images and retracts empty sheets',
    () async {
      final cache = CanvasImageCache.scoped();
      addTearDown(cache.dispose);

      void cacheSolidImage(String key, Color color) {
        final recorder = ui.PictureRecorder();
        Canvas(recorder).drawColor(color, BlendMode.src);
        final picture = recorder.endRecording();
        cache.cacheImage(key, picture.toImageSync(120, 160));
        picture.dispose();
      }

      cacheSolidImage('source:train', const Color(0xFFFF0000));
      cacheSolidImage('source:sketch', const Color(0xFF0000FF));

      CanvasNode imageItem(String id, String source) => CanvasNode(
        id: id,
        type: NodeType.image,
        x: 0,
        y: 0,
        width: 120,
        height: 160,
        payload: ImagePayload(localPath: source),
      );

      Future<Color> slitPixel(
        List<CanvasNode> items,
        MoodboardPeekState peekState, {
        int x = 165,
        int y = 100,
      }) async {
        final node = CanvasNode(
          id: 'cover',
          type: NodeType.nestedBoard,
          x: 0,
          y: 0,
          width: 180,
          height: 232,
          payload: NestedBoardPayload(
            isMoodboard: true,
            boardName: 'Moodboard',
            hasShadow: false,
            subNodes: items,
          ),
        );
        final recorder = ui.PictureRecorder();
        NodePainter.paint(
          Canvas(recorder),
          node,
          imageCache: cache,
          moodboardPeekState: peekState,
        );
        final picture = recorder.endRecording();
        final image = await picture.toImage(180, 232);
        try {
          final bytes = (await image.toByteData())!;
          final offset = 4 * (y * 180 + x);
          return Color.fromARGB(
            bytes.getUint8(offset + 3),
            bytes.getUint8(offset),
            bytes.getUint8(offset + 1),
            bytes.getUint8(offset + 2),
          );
        } finally {
          image.dispose();
          picture.dispose();
        }
      }

      final first = imageItem('img-1', 'source:train');
      final second = imageItem('img-2', 'source:sketch');
      final video = CanvasNode(
        id: 'vid-1',
        type: NodeType.videoCard,
        x: 0,
        y: 0,
        width: 240,
        height: 150,
        payload: VideoPayload(title: 'clip.mp4'),
      );
      final map = CanvasNode(
        id: 'map-1',
        type: NodeType.mapCard,
        x: 0,
        y: 0,
        width: 240,
        height: 180,
        payload: MapPayload(locationTitle: 'Ragunan'),
      );

      // 0 items -> no backing layers behind cover.
      final emptySlit = await slitPixel(
        const [],
        const MoodboardPeekState.idle(),
      );
      expect(emptySlit.a, lessThan(0.1));

      // 1 item -> 1 backing layer (shifted +12 on x); x=175 stays clear.
      final resting = await slitPixel([first], const MoodboardPeekState.idle());
      expect(resting.a, greaterThan(0.9));
      expect(resting.r, greaterThan(0.8));
      expect(resting.b, lessThan(0.2));
      final oneItemOuter = await slitPixel(
        [first],
        const MoodboardPeekState.idle(),
        x: 175,
      );
      expect(oneItemOuter.a, lessThan(0.1));

      // 3 items (Image + Video + Map) -> 3 distinct layers, all with previews.
      final layer1 = await slitPixel(
        [first, video, map],
        const MoodboardPeekState.idle(),
        x: 163,
      );
      final layer2 = await slitPixel(
        [first, video, map],
        const MoodboardPeekState.idle(),
        x: 170,
      );
      final layer3 = await slitPixel(
        [first, video, map],
        const MoodboardPeekState.idle(),
        x: 176,
      );
      expect(layer1.r, greaterThan(0.8)); // Image preview
      expect(layer2.a, greaterThan(0.9));
      expect(layer2.b, lessThan(0.3)); // Video dark card (#0F172A), not white
      expect(layer3.a, greaterThan(0.9));
      expect(layer3.r, lessThan(0.3)); // Map dark card (#1E293B), not white

      // Hovering all 3 removes every preview and retracts all 3 layers.
      final peekingAll3 = await slitPixel(
        [first, video, map],
        const MoodboardPeekState(
          boardId: 'cover',
          progress: 1.0,
          peekingItemIds: {'img-1', 'vid-1', 'map-1'},
        ),
        x: 163,
      );
      expect(peekingAll3.a, lessThan(0.1));

      final peeking = await slitPixel(
        [first],
        const MoodboardPeekState(
          boardId: 'cover',
          progress: 1.0,
          peekingItemIds: {'img-1'},
        ),
      );
      // Only the cover's faint blur shadow (if any) reaches x=165; no opaque
      // backing sheet or tucked image remains in the slit.
      expect(peeking.a, lessThan(0.1));
      expect(peeking.r, lessThan(0.1));

      final remainingInSlit = await slitPixel(
        [first, second],
        const MoodboardPeekState(
          boardId: 'cover',
          progress: 1.0,
          peekingItemIds: {'img-1'},
        ),
      );
      expect(remainingInSlit.a, greaterThan(0.9));
      expect(remainingInSlit.b, greaterThan(0.8));
      expect(remainingInSlit.r, lessThan(0.2));
    },
  );

  group('NestedBoardPayload Model & Serialization Tests', () {
    test('NestedBoardPayload default initialization has correct values', () {
      final payload = NestedBoardPayload();
      expect(payload.boardName, 'Sub-Project Moodboard');
      expect(payload.childNodeCount, 0);
      expect(payload.subNodes, isEmpty);
      expect(payload.subEdges, isEmpty);
      expect(payload.tags, isEmpty);
      expect(payload.iconEmoji, '🗂');
      expect(payload.showGridPreview, isTrue);
    });

    test(
      'NestedBoardPayload serialization and deserialization with subNodes',
      () {
        final subNode = CanvasNode(
          id: 'sub_1',
          type: NodeType.stickyNote,
          name: 'Inner Note',
          x: 10,
          y: 20,
          width: 100,
          height: 80,
          payload: StickyNotePayload(text: 'Hello sub canvas'),
        );

        final payload = NestedBoardPayload(
          boardName: 'Brand Strategy Board',
          description: 'Nested moodboard for brand assets',
          tags: ['Design', 'Sprint1'],
          iconEmoji: '🚀',
          subNodes: [subNode],
          backgroundColor: const Color(0xFF1E1B4B),
          borderColor: const Color(0xFF818CF8),
        );

        final json = payload.toJson();
        expect(json['boardName'], 'Brand Strategy Board');
        expect(json['description'], 'Nested moodboard for brand assets');
        expect(json['childNodeCount'], 1);
        expect(json['iconEmoji'], '🚀');
        expect((json['tags'] as List).length, 2);

        final deserialized = NestedBoardPayload.fromJson(json);
        expect(deserialized.boardName, 'Brand Strategy Board');
        expect(deserialized.description, 'Nested moodboard for brand assets');
        expect(deserialized.subNodes.length, 1);
        expect(deserialized.subNodes.first.id, 'sub_1');
        expect(deserialized.subNodes.first.name, 'Inner Note');
        expect(deserialized.childNodeCount, 1);
      },
    );

    test('NestedBoardPayload copyWith and clone work correctly', () {
      final original = NestedBoardPayload(
        boardName: 'Original Board',
        tags: ['Alpha'],
        iconEmoji: '📁',
      );

      final cloned = original.clone();
      expect(cloned.boardName, original.boardName);
      expect(cloned.tags, original.tags);
      expect(cloned.iconEmoji, original.iconEmoji);

      final updated = original.copyWith(
        boardName: 'Updated Board',
        iconEmoji: '🎨',
      );
      expect(updated.boardName, 'Updated Board');
      expect(updated.iconEmoji, '🎨');
      expect(updated.tags, original.tags);
    });
  });

  group('NestedBoard Canvas Painter Tests', () {
    testWidgets('NodePainter renders NestedBoard node without throwing', (
      tester,
    ) async {
      final subNode = CanvasNode(
        id: 'sub_note',
        type: NodeType.stickyNote,
        name: 'Mini Note',
        x: 0,
        y: 0,
        width: 60,
        height: 40,
        payload: StickyNotePayload(text: 'Mini'),
      );

      final node = CanvasNode(
        id: 'nested_1',
        type: NodeType.nestedBoard,
        name: 'Product Specs',
        x: 50,
        y: 50,
        width: 280,
        height: 180,
        payload: NestedBoardPayload(
          boardName: 'Product Specs Board',
          subNodes: [subNode],
          tags: ['Tech'],
          iconEmoji: '🗂',
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CustomPaint(
              size: const Size(400, 300),
              painter: _TestNestedBoardPainter(node: node),
            ),
          ),
        ),
      );

      expect(find.byType(CustomPaint), findsWidgets);
    });
  });
}

class _TestNestedBoardPainter extends CustomPainter {
  final CanvasNode node;
  _TestNestedBoardPainter({required this.node});

  @override
  void paint(Canvas canvas, Size size) {
    NodePainter.paint(canvas, node);
  }

  @override
  bool shouldRepaint(covariant _TestNestedBoardPainter oldDelegate) => true;
}
