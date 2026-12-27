import 'dart:collection';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/features/drawing_paper/domain/models/selection_mask.dart';

import 'raster_canvas_engine.dart';

class FloodFillService {
  /// Computes a contiguous color-tolerance region mask starting at [seed] on [surface].
  ///
  /// When [sampleReferenceOnly] is true, pass a surface composited from the
  /// document's `isReference` layers (e.g. lineart layer) to fill cleanly
  /// beneath lineart without leaking into open backgrounds.
  static List<Offset> traceRegionBoundary({
    required RasterSurface surface,
    required Offset seed,
    double tolerance = 32.0,
    int maxVisitedPixels = 250000,
  }) {
    final w = surface.width;
    final h = surface.height;
    final sx = seed.dx.round().clamp(0, w - 1);
    final sy = seed.dy.round().clamp(0, h - 1);
    final target = surface.colorAt(sx, sy);
    final tol = tolerance.clamp(0.0, 255.0);

    final visited = List<bool>.filled(w * h, false);
    final queue = Queue<int>();
    final startIdx = sy * w + sx;
    visited[startIdx] = true;
    queue.add(startIdx);

    var minX = sx;
    var maxX = sx;
    var minY = sy;
    var maxY = sy;
    var count = 0;

    final borderPoints = <Offset>[];
    final targetR = (target.r * 255).round();
    final targetG = (target.g * 255).round();
    final targetB = (target.b * 255).round();
    final targetA = (target.a * 255).round();

    bool matches(int x, int y) {
      final idx = (y * w + x) * 4;
      final dr = (surface.pixels[idx] - targetR).abs();
      final dg = (surface.pixels[idx + 1] - targetG).abs();
      final db = (surface.pixels[idx + 2] - targetB).abs();
      final da = (surface.pixels[idx + 3] - targetA).abs();
      return dr <= tol && dg <= tol && db <= tol && da <= tol;
    }

    while (queue.isNotEmpty && count < maxVisitedPixels) {
      final current = queue.removeFirst();
      final cx = current % w;
      final cy = current ~/ w;
      count++;
      if (cx < minX) minX = cx;
      if (cx > maxX) maxX = cx;
      if (cy < minY) minY = cy;
      if (cy > maxY) maxY = cy;

      var isBoundary = false;
      void tryNeighbor(int nx, int ny) {
        if (nx < 0 || nx >= w || ny < 0 || ny >= h) {
          isBoundary = true;
          return;
        }
        final nIdx = ny * w + nx;
        if (visited[nIdx]) return;
        if (matches(nx, ny)) {
          visited[nIdx] = true;
          queue.add(nIdx);
        } else {
          isBoundary = true;
        }
      }

      tryNeighbor(cx + 1, cy);
      tryNeighbor(cx - 1, cy);
      tryNeighbor(cx, cy + 1);
      tryNeighbor(cx, cy - 1);

      if (isBoundary) {
        borderPoints.add(Offset(cx.toDouble(), cy.toDouble()));
      }
    }

    if (borderPoints.isEmpty) {
      return [
        Offset(minX.toDouble(), minY.toDouble()),
        Offset(maxX.toDouble(), minY.toDouble()),
        Offset(maxX.toDouble(), maxY.toDouble()),
        Offset(minX.toDouble(), maxY.toDouble()),
      ];
    }

    // Order boundary points radially around centroid so Polygon/Path closes cleanly.
    final cx = (minX + maxX) * 0.5;
    final cy = (minY + maxY) * 0.5;
    borderPoints.sort((a, b) {
      final angA = math.atan2(a.dy - cy, a.dx - cx);
      final angB = math.atan2(b.dy - cy, b.dx - cx);
      return angA.compareTo(angB);
    });

    // Subsample evenly for fast vector/selection storage while retaining shape fidelity.
    const maxOutlineVertices = 160;
    if (borderPoints.length <= maxOutlineVertices) return borderPoints;
    final step = borderPoints.length / maxOutlineVertices;
    return List<Offset>.generate(
      maxOutlineVertices,
      (i) => borderPoints[(i * step).floor().clamp(0, borderPoints.length - 1)],
      growable: false,
    );
  }

  /// Creates a real pixel-tolerance [SelectionMask] using Magic Wand flood fill.
  static SelectionMask magicWandSelect({
    required RasterSurface surface,
    required Offset seedPoint,
    required double surfaceScale,
    double tolerance = 32.0,
    double featherRadius = 0.0,
  }) {
    final safeScale = surfaceScale > 0 ? surfaceScale : 1.0;
    final scaledSeed = Offset(
      seedPoint.dx * safeScale,
      seedPoint.dy * safeScale,
    );
    final outline =
        traceRegionBoundary(
              surface: surface,
              seed: scaledSeed,
              tolerance: tolerance,
            )
            .map((p) => Offset(p.dx / safeScale, p.dy / safeScale))
            .toList(growable: false);
    return SelectionMask(
      toolType: SelectionToolType.magicWand,
      outlinePoints: outline,
      boundingBox: SelectionMask.boundsOf(outline),
      featherRadius: featherRadius,
    );
  }

