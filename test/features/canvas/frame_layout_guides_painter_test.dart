import 'dart:ui' as ui;

import 'package:flutter/material.dart' hide Viewport;
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/viewport.dart';
import 'package:varian/features/canvas/presentation/painters/canvas_painter.dart';

void main() {
  test(
    'paints ordered visible guides independently of the legacy toggle',
    () async {
      final frame = CanvasNode(
        id: 'frame',
        type: NodeType.frame,
        x: 0,
        y: 0,
        width: 100,
        height: 100,
        payload: FramePayload(
          showLayoutGrid: false,
          layoutGuides: const [
            FrameLayoutGuide(
              type: FrameLayoutGridType.columns,
              count: 1,
              gutter: 0,
              margin: 0,
              color: Color(0xFFFF0000),
              opacity: 0.5,
            ),
            FrameLayoutGuide(
              type: FrameLayoutGridType.columns,
              count: 1,
              gutter: 0,
              margin: 0,
              color: Color(0xFF0000FF),
              opacity: 0.5,
            ),
            FrameLayoutGuide(
              type: FrameLayoutGridType.columns,
              visible: false,
              count: 1,
              gutter: 0,
              margin: 0,
              color: Color(0xFF00FF00),
            ),
          ],
        ),
      );

      final color = await _renderPixel(frame, x: 50, y: 50);

      expect((color.a * 255).round(), 192);
      expect((color.r * 255).round(), 64);
      expect((color.g * 255).round(), 0);
      expect((color.b * 255).round(), 128);
    },
  );

  test('an explicit empty guide list suppresses legacy grid fields', () async {
    final frame = CanvasNode(
      id: 'empty-guides-frame',
      type: NodeType.frame,
      x: 0,
      y: 0,
      width: 100,
      height: 100,
      payload: FramePayload(
        showLayoutGrid: true,
        layoutGridType: FrameLayoutGridType.columns,
        layoutGridCount: 1,
        layoutGridGutter: 0,
        layoutGridMargin: 0,
        layoutGuides: const [],
      ),
    );

    final color = await _renderPixel(frame, x: 50, y: 50);

    expect(color.a, 0);
  });

  test('paints guides only while their frame is selected', () async {
    final frame = CanvasNode(
      id: 'unselected-frame',
      type: NodeType.frame,
      x: 0,
      y: 0,
      width: 100,
      height: 100,
      payload: FramePayload(
        layoutGuides: const [
          FrameLayoutGuide(
            type: FrameLayoutGridType.columns,
            count: 1,
            gutter: 0,
            margin: 0,
            color: Color(0xFFFF0000),
          ),
        ],
      ),
    );

    final color = await _renderPixel(frame, x: 50, y: 50, isSelected: false);

    expect(color.a, 0);
  });

  test(
    'continues painting legacy layout grid fields when no guide list exists',
    () async {
      final frame = CanvasNode(
        id: 'legacy-frame',
        type: NodeType.frame,
        x: 0,
        y: 0,
        width: 100,
        height: 100,
        payload: FramePayload(
          showLayoutGrid: true,
          layoutGridType: FrameLayoutGridType.columns,
          layoutGridCount: 1,
          layoutGridGutter: 0,
          layoutGridMargin: 0,
          layoutGridColor: const Color(0xFFFF0000),
          layoutGridOpacity: 0.5,
        ),
      );

      final color = await _renderPixel(frame, x: 50, y: 50);

      expect((color.a * 255).round(), 128);
      expect((color.r * 255).round(), 128);
      expect((color.g * 255).round(), 0);
      expect((color.b * 255).round(), 0);
    },
  );
}

Future<Color> _renderPixel(
  CanvasNode frame, {
  required int x,
  required int y,
  bool isSelected = true,
}) async {
  final painter = CanvasPainter(
    nodes: [frame],
    viewport: const Viewport(),
    selectedNodeIds: isSelected ? {frame.id} : const {},
    renderNodes: false,
  );
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  painter.paint(canvas, const Size(100, 100));
  final picture = recorder.endRecording();
  final image = await picture.toImage(100, 100);
  picture.dispose();
  try {
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (data == null) {
      throw StateError('Canvas image did not produce pixel data.');
    }
    final offset = (y * 100 + x) * 4;
    return Color.fromARGB(
      data.getUint8(offset + 3),
      data.getUint8(offset),
      data.getUint8(offset + 1),
      data.getUint8(offset + 2),
    );
  } finally {
    image.dispose();
  }
}
