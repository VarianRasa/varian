import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:varian/features/canvas/presentation/widgets/canvas_tool_artwork.dart';
import 'package:varian/features/canvas/presentation/widgets/toolbar.dart';
import 'package:varian/features/canvas/state/tool_provider.dart';

import '../../test_app.dart';

void main() {
  testWidgets(
    'CanvasToolArtwork renders a LucideIcons Icon for every CanvasTool without SVG logos',
    (tester) async {
      await tester.pumpWidget(
        testApp(
          Wrap(
            children: [
              for (final tool in CanvasTool.values)
                CanvasToolArtwork(tool: tool, size: 20),
            ],
          ),
        ),
      );

      expect(find.byType(SvgPicture), findsNothing);
      final icons = tester.widgetList<Icon>(find.byType(Icon)).toList();
      expect(icons.length, CanvasTool.values.length);
      for (final icon in icons) {
        expect(icon.icon?.fontFamily, LucideIcons.navigation.fontFamily);
      }
      final mappedCodePoints = {
        for (final tool in CanvasTool.values)
          CanvasToolArtwork.iconFor(tool).codePoint,
      };
      expect(
        mappedCodePoints.length,
        CanvasTool.values.length,
        reason: 'Every CanvasTool must map to a unique distinctive icon',
      );
    },
  );

  testWidgets(
    'CanvasToolbar preserves upward hover-lift and scale animation on Lucide tool icons',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          child: testApp(
            const Scaffold(
              body: Stack(
                children: [
                  Positioned.fill(
                    child: CanvasToolbar(
                      aiActive: false,
                      showCollaborationTools: true,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final rectToolFinder = find.byKey(
        const ValueKey('canvas-toolbar-tool-rectangle'),
      );
      expect(rectToolFinder, findsOneWidget);

      AnimatedSlide readSlide() => tester.widget<AnimatedSlide>(
        find.descendant(
          of: rectToolFinder,
          matching: find.byType(AnimatedSlide),
        ),
      );
      AnimatedScale readScale() => tester.widget<AnimatedScale>(
        find.descendant(
          of: rectToolFinder,
          matching: find.byType(AnimatedScale),
        ),
      );

      // Resting state: no lift, scale 1.0
      expect(readSlide().offset, Offset.zero);
      expect(readScale().scale, 1.0);

      // Hover over the tool button: lifts upward (negative dy) and scales up.
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(tester.getCenter(rectToolFinder));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(readSlide().offset.dy, lessThan(0));
      expect(readScale().scale, greaterThan(1.0));

      // Select and Hand stay classic static icons (no hover-lift AnimatedSlide).
      final selectToolFinder = find.byKey(
        const ValueKey('canvas-toolbar-tool-select'),
      );
      final handToolFinder = find.byKey(
        const ValueKey('canvas-toolbar-tool-hand'),
      );
      expect(
        find.descendant(
          of: selectToolFinder,
          matching: find.byType(AnimatedSlide),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: handToolFinder,
          matching: find.byType(AnimatedSlide),
        ),
        findsNothing,
      );
    },
  );

  testWidgets(
    'CanvasToolbar shows left/right scroll buttons when category tools overflow and scrolls on tap',
    (tester) async {
      tester.view.physicalSize = const Size(380, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          child: testApp(
            const Scaffold(
              body: Stack(
                children: [
                  Positioned.fill(
                    child: CanvasToolbar(
                      aiActive: false,
                      showCollaborationTools: true,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Default mode ('shapes') has > 8 tools, so scroll arrow buttons appear.
      final leftBtn = find.byKey(const ValueKey('canvas-toolbar-scroll-left'));
      final rightBtn = find.byKey(
        const ValueKey('canvas-toolbar-scroll-right'),
      );
      expect(leftBtn, findsOneWidget);
      expect(rightBtn, findsOneWidget);

      final scrollFinder = find.byKey(
        const ValueKey('canvas-toolbar-tools-scroll'),
      );
      final scrollController = tester
          .widget<SingleChildScrollView>(scrollFinder)
          .controller!;
      expect(scrollController.offset, 0.0);

      // Tap right button -> scrolls forward to reveal more tools.
      await tester.tap(rightBtn);
      await tester.pumpAndSettle();
      expect(scrollController.offset, greaterThan(0.0));

      // Tap left button -> scrolls back toward start.
      await tester.tap(leftBtn);
      await tester.pumpAndSettle();
      expect(scrollController.offset, 0.0);
    },
  );
}
