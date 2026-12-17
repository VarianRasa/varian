import 'package:drift/native.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/app/supabase_bootstrap.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/theme_mode_provider.dart';
import 'package:varian/data/local/durable/durable_project_store.dart';
import 'package:varian/data/local/durable/project_session.dart';
import 'package:varian/data/remote/supabase_service.dart';
import 'package:varian/features/canvas/presentation/canvas_screen.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_bezel_chrome.dart';
import 'package:varian/features/landing/presentation/feature_guides.dart';
import 'package:varian/features/landing/presentation/kinetic_mark.dart';
import 'package:varian/features/landing/presentation/landing_feature_video.dart';
import 'package:varian/features/landing/presentation/landing_screen.dart';
import 'package:varian/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    defaultSupabaseBootstrap.markUnavailable();
  });

  // The router is a process-global singleton whose location survives
  // between tests in this file. Reset it to the landing route before each
  // pump so a previous test's navigation cannot leak into the next one.
  Future<DurableProjectStore> pumpLanding(
    WidgetTester tester, {
    Size size = const Size(1440, 900),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
    final durableStore = DurableProjectStore(
      database: ProjectDurableDatabase(NativeDatabase.memory()),
    );
    addTearDown(durableStore.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          durableProjectStoreProvider.overrideWithValue(durableStore),
          supabaseClientProvider.overrideWithValue(null),
        ],
        child: const CreativeCanvasApp(),
      ),
    );
    await tester.pumpAndSettle();
    final landingCanvas = find.byKey(const ValueKey('landing-live-canvas'));
    if (landingCanvas.evaluate().isEmpty) {
      GoRouter.of(tester.element(find.byType(Scaffold).first)).go('/plus');
      await tester.pumpAndSettle();
    }
    return durableStore;
  }

  testWidgets('/plus route shows the landing with a live canvas and offer', (
    tester,
  ) async {
    await pumpLanding(tester);

    expect(tester.takeException(), isNull);
    expect(find.byType(LandingScreen), findsOneWidget);
    expect(find.byType(CanvasScreen), findsOneWidget);
    expect(find.byKey(const ValueKey('landing-live-canvas')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('landing-start-creating')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('landing-sign-in')), findsOneWidget);
    expect(find.byKey(const ValueKey('landing-open-settings')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('landing-open-workspace')),
      findsOneWidget,
    );
  });

  for (final reduce in [false, true]) {
    testWidgets('orbit pointer tilt and exit with reduced motion $reduce', (
      tester,
    ) async {
      final platform = tester.binding.platformDispatcher;
      platform.accessibilityFeaturesTestValue = FakeAccessibilityFeatures(
        disableAnimations: reduce,
      );
      addTearDown(platform.clearAccessibilityFeaturesTestValue);
      await pumpLanding(tester);
      final tilt = find.byKey(const ValueKey('tilt-engage-activities'));
      final center = tester.getCenter(tilt);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      Future<double> angleAt(Offset position) async {
        await mouse.moveTo(position);
        await tester.pumpAndSettle();
        return tester.widget<Transform>(tilt).transform.entry(0, 2);
      }

      expect(
        await angleAt(center - const Offset(28, 0)),
        reduce ? isZero : isPositive,
      );
      expect(
        await angleAt(center + const Offset(28, 0)),
        reduce ? isZero : isNegative,
      );
      expect(await angleAt(Offset.zero), isZero);
      await mouse.removePointer();
    });
  }

  testWidgets('orbit preview opens the matching guide', (tester) async {
    await pumpLanding(tester);
    final preview = find.byKey(const ValueKey('orbit-engage-activities'));
    final router = GoRouter.of(tester.element(preview));
    await tester.tap(preview);
    await tester.pumpAndSettle();
    expect(
      router.routeInformationProvider.value.uri.path,
      '/docs/engage-activities',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('rotation focus border stays clear of the first tour heading', (
    tester,
  ) async {
    await pumpLanding(tester, size: const Size(1280, 800));
    final object = find.byType(KineticMark);
    expect(
      tester.getTopRight(object).dx,
      lessThan(tester.getTopLeft(find.text('One shared canvas.')).dx),
    );
  });

  testWidgets('theme dock is present and configurable on the landing', (
    tester,
  ) async {
    await pumpLanding(tester);

    expect(
      find.byKey(const ValueKey('landing-configure-close')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('landing-configure-open')), findsNothing);
    expect(find.text('Theme configuration'), findsOneWidget);
    expect(find.text('Color palette'), findsOneWidget);
    expect(find.text('Corner radius'), findsOneWidget);
    expect(find.text('Interface scaling'), findsOneWidget);

    // The dock lives below the hero fold in the 3D theatre layout, so
    // scroll it into view before tapping its close control. The pinned
    // top bar overlays the viewport's top edge and ensureVisible aligns
    // to that edge, so drag the content back down into clear space.
    await tester.ensureVisible(
      find.byKey(const ValueKey('landing-configure-close')),
    );
    await tester.drag(
      find.byType(SingleChildScrollView).first,
      const Offset(0, 160),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('landing-configure-close')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(
      find.byKey(const ValueKey('landing-configure-open')),
      findsOneWidget,
    );

    await tester.ensureVisible(
      find.byKey(const ValueKey('landing-configure-open')),
    );
    await tester.drag(
      find.byType(SingleChildScrollView).first,
      const Offset(0, 160),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('landing-configure-open')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Theme configuration'), findsOneWidget);
  });

  testWidgets('palette choice applies to the landing theme live', (
    tester,
  ) async {
    await pumpLanding(tester);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(LandingScreen)),
    );
    final before = container.read(appColorThemeProvider);
    expect(before, AppColorTheme.slate);

    // Drag the content back down past ensureVisible's top alignment so
    // the chip clears the pinned top bar overlay.
    await tester.ensureVisible(find.text('Violet'));
    await tester.drag(
      find.byType(SingleChildScrollView).first,
      const Offset(0, 160),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Violet'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(container.read(appColorThemeProvider), AppColorTheme.violet);
    final tokens = Theme.of(
      tester.element(find.byType(LandingScreen)),
    ).appTokens;
    final expected = AppTokens.forPalette(AppColorTheme.violet);
    expect(tokens.canvas, expected.canvas);
    expect(tokens.accent, expected.accent);
  });

  testWidgets('start creating hands over to the workspace at /', (
    tester,
  ) async {
    await pumpLanding(tester);

    await tester.tap(find.byKey(const ValueKey('landing-start-creating')));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(LandingScreen), findsNothing);
    expect(find.byType(CanvasScreen), findsOneWidget);
    expect(find.byKey(const ValueKey('landing-live-canvas')), findsNothing);
    expect(find.text('Untitled Project'), findsOneWidget);
    final router = GoRouter.of(tester.element(find.byType(CanvasScreen)));
    expect(router.routeInformationProvider.value.uri.path, '/');
  });

  testWidgets('root route shows the guest canvas before the workspace', (
    tester,
  ) async {
    await pumpLanding(tester);
    final router = GoRouter.of(tester.element(find.byType(LandingScreen)));
    router.go('/');
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(LandingScreen), findsNothing);
    expect(find.byType(CanvasScreen), findsOneWidget);
    expect(router.routeInformationProvider.value.uri.path, '/');
  });

  testWidgets('scroll cue is tappable at the fold and fades on scroll', (
    tester,
  ) async {
    await pumpLanding(tester);

    final cue = find.byKey(const ValueKey('landing-scroll-cue'));
    expect(tester.takeException(), isNull);
    expect(cue, findsOneWidget);

    final scrollable = find
        .descendant(
          of: find.byType(LandingScreen),
          matching: find.byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          ),
        )
        .first;
    final position = tester.state<ScrollableState>(scrollable).position;
    expect(position.pixels, 0);

    await tester.tap(cue);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(position.pixels, greaterThan(120));

    // Past the first 120px the cue fades out and stops taking taps. The
    // nearest Opacity above the button is the scroll fade; the entrance
    // layer's Opacity sits further out and stays at 1 once settled.
    final cueOpacity = tester.widget<Opacity>(
      find.ancestor(of: cue, matching: find.byType(Opacity)).first,
    );
    expect(cueOpacity.opacity, 0);
  });

  testWidgets('feature video section shows posters and play controls', (
    tester,
  ) async {
    await pumpLanding(tester);

    // The queue loads only near the showcase.
    expect(find.byType(LandingFeatureVideo), findsNothing);
    final section = find.byKey(
      const ValueKey('landing-feature-videos-section'),
    );
    expect(section, findsOneWidget);
    await tester.ensureVisible(section);
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('landing-feature-video-connectors')),
      findsOneWidget,
    );
    final posters = find.descendant(of: section, matching: find.byType(Image));
    expect(
      posters,
      findsNWidgets(featureGuides.where((g) => g.hasVideo).length),
    );
    final front = tester.getCenter(find.byType(LandingFeatureVideo));
    final centers = tester
        .widgetList<Image>(posters)
        .map((image) => tester.getCenter(find.byWidget(image)));
    expect(centers.any((p) => p.dx < front.dx - 360), isTrue);
    expect(centers.any((p) => p.dx > front.dx + 360), isTrue);
    expect(centers.any((p) => p.dy < front.dy - 240), isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('vertical scroll pins the showcase and reaches all recordings', (
    tester,
  ) async {
    await pumpLanding(tester);
    final expected = featureGuides.where((g) => g.hasVideo).map((g) => g.slug);
    final section = find.byKey(
      const ValueKey('landing-feature-videos-section'),
    );
    await tester.tap(find.byKey(const ValueKey('landing-features')));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Next videos'), findsNothing);
    final scroll = Scrollable.of(tester.element(section)).position;
    final start = scroll.pixels;
    final distance = tester.getSize(section).height - scroll.viewportDimension;
    final visited = <String>[];
    final counter = find.byKey(const ValueKey('feature-position'));
    final initialY = tester.getCenter(counter).dy;
    for (int i = 0; i < expected.length; i++) {
      scroll.jumpTo(start + distance * i / (expected.length - 1));
      await tester.pumpAndSettle();
      expect(tester.getCenter(counter).dy, closeTo(initialY, 1));
      expect(
        find.descendant(of: section, matching: find.byType(Image)),
        findsNWidgets(expected.length - i),
      );
      if (i > 0) {
        expect(
          find.byKey(ValueKey('landing-feature-video-card-${visited.last}')),
          findsNothing,
        );
      }
      expect(
        tester.getCenter(find.byType(LandingFeatureVideo)).dx,
        closeTo(tester.getCenter(section).dx, 1),
      );
      visited.add(
        tester
            .widget<LandingFeatureVideo>(find.byType(LandingFeatureVideo))
            .slug,
      );
    }
    expect(visited, unorderedEquals(expected));
    scroll.jumpTo(start);
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(counter).data, '01');
    expect(tester.takeException(), isNull);
  });

  testWidgets('a settled video keeps moving left until scroll reverses', (
    tester,
  ) async {
    await pumpLanding(tester);
    await tester.tap(find.byKey(const ValueKey('landing-features')));
    await tester.pumpAndSettle();
    final section = find.byKey(
      const ValueKey('landing-feature-videos-section'),
    );
    final scroll = Scrollable.of(tester.element(section)).position;
    final start = scroll.pixels;
    final first = find.byKey(
      const ValueKey('landing-feature-video-card-connectors'),
    );
    final step = scroll.viewportDimension * .85;
    scroll.jumpTo(start + .8 * step);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(
      tester.getCenter(find.byType(LandingFeatureVideo)).dx,
      lessThan(tester.getCenter(section).dx),
    );
    await tester.pumpAndSettle();
    expect(first, findsNothing);

    // A small forward touchpad delta after snapping must not pull the
    // previous card back into view, even briefly.
    scroll.jumpTo(start + .84 * step);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(first, findsNothing);
    scroll.jumpTo(start);
    await tester.pumpAndSettle();
    expect(first, findsOneWidget);
  });

  testWidgets(
    'mobile gallery works with reduced motion and no paging buttons',
    (tester) async {
      final platform = tester.binding.platformDispatcher;
      platform.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
        disableAnimations: true,
      );
      addTearDown(platform.clearAccessibilityFeaturesTestValue);
      await pumpLanding(tester, size: const Size(390, 844));
      await tester.tap(find.text('Features'));
      await tester.pumpAndSettle();
      final counter = find.byKey(const ValueKey('feature-position'));
      expect(tester.getCenter(counter).dy, lessThan(844));
      final scroll = Scrollable.of(tester.element(counter)).position;
      scroll.jumpTo(scroll.pixels + 670);
      await tester.pumpAndSettle();
      expect(tester.widget<Text>(counter).data, '02');
      expect(
        tester.getCenter(find.byType(LandingFeatureVideo)).dx,
        closeTo(195, 1),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('header tracks section clicks and scrolling back to home', (
    tester,
  ) async {
    await pumpLanding(tester);
    final tabs = tester.widget<TabBar>(find.byType(TabBar).first).controller!;
    expect(tabs.index, 0);
    for (final (key, index) in [
      ('landing-canvas-link', 1),
      ('landing-features', 2),
      ('landing-home', 0),
      ('landing-features', 2),
    ]) {
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      expect(tabs.index, index);
    }
    final section = find.byKey(
      const ValueKey('landing-feature-videos-section'),
    );
    Scrollable.of(tester.element(section)).position.jumpTo(0);
    await tester.pumpAndSettle();
    expect(tabs.index, 0);
  });

  testWidgets('tour moves in both directions and loops', (tester) async {
    await pumpLanding(tester);
    expect(find.text('One shared canvas.'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('tour-previous')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tour-previous')));
    await tester.pumpAndSettle();
    expect(find.text('Explore in 3D.'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('tour-next')));
    await tester.pumpAndSettle();
    expect(find.text('01 / 04'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('docs gallery opens a feature and returns to the index', (
    tester,
  ) async {
    await pumpLanding(tester);
    final router = GoRouter.of(tester.element(find.byType(LandingScreen)));
    router.go('/docs');
    await tester.pumpAndSettle();
    expect(find.text('Docs.'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('topic-engage-activities')));
    await tester.pumpAndSettle();
    expect(
      router.routeInformationProvider.value.uri.path,
      '/docs/engage-activities',
    );
    expect(find.text('How to use it'), findsOneWidget);
    await tester.tap(find.text('All guides'));
    await tester.pumpAndSettle();
    expect(find.text('Docs.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('public docs support search, deep links and language changes', (
    tester,
  ) async {
    await pumpLanding(tester);
    final router = GoRouter.of(tester.element(find.byType(LandingScreen)));
    await tester.tap(find.byKey(const ValueKey('landing-docs')));
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/docs');
    final search = find.byKey(const ValueKey('docs-search'));
    await tester.enterText(search, 'unmatchedXYZ');
    await tester.pump();
    expect(find.text('No results. Try another term.'), findsOneWidget);
    await tester.enterText(search, 'GLB');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('topic-model3d')));
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/docs/model3d');
    expect(find.textContaining('100 MB'), findsOneWidget);
    await tester.tap(find.text('ID'));
    await tester.pumpAndSettle();
    expect(find.text('Cara menggunakan'), findsOneWidget);
    router.go('/docs/unknown-topic');
    await tester.pumpAndSettle();
    expect(find.text('Panduan tidak ditemukan.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('compact menu opens guides and table of contents', (
    tester,
  ) async {
    await pumpLanding(tester, size: const Size(390, 844));
    await tester.tap(find.byKey(const ValueKey('landing-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('landing-docs')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('docs-contents')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('topic-guest-save-prompt')));
    await tester.pumpAndSettle();
    expect(find.text('Guest drafts'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('landing keeps warm exhibit paper across sections in dark mode', (
    tester,
  ) async {
    await pumpLanding(tester);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(LandingScreen)),
    );
    await container.read(themeModeProvider.notifier).setMode(ThemeMode.dark);
    await tester.pumpAndSettle();

    final scaffold = tester.widget<Scaffold>(
      find.byKey(const ValueKey('landing-surface')),
    );
    expect(scaffold.backgroundColor, AppTokens.exhibitPaper);

    final featureSection = find.byKey(
      const ValueKey('landing-feature-videos-section'),
    );
    final featureBg = tester.widget<ColoredBox>(
      find
          .ancestor(of: featureSection, matching: find.byType(ColoredBox))
          .first,
    );
    expect(featureBg.color, AppTokens.exhibitPaper);
    expect(tester.takeException(), isNull);
  });

  testWidgets('landing fits a narrow viewport without overflow', (
    tester,
  ) async {
    await pumpLanding(tester, size: const Size(390, 844));

    expect(tester.takeException(), isNull);
    expect(find.byType(LandingScreen), findsOneWidget);
    expect(
      find.byKey(const ValueKey('landing-start-creating')),
      findsOneWidget,
    );

    final bounds = tester.getRect(find.byType(LandingScreen));
    expect(bounds.left, greaterThanOrEqualTo(0));
    expect(bounds.top, greaterThanOrEqualTo(0));
    expect(bounds.right, lessThanOrEqualTo(390));
    expect(bounds.bottom, lessThanOrEqualTo(844));
  });

  testWidgets(
    'landing and docs dock navigation into minimized hover-reveal bezel pockets',
    (tester) async {
      await pumpLanding(tester);

      final revealKeys = [
        'landing-bezel-reveal-top-left',
        'landing-bezel-reveal-top-right',
        'landing-bezel-reveal-left',
      ];
      for (final key in revealKeys) {
        final state = tester.state<CanvasBezelLiquidRevealState>(
          find.byKey(ValueKey(key)),
        );
        expect(state.progress, 0.0, reason: '$key starts retracted');
        expect(state.isPinned, isFalse, reason: '$key starts unpinned');
      }

      // Hover over the left jump pocket expands it cleanly without pinning.
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: const Offset(720, 450));
      await mouse.moveTo(
        tester.getCenter(
          find.byKey(const ValueKey('landing-bezel-reveal-left')),
        ),
      );
      await tester.pumpAndSettle();
      final leftState = tester.state<CanvasBezelLiquidRevealState>(
        find.byKey(const ValueKey('landing-bezel-reveal-left')),
      );
      expect(leftState.progress, 1.0);
      expect(leftState.isPinned, isFalse);

      await mouse.moveTo(const Offset(720, 450));
      await tester.pumpAndSettle();
      expect(leftState.progress, 0.0);

      // Navigate to Docs and verify Docs page uses the same minimized bezel pockets.
      await tester.tap(find.byKey(const ValueKey('landing-docs')));
      await tester.pumpAndSettle();

      for (final key in [
        'docs-bezel-reveal-top-left',
        'docs-bezel-reveal-top-right',
        'docs-bezel-reveal-left',
      ]) {
        final state = tester.state<CanvasBezelLiquidRevealState>(
          find.byKey(ValueKey(key)),
        );
        expect(state.progress, 0.0, reason: '$key starts retracted on docs');
      }

      await mouse.moveTo(
        tester.getCenter(find.byKey(const ValueKey('docs-bezel-reveal-left'))),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .state<CanvasBezelLiquidRevealState>(
              find.byKey(const ValueKey('docs-bezel-reveal-left')),
            )
            .progress,
        1.0,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
