import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:varian/app/theme.dart';
import 'package:varian/features/canvas/state/tool_provider.dart';

/// Tool visual asset renderer across the Canvas dock, quick launchers, fanned
/// action cards, and drag pills.
///
/// - Pointer navigation tools (`select`, `hand`) preserve their classic Lucide icons.
/// - Drawing instruments (`brush`, `pen`, `highlight`, `eraser`, `laser`, `annotate`)
///   render as sculpted 3D physical studio instruments anchored along the dock edge.
/// - All remaining creation, diagram, card, and structure tools render as sculpted 3D
///   miniatures tinted with the material cues of the objects they place on canvas.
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

  /// Returns true for non-classic tools using custom sculpted 3D artwork.
  static bool isTallTactileTool(CanvasTool tool) => !usesClassicIcon(tool);

  /// Pointer tools (`select` and `hand`) retain their classic Lucide icons.
  static bool usesClassicIcon(CanvasTool tool) =>
      tool == CanvasTool.select || tool == CanvasTool.hand;

  /// Intentional asymmetric resting tilt (radians) so sculpted tools sit like
  /// real physical objects on a drafting tray instead of a rigid flat row.
  /// Straightens slightly toward 0 on hover/selection.
  static double restingAngleFor(CanvasTool tool) => switch (tool) {
    CanvasTool.select || CanvasTool.hand => 0.0,
    CanvasTool.frame => -0.095,
    CanvasTool.rectangle => 0.085,
    CanvasTool.ellipse => -0.075,
    CanvasTool.diamond => 0.07,
    CanvasTool.cylinder => -0.06,
    CanvasTool.parallelogram => 0.09,
    CanvasTool.line => -0.055,
    CanvasTool.arrow => -0.045,
    CanvasTool.connector => 0.08,
    CanvasTool.diagramShape => -0.07,
    CanvasTool.mindMap => 0.065,
    CanvasTool.mermaid => -0.075,
    CanvasTool.aiFlowNode => 0.085,
    CanvasTool.mathNode => -0.08,
    CanvasTool.chart => -0.065,
    CanvasTool.drawingPaper => -0.08,
    CanvasTool.brush => -0.105,
    CanvasTool.eraser => 0.095,
    CanvasTool.highlight => -0.075,
    CanvasTool.laser => 0.085,
    CanvasTool.pen => 0.095,
    CanvasTool.sketchCard => -0.09,
    CanvasTool.annotate => 0.11,
    CanvasTool.text => -0.115,
    CanvasTool.stickyNote => 0.11,
    CanvasTool.stickyStack => -0.095,
    CanvasTool.document => 0.075,
    CanvasTool.colorSwatch => -0.10,
    CanvasTool.codeBlock => -0.085,
    CanvasTool.flipCard => 0.09,
    CanvasTool.todoList => 0.065,
    CanvasTool.tableGrid => -0.055,
    CanvasTool.columnContainer => 0.07,
    CanvasTool.moodboard => -0.085,
    CanvasTool.nestedBoard => 0.06,
    CanvasTool.component => -0.07,
    CanvasTool.actionButton => 0.065,
    CanvasTool.matrix2x2 => -0.06,
    CanvasTool.timeline => 0.05,
    CanvasTool.image => -0.09,
    CanvasTool.fileCard => 0.08,
    CanvasTool.model3d => -0.065,
    CanvasTool.linkCard => 0.085,
    CanvasTool.videoCard => -0.07,
    CanvasTool.audioCard => 0.06,
    CanvasTool.mapCard => -0.08,
    CanvasTool.embed => 0.065,
    CanvasTool.comment => 0.095,
    CanvasTool.poll => -0.07,
    CanvasTool.alignmentScale => 0.055,
    CanvasTool.spinnerWheel => -0.08,
    CanvasTool.zoom => -0.09,
  };

  /// Grounded material tint representing the real canvas object each tool produces.
  static Color accentTintFor(CanvasTool tool) => switch (tool) {
    CanvasTool.stickyNote ||
    CanvasTool.stickyStack ||
    CanvasTool.highlight => const Color(0xFFF5B82E),
    CanvasTool.frame ||
    CanvasTool.rectangle ||
    CanvasTool.diagramShape => const Color(0xFF3B82F6),
    CanvasTool.arrow ||
    CanvasTool.connector ||
    CanvasTool.line ||
    CanvasTool.mermaid => const Color(0xFF2563EB),
    CanvasTool.text || CanvasTool.document => const Color(0xFF475569),
    CanvasTool.brush || CanvasTool.zoom => const Color(0xFF2563EB),
    CanvasTool.pen => const Color(0xFF1E293B),
    CanvasTool.eraser ||
    CanvasTool.annotate ||
    CanvasTool.laser => const Color(0xFFEF4444),
    CanvasTool.ellipse ||
    CanvasTool.cylinder ||
    CanvasTool.todoList ||
    CanvasTool.mapCard => const Color(0xFF10B981),
    CanvasTool.diamond ||
    CanvasTool.component ||
    CanvasTool.aiFlowNode ||
    CanvasTool.mindMap ||
    CanvasTool.model3d => const Color(0xFF6366F1),
    CanvasTool.chart ||
    CanvasTool.poll ||
    CanvasTool.timeline => const Color(0xFF0EA5E9),
    CanvasTool.comment ||
    CanvasTool.moodboard ||
    CanvasTool.spinnerWheel => const Color(0xFFF97316),
    CanvasTool.codeBlock ||
    CanvasTool.embed ||
    CanvasTool.videoCard ||
    CanvasTool.audioCard => const Color(0xFF334155),
    CanvasTool.colorSwatch || CanvasTool.flipCard => const Color(0xFFEC4899),
    CanvasTool.image || CanvasTool.fileCard => const Color(0xFF0284C7),
    _ => const Color(0xFF64748B),
  };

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
    final ink = (iconColor ?? (isDark ? tokens.text : const Color(0xFF182030)))
        .withValues(alpha: 1.0);
    final paper =
        surfaceColor ??
        (isDark ? const Color(0xFFF3F6FC) : const Color(0xFFFFFFFF));
    final accent =
        accentColor ?? (isSelected ? tokens.accent : accentTintFor(tool));
    final targetHeight = height ?? size;

    return SizedBox(
      width: size,
      height: targetHeight,
      child: CustomPaint(
        painter: _CanvasTool3DPainter(
          tool: tool,
          inkColor: ink,
          paperColor: paper,
          accentColor: accent,
          themeAccent: tokens.accent,
          isDark: isDark,
          isSelected: isSelected,
          dockAnchored: dockAnchored && isDrawingInstrument(tool),
        ),
      ),
    );
  }
}

Color _mix(Color a, Color b, double t) => Color.lerp(a, b, t) ?? a;

Color _darken(Color c, double amount) =>
    _mix(c, const Color(0xFF090D16), amount);

Color _lighten(Color c, double amount) =>
    _mix(c, const Color(0xFFFFFFFF), amount);

class _CanvasTool3DPainter extends CustomPainter {
  final CanvasTool tool;
  final Color inkColor;
  final Color paperColor;
  final Color accentColor;
  final Color themeAccent;
  final bool isDark;
  final bool isSelected;
  final bool dockAnchored;

  const _CanvasTool3DPainter({
    required this.tool,
    required this.inkColor,
    required this.paperColor,
    required this.accentColor,
    required this.themeAccent,
    required this.isDark,
    required this.isSelected,
    required this.dockAnchored,
  });

