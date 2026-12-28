import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:varian/domain/models/canvas_color_grading.dart';

export 'package:varian/domain/models/canvas_color_grading.dart';

/// Named color grading preset entry.
@immutable
class ColorGradingPreset {
  final String id;
  final String label;
  final CanvasColorGrading grading;

  const ColorGradingPreset({
    required this.id,
    required this.label,
    required this.grading,
  });
}

/// Pure color-matrix, `ui.ImageFilter`, overlay painter, and CSS `filter`
/// builder for universal canvas grading, Image, AnnotatedImage, and Video.
abstract final class MediaColorFilterBuilder {
  static const List<ColorGradingPreset> presets = <ColorGradingPreset>[
    ColorGradingPreset(
      id: 'normal',
      label: 'Normal',
      grading: CanvasColorGrading.identity,
    ),
    ColorGradingPreset(
      id: 'vivid',
      label: 'Vivid',
      grading: CanvasColorGrading(
        contrast: 1.18,
        saturation: 1.32,
        brightness: 0.04,
        sharpness: 0.25,
        filterPresetId: 'vivid',
      ),
    ),
    ColorGradingPreset(
      id: 'editorial',
      label: 'Editorial',
      grading: CanvasColorGrading(
        contrast: 1.08,
        saturation: 0.78,
        temperature: 0.12,
        brightness: 0.02,
        filterPresetId: 'editorial',
      ),
    ),
    ColorGradingPreset(
      id: 'mono',
      label: 'Mono',
      grading: CanvasColorGrading(
        grayscale: true,
        contrast: 1.22,
        filterPresetId: 'mono',
      ),
    ),
    ColorGradingPreset(
      id: 'warm_film',
      label: 'Warm Film',
      grading: CanvasColorGrading(
        sepia: true,
        temperature: 0.26,
        contrast: 1.06,
        vignette: 0.25,
        filterPresetId: 'warm_film',
      ),
    ),
    ColorGradingPreset(
      id: 'cool_studio',
      label: 'Cool Studio',
      grading: CanvasColorGrading(
        temperature: -0.28,
        saturation: 1.08,
        contrast: 1.12,
        filterPresetId: 'cool_studio',
      ),
    ),
    ColorGradingPreset(
      id: 'high_contrast',
      label: 'Punch',
      grading: CanvasColorGrading(
        contrast: 1.42,
        saturation: 1.16,
        sharpness: 0.45,
        filterPresetId: 'high_contrast',
      ),
    ),
    ColorGradingPreset(
      id: 'noir',
      label: 'Noir',
      grading: CanvasColorGrading(
        grayscale: true,
        contrast: 1.48,
        brightness: -0.06,
        vignette: 0.45,
        filterPresetId: 'noir',
      ),
    ),
    ColorGradingPreset(
      id: 'vintage',
      label: 'Vintage',
      grading: CanvasColorGrading(
        sepia: true,
        contrast: 0.92,
        brightness: 0.04,
        saturation: 0.85,
        vignette: 0.30,
        filterPresetId: 'vintage',
      ),
    ),
    ColorGradingPreset(
      id: 'invert',
      label: 'Invert',
      grading: CanvasColorGrading(invert: true, filterPresetId: 'invert'),
    ),
  ];

  static CanvasColorGrading presetById(String? id) {
    if (id == null || id.isEmpty || id == 'normal') {
      return CanvasColorGrading.identity;
    }
    for (final preset in presets) {
      if (preset.id == id) return preset.grading;
    }
    return CanvasColorGrading.identity;
  }

  static List<double> identityMatrix() => <double>[
    1, 0, 0, 0, 0, //
    0, 1, 0, 0, 0, //
    0, 0, 1, 0, 0, //
    0, 0, 0, 1, 0,
  ];

