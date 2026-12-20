import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mix/mix.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;

/// Brand colors sampled from the Varian mark and its deep-blue backdrop.
///
/// Keep these colors in the semantic theme below; feature widgets should use
/// [AppTokens] instead of referencing the brand values directly.
abstract final class AppBrandColors {
  static const Color navy = Color(0xFF08124F);
  static const Color blueprintSurface = Color(0xFF10205F);
  static const Color periwinkle = Color(0xFFB6C2FF);
  static const Color periwinkleMuted = Color(0xCCB6C2FF);
}

/// Default drafting colors for new objects drawn on the blueprint canvas.
///
/// Mirrors engineering blueprint paper: crisp solid white shapes and ink over
/// a cobalt blueprint surface, paired with solid cobalt architectural cards.
abstract final class CanvasBlueprintDefaults {
  static const Color ink = Color(0xFFFFFFFF);
  static const Color inkMuted = Color(0xFFD9E8FF);
  static const Color inkSubtle = Color(0xFFA8C5F0);
  static const Color shapeFill = Color(0xFFFFFFFF);
  static const Color shapeFillElevated = Color(0xFFF1F6FF);
  static const Color shapeStroke = Color(0xFF93C5FD);
  static const Color shapeLabelInk = Color(0xFF0F295C);
  static const Color vectorFill = Color(0xFFFFFFFF);
  static const Color frameBackground = Color(0xFF123B80);
  static const Color frameBorder = Color(0xFFFFFFFF);
  static const Color cardBackground = Color(0xFF163D82);
  static const Color cardHeaderBackground = Color(0xFF214FA0);
  static const Color cardZebraBackground = Color(0xFF1B458F);
  static const Color stickyNoteBackground = Color(0xFFFFFFFF);
  static const Color stickyNoteText = Color(0xFF0F295C);
  static const Color sketchCardBackground = Color(0xFF163D82);
  static const List<Color> chartPalette = [
    Color(0xFFFFFFFF),
    Color(0xFF93C5FD),
    Color(0xFFBAE6FD),
    Color(0xFFE0F2FE),
    Color(0xFF7DD3FC),
    Color(0xFFDBEAFE),
  ];
}

/// Theme-aware colors for objects created on the canvas.
///
/// Blueprint and dark canvases keep their drafting-white defaults. Light
/// canvases use dark ink and visible neutral fills so newly placed objects do
/// not disappear against the white surface.
@immutable
class CanvasObjectDefaults {
  final Color ink;
  final Color inkMuted;
  final Color shapeFill;
  final Color shapeFillElevated;
  final Color shapeStroke;
  final double shapeStrokeWidth;
  final Color shapeLabelInk;
  final Color vectorFill;
  final Color frameBackground;
  final Color frameBorder;
  final Color cardBackground;
  final Color cardHeaderBackground;
  final Color cardZebraBackground;
  final Color stickyNoteBackground;
  final Color stickyNoteText;
  final Color sketchCardBackground;
  final List<Color> chartPalette;

  const CanvasObjectDefaults({
    required this.ink,
    required this.inkMuted,
    required this.shapeFill,
    required this.shapeFillElevated,
    required this.shapeStroke,
    required this.shapeStrokeWidth,
    required this.shapeLabelInk,
    required this.vectorFill,
    required this.frameBackground,
    required this.frameBorder,
    required this.cardBackground,
    required this.cardHeaderBackground,
    required this.cardZebraBackground,
    required this.stickyNoteBackground,
    required this.stickyNoteText,
    required this.sketchCardBackground,
    required this.chartPalette,
  });

  bool get isLightCanvasPalette => shapeStrokeWidth > 0;

  static CanvasObjectDefaults forTokens(AppTokens tokens) {
    if (tokens.blueprintCanvas.computeLuminance() < 0.5) {
      return const CanvasObjectDefaults(
        ink: CanvasBlueprintDefaults.ink,
        inkMuted: CanvasBlueprintDefaults.inkMuted,
        shapeFill: CanvasBlueprintDefaults.shapeFill,
        shapeFillElevated: CanvasBlueprintDefaults.shapeFillElevated,
        shapeStroke: CanvasBlueprintDefaults.shapeStroke,
        shapeStrokeWidth: 0,
        shapeLabelInk: CanvasBlueprintDefaults.shapeLabelInk,
        vectorFill: CanvasBlueprintDefaults.vectorFill,
        frameBackground: CanvasBlueprintDefaults.frameBackground,
        frameBorder: CanvasBlueprintDefaults.frameBorder,
        cardBackground: CanvasBlueprintDefaults.cardBackground,
        cardHeaderBackground: CanvasBlueprintDefaults.cardHeaderBackground,
        cardZebraBackground: CanvasBlueprintDefaults.cardZebraBackground,
        stickyNoteBackground: CanvasBlueprintDefaults.stickyNoteBackground,
        stickyNoteText: CanvasBlueprintDefaults.stickyNoteText,
        sketchCardBackground: CanvasBlueprintDefaults.sketchCardBackground,
        chartPalette: CanvasBlueprintDefaults.chartPalette,
      );
    }

    final ink = ensureWcagTextContrast(
      tokens.blueprintInk,
      tokens.blueprintCanvas,
    );
    final muted = ensureWcagTextContrast(
      tokens.blueprintInkMuted,
      tokens.blueprintCanvas,
      darkFallback: const Color(0xFF525252),
      lightFallback: const Color(0xFFE5E7EB),
    );
    return CanvasObjectDefaults(
      ink: ink,
      inkMuted: muted,
      shapeFill: const Color(0xFFF3F4F6),
      shapeFillElevated: const Color(0xFFE5E7EB),
      shapeStroke: ink,
      shapeStrokeWidth: 1.5,
      shapeLabelInk: ink,
      vectorFill: const Color(0xFFF3F4F6),
      frameBackground: const Color(0xFFF9FAFB),
      frameBorder: ink,
      cardBackground: const Color(0xFFFFFFFF),
      cardHeaderBackground: const Color(0xFFE5E7EB),
      cardZebraBackground: const Color(0xFFF8FAFC),
      stickyNoteBackground: const Color(0xFFFEF08A),
      stickyNoteText: const Color(0xFF0F172A),
      sketchCardBackground: const Color(0xFFFFFFFF),
      chartPalette: const [
        Color(0xFF1D4ED8),
        Color(0xFF0F766E),
        Color(0xFFC2410C),
        Color(0xFF7E22CE),
        Color(0xFFBE123C),
        Color(0xFFA16207),
      ],
    );
  }

  String get inkHex =>
      '#${(ink.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';
}

/// Computes the WCAG 2.x contrast ratio between [a] and [b] (compositing
/// semi-transparent [a] over [b] when needed).
double wcagContrastRatio(Color a, Color b) {
  final bg = Color.fromARGB(
    0xFF,
    (b.r * 255.0).round() & 0xFF,
    (b.g * 255.0).round() & 0xFF,
    (b.b * 255.0).round() & 0xFF,
  );
  final fg = a.a < 0.999 ? Color.alphaBlend(a, bg) : a;
  final l1 = fg.computeLuminance();
  final l2 = bg.computeLuminance();
  final lighter = l1 >= l2 ? l1 : l2;
  final darker = l1 >= l2 ? l2 : l1;
  return (lighter + 0.05) / (darker + 0.05);
}

/// Returns [preferred] when it meets [minRatio] against [background]; otherwise
/// selects whichever of [darkFallback] or [lightFallback] maximizes contrast.
Color ensureWcagTextContrast(
  Color preferred,
  Color background, {
  Color darkFallback = const Color(0xFF0F172A),
  Color lightFallback = const Color(0xFFF8FAFC),
  double minRatio = 4.5,
}) {
  if (wcagContrastRatio(preferred, background) >= minRatio) {
    return preferred;
  }
  final darkRatio = wcagContrastRatio(darkFallback, background);
  final lightRatio = wcagContrastRatio(lightFallback, background);
  return darkRatio >= lightRatio ? darkFallback : lightFallback;
}

