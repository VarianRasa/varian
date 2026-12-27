import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';

import 'raster_canvas_engine.dart';

enum LiquifyBrushMode {
  push('Push'),
  twirl('Twirl'),
  pinch('Pinch'),
  expand('Expand'),
  reconstruct('Restore');

  final String label;
  const LiquifyBrushMode(this.label);
}

/// Interactive on-canvas Liquify brush kernels and Perspective / 3x3 Mesh Warp
/// stroke & layer transforms.
abstract final class TransformWarpService {
  /// Applies one interactive Liquify brush dab in place on [surface], using
  /// [originalSnapshot] when [mode] is [LiquifyBrushMode.reconstruct].
  static RasterSurface applyLiquifyDab(
    RasterSurface surface, {
    required LiquifyBrushMode mode,
    required Offset center,
    required Offset delta,
    required double radius,
    double strength = 0.65,
    RasterSurface? originalSnapshot,
  }) {
    final out = surface.clone();
    final r = math.max(2.0, radius);
    final rSq = r * r;
    final w = surface.width;
    final h = surface.height;
    final minX = (center.dx - r).floor().clamp(0, w - 1);
    final maxX = (center.dx + r).ceil().clamp(0, w - 1);
    final minY = (center.dy - r).floor().clamp(0, h - 1);
    final maxY = (center.dy + r).ceil().clamp(0, h - 1);
    final s = strength.clamp(0.05, 1.0);

    for (int y = minY; y <= maxY; y++) {
      for (int x = minX; x <= maxX; x++) {
        final dx = x - center.dx;
        final dy = y - center.dy;
        final dSq = dx * dx + dy * dy;
        if (dSq >= rSq) continue;
        final dist = math.sqrt(dSq);
        final falloff = 1.0 - dist / r;
        final weight = falloff * falloff * s;

        if (mode == LiquifyBrushMode.reconstruct && originalSnapshot != null) {
          final orig = originalSnapshot.colorAt(x, y);
          final curr = surface.colorAt(x, y);
          out.setColor(x, y, Color.lerp(curr, orig, weight) ?? curr);
          continue;
        }

        double sx = x.toDouble();
        double sy = y.toDouble();
        switch (mode) {
          case LiquifyBrushMode.push:
            sx = x - delta.dx * weight;
            sy = y - delta.dy * weight;
          case LiquifyBrushMode.twirl:
            final angle = weight * 0.65;
            final c = math.cos(angle);
            final sn = math.sin(angle);
            sx = center.dx + dx * c - dy * sn;
            sy = center.dy + dx * sn + dy * c;
          case LiquifyBrushMode.pinch:
            final scale = 1.0 + weight * 0.45;
            sx = center.dx + dx * scale;
            sy = center.dy + dy * scale;
          case LiquifyBrushMode.expand:
            final scale = (1.0 - weight * 0.40).clamp(0.25, 1.0);
            sx = center.dx + dx * scale;
            sy = center.dy + dy * scale;
          case LiquifyBrushMode.reconstruct:
            break;
        }
        out.setColor(
          x,
          y,
          _sampleBilinear(
            surface,
            sx.clamp(0.0, (w - 1).toDouble()),
            sy.clamp(0.0, (h - 1).toDouble()),
          ),
        );
      }
    }
    return out;
  }

  /// Creates the initial 4-corner cage for [bounds] (TL, TR, BR, BL).
  static List<Offset> quadCageFor(Rect bounds) => [
    bounds.topLeft,
    bounds.topRight,
    bounds.bottomRight,
    bounds.bottomLeft,
  ];

  /// Creates an initial 3x3 control mesh (9 points, row-major) for [bounds].
  static List<Offset> mesh3x3For(Rect bounds) {
    final pts = <Offset>[];
    for (int r = 0; r < 3; r++) {
      final v = r / 2.0;
      for (int c = 0; c < 3; c++) {
        final u = c / 2.0;
        pts.add(
          Offset(
            bounds.left + u * bounds.width,
            bounds.top + v * bounds.height,
          ),
        );
      }
    }
    return pts;
  }

