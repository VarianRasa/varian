import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/features/drawing_paper/state/drawing_paper_provider.dart';

enum StudioBrushCursorShape {
  gPen,
  maruPen,
  inkPen,
  fudeBrush,
  marker,
  airbrush,
  pencilRough,
  oilPastel,
  watercolor,
  screentone,
  specialPen,
  hardEraser,
  softEraser,
  vectorEraser,
  smudge,
  blur,
  bucketFill,
  lassoFill,

  // Krita 5 Default Bundle shapes (1-to-1 with StudioBrushCategory)
  basicOpacity,
  basicFlow,
  basicFlowOpacity,
  basicSize,
  basicDetails,
  pencilHard,
  pencil4B,
  pencilTilted,
  pencilQuickShade,
  sketchGraphite,
  charcoalSoft,
  chalkGrainy,
  pastelThin,
  waxCrayon,
  inkPrecision,
  inkFineliner,
  inkRough,
  inkSumiE,
  calligraphyNib,
  quillFeather,
  markerDry,
  highlighter,
  airbrushLinear,
  bristlesDetails,
  bristlesFlatRough,
  bristlesLargeSmooth,
  bristlesGlaze,
  bristlesFlat,
  dryBristles,
  dryBrushing,
  dryRoller,
  dryCreases,
  wetBristles,
  wetBristlesRough,
  wetPaintPlus,
  wetKnife,
  wetTexturedSoft,
  rgbaImpasto,
  blenderRake,
  blenderSmear,
  blenderKnife,
  blenderTissue,
  eraserKneaded,
  fxGlow,
  fxSprayMist,
  fxRainbow,
  pixelArt,
  pixelDither,
  screentoneHatch,
  textureCrackle,
  textureNoise,
  textureSpatter,
  textureFur,
  stampFoliage,
  stampGrass,
  stampSparkles,
  stampClouds,
  stampSpeedLines,
}

class StudioBrushCursorPainter extends CustomPainter {
  final Offset? position;
  final StudioBrushCategory brush;
  final StudioTool tool;
  final Color color;
  final double brushSize;
  final double zoom;

  const StudioBrushCursorPainter({
    this.position,
    this.brush = StudioBrushCategory.gPen,
    this.tool = StudioTool.brush,
    this.color = Colors.black,
    this.brushSize = 6.0,
    this.zoom = 1.0,
  });

