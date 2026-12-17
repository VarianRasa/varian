import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:varian/app/theme.dart';
import 'package:varian/features/canvas/state/tool_provider.dart';

/// Physical drafting-instrument and technical plate artwork for canvas tools.
///
/// Pointer navigation tools (`select`, `hand`) preserve classic Lucide icons,
/// while creation, drawing, structure, diagram, and media tools render in an
/// upright architectural ink-and-paper style anchored to the bottom dock.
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

  /// Returns true when the tool stays tall like a tactile drafting instrument.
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
    final tipAccent = accentColor ?? (isSelected ? tokens.accent : ink);
    final targetHeight = height ?? size;

    return SizedBox(
      width: size,
      height: targetHeight,
      child: CustomPaint(
        painter: _CanvasToolIllustrationPainter(
          tool: tool,
          inkColor: ink,
          paperColor: paper,
          tipAccentColor: tipAccent,
          isSelected: isSelected,
          dockAnchored: dockAnchored || targetHeight > size * 1.12,
        ),
      ),
    );
  }
}

class _CanvasToolIllustrationPainter extends CustomPainter {
  final CanvasTool tool;
  final Color inkColor;
  final Color paperColor;
  final Color tipAccentColor;
  final bool isSelected;
  final bool dockAnchored;

  const _CanvasToolIllustrationPainter({
    required this.tool,
    required this.inkColor,
    required this.paperColor,
    required this.tipAccentColor,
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
      ..strokeWidth = dockAnchored ? 1.18 : 1.35
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final fineStroke = Paint()
      ..color = inkColor.withValues(alpha: 0.78)
      ..style = PaintingStyle.stroke
      ..strokeWidth = dockAnchored ? 0.88 : 1.0
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final paper = Paint()
      ..color = paperColor
      ..style = PaintingStyle.fill;

    final solidInk = Paint()
      ..color = inkColor
      ..style = PaintingStyle.fill;

    final accentFill = Paint()
      ..color = isSelected ? tipAccentColor : inkColor
      ..style = PaintingStyle.fill;

    final bottomY = dockAnchored ? viewH : 22.8;

    switch (tool) {
      case CanvasTool.select:
      case CanvasTool.hand:
        break;
      case CanvasTool.pen:
        _paintReferenceMarkerPen(
          canvas,
          paper,
          stroke,
          solidInk,
          bottomY,
          dockAnchored: dockAnchored,
        );
      case CanvasTool.highlight:
        _paintReferenceHighlighter(
          canvas,
          paper,
          stroke,
          fineStroke,
          solidInk,
          bottomY,
          dockAnchored: dockAnchored,
        );
      case CanvasTool.brush:
        _paintReferencePencil50(
          canvas,
          paper,
          stroke,
          fineStroke,
          solidInk,
          bottomY,
          dockAnchored: dockAnchored,
        );
      case CanvasTool.eraser:
        _paintReferenceEraser(
          canvas,
          paper,
          stroke,
          fineStroke,
          bottomY,
          dockAnchored: dockAnchored,
        );
      case CanvasTool.laser:
        _paintReferenceOpticalWell(
          canvas,
          paper,
          stroke,
          solidInk,
          bottomY,
          dockAnchored: dockAnchored,
        );
      case CanvasTool.annotate:
        _paintStemPinTool(canvas, paper, stroke, solidInk, bottomY);
      case CanvasTool.zoom:
        _paintPaddleTool(canvas, paper, stroke, bottomY, (c) {
          c.drawLine(
            const Offset(13.8, 13.8),
            const Offset(17.5, 17.5),
            stroke,
          );
          c.drawCircle(const Offset(10.6, 10.6), 4.4, paper);
          c.drawCircle(const Offset(10.6, 10.6), 4.4, stroke);
          c.drawLine(
            const Offset(9.0, 10.6),
            const Offset(12.2, 10.6),
            fineStroke,
          );
          c.drawLine(
            const Offset(10.6, 9.0),
            const Offset(10.6, 12.2),
            fineStroke,
          );
        });
      case CanvasTool.sketchCard:
        _paintPaddleTool(canvas, paper, stroke, bottomY, (c) {
          _drawCardSheet(
            c,
            const Rect.fromLTRB(5.2, 4.5, 18.8, 19.0),
            paper,
            stroke,
          );
          for (final x in [8.5, 12.0, 15.5]) {
            c.drawLine(Offset(x, 3.2), Offset(x, 5.4), stroke);
          }
          final curve = Path()
            ..moveTo(7.8, 14.8)
            ..quadraticBezierTo(10.0, 9.5, 12.0, 12.5)
            ..quadraticBezierTo(14.0, 15.2, 16.2, 9.8);
          c.drawPath(curve, stroke);
          c.drawCircle(const Offset(16.2, 9.8), 1.0, solidInk);
        });
      case CanvasTool.drawingPaper:
        _paintPaddleTool(canvas, paper, stroke, bottomY, (c) {
          _drawCardSheet(
            c,
            const Rect.fromLTRB(4.6, 5.2, 19.4, 18.6),
            paper,
            stroke,
          );
          c.drawLine(
            const Offset(12.0, 5.2),
            const Offset(12.0, 18.6),
            fineStroke,
          );
          c.drawLine(
            const Offset(6.8, 9.4),
            const Offset(10.0, 9.4),
            fineStroke,
          );
          c.drawLine(
            const Offset(6.8, 12.8),
            const Offset(10.0, 12.8),
            fineStroke,
          );
          c.drawLine(
            const Offset(14.0, 9.4),
            const Offset(17.2, 9.4),
            fineStroke,
          );
          c.drawLine(
            const Offset(14.0, 12.8),
            const Offset(17.2, 12.8),
            fineStroke,
          );
        });
      case CanvasTool.frame:
        _paintPaddleTool(canvas, paper, stroke, bottomY, (c) {
          c.drawRect(const Rect.fromLTRB(7.2, 6.8, 16.8, 16.4), paper);
          c.drawRect(const Rect.fromLTRB(7.2, 6.8, 16.8, 16.4), stroke);
          for (final seg in [
            (const Offset(7.2, 4.2), const Offset(7.2, 6.8)),
            (const Offset(16.8, 4.2), const Offset(16.8, 6.8)),
            (const Offset(7.2, 16.4), const Offset(7.2, 19.0)),
            (const Offset(16.8, 16.4), const Offset(16.8, 19.0)),
            (const Offset(4.6, 6.8), const Offset(7.2, 6.8)),
            (const Offset(16.8, 6.8), const Offset(19.4, 6.8)),
            (const Offset(4.6, 16.4), const Offset(7.2, 16.4)),
            (const Offset(16.8, 16.4), const Offset(19.4, 16.4)),
          ]) {
            c.drawLine(seg.$1, seg.$2, stroke);
          }
          c.drawCircle(const Offset(9.4, 9.0), 1.0, accentFill);
        });
      case CanvasTool.rectangle:
        _paintPaddleTool(canvas, paper, stroke, bottomY, (c) {
          c.drawRect(const Rect.fromLTRB(5.8, 5.6, 18.2, 18.0), paper);
          c.drawRect(const Rect.fromLTRB(5.8, 5.6, 18.2, 18.0), stroke);
          for (final pt in [
            const Offset(5.8, 5.6),
            const Offset(18.2, 5.6),
            const Offset(5.8, 18.0),
            const Offset(18.2, 18.0),
          ]) {
            c.drawCircle(pt, 1.25, solidInk);
          }
        });
      case CanvasTool.ellipse:
        _paintPaddleTool(canvas, paper, stroke, bottomY, (c) {
          c.drawCircle(const Offset(12.0, 11.8), 6.2, paper);
          c.drawCircle(const Offset(12.0, 11.8), 6.2, stroke);
          c.drawLine(
            const Offset(12.0, 4.4),
            const Offset(12.0, 19.2),
            fineStroke,
          );
          c.drawLine(
            const Offset(4.6, 11.8),
            const Offset(19.4, 11.8),
            fineStroke,
          );
          c.drawCircle(const Offset(12.0, 11.8), 1.35, solidInk);
        });
      case CanvasTool.diamond:
        _paintPaddleTool(canvas, paper, stroke, bottomY, (c) {
          final p = Path()
            ..moveTo(12.0, 4.4)
            ..lineTo(19.2, 11.8)
            ..lineTo(12.0, 19.2)
            ..lineTo(4.8, 11.8)
            ..close();
          c.drawPath(p, paper);
          c.drawPath(p, stroke);
          c.drawLine(
            const Offset(12.0, 7.6),
            const Offset(12.0, 16.0),
            fineStroke,
          );
          c.drawCircle(const Offset(12.0, 4.4), 1.2, solidInk);
        });
      case CanvasTool.cylinder:
        _paintPaddleTool(canvas, paper, stroke, bottomY, (c) {
          final body = Path()
            ..moveTo(6.2, 7.4)
            ..lineTo(6.2, 16.4)
            ..arcToPoint(
              const Offset(17.8, 16.4),
              radius: const Radius.elliptical(5.8, 2.5),
              clockwise: false,
            )
            ..lineTo(17.8, 7.4)
            ..close();
          c.drawPath(body, paper);
          c.drawPath(body, stroke);
          const oval = Rect.fromLTRB(6.2, 5.0, 17.8, 9.8);
          c.drawOval(oval, paper);
          c.drawOval(oval, stroke);
          c.drawOval(const Rect.fromLTRB(8.4, 6.4, 15.6, 8.2), solidInk);
        });
      case CanvasTool.parallelogram:
        _paintPaddleTool(canvas, paper, stroke, bottomY, (c) {
          final slab = Path()
            ..moveTo(7.8, 6.4)
            ..lineTo(19.6, 6.4)
            ..lineTo(16.2, 17.2)
            ..lineTo(4.4, 17.2)
            ..close();
          c.drawPath(slab, paper);
          c.drawPath(slab, stroke);
          c.drawLine(
            const Offset(7.6, 14.5),
            const Offset(14.8, 14.5),
            fineStroke,
          );
        });
      case CanvasTool.line:
        _paintPaddleTool(canvas, paper, stroke, bottomY, (c) {
          c.drawLine(const Offset(5.6, 18.0), const Offset(18.4, 5.4), stroke);
          c.drawCircle(const Offset(5.6, 18.0), 1.75, solidInk);
          c.drawCircle(const Offset(18.4, 5.4), 1.75, solidInk);
        });
      case CanvasTool.arrow:
        _paintPaddleTool(canvas, paper, stroke, bottomY, (c) {
          c.drawLine(const Offset(5.8, 17.8), const Offset(17.0, 6.6), stroke);
          final head = Path()
            ..moveTo(18.8, 4.8)
            ..lineTo(12.2, 5.8)
            ..lineTo(17.8, 11.4)
            ..close();
          c.drawPath(head, solidInk);
          c.drawCircle(const Offset(5.8, 17.8), 1.4, stroke);
        });
      case CanvasTool.connector:
        _paintPaddleTool(canvas, paper, stroke, bottomY, (c) {
          final pipe = Path()
            ..moveTo(5.8, 7.0)
            ..lineTo(12.0, 7.0)
            ..lineTo(12.0, 16.5)
            ..lineTo(17.4, 16.5);
          c.drawPath(pipe, stroke);
          c.drawCircle(const Offset(5.8, 7.0), 1.6, solidInk);
          final head = Path()
            ..moveTo(19.0, 16.5)
            ..lineTo(15.8, 14.5)
            ..lineTo(15.8, 18.5)
            ..close();
          c.drawPath(head, solidInk);
        });
      case CanvasTool.diagramShape:
        _paintPaddleTool(canvas, paper, stroke, bottomY, (c) {
          c.drawCircle(const Offset(15.2, 8.8), 3.8, paper);
          c.drawCircle(const Offset(15.2, 8.8), 3.8, stroke);
          c.drawRect(const Rect.fromLTRB(5.2, 10.8, 12.6, 18.2), paper);
          c.drawRect(const Rect.fromLTRB(5.2, 10.8, 12.6, 18.2), stroke);
          final tri = Path()
            ..moveTo(14.5, 11.2)
            ..lineTo(19.2, 18.6)
            ..lineTo(9.8, 18.6)
            ..close();
          c.drawPath(tri, paper);
          c.drawPath(tri, stroke);
          c.drawCircle(const Offset(14.5, 15.8), 1.0, solidInk);
        });
      case CanvasTool.mindMap:
        _paintPaddleTool(canvas, paper, stroke, bottomY, (c) {
          c.drawLine(const Offset(9.0, 11.8), const Offset(16.2, 6.8), stroke);
          c.drawLine(const Offset(9.0, 11.8), const Offset(17.2, 11.8), stroke);
          c.drawLine(const Offset(9.0, 11.8), const Offset(16.2, 16.8), stroke);
          c.drawCircle(const Offset(7.4, 11.8), 2.7, paper);
          c.drawCircle(const Offset(7.4, 11.8), 2.7, stroke);
          c.drawCircle(const Offset(7.4, 11.8), 1.2, solidInk);
          for (final pt in [
            const Offset(17.0, 6.8),
            const Offset(17.8, 11.8),
            const Offset(17.0, 16.8),
          ]) {
            c.drawCircle(pt, 1.9, paper);
            c.drawCircle(pt, 1.9, stroke);
          }
        });
      case CanvasTool.mermaid:
        _paintPaddleTool(canvas, paper, stroke, bottomY, (c) {
          c.drawLine(const Offset(12.0, 8.2), const Offset(12.0, 11.2), stroke);
          c.drawLine(const Offset(7.8, 11.2), const Offset(16.2, 11.2), stroke);
          c.drawLine(const Offset(7.8, 11.2), const Offset(7.8, 14.0), stroke);
          c.drawLine(
            const Offset(16.2, 11.2),
            const Offset(16.2, 14.0),
            stroke,
          );
          _drawCardSheet(
            c,
            const Rect.fromLTRB(8.8, 4.2, 15.2, 8.2),
            paper,
            stroke,
            radius: 1.2,
          );
          _drawCardSheet(
            c,
            const Rect.fromLTRB(5.0, 14.0, 10.6, 18.4),
            paper,
            stroke,
            radius: 1.2,
          );
          _drawCardSheet(
            c,
            const Rect.fromLTRB(13.4, 14.0, 19.0, 18.4),
            paper,
            stroke,
            radius: 1.2,
          );
          c.drawCircle(const Offset(12.0, 6.2), 1.0, solidInk);
        });
      case CanvasTool.aiFlowNode:
        _paintPaddleTool(canvas, paper, stroke, bottomY, (c) {
          _drawCardSheet(
            c,
            const Rect.fromLTRB(5.0, 6.2, 19.0, 17.4),
            paper,
            stroke,
            radius: 2.2,
          );
          c.drawCircle(const Offset(3.4, 11.8), 1.0, solidInk);
          c.drawCircle(const Offset(20.6, 11.8), 1.0, solidInk);
          final star = Path()
            ..moveTo(12.0, 8.2)
            ..lineTo(13.2, 10.8)
            ..lineTo(15.8, 11.8)
            ..lineTo(13.2, 12.8)
            ..lineTo(12.0, 15.4)
            ..lineTo(10.8, 12.8)
            ..lineTo(8.2, 11.8)
            ..lineTo(10.8, 10.8)
            ..close();
          c.drawPath(star, fineStroke);
        });
      case CanvasTool.mathNode:
        _paintPaddleTool(canvas, paper, stroke, bottomY, (c) {
          _drawCardSheet(
            c,
            const Rect.fromLTRB(4.8, 5.2, 19.2, 18.4),
            paper,
            stroke,
          );
          final sigma = Path()
            ..moveTo(14.8, 8.0)
            ..lineTo(9.2, 8.0)
            ..lineTo(12.8, 11.8)
            ..lineTo(9.2, 15.6)
            ..lineTo(14.8, 15.6);
          c.drawPath(sigma, stroke);
          c.drawCircle(const Offset(16.4, 15.6), 0.9, solidInk);
        });
      case CanvasTool.chart:
        _paintPaddleTool(canvas, paper, stroke, bottomY, (c) {
          c.drawLine(const Offset(5.2, 5.0), const Offset(5.2, 18.6), stroke);
          c.drawLine(const Offset(5.2, 18.6), const Offset(19.2, 18.6), stroke);
          c.drawRect(const Rect.fromLTRB(7.4, 13.0, 10.4, 18.6), paper);
          c.drawRect(const Rect.fromLTRB(7.4, 13.0, 10.4, 18.6), stroke);
          c.drawRect(const Rect.fromLTRB(11.6, 7.2, 14.6, 18.6), solidInk);
          c.drawRect(const Rect.fromLTRB(15.8, 10.4, 18.8, 18.6), paper);
          c.drawRect(const Rect.fromLTRB(15.8, 10.4, 18.8, 18.6), stroke);
        });
      case CanvasTool.text:
        _paintPaddleTool(canvas, paper, stroke, bottomY, (c) {
          _drawCardSheet(
            c,
            const Rect.fromLTRB(5.0, 4.8, 19.0, 18.8),
            paper,
            stroke,
          );
          c.drawLine(const Offset(8.4, 16.0), const Offset(12.0, 7.6), stroke);
          c.drawLine(const Offset(12.0, 7.6), const Offset(15.6, 16.0), stroke);
          c.drawLine(
            const Offset(9.6, 13.4),
            const Offset(14.4, 13.4),
            fineStroke,
          );
          c.drawCircle(const Offset(12.0, 7.6), 1.0, solidInk);
        });
      case CanvasTool.stickyNote:
        _paintPaddleTool(canvas, paper, stroke, bottomY, (c) {
          final note = Path()
            ..moveTo(5.4, 5.2)
            ..lineTo(18.6, 5.2)
            ..lineTo(18.6, 14.2)
            ..lineTo(14.2, 18.6)
            ..lineTo(5.4, 18.6)
            ..close();
          c.drawPath(note, paper);
          c.drawPath(note, stroke);
          final fold = Path()
            ..moveTo(14.2, 18.6)
            ..lineTo(14.2, 14.2)
            ..lineTo(18.6, 14.2);
          c.drawPath(fold, stroke);
          c.drawLine(
            const Offset(8.0, 9.4),
            const Offset(15.2, 9.4),
            fineStroke,
          );
          c.drawLine(
            const Offset(8.0, 12.6),
            const Offset(12.8, 12.6),
            fineStroke,
          );
        });
      case CanvasTool.stickyStack:
        _paintPaddleTool(canvas, paper, stroke, bottomY, (c) {
          _drawCardSheet(
            c,
            const Rect.fromLTRB(7.2, 4.4, 19.0, 16.0),
            paper,
            fineStroke,
            radius: 1.6,
          );
          _drawCardSheet(
            c,
            const Rect.fromLTRB(5.8, 6.0, 17.6, 17.6),
            paper,
            fineStroke,
            radius: 1.6,
          );
          _drawCardSheet(
            c,
            const Rect.fromLTRB(4.4, 7.6, 16.2, 19.2),
            paper,
            stroke,
            radius: 1.6,
          );
          c.drawLine(
            const Offset(7.0, 11.6),
            const Offset(13.4, 11.6),
            fineStroke,
          );
        });
      case CanvasTool.document:
        _paintPaddleTool(canvas, paper, stroke, bottomY, (c) {
          _drawCardSheet(
            c,
            const Rect.fromLTRB(5.8, 4.2, 18.2, 19.4),
            paper,
            stroke,
          );
          c.drawRect(const Rect.fromLTRB(8.0, 7.0, 12.8, 8.4), solidInk);
          c.drawLine(
            const Offset(8.0, 11.0),
            const Offset(15.8, 11.0),
            fineStroke,
          );
          c.drawLine(
            const Offset(8.0, 13.6),
            const Offset(15.8, 13.6),
            fineStroke,
          );
          c.drawLine(
            const Offset(8.0, 16.2),
            const Offset(13.2, 16.2),
            fineStroke,
          );
        });
      case CanvasTool.colorSwatch:
        _paintPaddleTool(canvas, paper, stroke, bottomY, (c) {
          c.save();
          c.translate(8.8, 17.6);
          c.rotate(0.42);
          _drawCardSheet(
            c,
            const Rect.fromLTRB(-2.3, -12.4, 3.3, 1.4),
            paper,
            stroke,
            radius: 1.2,
          );
          c.restore();
          c.save();
          c.translate(8.8, 17.6);
          c.rotate(0.18);
          _drawCardSheet(
            c,
            const Rect.fromLTRB(-2.3, -12.4, 3.3, 1.4),
            paper,
            stroke,
            radius: 1.2,
          );
          c.restore();
          _drawCardSheet(
            c,
            const Rect.fromLTRB(6.2, 5.2, 11.8, 19.0),
            paper,
            stroke,
            radius: 1.2,
          );
          c.drawRect(const Rect.fromLTRB(7.5, 6.6, 10.5, 11.2), solidInk);
        });
      case CanvasTool.codeBlock:
        _paintPaddleTool(canvas, paper, stroke, bottomY, (c) {
          _drawCardSheet(
            c,
            const Rect.fromLTRB(4.6, 5.4, 19.4, 18.2),
            paper,
            stroke,
          );
          c.drawLine(
            const Offset(4.6, 8.6),
            const Offset(19.4, 8.6),
            fineStroke,
          );
          c.drawPath(
            Path()
              ..moveTo(9.4, 11.0)
              ..lineTo(7.2, 13.4)
              ..lineTo(9.4, 15.8),
            stroke,
          );
          c.drawPath(
            Path()
              ..moveTo(14.6, 11.0)
              ..lineTo(16.8, 13.4)
              ..lineTo(14.6, 15.8),
            stroke,
          );
          c.drawLine(
            const Offset(12.8, 10.6),
            const Offset(11.2, 16.0),
            stroke,
          );
        });
      case CanvasTool.flipCard:
        _paintPaddleTool(canvas, paper, stroke, bottomY, (c) {
          _drawCardSheet(
            c,
            const Rect.fromLTRB(7.2, 5.0, 19.0, 15.8),
            paper,
            fineStroke,
          );
          _drawCardSheet(
            c,
            const Rect.fromLTRB(5.0, 7.6, 16.8, 18.4),
            paper,
            stroke,
          );
          c.drawArc(
            const Rect.fromLTRB(7.8, 10.4, 13.8, 15.4),
            math.pi * 0.2,
            math.pi * 1.4,
            false,
            stroke,
          );
          c.drawCircle(const Offset(13.2, 11.4), 0.95, solidInk);
        });
      case CanvasTool.todoList:
        _paintPaddleTool(canvas, paper, stroke, bottomY, (c) {
          _drawCardSheet(
            c,
            const Rect.fromLTRB(5.4, 4.6, 18.6, 19.0),
            paper,
            stroke,
          );
          c.drawRect(const Rect.fromLTRB(7.6, 7.6, 10.2, 10.2), solidInk);
          c.drawLine(
            const Offset(11.6, 8.8),
            const Offset(16.2, 8.8),
            fineStroke,
          );
          c.drawRect(const Rect.fromLTRB(7.6, 12.0, 10.2, 14.6), fineStroke);
          c.drawLine(
            const Offset(11.6, 13.3),
            const Offset(16.2, 13.3),
            fineStroke,
          );
        });
      case CanvasTool.tableGrid:
        _paintPaddleTool(canvas, paper, stroke, bottomY, (c) {
          _drawCardSheet(
            c,
            const Rect.fromLTRB(4.6, 5.2, 19.4, 18.4),
            paper,
            stroke,
          );
          c.drawRect(const Rect.fromLTRB(4.6, 5.2, 19.4, 8.4), solidInk);
          c.drawLine(
            const Offset(4.6, 13.4),
            const Offset(19.4, 13.4),
            fineStroke,
          );
          c.drawLine(
            const Offset(9.6, 8.4),
            const Offset(9.6, 18.4),
            fineStroke,
          );
          c.drawLine(
            const Offset(14.4, 8.4),
            const Offset(14.4, 18.4),
            fineStroke,
          );
        });
      case CanvasTool.columnContainer:
        _paintPaddleTool(canvas, paper, stroke, bottomY, (c) {
          _drawCardSheet(
            c,
            const Rect.fromLTRB(4.6, 5.4, 19.4, 18.2),
            paper,
            stroke,
          );
          c.drawLine(const Offset(9.5, 5.4), const Offset(9.5, 18.2), stroke);
          c.drawLine(const Offset(14.5, 5.4), const Offset(14.5, 18.2), stroke);
          c.drawLine(
            const Offset(6.2, 9.0),
            const Offset(7.9, 9.0),
            fineStroke,
          );
          c.drawLine(
            const Offset(11.1, 9.0),
            const Offset(12.9, 9.0),
            fineStroke,
          );
          c.drawLine(
            const Offset(16.1, 9.0),
            const Offset(17.8, 9.0),
            fineStroke,
          );
        });
      case CanvasTool.moodboard:
        _paintPaddleTool(canvas, paper, stroke, bottomY, (c) {
          _drawCardSheet(
            c,
            const Rect.fromLTRB(4.6, 4.8, 11.2, 18.8),
            paper,
            stroke,
            radius: 1.6,
          );
          _drawCardSheet(
            c,
            const Rect.fromLTRB(12.8, 4.8, 19.4, 11.0),
            paper,
            stroke,
            radius: 1.6,
          );
          _drawCardSheet(
            c,
            const Rect.fromLTRB(12.8, 12.6, 19.4, 18.8),
            paper,
            stroke,
            radius: 1.6,
          );
          c.drawCircle(const Offset(16.1, 7.9), 1.2, solidInk);
        });
      case CanvasTool.nestedBoard:
        _paintPaddleTool(canvas, paper, stroke, bottomY, (c) {
          _drawCardSheet(
            c,
            const Rect.fromLTRB(4.6, 5.0, 19.4, 18.6),
            paper,
            stroke,
          );
          c.drawLine(const Offset(4.6, 8.8), const Offset(19.4, 8.8), stroke);
          c.drawRect(const Rect.fromLTRB(6.8, 10.8, 13.4, 16.2), stroke);
          c.drawRect(const Rect.fromLTRB(15.0, 10.8, 17.2, 16.2), solidInk);
        });
      case CanvasTool.component:
        _paintPaddleTool(canvas, paper, stroke, bottomY, (c) {
          for (final pt in [
            const Offset(12.0, 6.4),
            const Offset(17.4, 11.8),
            const Offset(12.0, 17.2),
            const Offset(6.6, 11.8),
          ]) {
            final d = Path()
              ..moveTo(pt.dx, pt.dy - 2.6)
              ..lineTo(pt.dx + 2.6, pt.dy)
              ..lineTo(pt.dx, pt.dy + 2.6)
              ..lineTo(pt.dx - 2.6, pt.dy)
              ..close();
            c.drawPath(d, paper);
            c.drawPath(d, stroke);
          }
          c.drawCircle(const Offset(12.0, 11.8), 1.6, solidInk);
        });
      case CanvasTool.actionButton:
        _paintPaddleTool(canvas, paper, stroke, bottomY, (c) {
          _drawCardSheet(
            c,
            const Rect.fromLTRB(5.0, 7.4, 19.0, 16.2),
            paper,
            stroke,
            radius: 3.2,
          );
          c.drawCircle(const Offset(9.2, 11.8), 1.8, solidInk);
          c.drawLine(
            const Offset(12.4, 11.8),
            const Offset(16.4, 11.8),
            stroke,
          );
        });
      case CanvasTool.matrix2x2:
        _paintPaddleTool(canvas, paper, stroke, bottomY, (c) {
          _drawCardSheet(
            c,
            const Rect.fromLTRB(5.0, 4.8, 19.0, 18.8),
            paper,
            stroke,
          );
          c.drawLine(
            const Offset(12.0, 4.8),
            const Offset(12.0, 18.8),
            fineStroke,
          );
          c.drawLine(
            const Offset(5.0, 11.8),
            const Offset(19.0, 11.8),
            fineStroke,
          );
          c.drawCircle(const Offset(8.5, 8.3), 1.3, solidInk);
          c.drawCircle(const Offset(15.5, 15.3), 1.3, stroke);
        });
      case CanvasTool.timeline:
        _paintPaddleTool(canvas, paper, stroke, bottomY, (c) {
          c.drawLine(const Offset(4.6, 12.6), const Offset(19.4, 12.6), stroke);
          for (final flag in [
            (7.4, 6.8, 12.6, false),
            (12.0, 12.6, 17.8, true),
            (16.6, 6.8, 12.6, false),
          ]) {
            c.drawLine(
              Offset(flag.$1, flag.$2),
              Offset(flag.$1, flag.$3),
              stroke,
            );
            c.drawCircle(
              Offset(flag.$1, flag.$4 ? 17.8 : 6.8),
              1.8,
              flag.$4 ? solidInk : paper,
            );
            if (!flag.$4) c.drawCircle(Offset(flag.$1, 6.8), 1.8, stroke);
          }
        });
      case CanvasTool.image:
        _paintPaddleTool(canvas, paper, stroke, bottomY, (c) {
          _drawCardSheet(
            c,
            const Rect.fromLTRB(5.0, 5.2, 19.0, 18.4),
            paper,
            stroke,
          );
          c.drawPath(
            Path()
              ..moveTo(6.2, 17.2)
              ..lineTo(10.0, 12.2)
              ..lineTo(13.0, 15.0)
              ..lineTo(15.8, 11.0)
              ..lineTo(18.0, 17.2),
            stroke,
          );
          c.drawCircle(const Offset(9.2, 8.8), 1.3, solidInk);
        });
      case CanvasTool.fileCard:
        _paintPaddleTool(canvas, paper, stroke, bottomY, (c) {
          final doc = Path()
            ..moveTo(6.4, 4.4)
            ..lineTo(14.2, 4.4)
            ..lineTo(17.6, 7.8)
            ..lineTo(17.6, 19.2)
            ..lineTo(6.4, 19.2)
            ..close();
          c.drawPath(doc, paper);
          c.drawPath(doc, stroke);
          c.drawLine(
            const Offset(14.2, 4.4),
            const Offset(14.2, 7.8),
            fineStroke,
          );
          c.drawLine(
            const Offset(14.2, 7.8),
            const Offset(17.6, 7.8),
            fineStroke,
          );
          c.drawLine(
            const Offset(8.6, 11.4),
            const Offset(15.2, 11.4),
            fineStroke,
          );
          c.drawLine(
            const Offset(8.6, 14.6),
            const Offset(13.6, 14.6),
            fineStroke,
          );
        });
      case CanvasTool.model3d:
        _paintPaddleTool(canvas, paper, stroke, bottomY, (c) {
          final hex = Path()
            ..moveTo(12.0, 4.2)
            ..lineTo(18.6, 8.0)
            ..lineTo(18.6, 15.6)
            ..lineTo(12.0, 19.4)
            ..lineTo(5.4, 15.6)
            ..lineTo(5.4, 8.0)
            ..close();
          c.drawPath(hex, paper);
          c.drawPath(hex, stroke);
          c.drawLine(
            const Offset(12.0, 11.8),
            const Offset(12.0, 19.4),
            stroke,
          );
          c.drawLine(
            const Offset(12.0, 11.8),
            const Offset(5.4, 8.0),
            fineStroke,
          );
          c.drawLine(
            const Offset(12.0, 11.8),
            const Offset(18.6, 8.0),
            fineStroke,
          );
          c.drawCircle(const Offset(12.0, 11.8), 1.35, solidInk);
        });
      case CanvasTool.linkCard:
        _paintPaddleTool(canvas, paper, stroke, bottomY, (c) {
          c.save();
          c.translate(12.0, 11.8);
          c.rotate(-math.pi / 4);
          final left = RRect.fromRectAndRadius(
            const Rect.fromLTRB(-7.4, -3.0, 1.4, 3.0),
            const Radius.circular(3.0),
          );
          final right = RRect.fromRectAndRadius(
            const Rect.fromLTRB(-1.4, -3.0, 7.4, 3.0),
            const Radius.circular(3.0),
          );
          c.drawRRect(left, paper);
          c.drawRRect(left, stroke);
          c.drawRRect(right, paper);
          c.drawRRect(right, stroke);
          c.drawCircle(Offset.zero, 1.2, solidInk);
          c.restore();
        });
      case CanvasTool.videoCard:
        _paintPaddleTool(canvas, paper, stroke, bottomY, (c) {
          _drawCardSheet(
            c,
            const Rect.fromLTRB(4.6, 5.8, 19.4, 17.8),
            paper,
            stroke,
          );
          c.drawPath(
            Path()
              ..moveTo(10.0, 8.8)
              ..lineTo(15.4, 11.8)
              ..lineTo(10.0, 14.8)
              ..close(),
            solidInk,
          );
        });
      case CanvasTool.audioCard:
        _paintPaddleTool(canvas, paper, stroke, bottomY, (c) {
          _drawCardSheet(
            c,
            const Rect.fromLTRB(4.6, 6.4, 19.4, 17.2),
            paper,
            stroke,
          );
          for (final bar in [
            (7.8, 10.0, 13.6),
            (10.6, 8.2, 15.4),
            (13.4, 9.2, 14.4),
            (16.2, 10.4, 13.2),
          ]) {
            c.drawLine(Offset(bar.$1, bar.$2), Offset(bar.$1, bar.$3), stroke);
          }
        });
      case CanvasTool.mapCard:
        _paintPaddleTool(canvas, paper, stroke, bottomY, (c) {
          final mapShape = Path()
            ..moveTo(4.6, 6.6)
            ..lineTo(9.4, 5.0)
            ..lineTo(14.6, 6.8)
            ..lineTo(19.4, 5.2)
            ..lineTo(19.4, 17.2)
            ..lineTo(14.6, 18.8)
            ..lineTo(9.4, 17.0)
            ..lineTo(4.6, 18.6)
            ..close();
          c.drawPath(mapShape, paper);
          c.drawPath(mapShape, stroke);
          c.drawLine(
            const Offset(9.4, 5.0),
            const Offset(9.4, 17.0),
            fineStroke,
          );
          c.drawLine(
            const Offset(14.6, 6.8),
            const Offset(14.6, 18.8),
            fineStroke,
          );
          c.drawCircle(const Offset(14.6, 11.0), 1.5, solidInk);
        });
      case CanvasTool.embed:
        _paintPaddleTool(canvas, paper, stroke, bottomY, (c) {
          _drawCardSheet(
            c,
            const Rect.fromLTRB(4.6, 5.2, 19.4, 18.4),
            paper,
            stroke,
          );
          c.drawLine(
            const Offset(4.6, 8.8),
            const Offset(19.4, 8.8),
            fineStroke,
          );
          c.drawCircle(const Offset(7.0, 7.0), 0.85, solidInk);
          c.drawRect(const Rect.fromLTRB(7.6, 11.2, 16.4, 15.8), fineStroke);
        });
      case CanvasTool.comment:
        _paintPaddleTool(canvas, paper, stroke, bottomY, (c) {
          final bubble = Path()
            ..moveTo(5.4, 5.6)
            ..lineTo(18.6, 5.6)
            ..lineTo(18.6, 15.6)
            ..lineTo(10.6, 15.6)
            ..lineTo(7.0, 18.8)
            ..lineTo(7.0, 15.6)
            ..lineTo(5.4, 15.6)
            ..close();
          c.drawPath(bubble, paper);
          c.drawPath(bubble, stroke);
          c.drawLine(
            const Offset(8.2, 9.4),
            const Offset(15.6, 9.4),
            fineStroke,
          );
          c.drawLine(
            const Offset(8.2, 12.2),
            const Offset(13.2, 12.2),
            fineStroke,
          );
        });
      case CanvasTool.poll:
        _paintPaddleTool(canvas, paper, stroke, bottomY, (c) {
          _drawCardSheet(
            c,
            const Rect.fromLTRB(5.0, 5.2, 19.0, 18.4),
            paper,
            stroke,
          );
          c.drawRect(const Rect.fromLTRB(7.4, 8.0, 15.6, 10.0), solidInk);
          c.drawRect(const Rect.fromLTRB(7.4, 11.4, 12.2, 13.4), stroke);
          c.drawRect(const Rect.fromLTRB(7.4, 14.8, 13.8, 16.8), stroke);
        });
      case CanvasTool.alignmentScale:
        _paintPaddleTool(canvas, paper, stroke, bottomY, (c) {
          c.drawLine(const Offset(5.0, 11.8), const Offset(19.0, 11.8), stroke);
          for (final x in [6.2, 9.2, 12.0, 14.8, 17.8]) {
            c.drawLine(Offset(x, 9.6), Offset(x, 14.0), stroke);
          }
          c.drawCircle(const Offset(12.0, 11.8), 2.1, solidInk);
        });
      case CanvasTool.spinnerWheel:
        _paintPaddleTool(canvas, paper, stroke, bottomY, (c) {
          c.drawCircle(const Offset(12.0, 11.8), 6.8, paper);
          c.drawCircle(const Offset(12.0, 11.8), 6.8, stroke);
          final wedge = Path()
            ..moveTo(12.0, 11.8)
            ..lineTo(12.0, 5.4)
            ..arcToPoint(
              const Offset(17.5, 8.6),
              radius: const Radius.circular(6.4),
            )
            ..close();
          c.drawPath(wedge, solidInk);
          c.drawCircle(const Offset(12.0, 11.8), 1.5, paper);
          c.drawCircle(const Offset(12.0, 11.8), 1.5, stroke);
        });
    }

    canvas.restore();
  }

  void _drawCardSheet(
    Canvas canvas,
    Rect rect,
    Paint paper,
    Paint stroke, {
    double radius = 2.4,
  }) {
    final rr = RRect.fromRectAndRadius(rect, Radius.circular(radius));
    canvas.drawRRect(rr, paper);
    canvas.drawRRect(rr, stroke);
  }

  // Draws an open-bottom technical instrument holder stem up into the tool head
  // when anchored flush along the dock bezel, or the clean head directly in compact chips.
  void _paintPaddleTool(
    Canvas canvas,
    Paint paper,
    Paint stroke,
    double bottomY,
    void Function(Canvas) drawHead,
  ) {
    if (dockAnchored) {
      final stem = Path()
        ..moveTo(8.0, bottomY)
        ..lineTo(8.0, 18.0)
        ..lineTo(16.0, 18.0)
        ..lineTo(16.0, bottomY);
      final fillStem = Path.from(stem)..close();
      canvas.drawPath(fillStem, paper);
      canvas.drawPath(stem, stroke);
    }
    drawHead(canvas);
  }

  // Reference tool #1: curved fountain/marker pen emerging from the bottom bezel edge.
  void _paintReferenceMarkerPen(
    Canvas canvas,
    Paint paper,
    Paint stroke,
    Paint solidInk,
    double bottomY, {
    required bool dockAnchored,
  }) {
    final neckY = dockAnchored ? 8.2 : 6.4;
    final tipY = dockAnchored ? 4.4 : 2.8;
    final midY = dockAnchored ? 16.5 : 14.2;
    final silhouette = Path()
      ..moveTo(6.2, bottomY)
      ..quadraticBezierTo(6.7, midY, 10.3, neckY)
      ..lineTo(12.0, tipY)
      ..lineTo(13.7, neckY)
      ..quadraticBezierTo(17.3, midY, 17.8, bottomY);
    final fillPath = Path.from(silhouette)..close();
    canvas.drawPath(fillPath, paper);
    canvas.drawPath(silhouette, stroke);
    if (!dockAnchored) {
      canvas.drawLine(Offset(6.2, bottomY), Offset(17.8, bottomY), stroke);
    }

    final nib = Path()
      ..moveTo(10.3, neckY)
      ..lineTo(12.0, tipY)
      ..lineTo(13.7, neckY)
      ..close();
    canvas.drawPath(nib, solidInk);
  }

  // Reference tool #2: broad chiseled highlighter emerging from the bottom bezel edge.
  void _paintReferenceHighlighter(
    Canvas canvas,
    Paint paper,
    Paint stroke,
    Paint fineStroke,
    Paint solidInk,
    double bottomY, {
    required bool dockAnchored,
  }) {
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
    final fillBarrel = Path.from(barrel)..close();
    canvas.drawPath(fillBarrel, paper);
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
    canvas.drawPath(chiselTip, solidInk);
    canvas.drawLine(
      Offset(8.4, bodyTopY - 1.0),
      Offset(15.6, bodyTopY - 1.0),
      fineStroke,
    );
  }

  // Reference tool #3: sharpened `.50` mechanical pencil emerging from the bottom bezel edge.
  void _paintReferencePencil50(
    Canvas canvas,
    Paint paper,
    Paint stroke,
    Paint fineStroke,
    Paint solidInk,
    double bottomY, {
    required bool dockAnchored,
  }) {
    final collarY = dockAnchored ? 12.8 : 9.8;
    final tipY = dockAnchored ? 2.2 : 1.8;
    final leadY = dockAnchored ? 5.8 : 4.8;

    final barrel = Path()
      ..moveTo(6.6, bottomY)
      ..lineTo(6.6, collarY)
      ..lineTo(12.0, tipY)
      ..lineTo(17.4, collarY)
      ..lineTo(17.4, bottomY);
    final fillBarrel = Path.from(barrel)..close();
    canvas.drawPath(fillBarrel, paper);
    canvas.drawPath(barrel, stroke);
    if (!dockAnchored) {
      canvas.drawLine(Offset(6.6, bottomY), Offset(17.4, bottomY), stroke);
    }

    final leadCone = Path()
      ..moveTo(10.1, leadY)
      ..lineTo(12.0, tipY)
      ..lineTo(13.9, leadY)
      ..close();
    canvas.drawPath(leadCone, solidInk);

    // Classic M-shaped fluted wood collar from photo reference
    final collar = Path()
      ..moveTo(6.6, collarY)
      ..quadraticBezierTo(8.4, collarY - 1.8, 10.2, collarY)
      ..quadraticBezierTo(12.0, collarY - 1.8, 13.8, collarY)
      ..quadraticBezierTo(15.6, collarY - 1.8, 17.4, collarY);
    canvas.drawPath(collar, fineStroke);

    if (dockAnchored) {
      final label = TextPainter(
        text: TextSpan(
          text: '.50',
          style: TextStyle(
            color: inkColor,
            fontSize: 5.2,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.2,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      canvas.save();
      canvas.translate(9.4, math.min(bottomY - 3.0, collarY + 14.0));
      canvas.rotate(-math.pi / 2);
      label.paint(canvas, Offset.zero);
      canvas.restore();
    }
  }

  // Reference tool #4: sleeved architectural block eraser with bands & `x` mark.
  void _paintReferenceEraser(
    Canvas canvas,
    Paint paper,
    Paint stroke,
    Paint fineStroke,
    double bottomY, {
    required bool dockAnchored,
  }) {
    final topLeftY = dockAnchored ? 6.6 : 5.0;
    final topRightY = dockAnchored ? 5.2 : 3.6;

    final body = Path()
      ..moveTo(6.4, bottomY)
      ..lineTo(6.4, topLeftY)
      ..lineTo(17.6, topRightY)
      ..lineTo(17.6, bottomY);
    final fillBody = Path.from(body)..close();
    canvas.drawPath(fillBody, paper);
    canvas.drawPath(body, stroke);
    if (!dockAnchored) {
      canvas.drawLine(Offset(6.4, bottomY), Offset(17.6, bottomY), stroke);
    }

    // Horizontal sleeve bands
    final band1Y = topLeftY + 4.4;
    final band2Y = topLeftY + 8.6;
    final band3Y = topLeftY + 12.2;
    canvas.drawLine(
      Offset(6.4, band1Y),
      Offset(17.6, band1Y - 1.2),
      fineStroke,
    );
    canvas.drawLine(Offset(6.4, band2Y), Offset(17.6, band2Y - 1.2), stroke);
    canvas.drawLine(
      Offset(6.4, band2Y + 2.2),
      Offset(17.6, band2Y + 1.0),
      fineStroke,
    );
    if (band3Y < bottomY - 2) {
      canvas.drawLine(
        Offset(6.4, band3Y),
        Offset(17.6, band3Y - 1.2),
        fineStroke,
      );
    }

    // Signature 'x' mark inside the exposed rubber top cap
    final cx = 12.0;
    final cy = (topLeftY + topRightY) / 2 + 1.6;
    canvas.drawLine(
      Offset(cx - 1.2, cy - 1.1),
      Offset(cx + 1.2, cy + 1.3),
      stroke,
    );
    canvas.drawLine(
      Offset(cx + 1.2, cy - 1.1),
      Offset(cx - 1.2, cy + 1.3),
      stroke,
    );
  }

  // Reference tool #6: concentric ink dot core mounted above dock bezel stem.
  void _paintReferenceOpticalWell(
    Canvas canvas,
    Paint paper,
    Paint stroke,
    Paint solidInk,
    double bottomY, {
    required bool dockAnchored,
  }) {
    _paintPaddleTool(canvas, paper, stroke, bottomY, (c) {
      c.drawCircle(const Offset(12.0, 11.8), 7.0, paper);
      c.drawCircle(const Offset(12.0, 11.8), 7.0, stroke);
      c.drawCircle(const Offset(12.0, 11.8), 4.4, solidInk);
    });
  }

  void _paintStemPinTool(
    Canvas canvas,
    Paint paper,
    Paint stroke,
    Paint solidInk,
    double bottomY,
  ) {
    _paintPaddleTool(canvas, paper, stroke, bottomY, (c) {
      final head = Path()
        ..moveTo(8.5, 4.6)
        ..lineTo(15.5, 4.6)
        ..lineTo(14.5, 9.4)
        ..lineTo(16.6, 12.6)
        ..lineTo(7.4, 12.6)
        ..lineTo(9.5, 9.4)
        ..close();
      c.drawPath(head, paper);
      c.drawPath(head, stroke);
      c.drawLine(const Offset(12.0, 12.6), const Offset(12.0, 18.2), stroke);
      c.drawCircle(const Offset(12.0, 18.2), 1.2, solidInk);
    });
  }

  @override
  bool shouldRepaint(covariant _CanvasToolIllustrationPainter oldDelegate) {
    return oldDelegate.tool != tool ||
        oldDelegate.inkColor != inkColor ||
        oldDelegate.paperColor != paperColor ||
        oldDelegate.tipAccentColor != tipAccentColor ||
        oldDelegate.isSelected != isSelected ||
        oldDelegate.dockAnchored != dockAnchored;
  }
}
