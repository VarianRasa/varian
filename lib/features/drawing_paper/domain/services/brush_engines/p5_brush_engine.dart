import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';

import '../../models/brush_engine_config.dart';
import 'mypaint_hokusai_engine.dart';
import 'saier_capy_engine.dart';

/// Pure-Dart implementation of `acamposuribe/p5.brush`:
/// - All 11 built-in archetypes (`2H`, `HB`, `2B`, `cpencil`, `pen`, `rotring`,
///   `spray`, `marker`, `marker2`, `charcoal`, `hatch_brush`)
/// - 7 built-in vector flow fields (`hand`, `curved`, `zigzag`, `waves`,
///   `seabed`, `spiral`, `truncated`)
/// - Catmull-Rom spline smoothing (`tightness`)
/// - Watercolor bleed fill + border pooling + texture scatter + wash
/// - Hand-drawn hatching & cross-hatching fills (`distance`, `angle`, `rand`,
///   `continuous`, `gradient`, `cross`)
abstract final class P5BrushEngine {
  /// Returns the vector field angle (radians) at document coordinate `(x, y)`.
  static double fieldAngleAt(
    P5VectorFieldType type,
    double x,
    double y, {
    double scale = 1.0,
  }) {
    final s = math.max(0.2, scale) * 0.009;
    final sx = x * s;
    final sy = y * s;
    return switch (type) {
      P5VectorFieldType.none => 0.0,
      P5VectorFieldType.hand => math.sin(sx * 1.3 + sy * 0.7) * 0.28,
      P5VectorFieldType.curved =>
        math.sin(sx * 1.4) * 1.1 + math.cos(sy * 1.1) * 0.7,
      P5VectorFieldType.zigzag =>
        ((sx.floor() % 2 == 0) ? 0.55 : -0.55) + math.sin(sy) * 0.2,
      P5VectorFieldType.waves => math.sin(sy * 2.1 + math.sin(sx * 0.9)) * 0.95,
      P5VectorFieldType.seabed =>
        math.sin(sx * 0.8 + math.cos(sy * 0.7) * 1.4) * 1.35,
      P5VectorFieldType.spiral => math.atan2(sy - 1.5, sx - 1.5) + math.pi / 2,
      P5VectorFieldType.columns =>
        math.sin(sx * 0.78 + math.sin(sy * 0.18) * 0.46) * 0.92,
      P5VectorFieldType.truncated =>
        ((math.sin(sx * 1.2 + sy * 1.2) * 3.0).round() / 3.0) * math.pi * 0.65,
    };
  }

  /// Evaluates Catmull-Rom spline interpolation with `tightness` in `[0, 1]`.
  static List<DrawingStrokePoint> smoothSpline(
    List<DrawingStrokePoint> points, {
    double tightness = 0.45,
    int subdivisions = 4,
  }) {
    if (points.length < 3) return points;
    final tension = (1.0 - tightness.clamp(0.0, 1.0)) * 0.5;
    final out = <DrawingStrokePoint>[points.first];
    for (int i = 0; i < points.length - 1; i++) {
      final p0 = i == 0 ? points[i] : points[i - 1];
      final p1 = points[i];
      final p2 = points[i + 1];
      final p3 = i + 2 < points.length ? points[i + 2] : p2;

      for (int step = 1; step <= subdivisions; step++) {
        final t = step / subdivisions;
        final t2 = t * t;
        final t3 = t2 * t;
        final m1x = (p2.x - p0.x) * tension;
        final m1y = (p2.y - p0.y) * tension;
        final m2x = (p3.x - p1.x) * tension;
        final m2y = (p3.y - p1.y) * tension;

        final h00 = 2 * t3 - 3 * t2 + 1;
        final h10 = t3 - 2 * t2 + t;
        final h01 = -2 * t3 + 3 * t2;
        final h11 = t3 - t2;

        out.add(
          DrawingStrokePoint(
            x: h00 * p1.x + h10 * m1x + h01 * p2.x + h11 * m2x,
            y: h00 * p1.y + h10 * m1y + h01 * p2.y + h11 * m2y,
            pressure: p1.pressure + (p2.pressure - p1.pressure) * t,
            tilt: p1.tilt + (p2.tilt - p1.tilt) * t,
            azimuth: p1.azimuth + (p2.azimuth - p1.azimuth) * t,
            speed: p1.speed + (p2.speed - p1.speed) * t,
            timestamp: (p1.timestamp + (p2.timestamp - p1.timestamp) * t)
                .round(),
          ),
        );
      }
    }
    return out;
  }

