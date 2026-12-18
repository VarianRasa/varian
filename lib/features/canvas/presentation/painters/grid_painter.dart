import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/domain/models/viewport.dart' as canvas_model;
import 'package:varian/features/canvas/domain/canvas_precision.dart';

@immutable
class CanvasRenderTokens {
  final Color canvas;
  final Color canvasGrid;
  final Color surfaceTextureHighlight;
  final Color surfaceTextureShade;
  final Color panelElevated;
  final Color canvasCardBackground;
  final Color cardSurface;
  final Color cardMutedSurface;
  final Color panelBorder;
  final Color selection;
  final Color handle;
  final Color accent;
  final Color primaryFill;
  final Color primaryForeground;
  final Color success;
  final Color warning;
  final Color info;
  final Color semanticInfo;
  final Color danger;
  final Color text;
  final Color textMuted;
  final double panelRadius;
  final double controlRadius;

  const CanvasRenderTokens({
    required this.canvas,
    required this.canvasGrid,
    required this.surfaceTextureHighlight,
    required this.surfaceTextureShade,
    required this.panelElevated,
    required this.canvasCardBackground,
    Color? cardSurface,
    Color? cardMutedSurface,
    required this.panelBorder,
    required this.selection,
    required this.handle,
    required this.accent,
    Color? primaryFill,
    Color? primaryForeground,
    required this.success,
    required this.warning,
    required this.info,
    Color? semanticInfo,
    required this.danger,
    required this.text,
    required this.textMuted,
    this.panelRadius = 12.0,
    this.controlRadius = 8.0,
  }) : cardSurface = cardSurface ?? canvasCardBackground,
       cardMutedSurface = cardMutedSurface ?? panelElevated,
       primaryFill = primaryFill ?? accent,
       primaryForeground = primaryForeground ?? panelElevated,
       semanticInfo = semanticInfo ?? info;

  static const light = CanvasRenderTokens(
    canvas: Color(0xFFF5F5F5),
    canvasGrid: Color(0xFFD4D4D4),
    surfaceTextureHighlight: AppTokens.paperTextureHighlight,
    surfaceTextureShade: AppTokens.paperTextureShade,
    panelElevated: Color(0xFFFFFFFF),
    canvasCardBackground: Color(0xFFFFFFFF),
    cardSurface: Color(0xFFFFFFFF),
    cardMutedSurface: Color(0xFFF1F5F9),
    panelBorder: Color(0xFFE5E5E5),
    selection: Color(0xFF525252),
    handle: Color(0xFFFFFFFF),
    accent: Color(0xFF171717),
    primaryFill: Color(0xFF0F172A),
    primaryForeground: Color(0xFFF8FAFC),
    success: Color(0xFF404040),
    warning: Color(0xFF737373),
    info: Color(0xFF525252),
    semanticInfo: Color(0xFF2563EB),
    danger: Color(0xFF262626),
    text: Color(0xFF171717),
    textMuted: Color(0xFF737373),
    panelRadius: 12.0,
    controlRadius: 8.0,
  );

  static const dark = CanvasRenderTokens(
    canvas: Color(0xFF0A0A0A),
    canvasGrid: Color(0xFF333333),
    surfaceTextureHighlight: AppTokens.paperTextureHighlight,
    surfaceTextureShade: AppTokens.paperTextureShade,
    panelElevated: Color(0xFF262626),
    canvasCardBackground: CanvasBlueprintDefaults.cardBackground,
    cardSurface: Color(0xFF0F172A),
    cardMutedSurface: Color(0xFF1E293B),
    panelBorder: Color(0xFF404040),
    selection: Color(0xFFE5E5E5),
    handle: Color(0xFF171717),
    accent: Color(0xFFE5E5E5),
    primaryFill: Color(0xFFF8FAFC),
    primaryForeground: Color(0xFF0F172A),
    success: Color(0xFFD4D4D4),
    warning: Color(0xFFA1A1A1),
    info: Color(0xFFBDBDBD),
    semanticInfo: Color(0xFF3B82F6),
    danger: Color(0xFFF5F5F5),
    text: Color(0xFFFAFAFA),
    textMuted: Color(0xFFA1A1A1),
    panelRadius: 12.0,
    controlRadius: 8.0,
  );

  @override
  bool operator ==(Object other) =>
      other is CanvasRenderTokens &&
      other.canvas == canvas &&
      other.canvasGrid == canvasGrid &&
      other.surfaceTextureHighlight == surfaceTextureHighlight &&
      other.surfaceTextureShade == surfaceTextureShade &&
      other.panelElevated == panelElevated &&
      other.canvasCardBackground == canvasCardBackground &&
      other.cardSurface == cardSurface &&
      other.cardMutedSurface == cardMutedSurface &&
      other.panelBorder == panelBorder &&
      other.selection == selection &&
      other.handle == handle &&
      other.accent == accent &&
      other.primaryFill == primaryFill &&
      other.primaryForeground == primaryForeground &&
      other.success == success &&
      other.warning == warning &&
      other.info == info &&
      other.semanticInfo == semanticInfo &&
      other.danger == danger &&
      other.text == text &&
      other.textMuted == textMuted &&
      other.panelRadius == panelRadius &&
      other.controlRadius == controlRadius;

  @override
  int get hashCode => Object.hashAll([
    canvas,
    canvasGrid,
    surfaceTextureHighlight,
    surfaceTextureShade,
    panelElevated,
    canvasCardBackground,
    cardSurface,
    cardMutedSurface,
    panelBorder,
    selection,
    handle,
    accent,
    primaryFill,
    primaryForeground,
    success,
    warning,
    info,
    semanticInfo,
    danger,
    text,
    textMuted,
    panelRadius,
    controlRadius,
  ]);