/// Semantic tokens shared by application chrome and canvas renderers.
///
/// Application chrome uses compact, logo-led blue surfaces, while neutral
/// light and dark tokens remain available to embedded document surfaces.
/// Document payload colors remain document data; these tokens only describe
/// surfaces owned by the application itself.
/// Official `shadcn_flutter` color schemes for the application.
///
/// The default is [AppColorTheme.slate]. Legacy enum values are retained for
/// compile compatibility and mapped cleanly onto their closest shadcn scheme.
enum AppColorTheme {
  slate(
    label: 'Slate',
    description: 'Crisp cool-gray slate palette',
    swatch: Color(0xFF0F172A),
  ),
  zinc(
    label: 'Zinc',
    description: 'Clean modern zinc neutral palette',
    swatch: Color(0xFF18181B),
  ),
  neutral(
    label: 'Neutral',
    description: 'Pure balanced neutral grayscale palette',
    swatch: Color(0xFF171717),
  ),
  gray(
    label: 'Gray',
    description: 'Classic cool gray studio palette',
    swatch: Color(0xFF111827),
  ),
  stone(
    label: 'Stone',
    description: 'Warm mineral stone neutral palette',
    swatch: Color(0xFF1C1917),
  ),
  blue(
    label: 'Blue',
    description: 'Focused cobalt blue accent palette',
    swatch: Color(0xFF2563EB),
  ),
  violet(
    label: 'Violet',
    description: 'Expressive studio violet accent palette',
    swatch: Color(0xFF7C3AED),
  ),
  rose(
    label: 'Rose',
    description: 'Editorial rose accent palette',
    swatch: Color(0xFFE11D48),
  ),
  orange(
    label: 'Orange',
    description: 'Warm industrial orange accent palette',
    swatch: Color(0xFFEA580C),
  ),
  green(
    label: 'Green',
    description: 'Natural emerald green accent palette',
    swatch: Color(0xFF16A34A),
  ),
  // Legacy values retained for compile compatibility with existing tests and
  // persisted documents; mapped onto their closest shadcn_flutter scheme.
  blueprint(
    label: 'Blueprint',
    description: 'Mapped to shadcn Blue',
    swatch: Color(0xFF2563EB),
  ),
  dark(
    label: 'Dark',
    description: 'Mapped to shadcn Slate dark',
    swatch: Color(0xFF0F172A),
  ),
  light(
    label: 'Light',
    description: 'Mapped to shadcn Slate light',
    swatch: Color(0xFFF8FAFC),
  ),
  system(
    label: 'System',
    description: 'Follow your device appearance with Slate',
    swatch: Color(0xFF475569),
  ),
  midnight(
    label: 'Midnight',
    description: 'Mapped to shadcn Slate',
    swatch: Color(0xFF0A1936),
  ),
  forest(
    label: 'Forest',
    description: 'Mapped to shadcn Green',
    swatch: Color(0xFF16A34A),
  ),
  indigo(
    label: 'Indigo',
    description: 'Mapped to shadcn Violet',
    swatch: Color(0xFF7C3AED),
  ),
  crimson(
    label: 'Crimson',
    description: 'Mapped to shadcn Rose',
    swatch: Color(0xFFE11D48),
  );

  final String label;
  final String description;
  final Color swatch;

  const AppColorTheme({
    required this.label,
    required this.description,
    required this.swatch,
  });
}

const appColorThemeChoices = <AppColorTheme>[
  AppColorTheme.slate,
  AppColorTheme.zinc,
  AppColorTheme.neutral,
  AppColorTheme.gray,
  AppColorTheme.stone,
  AppColorTheme.blue,
  AppColorTheme.violet,
  AppColorTheme.rose,
  AppColorTheme.orange,
  AppColorTheme.green,
];

/// Resolves the official `shadcn_flutter` [shadcn.ColorScheme] for [palette]
/// and [brightness].
shadcn.ColorScheme shadcnColorSchemeFor(
  AppColorTheme palette,
  Brightness brightness,
) {
  final isDark = brightness == Brightness.dark;
  return switch (palette) {
    AppColorTheme.slate || AppColorTheme.system || AppColorTheme.midnight =>
      isDark ? shadcn.ColorSchemes.darkSlate : shadcn.ColorSchemes.lightSlate,
    AppColorTheme.dark => shadcn.ColorSchemes.darkSlate,
    AppColorTheme.light => shadcn.ColorSchemes.lightSlate,
    AppColorTheme.zinc =>
      isDark ? shadcn.ColorSchemes.darkZinc : shadcn.ColorSchemes.lightZinc,
    AppColorTheme.neutral =>
      isDark
          ? shadcn.ColorSchemes.darkNeutral
          : shadcn.ColorSchemes.lightNeutral,
    AppColorTheme.gray =>
      isDark ? shadcn.ColorSchemes.darkGray : shadcn.ColorSchemes.lightGray,
    AppColorTheme.stone =>
      isDark ? shadcn.ColorSchemes.darkStone : shadcn.ColorSchemes.lightStone,
    AppColorTheme.blue || AppColorTheme.blueprint =>
      isDark
          ? shadcn.LegacyColorSchemes.darkBlue()
          : shadcn.LegacyColorSchemes.lightBlue(),
    AppColorTheme.violet || AppColorTheme.indigo =>
      isDark
          ? shadcn.LegacyColorSchemes.darkViolet()
          : shadcn.LegacyColorSchemes.lightViolet(),
    AppColorTheme.rose || AppColorTheme.crimson =>
      isDark
          ? shadcn.LegacyColorSchemes.darkRose()
          : shadcn.LegacyColorSchemes.lightRose(),
    AppColorTheme.orange =>
      isDark
          ? shadcn.LegacyColorSchemes.darkOrange()
          : shadcn.LegacyColorSchemes.lightOrange(),
    AppColorTheme.green || AppColorTheme.forest =>
      isDark
          ? shadcn.LegacyColorSchemes.darkGreen()
          : shadcn.LegacyColorSchemes.lightGreen(),
  };
}

@immutable
class AppTokens extends ThemeExtension<AppTokens> {
  // Fixed ink and paper of the public kinetic exhibit. The editor, manuals
  // and configuration controls continue to follow the selected palette.
  static const exhibitPaper = Color(0xFFFBFBF9);
  static const exhibitInk = Color(0xFF090909);
  static const exhibitBlue = Color(0xFF1235EF);
  static const Color paperTextureHighlight = Color(0xFFFFFFFF);
  static const Color paperTextureShade = Color(0xFF000000);

  final Color canvas;
  final Color canvasGrid;
  final Color blueprintCanvas;
  final Color blueprintGrid;
  final Color blueprintInk;
  final Color blueprintInkMuted;
  final Color blueprintHighlight;
  final Color surfaceTextureHighlight;
  final Color surfaceTextureShade;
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
  final Color raisedShadow;
  final Color pressedShadow;
  final double panelRadius;
  final double controlRadius;
  final double spacing;
  final double uiScale;

  const AppTokens({
    required this.canvas,
    required this.canvasGrid,
    this.blueprintCanvas = const Color(0xFF1A52A8),
    this.blueprintGrid = const Color(0xFFFFFFFF),
    this.blueprintInk = const Color(0xFFFFFFFF),
    this.blueprintInkMuted = const Color(0xCCD9E8FF),
    this.blueprintHighlight = const Color(0xFF7DD3FC),
    this.surfaceTextureHighlight = AppTokens.paperTextureHighlight,
    this.surfaceTextureShade = AppTokens.paperTextureShade,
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
    required this.raisedShadow,
    required this.pressedShadow,
    this.panelRadius = 12,
    this.controlRadius = 8,
    this.spacing = 8,
    this.uiScale = 1.0,
  });

  /// Reads the semantic application tokens installed by [AppTheme].
  ///
  /// An absent extension is a composition error: silently substituting a
  /// generic palette would let a screen render with an unreviewed style.
  static AppTokens of(BuildContext context) {
    final tokens = Theme.of(context).extension<AppTokens>();
    assert(tokens != null, 'AppTokens missing. Use an AppTheme ThemeData.');
    return tokens!;
  }

  static const light = AppTokens(
    canvas: Color(0xFFFDFDFC),
    canvasGrid: Color(0xFFEAEAE8),
    blueprintCanvas: Color(0xFFFFFFFF),
    blueprintGrid: Color(0xFFE5E5E5),
    blueprintInk: Color(0xFF171717),
    blueprintInkMuted: Color(0xFF525252),
    blueprintHighlight: Color(0xFF69B4FF),
    panel: Color(0xFFF6F6F6),
    panelElevated: Color(0xFFFFFFFF),
    panelBorder: Color(0xFFEAEAE8),
    text: Color(0xFF111111),
    textMuted: Color(0xFF525252),
    accent: Color(0xFF1A52A8),
    accentForeground: Color(0xFFFFFFFF),
    accentSoft: Color(0xFFEAF1FC),
    selection: Color(0xFF2480ED),
    handle: Color(0xFFFFFFFF),
    success: Color(0xFF1E7A44),
    warning: Color(0xFFB45309),
    info: Color(0xFF1D64C8),
    danger: Color(0xFFD90448),
    videoBuffered: Color(0xFFA3A3A3),
    videoBackground: Color(0xFFEDEDEB),
    raisedShadow: Color(0x12000000),
    pressedShadow: Color(0xA6FFFFFF),
  );

  static const dark = AppTokens(
    canvas: Color(0xFF131315),
    canvasGrid: Color(0xFF26262B),
    blueprintCanvas: Color(0xFF0A0A0A),
    blueprintGrid: Color(0xFF333333),
    blueprintInk: Color(0xFFFFFFFF),
    blueprintInkMuted: Color(0xFFB4B4BB),
    blueprintHighlight: Color(0xFF7DD3FC),
    panel: Color(0xFF1A1A1A),
    panelElevated: Color(0xFF26262B),
    panelBorder: Color(0xFF2D2D33),
    text: Color(0xFFF4F3F1),
    textMuted: Color(0xFFB4B4BB),
    accent: Color(0xFF2563EB),
    accentForeground: Color(0xFFFFFFFF),
    accentSoft: Color(0xFF1B2B4A),
    selection: Color(0xFF3D9BFF),
    handle: Color(0xFFFFFFFF),
    success: Color(0xFF4ADE80),
    warning: Color(0xFFF5A64B),
    info: Color(0xFF3D9BFF),
    danger: Color(0xFFFF5C8D),
    videoBuffered: Color(0xFF737373),
    videoBackground: Color(0xFF26262B),
    raisedShadow: Color(0x52000000),
    pressedShadow: Color(0x14FFFFFF),
  );

