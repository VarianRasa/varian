import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:go_router/go_router.dart';
import 'package:media_kit/media_kit.dart';
import 'package:just_audio_media_kit/just_audio_media_kit.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'app/platform/desktop_window_manager.dart';
import 'app/runtime_bootstrap.dart';
import 'app/theme.dart';
import 'app/theme_mode_provider.dart';
import 'features/canvas/presentation/canvas_screen.dart';
import 'features/home/presentation/home_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  JustAudioMediaKit.ensureInitialized();

  if (kIsWeb) {
    BrowserContextMenu.disableContextMenu();
  } else if (defaultTargetPlatform == TargetPlatform.windows) {
    await desktopWindowManager.ensureInitialized();
  }

  runApp(
    ProviderScope(
      child: RuntimeBootstrap(
        initialization: _initializeRuntimeServices(),
        child: const CreativeCanvasApp(),
      ),
    ),
  );
}

Future<void> _initializeRuntimeServices() async {
  // Keep local project rendering independent from optional backend startup.
  // Let the local shell paint before optional backend work can consume the UI
  // isolate during the first project-library frame.
  await WidgetsBinding.instance.endOfFrame;

  try {
    final prefs = await SharedPreferences.getInstance();
    final url = prefs.getString('cfg_supabase_url');
    final anonKey = prefs.getString('cfg_supabase_anon_key');
    if (url != null &&
        url.isNotEmpty &&
        anonKey != null &&
        anonKey.isNotEmpty) {
      await Supabase.initialize(url: url, publishableKey: anonKey);
      debugPrint('[Main] Supabase initialized successfully.');
    }
  } catch (_) {
    debugPrint('[Main] Supabase initialization failed.');
  }
}

final _router = GoRouter(
  initialLocation: '/',
  routes: [
    GoRoute(path: '/', builder: (context, state) => const HomeScreen()),
    GoRoute(
      path: '/share/:id',
      builder: (context, state) {
        final projectId = state.pathParameters['id'] ?? '';
        return CanvasScreen(
          projectId: projectId,
          projectName: 'Shared Canvas Document',
          readOnly: true,
        );
      },
    ),
  ],
);

class CreativeCanvasApp extends ConsumerWidget {
  const CreativeCanvasApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(themeModeProvider);
    final foruiTheme = resolveForuiTheme(context, mode);
    return MaterialApp.router(
      title: 'Creative Canvas Studio',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: mode,
      routerConfig: _router,
      localizationsDelegates: const [
        ...FLocalizations.localizationsDelegates,
        FlutterQuillLocalizations.delegate,
      ],
      supportedLocales: FlutterQuillLocalizations.supportedLocales,
      builder: (context, child) => FTheme(
        data: foruiTheme,
        platform: resolveForuiPlatform(),
        child: FAccessibilityScope(
          data: const FAccessibility(
            accessibleNavigation: false,
            motion: FAccessibilityMotion.all,
            focusHighlight: true,
          ),
          child: FToaster(
            child: FTooltipGroup(child: child ?? const SizedBox.shrink()),
          ),
        ),
      ),
    );
  }
}
