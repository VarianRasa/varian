import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/app/supabase_bootstrap.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/theme_mode_provider.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/data/local/durable/durable_project_store.dart';
import 'package:varian/data/local/durable/project_session.dart';
import 'package:varian/data/remote/supabase_service.dart';
import 'package:varian/domain/models/workspace_governance.dart';
import 'package:varian/features/canvas/presentation/canvas_screen.dart';
import 'package:varian/features/canvas/state/pinned_tools_provider.dart';
import 'package:varian/features/canvas/state/tool_provider.dart';
import 'package:varian/features/settings/domain/settings_models.dart';
import 'package:varian/features/settings/presentation/settings_screen.dart';
import 'package:varian/features/settings/state/settings_controller.dart';
import 'package:varian/main.dart';

void main() {
  testWidgets(
    'production Settings route applies and persists every accessibility preference',
    (tester) async {
      final previousFocusStrategy = FocusManager.instance.highlightStrategy;
      tester.view.physicalSize = const Size(1000, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        expect(FocusManager.instance.highlightStrategy, previousFocusStrategy);
      });

      SharedPreferences.setMockInitialValues({});
      defaultSupabaseBootstrap.markUnavailable();
      final preferences = await SharedPreferences.getInstance();
      final settingsRepository = SettingsRepository(preferences: preferences);
      final durableStore = DurableProjectStore(
        database: ProjectDurableDatabase(NativeDatabase.memory()),
      );
      addTearDown(durableStore.close);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            durableProjectStoreProvider.overrideWithValue(durableStore),
            settingsRepositoryProvider.overrideWithValue(settingsRepository),
            supabaseClientProvider.overrideWithValue(null),
          ],
          child: const CreativeCanvasApp(),
        ),
      );
      await tester.pumpAndSettle();

      final canvas = find.byType(CanvasScreen);
      expect(canvas, findsOneWidget);
      final router = GoRouter.of(tester.element(canvas));
      router.go('/settings/accessibility');
      await tester.pumpAndSettle();

      final settingsScreen = find.byType(SettingsScreen);
      expect(settingsScreen, findsOneWidget);
      final context = tester.element(settingsScreen);

      Future<void> toggle(String label) async {
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: label);
      }

      await toggle('Reduced motion');
      expect(MediaQuery.disableAnimationsOf(context), isTrue);

      await toggle('High contrast');
      expect(MediaQuery.highContrastOf(context), isTrue);
      final highContrastTokens = Theme.of(context).appTokens;
      expect(highContrastTokens.textMuted, highContrastTokens.text);
      expect(highContrastTokens.panelBorder, highContrastTokens.text);

      await toggle('Always show focus indicator');
      expect(FocusManager.instance.highlightStrategy, previousFocusStrategy);

      await toggle('Keyboard-only navigation');
      expect(MediaQuery.accessibleNavigationOf(context), isTrue);
      expect(
        FocusManager.instance.highlightStrategy,
        FocusHighlightStrategy.alwaysTraditional,
      );
      await toggle('Keyboard-only navigation');
      expect(MediaQuery.accessibleNavigationOf(context), isFalse);
      expect(FocusManager.instance.highlightStrategy, previousFocusStrategy);

      await toggle('Always show focus indicator');
      expect(
        FocusManager.instance.highlightStrategy,
        FocusHighlightStrategy.alwaysTraditional,
      );

      await toggle('Force right-to-left layout');
      expect(Directionality.of(context), TextDirection.rtl);

      await toggle('Larger text');
      expect(MediaQuery.textScalerOf(context).scale(10), closeTo(12, 0.001));

      final storedKey = settingsRepository.key(
        scope: SettingsScope.device,
        subjectId: 'runtime',
        setting: 'accessibility',
      );
      expect(preferences.getString(storedKey), isNotNull);
      final storedSettings = await settingsRepository.read(
        scope: SettingsScope.device,
        subjectId: 'runtime',
        fallback: const AccessibilitySettings(),
        codec: const AccessibilitySettingsCodec(),
        setting: 'accessibility',
      );
      expect(storedSettings.value.reducedMotion, isTrue);
      expect(storedSettings.value.highContrast, isTrue);
      expect(storedSettings.value.keyboardOnly, isFalse);
      expect(storedSettings.value.alwaysShowFocus, isTrue);
      expect(storedSettings.value.forceRtl, isTrue);
      expect(storedSettings.value.largerText, isTrue);
      expect(storedSettings.value.textScaleFactor, 1.2);

      tester.view.physicalSize = const Size(390, 480);
      router.go('/'); // guest canvas now lives at the root route
      await tester.pumpAndSettle();

      expect(canvas, findsOneWidget);
      final canvasContext = tester.element(canvas);
      expect(Directionality.of(canvasContext), TextDirection.rtl);
      expect(MediaQuery.disableAnimationsOf(canvasContext), isTrue);
      expect(MediaQuery.highContrastOf(canvasContext), isTrue);
      expect(
        MediaQuery.textScalerOf(canvasContext).scale(10),
        closeTo(12, 0.001),
      );
      expect(
        FocusManager.instance.highlightStrategy,
        FocusHighlightStrategy.alwaysTraditional,
      );
      final canvasBounds = tester.getRect(canvas);
      expect(canvasBounds.left, greaterThanOrEqualTo(0));
      expect(canvasBounds.top, greaterThanOrEqualTo(0));
      expect(canvasBounds.right, lessThanOrEqualTo(390));
      expect(canvasBounds.bottom, lessThanOrEqualTo(480));

      final studioMenu = find.byKey(const ValueKey('workspace-studio-menu'));
      if (studioMenu.evaluate().isNotEmpty) {
        expect(studioMenu, findsOneWidget);
      } else {
        expect(
          find.byKey(const ValueKey('workspace-studio-switcher')),
          findsOneWidget,
        );
      }

      ProviderScope.containerOf(
          canvasContext,
        ).read(pinnedToolsProvider.notifier)
        ..pin(CanvasTool.tableGrid)
        ..pin(CanvasTool.mindMap);
      await tester.pumpAndSettle();

      for (final entry in const [
        ('Boards', 'canvas-toolbar-tool-tableGrid'),
        ('Diagrams', 'canvas-toolbar-tool-mindMap'),
      ]) {
        final (category, toolKey) = entry;
        final target = find.byKey(ValueKey(toolKey));
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        expect(target.hitTestable(), findsOneWidget, reason: category);
        await tester.tap(target);
        await tester.pumpAndSettle();

        final flyout = find.byKey(
          const ValueKey('canvas-toolbar-flyout-scroll'),
        );
        final palette = find
            .ancestor(of: flyout, matching: find.byType(AppFloatingBar))
            .first;
        final paletteBounds = tester.getRect(palette);
        expect(paletteBounds.left, greaterThanOrEqualTo(0), reason: category);
        expect(paletteBounds.top, greaterThanOrEqualTo(0), reason: category);
        expect(paletteBounds.right, lessThanOrEqualTo(390), reason: category);
        expect(paletteBounds.bottom, lessThanOrEqualTo(480), reason: category);
        expect(paletteBounds.center.dx, closeTo(195, 8), reason: category);
        expect(tester.takeException(), isNull, reason: category);
      }
    },
  );

  testWidgets(
    'production Appearance route applies and persists every palette',
    (tester) async {
      final previousFocusStrategy = FocusManager.instance.highlightStrategy;
      tester.view.physicalSize = const Size(1000, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        expect(FocusManager.instance.highlightStrategy, previousFocusStrategy);
      });

      SharedPreferences.setMockInitialValues({});
      defaultSupabaseBootstrap.markUnavailable();
      final preferences = await SharedPreferences.getInstance();
      final settingsRepository = SettingsRepository(preferences: preferences);
      final durableStore = DurableProjectStore(
        database: ProjectDurableDatabase(NativeDatabase.memory()),
      );
      addTearDown(durableStore.close);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            durableProjectStoreProvider.overrideWithValue(durableStore),
            settingsRepositoryProvider.overrideWithValue(settingsRepository),
            supabaseClientProvider.overrideWithValue(null),
          ],
          child: const CreativeCanvasApp(),
        ),
      );
      await tester.pumpAndSettle();

      final canvas = find.byType(CanvasScreen);
      final settings = find.byType(SettingsScreen);
      final routeHost = canvas.evaluate().isNotEmpty ? canvas : settings;
      final router = GoRouter.of(tester.element(routeHost));
      router.go('/settings/appearance');
      await tester.pumpAndSettle();

      final settingsScreen = find.byType(SettingsScreen);
      final container = ProviderScope.containerOf(
        tester.element(settingsScreen),
      );
      await container.read(appColorThemeProvider.notifier).ready;

      for (final palette in appColorThemeChoices) {
        final paletteOption = find.byKey(
          ValueKey('settings-color-scheme-${palette.name}'),
        );
        await tester.ensureVisible(paletteOption);
        await tester.tap(paletteOption);
        await tester.pumpAndSettle();

        expect(container.read(appColorThemeProvider), palette);
        final theme = Theme.of(tester.element(settingsScreen));
        final tokens = theme.appTokens;
        final expected = AppTokens.forPalette(palette);
        expect(tokens.canvas, expected.canvas);
        expect(tokens.panel, expected.panel);
        expect(tokens.accent, expected.accent);
        expect(tester.takeException(), isNull, reason: palette.name);
      }

      final savedPalette = await settingsRepository.read(
        scope: SettingsScope.device,
        subjectId: 'runtime',
        fallback: AppColorTheme.blueprint,
        codec: const AppColorThemeCodec(),
        setting: 'color_theme',
      );
      expect(savedPalette.value, appColorThemeChoices.last);
    },
  );
}
