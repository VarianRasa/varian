import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:varian/app/theme.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/widgets/spinner_wheel_inline_editor.dart';

void main() {
  testWidgets('edits wheel title and options, adds and removes options', (
    tester,
  ) async {
    var payload = SpinnerWheelPayload(
      segments: const ['Tea', 'Coffee', 'Water'],
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => SizedBox(
              width: 480,
              height: 520,
              child: SpinnerWheelInlineEditor(
                payload: payload,
                onChanged: (value) => setState(() => payload = value),
                onSave: () {},
                onCancel: () {},
              ),
            ),
          ),
        ),
      ),
    );

    await tester.enterText(
      find.byKey(const ValueKey('spinner-inline-title')),
      'Lunch picker',
    );
    await tester.pump();
    expect(payload.title, 'Lunch picker');

    await tester.enterText(
      find.byKey(const ValueKey('spinner-inline-option-1')),
      'Espresso',
    );
    await tester.pump();
    expect(payload.segments[1], 'Espresso');

    await tester.tap(find.byTooltip('Add option'));
    await tester.pump();
    expect(payload.segments, hasLength(4));
    expect(find.byTooltip('Delete option 4'), findsOneWidget);
    final deleteIcon = tester.widget<Icon>(
      find.descendant(
        of: find.byTooltip('Delete option 4'),
        matching: find.byType(Icon),
      ),
    );
    expect(deleteIcon.icon, LucideIcons.trash2);

    await tester.tap(find.byTooltip('Delete option 4'));
    await tester.pump();
    expect(payload.segments, hasLength(3));
  });
}