  /// Compact Varian-blue chrome tokens for canvas panels, docks, and menus.
  static const blueprintChromeLight = AppTokens(
    canvas: Color(0xEB10205F),
    canvasGrid: Color(0x28FFFFFF),
    blueprintCanvas: AppBrandColors.blueprintSurface,
    blueprintGrid: Color(0xFFFFFFFF),
    blueprintInk: Color(0xFFFFFFFF),
    blueprintInkMuted: Color(0xCCD8E8FF),
    blueprintHighlight: AppBrandColors.periwinkle,
    panel: Color(0x1EFFFFFF),
    panelElevated: Color(0xFF12246B),
    panelBorder: Color(0x36B6C2FF),
    text: Color(0xFFFFFFFF),
    textMuted: AppBrandColors.periwinkleMuted,
    accent: AppBrandColors.periwinkle,
    accentForeground: AppBrandColors.navy,
    accentSoft: Color(0x29B6C2FF),
    selection: AppBrandColors.periwinkle,
    handle: Color(0xFFFFFFFF),
    success: Color(0xFF86EFAC),
    warning: Color(0xFFFDE047),
    info: AppBrandColors.periwinkle,
    danger: Color(0xFFFDA4AF),
    videoBuffered: Color(0x88D8E8FF),
    videoBackground: Color(0x330F336B),
    raisedShadow: Color(0x33081C3D),
    pressedShadow: Color(0x1FFFFFFF),
  );

  /// Deep midnight blueprint-glass chrome tokens for Canvas panels, docks, and
  /// menus in Dark mode.
  static const blueprintChromeDark = AppTokens(
    canvas: Color(0xEE070D39),
    canvasGrid: Color(0x20B6C2FF),
    blueprintCanvas: AppBrandColors.navy,
    blueprintGrid: Color(0xFFE6F0FF),
    blueprintInk: Color(0xFFFFFFFF),
    blueprintInkMuted: Color(0xB8C7DDFF),
    blueprintHighlight: AppBrandColors.periwinkle,
    panel: Color(0x1BB6C2FF),
    panelElevated: Color(0xF50D1648),
    panelBorder: Color(0x2CB6C2FF),
    text: Color(0xFFF4F8FF),
    textMuted: AppBrandColors.periwinkleMuted,
    accent: AppBrandColors.periwinkle,
    accentForeground: AppBrandColors.navy,
    accentSoft: Color(0x266F82E8),
    selection: AppBrandColors.periwinkle,
    handle: Color(0xFFFFFFFF),
    success: Color(0xFF4ADE80),
    warning: Color(0xFFF5A64B),
    info: AppBrandColors.periwinkle,
    danger: Color(0xFFFF6B8B),
    videoBuffered: Color(0x7393C5FD),
    videoBackground: Color(0xFF050E21),
    raisedShadow: Color(0x52020714),
    pressedShadow: Color(0x1A93C5FD),
  );

  /// Architectural pine emerald palette.
  static const forestChrome = AppTokens(
    canvas: Color(0xEA082721),
    canvasGrid: Color(0x24FFFFFF),
    blueprintCanvas: Color(0xFF0B322A),
    blueprintGrid: Color(0xFFFFFFFF),
    blueprintInk: Color(0xFFFFFFFF),
    blueprintInkMuted: Color(0xCCCEEBE2),
    blueprintHighlight: Color(0xFF6EE7B7),
    panel: Color(0x1CFFFFFF),
    panelElevated: Color(0xF5092B24),
    panelBorder: Color(0x2EFFFFFF),
    text: Color(0xFFFFFFFF),
    textMuted: Color(0xCCCEEBE2),
    accent: Color(0xFFFFFFFF),
    accentForeground: Color(0xFF0B322A),
    accentSoft: Color(0x26FFFFFF),
    selection: Color(0xFF6EE7B7),
    handle: Color(0xFFFFFFFF),
    success: Color(0xFF86EFAC),
    warning: Color(0xFFFDE047),
    info: Color(0xFF6EE7B7),
    danger: Color(0xFFFDA4AF),
    videoBuffered: Color(0x88CEEBE2),
    videoBackground: Color(0x33051C17),
    raisedShadow: Color(0x3B03120E),
    pressedShadow: Color(0x1FFFFFFF),
  );

  /// Graphite slate palette.
  static const slateChrome = AppTokens(
    canvas: Color(0xEE10141B),
    canvasGrid: Color(0x22FFFFFF),
    blueprintCanvas: Color(0xFF151A22),
    blueprintGrid: Color(0xFFFFFFFF),
    blueprintInk: Color(0xFFFFFFFF),
    blueprintInkMuted: Color(0xC2C2CEDB),
    blueprintHighlight: Color(0xFF7DD3FC),
    panel: Color(0x1BFFFFFF),
    panelElevated: Color(0xF5121720),
    panelBorder: Color(0x2CFFFFFF),
    text: Color(0xFFF8FAFC),
    textMuted: Color(0xC2C2CEDB),
    accent: Color(0xFFFFFFFF),
    accentForeground: Color(0xFF151A22),
    accentSoft: Color(0x26FFFFFF),
    selection: Color(0xFF7DD3FC),
    handle: Color(0xFFFFFFFF),
    success: Color(0xFF86EFAC),
    warning: Color(0xFFFDE047),
    info: Color(0xFF7DD3FC),
    danger: Color(0xFFFDA4AF),
    videoBuffered: Color(0x80C2CEDB),
    videoBackground: Color(0x330B0E14),
    raisedShadow: Color(0x4A05070A),
    pressedShadow: Color(0x1AFFFFFF),
  );

  /// Royal indigo/violet architectural palette.
  static const indigoChrome = AppTokens(
    canvas: Color(0xEA1B113E),
    canvasGrid: Color(0x24FFFFFF),
    blueprintCanvas: Color(0xFF21164B),
    blueprintGrid: Color(0xFFFFFFFF),
    blueprintInk: Color(0xFFFFFFFF),
    blueprintInkMuted: Color(0xCCDDD4FA),
    blueprintHighlight: Color(0xFFC4B5FD),
    panel: Color(0x1EFFFFFF),
    panelElevated: Color(0xF51D1342),
    panelBorder: Color(0x30FFFFFF),
    text: Color(0xFFFFFFFF),
    textMuted: Color(0xCCDDD4FA),
    accent: Color(0xFFFFFFFF),
    accentForeground: Color(0xFF21164B),
    accentSoft: Color(0x29FFFFFF),
    selection: Color(0xFFC4B5FD),
    handle: Color(0xFFFFFFFF),
    success: Color(0xFF86EFAC),
    warning: Color(0xFFFDE047),
    info: Color(0xFFC4B5FD),
    danger: Color(0xFFFDA4AF),
    videoBuffered: Color(0x88DDD4FA),
    videoBackground: Color(0x33120B2B),
    raisedShadow: Color(0x3F0B061D),
    pressedShadow: Color(0x1FFFFFFF),
  );

  /// Warm architectural crimson/burgundy palette.
  static const crimsonChrome = AppTokens(
    canvas: Color(0xEA380F1A),
    canvasGrid: Color(0x24FFFFFF),
    blueprintCanvas: Color(0xFF451320),
    blueprintGrid: Color(0xFFFFFFFF),
    blueprintInk: Color(0xFFFFFFFF),
    blueprintInkMuted: Color(0xCCF7D4DC),
    blueprintHighlight: Color(0xFFFDA4AF),
    panel: Color(0x1EFFFFFF),
    panelElevated: Color(0xF53D101C),
    panelBorder: Color(0x30FFFFFF),
    text: Color(0xFFFFFFFF),
    textMuted: Color(0xCCF7D4DC),
    accent: Color(0xFFFFFFFF),
    accentForeground: Color(0xFF451320),
    accentSoft: Color(0x29FFFFFF),
    selection: Color(0xFFFDA4AF),
    handle: Color(0xFFFFFFFF),
    success: Color(0xFF86EFAC),
    warning: Color(0xFFFDE047),
    info: Color(0xFF7DD3FC),
    danger: Color(0xFFFECDD3),
    videoBuffered: Color(0x88F7D4DC),
    videoBackground: Color(0x33260911),
    raisedShadow: Color(0x441A050B),
    pressedShadow: Color(0x1FFFFFFF),
  );

