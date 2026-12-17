import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/domain/models/drawing_payload.dart';

/// Krita 5 open-source default bundle categories (derived from KDE Krita's
/// default resource bundle and David Revoy's Brushkit taxonomy).
enum KritaBrushFamily {
  basic,
  pencil,
  ink,
  marker,
  bristle,
  wet,
  blender,
  fx,
  texture,
  stamp,
  eraser,
  fill,
}

extension KritaBrushFamilyDisplay on KritaBrushFamily {
  String get label => switch (this) {
    KritaBrushFamily.basic => 'Basic',
    KritaBrushFamily.pencil => 'Pencil & Dry',
    KritaBrushFamily.ink => 'Inking',
    KritaBrushFamily.marker => 'Marker & Air',
    KritaBrushFamily.bristle => 'Paint & Bristles',
    KritaBrushFamily.wet => 'Wet & Impasto',
    KritaBrushFamily.blender => 'Blenders',
    KritaBrushFamily.fx => 'FX & Pixel',
    KritaBrushFamily.texture => 'Textures',
    KritaBrushFamily.stamp => 'Stamps',
    KritaBrushFamily.eraser => 'Erasers',
    KritaBrushFamily.fill => 'Fill',
  };
}

/// Shared metadata descriptor pairing Krita preset names, families, and
/// rendering traits across both Canvas Freehand (`BrushType`) and Paper
/// Studio (`StudioBrushCategory`).
class KritaBrushPreset {
  final StudioBrushCategory studioBrush;
  final BrushType? canvasBrush;
  final String label;
  final KritaBrushFamily family;
  final String kritaEngineTag;

  const KritaBrushPreset({
    required this.studioBrush,
    required this.canvasBrush,
    required this.label,
    required this.family,
    required this.kritaEngineTag,
  });

  bool matchesQuery(String query) {
    if (query.isEmpty) return true;
    final lower = query.toLowerCase();
    return label.toLowerCase().contains(lower) ||
        kritaEngineTag.toLowerCase().contains(lower) ||
        family.label.toLowerCase().contains(lower);
  }
}

