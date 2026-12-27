import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'raster_canvas_engine.dart';

enum StudioRasterFilterKind {
  gaussianBlur('Gaussian Blur'),
  motionBlur('Motion Blur'),
  sharpen('Sharpen'),
  noise('Film Grain / Noise'),
  chromaticAberration('Chromatic Aberration'),
  halftone('Halftone Dots'),
  posterize('Posterize'),
  invert('Invert Colors'),
  desaturate('Desaturate'),
  liquifyPush('Liquify Push');

  final String label;
  const StudioRasterFilterKind(this.label);
}

/// Pure-Dart pixel filters and displacement warps for raster layers.
abstract final class StudioFilterService {
  static RasterSurface apply(
    RasterSurface source,
    StudioRasterFilterKind kind, {
    double strength = 0.5,
    double radius = 4.0,
    double angleDeg = 0.0,
    Offset? liquifyCenter,
    Offset liquifyDelta = Offset.zero,
  }) {
    final s = strength.clamp(0.0, 1.0);
    return switch (kind) {
      StudioRasterFilterKind.gaussianBlur => _boxBlur(
        source,
        radius: radius.round().clamp(1, 18),
        passes: 2,
      ),
      StudioRasterFilterKind.motionBlur => _motionBlur(
        source,
        length: (radius * 2).round().clamp(1, 28),
        angleDeg: angleDeg,
      ),
      StudioRasterFilterKind.sharpen => _sharpen(source, amount: s * 2.0),
      StudioRasterFilterKind.noise => _addNoise(source, amount: s * 80.0),
      StudioRasterFilterKind.chromaticAberration => _chromaticAberration(
        source,
        shiftPx: (1 + s * 10).round(),
      ),
      StudioRasterFilterKind.halftone => _halftone(
        source,
        cellSize: (4 + (1.0 - s) * 10).round().clamp(4, 18),
      ),
      StudioRasterFilterKind.posterize => _posterize(
        source,
        levels: (2 + (1.0 - s) * 10).round().clamp(2, 16),
      ),
      StudioRasterFilterKind.invert => _invert(source, mix: s),
      StudioRasterFilterKind.desaturate => _desaturate(source, mix: s),
      StudioRasterFilterKind.liquifyPush => liquifyPush(
        source,
        center:
            liquifyCenter ?? Offset(source.width / 2.0, source.height / 2.0),
        delta: liquifyDelta == Offset.zero
            ? Offset(radius * 3.0 * s, 0)
            : liquifyDelta,
        brushRadius: (radius * 10.0).clamp(16.0, 260.0),
        strength: s,
      ),
    };
  }

  /// Displaces pixels smoothly within [brushRadius] around [center] along [delta].
  static RasterSurface liquifyPush(
    RasterSurface source, {
    required Offset center,
    required Offset delta,
    required double brushRadius,
    double strength = 0.7,
  }) {
    final out = source.clone();
    final r = math.max(1.0, brushRadius);
    final rSq = r * r;
    final w = source.width;
    final h = source.height;
    final minX = (center.dx - r).floor().clamp(0, w - 1);
    final maxX = (center.dx + r).ceil().clamp(0, w - 1);
    final minY = (center.dy - r).floor().clamp(0, h - 1);
    final maxY = (center.dy + r).ceil().clamp(0, h - 1);

    for (int y = minY; y <= maxY; y++) {
      for (int x = minX; x <= maxX; x++) {
        final dx = x - center.dx;
        final dy = y - center.dy;
        final dSq = dx * dx + dy * dy;
        if (dSq >= rSq) continue;
        final falloff = (1.0 - math.sqrt(dSq) / r);
        final weight = falloff * falloff * strength.clamp(0.0, 1.0);
        final sx = (x - delta.dx * weight).clamp(0.0, (w - 1).toDouble());
        final sy = (y - delta.dy * weight).clamp(0.0, (h - 1).toDouble());
        out.setColor(x, y, _sampleBilinear(source, sx, sy));
      }
    }
    return out;
  }

  static Color _sampleBilinear(RasterSurface src, double x, double y) {
    final x0 = x.floor().clamp(0, src.width - 1);
    final y0 = y.floor().clamp(0, src.height - 1);
    final x1 = (x0 + 1).clamp(0, src.width - 1);
    final y1 = (y0 + 1).clamp(0, src.height - 1);
    final fx = x - x0;
    final fy = y - y0;

    final c00 = src.colorAt(x0, y0);
    final c10 = src.colorAt(x1, y0);
    final c01 = src.colorAt(x0, y1);
    final c11 = src.colorAt(x1, y1);

    int lerpChannel(int a, int b, int c, int d) {
      final top = a + (b - a) * fx;
      final bot = c + (d - c) * fx;
      return (top + (bot - top) * fy).round().clamp(0, 255);
    }

    int ch(Color c, int shift) => (c.toARGB32() >> shift) & 0xFF;
    return Color.fromARGB(
      lerpChannel(ch(c00, 24), ch(c10, 24), ch(c01, 24), ch(c11, 24)),
      lerpChannel(ch(c00, 16), ch(c10, 16), ch(c01, 16), ch(c11, 16)),
      lerpChannel(ch(c00, 8), ch(c10, 8), ch(c01, 8), ch(c11, 8)),
      lerpChannel(ch(c00, 0), ch(c10, 0), ch(c01, 0), ch(c11, 0)),
    );
  }

