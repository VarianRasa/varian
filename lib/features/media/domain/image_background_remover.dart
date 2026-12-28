import 'dart:collection';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

import '../../../domain/models/image_editing.dart';

/// Named non-destructive photo filter preset applied in [NodePainter].
@immutable
class ImageFilterPreset {
  final String id;
  final String label;
  final String description;
  final List<ImageAdjustment> adjustments;

  const ImageFilterPreset({
    required this.id,
    required this.label,
    required this.description,
    required this.adjustments,
  });
}

/// Curated Canva-grade non-destructive photo filter presets.
class ImageFilterPresetCatalog {
  const ImageFilterPresetCatalog._();

  static const List<ImageFilterPreset> presets = <ImageFilterPreset>[
    ImageFilterPreset(
      id: 'vivid',
      label: 'Vivid',
      description: 'Punched saturation and crisp contrast for hero visuals.',
      adjustments: <ImageAdjustment>[
        ImageAdjustment(
          id: 'preset-vivid-contrast',
          type: ImageAdjustmentType.contrast,
          amount: 1.14,
        ),
        ImageAdjustment(
          id: 'preset-vivid-saturation',
          type: ImageAdjustmentType.saturation,
          amount: 1.32,
        ),
        ImageAdjustment(
          id: 'preset-vivid-brightness',
          type: ImageAdjustmentType.brightness,
          amount: 0.03,
        ),
      ],
    ),
    ImageFilterPreset(
      id: 'editorial',
      label: 'Editorial',
      description: 'Subtle muted color palette with refined tonal contrast.',
      adjustments: <ImageAdjustment>[
        ImageAdjustment(
          id: 'preset-editorial-contrast',
          type: ImageAdjustmentType.contrast,
          amount: 1.12,
        ),
        ImageAdjustment(
          id: 'preset-editorial-saturation',
          type: ImageAdjustmentType.saturation,
          amount: 0.78,
        ),
        ImageAdjustment(
          id: 'preset-editorial-temp',
          type: ImageAdjustmentType.temperature,
          amount: -0.08,
        ),
        ImageAdjustment(
          id: 'preset-editorial-brightness',
          type: ImageAdjustmentType.brightness,
          amount: -0.02,
        ),
      ],
    ),
    ImageFilterPreset(
      id: 'mono',
      label: 'Mono',
      description: 'Clean black-and-white studio monochrome with crisp blacks.',
      adjustments: <ImageAdjustment>[
        ImageAdjustment(
          id: 'preset-mono-grayscale',
          type: ImageAdjustmentType.grayscale,
          amount: 1.0,
        ),
        ImageAdjustment(
          id: 'preset-mono-contrast',
          type: ImageAdjustmentType.contrast,
          amount: 1.16,
        ),
      ],
    ),
    ImageFilterPreset(
      id: 'warmFilm',
      label: 'Warm Film',
      description: 'Golden analog warmth with soft vintage highlights.',
      adjustments: <ImageAdjustment>[
        ImageAdjustment(
          id: 'preset-warmfilm-temp',
          type: ImageAdjustmentType.temperature,
          amount: 0.28,
        ),
        ImageAdjustment(
          id: 'preset-warmfilm-sepia',
          type: ImageAdjustmentType.sepia,
          amount: 0.25,
        ),
        ImageAdjustment(
          id: 'preset-warmfilm-contrast',
          type: ImageAdjustmentType.contrast,
          amount: 1.06,
        ),
        ImageAdjustment(
          id: 'preset-warmfilm-brightness',
          type: ImageAdjustmentType.brightness,
          amount: 0.02,
        ),
      ],
    ),
    ImageFilterPreset(
      id: 'coolStudio',
      label: 'Cool Studio',
      description: 'Balanced daylight cool tint suited for product & UI shots.',
      adjustments: <ImageAdjustment>[
        ImageAdjustment(
          id: 'preset-coolstudio-temp',
          type: ImageAdjustmentType.temperature,
          amount: -0.26,
        ),
        ImageAdjustment(
          id: 'preset-coolstudio-saturation',
          type: ImageAdjustmentType.saturation,
          amount: 0.92,
        ),
        ImageAdjustment(
          id: 'preset-coolstudio-contrast',
          type: ImageAdjustmentType.contrast,
          amount: 1.08,
        ),
        ImageAdjustment(
          id: 'preset-coolstudio-brightness',
          type: ImageAdjustmentType.brightness,
          amount: 0.04,
        ),
      ],
    ),
    ImageFilterPreset(
      id: 'highContrast',
      label: 'High Contrast',
      description: 'Bold darks and bright highlights for headline graphics.',
      adjustments: <ImageAdjustment>[
        ImageAdjustment(
          id: 'preset-hc-contrast',
          type: ImageAdjustmentType.contrast,
          amount: 1.38,
        ),
        ImageAdjustment(
          id: 'preset-hc-saturation',
          type: ImageAdjustmentType.saturation,
          amount: 1.08,
        ),
        ImageAdjustment(
          id: 'preset-hc-brightness',
          type: ImageAdjustmentType.brightness,
          amount: -0.02,
        ),
      ],
    ),
  ];