  /// Multiplies two 4x5 RGBA color matrices (row-major, 20 elements).
  static List<double> multiplyMatrices(List<double> a, List<double> b) {
    final result = List<double>.filled(20, 0.0);
    for (var row = 0; row < 4; row++) {
      final r = row * 5;
      for (var col = 0; col < 5; col++) {
        var sum = 0.0;
        for (var k = 0; k < 4; k++) {
          sum += a[r + k] * b[k * 5 + col];
        }
        if (col == 4) sum += a[r + 4];
        result[r + col] = sum;
      }
    }
    return result;
  }

  static List<double> brightnessMatrix(double amount) {
    final b = amount * 255.0;
    return [
      1, 0, 0, 0, b, //
      0, 1, 0, 0, b, //
      0, 0, 1, 0, b, //
      0, 0, 0, 1, 0,
    ];
  }

  static List<double> contrastMatrix(double contrast) {
    final c = contrast.clamp(0.0, 4.0).toDouble();
    final t = (1.0 - c) * 128.0;
    return [
      c, 0, 0, 0, t, //
      0, c, 0, 0, t, //
      0, 0, c, 0, t, //
      0, 0, 0, 1, 0,
    ];
  }

  static List<double> saturationMatrix(double saturation) {
    final s = saturation.clamp(0.0, 4.0).toDouble();
    final inv = 1.0 - s;
    const r = 0.2126;
    const g = 0.7152;
    const b = 0.0722;
    return [
      inv * r + s, inv * g, inv * b, 0, 0, //
      inv * r, inv * g + s, inv * b, 0, 0, //
      inv * r, inv * g, inv * b + s, 0, 0, //
      0, 0, 0, 1, 0,
    ];
  }

  static List<double> exposureMatrix(double exposure) {
    final scale = math.pow(2.0, exposure.clamp(-2.0, 2.0)).toDouble();
    return [
      scale, 0, 0, 0, 0, //
      0, scale, 0, 0, 0, //
      0, 0, scale, 0, 0, //
      0, 0, 0, 1, 0,
    ];
  }

  static List<double> temperatureMatrix(double temperature) {
    final t = temperature.clamp(-1.0, 1.0).toDouble();
    final rScale = (1.0 + t * 0.22).clamp(0.5, 1.6).toDouble();
    final bScale = (1.0 - t * 0.22).clamp(0.5, 1.6).toDouble();
    return [
      rScale, 0, 0, 0, t * 14.0, //
      0, 1, 0, 0, 0, //
      0, 0, bScale, 0, -t * 14.0, //
      0, 0, 0, 1, 0,
    ];
  }

  static List<double> hueRotateMatrix(double degrees) {
    final rad = degrees * math.pi / 180.0;
    final c = math.cos(rad);
    final s = math.sin(rad);
    return [
      0.213 + c * 0.787 - s * 0.213,
      0.715 - c * 0.715 - s * 0.715,
      0.072 - c * 0.072 + s * 0.928,
      0,
      0,
      0.213 - c * 0.213 + s * 0.143,
      0.715 + c * 0.285 + s * 0.140,
      0.072 - c * 0.072 - s * 0.283,
      0,
      0,
      0.213 - c * 0.213 - s * 0.787,
      0.715 - c * 0.715 + s * 0.715,
      0.072 + c * 0.928 + s * 0.072,
      0,
      0,
      0,
      0,
      0,
      1,
      0,
    ];
  }

  /// Micro-contrast & crispness clarity matrix approximating visual sharpness
  /// safely across CanvasKit, SkWasm, and desktop without shader stalls.
  static List<double> sharpnessMatrix(double sharpness) {
    final s = sharpness.clamp(0.0, 2.0).toDouble();
    if (s <= 0.001) return identityMatrix();
    final c = 1.0 + s * 0.24;
    final t = (1.0 - c) * 124.0;
    final sat = 1.0 + s * 0.08;
    return multiplyMatrices(contrastMatrix(c), saturationMatrix(sat))
      ..[4] += t * 0.05
      ..[9] += t * 0.05
      ..[14] += t * 0.05;
  }

