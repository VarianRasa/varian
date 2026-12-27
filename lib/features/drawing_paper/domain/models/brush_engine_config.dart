import 'dart:convert';
import 'dart:math' as math;

import 'package:image/image.dart' as image;
import 'package:flutter/material.dart';

import '../services/brush_engines/capy_preset_catalog.dart';

/// Identifies the brush engine driving a [BrushStudioConfig] preset.
enum BrushEngineKind {
  krita,
  libmypaint,
  hokusai,
  saier,
  capycanvas,
  p5brush,
  custom,
}

extension BrushEngineKindMeta on BrushEngineKind {
  String get label => switch (this) {
    BrushEngineKind.krita => 'Krita',
    BrushEngineKind.libmypaint => 'libmypaint',
    BrushEngineKind.hokusai => 'Hokusai',
    BrushEngineKind.saier => 'Saier',
    BrushEngineKind.capycanvas => 'CapyCanvas',
    BrushEngineKind.p5brush => 'p5.brush',
    BrushEngineKind.custom => 'Custom',
  };

  String get shortTag => switch (this) {
    BrushEngineKind.krita => 'KR',
    BrushEngineKind.libmypaint => 'MP',
    BrushEngineKind.hokusai => 'HK',
    BrushEngineKind.saier => 'SR',
    BrushEngineKind.capycanvas => 'CC',
    BrushEngineKind.p5brush => 'P5',
    BrushEngineKind.custom => 'CU',
  };
}

/// All input signals supported by libmypaint and Hokusai dynamics mappings.
enum MyPaintInput {
  pressure('pressure', 'Pressure', 0.0, 1.0),
  speed1('speed1', 'Fine Speed', 0.0, 4.0),
  speed2('speed2', 'Gross Speed', 0.0, 4.0),
  random('random', 'Random', 0.0, 1.0),
  stroke('stroke', 'Stroke Progress', 0.0, 1.0),
  direction('direction', 'Direction', 0.0, 180.0),
  directionAngle('direction_angle', 'Direction 360', 0.0, 360.0),
  tiltDeclination('tilt_declination', 'Tilt', 0.0, 90.0),
  tiltAscension('tilt_ascension', 'Tilt Angle', -180.0, 180.0),
  tiltDeclinationX('tilt_declinationx', 'Tilt X', -90.0, 90.0),
  tiltDeclinationY('tilt_declinationy', 'Tilt Y', -90.0, 90.0),
  gridmapX('gridmap_x', 'GridMap X', 0.0, 256.0),
  gridmapY('gridmap_y', 'GridMap Y', 0.0, 256.0),
  surfaceMapX('surfacemap_x', 'Surface Map X', 0.0, 256.0),
  surfaceMapY('surfacemap_y', 'Surface Map Y', 0.0, 256.0),
  brushRadius('brush_radius', 'Base Brush Radius', -2.0, 6.0),
  custom('custom', 'Custom', -10.0, 10.0),
  attackAngle('attack_angle', 'Attack Angle', -180.0, 180.0),
  barrelRotation('barrel_rotation', 'Barrel Rotation', -180.0, 180.0),
  viewZoom('viewzoom', 'View Zoom', -2.77, 4.15),
  viewRotation('view_rotation', 'View Rotation', -180.0, 180.0);

  final String wireName;
  final String label;
  final double min;
  final double max;

  const MyPaintInput(this.wireName, this.label, this.min, this.max);

  static MyPaintInput? fromWireName(String raw) {
    if (raw == 'view_zoom') return viewZoom;
    for (final value in values) {
      if (value.wireName == raw || value.name == raw) return value;
    }
    return null;
  }
}

/// Core libmypaint brush settings (matching `brushsettings.json` wire names).
enum MyPaintSetting {
  opaque('opaque', 'Opaque', 0.0, 2.0, 1.0),
  opaqueMultiply('opaque_multiply', 'Opaque Multiply', 0.0, 2.0, 0.0),
  opaqueLinearize('opaque_linearize', 'Linearize Opacity', 0.0, 2.0, 0.9),
  radiusLogarithmic('radius_logarithmic', 'Radius (log)', -2.0, 6.0, 2.0),
  hardness('hardness', 'Hardness', 0.0, 1.0, 0.8),
  softness('softness', 'Softness', 0.0, 1.0, 0.0),
  antiAliasing('anti_aliasing', 'Pixel Feather', 0.0, 5.0, 1.0),
  dabsPerBasicRadius('dabs_per_basic_radius', 'Dabs/Basic R', 0.0, 200.0, 0.0),
  dabsPerActualRadius(
    'dabs_per_actual_radius',
    'Dabs/Actual R',
    0.0,
    200.0,
    2.0,
  ),
  dabsPerSecond('dabs_per_second', 'Dabs/Sec', 0.0, 200.0, 0.0),
  gridmapScale('gridmap_scale', 'GridMap Scale', -10.0, 10.0, 0.0),
  gridmapScaleX('gridmap_scale_x', 'GridMap Scale X', 0.0, 10.0, 1.0),
  gridmapScaleY('gridmap_scale_y', 'GridMap Scale Y', 0.0, 10.0, 1.0),
  radiusByRandom('radius_by_random', 'Random Radius', 0.0, 1.5, 0.0),
  speed1Slowness('speed1_slowness', 'Fine Speed Slowness', 0.0, 0.2, 0.04),
  speed2Slowness('speed2_slowness', 'Gross Speed Slowness', 0.0, 3.0, 0.8),
  speed1Gamma('speed1_gamma', 'Fine Speed Gamma', -8.0, 8.0, 4.0),
  speed2Gamma('speed2_gamma', 'Gross Speed Gamma', -8.0, 8.0, 4.0),
  offsetByRandom('offset_by_random', 'Offset Random', 0.0, 25.0, 0.0),
  offsetY('offset_y', 'Offset Y', -40.0, 40.0, 0.0),
  offsetX('offset_x', 'Offset X', -40.0, 40.0, 0.0),
  offsetAngle('offset_angle', 'Angular Offset: Direction', -40.0, 40.0, 0.0),
  offsetAngleAsc(
    'offset_angle_asc',
    'Angular Offset: Ascension',
    -40.0,
    40.0,
    0.0,
  ),
  offsetAngleView(
    'offset_angle_view',
    'Angular Offset: View',
    -40.0,
    40.0,
    0.0,
  ),
  offsetAngle2(
    'offset_angle_2',
    'Angular Offset Mirrored: Direction',
    0.0,
    40.0,
    0.0,
  ),
  offsetAngle2Asc(
    'offset_angle_2_asc',
    'Angular Offset Mirrored: Ascension',
    0.0,
    40.0,
    0.0,
  ),
  offsetAngle2View(
    'offset_angle_2_view',
    'Angular Offset Mirrored: View',
    0.0,
    40.0,
    0.0,
  ),
  offsetAngleAdj(
    'offset_angle_adj',
    'Angular Offsets Adjustment',
    -180.0,
    180.0,
    0.0,
  ),
  offsetMultiplier('offset_multiplier', 'Offsets Multiplier', -2.0, 3.0, 0.0),
  offsetBySpeed('offset_by_speed', 'Offset Speed', -3.0, 3.0, 0.0),
  offsetBySpeedSlowSpeed(
    'offset_by_speed_slowness',
    'Offset by Speed Filter',
    0.0,
    15.0,
    1.0,
  ),
  slowTracking('slow_tracking', 'Slow Tracking', 0.0, 10.0, 0.0),
  slowTrackingPerDab(
    'slow_tracking_per_dab',
    'Tracking Per Dab',
    0.0,
    10.0,
    0.0,
  ),
  trackingNoise('tracking_noise', 'Tracking Noise', 0.0, 12.0, 0.0),
  colorH('color_h', 'Color Hue', 0.0, 1.0, 0.0),
  colorS('color_s', 'Color Sat', 0.0, 1.0, 0.0),
  colorV('color_v', 'Color Val', 0.0, 1.0, 0.0),
  restoreColor('restore_color', 'Restore Color', 0.0, 1.0, 0.0),
  changeColorH('change_color_h', 'Shift Hue', -2.0, 2.0, 0.0),
  changeColorL('change_color_l', 'Shift Lightness', -2.0, 2.0, 0.0),
  changeColorHslS('change_color_hsl_s', 'Shift HSL Sat', -2.0, 2.0, 0.0),
  changeColorV('change_color_v', 'Shift Value', -2.0, 2.0, 0.0),
  changeColorHsvS('change_color_hsv_s', 'Shift HSV Sat', -2.0, 2.0, 0.0),
  smudge('smudge', 'Smudge', 0.0, 1.0, 0.0),
  paintMode('paint_mode', 'Paint Mode', 0.0, 1.0, 0.0),
  smudgeTransparency(
    'smudge_transparency',
    'Smudge Transparency',
    -1.0,
    1.0,
    0.0,
  ),
  smudgeLength('smudge_length', 'Smudge Length', 0.0, 1.0, 0.5),
  smudgeLengthLog(
    'smudge_length_log',
    'Smudge Length Multiplier',
    0.0,
    20.0,
    0.0,
  ),
  smudgeBucket('smudge_bucket', 'Smudge Bucket', 0.0, 255.0, 0.0),
  smudgeRadiusLog('smudge_radius_log', 'Smudge Radius', -1.6, 1.6, 0.0),
  eraser('eraser', 'Eraser', 0.0, 1.0, 0.0),
  strokeThreshold('stroke_threshold', 'Stroke Threshold', 0.0, 0.5, 0.0),
  strokeDurationLog(
    'stroke_duration_logarithmic',
    'Stroke Dur',
    -1.0,
    7.0,
    4.0,
  ),
  strokeHoldtime('stroke_holdtime', 'Stroke Hold', 0.0, 10.0, 0.0),
  customInput('custom_input', 'Custom Input', -5.0, 5.0, 0.0),
  customInputSlowness(
    'custom_input_slowness',
    'Custom Slowness',
    0.0,
    10.0,
    0.0,
  ),
  ellipticalDabRatio('elliptical_dab_ratio', 'Dab Ratio', 1.0, 10.0, 1.0),
  ellipticalDabAngle('elliptical_dab_angle', 'Dab Angle', 0.0, 180.0, 90.0),
  directionFilter('direction_filter', 'Direction Filter', 0.0, 10.0, 2.0),
  lockAlpha('lock_alpha', 'Lock Alpha', 0.0, 1.0, 0.0),
  colorize('colorize', 'Colorize', 0.0, 1.0, 0.0),
  posterize('posterize', 'Posterize', 0.0, 1.0, 0.0),
  posterizeNum('posterize_num', 'Posterization Levels', 0.01, 1.28, 0.05),
  snapToPixel('snap_to_pixel', 'Snap to Pixel', 0.0, 1.0, 0.0),
  pressureGainLog('pressure_gain_log', 'Pressure Gain', -1.8, 1.8, 0.0),
  gravityForce('gravity_force', 'Gravity', 0.0, 1.0, 0.0);

  final String wireName;
  final String label;
  final double min;
  final double max;
  final double defaultValue;

  const MyPaintSetting(
    this.wireName,
    this.label,
    this.min,
    this.max,
    this.defaultValue,
  );

  static MyPaintSetting? fromWireName(String raw) {
    if (raw == 'offset_by_speed_slow_speed') return offsetBySpeedSlowSpeed;
    for (final value in values) {
      if (value.wireName == raw || value.name == raw) return value;
    }
    return null;
  }
}

/// Piecewise-linear mapping curve used by libmypaint and Hokusai.
class DynamicsCurve {
  final List<Offset> points;

  const DynamicsCurve({
    this.points = const [Offset(0.0, 0.0), Offset(1.0, 1.0)],
  });

  static const DynamicsCurve flat = DynamicsCurve(
    points: [Offset(0.0, 0.0), Offset(1.0, 0.0)],
  );

  static const DynamicsCurve linear = DynamicsCurve(
    points: [Offset(0.0, 0.0), Offset(1.0, 1.0)],
  );

  /// Evaluates piecewise-linear interpolation with boundary clamping.
  double evaluate(double x) {
    if (points.isEmpty) return 0.0;
    if (points.length == 1) return points.first.dy;
    final sorted = List<Offset>.from(points)
      ..sort((a, b) => a.dx.compareTo(b.dx));
    if (x <= sorted.first.dx) return sorted.first.dy;
    if (x >= sorted.last.dx) return sorted.last.dy;
    for (int i = 0; i < sorted.length - 1; i++) {
      final a = sorted[i];
      final b = sorted[i + 1];
      if (x >= a.dx && x <= b.dx) {
        final span = b.dx - a.dx;
        if (span.abs() < 1e-6) return b.dy;
        final t = (x - a.dx) / span;
        return a.dy + (b.dy - a.dy) * t;
      }
    }
    return sorted.last.dy;
  }

  List<List<double>> toJson() => [
    for (final p in points) [p.dx, p.dy],
  ];

  factory DynamicsCurve.fromJson(dynamic raw) {
    if (raw is! List) return linear;
    final parsed = <Offset>[];
    for (final entry in raw) {
      if (entry is List && entry.length >= 2) {
        final x = (entry[0] as num?)?.toDouble();
        final y = (entry[1] as num?)?.toDouble();
        if (x != null && y != null && x.isFinite && y.isFinite) {
          parsed.add(Offset(x, y));
        }
      }
    }
    return parsed.isEmpty ? linear : DynamicsCurve(points: parsed);
  }
}

/// The MyPaint settings and dynamics curves understood by Varian.
class MyPaintBrushConfig {
  final Map<MyPaintSetting, double> baseValues;
  final Map<MyPaintSetting, Map<MyPaintInput, DynamicsCurve>> inputs;
  final bool useFix15Math;
  final int tileSize;
  final String notes;
  final String group;

  const MyPaintBrushConfig({
    this.baseValues = const {},
    this.inputs = const {},
    this.useFix15Math = false,
    this.tileSize = 64,
    this.notes = '',
    this.group = 'General',
  });

  double valueOf(MyPaintSetting setting) =>
      baseValues[setting] ?? setting.defaultValue;

  Map<MyPaintInput, DynamicsCurve> curvesFor(MyPaintSetting setting) =>
      inputs[setting] ?? const {};

  MyPaintBrushConfig withBaseValue(MyPaintSetting setting, double value) {
    final next = Map<MyPaintSetting, double>.from(baseValues);
    next[setting] = value.clamp(setting.min, setting.max).toDouble();
    return copyWith(baseValues: next);
  }

  MyPaintBrushConfig withCurve(
    MyPaintSetting setting,
    MyPaintInput input,
    DynamicsCurve? curve,
  ) {
    final next = <MyPaintSetting, Map<MyPaintInput, DynamicsCurve>>{};
    for (final entry in inputs.entries) {
      next[entry.key] = Map<MyPaintInput, DynamicsCurve>.from(entry.value);
    }
    final inner = next.putIfAbsent(setting, () => {});
    if (curve == null) {
      inner.remove(input);
      if (inner.isEmpty) next.remove(setting);
    } else {
      inner[input] = curve;
    }
    return copyWith(inputs: next);
  }

  MyPaintBrushConfig copyWith({
    Map<MyPaintSetting, double>? baseValues,
    Map<MyPaintSetting, Map<MyPaintInput, DynamicsCurve>>? inputs,
    bool? useFix15Math,
    int? tileSize,
    String? notes,
    String? group,
  }) => MyPaintBrushConfig(
    baseValues: baseValues ?? this.baseValues,
    inputs: inputs ?? this.inputs,
    useFix15Math: useFix15Math ?? this.useFix15Math,
    tileSize: tileSize ?? this.tileSize,
    notes: notes ?? this.notes,
    group: group ?? this.group,
  );

