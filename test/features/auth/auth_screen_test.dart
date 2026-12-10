import 'dart:convert';

import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:varian/app/responsive.dart';
import 'package:varian/app/localization/app_localizations.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/supabase_bootstrap.dart';
import 'package:varian/data/remote/supabase_app_config.dart';
import 'package:varian/data/remote/supabase_service.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/features/auth/presentation/auth_screen.dart';
import 'package:varian/features/auth/state/auth_provider.dart';
import 'package:varian/features/auth/state/auth_recovery.dart';

import '../../test_app.dart';

class _SuccessfulAuthService extends AuthService {
  _SuccessfulAuthService() : super(null);

  bool didSignIn = false;
  bool didSignUp = false;
  String? resentEmail;
  bool signupSession = true;

  @override
  bool get canAttempt => true;

  @override
  Future<void> signIn({required String email, required String password}) async {
    didSignIn = true;
  }

  @override
  Future<bool> signUp({required String email, required String password}) async {
    didSignUp = true;
    return signupSession;
  }

  @override
  Future<void> resendSignupConfirmation(String email) async {
    resentEmail = email.trim();
  }
}

class _MemoryGotrueAsyncStorage extends GotrueAsyncStorage {
  final Map<String, String> _store = <String, String>{};

  @override
  Future<String?> getItem({required String key}) async => _store[key];

  @override
  Future<void> removeItem({required String key}) async {
    _store.remove(key);
  }

  @override
  Future<void> setItem({required String key, required String value}) async {
    _store[key] = value;
  }
}

