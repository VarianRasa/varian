import 'dart:ui';
import 'package:flutter/material.dart';
import 'node_payload.dart';
import 'stacki_style.dart';

enum BrushType {
  ink,
  gPen,
  maruPen,
  fudeBrush,
  marker,
  airbrush,
  highlighter,
  calligraphy,
  pencil,
  oilPastel,
  watercolor,
  screentone,
  specialPen,
  eraser,

  // Krita 5 Default Bundle: Basics
  basicOpacity,
  basicFlow,
  basicFlowOpacity,
  basicSize,
  basicDetails,

  // Krita 5 Default Bundle: Pencils, Charcoal & Chalk
  pencilHard,
  pencil4B,
  pencilTilted,
  pencilQuickShade,
  sketchGraphite,
  charcoalSoft,
  chalkGrainy,
  pastelThin,
  waxCrayon,

  // Krita 5 Default Bundle: Inking & Calligraphy
  inkPrecision,
  inkFineliner,
  inkRough,
  inkSumiE,
  quillFeather,

  // Krita 5 Default Bundle: Markers & Airbrush
  markerDry,
  airbrushLinear,

  // Krita 5 Default Bundle: Paint, Bristles & Dry Media
  bristlesDetails,
  bristlesFlatRough,
  bristlesLargeSmooth,
  bristlesGlaze,
  bristlesFlat,
  dryBristles,
  dryBrushing,
  dryRoller,
  dryCreases,

  // Krita 5 Default Bundle: Wet & RGBA Impasto
  wetBristles,
  wetBristlesRough,
  wetPaintPlus,
  wetKnife,
  wetTexturedSoft,
  rgbaImpasto,

  // Krita 5 Default Bundle: Blenders
  blenderRake,
  blenderSmear,

  // Krita 5 Default Bundle: FX, Pixel & Screentone
  fxGlow,
  fxSprayMist,
  fxRainbow,
  pixelArt,
  pixelDither,
  screentoneHatch,

  // Krita 5 Default Bundle: Textures & Stamps
  textureCrackle,
  textureNoise,
  textureSpatter,
  textureFur,
  stampFoliage,
  stampGrass,
  stampSparkles,
  stampClouds,
  stampSpeedLines,
}

extension BrushTypeDisplay on BrushType {
  String get displayLabel => switch (this) {
    BrushType.ink => 'Ink Pen',
    BrushType.gPen => 'Ink-3 G-Pen',
    BrushType.maruPen => 'Maru-Pen (Fine)',
    BrushType.fudeBrush => 'Fude Brush',
    BrushType.marker => 'Marker Chisel',
    BrushType.airbrush => 'Airbrush Soft',
    BrushType.highlighter => 'Highlighter',
    BrushType.calligraphy => 'Calligraphy Nib',
    BrushType.pencil => 'Pencil-2 Sketch',
    BrushType.oilPastel => 'Oil Pastel',
    BrushType.watercolor => 'Watercolor Wash',
    BrushType.screentone => 'Screentone Dots',
    BrushType.specialPen => 'Special Multi-Line',
    BrushType.eraser => 'Eraser Circle',
    BrushType.basicOpacity => 'Basic-2 Opacity',
    BrushType.basicFlow => 'Basic-3 Flow',
    BrushType.basicFlowOpacity => 'Basic-4 Flow Opacity',
    BrushType.basicSize => 'Basic-5 Size',
    BrushType.basicDetails => 'Basic-6 Details',
    BrushType.pencilHard => 'Pencil-1 Hard',
    BrushType.pencil4B => 'Pencil-3 Large 4B',
    BrushType.pencilTilted => 'Pencil-5 Tilted',
    BrushType.pencilQuickShade => 'Pencil-6 Quick Shade',
    BrushType.sketchGraphite => 'Graphite Grainy',
    BrushType.charcoalSoft => 'Charcoal Rock Soft',
    BrushType.chalkGrainy => 'Chalk Grainy',
    BrushType.pastelThin => 'Pastel Texture Thin',
    BrushType.waxCrayon => 'Wax Crayon',
    BrushType.inkPrecision => 'Ink-1 Precision',
    BrushType.inkFineliner => 'Ink-2 Fineliner',
    BrushType.inkRough => 'Ink-4 Pen Rough',
    BrushType.inkSumiE => 'Ink-8 Sumi-e',
    BrushType.quillFeather => 'Quill Feather',
    BrushType.markerDry => 'Marker Dry',
    BrushType.airbrushLinear => 'Airbrush Linear',
    BrushType.bristlesDetails => 'Bristles-1 Details',
    BrushType.bristlesFlatRough => 'Bristles-2 Flat Rough',
    BrushType.bristlesLargeSmooth => 'Bristles-3 Smooth',
    BrushType.bristlesGlaze => 'Bristles-4 Glaze',
    BrushType.bristlesFlat => 'Bristles-5 Flat',
    BrushType.dryBristles => 'Dry Bristles',
    BrushType.dryBrushing => 'Dry Brushing',
    BrushType.dryRoller => 'Dry Roller',
    BrushType.dryCreases => 'Dry Textured Creases',
    BrushType.wetBristles => 'Wet Bristles',
    BrushType.wetBristlesRough => 'Wet Bristles Rough',
    BrushType.wetPaintPlus => 'Wet Paint Plus',
    BrushType.wetKnife => 'Wet Knife',
    BrushType.wetTexturedSoft => 'Wet Textured Soft',
    BrushType.rgbaImpasto => 'RGBA Impasto',
    BrushType.blenderRake => 'Blender Rake',
    BrushType.blenderSmear => 'Blender Smear',
    BrushType.fxGlow => 'FX Glow Sparkle',
    BrushType.fxSprayMist => 'FX Spray Mist',
    BrushType.fxRainbow => 'FX Rainbow',
    BrushType.pixelArt => 'Pixel Art 1px',
    BrushType.pixelDither => 'Pixel Art Dither',
    BrushType.screentoneHatch => 'Screentone Hatch',
    BrushType.textureCrackle => 'Texture Crackle',
    BrushType.textureNoise => 'Texture Noise Cloud',
    BrushType.textureSpatter => 'Texture Spatter',
    BrushType.textureFur => 'Texture Hair / Fur',
    BrushType.stampFoliage => 'Stamp Foliage',
    BrushType.stampGrass => 'Stamp Grass',
    BrushType.stampSparkles => 'Stamp Sparkles',
    BrushType.stampClouds => 'Stamp Clouds',
    BrushType.stampSpeedLines => 'Stamp Speed Lines',
  };
}

