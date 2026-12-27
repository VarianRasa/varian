import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/features/drawing_paper/domain/models/brush_engine_config.dart';
import 'package:varian/features/drawing_paper/domain/models/krita_brush_catalog.dart';

import 'brush_engines/unified_brush_engine.dart';
import 'raster_canvas_engine.dart';

/// Pixel-exact layer rasterizer & compositor supporting all 18 Studio blend
/// modes, Clipping Masks (`clipToBelow`), Alpha Lock (`alphaLocked`),
/// non-destructive Layer Masks (`maskStrokes` / `maskInverted`), embedded
/// raster images, and linear/radial gradients.
abstract final class LayerCompositorService {
  /// Renders a single [DrawingLayer] onto its own transparent [RasterSurface],
  /// honoring embedded images, gradients, strokes, Alpha Lock, and Layer Mask.
  static RasterSurface renderLayerToSurface(
    DrawingLayer layer, {
    required int width,
    required int height,
    required double scale,
  }) {
    final surface = RasterSurface(width: width, height: height);
    final engine = RasterCanvasEngine(surface);

    // 1. Embedded imported raster image (PNG/JPEG/WebP).
    if (layer.imageDataBase64 != null && layer.imageDataBase64!.isNotEmpty) {
      _paintEmbeddedImage(
        surface,
        layer.imageDataBase64!,
        layer.imageBounds,
        scale,
      );
    }

    // 2. Linear/Radial gradient fills.
    for (final grad in layer.gradients) {
      _paintGradientFill(surface, grad, scale, alphaLocked: layer.alphaLocked);
    }

    // 3. Strokes (respecting Alpha Lock by clipping subsequent strokes to prior alpha).
    final hasBaseContent =
        (layer.imageDataBase64?.isNotEmpty ?? false) ||
        layer.gradients.isNotEmpty;
    for (int i = 0; i < layer.strokes.length; i++) {
      final stroke = layer.strokes[i];
      final clipToExistingAlpha =
          layer.alphaLocked && (i > 0 || hasBaseContent);
      final target = clipToExistingAlpha
          ? RasterSurface(width: width, height: height)
          : surface;
      final strokeEngine = clipToExistingAlpha
          ? RasterCanvasEngine(target)
          : engine;
      final config = BrushStudioConfig.fromStoredStroke(
        stroke.engineConfigJson,
      );
      if (config != null) {
        final scaledStroke = stroke.copyWith(
          points: stroke.points
              .map((p) => p.copyWith(x: p.x * scale, y: p.y * scale))
              .toList(growable: false),
          size: stroke.size * scale,
        );
        UnifiedBrushEngine.rasterizeStroke(
          target,
          scaledStroke,
          config,
          layerOpacity: 1.0,
        );
      } else {
        strokeEngine.drawStroke(
          points: stroke.points.map((p) => p.offset * scale).toList(),
          pressures: stroke.points.map((p) => p.pressure).toList(),
          color: stroke.color,
          size: stroke.size * scale,
          opacity: stroke.opacity,
          eraser: stroke.isEraser,
          soft: KritaBrushCatalog.isSoftRasterBrush(stroke.brush),
          brush: stroke.brush,
        );
      }
      if (clipToExistingAlpha) {
        compositeSurface(
          source: target,
          destination: surface,
          blendMode: stroke.blendMode,
          opacity: 1.0,
          clipAlphaMask: surface.pixels,
        );
      }
    }

    // 4. Non-destructive Layer Mask (grayscale luminance alpha modulation).
    if (layer.hasMask && layer.maskEnabled) {
      final maskAlpha = _buildLayerMaskAlpha(layer, width, height, scale);
      final pixels = surface.pixels;
      for (int p = 0; p < width * height; p++) {
        final aIdx = p * 4 + 3;
        final currentA = pixels[aIdx];
        if (currentA == 0) continue;
        pixels[aIdx] = ((currentA * maskAlpha[p]) / 255.0).round().clamp(
          0,
          255,
        );
      }
    }

    return surface;
  }