void main() {
  testWidgets('default Blueprint auth page matches its visual baseline', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await loadVarianGoldenAssets(tester);
    const key = ValueKey('auth-blueprint-visual-baseline');

    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: ProviderScope(
          overrides: [supabaseClientProvider.overrideWithValue(null)],
          child: testApp(
            const AuthScreen(),
            materialTheme: AppTheme.themeForPalette(AppColorTheme.blueprint),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Sign in to your canvas'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await expectLater(
      find.byKey(key),
      matchesGoldenFile('goldens/auth_blueprint.png'),
    );
  }, tags: ['golden']);

  testWidgets('shows the canvas auth page without developer config fields', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [supabaseClientProvider.overrideWithValue(null)],
        child: testApp(const AuthScreen()),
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
    expect(
      find.byKey(const ValueKey('auth-template-showcase')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('auth-template-moodboard')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('auth-template-storyboard')),
      findsOneWidget,
    );
  });

  testWidgets(
    'auth fields expose their visible labels to assistive technology',
    (tester) async {
      final semantics = tester.ensureSemantics();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [supabaseClientProvider.overrideWithValue(null)],
          child: testApp(const AuthScreen()),
        ),
      );
      await tester.pumpAndSettle();

      final fields = find.byType(EditableText);
      expect(fields, findsNWidgets(2));
      expect(tester.getSemantics(fields.at(0)).label, contains('Email'));
      expect(tester.getSemantics(fields.at(1)).label, contains('Password'));
      semantics.dispose();
    },
  );

  testWidgets('focused auth fields keep a single visible label', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [supabaseClientProvider.overrideWithValue(null)],
        child: testApp(const AuthScreen()),
      ),
    );
    await tester.pumpAndSettle();

    final emailFieldFinder = find.byType(UiTextField).first;
    expect(
      tester.getSize(emailFieldFinder).height,
      greaterThanOrEqualTo(AppControlSize.minimumHitTarget),
    );
    final emailField = tester.widget<UiTextField>(emailFieldFinder);
    expect(emailField.label, 'Email');
    expect(emailField.hint, isNull);
    expect(
      find.descendant(of: emailFieldFinder, matching: find.text('Email')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'template card names and categories remain available in tooltips',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [supabaseClientProvider.overrideWithValue(null)],
          child: testApp(const AuthScreen()),
        ),
      );
      await tester.pumpAndSettle();

      final moodboard = find.byKey(const ValueKey('auth-template-moodboard'));
      expect(moodboard, findsOneWidget);
      expect(find.byTooltip('Moodboard'), findsOneWidget);
      expect(find.byTooltip('Visual direction'), findsOneWidget);
      expect(
        tester.getSemantics(moodboard).label,
        contains('Moodboard template'),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('canvas showcase allows selecting a built-in template', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [supabaseClientProvider.overrideWithValue(null)],
        child: testApp(const AuthScreen()),
      ),
    );
    await tester.pumpAndSettle();

    final storyboard = find.byKey(const ValueKey('auth-template-storyboard'));
    expect(storyboard, findsOneWidget);
    await tester.ensureVisible(storyboard);
    await tester.pumpAndSettle();
    await tester.tap(storyboard);
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: storyboard,
        matching: find.byIcon(LucideIcons.circleCheck),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('auth canvas and card remain within compact and wide viewports', (
    tester,
  ) async {
    ProviderScope app() => ProviderScope(
      overrides: [supabaseClientProvider.overrideWithValue(null)],
      child: testApp(const AuthScreen()),
    );

    Future<void> pumpAtSize(Size size) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
    }

    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpAtSize(const Size(320, 480));

    final compactCanvas = find.byKey(const ValueKey('auth-template-showcase'));
    expect(compactCanvas, findsOneWidget);
    expect(tester.getSize(compactCanvas).height, 94);
    final authContext = tester.element(find.byType(AuthScreen));
    expect(
      find.byTooltip(CreativeStudioLocalizations.of(authContext).appTitle),
      findsOneWidget,
    );
    final compactCanvasRect = tester.getRect(compactCanvas);
    expect(compactCanvasRect.left, greaterThanOrEqualTo(0));
    expect(compactCanvasRect.right, lessThanOrEqualTo(320));

    final authCardTitle = find.text('Sign in to your canvas');
    final authCard = find.ancestor(
      of: authCardTitle,
      matching: find.byType(UiSurface),
    );
    final compactCardRect = tester.getRect(authCard.first);
    expect(compactCardRect.left, greaterThanOrEqualTo(0));
    expect(compactCardRect.right, lessThanOrEqualTo(320));
    await tester.ensureVisible(authCardTitle);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('SIGN IN'));
    await tester.pumpAndSettle();
    final compactSubmit = tester.getRect(find.text('SIGN IN'));
    expect(compactSubmit.left, greaterThanOrEqualTo(0));
    expect(compactSubmit.right, lessThanOrEqualTo(320));
    expect(compactSubmit.bottom, lessThanOrEqualTo(480));

    await pumpAtSize(const Size(1280, 900));
    final wideCanvas = find.byKey(const ValueKey('auth-template-showcase'));
    expect(wideCanvas, findsOneWidget);
    expect(tester.getSize(wideCanvas).height, 124);
    final wideCard = find.ancestor(
      of: find.text('Sign in to your canvas'),
      matching: find.byType(UiSurface),
    );
    final wideCardRect = tester.getRect(wideCard.first);
    expect(wideCardRect.left, greaterThanOrEqualTo(0));
    expect(wideCardRect.right, lessThanOrEqualTo(1280));
    expect(wideCardRect.top, greaterThanOrEqualTo(0));
    expect(wideCardRect.bottom, lessThanOrEqualTo(900));
    expect(tester.takeException(), isNull);
  });
  testWidgets('auth footer reflows at narrow width with large text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [supabaseClientProvider.overrideWithValue(null)],
        child: testApp(
          Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(2)),
              child: const AuthScreen(),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final footer = find.byKey(const ValueKey('auth-footer'));
    expect(footer, findsOneWidget);
    await tester.ensureVisible(footer);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('New to Creative Workstation?'), findsOneWidget);
    expect(find.text('CREATE ACCOUNT'), findsOneWidget);
  });
  testWidgets('password reset remains reachable at compact large text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [supabaseClientProvider.overrideWithValue(null)],
        child: testApp(
          Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(2)),
              child: const AuthScreen(),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final forgotPassword = find.text('Forgot password?');
    await tester.ensureVisible(forgotPassword);
    await tester.pumpAndSettle();
    await tester.tap(forgotPassword);
    await tester.pumpAndSettle();

    expect(find.text('Reset your password'), findsOneWidget);
    final resetAction = find.text('SEND RESET EMAIL');
    await tester.ensureVisible(resetAction);
    await tester.pumpAndSettle();
    expect(tester.getRect(resetAction).bottom, lessThanOrEqualTo(480));
    expect(tester.takeException(), isNull);
  });

  testWidgets('labels Google OAuth as signup in signup mode', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [supabaseClientProvider.overrideWithValue(null)],
        child: testApp(const AuthScreen()),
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

  testWidgets('password visibility can be toggled accessibly', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [supabaseClientProvider.overrideWithValue(null)],
        child: testApp(const AuthScreen()),
      ),
    );
    await tester.pumpAndSettle();

    var passwordField = tester.widget<EditableText>(
      find.byType(EditableText).last,
    );
    expect(passwordField.obscureText, isTrue);
    expect(find.byTooltip('Show password'), findsOneWidget);

    await tester.tap(find.byTooltip('Show password'));
    await tester.pumpAndSettle();

    passwordField = tester.widget<EditableText>(find.byType(EditableText).last);
    expect(passwordField.obscureText, isFalse);
    expect(find.byTooltip('Hide password'), findsOneWidget);

    await tester.tap(find.byTooltip('Hide password'));
    await tester.pumpAndSettle();

    passwordField = tester.widget<EditableText>(find.byType(EditableText).last);
    expect(passwordField.obscureText, isTrue);
  });

  testWidgets('auth page uses the 840px split breakpoint', (tester) async {
    tester.view.physicalSize = const Size(AppBreakpoints.medium, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    Future<void> pumpAtWidth(double width) async {
      tester.view.physicalSize = Size(width, 900);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [supabaseClientProvider.overrideWithValue(null)],
          child: testApp(const AuthScreen()),
        ),
      );
      await tester.pumpAndSettle();
    }

    await pumpAtWidth(AppBreakpoints.medium - 1);
    final narrowHeadline = tester.getTopLeft(
      find.text('Your ideas,\nconnected.'),
    );
    final narrowCardTitle = tester.getTopLeft(
      find.text('Sign in to your canvas'),
    );
    expect(narrowCardTitle.dy, lessThan(narrowHeadline.dy));

    await pumpAtWidth(AppBreakpoints.medium);
    final wideHeadline = tester.getTopLeft(
      find.text('Your ideas,\nconnected.'),
    );
    final wideCardTitle = tester.getTopLeft(
      find.text('Sign in to your canvas'),
    );
    expect(wideCardTitle.dx - wideHeadline.dx, greaterThan(100));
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
        child: testApp(const AuthScreen()),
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

  testWidgets('embedded auth reports successful sign-in and sign-up', (
    tester,
  ) async {
    final auth = _SuccessfulAuthService();
    var authenticated = 0;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          supabaseClientProvider.overrideWithValue(null),
          authServiceProvider.overrideWithValue(auth),
        ],
        child: testApp(
          AuthScreen(embedded: true, onAuthenticated: () => authenticated++),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(UiTextField).first, 'user@example.com');
    await tester.enterText(find.byType(UiTextField).last, 'password-123');
    await tester.tap(find.text('SIGN IN').first);
    await tester.pumpAndSettle();

    expect(auth.didSignIn, isTrue);
    expect(authenticated, 1);

    await tester.ensureVisible(find.text('CREATE ACCOUNT').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('CREATE ACCOUNT').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(UiTextField).first, 'user@example.com');
    await tester.enterText(find.byType(UiTextField).last, 'password-123');
    await tester.tap(find.text('CREATE ACCOUNT').first);
    await tester.pumpAndSettle();

    expect(auth.didSignUp, isTrue);
    expect(authenticated, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('embedded auth stays usable in narrow and short panels', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    for (final size in [const Size(264, 260), const Size(320, 320)]) {
      tester.view.physicalSize = size;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [supabaseClientProvider.overrideWithValue(null)],
          child: testApp(
            Builder(
              builder: (context) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: const TextScaler.linear(1.5)),
                child: const AuthScreen(embedded: true),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(AuthScreen), findsOneWidget);
      expect(
        find.byKey(const ValueKey('auth-embedded-background-grid')),
        findsOneWidget,
      );
      expect(find.byTooltip('Back to canvas'), findsNothing);
      expect(find.byType(UiSurface), findsNothing);
      expect(find.text('Continue with Google'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.ensureVisible(find.text('CREATE ACCOUNT'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('CREATE ACCOUNT').last);
      await tester.pumpAndSettle();
      expect(find.text('Sign up with Google'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.ensureVisible(find.text('SIGN IN').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('SIGN IN').last);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Forgot password?'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Forgot password?'));
      await tester.pumpAndSettle();
      expect(find.text('Reset your password'), findsOneWidget);
      expect(tester.takeException(), isNull);

      expect(find.byTooltip('Back to canvas'), findsNothing);
      expect(find.byType(UiSurface), findsNothing);
    }
  });

  test('uses the publisher Supabase defaults without build flags', () {
    expect(SupabaseAppConfig.url, 'https://jnpxpylzzskaukgwhuzg.supabase.co');
    expect(SupabaseAppConfig.publishableKey, startsWith('sb_publishable_'));
    expect(SupabaseAppConfig.publishableKey, isNot(contains('service_role')));
  });

  test('sign-out flushes local durable state before auth cleanup', () async {
    var flushed = false;
    final auth = AuthService(
      null,
      flushDurable: () async {
        flushed = true;
      },
    );

    await auth.signOut();

    expect(flushed, isTrue);
  });

  test('resolves canonical HTTPS and loopback OAuth redirect URLs', () {
    expect(
      SupabaseAppConfig.resolveOAuthRedirectUrl(
        configuredOverride: '',
        isWeb: true,
        baseUri: Uri.parse('https://varian.web.app/auth?returnTo=%2F'),
      ),
      'https://varian.web.app/',
    );
    expect(
      SupabaseAppConfig.resolveOAuthRedirectUrl(
        configuredOverride: '',
        isWeb: true,
        baseUri: Uri.parse('http://127.0.0.1:20131/#/auth'),
      ),
      'http://127.0.0.1:20131/',
    );
    expect(
      SupabaseAppConfig.resolveOAuthRedirectUrl(
        configuredOverride: '',
        isWeb: true,
        baseUri: Uri.parse('http://insecure.example.com/auth'),
      ),
      isNull,
    );
    expect(
      SupabaseAppConfig.resolveOAuthRedirectUrl(
        configuredOverride: 'https://varian.web.app/',
        isWeb: true,
        baseUri: Uri.parse('http://127.0.0.1:20131/'),
      ),
      'https://varian.web.app/',
    );
    expect(
      SupabaseAppConfig.resolveOAuthRedirectUrl(
        configuredOverride: '',
        isWeb: false,
      ),
      'io.canvascreative://auth/callback',
    );
  });

  test(
    'signUp sends emailRedirectTo and resend hits signup OTP endpoint',
    () async {
      Uri? signUpUri;
      Map<String, dynamic>? resendBody;
      Uri? resendUri;
      final client = SupabaseClient(
        'https://example.supabase.co',
        'test-publishable-key',
        authOptions: AuthClientOptions(
          autoRefreshToken: false,
          pkceAsyncStorage: _MemoryGotrueAsyncStorage(),
        ),
        httpClient: MockClient((request) async {
          if (request.url.path.endsWith('/auth/v1/signup')) {
            signUpUri = request.url;
            return http.Response(
              jsonEncode({
                'id': '00000000-0000-0000-0000-000000000123',
                'email': 'designer@example.com',
                'aud': 'authenticated',
                'role': 'authenticated',
              }),
              200,
              headers: {'content-type': 'application/json'},
              request: request,
            );
          }
          if (request.url.path.endsWith('/auth/v1/resend')) {
            resendUri = request.url;
            resendBody = Map<String, dynamic>.from(
              jsonDecode(request.body) as Map,
            );
            return http.Response(
              jsonEncode({'message_id': 'msg-1'}),
              200,
              headers: {'content-type': 'application/json'},
              request: request,
            );
          }
          return http.Response('{}', 404, request: request);
        }),
      );
      addTearDown(client.dispose);

      final service = AuthService(client);
      final hasSession = await service.signUp(
        email: ' designer@example.com ',
        password: 'Password-123',
      );
      expect(hasSession, isFalse);
      expect(
        signUpUri?.queryParameters['redirect_to'],
        SupabaseAppConfig.oauthRedirectUrl,
      );

      await service.resendSignupConfirmation(' designer@example.com ');
      expect(
        resendUri?.queryParameters['redirect_to'],
        SupabaseAppConfig.oauthRedirectUrl,
      );
      expect(resendBody?['type'], 'signup');
      expect(resendBody?['email'], 'designer@example.com');
    },
  );

  testWidgets(
    'signup enforces password complexity, sets newPassword autofill, and allows resending confirmation',
    (tester) async {
      final auth = _SuccessfulAuthService()..signupSession = false;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            supabaseClientProvider.overrideWithValue(null),
            authServiceProvider.overrideWithValue(auth),
          ],
          child: testApp(const AuthScreen()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('CREATE ACCOUNT').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('CREATE ACCOUNT').last);
      await tester.pumpAndSettle();

      final passwordField = tester.widget<EditableText>(
        find.byType(EditableText).last,
      );
      expect(passwordField.autofillHints, contains(AutofillHints.newPassword));

      await tester.enterText(
        find.byType(UiTextField).first,
        'designer@example.com',
      );
      await tester.enterText(find.byType(UiTextField).last, 'onlyletters');
      await tester.tap(find.text('CREATE ACCOUNT').first);
      await tester.pumpAndSettle();

      expect(
        find.text(
          'Use at least 8 characters including letters and numbers or symbols.',
        ),
        findsOneWidget,
      );
      expect(auth.didSignUp, isFalse);

      await tester.enterText(find.byType(UiTextField).last, 'password-123');
      await tester.tap(find.text('CREATE ACCOUNT').first);
      await tester.pumpAndSettle();

      expect(auth.didSignUp, isTrue);
      expect(
        find.text('Account created. Check your email to confirm your account.'),
        findsOneWidget,
      );

      final resendButton = find.byKey(
        const ValueKey('auth-resend-confirmation'),
      );
      expect(resendButton, findsOneWidget);
      await tester.ensureVisible(resendButton);
      await tester.tap(resendButton);
      await tester.pumpAndSettle();

      expect(auth.resentEmail, 'designer@example.com');
      expect(
        find.text('A new confirmation email has been sent. Check your inbox.'),
        findsOneWidget,
      );
    },
  );
}