  static ImageFilterPreset? byId(String? id) {
    final trimmed = id?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    for (final preset in presets) {
      if (preset.id == trimmed) return preset;
    }
    return null;
  }

  static List<ImageAdjustment> adjustmentsFor(String? id) =>
      byId(id)?.adjustments ?? const <ImageAdjustment>[];
}

/// Pure-Dart local background removal utility operating identically across
/// Web and Desktop without native or external AI dependencies.
///
/// Uses an edge-seeded border flood-fill against the dominant perimeter backdrop
/// color with soft alpha feathering along the foreground silhouette.
class ImageBackgroundRemover {
  const ImageBackgroundRemover._();

  /// Removes the backdrop connected to the image edges and returns an RGBA PNG.
  ///
  /// - [tolerance]: Euclidean RGB distance (`0..441`) within which border-connected
  ///   pixels are treated as solid background (`alpha = 0`).
  /// - [feather]: Additional soft-transition band beyond [tolerance] where alpha
  ///   ramps smoothly from `0` to the pixel's original alpha.
  static Uint8List removeBackgroundPng(
    Uint8List pngBytes, {
    double tolerance = 32.0,
    double feather = 12.0,
  }) {
    final decoded = img.decodeImage(pngBytes);
    if (decoded == null) {
      throw const FormatException('Unable to decode image bytes for cutout.');
    }

    final width = decoded.width;
    final height = decoded.height;
    if (width <= 0 || height <= 0) {
      throw const FormatException('Image has zero dimensions.');
    }

    final rgba = decoded.convert(numChannels: 4);
    final safeTolerance = tolerance.clamp(0.0, 441.0).toDouble();
    final safeFeather = feather.clamp(0.0, 128.0).toDouble();
    final maxReach = safeTolerance + safeFeather;

    // 1. Estimate dominant backdrop color from the 4 corners + matching border.
    final refBg = _estimateBorderBackdropColor(rgba, safeTolerance);
    final bgR = refBg.$1;
    final bgG = refBg.$2;
    final bgB = refBg.$3;

    double colorDistance(int x, int y) {
      final px = rgba.getPixel(x, y);
      final dr = px.r.toDouble() - bgR;
      final dg = px.g.toDouble() - bgG;
      final db = px.b.toDouble() - bgB;
      return math.sqrt(dr * dr + dg * dg + db * db);
    }

    final totalPixels = width * height;
    // 0 = unvisited, 1 = removed background, 2 = feathered edge
    final state = Uint8List(totalPixels);
    final queue = Queue<int>();

    void trySeed(int x, int y) {
      final idx = y * width + x;
      if (state[idx] != 0) return;
      final px = rgba.getPixel(x, y);
      if (px.a == 0) {
        state[idx] = 1;
        queue.addLast(idx);
        return;
      }
      final dist = colorDistance(x, y);
      if (dist <= safeTolerance) {
        state[idx] = 1;
        queue.addLast(idx);
      } else if (safeFeather > 0 && dist <= maxReach) {
        state[idx] = 2;
        final factor = ((dist - safeTolerance) / safeFeather).clamp(0.0, 1.0);
        px.a = (px.a.toDouble() * factor).round().clamp(0, 255);
      }
    }

    // Seed along all four perimeter edges.
    for (var x = 0; x < width; x++) {
      trySeed(x, 0);
      if (height > 1) trySeed(x, height - 1);
    }
    for (var y = 1; y < height - 1; y++) {
      trySeed(0, y);
      if (width > 1) trySeed(width - 1, y);
    }

    // 2. 4-connected BFS flood-fill from border seeds.
    while (queue.isNotEmpty) {
      final current = queue.removeFirst();
      final cx = current % width;
      final cy = current ~/ width;
      rgba.getPixel(cx, cy).a = 0;

      if (cx > 0) {
        _visitNeighbor(
          rgba,
          cx - 1,
          cy,
          width,
          state,
          queue,
          safeTolerance,
          safeFeather,
          maxReach,
          colorDistance,
        );
      }
      if (cx + 1 < width) {
        _visitNeighbor(
          rgba,
          cx + 1,
          cy,
          width,
          state,
          queue,
          safeTolerance,
          safeFeather,
          maxReach,
          colorDistance,
        );
      }
      if (cy > 0) {
        _visitNeighbor(
          rgba,
          cx,
          cy - 1,
          width,
          state,
          queue,
          safeTolerance,
          safeFeather,
          maxReach,
          colorDistance,
        );
      }
      if (cy + 1 < height) {
        _visitNeighbor(
          rgba,
          cx,
          cy + 1,
          width,
          state,
          queue,
          safeTolerance,
          safeFeather,
          maxReach,
          colorDistance,
        );
      }
    }

    // 3. Soften immediate 4-neighbors of removed pixels that sit near the
    //    tolerance boundary for clean anti-aliased silhouettes.
    if (safeFeather > 0) {
      final softEdgeReach = safeTolerance + safeFeather * 1.5;
      for (var y = 0; y < height; y++) {
        for (var x = 0; x < width; x++) {
          final idx = y * width + x;
          if (state[idx] != 0) continue;
          final touchesBg =
              (x > 0 && state[idx - 1] == 1) ||
              (x + 1 < width && state[idx + 1] == 1) ||
              (y > 0 && state[idx - width] == 1) ||
              (y + 1 < height && state[idx + width] == 1);
          if (!touchesBg) continue;
          final dist = colorDistance(x, y);
          if (dist <= softEdgeReach) {
            final factor = ((dist - safeTolerance) / (safeFeather * 1.5)).clamp(
              0.15,
              1.0,
            );
            final px = rgba.getPixel(x, y);
            px.a = (px.a.toDouble() * factor).round().clamp(0, 255);
          }
        }
      }
    }

    return Uint8List.fromList(img.encodePng(rgba));
  }