  /// Exports the supported settings using the MyPaint v3 JSON structure.
  Map<String, dynamic> toMybJson({String description = ''}) {
    final settingsMap = <String, dynamic>{};
    for (final setting in MyPaintSetting.values) {
      final base = valueOf(setting);
      final curveMap = inputs[setting];
      if (base != setting.defaultValue ||
          (curveMap != null && curveMap.isNotEmpty)) {
        final inputJson = <String, dynamic>{};
        if (curveMap != null) {
          for (final entry in curveMap.entries) {
            inputJson[entry.key.wireName] = entry.value.toJson();
          }
        }
        settingsMap[setting.wireName] = {
          'base_value': base,
          'inputs': inputJson,
        };
      }
    }
    return {
      'version': 3,
      'description': description,
      'notes': notes,
      'group': group,
      'settings': settingsMap,
      'hokusai_fix15': useFix15Math,
      'tile_size': tileSize,
    };
  }

  factory MyPaintBrushConfig.fromMybJson(Map<String, dynamic> json) {
    final baseValues = <MyPaintSetting, double>{};
    final inputs = <MyPaintSetting, Map<MyPaintInput, DynamicsCurve>>{};
    final settingsRaw = json['settings'];
    if (settingsRaw is Map) {
      for (final entry in settingsRaw.entries) {
        final setting = MyPaintSetting.fromWireName(entry.key.toString());
        if (setting == null || entry.value is! Map) continue;
        final settingBody = entry.value as Map;
        final baseRaw = settingBody['base_value'];
        if (baseRaw is num && baseRaw.isFinite) {
          baseValues[setting] = baseRaw
              .toDouble()
              .clamp(setting.min, setting.max)
              .toDouble();
        }
        final inputsRaw = settingBody['inputs'];
        if (inputsRaw is Map && inputsRaw.isNotEmpty) {
          final parsedInputs = <MyPaintInput, DynamicsCurve>{};
          for (final inEntry in inputsRaw.entries) {
            final input = MyPaintInput.fromWireName(inEntry.key.toString());
            if (input == null) continue;
            parsedInputs[input] = DynamicsCurve.fromJson(inEntry.value);
          }
          if (parsedInputs.isNotEmpty) inputs[setting] = parsedInputs;
        }
      }
    }
    return MyPaintBrushConfig(
      baseValues: baseValues,
      inputs: inputs,
      useFix15Math: json['hokusai_fix15'] as bool? ?? false,
      tileSize: (json['tile_size'] as num?)?.toInt().clamp(16, 256) ?? 64,
      notes: json['notes'] as String? ?? '',
      group: json['group'] as String? ?? 'General',
    );
  }
}

/// 38 procedural paper tooth / grain textures modeled after CapyCanvas.
enum CapyPaperTexture {
  none('None'),
  coldPress('Cold Press'),
  hotPress('Hot Press'),
  roughWatercolor('Rough Watercolor'),
  cottonRag('Cotton Rag'),
  torchon('Torchon'),
  canvasLinen('Canvas Linen'),
  fineCanvas('Fine Canvas'),
  heavyCanvas('Heavy Canvas'),
  charcoalPaper('Charcoal Paper'),
  pastelLaid('Pastel Laid'),
  newsprint('Newsprint'),
  kraft('Kraft Paper'),
  vellum('Vellum'),
  bristolSmooth('Bristol Smooth'),
  bristolVellum('Bristol Vellum'),
  markerPaper('Marker Paper'),
  mangaKent('Manga Kent'),
  tonePaper('Tone Paper'),
  woodGrain('Wood Grain'),
  stone('Stone'),
  plaster('Plaster'),
  concrete('Concrete'),
  stucco('Stucco'),
  stipple('Stipple'),
  crossHatch('Cross Hatch'),
  linenWeave('Linen Weave'),
  burlap('Burlap'),
  felt('Felt'),
  suede('Suede'),
  sandpaper('Sandpaper'),
  speckled('Speckled'),
  fibrous('Fibrous'),
  japaneseWashi('Japanese Washi'),
  ricePaper('Rice Paper'),
  bamboo('Bamboo'),
  parchment('Parchment'),
  agedScroll('Aged Scroll'),
  blueprintGrid('Blueprint Grain');

  final String label;

  const CapyPaperTexture(this.label);

  static CapyPaperTexture byName(String? raw) {
    if (raw == null) return CapyPaperTexture.none;
    return values.firstWhere((v) => v.name == raw, orElse: () => none);
  }
}

/// Varian's settings for Saier-inspired brushes.
class SaierBrushConfig {
  final bool documentSpaceLock;
  final double roundness;
  final double angle;
  final bool followDirection;
  final double scatter;
  final double positionJitter;
  final double sizeJitter;
  final double opacityJitter;
  final double dualColorMix;
  final Color secondaryColor;
  final CapyPaperTexture paperTexture;
  final double paperTextureStrength;
  final bool lockAlpha;
  final bool clippingMask;
  final bool luminanceMask;
  final String? customTipBase64;
  final String? customTipAssetId;
  final String? paperTextureAssetId;
  final List<SaierBrushBitmapAsset> tipAssets;
  final List<SaierBrushBitmapAsset> textureAssets;
  final double speedWidthInfluence;
  final double startTaper;
  final double endTaper;
  final bool recordSemanticStroke;

  const SaierBrushConfig({
    this.documentSpaceLock = true,
    this.roundness = 1.0,
    this.angle = 0.0,
    this.followDirection = false,
    this.scatter = 0.0,
    this.positionJitter = 0.0,
    this.sizeJitter = 0.0,
    this.opacityJitter = 0.0,
    this.dualColorMix = 0.0,
    this.secondaryColor = const Color(0xFF2563EB),
    this.paperTexture = CapyPaperTexture.none,
    this.paperTextureStrength = 0.0,
    this.lockAlpha = false,
    this.clippingMask = false,
    this.luminanceMask = false,
    this.customTipBase64,
    this.customTipAssetId,
    this.paperTextureAssetId,
    this.tipAssets = const [],
    this.textureAssets = const [],
    this.speedWidthInfluence = 0.0,
    this.startTaper = 0.0,
    this.endTaper = 0.0,
    this.recordSemanticStroke = true,
  });

  SaierBrushConfig copyWith({
    bool? documentSpaceLock,
    double? roundness,
    double? angle,
    bool? followDirection,
    double? scatter,
    double? positionJitter,
    double? sizeJitter,
    double? opacityJitter,
    double? dualColorMix,
    Color? secondaryColor,
    CapyPaperTexture? paperTexture,
    double? paperTextureStrength,
    bool? lockAlpha,
    bool? clippingMask,
    bool? luminanceMask,
    String? customTipBase64,
    String? customTipAssetId,
    String? paperTextureAssetId,
    List<SaierBrushBitmapAsset>? tipAssets,
    List<SaierBrushBitmapAsset>? textureAssets,
    double? speedWidthInfluence,
    double? startTaper,
    double? endTaper,
    bool? recordSemanticStroke,
  }) => SaierBrushConfig(
    documentSpaceLock: documentSpaceLock ?? this.documentSpaceLock,
    roundness: roundness ?? this.roundness,
    angle: angle ?? this.angle,
    followDirection: followDirection ?? this.followDirection,
    scatter: scatter ?? this.scatter,
    positionJitter: positionJitter ?? this.positionJitter,
    sizeJitter: sizeJitter ?? this.sizeJitter,
    opacityJitter: opacityJitter ?? this.opacityJitter,
    dualColorMix: dualColorMix ?? this.dualColorMix,
    secondaryColor: secondaryColor ?? this.secondaryColor,
    paperTexture: paperTexture ?? this.paperTexture,
    paperTextureStrength: paperTextureStrength ?? this.paperTextureStrength,
    lockAlpha: lockAlpha ?? this.lockAlpha,
    clippingMask: clippingMask ?? this.clippingMask,
    luminanceMask: luminanceMask ?? this.luminanceMask,
    customTipBase64: customTipBase64 ?? this.customTipBase64,
    customTipAssetId: customTipAssetId ?? this.customTipAssetId,
    paperTextureAssetId: paperTextureAssetId ?? this.paperTextureAssetId,
    tipAssets: tipAssets ?? this.tipAssets,
    textureAssets: textureAssets ?? this.textureAssets,
    speedWidthInfluence: speedWidthInfluence ?? this.speedWidthInfluence,
    startTaper: startTaper ?? this.startTaper,
    endTaper: endTaper ?? this.endTaper,
    recordSemanticStroke: recordSemanticStroke ?? this.recordSemanticStroke,
  );

  Map<String, dynamic> toJson() => {
    'format': 'saier-brush-package',
    'version': 1,
    'documentSpaceLock': documentSpaceLock,
    'roundness': roundness,
    'angle': angle,
    'followDirection': followDirection,
    'scatter': scatter,
    'positionJitter': positionJitter,
    'sizeJitter': sizeJitter,
    'opacityJitter': opacityJitter,
    'dualColorMix': dualColorMix,
    'secondaryColor': secondaryColor.toARGB32(),
    'paperTexture': paperTexture.name,
    'paperTextureStrength': paperTextureStrength,
    'lockAlpha': lockAlpha,
    'clippingMask': clippingMask,
    'luminanceMask': luminanceMask,
    if (customTipBase64 != null) 'customTipBase64': customTipBase64,
    if (customTipAssetId != null) 'customTipAssetId': customTipAssetId,
    if (paperTextureAssetId != null) 'paperTextureAssetId': paperTextureAssetId,
    if (tipAssets.isNotEmpty)
      'tipAssets': tipAssets.map((asset) => asset.toJson()).toList(),
    if (textureAssets.isNotEmpty)
      'textureAssets': textureAssets.map((asset) => asset.toJson()).toList(),
    'speedWidthInfluence': speedWidthInfluence,
    'startTaper': startTaper,
    'endTaper': endTaper,
    'recordSemanticStroke': recordSemanticStroke,
  };

  factory SaierBrushConfig.fromJson(Map<String, dynamic> json) {
    List<SaierBrushBitmapAsset> parseAssets(Object? value, String kind) {
      if (value is! List) return const [];
      return value
          .whereType<Map>()
          .map(
            (raw) => SaierBrushBitmapAsset.fromJson(
              Map<String, dynamic>.from(raw),
              expectedKind: kind,
            ),
          )
          .toList(growable: false);
    }

    return SaierBrushConfig(
      documentSpaceLock: json['documentSpaceLock'] as bool? ?? true,
      roundness: ((json['roundness'] as num?)?.toDouble() ?? 1.0).clamp(
        0.1,
        1.0,
      ),
      angle: (json['angle'] as num?)?.toDouble() ?? 0.0,
      followDirection: json['followDirection'] as bool? ?? false,
      scatter: ((json['scatter'] as num?)?.toDouble() ?? 0.0).clamp(0.0, 2.0),
      positionJitter: ((json['positionJitter'] as num?)?.toDouble() ?? 0.0)
          .clamp(0.0, 2.0),
      sizeJitter: ((json['sizeJitter'] as num?)?.toDouble() ?? 0.0).clamp(
        0.0,
        1.0,
      ),
      opacityJitter: ((json['opacityJitter'] as num?)?.toDouble() ?? 0.0).clamp(
        0.0,
        1.0,
      ),
      dualColorMix: ((json['dualColorMix'] as num?)?.toDouble() ?? 0.0).clamp(
        0.0,
        1.0,
      ),
      secondaryColor: Color(
        (json['secondaryColor'] as num?)?.toInt() ?? 0xFF2563EB,
      ),
      paperTexture: CapyPaperTexture.byName(json['paperTexture'] as String?),
      paperTextureStrength:
          ((json['paperTextureStrength'] as num?)?.toDouble() ?? 0.0).clamp(
            0.0,
            1.0,
          ),
      lockAlpha: json['lockAlpha'] as bool? ?? false,
      clippingMask: json['clippingMask'] as bool? ?? false,
      luminanceMask: json['luminanceMask'] as bool? ?? false,
      customTipBase64: json['customTipBase64'] as String?,
      customTipAssetId: json['customTipAssetId'] as String?,
      paperTextureAssetId: json['paperTextureAssetId'] as String?,
      tipAssets: parseAssets(json['tipAssets'], 'tip'),
      textureAssets: parseAssets(json['textureAssets'], 'paper'),
      speedWidthInfluence:
          ((json['speedWidthInfluence'] as num?)?.toDouble() ?? 0.0).clamp(
            -1.0,
            1.0,
          ),
      startTaper: ((json['startTaper'] as num?)?.toDouble() ?? 0.0).clamp(
        0.0,
        0.45,
      ),
      endTaper: ((json['endTaper'] as num?)?.toDouble() ?? 0.0).clamp(
        0.0,
        0.45,
      ),
      recordSemanticStroke: json['recordSemanticStroke'] as bool? ?? true,
    );
  }
}

/// Portable grayscale bitmap used by the Saier brush package format.
///
/// Assets are capped at 512×512 and 32 per kind to keep project files bounded.
class SaierBrushBitmapAsset {
  final String id;
  final String name;
  final String kind;
  final int width;
  final int height;
  final String sha256;
  final String encoding;
  final String data;

  const SaierBrushBitmapAsset({
    required this.id,
    required this.name,
    required this.kind,
    required this.width,
    required this.height,
    required this.sha256,
    required this.encoding,
    required this.data,
  });

  factory SaierBrushBitmapAsset.fromJson(
    Map<String, dynamic> json, {
    required String expectedKind,
  }) {
    final id = json['id'];
    final name = json['name'];
    final kind = json['kind'];
    final width = json['width'];
    final height = json['height'];
    final checksum = json['sha256'];
    final encoding = json['encoding'];
    final data = json['data'];
    if (id is! String ||
        id.trim().isEmpty ||
        name is! String ||
        name.trim().isEmpty ||
        kind != expectedKind ||
        width is! int ||
        height is! int ||
        width < 1 ||
        height < 1 ||
        width > 512 ||
        height > 512 ||
        checksum is! String ||
        checksum.isEmpty ||
        (encoding != 'raw-gray8-base64' && encoding != 'png-base64') ||
        data is! String ||
        data.isEmpty) {
      throw const FormatException('Invalid Saier grayscale bitmap asset.');
    }
    final encodedBytes = base64Decode(data);
    if (encoding == 'raw-gray8-base64' &&
        encodedBytes.length != width * height) {
      throw const FormatException(
        'Saier bitmap asset dimensions do not match the raw grayscale data.',
      );
    }
    if (encoding == 'png-base64') {
      final decoded = image.decodeImage(encodedBytes);
      if (decoded == null ||
          decoded.width != width ||
          decoded.height != height) {
        throw const FormatException(
          'Saier bitmap asset dimensions do not match the PNG data.',
        );
      }
    }
    return SaierBrushBitmapAsset(
      id: id,
      name: name,
      kind: kind as String,
      width: width,
      height: height,
      sha256: checksum,
      encoding: encoding as String,
      data: data,
    );
  }

