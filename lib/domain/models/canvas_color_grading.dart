import 'package:flutter/material.dart';

/// Immutable color-grading and visual filter parameters shared across
/// universal canvas nodes (`StackiStyle.canvasGrading`), Image,
/// AnnotatedImage, and Video payloads.
@immutable
class CanvasColorGrading {
  final double brightness; // -1.0 .. 1.0 (default 0.0)
  final double contrast; // 0.0 .. 2.0 (default 1.0)
  final double saturation; // 0.0 .. 2.0 (default 1.0)
  final double exposure; // -2.0 .. 2.0 (default 0.0)
  final double temperature; // -1.0 .. 1.0 (default 0.0)
  final double hue; // -180.0 .. 180.0 degrees (default 0.0)
  final double sharpness; // 0.0 .. 2.0 (default 0.0)
  final double highlights; // -1.0 .. 1.0 (default 0.0)
  final double shadows; // -1.0 .. 1.0 (default 0.0)
  final double blur; // 0.0 .. 20.0 px (default 0.0)
  final double vignette; // 0.0 .. 1.0 (default 0.0)
  final bool grayscale;
  final bool sepia;
  final bool invert;
  final Color? tintColor;
  final double tintOpacity; // 0.0 .. 1.0 (default 0.0)
  final String? filterPresetId;

  const CanvasColorGrading({
    this.brightness = 0.0,
    this.contrast = 1.0,
    this.saturation = 1.0,
    this.exposure = 0.0,
    this.temperature = 0.0,
    this.hue = 0.0,
    this.sharpness = 0.0,
    this.highlights = 0.0,
    this.shadows = 0.0,
    this.blur = 0.0,
    this.vignette = 0.0,
    this.grayscale = false,
    this.sepia = false,
    this.invert = false,
    this.tintColor,
    this.tintOpacity = 0.0,
    this.filterPresetId,
  });

  static const CanvasColorGrading identity = CanvasColorGrading();

  bool get isIdentity =>
      brightness.abs() < 0.001 &&
      (contrast - 1.0).abs() < 0.001 &&
      (saturation - 1.0).abs() < 0.001 &&
      exposure.abs() < 0.001 &&
      temperature.abs() < 0.001 &&
      hue.abs() < 0.001 &&
      sharpness.abs() < 0.001 &&
      highlights.abs() < 0.001 &&
      shadows.abs() < 0.001 &&
      blur <= 0.001 &&
      vignette <= 0.001 &&
      !grayscale &&
      !sepia &&
      !invert &&
      (tintColor == null || tintOpacity <= 0.001) &&
      (filterPresetId == null || filterPresetId!.isEmpty);

  bool get hasOverlay =>
      vignette > 0.001 || (tintColor != null && tintOpacity > 0.001);

  static double _clampNum(
    Object? raw,
    double min,
    double max,
    double fallback,
  ) {
    if (raw is! num) return fallback;
    final v = raw.toDouble();
    if (!v.isFinite) return fallback;
    return v.clamp(min, max).toDouble();
  }

  factory CanvasColorGrading.fromJson(Map<String, dynamic> json) =>
      CanvasColorGrading(
        brightness: _clampNum(json['brightness'], -1.0, 1.0, 0.0),
        contrast: _clampNum(json['contrast'], 0.0, 2.0, 1.0),
        saturation: _clampNum(json['saturation'], 0.0, 2.0, 1.0),
        exposure: _clampNum(json['exposure'], -2.0, 2.0, 0.0),
        temperature: _clampNum(json['temperature'], -1.0, 1.0, 0.0),
        hue: _clampNum(json['hue'], -180.0, 180.0, 0.0),
        sharpness: _clampNum(json['sharpness'], 0.0, 2.0, 0.0),
        highlights: _clampNum(json['highlights'], -1.0, 1.0, 0.0),
        shadows: _clampNum(json['shadows'], -1.0, 1.0, 0.0),
        blur: _clampNum(json['blur'], 0.0, 20.0, 0.0),
        vignette: _clampNum(json['vignette'], 0.0, 1.0, 0.0),
        grayscale: json['grayscale'] as bool? ?? false,
        sepia: json['sepia'] as bool? ?? false,
        invert: json['invert'] as bool? ?? false,
        tintColor: json['tintColor'] is num
            ? Color((json['tintColor'] as num).toInt())
            : null,
        tintOpacity: _clampNum(json['tintOpacity'], 0.0, 1.0, 0.0),
        filterPresetId: json['filterPresetId'] as String?,
      );

