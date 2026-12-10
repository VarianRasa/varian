import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/theme_mode_provider.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/features/settings/presentation/settings_screen.dart';

import '../test_app.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });
  testWidgets(
    'showUiDialog centers constrained UiDialog instead of stretching full screen',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      late BuildContext hostContext;
      await tester.pumpWidget(
        ProviderScope(
          child: testApp(
            Builder(
              builder: (context) {
                hostContext = context;
                return const SizedBox.expand();
              },
            ),
          ),
        ),
      );

      final container = ProviderScope.containerOf(hostContext, listen: false);
      container
          .read(appColorThemeProvider.notifier)
          .setPalette(AppColorTheme.slate);

      // Open the color theme dialog via showUiDialog.
      // ignore: unawaited_futures
      showUiDialog<void>(
        context: hostContext,
        builder: (_) => UiDialog(
          constraints: const BoxConstraints(maxWidth: 440, maxHeight: 540),
          builder: (_, _) => const SizedBox(
            key: ValueKey('compact-dialog-body'),
            width: 400,
            height: 240,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final dialogSize = tester.getSize(find.byType(UiDialog));
      expect(dialogSize.width, lessThanOrEqualTo(480));
      expect(dialogSize.height, lessThan(400));
    },
  );

  testWidgets(
    'AppColorThemeHoverRow shows floating hover panel and updates theme without pushing a route',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final container = ProviderContainer();
      addTearDown(container.dispose);
      await container
          .read(appColorThemeProvider.notifier)
          .setPalette(AppColorTheme.slate);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: testApp(
            const Align(
              alignment: Alignment.topLeft,
              child: Padding(
                padding: EdgeInsets.all(24),
                child: SizedBox(width: 240, child: AppColorThemeHoverRow()),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('color-theme-hover-panel')),
        findsNothing,
      );

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(
        tester.getCenter(find.byKey(const ValueKey('color-theme-hover-row'))),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('color-theme-hover-panel')),
        findsOneWidget,
      );
      final panelSize = tester.getSize(
        find.byKey(const ValueKey('color-theme-hover-panel')),
      );
      expect(panelSize.width, lessThan(320));

      // Click Zinc option inside the floating hover panel.
      await tester.tap(find.text('Zinc'));
      await tester.pumpAndSettle();

      expect(container.read(appColorThemeProvider), AppColorTheme.zinc);
      expect(
        find.byKey(const ValueKey('color-theme-hover-panel')),
        findsNothing,
      );
    },
  );

  testWidgets(
    'SettingsScreen with onClose triggers close callback without GoRouter navigation',
    (tester) async {
      tester.view.physicalSize = const Size(960, 700);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      var closed = false;
      await tester.pumpWidget(
        ProviderScope(
          child: testApp(SettingsScreen(onClose: () => closed = true)),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Close'));
      await tester.pump();
      expect(closed, isTrue);
    },
  );

  testWidgets(
    'AppColorThemeHoverRow inside UiMenuButton animates on option hover and applies selected theme without closing before tap',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final container = ProviderContainer();
      addTearDown(container.dispose);
      await container
          .read(appColorThemeProvider.notifier)
          .setPalette(AppColorTheme.slate);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: testApp(
            Align(
              alignment: Alignment.topRight,
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: UiMenuButton<String>(
                  buttonKey: const ValueKey('test-settings-menu'),
                  icon: shadcn.LucideIcons.ellipsisVertical,
                  items: const [
                    UiMenuAction(
                      value: 'theme',
                      sectionTitleBefore: 'PREFERENCES & HELP',
                      rowInteractive: false,
                      child: AppColorThemeHoverRow(),
                    ),
                  ],
                  onSelected: (_) {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Open the real UiMenuButton.
      await tester.tap(find.byKey(const ValueKey('test-settings-menu')));
      await tester.pumpAndSettle();

      final rowFinder = find.byKey(const ValueKey('color-theme-hover-row'));
      expect(rowFinder, findsOneWidget);

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);

      // Hover over Theme row -> opens hover panel.
      await mouse.moveTo(tester.getCenter(rowFinder));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('color-theme-hover-panel')),
        findsOneWidget,
      );

      // Hover over Zinc option -> triggers scale-up hover animation.
      final zincOption = find.byKey(const ValueKey('app-color-theme-zinc'));
      await mouse.moveTo(tester.getCenter(zincOption));
      await tester.pumpAndSettle();
      final zincScale = tester.widget<AnimatedScale>(
        find.ancestor(of: zincOption, matching: find.byType(AnimatedScale)),
      );
      expect(zincScale.scale, greaterThan(1.0));

      // Click Zinc inside the hover panel -> switches theme cleanly instead of
      // being swallowed by the menu's outside-tap handler.
      await tester.tap(zincOption);
      await tester.pumpAndSettle();

      expect(container.read(appColorThemeProvider), AppColorTheme.zinc);
    },
  );
}
