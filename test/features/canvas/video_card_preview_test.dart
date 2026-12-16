import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/ai/data/video_artifact_store.dart';
import 'package:varian/features/canvas/presentation/painters/node_painter.dart';
import 'package:varian/features/canvas/utils/canvas_image_cache.dart';
import 'package:varian/features/media/data/media_artifact_store.dart';
import 'package:varian/features/media/data/transient_media_source_resolver.dart';

Uint8List _solidPng(int r, int g, int b) {
  final image = img.Image(width: 64, height: 36);
  img.fill(image, color: img.ColorRgb8(r, g, b));
  return Uint8List.fromList(img.encodePng(image));
}

Future<Color> _paintVideoPixel(
  CanvasNode node,
  CanvasImageCache cache, {
  int x = 30,
  int y = 30,
}) async {
  final recorder = ui.PictureRecorder();
  NodePainter.paint(Canvas(recorder), node, imageCache: cache);
  final picture = recorder.endRecording();
  final rendered = await picture.toImage(
    node.width.round(),
    node.height.round(),
  );
  try {
    final bytes = (await rendered.toByteData())!;
    final offset = 4 * (y * node.width.round() + x);
    return Color.fromARGB(
      bytes.getUint8(offset + 3),
      bytes.getUint8(offset),
      bytes.getUint8(offset + 1),
      bytes.getUint8(offset + 2),
    );
  } finally {
    rendered.dispose();
    picture.dispose();
  }
}

void main() {
  test(
    'videoThumbnailCacheKey keeps opaque references and rejects query URLs',
    () {
      final cache = CanvasImageCache.scoped();
      addTearDown(cache.dispose);

      expect(
        cache.videoThumbnailCacheKey(
          VideoPayload(
            videoArtifactReference:
                'varian-video://0123456789abcdef0123456789abcdef',
          ),
        ),
        'vthumb:artifact:varian-video://0123456789abcdef0123456789abcdef',
      );
      expect(
        cache.videoThumbnailCacheKey(
          VideoPayload(videoUrl: 'https://cdn.example.com/clip.mp4'),
        ),
        'vthumb:url:https://cdn.example.com/clip.mp4',
      );
      expect(
        cache.videoThumbnailCacheKey(
          VideoPayload(
            videoUrl: 'https://cdn.example.com/clip.mp4?token=secret',
          ),
        ),
        isNull,
      );
    },
  );

  test(
    'unselected video card lazily extracts and renders video preview frame',
    () async {
      final videoStore = MemoryVideoArtifactStore();
      final artifact = await videoStore.save(
        Uint8List.fromList([0, 0, 0, 16, ...'ftypisom'.codeUnits, 0, 0, 0, 0]),
        fileName: 'neon ace 2.mp4',
      );
      final cache = CanvasImageCache.scoped();
      addTearDown(cache.dispose);
      var calls = 0;
      Uint8List? receivedBytes;
      cache.configureVideoSourceResolver(
        TransientMediaSourceResolver(
          artifactStore: MemoryMediaArtifactStore(),
          videoArtifactStore: videoStore,
        ),
        thumbnailLoader: (payload, {sourceBytes, sourceFileName}) async {
          calls++;
          receivedBytes = sourceBytes;
          return _solidPng(0, 180, 72);
        },
      );
      final repainted = Completer<void>();
      cache.addListener(() {
        if (calls > 0 && !repainted.isCompleted) repainted.complete();
      });

      final node = CanvasNode(
        id: 'video-1',
        type: NodeType.videoCard,
        x: 0,
        y: 0,
        width: 240,
        height: 150,
        payload: VideoPayload(
          title: 'neon ace 2.mp4',
          videoArtifactReference: artifact.reference,
        ),
      );

      final before = await _paintVideoPixel(node, cache);
      expect(before.b, lessThan(0.25));
      expect(before.g, lessThan(0.2));

      await repainted.future.timeout(const Duration(seconds: 5));
      expect(receivedBytes, isNotNull);
      final after = await _paintVideoPixel(node, cache);
      expect(after.g, greaterThan(0.6));
      expect(after.r, lessThan(0.15));
      expect(calls, 1);
    },
  );

  test(
    'failed video thumbnail extraction does not retry in a tight loop',
    () async {
      final cache = CanvasImageCache.scoped();
      addTearDown(cache.dispose);
      var calls = 0;
      final attempted = Completer<void>();
      cache.configureVideoSourceResolver(
        TransientMediaSourceResolver(
          artifactStore: MemoryMediaArtifactStore(),
          videoArtifactStore: MemoryVideoArtifactStore(),
        ),
        thumbnailLoader: (payload, {sourceBytes, sourceFileName}) async {
          calls++;
          if (!attempted.isCompleted) attempted.complete();
          return null;
        },
      );

      final node = CanvasNode(
        id: 'video-bad',
        type: NodeType.videoCard,
        x: 0,
        y: 0,
        width: 240,
        height: 150,
        payload: VideoPayload(
          title: 'broken.mp4',
          videoUrl: 'https://cdn.example.com/broken.mp4',
        ),
      );

      await _paintVideoPixel(node, cache);
      await attempted.future.timeout(const Duration(seconds: 5));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await _paintVideoPixel(node, cache);
      expect(calls, 1);
    },
  );

  test(
    'primeVideoThumbnail caches in-memory video frame immediately',
    () async {
      final cache = CanvasImageCache.scoped();
      addTearDown(cache.dispose);
      cache.configureVideoSourceResolver(
        TransientMediaSourceResolver(
          artifactStore: MemoryMediaArtifactStore(),
          videoArtifactStore: MemoryVideoArtifactStore(),
        ),
        thumbnailLoader: (payload, {sourceBytes, sourceFileName}) async =>
            sourceBytes != null ? _solidPng(220, 40, 40) : null,
      );

      final payload = VideoPayload(
        title: 'uploaded.mp4',
        videoArtifactReference:
            'varian-video://fedcba9876543210fedcba9876543210',
      );
      await cache.primeVideoThumbnail(
        payload,
        sourceBytes: Uint8List.fromList([0, 0, 0, 16]),
        sourceFileName: 'uploaded.mp4',
      );

      final node = CanvasNode(
        id: 'video-primed',
        type: NodeType.videoCard,
        x: 0,
        y: 0,
        width: 240,
        height: 150,
        payload: payload,
      );
      final pixel = await _paintVideoPixel(node, cache);
      expect(pixel.r, greaterThan(0.75));
      expect(pixel.g, lessThan(0.25));

      // Center of the unselected card renders the extracted frame directly
      // without the orange play button circle overlay.
      final centerPixel = await _paintVideoPixel(node, cache, x: 120, y: 67);
      expect(centerPixel.r, greaterThan(0.75));
      expect(centerPixel.g, lessThan(0.25));
      expect(centerPixel.b, lessThan(0.25));
    },
  );
}
