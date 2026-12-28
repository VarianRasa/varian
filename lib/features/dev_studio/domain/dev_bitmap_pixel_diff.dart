import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

/// Result of a per-pixel bitmap comparison between a canvas design render
/// and a live preview screenshot.
@immutable
class DevBitmapPixelDiffResult {
  /// Percentage of compared pixels within [channelThreshold], in `0.0..100.0`.
  final double matchPercent;

  /// Number of pixels whose maximum RGBA channel delta exceeded
  /// [channelThreshold].
  final int diffPixelCount;

  /// Total number of compared pixels (`width * height`).
  final int totalPixels;

  /// Width of the aligned comparison region in pixels.
  final int width;

  /// Height of the aligned comparison region in pixels.
  final int height;

  /// Per-channel delta tolerance (`0..255`) used during comparison.
  final int channelThreshold;

  /// Encoded PNG heatmap highlighting mismatched pixels in bright magenta/red
  /// over a dimmed grayscale baseline of the design image.
  final Uint8List heatmapPng;

  const DevBitmapPixelDiffResult({
    required this.matchPercent,
    required this.diffPixelCount,
    required this.totalPixels,
    required this.width,
    required this.height,
    required this.channelThreshold,
    required this.heatmapPng,
  });

  int get matchedPixelCount => math.max(0, totalPixels - diffPixelCount);
  double get diffPercent => (100.0 - matchPercent).clamp(0.0, 100.0);
}

/// Pure-Dart bitmap pixel diff engine backed by `package:image`.
///
/// Works identically on Desktop and Web (no `dart:io`), producing exact
/// pixel-match percentages and a visual diff heatmap PNG.
abstract final class DevBitmapPixelDiff {
  /// Compares [designPng] against [livePng] over their common bounds and
  /// returns exact match statistics plus an encoded diff heatmap PNG.
  ///
  /// Pixels are considered mismatched when any RGBA channel differs by more
  /// than [channelThreshold] (`0..255`, default `12`). Optional [offsetX] and
  /// [offsetY] shift the design image relative to the live screenshot to
  /// match interactive onion-skin alignment offsets.
  static DevBitmapPixelDiffResult comparePngBytes(
    Uint8List designPng,
    Uint8List livePng, {
    int channelThreshold = 12,
    int offsetX = 0,
    int offsetY = 0,
  }) {
    if (designPng.isEmpty || livePng.isEmpty) {
      throw const FormatException(
        'Both design and live PNG byte buffers must be non-empty.',
      );
    }

    final decodedDesign =
        img.decodePng(designPng) ?? img.decodeImage(designPng);
    final decodedLive = img.decodePng(livePng) ?? img.decodeImage(livePng);
    if (decodedDesign == null || decodedLive == null) {
      throw const FormatException(
        'Unable to decode PNG bytes for bitmap pixel diff.',
      );
    }

    final design = decodedDesign.convert(
      format: img.Format.uint8,
      numChannels: 4,
    );
    final live = decodedLive.convert(format: img.Format.uint8, numChannels: 4);

    final width = math.min(design.width, live.width);
    final height = math.min(design.height, live.height);
    if (width <= 0 || height <= 0) {
      throw const FormatException('Decoded images must have positive bounds.');
    }

    final threshold = channelThreshold.clamp(0, 255);
    final heatmap = img.Image(width: width, height: height, numChannels: 4);
    var diffCount = 0;

    for (var y = 0; y < height; y++) {
      final sy = y - offsetY;
      for (var x = 0; x < width; x++) {
        final sx = x - offsetX;
        final lp = live.getPixel(x, y);
        final lr = lp.r.toInt();
        final lg = lp.g.toInt();
        final lb = lp.b.toInt();
        final la = lp.a.toInt();

        final inDesignBounds =
            sx >= 0 && sy >= 0 && sx < design.width && sy < design.height;
        int dr;
        int dg;
        int db;
        int da;
        int baseR;
        int baseG;
        int baseB;

        if (inDesignBounds) {
          final dp = design.getPixel(sx, sy);
          baseR = dp.r.toInt();
          baseG = dp.g.toInt();
          baseB = dp.b.toInt();
          final ba = dp.a.toInt();
          dr = (baseR - lr).abs();
          dg = (baseG - lg).abs();
          db = (baseB - lb).abs();
          da = (ba - la).abs();
        } else {
          baseR = lr;
          baseG = lg;
          baseB = lb;
          dr = lr;
          dg = lg;
          db = lb;
          da = la;
        }

        final maxDelta = math.max(math.max(dr, dg), math.max(db, da));
        if (maxDelta > threshold) {
          diffCount++;
          // Bright red/magenta highlight proportional to mismatch magnitude.
          final severe = maxDelta > 96;
          heatmap.setPixelRgba(
            x,
            y,
            255,
            severe ? 24 : 56,
            severe ? 112 : 188,
            240,
          );
        } else {
          final luma = ((0.299 * baseR + 0.587 * baseG + 0.114 * baseB) * 0.35)
              .round()
              .clamp(0, 255);
          heatmap.setPixelRgba(x, y, luma, luma, luma, 175);
        }
      }
    }

    final totalPixels = width * height;
    final matchPercent = totalPixels == 0
        ? 100.0
        : ((totalPixels - diffCount) / totalPixels) * 100.0;

    return DevBitmapPixelDiffResult(
      matchPercent: matchPercent.clamp(0.0, 100.0),
      diffPixelCount: diffCount,
      totalPixels: totalPixels,
      width: width,
      height: height,
      channelThreshold: threshold,
      heatmapPng: Uint8List.fromList(img.encodePng(heatmap)),
    );
  }
}
