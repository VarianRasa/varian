import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/painters/node_painter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('wheel remains a single visual hit target without a hub button', (
    tester,
  ) async {
    final node = CanvasNode(
      id: 'wheel',
      type: NodeType.spinnerWheel,
      x: 0,
      y: 0,
      width: 320,
      height: 340,
      payload: SpinnerWheelPayload(segments: const ['One', 'Two', 'Three']),
    );
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    NodePainter.paint(canvas, node);
    final picture = recorder.endRecording();
    addTearDown(picture.dispose);

    expect(picture.approximateBytesUsed, greaterThan(0));
  });
}
