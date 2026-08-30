import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:forui/forui.dart';

/// Semantic tokens shared by application chrome and canvas renderers.
///
/// Document payload colors remain document data; these tokens only describe
/// surfaces owned by the application itself.
@immutable
class AppTokens extends ThemeExtension<AppTokens> {
  final Color canvas;
  final Color canvasGrid;
  final Color panel;
  final Color panelElevated;
  final Color panelBorder;
  final Color text;
  final Color textMuted;
  final Color accent;
  final Color accentForeground;
  final Color accentSoft;
  final Color selection;
  final Color handle;
  final Color success;
  final Color warning;
  final Color info;
  final Color danger;
  final Color videoBuffered;
  final Color videoBackground;
  final double panelRadius;
  final double controlRadius;
  final double spacing;

  const AppTokens({
    required this.canvas,
    required this.canvasGrid,
    required this.panel,
    required this.panelElevated,
    required this.panelBorder,
    required this.text,
    required this.textMuted,
    required this.accent,
    required this.accentForeground,
    required this.accentSoft,
    required this.selection,
    required this.handle,
    required this.success,
    required this.warning,
    required this.info,
    required this.danger,
    required this.videoBuffered,
    required this.videoBackground,
    this.panelRadius = 12,
    this.controlRadius = 8,
    this.spacing = 8,
  });

  static const light = AppTokens(
    canvas: Color(0xFFF5F5F5),
    canvasGrid: Color(0xFFD4D4D4),
    panel: Color(0xFFFAFAFA),
    panelElevated: Color(0xFFFFFFFF),
    panelBorder: Color(0xFFE5E5E5),
    text: Color(0xFF171717),
    textMuted: Color(0xFF737373),
    accent: Color(0xFF262626),
    accentForeground: Color(0xFFFAFAFA),
    accentSoft: Color(0xFFF5F5F5),
    selection: Color(0xFF525252),
    handle: Color(0xFFFFFFFF),
    success: Color(0xFF404040),
    warning: Color(0xFF737373),
    info: Color(0xFF525252),
    danger: Color(0xFF262626),
    videoBuffered: Color(0xFFA3A3A3),
    videoBackground: Color(0xFFE5E5E5),
  );

  static const dark = AppTokens(
    canvas: Color(0xFF0A0A0A),
    canvasGrid: Color(0xFF333333),
    panel: Color(0xFF171717),
    panelElevated: Color(0xFF262626),
    panelBorder: Color(0xFF404040),
    text: Color(0xFFFAFAFA),
    textMuted: Color(0xFFA1A1A1),
    accent: Color(0xFFD4D4D4),
    accentForeground: Color(0xFF171717),
    accentSoft: Color(0xFF262626),
    selection: Color(0xFFE5E5E5),
    handle: Color(0xFFFAFAFA),
    success: Color(0xFFD4D4D4),
    warning: Color(0xFFA1A1A1),
    info: Color(0xFFBDBDBD),
    danger: Color(0xFFF5F5F5),
    videoBuffered: Color(0xFF737373),
    videoBackground: Color(0xFF404040),
  );

  @override
  AppTokens copyWith({
    Color? canvas,
    Color? canvasGrid,
    Color? panel,
    Color? panelElevated,
    Color? panelBorder,
    Color? text,
    Color? textMuted,
    Color? accent,
    Color? accentForeground,
    Color? accentSoft,
    Color? selection,
    Color? handle,
    Color? success,
    Color? warning,
    Color? info,
    Color? danger,
    Color? videoBuffered,
    Color? videoBackground,
    double? panelRadius,
    double? controlRadius,
    double? spacing,
  }) => AppTokens(
    canvas: canvas ?? this.canvas,
    canvasGrid: canvasGrid ?? this.canvasGrid,
    panel: panel ?? this.panel,
    panelElevated: panelElevated ?? this.panelElevated,
    panelBorder: panelBorder ?? this.panelBorder,
    text: text ?? this.text,
    textMuted: textMuted ?? this.textMuted,
    accent: accent ?? this.accent,
    accentForeground: accentForeground ?? this.accentForeground,
    accentSoft: accentSoft ?? this.accentSoft,
    selection: selection ?? this.selection,
    handle: handle ?? this.handle,
    success: success ?? this.success,
    warning: warning ?? this.warning,
    info: info ?? this.info,
    danger: danger ?? this.danger,
    videoBuffered: videoBuffered ?? this.videoBuffered,
    videoBackground: videoBackground ?? this.videoBackground,
    panelRadius: panelRadius ?? this.panelRadius,
    controlRadius: controlRadius ?? this.controlRadius,
    spacing: spacing ?? this.spacing,
  );