  /// Composites [source] onto [destination] using real Porter-Duff + Photoshop
  /// blend math for all 18 Studio blend modes, optional [opacity], and optional
  /// [clipAlphaMask] (RGBA buffer whose alpha channel clips the output for
  /// Clipping Masks and Alpha Lock).
  static void compositeSurface({
    required RasterSurface source,
    required RasterSurface destination,
    required BlendMode blendMode,
    double opacity = 1.0,
    Uint8List? clipAlphaMask,
  }) {
    final op = opacity.clamp(0.0, 1.0);
    if (op <= 0.0) return;

    final w = math.min(source.width, destination.width);
    final h = math.min(source.height, destination.height);
    final src = source.pixels;
    final dst = destination.pixels;

    for (int y = 0; y < h; y++) {
      for (int x = 0; x < w; x++) {
        final idx = (y * destination.width + x) * 4;
        final sIdx = (y * source.width + x) * 4;
        var sa = (src[sIdx + 3] / 255.0) * op;
        if (clipAlphaMask != null && idx + 3 < clipAlphaMask.length) {
          sa *= clipAlphaMask[idx + 3] / 255.0;
        }
        if (sa <= 0.0001) continue;

        if (blendMode == BlendMode.clear) {
          final keep = (1.0 - sa).clamp(0.0, 1.0);
          dst[idx + 3] = (dst[idx + 3] * keep).round().clamp(0, 255);
          continue;
        }

        final sr = src[sIdx] / 255.0;
        final sg = src[sIdx + 1] / 255.0;
        final sb = src[sIdx + 2] / 255.0;

        final dr = dst[idx] / 255.0;
        final dg = dst[idx + 1] / 255.0;
        final db = dst[idx + 2] / 255.0;
        final da = dst[idx + 3] / 255.0;

        final outA = sa + da * (1.0 - sa);
        if (outA <= 0.0001) continue;

        final (br, bg, bb) = _blendRgb(blendMode, sr, sg, sb, dr, dg, db);

        // Standard Porter-Duff compositing with blended overlap region.
        final outR =
            ((1.0 - da) * sa * sr + (1.0 - sa) * da * dr + sa * da * br) / outA;
        final outG =
            ((1.0 - da) * sa * sg + (1.0 - sa) * da * dg + sa * da * bg) / outA;
        final outB =
            ((1.0 - da) * sa * sb + (1.0 - sa) * da * db + sa * da * bb) / outA;

        dst[idx] = (outR * 255.0).round().clamp(0, 255);
        dst[idx + 1] = (outG * 255.0).round().clamp(0, 255);
        dst[idx + 2] = (outB * 255.0).round().clamp(0, 255);
        dst[idx + 3] = (outA * 255.0).round().clamp(0, 255);
      }
    }
  }

  static void _paintEmbeddedImage(
    RasterSurface target,
    String base64Data,
    Rect? bounds,
    double scale,
  ) {
    try {
      final decoded = img.decodeImage(base64Decode(base64Data));
      if (decoded == null || decoded.width <= 0 || decoded.height <= 0) return;
      final dstRect = bounds != null
          ? Rect.fromLTWH(
              bounds.left * scale,
              bounds.top * scale,
              bounds.width * scale,
              bounds.height * scale,
            )
          : Rect.fromLTWH(
              0,
              0,
              target.width.toDouble(),
              target.height.toDouble(),
            );
      final x0 = dstRect.left.floor().clamp(0, target.width);
      final y0 = dstRect.top.floor().clamp(0, target.height);
      final x1 = dstRect.right.ceil().clamp(0, target.width);
      final y1 = dstRect.bottom.ceil().clamp(0, target.height);
      final rw = math.max(1.0, dstRect.width);
      final rh = math.max(1.0, dstRect.height);

      for (int y = y0; y < y1; y++) {
        final sy = (((y - dstRect.top) / rh) * decoded.height).floor().clamp(
          0,
          decoded.height - 1,
        );
        for (int x = x0; x < x1; x++) {
          final sx = (((x - dstRect.left) / rw) * decoded.width).floor().clamp(
            0,
            decoded.width - 1,
          );
          final pixel = decoded.getPixel(sx, sy);
          target.blendColor(
            x,
            y,
            Color.fromARGB(
              pixel.a.toInt().clamp(0, 255),
              pixel.r.toInt().clamp(0, 255),
              pixel.g.toInt().clamp(0, 255),
              pixel.b.toInt().clamp(0, 255),
            ),
          );
        }
      }
    } catch (_) {
      // Ignore malformed embedded image payloads safely.
    }
  }

  static void _paintGradientFill(
    RasterSurface target,
    StudioGradientFill grad,
    double scale, {
    required bool alphaLocked,
  }) {
    final s = grad.start * scale;
    final e = grad.end * scale;
    final delta = e - s;
    final len = math.max(1.0, delta.distance);
    final lenSq = len * len;

    for (int y = 0; y < target.height; y++) {
      for (int x = 0; x < target.width; x++) {
        if (alphaLocked && target.pixels[(y * target.width + x) * 4 + 3] == 0) {
          continue;
        }
        final double t;
        if (grad.isRadial) {
          final dx = x - s.dx;
          final dy = y - s.dy;
          t = (math.sqrt(dx * dx + dy * dy) / len).clamp(0.0, 1.0);
        } else {
          final px = x - s.dx;
          final py = y - s.dy;
          t = ((px * delta.dx + py * delta.dy) / lenSq).clamp(0.0, 1.0);
        }
        final c =
            Color.lerp(grad.startColor, grad.endColor, t) ?? grad.startColor;
        target.blendColor(x, y, c, opacity: grad.opacity);
      }
    }
  }

