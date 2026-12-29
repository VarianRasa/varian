import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import 'package:varian/features/drawing_paper/domain/models/feather_3d_scene.dart';

/// 3D Mesh Sculpting brushes inspired by Nomad Sculpt, Blender & Feather 3D.
enum Feather3DSculptMode {
  inflate('Inflate', 'Pushes vertices outward along surface normals'),
  clayBuildup('Clay', 'Builds smooth clay volume along the brush normal'),
  smooth('Smooth', 'Relaxes jagged vertices toward neighbor averages'),
  pinch('Pinch', 'Pulls vertices tightly toward the brush center'),
  crease('Crease', 'Carves sharp inward folds and creases'),
  flatten('Flatten', 'Levels bumpy surfaces onto a local tangent plane'),
  grab('Grab', 'Drags surface regions smoothly in 3D space');

  final String label;
  final String description;
  const Feather3DSculptMode(this.label, this.description);
}

/// 3D Free-Form Lattice / Deformer modes for selected strokes and meshes.
enum Feather3DLatticeMode {
  bend('Bend'),
  twist('Twist'),
  taper('Taper'),
  bulge('Bulge');

  final String label;
  const Feather3DLatticeMode(this.label);
}

/// Pure-Dart 3D Mesh Sculpting, Shell Extrusion, and 3D Lattice Deformer engine.
abstract final class Feather3DSculptEngine {
  static const _uuid = Uuid();

  /// Recomputes area-weighted smooth vertex normals for a triangle mesh.
  static List<Vec3> recomputeSmoothNormals(
    List<Vec3> vertices,
    List<int> indices,
  ) {
    final acc = List<Vec3>.filled(vertices.length, Vec3.zero);
    for (var i = 0; i + 2 < indices.length; i += 3) {
      final a = indices[i];
      final b = indices[i + 1];
      final c = indices[i + 2];
      if (a < 0 ||
          b < 0 ||
          c < 0 ||
          a >= vertices.length ||
          b >= vertices.length ||
          c >= vertices.length) {
        continue;
      }
      final n = (vertices[b] - vertices[a]).cross(vertices[c] - vertices[a]);
      acc[a] = acc[a] + n;
      acc[b] = acc[b] + n;
      acc[c] = acc[c] + n;
    }
    return [
      for (final n in acc) n.lengthSquared > 1e-8 ? n.normalized() : Vec3.unitY,
    ];
  }

