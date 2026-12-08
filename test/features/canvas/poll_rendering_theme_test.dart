import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/painters/grid_painter.dart';
import 'package:varian/features/canvas/presentation/painters/node_painter.dart';

Future<Color> _renderPollPixel(
  CanvasRenderTokens tokens,
  Offset position, {
  PollPayload? payload,
}) async {
  final recorder = ui.PictureRecorder();
  NodePainter.paint(
    Canvas(recorder),
    CanvasNode(
      id: 'poll',
      type: NodeType.poll,
      x: 0,
      y: 0,
      width: 300,
      height: 200,
      payload: payload ?? PollPayload(),
    ),
    renderTokens: tokens,
  );
  final image = await recorder.endRecording().toImage(300, 200);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  final index = (position.dy.toInt() * 300 + position.dx.toInt()) * 4;
  final color = Color.fromARGB(
    255,
    bytes!.getUint8(index),
    bytes.getUint8(index + 1),
    bytes.getUint8(index + 2),
  );
  image.dispose();
  return color;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('poll card and header match active canvas theme', () async {
    expect(
      await _renderPollPixel(CanvasRenderTokens.dark, const Offset(20, 100)),
      CanvasRenderTokens.dark.panelElevated,
    );
    expect(
      await _renderPollPixel(CanvasRenderTokens.light, const Offset(20, 100)),
      Colors.white,
    );

    final darkHeader = await _renderPollPixel(
      CanvasRenderTokens.dark,
      const Offset(20, 5),
    );
    final darkTheme = CanvasRenderTokens.dark;
    expect(darkHeader, isNot(Colors.white));
    expect(darkHeader, isNot(darkTheme.panelElevated));

    const userId = 'current-user';
    final poll = PollPayload(
      options: [
        PollOption(id: 'single-choice', label: 'One'),
        PollOption(id: 'single-choice-other', label: 'Two'),
      ],
    ).withVote('single-choice', userId);
    final singleChoiceIndicator = await _renderPollPixel(
      CanvasRenderTokens.dark,
      const Offset(15, 65),
      payload: poll,
    );
    expect(singleChoiceIndicator, CanvasRenderTokens.dark.accent);

    final multiChoice = poll.copyWith(allowMultiple: true);
    final checkboxIndicator = await _renderPollPixel(
      CanvasRenderTokens.dark,
      const Offset(15, 65),
      payload: multiChoice,
    );
    expect(checkboxIndicator, CanvasRenderTokens.dark.accent);
  });
}
