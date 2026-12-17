import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';

void main() {
  group('AppTokens.textSelectionHighlight', () {
    test(
      'remains translucent and preserves WCAG AA text contrast across all palettes and chrome themes',
      () {
        final candidates = <AppTokens>[
          for (final palette in AppColorTheme.values) ...[
            AppTokens.forPalette(palette, brightness: Brightness.light),
            AppTokens.forPalette(palette, brightness: Brightness.dark),
          ],
          AppTokens.light,
          AppTokens.dark,
          AppTokens.blueprintChromeLight,
          AppTokens.blueprintChromeDark,
          AppTokens.forestChrome,
          AppTokens.slateChrome,
          AppTokens.indigoChrome,
          AppTokens.crimsonChrome,
        ];

        for (final base in candidates) {
          for (final tokens in [base, base.forHighContrast()]) {
            final highlight = tokens.textSelectionHighlight;
            expect(highlight.a, greaterThanOrEqualTo(0.12));
            expect(highlight.a, lessThanOrEqualTo(0.35));

            final compositedOnCanvas = Color.alphaBlend(
              highlight,
              tokens.canvas.withValues(alpha: 1.0),
            );
            expect(
              wcagContrastRatio(tokens.text, compositedOnCanvas),
              greaterThanOrEqualTo(4.5),
            );
          }
        }
      },
    );

    test(
      'Material themes wire textSelectionHighlight into textSelectionTheme',
      () {
        for (final palette in AppColorTheme.values) {
          for (final brightness in Brightness.values) {
            final theme = AppTheme.themeForPalette(
              palette,
              brightness: brightness,
            );
            final tokens = theme.appTokens;
            expect(
              theme.textSelectionTheme.selectionColor,
              tokens.textSelectionHighlight,
            );
            expect(theme.textSelectionTheme.cursorColor, tokens.accent);
          }
        }
      },
    );

    testWidgets(
      'DefaultSelectionStyle and UiTextField inherit translucent selection highlight',
      (tester) async {
        final theme = AppTheme.themeForPalette(
          AppColorTheme.slate,
          brightness: Brightness.light,
        );
        final tokens = theme.appTokens;
        final controller = TextEditingController(text: 'Untitled Project')
          ..selection = const TextSelection(baseOffset: 0, extentOffset: 8);
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: DefaultSelectionStyle(
              selectionColor: tokens.textSelectionHighlight,
              cursorColor: tokens.accent,
              child: Scaffold(
                body: Builder(
                  builder: (context) {
                    final resolved = DefaultSelectionStyle.of(context);
                    expect(resolved.selectionColor, isNot(tokens.text));
                    expect(resolved.selectionColor!.a, lessThanOrEqualTo(0.35));
                    return Column(
                      children: [
                        TextField(controller: controller),
                        UiTextField(controller: controller),
                        const SelectableText('Untitled Project'),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
      },
    );
  });
}