  static CanvasRenderTokens fromAppTokens(AppTokens tokens) =>
      CanvasRenderTokens(
        canvas: tokens.blueprintCanvas,
        surfaceTextureHighlight: tokens.surfaceTextureHighlight,
        surfaceTextureShade: tokens.surfaceTextureShade,
        panelElevated: tokens.panelElevated,
        canvasCardBackground: CanvasObjectDefaults.forTokens(
          tokens,
        ).cardBackground,
        cardSurface: tokens.panel,
        cardMutedSurface: tokens.accentSoft,
        panelBorder: tokens.panelBorder,
        canvasGrid: tokens.blueprintGrid,
        selection: tokens.blueprintInk,
        handle: tokens.panelElevated,
        accent: tokens.blueprintHighlight,
        primaryFill: tokens.accent,
        primaryForeground: tokens.accentForeground,
        success: tokens.success,
        warning: tokens.warning,
        info: tokens.blueprintHighlight,
        semanticInfo: tokens.info,
        danger: tokens.danger,
        text: tokens.blueprintInk,
        textMuted: tokens.blueprintInkMuted,
        panelRadius: tokens.panelRadius,
        controlRadius: tokens.controlRadius,
      );

  // AppTheme remains the compatibility source for legacy painter callers.
}

class GridPainter extends CustomPainter {
  final double panX;
  final double panY;
  final double zoom;
  final bool isDark;
  final CanvasRenderTokens? tokens;
  final bool gridVisible;
  final CanvasGridPreset gridPreset;
  final double gridSpacing;
  final int gridSubdivisions;
  final bool paintBackground;

  GridPainter({
    required this.panX,
    required this.panY,
    required this.zoom,
    this.isDark = true,
    this.tokens,
    this.gridVisible = true,
    this.gridPreset = CanvasGridPreset.square,
    this.gridSpacing = CanvasPrecisionState.defaultGridSpacing,
    this.gridSubdivisions = 4,
    this.paintBackground = true,
  });