  Map<String, dynamic> toJson() => {
    if (brightness.abs() >= 0.001) 'brightness': brightness,
    if ((contrast - 1.0).abs() >= 0.001) 'contrast': contrast,
    if ((saturation - 1.0).abs() >= 0.001) 'saturation': saturation,
    if (exposure.abs() >= 0.001) 'exposure': exposure,
    if (temperature.abs() >= 0.001) 'temperature': temperature,
    if (hue.abs() >= 0.001) 'hue': hue,
    if (sharpness.abs() >= 0.001) 'sharpness': sharpness,
    if (highlights.abs() >= 0.001) 'highlights': highlights,
    if (shadows.abs() >= 0.001) 'shadows': shadows,
    if (blur > 0.001) 'blur': blur,
    if (vignette > 0.001) 'vignette': vignette,
    if (grayscale) 'grayscale': true,
    if (sepia) 'sepia': true,
    if (invert) 'invert': true,
    if (tintColor != null) 'tintColor': tintColor!.toARGB32(),
    if (tintOpacity > 0.001) 'tintOpacity': tintOpacity,
    if (filterPresetId != null && filterPresetId!.isNotEmpty)
      'filterPresetId': filterPresetId,
  };

  CanvasColorGrading copyWith({
    double? brightness,
    double? contrast,
    double? saturation,
    double? exposure,
    double? temperature,
    double? hue,
    double? sharpness,
    double? highlights,
    double? shadows,
    double? blur,
    double? vignette,
    bool? grayscale,
    bool? sepia,
    bool? invert,
    Color? tintColor,
    bool clearTintColor = false,
    double? tintOpacity,
    String? filterPresetId,
    bool clearFilterPresetId = false,
  }) => CanvasColorGrading(
    brightness: (brightness ?? this.brightness).clamp(-1.0, 1.0).toDouble(),
    contrast: (contrast ?? this.contrast).clamp(0.0, 2.0).toDouble(),
    saturation: (saturation ?? this.saturation).clamp(0.0, 2.0).toDouble(),
    exposure: (exposure ?? this.exposure).clamp(-2.0, 2.0).toDouble(),
    temperature: (temperature ?? this.temperature).clamp(-1.0, 1.0).toDouble(),
    hue: (hue ?? this.hue).clamp(-180.0, 180.0).toDouble(),
    sharpness: (sharpness ?? this.sharpness).clamp(0.0, 2.0).toDouble(),
    highlights: (highlights ?? this.highlights).clamp(-1.0, 1.0).toDouble(),
    shadows: (shadows ?? this.shadows).clamp(-1.0, 1.0).toDouble(),
    blur: (blur ?? this.blur).clamp(0.0, 20.0).toDouble(),
    vignette: (vignette ?? this.vignette).clamp(0.0, 1.0).toDouble(),
    grayscale: grayscale ?? this.grayscale,
    sepia: sepia ?? this.sepia,
    invert: invert ?? this.invert,
    tintColor: clearTintColor ? null : (tintColor ?? this.tintColor),
    tintOpacity: (tintOpacity ?? this.tintOpacity).clamp(0.0, 1.0).toDouble(),
    filterPresetId: clearFilterPresetId
        ? null
        : (filterPresetId ?? this.filterPresetId),
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CanvasColorGrading &&
          other.brightness == brightness &&
          other.contrast == contrast &&
          other.saturation == saturation &&
          other.exposure == exposure &&
          other.temperature == temperature &&
          other.hue == hue &&
          other.sharpness == sharpness &&
          other.highlights == highlights &&
          other.shadows == shadows &&
          other.blur == blur &&
          other.vignette == vignette &&
          other.grayscale == grayscale &&
          other.sepia == sepia &&
          other.invert == invert &&
          other.tintColor == tintColor &&
          other.tintOpacity == tintOpacity &&
          other.filterPresetId == filterPresetId;

  @override
  int get hashCode => Object.hash(
    brightness,
    contrast,
    saturation,
    exposure,
    temperature,
    hue,
    sharpness,
    highlights,
    shadows,
    blur,
    vignette,
    grayscale,
    sepia,
    invert,
    tintColor,
    tintOpacity,
    filterPresetId,
  );
}
