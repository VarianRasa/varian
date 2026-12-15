import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/features/canvas/presentation/widgets/moodboard_fan.dart';

void main() {
  int opens = 0;
  Widget example({bool reduced = false}) => MaterialApp(
    home: Scaffold(
      body: Center(
        child: MediaQuery(
          data: MediaQueryData(disableAnimations: reduced),
          child: SizedBox(
            width: reduced ? 300 : 720,
            height: reduced ? 310 : 460,
            child: MoodboardFan(
              label: 'Open collection',
              cards: List.generate(7, (i) => Center(child: Text('Page $i'))),
              cover: const Center(child: Text('Cover')),
              onOpen: () => opens++,
            ),
          ),
        ),
      ),
    ),
  );

  testWidgets(
    'hover fans six sheets from the stack and can reverse mid-flight',
    (tester) async {
      await tester.pumpWidget(example());
      final cover = find.text('Cover');
      final resting = tester.getCenter(cover);
      expect(find.text('Page 6'), findsNothing);
      final pointer = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await pointer.addPointer(location: Offset.zero);
      addTearDown(pointer.removePointer);
      await pointer.moveTo(resting);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      final moving = tester.getCenter(cover);
      expect(moving.dx, lessThan(resting.dx));
      await pointer.moveTo(Offset.zero);
      await tester.pump();
      expect(tester.getCenter(cover), moving);
      await tester.pumpAndSettle();
      expect(tester.getCenter(cover), resting);
    },
  );

  testWidgets('compact touch preview respects reduced motion and opens once', (
    tester,
  ) async {
    opens = 0;
    await tester.pumpWidget(example(reduced: true));
    await tester.tap(find.byIcon(Icons.layers_outlined));
    await tester.pump();
    final first = tester.getCenter(find.text('Page 0'));
    final last = tester.getCenter(find.text('Page 5'));
    expect(last.dx - first.dx, greaterThan(100));
    expect(last.dy - first.dy, greaterThan(80));
    expect(opens, 0);
    await tester.tap(find.byType(MoodboardFan));
    expect(opens, 1);
    await tester.pumpAndSettle();
  });

  testWidgets('keyboard focus previews and Enter opens', (tester) async {
    opens = 0;
    await tester.pumpWidget(example());
    final cover = find.text('Cover');
    final resting = tester.getCenter(cover);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(tester.getCenter(cover).dx, lessThan(resting.dx));
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(opens, 1);
    await tester.pumpAndSettle();
  });
}
