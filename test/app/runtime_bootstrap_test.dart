import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:varian/app/localization/app_localizations.dart';
import 'package:varian/app/runtime_bootstrap.dart';
import 'package:varian/app/supabase_bootstrap.dart';

void main() {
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
    await tester.pumpWidget(const MaterialApp(home: BootstrapFatalErrorSurface()));

    expect(find.text('Creative Canvas Studio could not load.'), findsOneWidget);
    expect(
      find.text('Reload the app to try again. Your local work is preserved.'),
      findsOneWidget,
    );

    final details = FlutterErrorDetails(
      exception: StateError('callback credential=redacted-fixture'),
    );
    expect(
      BootstrapFatalErrorSurface.messageFor(details),
      isNot(contains('redacted-fixture')),
    );
  });

  testWidgets('fatal bootstrap surface localizes recovery copy', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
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
          child: RuntimeBootstrap(
            initialization: initialization.future,
            child: const MaterialApp(home: Text('LOCAL LIBRARY')),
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
          child: RuntimeBootstrap(
            initialization: initialization.future,
            bootstrap: bootstrap,
            child: const MaterialApp(home: Text('LOCAL LIBRARY')),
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
        child: RuntimeBootstrap(
          initialization: initialization.future,
          child: const MaterialApp(home: Text('LOCAL LIBRARY')),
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