  static RasterSurface _boxBlur(
    RasterSurface src, {
    required int radius,
    int passes = 2,
  }) {
    var current = src.pixels;
    final w = src.width;
    final h = src.height;
    final temp = Uint8List(current.length);
    for (int p = 0; p < passes; p++) {
      final next = Uint8List(current.length);
      // Horizontal
      for (int y = 0; y < h; y++) {
        for (int x = 0; x < w; x++) {
          var sr = 0, sg = 0, sb = 0, sa = 0, count = 0;
          final x0 = math.max(0, x - radius);
          final x1 = math.min(w - 1, x + radius);
          for (int k = x0; k <= x1; k++) {
            final idx = (y * w + k) * 4;
            sr += current[idx];
            sg += current[idx + 1];
            sb += current[idx + 2];
            sa += current[idx + 3];
            count++;
          }
          final outIdx = (y * w + x) * 4;
          temp[outIdx] = (sr / count).round();
          temp[outIdx + 1] = (sg / count).round();
          temp[outIdx + 2] = (sb / count).round();
          temp[outIdx + 3] = (sa / count).round();
        }
      }
      // Vertical
      for (int y = 0; y < h; y++) {
        final y0 = math.max(0, y - radius);
        final y1 = math.min(h - 1, y + radius);
        for (int x = 0; x < w; x++) {
          var sr = 0, sg = 0, sb = 0, sa = 0, count = 0;
          for (int k = y0; k <= y1; k++) {
            final idx = (k * w + x) * 4;
            sr += temp[idx];
            sg += temp[idx + 1];
            sb += temp[idx + 2];
            sa += temp[idx + 3];
            count++;
          }
          final outIdx = (y * w + x) * 4;
          next[outIdx] = (sr / count).round();
          next[outIdx + 1] = (sg / count).round();
          next[outIdx + 2] = (sb / count).round();
          next[outIdx + 3] = (sa / count).round();
        }
      }
      current = next;
    }
    return RasterSurface(width: w, height: h, pixels: current);
  }

  static RasterSurface _motionBlur(
    RasterSurface src, {
    required int length,
    required double angleDeg,
  }) {
    final w = src.width;
    final h = src.height;
    final out = Uint8List(src.pixels.length);
    final rad = angleDeg * math.pi / 180.0;
    final dx = math.cos(rad);
    final dy = math.sin(rad);
    final half = length ~/ 2;
    for (int y = 0; y < h; y++) {
      for (int x = 0; x < w; x++) {
        var sr = 0, sg = 0, sb = 0, sa = 0, count = 0;
        for (int k = -half; k <= half; k++) {
          final sx = (x + dx * k).round().clamp(0, w - 1);
          final sy = (y + dy * k).round().clamp(0, h - 1);
          final idx = (sy * w + sx) * 4;
          sr += src.pixels[idx];
          sg += src.pixels[idx + 1];
          sb += src.pixels[idx + 2];
          sa += src.pixels[idx + 3];
          count++;
        }
        final outIdx = (y * w + x) * 4;
        out[outIdx] = (sr / count).round();
        out[outIdx + 1] = (sg / count).round();
        out[outIdx + 2] = (sb / count).round();
        out[outIdx + 3] = (sa / count).round();
      }
    }
    return RasterSurface(width: w, height: h, pixels: out);
  }

  static RasterSurface _sharpen(RasterSurface src, {required double amount}) {
    final w = src.width;
    final h = src.height;
    final out = Uint8List.fromList(src.pixels);
    for (int y = 1; y < h - 1; y++) {
      for (int x = 1; x < w - 1; x++) {
        final c = (y * w + x) * 4;
        for (int ch = 0; ch < 3; ch++) {
          final center = src.pixels[c + ch];
          final neighbors =
              src.pixels[((y - 1) * w + x) * 4 + ch] +
              src.pixels[((y + 1) * w + x) * 4 + ch] +
              src.pixels[(y * w + x - 1) * 4 + ch] +
              src.pixels[(y * w + x + 1) * 4 + ch];
          final laplacian = center * 4 - neighbors;
          out[c + ch] = (center + laplacian * amount * 0.25).round().clamp(
            0,
            255,
          );
        }
      }
    }
    return RasterSurface(width: w, height: h, pixels: out);
  }

