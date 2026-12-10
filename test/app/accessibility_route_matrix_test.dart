import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/app/supabase_bootstrap.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/data/local/durable/durable_project_store.dart';
import 'package:varian/data/local/durable/project_session.dart';
import 'package:varian/data/remote/supabase_service.dart';
import 'package:varian/features/auth/presentation/auth_screen.dart';
import 'package:varian/features/auth/presentation/update_password_screen.dart';
import 'package:varian/features/canvas/presentation/canvas_screen.dart';
import 'package:varian/features/canvas/presentation/secure_share_screen.dart';
import 'package:varian/features/capture/presentation/capture_inbox_panel.dart';
import 'package:varian/features/home/presentation/home_screen.dart';
import 'package:varian/features/home/presentation/project_route_screen.dart';
import 'package:varian/features/landing/presentation/landing_screen.dart';
import 'package:varian/features/notes/presentation/notes_canvas_screen.dart';
import 'package:varian/features/notes/presentation/notes_graph_screen.dart';
import 'package:varian/features/notes/presentation/notes_route_screen.dart';
import 'package:varian/features/notes/presentation/notes_templates_screen.dart';
import 'package:varian/features/notes/presentation/notes_trash_screen.dart';
import 'package:varian/features/notes/presentation/notes_workspace_screen.dart';
import 'package:varian/features/settings/presentation/settings_screen.dart';
import 'package:varian/features/settings/state/settings_controller.dart';
import 'package:varian/main.dart';

void main() {
  const profiles = [
    (
      id: 'compact LTR default',
      viewport: Size(390, 844),
      forceRtl: false,
      textScale: 1.0,
      highContrast: false,
      reducedMotion: false,
      keyboardOnly: false,
    ),
    (
      id: 'compact RTL accessibility stress',
      viewport: Size(390, 844),
      forceRtl: true,
      textScale: 2.0,
      highContrast: true,
      reducedMotion: true,
      keyboardOnly: true,
    ),
    (
      id: 'desktop LTR default',
      viewport: Size(1440, 900),
      forceRtl: false,
      textScale: 1.0,
      highContrast: false,
      reducedMotion: false,
      keyboardOnly: false,
    ),
  ];
  final routes = <({String location, Type host})>[
    (location: '/', host: CanvasScreen),
    (location: '/plus', host: LandingScreen),
    (location: '/studio', host: CanvasScreen), // legacy redirect to /
    (location: '/library', host: HomeScreen),
    (location: '/capture', host: CaptureInboxPanel),
    (location: '/canvas/save', host: AuthScreen),
    (location: '/settings', host: SettingsScreen),
    (location: '/settings/appearance', host: SettingsScreen),
    (location: '/settings/accessibility', host: SettingsScreen),
    (location: '/settings/integrations', host: SettingsScreen),
    (location: '/notes/canvas', host: NotesCanvasScreen),
    (location: '/notes/canvas/board-1', host: NotesCanvasScreen),
    (location: '/notes/templates', host: NotesTemplatesScreen),
    (location: '/notes/trash', host: NotesTrashScreen),
    (location: '/notes/graph', host: NotesGraphScreen),
    (location: '/notes', host: NotesWorkspaceScreen),
    (location: '/notes/note-1', host: NotesRouteScreen),
    (location: '/project/missing-local-project', host: ProjectRouteScreen),
    (location: '/auth', host: AuthScreen),
    (location: '/auth/update-password', host: UpdatePasswordScreen),
    (location: '/auth/callback-error', host: AuthCallbackErrorScreen),
    (location: '/join', host: AuthScreen),
    (location: '/meeting/meeting-1/stage', host: AuthScreen),
    (location: '/meeting/meeting-1', host: AuthScreen),
    (location: '/share/local?token=fixture', host: SecureShareScreen),
  ];

  for (final profile in profiles) {
    for (final route in routes) {
      testWidgets('production ${route.location} route fits ${profile.id}', (
        tester,
      ) async {
        final router = await _mountAccessibleApp(tester, profile);
        router.go(route.location);
        await tester.pumpAndSettle();

        final host = find.byType(route.host);
        expect(host, findsOneWidget, reason: route.location);
        final context = tester.element(host);
        expect(
          Directionality.of(context),
          profile.forceRtl ? TextDirection.rtl : TextDirection.ltr,
        );
        expect(MediaQuery.disableAnimationsOf(context), profile.reducedMotion);
        expect(MediaQuery.highContrastOf(context), profile.highContrast);
        expect(
          MediaQuery.textScalerOf(context).scale(10),
          closeTo(10 * profile.textScale, 0.001),
        );

        final bounds = tester.getRect(host);
        expect(bounds.left, greaterThanOrEqualTo(0), reason: route.location);
        expect(bounds.top, greaterThanOrEqualTo(0), reason: route.location);
        expect(
          bounds.right,
          lessThanOrEqualTo(profile.viewport.width),
          reason: route.location,
        );
        expect(
          bounds.bottom,
          lessThanOrEqualTo(profile.viewport.height),
          reason: route.location,
        );
        expect(tester.takeException(), isNull, reason: route.location);
      });
    }
  }
}

Future<GoRouter> _mountAccessibleApp(
  WidgetTester tester,
  ({
    String id,
    Size viewport,
    bool forceRtl,
    double textScale,
    bool highContrast,
    bool reducedMotion,
    bool keyboardOnly,
  })
  profile,
) async {
  final previousFocusStrategy = FocusManager.instance.highlightStrategy;
  tester.view.physicalSize = profile.viewport;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  SharedPreferences.setMockInitialValues({
    'cfg_accessibility_settings': jsonEncode({
      'reducedMotion': profile.reducedMotion,
      'highContrast': profile.highContrast,
      'keyboardOnly': profile.keyboardOnly,
      'largerText': profile.textScale > 1,
      'alwaysShowFocus': profile.keyboardOnly,
      'locale': 'en',
      'textScaleFactor': profile.textScale,
      'forceRtl': profile.forceRtl,
    }),
  });
  defaultSupabaseBootstrap.markUnavailable();
  final preferences = await SharedPreferences.getInstance();
  final settingsRepository = SettingsRepository(preferences: preferences);
  final durableStore = DurableProjectStore(
    database: ProjectDurableDatabase(NativeDatabase.memory()),
  );
  addTearDown(durableStore.close);
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(FocusManager.instance.highlightStrategy, previousFocusStrategy);
  });

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        durableProjectStoreProvider.overrideWithValue(durableStore),
        settingsRepositoryProvider.overrideWithValue(settingsRepository),
        supabaseClientProvider.overrideWithValue(null),
        sharedCanvasReaderProvider.overrideWithValue(
          ({
            required String projectId,
            required String token,
            String? passwordDigest,
          }) async => throw StateError('No shared canvas in local fixture.'),
        ),
      ],
      child: const CreativeCanvasApp(),
    ),
  );
  await tester.pumpAndSettle();

  final navigationHost = find.byType(Navigator).first;
  expect(navigationHost, findsOneWidget);
  final context = tester.element(navigationHost);
  expect(
    Directionality.of(context),
    profile.forceRtl ? TextDirection.rtl : TextDirection.ltr,
  );
  expect(MediaQuery.disableAnimationsOf(context), profile.reducedMotion);
  expect(MediaQuery.highContrastOf(context), profile.highContrast);
  expect(
    MediaQuery.textScalerOf(context).scale(10),
    closeTo(10 * profile.textScale, 0.001),
  );
  if (profile.highContrast) {
    expect(
      Theme.of(context).appTokens.textMuted,
      Theme.of(context).appTokens.text,
    );
  }
  return GoRouter.of(context);
}