  static void _visitNeighbor(
    img.Image rgba,
    int nx,
    int ny,
    int width,
    Uint8List state,
    Queue<int> queue,
    double tolerance,
    double feather,
    double maxReach,
    double Function(int x, int y) colorDistance,
  ) {
    final nIdx = ny * width + nx;
    if (state[nIdx] != 0) return;
    final px = rgba.getPixel(nx, ny);
    if (px.a == 0) {
      state[nIdx] = 1;
      queue.addLast(nIdx);
      return;
    }
    final dist = colorDistance(nx, ny);
    if (dist <= tolerance) {
      state[nIdx] = 1;
      queue.addLast(nIdx);
    } else if (feather > 0 && dist <= maxReach) {
      state[nIdx] = 2;
      final factor = ((dist - tolerance) / feather).clamp(0.0, 1.0);
      px.a = (px.a.toDouble() * factor).round().clamp(0, 255);
    }
  }

  static (double, double, double) _estimateBorderBackdropColor(
    img.Image image,
    double tolerance,
  ) {
    final w = image.width;
    final h = image.height;
    final corners = <img.Pixel>[
      image.getPixel(0, 0),
      image.getPixel(w - 1, 0),
      image.getPixel(0, h - 1),
      image.getPixel(w - 1, h - 1),
    ];

    // Pick medoid corner (smallest total RGB distance to the other corners).
    var bestCorner = corners.first;
    var bestSum = double.infinity;
    for (final a in corners) {
      var sum = 0.0;
      for (final b in corners) {
        final dr = a.r.toDouble() - b.r.toDouble();
        final dg = a.g.toDouble() - b.g.toDouble();
        final db = a.b.toDouble() - b.b.toDouble();
        sum += math.sqrt(dr * dr + dg * dg + db * db);
      }
      if (sum < bestSum) {
        bestSum = sum;
        bestCorner = a;
      }
    }

    final refR = bestCorner.r.toDouble();
    final refG = bestCorner.g.toDouble();
    final refB = bestCorner.b.toDouble();
    final clusterThreshold = math.max(24.0, tolerance * 1.25);

    var sumR = 0.0;
    var sumG = 0.0;
    var sumB = 0.0;
    var count = 0;

    void sample(int x, int y) {
      final px = image.getPixel(x, y);
      if (px.a == 0) return;
      final dr = px.r.toDouble() - refR;
      final dg = px.g.toDouble() - refG;
      final db = px.b.toDouble() - refB;
      if (math.sqrt(dr * dr + dg * dg + db * db) <= clusterThreshold) {
        sumR += px.r.toDouble();
        sumG += px.g.toDouble();
        sumB += px.b.toDouble();
        count++;
      }
    }

    final stepX = math.max(1, w ~/ 32);
    final stepY = math.max(1, h ~/ 32);
    for (var x = 0; x < w; x += stepX) {
      sample(x, 0);
      if (h > 1) sample(x, h - 1);
    }
    for (var y = 0; y < h; y += stepY) {
      sample(0, y);
      if (w > 1) sample(w - 1, y);
    }

    if (count == 0) return (refR, refG, refB);
    return (sumR / count, sumG / count, sumB / count);
  }
}
