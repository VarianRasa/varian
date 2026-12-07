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

  /// Maps every [CanvasTool] to a matching Lucide icon.
  static IconData iconFor(CanvasTool tool) => switch (tool) {
    // Navigation
    CanvasTool.select => LucideIcons.navigation,
    CanvasTool.hand => LucideIcons.hand,

    // Shapes & Links
    CanvasTool.frame => LucideIcons.focus,
    CanvasTool.rectangle => LucideIcons.square,
    CanvasTool.ellipse => LucideIcons.circle,
    CanvasTool.diamond => LucideIcons.diamond,
    CanvasTool.cylinder => LucideIcons.layers2,
    CanvasTool.parallelogram => LucideIcons.copy,
    CanvasTool.line => LucideIcons.minus,
    CanvasTool.arrow => LucideIcons.arrowUpRight,
    CanvasTool.connector => LucideIcons.gitBranch,
    CanvasTool.diagramShape => LucideIcons.layoutGrid,

    // Diagrams
    CanvasTool.mindMap => LucideIcons.chartPie,
    CanvasTool.mermaid => LucideIcons.workflow,
    CanvasTool.aiFlowNode => LucideIcons.sparkles,
    CanvasTool.mathNode => LucideIcons.squareFunction,

    // Charts
    CanvasTool.chart => LucideIcons.chartBar,

    // Draw & Vector
    CanvasTool.drawingPaper => LucideIcons.fileText,
    CanvasTool.brush => LucideIcons.paintbrush,
    CanvasTool.eraser => LucideIcons.eraser,
    CanvasTool.highlight => LucideIcons.penTool,
    CanvasTool.laser => LucideIcons.wandSparkles,
    CanvasTool.zoom => LucideIcons.zoomIn,
    CanvasTool.pen => LucideIcons.penLine,
    CanvasTool.sketchCard => LucideIcons.penTool,
    CanvasTool.annotate => LucideIcons.pin,

    // Text & Notes
    CanvasTool.text => LucideIcons.type,
    CanvasTool.stickyNote => LucideIcons.fileText,
    CanvasTool.stickyStack => LucideIcons.layers,
    CanvasTool.document => LucideIcons.fileText,
    CanvasTool.colorSwatch => LucideIcons.pipette,
    CanvasTool.codeBlock => LucideIcons.code,
    CanvasTool.flipCard => LucideIcons.copy,

    // Structure
    CanvasTool.todoList => LucideIcons.squareCheck,
    CanvasTool.tableGrid => LucideIcons.table,
    CanvasTool.columnContainer => LucideIcons.columns3,
    CanvasTool.nestedBoard => LucideIcons.layers,
    CanvasTool.component => LucideIcons.box,
    CanvasTool.actionButton => LucideIcons.pointer,
    CanvasTool.matrix2x2 => LucideIcons.grid2x2,
    CanvasTool.timeline => LucideIcons.calendar,

    // Media & Cards
    CanvasTool.image => LucideIcons.image,
    CanvasTool.fileCard => LucideIcons.paperclip,
    CanvasTool.model3d => LucideIcons.package,
    CanvasTool.linkCard => LucideIcons.link,
    CanvasTool.videoCard => LucideIcons.video,
    CanvasTool.audioCard => LucideIcons.audioWaveform,
    CanvasTool.mapCard => LucideIcons.map,
    CanvasTool.embed => LucideIcons.squarePlay,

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
