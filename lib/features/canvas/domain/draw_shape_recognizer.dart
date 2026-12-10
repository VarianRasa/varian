import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../../../domain/models/node.dart';
import '../../../domain/models/node_payload.dart';

/// Geometric snap recognizer for freehand Draw strokes when Auto-Shape Snap is enabled.
///
/// Recognizes straight lines ([NodeType.line]), circles/ovals ([NodeType.ellipse]),
/// and boxes ([NodeType.rectangle]). Returns `null` when the stroke looks like a
/// freeform sketch or curve so callers preserve the original [DrawingPayload].
class DrawShapeRecognizer {
  const DrawShapeRecognizer._();

  static CanvasNode? recognize(
    List<Offset> worldPoints, {
    required Color strokeColor,
    required double strokeWidth,
    double opacity = 1.0,
    String? id,
  }) {
    if (worldPoints.length < 2) return null;

    var minX = worldPoints.first.dx;
    var maxX = minX;
    var minY = worldPoints.first.dy;
    var maxY = minY;
    var pathLength = 0.0;

    for (var i = 0; i < worldPoints.length; i++) {
      final p = worldPoints[i];
      if (p.dx < minX) minX = p.dx;
      if (p.dx > maxX) maxX = p.dx;
      if (p.dy < minY) minY = p.dy;
      if (p.dy > maxY) maxY = p.dy;
      if (i > 0) {
        pathLength += (p - worldPoints[i - 1]).distance;
      }
    }

    final width = maxX - minX;
    final height = maxY - minY;
    final diag = math.sqrt(width * width + height * height);
    if (diag < 24.0) return null;

    final pFirst = worldPoints.first;
    final pLast = worldPoints.last;
    final endToEndDist = (pLast - pFirst).distance;
    final resolvedStroke = opacity >= 0.99
        ? strokeColor
        : strokeColor.withValues(
            alpha: (strokeColor.a * opacity).clamp(0.1, 1.0),
          );
    final nodeId = id ?? const Uuid().v4();

    // 1. Straight line detection.
    if (endToEndDist >= 28.0 &&
        endToEndDist >= diag * 0.72 &&
        pathLength <= endToEndDist * 1.18) {
      var maxDev = 0.0;
      for (final p in worldPoints) {
        final dev = _pointToSegmentDistance(p, pFirst, pLast);
        if (dev > maxDev) maxDev = dev;
      }
      if (maxDev <= math.max(8.0, endToEndDist * 0.085)) {
        final lineMinX = math.min(pFirst.dx, pLast.dx);
        final lineMinY = math.min(pFirst.dy, pLast.dy);
        final rawW = (pLast.dx - pFirst.dx).abs();
        final rawH = (pLast.dy - pFirst.dy).abs();
        final nodeW = rawW.clamp(20.0, double.infinity);
        final nodeH = rawH.clamp(20.0, double.infinity);
        final sxRatio = rawW < 1.0 ? 0.0 : (pFirst.dx <= pLast.dx ? 0.0 : 1.0);
        final syRatio = rawH < 1.0 ? 0.0 : (pFirst.dy <= pLast.dy ? 0.0 : 1.0);
        final exRatio = rawW < 1.0 ? 0.0 : (pFirst.dx <= pLast.dx ? 1.0 : 0.0);
        final eyRatio = rawH < 1.0 ? 0.0 : (pFirst.dy <= pLast.dy ? 1.0 : 0.0);

        return CanvasNode(
          id: nodeId,
          type: NodeType.line,
          x: lineMinX,
          y: lineMinY,
          width: nodeW,
          height: nodeH,
          payload: ShapePayload(
            stroke: resolvedStroke,
            strokeWidth: strokeWidth.clamp(1.0, 24.0),
            labelColor: resolvedStroke,
            startXRatio: sxRatio,
            startYRatio: syRatio,
            endXRatio: exRatio,
            endYRatio: eyRatio,
            endMarker: LineMarker.none,
          ),
        );
      }
    }

    // 2. Closed geometric shape detection (ellipse or rectangle).
    if (worldPoints.length < 8 || width < 20.0 || height < 20.0) {
      return null;
    }
    final isClosedEnough = endToEndDist <= math.max(28.0, diag * 0.38);
    if (!isClosedEnough || pathLength < (width + height) * 1.25) {
      return null;
    }

    final cx = minX + width / 2.0;
    final cy = minY + height / 2.0;
    final rx = width / 2.0;
    final ry = height / 2.0;

    var ellipseErrSum = 0.0;
    var rectErrSum = 0.0;
    for (final p in worldPoints) {
      final nx = (p.dx - cx) / rx;
      final ny = (p.dy - cy) / ry;
      final r = math.sqrt(nx * nx + ny * ny);
      ellipseErrSum += (r - 1.0).abs();

      final dEdge = math.min((1.0 - nx.abs()).abs(), (1.0 - ny.abs()).abs());
      rectErrSum += dEdge;
    }

    final ellipseErr = ellipseErrSum / worldPoints.length;
    final rectErr = rectErrSum / worldPoints.length;

    if (ellipseErr < rectErr && ellipseErr <= 0.24) {
      // Snap nearly circular ovals to true circles for clean diagrams/wireframes.
      final ratio = width / height;
      final snapToCircle = ratio >= 0.85 && ratio <= 1.18;
      final finalW = snapToCircle ? (width + height) / 2.0 : width;
      final finalH = snapToCircle ? finalW : height;
      return CanvasNode(
        id: nodeId,
        type: NodeType.ellipse,
        x: cx - finalW / 2.0,
        y: cy - finalH / 2.0,
        width: finalW,
        height: finalH,
        payload: ShapePayload(
          fill: Colors.transparent,
          fillOpacity: 0.0,
          stroke: resolvedStroke,
          strokeWidth: strokeWidth.clamp(1.0, 24.0),
          labelColor: resolvedStroke,
        ),
      );
    }

    if (rectErr <= 0.22) {
      return CanvasNode(
        id: nodeId,
        type: NodeType.rectangle,
        x: minX,
        y: minY,
        width: width,
        height: height,
        payload: ShapePayload(
          fill: Colors.transparent,
          fillOpacity: 0.0,
          stroke: resolvedStroke,
          strokeWidth: strokeWidth.clamp(1.0, 24.0),
          labelColor: resolvedStroke,
          cornerRadius: 6.0,
        ),
      );
    }

    return null;
  }

  static double _pointToSegmentDistance(Offset p, Offset a, Offset b) {
    final ab = b - a;
    final lenSq = ab.dx * ab.dx + ab.dy * ab.dy;
    if (lenSq <= 1e-6) return (p - a).distance;
    final t = ((p.dx - a.dx) * ab.dx + (p.dy - a.dy) * ab.dy) / lenSq;
    final clampedT = t.clamp(0.0, 1.0);
    final proj = Offset(a.dx + clampedT * ab.dx, a.dy + clampedT * ab.dy);
    return (p - proj).distance;
  }
}
