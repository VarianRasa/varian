import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/features/drawing_paper/domain/models/raster_edit_operation.dart';
import 'package:varian/features/drawing_paper/domain/services/drawing_paper_renderer.dart';

Future<void> _paint(void Function(Canvas) body) async {
  final recorder = ui.PictureRecorder();
  body(Canvas(recorder));
  final picture = recorder.endRecording();
  final image = await picture.toImage(160, 120);
  picture.dispose();
  image.dispose();
}

DrawingStroke _stroke(StudioBrushCategory brush) => DrawingStroke(
  id: 's-${brush.name}',
  brush: brush,
  color: Colors.black,
  size: 14,
  opacity: 1,
  points: [
    DrawingStrokePoint(x: 10, y: 20),
    DrawingStrokePoint(x: 60, y: 20),
    DrawingStrokePoint(x: 60, y: 60),
  ],
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('renderPng embedded pages without raster ops', () async {
    final payload = DrawingPaperPayload(
      pixelWidth: 80,
      pixelHeight: 60,
      layers: const [],
      studioPages: [
        DrawingPaperPage(
          id: 'page1',
          position: Offset.zero,
          payload: DrawingPaperPayload(
            pixelWidth: 80,
            pixelHeight: 60,
            layers: [
              DrawingLayer(
                id: 'ink',
                name: 'Ink',
                strokes: [_stroke(StudioBrushCategory.gPen)],
              ),
            ],
          ),
        ),
      ],
    );
    final png = await DrawingPaperRenderer.renderPng(payload, maxDimension: 80);
    expect(png, isNotNull);
    expect(png!.length, greaterThan(8));
  });

  test('renderPng embedded pages with raster ops paints overlays', () async {
    final payload = DrawingPaperPayload(
      pixelWidth: 80,
      pixelHeight: 60,
      layers: const [],
      studioPages: [
        DrawingPaperPage(
          id: 'page1',
          position: Offset.zero,
          payload: DrawingPaperPayload(
            pixelWidth: 80,
            pixelHeight: 60,
            layers: [
              DrawingLayer(
                id: 'ink',
                name: 'Ink',
                strokes: [_stroke(StudioBrushCategory.gPen)],
                texts: const [
                  TextObjectData(
                    id: 't1',
                    text: 'Caption',
                    x: 10,
                    y: 40,
                    fontSize: 12,
                    width: 60,
                  ),
                ],
              ),
            ],
            rasterOperations: [
              RasterEditOperation.bucketFill(
                seedPoint: const Offset(5, 5),
                color: const Color(0xFF0000FF),
                tolerance: 0,
              ),
            ],
          ),
        ),
      ],
    );
    final png = await DrawingPaperRenderer.renderPng(payload, maxDimension: 80);
    expect(png, isNotNull);
    expect(png!.length, greaterThan(8));
  });

  test(
    'paintOverlays hidden itself, hidden parent, missing parent, cycle parent',
    () async {
      DrawingStroke stroke(String id) => DrawingStroke(
        id: id,
        brush: StudioBrushCategory.gPen,
        color: Colors.black,
        size: 10,
        opacity: 1,
        points: [
          DrawingStrokePoint(x: 5, y: 5),
          DrawingStrokePoint(x: 50, y: 5),
        ],
      );

      final payload = DrawingPaperPayload(
        pixelWidth: 120,
        pixelHeight: 80,
        layers: [
          DrawingLayer(
            id: 'selfHidden',
            name: 'H',
            visible: false,
            strokes: [stroke('a')],
          ),
          DrawingLayer(
            id: 'parentHidden',
            name: 'P',
            type: LayerType.folder,
            visible: false,
          ),
          DrawingLayer(
            id: 'kid',
            name: 'Kid',
            parentFolderId: 'parentHidden',
            strokes: [stroke('b')],
          ),
          DrawingLayer(
            id: 'orphan',
            name: 'Orphan',
            parentFolderId: 'missing-folder',
            strokes: [stroke('c')],
          ),
          DrawingLayer(
            id: 'cycleA',
            name: 'A',
            parentFolderId: 'cycleB',
            strokes: [stroke('d')],
          ),
          DrawingLayer(id: 'cycleB', name: 'B', parentFolderId: 'cycleA'),
        ],
      );
      await _paint((c) => DrawingPaperRenderer.paintOverlays(c, payload));
      await _paint(
        (c) => DrawingPaperRenderer.paintWorkspaceVectorContent(
          c,
          payload,
          bounds: const Rect.fromLTWH(0, 0, 120, 80),
          scaleX: 1,
          scaleY: 1,
        ),
      );
    },
  );

  test('paintOverlays text with underline decoration', () async {
    final payload = DrawingPaperPayload(
      pixelWidth: 120,
      pixelHeight: 80,
      layers: const [
        DrawingLayer(
          id: 'ink',
          name: 'Ink',
          texts: [
            TextObjectData(
              id: 'u1',
              text: 'Underlined\nsecond line',
              x: 10,
              y: 10,
              fontSize: 14,
              width: 90,
              hasDecoration: true,
              decorationColor: Color(0xFFFF0000),
            ),
          ],
        ),
      ],
    );
    await _paint((c) => DrawingPaperRenderer.paintOverlays(c, payload));
  });

  test('inkPen and eraser stroke families paint through switch', () async {
    for (final brush in [
      StudioBrushCategory.inkPen,
      StudioBrushCategory.eraserHard,
      StudioBrushCategory.eraserSoft,
      StudioBrushCategory.eraserVector,
      StudioBrushCategory.bucketFill,
      StudioBrushCategory.lassoFill,
    ]) {
      await _paint(
        (c) => DrawingPaperRenderer.paintStudioStroke(
          c,
          _stroke(brush),
          paperColor: Colors.white,
          layerOpacity: 1,
        ),
      );
    }
  });

  test('renderPng clamps small dimensions to at least 1px', () async {
    final tiny = DrawingPaperPayload(
      pixelWidth: 1,
      pixelHeight: 1,
      layers: const [],
    );
    final png = await DrawingPaperRenderer.renderPng(tiny, maxDimension: 10);
    expect(png, isNotNull);
  });

  test('workspace pages and bounds normalize empty payload', () {
    final empty = DrawingPaperPayload(
      pixelWidth: 0,
      pixelHeight: 0,
      layers: const [],
    );
    // workspacePages always synthesizes a root page from the payload.
    expect(DrawingPaperRenderer.workspacePages(empty), hasLength(1));
    expect(DrawingPaperRenderer.workspacePages(empty).first.id, 'root-page');
    final bounds = DrawingPaperRenderer.workspaceBounds(empty);
    expect(bounds.width, greaterThanOrEqualTo(0));
  });
}
