import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:varian/data/remote/supabase_app_config.dart';
import 'package:varian/data/remote/supabase_service.dart';
import 'package:varian/features/auth/presentation/auth_screen.dart';
import 'package:varian/features/auth/state/auth_provider.dart';

import '../../test_app.dart';

void main() {
  testWidgets('shows the canvas auth page without developer config fields', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [supabaseClientProvider.overrideWithValue(null)],
        child: testForuiApp(const AuthScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Sign in to your canvas'), findsOneWidget);
    expect(
      find.text('Configure a Supabase URL and publishable key'),
      findsNothing,
    );
    expect(find.text('Continue with Google'), findsOneWidget);
    expect(find.text('SIGN IN'), findsOneWidget);
  });

  testWidgets('labels Google OAuth as signup in signup mode', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [supabaseClientProvider.overrideWithValue(null)],
        child: testForuiApp(const AuthScreen()),
      ),
    );
    await tester.pumpAndSettle();

    final signupLink = find.text('CREATE ACCOUNT').last;
    await tester.ensureVisible(signupLink);
    await tester.tap(signupLink);
    await tester.pumpAndSettle();

    expect(find.text('Sign up with Google'), findsOneWidget);
    expect(find.text('Continue with Google'), findsNothing);
  });

  test('maps backend auth errors to safe user-facing messages', () {
    expect(
      AuthService.friendlyError('Invalid login credentials'),
      'Incorrect email or password.',
    );
    expect(
      AuthService.friendlyError('Email not confirmed'),
      'Confirm your email address before signing in.',
    );
    expect(
      AuthService.friendlyError(
        'For security purposes, you can only request this after 60 seconds',
      ),
      'Too many attempts. Try again in a moment.',
    );
    expect(
      AuthService.friendlyError('Password reset rate limit exceeded (429)'),
      'Too many attempts. Try again in a moment.',
    );
    expect(
      AuthService.retryAfter(
        'For security purposes, you can only request this after 60 seconds',
      ),
      const Duration(seconds: 60),
    );
  });

  test('checks Supabase initialization safely before client setup', () {
    expect(() => isSupabaseInitialized(), returnsNormally);
  });

  test('uses the publisher Supabase defaults without build flags', () {
    expect(SupabaseAppConfig.url, 'https://jnpxpylzzskaukgwhuzg.supabase.co');
    expect(SupabaseAppConfig.publishableKey, startsWith('sb_publishable_'));
    expect(SupabaseAppConfig.publishableKey, isNot(contains('service_role')));
  });
}
