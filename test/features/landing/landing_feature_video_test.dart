import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/features/landing/presentation/landing_feature_video.dart';

/// VM harness: `kIsWeb` is false under `flutter test`, so these tests
/// pin the preserved non-web contract only (poster + label, no player
/// chrome, clean settle, slug-change safety). Web-only behaviors —
/// visibility gating, slot caps, eviction, Save-Data — cannot run
/// here (no platform VideoPlayer) and are covered by the pure-Dart
/// coordinator tests plus manual web QA instead of faking a player.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Widget harness(String slug) {
    return MaterialApp(
      theme: AppTheme.themeForPalette(AppColorTheme.slate),
      home: Scaffold(
        body: SingleChildScrollView(
          child: LandingFeatureVideo(
            slug: slug,
            title: 'Feature $slug',
            description: 'Description for $slug.',
            playLabel: 'Play video: Feature $slug',
            pauseLabel: 'Pause video: Feature $slug',
            unavailableLabel: 'Video unavailable.',
          ),
        ),
      ),
    );
  }

  testWidgets('non-web renders poster, title and description only', (
    tester,
  ) async {
    await tester.pumpWidget(harness('canvas-basics'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(
      find.byKey(const ValueKey('landing-feature-video-canvas-basics')),
      findsOneWidget,
    );
    expect(find.text('Feature canvas-basics'), findsOneWidget);
    expect(find.text('Description for canvas-basics.'), findsOneWidget);
    // No player chrome or spinner off-web.
    expect(
      find.byKey(const ValueKey('landing-feature-video-play-canvas-basics')),
      findsNothing,
    );
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('re-pump with a new slug swaps poster without errors', (
    tester,
  ) async {
    await tester.pumpWidget(harness('canvas-basics'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(harness('connectors'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(
      find.byKey(const ValueKey('landing-feature-video-connectors')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('landing-feature-video-canvas-basics')),
      findsNothing,
    );
    // In the test VM every poster fetch is a 400, so the NEW slug's
    // own failure label is expected — what must not happen is a stale
    // failure from the previous slug leaking across (verified by the
    // fresh poster key above and the clean exception state).
    expect(find.text('Feature connectors'), findsOneWidget);
  });

  testWidgets('unmount mid-poster-load settles cleanly', (tester) async {
    await tester.pumpWidget(harness('canvas-basics'));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });
}
