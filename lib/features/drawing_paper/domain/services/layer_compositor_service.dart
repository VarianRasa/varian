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
/// non-destructive Layer Masks (`maskStrokes` / `maskInverted`), durable
/// per-layer raster backings, embedded raster images, and linear/radial
/// gradients.
abstract final class LayerCompositorService {
  /// Encodes a straight-RGBA8 [RasterSurface] to compact PNG bytes.
  static Uint8List encodeSurfaceToPng(RasterSurface surface) {
    final image = img.Image.fromBytes(
      width: surface.width,
      height: surface.height,
      bytes: surface.pixels.buffer,
      bytesOffset: surface.pixels.offsetInBytes,
      numChannels: 4,
      order: img.ChannelOrder.rgba,
    );
    return Uint8List.fromList(img.encodePng(image, level: 1));
  }

  /// Decodes PNG/image bytes into a straight-RGBA8 [RasterSurface].
  static RasterSurface? decodePngToSurface(Uint8List bytes) {
    try {
      final decoded = img.decodeImage(bytes);
      if (decoded == null || decoded.width <= 0 || decoded.height <= 0) {
        return null;
      }
      final surface = RasterSurface(
        width: decoded.width,
        height: decoded.height,
      );
      final pixels = surface.pixels;
      for (int y = 0; y < decoded.height; y++) {
        for (int x = 0; x < decoded.width; x++) {
          final p = decoded.getPixel(x, y);
          final idx = (y * decoded.width + x) * 4;
          pixels[idx] = p.r.toInt().clamp(0, 255);
          pixels[idx + 1] = p.g.toInt().clamp(0, 255);
          pixels[idx + 2] = p.b.toInt().clamp(0, 255);
          pixels[idx + 3] = p.a.toInt().clamp(0, 255);
        }
      }
      return surface;
    } catch (_) {
      return null;
    }
  }

  /// Paints durable per-layer raster backing pixels onto [target].
  ///
  /// Uses [overrideSurface] when already materialized in memory, falling back
  /// to [backingPngBytes] or [base64Data].
  static bool paintRasterBacking(
    RasterSurface target, {
    String? base64Data,
    Uint8List? backingPngBytes,
    RasterSurface? overrideSurface,
  }) {
    RasterSurface? source = overrideSurface;
    if (source == null &&
        backingPngBytes != null &&
        backingPngBytes.isNotEmpty) {
      source = decodePngToSurface(backingPngBytes);
    }
    if (source == null && base64Data != null && base64Data.isNotEmpty) {
      try {
        source = decodePngToSurface(base64Decode(base64Data));
      } catch (_) {
        source = null;
      }
    }
    if (source == null) return false;

    if (source.width == target.width && source.height == target.height) {
      final src = source.pixels;
      final dst = target.pixels;
      for (int i = 0; i < src.length; i += 4) {
        final a = src[i + 3];
        if (a == 0) continue;
        if (dst[i + 3] == 0) {
          dst[i] = src[i];
          dst[i + 1] = src[i + 1];
          dst[i + 2] = src[i + 2];
          dst[i + 3] = a;
        } else {
          final x = (i ~/ 4) % target.width;
          final y = (i ~/ 4) ~/ target.width;
          target.blendColor(
            x,
            y,
            Color.fromARGB(a, src[i], src[i + 1], src[i + 2]),
          );
        }
      }
      return true;
    }

    final srcW = source.width;
    final srcH = source.height;
    final dstW = target.width;
    final dstH = target.height;
    for (int y = 0; y < dstH; y++) {
      final sy = ((y + 0.5) * srcH / dstH - 0.5).clamp(
        0.0,
        math.max(0, srcH - 1).toDouble(),
      );
      final y0 = sy.floor();
      final y1 = math.min(srcH - 1, y0 + 1);
      final fy = sy - y0;
      for (int x = 0; x < dstW; x++) {
        final sx = ((x + 0.5) * srcW / dstW - 0.5).clamp(
          0.0,
          math.max(0, srcW - 1).toDouble(),
        );
        final x0 = sx.floor();
        final x1 = math.min(srcW - 1, x0 + 1);
        final fx = sx - x0;

        final i00 = (y0 * srcW + x0) * 4;
        final i10 = (y0 * srcW + x1) * 4;
        final i01 = (y1 * srcW + x0) * 4;
        final i11 = (y1 * srcW + x1) * 4;
        final p = source.pixels;

        int lerpCh(int c) {
          final top = p[i00 + c] + (p[i10 + c] - p[i00 + c]) * fx;
          final bot = p[i01 + c] + (p[i11 + c] - p[i01 + c]) * fx;
          return (top + (bot - top) * fy).round().clamp(0, 255);
        }

        final a = lerpCh(3);
        if (a == 0) continue;
        target.blendColor(
          x,
          y,
          Color.fromARGB(a, lerpCh(0), lerpCh(1), lerpCh(2)),
        );
      }
    }
    return true;
  }

