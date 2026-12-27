import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/features/drawing_paper/domain/models/brush_engine_config.dart';
import 'package:varian/features/drawing_paper/domain/models/selection_mask.dart';
import 'package:varian/features/drawing_paper/domain/services/animation_export_service.dart';
import 'package:varian/features/drawing_paper/domain/services/drawing_paper_renderer.dart';
import 'package:varian/features/drawing_paper/domain/services/layer_compositor_service.dart';
import 'package:varian/features/drawing_paper/domain/services/psd_export_service.dart';
import 'package:varian/features/drawing_paper/domain/services/psd_import_service.dart';
import 'package:varian/features/drawing_paper/domain/services/quick_shape_recognizer.dart';
import 'package:varian/features/drawing_paper/presentation/studio/drawing_studio_screen.dart';
import 'package:varian/features/drawing_paper/presentation/studio/widgets/reference_window.dart';
import 'package:varian/features/drawing_paper/presentation/studio/widgets/studio_canvas_resize_dialog.dart';
import 'package:varian/features/drawing_paper/presentation/studio/widgets/studio_inline_chrome.dart';
import 'package:varian/features/drawing_paper/presentation/studio/widgets/studio_layer_panel.dart';
import 'package:varian/features/drawing_paper/presentation/studio/widgets/studio_pressure_curve_editor.dart';
import 'package:varian/features/drawing_paper/presentation/studio/widgets/studio_shortcuts_dialog.dart';
import 'package:varian/features/drawing_paper/state/drawing_paper_provider.dart';

import '../../test_app.dart';

Widget _wrapStudio(Widget child, {ProviderContainer? container}) {
  final inner = testApp(Scaffold(body: child));
  if (container != null) {
    return UncontrolledProviderScope(container: container, child: inner);
  }
  return ProviderScope(child: inner);
}

