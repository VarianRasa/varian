import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:varian/features/auth/presentation/update_password_screen.dart';

import '../../test_app.dart';

void main() {
  testWidgets('validates password confirmation locally', (tester) async {
    await tester.pumpWidget(
      ProviderScope(child: testForuiApp(const UpdatePasswordScreen())),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('update-password-field')),
      'new-password-123',
    );
    await tester.enterText(
      find.byKey(const ValueKey('update-password-confirmation')),
      'different-password',
    );
    await tester.tap(find.byKey(const ValueKey('update-password-submit')));
    await tester.pumpAndSettle();

    expect(find.text('Passwords do not match.'), findsOneWidget);
  });

  testWidgets('rejects weak passwords before cloud work', (tester) async {
    await tester.pumpWidget(
      ProviderScope(child: testForuiApp(const UpdatePasswordScreen())),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('update-password-field')),
      'short',
    );
    await tester.enterText(
      find.byKey(const ValueKey('update-password-confirmation')),
      'short',
    );
    await tester.tap(find.byKey(const ValueKey('update-password-submit')));
    await tester.pumpAndSettle();

    expect(find.text('Password must be at least 8 characters.'), findsOneWidget);
  });
}