  @override
  AppTokens lerp(covariant AppTokens? other, double t) {
    if (other is! AppTokens) return this;
    return AppTokens(
      canvas: Color.lerp(canvas, other.canvas, t)!,
      canvasGrid: Color.lerp(canvasGrid, other.canvasGrid, t)!,
      panel: Color.lerp(panel, other.panel, t)!,
      panelElevated: Color.lerp(panelElevated, other.panelElevated, t)!,
      panelBorder: Color.lerp(panelBorder, other.panelBorder, t)!,
      text: Color.lerp(text, other.text, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      accentForeground: Color.lerp(
        accentForeground,
        other.accentForeground,
        t,
      )!,
      accentSoft: Color.lerp(accentSoft, other.accentSoft, t)!,
      selection: Color.lerp(selection, other.selection, t)!,
      handle: Color.lerp(handle, other.handle, t)!,
      success: Color.lerp(success, other.success, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      info: Color.lerp(info, other.info, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      videoBuffered: Color.lerp(videoBuffered, other.videoBuffered, t)!,
      videoBackground: Color.lerp(videoBackground, other.videoBackground, t)!,
      panelRadius: panelRadius + (other.panelRadius - panelRadius) * t,
      controlRadius: controlRadius + (other.controlRadius - controlRadius) * t,
      spacing: spacing + (other.spacing - spacing) * t,
    );
  }
}

extension AppThemeTokens on FThemeData {
  AppTokens get appTokens {
    for (final extension in extensions) {
      if (extension is AppTokens) return extension;
    }
    return colors.brightness == Brightness.dark
        ? AppTokens.dark
        : AppTokens.light;
  }
}

class AppTheme {
  // Compatibility aliases for painters and legacy feature surfaces.
  // Keep these aliases grayscale; document and drawing payload colors remain data.
  static const Color canvasDarkBg = Color(0xFF0A0A0A);
  static const Color canvasLightBg = Color(0xFFF5F5F5);
  static const Color panelDarkBg = Color(0xFF171717);
  static const Color panelDarkSurface = Color(0xFF262626);
  static const Color panelBorder = Color(0xFF404040);
  static const Color panelHighlight = Color(0xFF525252);

  static const Color braunOrange = Color(0xFFE5E5E5);
  static const Color braunAmber = Color(0xFFA3A3A3);
  static const Color retroSage = Color(0xFFD4D4D4);
  static const Color retroCobalt = Color(0xFFBDBDBD);
  static const Color retroCrt = Color(0xFFD4D4D4);
  static const Color primaryAccent = Color(0xFFE5E5E5);
  static const Color selectionOutline = Color(0xFFE5E5E5);
  static const Color handleFill = Color(0xFFFAFAFA);

  static final FThemeData lightForui = _forui(
    AppTokens.light,
    Brightness.light,
    touch: false,
  );
  static final FThemeData darkForui = _forui(
    AppTokens.dark,
    Brightness.dark,
    touch: false,
  );
  static final FThemeData lightTouchForui = _forui(
    AppTokens.light,
    Brightness.light,
    touch: true,
  );
  static final FThemeData darkTouchForui = _forui(
    AppTokens.dark,
    Brightness.dark,
    touch: true,
  );

  static ThemeData darkTheme = darkForui.toApproximateMaterialTheme();
  static ThemeData lightTheme = lightForui.toApproximateMaterialTheme();

  static FThemeData _forui(
    AppTokens tokens,
    Brightness brightness, {
    required bool touch,
  }) {
    final base = brightness == Brightness.dark
        ? FColors.neutralDark
        : FColors.neutralLight;
    final isDark = brightness == Brightness.dark;
    final colors = base.copyWith(
      brightness: brightness,
      systemOverlayStyle: isDark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      barrier: isDark ? const Color(0x99000000) : const Color(0x52000000),
      background: tokens.canvas,
      foreground: tokens.text,
      primary: tokens.accent,
      primaryForeground: tokens.accentForeground,
      secondary: tokens.accentSoft,
      secondaryForeground: tokens.text,
      muted: tokens.accentSoft,
      mutedForeground: tokens.textMuted,
      destructive: tokens.danger,
      destructiveForeground: isDark
          ? const Color(0xFF171717)
          : const Color(0xFFFAFAFA),
      error: tokens.danger,
      errorForeground: isDark
          ? const Color(0xFF171717)
          : const Color(0xFFFAFAFA),
      card: tokens.panelElevated,
      border: tokens.panelBorder,
    );
    final typography = FTypography.inherit(colors: colors, touch: touch);
    final style =
        FStyle.inherit(
          colors: colors,
          typography: typography,
          touch: touch,
        ).copyWith(
          borderRadius: FBorderRadius(
            xs2: BorderRadius.circular(4),
            xs: BorderRadius.circular(6),
            sm: BorderRadius.circular(tokens.controlRadius),
            md: BorderRadius.circular(tokens.controlRadius + 2),
            lg: BorderRadius.circular(tokens.panelRadius),
            xl: BorderRadius.circular(tokens.panelRadius + 4),
            xl2: BorderRadius.circular(tokens.panelRadius + 8),
            xl3: BorderRadius.circular(tokens.panelRadius + 12),
            pill: BorderRadius.circular(100),
          ),
          pagePadding: EdgeInsetsDelta.value(
            EdgeInsets.all(tokens.spacing * 2),
          ),
        );
    return FThemeData(
      debugLabel:
          'Creative Canvas ${brightness.name} ${touch ? 'touch' : 'desktop'}',
      colors: colors,
      touch: touch,
      typography: typography,
      style: style,
      extensions: [tokens],
    );
  }
}
