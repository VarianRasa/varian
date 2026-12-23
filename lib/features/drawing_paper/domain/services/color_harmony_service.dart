import 'dart:math' as math;

import 'package:flutter/material.dart';

enum ColorHarmonyMode {
  complementary('Complementary'),
  analogous('Analogous'),
  triadic('Triadic'),
  splitComplementary('Split Comp.'),
  tetradic('Tetradic');

  final String label;
  const ColorHarmonyMode(this.label);
}

/// Color math helpers for Drawing Studio's Color Studio panel.
abstract final class ColorHarmonyService {
  /// Returns harmonious swatches derived from [seed] in HSV space.
  static List<Color> generate(Color seed, ColorHarmonyMode mode) {
    final hsv = HSVColor.fromColor(seed);
    final offsets = switch (mode) {
      ColorHarmonyMode.complementary => const [0.0, 180.0],
      ColorHarmonyMode.analogous => const [-30.0, -15.0, 0.0, 15.0, 30.0],
      ColorHarmonyMode.triadic => const [0.0, 120.0, 240.0],
      ColorHarmonyMode.splitComplementary => const [0.0, 150.0, 210.0],
      ColorHarmonyMode.tetradic => const [0.0, 90.0, 180.0, 270.0],
    };

    return offsets
        .map(
          (deg) =>
              hsv.withHue((hsv.hue + deg) % 360.0).withAlpha(seed.a).toColor(),
        )
        .toList(growable: false);
  }

  /// Generates a 5-step tonal value ramp (tint to shade) for [seed].
  static List<Color> tonalRamp(Color seed, {int steps = 5}) {
    if (steps <= 1) return [seed];
    final hsv = HSVColor.fromColor(seed);
    final result = <Color>[];
    for (int i = 0; i < steps; i++) {
      final t = i / (steps - 1);
      final saturation = (hsv.saturation * (0.28 + 0.72 * t)).clamp(0.0, 1.0);
      final value = (0.98 - 0.78 * t).clamp(0.08, 1.0);
      result.add(
        HSVColor.fromAHSV(seed.a, hsv.hue, saturation, value).toColor(),
      );
    }
    return result;
  }

  /// Rec.709 perceptual luminance value check matrix (desaturates to grayscale).
  static const ColorFilter grayscaleValueCheckFilter = ColorFilter.matrix(
    <double>[
      0.2126, 0.7152, 0.0722, 0, 0, //
      0.2126, 0.7152, 0.0722, 0, 0, //
      0.2126, 0.7152, 0.0722, 0, 0, //
      0, 0, 0, 1, 0, //
    ],
  );

  /// Formats [color] as `#RRGGBB` uppercase hex string.
  static String toHex(Color color, {bool includeAlpha = false}) {
    final argb = color.toARGB32();
    final full = argb.toRadixString(16).padLeft(8, '0').toUpperCase();
    return includeAlpha ? '#$full' : '#${full.substring(2)}';
  }

  /// Parses `#RGB`, `#RRGGBB`, or `#AARRGGBB` (with or without leading `#`).
  static Color? tryParseHex(String raw) {
    final cleaned = raw.trim().replaceFirst('#', '');
    if (cleaned.length == 3) {
      final expanded = cleaned.split('').map((c) => '$c$c').join();
      final value = int.tryParse('FF$expanded', radix: 16);
      return value == null ? null : Color(value);
    }
    if (cleaned.length == 6) {
      final value = int.tryParse('FF$cleaned', radix: 16);
      return value == null ? null : Color(value);
    }
    if (cleaned.length == 8) {
      final value = int.tryParse(cleaned, radix: 16);
      return value == null ? null : Color(value);
    }
    return null;
  }

  /// Converts a straight sRGB [color] through a simplified CMYK soft-proof
  /// round-trip so artists can inspect out-of-gamut saturation shifts.
  static Color softProofCmyk(Color color) {
    final r = color.r;
    final g = color.g;
    final b = color.b;
    final k = 1.0 - math.max(r, math.max(g, b));
    if (k >= 0.9999) {
      return Color.from(alpha: color.a, red: 0.06, green: 0.06, blue: 0.06);
    }
    final c = ((1.0 - r - k) / (1.0 - k)).clamp(0.0, 1.0);
    final m = ((1.0 - g - k) / (1.0 - k)).clamp(0.0, 1.0);
    final y = ((1.0 - b - k) / (1.0 - k)).clamp(0.0, 1.0);

    // Apply modest uncoated/coated ink gamut compression and dot gain.
    final kProof = (k * 0.94 + 0.03).clamp(0.0, 1.0);
    final cProof = (c * 0.92).clamp(0.0, 1.0);
    final mProof = (m * 0.90).clamp(0.0, 1.0);
    final yProof = (y * 0.93).clamp(0.0, 1.0);

    final outR = ((1.0 - cProof) * (1.0 - kProof)).clamp(0.0, 1.0);
    final outG = ((1.0 - mProof) * (1.0 - kProof)).clamp(0.0, 1.0);
    final outB = ((1.0 - yProof) * (1.0 - kProof)).clamp(0.0, 1.0);
    return Color.from(alpha: color.a, red: outR, green: outG, blue: outB);
  }
}