  static List<double> highlightsShadowsMatrix({
    double highlights = 0.0,
    double shadows = 0.0,
  }) {
    final h = highlights.clamp(-1.0, 1.0).toDouble();
    final sh = shadows.clamp(-1.0, 1.0).toDouble();
    final scale = (1.0 + h * 0.20 - sh * 0.10).clamp(0.5, 1.6).toDouble();
    final offset = sh * 42.0 + h * 18.0;
    return [
      scale, 0, 0, 0, offset, //
      0, scale, 0, 0, offset, //
      0, 0, scale, 0, offset, //
      0, 0, 0, 1, 0,
    ];
  }

  static List<double> grayscaleMatrix([double amount = 1.0]) {
    final k = amount.clamp(0.0, 1.0).toDouble();
    final inv = 1.0 - k;
    return [
      inv + k * 0.2126, k * 0.7152, k * 0.0722, 0, 0, //
      k * 0.2126, inv + k * 0.7152, k * 0.0722, 0, 0, //
      k * 0.2126, k * 0.7152, inv + k * 0.0722, 0, 0, //
      0, 0, 0, 1, 0,
    ];
  }

  static List<double> sepiaMatrix([double amount = 1.0]) {
    final k = amount.clamp(0.0, 1.0).toDouble();
    final inv = 1.0 - k;
    return [
      inv + k * 0.393, k * 0.769, k * 0.189, 0, 0, //
      k * 0.349, inv + k * 0.686, k * 0.168, 0, 0, //
      k * 0.272, k * 0.534, inv + k * 0.131, 0, 0, //
      0, 0, 0, 1, 0,
    ];
  }

  static List<double> invertMatrix([double amount = 1.0]) {
    final k = amount.clamp(0.0, 1.0).toDouble();
    final a = 1.0 - 2.0 * k;
    final t = 255.0 * k;
    return [
      a, 0, 0, 0, t, //
      0, a, 0, 0, t, //
      0, 0, a, 0, t, //
      0, 0, 0, 1, 0,
    ];
  }

  static List<double> opacityMatrix(double opacity) {
    final a = opacity.clamp(0.0, 1.0).toDouble();
    return [
      1, 0, 0, 0, 0, //
      0, 1, 0, 0, 0, //
      0, 0, 1, 0, 0, //
      0, 0, 0, a, 0,
    ];
  }

  /// Builds a combined 20-element `ColorFilter.matrix` for [grading], or null
  /// when no color transformation is active.
  static List<double>? buildMatrix(CanvasColorGrading grading) {
    var active = false;
    var matrix = identityMatrix();

    void apply(List<double> next) {
      matrix = multiplyMatrices(next, matrix);
      active = true;
    }

    if (grading.exposure.abs() >= 0.001) {
      apply(exposureMatrix(grading.exposure));
    }
    if (grading.brightness.abs() >= 0.001) {
      apply(brightnessMatrix(grading.brightness));
    }
    if ((grading.contrast - 1.0).abs() >= 0.001) {
      apply(contrastMatrix(grading.contrast));
    }
    if (grading.highlights.abs() >= 0.001 || grading.shadows.abs() >= 0.001) {
      apply(
        highlightsShadowsMatrix(
          highlights: grading.highlights,
          shadows: grading.shadows,
        ),
      );
    }
    if ((grading.saturation - 1.0).abs() >= 0.001) {
      apply(saturationMatrix(grading.saturation));
    }
    if (grading.temperature.abs() >= 0.001) {
      apply(temperatureMatrix(grading.temperature));
    }
    if (grading.hue.abs() >= 0.001) {
      apply(hueRotateMatrix(grading.hue));
    }
    if (grading.sharpness >= 0.001) {
      apply(sharpnessMatrix(grading.sharpness));
    }
    if (grading.grayscale) {
      apply(grayscaleMatrix(1.0));
    }
    if (grading.sepia) {
      apply(sepiaMatrix(1.0));
    }
    if (grading.invert) {
      apply(invertMatrix(1.0));
    }
    return active ? matrix : null;
  }