/// Complete open-source Krita 5 default brush preset library mapped uniformly
/// to both Drawing Studio engines.
abstract final class KritaBrushCatalog {
  static const List<KritaBrushPreset> presets = [
    // Basics (b)
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.inkPen,
      canvasBrush: BrushType.ink,
      label: 'Basic-1',
      family: KritaBrushFamily.basic,
      kritaEngineTag: 'b) Basic-1',
    ),
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.basicOpacity,
      canvasBrush: BrushType.basicOpacity,
      label: 'Basic-2 Opacity',
      family: KritaBrushFamily.basic,
      kritaEngineTag: 'b) Basic-2_Opacity',
    ),
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.basicFlow,
      canvasBrush: BrushType.basicFlow,
      label: 'Basic-3 Flow',
      family: KritaBrushFamily.basic,
      kritaEngineTag: 'b) Basic-3_Flow',
    ),
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.basicFlowOpacity,
      canvasBrush: BrushType.basicFlowOpacity,
      label: 'Basic-4 Flow Opacity',
      family: KritaBrushFamily.basic,
      kritaEngineTag: 'b) Basic-4_Flow_Opacity',
    ),
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.basicSize,
      canvasBrush: BrushType.basicSize,
      label: 'Basic-5 Size',
      family: KritaBrushFamily.basic,
      kritaEngineTag: 'b) Basic-5_Size',
    ),
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.basicDetails,
      canvasBrush: BrushType.basicDetails,
      label: 'Basic-6 Details',
      family: KritaBrushFamily.basic,
      kritaEngineTag: 'b) Basic-6_Details',
    ),

    // Pencils, Charcoal, Chalk & Crayon (c, h)
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.pencilHard,
      canvasBrush: BrushType.pencilHard,
      label: 'Pencil-1 Hard',
      family: KritaBrushFamily.pencil,
      kritaEngineTag: 'c) Pencil-1_Hard',
    ),
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.pencilRough,
      canvasBrush: BrushType.pencil,
      label: 'Pencil-2 Sketch',
      family: KritaBrushFamily.pencil,
      kritaEngineTag: 'c) Pencil-2',
    ),
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.pencil4B,
      canvasBrush: BrushType.pencil4B,
      label: 'Pencil-3 Large 4B',
      family: KritaBrushFamily.pencil,
      kritaEngineTag: 'c) Pencil-3_Large_4B',
    ),
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.pencilTilted,
      canvasBrush: BrushType.pencilTilted,
      label: 'Pencil-5 Tilted',
      family: KritaBrushFamily.pencil,
      kritaEngineTag: 'c) Pencil-5_Tilted',
    ),
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.pencilQuickShade,
      canvasBrush: BrushType.pencilQuickShade,
      label: 'Pencil-6 Quick Shade',
      family: KritaBrushFamily.pencil,
      kritaEngineTag: 'c) Pencil-6_Quick_Shade',
    ),
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.sketchGraphite,
      canvasBrush: BrushType.sketchGraphite,
      label: 'Graphite Grainy',
      family: KritaBrushFamily.pencil,
      kritaEngineTag: 'Sketch Graphite',
    ),
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.charcoalSoft,
      canvasBrush: BrushType.charcoalSoft,
      label: 'Charcoal Rock Soft',
      family: KritaBrushFamily.pencil,
      kritaEngineTag: 'h) Charcoal_Rock_Soft',
    ),
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.chalkGrainy,
      canvasBrush: BrushType.chalkGrainy,
      label: 'Chalk Grainy',
      family: KritaBrushFamily.pencil,
      kritaEngineTag: 'h) Chalk_Grainy',
    ),
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.pastelThin,
      canvasBrush: BrushType.pastelThin,
      label: 'Pastel Texture Thin',
      family: KritaBrushFamily.pencil,
      kritaEngineTag: 'Pastel Texture',
    ),
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.waxCrayon,
      canvasBrush: BrushType.waxCrayon,
      label: 'Wax Crayon',
      family: KritaBrushFamily.pencil,
      kritaEngineTag: 'Wax Crayon',
    ),
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.oilPastel,
      canvasBrush: BrushType.oilPastel,
      label: 'Oil Pastel',
      family: KritaBrushFamily.pencil,
      kritaEngineTag: 'Oil Pastel',
    ),

    // Inking & Calligraphy (d)
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.inkPrecision,
      canvasBrush: BrushType.inkPrecision,
      label: 'Ink-1 Precision',
      family: KritaBrushFamily.ink,
      kritaEngineTag: 'd) Ink-1_Precision',
    ),
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.inkFineliner,
      canvasBrush: BrushType.inkFineliner,
      label: 'Ink-2 Fineliner',
      family: KritaBrushFamily.ink,
      kritaEngineTag: 'd) Ink-2_Fineliner',
    ),
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.gPen,
      canvasBrush: BrushType.gPen,
      label: 'Ink-3 G-Pen',
      family: KritaBrushFamily.ink,
      kritaEngineTag: 'd) Ink-3_Gpen',
    ),
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.inkRough,
      canvasBrush: BrushType.inkRough,
      label: 'Ink-4 Pen Rough',
      family: KritaBrushFamily.ink,
      kritaEngineTag: 'd) Ink-4_Pen_Rough',
    ),
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.fudeBrush,
      canvasBrush: BrushType.fudeBrush,
      label: 'Ink-7 Brush Rough',
      family: KritaBrushFamily.ink,
      kritaEngineTag: 'd) Ink-7_Brush_Rough',
    ),
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.inkSumiE,
      canvasBrush: BrushType.inkSumiE,
      label: 'Ink-8 Sumi-e',
      family: KritaBrushFamily.ink,
      kritaEngineTag: 'd) Ink-8_Sumi-e',
    ),
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.maruPen,
      canvasBrush: BrushType.maruPen,
      label: 'Maru-Pen (Fine)',
      family: KritaBrushFamily.ink,
      kritaEngineTag: 'Manga Maru-Pen',
    ),
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.calligraphyNib,
      canvasBrush: BrushType.calligraphy,
      label: 'Calligraphy Nib',
      family: KritaBrushFamily.ink,
      kritaEngineTag: 'Calligraphy',
    ),
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.quillFeather,
      canvasBrush: BrushType.quillFeather,
      label: 'Quill Feather',
      family: KritaBrushFamily.ink,
      kritaEngineTag: 'Quill Ink',
    ),
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.specialPen,
      canvasBrush: BrushType.specialPen,
      label: 'Special Multi-Line',
      family: KritaBrushFamily.ink,
      kritaEngineTag: 'Ribbon Multiline',
    ),

    // Markers & Airbrush (e)
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.marker,
      canvasBrush: BrushType.marker,
      label: 'Marker Chisel',
      family: KritaBrushFamily.marker,
      kritaEngineTag: 'e) Marker_Details',
    ),
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.markerDry,
      canvasBrush: BrushType.markerDry,
      label: 'Marker Dry',
      family: KritaBrushFamily.marker,
      kritaEngineTag: 'e) Marker_Dry',
    ),
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.highlighter,
      canvasBrush: BrushType.highlighter,
      label: 'Highlighter',
      family: KritaBrushFamily.marker,
      kritaEngineTag: 'Highlighter Chisel',
    ),
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.airbrush,
      canvasBrush: BrushType.airbrush,
      label: 'Airbrush Soft',
      family: KritaBrushFamily.marker,
      kritaEngineTag: 'e) Airbrush_Soft',
    ),
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.airbrushLinear,
      canvasBrush: BrushType.airbrushLinear,
      label: 'Airbrush Linear',
      family: KritaBrushFamily.marker,
      kritaEngineTag: 'e) Airbrush_Linear',
    ),

    // Paint, Bristles & Dry (f, g)
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.bristlesDetails,
      canvasBrush: BrushType.bristlesDetails,
      label: 'Bristles-1 Details',
      family: KritaBrushFamily.bristle,
      kritaEngineTag: 'f) Bristles-1_Details',
    ),
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.bristlesFlatRough,
      canvasBrush: BrushType.bristlesFlatRough,
      label: 'Bristles-2 Flat Rough',
      family: KritaBrushFamily.bristle,
      kritaEngineTag: 'f) Bristles-2_Flat_rough',
    ),
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.bristlesLargeSmooth,
      canvasBrush: BrushType.bristlesLargeSmooth,
      label: 'Bristles-3 Smooth',
      family: KritaBrushFamily.bristle,
      kritaEngineTag: 'f) Bristles-3_Large_smooth',
    ),
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.bristlesGlaze,
      canvasBrush: BrushType.bristlesGlaze,
      label: 'Bristles-4 Glaze',
      family: KritaBrushFamily.bristle,
      kritaEngineTag: 'f) Bristles-4_Glaze',
    ),
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.bristlesFlat,
      canvasBrush: BrushType.bristlesFlat,
      label: 'Bristles-5 Flat',
      family: KritaBrushFamily.bristle,
      kritaEngineTag: 'f) Bristles-5_Flat',
    ),
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.dryBristles,
      canvasBrush: BrushType.dryBristles,
      label: 'Dry Bristles',
      family: KritaBrushFamily.bristle,
      kritaEngineTag: 'g) Dry_Bristles',
    ),
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.dryBrushing,
      canvasBrush: BrushType.dryBrushing,
      label: 'Dry Brushing',
      family: KritaBrushFamily.bristle,
      kritaEngineTag: 'g) Dry_Brushing',
    ),
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.dryRoller,
      canvasBrush: BrushType.dryRoller,
      label: 'Dry Roller',
      family: KritaBrushFamily.bristle,
      kritaEngineTag: 'g) Dry_Roller',
    ),
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.dryCreases,
      canvasBrush: BrushType.dryCreases,
      label: 'Dry Textured Creases',
      family: KritaBrushFamily.bristle,
      kritaEngineTag: 'g) Dry_Textured_Creases',
    ),

    // Wet, Watercolor & RGBA Impasto (i, RGBA)
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.watercolor,
      canvasBrush: BrushType.watercolor,
      label: 'Watercolor Wash',
      family: KritaBrushFamily.wet,
      kritaEngineTag: 'j) Watercolour_Fringe',
    ),
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.wetBristles,
      canvasBrush: BrushType.wetBristles,
      label: 'Wet Bristles',
      family: KritaBrushFamily.wet,
      kritaEngineTag: 'i) Wet_Bristles',
    ),
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.wetBristlesRough,
      canvasBrush: BrushType.wetBristlesRough,
      label: 'Wet Bristles Rough',
      family: KritaBrushFamily.wet,
      kritaEngineTag: 'i) Wet_Bristles_Rough',
    ),
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.wetPaintPlus,
      canvasBrush: BrushType.wetPaintPlus,
      label: 'Wet Paint Plus',
      family: KritaBrushFamily.wet,
      kritaEngineTag: 'i) Wet_Paint_Plus',
    ),
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.wetKnife,
      canvasBrush: BrushType.wetKnife,
      label: 'Wet Knife',
      family: KritaBrushFamily.wet,
      kritaEngineTag: 'i) Wet_Knife',
    ),
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.wetTexturedSoft,
      canvasBrush: BrushType.wetTexturedSoft,
      label: 'Wet Textured Soft',
      family: KritaBrushFamily.wet,
      kritaEngineTag: 'i) Wet_Textured_Soft',
    ),
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.rgbaImpasto,
      canvasBrush: BrushType.rgbaImpasto,
      label: 'RGBA Impasto',
      family: KritaBrushFamily.wet,
      kritaEngineTag: 'RGBA_01_Impasto',
    ),

    // Blenders & Smudge (k)
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.smudge,
      canvasBrush: BrushType.blenderSmear,
      label: 'Blender Basic',
      family: KritaBrushFamily.blender,
      kritaEngineTag: 'k) Blender_Basic',
    ),
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.blurTool,
      canvasBrush: null,
      label: 'Blender Blur',
      family: KritaBrushFamily.blender,
      kritaEngineTag: 'k) Blender_Blur',
    ),
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.blenderRake,
      canvasBrush: BrushType.blenderRake,
      label: 'Blender Rake',
      family: KritaBrushFamily.blender,
      kritaEngineTag: 'k) Blender_Rake',
    ),
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.blenderSmear,
      canvasBrush: null,
      label: 'Blender Smear',
      family: KritaBrushFamily.blender,
      kritaEngineTag: 'k) Blender_Smear',
    ),
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.blenderKnife,
      canvasBrush: null,
      label: 'Blender Knife',
      family: KritaBrushFamily.blender,
      kritaEngineTag: 'k) Blender_Knife',
    ),
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.blenderTissue,
      canvasBrush: null,
      label: 'Blender Tissue',
      family: KritaBrushFamily.blender,
      kritaEngineTag: 'k) Blender_Tissue',
    ),

    // FX, Pixel & Halftone (l, j)
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.fxGlow,
      canvasBrush: BrushType.fxGlow,
      label: 'FX Glow Sparkle',
      family: KritaBrushFamily.fx,
      kritaEngineTag: 'l) FX_Glow',
    ),
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.fxSprayMist,
      canvasBrush: BrushType.fxSprayMist,
      label: 'FX Spray Mist',
      family: KritaBrushFamily.fx,
      kritaEngineTag: 'l) FX_Spray_Mist',
    ),
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.fxRainbow,
      canvasBrush: BrushType.fxRainbow,
      label: 'FX Rainbow',
      family: KritaBrushFamily.fx,
      kritaEngineTag: 'l) FX_Rainbow',
    ),
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.pixelArt,
      canvasBrush: BrushType.pixelArt,
      label: 'Pixel Art 1px',
      family: KritaBrushFamily.fx,
      kritaEngineTag: 'j) Pixel_Art',
    ),
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.pixelDither,
      canvasBrush: BrushType.pixelDither,
      label: 'Pixel Art Dither',
      family: KritaBrushFamily.fx,
      kritaEngineTag: 'j) Pixel_Art_Dither',
    ),
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.screentoneBrush,
      canvasBrush: BrushType.screentone,
      label: 'Screentone Dots',
      family: KritaBrushFamily.fx,
      kritaEngineTag: 'Screentone Dots',
    ),
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.screentoneHatch,
      canvasBrush: BrushType.screentoneHatch,
      label: 'Screentone Hatch',
      family: KritaBrushFamily.fx,
      kritaEngineTag: 'Screentone Hatch',
    ),

    // Textures & Stamps (u, stamp)
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.textureCrackle,
      canvasBrush: BrushType.textureCrackle,
      label: 'Texture Crackle',
      family: KritaBrushFamily.texture,
      kritaEngineTag: 'u) Texture_Crackle',
    ),
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.textureNoise,
      canvasBrush: BrushType.textureNoise,
      label: 'Texture Noise Cloud',
      family: KritaBrushFamily.texture,
      kritaEngineTag: 'u) Texture_Noise',
    ),
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.textureSpatter,
      canvasBrush: BrushType.textureSpatter,
      label: 'Texture Spatter',
      family: KritaBrushFamily.texture,
      kritaEngineTag: 'u) Texture_Spatter',
    ),
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.textureFur,
      canvasBrush: BrushType.textureFur,
      label: 'Texture Hair / Fur',
      family: KritaBrushFamily.texture,
      kritaEngineTag: 'u) Texture_Hair',
    ),
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.stampFoliage,
      canvasBrush: BrushType.stampFoliage,
      label: 'Stamp Foliage',
      family: KritaBrushFamily.stamp,
      kritaEngineTag: 'y) Stamp_Foliage',
    ),
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.stampGrass,
      canvasBrush: BrushType.stampGrass,
      label: 'Stamp Grass',
      family: KritaBrushFamily.stamp,
      kritaEngineTag: 'y) Stamp_Grass',
    ),
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.stampSparkles,
      canvasBrush: BrushType.stampSparkles,
      label: 'Stamp Sparkles',
      family: KritaBrushFamily.stamp,
      kritaEngineTag: 'y) Stamp_Sparkles',
    ),
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.stampClouds,
      canvasBrush: BrushType.stampClouds,
      label: 'Stamp Clouds',
      family: KritaBrushFamily.stamp,
      kritaEngineTag: 'y) Stamp_Clouds',
    ),
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.stampSpeedLines,
      canvasBrush: BrushType.stampSpeedLines,
      label: 'Stamp Speed Lines',
      family: KritaBrushFamily.stamp,
      kritaEngineTag: 'y) Stamp_Speed_Lines',
    ),

    // Erasers & Fill (a)
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.eraserHard,
      canvasBrush: BrushType.eraser,
      label: 'Eraser Circle',
      family: KritaBrushFamily.eraser,
      kritaEngineTag: 'a) Eraser_Circle',
    ),
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.eraserSoft,
      canvasBrush: null,
      label: 'Eraser Soft',
      family: KritaBrushFamily.eraser,
      kritaEngineTag: 'a) Eraser_Soft',
    ),
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.eraserKneaded,
      canvasBrush: null,
      label: 'Eraser Kneaded',
      family: KritaBrushFamily.eraser,
      kritaEngineTag: 'a) Eraser_Kneaded',
    ),
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.eraserVector,
      canvasBrush: null,
      label: 'Eraser Vector',
      family: KritaBrushFamily.eraser,
      kritaEngineTag: 'a) Eraser_Vector',
    ),
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.bucketFill,
      canvasBrush: null,
      label: 'Bucket Fill',
      family: KritaBrushFamily.fill,
      kritaEngineTag: 'Fill Bucket',
    ),
    KritaBrushPreset(
      studioBrush: StudioBrushCategory.lassoFill,
      canvasBrush: null,
      label: 'Lasso Fill',
      family: KritaBrushFamily.fill,
      kritaEngineTag: 'Lasso Fill',
    ),
  ];

  static final Map<StudioBrushCategory, KritaBrushPreset> _byStudio = {
    for (final p in presets) p.studioBrush: p,
  };

  static final Map<BrushType, KritaBrushPreset> _byCanvas = {
    for (final p in presets)
      if (p.canvasBrush != null) p.canvasBrush!: p,
  };

  static KritaBrushPreset? forStudioBrush(StudioBrushCategory brush) =>
      _byStudio[brush];

  static KritaBrushPreset? forCanvasBrush(BrushType brush) => _byCanvas[brush];

  static String studioLabel(StudioBrushCategory brush) =>
      _byStudio[brush]?.label ?? brush.name;

  static KritaBrushFamily studioFamily(StudioBrushCategory brush) =>
      _byStudio[brush]?.family ?? KritaBrushFamily.basic;

  static KritaBrushFamily canvasFamily(BrushType brush) =>
      _byCanvas[brush]?.family ?? KritaBrushFamily.basic;

  static bool isStudioEraser(StudioBrushCategory brush) =>
      brush == StudioBrushCategory.eraserHard ||
      brush == StudioBrushCategory.eraserSoft ||
      brush == StudioBrushCategory.eraserKneaded ||
      brush == StudioBrushCategory.eraserVector;

  static bool isStudioBlender(StudioBrushCategory brush) =>
      brush == StudioBrushCategory.smudge ||
      brush == StudioBrushCategory.blurTool ||
      brush == StudioBrushCategory.blenderRake ||
      brush == StudioBrushCategory.blenderSmear ||
      brush == StudioBrushCategory.blenderKnife ||
      brush == StudioBrushCategory.blenderTissue;

  static bool isSoftRasterBrush(StudioBrushCategory brush) =>
      brush == StudioBrushCategory.airbrush ||
      brush == StudioBrushCategory.airbrushLinear ||
      brush == StudioBrushCategory.watercolor ||
      brush == StudioBrushCategory.wetBristles ||
      brush == StudioBrushCategory.wetPaintPlus ||
      brush == StudioBrushCategory.wetTexturedSoft ||
      brush == StudioBrushCategory.charcoalSoft ||
      brush == StudioBrushCategory.eraserSoft ||
      brush == StudioBrushCategory.eraserKneaded ||
      brush == StudioBrushCategory.fxGlow;

  static List<BrushType> get canvasBrushes => [
    for (final p in presets)
      if (p.canvasBrush != null) p.canvasBrush!,
  ];

  static StudioBrushCategory toStudioBrush(BrushType brush) =>
      _byCanvas[brush]?.studioBrush ?? StudioBrushCategory.inkPen;

  /// Top families visible as category tabs in Canvas Freehand studio.
  static const List<KritaBrushFamily> canvasFamilies = [
    KritaBrushFamily.basic,
    KritaBrushFamily.pencil,
    KritaBrushFamily.ink,
    KritaBrushFamily.marker,
    KritaBrushFamily.bristle,
    KritaBrushFamily.wet,
    KritaBrushFamily.blender,
    KritaBrushFamily.fx,
    KritaBrushFamily.texture,
    KritaBrushFamily.stamp,
    KritaBrushFamily.eraser,
  ];

  /// All families visible as category tabs in Paper Studio.
  static const List<KritaBrushFamily> studioFamilies = KritaBrushFamily.values;
}
