import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/painters/node_painter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ImagePayload Model & Serialization Tests', () {
    test('default initialization has proper defaults', () {
      final payload = ImagePayload();
      expect(payload.fit, 'cover');
      expect(payload.cornerRadius, 0.0);
      expect(payload.grayscale, false);
      expect(payload.sepia, false);
      expect(payload.invert, false);
      expect(payload.brightness, 0.0);
      expect(payload.contrast, 1.0);
      expect(payload.blur, 0.0);
      expect(payload.flipHorizontal, false);
      expect(payload.flipVertical, false);
    });

    test(
      'serializes and deserializes filters, styling and corners correctly',
      () {
        final payload = ImagePayload(
          assetId: 'banner.png',
          localPath: '/tmp/test.png',
          url: 'https://example.com/test.png',
          fit: 'contain',
          caption: 'Hero Banner',
          cornerRadius: 12.0,
          independentCorners: true,
          topLeftRadius: 10,
          topRightRadius: 20,
          bottomRightRadius: 30,
          bottomLeftRadius: 40,
          strokeColor: const Color(0xFFEF4444),
          strokeWidth: 3.5,
          strokeStyle: StrokeStyle.dashed,
          hasShadow: true,
          shadowColor: const Color(0xFF000000),
          shadowBlur: 16.0,
          grayscale: true,
          sepia: false,
          invert: true,
          brightness: 0.25,
          contrast: 1.5,
          blur: 4.0,
          flipHorizontal: true,
          flipVertical: false,
        );

        final json = payload.toJson();
        final parsed = ImagePayload.fromJson(json);

        expect(parsed.assetId, 'banner.png');
        expect(parsed.localPath, '/tmp/test.png');
        expect(parsed.url, 'https://example.com/test.png');
        expect(parsed.fit, 'contain');
        expect(parsed.caption, 'Hero Banner');
        expect(parsed.independentCorners, true);
        expect(parsed.topLeftRadius, 10.0);
        expect(parsed.topRightRadius, 20.0);
        expect(parsed.bottomRightRadius, 30.0);
        expect(parsed.bottomLeftRadius, 40.0);
        expect(parsed.strokeColor, const Color(0xFFEF4444));
        expect(parsed.strokeWidth, 3.5);
        expect(parsed.strokeStyle, StrokeStyle.dashed);
        expect(parsed.hasShadow, true);
        expect(parsed.grayscale, true);
        expect(parsed.invert, true);
        expect(parsed.brightness, 0.25);
        expect(parsed.contrast, 1.5);
        expect(parsed.blur, 4.0);
        expect(parsed.flipHorizontal, true);
        expect(parsed.flipVertical, false);
      },
    );

    test('clone and copyWith maintain all image properties', () {
      final original = ImagePayload(
        caption: 'Design Concept',
        fit: 'fill',
        cornerRadius: 15.0,
        grayscale: true,
      );

      final cloned = original.clone();
      expect(cloned.caption, 'Design Concept');
      expect(cloned.fit, 'fill');
      expect(cloned.cornerRadius, 15.0);
      expect(cloned.grayscale, true);

      final updated = original.copyWith(caption: 'Updated Title', sepia: true);
      expect(updated.caption, 'Updated Title');
      expect(updated.sepia, true);
      expect(updated.fit, 'fill');
    });
  });

  group('NodePainter Image Rendering Tests', () {
    test('renders placeholder without crashing when image is not loaded', () {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);

      final node = CanvasNode(
        id: 'img_test_1',
        type: NodeType.image,
        x: 0,
        y: 0,
        width: 300,
        height: 200,
        payload: ImagePayload(
          caption: 'Sample Image',
          cornerRadius: 8.0,
          strokeColor: Colors.blue,
          strokeWidth: 2.0,
        ),
      );

      expect(() => NodePainter.paint(canvas, node), returnsNormally);
      final picture = recorder.endRecording();
      expect(picture, isNotNull);
    });
  });
}
