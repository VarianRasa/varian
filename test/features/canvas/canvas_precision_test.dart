import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/domain/models/viewport.dart';
import 'package:varian/features/canvas/domain/canvas_precision.dart';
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
    notifier.setGridVisible(false);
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

    expect(restored.state.gridVisible, isFalse);
    expect(restored.state.guides.single.position, 120);
  });

  test(
    'default pixel grid stays smooth until 800% zoom and scales to 25600%',
    () {
      const defaults = CanvasPrecisionState();
      expect(defaults.gridPreset, CanvasGridPreset.pixel);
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

      expect(const Viewport().copyWith(zoom: 256.0).zoom, 256.0);
      expect(const Viewport().copyWith(zoom: 500.0).zoom, Viewport.maxZoom);
      expect(const Viewport().copyWith(zoom: 0.001).zoom, Viewport.minZoom);

      expect(
        CanvasPrecisionMath.adaptiveScreenGridSpacing(
          preset: CanvasGridPreset.dots,
          gridSpacing: defaults.gridSpacing,
          zoom: 1.0,
        ),
        12.0,
      );
      expect(
        CanvasPrecisionMath.adaptiveScreenGridSpacing(
          preset: CanvasGridPreset.dots,
          gridSpacing: defaults.gridSpacing,
          zoom: 0.5,
        ),
        12.0,
      );
      expect(
        CanvasPrecisionMath.adaptiveScreenGridSpacing(
          preset: CanvasGridPreset.dots,
          gridSpacing: defaults.gridSpacing,
          zoom: 2.0,
        ),
        24.0,
      );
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
}
