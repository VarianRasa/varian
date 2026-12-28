import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/model3d_payload.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/stacki_style.dart';
import 'package:varian/features/canvas/presentation/painters/node_painter.dart';

void main() {
  group('Family 3 Media Styles (Task 3)', () {
    test('VideoPayload visual & grading fields round-trip JSON cleanly', () {
      final video = VideoPayload(
        title: 'Promo Reel',
        fit: 'contain',
        cornerRadius: 24,
        frameless: true,
        borderColor: const Color(0xFF38BDF8),
        borderWidth: 2,
        hasShadow: true,
        shadowBlur: 18,
        flipHorizontal: true,
        flipVertical: false,
        grading: const CanvasColorGrading(
          brightness: 0.15,
          contrast: 1.25,
          saturation: 1.3,
          sharpness: 0.6,
          hue: 20,
          blur: 2.0,
          vignette: 0.3,
          filterPresetId: 'vivid',
        ),
      );
      final decoded = VideoPayload.fromJson(video.toJson());
      expect(decoded.fit, 'contain');
      expect(decoded.cornerRadius, 24);
      expect(decoded.frameless, isTrue);
      expect(decoded.borderColor, const Color(0xFF38BDF8));
      expect(decoded.borderWidth, 2);
      expect(decoded.hasShadow, isTrue);
      expect(decoded.shadowBlur, 18);
      expect(decoded.flipHorizontal, isTrue);
      expect(decoded.grading, video.grading);

      // Legacy JSON with no style keys decodes to backward-compatible defaults.
      final legacy = VideoPayload.fromJson({'title': 'Legacy'});
      expect(legacy.cornerRadius, 14.0);
      expect(legacy.frameless, isFalse);
      expect(legacy.grading.isIdentity, isTrue);
    });

    test('Audio, AnnotatedImage, Sticker, and Model3D styles round-trip', () {
      final audio = AudioPayload(
        backgroundColor: const Color(0xFF0F172A),
        accentColor: const Color(0xFFEC4899),
        waveformColor: const Color(0xFF22D3EE),
        textColor: const Color(0xFFFFFFFF),
        cornerRadius: 20,
        borderColor: const Color(0xFF334155),
        borderWidth: 1.5,
        hasShadow: true,
        frameless: true,
      );
      final audioDecoded = AudioPayload.fromJson(audio.toJson());
      expect(audioDecoded.waveformColor, const Color(0xFF22D3EE));
      expect(audioDecoded.frameless, isTrue);
      expect(audioDecoded.cornerRadius, 20);

      final annotated = AnnotatedImagePayload(
        cornerRadius: 16,
        strokeColor: const Color(0xFF818CF8),
        strokeWidth: 2.5,
        hasShadow: true,
        flipHorizontal: true,
        grading: const CanvasColorGrading(sharpness: 0.5, contrast: 1.2),
      );
      final annotatedDecoded = AnnotatedImagePayload.fromJson(
        annotated.toJson(),
      );
      expect(annotatedDecoded.cornerRadius, 16);
      expect(annotatedDecoded.grading.sharpness, 0.5);

      final sticker = StickerPayload(
        outlineWidth: 3.0,
        outlineColor: 0xFFFFFFFF,
        shadowBlur: 12.0,
        tintColor: 0xFF38BDF8,
        tintOpacity: 0.3,
      );
      final stickerDecoded = StickerPayload.fromJson(sticker.toJson());
      expect(stickerDecoded.outlineWidth, 3.0);
      expect(stickerDecoded.tintColor, 0xFF38BDF8);

      final model = Model3DPayload(
        backgroundColor: 0xFF111827,
        cornerRadius: 18,
        borderColor: 0xFF6366F1,
        borderWidth: 2,
        hasShadow: true,
      );
      final modelDecoded = Model3DPayload.fromJson(model.toJson());
      expect(modelDecoded.backgroundColor, 0xFF111827);
      expect(modelDecoded.cornerRadius, 18);
      expect(modelDecoded.hasShadow, isTrue);
    });

    test(
      'NodePainter paints styled Video, Audio, and AnnotatedImage cleanly',
      () {
        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder);
        for (final node in [
          CanvasNode(
            id: 'vid-1',
            type: NodeType.videoCard,
            x: 0,
            y: 0,
            width: 320,
            height: 180,
            payload: VideoPayload(
              frameless: true,
              cornerRadius: 20,
              borderColor: const Color(0xFF38BDF8),
              borderWidth: 2,
              hasShadow: true,
              grading: const CanvasColorGrading(
                brightness: 0.1,
                sharpness: 0.4,
                vignette: 0.25,
              ),
            ),
          ),
          CanvasNode(
            id: 'aud-1',
            type: NodeType.audioCard,
            x: 340,
            y: 0,
            width: 260,
            height: 80,
            payload: AudioPayload(
              frameless: true,
              backgroundColor: const Color(0xFF111827),
              waveformColor: const Color(0xFFF472B6),
            ),
          ),
          CanvasNode(
            id: 'ann-1',
            type: NodeType.annotatedImage,
            x: 0,
            y: 200,
            width: 240,
            height: 160,
            payload: AnnotatedImagePayload(
              cornerRadius: 16,
              hasShadow: true,
              grading: const CanvasColorGrading(vignette: 0.3),
            ),
          ),
        ]) {
          NodePainter.paint(canvas, node);
        }
        recorder.endRecording().dispose();
      },
    );
  });
}
