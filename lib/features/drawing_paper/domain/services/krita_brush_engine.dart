import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';

/// Shared parametric stroke, dot, and curve-preview engine modeling Krita 5's
/// default brush families across both Paper Studio and Canvas Freehand.
abstract final class KritaBrushEngine {
  /// Renders an S-curve stroke swatch for brush pickers using the exact
  /// stroke traits of [brush].
  static void paintPreviewCurve(
    Canvas canvas,
    Size size, {
    required StudioBrushCategory brush,
    required Color color,
    double strokeWidth = 4.2,
  }) {
    final path = Path()
      ..moveTo(4, size.height * 0.65)
      ..cubicTo(
        size.width * 0.28,
        size.height * 0.14,
        size.width * 0.68,
        size.height * 0.88,
        size.width - 4,
        size.height * 0.35,
      );

    if (brush == StudioBrushCategory.eraserHard ||
        brush == StudioBrushCategory.eraserSoft ||
        brush == StudioBrushCategory.eraserKneaded ||
        brush == StudioBrushCategory.eraserVector) {
      paintDashedStroke(
        canvas,
        path,
        Paint()
          ..isAntiAlias = true
          ..color = color.withValues(
            alpha: brush == StudioBrushCategory.eraserSoft ? 0.68 : 0.9,
          )
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.min(strokeWidth, 3.2)
          ..strokeCap = StrokeCap.round
          ..maskFilter = brush == StudioBrushCategory.eraserSoft
              ? const MaskFilter.blur(BlurStyle.normal, 1.8)
              : null,
      );
      return;
    }

    if (brush == StudioBrushCategory.bucketFill ||
        brush == StudioBrushCategory.lassoFill) {
      final fillRect = Rect.fromLTWH(
        6,
        3,
        math.max(8.0, size.width - 12),
        math.max(8.0, size.height - 6),
      );
      final rrect = RRect.fromRectAndRadius(fillRect, const Radius.circular(4));
      canvas.drawRRect(rrect, Paint()..color = color.withValues(alpha: 0.22));
      if (brush == StudioBrushCategory.lassoFill) {
        paintDashedStroke(
          canvas,
          Path()..addRRect(rrect),
          Paint()
            ..color = color.withValues(alpha: 0.8)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.4,
          dash: 4,
          gap: 3,
        );
      } else {
        canvas.drawCircle(
          fillRect.center,
          math.min(fillRect.width, fillRect.height) * 0.24,
          Paint()..color = color,
        );
      }
      return;
    }

    paintPath(
      canvas,
      path,
      brush: brush,
      color: color,
      strokeWidth: strokeWidth.clamp(2.2, 6.5),
    );
  }

