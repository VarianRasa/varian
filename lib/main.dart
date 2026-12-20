import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:mix/mix.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:media_kit/media_kit.dart';
import 'package:just_audio_media_kit/just_audio_media_kit.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'app/boot_snapshot_persist.dart';
import 'app/boot_snapshot_writer.dart';
import 'app/document_title.dart';
import 'app/error_reporting.dart';
import 'app/media_kit_hot_restart_guard.dart';
import 'app/platform/desktop_window_manager.dart';
import 'app/legacy_project_migration_scheduler.dart';
import 'app/runtime_bootstrap.dart';
import 'app/supabase_bootstrap.dart';
import 'data/remote/supabase_service.dart';
import 'data/local/durable/durable_project_store.dart';
import 'data/local/durable/legacy_project_migration.dart';
import 'data/local/durable/project_session.dart';
import 'data/local/local_storage_service.dart';
import 'domain/models/collaboration.dart';
import 'features/ai/data/comfy_ui_bridge_manager.dart';
import 'app/theme.dart';
import 'app/theme_mode_provider.dart';
import 'app/web_host.dart';
import 'app/localization/app_localizations.dart';
import 'app/accessibility_runtime.dart';
import 'features/governance/state/accessibility_settings_provider.dart';
import 'features/auth/presentation/auth_screen.dart';
import 'features/auth/presentation/update_password_screen.dart';
import 'features/auth/state/auth_provider.dart';
import 'features/auth/state/auth_recovery.dart';
import 'features/canvas/presentation/guest_canvas_route_screen.dart';
import 'features/canvas/presentation/secure_share_screen.dart';
import 'features/canvas/state/autosave_controller.dart';
import 'features/collaboration/presentation/join_room_screen.dart';
import 'features/canvas/state/open_document_tabs_provider.dart';
import 'features/home/presentation/home_screen.dart';
import 'features/home/state/home_provider.dart';
import 'features/home/presentation/project_route_screen.dart';
import 'features/landing/presentation/docs_screen.dart';
import 'features/landing/presentation/landing_screen.dart';
import 'features/notes/data/local_notes_vault_repository.dart';
import 'features/notes/presentation/notes_route_screen.dart';
import 'features/notes/presentation/notes_workspace_screen.dart';
import 'features/notes/presentation/notes_graph_screen.dart';
import 'features/notes/presentation/notes_library_screen.dart';
import 'features/notes/presentation/notes_trash_screen.dart';
import 'features/notes/presentation/notes_templates_screen.dart';
import 'features/notes/presentation/notes_canvas_screen.dart';
import 'features/capture/domain/capture_canvas_handoff.dart';
import 'features/capture/presentation/capture_inbox_panel.dart';
import 'features/settings/presentation/settings_screen.dart';
import 'features/meeting/presentation/pre_join_screen.dart';
import 'features/meeting/presentation/meeting_screen.dart';
import 'app/widgets/route_error_screen.dart';
import 'app/widgets/desktop_window_title_bar.dart';
import 'app/widgets/ui_primitives.dart';

class _CaptureInboxRouteScreen extends StatelessWidget {
  const _CaptureInboxRouteScreen();

