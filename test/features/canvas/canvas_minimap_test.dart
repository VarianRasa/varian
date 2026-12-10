import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart' hide Viewport;
import 'package:varian/app/theme.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/viewport.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_minimap.dart';

void main() {
  CanvasNode node({String id = 'node'}) => CanvasNode(
    id: id,
    type: NodeType.rectangle,
    x: 100,
    y: 100,
    width: 120,
    height: 80,
    payload: ShapePayload(),
  );

  Widget host({
    required VoidCallback onFit,
    required ValueChanged<Offset> onCenter,
    bool collapsed = false,
    double width = 260,
    double height = 200,
  }) {
    return MaterialApp(
      home: AppThemeScope(
        data: AppTheme.lightTheme,
        child: Scaffold(
          body: SizedBox(
            width: width,
            height: height,
            child: CanvasMinimap(
              nodes: [node()],
              viewport: const Viewport(),
              canvasSize: const Size(800, 600),
              initiallyCollapsed: collapsed,
              onViewportCenterChanged: onCenter,
              onFit: onFit,
              onZoomIn: () {},
              onZoomOut: () {},
              onReset: () {},
            ),
          ),
        ),
      ),
    );
  }

  Future<TestGesture> hoverMinimap(WidgetTester tester) async {
    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(location: Offset.zero);
    addTearDown(gesture.removePointer);
    final frameRect = tester.getRect(
      find.byKey(const ValueKey('canvas-minimap-frame')),
    );
    await gesture.moveTo(frameRect.center);
    await tester.pumpAndSettle();
    return gesture;
  }

  testWidgets('renders minimap and hides controls until hovered', (
    tester,
  ) async {
    Offset? center;
    await tester.pumpWidget(
      host(onFit: () {}, onCenter: (value) => center = value),
    );

    expect(find.text('MINIMAP'), findsOneWidget);
    expect(
      tester.widget<Text>(find.text('MINIMAP')).style?.fontSize,
      AppTypography.metadataSize,
    );
    expect(find.byTooltip('Zoom in canvas'), findsOneWidget);
    expect(find.byTooltip('Zoom out canvas'), findsOneWidget);
    final controls = find.byKey(const ValueKey('canvas-minimap-controls'));
    expect(tester.widget<AnimatedOpacity>(controls).opacity, 0.0);

    final frame = tester.widget<DecoratedBox>(
      find.byKey(const ValueKey('canvas-minimap-frame')),
    );
    final frameBorder = (frame.decoration as BoxDecoration).border! as Border;
    expect(frameBorder.top.width, AppBorder.thin);
    // Live theme panelBorder from the host's AppThemeScope light theme
    // (shadcn-derived), not the legacy AppTokens.light constant.
    final frameContext = tester.element(
      find.byKey(const ValueKey('canvas-minimap-frame')),
    );
    expect(frameBorder.top.color, frameContext.appTokens.panelBorder);

    final mouse = await hoverMinimap(tester);
    expect(tester.widget<AnimatedOpacity>(controls).opacity, 1.0);

    await mouse.moveTo(const Offset(500, 500));
    await tester.pumpAndSettle();
    expect(tester.widget<AnimatedOpacity>(controls).opacity, 0.0);

    await tester.tapAt(const Offset(220, 150));
    await tester.pump();
    expect(center, isNotNull);
  });

  testWidgets('fit control calls callback on hover and collapse can expand', (
    tester,
  ) async {
    var fitCalls = 0;
    await tester.pumpWidget(host(onFit: () => fitCalls++, onCenter: (_) {}));

    final mouse = await hoverMinimap(tester);

    // Controls start at opacity 0 but remain in the tree inside a
    // horizontal scroll view; ensureVisible scrolls the Fit button into
    // the viewport before tapping (warnIfMissed tap landed on the
    // obscuring AnimatedOpacity layer and never fired onPressed).
    await tester.ensureVisible(find.byTooltip('Fit canvas content'));
    await tester.pumpAndSettle();
    await mouse.moveTo(tester.getCenter(find.byTooltip('Fit canvas content')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Fit canvas content'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(fitCalls, 1);

    final collapseControl = find.byTooltip('Collapse minimap');
    await tester.ensureVisible(collapseControl);
    await tester.pumpAndSettle();
    await mouse.moveTo(tester.getCenter(collapseControl));
    await tester.pumpAndSettle();
    expect(collapseControl.hitTestable(), findsOneWidget);
    await tester.tap(collapseControl);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byTooltip('Expand minimap'), findsOneWidget);
    final collapsedFrame = tester.widget<DecoratedBox>(
      find.byKey(const ValueKey('canvas-minimap-collapsed-frame')),
    );
    expect(
      ((collapsedFrame.decoration as BoxDecoration).border! as Border)
          .top
          .width,
      AppBorder.thin,
    );

    await tester.tap(find.byTooltip('Expand minimap'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('MINIMAP'), findsOneWidget);
  });

  testWidgets('touch layouts keep minimap controls visible and reachable', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var fitCalls = 0;
    await tester.pumpWidget(
      host(onFit: () => fitCalls++, onCenter: (_) {}, width: 320),
    );

    final controls = find.byKey(const ValueKey('canvas-minimap-controls'));
    expect(tester.widget<AnimatedOpacity>(controls).opacity, 1.0);
    final fitControl = find.byTooltip('Fit canvas content');
    expect(fitControl.hitTestable(), findsOneWidget);
    await tester.tap(fitControl);
    expect(fitCalls, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('dragging viewport reports more than one center', (tester) async {
    final centers = <Offset>[];
    await tester.pumpWidget(host(onFit: () {}, onCenter: centers.add));

    final map = find.text('MINIMAP');
    final rect = tester.getRect(map);
    await tester.dragFrom(rect.center, rect.center + const Offset(20, 10));
    await tester.pump();

    expect(centers.length, greaterThanOrEqualTo(2));
  });
  testWidgets('arrow keys pan minimap by ten percent of viewport', (
    tester,
  ) async {
    final centers = <Offset>[];
    await tester.pumpWidget(host(onFit: () {}, onCenter: centers.add));

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();

    expect(centers, [const Offset(480, 300)]);
  });

  testWidgets('narrow minimap scrolls 44px targets without overflow', (
    tester,
  ) async {
    var fitCalls = 0;
    await tester.pumpWidget(
      host(onFit: () => fitCalls++, onCenter: (_) {}, width: 104, height: 70),
    );

    for (final tooltip in [
      'Zoom out canvas',
      'Zoom in canvas',
      'Fit canvas content',
      'Reset canvas view',
      'Collapse minimap',
    ]) {
      final control = find.byTooltip(tooltip);
      expect(control, findsOneWidget);
      expect(
        tester.getSize(control),
        const Size(
          AppControlSize.minimumHitTarget,
          AppControlSize.minimumHitTarget,
        ),
      );
    }
    await hoverMinimap(tester);
    final fitControl = find.byTooltip('Fit canvas content');
    await tester.ensureVisible(fitControl);
    await tester.pumpAndSettle();
    await tester.tap(fitControl);
    await tester.pump();
    expect(fitCalls, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('minimap toolbar hides below its minimum target height', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(onFit: () {}, onCenter: (_) {}, width: 104, height: 43),
    );

    expect(find.byTooltip('Zoom in canvas'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'collapsed minimap tooltip does not leak Expand minimap onto root semantics',
    (tester) async {
      final semantics = tester.ensureSemantics();

      await tester.pumpWidget(
        host(onFit: () {}, onCenter: (_) {}, collapsed: true),
      );
      await tester.pump();

      expect(find.byTooltip('Expand minimap'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Expand minimap. Current zoom 100%'),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('Expand minimap'), findsNothing);
      expect(tester.takeException(), isNull);
      semantics.dispose();
    },
  );

  group('smart minimap auto-collapse, pin, and start view', () {
    Widget smartHost({
      required List<CanvasNode> nodes,
      bool autoCollapseWhenEmpty = true,
      bool isPinned = false,
      ValueChanged<bool>? onPinnedChanged,
      VoidCallback? onJumpToStartView,
      VoidCallback? onSetStartView,
    }) {
      return MaterialApp(
        home: AppThemeScope(
          data: AppTheme.lightTheme,
          child: Scaffold(
            body: SizedBox(
              width: 280,
              height: 200,
              child: CanvasMinimap(
                nodes: nodes,
                viewport: const Viewport(),
                canvasSize: const Size(800, 600),
                autoCollapseWhenEmpty: autoCollapseWhenEmpty,
                isPinned: isPinned,
                onPinnedChanged: onPinnedChanged,
                onJumpToStartView: onJumpToStartView,
                onSetStartView: onSetStartView,
                onViewportCenterChanged: (_) {},
                onFit: () {},
                onZoomIn: () {},
                onZoomOut: () {},
                onReset: () {},
              ),
            ),
          ),
        ),
      );
    }

    testWidgets(
      'autoCollapseWhenEmpty collapses when empty and expands when nodes arrive',
      (tester) async {
        await tester.pumpWidget(smartHost(nodes: const []));
        expect(find.byTooltip('Expand minimap'), findsOneWidget);
        expect(find.text('MINIMAP'), findsNothing);

        await tester.pumpWidget(smartHost(nodes: [node()]));
        await tester.pump();
        expect(find.text('MINIMAP'), findsOneWidget);
      },
    );

    testWidgets('stays expanded when empty if isPinned is true', (
      tester,
    ) async {
      await tester.pumpWidget(smartHost(nodes: const [], isPinned: true));
      expect(find.text('MINIMAP'), findsOneWidget);
      expect(find.byTooltip('Expand minimap'), findsNothing);
    });

    testWidgets('pin toggle invokes onPinnedChanged with toggled value', (
      tester,
    ) async {
      final pinChanges = <bool>[];
      await tester.pumpWidget(
        smartHost(
          nodes: [node()],
          isPinned: false,
          onPinnedChanged: pinChanges.add,
        ),
      );

      final mouse = await hoverMinimap(tester);
      final pinButton = find.byKey(const ValueKey('minimap-pin-toggle'));
      expect(pinButton, findsOneWidget);
      expect(find.byTooltip('Pin minimap'), findsOneWidget);

      await tester.ensureVisible(pinButton);
      await tester.pumpAndSettle();
      await mouse.moveTo(tester.getCenter(pinButton));
      await tester.pumpAndSettle();
      await tester.tap(pinButton);
      await tester.pump();
      expect(pinChanges, [true]);

      await tester.pumpWidget(
        smartHost(
          nodes: [node()],
          isPinned: true,
          onPinnedChanged: pinChanges.add,
        ),
      );
      await tester.pump();
      expect(find.byTooltip('Unpin minimap'), findsOneWidget);
      await tester.tap(pinButton);
      await tester.pump();
      expect(pinChanges, [true, false]);
    });

    testWidgets('start view button triggers jump or set callbacks', (
      tester,
    ) async {
      var setCalls = 0;
      var jumpCalls = 0;

      await tester.pumpWidget(
        smartHost(nodes: [node()], onSetStartView: () => setCalls++),
      );
      final mouse = await hoverMinimap(tester);
      final startViewButton = find.byKey(const ValueKey('minimap-start-view'));
      expect(startViewButton, findsOneWidget);
      expect(find.byTooltip('Set start view'), findsOneWidget);

      await tester.ensureVisible(startViewButton);
      await tester.pumpAndSettle();
      await mouse.moveTo(tester.getCenter(startViewButton));
      await tester.pumpAndSettle();
      await tester.tap(startViewButton);
      await tester.pump();
      expect(setCalls, 1);

      await tester.pumpWidget(
        smartHost(nodes: [node()], onJumpToStartView: () => jumpCalls++),
      );
      await tester.pump();
      expect(find.byTooltip('Jump to start view'), findsOneWidget);
      await tester.tap(startViewButton);
      await tester.pump();
      expect(jumpCalls, 1);
    });

    testWidgets('unpinning while empty re-collapses cleanly', (tester) async {
      await tester.pumpWidget(smartHost(nodes: const [], isPinned: true));
      expect(find.text('MINIMAP'), findsOneWidget);

      await tester.pumpWidget(smartHost(nodes: const [], isPinned: false));
      await tester.pump();
      expect(find.byTooltip('Expand minimap'), findsOneWidget);
      expect(find.text('MINIMAP'), findsNothing);

      // Adding nodes afterwards still auto-expands because it was auto-collapsed.
      await tester.pumpWidget(smartHost(nodes: [node()], isPinned: false));
      await tester.pump();
      expect(find.text('MINIMAP'), findsOneWidget);
    });

    testWidgets(
      'flipping autoCollapseWhenEmpty from true to false expands an auto-collapsed minimap',
      (tester) async {
        await tester.pumpWidget(
          smartHost(nodes: const [], autoCollapseWhenEmpty: true),
        );
        expect(find.byTooltip('Expand minimap'), findsOneWidget);
        expect(find.text('MINIMAP'), findsNothing);

        await tester.pumpWidget(
          smartHost(nodes: const [], autoCollapseWhenEmpty: false),
        );
        await tester.pump();
        expect(find.text('MINIMAP'), findsOneWidget);
        expect(find.byTooltip('Expand minimap'), findsNothing);
      },
    );
  });
}
