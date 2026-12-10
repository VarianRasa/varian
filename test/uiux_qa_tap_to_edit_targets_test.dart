import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/media/inline_rich_description_box.dart';
import 'package:varian/features/media/map_location_preview.dart';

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
  await tester.pumpAndSettle();
  await tester.sendKeyEvent(key);
  await tester.pumpAndSettle();
}

Widget _mapHost(MapPayload payload, {ValueChanged<MapPayload>? onUpdate}) {
  return testApp(
    SizedBox(
      width: 420,
      height: 420,
      child: MapLocationPreview(payload: payload, onUpdatePayload: onUpdate),
    ),
  );
}

void main() {
  testWidgets('map description placeholder is focusable, tap and Enter edit', (
    tester,
  ) async {
    String? updatedDescription;
    await tester.pumpWidget(
      _mapHost(
        MapPayload(showDescription: true),
        onUpdate: (next) => updatedDescription = next.description,
      ),
    );
    await tester.pumpAndSettle();

    final placeholder = find.byKey(
      const Key('map-card-description-placeholder'),
    );
    expect(placeholder, findsOneWidget);

    final wrappers = _focusableAncestor(placeholder);
    expect(wrappers, findsWidgets);
    await _focusAndActivate(tester, wrappers, LogicalKeyboardKey.enter);
    expect(
      find.byKey(const Key('map-card-description-editor')),
      findsOneWidget,
    );
    expect(updatedDescription, isNull);

    // Blur submits (existing behavior).
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
  });

  testWidgets('map description text (non-empty) activates with Space', (
    tester,
  ) async {
    await tester.pumpWidget(
      _mapHost(MapPayload(description: 'Saved note'), onUpdate: (_) {}),
    );
    await tester.pumpAndSettle();

    final text = find.byKey(const Key('map-card-description-text'));
    expect(text, findsOneWidget);
    final wrappers = _focusableAncestor(text);
    expect(wrappers, findsWidgets);
    await _focusAndActivate(tester, wrappers, LogicalKeyboardKey.space);
    expect(
      find.byKey(const Key('map-card-description-editor')),
      findsOneWidget,
    );
  });

  testWidgets('rich description placeholder is focusable, tap and Enter edit', (
    tester,
  ) async {
    String? submitted;
    Widget host() {
      return testApp(
        SizedBox(
          width: 320,
          child: InlineRichDescriptionBox(
            description: null,
            onSubmitDescription: (value) => submitted = value,
          ),
        ),
      );
    }

    await tester.pumpWidget(host());
    await tester.pumpAndSettle();

    final placeholder = find.byKey(const Key('rich-desc-placeholder'));
    expect(placeholder, findsOneWidget);
    final wrappers = _focusableAncestor(placeholder);
    expect(wrappers, findsWidgets);

    // Tap still works.
    await tester.tap(placeholder);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('rich-desc-editor')), findsOneWidget);
    expect(submitted, isNull);

    // Cancel edit with Escape (existing editor affordance) back to view mode.
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    final placeholder2 = find.byKey(const Key('rich-desc-placeholder'));
    expect(placeholder2, findsOneWidget);
    final wrappers2 = _focusableAncestor(placeholder2);
    expect(wrappers2, findsWidgets);
    await _focusAndActivate(tester, wrappers2, LogicalKeyboardKey.enter);
    expect(find.byKey(const Key('rich-desc-editor')), findsOneWidget);
  });

  testWidgets('read-only rich description stays static (no focus affordance)', (
    tester,
  ) async {
    await tester.pumpWidget(
      testApp(
        const SizedBox(
          width: 320,
          child: InlineRichDescriptionBox(
            description: 'Read only text',
            readOnly: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('rich-desc-text')), findsOneWidget);
    expect(
      _focusableAncestor(find.byKey(const Key('rich-desc-text'))),
      findsNothing,
    );
  });

  testWidgets(
    'non-editable map description stays static (no focus affordance)',
    (tester) async {
      await tester.pumpWidget(_mapHost(MapPayload(description: 'Saved note')));
      await tester.pumpAndSettle();
      final text = find.byKey(const Key('map-card-description-text'));
      expect(text, findsOneWidget);
      expect(_focusableAncestor(text), findsNothing);
    },
  );
}
