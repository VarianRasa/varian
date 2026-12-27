import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';

/// Shared color-matrix and image-filter math for non-destructive adjustment
/// layers across live canvas painting and raster export.
abstract final class AdjustmentFilterService {
  static String labelFor(AdjustmentFilterType type) => switch (type) {
    AdjustmentFilterType.brightnessContrast => 'Brightness / Contrast',
    AdjustmentFilterType.hueSaturation => 'Hue / Saturation',
    AdjustmentFilterType.invert => 'Invert',
    AdjustmentFilterType.colorBalance => 'Color Balance',
    AdjustmentFilterType.curves => 'Curves (Lift / Gamma)',
    AdjustmentFilterType.grayscale => 'Grayscale',
    AdjustmentFilterType.gaussianBlur => 'Gaussian Blur',
    AdjustmentFilterType.gradientMap => 'Gradient Map',
  };

  /// Curated 3-stop artist palettes for [AdjustmentFilterType.gradientMap]:
  /// `(name, shadowColor, midtoneColor, highlightColor)`.
  static const List<(String, Color, Color, Color)> gradientMapPresets = [
    ('Sepia Ink', Color(0xFF1F140E), Color(0xFF8C5A3C), Color(0xFFF6E7D2)),
    ('Cyber Duotone', Color(0xFF0F172A), Color(0xFF7C3AED), Color(0xFF38BDF8)),
    ('Warm Sunset', Color(0xFF2B103A), Color(0xFFE14B5A), Color(0xFFFDE08D)),
    ('Noir Contrast', Color(0xFF09090B), Color(0xFF52525B), Color(0xFFFAFAFA)),
    ('Cool Moonlight', Color(0xFF0B132B), Color(0xFF3A506B), Color(0xFFC8E7FF)),
  ];

  static Map<String, double> defaultParams(AdjustmentFilterType type) =>
      switch (type) {
        AdjustmentFilterType.brightnessContrast => const {
          'brightness': 0.0,
          'contrast': 0.0,
        },
        AdjustmentFilterType.hueSaturation => const {
          'hue': 0.0,
          'saturation': 0.0,
          'lightness': 0.0,
        },
        AdjustmentFilterType.invert => const {},
        AdjustmentFilterType.colorBalance => const {
          'red': 0.0,
          'green': 0.0,
          'blue': 0.0,
        },
        AdjustmentFilterType.curves => const {
          'shadows': 0.0,
          'midtones': 0.0,
          'highlights': 0.0,
        },
        AdjustmentFilterType.grayscale => const {'amount': 1.0},
        AdjustmentFilterType.gaussianBlur => const {'sigma': 4.0},
        AdjustmentFilterType.gradientMap => const {
          'preset': 0.0,
          'amount': 1.0,
        },
      };

