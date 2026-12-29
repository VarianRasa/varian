import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:varian/domain/models/drawing_payload.dart';
import 'package:varian/features/drawing_paper/domain/models/brush_engine_config.dart';
import 'package:varian/features/drawing_paper/domain/services/brush_engines/saier_capy_engine.dart';
import 'package:varian/features/drawing_paper/domain/services/feather_3d_paint_engine.dart';

/// Shared 2D painterly brush renderer used by Canvas Studio, Motion Studio,
/// Canva & Decks Studio, and Nested Boards whenever Paint Brush mode is active.
///
/// Mirrors the visual appearance of [Feather3DPaintMode] previews so every
/// paint medium draws faithfully onto the 2D canvas with optional surface grain
/// ([CapyPaperTooth]) and pigment compositing ([Feather3DPaintBlendMode]).
abstract final class CanvasPaintBrushRenderer {
  static Feather3DPaintBlendMode blendModeFromName(String? name) {
    if (name == null) return Feather3DPaintBlendMode.spectral;
    for (final mode in Feather3DPaintBlendMode.values) {
      if (mode.name == name) return mode;
    }
    return Feather3DPaintBlendMode.spectral;
  }

  static CapyPaperTexture grainFromName(String? name) {
    if (name == null) return CapyPaperTexture.none;
    for (final tex in CapyPaperTexture.values) {
      if (tex.name == name) return tex;
    }
    return CapyPaperTexture.none;
  }

  static BlendMode _resolveBlendMode(Feather3DPaintBlendMode blendMode) =>
      switch (blendMode) {
        Feather3DPaintBlendMode.multiply => BlendMode.multiply,
        Feather3DPaintBlendMode.screen => BlendMode.screen,
        Feather3DPaintBlendMode.overlay => BlendMode.overlay,
        Feather3DPaintBlendMode.hue => BlendMode.hue,
        Feather3DPaintBlendMode.spectral ||
        Feather3DPaintBlendMode.normal => BlendMode.srcOver,
      };

  static Path _buildSmoothScaledPath(List<Offset> pts, double scale) {
    final path = Path()..moveTo(pts.first.dx * scale, pts.first.dy * scale);
    if (pts.length == 2) {
      path.lineTo(pts.last.dx * scale, pts.last.dy * scale);
      return path;
    }
    for (var i = 1; i < pts.length - 1; i++) {
      final curr = pts[i] * scale;
      final next = pts[i + 1] * scale;
      final mid = Offset((curr.dx + next.dx) * 0.5, (curr.dy + next.dy) * 0.5);
      path.quadraticBezierTo(curr.dx, curr.dy, mid.dx, mid.dy);
    }
    path.lineTo(pts.last.dx * scale, pts.last.dy * scale);
    return path;
  }

  static Path _buildTaperedRibbon(
    List<Offset> pts,
    List<CanvasBrushPoint> inputPoints,
    double baseHalfWidth,
    double scale, {
    bool flatCaps = false,
  }) {
    final n = pts.length;
    final left = <Offset>[];
    final right = <Offset>[];
    for (var i = 0; i < n; i++) {
      final t = n <= 1 ? 0.5 : i / (n - 1);
      final p = pts[i] * scale;
      final tan = i == 0
          ? (pts[1] - pts[0])
          : i == n - 1
          ? (pts[n - 1] - pts[n - 2])
          : (pts[i + 1] - pts[i - 1]);
      final len = tan.distance;
      final normal = len > 1e-4
          ? Offset(-tan.dy / len, tan.dx / len)
          : const Offset(0, -1);
      final pressure = i < inputPoints.length
          ? inputPoints[i].pressure.clamp(0.25, 1.4)
          : 1.0;
      final taper = flatCaps
          ? (0.82 + 0.18 * math.sin(t * math.pi))
          : (0.36 + 0.64 * math.pow(math.sin(t * math.pi), 0.45));
      final hw = math.max(1.0, baseHalfWidth * pressure * taper);
      left.add(p + normal * hw);
      right.add(p - normal * hw);
    }
    final path = Path()..moveTo(left.first.dx, left.first.dy);
    for (var i = 1; i < left.length; i++) {
      path.lineTo(left[i].dx, left[i].dy);
    }
    for (var i = right.length - 1; i >= 0; i--) {
      path.lineTo(right[i].dx, right[i].dy);
    }
    path.close();
    return path;
  }

