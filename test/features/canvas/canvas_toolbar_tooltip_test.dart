import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/features/canvas/presentation/widgets/toolbar.dart';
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
    'CanvasToolbar groups shapes, links, planning, workshop, and media tools into flyout panels',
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

      // Design dock shows 5 compact tools (Frame, Shapes group, Links group, Text, Color Swatch).
      expect(
        find.byKey(const ValueKey('canvas-toolbar-tool-frame')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('canvas-toolbar-tool-rectangle')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('canvas-toolbar-tool-arrow')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('canvas-toolbar-tool-text')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('canvas-toolbar-tool-colorSwatch')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('canvas-toolbar-tool-ellipse')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('canvas-toolbar-tool-connector')),
        findsNothing,
      );

      // Tapping Shapes opens the horizontal SHAPES flyout and picking Ellipse updates the dock icon.
      await tester.tap(
        find.byKey(const ValueKey('canvas-toolbar-tool-rectangle')),
      );
      await tester.pumpAndSettle();
      expect(find.text('SHAPES'), findsOneWidget);
      final rectChip = tester.getRect(
        find.byKey(const ValueKey('canvas-toolbar-flyout-tool-rectangle')),
      );
      final ellipseChip = tester.getRect(
        find.byKey(const ValueKey('canvas-toolbar-flyout-tool-ellipse')),
      );
      expect(ellipseChip.left, greaterThanOrEqualTo(rectChip.right));
      expect(ellipseChip.center.dy, closeTo(rectChip.center.dy, 1.0));
      await tester.tap(
        find.byKey(const ValueKey('canvas-toolbar-flyout-tool-ellipse')),
      );
      await tester.pumpAndSettle();

      expect(container.read(activeToolProvider), CanvasTool.ellipse);
      expect(
        find.byKey(const ValueKey('canvas-toolbar-tool-ellipse')),
        findsOneWidget,
      );

      // Diagram & Plan hides mindMap/mermaid/aiFlowNode from dock and groups Structure.
      await tester.tap(
        find.byKey(const ValueKey('canvas-toolbar-mode-target-diagram_plan')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('canvas-toolbar-tool-diagramShape')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('canvas-toolbar-tool-chart')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('canvas-toolbar-tool-tableGrid')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('canvas-toolbar-tool-mathNode')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('canvas-toolbar-tool-mindMap')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('canvas-toolbar-tool-timeline')),
        findsNothing,
      );

      // Workshop/Collab groups Sticky & Cards and Activities.
      await tester.tap(
        find.byKey(
          const ValueKey('canvas-toolbar-mode-target-workshop_collab'),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('canvas-toolbar-tool-stickyNote')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('canvas-toolbar-tool-comment')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('canvas-toolbar-tool-poll')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('canvas-toolbar-tool-flipCard')),
        findsNothing,
      );

      // Dev & Media groups Docs & Dev, Media, and Files & Embeds.
      await tester.tap(
        find.byKey(const ValueKey('canvas-toolbar-mode-target-dev_media')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('canvas-toolbar-tool-document')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('canvas-toolbar-tool-image')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('canvas-toolbar-tool-linkCard')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('canvas-toolbar-tool-codeBlock')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('canvas-toolbar-tool-videoCard')),
        findsNothing,
      );
    },
  );

  testWidgets(
    'CanvasToolbar flyout panels center directly above the toolbar dock',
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
                CanvasToolbar(showCollaborationTools: true),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey('canvas-toolbar-mode-target-diagram_plan')),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey('canvas-toolbar-tool-diagramShape')),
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

      // Switch directly to Chart tool during AnimatedSwitcher transition and verify no Charts flyout opens.
      await tester.tap(find.byKey(const ValueKey('canvas-toolbar-tool-chart')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.takeException(), isNull);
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
