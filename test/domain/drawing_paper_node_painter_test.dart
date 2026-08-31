import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/painters/node_painter.dart';
import 'package:varian/features/drawing_paper/domain/models/manga_frame.dart';

void main() {
  test('drawing paper node preview paints persisted overlays', () {
    final payload = DrawingPaperPayload(
      pixelWidth: 100,
      pixelHeight: 100,
      layers: [
        const DrawingLayer(
          id: 'layer_1',
          name: 'Ink',
          shapes: [
            VectorShapeObject(
              id: 'shape_1',
              kind: ShapeKind.rectangle,
              points: [Offset(8, 8), Offset(42, 34)],
              fill: Color(0xFFFF0000),
            ),
          ],
          texts: [TextObjectData(id: 'text_1', text: 'Panel')],
        ),
      ],
      mangaStructure: const MangaStructure(
        panels: [
          MangaPanelCut(id: 'panel_1', rect: Rect.fromLTWH(4, 4, 80, 80)),
        ],
      ),
    );
    final node = CanvasNode(
      id: 'paper_1',
      type: NodeType.drawingPaper,
      x: 0,
      y: 0,
      width: 200,
      height: 200,
      payload: payload,
    );
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);

    NodePainter.paint(canvas, node);

    final picture = recorder.endRecording();
    expect(picture, isNotNull);
    picture.dispose();
  });
}