  /// Returns a Flutter [ImageFilter] for an adjustment layer, or null if no-op.
  static ui.ImageFilter? imageFilterForLayer(DrawingLayer layer) {
    final type = layer.adjustmentFilter;
    if (type == null || !layer.visible || layer.opacity <= 0.0) return null;
    if (type == AdjustmentFilterType.gaussianBlur) {
      final sigma = ((layer.adjustmentParams['sigma'] ?? 4.0) * layer.opacity)
          .clamp(0.0, 48.0);
      if (sigma < 0.05) return null;
      return ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma);
    }
    final matrix = matrixFor(
      type,
      layer.adjustmentParams,
      strength: layer.opacity,
    );
    return ColorFilter.matrix(matrix);
  }

  /// Returns a 4x5 row-major color matrix matching Flutter's [ColorFilter.matrix].
  static List<double> matrixFor(
    AdjustmentFilterType type,
    Map<String, double> params, {
    double strength = 1.0,
  }) {
    final s = strength.clamp(0.0, 1.0);
    final raw = switch (type) {
      AdjustmentFilterType.brightnessContrast => _brightnessContrast(
        brightness: (params['brightness'] ?? 0.0).clamp(-1.0, 1.0),
        contrast: (params['contrast'] ?? 0.0).clamp(-1.0, 1.0),
      ),
      AdjustmentFilterType.hueSaturation => _hueSaturation(
        hueDeg: (params['hue'] ?? 0.0).clamp(-180.0, 180.0),
        saturation: (params['saturation'] ?? 0.0).clamp(-1.0, 1.0),
        lightness: (params['lightness'] ?? 0.0).clamp(-1.0, 1.0),
      ),
      AdjustmentFilterType.invert => const <double>[
        -1, 0, 0, 0, 255, //
        0, -1, 0, 0, 255, //
        0, 0, -1, 0, 255, //
        0, 0, 0, 1, 0, //
      ],
      AdjustmentFilterType.colorBalance => _colorBalance(
        red: (params['red'] ?? 0.0).clamp(-1.0, 1.0),
        green: (params['green'] ?? 0.0).clamp(-1.0, 1.0),
        blue: (params['blue'] ?? 0.0).clamp(-1.0, 1.0),
      ),
      AdjustmentFilterType.curves => _curves(
        shadows: (params['shadows'] ?? 0.0).clamp(-1.0, 1.0),
        midtones: (params['midtones'] ?? 0.0).clamp(-1.0, 1.0),
        highlights: (params['highlights'] ?? 0.0).clamp(-1.0, 1.0),
      ),
      AdjustmentFilterType.grayscale => _saturationMatrix(
        1.0 - (params['amount'] ?? 1.0).clamp(0.0, 1.0),
      ),
      AdjustmentFilterType.gaussianBlur => _identityMatrix,
      AdjustmentFilterType.gradientMap => _gradientMapMatrix(
        presetIndex: (params['preset'] ?? 0.0).round(),
        amount: (params['amount'] ?? 1.0).clamp(0.0, 1.0),
      ),
    };

    if (s >= 0.999) return raw;
    return List<double>.generate(
      20,
      (i) => _identityMatrix[i] * (1.0 - s) + raw[i] * s,
      growable: false,
    );
  }

  /// Applies a 4x5 [matrix] directly to straight RGBA8 pixel bytes in place.
  static void applyMatrixToRgbaBytes(List<int> rgba, List<double> matrix) {
    for (int i = 0; i + 3 < rgba.length; i += 4) {
      final r = rgba[i].toDouble();
      final g = rgba[i + 1].toDouble();
      final b = rgba[i + 2].toDouble();
      final a = rgba[i + 3].toDouble();
      final nr =
          matrix[0] * r +
          matrix[1] * g +
          matrix[2] * b +
          matrix[3] * a +
          matrix[4];
      final ng =
          matrix[5] * r +
          matrix[6] * g +
          matrix[7] * b +
          matrix[8] * a +
          matrix[9];
      final nb =
          matrix[10] * r +
          matrix[11] * g +
          matrix[12] * b +
          matrix[13] * a +
          matrix[14];
      final na =
          matrix[15] * r +
          matrix[16] * g +
          matrix[17] * b +
          matrix[18] * a +
          matrix[19];
      rgba[i] = nr.round().clamp(0, 255);
      rgba[i + 1] = ng.round().clamp(0, 255);
      rgba[i + 2] = nb.round().clamp(0, 255);
      rgba[i + 3] = na.round().clamp(0, 255);
    }
  }

  /// Applies a 3-stop artist Gradient Map LUT directly to RGBA8 pixel bytes.
  static void applyGradientMapToRgbaBytes(
    List<int> rgba, {
    required int presetIndex,
    double strength = 1.0,
  }) {
    final s = strength.clamp(0.0, 1.0);
    if (s <= 0.0001) return;
    final clampedIdx = presetIndex.clamp(0, gradientMapPresets.length - 1);
    final (_, shadow, mid, high) = gradientMapPresets[clampedIdx];
    final sr = shadow.r * 255.0;
    final sg = shadow.g * 255.0;
    final sb = shadow.b * 255.0;
    final mr = mid.r * 255.0;
    final mg = mid.g * 255.0;
    final mb = mid.b * 255.0;
    final hr = high.r * 255.0;
    final hg = high.g * 255.0;
    final hb = high.b * 255.0;

    for (int i = 0; i + 3 < rgba.length; i += 4) {
      if (rgba[i + 3] == 0) continue;
      final r = rgba[i].toDouble();
      final g = rgba[i + 1].toDouble();
      final b = rgba[i + 2].toDouble();
      final lum = ((0.2126 * r + 0.7152 * g + 0.0722 * b) / 255.0).clamp(
        0.0,
        1.0,
      );
      final double mrOut;
      final double mgOut;
      final double mbOut;
      if (lum <= 0.5) {
        final t = lum * 2.0;
        mrOut = sr + (mr - sr) * t;
        mgOut = sg + (mg - sg) * t;
        mbOut = sb + (mb - sb) * t;
      } else {
        final t = (lum - 0.5) * 2.0;
        mrOut = mr + (hr - mr) * t;
        mgOut = mg + (hg - mg) * t;
        mbOut = mb + (hb - mb) * t;
      }
      rgba[i] = (r + (mrOut - r) * s).round().clamp(0, 255);
      rgba[i + 1] = (g + (mgOut - g) * s).round().clamp(0, 255);
      rgba[i + 2] = (b + (mbOut - b) * s).round().clamp(0, 255);
    }
  }

  static List<double> _gradientMapMatrix({
    required int presetIndex,
    required double amount,
  }) {
    final clampedIdx = presetIndex.clamp(0, gradientMapPresets.length - 1);
    final (_, shadow, _, high) = gradientMapPresets[clampedIdx];
    const lr = 0.2126;
    const lg = 0.7152;
    const lb = 0.0722;
    final dr = high.r - shadow.r;
    final dg = high.g - shadow.g;
    final db = high.b - shadow.b;
    final raw = <double>[
      dr * lr, dr * lg, dr * lb, 0, shadow.r * 255.0, //
      dg * lr, dg * lg, dg * lb, 0, shadow.g * 255.0, //
      db * lr, db * lg, db * lb, 0, shadow.b * 255.0, //
      0, 0, 0, 1, 0, //
    ];
    if (amount >= 0.999) return raw;
    return List<double>.generate(
      20,
      (i) => _identityMatrix[i] * (1.0 - amount) + raw[i] * amount,
      growable: false,
    );
  }

  static const List<double> _identityMatrix = <double>[
    1, 0, 0, 0, 0, //
    0, 1, 0, 0, 0, //
    0, 0, 1, 0, 0, //
    0, 0, 0, 1, 0, //
  ];

  static List<double> _brightnessContrast({
    required double brightness,
    required double contrast,
  }) {
    final c = contrast >= 0 ? 1.0 + contrast * 2.0 : 1.0 + contrast * 0.85;
    final bOffset = brightness * 128.0;
    final cOffset = 128.0 * (1.0 - c);
    final t = bOffset + cOffset;
    return <double>[
      c, 0, 0, 0, t, //
      0, c, 0, 0, t, //
      0, 0, c, 0, t, //
      0, 0, 0, 1, 0, //
    ];
  }

  static List<double> _colorBalance({
    required double red,
    required double green,
    required double blue,
  }) {
    final dr = red * 96.0;
    final dg = green * 96.0;
    final db = blue * 96.0;
    return <double>[
      1, 0, 0, 0, dr, //
      0, 1, 0, 0, dg, //
      0, 0, 1, 0, db, //
      0, 0, 0, 1, 0, //
    ];
  }

  static List<double> _curves({
    required double shadows,
    required double midtones,
    required double highlights,
  }) {
    final gain = (1.0 + highlights * 0.55 - shadows * 0.25).clamp(0.25, 2.5);
    final offset = (shadows * 70.0 + midtones * 48.0).clamp(-160.0, 160.0);
    return <double>[
      gain, 0, 0, 0, offset, //
      0, gain, 0, 0, offset, //
      0, 0, gain, 0, offset, //
      0, 0, 0, 1, 0, //
    ];
  }

  static List<double> _saturationMatrix(double sat) {
    const lr = 0.2126;
    const lg = 0.7152;
    const lb = 0.0722;
    final sr = (1 - sat) * lr;
    final sg = (1 - sat) * lg;
    final sb = (1 - sat) * lb;
    return <double>[
      sr + sat, sg, sb, 0, 0, //
      sr, sg + sat, sb, 0, 0, //
      sr, sg, sb + sat, 0, 0, //
      0, 0, 0, 1, 0, //
    ];
  }

  static List<double> _hueSaturation({
    required double hueDeg,
    required double saturation,
    required double lightness,
  }) {
    final rad = hueDeg * math.pi / 180.0;
    final cosA = math.cos(rad);
    final sinA = math.sin(rad);
    const lr = 0.213;
    const lg = 0.715;
    const lb = 0.072;
    final hueMat = <double>[
      lr + cosA * (1 - lr) + sinA * (-lr),
      lg + cosA * (-lg) + sinA * (-lg),
      lb + cosA * (-lb) + sinA * (1 - lb),
      0,
      0,
      lr + cosA * (-lr) + sinA * 0.143,
      lg + cosA * (1 - lg) + sinA * 0.140,
      lb + cosA * (-lb) + sinA * (-0.283),
      0,
      0,
      lr + cosA * (-lr) + sinA * (-(1 - lr)),
      lg + cosA * (-lg) + sinA * lg,
      lb + cosA * (1 - lb) + sinA * lb,
      0,
      0,
      0,
      0,
      0,
      1,
      0,
    ];
    final satMat = _saturationMatrix((1.0 + saturation).clamp(0.0, 2.5));
    final combined = _multiply4x5(satMat, hueMat);
    final lShift = lightness * 128.0;
    combined[4] += lShift;
    combined[9] += lShift;
    combined[14] += lShift;
    return combined;
  }

  static List<double> _multiply4x5(List<double> a, List<double> b) {
    final out = List<double>.filled(20, 0.0);
    for (int r = 0; r < 4; r++) {
      for (int c = 0; c < 4; c++) {
        out[r * 5 + c] =
            a[r * 5] * b[c] +
            a[r * 5 + 1] * b[5 + c] +
            a[r * 5 + 2] * b[10 + c] +
            a[r * 5 + 3] * b[15 + c];
      }
      out[r * 5 + 4] =
          a[r * 5] * b[4] +
          a[r * 5 + 1] * b[9] +
          a[r * 5 + 2] * b[14] +
          a[r * 5 + 3] * b[19] +
          a[r * 5 + 4];
    }
    return out;
  }
}