  /// Paints [path] using the matching Krita brush engine behavior.
  static void paintPath(
    Canvas canvas,
    Path path, {
    required StudioBrushCategory brush,
    required Color color,
    required double strokeWidth,
    BlendMode blendMode = BlendMode.srcOver,
    bool isEraser = false,
  }) {
    final size = math.max(0.8, strokeWidth);
    if (isEraser) {
      final erasePaint = Paint()
        ..isAntiAlias = true
        ..color = Colors.transparent
        ..strokeWidth = brush == StudioBrushCategory.eraserSoft
            ? size * 1.35
            : size
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke
        ..blendMode = BlendMode.clear;
      if (brush == StudioBrushCategory.eraserSoft ||
          brush == StudioBrushCategory.eraserKneaded) {
        erasePaint.maskFilter = MaskFilter.blur(
          BlurStyle.normal,
          (size * (brush == StudioBrushCategory.eraserKneaded ? 0.3 : 0.45))
              .clamp(1.2, 36.0)
              .toDouble(),
        );
      }
      canvas.drawPath(path, erasePaint);
      return;
    }

    switch (brush) {
      // Erasers painted directly (e.g., preview / vector hint fallback)
      case StudioBrushCategory.eraserHard:
      case StudioBrushCategory.eraserSoft:
      case StudioBrushCategory.eraserKneaded:
      case StudioBrushCategory.eraserVector:
      case StudioBrushCategory.bucketFill:
      case StudioBrushCategory.lassoFill:
        canvas.drawPath(path, _baseStrokePaint(color, size, blendMode));
        return;

      // Basics (b)
      case StudioBrushCategory.inkPen:
        canvas.drawPath(path, _baseStrokePaint(color, size, blendMode));
        return;

      case StudioBrushCategory.basicOpacity:
        canvas.drawPath(
          path,
          _baseStrokePaint(_alphaScaled(color, 0.52), size * 1.05, blendMode),
        );
        return;

      case StudioBrushCategory.basicFlow:
        canvas.drawPath(
          path,
          _baseStrokePaint(_alphaScaled(color, 0.38), size * 1.15, blendMode),
        );
        canvas.drawPath(
          path,
          _baseStrokePaint(_alphaScaled(color, 0.42), size * 0.72, blendMode),
        );
        return;

      case StudioBrushCategory.basicFlowOpacity:
        canvas.drawPath(
          path,
          _baseStrokePaint(_alphaScaled(color, 0.45), size * 1.1, blendMode)
            ..maskFilter = MaskFilter.blur(
              BlurStyle.normal,
              (size * 0.14).clamp(0.4, 8.0),
            ),
        );
        return;

      case StudioBrushCategory.basicSize:
        paintTaperedPath(
          canvas,
          path,
          maxWidth: size * 1.1,
          minWidth: math.max(0.55, size * 0.18),
          color: color,
          blendMode: blendMode,
          taperPower: 0.72,
        );
        return;

      case StudioBrushCategory.basicDetails:
        canvas.drawPath(
          path,
          _baseStrokePaint(color, math.max(0.7, size * 0.55), blendMode),
        );
        return;

      // Pencils, Charcoal, Chalk & Crayon (c, h)
      case StudioBrushCategory.pencilHard:
        canvas.drawPath(
          path,
          _baseStrokePaint(
            _alphaScaled(color, 0.78),
            math.max(0.7, size * 0.48),
            blendMode,
          ),
        );
        _paintGrainy(
          canvas,
          path,
          size: size * 0.65,
          color: _alphaScaled(color, 0.35),
          blendMode: blendMode,
          densityScale: 0.65,
        );
        return;

      case StudioBrushCategory.pencilRough:
      case StudioBrushCategory.sketchGraphite:
        final isGraphite = brush == StudioBrushCategory.sketchGraphite;
        canvas.drawPath(
          path,
          _baseStrokePaint(
            _alphaScaled(color, isGraphite ? 0.52 : 0.62),
            math.max(1.0, size * (isGraphite ? 0.85 : 0.68)),
            blendMode,
          ),
        );
        _paintGrainy(
          canvas,
          path,
          size: size * (isGraphite ? 1.2 : 1.0),
          color: _alphaScaled(color, 0.52),
          blendMode: blendMode,
        );
        return;

      case StudioBrushCategory.pencil4B:
        canvas.drawPath(
          path,
          _baseStrokePaint(_alphaScaled(color, 0.58), size * 1.45, blendMode)
            ..maskFilter = MaskFilter.blur(
              BlurStyle.normal,
              (size * 0.14).clamp(0.4, 6.0),
            ),
        );
        _paintGrainy(
          canvas,
          path,
          size: size * 1.45,
          color: _alphaScaled(color, 0.64),
          blendMode: blendMode,
          densityScale: 1.4,
        );
        return;

      case StudioBrushCategory.pencilTilted:
        _paintCalligraphyNib(
          canvas,
          path,
          strokeWidth: size * 1.55,
          color: _alphaScaled(color, 0.45),
          blendMode: blendMode,
          angle: -math.pi / 6,
          aspect: 0.28,
        );
        _paintGrainy(
          canvas,
          path,
          size: size * 1.55,
          color: _alphaScaled(color, 0.42),
          blendMode: blendMode,
          densityScale: 1.25,
        );
        return;

      case StudioBrushCategory.pencilQuickShade:
        canvas.drawPath(
          path,
          _baseStrokePaint(
            _alphaScaled(color, 0.48),
            math.max(0.9, size * 0.52),
            blendMode,
          ),
        );
        _paintHatchMarks(
          canvas,
          path,
          color: _alphaScaled(color, 0.72),
          width: size * 1.65,
          strokeThickness: math.max(0.75, size * 0.16),
          blendMode: blendMode,
          cross: false,
        );
        return;

      case StudioBrushCategory.charcoalSoft:
        canvas.drawPath(
          path,
          _baseStrokePaint(_alphaScaled(color, 0.44), size * 1.65, blendMode)
            ..maskFilter = MaskFilter.blur(
              BlurStyle.normal,
              (size * 0.35).clamp(1.0, 20.0),
            ),
        );
        _paintGrainy(
          canvas,
          path,
          size: size * 1.6,
          color: _alphaScaled(color, 0.68),
          blendMode: blendMode,
          densityScale: 1.6,
        );
        return;

      case StudioBrushCategory.chalkGrainy:
      case StudioBrushCategory.pastelThin:
        final thin = brush == StudioBrushCategory.pastelThin;
        _paintSquareChalkGrain(
          canvas,
          path,
          size: size * (thin ? 0.95 : 1.45),
          color: color,
          blendMode: blendMode,
          thin: thin,
        );
        return;

      case StudioBrushCategory.waxCrayon:
      case StudioBrushCategory.oilPastel:
        final isWax = brush == StudioBrushCategory.waxCrayon;
        canvas.drawPath(
          path,
          _baseStrokePaint(
              _alphaScaled(color, isWax ? 0.66 : 0.74),
              size * (isWax ? 1.15 : 1.25),
              blendMode,
            )
            ..strokeCap = StrokeCap.square
            ..strokeJoin = StrokeJoin.bevel,
        );
        _paintPastelRibbons(
          canvas,
          path,
          size: size,
          color: color,
          blendMode: blendMode,
        );
        return;

      // Inking & Calligraphy (d)
      case StudioBrushCategory.inkPrecision:
        canvas.drawPath(
          path,
          _baseStrokePaint(color, math.max(0.8, size * 0.62), blendMode),
        );
        return;

      case StudioBrushCategory.inkFineliner:
        canvas.drawPath(
          path,
          _baseStrokePaint(color, math.max(0.9, size * 0.75), blendMode)
            ..strokeCap = StrokeCap.butt,
        );
        return;

      case StudioBrushCategory.gPen:
        paintTaperedPath(
          canvas,
          path,
          maxWidth: size * 1.18,
          minWidth: math.max(0.7, size * 0.2),
          color: color,
          blendMode: blendMode,
          taperPower: 0.65,
        );
        return;

      case StudioBrushCategory.maruPen:
        paintTaperedPath(
          canvas,
          path,
          maxWidth: math.max(1.0, size * 0.48),
          minWidth: math.max(0.45, size * 0.14),
          color: color,
          blendMode: blendMode,
          taperPower: 0.85,
        );
        return;

      case StudioBrushCategory.inkRough:
        paintTaperedPath(
          canvas,
          path,
          maxWidth: size * 1.12,
          minWidth: math.max(0.75, size * 0.35),
          color: color,
          blendMode: blendMode,
          taperPower: 0.55,
        );
        _paintGrainy(
          canvas,
          path,
          size: size * 0.9,
          color: _alphaScaled(color, 0.55),
          blendMode: blendMode,
          densityScale: 0.8,
        );
        return;

      case StudioBrushCategory.fudeBrush:
      case StudioBrushCategory.inkSumiE:
        final isSumi = brush == StudioBrushCategory.inkSumiE;
        paintTaperedPath(
          canvas,
          path,
          maxWidth: size * (isSumi ? 1.92 : 1.65),
          minWidth: math.max(0.55, size * 0.14),
          color: color,
          blendMode: blendMode,
          taperPower: isSumi ? 1.35 : 1.2,
        );
        final dryPaint = Paint()
          ..isAntiAlias = true
          ..color = _alphaScaled(color, isSumi ? 0.5 : 0.42)
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(0.75, size * (isSumi ? 0.28 : 0.22))
          ..strokeCap = StrokeCap.round
          ..blendMode = blendMode;
        canvas.drawPath(path.shift(Offset(size * 0.30, size * 0.38)), dryPaint);
        canvas.drawPath(
          path.shift(Offset(-size * 0.22, -size * 0.26)),
          dryPaint..strokeWidth = math.max(0.6, size * 0.14),
        );
        return;

      case StudioBrushCategory.calligraphyNib:
        _paintCalligraphyNib(
          canvas,
          path,
          strokeWidth: size,
          color: color,
          blendMode: blendMode,
        );
        return;

      case StudioBrushCategory.quillFeather:
        _paintCalligraphyNib(
          canvas,
          path,
          strokeWidth: size * 0.9,
          color: color,
          blendMode: blendMode,
          angle: -math.pi / 3,
          aspect: 0.36,
        );
        canvas.drawPath(
          path.shift(Offset(size * 0.18, size * 0.18)),
          _baseStrokePaint(
            _alphaScaled(color, 0.38),
            math.max(0.5, size * 0.18),
            blendMode,
          ),
        );
        return;

      case StudioBrushCategory.specialPen:
        final mainPen = _baseStrokePaint(
          color,
          math.max(1.0, size * 0.8),
          blendMode,
        );
        final accent = _baseStrokePaint(
          _alphaScaled(color, 0.46),
          math.max(0.7, size * 0.28),
          blendMode,
        );
        final gap = math.max(2.0, size * 0.62);
        canvas.drawPath(path, mainPen);
        canvas.drawPath(path.shift(Offset(0, -gap)), accent);
        canvas.drawPath(path.shift(Offset(0, gap)), accent);
        return;

      // Markers & Airbrush (e)
      case StudioBrushCategory.marker:
        canvas.drawPath(
          path,
          _baseStrokePaint(_alphaScaled(color, 0.62), size * 1.35, blendMode)
            ..strokeCap = StrokeCap.square
            ..strokeJoin = StrokeJoin.bevel,
        );
        return;

      case StudioBrushCategory.markerDry:
        canvas.drawPath(
          path,
          _baseStrokePaint(_alphaScaled(color, 0.56), size * 1.3, blendMode)
            ..strokeCap = StrokeCap.square
            ..strokeJoin = StrokeJoin.bevel,
        );
        _paintBristleStrands(
          canvas,
          path,
          size: size * 1.3,
          color: _alphaScaled(color, 0.42),
          blendMode: blendMode,
          strands: 4,
          dashed: true,
        );
        return;

      case StudioBrushCategory.highlighter:
        canvas.drawPath(
          path,
          _baseStrokePaint(_alphaScaled(color, 0.38), size * 2.35, blendMode)
            ..strokeCap = StrokeCap.square
            ..strokeJoin = StrokeJoin.bevel,
        );
        return;

      case StudioBrushCategory.airbrush:
      case StudioBrushCategory.airbrushLinear:
        final isLinear = brush == StudioBrushCategory.airbrushLinear;
        final outerSpray = Paint()
          ..isAntiAlias = true
          ..color = _alphaScaled(color, isLinear ? 0.28 : 0.34)
          ..strokeWidth = size * (isLinear ? 2.15 : 1.9)
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..style = PaintingStyle.stroke
          ..blendMode = blendMode
          ..maskFilter = MaskFilter.blur(
            BlurStyle.normal,
            (size * (isLinear ? 0.65 : 0.55)).clamp(2.0, 52.0).toDouble(),
          );
        final innerSpray = Paint()
          ..isAntiAlias = true
          ..color = _alphaScaled(color, isLinear ? 0.36 : 0.28)
          ..strokeWidth = size * 0.9
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..style = PaintingStyle.stroke
          ..blendMode = blendMode
          ..maskFilter = MaskFilter.blur(
            BlurStyle.normal,
            (size * 0.28).clamp(1.0, 24.0).toDouble(),
          );
        canvas.drawPath(path, outerSpray);
        canvas.drawPath(path, innerSpray);
        return;

      // Paint, Bristles & Dry (f, g)
      case StudioBrushCategory.bristlesDetails:
        _paintBristleStrands(
          canvas,
          path,
          size: size * 0.95,
          color: color,
          blendMode: blendMode,
          strands: 4,
          dashed: false,
        );
        return;

      case StudioBrushCategory.bristlesFlatRough:
      case StudioBrushCategory.bristlesFlat:
        final rough = brush == StudioBrushCategory.bristlesFlatRough;
        canvas.drawPath(
          path,
          _baseStrokePaint(
            _alphaScaled(color, rough ? 0.55 : 0.78),
            size * 1.45,
            blendMode,
          )..strokeCap = StrokeCap.square,
        );
        _paintBristleStrands(
          canvas,
          path,
          size: size * 1.5,
          color: _alphaScaled(color, 0.75),
          blendMode: blendMode,
          strands: rough ? 7 : 5,
          dashed: rough,
        );
        return;

      case StudioBrushCategory.bristlesLargeSmooth:
        canvas.drawPath(
          path,
          _baseStrokePaint(_alphaScaled(color, 0.5), size * 1.75, blendMode)
            ..maskFilter = MaskFilter.blur(
              BlurStyle.normal,
              (size * 0.2).clamp(0.8, 16.0),
            ),
        );
        _paintBristleStrands(
          canvas,
          path,
          size: size * 1.55,
          color: _alphaScaled(color, 0.55),
          blendMode: blendMode,
          strands: 6,
          dashed: false,
        );
        return;

      case StudioBrushCategory.bristlesGlaze:
        canvas.drawPath(
          path,
          _baseStrokePaint(_alphaScaled(color, 0.34), size * 1.75, blendMode)
            ..strokeCap = StrokeCap.square,
        );
        _paintBristleStrands(
          canvas,
          path,
          size: size * 1.55,
          color: _alphaScaled(color, 0.24),
          blendMode: blendMode,
          strands: 5,
          dashed: false,
        );
        return;

      case StudioBrushCategory.dryBristles:
      case StudioBrushCategory.dryBrushing:
        final isBrushing = brush == StudioBrushCategory.dryBrushing;
        _paintBristleStrands(
          canvas,
          path,
          size: size * (isBrushing ? 1.7 : 1.35),
          color: _alphaScaled(color, 0.72),
          blendMode: blendMode,
          strands: isBrushing ? 8 : 6,
          dashed: true,
        );
        return;

      case StudioBrushCategory.dryRoller:
        canvas.drawPath(
          path,
          _baseStrokePaint(_alphaScaled(color, 0.58), size * 1.9, blendMode)
            ..strokeCap = StrokeCap.square,
        );
        _paintSquareChalkGrain(
          canvas,
          path,
          size: size * 1.85,
          color: _alphaScaled(color, 0.65),
          blendMode: blendMode,
          thin: false,
        );
        return;

      case StudioBrushCategory.dryCreases:
        canvas.drawPath(
          path,
          _baseStrokePaint(_alphaScaled(color, 0.4), size * 1.3, blendMode),
        );
        _paintHatchMarks(
          canvas,
          path,
          color: _alphaScaled(color, 0.76),
          width: size * 1.5,
          strokeThickness: math.max(0.8, size * 0.18),
          blendMode: blendMode,
          cross: true,
        );
        return;

      // Wet, Watercolor & RGBA Impasto (i, RGBA)
      case StudioBrushCategory.watercolor:
        final outerWash = Paint()
          ..isAntiAlias = true
          ..color = _alphaScaled(color, 0.24)
          ..strokeWidth = size * 2.0
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..style = PaintingStyle.stroke
          ..blendMode = blendMode
          ..maskFilter = MaskFilter.blur(
            BlurStyle.normal,
            (size * 0.42).clamp(1.2, 34.0).toDouble(),
          );
        final innerWash = Paint()
          ..isAntiAlias = true
          ..color = _alphaScaled(color, 0.30)
          ..strokeWidth = size * 1.15
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..style = PaintingStyle.stroke
          ..blendMode = blendMode
          ..maskFilter = MaskFilter.blur(
            BlurStyle.normal,
            (size * 0.18).clamp(0.6, 16.0).toDouble(),
          );
        canvas.drawPath(path, outerWash);
        canvas.drawPath(path.shift(Offset(0, size * 0.16)), innerWash);
        return;

      case StudioBrushCategory.wetBristles:
      case StudioBrushCategory.wetBristlesRough:
        final rough = brush == StudioBrushCategory.wetBristlesRough;
        canvas.drawPath(
          path,
          _baseStrokePaint(_alphaScaled(color, 0.26), size * 1.85, blendMode)
            ..maskFilter = MaskFilter.blur(
              BlurStyle.normal,
              (size * 0.35).clamp(1.0, 26.0),
            ),
        );
        _paintBristleStrands(
          canvas,
          path,
          size: size * 1.5,
          color: _alphaScaled(color, 0.62),
          blendMode: blendMode,
          strands: rough ? 7 : 5,
          dashed: rough,
        );
        return;

      case StudioBrushCategory.wetPaintPlus:
        canvas.drawPath(
          path,
          _baseStrokePaint(_alphaScaled(color, 0.28), size * 1.8, blendMode)
            ..maskFilter = MaskFilter.blur(
              BlurStyle.normal,
              (size * 0.32).clamp(1.0, 24.0),
            ),
        );
        canvas.drawPath(
          path,
          _baseStrokePaint(_alphaScaled(color, 0.72), size * 1.1, blendMode),
        );
        return;

      case StudioBrushCategory.wetKnife:
        _paintCalligraphyNib(
          canvas,
          path,
          strokeWidth: size * 1.7,
          color: _alphaScaled(color, 0.68),
          blendMode: blendMode,
          angle: -math.pi / 7,
          aspect: 0.22,
        );
        return;

      case StudioBrushCategory.wetTexturedSoft:
        canvas.drawPath(
          path,
          _baseStrokePaint(_alphaScaled(color, 0.35), size * 1.65, blendMode)
            ..maskFilter = MaskFilter.blur(
              BlurStyle.normal,
              (size * 0.36).clamp(1.0, 28.0),
            ),
        );
        _paintGrainy(
          canvas,
          path,
          size: size * 1.4,
          color: _alphaScaled(color, 0.34),
          blendMode: blendMode,
        );
        return;

      case StudioBrushCategory.rgbaImpasto:
        // 2.5D sculptural impasto: lower-right shade, body pigment, upper-left highlight
        final hsl = HSLColor.fromColor(color);
        final shade = hsl
            .withLightness((hsl.lightness - 0.16).clamp(0.05, 0.9))
            .toColor();
        final highlight = hsl
            .withLightness((hsl.lightness + 0.2).clamp(0.1, 0.98))
            .toColor();
        final offset = math.max(1.2, size * 0.2);
        canvas.drawPath(
          path.shift(Offset(offset, offset)),
          _baseStrokePaint(_alphaScaled(shade, 0.75), size * 1.5, blendMode),
        );
        canvas.drawPath(
          path,
          _baseStrokePaint(_alphaScaled(color, 0.94), size * 1.4, blendMode),
        );
        canvas.drawPath(
          path.shift(Offset(-offset * 0.85, -offset * 0.85)),
          _baseStrokePaint(
            _alphaScaled(highlight, 0.65),
            math.max(1.0, size * 0.48),
            blendMode,
          ),
        );
        return;

      // Blenders & Smudge (k)
      case StudioBrushCategory.smudge:
      case StudioBrushCategory.blurTool:
      case StudioBrushCategory.blenderSmear:
      case StudioBrushCategory.blenderTissue:
        final isBlur = brush == StudioBrushCategory.blurTool;
        canvas.drawPath(
          path,
          Paint()
            ..isAntiAlias = true
            ..color = _alphaScaled(color, isBlur ? 0.26 : 0.34)
            ..strokeWidth = size * (isBlur ? 1.55 : 1.25)
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..style = PaintingStyle.stroke
            ..blendMode = blendMode
            ..maskFilter = MaskFilter.blur(
              BlurStyle.normal,
              (size * (isBlur ? 0.55 : 0.38)).clamp(1.2, 30.0).toDouble(),
            ),
        );
        return;

      case StudioBrushCategory.blenderRake:
        _paintBristleStrands(
          canvas,
          path,
          size: size * 1.45,
          color: _alphaScaled(color, 0.48),
          blendMode: blendMode,
          strands: 6,
          dashed: false,
        );
        return;

      case StudioBrushCategory.blenderKnife:
        _paintCalligraphyNib(
          canvas,
          path,
          strokeWidth: size * 1.5,
          color: _alphaScaled(color, 0.36),
          blendMode: blendMode,
          angle: -math.pi / 5,
          aspect: 0.2,
        );
        return;

      // FX, Pixel & Halftone (l, j)
      case StudioBrushCategory.fxGlow:
        final outer = Paint()
          ..isAntiAlias = true
          ..color = _alphaScaled(color, 0.34)
          ..strokeWidth = size * 2.2
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..style = PaintingStyle.stroke
          ..blendMode = blendMode
          ..maskFilter = MaskFilter.blur(
            BlurStyle.normal,
            (size * 0.65).clamp(2.0, 42.0),
          );
        final core = _baseStrokePaint(
          Color.lerp(color, Colors.white, 0.65) ?? Colors.white,
          math.max(1.0, size * 0.55),
          blendMode,
        );
        canvas.drawPath(path, outer);
        canvas.drawPath(path, core);
        return;

      case StudioBrushCategory.fxSprayMist:
        _paintSprayMist(
          canvas,
          path,
          size: size * 1.85,
          color: _alphaScaled(color, 0.68),
          blendMode: blendMode,
        );
        return;

      case StudioBrushCategory.fxRainbow:
        _paintRainbowPath(
          canvas,
          path,
          baseColor: color,
          size: size * 1.25,
          blendMode: blendMode,
        );
        return;

      case StudioBrushCategory.pixelArt:
      case StudioBrushCategory.pixelDither:
        _paintPixelPath(
          canvas,
          path,
          color: color,
          size: size,
          dither: brush == StudioBrushCategory.pixelDither,
          blendMode: blendMode,
        );
        return;

      case StudioBrushCategory.screentoneBrush:
        _paintScreentoneDots(
          canvas,
          path,
          size: size,
          color: _alphaScaled(color, 0.88),
          blendMode: blendMode,
        );
        return;

      case StudioBrushCategory.screentoneHatch:
        _paintHatchMarks(
          canvas,
          path,
          color: _alphaScaled(color, 0.85),
          width: size * 1.5,
          strokeThickness: math.max(0.8, size * 0.14),
          blendMode: blendMode,
          cross: true,
        );
        return;

      // Textures & Stamps (u, y)
      case StudioBrushCategory.textureCrackle:
        _paintCracklePath(
          canvas,
          path,
          size: size * 1.35,
          color: _alphaScaled(color, 0.82),
          blendMode: blendMode,
        );
        return;

      case StudioBrushCategory.textureNoise:
        canvas.drawPath(
          path,
          _baseStrokePaint(_alphaScaled(color, 0.24), size * 1.4, blendMode)
            ..maskFilter = MaskFilter.blur(
              BlurStyle.normal,
              (size * 0.25).clamp(0.8, 16.0),
            ),
        );
        _paintGrainy(
          canvas,
          path,
          size: size * 1.5,
          color: _alphaScaled(color, 0.65),
          blendMode: blendMode,
          densityScale: 1.8,
        );
        return;

      case StudioBrushCategory.textureSpatter:
        _paintSpatterPath(
          canvas,
          path,
          size: size * 1.65,
          color: _alphaScaled(color, 0.85),
          blendMode: blendMode,
        );
        return;

      case StudioBrushCategory.textureFur:
        _paintFurStrands(
          canvas,
          path,
          size: size * 1.45,
          color: _alphaScaled(color, 0.82),
          blendMode: blendMode,
        );
        return;

      case StudioBrushCategory.stampFoliage:
        _paintFoliageStamps(
          canvas,
          path,
          size: size,
          color: color,
          blendMode: blendMode,
        );
        return;

      case StudioBrushCategory.stampGrass:
        _paintGrassStamps(
          canvas,
          path,
          size: size,
          color: color,
          blendMode: blendMode,
        );
        return;

      case StudioBrushCategory.stampSparkles:
        _paintSparkleStamps(
          canvas,
          path,
          size: size,
          color: color,
          blendMode: blendMode,
        );
        return;

      case StudioBrushCategory.stampClouds:
        _paintCloudStamps(
          canvas,
          path,
          size: size,
          color: color,
          blendMode: blendMode,
        );
        return;

      case StudioBrushCategory.stampSpeedLines:
        _paintSpeedLines(
          canvas,
          path,
          size: size,
          color: color,
          blendMode: blendMode,
        );
        return;
    }
  }

