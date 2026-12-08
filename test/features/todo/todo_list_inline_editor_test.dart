import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/widgets/todo_list_inline_editor.dart';

import '../../test_app.dart';

void main() {
  testWidgets(
    'inline editor follows shadcn app tokens and preserves legacy color fields on Save',
    (tester) async {
      TodoListPayload? saved;
      const editorKey = ValueKey('theme-aware-todo-editor');
      final payload = TodoListPayload(
        title: 'Checklist',
        items: [TodoItem(id: 'one', text: 'Existing')],
        backgroundColor: Colors.red,
        accentColor: Colors.green,
        borderColor: Colors.yellow,
      );
      final editor = TodoListInlineEditor(
        key: editorKey,
        payload: payload,
        onSave: (value) => saved = value,
        onCancel: () {},
      );

      await tester.pumpWidget(
        testApp(
          SizedBox(width: 360, height: 520, child: editor),
          colorTheme: AppColorTheme.slate,
          materialTheme: AppTheme.themeForPalette(
            AppColorTheme.slate,
            brightness: Brightness.light,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final lightTokens = AppTokens.of(tester.element(find.byKey(editorKey)));
      final lightSurface = tester.widget<UiSurface>(
        find
            .descendant(
              of: find.byKey(editorKey),
              matching: find.byType(UiSurface),
            )
            .first,
      );
      expect(lightSurface.color, lightTokens.panel);
      expect(lightSurface.borderColor, lightTokens.panelBorder);
      expect(find.byType(UiTextField), findsNWidgets(3));
      expect(find.byType(UiCheckbox), findsOneWidget);
      expect(tester.widget<UiCheckbox>(find.byType(UiCheckbox)).value, isFalse);

      await tester.pumpWidget(
        testApp(
          SizedBox(width: 360, height: 520, child: editor),
          colorTheme: AppColorTheme.blue,
          materialTheme: AppTheme.themeForPalette(
            AppColorTheme.blue,
            brightness: Brightness.dark,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final darkTokens = AppTokens.of(tester.element(find.byKey(editorKey)));
      final darkSurface = tester.widget<UiSurface>(
        find
            .descendant(
              of: find.byKey(editorKey),
              matching: find.byType(UiSurface),
            )
            .first,
      );
      expect(darkSurface.color, darkTokens.panel);
      expect(darkSurface.color, isNot(lightSurface.color));

      await tester.enterText(
        find.descendant(
          of: find.byKey(const ValueKey('todo-inline-title')),
          matching: find.byType(EditableText),
        ),
        'Theme aware',
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(saved, isNotNull);
      expect(saved!.title, 'Theme aware');
      expect(saved!.backgroundColor, payload.backgroundColor);
      expect(saved!.accentColor, payload.accentColor);
      expect(saved!.borderColor, payload.borderColor);
    },
  );

  testWidgets(
    'inline editor saves title, tasks, completion and filter settings',
    (tester) async {
      TodoListPayload? saved;
      await tester.pumpWidget(
        testApp(
          SizedBox(
            width: 360,
            height: 520,
            child: TodoListInlineEditor(
              payload: TodoListPayload(
                items: [TodoItem(id: 'one', text: 'Existing')],
              ),
              onSave: (payload) => saved = payload,
              onCancel: () {},
            ),
          ),
        ),
      );

      await tester.enterText(
        find.descendant(
          of: find.byKey(const ValueKey('todo-inline-title')),
          matching: find.byType(EditableText),
        ),
        'Launch',
      );
      await tester.tap(find.byType(UiCheckbox).first);
      await tester.enterText(
        find.descendant(
          of: find.byKey(const ValueKey('todo-inline-item-one')),
          matching: find.byType(EditableText),
        ),
        'Ship release',
      );
      await tester.tap(find.byTooltip('Add task'));
      await tester.enterText(
        find.descendant(
          of: find.byKey(const ValueKey('todo-inline-new-item')),
          matching: find.byType(EditableText),
        ),
        'Verify build',
      );
      await tester.tap(find.byTooltip('Add task'));
      await tester.tap(find.text('Save'));

      expect(saved, isNotNull);
      expect(saved!.title, 'Launch');
      expect(saved!.items.map((item) => item.text), [
        'Ship release',
        'Verify build',
      ]);
      expect(saved!.items.first.isDone, isTrue);
      expect(saved!.filterMode, 'all');
    },
  );

  testWidgets('compact selected card keeps editor controls within bounds', (
    tester,
  ) async {
    await tester.pumpWidget(testApp(const SizedBox.shrink()));
    await tester.pumpWidget(
      testApp(
        SizedBox(
          width: 216.2,
          height: 160,
          child: TodoListInlineEditor(
            payload: TodoListPayload(
              title: 'Design Review Checklist',
              items: [
                TodoItem(id: 'one', text: 'Contrast'),
                TodoItem(id: 'two', text: 'Type'),
                TodoItem(id: 'three', text: 'Touch targets'),
              ],
            ),
            onSave: (_) {},
            onCancel: () {},
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('cancel discards draft and remove task updates saved list', (
    tester,
  ) async {
    var cancelled = false;
    TodoListPayload? saved;
    await tester.pumpWidget(
      testApp(
        SizedBox(
          width: 360,
          height: 520,
          child: TodoListInlineEditor(
            payload: TodoListPayload(
              items: [
                TodoItem(id: 'one', text: 'First'),
                TodoItem(id: 'two', text: 'Second'),
              ],
            ),
            onSave: (payload) => saved = payload,
            onCancel: () => cancelled = true,
          ),
        ),
      ),
    );

    await tester.tap(find.byTooltip('Remove task 1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    expect(cancelled, isTrue);
    expect(saved, isNull);

    await tester.tap(find.text('Save'));
    expect(saved!.items.map((item) => item.text), ['Second']);
  });
}
