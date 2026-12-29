import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/features/canvas/state/tool_provider.dart';
import 'package:varian/features/canvas/utils/hit_tester.dart';
import 'package:varian/features/drawing_paper/state/drawing_paper_provider.dart';

/// Custom screen-space vector cursor shapes rendered when a tool or interaction
/// has a specialized Figma-style cursor without a native OS equivalent.
enum CanvasCustomCursorKind {
  vectorPen,
  vectorPenClose,
  rotate,
  eyedropper,
  laser,
  comment,
  annotate,
}

/// Resolved cursor descriptor combining an OS [systemCursor] with an optional
/// high-precision custom vector overlay [customKind].
@immutable
class CanvasCursorSpec {
  final MouseCursor systemCursor;
  final CanvasCustomCursorKind? customKind;
  final double rotationRadians;

  const CanvasCursorSpec({
    required this.systemCursor,
    this.customKind,
    this.rotationRadians = 0.0,
  });

  bool get usesCustomOverlay => customKind != null;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CanvasCursorSpec &&
          other.systemCursor == systemCursor &&
          other.customKind == customKind &&
          (other.rotationRadians - rotationRadians).abs() < 0.001;

  @override
  int get hashCode =>
      Object.hash(systemCursor, customKind, (rotationRadians * 1000).round());
}

/// Centralized cursor mapping for Canvas Studio and Drawing Studio tools so PC
/// pointers match the active tool and live interaction state.
abstract final class CanvasCursorResolver {
  /// Resolves the active [CanvasCursorSpec] for the main Canvas Studio surface.
  static CanvasCursorSpec resolveCanvas({
    required CanvasTool activeTool,
    bool isMousePanning = false,
    bool isHandPanning = false,
    ResizeHandle? activeResizeHandle,
    double activeResizeRotation = 0.0,
    ResizeHandle? hoverHandle,
    MouseCursor? hoverHandleCursor,
    double hoverHandleRotation = 0.0,
    bool isDraggingNodes = false,
    bool isMarqueeSelecting = false,
    bool isAltPressed = false,
    bool isPenClosingPath = false,
  }) {
    // 1. Active viewport pan always shows a closed grabbing hand.
    if (isMousePanning || (activeTool == CanvasTool.hand && isHandPanning)) {
      return const CanvasCursorSpec(systemCursor: SystemMouseCursors.grabbing);
    }

    // 2. Hand / Pan tool idle shows an open grab hand.
    if (activeTool == CanvasTool.hand) {
      return const CanvasCursorSpec(systemCursor: SystemMouseCursors.grab);
    }

    // 3. Active resize, rotate, or vector-handle drag takes precedence over tools.
    if (activeResizeHandle != null) {
      if (activeResizeHandle == ResizeHandle.rotation) {
        return CanvasCursorSpec(
          systemCursor: SystemMouseCursors.none,
          customKind: CanvasCustomCursorKind.rotate,
          rotationRadians: activeResizeRotation,
        );
      }
      return CanvasCursorSpec(
        systemCursor: CanvasHitTester.cursorForResizeHandle(
          activeResizeHandle,
          rotationRadians: activeResizeRotation,
          dragging: true,
        ),
      );
    }

    // 4. Raster ink tools use CanvasPainter._paintBrushCursor.
    if (activeTool == CanvasTool.brush ||
        activeTool == CanvasTool.highlight ||
        activeTool == CanvasTool.eraser) {
      return const CanvasCursorSpec(systemCursor: SystemMouseCursors.none);
    }

    // 5. Vector Pen tool displays a Figma-style fountain pen nib cursor.
    if (activeTool == CanvasTool.pen) {
      return CanvasCursorSpec(
        systemCursor: SystemMouseCursors.none,
        customKind: isPenClosingPath
            ? CanvasCustomCursorKind.vectorPenClose
            : CanvasCustomCursorKind.vectorPen,
      );
    }

    // 6. Specialized tools with native or custom cursors.
    if (activeTool == CanvasTool.zoom) {
      return CanvasCursorSpec(
        systemCursor: isAltPressed
            ? SystemMouseCursors.zoomOut
            : SystemMouseCursors.zoomIn,
      );
    }
    if (activeTool == CanvasTool.text) {
      return const CanvasCursorSpec(systemCursor: SystemMouseCursors.text);
    }
    if (activeTool == CanvasTool.laser) {
      return const CanvasCursorSpec(
        systemCursor: SystemMouseCursors.none,
        customKind: CanvasCustomCursorKind.laser,
      );
    }
    if (activeTool == CanvasTool.colorSwatch) {
      return const CanvasCursorSpec(
        systemCursor: SystemMouseCursors.none,
        customKind: CanvasCustomCursorKind.eyedropper,
      );
    }
    if (activeTool == CanvasTool.comment) {
      return const CanvasCursorSpec(
        systemCursor: SystemMouseCursors.none,
        customKind: CanvasCustomCursorKind.comment,
      );
    }
    if (activeTool == CanvasTool.annotate) {
      return const CanvasCursorSpec(
        systemCursor: SystemMouseCursors.none,
        customKind: CanvasCustomCursorKind.annotate,
      );
    }

    // 7. Select tool: active drag, marquee, hovered resize/rotate handle, or default arrow.
    if (activeTool == CanvasTool.select) {
      if (isDraggingNodes) {
        return CanvasCursorSpec(
          systemCursor: isAltPressed
              ? SystemMouseCursors.copy
              : SystemMouseCursors.move,
        );
      }
      if (isMarqueeSelecting) {
        return const CanvasCursorSpec(systemCursor: SystemMouseCursors.precise);
      }
      if (hoverHandle == ResizeHandle.rotation) {
        return CanvasCursorSpec(
          systemCursor: SystemMouseCursors.none,
          customKind: CanvasCustomCursorKind.rotate,
          rotationRadians: hoverHandleRotation,
        );
      }
      if (hoverHandleCursor != null) {
        return CanvasCursorSpec(systemCursor: hoverHandleCursor);
      }
      return const CanvasCursorSpec(systemCursor: MouseCursor.defer);
    }

    // 8. All shape, frame, arrow, connector, diagram, component, card, and media
    // placement tools show a precision crosshair cursor like Figma.
    return const CanvasCursorSpec(systemCursor: SystemMouseCursors.precise);
  }