  /// Builds a composable `ui.ImageFilter` (ColorFilter + optional Gaussian
  /// blur) for [grading], or null if identity.
  static ui.ImageFilter? buildImageFilter(CanvasColorGrading grading) {
    ui.ImageFilter? filter;
    final matrix = buildMatrix(grading);
    if (matrix != null) {
      filter = ColorFilter.matrix(matrix);
    }
    if (grading.blur > 0.001) {
      final sigma = (grading.blur.clamp(0.0, 20.0) / 2.0).toDouble();
      final blurFilter = ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma);
      filter = filter == null
          ? blurFilter
          : ui.ImageFilter.compose(outer: blurFilter, inner: filter);
    }
    return filter;
  }

  /// Builds a valid W3C CSS `filter` string for Web `<video>` and `<iframe>`
  /// platform views (returns `'none'` when identity).
  static String buildCssFilter(CanvasColorGrading grading) {
    final parts = <String>[];
    final combinedBrightness =
        ((1.0 + grading.brightness) *
                math.pow(2.0, grading.exposure.clamp(-2.0, 2.0)).toDouble())
            .clamp(0.0, 4.0)
            .toDouble();
    if ((combinedBrightness - 1.0).abs() >= 0.005) {
      parts.add('brightness(${combinedBrightness.toStringAsFixed(3)})');
    }
    final combinedContrast =
        (grading.contrast * (1.0 + grading.sharpness * 0.24))
            .clamp(0.0, 4.0)
            .toDouble();
    if ((combinedContrast - 1.0).abs() >= 0.005) {
      parts.add('contrast(${combinedContrast.toStringAsFixed(3)})');
    }
    final combinedSaturation =
        (grading.saturation * (1.0 + grading.sharpness * 0.08))
            .clamp(0.0, 4.0)
            .toDouble();
    if ((combinedSaturation - 1.0).abs() >= 0.005) {
      parts.add('saturate(${combinedSaturation.toStringAsFixed(3)})');
    }
    var effectiveSepia = grading.sepia ? 1.0 : 0.0;
    var effectiveHue = grading.hue;
    if (grading.temperature > 0.01) {
      effectiveSepia = math.max(effectiveSepia, grading.temperature * 0.35);
    } else if (grading.temperature < -0.01) {
      effectiveHue += grading.temperature * 22.0;
    }
    if (effectiveHue.abs() >= 0.5) {
      parts.add('hue-rotate(${effectiveHue.toStringAsFixed(1)}deg)');
    }
    if (grading.grayscale) {
      parts.add('grayscale(1)');
    }
    if (effectiveSepia >= 0.005) {
      parts.add('sepia(${effectiveSepia.clamp(0.0, 1.0).toStringAsFixed(3)})');
    }
    if (grading.invert) {
      parts.add('invert(1)');
    }
    if (grading.blur > 0.01) {
      parts.add('blur(${(grading.blur / 2.0).toStringAsFixed(2)}px)');
    }
    return parts.isEmpty ? 'none' : parts.join(' ');
  }

  /// Paints optional color tint and radial vignette overlays inside [rect].
  static void paintOverlays(
    Canvas canvas,
    Rect rect,
    CanvasColorGrading grading, {
    RRect? clipRRect,
  }) {
    if (!grading.hasOverlay || rect.isEmpty) return;
    canvas.save();
    if (clipRRect != null) {
      canvas.clipRRect(clipRRect);
    } else {
      canvas.clipRect(rect);
    }
    if (grading.tintColor != null && grading.tintOpacity > 0.001) {
      canvas.drawRect(
        rect,
        Paint()
          ..color = grading.tintColor!.withValues(
            alpha: grading.tintOpacity.clamp(0.0, 1.0),
          )
          ..blendMode = BlendMode.srcATop,
      );
    }
    if (grading.vignette > 0.001) {
      final strength = grading.vignette.clamp(0.0, 1.0);
      canvas.drawRect(
        rect,
        Paint()
          ..shader = RadialGradient(
            center: Alignment.center,
            radius: 0.78,
            colors: [
              Colors.transparent,
              Colors.black.withValues(alpha: strength * 0.72),
            ],
            stops: const [0.42, 1.0],
          ).createShader(rect),
      );
    }
    canvas.restore();
  }
}
