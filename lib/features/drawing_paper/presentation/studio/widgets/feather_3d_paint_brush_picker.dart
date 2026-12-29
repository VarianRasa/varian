import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/features/drawing_paper/domain/models/brush_engine_config.dart';
import 'package:varian/features/drawing_paper/domain/services/brush_engines/saier_capy_engine.dart';
import 'package:varian/features/drawing_paper/domain/services/feather_3d_paint_engine.dart';

/// Filter categories for the 3D Paint Brush library grid.
enum Feather3DPaintCategory {
  media('Media'),
  tone('Tone'),
  fill('Fill');

  final String label;
  const Feather3DPaintCategory(this.label);
}

Feather3DPaintCategory categoryForPaintMode(Feather3DPaintMode mode) =>
    switch (mode) {
      Feather3DPaintMode.pigment ||
      Feather3DPaintMode.oilWet ||
      Feather3DPaintMode.watercolor ||
      Feather3DPaintMode.gouache ||
      Feather3DPaintMode.acrylic ||
      Feather3DPaintMode.airbrush => Feather3DPaintCategory.media,
      Feather3DPaintMode.wetSmudge ||
      Feather3DPaintMode.dodgeLight ||
      Feather3DPaintMode.burnShadow ||
      Feather3DPaintMode.colorize => Feather3DPaintCategory.tone,
      Feather3DPaintMode.bucketFill ||
      Feather3DPaintMode.gradient => Feather3DPaintCategory.fill,
    };

/// Renders a live, canvas-faithful visual stroke or effect preview for any
/// [Feather3DPaintMode], responding to paint color, stroke width, Flat vs
/// 3D Tube profile, surface grain, blend mode, and PBR surface channel.
class Feather3DPaintStrokePreviewPainter extends CustomPainter {
  final Feather3DPaintMode mode;
  final Color paintColor;
  final Color surfaceColor;
  final Color fallbackInkColor;
  final double strokeWidth;
  final bool flatStrokeMode;
  final CapyPaperTexture grain;
  final Feather3DPbrChannel pbrChannel;
  final Feather3DPaintBlendMode blendMode;
  final bool showBackdropReference;

  const Feather3DPaintStrokePreviewPainter({
    required this.mode,
    required this.paintColor,
    required this.surfaceColor,
    required this.fallbackInkColor,
    this.strokeWidth = 6.0,
    this.flatStrokeMode = true,
    this.grain = CapyPaperTexture.none,
    this.pbrChannel = Feather3DPbrChannel.albedo,
    this.blendMode = Feather3DPaintBlendMode.spectral,
    this.showBackdropReference = false,
  });

  Color _resolveVisiblePaintColor() {
    final bgLum = surfaceColor.computeLuminance();
    final inkLum = paintColor.computeLuminance();
    final contrast =
        (math.max(bgLum, inkLum) + 0.05) / (math.min(bgLum, inkLum) + 0.05);
    if (contrast >= 2.0) return paintColor;
    return Color.lerp(paintColor, fallbackInkColor, 0.55)!;
  }

  List<Offset> _sampleSCurve(Size size, {int steps = 28}) {
    final padX = (size.width * 0.1).clamp(7.0, 14.0);
    final usableW = math.max(12.0, size.width - padX * 2);
    final midY = size.height * 0.5;
    final amp = (size.height * 0.24).clamp(3.0, 10.5);
    return List<Offset>.generate(steps, (i) {
      final t = i / (steps - 1);
      final x = padX + usableW * t;
      final y = midY - math.sin(t * math.pi * 2.0) * amp;
      return Offset(x, y);
    });
  }

  Path _smoothPath(List<Offset> pts) {
    final path = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (var i = 1; i < pts.length - 1; i++) {
      final mid = Offset(
        (pts[i].dx + pts[i + 1].dx) * 0.5,
        (pts[i].dy + pts[i + 1].dy) * 0.5,
      );
      path.quadraticBezierTo(pts[i].dx, pts[i].dy, mid.dx, mid.dy);
    }
    path.lineTo(pts.last.dx, pts.last.dy);
    return path;
  }

