import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/features/canvas/presentation/canvas_screen.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_bezel_chrome.dart';
import 'package:varian/features/canvas/presentation/widgets/layers_panel.dart';
import 'package:varian/features/canvas/presentation/widgets/made_with_varian_badge.dart';

import '../../test_app.dart';

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
  });

  Future<void> pumpBezelCanvas(
    WidgetTester tester, {
    Size size = const Size(1440, 900),
    Brightness brightness = Brightness.light,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        child: testApp(
          const CanvasScreen(
            projectId: 'bezel-chrome-test',
            projectName: 'Untitled Project',
          ),
          materialTheme: AppTheme.themeForPalette(
            AppColorTheme.slate,
            brightness: brightness,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'canvas page renders 5px perimeter bezel, flush full-size tools bar, and edge-fused controls',
    (tester) async {
      await pumpBezelCanvas(tester, size: const Size(1440, 900));

      expect(
        find.byKey(const ValueKey('canvas-bezel-perimeter')),
        findsOneWidget,
      );

      // Tools bar stays full-height (44px) and rests flush on the 5px bottom bezel.
      final dockRect = tester.getRect(
        find.byKey(const ValueKey('canvas-toolbar-sidebar-scroll')),
      );
      expect(dockRect.height, AppControlSize.minimumHitTarget);
      expect(dockRect.bottom, closeTo(900 - CanvasBezelMetrics.thickness, 0.5));

      // Bottom-left minimap + zoom controls sit flush at the bottom-left bezel.
      final minimapTriggerRect = tester.getRect(
        find.byKey(const ValueKey('canvas-minimap-collapsed-frame')),
      );
      expect(minimapTriggerRect.bottom, lessThanOrEqualTo(900));
      expect(minimapTriggerRect.bottom, greaterThanOrEqualTo(870));

      // Bottom-right MadeWithVarian badge uses the 28px bezel height flush at corner.
      final badgeRect = tester.getRect(find.byType(MadeWithVarianBadge));
      expect(badgeRect.width, MadeWithVarianBadge.bezelWidth);
      expect(badgeRect.height, MadeWithVarianBadge.bezelHeight);
      expect(badgeRect.right, closeTo(1440, 0.5));
      expect(badgeRect.bottom, closeTo(900, 0.5));

      // Left studio pull handle sits flush at x=0 and pulls out LayersPanel attached to 5px bezel.
      final leftHandle = find.byKey(
        const ValueKey('canvas-panel-toggle-layers'),
      );
      expect(tester.getRect(leftHandle).left, closeTo(0, 0.5));
      await tester.tap(leftHandle);
      await tester.pumpAndSettle();

      final layersRect = tester.getRect(find.byType(LayersPanel));
      expect(layersRect.left, closeTo(CanvasBezelMetrics.thickness, 0.5));

      // Close LayersPanel before testing minimap flush against the 5px left bezel.
      await tester.tap(leftHandle);
      await tester.pumpAndSettle();
      expect(find.byType(LayersPanel), findsNothing);

      // Right style pull handle sits flush at right edge and pulls out empty-state Style panel.
      final styleHandle = find.byKey(
        const ValueKey('canvas-right-style-panel-toggle'),
      );
      expect(tester.getRect(styleHandle).right, closeTo(1440, 0.5));
      await tester.tap(styleHandle);
      await tester.pumpAndSettle();

      final stylePanel = find.byKey(const ValueKey('canvas-right-style-panel'));
      expect(stylePanel, findsOneWidget);
      expect(find.text('No style target'), findsOneWidget);
      expect(
        tester.getRect(stylePanel).right,
        closeTo(1440 - CanvasBezelMetrics.thickness, 0.5),
      );

      // Clicking minimap in bottom-left bezel pulls up minimap attached to 5px bezel.
      await tester.tap(
        find.byKey(const ValueKey('canvas-minimap-collapsed-frame')),
      );
      await tester.pumpAndSettle();
      final minimapFrame = find.byKey(const ValueKey('canvas-minimap-frame'));
      expect(minimapFrame, findsOneWidget);
      final minimapRect = tester.getRect(minimapFrame);
      expect(minimapRect.left, closeTo(CanvasBezelMetrics.thickness, 0.5));
      expect(
        minimapRect.bottom,
        closeTo(900 - CanvasBezelMetrics.thickness, 0.5),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('canvas bezel renders cleanly in dark mode and mobile width', (
    tester,
  ) async {
    await pumpBezelCanvas(
      tester,
      size: const Size(390, 844),
      brightness: Brightness.dark,
    );

    expect(
      find.byKey(const ValueKey('canvas-bezel-perimeter')),
      findsOneWidget,
    );
    final dockRect = tester.getRect(
      find.byKey(const ValueKey('canvas-toolbar-sidebar-scroll')),
    );
    expect(dockRect.bottom, closeTo(844 - CanvasBezelMetrics.thickness, 0.5));

    final zoomMenuRect = tester.getRect(
      find.byKey(const ValueKey('canvas-zoom-menu')),
    );
    expect(zoomMenuRect.bottom, lessThanOrEqualTo(dockRect.top));
    expect(tester.takeException(), isNull);
  });
}
