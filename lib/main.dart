import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:go_router/go_router.dart';
import 'package:media_kit/media_kit.dart';
import 'package:just_audio_media_kit/just_audio_media_kit.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'app/platform/desktop_window_manager.dart';
import 'app/runtime_bootstrap.dart';
import 'app/supabase_bootstrap.dart';
import 'data/remote/supabase_service.dart';
import 'data/local/durable/durable_project_store.dart';
import 'data/local/durable/legacy_project_migration.dart';
import 'data/local/local_storage_service.dart';
import 'domain/models/collaboration.dart';
import 'features/ai/data/comfy_ui_bridge_manager.dart';
import 'app/theme.dart';
import 'app/theme_mode_provider.dart';
import 'app/localization/app_localizations.dart';
import 'app/accessibility_runtime.dart';
import 'features/governance/state/accessibility_settings_provider.dart';
import 'features/auth/presentation/auth_screen.dart';
import 'features/auth/presentation/update_password_screen.dart';
import 'features/auth/state/auth_provider.dart';
import 'features/auth/state/auth_recovery.dart';
import 'features/canvas/presentation/secure_share_screen.dart';
import 'features/collaboration/presentation/join_room_screen.dart';
import 'features/home/presentation/home_screen.dart';
import 'features/home/presentation/project_route_screen.dart';
import 'features/meeting/presentation/pre_join_screen.dart';
import 'features/meeting/presentation/meeting_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await _migrateLegacyProjectStorage();
  if (kIsWeb) usePathUrlStrategy();
  ErrorWidget.builder = (details) =>
      BootstrapFatalErrorSurface(details: details);
  if (defaultTargetPlatform == TargetPlatform.windows) {
    // Android and iOS use video_player; media_kit is only used for Windows playback.
    MediaKit.ensureInitialized();
  }
  JustAudioMediaKit.ensureInitialized();

  if (kIsWeb) {
    BrowserContextMenu.disableContextMenu();
  } else if (defaultTargetPlatform == TargetPlatform.windows) {
    await desktopWindowManager.ensureInitialized();
  }

  WidgetsBinding.instance.addObserver(_BridgeLifecycleObserver());

  runApp(
    ProviderScope(
      child: RuntimeBootstrap(
        initialization: defaultSupabaseBootstrap.beginAfterFirstFrame(),
        bootstrap: defaultSupabaseBootstrap,
        child: const CreativeCanvasApp(),
      ),
    ),
  );
}

Future<void> _migrateLegacyProjectStorage() async {
  final store = DurableProjectStore();
  try {
    await LegacyProjectMigration(
      store: store,
      legacy: LocalStorageService(),
    ).run();
  } catch (error) {
    debugPrint('[RuntimeBootstrap] Legacy project migration deferred: $error');
  } finally {
    await store.close();
  }
}

class _BridgeLifecycleObserver with WidgetsBindingObserver {
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.detached) {
      unawaited(shutdownComfyUiBridge());
    }
  }
}

bool _hasActiveSupabaseSession() {
  final bootstrapStatus = defaultSupabaseBootstrap.state.status;
  if (bootstrapStatus == SupabaseBootstrapStatus.deferred ||
      bootstrapStatus == SupabaseBootstrapStatus.initializing) {
    // Protected routes must not construct cloud repositories against a null
    // client. AuthScreen explicitly resumes bootstrap and returns to the
    // sanitized route once a persisted session is available.
    return false;
  }
  if (!isSupabaseInitialized()) return false;
  try {
    return Supabase.instance.client.auth.currentSession != null;
  } catch (_) {
    return false;
  }
}

String _authRedirectFor(GoRouterState state) {
  const safeQueryKeys = {
    'projectId',
    'meetingId',
    'section',
    'embed',
    'stage',
    'roomId',
    'role',
  };
  final safeQuery = <String, String>{};
  for (final key in safeQueryKeys) {
    final value = state.uri.queryParameters[key];
    if (value != null && value.isNotEmpty) safeQuery[key] = value;
  }
  final candidate = Uri(
    path: state.uri.path,
    queryParameters: safeQuery.isEmpty ? null : safeQuery,
  ).toString();
  final returnPath = AuthCallbackParser.safeLocalPath(candidate) ?? '/';
  return Uri(
    path: '/auth',
    queryParameters: returnPath == '/' ? null : {'returnTo': returnPath},
  ).toString();
}

final _routerRefresh = ValueNotifier<int>(0);

