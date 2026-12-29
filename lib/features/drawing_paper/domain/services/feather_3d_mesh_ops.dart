import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import 'package:varian/features/drawing_paper/domain/models/feather_3d_scene.dart';

/// Multi-mode 3D Liquify brush styles inspired by Feather 3D & ZBrush.
enum Feather3DLiquifyMode {
  push('Push'),
  inflate('Inflate'),
  pinch('Pinch'),
  smooth('Smooth');

  final String label;
  const Feather3DLiquifyMode(this.label);
}

/// Pure geometric 3D operations for Feather 3D Drawing Studio:
/// - **Loft Surface**: skins a 3D triangle mesh across 2+ selected curves
/// - **3D Fill**: fills a closed/looped 3D stroke into a shaded 3D polygon
/// - **Revolve / Lathe**: spins a 3D profile 360° around the Y axis
/// - **Bend 3D Guide**: builds an extruded curved 3D drawing surface from a stroke
/// - **QuickShape 3D**: snaps freehand 3D lines and circles/ellipses
/// - **Radial Symmetry**: duplicates strokes evenly around the Y axis
/// - **3D Liquify Multi-Mode**: Push, Inflate, Pinch, Smooth
abstract final class Feather3DMeshOps {
  static const _uuid = Uuid();

  /// Resamples a 3D polyline into [count] evenly spaced vertices by arc length.
  static List<Vec3> resampleCurve(List<Vec3> points, int count) {
    if (points.isEmpty) return const [];
    if (points.length == 1 || count <= 1) {
      return List<Vec3>.filled(math.max(1, count), points.first);
    }
    final cum = List<double>.filled(points.length, 0.0);
    for (var i = 1; i < points.length; i++) {
      cum[i] = cum[i - 1] + points[i].distanceTo(points[i - 1]);
    }
    final total = cum.last;
    if (total < 1e-6) {
      return List<Vec3>.filled(count, points.first);
    }

    final result = <Vec3>[];
    var seg = 0;
    for (var i = 0; i < count; i++) {
      final target = (i / (count - 1)) * total;
      while (seg + 1 < cum.length - 1 && cum[seg + 1] < target) {
        seg++;
      }
      final segLen = cum[seg + 1] - cum[seg];
      final t = segLen < 1e-6 ? 0.0 : (target - cum[seg]) / segLen;
      result.add(Vec3.lerp(points[seg], points[seg + 1], t.clamp(0.0, 1.0)));
    }
    return result;
  }

  /// Generates a smooth 3D Loft mesh skinning across 2 or more [strokes].
  static Feather3DMeshSurface? loftStrokes(
    List<Feather3DStroke> strokes, {
    required String layerId,
    required Color color,
    Feather3DMaterialKind material = Feather3DMaterialKind.matteClay,
    int samplesPerCurve = 20,
  }) {
    final valid = [
      for (final s in strokes)
        if (s.points.length >= 2) s,
    ];
    if (valid.length < 2) return null;

    final cols = samplesPerCurve.clamp(6, 48);
    final rows = valid.length;
    final grid = <List<Vec3>>[];
    for (final s in valid) {
      final pts = [for (final p in s.points) p.position];
      var resampled = resampleCurve(pts, cols);
      // Align curve direction to previous curve so the loft never twists.
      if (grid.isNotEmpty) {
        final prev = grid.last;
        final sameDist =
            prev.first.distanceTo(resampled.first) +
            prev.last.distanceTo(resampled.last);
        final flipDist =
            prev.first.distanceTo(resampled.last) +
            prev.last.distanceTo(resampled.first);
        if (flipDist < sameDist) {
          resampled = resampled.reversed.toList(growable: false);
        }
      }
      grid.add(resampled);
    }

    final vertices = <Vec3>[];
    for (final row in grid) {
      vertices.addAll(row);
    }

    final indices = <int>[];
    for (var r = 0; r < rows - 1; r++) {
      for (var c = 0; c < cols - 1; c++) {
        final a = r * cols + c;
        final b = a + 1;
        final d = (r + 1) * cols + c;
        final e = d + 1;
        indices.addAll([a, b, e, a, e, d]);
      }
    }

    final normals = _computeSmoothVertexNormals(vertices, indices);
    return Feather3DMeshSurface(
      id: 'loft_${_uuid.v4()}',
      layerId: layerId,
      kind: Feather3DMeshKind.loft,
      color: color,
      material: material,
      vertices: vertices,
      normals: normals,
      indices: indices,
    );
  }