  List<int> get alpha {
    final bytes = base64Decode(data);
    if (encoding == 'raw-gray8-base64') return bytes;
    final decoded = image.decodeImage(bytes);
    if (decoded == null || decoded.width != width || decoded.height != height) {
      throw const FormatException('Saier PNG asset could not be decoded.');
    }
    return [
      for (int y = 0; y < height; y++)
        for (int x = 0; x < width; x++)
          _bitmapPixelCoverage(decoded.getPixel(x, y)),
    ];
  }

  static int _bitmapPixelCoverage(image.Pixel pixel) {
    final luminance =
        pixel.r.toDouble() * 0.2126 +
        pixel.g.toDouble() * 0.7152 +
        pixel.b.toDouble() * 0.0722;
    return (luminance * pixel.a.toDouble() / 255.0).round().clamp(0, 255);
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'kind': kind,
    'width': width,
    'height': height,
    'sha256': sha256,
    'encoding': encoding,
    'data': data,
  };
}

/// CapyCanvas (`capyatelier/capycanvas`) contact, taper, wet & oil config.
class CapyCanvasBrushConfig {
  final CapyPaperTexture paperTexture;
  final SaierBrushBitmapAsset? textureAsset;
  final double textureScale;
  final double textureDepth;
  final double taperStartLength;
  final double taperEndLength;
  final double taperTipScale;
  final double taperOpacity;
  final bool taperPressureFree;
  final double contactSpacing;
  final double ellipseAxisRatio;
  final double wetness;
  final double bleed;
  final double edgeDarkening;
  final double pigmentLift;
  final double paintLoad;
  final double colorPickup;
  final bool spectralMix;
  final double impastoDepth;
  final double smudgeStrength;
  final bool gapCloseFill;
  final double tiltShading;

  const CapyCanvasBrushConfig({
    this.paperTexture = CapyPaperTexture.coldPress,
    this.textureAsset,
    this.textureScale = 1.0,
    this.textureDepth = 0.0,
    this.taperStartLength = 0.12,
    this.taperEndLength = 0.18,
    this.taperTipScale = 0.15,
    this.taperOpacity = 0.3,
    this.taperPressureFree = false,
    this.contactSpacing = 0.18,
    this.ellipseAxisRatio = 1.0,
    this.wetness = 0.0,
    this.bleed = 0.0,
    this.edgeDarkening = 0.0,
    this.pigmentLift = 0.0,
    this.paintLoad = 0.0,
    this.colorPickup = 0.0,
    this.spectralMix = false,
    this.impastoDepth = 0.0,
    this.smudgeStrength = 0.0,
    this.gapCloseFill = false,
    this.tiltShading = 0.0,
  });

  CapyCanvasBrushConfig copyWith({
    CapyPaperTexture? paperTexture,
    SaierBrushBitmapAsset? textureAsset,
    bool clearTextureAsset = false,
    double? textureScale,
    double? textureDepth,
    double? taperStartLength,
    double? taperEndLength,
    double? taperTipScale,
    double? taperOpacity,
    bool? taperPressureFree,
    double? contactSpacing,
    double? ellipseAxisRatio,
    double? wetness,
    double? bleed,
    double? edgeDarkening,
    double? pigmentLift,
    double? paintLoad,
    double? colorPickup,
    bool? spectralMix,
    double? impastoDepth,
    double? smudgeStrength,
    bool? gapCloseFill,
    double? tiltShading,
  }) => CapyCanvasBrushConfig(
    paperTexture: paperTexture ?? this.paperTexture,
    textureAsset: clearTextureAsset
        ? null
        : (textureAsset ?? this.textureAsset),
    textureScale: textureScale ?? this.textureScale,
    textureDepth: textureDepth ?? this.textureDepth,
    taperStartLength: taperStartLength ?? this.taperStartLength,
    taperEndLength: taperEndLength ?? this.taperEndLength,
    taperTipScale: taperTipScale ?? this.taperTipScale,
    taperOpacity: taperOpacity ?? this.taperOpacity,
    taperPressureFree: taperPressureFree ?? this.taperPressureFree,
    contactSpacing: contactSpacing ?? this.contactSpacing,
    ellipseAxisRatio: ellipseAxisRatio ?? this.ellipseAxisRatio,
    wetness: wetness ?? this.wetness,
    bleed: bleed ?? this.bleed,
    edgeDarkening: edgeDarkening ?? this.edgeDarkening,
    pigmentLift: pigmentLift ?? this.pigmentLift,
    paintLoad: paintLoad ?? this.paintLoad,
    colorPickup: colorPickup ?? this.colorPickup,
    spectralMix: spectralMix ?? this.spectralMix,
    impastoDepth: impastoDepth ?? this.impastoDepth,
    smudgeStrength: smudgeStrength ?? this.smudgeStrength,
    gapCloseFill: gapCloseFill ?? this.gapCloseFill,
    tiltShading: tiltShading ?? this.tiltShading,
  );

  Map<String, dynamic> toJson() => {
    'paperTexture': paperTexture.name,
    if (textureAsset != null) 'textureAsset': textureAsset!.toJson(),
    'textureScale': textureScale,
    'textureDepth': textureDepth,
    'taperStartLength': taperStartLength,
    'taperEndLength': taperEndLength,
    'taperTipScale': taperTipScale,
    'taperOpacity': taperOpacity,
    'taperPressureFree': taperPressureFree,
    'contactSpacing': contactSpacing,
    'ellipseAxisRatio': ellipseAxisRatio,
    'wetness': wetness,
    'bleed': bleed,
    'edgeDarkening': edgeDarkening,
    'pigmentLift': pigmentLift,
    'paintLoad': paintLoad,
    'colorPickup': colorPickup,
    'spectralMix': spectralMix,
    'impastoDepth': impastoDepth,
    'smudgeStrength': smudgeStrength,
    'gapCloseFill': gapCloseFill,
    'tiltShading': tiltShading,
  };

  factory CapyCanvasBrushConfig.fromJson(
    Map<String, dynamic> json,
  ) => CapyCanvasBrushConfig(
    paperTexture: CapyPaperTexture.byName(json['paperTexture'] as String?),
    textureAsset: json['textureAsset'] is Map
        ? SaierBrushBitmapAsset.fromJson(
            Map<String, dynamic>.from(json['textureAsset'] as Map),
            expectedKind: 'paper',
          )
        : null,
    textureScale: ((json['textureScale'] as num?)?.toDouble() ?? 1.0).clamp(
      0.25,
      4.0,
    ),
    textureDepth: ((json['textureDepth'] as num?)?.toDouble() ?? 0.0).clamp(
      0.0,
      1.0,
    ),
    taperStartLength: ((json['taperStartLength'] as num?)?.toDouble() ?? 0.12)
        .clamp(0.0, 0.45),
    taperEndLength: ((json['taperEndLength'] as num?)?.toDouble() ?? 0.18)
        .clamp(0.0, 0.45),
    taperTipScale: ((json['taperTipScale'] as num?)?.toDouble() ?? 0.15).clamp(
      0.02,
      1.0,
    ),
    taperOpacity: ((json['taperOpacity'] as num?)?.toDouble() ?? 0.3).clamp(
      0.0,
      1.0,
    ),
    taperPressureFree: json['taperPressureFree'] as bool? ?? false,
    contactSpacing: ((json['contactSpacing'] as num?)?.toDouble() ?? 0.18)
        .clamp(0.04, 1.5),
    ellipseAxisRatio: ((json['ellipseAxisRatio'] as num?)?.toDouble() ?? 1.0)
        .clamp(0.15, 1.0),
    wetness: ((json['wetness'] as num?)?.toDouble() ?? 0.0).clamp(0.0, 1.0),
    bleed: ((json['bleed'] as num?)?.toDouble() ?? 0.0).clamp(0.0, 1.0),
    edgeDarkening: ((json['edgeDarkening'] as num?)?.toDouble() ?? 0.0).clamp(
      0.0,
      1.0,
    ),
    pigmentLift: ((json['pigmentLift'] as num?)?.toDouble() ?? 0.0).clamp(
      0.0,
      1.0,
    ),
    paintLoad: ((json['paintLoad'] as num?)?.toDouble() ?? 0.0).clamp(0.0, 1.0),
    colorPickup: ((json['colorPickup'] as num?)?.toDouble() ?? 0.0).clamp(
      0.0,
      1.0,
    ),
    spectralMix: json['spectralMix'] as bool? ?? false,
    impastoDepth: ((json['impastoDepth'] as num?)?.toDouble() ?? 0.0).clamp(
      0.0,
      1.0,
    ),
    smudgeStrength: ((json['smudgeStrength'] as num?)?.toDouble() ?? 0.0).clamp(
      0.0,
      1.0,
    ),
    gapCloseFill: json['gapCloseFill'] as bool? ?? false,
    tiltShading: ((json['tiltShading'] as num?)?.toDouble() ?? 0.0).clamp(
      0.0,
      1.0,
    ),
  );
}

enum P5TipType {
  defaultTip('default'),
  spray('spray'),
  marker('marker'),
  custom('custom'),
  image('image');

  final String wireName;

  const P5TipType(this.wireName);

  static P5TipType byName(String? raw) => values.firstWhere(
    (v) => v.wireName == raw || v.name == raw,
    orElse: () => defaultTip,
  );
}

enum P5BrushArchetype {
  h2('2H'),
  hb('HB'),
  b2('2B'),
  cpencil('cpencil'),
  pen('pen'),
  rotring('rotring'),
  spray('spray'),
  marker('marker'),
  pastel('pastel'),
  crayon('crayon'),
  // Kept for older presets authored against earlier p5.brush releases.
  marker2('marker2'),
  charcoal('charcoal'),
  hatchBrush('hatch_brush');

  final String wireName;

  const P5BrushArchetype(this.wireName);

  static P5BrushArchetype byName(String? raw) => values.firstWhere(
    (v) => v.wireName == raw || v.name == raw,
    orElse: () => hb,
  );
}

enum P5VectorFieldType {
  none('none', 'None'),
  hand('hand', 'Hand'),
  curved('curved', 'Curved'),
  zigzag('zigzag', 'Zigzag'),
  waves('waves', 'Waves'),
  seabed('seabed', 'Seabed'),
  spiral('spiral', 'Spiral'),
  columns('columns', 'Columns'),
  // Retained for compatibility with presets created by the earlier port.
  truncated('truncated', 'Truncated');

  final String wireName;
  final String label;

  const P5VectorFieldType(this.wireName, this.label);

  static P5VectorFieldType byName(String? raw) => values.firstWhere(
    (v) => v.wireName == raw || v.name == raw,
    orElse: () => none,
  );
}

/// Varian's settings for p5.brush-inspired brushes.
class P5BrushConfig {
  final P5BrushArchetype archetype;
  final P5TipType tipType;
  final SaierBrushBitmapAsset? tipAsset;
  final double weight;
  final double vibration;
  final double definition;
  final double quality;
  final double opacity;
  final double spacing;
  final bool blend;
  final bool markerTip;
  final double nibAngle;
  final double nibThickness;
  final double noise;
  final String pressureMode; // 'standard', 'gaussian', 'custom'
  final double pressureCurveStart;
  final double pressureCurveMiddle;
  final double pressureCurveEnd;
  final String rotateMode; // 'natural', 'none', 'random'
  final double splineTightness;
  final P5VectorFieldType fieldType;
  final double fieldStrength;
  final double fieldScale;
  final bool fillEnabled;
  final bool washOnly;
  final bool massEnabled;
  final String massStyle; // 'arcs' or 'scribble'
  final double massPrecision;
  final double massStrength;
  final double massGradient;
  final bool massOutline;
  final double fillBleedStrength;
  final String fillBleedDirection; // 'out', 'in'
  final double fillSoftness;
  final double fillTexture;
  final double fillBorder;
  final double fillScatter;
  final bool hatchEnabled;
  final double hatchDistance;
  final double hatchAngle;
  final double hatchRand;
  final bool hatchContinuous;
  final double hatchGradient;
  final bool hatchCross;

  const P5BrushConfig({
    this.archetype = P5BrushArchetype.hb,
    this.tipType = P5TipType.defaultTip,
    this.tipAsset,
    this.weight = 1.0,
    this.vibration = 0.8,
    this.definition = 0.72,
    this.quality = 8.0,
    this.opacity = 180.0,
    this.spacing = 0.35,
    this.blend = true,
    this.markerTip = true,
    this.nibAngle = 30.0,
    this.nibThickness = 0.32,
    this.noise = 0.3,
    this.pressureMode = 'standard',
    this.pressureCurveStart = 0.15,
    this.pressureCurveMiddle = 1.0,
    this.pressureCurveEnd = 0.25,
    this.rotateMode = 'natural',
    this.splineTightness = 0.45,
    this.fieldType = P5VectorFieldType.none,
    this.fieldStrength = 0.45,
    this.fieldScale = 1.0,
    this.fillEnabled = false,
    this.washOnly = false,
    this.massEnabled = false,
    this.massStyle = 'arcs',
    this.massPrecision = 0.72,
    this.massStrength = 0.55,
    this.massGradient = 0.0,
    this.massOutline = false,
    this.fillBleedStrength = 0.28,
    this.fillBleedDirection = 'out',
    this.fillSoftness = 0.4,
    this.fillTexture = 0.45,
    this.fillBorder = 0.35,
    this.fillScatter = 0.25,
    this.hatchEnabled = false,
    this.hatchDistance = 6.0,
    this.hatchAngle = 45.0,
    this.hatchRand = 0.25,
    this.hatchContinuous = false,
    this.hatchGradient = 0.0,
    this.hatchCross = false,
  });

  P5BrushConfig copyWith({
    P5BrushArchetype? archetype,
    P5TipType? tipType,
    SaierBrushBitmapAsset? tipAsset,
    bool clearTipAsset = false,
    double? weight,
    double? vibration,
    double? definition,
    double? quality,
    double? opacity,
    double? spacing,
    bool? blend,
    bool? markerTip,
    double? nibAngle,
    double? nibThickness,
    double? noise,
    String? pressureMode,
    double? pressureCurveStart,
    double? pressureCurveMiddle,
    double? pressureCurveEnd,
    String? rotateMode,
    double? splineTightness,
    P5VectorFieldType? fieldType,
    double? fieldStrength,
    double? fieldScale,
    bool? fillEnabled,
    bool? washOnly,
    bool? massEnabled,
    String? massStyle,
    double? massPrecision,
    double? massStrength,
    double? massGradient,
    bool? massOutline,
    double? fillBleedStrength,
    String? fillBleedDirection,
    double? fillSoftness,
    double? fillTexture,
    double? fillBorder,
    double? fillScatter,
    bool? hatchEnabled,
    double? hatchDistance,
    double? hatchAngle,
    double? hatchRand,
    bool? hatchContinuous,
    double? hatchGradient,
    bool? hatchCross,
  }) => P5BrushConfig(
    archetype: archetype ?? this.archetype,
    tipType: tipType ?? this.tipType,
    tipAsset: clearTipAsset ? null : (tipAsset ?? this.tipAsset),
    weight: weight ?? this.weight,
    vibration: vibration ?? this.vibration,
    definition: definition ?? this.definition,
    quality: quality ?? this.quality,
    opacity: opacity ?? this.opacity,
    spacing: spacing ?? this.spacing,
    blend: blend ?? this.blend,
    markerTip: markerTip ?? this.markerTip,
    nibAngle: nibAngle ?? this.nibAngle,
    nibThickness: nibThickness ?? this.nibThickness,
    noise: noise ?? this.noise,
    pressureMode: pressureMode ?? this.pressureMode,
    pressureCurveStart: pressureCurveStart ?? this.pressureCurveStart,
    pressureCurveMiddle: pressureCurveMiddle ?? this.pressureCurveMiddle,
    pressureCurveEnd: pressureCurveEnd ?? this.pressureCurveEnd,
    rotateMode: rotateMode ?? this.rotateMode,
    splineTightness: splineTightness ?? this.splineTightness,
    fieldType: fieldType ?? this.fieldType,
    fieldStrength: fieldStrength ?? this.fieldStrength,
    fieldScale: fieldScale ?? this.fieldScale,
    fillEnabled: fillEnabled ?? this.fillEnabled,
    washOnly: washOnly ?? this.washOnly,
    massEnabled: massEnabled ?? this.massEnabled,
    massStyle: massStyle ?? this.massStyle,
    massPrecision: massPrecision ?? this.massPrecision,
    massStrength: massStrength ?? this.massStrength,
    massGradient: massGradient ?? this.massGradient,
    massOutline: massOutline ?? this.massOutline,
    fillBleedStrength: fillBleedStrength ?? this.fillBleedStrength,
    fillBleedDirection: fillBleedDirection ?? this.fillBleedDirection,
    fillSoftness: fillSoftness ?? this.fillSoftness,
    fillTexture: fillTexture ?? this.fillTexture,
    fillBorder: fillBorder ?? this.fillBorder,
    fillScatter: fillScatter ?? this.fillScatter,
    hatchEnabled: hatchEnabled ?? this.hatchEnabled,
    hatchDistance: hatchDistance ?? this.hatchDistance,
    hatchAngle: hatchAngle ?? this.hatchAngle,
    hatchRand: hatchRand ?? this.hatchRand,
    hatchContinuous: hatchContinuous ?? this.hatchContinuous,
    hatchGradient: hatchGradient ?? this.hatchGradient,
    hatchCross: hatchCross ?? this.hatchCross,
  );