  @override
  Widget build(BuildContext context) => UiPageScaffold(
    title: const Text('Capture Inbox'),
    child: SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: const CaptureInboxPanel(),
          ),
        ),
      ),
    ),
  );
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Global error funnel (dependency-free). A hosted crash reporter plugs in
  // via ErrorReportingConfig.sink / CRASH_REPORT_URL define; until then
  // reports at least reach debugPrint instead of vanishing silently.
  installErrorReporting(ErrorReportingConfig.fromEnvironment());
  AppTheme.registerBundledFontLicenses();
  if (kIsWeb) {
    usePathUrlStrategy();
    GoRouter.optionURLReflectsImperativeAPIs = true;
  }
  ErrorWidget.builder = (details) =>
      BootstrapFatalErrorSurface(details: details);
  if (defaultTargetPlatform == TargetPlatform.windows) {
    // Android and iOS use video_player; media_kit is only used for Windows playback.
    disarmMediaKitHotRestartCallbacks();
    MediaKit.ensureInitialized();
  }
  JustAudioMediaKit.ensureInitialized();

  if (kIsWeb) {
    BrowserContextMenu.disableContextMenu();
  } else if (defaultTargetPlatform == TargetPlatform.windows) {
    await desktopWindowManager.ensureInitialized();
  }

  WidgetsBinding.instance.addObserver(_BridgeLifecycleObserver());

  // Keep one Riverpod-owned durable store for the app lifetime. The migration
  // and all project-scoped consumers read the same provider instance, so
  // startup cannot open and close a second Drift database for the same file.
  // Independent test containers can still override the provider with their own
  // in-memory store.
  final rootContainer = ProviderContainer();
  final durableStore = rootContainer.read(durableProjectStoreProvider);
  runApp(
    _RootProviderHost(
      container: rootContainer,
      child: const CreativeCanvasApp(),
    ),
  );
  unawaited(
    defaultSupabaseBootstrap.beginAfterFirstFrame(quietPeriod: Duration.zero),
  );

  // Jalur C persisted boot snapshot: after the first real frame, store
  // the bounded workspace summary the static snapshot hydrates from on
  // the NEXT load. Refusals keep the previous copy (named, never a
  // throw); off-web the persist shim is a no-op.
  WidgetsBinding.instance.addPostFrameCallback((_) {
    final encoded = BootSnapshotWriter.encode(
      title: 'Varian',
      subtitle: 'Memuat kanvas…',
    );
    final payload = encoded.payload;
    if (payload != null) {
      persistBootSnapshotPayload(payload);
    }
  });

  // Legacy migration reads and validates every project. Keep it off the
  // startup isolate's first-frame path so the local library can render before
  // large or corrupt legacy records are processed. It reuses the app-owned
  // store instead of opening a second SQLite connection.
  scheduleLegacyProjectMigration(
    () => _migrateLegacyProjectStorage(durableStore),
  );
}

final class _RootProviderHost extends StatefulWidget {
  const _RootProviderHost({required this.container, required this.child});

  final ProviderContainer container;
  final Widget child;

  @override
  State<_RootProviderHost> createState() => _RootProviderHostState();
}

final class _RootProviderHostState extends State<_RootProviderHost> {
  @override
  Widget build(BuildContext context) => UncontrolledProviderScope(
    container: widget.container,
    child: widget.child,
  );

  @override
  void dispose() {
    widget.container.dispose();
    super.dispose();
  }
}

Future<void> _migrateLegacyProjectStorage(DurableProjectStore store) async {
  try {
    await LegacyProjectMigration(
      store: store,
      legacy: LocalStorageService(),
    ).run();
  } catch (error) {
    debugPrint('[RuntimeBootstrap] Legacy project migration deferred: $error');
  }
}

final Future<void> _runtimeInitialization = Future<void>.value();

class _BridgeLifecycleObserver with WidgetsBindingObserver {
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.detached) {
      unawaited(shutdownComfyUiBridge());
    }
  }
}

bool _hasActiveSupabaseSession(BuildContext context) {
  final bootstrapStatus = defaultSupabaseBootstrap.state.status;
  if (bootstrapStatus == SupabaseBootstrapStatus.deferred ||
      bootstrapStatus == SupabaseBootstrapStatus.initializing) {
    // Protected routes must not construct cloud repositories against a null
    // client. AuthScreen explicitly resumes bootstrap and returns to the
    // sanitized route once a persisted session is available.
    return false;
  }
  try {
    final client = ProviderScope.containerOf(
      context,
      listen: false,
    ).read(supabaseClientProvider);
    if (client != null) {
      final session = client.auth.currentSession;
      return session != null && isSignedInUser(session.user);
    }
    return false;
  } catch (_) {
    // Fall back to the global Supabase instance when no ProviderScope exists.
  }
  if (!isSupabaseInitialized()) return false;
  try {
    final session = Supabase.instance.client.auth.currentSession;
    return session != null && isSignedInUser(session.user);
  } catch (_) {
    return false;
  }
}