  /// Resolves the OS [MouseCursor] for Drawing Studio tools.
  static MouseCursor resolveDrawingStudio({
    required StudioTool activeTool,
    required StudioTransformMode transformMode,
    required bool usesCustomBrushCursor,
    bool isPanning = false,
    bool isSpacePressed = false,
    bool isTransforming = false,
  }) {
    if (isPanning) return SystemMouseCursors.grabbing;
    if (isSpacePressed || activeTool == StudioTool.hand) {
      return SystemMouseCursors.grab;
    }
    if (usesCustomBrushCursor) return SystemMouseCursors.none;
    return switch (activeTool) {
      StudioTool.text => SystemMouseCursors.text,
      StudioTool.eyedropper ||
      StudioTool.selection ||
      StudioTool.gradient ||
      StudioTool.shapes ||
      StudioTool.ruler ||
      StudioTool.mangaPanel ||
      StudioTool.speechBalloon ||
      StudioTool.liquify => SystemMouseCursors.precise,
      StudioTool.transform => switch (transformMode) {
        StudioTransformMode.scale => SystemMouseCursors.resizeUpLeftDownRight,
        StudioTransformMode.rotate =>
          isTransforming
              ? SystemMouseCursors.grabbing
              : SystemMouseCursors.grab,
        _ =>
          isTransforming
              ? SystemMouseCursors.grabbing
              : SystemMouseCursors.move,
      },
      StudioTool.itemSelection => SystemMouseCursors.basic,
      _ => MouseCursor.defer,
    };
  }
}

/// Zero-rebuild screen-space custom cursor overlay driven by a [ValueListenable]
/// pointer position so moving the mouse repaints only the cursor glyph.
class CanvasToolCursorOverlay extends StatelessWidget {
  final ValueListenable<Offset?> positionListenable;
  final CanvasCursorSpec spec;

  const CanvasToolCursorOverlay({
    required this.positionListenable,
    required this.spec,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final kind = spec.customKind;
    if (kind == null) return const SizedBox.shrink();
    final tokens = context.appTokens;
    return Positioned.fill(
      child: IgnorePointer(
        child: RepaintBoundary(
          child: CustomPaint(
            key: ValueKey('canvas-custom-cursor-${kind.name}'),
            painter: CanvasToolCursorPainter(
              positionListenable: positionListenable,
              kind: kind,
              rotationRadians: spec.rotationRadians,
              inkColor: tokens.text,
              haloColor: tokens.panel,
              accentColor: tokens.accent,
              dangerColor: tokens.danger,
            ),
          ),
        ),
      ),
    );
  }
}

class CanvasToolCursorPainter extends CustomPainter {
  final ValueListenable<Offset?> positionListenable;
  final CanvasCustomCursorKind kind;
  final double rotationRadians;
  final Color inkColor;
  final Color haloColor;
  final Color accentColor;
  final Color dangerColor;

