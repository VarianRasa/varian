import 'dart:math';
import 'package:flutter/material.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/domain/models/connector_edge.dart';
import 'grid_painter.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/utils/connector_router.dart';
import 'package:varian/features/canvas/utils/hit_tester.dart';
import 'package:varian/features/canvas/domain/text_on_path.dart';
import 'arrowhead_painter.dart';

class EdgePainter {
  static void paint(
    Canvas canvas,
    CanvasEdge edge,
    Map<String, CanvasNode> nodeMap, {
    bool isSelected = false,
    double zoom = 1.0,
    CanvasRenderTokens renderTokens = CanvasRenderTokens.dark,
  }) {
    final geom = ConnectorRouter.resolvedGeometry(edge, nodeMap);
    if (geom == null) return;
    final source = edge.sourceNodeId == null
        ? null
        : nodeMap[edge.sourceNodeId];
    final target = edge.targetNodeId == null
        ? null
        : nodeMap[edge.targetNodeId];
    if (source != null && !source.visible) return;
    if (target != null && !target.visible) return;

    final points = geom.clippedPoints;
    final path = geom.clippedPath;
    final startHasDirectionalMarker =
        edge.startMarker == LineMarker.arrow ||
        edge.startMarker == LineMarker.diamond ||
        edge.startMarker == LineMarker.square;
    final endHasDirectionalMarker =
        edge.endMarker == LineMarker.arrow ||
        edge.endMarker == LineMarker.diamond ||
        edge.endMarker == LineMarker.square;
    final markerInset = ArrowheadPainter.shaftInsetForStrokeWidth(
      edge.strokeWidth,
    );
    final shaftPath = ArrowheadPainter.trimShaft(
      path,
      startInset: startHasDirectionalMarker ? markerInset : 0,
      endInset: endHasDirectionalMarker ? markerInset : 0,
    );

    final safeZoom = zoom.isFinite && zoom > 0 ? zoom : 1.0;
    final isLightCanvas = renderTokens.canvas.computeLuminance() > 0.5;
    if (isSelected) {
      final selectionGlow = Paint()
        ..color = renderTokens.selection.withValues(alpha: 0.25)
        ..style = PaintingStyle.stroke
        ..strokeWidth = (edge.strokeWidth + 2.5 / safeZoom)
        ..strokeCap = startHasDirectionalMarker || endHasDirectionalMarker
            ? StrokeCap.butt
            : StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      canvas.drawPath(path, selectionGlow);
    }

    // Soft atmospheric fiber-optic halo hugging the connector curve.
    final haloPaint = Paint()
      ..color = edge.strokeColor.withValues(alpha: isLightCanvas ? 0.18 : 0.24)
      ..style = PaintingStyle.stroke
      ..strokeWidth = max(4.2, edge.strokeWidth * 3.6)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..maskFilter = MaskFilter.blur(
        BlurStyle.normal,
        max(2.4, edge.strokeWidth * 1.45),
      );
    canvas.drawPath(shaftPath, haloPaint);

    // Optical light-pipe gradient: vivid at both ports, airy across the middle.
    final midColor = Color.lerp(
      edge.strokeColor,
      isLightCanvas ? const Color(0xFF93C5FD) : Colors.white,
      isLightCanvas ? 0.28 : 0.14,
    )!;
    final span = (points.last - points.first).distance;
    final linePaint = Paint()
      ..color = edge.strokeColor
      ..shader = edge.strokeStyle == StrokeStyle.solid && span > 4.0
          ? LinearGradient(
              colors: [
                edge.strokeColor.withValues(alpha: 0.94),
                midColor.withValues(alpha: isLightCanvas ? 0.56 : 0.62),
                edge.strokeColor.withValues(alpha: 0.96),
              ],
              stops: const [0.0, 0.5, 1.0],
            ).createShader(
              Rect.fromPoints(points.first, points.last).inflate(1.0),
            )
          : null
      ..style = PaintingStyle.stroke
      ..strokeWidth = edge.strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    if (edge.strokeStyle == StrokeStyle.dashed) {
      _drawDashedPath(canvas, shaftPath, linePaint, dashWidth: 6, dashSpace: 4);
    } else if (edge.strokeStyle == StrokeStyle.dotted) {
      _drawDashedPath(canvas, shaftPath, linePaint, dashWidth: 2, dashSpace: 3);
    } else if (edge.strokeStyle == StrokeStyle.draw) {
      canvas.drawPath(shaftPath, linePaint);
      canvas.drawPath(
        shaftPath.shift(const Offset(0.8, -0.7)),
        Paint()
          ..color = linePaint.color.withValues(alpha: linePaint.color.a * 0.45)
          ..style = PaintingStyle.stroke
          ..strokeWidth = max(0.8, linePaint.strokeWidth * 0.65)
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    } else {
      canvas.drawPath(shaftPath, linePaint);
      // Hairline specular core filament along solid fiber-optic shafts.
      canvas.drawPath(
        shaftPath,
        Paint()
          ..color = Colors.white.withValues(alpha: isLightCanvas ? 0.36 : 0.44)
          ..style = PaintingStyle.stroke
          ..strokeWidth = max(0.55, edge.strokeWidth * 0.42)
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }

    final fallbackStartAngle = _segmentAngle(points.first, points[1]);
    final fallbackEndAngle = _segmentAngle(
      points.last,
      points[points.length - 2],
    );
    final bool useCurveTangent =
        edge.routing == ConnectorRouting.curved && points.length >= 2;
    final startAngle = useCurveTangent
        ? ConnectorRouter.endpointAngle(
            path,
            isStart: true,
            fallback: fallbackStartAngle,
          )
        : fallbackStartAngle;
    final endAngle = useCurveTangent
        ? ConnectorRouter.endpointAngle(
            path,
            isStart: false,
            fallback: fallbackEndAngle,
          )
        : fallbackEndAngle;
    if (edge.startMarker == LineMarker.none &&
        edge.endMarker == LineMarker.arrow &&
        source != null) {
      ArrowheadPainter.paintSourcePort(
        canvas,
        point: points.first,
        color: edge.strokeColor,
        strokeWidth: edge.strokeWidth,
      );
    } else {
      paintLineMarker(
        canvas,
        points.first,
        startAngle,
        edge.startMarker,
        edge.strokeColor,
        edge.strokeWidth,
      );
    }
    paintLineMarker(
      canvas,
      points.last,
      endAngle,
      edge.endMarker,
      edge.strokeColor,
      edge.strokeWidth,
    );

    if (edge.label != null && edge.label!.isNotEmpty) {
      _paintLabelOnPath(
        canvas,
        path,
        edge.label!,
        edge.normalizedLabelPosition,
        edge.labelNormalOffset,
        renderTokens: renderTokens,
      );
    }
  }

  static void paintControls(
    Canvas canvas,
    CanvasEdge edge,
    Map<String, CanvasNode> nodeMap, {
    double zoom = 1.0,
    CanvasRenderTokens renderTokens = CanvasRenderTokens.dark,
  }) {
    final geom = ConnectorRouter.resolvedGeometry(edge, nodeMap);
    if (geom == null) return;
    final points = geom.logicalPoints;

    final safeZoom = zoom.isFinite && zoom > 0 ? zoom : 1.0;
    final handleRadius =
        CanvasSelectionGeometry.selectionHandleRadius / safeZoom;
    final handleFill = Paint()
      ..color = renderTokens.handle
      ..style = PaintingStyle.fill;
    final handleStroke = Paint()
      ..color = renderTokens.selection
      ..style = PaintingStyle.stroke
      ..strokeWidth =
          CanvasSelectionGeometry.selectionHandleStrokeWidth / safeZoom;

    if (geom.sourceClipped) {
      _paintDottedStub(
        canvas,
        geom.logicalStart,
        geom.clippedStart,
        zoom: zoom,
        color: renderTokens.selection.withValues(alpha: 0.72),
      );
    }
    if (geom.targetClipped) {
      _paintDottedStub(
        canvas,
        geom.logicalEnd,
        geom.clippedEnd,
        zoom: zoom,
        color: renderTokens.selection.withValues(alpha: 0.72),
      );
    }

    for (final point in [geom.logicalStart, geom.logicalEnd]) {
      canvas.drawCircle(point, handleRadius, handleFill);
      canvas.drawCircle(point, handleRadius, handleStroke);
    }

    if (edge.waypoints.isEmpty &&
        (edge.routing == ConnectorRouting.straight ||
            edge.routing == ConnectorRouting.curved)) {
      final midpoint = ConnectorRouter.pointOnPath(geom.clippedPath, 0.5);
      if (midpoint != null) {
        final midRadius =
            (CanvasSelectionGeometry.selectionHandleRadius - 0.3) / safeZoom;
        canvas.drawCircle(midpoint, midRadius, handleFill);
        canvas.drawCircle(midpoint, midRadius, handleStroke);
      }
    }
    for (final point in points.skip(1).take(points.length - 2)) {
      final waypointRect = Rect.fromCenter(
        center: point,
        width: handleRadius * 1.8,
        height: handleRadius * 1.8,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          waypointRect,
          Radius.circular(handleRadius * 0.35),
        ),
        handleFill,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          waypointRect,
          Radius.circular(handleRadius * 0.35),
        ),
        handleStroke,
      );
    }

    final labelHandle = ConnectorRouter.labelHandlePointForEdge(edge, nodeMap);
    if (labelHandle != null) {
      final projection = ConnectorRouter.projectPointToEdgePath(
        edge,
        nodeMap,
        labelHandle,
      );
      final path = ConnectorRouter.pathForEdge(edge, nodeMap);
      final anchor = projection == null || path == null
          ? null
          : ConnectorRouter.pointOnPath(
              path,
              projection.distanceAlong / projection.pathLength,
            );
      if (anchor != null) {
        canvas.drawLine(
          anchor,
          labelHandle,
          Paint()
            ..color = renderTokens.info.withValues(alpha: 0.75)
            ..strokeWidth =
                CanvasSelectionGeometry.selectionOutlineStrokeWidth / safeZoom,
        );
      }
      final labelHandleFill = Paint()
        ..color = renderTokens.info
        ..style = PaintingStyle.fill;
      final labelHandleStroke = Paint()
        ..color = renderTokens.handle
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0 / safeZoom;
      canvas.drawCircle(labelHandle, handleRadius, labelHandleFill);
      canvas.drawCircle(labelHandle, handleRadius, labelHandleStroke);
    }

    if (edge.routing != ConnectorRouting.orthogonal) return;
    final segmentPaint = Paint()
      ..color = renderTokens.selection.withValues(alpha: 0.9)
      ..style = PaintingStyle.stroke
      ..strokeWidth =
          CanvasSelectionGeometry.selectionOutlineStrokeWidth / safeZoom
      ..strokeCap = StrokeCap.round;
    for (var index = 0; index < points.length - 1; index++) {
      final start = points[index];
      final end = points[index + 1];
      if ((end - start).distance < 32) continue;
      for (final guide in ConnectorRouter.segmentHandleGuides(
        start,
        end,
        length: 20.0 / zoom,
        separation: 6.0 / zoom,
      )) {
        canvas.drawLine(guide.$1, guide.$2, segmentPaint);
      }
    }

    for (final corner in ConnectorRouter.rightAngleCorners(
      points,
      minSegmentLength: 8.0 / zoom,
    )) {
      _paintRightAngleTrigger(
        canvas,
        corner.$1,
        corner.$2,
        corner.$3,
        zoom,
        renderTokens,
      );
    }
  }

