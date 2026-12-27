import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/features/drawing_paper/domain/models/brush_engine_config.dart';
import 'package:varian/features/drawing_paper/domain/models/krita_brush_catalog.dart';
import 'package:varian/features/drawing_paper/domain/services/brush_engines/unified_brush_engine.dart';
import 'package:varian/features/drawing_paper/domain/services/krita_brush_engine.dart';
import 'package:varian/features/drawing_paper/domain/services/my_paint_brush_catalog.dart';
import 'package:varian/features/drawing_paper/domain/services/stylus_input_engine.dart';

Future<({int paintedPixels, double alphaSum})> _measureCanvas({
  required int width,
  required int height,
  required void Function(Canvas canvas) draw,
}) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  draw(canvas);
  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  picture.dispose();
  final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  image.dispose();
  final bytes = data!.buffer.asUint8List();
  var painted = 0;
  var alphaSum = 0.0;
  for (int i = 3; i < bytes.length; i += 4) {
    final a = bytes[i];
    if (a > 0) {
      painted++;
      alphaSum += a / 255.0;
    }
  }
  return (paintedPixels: painted, alphaSum: alphaSum);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('All brushes single-tap & performance audit', () {
    test(
      'every built-in & MyPaint v2.0.2 brush renders a visible single-tap dot and stays fast',
      () async {
        final myPaintPresets = await MyPaintBrushCatalog.load();
        final allEnginePresets = <BrushStudioConfig>[
          ...BrushStudioConfig.builtInPresets,
          ...myPaintPresets,
        ];

        // 1. Audit Krita non-eraser brushes
        final kritaNonEraser = KritaBrushCatalog.presets.where(
          (p) =>
              p.family != KritaBrushFamily.eraser &&
              p.family != KritaBrushFamily.fill,
        );
        final swKrita = Stopwatch()..start();
        var kritaZero = <String>[];
        for (final preset in kritaNonEraser) {
          final m = await _measureCanvas(
            width: 48,
            height: 48,
            draw: (c) => KritaBrushEngine.paintDot(
              c,
              center: const Offset(24, 24),
              brush: preset.studioBrush,
              color: const Color(0xFF111827),
              size: 16,
            ),
          );
          if (m.paintedPixels == 0) kritaZero.add(preset.label);
        }
        swKrita.stop();
        // ignore: avoid_print
        print(
          'Krita dots: ${kritaNonEraser.length} brushes in ${swKrita.elapsedMilliseconds}ms (zero=${kritaZero.length})',
        );
        expect(kritaZero, isEmpty, reason: 'Zero-pixel Krita dots: $kritaZero');

        // 2. Audit ALL engine brushes (libmypaint, Hokusai, CapyCanvas, Saier, p5.brush)
        final singleDotFailures = <String>[];
        final engineTimings = <BrushEngineKind, List<int>>{};
        final tapStroke = const DrawingStroke(
          id: 'single_tap_audit',
          brush: StudioBrushCategory.gPen,
          color: Color(0xFF0F172A),
          size: 18,
          opacity: 1.0,
          points: [
            DrawingStrokePoint(x: 32, y: 32, pressure: 0.75, timestamp: 0),
          ],
        );
        final dragStroke = DrawingStroke(
          id: 'drag_perf_audit',
          brush: StudioBrushCategory.gPen,
          color: const Color(0xFF0F172A),
          size: 14,
          opacity: 1.0,
          points: [
            for (int i = 0; i < 12; i++)
              DrawingStrokePoint(
                x: 8.0 + i * 4.5,
                y: 32.0 + (i.isEven ? -6.0 : 6.0),
                pressure: 0.2 + (i / 11) * 0.75,
                tilt: 0.2,
                azimuth: i * 0.15,
                timestamp: i * 12,
              ),
          ],
        );

        for (final preset in allEnginePresets) {
          final isEraser =
              preset.category.toLowerCase().contains('eraser') ||
              preset.name.toLowerCase().contains('eraser') ||
              preset.blendModeName == 'clear' ||
              preset.myPaint.valueOf(MyPaintSetting.eraser) > 0.5;
          if (isEraser) continue;

          final dotMeasure = await _measureCanvas(
            width: 64,
            height: 64,
            draw: (c) => UnifiedBrushEngine.paintStroke(
              c,
              tapStroke,
              preset,
              paperColor: Colors.white,
              layerOpacity: 1.0,
            ),
          );
          if (dotMeasure.paintedPixels == 0) {
            singleDotFailures.add('${preset.engine.name}:${preset.id}');
          }

          final sw = Stopwatch()..start();
          final recorder = ui.PictureRecorder();
          final canvas = Canvas(recorder);
          UnifiedBrushEngine.paintStroke(
            canvas,
            dragStroke,
            preset,
            paperColor: Colors.white,
            layerOpacity: 1.0,
          );
          recorder.endRecording().dispose();
          sw.stop();
          engineTimings
              .putIfAbsent(preset.engine, () => <int>[])
              .add(sw.elapsedMicroseconds);
        }

        // Report real timing stats per engine
        for (final entry in engineTimings.entries) {
          final vals = entry.value..sort();
          final avgMs = vals.reduce((a, b) => a + b) / vals.length / 1000.0;
          final maxMs = vals.last / 1000.0;
          // ignore: avoid_print
          print(
            'Engine ${entry.key.name}: ${vals.length} brushes | avg ${avgMs.toStringAsFixed(2)}ms | max ${maxMs.toStringAsFixed(2)}ms',
          );
          // Every engine average stroke recording time must remain responsive (<16ms frame budget)
          expect(
            avgMs,
            lessThan(16.0),
            reason: '${entry.key.name} exceeded 16ms average recording time',
          );
        }

        expect(
          singleDotFailures,
          isEmpty,
          reason:
              'Brushes producing invisible single-tap dots: $singleDotFailures',
        );
      },
    );

    test(
      'CapyCanvas tapered G-Pen tap keeps full dot width instead of shrinking to 6%',
      () async {
        final gPen = BrushStudioConfig.presetById('cc-g-pen')!;
        final m = await _measureCanvas(
          width: 64,
          height: 64,
          draw: (c) => UnifiedBrushEngine.paintStroke(
            c,
            const DrawingStroke(
              id: 'gpen_tap',
              brush: StudioBrushCategory.gPen,
              color: Colors.black,
              size: 20,
              opacity: 1.0,
              points: [
                DrawingStrokePoint(x: 32, y: 32, pressure: 1.0, timestamp: 0),
              ],
            ),
            gPen,
            paperColor: Colors.white,
            layerOpacity: 1.0,
          ),
        );
        // Full 20px circle has ~pi*10^2 = ~314 px. Shrunk 6% would be ~1 px.
        expect(m.paintedPixels, greaterThan(150));
      },
    );

    test(
      'heavy pressure produces stronger ink coverage than light pressure across engines',
      () async {
        final ids = [
          'mp-classic-ink',
          'hk-sumi-fix15',
          'sr-ink-liner',
          'cc-pencil',
          'p5-hb-pencil',
        ];
        for (final id in ids) {
          final preset = BrushStudioConfig.presetById(id)!;
          final light = await _measureCanvas(
            width: 80,
            height: 64,
            draw: (c) => UnifiedBrushEngine.paintStroke(
              c,
              DrawingStroke(
                id: 'light-$id',
                brush: StudioBrushCategory.gPen,
                color: Colors.black,
                size: 16,
                opacity: 1.0,
                points: const [
                  DrawingStrokePoint(
                    x: 16,
                    y: 32,
                    pressure: 0.15,
                    timestamp: 0,
                  ),
                  DrawingStrokePoint(
                    x: 64,
                    y: 32,
                    pressure: 0.15,
                    timestamp: 40,
                  ),
                ],
              ),
              preset,
              paperColor: Colors.white,
              layerOpacity: 1.0,
            ),
          );
          final heavy = await _measureCanvas(
            width: 80,
            height: 64,
            draw: (c) => UnifiedBrushEngine.paintStroke(
              c,
              DrawingStroke(
                id: 'heavy-$id',
                brush: StudioBrushCategory.gPen,
                color: Colors.black,
                size: 16,
                opacity: 1.0,
                points: const [
                  DrawingStrokePoint(
                    x: 16,
                    y: 32,
                    pressure: 0.95,
                    timestamp: 0,
                  ),
                  DrawingStrokePoint(
                    x: 64,
                    y: 32,
                    pressure: 0.95,
                    timestamp: 40,
                  ),
                ],
              ),
              preset,
              paperColor: Colors.white,
              layerOpacity: 1.0,
            ),
          );
          expect(
            heavy.alphaSum,
            greaterThan(light.alphaSum),
            reason:
                '$id heavy pressure (${heavy.alphaSum}) should exceed light (${light.alphaSum})',
          );
        }
      },
    );
  });

  group('Stylus, touch, and mouse input responsiveness', () {
    const settings = StudioStylusSettings();

    test('mouse single click stays immediately crisp at full pressure', () {
      final engine = StylusInputEngine();
      final sample = engine.capture(
        const PointerDownEvent(
          position: Offset(100, 100),
          kind: PointerDeviceKind.mouse,
          pressure: 0.0,
          pressureMin: 0.0,
          pressureMax: 1.0,
        ),
        settings: settings,
      );
      expect(sample.calibratedPressure, 1.0);
    });

    test(
      'generic stylus tap with zero initial pressure gets a visible tap floor',
      () {
        final engine = StylusInputEngine();
        final down = engine.capture(
          const PointerDownEvent(
            position: Offset(100, 100),
            kind: PointerDeviceKind.stylus,
            pressure: 0.0,
            pressureMin: 0.0,
            pressureMax: 1.0,
          ),
          settings: settings,
        );
        expect(down.calibratedPressure, greaterThan(0.2));

        final light = engine.capture(
          const PointerMoveEvent(
            position: Offset(104, 100),
            kind: PointerDeviceKind.stylus,
            pressure: 0.15,
            pressureMin: 0.0,
            pressureMax: 1.0,
            timeStamp: Duration(milliseconds: 16),
          ),
          settings: settings,
        );
        final heavy = engine.capture(
          const PointerMoveEvent(
            position: Offset(112, 100),
            kind: PointerDeviceKind.stylus,
            pressure: 0.9,
            pressureMin: 0.0,
            pressureMax: 1.0,
            timeStamp: Duration(milliseconds: 32),
          ),
          settings: settings,
        );
        expect(heavy.calibratedPressure, greaterThan(light.calibratedPressure));
      },
    );

    test(
      'touch variable pressure does not spike when crossing 0.5 mid-stroke',
      () {
        final engine = StylusInputEngine();
        engine.capture(
          const PointerDownEvent(
            position: Offset(10, 10),
            kind: PointerDeviceKind.touch,
            pressure: 0.3,
            pressureMin: 0.0,
            pressureMax: 1.0,
          ),
          settings: settings,
        );
        final mid = engine.capture(
          const PointerMoveEvent(
            position: Offset(20, 10),
            kind: PointerDeviceKind.touch,
            pressure: 0.5,
            pressureMin: 0.0,
            pressureMax: 1.0,
            timeStamp: Duration(milliseconds: 16),
          ),
          settings: settings,
        );
        expect(mid.hasRealPressure, isTrue);
        expect(mid.calibratedPressure, lessThan(0.75));
      },
    );

    test(
      'touch contact size acts as pressure fallback when pressure is flat',
      () {
        final engine = StylusInputEngine();
        engine.capture(
          const PointerDownEvent(
            position: Offset(10, 10),
            kind: PointerDeviceKind.touch,
            pressure: 1.0,
            pressureMin: 1.0,
            pressureMax: 1.0,
            size: 0.2,
          ),
          settings: settings,
        );
        final wide = engine.capture(
          const PointerMoveEvent(
            position: Offset(20, 10),
            kind: PointerDeviceKind.touch,
            pressure: 1.0,
            pressureMin: 1.0,
            pressureMax: 1.0,
            size: 0.32,
            timeStamp: Duration(milliseconds: 16),
          ),
          settings: settings,
        );
        final narrow = engine.capture(
          const PointerMoveEvent(
            position: Offset(30, 10),
            kind: PointerDeviceKind.touch,
            pressure: 1.0,
            pressureMin: 1.0,
            pressureMax: 1.0,
            size: 0.1,
            timeStamp: Duration(milliseconds: 32),
          ),
          settings: settings,
        );
        expect(wide.hasRealPressure, isTrue);
        expect(wide.calibratedPressure, greaterThan(narrow.calibratedPressure));
      },
    );
  });
}