bool _canAccessNotesRoutes(BuildContext context) {
  try {
    if (ProviderScope.containerOf(
      context,
      listen: false,
    ).read(notesLocalOnlyModeProvider)) {
      return true;
    }
  } catch (_) {
    // Fall back to authenticated route check if ProviderScope is absent.
  }
  return _hasActiveSupabaseSession(context);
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

Future<bool> _onExitGuestCanvas(
  BuildContext context,
  GoRouterState state,
) async {
  final autosave = ProviderScope.containerOf(
    context,
  ).read(autosaveControllerProvider);
  final projectId = autosave.activeProjectId;
  if (projectId == null) return true;
  try {
    await autosave.flushAndDeactivateProject(projectId);
    return true;
  } catch (error) {
    debugPrint('[Router] Guest canvas exit blocked by local save: $error');
    return false;
  }
}

final _routerRefresh = ValueNotifier<int>(0);

GoRouter _createAppRouter() {
  // Reflect imperative pushes in the browser address bar and router
  // configuration URI so deep links and document titles always match.
  GoRouter.optionURLReflectsImperativeAPIs = true;
  return GoRouter(
    refreshListenable: _routerRefresh,
    initialLocation: '/',
    errorBuilder: buildRouteErrorScreen,
    redirect: (context, state) {
      final path = state.uri.path;
      // Legacy deep links: the guest canvas moved to the root route, so
      // /studio lands on /, and a stray /plus on the plus host does too.
      if (path == '/studio') return '/';
      if (isPlusWebHost && path == '/plus') return '/';
      return null;
    },
    routes: [
      GoRoute(
        path: '/',
        onExit: _onExitGuestCanvas,
        builder: (context, state) => isPlusWebHost
            ? const LandingScreen()
            : const GuestCanvasRouteScreen(),
      ),
      GoRoute(
        path: '/plus',
        builder: (context, state) => const LandingScreen(),
      ),
      GoRoute(path: '/docs', builder: (context, state) => const DocsScreen()),
      GoRoute(
        path: '/docs/:topic',
        builder: (context, state) =>
            DocsScreen(topic: state.pathParameters['topic']),
      ),
      GoRoute(
        path: '/library',
        builder: (context, state) => const HomeScreen(),
      ),
      GoRoute(
        path: '/capture',
        builder: (context, state) => const _CaptureInboxRouteScreen(),
      ),
      GoRoute(
        path: '/canvas/save',
        redirect: (context, state) =>
            _hasActiveSupabaseSession(context) ? null : _authRedirectFor(state),
        builder: (context, state) =>
            const GuestCanvasRouteScreen(saveAfterAuthentication: true),
      ),
      GoRoute(
        path: '/settings',
        builder: (context, state) => const SettingsScreen(),
      ),
      GoRoute(
        path: '/settings/:section',
        builder: (context, state) =>
            SettingsScreen(section: state.pathParameters['section']),
      ),
      GoRoute(
        path: '/notes/canvas',
        redirect: (context, state) =>
            _canAccessNotesRoutes(context) ? null : _authRedirectFor(state),
        builder: (context, state) => NotesCanvasScreen(
          projectId: state.uri.queryParameters['projectId'],
        ),
      ),
      GoRoute(
        path: '/notes/canvas/:boardId',
        redirect: (context, state) =>
            _canAccessNotesRoutes(context) ? null : _authRedirectFor(state),
        builder: (context, state) => NotesCanvasScreen(
          boardId: state.pathParameters['boardId'],
          projectId: state.uri.queryParameters['projectId'],
        ),
      ),
      GoRoute(
        path: '/notes/templates',
        redirect: (context, state) =>
            _canAccessNotesRoutes(context) ? null : _authRedirectFor(state),
        builder: (context, state) => NotesTemplatesScreen(
          projectId: state.uri.queryParameters['projectId'],
        ),
      ),
      GoRoute(
        path: '/notes/trash',
        redirect: (context, state) =>
            _canAccessNotesRoutes(context) ? null : _authRedirectFor(state),
        builder: (context, state) => const NotesTrashScreen(),
      ),
      GoRoute(
        path: '/notes/graph',
        redirect: (context, state) =>
            _canAccessNotesRoutes(context) ? null : _authRedirectFor(state),
        builder: (context, state) => NotesGraphScreen(
          initialFocusNoteId: state.uri.queryParameters['focus'],
          initialDepth: int.tryParse(state.uri.queryParameters['depth'] ?? ''),
        ),
      ),
      GoRoute(
        path: '/notes',
        redirect: (context, state) =>
            _canAccessNotesRoutes(context) ? null : _authRedirectFor(state),
        builder: (context, state) => NotesWorkspaceScreen(
          initialSearchQuery: state.uri.queryParameters['q'],
          openDailyNoteOnStart: state.uri.queryParameters['daily'] == '1',
        ),
      ),
      GoRoute(
        path: '/notes/library',
        redirect: (context, state) =>
            _canAccessNotesRoutes(context) ? null : _authRedirectFor(state),
        builder: (context, state) => const NotesLibraryScreen(),
      ),
      GoRoute(
        path: '/notes/:noteId',
        redirect: (context, state) =>
            _canAccessNotesRoutes(context) ? null : _authRedirectFor(state),
        builder: (context, state) => NotesRouteScreen(
          noteId: state.pathParameters['noteId'] ?? '',
          anchorFragment: state.uri.queryParameters['anchor'],
        ),
      ),
      GoRoute(
        path: '/project/:projectId',
        redirect: (context, state) =>
            state.uri.queryParameters['role'] == null ||
                _hasActiveSupabaseSession(context)
            ? null
            : _authRedirectFor(state),
        onExit: (context, state) async {
          final autosave = ProviderScope.containerOf(
            context,
          ).read(autosaveControllerProvider);
          if (autosave.activeProjectId != state.pathParameters['projectId']) {
            return true;
          }
          try {
            await autosave.flush();
            return true;
          } catch (error) {
            debugPrint('[Router] Project exit blocked by durable save: $error');
            return false;
          }
        },
        builder: (context, state) => ProjectRouteScreen(
          projectId: state.pathParameters['projectId'] ?? '',
          captureHandoff: state.extra is CaptureCanvasHandoff
              ? state.extra as CaptureCanvasHandoff
              : null,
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
            _hasActiveSupabaseSession(context) ? null : _authRedirectFor(state),
        builder: (context, state) => JoinRoomScreen(
          initialRoomCode: state.uri.queryParameters['roomId'],
        ),
      ),
      GoRoute(
        path: '/meeting/:meetingId/stage',
        redirect: (context, state) =>
            _hasActiveSupabaseSession(context) ? null : _authRedirectFor(state),
        builder: (context, state) => MeetingScreen(
          meetingId: state.pathParameters['meetingId'] ?? '',
          projectId: state.uri.queryParameters['projectId'] ?? '',
        ),
      ),
      GoRoute(
        path: '/meeting/:meetingId',
        redirect: (context, state) =>
            _hasActiveSupabaseSession(context) ? null : _authRedirectFor(state),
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
            reader: ProviderScope.containerOf(
              context,
            ).read(sharedCanvasReaderProvider),
          );
        },
      ),
    ],
  );
}

