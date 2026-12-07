import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;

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
    for (final mode in values) {
      if (mode.id == id) return mode;
    }
    return WorkspaceStudioMode.canvas;
  }
}

/// Target UI framework options prepared for the Dev Studio mode.
enum WorkspaceDevFramework {
  react('React', 'TSX + Hooks', 'src/components/CanvasSelection.tsx'),
  nextjs('Next.js', 'App Router RSC', 'app/components/CanvasSelection.tsx'),
  flutter(
    'Flutter',
    'Dart Material/Shadcn',
    'lib/widgets/canvas_selection.dart',
  ),
  htmlCss('HTML / CSS', 'Modern CSS Tokens', 'canvas-selection.css'),
  vue('Vue 3', 'Composition API', 'src/components/CanvasSelection.vue');

  final String label;
  final String subtitle;
  final String sampleFileName;

  const WorkspaceDevFramework(this.label, this.subtitle, this.sampleFileName);
}

/// Target artboard format presets prepared for the Canva & Decks studio mode.
enum WorkspaceDeckFormat {
  slide16x9('Presentation (16:9)', '1920 × 1080 px', 1920, 1080),
  bannerWide('Hero Banner', '1440 × 480 px', 1440, 480),
  socialSquare('Social Square (1:1)', '1080 × 1080 px', 1080, 1080),
  portraitPoster('Print Poster (A4)', '2480 × 3508 px', 2480, 3508);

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

/// Selected target framework inside [WorkspaceStudioMode.dev].
final workspaceDevFrameworkProvider = StateProvider<WorkspaceDevFramework>(
  (ref) => WorkspaceDevFramework.flutter,
);

/// Selected deck/banner format inside [WorkspaceStudioMode.decks].
final workspaceDeckFormatProvider = StateProvider<WorkspaceDeckFormat>(
  (ref) => WorkspaceDeckFormat.slide16x9,
);
