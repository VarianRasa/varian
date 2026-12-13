import 'dart:async';
import 'dart:ui' show SemanticsAction;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:varian/app/localization/app_localizations.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/runtime_bootstrap.dart';
import 'package:varian/app/supabase_bootstrap.dart';
import 'package:varian/app/widgets/ui_primitives.dart';

Widget _appWithBootstrap({
  required Widget child,
  required Future<void> initialization,
  SupabaseBootstrapController? bootstrap,
  ValueListenable<RouteInformation>? routeInformation,
}) => MaterialApp(
  theme: AppTheme.darkTheme,
  supportedLocales: CreativeStudioLocalizations.supportedLocales,
  localizationsDelegates: const [
    CreativeStudioLocalizations.delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
  ],
  builder: (context, appChild) => RuntimeBootstrap(
    initialization: initialization,
    bootstrap: bootstrap,
    routeInformation: routeInformation,
    child: appChild ?? const SizedBox.shrink(),
  ),
  home: child,
);

class _CanvasNoticeTestSurface extends StatelessWidget {
  final double leftInset;
  final double rightInset;
  final double topInset;

  const _CanvasNoticeTestSurface({
    required this.leftInset,
    required this.rightInset,
    required this.topInset,
  });

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      const Center(child: Text('LOCAL CANVAS')),
      RuntimeBootstrapNoticeOverlay(
        leftInset: leftInset,
        rightInset: rightInset,
        topInset: topInset,
      ),
    ],
  );
}