  /// Derives every semantic token from an official `shadcn_flutter`
  /// [shadcn.ColorScheme], base [radius] multiplier, and [scaling] factor.
  factory AppTokens.fromShadcn(
    shadcn.ColorScheme scheme, {
    double radius = 0.5,
    double scaling = 1.0,
  }) {
    final isDark = scheme.brightness == Brightness.dark;
    final clampedRadius = radius.clamp(0.0, 1.0);
    final clampedScale = scaling.clamp(0.5, 1.5);
    return AppTokens(
      canvas: scheme.background,
      canvasGrid: scheme.border,
      blueprintCanvas: scheme.background,
      blueprintGrid: scheme.border,
      blueprintInk: scheme.foreground,
      blueprintInkMuted: scheme.mutedForeground,
      blueprintHighlight: scheme.ring,
      panel: scheme.card,
      panelElevated: scheme.popover,
      panelBorder: scheme.border,
      text: scheme.foreground,
      textMuted: scheme.mutedForeground,
      accent: scheme.primary,
      accentForeground: scheme.primaryForeground,
      accentSoft: scheme.accent,
      selection: scheme.ring,
      handle: scheme.primaryForeground,
      success: scheme.chart2,
      warning: scheme.chart4,
      info: scheme.chart1,
      danger: scheme.destructive,
      videoBuffered: scheme.mutedForeground,
      videoBackground: scheme.muted,
      raisedShadow: isDark ? const Color(0x52000000) : const Color(0x14000000),
      pressedShadow: scheme.foreground.withValues(alpha: isDark ? 0.08 : 0.04),
      panelRadius: clampedRadius * 24,
      controlRadius: clampedRadius * 16,
      spacing: 8,
      uiScale: clampedScale,
    );
  }

  static AppTokens forPalette(
    AppColorTheme palette, {
    Brightness brightness = Brightness.light,
    double radius = 0.5,
    double scaling = 1.0,
  }) => AppTokens.fromShadcn(
    shadcnColorSchemeFor(palette, brightness),
    radius: radius,
    scaling: scaling,
  );

  /// Raises muted text and panel outlines to the foreground contrast level
  /// while leaving the active brand palette and semantic status colors intact.
  AppTokens forHighContrast() => copyWith(panelBorder: text, textMuted: text);

  /// Translucent selection tint so highlighted text remains legible and meets
  /// WCAG AA contrast across every light, dark, and colored theme.
  Color get textSelectionHighlight {
    final opaqueBg = canvas.withValues(alpha: 1.0);
    final isDark = opaqueBg.computeLuminance() < 0.25;
    final tintBase = isDark
        ? (selection.computeLuminance() > 0.15 ? selection : accent)
        : (selection.computeLuminance() < 0.72 ? selection : accent);
    var alpha = isDark ? 0.28 : 0.22;
    while (alpha > 0.12 &&
        wcagContrastRatio(
              text,
              Color.alphaBlend(tintBase.withValues(alpha: alpha), opaqueBg),
            ) <
            4.5) {
      alpha -= 0.04;
    }
    return tintBase.withValues(alpha: alpha);
  }

  bool get isBlueprintChrome =>
      this == blueprintChromeLight ||
      this == blueprintChromeDark ||
      this == forestChrome ||
      this == slateChrome ||
      this == indigoChrome ||
      this == crimsonChrome;

  @override
  AppTokens copyWith({
    Color? canvas,
    Color? canvasGrid,
    Color? blueprintCanvas,
    Color? blueprintGrid,
    Color? blueprintInk,
    Color? blueprintInkMuted,
    Color? blueprintHighlight,
    Color? surfaceTextureHighlight,
    Color? surfaceTextureShade,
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
    Color? raisedShadow,
    Color? pressedShadow,
    double? panelRadius,
    double? controlRadius,
    double? spacing,
    double? uiScale,
  }) => AppTokens(
    canvas: canvas ?? this.canvas,
    canvasGrid: canvasGrid ?? this.canvasGrid,
    blueprintCanvas: blueprintCanvas ?? this.blueprintCanvas,
    blueprintGrid: blueprintGrid ?? this.blueprintGrid,
    blueprintInk: blueprintInk ?? this.blueprintInk,
    blueprintInkMuted: blueprintInkMuted ?? this.blueprintInkMuted,
    blueprintHighlight: blueprintHighlight ?? this.blueprintHighlight,
    surfaceTextureHighlight:
        surfaceTextureHighlight ?? this.surfaceTextureHighlight,
    surfaceTextureShade: surfaceTextureShade ?? this.surfaceTextureShade,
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
    raisedShadow: raisedShadow ?? this.raisedShadow,
    pressedShadow: pressedShadow ?? this.pressedShadow,
    panelRadius: panelRadius ?? this.panelRadius,
    controlRadius: controlRadius ?? this.controlRadius,
    spacing: spacing ?? this.spacing,
    uiScale: uiScale ?? this.uiScale,
  );

  @override
  AppTokens lerp(covariant AppTokens? other, double t) {
    if (other is! AppTokens) return this;
    return AppTokens(
      canvas: Color.lerp(canvas, other.canvas, t)!,
      canvasGrid: Color.lerp(canvasGrid, other.canvasGrid, t)!,
      blueprintCanvas: Color.lerp(blueprintCanvas, other.blueprintCanvas, t)!,
      blueprintGrid: Color.lerp(blueprintGrid, other.blueprintGrid, t)!,
      blueprintInk: Color.lerp(blueprintInk, other.blueprintInk, t)!,
      blueprintInkMuted: Color.lerp(
        blueprintInkMuted,
        other.blueprintInkMuted,
        t,
      )!,
      blueprintHighlight: Color.lerp(
        blueprintHighlight,
        other.blueprintHighlight,
        t,
      )!,
      surfaceTextureHighlight: Color.lerp(
        surfaceTextureHighlight,
        other.surfaceTextureHighlight,
        t,
      )!,
      surfaceTextureShade: Color.lerp(
        surfaceTextureShade,
        other.surfaceTextureShade,
        t,
      )!,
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
      raisedShadow: Color.lerp(raisedShadow, other.raisedShadow, t)!,
      pressedShadow: Color.lerp(pressedShadow, other.pressedShadow, t)!,
      panelRadius: panelRadius + (other.panelRadius - panelRadius) * t,
      controlRadius: controlRadius + (other.controlRadius - controlRadius) * t,
      spacing: spacing + (other.spacing - spacing) * t,
      uiScale: uiScale + (other.uiScale - uiScale) * t,
    );
  }
}

abstract final class AppSpacing {
  static const double xxs = 2;
  static const double xs = 4;
  static const double sm = 6;
  static const double md = 8;
  static const double lg = 12;
  static const double xl = 16;
  static const double page = 12;
  static const double pageWide = 16;
}

/// Compact layout grid and reading measure tokens on a 4px rhythm.
abstract final class AppLayoutGrid {
  static const double unit = 4;
  static const double baseline = 8;
  static const double gutter = 12;
  static const double wideGutter = 16;
  static const double editorialMeasure = 680;
  static const double railWidth = 220;
  static const int sidebarFlex = 4;
  static const int mainFlex = 8;
}

abstract final class AppTypography {
  static const double compactMetadataSize = 11;
  static const double metadataSize = 11.5;
  static const double labelSize = 12;
  static const double controlLabelSize = 13;
  static const double bodySmallSize = 12.5;
  static const double bodySize = 13.5;
  static const double sectionSize = 14;
  static const double sectionHeadingSize = 17;
  static const double compactSectionHeadingSize = 16;
  static const double headingSize = 18;
  static const double displaySize = 22;
  static const double displayTracking = -0.3;
  static const double landingHeroTracking = -1.25;
  static const double exhibitDisplayTracking = -1.8;
  static const double exhibitSectionTracking = -1.45;
  static const double exhibitHeadingTracking = -1.3;
  static const double exhibitFeatureTracking = -1.2;
  static const double exhibitTitleTracking = -1.1;
  static const double exhibitSubheadingTracking = -1.0;
  static const double exhibitCompanionTracking = -0.8;
  static const double exhibitEyebrowTracking = 1.4;
  static const double trayHeaderTracking = 1.2;
  static const double sidebarBrandTracking = 1.0;
  static const double bezelLabelTracking = 0.85;
  static const double badgeTracking = 0.6;
  static const double documentHeadingTracking = -0.4;
  static const double spacedCtaTracking = 0.65;
  static const double headingTracking = -0.35;
  static const double compactHeadingTracking = -0.18;
  static const double sectionHeadingTracking = -0.2;
  static const double titleTracking = -0.15;
  static const double controlLabelTracking = -0.1;
  static const double bodyLargeTracking = -0.08;
  static const double bodyTracking = -0.09;
  static const double bodySmallTracking = -0.04;
  static const double actionLabelTracking = -0.05;
  static const double labelTracking = -0.02;
  static const double metadataTracking = 0.05;
  static const double overlineTracking = 0.35;
  static const double inspectorSectionLabelTracking = 0.4;
  static const double menuItemTracking = -0.08;
  static const double menuSectionTracking = 0.45;
  static const double sectionHeaderTracking = 0.15;
  static const double calloutTitleTracking = -0.25;
  static const double watermarkTracking = 2;
  static const double brandWordmarkTracking = 2.4;
  static const double brandDescriptorTracking = 1.1;
  static const double desktopBrandTracking = 0.3;
  static const double headingLineHeight = 1.2;
  static const double sectionHeadingLineHeight = 1.25;
  static const double sectionLineHeight = 1.3;
  static const double bodyLargeLineHeight = 1.38;
  static const double bodyLineHeight = 1.36;
  static const double bodySmallLineHeight = 1.34;
  static const double brandWordmarkLineHeight = 1.05;
  static const double brandDescriptorLineHeight = 1.15;
  static const String primaryFamily = 'Inter';
  static const List<String> primaryFallback = [
    'Inter',
    'SF Pro Text',
    'Segoe UI',
    'sans-serif',
  ];
  static const String monoFamily = 'SF Mono';
  static const List<String> monoFallback = [
    'SF Mono',
    'Consolas',
    'Liberation Mono',
    'Menlo',
    'monospace',
  ];

