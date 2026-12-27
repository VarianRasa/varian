import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/features/drawing_paper/domain/services/drawing_paper_renderer.dart';
import 'package:varian/features/drawing_paper/domain/services/layer_compositor_service.dart';
import 'package:varian/features/drawing_paper/domain/services/psd_export_service.dart';
import 'package:varian/features/drawing_paper/domain/services/raster_canvas_engine.dart';
import 'package:varian/features/drawing_paper/domain/services/transform_warp_service.dart';
import 'package:varian/features/drawing_paper/state/drawing_paper_provider.dart';

void main() {
  group('LayerCompositorService: Clipping Mask, Alpha Lock, Blend Modes & Mask', () {
    test(
      'Clipping Mask restricts clipped layer pixels strictly inside base layer alpha',
      () {
        final baseLayer = DrawingLayer(
          id: 'base',
          name: 'Flat Color',
          strokes: [
            DrawingStroke(
              id: 's_base',
              brush: StudioBrushCategory.gPen,
              color: const Color(0xFF3B82F6),
              size: 16,
              opacity: 1.0,
              points: const [
                DrawingStrokePoint(x: 20, y: 20),
                DrawingStrokePoint(x: 20, y: 20),
              ],
            ),
          ],
        );
        final clippedLayer = DrawingLayer(
          id: 'clip',
          name: 'Shadow',
          clipToBelow: true,
          blendMode: BlendMode.multiply,
          strokes: [
            DrawingStroke(
              id: 's_clip',
              brush: StudioBrushCategory.gPen,
              color: const Color(0xFFEF4444),
              size: 36,
              opacity: 1.0,
              points: const [
                DrawingStrokePoint(x: 20, y: 20),
                DrawingStrokePoint(x: 50, y: 50),
              ],
            ),
          ],
        );
        final payload = DrawingPaperPayload(
          pixelWidth: 64,
          pixelHeight: 64,
          paperColor: Colors.white,
          layers: [clippedLayer, baseLayer],
        );
        final preview = DrawingPaperRenderer.buildRasterPreview(
          payload,
          maxDimension: 64,
        );

        // Inside base circle: red multiplied onto blue yields dark color (not white!).
        final inside = preview.surface.colorAt(20, 20);
        expect(inside.toARGB32(), isNot(0xFFFFFFFF));
        expect(inside.b, lessThan(0.5));

        // Far outside base circle where clipped stroke tried to draw: must remain pure white!
        final outside = preview.surface.colorAt(50, 50);
        expect(outside.toARGB32(), 0xFFFFFFFF);
      },
    );

    test('Alpha Lock keeps new strokes strictly inside prior layer pixels', () {
      final lockedLayer = DrawingLayer(
        id: 'locked',
        name: 'Alpha Locked',
        alphaLocked: true,
        strokes: [
          DrawingStroke(
            id: 's1',
            brush: StudioBrushCategory.gPen,
            color: const Color(0xFF0000FF),
            size: 14,
            opacity: 1.0,
            points: const [
              DrawingStrokePoint(x: 16, y: 16),
              DrawingStrokePoint(x: 16, y: 16),
            ],
          ),
          DrawingStroke(
            id: 's2',
            brush: StudioBrushCategory.gPen,
            color: const Color(0xFFFF0000),
            size: 20,
            opacity: 1.0,
            points: const [
              DrawingStrokePoint(x: 16, y: 16),
              DrawingStrokePoint(x: 48, y: 48),
            ],
          ),
        ],
      );
      final rendered = LayerCompositorService.renderLayerToSurface(
        lockedLayer,
        width: 64,
        height: 64,
        scale: 1.0,
      );
      // Center of first stroke was repainted red.
      expect(rendered.colorAt(16, 16).r, greaterThan(0.8));
      // Far outside initial stroke stays transparent (alpha == 0).
      expect(rendered.colorAt(48, 48).a, equals(0.0));
    });

    test('Layer Mask conceals painted areas in raster export', () {
      final maskedLayer = DrawingLayer(
        id: 'masked',
        name: 'Masked',
        hasMask: true,
        maskEnabled: true,
        strokes: [
          DrawingStroke(
            id: 's1',
            brush: StudioBrushCategory.gPen,
            color: const Color(0xFF000000),
            size: 40,
            opacity: 1.0,
            points: const [
              DrawingStrokePoint(x: 32, y: 32),
              DrawingStrokePoint(x: 32, y: 32),
            ],
          ),
        ],
        maskStrokes: [
          DrawingStroke(
            id: 'm1',
            brush: StudioBrushCategory.gPen,
            color: const Color(0xFF000000),
            size: 16,
            opacity: 1.0,
            points: const [
              DrawingStrokePoint(x: 32, y: 32),
              DrawingStrokePoint(x: 32, y: 32),
            ],
          ),
        ],
      );
      final rendered = LayerCompositorService.renderLayerToSurface(
        maskedLayer,
        width: 64,
        height: 64,
        scale: 1.0,
      );
      // Center painted black on mask is concealed.
      expect(rendered.colorAt(32, 32).a, lessThan(0.1));
      // Outer edge outside mask stroke remains visible.
      expect(rendered.colorAt(18, 32).a, greaterThan(0.8));
    });
  });

  group('Real Binary PSD Export (8BPS v1)', () {
    test(
      'emits valid 8BPS header, DPI resource, layer records, and merged planes',
      () {
        final payload = DrawingPaperPayload(
          pixelWidth: 32,
          pixelHeight: 24,
          dpi: 300.0,
          layers: [
            DrawingLayer(
              id: 'l2',
              name: 'Shading',
              blendMode: BlendMode.multiply,
              clipToBelow: true,
              opacity: 0.75,
            ),
            DrawingLayer(id: 'l1', name: 'Lineart'),
          ],
        );
        final bytes = PsdExportService.exportToPsdBinary(payload);
        expect(bytes.length, greaterThan(100));
        // Signature '8BPS'
        expect(ascii.decode(bytes.sublist(0, 4)), '8BPS');
        final header = ByteData.sublistView(bytes, 0, 26);
        expect(header.getUint16(4, Endian.big), 1); // version 1
        expect(header.getUint16(12, Endian.big), 4); // 4 RGBA channels
        expect(header.getUint32(14, Endian.big), 24); // height
        expect(header.getUint32(18, Endian.big), 32); // width
        expect(header.getUint16(22, Endian.big), 8); // 8-bit depth
        expect(header.getUint16(24, Endian.big), 3); // RGB mode
        // Contains 8BIM multiply key and layer names
        final asAscii = latin1.decode(bytes);
        expect(asAscii, contains('8BIMmul '));
        expect(asAscii, contains('Shading'));
        expect(asAscii, contains('Lineart'));
      },
    );
  });

  group('Import Image Layer, Reference Bucket Fill, Gradient & Liquify/Warp', () {
    test('importImageAsLayer decodes PNG and renders onto raster preview', () {
      final sample = img.Image(width: 16, height: 16);
      img.fill(sample, color: img.ColorRgba8(255, 0, 128, 255));
      final pngBytes = Uint8List.fromList(img.encodePng(sample));

      final notifier = DrawingStudioNotifier(
        DrawingPaperPayload(pixelWidth: 64, pixelHeight: 64),
      );
      final ok = notifier.importImageAsLayer(pngBytes, name: 'RefPhoto.png');
      expect(ok, isTrue);
      expect(notifier.state.payload.layers.first.name, 'RefPhoto.png');
      expect(notifier.state.rasterSurface!.colorAt(32, 32).r, greaterThan(0.9));
    });

    test(
      'TransformWarpService applies all 5 Liquify kernels and 3x3 Mesh Warp',
      () {
        final surface = RasterSurface.solid(40, 40, Colors.white);
        for (int y = 12; y < 28; y++) {
          for (int x = 12; x < 28; x++) {
            surface.setColor(x, y, const Color(0xFF1E293B));
          }
        }
        final snap = surface.clone();
        for (final mode in LiquifyBrushMode.values) {
          final out = TransformWarpService.applyLiquifyDab(
            surface,
            mode: mode,
            center: const Offset(20, 20),
            delta: const Offset(6, 2),
            radius: 14,
            originalSnapshot: snap,
          );
          expect(out.width, 40);
        }

        const bounds = Rect.fromLTWH(0, 0, 100, 100);
        final mesh = TransformWarpService.mesh3x3For(bounds);
        expect(mesh, hasLength(9));
        mesh[4] = const Offset(70, 60); // pull center handle
        final warpedCenter = TransformWarpService.mapMesh3x3Point(
          0.5,
          0.5,
          mesh,
        );
        expect(warpedCenter.dx, closeTo(55.0, 0.01));
        expect(warpedCenter.dy, closeTo(52.5, 0.01));
      },
    );

    test(
      'Gradient fill, Animation Assist, and TiledRasterSurface cache work cleanly',
      () {
        final notifier = DrawingStudioNotifier(
          DrawingPaperPayload(pixelWidth: 64, pixelHeight: 64),
        );
        notifier.addGradientToActiveLayer(
          const StudioGradientFill(
            id: 'g1',
            start: Offset(0, 0),
            end: Offset(64, 0),
            startColor: Color(0xFFFF0000),
            endColor: Color(0xFF0000FF),
          ),
        );
        expect(
          notifier.state.rasterSurface!.colorAt(4, 32).r,
          greaterThan(0.8),
        );
        expect(
          notifier.state.rasterSurface!.colorAt(60, 32).b,
          greaterThan(0.8),
        );
        expect(notifier.tiledSurfaceCache, isNotNull);

        notifier.toggleAnimationAssist();
        expect(notifier.state.animationAssistEnabled, isTrue);
        notifier.addAnimationFrame();
        expect(notifier.state.payload.layers.length, 2);
      },
    );
  });
}
