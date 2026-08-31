import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/features/drawing_paper/domain/models/raster_edit_operation.dart';
import 'package:varian/features/drawing_paper/state/drawing_paper_provider.dart';

void main() {
  test(
    'bucket fill is replayable and undoable through the studio notifier',
    () {
      final notifier = DrawingStudioNotifier(
        DrawingPaperPayload(
          pixelWidth: 32,
          pixelHeight: 32,
          paperColor: Colors.white,
        ),
      );

      final changed = notifier.applyRasterOperation(
        RasterEditOperation.bucketFill(
          seedPoint: const Offset(16, 16),
          color: Colors.red,
        ),
      );

      expect(changed, greaterThan(0));
      expect(
        notifier.state.rasterSurface!.sample(const Offset(16, 16)).toARGB32(),
        Colors.red.toARGB32(),
      );
      expect(notifier.state.payload.rasterOperations, hasLength(1));

      notifier.undo();
      expect(
        notifier.state.rasterSurface!.sample(const Offset(16, 16)).toARGB32(),
        Colors.white.toARGB32(),
      );

      notifier.redo();
      expect(
        notifier.state.rasterSurface!.sample(const Offset(16, 16)).toARGB32(),
        Colors.red.toARGB32(),
      );
    },
  );

  test('editing a text object updates the existing layer object', () {
    const text = TextObjectData(id: 'text_1', text: 'Before');
    final notifier = DrawingStudioNotifier(
      DrawingPaperPayload(
        pixelWidth: 32,
        pixelHeight: 32,
        layers: const [
          DrawingLayer(id: 'layer_1', name: 'Layer', texts: [text]),
        ],
      ),
    );

    notifier.updateTextObject(text.copyWith(text: 'After'));

    expect(notifier.state.payload.layers.single.texts.single.text, 'After');
    expect(notifier.state.undoCount, 1);
  });
}
