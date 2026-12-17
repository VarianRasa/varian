import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:mix/mix.dart';

import '../domain/models/workspace_governance.dart';
import 'theme.dart';

@immutable
class AppAccessibilityTextScaler extends TextScaler {
  final TextScaler platformScaler;
  final double accessibilityScale;

  const AppAccessibilityTextScaler({
    required this.platformScaler,
    required this.accessibilityScale,
  });

  @override
  double scale(double fontSize) =>
      platformScaler.scale(fontSize * accessibilityScale);

  @override
  double get textScaleFactor => scale(1);

  @override
  bool operator ==(Object other) =>
      other is AppAccessibilityTextScaler &&
      other.platformScaler == platformScaler &&
      other.accessibilityScale == accessibilityScale;

  @override
  int get hashCode => Object.hash(platformScaler, accessibilityScale);
}

@immutable
class AccessibilityRuntimeProfile {
  final bool disableAnimations;
  final bool highContrast;
  final bool accessibleNavigation;
  final bool focusHighlight;
  final bool rightToLeft;
  final double textScaleFactor;

  const AccessibilityRuntimeProfile({
    required this.disableAnimations,
    required this.highContrast,
    required this.accessibleNavigation,
    required this.focusHighlight,
    required this.rightToLeft,
    required this.textScaleFactor,
  });

  factory AccessibilityRuntimeProfile.fromSettings(
    AccessibilitySettings settings,
  ) {
    final scale = settings.textScaleFactor.clamp(0.8, 2.0).toDouble();
    return AccessibilityRuntimeProfile(
      disableAnimations: settings.reducedMotion,
      highContrast: settings.highContrast,
      accessibleNavigation: settings.keyboardOnly,
      focusHighlight: settings.alwaysShowFocus || settings.keyboardOnly,
      rightToLeft:
          settings.forceRtl || settings.locale.toLowerCase().startsWith('ar'),
      textScaleFactor: settings.largerText ? math.max(scale, 1.2) : scale,
    );
  }

  TextScaler textScaler(TextScaler platformScaler) =>
      AppAccessibilityTextScaler(
        platformScaler: platformScaler,
        accessibilityScale: textScaleFactor,
      );
}

/// Applies persistent app accessibility preferences without overriding OS
/// contrast, animation, text-scaling, focus, or text-direction settings.
class AppAccessibilityScope extends StatefulWidget {
  final AccessibilitySettings settings;
  final Widget child;

  const AppAccessibilityScope({
    required this.settings,
    required this.child,
    super.key,
  });

  @override
  State<AppAccessibilityScope> createState() => _AppAccessibilityScopeState();
}

class _AppAccessibilityScopeState extends State<AppAccessibilityScope> {
  late final FocusHighlightStrategy _previousHighlightStrategy;
  FocusHighlightStrategy? _appliedHighlightStrategy;
  int _focusStrategyRevision = 0;

  @override
  void initState() {
    super.initState();
    _previousHighlightStrategy = FocusManager.instance.highlightStrategy;
    _applyFocusHighlight(widget.settings);
  }

  @override
  void didUpdateWidget(covariant AppAccessibilityScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.settings != widget.settings) {
      _applyFocusHighlight(widget.settings);
    }
  }

  void _applyFocusHighlight(AccessibilitySettings settings) {
    final profile = AccessibilityRuntimeProfile.fromSettings(settings);
    final strategy = profile.focusHighlight
        ? FocusHighlightStrategy.alwaysTraditional
        : _previousHighlightStrategy;
    final revision = ++_focusStrategyRevision;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || revision != _focusStrategyRevision) return;
      final focusManager = FocusManager.instance;
      if (focusManager.highlightStrategy != strategy) {
        focusManager.highlightStrategy = strategy;
      }
      _appliedHighlightStrategy = strategy;
    });
  }

  @override
  void dispose() {
    _focusStrategyRevision++;
    final appliedStrategy = _appliedHighlightStrategy;
    if (appliedStrategy != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final focusManager = FocusManager.instance;
        if (focusManager.highlightStrategy == appliedStrategy) {
          focusManager.highlightStrategy = _previousHighlightStrategy;
        }
      });
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final profile = AccessibilityRuntimeProfile.fromSettings(widget.settings);
    final platformMediaQuery = MediaQuery.of(context);
    final highContrast =
        platformMediaQuery.highContrast || profile.highContrast;
    final baseTheme = Theme.of(context);
    final baseTokens = baseTheme.appTokens;
    final activeTokens = highContrast
        ? baseTokens.forHighContrast()
        : baseTokens;
    final activeTheme = highContrast
        ? baseTheme.copyWith(
            colorScheme: baseTheme.colorScheme.copyWith(
              onSurfaceVariant: activeTokens.textMuted,
              outline: activeTokens.panelBorder,
              outlineVariant: activeTokens.panelBorder,
            ),
            dividerColor: activeTokens.panelBorder,
            textSelectionTheme: TextSelectionThemeData(
              cursorColor: activeTokens.accent,
              selectionColor: activeTokens.textSelectionHighlight,
              selectionHandleColor: activeTokens.accent,
            ),
            extensions: [
              for (final extension in baseTheme.extensions.values)
                if (extension is! AppTokens) extension,
              activeTokens,
            ],
          )
        : baseTheme;
    final platformTextDirection =
        Directionality.maybeOf(context) ?? TextDirection.ltr;
    final themedChild = highContrast
        ? Theme(
            data: activeTheme,
            child: DefaultSelectionStyle(
              selectionColor: activeTokens.textSelectionHighlight,
              cursorColor: activeTokens.accent,
              child: MixScope.inherit(
                colors: AppMixTokens.colors(activeTokens),
                child: widget.child,
              ),
            ),
          )
        : widget.child;
    return MediaQuery(
      data: platformMediaQuery.copyWith(
        highContrast: highContrast,
        disableAnimations:
            platformMediaQuery.disableAnimations || profile.disableAnimations,
        accessibleNavigation:
            platformMediaQuery.accessibleNavigation ||
            profile.accessibleNavigation,
        textScaler: profile.textScaler(platformMediaQuery.textScaler),
      ),
      child: Directionality(
        textDirection: profile.rightToLeft
            ? TextDirection.rtl
            : platformTextDirection,
        child: themedChild,
      ),
    );
  }
}
