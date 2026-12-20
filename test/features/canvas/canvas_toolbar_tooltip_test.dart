import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/features/canvas/presentation/widgets/toolbar.dart';
import 'package:varian/features/canvas/state/pinned_tools_provider.dart';
import 'package:varian/features/canvas/state/tool_provider.dart';
import '../../test_app.dart';

void main() {
  testWidgets(
    'CanvasToolbar tooltips appear immediately at 0ms on hover and dismiss cleanly',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          child: testApp(
            const Stack(
              children: [
                Positioned.fill(child: SizedBox.shrink()),
                CanvasToolbar(),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await gesture.addPointer(location: Offset.zero);
      addTearDown(gesture.removePointer);

      final handToolFinder = find.byKey(
        const ValueKey('canvas-toolbar-tool-hand'),
      );
      expect(handToolFinder, findsOneWidget);

      await gesture.moveTo(tester.getCenter(handToolFinder));
      // Pump a single frame with zero delay: tooltip must appear at 0ms.
      await tester.pump();

      expect(find.textContaining('Pan'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await gesture.moveTo(const Offset(10, 10));
      await tester.pump();

      expect(find.textContaining('Pan'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'CanvasToolbar unifies core tools into 1 category dock with horizontal flyouts & studio switcher',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: testApp(
            const Stack(
              children: [
                Positioned.fill(child: SizedBox.shrink()),
                CanvasToolbar(showCollaborationTools: true),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Unified Canvas dock shows only the 5 default pinned tools.
      for (final expectedTool in const [
        'frame',
        'rectangle',
        'arrow',
        'text',
        'stickyNote',
      ]) {
        expect(
          find.byKey(ValueKey('canvas-toolbar-tool-$expectedTool')),
          findsOneWidget,
          reason: 'Expected default pinned Canvas dock tool $expectedTool',
        );
      }

      // Unpinned tools & sub-variants do not clutter the primary dock by default.
      for (final unpinnedTool in const [
        'drawingPaper',
        'connector',
        'colorSwatch',
        'tableGrid',
        'chart',
        'mindMap',
        'poll',
      ]) {
        expect(
          find.byKey(ValueKey('canvas-toolbar-tool-$unpinnedTool')),
          findsNothing,
          reason: 'Expected $unpinnedTool to stay hidden until pinned',
        );
      }

      // Right-side lottery drum switcher displays active mode and hosts all 6 studios in its menu.
      expect(
        find.byKey(const ValueKey('workspace-studio-tab-canvas')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('workspace-studio-step-prev')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('workspace-studio-step-next')),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const ValueKey('workspace-studio-drum-menu')),
      );
      await tester.pumpAndSettle();
      for (final label in const [
        'Canvas',
        'Drawing Studio',
        'Motion Studio',
        'Dev Studio',
        'Canva & Decks',
        'Atelier',
      ]) {
        expect(find.text(label), findsOneWidget);
      }
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      // Tapping unified Arrow directly activates CanvasTool.arrow without opening a flyout.
      await tester.tap(find.byKey(const ValueKey('canvas-toolbar-tool-arrow')));
      await tester.pumpAndSettle();
      expect(find.text('ARROWS & CONNECTORS'), findsNothing);
      expect(
        find.byKey(const ValueKey('canvas-toolbar-flyout-tool-connector')),
        findsNothing,
      );
      expect(container.read(activeToolProvider), CanvasTool.arrow);

      // Pinning Board & Planning adds tableGrid to the dock and reveals its flyout.
      container.read(pinnedToolsProvider.notifier).pin(CanvasTool.tableGrid);
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('canvas-toolbar-tool-tableGrid')),
      );
      await tester.pumpAndSettle();
      expect(find.text('BOARDS & PLANNING'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('canvas-toolbar-flyout-tool-timeline')),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'CanvasToolbar flyout panels center directly above the toolbar dock',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(pinnedToolsProvider.notifier)
        ..pin(CanvasTool.tableGrid)
        ..pin(CanvasTool.chart);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: testApp(
            const Stack(
              children: [
                Positioned.fill(child: SizedBox.shrink()),
                CanvasToolbar(showCollaborationTools: true),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey('canvas-toolbar-tool-tableGrid')),
      );
      await tester.pumpAndSettle();

      final dockRect = tester.getRect(
        find.byKey(const ValueKey('canvas-toolbar-sidebar-scroll')),
      );
      final flyout = find.byKey(const ValueKey('canvas-toolbar-flyout-scroll'));
      final panel = find
          .ancestor(of: flyout, matching: find.byType(AppFloatingBar))
          .first;
      final panelRect = tester.getRect(panel);

      expect(panelRect.center.dx, closeTo(dockRect.center.dx, 2.0));
      expect(panelRect.bottom, lessThanOrEqualTo(dockRect.top));

      // Switch directly to Chart tool and verify no Charts flyout opens.
      await tester.tap(find.byKey(const ValueKey('canvas-toolbar-tool-chart')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('canvas-toolbar-flyout-scroll')),
        findsNothing,
      );
      expect(find.text('CHART TYPES'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
