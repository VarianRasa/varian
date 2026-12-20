import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:varian/app/theme.dart';
import 'package:varian/features/canvas/state/tool_provider.dart';

/// Tool visual asset renderer across the Canvas dock, quick launchers, and drag pills.
///
/// - Pointer navigation tools (`select`, `hand`) preserve their classic Lucide icons.
/// - Drawing instruments (`brush`, `pen`, `highlight`, `eraser`, `laser`, `annotate`)
///   render as tactile 2.5D physical studio instruments anchored along the dock edge.
/// - All remaining creation, diagram, card, and structure tools render as crisp 2.5D
///   miniatures matching the actual objects they place onto the canvas.
class CanvasToolArtwork extends StatelessWidget {
  final CanvasTool tool;
  final double size;
  final double? height;
  final Color? iconColor;
  final Color? accentColor;
  final Color? surfaceColor;
  final bool isSelected;
  final bool dockAnchored;

  const CanvasToolArtwork({
    required this.tool,
    required this.size,
    this.height,
    this.iconColor,
    this.accentColor,
    this.surfaceColor,
    this.isSelected = false,
    this.dockAnchored = false,
    super.key,
  });

  /// Returns true for upright physical drawing instruments rendered tall on the dock.
  static bool isDrawingInstrument(CanvasTool tool) => switch (tool) {
    CanvasTool.brush ||
    CanvasTool.pen ||
    CanvasTool.highlight ||
    CanvasTool.eraser ||
    CanvasTool.laser ||
    CanvasTool.annotate => true,
    _ => false,
  };

  /// Returns true for non-classic tools using custom 2.5D artwork.
  static bool isTallTactileTool(CanvasTool tool) => !usesClassicIcon(tool);

  /// Pointer tools (`select` and `hand`) retain their classic Lucide icons.
  static bool usesClassicIcon(CanvasTool tool) =>
      tool == CanvasTool.select || tool == CanvasTool.hand;

  /// Maps every [CanvasTool] to a unique, function-accurate Lucide icon metadata.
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
    CanvasTool.calendar => LucideIcons.calendarDays,
    CanvasTool.kanban => LucideIcons.kanban,
    CanvasTool.agenda => LucideIcons.listOrdered,
    CanvasTool.checklist => LucideIcons.clipboardList,
    CanvasTool.focusTimer => LucideIcons.timer,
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
    final tokens = context.appTokens;
    if (usesClassicIcon(tool)) {
      final effectiveColor =
          iconColor ?? IconTheme.of(context).color ?? tokens.textMuted;
      return Icon(iconFor(tool), size: size, color: effectiveColor);
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ink = (iconColor ?? (isDark ? tokens.text : const Color(0xFF14171F)))
        .withValues(alpha: 1.0);
    final paper =
        surfaceColor ??
        (isDark ? tokens.panelElevated : const Color(0xFFFFFFFF));
    final accent = accentColor ?? (isSelected ? tokens.accent : ink);
    final targetHeight = height ?? size;

    return SizedBox(
      width: size,
      height: targetHeight,
      child: CustomPaint(
        painter: _CanvasTool25DPainter(
          tool: tool,
          inkColor: ink,
          paperColor: paper,
          accentColor: accent,
          isDark: isDark,
          isSelected: isSelected,
          dockAnchored: dockAnchored && isDrawingInstrument(tool),
        ),
      ),
    );
  }
}

class _CanvasTool25DPainter extends CustomPainter {
  final CanvasTool tool;
  final Color inkColor;
  final Color paperColor;
  final Color accentColor;
  final bool isDark;
  final bool isSelected;
  final bool dockAnchored;