  /// Shorthand matching upstream `p5.brush`'s `brush.wiggle(intensity)`:
  /// enables the `hand` vector flow field scaled to `[0, 10]`.
  P5BrushConfig wiggle(double intensity) {
    final clamped = intensity.clamp(0.0, 10.0);
    return copyWith(
      fieldType: clamped <= 0.001
          ? P5VectorFieldType.none
          : P5VectorFieldType.hand,
      fieldStrength: (clamped / 10.0).clamp(0.0, 1.0),
    );
  }

  P5BrushConfig withArchetypePreset(P5BrushArchetype value) {
    final profile = switch (value) {
      P5BrushArchetype.h2 => (
        weight: 0.7,
        vibration: 0.2,
        definition: 0.93,
        quality: 13.0,
        opacity: 145.0,
        spacing: 0.22,
        tip: P5TipType.defaultTip,
      ),
      P5BrushArchetype.hb => (
        weight: 1.0,
        vibration: 0.95,
        definition: 0.62,
        quality: 10.0,
        opacity: 190.0,
        spacing: 0.28,
        tip: P5TipType.defaultTip,
      ),
      P5BrushArchetype.b2 => (
        weight: 1.55,
        vibration: 1.3,
        definition: 0.54,
        quality: 9.0,
        opacity: 220.0,
        spacing: 0.25,
        tip: P5TipType.defaultTip,
      ),
      P5BrushArchetype.cpencil => (
        weight: 0.9,
        vibration: 1.7,
        definition: 0.38,
        quality: 12.0,
        opacity: 155.0,
        spacing: 0.2,
        tip: P5TipType.defaultTip,
      ),
      P5BrushArchetype.pen => (
        weight: 1.0,
        vibration: 0.15,
        definition: 0.98,
        quality: 8.0,
        opacity: 235.0,
        spacing: 0.12,
        tip: P5TipType.defaultTip,
      ),
      P5BrushArchetype.rotring => (
        weight: 1.1,
        vibration: 0.05,
        definition: 1.0,
        quality: 10.0,
        opacity: 225.0,
        spacing: 0.1,
        tip: P5TipType.defaultTip,
      ),
      P5BrushArchetype.spray => (
        weight: 2.5,
        vibration: 3.5,
        definition: 0.35,
        quality: 14.0,
        opacity: 130.0,
        spacing: 0.24,
        tip: P5TipType.spray,
      ),
      P5BrushArchetype.marker => (
        weight: 3.0,
        vibration: 0.25,
        definition: 0.85,
        quality: 8.0,
        opacity: 125.0,
        spacing: 0.16,
        tip: P5TipType.marker,
      ),
      P5BrushArchetype.pastel => (
        weight: 2.15,
        vibration: 1.8,
        definition: 0.43,
        quality: 12.0,
        opacity: 162.0,
        spacing: 0.2,
        tip: P5TipType.defaultTip,
      ),
      P5BrushArchetype.crayon => (
        weight: 1.9,
        vibration: 2.4,
        definition: 0.36,
        quality: 13.0,
        opacity: 158.0,
        spacing: 0.22,
        tip: P5TipType.defaultTip,
      ),
      P5BrushArchetype.marker2 => (
        weight: 3.3,
        vibration: 0.35,
        definition: 0.9,
        quality: 9.0,
        opacity: 150.0,
        spacing: 0.14,
        tip: P5TipType.marker,
      ),
      P5BrushArchetype.charcoal => (
        weight: 2.2,
        vibration: 2.4,
        definition: 0.45,
        quality: 12.0,
        opacity: 155.0,
        spacing: 0.22,
        tip: P5TipType.defaultTip,
      ),
      P5BrushArchetype.hatchBrush => (
        weight: 0.9,
        vibration: 0.55,
        definition: 0.78,
        quality: 8.0,
        opacity: 195.0,
        spacing: 0.2,
        tip: P5TipType.defaultTip,
      ),
    };
    return copyWith(
      archetype: value,
      tipType: profile.tip,
      clearTipAsset:
          profile.tip != P5TipType.custom && profile.tip != P5TipType.image,
      weight: profile.weight,
      vibration: profile.vibration,
      definition: profile.definition,
      quality: profile.quality,
      opacity: profile.opacity,
      spacing: profile.spacing,
      fillEnabled: false,
      massEnabled:
          value == P5BrushArchetype.pastel || value == P5BrushArchetype.crayon,
      massStyle: value == P5BrushArchetype.crayon ? 'scribble' : 'arcs',
      hatchEnabled: value == P5BrushArchetype.hatchBrush,
      hatchCross: value == P5BrushArchetype.hatchBrush ? hatchCross : false,
    );
  }

  Map<String, dynamic> toJson() => {
    'archetype': archetype.wireName,
    'type': tipType.wireName,
    if (tipAsset != null) 'tipAsset': tipAsset!.toJson(),
    'weight': weight,
    'vibration': vibration,
    'definition': definition,
    'quality': quality,
    'opacity': opacity,
    'spacing': spacing,
    'blend': blend,
    'markerTip': markerTip,
    'nib': {'angle': nibAngle, 'thickness': nibThickness},
    'noise': noise,
    'pressure': {
      'type': pressureMode,
      'curve': [pressureCurveStart, pressureCurveMiddle, pressureCurveEnd],
    },
    'rotate': rotateMode,
    'splineTightness': splineTightness,
    'field': {
      'type': fieldType.wireName,
      'strength': fieldStrength,
      'scale': fieldScale,
    },
    'fill': {
      'enabled': fillEnabled,
      'washOnly': washOnly,
      'massEnabled': massEnabled,
      'massStyle': massStyle,
      'massPrecision': massPrecision,
      'massStrength': massStrength,
      'massGradient': massGradient,
      'massOutline': massOutline,
      'bleed': fillBleedStrength,
      'direction': fillBleedDirection,
      'softness': fillSoftness,
      'texture': fillTexture,
      'border': fillBorder,
      'scatter': fillScatter,
    },
    'hatch': {
      'enabled': hatchEnabled,
      'distance': hatchDistance,
      'angle': hatchAngle,
      'rand': hatchRand,
      'continuous': hatchContinuous,
      'gradient': hatchGradient,
      'cross': hatchCross,
    },
  };

  bool get canExportP5AddCode => switch (tipType) {
    P5TipType.defaultTip || P5TipType.spray || P5TipType.marker => true,
    P5TipType.custom || P5TipType.image => tipAsset != null,
  };

  /// Maps built-in tip settings to the p5.brush brush.add API.
  String toP5AddCode(String brushName) {
    if (!canExportP5AddCode) {
      throw StateError('Export requires a pencil, spray, or marker tip');
    }
    final name = brushName.trim().isEmpty ? 'Custom Brush' : brushName.trim();
    final payload = <String, dynamic>{
      'type': tipType.wireName,
      'weight': weight,
      'scatter': vibration,
      if (tipType == P5TipType.defaultTip) 'sharpness': definition,
      if (tipType == P5TipType.defaultTip || tipType == P5TipType.spray)
        'grain': quality.round(),
      'opacity': opacity.round(),
      'spacing': spacing,
      'pressure': switch (pressureMode) {
        'gaussian' => {
          'mode': 'gaussian',
          'curve': [pressureCurveStart, pressureCurveEnd],
          'min_max': [1.1, 0.9],
        },
        'custom' => [pressureCurveStart, pressureCurveMiddle, pressureCurveEnd],
        _ => [pressureCurveStart, pressureCurveEnd],
      },
      'rotate': rotateMode,
      if (tipType == P5TipType.marker ||
          tipType == P5TipType.custom ||
          tipType == P5TipType.image)
        'markerTip': markerTip,
      if (tipType == P5TipType.marker)
        'nib': {'angle': nibAngle, 'thickness': nibThickness},
      'noise': noise,
    };
    if (tipType == P5TipType.image) {
      final bitmap = image.Image(
        width: tipAsset!.width,
        height: tipAsset!.height,
      );
      final alpha = tipAsset!.alpha;
      for (int y = 0; y < tipAsset!.height; y++) {
        for (int x = 0; x < tipAsset!.width; x++) {
          final value = alpha[y * tipAsset!.width + x];
          bitmap.setPixelRgba(x, y, value, value, value, 255);
        }
      }
      payload['image'] = {
        'src': 'data:image/png;base64,${base64Encode(image.encodePng(bitmap))}',
      };
    }
    var formatted = const JsonEncoder.withIndent('  ').convert(payload);
    if (tipType == P5TipType.custom) {
      final commands = _customTipCommands(tipAsset!);
      formatted = formatted.replaceFirst(
        RegExp(r'\n  "markerTip"'),
        '\n  "tip": (_m) => {\n$commands\n  },\n  "markerTip"',
      );
    }
    final awaitPrefix = tipType == P5TipType.image ? 'await ' : '';
    return '${awaitPrefix}brush.add(${jsonEncode(name)}, $formatted);';
  }

  /// Exports a complete setup sequence for the brush and its fill effects.
  /// `color` is intentionally left as a caller-provided p5.Color or CSS value.
  String toP5SetupCode(String brushName) {
    final name = brushName.trim().isEmpty ? 'Custom Brush' : brushName.trim();
    final lines = <String>[
      toP5AddCode(name),
      'brush.set(${jsonEncode(name)}, color, 1);',
    ];
    if (fillEnabled) {
      if (washOnly) {
        lines.add('brush.wash(color, ${opacity.round()});');
      } else {
        lines.add('brush.fill(color, ${opacity.round()});');
        lines.add(
          'brush.fillBleed(${fillBleedStrength.toStringAsFixed(4)}, ${jsonEncode(fillBleedDirection)}, null, ${fillSoftness.toStringAsFixed(4)});',
        );
        lines.add(
          'brush.fillTexture(${fillTexture.toStringAsFixed(4)}, ${fillBorder.toStringAsFixed(4)}, ${fillScatter >= 0.5});',
        );
      }
    } else {
      lines.add('brush.noFill();');
      lines.add('brush.noWash();');
    }
    if (hatchEnabled) {
      lines.add(
        'brush.hatch(${hatchDistance.toStringAsFixed(4)}, ${hatchAngle.toStringAsFixed(4)}, { rand: ${hatchRand.toStringAsFixed(4)}, continuous: $hatchContinuous, gradient: ${hatchGradient.toStringAsFixed(4)} });',
      );
      if (hatchCross) {
        lines.add(
          'brush.hatch(${hatchDistance.toStringAsFixed(4)}, ${(hatchAngle + 90.0).toStringAsFixed(4)}, { rand: ${hatchRand.toStringAsFixed(4)}, continuous: $hatchContinuous, gradient: ${hatchGradient.toStringAsFixed(4)} });',
        );
      }
    } else {
      lines.add('brush.noHatch();');
    }
    if (massEnabled) {
      lines.add(
        'brush.mass(${jsonEncode(archetype.wireName)}, color, { precision: ${massPrecision.toStringAsFixed(4)}, strength: ${massStrength.toStringAsFixed(4)}, gradient: ${massGradient.toStringAsFixed(4)}, outline: $massOutline, style: ${jsonEncode(massStyle)} });',
      );
    } else {
      lines.add('brush.noMass();');
    }
    return lines.join('\n');
  }

  String toP5AddFieldCode(String fieldName) {
    if (fieldType == P5VectorFieldType.none) {
      throw StateError('Choose a vector field before exporting p5.brush code.');
    }
    final name = fieldName.trim().isEmpty ? 'varianField' : fieldName.trim();
    return '''brush.addField(${jsonEncode(name)}, function(t, field) {
  for (let col = 0; col < field.length; col++) {
    for (let row = 0; row < field[0].length; row++) {
      const x = col * ${fieldScale.toStringAsFixed(6)};
      const y = row * ${fieldScale.toStringAsFixed(6)};
      const strength = ${fieldStrength.toStringAsFixed(6)};
      let angle = 0;
      switch (${jsonEncode(fieldType.wireName)}) {
        case "hand": angle = Math.sin(x * 0.0117 + y * 0.0063) * 16; break;
        case "curved": angle = Math.sin(x * 0.0126) * 63 + Math.cos(y * 0.0099) * 40; break;
        case "zigzag": angle = ((Math.floor(x * 0.009) % 2 === 0) ? 32 : -32) + Math.sin(y * 0.009) * 11; break;
        case "waves": angle = Math.sin(y * 0.0189 + Math.sin(x * 0.0081)) * 54; break;
        case "seabed": angle = Math.sin(x * 0.0072 + Math.cos(y * 0.0063) * 1.4) * 77; break;
        case "spiral": angle = (Math.atan2(y - 1.5, x - 1.5) + Math.PI / 2) * 180 / Math.PI; break;
        case "truncated": angle = Math.round(Math.sin(x * 0.0108 + y * 0.0108) * 3) / 3 * 117; break;
      }
      field[col][row] = angle * strength;
    }
  }
  return field;
});''';
  }