void main() {
  testWidgets('public guides keep cloud notices scoped to app routes', (
    tester,
  ) async {
    final bootstrap = SupabaseBootstrapController()..markUnavailable();
    final route = ValueNotifier(
      RouteInformation(uri: Uri(path: '/docs/model3d')),
    );
    addTearDown(route.dispose);
    await tester.pumpWidget(
      ProviderScope(
        child: _appWithBootstrap(
          initialization: Future<void>.value(),
          bootstrap: bootstrap,
          routeInformation: route,
          child: const Text('GUIDE'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('Cloud services unavailable. Local projects remain available.'),
      findsNothing,
    );
    route.value = RouteInformation(uri: Uri(path: '/settings'));
    await tester.pumpAndSettle();
    expect(
      find.text('Cloud services unavailable. Local projects remain available.'),
      findsOneWidget,
    );
  });

  test('manual bootstrap diagnostics are redacted to safe text', () {
    final bootstrap = SupabaseBootstrapController();

    bootstrap.markUnavailable(
      diagnostic: 'https://example.invalid/callback?access_token=secret',
    );

    expect(
      bootstrap.state.diagnostic,
      'Cloud services are unavailable right now.',
    );
    expect(bootstrap.state.diagnostic, isNot(contains('secret')));
    bootstrap.dispose();
  });

  testWidgets('fatal bootstrap surface renders safe recovery copy', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: BootstrapFatalErrorSurface(),
      ),
    );

    final title = tester.getRect(
      find.text('Creative Canvas Studio could not load.'),
    );
    final recovery = tester.getRect(
      find.text('Reload the app to try again. Your local work is preserved.'),
    );
    for (final rect in [title, recovery]) {
      expect(rect.left, greaterThanOrEqualTo(0));
      expect(rect.right, lessThanOrEqualTo(320));
      expect(rect.top, greaterThanOrEqualTo(0));
      expect(rect.bottom, lessThanOrEqualTo(480));
    }
    expect(tester.takeException(), isNull);

    final details = FlutterErrorDetails(
      exception: StateError('callback credential=redacted-fixture'),
    );
    expect(
      BootstrapFatalErrorSurface.messageFor(details),
      isNot(contains('redacted-fixture')),
    );
  });

  testWidgets('fatal bootstrap surface localizes recovery copy', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        locale: Locale('id'),
        supportedLocales: CreativeStudioLocalizations.supportedLocales,
        localizationsDelegates: [
          CreativeStudioLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        home: BootstrapFatalErrorSurface(),
      ),
    );

    expect(
      find.text('Creative Canvas Studio tidak dapat dimuat.'),
      findsOneWidget,
    );
    expect(
      find.text(
        'Muat ulang aplikasi untuk mencoba lagi. Pekerjaan lokal Anda tetap tersimpan.',
      ),
      findsOneWidget,
    );
  });

  testWidgets(
    'renders a visible degraded state when optional bootstrap fails',
    (tester) async {
      final initialization = Completer<void>();

      await tester.pumpWidget(
        ProviderScope(
          child: _appWithBootstrap(
            initialization: initialization.future,
            child: const Text('LOCAL LIBRARY'),
          ),
        ),
      );
      initialization.completeError(StateError('hidden detail'));
      await tester.pump();

      expect(find.text('LOCAL LIBRARY'), findsOneWidget);
      expect(
        find.text(
          'Cloud services unavailable. Local projects remain available.',
        ),
        findsOneWidget,
      );
      final statusSemantics = tester.getSemantics(
        find.byKey(const ValueKey('runtime-bootstrap-status')),
      );
      expect(
        statusSemantics.label,
        'Cloud services unavailable. Local projects remain available.',
      );
      expect(statusSemantics.flagsCollection.isLiveRegion, isTrue);
      final status = find.text(
        'Cloud services unavailable. Local projects remain available.',
      );
      final theme = Theme.of(tester.element(status));
      final tokens = theme.appTokens;
      expect(
        tester.widget<Text>(status).style,
        theme.textTheme.bodyMedium!.copyWith(color: tokens.text),
      );
      expect(find.text('hidden detail'), findsNothing);
    },
  );

  testWidgets(
    'shows initialization failure even when bootstrap state is still deferred',
    (tester) async {
      final initialization = Completer<void>();
      final bootstrap = SupabaseBootstrapController();

      await tester.pumpWidget(
        ProviderScope(
          child: _appWithBootstrap(
            initialization: initialization.future,
            bootstrap: bootstrap,
            child: const Text('LOCAL LIBRARY'),
          ),
        ),
      );
      initialization.completeError(StateError('provider detail'));
      await tester.pump();

      expect(find.text('LOCAL LIBRARY'), findsOneWidget);
      expect(
        find.text(
          'Cloud services unavailable. Local projects remain available.',
        ),
        findsOneWidget,
      );
      expect(find.text('provider detail'), findsNothing);
      bootstrap.dispose();
    },
  );

  testWidgets('keeps local UI visible while runtime services initialize', (
    tester,
  ) async {
    final initialization = Completer<void>();

    await tester.pumpWidget(
      ProviderScope(
        child: _appWithBootstrap(
          initialization: initialization.future,
          child: const Text('LOCAL LIBRARY'),
        ),
      ),
    );

    expect(find.text('LOCAL LIBRARY'), findsOneWidget);

    initialization.complete();
    await tester.pump();

    expect(find.text('LOCAL LIBRARY'), findsOneWidget);
  });

  test('prefers saved runtime Supabase configuration when enabled', () {
    final resolved = SupabaseBootstrapController.resolveConfiguration(
      compiledUrl: 'https://compiled.example',
      compiledPublishableKey: 'compiled-key-fixture',
      savedUrl: 'https://saved.example',
      savedPublishableKey: 'saved-key-fixture',
      useSavedConfiguration: true,
    );

    expect(resolved.url, 'https://saved.example');
    expect(resolved.publishableKey, 'saved-key-fixture');
  });

  testWidgets(
    'keeps cloud bootstrap deferred until an explicit readiness request',
    (tester) async {
      var attempts = 0;
      final bootstrap = SupabaseBootstrapController(
        initialize: () async {
          attempts++;
        },
      );

      await tester.pumpWidget(
        ProviderScope(
          child: _appWithBootstrap(
            initialization: Future<void>.value(),
            bootstrap: bootstrap,
            child: const Text('LOCAL LIBRARY'),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('LOCAL LIBRARY'), findsOneWidget);
      expect(attempts, 0);
      expect(bootstrap.state.status, SupabaseBootstrapStatus.deferred);
      expect(
        find.text('Local workspace ready. Cloud services connect when needed.'),
        findsNothing,
      );

      await bootstrap.ensureReady(explicit: true);
      await bootstrap.ensureReady(explicit: true);
      await tester.pump();

      expect(attempts, 1);
      expect(bootstrap.state.status, SupabaseBootstrapStatus.ready);
      bootstrap.dispose();
    },
  );

  testWidgets('allows dismissing cloud bootstrap status', (tester) async {
    final bootstrap = SupabaseBootstrapController();
    bootstrap.markUnavailable();

    await tester.pumpWidget(
      ProviderScope(
        child: _appWithBootstrap(
          initialization: Future<void>.value(),
          bootstrap: bootstrap,
          child: const Text('LOCAL LIBRARY'),
        ),
      ),
    );
    await tester.pump();

    final status = find.text(
      'Cloud services unavailable. Local projects remain available.',
    );
    expect(status, findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('dismiss-bootstrap-status')));
    await tester.pump();

    expect(status, findsNothing);
    expect(find.text('LOCAL LIBRARY'), findsOneWidget);
    bootstrap.dispose();
  });

  testWidgets('announces bootstrap status without grouping its actions', (
    tester,
  ) async {
    final bootstrap = SupabaseBootstrapController()..markUnavailable();
    final semantics = tester.ensureSemantics();
    try {
      await tester.pumpWidget(
        ProviderScope(
          child: _appWithBootstrap(
            initialization: Future<void>.value(),
            bootstrap: bootstrap,
            child: const Text('LOCAL LIBRARY'),
          ),
        ),
      );
      await tester.pump();

      const statusLabel =
          'Cloud services unavailable. Local projects remain available.';
      final statusSemantics = tester.getSemantics(find.text(statusLabel));
      expect(statusSemantics.flagsCollection.isLiveRegion, isTrue);

      final dismiss = find.byKey(const ValueKey('dismiss-bootstrap-status'));
      expect(
        tester
            .getSemantics(dismiss)
            .getSemanticsData()
            .hasAction(SemanticsAction.tap),
        isTrue,
      );
      expect(find.bySemanticsLabel('Dismiss'), findsOneWidget);
    } finally {
      semantics.dispose();
      bootstrap.dispose();
    }
  });

  testWidgets('bootstrap status banner fits a compact viewport', (
    tester,
  ) async {
    final bootstrap = SupabaseBootstrapController()..markUnavailable();
    final routeInformation = ValueNotifier(
      RouteInformation(uri: Uri(path: '/project/compact')),
    );
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(routeInformation.dispose);

    await tester.pumpWidget(
      ProviderScope(
        child: _appWithBootstrap(
          initialization: Future<void>.value(),
          bootstrap: bootstrap,
          routeInformation: routeInformation,
          child: const _CanvasNoticeTestSurface(
            leftInset: AppSpacing.md,
            rightInset: AppSpacing.md,
            topInset:
                AppSpacing.md +
                AppControlSize.minimumHitTarget * 2 +
                AppSpacing.md,
          ),
        ),
      ),
    );
    await tester.pump();

    final banner = find.ancestor(
      of: find.text(
        'Cloud services unavailable. Local projects remain available.',
      ),
      matching: find.byType(UiSurface),
    );
    final bannerRect = tester.getRect(banner.first);
    expect(bannerRect.left, greaterThanOrEqualTo(0));
    expect(bannerRect.right, lessThanOrEqualTo(320));
    expect(
      bannerRect.top,
      greaterThanOrEqualTo(
        AppSpacing.md + AppControlSize.minimumHitTarget * 2 + AppSpacing.md,
      ),
    );
    expect(
      bannerRect.bottom,
      lessThanOrEqualTo(
        480 - AppSpacing.md - AppControlSize.minimumHitTarget - AppSpacing.md,
      ),
    );
    for (final action in [
      find.text('Retry'),
      find.byKey(const ValueKey('dismiss-bootstrap-status')),
    ]) {
      final rect = tester.getRect(action);
      expect(rect.left, greaterThanOrEqualTo(0));
      expect(rect.right, lessThanOrEqualTo(320));
      expect(rect.top, greaterThanOrEqualTo(0));
      expect(rect.bottom, lessThanOrEqualTo(480));
    }
    expect(tester.takeException(), isNull);
    bootstrap.dispose();
  });

  testWidgets('keeps the notice clear of medium-width minimap controls', (
    tester,
  ) async {
    final bootstrap = SupabaseBootstrapController()..markUnavailable();
    final routeInformation = ValueNotifier(
      RouteInformation(uri: Uri(path: '/project/medium')),
    );
    tester.view.physicalSize = const Size(1024, 768);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(routeInformation.dispose);

    await tester.pumpWidget(
      ProviderScope(
        child: _appWithBootstrap(
          initialization: Future<void>.value(),
          bootstrap: bootstrap,
          routeInformation: routeInformation,
          child: const _CanvasNoticeTestSurface(
            leftInset:
                340 +
                AppSpacing.md +
                AppControlSize.minimumHitTarget +
                AppSpacing.sm,
            rightInset:
                AppSpacing.md + AppControlSize.minimumHitTarget + AppSpacing.sm,
            topInset:
                AppSpacing.md +
                AppControlSize.minimumHitTarget * 2 +
                AppSpacing.md,
          ),
        ),
      ),
    );
    await tester.pump();

    final banner = find.ancestor(
      of: find.text(
        'Cloud services unavailable. Local projects remain available.',
      ),
      matching: find.byType(UiSurface),
    );
    final rect = tester.getRect(banner.first);
    expect(
      rect.top,
      greaterThanOrEqualTo(
        AppSpacing.md + AppControlSize.minimumHitTarget * 2 + AppSpacing.md,
      ),
    );
    expect(rect.left, greaterThanOrEqualTo(340));
    expect(rect.right, lessThanOrEqualTo(1024 - AppSpacing.md));
    expect(rect.width, lessThanOrEqualTo(AppOverlaySize.statusNoticeMaxWidth));
    expect(tester.takeException(), isNull);
    bootstrap.dispose();
  });

  testWidgets('keeps the bootstrap notice clear of settings content', (
    tester,
  ) async {
    final bootstrap = SupabaseBootstrapController()..markUnavailable();
    final routeInformation = ValueNotifier(
      RouteInformation(uri: Uri(path: '/settings/appearance')),
    );
    tester.view.physicalSize = const Size(1024, 768);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(routeInformation.dispose);

    await tester.pumpWidget(
      ProviderScope(
        child: _appWithBootstrap(
          initialization: Future<void>.value(),
          bootstrap: bootstrap,
          routeInformation: routeInformation,
          child: const Text('SETTINGS CONTENT'),
        ),
      ),
    );
    await tester.pump();

    final banner = find.ancestor(
      of: find.text(
        'Cloud services unavailable. Local projects remain available.',
      ),
      matching: find.byType(UiSurface),
    );
    final rect = tester.getRect(banner.first);
    expect(rect.center.dx, closeTo(512, 1));
    expect(rect.bottom, closeTo(768 - AppSpacing.md, 1));
    expect(rect.top, greaterThan(600));
    expect(tester.takeException(), isNull);
    bootstrap.dispose();
  });

  testWidgets('places the desktop bootstrap notice inside the canvas surface', (
    tester,
  ) async {
    final bootstrap = SupabaseBootstrapController()..markUnavailable();
    final routeInformation = ValueNotifier(
      RouteInformation(uri: Uri(path: '/project/desktop')),
    );
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(routeInformation.dispose);

    await tester.pumpWidget(
      ProviderScope(
        child: _appWithBootstrap(
          initialization: Future<void>.value(),
          bootstrap: bootstrap,
          routeInformation: routeInformation,
          child: const _CanvasNoticeTestSurface(
            leftInset: AppSpacing.md + AppControlSize.minimumHitTarget,
            rightInset: AppSpacing.md + AppControlSize.minimumHitTarget,
            topInset: 64 + AppSpacing.xs,
          ),
        ),
      ),
    );
    await tester.pump();

    final banner = find.ancestor(
      of: find.text(
        'Cloud services unavailable. Local projects remain available.',
      ),
      matching: find.byType(UiSurface),
    );
    final rect = tester.getRect(banner.first);
    expect(rect.width, lessThanOrEqualTo(AppOverlaySize.statusNoticeMaxWidth));
    expect(rect.center.dx, closeTo(720, 1));
    expect(rect.top, greaterThanOrEqualTo(64 + AppSpacing.xs));
    expect(rect.bottom, lessThan(900));
    expect(tester.takeException(), isNull);
    bootstrap.dispose();
  });

  testWidgets('bootstrap banner inherits RTL direction from app builder', (
    tester,
  ) async {
    final bootstrap = SupabaseBootstrapController();
    bootstrap.markUnavailable();
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          supportedLocales: CreativeStudioLocalizations.supportedLocales,
          localizationsDelegates: const [
            CreativeStudioLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
          ],
          builder: (context, child) => Directionality(
            textDirection: TextDirection.rtl,
            child: RuntimeBootstrap(
              initialization: Future<void>.value(),
              bootstrap: bootstrap,
              child: child ?? const SizedBox.shrink(),
            ),
          ),
          home: const Text('LOCAL LIBRARY'),
        ),
      ),
    );
    await tester.pump();

    final statusRect = tester.getRect(
      find.text('Cloud services unavailable. Local projects remain available.'),
    );
    final retryRect = tester.getRect(find.text('Retry'));
    final dismissRect = tester.getRect(
      find.byKey(const ValueKey('dismiss-bootstrap-status')),
    );
    expect(retryRect.left, greaterThan(dismissRect.right));
    expect(retryRect.right, lessThanOrEqualTo(statusRect.right));
    expect(tester.takeException(), isNull);
    bootstrap.dispose();
  });

  testWidgets(
    'cancels deferred startup before explicit retry initializes once',
    (tester) async {
      var attempts = 0;
      final bootstrap = SupabaseBootstrapController(
        initialize: () async {
          attempts++;
        },
      );

      final deferred = bootstrap.beginAfterFirstFrame(
        quietPeriod: Duration.zero,
      );
      await bootstrap.retry();
      await tester.pump();
      await deferred;

      expect(attempts, 1);
      expect(bootstrap.state.status, SupabaseBootstrapStatus.ready);
      bootstrap.dispose();
    },
  );
}
