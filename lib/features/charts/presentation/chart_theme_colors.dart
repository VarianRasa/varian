import 'package:flutter/material.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:varian/app/theme.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/painters/grid_painter.dart';

const List<Color> legacyDefaultChartColors = [
  Color(0xFFF97316),
  Color(0xFF38BDF8),
  Color(0xFF10B981),
  Color(0xFFA78BFA),
  Color(0xFFF43F5E),
  Color(0xFFEAB308),
];

const Color legacyDefaultSeriesColor = Color(0xFFF97316);

String chartTypeLabel(ChartType chartType) => switch (chartType) {
  ChartType.line => 'Line',
  ChartType.bar => 'Bar / Column',
  ChartType.pie => 'Pie',
  ChartType.doughnut => 'Doughnut',
  ChartType.scatter => 'Scatter',
  ChartType.radar => 'Radar',
};

String chartTypeShortLabel(ChartType chartType) => switch (chartType) {
  ChartType.line => 'Line',
  ChartType.bar => 'Bar',
  ChartType.pie => 'Pie',
  ChartType.doughnut => 'Doughnut',
  ChartType.scatter => 'Scatter',
  ChartType.radar => 'Radar',
};

IconData chartTypeIcon(ChartType chartType) => switch (chartType) {
  ChartType.line => LucideIcons.chartLine,
  ChartType.bar => LucideIcons.chartColumn,
  ChartType.pie => LucideIcons.chartPie,
  ChartType.doughnut => LucideIcons.chartPie,
  ChartType.scatter => LucideIcons.chartColumn,
  ChartType.radar => LucideIcons.crosshair,
};

/// Resolves 6 harmonious chart colors from the active `shadcn_flutter`
/// [shadcn.ColorScheme] (or [AppTokens] fallback).
List<Color> chartPaletteForContext(BuildContext context) {
  final hasShadcnTheme =
      context.dependOnInheritedWidgetOfExactType<shadcn.Theme>() != null;
  if (hasShadcnTheme) {
    final scheme = shadcn.Theme.of(context).colorScheme;
    return [
      scheme.chart1,
      scheme.chart2,
      scheme.chart3,
      scheme.chart4,
      scheme.chart5,
      scheme.primary,
    ];
  }
  return chartPaletteForTokens(context.appTokens);
}

List<Color> chartPaletteForTokens(AppTokens tokens) => [
  tokens.info,
  tokens.success,
  tokens.warning,
  tokens.accent == tokens.text ? tokens.danger : tokens.accent,
  Color.lerp(tokens.info, tokens.danger, 0.5) ?? tokens.info,
  Color.lerp(tokens.success, tokens.info, 0.5) ?? tokens.success,
];

List<Color> chartPaletteForRenderTokens(CanvasRenderTokens tokens) {
  final primary = tokens.semanticInfo;
  final secondary = tokens.success == tokens.text
      ? const Color(0xFF10B981)
      : tokens.success;
  final tertiary = tokens.warning == tokens.textMuted
      ? const Color(0xFFF59E0B)
      : tokens.warning;
  final quaternary = tokens.accent == tokens.text ? primary : tokens.accent;
  final quinary = tokens.danger == tokens.text
      ? const Color(0xFFF43F5E)
      : tokens.danger;
  return [
    primary,
    secondary,
    tertiary,
    quaternary,
    quinary,
    Color.lerp(primary, secondary, 0.5) ?? primary,
  ];
}

bool _isLegacyPalette(List<Color> colors) {
  if (colors.isEmpty) return true;
  if (colors.length == legacyDefaultChartColors.length) {
    var allDefault = true;
    for (var i = 0; i < colors.length; i++) {
      if (colors[i].toARGB32() != legacyDefaultChartColors[i].toARGB32()) {
        allDefault = false;
        break;
      }
    }
    if (allDefault) return true;
  }
  if (colors.length == CanvasBlueprintDefaults.chartPalette.length) {
    var allBlueprint = true;
    for (var i = 0; i < colors.length; i++) {
      if (colors[i].toARGB32() !=
          CanvasBlueprintDefaults.chartPalette[i].toARGB32()) {
        allBlueprint = false;
        break;
      }
    }
    if (allBlueprint) return true;
  }
  return false;
}

Color resolveChartSeriesColor(
  ChartPayload payload,
  int seriesIndex,
  List<Color> themePalette,
) {
  final series = seriesIndex < payload.series.length
      ? payload.series[seriesIndex]
      : null;
  if (series != null &&
      series.color.toARGB32() != legacyDefaultSeriesColor.toARGB32() &&
      !CanvasBlueprintDefaults.chartPalette.any(
        (c) => c.toARGB32() == series.color.toARGB32(),
      )) {
    return series.color;
  }
  final palette = resolveChartSlicePalette(payload, themePalette);
  return palette[seriesIndex % palette.length];
}

List<Color> resolveChartSlicePalette(
  ChartPayload payload,
  List<Color> themePalette,
) {
  if (_isLegacyPalette(payload.colors)) {
    return themePalette;
  }
  return payload.colors;
}
