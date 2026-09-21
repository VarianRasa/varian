import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:varian/app/supabase_bootstrap.dart';
import 'package:varian/data/remote/supabase_app_config.dart';
import 'package:varian/data/remote/supabase_service.dart';
import 'package:varian/features/auth/presentation/auth_screen.dart';
import 'package:varian/features/auth/state/auth_provider.dart';
import 'package:varian/features/auth/state/auth_recovery.dart';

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

  testWidgets('keeps local validation available when cloud bootstrap failed', (
    tester,
  ) async {
    final bootstrap = SupabaseBootstrapController(initialize: () async {})
      ..markUnavailable();
    final auth = AuthService(null, bootstrap: bootstrap);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          supabaseClientProvider.overrideWithValue(null),
          authServiceProvider.overrideWithValue(auth),
        ],
        child: testForuiApp(const AuthScreen()),
      ),
    );
    await tester.pumpAndSettle();

    final submit = find.text('SIGN IN');
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();

    expect(find.text('Enter a valid email address.'), findsOneWidget);
    expect(find.text('Authentication is unavailable right now.'), findsNothing);
    bootstrap.dispose();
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
    expect(
      AuthService.friendlyError('The password recovery link has expired'),
      'This link is expired or invalid. Request a new one.',
    );
    expect(
      AuthService.friendlyError('Authentication is unavailable right now.'),
      'Authentication is unavailable right now. Local projects remain available.',
    );
  });

  test('checks Supabase initialization safely before client setup', () {
    expect(() => isSupabaseInitialized(), returnsNormally);
  });

  test('keeps reset cooldown state across AuthScreen instances', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final first = container.read(passwordResetCooldownProvider);
    final start = DateTime(2026, 9, 18, 12);

    expect(first.tryStart(now: start), isTrue);
    expect(container.read(passwordResetCooldownProvider), same(first));
    expect(first.remainingAt(start), const Duration(seconds: 30));
  });

  test('uses the publisher Supabase defaults without build flags', () {
    expect(SupabaseAppConfig.url, 'https://jnpxpylzzskaukgwhuzg.supabase.co');
    expect(SupabaseAppConfig.publishableKey, startsWith('sb_publishable_'));
    expect(SupabaseAppConfig.publishableKey, isNot(contains('service_role')));
  });
}
