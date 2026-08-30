import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/features/drawing_paper/presentation/dialogs/paper_template_dialog.dart';

import '../../test_app.dart';

void main() {
  testWidgets('paper preset cards keep finite layout constraints', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1024, 768);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      testForuiApp(
        PaperTemplateDialog(onSelected: (_) {}),
        data: AppTheme.darkForui,
        materialTheme: AppTheme.darkTheme,
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('New Drawing Paper'), findsOneWidget);
  });
}
