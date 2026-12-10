import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart' hide Viewport;
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/viewport.dart';
import 'package:varian/features/canvas/presentation/painters/canvas_painter.dart';
import 'package:varian/features/canvas/presentation/painters/node_painter.dart';

void main() {
  test('Frame painter draws canonical fills in order', () async {
    final pixel = await _renderPixel(
      _frame(
        fills: const [
          FrameFill(color: Color(0xFFFF0000)),
          FrameFill(color: Color(0xFF0000FF)),
        ],
      ),
      x: 30,
      y: 30,
    );
    expect(pixel, const Color(0xFF0000FF));
  });

  test('Frame painter applies independent opacity and blend mode', () async {
    final opacity = await _renderPixel(
      _frame(
        fills: const [
          FrameFill(color: Color(0xFFFF0000)),
          FrameFill(color: Color(0xFF0000FF), opacity: 0.5),
        ],
      ),
      x: 30,
      y: 30,
    );
    expect((opacity.r * 255).round(), 128);
    expect((opacity.b * 255).round(), 128);

    final multiply = await _renderPixel(
      _frame(
        fills: const [
          FrameFill(color: Color(0xFFFF0000)),
          FrameFill(color: Color(0xFF808080), blendMode: 'multiply'),
        ],
      ),
      x: 30,
      y: 30,
    );
    expect((multiply.r * 255).round(), 128);
    expect(multiply.g, 0);
  });

  test('Frame painter renders shadow outside frame bounds', () async {
    final pixel = await _renderPixel(
      _frame(
        effects: [
          FrameEffect(
            type: FrameEffectType.dropShadow,
            color: const Color(0xFFFF0000),
            offsetX: 20,
          ),
        ],
      ),
      x: 60,
      y: 25,
    );
    expect(pixel.a, greaterThan(0));
    expect(pixel.r, 1);
  });

  test('Frame painter honors per-corner radii and invisible fills', () async {
    final frame = CanvasNode(
      id: 'rounded-frame',
      type: NodeType.frame,
      x: 0,
      y: 0,
      width: 60,
      height: 60,
      payload: FramePayload(
        cornerRadius: 0,
        cornerRadii: const FrameCornerRadii(topLeft: 20),
        fills: const [FrameFill(color: Color(0xFFFF0000))],
        strokes: const [],
      ),
    );
    expect((await _renderPixel(frame, x: 1, y: 1)).a, 0);
    expect((await _renderPixel(frame, x: 58, y: 1)).a, 1);

    final invisible = await _renderPixel(
      _frame(
        fills: const [FrameFill(color: Color(0xFFFF0000), visible: false)],
      ),
      x: 30,
      y: 30,
    );
    expect(invisible.a, 0);
  });

  test('Frame painter honors distinct per-side stroke weights', () async {
    final frame = _frame(
      fills: const [],
      strokes: [
        FrameStroke(
          color: const Color(0xFFFF0000),
          weight: 8,
          position: FrameStrokePosition.inside,
          topWeight: 8,
          rightWeight: 2,
          bottomWeight: 8,
          leftWeight: 2,
        ),
      ],
    );

    final thickTop = await _renderPixel(frame, x: 35, y: 1);
    final thinLeft = await _renderPixel(frame, x: 1, y: 25);
    final center = await _renderPixel(frame, x: 25, y: 25);

    expect(thickTop.r, 1);
    expect(thinLeft.r, 1);
    expect(center.a, 0);
  });

  test(
    'Frame painter keeps cleared fills and invisible effects transparent',
    () async {
      expect((await _renderPixel(_frame(fills: const []), x: 30, y: 30)).a, 0);
      final pixel = await _renderPixel(
        _frame(
          fills: const [],
          effects: [
            FrameEffect(
              type: FrameEffectType.dropShadow,
              color: const Color(0xFFFF0000),
              offsetX: 20,
              visible: false,
            ),
          ],
        ),
        x: 60,
        y: 25,
      );
      expect(pixel.a, 0);
    },
  );

  test('Frame painter applies inner shadow over its white surface', () async {
    final frame = _frame(
      fills: const [FrameFill(color: Color(0xFFFFFFFF))],
      effects: [
        FrameEffect(
          type: FrameEffectType.innerShadow,
          color: const Color(0xFF000000),
          offsetX: 10,
        ),
      ],
      strokes: const [],
    );

    final shadowEdge = await _renderPixel(frame, x: 58, y: 35);
    final center = await _renderPixel(frame, x: 35, y: 35);

    expect(shadowEdge.r, lessThan(0.5));
    expect(center.r, 1);
  });

  test('Canvas painter skips non-descendant content from layer blur', () async {
    final blurred = _frame(
      fills: const [FrameFill(color: Color(0xFFFF0000))],
      effects: [FrameEffect(type: FrameEffectType.layerBlur, blurRadius: 5)],
      strokes: const [],
    );
    final outside = CanvasNode(
      id: 'outside-frame',
      type: NodeType.rectangle,
      x: 62,
      y: 30,
      width: 10,
      height: 10,
      payload: ShapePayload(fill: const Color(0xFF0000FF), strokeWidth: 0),
    );

    final image = await _render(
      blurred,
      throughCanvasPainter: true,
      extraNodes: [outside],
    );

    expect(image.pixel(64, 35).b, 1);
    expect(image.pixel(64, 35).r, 0);
  });

  test('Canvas painter clears blur layers before later siblings', () async {
    final blurred = _frame(
      fills: const [FrameFill(color: Color(0xFFFF0000))],
      effects: [FrameEffect(type: FrameEffectType.layerBlur, blurRadius: 5)],
      strokes: const [],
    );
    final laterSibling = CanvasNode(
      id: 'later-sibling',
      type: NodeType.rectangle,
      x: 62,
      y: 30,
      width: 10,
      height: 10,
      payload: ShapePayload(fill: const Color(0xFF0000FF), strokeWidth: 0),
    );

    final image = await _render(
      blurred,
      throughCanvasPainter: true,
      extraNodes: [laterSibling],
    );
    final sharp = await _render(
      _frame(
        fills: const [FrameFill(color: Color(0xFFFF0000))],
        strokes: const [],
      ),
      throughCanvasPainter: true,
      extraNodes: [laterSibling],
    );

    expect(image.pixel(64, 35).b, 1);
    expect(image.pixel(64, 35).r, 0);
    expect(image.pixel(64, 35), sharp.pixel(64, 35));
  });

  test('Nested Frame blur restores ancestor clipping safely', () async {
    final parent = CanvasNode(
      id: 'clip-parent',
      type: NodeType.frame,
      x: 20,
      y: 20,
      width: 20,
      height: 20,
      payload: FramePayload(clipContent: true),
    );
    final childFrame = CanvasNode(
      id: 'blur-child-frame',
      type: NodeType.frame,
      x: 30,
      y: 25,
      width: 20,
      height: 20,
      parentId: parent.id,
      payload: FramePayload(
        fills: const [FrameFill(color: Color(0xFFFF0000))],
        effects: [FrameEffect(type: FrameEffectType.layerBlur, blurRadius: 4)],
      ),
    );

    final image = await _render(
      parent,
      throughCanvasPainter: true,
      extraNodes: [childFrame],
    );

    expect(image.pixel(35, 35).a, greaterThan(0));
    expect(image.pixel(45, 35).a, 0);
  });

  test(
    'Canvas painter applies Frame layer blur to its isolated composite',
    () async {
      final sharp = _frame(
        fills: const [FrameFill(color: Color(0xFFFF0000))],
        strokes: const [],
      );
      final blurred = _frame(
        fills: const [FrameFill(color: Color(0xFFFF0000))],
        effects: [FrameEffect(type: FrameEffectType.layerBlur, blurRadius: 5)],
        strokes: const [],
      );
      final blurredEdge = (await _render(
        blurred,
        throughCanvasPainter: true,
      )).pixel(8, 35);
      final sharpEdge = (await _render(sharp)).pixel(8, 35);
      expect(blurredEdge.a, greaterThan(0));
      expect(blurredEdge.a, lessThan(1));
      expect(sharpEdge.a, 1);
    },
  );
}

