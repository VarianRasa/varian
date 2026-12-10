import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:varian/domain/models/collaboration.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_context_menu_primitives.dart';
import 'package:varian/features/collaboration/presentation/widgets/comment_metadata_ui.dart';

import 'test_app.dart';

Finder _focusableAncestor(Finder descendant) {
  return find.ancestor(
    of: descendant,
    matching: find.byType(FocusableActionDetector),
  );
}

Future<void> _focusAndActivate(
  WidgetTester tester,
  Finder focusable,
  LogicalKeyboardKey key,
) async {
  final matches = focusable.evaluate().toList();
  expect(matches, isNotEmpty, reason: 'FocusableActionDetector missing');
  final widget = matches
      .map((e) => e.widget)
      .whereType<FocusableActionDetector>()
      .firstWhere((w) => w.focusNode != null);
  widget.focusNode!.requestFocus();
  widget.focusNode!.requestFocus();
  await tester.pumpAndSettle();
  await tester.sendKeyEvent(key);
  await tester.pumpAndSettle();
}

CanvasComment _comment({List<String> labels = const ['copy']}) {
  return CanvasComment(
    id: 'comment-1',
    authorId: 'author-1',
    authorName: 'Amber Otter 01',
    text: 'Review',
    x: 0,
    y: 0,
    createdAt: DateTime.utc(2026, 9, 13),
    labels: labels,
  );
}

void main() {
  testWidgets('CanvasMenuBackButton is keyboard-focusable and Enter taps', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      testApp(
        Row(
          children: [CanvasMenuBackButton(title: 'Back', onTap: () => taps++)],
        ),
      ),
    );
    await tester.pumpAndSettle();

    final back = find.text('Back');
    expect(back, findsOneWidget);
    final wrappers = _focusableAncestor(back);
    expect(wrappers, findsWidgets);
    await _focusAndActivate(tester, wrappers, LogicalKeyboardKey.enter);
    expect(taps, 1);

    // Tap still works (fresh tree, tap path).
    await tester.pumpWidget(
      testApp(
        Row(
          children: [CanvasMenuBackButton(title: 'Back', onTap: () => taps++)],
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();
    expect(taps, 2);
  });

  testWidgets('CanvasMenuBackButton announces a button semantics label', (
    tester,
  ) async {
    await tester.pumpWidget(
      testApp(
        Row(
          children: [CanvasMenuBackButton(title: 'Shapes', onTap: () {})],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel(RegExp('Back: Shapes')), findsWidgets);
  });

  testWidgets('comment remove-label is keyboard-focusable and Enter removes', (
    tester,
  ) async {
    CanvasComment? updated;
    await tester.pumpWidget(
      ProviderScope(
        child: testApp(
          CommentMetadataPanel(
            comment: _comment(),
            readOnly: false,
            onChanged: (value) => updated = value,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('copy'), findsOneWidget);

    final chip = find.byKey(const ValueKey('comment-label-copy'));
    expect(chip, findsOneWidget);
    // The remove affordance lives inside the chip; its nearest focusable
    // ancestor (the chip subtree) must exist after the fix.
    final wrappers = _focusableAncestor(
      find.descendant(of: chip, matching: find.byType(GestureDetector)),
    );
    expect(wrappers, findsWidgets);
    await _focusAndActivate(tester, wrappers, LogicalKeyboardKey.enter);
    expect(updated?.normalizedLabels, isEmpty);
  });

  testWidgets('comment remove-label tap still removes (regression guard)', (
    tester,
  ) async {
    CanvasComment? updated;
    await tester.pumpWidget(
      ProviderScope(
        child: testApp(
          CommentMetadataPanel(
            comment: _comment(labels: const ['copy', 'review']),
            readOnly: false,
            onChanged: (value) => updated = value,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final chip = find.byKey(const ValueKey('comment-label-review'));
    await tester.tap(
      find.descendant(of: chip, matching: find.byType(GestureDetector)).first,
    );
    await tester.pumpAndSettle();
    expect(updated?.normalizedLabels, ['copy']);
  });

  testWidgets('read-only comment shows labels without remove affordance', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        child: testApp(
          CommentMetadataPanel(
            comment: _comment(),
            readOnly: true,
            onChanged: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final chip = find.byKey(const ValueKey('comment-label-copy'));
    expect(chip, findsOneWidget);
    expect(
      find.descendant(of: chip, matching: find.byType(GestureDetector)),
      findsNothing,
    );
  });
}