  static RasterSurface _addNoise(RasterSurface src, {required double amount}) {
    final out = Uint8List.fromList(src.pixels);
    final rng = math.Random(1337);
    for (int i = 0; i + 3 < out.length; i += 4) {
      if (out[i + 3] == 0) continue;
      final n = ((rng.nextDouble() - 0.5) * 2.0 * amount).round();
      out[i] = (out[i] + n).clamp(0, 255);
      out[i + 1] = (out[i + 1] + n).clamp(0, 255);
      out[i + 2] = (out[i + 2] + n).clamp(0, 255);
    }
    return RasterSurface(width: src.width, height: src.height, pixels: out);
  }

  static RasterSurface _chromaticAberration(
    RasterSurface src, {
    required int shiftPx,
  }) {
    final w = src.width;
    final h = src.height;
    final out = Uint8List(src.pixels.length);
    for (int y = 0; y < h; y++) {
      for (int x = 0; x < w; x++) {
        final rx = (x - shiftPx).clamp(0, w - 1);
        final bx = (x + shiftPx).clamp(0, w - 1);
        final idx = (y * w + x) * 4;
        out[idx] = src.pixels[(y * w + rx) * 4];
        out[idx + 1] = src.pixels[idx + 1];
        out[idx + 2] = src.pixels[(y * w + bx) * 4 + 2];
        out[idx + 3] = src.pixels[idx + 3];
      }
    }
    return RasterSurface(width: w, height: h, pixels: out);
  }

  static RasterSurface _halftone(RasterSurface src, {required int cellSize}) {
    final w = src.width;
    final h = src.height;
    final out = Uint8List(src.pixels.length);
    for (int cy = 0; cy < h; cy += cellSize) {
      for (int cx = 0; cx < w; cx += cellSize) {
        final endY = math.min(h, cy + cellSize);
        final endX = math.min(w, cx + cellSize);
        var sumLum = 0.0;
        var sumA = 0.0;
        var count = 0;
        for (int y = cy; y < endY; y++) {
          for (int x = cx; x < endX; x++) {
            final idx = (y * w + x) * 4;
            final lum =
                0.2126 * src.pixels[idx] +
                0.7152 * src.pixels[idx + 1] +
                0.0722 * src.pixels[idx + 2];
            sumLum += lum;
            sumA += src.pixels[idx + 3];
            count++;
          }
        }
        final avgLum = (sumLum / math.max(1, count)) / 255.0;
        final avgA = (sumA / math.max(1, count)).round().clamp(0, 255);
        final dotRadius = (1.0 - avgLum) * (cellSize * 0.52);
        final centerX = cx + cellSize * 0.5;
        final centerY = cy + cellSize * 0.5;
        for (int y = cy; y < endY; y++) {
          for (int x = cx; x < endX; x++) {
            final idx = (y * w + x) * 4;
            final dist = math.sqrt(
              (x - centerX) * (x - centerX) + (y - centerY) * (y - centerY),
            );
            final ink = dist <= dotRadius;
            out[idx] = ink ? 18 : 255;
            out[idx + 1] = ink ? 18 : 255;
            out[idx + 2] = ink ? 22 : 255;
            out[idx + 3] = avgA;
          }
        }
      }
    }
    return RasterSurface(width: w, height: h, pixels: out);
  }

  static RasterSurface _posterize(RasterSurface src, {required int levels}) {
    final out = Uint8List.fromList(src.pixels);
    final step = 255.0 / math.max(1, levels - 1);
    for (int i = 0; i + 3 < out.length; i += 4) {
      out[i] = ((out[i] / step).round() * step).round().clamp(0, 255);
      out[i + 1] = ((out[i + 1] / step).round() * step).round().clamp(0, 255);
      out[i + 2] = ((out[i + 2] / step).round() * step).round().clamp(0, 255);
    }
    return RasterSurface(width: src.width, height: src.height, pixels: out);
  }

  static RasterSurface _invert(RasterSurface src, {required double mix}) {
    final out = Uint8List.fromList(src.pixels);
    for (int i = 0; i + 3 < out.length; i += 4) {
      out[i] = (out[i] * (1 - mix) + (255 - out[i]) * mix).round().clamp(
        0,
        255,
      );
      out[i + 1] = (out[i + 1] * (1 - mix) + (255 - out[i + 1]) * mix)
          .round()
          .clamp(0, 255);
      out[i + 2] = (out[i + 2] * (1 - mix) + (255 - out[i + 2]) * mix)
          .round()
          .clamp(0, 255);
    }
    return RasterSurface(width: src.width, height: src.height, pixels: out);
  }

  static RasterSurface _desaturate(RasterSurface src, {required double mix}) {
    final out = Uint8List.fromList(src.pixels);
    for (int i = 0; i + 3 < out.length; i += 4) {
      final lum = 0.2126 * out[i] + 0.7152 * out[i + 1] + 0.0722 * out[i + 2];
      out[i] = (out[i] * (1 - mix) + lum * mix).round().clamp(0, 255);
      out[i + 1] = (out[i + 1] * (1 - mix) + lum * mix).round().clamp(0, 255);
      out[i + 2] = (out[i + 2] * (1 - mix) + lum * mix).round().clamp(0, 255);
    }
    return RasterSurface(width: src.width, height: src.height, pixels: out);
  }
}