  /// Fills the contiguous region matching [seed] on [sampleSurface] directly
  /// into [targetSurface], optionally honoring [tolerance] and [opacity].
  static int fillRegionPixels({
    required RasterSurface sampleSurface,
    required RasterSurface targetSurface,
    required Offset seed,
    required Color fillColor,
    double tolerance = 32.0,
    double opacity = 1.0,
    int maxPixels = 500000,
  }) {
    final w = math.min(sampleSurface.width, targetSurface.width);
    final h = math.min(sampleSurface.height, targetSurface.height);
    final sx = seed.dx.round().clamp(0, w - 1);
    final sy = seed.dy.round().clamp(0, h - 1);
    final startIdx = (sy * sampleSurface.width + sx) * 4;
    final tr = sampleSurface.pixels[startIdx];
    final tg = sampleSurface.pixels[startIdx + 1];
    final tb = sampleSurface.pixels[startIdx + 2];
    final ta = sampleSurface.pixels[startIdx + 3];
    final tol = tolerance.clamp(0.0, 255.0);

    final visited = List<bool>.filled(w * h, false);
    final queue = Queue<int>();
    visited[sy * w + sx] = true;
    queue.add(sy * w + sx);

    var filled = 0;
    while (queue.isNotEmpty && filled < maxPixels) {
      final current = queue.removeFirst();
      final x = current % w;
      final y = current ~/ w;
      targetSurface.blendColor(x, y, fillColor, opacity: opacity);
      filled++;

      void enqueue(int nx, int ny) {
        if (nx < 0 || nx >= w || ny < 0 || ny >= h) return;
        final nIdx = ny * w + nx;
        if (visited[nIdx]) return;
        final pIdx = (ny * sampleSurface.width + nx) * 4;
        if ((sampleSurface.pixels[pIdx] - tr).abs() <= tol &&
            (sampleSurface.pixels[pIdx + 1] - tg).abs() <= tol &&
            (sampleSurface.pixels[pIdx + 2] - tb).abs() <= tol &&
            (sampleSurface.pixels[pIdx + 3] - ta).abs() <= tol) {
          visited[nIdx] = true;
          queue.add(nIdx);
        }
      }

      enqueue(x + 1, y);
      enqueue(x - 1, y);
      enqueue(x, y + 1);
      enqueue(x, y - 1);
    }
    return filled;
  }

  /// Legacy stroke-based flood fill fallback for vector/preview compatibility.
  static DrawingStroke createFilledAreaStroke({
    required Offset seedPoint,
    required Color fillColor,
    required Size canvasSize,
    required List<DrawingStroke> existingStrokes,
    double tolerance = 32.0,
    RasterSurface? sampleSurface,
    double surfaceScale = 1.0,
  }) {
    if (sampleSurface != null) {
      final safeScale = surfaceScale > 0 ? surfaceScale : 1.0;
      final boundary = traceRegionBoundary(
        surface: sampleSurface,
        seed: Offset(seedPoint.dx * safeScale, seedPoint.dy * safeScale),
        tolerance: tolerance,
      );
      final now = DateTime.now().millisecondsSinceEpoch;
      return DrawingStroke(
        id: 'fill_${DateTime.now().microsecondsSinceEpoch}',
        brush: StudioBrushCategory.bucketFill,
        color: fillColor,
        size: 4.0,
        opacity: 1.0,
        points: boundary
            .map(
              (p) => DrawingStrokePoint(
                x: (p.dx / safeScale).clamp(0.0, canvasSize.width),
                y: (p.dy / safeScale).clamp(0.0, canvasSize.height),
                pressure: 1.0,
                timestamp: now,
              ),
            )
            .toList(growable: false),
        blendMode: BlendMode.srcOver,
      );
    }

    const radius = 60.0;
    final List<DrawingStrokePoint> polygonPoints = [];
    const steps = 36;
    final now = DateTime.now().millisecondsSinceEpoch;
    for (int i = 0; i <= steps; i++) {
      final angle = (2 * math.pi * i) / steps;
      final px = (seedPoint.dx + math.cos(angle) * radius).clamp(
        0.0,
        canvasSize.width,
      );
      final py = (seedPoint.dy + math.sin(angle) * radius).clamp(
        0.0,
        canvasSize.height,
      );
      polygonPoints.add(
        DrawingStrokePoint(x: px, y: py, pressure: 1.0, timestamp: now),
      );
    }

    return DrawingStroke(
      id: 'fill_${DateTime.now().microsecondsSinceEpoch}',
      brush: StudioBrushCategory.bucketFill,
      color: fillColor,
      size: radius * 2,
      opacity: 1.0,
      points: polygonPoints,
      blendMode: BlendMode.srcOver,
    );
  }

  /// Creates a lasso area fill stroke from freehand outline points.
  static DrawingStroke createLassoFilledStroke({
    required List<Offset> lassoPoints,
    required Color fillColor,
    double opacity = 1.0,
  }) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final strokePoints = lassoPoints
        .map(
          (p) => DrawingStrokePoint(
            x: p.dx,
            y: p.dy,
            pressure: 1.0,
            timestamp: now,
          ),
        )
        .toList();

    return DrawingStroke(
      id: 'lasso_fill_${DateTime.now().microsecondsSinceEpoch}',
      brush: StudioBrushCategory.lassoFill,
      color: fillColor,
      size: 4.0,
      opacity: opacity,
      points: strokePoints,
      blendMode: BlendMode.srcOver,
    );
  }
}
