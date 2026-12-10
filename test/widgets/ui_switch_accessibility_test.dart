import 'dart:ui' show SemanticsAction, Tristate;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/app/widgets/ui_primitives.dart';

import '../test_app.dart';

void main() {
  testWidgets('labeled UiSwitch exposes one named switch control', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    var value = false;
    Widget buildSwitch() => testApp(
      UiSwitch(
        label: const Text('Reduced motion'),
        value: value,
        onChange: (nextValue) => value = nextValue,
      ),
    );

    await tester.pumpWidget(buildSwitch());

    final switchSemantics = find.bySemanticsLabel('Reduced motion');
    expect(switchSemantics, findsOneWidget);
    var data = tester.getSemantics(switchSemantics);
    expect(data.flagsCollection.isToggled, Tristate.isFalse);
    expect(data.flagsCollection.isButton, isFalse);
    expect(data.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);

    tester.semantics.tap(find.semantics.byLabel('Reduced motion'));
    expect(value, isTrue);
    await tester.pumpWidget(buildSwitch());
    data = tester.getSemantics(switchSemantics);
    expect(data.flagsCollection.isToggled, Tristate.isTrue);

    await tester.tap(find.text('Reduced motion'));
    await tester.pumpWidget(buildSwitch());

    expect(value, isFalse);
    data = tester.getSemantics(switchSemantics);
    expect(data.flagsCollection.isToggled, Tristate.isFalse);
    semantics.dispose();
  });

  testWidgets('sibling switch labels are announced once', (tester) async {
    final semantics = tester.ensureSemantics();

    await tester.pumpWidget(
      testApp(
        Row(
          children: [
            const Expanded(child: ExcludeSemantics(child: Text('Drop Shadow'))),
            UiSwitch(
              semanticsLabel: 'Drop Shadow',
              value: false,
              onChange: (_) {},
            ),
          ],
        ),
      ),
    );

    final switchNode = find.semantics.byLabel('Drop Shadow');
    expect(switchNode, findsOneWidget);
    expect(
      switchNode.evaluate().single.getSemanticsData().label,
      'Drop Shadow',
    );
    expect(find.text('Drop Shadow'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('labeled UiSwitch lays out in a row with unbounded children', (
    tester,
  ) async {
    await tester.pumpWidget(
      testApp(
        SizedBox(
          width: 166,
          child: Column(
            children: [
              Row(
                children: [
                  UiSwitch(
                    label: const Text('Drop Shadow'),
                    value: false,
                    onChange: (_) {},
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
  });
}