final GoRouter _router = _createAppRouter();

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

shadcn.ThemeMode _toShadcnThemeMode(
  ThemeMode themeMode,
  AppColorTheme colorTheme,
) {
  if (colorTheme == AppColorTheme.dark) return shadcn.ThemeMode.dark;
  if (colorTheme == AppColorTheme.light) return shadcn.ThemeMode.light;
  return switch (themeMode) {
    ThemeMode.system => shadcn.ThemeMode.system,
    ThemeMode.light => shadcn.ThemeMode.light,
    ThemeMode.dark => shadcn.ThemeMode.dark,
  };
}

Brightness _resolveActiveBrightness(
  shadcn.ThemeMode themeMode,
  Brightness systemBrightness,
) => switch (themeMode) {
  shadcn.ThemeMode.dark => Brightness.dark,
  shadcn.ThemeMode.light => Brightness.light,
  shadcn.ThemeMode.system => systemBrightness,
};

/// The bundled shadcn delegate only includes English. Keep its built-in
/// controls usable when the surrounding Varian interface is Indonesian.
class _ShadcnFallback
    extends LocalizationsDelegate<shadcn.ShadcnLocalizations> {
  const _ShadcnFallback();

  @override
  bool isSupported(Locale locale) =>
      locale.languageCode == 'id' &&
      !shadcn.ShadcnLocalizations.delegate.isSupported(locale);

  @override
  Future<shadcn.ShadcnLocalizations> load(Locale locale) =>
      shadcn.ShadcnLocalizations.delegate.load(const Locale('en'));

  @override
  bool shouldReload(_ShadcnFallback old) => false;
}

