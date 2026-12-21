import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/features/canvas/presentation/canvas_screen.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_bezel_chrome.dart';
import 'package:varian/features/canvas/presentation/widgets/layers_panel.dart';
import 'package:varian/features/canvas/presentation/widgets/made_with_varian_badge.dart';
import 'package:varian/features/canvas/domain/canvas_precision.dart';
import 'package:varian/features/canvas/state/canvas_precision_provider.dart';
import 'package:varian/features/export/presentation/export_center_dialog.dart';
import 'package:varian/features/search/presentation/search_dialog.dart';

import '../../test_app.dart';

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
  });

  Future<void> pumpBezelCanvas(
    WidgetTester tester, {
    Size size = const Size(1440, 900),
    AppColorTheme theme = AppColorTheme.slate,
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
            theme,
            brightness: brightness,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'canvas page renders 6px organic perimeter bezel, concave corner pockets, flush toolbar, and multi-tab side pockets',
    (tester) async {
      await pumpBezelCanvas(
        tester,
        size: const Size(1440, 900),
        theme: AppColorTheme.blue,
      );

      expect(
        find.byKey(const ValueKey('canvas-bezel-perimeter')),
        findsOneWidget,
      );
      expect(find.byType(CanvasBezelConcaveCorner), findsNWidgets(4));
      expect(find.byType(CanvasBezelConcaveSidePocket), findsNWidgets(2));

      // Tools bar stays anchored flush to the bottom edge for sunken miniatures.
      final dockRect = tester.getRect(
        find.byKey(const ValueKey('canvas-toolbar-sidebar-scroll')),
      );
      expect(dockRect.height, AppControlSize.minimumHitTarget + 6.0);
      expect(dockRect.bottom, closeTo(900, 0.5));

      // Bottom-left minimap + zoom controls sit flush inside the bottom-left concave pocket.
      final minimapTriggerRect = tester.getRect(
        find.byKey(const ValueKey('canvas-minimap-collapsed-frame')),
      );
      expect(minimapTriggerRect.bottom, lessThanOrEqualTo(900));
      expect(minimapTriggerRect.bottom, greaterThanOrEqualTo(868));

      // Bottom-right MadeWithVarian badge uses the curved bezel pocket flush at corner.
      final badgeRect = tester.getRect(find.byType(MadeWithVarianBadge));
      expect(badgeRect.width, MadeWithVarianBadge.bezelWidth);
      expect(badgeRect.height, MadeWithVarianBadge.bezelHeight);
      expect(badgeRect.right, closeTo(1440, 0.5));
      expect(badgeRect.bottom, closeTo(900, 0.5));

      // Left bezel pocket includes Workspace, AI, Rulers, and Grid controls.
      final rulersBtn = find.byKey(
        const ValueKey('canvas-bezel-toggle-rulers'),
      );
      final gridBtn = find.byKey(const ValueKey('canvas-bezel-toggle-grid'));
      expect(rulersBtn, findsOneWidget);
      expect(gridBtn, findsOneWidget);
      await tester.tap(rulersBtn);
      await tester.pump();
      final container = ProviderScope.containerOf(tester.element(rulersBtn));
      expect(
        container
            .read(canvasPrecisionProvider('bezel-chrome-test'))
            .rulersVisible,
        isTrue,
      );

      // Tapping Workspace in left bezel pocket pulls out Workspace panel attached to bezel.
      final workspaceBtn = find.byKey(
        const ValueKey('canvas-bezel-tab-workspace'),
      );
      expect(tester.getRect(workspaceBtn).left, closeTo(0, 0.5));
      await tester.tap(workspaceBtn);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('canvas-workspace-panel')),
        findsOneWidget,
      );

      // Close via studio toggle back into bezel pocket.
      final leftHandle = find.byKey(
        const ValueKey('canvas-panel-toggle-layers'),
      );
      await tester.tap(leftHandle);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('canvas-workspace-panel')),
        findsNothing,
      );

      // Tapping AI in left bezel pocket pulls out AI Studio directly.
      await tester.tap(find.byKey(const ValueKey('canvas-bezel-tab-ai')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('ai-panel-shell')), findsOneWidget);
      await tester.tap(leftHandle);
      await tester.pumpAndSettle();

      // Layers button in left bezel pocket pulls out LayersPanel while keeping the left bezel rail merged open.
      await tester.tap(find.byKey(const ValueKey('canvas-bezel-tab-layers')));
      await tester.pumpAndSettle();
      final layersRect = tester.getRect(find.byType(LayersPanel));
      expect(
        layersRect.left,
        closeTo(
          CanvasBezelMetrics.thickness + CanvasBezelMetrics.sidePocketWidth,
          1.0,
        ),
      );
      expect(
        find.byKey(const ValueKey('canvas-bezel-tab-layers')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('canvas-bezel-tab-workspace')),
        findsOneWidget,
      );
      await tester.tap(leftHandle);
      await tester.pumpAndSettle();

      // Right bezel pocket houses Style, Theme, Export, and Focus Mode flush at right edge.
      final styleHandle = find.byKey(
        const ValueKey('canvas-right-style-panel-toggle'),
      );
      expect(tester.getRect(styleHandle).right, closeTo(1440, 0.5));
      expect(
        find.byKey(const ValueKey('canvas-bezel-theme-button')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('canvas-bezel-export-button')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('canvas-bezel-focus-button')),
        findsOneWidget,
      );

      await tester.tap(styleHandle);
      await tester.pumpAndSettle();
      final stylePanel = find.byKey(const ValueKey('canvas-right-style-panel'));
      expect(stylePanel, findsOneWidget);
      expect(find.byType(CanvasBezelMergedSidePanel), findsOneWidget);
      expect(
        tester.getRect(find.byType(CanvasBezelMergedSidePanel)).right,
        closeTo(1440, 0.5),
      );
      expect(
        tester.getRect(stylePanel).right,
        closeTo(1440 - CanvasBezelMetrics.sidePocketWidth, 0.5),
      );
      // Persistent Image 2 pocket rail stays open alongside expanded Style panel.
      expect(styleHandle, findsOneWidget);
      expect(
        find.byKey(const ValueKey('canvas-bezel-theme-button')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('canvas-bezel-export-button')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('canvas-bezel-focus-button')),
        findsOneWidget,
      );

      // Minimap pulls up attached flush to 6px bezel.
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
      theme: AppColorTheme.violet,
      brightness: Brightness.dark,
    );

    expect(
      find.byKey(const ValueKey('canvas-bezel-perimeter')),
      findsOneWidget,
    );
    final dockRect = tester.getRect(
      find.byKey(const ValueKey('canvas-toolbar-sidebar-scroll')),
    );
    expect(dockRect.bottom, closeTo(844, 0.5));

    final zoomMenuRect = tester.getRect(
      find.byKey(const ValueKey('canvas-zoom-menu')),
    );
    expect(zoomMenuRect.bottom, lessThanOrEqualTo(dockRect.top));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'bezel palette follows canvas color cleanly with no borders and >= 4.5 text contrast',
    (tester) async {
      final recordedAccents = <Color>[];
      const themes = [
        AppColorTheme.slate,
        AppColorTheme.blue,
        AppColorTheme.violet,
        AppColorTheme.rose,
        AppColorTheme.orange,
        AppColorTheme.green,
      ];
      for (final brightness in Brightness.values) {
        for (final colorTheme in themes) {
          late CanvasBezelPalette palette;
          late AppTokens tokens;
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.themeForPalette(
                colorTheme,
                brightness: brightness,
              ),
              home: Builder(
                builder: (ctx) {
                  palette = CanvasBezelPalette.of(ctx);
                  tokens = ctx.appTokens;
                  return const SizedBox.shrink();
                },
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(
            wcagContrastRatio(palette.foreground, palette.bezelFill),
            greaterThanOrEqualTo(4.5),
            reason: '$colorTheme $brightness foreground contrast',
          );
          expect(
            palette.bezelFill,
            equals(tokens.blueprintCanvas.withValues(alpha: 1.0)),
            reason: '$colorTheme $brightness bezel matches canvas color',
          );
          expect(
            palette.innerBorder,
            equals(Colors.transparent),
            reason: '$colorTheme $brightness bezel uses zero border lines',
          );
          if (brightness == Brightness.light) {
            recordedAccents.add(palette.activeFill);
          }
        }
      }
      // Different chromatic palettes yield distinct active accent colors.
      expect(recordedAccents.toSet().length, equals(themes.length));
    },
  );

  testWidgets(
    'top-right bezel corner sits flush at right edge at 1907x950 desktop',
    (tester) async {
      await pumpBezelCanvas(
        tester,
        size: const Size(1907, 950),
        theme: AppColorTheme.slate,
      );
      final corners = find.byType(CanvasBezelConcaveCorner);
      final topRightCorner = tester.getRect(corners.at(3));
      expect(topRightCorner.right, closeTo(1907, 0.5));
      final settingsRect = tester.getRect(
        find.byKey(const Key('canvas-settings-menu')),
      );
      expect(
        settingsRect.right,
        closeTo(1907 - CanvasBezelMetrics.thickness - 2, 6.0),
      );
    },
  );

  testWidgets(
    'bezel bars show compact silhouettes when unhovered and bloom liquidly on hover',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        'canvas_always_maximize_bezel_panels': false,
      });
      await pumpBezelCanvas(
        tester,
        size: const Size(1440, 900),
        theme: AppColorTheme.blue,
      );

      final revealKeys = [
        const ValueKey('canvas-bezel-reveal-top-left'),
        const ValueKey('canvas-bezel-reveal-top-right'),
        const ValueKey('canvas-bezel-reveal-left'),
        const ValueKey('canvas-bezel-reveal-right'),
        const ValueKey('canvas-bezel-reveal-bottom-left'),
        const ValueKey('canvas-bezel-reveal-bottom-center'),
        const ValueKey('canvas-bezel-reveal-bottom-right'),
      ];
      for (final key in revealKeys) {
        final state = tester.state<CanvasBezelLiquidRevealState>(
          find.byKey(key),
        );
        expect(state.progress, equals(0.0), reason: '$key starts collapsed');
      }
      // Compact silhouettes remain present in unhovered resting state.
      expect(find.text('DOC'), findsOneWidget);
      expect(find.text('ACTIONS'), findsOneWidget);
      expect(find.text('STUDIO'), findsOneWidget);
      expect(find.text('STYLE'), findsOneWidget);
      expect(find.text('ZOOM'), findsOneWidget);
      expect(find.text('TOOLS'), findsOneWidget);
      expect(find.text('VARIAN'), findsOneWidget);

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: const Offset(720, 450));
      await tester.pumpAndSettle();

      for (final key in revealKeys) {
        final finder = find.byKey(key);
        final state = tester.state<CanvasBezelLiquidRevealState>(finder);
        await mouse.moveTo(tester.getCenter(finder));
        await tester.pumpAndSettle();
        expect(state.progress, equals(1.0), reason: '$key expands on hover');
      }

      // Move pointer back into canvas center: all pockets retract smoothly.
      await mouse.moveTo(const Offset(720, 450));
      await tester.pumpAndSettle();
      for (final key in revealKeys) {
        final state = tester.state<CanvasBezelLiquidRevealState>(
          find.byKey(key),
        );
        expect(state.progress, equals(0.0), reason: '$key retracts on exit');
      }
      await mouse.removePointer();
    },
  );

  testWidgets(
    'clicking a bezel bar or bottom toolbar latches it open until empty canvas tap',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        'canvas_always_maximize_bezel_panels': false,
      });
      await pumpBezelCanvas(
        tester,
        size: const Size(1440, 900),
        theme: AppColorTheme.blue,
      );

      final toolbarReveal = find.byKey(
        const ValueKey('canvas-bezel-reveal-bottom-center'),
      );
      final leftReveal = find.byKey(const ValueKey('canvas-bezel-reveal-left'));
      final toolbarState = tester.state<CanvasBezelLiquidRevealState>(
        toolbarReveal,
      );
      final leftState = tester.state<CanvasBezelLiquidRevealState>(leftReveal);

      expect(toolbarState.progress, equals(0.0));
      expect(leftState.progress, equals(0.0));

      // Clicking a tool on bottom toolbar latches it open even after cursor leaves.
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: const Offset(720, 450));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('canvas-toolbar-tool-hand')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('canvas-bezel-toggle-rulers')),
      );
      await tester.pumpAndSettle();

      await mouse.moveTo(const Offset(720, 450));
      await tester.pumpAndSettle();
      expect(toolbarState.isPinned, isTrue);
      expect(toolbarState.progress, equals(1.0));
      expect(leftState.isPinned, isTrue);
      expect(leftState.progress, equals(1.0));

      // Tapping empty canvas collapses all pinned bezel bars smoothly.
      await tester.tapAt(const Offset(720, 450));
      await tester.pumpAndSettle();
      expect(toolbarState.isPinned, isFalse);
      expect(toolbarState.progress, equals(0.0));
      expect(leftState.isPinned, isFalse);
      expect(leftState.progress, equals(0.0));

      await mouse.removePointer();
    },
  );

  testWidgets(
    'canvas search, export center, and theme popups dock flush to bezel pockets instead of screen center',
    (tester) async {
      await pumpBezelCanvas(
        tester,
        size: const Size(1440, 900),
        theme: AppColorTheme.slate,
      );

      // Search opened from top-right bezel docks flush under top-right bezel.
      await tester.tap(find.byKey(const ValueKey('canvas-search')));
      await tester.pumpAndSettle();
      final searchFinder = find.byType(SearchDialog);
      expect(searchFinder, findsOneWidget);
      expect(find.byType(CanvasBezelDockedDialogFrame), findsOneWidget);
      final searchRect = tester.getRect(searchFinder);
      expect(searchRect.top, lessThanOrEqualTo(60.0));
      expect(searchRect.right, greaterThanOrEqualTo(1400.0));
      await tester.tapAt(const Offset(200, 400));
      await tester.pumpAndSettle();
      expect(searchFinder, findsNothing);

      // Export Center opened from right bezel pocket docks beside right bezel rail.
      await tester.tap(
        find.byKey(const ValueKey('canvas-bezel-export-button')),
      );
      await tester.pumpAndSettle();
      final exportFinder = find.byType(ExportCenterDialog);
      expect(exportFinder, findsOneWidget);
      final exportRect = tester.getRect(exportFinder);
      expect(
        exportRect.right,
        greaterThanOrEqualTo(1440 - CanvasBezelMetrics.sidePocketWidth - 16.0),
      );
      expect(exportRect.left, greaterThan(720.0));
      await tester.tapAt(const Offset(200, 400));
      await tester.pumpAndSettle();
      expect(exportFinder, findsNothing);

      // Theme dialog opened from right bezel docks alongside right bezel pocket.
      await tester.tap(find.byKey(const ValueKey('canvas-bezel-theme-button')));
      await tester.pumpAndSettle();
      final dockedTheme = find.byType(UiDialogSurfaceContainer);
      expect(dockedTheme, findsOneWidget);
      expect(tester.getRect(dockedTheme).left, greaterThan(720.0));
      expect(
        tester.getRect(dockedTheme).right,
        greaterThanOrEqualTo(1440 - CanvasBezelMetrics.sidePocketWidth - 16.0),
      );
      await tester.tapAt(const Offset(200, 400));
      await tester.pumpAndSettle();

      // Pages & Navigation opened from right bezel docks alongside right bezel pocket.
      await tester.tap(
        find.byKey(const ValueKey('canvas-bezel-navigation-button')),
      );
      await tester.pumpAndSettle();
      final navDialog = find.byKey(
        const ValueKey('canvas-right-navigation-dialog'),
      );
      expect(navDialog, findsOneWidget);
      expect(find.text('Pages & Navigation'), findsOneWidget);
      expect(tester.getRect(navDialog).left, greaterThan(720.0));
    },
  );

  testWidgets(
    'breadcrumb arrows appear in top-left corner and expanded minimap lifts above toolbar when left studio opens',
    (tester) async {
      await pumpBezelCanvas(
        tester,
        size: const Size(1440, 900),
        theme: AppColorTheme.slate,
      );

      final topLeftLip = find.byKey(
        const ValueKey('canvas-bezel-reveal-top-left'),
      );
      expect(
        find.descendant(
          of: topLeftLip,
          matching: find.byIcon(LucideIcons.chevronRight),
        ),
        findsNWidgets(2),
      );

      // Resize to narrower desktop width where Left Studio + expanded minimap would collide with toolbar.
      tester.view.physicalSize = const Size(1360, 900);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('canvas-bezel-tab-layers')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('canvas-bezel-tab-layers')),
        findsOneWidget,
      );

      final bottomLeftReveal = find.byKey(
        const ValueKey('canvas-bezel-reveal-bottom-left'),
      );
      expect(tester.getRect(bottomLeftReveal).bottom, closeTo(900.0, 1.0));

      // Expanding minimap while Left Studio and Toolbar are open lifts cleanly with zero collision.
      await tester.tap(
        find.byKey(const ValueKey('canvas-minimap-collapsed-frame')),
      );
      await tester.pumpAndSettle();
      final minimapFrame = find.byKey(const ValueKey('canvas-minimap-frame'));
      final dockRect = tester.getRect(
        find.byKey(const ValueKey('canvas-toolbar-sidebar-scroll')),
      );
      expect(minimapFrame, findsOneWidget);
      expect(tester.getRect(minimapFrame).overlaps(dockRect), isFalse);
      expect(
        tester.getRect(minimapFrame).bottom,
        lessThanOrEqualTo(dockRect.top),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'always maximize panels setting keeps all bezel panels expanded even after empty canvas tap',
    (tester) async {
      await pumpBezelCanvas(
        tester,
        size: const Size(1440, 900),
        theme: AppColorTheme.slate,
      );

      const revealKeys = <ValueKey<String>>[
        ValueKey('canvas-bezel-reveal-top-left'),
        ValueKey('canvas-bezel-reveal-top-right'),
        ValueKey('canvas-bezel-reveal-left'),
        ValueKey('canvas-bezel-reveal-right'),
        ValueKey('canvas-bezel-reveal-bottom-left'),
        ValueKey('canvas-bezel-reveal-bottom-center'),
        ValueKey('canvas-bezel-reveal-bottom-right'),
      ];

      // Default keeps all bezel panels expanded even after empty canvas tap.
      for (final key in revealKeys) {
        final state = tester.state<CanvasBezelLiquidRevealState>(
          find.byKey(key),
        );
        expect(state.progress, equals(1.0));
      }

      // Open settings menu and disable always maximize panels.
      await tester.tap(find.byKey(const Key('canvas-settings-menu')));
      await tester.pumpAndSettle();

      final toggle = find.byKey(
        const ValueKey('panel-visibility-always-maximize-panels'),
      );
      expect(toggle, findsOneWidget);
      await tester.ensureVisible(toggle);
      await tester.tap(toggle);
      await tester.pumpAndSettle();

      // Tapping empty canvas collapses bezel panels when always maximize is off.
      await tester.tapAt(const Offset(720, 450));
      await tester.pumpAndSettle();

      for (final key in revealKeys) {
        final state = tester.state<CanvasBezelLiquidRevealState>(
          find.byKey(key),
        );
        expect(state.progress, equals(0.0));
      }

      // Re-enabling always maximize keeps all bezel panels expanded after tap.
      await tester.tap(find.byKey(const Key('canvas-settings-menu')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(toggle);
      await tester.tap(toggle);
      await tester.pumpAndSettle();

      await tester.tapAt(const Offset(720, 450));
      await tester.pumpAndSettle();

      for (final key in revealKeys) {
        final state = tester.state<CanvasBezelLiquidRevealState>(
          find.byKey(key),
        );
        expect(state.progress, equals(1.0));
      }

      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'left studio panel supports drag resize with safe min/max bounds and double-tap reset',
    (tester) async {
      await pumpBezelCanvas(tester, size: const Size(1440, 900));

      await tester.tap(find.byKey(const ValueKey('canvas-bezel-tab-layers')));
      await tester.pumpAndSettle();

      final layersFinder = find.byType(LayersPanel);
      final handleFinder = find.byKey(
        const ValueKey('canvas-left-studio-resize-handle'),
      );
      const bezelInset = CanvasBezelMetrics.thickness;
      expect(layersFinder, findsOneWidget);
      expect(handleFinder, findsOneWidget);
      expect(
        tester.getSize(layersFinder).width,
        closeTo(340.0 - bezelInset, 1.0),
      );

      // Drag right to widen the panel cleanly.
      await tester.drag(handleFinder, const Offset(140, 0));
      await tester.pumpAndSettle();
      final widenedWidth = tester.getSize(layersFinder).width;
      expect(widenedWidth, greaterThan(420.0));
      expect(widenedWidth, lessThan(574.0));

      // Drag further right beyond viewport max bound: clamped safely to 580 px (574 inside bezel).
      await tester.drag(handleFinder, const Offset(400, 0));
      await tester.pumpAndSettle();
      expect(
        tester.getSize(layersFinder).width,
        closeTo(580.0 - bezelInset, 1.0),
      );

      // Resized width persists across studio tabs (Workspace & AI).
      await tester.tap(find.byKey(const ValueKey('studio-tab-workspace')));
      await tester.pumpAndSettle();
      expect(
        tester
            .getSize(find.byKey(const ValueKey('canvas-workspace-panel')))
            .width,
        closeTo(580.0 - bezelInset, 1.0),
      );
      await tester.tap(find.byKey(const ValueKey('studio-tab-ai')));
      await tester.pumpAndSettle();
      expect(
        tester.getSize(find.byKey(const ValueKey('ai-panel-shell'))).width,
        closeTo(580.0 - bezelInset, 1.0),
      );
      await tester.tap(find.byKey(const ValueKey('studio-tab-layers')));
      await tester.pumpAndSettle();

      // Drag left past minimum bound: clamped safely to 260 px (254 inside bezel) with zero overflow.
      await tester.drag(handleFinder, const Offset(-500, 0));
      await tester.pumpAndSettle();
      expect(
        tester.getSize(layersFinder).width,
        closeTo(260.0 - bezelInset, 1.0),
      );

      // Verify Workspace and AI tabs render cleanly at minimum width too.
      await tester.tap(find.byKey(const ValueKey('studio-tab-workspace')));
      await tester.pumpAndSettle();
      expect(
        tester
            .getSize(find.byKey(const ValueKey('canvas-workspace-panel')))
            .width,
        closeTo(260.0 - bezelInset, 1.0),
      );
      await tester.tap(find.byKey(const ValueKey('studio-tab-layers')));
      await tester.pumpAndSettle();

      // Double-tap resets back to the default 340 px width (334 inside bezel).
      final resetCenter = tester.getCenter(handleFinder);
      await tester.tapAt(resetCenter);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tapAt(resetCenter);
      await tester.pumpAndSettle();
      expect(
        tester.getSize(layersFinder).width,
        closeTo(340.0 - bezelInset, 1.0),
      );

      // Widen to max and then shrink viewport to 820x700: width re-clamps safely to preserve canvas space.
      await tester.drag(handleFinder, const Offset(300, 0));
      await tester.pumpAndSettle();
      expect(tester.getSize(layersFinder).width, greaterThan(500.0));

      tester.view.physicalSize = const Size(820, 700);
      await tester.pumpAndSettle();
      final clampedWidth = tester.getSize(layersFinder).width;
      expect(
        clampedWidth,
        lessThanOrEqualTo(
          820.0 - CanvasBezelMetrics.sidePocketWidth - 380.0 - bezelInset + 1.0,
        ),
      );
      expect(clampedWidth, greaterThanOrEqualTo(260.0 - bezelInset - 1.0));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Pages & Navigation places add-page button inline with PAGES and rename/archive/delete inside per-page menu',
    (tester) async {
      await pumpBezelCanvas(tester, size: const Size(1440, 900));

      Future<void> openNavPanel() async {
        await tester.tap(
          find.byKey(const ValueKey('canvas-bezel-navigation-button')),
        );
        await tester.pumpAndSettle();
      }

      await openNavPanel();

      // Header has inline '+' button aligned vertically with 'PAGES'.
      final pagesLabel = find.text('PAGES');
      final newPageButton = find.byKey(
        const ValueKey('canvas-navigation-new-page'),
      );
      expect(pagesLabel, findsOneWidget);
      expect(newPageButton, findsOneWidget);
      expect(
        (tester.getCenter(pagesLabel).dy - tester.getCenter(newPageButton).dy)
            .abs(),
        lessThan(6.0),
      );
      expect(
        tester.getCenter(newPageButton).dx,
        greaterThan(tester.getCenter(pagesLabel).dx),
      );

      // Page CRUD items are no longer mixed into the Navigation section.
      expect(find.text('NAVIGATION & PAGE ACTIONS'), findsNothing);
      expect(find.text('NAVIGATION'), findsOneWidget);
      expect(find.text('SECTIONS'), findsOneWidget);
      expect(find.text('Zoom to content'), findsOneWidget);
      expect(find.text('Viewport bookmarks'), findsOneWidget);
      expect(find.text('Enter focus mode'), findsOneWidget);
      expect(find.text('New page'), findsNothing);
      expect(find.text('Rename current page'), findsNothing);
      expect(find.text('Archive current page'), findsNothing);

      // With only one active page, Archive & Delete are disabled in its '...' menu.
      final firstPageMenu = find.byKey(
        const ValueKey('canvas-navigation-page-actions-page-1'),
      );
      expect(firstPageMenu, findsOneWidget);
      await tester.tap(firstPageMenu);
      await tester.pumpAndSettle();
      expect(find.text('Rename'), findsOneWidget);
      expect(find.text('Archive'), findsOneWidget);
      expect(find.text('Delete'), findsOneWidget);
      final singleArchiveButton = tester.widget<MenuItemButton>(
        find.ancestor(
          of: find.text('Archive'),
          matching: find.byType(MenuItemButton),
        ),
      );
      final singleDeleteButton = tester.widget<MenuItemButton>(
        find.ancestor(
          of: find.text('Delete'),
          matching: find.byType(MenuItemButton),
        ),
      );
      expect(singleArchiveButton.onPressed, isNull);
      expect(singleDeleteButton.onPressed, isNull);

      Future<void> submitNameDialog(String name) async {
        final dialogField = find.descendant(
          of: find.byType(UiDialog),
          matching: find.byType(EditableText),
        );
        expect(dialogField, findsOneWidget);
        await tester.tap(dialogField);
        await tester.pump();
        await tester.enterText(dialogField, name);
        await tester.pump();
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
      }

      // Dismiss menu, then create Page 2 from the inline '+' button.
      await tester.tap(newPageButton, warnIfMissed: false);
      await tester.pumpAndSettle();
      if (find.text('Create canvas page').evaluate().isEmpty) {
        await tester.tap(newPageButton);
        await tester.pumpAndSettle();
      }
      expect(find.text('Create canvas page'), findsOneWidget);
      await submitNameDialog('Page 2');

      // Re-open panel: both Page 1 and Page 2 appear, and Page 1 can be renamed while Page 2 is active.
      await openNavPanel();
      expect(find.text('Page 1'), findsOneWidget);
      expect(find.text('Page 2'), findsOneWidget);
      await tester.tap(firstPageMenu);
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('canvas-navigation-page-rename-page-1')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Rename canvas page'), findsOneWidget);
      await submitNameDialog('Landing');

      // Re-open panel: Page 1 is now 'Landing'; create Page 3 so we can test both Delete and Archive.
      await openNavPanel();
      expect(find.text('Landing'), findsOneWidget);
      expect(find.text('Page 2'), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey('canvas-navigation-new-page')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Create canvas page'), findsOneWidget);
      await submitNameDialog('Page 3');

      // Delete Page 3 via its three-dots menu -> confirmation dialog -> confirmed.
      await openNavPanel();
      expect(find.text('Page 3'), findsOneWidget);
      final page3Menu = find.byWidgetPredicate(
        (w) =>
            w.key is ValueKey<String> &&
            (w.key as ValueKey<String>).value.startsWith(
              'canvas-navigation-page-actions-',
            ) &&
            (w.key as ValueKey<String>).value !=
                'canvas-navigation-page-actions-page-1',
      );
      // Last page menu belongs to Page 3 (sorted by creation order).
      await tester.tap(page3Menu.last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(find.text('Delete "Page 3"?'), findsOneWidget);
      await tester.tap(find.text('Delete page'));
      await tester.pumpAndSettle();

      // Archive Page 2 via its three-dots menu -> only Landing remains.
      await openNavPanel();
      expect(find.text('Page 3'), findsNothing);
      expect(find.text('Page 2'), findsOneWidget);
      await tester.tap(page3Menu.last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Archive'));
      await tester.pumpAndSettle();

      await openNavPanel();
      expect(find.text('Page 2'), findsNothing);
      expect(find.text('Landing'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'left bezel grid button opens grid options popover to toggle visibility, switch grid types, and change spacing',
    (tester) async {
      await pumpBezelCanvas(tester, size: const Size(1440, 900));

      expect(
        find.byKey(const ValueKey('canvas-bezel-grid-options')),
        findsNothing,
      );
      final gridBtn = find.byKey(const ValueKey('canvas-bezel-toggle-grid'));
      expect(gridBtn, findsOneWidget);
      await tester.tap(gridBtn);
      await tester.pumpAndSettle();

      final dialog = find.byKey(const ValueKey('canvas-grid-options-dialog'));
      expect(dialog, findsOneWidget);
      expect(find.text('Canvas grid'), findsOneWidget);
      expect(find.text('Square'), findsOneWidget);
      expect(find.text('Lines'), findsOneWidget);
      expect(find.text('Dots'), findsOneWidget);
      expect(find.text('Crosshair'), findsOneWidget);
      expect(find.text('Major / Minor'), findsOneWidget);
      expect(find.text('Isometric'), findsOneWidget);
      expect(find.text('Pixel (800%+)'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('grid-preset-tile-lines')));
      await tester.pumpAndSettle();
      final container = ProviderScope.containerOf(tester.element(dialog));
      expect(
        container.read(canvasPrecisionProvider('bezel-chrome-test')).gridPreset,
        CanvasGridPreset.lines,
      );

      await tester.tap(find.byKey(const ValueKey('grid-spacing-chip-32')));
      await tester.pumpAndSettle();
      expect(
        container
            .read(canvasPrecisionProvider('bezel-chrome-test'))
            .gridSpacing,
        32,
      );

      await tester.tap(
        find.byKey(const ValueKey('grid-preset-tile-crosshair')),
      );
      await tester.pumpAndSettle();
      expect(
        container.read(canvasPrecisionProvider('bezel-chrome-test')).gridPreset,
        CanvasGridPreset.crosshair,
      );

      await tester.tap(
        find.byKey(const ValueKey('grid-options-visible-switch')),
      );
      await tester.pumpAndSettle();
      expect(
        container
            .read(canvasPrecisionProvider('bezel-chrome-test'))
            .gridVisible,
        isFalse,
      );

      // Opening Precision settings docks it right beside Canvas grid inside the same left bezel panel.
      final openPrecisionBtn = find.byKey(
        const ValueKey('grid-options-open-precision'),
      );
      await tester.ensureVisible(openPrecisionBtn);
      await tester.tap(openPrecisionBtn);
      await tester.pumpAndSettle();
      final embeddedPrecision = find.byKey(
        const ValueKey('canvas-grid-embedded-precision'),
      );
      expect(embeddedPrecision, findsOneWidget);
      expect(find.text('Precision settings'), findsOneWidget);
      expect(find.text('Canvas grid'), findsOneWidget);
      expect(
        tester.getRect(find.text('Canvas grid')).right,
        lessThan(tester.getRect(find.text('Precision settings')).left),
      );
      // Both panels sit side-by-side in the left docked frame (left < 800 on 1440px screen).
      expect(tester.getRect(embeddedPrecision).left, lessThan(450.0));

      // Clicking a spacing chip on the left updates Grid spacing live while Precision settings stays open.
      await tester.tap(find.byKey(const ValueKey('grid-spacing-chip-24')));
      await tester.pumpAndSettle();
      expect(
        container
            .read(canvasPrecisionProvider('bezel-chrome-test'))
            .gridSpacing,
        24,
      );

      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(embeddedPrecision, findsNothing);
      expect(find.text('Canvas grid'), findsOneWidget);
    },
  );
}