  static void _paintGrainSpeckles(
    Canvas canvas,
    Path clipPath,
    CapyPaperTexture texture,
    Color paperColor,
    double scale,
  ) {
    if (texture == CapyPaperTexture.none) return;
    final bounds = clipPath.getBounds();
    if (bounds.isEmpty || bounds.width * bounds.height > 1600000) return;

    canvas.save();
    canvas.clipPath(clipPath);
    final step = math.max(
      2.6,
      math.sqrt((bounds.width * bounds.height) / 900.0).clamp(2.6, 12.0),
    );
    final grainPaint = Paint()
      ..color = paperColor.withValues(alpha: 0.24)
      ..style = PaintingStyle.fill;
    final worldStep = step / math.max(0.25, scale);
    for (double y = bounds.top; y < bounds.bottom; y += step) {
      final wy = y / math.max(0.25, scale);
      for (double x = bounds.left; x < bounds.right; x += step) {
        final wx = x / math.max(0.25, scale);
        final tooth = CapyPaperTooth.sample(
          texture,
          wx * 0.85,
          wy * 0.85,
          scale: math.max(0.5, worldStep * 0.25),
        );
        if (tooth < 0.44) {
          canvas.drawRect(
            Rect.fromLTWH(x, y, step * 0.68, step * 0.68),
            grainPaint,
          );
        }
      }
    }
    canvas.restore();
  }

