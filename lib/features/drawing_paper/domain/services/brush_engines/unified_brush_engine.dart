import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';

import '../../models/brush_engine_config.dart';
import '../raster_canvas_engine.dart';
import '../stroke_stabilizer.dart';
import 'mypaint_hokusai_engine.dart';
import 'p5_brush_engine.dart';
import 'saier_capy_engine.dart';

/// Unified dispatcher routing [BrushStudioConfig] strokes across:
/// - **libmypaint** & **Hokusai** (`fix15` fixed-point + 64×64 tile engine)
/// - **Saier** (document-space, dual-color, scatter/jitter, grain, masks)
/// - **CapyCanvas** (38 paper tooth textures, universal taper, wet/oil physics)
/// - **p5.brush** (vector fields, spline, hatching, watercolor bleed fill)
abstract final class UnifiedBrushEngine {
  /// Renders [stroke] using the matching engine configured in [config].
  /// When [BrushStudioConfig.dualBrush] is enabled, composites the secondary
  /// brush pass using [DualBrushCombineMode] inside an isolated layer.
  static void paintStroke(
    Canvas canvas,
    DrawingStroke stroke,
    BrushStudioConfig config, {
    required Color paperColor,
    required double layerOpacity,
    double zoom = 1.0,
    double viewRotationDegrees = 0.0,
  }) {
    final baseOpacity = (stroke.opacity * layerOpacity).clamp(0.0, 1.0);
    if (stroke.points.isEmpty || baseOpacity <= 0.001) return;

    final dual = config.dualBrush;
    if (!dual.enabled) {
      _paintSingleEngineStroke(
        canvas,
        stroke,
        config,
        paperColor: paperColor,
        baseOpacity: baseOpacity,
        zoom: zoom,
        viewRotationDegrees: viewRotationDegrees,
      );
      return;
    }

    final pad = math.max(48.0, stroke.size * 2.5);
    final bounds = DrawingStroke.boundsOf(
      stroke.points.map((p) => p.offset).toList(growable: false),
    ).inflate(pad);
    canvas.saveLayer(bounds, Paint());
    _paintSingleEngineStroke(
      canvas,
      stroke,
      config,
      paperColor: paperColor,
      baseOpacity: baseOpacity,
      zoom: zoom,
      viewRotationDegrees: viewRotationDegrees,
    );

    final secondaryBase =
        BrushStudioConfig.presetById(dual.secondaryPresetId) ?? config;
    final secondaryConfig = secondaryBase.copyWith(
      blendModeName: dual.combineMode.blendMode.name,
      spacing: (secondaryBase.spacing * dual.spacingScale).clamp(0.03, 2.0),
      dualBrush: const DualBrushConfig(enabled: false),
    );
    final secondaryStroke = stroke.copyWith(
      id: '${stroke.id}_dual',
      size: math.max(1.0, stroke.size * dual.sizeScale),
      opacity: (stroke.opacity * dual.opacity).clamp(0.01, 1.0),
      blendMode: dual.combineMode.blendMode,
    );
    _paintSingleEngineStroke(
      canvas,
      secondaryStroke,
      secondaryConfig,
      paperColor: paperColor,
      baseOpacity: (secondaryStroke.opacity * layerOpacity).clamp(0.0, 1.0),
      zoom: zoom,
      viewRotationDegrees: viewRotationDegrees,
    );
    canvas.restore();
  }

  static void _paintSingleEngineStroke(
    Canvas canvas,
    DrawingStroke stroke,
    BrushStudioConfig config, {
    required Color paperColor,
    required double baseOpacity,
    double zoom = 1.0,
    double viewRotationDegrees = 0.0,
  }) {
    if (stroke.points.isEmpty || baseOpacity <= 0.001) return;

    switch (config.engine) {
      case BrushEngineKind.libmypaint:
      case BrushEngineKind.hokusai:
        final result = MyPaintHokusaiEngine.generateDabs(
          stroke: stroke,
          studioConfig: config,
          baseOpacity: baseOpacity,
          zoom: zoom,
          viewRotationDegrees: viewRotationDegrees,
        );
        MyPaintHokusaiEngine.paintDabs(
          canvas,
          result.dabs,
          blendMode: config.blendMode,
          paperColor: paperColor,
        );
      case BrushEngineKind.saier:
        SaierCapyEngine.paintSaierStroke(
          canvas,
          stroke,
          config,
          baseOpacity: baseOpacity,
          paperColor: paperColor,
        );
      case BrushEngineKind.capycanvas:
        SaierCapyEngine.paintCapyCanvasStroke(
          canvas,
          stroke,
          config,
          baseOpacity: baseOpacity,
          paperColor: paperColor,
        );
      case BrushEngineKind.p5brush:
        P5BrushEngine.paintStroke(
          canvas,
          stroke,
          config,
          baseOpacity: baseOpacity,
          paperColor: paperColor,
        );
      case BrushEngineKind.custom:
      case BrushEngineKind.krita:
        // Custom brushes blend libmypaint dynamics with CapyCanvas paper tooth
        final result = MyPaintHokusaiEngine.generateDabs(
          stroke: stroke,
          studioConfig: config,
          baseOpacity: baseOpacity,
          zoom: zoom,
          viewRotationDegrees: viewRotationDegrees,
        );
        MyPaintHokusaiEngine.paintDabs(
          canvas,
          result.dabs,
          blendMode: config.blendMode,
          paperColor: paperColor,
        );
    }
  }