final _router = GoRouter(
  refreshListenable: _routerRefresh,
  initialLocation: '/',
  routes: [
    GoRoute(path: '/', builder: (context, state) => const HomeScreen()),
    GoRoute(
      path: '/project/:projectId',
      redirect: (context, state) =>
          state.uri.queryParameters['role'] == null ||
              _hasActiveSupabaseSession()
          ? null
          : _authRedirectFor(state),
      builder: (context, state) => ProjectRouteScreen(
        projectId: state.pathParameters['projectId'] ?? '',
        collaborationRole: state.uri.queryParameters['role'] == null
            ? null
            : CollaborationRole.fromWire(state.uri.queryParameters['role']),
      ),
    ),
    GoRoute(
      path: '/auth',
      builder: (context, state) =>
          AuthScreen(returnPath: state.uri.queryParameters['returnTo']),
    ),
    GoRoute(
      path: '/auth/update-password',
      builder: (context, state) => const UpdatePasswordScreen(),
    ),
    GoRoute(
      path: '/auth/callback-error',
      builder: (context, state) => const AuthCallbackErrorScreen(),
    ),
    GoRoute(
      path: '/join',
      redirect: (context, state) =>
          _hasActiveSupabaseSession() ? null : _authRedirectFor(state),
      builder: (context, state) =>
          JoinRoomScreen(initialRoomCode: state.uri.queryParameters['roomId']),
    ),
    GoRoute(
      path: '/meeting/:meetingId/stage',
      redirect: (context, state) =>
          _hasActiveSupabaseSession() ? null : _authRedirectFor(state),
      builder: (context, state) => MeetingScreen(
        meetingId: state.pathParameters['meetingId'] ?? '',
        projectId: state.uri.queryParameters['projectId'] ?? '',
      ),
    ),
    GoRoute(
      path: '/meeting/:meetingId',
      redirect: (context, state) =>
          _hasActiveSupabaseSession() ? null : _authRedirectFor(state),
      builder: (context, state) => PreJoinScreen(
        meetingId: state.pathParameters['meetingId'] ?? '',
        projectId: state.uri.queryParameters['projectId'] ?? '',
      ),
    ),
    GoRoute(
      path: '/share/:id',
      builder: (context, state) {
        final projectId = state.pathParameters['id'] ?? '';
        final token = state.uri.queryParameters['token'] ?? '';
        final embedRequested = state.uri.queryParameters['embed'] == '1';
        return SecureShareScreen(
          projectId: projectId,
          token: token,
          embedRequested: embedRequested,
        );
      },
    ),
  ],
);

String? _lastHandledCallbackNavigation;

void _routeAuthCallback(AuthCallbackSnapshot snapshot) {
  if (snapshot.status == AuthCallbackStatus.idle ||
      snapshot.status == AuthCallbackStatus.processing) {
    return;
  }
  final key = [
    snapshot.eventId,
    snapshot.status.name,
    snapshot.kind.name,
    snapshot.returnPath ?? '',
    snapshot.message ?? '',
  ].join('|');
  if (_lastHandledCallbackNavigation == key) return;
  _lastHandledCallbackNavigation = key;
  WidgetsBinding.instance.addPostFrameCallback((_) {
    switch (snapshot.status) {
      case AuthCallbackStatus.recovery:
        _router.go('/auth/update-password');
      case AuthCallbackStatus.error:
        _router.go('/auth/callback-error');
      case AuthCallbackStatus.signedIn:
        _router.go(snapshot.returnPath ?? '/');
      case AuthCallbackStatus.idle:
      case AuthCallbackStatus.processing:
        break;
    }
  });
}

class CreativeCanvasApp extends ConsumerWidget {
  const CreativeCanvasApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(themeModeProvider);
    final accessibility = ref.watch(accessibilitySettingsProvider);
    final callback = ref.watch(authCallbackCoordinatorProvider);
    ref.listen(authUserProvider, (_, __) => _routerRefresh.value++);
    _routeAuthCallback(callback);
    final accessibilityRuntime = AccessibilityRuntimeProfile.fromSettings(
      accessibility,
    );
    final supportedLocales = [
      ...FlutterQuillLocalizations.supportedLocales,
      ...CreativeStudioLocalizations.supportedLocales,
    ];
    return MaterialApp.router(
      title: 'Creative Canvas Studio',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: mode,
      locale: Locale(accessibility.locale),
      routerConfig: _router,
      localizationsDelegates: const [
        ...FLocalizations.localizationsDelegates,
        FlutterQuillLocalizations.delegate,
        CreativeStudioLocalizations.delegate,
      ],
      supportedLocales: supportedLocales,
      onGenerateTitle: (context) =>
          CreativeStudioLocalizations.of(context).appTitle,
      builder: (context, child) {
        final mediaQuery = MediaQuery.of(context);
        return FTheme(
          data: resolveForuiTheme(context, mode),
          platform: resolveForuiPlatform(context),
          child: FAccessibilityScope(
            data: FAccessibility(
              accessibleNavigation: accessibilityRuntime.accessibleNavigation,
              motion: accessibilityRuntime.motion,
              focusHighlight: accessibilityRuntime.focusHighlight,
            ),
            child: FToaster(
              child: FTooltipGroup(
                child: MediaQuery(
                  data: mediaQuery.copyWith(
                    highContrast:
                        mediaQuery.highContrast ||
                        accessibilityRuntime.highContrast,
                    disableAnimations:
                        mediaQuery.disableAnimations ||
                        accessibilityRuntime.disableAnimations,
                    textScaler: TextScaler.linear(
                      accessibilityRuntime.textScaleFactor,
                    ),
                  ),
                  child: Directionality(
                    textDirection: accessibility.forceRtl
                        ? TextDirection.rtl
                        : Directionality.maybeOf(context) ?? TextDirection.ltr,
                    child: child ?? const BootstrapFatalErrorSurface(),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