  /// Renders a [DrawingLayer]'s base pixel content (durable raster backing,
  /// embedded image, gradients, and strokes with Alpha Lock) without applying
  /// non-destructive Layer Masks or Layer Effects.
  static RasterSurface renderLayerBaseToSurface(
    DrawingLayer layer, {
    required int width,
    required int height,
    required double scale,
    RasterSurface? overrideBackingSurface,
    Uint8List? backingPngBytes,
  }) {
    final surface = RasterSurface(width: width, height: height);
    final engine = RasterCanvasEngine(surface);

    // 0. Durable per-layer raster backing (Liquify / Filter / Raster edits).
    final hasBacking = paintRasterBacking(
      surface,
      base64Data: layer.rasterBackingBase64,
      backingPngBytes: backingPngBytes,
      overrideSurface: overrideBackingSurface,
    );

    // 1. Embedded imported raster image (PNG/JPEG/WebP).
    if (layer.imageDataBase64 != null && layer.imageDataBase64!.isNotEmpty) {
      paintEmbeddedImage(
        surface,
        layer.imageDataBase64!,
        layer.imageBounds,
        scale,
      );
    }

    // 2. Linear/Radial gradient fills.
    for (final grad in layer.gradients) {
      paintGradientFill(surface, grad, scale, alphaLocked: layer.alphaLocked);
    }

    // 3. Strokes (respecting Alpha Lock by clipping subsequent strokes to prior alpha).
    final hasBaseContent =
        hasBacking ||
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
          blendMode: config?.blendMode ?? stroke.blendMode,
          opacity: 1.0,
          clipAlphaMask: surface.pixels,
        );
      }
    }

    return surface;
  }

  /// Applies non-destructive Layer Mask and Layer Effects to [baseSurface].
  static RasterSurface applyMaskAndEffects(
    RasterSurface baseSurface,
    DrawingLayer layer, {
    required double scale,
  }) {
    final width = baseSurface.width;
    final height = baseSurface.height;

    // 4. Non-destructive Layer Mask (grayscale luminance alpha modulation).
    if (layer.hasMask && layer.maskEnabled) {
      final maskAlpha = _buildLayerMaskAlpha(layer, width, height, scale);
      final pixels = baseSurface.pixels;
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

    // 5. Non-destructive Layer Effects (Drop Shadow, Outer Glow, Stroke Outline).
    if (layer.effects.isActive) {
      return _applyLayerEffects(baseSurface, layer.effects, scale);
    }

    return baseSurface;
  }

  /// Renders a single [DrawingLayer] onto its own transparent [RasterSurface],
  /// honoring durable raster backings, embedded images, gradients, strokes,
  /// Alpha Lock, Layer Mask, and Layer Effects.
  static RasterSurface renderLayerToSurface(
    DrawingLayer layer, {
    required int width,
    required int height,
    required double scale,
    RasterSurface? overrideBackingSurface,
    Uint8List? backingPngBytes,
  }) {
    final baseSurface = renderLayerBaseToSurface(
      layer,
      width: width,
      height: height,
      scale: scale,
      overrideBackingSurface: overrideBackingSurface,
      backingPngBytes: backingPngBytes,
    );
    return applyMaskAndEffects(baseSurface, layer, scale: scale);
  }

  static RasterSurface _applyLayerEffects(
    RasterSurface source,
    LayerEffects effects,
    double scale,
  ) {
    final w = source.width;
    final h = source.height;
    final out = RasterSurface(width: w, height: h);
    final srcAlpha = Uint8List(w * h);
    for (int p = 0; p < w * h; p++) {
      srcAlpha[p] = source.pixels[p * 4 + 3];
    }

    // 5a. Drop Shadow (behind layer artwork)
    if (effects.dropShadowEnabled) {
      final blurR = math
          .max(1, (effects.shadowBlur * scale).round())
          .clamp(1, 18);
      final blurred = _boxBlurAlpha(srcAlpha, w, h, blurR);
      final ox = (effects.shadowOffset.dx * scale).round();
      final oy = (effects.shadowOffset.dy * scale).round();
      final shadowSurf = RasterSurface(width: w, height: h);
      final sr = (effects.shadowColor.r * 255).round().clamp(0, 255);
      final sg = (effects.shadowColor.g * 255).round().clamp(0, 255);
      final sb = (effects.shadowColor.b * 255).round().clamp(0, 255);
      final saBase = effects.shadowColor.a;
      for (int y = 0; y < h; y++) {
        final sy = y - oy;
        if (sy < 0 || sy >= h) continue;
        for (int x = 0; x < w; x++) {
          final sx = x - ox;
          if (sx < 0 || sx >= w) continue;
          final a = (blurred[sy * w + sx] * saBase).round().clamp(0, 255);
          if (a == 0) continue;
          final idx = (y * w + x) * 4;
          shadowSurf.pixels[idx] = sr;
          shadowSurf.pixels[idx + 1] = sg;
          shadowSurf.pixels[idx + 2] = sb;
          shadowSurf.pixels[idx + 3] = a;
        }
      }
      compositeSurface(
        source: shadowSurf,
        destination: out,
        blendMode: BlendMode.srcOver,
      );
    }

    // 5b. Outer Glow (blurred halo around alpha silhouette)
    if (effects.outerGlowEnabled) {
      final glowR = math
          .max(1, (effects.glowRadius * scale).round())
          .clamp(1, 20);
      final dilated = _dilateAlpha(srcAlpha, w, h, math.max(1, glowR ~/ 2));
      final halo = _boxBlurAlpha(dilated, w, h, glowR);
      final glowSurf = RasterSurface(width: w, height: h);
      final gr = (effects.glowColor.r * 255).round().clamp(0, 255);
      final gg = (effects.glowColor.g * 255).round().clamp(0, 255);
      final gb = (effects.glowColor.b * 255).round().clamp(0, 255);
      final gaBase = effects.glowColor.a;
      for (int p = 0; p < w * h; p++) {
        final a = (halo[p] * gaBase).round().clamp(0, 255);
        if (a == 0) continue;
        final idx = p * 4;
        glowSurf.pixels[idx] = gr;
        glowSurf.pixels[idx + 1] = gg;
        glowSurf.pixels[idx + 2] = gb;
        glowSurf.pixels[idx + 3] = a;
      }
      compositeSurface(
        source: glowSurf,
        destination: out,
        blendMode: BlendMode.srcOver,
      );
    }

    // 5c. Crisp Stroke Outline (dilated silhouette around layer pixels)
    if (effects.strokeEnabled) {
      final strokeR = math
          .max(1, (effects.strokeWidth * scale).round())
          .clamp(1, 14);
      final dilated = _dilateAlpha(srcAlpha, w, h, strokeR);
      final strokeSurf = RasterSurface(width: w, height: h);
      final cr = (effects.strokeColor.r * 255).round().clamp(0, 255);
      final cg = (effects.strokeColor.g * 255).round().clamp(0, 255);
      final cb = (effects.strokeColor.b * 255).round().clamp(0, 255);
      final caBase = effects.strokeColor.a;
      for (int p = 0; p < w * h; p++) {
        final a = (dilated[p] * caBase).round().clamp(0, 255);
        if (a == 0) continue;
        final idx = p * 4;
        strokeSurf.pixels[idx] = cr;
        strokeSurf.pixels[idx + 1] = cg;
        strokeSurf.pixels[idx + 2] = cb;
        strokeSurf.pixels[idx + 3] = a;
      }
      compositeSurface(
        source: strokeSurf,
        destination: out,
        blendMode: BlendMode.srcOver,
      );
    }

    // 5d. Composite the original layer artwork cleanly on top of all effects.
    compositeSurface(
      source: source,
      destination: out,
      blendMode: BlendMode.srcOver,
    );
    return out;
  }

  static Uint8List _dilateAlpha(Uint8List alpha, int w, int h, int radius) {
    final horiz = Uint8List(w * h);
    for (int y = 0; y < h; y++) {
      final row = y * w;
      for (int x = 0; x < w; x++) {
        var maxA = 0;
        final x0 = math.max(0, x - radius);
        final x1 = math.min(w - 1, x + radius);
        for (int kx = x0; kx <= x1; kx++) {
          final v = alpha[row + kx];
          if (v > maxA) maxA = v;
          if (maxA == 255) break;
        }
        horiz[row + x] = maxA;
      }
    }
    final out = Uint8List(w * h);
    for (int x = 0; x < w; x++) {
      for (int y = 0; y < h; y++) {
        var maxA = 0;
        final y0 = math.max(0, y - radius);
        final y1 = math.min(h - 1, y + radius);
        for (int ky = y0; ky <= y1; ky++) {
          final v = horiz[ky * w + x];
          if (v > maxA) maxA = v;
          if (maxA == 255) break;
        }
        out[y * w + x] = maxA;
      }
    }
    return out;
  }

  static Uint8List _boxBlurAlpha(Uint8List alpha, int w, int h, int radius) {
    final horiz = Uint8List(w * h);
    final inv = 1.0 / (radius * 2 + 1);
    for (int y = 0; y < h; y++) {
      final row = y * w;
      for (int x = 0; x < w; x++) {
        var sum = 0;
        for (int dx = -radius; dx <= radius; dx++) {
          final kx = (x + dx).clamp(0, w - 1);
          sum += alpha[row + kx];
        }
        horiz[row + x] = (sum * inv).round().clamp(0, 255);
      }
    }
    final out = Uint8List(w * h);
    for (int x = 0; x < w; x++) {
      for (int y = 0; y < h; y++) {
        var sum = 0;
        for (int dy = -radius; dy <= radius; dy++) {
          final ky = (y + dy).clamp(0, h - 1);
          sum += horiz[ky * w + x];
        }
        out[y * w + x] = (sum * inv).round().clamp(0, 255);
      }
    }
    return out;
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

  static void paintEmbeddedImage(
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

  static void paintGradientFill(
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