  static Uint8List _buildLayerMaskAlpha(
    DrawingLayer layer,
    int width,
    int height,
    double scale,
  ) {
    final mask = Uint8List(width * height)
      ..fillRange(0, width * height, layer.maskInverted ? 0 : 255);
    if (layer.maskStrokes.isEmpty) return mask;

    final scratch = RasterSurface(width: width, height: height);
    final engine = RasterCanvasEngine(scratch);
    for (final ms in layer.maskStrokes) {
      final lum =
          0.2126 * ms.color.r + 0.7152 * ms.color.g + 0.0722 * ms.color.b;
      final reveals = !ms.isEraser && lum > 0.5;
      scratch.pixels.fillRange(0, scratch.pixels.length, 0);
      engine.drawStroke(
        points: ms.points.map((p) => p.offset * scale).toList(),
        pressures: ms.points.map((p) => p.pressure).toList(),
        color: Colors.white,
        size: ms.size * scale,
        opacity: ms.opacity,
        eraser: false,
        soft: KritaBrushCatalog.isSoftRasterBrush(ms.brush),
        brush: ms.brush,
      );
      for (int p = 0; p < width * height; p++) {
        final a = scratch.pixels[p * 4 + 3];
        if (a == 0) continue;
        final strength = a / 255.0;
        if (reveals) {
          mask[p] = (mask[p] + (255 - mask[p]) * strength).round().clamp(
            0,
            255,
          );
        } else {
          mask[p] = (mask[p] * (1.0 - strength)).round().clamp(0, 255);
        }
      }
    }
    return mask;
  }

  static (double, double, double) _blendRgb(
    BlendMode mode,
    double sr,
    double sg,
    double sb,
    double dr,
    double dg,
    double db,
  ) {
    switch (mode) {
      case BlendMode.multiply:
        return (sr * dr, sg * dg, sb * db);
      case BlendMode.darken:
        return (math.min(sr, dr), math.min(sg, dg), math.min(sb, db));
      case BlendMode.lighten:
        return (math.max(sr, dr), math.max(sg, dg), math.max(sb, db));
      case BlendMode.screen:
        return (
          1.0 - (1.0 - sr) * (1.0 - dr),
          1.0 - (1.0 - sg) * (1.0 - dg),
          1.0 - (1.0 - sb) * (1.0 - db),
        );
      case BlendMode.colorDodge:
        double dodge(double s, double d) =>
            d == 0 ? 0 : (s >= 1 ? 1 : math.min(1.0, d / (1.0 - s)));
        return (dodge(sr, dr), dodge(sg, dg), dodge(sb, db));
      case BlendMode.colorBurn:
        double burn(double s, double d) =>
            d >= 1 ? 1 : (s <= 0 ? 0 : 1.0 - math.min(1.0, (1.0 - d) / s));
        return (burn(sr, dr), burn(sg, dg), burn(sb, db));
      case BlendMode.plus:
        return (
          math.min(1.0, sr + dr),
          math.min(1.0, sg + dg),
          math.min(1.0, sb + db),
        );
      case BlendMode.overlay:
        double ov(double s, double d) =>
            d < 0.5 ? 2 * s * d : 1.0 - 2 * (1.0 - s) * (1.0 - d);
        return (ov(sr, dr), ov(sg, dg), ov(sb, db));
      case BlendMode.hardLight:
        double hl(double s, double d) =>
            s < 0.5 ? 2 * s * d : 1.0 - 2 * (1.0 - s) * (1.0 - d);
        return (hl(sr, dr), hl(sg, dg), hl(sb, db));
      case BlendMode.softLight:
        double sl(double s, double d) => s <= 0.5
            ? d - (1.0 - 2 * s) * d * (1.0 - d)
            : d + (2 * s - 1.0) * (math.sqrt(d) - d);
        return (sl(sr, dr), sl(sg, dg), sl(sb, db));
      case BlendMode.difference:
        return ((sr - dr).abs(), (sg - dg).abs(), (sb - db).abs());
      case BlendMode.exclusion:
        return (
          sr + dr - 2 * sr * dr,
          sg + dg - 2 * sg * dg,
          sb + db - 2 * sb * db,
        );
      case BlendMode.hue:
      case BlendMode.saturation:
      case BlendMode.color:
      case BlendMode.luminosity:
        return _blendHsl(mode, sr, sg, sb, dr, dg, db);
      default:
        return (sr, sg, sb);
    }
  }

  static (double, double, double) _blendHsl(
    BlendMode mode,
    double sr,
    double sg,
    double sb,
    double dr,
    double dg,
    double db,
  ) {
    final sHsl = HSLColor.fromColor(
      Color.from(alpha: 1, red: sr, green: sg, blue: sb),
    );
    final dHsl = HSLColor.fromColor(
      Color.from(alpha: 1, red: dr, green: dg, blue: db),
    );
    final out = switch (mode) {
      BlendMode.hue => dHsl.withHue(sHsl.hue),
      BlendMode.saturation => dHsl.withSaturation(sHsl.saturation),
      BlendMode.color => dHsl.withHue(sHsl.hue).withSaturation(sHsl.saturation),
      BlendMode.luminosity => dHsl.withLightness(sHsl.lightness),
      _ => sHsl,
    }.toColor();
    return (out.r, out.g, out.b);
  }
}
