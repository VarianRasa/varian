import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:flutter/material.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/features/canvas/state/tool_provider.dart';

/// Crisp Lucide icon representation used wherever a canvas tool is displayed.
class CanvasToolArtwork extends StatelessWidget {
  final CanvasTool tool;
  final double size;
  final Color? iconColor;

  const CanvasToolArtwork({
    required this.tool,
    required this.size,
    this.iconColor,
    super.key,
  });

  /// Returns false now that all canvas tools use unified Lucide icons.
  static bool isTallTactileTool(CanvasTool tool) => false;

  /// Returns true for pointer navigation tools that use classic static icons
  /// without the hover-lift animation.
  static bool usesClassicIcon(CanvasTool tool) =>
      tool == CanvasTool.select || tool == CanvasTool.hand;

  /// Maps every [CanvasTool] to a unique, function-accurate Lucide icon.
  static IconData iconFor(CanvasTool tool) => switch (tool) {
    // Navigation
    CanvasTool.select => LucideIcons.navigation,
    CanvasTool.hand => LucideIcons.hand,
    CanvasTool.zoom => LucideIcons.zoomIn,

    // Shapes & Links
    CanvasTool.frame => LucideIcons.focus,
    CanvasTool.rectangle => LucideIcons.square,
    CanvasTool.ellipse => LucideIcons.circle,
    CanvasTool.diamond => LucideIcons.diamond,
    CanvasTool.cylinder => LucideIcons.database,
    CanvasTool.parallelogram => LucideIcons.arrowRightLeft,
    CanvasTool.line => LucideIcons.minus,
    CanvasTool.arrow => LucideIcons.arrowUpRight,
    CanvasTool.connector => LucideIcons.route,
    CanvasTool.diagramShape => LucideIcons.shapes,

    // Diagrams & Math
    CanvasTool.mindMap => LucideIcons.waypoints,
    CanvasTool.mermaid => LucideIcons.workflow,
    CanvasTool.aiFlowNode => LucideIcons.sparkles,
    CanvasTool.mathNode => LucideIcons.squareFunction,

    // Charts
    CanvasTool.chart => LucideIcons.chartBar,

    // Draw & Vector
    CanvasTool.drawingPaper => LucideIcons.bookOpen,
    CanvasTool.brush => LucideIcons.paintbrush,
    CanvasTool.eraser => LucideIcons.eraser,
    CanvasTool.highlight => LucideIcons.highlighter,
    CanvasTool.laser => LucideIcons.wandSparkles,
    CanvasTool.pen => LucideIcons.penTool,
    CanvasTool.sketchCard => LucideIcons.squarePen,
    CanvasTool.annotate => LucideIcons.pin,

    // Text & Notes
    CanvasTool.text => LucideIcons.type,
    CanvasTool.stickyNote => LucideIcons.stickyNote,
    CanvasTool.stickyStack => LucideIcons.layers,
    CanvasTool.document => LucideIcons.fileText,
    CanvasTool.colorSwatch => LucideIcons.palette,
    CanvasTool.codeBlock => LucideIcons.code,
    CanvasTool.flipCard => LucideIcons.flipHorizontal2,

    // Structure
    CanvasTool.todoList => LucideIcons.listTodo,
    CanvasTool.tableGrid => LucideIcons.table,
    CanvasTool.columnContainer => LucideIcons.columns3,
    CanvasTool.moodboard => LucideIcons.galleryVerticalEnd,
    CanvasTool.nestedBoard => LucideIcons.folderKanban,
    CanvasTool.component => LucideIcons.component,
    CanvasTool.actionButton => LucideIcons.mousePointerClick,
    CanvasTool.matrix2x2 => LucideIcons.grid2x2,
    CanvasTool.timeline => LucideIcons.chartGantt,

    // Media & Cards
    CanvasTool.image => LucideIcons.image,
    CanvasTool.fileCard => LucideIcons.paperclip,
    CanvasTool.model3d => LucideIcons.box,
    CanvasTool.linkCard => LucideIcons.link,
    CanvasTool.videoCard => LucideIcons.video,
    CanvasTool.audioCard => LucideIcons.audioWaveform,
    CanvasTool.mapCard => LucideIcons.map,
    CanvasTool.embed => LucideIcons.appWindow,

    // Feedback
    CanvasTool.comment => LucideIcons.messageSquareText,
    CanvasTool.poll => LucideIcons.chartColumn,
    CanvasTool.alignmentScale => LucideIcons.slidersHorizontal,
    CanvasTool.spinnerWheel => LucideIcons.refreshCw,
  };

  @override
  Widget build(BuildContext context) {
    final effectiveColor =
        iconColor ?? IconTheme.of(context).color ?? context.appTokens.textMuted;
    return Icon(iconFor(tool), size: size, color: effectiveColor);
  }
}