  static String _customTipCommands(SaierBrushBitmapAsset asset) {
    final alpha = asset.alpha;
    const sampleSize = 24;
    final width = math.max(
      1,
      (asset.width / math.max(asset.width, asset.height) * sampleSize).round(),
    );
    final height = math.max(
      1,
      (asset.height / math.max(asset.width, asset.height) * sampleSize).round(),
    );
    final lines = <String>['    _m.noStroke();', '    _m.fill(0);'];
    for (int y = 0; y < height; y++) {
      var runStart = -1;
      for (int x = 0; x <= width; x++) {
        final sourceX = x < width
            ? (x * asset.width / width).floor()
            : asset.width;
        final sourceY = (y * asset.height / height).floor();
        final opaque =
            x < width && alpha[sourceY * asset.width + sourceX] >= 64;
        if (opaque && runStart < 0) runStart = x;
        if (!opaque && runStart >= 0) {
          final left = runStart / width * 100 - 50;
          final top = y / height * 100 - 50;
          final runWidth = (x - runStart) / width * 100;
          final runHeight = 100 / height;
          lines.add(
            '    _m.rect(${left.toStringAsFixed(2)}, ${top.toStringAsFixed(2)}, ${runWidth.toStringAsFixed(2)}, ${runHeight.toStringAsFixed(2)});',
          );
          runStart = -1;
        }
      }
    }
    return lines.join('\n');
  }

  factory P5BrushConfig.fromJson(Map<String, dynamic> json) {
    final pressure = json['pressure'];
    final curve = pressure is Map ? pressure['curve'] : null;
    final nib = json['nib'];
    final field = json['field'];
    final fill = json['fill'];
    final hatch = json['hatch'];
    return P5BrushConfig(
      archetype: P5BrushArchetype.byName(json['archetype'] as String?),
      tipType: P5TipType.byName(json['type'] as String?),
      tipAsset: json['tipAsset'] is Map
          ? SaierBrushBitmapAsset.fromJson(
              Map<String, dynamic>.from(json['tipAsset'] as Map),
              expectedKind: 'tip',
            )
          : null,
      weight: ((json['weight'] as num?)?.toDouble() ?? 1.0).clamp(0.1, 10.0),
      vibration:
          ((json['vibration'] as num? ?? json['scatter'] as num?)?.toDouble() ??
                  0.8)
              .clamp(0.0, 12.0),
      definition:
          ((json['definition'] as num? ?? json['sharpness'] as num?)
                      ?.toDouble() ??
                  0.72)
              .clamp(0.05, 1.0),
      quality:
          ((json['quality'] as num? ?? json['grain'] as num?)?.toDouble() ??
                  8.0)
              .clamp(1.0, 24.0),
      opacity: ((json['opacity'] as num?)?.toDouble() ?? 180.0).clamp(
        5.0,
        255.0,
      ),
      spacing: ((json['spacing'] as num?)?.toDouble() ?? 0.35).clamp(0.05, 3.0),
      blend: json['blend'] as bool? ?? true,
      markerTip: json['markerTip'] as bool? ?? true,
      nibAngle: nib is Map
          ? ((nib['angle'] as num?)?.toDouble() ?? 30.0).clamp(-180.0, 180.0)
          : 30.0,
      nibThickness: nib is Map
          ? ((nib['thickness'] as num?)?.toDouble() ?? 0.32).clamp(0.05, 1.0)
          : 0.32,
      noise: ((json['noise'] as num?)?.toDouble() ?? 0.3).clamp(0.0, 1.0),
      pressureMode: pressure is Map
          ? (pressure['mode'] as String? ??
                pressure['type'] as String? ??
                (curve is List && curve.length > 2 ? 'custom' : 'standard'))
          : pressure is List && pressure.length > 2
          ? 'custom'
          : 'standard',
      pressureCurveStart: curve is List && curve.isNotEmpty
          ? ((curve[0] as num?)?.toDouble() ?? 0.15).clamp(0.0, 2.0)
          : pressure is List && pressure.isNotEmpty
          ? ((pressure.first as num?)?.toDouble() ?? 0.15).clamp(0.0, 2.0)
          : 0.15,
      pressureCurveMiddle: curve is List && curve.length > 2
          ? ((curve[1] as num?)?.toDouble() ?? 1.0).clamp(0.0, 2.0)
          : pressure is List && pressure.length > 2
          ? ((pressure[1] as num?)?.toDouble() ?? 1.0).clamp(0.0, 2.0)
          : 1.0,
      pressureCurveEnd: curve is List && curve.length > 2
          ? ((curve[2] as num?)?.toDouble() ?? 0.25).clamp(0.0, 2.0)
          : curve is List && curve.length > 1
          ? ((curve[1] as num?)?.toDouble() ?? 0.25).clamp(0.0, 2.0)
          : pressure is List && pressure.length > 2
          ? ((pressure.last as num?)?.toDouble() ?? 0.25).clamp(0.0, 2.0)
          : pressure is List && pressure.length > 1
          ? ((pressure.last as num?)?.toDouble() ?? 0.25).clamp(0.0, 2.0)
          : 0.25,
      rotateMode: json['rotate'] as String? ?? 'natural',
      splineTightness: ((json['splineTightness'] as num?)?.toDouble() ?? 0.45)
          .clamp(0.0, 1.0),
      fieldType: P5VectorFieldType.byName(
        field is Map ? field['type'] as String? : null,
      ),
      fieldStrength: field is Map
          ? ((field['strength'] as num?)?.toDouble() ?? 0.45).clamp(0.0, 2.0)
          : 0.45,
      fieldScale: field is Map
          ? ((field['scale'] as num?)?.toDouble() ?? 1.0).clamp(0.2, 4.0)
          : 1.0,
      fillEnabled: fill is Map ? (fill['enabled'] as bool? ?? false) : false,
      washOnly: fill is Map ? (fill['washOnly'] as bool? ?? false) : false,
      massEnabled: fill is Map
          ? (fill['massEnabled'] as bool? ?? false)
          : false,
      massStyle: fill is Map
          ? (fill['massStyle'] as String? ?? 'arcs')
          : 'arcs',
      massPrecision: fill is Map
          ? ((fill['massPrecision'] as num?)?.toDouble() ?? 0.72).clamp(
              0.0,
              1.0,
            )
          : 0.72,
      massStrength: fill is Map
          ? ((fill['massStrength'] as num?)?.toDouble() ?? 0.55).clamp(0.0, 1.0)
          : 0.55,
      massGradient: fill is Map
          ? ((fill['massGradient'] as num?)?.toDouble() ?? 0.0).clamp(0.0, 1.0)
          : 0.0,
      massOutline: fill is Map
          ? (fill['massOutline'] as bool? ?? false)
          : false,
      fillBleedStrength: fill is Map
          ? ((fill['bleed'] as num?)?.toDouble() ?? 0.28).clamp(0.0, 1.0)
          : 0.28,
      fillBleedDirection: fill is Map
          ? (fill['direction'] as String? ?? 'out')
          : 'out',
      fillSoftness: fill is Map
          ? ((fill['softness'] as num?)?.toDouble() ?? 0.4).clamp(0.0, 1.0)
          : 0.4,
      fillTexture: fill is Map
          ? ((fill['texture'] as num?)?.toDouble() ?? 0.45).clamp(0.0, 1.0)
          : 0.45,
      fillBorder: fill is Map
          ? ((fill['border'] as num?)?.toDouble() ?? 0.35).clamp(0.0, 1.0)
          : 0.35,
      fillScatter: fill is Map
          ? ((fill['scatter'] as num?)?.toDouble() ?? 0.25).clamp(0.0, 1.0)
          : 0.25,
      hatchEnabled: hatch is Map ? (hatch['enabled'] as bool? ?? false) : false,
      hatchDistance: hatch is Map
          ? ((hatch['distance'] as num?)?.toDouble() ?? 6.0).clamp(2.0, 40.0)
          : 6.0,
      hatchAngle: hatch is Map
          ? ((hatch['angle'] as num?)?.toDouble() ?? 45.0).clamp(-180.0, 180.0)
          : 45.0,
      hatchRand: hatch is Map
          ? ((hatch['rand'] as num?)?.toDouble() ?? 0.25).clamp(0.0, 1.0)
          : 0.25,
      hatchContinuous: hatch is Map
          ? (hatch['continuous'] as bool? ?? false)
          : false,
      hatchGradient: hatch is Map
          ? ((hatch['gradient'] as num?)?.toDouble() ?? 0.0).clamp(0.0, 1.0)
          : 0.0,
      hatchCross: hatch is Map ? (hatch['cross'] as bool? ?? false) : false,
    );
  }
}

/// Global stylus & mobile touch calibration settings for Drawing Studio.
enum StylusPressurePreset {
  linear('Linear'),
  soft('Soft'),
  firm('Firm'),
  sCurve('S-Curve'),
  custom('Custom');

  final String label;

  const StylusPressurePreset(this.label);

  static StylusPressurePreset byName(String? raw) => values.firstWhere(
    (v) => v.name == raw,
    orElse: () => StylusPressurePreset.linear,
  );
}

class StudioStylusSettings {
  final StylusPressurePreset pressurePreset;
  final List<Offset> customPressurePoints;
  final bool touchToDraw;
  final bool palmRejection;
  final bool invertedEraserAuto;
  final bool hoverCursorEnabled;
  final bool twoFingerUndoEnabled;
  final double minPressureFloor;

  const StudioStylusSettings({
    this.pressurePreset = StylusPressurePreset.linear,
    this.customPressurePoints = const [
      Offset(0.0, 0.0),
      Offset(0.33, 0.33),
      Offset(0.67, 0.67),
      Offset(1.0, 1.0),
    ],
    this.touchToDraw = true,
    this.palmRejection = false,
    this.invertedEraserAuto = true,
    this.hoverCursorEnabled = true,
    this.twoFingerUndoEnabled = true,
    this.minPressureFloor = 0.04,
  });

  StudioStylusSettings copyWith({
    StylusPressurePreset? pressurePreset,
    List<Offset>? customPressurePoints,
    bool? touchToDraw,
    bool? palmRejection,
    bool? invertedEraserAuto,
    bool? hoverCursorEnabled,
    bool? twoFingerUndoEnabled,
    double? minPressureFloor,
  }) => StudioStylusSettings(
    pressurePreset: pressurePreset ?? this.pressurePreset,
    customPressurePoints: customPressurePoints ?? this.customPressurePoints,
    touchToDraw: touchToDraw ?? this.touchToDraw,
    palmRejection: palmRejection ?? this.palmRejection,
    invertedEraserAuto: invertedEraserAuto ?? this.invertedEraserAuto,
    hoverCursorEnabled: hoverCursorEnabled ?? this.hoverCursorEnabled,
    twoFingerUndoEnabled: twoFingerUndoEnabled ?? this.twoFingerUndoEnabled,
    minPressureFloor: minPressureFloor ?? this.minPressureFloor,
  );

  DynamicsCurve get activeCurve => switch (pressurePreset) {
    StylusPressurePreset.linear => const DynamicsCurve(
      points: [Offset(0.0, 0.0), Offset(1.0, 1.0)],
    ),
    StylusPressurePreset.soft => const DynamicsCurve(
      points: [
        Offset(0.0, 0.0),
        Offset(0.25, 0.45),
        Offset(0.6, 0.8),
        Offset(1.0, 1.0),
      ],
    ),
    StylusPressurePreset.firm => const DynamicsCurve(
      points: [
        Offset(0.0, 0.0),
        Offset(0.4, 0.16),
        Offset(0.75, 0.56),
        Offset(1.0, 1.0),
      ],
    ),
    StylusPressurePreset.sCurve => const DynamicsCurve(
      points: [
        Offset(0.0, 0.0),
        Offset(0.25, 0.12),
        Offset(0.5, 0.5),
        Offset(0.75, 0.88),
        Offset(1.0, 1.0),
      ],
    ),
    StylusPressurePreset.custom => DynamicsCurve(points: customPressurePoints),
  };

  double calibratePressure(double normalizedPressure) {
    final p = normalizedPressure.clamp(0.0, 1.0).toDouble();
    final mapped = activeCurve.evaluate(p).clamp(0.0, 1.0).toDouble();
    return math.max(minPressureFloor, mapped);
  }
}

/// Unified Procreate/ProCraft-style Brush Studio configuration uniting
/// Optional secondary tip/dynamics layer combined with the primary brush
/// (modeled after Procreate Dual Brush and Krita Masked Brush).
enum DualBrushCombineMode {
  multiply('Multiply'),
  mask('Mask (Clip)'),
  screen('Screen'),
  overlay('Overlay'),
  srcOver('Layer Over');

  final String label;
  const DualBrushCombineMode(this.label);

  BlendMode get blendMode => switch (this) {
    DualBrushCombineMode.multiply => BlendMode.multiply,
    DualBrushCombineMode.mask => BlendMode.dstIn,
    DualBrushCombineMode.screen => BlendMode.screen,
    DualBrushCombineMode.overlay => BlendMode.overlay,
    DualBrushCombineMode.srcOver => BlendMode.srcOver,
  };
}

class DualBrushConfig {
  final bool enabled;
  final String secondaryPresetId;
  final DualBrushCombineMode combineMode;
  final double sizeScale;
  final double opacity;
  final double spacingScale;

  const DualBrushConfig({
    this.enabled = false,
    this.secondaryPresetId = 'cc-chalk',
    this.combineMode = DualBrushCombineMode.multiply,
    this.sizeScale = 0.85,
    this.opacity = 0.65,
    this.spacingScale = 1.0,
  });

  DualBrushConfig copyWith({
    bool? enabled,
    String? secondaryPresetId,
    DualBrushCombineMode? combineMode,
    double? sizeScale,
    double? opacity,
    double? spacingScale,
  }) => DualBrushConfig(
    enabled: enabled ?? this.enabled,
    secondaryPresetId: secondaryPresetId ?? this.secondaryPresetId,
    combineMode: combineMode ?? this.combineMode,
    sizeScale: sizeScale ?? this.sizeScale,
    opacity: opacity ?? this.opacity,
    spacingScale: spacingScale ?? this.spacingScale,
  );

  Map<String, dynamic> toJson() => {
    'enabled': enabled,
    'secondaryPresetId': secondaryPresetId,
    'combineMode': combineMode.name,
    'sizeScale': sizeScale,
    'opacity': opacity,
    'spacingScale': spacingScale,
  };

  factory DualBrushConfig.fromJson(Map<String, dynamic> json) =>
      DualBrushConfig(
        enabled: json['enabled'] as bool? ?? false,
        secondaryPresetId: json['secondaryPresetId'] as String? ?? 'cc-chalk',
        combineMode: DualBrushCombineMode.values.firstWhere(
          (m) => m.name == json['combineMode'],
          orElse: () => DualBrushCombineMode.multiply,
        ),
        sizeScale: ((json['sizeScale'] as num?)?.toDouble() ?? 0.85).clamp(
          0.2,
          2.5,
        ),
        opacity: ((json['opacity'] as num?)?.toDouble() ?? 0.65).clamp(
          0.05,
          1.0,
        ),
        spacingScale: ((json['spacingScale'] as num?)?.toDouble() ?? 1.0).clamp(
          0.3,
          3.0,
        ),
      );
}

/// libmypaint, Hokusai, Saier, CapyCanvas, and p5.brush parameters.
class BrushStudioConfig {
  final String id;
  final String name;
  final String author;
  final String category;
  final BrushEngineKind engine;
  final double spacing;
  final double streamline;
  final double jitter;
  final double scatter;
  final int stampCount;
  final double flow;
  final double hardness;
  final double roundness;
  final double angle;
  final bool azimuthFollow;
  final double tiltSize;
  final double tiltOpacity;
  final double tiltAngle;
  final double pressureSize;
  final double pressureOpacity;
  final double pressureFlow;
  final double hueJitter;
  final double saturationJitter;
  final double lightnessJitter;
  final double wetEdges;
  final double burntEdges;
  final bool lockAlpha;
  final String blendModeName;
  final MyPaintBrushConfig myPaint;
  final SaierBrushConfig saier;
  final CapyCanvasBrushConfig capy;
  final P5BrushConfig p5;
  final DualBrushConfig dualBrush;

