import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/features/drawing_paper/presentation/dialogs/paper_template_dialog.dart';

import '../../test_app.dart';

void main() {
  testWidgets('paper preset dialog and footer fit a compact viewport', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        child: testApp(
          PaperTemplateDialog(onSelected: (_) {}),
          data: AppTheme.darkTheme,
          materialTheme: AppTheme.darkTheme,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final dialog = tester.widget<UiDialog>(find.byType(UiDialog).last);
    expect(dialog.constraints!.maxWidth, 320 - AppSpacing.md * 2);
    expect(dialog.constraints!.maxHeight, 460);
    final dialogRect = tester.getRect(find.byType(UiDialog).last);
    expect(dialogRect.left, greaterThanOrEqualTo(0));
    expect(dialogRect.right, lessThanOrEqualTo(320));
    expect(dialogRect.top, greaterThanOrEqualTo(0));
    expect(dialogRect.bottom, lessThanOrEqualTo(480));
    final createAction = find.text('Create Paper on Canvas');
    await tester.ensureVisible(createAction);
    final actionRect = tester.getRect(createAction);
    expect(actionRect.left, greaterThanOrEqualTo(dialogRect.left));
    expect(actionRect.right, lessThanOrEqualTo(dialogRect.right));
    expect(actionRect.bottom, lessThanOrEqualTo(dialogRect.bottom));
    expect(tester.takeException(), isNull);
  });

  testWidgets('paper preset cards keep finite layout constraints', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1024, 768);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        child: testApp(
          PaperTemplateDialog(onSelected: (_) {}),
          data: AppTheme.darkTheme,
          materialTheme: AppTheme.darkTheme,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final dialogRect = tester.getRect(find.byType(UiDialog).last);
    expect(dialogRect.left, greaterThanOrEqualTo(0));
    expect(dialogRect.right, lessThanOrEqualTo(1024));
    expect(dialogRect.top, greaterThanOrEqualTo(0));
    expect(dialogRect.bottom, lessThanOrEqualTo(768));
    final firstCard = tester.getRect(
      find.bySemanticsLabel(
        'A4 Portrait paper preset. Standard print document (210 x 297 mm)',
      ),
    );
    final secondCard = tester.getRect(
      find.bySemanticsLabel(
        'A4 Landscape paper preset. Standard horizontal print (297 x 210 mm)',
      ),
    );
    final thirdCard = tester.getRect(
      find.bySemanticsLabel(
        'A5 Notebook paper preset. Compact sketchbook format (148 x 210 mm)',
      ),
    );
    expect(secondCard.left, greaterThan(firstCard.right));
    // Grid wraps to multiple columns at wide width; the third card may
    // sit beside the second rather than below the first. Assert row
    // progression: third card starts after first card tops.
    expect(
      thirdCard.top >= firstCard.top,
      isTrue,
      reason: 'third=$thirdCard first=$firstCard',
    );
    expect(thirdCard.left, greaterThanOrEqualTo(dialogRect.left));
    expect(firstCard.left, greaterThanOrEqualTo(dialogRect.left));
    expect(secondCard.right, lessThanOrEqualTo(dialogRect.right));
    expect(thirdCard.right, lessThanOrEqualTo(dialogRect.right));
    expect(find.text('New Drawing Paper'), findsOneWidget);
    expect(
      find.byTooltip('Standard print document (210 x 297 mm)'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('creating paper returns the selected preset payload', (
    tester,
  ) async {
    DrawingPaperPayload? createdPaper;
    tester.view.physicalSize = const Size(1024, 768);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        child: testApp(
          PaperTemplateDialog(onSelected: (payload) => createdPaper = payload),
          data: AppTheme.darkTheme,
          materialTheme: AppTheme.darkTheme,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(
      find.bySemanticsLabel(
        'A4 Landscape paper preset. Standard horizontal print (297 x 210 mm)',
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create Paper on Canvas'));
    await tester.pumpAndSettle();

    expect(createdPaper, isNotNull);
    expect(createdPaper!.presetName, 'A4 Landscape');
    expect(createdPaper!.dpi, 300);
    expect(createdPaper!.pixelWidth, 3508);
    expect(createdPaper!.pixelHeight, 2480);
    expect(createdPaper!.paperColor, Colors.white);
    expect(find.byType(UiDialog), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