  Path _taperedRibbonPath(
    List<Offset> pts,
    double maxHalfWidth, {
    bool flatCaps = false,
  }) {
    final n = pts.length;
    final left = <Offset>[];
    final right = <Offset>[];
    for (var i = 0; i < n; i++) {
      final t = i / (n - 1);
      final tan = i == 0
          ? pts[1] - pts[0]
          : i == n - 1
          ? pts[n - 1] - pts[n - 2]
          : pts[i + 1] - pts[i - 1];
      final len = tan.distance;
      final normal = len > 1e-4
          ? Offset(-tan.dy / len, tan.dx / len)
          : const Offset(0, -1);
      final taper = flatCaps
          ? (0.76 + 0.24 * math.sin(t * math.pi))
          : (0.34 + 0.66 * math.pow(math.sin(t * math.pi), 0.55));
      final hw = math.max(0.8, maxHalfWidth * taper);
      left.add(pts[i] + normal * hw);
      right.add(pts[i] - normal * hw);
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

  void _paintGrainOverlay(
    Canvas canvas,
    Size size,
    Path clipPath,
    CapyPaperTexture texture,
  ) {
    if (texture == CapyPaperTexture.none) return;
    canvas.save();
    canvas.clipPath(clipPath);
    final isDarkBg = surfaceColor.computeLuminance() < 0.35;
    final lightDot = Paint()
      ..color = (isDarkBg ? Colors.black : Colors.white).withValues(alpha: 0.26)
      ..style = PaintingStyle.fill;
    final step = size.height > 32 ? 2.6 : 2.3;
    for (double y = 1.0; y < size.height - 1.0; y += step) {
      for (double x = 2.0; x < size.width - 2.0; x += step) {
        final tooth = CapyPaperTooth.sample(
          texture,
          x * 1.45,
          y * 1.45,
          scale: 1.0,
        );
        if (tooth < 0.44) {
          canvas.drawRect(
            Rect.fromLTWH(x, y, step * 0.72, step * 0.72),
            lightDot,
          );
        }
      }
    }
    canvas.restore();
  }

  void _paintTubeShading(
    Canvas canvas,
    List<Offset> pts,
    double width,
    Color base,
  ) {
    if (flatStrokeMode) return;
    final shiftedDown = [for (final p in pts) p + Offset(0, width * 0.16)];
    final shiftedUp = [for (final p in pts) p - Offset(0, width * 0.17)];
    canvas.drawPath(
      _smoothPath(shiftedDown),
      Paint()
        ..color = const Color(0xFF020817).withValues(alpha: 0.26)
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = (width * 0.34).clamp(1.2, 4.5),
    );
    canvas.drawPath(
      _smoothPath(shiftedUp),
      Paint()
        ..color = Color.lerp(base, Colors.white, 0.72)!.withValues(alpha: 0.56)
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = (width * 0.24).clamp(1.0, 3.4),
    );
  }

  void _paintPbrChannelOverlay(
    Canvas canvas,
    Size size,
    List<Offset> pts,
    Path ribbon,
    double width,
    Color base,
  ) {
    if (pbrChannel == Feather3DPbrChannel.albedo) return;
    switch (pbrChannel) {
      case Feather3DPbrChannel.albedo:
        return;
      case Feather3DPbrChannel.roughness:
        // Show crisp half-matte vs glossy sheen contrast along the stroke.
        canvas.save();
        canvas.clipPath(ribbon);
        final sheen = Paint()
          ..shader = ui.Gradient.linear(
            Offset(0, 0),
            Offset(size.width, 0),
            [
              Colors.white.withValues(alpha: 0.0),
              Colors.white.withValues(alpha: 0.36),
              Colors.white.withValues(alpha: 0.05),
            ],
            const [0.0, 0.65, 1.0],
          );
        canvas.drawRect(Offset.zero & size, sheen);
        canvas.restore();
      case Feather3DPbrChannel.metallic:
        canvas.save();
        canvas.clipPath(ribbon);
        final chrome = Paint()
          ..shader = ui.Gradient.linear(
            Offset(0, 0),
            Offset(0, size.height),
            [
              const Color(0xFF0F172A).withValues(alpha: 0.45),
              Colors.white.withValues(alpha: 0.78),
              base.withValues(alpha: 0.35),
              const Color(0xFF020817).withValues(alpha: 0.52),
            ],
            const [0.0, 0.34, 0.62, 1.0],
          );
        canvas.drawRect(Offset.zero & size, chrome);
        canvas.restore();
      case Feather3DPbrChannel.emissive:
        final strokePath = _smoothPath(pts);
        canvas.drawPath(
          strokePath,
          Paint()
            ..color = base.withValues(alpha: 0.45)
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = width * 1.45
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.5),
        );
        canvas.drawPath(
          strokePath,
          Paint()
            ..color = Color.lerp(base, Colors.white, 0.65)!
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = (width * 0.42).clamp(1.2, 4.0),
        );
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    canvas.save();
    canvas.clipRect(Offset.zero & size);

    final base = _resolveVisiblePaintColor();
    final isDarkBg = surfaceColor.computeLuminance() < 0.35;
    final pts = _sampleSCurve(size);
    final curvePath = _smoothPath(pts);
    final w = strokeWidth.clamp(3.2, size.height * 0.44);
    final resolvedGrain = grain != CapyPaperTexture.none
        ? grain
        : switch (mode) {
            Feather3DPaintMode.watercolor => CapyPaperTexture.roughWatercolor,
            Feather3DPaintMode.gouache => CapyPaperTexture.cottonRag,
            Feather3DPaintMode.oilWet => CapyPaperTexture.heavyCanvas,
            _ => CapyPaperTexture.none,
          };

    // Subtle under-swatch on the live preview so blend & translucency read clearly.
    if (showBackdropReference &&
        mode != Feather3DPaintMode.dodgeLight &&
        mode != Feather3DPaintMode.burnShadow &&
        mode != Feather3DPaintMode.colorize &&
        mode != Feather3DPaintMode.bucketFill &&
        mode != Feather3DPaintMode.gradient) {
      final underColor = HSLColor.fromColor(base)
          .withHue((HSLColor.fromColor(base).hue + 145) % 360)
          .withSaturation(0.45)
          .withLightness(isDarkBg ? 0.36 : 0.72)
          .toColor();
      final bandRect = RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(size.width * 0.5, size.height * 0.5),
          width: size.width * 0.24,
          height: size.height * 0.68,
        ),
        const Radius.circular(4),
      );
      canvas.drawRRect(
        bandRect,
        Paint()..color = underColor.withValues(alpha: 0.42),
      );
    }

    final compositeBlend = switch (blendMode) {
      Feather3DPaintBlendMode.multiply => BlendMode.multiply,
      Feather3DPaintBlendMode.screen => BlendMode.screen,
      Feather3DPaintBlendMode.overlay => BlendMode.overlay,
      Feather3DPaintBlendMode.hue => BlendMode.hue,
      _ => BlendMode.srcOver,
    };

    switch (mode) {
      case Feather3DPaintMode.pigment:
        final ribbon = _taperedRibbonPath(pts, w * 0.52);
        canvas.drawPath(
          ribbon,
          Paint()
            ..color = base.withValues(alpha: 0.34)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.8),
        );
        canvas.drawPath(
          ribbon,
          Paint()
            ..color = base.withValues(alpha: 0.92)
            ..blendMode = showBackdropReference
                ? compositeBlend
                : BlendMode.srcOver,
        );
        _paintGrainOverlay(canvas, size, ribbon, resolvedGrain);
        _paintTubeShading(canvas, pts, w, base);
        _paintPbrChannelOverlay(canvas, size, pts, ribbon, w, base);

      case Feather3DPaintMode.oilWet:
        final ribbon = _taperedRibbonPath(pts, w * 0.58);
        final carryHue = (HSLColor.fromColor(base).hue + 42) % 360;
        final carried = SpectralPigmentMixer.mix(
          base,
          HSLColor.fromAHSL(1.0, carryHue, 0.72, 0.52).toColor(),
          0.38,
        );
        canvas.drawPath(
          ribbon,
          Paint()
            ..shader = ui.Gradient.linear(
              pts.first,
              pts.last,
              [base, base, carried],
              const [0.0, 0.52, 1.0],
            )
            ..blendMode = showBackdropReference
                ? compositeBlend
                : BlendMode.srcOver,
        );
        // Impasto bristle tracks and wet specular ridge
        for (final dy in [-w * 0.22, w * 0.2]) {
          final track = [for (final p in pts) p + Offset(0, dy)];
          canvas.drawPath(
            _smoothPath(track),
            Paint()
              ..color = Color.lerp(
                base,
                Colors.black,
                0.24,
              )!.withValues(alpha: 0.28)
              ..style = PaintingStyle.stroke
              ..strokeCap = StrokeCap.round
              ..strokeWidth = (w * 0.13).clamp(0.7, 1.8),
          );
        }
        final ridge = [for (final p in pts) p - Offset(0, w * 0.14)];
        canvas.drawPath(
          _smoothPath(ridge),
          Paint()
            ..color = Color.lerp(
              base,
              Colors.white,
              0.48,
            )!.withValues(alpha: 0.52)
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = (w * 0.16).clamp(0.8, 2.2),
        );
        _paintGrainOverlay(canvas, size, ribbon, resolvedGrain);
        _paintTubeShading(canvas, pts, w, base);
        _paintPbrChannelOverlay(canvas, size, pts, ribbon, w, base);

      case Feather3DPaintMode.watercolor:
        final ribbon = _taperedRibbonPath(pts, w * 0.66);
        final edgeCol = Color.lerp(base, const Color(0xFF0F172A), 0.28)!;
        // Soft bleed bloom behind wash
        canvas.drawPath(
          ribbon,
          Paint()
            ..color = base.withValues(alpha: 0.22)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.6),
        );
        // Translucent layered wash
        canvas.drawPath(
          ribbon,
          Paint()
            ..color = base.withValues(alpha: 0.44)
            ..blendMode = showBackdropReference
                ? compositeBlend
                : BlendMode.srcOver,
        );
        // Pigment pooling blooms inside wash
        canvas.drawCircle(
          pts[pts.length ~/ 3],
          w * 0.52,
          Paint()
            ..color = base.withValues(alpha: 0.2)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.0),
        );
        canvas.drawCircle(
          pts[(pts.length * 2) ~/ 3],
          w * 0.44,
          Paint()
            ..color = base.withValues(alpha: 0.24)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.8),
        );
        _paintGrainOverlay(canvas, size, ribbon, resolvedGrain);
        // Characteristic dark dried watercolor edge line
        canvas.drawPath(
          ribbon,
          Paint()
            ..color = edgeCol.withValues(alpha: 0.52)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.15,
        );
        _paintTubeShading(canvas, pts, w, base);
        _paintPbrChannelOverlay(canvas, size, pts, ribbon, w, base);

      case Feather3DPaintMode.gouache:
        final ribbon = _taperedRibbonPath(pts, w * 0.56, flatCaps: true);
        final velvety = Color.lerp(base, Colors.white, 0.06)!;
        canvas.drawPath(
          ribbon,
          Paint()
            ..color = velvety.withValues(alpha: 0.96)
            ..blendMode = showBackdropReference
                ? compositeBlend
                : BlendMode.srcOver,
        );
        _paintGrainOverlay(canvas, size, ribbon, resolvedGrain);
        _paintTubeShading(canvas, pts, w, velvety);
        _paintPbrChannelOverlay(canvas, size, pts, ribbon, w, velvety);

      case Feather3DPaintMode.acrylic:
        final hsl = HSLColor.fromColor(base);
        final vivid = hsl
            .withSaturation((hsl.saturation * 1.14).clamp(0.0, 1.0))
            .toColor();
        final ribbon = _taperedRibbonPath(pts, w * 0.56);
        canvas.drawPath(
          ribbon,
          Paint()
            ..color = vivid.withValues(alpha: 0.96)
            ..blendMode = showBackdropReference
                ? compositeBlend
                : BlendMode.srcOver,
        );
        // Crisp satin sheen stripe
        final sheenPts = [for (final p in pts) p - Offset(0, w * 0.16)];
        canvas.drawPath(
          _smoothPath(sheenPts),
          Paint()
            ..color = Colors.white.withValues(alpha: 0.3)
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = (w * 0.16).clamp(0.8, 2.0),
        );
        _paintGrainOverlay(canvas, size, ribbon, resolvedGrain);
        _paintTubeShading(canvas, pts, w, vivid);
        _paintPbrChannelOverlay(canvas, size, pts, ribbon, w, vivid);

      case Feather3DPaintMode.airbrush:
        final ribbon = _taperedRibbonPath(pts, w * 0.68);
        canvas.drawPath(
          curvePath,
          Paint()
            ..color = base.withValues(alpha: 0.24)
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = w * 1.65
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.8),
        );
        canvas.drawPath(
          curvePath,
          Paint()
            ..color = base.withValues(alpha: 0.42)
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = w * 1.0
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.4),
        );
        canvas.drawPath(
          curvePath,
          Paint()
            ..color = base.withValues(alpha: 0.54)
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = w * 0.46
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.9),
        );
        // Subtle deterministic overspray mist dots
        final mistPaint = Paint()..color = base.withValues(alpha: 0.28);
        for (var i = 0; i < pts.length; i += 2) {
          final p = pts[i];
          final ang = i * 2.399;
          final dist = (w * 0.65) + (i % 3) * 1.6;
          canvas.drawCircle(
            p + Offset(math.cos(ang) * dist, math.sin(ang) * dist * 0.65),
            0.75,
            mistPaint,
          );
        }
        _paintPbrChannelOverlay(canvas, size, pts, ribbon, w, base);

      case Feather3DPaintMode.wetSmudge:
        final secondHue = (HSLColor.fromColor(base).hue + 150) % 360;
        final partner = HSLColor.fromAHSL(
          1.0,
          secondHue,
          0.62,
          isDarkBg ? 0.56 : 0.48,
        ).toColor();
        final mixedMid = SpectralPigmentMixer.mix(base, partner, 0.5);
        final rect = RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(size.width * 0.5, size.height * 0.5),
            width: size.width * 0.78,
            height: (size.height * 0.56).clamp(11.0, 22.0),
          ),
          const Radius.circular(6),
        );
        canvas.drawRRect(
          rect,
          Paint()
            ..shader = ui.Gradient.linear(
              Offset(rect.left, rect.top),
              Offset(rect.right, rect.top),
              [base, mixedMid, partner],
              const [0.0, 0.5, 1.0],
            ),
        );
        // Silky smudge wave pulling paint across the boundary
        canvas.drawPath(
          curvePath,
          Paint()
            ..shader = ui.Gradient.linear(
              pts.first,
              pts.last,
              [
                base.withValues(alpha: 0.92),
                mixedMid.withValues(alpha: 0.86),
                partner.withValues(alpha: 0.92),
              ],
              const [0.0, 0.5, 1.0],
            )
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = (w * 0.78).clamp(3.2, 8.5)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.6),
        );

      case Feather3DPaintMode.dodgeLight:
        final barRect = RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(size.width * 0.5, size.height * 0.5),
            width: size.width * 0.82,
            height: (size.height * 0.56).clamp(11.0, 22.0),
          ),
          const Radius.circular(5),
        );
        final barBase = Color.lerp(base, const Color(0xFF334155), 0.48)!;
        canvas.drawRRect(barRect, Paint()..color = barBase);
        canvas.save();
        canvas.clipRRect(barRect);
        canvas.drawPath(
          curvePath,
          Paint()
            ..color = const Color(0xFFFFF8E1).withValues(alpha: 0.78)
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = (w * 1.1).clamp(4.0, 12.0)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3.0),
        );
        canvas.drawPath(
          curvePath,
          Paint()
            ..color = Colors.white.withValues(alpha: 0.86)
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = (w * 0.42).clamp(1.6, 4.5),
        );
        canvas.restore();

      case Feather3DPaintMode.burnShadow:
        final barRect = RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(size.width * 0.5, size.height * 0.5),
            width: size.width * 0.82,
            height: (size.height * 0.56).clamp(11.0, 22.0),
          ),
          const Radius.circular(5),
        );
        final barBase = Color.lerp(
          base,
          const Color(0xFFE2E8F0),
          isDarkBg ? 0.28 : 0.46,
        )!;
        canvas.drawRRect(barRect, Paint()..color = barBase);
        canvas.save();
        canvas.clipRRect(barRect);
        canvas.drawPath(
          curvePath,
          Paint()
            ..color = const Color(0xFF0B132B).withValues(alpha: 0.78)
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = (w * 1.15).clamp(4.0, 12.0)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.8),
        );
        canvas.restore();

      case Feather3DPaintMode.colorize:
        final barRect = RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(size.width * 0.5, size.height * 0.5),
            width: size.width * 0.84,
            height: (size.height * 0.56).clamp(11.0, 22.0),
          ),
          const Radius.circular(5),
        );
        // Grayscale value ramp showing light-to-dark preservation
        canvas.drawRRect(
          barRect,
          Paint()
            ..shader = ui.Gradient.linear(
              Offset(barRect.left, barRect.top),
              Offset(barRect.right, barRect.top),
              const [
                Color(0xFF1E293B),
                Color(0xFF64748B),
                Color(0xFFCBD5E1),
                Color(0xFFF8FAFC),
              ],
              const [0.0, 0.35, 0.7, 1.0],
            ),
        );
        // Hue-recolored band over the middle preserving tonal values
        canvas.save();
        canvas.clipRRect(barRect);
        final tintRect = Rect.fromLTRB(
          barRect.left + barRect.width * 0.18,
          barRect.top,
          barRect.right - barRect.width * 0.18,
          barRect.bottom,
        );
        final hsl = HSLColor.fromColor(base);
        final darkTint = hsl
            .withSaturation(math.max(0.55, hsl.saturation))
            .withLightness(0.24)
            .toColor();
        final midTint = hsl
            .withSaturation(math.max(0.65, hsl.saturation))
            .withLightness(0.5)
            .toColor();
        final lightTint = hsl
            .withSaturation(math.max(0.55, hsl.saturation))
            .withLightness(0.76)
            .toColor();
        canvas.drawRect(
          tintRect,
          Paint()
            ..shader = ui.Gradient.linear(
              Offset(tintRect.left, tintRect.top),
              Offset(tintRect.right, tintRect.top),
              [darkTint, midTint, lightTint],
              const [0.0, 0.5, 1.0],
            ),
        );
        canvas.restore();

      case Feather3DPaintMode.bucketFill:
        final cx = size.width * 0.5;
        final cy = size.height * 0.5;
        final rx = (size.width * 0.32).clamp(14.0, 44.0);
        final ry = (size.height * 0.34).clamp(6.5, 14.5);
        final blob = Path()
          ..moveTo(cx - rx * 0.85, cy - ry * 0.3)
          ..cubicTo(
            cx - rx * 0.55,
            cy - ry * 1.15,
            cx + rx * 0.65,
            cy - ry * 1.05,
            cx + rx * 0.9,
            cy - ry * 0.15,
          )
          ..cubicTo(
            cx + rx * 1.05,
            cy + ry * 0.85,
            cx - rx * 0.15,
            cy + ry * 1.12,
            cx - rx * 0.78,
            cy + ry * 0.75,
          )
          ..cubicTo(
            cx - rx * 1.05,
            cy + ry * 0.52,
            cx - rx * 1.02,
            cy - ry * 0.02,
            cx - rx * 0.85,
            cy - ry * 0.3,
          )
          ..close();
        canvas.drawPath(
          blob,
          Paint()
            ..color = base.withValues(alpha: 0.94)
            ..style = PaintingStyle.fill,
        );
        _paintGrainOverlay(canvas, size, blob, resolvedGrain);
        canvas.drawPath(
          blob,
          Paint()
            ..color = Color.lerp(
              base,
              fallbackInkColor,
              0.35,
            )!.withValues(alpha: 0.55)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.0,
        );

      case Feather3DPaintMode.gradient:
        final barRect = RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(size.width * 0.5, size.height * 0.5),
            width: size.width * 0.84,
            height: (size.height * 0.54).clamp(10.0, 20.0),
          ),
          const Radius.circular(5),
        );
        final hsl = HSLColor.fromColor(base);
        final endColor = hsl
            .withHue((hsl.hue + 48) % 360)
            .withLightness((hsl.lightness + 0.18).clamp(0.25, 0.85))
            .toColor();
        canvas.drawRRect(
          barRect,
          Paint()
            ..shader = ui.Gradient.linear(
              Offset(barRect.left, barRect.top),
              Offset(barRect.right, barRect.top),
              [base, endColor],
            ),
        );
        // Subtle directional stop dots
        final stopStroke = Paint()
          ..color = Colors.white.withValues(alpha: 0.9)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1;
        final leftStop = Offset(barRect.left + 6, size.height * 0.5);
        final rightStop = Offset(barRect.right - 6, size.height * 0.5);
        canvas.drawLine(
          leftStop + const Offset(3, 0),
          rightStop - const Offset(3, 0),
          Paint()
            ..color = Colors.white.withValues(alpha: 0.55)
            ..strokeWidth = 0.9,
        );
        canvas.drawCircle(leftStop, 2.5, Paint()..color = base);
        canvas.drawCircle(leftStop, 2.5, stopStroke);
        canvas.drawCircle(rightStop, 2.5, Paint()..color = endColor);
        canvas.drawCircle(rightStop, 2.5, stopStroke);
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant Feather3DPaintStrokePreviewPainter old) =>
      old.mode != mode ||
      old.paintColor != paintColor ||
      old.surfaceColor != surfaceColor ||
      old.fallbackInkColor != fallbackInkColor ||
      old.strokeWidth != strokeWidth ||
      old.flatStrokeMode != flatStrokeMode ||
      old.grain != grain ||
      old.pbrChannel != pbrChannel ||
      old.blendMode != blendMode ||
      old.showBackdropReference != showBackdropReference;
}