  static StudioBrushCursorShape shapeFor(
    StudioBrushCategory brush,
  ) => switch (brush) {
    StudioBrushCategory.gPen => StudioBrushCursorShape.gPen,
    StudioBrushCategory.maruPen => StudioBrushCursorShape.maruPen,
    StudioBrushCategory.inkPen => StudioBrushCursorShape.inkPen,
    StudioBrushCategory.fudeBrush => StudioBrushCursorShape.fudeBrush,
    StudioBrushCategory.marker => StudioBrushCursorShape.marker,
    StudioBrushCategory.airbrush => StudioBrushCursorShape.airbrush,
    StudioBrushCategory.pencilRough => StudioBrushCursorShape.pencilRough,
    StudioBrushCategory.oilPastel => StudioBrushCursorShape.oilPastel,
    StudioBrushCategory.watercolor => StudioBrushCursorShape.watercolor,
    StudioBrushCategory.screentoneBrush => StudioBrushCursorShape.screentone,
    StudioBrushCategory.specialPen => StudioBrushCursorShape.specialPen,
    StudioBrushCategory.eraserHard => StudioBrushCursorShape.hardEraser,
    StudioBrushCategory.eraserSoft => StudioBrushCursorShape.softEraser,
    StudioBrushCategory.eraserVector => StudioBrushCursorShape.vectorEraser,
    StudioBrushCategory.smudge => StudioBrushCursorShape.smudge,
    StudioBrushCategory.blurTool => StudioBrushCursorShape.blur,
    StudioBrushCategory.bucketFill => StudioBrushCursorShape.bucketFill,
    StudioBrushCategory.lassoFill => StudioBrushCursorShape.lassoFill,
    StudioBrushCategory.basicOpacity => StudioBrushCursorShape.basicOpacity,
    StudioBrushCategory.basicFlow => StudioBrushCursorShape.basicFlow,
    StudioBrushCategory.basicFlowOpacity =>
      StudioBrushCursorShape.basicFlowOpacity,
    StudioBrushCategory.basicSize => StudioBrushCursorShape.basicSize,
    StudioBrushCategory.basicDetails => StudioBrushCursorShape.basicDetails,
    StudioBrushCategory.pencilHard => StudioBrushCursorShape.pencilHard,
    StudioBrushCategory.pencil4B => StudioBrushCursorShape.pencil4B,
    StudioBrushCategory.pencilTilted => StudioBrushCursorShape.pencilTilted,
    StudioBrushCategory.pencilQuickShade =>
      StudioBrushCursorShape.pencilQuickShade,
    StudioBrushCategory.sketchGraphite => StudioBrushCursorShape.sketchGraphite,
    StudioBrushCategory.charcoalSoft => StudioBrushCursorShape.charcoalSoft,
    StudioBrushCategory.chalkGrainy => StudioBrushCursorShape.chalkGrainy,
    StudioBrushCategory.pastelThin => StudioBrushCursorShape.pastelThin,
    StudioBrushCategory.waxCrayon => StudioBrushCursorShape.waxCrayon,
    StudioBrushCategory.inkPrecision => StudioBrushCursorShape.inkPrecision,
    StudioBrushCategory.inkFineliner => StudioBrushCursorShape.inkFineliner,
    StudioBrushCategory.inkRough => StudioBrushCursorShape.inkRough,
    StudioBrushCategory.inkSumiE => StudioBrushCursorShape.inkSumiE,
    StudioBrushCategory.calligraphyNib => StudioBrushCursorShape.calligraphyNib,
    StudioBrushCategory.quillFeather => StudioBrushCursorShape.quillFeather,
    StudioBrushCategory.markerDry => StudioBrushCursorShape.markerDry,
    StudioBrushCategory.highlighter => StudioBrushCursorShape.highlighter,
    StudioBrushCategory.airbrushLinear => StudioBrushCursorShape.airbrushLinear,
    StudioBrushCategory.bristlesDetails =>
      StudioBrushCursorShape.bristlesDetails,
    StudioBrushCategory.bristlesFlatRough =>
      StudioBrushCursorShape.bristlesFlatRough,
    StudioBrushCategory.bristlesLargeSmooth =>
      StudioBrushCursorShape.bristlesLargeSmooth,
    StudioBrushCategory.bristlesGlaze => StudioBrushCursorShape.bristlesGlaze,
    StudioBrushCategory.bristlesFlat => StudioBrushCursorShape.bristlesFlat,
    StudioBrushCategory.dryBristles => StudioBrushCursorShape.dryBristles,
    StudioBrushCategory.dryBrushing => StudioBrushCursorShape.dryBrushing,
    StudioBrushCategory.dryRoller => StudioBrushCursorShape.dryRoller,
    StudioBrushCategory.dryCreases => StudioBrushCursorShape.dryCreases,
    StudioBrushCategory.wetBristles => StudioBrushCursorShape.wetBristles,
    StudioBrushCategory.wetBristlesRough =>
      StudioBrushCursorShape.wetBristlesRough,
    StudioBrushCategory.wetPaintPlus => StudioBrushCursorShape.wetPaintPlus,
    StudioBrushCategory.wetKnife => StudioBrushCursorShape.wetKnife,
    StudioBrushCategory.wetTexturedSoft =>
      StudioBrushCursorShape.wetTexturedSoft,
    StudioBrushCategory.rgbaImpasto => StudioBrushCursorShape.rgbaImpasto,
    StudioBrushCategory.blenderRake => StudioBrushCursorShape.blenderRake,
    StudioBrushCategory.blenderSmear => StudioBrushCursorShape.blenderSmear,
    StudioBrushCategory.blenderKnife => StudioBrushCursorShape.blenderKnife,
    StudioBrushCategory.blenderTissue => StudioBrushCursorShape.blenderTissue,
    StudioBrushCategory.eraserKneaded => StudioBrushCursorShape.eraserKneaded,
    StudioBrushCategory.fxGlow => StudioBrushCursorShape.fxGlow,
    StudioBrushCategory.fxSprayMist => StudioBrushCursorShape.fxSprayMist,
    StudioBrushCategory.fxRainbow => StudioBrushCursorShape.fxRainbow,
    StudioBrushCategory.pixelArt => StudioBrushCursorShape.pixelArt,
    StudioBrushCategory.pixelDither => StudioBrushCursorShape.pixelDither,
    StudioBrushCategory.screentoneHatch =>
      StudioBrushCursorShape.screentoneHatch,
    StudioBrushCategory.textureCrackle => StudioBrushCursorShape.textureCrackle,
    StudioBrushCategory.textureNoise => StudioBrushCursorShape.textureNoise,
    StudioBrushCategory.textureSpatter => StudioBrushCursorShape.textureSpatter,
    StudioBrushCategory.textureFur => StudioBrushCursorShape.textureFur,
    StudioBrushCategory.stampFoliage => StudioBrushCursorShape.stampFoliage,
    StudioBrushCategory.stampGrass => StudioBrushCursorShape.stampGrass,
    StudioBrushCategory.stampSparkles => StudioBrushCursorShape.stampSparkles,
    StudioBrushCategory.stampClouds => StudioBrushCursorShape.stampClouds,
    StudioBrushCategory.stampSpeedLines =>
      StudioBrushCursorShape.stampSpeedLines,
  };