enum EraserMode { stroke, segment }

class EraserCutout {
  final Offset position;
  final double radius;

  const EraserCutout({required this.position, required this.radius});

  Map<String, dynamic> toJson() => {
    'x': position.dx,
    'y': position.dy,
    'r': radius,
  };

  factory EraserCutout.fromJson(Map<String, dynamic> json) => EraserCutout(
    position: Offset(
      (json['x'] as num).toDouble(),
      (json['y'] as num).toDouble(),
    ),
    radius: (json['r'] as num).toDouble(),
  );
}

class DrawingPayload extends NodePayload {
  final List<Offset> points;
  final Color strokeColor;
  final double strokeWidth;
  final BrushType brushType;
  final double opacity;
  final bool isSmoothed;
  final List<EraserCutout> cutouts;
  final List<int> controlPointIndices;

  DrawingPayload({
    this.points = const [],
    this.strokeColor = const Color(0xFFF97316), // Retro Signal Orange
    this.strokeWidth = 3.0,
    this.brushType = BrushType.ink,
    this.opacity = 1.0,
    this.isSmoothed = true,
    this.cutouts = const [],
    this.controlPointIndices = const [],
    super.stackiStyle,
  });

  factory DrawingPayload.fromJson(Map<String, dynamic> json) {
    final rawPoints = json['points'] as List<dynamic>? ?? [];
    final rawCutouts = json['cutouts'] as List<dynamic>? ?? [];
    final rawIndices = json['controlPointIndices'] as List<dynamic>? ?? [];
    final brushName = json['brushType'] as String? ?? 'ink';
    return DrawingPayload(
      points: rawPoints
          .map(
            (p) =>
                Offset((p['x'] as num).toDouble(), (p['y'] as num).toDouble()),
          )
          .toList(),
      strokeColor: Color((json['strokeColor'] as num?)?.toInt() ?? 0xFF6366F1),
      strokeWidth: (json['strokeWidth'] as num?)?.toDouble() ?? 3.0,
      brushType: BrushType.values.firstWhere(
        (b) => b.name == brushName,
        orElse: () => BrushType.ink,
      ),
      opacity: (json['opacity'] as num?)?.toDouble() ?? 1.0,
      isSmoothed: json['isSmoothed'] as bool? ?? true,
      cutouts: rawCutouts
          .map((c) => EraserCutout.fromJson(c as Map<String, dynamic>))
          .toList(),
      controlPointIndices: rawIndices.map((i) => (i as num).toInt()).toList(),
      stackiStyle: NodePayload.readStackiStyle(json['stackiStyle']),
    );
  }

  @override
  Map<String, dynamic> toJson() => {
    'points': points.map((p) => {'x': p.dx, 'y': p.dy}).toList(),
    'strokeColor': strokeColor.toARGB32(),
    'strokeWidth': strokeWidth,
    'brushType': brushType.name,
    'opacity': opacity,
    'isSmoothed': isSmoothed,
    'cutouts': cutouts.map((c) => c.toJson()).toList(),
    'controlPointIndices': controlPointIndices,
    if (stackiStyle != null) 'stackiStyle': stackiStyle!.toJson(),
  };

  @override
  DrawingPayload clone() => DrawingPayload(
    points: List.of(points),
    strokeColor: strokeColor,
    strokeWidth: strokeWidth,
    brushType: brushType,
    opacity: opacity,
    isSmoothed: isSmoothed,
    cutouts: List.of(cutouts),
    controlPointIndices: List.of(controlPointIndices),
    stackiStyle: stackiStyle,
  );

  @override
  DrawingPayload withStackiStyle(StackiStyle style) =>
      copyWith(stackiStyle: style);

  DrawingPayload copyWith({
    List<Offset>? points,
    Color? strokeColor,
    double? strokeWidth,
    BrushType? brushType,
    double? opacity,
    bool? isSmoothed,
    List<EraserCutout>? cutouts,
    List<int>? controlPointIndices,
    StackiStyle? stackiStyle,
  }) {
    return DrawingPayload(
      points: points ?? this.points,
      strokeColor: strokeColor ?? this.strokeColor,
      strokeWidth: strokeWidth ?? this.strokeWidth,
      brushType: brushType ?? this.brushType,
      opacity: opacity ?? this.opacity,
      isSmoothed: isSmoothed ?? this.isSmoothed,
      cutouts: cutouts ?? this.cutouts,
      controlPointIndices: controlPointIndices ?? this.controlPointIndices,
      stackiStyle: stackiStyle ?? this.stackiStyle,
    );
  }
}