  /// Applies one sculpting brush dab at [screenPos] onto visible 3D meshes.
  static ({List<Feather3DMeshSurface> meshes, bool changed}) sculptAtScreen({
    required Feather3DSceneData scene,
    required Set<String> visibleLayerIds,
    required Size viewportSize,
    required Offset screenPos,
    required Offset screenDelta,
    required Feather3DSculptMode mode,
    required double radiusPx,
    required double strength,
    bool invert = false,
    Set<String> selectedMeshIds = const {},
  }) {
    if (scene.meshes.isEmpty || viewportSize.isEmpty) {
      return (meshes: scene.meshes, changed: false);
    }
    final cam = scene.camera;
    final rPx = radiusPx.clamp(14.0, 180.0);
    final str = strength.clamp(0.05, 1.0);
    final sign = invert ? -1.0 : 1.0;
    final scoped = selectedMeshIds.isNotEmpty;

    final hitRay = cam.unprojectRay(screenPos, viewportSize);
    final meshHit = Feather3DRaycaster.intersectMeshes(
      hitRay,
      scene.meshes,
      visibleLayerIds: visibleLayerIds,
    );
    final hitCenter = meshHit?.point;
    final hitNormal = meshHit?.normal ?? -cam.forward;

    // World displacement vector for Grab mode.
    final worldScale = (cam.clampedDistance / 420.0).clamp(0.005, 0.08);
    final grabDelta =
        cam.right * (screenDelta.dx * worldScale) -
        cam.up * (screenDelta.dy * worldScale);

    var anyChanged = false;
    final nextMeshes = <Feather3DMeshSurface>[];

    for (final mesh in scene.meshes) {
      if (!visibleLayerIds.contains(mesh.layerId) ||
          (scoped && !selectedMeshIds.contains(mesh.id))) {
        nextMeshes.add(mesh);
        continue;
      }
      final verts = List<Vec3>.of(mesh.vertices);
      final norms = mesh.normals.length == verts.length
          ? mesh.normals
          : recomputeSmoothNormals(verts, mesh.indices);

      // Build neighbor adjacency only when Smooth mode is active.
      List<List<int>>? neighbors;
      if (mode == Feather3DSculptMode.smooth) {
        neighbors = List.generate(verts.length, (_) => <int>[]);
        for (var i = 0; i + 2 < mesh.indices.length; i += 3) {
          final a = mesh.indices[i];
          final b = mesh.indices[i + 1];
          final c = mesh.indices[i + 2];
          if (a < verts.length && b < verts.length && c < verts.length) {
            neighbors[a].addAll([b, c]);
            neighbors[b].addAll([a, c]);
            neighbors[c].addAll([a, b]);
          }
        }
      }

      var meshChanged = false;
      final affected = <int, double>{};
      var centroidAcc = Vec3.zero;
      var normalAcc = Vec3.zero;
      var weightSum = 0.0;

      for (var i = 0; i < verts.length; i++) {
        final proj = cam.project(verts[i], viewportSize);
        if (proj == null) continue;
        final dist = (proj.screen - screenPos).distance;
        if (dist > rPx) continue;
        final t = 1.0 - (dist / rPx);
        final falloff = t * t * (3.0 - 2.0 * t); // smoothstep
        affected[i] = falloff;
        centroidAcc = centroidAcc + verts[i] * falloff;
        normalAcc = normalAcc + norms[i] * falloff;
        weightSum += falloff;
      }

      if (affected.isEmpty) {
        nextMeshes.add(mesh);
        continue;
      }

      final localCenter =
          hitCenter ?? (weightSum > 1e-6 ? centroidAcc / weightSum : Vec3.zero);
      final localNormal = normalAcc.lengthSquared > 1e-6
          ? normalAcc.normalized()
          : hitNormal;
      final stepWorld = (cam.clampedDistance * 0.016 * str).clamp(0.005, 0.25);

      for (final entry in affected.entries) {
        final idx = entry.key;
        final falloff = entry.value;
        final v = verts[idx];
        final n = norms[idx];

        switch (mode) {
          case Feather3DSculptMode.inflate:
            verts[idx] = v + n * (stepWorld * falloff * sign);
            meshChanged = true;
          case Feather3DSculptMode.clayBuildup:
            final blendedN = (n * 0.5 + localNormal * 0.5).normalized();
            verts[idx] = v + blendedN * (stepWorld * 1.15 * falloff * sign);
            meshChanged = true;
          case Feather3DSculptMode.smooth:
            final nbrs = neighbors![idx];
            if (nbrs.isNotEmpty) {
              var avg = Vec3.zero;
              for (final ni in nbrs) {
                avg = avg + mesh.vertices[ni];
              }
              avg = avg / nbrs.length.toDouble();
              verts[idx] = Vec3.lerp(
                v,
                avg,
                (0.45 * str * falloff).clamp(0, 1),
              );
              meshChanged = true;
            }
          case Feather3DSculptMode.pinch:
            final toCenter = localCenter - v;
            verts[idx] = v + toCenter * (0.28 * str * falloff * sign);
            meshChanged = true;
          case Feather3DSculptMode.crease:
            final toCenter = localCenter - v;
            final inward = -n * (stepWorld * 1.1 * falloff * sign);
            verts[idx] = v + inward + toCenter * (0.18 * str * falloff);
            meshChanged = true;
          case Feather3DSculptMode.flatten:
            final signedDist = (v - localCenter).dot(localNormal);
            verts[idx] = v - localNormal * (signedDist * 0.55 * str * falloff);
            meshChanged = true;
          case Feather3DSculptMode.grab:
            verts[idx] = v + grabDelta * (falloff * (0.6 + str * 0.6));
            meshChanged = true;
        }
      }

      if (meshChanged) {
        anyChanged = true;
        final updatedNormals = recomputeSmoothNormals(verts, mesh.indices);
        nextMeshes.add(mesh.copyWith(vertices: verts, normals: updatedNormals));
      } else {
        nextMeshes.add(mesh);
      }
    }

    return (meshes: nextMeshes, changed: anyChanged);
  }

