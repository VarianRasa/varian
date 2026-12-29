import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:varian/app/theme.dart';
import 'package:varian/features/canvas/state/tool_provider.dart';

/// Tool visual asset renderer across the Canvas dock, quick launchers, and
/// drag pills.
///
/// - Pointer navigation tools (`select`, `hand`) preserve their classic Lucide icons.
/// - Drawing instruments (`brush`, `pen`, `highlight`, `eraser`, `laser`, `annotate`)
///   render as clean physical studio instruments anchored along the dock edge.
/// - All remaining creation, diagram, card, and structure tools render as full,
///   crisp miniatures matching the actual objects placed onto the canvas.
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

  /// Returns true for non-classic tools using custom canvas-output miniatures.
  static bool isTallTactileTool(CanvasTool tool) => !usesClassicIcon(tool);

  /// Pointer tools (`select` and `hand`) retain their classic Lucide icons.
  static bool usesClassicIcon(CanvasTool tool) =>
      tool == CanvasTool.select || tool == CanvasTool.hand;

  /// Restrained architectural alignment so tools sit composed and seated in
  /// the dock tray rather than tilted like loose stickers.
  static double restingAngleFor(CanvasTool tool) => switch (tool) {
    CanvasTool.select ||
    CanvasTool.hand ||
    CanvasTool.pen ||
    CanvasTool.brush ||
    CanvasTool.highlight ||
    CanvasTool.eraser ||
    CanvasTool.laser ||
    CanvasTool.zoom => 0.0,
    CanvasTool.stickyNote || CanvasTool.stickyStack => 0.022,
    CanvasTool.frame => -0.014,
    CanvasTool.rectangle => 0.012,
    CanvasTool.text => -0.012,
    CanvasTool.binder => 0.016,
    _ => 0.0,
  };

  /// Subtle vertical offset stagger keeping adjacent tools naturally seated.
  static double restingLiftPxFor(CanvasTool tool) => switch (tool) {
    CanvasTool.frame => 0.0,
    CanvasTool.rectangle => 2.0,
    CanvasTool.pen => 0.0,
    CanvasTool.arrow => 3.0,
    CanvasTool.text => 2.0,
    CanvasTool.stickyNote => 1.0,
    _ => 1.0,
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
    CanvasTool.checklist ||
    CanvasTool.mapCard => const Color(0xFF10B981),
    CanvasTool.calendar => const Color(0xFFEF4444),
    CanvasTool.kanban => const Color(0xFF2563EB),
    CanvasTool.agenda => const Color(0xFF6366F1),
    CanvasTool.focusTimer => const Color(0xFFF97316),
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
    CanvasTool.binder => const Color(0xFFCE77B7),
    CanvasTool.sticker => const Color(0xFFF472B6),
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
    CanvasTool.binder => LucideIcons.bookHeart,
    CanvasTool.sticker => LucideIcons.sticker,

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
        painter: _CanvasObjectMiniaturePainter(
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

/// Paints full, crisp miniatures of the actual objects placed onto the canvas
/// (matching real node proportions, headers, selection handles, paper curls,
/// borders, and elevation shadows without chunky cartoon extrusions).
class _CanvasObjectMiniaturePainter extends CustomPainter {
  final CanvasTool tool;
  final Color inkColor;
  final Color paperColor;
  final Color accentColor;
  final Color themeAccent;
  final bool isDark;
  final bool isSelected;
  final bool dockAnchored;

  const _CanvasObjectMiniaturePainter({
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

  Paint _hairline(Color color, {double width = 0.6}) => Paint()
    ..color = color
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  void _drawCardShadow(Canvas canvas, RRect rrect, {double blur = 1.4}) {
    final shadow = Paint()
      ..color = const Color(0xFF08124F).withValues(
        alpha: isSelected ? (isDark ? 0.36 : 0.16) : (isDark ? 0.26 : 0.10),
      )
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur);
    canvas.drawRRect(rrect.shift(const Offset(0, 0.85)), shadow);
  }

  void _drawCanvasCard(
    Canvas canvas,
    Rect rect, {
    double radius = 2.4,
    Color top = const Color(0xFFFFFFFF),
    Color bottom = const Color(0xFFF2F5FA),
    Color? borderColor,
    double borderWidth = 0.48,
    bool shadow = true,
  }) {
    final rr = RRect.fromRectAndRadius(rect, Radius.circular(radius));
    if (shadow) _drawCardShadow(canvas, rr);
    canvas.drawRRect(rr, _grad(rect, top, bottom));
    // Subtle studio top-edge specular rim for refined semi-realistic depth.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        rect.deflate(0.35),
        Radius.circular(math.max(0.4, radius - 0.35)),
      ),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withValues(alpha: isDark ? 0.22 : 0.72),
            Colors.transparent,
          ],
          stops: const [0.0, 0.42],
        ).createShader(rect)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.42,
    );
    canvas.drawRRect(
      rr,
      _hairline(
        borderColor ??
            (isSelected
                ? themeAccent
                : (isDark
                      ? const Color(0xFF94A3B8).withValues(alpha: 0.34)
                      : const Color(0xFF94A3B8).withValues(alpha: 0.42))),
        width: isSelected ? 0.72 : borderWidth,
      ),
    );
  }

  /// Crisp precision square anchor handle (Figma / Varian industrial style
  /// instead of oversized cartoon blue rings).
  void _drawSelectionHandle(Canvas canvas, Offset center, double r) {
    final side = math.min(r * 1.25, 1.35);
    final handleRect = Rect.fromCenter(
      center: center,
      width: side,
      height: side,
    );
    final rr = RRect.fromRectAndRadius(handleRect, const Radius.circular(0.28));
    final accentStroke = isSelected
        ? themeAccent
        : const Color(0xFF4F6EF7).withValues(alpha: 0.82);
    canvas.drawRRect(rr, _solid(Colors.white));
    canvas.drawRRect(rr, _hairline(accentStroke, width: 0.42));
  }

  void _drawBar(
    Canvas canvas,
    double x,
    double y,
    double w,
    double h,
    Color color, {
    double radius = 0.6,
  }) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(x, y, w, h),
        Radius.circular(radius),
      ),
      _solid(color),
    );
  }

  void _drawTinyText(
    Canvas canvas,
    String text,
    Offset offset, {
    required double fontSize,
    required Color color,
    FontWeight fontWeight = FontWeight.w600,
    double? maxWidth,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: 'Inter',
          fontSize: fontSize,
          fontWeight: fontWeight,
          color: color,
          height: 1.0,
          letterSpacing: AppTypography.controlLabelTracking,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout(maxWidth: maxWidth ?? 22.0);
    tp.paint(canvas, offset);
  }

  @override
  void paint(Canvas canvas, Size size) {
    // Normalize drawing coordinates to a crisp 24-unit canvas space.
    final scale = size.width / 24.0;
    final viewH = size.height / scale;

    canvas.save();
    canvas.scale(scale, scale);

    final bottomY = dockAnchored ? viewH : 22.4;
    final crispBorder = isSelected
        ? themeAccent
        : (isDark
              ? const Color(0xFF94A3B8).withValues(alpha: 0.45)
              : const Color(0xFFCBD5E1));
    final ink = const Color(0xFF1E293B);
    final mutedInk = const Color(0xFF64748B);
    final subtleLine = const Color(0xFFCBD5E1);
    final softFill = const Color(0xFFF1F5F9);
    final toolStroke = Paint()
      ..color = isSelected
          ? _darken(themeAccent, isDark ? 0.08 : 0.30).withValues(alpha: 0.55)
          : (isDark ? const Color(0xFF08124F) : inkColor).withValues(
              alpha: isDark ? 0.32 : 0.28,
            )
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.36
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    switch (tool) {
      case CanvasTool.select:
      case CanvasTool.hand:
        break;

      // --- Physical Studio Drawing Instruments ---
      case CanvasTool.brush:
        _paintBrush(canvas, toolStroke, bottomY);
      case CanvasTool.pen:
        _paintFountainPen(canvas, toolStroke, bottomY);
      case CanvasTool.highlight:
        _paintHighlighter(canvas, toolStroke, bottomY);
      case CanvasTool.eraser:
        _paintEraser(canvas, toolStroke, bottomY);
      case CanvasTool.laser:
        _paintLaserStylus(canvas, toolStroke, bottomY);
      case CanvasTool.annotate:
        _paintPushPin(canvas, toolStroke);

      // --- Core Canvas Nodes (full authentic canvas appearance) ---
      case CanvasTool.frame:
        _paintCanvasFrame(canvas, crispBorder);
      case CanvasTool.rectangle:
        _paintCanvasShapeNode(canvas);
      case CanvasTool.arrow:
        _paintCanvasArrowNode(canvas);
      case CanvasTool.text:
        _paintCanvasTextNode(canvas, ink, mutedInk, crispBorder);
      case CanvasTool.stickyNote:
        _paintCanvasStickyNote(canvas);

      // --- Geometry & Connectors ---
      case CanvasTool.ellipse:
        final oval = const Rect.fromLTRB(3.0, 4.2, 21.0, 20.2);
        canvas.drawOval(
          oval.shift(const Offset(0, 1.0)),
          Paint()
            ..color = const Color(0xFF0B1222).withValues(alpha: 0.14)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5),
        );
        canvas.drawOval(
          oval,
          _grad(oval, const Color(0xFFECFDF5), const Color(0xFFD1FAE5)),
        );
        canvas.drawOval(oval, _hairline(const Color(0xFF10B981), width: 0.9));
        for (final pt in const [
          Offset(12.0, 4.2),
          Offset(21.0, 12.2),
          Offset(12.0, 20.2),
          Offset(3.0, 12.2),
        ]) {
          _drawSelectionHandle(canvas, pt, 1.05);
        }
      case CanvasTool.diamond:
        final pts = const [
          Offset(12.0, 2.8),
          Offset(21.2, 12.0),
          Offset(12.0, 21.2),
          Offset(2.8, 12.0),
        ];
        final p = Path()..addPolygon(pts, true);
        canvas.drawPath(
          p.shift(const Offset(0, 1.0)),
          Paint()
            ..color = const Color(0xFF0B1222).withValues(alpha: 0.14)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.4),
        );
        canvas.drawPath(
          p,
          _grad(
            p.getBounds(),
            const Color(0xFFEEF2FF),
            const Color(0xFFE0E7FF),
          ),
        );
        canvas.drawPath(p, _hairline(const Color(0xFF6366F1), width: 0.9));
        _drawBar(
          canvas,
          8.6,
          11.1,
          6.8,
          1.7,
          const Color(0xFF4F46E5),
          radius: 0.7,
        );
      case CanvasTool.cylinder:
        final topRect = const Rect.fromLTRB(4.6, 3.8, 19.4, 9.0);
        final body = Path()
          ..moveTo(4.6, 6.4)
          ..lineTo(4.6, 18.0)
          ..arcToPoint(
            const Offset(19.4, 18.0),
            radius: const Radius.elliptical(7.4, 2.6),
            clockwise: false,
          )
          ..lineTo(19.4, 6.4)
          ..close();
        canvas.drawPath(
          body.shift(const Offset(0, 1.0)),
          Paint()
            ..color = const Color(0xFF0B1222).withValues(alpha: 0.14)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.4),
        );
        canvas.drawPath(
          body,
          _grad(
            const Rect.fromLTRB(4.6, 6.4, 19.4, 20.6),
            const Color(0xFFFFFFFF),
            const Color(0xFFD1FAE5),
          ),
        );
        canvas.drawPath(body, _hairline(const Color(0xFF10B981), width: 0.85));
        canvas.drawOval(
          topRect,
          _grad(topRect, const Color(0xFFECFDF5), const Color(0xFFA7F3D0)),
        );
        canvas.drawOval(
          topRect,
          _hairline(const Color(0xFF10B981), width: 0.85),
        );
        for (final y in [11.6, 15.0]) {
          canvas.drawArc(
            Rect.fromLTRB(4.6, y - 1.8, 19.4, y + 1.8),
            0.12,
            math.pi - 0.24,
            false,
            _hairline(
              const Color(0xFF10B981).withValues(alpha: 0.45),
              width: 0.6,
            ),
          );
        }
      case CanvasTool.parallelogram:
        final p = Path()
          ..addPolygon(const [
            Offset(6.8, 5.2),
            Offset(21.6, 5.2),
            Offset(17.2, 18.8),
            Offset(2.4, 18.8),
          ], true);
        canvas.drawPath(
          p.shift(const Offset(0, 1.0)),
          Paint()
            ..color = const Color(0xFF0B1222).withValues(alpha: 0.14)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.4),
        );
        canvas.drawPath(
          p,
          _grad(
            p.getBounds(),
            const Color(0xFFFFFFFF),
            const Color(0xFFF1F5F9),
          ),
        );
        canvas.drawPath(p, _hairline(const Color(0xFF64748B), width: 0.85));
        _drawBar(canvas, 8.2, 10.6, 7.6, 1.4, const Color(0xFF475569));
        _drawBar(canvas, 7.2, 13.0, 5.4, 1.1, const Color(0xFF94A3B8));
      case CanvasTool.line:
        final start = const Offset(4.4, 18.6);
        final end = const Offset(19.6, 5.4);
        canvas.drawLine(
          start.translate(0, 0.9),
          end.translate(0, 0.9),
          Paint()
            ..color = const Color(0xFF0B1222).withValues(alpha: 0.14)
            ..strokeWidth = 1.6
            ..strokeCap = StrokeCap.round
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.0),
        );
        canvas.drawLine(
          start,
          end,
          _hairline(const Color(0xFF2563EB), width: 1.55),
        );
        _drawSelectionHandle(canvas, start, 1.45);
        _drawSelectionHandle(canvas, end, 1.45);
      case CanvasTool.connector:
        final path = Path()
          ..moveTo(5.6, 6.4)
          ..lineTo(12.0, 6.4)
          ..cubicTo(14.0, 6.4, 14.0, 17.6, 16.0, 17.6)
          ..lineTo(18.6, 17.6);
        _drawCanvasCard(
          canvas,
          const Rect.fromLTRB(2.2, 3.6, 8.8, 9.2),
          radius: 1.4,
        );
        _drawCanvasCard(
          canvas,
          const Rect.fromLTRB(15.2, 14.8, 21.8, 20.4),
          radius: 1.4,
        );
        canvas.drawPath(path, _hairline(const Color(0xFF0D9488), width: 1.15));
        _drawSelectionHandle(canvas, const Offset(8.8, 6.4), 0.95);
        _drawSelectionHandle(canvas, const Offset(15.2, 17.6), 0.95);
      case CanvasTool.diagramShape:
        _drawCanvasCard(
          canvas,
          const Rect.fromLTRB(2.4, 10.6, 11.4, 19.4),
          radius: 1.8,
          top: const Color(0xFFEFF6FF),
          bottom: const Color(0xFFDBEAFE),
          borderColor: const Color(0xFF3B82F6),
        );
        final oval = const Rect.fromLTRB(12.4, 3.6, 21.6, 11.8);
        canvas.drawOval(oval, _solid(const Color(0xFFFEF3C7)));
        canvas.drawOval(oval, _hairline(const Color(0xFFF59E0B), width: 0.75));
        final tri = Path()
          ..addPolygon(const [
            Offset(16.6, 12.2),
            Offset(21.6, 20.2),
            Offset(11.6, 20.2),
          ], true);
        canvas.drawPath(tri, _solid(const Color(0xFFDCFCE7)));
        canvas.drawPath(tri, _hairline(const Color(0xFF10B981), width: 0.75));

      // --- Diagrams, Charts & Math ---
      case CanvasTool.mindMap:
        final branch = _hairline(const Color(0xFF94A3B8), width: 0.85);
        canvas.drawLine(
          const Offset(8.8, 12.0),
          const Offset(15.0, 5.8),
          branch,
        );
        canvas.drawLine(
          const Offset(8.8, 12.0),
          const Offset(15.0, 12.0),
          branch,
        );
        canvas.drawLine(
          const Offset(8.8, 12.0),
          const Offset(15.0, 18.2),
          branch,
        );
        _drawCanvasCard(
          canvas,
          const Rect.fromLTRB(2.0, 9.0, 10.0, 15.0),
          radius: 1.8,
          top: const Color(0xFF6366F1),
          bottom: const Color(0xFF4F46E5),
          borderColor: const Color(0xFF4338CA),
        );
        _drawBar(
          canvas,
          3.6,
          11.4,
          4.8,
          1.2,
          Colors.white.withValues(alpha: 0.9),
        );
        for (final entry in const [
          (
            Rect.fromLTRB(14.4, 3.6, 22.0, 8.0),
            Color(0xFFFFF7ED),
            Color(0xFFFB923C),
          ),
          (
            Rect.fromLTRB(14.4, 9.8, 22.0, 14.2),
            Color(0xFFECFDF5),
            Color(0xFF10B981),
          ),
          (
            Rect.fromLTRB(14.4, 16.0, 22.0, 20.4),
            Color(0xFFF0F9FF),
            Color(0xFF0EA5E9),
          ),
        ]) {
          _drawCanvasCard(
            canvas,
            entry.$1,
            radius: 1.3,
            top: entry.$2,
            bottom: entry.$2,
            borderColor: entry.$3,
          );
          _drawBar(
            canvas,
            entry.$1.left + 1.5,
            entry.$1.top + 1.7,
            4.4,
            1.0,
            entry.$3,
          );
        }
      case CanvasTool.mermaid:
        _drawCanvasCard(
          canvas,
          const Rect.fromLTRB(6.6, 2.8, 17.4, 8.0),
          radius: 1.5,
          top: const Color(0xFFEEF2FF),
          bottom: const Color(0xFFE0E7FF),
          borderColor: const Color(0xFF6366F1),
        );
        canvas.drawLine(
          const Offset(12.0, 8.0),
          const Offset(12.0, 11.4),
          _hairline(const Color(0xFF64748B), width: 0.8),
        );
        canvas.drawLine(
          const Offset(6.2, 11.4),
          const Offset(17.8, 11.4),
          _hairline(const Color(0xFF64748B), width: 0.8),
        );
        canvas.drawLine(
          const Offset(6.2, 11.4),
          const Offset(6.2, 14.8),
          _hairline(const Color(0xFF64748B), width: 0.8),
        );
        canvas.drawLine(
          const Offset(17.8, 11.4),
          const Offset(17.8, 14.8),
          _hairline(const Color(0xFF64748B), width: 0.8),
        );
        _drawCanvasCard(
          canvas,
          const Rect.fromLTRB(2.0, 14.8, 10.4, 20.0),
          radius: 1.5,
          top: const Color(0xFFECFDF5),
          bottom: const Color(0xFFD1FAE5),
          borderColor: const Color(0xFF10B981),
        );
        _drawCanvasCard(
          canvas,
          const Rect.fromLTRB(13.6, 14.8, 22.0, 20.0),
          radius: 1.5,
          top: const Color(0xFFF0F9FF),
          bottom: const Color(0xFFE0F2FE),
          borderColor: const Color(0xFF0EA5E9),
        );
        _drawBar(canvas, 8.8, 4.9, 6.4, 1.1, const Color(0xFF4F46E5));
        _drawBar(canvas, 3.6, 16.9, 5.2, 1.1, const Color(0xFF059669));
        _drawBar(canvas, 15.2, 16.9, 5.2, 1.1, const Color(0xFF0284C7));
      case CanvasTool.aiFlowNode:
        _drawCanvasCard(
          canvas,
          const Rect.fromLTRB(2.8, 4.4, 21.2, 19.6),
          radius: 2.6,
          borderColor: const Color(0xFF818CF8),
        );
        canvas.drawRRect(
          RRect.fromRectAndCorners(
            const Rect.fromLTRB(2.8, 4.4, 21.2, 8.8),
            topLeft: const Radius.circular(2.6),
            topRight: const Radius.circular(2.6),
          ),
          _solid(const Color(0xFFEEF2FF)),
        );
        _drawBar(canvas, 5.2, 6.0, 8.4, 1.2, const Color(0xFF4F46E5));
        _drawBar(canvas, 5.2, 11.4, 13.0, 1.1, const Color(0xFFCBD5E1));
        _drawBar(canvas, 5.2, 14.0, 9.6, 1.1, const Color(0xFFCBD5E1));
        _drawBar(canvas, 5.2, 16.6, 6.2, 1.1, const Color(0xFFE2E8F0));
        _drawSelectionHandle(canvas, const Offset(2.8, 12.0), 1.2);
        _drawSelectionHandle(canvas, const Offset(21.2, 12.0), 1.2);
      case CanvasTool.mathNode:
        _drawCanvasCard(
          canvas,
          const Rect.fromLTRB(2.6, 4.0, 21.4, 20.0),
          radius: 2.6,
          top: const Color(0xFFFFFDF8),
          bottom: const Color(0xFFF6F2E8),
          borderColor: crispBorder,
        );
        _drawTinyText(
          canvas,
          'f(x)',
          const Offset(5.2, 7.6),
          fontSize: 6.4,
          color: ink,
          fontWeight: FontWeight.w600,
        );
        _drawBar(
          canvas,
          5.4,
          15.6,
          12.6,
          0.9,
          const Color(0xFF2563EB).withValues(alpha: 0.4),
        );
      case CanvasTool.chart:
        _drawCanvasCard(
          canvas,
          const Rect.fromLTRB(2.2, 3.6, 21.8, 20.4),
          radius: 2.6,
          borderColor: crispBorder,
        );
        // Subtle horizontal chart gridlines
        for (final y in [8.2, 12.0, 15.8]) {
          canvas.drawLine(
            Offset(4.4, y),
            Offset(19.6, y),
            _hairline(const Color(0xFFE2E8F0), width: 0.5),
          );
        }
        _drawBar(
          canvas,
          5.0,
          11.8,
          2.8,
          6.4,
          const Color(0xFF38BDF8),
          radius: 0.7,
        );
        _drawBar(
          canvas,
          9.2,
          7.0,
          2.8,
          11.2,
          const Color(0xFF2563EB),
          radius: 0.7,
        );
        _drawBar(
          canvas,
          13.4,
          9.6,
          2.8,
          8.6,
          const Color(0xFF6366F1),
          radius: 0.7,
        );
        _drawBar(
          canvas,
          17.6,
          13.2,
          2.0,
          5.0,
          const Color(0xFFF59E0B),
          radius: 0.6,
        );

      // --- Text & Notes ---
      case CanvasTool.stickyStack:
        canvas.save();
        canvas.translate(12, 12);
        canvas.rotate(-0.12);
        _drawCanvasCard(
          canvas,
          const Rect.fromLTRB(-8.0, -8.0, 8.0, 8.0),
          radius: 1.8,
          top: const Color(0xFFD1FAE5),
          bottom: const Color(0xFFA7F3D0),
          borderColor: const Color(0xFF6EE7B7),
        );
        canvas.restore();
        canvas.save();
        canvas.translate(12, 12);
        canvas.rotate(0.08);
        _drawCanvasCard(
          canvas,
          const Rect.fromLTRB(-7.8, -7.8, 8.2, 8.2),
          radius: 1.8,
          top: const Color(0xFFFFE4E6),
          bottom: const Color(0xFFFECDD3),
          borderColor: const Color(0xFFFDA4AF),
        );
        canvas.restore();
        _drawCanvasCard(
          canvas,
          const Rect.fromLTRB(3.4, 5.2, 18.6, 19.8),
          radius: 1.8,
          top: const Color(0xFFFFF8B8),
          bottom: const Color(0xFFFDE68A),
          borderColor: const Color(0xFFF5C84B),
        );
        _drawBar(
          canvas,
          5.8,
          9.2,
          9.2,
          1.1,
          const Color(0xFF92400E).withValues(alpha: 0.45),
        );
        _drawBar(
          canvas,
          5.8,
          12.0,
          6.8,
          1.0,
          const Color(0xFF92400E).withValues(alpha: 0.35),
        );
      case CanvasTool.document:
        _drawCanvasCard(
          canvas,
          const Rect.fromLTRB(4.0, 2.4, 20.0, 21.6),
          radius: 2.0,
          borderColor: crispBorder,
        );
        _drawBar(canvas, 6.4, 5.4, 7.6, 1.9, ink, radius: 0.6);
        _drawBar(canvas, 6.4, 9.4, 11.2, 1.0, const Color(0xFF94A3B8));
        _drawBar(canvas, 6.4, 12.0, 10.2, 1.0, const Color(0xFFCBD5E1));
        _drawBar(canvas, 6.4, 14.6, 11.2, 1.0, const Color(0xFFCBD5E1));
        _drawBar(canvas, 6.4, 17.2, 7.0, 1.0, const Color(0xFFE2E8F0));
      case CanvasTool.colorSwatch:
        for (final entry in const [
          (0.32, Color(0xFF10B981)),
          (0.14, Color(0xFFF59E0B)),
          (-0.04, Color(0xFFEC4899)),
        ]) {
          canvas.save();
          canvas.translate(9.6, 19.6);
          canvas.rotate(entry.$1);
          _drawCanvasCard(
            canvas,
            const Rect.fromLTRB(-3.4, -15.6, 3.6, 0.8),
            radius: 1.4,
            borderColor: crispBorder,
          );
          _drawBar(canvas, -2.2, -14.2, 4.6, 8.2, entry.$2, radius: 0.9);
          canvas.restore();
        }
      case CanvasTool.codeBlock:
        _drawCanvasCard(
          canvas,
          const Rect.fromLTRB(2.2, 3.8, 21.8, 20.2),
          radius: 2.4,
          top: const Color(0xFF1E293B),
          bottom: const Color(0xFF0F172A),
          borderColor: const Color(0xFF334155),
        );
        canvas.drawCircle(
          const Offset(5.0, 6.6),
          0.75,
          _solid(const Color(0xFFFB7185)),
        );
        canvas.drawCircle(
          const Offset(7.2, 6.6),
          0.75,
          _solid(const Color(0xFFFBBF24)),
        );
        canvas.drawCircle(
          const Offset(9.4, 6.6),
          0.75,
          _solid(const Color(0xFF34D399)),
        );
        _drawBar(canvas, 4.8, 10.2, 4.2, 1.0, const Color(0xFFC084FC));
        _drawBar(canvas, 9.8, 10.2, 7.2, 1.0, const Color(0xFF7DD3FC));
        _drawBar(canvas, 6.4, 13.0, 5.4, 1.0, const Color(0xFFFDE68A));
        _drawBar(canvas, 12.6, 13.0, 4.6, 1.0, const Color(0xFF6EE7B7));
        _drawBar(canvas, 4.8, 15.8, 8.8, 1.0, const Color(0xFF94A3B8));
      case CanvasTool.flipCard:
        _drawCanvasCard(
          canvas,
          const Rect.fromLTRB(5.8, 3.0, 21.2, 16.4),
          radius: 2.2,
          top: const Color(0xFFFCE7F3),
          bottom: const Color(0xFFFBCFE8),
          borderColor: const Color(0xFFF472B6),
        );
        _drawCanvasCard(
          canvas,
          const Rect.fromLTRB(2.8, 7.4, 18.2, 20.8),
          radius: 2.2,
          borderColor: crispBorder,
        );
        _drawBar(canvas, 5.2, 11.4, 9.4, 1.2, ink);
        _drawBar(canvas, 5.2, 14.2, 6.6, 1.0, mutedInk.withValues(alpha: 0.55));
        canvas.drawArc(
          const Rect.fromLTRB(13.0, 9.2, 16.4, 12.4),
          -math.pi * 0.2,
          math.pi * 1.2,
          false,
          _hairline(const Color(0xFFDB2777), width: 0.75),
        );

      // --- Structure & Layout ---
      case CanvasTool.calendar:
        _drawCanvasCard(
          canvas,
          const Rect.fromLTRB(2.8, 4.2, 21.2, 21.2),
          radius: 2.6,
          borderColor: crispBorder,
        );
        canvas.drawRRect(
          RRect.fromRectAndCorners(
            const Rect.fromLTRB(2.8, 4.2, 21.2, 8.8),
            topLeft: const Radius.circular(2.6),
            topRight: const Radius.circular(2.6),
          ),
          _grad(
            const Rect.fromLTRB(2.8, 4.2, 21.2, 8.8),
            const Color(0xFFEF4444),
            const Color(0xFFDC2626),
          ),
        );
        for (final x in const [7.4, 16.6]) {
          _drawBar(
            canvas,
            x - 0.9,
            2.4,
            1.8,
            3.6,
            const Color(0xFF334155),
            radius: 0.9,
          );
        }
        for (final row in const [11.6, 15.2, 18.2]) {
          for (final col in const [6.2, 10.2, 14.2, 17.6]) {
            final isToday = row == 15.2 && col == 10.2;
            canvas.drawCircle(
              Offset(col, row),
              isToday ? 1.45 : 0.95,
              _solid(
                isToday ? const Color(0xFFEF4444) : const Color(0xFFCBD5E1),
              ),
            );
          }
        }
      case CanvasTool.kanban:
        _drawCanvasCard(
          canvas,
          const Rect.fromLTRB(2.2, 3.6, 21.8, 20.4),
          radius: 2.4,
          borderColor: crispBorder,
        );
        for (final col in const [
          (4.0, Color(0xFF3B82F6), 6.2),
          (9.9, Color(0xFFF59E0B), 10.2),
          (15.8, Color(0xFF10B981), 4.6),
        ]) {
          _drawBar(
            canvas,
            col.$1,
            6.0,
            4.2,
            12.2,
            const Color(0xFFF1F5F9),
            radius: 1.0,
          );
          _drawBar(canvas, col.$1 + 0.5, 6.6, 3.2, col.$3, col.$2, radius: 0.7);
        }
      case CanvasTool.agenda:
        _drawCanvasCard(
          canvas,
          const Rect.fromLTRB(3.0, 2.8, 21.0, 21.2),
          radius: 2.4,
          borderColor: crispBorder,
        );
        _drawBar(canvas, 5.4, 5.2, 8.6, 1.4, ink);
        for (final row in const [
          (9.0, Color(0xFF6366F1), 9.4),
          (13.0, Color(0xFF3B82F6), 7.6),
          (17.0, Color(0xFF10B981), 8.2),
        ]) {
          canvas.drawCircle(Offset(6.4, row.$1 + 0.6), 1.15, _solid(row.$2));
          _drawBar(canvas, 8.8, row.$1, row.$3, 1.2, const Color(0xFF94A3B8));
        }
      case CanvasTool.binder:
        // Refined matte linen-bound studio portfolio book with subtle page stack,
        // vertical spine crease, minimalist elastic band, and muted sage bookmark.
        _drawBar(
          canvas,
          17.8,
          6.0,
          2.6,
          2.0,
          const Color(0xFF5B9A7D),
          radius: 0.4,
        );
        final pagesRect = const Rect.fromLTRB(16.4, 4.0, 19.4, 20.6);
        canvas.drawRRect(
          RRect.fromRectAndRadius(pagesRect, const Radius.circular(1.0)),
          _grad(pagesRect, const Color(0xFFFAF9F6), const Color(0xFFE6E4DE)),
        );
        final coverRect = const Rect.fromLTRB(4.0, 3.0, 18.2, 21.4);
        final bookRect = RRect.fromRectAndRadius(
          coverRect,
          const Radius.circular(2.2),
        );
        _drawCardShadow(canvas, bookRect, blur: 1.5);
        canvas.drawRRect(
          bookRect,
          _grad(coverRect, const Color(0xFF7D6184), const Color(0xFF523C59)),
        );
        // Subtle vertical spine deboss line + top-edge catchlight.
        canvas.drawLine(
          const Offset(6.5, 3.4),
          const Offset(6.5, 21.0),
          _hairline(Colors.black.withValues(alpha: 0.22), width: 0.45),
        );
        canvas.drawLine(
          const Offset(6.95, 3.4),
          const Offset(6.95, 21.0),
          _hairline(Colors.white.withValues(alpha: 0.14), width: 0.35),
        );
        // Minimalist vertical studio elastic closure strap.
        _drawBar(
          canvas,
          14.6,
          3.0,
          1.45,
          18.4,
          const Color(0xFF3A2940).withValues(alpha: 0.72),
          radius: 0.2,
        );
        // Subtle debossed title plate on cover.
        _drawBar(
          canvas,
          8.6,
          8.4,
          4.4,
          1.05,
          Colors.white.withValues(alpha: 0.30),
          radius: 0.4,
        );
        _drawBar(
          canvas,
          8.6,
          10.4,
          3.2,
          0.7,
          Colors.white.withValues(alpha: 0.18),
          radius: 0.35,
        );
        canvas.drawRRect(
          bookRect,
          _hairline(
            isSelected ? themeAccent : Colors.white.withValues(alpha: 0.18),
            width: isSelected ? 0.75 : 0.42,
          ),
        );
      case CanvasTool.sticker:
        // Clean satin die-cut vinyl decal with subtle peeled lip.
        final stickerRect = const Rect.fromLTRB(4.2, 4.2, 19.8, 19.8);
        final body = RRect.fromRectAndRadius(
          stickerRect,
          const Radius.circular(4.4),
        );
        _drawCardShadow(canvas, body, blur: 1.4);
        canvas.drawRRect(
          body,
          _grad(stickerRect, const Color(0xFFFFFFFF), const Color(0xFFF3F4F8)),
        );
        canvas.drawRRect(
          body,
          _hairline(
            isSelected ? themeAccent : const Color(0xFFCBD5E1),
            width: 0.5,
          ),
        );
        canvas.drawCircle(
          const Offset(12.0, 12.0),
          4.6,
          _grad(
            Rect.fromCircle(center: const Offset(12.0, 12.0), radius: 4.6),
            const Color(0xFF818CF8),
            const Color(0xFF4F46E5),
          ),
        );
        canvas.drawCircle(
          const Offset(10.6, 10.4),
          1.1,
          _solid(Colors.white.withValues(alpha: 0.45)),
        );
      case CanvasTool.checklist:
        _drawCanvasCard(
          canvas,
          const Rect.fromLTRB(3.2, 4.2, 20.8, 21.4),
          radius: 2.4,
          borderColor: crispBorder,
        );
        _drawBar(
          canvas,
          8.0,
          2.5,
          8.0,
          3.2,
          const Color(0xFF475569),
          radius: 1.1,
        );
        for (final row in const [(8.8, true), (12.8, true), (16.8, false)]) {
          if (row.$2) {
            _drawBar(
              canvas,
              5.6,
              row.$1,
              2.4,
              2.4,
              const Color(0xFF10B981),
              radius: 0.6,
            );
            canvas.drawPath(
              Path()
                ..moveTo(6.1, row.$1 + 1.2)
                ..lineTo(6.7, row.$1 + 1.8)
                ..lineTo(7.6, row.$1 + 0.6),
              _hairline(Colors.white, width: 0.7),
            );
          } else {
            canvas.drawRRect(
              RRect.fromRectAndRadius(
                Rect.fromLTWH(5.6, row.$1, 2.4, 2.4),
                const Radius.circular(0.6),
              ),
              _hairline(const Color(0xFF94A3B8), width: 0.65),
            );
          }
          _drawBar(
            canvas,
            9.2,
            row.$1 + 0.7,
            row.$2 ? 8.8 : 7.0,
            1.0,
            row.$2 ? const Color(0xFF94A3B8) : const Color(0xFFCBD5E1),
          );
        }
      case CanvasTool.focusTimer:
        const center = Offset(12.0, 13.0);
        canvas.drawCircle(
          center.translate(0, 1.0),
          8.4,
          Paint()
            ..color = const Color(0xFF0B1222).withValues(alpha: 0.16)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.6),
        );
        _drawBar(
          canvas,
          9.4,
          2.2,
          5.2,
          2.2,
          const Color(0xFF334155),
          radius: 0.9,
        );
        canvas.drawCircle(
          center,
          8.2,
          _grad(
            Rect.fromCircle(center: center, radius: 8.2),
            Colors.white,
            const Color(0xFFE2E8F0),
          ),
        );
        canvas.drawCircle(
          center,
          8.2,
          _hairline(const Color(0xFF64748B), width: 0.9),
        );
        canvas.drawArc(
          Rect.fromCircle(center: center, radius: 6.1),
          -math.pi / 2,
          math.pi * 1.35,
          false,
          _hairline(const Color(0xFFF97316), width: 1.6),
        );
        canvas.drawLine(
          center,
          const Offset(15.6, 9.6),
          _hairline(ink, width: 1.25),
        );
        canvas.drawCircle(center, 1.3, _solid(const Color(0xFFF97316)));
      case CanvasTool.todoList:
        _drawCanvasCard(
          canvas,
          const Rect.fromLTRB(3.2, 2.8, 20.8, 21.2),
          radius: 2.4,
          borderColor: crispBorder,
        );
        _drawBar(canvas, 5.6, 5.2, 8.4, 1.4, ink);
        for (final row in const [(8.8, true), (12.8, true), (16.8, false)]) {
          if (row.$2) {
            _drawBar(
              canvas,
              5.6,
              row.$1,
              2.4,
              2.4,
              const Color(0xFF10B981),
              radius: 0.6,
            );
            canvas.drawPath(
              Path()
                ..moveTo(6.1, row.$1 + 1.2)
                ..lineTo(6.7, row.$1 + 1.8)
                ..lineTo(7.6, row.$1 + 0.6),
              _hairline(Colors.white, width: 0.7),
            );
          } else {
            canvas.drawRRect(
              RRect.fromRectAndRadius(
                Rect.fromLTWH(5.6, row.$1, 2.4, 2.4),
                const Radius.circular(0.6),
              ),
              _hairline(const Color(0xFF94A3B8), width: 0.65),
            );
          }
          _drawBar(
            canvas,
            9.2,
            row.$1 + 0.7,
            row.$2 ? 8.8 : 7.0,
            1.0,
            row.$2 ? const Color(0xFF94A3B8) : const Color(0xFFCBD5E1),
          );
        }
      case CanvasTool.tableGrid:
        _drawCanvasCard(
          canvas,
          const Rect.fromLTRB(2.2, 3.8, 21.8, 20.2),
          radius: 2.2,
          borderColor: crispBorder,
        );
        canvas.drawRRect(
          RRect.fromRectAndCorners(
            const Rect.fromLTRB(2.2, 3.8, 21.8, 7.8),
            topLeft: const Radius.circular(2.2),
            topRight: const Radius.circular(2.2),
          ),
          _solid(const Color(0xFFEFF6FF)),
        );
        for (final y in [7.8, 12.0, 16.0]) {
          canvas.drawLine(
            Offset(2.2, y),
            Offset(21.8, y),
            _hairline(subtleLine, width: 0.5),
          );
        }
        for (final x in [8.8, 15.2]) {
          canvas.drawLine(
            Offset(x, 3.8),
            Offset(x, 20.2),
            _hairline(subtleLine, width: 0.5),
          );
        }
        _drawBar(canvas, 3.4, 5.2, 4.0, 1.1, const Color(0xFF2563EB));
        _drawBar(canvas, 10.0, 5.2, 3.8, 1.1, const Color(0xFF2563EB));
        _drawBar(canvas, 16.4, 5.2, 3.8, 1.1, const Color(0xFF2563EB));
      case CanvasTool.columnContainer:
        _drawCanvasCard(
          canvas,
          const Rect.fromLTRB(2.0, 3.6, 22.0, 20.4),
          radius: 2.4,
          top: softFill,
          bottom: const Color(0xFFE2E8F0),
          borderColor: crispBorder,
        );
        const colSpecs = [
          (Color(0xFF3B82F6), 2),
          (Color(0xFF10B981), 1),
          (Color(0xFFF59E0B), 2),
        ];
        for (var i = 0; i < 3; i++) {
          final x = 3.2 + i * 6.0;
          _drawBar(canvas, x, 5.2, 4.2, 1.2, colSpecs[i].$1);
          for (var c = 0; c < colSpecs[i].$2; c++) {
            _drawCanvasCard(
              canvas,
              Rect.fromLTWH(x, 7.6 + c * 5.6, 5.0, 4.6),
              radius: 1.0,
              shadow: false,
            );
          }
        }
      case CanvasTool.moodboard:
        _drawCanvasCard(
          canvas,
          const Rect.fromLTRB(2.0, 3.0, 22.0, 21.0),
          radius: 2.4,
          borderColor: crispBorder,
        );
        _drawBar(
          canvas,
          3.8,
          4.8,
          7.4,
          14.4,
          const Color(0xFFFED7AA),
          radius: 1.2,
        );
        _drawBar(
          canvas,
          12.6,
          4.8,
          7.6,
          6.6,
          const Color(0xFFBAE6FD),
          radius: 1.2,
        );
        _drawBar(
          canvas,
          12.6,
          12.8,
          7.6,
          6.4,
          const Color(0xFFFDE68A),
          radius: 1.2,
        );
      case CanvasTool.nestedBoard:
        _drawCanvasCard(
          canvas,
          const Rect.fromLTRB(2.2, 3.6, 21.8, 20.4),
          radius: 2.4,
          top: const Color(0xFFF8FAFC),
          bottom: const Color(0xFFEEF2FF),
          borderColor: const Color(0xFF818CF8),
        );
        canvas.drawLine(
          const Offset(2.2, 8.0),
          const Offset(21.8, 8.0),
          _hairline(subtleLine, width: 0.5),
        );
        _drawBar(canvas, 4.4, 5.3, 6.2, 1.2, const Color(0xFF4F46E5));
        _drawCanvasCard(
          canvas,
          const Rect.fromLTRB(4.4, 10.0, 13.0, 18.0),
          radius: 1.2,
          shadow: false,
        );
        _drawBar(
          canvas,
          14.4,
          10.0,
          5.2,
          8.0,
          const Color(0xFF6366F1).withValues(alpha: 0.18),
          radius: 1.2,
        );
      case CanvasTool.component:
        _drawCanvasCard(
          canvas,
          const Rect.fromLTRB(2.8, 2.8, 21.2, 21.2),
          radius: 2.6,
          top: const Color(0xFFFAF5FF),
          bottom: const Color(0xFFF3E8FF),
          borderColor: const Color(0xFFA855F7),
        );
        for (final pt in const [
          Offset(12.0, 7.4),
          Offset(16.6, 12.0),
          Offset(12.0, 16.6),
          Offset(7.4, 12.0),
        ]) {
          canvas.drawPath(
            Path()..addPolygon([
              Offset(pt.dx, pt.dy - 2.3),
              Offset(pt.dx + 2.3, pt.dy),
              Offset(pt.dx, pt.dy + 2.3),
              Offset(pt.dx - 2.3, pt.dy),
            ], true),
            _solid(const Color(0xFF9333EA)),
          );
        }
      case CanvasTool.actionButton:
        _drawCanvasCard(
          canvas,
          const Rect.fromLTRB(2.0, 6.8, 22.0, 17.2),
          radius: 5.2,
          top: const Color(0xFF3B82F6),
          bottom: const Color(0xFF2563EB),
          borderColor: const Color(0xFF1D4ED8),
        );
        canvas.drawPath(
          Path()
            ..moveTo(7.4, 9.8)
            ..lineTo(10.8, 12.0)
            ..lineTo(7.4, 14.2)
            ..close(),
          _solid(Colors.white),
        );
        _drawBar(
          canvas,
          12.4,
          11.1,
          6.0,
          1.8,
          Colors.white.withValues(alpha: 0.92),
          radius: 0.9,
        );
      case CanvasTool.matrix2x2:
        _drawCanvasCard(
          canvas,
          const Rect.fromLTRB(2.6, 2.6, 21.4, 21.4),
          radius: 2.4,
          borderColor: crispBorder,
        );
        canvas.drawRect(
          const Rect.fromLTRB(3.0, 3.0, 12.0, 12.0),
          _solid(const Color(0xFFEFF6FF)),
        );
        canvas.drawRect(
          const Rect.fromLTRB(12.0, 12.0, 21.0, 21.0),
          _solid(const Color(0xFFFFFBEB)),
        );
        canvas.drawLine(
          const Offset(12.0, 2.6),
          const Offset(12.0, 21.4),
          _hairline(subtleLine, width: 0.6),
        );
        canvas.drawLine(
          const Offset(2.6, 12.0),
          const Offset(21.4, 12.0),
          _hairline(subtleLine, width: 0.6),
        );
        canvas.drawCircle(
          const Offset(7.4, 7.4),
          1.5,
          _solid(const Color(0xFF2563EB)),
        );
        canvas.drawCircle(
          const Offset(16.6, 16.6),
          1.5,
          _solid(const Color(0xFFF59E0B)),
        );
      case CanvasTool.timeline:
        _drawCanvasCard(
          canvas,
          const Rect.fromLTRB(1.8, 4.2, 22.2, 19.8),
          radius: 2.2,
          borderColor: crispBorder,
        );
        canvas.drawLine(
          const Offset(3.4, 12.0),
          const Offset(20.6, 12.0),
          _hairline(const Color(0xFF94A3B8), width: 0.9),
        );
        _drawBar(
          canvas,
          4.2,
          6.4,
          5.2,
          3.6,
          const Color(0xFF0EA5E9),
          radius: 1.0,
        );
        _drawBar(
          canvas,
          9.6,
          14.0,
          5.2,
          3.6,
          const Color(0xFF10B981),
          radius: 1.0,
        );
        _drawBar(
          canvas,
          14.8,
          6.4,
          5.2,
          3.6,
          const Color(0xFFF59E0B),
          radius: 1.0,
        );

      // --- Media & Cards ---
      case CanvasTool.image:
        _drawCanvasCard(
          canvas,
          const Rect.fromLTRB(2.2, 3.4, 21.8, 20.6),
          radius: 2.4,
          borderColor: crispBorder,
        );
        final inner = const Rect.fromLTRB(3.4, 4.6, 20.6, 19.4);
        canvas.save();
        canvas.clipRRect(
          RRect.fromRectAndRadius(inner, const Radius.circular(1.6)),
        );
        canvas.drawRect(
          inner,
          _grad(inner, const Color(0xFFBAE6FD), const Color(0xFFE0F2FE)),
        );
        canvas.drawCircle(
          const Offset(7.6, 8.2),
          2.0,
          _solid(const Color(0xFFFBBF24)),
        );
        canvas.drawPath(
          Path()
            ..moveTo(2.4, 20.0)
            ..lineTo(9.0, 12.0)
            ..lineTo(13.6, 16.0)
            ..lineTo(17.8, 11.2)
            ..lineTo(22.0, 20.0)
            ..close(),
          _solid(const Color(0xFF0EA5E9)),
        );
        canvas.drawPath(
          Path()
            ..moveTo(2.4, 20.0)
            ..lineTo(7.8, 14.4)
            ..lineTo(12.2, 17.4)
            ..lineTo(16.4, 13.6)
            ..lineTo(22.0, 20.0)
            ..close(),
          _solid(const Color(0xFF0D9488)),
        );
        canvas.restore();
      case CanvasTool.fileCard:
        _drawCanvasCard(
          canvas,
          const Rect.fromLTRB(3.6, 2.8, 20.4, 21.2),
          radius: 2.2,
          borderColor: crispBorder,
        );
        _drawBar(
          canvas,
          5.8,
          5.4,
          6.2,
          3.0,
          const Color(0xFF0284C7),
          radius: 0.9,
        );
        _drawTinyText(
          canvas,
          'PDF',
          const Offset(6.6, 6.0),
          fontSize: 2.1,
          color: Colors.white,
        );
        _drawBar(canvas, 5.8, 11.2, 12.4, 1.2, ink);
        _drawBar(canvas, 5.8, 14.2, 9.6, 1.0, const Color(0xFF94A3B8));
        _drawBar(canvas, 5.8, 16.8, 6.4, 1.0, const Color(0xFFCBD5E1));
      case CanvasTool.model3d:
        _drawCanvasCard(
          canvas,
          const Rect.fromLTRB(2.6, 2.6, 21.4, 21.4),
          radius: 2.6,
          top: const Color(0xFFF8FAFC),
          bottom: const Color(0xFFEEF2FF),
          borderColor: crispBorder,
        );
        final top = Path()
          ..addPolygon(const [
            Offset(12.0, 5.4),
            Offset(17.6, 8.6),
            Offset(12.0, 11.8),
            Offset(6.4, 8.6),
          ], true);
        final left = Path()
          ..addPolygon(const [
            Offset(6.4, 8.6),
            Offset(12.0, 11.8),
            Offset(12.0, 18.2),
            Offset(6.4, 15.0),
          ], true);
        final right = Path()
          ..addPolygon(const [
            Offset(17.6, 8.6),
            Offset(12.0, 11.8),
            Offset(12.0, 18.2),
            Offset(17.6, 15.0),
          ], true);
        canvas.drawPath(top, _solid(const Color(0xFFC7D2FE)));
        canvas.drawPath(left, _solid(const Color(0xFF818CF8)));
        canvas.drawPath(right, _solid(const Color(0xFF4F46E5)));
      case CanvasTool.linkCard:
        _drawCanvasCard(
          canvas,
          const Rect.fromLTRB(2.0, 4.4, 22.0, 19.6),
          radius: 2.4,
          borderColor: crispBorder,
        );
        _drawBar(
          canvas,
          3.8,
          6.2,
          6.8,
          11.6,
          const Color(0xFFDBEAFE),
          radius: 1.4,
        );
        _drawBar(canvas, 12.2, 7.6, 7.8, 1.3, ink);
        _drawBar(canvas, 12.2, 10.6, 6.8, 1.0, const Color(0xFF94A3B8));
        _drawBar(canvas, 12.2, 14.2, 5.2, 1.0, const Color(0xFF2563EB));
      case CanvasTool.videoCard:
        _drawCanvasCard(
          canvas,
          const Rect.fromLTRB(2.0, 4.2, 22.0, 19.8),
          radius: 2.4,
          top: const Color(0xFF1E293B),
          bottom: const Color(0xFF0F172A),
          borderColor: const Color(0xFF334155),
        );
        canvas.drawCircle(
          const Offset(12.0, 11.2),
          3.6,
          _solid(Colors.white.withValues(alpha: 0.92)),
        );
        canvas.drawPath(
          Path()
            ..moveTo(11.0, 9.5)
            ..lineTo(14.0, 11.2)
            ..lineTo(11.0, 12.9)
            ..close(),
          _solid(const Color(0xFF0F172A)),
        );
        _drawBar(
          canvas,
          4.4,
          17.2,
          15.2,
          0.9,
          Colors.white.withValues(alpha: 0.25),
        );
        _drawBar(canvas, 4.4, 17.2, 6.6, 0.9, const Color(0xFFFB7185));
      case CanvasTool.audioCard:
        _drawCanvasCard(
          canvas,
          const Rect.fromLTRB(2.0, 6.2, 22.0, 17.8),
          radius: 3.6,
          top: const Color(0xFF0F172A),
          bottom: const Color(0xFF1E293B),
          borderColor: const Color(0xFF334155),
        );
        canvas.drawCircle(
          const Offset(6.2, 12.0),
          2.3,
          _solid(const Color(0xFF38BDF8)),
        );
        for (final bar in const [
          (10.6, 10.0, 14.0),
          (12.6, 8.2, 15.8),
          (14.6, 9.4, 14.6),
          (16.6, 8.6, 15.4),
          (18.6, 10.4, 13.6),
        ]) {
          canvas.drawLine(
            Offset(bar.$1, bar.$2),
            Offset(bar.$1, bar.$3),
            _hairline(const Color(0xFF7DD3FC), width: 1.1),
          );
        }
      case CanvasTool.mapCard:
        _drawCanvasCard(
          canvas,
          const Rect.fromLTRB(2.2, 3.6, 21.8, 20.4),
          radius: 2.4,
          top: const Color(0xFFECFDF5),
          bottom: const Color(0xFFD1FAE5),
          borderColor: crispBorder,
        );
        canvas.drawPath(
          Path()
            ..moveTo(2.4, 14.2)
            ..quadraticBezierTo(9.0, 10.0, 14.6, 13.6)
            ..quadraticBezierTo(18.4, 15.6, 21.6, 12.2),
          _hairline(const Color(0xFF38BDF8), width: 2.2),
        );
        canvas.drawCircle(
          const Offset(13.2, 10.2),
          2.4,
          _solid(const Color(0xFFEF4444)),
        );
        canvas.drawCircle(const Offset(13.2, 10.2), 0.9, _solid(Colors.white));
      case CanvasTool.embed:
        _drawCanvasCard(
          canvas,
          const Rect.fromLTRB(2.0, 3.6, 22.0, 20.4),
          radius: 2.4,
          borderColor: crispBorder,
        );
        canvas.drawLine(
          const Offset(2.0, 7.8),
          const Offset(22.0, 7.8),
          _hairline(subtleLine, width: 0.5),
        );
        canvas.drawCircle(
          const Offset(4.4, 5.7),
          0.7,
          _solid(const Color(0xFFFB7185)),
        );
        canvas.drawCircle(
          const Offset(6.4, 5.7),
          0.7,
          _solid(const Color(0xFFFBBF24)),
        );
        canvas.drawCircle(
          const Offset(8.4, 5.7),
          0.7,
          _solid(const Color(0xFF34D399)),
        );
        _drawBar(
          canvas,
          4.0,
          10.0,
          16.0,
          8.2,
          const Color(0xFFEFF6FF),
          radius: 1.2,
        );

      // --- Feedback & Interactive Widgets ---
      case CanvasTool.comment:
        final bubble = Path()
          ..moveTo(3.2, 4.0)
          ..lineTo(20.8, 4.0)
          ..quadraticBezierTo(21.6, 4.0, 21.6, 5.0)
          ..lineTo(21.6, 15.2)
          ..quadraticBezierTo(21.6, 16.2, 20.6, 16.2)
          ..lineTo(9.4, 16.2)
          ..lineTo(5.0, 20.2)
          ..lineTo(5.0, 16.2)
          ..lineTo(3.2, 16.2)
          ..quadraticBezierTo(2.4, 16.2, 2.4, 15.2)
          ..lineTo(2.4, 5.0)
          ..quadraticBezierTo(2.4, 4.0, 3.2, 4.0)
          ..close();
        canvas.drawPath(
          bubble.shift(const Offset(0, 1.0)),
          Paint()
            ..color = const Color(0xFF0B1222).withValues(alpha: 0.14)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.4),
        );
        canvas.drawPath(bubble, _solid(const Color(0xFFFFFBEB)));
        canvas.drawPath(bubble, _hairline(const Color(0xFFF59E0B), width: 0.8));
        canvas.drawCircle(
          const Offset(6.2, 8.2),
          1.6,
          _solid(const Color(0xFFF97316)),
        );
        _drawBar(canvas, 9.2, 7.6, 9.2, 1.1, ink);
        _drawBar(canvas, 5.2, 11.8, 13.0, 1.0, const Color(0xFF94A3B8));
      case CanvasTool.poll:
        _drawCanvasCard(
          canvas,
          const Rect.fromLTRB(2.6, 3.0, 21.4, 21.0),
          radius: 2.4,
          borderColor: crispBorder,
        );
        _drawBar(
          canvas,
          5.0,
          6.2,
          13.8,
          2.6,
          const Color(0xFFEFF6FF),
          radius: 1.0,
        );
        _drawBar(
          canvas,
          5.0,
          6.2,
          10.6,
          2.6,
          const Color(0xFF3B82F6),
          radius: 1.0,
        );
        _drawBar(
          canvas,
          5.0,
          10.8,
          13.8,
          2.6,
          const Color(0xFFECFDF5),
          radius: 1.0,
        );
        _drawBar(
          canvas,
          5.0,
          10.8,
          6.4,
          2.6,
          const Color(0xFF10B981),
          radius: 1.0,
        );
        _drawBar(
          canvas,
          5.0,
          15.4,
          13.8,
          2.6,
          const Color(0xFFFFFBEB),
          radius: 1.0,
        );
        _drawBar(
          canvas,
          5.0,
          15.4,
          8.8,
          2.6,
          const Color(0xFFF59E0B),
          radius: 1.0,
        );
      case CanvasTool.alignmentScale:
        _drawCanvasCard(
          canvas,
          const Rect.fromLTRB(2.0, 7.2, 22.0, 16.8),
          radius: 2.4,
          borderColor: crispBorder,
        );
        _drawBar(
          canvas,
          4.4,
          11.4,
          15.2,
          1.4,
          const Color(0xFFE2E8F0),
          radius: 0.7,
        );
        _drawBar(
          canvas,
          4.4,
          11.4,
          8.4,
          1.4,
          const Color(0xFF2563EB),
          radius: 0.7,
        );
        _drawSelectionHandle(canvas, const Offset(12.8, 12.1), 2.3);
      case CanvasTool.spinnerWheel:
        final oval = const Rect.fromLTRB(3.2, 3.2, 20.8, 20.8);
        canvas.drawOval(
          oval.shift(const Offset(0, 1.0)),
          Paint()
            ..color = const Color(0xFF0B1222).withValues(alpha: 0.14)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.4),
        );
        for (final seg in const [
          (-math.pi / 2, math.pi / 2, Color(0xFF3B82F6)),
          (0.0, math.pi / 2, Color(0xFF10B981)),
          (math.pi / 2, math.pi / 2, Color(0xFFF59E0B)),
          (math.pi, math.pi / 2, Color(0xFFEF4444)),
        ]) {
          canvas.drawPath(
            Path()
              ..moveTo(12.0, 12.0)
              ..arcTo(oval, seg.$1, seg.$2, false)
              ..close(),
            _solid(seg.$3),
          );
        }
        canvas.drawCircle(const Offset(12.0, 12.0), 2.2, _solid(Colors.white));
        canvas.drawOval(oval, _hairline(Colors.white, width: 0.9));

      // --- Sketch, Paper & Zoom ---
      case CanvasTool.sketchCard:
        _drawCanvasCard(
          canvas,
          const Rect.fromLTRB(3.0, 3.8, 21.0, 21.0),
          radius: 2.2,
          top: const Color(0xFFFFFDF4),
          bottom: const Color(0xFFFEF9E7),
          borderColor: crispBorder,
        );
        for (final x in [6.8, 12.0, 17.2]) {
          canvas.drawLine(
            Offset(x, 2.2),
            Offset(x, 5.2),
            _hairline(const Color(0xFF64748B), width: 1.15),
          );
        }
        canvas.drawPath(
          Path()
            ..moveTo(6.2, 15.6)
            ..quadraticBezierTo(9.2, 8.8, 12.0, 12.4)
            ..quadraticBezierTo(14.8, 16.0, 17.6, 9.6),
          _hairline(const Color(0xFF2563EB), width: 1.25),
        );
      case CanvasTool.drawingPaper:
        _drawCanvasCard(
          canvas,
          const Rect.fromLTRB(2.2, 3.8, 21.8, 20.2),
          radius: 2.0,
          top: const Color(0xFFFFFEFA),
          bottom: const Color(0xFFF6F1E5),
          borderColor: crispBorder,
        );
        canvas.drawLine(
          const Offset(12.0, 3.8),
          const Offset(12.0, 20.2),
          _hairline(const Color(0xFFCBD5E1), width: 0.7),
        );
        _drawBar(canvas, 4.4, 8.4, 5.4, 0.8, const Color(0xFFD6CEB5));
        _drawBar(canvas, 4.4, 11.4, 4.6, 0.8, const Color(0xFFD6CEB5));
        _drawBar(canvas, 14.2, 8.4, 5.4, 0.8, const Color(0xFFD6CEB5));
        _drawBar(canvas, 14.2, 11.4, 4.4, 0.8, const Color(0xFFD6CEB5));
      case CanvasTool.zoom:
        canvas.drawLine(
          const Offset(14.2, 14.2),
          const Offset(19.8, 19.8),
          _hairline(const Color(0xFF334155), width: 2.6),
        );
        final lens = const Rect.fromLTRB(3.6, 3.6, 16.6, 16.6);
        canvas.drawOval(
          lens,
          _grad(lens, const Color(0xFFE0F2FE), const Color(0xFFBAE6FD)),
        );
        canvas.drawOval(lens, _hairline(const Color(0xFF475569), width: 1.1));
        canvas.drawArc(
          const Rect.fromLTRB(5.6, 5.6, 12.2, 11.2),
          math.pi * 0.9,
          math.pi * 0.6,
          false,
          _hairline(Colors.white.withValues(alpha: 0.85), width: 1.0),
        );
    }

    canvas.restore();
  }

  // --- Refined Semi-Realistic Varian Studio Object Painters ---

  void _paintCanvasFrame(Canvas canvas, Color border) {
    _drawTinyText(
      canvas,
      'Frame',
      const Offset(2.8, 1.5),
      fontSize: 2.25,
      color: isSelected
          ? themeAccent
          : (isDark ? const Color(0xFFB6C2FF) : const Color(0xFF64748B)),
      fontWeight: FontWeight.w500,
    );
    final frameRect = const Rect.fromLTRB(2.4, 4.6, 21.6, 21.2);
    _drawCanvasCard(
      canvas,
      frameRect,
      radius: 1.8,
      top: const Color(0xFFFFFFFF),
      bottom: const Color(0xFFF4F7FC),
      borderColor: isSelected
          ? themeAccent
          : (isDark
                ? const Color(0xFF94A3B8).withValues(alpha: 0.36)
                : const Color(0xFF94A3B8).withValues(alpha: 0.48)),
      borderWidth: 0.55,
    );
    // Clean architectural layout wireframe blocks in Varian Blueprint tint.
    _drawBar(
      canvas,
      4.2,
      6.4,
      15.6,
      2.6,
      const Color(0xFFEBF0FB),
      radius: 0.65,
    );
    _drawBar(
      canvas,
      5.2,
      7.35,
      5.8,
      0.75,
      const Color(0xFF4F6EF7).withValues(alpha: 0.52),
      radius: 0.35,
    );
    _drawBar(canvas, 4.2, 10.2, 7.2, 8.8, const Color(0xFFF1F5F9), radius: 0.7);
    _drawBar(
      canvas,
      12.6,
      10.2,
      7.2,
      4.0,
      const Color(0xFFE0E8FA),
      radius: 0.7,
    );
    _drawBar(
      canvas,
      12.6,
      15.2,
      7.2,
      3.8,
      const Color(0xFFF1F5F9),
      radius: 0.7,
    );
    for (final c in const [
      Offset(2.4, 4.6),
      Offset(21.6, 4.6),
      Offset(2.4, 21.2),
      Offset(21.6, 21.2),
    ]) {
      _drawSelectionHandle(canvas, c, 0.9);
    }
  }

  void _paintCanvasShapeNode(Canvas canvas) {
    final rect = const Rect.fromLTRB(2.8, 4.4, 21.2, 19.8);
    _drawCanvasCard(
      canvas,
      rect,
      radius: 2.4,
      top: const Color(0xFFF5F8FF),
      bottom: const Color(0xFFE2EAFC),
      borderColor: isSelected
          ? themeAccent
          : const Color(0xFF4F6EF7).withValues(alpha: 0.72),
      borderWidth: 0.62,
    );
    // Subtle translucent glass inner rectangle highlight.
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect.deflate(1.6), const Radius.circular(1.3)),
      _hairline(const Color(0xFF4F6EF7).withValues(alpha: 0.14), width: 0.4),
    );
    for (final c in const [
      Offset(2.8, 4.4),
      Offset(21.2, 4.4),
      Offset(2.8, 19.8),
      Offset(21.2, 19.8),
    ]) {
      _drawSelectionHandle(canvas, c, 1.0);
    }
  }

  void _paintCanvasArrowNode(Canvas canvas) {
    final path = Path()
      ..moveTo(4.2, 17.8)
      ..cubicTo(8.8, 17.8, 11.4, 6.6, 18.6, 6.6);
    canvas.drawPath(
      path.shift(const Offset(0, 0.8)),
      Paint()
        ..color = const Color(0xFF08124F).withValues(alpha: 0.11)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..strokeCap = StrokeCap.round
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.9),
    );
    final arrowColor = isSelected ? themeAccent : const Color(0xFF3B5BDB);
    canvas.drawPath(
      path,
      Paint()
        ..color = arrowColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.15
        ..strokeCap = StrokeCap.round,
    );
    // Sleek precision dart arrowhead.
    canvas.drawPath(
      Path()
        ..moveTo(20.4, 6.6)
        ..lineTo(16.8, 4.4)
        ..lineTo(17.5, 6.6)
        ..lineTo(16.8, 8.8)
        ..close(),
      _solid(arrowColor),
    );
    _drawSelectionHandle(canvas, const Offset(4.2, 17.8), 0.95);
    _drawSelectionHandle(canvas, const Offset(11.4, 12.2), 0.85);
  }

  void _paintCanvasTextNode(
    Canvas canvas,
    Color ink,
    Color mutedInk,
    Color border,
  ) {
    final rect = const Rect.fromLTRB(2.4, 4.2, 21.6, 20.6);
    _drawCanvasCard(
      canvas,
      rect,
      radius: 2.0,
      top: const Color(0xFFFFFFFF),
      bottom: const Color(0xFFF6F8FC),
      borderColor: isSelected ? themeAccent : border,
      borderWidth: 0.52,
    );
    _drawTinyText(
      canvas,
      'Aa',
      const Offset(4.6, 6.4),
      fontSize: 8.2,
      color: const Color(0xFF0F172A),
      fontWeight: FontWeight.w600,
    );
    // Delicate Varian cobalt typing caret.
    _drawBar(
      canvas,
      15.8,
      7.0,
      0.55,
      7.2,
      isSelected ? themeAccent : const Color(0xFF4F6EF7),
      radius: 0.25,
    );
    _drawBar(
      canvas,
      4.8,
      16.0,
      13.4,
      0.75,
      mutedInk.withValues(alpha: 0.34),
      radius: 0.35,
    );
    _drawBar(
      canvas,
      4.8,
      17.9,
      8.8,
      0.7,
      mutedInk.withValues(alpha: 0.22),
      radius: 0.35,
    );
    for (final c in const [
      Offset(2.4, 4.2),
      Offset(21.6, 4.2),
      Offset(2.4, 20.6),
      Offset(21.6, 20.6),
    ]) {
      _drawSelectionHandle(canvas, c, 0.85);
    }
  }

  void _paintCanvasStickyNote(Canvas canvas) {
    // Calm matte architectural cream-vellum note (never neon cartoon yellow).
    final noteRect = const Rect.fromLTRB(3.0, 3.0, 21.0, 21.2);
    final notePath = RRect.fromRectAndRadius(
      noteRect,
      const Radius.circular(1.8),
    );
    _drawCardShadow(canvas, notePath, blur: 1.5);
    canvas.drawRRect(
      notePath,
      _grad(noteRect, const Color(0xFFFDF7D6), const Color(0xFFF5E6AA)),
    );
    // Subtle matte adhesive strip tint across upper rim.
    canvas.save();
    canvas.clipRRect(notePath);
    canvas.drawRect(
      const Rect.fromLTRB(3.0, 3.0, 21.0, 5.8),
      _solid(const Color(0xFF9A7B2C).withValues(alpha: 0.08)),
    );
    canvas.restore();
    // Delicate pencil-graphite typography lines.
    _drawBar(
      canvas,
      5.4,
      8.4,
      11.0,
      0.9,
      const Color(0xFF5C4B28).withValues(alpha: 0.44),
      radius: 0.4,
    );
    _drawBar(
      canvas,
      5.4,
      11.0,
      12.6,
      0.75,
      const Color(0xFF5C4B28).withValues(alpha: 0.28),
      radius: 0.35,
    );
    _drawBar(
      canvas,
      5.4,
      13.4,
      8.4,
      0.75,
      const Color(0xFF5C4B28).withValues(alpha: 0.22),
      radius: 0.35,
    );
    canvas.drawRRect(
      notePath,
      _hairline(
        isSelected
            ? themeAccent
            : const Color(0xFFB49B54).withValues(alpha: 0.38),
        width: isSelected ? 0.72 : 0.45,
      ),
    );
  }

  // --- Refined Semi-Realistic Industrial Studio Instruments ---

  void _paintBrush(Canvas canvas, Paint stroke, double bottomY) {
    final tipY = dockAnchored ? 2.4 : 1.8;
    final ferruleTop = dockAnchored ? 12.2 : 10.6;
    final ferruleBottom = dockAnchored ? 16.8 : 15.0;

    final handle = Path()
      ..moveTo(8.1, bottomY)
      ..lineTo(8.7, ferruleBottom)
      ..lineTo(15.3, ferruleBottom)
      ..lineTo(15.9, bottomY);
    canvas.drawPath(
      Path.from(handle)..close(),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [
            Color(0xFF6B4C35),
            Color(0xFFC29B78),
            Color(0xFF8C6649),
            Color(0xFF4A3322),
          ],
          stops: [0.0, 0.30, 0.65, 1.0],
        ).createShader(Rect.fromLTRB(8.1, ferruleBottom, 15.9, bottomY)),
    );
    canvas.drawPath(handle, stroke);

    final ferrule = Rect.fromLTRB(8.5, ferruleTop, 15.5, ferruleBottom);
    canvas.drawRect(ferrule, _metalH(ferrule, base: const Color(0xFFD5DCE6)));
    canvas.drawRect(ferrule, stroke);

    final bristles = Path()
      ..moveTo(8.8, ferruleTop)
      ..quadraticBezierTo(7.8, (ferruleTop + tipY) / 2, 12.0, tipY)
      ..quadraticBezierTo(16.2, (ferruleTop + tipY) / 2 + 0.8, 15.2, ferruleTop)
      ..close();
    canvas.drawPath(
      bristles,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [Color(0xFF463225), Color(0xFF7D5C46), Color(0xFF332319)],
          stops: [0.0, 0.36, 1.0],
        ).createShader(Rect.fromLTRB(7.8, tipY, 16.2, ferruleTop)),
    );
    canvas.save();
    canvas.clipPath(bristles);
    canvas.drawPath(
      Path()
        ..moveTo(7.4, tipY + 5.2)
        ..quadraticBezierTo(10.6, tipY + 4.0, 12.3, tipY + 4.9)
        ..quadraticBezierTo(14.4, tipY + 4.1, 16.8, tipY + 5.4)
        ..lineTo(16.8, tipY - 1.0)
        ..lineTo(7.4, tipY - 1.0)
        ..close(),
      _grad(
        Rect.fromLTRB(8.2, tipY, 15.8, tipY + 5.6),
        const Color(0xFF7B9BFF),
        const Color(0xFF2848B8),
      ),
    );
    canvas.restore();
    canvas.drawPath(bristles, stroke);
  }

  void _paintFountainPen(Canvas canvas, Paint stroke, double bottomY) {
    final neckY = dockAnchored ? 9.0 : 7.0;
    final tipY = dockAnchored ? 3.4 : 2.0;
    final midY = dockAnchored ? 16.8 : 14.2;

    // Anodized slate-navy cylindrical barrel with soft longitudinal highlight.
    final barrel = Path()
      ..moveTo(6.8, bottomY)
      ..quadraticBezierTo(7.1, midY, 10.3, neckY)
      ..lineTo(13.7, neckY)
      ..quadraticBezierTo(16.9, midY, 17.2, bottomY);
    canvas.drawPath(
      Path.from(barrel)..close(),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [
            Color(0xFF10182B),
            Color(0xFF435372),
            Color(0xFF1E293E),
            Color(0xFF0A101E),
          ],
          stops: [0.0, 0.30, 0.64, 1.0],
        ).createShader(Rect.fromLTRB(6.8, neckY, 17.2, bottomY)),
    );
    canvas.drawPath(barrel, stroke);

    // Satin brushed titanium collar ring.
    final collar = Rect.fromLTRB(9.5, neckY + 0.3, 14.5, neckY + 2.2);
    canvas.drawRect(collar, _metalH(collar, base: const Color(0xFFD5DCE6)));

    // Sculpted satin champagne-gold drafting nib.
    final nib = Path()
      ..moveTo(9.9, neckY + 0.3)
      ..lineTo(12.0, tipY)
      ..lineTo(14.1, neckY + 0.3)
      ..close();
    canvas.drawPath(
      nib,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [
            Color(0xFFC5A255),
            Color(0xFFF6E9BE),
            Color(0xFFD4B060),
            Color(0xFF9C7B32),
          ],
          stops: [0.0, 0.34, 0.66, 1.0],
        ).createShader(Rect.fromLTRB(9.9, tipY, 14.1, neckY + 0.3)),
    );
    canvas.drawPath(nib, stroke);
    // Fine precision ink slit and breather hole.
    canvas.drawLine(
      Offset(12.0, tipY + 0.5),
      Offset(12.0, tipY + 3.4),
      _hairline(const Color(0xFF1E293B).withValues(alpha: 0.72), width: 0.32),
    );
    canvas.drawCircle(
      Offset(12.0, tipY + 3.6),
      0.56,
      _solid(const Color(0xFF1E293B)),
    );
  }

  void _paintHighlighter(Canvas canvas, Paint stroke, double bottomY) {
    final bodyTopY = dockAnchored ? 15.2 : 12.2;
    final collarY = dockAnchored ? 10.0 : 7.6;
    final tipLeftY = dockAnchored ? 6.2 : 4.2;
    final tipRightY = dockAnchored ? 4.5 : 2.4;

    final barrel = Path()
      ..moveTo(6.0, bottomY)
      ..lineTo(6.0, bodyTopY + 2.0)
      ..quadraticBezierTo(6.0, bodyTopY, 8.8, bodyTopY - 1.3)
      ..lineTo(8.8, collarY)
      ..lineTo(15.2, collarY)
      ..lineTo(15.2, bodyTopY - 1.3)
      ..quadraticBezierTo(18.0, bodyTopY, 18.0, bodyTopY + 2.0)
      ..lineTo(18.0, bottomY);
    canvas.drawPath(
      Path.from(barrel)..close(),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [
            Color(0xFF334155),
            Color(0xFF64748B),
            Color(0xFF3B485E),
            Color(0xFF1E293B),
          ],
          stops: [0.0, 0.30, 0.66, 1.0],
        ).createShader(Rect.fromLTRB(6.0, collarY, 18.0, bottomY)),
    );
    // Amber ink ring band around shoulder.
    canvas.drawRect(
      Rect.fromLTRB(8.8, collarY + 0.6, 15.2, collarY + 2.4),
      _solid(const Color(0xFFEAB308)),
    );
    canvas.drawPath(barrel, stroke);

    final chisel = Path()
      ..moveTo(9.4, collarY)
      ..lineTo(9.4, tipLeftY)
      ..lineTo(14.6, tipRightY)
      ..lineTo(14.6, collarY)
      ..close();
    canvas.drawPath(
      chisel,
      _grad(
        Rect.fromLTRB(9.4, tipRightY, 14.6, collarY),
        const Color(0xFFFEF08A),
        const Color(0xFFD99B16),
      ),
    );
    canvas.drawPath(chisel, stroke);
  }

  void _paintEraser(Canvas canvas, Paint stroke, double bottomY) {
    final topLeftY = dockAnchored ? 6.8 : 5.0;
    final topRightY = dockAnchored ? 5.2 : 3.4;

    final rubber = Path()
      ..moveTo(6.0, topLeftY + 5.2)
      ..lineTo(6.0, topLeftY)
      ..lineTo(16.0, topRightY)
      ..lineTo(16.0, topRightY + 5.2)
      ..close();
    canvas.drawPath(
      rubber,
      _grad(
        Rect.fromLTRB(6.0, topRightY, 16.0, topLeftY + 5.2),
        const Color(0xFFF3C6C6),
        const Color(0xFFD97C7C),
      ),
    );
    final sleeve = Path()
      ..moveTo(6.0, bottomY)
      ..lineTo(6.0, topLeftY + 4.9)
      ..lineTo(16.0, topRightY + 4.9)
      ..lineTo(16.0, bottomY)
      ..close();
    canvas.drawPath(
      sleeve,
      _grad(
        Rect.fromLTRB(6.0, topRightY + 4.9, 16.0, bottomY),
        const Color(0xFFF8FAFC),
        const Color(0xFFD8E0EC),
      ),
    );
    canvas.drawPath(
      Path()
        ..moveTo(6.0, topLeftY + 8.6)
        ..lineTo(16.0, topRightY + 8.6)
        ..lineTo(16.0, topRightY + 11.2)
        ..lineTo(6.0, topLeftY + 11.2)
        ..close(),
      _solid(const Color(0xFF1E3A8A)),
    );
    canvas.drawPath(
      Path()
        ..moveTo(6.0, bottomY)
        ..lineTo(6.0, topLeftY)
        ..lineTo(16.0, topRightY)
        ..lineTo(16.0, bottomY),
      stroke,
    );
  }

  void _paintLaserStylus(Canvas canvas, Paint stroke, double bottomY) {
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
    final cap = const Rect.fromLTRB(5.2, 6.2, 18.8, 16.6);
    canvas.drawOval(
      cap,
      _grad(cap, const Color(0xFF475569), const Color(0xFF0F172A)),
    );
    canvas.drawOval(cap, stroke);
    canvas.drawCircle(
      const Offset(12.0, 11.4),
      3.8,
      _grad(
        const Rect.fromLTRB(8.2, 7.6, 15.8, 15.2),
        const Color(0xFFFDA4AF),
        const Color(0xFFE11D48),
      ),
    );
  }

  void _paintPushPin(Canvas canvas, Paint stroke) {
    canvas.drawLine(
      const Offset(12.0, 12.2),
      const Offset(12.0, 19.8),
      _hairline(const Color(0xFF475569), width: 1.4),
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
    final head = const Rect.fromLTRB(7.0, 2.9, 17.0, 7.5);
    canvas.drawOval(
      head,
      _grad(head, const Color(0xFFFECACA), const Color(0xFFEF4444)),
    );
    canvas.drawOval(head, stroke);
  }

  @override
  bool shouldRepaint(covariant _CanvasObjectMiniaturePainter oldDelegate) {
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
