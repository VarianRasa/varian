import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/app/accessibility_runtime.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/domain/models/workspace_governance.dart';

void main() {
  testWidgets('app accessibility settings reach the widget tree', (
    tester,
  ) async {
    final previousFocusStrategy = FocusManager.instance.highlightStrategy;
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      expect(FocusManager.instance.highlightStrategy, previousFocusStrategy);
    });

    late MediaQueryData observedMediaQuery;
    late TextDirection observedDirection;
    late AppTokens observedTokens;
    late ColorScheme observedColorScheme;
    await tester.pumpWidget(
      Theme(
        data: AppTheme.darkTheme,
        child: MediaQuery(
          data: const MediaQueryData(
            size: Size(1280, 720),
            textScaler: TextScaler.linear(1.1),
          ),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: AppAccessibilityScope(
              settings: const AccessibilitySettings(
                reducedMotion: true,
                highContrast: true,
                keyboardOnly: true,
                largerText: true,
                alwaysShowFocus: true,
                forceRtl: true,
                textScaleFactor: 1.4,
              ),
              child: Builder(
                key: const ValueKey('accessibility-profile-observer'),
                builder: (context) {
                  observedMediaQuery = MediaQuery.of(context);
                  observedDirection = Directionality.of(context);
                  observedTokens = Theme.of(context).appTokens;
                  observedColorScheme = Theme.of(context).colorScheme;
                  return const SizedBox.shrink();
                },
              ),
            ),
          ),
        ),
      ),
    );

    expect(observedMediaQuery.disableAnimations, isTrue);
    expect(observedMediaQuery.highContrast, isTrue);
    expect(observedMediaQuery.accessibleNavigation, isTrue);
    expect(observedMediaQuery.textScaler.scale(10), closeTo(15.4, 0.001));
    expect(observedDirection, TextDirection.rtl);
    expect(observedTokens.textMuted, observedTokens.text);
    expect(observedTokens.panelBorder, observedTokens.text);
    expect(observedColorScheme.onSurfaceVariant, observedTokens.text);
    expect(observedColorScheme.outline, observedTokens.text);
    expect(
      _contrastRatio(observedTokens.textMuted, observedTokens.panelElevated),
      greaterThanOrEqualTo(4.5),
    );
    expect(
      FocusManager.instance.highlightStrategy,
      FocusHighlightStrategy.alwaysTraditional,
    );
  });

  testWidgets('app defaults preserve platform accessibility preferences', (
    tester,
  ) async {
    final previousFocusStrategy = FocusManager.instance.highlightStrategy;
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      expect(FocusManager.instance.highlightStrategy, previousFocusStrategy);
    });

    late MediaQueryData observedMediaQuery;
    late TextDirection observedDirection;
    late AppTokens observedTokens;
    await tester.pumpWidget(
      Theme(
        data: AppTheme.darkTheme,
        child: MediaQuery(
          data: const MediaQueryData(
            size: Size(1280, 720),
            accessibleNavigation: true,
            disableAnimations: true,
            highContrast: true,
            textScaler: TextScaler.linear(1.15),
          ),
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: AppAccessibilityScope(
              settings: const AccessibilitySettings(
                alwaysShowFocus: false,
                forceRtl: false,
              ),
              child: Builder(
                builder: (context) {
                  observedMediaQuery = MediaQuery.of(context);
                  observedDirection = Directionality.of(context);
                  observedTokens = Theme.of(context).appTokens;
                  return const SizedBox.shrink();
                },
              ),
            ),
          ),
        ),
      ),
    );

    expect(observedMediaQuery.accessibleNavigation, isTrue);
    expect(observedMediaQuery.disableAnimations, isTrue);
    expect(observedMediaQuery.highContrast, isTrue);
    expect(observedMediaQuery.textScaler.scale(10), closeTo(11.5, 0.001));
    expect(observedDirection, TextDirection.rtl);
    expect(observedTokens.textMuted, observedTokens.text);
    expect(observedTokens.panelBorder, observedTokens.text);
    expect(FocusManager.instance.highlightStrategy, previousFocusStrategy);
  });

  testWidgets('focus highlight follows changes to accessibility settings', (
    tester,
  ) async {
    final previousFocusStrategy = FocusManager.instance.highlightStrategy;
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      expect(FocusManager.instance.highlightStrategy, previousFocusStrategy);
    });

    var settings = const AccessibilitySettings(
      alwaysShowFocus: false,
      keyboardOnly: false,
    );
    late StateSetter updateSettings;

    await tester.pumpWidget(
      Theme(
        data: AppTheme.darkTheme,
        child: MediaQuery(
          data: const MediaQueryData(size: Size(1280, 720)),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: StatefulBuilder(
              builder: (context, setState) {
                updateSettings = setState;
                return AppAccessibilityScope(
                  settings: settings,
                  child: const SizedBox.shrink(),
                );
              },
            ),
          ),
        ),
      ),
    );
    expect(FocusManager.instance.highlightStrategy, previousFocusStrategy);

    updateSettings(() => settings = settings.copyWith(keyboardOnly: true));
    await tester.pump();
    expect(
      FocusManager.instance.highlightStrategy,
      FocusHighlightStrategy.alwaysTraditional,
    );

    updateSettings(() => settings = settings.copyWith(keyboardOnly: false));
    await tester.pump();
    expect(FocusManager.instance.highlightStrategy, previousFocusStrategy);
  });
}

double _contrastRatio(Color foreground, Color background) {
  final foregroundLuminance = foreground.computeLuminance();
  final backgroundLuminance = background.computeLuminance();
  final brightest = foregroundLuminance > backgroundLuminance
      ? foregroundLuminance
      : backgroundLuminance;
  final darkest = foregroundLuminance > backgroundLuminance
      ? backgroundLuminance
      : foregroundLuminance;
  return (brightest + 0.05) / (darkest + 0.05);
}