  /// Renders a live S-curve preview swatch for any [BrushStudioConfig] inside
  /// Brush Studio or the brush picker.
  static void paintPreviewCurve(
    Canvas canvas,
    Size size, {
    required BrushStudioConfig config,
    required Color color,
    required Color paperColor,
    double strokeWidth = 10.0,
  }) {
    final bounds = Offset.zero & size;
    canvas.save();
    canvas.clipRect(bounds);
    final isolatedBlend =
        config.engine == BrushEngineKind.p5brush &&
        config.p5.tipType == P5TipType.marker &&
        config.p5.blend;
    if (isolatedBlend) canvas.saveLayer(bounds, Paint());
    final pts = <DrawingStrokePoint>[];
    const samples = 26;
    for (int i = 0; i <= samples; i++) {
      final t = i / samples;
      final x = 10.0 + (size.width - 20.0) * t;
      final y =
          size.height * 0.5 +
          math.sin(t * math.pi * 2.0 - math.pi * 0.5) * size.height * 0.28;
      final pressure = (0.18 + 0.82 * math.sin(t * math.pi)).clamp(0.08, 1.0);
      final tilt = 0.1 + 0.4 * t;
      pts.add(
        DrawingStrokePoint(
          x: x,
          y: y,
          pressure: pressure,
          tilt: tilt,
          azimuth: math.atan2(math.cos(t * math.pi * 2.0), 1.0),
          timestamp: i * 16,
        ),
      );
    }
    paintStroke(
      canvas,
      DrawingStroke(
        id: 'preview_${config.id}',
        brush: StudioBrushCategory.gPen,
        color: color,
        size: strokeWidth,
        opacity: 1.0,
        points: pts,
      ),
      config,
      paperColor: paperColor,
      layerOpacity: 1.0,
    );
    if (isolatedBlend) canvas.restore();
    canvas.restore();
  }

  /// Rasterizes a unified brush stroke directly onto a [RasterSurface] with
  /// engine-specific dynamics, rotated elliptical dabs, real surface pixel
  /// pickup for smudge/mixing, spectral mixing, lock alpha, and 64×64 dirty
  /// tile reporting.
  static Set<math.Point<int>> rasterizeStroke(
    RasterSurface surface,
    DrawingStroke stroke,
    BrushStudioConfig config, {
    required double layerOpacity,
  }) {
    final baseOpacity = (stroke.opacity * layerOpacity).clamp(0.0, 1.0);
    if (stroke.points.isEmpty || baseOpacity <= 0.001) return const {};

    switch (config.engine) {
      case BrushEngineKind.saier:
        return _rasterizeSaierStroke(surface, stroke, config, baseOpacity);
      case BrushEngineKind.capycanvas:
        return _rasterizeCapyCanvasStroke(surface, stroke, config, baseOpacity);
      case BrushEngineKind.p5brush:
        return _rasterizeP5Stroke(surface, stroke, config, baseOpacity);
      case BrushEngineKind.libmypaint:
      case BrushEngineKind.hokusai:
      case BrushEngineKind.krita:
      case BrushEngineKind.custom:
        return _rasterizeMyPaintStroke(surface, stroke, config, baseOpacity);
    }
  }