  /// Converts a closed or looped 3D stroke into a shaded solid 3D surface mesh.
  static Feather3DMeshSurface? fillClosedStroke(
    Feather3DStroke stroke, {
    required String layerId,
    Feather3DMaterialKind? material,
    int boundarySamples = 24,
  }) {
    if (stroke.points.length < 3) return null;
    final raw = [for (final p in stroke.points) p.position];
    final ring = resampleCurve(raw, boundarySamples.clamp(6, 48));
    var cx = 0.0;
    var cy = 0.0;
    var cz = 0.0;
    for (final v in ring) {
      cx += v.x;
      cy += v.y;
      cz += v.z;
    }
    final center = Vec3(cx / ring.length, cy / ring.length, cz / ring.length);
    final vertices = <Vec3>[center, ...ring];
    final indices = <int>[];
    final ringCount = ring.length;
    for (var i = 0; i < ringCount; i++) {
      final a = 1 + i;
      final b = 1 + ((i + 1) % ringCount);
      indices.addAll([0, a, b]);
    }
    final normals = _computeSmoothVertexNormals(vertices, indices);
    return Feather3DMeshSurface(
      id: 'fill_${_uuid.v4()}',
      layerId: layerId,
      kind: Feather3DMeshKind.fill,
      color: stroke.color,
      opacity: stroke.opacity,
      material: material ?? stroke.material,
      vertices: vertices,
      normals: normals,
      indices: indices,
    );
  }

  /// Revolves a 3D profile stroke 360° around the Y axis (Lathe) to form a
  /// volumetric 3D vessel, vase, wheel, or character part.
  static Feather3DMeshSurface? revolveStroke(
    Feather3DStroke profile, {
    required String layerId,
    Feather3DMaterialKind? material,
    int profileSamples = 16,
    int radialSteps = 20,
  }) {
    if (profile.points.length < 2) return null;
    final raw = [for (final p in profile.points) p.position];
    final curve = resampleCurve(raw, profileSamples.clamp(6, 32));
    final cols = radialSteps.clamp(8, 36);
    final rows = curve.length;

    final vertices = <Vec3>[];
    for (var r = 0; r < rows; r++) {
      final p = curve[r];
      final radius = math.max(0.04, math.sqrt(p.x * p.x + p.z * p.z));
      for (var c = 0; c < cols; c++) {
        final angle = (c / cols) * math.pi * 2.0;
        vertices.add(
          Vec3(math.cos(angle) * radius, p.y, math.sin(angle) * radius),
        );
      }
    }

    final indices = <int>[];
    for (var r = 0; r < rows - 1; r++) {
      for (var c = 0; c < cols; c++) {
        final cNext = (c + 1) % cols;
        final a = r * cols + c;
        final b = r * cols + cNext;
        final d = (r + 1) * cols + c;
        final e = (r + 1) * cols + cNext;
        indices.addAll([a, b, e, a, e, d]);
      }
    }

    final normals = _computeSmoothVertexNormals(vertices, indices);
    return Feather3DMeshSurface(
      id: 'revolve_${_uuid.v4()}',
      layerId: layerId,
      kind: Feather3DMeshKind.revolve,
      color: profile.color,
      opacity: profile.opacity,
      material: material ?? profile.material,
      vertices: vertices,
      normals: normals,
      indices: indices,
    );
  }

  /// Extracts a clean 3D floor-projected spine for `Feather3DGuideKind.curvedSurface`.
  static List<Vec3> buildBendGuideSpine(List<Feather3DStrokePoint> points) {
    if (points.length < 2) return const [];
    final raw = [for (final p in points) Vec3(p.position.x, 0.0, p.position.z)];
    return resampleCurve(raw, 16);
  }