  static TextStyle body(
    BuildContext context, {
    Color? color,
    FontWeight? fontWeight,
  }) => Theme.of(context).textTheme.bodyMedium!.copyWith(
    color: color ?? context.appTokens.text,
    fontWeight: fontWeight,
  );

  static TextStyle bodySmall(BuildContext context, {Color? color}) => Theme.of(
    context,
  ).textTheme.bodySmall!.copyWith(color: color ?? context.appTokens.textMuted);

  static TextStyle mono(
    BuildContext context, {
    double? fontSize,
    Color? color,
    FontWeight fontWeight = FontWeight.w400,
  }) => TextStyle(
    fontFamily: monoFamily,
    fontFamilyFallback: monoFallback,
    fontWeight: fontWeight,
    fontSize: fontSize ?? metadataSize,
    fontFeatures: const [FontFeature.tabularFigures()],
    color: color ?? context.appTokens.textMuted,
  );

  /// Compact display and section heading in Inter.
  static TextStyle sectionHeading(
    BuildContext context, {
    double fontSize = sectionHeadingSize,
    Color? color,
    FontWeight fontWeight = FontWeight.w500,
    double height = sectionHeadingLineHeight,
  }) => TextStyle(
    fontFamily: primaryFamily,
    fontFamilyFallback: primaryFallback,
    fontSize: fontSize,
    fontWeight: fontWeight,
    letterSpacing: fontSize >= 18 ? headingTracking : compactHeadingTracking,
    height: height,
    color: color ?? context.appTokens.text,
  );

  /// Subtle metadata eyebrow and category label.
  static TextStyle overline(
    BuildContext context, {
    double fontSize = metadataSize,
    Color? color,
  }) => TextStyle(
    fontFamily: primaryFamily,
    fontFamilyFallback: primaryFallback,
    fontSize: fontSize,
    fontWeight: FontWeight.w500,
    letterSpacing: overlineTracking,
    color: color ?? context.appTokens.textMuted,
  );

  /// Branded stamp used over published canvas previews.
  static TextStyle watermark(BuildContext context, {Color? color}) => TextStyle(
    fontFamily: primaryFamily,
    fontFamilyFallback: primaryFallback,
    fontSize: displaySize,
    fontWeight: FontWeight.w800,
    letterSpacing: watermarkTracking,
    color: color ?? context.appTokens.text,
  );
}

abstract final class AppRadius {
  static const double control = 8;
  static const double panel = 12;
  static const double dialog = 16;
  static const double pill = 999;
  static const double scrollbarThumb = 2;
}

abstract final class AppBorder {
  static const double thin = 1;
  static const double focus = 2;
}

abstract final class AppControlSize {
  static const double extraSmall = 28;
  static const double compact = 30;
  static const double regular = 34;
  static const double input = 36;
  static const double touch = 40;
  static const double minimumHitTarget = 44;
}

abstract final class AppCanvasPaletteSize {
  static const double diagramFlyoutMaxWidth = 330;
  static const double diagramFlyoutPreferredHeight = 470;
  static const double diagramShapeTileMaxWidth = 144;
  static const double diagramShapeItemHeight = 80;
  static const double chartFlyoutMaxWidth = 344;
  static const double chartTileWidth = 101;
}

abstract final class AppOverlaySize {
  static const double menuMaxHeight = 360;
  static const double statusNoticeMaxWidth = 520;
}

abstract final class AppIconSize {
  static const double small = 12;
  static const double compact = 14;
  static const double regular = 16;
  static const double large = 20;
  static const double display = 24;
}

abstract final class AppProgressIndicator {
  static const double circularSize = 20;
  static const double circularStrokeWidth = 2.4;
  static const double linearHeight = 3;
}

abstract final class AppElevation {
  static const double panelOffset = 2;
  static const double panelBlur = 6;
  static const double controlOffset = 1;
  static const double controlBlur = 3;
  static const double pressedOffset = 1;
  static const double pressedBlur = 2;
  static const double floatingOffset = 4;
  static const double floatingBlur = 16;
  static const double ambientNearOffset = 1;
  static const double ambientNearBlur = 2;
  static const double ambientFarOffset = 6;
  static const double ambientFarBlur = 16;
  static const double primaryActionOffset = 1;
  static const double primaryActionBlur = 2;
  static const double popoverNearOffset = 4;
  static const double popoverNearBlur = 20;
  static const double popoverFarOffset = 12;
  static const double popoverFarBlur = 32;
}

abstract final class AppOpacity {
  static const double disabled = 0.48;
  static const double hover = 0.08;
  static const double focus = 0.12;
  static const double subtleBackdrop = 0.10;
  static const double overlay = 0.52;
  static const double watermark = 0.54;
  static const double paperTextureHighlight = 0.018;
  static const double subtlePaperTextureHighlight = 0.01;
  static const double paperTextureShade = 0.03;
  static const double subtlePaperTextureShade = 0.015;
}

abstract final class AppMotion {
  static const Duration short = Duration(milliseconds: 120);
  static const Duration hover = Duration(milliseconds: 140);
  static const Duration standard = Duration(milliseconds: 180);
  static const Duration snappy = Duration(milliseconds: 220);
  static const Duration smooth = Duration(milliseconds: 300);
  static const Duration settle = Duration(milliseconds: 440);
  static const Duration staggerStep = Duration(milliseconds: 50);
  static const Curve snappyCurve = Cubic(0.175, 0.885, 0.32, 1.1);
  static const Curve smoothCurve = Cubic(0.19, 1.0, 0.22, 1.0);
  static const Curve settleCurve = Cubic(0.22, 0.9, 0.16, 1.0);
  static const Curve easeInCurve = Curves.easeInCubic;

  static Duration durationFor(BuildContext context, Duration duration) =>
      MediaQuery.disableAnimationsOf(context) ? Duration.zero : duration;
}

/// Shared smooth route transition across the supported platforms.
class AppPageTransitionsBuilder extends PageTransitionsBuilder {
  const AppPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return FadeTransition(
      opacity: CurvedAnimation(parent: animation, curve: AppMotion.smoothCurve),
      child: child,
    );
  }
}

/// Restrained elevation used by floating controls and overlays.
abstract final class AppShadows {
  static List<BoxShadow> ambient(AppTokens tokens) => [
    BoxShadow(
      color: tokens.raisedShadow.withValues(alpha: 0.08),
      offset: const Offset(0, AppElevation.ambientNearOffset),
      blurRadius: AppElevation.ambientNearBlur,
    ),
    BoxShadow(
      color: tokens.raisedShadow.withValues(alpha: 0.06),
      offset: const Offset(0, AppElevation.ambientFarOffset),
      blurRadius: AppElevation.ambientFarBlur,
    ),
  ];

  static List<BoxShadow> dock(AppTokens tokens, {bool dark = false}) => [
    BoxShadow(
      color: tokens.raisedShadow.withValues(alpha: dark ? 0.20 : 0.07),
      offset: const Offset(0, AppElevation.controlOffset),
      blurRadius: AppElevation.controlBlur,
    ),
  ];

  static List<BoxShadow> popover(AppTokens tokens, {bool dark = false}) => [
    BoxShadow(
      color: tokens.raisedShadow.withValues(alpha: dark ? 0.36 : 0.08),
      offset: const Offset(0, AppElevation.popoverNearOffset),
      blurRadius: AppElevation.popoverNearBlur,
    ),
    BoxShadow(
      color: tokens.raisedShadow.withValues(alpha: dark ? 0.22 : 0.04),
      offset: const Offset(0, AppElevation.popoverFarOffset),
      blurRadius: AppElevation.popoverFarBlur,
    ),
  ];

  static List<BoxShadow> secondaryControl(
    AppTokens tokens, {
    bool dark = false,
  }) => [
    BoxShadow(
      color: tokens.raisedShadow.withValues(alpha: dark ? 0.22 : 0.06),
      offset: const Offset(0, AppElevation.controlOffset),
      blurRadius: AppElevation.controlBlur,
    ),
  ];
}

extension AppBuildContextTokens on BuildContext {
  AppTokens get appTokens => AppTokens.of(this);
}