  /// Paints a single tap / dot for [brush].
  static void paintDot(
    Canvas canvas, {
    required Offset center,
    required StudioBrushCategory brush,
    required Color color,
    required double size,
    BlendMode blendMode = BlendMode.srcOver,
    bool isEraser = false,
  }) {
    final fillPaint = Paint()
      ..isAntiAlias = true
      ..color = color
      ..style = PaintingStyle.fill
      ..blendMode = blendMode;
    if (isEraser) {
      if (brush == StudioBrushCategory.eraserSoft ||
          brush == StudioBrushCategory.eraserKneaded) {
        fillPaint.maskFilter = MaskFilter.blur(
          BlurStyle.normal,
          (size * 0.45).clamp(1.5, 36.0).toDouble(),
        );
      }
      canvas.drawCircle(center, size / 2.0, fillPaint);
      return;
    }
    switch (brush) {
      case StudioBrushCategory.marker:
      case StudioBrushCategory.markerDry:
      case StudioBrushCategory.highlighter:
      case StudioBrushCategory.pixelArt:
      case StudioBrushCategory.pixelDither:
        fillPaint.isAntiAlias =
            brush != StudioBrushCategory.pixelArt &&
            brush != StudioBrushCategory.pixelDither;
        fillPaint.color = brush == StudioBrushCategory.highlighter
            ? _alphaScaled(color, 0.38)
            : _alphaScaled(color, 0.72);
        final dim = brush == StudioBrushCategory.highlighter
            ? size * 2.1
            : size * 1.25;
        canvas.drawRect(
          Rect.fromCenter(center: center, width: dim, height: dim),
          fillPaint,
        );
        return;

      case StudioBrushCategory.calligraphyNib:
      case StudioBrushCategory.quillFeather:
      case StudioBrushCategory.wetKnife:
      case StudioBrushCategory.blenderKnife:
        canvas.save();
        canvas.translate(center.dx, center.dy);
        canvas.rotate(-math.pi / 4);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset.zero,
              width: size * 1.4,
              height: math.max(1.5, size * 0.42),
            ),
            Radius.circular(math.max(1.0, size * 0.16)),
          ),
          fillPaint,
        );
        canvas.restore();
        return;

      case StudioBrushCategory.airbrush:
      case StudioBrushCategory.airbrushLinear:
      case StudioBrushCategory.fxGlow:
        fillPaint.color = _alphaScaled(color, 0.42);
        fillPaint.maskFilter = MaskFilter.blur(
          BlurStyle.normal,
          (size * 0.55).clamp(2.0, 48.0).toDouble(),
        );
        canvas.drawCircle(center, size * 0.95, fillPaint);
        return;

      case StudioBrushCategory.watercolor:
      case StudioBrushCategory.wetPaintPlus:
      case StudioBrushCategory.wetTexturedSoft:
        fillPaint.color = _alphaScaled(color, 0.28);
        fillPaint.maskFilter = MaskFilter.blur(
          BlurStyle.normal,
          (size * 0.35).clamp(1.0, 32.0).toDouble(),
        );
        canvas.drawCircle(center, size * 0.95, fillPaint);
        return;

      case StudioBrushCategory.screentoneBrush:
      case StudioBrushCategory.screentoneHatch:
        final r = math.max(0.9, size * 0.2);
        final d = math.max(2.2, size * 0.44);
        canvas.drawCircle(center, r * 1.1, fillPaint);
        canvas.drawCircle(center + Offset(-d, 0), r * 0.85, fillPaint);
        canvas.drawCircle(center + Offset(d, 0), r * 0.85, fillPaint);
        canvas.drawCircle(center + Offset(0, -d), r * 0.85, fillPaint);
        canvas.drawCircle(center + Offset(0, d), r * 0.85, fillPaint);
        return;

      case StudioBrushCategory.stampSparkles:
        _drawSparkleStar(canvas, center, math.max(3.0, size * 0.85), fillPaint);
        return;

      case StudioBrushCategory.maruPen:
      case StudioBrushCategory.inkPrecision:
      case StudioBrushCategory.basicDetails:
        canvas.drawCircle(center, math.max(0.6, size * 0.3), fillPaint);
        return;

      default:
        canvas.drawCircle(center, size / 2.0, fillPaint);
        return;
    }
  }

  static void paintTaperedPath(
    Canvas canvas,
    Path path, {
    required double maxWidth,
    required double minWidth,
    required Color color,
    BlendMode blendMode = BlendMode.srcOver,
    double taperPower = 0.75,
  }) {
    final fillPaint = Paint()
      ..isAntiAlias = true
      ..color = color
      ..style = PaintingStyle.fill
      ..blendMode = blendMode;
    for (final metric in path.computeMetrics()) {
      if (metric.length <= 0.0) continue;
      final steps = (metric.length / math.max(2.5, maxWidth * 0.35))
          .ceil()
          .clamp(16, 160);
      final leftEdge = <Offset>[];
      final rightEdge = <Offset>[];
      Offset? firstPos;
      Offset? lastPos;
      double firstRadius = minWidth / 2.0;
      double lastRadius = minWidth / 2.0;

      for (int i = 0; i <= steps; i++) {
        final t = i / steps;
        final tangent = metric.getTangentForOffset(metric.length * t);
        if (tangent == null) continue;
        final pos = tangent.position;
        final dir = tangent.vector;
        final len = dir.distance;
        final normal = len > 1e-6
            ? Offset(-dir.dy / len, dir.dx / len)
            : const Offset(0, 1);
        final env = math.pow(math.sin(t * math.pi), taperPower).toDouble();
        final radius = math.max(
          0.35,
          (minWidth + (maxWidth - minWidth) * env) / 2.0,
        );
        if (firstPos == null) {
          firstPos = pos;
          firstRadius = radius;
        }
        lastPos = pos;
        lastRadius = radius;
        leftEdge.add(pos + normal * radius);
        rightEdge.add(pos - normal * radius);
      }

      if (leftEdge.length >= 2) {
        final ribbon = Path()..moveTo(leftEdge.first.dx, leftEdge.first.dy);
        for (int i = 1; i < leftEdge.length; i++) {
          ribbon.lineTo(leftEdge[i].dx, leftEdge[i].dy);
        }
        for (int i = rightEdge.length - 1; i >= 0; i--) {
          ribbon.lineTo(rightEdge[i].dx, rightEdge[i].dy);
        }
        ribbon.close();
        canvas.drawPath(ribbon, fillPaint);
      }
      if (firstPos != null) {
        canvas.drawCircle(firstPos, firstRadius, fillPaint);
      }
      if (lastPos != null) {
        canvas.drawCircle(lastPos, lastRadius, fillPaint);
      }
    }
  }

  static void paintDashedStroke(
    Canvas canvas,
    Path path,
    Paint paint, {
    double dash = 5.5,
    double gap = 4.5,
  }) {
    for (final metric in path.computeMetrics()) {
      var dist = 0.0;
      while (dist < metric.length) {
        final next = math.min(dist + dash, metric.length);
        canvas.drawPath(metric.extractPath(dist, next), paint);
        dist += dash + gap;
      }
    }
  }

  static Paint _baseStrokePaint(
    Color color,
    double strokeWidth,
    BlendMode blendMode,
  ) => Paint()
    ..isAntiAlias = true
    ..color = color
    ..strokeWidth = strokeWidth
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..style = PaintingStyle.stroke
    ..blendMode = blendMode;

  static Color _alphaScaled(Color color, double factor) =>
      color.withValues(alpha: (color.a * factor).clamp(0.0, 1.0));

  static void _paintGrainy(
    Canvas canvas,
    Path path, {
    required double size,
    required Color color,
    required BlendMode blendMode,
    double densityScale = 1.0,
  }) {
    final grainPaint = Paint()
      ..isAntiAlias = true
      ..color = color
      ..style = PaintingStyle.fill
      ..blendMode = blendMode;
    final spread = math.max(1.5, size * 0.52);
    final grainRadius = math.max(0.6, size * 0.16);
    for (final metric in path.computeMetrics()) {
      if (metric.length <= 0.0) continue;
      final baseSteps =
          (metric.length / math.max(1.6, size * 0.28 / densityScale)).ceil();
      final steps = baseSteps.clamp(8, 420);
      for (int i = 0; i <= steps; i++) {
        final tangent = metric.getTangentForOffset(metric.length * (i / steps));
        if (tangent == null) continue;
        final pos = tangent.position;
        final dir = tangent.vector;
        final len = dir.distance;
        final normal = len > 1e-6
            ? Offset(-dir.dy / len, dir.dx / len)
            : const Offset(0, 1);
        final n1 = (((i * 37) % 11) - 5) / 5.0;
        final n2 = (((i * 53) % 9) - 4) / 4.0;
        canvas.drawCircle(
          pos + normal * (n1 * spread),
          grainRadius,
          grainPaint,
        );
        canvas.drawCircle(
          pos + normal * (n2 * spread * 0.8),
          grainRadius * 0.72,
          grainPaint,
        );
      }
    }
  }

  static void _paintSquareChalkGrain(
    Canvas canvas,
    Path path, {
    required double size,
    required Color color,
    required BlendMode blendMode,
    required bool thin,
  }) {
    final paint = Paint()
      ..isAntiAlias = true
      ..color = _alphaScaled(color, thin ? 0.65 : 0.78)
      ..style = PaintingStyle.fill
      ..blendMode = blendMode;
    final spread = math.max(1.5, size * 0.45);
    final dab = math.max(1.2, size * (thin ? 0.24 : 0.34));
    for (final metric in path.computeMetrics()) {
      if (metric.length <= 0.0) continue;
      final steps = (metric.length / math.max(2.0, size * 0.3)).ceil().clamp(
        8,
        280,
      );
      for (int i = 0; i <= steps; i++) {
        final tangent = metric.getTangentForOffset(metric.length * (i / steps));
        if (tangent == null) continue;
        final p = tangent.position;
        final n1 = (((i * 23) % 7) - 3) / 3.0;
        final n2 = (((i * 41) % 5) - 2) / 2.0;
        canvas.drawRect(
          Rect.fromCenter(
            center: p + Offset(n1 * spread, n2 * spread * 0.65),
            width: dab,
            height: dab * 0.75,
          ),
          paint,
        );
        if (!thin && i.isEven) {
          canvas.drawRect(
            Rect.fromCenter(
              center: p - Offset(n2 * spread * 0.7, n1 * spread * 0.7),
              width: dab * 0.8,
              height: dab * 0.65,
            ),
            paint,
          );
        }
      }
    }
  }

  static void _paintPastelRibbons(
    Canvas canvas,
    Path path, {
    required double size,
    required Color color,
    required BlendMode blendMode,
  }) {
    final wax = Paint()
      ..isAntiAlias = true
      ..color = _alphaScaled(color, 0.46)
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.0, size * 0.42)
      ..strokeCap = StrokeCap.square
      ..blendMode = blendMode;
    final shift = size * 0.34;
    final dash = math.max(4.0, size * 0.9);
    final gap = math.max(2.0, size * 0.45);
    for (final offset in [Offset(0, -shift), Offset(shift * 0.45, shift)]) {
      paintDashedStroke(canvas, path.shift(offset), wax, dash: dash, gap: gap);
    }
  }

  static void _paintCalligraphyNib(
    Canvas canvas,
    Path path, {
    required double strokeWidth,
    required Color color,
    required BlendMode blendMode,
    double angle = -math.pi / 4,
    double aspect = 0.44,
  }) {
    final nibPaint = Paint()
      ..isAntiAlias = true
      ..color = color
      ..style = PaintingStyle.fill
      ..blendMode = blendMode;
    final nibVec = Offset(math.cos(angle), math.sin(angle));
    final nibOrtho = Offset(-nibVec.dy, nibVec.dx);
    final halfL = math.max(1.2, strokeWidth * 0.62);
    final halfW = math.max(0.5, halfL * aspect);

    for (final metric in path.computeMetrics()) {
      if (metric.length <= 0.0) continue;
      final steps = (metric.length / math.max(1.5, strokeWidth * 0.3))
          .ceil()
          .clamp(14, 240);
      for (int i = 0; i <= steps; i++) {
        final tangent = metric.getTangentForOffset(metric.length * (i / steps));
        if (tangent == null) continue;
        final c = tangent.position;
        final poly = Path()
          ..moveTo(
            c.dx + nibVec.dx * halfL - nibOrtho.dx * halfW,
            c.dy + nibVec.dy * halfL - nibOrtho.dy * halfW,
          )
          ..lineTo(
            c.dx + nibVec.dx * halfL + nibOrtho.dx * halfW,
            c.dy + nibVec.dy * halfL + nibOrtho.dy * halfW,
          )
          ..lineTo(
            c.dx - nibVec.dx * halfL + nibOrtho.dx * halfW,
            c.dy - nibVec.dy * halfL + nibOrtho.dy * halfW,
          )
          ..lineTo(
            c.dx - nibVec.dx * halfL - nibOrtho.dx * halfW,
            c.dy - nibVec.dy * halfL - nibOrtho.dy * halfW,
          )
          ..close();
        canvas.drawPath(poly, nibPaint);
      }
    }
  }

  static void _paintBristleStrands(
    Canvas canvas,
    Path path, {
    required double size,
    required Color color,
    required BlendMode blendMode,
    required int strands,
    required bool dashed,
  }) {
    final total = math.max(2, strands);
    final spread = math.max(1.6, size * 0.85);
    final strandWidth = math.max(0.65, size / (total * 0.85));
    for (int s = 0; s < total; s++) {
      final norm = total == 1 ? 0.0 : (s / (total - 1)) * 2.0 - 1.0;
      final shift = Offset(norm * spread * 0.32, norm * spread * 0.5);
      final strandPaint = _baseStrokePaint(
        _alphaScaled(color, 0.55 + (s % 3) * 0.14),
        strandWidth * ((s % 2 == 0) ? 1.05 : 0.72),
        blendMode,
      );
      final shifted = path.shift(shift);
      if (dashed) {
        paintDashedStroke(
          canvas,
          shifted,
          strandPaint,
          dash: math.max(3.5, size * (0.9 + (s % 3) * 0.35)),
          gap: math.max(1.8, size * (0.38 + ((total - s) % 3) * 0.18)),
        );
      } else {
        canvas.drawPath(shifted, strandPaint);
      }
    }
  }

  static void _paintHatchMarks(
    Canvas canvas,
    Path path, {
    required Color color,
    required double width,
    required double strokeThickness,
    required BlendMode blendMode,
    required bool cross,
  }) {
    final hatchPaint = _baseStrokePaint(color, strokeThickness, blendMode);
    final half = math.max(2.0, width * 0.45);
    for (final metric in path.computeMetrics()) {
      if (metric.length <= 0.0) continue;
      final steps = (metric.length / math.max(2.2, width * 0.42)).ceil().clamp(
        6,
        180,
      );
      for (int i = 0; i <= steps; i++) {
        final tangent = metric.getTangentForOffset(metric.length * (i / steps));
        if (tangent == null) continue;
        final c = tangent.position;
        canvas.drawLine(
          c + Offset(-half * 0.7, half * 0.7),
          c + Offset(half * 0.7, -half * 0.7),
          hatchPaint,
        );
        if (cross && i.isEven) {
          canvas.drawLine(
            c + Offset(-half * 0.65, -half * 0.65),
            c + Offset(half * 0.65, half * 0.65),
            hatchPaint,
          );
        }
      }
    }
  }

  static void _paintScreentoneDots(
    Canvas canvas,
    Path path, {
    required double size,
    required Color color,
    required BlendMode blendMode,
  }) {
    final dotPaint = Paint()
      ..isAntiAlias = true
      ..color = color
      ..style = PaintingStyle.fill
      ..blendMode = blendMode;
    final spread = math.max(2.2, size * 0.44);
    final dotR = math.max(0.9, size * 0.21);
    for (final metric in path.computeMetrics()) {
      if (metric.length <= 0.0) continue;
      final steps = (metric.length / math.max(3.5, spread * 1.15)).ceil().clamp(
        4,
        240,
      );
      for (int i = 0; i <= steps; i++) {
        final tangent = metric.getTangentForOffset(metric.length * (i / steps));
        if (tangent == null) continue;
        final p = tangent.position;
        final ortho = tangent.vector.distance > 1e-6
            ? Offset(
                -tangent.vector.dy / tangent.vector.distance,
                tangent.vector.dx / tangent.vector.distance,
              )
            : const Offset(0, 1);
        canvas.drawCircle(p, dotR, dotPaint);
        canvas.drawCircle(p + ortho * spread, dotR * 0.88, dotPaint);
        canvas.drawCircle(p - ortho * spread, dotR * 0.88, dotPaint);
      }
    }
  }

  static void _paintSprayMist(
    Canvas canvas,
    Path path, {
    required double size,
    required Color color,
    required BlendMode blendMode,
  }) {
    final dotPaint = Paint()
      ..isAntiAlias = true
      ..color = color
      ..style = PaintingStyle.fill
      ..blendMode = blendMode;
    final spread = math.max(2.4, size * 0.65);
    final rBase = math.max(0.55, size * 0.09);
    for (final metric in path.computeMetrics()) {
      if (metric.length <= 0.0) continue;
      final steps = (metric.length / math.max(2.0, size * 0.22)).ceil().clamp(
        8,
        220,
      );
      for (int i = 0; i <= steps; i++) {
        final tangent = metric.getTangentForOffset(metric.length * (i / steps));
        if (tangent == null) continue;
        final c = tangent.position;
        for (int s = 0; s < 3; s++) {
          final seed = i * 31 + s * 17;
          final a = (seed % 360) * math.pi / 180.0;
          final dist = ((seed * 7) % 100) / 100.0 * spread;
          canvas.drawCircle(
            c + Offset(math.cos(a) * dist, math.sin(a) * dist),
            rBase * (0.7 + ((s + i) % 3) * 0.35),
            dotPaint,
          );
        }
      }
    }
  }

  static void _paintRainbowPath(
    Canvas canvas,
    Path path, {
    required Color baseColor,
    required double size,
    required BlendMode blendMode,
  }) {
    final baseHue = HSLColor.fromColor(baseColor).hue;
    for (final metric in path.computeMetrics()) {
      if (metric.length <= 0.0) continue;
      final segs = (metric.length / math.max(4.0, size * 1.4)).ceil().clamp(
        6,
        72,
      );
      for (int i = 0; i < segs; i++) {
        final t0 = i / segs;
        final t1 = (i + 1.05).clamp(0.0, segs.toDouble()) / segs;
        final hue = (baseHue + i * (360.0 / math.max(6, segs))) % 360.0;
        final segColor = HSLColor.fromAHSL(
          (baseColor.a * 0.85).clamp(0.2, 1.0),
          hue,
          0.78,
          0.56,
        ).toColor();
        canvas.drawPath(
          metric.extractPath(metric.length * t0, metric.length * t1),
          _baseStrokePaint(segColor, size, blendMode),
        );
      }
    }
  }

  static void _paintPixelPath(
    Canvas canvas,
    Path path, {
    required Color color,
    required double size,
    required bool dither,
    required BlendMode blendMode,
  }) {
    final pixelSize = math.max(2.0, (size * 0.55).roundToDouble());
    final paint = Paint()
      ..isAntiAlias = false
      ..color = color
      ..style = PaintingStyle.fill
      ..blendMode = blendMode;
    final drawn = <int>{};
    for (final metric in path.computeMetrics()) {
      if (metric.length <= 0.0) continue;
      final steps = (metric.length / math.max(1.0, pixelSize * 0.5))
          .ceil()
          .clamp(4, 320);
      for (int i = 0; i <= steps; i++) {
        final tangent = metric.getTangentForOffset(metric.length * (i / steps));
        if (tangent == null) continue;
        final gx = (tangent.position.dx / pixelSize).round();
        final gy = (tangent.position.dy / pixelSize).round();
        if (dither && ((gx + gy) & 1) == 1) continue;
        final key = gx * 73856093 ^ gy * 19349663;
        if (!drawn.add(key)) continue;
        canvas.drawRect(
          Rect.fromLTWH(gx * pixelSize, gy * pixelSize, pixelSize, pixelSize),
          paint,
        );
      }
    }
  }

  static void _paintCracklePath(
    Canvas canvas,
    Path path, {
    required double size,
    required Color color,
    required BlendMode blendMode,
  }) {
    final linePaint = _baseStrokePaint(
      color,
      math.max(0.75, size * 0.14),
      blendMode,
    );
    final reach = math.max(2.5, size * 0.72);
    for (final metric in path.computeMetrics()) {
      if (metric.length <= 0.0) continue;
      final steps = (metric.length / math.max(3.5, size * 0.65)).ceil().clamp(
        6,
        140,
      );
      for (int i = 0; i <= steps; i++) {
        final tangent = metric.getTangentForOffset(metric.length * (i / steps));
        if (tangent == null) continue;
        final c = tangent.position;
        final angle = ((i * 67) % 360) * math.pi / 180.0;
        final branch = c + Offset(math.cos(angle), math.sin(angle)) * reach;
        canvas.drawLine(c, branch, linePaint);
        canvas.drawLine(
          branch,
          branch +
              Offset(math.cos(angle + 0.9), math.sin(angle + 0.9)) *
                  (reach * 0.55),
          linePaint,
        );
      }
    }
  }

  static void _paintSpatterPath(
    Canvas canvas,
    Path path, {
    required double size,
    required Color color,
    required BlendMode blendMode,
  }) {
    final dropPaint = Paint()
      ..isAntiAlias = true
      ..color = color
      ..style = PaintingStyle.fill
      ..blendMode = blendMode;
    final spread = math.max(2.8, size * 0.8);
    for (final metric in path.computeMetrics()) {
      if (metric.length <= 0.0) continue;
      final steps = (metric.length / math.max(4.0, size * 0.6)).ceil().clamp(
        6,
        140,
      );
      for (int i = 0; i <= steps; i++) {
        final tangent = metric.getTangentForOffset(metric.length * (i / steps));
        if (tangent == null) continue;
        final c = tangent.position;
        for (int k = 0; k < 2; k++) {
          final h = i * 43 + k * 29;
          final a = (h % 360) * math.pi / 180.0;
          final dist = ((h % 13) / 13.0) * spread;
          final r = math.max(0.8, size * (0.12 + (h % 4) * 0.07));
          canvas.drawCircle(
            c + Offset(math.cos(a) * dist, math.sin(a) * dist),
            r,
            dropPaint,
          );
        }
      }
    }
  }

  static void _paintFurStrands(
    Canvas canvas,
    Path path, {
    required double size,
    required Color color,
    required BlendMode blendMode,
  }) {
    final hairPaint = _baseStrokePaint(
      color,
      math.max(0.65, size * 0.14),
      blendMode,
    );
    final hairLen = math.max(3.5, size * 0.9);
    for (final metric in path.computeMetrics()) {
      if (metric.length <= 0.0) continue;
      final steps = (metric.length / math.max(2.5, size * 0.32)).ceil().clamp(
        8,
        220,
      );
      for (int i = 0; i <= steps; i++) {
        final tangent = metric.getTangentForOffset(metric.length * (i / steps));
        if (tangent == null) continue;
        final dir = tangent.vector.distance > 1e-6
            ? tangent.vector / tangent.vector.distance
            : const Offset(1, 0);
        final tilt = ((i % 5) - 2) * 0.22;
        final cosT = math.cos(tilt);
        final sinT = math.sin(tilt);
        final rotated = Offset(
          dir.dx * cosT - dir.dy * sinT,
          dir.dx * sinT + dir.dy * cosT,
        );
        canvas.drawLine(
          tangent.position,
          tangent.position + rotated * hairLen,
          hairPaint,
        );
      }
    }
  }

  static void _paintFoliageStamps(
    Canvas canvas,
    Path path, {
    required double size,
    required Color color,
    required BlendMode blendMode,
  }) {
    final fill = Paint()
      ..isAntiAlias = true
      ..style = PaintingStyle.fill
      ..blendMode = blendMode;
    final leafSize = math.max(3.2, size * 0.72);
    for (final metric in path.computeMetrics()) {
      if (metric.length <= 0.0) continue;
      final steps = (metric.length / math.max(5.0, leafSize * 1.1))
          .ceil()
          .clamp(4, 110);
      for (int i = 0; i <= steps; i++) {
        final tangent = metric.getTangentForOffset(metric.length * (i / steps));
        if (tangent == null) continue;
        final c = tangent.position;
        final spread = leafSize * 0.65;
        final a1 = ((i * 53) % 360) * math.pi / 180.0;
        final p1 = c + Offset(math.cos(a1) * spread, math.sin(a1) * spread);
        final p2 =
            c -
            Offset(math.cos(a1) * spread * 0.7, math.sin(a1) * spread * 0.7);
        fill.color = _alphaScaled(color, 0.85);
        _drawLeafOval(canvas, p1, leafSize, a1, fill);
        fill.color = _alphaScaled(color, 0.58);
        _drawLeafOval(canvas, p2, leafSize * 0.82, a1 + 0.9, fill);
      }
    }
  }

  static void _drawLeafOval(
    Canvas canvas,
    Offset center,
    double length,
    double angle,
    Paint paint,
  ) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(angle);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset.zero,
        width: length * 1.25,
        height: length * 0.58,
      ),
      paint,
    );
    canvas.restore();
  }

  static void _paintGrassStamps(
    Canvas canvas,
    Path path, {
    required double size,
    required Color color,
    required BlendMode blendMode,
  }) {
    final bladePaint = _baseStrokePaint(
      _alphaScaled(color, 0.86),
      math.max(0.8, size * 0.18),
      blendMode,
    );
    final h = math.max(5.0, size * 1.35);
    for (final metric in path.computeMetrics()) {
      if (metric.length <= 0.0) continue;
      final steps = (metric.length / math.max(4.5, size * 0.85)).ceil().clamp(
        5,
        130,
      );
      for (int i = 0; i <= steps; i++) {
        final tangent = metric.getTangentForOffset(metric.length * (i / steps));
        if (tangent == null) continue;
        final b = tangent.position;
        final lean = ((i % 3) - 1) * (h * 0.25);
        canvas.drawLine(b, b + Offset(-h * 0.28 + lean, -h * 0.85), bladePaint);
        canvas.drawLine(b, b + Offset(lean * 0.5, -h), bladePaint);
        canvas.drawLine(b, b + Offset(h * 0.28 + lean, -h * 0.78), bladePaint);
      }
    }
  }

  static void _paintSparkleStamps(
    Canvas canvas,
    Path path, {
    required double size,
    required Color color,
    required BlendMode blendMode,
  }) {
    final starPaint = Paint()
      ..isAntiAlias = true
      ..color = color
      ..style = PaintingStyle.fill
      ..blendMode = blendMode;
    final starR = math.max(3.2, size * 0.75);
    for (final metric in path.computeMetrics()) {
      if (metric.length <= 0.0) continue;
      final steps = (metric.length / math.max(7.0, starR * 1.8)).ceil().clamp(
        4,
        90,
      );
      for (int i = 0; i <= steps; i++) {
        final tangent = metric.getTangentForOffset(metric.length * (i / steps));
        if (tangent == null) continue;
        final shift = ((i % 3) - 1) * starR * 0.65;
        final r = i.isEven ? starR : starR * 0.62;
        _drawSparkleStar(
          canvas,
          tangent.position + Offset(0, shift),
          r,
          starPaint,
        );
      }
    }
  }

  static void _drawSparkleStar(
    Canvas canvas,
    Offset center,
    double radius,
    Paint paint,
  ) {
    final inner = radius * 0.26;
    final p = Path()
      ..moveTo(center.dx, center.dy - radius)
      ..lineTo(center.dx + inner, center.dy - inner)
      ..lineTo(center.dx + radius, center.dy)
      ..lineTo(center.dx + inner, center.dy + inner)
      ..lineTo(center.dx, center.dy + radius)
      ..lineTo(center.dx - inner, center.dy + inner)
      ..lineTo(center.dx - radius, center.dy)
      ..lineTo(center.dx - inner, center.dy - inner)
      ..close();
    canvas.drawPath(p, paint);
  }

  static void _paintCloudStamps(
    Canvas canvas,
    Path path, {
    required double size,
    required Color color,
    required BlendMode blendMode,
  }) {
    final puffPaint = Paint()
      ..isAntiAlias = true
      ..color = _alphaScaled(color, 0.28)
      ..style = PaintingStyle.fill
      ..blendMode = blendMode
      ..maskFilter = MaskFilter.blur(
        BlurStyle.normal,
        (size * 0.32).clamp(1.0, 18.0),
      );
    final puffR = math.max(3.5, size * 0.92);
    for (final metric in path.computeMetrics()) {
      if (metric.length <= 0.0) continue;
      final steps = (metric.length / math.max(5.0, puffR * 0.9)).ceil().clamp(
        4,
        100,
      );
      for (int i = 0; i <= steps; i++) {
        final tangent = metric.getTangentForOffset(metric.length * (i / steps));
        if (tangent == null) continue;
        final c = tangent.position;
        final dy = ((i % 3) - 1) * (puffR * 0.35);
        canvas.drawCircle(c + Offset(0, dy), puffR, puffPaint);
      }
    }
  }

  static void _paintSpeedLines(
    Canvas canvas,
    Path path, {
    required double size,
    required Color color,
    required BlendMode blendMode,
  }) {
    final linePaint = _baseStrokePaint(
      _alphaScaled(color, 0.78),
      math.max(0.75, size * 0.16),
      blendMode,
    );
    final half = math.max(2.0, size * 0.65);
    for (final offset in [-half, 0.0, half * 0.75]) {
      paintDashedStroke(
        canvas,
        path.shift(Offset(0, offset)),
        linePaint,
        dash: math.max(8.0, size * 2.4),
        gap: math.max(3.5, size * 0.95),
      );
    }
  }
}