  static StudioBrushCursorShape shapeForTool(
    StudioBrushCategory brush,
    StudioTool tool,
  ) => switch (tool) {
    StudioTool.eraser => switch (brush) {
      StudioBrushCategory.eraserSoft => StudioBrushCursorShape.softEraser,
      StudioBrushCategory.eraserKneaded => StudioBrushCursorShape.eraserKneaded,
      StudioBrushCategory.eraserVector => StudioBrushCursorShape.vectorEraser,
      _ => StudioBrushCursorShape.hardEraser,
    },
    StudioTool.smudge =>
      brush == StudioBrushCategory.blenderRake
          ? StudioBrushCursorShape.blenderRake
          : StudioBrushCursorShape.smudge,
    StudioTool.blur => StudioBrushCursorShape.blur,
    StudioTool.bucketFill => StudioBrushCursorShape.bucketFill,
    StudioTool.lassoFill => StudioBrushCursorShape.lassoFill,
    _ => shapeFor(brush),
  };

  @override
  void paint(Canvas canvas, Size size) {
    final cursorPosition = position;
    if (cursorPosition == null) return;
    paintCursor(
      canvas,
      position: cursorPosition,
      brush: brush,
      tool: tool,
      color: color,
      brushSize: brushSize,
      zoom: zoom,
    );
  }

  static void paintCursor(
    Canvas canvas, {
    required Offset position,
    required StudioBrushCategory brush,
    StudioTool tool = StudioTool.brush,
    required Color color,
    required double brushSize,
    double zoom = 1.0,
  }) {
    final shape = shapeForTool(brush, tool);
    final safeZoom = math.max(0.01, zoom);
    final radius = math.max(5.0, brushSize * safeZoom / 2);
    final cursorColor = switch (shape) {
      StudioBrushCursorShape.hardEraser ||
      StudioBrushCursorShape.softEraser ||
      StudioBrushCursorShape.eraserKneaded ||
      StudioBrushCursorShape.vectorEraser => const Color(0xFFEF4444),
      _ => color,
    };
    final stroke = Paint()
      ..color = cursorColor.withValues(alpha: 0.95)
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.0, 1.5 / safeZoom)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()
      ..color = cursorColor.withValues(alpha: 0.10)
      ..style = PaintingStyle.fill;

