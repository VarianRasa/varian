import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:varian/domain/models/drawing_paper_payload.dart';

/// Top-level creative workspaces inside a project editor.
///
/// Switching studios swaps the full workspace view (for example, separating
/// [drawing] into the full-page Affinity/Procreate-inspired Drawing Studio
/// while keeping [canvas] focused on one unified polymorphic toolset).
enum WorkspaceStudioMode {
  canvas(
    id: 'canvas',
    title: 'Canvas',
    shortLabel: 'Canvas',
    description: 'Unified infinite whiteboard & polymorphic design tools',
    icon: LucideIcons.layoutGrid,
  ),
  drawing(
    id: 'drawing',
    title: 'Drawing Studio',
    shortLabel: 'Drawing',
    description: 'Full-page Affinity & Procreate-inspired illustration studio',
    icon: LucideIcons.penTool,
  ),
  motion(
    id: 'motion',
    title: 'Motion Studio',
    shortLabel: 'Motion',
    description: 'Keyframe timeline, curves & canvas motion recording studio',
    icon: LucideIcons.film,
  ),
  dev(
    id: 'dev',
    title: 'Dev Studio',
    shortLabel: 'Dev',
    description: 'Framework code generation & live component inspection',
    icon: LucideIcons.code,
  ),
  decks(
    id: 'decks',
    title: 'Canva & Decks',
    shortLabel: 'Decks',
    description: 'Presentation slides, banners & social/print canvas',
    icon: LucideIcons.layers,
  ),

  /// Formerly the `stacki` studio; renamed to Atelier (own brand, no
  /// borrowed product name). Internal `Stacki*` types predate the rename
  /// and are kept for payload compatibility.
  atelier(
    id: 'atelier',
    title: 'Atelier',
    shortLabel: 'Atelier',
    description:
        "Workshop for this page's design system: framed page building with variables, selectors, components and assets",
    // 2x2 grid glyph instead of the generic component cube (batch 8).
    icon: LucideIcons.grid2x2,
  );

  final String id;
  final String title;
  final String shortLabel;
  final String description;
  final IconData icon;

  const WorkspaceStudioMode({
    required this.id,
    required this.title,
    required this.shortLabel,
    required this.description,
    required this.icon,
  });

  static WorkspaceStudioMode fromId(String? id) {
    // Legacy alias: the mode was formerly id 'stacki'. The provider is
    // in-memory today (no persistence found), so this is cheap insurance
    // for tests/future deep links rather than a live data migration.
    if (id == 'stacki') return WorkspaceStudioMode.atelier;
    for (final mode in values) {
      if (mode.id == id) return mode;
    }
    return WorkspaceStudioMode.canvas;
  }
}

/// Target UI framework options prepared for the Dev Studio mode across Web, Mobile, and Desktop.
enum WorkspaceDevFramework {
  react(
    'React',
    'TSX + Hooks',
    'src/components/CanvasSelection.tsx',
    'Web',
    'tsx',
  ),
  nextjs(
    'Next.js',
    'App Router RSC',
    'app/components/CanvasSelection.tsx',
    'Web Full-Stack',
    'tsx',
  ),
  flutter(
    'Flutter',
    'Dart Material/Shadcn',
    'lib/widgets/canvas_selection.dart',
    'Mobile / Desktop',
    'dart',
  ),
  htmlCss(
    'HTML / CSS',
    'Modern CSS Tokens',
    'canvas-selection.css',
    'Web Native',
    'html',
  ),
  tailwind(
    'Tailwind CSS',
    'Utility Markup',
    'canvas-selection.html',
    'Web Utility',
    'html',
  ),
  vue(
    'Vue 3',
    'Composition API',
    'src/components/CanvasSelection.vue',
    'Web SFC',
    'vue',
  ),
  swiftui(
    'SwiftUI',
    'Apple iOS & macOS',
    'Sources/Views/CanvasSelectionView.swift',
    'iOS / Desktop',
    'swift',
  ),
  compose(
    'Compose',
    'Kotlin Jetpack Compose',
    'app/src/main/java/ui/CanvasSelection.kt',
    'Android',
    'kotlin',
  ),
  svelte(
    'Svelte 5',
    'Runes SFC',
    'src/lib/components/CanvasSelection.svelte',
    'Web SFC',
    'html',
  ),
  reactNative(
    'React Native',
    'RN StyleSheet / Expo',
    'src/components/CanvasSelection.tsx',
    'iOS / Android',
    'tsx',
  );

  final String label;
  final String subtitle;
  final String sampleFileName;
  final String platformTarget;
  final String languageId;

  const WorkspaceDevFramework(
    this.label,
    this.subtitle,
    this.sampleFileName,
    this.platformTarget,
    this.languageId,
  );
}