/// Compact shaded material sphere icon for PBR surface channels
/// (`Color`, `Rough`, `Metal`, `Glow`).
class Feather3DPbrChannelOrbPainter extends CustomPainter {
  final Feather3DPbrChannel channel;
  final Color paintColor;
  final Color borderColor;

  const Feather3DPbrChannelOrbPainter({
    required this.channel,
    required this.paintColor,
    required this.borderColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width * 0.5, size.height * 0.5);
    final radius = (math.min(size.width, size.height) * 0.5) - 1.0;
    if (radius <= 1) return;

    switch (channel) {
      case Feather3DPbrChannel.albedo:
        canvas.drawCircle(
          center,
          radius,
          Paint()
            ..shader = ui.Gradient.radial(
              center + Offset(-radius * 0.28, -radius * 0.28),
              radius * 1.45,
              [
                Color.lerp(paintColor, Colors.white, 0.22)!,
                paintColor,
                Color.lerp(paintColor, const Color(0xFF0F172A), 0.26)!,
              ],
              const [0.0, 0.58, 1.0],
            ),
        );
      case Feather3DPbrChannel.roughness:
        // Left matte / right glossy split sphere
        final clip = Path()
          ..addOval(Rect.fromCircle(center: center, radius: radius));
        canvas.save();
        canvas.clipPath(clip);
        canvas.drawRect(
          Rect.fromLTWH(0, 0, size.width * 0.5, size.height),
          Paint()..color = const Color(0xFF94A3B8),
        );
        canvas.drawRect(
          Rect.fromLTWH(size.width * 0.5, 0, size.width * 0.5, size.height),
          Paint()
            ..shader = ui.Gradient.radial(
              center + Offset(radius * 0.24, -radius * 0.34),
              radius * 1.1,
              const [Colors.white, Color(0xFF475569), Color(0xFF0F172A)],
              const [0.0, 0.5, 1.0],
            ),
        );
        canvas.restore();
      case Feather3DPbrChannel.metallic:
        canvas.drawCircle(
          center,
          radius,
          Paint()
            ..shader = ui.Gradient.linear(
              Offset(center.dx - radius, center.dy - radius),
              Offset(center.dx + radius, center.dy + radius),
              const [
                Color(0xFF0F172A),
                Color(0xFFF8FAFC),
                Color(0xFF64748B),
                Color(0xFF020817),
              ],
              const [0.0, 0.34, 0.62, 1.0],
            ),
        );
      case Feather3DPbrChannel.emissive:
        canvas.drawCircle(
          center,
          radius + 1.0,
          Paint()
            ..color = paintColor.withValues(alpha: 0.45)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.2),
        );
        canvas.drawCircle(
          center,
          radius,
          Paint()
            ..shader = ui.Gradient.radial(
              center,
              radius,
              [
                Colors.white,
                Color.lerp(paintColor, Colors.white, 0.35)!,
                paintColor,
              ],
              const [0.0, 0.45, 1.0],
            ),
        );
    }

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = borderColor.withValues(alpha: 0.7)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.85,
    );
  }

  @override
  bool shouldRepaint(covariant Feather3DPbrChannelOrbPainter old) =>
      old.channel != channel ||
      old.paintColor != paintColor ||
      old.borderColor != borderColor;
}