  Color _resolveGridColor(CanvasRenderTokens palette, bool darkSurface) {
    final opaqueCanvas = palette.canvas.withValues(alpha: 1.0);
    final blendedConfigured = Color.alphaBlend(
      palette.canvasGrid,
      opaqueCanvas,
    );
    final configuredContrast = wcagContrastRatio(
      blendedConfigured,
      opaqueCanvas,
    );
    final highContrastGrid =
        darkSurface && palette.canvasGrid.computeLuminance() > 0.7;
    if (highContrastGrid) {
      return palette.canvasGrid.withValues(alpha: 0.30);
    }
    if (configuredContrast < 1.45) {
      // Neutral shadcn_flutter themes map blueprintGrid to scheme.border,
      // which falls near ~1.16:1–1.22:1 once attenuated. Derive a quiet
      // drafting ink from palette.text so the grid reads reliably.
      return palette.text.withValues(alpha: darkSurface ? 0.22 : 0.16);
    }
    return palette.canvasGrid.withValues(alpha: darkSurface ? 0.68 : 0.80);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final palette =
        tokens ?? (isDark ? CanvasRenderTokens.dark : CanvasRenderTokens.light);
    if (paintBackground) {
      canvas.drawRect(Offset.zero & size, Paint()..color = palette.canvas);
    }

    final darkSurface = tokens == null
        ? isDark
        : palette.canvas.computeLuminance() < 0.5;
    final highContrastGrid =
        darkSurface && palette.canvasGrid.computeLuminance() > 0.7;

    if (size.width <= 0 || size.height <= 0) return;

    // Native canvas pixel grid: invisible at 100% zoom, reveals smoothly from
    // 800% to 25600% regardless of whether a visual reference overlay is on.
    if (zoom >= CanvasPrecisionState.pixelGridMinZoom &&
        gridPreset != CanvasGridPreset.none) {
      final baseOpacity = CanvasPrecisionMath.pixelGridOpacity(
        zoom,
        isDark: darkSurface,
      );
      if (baseOpacity > 0) {
        final opacity = highContrastGrid ? baseOpacity * 0.36 : baseOpacity;
        final pixelPaint = Paint()
          ..color = palette.canvasGrid.withValues(alpha: opacity)
          ..strokeWidth = 0.75;
        final firstCol = (-panX / zoom).floor();
        final lastCol = ((size.width - panX) / zoom).ceil();
        final firstRow = (-panY / zoom).floor();
        final lastRow = ((size.height - panY) / zoom).ceil();
        final colCount = (lastCol - firstCol + 1).clamp(0, 2000);
        final rowCount = (lastRow - firstRow + 1).clamp(0, 2000);
        final segments = Float32List((colCount + rowCount) * 4);
        var idx = 0;
        for (var i = 0; i < colCount; i++) {
          final x = (firstCol + i) * zoom + panX;
          if (x < 0 || x >= size.width) continue;
          segments[idx++] = x;
          segments[idx++] = 0;
          segments[idx++] = x;
          segments[idx++] = size.height;
        }
        for (var i = 0; i < rowCount; i++) {
          final y = (firstRow + i) * zoom + panY;
          if (y < 0 || y >= size.height) continue;
          segments[idx++] = 0;
          segments[idx++] = y;
          segments[idx++] = size.width;
          segments[idx++] = y;
        }
        if (idx > 0) {
          canvas.drawRawPoints(
            ui.PointMode.lines,
            Float32List.sublistView(segments, 0, idx),
            pixelPaint,
          );
        }
      }
    }

    if (!gridVisible ||
        gridPreset == CanvasGridPreset.none ||
        gridPreset == CanvasGridPreset.pixel) {
      return;
    }

    final double baseSpacing = CanvasPrecisionMath.adaptiveScreenGridSpacing(
      preset: gridPreset,
      gridSpacing: gridSpacing,
      zoom: zoom,
    );
    if (baseSpacing <= 0) return;

    final Color gridColor = _resolveGridColor(palette, darkSurface);
    final double startX = panX % baseSpacing;
    final double startY = panY % baseSpacing;

    if (gridPreset == CanvasGridPreset.dots) {
      final dotDiameter = (2.0 * zoom.clamp(0.85, 1.4)).toDouble();
      final dotPaint = Paint()
        ..color = gridColor.withValues(
          alpha: (gridColor.a * 1.35).clamp(0.0, 1.0),
        )
        ..strokeCap = StrokeCap.round
        ..strokeWidth = dotDiameter;
      if (startX >= size.width || startY >= size.height) return;
      final cols = ((size.width - startX) / baseSpacing).floor() + 1;
      final rows = ((size.height - startY) / baseSpacing).floor() + 1;
      final points = Float32List(cols * rows * 2);
      var offset = 0;
      for (var col = 0; col < cols; col++) {
        final x = startX + col * baseSpacing;
        for (var row = 0; row < rows; row++) {
          points[offset++] = x;
          points[offset++] = startY + row * baseSpacing;
        }
      }
      canvas.drawRawPoints(ui.PointMode.points, points, dotPaint);
    } else if (gridPreset == CanvasGridPreset.crosshair) {
      if (startX >= size.width || startY >= size.height) return;
      final arm = (3.5 * zoom.clamp(0.8, 1.35)).toDouble();
      final crossPaint = Paint()
        ..color = gridColor.withValues(
          alpha: (gridColor.a * 1.2).clamp(0.0, 1.0),
        )
        ..strokeWidth = (1.0 * zoom.clamp(0.8, 1.2)).toDouble();
      final cols = ((size.width - startX) / baseSpacing).floor() + 1;
      final rows = ((size.height - startY) / baseSpacing).floor() + 1;
      final segments = Float32List(cols * rows * 8);
      var offset = 0;
      for (var col = 0; col < cols; col++) {
        final x = startX + col * baseSpacing;
        for (var row = 0; row < rows; row++) {
          final y = startY + row * baseSpacing;
          segments[offset++] = x - arm;
          segments[offset++] = y;
          segments[offset++] = x + arm;
          segments[offset++] = y;
          segments[offset++] = x;
          segments[offset++] = y - arm;
          segments[offset++] = x;
          segments[offset++] = y + arm;
        }
      }
      canvas.drawRawPoints(ui.PointMode.lines, segments, crossPaint);
    } else if (gridPreset == CanvasGridPreset.lines) {
      final linePaint = Paint()
        ..color = gridColor
        ..strokeWidth = (0.95 * zoom.clamp(0.8, 1.25)).toDouble();
      final firstRow = (-panY / baseSpacing).floor();
      final lastRow = ((size.height - panY) / baseSpacing).ceil();
      final rowCount = (lastRow - firstRow + 1).clamp(0, 2000);
      final segments = Float32List(rowCount * 4);
      var idx = 0;
      for (var i = 0; i < rowCount; i++) {
        final y = (firstRow + i) * baseSpacing + panY;
        if (y < 0 || y >= size.height) continue;
        segments[idx++] = 0;
        segments[idx++] = y;
        segments[idx++] = size.width;
        segments[idx++] = y;
      }
      if (idx > 0) {
        canvas.drawRawPoints(
          ui.PointMode.lines,
          Float32List.sublistView(segments, 0, idx),
          linePaint,
        );
      }
    } else if (gridPreset == CanvasGridPreset.isometric) {
      final diagonalPaint = Paint()
        ..color = gridColor.withValues(
          alpha: (gridColor.a * 0.88).clamp(0.0, 1.0),
        )
        ..strokeWidth = (0.9 * zoom.clamp(0.75, 1.25)).toDouble();
      final span = size.width + size.height * 2 + baseSpacing * 2;
      final lineCount = (span / baseSpacing).ceil().clamp(0, 1500) * 2;
      final segments = Float32List(lineCount * 4 + 16);
      var idx = 0;
      final isoShift = (panX - panY) % baseSpacing;
      for (
        double x = isoShift - size.height - baseSpacing;
        x < size.width + size.height + baseSpacing &&
            idx + 4 <= segments.length;
        x += baseSpacing
      ) {
        segments[idx++] = x;
        segments[idx++] = 0;
        segments[idx++] = x + size.height;
        segments[idx++] = size.height;
      }
      final reverseShift = (panX + panY) % baseSpacing;
      for (
        double x = reverseShift - size.height - baseSpacing;
        x < size.width + size.height + baseSpacing &&
            idx + 4 <= segments.length;
        x += baseSpacing
      ) {
        segments[idx++] = x;
        segments[idx++] = size.height;
        segments[idx++] = x + size.height;
        segments[idx++] = 0;
      }
      if (idx > 0) {
        canvas.drawRawPoints(
          ui.PointMode.lines,
          Float32List.sublistView(segments, 0, idx),
          diagonalPaint,
        );
      }
    } else {
      final subdivisions = gridPreset == CanvasGridPreset.majorMinor
          ? gridSubdivisions.clamp(1, 16)
          : 1;
      final majorPaint = Paint()
        ..color = gridPreset == CanvasGridPreset.majorMinor
            ? gridColor.withValues(alpha: (gridColor.a * 1.2).clamp(0.0, 1.0))
            : gridColor
        ..strokeWidth =
            (gridPreset == CanvasGridPreset.majorMinor ? 1.05 : 0.9) *
            zoom.clamp(0.8, 1.25);
      final minorPaint = Paint()
        ..color = gridColor.withValues(alpha: gridColor.a * 0.48)
        ..strokeWidth = (0.65 * zoom.clamp(0.8, 1.25)).toDouble();
      final firstCol = (-panX / baseSpacing).floor();
      final lastCol = ((size.width - panX) / baseSpacing).ceil();
      final firstRow = (-panY / baseSpacing).floor();
      final lastRow = ((size.height - panY) / baseSpacing).ceil();
      final colCount = (lastCol - firstCol + 1).clamp(0, 2000);
      final rowCount = (lastRow - firstRow + 1).clamp(0, 2000);
      final majorSegs = Float32List((colCount + rowCount) * 4);
      final minorSegs = Float32List((colCount + rowCount) * 4);
      var majorIdx = 0;
      var minorIdx = 0;
      for (var i = 0; i < colCount; i++) {
        final col = firstCol + i;
        final x = col * baseSpacing + panX;
        if (x < 0 || x >= size.width) continue;
        if (col % subdivisions == 0) {
          majorSegs[majorIdx++] = x;
          majorSegs[majorIdx++] = 0;
          majorSegs[majorIdx++] = x;
          majorSegs[majorIdx++] = size.height;
        } else {
          minorSegs[minorIdx++] = x;
          minorSegs[minorIdx++] = 0;
          minorSegs[minorIdx++] = x;
          minorSegs[minorIdx++] = size.height;
        }
      }
      for (var i = 0; i < rowCount; i++) {
        final row = firstRow + i;
        final y = row * baseSpacing + panY;
        if (y < 0 || y >= size.height) continue;
        if (row % subdivisions == 0) {
          majorSegs[majorIdx++] = 0;
          majorSegs[majorIdx++] = y;
          majorSegs[majorIdx++] = size.width;
          majorSegs[majorIdx++] = y;
        } else {
          minorSegs[minorIdx++] = 0;
          minorSegs[minorIdx++] = y;
          minorSegs[minorIdx++] = size.width;
          minorSegs[minorIdx++] = y;
        }
      }
      if (minorIdx > 0) {
        canvas.drawRawPoints(
          ui.PointMode.lines,
          Float32List.sublistView(minorSegs, 0, minorIdx),
          minorPaint,
        );
      }
      if (majorIdx > 0) {
        canvas.drawRawPoints(
          ui.PointMode.lines,
          Float32List.sublistView(majorSegs, 0, majorIdx),
          majorPaint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant GridPainter oldDelegate) {
    return oldDelegate.panX != panX ||
        oldDelegate.panY != panY ||
        oldDelegate.zoom != zoom ||
        oldDelegate.isDark != isDark ||
        oldDelegate.tokens != tokens ||
        oldDelegate.gridVisible != gridVisible ||
        oldDelegate.gridPreset != gridPreset ||
        oldDelegate.gridSpacing != gridSpacing ||
        oldDelegate.gridSubdivisions != gridSubdivisions ||
        oldDelegate.paintBackground != paintBackground;
  }
}

class CanvasGuidesPainter extends CustomPainter {
  final List<CanvasGuide> guides;
  final canvas_model.Viewport viewport;
  final bool visible;
  final Color color;
  final CanvasGuide? activeGuide;
  final bool isDeletingActiveGuide;
  final double rulerOriginX;
  final double rulerOriginY;
  final CanvasMeasurementUnit unit;
  final int scaleDenominator;
  final double topInset;
  final double leftInset;
  final double rulerSize;
  final bool showLabels;

  const CanvasGuidesPainter({
    required this.guides,
    required this.viewport,
    this.visible = true,
    this.color = const Color(0xFFD946EF),
    this.activeGuide,
    this.isDeletingActiveGuide = false,
    this.rulerOriginX = 0.0,
    this.rulerOriginY = 0.0,
    this.unit = CanvasMeasurementUnit.px,
    this.scaleDenominator = 100,
    this.topInset = 0.0,
    this.leftInset = 0.0,
    this.rulerSize = 26.0,
    this.showLabels = false,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (!visible && activeGuide == null) return;
    final guidePaint = Paint()
      ..color = color.withValues(alpha: 0.78)
      ..strokeWidth = 1.0;

    if (visible) {
      for (final guide in guides) {
        if (activeGuide != null && activeGuide!.id == guide.id) continue;
        _paintGuideLine(
          canvas,
          size,
          guide,
          guidePaint,
          showPill: showLabels && (guide.label?.isNotEmpty ?? false),
          pillColor: color.withValues(alpha: 0.9),
          labelOnly: true,
        );
      }
    }

    if (activeGuide != null) {
      final activeColor = isDeletingActiveGuide
          ? const Color(0xFFEF4444)
          : color;
      final activePaint = Paint()
        ..color = activeColor
        ..strokeWidth = 1.4;
      _paintGuideLine(
        canvas,
        size,
        activeGuide!,
        activePaint,
        showPill: true,
        pillColor: activeColor,
      );
    }
  }

  void _paintGuideLine(
    Canvas canvas,
    Size size,
    CanvasGuide guide,
    Paint paint, {
    required bool showPill,
    required Color pillColor,
    bool labelOnly = false,
  }) {
    final isVertical = guide.axis == CanvasGuideAxis.vertical;
    final origin = isVertical ? rulerOriginX : rulerOriginY;
    final screenPosition =
        guide.position * viewport.zoom + (isVertical ? viewport.x : viewport.y);
    final coordLabel = CanvasPrecisionMath.formatMeasurement(
      guide.position - origin,
      unit: unit,
      scaleDenominator: scaleDenominator,
    );
    final pillText = isDeletingActiveGuide
        ? 'Release to remove'
        : labelOnly && (guide.label?.isNotEmpty ?? false)
        ? '${guide.label} · $coordLabel'
        : '${isVertical ? 'X' : 'Y'}: $coordLabel';
    final contentTop = topInset + rulerSize;
    final contentLeft = leftInset + rulerSize;

    if (isVertical) {
      if (screenPosition < -2 || screenPosition > size.width + 2) return;
      canvas.drawLine(
        Offset(screenPosition, topInset),
        Offset(screenPosition, size.height),
        paint,
      );
      if (showPill) {
        _paintCanvasPill(
          canvas,
          pillText,
          Offset(
            (screenPosition + 6).clamp(
              contentLeft + 4,
              math.max(contentLeft + 4, size.width - 110.0),
            ),
            contentTop + 6,
          ),
          pillColor,
        );
      }
    } else {
      if (screenPosition < -2 || screenPosition > size.height + 2) return;
      canvas.drawLine(
        Offset(leftInset, screenPosition),
        Offset(size.width, screenPosition),
        paint,
      );
      if (showPill) {
        _paintCanvasPill(
          canvas,
          pillText,
          Offset(
            contentLeft + 6,
            (screenPosition + 6).clamp(
              contentTop + 4,
              math.max(contentTop + 4, size.height - 28.0),
            ),
          ),
          pillColor,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant CanvasGuidesPainter oldDelegate) {
    return oldDelegate.guides != guides ||
        oldDelegate.viewport != viewport ||
        oldDelegate.visible != visible ||
        oldDelegate.color != color ||
        oldDelegate.activeGuide != activeGuide ||
        oldDelegate.isDeletingActiveGuide != isDeletingActiveGuide ||
        oldDelegate.rulerOriginX != rulerOriginX ||
        oldDelegate.rulerOriginY != rulerOriginY ||
        oldDelegate.unit != unit ||
        oldDelegate.scaleDenominator != scaleDenominator ||
        oldDelegate.topInset != topInset ||
        oldDelegate.leftInset != leftInset ||
        oldDelegate.rulerSize != rulerSize ||
        oldDelegate.showLabels != showLabels;
  }
}

class CanvasRulersPainter extends CustomPainter {
  final canvas_model.Viewport viewport;
  final bool visible;
  final Color backgroundColor;
  final Color foregroundColor;
  final Color? borderColor;
  final Color accentColor;
  final double rulerSize;
  final double topInset;
  final double leftInset;
  final double originX;
  final double originY;
  final CanvasMeasurementUnit unit;
  final int scaleDenominator;
  final Rect? selectionWorldBounds;
  final ValueListenable<Offset?>? cursorScreenListenable;

  const CanvasRulersPainter({
    required this.viewport,
    this.visible = false,
    this.backgroundColor = const Color(0xCC171717),
    this.foregroundColor = const Color(0xFFBDBDBD),
    this.borderColor,
    this.accentColor = const Color(0xFF1235EF),
    this.rulerSize = 26,
    this.topInset = 0,
    this.leftInset = 0,
    this.originX = 0,
    this.originY = 0,
    this.unit = CanvasMeasurementUnit.px,
    this.scaleDenominator = 100,
    this.selectionWorldBounds,
    this.cursorScreenListenable,
  }) : super(repaint: cursorScreenListenable);

  @override
  void paint(Canvas canvas, Size size) {
    if (!visible) return;
    final leftEdge = leftInset;
    final topEdge = topInset;
    final stripRight = leftEdge + rulerSize;
    final stripBottom = topEdge + rulerSize;
    if (stripRight >= size.width || stripBottom >= size.height) return;

    final backgroundPaint = Paint()..color = backgroundColor;
    final tickPaint = Paint()
      ..color = foregroundColor.withValues(alpha: 0.62)
      ..strokeWidth = 1.0;
    final subTickPaint = Paint()
      ..color = foregroundColor.withValues(alpha: 0.28)
      ..strokeWidth = 1.0;
    final borderPaint = Paint()
      ..color = (borderColor ?? foregroundColor).withValues(alpha: 0.34)
      ..strokeWidth = 1.0;

    // 1. Top and left ruler tracks inset cleanly inside any bezel/rail frame
    canvas.drawRect(
      Rect.fromLTWH(leftEdge, topEdge, size.width - leftEdge, rulerSize),
      backgroundPaint,
    );
    canvas.drawRect(
      Rect.fromLTWH(
        leftEdge,
        stripBottom,
        rulerSize,
        size.height - stripBottom,
      ),
      backgroundPaint,
    );

    final labelStyle = TextStyle(
      color: foregroundColor.withValues(alpha: 0.9),
      fontSize: 9.5,
      fontWeight: FontWeight.w500,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    // 2. Top horizontal ruler ticks, selection span, datum marker, and cursor needle
    canvas.save();
    canvas.clipRect(
      Rect.fromLTWH(stripRight, topEdge, size.width - stripRight, rulerSize),
    );
    if (selectionWorldBounds != null) {
      final selLeft = math.max(
        stripRight,
        selectionWorldBounds!.left * viewport.zoom + viewport.x,
      );
      final selRight = math.min(
        size.width,
        selectionWorldBounds!.right * viewport.zoom + viewport.x,
      );
      if (selRight > selLeft) {
        canvas.drawRect(
          Rect.fromLTWH(selLeft, topEdge, selRight - selLeft, rulerSize),
          Paint()..color = accentColor.withValues(alpha: 0.12),
        );
        canvas.drawLine(
          Offset(selLeft, stripBottom - 1),
          Offset(selRight, stripBottom - 1),
          Paint()
            ..color = accentColor.withValues(alpha: 0.72)
            ..strokeWidth = 1.5,
        );
      }
    }

    final horizontalStart = (stripRight - viewport.x) / viewport.zoom;
    final horizontalEnd = (size.width - viewport.x) / viewport.zoom;
    final horizontalTicks = CanvasPrecisionMath.rulerTicks(
      start: horizontalStart,
      end: horizontalEnd,
      zoom: viewport.zoom,
      targetPixels: 56,
      originWorld: originX,
      unit: unit,
      scaleDenominator: scaleDenominator,
      includeSubTicks: true,
    );
    for (final tick in horizontalTicks) {
      final x = tick.worldPosition * viewport.zoom + viewport.x;
      if (x < stripRight || x > size.width) continue;
      final isDatum = tick.major && tick.label == '0';
      final tickHeight = tick.major
          ? 10.0
          : (tick.label.isNotEmpty ? 6.5 : 3.5);
      canvas.drawLine(
        Offset(x, stripBottom),
        Offset(x, stripBottom - tickHeight),
        isDatum
            ? (Paint()
                ..color = accentColor.withValues(alpha: 0.85)
                ..strokeWidth = 1.4)
            : (tick.label.isEmpty ? subTickPaint : tickPaint),
      );
      if (tick.major) {
        _paintLabel(
          canvas,
          tick.label,
          Offset(x + 3.5, topEdge + 3.0),
          isDatum
              ? labelStyle.copyWith(
                  color: accentColor,
                  fontWeight: FontWeight.w700,
                )
              : labelStyle,
        );
      }
    }

    final cursor = cursorScreenListenable?.value;
    if (cursor != null && cursor.dx >= stripRight && cursor.dx <= size.width) {
      canvas.drawLine(
        Offset(cursor.dx, topEdge),
        Offset(cursor.dx, stripBottom),
        Paint()
          ..color = accentColor
          ..strokeWidth = 1.5,
      );
      final worldX = (cursor.dx - viewport.x) / viewport.zoom - originX;
      final coord = CanvasPrecisionMath.formatNumberForUnit(
        CanvasPrecisionMath.worldToDisplay(
          worldX,
          unit: unit,
          scaleDenominator: scaleDenominator,
        ),
        unit,
      );
      _paintRulerTrackerPill(
        canvas,
        coord,
        Offset(
          (cursor.dx + 4).clamp(
            stripRight + 2,
            math.max(stripRight + 2, size.width - 44.0),
          ),
          topEdge + 3.0,
        ),
        accentColor,
      );
    }
    canvas.restore();

    // 3. Left vertical ruler ticks, selection span, datum marker, and cursor needle
    canvas.save();
    canvas.clipRect(
      Rect.fromLTWH(
        leftEdge,
        stripBottom,
        rulerSize,
        size.height - stripBottom,
      ),
    );
    if (selectionWorldBounds != null) {
      final selTop = math.max(
        stripBottom,
        selectionWorldBounds!.top * viewport.zoom + viewport.y,
      );
      final selBottom = math.min(
        size.height,
        selectionWorldBounds!.bottom * viewport.zoom + viewport.y,
      );
      if (selBottom > selTop) {
        canvas.drawRect(
          Rect.fromLTWH(leftEdge, selTop, rulerSize, selBottom - selTop),
          Paint()..color = accentColor.withValues(alpha: 0.12),
        );
        canvas.drawLine(
          Offset(stripRight - 1, selTop),
          Offset(stripRight - 1, selBottom),
          Paint()
            ..color = accentColor.withValues(alpha: 0.72)
            ..strokeWidth = 1.5,
        );
      }
    }

    final verticalStart = (stripBottom - viewport.y) / viewport.zoom;
    final verticalEnd = (size.height - viewport.y) / viewport.zoom;
    final verticalTicks = CanvasPrecisionMath.rulerTicks(
      start: verticalStart,
      end: verticalEnd,
      zoom: viewport.zoom,
      targetPixels: 56,
      originWorld: originY,
      unit: unit,
      scaleDenominator: scaleDenominator,
      includeSubTicks: true,
    );
    for (final tick in verticalTicks) {
      final y = tick.worldPosition * viewport.zoom + viewport.y;
      if (y < stripBottom || y > size.height) continue;
      final isDatum = tick.major && tick.label == '0';
      final tickWidth = tick.major ? 10.0 : (tick.label.isNotEmpty ? 6.5 : 3.5);
      canvas.drawLine(
        Offset(stripRight, y),
        Offset(stripRight - tickWidth, y),
        isDatum
            ? (Paint()
                ..color = accentColor.withValues(alpha: 0.85)
                ..strokeWidth = 1.4)
            : (tick.label.isEmpty ? subTickPaint : tickPaint),
      );
      if (tick.major) {
        // Counter-clockwise -90 deg places glyphs inside [leftEdge+3 .. stripRight-10]
        // instead of rotating off-screen past the left edge.
        canvas.save();
        canvas.translate(leftEdge + 3.0, y - 3.5);
        canvas.rotate(-math.pi / 2);
        _paintLabel(
          canvas,
          tick.label,
          Offset.zero,
          isDatum
              ? labelStyle.copyWith(
                  color: accentColor,
                  fontWeight: FontWeight.w700,
                )
              : labelStyle,
        );
        canvas.restore();
      }
    }

    if (cursor != null &&
        cursor.dy >= stripBottom &&
        cursor.dy <= size.height) {
      canvas.drawLine(
        Offset(leftEdge, cursor.dy),
        Offset(stripRight, cursor.dy),
        Paint()
          ..color = accentColor
          ..strokeWidth = 1.5,
      );
      final worldY = (cursor.dy - viewport.y) / viewport.zoom - originY;
      final coord = CanvasPrecisionMath.formatNumberForUnit(
        CanvasPrecisionMath.worldToDisplay(
          worldY,
          unit: unit,
          scaleDenominator: scaleDenominator,
        ),
        unit,
      );
      canvas.save();
      canvas.translate(
        leftEdge + 3.0,
        (cursor.dy - 4.0).clamp(stripBottom + 36.0, size.height - 4.0),
      );
      canvas.rotate(-math.pi / 2);
      _paintRulerTrackerPill(canvas, coord, Offset.zero, accentColor);
      canvas.restore();
    }
    canvas.restore();

    // 4. Crisp hairline borders and corner junction square
    canvas.drawLine(
      Offset(stripRight, stripBottom),
      Offset(size.width, stripBottom),
      borderPaint,
    );
    canvas.drawLine(
      Offset(stripRight, stripBottom),
      Offset(stripRight, size.height),
      borderPaint,
    );
    canvas.drawRect(
      Rect.fromLTWH(leftEdge, topEdge, rulerSize, rulerSize),
      backgroundPaint,
    );
    canvas.drawLine(
      Offset(leftEdge, stripBottom),
      Offset(stripRight, stripBottom),
      borderPaint,
    );
    canvas.drawLine(
      Offset(stripRight, topEdge),
      Offset(stripRight, stripBottom),
      borderPaint,
    );
  }

  void _paintLabel(Canvas canvas, String text, Offset offset, TextStyle style) {
    final textPainter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
    )..layout();
    textPainter.paint(canvas, offset);
  }

  void _paintRulerTrackerPill(
    Canvas canvas,
    String text,
    Offset offset,
    Color bgColor,
  ) {
    final textPainter = TextPainter(
      text: TextSpan(
        text: text,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 9,
          fontWeight: FontWeight.w700,
          fontFeatures: [FontFeature.tabularFigures()],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final rect = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        offset.dx,
        offset.dy,
        textPainter.width + 6,
        textPainter.height + 3,
      ),
      const Radius.circular(3),
    );
    canvas.drawRRect(rect, Paint()..color = bgColor);
    textPainter.paint(canvas, Offset(offset.dx + 3, offset.dy + 1.5));
  }

  @override
  bool shouldRepaint(covariant CanvasRulersPainter oldDelegate) {
    return oldDelegate.viewport != viewport ||
        oldDelegate.visible != visible ||
        oldDelegate.backgroundColor != backgroundColor ||
        oldDelegate.foregroundColor != foregroundColor ||
        oldDelegate.borderColor != borderColor ||
        oldDelegate.accentColor != accentColor ||
        oldDelegate.rulerSize != rulerSize ||
        oldDelegate.topInset != topInset ||
        oldDelegate.leftInset != leftInset ||
        oldDelegate.originX != originX ||
        oldDelegate.originY != originY ||
        oldDelegate.unit != unit ||
        oldDelegate.scaleDenominator != scaleDenominator ||
        oldDelegate.selectionWorldBounds != selectionWorldBounds ||
        oldDelegate.cursorScreenListenable != cursorScreenListenable;
  }
}

/// Paints full-span vertical/horizontal cursor crosshair guides and optional
/// point-to-point engineering span measurement on the canvas.
class CanvasCursorCrosshairPainter extends CustomPainter {
  final ValueListenable<Offset?> cursorScreenListenable;
  final canvas_model.Viewport viewport;
  final bool crosshairEnabled;
  final bool rulersVisible;
  final double topInset;
  final double leftInset;
  final double rulerSize;
  final double originX;
  final double originY;
  final CanvasMeasurementUnit unit;
  final int scaleDenominator;
  final Color accentColor;
  final Offset? measureAnchorWorld;

  const CanvasCursorCrosshairPainter({
    required this.cursorScreenListenable,
    required this.viewport,
    required this.crosshairEnabled,
    required this.rulersVisible,
    required this.topInset,
    required this.leftInset,
    required this.rulerSize,
    required this.originX,
    required this.originY,
    required this.unit,
    required this.scaleDenominator,
    required this.accentColor,
    this.measureAnchorWorld,
  }) : super(repaint: cursorScreenListenable);

  @override
  void paint(Canvas canvas, Size size) {
    final cursor = cursorScreenListenable.value;
    if (cursor == null) return;
    if (!crosshairEnabled && measureAnchorWorld == null) return;

    final startX = rulersVisible ? leftInset + rulerSize : leftInset;
    final startY = rulersVisible ? topInset + rulerSize : topInset;
    if (startX >= size.width || startY >= size.height) return;

    canvas.save();
    canvas.clipRect(Rect.fromLTRB(startX, startY, size.width, size.height));

    if (crosshairEnabled &&
        cursor.dx >= startX &&
        cursor.dx <= size.width &&
        cursor.dy >= startY &&
        cursor.dy <= size.height) {
      final linePaint = Paint()
        ..color = accentColor.withValues(alpha: 0.42)
        ..strokeWidth = 1.0;
      const gap = 8.0;
      _paintDashedSegment(
        canvas,
        Offset(cursor.dx, startY),
        Offset(cursor.dx, math.max(startY, cursor.dy - gap)),
        linePaint,
      );
      _paintDashedSegment(
        canvas,
        Offset(cursor.dx, math.min(size.height, cursor.dy + gap)),
        Offset(cursor.dx, size.height),
        linePaint,
      );
      _paintDashedSegment(
        canvas,
        Offset(startX, cursor.dy),
        Offset(math.max(startX, cursor.dx - gap), cursor.dy),
        linePaint,
      );
      _paintDashedSegment(
        canvas,
        Offset(math.min(size.width, cursor.dx + gap), cursor.dy),
        Offset(size.width, cursor.dy),
        linePaint,
      );

      final reticlePaint = Paint()
        ..color = accentColor.withValues(alpha: 0.78)
        ..strokeWidth = 1.1;
      canvas.drawCircle(
        cursor,
        3.0,
        Paint()
          ..color = accentColor.withValues(alpha: 0.14)
          ..style = PaintingStyle.fill,
      );
      canvas.drawCircle(
        cursor,
        3.0,
        reticlePaint..style = PaintingStyle.stroke,
      );
    }

    if (measureAnchorWorld != null) {
      final anchorScreen = Offset(
        measureAnchorWorld!.dx * viewport.zoom + viewport.x,
        measureAnchorWorld!.dy * viewport.zoom + viewport.y,
      );
      final cursorWorld = Offset(
        (cursor.dx - viewport.x) / viewport.zoom,
        (cursor.dy - viewport.y) / viewport.zoom,
      );
      final spanRect = Rect.fromPoints(anchorScreen, cursor);
      canvas.drawRect(
        spanRect,
        Paint()..color = accentColor.withValues(alpha: 0.06),
      );
      _paintDashedSegment(
        canvas,
        Offset(anchorScreen.dx, cursor.dy),
        cursor,
        Paint()
          ..color = accentColor.withValues(alpha: 0.5)
          ..strokeWidth = 1.0,
      );
      _paintDashedSegment(
        canvas,
        Offset(cursor.dx, anchorScreen.dy),
        cursor,
        Paint()
          ..color = accentColor.withValues(alpha: 0.5)
          ..strokeWidth = 1.0,
      );
      canvas.drawLine(
        anchorScreen,
        cursor,
        Paint()
          ..color = accentColor
          ..strokeWidth = 1.6,
      );
      canvas.drawCircle(anchorScreen, 4.0, Paint()..color = accentColor);

      final metrics = CanvasPrecisionMath.measureSpan(
        measureAnchorWorld!,
        cursorWorld,
        unit: unit,
        scaleDenominator: scaleDenominator,
      );
      final lenStr = CanvasPrecisionMath.formatNumberForUnit(
        metrics.distance,
        unit,
      );
      final dxStr = CanvasPrecisionMath.formatNumberForUnit(
        metrics.dx.abs(),
        unit,
      );
      final dyStr = CanvasPrecisionMath.formatNumberForUnit(
        metrics.dy.abs(),
        unit,
      );
      final areaStr = metrics.rectArea >= 100
          ? metrics.rectArea.toStringAsFixed(1)
          : metrics.rectArea.toStringAsFixed(2);
      final slopeStr = metrics.slopePercent >= 999
          ? '>999%'
          : '${metrics.slopePercent.toStringAsFixed(1)}%';
      final badge =
          'L $lenStr ${unit.shortLabel}  '
          'dX $dxStr  dY $dyStr  '
          '${metrics.angleDeg.toStringAsFixed(1)}deg ($slopeStr)  '
          'A $areaStr ${unit.areaLabel}';
      final bx = (cursor.dx + 14.0)
          .clamp(
            startX + 8.0,
            math.max<double>(startX + 8.0, size.width - 260.0),
          )
          .toDouble();
      final by = (cursor.dy + 14.0)
          .clamp(
            startY + 8.0,
            math.max<double>(startY + 8.0, size.height - 34.0),
          )
          .toDouble();
      _paintCanvasPill(canvas, badge, Offset(bx, by), accentColor);
    }

    canvas.restore();
  }

  void _paintDashedSegment(
    Canvas canvas,
    Offset start,
    Offset end,
    Paint paint,
  ) {
    final total = (end - start).distance;
    if (total <= 1.0) return;
    final dir = (end - start) / total;
    const dash = 5.0;
    const step = 9.0;
    for (var dist = 0.0; dist < total; dist += step) {
      final segEnd = math.min(dist + dash, total);
      canvas.drawLine(start + dir * dist, start + dir * segEnd, paint);
    }
  }

  @override
  bool shouldRepaint(covariant CanvasCursorCrosshairPainter oldDelegate) {
    return oldDelegate.cursorScreenListenable != cursorScreenListenable ||
        oldDelegate.viewport != viewport ||
        oldDelegate.crosshairEnabled != crosshairEnabled ||
        oldDelegate.rulersVisible != rulersVisible ||
        oldDelegate.topInset != topInset ||
        oldDelegate.leftInset != leftInset ||
        oldDelegate.rulerSize != rulerSize ||
        oldDelegate.originX != originX ||
        oldDelegate.originY != originY ||
        oldDelegate.unit != unit ||
        oldDelegate.scaleDenominator != scaleDenominator ||
        oldDelegate.accentColor != accentColor ||
        oldDelegate.measureAnchorWorld != measureAnchorWorld;
  }
}

void _paintCanvasPill(
  Canvas canvas,
  String text,
  Offset offset,
  Color bgColor,
) {
  final textPainter = TextPainter(
    text: TextSpan(
      text: text,
      style: const TextStyle(
        color: Colors.white,
        fontSize: 10,
        fontWeight: FontWeight.w600,
        fontFeatures: [FontFeature.tabularFigures()],
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  final rect = RRect.fromRectAndRadius(
    Rect.fromLTWH(
      offset.dx,
      offset.dy,
      textPainter.width + 10,
      textPainter.height + 4,
    ),
    const Radius.circular(4),
  );
  canvas.drawRRect(rect, Paint()..color = bgColor);
  textPainter.paint(canvas, Offset(offset.dx + 5, offset.dy + 2));
}