  CanvasToolCursorPainter({
    required this.positionListenable,
    required this.kind,
    required this.rotationRadians,
    required this.inkColor,
    required this.haloColor,
    required this.accentColor,
    required this.dangerColor,
  }) : super(repaint: positionListenable);

  @override
  void paint(Canvas canvas, Size size) {
    final pos = positionListenable.value;
    if (pos == null) return;
    if (pos.dx < -32 ||
        pos.dy < -32 ||
        pos.dx > size.width + 32 ||
        pos.dy > size.height + 32) {
      return;
    }

    canvas.save();
    canvas.translate(pos.dx, pos.dy);

    switch (kind) {
      case CanvasCustomCursorKind.vectorPen:
        _paintVectorPen(canvas, showCloseBadge: false);
      case CanvasCustomCursorKind.vectorPenClose:
        _paintVectorPen(canvas, showCloseBadge: true);
      case CanvasCustomCursorKind.rotate:
        _paintRotateCursor(canvas);
      case CanvasCustomCursorKind.eyedropper:
        _paintEyedropper(canvas);
      case CanvasCustomCursorKind.laser:
        _paintLaser(canvas);
      case CanvasCustomCursorKind.comment:
        _paintComment(canvas);
      case CanvasCustomCursorKind.annotate:
        _paintAnnotate(canvas);
    }

    canvas.restore();
  }

  void _paintVectorPen(Canvas canvas, {required bool showCloseBadge}) {
    // Hotspot (0, 0) is the exact sharp tip of the fountain pen nib.
    final nibPath = Path()
      ..moveTo(0, 0)
      ..lineTo(13.5, 4.5)
      ..lineTo(16.0, 12.2)
      ..lineTo(12.2, 16.0)
      ..lineTo(4.5, 13.5)
      ..close();

    final collarPath = Path()
      ..moveTo(12.6, 15.6)
      ..lineTo(15.6, 12.6)
      ..lineTo(19.0, 16.0)
      ..lineTo(16.0, 19.0)
      ..close();

    final haloPaint = Paint()
      ..color = haloColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.0
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;

    final fillPaint = Paint()
      ..color = inkColor
      ..style = PaintingStyle.fill;

    final strokePaint = Paint()
      ..color = inkColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;

    canvas.drawPath(nibPath, haloPaint);
    canvas.drawPath(collarPath, haloPaint);
    canvas.drawPath(nibPath, fillPaint);
    canvas.drawPath(collarPath, fillPaint);
    canvas.drawPath(nibPath, strokePaint);

    // Crisp slit from tip to center breather hole.
    final slitPaint = Paint()
      ..color = haloColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.25
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(const Offset(1.2, 1.2), const Offset(8.4, 8.4), slitPaint);
    canvas.drawCircle(const Offset(8.8, 8.8), 1.9, Paint()..color = haloColor);

    if (showCloseBadge) {
      const badgeCenter = Offset(20.0, 7.0);
      canvas.drawCircle(badgeCenter, 4.2, Paint()..color = haloColor);
      canvas.drawCircle(
        badgeCenter,
        2.9,
        Paint()
          ..color = accentColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );
    }
  }

  void _paintRotateCursor(Canvas canvas) {
    canvas.save();
    canvas.rotate(rotationRadians);

    const radius = 8.5;
    final rect = Rect.fromCircle(center: Offset.zero, radius: radius);
    final arcPath = Path()..addArc(rect, -math.pi * 0.72, math.pi * 0.94);

    // Arrowheads at both ends of the curved arc.
    final headStart = Path()
      ..moveTo(-5.8, -6.5)
      ..lineTo(-9.6, -4.4)
      ..lineTo(-5.2, -2.5)
      ..close();
    final headEnd = Path()
      ..moveTo(6.6, 5.4)
      ..lineTo(8.8, 1.2)
      ..lineTo(3.4, 3.0)
      ..close();

    final haloPaint = Paint()
      ..color = haloColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final inkStroke = Paint()
      ..color = inkColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.75
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final inkFill = Paint()
      ..color = inkColor
      ..style = PaintingStyle.fill;

    canvas.drawPath(arcPath, haloPaint);
    canvas.drawPath(headStart, haloPaint);
    canvas.drawPath(headEnd, haloPaint);

    canvas.drawPath(arcPath, inkStroke);
    canvas.drawPath(headStart, inkFill);
    canvas.drawPath(headEnd, inkFill);

    canvas.restore();
  }