abstract final class AppMixTokens {
  static const canvas = ColorToken('app.canvas');
  static const panel = ColorToken('app.panel');
  static const panelElevated = ColorToken('app.panel.elevated');
  static const border = ColorToken('app.border');
  static const text = ColorToken('app.text');
  static const textMuted = ColorToken('app.text.muted');
  static const accent = ColorToken('app.accent');
  static const accentForeground = ColorToken('app.accent.foreground');
  static const accentSoft = ColorToken('app.accent.soft');
  static const success = ColorToken('app.status.success');
  static const warning = ColorToken('app.status.warning');
  static const info = ColorToken('app.status.info');
  static const danger = ColorToken('app.status.danger');
  static const successSoft = ColorToken('app.status.success.soft');
  static const warningSoft = ColorToken('app.status.warning.soft');
  static const infoSoft = ColorToken('app.status.info.soft');
  static const dangerSoft = ColorToken('app.status.danger.soft');
  static const raisedShadow = ColorToken('app.shadow.raised');
  static const pressedShadow = ColorToken('app.shadow.pressed');

  static Map<ColorToken, Color> colors(AppTokens tokens) => {
    canvas: tokens.canvas,
    panel: tokens.panel,
    panelElevated: tokens.panelElevated,
    border: tokens.panelBorder,
    text: tokens.text,
    textMuted: tokens.textMuted,
    accent: tokens.accent,
    accentForeground: tokens.accentForeground,
    accentSoft: tokens.accentSoft,
    success: tokens.success,
    warning: tokens.warning,
    info: tokens.info,
    danger: tokens.danger,
    successSoft: Color.alphaBlend(
      tokens.success.withValues(alpha: 0.12),
      tokens.panel,
    ),
    warningSoft: Color.alphaBlend(
      tokens.warning.withValues(alpha: 0.12),
      tokens.panel,
    ),
    infoSoft: Color.alphaBlend(
      tokens.info.withValues(alpha: 0.12),
      tokens.panel,
    ),
    dangerSoft: Color.alphaBlend(
      tokens.danger.withValues(alpha: 0.12),
      tokens.panel,
    ),
    raisedShadow: tokens.raisedShadow,
    pressedShadow: tokens.pressedShadow,
  };
}

abstract final class AppStyles {
  static final surface = BoxStyler()
      .color(AppMixTokens.panelElevated())
      .borderRounded(AppRadius.panel);

  static final control = BoxStyler()
      .color(AppMixTokens.panel())
      .borderRounded(AppRadius.control)
      .boxShadows([
        BoxShadowMix(
          color: AppMixTokens.raisedShadow(),
          offset: const Offset(
            AppElevation.controlOffset,
            AppElevation.controlOffset,
          ),
          blurRadius: AppElevation.controlBlur,
        ),
        BoxShadowMix(
          color: AppMixTokens.pressedShadow(),
          offset: const Offset(
            -AppElevation.controlOffset,
            -AppElevation.controlOffset,
          ),
          blurRadius: AppElevation.controlBlur,
        ),
      ])
      .onPressed(
        BoxStyler().boxShadows([
          BoxShadowMix(
            color: AppMixTokens.pressedShadow(),
            offset: const Offset(
              AppElevation.pressedOffset,
              AppElevation.pressedOffset,
            ),
            blurRadius: AppElevation.pressedBlur,
          ),
          BoxShadowMix(
            color: AppMixTokens.raisedShadow(),
            offset: const Offset(
              -AppElevation.pressedOffset,
              -AppElevation.pressedOffset,
            ),
            blurRadius: AppElevation.pressedBlur,
          ),
        ]),
      );

  static final pressedControl = BoxStyler()
      .color(AppMixTokens.panel())
      .borderRounded(AppRadius.control)
      .boxShadows([
        BoxShadowMix(
          color: AppMixTokens.pressedShadow(),
          offset: const Offset(
            AppElevation.pressedOffset,
            AppElevation.pressedOffset,
          ),
          blurRadius: AppElevation.pressedBlur,
        ),
        BoxShadowMix(
          color: AppMixTokens.raisedShadow(),
          offset: const Offset(
            -AppElevation.pressedOffset,
            -AppElevation.pressedOffset,
          ),
          blurRadius: AppElevation.pressedBlur,
        ),
      ]);
}

class AppTheme {
  static bool _fontLicenseRegistered = false;

  /// Registers bundled interface and canvas-content fonts with Flutter's
  /// licenses page.
  static void registerBundledFontLicenses() {
    if (_fontLicenseRegistered) return;
    _fontLicenseRegistered = true;
    LicenseRegistry.addLicense(() async* {
      const bundledFonts = [
        ('Inter', 'assets/fonts/Inter-OFL.txt'),
        ('Roboto', 'assets/fonts/roboto-OFL.txt'),
        ('Poppins', 'assets/fonts/poppins-OFL.txt'),
        ('Fira Code', 'assets/fonts/firacode-OFL.txt'),
        ('Caveat', 'assets/fonts/caveat-OFL.txt'),
        ('Playfair Display', 'assets/fonts/playfairdisplay-OFL.txt'),
      ];
      for (final (family, assetPath) in bundledFonts) {
        final license = await rootBundle.loadString(assetPath);
        yield LicenseEntryWithLineBreaks([family], license);
      }
    });
  }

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

  static final ThemeData darkTheme = _materialThemeFromShadcn(
    shadcn.ColorSchemes.darkSlate,
  );
  static final ThemeData lightTheme = _materialThemeFromShadcn(
    shadcn.ColorSchemes.lightSlate,
  );
  static final ThemeData blueprintChromeLightTheme = _materialTheme(
    AppTokens.blueprintChromeLight,
    Brightness.dark,
  );
  static final ThemeData blueprintChromeDarkTheme = _materialTheme(
    AppTokens.blueprintChromeDark,
    Brightness.dark,
  );

  static Brightness _defaultBrightnessFor(AppColorTheme palette) =>
      switch (palette) {
        AppColorTheme.dark || AppColorTheme.midnight => Brightness.dark,
        _ => Brightness.light,
      };

  /// Builds the `shadcn_flutter` [shadcn.ThemeData] for [palette] and
  /// [brightness] with configurable [radius] and [scaling].
  static shadcn.ThemeData shadcnThemeFor(
    AppColorTheme palette, {
    required Brightness brightness,
    double radius = 0.5,
    double scaling = 1.0,
  }) => shadcn.ThemeData(
    colorScheme: shadcnColorSchemeFor(palette, brightness),
    radius: radius,
    scaling: scaling,
  );

  /// Builds the Material interop [ThemeData] derived from the resolved
  /// `shadcn_flutter` [shadcn.ColorScheme], with [AppTokens] attached.
  static ThemeData themeForPalette(
    AppColorTheme palette, {
    Brightness? brightness,
    double radius = 0.5,
    double scaling = 1.0,
  }) {
    final resolvedBrightness = brightness ?? _defaultBrightnessFor(palette);
    final scheme = shadcnColorSchemeFor(palette, resolvedBrightness);
    return _materialThemeFromShadcn(scheme, radius: radius, scaling: scaling);
  }

  static ThemeData blueprintChromeTheme(Brightness brightness) =>
      brightness == Brightness.dark
      ? blueprintChromeDarkTheme
      : blueprintChromeLightTheme;

  static ThemeData materialThemeFor(AppTokens tokens) => _materialTheme(
    tokens,
    tokens == AppTokens.dark || tokens.isBlueprintChrome
        ? Brightness.dark
        : Brightness.light,
  );

  static Widget mixScope({
    required Widget child,
    AppTokens tokens = AppTokens.light,
  }) => MixScope.inherit(colors: AppMixTokens.colors(tokens), child: child);

  static ThemeData _materialThemeFromShadcn(
    shadcn.ColorScheme scheme, {
    double radius = 0.5,
    double scaling = 1.0,
  }) {
    final tokens = AppTokens.fromShadcn(
      scheme,
      radius: radius,
      scaling: scaling,
    );
    return _materialTheme(tokens, scheme.brightness, shadcnScheme: scheme);
  }