  /// Paints a single 2D canvas stroke or dot using the selected Paint Brush
  /// [mode], [blendMode], and [grain] in scaled coordinates (`safeScale`).
  static void paintStroke(
    Canvas canvas, {
    required List<Offset> points,
    List<CanvasBrushPoint> inputPoints = const [],
    required Feather3DPaintMode mode,
    Feather3DPaintBlendMode blendMode = Feather3DPaintBlendMode.spectral,
    CapyPaperTexture grain = CapyPaperTexture.none,
    required Color strokeColor,
    required double strokeWidth,
    required double opacity,
    required double safeScale,
    Color paperColor = Colors.white,
  }) {
    if (points.isEmpty) return;

    final a = opacity.clamp(0.05, 1.0);
    final w = math.max(1.8, strokeWidth * safeScale);
    final blend = _resolveBlendMode(blendMode);
    final resolvedGrain = grain != CapyPaperTexture.none
        ? grain
        : switch (mode) {
            Feather3DPaintMode.watercolor => CapyPaperTexture.roughWatercolor,
            Feather3DPaintMode.gouache => CapyPaperTexture.cottonRag,
            Feather3DPaintMode.oilWet => CapyPaperTexture.heavyCanvas,
            _ => CapyPaperTexture.none,
          };

    final isSingleDot =
        points.length == 1 ||
        (points.length == 2 && (points.first - points.last).distance < 0.6);

    if (isSingleDot) {
      _paintDot(
        canvas,
        center: points.first * safeScale,
        radius: math.max(2.0, w * 0.62),
        mode: mode,
        blend: blend,
        grain: resolvedGrain,
        color: strokeColor,
        alpha: a,
        safeScale: safeScale,
        paperColor: paperColor,
      );
      return;
    }

    final path = _buildSmoothScaledPath(points, safeScale);

    switch (mode) {
      case Feather3DPaintMode.pigment:
        final ribbon = _buildTaperedRibbon(
          points,
          inputPoints,
          w * 0.62,
          safeScale,
        );
        canvas.drawPath(
          ribbon,
          Paint()
            ..color = strokeColor.withValues(alpha: (a * 0.32).clamp(0.05, 0.6))
            ..maskFilter = MaskFilter.blur(
              BlurStyle.normal,
              (w * 0.14).clamp(0.8, 4.5),
            )
            ..blendMode = blend,
        );
        canvas.drawPath(
          ribbon,
          Paint()
            ..color = strokeColor.withValues(alpha: (a * 0.92).clamp(0.1, 1.0))
            ..style = PaintingStyle.fill
            ..blendMode = blend,
        );
        _paintGrainSpeckles(
          canvas,
          ribbon,
          resolvedGrain,
          paperColor,
          safeScale,
        );

      case Feather3DPaintMode.oilWet:
        final ribbon = _buildTaperedRibbon(
          points,
          inputPoints,
          w * 0.68,
          safeScale,
        );
        final carryHue = (HSLColor.fromColor(strokeColor).hue + 18) % 360;
        final tailColor = SpectralPigmentMixer.mix(
          strokeColor,
          HSLColor.fromAHSL(1.0, carryHue, 0.62, 0.48).toColor(),
          0.18,
        );
        canvas.drawPath(
          ribbon,
          Paint()
            ..shader = ui.Gradient.linear(
              points.first * safeScale,
              points.last * safeScale,
              [
                strokeColor.withValues(alpha: (a * 0.96).clamp(0.1, 1.0)),
                tailColor.withValues(alpha: (a * 0.94).clamp(0.1, 1.0)),
              ],
            )
            ..blendMode = blend,
        );
        // Impasto bristle grooves and specular oil highlight ridge
        for (final dy in [-w * 0.24, w * 0.22]) {
          final shifted = [
            for (final p in points) p + Offset(0, dy / safeScale),
          ];
          canvas.drawPath(
            _buildSmoothScaledPath(shifted, safeScale),
            Paint()
              ..color = Color.lerp(
                strokeColor,
                Colors.black,
                0.24,
              )!.withValues(alpha: (a * 0.26).clamp(0.04, 0.45))
              ..style = PaintingStyle.stroke
              ..strokeCap = StrokeCap.round
              ..strokeWidth = (w * 0.14).clamp(0.9, 5.0),
          );
        }
        final ridge = [
          for (final p in points) p - Offset(0, (w * 0.15) / safeScale),
        ];
        canvas.drawPath(
          _buildSmoothScaledPath(ridge, safeScale),
          Paint()
            ..color = Color.lerp(
              strokeColor,
              Colors.white,
              0.42,
            )!.withValues(alpha: (a * 0.44).clamp(0.06, 0.65))
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = (w * 0.16).clamp(1.0, 6.0),
        );
        _paintGrainSpeckles(
          canvas,
          ribbon,
          resolvedGrain,
          paperColor,
          safeScale,
        );

      case Feather3DPaintMode.watercolor:
        final ribbon = _buildTaperedRibbon(
          points,
          inputPoints,
          w * 0.82,
          safeScale,
        );
        final edgeCol = Color.lerp(strokeColor, const Color(0xFF0F172A), 0.26)!;
        // Soft bleed halo
        canvas.drawPath(
          ribbon,
          Paint()
            ..color = strokeColor.withValues(alpha: (a * 0.2).clamp(0.04, 0.4))
            ..maskFilter = MaskFilter.blur(
              BlurStyle.normal,
              (w * 0.24).clamp(1.4, 9.0),
            )
            ..blendMode = blend,
        );
        // Translucent wash fill
        canvas.drawPath(
          ribbon,
          Paint()
            ..color = strokeColor.withValues(
              alpha: (a * 0.44).clamp(0.08, 0.72),
            )
            ..style = PaintingStyle.fill
            ..blendMode = blend,
        );
        _paintGrainSpeckles(
          canvas,
          ribbon,
          resolvedGrain,
          paperColor,
          safeScale,
        );
        // Dried wet-edge pigment border
        canvas.drawPath(
          ribbon,
          Paint()
            ..color = edgeCol.withValues(alpha: (a * 0.46).clamp(0.08, 0.68))
            ..style = PaintingStyle.stroke
            ..strokeWidth = (w * 0.1).clamp(1.0, 2.8)
            ..blendMode = blend,
        );

      case Feather3DPaintMode.gouache:
        final ribbon = _buildTaperedRibbon(
          points,
          inputPoints,
          w * 0.66,
          safeScale,
          flatCaps: true,
        );
        final velvety = Color.lerp(strokeColor, Colors.white, 0.05)!;
        canvas.drawPath(
          ribbon,
          Paint()
            ..color = velvety.withValues(alpha: (a * 0.96).clamp(0.1, 1.0))
            ..style = PaintingStyle.fill
            ..blendMode = blend,
        );
        _paintGrainSpeckles(
          canvas,
          ribbon,
          resolvedGrain,
          paperColor,
          safeScale,
        );

      case Feather3DPaintMode.acrylic:
        final hsl = HSLColor.fromColor(strokeColor);
        final vivid = hsl
            .withSaturation((hsl.saturation * 1.12).clamp(0.0, 1.0))
            .toColor();
        final ribbon = _buildTaperedRibbon(
          points,
          inputPoints,
          w * 0.66,
          safeScale,
        );
        canvas.drawPath(
          ribbon,
          Paint()
            ..color = vivid.withValues(alpha: (a * 0.96).clamp(0.1, 1.0))
            ..style = PaintingStyle.fill
            ..blendMode = blend,
        );
        final sheen = [
          for (final p in points) p - Offset(0, (w * 0.16) / safeScale),
        ];
        canvas.drawPath(
          _buildSmoothScaledPath(sheen, safeScale),
          Paint()
            ..color = Colors.white.withValues(
              alpha: (a * 0.24).clamp(0.04, 0.4),
            )
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = (w * 0.15).clamp(0.9, 5.0),
        );
        _paintGrainSpeckles(
          canvas,
          ribbon,
          resolvedGrain,
          paperColor,
          safeScale,
        );

      case Feather3DPaintMode.airbrush:
        final outerBlur = (w * 0.44).clamp(2.2, 26.0);
        final midBlur = (w * 0.22).clamp(1.2, 13.0);
        canvas.drawPath(
          path,
          Paint()
            ..color = strokeColor.withValues(alpha: (a * 0.24).clamp(0.04, 0.5))
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..strokeWidth = w * 1.85
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, outerBlur)
            ..blendMode = blend,
        );
        canvas.drawPath(
          path,
          Paint()
            ..color = strokeColor.withValues(
              alpha: (a * 0.42).clamp(0.06, 0.72),
            )
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..strokeWidth = w * 1.05
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, midBlur)
            ..blendMode = blend,
        );
        canvas.drawPath(
          path,
          Paint()
            ..color = strokeColor.withValues(
              alpha: (a * 0.52).clamp(0.08, 0.85),
            )
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..strokeWidth = w * 0.45
            ..blendMode = blend,
        );

