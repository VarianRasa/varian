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
    'CanvasToolArtwork keeps classic Lucide icons for select/hand and custom illustrations for all other tools',
    (tester) async {
      await tester.pumpWidget(
        testApp(
          Wrap(
            children: [
              for (final tool in CanvasTool.values)
                CanvasToolArtwork(tool: tool, size: 24),
            ],
          ),
        ),
      );

      expect(find.byType(SvgPicture), findsNothing);
      final artworks = tester
          .widgetList<CanvasToolArtwork>(find.byType(CanvasToolArtwork))
          .toList();
      expect(artworks.length, CanvasTool.values.length);

      // Select & Hand stay classic Lucide icons.
      expect(
        find.descendant(
          of: find.byType(CanvasToolArtwork),
          matching: find.byType(Icon),
        ),
        findsNWidgets(2),
      );
      expect(find.byIcon(LucideIcons.navigation), findsOneWidget);
      expect(find.byIcon(LucideIcons.hand), findsOneWidget);

      // All remaining tools render procedural CustomPaint instrument illustrations.
      expect(
        find.descendant(
          of: find.byType(CanvasToolArtwork),
          matching: find.byType(CustomPaint),
        ),
        findsNWidgets(CanvasTool.values.length - 2),
      );

      final mappedCodePoints = {
        for (final tool in CanvasTool.values)
          CanvasToolArtwork.iconFor(tool).codePoint,
      };
      expect(
        mappedCodePoints.length,
        CanvasTool.values.length,
        reason: 'Every CanvasTool still maps to unique icon metadata',
      );
    },
  );

  testWidgets(
    'CanvasToolbar elevates selected instruments higher without a circular background pill while keeping classic select/hand',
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

      AnimatedSlide readSlide(Finder finder) => tester.widget<AnimatedSlide>(
        find.descendant(of: finder, matching: find.byType(AnimatedSlide)),
      );
      AnimatedContainer readContainer(Finder finder) =>
          tester.widget<AnimatedContainer>(
            find
                .descendant(
                  of: finder,
                  matching: find.byType(AnimatedContainer),
                )
                .first,
          );

      final restingDy = readSlide(rectToolFinder).offset.dy;
      final viewportBottom = tester
          .getRect(find.byKey(const ValueKey('canvas-toolbar-tools-viewport')))
          .bottom;
      final rectArtworkFinder = find.descendant(
        of: rectToolFinder,
        matching: find.byType(CanvasToolArtwork),
      );
      // At rest, artwork extends well below the bottom dock rim (half-cropped).
      expect(
        tester.getRect(rectArtworkFinder).bottom,
        greaterThan(viewportBottom + 24.0),
      );

      // Hover lifts upward above resting dy while keeping lower half cropped.
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(tester.getCenter(rectToolFinder));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 220));
      expect(readSlide(rectToolFinder).offset.dy, lessThan(restingDy));
      expect(
        tester.getRect(rectArtworkFinder).bottom,
        greaterThan(viewportBottom + 20.0),
      );

      // Tapping selects rectangle: rises cleanly higher without a circular pill highlight behind it
      // and STILL remains half-embedded/cropped into the bottom dock rim.
      await tester.tap(rectToolFinder);
      await tester.pumpAndSettle();
      final selectedDy = readSlide(rectToolFinder).offset.dy;
      expect(selectedDy, lessThan(restingDy));
      expect(
        tester.getRect(rectArtworkFinder).bottom,
        greaterThan(viewportBottom + 18.0),
      );
      final rectDecor =
          readContainer(rectToolFinder).decoration as BoxDecoration;
      expect(rectDecor.color, Colors.transparent);
      expect(rectDecor.border, isNull);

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