  static void _paintDottedStub(
    Canvas canvas,
    Offset start,
    Offset end, {
    required double zoom,
    required Color color,
  }) {
    final delta = end - start;
    final len = delta.distance;
    if (len < 1.0) return;
    final dir = delta / len;
    final step = 4.5 / zoom;
    final radius = 1.1 / zoom;
    final dotPaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    for (var d = 0.0; d <= len; d += step) {
      canvas.drawCircle(start + dir * d, radius, dotPaint);
    }
  }

  static void _paintRightAngleTrigger(
    Canvas canvas,
    Offset previous,
    Offset corner,
    Offset next,
    double zoom,
    CanvasRenderTokens renderTokens,
  ) {
    final incomingLength = (previous - corner).distance;
    final outgoingLength = (next - corner).distance;
    final armLength = min(
      10.0 / zoom,
      min(incomingLength, outgoingLength) / 3.0,
    );
    if (!armLength.isFinite || armLength <= 0) return;

    final incoming = (previous - corner) / incomingLength;
    final outgoing = (next - corner) / outgoingLength;
    final first = corner + incoming * armLength;
    final middle = first + outgoing * armLength;
    final last = corner + outgoing * armLength;

    final glowPaint = Paint()
      ..color = renderTokens.success.withValues(alpha: 0.28)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5.0 / zoom
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final markerPaint = Paint()
      ..color = renderTokens.success
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0 / zoom
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    canvas.drawLine(first, middle, glowPaint);
    canvas.drawLine(middle, last, glowPaint);
    canvas.drawLine(first, middle, markerPaint);
    canvas.drawLine(middle, last, markerPaint);
  }