  /// Paints a complete `p5.brush` stroke (optional flow-field warping,
  /// optional watercolor bleed fill, optional hatching fill, plus natural
  /// media tip rendering).
  static void paintStroke(
    Canvas canvas,
    DrawingStroke stroke,
    BrushStudioConfig studioConfig, {
    required double baseOpacity,
    required Color paperColor,
  }) {
    if (stroke.points.isEmpty) return;
    final p5 = studioConfig.p5;
    final rng = DeterministicRandom(
      MyPaintHokusaiEngine.seedForStroke(stroke.id),
    );
    final strokeNoise = (1.0 + rng.nextGaussian() * p5.noise * 0.16).clamp(
      0.5,
      1.25,
    );
    final noiseAdjustedBaseOpacity = (baseOpacity * strokeNoise).clamp(
      0.02,
      1.0,
    );

    var pts = smoothSpline(
      stroke.points,
      tightness: p5.splineTightness,
      subdivisions: stroke.points.length > 80 ? 2 : 4,
    );

    // Apply vector flow field deflection when enabled.
    if (p5.fieldType != P5VectorFieldType.none && p5.fieldStrength > 0.01) {
      final amp = stroke.size * p5.fieldStrength * 1.4;
      pts = [
        for (final p in pts)
          () {
            final angle = fieldAngleAt(
              p5.fieldType,
              p.x,
              p.y,
              scale: p5.fieldScale,
            );
            return p.copyWith(
              x: p.x + math.cos(angle) * amp,
              y: p.y + math.sin(angle) * amp,
            );
          }(),
      ];
    }

    // Optional watercolor bleed fill / wash inside the stroke polygon
    if (p5.fillEnabled && !stroke.isEraser && pts.length >= 3) {
      paintWatercolorFill(
        canvas,
        pts.map((p) => p.offset).toList(),
        color: stroke.color,
        opacity: (noiseAdjustedBaseOpacity * (p5.opacity / 255.0)).clamp(
          0.08,
          0.9,
        ),
        p5: p5,
        rng: rng,
      );
    }

    if (p5.massEnabled && !stroke.isEraser && pts.length >= 3) {
      paintMassFill(
        canvas,
        pts.map((p) => p.offset).toList(),
        color: stroke.color,
        opacity: noiseAdjustedBaseOpacity,
        p5: p5,
        rng: rng,
      );
    }

    // Optional hatching / cross-hatching fill inside the stroke polygon
    if (p5.hatchEnabled && !stroke.isEraser && pts.length >= 3) {
      paintHatchFill(
        canvas,
        pts.map((p) => p.offset).toList(),
        color: stroke.color.withValues(alpha: noiseAdjustedBaseOpacity),
        p5: p5,
        rng: rng,
      );
    }

    // Paint the natural-media brush line along pts
    final noisyAlpha = (noiseAdjustedBaseOpacity * (p5.opacity / 255.0)).clamp(
      0.02,
      1.0,
    );
    final weightScale = (p5.weight / 1.2).clamp(0.35, 3.5);
    final baseRadius = math.max(0.55, stroke.size * 0.45 * weightScale);

    switch (p5.tipType) {
      case P5TipType.spray:
        _paintSpray(
          canvas,
          pts,
          radius: baseRadius,
          color: stroke.color,
          alpha: noisyAlpha,
          p5: p5,
          rng: rng,
          isEraser: stroke.isEraser,
        );
      case P5TipType.marker:
        _paintMarker(
          canvas,
          pts,
          radius: baseRadius,
          color: stroke.color,
          alpha: noisyAlpha,
          p5: p5,
          rng: rng,
          isEraser: stroke.isEraser,
        );
      case P5TipType.defaultTip:
      case P5TipType.custom:
      case P5TipType.image:
        _paintNaturalTip(
          canvas,
          pts,
          radius: baseRadius,
          color: stroke.color,
          alpha: noisyAlpha,
          p5: p5,
          rng: rng,
          isEraser: stroke.isEraser,
          paperColor: paperColor,
        );
    }

    if (!stroke.isEraser &&
        p5.markerTip &&
        (p5.tipType == P5TipType.marker ||
            p5.tipType == P5TipType.custom ||
            p5.tipType == P5TipType.image)) {
      _paintTipBuildup(
        canvas,
        pts,
        radius: baseRadius,
        color: stroke.color,
        alpha: noisyAlpha,
        tip: p5.tipAsset,
        nibAngle: p5.nibAngle,
        nibThickness: p5.nibThickness,
      );
    }
  }

