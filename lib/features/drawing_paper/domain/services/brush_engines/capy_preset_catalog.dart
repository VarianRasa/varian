import '../../models/brush_engine_config.dart';

/// Complete 141-entry mapping matching upstream `capyatelier/capycanvas`
/// `DefaultBrushPreset` discriminants compiled into `capycanvas_bridge.wasm`
/// and `varian_capycanvas_bridge.dll`.
class CapyPresetEntry {
  final int discriminant;
  final String id;
  final String name;
  final String category;

  const CapyPresetEntry({
    required this.discriminant,
    required this.id,
    required this.name,
    required this.category,
  });

  BrushStudioConfig toConfig() {
    final isEraser = category == 'Erasers';
    final isWet = category == 'Watercolor' || category == 'Oil & Acrylic';
    final isBlender = category == 'Blenders';
    final isPencil = category == 'Pencils';
    final isTexture = category == 'Texture';
    final isInk = category == 'Ink & Pens';
    return BrushStudioConfig(
      id: id,
      name: name,
      author: 'CapyCanvas',
      category: category,
      engine: BrushEngineKind.capycanvas,
      spacing: isInk ? 0.10 : (isBlender ? 0.12 : 0.16),
      hardness: isInk ? 0.94 : (isPencil ? 0.72 : (isWet ? 0.45 : 0.78)),
      flow: isEraser ? 1.0 : (isWet ? 0.62 : (isBlender ? 0.55 : 0.92)),
      pressureSize: isInk ? 0.85 : (isPencil ? 0.65 : 0.75),
      pressureOpacity: isPencil ? 0.45 : (isWet ? 0.35 : 0.18),
      wetEdges: isWet ? 0.48 : 0.0,
      blendModeName: isEraser ? 'clear' : 'srcOver',
      capy: CapyCanvasBrushConfig(
        paperTexture: isPencil
            ? CapyPaperTexture.charcoalPaper
            : (isWet
                  ? CapyPaperTexture.coldPress
                  : (isTexture
                        ? CapyPaperTexture.crossHatch
                        : CapyPaperTexture.bristolSmooth)),
        textureDepth: isPencil ? 0.58 : (isTexture ? 0.72 : 0.18),
        taperStartLength: isInk ? 0.16 : 0.08,
        taperEndLength: isInk ? 0.18 : 0.08,
        taperTipScale: isInk ? 0.12 : 0.35,
      ),
    );
  }
}

