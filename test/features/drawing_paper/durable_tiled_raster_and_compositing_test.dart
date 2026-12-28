import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/features/drawing_paper/domain/models/brush_engine_config.dart';
import 'package:varian/features/drawing_paper/domain/models/raster_edit_operation.dart';
import 'package:varian/features/drawing_paper/domain/services/drawing_paper_renderer.dart';
import 'package:varian/features/drawing_paper/domain/services/layer_compositor_service.dart';
import 'package:varian/features/drawing_paper/domain/services/raster_asset_store.dart';
import 'package:varian/features/drawing_paper/domain/services/studio_filter_service.dart';
import 'package:varian/features/drawing_paper/domain/services/transform_warp_service.dart';
import 'package:varian/features/drawing_paper/presentation/studio/painters/studio_canvas_painter.dart';
import 'package:varian/features/drawing_paper/state/drawing_paper_provider.dart';

class _InMemoryRasterAssetStore implements RasterAssetStore {
  final Map<String, Uint8List> data = {};
  int writeCount = 0;

  @override
  Future<bool> contains(String reference) async => data.containsKey(reference);

  @override
  Future<void> delete(String reference) async {
    data.remove(reference);
  }

  @override
  Future<Uint8List?> read(String reference) async {
    final bytes = data[reference];
    return bytes == null ? null : Uint8List.fromList(bytes);
  }

  @override
  Future<void> write(String reference, Uint8List bytes) async {
    writeCount++;
    data[reference] = Uint8List.fromList(bytes);
  }
}

DrawingStroke _dotStroke(
  String id,
  Offset center,
  Color color, {
  double size = 20,
  Map<String, dynamic>? engineConfigJson,
}) => DrawingStroke(
  id: id,
  brush: StudioBrushCategory.inkPen,
  color: color,
  size: size,
  opacity: 1.0,
  engineConfigJson: engineConfigJson,
  points: [
    DrawingStrokePoint(x: center.dx, y: center.dy, pressure: 1.0, timestamp: 0),
    DrawingStrokePoint(
      x: center.dx + 0.5,
      y: center.dy,
      pressure: 1.0,
      timestamp: 16,
    ),
  ],
);

Future<ui.Image> _solidImage(int width, int height, Color color) {
  final argb = color.toARGB32();
  final pixels = Uint8List(width * height * 4);
  for (int i = 0; i < width * height; i++) {
    final offset = i * 4;
    pixels[offset] = (argb >> 16) & 0xff;
    pixels[offset + 1] = (argb >> 8) & 0xff;
    pixels[offset + 2] = argb & 0xff;
    pixels[offset + 3] = (argb >> 24) & 0xff;
  }
  final completer = Completer<ui.Image>();
  ui.decodeImageFromPixels(
    pixels,
    width,
    height,
    ui.PixelFormat.rgba8888,
    completer.complete,
  );
  return completer.future;
}