  static ThemeData _materialTheme(
    AppTokens tokens,
    Brightness brightness, {
    shadcn.ColorScheme? shadcnScheme,
  }) {
    final colorScheme = ColorScheme(
      brightness: brightness,
      primary: shadcnScheme?.primary ?? tokens.accent,
      onPrimary: shadcnScheme?.primaryForeground ?? tokens.accentForeground,
      primaryContainer: shadcnScheme?.accent ?? tokens.accentSoft,
      onPrimaryContainer: shadcnScheme?.accentForeground ?? tokens.text,
      secondary: shadcnScheme?.secondary ?? tokens.accentSoft,
      onSecondary: shadcnScheme?.secondaryForeground ?? tokens.text,
      secondaryContainer: shadcnScheme?.muted ?? tokens.panel,
      onSecondaryContainer: shadcnScheme?.foreground ?? tokens.text,
      tertiary: shadcnScheme?.chart1 ?? tokens.info,
      onTertiary: shadcnScheme?.primaryForeground ?? tokens.accentForeground,
      error: shadcnScheme?.destructive ?? tokens.danger,
      onError: shadcnScheme != null
          ? (shadcnScheme.destructive.computeLuminance() > 0.5
                ? Colors.black
                : Colors.white)
          : tokens.accentForeground,
      errorContainer: (shadcnScheme?.destructive ?? tokens.danger).withValues(
        alpha: 0.16,
      ),
      onErrorContainer: shadcnScheme?.foreground ?? tokens.text,
      surface: shadcnScheme?.background ?? tokens.canvas,
      onSurface: shadcnScheme?.foreground ?? tokens.text,
      surfaceDim: shadcnScheme?.background ?? tokens.canvas,
      surfaceBright: shadcnScheme?.popover ?? tokens.panelElevated,
      surfaceContainerLowest: shadcnScheme?.background ?? tokens.canvas,
      surfaceContainerLow: shadcnScheme?.card ?? tokens.panel,
      surfaceContainer: shadcnScheme?.card ?? tokens.panel,
      surfaceContainerHigh: shadcnScheme?.muted ?? tokens.panelElevated,
      surfaceContainerHighest: shadcnScheme?.popover ?? tokens.panelElevated,
      onSurfaceVariant: shadcnScheme?.mutedForeground ?? tokens.textMuted,
      outline: shadcnScheme?.border ?? tokens.panelBorder,
      outlineVariant: (shadcnScheme?.input ?? tokens.panelBorder).withValues(
        alpha: 0.72,
      ),
      shadow: tokens.raisedShadow,
      scrim: Colors.black.withValues(alpha: AppOpacity.overlay),
      inverseSurface: shadcnScheme?.foreground ?? tokens.text,
      onInverseSurface: shadcnScheme?.background ?? tokens.canvas,
      inversePrimary: shadcnScheme?.primary ?? tokens.accent,
      surfaceTint: shadcnScheme?.primary ?? tokens.accent,
    );
    final baseTextTheme = brightness == Brightness.dark
        ? Typography.material2021().white
        : Typography.material2021().black;
    final textTheme = baseTextTheme
        .apply(
          fontFamily: AppTypography.primaryFamily,
          fontFamilyFallback: AppTypography.primaryFallback,
          bodyColor: tokens.text,
          displayColor: tokens.text,
        )
        .copyWith(
          headlineMedium: baseTextTheme.headlineMedium?.copyWith(
            fontFamily: AppTypography.primaryFamily,
            fontFamilyFallback: AppTypography.primaryFallback,
            fontSize: AppTypography.displaySize,
            fontWeight: FontWeight.w500,
            letterSpacing: AppTypography.displayTracking,
            height: AppTypography.headingLineHeight,
            color: tokens.text,
          ),
          headlineSmall: baseTextTheme.headlineSmall?.copyWith(
            fontFamily: AppTypography.primaryFamily,
            fontFamilyFallback: AppTypography.primaryFallback,
            fontSize: AppTypography.headingSize,
            fontWeight: FontWeight.w500,
            letterSpacing: AppTypography.headingTracking,
            height: AppTypography.headingLineHeight,
            color: tokens.text,
          ),
          titleLarge: baseTextTheme.titleLarge?.copyWith(
            fontFamily: AppTypography.primaryFamily,
            fontFamilyFallback: AppTypography.primaryFallback,
            fontSize: AppTypography.sectionHeadingSize,
            fontWeight: FontWeight.w600,
            letterSpacing: AppTypography.sectionHeadingTracking,
            height: AppTypography.sectionHeadingLineHeight,
            color: tokens.text,
          ),
          titleMedium: baseTextTheme.titleMedium?.copyWith(
            fontFamily: AppTypography.primaryFamily,
            fontFamilyFallback: AppTypography.primaryFallback,
            fontSize: AppTypography.sectionSize,
            fontWeight: FontWeight.w600,
            letterSpacing: AppTypography.titleTracking,
            height: AppTypography.sectionLineHeight,
            color: tokens.text,
          ),
          titleSmall: baseTextTheme.titleSmall?.copyWith(
            fontFamily: AppTypography.primaryFamily,
            fontFamilyFallback: AppTypography.primaryFallback,
            fontSize: AppTypography.controlLabelSize,
            fontWeight: FontWeight.w500,
            letterSpacing: AppTypography.controlLabelTracking,
            height: AppTypography.sectionLineHeight,
            color: tokens.text,
          ),
          bodyLarge: baseTextTheme.bodyLarge?.copyWith(
            fontFamily: AppTypography.primaryFamily,
            fontFamilyFallback: AppTypography.primaryFallback,
            fontSize: AppTypography.sectionSize,
            fontWeight: FontWeight.w400,
            letterSpacing: AppTypography.bodyLargeTracking,
            height: AppTypography.bodyLargeLineHeight,
            color: tokens.text,
          ),
          bodyMedium: baseTextTheme.bodyMedium?.copyWith(
            fontFamily: AppTypography.primaryFamily,
            fontFamilyFallback: AppTypography.primaryFallback,
            fontSize: AppTypography.bodySize,
            fontWeight: FontWeight.w400,
            letterSpacing: AppTypography.bodyTracking,
            height: AppTypography.bodyLineHeight,
            color: tokens.text,
          ),
          bodySmall: baseTextTheme.bodySmall?.copyWith(
            fontFamily: AppTypography.primaryFamily,
            fontFamilyFallback: AppTypography.primaryFallback,
            fontSize: AppTypography.bodySmallSize,
            fontWeight: FontWeight.w400,
            letterSpacing: AppTypography.bodySmallTracking,
            height: AppTypography.bodySmallLineHeight,
            color: tokens.text,
          ),
          labelLarge: baseTextTheme.labelLarge?.copyWith(
            fontFamily: AppTypography.primaryFamily,
            fontFamilyFallback: AppTypography.primaryFallback,
            fontSize: AppTypography.controlLabelSize,
            fontWeight: FontWeight.w500,
            letterSpacing: AppTypography.actionLabelTracking,
            color: tokens.text,
          ),
          labelMedium: baseTextTheme.labelMedium?.copyWith(
            fontFamily: AppTypography.primaryFamily,
            fontFamilyFallback: AppTypography.primaryFallback,
            fontSize: AppTypography.labelSize,
            fontWeight: FontWeight.w500,
            letterSpacing: AppTypography.labelTracking,
            color: tokens.text,
          ),
          labelSmall: baseTextTheme.labelSmall?.copyWith(
            fontFamily: AppTypography.primaryFamily,
            fontFamilyFallback: AppTypography.primaryFallback,
            fontSize: AppTypography.metadataSize,
            fontWeight: FontWeight.w500,
            letterSpacing: AppTypography.metadataTracking,
            color: tokens.text,
          ),
        );
    final controlShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.control),
    );
    final compactButtonStyle = ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(
        Size(0, AppControlSize.regular),
      ),
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.xs,
        ),
      ),
      shape: WidgetStatePropertyAll(controlShape),
      tapTargetSize: MaterialTapTargetSize.padded,
    );
    return ThemeData(
      useMaterial3: true,
      splashFactory: NoSplash.splashFactory,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: tokens.canvas,
      cardColor: tokens.panelElevated,
      dividerColor: tokens.panelBorder,
      textTheme: textTheme,
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: tokens.accent,
        selectionColor: tokens.textSelectionHighlight,
        selectionHandleColor: tokens.accent,
      ),
      extensions: [tokens],
      iconTheme: IconThemeData(
        color: tokens.textMuted,
        size: AppIconSize.regular,
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: AppPageTransitionsBuilder(),
          TargetPlatform.iOS: AppPageTransitionsBuilder(),
          TargetPlatform.linux: AppPageTransitionsBuilder(),
          TargetPlatform.macOS: AppPageTransitionsBuilder(),
          TargetPlatform.windows: AppPageTransitionsBuilder(),
          TargetPlatform.fuchsia: AppPageTransitionsBuilder(),
        },
      ),
      dividerTheme: DividerThemeData(
        color: tokens.panelBorder,
        thickness: AppBorder.thin,
        space: AppSpacing.md,
      ),
      scrollbarTheme: ScrollbarThemeData(
        thickness: const WidgetStatePropertyAll(4),
        radius: const Radius.circular(AppRadius.pill),
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.dragged) ||
              states.contains(WidgetState.hovered)) {
            return tokens.textMuted.withValues(alpha: 0.45);
          }
          return tokens.textMuted.withValues(alpha: 0.22);
        }),
        trackColor: const WidgetStatePropertyAll(Colors.transparent),
        trackBorderColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      checkboxTheme: CheckboxThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
        side: BorderSide(color: tokens.panelBorder, width: 1.4),
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return tokens.accent;
          return Colors.transparent;
        }),
        checkColor: WidgetStatePropertyAll(tokens.accentForeground),
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return tokens.accent;
          return tokens.textMuted;
        }),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: tokens.panel,
        selectedColor: tokens.accentSoft,
        side: BorderSide(color: tokens.panelBorder, width: AppBorder.thin),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
        labelStyle: textTheme.labelSmall?.copyWith(
          color: tokens.text,
          fontWeight: FontWeight.w500,
        ),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm,
          vertical: AppSpacing.xxs,
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: tokens.panelElevated,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        showDragHandle: true,
        dragHandleColor: tokens.panelBorder,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppRadius.dialog),
          ),
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: tokens.accent,
        linearTrackColor: tokens.panelBorder,
        circularTrackColor: tokens.panelBorder,
        linearMinHeight: AppProgressIndicator.linearHeight,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: tokens.panelElevated,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.dialog),
          side: BorderSide(color: tokens.panelBorder, width: AppBorder.thin),
        ),
      ),
      cardTheme: CardThemeData(
        color: tokens.panelElevated,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.panel),
          side: BorderSide(color: tokens.panelBorder, width: AppBorder.thin),
        ),
      ),
      listTileTheme: ListTileThemeData(
        dense: true,
        minVerticalPadding: AppSpacing.xxs + 1,
        horizontalTitleGap: AppSpacing.sm,
        minLeadingWidth: AppControlSize.compact,
        contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
        iconColor: tokens.textMuted,
        textColor: tokens.text,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(style: compactButtonStyle),
      filledButtonTheme: FilledButtonThemeData(style: compactButtonStyle),
      outlinedButtonTheme: OutlinedButtonThemeData(style: compactButtonStyle),
      textButtonTheme: TextButtonThemeData(style: compactButtonStyle),
      iconButtonTheme: IconButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll(
            Size(AppControlSize.compact, AppControlSize.compact),
          ),
          padding: const WidgetStatePropertyAll(EdgeInsets.all(AppSpacing.xs)),
          shape: WidgetStatePropertyAll(controlShape),
          tapTargetSize: MaterialTapTargetSize.padded,
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: tokens.panelElevated,
        elevation: tokens.isBlueprintChrome ? 0 : 2,
        shadowColor: tokens.isBlueprintChrome
            ? Colors.transparent
            : tokens.raisedShadow,
        surfaceTintColor: Colors.transparent,
        menuPadding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
        position: PopupMenuPosition.under,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.panel),
          side: BorderSide(color: tokens.panelBorder, width: AppBorder.thin),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final foreground = states.contains(WidgetState.disabled)
              ? tokens.textMuted.withValues(alpha: AppOpacity.disabled)
              : tokens.text;
          return textTheme.bodyMedium?.copyWith(
            color: foreground,
            fontWeight: FontWeight.w500,
          );
        }),
      ),
      menuTheme: MenuThemeData(
        style: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(tokens.panelElevated),
          shadowColor: WidgetStatePropertyAll(
            tokens.isBlueprintChrome ? Colors.transparent : tokens.raisedShadow,
          ),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          elevation: WidgetStatePropertyAll(tokens.isBlueprintChrome ? 0 : 2),
          padding: const WidgetStatePropertyAll(EdgeInsets.all(AppSpacing.xs)),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.panel),
            ),
          ),
          side: WidgetStatePropertyAll(
            BorderSide(color: tokens.panelBorder, width: AppBorder.thin),
          ),
        ),
      ),
      menuButtonTheme: MenuButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll(
            Size(0, AppControlSize.regular),
          ),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: AppSpacing.sm),
          ),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.control),
            ),
          ),
          textStyle: WidgetStatePropertyAll(
            textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w500),
          ),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.disabled)) {
              return tokens.textMuted.withValues(alpha: AppOpacity.disabled);
            }
            return tokens.text;
          }),
          iconColor: WidgetStatePropertyAll(tokens.textMuted),
          overlayColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.pressed)) {
              return tokens.pressedShadow.withValues(alpha: AppOpacity.focus);
            }
            if (states.contains(WidgetState.hovered) ||
                states.contains(WidgetState.focused)) {
              return tokens.accent.withValues(alpha: AppOpacity.hover);
            }
            return Colors.transparent;
          }),
        ),
      ),
      dropdownMenuTheme: DropdownMenuThemeData(
        textStyle: textTheme.bodyMedium,
        menuStyle: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(tokens.panelElevated),
          shadowColor: WidgetStatePropertyAll(tokens.raisedShadow),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          elevation: const WidgetStatePropertyAll(2),
          padding: const WidgetStatePropertyAll(EdgeInsets.all(AppSpacing.xs)),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.panel),
            ),
          ),
          side: WidgetStatePropertyAll(
            BorderSide(color: tokens.panelBorder, width: AppBorder.thin),
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: tokens.panelElevated,
        contentTextStyle: TextStyle(color: tokens.text),
        behavior: SnackBarBehavior.floating,
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: tokens.panelElevated,
          borderRadius: BorderRadius.circular(AppRadius.control),
          border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
          boxShadow: [
            BoxShadow(
              color: tokens.raisedShadow,
              offset: const Offset(0, AppElevation.panelOffset),
              blurRadius: AppElevation.panelBlur,
            ),
          ],
        ),
        textStyle: textTheme.labelSmall?.copyWith(
          color: tokens.text,
          fontSize: AppTypography.compactMetadataSize,
          fontWeight: FontWeight.w500,
        ),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm,
          vertical: AppSpacing.xs,
        ),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: tokens.accent,
        inactiveTrackColor: tokens.panelBorder,
        thumbColor: tokens.panelElevated,
        overlayColor: tokens.selection.withValues(alpha: 0.14),
        trackHeight: 4,
        thumbShape: const RoundSliderThumbShape(
          enabledThumbRadius: 7,
          elevation: 2,
          pressedElevation: 4,
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? (tokens.isBlueprintChrome
                    ? tokens.blueprintInk
                    : tokens.accentForeground)
              : tokens.textMuted,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? (tokens.isBlueprintChrome
                    ? tokens.selection.withValues(alpha: 0.75)
                    : tokens.accent)
              : (tokens.isBlueprintChrome ? tokens.panel : tokens.panelBorder),
        ),
        trackOutlineColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? Colors.transparent
              : tokens.panelBorder,
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: tokens.canvas,
        foregroundColor: tokens.text,
        elevation: 0,
        toolbarHeight: AppControlSize.minimumHitTarget,
        titleTextStyle: textTheme.titleMedium?.copyWith(
          color: tokens.text,
          fontSize: AppTypography.sectionHeadingSize,
          fontWeight: FontWeight.w600,
          letterSpacing: AppTypography.sectionHeadingTracking,
        ),
        iconTheme: IconThemeData(color: tokens.text, size: AppIconSize.regular),
        actionsIconTheme: IconThemeData(
          color: tokens.text,
          size: AppIconSize.regular,
        ),
        systemOverlayStyle: brightness == Brightness.dark
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: tokens.panel,
        hoverColor: tokens.isBlueprintChrome
            ? tokens.accentSoft
            : brightness == Brightness.dark
            ? const Color(0xFF26262C)
            : const Color(0xFFF1F1EF),
        focusColor: tokens.isBlueprintChrome ? tokens.accentSoft : null,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        constraints: const BoxConstraints(minHeight: AppControlSize.input),
        prefixIconConstraints: const BoxConstraints(
          minWidth: AppControlSize.input,
          minHeight: AppControlSize.input,
        ),
        suffixIconConstraints: const BoxConstraints(
          minWidth: AppControlSize.input,
          minHeight: AppControlSize.input,
        ),
        hintStyle: TextStyle(
          color: tokens.textMuted.withValues(alpha: 0.78),
          fontWeight: FontWeight.w400,
        ),
        labelStyle: TextStyle(
          color: tokens.textMuted,
          fontSize: AppTypography.metadataSize,
          fontWeight: FontWeight.w500,
        ),
        floatingLabelStyle: TextStyle(
          color: tokens.isBlueprintChrome ? tokens.selection : tokens.text,
          fontSize: AppTypography.metadataSize,
          fontWeight: FontWeight.w600,
        ),
        helperStyle: TextStyle(
          color: tokens.textMuted,
          fontSize: AppTypography.compactMetadataSize,
          fontWeight: FontWeight.w400,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(tokens.controlRadius),
          borderSide: BorderSide(
            color: tokens.panelBorder,
            width: AppBorder.thin,
          ),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(tokens.controlRadius),
          borderSide: BorderSide(
            color: tokens.panelBorder,
            width: AppBorder.thin,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(tokens.controlRadius),
          borderSide: BorderSide(
            color: tokens.selection,
            width: AppBorder.focus,
          ),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(tokens.controlRadius),
          borderSide: BorderSide(color: tokens.danger, width: AppBorder.thin),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(tokens.controlRadius),
          borderSide: BorderSide(color: tokens.danger, width: AppBorder.focus),
        ),
      ),
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.padded,
    );
  }
}

extension AppThemeMaterialTokens on ThemeData {
  AppTokens get appTokens {
    final tokens = extension<AppTokens>();
    assert(tokens != null, 'AppTokens missing. Use an AppTheme ThemeData.');
    return tokens!;
  }
}

class AppThemeScope extends StatelessWidget {
  final ThemeData data;
  final Widget child;

  const AppThemeScope({required this.data, required this.child, super.key});

  @override
  Widget build(BuildContext context) => Theme(
    data: data,
    child: MixScope.inherit(
      colors: AppMixTokens.colors(data.appTokens),
      child: child,
    ),
  );
}
