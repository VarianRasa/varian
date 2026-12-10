import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/features/auth/presentation/auth_template_showcase.dart';

import '../../test_app.dart';

void main() {
  testWidgets('compact template showcase scrolls and selects accessibly', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final semantics = tester.ensureSemantics();

    const showcase = ValueKey('standalone-auth-template-showcase');
    await tester.pumpWidget(
      testApp(
        const Align(
          alignment: Alignment.topLeft,
          child: AuthTemplateShowcase(compact: true, key: showcase),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final showcaseFinder = find.byKey(showcase);
    final showcaseSize = find
        .descendant(of: showcaseFinder, matching: find.byType(SizedBox))
        .first;
    expect(tester.getSize(showcaseSize), const Size(320, 94));

    final flowchart = find.byKey(const ValueKey('auth-template-flowchart'));
    final scroller = find.descendant(
      of: showcaseFinder,
      matching: find.byType(Scrollable),
    );
    await tester.scrollUntilVisible(flowchart, 80, scrollable: scroller);
    await tester.pumpAndSettle();

    final flowchartVisual = find
        .descendant(of: flowchart, matching: find.byType(AnimatedContainer))
        .last;
    final flowchartRect = tester.getRect(flowchartVisual);
    expect(flowchartRect.left, greaterThanOrEqualTo(0));
    expect(flowchartRect.right, lessThanOrEqualTo(320));
    expect(find.byTooltip('Flowchart'), findsOneWidget);
    await tester.tap(flowchart);
    await tester.pumpAndSettle();

    final flowchartSemantics = tester.getSemantics(
      find.byKey(const ValueKey('auth-template-flowchart-semantics')),
    );
    expect(flowchartSemantics.flagsCollection.isButton, isTrue);
    expect(flowchartSemantics.flagsCollection.isSelected, Tristate.isTrue);
    expect(flowchartSemantics.label, contains('Flowchart template'));
    semantics.dispose();
    expect(tester.takeException(), isNull);
  });

  testWidgets('large-text RTL compact showcase stays within its viewport', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      testApp(
        Builder(
          builder: (context) => Directionality(
            textDirection: TextDirection.rtl,
            child: MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(2)),
              child: const Align(
                alignment: Alignment.topLeft,
                child: AuthTemplateShowcase(
                  compact: true,
                  key: ValueKey('large-text-auth-template-showcase'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final showcase = find.byKey(
      const ValueKey('large-text-auth-template-showcase'),
    );
    final showcaseSize = find
        .descendant(of: showcase, matching: find.byType(SizedBox))
        .first;
    final showcaseHeight = tester.getSize(showcaseSize).height;
    expect(showcaseHeight, greaterThan(94));
    final heading = find.text('START WITH A TEMPLATE');
    expect(heading, findsOneWidget);
    final headingText = tester.widget<Text>(heading);
    expect(headingText.maxLines, isNull);
    expect(headingText.overflow, isNull);
    final headingBounds = tester.getRect(heading);
    expect(headingBounds.left, greaterThanOrEqualTo(0));
    expect(headingBounds.right, lessThanOrEqualTo(320));
    final moodboard = tester.getRect(
      find.byKey(const ValueKey('auth-template-moodboard')),
    );
    expect(moodboard.top, greaterThanOrEqualTo(0));
    expect(moodboard.bottom, lessThanOrEqualTo(showcaseHeight));
    expect(tester.takeException(), isNull);
  });
}