/// Procedural surface grain preview swatch powered by [CapyPaperTooth].
class Feather3DSurfaceGrainPreviewPainter extends CustomPainter {
  final CapyPaperTexture texture;
  final Color inkColor;
  final Color surfaceColor;

  const Feather3DSurfaceGrainPreviewPainter({
    required this.texture,
    required this.inkColor,
    required this.surfaceColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    canvas.save();
    canvas.clipRRect(
      RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(4)),
    );

    canvas.drawRect(Offset.zero & size, Paint()..color = surfaceColor);

    if (texture == CapyPaperTexture.none) {
      // Smooth subtle studio sheen gradient for "Auto"
      canvas.drawRect(
        Offset.zero & size,
        Paint()
          ..shader = ui.Gradient.linear(
            Offset.zero,
            Offset(size.width, size.height),
            [
              inkColor.withValues(alpha: 0.04),
              inkColor.withValues(alpha: 0.14),
              inkColor.withValues(alpha: 0.04),
            ],
            const [0.0, 0.5, 1.0],
          ),
      );
      canvas.restore();
      return;
    }

    const cell = 2.5;
    for (double y = 0; y < size.height; y += cell) {
      for (double x = 0; x < size.width; x += cell) {
        final tooth = CapyPaperTooth.sample(
          texture,
          x * 1.5,
          y * 1.5,
          scale: 1.0,
        );
        final alpha = ((1.0 - tooth) * 0.42).clamp(0.03, 0.44);
        canvas.drawRect(
          Rect.fromLTWH(x, y, cell, cell),
          Paint()..color = inkColor.withValues(alpha: alpha),
        );
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant Feather3DSurfaceGrainPreviewPainter old) =>
      old.texture != texture ||
      old.inkColor != inkColor ||
      old.surfaceColor != surfaceColor;
}

/// Visual Paint Brush library picker styled to match Varian's Draw Brush
/// library (`CanvasBrushLibraryPicker`): live stroke preview strip, category
/// tabs, 2-column canvas-preview brush cards, material channel orbs, surface
/// grain swatches, and structured pigment blend grid.
class Feather3DPaintBrushPicker extends StatefulWidget {
  final Feather3DPaintMode activeMode;
  final Feather3DPbrChannel activePbrChannel;
  final Feather3DPaintBlendMode activeBlendMode;
  final CapyPaperTexture activeGrain;
  final Color paintColor;
  final double strokeWidth;
  final double opacity;
  final bool flatStrokeMode;
  final bool alphaLock;
  final bool hasMeshes;
  final bool show3DControls;
  final ValueChanged<Feather3DPaintMode> onSelectMode;
  final ValueChanged<Feather3DPbrChannel>? onSelectPbrChannel;
  final ValueChanged<Feather3DPaintBlendMode> onSelectBlendMode;
  final ValueChanged<CapyPaperTexture> onSelectGrain;
  final VoidCallback? onToggleAlphaLock;
  final VoidCallback? onSubdivideMeshes;

  const Feather3DPaintBrushPicker({
    super.key,
    required this.activeMode,
    this.activePbrChannel = Feather3DPbrChannel.albedo,
    required this.activeBlendMode,
    required this.activeGrain,
    required this.paintColor,
    required this.strokeWidth,
    required this.opacity,
    this.flatStrokeMode = true,
    this.alphaLock = false,
    this.hasMeshes = false,
    this.show3DControls = true,
    required this.onSelectMode,
    this.onSelectPbrChannel,
    required this.onSelectBlendMode,
    required this.onSelectGrain,
    this.onToggleAlphaLock,
    this.onSubdivideMeshes,
  });

  @override
  State<Feather3DPaintBrushPicker> createState() =>
      _Feather3DPaintBrushPickerState();
}

class _Feather3DPaintBrushPickerState extends State<Feather3DPaintBrushPicker> {
  Feather3DPaintCategory? _selectedCategory;

  static const List<(CapyPaperTexture, String)> _grainOptions = [
    (CapyPaperTexture.none, 'Auto'),
    (CapyPaperTexture.roughWatercolor, 'Watercolor'),
    (CapyPaperTexture.heavyCanvas, 'Canvas'),
    (CapyPaperTexture.linenWeave, 'Linen'),
    (CapyPaperTexture.stucco, 'Stucco'),
  ];

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final colorScheme = Theme.of(context).colorScheme;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final previewColor = widget.paintColor.withValues(
      alpha: widget.opacity.clamp(0.35, 1.0),
    );
    final previewStrokeWidth = (widget.strokeWidth * 0.42).clamp(4.2, 9.5);

    final filteredModes = Feather3DPaintMode.values
        .where(
          (mode) =>
              _selectedCategory == null ||
              categoryForPaintMode(mode) == _selectedCategory,
        )
        .toList(growable: false);

    Widget sectionHeading(String title, {String? trailing}) => Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: tokens.textMuted,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (trailing != null)
            Text(
              trailing,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: tokens.textMuted,
                fontSize: 10.5,
              ),
            ),
        ],
      ),
    );

    Widget hairlineDivider() => Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Divider(
        height: AppBorder.thin,
        thickness: AppBorder.thin,
        color: tokens.panelBorder,
      ),
    );

    return Column(
      key: const ValueKey('feather-3d-paint-bar'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        // 1. Live Canvas Stroke Preview
        sectionHeading(
          'Paint Brush',
          trailing: widget.show3DControls
              ? '${widget.activeMode.label} · ${widget.flatStrokeMode ? 'Flat' : '3D Tube'}'
              : widget.activeMode.label,
        ),
        Container(
          key: const ValueKey('feather-3d-paint-live-preview'),
          height: 44,
          decoration: BoxDecoration(
            color: tokens.panel,
            borderRadius: BorderRadius.circular(tokens.controlRadius),
            border: Border.all(
              color: tokens.panelBorder,
              width: AppBorder.thin,
            ),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(
              math.max(0, tokens.controlRadius - 1),
            ),
            child: CustomPaint(
              painter: Feather3DPaintStrokePreviewPainter(
                mode: widget.activeMode,
                paintColor: previewColor,
                surfaceColor: tokens.panel,
                fallbackInkColor: tokens.text,
                strokeWidth: previewStrokeWidth,
                flatStrokeMode: widget.flatStrokeMode,
                grain: widget.activeGrain,
                pbrChannel: widget.activePbrChannel,
                blendMode: widget.activeBlendMode,
                showBackdropReference: true,
              ),
              child: const SizedBox.expand(),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.xs),

        // 2. Category Filter Tabs (mirrors Draw Brush library tabs)
        SizedBox(
          height: 32,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _PaintCategoryTab(
                  key: const ValueKey('feather-3d-paint-cat-all'),
                  label: 'All ${Feather3DPaintMode.values.length}',
                  selected: _selectedCategory == null,
                  onTap: () => setState(() => _selectedCategory = null),
                ),
                for (final cat in Feather3DPaintCategory.values)
                  _PaintCategoryTab(
                    key: ValueKey('feather-3d-paint-cat-${cat.name}'),
                    label:
                        '${cat.label} ${Feather3DPaintMode.values.where((m) => categoryForPaintMode(m) == cat).length}',
                    selected: _selectedCategory == cat,
                    onTap: () => setState(() => _selectedCategory = cat),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.xs),

        // 3. Visual 2-Column Paint Brush Swatch Grid
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 276),
          child: GridView.builder(
            key: const ValueKey('feather-3d-paint-brush-grid'),
            shrinkWrap: true,
            primary: false,
            padding: EdgeInsets.zero,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisExtent: 64,
              mainAxisSpacing: 5,
              crossAxisSpacing: 5,
            ),
            itemCount: filteredModes.length,
            itemBuilder: (itemContext, index) {
              final mode = filteredModes[index];
              final selected = widget.activeMode == mode;
              final category = categoryForPaintMode(mode);
              return Tooltip(
                message: mode.description,
                waitDuration: const Duration(milliseconds: 300),
                child: Semantics(
                  button: true,
                  selected: selected,
                  label: '${mode.label}, ${category.label}',
                  child: UiPressable(
                    key: ValueKey('feather-3d-paint-mode-${mode.name}'),
                    borderRadius: BorderRadius.circular(tokens.controlRadius),
                    onTap: () => widget.onSelectMode(mode),
                    child: AnimatedContainer(
                      duration: disableAnimations
                          ? Duration.zero
                          : AppMotion.short,
                      curve: AppMotion.smoothCurve,
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm,
                        vertical: AppSpacing.xs,
                      ),
                      decoration: BoxDecoration(
                        color: selected
                            ? tokens.accent.withValues(alpha: 0.13)
                            : tokens.panel,
                        borderRadius: BorderRadius.circular(
                          tokens.controlRadius,
                        ),
                        border: Border.all(
                          color: selected ? tokens.accent : tokens.panelBorder,
                          width: AppBorder.thin,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            child: CustomPaint(
                              painter: Feather3DPaintStrokePreviewPainter(
                                mode: mode,
                                paintColor: previewColor,
                                surfaceColor: tokens.panel,
                                fallbackInkColor: tokens.text,
                                strokeWidth: previewStrokeWidth.clamp(4.4, 7.2),
                                flatStrokeMode: widget.flatStrokeMode,
                                grain: widget.activeGrain,
                              ),
                              child: const SizedBox.expand(),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Row(
                            children: [
                              if (selected) ...[
                                Icon(
                                  LucideIcons.check,
                                  size: 10,
                                  color: tokens.accent,
                                ),
                                const SizedBox(width: 3),
                              ],
                              Expanded(
                                child: Text(
                                  mode.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(itemContext)
                                      .textTheme
                                      .labelSmall
                                      ?.copyWith(
                                        fontSize: 10.5,
                                        fontWeight: selected
                                            ? FontWeight.w600
                                            : FontWeight.w500,
                                        color: selected
                                            ? tokens.text
                                            : tokens.textMuted,
                                      ),
                                ),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                category.label,
                                maxLines: 1,
                                style: Theme.of(itemContext)
                                    .textTheme
                                    .labelSmall
                                    ?.copyWith(
                                      fontSize: 8.5,
                                      color: tokens.textMuted,
                                    ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),

        if (widget.show3DControls) ...[
          hairlineDivider(),

          // 4. Surface Channel Material Orbs & Alpha Lock
          sectionHeading(
            'Surface Channel',
            trailing: widget.activePbrChannel.label,
          ),
          Row(
            children: [
              for (var i = 0; i < Feather3DPbrChannel.values.length; i++) ...[
                if (i > 0) const SizedBox(width: 4),
                Expanded(
                  child: _buildChannelTile(
                    context: context,
                    tokens: tokens,
                    channel: Feather3DPbrChannel.values[i],
                    previewColor: previewColor,
                    selected:
                        widget.activePbrChannel ==
                        Feather3DPbrChannel.values[i],
                    disableAnimations: disableAnimations,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Tooltip(
            message:
                'Restricts painting strictly onto existing strokes and 3D meshes',
            child: Semantics(
              button: true,
              toggled: widget.alphaLock,
              label: 'Alpha Lock',
              child: UiPressable(
                key: const ValueKey('feather-3d-paint-alphalock-btn'),
                borderRadius: BorderRadius.circular(tokens.controlRadius),
                onTap: widget.onToggleAlphaLock,
                child: AnimatedContainer(
                  duration: disableAnimations ? Duration.zero : AppMotion.short,
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm,
                    vertical: AppSpacing.xs + 2,
                  ),
                  decoration: BoxDecoration(
                    color: widget.alphaLock
                        ? tokens.accent.withValues(alpha: 0.13)
                        : tokens.panel,
                    borderRadius: BorderRadius.circular(tokens.controlRadius),
                    border: Border.all(
                      color: widget.alphaLock
                          ? tokens.accent
                          : tokens.panelBorder,
                      width: AppBorder.thin,
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        widget.alphaLock
                            ? LucideIcons.lock
                            : LucideIcons.lockOpen,
                        size: 13,
                        color: widget.alphaLock
                            ? tokens.accent
                            : tokens.textMuted,
                      ),
                      const SizedBox(width: AppSpacing.xs + 2),
                      Expanded(
                        child: Text(
                          'Alpha Lock',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                color: widget.alphaLock
                                    ? tokens.text
                                    : tokens.textMuted,
                                fontWeight: widget.alphaLock
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                              ),
                        ),
                      ),
                      Text(
                        widget.alphaLock ? 'On' : 'Off',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          fontSize: 10.5,
                          color: widget.alphaLock
                              ? tokens.accent
                              : tokens.textMuted,
                          fontWeight: widget.alphaLock
                              ? FontWeight.w600
                              : FontWeight.w400,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (widget.alphaLock) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Paints strictly onto existing strokes and 3D meshes.',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: tokens.textMuted,
                fontSize: 10.5,
              ),
            ),
          ],
        ],

        hairlineDivider(),

        // 5. Surface Grain Texture Swatches
        sectionHeading(
          'Surface Grain',
          trailing: _grainOptions
              .firstWhere(
                (entry) => entry.$1 == widget.activeGrain,
                orElse: () => _grainOptions.first,
              )
              .$2,
        ),
        GridView.builder(
          key: const ValueKey('feather-3d-paint-grain-grid'),
          shrinkWrap: true,
          primary: false,
          physics: const NeverScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            mainAxisExtent: 46,
            mainAxisSpacing: 4,
            crossAxisSpacing: 4,
          ),
          itemCount: _grainOptions.length,
          itemBuilder: (itemContext, index) {
            final entry = _grainOptions[index];
            final selected = widget.activeGrain == entry.$1;
            return Semantics(
              button: true,
              selected: selected,
              label: '${entry.$2} surface grain',
              child: UiPressable(
                key: ValueKey('feather-3d-paint-grain-${entry.$1.name}'),
                borderRadius: BorderRadius.circular(tokens.controlRadius),
                onTap: () => widget.onSelectGrain(entry.$1),
                child: AnimatedContainer(
                  duration: disableAnimations ? Duration.zero : AppMotion.short,
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: selected
                        ? tokens.accent.withValues(alpha: 0.13)
                        : tokens.panel,
                    borderRadius: BorderRadius.circular(tokens.controlRadius),
                    border: Border.all(
                      color: selected ? tokens.accent : tokens.panelBorder,
                      width: AppBorder.thin,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: CustomPaint(
                          painter: Feather3DSurfaceGrainPreviewPainter(
                            texture: entry.$1,
                            inkColor: tokens.text,
                            surfaceColor: colorScheme.surfaceContainerLowest,
                          ),
                          child: const SizedBox.expand(),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        entry.$2,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(itemContext).textTheme.labelSmall
                            ?.copyWith(
                              fontSize: 9.5,
                              fontWeight: selected
                                  ? FontWeight.w600
                                  : FontWeight.w500,
                              color: selected ? tokens.text : tokens.textMuted,
                            ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),

        hairlineDivider(),

        // 6. Pigment Mix Blend Modes (structured 3x2 grid)
        sectionHeading('Pigment Mix', trailing: widget.activeBlendMode.label),
        GridView.builder(
          key: const ValueKey('feather-3d-paint-blend-grid'),
          shrinkWrap: true,
          primary: false,
          physics: const NeverScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            mainAxisExtent: 28,
            mainAxisSpacing: 4,
            crossAxisSpacing: 4,
          ),
          itemCount: Feather3DPaintBlendMode.values.length,
          itemBuilder: (itemContext, index) {
            final bm = Feather3DPaintBlendMode.values[index];
            final selected = widget.activeBlendMode == bm;
            return Semantics(
              button: true,
              selected: selected,
              label: '${bm.label} pigment mix',
              child: UiPressable(
                key: ValueKey('feather-3d-paint-blend-${bm.name}'),
                borderRadius: BorderRadius.circular(tokens.controlRadius),
                onTap: () => widget.onSelectBlendMode(bm),
                child: AnimatedContainer(
                  duration: disableAnimations ? Duration.zero : AppMotion.short,
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(
                    color: selected ? tokens.accent : tokens.panel,
                    borderRadius: BorderRadius.circular(tokens.controlRadius),
                    border: Border.all(
                      color: selected ? tokens.accent : tokens.panelBorder,
                      width: AppBorder.thin,
                    ),
                  ),
                  child: Text(
                    bm.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(itemContext).textTheme.labelSmall?.copyWith(
                      fontSize: 10.5,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                      color: selected ? tokens.accentForeground : tokens.text,
                    ),
                  ),
                ),
              ),
            );
          },
        ),

        if (widget.show3DControls &&
            widget.hasMeshes &&
            widget.onSubdivideMeshes != null) ...[
          const SizedBox(height: AppSpacing.sm),
          UiButton(
            key: const ValueKey('feather-3d-paint-subdivide-btn'),
            size: UiButtonSize.xs,
            variant: UiButtonVariant.outline,
            mainAxisSize: MainAxisSize.max,
            onPressed: widget.onSubdivideMeshes,
            child: const Text('Subdivide Mesh for Polypaint'),
          ),
        ],
      ],
    );
  }

  Widget _buildChannelTile({
    required BuildContext context,
    required AppTokens tokens,
    required Feather3DPbrChannel channel,
    required Color previewColor,
    required bool selected,
    required bool disableAnimations,
  }) {
    return Tooltip(
      message: channel.description,
      waitDuration: const Duration(milliseconds: 300),
      child: Semantics(
        button: true,
        selected: selected,
        label: '${channel.label} surface channel',
        child: UiPressable(
          key: ValueKey('feather-3d-pbr-channel-${channel.name}'),
          borderRadius: BorderRadius.circular(tokens.controlRadius),
          onTap: widget.onSelectPbrChannel == null
              ? null
              : () => widget.onSelectPbrChannel!(channel),
          child: AnimatedContainer(
            duration: disableAnimations ? Duration.zero : AppMotion.short,
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
            decoration: BoxDecoration(
              color: selected
                  ? tokens.accent.withValues(alpha: 0.13)
                  : tokens.panel,
              borderRadius: BorderRadius.circular(tokens.controlRadius),
              border: Border.all(
                color: selected ? tokens.accent : tokens.panelBorder,
                width: AppBorder.thin,
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 16,
                  height: 16,
                  child: CustomPaint(
                    painter: Feather3DPbrChannelOrbPainter(
                      channel: channel,
                      paintColor: previewColor,
                      borderColor: tokens.panelBorder,
                    ),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  channel.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    fontSize: 10,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: selected ? tokens.text : tokens.textMuted,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PaintCategoryTab extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _PaintCategoryTab({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: UiPressable(
        borderRadius: BorderRadius.circular(tokens.controlRadius),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 28),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: AppSpacing.xs,
          ),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: selected ? tokens.accent : Colors.transparent,
                width: 2,
              ),
            ),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            maxLines: 1,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              fontSize: 10.5,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              color: selected ? tokens.text : tokens.textMuted,
            ),
          ),
        ),
      ),
    );
  }
}
