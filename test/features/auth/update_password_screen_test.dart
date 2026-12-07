import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/features/auth/presentation/update_password_screen.dart';
import 'package:varian/features/auth/state/auth_provider.dart';
import 'package:varian/app/theme.dart';

import '../../test_app.dart';

class _FakeAuthService extends AuthService {
  _FakeAuthService() : super(null);

  @override
  Future<void> updatePassword(String password) async {}
}

void main() {
  testWidgets('recovery route icon uses the compact control token', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(child: testApp(const UpdatePasswordScreen())),
    );
    await tester.pumpAndSettle();

    expect(
      tester.widget<Icon>(find.byIcon(LucideIcons.lock)).size,
      AppControlSize.compact,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('marks both recovery fields as newly created passwords', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(child: testApp(const UpdatePasswordScreen())),
    );
    await tester.pumpAndSettle();

    final password = tester.widget<EditableText>(
      find.descendant(
        of: find.byKey(const ValueKey('update-password-field')),
        matching: find.byType(EditableText),
      ),
    );
    final confirmation = tester.widget<EditableText>(
      find.descendant(
        of: find.byKey(const ValueKey('update-password-confirmation')),
        matching: find.byType(EditableText),
      ),
    );

    expect(password.autofillHints, contains(AutofillHints.newPassword));
    expect(confirmation.autofillHints, contains(AutofillHints.newPassword));
  });

  testWidgets('validates password confirmation locally', (tester) async {
    await tester.pumpWidget(
      ProviderScope(child: testApp(const UpdatePasswordScreen())),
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
      ProviderScope(child: testApp(const UpdatePasswordScreen())),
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

    expect(
      find.text('Password must be at least 8 characters.'),
      findsOneWidget,
    );

    await tester.enterText(
      find.byKey(const ValueKey('update-password-field')),
      'abcdefgh',
    );
    await tester.enterText(
      find.byKey(const ValueKey('update-password-confirmation')),
      'abcdefgh',
    );
    await tester.tap(find.byKey(const ValueKey('update-password-submit')));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Use at least 8 characters including letters and numbers or symbols.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('clears handled recovery return paths after update', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'auth_return_path': '/project/recovery-target',
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [authServiceProvider.overrideWithValue(_FakeAuthService())],
        child: testApp(const UpdatePasswordScreen()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('update-password-field')),
      'new-password-123',
    );
    await tester.enterText(
      find.byKey(const ValueKey('update-password-confirmation')),
      'new-password-123',
    );
    await tester.tap(find.byKey(const ValueKey('update-password-submit')));
    await tester.pumpAndSettle();

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('auth_return_path'), '/project/recovery-target');
    expect(
      find.text('Password updated. Your workspace is ready.'),
      findsOneWidget,
    );
  });
}
