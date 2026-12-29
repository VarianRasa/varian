import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/features/canvas/presentation/dialogs/frame_preset_dialog.dart';
import 'package:varian/features/canvas/presentation/widgets/frame_preset_thumbnail.dart';
import 'package:varian/features/canvas/utils/frame_presets.dart';

import '../../test_app.dart';

void main() {
  testWidgets('frame presets fit a compact viewport and keep close reachable', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        child: testApp(
          FramePresetDialog(onSelectPreset: (_, _) {}),
          data: AppTheme.darkTheme,
          materialTheme: AppTheme.darkTheme,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final dialog = tester.widget<UiDialog>(find.byType(UiDialog));
    expect(dialog.constraints!.maxWidth, 320 - AppSpacing.md * 2);
    expect(dialog.constraints!.maxHeight, 480 - AppSpacing.md * 2);
    final dialogRect = tester.getRect(find.byType(UiDialog));
    expect(dialogRect.left, greaterThanOrEqualTo(0));
    expect(dialogRect.right, lessThanOrEqualTo(320));
    expect(dialogRect.top, greaterThanOrEqualTo(0));
    expect(dialogRect.bottom, lessThanOrEqualTo(480));
    final closeButton = find.byTooltip('Close frame presets');
    final closeRect = tester.getRect(closeButton);
    expect(closeRect.left, greaterThanOrEqualTo(dialogRect.left));
    expect(closeRect.right, lessThanOrEqualTo(dialogRect.right));
    expect(closeRect.top, greaterThanOrEqualTo(dialogRect.top));
    expect(closeRect.bottom, lessThanOrEqualTo(dialogRect.bottom));
    expect(find.text('FRAME DEVICE & ARTBOARD PRESETS'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'desktop dialog renders visual thumbnails across all categories, flips orientation, and selects preset cleanly',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      FramePreset? chosenPreset;
      bool? chosenLandscape;

      await tester.pumpWidget(
        ProviderScope(
          child: testApp(
            Scaffold(
              body: Builder(
                builder: (ctx) => Center(
                  child: UiButton(
                    onPressed: () => showUiDialog<void>(
                      context: ctx,
                      builder: (_) => FramePresetDialog(
                        onSelectPreset: (preset, landscape) {
                          chosenPreset = preset;
                          chosenLandscape = landscape;
                        },
                      ),
                    ),
                    child: const Text('Open'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      // All 7 category pills are visible within dialog bounds without clipping
      final dialogRect = tester.getRect(find.byType(FramePresetDialog));
      for (final cat in FramePresetCategory.values) {
        final tab = find.byKey(ValueKey('frame-preset-tab-${cat.name}'));
        expect(tab, findsOneWidget);
        final rect = tester.getRect(tab);
        expect(rect.right, lessThanOrEqualTo(dialogRect.right));
        await tester.tap(tab);
        await tester.pumpAndSettle();
        expect(find.byType(FramePresetThumbnail), findsWidgets);
        expect(tester.takeException(), isNull);
      }

      // Switch back to Phone, toggle Landscape, verify dimensions flip & select
      await tester.tap(find.byKey(const ValueKey('frame-preset-tab-mobile')));
      await tester.pumpAndSettle();
      expect(find.text('393 × 852 px'), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey('frame-preset-orientation-landscape')),
      );
      await tester.pumpAndSettle();
      expect(find.text('852 × 393 px'), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey('frame-preset-card-iphone_16_pro')),
      );
      await tester.pumpAndSettle();
      expect(chosenPreset?.id, 'iphone_16_pro');
      expect(chosenLandscape, isTrue);
    },
  );
}
