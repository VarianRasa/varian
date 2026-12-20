import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart' hide Viewport;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/theme_mode_provider.dart';
import 'package:varian/app/widgets/appearance_configurator.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/viewport.dart';
import 'package:varian/features/canvas/presentation/painters/canvas_painter.dart';
import 'package:varian/features/canvas/presentation/painters/grid_painter.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_bezel_chrome.dart';
import 'package:varian/features/canvas/state/canvas_panel_preferences_provider.dart';

import '../../test_app.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('scaling presets and codec cover 50% through 150%', () {
    expect(appThemeScalingChoices, [0.5, 0.75, 1.0, 1.25, 1.5]);
    const codec = AppThemeScalingCodec();
    expect(codec.decode(0.2), 0.5);
    expect(codec.decode(0.5), 0.5);
    expect(codec.decode(1.0), 1.0);
    expect(codec.decode(1.5), 1.5);
    expect(codec.decode(2.4), 1.5);
    expect(formatThemeRadiusLabel(0.75), '0.75');
    expect(formatThemeRadiusLabel(0.5), '0.5');
    expect(formatThemeScalingLabel(0.5), '50%');
    expect(formatThemeScalingLabel(1.5), '150%');
  });

  test(
    'bezel metrics are compact at 100% and scale monotonically 50%-150%',
    () {
      expect(CanvasBezelMetrics.thickness, 3.0);
      expect(CanvasBezelMetrics.topLipHeight, 24.0);
      expect(CanvasBezelMetrics.bottomLipHeight, 24.0);
      expect(CanvasBezelMetrics.sidePocketWidth, 26.0);
      expect(CanvasBezelMetrics.iconSize, 13.0);

      expect(
        CanvasBezelMetrics.topLipHeightFor(0.5),
        lessThan(CanvasBezelMetrics.topLipHeightFor(1.0)),
      );
      expect(
        CanvasBezelMetrics.topLipHeightFor(1.0),
        lessThan(CanvasBezelMetrics.topLipHeightFor(1.5)),
      );
      expect(
        CanvasBezelMetrics.sidePocketWidthFor(0.5),
        lessThan(CanvasBezelMetrics.sidePocketWidthFor(1.0)),
      );
      expect(
        CanvasBezelMetrics.sidePocketWidthFor(1.0),
        lessThan(CanvasBezelMetrics.sidePocketWidthFor(1.5)),
      );
      expect(
        CanvasBezelMetrics.iconSizeFor(0.5),
        lessThan(CanvasBezelMetrics.iconSizeFor(1.5)),
      );
    },
  );

  testWidgets(
    'AppAppearanceConfigurator updates mode, palette, radius, scaling slider, canvas panels, and reset',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1100, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: testApp(
            const SingleChildScrollView(
              padding: EdgeInsets.all(16),
              child: AppAppearanceConfigurator(
                compact: true,
                showThemeMode: true,
                showCanvasPanelsOption: true,
                showPreview: true,
                showReset: true,
                showScalingSlider: true,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey('appearance-theme-mode-dark')),
      );
      await tester.pumpAndSettle();
      expect(container.read(themeModeProvider), ThemeMode.dark);

      await tester.tap(find.byKey(const ValueKey('appearance-palette-rose')));
      await tester.pumpAndSettle();
      expect(container.read(appColorThemeProvider), AppColorTheme.rose);

      await tester.tap(find.byKey(const ValueKey('appearance-radius-0.75')));
      await tester.pumpAndSettle();
      expect(container.read(appThemeRadiusProvider), 0.75);
      expect(find.text('0.75'), findsAtLeastNWidgets(1));

      await tester.tap(find.byKey(const ValueKey('appearance-scaling-0.5')));
      await tester.pumpAndSettle();
      expect(container.read(appThemeScalingProvider), 0.5);

      await tester.tap(find.byKey(const ValueKey('appearance-scaling-1.5')));
      await tester.pumpAndSettle();
      expect(container.read(appThemeScalingProvider), 1.5);

      await tester.tap(
        find.byKey(const ValueKey('appearance-canvas-panels-maximize')),
      );
      await tester.pumpAndSettle();
      expect(
        container.read(canvasPanelPreferencesProvider).keepBezelPanelsMaximized,
        isTrue,
      );

      final slider = tester.widget<Slider>(
        find.byKey(const ValueKey('appearance-scaling-slider')),
      );
      slider.onChanged!(0.85);
      await tester.pumpAndSettle();
      expect(container.read(appThemeScalingProvider), closeTo(0.85, 0.001));

      await tester.tap(find.byKey(const ValueKey('appearance-reset-defaults')));
      await tester.pumpAndSettle();
      expect(container.read(appColorThemeProvider), AppColorTheme.slate);
      expect(container.read(themeModeProvider), ThemeMode.system);
      expect(container.read(appThemeRadiusProvider), 0.5);
      expect(container.read(appThemeScalingProvider), 1.0);
      expect(
        container.read(canvasPanelPreferencesProvider).keepBezelPanelsMaximized,
        isFalse,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'CanvasBezelIconButton scales its visual footprint with uiScale',
    (tester) async {
      Future<Size> sizeAt(double uiScale) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.themeForPalette(
              AppColorTheme.slate,
              brightness: Brightness.light,
              scaling: uiScale,
            ),
            home: Scaffold(
              body: Center(
                child: CanvasBezelIconButton(
                  key: ValueKey('btn-$uiScale'),
                  icon: Icons.search,
                  tooltip: 'Search',
                  onPressed: () {},
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        return tester.getSize(find.byKey(ValueKey('btn-$uiScale')));
      }

      final small = await sizeAt(0.5);
      final normal = await sizeAt(1.0);
      final large = await sizeAt(1.5);
      expect(small.width, lessThan(normal.width));
      expect(normal.width, lessThan(large.width));
      expect(small.height, lessThan(normal.height));
      expect(normal.height, lessThan(large.height));
    },
  );

  test('rotation degree formatter normalizes into (-180, 180] cleanly', () {
    expect(CanvasPainter.formatRotationDegrees(0), '0°');
    expect(CanvasPainter.formatRotationDegrees(-0.001), '0°');
    expect(CanvasPainter.formatRotationDegrees(math.pi / 4), '45°');
    expect(CanvasPainter.formatRotationDegrees(-math.pi / 4), '-45°');
    expect(CanvasPainter.formatRotationDegrees(math.pi / 2), '90°');
    expect(CanvasPainter.formatRotationDegrees(math.pi), '180°');
    expect(CanvasPainter.formatRotationDegrees(-math.pi), '180°');
    expect(
      CanvasPainter.formatRotationDegrees(math.pi * 2 + math.pi / 6),
      '30°',
    );
    expect(CanvasPainter.formatRotationDegrees(double.nan), '0°');
  });

  test('CanvasPainter paints upright degree badge only while rotating', () {
    final node = CanvasNode(
      id: 'rot-1',
      type: NodeType.rectangle,
      x: 200,
      y: 200,
      width: 140,
      height: 100,
      rotation: math.pi / 4,
      payload: ShapePayload(),
    );

    void paintWith(bool rotating) {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      final painter = CanvasPainter(
        nodes: [node],
        viewport: const Viewport(x: 0, y: 0, zoom: 1.0),
        selectedNodeIds: const {'rot-1'},
        showRotationHandle: true,
        isRotatingSelection: rotating,
        renderTokens: CanvasRenderTokens.light,
      );
      painter.paint(canvas, const Size(800, 600));
      final picture = recorder.endRecording();
      picture.dispose();
    }

    expect(() => paintWith(false), returnsNormally);
    expect(() => paintWith(true), returnsNormally);
    expect(
      CanvasPainter(
        nodes: [node],
        viewport: const Viewport(x: 0, y: 0, zoom: 1.0),
        selectedNodeIds: const {'rot-1'},
        showRotationHandle: true,
        isRotatingSelection: true,
      ).shouldRepaint(
        CanvasPainter(
          nodes: [node],
          viewport: const Viewport(x: 0, y: 0, zoom: 1.0),
          selectedNodeIds: const {'rot-1'},
          showRotationHandle: true,
          isRotatingSelection: false,
        ),
      ),
      isTrue,
    );
  });
}