  static Color _sampleSurfaceColor(
    RasterSurface surface,
    Offset center,
    double radius,
  ) {
    final cx = center.dx.round().clamp(0, surface.width - 1);
    final cy = center.dy.round().clamp(0, surface.height - 1);
    final r = radius.round().clamp(0, 6);
    if (r == 0) return surface.colorAt(cx, cy);
    final step = math.max(1, (r / 2).ceil());
    var sumR = 0.0;
    var sumG = 0.0;
    var sumB = 0.0;
    var sumA = 0.0;
    var weight = 0.0;
    for (int dy = -r; dy <= r; dy += step) {
      final y = (cy + dy).clamp(0, surface.height - 1);
      for (int dx = -r; dx <= r; dx += step) {
        final x = (cx + dx).clamp(0, surface.width - 1);
        final c = surface.colorAt(x, y);
        sumR += c.r * c.a;
        sumG += c.g * c.a;
        sumB += c.b * c.a;
        sumA += c.a;
        weight += 1.0;
      }
    }
    if (weight <= 0.0 || sumA <= 0.001) return Colors.transparent;
    return Color.from(
      alpha: (sumA / weight).clamp(0.0, 1.0),
      red: (sumR / sumA).clamp(0.0, 1.0),
      green: (sumG / sumA).clamp(0.0, 1.0),
      blue: (sumB / sumA).clamp(0.0, 1.0),
    );
  }

  static void _stampEllipticalDab(
    RasterSurface surface, {
    required Offset center,
    required double radius,
    required double aspectRatio,
    required double angleRadians,
    required double hardness,
    required double opacity,
    required Color color,
    required bool isEraser,
    required bool lockAlpha,
    required bool spectralMix,
    required CapyPaperTexture paperTexture,
    required double textureDepth,
    required double textureScale,
    SaierBrushBitmapAsset? textureAsset,
    SaierBrushBitmapAsset? tipAsset,
    bool luminanceMask = false,
    Set<math.Point<int>>? dirtyTiles,
  }) {
    final safeRadius = math.max(0.45, radius);
    final safeAspect = aspectRatio.clamp(1.0, 10.0);
    final ry = (safeRadius / safeAspect).clamp(0.45, safeRadius);
    final cosA = math.cos(-angleRadians);
    final sinA = math.sin(-angleRadians);
    final bound = safeRadius.ceil();
    final minX = math.max(0, (center.dx - bound).floor());
    final maxX = math.min(surface.width - 1, (center.dx + bound).ceil());
    final minY = math.max(0, (center.dy - bound).floor());
    final maxY = math.min(surface.height - 1, (center.dy + bound).ceil());
    final tipAlpha = tipAsset?.alpha;
    final texAlpha = textureAsset?.alpha;

    for (int y = minY; y <= maxY; y++) {
      final dy = y + 0.5 - center.dy;
      for (int x = minX; x <= maxX; x++) {
        final dx = x + 0.5 - center.dx;
        final rxLocal = dx * cosA - dy * sinA;
        final ryLocal = dx * sinA + dy * cosA;
        final nx = rxLocal / safeRadius;
        final ny = ryLocal / ry;
        final ellDist = math.sqrt(nx * nx + ny * ny);
        if (ellDist > 1.0) continue;

        double tipFactor = 1.0;
        if (tipAsset != null && tipAlpha != null) {
          final u = ((nx * 0.5 + 0.5) * tipAsset.width).floor().clamp(
            0,
            tipAsset.width - 1,
          );
          final v = ((ny * 0.5 + 0.5) * tipAsset.height).floor().clamp(
            0,
            tipAsset.height - 1,
          );
          tipFactor = tipAlpha[v * tipAsset.width + u] / 255.0;
          if (tipFactor <= 0.004) continue;
        }

        final falloff = hardness >= 0.98
            ? 1.0
            : (1.0 -
                  ((ellDist - hardness) / math.max(0.05, 1.0 - hardness)).clamp(
                    0.0,
                    1.0,
                  ));
        final alpha = (opacity * falloff * tipFactor).clamp(0.0, 1.0);
        if (alpha <= 0.002) continue;

        dirtyTiles?.add(Fix15.tileCoord(x.toDouble(), y.toDouble()));

        if (isEraser) {
          final current = surface.colorAt(x, y);
          surface.setColor(
            x,
            y,
            current.withValues(alpha: (current.a * (1.0 - alpha)).clamp(0, 1)),
          );
          continue;
        }

        final dest = surface.colorAt(x, y);
        if (lockAlpha && dest.a <= 0.004) continue;

        final tooth = textureDepth > 0.01
            ? (texAlpha != null && textureAsset != null
                  ? texAlpha[(y.abs() % textureAsset.height) *
                                textureAsset.width +
                            (x.abs() % textureAsset.width)] /
                        255.0
                  : CapyPaperTooth.sample(
                      paperTexture,
                      x.toDouble(),
                      y.toDouble(),
                      scale: textureScale,
                    ))
            : 1.0;
        var modulated = alpha * (1.0 - textureDepth * (1.0 - tooth) * 0.85);
        if (luminanceMask) {
          modulated *= (0.35 + tooth * 0.65);
        }
        if (modulated <= 0.002) continue;

        if (spectralMix && dest.a > 0.05) {
          final mixed = SpectralPigmentMixer.mix(dest, color, modulated);
          surface.setColor(
            x,
            y,
            lockAlpha ? mixed.withValues(alpha: dest.a) : mixed,
          );
        } else {
          surface.blendColor(x, y, color, opacity: modulated);
        }
      }
    }
  }