  const BrushStudioConfig({
    required this.id,
    required this.name,
    this.author = 'Varian',
    this.category = 'General',
    this.engine = BrushEngineKind.custom,
    this.spacing = 0.18,
    this.streamline = 0.3,
    this.jitter = 0.0,
    this.scatter = 0.0,
    this.stampCount = 1,
    this.flow = 1.0,
    this.hardness = 0.85,
    this.roundness = 1.0,
    this.angle = 0.0,
    this.azimuthFollow = false,
    this.tiltSize = 0.0,
    this.tiltOpacity = 0.0,
    this.tiltAngle = 0.0,
    this.pressureSize = 0.85,
    this.pressureOpacity = 0.2,
    this.pressureFlow = 0.0,
    this.hueJitter = 0.0,
    this.saturationJitter = 0.0,
    this.lightnessJitter = 0.0,
    this.wetEdges = 0.0,
    this.burntEdges = 0.0,
    this.lockAlpha = false,
    this.blendModeName = 'srcOver',
    this.myPaint = const MyPaintBrushConfig(),
    this.saier = const SaierBrushConfig(),
    this.capy = const CapyCanvasBrushConfig(),
    this.p5 = const P5BrushConfig(),
    this.dualBrush = const DualBrushConfig(),
  });

  BlendMode get blendMode => BlendMode.values.firstWhere(
    (m) => m.name == blendModeName,
    orElse: () => BlendMode.srcOver,
  );

  BrushStudioConfig copyWith({
    String? id,
    String? name,
    String? author,
    String? category,
    BrushEngineKind? engine,
    double? spacing,
    double? streamline,
    double? jitter,
    double? scatter,
    int? stampCount,
    double? flow,
    double? hardness,
    double? roundness,
    double? angle,
    bool? azimuthFollow,
    double? tiltSize,
    double? tiltOpacity,
    double? tiltAngle,
    double? pressureSize,
    double? pressureOpacity,
    double? pressureFlow,
    double? hueJitter,
    double? saturationJitter,
    double? lightnessJitter,
    double? wetEdges,
    double? burntEdges,
    bool? lockAlpha,
    String? blendModeName,
    MyPaintBrushConfig? myPaint,
    SaierBrushConfig? saier,
    CapyCanvasBrushConfig? capy,
    P5BrushConfig? p5,
    DualBrushConfig? dualBrush,
  }) => BrushStudioConfig(
    id: id ?? this.id,
    name: name ?? this.name,
    author: author ?? this.author,
    category: category ?? this.category,
    engine: engine ?? this.engine,
    spacing: spacing ?? this.spacing,
    streamline: streamline ?? this.streamline,
    jitter: jitter ?? this.jitter,
    scatter: scatter ?? this.scatter,
    stampCount: stampCount ?? this.stampCount,
    flow: flow ?? this.flow,
    hardness: hardness ?? this.hardness,
    roundness: roundness ?? this.roundness,
    angle: angle ?? this.angle,
    azimuthFollow: azimuthFollow ?? this.azimuthFollow,
    tiltSize: tiltSize ?? this.tiltSize,
    tiltOpacity: tiltOpacity ?? this.tiltOpacity,
    tiltAngle: tiltAngle ?? this.tiltAngle,
    pressureSize: pressureSize ?? this.pressureSize,
    pressureOpacity: pressureOpacity ?? this.pressureOpacity,
    pressureFlow: pressureFlow ?? this.pressureFlow,
    hueJitter: hueJitter ?? this.hueJitter,
    saturationJitter: saturationJitter ?? this.saturationJitter,
    lightnessJitter: lightnessJitter ?? this.lightnessJitter,
    wetEdges: wetEdges ?? this.wetEdges,
    burntEdges: burntEdges ?? this.burntEdges,
    lockAlpha: lockAlpha ?? this.lockAlpha,
    blendModeName: blendModeName ?? this.blendModeName,
    myPaint: myPaint ?? this.myPaint,
    saier: saier ?? this.saier,
    capy: capy ?? this.capy,
    p5: p5 ?? this.p5,
    dualBrush: dualBrush ?? this.dualBrush,
  );

  Map<String, dynamic> toJson() => {
    'format': 'varian-brush',
    'version': 1,
    'id': id,
    'name': name,
    'author': author,
    'category': category,
    'engine': engine.name,
    'spacing': spacing,
    'streamline': streamline,
    'jitter': jitter,
    'scatter': scatter,
    'stampCount': stampCount,
    'flow': flow,
    'hardness': hardness,
    'roundness': roundness,
    'angle': angle,
    'azimuthFollow': azimuthFollow,
    'tiltSize': tiltSize,
    'tiltOpacity': tiltOpacity,
    'tiltAngle': tiltAngle,
    'pressureSize': pressureSize,
    'pressureOpacity': pressureOpacity,
    'pressureFlow': pressureFlow,
    'hueJitter': hueJitter,
    'saturationJitter': saturationJitter,
    'lightnessJitter': lightnessJitter,
    'wetEdges': wetEdges,
    'burntEdges': burntEdges,
    'lockAlpha': lockAlpha,
    'blendModeName': blendModeName,
    'myPaint': myPaint.toMybJson(description: name),
    'saier': saier.toJson(),
    'capy': capy.toJson(),
    'p5': p5.toJson(),
    if (dualBrush.enabled) 'dualBrush': dualBrush.toJson(),
  };

  /// Imports Varian presets and recognizes supported external preset data.
  factory BrushStudioConfig.fromAnyJson(
    Map<String, dynamic> json, {
    String? fallbackName,
  }) {
    final format = json['format'] as String?;
    if (format == 'saier-brush-package') {
      final saier = SaierBrushConfig.fromJson(json);
      return BrushStudioConfig(
        id:
            json['id'] as String? ??
            'saier_${DateTime.now().microsecondsSinceEpoch}',
        name: json['name'] as String? ?? fallbackName ?? 'Imported Saier Brush',
        category: 'Saier',
        engine: BrushEngineKind.saier,
        roundness: saier.roundness,
        angle: saier.angle,
        azimuthFollow: saier.followDirection,
        scatter: saier.scatter,
        jitter: saier.positionJitter,
        lockAlpha: saier.lockAlpha,
        saier: saier,
      );
    }
    if (json.containsKey('settings') && json['settings'] is Map) {
      final myPaint = MyPaintBrushConfig.fromMybJson(json);
      final name = (json['description'] as String?)?.trim().isNotEmpty == true
          ? (json['description'] as String).trim()
          : (fallbackName ?? 'Imported MyPaint Brush');
      return BrushStudioConfig(
        id: 'myb_${DateTime.now().microsecondsSinceEpoch}',
        name: name,
        category: myPaint.group,
        engine: myPaint.useFix15Math
            ? BrushEngineKind.hokusai
            : BrushEngineKind.libmypaint,
        hardness: myPaint.valueOf(MyPaintSetting.hardness),
        roundness: (1.0 / myPaint.valueOf(MyPaintSetting.ellipticalDabRatio))
            .clamp(0.1, 1.0),
        angle: myPaint.valueOf(MyPaintSetting.ellipticalDabAngle),
        lockAlpha: myPaint.valueOf(MyPaintSetting.lockAlpha) > 0.5,
        myPaint: myPaint,
      );
    }
    if (format == 'p5-brush' ||
        (json.containsKey('vibration') && json.containsKey('definition')) ||
        (json['weight'] is num &&
            json['spacing'] is num &&
            json['opacity'] is num &&
            json['type'] is String)) {
      final p5 = P5BrushConfig.fromJson(json);
      return BrushStudioConfig(
        id:
            json['id'] as String? ??
            'p5_${DateTime.now().microsecondsSinceEpoch}',
        name: json['name'] as String? ?? fallbackName ?? 'Imported p5.brush',
        category: 'p5.brush',
        engine: BrushEngineKind.p5brush,
        spacing: p5.spacing,
        p5: p5,
      );
    }
    if (format == 'varian-brush' && json['version'] == 1) {
      return BrushStudioConfig.fromJson(json);
    }
    throw const FormatException('Unsupported brush preset format');
  }

  static final Expando<BrushStudioConfig> _storedStrokeCache =
      Expando<BrushStudioConfig>('BrushStudioConfig.fromStoredStroke');

  static BrushStudioConfig? fromStoredStroke(Map<String, dynamic>? json) {
    if (json == null ||
        json['format'] != 'varian-brush' ||
        json['version'] != 1) {
      return null;
    }
    final cached = _storedStrokeCache[json];
    if (cached != null) return cached;
    try {
      final parsed = BrushStudioConfig.fromJson(json);
      _storedStrokeCache[json] = parsed;
      return parsed;
    } on TypeError {
      return null;
    } on FormatException {
      return null;
    }
  }

  factory BrushStudioConfig.fromJson(
    Map<String, dynamic> json,
  ) => BrushStudioConfig(
    id:
        json['id'] as String? ??
        'brush_${DateTime.now().microsecondsSinceEpoch}',
    name: json['name'] as String? ?? 'Custom Brush',
    author: json['author'] as String? ?? 'Varian',
    category: json['category'] as String? ?? 'General',
    engine: BrushEngineKind.values.firstWhere(
      (e) => e.name == json['engine'],
      orElse: () => BrushEngineKind.custom,
    ),
    spacing: ((json['spacing'] as num?)?.toDouble() ?? 0.18).clamp(0.03, 2.0),
    streamline: ((json['streamline'] as num?)?.toDouble() ?? 0.3).clamp(
      0.0,
      1.0,
    ),
    jitter: ((json['jitter'] as num?)?.toDouble() ?? 0.0).clamp(0.0, 2.0),
    scatter: ((json['scatter'] as num?)?.toDouble() ?? 0.0).clamp(0.0, 2.0),
    stampCount: ((json['stampCount'] as num?)?.toInt() ?? 1).clamp(1, 16),
    flow: ((json['flow'] as num?)?.toDouble() ?? 1.0).clamp(0.05, 1.0),
    hardness: ((json['hardness'] as num?)?.toDouble() ?? 0.85).clamp(0.0, 1.0),
    roundness: ((json['roundness'] as num?)?.toDouble() ?? 1.0).clamp(0.1, 1.0),
    angle: (json['angle'] as num?)?.toDouble() ?? 0.0,
    azimuthFollow: json['azimuthFollow'] as bool? ?? false,
    tiltSize: ((json['tiltSize'] as num?)?.toDouble() ?? 0.0).clamp(0.0, 1.0),
    tiltOpacity: ((json['tiltOpacity'] as num?)?.toDouble() ?? 0.0).clamp(
      0.0,
      1.0,
    ),
    tiltAngle: ((json['tiltAngle'] as num?)?.toDouble() ?? 0.0).clamp(0.0, 1.0),
    pressureSize: ((json['pressureSize'] as num?)?.toDouble() ?? 0.85).clamp(
      0.0,
      1.0,
    ),
    pressureOpacity: ((json['pressureOpacity'] as num?)?.toDouble() ?? 0.2)
        .clamp(0.0, 1.0),
    pressureFlow: ((json['pressureFlow'] as num?)?.toDouble() ?? 0.0).clamp(
      0.0,
      1.0,
    ),
    hueJitter: ((json['hueJitter'] as num?)?.toDouble() ?? 0.0).clamp(0.0, 1.0),
    saturationJitter: ((json['saturationJitter'] as num?)?.toDouble() ?? 0.0)
        .clamp(0.0, 1.0),
    lightnessJitter: ((json['lightnessJitter'] as num?)?.toDouble() ?? 0.0)
        .clamp(0.0, 1.0),
    wetEdges: ((json['wetEdges'] as num?)?.toDouble() ?? 0.0).clamp(0.0, 1.0),
    burntEdges: ((json['burntEdges'] as num?)?.toDouble() ?? 0.0).clamp(
      0.0,
      1.0,
    ),
    lockAlpha: json['lockAlpha'] as bool? ?? false,
    blendModeName: json['blendModeName'] as String? ?? 'srcOver',
    myPaint: json['myPaint'] is Map
        ? MyPaintBrushConfig.fromMybJson(
            Map<String, dynamic>.from(json['myPaint'] as Map),
          )
        : const MyPaintBrushConfig(),
    saier: json['saier'] is Map
        ? SaierBrushConfig.fromJson(
            Map<String, dynamic>.from(json['saier'] as Map),
          )
        : const SaierBrushConfig(),
    capy: json['capy'] is Map
        ? CapyCanvasBrushConfig.fromJson(
            Map<String, dynamic>.from(json['capy'] as Map),
          )
        : const CapyCanvasBrushConfig(),
    p5: json['p5'] is Map
        ? P5BrushConfig.fromJson(Map<String, dynamic>.from(json['p5'] as Map))
        : const P5BrushConfig(),
    dualBrush: json['dualBrush'] is Map
        ? DualBrushConfig.fromJson(
            Map<String, dynamic>.from(json['dualBrush'] as Map),
          )
        : const DualBrushConfig(),
  );

