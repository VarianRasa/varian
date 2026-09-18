import 'dart:math' as math;

import 'package:forui/forui.dart';

import '../domain/models/workspace_governance.dart';

class AccessibilityRuntimeProfile {
  final FAccessibilityMotion motion;
  final bool disableAnimations;
  final bool highContrast;
  final bool accessibleNavigation;
  final bool focusHighlight;
  final double textScaleFactor;

  const AccessibilityRuntimeProfile({
    required this.motion,
    required this.disableAnimations,
    required this.highContrast,
    required this.accessibleNavigation,
    required this.focusHighlight,
    required this.textScaleFactor,
  });

  factory AccessibilityRuntimeProfile.fromSettings(
    AccessibilitySettings settings,
  ) {
    final scale = settings.textScaleFactor.clamp(0.8, 2.0).toDouble();
    return AccessibilityRuntimeProfile(
      motion: settings.reducedMotion
          ? FAccessibilityMotion.reduced
          : FAccessibilityMotion.all,
      disableAnimations: settings.reducedMotion,
      highContrast: settings.highContrast,
      accessibleNavigation: settings.keyboardOnly,
      focusHighlight: settings.alwaysShowFocus,
      textScaleFactor: settings.largerText ? math.max(scale, 1.2) : scale,
    );
  }
}
