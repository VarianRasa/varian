import 'dart:typed_data';
import 'dart:ui' as ui;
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
        selection: ensureWcagTextContrast(
          tokens.selection,
          tokens.panelElevated,
          darkFallback: tokens.blueprintInk,
          lightFallback: tokens.blueprintInk,
          minRatio: 3.0,
        ),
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

  GridPainter({
    required this.panX,
    required this.panY,
    required this.zoom,
    this.isDark = true,
    this.tokens,
    this.gridVisible = true,
    this.gridPreset = CanvasGridPreset.pixel,
    this.gridSpacing = CanvasPrecisionState.defaultGridSpacing,
    this.gridSubdivisions = 4,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final palette =
        tokens ?? (isDark ? CanvasRenderTokens.dark : CanvasRenderTokens.light);
    canvas.drawRect(Offset.zero & size, Paint()..color = palette.canvas);

    if (!gridVisible || gridPreset == CanvasGridPreset.none) return;
    if (size.width <= 0 || size.height <= 0) return;

    final darkSurface = tokens == null
        ? isDark
        : palette.canvas.computeLuminance() < 0.5;
    final highContrastGrid =
        darkSurface && palette.canvasGrid.computeLuminance() > 0.7;

    if (gridPreset == CanvasGridPreset.pixel) {
      final baseOpacity = CanvasPrecisionMath.pixelGridOpacity(
        zoom,
        isDark: darkSurface,
      );
      if (baseOpacity <= 0) return;
      final opacity = highContrastGrid ? baseOpacity * 0.36 : baseOpacity;
      final pixelPaint = Paint()
        ..color = palette.canvasGrid.withValues(alpha: opacity)
        ..strokeWidth = 0.75;
      final firstCol = (-panX / zoom).floor();
      for (var col = firstCol; ; col++) {
        final x = col * zoom + panX;
        if (x >= size.width) break;
        if (x < 0) continue;
        canvas.drawLine(Offset(x, 0), Offset(x, size.height), pixelPaint);
      }
      final firstRow = (-panY / zoom).floor();
      for (var row = firstRow; ; row++) {
        final y = row * zoom + panY;
        if (y >= size.height) break;
        if (y < 0) continue;
        canvas.drawLine(Offset(0, y), Offset(size.width, y), pixelPaint);
      }
      return;
    }

    final double baseSpacing = CanvasPrecisionMath.adaptiveScreenGridSpacing(
      preset: gridPreset,
      gridSpacing: gridSpacing,
      zoom: zoom,
    );
    if (baseSpacing <= 0) return;

    final Color gridColor = palette.canvasGrid.withValues(
      alpha: highContrastGrid
          ? 0.28
          : darkSurface
          ? 0.65
          : 0.78,
    );
    final double startX = panX % baseSpacing;
    final double startY = panY % baseSpacing;

    if (gridPreset == CanvasGridPreset.dots) {
      final dotDiameter = (1.35 * zoom.clamp(0.85, 1.35)).toDouble();
      final dotPaint = Paint()
        ..color = gridColor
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
    } else if (gridPreset == CanvasGridPreset.isometric) {
      final diagonalPaint = Paint()
        ..color = gridColor.withValues(alpha: gridColor.a * 0.6)
        ..strokeWidth = (0.75 * zoom.clamp(0.75, 1.25)).toDouble();
      final isoShift = (panX - panY) % baseSpacing;
      for (
        double x = isoShift - size.height - baseSpacing;
        x < size.width + size.height + baseSpacing;
        x += baseSpacing
      ) {
        canvas.drawLine(
          Offset(x, 0),
          Offset(x + size.height, size.height),
          diagonalPaint,
        );
      }
      final reverseShift = (panX + panY) % baseSpacing;
      for (
        double x = reverseShift - size.height - baseSpacing;
        x < size.width + size.height + baseSpacing;
        x += baseSpacing
      ) {
        canvas.drawLine(
          Offset(x, size.height),
          Offset(x + size.height, 0),
          diagonalPaint,
        );
      }
    } else {
      final subdivisions = gridPreset == CanvasGridPreset.majorMinor
          ? gridSubdivisions.clamp(1, 16)
          : 1;
      final majorPaint = Paint()
        ..color = gridColor
        ..strokeWidth = (0.9 * zoom.clamp(0.75, 1.25)).toDouble();
      final minorPaint = Paint()
        ..color = gridColor.withValues(alpha: gridColor.a * 0.45)
        ..strokeWidth = (0.55 * zoom.clamp(0.75, 1.25)).toDouble();
      final firstCol = (-panX / baseSpacing).floor();
      for (var col = firstCol; ; col++) {
        final x = col * baseSpacing + panX;
        if (x >= size.width) break;
        if (x < 0) continue;
        final paint = col % subdivisions == 0 ? majorPaint : minorPaint;
        canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
      }
      final firstRow = (-panY / baseSpacing).floor();
      for (var row = firstRow; ; row++) {
        final y = row * baseSpacing + panY;
        if (y >= size.height) break;
        if (y < 0) continue;
        final paint = row % subdivisions == 0 ? majorPaint : minorPaint;
        canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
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
        oldDelegate.gridSubdivisions != gridSubdivisions;
  }
}

class CanvasGuidesPainter extends CustomPainter {
  final List<CanvasGuide> guides;
  final canvas_model.Viewport viewport;
  final bool visible;
  final Color color;
  final CanvasGuide? activeGuide;
  final bool isDeletingActiveGuide;

  const CanvasGuidesPainter({
    required this.guides,
    required this.viewport,
    this.visible = true,
    this.color = const Color(0xFFD946EF),
    this.activeGuide,
    this.isDeletingActiveGuide = false,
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
          showPill: false,
          pillColor: color,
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
  }) {
    final screenPosition =
        guide.position * viewport.zoom +
        (guide.axis == CanvasGuideAxis.vertical ? viewport.x : viewport.y);
    if (guide.axis == CanvasGuideAxis.vertical) {
      if (screenPosition < -2 || screenPosition > size.width + 2) return;
      canvas.drawLine(
        Offset(screenPosition, 0),
        Offset(screenPosition, size.height),
        paint,
      );
      if (showPill) {
        _paintCoordinatePill(
          canvas,
          isDeletingActiveGuide
              ? 'Release to remove'
              : 'X: ${guide.position.round()}',
          Offset((screenPosition + 6).clamp(28.0, size.width - 96.0), 30),
          pillColor,
        );
      }
    } else {
      if (screenPosition < -2 || screenPosition > size.height + 2) return;
      canvas.drawLine(
        Offset(0, screenPosition),
        Offset(size.width, screenPosition),
        paint,
      );
      if (showPill) {
        _paintCoordinatePill(
          canvas,
          isDeletingActiveGuide
              ? 'Release to remove'
              : 'Y: ${guide.position.round()}',
          Offset(30, (screenPosition + 6).clamp(28.0, size.height - 28.0)),
          pillColor,
        );
      }
    }
  }

  void _paintCoordinatePill(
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

  @override
  bool shouldRepaint(covariant CanvasGuidesPainter oldDelegate) {
    return oldDelegate.guides != guides ||
        oldDelegate.viewport != viewport ||
        oldDelegate.visible != visible ||
        oldDelegate.color != color ||
        oldDelegate.activeGuide != activeGuide ||
        oldDelegate.isDeletingActiveGuide != isDeletingActiveGuide;
  }
}

class CanvasRulersPainter extends CustomPainter {
  final canvas_model.Viewport viewport;
  final bool visible;
  final Color backgroundColor;
  final Color foregroundColor;
  final Color? borderColor;
  final double rulerSize;

  const CanvasRulersPainter({
    required this.viewport,
    this.visible = false,
    this.backgroundColor = const Color(0xCC171717),
    this.foregroundColor = const Color(0xFFBDBDBD),
    this.borderColor,
    this.rulerSize = 24,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (!visible) return;
    final backgroundPaint = Paint()..color = backgroundColor;
    final tickPaint = Paint()
      ..color = foregroundColor.withValues(alpha: 0.55)
      ..strokeWidth = 1;
    final borderPaint = Paint()
      ..color = (borderColor ?? foregroundColor).withValues(alpha: 0.28)
      ..strokeWidth = 1;

    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.width, rulerSize),
      backgroundPaint,
    );
    canvas.drawRect(
      Rect.fromLTWH(0, 0, rulerSize, size.height),
      backgroundPaint,
    );

    final horizontalStart = (rulerSize - viewport.x) / viewport.zoom;
    final horizontalEnd = (size.width - viewport.x) / viewport.zoom;
    final verticalStart = (rulerSize - viewport.y) / viewport.zoom;
    final verticalEnd = (size.height - viewport.y) / viewport.zoom;
    final horizontalTicks = CanvasPrecisionMath.rulerTicks(
      start: horizontalStart,
      end: horizontalEnd,
      zoom: viewport.zoom,
    );
    final verticalTicks = CanvasPrecisionMath.rulerTicks(
      start: verticalStart,
      end: verticalEnd,
      zoom: viewport.zoom,
    );
    final labelStyle = TextStyle(
      color: foregroundColor.withValues(alpha: 0.85),
      fontSize: 9,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    for (final tick in horizontalTicks) {
      final x = tick.worldPosition * viewport.zoom + viewport.x;
      if (x < rulerSize || x > size.width) continue;
      final tickHeight = tick.major ? 9.0 : 4.5;
      canvas.drawLine(
        Offset(x, rulerSize),
        Offset(x, rulerSize - tickHeight),
        tickPaint,
      );
      if (tick.major) {
        _paintLabel(canvas, tick.label, Offset(x + 3, 2), labelStyle);
      }
    }

    for (final tick in verticalTicks) {
      final y = tick.worldPosition * viewport.zoom + viewport.y;
      if (y < rulerSize || y > size.height) continue;
      final tickWidth = tick.major ? 9.0 : 4.5;
      canvas.drawLine(
        Offset(rulerSize, y),
        Offset(rulerSize - tickWidth, y),
        tickPaint,
      );
      if (tick.major) {
        canvas.save();
        canvas.translate(2, y + 3);
        canvas.rotate(1.5707963267948966); // +90 deg rotated vertical label
        _paintLabel(canvas, tick.label, Offset.zero, labelStyle);
        canvas.restore();
      }
    }

    // Crisp hairline borders along ruler edges
    canvas.drawLine(
      Offset(rulerSize, rulerSize),
      Offset(size.width, rulerSize),
      borderPaint,
    );
    canvas.drawLine(
      Offset(rulerSize, rulerSize),
      Offset(rulerSize, size.height),
      borderPaint,
    );

    // Top-left corner square
    canvas.drawRect(Rect.fromLTWH(0, 0, rulerSize, rulerSize), backgroundPaint);
    canvas.drawLine(
      Offset(0, rulerSize),
      Offset(rulerSize, rulerSize),
      borderPaint,
    );
    canvas.drawLine(
      Offset(rulerSize, 0),
      Offset(rulerSize, rulerSize),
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

  @override
  bool shouldRepaint(covariant CanvasRulersPainter oldDelegate) {
    return oldDelegate.viewport != viewport ||
        oldDelegate.visible != visible ||
        oldDelegate.backgroundColor != backgroundColor ||
        oldDelegate.foregroundColor != foregroundColor ||
        oldDelegate.borderColor != borderColor ||
        oldDelegate.rulerSize != rulerSize;
  }
}