  /// Built-in preset catalog covering libmypaint, Hokusai, Saier, CapyCanvas,
  /// and p5.brush.
  static final List<BrushStudioConfig> builtInPresets = List.unmodifiable([
    // libmypaint presets
    BrushStudioConfig(
      id: 'mp-classic-ink',
      name: 'MyPaint Classic Ink',
      category: 'libmypaint',
      engine: BrushEngineKind.libmypaint,
      spacing: 0.14,
      hardness: 0.94,
      pressureSize: 0.9,
      pressureOpacity: 0.12,
      myPaint: MyPaintBrushConfig(
        group: 'Inking',
        notes: 'Classic tapered MyPaint ink with smooth fine speed tracking.',
        baseValues: {
          MyPaintSetting.hardness: 0.94,
          MyPaintSetting.dabsPerActualRadius: 3.0,
          MyPaintSetting.opaqueLinearize: 0.9,
          MyPaintSetting.antiAliasing: 1.0,
          MyPaintSetting.slowTracking: 0.8,
        },
        inputs: {
          MyPaintSetting.radiusLogarithmic: {
            MyPaintInput.pressure: DynamicsCurve(
              points: [Offset(0.0, -1.2), Offset(0.5, 0.0), Offset(1.0, 0.5)],
            ),
          },
          MyPaintSetting.opaque: {
            MyPaintInput.pressure: DynamicsCurve(
              points: [Offset(0.0, 0.5), Offset(0.35, 1.0), Offset(1.0, 1.0)],
            ),
          },
        },
      ),
    ),
    BrushStudioConfig(
      id: 'mp-oil-smudge',
      name: 'MyPaint Oil Smudge',
      category: 'libmypaint',
      engine: BrushEngineKind.libmypaint,
      spacing: 0.16,
      hardness: 0.55,
      roundness: 0.72,
      azimuthFollow: true,
      pressureSize: 0.75,
      pressureOpacity: 0.45,
      myPaint: MyPaintBrushConfig(
        group: 'Oil',
        notes: 'Smudge-length oil brush with subtle hue/value dynamics.',
        baseValues: {
          MyPaintSetting.hardness: 0.55,
          MyPaintSetting.ellipticalDabRatio: 1.4,
          MyPaintSetting.smudge: 0.65,
          MyPaintSetting.smudgeLength: 0.6,
          MyPaintSetting.changeColorH: 0.02,
          MyPaintSetting.changeColorV: 0.05,
        },
        inputs: {
          MyPaintSetting.smudge: {
            MyPaintInput.pressure: DynamicsCurve(
              points: [Offset(0.0, 0.85), Offset(0.6, 0.5), Offset(1.0, 0.25)],
            ),
          },
          MyPaintSetting.opaqueMultiply: {
            MyPaintInput.pressure: DynamicsCurve(
              points: [Offset(0.0, 0.35), Offset(1.0, 1.0)],
            ),
          },
        },
      ),
    ),
    BrushStudioConfig(
      id: 'mp-charcoal',
      name: 'MyPaint Dry Charcoal',
      category: 'libmypaint',
      engine: BrushEngineKind.libmypaint,
      spacing: 0.22,
      hardness: 0.38,
      scatter: 0.18,
      jitter: 0.14,
      tiltSize: 0.55,
      tiltOpacity: 0.25,
      myPaint: MyPaintBrushConfig(
        group: 'Dry Media',
        notes:
            'Elliptical charcoal responding to stylus tilt and random offset.',
        baseValues: {
          MyPaintSetting.hardness: 0.38,
          MyPaintSetting.offsetByRandom: 0.85,
          MyPaintSetting.radiusByRandom: 0.25,
          MyPaintSetting.ellipticalDabRatio: 2.2,
          MyPaintSetting.ellipticalDabAngle: 35.0,
          MyPaintSetting.trackingNoise: 0.35,
        },
        inputs: {
          MyPaintSetting.radiusLogarithmic: {
            MyPaintInput.tiltDeclination: DynamicsCurve(
              points: [Offset(0.0, 0.0), Offset(65.0, 0.65)],
            ),
          },
        },
      ),
    ),

    // Hokusai presets (fix15 fixed-point + 64x64 tiles)
    BrushStudioConfig(
      id: 'hk-sumi-fix15',
      name: 'Hokusai Sumi (fix15)',
      category: 'Hokusai',
      engine: BrushEngineKind.hokusai,
      spacing: 0.12,
      hardness: 0.72,
      roundness: 0.58,
      azimuthFollow: true,
      pressureSize: 0.92,
      pressureOpacity: 0.32,
      tiltSize: 0.45,
      myPaint: MyPaintBrushConfig(
        useFix15Math: true,
        tileSize: 64,
        group: 'Sumi-e',
        notes:
            'Hokusai fix15 fixed-point sumi brush on 64x64 tile coordinates.',
        baseValues: {
          MyPaintSetting.hardness: 0.72,
          MyPaintSetting.ellipticalDabRatio: 1.75,
          MyPaintSetting.directionFilter: 3.0,
          MyPaintSetting.dabsPerActualRadius: 3.2,
          MyPaintSetting.snapToPixel: 1.0,
        },
        inputs: {
          MyPaintSetting.radiusLogarithmic: {
            MyPaintInput.pressure: DynamicsCurve(
              points: [Offset(0.0, -1.3), Offset(0.5, 0.0), Offset(1.0, 0.6)],
            ),
            MyPaintInput.speed1: DynamicsCurve(
              points: [Offset(0.0, 0.25), Offset(2.0, -0.45)],
            ),
          },
        },
      ),
    ),
    BrushStudioConfig(
      id: 'hk-woodblock-liner',
      name: 'Hokusai Woodblock Liner',
      category: 'Hokusai',
      engine: BrushEngineKind.hokusai,
      spacing: 0.11,
      hardness: 0.96,
      pressureSize: 0.7,
      myPaint: MyPaintBrushConfig(
        useFix15Math: true,
        tileSize: 64,
        group: 'Inking',
        notes: 'Crisp ukiyo-e keyblock line with subtle random offset.',
        baseValues: {
          MyPaintSetting.hardness: 0.96,
          MyPaintSetting.antiAliasing: 0.65,
          MyPaintSetting.offsetByRandom: 0.12,
          MyPaintSetting.dabsPerActualRadius: 4.0,
          MyPaintSetting.slowTracking: 1.2,
        },
      ),
    ),

    // Saier presets
    BrushStudioConfig(
      id: 'sr-ink-liner',
      name: 'Saier Precision Liner',
      category: 'Saier',
      engine: BrushEngineKind.saier,
      spacing: 0.14,
      streamline: 0.45,
      pressureSize: 0.85,
      saier: SaierBrushConfig(
        documentSpaceLock: true,
        roundness: 0.95,
        startTaper: 0.12,
        endTaper: 0.16,
        speedWidthInfluence: -0.2,
        recordSemanticStroke: true,
      ),
    ),
    BrushStudioConfig(
      id: 'sr-dual-blend',
      name: 'Saier Dual-Color Smudge',
      category: 'Saier',
      engine: BrushEngineKind.saier,
      spacing: 0.18,
      hardness: 0.62,
      scatter: 0.14,
      saier: SaierBrushConfig(
        documentSpaceLock: true,
        roundness: 0.78,
        followDirection: true,
        dualColorMix: 0.55,
        secondaryColor: Color(0xFF0EA5E9),
        scatter: 0.14,
        sizeJitter: 0.18,
        opacityJitter: 0.15,
        paperTexture: CapyPaperTexture.cottonRag,
        paperTextureStrength: 0.35,
      ),
    ),
    BrushStudioConfig(
      id: 'sr-textured-chalk',
      name: 'Saier Textured Chalk',
      category: 'Saier',
      engine: BrushEngineKind.saier,
      spacing: 0.22,
      scatter: 0.32,
      jitter: 0.28,
      saier: SaierBrushConfig(
        documentSpaceLock: true,
        roundness: 0.65,
        scatter: 0.32,
        positionJitter: 0.28,
        sizeJitter: 0.3,
        opacityJitter: 0.22,
        paperTexture: CapyPaperTexture.pastelLaid,
        paperTextureStrength: 0.68,
      ),
    ),

    // CapyCanvas presets
    BrushStudioConfig(
      id: 'cc-watercolor-wet',
      name: 'Capy Watercolor Wet',
      category: 'CapyCanvas',
      engine: BrushEngineKind.capycanvas,
      spacing: 0.15,
      hardness: 0.3,
      wetEdges: 0.65,
      capy: CapyCanvasBrushConfig(
        paperTexture: CapyPaperTexture.coldPress,
        textureDepth: 0.45,
        wetness: 0.78,
        bleed: 0.55,
        edgeDarkening: 0.72,
        pigmentLift: 0.25,
        spectralMix: true,
        taperStartLength: 0.1,
        taperEndLength: 0.15,
      ),
    ),
    BrushStudioConfig(
      id: 'cc-oil-spectral',
      name: 'Capy Oil Impasto',
      category: 'CapyCanvas',
      engine: BrushEngineKind.capycanvas,
      spacing: 0.12,
      hardness: 0.78,
      roundness: 0.6,
      azimuthFollow: true,
      capy: CapyCanvasBrushConfig(
        paperTexture: CapyPaperTexture.heavyCanvas,
        textureDepth: 0.55,
        paintLoad: 0.82,
        colorPickup: 0.45,
        spectralMix: true,
        impastoDepth: 0.68,
        ellipseAxisRatio: 0.6,
      ),
    ),
    BrushStudioConfig(
      id: 'cc-graphite-tooth',
      name: 'Capy Graphite Tooth',
      category: 'CapyCanvas',
      engine: BrushEngineKind.capycanvas,
      spacing: 0.16,
      hardness: 0.58,
      tiltSize: 0.65,
      tiltOpacity: 0.25,
      capy: CapyCanvasBrushConfig(
        paperTexture: CapyPaperTexture.roughWatercolor,
        textureDepth: 0.78,
        tiltShading: 0.7,
        taperStartLength: 0.08,
        taperEndLength: 0.14,
      ),
    ),
    BrushStudioConfig(
      id: 'cc-taper-pen',
      name: 'Capy Taper Manga Pen',
      category: 'CapyCanvas',
      engine: BrushEngineKind.capycanvas,
      spacing: 0.1,
      hardness: 0.96,
      pressureSize: 0.88,
      capy: CapyCanvasBrushConfig(
        paperTexture: CapyPaperTexture.mangaKent,
        textureDepth: 0.08,
        taperStartLength: 0.2,
        taperEndLength: 0.24,
        taperTipScale: 0.08,
        taperOpacity: 0.5,
        taperPressureFree: true,
      ),
    ),

    // p5.brush presets
    BrushStudioConfig(
      id: 'p5-hb-pencil',
      name: 'p5 HB Pencil',
      category: 'p5.brush',
      engine: BrushEngineKind.p5brush,
      spacing: 0.24,
      p5: P5BrushConfig(
        archetype: P5BrushArchetype.hb,
        tipType: P5TipType.defaultTip,
        weight: 1.0,
        vibration: 0.95,
        definition: 0.62,
        quality: 10.0,
        opacity: 190.0,
        spacing: 0.28,
        splineTightness: 0.45,
      ),
    ),
    BrushStudioConfig(
      id: 'p5-charcoal',
      name: 'p5 Charcoal',
      category: 'p5.brush',
      engine: BrushEngineKind.p5brush,
      spacing: 0.22,
      p5: P5BrushConfig(
        archetype: P5BrushArchetype.charcoal,
        tipType: P5TipType.custom,
        weight: 2.2,
        vibration: 2.4,
        definition: 0.45,
        quality: 12.0,
        opacity: 155.0,
        spacing: 0.22,
      ),
    ),
    BrushStudioConfig(
      id: 'p5-marker',
      name: 'p5 Marker Blend',
      category: 'p5.brush',
      engine: BrushEngineKind.p5brush,
      spacing: 0.18,
      p5: P5BrushConfig(
        archetype: P5BrushArchetype.marker,
        tipType: P5TipType.marker,
        weight: 3.0,
        vibration: 0.25,
        definition: 0.85,
        quality: 8.0,
        opacity: 125.0,
        spacing: 0.16,
        blend: true,
      ),
    ),
    BrushStudioConfig(
      id: 'p5-spray',
      name: 'p5 Spray Mist',
      category: 'p5.brush',
      engine: BrushEngineKind.p5brush,
      spacing: 0.25,
      p5: P5BrushConfig(
        archetype: P5BrushArchetype.spray,
        tipType: P5TipType.spray,
        weight: 2.5,
        vibration: 3.5,
        definition: 0.35,
        quality: 14.0,
        opacity: 130.0,
        spacing: 0.24,
      ),
    ),
    BrushStudioConfig(
      id: 'p5-watercolor-fill',
      name: 'p5 Watercolor Bleed Fill',
      category: 'p5.brush',
      engine: BrushEngineKind.p5brush,
      spacing: 0.2,
      p5: P5BrushConfig(
        archetype: P5BrushArchetype.pen,
        tipType: P5TipType.defaultTip,
        weight: 1.0,
        vibration: 0.4,
        definition: 0.8,
        opacity: 150.0,
        fillEnabled: true,
        fillBleedStrength: 0.42,
        fillSoftness: 0.55,
        fillTexture: 0.52,
        fillBorder: 0.45,
        fillScatter: 0.3,
      ),
    ),
    BrushStudioConfig(
      id: 'p5-hatch-fill',
      name: 'p5 Cross-Hatch Fill',
      category: 'p5.brush',
      engine: BrushEngineKind.p5brush,
      spacing: 0.2,
      p5: P5BrushConfig(
        archetype: P5BrushArchetype.hatchBrush,
        tipType: P5TipType.defaultTip,
        weight: 0.9,
        vibration: 0.55,
        definition: 0.78,
        opacity: 195.0,
        hatchEnabled: true,
        hatchDistance: 7.0,
        hatchAngle: 42.0,
        hatchRand: 0.28,
        hatchCross: true,
      ),
    ),
    BrushStudioConfig(
      id: 'p5-flow-ribbon',
      name: 'p5 Seabed Flow Ribbon',
      category: 'p5.brush',
      engine: BrushEngineKind.p5brush,
      spacing: 0.16,
      p5: P5BrushConfig(
        archetype: P5BrushArchetype.rotring,
        tipType: P5TipType.defaultTip,
        weight: 1.15,
        vibration: 0.5,
        definition: 0.88,
        opacity: 200.0,
        fieldType: P5VectorFieldType.seabed,
        fieldStrength: 0.68,
        fieldScale: 1.0,
        splineTightness: 0.5,
      ),
    ),
    ..._additionalP5DefaultPresets(),
    ..._allCapyCanvasCatalogPresets(),
    ..._additionalSaierDefaultPresets(),
  ]);

  static List<BrushStudioConfig> _additionalP5DefaultPresets() => [
    for (final archetype in const [
      P5BrushArchetype.h2,
      P5BrushArchetype.b2,
      P5BrushArchetype.cpencil,
      P5BrushArchetype.marker2,
      P5BrushArchetype.pastel,
      P5BrushArchetype.crayon,
    ])
      BrushStudioConfig(
        id: 'p5-${archetype.name}',
        name: 'p5 ${archetype.wireName}',
        category: 'p5.brush',
        engine: BrushEngineKind.p5brush,
        spacing: const P5BrushConfig().withArchetypePreset(archetype).spacing,
        p5: const P5BrushConfig().withArchetypePreset(archetype),
      ),
  ];

  static List<BrushStudioConfig> _additionalSaierDefaultPresets() => [
    BrushStudioConfig(
      id: 'sr-pencil-graphite',
      name: 'Saier Graphite Pencil',
      category: 'Pencil',
      engine: BrushEngineKind.saier,
      spacing: 0.18,
      hardness: 0.52,
      pressureSize: 0.72,
      tiltSize: 0.68,
      tiltOpacity: 0.35,
      saier: SaierBrushConfig(
        roundness: 0.7,
        paperTexture: CapyPaperTexture.charcoalPaper,
        paperTextureStrength: 0.62,
      ),
    ),
    BrushStudioConfig(
      id: 'sr-calligraphy',
      name: 'Saier Calligraphy',
      category: 'Calligraphy',
      engine: BrushEngineKind.saier,
      spacing: 0.12,
      hardness: 0.94,
      roundness: 0.28,
      angle: 38.0,
      azimuthFollow: true,
      pressureSize: 0.8,
      saier: SaierBrushConfig(
        roundness: 0.28,
        angle: 38.0,
        followDirection: true,
        startTaper: 0.15,
        endTaper: 0.2,
      ),
    ),
  ];