CanvasNode _frame({
  List<FrameFill>? fills,
  List<FrameStroke>? strokes,
  List<FrameEffect>? effects,
}) => CanvasNode(
  id: 'frame-render',
  type: NodeType.frame,
  x: 10,
  y: 10,
  width: 50,
  height: 50,
  payload: FramePayload(fills: fills, effects: effects, strokes: strokes),
);

Future<Color> _renderPixel(
  CanvasNode frame, {
  required int x,
  required int y,
}) async => (await _render(frame)).pixel(x, y);

Future<_RenderedFrame> _render(
  CanvasNode frame, {
  bool throughCanvasPainter = false,
  List<CanvasNode> extraNodes = const [],
}) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  if (throughCanvasPainter) {
    CanvasPainter(
      nodes: [frame, ...extraNodes],
      viewport: const Viewport(x: 0, y: 0, zoom: 1),
      selectedNodeIds: const {},
      renderEdges: false,
      renderForeground: false,
    ).paint(canvas, const Size(100, 100));
  } else {
    canvas.save();
    canvas.translate(-frame.x, -frame.y);
    NodePainter.paint(canvas, frame);
    canvas.restore();
  }
  final picture = recorder.endRecording();
  final image = await picture.toImage(100, 100);
  picture.dispose();
  try {
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (data == null) throw StateError('No image bytes.');
    return _RenderedFrame(data);
  } finally {
    image.dispose();
  }
}

class _RenderedFrame {
  const _RenderedFrame(this.data);
  final ByteData data;
  Color pixel(int x, int y) {
    final offset = (y * 100 + x) * 4;
    return Color.fromARGB(
      data.getUint8(offset + 3),
      data.getUint8(offset),
      data.getUint8(offset + 1),
      data.getUint8(offset + 2),
    );
  }
}
