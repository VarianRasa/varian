// Native Windows debug target, started by r1_pair.py --auth only.
import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:varian/data/local/durable/durable_project_store.dart';
import 'package:varian/data/local/durable/project_session.dart';
import 'package:varian/data/remote/supabase_service.dart';
import 'package:varian/features/auth/presentation/auth_screen.dart';
import 'package:varian/features/auth/state/auth_provider.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_bezel_chrome.dart';
import 'package:varian/features/home/presentation/home_screen.dart';

import '../test/test_app.dart';

Future<void> main(List<String> args) async {
  if (!Platform.isWindows ||
      !kDebugMode ||
      !args.contains('--varian-offline-probe')) {
    throw StateError('Requires the local Windows debug launcher');
  }
  final dir = Platform.environment['VARIAN_QA_DIR']!;
  final log = File('$dir/r1-events.txt');
  void report(String msg) =>
      log.writeAsStringSync('$msg\n', mode: FileMode.append, flush: true);
  try {
    final file = File('$dir/r1-config.json');
    final accounts = (jsonDecode(await file.readAsString()) as List)
        .cast<Map<String, dynamic>>();
    await file.delete();
    await exercise(accounts, report);
    report('PASS');
  } catch (error, stack) {
    report(
      'FAIL ${error.runtimeType} ${stack.toString().split('\n').take(3).join(' ')}',
    );
    if (error is StateError) report(error.message);
  }
}

Future<void> exercise(
  List<Map<String, dynamic>> accounts,
  void Function(String) report,
) async {
  final binding = WidgetsFlutterBinding.ensureInitialized();
  final ui = LiveWidgetController(binding);
  // This native UI test runs outside test/ to keep it out of offline suites.
  // Never let the fixture read or modify the installed user's preferences.
  // ignore: invalid_use_of_visible_for_testing_member
  SharedPreferences.setMockInitialValues({'onboarding_dismissed': true});
  final db = DurableProjectStore(
    database: ProjectDurableDatabase(NativeDatabase.memory()),
  );
  final client = SupabaseClient(
    'http://127.0.0.1:54331',
    accounts.first['publishable'] as String,
  );
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => const HomeScreen()),
      GoRoute(
        path: '/auth',
        builder: (context, _) =>
            AuthScreen(embedded: true, onAuthenticated: () => context.go('/')),
      ),
    ],
  );
  final container = ProviderContainer(
    overrides: [
      supabaseClientProvider.overrideWithValue(client),
      durableProjectStoreProvider.overrideWithValue(db),
      authServiceProvider.overrideWithValue(AuthService(client)),
    ],
  );
  final events = <AuthState>[];
  final sub = client.auth.onAuthStateChange.listen(events.add);
  Future<void> wait(String label, bool Function() done) async {
    final deadline = DateTime.now().add(const Duration(seconds: 14));
    do {
      await ui.pump(const Duration(milliseconds: 100));
      if (done()) return;
    } while (DateTime.now().isBefore(deadline));
    throw StateError('Timed out waiting for $label');
  }

  Finder control(String label) => find.byWidgetPredicate(
    (w) => w is CanvasBezelPocketButton && w.tooltip == label,
  );
  final guest = control('Sign in to collaborate');
  final signed = control('Sign out');
  try {
    runApp(
      UncontrolledProviderScope(
        container: container,
        child: testApp(Router.withConfig(config: router)),
      ),
    );
    await wait('guest', () => guest.evaluate().isNotEmpty);
    report('GUEST');
    for (final account in accounts) {
      await ui.tap(guest);
      final fields = find.byType(EditableText);
      await wait('auth form', () => fields.evaluate().length == 2);
      await ui.pump(const Duration(milliseconds: 400));
      for (final index in [0, 1]) {
        final field = fields.at(index);
        await ui.tap(field);
        await ui.pump();
        final value = account[index == 0 ? 'email' : 'password'] as String;
        ui
            .state<EditableTextState>(field)
            .userUpdateTextEditingValue(
              TextEditingValue(
                text: value,
                selection: TextSelection.collapsed(offset: value.length),
              ),
              SelectionChangedCause.keyboard,
            );
        await ui.pump();
      }
      await ui.tap(find.text('SIGN IN'));
      await wait(
        'account',
        () =>
            signed.evaluate().isNotEmpty &&
            container.read(authUserProvider).asData?.value?.id ==
                account['uid'],
      );
      report('SIGNED_IN');
      await ui.pump(const Duration(milliseconds: 500));
      if (identical(account, accounts.first)) {
        final token = client.auth.currentSession!.accessToken;
        await client.auth.admin.signOut(token, scope: SignOutScope.global);
        if (client.auth.currentSession == null) {
          throw StateError('session cleared before refresh');
        }
        try {
          await client.auth.refreshSession();
          throw StateError('revoked refresh accepted');
        } on AuthException catch (error) {
          if (error.code != 'refresh_token_not_found') rethrow;
        }
        await wait(
          'expired event',
          () => events.any(
            (e) =>
                e.event == AuthChangeEvent.signedOut &&
                e.signOutReason == SignOutReason.sessionExpired,
          ),
        );
        report('REFRESH_REJECTED SESSION_EXPIRED');
      } else {
        await ui.tap(signed);
      }
      await wait(
        'guest after transition',
        () =>
            guest.evaluate().isNotEmpty &&
            signed.evaluate().isEmpty &&
            client.auth.currentSession == null &&
            client.auth.currentUser == null &&
            container.read(authUserProvider).asData?.value == null,
      );
      report('GUEST');
    }
  } finally {
    runApp(const SizedBox.shrink());
    await ui.pump();
    await sub.cancel();
    router.dispose();
    container.dispose();
    await db.close();
    await client.dispose();
  }
}