  Paint _grad(Rect rect, Color topLeft, Color bottomRight) => Paint()
    ..shader = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [topLeft, bottomRight],
    ).createShader(rect)
    ..style = PaintingStyle.fill;

  Paint _metalH(Rect rect, {Color base = const Color(0xFFDCE3EC)}) => Paint()
    ..shader = LinearGradient(
      begin: Alignment.centerLeft,
      end: Alignment.centerRight,
      colors: [
        _darken(base, 0.28),
        _lighten(base, 0.55),
        _darken(base, 0.06),
        _darken(base, 0.36),
      ],
      stops: const [0.0, 0.32, 0.65, 1.0],
    ).createShader(rect)
    ..style = PaintingStyle.fill;

  Paint _solid(Color color) => Paint()
    ..color = color
    ..style = PaintingStyle.fill;

  Paint _rimStroke(double width, {double alpha = 0.72}) => Paint()
    ..color = Colors.white.withValues(alpha: alpha)
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 24.0;
    final viewH = size.height / scale;

    canvas.save();
    canvas.scale(scale, scale);

    final outlineAlpha = isDark ? 0.58 : 0.72;
    final strokeColor = isSelected
        ? _darken(themeAccent, isDark ? 0.05 : 0.34)
        : (isDark ? const Color(0xFF0B1020) : inkColor).withValues(
            alpha: outlineAlpha,
          );

    final stroke = Paint()
      ..color = strokeColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = isSelected ? 0.95 : 0.78
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final fineStroke = Paint()
      ..color = (isDark ? const Color(0xFF1E293B) : inkColor).withValues(
        alpha: 0.42,
      )
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.68
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final shadowPaint = Paint()
      ..color = const Color(0xFF080D1A).withValues(
        alpha: isSelected ? (isDark ? 0.44 : 0.24) : (isDark ? 0.30 : 0.16),
      )
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.8);

    // Subtle grounded cast shadow beneath non-anchored objects.
    if (!dockAnchored && !CanvasToolArtwork.isDrawingInstrument(tool)) {
      canvas.drawOval(const Rect.fromLTRB(3.4, 17.6, 20.6, 21.8), shadowPaint);
    }

    final bottomY = dockAnchored ? viewH : 22.4;
    final crispPaperTop = const Color(0xFFFFFFFF);
    final crispPaperBot = const Color(0xFFE7EDF7);
    final neutralSide = const Color(0xFFCBD5E1);
    final neutralDeep = const Color(0xFF94A3B8);
    final darkInk = const Color(0xFF1E293B);

    switch (tool) {
      case CanvasTool.select:
      case CanvasTool.hand:
        break;

      // --- Physical 3D Studio Drawing Instruments (Image #2 craft) ---
      case CanvasTool.brush:
        _paint3DPaintbrush(canvas, stroke, fineStroke, bottomY);
      case CanvasTool.pen:
        _paint3DFountainPen(canvas, stroke, fineStroke, bottomY);
      case CanvasTool.highlight:
        _paint3DHighlighter(canvas, stroke, fineStroke, bottomY);
      case CanvasTool.eraser:
        _paint3DEraser(canvas, stroke, fineStroke, bottomY);
      case CanvasTool.laser:
        _paint3DLaserStylus(canvas, stroke, bottomY);
      case CanvasTool.annotate:
        _paint3DPushPin(canvas, stroke);

      // --- Core Geometry & Connectors as Sculpted 3D Objects ---
      case CanvasTool.frame:
        _paint3DFrame(canvas, stroke, fineStroke);
      case CanvasTool.rectangle:
        final rect = const Rect.fromLTRB(3.6, 5.2, 17.8, 17.0);
        _draw3DBox(
          canvas,
          rect,
          2.6,
          2.8,
          topColor: const Color(0xFFEBF2FF),
          bottomColor: const Color(0xFFBFD4FE),
          rightWallColor: const Color(0xFF7FA6F8),
          bottomWallColor: const Color(0xFF4F7CE8),
          stroke: stroke,
          radius: 2.0,
        );
        // Inner soft bevel card sheen
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTRB(5.0, 6.6, 16.4, 15.6),
            const Radius.circular(1.1),
          ),
          _rimStroke(0.6, alpha: 0.72),
        );
        for (final corner in const [
          Offset(3.6, 5.2),
          Offset(17.8, 5.2),
          Offset(3.6, 17.0),
          Offset(17.8, 17.0),
        ]) {
          _drawKnobHandle(
            canvas,
            corner,
            1.45,
            const Color(0xFF2563EB),
            stroke,
          );
        }
      case CanvasTool.ellipse:
        _draw3DCylinder(
          canvas,
          const Offset(11.8, 10.2),
          7.6,
          5.3,
          4.0,
          topLight: const Color(0xFFD1FAE5),
          topDark: const Color(0xFF34D399),
          wallLight: const Color(0xFF10B981),
          wallDark: const Color(0xFF047857),
          stroke: stroke,
        );
        canvas.drawOval(
          const Rect.fromLTRB(7.0, 6.8, 13.8, 10.2),
          _solid(Colors.white.withValues(alpha: 0.42)),
        );
      case CanvasTool.diamond:
        _draw3DExtrudedPoly(
          canvas,
          const [
            Offset(11.6, 3.0),
            Offset(19.2, 10.4),
            Offset(11.6, 17.6),
            Offset(4.0, 10.4),
          ],
          1.4,
          3.4,
          topLight: const Color(0xFFE0E7FF),
          topDark: const Color(0xFF818CF8),
          wallColor: const Color(0xFF4338CA),
          stroke: stroke,
        );
        canvas.drawCircle(
          const Offset(11.6, 10.4),
          1.4,
          _solid(Colors.white.withValues(alpha: 0.86)),
        );
      case CanvasTool.cylinder:
        _draw3DCylinder(
          canvas,
          const Offset(12.0, 6.8),
          7.0,
          3.1,
          10.2,
          topLight: const Color(0xFFA7F3D0),
          topDark: const Color(0xFF34D399),
          wallLight: const Color(0xFF10B981),
          wallDark: const Color(0xFF065F46),
          stroke: stroke,
        );
        // Subtle data platter bands
        for (final y in [10.6, 13.9]) {
          canvas.drawArc(
            Rect.fromCenter(center: Offset(12.0, y), width: 14.0, height: 6.2),
            0.12,
            math.pi - 0.24,
            false,
            _rimStroke(0.55, alpha: 0.55),
          );
        }
      case CanvasTool.parallelogram:
        _draw3DExtrudedPoly(
          canvas,
          const [
            Offset(7.4, 5.2),
            Offset(19.8, 5.2),
            Offset(15.8, 16.4),
            Offset(3.4, 16.4),
          ],
          1.8,
          2.8,
          topLight: const Color(0xFFF1F5F9),
          topDark: const Color(0xFF94A3B8),
          wallColor: const Color(0xFF475569),
          stroke: stroke,
        );
      case CanvasTool.line:
        _draw3DBarLine(
          canvas,
          const Offset(5.0, 17.6),
          const Offset(18.6, 6.0),
          barLight: const Color(0xFF93C5FD),
          barDark: const Color(0xFF2563EB),
          wallColor: const Color(0xFF1E3A8A),
          capColor: const Color(0xFF1D4ED8),
          stroke: stroke,
        );
      case CanvasTool.arrow:
        _paint3DArrow(canvas, stroke);
      case CanvasTool.connector:
        _paint3DElbowConnector(canvas, stroke);
      case CanvasTool.diagramShape:
        _draw3DCylinder(
          canvas,
          const Offset(15.0, 8.0),
          4.4,
          3.0,
          2.6,
          topLight: const Color(0xFFFDE68A),
          topDark: const Color(0xFFF59E0B),
          wallLight: const Color(0xFFD97706),
          wallDark: const Color(0xFF92400E),
          stroke: stroke,
        );
        _draw3DBox(
          canvas,
          const Rect.fromLTRB(3.8, 9.8, 11.4, 17.2),
          1.8,
          2.0,
          topColor: const Color(0xFFDBEAFE),
          bottomColor: const Color(0xFF60A5FA),
          rightWallColor: const Color(0xFF3B82F6),
          bottomWallColor: const Color(0xFF1D4ED8),
          stroke: stroke,
          radius: 1.4,
        );
        _draw3DExtrudedPoly(
          canvas,
          const [Offset(14.8, 10.6), Offset(20.0, 17.8), Offset(9.6, 17.8)],
          1.4,
          2.0,
          topLight: const Color(0xFFA7F3D0),
          topDark: const Color(0xFF10B981),
          wallColor: const Color(0xFF047857),
          stroke: stroke,
        );

      // --- Diagrams, Charts & Math ---
      case CanvasTool.mindMap:
        final branchPaint = Paint()
          ..color = const Color(0xFF64748B)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.25
          ..strokeCap = StrokeCap.round;
        canvas.drawLine(
          const Offset(8.4, 12.6),
          const Offset(16.8, 7.2),
          branchPaint,
        );
        canvas.drawLine(
          const Offset(8.4, 12.6),
          const Offset(17.4, 12.6),
          branchPaint,
        );
        canvas.drawLine(
          const Offset(8.4, 12.6),
          const Offset(16.8, 17.6),
          branchPaint,
        );
        _draw3DCylinder(
          canvas,
          const Offset(6.8, 11.8),
          3.4,
          2.5,
          2.2,
          topLight: const Color(0xFFC7D2FE),
          topDark: const Color(0xFF6366F1),
          wallLight: const Color(0xFF4F46E5),
          wallDark: const Color(0xFF3730A3),
          stroke: stroke,
        );
        for (final node in const [
          (
            Offset(17.2, 6.8),
            Color(0xFFFED7AA),
            Color(0xFFF97316),
            Color(0xFFC2410C),
          ),
          (
            Offset(17.8, 12.0),
            Color(0xFFA7F3D0),
            Color(0xFF10B981),
            Color(0xFF047857),
          ),
          (
            Offset(17.2, 17.0),
            Color(0xFFBAE6FD),
            Color(0xFF0EA5E9),
            Color(0xFF0369A1),
          ),
        ]) {
          _draw3DCylinder(
            canvas,
            node.$1,
            2.3,
            1.7,
            1.6,
            topLight: node.$2,
            topDark: node.$3,
            wallLight: node.$3,
            wallDark: node.$4,
            stroke: stroke,
          );
        }
      case CanvasTool.mermaid:
        final flowLine = Paint()
          ..color = const Color(0xFF475569)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.15
          ..strokeCap = StrokeCap.round;
        canvas.drawLine(
          const Offset(11.5, 8.2),
          const Offset(11.5, 11.6),
          flowLine,
        );
        canvas.drawLine(
          const Offset(6.6, 11.6),
          const Offset(16.2, 11.6),
          flowLine,
        );
        canvas.drawLine(
          const Offset(6.6, 11.6),
          const Offset(6.6, 14.4),
          flowLine,
        );
        canvas.drawLine(
          const Offset(16.2, 11.6),
          const Offset(16.2, 14.4),
          flowLine,
        );
        _draw3DBox(
          canvas,
          const Rect.fromLTRB(7.6, 3.6, 15.4, 8.0),
          1.4,
          1.6,
          topColor: const Color(0xFFE0E7FF),
          bottomColor: const Color(0xFF818CF8),
          rightWallColor: const Color(0xFF6366F1),
          bottomWallColor: const Color(0xFF4338CA),
          stroke: stroke,
          radius: 1.2,
        );
        _draw3DBox(
          canvas,
          const Rect.fromLTRB(3.4, 14.2, 9.6, 18.2),
          1.4,
          1.6,
          topColor: const Color(0xFFDCFCE7),
          bottomColor: const Color(0xFF4ADE80),
          rightWallColor: const Color(0xFF22C55E),
          bottomWallColor: const Color(0xFF15803D),
          stroke: stroke,
          radius: 1.2,
        );
        _draw3DBox(
          canvas,
          const Rect.fromLTRB(13.0, 14.2, 19.2, 18.2),
          1.4,
          1.6,
          topColor: const Color(0xFFBAE6FD),
          bottomColor: const Color(0xFF38BDF8),
          rightWallColor: const Color(0xFF0EA5E9),
          bottomWallColor: const Color(0xFF0369A1),
          stroke: stroke,
          radius: 1.2,
        );
      case CanvasTool.aiFlowNode:
        _draw3DBox(
          canvas,
          const Rect.fromLTRB(4.0, 5.4, 18.2, 16.6),
          2.2,
          2.5,
          topColor: const Color(0xFFEEF2FF),
          bottomColor: const Color(0xFFC7D2FE),
          rightWallColor: const Color(0xFF6366F1),
          bottomWallColor: const Color(0xFF3730A3),
          stroke: stroke,
          radius: 2.2,
        );
        _drawKnobHandle(
          canvas,
          const Offset(3.0, 11.0),
          1.4,
          const Color(0xFF0EA5E9),
          stroke,
        );
        _drawKnobHandle(
          canvas,
          const Offset(19.2, 11.0),
          1.4,
          const Color(0xFF6366F1),
          stroke,
        );
        final spark = Path()
          ..moveTo(11.1, 7.6)
          ..lineTo(12.2, 10.1)
          ..lineTo(14.7, 11.0)
          ..lineTo(12.2, 11.9)
          ..lineTo(11.1, 14.4)
          ..lineTo(10.0, 11.9)
          ..lineTo(7.5, 11.0)
          ..lineTo(10.0, 10.1)
          ..close();
        canvas.drawPath(
          spark,
          _grad(
            const Rect.fromLTRB(7.5, 7.6, 14.7, 14.4),
            const Color(0xFF4F46E5),
            const Color(0xFF0284C7),
          ),
        );
      case CanvasTool.mathNode:
        _draw3DBox(
          canvas,
          const Rect.fromLTRB(4.0, 4.8, 18.0, 17.2),
          2.2,
          2.4,
          topColor: const Color(0xFFFAF8F2),
          bottomColor: const Color(0xFFE7E2D4),
          rightWallColor: const Color(0xFFC8C0AB),
          bottomWallColor: const Color(0xFF9C937C),
          stroke: stroke,
          radius: 2.0,
        );
        canvas.drawPath(
          Path()
            ..moveTo(14.0, 7.6)
            ..lineTo(8.0, 7.6)
            ..lineTo(11.8, 11.0)
            ..lineTo(8.0, 14.4)
            ..lineTo(14.0, 14.4),
          Paint()
            ..color = darkInk
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.4
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round,
        );
        canvas.drawCircle(
          const Offset(15.6, 14.2),
          1.1,
          _solid(const Color(0xFF2563EB)),
        );
      case CanvasTool.chart:
        // Sculpted beveled base plate + 3 color-coded 3D column bars
        _draw3DExtrudedPoly(
          canvas,
          const [
            Offset(3.0, 17.0),
            Offset(18.8, 17.0),
            Offset(20.6, 19.6),
            Offset(4.8, 19.6),
          ],
          0.0,
          1.4,
          topLight: const Color(0xFFF1F5F9),
          topDark: const Color(0xFFCBD5E1),
          wallColor: const Color(0xFF64748B),
          stroke: stroke,
        );
        _draw3DBox(
          canvas,
          const Rect.fromLTRB(4.6, 11.4, 8.0, 17.4),
          1.5,
          1.4,
          topColor: const Color(0xFFBAE6FD),
          bottomColor: const Color(0xFF38BDF8),
          rightWallColor: const Color(0xFF0EA5E9),
          bottomWallColor: const Color(0xFF0369A1),
          stroke: stroke,
          radius: 0.7,
        );
        _draw3DBox(
          canvas,
          const Rect.fromLTRB(9.7, 5.0, 13.1, 17.4),
          1.5,
          1.4,
          topColor: const Color(0xFF93C5FD),
          bottomColor: const Color(0xFF2563EB),
          rightWallColor: const Color(0xFF1D4ED8),
          bottomWallColor: const Color(0xFF1E3A8A),
          stroke: stroke,
          radius: 0.7,
        );
        _draw3DBox(
          canvas,
          const Rect.fromLTRB(14.8, 8.4, 18.2, 17.4),
          1.5,
          1.4,
          topColor: const Color(0xFFFED7AA),
          bottomColor: const Color(0xFFFB923C),
          rightWallColor: const Color(0xFFEA580C),
          bottomWallColor: const Color(0xFF9A3412),
          stroke: stroke,
          radius: 0.7,
        );

      // --- Text & Notes ---
      case CanvasTool.text:
        _paint3DTextTile(canvas, stroke);
      case CanvasTool.stickyNote:
        _paint3DStickyNote(canvas, stroke, fineStroke);
      case CanvasTool.stickyStack:
        _draw3DBox(
          canvas,
          const Rect.fromLTRB(7.2, 3.6, 18.8, 14.0),
          1.4,
          1.6,
          topColor: const Color(0xFFD1FAE5),
          bottomColor: const Color(0xFF6EE7B7),
          rightWallColor: const Color(0xFF10B981),
          bottomWallColor: const Color(0xFF059669),
          stroke: stroke,
          radius: 1.5,
        );
        _draw3DBox(
          canvas,
          const Rect.fromLTRB(5.2, 5.6, 16.8, 16.0),
          1.6,
          1.8,
          topColor: const Color(0xFFFFE4E6),
          bottomColor: const Color(0xFFFDA4AF),
          rightWallColor: const Color(0xFFF43F5E),
          bottomWallColor: const Color(0xFFBE123C),
          stroke: stroke,
          radius: 1.5,
        );
        _draw3DBox(
          canvas,
          const Rect.fromLTRB(3.4, 7.6, 15.0, 18.2),
          1.8,
          2.0,
          topColor: const Color(0xFFFFF7B8),
          bottomColor: const Color(0xFFF6CF4F),
          rightWallColor: const Color(0xFFE0A722),
          bottomWallColor: const Color(0xFFC28714),
          stroke: stroke,
          radius: 1.5,
        );
        canvas.drawLine(
          const Offset(5.8, 11.4),
          const Offset(12.2, 11.4),
          fineStroke,
        );
        canvas.drawLine(
          const Offset(5.8, 14.2),
          const Offset(10.0, 14.2),
          fineStroke,
        );
      case CanvasTool.document:
        _paint3DDocumentSheet(canvas, stroke, fineStroke);
      case CanvasTool.colorSwatch:
        canvas.save();
        canvas.translate(8.4, 17.4);
        canvas.rotate(0.46);
        _draw3DBox(
          canvas,
          const Rect.fromLTRB(-2.2, -12.0, 3.4, 1.2),
          1.2,
          1.2,
          topColor: const Color(0xFFCCFBF1),
          bottomColor: const Color(0xFF2DD4BF),
          rightWallColor: const Color(0xFF0D9488),
          bottomWallColor: const Color(0xFF115E59),
          stroke: stroke,
          radius: 1.2,
        );
        canvas.restore();
        canvas.save();
        canvas.translate(8.4, 17.4);
        canvas.rotate(0.21);
        _draw3DBox(
          canvas,
          const Rect.fromLTRB(-2.2, -12.0, 3.4, 1.2),
          1.2,
          1.2,
          topColor: const Color(0xFFFEF08A),
          bottomColor: const Color(0xFFFACC15),
          rightWallColor: const Color(0xFFCA8A04),
          bottomWallColor: const Color(0xFF854D0E),
          stroke: stroke,
          radius: 1.2,
        );
        canvas.restore();
        _draw3DBox(
          canvas,
          const Rect.fromLTRB(5.6, 4.6, 11.4, 18.0),
          1.5,
          1.6,
          topColor: crispPaperTop,
          bottomColor: crispPaperBot,
          rightWallColor: neutralSide,
          bottomWallColor: neutralDeep,
          stroke: stroke,
          radius: 1.2,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTRB(6.8, 5.8, 10.2, 10.4),
            const Radius.circular(0.8),
          ),
          _grad(
            const Rect.fromLTRB(6.8, 5.8, 10.2, 10.4),
            const Color(0xFFF472B6),
            const Color(0xFFDB2777),
          ),
        );
        canvas.drawCircle(const Offset(8.5, 16.0), 0.9, _solid(neutralDeep));
      case CanvasTool.codeBlock:
        _draw3DBox(
          canvas,
          const Rect.fromLTRB(3.4, 4.8, 18.4, 17.4),
          2.2,
          2.4,
          topColor: const Color(0xFF334155),
          bottomColor: const Color(0xFF1E293B),
          rightWallColor: const Color(0xFF0F172A),
          bottomWallColor: const Color(0xFF020617),
          stroke: stroke,
          radius: 2.0,
        );
        canvas.drawLine(
          const Offset(3.6, 8.2),
          const Offset(18.2, 8.2),
          Paint()
            ..color = Colors.white.withValues(alpha: 0.14)
            ..strokeWidth = 0.7,
        );
        canvas.drawCircle(
          const Offset(5.8, 6.5),
          0.8,
          _solid(const Color(0xFFFB7185)),
        );
        canvas.drawCircle(
          const Offset(8.0, 6.5),
          0.8,
          _solid(const Color(0xFFFBBF24)),
        );
        canvas.drawCircle(
          const Offset(10.2, 6.5),
          0.8,
          _solid(const Color(0xFF34D399)),
        );
        final codeStroke = Paint()
          ..color = const Color(0xFF7DD3FC)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.25
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round;
        canvas.drawPath(
          Path()
            ..moveTo(8.5, 10.8)
            ..lineTo(6.3, 12.8)
            ..lineTo(8.5, 14.8),
          codeStroke,
        );
        canvas.drawPath(
          Path()
            ..moveTo(13.5, 10.8)
            ..lineTo(15.7, 12.8)
            ..lineTo(13.5, 14.8),
          codeStroke,
        );
        canvas.drawLine(
          const Offset(11.8, 10.2),
          const Offset(10.2, 15.2),
          Paint()
            ..color = const Color(0xFFFDE68A)
            ..strokeWidth = 1.15
            ..strokeCap = StrokeCap.round,
        );
      case CanvasTool.flipCard:
        _draw3DBox(
          canvas,
          const Rect.fromLTRB(6.8, 4.2, 18.8, 14.8),
          1.6,
          1.8,
          topColor: const Color(0xFFFCE7F3),
          bottomColor: const Color(0xFFF472B6),
          rightWallColor: const Color(0xFFDB2777),
          bottomWallColor: const Color(0xFF9D174D),
          stroke: stroke,
          radius: 1.8,
        );
        _draw3DBox(
          canvas,
          const Rect.fromLTRB(3.8, 7.2, 16.0, 17.6),
          2.0,
          2.2,
          topColor: crispPaperTop,
          bottomColor: crispPaperBot,
          rightWallColor: neutralSide,
          bottomWallColor: neutralDeep,
          stroke: stroke,
          radius: 1.8,
        );
        canvas.drawArc(
          const Rect.fromLTRB(7.0, 9.8, 13.0, 14.8),
          math.pi * 0.2,
          math.pi * 1.4,
          false,
          Paint()
            ..color = const Color(0xFFDB2777)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.25
            ..strokeCap = StrokeCap.round,
        );
        canvas.drawCircle(
          const Offset(12.2, 10.8),
          1.0,
          _solid(const Color(0xFFDB2777)),
        );

      // --- Structure & Layout Objects ---
      case CanvasTool.todoList:
        _draw3DBox(
          canvas,
          const Rect.fromLTRB(4.6, 4.2, 17.6, 18.0),
          2.2,
          2.4,
          topColor: crispPaperTop,
          bottomColor: const Color(0xFFEEF2F6),
          rightWallColor: neutralSide,
          bottomWallColor: neutralDeep,
          stroke: stroke,
          radius: 2.0,
        );
        // Check badge + emerald check
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTRB(6.6, 7.0, 9.6, 10.0),
            const Radius.circular(0.8),
          ),
          _solid(const Color(0xFF10B981)),
        );
        canvas.drawPath(
          Path()
            ..moveTo(7.2, 8.5)
            ..lineTo(8.0, 9.3)
            ..lineTo(9.1, 7.7),
          _rimStroke(0.95, alpha: 0.96),
        );
        canvas.drawLine(
          const Offset(11.1, 8.5),
          const Offset(15.5, 8.5),
          fineStroke,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTRB(6.6, 11.8, 9.6, 14.8),
            const Radius.circular(0.8),
          ),
          fineStroke,
        );
        canvas.drawLine(
          const Offset(11.1, 13.3),
          const Offset(15.5, 13.3),
          fineStroke,
        );
      case CanvasTool.tableGrid:
        _draw3DBox(
          canvas,
          const Rect.fromLTRB(3.6, 4.8, 18.4, 17.4),
          2.2,
          2.4,
          topColor: crispPaperTop,
          bottomColor: const Color(0xFFEAF0F7),
          rightWallColor: neutralSide,
          bottomWallColor: neutralDeep,
          stroke: stroke,
          radius: 1.8,
        );
        final headerRect = const Rect.fromLTRB(3.6, 4.8, 18.4, 8.4);
        canvas.drawRRect(
          RRect.fromRectAndCorners(
            headerRect,
            topLeft: const Radius.circular(1.8),
            topRight: const Radius.circular(1.8),
          ),
          _grad(headerRect, const Color(0xFF3B82F6), const Color(0xFF1D4ED8)),
        );
        canvas.drawRect(
          const Rect.fromLTRB(3.6, 12.6, 18.4, 15.0),
          _solid(const Color(0xFFE2E8F0).withValues(alpha: 0.55)),
        );
        canvas.drawLine(
          const Offset(3.6, 12.6),
          const Offset(18.4, 12.6),
          fineStroke,
        );
        canvas.drawLine(
          const Offset(8.6, 8.4),
          const Offset(8.6, 17.4),
          fineStroke,
        );
        canvas.drawLine(
          const Offset(13.4, 8.4),
          const Offset(13.4, 17.4),
          fineStroke,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTRB(3.6, 4.8, 18.4, 17.4),
            const Radius.circular(1.8),
          ),
          stroke,
        );
      case CanvasTool.columnContainer:
        _draw3DBox(
          canvas,
          const Rect.fromLTRB(3.6, 4.8, 18.4, 17.2),
          2.2,
          2.4,
          topColor: const Color(0xFFF8FAFC),
          bottomColor: const Color(0xFFE2E8F0),
          rightWallColor: neutralSide,
          bottomWallColor: neutralDeep,
          stroke: stroke,
          radius: 1.8,
        );
        final colColors = const [
          Color(0xFF3B82F6),
          Color(0xFF10B981),
          Color(0xFFF59E0B),
        ];
        for (var i = 0; i < 3; i++) {
          final x = 4.6 + i * 4.5;
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(x, 6.4, 3.6, 1.6),
              const Radius.circular(0.6),
            ),
            _solid(colColors[i]),
          );
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(x, 9.0, 3.6, 6.4),
              const Radius.circular(0.8),
            ),
            _solid(Colors.white.withValues(alpha: 0.92)),
          );
        }
      case CanvasTool.moodboard:
        _draw3DBox(
          canvas,
          const Rect.fromLTRB(3.6, 4.4, 10.2, 17.6),
          1.6,
          1.8,
          topColor: const Color(0xFFFED7AA),
          bottomColor: const Color(0xFFFB923C),
          rightWallColor: const Color(0xFFEA580C),
          bottomWallColor: const Color(0xFF9A3412),
          stroke: stroke,
          radius: 1.5,
        );
        _draw3DBox(
          canvas,
          const Rect.fromLTRB(12.0, 4.4, 18.6, 10.2),
          1.6,
          1.8,
          topColor: const Color(0xFFBAE6FD),
          bottomColor: const Color(0xFF38BDF8),
          rightWallColor: const Color(0xFF0284C7),
          bottomWallColor: const Color(0xFF0369A1),
          stroke: stroke,
          radius: 1.5,
        );
        _draw3DBox(
          canvas,
          const Rect.fromLTRB(12.0, 11.8, 18.6, 17.6),
          1.6,
          1.8,
          topColor: const Color(0xFFFEF3C7),
          bottomColor: const Color(0xFFFBBF24),
          rightWallColor: const Color(0xFFD97706),
          bottomWallColor: const Color(0xFF92400E),
          stroke: stroke,
          radius: 1.5,
        );
      case CanvasTool.nestedBoard:
        _draw3DBox(
          canvas,
          const Rect.fromLTRB(3.6, 4.6, 18.4, 17.4),
          2.2,
          2.4,
          topColor: const Color(0xFFEEF2FF),
          bottomColor: const Color(0xFFD8E0FC),
          rightWallColor: const Color(0xFF818CF8),
          bottomWallColor: const Color(0xFF4F46E5),
          stroke: stroke,
          radius: 2.0,
        );
        canvas.drawLine(
          const Offset(3.6, 8.4),
          const Offset(18.4, 8.4),
          fineStroke,
        );
        _draw3DBox(
          canvas,
          const Rect.fromLTRB(5.6, 10.2, 12.2, 15.2),
          1.2,
          1.2,
          topColor: crispPaperTop,
          bottomColor: crispPaperBot,
          rightWallColor: neutralSide,
          bottomWallColor: neutralDeep,
          stroke: stroke,
          radius: 1.0,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTRB(13.8, 10.2, 16.6, 15.2),
            const Radius.circular(0.8),
          ),
          _solid(const Color(0xFF6366F1)),
        );
      case CanvasTool.component:
        for (final pt in const [
          Offset(11.4, 5.6),
          Offset(17.0, 11.0),
          Offset(11.4, 16.4),
          Offset(5.8, 11.0),
        ]) {
          _draw3DExtrudedPoly(
            canvas,
            [
              Offset(pt.dx, pt.dy - 2.7),
              Offset(pt.dx + 2.7, pt.dy),
              Offset(pt.dx, pt.dy + 2.7),
              Offset(pt.dx - 2.7, pt.dy),
            ],
            1.0,
            1.6,
            topLight: const Color(0xFFE9D5FF),
            topDark: const Color(0xFFA855F7),
            wallColor: const Color(0xFF6B21A8),
            stroke: stroke,
          );
        }
        canvas.drawCircle(
          const Offset(11.4, 11.0),
          1.6,
          _solid(const Color(0xFF7E22CE)),
        );
      case CanvasTool.actionButton:
        _draw3DBox(
          canvas,
          const Rect.fromLTRB(3.4, 6.4, 18.4, 14.8),
          1.8,
          3.4,
          topColor: const Color(0xFF60A5FA),
          bottomColor: const Color(0xFF2563EB),
          rightWallColor: const Color(0xFF1D4ED8),
          bottomWallColor: const Color(0xFF1E3A8A),
          stroke: stroke,
          radius: 3.2,
        );
        canvas.drawCircle(
          const Offset(8.0, 10.6),
          2.0,
          _solid(Colors.white.withValues(alpha: 0.94)),
        );
        canvas.drawLine(
          const Offset(11.4, 10.6),
          const Offset(15.6, 10.6),
          _rimStroke(1.3, alpha: 0.92),
        );
      case CanvasTool.matrix2x2:
        _draw3DBox(
          canvas,
          const Rect.fromLTRB(4.0, 4.4, 18.0, 17.6),
          2.2,
          2.4,
          topColor: crispPaperTop,
          bottomColor: crispPaperBot,
          rightWallColor: neutralSide,
          bottomWallColor: neutralDeep,
          stroke: stroke,
          radius: 1.8,
        );
        canvas.drawRect(
          const Rect.fromLTRB(4.2, 4.6, 11.0, 11.0),
          _solid(const Color(0xFFDBEAFE)),
        );
        canvas.drawRect(
          const Rect.fromLTRB(11.0, 11.0, 17.8, 17.4),
          _solid(const Color(0xFFFEF3C7)),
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
        canvas.drawCircle(
          const Offset(7.5, 7.6),
          1.4,
          _solid(const Color(0xFF2563EB)),
        );
        canvas.drawCircle(
          const Offset(14.5, 14.4),
          1.4,
          _solid(const Color(0xFFF59E0B)),
        );
      case CanvasTool.timeline:
        _draw3DBox(
          canvas,
          const Rect.fromLTRB(3.0, 11.0, 19.2, 13.8),
          1.4,
          1.8,
          topColor: const Color(0xFFE2E8F0),
          bottomColor: const Color(0xFF94A3B8),
          rightWallColor: const Color(0xFF64748B),
          bottomWallColor: const Color(0xFF475569),
          stroke: stroke,
          radius: 1.1,
        );
        _draw3DBox(
          canvas,
          const Rect.fromLTRB(4.8, 5.0, 9.2, 9.2),
          1.2,
          1.4,
          topColor: const Color(0xFFBAE6FD),
          bottomColor: const Color(0xFF0EA5E9),
          rightWallColor: const Color(0xFF0284C7),
          bottomWallColor: const Color(0xFF0369A1),
          stroke: stroke,
          radius: 1.0,
        );
        _draw3DBox(
          canvas,
          const Rect.fromLTRB(10.0, 15.0, 14.4, 19.0),
          1.2,
          1.4,
          topColor: const Color(0xFFA7F3D0),
          bottomColor: const Color(0xFF10B981),
          rightWallColor: const Color(0xFF059669),
          bottomWallColor: const Color(0xFF065F46),
          stroke: stroke,
          radius: 1.0,
        );
        _draw3DBox(
          canvas,
          const Rect.fromLTRB(14.4, 5.0, 18.8, 9.2),
          1.2,
          1.4,
          topColor: const Color(0xFFFED7AA),
          bottomColor: const Color(0xFFFB923C),
          rightWallColor: const Color(0xFFEA580C),
          bottomWallColor: const Color(0xFF9A3412),
          stroke: stroke,
          radius: 1.0,
        );

      // --- Media, 3D & Cards ---
      case CanvasTool.image:
        _draw3DBox(
          canvas,
          const Rect.fromLTRB(3.6, 4.6, 18.2, 17.4),
          2.2,
          2.4,
          topColor: crispPaperTop,
          bottomColor: crispPaperBot,
          rightWallColor: neutralSide,
          bottomWallColor: neutralDeep,
          stroke: stroke,
          radius: 1.8,
        );
        final innerPic = const Rect.fromLTRB(4.8, 5.8, 17.0, 16.0);
        canvas.save();
        canvas.clipRRect(
          RRect.fromRectAndRadius(innerPic, const Radius.circular(1.1)),
        );
        canvas.drawRect(
          innerPic,
          _grad(innerPic, const Color(0xFFBAE6FD), const Color(0xFFE0F2FE)),
        );
        canvas.drawCircle(
          const Offset(8.2, 8.6),
          1.6,
          _solid(const Color(0xFFFBBF24)),
        );
        final hillsBack = Path()
          ..moveTo(4.0, 16.4)
          ..lineTo(9.2, 11.0)
          ..lineTo(13.2, 14.4)
          ..lineTo(17.6, 10.6)
          ..lineTo(17.6, 16.4)
          ..close();
        canvas.drawPath(hillsBack, _solid(const Color(0xFF0EA5E9)));
        final hillsFront = Path()
          ..moveTo(4.0, 16.4)
          ..lineTo(8.4, 12.6)
          ..lineTo(12.2, 15.0)
          ..lineTo(15.6, 12.2)
          ..lineTo(17.6, 16.4)
          ..close();
        canvas.drawPath(hillsFront, _solid(const Color(0xFF0D9488)));
        canvas.restore();
      case CanvasTool.fileCard:
        _draw3DExtrudedPoly(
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
          topLight: const Color(0xFFF0F9FF),
          topDark: const Color(0xFFBAE6FD),
          wallColor: const Color(0xFF0284C7),
          stroke: stroke,
        );
        final flap = Path()
          ..moveTo(13.2, 3.8)
          ..lineTo(13.2, 7.4)
          ..lineTo(16.8, 7.4)
          ..close();
        canvas.drawPath(flap, _solid(const Color(0xFF38BDF8)));
        canvas.drawPath(flap, stroke);
        canvas.drawLine(
          const Offset(7.4, 11.2),
          const Offset(14.4, 11.2),
          fineStroke,
        );
        canvas.drawLine(
          const Offset(7.4, 14.4),
          const Offset(12.8, 14.4),
          fineStroke,
        );
      case CanvasTool.model3d:
        _paint3DIsometricCube(canvas, stroke);
      case CanvasTool.linkCard:
        canvas.save();
        canvas.translate(11.6, 11.6);
        canvas.rotate(-math.pi / 4);
        _draw3DBox(
          canvas,
          const Rect.fromLTRB(-7.4, -3.2, 1.4, 2.8),
          1.2,
          1.8,
          topColor: const Color(0xFFE2E8F0),
          bottomColor: const Color(0xFF94A3B8),
          rightWallColor: const Color(0xFF64748B),
          bottomWallColor: const Color(0xFF334155),
          stroke: stroke,
          radius: 2.8,
        );
        _draw3DBox(
          canvas,
          const Rect.fromLTRB(-1.2, -2.6, 7.4, 3.4),
          1.2,
          1.8,
          topColor: const Color(0xFF93C5FD),
          bottomColor: const Color(0xFF2563EB),
          rightWallColor: const Color(0xFF1D4ED8),
          bottomWallColor: const Color(0xFF1E3A8A),
          stroke: stroke,
          radius: 2.8,
        );
        canvas.drawCircle(Offset.zero, 1.4, _solid(Colors.white));
        canvas.restore();
      case CanvasTool.videoCard:
        _draw3DBox(
          canvas,
          const Rect.fromLTRB(3.4, 5.2, 18.4, 16.8),
          2.2,
          2.4,
          topColor: const Color(0xFF334155),
          bottomColor: const Color(0xFF0F172A),
          rightWallColor: const Color(0xFF0F172A),
          bottomWallColor: const Color(0xFF020617),
          stroke: stroke,
          radius: 2.0,
        );
        canvas.drawPath(
          Path()
            ..moveTo(9.2, 8.0)
            ..lineTo(14.8, 11.0)
            ..lineTo(9.2, 14.0)
            ..close(),
          _grad(
            const Rect.fromLTRB(9.2, 8.0, 14.8, 14.0),
            const Color(0xFFFB7185),
            const Color(0xFFE11D48),
          ),
        );
      case CanvasTool.audioCard:
        _draw3DBox(
          canvas,
          const Rect.fromLTRB(3.4, 6.0, 18.4, 16.0),
          2.0,
          2.4,
          topColor: const Color(0xFF1E293B),
          bottomColor: const Color(0xFF0F172A),
          rightWallColor: const Color(0xFF0B1120),
          bottomWallColor: const Color(0xFF020617),
          stroke: stroke,
          radius: 3.0,
        );
        for (final bar in const [
          (6.8, 9.4, 12.6, Color(0xFF7DD3FC)),
          (9.6, 7.6, 14.4, Color(0xFF38BDF8)),
          (12.4, 8.6, 13.4, Color(0xFF34D399)),
          (15.2, 9.8, 12.2, Color(0xFF7DD3FC)),
        ]) {
          canvas.drawLine(
            Offset(bar.$1, bar.$2),
            Offset(bar.$1, bar.$3),
            Paint()
              ..color = bar.$4
              ..strokeWidth = 1.65
              ..strokeCap = StrokeCap.round,
          );
        }
      case CanvasTool.mapCard:
        _paint3DFoldedMap(canvas, stroke, fineStroke);
      case CanvasTool.embed:
        _draw3DBox(
          canvas,
          const Rect.fromLTRB(3.6, 4.8, 18.4, 17.2),
          2.2,
          2.4,
          topColor: crispPaperTop,
          bottomColor: crispPaperBot,
          rightWallColor: neutralSide,
          bottomWallColor: neutralDeep,
          stroke: stroke,
          radius: 1.8,
        );
        canvas.drawLine(
          const Offset(3.6, 8.4),
          const Offset(18.4, 8.4),
          fineStroke,
        );
        canvas.drawCircle(
          const Offset(6.0, 6.6),
          0.85,
          _solid(const Color(0xFFEF4444)),
        );
        canvas.drawCircle(
          const Offset(8.2, 6.6),
          0.85,
          _solid(const Color(0xFFF59E0B)),
        );
        canvas.drawCircle(
          const Offset(10.4, 6.6),
          0.85,
          _solid(const Color(0xFF10B981)),
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTRB(6.0, 10.2, 16.0, 15.2),
            const Radius.circular(1.0),
          ),
          _solid(const Color(0xFFDBEAFE)),
        );

      // --- Feedback & Interactive Widgets ---
      case CanvasTool.comment:
        _draw3DExtrudedPoly(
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
          topLight: const Color(0xFFFFF7ED),
          topDark: const Color(0xFFFED7AA),
          wallColor: const Color(0xFFEA580C),
          stroke: stroke,
        );
        canvas.drawLine(
          const Offset(7.0, 8.4),
          const Offset(14.6, 8.4),
          fineStroke,
        );
        canvas.drawLine(
          const Offset(7.0, 11.4),
          const Offset(12.2, 11.4),
          fineStroke,
        );
      case CanvasTool.poll:
        _draw3DBox(
          canvas,
          const Rect.fromLTRB(4.0, 4.6, 18.0, 17.4),
          2.2,
          2.4,
          topColor: crispPaperTop,
          bottomColor: crispPaperBot,
          rightWallColor: neutralSide,
          bottomWallColor: neutralDeep,
          stroke: stroke,
          radius: 1.8,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTRB(6.2, 7.0, 15.2, 9.1),
            const Radius.circular(0.8),
          ),
          _solid(const Color(0xFF2563EB)),
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTRB(6.2, 10.4, 11.2, 12.5),
            const Radius.circular(0.8),
          ),
          _solid(const Color(0xFF10B981)),
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTRB(6.2, 13.8, 13.2, 15.9),
            const Radius.circular(0.8),
          ),
          _solid(const Color(0xFFF59E0B)),
        );
      case CanvasTool.alignmentScale:
        _draw3DBox(
          canvas,
          const Rect.fromLTRB(3.2, 10.2, 18.8, 13.4),
          1.4,
          1.8,
          topColor: const Color(0xFFE2E8F0),
          bottomColor: const Color(0xFF94A3B8),
          rightWallColor: const Color(0xFF64748B),
          bottomWallColor: const Color(0xFF334155),
          stroke: stroke,
          radius: 1.6,
        );
        _draw3DCylinder(
          canvas,
          const Offset(11.4, 10.8),
          3.0,
          2.4,
          2.2,
          topLight: const Color(0xFF93C5FD),
          topDark: const Color(0xFF2563EB),
          wallLight: const Color(0xFF1D4ED8),
          wallDark: const Color(0xFF1E3A8A),
          stroke: stroke,
        );
      case CanvasTool.spinnerWheel:
        _draw3DCylinder(
          canvas,
          const Offset(12.0, 10.4),
          7.6,
          5.4,
          3.6,
          topLight: const Color(0xFFFFF7ED),
          topDark: const Color(0xFFFED7AA),
          wallLight: const Color(0xFFEA580C),
          wallDark: const Color(0xFF9A3412),
          stroke: stroke,
        );
        final ovalRect = const Rect.fromLTRB(4.6, 5.1, 19.4, 15.7);
        for (final seg in const [
          (-math.pi / 2, math.pi / 2, Color(0xFF2563EB)),
          (0.0, math.pi / 2, Color(0xFF10B981)),
          (math.pi / 2, math.pi / 2, Color(0xFFF59E0B)),
          (math.pi, math.pi / 2, Color(0xFFEF4444)),
        ]) {
          final wedge = Path()
            ..moveTo(12.0, 10.4)
            ..arcTo(ovalRect, seg.$1, seg.$2, false)
            ..close();
          canvas.drawPath(wedge, _solid(seg.$3));
        }
        canvas.drawOval(ovalRect, stroke);
        canvas.drawCircle(const Offset(12.0, 10.4), 1.8, _solid(Colors.white));
        canvas.drawCircle(const Offset(12.0, 10.4), 1.8, stroke);

      // --- Sketch & Paper Pads + Zoom Loupe ---
      case CanvasTool.sketchCard:
        _draw3DBox(
          canvas,
          const Rect.fromLTRB(4.2, 4.4, 17.8, 18.0),
          2.2,
          2.4,
          topColor: const Color(0xFFFFFBEB),
          bottomColor: const Color(0xFFFEF3C7),
          rightWallColor: const Color(0xFFD6CEB5),
          bottomWallColor: const Color(0xFFA89F84),
          stroke: stroke,
          radius: 1.8,
        );
        for (final x in [7.4, 11.0, 14.6]) {
          canvas.drawLine(
            Offset(x, 2.8),
            Offset(x, 5.6),
            Paint()
              ..color = const Color(0xFF64748B)
              ..strokeWidth = 1.3
              ..strokeCap = StrokeCap.round,
          );
        }
        canvas.drawPath(
          Path()
            ..moveTo(6.8, 14.2)
            ..quadraticBezierTo(9.2, 9.0, 11.2, 11.8)
            ..quadraticBezierTo(13.2, 14.4, 15.2, 9.4),
          Paint()
            ..color = const Color(0xFF2563EB)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.35
            ..strokeCap = StrokeCap.round,
        );
      case CanvasTool.drawingPaper:
        _paint3DOpenBook(canvas, stroke, fineStroke);
      case CanvasTool.zoom:
        _draw3DBarLine(
          canvas,
          const Offset(14.0, 13.4),
          const Offset(19.2, 18.6),
          barLight: const Color(0xFF94A3B8),
          barDark: const Color(0xFF334155),
          wallColor: const Color(0xFF0F172A),
          capColor: const Color(0xFF1E293B),
          stroke: stroke,
        );
        _draw3DCylinder(
          canvas,
          const Offset(10.2, 9.6),
          5.8,
          5.0,
          2.2,
          topLight: const Color(0xFFE0F2FE),
          topDark: const Color(0xFF7DD3FC),
          wallLight: const Color(0xFF94A3B8),
          wallDark: const Color(0xFF475569),
          stroke: stroke,
        );
        canvas.drawArc(
          const Rect.fromLTRB(6.2, 6.2, 12.6, 11.6),
          math.pi * 0.95,
          math.pi * 0.55,
          false,
          _rimStroke(1.1, alpha: 0.85),
        );
    }

    canvas.restore();
  }

  // --- Shared Sculpted 3D Geometry Helpers ---

  void _drawKnobHandle(
    Canvas canvas,
    Offset center,
    double radius,
    Color color,
    Paint stroke,
  ) {
    canvas.drawCircle(center, radius, _solid(Colors.white));
    canvas.drawCircle(center, radius * 0.62, _solid(color));
    canvas.drawCircle(center, radius, stroke);
  }

  void _draw3DBox(
    Canvas canvas,
    Rect rect,
    double dx,
    double dy, {
    required Color topColor,
    required Color bottomColor,
    required Color rightWallColor,
    required Color bottomWallColor,
    required Paint stroke,
    double radius = 1.6,
  }) {
    final backRect = rect.shift(Offset(dx, dy));
    final backRR = RRect.fromRectAndRadius(backRect, Radius.circular(radius));
    final frontRR = RRect.fromRectAndRadius(rect, Radius.circular(radius));

    final bottomPoly = Path()
      ..moveTo(rect.left + radius, rect.bottom)
      ..lineTo(rect.right - radius, rect.bottom)
      ..lineTo(backRect.right - radius, backRect.bottom)
      ..lineTo(backRect.left + radius, backRect.bottom)
      ..close();
    canvas.drawPath(bottomPoly, _solid(bottomWallColor));

    final rightPoly = Path()
      ..moveTo(rect.right, rect.top + radius)
      ..lineTo(backRect.right, backRect.top + radius)
      ..lineTo(backRect.right, backRect.bottom - radius)
      ..lineTo(rect.right, rect.bottom - radius)
      ..close();
    canvas.drawPath(rightPoly, _solid(rightWallColor));

    canvas.drawRRect(backRR, _solid(bottomWallColor));
    canvas.drawRRect(backRR, stroke);
    canvas.drawRRect(frontRR, _grad(rect, topColor, bottomColor));
    canvas.drawRRect(frontRR, stroke);

    // Top-left specular highlight ridge
    canvas.drawLine(
      Offset(rect.left + radius, rect.top + 0.55),
      Offset(rect.right - radius, rect.top + 0.55),
      _rimStroke(0.65, alpha: 0.65),
    );
  }

  void _draw3DCylinder(
    Canvas canvas,
    Offset topCenter,
    double rx,
    double ry,
    double depth, {
    required Color topLight,
    required Color topDark,
    required Color wallLight,
    required Color wallDark,
    required Paint stroke,
  }) {
    final topRect = Rect.fromCenter(
      center: topCenter,
      width: rx * 2,
      height: ry * 2,
    );
    final wallRect = Rect.fromLTRB(
      topCenter.dx - rx,
      topCenter.dy,
      topCenter.dx + rx,
      topCenter.dy + depth + ry,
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
    canvas.drawPath(
      wall,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [wallDark, wallLight, _darken(wallDark, 0.25)],
          stops: const [0.0, 0.35, 1.0],
        ).createShader(wallRect),
    );
    canvas.drawPath(wall, stroke);
    canvas.drawOval(topRect, _grad(topRect, topLight, topDark));
    canvas.drawOval(topRect, stroke);
  }

  void _draw3DExtrudedPoly(
    Canvas canvas,
    List<Offset> pts,
    double dx,
    double dy, {
    required Color topLight,
    required Color topDark,
    required Color wallColor,
    required Paint stroke,
  }) {
    final backPts = [for (final p in pts) p + Offset(dx, dy)];
    final backPath = Path()..addPolygon(backPts, true);
    canvas.drawPath(backPath, _solid(_darken(wallColor, 0.14)));
    canvas.drawPath(backPath, stroke);

    for (var i = 0; i < pts.length; i++) {
      final next = (i + 1) % pts.length;
      final side = Path()
        ..moveTo(pts[i].dx, pts[i].dy)
        ..lineTo(pts[next].dx, pts[next].dy)
        ..lineTo(backPts[next].dx, backPts[next].dy)
        ..lineTo(backPts[i].dx, backPts[i].dy)
        ..close();
      canvas.drawPath(side, _solid(wallColor));
    }

    final frontPath = Path()..addPolygon(pts, true);
    canvas.drawPath(frontPath, _grad(frontPath.getBounds(), topLight, topDark));
    canvas.drawPath(frontPath, stroke);
  }

  void _draw3DBarLine(
    Canvas canvas,
    Offset start,
    Offset end, {
    required Color barLight,
    required Color barDark,
    required Color wallColor,
    required Color capColor,
    required Paint stroke,
  }) {
    final dir = end - start;
    final len = math.max(1.0, dir.distance);
    final perp = Offset(-dir.dy / len, dir.dx / len) * 1.45;
    final quad = [start + perp, end + perp, end - perp, start - perp];
    _draw3DExtrudedPoly(
      canvas,
      quad,
      1.0,
      2.2,
      topLight: barLight,
      topDark: barDark,
      wallColor: wallColor,
      stroke: stroke,
    );
    _drawKnobHandle(canvas, start, 1.9, capColor, stroke);
    _drawKnobHandle(canvas, end, 1.9, capColor, stroke);
  }

  // --- Specific Sculpted 3D Canvas Object Painters ---

  void _paint3DFrame(Canvas canvas, Paint stroke, Paint fineStroke) {
    _draw3DBox(
      canvas,
      const Rect.fromLTRB(4.8, 5.0, 16.8, 16.6),
      2.4,
      2.6,
      topColor: const Color(0xFFFFFFFF),
      bottomColor: const Color(0xFFE7EEF9),
      rightWallColor: const Color(0xFFA8BCD8),
      bottomWallColor: const Color(0xFF6B85AC),
      stroke: stroke,
      radius: 1.4,
    );
    // Subtle artboard top bar & blueprint guides
    canvas.drawRect(
      const Rect.fromLTRB(5.4, 5.6, 16.2, 7.6),
      _solid(const Color(0xFF3B82F6).withValues(alpha: 0.16)),
    );
    for (final seg in const [
      (Offset(4.8, 2.7), Offset(4.8, 5.0)),
      (Offset(16.8, 2.7), Offset(16.8, 5.0)),
      (Offset(2.5, 5.0), Offset(4.8, 5.0)),
      (Offset(2.5, 16.6), Offset(4.8, 16.6)),
    ]) {
      canvas.drawLine(seg.$1, seg.$2, stroke);
    }
    canvas.drawRect(const Rect.fromLTRB(7.0, 8.6, 14.6, 14.4), fineStroke);
    canvas.drawCircle(
      const Offset(8.5, 10.1),
      1.05,
      _solid(const Color(0xFF2563EB)),
    );
  }

  void _paint3DArrow(Canvas canvas, Paint stroke) {
    _draw3DBarLine(
      canvas,
      const Offset(4.0, 17.8),
      const Offset(13.8, 8.0),
      barLight: const Color(0xFF93C5FD),
      barDark: const Color(0xFF2563EB),
      wallColor: const Color(0xFF1E3A8A),
      capColor: const Color(0xFF1D4ED8),
      stroke: stroke,
    );
    _draw3DExtrudedPoly(
      canvas,
      const [Offset(19.4, 3.6), Offset(11.0, 5.6), Offset(17.2, 11.8)],
      1.2,
      2.2,
      topLight: const Color(0xFF60A5FA),
      topDark: const Color(0xFF1D4ED8),
      wallColor: const Color(0xFF1E3A8A),
      stroke: stroke,
    );
    // Crisp specular edge along dart tip
    canvas.drawLine(
      const Offset(12.2, 6.0),
      const Offset(18.6, 4.3),
      _rimStroke(0.75, alpha: 0.78),
    );
  }

  void _paint3DElbowConnector(Canvas canvas, Paint stroke) {
    final shadowPipe = Path()
      ..moveTo(5.6, 8.0)
      ..lineTo(12.2, 8.0)
      ..lineTo(12.2, 18.0)
      ..lineTo(18.0, 18.0);
    canvas.drawPath(
      shadowPipe,
      Paint()
        ..color = const Color(0xFF0F766E).withValues(alpha: 0.45)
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
    canvas.drawPath(
      pipe,
      Paint()
        ..color = const Color(0xFF14B8A6)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.9
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    _draw3DCylinder(
      canvas,
      const Offset(4.6, 6.0),
      2.2,
      1.5,
      1.8,
      topLight: const Color(0xFF99F6E4),
      topDark: const Color(0xFF14B8A6),
      wallLight: const Color(0xFF0D9488),
      wallDark: const Color(0xFF115E59),
      stroke: stroke,
    );
    _draw3DExtrudedPoly(
      canvas,
      const [Offset(19.8, 16.4), Offset(15.8, 13.8), Offset(15.8, 19.0)],
      0.8,
      1.6,
      topLight: const Color(0xFF5EEAD4),
      topDark: const Color(0xFF0D9488),
      wallColor: const Color(0xFF115E59),
      stroke: stroke,
    );
  }

  void _paint3DTextTile(Canvas canvas, Paint stroke) {
    _draw3DBox(
      canvas,
      const Rect.fromLTRB(4.0, 4.2, 17.8, 17.4),
      2.2,
      2.4,
      topColor: const Color(0xFFFFFEFA),
      bottomColor: const Color(0xFFEBEEF5),
      rightWallColor: const Color(0xFFCBD5E1),
      bottomWallColor: const Color(0xFF94A3B8),
      stroke: stroke,
      radius: 2.4,
    );
    // Crisp editorial 'A' with subtle offset depth shadow
    final shadowA = Path()
      ..moveTo(8.1, 15.1)
      ..lineTo(11.2, 7.2)
      ..lineTo(14.3, 15.1)
      ..moveTo(9.1, 12.7)
      ..lineTo(13.3, 12.7);
    canvas.drawPath(
      shadowA,
      Paint()
        ..color = const Color(0xFF94A3B8).withValues(alpha: 0.45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.65
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    final letterA = Path()
      ..moveTo(7.8, 14.7)
      ..lineTo(10.9, 6.8)
      ..lineTo(14.0, 14.7)
      ..moveTo(8.8, 12.3)
      ..lineTo(13.0, 12.3);
    canvas.drawPath(
      letterA,
      Paint()
        ..color = const Color(0xFF1E293B)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.55
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    _drawKnobHandle(
      canvas,
      const Offset(10.9, 6.6),
      1.15,
      const Color(0xFF2563EB),
      stroke,
    );
  }

  void _paint3DStickyNote(Canvas canvas, Paint stroke, Paint fineStroke) {
    _draw3DExtrudedPoly(
      canvas,
      const [
        Offset(3.8, 4.2),
        Offset(18.0, 4.2),
        Offset(18.0, 13.6),
        Offset(13.4, 18.2),
        Offset(3.8, 18.2),
      ],
      1.8,
      2.2,
      topLight: const Color(0xFFFFF8B8),
      topDark: const Color(0xFFF6CE4A),
      wallColor: const Color(0xFFD59B1B),
      stroke: stroke,
    );
    // Warm top adhesive strip sheen
    canvas.drawRect(
      const Rect.fromLTRB(4.0, 4.4, 17.8, 6.6),
      _solid(const Color(0xFFFDE047).withValues(alpha: 0.48)),
    );
    // Lifted dog-ear curl with brighter underside gradient
    final curl = Path()
      ..moveTo(13.4, 18.2)
      ..lineTo(13.4, 13.6)
      ..lineTo(18.0, 13.6)
      ..close();
    canvas.drawPath(
      curl,
      _grad(
        const Rect.fromLTRB(13.4, 13.6, 18.0, 18.2),
        const Color(0xFFFFFCE0),
        const Color(0xFFE0B02E),
      ),
    );
    canvas.drawPath(curl, stroke);
    canvas.drawLine(
      const Offset(6.4, 8.8),
      const Offset(14.8, 8.8),
      fineStroke,
    );
    canvas.drawLine(
      const Offset(6.4, 11.8),
      const Offset(12.2, 11.8),
      fineStroke,
    );
  }

  void _paint3DDocumentSheet(Canvas canvas, Paint stroke, Paint fineStroke) {
    _draw3DBox(
      canvas,
      const Rect.fromLTRB(4.8, 3.8, 17.0, 18.0),
      2.2,
      2.4,
      topColor: const Color(0xFFFFFFFF),
      bottomColor: const Color(0xFFEDF2F8),
      rightWallColor: const Color(0xFFCBD5E1),
      bottomWallColor: const Color(0xFF94A3B8),
      stroke: stroke,
      radius: 1.8,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTRB(7.0, 6.2, 12.6, 8.2),
        const Radius.circular(0.7),
      ),
      _solid(const Color(0xFF3B82F6)),
    );
    canvas.drawLine(
      const Offset(7.0, 10.6),
      const Offset(14.6, 10.6),
      fineStroke,
    );
    canvas.drawLine(
      const Offset(7.0, 13.0),
      const Offset(14.6, 13.0),
      fineStroke,
    );
    canvas.drawLine(
      const Offset(7.0, 15.4),
      const Offset(12.0, 15.4),
      fineStroke,
    );
  }

  void _paint3DIsometricCube(Canvas canvas, Paint stroke) {
    final top = Path()
      ..moveTo(12.0, 3.4)
      ..lineTo(19.4, 7.6)
      ..lineTo(12.0, 11.6)
      ..lineTo(4.6, 7.6)
      ..close();
    final left = Path()
      ..moveTo(4.6, 7.6)
      ..lineTo(12.0, 11.6)
      ..lineTo(12.0, 20.0)
      ..lineTo(4.6, 15.8)
      ..close();
    final right = Path()
      ..moveTo(19.4, 7.6)
      ..lineTo(12.0, 11.6)
      ..lineTo(12.0, 20.0)
      ..lineTo(19.4, 15.8)
      ..close();
    canvas.drawPath(
      top,
      _grad(top.getBounds(), const Color(0xFFE0E7FF), const Color(0xFFA5B4FC)),
    );
    canvas.drawPath(
      left,
      _grad(left.getBounds(), const Color(0xFF818CF8), const Color(0xFF4F46E5)),
    );
    canvas.drawPath(
      right,
      _grad(
        right.getBounds(),
        const Color(0xFF4338CA),
        const Color(0xFF312E81),
      ),
    );
    canvas.drawPath(top, stroke);
    canvas.drawPath(left, stroke);
    canvas.drawPath(right, stroke);
    canvas.drawLine(
      const Offset(4.8, 7.7),
      const Offset(12.0, 11.6),
      _rimStroke(0.75, alpha: 0.72),
    );
  }

  void _paint3DFoldedMap(Canvas canvas, Paint stroke, Paint fineStroke) {
    const p1 = [
      Offset(3.2, 6.2),
      Offset(8.8, 4.4),
      Offset(8.8, 16.8),
      Offset(3.2, 18.6),
    ];
    const p2 = [
      Offset(8.8, 4.4),
      Offset(14.6, 6.6),
      Offset(14.6, 19.0),
      Offset(8.8, 16.8),
    ];
    const p3 = [
      Offset(14.6, 6.6),
      Offset(19.8, 4.8),
      Offset(19.8, 17.2),
      Offset(14.6, 19.0),
    ];
    _draw3DExtrudedPoly(
      canvas,
      p1,
      0.8,
      1.4,
      topLight: const Color(0xFFD1FAE5),
      topDark: const Color(0xFF6EE7B7),
      wallColor: const Color(0xFF059669),
      stroke: stroke,
    );
    _draw3DExtrudedPoly(
      canvas,
      p2,
      0.8,
      1.4,
      topLight: const Color(0xFFECFDF5),
      topDark: const Color(0xFFA7F3D0),
      wallColor: const Color(0xFF047857),
      stroke: fineStroke,
    );
    _draw3DExtrudedPoly(
      canvas,
      p3,
      0.8,
      1.4,
      topLight: const Color(0xFFDBEAFE),
      topDark: const Color(0xFF93C5FD),
      wallColor: const Color(0xFF1D4ED8),
      stroke: stroke,
    );
    // Tiny coral location pin hovering on map
    canvas.drawCircle(
      const Offset(14.8, 10.2),
      2.0,
      _solid(const Color(0xFFEF4444)),
    );
    canvas.drawCircle(const Offset(14.8, 10.2), 0.75, _solid(Colors.white));
  }

  void _paint3DOpenBook(Canvas canvas, Paint stroke, Paint fineStroke) {
    _draw3DExtrudedPoly(
      canvas,
      const [
        Offset(3.2, 6.0),
        Offset(11.6, 4.8),
        Offset(11.6, 17.4),
        Offset(3.2, 18.6),
      ],
      0.8,
      1.8,
      topLight: const Color(0xFFFFFEFA),
      topDark: const Color(0xFFEDE8DB),
      wallColor: const Color(0xFF7C8B9E),
      stroke: stroke,
    );
    _draw3DExtrudedPoly(
      canvas,
      const [
        Offset(11.6, 4.8),
        Offset(20.0, 6.0),
        Offset(20.0, 18.6),
        Offset(11.6, 17.4),
      ],
      0.8,
      1.8,
      topLight: const Color(0xFFFDFCF6),
      topDark: const Color(0xFFE5DFCE),
      wallColor: const Color(0xFF56657A),
      stroke: stroke,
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

  // --- Sculpted Physical 3D Studio Drawing Instruments ---

  void _paint3DPaintbrush(
    Canvas canvas,
    Paint stroke,
    Paint fineStroke,
    double bottomY,
  ) {
    final tipY = dockAnchored ? 2.2 : 1.8;
    final ferruleTop = dockAnchored ? 12.2 : 10.6;
    final ferruleBottom = dockAnchored ? 17.0 : 15.0;

    // Warm varnished birch wooden handle
    final handle = Path()
      ..moveTo(7.8, bottomY)
      ..lineTo(8.5, ferruleBottom)
      ..lineTo(15.5, ferruleBottom)
      ..lineTo(16.2, bottomY);
    final handleRect = Rect.fromLTRB(7.8, ferruleBottom, 16.2, bottomY);
    canvas.drawPath(
      Path.from(handle)..close(),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: const [
            Color(0xFF9A5B2A),
            Color(0xFFE3AC71),
            Color(0xFFB57238),
            Color(0xFF6E3D18),
          ],
          stops: const [0.0, 0.3, 0.65, 1.0],
        ).createShader(handleRect),
    );
    canvas.drawPath(handle, stroke);
    if (!dockAnchored) {
      canvas.drawLine(Offset(7.8, bottomY), Offset(16.2, bottomY), stroke);
    }

    // Brushed metallic crimped ferrule (Image #2 look)
    final ferrule = Rect.fromLTRB(8.3, ferruleTop, 15.7, ferruleBottom);
    canvas.drawRect(ferrule, _metalH(ferrule));
    canvas.drawRect(ferrule, stroke);
    canvas.drawLine(
      Offset(8.3, ferruleTop + 1.5),
      Offset(15.7, ferruleTop + 1.5),
      fineStroke,
    );
    canvas.drawLine(
      Offset(8.3, ferruleBottom - 1.5),
      Offset(15.7, ferruleBottom - 1.5),
      fineStroke,
    );

    // Organic natural bristle tuft dipped in vivid cobalt paint
    final bristles = Path()
      ..moveTo(8.5, ferruleTop)
      ..quadraticBezierTo(7.2, (ferruleTop + tipY) / 2, 12.1, tipY)
      ..quadraticBezierTo(16.8, (ferruleTop + tipY) / 2 + 1.0, 15.5, ferruleTop)
      ..close();
    final bristleRect = Rect.fromLTRB(7.4, tipY, 16.6, ferruleTop);
    canvas.drawPath(
      bristles,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: const [
            Color(0xFF5C3A21),
            Color(0xFF9E683E),
            Color(0xFF472A15),
          ],
          stops: const [0.0, 0.36, 1.0],
        ).createShader(bristleRect),
    );
    canvas.save();
    canvas.clipPath(bristles);
    final dippedPaint = Path()
      ..moveTo(7.0, tipY + 5.6)
      ..quadraticBezierTo(10.6, tipY + 4.0, 12.4, tipY + 5.2)
      ..quadraticBezierTo(14.5, tipY + 4.2, 17.0, tipY + 5.8)
      ..lineTo(17.0, tipY - 1.0)
      ..lineTo(7.0, tipY - 1.0)
      ..close();
    canvas.drawPath(
      dippedPaint,
      _grad(
        Rect.fromLTRB(8.0, tipY, 16.0, tipY + 6.0),
        const Color(0xFF60A5FA),
        const Color(0xFF1D4ED8),
      ),
    );
    canvas.restore();
    canvas.drawPath(bristles, stroke);
    canvas.drawLine(
      Offset(10.8, tipY + 2.6),
      Offset(11.9, tipY + 0.8),
      _rimStroke(0.65, alpha: 0.72),
    );
  }

  void _paint3DFountainPen(
    Canvas canvas,
    Paint stroke,
    Paint fineStroke,
    double bottomY,
  ) {
    final neckY = dockAnchored ? 8.6 : 6.8;
    final tipY = dockAnchored ? 3.8 : 2.2;
    final midY = dockAnchored ? 16.5 : 14.2;

    // Matte slate barrel emerging from dock
    final barrel = Path()
      ..moveTo(6.4, bottomY)
      ..quadraticBezierTo(6.8, midY, 10.2, neckY)
      ..lineTo(13.8, neckY)
      ..quadraticBezierTo(17.2, midY, 17.6, bottomY);
    canvas.drawPath(
      Path.from(barrel)..close(),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: const [
            Color(0xFF0F172A),
            Color(0xFF475569),
            Color(0xFF1E293B),
            Color(0xFF020617),
          ],
          stops: const [0.0, 0.32, 0.65, 1.0],
        ).createShader(Rect.fromLTRB(6.4, neckY, 17.6, bottomY)),
    );
    canvas.drawPath(barrel, stroke);
    if (!dockAnchored) {
      canvas.drawLine(Offset(6.4, bottomY), Offset(17.6, bottomY), stroke);
    }

    // Metallic collar band
    final collar = Rect.fromLTRB(9.2, neckY + 0.4, 14.8, neckY + 2.6);
    canvas.drawRect(collar, _metalH(collar));
    canvas.drawRect(collar, fineStroke);

    // Sculpted brushed-gold nib
    final nib = Path()
      ..moveTo(9.8, neckY + 0.4)
      ..lineTo(12.0, tipY)
      ..lineTo(14.2, neckY + 0.4)
      ..close();
    canvas.drawPath(
      nib,
      _grad(
        Rect.fromLTRB(9.8, tipY, 14.2, neckY + 0.4),
        const Color(0xFFFEF08A),
        const Color(0xFFCA8A04),
      ),
    );
    canvas.drawPath(nib, stroke);
    canvas.drawLine(
      Offset(12.0, tipY + 0.3),
      Offset(12.0, tipY + 3.4),
      fineStroke,
    );
    canvas.drawCircle(
      Offset(12.0, tipY + 3.5),
      0.72,
      _solid(const Color(0xFF1E293B)),
    );
  }

  void _paint3DHighlighter(
    Canvas canvas,
    Paint stroke,
    Paint fineStroke,
    double bottomY,
  ) {
    final bodyTopY = dockAnchored ? 15.0 : 12.2;
    final collarY = dockAnchored ? 9.8 : 7.6;
    final tipLeftY = dockAnchored ? 6.0 : 4.2;
    final tipRightY = dockAnchored ? 4.2 : 2.4;

    final barrel = Path()
      ..moveTo(5.6, bottomY)
      ..lineTo(5.6, bodyTopY + 2.2)
      ..quadraticBezierTo(5.6, bodyTopY, 8.6, bodyTopY - 1.4)
      ..lineTo(8.6, collarY)
      ..lineTo(15.4, collarY)
      ..lineTo(15.4, bodyTopY - 1.4)
      ..quadraticBezierTo(18.4, bodyTopY, 18.4, bodyTopY + 2.2)
      ..lineTo(18.4, bottomY);
    canvas.drawPath(
      Path.from(barrel)..close(),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: const [
            Color(0xFFD97706),
            Color(0xFFFEF08A),
            Color(0xFFFACC15),
            Color(0xFFB45309),
          ],
          stops: const [0.0, 0.32, 0.68, 1.0],
        ).createShader(Rect.fromLTRB(5.6, collarY, 18.4, bottomY)),
    );
    canvas.drawPath(barrel, stroke);
    if (!dockAnchored) {
      canvas.drawLine(Offset(5.6, bottomY), Offset(18.4, bottomY), stroke);
    }

    // White collar grip ring
    canvas.drawRect(
      Rect.fromLTRB(8.4, collarY, 15.6, bodyTopY - 1.0),
      _metalH(Rect.fromLTRB(8.4, collarY, 15.6, bodyTopY - 1.0)),
    );
    canvas.drawLine(
      Offset(8.4, bodyTopY - 1.0),
      Offset(15.6, bodyTopY - 1.0),
      fineStroke,
    );

    // Chisel fluorescent yellow felt tip
    final chiselTip = Path()
      ..moveTo(9.2, collarY)
      ..lineTo(9.2, tipLeftY)
      ..lineTo(14.8, tipRightY)
      ..lineTo(14.8, collarY)
      ..close();
    canvas.drawPath(
      chiselTip,
      _grad(
        Rect.fromLTRB(9.2, tipRightY, 14.8, collarY),
        const Color(0xFFFEF9C3),
        const Color(0xFFEAB308),
      ),
    );
    canvas.drawPath(chiselTip, stroke);
  }

  void _paint3DEraser(
    Canvas canvas,
    Paint stroke,
    Paint fineStroke,
    double bottomY,
  ) {
    final topLeftY = dockAnchored ? 6.6 : 5.0;
    final topRightY = dockAnchored ? 5.0 : 3.4;

    // Right 3D bevel wall
    final sideWall = Path()
      ..moveTo(15.8, topRightY + 0.1)
      ..lineTo(18.4, topRightY + 1.1)
      ..lineTo(18.4, bottomY)
      ..lineTo(15.8, bottomY)
      ..close();
    canvas.drawPath(sideWall, _solid(const Color(0xFFB91C1C)));
    canvas.drawPath(sideWall, fineStroke);

    // Classic soft coral rubber top + white cardboard sleeve
    final rubber = Path()
      ..moveTo(5.6, topLeftY + 5.6)
      ..lineTo(5.6, topLeftY)
      ..lineTo(15.8, topRightY)
      ..lineTo(15.8, topRightY + 5.6)
      ..close();
    canvas.drawPath(
      rubber,
      _grad(
        Rect.fromLTRB(5.6, topRightY, 15.8, topLeftY + 5.6),
        const Color(0xFFFDA4AF),
        const Color(0xFFEF4444),
      ),
    );
    final sleeve = Path()
      ..moveTo(5.6, bottomY)
      ..lineTo(5.6, topLeftY + 5.2)
      ..lineTo(15.8, topRightY + 5.2)
      ..lineTo(15.8, bottomY)
      ..close();
    canvas.drawPath(
      sleeve,
      _grad(
        Rect.fromLTRB(5.6, topRightY + 5.2, 15.8, bottomY),
        const Color(0xFFFFFFFF),
        const Color(0xFFCBD5E1),
      ),
    );
    // Sleeve band stripe
    final stripe = Path()
      ..moveTo(5.6, topLeftY + 9.2)
      ..lineTo(15.8, topRightY + 9.2)
      ..lineTo(15.8, topRightY + 12.2)
      ..lineTo(5.6, topLeftY + 12.2)
      ..close();
    canvas.drawPath(stripe, _solid(const Color(0xFF2563EB)));

    final outer = Path()
      ..moveTo(5.6, bottomY)
      ..lineTo(5.6, topLeftY)
      ..lineTo(15.8, topRightY)
      ..lineTo(15.8, bottomY);
    canvas.drawPath(outer, stroke);
    if (!dockAnchored) {
      canvas.drawLine(Offset(5.6, bottomY), Offset(15.8, bottomY), stroke);
    }
  }

  void _paint3DLaserStylus(Canvas canvas, Paint stroke, double bottomY) {
    if (dockAnchored) {
      final stem = Path()
        ..moveTo(8.6, bottomY)
        ..lineTo(8.6, 17.5)
        ..lineTo(15.4, 17.5)
        ..lineTo(15.4, bottomY);
      canvas.drawPath(
        Path.from(stem)..close(),
        _metalH(
          Rect.fromLTRB(8.6, 17.5, 15.4, bottomY),
          base: const Color(0xFF64748B),
        ),
      );
      canvas.drawPath(stem, stroke);
    }
    _draw3DCylinder(
      canvas,
      const Offset(12.0, 11.4),
      6.8,
      5.2,
      2.8,
      topLight: const Color(0xFF475569),
      topDark: const Color(0xFF1E293B),
      wallLight: const Color(0xFF64748B),
      wallDark: const Color(0xFF0F172A),
      stroke: stroke,
    );
    canvas.drawCircle(
      const Offset(12.0, 11.4),
      3.8,
      _grad(
        const Rect.fromLTRB(8.2, 7.6, 15.8, 15.2),
        const Color(0xFFFDA4AF),
        const Color(0xFFE11D48),
      ),
    );
    canvas.drawCircle(
      const Offset(10.8, 10.2),
      1.1,
      _solid(Colors.white.withValues(alpha: 0.72)),
    );
  }

  void _paint3DPushPin(Canvas canvas, Paint stroke) {
    // Crisp steel needle point
    canvas.drawLine(
      const Offset(12.0, 12.2),
      const Offset(12.0, 19.8),
      Paint()
        ..color = const Color(0xFF475569)
        ..strokeWidth = 1.4
        ..strokeCap = StrokeCap.round,
    );
    final neck = Path()
      ..moveTo(9.2, 6.8)
      ..lineTo(14.8, 6.8)
      ..lineTo(16.8, 12.4)
      ..lineTo(7.2, 12.4)
      ..close();
    canvas.drawPath(
      neck,
      _grad(
        const Rect.fromLTRB(7.2, 6.8, 16.8, 12.4),
        const Color(0xFFF87171),
        const Color(0xFFB91C1C),
      ),
    );
    canvas.drawPath(neck, stroke);
    _draw3DCylinder(
      canvas,
      const Offset(12.0, 5.2),
      5.0,
      2.3,
      2.0,
      topLight: const Color(0xFFFECACA),
      topDark: const Color(0xFFEF4444),
      wallLight: const Color(0xFFDC2626),
      wallDark: const Color(0xFF991B1B),
      stroke: stroke,
    );
  }

  @override
  bool shouldRepaint(covariant _CanvasTool3DPainter oldDelegate) {
    return oldDelegate.tool != tool ||
        oldDelegate.inkColor != inkColor ||
        oldDelegate.paperColor != paperColor ||
        oldDelegate.accentColor != accentColor ||
        oldDelegate.themeAccent != themeAccent ||
        oldDelegate.isDark != isDark ||
        oldDelegate.isSelected != isSelected ||
        oldDelegate.dockAnchored != dockAnchored;
  }
}
