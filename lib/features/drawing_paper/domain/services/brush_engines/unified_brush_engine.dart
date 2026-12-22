import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';

import '../../models/brush_engine_config.dart';
import '../raster_canvas_engine.dart';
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
  /// pressure, spectral mixing, lock alpha, and 64×64 dirty tile reporting.
  static Set<math.Point<int>> rasterizeStroke(
    RasterSurface surface,
    DrawingStroke stroke,
    BrushStudioConfig config, {
    required double layerOpacity,
  }) {
    final baseOpacity = (stroke.opacity * layerOpacity).clamp(0.0, 1.0);
    if (stroke.points.isEmpty || baseOpacity <= 0.001) return const {};

    final result = MyPaintHokusaiEngine.generateDabs(
      stroke: stroke,
      studioConfig: config,
      baseOpacity: baseOpacity,
    );
    final useSpectral = config.capy.spectralMix;
    for (final dab in result.dabs) {
      final r = dab.radius;
      final minX = math.max(0, (dab.center.dx - r).floor());
      final maxX = math.min(surface.width - 1, (dab.center.dx + r).ceil());
      final minY = math.max(0, (dab.center.dy - r).floor());
      final maxY = math.min(surface.height - 1, (dab.center.dy + r).ceil());

      for (int y = minY; y <= maxY; y++) {
        for (int x = minX; x <= maxX; x++) {
          final dist = Offset(
            x + 0.5 - dab.center.dx,
            y + 0.5 - dab.center.dy,
          ).distance;
          if (dist > r) continue;
          final edge = r > 0 ? (dist / r) : 0.0;
          final falloff = dab.hardness >= 0.98
              ? 1.0
              : (1.0 -
                    ((edge - dab.hardness) / math.max(0.05, 1.0 - dab.hardness))
                        .clamp(0.0, 1.0));
          final alpha = (dab.opacity * falloff).clamp(0.0, 1.0);
          if (alpha <= 0.002) continue;

          if (dab.isEraser) {
            final current = surface.colorAt(x, y);
            surface.setColor(
              x,
              y,
              current.withValues(
                alpha: (current.a * (1.0 - alpha)).clamp(0.0, 1.0),
              ),
            );
          } else {
            final dest = surface.colorAt(x, y);
            if (dab.lockAlpha && dest.a <= 0.004) continue;
            final tooth = config.capy.textureDepth > 0.01
                ? CapyPaperTooth.sample(
                    config.capy.paperTexture,
                    x.toDouble(),
                    y.toDouble(),
                    scale: config.capy.textureScale,
                  )
                : 1.0;
            final modulated =
                alpha * (1.0 - config.capy.textureDepth * (1.0 - tooth) * 0.85);
            if (useSpectral && dest.a > 0.05) {
              final mixed = SpectralPigmentMixer.mix(
                dest,
                dab.color,
                modulated,
              );
              surface.setColor(
                x,
                y,
                dab.lockAlpha ? mixed.withValues(alpha: dest.a) : mixed,
              );
            } else {
              surface.blendColor(x, y, dab.color, opacity: modulated);
            }
          }
        }
      }
    }
    return result.dirtyTiles;
  }
}
