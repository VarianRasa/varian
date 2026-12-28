import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';

/// A single color stop in a multi-stop Gradient Map lookup table.
@immutable
class GradientMapStop {
  final double position;
  final Color color;

  const GradientMapStop(this.position, this.color);
}

/// Shared color-matrix, 256-entry LUT, and image-filter math for non-destructive
/// adjustment layers across live canvas painting and raster export.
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

  /// Builds an exact 256-entry monotone cubic Hermite (Fritsch-Carlson) spline
  /// lookup table mapping input `[0..255]` to output `[0..255]`.
  ///
  /// When [controlPoints] is omitted or empty, derives a canonical 5-point
  /// tonal curve from [shadows], [midtones], and [highlights] (each in
  /// `[-1.0, 1.0]`). All-zero tonal parameters yield the exact identity LUT.
  static Uint8List buildCurvesLut({
    List<Offset>? controlPoints,
    double shadows = 0.0,
    double midtones = 0.0,
    double highlights = 0.0,
  }) {
    final List<Offset> pts;
    if (controlPoints != null && controlPoints.isNotEmpty) {
      pts = _normalizeCurvePoints(controlPoints);
    } else {
      final s = shadows.clamp(-1.0, 1.0);
      final m = midtones.clamp(-1.0, 1.0);
      final h = highlights.clamp(-1.0, 1.0);
      if (s.abs() < 1e-6 && m.abs() < 1e-6 && h.abs() < 1e-6) {
        return Uint8List.fromList(List<int>.generate(256, (i) => i));
      }
      pts = _normalizeCurvePoints([
        Offset(0.0, s > 0 ? (s * 0.20).clamp(0.0, 1.0) : 0.0),
        Offset(0.25, (0.25 + s * 0.24).clamp(0.0, 1.0)),
        Offset(0.50, (0.50 + m * 0.28).clamp(0.0, 1.0)),
        Offset(0.75, (0.75 + h * 0.24).clamp(0.0, 1.0)),
        Offset(1.0, h < 0 ? (1.0 + h * 0.20).clamp(0.0, 1.0) : 1.0),
      ]);
    }

    final lut = Uint8List(256);
    if (pts.length == 1) {
      final constant = (pts.first.dy * 255.0).round().clamp(0, 255);
      lut.fillRange(0, 256, constant);
      return lut;
    }

    final n = pts.length;
    final hStep = List<double>.filled(n - 1, 0.0);
    final delta = List<double>.filled(n - 1, 0.0);
    for (int k = 0; k < n - 1; k++) {
      hStep[k] = pts[k + 1].dx - pts[k].dx;
      delta[k] = hStep[k] > 1e-9 ? (pts[k + 1].dy - pts[k].dy) / hStep[k] : 0.0;
    }

    // Fritsch-Carlson tangent initialization.
    final mTan = List<double>.filled(n, 0.0);
    mTan[0] = delta[0];
    mTan[n - 1] = delta[n - 2];
    for (int k = 1; k < n - 1; k++) {
      if (delta[k - 1] * delta[k] <= 0.0) {
        mTan[k] = 0.0;
      } else {
        mTan[k] = 0.5 * (delta[k - 1] + delta[k]);
      }
    }

    // Enforce monotonicity so spline segments never overshoot control points.
    for (int k = 0; k < n - 1; k++) {
      final dk = delta[k];
      if (dk.abs() < 1e-12) {
        mTan[k] = 0.0;
        mTan[k + 1] = 0.0;
        continue;
      }
      final alpha = mTan[k] / dk;
      final beta = mTan[k + 1] / dk;
      final sqSum = alpha * alpha + beta * beta;
      if (sqSum > 9.0) {
        final tau = 3.0 / math.sqrt(sqSum);
        mTan[k] = tau * alpha * dk;
        mTan[k + 1] = tau * beta * dk;
      }
    }

    var seg = 0;
    for (int i = 0; i < 256; i++) {
      final x = i / 255.0;
      double y;
      if (x <= pts.first.dx) {
        y = pts.first.dy;
      } else if (x >= pts.last.dx) {
        y = pts.last.dy;
      } else {
        while (seg < n - 2 && x > pts[seg + 1].dx) {
          seg++;
        }
        final hk = hStep[seg];
        final t = hk > 1e-9 ? ((x - pts[seg].dx) / hk).clamp(0.0, 1.0) : 0.0;
        final t2 = t * t;
        final t3 = t2 * t;
        final h00 = 2.0 * t3 - 3.0 * t2 + 1.0;
        final h10 = t3 - 2.0 * t2 + t;
        final h01 = -2.0 * t3 + 3.0 * t2;
        final h11 = t3 - t2;
        y =
            h00 * pts[seg].dy +
            h10 * hk * mTan[seg] +
            h01 * pts[seg + 1].dy +
            h11 * hk * mTan[seg + 1];
      }
      lut[i] = (y * 255.0).round().clamp(0, 255);
    }
    return lut;
  }

  /// Builds a 256-entry RGB lookup table (`Uint8List(256 * 3)`) mapping
  /// luminance `[0..255]` through either explicit multi-stop [stops] or one of
  /// [gradientMapPresets].
  static Uint8List buildGradientMapLut({
    int presetIndex = 0,
    List<GradientMapStop>? stops,
  }) {
    final List<GradientMapStop> resolvedStops;
    if (stops != null && stops.isNotEmpty) {
      resolvedStops = List<GradientMapStop>.from(stops)
        ..sort((a, b) => a.position.compareTo(b.position));
    } else {
      final clampedIdx = presetIndex.clamp(0, gradientMapPresets.length - 1);
      final (_, shadow, mid, high) = gradientMapPresets[clampedIdx];
      resolvedStops = [
        GradientMapStop(0.0, shadow),
        GradientMapStop(0.5, mid),
        GradientMapStop(1.0, high),
      ];
    }

    final lut = Uint8List(256 * 3);
    if (resolvedStops.length == 1) {
      final c = resolvedStops.first.color;
      final r = (c.r * 255.0).round().clamp(0, 255);
      final g = (c.g * 255.0).round().clamp(0, 255);
      final b = (c.b * 255.0).round().clamp(0, 255);
      for (int i = 0; i < 256; i++) {
        lut[i * 3] = r;
        lut[i * 3 + 1] = g;
        lut[i * 3 + 2] = b;
      }
      return lut;
    }

    var seg = 0;
    for (int i = 0; i < 256; i++) {
      final lum = i / 255.0;
      double rOut;
      double gOut;
      double bOut;

      if (lum <= resolvedStops.first.position) {
        final c = resolvedStops.first.color;
        rOut = c.r * 255.0;
        gOut = c.g * 255.0;
        bOut = c.b * 255.0;
      } else if (lum >= resolvedStops.last.position) {
        final c = resolvedStops.last.color;
        rOut = c.r * 255.0;
        gOut = c.g * 255.0;
        bOut = c.b * 255.0;
      } else {
        while (seg < resolvedStops.length - 2 &&
            lum > resolvedStops[seg + 1].position) {
          seg++;
        }
        final a = resolvedStops[seg];
        final b = resolvedStops[seg + 1];
        final span = b.position - a.position;
        final t = span > 1e-9
            ? ((lum - a.position) / span).clamp(0.0, 1.0)
            : 0.0;
        rOut = (a.color.r + (b.color.r - a.color.r) * t) * 255.0;
        gOut = (a.color.g + (b.color.g - a.color.g) * t) * 255.0;
        bOut = (a.color.b + (b.color.b - a.color.b) * t) * 255.0;
      }

      lut[i * 3] = rOut.round().clamp(0, 255);
      lut[i * 3 + 1] = gOut.round().clamp(0, 255);
      lut[i * 3 + 2] = bOut.round().clamp(0, 255);
    }
    return lut;
  }

  /// Applies exact 256-entry Curves LUTs (master and/or per-channel RGB) to
  /// straight RGBA8 pixel bytes in place.
  static void applyCurvesToRgbaBytes(
    List<int> rgba, {
    Uint8List? masterLut,
    Uint8List? redLut,
    Uint8List? greenLut,
    Uint8List? blueLut,
    List<Offset>? controlPoints,
    double shadows = 0.0,
    double midtones = 0.0,
    double highlights = 0.0,
    double strength = 1.0,
  }) {
    final s = strength.clamp(0.0, 1.0);
    if (s <= 0.0001) return;

    final effectiveMaster =
        masterLut ??
        ((redLut == null && greenLut == null && blueLut == null)
            ? buildCurvesLut(
                controlPoints: controlPoints,
                shadows: shadows,
                midtones: midtones,
                highlights: highlights,
              )
            : null);

    for (int i = 0; i + 3 < rgba.length; i += 4) {
      if (rgba[i + 3] == 0) continue;
      final origR = rgba[i].clamp(0, 255);
      final origG = rgba[i + 1].clamp(0, 255);
      final origB = rgba[i + 2].clamp(0, 255);

      var mappedR = effectiveMaster != null ? effectiveMaster[origR] : origR;
      var mappedG = effectiveMaster != null ? effectiveMaster[origG] : origG;
      var mappedB = effectiveMaster != null ? effectiveMaster[origB] : origB;

      if (redLut != null) mappedR = redLut[mappedR];
      if (greenLut != null) mappedG = greenLut[mappedG];
      if (blueLut != null) mappedB = blueLut[mappedB];

      if (s >= 0.999) {
        rgba[i] = mappedR;
        rgba[i + 1] = mappedG;
        rgba[i + 2] = mappedB;
      } else {
        rgba[i] = (origR + (mappedR - origR) * s).round().clamp(0, 255);
        rgba[i + 1] = (origG + (mappedG - origG) * s).round().clamp(0, 255);
        rgba[i + 2] = (origB + (mappedB - origB) * s).round().clamp(0, 255);
      }
    }
  }

  /// Applies a 256-entry multi-stop Gradient Map LUT directly to RGBA8 pixels.
  static void applyGradientMapToRgbaBytes(
    List<int> rgba, {
    required int presetIndex,
    List<GradientMapStop>? stops,
    double strength = 1.0,
  }) {
    final s = strength.clamp(0.0, 1.0);
    if (s <= 0.0001) return;
    final lut = buildGradientMapLut(presetIndex: presetIndex, stops: stops);

    for (int i = 0; i + 3 < rgba.length; i += 4) {
      if (rgba[i + 3] == 0) continue;
      final r = rgba[i];
      final g = rgba[i + 1];
      final b = rgba[i + 2];
      final lum = (0.2126 * r + 0.7152 * g + 0.0722 * b).round().clamp(0, 255);
      final lutOffset = lum * 3;
      final mrOut = lut[lutOffset];
      final mgOut = lut[lutOffset + 1];
      final mbOut = lut[lutOffset + 2];
      if (s >= 0.999) {
        rgba[i] = mrOut;
        rgba[i + 1] = mgOut;
        rgba[i + 2] = mbOut;
      } else {
        rgba[i] = (r + (mrOut - r) * s).round().clamp(0, 255);
        rgba[i + 1] = (g + (mgOut - g) * s).round().clamp(0, 255);
        rgba[i + 2] = (b + (mbOut - b) * s).round().clamp(0, 255);
      }
    }
  }

  /// Applies any pixel-wise [AdjustmentFilterType] to RGBA8 bytes, routing
  /// [AdjustmentFilterType.curves] and [AdjustmentFilterType.gradientMap]
  /// through exact 256-entry LUTs and other filters through [matrixFor].
  static void applyAdjustmentToRgbaBytes(
    List<int> rgba, {
    required AdjustmentFilterType type,
    required Map<String, double> params,
    double strength = 1.0,
    List<Offset>? curveControlPoints,
    List<GradientMapStop>? gradientStops,
  }) {
    final s = strength.clamp(0.0, 1.0);
    if (s <= 0.0001) return;

    switch (type) {
      case AdjustmentFilterType.curves:
        applyCurvesToRgbaBytes(
          rgba,
          controlPoints: curveControlPoints,
          shadows: (params['shadows'] ?? 0.0).clamp(-1.0, 1.0),
          midtones: (params['midtones'] ?? 0.0).clamp(-1.0, 1.0),
          highlights: (params['highlights'] ?? 0.0).clamp(-1.0, 1.0),
          strength: s,
        );
        return;
      case AdjustmentFilterType.gradientMap:
        final amount = ((params['amount'] ?? 1.0) * s).clamp(0.0, 1.0);
        applyGradientMapToRgbaBytes(
          rgba,
          presetIndex: (params['preset'] ?? 0.0).round(),
          stops: gradientStops,
          strength: amount,
        );
        return;
      case AdjustmentFilterType.gaussianBlur:
        // Spatial blur requires 2D dimensions and is handled by StudioFilterService.
        return;
      default:
        final matrix = matrixFor(type, params, strength: s);
        applyMatrixToRgbaBytes(rgba, matrix);
    }
  }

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

  static List<Offset> _normalizeCurvePoints(List<Offset> raw) {
    final sorted =
        raw
            .map(
              (p) => Offset(
                p.dx.clamp(0.0, 1.0).toDouble(),
                p.dy.clamp(0.0, 1.0).toDouble(),
              ),
            )
            .toList()
          ..sort((a, b) => a.dx.compareTo(b.dx));
    final deduped = <Offset>[];
    for (final pt in sorted) {
      if (deduped.isNotEmpty && (pt.dx - deduped.last.dx).abs() < 1e-5) {
        deduped[deduped.length - 1] = pt;
      } else {
        deduped.add(pt);
      }
    }
    return deduped;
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
