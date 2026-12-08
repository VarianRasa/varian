import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/painters/grid_painter.dart';
import 'package:varian/features/canvas/presentation/painters/node_painter.dart';

Future<ui.Image> _render(AlignmentScalePayload payload) async {
  final recorder = ui.PictureRecorder();
  NodePainter.paint(
    Canvas(recorder),
    CanvasNode(
      id: 'alignment-marker',
      type: NodeType.alignmentScale,
      x: 0,
      y: 0,
      width: 420,
      height: 260,
      payload: payload,
    ),
    renderTokens: CanvasRenderTokens.dark,
  );
  return recorder.endRecording().toImage(420, 260);
}

Future<Color> _pixel(ui.Image image, int x, int y) async {
  final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  final index = (y * image.width + x) * 4;
  return Color.fromARGB(
    255,
    bytes!.getUint8(index),
    bytes.getUint8(index + 1),
    bytes.getUint8(index + 2),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'alignment marker is a down-pointing triangle with a percent label',
    () async {
      final image = await _render(
        AlignmentScalePayload().withMarker('user', 0.5),
      );
      addTearDown(image.dispose);

      // The marker is centered at x=210; its colored tip sits below the track.
      final markerTip = await _pixel(image, 210, 144);
      expect(markerTip, const Color(0xFF2563EB));

      // The percentage label sits above the marker and uses readable surface ink.
      final labelInk = await _pixel(image, 210, 123);
      expect(labelInk, isNot(const Color(0xFF2563EB)));
    },
  );

  test('paints the custom title for multi-question scales', () async {
    final titled = await _render(
      AlignmentScalePayload(
        title: 'Roadmap Alignment',
      ).addQuestion(id: 'question-2', prompt: 'Delivery confidence?'),
    );
    final untitled = await _render(
      AlignmentScalePayload(
        title: '',
      ).addQuestion(id: 'question-2', prompt: 'Delivery confidence?'),
    );
    addTearDown(titled.dispose);
    addTearDown(untitled.dispose);

    var differingPixels = 0;
    for (var y = 8; y < 36; y++) {
      for (var x = 8; x < 170; x++) {
        if (await _pixel(titled, x, y) != await _pixel(untitled, x, y)) {
          differingPixels++;
        }
      }
    }
    expect(differingPixels, greaterThan(0));
  });
}