  const _CanvasTool25DPainter({
    required this.tool,
    required this.inkColor,
    required this.paperColor,
    required this.accentColor,
    required this.isDark,
    required this.isSelected,
    required this.dockAnchored,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 24.0;
    final viewH = size.height / scale;

    canvas.save();
    canvas.scale(scale, scale);

    final stroke = Paint()
      ..color = inkColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.25
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final fineStroke = Paint()
      ..color = inkColor.withValues(alpha: 0.72)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.92
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final face = Paint()
      ..color = paperColor
      ..style = PaintingStyle.fill;

    // Consistent 2.5D bevel & side-wall tones derived from ink/accent
    final sideShade = Paint()
      ..color = (isSelected ? accentColor : inkColor).withValues(
        alpha: isSelected ? (isDark ? 0.42 : 0.24) : (isDark ? 0.26 : 0.14),
      )
      ..style = PaintingStyle.fill;

    final deepShade = Paint()
      ..color = (isSelected ? accentColor : inkColor).withValues(
        alpha: isSelected ? (isDark ? 0.58 : 0.36) : (isDark ? 0.38 : 0.24),
      )
      ..style = PaintingStyle.fill;

    final solidInk = Paint()
      ..color = inkColor
      ..style = PaintingStyle.fill;

    final accentFill = Paint()
      ..color = isSelected ? accentColor : inkColor
      ..style = PaintingStyle.fill;

    final bottomY = dockAnchored ? viewH : 22.4;

    switch (tool) {
      case CanvasTool.select:
      case CanvasTool.hand:
        break;

      // Drawing instruments (brush unmistakably shaped as a 2.5D paintbrush!)
      case CanvasTool.brush:
        _paint25DPaintbrush(
          canvas,
          face,
          sideShade,
          solidInk,
          accentFill,
          stroke,
          fineStroke,
          bottomY,
        );
      case CanvasTool.pen:
        _paint25DFountainPen(
          canvas,
          face,
          sideShade,
          solidInk,
          accentFill,
          stroke,
          fineStroke,
          bottomY,
        );
      case CanvasTool.highlight:
        _paint25DHighlighter(
          canvas,
          face,
          sideShade,
          accentFill,
          stroke,
          fineStroke,
          bottomY,
        );
      case CanvasTool.eraser:
        _paint25DEraser(
          canvas,
          face,
          sideShade,
          deepShade,
          stroke,
          fineStroke,
          bottomY,
        );
      case CanvasTool.laser:
        _paint25DLaserStylus(
          canvas,
          face,
          sideShade,
          accentFill,
          stroke,
          bottomY,
        );
      case CanvasTool.annotate:
        _paint25DPushPin(
          canvas,
          face,
          sideShade,
          deepShade,
          accentFill,
          stroke,
        );

      // Geometry & Connectors as 2.5D canvas objects
      case CanvasTool.frame:
        _paint25DFrame(
          canvas,
          face,
          sideShade,
          deepShade,
          accentFill,
          stroke,
          fineStroke,
        );
      case CanvasTool.rectangle:
        _draw25DBox(
          canvas,
          const Rect.fromLTRB(3.8, 5.2, 17.6, 17.0),
          2.8,
          2.8,
          face,
          sideShade,
          deepShade,
          stroke,
          radius: 1.8,
        );
        for (final corner in [
          const Offset(3.8, 5.2),
          const Offset(17.6, 5.2),
          const Offset(3.8, 17.0),
          const Offset(17.6, 17.0),
        ]) {
          canvas.drawCircle(corner, 1.25, accentFill);
        }
      case CanvasTool.ellipse:
        _draw25DCylinder(
          canvas,
          const Offset(12.0, 10.6),
          7.6,
          5.2,
          3.6,
          face,
          deepShade,
          stroke,
        );
        canvas.drawCircle(const Offset(12.0, 10.6), 1.3, accentFill);
      case CanvasTool.diamond:
        _draw25DExtrudedPoly(
          canvas,
          const [
            Offset(11.4, 3.4),
            Offset(18.8, 10.4),
            Offset(11.4, 17.4),
            Offset(4.0, 10.4),
          ],
          1.4,
          3.2,
          face,
          deepShade,
          stroke,
        );
        canvas.drawCircle(const Offset(11.4, 10.4), 1.3, accentFill);
      case CanvasTool.cylinder:
        _draw25DCylinder(
          canvas,
          const Offset(12.0, 7.2),
          7.0,
          3.0,
          9.8,
          face,
          sideShade,
          stroke,
        );
        canvas.drawOval(const Rect.fromLTRB(7.5, 5.4, 16.5, 9.0), sideShade);
      case CanvasTool.parallelogram:
        _draw25DExtrudedPoly(
          canvas,
          const [
            Offset(7.2, 5.2),
            Offset(19.6, 5.2),
            Offset(15.8, 16.2),
            Offset(3.4, 16.2),
          ],
          1.8,
          2.8,
          face,
          deepShade,
          stroke,
        );
      case CanvasTool.line:
        _draw25DBarLine(
          canvas,
          const Offset(5.2, 17.6),
          const Offset(18.6, 6.2),
          face,
          sideShade,
          accentFill,
          stroke,
        );
      case CanvasTool.arrow:
        _paint25DArrow(canvas, face, sideShade, deepShade, accentFill, stroke);
      case CanvasTool.connector:
        _paint25DElbowConnector(canvas, face, deepShade, accentFill, stroke);
      case CanvasTool.diagramShape:
        _draw25DCylinder(
          canvas,
          const Offset(14.8, 8.2),
          4.4,
          3.0,
          2.4,
          face,
          sideShade,
          stroke,
        );
        _draw25DBox(
          canvas,
          const Rect.fromLTRB(4.0, 10.2, 11.4, 17.0),
          1.8,
          2.0,
          face,
          sideShade,
          deepShade,
          stroke,
          radius: 1.2,
        );
        _draw25DExtrudedPoly(
          canvas,
          const [Offset(14.5, 10.8), Offset(19.6, 17.8), Offset(9.4, 17.8)],
          1.4,
          2.0,
          face,
          deepShade,
          stroke,
        );

      // Diagrams, Charts & Math in 2.5D
      case CanvasTool.mindMap:
        canvas.drawLine(
          const Offset(8.6, 12.6),
          const Offset(16.6, 7.6),
          stroke,
        );
        canvas.drawLine(
          const Offset(8.6, 12.6),
          const Offset(17.2, 12.6),
          stroke,
        );
        canvas.drawLine(
          const Offset(8.6, 12.6),
          const Offset(16.6, 17.6),
          stroke,
        );
        _draw25DCylinder(
          canvas,
          const Offset(6.8, 12.0),
          3.1,
          2.2,
          1.8,
          face,
          deepShade,
          stroke,
        );
        canvas.drawCircle(const Offset(6.8, 12.0), 1.2, accentFill);
        for (final p in [
          const Offset(17.2, 7.0),
          const Offset(17.8, 12.0),
          const Offset(17.2, 17.0),
        ]) {
          _draw25DCylinder(canvas, p, 2.2, 1.6, 1.4, face, sideShade, stroke);
        }
      case CanvasTool.mermaid:
        canvas.drawLine(
          const Offset(11.5, 8.2),
          const Offset(11.5, 11.8),
          stroke,
        );
        canvas.drawLine(
          const Offset(6.8, 11.8),
          const Offset(16.2, 11.8),
          stroke,
        );
        canvas.drawLine(
          const Offset(6.8, 11.8),
          const Offset(6.8, 14.4),
          stroke,
        );
        canvas.drawLine(
          const Offset(16.2, 11.8),
          const Offset(16.2, 14.4),
          stroke,
        );
        _draw25DBox(
          canvas,
          const Rect.fromLTRB(7.8, 3.6, 15.2, 7.8),
          1.4,
          1.6,
          face,
          sideShade,
          deepShade,
          stroke,
          radius: 1.0,
        );
        _draw25DBox(
          canvas,
          const Rect.fromLTRB(3.6, 14.2, 9.6, 18.2),
          1.4,
          1.6,
          face,
          sideShade,
          deepShade,
          stroke,
          radius: 1.0,
        );
        _draw25DBox(
          canvas,
          const Rect.fromLTRB(13.0, 14.2, 19.0, 18.2),
          1.4,
          1.6,
          face,
          sideShade,
          deepShade,
          stroke,
          radius: 1.0,
        );
      case CanvasTool.aiFlowNode:
        _draw25DBox(
          canvas,
          const Rect.fromLTRB(4.0, 5.8, 18.2, 16.4),
          2.2,
          2.4,
          face,
          sideShade,
          deepShade,
          stroke,
          radius: 2.0,
        );
        canvas.drawCircle(const Offset(3.0, 11.2), 1.3, accentFill);
        canvas.drawCircle(const Offset(19.2, 11.2), 1.3, accentFill);
        final spark = Path()
          ..moveTo(11.1, 7.8)
          ..lineTo(12.2, 10.2)
          ..lineTo(14.6, 11.1)
          ..lineTo(12.2, 12.0)
          ..lineTo(11.1, 14.4)
          ..lineTo(10.0, 12.0)
          ..lineTo(7.6, 11.1)
          ..lineTo(10.0, 10.2)
          ..close();
        canvas.drawPath(spark, accentFill);
      case CanvasTool.mathNode:
        _draw25DBox(
          canvas,
          const Rect.fromLTRB(4.0, 4.8, 18.0, 17.2),
          2.2,
          2.4,
          face,
          sideShade,
          deepShade,
          stroke,
          radius: 1.8,
        );
        canvas.drawPath(
          Path()
            ..moveTo(14.0, 7.8)
            ..lineTo(8.2, 7.8)
            ..lineTo(12.0, 11.0)
            ..lineTo(8.2, 14.2)
            ..lineTo(14.0, 14.2),
          stroke,
        );
        canvas.drawCircle(const Offset(15.6, 14.2), 1.0, accentFill);
      case CanvasTool.chart:
        // Base platform + 3 true 2.5D extruded column bars
        _draw25DExtrudedPoly(
          canvas,
          const [
            Offset(3.2, 17.4),
            Offset(18.8, 17.4),
            Offset(20.6, 19.8),
            Offset(4.8, 19.8),
          ],
          0.0,
          1.4,
          sideShade,
          deepShade,
          stroke,
        );
        _draw25DBox(
          canvas,
          const Rect.fromLTRB(4.8, 11.6, 8.0, 17.8),
          1.6,
          1.4,
          face,
          sideShade,
          deepShade,
          stroke,
          radius: 0.6,
        );
        _draw25DBox(
          canvas,
          const Rect.fromLTRB(9.8, 5.2, 13.0, 17.8),
          1.6,
          1.4,
          isSelected ? accentFill : face,
          sideShade,
          deepShade,
          stroke,
          radius: 0.6,
        );
        _draw25DBox(
          canvas,
          const Rect.fromLTRB(14.8, 8.8, 18.0, 17.8),
          1.6,
          1.4,
          face,
          sideShade,
          deepShade,
          stroke,
          radius: 0.6,
        );

      // Text & Notes in 2.5D
      case CanvasTool.text:
        _draw25DBox(
          canvas,
          const Rect.fromLTRB(4.2, 4.4, 17.8, 17.4),
          2.2,
          2.4,
          face,
          sideShade,
          deepShade,
          stroke,
          radius: 2.0,
        );
        canvas.drawLine(
          const Offset(7.8, 14.6),
          const Offset(11.0, 6.8),
          stroke,
        );
        canvas.drawLine(
          const Offset(11.0, 6.8),
          const Offset(14.2, 14.6),
          stroke,
        );
        canvas.drawLine(
          const Offset(8.8, 12.2),
          const Offset(13.2, 12.2),
          fineStroke,
        );
        canvas.drawCircle(const Offset(11.0, 6.8), 1.1, accentFill);
      case CanvasTool.stickyNote:
        _paint25DStickyNote(
          canvas,
          face,
          sideShade,
          deepShade,
          stroke,
          fineStroke,
        );
      case CanvasTool.stickyStack:
        _draw25DBox(
          canvas,
          const Rect.fromLTRB(7.0, 3.8, 18.6, 14.4),
          1.4,
          1.6,
          face,
          sideShade,
          deepShade,
          fineStroke,
          radius: 1.4,
        );
        _draw25DBox(
          canvas,
          const Rect.fromLTRB(5.2, 5.6, 16.8, 16.2),
          1.6,
          1.8,
          face,
          sideShade,
          deepShade,
          fineStroke,
          radius: 1.4,
        );
        _draw25DBox(
          canvas,
          const Rect.fromLTRB(3.4, 7.6, 15.0, 18.2),
          1.8,
          2.0,
          face,
          sideShade,
          deepShade,
          stroke,
          radius: 1.4,
        );
        canvas.drawLine(
          const Offset(6.0, 11.4),
          const Offset(12.4, 11.4),
          fineStroke,
        );
      case CanvasTool.document:
        _draw25DBox(
          canvas,
          const Rect.fromLTRB(5.0, 3.8, 17.0, 18.0),
          2.2,
          2.4,
          face,
          sideShade,
          deepShade,
          stroke,
          radius: 1.6,
        );
        canvas.drawRect(const Rect.fromLTRB(7.2, 6.6, 12.0, 8.2), accentFill);
        canvas.drawLine(
          const Offset(7.2, 10.6),
          const Offset(14.6, 10.6),
          fineStroke,
        );
        canvas.drawLine(
          const Offset(7.2, 13.0),
          const Offset(14.6, 13.0),
          fineStroke,
        );
        canvas.drawLine(
          const Offset(7.2, 15.4),
          const Offset(12.2, 15.4),
          fineStroke,
        );
      case CanvasTool.colorSwatch:
        canvas.save();
        canvas.translate(8.4, 17.4);
        canvas.rotate(0.45);
        _draw25DBox(
          canvas,
          const Rect.fromLTRB(-2.2, -12.0, 3.4, 1.2),
          1.2,
          1.2,
          face,
          sideShade,
          deepShade,
          stroke,
          radius: 1.2,
        );
        canvas.restore();
        canvas.save();
        canvas.translate(8.4, 17.4);
        canvas.rotate(0.20);
        _draw25DBox(
          canvas,
          const Rect.fromLTRB(-2.2, -12.0, 3.4, 1.2),
          1.2,
          1.2,
          face,
          sideShade,
          deepShade,
          stroke,
          radius: 1.2,
        );
        canvas.restore();
        _draw25DBox(
          canvas,
          const Rect.fromLTRB(5.6, 4.6, 11.4, 18.0),
          1.5,
          1.6,
          face,
          sideShade,
          deepShade,
          stroke,
          radius: 1.2,
        );
        canvas.drawRect(const Rect.fromLTRB(6.9, 6.0, 10.1, 10.4), accentFill);
      case CanvasTool.codeBlock:
        _draw25DBox(
          canvas,
          const Rect.fromLTRB(3.6, 4.8, 18.4, 17.2),
          2.2,
          2.4,
          face,
          sideShade,
          deepShade,
          stroke,
          radius: 1.8,
        );
        canvas.drawLine(
          const Offset(3.6, 8.2),
          const Offset(18.4, 8.2),
          fineStroke,
        );
        canvas.drawPath(
          Path()
            ..moveTo(8.6, 10.6)
            ..lineTo(6.4, 12.6)
            ..lineTo(8.6, 14.6),
          stroke,
        );
        canvas.drawPath(
          Path()
            ..moveTo(13.4, 10.6)
            ..lineTo(15.6, 12.6)
            ..lineTo(13.4, 14.6),
          stroke,
        );
        canvas.drawLine(
          const Offset(11.8, 10.2),
          const Offset(10.2, 15.0),
          stroke,
        );
        canvas.drawCircle(const Offset(6.0, 6.5), 0.9, accentFill);
      case CanvasTool.flipCard:
        _draw25DBox(
          canvas,
          const Rect.fromLTRB(6.8, 4.4, 18.8, 14.8),
          1.6,
          1.8,
          face,
          sideShade,
          deepShade,
          fineStroke,
          radius: 1.6,
        );
        _draw25DBox(
          canvas,
          const Rect.fromLTRB(3.8, 7.2, 16.0, 17.6),
          2.0,
          2.2,
          face,
          sideShade,
          deepShade,
          stroke,
          radius: 1.6,
        );
        canvas.drawArc(
          const Rect.fromLTRB(7.0, 9.8, 13.0, 14.8),
          math.pi * 0.2,
          math.pi * 1.4,
          false,
          stroke,
        );
        canvas.drawCircle(const Offset(12.2, 10.8), 1.0, accentFill);

      // Structure & Layout objects in 2.5D
      case CanvasTool.focusTimer:
        canvas.drawCircle(const Offset(13, 14), 8, deepShade);
        canvas.drawCircle(const Offset(11, 12), 8, face);
        canvas.drawCircle(const Offset(11, 12), 8, stroke);
        canvas.drawLine(const Offset(9, 2), const Offset(13, 2), stroke);
        canvas.drawLine(const Offset(11, 12), const Offset(15, 8), stroke);
        canvas.drawCircle(const Offset(11, 12), 1.5, accentFill);
      case CanvasTool.calendar:
      case CanvasTool.kanban:
      case CanvasTool.agenda:
      case CanvasTool.checklist:
        _draw25DBox(
          canvas,
          const Rect.fromLTRB(3, 5, 19, 18),
          2,
          2.4,
          face,
          sideShade,
          deepShade,
          stroke,
          radius: 2,
        );
        if (tool == CanvasTool.calendar) {
          for (final x in [7.0, 15.0]) {
            canvas.drawLine(Offset(x, 3), Offset(x, 7), stroke);
          }
          canvas.drawLine(const Offset(3, 9), const Offset(19, 9), fineStroke);
          for (final x in [7.0, 11.0, 15.0]) {
            canvas.drawCircle(Offset(x, 11.5), 1, accentFill);
            canvas.drawCircle(Offset(x, 15), 1, accentFill);
          }
        } else if (tool == CanvasTool.kanban) {
          for (final (x, h) in [(5.0, 6.0), (9.5, 9.0), (14.0, 4.0)]) {
            canvas.drawRect(Rect.fromLTWH(x, 7, 3, h), accentFill);
          }
        } else {
          if (tool == CanvasTool.checklist) {
            canvas.drawRect(const Rect.fromLTRB(8, 3, 14, 6), accentFill);
          }
          for (final y in [9.0, 12.0, 15.0]) {
            canvas.drawLine(Offset(9, y), Offset(16, y), fineStroke);
            if (tool == CanvasTool.agenda) {
              canvas.drawCircle(Offset(6, y), 1, accentFill);
            } else {
              canvas.drawRect(
                Rect.fromCenter(center: Offset(6, y), width: 1.8, height: 1.8),
                fineStroke,
              );
            }
          }
        }
      case CanvasTool.todoList:
        _draw25DBox(
          canvas,
          const Rect.fromLTRB(4.6, 4.2, 17.6, 18.0),
          2.2,
          2.4,
          face,
          sideShade,
          deepShade,
          stroke,
          radius: 1.8,
        );
        canvas.drawRect(const Rect.fromLTRB(6.8, 7.2, 9.4, 9.8), accentFill);
        canvas.drawLine(
          const Offset(11.0, 8.5),
          const Offset(15.4, 8.5),
          fineStroke,
        );
        canvas.drawRect(const Rect.fromLTRB(6.8, 11.6, 9.4, 14.2), fineStroke);
        canvas.drawLine(
          const Offset(11.0, 12.9),
          const Offset(15.4, 12.9),
          fineStroke,
        );
      case CanvasTool.tableGrid:
        _draw25DBox(
          canvas,
          const Rect.fromLTRB(3.6, 4.8, 18.4, 17.4),
          2.2,
          2.4,
          face,
          sideShade,
          deepShade,
          stroke,
          radius: 1.6,
        );
        canvas.drawRect(
          const Rect.fromLTRB(3.6, 4.8, 18.4, 8.0),
          isSelected ? accentFill : deepShade,
        );
        canvas.drawRect(const Rect.fromLTRB(3.6, 4.8, 18.4, 8.0), stroke);
        canvas.drawLine(
          const Offset(3.6, 12.6),
          const Offset(18.4, 12.6),
          fineStroke,
        );
        canvas.drawLine(
          const Offset(8.6, 8.0),
          const Offset(8.6, 17.4),
          fineStroke,
        );
        canvas.drawLine(
          const Offset(13.4, 8.0),
          const Offset(13.4, 17.4),
          fineStroke,
        );
      case CanvasTool.columnContainer:
        _draw25DBox(
          canvas,
          const Rect.fromLTRB(3.6, 4.8, 18.4, 17.2),
          2.2,
          2.4,
          face,
          sideShade,
          deepShade,
          stroke,
          radius: 1.6,
        );
        canvas.drawLine(
          const Offset(8.6, 4.8),
          const Offset(8.6, 17.2),
          stroke,
        );
        canvas.drawLine(
          const Offset(13.4, 4.8),
          const Offset(13.4, 17.2),
          stroke,
        );
        canvas.drawLine(
          const Offset(5.2, 8.6),
          const Offset(7.0, 8.6),
          fineStroke,
        );
        canvas.drawLine(
          const Offset(10.0, 8.6),
          const Offset(11.8, 8.6),
          fineStroke,
        );
        canvas.drawLine(
          const Offset(15.0, 8.6),
          const Offset(16.8, 8.6),
          fineStroke,
        );
      case CanvasTool.moodboard:
        _draw25DBox(
          canvas,
          const Rect.fromLTRB(3.6, 4.4, 10.2, 17.6),
          1.6,
          1.8,
          face,
          sideShade,
          deepShade,
          stroke,
          radius: 1.4,
        );
        _draw25DBox(
          canvas,
          const Rect.fromLTRB(12.2, 4.4, 18.6, 10.2),
          1.6,
          1.8,
          face,
          sideShade,
          deepShade,
          stroke,
          radius: 1.4,
        );
        _draw25DBox(
          canvas,
          const Rect.fromLTRB(12.2, 11.8, 18.6, 17.6),
          1.6,
          1.8,
          face,
          sideShade,
          deepShade,
          stroke,
          radius: 1.4,
        );
        canvas.drawCircle(const Offset(15.4, 7.2), 1.2, accentFill);
      case CanvasTool.nestedBoard:
        _draw25DBox(
          canvas,
          const Rect.fromLTRB(3.6, 4.6, 18.4, 17.4),
          2.2,
          2.4,
          face,
          sideShade,
          deepShade,
          stroke,
          radius: 1.8,
        );
        canvas.drawLine(
          const Offset(3.6, 8.4),
          const Offset(18.4, 8.4),
          stroke,
        );
        _draw25DBox(
          canvas,
          const Rect.fromLTRB(5.8, 10.2, 12.2, 15.2),
          1.2,
          1.2,
          face,
          sideShade,
          deepShade,
          stroke,
          radius: 1.0,
        );
        canvas.drawRect(
          const Rect.fromLTRB(14.2, 10.2, 16.4, 15.2),
          accentFill,
        );
      case CanvasTool.component:
        for (final pt in [
          const Offset(11.4, 5.8),
          const Offset(16.8, 11.0),
          const Offset(11.4, 16.2),
          const Offset(6.0, 11.0),
        ]) {
          _draw25DExtrudedPoly(
            canvas,
            [
              Offset(pt.dx, pt.dy - 2.6),
              Offset(pt.dx + 2.6, pt.dy),
              Offset(pt.dx, pt.dy + 2.6),
              Offset(pt.dx - 2.6, pt.dy),
            ],
            1.0,
            1.6,
            face,
            deepShade,
            stroke,
          );
        }
        canvas.drawCircle(const Offset(11.4, 11.0), 1.6, accentFill);
      case CanvasTool.actionButton:
        // Tactile 2.5D push-button keycap
        _draw25DBox(
          canvas,
          const Rect.fromLTRB(3.6, 6.8, 18.2, 14.8),
          2.0,
          3.2,
          face,
          sideShade,
          deepShade,
          stroke,
          radius: 3.0,
        );
        canvas.drawCircle(const Offset(8.2, 10.8), 1.9, accentFill);
        canvas.drawLine(
          const Offset(11.6, 10.8),
          const Offset(15.6, 10.8),
          stroke,
        );
      case CanvasTool.matrix2x2:
        _draw25DBox(
          canvas,
          const Rect.fromLTRB(4.0, 4.4, 18.0, 17.6),
          2.2,
          2.4,
          face,
          sideShade,
          deepShade,
          stroke,
          radius: 1.6,
        );
        canvas.drawLine(
          const Offset(11.0, 4.4),
          const Offset(11.0, 17.6),
          fineStroke,
        );
        canvas.drawLine(
          const Offset(4.0, 11.0),
          const Offset(18.0, 11.0),
          fineStroke,
        );
        canvas.drawCircle(const Offset(7.5, 7.6), 1.4, accentFill);
        canvas.drawCircle(const Offset(14.5, 14.4), 1.4, stroke);
      case CanvasTool.timeline:
        _draw25DBox(
          canvas,
          const Rect.fromLTRB(3.2, 11.0, 19.2, 13.8),
          1.4,
          1.8,
          face,
          sideShade,
          deepShade,
          stroke,
          radius: 1.0,
        );
        _draw25DBox(
          canvas,
          const Rect.fromLTRB(5.2, 5.2, 9.2, 9.2),
          1.2,
          1.4,
          face,
          sideShade,
          deepShade,
          stroke,
          radius: 0.8,
        );
        _draw25DBox(
          canvas,
          const Rect.fromLTRB(10.4, 15.2, 14.4, 19.0),
          1.2,
          1.4,
          isSelected ? accentFill : face,
          sideShade,
          deepShade,
          stroke,
          radius: 0.8,
        );
        _draw25DBox(
          canvas,
          const Rect.fromLTRB(14.6, 5.2, 18.6, 9.2),
          1.2,
          1.4,
          face,
          sideShade,
          deepShade,
          stroke,
          radius: 0.8,
        );

      // Media, 3D & Cards in 2.5D
      case CanvasTool.image:
        _draw25DBox(
          canvas,
          const Rect.fromLTRB(3.8, 4.8, 18.2, 17.2),
          2.2,
          2.4,
          face,
          sideShade,
          deepShade,
          stroke,
          radius: 1.6,
        );
        canvas.drawPath(
          Path()
            ..moveTo(5.2, 16.0)
            ..lineTo(9.2, 11.2)
            ..lineTo(12.2, 14.0)
            ..lineTo(15.0, 10.2)
            ..lineTo(17.2, 16.0),
          stroke,
        );
        canvas.drawCircle(const Offset(8.4, 8.2), 1.3, accentFill);
      case CanvasTool.fileCard:
        _draw25DExtrudedPoly(
          canvas,
          const [
            Offset(5.2, 3.8),
            Offset(13.2, 3.8),
            Offset(16.8, 7.4),
            Offset(16.8, 18.2),
            Offset(5.2, 18.2),
          ],
          2.0,
          2.4,
          face,
          deepShade,
          stroke,
        );
        canvas.drawLine(
          const Offset(13.2, 3.8),
          const Offset(13.2, 7.4),
          fineStroke,
        );
        canvas.drawLine(
          const Offset(13.2, 7.4),
          const Offset(16.8, 7.4),
          fineStroke,
        );
        canvas.drawLine(
          const Offset(7.6, 11.2),
          const Offset(14.4, 11.2),
          fineStroke,
        );
        canvas.drawLine(
          const Offset(7.6, 14.4),
          const Offset(12.8, 14.4),
          fineStroke,
        );
      case CanvasTool.model3d:
        _paint25DIsometricCube(
          canvas,
          face,
          sideShade,
          deepShade,
          accentFill,
          stroke,
        );
      case CanvasTool.linkCard:
        canvas.save();
        canvas.translate(11.6, 11.6);
        canvas.rotate(-math.pi / 4);
        _draw25DBox(
          canvas,
          const Rect.fromLTRB(-7.4, -3.2, 1.4, 2.8),
          1.2,
          1.8,
          face,
          sideShade,
          deepShade,
          stroke,
          radius: 2.8,
        );
        _draw25DBox(
          canvas,
          const Rect.fromLTRB(-1.2, -2.6, 7.4, 3.4),
          1.2,
          1.8,
          face,
          sideShade,
          deepShade,
          stroke,
          radius: 2.8,
        );
        canvas.drawCircle(Offset.zero, 1.3, accentFill);
        canvas.restore();
      case CanvasTool.videoCard:
        _draw25DBox(
          canvas,
          const Rect.fromLTRB(3.6, 5.2, 18.4, 16.8),
          2.2,
          2.4,
          face,
          sideShade,
          deepShade,
          stroke,
          radius: 1.8,
        );
        canvas.drawPath(
          Path()
            ..moveTo(9.2, 8.2)
            ..lineTo(14.6, 11.0)
            ..lineTo(9.2, 13.8)
            ..close(),
          accentFill,
        );
      case CanvasTool.audioCard:
        _draw25DBox(
          canvas,
          const Rect.fromLTRB(3.6, 6.0, 18.4, 16.0),
          2.0,
          2.4,
          face,
          sideShade,
          deepShade,
          stroke,
          radius: 3.0,
        );
        for (final bar in [
          (7.0, 9.4, 12.6, false),
          (9.8, 7.6, 14.4, true),
          (12.6, 8.6, 13.4, false),
          (15.4, 9.8, 12.2, false),
        ]) {
          canvas.drawLine(
            Offset(bar.$1, bar.$2),
            Offset(bar.$1, bar.$3),
            bar.$4
                ? (Paint()
                    ..color = isSelected ? accentColor : inkColor
                    ..strokeWidth = 1.6
                    ..strokeCap = StrokeCap.round)
                : stroke,
          );
        }
      case CanvasTool.mapCard:
        _paint25DFoldedMap(
          canvas,
          face,
          sideShade,
          deepShade,
          accentFill,
          stroke,
          fineStroke,
        );
      case CanvasTool.embed:
        _draw25DBox(
          canvas,
          const Rect.fromLTRB(3.6, 4.8, 18.4, 17.2),
          2.2,
          2.4,
          face,
          sideShade,
          deepShade,
          stroke,
          radius: 1.6,
        );
        canvas.drawLine(
          const Offset(3.6, 8.2),
          const Offset(18.4, 8.2),
          fineStroke,
        );
        canvas.drawCircle(const Offset(6.2, 6.5), 0.9, accentFill);
        canvas.drawRect(const Rect.fromLTRB(6.6, 10.4, 15.4, 15.0), fineStroke);

      // Feedback & Interactive widgets in 2.5D
      case CanvasTool.comment:
        _draw25DExtrudedPoly(
          canvas,
          const [
            Offset(4.0, 4.8),
            Offset(17.8, 4.8),
            Offset(17.8, 14.6),
            Offset(9.8, 14.6),
            Offset(6.0, 18.2),
            Offset(6.0, 14.6),
            Offset(4.0, 14.6),
          ],
          2.0,
          2.4,
          face,
          deepShade,
          stroke,
        );
        canvas.drawLine(
          const Offset(7.0, 8.6),
          const Offset(14.6, 8.6),
          fineStroke,
        );
        canvas.drawLine(
          const Offset(7.0, 11.4),
          const Offset(12.2, 11.4),
          fineStroke,
        );
      case CanvasTool.poll:
        _draw25DBox(
          canvas,
          const Rect.fromLTRB(4.0, 4.6, 18.0, 17.4),
          2.2,
          2.4,
          face,
          sideShade,
          deepShade,
          stroke,
          radius: 1.8,
        );
        canvas.drawRect(const Rect.fromLTRB(6.4, 7.2, 14.8, 9.2), accentFill);
        canvas.drawRect(const Rect.fromLTRB(6.4, 10.6, 11.2, 12.6), stroke);
        canvas.drawRect(const Rect.fromLTRB(6.4, 14.0, 13.0, 16.0), stroke);
      case CanvasTool.alignmentScale:
        _draw25DBox(
          canvas,
          const Rect.fromLTRB(3.4, 10.2, 18.6, 13.2),
          1.4,
          1.8,
          face,
          sideShade,
          deepShade,
          stroke,
          radius: 1.4,
        );
        _draw25DCylinder(
          canvas,
          const Offset(11.4, 11.0),
          2.8,
          2.2,
          2.0,
          face,
          deepShade,
          stroke,
        );
        canvas.drawCircle(const Offset(11.4, 11.0), 1.1, accentFill);
      case CanvasTool.spinnerWheel:
        _draw25DCylinder(
          canvas,
          const Offset(12.0, 10.4),
          7.6,
          5.4,
          3.6,
          face,
          deepShade,
          stroke,
        );
        final wedge = Path()
          ..moveTo(12.0, 10.4)
          ..lineTo(12.0, 5.2)
          ..arcTo(
            const Rect.fromLTRB(4.4, 5.0, 19.6, 15.8),
            -math.pi / 2,
            math.pi * 0.42,
            false,
          )
          ..close();
        canvas.drawPath(wedge, accentFill);
        canvas.drawCircle(const Offset(12.0, 10.4), 1.6, face);
        canvas.drawCircle(const Offset(12.0, 10.4), 1.6, stroke);

      // Sketch & Paper pads + Zoom loupe in 2.5D
      case CanvasTool.sketchCard:
        _draw25DBox(
          canvas,
          const Rect.fromLTRB(4.2, 4.4, 17.8, 18.0),
          2.2,
          2.4,
          face,
          sideShade,
          deepShade,
          stroke,
          radius: 1.6,
        );
        for (final x in [7.4, 11.0, 14.6]) {
          canvas.drawLine(Offset(x, 3.0), Offset(x, 5.4), stroke);
        }
        canvas.drawPath(
          Path()
            ..moveTo(6.8, 14.2)
            ..quadraticBezierTo(9.2, 9.0, 11.2, 11.8)
            ..quadraticBezierTo(13.2, 14.4, 15.2, 9.4),
          stroke,
        );
        canvas.drawCircle(const Offset(15.2, 9.4), 1.0, accentFill);
      case CanvasTool.drawingPaper:
        _paint25DOpenBook(
          canvas,
          face,
          sideShade,
          deepShade,
          stroke,
          fineStroke,
        );
      case CanvasTool.zoom:
        _draw25DCylinder(
          canvas,
          const Offset(10.2, 9.6),
          5.6,
          4.8,
          2.4,
          face,
          deepShade,
          stroke,
        );
        _draw25DBarLine(
          canvas,
          const Offset(14.0, 13.4),
          const Offset(19.2, 18.6),
          face,
          sideShade,
          accentFill,
          stroke,
        );
        canvas.drawLine(
          const Offset(8.4, 9.6),
          const Offset(12.0, 9.6),
          fineStroke,
        );
        canvas.drawLine(
          const Offset(10.2, 7.8),
          const Offset(10.2, 11.4),
          fineStroke,
        );
    }

    canvas.restore();
  }

  // --- Shared 2.5D Procedural Geometry Helpers ---

  void _draw25DBox(
    Canvas canvas,
    Rect rect,
    double dx,
    double dy,
    Paint topFace,
    Paint rightWall,
    Paint bottomWall,
    Paint stroke, {
    double radius = 1.6,
  }) {
    final backRect = rect.shift(Offset(dx, dy));
    final backRR = RRect.fromRectAndRadius(backRect, Radius.circular(radius));
    final frontRR = RRect.fromRectAndRadius(rect, Radius.circular(radius));

    // Bottom extruded wall
    final bottomPoly = Path()
      ..moveTo(rect.left + radius, rect.bottom)
      ..lineTo(rect.right - radius, rect.bottom)
      ..lineTo(backRect.right - radius, backRect.bottom)
      ..lineTo(backRect.left + radius, backRect.bottom)
      ..close();
    canvas.drawPath(bottomPoly, bottomWall);

    // Right extruded wall
    final rightPoly = Path()
      ..moveTo(rect.right, rect.top + radius)
      ..lineTo(backRect.right, backRect.top + radius)
      ..lineTo(backRect.right, backRect.bottom - radius)
      ..lineTo(rect.right, rect.bottom - radius)
      ..close();
    canvas.drawPath(rightPoly, rightWall);

    canvas.drawRRect(backRR, deepShadowStroke(bottomWall));
    canvas.drawRRect(backRR, stroke);
    canvas.drawRRect(frontRR, topFace);
    canvas.drawRRect(frontRR, stroke);
  }

  Paint deepShadowStroke(Paint base) => base;

  void _draw25DCylinder(
    Canvas canvas,
    Offset topCenter,
    double rx,
    double ry,
    double depth,
    Paint topFace,
    Paint wallShade,
    Paint stroke,
  ) {
    final topRect = Rect.fromCenter(
      center: topCenter,
      width: rx * 2,
      height: ry * 2,
    );
    final wall = Path()
      ..moveTo(topCenter.dx - rx, topCenter.dy)
      ..lineTo(topCenter.dx - rx, topCenter.dy + depth)
      ..arcToPoint(
        Offset(topCenter.dx + rx, topCenter.dy + depth),
        radius: Radius.elliptical(rx, ry),
        clockwise: false,
      )
      ..lineTo(topCenter.dx + rx, topCenter.dy)
      ..close();
    canvas.drawPath(wall, wallShade);
    canvas.drawPath(wall, stroke);
    canvas.drawOval(topRect, topFace);
    canvas.drawOval(topRect, stroke);
  }

  void _draw25DExtrudedPoly(
    Canvas canvas,
    List<Offset> pts,
    double dx,
    double dy,
    Paint topFace,
    Paint sideWall,
    Paint stroke,
  ) {
    final backPts = [for (final p in pts) p + Offset(dx, dy)];
    final backPath = Path()..addPolygon(backPts, true);
    canvas.drawPath(backPath, sideWall);
    canvas.drawPath(backPath, stroke);

    for (var i = 0; i < pts.length; i++) {
      final next = (i + 1) % pts.length;
      final side = Path()
        ..moveTo(pts[i].dx, pts[i].dy)
        ..lineTo(pts[next].dx, pts[next].dy)
        ..lineTo(backPts[next].dx, backPts[next].dy)
        ..lineTo(backPts[i].dx, backPts[i].dy)
        ..close();
      canvas.drawPath(side, sideWall);
    }

    final frontPath = Path()..addPolygon(pts, true);
    canvas.drawPath(frontPath, topFace);
    canvas.drawPath(frontPath, stroke);
  }

  void _draw25DBarLine(
    Canvas canvas,
    Offset start,
    Offset end,
    Paint face,
    Paint shade,
    Paint capFill,
    Paint stroke,
  ) {
    final dir = end - start;
    final len = math.max(1.0, dir.distance);
    final perp = Offset(-dir.dy / len, dir.dx / len) * 1.3;
    final quad = [start + perp, end + perp, end - perp, start - perp];
    _draw25DExtrudedPoly(canvas, quad, 1.0, 2.0, face, shade, stroke);
    canvas.drawCircle(start, 2.0, capFill);
    canvas.drawCircle(end, 2.0, capFill);
  }

  // --- Specific Architectural 2.5D Object Painters ---

  void _paint25DFrame(
    Canvas canvas,
    Paint face,
    Paint sideShade,
    Paint deepShade,
    Paint accentFill,
    Paint stroke,
    Paint fineStroke,
  ) {
    _draw25DBox(
      canvas,
      const Rect.fromLTRB(5.2, 5.2, 16.6, 16.4),
      2.4,
      2.6,
      face,
      sideShade,
      deepShade,
      stroke,
      radius: 1.2,
    );
    for (final seg in [
      (const Offset(5.2, 3.0), const Offset(5.2, 5.2)),
      (const Offset(16.6, 3.0), const Offset(16.6, 5.2)),
      (const Offset(3.0, 5.2), const Offset(5.2, 5.2)),
      (const Offset(3.0, 16.4), const Offset(5.2, 16.4)),
    ]) {
      canvas.drawLine(seg.$1, seg.$2, stroke);
    }
    canvas.drawRect(const Rect.fromLTRB(7.4, 7.6, 14.4, 14.0), fineStroke);
    canvas.drawCircle(const Offset(8.6, 9.0), 1.0, accentFill);
  }

  void _paint25DArrow(
    Canvas canvas,
    Paint face,
    Paint sideShade,
    Paint deepShade,
    Paint accentFill,
    Paint stroke,
  ) {
    _draw25DBarLine(
      canvas,
      const Offset(4.4, 17.6),
      const Offset(13.8, 8.2),
      face,
      sideShade,
      accentFill,
      stroke,
    );
    _draw25DExtrudedPoly(
      canvas,
      const [Offset(19.0, 4.0), Offset(11.4, 5.8), Offset(17.0, 11.4)],
      1.2,
      2.2,
      accentFill,
      deepShade,
      stroke,
    );
  }

  void _paint25DElbowConnector(
    Canvas canvas,
    Paint face,
    Paint deepShade,
    Paint accentFill,
    Paint stroke,
  ) {
    final shadowPipe = Path()
      ..moveTo(5.6, 8.0)
      ..lineTo(12.2, 8.0)
      ..lineTo(12.2, 18.0)
      ..lineTo(18.0, 18.0);
    canvas.drawPath(
      shadowPipe,
      Paint()
        ..color = deepShade.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    final pipe = Path()
      ..moveTo(4.6, 6.4)
      ..lineTo(11.2, 6.4)
      ..lineTo(11.2, 16.4)
      ..lineTo(17.2, 16.4);
    canvas.drawPath(pipe, stroke);
    _draw25DCylinder(
      canvas,
      const Offset(4.6, 6.0),
      2.0,
      1.4,
      1.6,
      face,
      deepShade,
      stroke,
    );
    _draw25DExtrudedPoly(
      canvas,
      const [Offset(19.6, 16.4), Offset(16.0, 14.0), Offset(16.0, 18.8)],
      0.8,
      1.6,
      accentFill,
      deepShade,
      stroke,
    );
  }

  void _paint25DStickyNote(
    Canvas canvas,
    Paint face,
    Paint sideShade,
    Paint deepShade,
    Paint stroke,
    Paint fineStroke,
  ) {
    _draw25DExtrudedPoly(
      canvas,
      const [
        Offset(4.0, 4.4),
        Offset(18.0, 4.4),
        Offset(18.0, 13.6),
        Offset(13.6, 18.0),
        Offset(4.0, 18.0),
      ],
      1.8,
      2.2,
      face,
      sideShade,
      stroke,
    );
    // 2.5D lifted dog-ear curl
    final curl = Path()
      ..moveTo(13.6, 18.0)
      ..lineTo(13.6, 13.6)
      ..lineTo(18.0, 13.6)
      ..close();
    canvas.drawPath(curl, deepShade);
    canvas.drawPath(curl, stroke);
    canvas.drawLine(
      const Offset(6.8, 8.6),
      const Offset(14.6, 8.6),
      fineStroke,
    );
    canvas.drawLine(
      const Offset(6.8, 11.8),
      const Offset(12.2, 11.8),
      fineStroke,
    );
  }

  void _paint25DIsometricCube(
    Canvas canvas,
    Paint face,
    Paint sideShade,
    Paint deepShade,
    Paint accentFill,
    Paint stroke,
  ) {
    final top = Path()
      ..moveTo(12.0, 3.6)
      ..lineTo(19.2, 7.6)
      ..lineTo(12.0, 11.6)
      ..lineTo(4.8, 7.6)
      ..close();
    final left = Path()
      ..moveTo(4.8, 7.6)
      ..lineTo(12.0, 11.6)
      ..lineTo(12.0, 19.8)
      ..lineTo(4.8, 15.8)
      ..close();
    final right = Path()
      ..moveTo(19.2, 7.6)
      ..lineTo(12.0, 11.6)
      ..lineTo(12.0, 19.8)
      ..lineTo(19.2, 15.8)
      ..close();
    canvas.drawPath(top, face);
    canvas.drawPath(left, sideShade);
    canvas.drawPath(right, deepShade);
    canvas.drawPath(top, stroke);
    canvas.drawPath(left, stroke);
    canvas.drawPath(right, stroke);
    canvas.drawCircle(const Offset(12.0, 11.6), 1.2, accentFill);
  }

  void _paint25DFoldedMap(
    Canvas canvas,
    Paint face,
    Paint sideShade,
    Paint deepShade,
    Paint accentFill,
    Paint stroke,
    Paint fineStroke,
  ) {
    final p1 = const [
      Offset(3.4, 6.2),
      Offset(9.0, 4.4),
      Offset(9.0, 16.8),
      Offset(3.4, 18.6),
    ];
    final p2 = const [
      Offset(9.0, 4.4),
      Offset(14.6, 6.6),
      Offset(14.6, 19.0),
      Offset(9.0, 16.8),
    ];
    final p3 = const [
      Offset(14.6, 6.6),
      Offset(19.8, 4.8),
      Offset(19.8, 17.2),
      Offset(14.6, 19.0),
    ];
    _draw25DExtrudedPoly(canvas, p1, 0.8, 1.4, face, sideShade, stroke);
    _draw25DExtrudedPoly(
      canvas,
      p2,
      0.8,
      1.4,
      sideShade,
      deepShade,
      fineStroke,
    );
    _draw25DExtrudedPoly(canvas, p3, 0.8, 1.4, face, sideShade, stroke);
    canvas.drawCircle(const Offset(14.8, 10.6), 1.7, accentFill);
  }

  void _paint25DOpenBook(
    Canvas canvas,
    Paint face,
    Paint sideShade,
    Paint deepShade,
    Paint stroke,
    Paint fineStroke,
  ) {
    _draw25DExtrudedPoly(
      canvas,
      const [
        Offset(3.4, 6.0),
        Offset(11.6, 4.8),
        Offset(11.6, 17.4),
        Offset(3.4, 18.6),
      ],
      0.8,
      1.8,
      face,
      sideShade,
      stroke,
    );
    _draw25DExtrudedPoly(
      canvas,
      const [
        Offset(11.6, 4.8),
        Offset(19.8, 6.0),
        Offset(19.8, 18.6),
        Offset(11.6, 17.4),
      ],
      0.8,
      1.8,
      face,
      deepShade,
      stroke,
    );
    canvas.drawLine(const Offset(5.6, 9.6), const Offset(9.4, 9.0), fineStroke);
    canvas.drawLine(
      const Offset(5.6, 12.8),
      const Offset(9.4, 12.2),
      fineStroke,
    );
    canvas.drawLine(
      const Offset(13.8, 9.0),
      const Offset(17.6, 9.6),
      fineStroke,
    );
    canvas.drawLine(
      const Offset(13.8, 12.2),
      const Offset(17.6, 12.8),
      fineStroke,
    );
  }

  // --- Physical 2.5D Studio Drawing Instruments ---

  // Sculpted 2.5D artist paintbrush (pointed soft bristle tip + crimped ferrule + tapered handle).
  void _paint25DPaintbrush(
    Canvas canvas,
    Paint face,
    Paint sideShade,
    Paint solidInk,
    Paint accentFill,
    Paint stroke,
    Paint fineStroke,
    double bottomY,
  ) {
    final tipY = dockAnchored ? 2.6 : 2.2;
    final ferruleTop = dockAnchored ? 12.2 : 10.6;
    final ferruleBottom = dockAnchored ? 16.8 : 14.8;

    // Tactile sculpted handle emerging cleanly from bottom edge
    final handle = Path()
      ..moveTo(8.0, bottomY)
      ..lineTo(8.6, ferruleBottom)
      ..lineTo(15.4, ferruleBottom)
      ..lineTo(16.0, bottomY);
    canvas.drawPath(Path.from(handle)..close(), face);
    canvas.drawPath(
      Path()
        ..moveTo(13.2, ferruleBottom)
        ..lineTo(15.4, ferruleBottom)
        ..lineTo(16.0, bottomY)
        ..lineTo(13.6, bottomY)
        ..close(),
      sideShade,
    );
    canvas.drawPath(handle, stroke);
    if (!dockAnchored) {
      canvas.drawLine(Offset(8.0, bottomY), Offset(16.0, bottomY), stroke);
    }

    // 2.5D cylindrical crimped metal ferrule
    final ferrule = Rect.fromLTRB(8.4, ferruleTop, 15.6, ferruleBottom);
    canvas.drawRect(ferrule, sideShade);
    canvas.drawRect(ferrule, stroke);
    canvas.drawLine(
      Offset(8.4, ferruleTop + 1.6),
      Offset(15.6, ferruleTop + 1.6),
      fineStroke,
    );
    canvas.drawLine(
      Offset(8.4, ferruleBottom - 1.5),
      Offset(15.6, ferruleBottom - 1.5),
      fineStroke,
    );

    // Sweeping organic tapered bristle tuft with inked dip tip
    final bristles = Path()
      ..moveTo(8.6, ferruleTop)
      ..quadraticBezierTo(7.4, (ferruleTop + tipY) / 2, 12.2, tipY)
      ..quadraticBezierTo(16.6, (ferruleTop + tipY) / 2 + 1.0, 15.4, ferruleTop)
      ..close();
    canvas.drawPath(bristles, face);
    final bristleTip = Path()
      ..moveTo(10.0, tipY + 4.0)
      ..quadraticBezierTo(11.0, tipY + 1.0, 12.2, tipY)
      ..quadraticBezierTo(13.5, tipY + 1.4, 14.0, tipY + 4.0)
      ..close();
    canvas.drawPath(bristleTip, accentFill);
    canvas.drawPath(bristles, stroke);
  }

  void _paint25DFountainPen(
    Canvas canvas,
    Paint face,
    Paint sideShade,
    Paint solidInk,
    Paint accentFill,
    Paint stroke,
    Paint fineStroke,
    double bottomY,
  ) {
    final neckY = dockAnchored ? 8.2 : 6.4;
    final tipY = dockAnchored ? 4.4 : 2.8;
    final midY = dockAnchored ? 16.5 : 14.2;
    final silhouette = Path()
      ..moveTo(6.2, bottomY)
      ..quadraticBezierTo(6.7, midY, 10.3, neckY)
      ..lineTo(12.0, tipY)
      ..lineTo(13.7, neckY)
      ..quadraticBezierTo(17.3, midY, 17.8, bottomY);
    canvas.drawPath(Path.from(silhouette)..close(), face);
    // 2.5D cylindrical right-side shadow tone
    final rightCurve = Path()
      ..moveTo(13.6, bottomY)
      ..quadraticBezierTo(14.0, midY, 12.7, neckY)
      ..lineTo(13.7, neckY)
      ..quadraticBezierTo(17.3, midY, 17.8, bottomY)
      ..close();
    canvas.drawPath(rightCurve, sideShade);
    canvas.drawPath(silhouette, stroke);
    if (!dockAnchored) {
      canvas.drawLine(Offset(6.2, bottomY), Offset(17.8, bottomY), stroke);
    }

    final nib = Path()
      ..moveTo(10.3, neckY)
      ..lineTo(12.0, tipY)
      ..lineTo(13.7, neckY)
      ..close();
    canvas.drawPath(nib, accentFill);
  }

  void _paint25DHighlighter(
    Canvas canvas,
    Paint face,
    Paint sideShade,
    Paint accentFill,
    Paint stroke,
    Paint fineStroke,
    double bottomY,
  ) {
    final bodyTopY = dockAnchored ? 15.2 : 12.2;
    final collarY = dockAnchored ? 9.8 : 7.6;
    final tipLeftY = dockAnchored ? 6.4 : 4.4;
    final tipRightY = dockAnchored ? 4.6 : 2.6;

    final barrel = Path()
      ..moveTo(5.6, bottomY)
      ..lineTo(5.6, bodyTopY + 2.4)
      ..quadraticBezierTo(5.6, bodyTopY, 8.6, bodyTopY - 1.4)
      ..lineTo(8.6, collarY)
      ..lineTo(15.4, collarY)
      ..lineTo(15.4, bodyTopY - 1.4)
      ..quadraticBezierTo(18.4, bodyTopY, 18.4, bodyTopY + 2.4)
      ..lineTo(18.4, bottomY);
    canvas.drawPath(Path.from(barrel)..close(), face);
    canvas.drawRect(
      Rect.fromLTRB(14.2, bodyTopY + 0.6, 18.4, bottomY),
      sideShade,
    );
    canvas.drawPath(barrel, stroke);
    if (!dockAnchored) {
      canvas.drawLine(Offset(5.6, bottomY), Offset(18.4, bottomY), stroke);
    }

    final chiselTip = Path()
      ..moveTo(9.2, collarY)
      ..lineTo(9.2, tipLeftY)
      ..lineTo(14.8, tipRightY)
      ..lineTo(14.8, collarY)
      ..close();
    canvas.drawPath(chiselTip, accentFill);
    canvas.drawLine(
      Offset(8.4, bodyTopY - 1.0),
      Offset(15.6, bodyTopY - 1.0),
      fineStroke,
    );
  }

  void _paint25DEraser(
    Canvas canvas,
    Paint face,
    Paint sideShade,
    Paint deepShade,
    Paint stroke,
    Paint fineStroke,
    double bottomY,
  ) {
    final topLeftY = dockAnchored ? 6.8 : 5.2;
    final topRightY = dockAnchored ? 5.2 : 3.6;

    // 2.5D right depth bevel wall
    final sideWall = Path()
      ..moveTo(15.8, topRightY + 0.2)
      ..lineTo(18.2, topRightY + 1.2)
      ..lineTo(18.2, bottomY)
      ..lineTo(15.8, bottomY)
      ..close();
    canvas.drawPath(sideWall, deepShade);
    canvas.drawPath(sideWall, fineStroke);

    final body = Path()
      ..moveTo(5.8, bottomY)
      ..lineTo(5.8, topLeftY)
      ..lineTo(15.8, topRightY)
      ..lineTo(15.8, bottomY);
    canvas.drawPath(Path.from(body)..close(), face);
    canvas.drawPath(body, stroke);
    if (!dockAnchored) {
      canvas.drawLine(Offset(5.8, bottomY), Offset(15.8, bottomY), stroke);
    }

    final band1Y = topLeftY + 4.4;
    final band2Y = topLeftY + 8.6;
    canvas.drawLine(
      Offset(5.8, band1Y),
      Offset(15.8, band1Y - 1.0),
      fineStroke,
    );
    canvas.drawLine(Offset(5.8, band2Y), Offset(15.8, band2Y - 1.0), stroke);
    canvas.drawLine(
      Offset(5.8, band2Y + 2.2),
      Offset(15.8, band2Y + 1.2),
      fineStroke,
    );

    final cx = 10.8;
    final cy = (topLeftY + topRightY) / 2 + 1.6;
    canvas.drawLine(
      Offset(cx - 1.1, cy - 1.0),
      Offset(cx + 1.1, cy + 1.2),
      stroke,
    );
    canvas.drawLine(
      Offset(cx + 1.1, cy - 1.0),
      Offset(cx - 1.1, cy + 1.2),
      stroke,
    );
  }

  void _paint25DLaserStylus(
    Canvas canvas,
    Paint face,
    Paint sideShade,
    Paint accentFill,
    Paint stroke,
    double bottomY,
  ) {
    if (dockAnchored) {
      final stem = Path()
        ..moveTo(8.6, bottomY)
        ..lineTo(8.6, 17.5)
        ..lineTo(15.4, 17.5)
        ..lineTo(15.4, bottomY);
      canvas.drawPath(Path.from(stem)..close(), face);
      canvas.drawRect(Rect.fromLTRB(12.8, 17.5, 15.4, bottomY), sideShade);
      canvas.drawPath(stem, stroke);
    }
    _draw25DCylinder(
      canvas,
      const Offset(12.0, 11.4),
      6.8,
      5.2,
      2.8,
      face,
      sideShade,
      stroke,
    );
    canvas.drawCircle(const Offset(12.0, 11.4), 3.6, accentFill);
  }

  void _paint25DPushPin(
    Canvas canvas,
    Paint face,
    Paint sideShade,
    Paint deepShade,
    Paint accentFill,
    Paint stroke,
  ) {
    _draw25DCylinder(
      canvas,
      const Offset(12.0, 5.2),
      4.8,
      2.2,
      2.0,
      face,
      sideShade,
      stroke,
    );
    final neck = Path()
      ..moveTo(9.2, 6.8)
      ..lineTo(14.8, 6.8)
      ..lineTo(16.6, 12.2)
      ..lineTo(7.4, 12.2)
      ..close();
    canvas.drawPath(neck, sideShade);
    canvas.drawPath(neck, stroke);
    canvas.drawLine(const Offset(12.0, 12.2), const Offset(12.0, 18.8), stroke);
    canvas.drawCircle(const Offset(12.0, 18.8), 1.3, accentFill);
  }

  @override
  bool shouldRepaint(covariant _CanvasTool25DPainter oldDelegate) {
    return oldDelegate.tool != tool ||
        oldDelegate.inkColor != inkColor ||
        oldDelegate.paperColor != paperColor ||
        oldDelegate.accentColor != accentColor ||
        oldDelegate.isDark != isDark ||
        oldDelegate.isSelected != isSelected ||
        oldDelegate.dockAnchored != dockAnchored;
  }
}
