import 'package:flutter/material.dart';
import 'package:forui/forui.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/theme_mode_provider.dart';

Widget testForuiApp(
  Widget child, {
  FThemeData? data,
  ThemeData? materialTheme,
}) => MaterialApp(
  theme: materialTheme ?? AppTheme.darkTheme,
  home: child,
  builder: (context, navigator) => FTheme(
    data: data ?? AppTheme.darkForui,
    platform: resolveForuiPlatform(),
    child: FAccessibilityScope(
      data: const FAccessibility(
        accessibleNavigation: false,
        motion: FAccessibilityMotion.all,
        focusHighlight: true,
      ),
      child: FToaster(
        child: FTooltipGroup(child: navigator ?? const SizedBox.shrink()),
      ),
    ),
  ),
);
