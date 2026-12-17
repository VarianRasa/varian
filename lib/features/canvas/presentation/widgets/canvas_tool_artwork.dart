import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:varian/app/theme.dart';
import 'package:varian/features/canvas/state/tool_provider.dart';

/// Editorial architectural ink-and-paper tool illustration rendered across
/// canvas docks, quick launchers, and drag previews.
///
/// Every [CanvasTool] renders as a crisp vector instrument or drafting plate
/// on a normalized 24x24 grid while preserving [iconFor] for legacy metadata.
class CanvasToolArtwork extends StatelessWidget {
  final CanvasTool tool;
  final double size;
  final Color? iconColor;
  final Color? accentColor;
  final Color? surfaceColor;
  final bool isSelected;

  const CanvasToolArtwork({
    required this.tool,
    required this.size,
    this.iconColor,
    this.accentColor,
    this.surfaceColor,
    this.isSelected = false,
    super.key,
  });

  /// Returns false now that all canvas tools use illustrated instrument artwork.
  static bool isTallTactileTool(CanvasTool tool) => true;

  /// Returns false so pointer and drafting tools share cohesive instrument motion.
  static bool usesClassicIcon(CanvasTool tool) => false;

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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ink = (iconColor ?? tokens.text).withValues(alpha: 1.0);
    final paper =
        surfaceColor ??
        (isDark ? tokens.panelElevated : const Color(0xFFFFFFFF));
    final tipAccent = accentColor ?? (isSelected ? tokens.accent : ink);
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _CanvasToolIllustrationPainter(
          tool: tool,
          inkColor: ink,
          paperColor: paper,
          tipAccentColor: tipAccent,
          isSelected: isSelected,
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

  const _CanvasToolIllustrationPainter({
    required this.tool,
    required this.inkColor,
    required this.paperColor,
    required this.tipAccentColor,
    required this.isSelected,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final scale = math.min(size.width, size.height) / 24.0;
    canvas.save();
    canvas.translate(
      (size.width - 24.0 * scale) / 2,
      (size.height - 24.0 * scale) / 2,
    );
    canvas.scale(scale, scale);

    final stroke = Paint()
      ..color = inkColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.35
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final fineStroke = Paint()
      ..color = inkColor.withValues(alpha: 0.78)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final paper = Paint()
      ..color = paperColor
      ..style = PaintingStyle.fill;

    final inkFill = Paint()
      ..color = inkColor
      ..style = PaintingStyle.fill;

    final accentFill = Paint()
      ..color = tipAccentColor
      ..style = PaintingStyle.fill;

    switch (tool) {
      case CanvasTool.select:
        _paintDashedLasso(canvas, stroke, fineStroke, accentFill);
      case CanvasTool.hand:
        _paintDraftingHand(canvas, paper, stroke, fineStroke);
      case CanvasTool.zoom:
        _paintLoupe(canvas, paper, stroke, fineStroke, accentFill);
      case CanvasTool.pen:
        _paintFountainPen(canvas, paper, stroke, fineStroke, accentFill);
      case CanvasTool.highlight:
        _paintChiselHighlighter(canvas, paper, stroke, fineStroke, accentFill);
      case CanvasTool.brush:
        _paintDraftingPencil(canvas, paper, stroke, fineStroke, accentFill);
      case CanvasTool.eraser:
        _paintBlockEraser(canvas, paper, stroke, fineStroke, accentFill);
      case CanvasTool.laser:
        _paintOpticalWell(canvas, paper, stroke, accentFill);
      case CanvasTool.sketchCard:
        _paintSketchPad(canvas, paper, stroke, fineStroke, accentFill);
      case CanvasTool.drawingPaper:
        _paintDraftingPad(canvas, paper, stroke, fineStroke);
      case CanvasTool.annotate:
        _paintPushPin(canvas, paper, stroke, accentFill);
      case CanvasTool.frame:
        _paintFrameSheet(canvas, paper, stroke, accentFill);
      case CanvasTool.rectangle:
        _paintDraftingBox(canvas, paper, stroke, fineStroke, accentFill);
      case CanvasTool.ellipse:
        _paintCompassCircle(canvas, paper, stroke, fineStroke, accentFill);
      case CanvasTool.diamond:
        _paintDiamondNode(canvas, paper, stroke, fineStroke, accentFill);
      case CanvasTool.cylinder:
        _paintCylinderStack(canvas, paper, stroke, accentFill);
      case CanvasTool.parallelogram:
        _paintParallelogramSlab(canvas, paper, stroke, fineStroke);
      case CanvasTool.line:
        _paintVectorSegment(canvas, stroke, accentFill);
      case CanvasTool.arrow:
        _paintDraftingArrow(canvas, stroke, accentFill);
      case CanvasTool.connector:
        _paintElbowConnector(canvas, stroke, accentFill);
      case CanvasTool.diagramShape:
        _paintGeometricTriad(canvas, paper, stroke, accentFill);
      case CanvasTool.mindMap:
        _paintMindMap(canvas, paper, stroke, accentFill);
      case CanvasTool.mermaid:
        _paintFlowchart(canvas, paper, stroke, accentFill);
      case CanvasTool.aiFlowNode:
        _paintAiPipelineNode(canvas, paper, stroke, fineStroke, accentFill);
      case CanvasTool.mathNode:
        _paintMathPlate(canvas, paper, stroke, fineStroke, accentFill);
      case CanvasTool.chart:
        _paintColumnChart(canvas, paper, stroke, accentFill);
      case CanvasTool.text:
        _paintTypographyPlate(canvas, paper, stroke, fineStroke, accentFill);
      case CanvasTool.stickyNote:
        _paintStickyCard(canvas, paper, stroke, fineStroke);
      case CanvasTool.stickyStack:
        _paintStickyStack(canvas, paper, stroke, fineStroke);
      case CanvasTool.document:
        _paintSpecDocument(canvas, paper, stroke, fineStroke, accentFill);
      case CanvasTool.colorSwatch:
        _paintSwatchDeck(canvas, paper, stroke, accentFill);
      case CanvasTool.codeBlock:
        _paintCodePlate(canvas, paper, stroke, fineStroke, accentFill);
      case CanvasTool.flipCard:
        _paintFlipCard(canvas, paper, stroke, fineStroke, accentFill);
      case CanvasTool.todoList:
        _paintChecklistPlate(canvas, paper, stroke, fineStroke, accentFill);
      case CanvasTool.tableGrid:
        _paintScheduleGrid(canvas, paper, stroke, fineStroke, accentFill);
      case CanvasTool.columnContainer:
        _paintColumnBays(canvas, paper, stroke, fineStroke);
      case CanvasTool.moodboard:
        _paintMoodboardSheet(canvas, paper, stroke, accentFill);
      case CanvasTool.nestedBoard:
        _paintNestedBoards(canvas, paper, stroke, accentFill);
      case CanvasTool.component:
        _paintComponentCluster(canvas, paper, stroke, accentFill);
      case CanvasTool.actionButton:
        _paintActionKey(canvas, paper, stroke, accentFill);
      case CanvasTool.matrix2x2:
        _paintQuadrantMatrix(canvas, paper, stroke, fineStroke, accentFill);
      case CanvasTool.timeline:
        _paintTimelineTrack(canvas, paper, stroke, accentFill);
      case CanvasTool.image:
        _paintPictureFrame(canvas, paper, stroke, accentFill);
      case CanvasTool.fileCard:
        _paintFolioFile(canvas, paper, stroke, fineStroke, accentFill);
      case CanvasTool.model3d:
        _paintIsometricCube(canvas, paper, stroke, fineStroke, accentFill);
      case CanvasTool.linkCard:
        _paintChainLink(canvas, paper, stroke, accentFill);
      case CanvasTool.videoCard:
        _paintVideoFrame(canvas, paper, stroke, accentFill);
      case CanvasTool.audioCard:
        _paintAudioMeter(canvas, paper, stroke, inkFill, accentFill);
      case CanvasTool.mapCard:
        _paintFoldedMap(canvas, paper, stroke, fineStroke, accentFill);
      case CanvasTool.embed:
        _paintEmbedWindow(canvas, paper, stroke, fineStroke, accentFill);
      case CanvasTool.comment:
        _paintCalloutBubble(canvas, paper, stroke, fineStroke);
      case CanvasTool.poll:
        _paintPollBars(canvas, paper, stroke, accentFill);
      case CanvasTool.alignmentScale:
        _paintCalibratedScale(canvas, paper, stroke, accentFill);
      case CanvasTool.spinnerWheel:
        _paintCompassWheel(canvas, paper, stroke, accentFill);
    }

    canvas.restore();
  }

  void _drawCardSheet(
    Canvas canvas,
    Rect rect,
    Paint paper,
    Paint stroke, {
    double radius = 2.6,
  }) {
    final rr = RRect.fromRectAndRadius(rect, Radius.circular(radius));
    canvas.drawRRect(rr, paper);
    canvas.drawRRect(rr, stroke);
  }

  void _drawDashedPath(
    Canvas canvas,
    Path path,
    Paint paint, {
    double dash = 2.1,
    double gap = 1.8,
  }) {
    for (final metric in path.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += dash + gap) {
        final end = math.min(d + dash, metric.length);
        canvas.drawPath(metric.extractPath(d, end), paint);
      }
    }
  }

  // Selection lasso marquee matching reference tool #5.
  void _paintDashedLasso(
    Canvas canvas,
    Paint stroke,
    Paint fineStroke,
    Paint accentFill,
  ) {
    final loop = Path()..addOval(const Rect.fromLTRB(4.5, 4.0, 17.5, 16.0));
    _drawDashedPath(canvas, loop, stroke, dash: 2.0, gap: 1.7);

    final tail = Path()
      ..moveTo(11.0, 16.0)
      ..quadraticBezierTo(11.0, 20.5, 16.0, 20.5)
      ..quadraticBezierTo(19.0, 20.5, 19.5, 17.8);
    _drawDashedPath(canvas, tail, fineStroke, dash: 1.8, gap: 1.5);
    canvas.drawCircle(const Offset(11.0, 16.0), 1.8, accentFill);
  }

  void _paintDraftingHand(
    Canvas canvas,
    Paint paper,
    Paint stroke,
    Paint fineStroke,
  ) {
    final palm = Path()
      ..moveTo(7.2, 20.5)
      ..lineTo(7.2, 13.5)
      ..lineTo(5.6, 11.6)
      ..arcToPoint(const Offset(7.8, 10.1), radius: const Radius.circular(1.3))
      ..lineTo(8.8, 11.4)
      ..lineTo(8.8, 5.8)
      ..arcToPoint(const Offset(11.0, 5.8), radius: const Radius.circular(1.1))
      ..lineTo(11.0, 10.2)
      ..lineTo(11.2, 4.6)
      ..arcToPoint(const Offset(13.4, 4.6), radius: const Radius.circular(1.1))
      ..lineTo(13.4, 10.2)
      ..lineTo(13.6, 5.8)
      ..arcToPoint(const Offset(15.8, 5.8), radius: const Radius.circular(1.1))
      ..lineTo(15.8, 10.8)
      ..lineTo(16.2, 8.2)
      ..arcToPoint(const Offset(18.2, 8.6), radius: const Radius.circular(1.0))
      ..lineTo(17.6, 16.2)
      ..quadraticBezierTo(17.3, 19.4, 15.2, 20.5)
      ..close();
    canvas.drawPath(palm, paper);
    canvas.drawPath(palm, stroke);
    canvas.drawLine(
      const Offset(8.5, 18.0),
      const Offset(15.0, 18.0),
      fineStroke,
    );
  }

  void _paintLoupe(
    Canvas canvas,
    Paint paper,
    Paint stroke,
    Paint fineStroke,
    Paint accentFill,
  ) {
    canvas.drawLine(const Offset(14.5, 14.5), const Offset(20.0, 20.0), stroke);
    canvas.drawCircle(const Offset(10.2, 10.2), 5.6, paper);
    canvas.drawCircle(const Offset(10.2, 10.2), 5.6, stroke);
    canvas.drawLine(
      const Offset(8.2, 10.2),
      const Offset(12.2, 10.2),
      fineStroke,
    );
    canvas.drawLine(
      const Offset(10.2, 8.2),
      const Offset(10.2, 12.2),
      fineStroke,
    );
    canvas.drawCircle(const Offset(19.8, 19.8), 1.3, accentFill);
  }

  // Upright fountain nib marker matching reference tool #1.
  void _paintFountainPen(
    Canvas canvas,
    Paint paper,
    Paint stroke,
    Paint fineStroke,
    Paint accentFill,
  ) {
    final body = Path()
      ..moveTo(7.4, 21.8)
      ..quadraticBezierTo(7.8, 13.0, 10.5, 6.2)
      ..lineTo(12.0, 3.2)
      ..lineTo(13.5, 6.2)
      ..quadraticBezierTo(16.2, 13.0, 16.6, 21.8)
      ..close();
    canvas.drawPath(body, paper);
    canvas.drawPath(body, stroke);

    final nib = Path()
      ..moveTo(10.4, 6.4)
      ..lineTo(12.0, 2.8)
      ..lineTo(13.6, 6.4)
      ..close();
    canvas.drawPath(nib, accentFill);
    canvas.drawLine(
      const Offset(12.0, 6.4),
      const Offset(12.0, 12.4),
      fineStroke,
    );
    canvas.drawCircle(const Offset(12.0, 12.8), 0.9, accentFill);
  }

  // Broad chisel highlighter matching reference tool #2.
  void _paintChiselHighlighter(
    Canvas canvas,
    Paint paper,
    Paint stroke,
    Paint fineStroke,
    Paint accentFill,
  ) {
    final barrel = Path()
      ..moveTo(7.0, 21.8)
      ..lineTo(7.0, 13.4)
      ..quadraticBezierTo(7.0, 11.2, 9.0, 10.2)
      ..lineTo(9.0, 7.6)
      ..lineTo(15.0, 7.6)
      ..lineTo(15.0, 10.2)
      ..quadraticBezierTo(17.0, 11.2, 17.0, 13.4)
      ..lineTo(17.0, 21.8)
      ..close();
    canvas.drawPath(barrel, paper);
    canvas.drawPath(barrel, stroke);

    final chiselTip = Path()
      ..moveTo(9.5, 7.6)
      ..lineTo(9.5, 4.6)
      ..lineTo(14.5, 2.8)
      ..lineTo(14.5, 7.6)
      ..close();
    canvas.drawPath(chiselTip, accentFill);
    canvas.drawLine(
      const Offset(8.6, 10.6),
      const Offset(15.4, 10.6),
      fineStroke,
    );
  }

  // Sharpened architectural drafting pencil matching reference tool #3.
  void _paintDraftingPencil(
    Canvas canvas,
    Paint paper,
    Paint stroke,
    Paint fineStroke,
    Paint accentFill,
  ) {
    final pencil = Path()
      ..moveTo(7.6, 21.8)
      ..lineTo(7.6, 9.8)
      ..lineTo(12.0, 2.5)
      ..lineTo(16.4, 9.8)
      ..lineTo(16.4, 21.8)
      ..close();
    canvas.drawPath(pencil, paper);
    canvas.drawPath(pencil, stroke);

    final graphiteTip = Path()
      ..moveTo(10.1, 5.7)
      ..lineTo(12.0, 2.5)
      ..lineTo(13.9, 5.7)
      ..close();
    canvas.drawPath(graphiteTip, accentFill);

    // Fluted wood collar scallops + precision band lines
    final collar = Path()
      ..moveTo(7.6, 10.4)
      ..quadraticBezierTo(9.1, 9.2, 10.5, 10.4)
      ..quadraticBezierTo(12.0, 9.2, 13.5, 10.4)
      ..quadraticBezierTo(14.9, 9.2, 16.4, 10.4);
    canvas.drawPath(collar, fineStroke);
    canvas.drawLine(
      const Offset(7.8, 18.8),
      const Offset(16.2, 18.8),
      fineStroke,
    );
    canvas.drawCircle(const Offset(12.0, 15.2), 1.0, accentFill);
  }

  // Striped sleeved block eraser matching reference tool #4.
  void _paintBlockEraser(
    Canvas canvas,
    Paint paper,
    Paint stroke,
    Paint fineStroke,
    Paint accentFill,
  ) {
    final eraser = Path()
      ..moveTo(7.5, 21.8)
      ..lineTo(7.5, 5.6)
      ..lineTo(16.5, 3.8)
      ..lineTo(16.5, 21.8)
      ..close();
    canvas.drawPath(eraser, paper);
    canvas.drawPath(eraser, stroke);

    // Sleeve division bands & crisp corner x mark
    canvas.drawLine(
      const Offset(7.5, 9.2),
      const Offset(16.5, 7.6),
      fineStroke,
    );
    canvas.drawLine(const Offset(7.5, 12.6), const Offset(16.5, 11.2), stroke);
    canvas.drawLine(
      const Offset(7.5, 15.4),
      const Offset(16.5, 14.0),
      fineStroke,
    );
    canvas.drawLine(
      const Offset(7.5, 18.2),
      const Offset(16.5, 16.8),
      fineStroke,
    );
    canvas.drawLine(
      const Offset(11.0, 5.8),
      const Offset(13.0, 7.3),
      accentFill,
    );
    canvas.drawLine(
      const Offset(13.0, 5.5),
      const Offset(11.0, 7.6),
      fineStroke,
    );
  }

  // Solid ink optical core dot ringed symmetrically matching reference tool #6.
  void _paintOpticalWell(
    Canvas canvas,
    Paint paper,
    Paint stroke,
    Paint accentFill,
  ) {
    canvas.drawCircle(const Offset(12, 12), 7.4, paper);
    canvas.drawCircle(const Offset(12, 12), 7.4, stroke);
    canvas.drawCircle(const Offset(12, 12), 4.8, accentFill);
  }

  void _paintSketchPad(
    Canvas canvas,
    Paint paper,
    Paint stroke,
    Paint fineStroke,
    Paint accentFill,
  ) {
    _drawCardSheet(
      canvas,
      const Rect.fromLTRB(4.5, 4.5, 19.5, 20.5),
      paper,
      stroke,
    );
    for (final x in [8.0, 12.0, 16.0]) {
      canvas.drawLine(Offset(x, 3.2), Offset(x, 5.8), stroke);
    }
    final squiggle = Path()
      ..moveTo(7.5, 15.5)
      ..quadraticBezierTo(10.0, 9.5, 12.2, 13.0)
      ..quadraticBezierTo(14.5, 16.5, 16.8, 10.5);
    canvas.drawPath(squiggle, stroke);
    canvas.drawCircle(const Offset(16.8, 10.5), 1.2, accentFill);
    canvas.drawLine(
      const Offset(7.5, 18.0),
      const Offset(14.5, 18.0),
      fineStroke,
    );
  }

  void _paintDraftingPad(
    Canvas canvas,
    Paint paper,
    Paint stroke,
    Paint fineStroke,
  ) {
    _drawCardSheet(
      canvas,
      const Rect.fromLTRB(4.0, 5.0, 20.0, 19.5),
      paper,
      stroke,
    );
    canvas.drawLine(
      const Offset(12.0, 5.0),
      const Offset(12.0, 19.5),
      fineStroke,
    );
    canvas.drawLine(
      const Offset(6.5, 9.5),
      const Offset(10.0, 9.5),
      fineStroke,
    );
    canvas.drawLine(
      const Offset(6.5, 13.0),
      const Offset(10.0, 13.0),
      fineStroke,
    );
    canvas.drawLine(
      const Offset(14.0, 9.5),
      const Offset(17.5, 9.5),
      fineStroke,
    );
    canvas.drawLine(
      const Offset(14.0, 13.0),
      const Offset(17.5, 13.0),
      fineStroke,
    );
  }

  void _paintPushPin(
    Canvas canvas,
    Paint paper,
    Paint stroke,
    Paint accentFill,
  ) {
    final head = Path()
      ..moveTo(8.5, 4.5)
      ..lineTo(15.5, 4.5)
      ..lineTo(14.5, 9.5)
      ..lineTo(16.8, 13.0)
      ..lineTo(7.2, 13.0)
      ..lineTo(9.5, 9.5)
      ..close();
    canvas.drawPath(head, paper);
    canvas.drawPath(head, stroke);
    canvas.drawLine(const Offset(12.0, 13.0), const Offset(12.0, 20.5), stroke);
    canvas.drawCircle(const Offset(12.0, 20.2), 1.3, accentFill);
  }

  void _paintFrameSheet(
    Canvas canvas,
    Paint paper,
    Paint stroke,
    Paint accentFill,
  ) {
    canvas.drawRect(const Rect.fromLTRB(6.5, 6.5, 17.5, 17.5), paper);
    canvas.drawRect(const Rect.fromLTRB(6.5, 6.5, 17.5, 17.5), stroke);
    for (final line in [
      (const Offset(6.5, 3.8), const Offset(6.5, 6.5)),
      (const Offset(17.5, 3.8), const Offset(17.5, 6.5)),
      (const Offset(6.5, 17.5), const Offset(6.5, 20.2)),
      (const Offset(17.5, 17.5), const Offset(17.5, 20.2)),
      (const Offset(3.8, 6.5), const Offset(6.5, 6.5)),
      (const Offset(17.5, 6.5), const Offset(20.2, 6.5)),
      (const Offset(3.8, 17.5), const Offset(6.5, 17.5)),
      (const Offset(17.5, 17.5), const Offset(20.2, 17.5)),
    ]) {
      canvas.drawLine(line.$1, line.$2, stroke);
    }
    canvas.drawCircle(const Offset(9.2, 9.2), 1.1, accentFill);
  }

  void _paintDraftingBox(
    Canvas canvas,
    Paint paper,
    Paint stroke,
    Paint fineStroke,
    Paint accentFill,
  ) {
    canvas.drawRect(const Rect.fromLTRB(5.2, 5.2, 18.8, 18.8), paper);
    canvas.drawRect(const Rect.fromLTRB(5.2, 5.2, 18.8, 18.8), stroke);
    for (final pt in [
      const Offset(5.2, 5.2),
      const Offset(18.8, 5.2),
      const Offset(5.2, 18.8),
      const Offset(18.8, 18.8),
    ]) {
      canvas.drawCircle(pt, 1.35, accentFill);
    }
    canvas.drawLine(
      const Offset(8.5, 12.0),
      const Offset(15.5, 12.0),
      fineStroke,
    );
  }

  void _paintCompassCircle(
    Canvas canvas,
    Paint paper,
    Paint stroke,
    Paint fineStroke,
    Paint accentFill,
  ) {
    canvas.drawCircle(const Offset(12, 12), 7.0, paper);
    canvas.drawCircle(const Offset(12, 12), 7.0, stroke);
    canvas.drawLine(const Offset(12, 3.6), const Offset(12, 20.4), fineStroke);
    canvas.drawLine(const Offset(3.6, 12), const Offset(20.4, 12), fineStroke);
    canvas.drawCircle(const Offset(12, 12), 1.5, accentFill);
  }

  void _paintDiamondNode(
    Canvas canvas,
    Paint paper,
    Paint stroke,
    Paint fineStroke,
    Paint accentFill,
  ) {
    final p = Path()
      ..moveTo(12, 4.2)
      ..lineTo(19.8, 12)
      ..lineTo(12, 19.8)
      ..lineTo(4.2, 12)
      ..close();
    canvas.drawPath(p, paper);
    canvas.drawPath(p, stroke);
    canvas.drawLine(const Offset(12, 7.6), const Offset(12, 16.4), fineStroke);
    canvas.drawCircle(const Offset(12, 4.2), 1.3, accentFill);
  }

  void _paintCylinderStack(
    Canvas canvas,
    Paint paper,
    Paint stroke,
    Paint accentFill,
  ) {
    final body = Path()
      ..moveTo(5.5, 7.0)
      ..lineTo(5.5, 17.0)
      ..arcToPoint(
        const Offset(18.5, 17.0),
        radius: const Radius.elliptical(6.5, 2.8),
        clockwise: false,
      )
      ..lineTo(18.5, 7.0)
      ..close();
    canvas.drawPath(body, paper);
    canvas.drawPath(body, stroke);
    const topOval = Rect.fromLTRB(5.5, 4.5, 18.5, 9.5);
    canvas.drawOval(topOval, paper);
    canvas.drawOval(topOval, stroke);
    canvas.drawOval(const Rect.fromLTRB(8.0, 6.0, 16.0, 8.0), accentFill);
  }

  void _paintParallelogramSlab(
    Canvas canvas,
    Paint paper,
    Paint stroke,
    Paint fineStroke,
  ) {
    final slab = Path()
      ..moveTo(7.2, 6.0)
      ..lineTo(20.2, 6.0)
      ..lineTo(16.8, 18.0)
      ..lineTo(3.8, 18.0)
      ..close();
    canvas.drawPath(slab, paper);
    canvas.drawPath(slab, stroke);
    canvas.drawLine(
      const Offset(7.2, 15.0),
      const Offset(15.2, 15.0),
      fineStroke,
    );
  }

  void _paintVectorSegment(Canvas canvas, Paint stroke, Paint accentFill) {
    canvas.drawLine(const Offset(5.0, 19.0), const Offset(19.0, 5.0), stroke);
    canvas.drawCircle(const Offset(5.0, 19.0), 1.9, accentFill);
    canvas.drawCircle(const Offset(19.0, 5.0), 1.9, accentFill);
  }

  void _paintDraftingArrow(Canvas canvas, Paint stroke, Paint accentFill) {
    canvas.drawLine(const Offset(5.0, 19.0), const Offset(17.5, 6.5), stroke);
    final head = Path()
      ..moveTo(19.2, 4.8)
      ..lineTo(11.8, 6.0)
      ..lineTo(18.0, 12.2)
      ..close();
    canvas.drawPath(head, accentFill);
    canvas.drawCircle(const Offset(5.0, 19.0), 1.5, stroke);
  }

  void _paintElbowConnector(Canvas canvas, Paint stroke, Paint accentFill) {
    final pipe = Path()
      ..moveTo(5.0, 7.0)
      ..lineTo(12.0, 7.0)
      ..lineTo(12.0, 17.0)
      ..lineTo(18.2, 17.0);
    canvas.drawPath(pipe, stroke);
    canvas.drawCircle(const Offset(5.0, 7.0), 1.8, accentFill);
    final head = Path()
      ..moveTo(19.8, 17.0)
      ..lineTo(16.4, 14.8)
      ..lineTo(16.4, 19.2)
      ..close();
    canvas.drawPath(head, accentFill);
  }

  void _paintGeometricTriad(
    Canvas canvas,
    Paint paper,
    Paint stroke,
    Paint accentFill,
  ) {
    canvas.drawCircle(const Offset(15.5, 9.0), 4.2, paper);
    canvas.drawCircle(const Offset(15.5, 9.0), 4.2, stroke);
    canvas.drawRect(const Rect.fromLTRB(4.5, 11.0, 12.5, 19.0), paper);
    canvas.drawRect(const Rect.fromLTRB(4.5, 11.0, 12.5, 19.0), stroke);
    final tri = Path()
      ..moveTo(14.5, 11.5)
      ..lineTo(19.8, 19.5)
      ..lineTo(9.2, 19.5)
      ..close();
    canvas.drawPath(tri, paper);
    canvas.drawPath(tri, stroke);
    canvas.drawCircle(const Offset(14.5, 16.5), 1.1, accentFill);
  }

  void _paintMindMap(
    Canvas canvas,
    Paint paper,
    Paint stroke,
    Paint accentFill,
  ) {
    canvas.drawLine(const Offset(9.0, 12.0), const Offset(16.5, 6.5), stroke);
    canvas.drawLine(const Offset(9.0, 12.0), const Offset(17.5, 12.0), stroke);
    canvas.drawLine(const Offset(9.0, 12.0), const Offset(16.5, 17.5), stroke);
    canvas.drawCircle(const Offset(7.2, 12.0), 3.0, paper);
    canvas.drawCircle(const Offset(7.2, 12.0), 3.0, stroke);
    canvas.drawCircle(const Offset(7.2, 12.0), 1.3, accentFill);
    for (final pt in [
      const Offset(17.5, 6.5),
      const Offset(18.2, 12.0),
      const Offset(17.5, 17.5),
    ]) {
      canvas.drawCircle(pt, 2.1, paper);
      canvas.drawCircle(pt, 2.1, stroke);
    }
  }

  void _paintFlowchart(
    Canvas canvas,
    Paint paper,
    Paint stroke,
    Paint accentFill,
  ) {
    canvas.drawLine(const Offset(12.0, 8.5), const Offset(12.0, 11.5), stroke);
    canvas.drawLine(const Offset(7.5, 11.5), const Offset(16.5, 11.5), stroke);
    canvas.drawLine(const Offset(7.5, 11.5), const Offset(7.5, 14.5), stroke);
    canvas.drawLine(const Offset(16.5, 11.5), const Offset(16.5, 14.5), stroke);
    _drawCardSheet(
      canvas,
      const Rect.fromLTRB(8.5, 4.0, 15.5, 8.5),
      paper,
      stroke,
      radius: 1.4,
    );
    _drawCardSheet(
      canvas,
      const Rect.fromLTRB(4.5, 14.5, 10.5, 19.2),
      paper,
      stroke,
      radius: 1.4,
    );
    _drawCardSheet(
      canvas,
      const Rect.fromLTRB(13.5, 14.5, 19.5, 19.2),
      paper,
      stroke,
      radius: 1.4,
    );
    canvas.drawCircle(const Offset(12.0, 6.25), 1.0, accentFill);
  }

  void _paintAiPipelineNode(
    Canvas canvas,
    Paint paper,
    Paint stroke,
    Paint fineStroke,
    Paint accentFill,
  ) {
    _drawCardSheet(
      canvas,
      const Rect.fromLTRB(4.5, 6.0, 19.5, 18.0),
      paper,
      stroke,
      radius: 2.5,
    );
    canvas.drawLine(const Offset(2.8, 12.0), const Offset(4.5, 12.0), stroke);
    canvas.drawLine(const Offset(19.5, 12.0), const Offset(21.2, 12.0), stroke);
    canvas.drawCircle(const Offset(2.8, 12.0), 1.1, accentFill);
    canvas.drawCircle(const Offset(21.2, 12.0), 1.1, accentFill);
    final star = Path()
      ..moveTo(12.0, 8.2)
      ..lineTo(13.4, 11.0)
      ..lineTo(16.2, 12.0)
      ..lineTo(13.4, 13.0)
      ..lineTo(12.0, 15.8)
      ..lineTo(10.6, 13.0)
      ..lineTo(7.8, 12.0)
      ..lineTo(10.6, 11.0)
      ..close();
    canvas.drawPath(star, fineStroke);
  }

  void _paintMathPlate(
    Canvas canvas,
    Paint paper,
    Paint stroke,
    Paint fineStroke,
    Paint accentFill,
  ) {
    _drawCardSheet(
      canvas,
      const Rect.fromLTRB(4.2, 4.8, 19.8, 19.2),
      paper,
      stroke,
    );
    final sigma = Path()
      ..moveTo(15.2, 8.0)
      ..lineTo(8.8, 8.0)
      ..lineTo(12.8, 12.0)
      ..lineTo(8.8, 16.0)
      ..lineTo(15.2, 16.0);
    canvas.drawPath(sigma, stroke);
    canvas.drawLine(
      const Offset(15.2, 8.0),
      const Offset(15.2, 9.2),
      fineStroke,
    );
    canvas.drawCircle(const Offset(16.8, 16.0), 1.0, accentFill);
  }

  void _paintColumnChart(
    Canvas canvas,
    Paint paper,
    Paint stroke,
    Paint accentFill,
  ) {
    canvas.drawLine(const Offset(4.5, 4.5), const Offset(4.5, 19.5), stroke);
    canvas.drawLine(const Offset(4.5, 19.5), const Offset(20.0, 19.5), stroke);
    canvas.drawRect(const Rect.fromLTRB(7.0, 13.5, 10.2, 19.5), paper);
    canvas.drawRect(const Rect.fromLTRB(7.0, 13.5, 10.2, 19.5), stroke);
    canvas.drawRect(const Rect.fromLTRB(11.6, 7.0, 14.8, 19.5), accentFill);
    canvas.drawRect(const Rect.fromLTRB(16.2, 10.5, 19.4, 19.5), paper);
    canvas.drawRect(const Rect.fromLTRB(16.2, 10.5, 19.4, 19.5), stroke);
  }

  void _paintTypographyPlate(
    Canvas canvas,
    Paint paper,
    Paint stroke,
    Paint fineStroke,
    Paint accentFill,
  ) {
    _drawCardSheet(
      canvas,
      const Rect.fromLTRB(4.5, 4.5, 19.5, 19.5),
      paper,
      stroke,
    );
    canvas.drawLine(const Offset(8.0, 16.5), const Offset(12.0, 7.5), stroke);
    canvas.drawLine(const Offset(12.0, 7.5), const Offset(16.0, 16.5), stroke);
    canvas.drawLine(
      const Offset(9.4, 13.6),
      const Offset(14.6, 13.6),
      fineStroke,
    );
    canvas.drawCircle(const Offset(12.0, 7.5), 1.1, accentFill);
  }

  void _paintStickyCard(
    Canvas canvas,
    Paint paper,
    Paint stroke,
    Paint fineStroke,
  ) {
    final note = Path()
      ..moveTo(5.0, 5.0)
      ..lineTo(19.0, 5.0)
      ..lineTo(19.0, 14.5)
      ..lineTo(14.5, 19.0)
      ..lineTo(5.0, 19.0)
      ..close();
    canvas.drawPath(note, paper);
    canvas.drawPath(note, stroke);
    final fold = Path()
      ..moveTo(14.5, 19.0)
      ..lineTo(14.5, 14.5)
      ..lineTo(19.0, 14.5);
    canvas.drawPath(fold, stroke);
    canvas.drawLine(
      const Offset(8.0, 9.5),
      const Offset(15.5, 9.5),
      fineStroke,
    );
    canvas.drawLine(
      const Offset(8.0, 12.8),
      const Offset(13.0, 12.8),
      fineStroke,
    );
  }

  void _paintStickyStack(
    Canvas canvas,
    Paint paper,
    Paint stroke,
    Paint fineStroke,
  ) {
    _drawCardSheet(
      canvas,
      const Rect.fromLTRB(7.0, 4.0, 19.5, 16.5),
      paper,
      fineStroke,
      radius: 1.8,
    );
    _drawCardSheet(
      canvas,
      const Rect.fromLTRB(5.5, 5.8, 18.0, 18.2),
      paper,
      fineStroke,
      radius: 1.8,
    );
    _drawCardSheet(
      canvas,
      const Rect.fromLTRB(4.0, 7.5, 16.5, 20.0),
      paper,
      stroke,
      radius: 1.8,
    );
    canvas.drawLine(
      const Offset(6.8, 11.8),
      const Offset(13.5, 11.8),
      fineStroke,
    );
  }

  void _paintSpecDocument(
    Canvas canvas,
    Paint paper,
    Paint stroke,
    Paint fineStroke,
    Paint accentFill,
  ) {
    _drawCardSheet(
      canvas,
      const Rect.fromLTRB(5.5, 3.8, 18.5, 20.2),
      paper,
      stroke,
    );
    canvas.drawRect(const Rect.fromLTRB(8.0, 6.8, 13.0, 8.3), accentFill);
    canvas.drawLine(
      const Offset(8.0, 11.2),
      const Offset(16.0, 11.2),
      fineStroke,
    );
    canvas.drawLine(
      const Offset(8.0, 14.0),
      const Offset(16.0, 14.0),
      fineStroke,
    );
    canvas.drawLine(
      const Offset(8.0, 16.8),
      const Offset(13.5, 16.8),
      fineStroke,
    );
  }

  void _paintSwatchDeck(
    Canvas canvas,
    Paint paper,
    Paint stroke,
    Paint accentFill,
  ) {
    canvas.save();
    canvas.translate(8.5, 18.0);
    canvas.rotate(0.45);
    _drawCardSheet(
      canvas,
      const Rect.fromLTRB(-2.5, -13.0, 3.5, 1.5),
      paper,
      stroke,
      radius: 1.4,
    );
    canvas.restore();

    canvas.save();
    canvas.translate(8.5, 18.0);
    canvas.rotate(0.2);
    _drawCardSheet(
      canvas,
      const Rect.fromLTRB(-2.5, -13.0, 3.5, 1.5),
      paper,
      stroke,
      radius: 1.4,
    );
    canvas.restore();

    _drawCardSheet(
      canvas,
      const Rect.fromLTRB(5.8, 5.0, 11.8, 19.5),
      paper,
      stroke,
      radius: 1.4,
    );
    canvas.drawRect(const Rect.fromLTRB(7.2, 6.5, 10.4, 11.5), accentFill);
    canvas.drawCircle(const Offset(8.8, 16.8), 1.0, stroke);
  }

  void _paintCodePlate(
    Canvas canvas,
    Paint paper,
    Paint stroke,
    Paint fineStroke,
    Paint accentFill,
  ) {
    _drawCardSheet(
      canvas,
      const Rect.fromLTRB(4.0, 5.0, 20.0, 19.0),
      paper,
      stroke,
    );
    canvas.drawLine(
      const Offset(4.0, 8.6),
      const Offset(20.0, 8.6),
      fineStroke,
    );
    final leftAngle = Path()
      ..moveTo(9.5, 11.4)
      ..lineTo(7.0, 13.8)
      ..lineTo(9.5, 16.2);
    final rightAngle = Path()
      ..moveTo(14.5, 11.4)
      ..lineTo(17.0, 13.8)
      ..lineTo(14.5, 16.2);
    canvas.drawPath(leftAngle, stroke);
    canvas.drawPath(rightAngle, stroke);
    canvas.drawLine(const Offset(12.8, 11.0), const Offset(11.2, 16.6), stroke);
    canvas.drawCircle(const Offset(6.6, 6.8), 0.9, accentFill);
  }

  void _paintFlipCard(
    Canvas canvas,
    Paint paper,
    Paint stroke,
    Paint fineStroke,
    Paint accentFill,
  ) {
    _drawCardSheet(
      canvas,
      const Rect.fromLTRB(7.0, 5.0, 19.5, 16.5),
      paper,
      fineStroke,
    );
    _drawCardSheet(
      canvas,
      const Rect.fromLTRB(4.5, 7.5, 17.0, 19.0),
      paper,
      stroke,
    );
    canvas.drawArc(
      const Rect.fromLTRB(7.5, 10.5, 14.0, 16.0),
      math.pi * 0.2,
      math.pi * 1.4,
      false,
      stroke,
    );
    canvas.drawCircle(const Offset(13.2, 11.5), 1.0, accentFill);
  }

  void _paintChecklistPlate(
    Canvas canvas,
    Paint paper,
    Paint stroke,
    Paint fineStroke,
    Paint accentFill,
  ) {
    _drawCardSheet(
      canvas,
      const Rect.fromLTRB(5.0, 4.2, 19.0, 19.8),
      paper,
      stroke,
    );
    canvas.drawRect(const Rect.fromLTRB(7.5, 7.5, 10.2, 10.2), accentFill);
    canvas.drawLine(
      const Offset(11.8, 8.8),
      const Offset(16.5, 8.8),
      fineStroke,
    );
    canvas.drawRect(const Rect.fromLTRB(7.5, 12.2, 10.2, 14.9), fineStroke);
    canvas.drawLine(
      const Offset(11.8, 13.5),
      const Offset(16.5, 13.5),
      fineStroke,
    );
    canvas.drawLine(
      const Offset(7.5, 17.2),
      const Offset(15.0, 17.2),
      fineStroke,
    );
  }

  void _paintScheduleGrid(
    Canvas canvas,
    Paint paper,
    Paint stroke,
    Paint fineStroke,
    Paint accentFill,
  ) {
    _drawCardSheet(
      canvas,
      const Rect.fromLTRB(4.2, 5.0, 19.8, 19.0),
      paper,
      stroke,
    );
    canvas.drawRect(const Rect.fromLTRB(4.2, 5.0, 19.8, 8.4), accentFill);
    canvas.drawLine(
      const Offset(4.2, 13.5),
      const Offset(19.8, 13.5),
      fineStroke,
    );
    canvas.drawLine(
      const Offset(9.5, 8.4),
      const Offset(9.5, 19.0),
      fineStroke,
    );
    canvas.drawLine(
      const Offset(14.6, 8.4),
      const Offset(14.6, 19.0),
      fineStroke,
    );
  }

  void _paintColumnBays(
    Canvas canvas,
    Paint paper,
    Paint stroke,
    Paint fineStroke,
  ) {
    _drawCardSheet(
      canvas,
      const Rect.fromLTRB(4.0, 5.2, 20.0, 18.8),
      paper,
      stroke,
    );
    canvas.drawLine(const Offset(9.3, 5.2), const Offset(9.3, 18.8), stroke);
    canvas.drawLine(const Offset(14.7, 5.2), const Offset(14.7, 18.8), stroke);
    canvas.drawLine(const Offset(5.8, 9.0), const Offset(7.6, 9.0), fineStroke);
    canvas.drawLine(
      const Offset(11.1, 9.0),
      const Offset(12.9, 9.0),
      fineStroke,
    );
    canvas.drawLine(
      const Offset(16.4, 9.0),
      const Offset(18.2, 9.0),
      fineStroke,
    );
  }

  void _paintMoodboardSheet(
    Canvas canvas,
    Paint paper,
    Paint stroke,
    Paint accentFill,
  ) {
    _drawCardSheet(
      canvas,
      const Rect.fromLTRB(4.2, 4.5, 11.2, 19.5),
      paper,
      stroke,
      radius: 1.8,
    );
    _drawCardSheet(
      canvas,
      const Rect.fromLTRB(12.8, 4.5, 19.8, 11.2),
      paper,
      stroke,
      radius: 1.8,
    );
    _drawCardSheet(
      canvas,
      const Rect.fromLTRB(12.8, 12.8, 19.8, 19.5),
      paper,
      stroke,
      radius: 1.8,
    );
    canvas.drawCircle(const Offset(16.3, 7.8), 1.3, accentFill);
  }

  void _paintNestedBoards(
    Canvas canvas,
    Paint paper,
    Paint stroke,
    Paint accentFill,
  ) {
    _drawCardSheet(
      canvas,
      const Rect.fromLTRB(4.2, 4.8, 19.8, 19.2),
      paper,
      stroke,
    );
    canvas.drawLine(const Offset(4.2, 8.8), const Offset(19.8, 8.8), stroke);
    canvas.drawRect(const Rect.fromLTRB(6.5, 11.0, 13.5, 16.8), stroke);
    canvas.drawRect(const Rect.fromLTRB(15.2, 11.0, 17.6, 16.8), accentFill);
  }

  void _paintComponentCluster(
    Canvas canvas,
    Paint paper,
    Paint stroke,
    Paint accentFill,
  ) {
    for (final c in [
      const Offset(12.0, 6.2),
      const Offset(17.8, 12.0),
      const Offset(12.0, 17.8),
      const Offset(6.2, 12.0),
    ]) {
      final d = Path()
        ..moveTo(c.dx, c.dy - 2.8)
        ..lineTo(c.dx + 2.8, c.dy)
        ..lineTo(c.dx, c.dy + 2.8)
        ..lineTo(c.dx - 2.8, c.dy)
        ..close();
      canvas.drawPath(d, paper);
      canvas.drawPath(d, stroke);
    }
    canvas.drawCircle(const Offset(12.0, 12.0), 1.8, accentFill);
  }

  void _paintActionKey(
    Canvas canvas,
    Paint paper,
    Paint stroke,
    Paint accentFill,
  ) {
    _drawCardSheet(
      canvas,
      const Rect.fromLTRB(4.5, 7.2, 19.5, 16.8),
      paper,
      stroke,
      radius: 3.5,
    );
    canvas.drawCircle(const Offset(9.0, 12.0), 2.0, accentFill);
    canvas.drawLine(const Offset(12.5, 12.0), const Offset(16.8, 12.0), stroke);
  }

  void _paintQuadrantMatrix(
    Canvas canvas,
    Paint paper,
    Paint stroke,
    Paint fineStroke,
    Paint accentFill,
  ) {
    _drawCardSheet(
      canvas,
      const Rect.fromLTRB(4.5, 4.5, 19.5, 19.5),
      paper,
      stroke,
    );
    canvas.drawLine(
      const Offset(12.0, 4.5),
      const Offset(12.0, 19.5),
      fineStroke,
    );
    canvas.drawLine(
      const Offset(4.5, 12.0),
      const Offset(19.5, 12.0),
      fineStroke,
    );
    canvas.drawCircle(const Offset(8.2, 8.2), 1.4, accentFill);
    canvas.drawCircle(const Offset(15.8, 15.8), 1.4, stroke);
  }

  void _paintTimelineTrack(
    Canvas canvas,
    Paint paper,
    Paint stroke,
    Paint accentFill,
  ) {
    canvas.drawLine(const Offset(4.0, 13.0), const Offset(20.0, 13.0), stroke);
    for (final flag in [
      (7.0, 6.5, 13.0, false),
      (12.0, 13.0, 18.5, true),
      (17.0, 6.5, 13.0, false),
    ]) {
      canvas.drawLine(
        Offset(flag.$1, flag.$2),
        Offset(flag.$1, flag.$3),
        stroke,
      );
      canvas.drawCircle(
        Offset(flag.$1, flag.$4 ? 18.5 : 6.5),
        2.0,
        flag.$4 ? accentFill : paper,
      );
      if (!flag.$4) {
        canvas.drawCircle(Offset(flag.$1, 6.5), 2.0, stroke);
      }
    }
  }

  void _paintPictureFrame(
    Canvas canvas,
    Paint paper,
    Paint stroke,
    Paint accentFill,
  ) {
    _drawCardSheet(
      canvas,
      const Rect.fromLTRB(4.5, 5.0, 19.5, 19.0),
      paper,
      stroke,
    );
    final mountain = Path()
      ..moveTo(5.8, 17.8)
      ..lineTo(10.0, 12.5)
      ..lineTo(13.2, 15.5)
      ..lineTo(16.0, 11.2)
      ..lineTo(18.5, 17.8);
    canvas.drawPath(mountain, stroke);
    canvas.drawCircle(const Offset(9.2, 8.8), 1.4, accentFill);
  }

  void _paintFolioFile(
    Canvas canvas,
    Paint paper,
    Paint stroke,
    Paint fineStroke,
    Paint accentFill,
  ) {
    final doc = Path()
      ..moveTo(6.0, 4.0)
      ..lineTo(14.5, 4.0)
      ..lineTo(18.0, 7.5)
      ..lineTo(18.0, 20.0)
      ..lineTo(6.0, 20.0)
      ..close();
    canvas.drawPath(doc, paper);
    canvas.drawPath(doc, stroke);
    canvas.drawLine(
      const Offset(14.5, 4.0),
      const Offset(14.5, 7.5),
      fineStroke,
    );
    canvas.drawLine(
      const Offset(14.5, 7.5),
      const Offset(18.0, 7.5),
      fineStroke,
    );
    canvas.drawLine(
      const Offset(8.5, 11.5),
      const Offset(15.5, 11.5),
      fineStroke,
    );
    canvas.drawLine(
      const Offset(8.5, 14.8),
      const Offset(13.8, 14.8),
      fineStroke,
    );
    canvas.drawCircle(const Offset(9.0, 8.0), 1.0, accentFill);
  }

  void _paintIsometricCube(
    Canvas canvas,
    Paint paper,
    Paint stroke,
    Paint fineStroke,
    Paint accentFill,
  ) {
    final hex = Path()
      ..moveTo(12.0, 3.8)
      ..lineTo(19.2, 8.0)
      ..lineTo(19.2, 16.0)
      ..lineTo(12.0, 20.2)
      ..lineTo(4.8, 16.0)
      ..lineTo(4.8, 8.0)
      ..close();
    canvas.drawPath(hex, paper);
    canvas.drawPath(hex, stroke);
    canvas.drawLine(const Offset(12.0, 12.0), const Offset(12.0, 20.2), stroke);
    canvas.drawLine(
      const Offset(12.0, 12.0),
      const Offset(4.8, 8.0),
      fineStroke,
    );
    canvas.drawLine(
      const Offset(12.0, 12.0),
      const Offset(19.2, 8.0),
      fineStroke,
    );
    canvas.drawCircle(const Offset(12.0, 12.0), 1.5, accentFill);
  }

  void _paintChainLink(
    Canvas canvas,
    Paint paper,
    Paint stroke,
    Paint accentFill,
  ) {
    canvas.save();
    canvas.translate(12, 12);
    canvas.rotate(-math.pi / 4);
    final left = RRect.fromRectAndRadius(
      const Rect.fromLTRB(-8.0, -3.2, 1.5, 3.2),
      const Radius.circular(3.2),
    );
    final right = RRect.fromRectAndRadius(
      const Rect.fromLTRB(-1.5, -3.2, 8.0, 3.2),
      const Radius.circular(3.2),
    );
    canvas.drawRRect(left, paper);
    canvas.drawRRect(left, stroke);
    canvas.drawRRect(right, paper);
    canvas.drawRRect(right, stroke);
    canvas.drawCircle(Offset.zero, 1.3, accentFill);
    canvas.restore();
  }

  void _paintVideoFrame(
    Canvas canvas,
    Paint paper,
    Paint stroke,
    Paint accentFill,
  ) {
    _drawCardSheet(
      canvas,
      const Rect.fromLTRB(4.0, 5.5, 20.0, 18.5),
      paper,
      stroke,
    );
    final play = Path()
      ..moveTo(10.0, 8.8)
      ..lineTo(15.8, 12.0)
      ..lineTo(10.0, 15.2)
      ..close();
    canvas.drawPath(play, accentFill);
  }

  void _paintAudioMeter(
    Canvas canvas,
    Paint paper,
    Paint stroke,
    Paint inkFill,
    Paint accentFill,
  ) {
    _drawCardSheet(
      canvas,
      const Rect.fromLTRB(4.0, 6.2, 20.0, 17.8),
      paper,
      stroke,
    );
    final accentBar = Paint()
      ..color = tipAccentColor
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    for (final bar in [
      (7.4, 10.2, 13.8, false),
      (10.4, 8.2, 15.8, true),
      (13.6, 9.2, 14.8, false),
      (16.6, 10.6, 13.4, false),
    ]) {
      canvas.drawLine(
        Offset(bar.$1, bar.$2),
        Offset(bar.$1, bar.$3),
        bar.$4 ? accentBar : stroke,
      );
    }
  }

  void _paintFoldedMap(
    Canvas canvas,
    Paint paper,
    Paint stroke,
    Paint fineStroke,
    Paint accentFill,
  ) {
    final mapShape = Path()
      ..moveTo(4.0, 6.5)
      ..lineTo(9.2, 4.8)
      ..lineTo(14.8, 6.8)
      ..lineTo(20.0, 5.0)
      ..lineTo(20.0, 17.8)
      ..lineTo(14.8, 19.6)
      ..lineTo(9.2, 17.6)
      ..lineTo(4.0, 19.4)
      ..close();
    canvas.drawPath(mapShape, paper);
    canvas.drawPath(mapShape, stroke);
    canvas.drawLine(
      const Offset(9.2, 4.8),
      const Offset(9.2, 17.6),
      fineStroke,
    );
    canvas.drawLine(
      const Offset(14.8, 6.8),
      const Offset(14.8, 19.6),
      fineStroke,
    );
    canvas.drawCircle(const Offset(14.8, 11.2), 1.6, accentFill);
  }

  void _paintEmbedWindow(
    Canvas canvas,
    Paint paper,
    Paint stroke,
    Paint fineStroke,
    Paint accentFill,
  ) {
    _drawCardSheet(
      canvas,
      const Rect.fromLTRB(4.0, 5.0, 20.0, 19.0),
      paper,
      stroke,
    );
    canvas.drawLine(
      const Offset(4.0, 8.8),
      const Offset(20.0, 8.8),
      fineStroke,
    );
    canvas.drawCircle(const Offset(6.5, 6.9), 0.9, accentFill);
    canvas.drawRect(const Rect.fromLTRB(7.2, 11.4, 16.8, 16.4), fineStroke);
  }

  void _paintCalloutBubble(
    Canvas canvas,
    Paint paper,
    Paint stroke,
    Paint fineStroke,
  ) {
    final bubble = Path()
      ..moveTo(5.0, 5.5)
      ..lineTo(19.0, 5.5)
      ..lineTo(19.0, 16.2)
      ..lineTo(10.5, 16.2)
      ..lineTo(6.5, 19.5)
      ..lineTo(6.5, 16.2)
      ..lineTo(5.0, 16.2)
      ..close();
    canvas.drawPath(bubble, paper);
    canvas.drawPath(bubble, stroke);
    canvas.drawLine(
      const Offset(8.0, 9.6),
      const Offset(15.8, 9.6),
      fineStroke,
    );
    canvas.drawLine(
      const Offset(8.0, 12.6),
      const Offset(13.2, 12.6),
      fineStroke,
    );
  }

  void _paintPollBars(
    Canvas canvas,
    Paint paper,
    Paint stroke,
    Paint accentFill,
  ) {
    _drawCardSheet(
      canvas,
      const Rect.fromLTRB(4.5, 5.0, 19.5, 19.0),
      paper,
      stroke,
    );
    canvas.drawRect(const Rect.fromLTRB(7.0, 8.0, 15.8, 10.2), accentFill);
    canvas.drawRect(const Rect.fromLTRB(7.0, 11.8, 12.2, 13.8), stroke);
    canvas.drawRect(const Rect.fromLTRB(7.0, 15.2, 14.0, 17.2), stroke);
  }

  void _paintCalibratedScale(
    Canvas canvas,
    Paint paper,
    Paint stroke,
    Paint accentFill,
  ) {
    canvas.drawLine(const Offset(4.5, 12.0), const Offset(19.5, 12.0), stroke);
    for (final x in [5.5, 9.0, 12.5, 16.0, 18.5]) {
      canvas.drawLine(Offset(x, 9.6), Offset(x, 14.4), stroke);
    }
    canvas.drawCircle(const Offset(12.5, 12.0), 2.3, paper);
    canvas.drawCircle(const Offset(12.5, 12.0), 2.3, accentFill);
  }

  void _paintCompassWheel(
    Canvas canvas,
    Paint paper,
    Paint stroke,
    Paint accentFill,
  ) {
    canvas.drawCircle(const Offset(12.0, 12.0), 7.5, paper);
    canvas.drawCircle(const Offset(12.0, 12.0), 7.5, stroke);
    final wedge = Path()
      ..moveTo(12.0, 12.0)
      ..lineTo(12.0, 5.0)
      ..arcToPoint(const Offset(18.0, 8.5), radius: const Radius.circular(7.0))
      ..close();
    canvas.drawPath(wedge, accentFill);
    canvas.drawCircle(const Offset(12.0, 12.0), 1.6, stroke);
  }

  @override
  bool shouldRepaint(covariant _CanvasToolIllustrationPainter oldDelegate) {
    return oldDelegate.tool != tool ||
        oldDelegate.inkColor != inkColor ||
        oldDelegate.paperColor != paperColor ||
        oldDelegate.tipAccentColor != tipAccentColor ||
        oldDelegate.isSelected != isSelected;
  }
}
