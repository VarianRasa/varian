import 'dart:math';
import 'package:flutter/material.dart';
import 'package:varian/app/theme.dart';

@immutable
class CanvasRenderTokens {
  final Color canvas;
  final Color canvasGrid;
  final Color selection;
  final Color handle;
  final Color accent;
  final Color success;
  final Color warning;
  final Color info;
  final Color danger;
  final Color text;
  final Color textMuted;

  const CanvasRenderTokens({
    required this.canvas,
    required this.canvasGrid,
    required this.selection,
    required this.handle,
    required this.accent,
    required this.success,
    required this.warning,
    required this.info,
    required this.danger,
    required this.text,
    required this.textMuted,
  });

  static const light = CanvasRenderTokens(
    canvas: Color(0xFFF5F5F5),
    canvasGrid: Color(0xFFD4D4D4),
    selection: Color(0xFF525252),
    handle: Color(0xFFFFFFFF),
    accent: Color(0xFF171717),
    success: Color(0xFF404040),
    warning: Color(0xFF737373),
    info: Color(0xFF525252),
    danger: Color(0xFF262626),
    text: Color(0xFF171717),
    textMuted: Color(0xFF737373),
  );

  static const dark = CanvasRenderTokens(
    canvas: Color(0xFF0A0A0A),
    canvasGrid: Color(0xFF333333),
    selection: Color(0xFFE5E5E5),
    handle: Color(0xFFFAFAFA),
    accent: Color(0xFFE5E5E5),
    success: Color(0xFFD4D4D4),
    warning: Color(0xFFA1A1A1),
    info: Color(0xFFBDBDBD),
    danger: Color(0xFFF5F5F5),
    text: Color(0xFFFAFAFA),
    textMuted: Color(0xFFA1A1A1),
  );

  @override
  bool operator ==(Object other) =>
      other is CanvasRenderTokens &&
      other.canvas == canvas &&
      other.canvasGrid == canvasGrid &&
      other.selection == selection &&
      other.handle == handle &&
      other.accent == accent &&
      other.success == success &&
      other.warning == warning &&
      other.info == info &&
      other.danger == danger &&
      other.text == text &&
      other.textMuted == textMuted;

  @override
  int get hashCode => Object.hash(
    canvas,
    canvasGrid,
    selection,
    handle,
    accent,
    success,
    warning,
    info,
    danger,
    text,
    textMuted,
  );

  static CanvasRenderTokens fromAppTokens(AppTokens tokens) =>
      CanvasRenderTokens(
        canvas: tokens.canvas,
        canvasGrid: tokens.canvasGrid,
        selection: tokens.selection,
        handle: tokens.handle,
        accent: tokens.accent,
        success: tokens.success,
        warning: tokens.warning,
        info: tokens.info,
        danger: tokens.danger,
        text: tokens.text,
        textMuted: tokens.textMuted,
      );

  // AppTheme remains the compatibility source for legacy painter callers.
}

class GridPainter extends CustomPainter {
  final double panX;
  final double panY;
  final double zoom;
  final bool isDark;
  final CanvasRenderTokens? tokens;

  const GridPainter({
    required this.panX,
    required this.panY,
    required this.zoom,
    this.isDark = true,
    this.tokens,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final palette =
        tokens ?? (isDark ? CanvasRenderTokens.dark : CanvasRenderTokens.light);
    final bgPaint = Paint()..color = palette.canvas;
    canvas.drawRect(Offset.zero & size, bgPaint);

    // Technical Dot Matrix coordinate grid
    final dotPaint = Paint()
      ..color = palette.canvasGrid.withValues(alpha: isDark ? 0.75 : 0.85)
      ..strokeCap = StrokeCap.round
      ..strokeWidth = max(1.0, 1.4 * zoom);

    final double baseSpacing = 28.0 * zoom;
    if (baseSpacing < 7) return;

    final double startX = panX % baseSpacing;
    final double startY = panY % baseSpacing;

    for (double x = startX; x < size.width; x += baseSpacing) {
      for (double y = startY; y < size.height; y += baseSpacing) {
        canvas.drawCircle(
          Offset(x, y),
          max(0.75, 1.1 * min(zoom, 1.4)),
          dotPaint,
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
        oldDelegate.tokens != tokens;
  }
}