  static Set<math.Point<int>> _rasterizeMyPaintStroke(
    RasterSurface surface,
    DrawingStroke stroke,
    BrushStudioConfig config,
    double baseOpacity,
  ) {
    final result = MyPaintHokusaiEngine.generateDabs(
      stroke: stroke,
      studioConfig: config,
      baseOpacity: baseOpacity,
      sampleColor: (center, radius) =>
          _sampleSurfaceColor(surface, center, radius),
    );
    final useSpectral = config.capy.spectralMix;
    for (final dab in result.dabs) {
      final effectiveHardness = (dab.hardness * (1.0 - dab.softness * 0.85))
          .clamp(0.0, 1.0);
      _stampEllipticalDab(
        surface,
        center: dab.center,
        radius: dab.radius,
        aspectRatio: dab.aspectRatio,
        angleRadians: dab.angleRadians,
        hardness: effectiveHardness,
        opacity: dab.opacity,
        color: dab.color,
        isEraser: dab.isEraser,
        lockAlpha: dab.lockAlpha,
        spectralMix: useSpectral || dab.paintMode > 0.25,
        paperTexture: config.capy.paperTexture,
        textureDepth: config.capy.textureDepth,
        textureScale: config.capy.textureScale,
      );
    }
    return result.dirtyTiles;
  }