      case Feather3DPaintMode.wetSmudge:
        final softBlur = (w * 0.34).clamp(1.8, 16.0);
        canvas.drawPath(
          path,
          Paint()
            ..color = strokeColor.withValues(
              alpha: (a * 0.34).clamp(0.06, 0.65),
            )
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..strokeWidth = w * 1.35
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, softBlur)
            ..blendMode = BlendMode.softLight,
        );
        canvas.drawPath(
          path,
          Paint()
            ..color = strokeColor.withValues(
              alpha: (a * 0.28).clamp(0.05, 0.55),
            )
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..strokeWidth = w * 0.72
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, softBlur * 0.5)
            ..blendMode = blend,
        );

      case Feather3DPaintMode.dodgeLight:
        final warmLight = Color.lerp(
          strokeColor,
          const Color(0xFFFFF8E1),
          0.72,
        )!;
        canvas.drawPath(
          path,
          Paint()
            ..color = warmLight.withValues(alpha: (a * 0.42).clamp(0.08, 0.78))
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..strokeWidth = w * 1.45
            ..maskFilter = MaskFilter.blur(
              BlurStyle.normal,
              (w * 0.3).clamp(1.8, 14.0),
            )
            ..blendMode = BlendMode.screen,
        );
        canvas.drawPath(
          path,
          Paint()
            ..color = Colors.white.withValues(
              alpha: (a * 0.36).clamp(0.06, 0.65),
            )
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..strokeWidth = w * 0.55
            ..blendMode = BlendMode.screen,
        );

      case Feather3DPaintMode.burnShadow:
        final deepShade = Color.lerp(
          strokeColor,
          const Color(0xFF0B132B),
          0.68,
        )!;
        canvas.drawPath(
          path,
          Paint()
            ..color = deepShade.withValues(alpha: (a * 0.46).clamp(0.08, 0.82))
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..strokeWidth = w * 1.35
            ..maskFilter = MaskFilter.blur(
              BlurStyle.normal,
              (w * 0.28).clamp(1.6, 12.0),
            )
            ..blendMode = BlendMode.multiply,
        );

      case Feather3DPaintMode.colorize:
        canvas.drawPath(
          path,
          Paint()
            ..color = strokeColor.withValues(alpha: (a * 0.68).clamp(0.1, 0.92))
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..strokeWidth = w * 1.25
            ..maskFilter = MaskFilter.blur(
              BlurStyle.normal,
              (w * 0.12).clamp(0.6, 4.0),
            )
            ..blendMode = BlendMode.color,
        );

      case Feather3DPaintMode.bucketFill:
        final closed = Path.from(path)..close();
        canvas.drawPath(
          closed,
          Paint()
            ..color = strokeColor.withValues(alpha: (a * 0.92).clamp(0.1, 1.0))
            ..style = PaintingStyle.fill
            ..blendMode = blend,
        );
        _paintGrainSpeckles(
          canvas,
          closed,
          resolvedGrain,
          paperColor,
          safeScale,
        );
        canvas.drawPath(
          closed,
          Paint()
            ..color = strokeColor.withValues(alpha: a)
            ..style = PaintingStyle.stroke
            ..strokeJoin = StrokeJoin.round
            ..strokeWidth = (w * 0.22).clamp(1.0, 4.0)
            ..blendMode = blend,
        );

      case Feather3DPaintMode.gradient:
        final hsl = HSLColor.fromColor(strokeColor);
        final endColor = hsl
            .withHue((hsl.hue + 48) % 360)
            .withLightness((hsl.lightness + 0.16).clamp(0.22, 0.86))
            .toColor();
        final startPt = points.first * safeScale;
        final endPt = points.last * safeScale;
        final effectiveEnd = (endPt - startPt).distance < 1.0
            ? startPt + Offset(w * 2.0, 0)
            : endPt;
        final ribbon = _buildTaperedRibbon(
          points,
          inputPoints,
          w * 0.78,
          safeScale,
          flatCaps: true,
        );
        canvas.drawPath(
          ribbon,
          Paint()
            ..shader = ui.Gradient.linear(startPt, effectiveEnd, [
              strokeColor.withValues(alpha: a),
              endColor.withValues(alpha: (a * 0.92).clamp(0.1, 1.0)),
            ])
            ..blendMode = blend,
        );
        _paintGrainSpeckles(
          canvas,
          ribbon,
          resolvedGrain,
          paperColor,
          safeScale,
        );
    }
  }

  static void _paintDot(
    Canvas canvas, {
    required Offset center,
    required double radius,
    required Feather3DPaintMode mode,
    required BlendMode blend,
    required CapyPaperTexture grain,
    required Color color,
    required double alpha,
    required double safeScale,
    required Color paperColor,
  }) {
    final oval = Path()
      ..addOval(Rect.fromCircle(center: center, radius: radius));
    switch (mode) {
      case Feather3DPaintMode.airbrush:
        canvas.drawCircle(
          center,
          radius * 1.45,
          Paint()
            ..color = color.withValues(alpha: (alpha * 0.45).clamp(0.06, 0.75))
            ..maskFilter = MaskFilter.blur(
              BlurStyle.normal,
              (radius * 0.65).clamp(1.6, 18.0),
            )
            ..blendMode = blend,
        );
      case Feather3DPaintMode.watercolor:
        canvas.drawCircle(
          center,
          radius * 1.2,
          Paint()
            ..color = color.withValues(alpha: (alpha * 0.44).clamp(0.08, 0.72))
            ..blendMode = blend,
        );
        canvas.drawCircle(
          center,
          radius * 1.2,
          Paint()
            ..color = Color.lerp(
              color,
              const Color(0xFF0F172A),
              0.26,
            )!.withValues(alpha: (alpha * 0.48).clamp(0.08, 0.68))
            ..style = PaintingStyle.stroke
            ..strokeWidth = (radius * 0.16).clamp(1.0, 2.6),
        );
      case Feather3DPaintMode.dodgeLight:
        canvas.drawCircle(
          center,
          radius * 1.3,
          Paint()
            ..color = Color.lerp(
              color,
              const Color(0xFFFFF8E1),
              0.72,
            )!.withValues(alpha: (alpha * 0.55).clamp(0.1, 0.85))
            ..maskFilter = MaskFilter.blur(
              BlurStyle.normal,
              (radius * 0.45).clamp(1.5, 10.0),
            )
            ..blendMode = BlendMode.screen,
        );
      case Feather3DPaintMode.burnShadow:
        canvas.drawCircle(
          center,
          radius * 1.25,
          Paint()
            ..color = Color.lerp(
              color,
              const Color(0xFF0B132B),
              0.68,
            )!.withValues(alpha: (alpha * 0.55).clamp(0.1, 0.85))
            ..maskFilter = MaskFilter.blur(
              BlurStyle.normal,
              (radius * 0.42).clamp(1.5, 10.0),
            )
            ..blendMode = BlendMode.multiply,
        );
      case Feather3DPaintMode.colorize:
        canvas.drawCircle(
          center,
          radius * 1.2,
          Paint()
            ..color = color.withValues(alpha: (alpha * 0.7).clamp(0.1, 0.92))
            ..blendMode = BlendMode.color,
        );
      case Feather3DPaintMode.gradient:
        final hsl = HSLColor.fromColor(color);
        final endColor = hsl
            .withHue((hsl.hue + 48) % 360)
            .withLightness((hsl.lightness + 0.16).clamp(0.22, 0.86))
            .toColor();
        canvas.drawCircle(
          center,
          radius * 1.35,
          Paint()
            ..shader = ui.Gradient.radial(center, radius * 1.35, [
              color.withValues(alpha: alpha),
              endColor.withValues(alpha: alpha),
            ])
            ..blendMode = blend,
        );
      default:
        canvas.drawPath(
          oval,
          Paint()
            ..color = color.withValues(alpha: (alpha * 0.94).clamp(0.1, 1.0))
            ..style = PaintingStyle.fill
            ..blendMode = blend,
        );
        _paintGrainSpeckles(canvas, oval, grain, paperColor, safeScale);
    }
  }
}