  /// Snaps a 3D freehand stroke into a clean straight line or circle/ellipse
  /// when QuickShape 3D is enabled.
  static List<Feather3DStrokePoint> applyQuickShape3D(
    List<Feather3DStrokePoint> points,
  ) {
    if (points.length < 4) return points;
    final first = points.first.position;
    final last = points.last.position;
    final chord = first.distanceTo(last);

    var pathLen = 0.0;
    for (var i = 1; i < points.length; i++) {
      pathLen += points[i].position.distanceTo(points[i - 1].position);
    }
    if (pathLen < 0.05) return points;

    // 1. Straight line detection (chord >= 92% of total arc length).
    if (chord / pathLen >= 0.92) {
      final avgNormal = _averageNormal(points);
      const steps = 12;
      return [
        for (var i = 0; i <= steps; i++)
          Feather3DStrokePoint(
            position: Vec3.lerp(first, last, i / steps),
            normal: avgNormal,
            pressure: 1.0,
          ),
      ];
    }

    // 2. Closed loop -> snap into crisp 3D ellipse on stroke's local plane.
    if (chord < pathLen * 0.24 && points.length >= 8) {
      final normal = _averageNormal(points);
      final ref = normal.y.abs() < 0.9 ? Vec3.unitY : Vec3.unitX;
      final u = normal.cross(ref).normalized();
      final v = normal.cross(u).normalized();

      var cx = 0.0;
      var cy = 0.0;
      var cz = 0.0;
      for (final p in points) {
        cx += p.position.x;
        cy += p.position.y;
        cz += p.position.z;
      }
      final center = Vec3(
        cx / points.length,
        cy / points.length,
        cz / points.length,
      );
      var maxU = 0.0;
      var maxV = 0.0;
      for (final p in points) {
        final d = p.position - center;
        maxU = math.max(maxU, d.dot(u).abs());
        maxV = math.max(maxV, d.dot(v).abs());
      }
      if (maxU > 0.05 && maxV > 0.05) {
        // Snap near-circles into perfect circles.
        final ratio = math.min(maxU, maxV) / math.max(maxU, maxV);
        final rx = ratio > 0.82 ? (maxU + maxV) * 0.5 : maxU;
        final ry = ratio > 0.82 ? (maxU + maxV) * 0.5 : maxV;
        const steps = 32;
        return [
          for (var i = 0; i <= steps; i++)
            Feather3DStrokePoint(
              position:
                  center +
                  u * (math.cos((i / steps) * math.pi * 2.0) * rx) +
                  v * (math.sin((i / steps) * math.pi * 2.0) * ry),
              normal: normal,
              pressure: 1.0,
            ),
        ];
      }
    }

    return points;
  }

  /// Generates radial symmetry copies around the Y axis (`count` total strokes).
  static List<Feather3DStroke> applyRadialSymmetry(
    Feather3DStroke base,
    int count,
  ) {
    final safeCount = count.clamp(1, 12);
    if (safeCount <= 1) return [base];
    final out = <Feather3DStroke>[base];
    for (var i = 1; i < safeCount; i++) {
      final angle = (i / safeCount) * math.pi * 2.0;
      out.add(
        base.copyWith(
          id: '${base.id}_rad$i',
          points: [
            for (final pt in base.points)
              Feather3DStrokePoint(
                position: pt.position.rotateY(angle),
                normal: pt.normal.rotateY(angle),
                pressure: pt.pressure,
              ),
          ],
        ),
      );
    }
    return out;
  }