  static Set<math.Point<int>> _rasterizeSaierStroke(
    RasterSurface surface,
    DrawingStroke stroke,
    BrushStudioConfig config,
    double baseOpacity,
  ) {
    final sr = config.saier;
    final rng = DeterministicRandom(
      MyPaintHokusaiEngine.seedForStroke(stroke.id),
    );
    final pts = (sr.startTaper > 0.0 || sr.endTaper > 0.0)
        ? StrokeStabilizer.applyTaper(
            stroke.points,
            startTaperFraction: sr.startTaper,
            endTaperFraction: sr.endTaper,
          )
        : stroke.points;
    final dirtyTiles = <math.Point<int>>{};
    final baseRadius = math.max(0.6, stroke.size * 0.5);
    final spacing = math.max(0.06, config.spacing);
    final stamps = config.stampCount.clamp(1, 12);
    final roundness = sr.roundness.clamp(0.12, 1.0);
    final aspectRatio = (1.0 / roundness).clamp(1.0, 10.0);

    SaierBrushBitmapAsset? customTip;
    for (final asset in sr.tipAssets) {
      if (sr.customTipAssetId == null || asset.id == sr.customTipAssetId) {
        customTip = asset;
        break;
      }
    }
    SaierBrushBitmapAsset? customTexture;
    for (final asset in sr.textureAssets) {
      if (sr.paperTextureAssetId == null ||
          asset.id == sr.paperTextureAssetId) {
        customTexture = asset;
        break;
      }
    }

    for (int i = 0; i < pts.length; i++) {
      final p0 = pts[i];
      final p1 = i + 1 < pts.length ? pts[i + 1] : p0;
      final seg = p1.offset - p0.offset;
      final segLen = seg.distance;
      final segAngle = segLen > 0.2 ? math.atan2(seg.dy, seg.dx) : sr.angle;
      final steps = i + 1 >= pts.length
          ? (pts.length == 1 ? 1 : 0)
          : math
                .max(1, (segLen / math.max(0.9, baseRadius * spacing)).ceil())
                .clamp(1, 140);

      for (int s = 0; s < steps; s++) {
        final t = steps == 1 ? 0.0 : s / steps;
        final pos = Offset.lerp(p0.offset, p1.offset, t)!;
        final pressure = (p0.pressure + (p1.pressure - p0.pressure) * t).clamp(
          0.04,
          1.0,
        );
        final speed = (p0.speed + (p1.speed - p0.speed) * t).clamp(0.0, 5.0);
        final speedMod = (1.0 + sr.speedWidthInfluence * (speed * 0.25)).clamp(
          0.4,
          1.6,
        );

        for (int stamp = 0; stamp < stamps; stamp++) {
          var dabPos = pos;
          if (sr.scatter > 0.001 || sr.positionJitter > 0.001 || stamps > 1) {
            final spread =
                (sr.scatter + sr.positionJitter + (stamps > 1 ? 0.35 : 0.0)) *
                baseRadius;
            dabPos += Offset(
              rng.nextSigned() * spread,
              rng.nextSigned() * spread,
            );
          }

          var radius =
              baseRadius *
              (1.0 - config.pressureSize * (1.0 - pressure)) *
              speedMod;
          if (stamps > 1) {
            radius *= (0.45 + 0.55 / math.sqrt(stamps)).clamp(0.28, 1.0);
          }
          if (sr.sizeJitter > 0.001) {
            radius *= (1.0 + rng.nextSigned() * sr.sizeJitter * 0.55).clamp(
              0.25,
              1.8,
            );
          }
          radius = radius.clamp(0.45, baseRadius * 2.8);

          var alpha = baseOpacity * config.flow;
          if (stamps > 1) {
            alpha *= (1.0 / math.sqrt(stamps)).clamp(0.25, 1.0);
          }
          alpha *= 1.0 - config.pressureOpacity * (1.0 - pressure);
          if (sr.opacityJitter > 0.001) {
            alpha *= (1.0 - rng.nextDouble() * sr.opacityJitter * 0.7).clamp(
              0.08,
              1.0,
            );
          }
          final dabColor = sr.dualColorMix > 0.01
              ? SpectralPigmentMixer.mix(
                  stroke.color,
                  sr.secondaryColor,
                  (sr.dualColorMix * (0.25 + 0.75 * rng.nextDouble())).clamp(
                    0.0,
                    1.0,
                  ),
                )
              : stroke.color;

          _stampEllipticalDab(
            surface,
            center: dabPos,
            radius: radius,
            aspectRatio: aspectRatio,
            angleRadians: sr.followDirection
                ? segAngle + sr.angle * math.pi / 180.0
                : sr.angle * math.pi / 180.0,
            hardness: config.hardness,
            opacity: alpha.clamp(0.01, 1.0),
            color: dabColor,
            isEraser: stroke.isEraser,
            lockAlpha: sr.lockAlpha || config.lockAlpha,
            spectralMix: sr.dualColorMix > 0.01 || config.capy.spectralMix,
            paperTexture: sr.paperTexture,
            textureDepth: sr.paperTextureStrength,
            textureScale: 1.0,
            textureAsset: customTexture,
            tipAsset: customTip,
            luminanceMask: sr.luminanceMask,
            dirtyTiles: dirtyTiles,
          );
        }
      }
    }
    return dirtyTiles;
  }

