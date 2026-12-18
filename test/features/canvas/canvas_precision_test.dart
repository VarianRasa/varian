import 'dart:ui' as ui;

import 'package:flutter/material.dart' hide Viewport;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/domain/models/viewport.dart';
import 'package:varian/features/canvas/domain/canvas_precision.dart';
import 'package:varian/features/canvas/presentation/painters/grid_painter.dart';
import 'package:varian/features/canvas/state/canvas_precision_provider.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('precision state round-trips and clamps invalid values', () {
    const state = CanvasPrecisionState(
      gridPreset: CanvasGridPreset.majorMinor,
      gridSpacing: 48,
      gridSubdivisions: 8,
      snapMode: CanvasSnapMode.guides,
      rulersVisible: true,
      guides: [
        CanvasGuide(
          id: 'guide-a',
          axis: CanvasGuideAxis.vertical,
          position: 240,
          label: 'Content edge',
        ),
      ],
    );

    final restored = CanvasPrecisionState.fromJson(state.toJson());

    expect(restored.gridPreset, CanvasGridPreset.majorMinor);
    expect(restored.gridSpacing, 48);
    expect(restored.gridSubdivisions, 8);
    expect(restored.snapMode, CanvasSnapMode.guides);
    expect(restored.guides.single.label, 'Content edge');
    expect(
      restored.toJson()['schemaVersion'],
      CanvasPrecisionState.schemaVersion,
    );

    final clamped = CanvasPrecisionState.fromJson({
      'gridSpacing': 99999,
      'gridSubdivisions': 99,
    });
    expect(clamped.gridSpacing, 512);
    expect(clamped.gridSubdivisions, 16);
  });

  test('grid and guide snapping compose deterministically', () {
    const state = CanvasPrecisionState(
      gridPreset: CanvasGridPreset.dots,
      gridSpacing: 20,
      snapMode: CanvasSnapMode.all,
      guides: [
        CanvasGuide(
          id: 'guide-a',
          axis: CanvasGuideAxis.vertical,
          position: 80,
        ),
      ],
    );

    expect(
      CanvasPrecisionMath.snapPoint(const Offset(79, 41), state: state),
      const Offset(80, 40),
    );
    expect(
      CanvasPrecisionMath.snapPoint(
        const Offset(79, 41),
        state: state.copyWith(snapMode: CanvasSnapMode.off),
      ),
      const Offset(79, 41),
    );
  });

  test('ruler ticks are ordered and bounded', () {
    final ticks = CanvasPrecisionMath.rulerTicks(
      start: -100,
      end: 500,
      zoom: 1,
    );

    expect(ticks, isNotEmpty);
    expect(ticks.length, lessThanOrEqualTo(1000));
    for (var index = 1; index < ticks.length; index++) {
      expect(
        ticks[index].worldPosition,
        greaterThan(ticks[index - 1].worldPosition),
      );
    }
  });

  test('precision notifier persists project-scoped settings', () async {
    final notifier = CanvasPrecisionNotifier('project-a');
    await notifier.ready;
    notifier.setGridVisible(true);
    notifier.addGuide(
      const CanvasGuide(
        id: 'guide-a',
        axis: CanvasGuideAxis.horizontal,
        position: 120,
      ),
    );
    await Future<void>.delayed(Duration.zero);

    final restored = CanvasPrecisionNotifier('project-a');
    await restored.ready;

    expect(restored.state.gridVisible, isTrue);
    expect(restored.state.guides.single.position, 120);
  });

  test(
    'default precision hides visual grid at 100%, reveals native pixel grid at 800%-25600%, and keeps object motion smooth',
    () async {
      const defaults = CanvasPrecisionState();
      expect(defaults.gridVisible, isFalse);
      expect(defaults.gridPreset, CanvasGridPreset.pixel);
      expect(defaults.snapMode, CanvasSnapMode.objects);
      expect(defaults.gridSpacing, CanvasPrecisionState.defaultGridSpacing);
      expect(
        CanvasPrecisionMath.effectiveGridSpacing(
          CanvasGridPreset.pixel,
          defaults.gridSpacing,
        ),
        1.0,
      );
      expect(CanvasPrecisionMath.pixelGridOpacity(1.0, isDark: true), 0.0);
      expect(CanvasPrecisionMath.pixelGridOpacity(7.99, isDark: true), 0.0);
      expect(
        CanvasPrecisionMath.pixelGridOpacity(8.0, isDark: true),
        greaterThan(0.0),
      );
      expect(
        CanvasPrecisionMath.pixelGridOpacity(256.0, isDark: true),
        greaterThan(CanvasPrecisionMath.pixelGridOpacity(8.0, isDark: true)),
      );

      // Even with a visual grid enabled, default CanvasPrecisionState never
      // snaps objects into coarse grid increments unless SnapMode asks for it.
      final withVisualSquare = defaults.copyWith(
        gridVisible: true,
        gridPreset: CanvasGridPreset.square,
      );
      expect(
        CanvasPrecisionMath.snapPoint(
          const Offset(79, 41),
          state: withVisualSquare,
        ),
        const Offset(79, 41),
      );

      // Native 1px pixel grid still paints at >= 800% zoom even with visual grid off.
      final pixelRecorder = ui.PictureRecorder();
      final pixelCanvas = Canvas(pixelRecorder);
      GridPainter(
        panX: 0,
        panY: 0,
        zoom: 16.0,
        gridVisible: false,
        gridPreset: CanvasGridPreset.pixel,
        tokens: CanvasRenderTokens.light,
      ).paint(pixelCanvas, const Size(64, 64));
      final pixelImg = await pixelRecorder.endRecording().toImage(64, 64);
      final pixelBytes = await pixelImg.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      );
      expect(pixelBytes, isNotNull);
      final bg = CanvasRenderTokens.light.canvas.toARGB32();
      var painted = 0;
      final raw = pixelBytes!.buffer.asUint32List();
      for (var i = 0; i < raw.length; i++) {
        final argb =
            pixelBytes.getUint8(i * 4 + 3) << 24 |
            pixelBytes.getUint8(i * 4) << 16 |
            pixelBytes.getUint8(i * 4 + 1) << 8 |
            pixelBytes.getUint8(i * 4 + 2);
        if (argb != bg) painted++;
      }
      expect(painted, greaterThan(50));

      expect(const Viewport().copyWith(zoom: 256.0).zoom, 256.0);
      expect(const Viewport().copyWith(zoom: 500.0).zoom, Viewport.maxZoom);
      expect(const Viewport().copyWith(zoom: 0.001).zoom, Viewport.minZoom);

      expect(
        CanvasPrecisionMath.adaptiveScreenGridSpacing(
          preset: CanvasGridPreset.dots,
          gridSpacing: defaults.gridSpacing,
          zoom: 1.0,
        ),
        24.0,
      );
      expect(
        CanvasPrecisionMath.adaptiveScreenGridSpacing(
          preset: CanvasGridPreset.dots,
          gridSpacing: defaults.gridSpacing,
          zoom: 0.25,
        ),
        12.0,
      );
      expect(
        CanvasPrecisionMath.adaptiveScreenGridSpacing(
          preset: CanvasGridPreset.dots,
          gridSpacing: defaults.gridSpacing,
          zoom: 2.0,
        ),
        48.0,
      );
    },
  );

  test(
    'enabling grid promotes non-visible presets and paints visible pixels across light and dark Slate tokens',
    () async {
      final notifier = CanvasPrecisionNotifier('project-grid-visibility');
      await notifier.ready;
      notifier.setGridPreset(CanvasGridPreset.pixel);
      notifier.setGridVisible(false);
      expect(notifier.state.gridVisible, isFalse);

      notifier.setGridVisible(true);
      expect(notifier.state.gridVisible, isTrue);
      expect(notifier.state.gridPreset, CanvasGridPreset.square);

      notifier.setGridPreset(CanvasGridPreset.none);
      expect(notifier.state.gridVisible, isFalse);
      notifier.setGridPreset(CanvasGridPreset.crosshair);
      expect(notifier.state.gridVisible, isTrue);
      expect(notifier.state.gridPreset, CanvasGridPreset.crosshair);

      for (final brightness in [Brightness.light, Brightness.dark]) {
        final appTokens = AppTokens.forPalette(
          AppColorTheme.slate,
          brightness: brightness,
        );
        final renderTokens = CanvasRenderTokens.fromAppTokens(appTokens);
        final bgPixel = appTokens.canvas.toARGB32();

        for (final preset in [
          CanvasGridPreset.square,
          CanvasGridPreset.lines,
          CanvasGridPreset.dots,
          CanvasGridPreset.crosshair,
          CanvasGridPreset.majorMinor,
          CanvasGridPreset.isometric,
        ]) {
          final recorder = ui.PictureRecorder();
          final canvas = Canvas(recorder);
          final painter = GridPainter(
            panX: 0,
            panY: 0,
            zoom: 1.0,
            gridVisible: true,
            gridPreset: preset,
            gridSpacing: 24,
            tokens: renderTokens,
          );
          painter.paint(canvas, const Size(96, 96));
          final picture = recorder.endRecording();
          final image = await picture.toImage(96, 96);
          final bytes = await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          );
          expect(bytes, isNotNull);
          var nonBgPixels = 0;
          final data = bytes!.buffer.asUint32List();
          for (var i = 0; i < data.length; i++) {
            final argb =
                bytes.getUint8(i * 4 + 3) << 24 |
                bytes.getUint8(i * 4) << 16 |
                bytes.getUint8(i * 4 + 1) << 8 |
                bytes.getUint8(i * 4 + 2);
            if (argb != bgPixel) {
              nonBgPixels++;
            }
          }
          expect(
            nonBgPixels,
            greaterThan(20),
            reason:
                'Expected $preset to draw visible pixels in $brightness mode',
          );
        }
      }
    },
  );

  test(
    'ergonomics fields round-trip and fall back to safe defaults for legacy JSON',
    () {
      const state = CanvasPrecisionState(
        navigationMode: CanvasNavigationMode.trackpad,
        showObjectDimensions: false,
        switchToolByInputType: false,
        singleCharacterShortcutsEnabled: false,
      );

      final restored = CanvasPrecisionState.fromJson(state.toJson());
      expect(restored.navigationMode, CanvasNavigationMode.trackpad);
      expect(restored.showObjectDimensions, isFalse);
      expect(restored.switchToolByInputType, isFalse);
      expect(restored.singleCharacterShortcutsEnabled, isFalse);

      final legacy = CanvasPrecisionState.fromJson({
        'schemaVersion': 1,
        'gridVisible': false,
        'navigationMode': 'unknown_mode',
      });
      expect(legacy.gridVisible, isFalse);
      expect(legacy.navigationMode, CanvasNavigationMode.auto);
      expect(legacy.showObjectDimensions, isTrue);
      expect(legacy.switchToolByInputType, isTrue);
      expect(legacy.singleCharacterShortcutsEnabled, isTrue);
    },
  );

  test('precision notifier persists ergonomics settings', () async {
    final notifier = CanvasPrecisionNotifier('project-ergonomics');
    await notifier.ready;
    notifier.setNavigationMode(CanvasNavigationMode.mouse);
    notifier.setShowObjectDimensions(false);
    notifier.setSwitchToolByInputType(false);
    notifier.setSingleCharacterShortcutsEnabled(false);
    await Future<void>.delayed(Duration.zero);

    final restored = CanvasPrecisionNotifier('project-ergonomics');
    await restored.ready;

    expect(restored.state.navigationMode, CanvasNavigationMode.mouse);
    expect(restored.state.showObjectDimensions, isFalse);
    expect(restored.state.switchToolByInputType, isFalse);
    expect(restored.state.singleCharacterShortcutsEnabled, isFalse);
  });

  test('CanvasErgonomicsMath formats dimensions and resolves wheel zoom', () {
    expect(CanvasErgonomicsMath.formatObjectDimensions(240, 120), '240 × 120');
    expect(
      CanvasErgonomicsMath.formatObjectDimensions(240.0, 120.5),
      '240 × 120.5',
    );
    expect(
      CanvasErgonomicsMath.formatObjectDimensions(240.04, 120.96),
      '240 × 121',
    );
    expect(
      CanvasErgonomicsMath.formatObjectDimensions(-12, double.nan),
      '0 × 0',
    );

    expect(
      CanvasErgonomicsMath.shouldWheelZoom(
        mode: CanvasNavigationMode.mouse,
        ctrlOrMetaPressed: false,
        isTrackpadGesture: false,
      ),
      isTrue,
    );
    expect(
      CanvasErgonomicsMath.shouldWheelZoom(
        mode: CanvasNavigationMode.mouse,
        ctrlOrMetaPressed: false,
        isTrackpadGesture: true,
      ),
      isFalse,
    );
    expect(
      CanvasErgonomicsMath.shouldWheelZoom(
        mode: CanvasNavigationMode.mouse,
        ctrlOrMetaPressed: true,
        isTrackpadGesture: true,
      ),
      isTrue,
    );
    expect(
      CanvasErgonomicsMath.shouldWheelZoom(
        mode: CanvasNavigationMode.trackpad,
        ctrlOrMetaPressed: false,
        isTrackpadGesture: false,
      ),
      isFalse,
    );
    expect(
      CanvasErgonomicsMath.shouldWheelZoom(
        mode: CanvasNavigationMode.trackpad,
        ctrlOrMetaPressed: true,
        isTrackpadGesture: true,
      ),
      isTrue,
    );
    expect(
      CanvasErgonomicsMath.shouldWheelZoom(
        mode: CanvasNavigationMode.auto,
        ctrlOrMetaPressed: false,
        isTrackpadGesture: false,
      ),
      isFalse,
    );
    expect(
      CanvasErgonomicsMath.shouldWheelZoom(
        mode: CanvasNavigationMode.auto,
        ctrlOrMetaPressed: false,
        isTrackpadGesture: true,
      ),
      isFalse,
    );
    expect(
      CanvasErgonomicsMath.shouldWheelZoom(
        mode: CanvasNavigationMode.auto,
        ctrlOrMetaPressed: true,
        isTrackpadGesture: true,
      ),
      isTrue,
    );
  });

  test('architectural unit, scale, area, and span math compute accurately', () {
    // At 1:100 architectural scale, 100 world px equals 1.00 m (1 px = 1 cm).
    expect(
      CanvasPrecisionMath.pixelsPerUnit(CanvasMeasurementUnit.m, 100),
      closeTo(100.0, 1e-6),
    );
    expect(
      CanvasPrecisionMath.pixelsPerUnit(CanvasMeasurementUnit.cm, 100),
      closeTo(1.0, 1e-6),
    );
    expect(
      CanvasPrecisionMath.formatMeasurement(
        450.0,
        unit: CanvasMeasurementUnit.m,
        scaleDenominator: 100,
      ),
      '4.50 m',
    );
    expect(
      CanvasPrecisionMath.formatArea(
        400.0,
        300.0,
        unit: CanvasMeasurementUnit.m,
        scaleDenominator: 100,
      ),
      '12.00 m²',
    );

    final span = CanvasPrecisionMath.measureSpan(
      const Offset(0, 0),
      const Offset(400, -300),
      unit: CanvasMeasurementUnit.m,
      scaleDenominator: 100,
    );
    expect(span.dx, closeTo(4.0, 1e-6));
    expect(span.dy, closeTo(-3.0, 1e-6));
    expect(span.distance, closeTo(5.0, 1e-6));
    expect(span.slopePercent, closeTo(75.0, 1e-6));
    expect(span.rectArea, closeTo(12.0, 1e-6));
  });

  test(
    'precision notifier persists unit, scale, datum origin, and builds structural grid',
    () async {
      final notifier = CanvasPrecisionNotifier('project-arch');
      await notifier.ready;

      notifier.setMeasurementUnit(CanvasMeasurementUnit.m);
      notifier.setDrawingScaleDenominator(50);
      notifier.setCursorGuidesEnabled(false);
      notifier.setRulerOrigin(const Offset(100, 200));
      notifier.addStructuralGrid(
        columns: 2,
        rows: 1,
        bayWidthDisplay: 4.0,
        bayDepthDisplay: 5.0,
      );
      await Future<void>.delayed(Duration.zero);

      final restored = CanvasPrecisionNotifier('project-arch');
      await restored.ready;
      expect(restored.state.measurementUnit, CanvasMeasurementUnit.m);
      expect(restored.state.drawingScaleDenominator, 50);
      expect(restored.state.cursorGuidesEnabled, isFalse);
      expect(restored.state.rulerOriginX, 100);
      expect(restored.state.rulerOriginY, 200);
      // 2 columns -> 3 vertical axes (100, 900, 1700 at 1:50 where 200px = 1m)
      // 1 row -> 2 horizontal axes (200, 1200)
      expect(restored.state.guides, hasLength(5));
      expect(restored.state.guides.first.label, 'Grid 1');
      expect(restored.state.guides.first.position, closeTo(100.0, 1e-6));
      expect(restored.state.guides[2].position, closeTo(1700.0, 1e-6));
      expect(restored.state.guides[3].label, 'Grid A');
      expect(restored.state.guides[4].position, closeTo(1200.0, 1e-6));
    },
  );
}