  void _paintEyedropper(Canvas canvas) {
    // Hotspot (0, 0) is the exact tip of the dropper pipette.
    final bodyPath = Path()
      ..moveTo(0, 0)
      ..lineTo(3.2, -0.6)
      ..lineTo(13.2, -10.6)
      ..lineTo(10.6, -13.2)
      ..lineTo(0.6, -3.2)
      ..close();

    final collarPath = Path()
      ..moveTo(9.0, -14.8)
      ..lineTo(14.8, -9.0);

    final bulbPath = Path()
      ..moveTo(11.4, -14.0)
      ..lineTo(14.8, -17.4)
      ..arcToPoint(
        const Offset(17.4, -14.8),
        radius: const Radius.circular(2.4),
      )
      ..lineTo(14.0, -11.4)
      ..close();

    final haloStroke = Paint()
      ..color = haloColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;

    final inkStroke = Paint()
      ..color = inkColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;

    canvas.drawPath(bodyPath, haloStroke);
    canvas.drawPath(collarPath, haloStroke);
    canvas.drawPath(bulbPath, haloStroke);

    canvas.drawPath(bodyPath, Paint()..color = haloColor);
    canvas.drawPath(bodyPath, inkStroke);
    canvas.drawPath(bulbPath, Paint()..color = inkColor);
    canvas.drawPath(
      collarPath,
      Paint()
        ..color = inkColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round,
    );
  }

  void _paintLaser(Canvas canvas) {
    canvas.drawCircle(
      Offset.zero,
      8.0,
      Paint()..color = dangerColor.withValues(alpha: 0.24),
    );
    canvas.drawCircle(Offset.zero, 4.8, Paint()..color = haloColor);
    canvas.drawCircle(Offset.zero, 3.4, Paint()..color = dangerColor);
  }

  void _paintComment(Canvas canvas) {
    // Rounded comment bubble with pointer tip at (0, 0).
    final bubblePath = Path()
      ..moveTo(0, 0)
      ..lineTo(4.0, -12.0)
      ..arcToPoint(
        const Offset(13.0, -20.0),
        radius: const Radius.circular(9.0),
      )
      ..arcToPoint(
        const Offset(21.0, -11.0),
        radius: const Radius.circular(9.0),
      )
      ..arcToPoint(const Offset(10.0, -2.5), radius: const Radius.circular(9.0))
      ..close();

    canvas.drawPath(
      bubblePath,
      Paint()
        ..color = haloColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.0
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawPath(bubblePath, Paint()..color = accentColor);

    // Three subtle message dots inside the bubble.
    final dotPaint = Paint()..color = haloColor;
    canvas.drawCircle(const Offset(9.2, -11.0), 1.2, dotPaint);
    canvas.drawCircle(const Offset(12.6, -11.0), 1.2, dotPaint);
    canvas.drawCircle(const Offset(16.0, -11.0), 1.2, dotPaint);
  }

  void _paintAnnotate(Canvas canvas) {
    // Pin marker with crisp tip at (0, 0).
    final pinPath = Path()
      ..moveTo(0, 0)
      ..cubicTo(-5.5, -6.5, -7.5, -10.0, -7.5, -13.5)
      ..arcToPoint(const Offset(7.5, -13.5), radius: const Radius.circular(7.5))
      ..cubicTo(7.5, -10.0, 5.5, -6.5, 0, 0)
      ..close();

    canvas.drawPath(
      pinPath,
      Paint()
        ..color = haloColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.8
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawPath(pinPath, Paint()..color = accentColor);
    canvas.drawCircle(const Offset(0, -13.5), 2.6, Paint()..color = haloColor);
  }

  @override
  bool shouldRepaint(covariant CanvasToolCursorPainter oldDelegate) =>
      oldDelegate.positionListenable != positionListenable ||
      oldDelegate.kind != kind ||
      (oldDelegate.rotationRadians - rotationRadians).abs() > 0.001 ||
      oldDelegate.inkColor != inkColor ||
      oldDelegate.haloColor != haloColor ||
      oldDelegate.accentColor != accentColor ||
      oldDelegate.dangerColor != dangerColor;
}
