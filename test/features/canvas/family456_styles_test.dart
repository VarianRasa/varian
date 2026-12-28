import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/painters/node_painter.dart';

void main() {
  group('Family 4, 5 & 6 Specialist Styles (Task 4)', () {
    test(
      'Text, StickyNote, CodeBlock, FlipCard, ActionButton, Embed, ColorSwatch, SpinnerWheel round-trip',
      () {
        final text = TextPayload(
          text: 'Gradient Title',
          color: const Color(0xFF38BDF8),
          gradientEndColor: const Color(0xFFC084FC),
          gradientAngle: 45,
        );
        final textDecoded = TextPayload.fromJson(text.toJson());
        expect(textDecoded.gradientEndColor, const Color(0xFFC084FC));
        expect(textDecoded.gradientAngle, 45);

        final sticky = StickyNotePayload(
          cornerRadius: 16,
          borderColor: const Color(0xFFD97706),
          borderWidth: 2,
          hasShadow: false,
        );
        final stickyDecoded = StickyNotePayload.fromJson(sticky.toJson());
        expect(stickyDecoded.cornerRadius, 16);
        expect(stickyDecoded.borderWidth, 2);
        expect(stickyDecoded.hasShadow, isFalse);

        final code = CodeBlockPayload(
          code: 'void main() {}',
          codeTheme: 'dracula',
          fontSize: 14,
          cornerRadius: 10,
          borderColor: const Color(0xFF8B5CF6),
          borderWidth: 1.5,
        );
        final codeDecoded = CodeBlockPayload.fromJson(code.toJson());
        expect(codeDecoded.codeTheme, 'dracula');
        expect(codeDecoded.fontSize, 14);
        expect(codeDecoded.cornerRadius, 10);

        final flip = FlipCardPayload(
          textColor: const Color(0xFF1E293B),
          cornerRadius: 18,
          borderWidth: 2,
          fontSize: 18,
        );
        final flipDecoded = FlipCardPayload.fromJson(flip.toJson());
        expect(flipDecoded.cornerRadius, 18);
        expect(flipDecoded.fontSize, 18);

        final btn = ActionButtonPayload(
          gradientEndColor: const Color(0xFF9333EA),
          textColor: Colors.white,
          cornerRadius: 8,
          borderWidth: 1.5,
          fontSize: 15,
        );
        final btnDecoded = ActionButtonPayload.fromJson(btn.toJson());
        expect(btnDecoded.gradientEndColor, const Color(0xFF9333EA));
        expect(btnDecoded.cornerRadius, 8);

        final spinner = SpinnerWheelPayload(
          segmentColors: const [Color(0xFFEF4444), Color(0xFF3B82F6)],
          backgroundColor: const Color(0xFF0F172A),
          pointerColor: const Color(0xFFFACC15),
        );
        final spinnerDecoded = SpinnerWheelPayload.fromJson(spinner.toJson());
        expect(spinnerDecoded.segmentColors, hasLength(2));
        expect(spinnerDecoded.backgroundColor, const Color(0xFF0F172A));

        final embed = EmbedPayload(
          url: 'https://example.com',
          cornerRadius: 20,
          borderWidth: 2,
          frameless: true,
        );
        final embedDecoded = EmbedPayload.fromJson(embed.toJson());
        expect(embedDecoded.frameless, isTrue);
        expect(embedDecoded.cornerRadius, 20);

        final swatch = ColorSwatchPayload(
          cornerRadius: 14,
          borderWidth: 2,
          showHexLabel: false,
        );
        final swatchDecoded = ColorSwatchPayload.fromJson(swatch.toJson());
        expect(swatchDecoded.showHexLabel, isFalse);
        expect(swatchDecoded.cornerRadius, 14);
      },
    );

    test('NodePainter paints upgraded Family 4-6 nodes without errors', () {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      for (final node in [
        CanvasNode(
          id: 'txt-grad',
          type: NodeType.text,
          x: 0,
          y: 0,
          width: 220,
          height: 60,
          payload: TextPayload(
            text: 'Hero',
            gradientEndColor: const Color(0xFFEC4899),
          ),
        ),
        CanvasNode(
          id: 'sticky-1',
          type: NodeType.stickyNote,
          x: 0,
          y: 80,
          width: 180,
          height: 140,
          payload: StickyNotePayload(
            cornerRadius: 16,
            borderWidth: 2,
            hasShadow: false,
          ),
        ),
        CanvasNode(
          id: 'code-dracula',
          type: NodeType.codeBlock,
          x: 200,
          y: 0,
          width: 280,
          height: 180,
          payload: CodeBlockPayload(
            code: 'print("hello");',
            codeTheme: 'dracula',
            borderWidth: 1.5,
          ),
        ),
        CanvasNode(
          id: 'flip-1',
          type: NodeType.flipCard,
          x: 500,
          y: 0,
          width: 200,
          height: 140,
          payload: FlipCardPayload(cornerRadius: 20, fontSize: 18),
        ),
        CanvasNode(
          id: 'btn-1',
          type: NodeType.actionButton,
          x: 500,
          y: 160,
          width: 180,
          height: 48,
          payload: ActionButtonPayload(
            gradientEndColor: const Color(0xFF7C3AED),
            cornerRadius: 10,
          ),
        ),
        CanvasNode(
          id: 'spin-1',
          type: NodeType.spinnerWheel,
          x: 0,
          y: 260,
          width: 240,
          height: 280,
          payload: SpinnerWheelPayload(
            segmentColors: const [Color(0xFF10B981), Color(0xFF6366F1)],
          ),
        ),
      ]) {
        NodePainter.paint(canvas, node);
      }
      recorder.endRecording().dispose();
    });
  });
}
