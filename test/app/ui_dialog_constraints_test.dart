import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/app/responsive.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import '../test_app.dart';

void main() {
  testWidgets(
    'UiDialog caps stretched dialogs cleanly instead of spanning full viewport width',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        testApp(
          Builder(
            builder: (context) => Scaffold(
              body: Column(
                children: [
                  UiButton(
                    onPressed: () {
                      showUiDialog<void>(
                        context: context,
                        builder: (_) => UiDialog(
                          semanticsLabel: 'Default width dialog',
                          builder: (_, style) => Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  'Compact Modal',
                                  style: style.titleTextStyle,
                                ),
                                const SizedBox(height: 12),
                                const UiTextField(label: 'Room ID'),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                    child: const Text('Open default'),
                  ),
                  UiButton(
                    onPressed: () {
                      showUiDialog<void>(
                        context: context,
                        builder: (dialogContext) => UiDialog(
                          semanticsLabel: 'Explicit wide dialog',
                          constraints: AppResponsive.dialogConstraints(
                            dialogContext,
                            maxWidth: 720,
                          ),
                          builder: (_, style) => const SizedBox(
                            width: 720,
                            height: 200,
                            child: Text('Wide content'),
                          ),
                        ),
                      );
                    },
                    child: const Text('Open wide'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open default'));
      await tester.pumpAndSettle();
      final defaultRect = tester.getRect(find.byType(UiDialog));
      expect(defaultRect.width, lessThanOrEqualTo(492));
      expect(defaultRect.width, lessThan(600));

      Navigator.of(tester.element(find.byType(UiDialog))).pop();
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open wide'));
      await tester.pumpAndSettle();
      final wideRect = tester.getRect(find.byType(UiDialog));
      expect(wideRect.width, greaterThan(680));
    },
  );
}