  /// Extrudes a flat or open 3D surface into a thick double-walled solid shell
  /// with stitched rim side-walls (similar to Blender Solidify / Feather Shell).
  static Feather3DMeshSurface extrudeMeshShell(
    Feather3DMeshSurface source, {
    double thickness = 0.22,
  }) {
    if (source.vertices.isEmpty || source.indices.length < 3) return source;
    final t = thickness.clamp(0.03, 2.5);
    final n = source.vertices.length;
    final norms = source.normals.length == n
        ? source.normals
        : recomputeSmoothNormals(source.vertices, source.indices);

    final vertices = <Vec3>[
      ...source.vertices,
      for (var i = 0; i < n; i++) source.vertices[i] - norms[i] * t,
    ];
    final vertexColors = source.vertexColors != null
        ? <Color>[...source.vertexColors!, ...source.vertexColors!]
        : null;
    final vertexRoughness = source.vertexRoughness != null
        ? <double>[...source.vertexRoughness!, ...source.vertexRoughness!]
        : null;
    final vertexMetallic = source.vertexMetallic != null
        ? <double>[...source.vertexMetallic!, ...source.vertexMetallic!]
        : null;
    final vertexEmissive = source.vertexEmissive != null
        ? <double>[...source.vertexEmissive!, ...source.vertexEmissive!]
        : null;

    final indices = <int>[...source.indices];
    // Reversed back-face shell.
    for (var i = 0; i + 2 < source.indices.length; i += 3) {
      indices.addAll([
        n + source.indices[i],
        n + source.indices[i + 2],
        n + source.indices[i + 1],
      ]);
    }

    // Detect boundary edges (edges belonging to only 1 triangle) and stitch rim.
    final edgeCounts = <(int, int), int>{};
    final directedEdges = <(int, int)>[];
    for (var i = 0; i + 2 < source.indices.length; i += 3) {
      final a = source.indices[i];
      final b = source.indices[i + 1];
      final c = source.indices[i + 2];
      for (final edge in [(a, b), (b, c), (c, a)]) {
        final key = edge.$1 < edge.$2 ? edge : (edge.$2, edge.$1);
        edgeCounts[key] = (edgeCounts[key] ?? 0) + 1;
        directedEdges.add(edge);
      }
    }
    for (final edge in directedEdges) {
      final key = edge.$1 < edge.$2 ? edge : (edge.$2, edge.$1);
      if (edgeCounts[key] == 1) {
        final a = edge.$1;
        final b = edge.$2;
        final aBack = n + a;
        final bBack = n + b;
        indices.addAll([a, bBack, b, a, aBack, bBack]);
      }
    }

    final updatedNormals = recomputeSmoothNormals(vertices, indices);
    return source.copyWith(
      id: 'ext_${_uuid.v4()}',
      kind: Feather3DMeshKind.extruded,
      vertices: vertices,
      normals: updatedNormals,
      indices: indices,
      vertexColors: vertexColors,
      vertexRoughness: vertexRoughness,
      vertexMetallic: vertexMetallic,
      vertexEmissive: vertexEmissive,
    );
  }

  /// Applies 3D Lattice Free-Form Warp (Bend, Twist, Taper, Bulge) to targeted
  /// strokes and meshes around their combined bounding box.
  static ({List<Feather3DStroke> strokes, List<Feather3DMeshSurface> meshes})
  applyLatticeWarp({
    required Feather3DSceneData scene,
    required Feather3DLatticeMode mode,
    required double amount,
    Set<String> selectedStrokeIds = const {},
    Set<String> selectedMeshIds = const {},
  }) {
    final scoped = selectedStrokeIds.isNotEmpty || selectedMeshIds.isNotEmpty;
    var minY = double.infinity;
    var maxY = double.negativeInfinity;
    var cx = 0.0;
    var cz = 0.0;
    var count = 0;

    void accum(Vec3 p) {
      if (p.y < minY) minY = p.y;
      if (p.y > maxY) maxY = p.y;
      cx += p.x;
      cz += p.z;
      count++;
    }

    for (final s in scene.strokes) {
      if (scoped && !selectedStrokeIds.contains(s.id)) continue;
      for (final p in s.points) {
        accum(p.position);
      }
    }
    for (final m in scene.meshes) {
      if (scoped && !selectedMeshIds.contains(m.id)) continue;
      for (final v in m.vertices) {
        accum(v);
      }
    }
    if (count == 0) return (strokes: scene.strokes, meshes: scene.meshes);

    final center = Vec3(cx / count, (minY + maxY) * 0.5, cz / count);
    final height = math.max(0.25, maxY - minY);
    final amt = amount.clamp(-1.5, 1.5);

    Vec3 deform(Vec3 p) {
      final rel = p - center;
      final t = ((p.y - minY) / height).clamp(0.0, 1.0); // 0 bottom -> 1 top
      final centeredT = (t - 0.5) * 2.0; // -1..1
      switch (mode) {
        case Feather3DLatticeMode.bend:
          final angle = centeredT * amt * 0.9;
          final rotated = Vec3(rel.x, rel.y, rel.z).rotateZ(angle);
          return center + rotated;
        case Feather3DLatticeMode.twist:
          final angle = centeredT * amt * math.pi * 0.65;
          return center + rel.rotateY(angle);
        case Feather3DLatticeMode.taper:
          final factor = (1.0 + centeredT * amt * 0.55).clamp(0.18, 2.6);
          return center + Vec3(rel.x * factor, rel.y, rel.z * factor);
        case Feather3DLatticeMode.bulge:
          final bell = math.sin(t * math.pi);
          final factor = (1.0 + bell * amt * 0.55).clamp(0.25, 2.6);
          return center + Vec3(rel.x * factor, rel.y, rel.z * factor);
      }
    }

    final nextStrokes = [
      for (final s in scene.strokes)
        if (!scoped || selectedStrokeIds.contains(s.id))
          s.copyWith(
            points: [
              for (final p in s.points)
                p.copyWith(position: deform(p.position)),
            ],
          )
        else
          s,
    ];
    final nextMeshes = [
      for (final m in scene.meshes)
        if (!scoped || selectedMeshIds.contains(m.id))
          (() {
            final newVerts = [for (final v in m.vertices) deform(v)];
            return m.copyWith(
              vertices: newVerts,
              normals: recomputeSmoothNormals(newVerts, m.indices),
            );
          })()
        else
          m,
    ];
    return (strokes: nextStrokes, meshes: nextMeshes);
  }
}