  static Set<math.Point<int>> _rasterizeCapyCanvasStroke(
    RasterSurface surface,
    DrawingStroke stroke,
    BrushStudioConfig config,
    double baseOpacity,
  ) {
    final cc = config.capy;
    final rng = DeterministicRandom(
      MyPaintHokusaiEngine.seedForStroke(stroke.id),
    );
    var pts = stroke.points;
    final startEndGap = (pts.first.offset - pts.last.offset).distance;
    if (cc.gapCloseFill &&
        pts.length > 2 &&
        startEndGap > 0.5 &&
        startEndGap <= math.max(8.0, stroke.size * 3.0)) {
      pts = [...pts, pts.first.copyWith(timestamp: pts.last.timestamp + 1)];
    }
    final dirtyTiles = <math.Point<int>>{};
    final baseRadius = math.max(0.6, stroke.size * 0.5);
    final spacing = math.max(0.06, cc.contactSpacing);
    final stamps = config.stampCount.clamp(1, 12);
    final axisRatio = math
        .min(cc.ellipseAxisRatio, config.roundness)
        .clamp(0.15, 1.0);
    final aspectRatio = (1.0 / axisRatio).clamp(1.0, 10.0);

    final cumLen = List<double>.filled(pts.length, 0.0);
    for (int i = 1; i < pts.length; i++) {
      cumLen[i] = cumLen[i - 1] + (pts[i].offset - pts[i - 1].offset).distance;
    }
    final totalLen = math.max(1.0, cumLen.last);
    final isOil =
        cc.paintLoad > 0.05 ||
        cc.impastoDepth > 0.05 ||
        cc.smudgeStrength > 0.05;
    final isWatercolor =
        cc.wetness > 0.05 || cc.bleed > 0.05 || config.wetEdges > 0.05;
    final edgeColor = SpectralPigmentMixer.mix(
      stroke.color,
      const Color(0xFF18181B),
      0.38,
    );
    var pigmentRemaining = 1.0;
    var carriedColor = stroke.color;

    for (int i = 0; i < pts.length; i++) {
      final p0 = pts[i];
      final p1 = i + 1 < pts.length ? pts[i + 1] : p0;
      final seg = p1.offset - p0.offset;
      final segLen = seg.distance;
      final segAngle = segLen > 0.2 ? math.atan2(seg.dy, seg.dx) : 0.0;
      final steps = i + 1 >= pts.length
          ? (pts.length == 1 ? 1 : 0)
          : math
                .max(1, (segLen / math.max(0.9, baseRadius * spacing)).ceil())
                .clamp(1, 140);

      for (int s = 0; s < steps; s++) {
        final t = steps == 1 ? 0.0 : s / steps;
        final pos = Offset.lerp(p0.offset, p1.offset, t)!;
        final u = ((cumLen[i] + segLen * t) / totalLen).clamp(0.0, 1.0);
        final rawPressure = (p0.pressure + (p1.pressure - p0.pressure) * t)
            .clamp(0.04, 1.0);
        final tiltNorm =
            ((p0.tilt + (p1.tilt - p0.tilt) * t).clamp(0.0, math.pi / 2)) /
            (math.pi / 2);

        var taperMul = 1.0;
        if (pts.length > 1) {
          if (cc.taperStartLength > 0.005 && u < cc.taperStartLength) {
            final f = (u / cc.taperStartLength).clamp(0.0, 1.0);
            taperMul = math.min(
              taperMul,
              cc.taperTipScale + (1.0 - cc.taperTipScale) * math.sqrt(f),
            );
          }
          if (cc.taperEndLength > 0.005 && u > 1.0 - cc.taperEndLength) {
            final f = ((1.0 - u) / cc.taperEndLength).clamp(0.0, 1.0);
            taperMul = math.min(
              taperMul,
              cc.taperTipScale + (1.0 - cc.taperTipScale) * math.sqrt(f),
            );
          }
        }
        final pressureFactor = pts.length == 1
            ? (1.0 - config.pressureSize * (1.0 - rawPressure))
            : (cc.taperPressureFree
                  ? taperMul
                  : ((1.0 - config.pressureSize * (1.0 - rawPressure)) *
                        taperMul));
        var radius = baseRadius * pressureFactor;
        if (cc.tiltShading > 0.01) {
          radius *= 1.0 + tiltNorm * cc.tiltShading * 1.45;
        }
        radius = radius.clamp(0.45, baseRadius * 3.2);

        if (isOil) {
          final depleteRate = (1.0 - cc.paintLoad) * 0.008;
          pigmentRemaining = (pigmentRemaining - depleteRate).clamp(0.28, 1.0);
        }

        final angle =
            (config.azimuthFollow
                ? (p0.azimuth != 0.0 ? p0.azimuth : segAngle)
                : segAngle) +
            config.angle * math.pi / 180.0;

        for (int stamp = 0; stamp < stamps; stamp++) {
          var dabPos = pos;
          if (config.scatter > 0.001 || config.jitter > 0.001 || stamps > 1) {
            final spread =
                (config.scatter * 1.4 +
                    config.jitter +
                    (stamps > 1 ? 0.35 : 0.0)) *
                radius;
            dabPos += Offset(
              rng.nextSigned() * spread,
              rng.nextSigned() * spread,
            );
          }

          final stampRadius = stamps > 1
              ? (radius * (0.42 + 0.58 / math.sqrt(stamps))).clamp(0.45, radius)
              : radius;
          var alpha =
              baseOpacity *
              config.flow *
              (cc.taperOpacity > 0.0
                  ? (1.0 - cc.taperOpacity * (1.0 - taperMul))
                  : 1.0) *
              pigmentRemaining;
          if (stamps > 1) {
            alpha *= (1.0 / math.sqrt(stamps)).clamp(0.25, 1.0);
          }
          if (cc.pigmentLift > 0.01) {
            alpha *= (1.0 - cc.pigmentLift * 0.35 * (1.0 - rawPressure));
          }

          var dabColor = stroke.color;
          if (cc.smudgeStrength > 0.01 || cc.colorPickup > 0.01) {
            final sampled = _sampleSurfaceColor(
              surface,
              dabPos,
              stampRadius * 1.15,
            );
            if (sampled.a > 0.05) {
              final pickup = math
                  .max(cc.smudgeStrength, cc.colorPickup * 0.45)
                  .clamp(0.0, 0.9);
              carriedColor = cc.spectralMix
                  ? SpectralPigmentMixer.mix(carriedColor, sampled, pickup)
                  : Color.lerp(carriedColor, sampled, pickup)!;
              dabColor = cc.spectralMix
                  ? SpectralPigmentMixer.mix(
                      stroke.color,
                      carriedColor,
                      (pickup * 0.85).clamp(0.0, 0.92),
                    )
                  : Color.lerp(
                      stroke.color,
                      carriedColor,
                      (pickup * 0.85).clamp(0.0, 0.92),
                    )!;
            }
          }
          if (isWatercolor && rng.nextDouble() < cc.bleed * 0.2) {
            dabColor = SpectralPigmentMixer.mix(dabColor, edgeColor, 0.22);
          }

          _stampEllipticalDab(
            surface,
            center: dabPos,
            radius: stampRadius,
            aspectRatio: aspectRatio,
            angleRadians: angle,
            hardness: config.hardness,
            opacity: alpha.clamp(0.01, 1.0),
            color: dabColor,
            isEraser: stroke.isEraser,
            lockAlpha: config.lockAlpha,
            spectralMix: cc.spectralMix,
            paperTexture: cc.paperTexture,
            textureDepth: cc.textureDepth,
            textureScale: cc.textureScale,
            textureAsset: cc.textureAsset,
            dirtyTiles: dirtyTiles,
          );
        }
      }
    }
    return dirtyTiles;
  }