/// Target artboard format presets prepared for the Canva & Decks studio mode.
enum WorkspaceDeckFormat {
  slide16x9('Presentation (16:9)', '1920 × 1080 px', 1920, 1080),
  bannerWide('Hero Banner', '1440 × 480 px', 1440, 480),
  socialSquare('Social Square (1:1)', '1080 × 1080 px', 1080, 1080),
  portraitPoster('Print Poster (A4)', '2480 × 3508 px', 2480, 3508),
  instagramStory('Instagram Story (9:16)', '1080 × 1920 px', 1080, 1920),
  linkedInCarousel('LinkedIn Carousel (4:5)', '1080 × 1350 px', 1080, 1350),
  youtubeThumbnail('YouTube Thumbnail (16:9)', '1280 × 720 px', 1280, 720);

  final String label;
  final String dimensions;
  final int widthPx;
  final int heightPx;

  const WorkspaceDeckFormat(
    this.label,
    this.dimensions,
    this.widthPx,
    this.heightPx,
  );
}

/// Active workspace studio mode for the open canvas editor.
final workspaceStudioModeProvider = StateProvider<WorkspaceStudioMode>(
  (ref) => WorkspaceStudioMode.canvas,
);

/// Optional DrawingPaper node ID targeted when entering [WorkspaceStudioMode.drawing].
final activeDrawingStudioNodeIdProvider = StateProvider<String?>((ref) => null);

/// Active inline DrawingPaper initial payload while [WorkspaceStudioMode.drawing]
/// is mounted directly inside the main Canvas Page.
final activeInlineDrawingPaperPayloadProvider =
    StateProvider<DrawingPaperPayload?>((ref) => null);

/// Active tab inside the right inspector when the integrated Drawing Studio is active.
enum DrawingRightInspectorTab {
  brush('Brush'),
  layers('Layers'),
  color('Color'),
  studio('Studio');

  final String label;
  const DrawingRightInspectorTab(this.label);
}

final drawingRightInspectorTabProvider =
    StateProvider<DrawingRightInspectorTab>(
      (ref) => DrawingRightInspectorTab.brush,
    );

/// Selected target framework inside [WorkspaceStudioMode.dev].
final workspaceDevFrameworkProvider = StateProvider<WorkspaceDevFramework>(
  (ref) => WorkspaceDevFramework.flutter,
);

/// Target artboard layout template inserted when adding a Deck/Canva frame.
enum WorkspaceDeckTemplate {
  blank('Blank'),
  titleHero('Title Slide'),
  twoColumnSplit('Split 2-Col'),
  metricDashboard('KPI Cards'),
  quotePoster('Poster Quote');

  final String label;

  const WorkspaceDeckTemplate(this.label);
}

/// Visual theme palette applied to newly created Deck/Canva artboards.
enum WorkspaceDeckTheme {
  midnight(
    'Midnight',
    0xFF0F172A,
    0xFF1E293B,
    0xFF38BDF8,
    0xFFF8FAFC,
    0xFF94A3B8,
  ),
  paper(
    'Clean Paper',
    0xFFFFFFFF,
    0xFFF1F5F9,
    0xFF2563EB,
    0xFF0F172A,
    0xFF475569,
  ),
  emerald(
    'Forest Studio',
    0xFF064E3B,
    0xFF065F46,
    0xFF34D399,
    0xFFECFDF5,
    0xFFA7F3D0,
  ),
  coral(
    'Warm Editorial',
    0xFF1C1917,
    0xFF292524,
    0xFFF97316,
    0xFFFAFAF9,
    0xFFD6D3D1,
  );

  final String label;
  final int backgroundArgb;
  final int surfaceArgb;
  final int accentArgb;
  final int inkArgb;
  final int mutedInkArgb;

  const WorkspaceDeckTheme(
    this.label,
    this.backgroundArgb,
    this.surfaceArgb,
    this.accentArgb,
    this.inkArgb,
    this.mutedInkArgb,
  );
}

/// Selected deck/banner format inside [WorkspaceStudioMode.decks].
final workspaceDeckFormatProvider = StateProvider<WorkspaceDeckFormat>(
  (ref) => WorkspaceDeckFormat.slide16x9,
);

/// Selected deck template preset inside [WorkspaceStudioMode.decks].
final workspaceDeckTemplateProvider = StateProvider<WorkspaceDeckTemplate>(
  (ref) => WorkspaceDeckTemplate.titleHero,
);

/// Selected color theme preset inside [WorkspaceStudioMode.decks].
final workspaceDeckThemeProvider = StateProvider<WorkspaceDeckTheme>(
  (ref) => WorkspaceDeckTheme.midnight,
);

/// Active full-screen slideshow presentation index inside [WorkspaceStudioMode.decks].
/// `null` means presentation mode is closed.
final activeDeckPresentationIndexProvider = StateProvider<int?>((ref) => null);

/// Whether the collapsible slide sorter filmstrip is expanded inside [WorkspaceStudioMode.decks].
final decksSlideSorterOpenProvider = StateProvider<bool>((ref) => false);

/// Whether the speaker-notes editor bar is expanded inside [WorkspaceStudioMode.decks].
final decksSpeakerNotesOpenProvider = StateProvider<bool>((ref) => false);