class CreativeCanvasApp extends ConsumerStatefulWidget {
  const CreativeCanvasApp({super.key});

  @override
  ConsumerState<CreativeCanvasApp> createState() => _CreativeCanvasAppState();
}

class _CreativeCanvasAppState extends ConsumerState<CreativeCanvasApp> {
  String _lastRouteUri = '';

  Uri get _currentRouteUri {
    final reported = _router.routeInformationProvider.value.uri;
    if (reported.toString().isNotEmpty) return reported;
    return _router.routerDelegate.currentConfiguration.uri;
  }

  @override
  void initState() {
    super.initState();
    _lastRouteUri = _currentRouteUri.toString();
    _router.routerDelegate.addListener(_handleRouteChange);
    _router.routeInformationProvider.addListener(_handleRouteChange);
  }

  @override
  void dispose() {
    _router.routerDelegate.removeListener(_handleRouteChange);
    _router.routeInformationProvider.removeListener(_handleRouteChange);
    super.dispose();
  }

  void _handleRouteChange() {
    final nextUri = _currentRouteUri.toString();
    if (nextUri == _lastRouteUri) return;
    _lastRouteUri = nextUri;
    if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.idle) {
      if (mounted) setState(() {});
      return;
    }
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
    SchedulerBinding.instance.ensureVisualUpdate();
  }

  @override
  Widget build(BuildContext context) {
    final colorTheme = ref.watch(appColorThemeProvider);
    final themeMode = ref.watch(themeModeProvider);
    final radius = ref.watch(appThemeRadiusProvider);
    final scaling = ref.watch(appThemeScalingProvider);
    final effectiveThemeMode = _toShadcnThemeMode(themeMode, colorTheme);
    final lightShadcnTheme = AppTheme.shadcnThemeFor(
      colorTheme,
      brightness: Brightness.light,
      radius: radius,
      scaling: scaling,
    );
    final darkShadcnTheme = AppTheme.shadcnThemeFor(
      colorTheme,
      brightness: Brightness.dark,
      radius: radius,
      scaling: scaling,
    );
    final rootBrightness = _resolveActiveBrightness(
      effectiveThemeMode,
      MediaQuery.platformBrightnessOf(context),
    );
    final rootMaterialTheme = AppTheme.themeForPalette(
      colorTheme,
      brightness: rootBrightness,
      radius: radius,
      scaling: scaling,
    );
    final accessibility = ref.watch(accessibilitySettingsProvider);
    final callback = ref.watch(authCallbackCoordinatorProvider);
    // Browser tab title follows the open workspace: open canvas tabs and the
    // active editor header title resolve cold/guest/collab routes immediately,
    // while homeProjectsProvider provides canonical library project names and
    // updates on renames. Listening to the router delegate ensures route changes
    // always refresh WidgetsApp's Title -> web document.title.
    final projects = ref.watch(homeProjectsProvider).asData?.value;
    final openTabs = ref.watch(openDocumentTabsProvider);
    final activeTab = ref.watch(activeDocumentTabProvider);
    final activeWorkspace = ref.watch(activeWorkspaceTitleProvider);
    final projectNamesById = <String, String>{
      for (final tab in openTabs)
        if (tab.isCanvas && tab.projectId.isNotEmpty) tab.projectId: tab.name,
      if (activeTab != null &&
          activeTab.isCanvas &&
          activeTab.projectId.isNotEmpty)
        activeTab.projectId: activeTab.name,
      if (activeWorkspace != null && activeWorkspace.projectId.isNotEmpty)
        activeWorkspace.projectId: activeWorkspace.title,
      if (projects != null)
        for (final project in projects)
          if (project.status != ProjectStatus.trashed) project.id: project.name,
    };
    ref.listen(authUserProvider, (_, _) => _routerRefresh.value++);
    _routeAuthCallback(callback);
    final supportedLocales = <Locale>{
      ...FlutterQuillLocalizations.supportedLocales,
      ...CreativeStudioLocalizations.supportedLocales,
    }.toList(growable: false);
    final appTitle = isPlusWebHost ? plusDocumentTitle : defaultDocumentTitle;
    return shadcn.ShadcnApp.router(
      title: appTitle,
      debugShowCheckedModeBanner: false,
      theme: lightShadcnTheme,
      darkTheme: darkShadcnTheme,
      themeMode: effectiveThemeMode,
      materialTheme: rootMaterialTheme,
      locale: Locale(accessibility.locale),
      routerConfig: _router,
      localizationsDelegates: [
        shadcn.ShadcnLocalizations.delegate,
        const _ShadcnFallback(),
        ...GlobalMaterialLocalizations.delegates,
        FlutterQuillLocalizations.delegate,
        CreativeStudioLocalizations.delegate,
      ],
      supportedLocales: supportedLocales,
      onGenerateTitle: (_) => documentTitleFor(
        uri: _currentRouteUri,
        projectNamesById: projectNamesById,
        activeNoteName: activeTab?.isNote == true ? activeTab!.name : null,
        activeWorkspaceName: activeWorkspace?.title,
        isPlusHost: isPlusWebHost,
      ),
      builder: (context, child) {
        final brightness = _resolveActiveBrightness(
          effectiveThemeMode,
          MediaQuery.platformBrightnessOf(context),
        );
        final materialTheme = AppTheme.themeForPalette(
          colorTheme,
          brightness: brightness,
          radius: radius,
          scaling: scaling,
        );
        final tokens = materialTheme.appTokens;
        return Theme(
          data: materialTheme,
          child: DefaultSelectionStyle(
            selectionColor: tokens.textSelectionHighlight,
            cursorColor: tokens.accent,
            child: ScaffoldMessenger(
              child: MixScope.inherit(
                colors: AppMixTokens.colors(tokens),
                child: AppAccessibilityScope(
                  settings: accessibility,
                  child: Overlay.wrap(
                    child: DesktopWindowTitleBar(
                      child: RuntimeBootstrap(
                        initialization: _runtimeInitialization,
                        bootstrap: defaultSupabaseBootstrap,
                        routeInformation: _router.routeInformationProvider,
                        child: child ?? const BootstrapFatalErrorSurface(),
                      ),
                    ),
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
