import 'dart:async';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/app/localization/app_localizations.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/theme_mode_provider.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/features/canvas/state/canvas_panel_preferences_provider.dart';
import 'package:varian/features/notes/data/local_notes_vault_repository.dart';
import 'package:varian/features/notes/domain/notes_settings.dart';
import 'package:varian/features/settings/domain/settings_models.dart';
import 'package:varian/features/notes/state/notes_preferences_provider.dart';
import 'package:varian/features/settings/presentation/settings_screen.dart';
import 'package:varian/features/settings/state/settings_controller.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets(
    'Appearance panel controls update theme mode, color scheme, radius, and scaling',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1100, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final repository = SettingsRepository(
        preferences: await SharedPreferences.getInstance(),
      );
      final router = _router(
        repository,
        initialLocation: '/settings/appearance',
      );

      await tester.pumpWidget(_app(router, repository));
      await tester.pumpAndSettle();

      final container = ProviderScope.containerOf(
        tester.element(find.byType(SettingsScreen)),
      );
      expect(container.read(appColorThemeProvider), AppColorTheme.slate);
      expect(container.read(themeModeProvider), ThemeMode.system);
      expect(container.read(appThemeRadiusProvider), 0.5);
      expect(container.read(appThemeScalingProvider), 1.0);

      // Theme Mode segmented buttons
      for (final mode in ThemeMode.values) {
        expect(
          find.byKey(ValueKey('settings-theme-mode-${mode.name}')),
          findsOneWidget,
        );
      }
      await tester.tap(find.byKey(const ValueKey('settings-theme-mode-dark')));
      await tester.pumpAndSettle();
      expect(container.read(themeModeProvider), ThemeMode.dark);

      await tester.tap(find.byKey(const ValueKey('settings-theme-mode-light')));
      await tester.pumpAndSettle();
      expect(container.read(themeModeProvider), ThemeMode.light);

      // Color Scheme chips (all 10 official shadcn_flutter schemes)
      for (final choice in appColorThemeChoices) {
        expect(
          find.byKey(ValueKey('settings-color-scheme-${choice.name}')),
          findsOneWidget,
        );
      }
      final blueChip = find.byKey(const ValueKey('settings-color-scheme-blue'));
      await tester.ensureVisible(blueChip);
      await tester.tap(blueChip);
      await tester.pumpAndSettle();
      expect(container.read(appColorThemeProvider), AppColorTheme.blue);

      // Corner Radius buttons
      for (final radius in appThemeRadiusChoices) {
        expect(find.byKey(ValueKey('settings-radius-$radius')), findsOneWidget);
      }
      final sharpRadius = find.byKey(const ValueKey('settings-radius-0.0'));
      await tester.ensureVisible(sharpRadius);
      await tester.tap(sharpRadius);
      await tester.pumpAndSettle();
      expect(container.read(appThemeRadiusProvider), 0.0);

      // Interface Scaling buttons
      for (final scaling in appThemeScalingChoices) {
        expect(
          find.byKey(ValueKey('settings-scaling-$scaling')),
          findsOneWidget,
        );
      }
      final compactScaling = find.byKey(
        const ValueKey('settings-scaling-0.75'),
      );
      await tester.ensureVisible(compactScaling);
      await tester.tap(compactScaling);
      await tester.pumpAndSettle();
      expect(container.read(appThemeScalingProvider), 0.75);
      expect(
        find.byKey(const ValueKey('appearance-scaling-slider')),
        findsOneWidget,
      );

      // Canvas panels minimize vs always maximize preference
      expect(
        container.read(canvasPanelPreferencesProvider).keepBezelPanelsMaximized,
        isFalse,
      );
      final minimizePanels = find.byKey(
        const ValueKey('settings-canvas-panels-minimize'),
      );
      final maximizePanels = find.byKey(
        const ValueKey('settings-canvas-panels-maximize'),
      );
      expect(minimizePanels, findsOneWidget);
      expect(maximizePanels, findsOneWidget);

      await tester.ensureVisible(maximizePanels);
      await tester.tap(maximizePanels);
      await tester.pumpAndSettle();
      expect(
        container.read(canvasPanelPreferencesProvider).keepBezelPanelsMaximized,
        isTrue,
      );

      await tester.ensureVisible(minimizePanels);
      await tester.tap(minimizePanels);
      await tester.pumpAndSettle();
      expect(
        container.read(canvasPanelPreferencesProvider).keepBezelPanelsMaximized,
        isFalse,
      );

      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Appearance renders inline 10-palette swatches without redundant modal button',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1100, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final repository = SettingsRepository(
        preferences: await SharedPreferences.getInstance(),
      );
      final router = _router(
        repository,
        initialLocation: '/settings/appearance',
      );

      await tester.pumpWidget(_app(router, repository));
      await tester.pumpAndSettle();

      final container = ProviderScope.containerOf(
        tester.element(find.byType(SettingsScreen)),
      );
      expect(container.read(appColorThemeProvider), AppColorTheme.slate);
      expect(find.text('Change palette'), findsNothing);
      expect(find.text('Color scheme'), findsOneWidget);
      final readout = find.byKey(
        const ValueKey('settings-active-palette-readout'),
      );
      expect(readout, findsOneWidget);
      expect(
        find.descendant(of: readout, matching: find.text('Slate')),
        findsOneWidget,
      );

      for (final choice in appColorThemeChoices) {
        expect(
          find.byKey(ValueKey('settings-color-scheme-${choice.name}')),
          findsOneWidget,
        );
      }

      final zincChip = find.byKey(const ValueKey('settings-color-scheme-zinc'));
      await tester.ensureVisible(zincChip);
      await tester.tap(zincChip);
      await tester.pumpAndSettle();

      expect(container.read(appColorThemeProvider), AppColorTheme.zinc);
      expect(
        find.descendant(of: readout, matching: find.text('Zinc')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Appearance controls support keyboard focus rings, activation, and 44px hit targets',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1100, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final semantics = tester.ensureSemantics();
      final repository = SettingsRepository(
        preferences: await SharedPreferences.getInstance(),
      );
      final router = _router(
        repository,
        initialLocation: '/settings/appearance',
      );

      await tester.pumpWidget(_app(router, repository));
      await tester.pumpAndSettle();

      final container = ProviderScope.containerOf(
        tester.element(find.byType(SettingsScreen)),
      );

      final darkMode = find.byKey(const ValueKey('settings-theme-mode-dark'));
      final blueScheme = find.byKey(
        const ValueKey('settings-color-scheme-blue'),
      );
      final sharpRadius = find.byKey(const ValueKey('settings-radius-0.0'));
      final compactScaling = find.byKey(
        const ValueKey('settings-scaling-0.75'),
      );

      for (final control in [
        darkMode,
        blueScheme,
        sharpRadius,
        compactScaling,
      ]) {
        expect(
          tester.getSize(control).height,
          greaterThanOrEqualTo(AppControlSize.minimumHitTarget),
        );
        final data = tester.getSemantics(control).getSemanticsData();
        expect(data.flagsCollection.isButton, isTrue);
        expect(data.hasAction(ui.SemanticsAction.tap), isTrue);
      }

      Future<void> focusAndActivate(
        Finder control,
        LogicalKeyboardKey key,
      ) async {
        final previousStrategy = FocusManager.instance.highlightStrategy;
        FocusManager.instance.highlightStrategy =
            FocusHighlightStrategy.alwaysTraditional;
        addTearDown(() {
          FocusManager.instance.highlightStrategy = previousStrategy;
        });
        final target = find.descendant(
          of: control,
          matching: find.byType(GestureDetector),
        );
        final focusNode = Focus.of(tester.element(target.first));
        focusNode.requestFocus();
        await tester.pumpAndSettle();
        final containerWidget = tester.widget<AnimatedContainer>(
          find
              .descendant(of: control, matching: find.byType(AnimatedContainer))
              .first,
        );
        final focusDecoration =
            containerWidget.foregroundDecoration as BoxDecoration?;
        expect(focusDecoration, isNotNull);
        expect((focusDecoration!.border! as Border).top.width, AppBorder.focus);
        await tester.sendKeyEvent(key);
        await tester.pumpAndSettle();
      }

      await focusAndActivate(darkMode, LogicalKeyboardKey.enter);
      expect(container.read(themeModeProvider), ThemeMode.dark);

      await focusAndActivate(blueScheme, LogicalKeyboardKey.space);
      expect(container.read(appColorThemeProvider), AppColorTheme.blue);

      await focusAndActivate(sharpRadius, LogicalKeyboardKey.enter);
      expect(container.read(appThemeRadiusProvider), 0.0);

      await focusAndActivate(compactScaling, LogicalKeyboardKey.space);
      expect(container.read(appThemeScalingProvider), 0.75);

      expect(tester.takeException(), isNull);
      semantics.dispose();
    },
  );

  testWidgets('Appearance localizes all section labels in Indonesian', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1100, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final repository = SettingsRepository(
      preferences: await SharedPreferences.getInstance(),
    );
    final router = _router(repository, initialLocation: '/settings/appearance');

    await tester.pumpWidget(
      _app(router, repository, locale: const Locale('id')),
    );
    await tester.pumpAndSettle();

    expect(find.text('Mode tema'), findsOneWidget);
    expect(find.text('Sistem'), findsOneWidget);
    expect(find.text('Terang'), findsOneWidget);
    expect(find.text('Gelap'), findsOneWidget);
    expect(find.text('Skema warna'), findsOneWidget);
    expect(find.text('Radius sudut'), findsOneWidget);
    expect(find.text('Skala antarmuka'), findsOneWidget);
    expect(find.text('Pratinjau langsung'), findsOneWidget);
    expect(find.text('Utama'), findsOneWidget);
    expect(find.text('Sekunder'), findsOneWidget);
    expect(find.text('Permukaan redup'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Appearance inline swatches stay reachable at compact width with large text',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 568));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final repository = SettingsRepository(
        preferences: await SharedPreferences.getInstance(),
      );
      final router = _router(
        repository,
        initialLocation: '/settings/appearance',
      );

      await tester.pumpWidget(_app(router, repository, largeText: true));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('settings-compact-nav-strip')),
        findsOneWidget,
      );
      final slateChip = find.byKey(
        const ValueKey('settings-color-scheme-slate'),
      );
      await tester.ensureVisible(slateChip);
      await tester.pumpAndSettle();

      expect(slateChip, findsOneWidget);
      expect(tester.getRect(slateChip).bottom, lessThanOrEqualTo(568));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Settings overview links to working appearance and accessibility sections',
    (tester) async {
      final repository = SettingsRepository(
        preferences: await SharedPreferences.getInstance(),
      );
      final router = _router(repository, initialLocation: '/settings');

      await tester.pumpWidget(_app(router, repository));
      await tester.pumpAndSettle();

      final appearance = find.byKey(
        const ValueKey('settings-overview-appearance'),
      );
      expect(appearance, findsOneWidget);
      await tester.tap(appearance);
      await tester.pumpAndSettle();
      expect(
        router.routeInformationProvider.value.uri.path,
        '/settings/appearance',
      );
      expect(find.text('Color scheme'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('settings-color-scheme-slate')),
        findsOneWidget,
      );

      router.go('/settings');
      await tester.pumpAndSettle();
      final accessibility = find.byKey(
        const ValueKey('settings-overview-accessibility'),
      );
      await tester.tap(accessibility);
      await tester.pumpAndSettle();
      expect(
        router.routeInformationProvider.value.uri.path,
        '/settings/accessibility',
      );
      expect(
        find.text(
          'Adjust motion, contrast, focus, layout direction, and text size.',
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets('Notes panel updates both sidebar defaults and persists them', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1100, 1100));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final prefs = await SharedPreferences.getInstance();
    final repository = SettingsRepository(preferences: prefs);
    final router = _router(repository, initialLocation: '/settings/notes');

    await tester.pumpWidget(_app(router, repository));
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(SettingsScreen)),
    );
    await container.read(notesSettingsProvider.notifier).ready;
    await tester.pumpAndSettle();

    final left = find.byKey(const ValueKey('notes-settings-left-sidebar'));
    final right = find.byKey(const ValueKey('notes-settings-right-sidebar'));
    expect(tester.widget<UiSwitch>(left).value, isTrue);
    expect(tester.widget<UiSwitch>(right).value, isTrue);
    await tester.ensureVisible(left);
    await tester.tap(find.text('Start with left sidebar open'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(right);
    await tester.tap(find.text('Start with right sidebar open'));
    await tester.pumpAndSettle();
    expect(
      container.read(notesSettingsProvider).startWithLeftSidebarOpen,
      isFalse,
    );
    expect(
      container.read(notesSettingsProvider).startWithRightSidebarOpen,
      isFalse,
    );

    final reloaded = SettingsRepository(preferences: prefs);
    final envelope = await reloaded.read<NotesSettings>(
      scope: SettingsScope.device,
      subjectId: localNotesGuestAccountId,
      fallback: NotesSettings.defaults,
      codec: const NotesSettingsCodec(),
      setting: 'notes',
    );
    expect(envelope.value.startWithLeftSidebarOpen, isFalse);
    expect(envelope.value.startWithRightSidebarOpen, isFalse);
  });

  testWidgets(
    'Notes panel updates default view mode and sort through the provider',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1100, 1100));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final repository = SettingsRepository(
        preferences: await SharedPreferences.getInstance(),
      );
      final router = _router(repository, initialLocation: '/settings/notes');

      await tester.pumpWidget(_app(router, repository));
      await tester.pumpAndSettle();

      final container = ProviderScope.containerOf(
        tester.element(find.byType(SettingsScreen)),
      );
      await container.read(notesSettingsProvider.notifier).ready;
      await tester.pumpAndSettle();

      expect(container.read(notesSettingsProvider), NotesSettings.defaults);
      expect(
        find.byKey(const ValueKey('notes-settings-default-view-mode')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('notes-settings-left-sidebar')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('notes-settings-right-sidebar')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('notes-settings-sort-alphabetical')),
        findsOneWidget,
      );

      final splitTab = find.text('Split');
      await tester.ensureVisible(splitTab);
      await tester.tap(splitTab);
      await tester.pumpAndSettle();
      expect(
        container.read(notesSettingsProvider).defaultViewMode,
        NotesDefaultViewMode.split,
      );

      final sortSwitch = find.byKey(
        const ValueKey('notes-settings-sort-alphabetical'),
      );
      await tester.ensureVisible(sortSwitch);
      await tester.tap(find.text('Sort alphabetically by default'));
      await tester.pumpAndSettle();
      expect(
        container.read(notesSettingsProvider).sortAlphabeticalByDefault,
        isTrue,
      );

      expect(find.text('Open Notes Vault'), findsOneWidget);
      expect(find.text('Notes Spatial Canvas'), findsOneWidget);
      expect(find.text('Templates'), findsOneWidget);
      expect(find.text('Knowledge graph'), findsOneWidget);
      expect(find.text('Trash'), findsWidgets);

      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Notes settings quick links navigate to Notes Vault and Notes Spatial Canvas',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 960);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final repository = SettingsRepository(
        preferences: await SharedPreferences.getInstance(),
      );
      final router = GoRouter(
        initialLocation: '/settings/notes',
        routes: [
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
            path: '/notes',
            builder: (_, _) => const Scaffold(body: Text('NotesVaultTarget')),
          ),
          GoRoute(
            path: '/notes/canvas',
            builder: (_, _) => const Scaffold(body: Text('NotesCanvasTarget')),
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(_app(router, repository));
      await tester.pumpAndSettle();

      final vaultLink = find.byKey(
        const ValueKey('settings-overview-notes-vault'),
      );
      await tester.ensureVisible(vaultLink);
      await tester.tap(vaultLink);
      await tester.pumpAndSettle();
      expect(find.text('NotesVaultTarget'), findsOneWidget);

      router.go('/settings/notes');
      await tester.pumpAndSettle();
      final canvasLink = find.byKey(
        const ValueKey('settings-overview-notes-canvas'),
      );
      await tester.ensureVisible(canvasLink);
      await tester.tap(canvasLink);
      await tester.pumpAndSettle();
      expect(find.text('NotesCanvasTarget'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Integrations describes that this section has no controls', (
    tester,
  ) async {
    final repository = SettingsRepository(
      preferences: await SharedPreferences.getInstance(),
    );
    final router = _router(
      repository,
      initialLocation: '/settings/integrations',
    );

    await tester.pumpWidget(
      _app(router, repository, locale: const Locale('id')),
    );
    await tester.pumpAndSettle();

    expect(find.text('Tidak ada kontrol integrasi'), findsOneWidget);
    expect(
      find.text('Pengaturan integrasi tidak tersedia di bagian ini.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('canonical settings sections navigate without replacing routes', (
    tester,
  ) async {
    final repository = SettingsRepository(
      preferences: await SharedPreferences.getInstance(),
    );
    late GoRouter router;
    router = _router(repository, initialLocation: '/settings');

    await tester.pumpWidget(_app(router, repository));
    await tester.pumpAndSettle();

    expect(find.text('Overview'), findsWidgets);
    expect(router.routeInformationProvider.value.uri.path, '/settings');

    await tester.tap(find.text('Appearance').first);
    await tester.pumpAndSettle();
    expect(
      router.routeInformationProvider.value.uri.path,
      '/settings/appearance',
    );
    expect(find.text('Appearance'), findsWidgets);

    await tester.tap(find.text('Accessibility').first);
    await tester.pumpAndSettle();
    expect(
      router.routeInformationProvider.value.uri.path,
      '/settings/accessibility',
    );
    expect(find.text('Reduced motion'), findsOneWidget);
    expect(find.byType(SwitchListTile), findsNothing);
    expect(find.byType(UiSwitch), findsNWidgets(6));

    await tester.tap(find.text('Reduced motion'));
    await tester.pumpAndSettle();
    expect(tester.widget<UiSwitch>(find.byType(UiSwitch).first).value, isTrue);

    await tester.tap(find.text('Keyboard-only navigation'));
    await tester.pumpAndSettle();
    expect(tester.widget<UiSwitch>(find.byType(UiSwitch).at(2)).value, isTrue);

    await tester.tap(find.text('Integrations').first);
    await tester.pumpAndSettle();
    expect(
      router.routeInformationProvider.value.uri.path,
      '/settings/integrations',
    );
    expect(find.text('Integrations'), findsWidgets);

    await tester.tap(find.text('Close').first);
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/');
    expect(find.text('Canvas workspace'), findsOneWidget);
  });

  testWidgets('close action exits settings from overview', (tester) async {
    final repository = SettingsRepository(
      preferences: await SharedPreferences.getInstance(),
    );
    final router = _router(repository, initialLocation: '/settings');

    await tester.pumpWidget(_app(router, repository));
    await tester.pumpAndSettle();

    final close = find.text('Close').first;
    expect(close, findsOneWidget);
    await tester.tap(close);
    await tester.pumpAndSettle();

    expect(router.routeInformationProvider.value.uri.path, '/');
    expect(find.text('Canvas workspace'), findsOneWidget);
  });

  testWidgets('settings navigation exposes the active section as selected', (
    tester,
  ) async {
    final repository = SettingsRepository(
      preferences: await SharedPreferences.getInstance(),
    );
    final router = _router(repository, initialLocation: '/settings/appearance');

    await tester.pumpWidget(_app(router, repository));
    await tester.pumpAndSettle();

    expect(
      tester
          .getSemantics(
            find.byKey(const ValueKey('settings-section-appearance')),
          )
          .flagsCollection
          .isSelected,
      ui.Tristate.isTrue,
    );
    expect(
      tester
          .getSemantics(
            find.byKey(const ValueKey('settings-section-integrations')),
          )
          .flagsCollection
          .isSelected,
      ui.Tristate.isFalse,
    );
  });

  testWidgets('settings sections expose one actionable semantic button', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final repository = SettingsRepository(
      preferences: await SharedPreferences.getInstance(),
    );
    final router = _router(repository, initialLocation: '/settings');

    await tester.pumpWidget(_app(router, repository));
    await tester.pumpAndSettle();

    for (final section in [
      ('overview', 'Overview'),
      ('appearance', 'Appearance'),
      ('accessibility', 'Accessibility'),
      ('integrations', 'Integrations'),
    ]) {
      final node = tester.getSemantics(
        find.byKey(ValueKey('settings-section-${section.$1}')),
      );
      final data = node.getSemanticsData();
      expect(data.label, section.$2);
      expect(data.flagsCollection.isButton, isTrue);
      expect(data.hasAction(ui.SemanticsAction.tap), isTrue);
      expect(
        node.rect.height,
        greaterThanOrEqualTo(AppControlSize.minimumHitTarget),
      );
    }
    semantics.dispose();
  });

  testWidgets('accessibility settings expose six named toggle controls', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final repository = SettingsRepository(
      preferences: await SharedPreferences.getInstance(),
    );
    final router = _router(
      repository,
      initialLocation: '/settings/accessibility',
    );

    await tester.pumpWidget(_app(router, repository));
    await tester.pumpAndSettle();

    for (final label in [
      'Reduced motion',
      'High contrast',
      'Keyboard-only navigation',
      'Always show focus indicator',
      'Force right-to-left layout',
      'Larger text',
    ]) {
      final switchFinder = find.bySemanticsLabel(label);
      expect(switchFinder, findsOneWidget, reason: '$label needs one name.');
      expect(find.text(label), findsOneWidget);

      final data = tester.getSemantics(switchFinder).getSemanticsData();
      expect(data.flagsCollection.isEnabled, ui.Tristate.isTrue);
      expect(
        data.flagsCollection.isToggled,
        anyOf(ui.Tristate.isTrue, ui.Tristate.isFalse),
      );
      expect(data.hasAction(ui.SemanticsAction.tap), isTrue);
    }
    semantics.dispose();
  });

  testWidgets(
    'settings uses a compact horizontal navigation strip at compact width',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(520, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final repository = SettingsRepository(
        preferences: await SharedPreferences.getInstance(),
      );
      final router = _router(repository, initialLocation: '/settings');

      await tester.pumpWidget(_app(router, repository));
      await tester.pumpAndSettle();

      expect(find.byType(VerticalDivider), findsNothing);
      final navStrip = find.byKey(const ValueKey('settings-compact-nav-strip'));
      expect(navStrip, findsOneWidget);
      expect(
        tester.widget<SingleChildScrollView>(navStrip).scrollDirection,
        Axis.horizontal,
      );
      final overviewTab = tester.getRect(
        find.byKey(const ValueKey('settings-section-overview')),
      );
      final appearanceTab = tester.getRect(
        find.byKey(const ValueKey('settings-section-appearance')),
      );
      expect(overviewTab.top, closeTo(appearanceTab.top, 2));
      expect(appearanceTab.left, greaterThan(overviewTab.right));
      expect(find.text('Overview'), findsWidgets);
    },
  );

  testWidgets('settings uses navigation rail layout at expanded width', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1000, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final repository = SettingsRepository(
      preferences: await SharedPreferences.getInstance(),
    );
    final router = _router(repository, initialLocation: '/settings');

    await tester.pumpWidget(_app(router, repository));
    await tester.pumpAndSettle();

    expect(find.byType(VerticalDivider), findsNothing);
    expect(
      find.byKey(const ValueKey('settings-compact-nav-strip')),
      findsNothing,
    );
    final navigation = find.ancestor(
      of: find.byKey(const ValueKey('settings-section-overview')),
      matching: find.byType(UiSurface),
    );
    final navigationRect = tester.getRect(navigation.first);
    expect(navigationRect.width, 220);
    expect(navigationRect.left, greaterThanOrEqualTo(0));
    expect(navigationRect.right, lessThanOrEqualTo(1000));
    expect(navigationRect.top, greaterThanOrEqualTo(0));
    expect(navigationRect.bottom, lessThanOrEqualTo(800));
    expect(find.text('Overview'), findsWidgets);
  });

  testWidgets(
    'settings navigation mirrors at expanded width in RTL with large text',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1000, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final repository = SettingsRepository(
        preferences: await SharedPreferences.getInstance(),
      );
      final router = _router(repository, initialLocation: '/settings');

      await tester.pumpWidget(
        _app(router, repository, largeText: true, forceRtl: true),
      );
      await tester.pumpAndSettle();

      final navigation = find.ancestor(
        of: find.byKey(const ValueKey('settings-section-overview')),
        matching: find.byType(UiSurface),
      );
      final navigationRect = tester.getRect(navigation.first);
      expect(navigationRect.center.dx, greaterThan(500));
      expect(find.text('Overview'), findsWidgets);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('settings navigation works at both widths with large text', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final repository = SettingsRepository(
      preferences: await SharedPreferences.getInstance(),
    );
    final router = _router(repository, initialLocation: '/settings');

    await tester.pumpWidget(_app(router, repository, largeText: true));
    expect(tester.takeException(), isNull);
    await tester.pumpAndSettle();
    expect(find.byType(VerticalDivider), findsNothing);

    final accessibility = find.byKey(
      const ValueKey('settings-section-accessibility'),
    );
    await tester.ensureVisible(accessibility);
    await tester.tap(accessibility);
    await tester.pumpAndSettle();
    expect(
      router.routeInformationProvider.value.uri.path,
      '/settings/accessibility',
    );
    expect(find.text('Reduced motion'), findsOneWidget);
    for (final label in [
      'Reduced motion',
      'High contrast',
      'Keyboard-only navigation',
      'Always show focus indicator',
      'Force right-to-left layout',
      'Larger text',
    ]) {
      final switchLabel = find.text(label);
      await tester.ensureVisible(switchLabel);
      await tester.pumpAndSettle();
      expect(switchLabel, findsOneWidget);
    }
    expect(
      tester.getRect(find.text('Larger text')).bottom,
      lessThanOrEqualTo(568),
    );

    await tester.binding.setSurfaceSize(const Size(1000, 800));
    await tester.pumpAndSettle();
    expect(find.byType(VerticalDivider), findsNothing);
    expect(
      find.byKey(const ValueKey('settings-compact-nav-strip')),
      findsNothing,
    );
    expect(
      tester
          .getSemantics(
            find.byKey(const ValueKey('settings-section-accessibility')),
          )
          .flagsCollection
          .isSelected,
      ui.Tristate.isTrue,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('settings shows a visible retry state when readiness fails', (
    tester,
  ) async {
    final repository = SettingsRepository(
      preferences: await SharedPreferences.getInstance(),
    );

    final router = _router(repository, initialLocation: '/settings');

    await tester.pumpWidget(
      _app(
        router,
        repository,
        readinessOverride: settingsReadinessProvider.overrideWith(
          (ref) async => throw StateError('settings fixture failure'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Settings unavailable'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('settings fixture failure'), findsNothing);
  });
  testWidgets('settings readiness icon keeps the regular control size', (
    tester,
  ) async {
    final repository = SettingsRepository(
      preferences: await SharedPreferences.getInstance(),
    );
    final router = _router(repository, initialLocation: '/settings');

    await tester.pumpWidget(
      _app(
        router,
        repository,
        readinessOverride: settingsReadinessProvider.overrideWith(
          (ref) async => throw StateError('settings fixture failure'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final icon = tester.widget<Icon>(find.byIcon(shadcn.LucideIcons.settings));
    expect(icon.size, AppControlSize.regular);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'settings readiness state scrolls with large text in a compact viewport',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 568));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final repository = SettingsRepository(
        preferences: await SharedPreferences.getInstance(),
      );
      final router = _router(repository, initialLocation: '/settings');
      final readiness = Completer<void>();

      await tester.pumpWidget(
        _app(
          router,
          repository,
          largeText: true,
          readinessOverride: settingsReadinessProvider.overrideWith(
            (ref) => readiness.future,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final loadingMessage = find.text(
        'Saved values are retained while storage or cloud services are not ready.',
      );
      expect(find.text('Loading settings'), findsOneWidget);
      expect(loadingMessage, findsOneWidget);
      await tester.ensureVisible(loadingMessage);
      await tester.pumpAndSettle();

      expect(tester.getRect(loadingMessage).bottom, lessThanOrEqualTo(568));
      expect(tester.takeException(), isNull);
    },
  );
}

GoRouter _router(
  SettingsRepository repository, {
  required String initialLocation,
}) => GoRouter(
  initialLocation: initialLocation,
  routes: [
    GoRoute(
      path: '/',
      builder: (context, state) =>
          const Scaffold(body: Text('Canvas workspace')),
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
  ],
);

Widget _app(
  GoRouter router,
  SettingsRepository repository, {
  Override? readinessOverride,
  bool largeText = false,
  bool forceRtl = false,
  ThemeData? appTheme,
  Locale locale = const Locale('en'),
}) {
  final resolvedTheme = appTheme ?? AppTheme.darkTheme;
  final resolvedShadcnTheme = AppTheme.shadcnThemeFor(
    AppColorTheme.slate,
    brightness: resolvedTheme.brightness,
  );
  return ProviderScope(
    overrides: [
      settingsRepositoryProvider.overrideWithValue(repository),
      ?readinessOverride,
    ],
    child: MaterialApp.router(
      debugShowCheckedModeBanner: false,
      routerConfig: router,
      theme: resolvedTheme,
      locale: locale,
      localizationsDelegates: [
        if (shadcn.ShadcnLocalizations.delegate.isSupported(locale))
          shadcn.ShadcnLocalizations.delegate,
        CreativeStudioLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      supportedLocales: CreativeStudioLocalizations.supportedLocales,
      builder: (context, child) {
        final app = shadcn.Theme(
          data: resolvedShadcnTheme,
          child: AppThemeScope(
            data: resolvedTheme,
            child: Directionality(
              textDirection: forceRtl
                  ? TextDirection.rtl
                  : Directionality.of(context),
              child: SizedBox(child: child ?? const SizedBox.shrink()),
            ),
          ),
        );
        return largeText
            ? MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: const TextScaler.linear(2)),
                child: app,
              )
            : app;
      },
    ),
  );
}