  static List<BrushStudioConfig> _capyCanvasDefaultPresets() {
    BrushStudioConfig preset(
      String id,
      String name, {
      required String category,
      double spacing = 0.16,
      double hardness = 0.82,
      double pressureSize = 0.82,
      double pressureOpacity = 0.2,
      double tiltSize = 0.0,
      double tiltOpacity = 0.0,
      double roundness = 1.0,
      double angle = 0.0,
      bool azimuthFollow = false,
      double scatter = 0.0,
      double jitter = 0.0,
      int stampCount = 1,
      double flow = 1.0,
      double wetEdges = 0.0,
      String blendModeName = 'srcOver',
      required CapyCanvasBrushConfig capy,
    }) => BrushStudioConfig(
      id: id,
      name: name,
      category: category,
      engine: BrushEngineKind.capycanvas,
      spacing: spacing,
      hardness: hardness,
      pressureSize: pressureSize,
      pressureOpacity: pressureOpacity,
      tiltSize: tiltSize,
      tiltOpacity: tiltOpacity,
      roundness: roundness,
      angle: angle,
      azimuthFollow: azimuthFollow,
      scatter: scatter,
      jitter: jitter,
      stampCount: stampCount,
      flow: flow,
      wetEdges: wetEdges,
      blendModeName: blendModeName,
      capy: capy,
    );

    return [
      preset(
        'cc-g-pen',
        'G-Pen',
        category: 'Pen',
        spacing: 0.1,
        hardness: 0.98,
        pressureSize: 0.9,
        capy: const CapyCanvasBrushConfig(
          paperTexture: CapyPaperTexture.bristolSmooth,
          textureDepth: 0.04,
          taperStartLength: 0.16,
          taperEndLength: 0.2,
          taperTipScale: 0.06,
          taperPressureFree: true,
        ),
      ),
      preset(
        'cc-monoline',
        'Monoline',
        category: 'Pen',
        spacing: 0.1,
        pressureSize: 0.0,
        pressureOpacity: 0.0,
        capy: const CapyCanvasBrushConfig(
          paperTexture: CapyPaperTexture.bristolSmooth,
          textureDepth: 0.03,
          taperStartLength: 0.0,
          taperEndLength: 0.0,
        ),
      ),
      preset(
        'cc-rough-g-pen',
        'Rough G-Pen',
        category: 'Pen',
        spacing: 0.13,
        jitter: 0.12,
        hardness: 0.9,
        capy: const CapyCanvasBrushConfig(
          paperTexture: CapyPaperTexture.mangaKent,
          textureDepth: 0.16,
          taperStartLength: 0.12,
          taperEndLength: 0.17,
        ),
      ),
      preset(
        'cc-blotty-ink',
        'Blotty Ink',
        category: 'Pen',
        spacing: 0.2,
        hardness: 0.55,
        wetEdges: 0.38,
        capy: const CapyCanvasBrushConfig(
          paperTexture: CapyPaperTexture.cottonRag,
          textureDepth: 0.26,
          wetness: 0.32,
          bleed: 0.2,
          edgeDarkening: 0.42,
        ),
      ),
      preset(
        'cc-calligraphy-pen',
        'Calligraphy Pen',
        category: 'Pen',
        spacing: 0.12,
        roundness: 0.28,
        angle: 35.0,
        azimuthFollow: true,
        capy: const CapyCanvasBrushConfig(
          paperTexture: CapyPaperTexture.bristolSmooth,
          taperStartLength: 0.17,
          taperEndLength: 0.2,
          taperTipScale: 0.08,
        ),
      ),
      preset(
        'cc-antique-pen',
        'Antique Pen',
        category: 'Pen',
        spacing: 0.12,
        roundness: 0.22,
        angle: 28.0,
        azimuthFollow: true,
        capy: const CapyCanvasBrushConfig(
          paperTexture: CapyPaperTexture.vellum,
          textureDepth: 0.12,
          taperStartLength: 0.2,
          taperEndLength: 0.24,
        ),
      ),
      preset(
        'cc-realistic-pen',
        'Realistic Pen',
        category: 'Pen',
        spacing: 0.14,
        hardness: 0.86,
        pressureSize: 0.72,
        capy: const CapyCanvasBrushConfig(
          paperTexture: CapyPaperTexture.vellum,
          textureDepth: 0.18,
          taperStartLength: 0.09,
          taperEndLength: 0.14,
        ),
      ),
      preset(
        'cc-wet-ink',
        'Wet Ink',
        category: 'Pen',
        spacing: 0.16,
        hardness: 0.7,
        wetEdges: 0.55,
        capy: const CapyCanvasBrushConfig(
          paperTexture: CapyPaperTexture.cottonRag,
          wetness: 0.48,
          bleed: 0.36,
          edgeDarkening: 0.58,
        ),
      ),
      preset(
        'cc-brushed-ink',
        'Realistic Brushed Ink',
        category: 'Pen',
        spacing: 0.13,
        roundness: 0.48,
        stampCount: 4,
        pressureSize: 0.86,
        tiltSize: 0.28,
        capy: const CapyCanvasBrushConfig(
          paperTexture: CapyPaperTexture.fineCanvas,
          textureDepth: 0.22,
          paintLoad: 0.56,
          taperStartLength: 0.12,
          taperEndLength: 0.18,
        ),
      ),
      preset(
        'cc-marker',
        'Marker',
        category: 'Marker',
        spacing: 0.14,
        roundness: 0.58,
        angle: 30.0,
        flow: 0.7,
        capy: const CapyCanvasBrushConfig(
          paperTexture: CapyPaperTexture.markerPaper,
          textureDepth: 0.08,
          ellipseAxisRatio: 0.58,
        ),
      ),
      preset(
        'cc-pencil',
        'Pencil',
        category: 'Pencil',
        spacing: 0.2,
        hardness: 0.5,
        pressureSize: 0.68,
        tiltSize: 0.55,
        capy: const CapyCanvasBrushConfig(
          paperTexture: CapyPaperTexture.charcoalPaper,
          textureDepth: 0.48,
          tiltShading: 0.5,
        ),
      ),
      preset(
        'cc-pointy-pencil',
        'Pointy Pencil',
        category: 'Pencil',
        spacing: 0.14,
        hardness: 0.78,
        pressureSize: 0.92,
        capy: const CapyCanvasBrushConfig(
          paperTexture: CapyPaperTexture.hotPress,
          textureDepth: 0.18,
          taperTipScale: 0.04,
          tiltShading: 0.34,
        ),
      ),
      preset(
        'cc-shading-pencil',
        'Shading Pencil',
        category: 'Pencil',
        spacing: 0.24,
        hardness: 0.35,
        roundness: 0.54,
        angle: 24.0,
        azimuthFollow: true,
        tiltSize: 0.86,
        pressureOpacity: 0.5,
        capy: const CapyCanvasBrushConfig(
          paperTexture: CapyPaperTexture.charcoalPaper,
          textureDepth: 0.78,
          tiltShading: 0.9,
        ),
      ),
      preset(
        'cc-charcoal',
        'Charcoal',
        category: 'Pastel',
        spacing: 0.2,
        hardness: 0.38,
        jitter: 0.12,
        tiltSize: 0.8,
        capy: const CapyCanvasBrushConfig(
          paperTexture: CapyPaperTexture.charcoalPaper,
          textureDepth: 0.84,
          tiltShading: 0.88,
        ),
      ),
      preset(
        'cc-crayon',
        'Crayon',
        category: 'Pastel',
        spacing: 0.22,
        hardness: 0.56,
        capy: const CapyCanvasBrushConfig(
          paperTexture: CapyPaperTexture.fibrous,
          textureDepth: 0.72,
          tiltShading: 0.64,
        ),
      ),
      preset(
        'cc-chalk',
        'Chalk',
        category: 'Pastel',
        spacing: 0.2,
        hardness: 0.42,
        capy: const CapyCanvasBrushConfig(
          paperTexture: CapyPaperTexture.pastelLaid,
          textureDepth: 0.82,
          tiltShading: 0.76,
        ),
      ),
      preset(
        'cc-pastel-block',
        'Pastel Block',
        category: 'Pastel',
        spacing: 0.25,
        hardness: 0.34,
        roundness: 0.5,
        angle: 35.0,
        azimuthFollow: true,
        tiltSize: 0.86,
        capy: const CapyCanvasBrushConfig(
          paperTexture: CapyPaperTexture.pastelLaid,
          textureDepth: 0.9,
          tiltShading: 0.94,
        ),
      ),
      preset(
        'cc-paintbrush',
        'Paintbrush',
        category: 'Paint',
        spacing: 0.14,
        roundness: 0.78,
        stampCount: 3,
        capy: const CapyCanvasBrushConfig(
          paperTexture: CapyPaperTexture.fineCanvas,
          textureDepth: 0.24,
          paintLoad: 0.62,
        ),
      ),
      preset(
        'cc-bristle-paintbrush',
        'Bristle Paintbrush',
        category: 'Paint',
        spacing: 0.12,
        roundness: 0.58,
        stampCount: 7,
        azimuthFollow: true,
        capy: const CapyCanvasBrushConfig(
          paperTexture: CapyPaperTexture.canvasLinen,
          textureDepth: 0.38,
          paintLoad: 0.78,
          colorPickup: 0.18,
          ellipseAxisRatio: 0.65,
        ),
      ),
      preset(
        'cc-textured-flat',
        'Textured Flat',
        category: 'Paint',
        spacing: 0.16,
        roundness: 0.42,
        angle: 18.0,
        azimuthFollow: true,
        capy: const CapyCanvasBrushConfig(
          paperTexture: CapyPaperTexture.canvasLinen,
          textureDepth: 0.58,
          paintLoad: 0.68,
          ellipseAxisRatio: 0.42,
        ),
      ),
      preset(
        'cc-dry-scumble',
        'Dry Scumble',
        category: 'Paint',
        spacing: 0.22,
        hardness: 0.46,
        jitter: 0.12,
        capy: const CapyCanvasBrushConfig(
          paperTexture: CapyPaperTexture.roughWatercolor,
          textureDepth: 0.86,
          paintLoad: 0.24,
        ),
      ),
      preset(
        'cc-transparent-glaze',
        'Transparent Glaze',
        category: 'Watercolor',
        spacing: 0.17,
        hardness: 0.52,
        flow: 0.52,
        wetEdges: 0.26,
        capy: const CapyCanvasBrushConfig(
          paperTexture: CapyPaperTexture.cottonRag,
          wetness: 0.32,
          bleed: 0.2,
          paintLoad: 0.42,
        ),
      ),
      preset(
        'cc-opaque-gouache',
        'Opaque Gouache',
        category: 'Paint',
        spacing: 0.13,
        hardness: 0.82,
        flow: 0.9,
        capy: const CapyCanvasBrushConfig(
          paperTexture: CapyPaperTexture.coldPress,
          textureDepth: 0.2,
          paintLoad: 0.86,
          spectralMix: true,
        ),
      ),
      preset(
        'cc-multiply-glaze',
        'Multiply Glaze',
        category: 'Paint',
        spacing: 0.16,
        flow: 0.56,
        blendModeName: 'multiply',
        capy: const CapyCanvasBrushConfig(
          paperTexture: CapyPaperTexture.cottonRag,
          wetness: 0.3,
          bleed: 0.22,
          paintLoad: 0.4,
        ),
      ),
      preset(
        'cc-watercolor-wash',
        'Watercolor Wash',
        category: 'Watercolor',
        spacing: 0.16,
        hardness: 0.24,
        wetEdges: 0.68,
        capy: const CapyCanvasBrushConfig(
          paperTexture: CapyPaperTexture.coldPress,
          textureDepth: 0.48,
          wetness: 0.86,
          bleed: 0.72,
          edgeDarkening: 0.68,
          pigmentLift: 0.34,
          spectralMix: true,
        ),
      ),
      preset(
        'cc-wet-watercolor',
        'Wet Watercolor',
        category: 'Watercolor',
        spacing: 0.14,
        hardness: 0.18,
        wetEdges: 0.82,
        capy: const CapyCanvasBrushConfig(
          paperTexture: CapyPaperTexture.roughWatercolor,
          textureDepth: 0.55,
          wetness: 0.96,
          bleed: 0.84,
          edgeDarkening: 0.78,
          pigmentLift: 0.42,
          spectralMix: true,
        ),
      ),
      preset(
        'cc-loaded-oil',
        'Loaded Oil',
        category: 'Oil paint',
        spacing: 0.12,
        roundness: 0.62,
        azimuthFollow: true,
        capy: const CapyCanvasBrushConfig(
          paperTexture: CapyPaperTexture.heavyCanvas,
          textureDepth: 0.54,
          paintLoad: 0.96,
          colorPickup: 0.65,
          spectralMix: true,
          impastoDepth: 0.72,
        ),
      ),
      preset(
        'cc-palette-knife',
        'Palette Knife',
        category: 'Oil paint',
        spacing: 0.11,
        roundness: 0.28,
        angle: 12.0,
        azimuthFollow: true,
        capy: const CapyCanvasBrushConfig(
          paperTexture: CapyPaperTexture.heavyCanvas,
          textureDepth: 0.46,
          paintLoad: 0.84,
          colorPickup: 0.76,
          spectralMix: true,
          impastoDepth: 0.82,
          smudgeStrength: 0.42,
          ellipseAxisRatio: 0.3,
        ),
      ),
      preset(
        'cc-wet-round',
        'Wet Round',
        category: 'Oil paint',
        spacing: 0.13,
        roundness: 0.76,
        azimuthFollow: true,
        capy: const CapyCanvasBrushConfig(
          paperTexture: CapyPaperTexture.canvasLinen,
          wetness: 0.56,
          bleed: 0.3,
          paintLoad: 0.72,
          colorPickup: 0.36,
          spectralMix: true,
          impastoDepth: 0.42,
        ),
      ),
      preset(
        'cc-mixing-brush',
        'Mixing Brush',
        category: 'Oil paint',
        spacing: 0.16,
        hardness: 0.5,
        capy: const CapyCanvasBrushConfig(
          paperTexture: CapyPaperTexture.fineCanvas,
          paintLoad: 0.18,
          colorPickup: 0.88,
          spectralMix: true,
          smudgeStrength: 0.86,
        ),
      ),
      preset(
        'cc-airbrush',
        'Airbrush',
        category: 'Airbrush',
        spacing: 0.09,
        hardness: 0.08,
        pressureSize: 0.4,
        pressureOpacity: 0.52,
        flow: 0.46,
        capy: const CapyCanvasBrushConfig(
          paperTexture: CapyPaperTexture.none,
          taperStartLength: 0.0,
          taperEndLength: 0.0,
        ),
      ),
      preset(
        'cc-spray',
        'Spray',
        category: 'Spray',
        spacing: 0.24,
        hardness: 0.2,
        scatter: 0.42,
        stampCount: 7,
        capy: const CapyCanvasBrushConfig(
          paperTexture: CapyPaperTexture.none,
          taperStartLength: 0.0,
          taperEndLength: 0.0,
        ),
      ),
      preset(
        'cc-eraser',
        'Eraser',
        category: 'Eraser',
        spacing: 0.12,
        hardness: 0.9,
        blendModeName: 'clear',
        capy: const CapyCanvasBrushConfig(
          paperTexture: CapyPaperTexture.none,
          taperStartLength: 0.0,
          taperEndLength: 0.0,
        ),
      ),
      preset(
        'cc-dual-texture',
        'Dual Texture',
        category: 'Texture',
        spacing: 0.2,
        stampCount: 2,
        jitter: 0.08,
        capy: const CapyCanvasBrushConfig(
          paperTexture: CapyPaperTexture.crossHatch,
          textureDepth: 0.82,
          textureScale: 1.6,
        ),
      ),
    ];
  }

  static List<BrushStudioConfig> _allCapyCanvasCatalogPresets() {
    final curated = _capyCanvasDefaultPresets();
    final seenIds = {for (final p in curated) p.id};
    return [
      ...curated,
      for (final entry in CapyPresetCatalog.all)
        if (seenIds.add(entry.id)) entry.toConfig(),
    ];
  }

  static BrushStudioConfig? presetById(String id) {
    for (final preset in builtInPresets) {
      if (preset.id == id) return preset;
    }
    return null;
  }

  static List<BrushStudioConfig> presetsForEngine(BrushEngineKind engine) =>
      builtInPresets.where((p) => p.engine == engine).toList(growable: false);
}