abstract final class CapyPresetCatalog {
  static const List<CapyPresetEntry> all = <CapyPresetEntry>[
    CapyPresetEntry(
      discriminant: 1,
      id: 'cc-g-pen',
      name: 'G-Pen',
      category: 'Ink & Pens',
    ),
    CapyPresetEntry(
      discriminant: 2,
      id: 'cc-pencil',
      name: 'Pencil',
      category: 'Pencils',
    ),
    CapyPresetEntry(
      discriminant: 3,
      id: 'cc-eraser',
      name: 'Eraser',
      category: 'Erasers',
    ),
    CapyPresetEntry(
      discriminant: 4,
      id: 'cc-paintbrush',
      name: 'Paintbrush',
      category: 'Oil & Acrylic',
    ),
    CapyPresetEntry(
      discriminant: 5,
      id: 'cc-airbrush',
      name: 'Airbrush',
      category: 'Airbrush & Spray',
    ),
    CapyPresetEntry(
      discriminant: 6,
      id: 'cc-chalk',
      name: 'Chalk',
      category: 'Pencils',
    ),
    CapyPresetEntry(
      discriminant: 7,
      id: 'cc-marker',
      name: 'Marker',
      category: 'Markers',
    ),
    CapyPresetEntry(
      discriminant: 8,
      id: 'cc-spray',
      name: 'Spray',
      category: 'Airbrush & Spray',
    ),
    CapyPresetEntry(
      discriminant: 9,
      id: 'cc-dual-texture',
      name: 'Dual Texture',
      category: 'Texture',
    ),
    CapyPresetEntry(
      discriminant: 10,
      id: 'cc-smudge',
      name: 'Smudge',
      category: 'Blenders',
    ),
    CapyPresetEntry(
      discriminant: 11,
      id: 'cc-wet-round',
      name: 'Wet Round',
      category: 'Watercolor',
    ),
    CapyPresetEntry(
      discriminant: 12,
      id: 'cc-liquify-push',
      name: 'Liquify Push',
      category: 'Liquify',
    ),
    CapyPresetEntry(
      discriminant: 13,
      id: 'cc-liquify-twirl',
      name: 'Liquify Twirl',
      category: 'Liquify',
    ),
    CapyPresetEntry(
      discriminant: 14,
      id: 'cc-multiply-glaze',
      name: 'Multiply Glaze',
      category: 'Watercolor',
    ),
    CapyPresetEntry(
      discriminant: 15,
      id: 'cc-textured-flat',
      name: 'Textured Flat',
      category: 'Oil & Acrylic',
    ),
    CapyPresetEntry(
      discriminant: 16,
      id: 'cc-dry-scumble',
      name: 'Dry Scumble',
      category: 'Texture',
    ),
    CapyPresetEntry(
      discriminant: 17,
      id: 'cc-pastel-block',
      name: 'Pastel Block',
      category: 'Pencils',
    ),
    CapyPresetEntry(
      discriminant: 18,
      id: 'cc-transparent-glaze',
      name: 'Transparent Glaze',
      category: 'Watercolor',
    ),
    CapyPresetEntry(
      discriminant: 19,
      id: 'cc-opaque-gouache',
      name: 'Opaque Gouache',
      category: 'Oil & Acrylic',
    ),
    CapyPresetEntry(
      discriminant: 20,
      id: 'cc-watercolor-wash',
      name: 'Watercolor Wash',
      category: 'Watercolor',
    ),
    CapyPresetEntry(
      discriminant: 21,
      id: 'cc-wet-watercolor',
      name: 'Wet Watercolor',
      category: 'Watercolor',
    ),
    CapyPresetEntry(
      discriminant: 22,
      id: 'cc-loaded-oil',
      name: 'Loaded Oil',
      category: 'Oil & Acrylic',
    ),
    CapyPresetEntry(
      discriminant: 23,
      id: 'cc-palette-knife',
      name: 'Palette Knife',
      category: 'Oil & Acrylic',
    ),
    CapyPresetEntry(
      discriminant: 24,
      id: 'cc-natural-blender',
      name: 'Natural Blender',
      category: 'Blenders',
    ),
    CapyPresetEntry(
      discriminant: 25,
      id: 'cc-pointy-pencil',
      name: 'Pointy Pencil',
      category: 'Pencils',
    ),
    CapyPresetEntry(
      discriminant: 26,
      id: 'cc-shading-pencil',
      name: 'Shading Pencil',
      category: 'Pencils',
    ),
    CapyPresetEntry(
      discriminant: 27,
      id: 'cc-charcoal',
      name: 'Charcoal',
      category: 'Pencils',
    ),
    CapyPresetEntry(
      discriminant: 28,
      id: 'cc-rough-g-pen',
      name: 'Rough G-Pen',
      category: 'Ink & Pens',
    ),
    CapyPresetEntry(
      discriminant: 29,
      id: 'cc-calligraphy-pen',
      name: 'Calligraphy Pen',
      category: 'Ink & Pens',
    ),
    CapyPresetEntry(
      discriminant: 30,
      id: 'cc-antique-pen',
      name: 'Antique Pen',
      category: 'Ink & Pens',
    ),
    CapyPresetEntry(
      discriminant: 31,
      id: 'cc-realistic-pen',
      name: 'Realistic Pen',
      category: 'Ink & Pens',
    ),
    CapyPresetEntry(
      discriminant: 32,
      id: 'cc-wet-ink',
      name: 'Wet Ink',
      category: 'Ink & Pens',
    ),
    CapyPresetEntry(
      discriminant: 33,
      id: 'cc-blotty-ink',
      name: 'Blotty Ink',
      category: 'Ink & Pens',
    ),
    CapyPresetEntry(
      discriminant: 34,
      id: 'cc-brushed-ink',
      name: 'Brushed Ink',
      category: 'Ink & Pens',
    ),
    CapyPresetEntry(
      discriminant: 35,
      id: 'cc-bristle-paintbrush',
      name: 'Bristle Paintbrush',
      category: 'Oil & Acrylic',
    ),
    CapyPresetEntry(
      discriminant: 36,
      id: 'cc-liquify-twirl-cw',
      name: 'Liquify Twirl CW',
      category: 'Liquify',
    ),
    CapyPresetEntry(
      discriminant: 37,
      id: 'cc-liquify-pinch',
      name: 'Liquify Pinch',
      category: 'Liquify',
    ),
    CapyPresetEntry(
      discriminant: 38,
      id: 'cc-liquify-expand',
      name: 'Liquify Expand',
      category: 'Liquify',
    ),
    CapyPresetEntry(
      discriminant: 39,
      id: 'cc-liquify-crystals',
      name: 'Liquify Crystals',
      category: 'Liquify',
    ),
    CapyPresetEntry(
      discriminant: 40,
      id: 'cc-clone-stamp',
      name: 'Clone Stamp',
      category: 'Retouch',
    ),
    CapyPresetEntry(
      discriminant: 41,
      id: 'cc-healing-brush',
      name: 'Healing Brush',
      category: 'Retouch',
    ),
    CapyPresetEntry(
      discriminant: 42,
      id: 'cc-spot-healing',
      name: 'Spot Healing Brush',
      category: 'Retouch',
    ),
    CapyPresetEntry(
      discriminant: 43,
      id: 'cc-crayon',
      name: 'Crayon',
      category: 'Pencils',
    ),
    CapyPresetEntry(
      discriminant: 44,
      id: 'cc-monoline',
      name: 'Monoline',
      category: 'Ink & Pens',
    ),
    CapyPresetEntry(
      discriminant: 45,
      id: 'cc-soft-blender',
      name: 'Soft Blender',
      category: 'Blenders',
    ),
    CapyPresetEntry(
      discriminant: 46,
      id: 'cc-blur',
      name: 'Blur',
      category: 'Blenders',
    ),
    CapyPresetEntry(
      discriminant: 47,
      id: 'cc-bristle-blender',
      name: 'Bristle Blender',
      category: 'Blenders',
    ),
    CapyPresetEntry(
      discriminant: 48,
      id: 'cc-grainy-blender',
      name: 'Grainy Blender',
      category: 'Blenders',
    ),
    CapyPresetEntry(
      discriminant: 49,
      id: 'cc-scatter-blender',
      name: 'Scatter Blender',
      category: 'Blenders',
    ),
    CapyPresetEntry(
      discriminant: 50,
      id: 'cc-painterly-blender',
      name: 'Painterly Blender',
      category: 'Blenders',
    ),
    CapyPresetEntry(
      discriminant: 51,
      id: 'cc-crystal-blender',
      name: 'Crystal Blender',
      category: 'Blenders',
    ),
    CapyPresetEntry(
      discriminant: 52,
      id: 'cc-marbling',
      name: 'Marbling',
      category: 'Blenders',
    ),
    CapyPresetEntry(
      discriminant: 53,
      id: 'cc-comb-blender',
      name: 'Comb Blender',
      category: 'Blenders',
    ),
    CapyPresetEntry(
      discriminant: 55,
      id: 'cc-dither-blender',
      name: 'Dither Blender',
      category: 'Blenders',
    ),
    CapyPresetEntry(
      discriminant: 56,
      id: 'cc-blending-knife',
      name: 'Blending Knife',
      category: 'Blenders',
    ),
    CapyPresetEntry(
      discriminant: 57,
      id: 'cc-wet-blender',
      name: 'Wet Blender',
      category: 'Blenders',
    ),
    CapyPresetEntry(
      discriminant: 58,
      id: 'cc-color-mixer',
      name: 'Color Mixer',
      category: 'Blenders',
    ),
    CapyPresetEntry(
      discriminant: 59,
      id: 'cc-mixing-brush',
      name: 'Mixing Brush',
      category: 'Blenders',
    ),
    CapyPresetEntry(
      discriminant: 60,
      id: 'cc-sharpen',
      name: 'Sharpen',
      category: 'Retouch',
    ),
    CapyPresetEntry(
      discriminant: 61,
      id: 'cc-texture-blender',
      name: 'Texture Blender',
      category: 'Blenders',
    ),
    CapyPresetEntry(
      discriminant: 62,
      id: 'cc-hue-blender',
      name: 'Hue Blender',
      category: 'Blenders',
    ),
    CapyPresetEntry(
      discriminant: 63,
      id: 'cc-liquify-edge',
      name: 'Liquify Edge',
      category: 'Liquify',
    ),
    CapyPresetEntry(
      discriminant: 64,
      id: 'cc-liquify-reconstruct',
      name: 'Liquify Reconstruct',
      category: 'Liquify',
    ),
    CapyPresetEntry(
      discriminant: 65,
      id: 'cc-blending-stump',
      name: 'Blending Stump',
      category: 'Blenders',
    ),
    CapyPresetEntry(
      discriminant: 66,
      id: 'cc-tissue',
      name: 'Tissue',
      category: 'Blenders',
    ),
    CapyPresetEntry(
      discriminant: 67,
      id: 'cc-watercolor-detail',
      name: 'Watercolor Detail',
      category: 'Watercolor',
    ),
    CapyPresetEntry(
      discriminant: 68,
      id: 'cc-watercolor-glaze',
      name: 'Watercolor Glaze',
      category: 'Watercolor',
    ),
    CapyPresetEntry(
      discriminant: 69,
      id: 'cc-clear-water',
      name: 'Clear Water',
      category: 'Watercolor',
    ),
    CapyPresetEntry(
      discriminant: 70,
      id: 'cc-flat-wash',
      name: 'Flat Wash',
      category: 'Watercolor',
    ),
    CapyPresetEntry(
      discriminant: 71,
      id: 'cc-mop',
      name: 'Mop',
      category: 'Watercolor',
    ),
    CapyPresetEntry(
      discriminant: 72,
      id: 'cc-filbert',
      name: 'Filbert',
      category: 'Oil & Acrylic',
    ),
    CapyPresetEntry(
      discriminant: 73,
      id: 'cc-rigger',
      name: 'Rigger',
      category: 'Watercolor',
    ),
    CapyPresetEntry(
      discriminant: 74,
      id: 'cc-charger',
      name: 'Charger',
      category: 'Watercolor',
    ),
    CapyPresetEntry(
      discriminant: 75,
      id: 'cc-lifting-brush',
      name: 'Lifting Brush',
      category: 'Watercolor',
    ),
    CapyPresetEntry(
      discriminant: 76,
      id: 'cc-dry-brush',
      name: 'Dry Brush',
      category: 'Watercolor',
    ),
    CapyPresetEntry(
      discriminant: 77,
      id: 'cc-grain-pencil',
      name: 'Grain Pencil',
      category: 'Pencils',
    ),
    CapyPresetEntry(
      discriminant: 78,
      id: 'cc-woodless',
      name: 'Woodless',
      category: 'Pencils',
    ),
    CapyPresetEntry(
      discriminant: 79,
      id: 'cc-mechanical',
      name: 'Mechanical',
      category: 'Pencils',
    ),
    CapyPresetEntry(
      discriminant: 80,
      id: 'cc-color-lead',
      name: 'Color Lead',
      category: 'Pencils',
    ),
    CapyPresetEntry(
      discriminant: 81,
      id: 'cc-deep-charcoal',
      name: 'Deep Charcoal',
      category: 'Pencils',
    ),
    CapyPresetEntry(
      discriminant: 82,
      id: 'cc-light-charcoal',
      name: 'Light Charcoal',
      category: 'Pencils',
    ),
    CapyPresetEntry(
      discriminant: 83,
      id: 'cc-maru-pen',
      name: 'Maru Pen',
      category: 'Ink & Pens',
    ),
    CapyPresetEntry(
      discriminant: 84,
      id: 'cc-kabura-pen',
      name: 'Kabura Pen',
      category: 'Ink & Pens',
    ),
    CapyPresetEntry(
      discriminant: 85,
      id: 'cc-fountain-pen',
      name: 'Fountain Pen',
      category: 'Ink & Pens',
    ),
    CapyPresetEntry(
      discriminant: 86,
      id: 'cc-fude',
      name: 'Fude',
      category: 'Ink & Pens',
    ),
    CapyPresetEntry(
      discriminant: 87,
      id: 'cc-flying-white',
      name: 'Flying White',
      category: 'Ink & Pens',
    ),
    CapyPresetEntry(
      discriminant: 88,
      id: 'cc-ink-wash',
      name: 'Ink Wash',
      category: 'Ink & Pens',
    ),
    CapyPresetEntry(
      discriminant: 89,
      id: 'cc-sketcher',
      name: 'Sketcher',
      category: 'Pencils',
    ),
    CapyPresetEntry(
      discriminant: 90,
      id: 'cc-chisel',
      name: 'Chisel',
      category: 'Markers',
    ),
    CapyPresetEntry(
      discriminant: 91,
      id: 'cc-bullet-tip',
      name: 'Bullet Tip',
      category: 'Markers',
    ),
    CapyPresetEntry(
      discriminant: 92,
      id: 'cc-brush-nib',
      name: 'Brush Nib',
      category: 'Markers',
    ),
    CapyPresetEntry(
      discriminant: 93,
      id: 'cc-paint-marker',
      name: 'Paint Marker',
      category: 'Markers',
    ),
    CapyPresetEntry(
      discriminant: 94,
      id: 'cc-smoky',
      name: 'Smoky',
      category: 'Airbrush & Spray',
    ),
    CapyPresetEntry(
      discriminant: 95,
      id: 'cc-powder-pastel',
      name: 'Powder Pastel',
      category: 'Pencils',
    ),
    CapyPresetEntry(
      discriminant: 96,
      id: 'cc-oil-stick',
      name: 'Oil Stick',
      category: 'Oil & Acrylic',
    ),
    CapyPresetEntry(
      discriminant: 97,
      id: 'cc-scumble',
      name: 'Scumble',
      category: 'Texture',
    ),
    CapyPresetEntry(
      discriminant: 98,
      id: 'cc-bright',
      name: 'Bright',
      category: 'Oil & Acrylic',
    ),
    CapyPresetEntry(
      discriminant: 99,
      id: 'cc-spray-can',
      name: 'Spray Can',
      category: 'Airbrush & Spray',
    ),
    CapyPresetEntry(
      discriminant: 100,
      id: 'cc-spatter',
      name: 'Spatter',
      category: 'Airbrush & Spray',
    ),
    CapyPresetEntry(
      discriminant: 101,
      id: 'cc-textured-smear',
      name: 'Textured Smear',
      category: 'Blenders',
    ),
    CapyPresetEntry(
      discriminant: 102,
      id: 'cc-canvas-smear',
      name: 'Canvas Smear',
      category: 'Blenders',
    ),
    CapyPresetEntry(
      discriminant: 103,
      id: 'cc-streaky-smear',
      name: 'Streaky Smear',
      category: 'Blenders',
    ),
    CapyPresetEntry(
      discriminant: 104,
      id: 'cc-gouache-flat',
      name: 'Gouache Flat',
      category: 'Oil & Acrylic',
    ),
    CapyPresetEntry(
      discriminant: 105,
      id: 'cc-acrylic-round',
      name: 'Acrylic Round',
      category: 'Oil & Acrylic',
    ),
    CapyPresetEntry(
      discriminant: 106,
      id: 'cc-scrub',
      name: 'Scrub',
      category: 'Oil & Acrylic',
    ),
    CapyPresetEntry(
      discriminant: 107,
      id: 'cc-spotter',
      name: 'Spotter',
      category: 'Oil & Acrylic',
    ),
    CapyPresetEntry(
      discriminant: 108,
      id: 'cc-alla-prima',
      name: 'Alla Prima',
      category: 'Oil & Acrylic',
    ),
    CapyPresetEntry(
      discriminant: 109,
      id: 'cc-hog-flat',
      name: 'Hog Flat',
      category: 'Oil & Acrylic',
    ),
    CapyPresetEntry(
      discriminant: 110,
      id: 'cc-mongoose',
      name: 'Mongoose',
      category: 'Oil & Acrylic',
    ),
    CapyPresetEntry(
      discriminant: 111,
      id: 'cc-painting-knife',
      name: 'Painting Knife',
      category: 'Oil & Acrylic',
    ),
    CapyPresetEntry(
      discriminant: 112,
      id: 'cc-ink-splash',
      name: 'Ink Splash',
      category: 'Ink & Pens',
    ),
    CapyPresetEntry(
      discriminant: 113,
      id: 'cc-dry-chisel-marker',
      name: 'Dry Chisel Marker',
      category: 'Markers',
    ),
    CapyPresetEntry(
      discriminant: 114,
      id: 'cc-tea-gouache-wash',
      name: 'Tea Gouache Wash',
      category: 'Watercolor',
    ),
    CapyPresetEntry(
      discriminant: 115,
      id: 'cc-coffee-gouache-wash',
      name: 'Coffee Gouache Wash',
      category: 'Watercolor',
    ),
    CapyPresetEntry(
      discriminant: 116,
      id: 'cc-soft-layered-gouache',
      name: 'Soft Layered Gouache',
      category: 'Oil & Acrylic',
    ),
    CapyPresetEntry(
      discriminant: 117,
      id: 'cc-double-loaded-acrylic-flat',
      name: 'Double Loaded Acrylic Flat',
      category: 'Oil & Acrylic',
    ),
    CapyPresetEntry(
      discriminant: 118,
      id: 'cc-scattered-gouache',
      name: 'Scattered Gouache',
      category: 'Oil & Acrylic',
    ),
    CapyPresetEntry(
      discriminant: 119,
      id: 'cc-acrylic-fan',
      name: 'Acrylic Fan',
      category: 'Oil & Acrylic',
    ),
    CapyPresetEntry(
      discriminant: 120,
      id: 'cc-bristle-dab',
      name: 'Bristle Dab',
      category: 'Oil & Acrylic',
    ),
    CapyPresetEntry(
      discriminant: 121,
      id: 'cc-oil-fine-round',
      name: 'Oil Fine Round',
      category: 'Oil & Acrylic',
    ),
    CapyPresetEntry(
      discriminant: 122,
      id: 'cc-oil-glaze',
      name: 'Oil Glaze',
      category: 'Oil & Acrylic',
    ),
    CapyPresetEntry(
      discriminant: 123,
      id: 'cc-lean-oil-wash',
      name: 'Lean Oil Wash',
      category: 'Oil & Acrylic',
    ),
    CapyPresetEntry(
      discriminant: 124,
      id: 'cc-heavy-splash',
      name: 'Heavy Splash',
      category: 'Airbrush & Spray',
    ),
    CapyPresetEntry(
      discriminant: 125,
      id: 'cc-flicks-flecks',
      name: 'Flicks Flecks',
      category: 'Airbrush & Spray',
    ),
    CapyPresetEntry(
      discriminant: 126,
      id: 'cc-sea-sponge',
      name: 'Sea Sponge',
      category: 'Texture',
    ),
    CapyPresetEntry(
      discriminant: 127,
      id: 'cc-toothbrush-spray',
      name: 'Toothbrush Spray',
      category: 'Airbrush & Spray',
    ),
    CapyPresetEntry(
      discriminant: 128,
      id: 'cc-misty-grain',
      name: 'Misty Grain',
      category: 'Texture',
    ),
    CapyPresetEntry(
      discriminant: 129,
      id: 'cc-flooded-reed-pen',
      name: 'Flooded Reed Pen',
      category: 'Ink & Pens',
    ),
    CapyPresetEntry(
      discriminant: 130,
      id: 'cc-permanent-fine-marker',
      name: 'Permanent Fine Marker',
      category: 'Markers',
    ),
    CapyPresetEntry(
      discriminant: 131,
      id: 'cc-paint-marker-chisel',
      name: 'Paint Marker Chisel',
      category: 'Markers',
    ),
    CapyPresetEntry(
      discriminant: 132,
      id: 'cc-split-pickup',
      name: 'Split Pickup',
      category: 'Oil & Acrylic',
    ),
    CapyPresetEntry(
      discriminant: 133,
      id: 'cc-charcoal-dust',
      name: 'Charcoal Dust',
      category: 'Pencils',
    ),
    CapyPresetEntry(
      discriminant: 134,
      id: 'cc-charcoal-palm-rub',
      name: 'Charcoal Palm Rub',
      category: 'Pencils',
    ),
    CapyPresetEntry(
      discriminant: 135,
      id: 'cc-charcoal-pencil',
      name: 'Charcoal Pencil',
      category: 'Pencils',
    ),
    CapyPresetEntry(
      discriminant: 136,
      id: 'cc-pastel-pencil',
      name: 'Pastel Pencil',
      category: 'Pencils',
    ),
    CapyPresetEntry(
      discriminant: 137,
      id: 'cc-pastel-stipple',
      name: 'Pastel Stipple',
      category: 'Pencils',
    ),
    CapyPresetEntry(
      discriminant: 138,
      id: 'cc-fine-dagger-airbrush',
      name: 'Fine Dagger Airbrush',
      category: 'Airbrush & Spray',
    ),
    CapyPresetEntry(
      discriminant: 139,
      id: 'cc-blotty-ink-flooded',
      name: 'Blotty Ink Flooded',
      category: 'Ink & Pens',
    ),
    CapyPresetEntry(
      discriminant: 140,
      id: 'cc-drafting-4h',
      name: 'Drafting 4H',
      category: 'Pencils',
    ),
    CapyPresetEntry(
      discriminant: 201,
      id: 'cc-hard-eraser',
      name: 'Hard Eraser',
      category: 'Erasers',
    ),
    CapyPresetEntry(
      discriminant: 202,
      id: 'cc-soft-eraser',
      name: 'Soft Eraser',
      category: 'Erasers',
    ),
  ];

  static final Map<String, int> discriminantById = <String, int>{
    for (final entry in all) entry.id: entry.discriminant,
    'cc-oil-spectral': 22,
    'cc-graphite-tooth': 2,
    'cc-taper-pen': 1,
  };

  static List<BrushStudioConfig> toConfigs() =>
      all.map((entry) => entry.toConfig()).toList(growable: false);
}