  /// Maps normalized coordinates `(u, v)` in `[0, 1]^2` through a 4-corner quad
  /// (`[TL, TR, BR, BL]`) using bilinear perspective interpolation.
  static Offset mapQuadPoint(double u, double v, List<Offset> quad) {
    final top = Offset.lerp(quad[0], quad[1], u)!;
    final bottom = Offset.lerp(quad[3], quad[2], u)!;
    return Offset.lerp(top, bottom, v)!;
  }

  /// Maps normalized `(u, v)` in `[0, 1]^2` through a 3x3 quadratic Bezier
  /// tensor-product patch (`9` control points row-major).
  static Offset mapMesh3x3Point(double u, double v, List<Offset> mesh) {
    final bu0 = (1 - u) * (1 - u);
    final bu1 = 2 * (1 - u) * u;
    final bu2 = u * u;
    final bv0 = (1 - v) * (1 - v);
    final bv1 = 2 * (1 - v) * v;
    final bv2 = v * v;
    final bu = [bu0, bu1, bu2];
    final bv = [bv0, bv1, bv2];
    var x = 0.0;
    var y = 0.0;
    for (int r = 0; r < 3; r++) {
      for (int c = 0; c < 3; c++) {
        final w = bv[r] * bu[c];
        final p = mesh[r * 3 + c];
        x += p.dx * w;
        y += p.dy * w;
      }
    }
    return Offset(x, y);
  }

  /// Applies a 4-corner quad or 3x3 mesh warp across every stroke point in [layer]
  /// relative to [sourceBounds].
  static DrawingLayer warpLayer(
    DrawingLayer layer, {
    required Rect sourceBounds,
    required List<Offset> cagePoints,
    required bool isMesh,
  }) {
    final safeW = math.max(1.0, sourceBounds.width);
    final safeH = math.max(1.0, sourceBounds.height);

    Offset mapOffset(Offset pt) {
      final u = ((pt.dx - sourceBounds.left) / safeW).clamp(-0.5, 1.5);
      final v = ((pt.dy - sourceBounds.top) / safeH).clamp(-0.5, 1.5);
      if (isMesh && cagePoints.length == 9) {
        return mapMesh3x3Point(u, v, cagePoints);
      }
      if (cagePoints.length >= 4) {
        return mapQuadPoint(u, v, cagePoints);
      }
      return pt;
    }

    final warpedStrokes = layer.strokes
        .map(
          (s) => s.copyWith(
            points: s.points
                .map((p) {
                  final mapped = mapOffset(p.offset);
                  return p.copyWith(x: mapped.dx, y: mapped.dy);
                })
                .toList(growable: false),
          ),
        )
        .toList(growable: false);

    final warpedShapes = layer.shapes
        .map(
          (sh) => sh.copyWith(
            points: sh.points.map(mapOffset).toList(growable: false),
          ),
        )
        .toList(growable: false);

    return layer.copyWith(strokes: warpedStrokes, shapes: warpedShapes);
  }

  static Color _sampleBilinear(RasterSurface src, double x, double y) {
    final x0 = x.floor().clamp(0, src.width - 1);
    final y0 = y.floor().clamp(0, src.height - 1);
    final x1 = (x0 + 1).clamp(0, src.width - 1);
    final y1 = (y0 + 1).clamp(0, src.height - 1);
    final fx = x - x0;
    final fy = y - y0;

    final c00 = src.colorAt(x0, y0);
    final c10 = src.colorAt(x1, y0);
    final c01 = src.colorAt(x0, y1);
    final c11 = src.colorAt(x1, y1);

    int lerpCh(int a, int b, int c, int d) {
      final top = a + (b - a) * fx;
      final bot = c + (d - c) * fx;
      return (top + (bot - top) * fy).round().clamp(0, 255);
    }

    int ch(Color c, int shift) => (c.toARGB32() >> shift) & 0xFF;
    return Color.fromARGB(
      lerpCh(ch(c00, 24), ch(c10, 24), ch(c01, 24), ch(c11, 24)),
      lerpCh(ch(c00, 16), ch(c10, 16), ch(c01, 16), ch(c11, 16)),
      lerpCh(ch(c00, 8), ch(c10, 8), ch(c01, 8), ch(c11, 8)),
      lerpCh(ch(c00, 0), ch(c10, 0), ch(c01, 0), ch(c11, 0)),
    );
  }
}
