import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';

void main() {
  test('round trips embedded Focus Studio pages', () {
    final payload = DrawingPaperPayload(
      rasterDocumentId: 'root-page',
      pixelWidth: 240,
      pixelHeight: 180,
      studioPages: [
        DrawingPaperPage(
          id: 'right-page',
          position: const Offset(240, 0),
          payload: DrawingPaperPayload(
            rasterDocumentId: 'right-page-raster',
            presetName: 'Test Paper',
            pixelWidth: 240,
            pixelHeight: 180,
          ),
        ),
      ],
    );

    final restored = DrawingPaperPayload.fromJson(payload.toJson());

    expect(restored.studioPages, hasLength(1));
    expect(restored.studioPages.single.id, 'right-page');
    expect(restored.studioPages.single.position, const Offset(240, 0));
    expect(
      restored.studioPages.single.payload.rasterDocumentId,
      'right-page-raster',
    );
    expect(restored.studioPages.single.payload.pixelSize, payload.pixelSize);
  });
}