Color _pixelFromBytes(ByteData data, int width, int x, int y) {
  final offset = (y * width + x) * 4;
  return Color.fromARGB(
    data.getUint8(offset + 3),
    data.getUint8(offset),
    data.getUint8(offset + 1),
    data.getUint8(offset + 2),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Model backward compatibility & serialization', () {
    test(
      'DrawingLayer and RasterEditOperation round-trip new fields safely',
      () {
        final legacyLayer = DrawingLayer.fromJson({
          'id': 'legacy_1',
          'name': 'Legacy',
        });
        expect(legacyLayer.rasterBackingRef, isNull);
        expect(legacyLayer.rasterBackingBase64, isNull);
        expect(legacyLayer.hasRasterBacking, isFalse);

        final backedLayer = legacyLayer.copyWith(
          rasterBackingRef: 'raster://doc-1/layer/legacy_1/v2',
          rasterBackingBase64: 'AQID',
        );
        final roundTrippedLayer = DrawingLayer.fromJson(backedLayer.toJson());
        expect(
          roundTrippedLayer.rasterBackingRef,
          'raster://doc-1/layer/legacy_1/v2',
        );
        expect(roundTrippedLayer.rasterBackingBase64, 'AQID');
        expect(roundTrippedLayer.hasRasterBacking, isTrue);

        final cleared = roundTrippedLayer.copyWith(
          rasterBackingRef: null,
          rasterBackingBase64: null,
        );
        expect(cleared.hasRasterBacking, isFalse);

        final liquifyOp = RasterEditOperation.liquify(
          layerId: 'layer_a',
          points: const [Offset(10, 12), Offset(20, 12)],
          radius: 18,
          strength: 0.8,
        );
        final filterOp = RasterEditOperation.filter(
          layerId: 'layer_b',
          radius: 6,
          strength: 1.0,
        );
        final parsedLiquify = RasterEditOperation.fromJson(liquifyOp.toJson());
        final parsedFilter = RasterEditOperation.fromJson(filterOp.toJson());
        expect(parsedLiquify.kind, RasterEditKind.liquify);
        expect(parsedLiquify.layerId, 'layer_a');
        expect(parsedLiquify.points, hasLength(2));
        expect(parsedFilter.kind, RasterEditKind.filter);
        expect(parsedFilter.layerId, 'layer_b');
      },
    );
  });

  group('Durable per-layer tiled raster backing & sparse tile-diff undo', () {
    test(
      'Raster Filter survives JSON reload, layer reorder, and PNG export, and persists to RasterAssetStore',
      () async {
        final store = _InMemoryRasterAssetStore();
        final notifier = DrawingStudioNotifier(
          DrawingPaperPayload(
            pixelWidth: 64,
            pixelHeight: 64,
            paperColor: Colors.white,
            rasterDocumentId: 'doc_filter_1',
            layers: [
              DrawingLayer(
                id: 'top_blue',
                name: 'Top Blue',
                strokes: [
                  _dotStroke(
                    's_blue',
                    const Offset(32, 32),
                    const Color(0xFF0000FF),
                    size: 28,
                  ),
                ],
              ),
              DrawingLayer(
                id: 'bottom_green',
                name: 'Bottom Green',
                strokes: [
                  _dotStroke(
                    's_green',
                    const Offset(32, 32),
                    const Color(0xFF00AA00),
                    size: 28,
                  ),
                ],
              ),
            ],
          ),
          rasterAssetStore: store,
        );

        // Active layer is index 0 ('top_blue'). Invert it -> yellow (255, 255, 0).
        notifier.applyRasterFilter(
          StudioRasterFilterKind.invert,
          strength: 1.0,
        );
        await Future<void>.delayed(Duration.zero);

        final activeLayer = notifier.state.payload.layers[0];
        expect(activeLayer.hasRasterBacking, isTrue);
        expect(activeLayer.rasterBackingBase64, isNotNull);
        expect(
          activeLayer.rasterBackingRef,
          startsWith('raster://doc_filter_1/layer/top_blue/'),
        );
        expect(store.writeCount, greaterThanOrEqualTo(1));
        expect(await store.contains(activeLayer.rasterBackingRef!), isTrue);

        // Top layer inverted pixel is yellow (high R, high G, low B).
        final afterFilter = notifier.state.rasterSurface!.colorAt(32, 32);
        expect(afterFilter.r, greaterThan(0.85));
        expect(afterFilter.g, greaterThan(0.85));
        expect(afterFilter.b, lessThan(0.15));

        // 1. Survives JSON reload into a brand-new DrawingStudioNotifier!
        final reloadedPayload = DrawingPaperPayload.fromJson(
          notifier.state.payload.toJson(),
        );
        final reloadedNotifier = DrawingStudioNotifier(
          reloadedPayload,
          rasterAssetStore: store,
        );
        final reloadedPixel = reloadedNotifier.state.rasterSurface!.colorAt(
          32,
          32,
        );
        expect(reloadedPixel.r, greaterThan(0.85));
        expect(reloadedPixel.g, greaterThan(0.85));
        expect(reloadedPixel.b, lessThan(0.15));

        // 2. Survives PNG export!
        final pngBytes = await DrawingPaperRenderer.renderPng(
          reloadedPayload,
          maxDimension: null,
        );
        expect(pngBytes, isNotNull);
        final decodedExport = LayerCompositorService.decodePngToSurface(
          pngBytes!,
        );
        expect(decodedExport, isNotNull);
        final exportedPixel = decodedExport!.colorAt(32, 32);
        expect(exportedPixel.r, greaterThan(0.85));
        expect(exportedPixel.g, greaterThan(0.85));
        expect(exportedPixel.b, lessThan(0.15));

        // 3. Survives layer reorder: moving 'top_blue' below 'bottom_green' puts green on top!
        notifier.moveLayer(0, 1);
        final reorderedPixel = notifier.state.rasterSurface!.colorAt(32, 32);
        expect(reorderedPixel.g, greaterThan(0.55));
        expect(reorderedPixel.r, lessThan(0.2));
        // Move back up: inverted yellow is still intact on 'top_blue'!
        notifier.moveLayer(1, 0);
        final restoredTopPixel = notifier.state.rasterSurface!.colorAt(32, 32);
        expect(restoredTopPixel.r, greaterThan(0.85));
        expect(restoredTopPixel.g, greaterThan(0.85));
        expect(restoredTopPixel.b, lessThan(0.15));

        // 4. Can hydrate purely from RasterAssetStore when inline base64 is stripped!
        final refOnlyPayload = reloadedPayload.copyWith(
          layers: [
            reloadedPayload.layers[0].copyWith(rasterBackingBase64: null),
            reloadedPayload.layers[1],
          ],
        );
        final hydratedNotifier = DrawingStudioNotifier(
          refOnlyPayload,
          rasterAssetStore: store,
        );
        await hydratedNotifier.hydrateLayerRasterBackings();
        final hydratedPixel = hydratedNotifier.state.rasterSurface!.colorAt(
          32,
          32,
        );
        expect(hydratedPixel.r, greaterThan(0.85));
        expect(hydratedPixel.g, greaterThan(0.85));
        expect(hydratedPixel.b, lessThan(0.15));
      },
    );

    test(
      'Liquify stroke persists durably across reload/export and records sparse tile-diff undo/redo',
      () async {
        final store = _InMemoryRasterAssetStore();
        // 256x256 canvas has 4x4 = 16 tiles (64x64 each).
        final notifier = DrawingStudioNotifier(
          DrawingPaperPayload(
            pixelWidth: 256,
            pixelHeight: 256,
            paperColor: Colors.white,
            rasterDocumentId: 'doc_liquify_1',
            layers: [
              DrawingLayer(
                id: 'paint_layer',
                name: 'Paint',
                strokes: [
                  _dotStroke(
                    's_red',
                    const Offset(32, 32),
                    const Color(0xFFEF4444),
                    size: 18,
                  ),
                ],
              ),
            ],
          ),
          rasterAssetStore: store,
        );

        notifier.setLiquifyMode(LiquifyBrushMode.push);
        notifier.setBrushSize(14);
        notifier.setLiquifyStrength(1.0);

        final beforeAt44 = notifier.state.rasterSurface!.colorAt(44, 32);
        expect(beforeAt44.toARGB32(), Colors.white.toARGB32());

        notifier.beginLiquifyStroke();
        for (int step = 0; step < 3; step++) {
          notifier.applyLiquifyStep(
            Offset(36.0 + step * 3.0, 32.0),
            const Offset(5.0, 0.0),
          );
        }
        notifier.commitLiquifyStroke();
        await Future<void>.delayed(Duration.zero);

        // Verify sparse tile-diff undo recorded far fewer tiles than full 16-tile canvas!
        expect(notifier.tileDiffUndoEntryCount, 1);
        expect(notifier.lastUndoTileDiffCount, greaterThan(0));
        expect(notifier.lastUndoTileDiffCount, lessThanOrEqualTo(4));

        final afterAt44 = notifier.state.rasterSurface!.colorAt(44, 32);
        expect(afterAt44.toARGB32(), isNot(Colors.white.toARGB32()));
        expect(afterAt44.r, greaterThan(0.5));

        final bakedLayer = notifier.state.payload.layers.single;
        expect(bakedLayer.hasRasterBacking, isTrue);
        expect(
          notifier.state.payload.rasterOperations.any(
            (op) =>
                op.kind == RasterEditKind.liquify &&
                op.layerId == 'paint_layer',
          ),
          isTrue,
        );

        // Reload via JSON and verify pushed pixels survived!
        final reloaded = DrawingPaperPayload.fromJson(
          notifier.state.payload.toJson(),
        );
        final reloadedPreview = DrawingPaperRenderer.buildRasterPreview(
          reloaded,
          maxDimension: null,
        );
        expect(
          reloadedPreview.surface.colorAt(44, 32).toARGB32(),
          equals(afterAt44.toARGB32()),
        );

        // Undo restores exact pre-liquify pixels via tile diff!
        notifier.undo();
        expect(
          notifier.state.rasterSurface!.colorAt(44, 32).toARGB32(),
          Colors.white.toARGB32(),
        );

        // Redo restores exact post-liquify pixels via tile diff!
        notifier.redo();
        expect(
          notifier.state.rasterSurface!.colorAt(44, 32).toARGB32(),
          equals(afterAt44.toARGB32()),
        );
      },
    );

    test(
      'Smudge and Blur route onto active layer tiled surface with tile-diff undo',
      () {
        final notifier = DrawingStudioNotifier(
          DrawingPaperPayload(
            pixelWidth: 128,
            pixelHeight: 128,
            paperColor: Colors.white,
            layers: [
              DrawingLayer(
                id: 'layer_smudge',
                name: 'Smudge Layer',
                strokes: [
                  _dotStroke(
                    's1',
                    const Offset(24, 24),
                    const Color(0xFF0000FF),
                    size: 16,
                  ),
                ],
              ),
            ],
          ),
        );

        final changed = notifier.applyRasterOperation(
          RasterEditOperation.smudge(
            points: const [Offset(24, 24), Offset(30, 24), Offset(36, 24)],
            radius: 10,
            strength: 0.9,
          ),
        );
        expect(changed, greaterThan(0));
        expect(notifier.tileDiffUndoEntryCount, 1);
        expect(
          notifier.lastUndoTileDiffCount,
          1,
        ); // Only tile (0,0) mutated out of 4 tiles!
        expect(notifier.state.payload.layers.single.hasRasterBacking, isTrue);
        expect(
          notifier.state.payload.rasterOperations.single.layerId,
          'layer_smudge',
        );

        final smudgedColor = notifier.state.rasterSurface!.colorAt(34, 24);
        expect(smudgedColor.toARGB32(), isNot(Colors.white.toARGB32()));
        notifier.undo();
        final undoneColor = notifier.state.rasterSurface!.colorAt(34, 24);
        expect(undoneColor.toARGB32(), Colors.white.toARGB32());
        notifier.redo();
        expect(notifier.state.rasterSurface!.colorAt(34, 24), smudgedColor);
      },
    );
  });

  group('DrawingPaperRenderer.buildRenderedRasterPreview compositing parity', () {
    test(
      'composites engine strokes with blendMode, clipToBelow, alphaLocked, mask, effects, gradient, embedded image, and adjustment layer',
      () async {
        final solidEngineConfig = const BrushStudioConfig(
          id: 'test_saier_solid',
          name: 'Test Saier Solid',
          engine: BrushEngineKind.saier,
          hardness: 1.0,
          flow: 1.0,
          pressureSize: 0.0,
          pressureOpacity: 0.0,
        ).toJson();

        final sampleImg = img.Image(width: 8, height: 8);
        img.fill(sampleImg, color: img.ColorRgba8(0, 200, 0, 255));
        final embeddedBase64 = base64Encode(img.encodePng(sampleImg));

        final payload = DrawingPaperPayload(
          pixelWidth: 80,
          pixelHeight: 80,
          paperColor: Colors.white,
          layers: [
            // Topmost adjustment layer: invert everything below at 100% opacity.
            const DrawingLayer(
              id: 'adj_invert',
              name: 'Invert',
              type: LayerType.adjustment,
              adjustmentFilter: AdjustmentFilterType.invert,
              opacity: 1.0,
            ),
            // Embedded image layer at bottom-right (56..72, 56..72).
            DrawingLayer(
              id: 'embedded_img',
              name: 'Embedded Image',
              imageDataBase64: embeddedBase64,
              imageBounds: const Rect.fromLTWH(56, 56, 16, 16),
            ),
            // Clipped multiply shadow layer over base circle.
            DrawingLayer(
              id: 'clip_shadow',
              name: 'Clipped Shadow',
              clipToBelow: true,
              blendMode: BlendMode.multiply,
              strokes: [
                _dotStroke(
                  's_clip',
                  const Offset(24, 24),
                  const Color(0xFFFF0000),
                  size: 40,
                  engineConfigJson: solidEngineConfig,
                ),
              ],
            ),
            // Base layer with alphaLocked + stroke outline effect.
            DrawingLayer(
              id: 'base_layer',
              name: 'Base',
              alphaLocked: true,
              effects: const LayerEffects(
                strokeEnabled: true,
                strokeColor: Color(0xFF000000),
                strokeWidth: 3.0,
              ),
              strokes: [
                _dotStroke(
                  's_base',
                  const Offset(24, 24),
                  const Color(0xFF0000FF),
                  size: 20,
                  engineConfigJson: solidEngineConfig,
                ),
                // This second stroke extends to (44, 44) but alphaLocked keeps it
                // strictly inside existing base pixels only!
                _dotStroke(
                  's_locked_outside',
                  const Offset(44, 44),
                  const Color(0xFF00FF00),
                  size: 10,
                  engineConfigJson: solidEngineConfig,
                ),
              ],
            ),
            // Masked gradient layer at bottom.
            DrawingLayer(
              id: 'masked_grad',
              name: 'Masked Gradient',
              hasMask: true,
              maskEnabled: true,
              gradients: const [
                StudioGradientFill(
                  id: 'g1',
                  start: Offset(0, 64),
                  end: Offset(32, 64),
                  startColor: Color(0xFF0000FF),
                  endColor: Color(0xFF0000FF),
                ),
              ],
              maskStrokes: [
                // Conceal (8, 64) on the gradient layer.
                _dotStroke(
                  'm_hide',
                  const Offset(8, 64),
                  const Color(0xFF000000),
                  size: 16,
                ),
              ],
            ),
          ],
        );

        final rendered = await DrawingPaperRenderer.buildRenderedRasterPreview(
          payload,
          maxDimension: 80,
        );
        final surface = rendered.surface;

        // 1. Clipped shadow did NOT leak outside base circle to (40, 24):
        //    paper (white) inverted by adjustment layer -> black (0, 0, 0).
        //    Note: masked_grad sits at bottom (blue), inverted -> yellow (255, 255, 0)!
        final outsideClip = surface.colorAt(40, 24);
        expect(outsideClip.r, greaterThan(0.85));
        expect(outsideClip.g, greaterThan(0.85));
        expect(outsideClip.b, lessThan(0.15));

        // 2. Masked gradient concealed at (8, 64): paper white inverted -> black!
        final maskedOut = surface.colorAt(8, 64);
        expect(maskedOut.r, lessThan(0.15));
        expect(maskedOut.g, lessThan(0.15));
        expect(maskedOut.b, lessThan(0.15));

        // 3. Embedded green image at (64, 64) inverted by adjustment -> magenta (high R, low G, high B)!
        final embeddedPixel = surface.colorAt(64, 64);
        expect(embeddedPixel.r, greaterThan(0.85));
        expect(embeddedPixel.g, lessThan(0.35));
        expect(embeddedPixel.b, greaterThan(0.85));

        // 4. Inside clipped multiply region (24, 24): red * blue = dark, inverted -> bright!
        final insideClip = surface.colorAt(24, 24);
        expect(insideClip.r, greaterThan(0.65));
        expect(insideClip.g, greaterThan(0.65));
        expect(insideClip.b, greaterThan(0.65));

        // 5. Alpha-locked second stroke at (44, 44) did NOT draw green pixels outside base:
        //    remains inverted blue gradient = yellow (not magenta from inverted green!).
        final lockedOutside = surface.colorAt(44, 44);
        expect(lockedOutside.r, greaterThan(0.85));
        expect(lockedOutside.g, greaterThan(0.85));
        expect(lockedOutside.b, lessThan(0.15));
      },
    );

    test(
      'buildRenderedRasterPreview hydrates rasterBackingRef from RasterAssetStore and respects layer blendMode',
      () async {
        final store = _InMemoryRasterAssetStore();
        final sample = img.Image(width: 32, height: 32);
        img.fill(sample, color: img.ColorRgba8(0, 0, 255, 255));
        final pngBytes = Uint8List.fromList(img.encodePng(sample));
        const ref = 'raster://doc-hydrate/layer/bg/v1';
        await store.write(ref, pngBytes);

        final payload = DrawingPaperPayload(
          pixelWidth: 32,
          pixelHeight: 32,
          paperColor: Colors.white,
          layers: [
            const DrawingLayer(
              id: 'top_red',
              name: 'Top Red',
              blendMode: BlendMode.multiply,
              gradients: [
                StudioGradientFill(
                  id: 'g_red',
                  start: Offset(0, 0),
                  end: Offset(32, 0),
                  startColor: Color(0xFFFF0000),
                  endColor: Color(0xFFFF0000),
                ),
              ],
            ),
            const DrawingLayer(
              id: 'bg',
              name: 'Hydrated Blue',
              rasterBackingRef: ref,
            ),
          ],
        );

        final rendered = await DrawingPaperRenderer.buildRenderedRasterPreview(
          payload,
          maxDimension: 32,
          assetStore: store,
        );
        // Red multiplied onto hydrated blue yields pure black (0, 0, 0).
        final px = rendered.surface.colorAt(16, 16);
        expect(px.r, lessThan(0.05));
        expect(px.g, lessThan(0.05));
        expect(px.b, lessThan(0.05));
      },
    );
  });

  group('StudioCanvasPainter raster backing & live stroke compositing', () {
    test(
      'triggers rasterImage when any visible layer has durable raster backing',
      () async {
        final payloadWithRef = DrawingPaperPayload(
          pixelWidth: 32,
          pixelHeight: 32,
          layers: const [
            DrawingLayer(
              id: 'backed',
              name: 'Backed',
              rasterBackingRef: 'raster://doc/layer/backed/v1',
            ),
          ],
        );
        expect(
          StudioCanvasPainter.shouldUseRasterImage(
            payloadWithRef,
            hasRasterImage: true,
          ),
          isTrue,
        );

        final decodedRaster = await _solidImage(
          32,
          32,
          const Color(0xFF00AAFF),
        );
        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder);
        StudioCanvasPainter(
          payload: payloadWithRef,
          rasterImage: decodedRaster,
          canvasPixelSize: payloadWithRef.pixelSize,
          applyTransform: false,
        ).paint(canvas, payloadWithRef.pixelSize);
        final picture = recorder.endRecording();
        final image = await picture.toImage(32, 32);
        final raw = await image.toByteData(format: ui.ImageByteFormat.rawRgba);

        expect(_pixelFromBytes(raw!, 32, 16, 16), const Color(0xFF00AAFF));

        image.dispose();
        decodedRaster.dispose();
        picture.dispose();
      },
    );

    test('live stroke honors active layer clipToBelow and blendMode', () async {
      final payload = DrawingPaperPayload(
        pixelWidth: 64,
        pixelHeight: 64,
        paperColor: Colors.white,
        layers: [
          const DrawingLayer(
            id: 'clipped_live',
            name: 'Clipped Live',
            clipToBelow: true,
            blendMode: BlendMode.multiply,
          ),
          DrawingLayer(
            id: 'base',
            name: 'Base',
            strokes: [
              _dotStroke(
                's_base',
                const Offset(20, 20),
                const Color(0xFF0000FF),
                size: 20,
              ),
            ],
          ),
        ],
      );

      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      StudioCanvasPainter(
        payload: payload,
        canvasPixelSize: payload.pixelSize,
        applyTransform: false,
        activeLayerIndex: 0,
        activeColor: const Color(0xFFFF0000),
        activeSize: 16,
        activeOpacity: 1.0,
        activePoints: const [
          DrawingStrokePoint(x: 20, y: 20),
          DrawingStrokePoint(x: 52, y: 52),
        ],
      ).paint(canvas, payload.pixelSize);

      final picture = recorder.endRecording();
      final image = await picture.toImage(64, 64);
      final raw = await image.toByteData(format: ui.ImageByteFormat.rawRgba);

      // Inside base circle: red multiplied over blue -> dark (not pure red or white).
      final inside = _pixelFromBytes(raw!, 64, 20, 20);
      expect(inside.r, lessThan(0.25));
      expect(inside.b, lessThan(0.25));

      // Outside base circle along live stroke path: clipped cleanly to pure white!
      final outside = _pixelFromBytes(raw, 64, 52, 52);
      expect(outside.toARGB32(), Colors.white.toARGB32());

      image.dispose();
      picture.dispose();
    });

    test('live stroke honors active layer alphaLocked', () async {
      final payload = DrawingPaperPayload(
        pixelWidth: 64,
        pixelHeight: 64,
        paperColor: Colors.white,
        layers: [
          DrawingLayer(
            id: 'locked',
            name: 'Alpha Locked',
            alphaLocked: true,
            strokes: [
              _dotStroke(
                's_base',
                const Offset(16, 16),
                const Color(0xFF0000FF),
                size: 18,
              ),
            ],
          ),
        ],
      );

      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      StudioCanvasPainter(
        payload: payload,
        canvasPixelSize: payload.pixelSize,
        applyTransform: false,
        activeLayerIndex: 0,
        activeColor: const Color(0xFFFF0000),
        activeSize: 16,
        activeOpacity: 1.0,
        activePoints: const [
          DrawingStrokePoint(x: 16, y: 16),
          DrawingStrokePoint(x: 48, y: 48),
        ],
      ).paint(canvas, payload.pixelSize);

      final picture = recorder.endRecording();
      final image = await picture.toImage(64, 64);
      final raw = await image.toByteData(format: ui.ImageByteFormat.rawRgba);

      // Inside prior stroke: live red stroke painted over blue.
      expect(_pixelFromBytes(raw!, 64, 16, 16).r, greaterThan(0.8));
      // Outside prior stroke: alphaLocked prevents red from spilling onto paper.
      expect(
        _pixelFromBytes(raw, 64, 48, 48).toARGB32(),
        Colors.white.toARGB32(),
      );

      image.dispose();
      picture.dispose();
    });
  });

  group('Windows DLL bundling & Web IndexedDB raster store contracts', () {
    test('windows/CMakeLists.txt bundles engines/ DLLs beside executable', () {
      final cmake = File('windows/CMakeLists.txt').readAsStringSync();
      expect(
        cmake,
        contains(r'install(DIRECTORY "${CMAKE_CURRENT_SOURCE_DIR}/engines"'),
      );
      expect(cmake, contains(r'DESTINATION "${INSTALL_BUNDLE_LIB_DIR}"'));
      for (final dll in [
        'saier_wasm.dll',
        'varian_capycanvas_bridge.dll',
        'varian_hokusai_bridge.dll',
      ]) {
        expect(
          File('windows/engines/$dll').existsSync(),
          isTrue,
          reason:
              'Expected bundled native brush engine $dll in windows/engines/',
        );
      }
    });

    test(
      'raster_asset_store wires Web IndexedDB adapter and graceful fallback',
      () {
        final facade = File(
          'lib/features/drawing_paper/domain/services/raster_asset_store.dart',
        ).readAsStringSync();
        expect(
          facade,
          contains(
            "if (dart.library.js_interop) 'raster_asset_store_web.dart'",
          ),
        );

        final webImpl = File(
          'lib/features/drawing_paper/domain/services/raster_asset_store_web.dart',
        ).readAsStringSync();
        expect(
          webImpl,
          contains("const _databaseName = 'varian-raster-assets';"),
        );
        expect(webImpl, contains("const _storeName = 'rasters';"));
        expect(webImpl, contains('web.window.indexedDB.open'));
        expect(webImpl, contains('_memoryFallback'));
      },
    );
  });
}
