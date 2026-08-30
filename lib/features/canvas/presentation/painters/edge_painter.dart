import 'dart:math';
import 'package:flutter/material.dart';
import 'package:varian/domain/models/connector_edge.dart';
import 'grid_painter.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/utils/connector_router.dart';

class EdgePainter {
  static void paint(
    Canvas canvas,
    CanvasEdge edge,
    Map<String, CanvasNode> nodeMap, {
    bool isSelected = false,
    double zoom = 1.0,
    CanvasRenderTokens renderTokens = CanvasRenderTokens.dark,
  }) {
    final source = nodeMap[edge.sourceNodeId];
    final target = nodeMap[edge.targetNodeId];
    if (source == null || target == null) return;
    if (!source.visible || !target.visible) return;

    final start = ConnectorRouter.getAnchorPoint(source, edge.sourceAnchor);
    final end = ConnectorRouter.getAnchorPoint(target, edge.targetAnchor);

    final path = ConnectorRouter.routeEdge(
      start,
      edge.sourceAnchor,
      end,
      edge.targetAnchor,
      edge.routing,
    );

    // If selected, draw luminous selection glow & anchor points
    if (isSelected) {
      final selectionGlow = Paint()
        ..color = renderTokens.selection.withValues(alpha: 0.38)
        ..style = PaintingStyle.stroke
        ..strokeWidth = max(6.0, edge.strokeWidth + 6.0) / zoom
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      canvas.drawPath(path, selectionGlow);

      final anchorFill = Paint()..color = renderTokens.handle;
      final anchorStroke = Paint()
        ..color = renderTokens.selection
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5 / zoom;
      final handleRadius = 4.0 / zoom;

      canvas.drawCircle(start, handleRadius, anchorFill);
      canvas.drawCircle(start, handleRadius, anchorStroke);
      canvas.drawCircle(end, handleRadius, anchorFill);
      canvas.drawCircle(end, handleRadius, anchorStroke);
    }

    final linePaint = Paint()
      ..color = edge.strokeColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = edge.strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    if (edge.strokeStyle == StrokeStyle.dashed) {
      _drawDashedPath(canvas, path, linePaint, dashWidth: 6, dashSpace: 4);
    } else if (edge.strokeStyle == StrokeStyle.dotted) {
      _drawDashedPath(canvas, path, linePaint, dashWidth: 2, dashSpace: 3);
    } else {
      canvas.drawPath(path, linePaint);
    }

    // Determine angles for markers based on anchor direction
    double getAnchorAngle(AnchorPosition anchor, bool isOutward) {
      double a;
      switch (anchor) {
        case AnchorPosition.top:
          a = -pi / 2;
          break;
        case AnchorPosition.right:
          a = 0;
          break;
        case AnchorPosition.bottom:
          a = pi / 2;
          break;
        case AnchorPosition.left:
          a = pi;
          break;
      }
      return isOutward ? a : a + pi;
    }

    _paintMarker(
      canvas,
      start,
      getAnchorAngle(edge.sourceAnchor, false),
      edge.startMarker,
      edge.strokeColor,
      edge.strokeWidth,
    );
    _paintMarker(
      canvas,
      end,
      getAnchorAngle(edge.targetAnchor, true),
      edge.endMarker,
      edge.strokeColor,
      edge.strokeWidth,
    );

    if (edge.label != null && edge.label!.isNotEmpty) {
      _paintLabel(canvas, (start + end) / 2, edge.label!);
    }
  }

  static void _paintMarker(
    Canvas canvas,
    Offset point,
    double angle,
    LineMarker marker,
    Color color,
    double strokeWidth,
  ) {
    if (marker == LineMarker.none) return;
    final double size = max(8.0, strokeWidth * 3.5);
    final fillPaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    if (marker == LineMarker.arrow) {
      final arrowPath = Path()
        ..moveTo(point.dx, point.dy)
        ..lineTo(
          point.dx - size * cos(angle - pi / 6.5),
          point.dy - size * sin(angle - pi / 6.5),
        )
        ..lineTo(
          point.dx - size * 0.75 * cos(angle),
          point.dy - size * 0.75 * sin(angle),
        )
        ..lineTo(
          point.dx - size * cos(angle + pi / 6.5),
          point.dy - size * sin(angle + pi / 6.5),
        )
        ..close();
      canvas.drawPath(arrowPath, fillPaint);
    } else if (marker == LineMarker.circle) {
      canvas.drawCircle(point, size * 0.4, fillPaint);
    } else if (marker == LineMarker.diamond) {
      final dP = Path()
        ..moveTo(point.dx, point.dy)
        ..lineTo(
          point.dx - size * 0.6 * cos(angle - pi / 4),
          point.dy - size * 0.6 * sin(angle - pi / 4),
        )
        ..lineTo(point.dx - size * cos(angle), point.dy - size * sin(angle))
        ..lineTo(
          point.dx - size * 0.6 * cos(angle + pi / 4),
          point.dy - size * 0.6 * sin(angle + pi / 4),
        )
        ..close();
      canvas.drawPath(dP, fillPaint);
    }
  }

  static void _drawDashedPath(
    Canvas canvas,
    Path path,
    Paint paint, {
    double dashWidth = 6.0,
    double dashSpace = 4.0,
  }) {
    for (final metric in path.computeMetrics()) {
      double distance = 0.0;
      while (distance < metric.length) {
        final len = min(dashWidth, metric.length - distance);
        final extract = metric.extractPath(distance, distance + len);
        canvas.drawPath(extract, paint);
        distance += dashWidth + dashSpace;
      }
    }
  }

  static void _paintLabel(Canvas canvas, Offset center, String text) {
    final textSpan = TextSpan(
      text: text,
      style: const TextStyle(
        color: Colors.white,
        fontSize: 11,
        fontWeight: FontWeight.w600,
      ),
    );
    final tp = TextPainter(text: textSpan, textDirection: TextDirection.ltr)
      ..layout();

    final bgRect = Rect.fromCenter(
      center: center,
      width: tp.width + 12,
      height: tp.height + 6,
    );

    final bgPaint = Paint()
      ..color = const Color(0xFF1E293B)
      ..style = PaintingStyle.fill;
    final borderPaint = Paint()
      ..color = const Color(0xFF475569)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    canvas.drawRRect(
      RRect.fromRectAndRadius(bgRect, const Radius.circular(4)),
      bgPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(bgRect, const Radius.circular(4)),
      borderPaint,
    );

    tp.paint(
      canvas,
      Offset(center.dx - tp.width / 2, center.dy - tp.height / 2),
    );
  }
}