  /// Renders `p5.brush` organic watercolor polygon fill (`fill` / `fillBleed`
  /// / `fillTexture` / `wash`).
  static void paintWatercolorFill(
    Canvas canvas,
    List<Offset> polygon, {
    required Color color,
    required double opacity,
    required P5BrushConfig p5,
    required DeterministicRandom rng,
  }) {
    if (polygon.length < 3) return;
    final basePath = Path()..moveTo(polygon.first.dx, polygon.first.dy);
    for (int i = 1; i < polygon.length; i++) {
      basePath.lineTo(polygon[i].dx, polygon[i].dy);
    }
    basePath.close();

    if (p5.washOnly) {
      canvas.drawPath(
        basePath,
        Paint()
          ..isAntiAlias = true
          ..style = PaintingStyle.fill
          ..color = color.withValues(alpha: opacity * 0.65),
      );
      return;
    }

    final bounds = basePath.getBounds();
    final center = bounds.center;
    final bleedScale = p5.fillBleedDirection == 'in'
        ? (1.0 - p5.fillBleedStrength * 0.16)
        : (1.0 + p5.fillBleedStrength * 0.18);

    // 3 overlapping organic bleed lobes
    final layers = 3;
    for (int layer = 0; layer < layers; layer++) {
      final path = Path();
      for (int i = 0; i < polygon.length; i++) {
        final v = polygon[i] - center;
        final jitter = 1.0 + rng.nextSigned() * p5.fillBleedStrength * 0.22;
        final factor = (layer == 0 ? bleedScale : 1.0) * jitter;
        final pt = center + v * factor;
        if (i == 0) {
          path.moveTo(pt.dx, pt.dy);
        } else {
          path.lineTo(pt.dx, pt.dy);
        }
      }
      path.close();
      canvas.drawPath(
        path,
        Paint()
          ..isAntiAlias = true
          ..style = PaintingStyle.fill
          ..color = color.withValues(
            alpha: (opacity * (0.24 + layer * 0.08)).clamp(0.04, 0.55),
          )
          ..maskFilter = p5.fillSoftness > 0.05
              ? MaskFilter.blur(
                  BlurStyle.normal,
                  (p5.fillSoftness * 10.0 * (1.2 - layer * 0.25)).clamp(
                    0.5,
                    16.0,
                  ),
                )
              : null,
      );
    }

    // Dried border pigment pooling
    if (p5.fillBorder > 0.04) {
      final edgeColor = SpectralPigmentMixer.mix(
        color,
        const Color(0xFF18181B),
        0.35,
      );
      canvas.drawPath(
        basePath,
        Paint()
          ..isAntiAlias = true
          ..style = PaintingStyle.stroke
          ..strokeWidth = (1.5 + p5.fillBorder * 3.2).clamp(1.0, 5.0)
          ..color = edgeColor.withValues(
            alpha: (opacity * p5.fillBorder * 0.55).clamp(0.04, 0.45),
          )
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.4),
      );
    }