  static Set<math.Point<int>> _rasterizeP5Stroke(
    RasterSurface surface,
    DrawingStroke stroke,
    BrushStudioConfig config,
    double baseOpacity,
  ) {
    final p5 = config.p5;
    final rng = DeterministicRandom(
      MyPaintHokusaiEngine.seedForStroke(stroke.id),
    );
    var pts = P5BrushEngine.smoothSpline(
      stroke.points,
      tightness: p5.splineTightness,
      subdivisions: stroke.points.length > 80 ? 2 : 4,
    );
    if (p5.fieldType != P5VectorFieldType.none && p5.fieldStrength > 0.01) {
      final amp = stroke.size * p5.fieldStrength * 1.4;
      pts = [
        for (final p in pts)
          () {
            final angle = P5BrushEngine.fieldAngleAt(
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

    final dirtyTiles = <math.Point<int>>{};
    final alpha = (baseOpacity * (p5.opacity / 255.0)).clamp(0.02, 1.0);
    final weightScale = (p5.weight / 1.2).clamp(0.35, 3.5);
    final baseRadius = math.max(0.55, stroke.size * 0.45 * weightScale);

    // Fill polygon region for watercolor / mass / hatch fills
    if ((p5.fillEnabled || p5.massEnabled || p5.hatchEnabled) &&
        !stroke.isEraser &&
        pts.length >= 3) {
      _rasterizePolygonFill(
        surface,
        pts.map((p) => p.offset).toList(),
        color: stroke.color,
        opacity: p5.washOnly ? alpha * 0.65 : alpha * 0.45,
        dirtyTiles: dirtyTiles,
      );
    }

    final isMarker = p5.tipType == P5TipType.marker;
    final isSpray = p5.tipType == P5TipType.spray;
    final spacing = math.max(0.08, p5.spacing);
    final countPerStep = isSpray
        ? math.max(4, (p5.quality * 1.4).round()).clamp(4, 24)
        : math.max(1, (p5.quality * 0.45).round()).clamp(1, 7);

    for (int i = 0; i < pts.length; i++) {
      final p0 = pts[i];
      final p1 = i + 1 < pts.length ? pts[i + 1] : p0;
      final segLen = (p1.offset - p0.offset).distance;
      final steps = i + 1 >= pts.length
          ? (pts.length == 1 ? 1 : 0)
          : math
                .max(1, (segLen / math.max(0.9, baseRadius * spacing)).ceil())
                .clamp(1, 140);

      for (int s = 0; s < steps; s++) {
        final t = steps == 1 ? 0.0 : s / steps;
        final pos = Offset.lerp(p0.offset, p1.offset, t)!;
        final pressure = (p0.pressure + (p1.pressure - p0.pressure) * t).clamp(
          0.05,
          1.0,
        );
        final dotR = (baseRadius * pressure * (0.45 + 0.55 * p5.definition))
            .clamp(0.45, baseRadius * 2.2);

        for (int k = 0; k < countPerStep; k++) {
          Offset dabPos;
          double r;
          double ptAlpha;
          if (isSpray) {
            final spread = baseRadius * (1.5 + p5.vibration * 0.45);
            final a = rng.nextDouble() * math.pi * 2;
            final d = math.sqrt(rng.nextDouble()) * spread;
            dabPos = pos + Offset(math.cos(a) * d, math.sin(a) * d);
            r = (0.65 + rng.nextDouble() * baseRadius * 0.25) * pressure;
            ptAlpha = alpha * (0.2 + 0.45 * rng.nextDouble());
          } else {
            final vib = p5.vibration * baseRadius * 0.35;
            dabPos =
                pos +
                Offset(rng.nextGaussian() * vib, rng.nextGaussian() * vib);
            r = isMarker ? dotR : dotR * (0.55 + 0.5 * rng.nextDouble());
            ptAlpha =
                alpha *
                (isMarker
                    ? 0.28 * pressure
                    : (0.45 + 0.55 * rng.nextDouble()) /
                          math.sqrt(countPerStep));
          }
          _stampEllipticalDab(
            surface,
            center: dabPos,
            radius: r,
            aspectRatio: isMarker
                ? (1.0 / p5.nibThickness.clamp(0.12, 1.0)).clamp(1.0, 8.0)
                : 1.0,
            angleRadians: isMarker ? p5.nibAngle * math.pi / 180.0 : 0.0,
            hardness: isMarker ? 0.92 : p5.definition.clamp(0.15, 0.98),
            opacity: ptAlpha.clamp(0.02, 1.0),
            color: stroke.color,
            isEraser: stroke.isEraser,
            lockAlpha: config.lockAlpha,
            spectralMix: false,
            paperTexture: CapyPaperTexture.none,
            textureDepth: 0.0,
            textureScale: 1.0,
            tipAsset: p5.tipAsset,
            dirtyTiles: dirtyTiles,
          );
        }
      }
    }
    return dirtyTiles;
  }

  static void _rasterizePolygonFill(
    RasterSurface surface,
    List<Offset> polygon, {
    required Color color,
    required double opacity,
    required Set<math.Point<int>> dirtyTiles,
  }) {
    if (polygon.length < 3) return;
    double minX = polygon.first.dx;
    double maxX = polygon.first.dx;
    double minY = polygon.first.dy;
    double maxY = polygon.first.dy;
    for (final p in polygon) {
      if (p.dx < minX) minX = p.dx;
      if (p.dx > maxX) maxX = p.dx;
      if (p.dy < minY) minY = p.dy;
      if (p.dy > maxY) maxY = p.dy;
    }
    final x0 = math.max(0, minX.floor());
    final x1 = math.min(surface.width - 1, maxX.ceil());
    final y0 = math.max(0, minY.floor());
    final y1 = math.min(surface.height - 1, maxY.ceil());
    for (int y = y0; y <= y1; y++) {
      final py = y + 0.5;
      for (int x = x0; x <= x1; x++) {
        final px = x + 0.5;
        if (_pointInPolygon(px, py, polygon)) {
          surface.blendColor(x, y, color, opacity: opacity);
          dirtyTiles.add(Fix15.tileCoord(x.toDouble(), y.toDouble()));
        }
      }
    }
  }

  static bool _pointInPolygon(double px, double py, List<Offset> polygon) {
    var inside = false;
    for (int i = 0, j = polygon.length - 1; i < polygon.length; j = i++) {
      final xi = polygon[i].dx;
      final yi = polygon[i].dy;
      final xj = polygon[j].dx;
      final yj = polygon[j].dy;
      final intersect =
          ((yi > py) != (yj > py)) &&
          (px <
              (xj - xi) * (py - yi) / ((yj - yi) == 0 ? 1e-9 : (yj - yi)) + xi);
      if (intersect) inside = !inside;
    }
    return inside;
  }
}