    switch (shape) {
      case StudioBrushCursorShape.gPen:
        _polygon(
          canvas,
          position,
          radius,
          const [Offset(0, -1), Offset(-0.62, 0.62), Offset(0.62, 0.62)],
          stroke,
          fill,
        );
        canvas.drawLine(
          position.translate(0, -radius * 0.1),
          position.translate(0, radius * 0.62),
          stroke,
        );
      case StudioBrushCursorShape.maruPen:
        canvas.drawCircle(position, radius, fill);
        canvas.drawCircle(position, radius, stroke);
        canvas.drawCircle(position, math.max(1.5, radius * 0.18), stroke);
      case StudioBrushCursorShape.inkPen:
        _polygon(canvas, position, radius, const [
          Offset(0, -1),
          Offset(0.62, 0),
          Offset(0, 1),
          Offset(-0.62, 0),
        ], stroke);
        canvas.drawLine(
          position.translate(-radius * 0.42, radius * 0.42),
          position.translate(radius * 0.42, -radius * 0.42),
          stroke,
        );
      case StudioBrushCursorShape.fudeBrush:
        _polygon(
          canvas,
          position,
          radius,
          const [
            Offset(0, -1),
            Offset(0.75, -0.35),
            Offset(0.55, 0.72),
            Offset(0, 1),
            Offset(-0.55, 0.72),
            Offset(-0.75, -0.35),
          ],
          stroke,
          fill,
        );
      case StudioBrushCursorShape.marker:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: position,
              width: radius * 2,
              height: radius * 1.35,
            ),
            Radius.circular(radius * 0.18),
          ),
          stroke,
        );
      case StudioBrushCursorShape.airbrush:
        canvas.drawCircle(position, radius, fill);
        canvas.drawCircle(position, radius, stroke);
        for (final offset in const [
          Offset(-0.35, -0.25),
          Offset(0.30, -0.18),
          Offset(0.12, 0.32),
        ]) {
          canvas.drawCircle(
            position + Offset(offset.dx * radius, offset.dy * radius),
            math.max(1.0, radius * 0.10),
            stroke,
          );
        }
      case StudioBrushCursorShape.pencilRough:
        _polygon(
          canvas,
          position,
          radius,
          const [
            Offset(0, -1),
            Offset(0.72, 0.45),
            Offset(0, 1),
            Offset(-0.72, 0.45),
          ],
          stroke,
          fill,
        );
        canvas.drawLine(
          position.translate(-radius * 0.42, radius * 0.45),
          position.translate(radius * 0.42, radius * 0.45),
          stroke,
        );
      case StudioBrushCursorShape.oilPastel:
        canvas.drawOval(
          Rect.fromCenter(
            center: position,
            width: radius * 2,
            height: radius * 1.45,
          ),
          fill,
        );
        canvas.drawOval(
          Rect.fromCenter(
            center: position,
            width: radius * 2,
            height: radius * 1.45,
          ),
          stroke,
        );
        canvas.drawLine(
          position.translate(-radius * 0.35, radius * 0.25),
          position.translate(radius * 0.35, -radius * 0.25),
          stroke,
        );
      case StudioBrushCursorShape.watercolor:
        canvas.drawCircle(position, radius, fill);
        canvas.drawCircle(position, radius, stroke);
        canvas.drawCircle(
          position,
          radius * 0.62,
          Paint()
            ..color = cursorColor.withValues(alpha: 0.45)
            ..style = PaintingStyle.stroke
            ..strokeWidth = stroke.strokeWidth,
        );
      case StudioBrushCursorShape.screentone:
        canvas.drawRect(
          Rect.fromCenter(
            center: position,
            width: radius * 2,
            height: radius * 2,
          ),
          stroke,
        );
        for (int x = -1; x <= 1; x++) {
          for (int y = -1; y <= 1; y++) {
            canvas.drawCircle(
              position + Offset(x * radius * 0.45, y * radius * 0.45),
              math.max(0.8, radius * 0.08),
              stroke,
            );
          }
        }
      case StudioBrushCursorShape.specialPen:
        _star(canvas, position, radius, stroke);
      case StudioBrushCursorShape.hardEraser:
        canvas.drawRect(
          Rect.fromCenter(
            center: position,
            width: radius * 2,
            height: radius * 1.6,
          ),
          fill,
        );
        canvas.drawRect(
          Rect.fromCenter(
            center: position,
            width: radius * 2,
            height: radius * 1.6,
          ),
          stroke,
        );
        canvas.drawLine(
          position.translate(-radius * 0.65, radius * 0.55),
          position.translate(radius * 0.65, -radius * 0.55),
          stroke,
        );
      case StudioBrushCursorShape.softEraser:
        canvas.drawCircle(position, radius, fill);
        canvas.drawCircle(position, radius, stroke);
        canvas.drawCircle(position, radius * 0.55, stroke);
      case StudioBrushCursorShape.vectorEraser:
        _cross(canvas, position, radius, stroke);
      case StudioBrushCursorShape.smudge:
        final path = Path()
          ..moveTo(position.dx - radius, position.dy)
          ..cubicTo(
            position.dx - radius * 0.35,
            position.dy - radius,
            position.dx + radius * 0.35,
            position.dy + radius,
            position.dx + radius,
            position.dy,
          );
        canvas.drawPath(path, stroke);
        canvas.drawCircle(position, radius * 0.16, fill);
      case StudioBrushCursorShape.blur:
        canvas.drawCircle(position, radius, stroke);
        canvas.drawCircle(position, radius * 0.62, stroke);
        canvas.drawCircle(position, radius * 0.25, fill);
      case StudioBrushCursorShape.bucketFill:
        _bucket(canvas, position, radius, stroke, fill);
      case StudioBrushCursorShape.lassoFill:
        final path = Path()
          ..addOval(
            Rect.fromCenter(
              center: position,
              width: radius * 2,
              height: radius * 1.45,
            ),
          )
          ..moveTo(position.dx + radius * 0.65, position.dy + radius * 0.45)
          ..lineTo(position.dx + radius * 1.15, position.dy + radius * 0.90);
        canvas.drawPath(path, stroke);
      case StudioBrushCursorShape.eraserKneaded:
        _polygon(
          canvas,
          position,
          radius,
          const [
            Offset(-0.75, -0.3),
            Offset(0.2, -0.85),
            Offset(0.85, 0.25),
            Offset(-0.25, 0.8),
          ],
          stroke,
          fill,
        );
      case StudioBrushCursorShape.basicOpacity:
      case StudioBrushCursorShape.basicFlow:
      case StudioBrushCursorShape.basicFlowOpacity:
      case StudioBrushCursorShape.basicSize:
      case StudioBrushCursorShape.basicDetails:
      case StudioBrushCursorShape.inkPrecision:
      case StudioBrushCursorShape.inkFineliner:
        canvas.drawCircle(position, radius, stroke);
        canvas.drawCircle(position, math.max(1.2, radius * 0.2), stroke);
      case StudioBrushCursorShape.inkRough:
      case StudioBrushCursorShape.inkSumiE:
      case StudioBrushCursorShape.calligraphyNib:
      case StudioBrushCursorShape.quillFeather:
        canvas.drawLine(
          position.translate(-radius * 0.72, radius * 0.72),
          position.translate(radius * 0.72, -radius * 0.72),
          stroke,
        );
        canvas.drawCircle(position, radius * 0.85, stroke);
      case StudioBrushCursorShape.pencilHard:
      case StudioBrushCursorShape.pencil4B:
      case StudioBrushCursorShape.pencilTilted:
      case StudioBrushCursorShape.pencilQuickShade:
      case StudioBrushCursorShape.sketchGraphite:
      case StudioBrushCursorShape.charcoalSoft:
      case StudioBrushCursorShape.chalkGrainy:
      case StudioBrushCursorShape.pastelThin:
      case StudioBrushCursorShape.waxCrayon:
        _polygon(
          canvas,
          position,
          radius,
          const [
            Offset(0, -1),
            Offset(0.72, 0.45),
            Offset(0, 1),
            Offset(-0.72, 0.45),
          ],
          stroke,
          fill,
        );
      case StudioBrushCursorShape.markerDry:
      case StudioBrushCursorShape.highlighter:
      case StudioBrushCursorShape.pixelArt:
      case StudioBrushCursorShape.pixelDither:
        canvas.drawRect(
          Rect.fromCenter(
            center: position,
            width: radius * 1.9,
            height: radius * 1.9,
          ),
          stroke,
        );
      case StudioBrushCursorShape.airbrushLinear:
      case StudioBrushCursorShape.wetBristles:
      case StudioBrushCursorShape.wetBristlesRough:
      case StudioBrushCursorShape.wetPaintPlus:
      case StudioBrushCursorShape.wetTexturedSoft:
      case StudioBrushCursorShape.fxSprayMist:
      case StudioBrushCursorShape.stampClouds:
      case StudioBrushCursorShape.textureNoise:
      case StudioBrushCursorShape.textureSpatter:
        canvas.drawCircle(position, radius, fill);
        canvas.drawCircle(position, radius, stroke);
        canvas.drawCircle(position, radius * 0.45, stroke);
      case StudioBrushCursorShape.bristlesDetails:
      case StudioBrushCursorShape.bristlesFlatRough:
      case StudioBrushCursorShape.bristlesLargeSmooth:
      case StudioBrushCursorShape.bristlesGlaze:
      case StudioBrushCursorShape.bristlesFlat:
      case StudioBrushCursorShape.dryBristles:
      case StudioBrushCursorShape.dryBrushing:
      case StudioBrushCursorShape.dryRoller:
      case StudioBrushCursorShape.dryCreases:
      case StudioBrushCursorShape.rgbaImpasto:
        canvas.drawRect(
          Rect.fromCenter(
            center: position,
            width: radius * 1.9,
            height: radius * 1.15,
          ),
          stroke,
        );
        for (int i = -1; i <= 1; i++) {
          canvas.drawLine(
            position.translate(i * radius * 0.5, -radius * 0.45),
            position.translate(i * radius * 0.5, radius * 0.45),
            stroke,
          );
        }
      case StudioBrushCursorShape.wetKnife:
      case StudioBrushCursorShape.blenderRake:
      case StudioBrushCursorShape.blenderSmear:
      case StudioBrushCursorShape.blenderKnife:
      case StudioBrushCursorShape.blenderTissue:
        canvas.drawCircle(position, radius, stroke);
        for (int i = -1; i <= 1; i++) {
          canvas.drawLine(
            position.translate(-radius * 0.5, i * radius * 0.42),
            position.translate(radius * 0.5, i * radius * 0.42),
            stroke,
          );
        }
      case StudioBrushCursorShape.fxGlow:
      case StudioBrushCursorShape.fxRainbow:
      case StudioBrushCursorShape.stampSparkles:
        _star(canvas, position, radius, stroke);
      case StudioBrushCursorShape.screentoneHatch:
      case StudioBrushCursorShape.textureCrackle:
      case StudioBrushCursorShape.textureFur:
      case StudioBrushCursorShape.stampFoliage:
      case StudioBrushCursorShape.stampGrass:
      case StudioBrushCursorShape.stampSpeedLines:
        canvas.drawCircle(position, radius, stroke);
        _cross(canvas, position, radius * 0.65, stroke);
    }
  }

  static void _polygon(
    Canvas canvas,
    Offset center,
    double radius,
    List<Offset> points,
    Paint stroke, [
    Paint? fill,
  ]) {
    final path = Path();
    for (int i = 0; i < points.length; i++) {
      final point =
          center + Offset(points[i].dx * radius, points[i].dy * radius);
      if (i == 0) {
        path.moveTo(point.dx, point.dy);
      } else {
        path.lineTo(point.dx, point.dy);
      }
    }
    path.close();
    if (fill != null) canvas.drawPath(path, fill);
    canvas.drawPath(path, stroke);
  }

  static void _cross(
    Canvas canvas,
    Offset center,
    double radius,
    Paint stroke,
  ) {
    canvas.drawLine(
      center.translate(-radius, -radius),
      center.translate(radius, radius),
      stroke,
    );
    canvas.drawLine(
      center.translate(-radius, radius),
      center.translate(radius, -radius),
      stroke,
    );
  }

  static void _star(Canvas canvas, Offset center, double radius, Paint stroke) {
    final points = <Offset>[];
    for (int i = 0; i < 10; i++) {
      final angle = -math.pi / 2 + i * math.pi / 5;
      final r = i.isEven ? radius : radius * 0.42;
      points.add(Offset(math.cos(angle) * r, math.sin(angle) * r));
    }
    _polygon(canvas, center, 1, points, stroke);
  }

  static void _bucket(
    Canvas canvas,
    Offset center,
    double radius,
    Paint stroke,
    Paint fill,
  ) {
    _polygon(
      canvas,
      center,
      radius,
      const [
        Offset(-0.72, -0.25),
        Offset(0.72, -0.25),
        Offset(0.50, 0.72),
        Offset(-0.50, 0.72),
      ],
      stroke,
      fill,
    );
    canvas.drawArc(
      Rect.fromCircle(
        center: center.translate(0, -radius * 0.18),
        radius: radius * 0.68,
      ),
      math.pi,
      math.pi,
      false,
      stroke,
    );
  }

  @override
  bool shouldRepaint(covariant StudioBrushCursorPainter oldDelegate) =>
      oldDelegate.position != position ||
      oldDelegate.brush != brush ||
      oldDelegate.tool != tool ||
      oldDelegate.color != color ||
      oldDelegate.brushSize != brushSize ||
      oldDelegate.zoom != zoom;
}