  /// Applies multi-mode 3D Liquify (`push`, `inflate`, `pinch`, `smooth`)
  /// around [screenPos] in camera space.
  static ({List<Feather3DStroke> strokes, bool changed}) applyLiquify3D({
    required List<Feather3DStroke> strokes,
    required Feather3DCameraState camera,
    required Size viewportSize,
    required Offset screenPos,
    required Offset screenDelta,
    required Feather3DLiquifyMode mode,
    double influencePx = 64.0,
  }) {
    final worldScale = camera.distance * 0.0022;
    final pushWorld =
        camera.right * (screenDelta.dx * worldScale) -
        camera.up * (screenDelta.dy * worldScale);

    // Center world point for inflate / pinch.
    final centerRay = camera.unprojectRay(screenPos, viewportSize);
    final centerWorld = centerRay.at(camera.distance);

    var changed = false;
    final updated = <Feather3DStroke>[];
    for (final stroke in strokes) {
      final pts = stroke.points;
      final newPoints = <Feather3DStrokePoint>[];
      for (var i = 0; i < pts.length; i++) {
        final pt = pts[i];
        final proj = camera.project(pt.position, viewportSize);
        if (proj != null) {
          final dist = (proj.screen - screenPos).distance;
          if (dist < influencePx) {
            final falloff = math.pow(1.0 - dist / influencePx, 2).toDouble();
            Vec3 nextPos = pt.position;
            switch (mode) {
              case Feather3DLiquifyMode.push:
                if (screenDelta != Offset.zero) {
                  nextPos = pt.position + pushWorld * falloff;
                }
              case Feather3DLiquifyMode.inflate:
                final dir = (pt.position - centerWorld).normalized();
                final outward = dir.lengthSquared > 0.1 ? dir : pt.normal;
                nextPos = pt.position + outward * (0.045 * falloff);
              case Feather3DLiquifyMode.pinch:
                nextPos = Vec3.lerp(
                  pt.position,
                  centerWorld,
                  (0.08 * falloff).clamp(0.0, 0.4),
                );
              case Feather3DLiquifyMode.smooth:
                if (i > 0 && i < pts.length - 1) {
                  final avg = (pts[i - 1].position + pts[i + 1].position) * 0.5;
                  nextPos = Vec3.lerp(
                    pt.position,
                    avg,
                    (0.32 * falloff).clamp(0.0, 0.6),
                  );
                }
            }
            if (nextPos != pt.position) {
              changed = true;
              newPoints.add(pt.copyWith(position: nextPos));
              continue;
            }
          }
        }
        newPoints.add(pt);
      }
      updated.add(stroke.copyWith(points: newPoints));
    }
    return (strokes: updated, changed: changed);
  }

  /// Computes the 3D centroid across selected strokes and meshes.
  static Vec3? computeSelectionCentroid({
    required Iterable<Feather3DStroke> strokes,
    required Iterable<Feather3DMeshSurface> meshes,
  }) {
    var sx = 0.0;
    var sy = 0.0;
    var sz = 0.0;
    var count = 0;
    for (final s in strokes) {
      for (final p in s.points) {
        sx += p.position.x;
        sy += p.position.y;
        sz += p.position.z;
        count++;
      }
    }
    for (final m in meshes) {
      for (final v in m.vertices) {
        sx += v.x;
        sy += v.y;
        sz += v.z;
        count++;
      }
    }
    if (count == 0) return null;
    return Vec3(sx / count, sy / count, sz / count);
  }

  static Vec3 _averageNormal(List<Feather3DStrokePoint> points) {
    var nx = 0.0;
    var ny = 0.0;
    var nz = 0.0;
    for (final p in points) {
      nx += p.normal.x;
      ny += p.normal.y;
      nz += p.normal.z;
    }
    final avg = Vec3(nx, ny, nz).normalized();
    return avg.lengthSquared > 0.1 ? avg : Vec3.unitY;
  }

  static List<Vec3> _computeSmoothVertexNormals(
    List<Vec3> vertices,
    List<int> indices,
  ) {
    final acc = List<Vec3>.filled(vertices.length, Vec3.zero);
    for (var i = 0; i + 2 < indices.length; i += 3) {
      final ia = indices[i];
      final ib = indices[i + 1];
      final ic = indices[i + 2];
      if (ia >= vertices.length ||
          ib >= vertices.length ||
          ic >= vertices.length) {
        continue;
      }
      final n = (vertices[ib] - vertices[ia]).cross(
        vertices[ic] - vertices[ia],
      );
      acc[ia] = acc[ia] + n;
      acc[ib] = acc[ib] + n;
      acc[ic] = acc[ic] + n;
    }
    return [
      for (final v in acc) v.lengthSquared > 1e-8 ? v.normalized() : Vec3.unitY,
    ];
  }
}