  static double _segmentAngle(Offset from, Offset to) {
    final delta = from - to;
    if (delta.distance == 0) return 0;
    return atan2(delta.dy, delta.dx);
  }

  /// Paints a directional endpoint [marker] at [point] oriented along [angle].
  static void paintLineMarker(
    Canvas canvas,
    Offset point,
    double angle,
    LineMarker marker,
    Color color,
    double strokeWidth,
  ) {
    if (marker == LineMarker.none || strokeWidth <= 0) return;
    final double size = max(8.0, strokeWidth * 3.5);
    final fillPaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    if (marker == LineMarker.arrow) {
      ArrowheadPainter.paint(
        canvas,
        tip: point,
        angle: angle,
        color: color,
        strokeWidth: strokeWidth,
      );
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
    } else if (marker == LineMarker.square) {
      final side = size * 0.8;
      canvas.save();
      canvas.translate(point.dx, point.dy);
      canvas.rotate(angle);
      canvas.drawRect(Rect.fromLTWH(-side, -side * 0.5, side, side), fillPaint);
      canvas.restore();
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

  static void _paintLabelOnPath(
    Canvas canvas,
    Path path,
    String text,
    double labelPosition,
    double labelNormalOffset, {
    CanvasRenderTokens renderTokens = CanvasRenderTokens.dark,
  }) {
    final anchor = TextOnPathLayout.horizontalAnchor(
      path: path,
      position: labelPosition,
      normalOffset: labelNormalOffset,
    );
    if (anchor == null) return;
    final labelColor = ensureWcagTextContrast(
      renderTokens.text,
      renderTokens.canvas,
    );
    final style = TextStyle(
      color: labelColor,
      fontSize: 11,
      fontWeight: FontWeight.w600,
    );
    final painter = TextPainter(
      text: TextSpan(text: text.replaceAll('\n', ' '), style: style),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    final textTopLeft = anchor - Offset(painter.width / 2, painter.height / 2);
    final pillRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        textTopLeft.dx - 6,
        textTopLeft.dy - 2,
        painter.width + 12,
        painter.height + 4,
      ),
      const Radius.circular(4),
    );
    canvas.drawRRect(
      pillRect,
      Paint()..color = renderTokens.canvas.withValues(alpha: 0.92),
    );
    painter.paint(canvas, textTopLeft);
  }
}