void main() {
  group('Pillar 1 — QuickShape, Pressure Curve, ColorDrop & Rotation Pill', () {
    test(
      'QuickShapeRecognizer detects crisp Line, Circle, Rectangle & Triangle',
      () {
        // 1. Line
        final linePts = List.generate(
          20,
          (i) => DrawingStrokePoint(
            x: 20.0 + i * 10.0,
            y: 50.0 + math.sin(i * 0.4) * 1.2,
            pressure: 0.7,
          ),
        );
        final lineRes = QuickShapeRecognizer.recognize(linePts);
        expect(lineRes, isNotNull);
        expect(lineRes!.kind, QuickShapeKind.line);
        expect(lineRes.points.first.offset, const Offset(20, 50));

        // 2. Circle
        final circlePts = List.generate(48, (i) {
          final a = (i / 47) * math.pi * 2;
          return DrawingStrokePoint(
            x: 200 + math.cos(a) * 80,
            y: 200 + math.sin(a) * 80,
            pressure: 0.8,
          );
        });
        final circleRes = QuickShapeRecognizer.recognize(circlePts);
        expect(circleRes, isNotNull);
        expect(circleRes!.kind, QuickShapeKind.ellipse);

        // 3. Rectangle
        final rectPts = <DrawingStrokePoint>[];
        void addSeg(Offset a, Offset b) {
          for (int i = 0; i < 10; i++) {
            final t = i / 10;
            rectPts.add(
              DrawingStrokePoint(
                x: a.dx + (b.dx - a.dx) * t,
                y: a.dy + (b.dy - a.dy) * t,
              ),
            );
          }
        }

        addSeg(const Offset(50, 50), const Offset(250, 50));
        addSeg(const Offset(250, 50), const Offset(250, 170));
        addSeg(const Offset(250, 170), const Offset(50, 170));
        addSeg(const Offset(50, 170), const Offset(50, 50));
        final rectRes = QuickShapeRecognizer.recognize(rectPts);
        expect(rectRes, isNotNull);
        expect(rectRes!.kind, QuickShapeKind.rectangle);

        // 4. Triangle
        final triPts = <DrawingStrokePoint>[];
        void addTriSeg(Offset a, Offset b) {
          for (int i = 0; i < 12; i++) {
            final t = i / 12;
            triPts.add(
              DrawingStrokePoint(
                x: a.dx + (b.dx - a.dx) * t,
                y: a.dy + (b.dy - a.dy) * t,
              ),
            );
          }
        }

        addTriSeg(const Offset(150, 40), const Offset(260, 220));
        addTriSeg(const Offset(260, 220), const Offset(40, 220));
        addTriSeg(const Offset(40, 220), const Offset(150, 40));
        final triRes = QuickShapeRecognizer.recognize(triPts);
        expect(triRes, isNotNull);
        expect(triRes!.kind, QuickShapeKind.triangle);

        // 5. Too short -> null
        expect(
          QuickShapeRecognizer.recognize(const [
            DrawingStrokePoint(x: 10, y: 10),
            DrawingStrokePoint(x: 12, y: 11),
          ]),
          isNull,
        );
      },
    );

    test('ColorDrop fills active layer and supports Undo', () {
      final payload = DrawingPaperPayload(pixelWidth: 64, pixelHeight: 64);
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final provider = drawingStudioProviderFamily(payload);
      final notifier = container.read(provider.notifier);
      final beforeCenter = container
          .read(provider)
          .rasterSurface!
          .colorAt(32, 32);

      final ok = notifier.applyColorDropAt(
        const Offset(32, 32),
        const Color(0xFFEF4444),
      );
      expect(ok, isTrue);

      final afterCenter = container
          .read(provider)
          .rasterSurface!
          .colorAt(32, 32);
      expect(afterCenter.toARGB32(), isNot(beforeCenter.toARGB32()));

      notifier.undo();
      final undoneCenter = container
          .read(provider)
          .rasterSurface!
          .colorAt(32, 32);
      expect(undoneCenter.toARGB32(), beforeCenter.toARGB32());
    });

    testWidgets(
      'Pressure Curve editor switches presets and toggles QuickShape',
      (tester) async {
        final payload = DrawingPaperPayload(pixelWidth: 200, pixelHeight: 200);
        final container = ProviderContainer();
        addTearDown(container.dispose);

        await tester.pumpWidget(
          _wrapStudio(
            SingleChildScrollView(
              child: StudioPressureCurveEditor(initialPayload: payload),
            ),
            container: container,
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('studio-pressure-curve-editor')),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const ValueKey('pressure-preset-soft')));
        await tester.pumpAndSettle();
        expect(
          container
              .read(drawingStudioProviderFamily(payload))
              .stylusSettings
              .pressurePreset,
          StylusPressurePreset.soft,
        );

        expect(
          container
              .read(drawingStudioProviderFamily(payload))
              .quickShapeEnabled,
          isTrue,
        );
        await tester.tap(
          find.byKey(const ValueKey('studio-quickshape-toggle')),
        );
        await tester.pumpAndSettle();
        expect(
          container
              .read(drawingStudioProviderFamily(payload))
              .quickShapeEnabled,
          isFalse,
        );
      },
    );

    testWidgets(
      'Rotation reset pill appears when canvas rotated and resets rotation to 0',
      (tester) async {
        final payload = DrawingPaperPayload(pixelWidth: 200, pixelHeight: 200);
        final container = ProviderContainer();
        addTearDown(container.dispose);

        await tester.pumpWidget(
          _wrapStudio(
            DrawingStudioScreen(
              initialPayload: payload,
              onSaveAndExit: (_) {},
              inlineCanvasMode: true,
            ),
            container: container,
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('studio-rotation-reset-pill')),
          findsNothing,
        );

        container
            .read(drawingStudioProviderFamily(payload).notifier)
            .setViewRotation(math.pi / 6);
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('studio-rotation-reset-pill')),
          findsOneWidget,
        );
        expect(find.text('30°'), findsOneWidget);

        await tester.tap(find.text('Reset'));
        await tester.pumpAndSettle();
        expect(
          container.read(drawingStudioProviderFamily(payload)).viewRotation,
          closeTo(0.0, 0.001),
        );
      },
    );
  });

  group(
    'Pillar 2 — Layer Thumbnails, Drag Reorder, Crop/Resize & Multi-Paper',
    () {
      test(
        'resizeCanvas supports Crop/Extend with anchor and Resample with Undo',
        () {
          final stroke = DrawingStroke(
            id: 's1',
            brush: StudioBrushCategory.inkPen,
            color: Colors.black,
            size: 10.0,
            opacity: 1.0,
            points: const [
              DrawingStrokePoint(x: 20, y: 20),
              DrawingStrokePoint(x: 80, y: 80),
            ],
          );
          final payload = DrawingPaperPayload(
            pixelWidth: 100,
            pixelHeight: 100,
            layers: [
              DrawingLayer(id: 'l1', name: 'Ink', strokes: [stroke]),
            ],
          );
          final container = ProviderContainer();
          addTearDown(container.dispose);
          final provider = drawingStudioProviderFamily(payload);
          final notifier = container.read(provider.notifier);

          // Crop/Extend centered: +100px width -> shifts x by +50
          notifier.resizeCanvas(
            width: 200,
            height: 100,
            resample: false,
            anchor: Alignment.center,
          );
          var state = container.read(provider);
          expect(state.payload.pixelWidth, 200);
          expect(state.payload.layers.first.strokes.first.points.first.x, 70);
          expect(state.payload.layers.first.strokes.first.size, 10.0);

          // Undo restores original dimensions and stroke coordinates
          notifier.undo();
          state = container.read(provider);
          expect(state.payload.pixelWidth, 100);
          expect(state.payload.layers.first.strokes.first.points.first.x, 20);

          // Resample 2x scales both points and brush size
          notifier.resizeCanvas(width: 200, height: 200, resample: true);
          state = container.read(provider);
          expect(state.payload.pixelWidth, 200);
          expect(state.payload.layers.first.strokes.first.points.first.x, 40);
          expect(state.payload.layers.first.strokes.first.size, 20.0);
        },
      );

      testWidgets(
        'StudioLayerPanel renders live thumbnails, reorderable list, and fx dialog',
        (tester) async {
          final payload = DrawingPaperPayload(
            pixelWidth: 200,
            pixelHeight: 200,
            layers: const [
              DrawingLayer(id: 'layer_top', name: 'Lineart'),
              DrawingLayer(id: 'layer_bot', name: 'Color'),
            ],
          );
          final container = ProviderContainer();
          addTearDown(container.dispose);

          await tester.pumpWidget(
            _wrapStudio(
              SizedBox(
                width: 280,
                height: 520,
                child: StudioLayerPanel(initialPayload: payload),
              ),
              container: container,
            ),
          );
          await tester.pumpAndSettle();

          expect(
            find.byKey(const ValueKey('drawing-layer-thumb-layer_top')),
            findsOneWidget,
          );
          expect(
            find.byKey(const ValueKey('drawing-layer-thumb-layer_bot')),
            findsOneWidget,
          );
          expect(
            find.byKey(const ValueKey('drawing-layer-reorderable-list')),
            findsOneWidget,
          );

          // Open Layer Effects (fx) dialog and enable Stroke Outline
          await tester.tap(find.byKey(const ValueKey('studio-layer-fx-btn')));
          await tester.pumpAndSettle();
          expect(
            find.byKey(const ValueKey('studio-layer-effects-dialog')),
            findsOneWidget,
          );

          await tester.tap(find.byType(Switch).first);
          await tester.pumpAndSettle();
          await tester.tap(
            find.byKey(const ValueKey('studio-layer-effects-apply')),
          );
          await tester.pumpAndSettle();

          final updatedLayer = container
              .read(drawingStudioProviderFamily(payload))
              .payload
              .layers
              .first;
          expect(updatedLayer.effects.strokeEnabled, isTrue);
        },
      );

      testWidgets('StudioCanvasResizeDialog applies custom resize dimensions', (
        tester,
      ) async {
        final payload = DrawingPaperPayload(pixelWidth: 400, pixelHeight: 300);
        final container = ProviderContainer();
        addTearDown(container.dispose);

        tester.view.physicalSize = const Size(1000, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          _wrapStudio(
            Center(child: StudioCanvasResizeDialog(initialPayload: payload)),
            container: container,
          ),
        );
        await tester.pumpAndSettle();

        await tester.enterText(
          find.descendant(
            of: find.byKey(const ValueKey('resize-width-field')),
            matching: find.byType(EditableText),
          ),
          '600',
        );
        await tester.enterText(
          find.descendant(
            of: find.byKey(const ValueKey('resize-height-field')),
            matching: find.byType(EditableText),
          ),
          '500',
        );
        await tester.ensureVisible(
          find.byKey(const ValueKey('resize-apply-button')),
        );
        await tester.tap(find.byKey(const ValueKey('resize-apply-button')));
        await tester.pumpAndSettle();

        final updated = container
            .read(drawingStudioProviderFamily(payload))
            .payload;
        expect(updated.pixelWidth, 600);
        expect(updated.pixelHeight, 500);
      });

      testWidgets(
        'StudioInlineRightStudioTab switches and creates multi-paper nodes',
        (tester) async {
          final payload = DrawingPaperPayload(
            pixelWidth: 400,
            pixelHeight: 400,
          );
          String? selectedId;
          var created = false;

          await tester.pumpWidget(
            _wrapStudio(
              SingleChildScrollView(
                child: StudioInlineRightStudioTab(
                  initialPayload: payload,
                  activePaperNodeId: 'p1',
                  availablePapers: const [
                    InlineDrawingPaperOption(
                      nodeId: 'p1',
                      label: 'A4 Portrait',
                      dimensionsLabel: '2480×3508',
                    ),
                    InlineDrawingPaperOption(
                      nodeId: 'p2',
                      label: 'Sketch 2',
                      dimensionsLabel: '2048×2048',
                    ),
                  ],
                  onSelectPaperNode: (id) => selectedId = id,
                  onCreatePaperNode: () => created = true,
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(
            find.byKey(const ValueKey('inline-studio-paper-switcher')),
            findsOneWidget,
          );
          await tester.tap(
            find.byKey(const ValueKey('inline-studio-paper-chip-p2')),
          );
          await tester.pumpAndSettle();
          expect(selectedId, 'p2');

          await tester.tap(
            find.byKey(const ValueKey('inline-studio-new-paper-btn')),
          );
          await tester.pumpAndSettle();
          expect(created, isTrue);
        },
      );
    },
  );

  group(
    'Pillar 3 — PSD Import/Export, GIF/Sprite, Gradient Map, FX, Selection & Ref Photo',
    () {
      test(
        'Binary PSD export -> import round-trips layers, metadata, and pixels',
        () {
          final stroke = DrawingStroke(
            id: 'psd_s1',
            brush: StudioBrushCategory.inkPen,
            color: const Color(0xFFDC2626),
            size: 16.0,
            opacity: 1.0,
            points: const [
              DrawingStrokePoint(x: 16, y: 16),
              DrawingStrokePoint(x: 48, y: 48),
            ],
          );
          final source = DrawingPaperPayload(
            presetName: 'PSD Roundtrip',
            dpi: 300,
            pixelWidth: 64,
            pixelHeight: 64,
            layers: [
              DrawingLayer(
                id: 'l_top',
                name: 'Shading',
                blendMode: BlendMode.multiply,
                opacity: 0.6,
                clipToBelow: true,
                visible: false,
                strokes: [stroke],
              ),
              DrawingLayer(id: 'l_base', name: 'Base Ink', strokes: [stroke]),
            ],
          );

          final psdBytes = PsdExportService.exportToPsdBinary(source);
          expect(ascii.decode(psdBytes.sublist(0, 4)), '8BPS');

          final imported = PsdImportService.importFromPsdBinary(
            psdBytes,
            documentName: 'roundtrip.psd',
          );
          expect(imported, isNotNull);
          expect(imported!.pixelWidth, 64);
          expect(imported.pixelHeight, 64);
          expect(imported.dpi, closeTo(300.0, 0.5));
          // 2 user layers + Paper Background
          expect(imported.layers.length, 3);
          expect(imported.layers[0].name, 'Shading');
          expect(imported.layers[0].blendMode, BlendMode.multiply);
          expect(imported.layers[0].opacity, closeTo(0.6, 0.02));
          expect(imported.layers[0].clipToBelow, isTrue);
          expect(imported.layers[0].visible, isFalse);
          expect(imported.layers[1].name, 'Base Ink');
          expect(imported.layers[1].imageDataBase64, isNotNull);

          // Verify rendered imported payload retains the red stroke pixels
          final rendered = DrawingPaperRenderer.buildRasterPreview(imported);
          final centerColor = rendered.surface.colorAt(32, 32);
          expect(centerColor.r, greaterThan(0.6));
          expect(centerColor.g, lessThan(0.4));
        },
      );

      test(
        'PsdImportService decodes PackBits RLE (compression = 1) composite PSD',
        () {
          // Minimal 4x2 RGB 8-bit PSD with no layers section and PackBits RLE composite
          final b = BytesBuilder();
          Uint8List u16(int v) =>
              (ByteData(2)..setUint16(0, v, Endian.big)).buffer.asUint8List();
          Uint8List u32(int v) =>
              (ByteData(4)..setUint32(0, v, Endian.big)).buffer.asUint8List();

          b.add(ascii.encode('8BPS'));
          b.add(u16(1)); // version
          b.add(Uint8List(6));
          b.add(u16(3)); // RGB channels
          b.add(u32(2)); // height
          b.add(u32(4)); // width
          b.add(u16(8)); // depth
          b.add(u16(3)); // RGB mode
          b.add(u32(0)); // color mode data
          b.add(u32(0)); // image resources
          b.add(u32(0)); // layer & mask info

          // Composite image data: compression = 1 (PackBits RLE)
          b.add(u16(1));
          // 3 channels * 2 rows = 6 row byte counts, each row encoded as 2 bytes (repeat 4x)
          for (int i = 0; i < 6; i++) {
            b.add(u16(2));
          }
          // R channel: 2 rows of 4x 220 (header -3 => 1 - (-3) = 4 repeats)
          b.add(Uint8List.fromList([0xFD, 220, 0xFD, 220]));
          // G channel: 2 rows of 4x 40
          b.add(Uint8List.fromList([0xFD, 40, 0xFD, 40]));
          // B channel: 2 rows of 4x 90
          b.add(Uint8List.fromList([0xFD, 90, 0xFD, 90]));

          final imported = PsdImportService.importFromPsdBinary(b.toBytes());
          expect(imported, isNotNull);
          expect(imported!.pixelWidth, 4);
          expect(imported.pixelHeight, 2);
          expect(imported.layers.length, 1);

          final decodedPng = img.decodePng(
            base64Decode(imported.layers.first.imageDataBase64!),
          );
          expect(decodedPng, isNotNull);
          final p = decodedPng!.getPixel(2, 1);
          expect(p.r.toInt(), 220);
          expect(p.g.toInt(), 40);
          expect(p.b.toInt(), 90);
        },
      );

      test(
        'AnimationExportService encodes real GIF89a and horizontal PNG Sprite Sheet',
        () {
          final payload = DrawingPaperPayload(
            pixelWidth: 32,
            pixelHeight: 32,
            layers: const [
              DrawingLayer(
                id: 'f2',
                name: 'Frame 2',
                strokes: [
                  DrawingStroke(
                    id: 's2',
                    brush: StudioBrushCategory.inkPen,
                    color: Color(0xFF2563EB),
                    size: 8,
                    opacity: 1,
                    points: [DrawingStrokePoint(x: 20, y: 16)],
                  ),
                ],
              ),
              DrawingLayer(
                id: 'f1',
                name: 'Frame 1',
                strokes: [
                  DrawingStroke(
                    id: 's1',
                    brush: StudioBrushCategory.inkPen,
                    color: Color(0xFFEF4444),
                    size: 8,
                    opacity: 1,
                    points: [DrawingStrokePoint(x: 10, y: 16)],
                  ),
                ],
              ),
            ],
          );

          final gifBytes = AnimationExportService.exportAnimatedGif(
            payload,
            fps: 12,
          );
          expect(gifBytes, isNotNull);
          expect(gifBytes!.length, greaterThan(30));
          expect(ascii.decode(gifBytes.sublist(0, 6)), 'GIF89a');

          final spriteBytes = AnimationExportService.exportSpriteSheetPng(
            payload,
          );
          expect(spriteBytes, isNotNull);
          final spriteImg = img.decodePng(spriteBytes!);
          expect(spriteImg, isNotNull);
          expect(spriteImg!.width, 64); // 2 frames * 32px
          expect(spriteImg.height, 32);
        },
      );

      test(
        'Gradient Map adjustment and LayerEffects (Stroke/Glow/Shadow) render pixels',
        () {
          // 1. Gradient Map
          final gmPayload = DrawingPaperPayload(
            pixelWidth: 32,
            pixelHeight: 32,
            paperColor: const Color(0xFF808080),
            layers: const [
              DrawingLayer(
                id: 'adj_gm',
                name: 'Gradient Map',
                type: LayerType.adjustment,
                adjustmentFilter: AdjustmentFilterType.gradientMap,
                adjustmentParams: {
                  'preset': 1.0,
                  'amount': 1.0,
                }, // Cyber Duotone
              ),
              DrawingLayer(id: 'base', name: 'Base'),
            ],
          );
          final gmPreview = DrawingPaperRenderer.buildRasterPreview(gmPayload);
          final midColor = gmPreview.surface.colorAt(16, 16);
          // Cyber Duotone midtone is violet (#7C3AED) -> blue channel >> green channel
          expect(midColor.b, greaterThan(midColor.g + 0.25));

          // 2. LayerEffects JSON round-trip + Stroke Outline rendering outside dot
          const effects = LayerEffects(
            strokeEnabled: true,
            strokeColor: Color(0xFFEF4444),
            strokeWidth: 4.0,
            dropShadowEnabled: true,
            outerGlowEnabled: true,
          );
          final roundTrip = LayerEffects.fromJson(effects.toJson());
          expect(roundTrip, effects);

          const dotLayer = DrawingLayer(
            id: 'fx_layer',
            name: 'Dot',
            effects: LayerEffects(
              strokeEnabled: true,
              strokeColor: Color(0xFFEF4444),
              strokeWidth: 4.0,
            ),
            strokes: [
              DrawingStroke(
                id: 'dot',
                brush: StudioBrushCategory.inkPen,
                color: Color(0xFF111827),
                size: 6.0,
                opacity: 1.0,
                points: [DrawingStrokePoint(x: 24, y: 24)],
              ),
            ],
          );
          final surf = LayerCompositorService.renderLayerToSurface(
            dotLayer,
            width: 48,
            height: 48,
            scale: 1.0,
          );
          // 5px away from center (24,24) should show red stroke outline (r > 0.7)
          final outlinePx = surf.colorAt(29, 24);
          expect(outlinePx.a, greaterThan(0.5));
          expect(outlinePx.r, greaterThan(0.7));
        },
      );

      test('Selection refinement expands, contracts, and feathers cleanly', () {
        final payload = DrawingPaperPayload(pixelWidth: 200, pixelHeight: 200);
        final container = ProviderContainer();
        addTearDown(container.dispose);
        final provider = drawingStudioProviderFamily(payload);
        final notifier = container.read(provider.notifier);

        notifier.setSelection(
          const SelectionMask(
            toolType: SelectionToolType.rectangle,
            boundingBox: Rect.fromLTWH(50, 50, 40, 40),
          ),
        );
        notifier.expandSelection(6.0);
        expect(
          container.read(provider).selection!.boundingBox,
          const Rect.fromLTWH(44, 44, 52, 52),
        );

        notifier.contractSelection(6.0);
        expect(
          container.read(provider).selection!.boundingBox,
          const Rect.fromLTWH(50, 50, 40, 40),
        );

        notifier.setSelectionFeather(10.0);
        expect(container.read(provider).selection!.featherRadius, 10.0);
      });

      testWidgets(
        'ReferenceWindowView displays loaded photo and samples exact color via eyedropper',
        (tester) async {
          final sampleImg = img.Image(width: 20, height: 20);
          img.fill(
            sampleImg,
            color: img.ColorRgba8(16, 185, 129, 255),
          ); // Emerald
          final encoded = base64Encode(img.encodePng(sampleImg));

          final payload = DrawingPaperPayload(
            pixelWidth: 200,
            pixelHeight: 200,
            referenceConfig: ReferenceImageConfig(
              visible: true,
              imageDataBase64: encoded,
              x: 10,
              y: 10,
              width: 200,
              height: 180,
            ),
          );
          final container = ProviderContainer();
          addTearDown(container.dispose);

          await tester.pumpWidget(
            _wrapStudio(
              SizedBox(
                width: 400,
                height: 400,
                child: Stack(
                  children: [ReferenceWindowView(initialPayload: payload)],
                ),
              ),
              container: container,
            ),
          );
          await tester.pumpAndSettle();

          await tester.tap(find.byKey(const ValueKey('ref-eyedropper-btn')));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const ValueKey('ref-image-surface')));
          await tester.pumpAndSettle();

          final sampled = container
              .read(drawingStudioProviderFamily(payload))
              .primaryColor;
          expect((sampled.r * 255).round(), 16);
          expect((sampled.g * 255).round(), 185);
          expect((sampled.b * 255).round(), 129);
        },
      );
    },
  );

  group('Pillar 4 — Smart Incremental Raster Cache & Shortcuts Cheatsheet', () {
    test(
      'Incremental raster fast-path activates on simple top-layer strokes and falls back for LayerEffects',
      () {
        final payload = DrawingPaperPayload(
          pixelWidth: 64,
          pixelHeight: 64,
          layers: const [DrawingLayer(id: 'l1', name: 'Paint')],
        );
        final container = ProviderContainer();
        addTearDown(container.dispose);
        final provider = drawingStudioProviderFamily(payload);
        final notifier = container.read(provider.notifier);

        expect(notifier.incrementalCompositeCount, 0);
        notifier.addStrokeToActiveLayer(
          const DrawingStroke(
            id: 'fast_1',
            brush: StudioBrushCategory.inkPen,
            color: Color(0xFF1D4ED8),
            size: 8,
            opacity: 1,
            points: [DrawingStrokePoint(x: 20, y: 20)],
          ),
        );
        expect(notifier.incrementalCompositeCount, 1);

        // Enable LayerEffects -> next stroke MUST take full layer compositor fallback
        notifier.updateActiveLayer(
          (l) => l.copyWith(
            effects: const LayerEffects(
              strokeEnabled: true,
              strokeColor: Color(0xFFEF4444),
              strokeWidth: 3.0,
            ),
          ),
        );
        notifier.addStrokeToActiveLayer(
          const DrawingStroke(
            id: 'fx_2',
            brush: StudioBrushCategory.inkPen,
            color: Color(0xFF111827),
            size: 6,
            opacity: 1,
            points: [DrawingStrokePoint(x: 40, y: 40)],
          ),
        );
        expect(notifier.incrementalCompositeCount, 1);
        // Verify the red outline from LayerEffects is actually rendered in rasterSurface!
        final outlinePx = container
            .read(provider)
            .rasterSurface!
            .colorAt(45, 40);
        expect(outlinePx.r, greaterThan(0.7));
      },
    );

    testWidgets(
      'StudioShortcutsDialog renders keyboard and gesture cheatsheet',
      (tester) async {
        await tester.pumpWidget(_wrapStudio(const StudioShortcutsDialog()));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('studio-shortcuts-dialog')),
          findsOneWidget,
        );
        expect(find.text('Shortcuts & Gestures'), findsOneWidget);
        expect(find.textContaining('QuickShape Snap'), findsOneWidget);
        expect(find.textContaining('ColorDrop Flood Fill'), findsOneWidget);
        expect(find.textContaining('3-Finger Scrub'), findsOneWidget);
      },
    );
  });
}