    // Granular pigment texture speckles
    if (p5.fillTexture > 0.05) {
      canvas.save();
      canvas.clipPath(basePath);
      final count = (bounds.width * bounds.height / 420.0 * p5.fillTexture)
          .round()
          .clamp(12, 180);
      final dotPaint = Paint()..isAntiAlias = true;
      for (int i = 0; i < count; i++) {
        final px = bounds.left + rng.nextDouble() * bounds.width;
        final py = bounds.top + rng.nextDouble() * bounds.height;
        final r = (0.8 + rng.nextDouble() * 3.0) * (0.6 + p5.fillScatter);
        dotPaint.color = color.withValues(
          alpha: (opacity * p5.fillTexture * (0.08 + rng.nextDouble() * 0.14))
              .clamp(0.02, 0.28),
        );
        canvas.drawCircle(Offset(px, py), r, dotPaint);
      }
      canvas.restore();
    }
  }

  /// Renders `p5.brush` parallel / cross-hatching lines inside [polygon].
  static void paintHatchFill(
    Canvas canvas,
    List<Offset> polygon, {
    required Color color,
    required P5BrushConfig p5,
    required DeterministicRandom rng,
  }) {
    if (polygon.length < 3) return;
    final clipPath = Path()..moveTo(polygon.first.dx, polygon.first.dy);
    for (int i = 1; i < polygon.length; i++) {
      clipPath.lineTo(polygon[i].dx, polygon[i].dy);
    }
    clipPath.close();

    final bounds = clipPath.getBounds();
    final center = bounds.center;
    final diag = math.sqrt(
      bounds.width * bounds.width + bounds.height * bounds.height,
    );
    final angles = p5.hatchCross
        ? [p5.hatchAngle, p5.hatchAngle + 90.0]
        : [p5.hatchAngle];
    final step = p5.hatchDistance.clamp(2.5, 42.0);
    final paint = Paint()
      ..isAntiAlias = true
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = (p5.weight * 0.9).clamp(0.6, 4.0)
      ..color = color;

    canvas.save();
    canvas.clipPath(clipPath);
    for (final deg in angles) {
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.rotate(deg * math.pi / 180.0);
      var y = -diag * 0.55;
      var lineIdx = 0;
      while (y <= diag * 0.55 && lineIdx < 240) {
        final jitterY = p5.hatchContinuous
            ? 0.0
            : rng.nextSigned() * p5.hatchRand * step * 0.45;
        final wobble = p5.hatchContinuous
            ? 0.0
            : rng.nextSigned() * p5.hatchRand * 2.5;
        final path = Path()
          ..moveTo(-diag * 0.55, y + jitterY)
          ..quadraticBezierTo(
            0,
            y + jitterY + wobble,
            diag * 0.55,
            y + jitterY,
          );
        canvas.drawPath(path, paint);
        final gradFactor = 1.0 + p5.hatchGradient * (lineIdx * 0.04);
        y += step * gradFactor;
        lineIdx++;
      }
      canvas.restore();
    }
    canvas.restore();
  }

  /// Adds p5.brush style massing as clipped hand-filled arc or scribble layers.
  static void paintMassFill(
    Canvas canvas,
    List<Offset> polygon, {
    required Color color,
    required double opacity,
    required P5BrushConfig p5,
    required DeterministicRandom rng,
  }) {
    if (polygon.length < 3) return;
    final shape = Path()..moveTo(polygon.first.dx, polygon.first.dy);
    for (int i = 1; i < polygon.length; i++) {
      shape.lineTo(polygon[i].dx, polygon[i].dy);
    }
    shape.close();
    final bounds = shape.getBounds();
    if (bounds.width < 1 || bounds.height < 1) return;
    final layers = (1 + p5.massStrength * 2).round().clamp(1, 3);
    final density = 0.25 + p5.massStrength * 0.75;
    final precision = p5.massPrecision.clamp(0.0, 1.0);
    final nominalGap = math.max(2.0, 7.0 - p5.massStrength * 4.0);
    final count = (bounds.height / nominalGap * density).ceil().clamp(2, 72);
    final paint = Paint()
      ..isAntiAlias = true
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = (1.0 + p5.weight * 0.45).clamp(1.0, 6.0);

    canvas.save();
    canvas.clipPath(shape);
    for (int layer = 0; layer < layers; layer++) {
      final layerAlpha = (opacity * (0.12 + p5.massStrength * 0.18) / layers)
          .clamp(0.02, 0.3);
      paint.color = color.withValues(alpha: layerAlpha);
      final layerOffset = (layer - (layers - 1) / 2) * paint.strokeWidth * 0.7;
      for (int i = 0; i < count; i++) {
        final progress = i / math.max(1, count - 1);
        final gradientScale = 1.0 + p5.massGradient * (progress - 0.5);
        final y = bounds.top + progress * bounds.height + layerOffset;
        final jitter = (1.0 - precision) * nominalGap * rng.nextSigned();
        final amplitude =
            bounds.height *
            (0.015 + (1.0 - precision) * 0.05) *
            (0.7 + rng.nextDouble() * 0.6);
        final path = Path();
        if (p5.massStyle == 'scribble') {
          final startX = bounds.left - bounds.width * 0.08;
          final endX = bounds.right + bounds.width * 0.08;
          const segments = 8;
          path.moveTo(startX, y + jitter);
          for (int segment = 1; segment <= segments; segment++) {
            final x = startX + (endX - startX) * segment / segments;
            final direction = segment.isEven ? -1.0 : 1.0;
            final stepJitter = (1.0 - precision) * amplitude * rng.nextSigned();
            path.lineTo(
              x,
              y + jitter + direction * amplitude * gradientScale + stepJitter,
            );
          }
        } else {
          path.moveTo(bounds.left - bounds.width * 0.08, y + jitter);
          path.cubicTo(
            bounds.left + bounds.width * 0.28,
            y - amplitude * gradientScale,
            bounds.left + bounds.width * 0.72,
            y + amplitude * gradientScale,
            bounds.right + bounds.width * 0.08,
            y + jitter,
          );
        }
        canvas.drawPath(path, paint);
      }
    }
    if (p5.massOutline) {
      canvas.drawPath(
        shape,
        Paint()
          ..isAntiAlias = true
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0
          ..color = color.withValues(alpha: (opacity * 0.55).clamp(0.05, 0.55)),
      );
    }
    canvas.restore();
  }

  static void _paintNaturalTip(
    Canvas canvas,
    List<DrawingStrokePoint> pts, {
    required double radius,
    required Color color,
    required double alpha,
    required P5BrushConfig p5,
    required DeterministicRandom rng,
    required bool isEraser,
    required Color paperColor,
  }) {
    final spacing = math.max(0.08, p5.spacing);
    final countPerStep = math.max(1, (p5.quality * 0.45).round()).clamp(1, 7);
    final paint = Paint()
      ..isAntiAlias = true
      ..style = PaintingStyle.fill
      ..blendMode = isEraser ? BlendMode.clear : BlendMode.srcOver;

    for (int i = 0; i < pts.length; i++) {
      final p0 = pts[i];
      final p1 = i + 1 < pts.length ? pts[i + 1] : p0;
      final segLen = (p1.offset - p0.offset).distance;
      final steps = i + 1 >= pts.length
          ? (pts.length == 1 ? 1 : 0)
          : math
                .max(1, (segLen / math.max(0.9, radius * spacing)).ceil())
                .clamp(1, 140);

      for (int s = 0; s < steps; s++) {
        final t = steps == 1 ? 0.0 : s / steps;
        final pos = Offset.lerp(p0.offset, p1.offset, t)!;
        final rawP = (p0.pressure + (p1.pressure - p0.pressure) * t).clamp(
          0.05,
          1.0,
        );
        final curvedP = _evalP5Pressure(rawP, p5);
        final dotR = (radius * curvedP * (0.45 + 0.55 * p5.definition)).clamp(
          0.45,
          radius * 2.2,
        );

        for (int k = 0; k < countPerStep; k++) {
          final vib = p5.vibration * radius * 0.35;
          final offset = Offset(
            rng.nextGaussian() * vib,
            rng.nextGaussian() * vib,
          );
          final ptAlpha =
              (alpha *
                      (0.45 + 0.55 * rng.nextDouble()) *
                      (1.0 / math.sqrt(countPerStep)))
                  .clamp(0.02, 1.0);
          paint.color = isEraser
              ? Colors.transparent
              : color.withValues(alpha: ptAlpha);
          final dotRadius = dotR * (0.55 + 0.5 * rng.nextDouble());
          if (p5.tipAsset != null) {
            final direction = (p1.offset - p0.offset);
            final naturalAngle = direction.distance > 0.1
                ? math.atan2(direction.dy, direction.dx)
                : 0.0;
            final angle = switch (p5.rotateMode) {
              'none' => 0.0,
              'random' => rng.nextDouble() * math.pi * 2.0,
              _ => naturalAngle,
            };
            SaierCapyEngine.paintBitmapTip(
              canvas,
              p5.tipAsset!,
              center: pos + offset,
              radius: dotRadius,
              angle: angle,
              paint: paint,
            );
          } else {
            canvas.drawCircle(pos + offset, dotRadius, paint);
          }
        }
      }
    }
  }

  static void _paintSpray(
    Canvas canvas,
    List<DrawingStrokePoint> pts, {
    required double radius,
    required Color color,
    required double alpha,
    required P5BrushConfig p5,
    required DeterministicRandom rng,
    required bool isEraser,
  }) {
    final particles = math.max(4, (p5.quality * 1.4).round()).clamp(4, 24);
    final paint = Paint()
      ..isAntiAlias = true
      ..style = PaintingStyle.fill
      ..blendMode = isEraser ? BlendMode.clear : BlendMode.srcOver;

    for (final p in pts) {
      final spread = radius * (1.5 + p5.vibration * 0.45);
      final curvedP = _evalP5Pressure(p.pressure, p5);
      for (int k = 0; k < particles; k++) {
        final angle = rng.nextDouble() * math.pi * 2;
        final dist = math.sqrt(rng.nextDouble()) * spread;
        final pos =
            p.offset + Offset(math.cos(angle) * dist, math.sin(angle) * dist);
        final r = (0.65 + rng.nextDouble() * radius * 0.25) * curvedP;
        paint.color = isEraser
            ? Colors.transparent
            : color.withValues(
                alpha: (alpha * (0.2 + 0.45 * rng.nextDouble())).clamp(
                  0.02,
                  0.75,
                ),
              );
        canvas.drawCircle(pos, r, paint);
      }
    }
  }

  static void _paintMarker(
    Canvas canvas,
    List<DrawingStrokePoint> pts, {
    required double radius,
    required Color color,
    required double alpha,
    required P5BrushConfig p5,
    required DeterministicRandom rng,
    required bool isEraser,
  }) {
    if (pts.isEmpty) return;
    final paint = Paint()
      ..isAntiAlias = true
      ..style = PaintingStyle.fill
      ..blendMode = isEraser
          ? BlendMode.clear
          : (p5.blend ? BlendMode.multiply : BlendMode.srcOver);

    final nibW = radius * 2.2;
    final nibH = math.max(1.2, nibW * p5.nibThickness);
    for (int i = 0; i < pts.length; i++) {
      final p0 = pts[i];
      final p1 = i + 1 < pts.length ? pts[i + 1] : p0;
      final seg = p1.offset - p0.offset;
      final segLen = seg.distance;
      final angle = p5.nibAngle * math.pi / 180.0;
      final steps = i + 1 >= pts.length
          ? 1
          : math
                .max(1, (segLen / math.max(1.2, radius * p5.spacing)).ceil())
                .clamp(1, 90);
      for (int s = 0; s < steps; s++) {
        final t = steps == 1 ? 0.0 : s / steps;
        final pos = Offset.lerp(p0.offset, p1.offset, t)!;
        final pressure = _evalP5Pressure(
          p0.pressure + (p1.pressure - p0.pressure) * t,
          p5,
        );
        paint.color = isEraser
            ? Colors.transparent
            : color.withValues(
                alpha: (alpha * 0.28 * pressure).clamp(0.01, 0.5),
              );
        canvas.save();
        canvas.translate(pos.dx, pos.dy);
        canvas.rotate(angle);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset.zero,
              width: nibW * pressure,
              height: nibH * pressure,
            ),
            Radius.circular(nibH * pressure * 0.35),
          ),
          paint,
        );
        canvas.restore();
      }
    }
  }

  static void _paintTipBuildup(
    Canvas canvas,
    List<DrawingStrokePoint> points, {
    required double radius,
    required Color color,
    required double alpha,
    required SaierBrushBitmapAsset? tip,
    required double nibAngle,
    required double nibThickness,
  }) {
    if (points.isEmpty) return;
    final paint = Paint()
      ..isAntiAlias = true
      ..style = PaintingStyle.fill
      ..color = color.withValues(alpha: (alpha * 0.18).clamp(0.02, 0.18));
    final ends = points.length == 1
        ? [points.first]
        : [points.first, points.last];
    for (final point in ends) {
      if (tip != null) {
        SaierCapyEngine.paintBitmapTip(
          canvas,
          tip,
          center: point.offset,
          radius: radius * 0.58,
          angle: point.azimuth,
          paint: paint,
        );
      } else {
        canvas.save();
        canvas.translate(point.x, point.y);
        canvas.rotate(nibAngle * math.pi / 180.0);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset.zero,
              width: radius * 1.5,
              height: math.max(0.8, radius * 1.5 * nibThickness),
            ),
            Radius.circular(radius * 0.2),
          ),
          paint,
        );
        canvas.restore();
      }
    }
  }

  static double _evalP5Pressure(double rawPressure, P5BrushConfig p5) {
    final p = rawPressure.clamp(0.05, 1.0);
    if (p5.pressureMode == 'gaussian') {
      return (0.35 + 0.65 * math.exp(-math.pow((p - 0.65) * 2.1, 2))).clamp(
        0.15,
        1.15,
      );
    }
    if (p5.pressureMode == 'custom') {
      final value = p <= 0.5
          ? p5.pressureCurveStart +
                (p5.pressureCurveMiddle - p5.pressureCurveStart) * p * 2.0
          : p5.pressureCurveMiddle +
                (p5.pressureCurveEnd - p5.pressureCurveMiddle) *
                    (p - 0.5) *
                    2.0;
      return value.clamp(0.12, 1.5);
    }
    return (p5.pressureCurveStart +
            (p5.pressureCurveEnd - p5.pressureCurveStart) * p)
        .clamp(0.12, 1.5);
  }
}
