import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/forui_primitives.dart';
import 'package:varian/main.dart';

void main() {
  testWidgets('app boots with the Forui and Material theme bridge', (
    tester,
  ) async {
    await tester.pumpWidget(const ProviderScope(child: CreativeCanvasApp()));

    expect(find.byType(CreativeCanvasApp), findsOneWidget);
    expect(find.byType(FToaster), findsOneWidget);
    expect(find.byType(FTooltipGroup), findsOneWidget);
    expect(
      AppTheme.darkForui.toApproximateMaterialTheme().brightness,
      Brightness.dark,
    );
  });

  test('light and dark palettes expose distinct canvas tokens', () {
    expect(AppTokens.light.canvas, isNot(AppTokens.dark.canvas));
    expect(
      AppTheme.lightForui.appTokens.accent,
      isNot(AppTheme.darkForui.appTokens.accent),
    );
    expect(
      AppTheme.lightForui.colors.primaryForeground,
      AppTokens.light.accentForeground,
    );
    expect(
      AppTheme.darkForui.colors.primaryForeground,
      AppTokens.dark.accentForeground,
    );
  });

  test('application palettes stay monochrome', () {
    void expectMonochrome(Iterable<Color> colors) {
      expect(
        colors.every((color) => color.r == color.g && color.g == color.b),
        isTrue,
      );
    }

    expectMonochrome([
      AppTokens.light.canvas,
      AppTokens.light.canvasGrid,
      AppTokens.light.panel,
      AppTokens.light.panelElevated,
      AppTokens.light.panelBorder,
      AppTokens.light.text,
      AppTokens.light.textMuted,
      AppTokens.light.accent,
      AppTokens.light.accentForeground,
      AppTokens.light.accentSoft,
      AppTokens.light.selection,
      AppTokens.light.handle,
      AppTokens.light.success,
      AppTokens.light.warning,
      AppTokens.light.info,
      AppTokens.light.danger,
      AppTokens.light.videoBuffered,
      AppTokens.light.videoBackground,
      AppTokens.dark.canvas,
      AppTokens.dark.canvasGrid,
      AppTokens.dark.panel,
      AppTokens.dark.panelElevated,
      AppTokens.dark.panelBorder,
      AppTokens.dark.text,
      AppTokens.dark.textMuted,
      AppTokens.dark.accent,
      AppTokens.dark.accentForeground,
      AppTokens.dark.accentSoft,
      AppTokens.dark.selection,
      AppTokens.dark.handle,
      AppTokens.dark.success,
      AppTokens.dark.warning,
      AppTokens.dark.info,
      AppTokens.dark.danger,
      AppTokens.dark.videoBuffered,
      AppTokens.dark.videoBackground,
    ]);
    expectMonochrome([
      AppTheme.lightForui.colors.background,
      AppTheme.lightForui.colors.foreground,
      AppTheme.lightForui.colors.primary,
      AppTheme.lightForui.colors.primaryForeground,
      AppTheme.lightForui.colors.secondary,
      AppTheme.lightForui.colors.secondaryForeground,
      AppTheme.lightForui.colors.muted,
      AppTheme.lightForui.colors.mutedForeground,
      AppTheme.lightForui.colors.destructive,
      AppTheme.lightForui.colors.destructiveForeground,
      AppTheme.lightForui.colors.error,
      AppTheme.lightForui.colors.errorForeground,
      AppTheme.lightForui.colors.card,
      AppTheme.lightForui.colors.border,
      AppTheme.darkForui.colors.background,
      AppTheme.darkForui.colors.foreground,
      AppTheme.darkForui.colors.primary,
      AppTheme.darkForui.colors.primaryForeground,
      AppTheme.darkForui.colors.secondary,
      AppTheme.darkForui.colors.secondaryForeground,
      AppTheme.darkForui.colors.muted,
      AppTheme.darkForui.colors.mutedForeground,
      AppTheme.darkForui.colors.destructive,
      AppTheme.darkForui.colors.destructiveForeground,
      AppTheme.darkForui.colors.error,
      AppTheme.darkForui.colors.errorForeground,
      AppTheme.darkForui.colors.card,
      AppTheme.darkForui.colors.border,
    ]);
  });

  testWidgets('select renders without invalid expands constraints', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: FTheme(
            data: AppTheme.lightForui,
            child: UiSelect<String>(
              items: const {'Text': 'text'},
              value: 'text',
              onChanged: (_) {},
              hint: 'Select an item',
            ),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
  });

  testWidgets('date picker clamps an initial date to its bounds', (
    tester,
  ) async {
    DateTime? selected;

    await tester.pumpWidget(
      MaterialApp(
        home: FTheme(
          data: AppTheme.lightForui,
          child: Builder(
            builder: (context) => UiButton(
              onPressed: () async {
                selected = await showUiDatePicker(
                  context: context,
                  initialDate: DateTime(2030, 1, 1),
                  firstDate: DateTime(2020, 1, 1),
                  lastDate: DateTime(2025, 12, 31),
                );
              },
              child: const Text('Open date picker'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open date picker'));
    await tester.pumpAndSettle();
    expect(find.text('Select date'), findsOneWidget);

    await tester.tap(find.text('Select'));
    await tester.pumpAndSettle();

    expect(selected, DateTime.utc(2025, 12, 31));
  });
}
