import 'dart:math' as math;

import 'package:varian/features/drawing_paper/domain/models/feather_3d_scene.dart';
import 'package:varian/features/drawing_paper/domain/services/feather_3d_mesh_ops.dart';
import 'package:varian/features/drawing_paper/domain/services/feather_3d_sculpt_engine.dart';

/// Active manipulation mode for the 3D Transform Gizmo.
enum Feather3DGizmoMode {
  translate('Move'),
  rotate('Rotate'),
  scale('Scale');

  final String label;
  const Feather3DGizmoMode(this.label);
}

/// Pure-Dart 3D Transform operations (Translate, Rotate X/Y/Z, Scale X/Y/Z or
/// Uniform, Snap to Floor y=0, and Mirror X) for selected 3D strokes & meshes.
abstract final class Feather3DTransformService {
  static Vec3? selectionCentroid(
    Feather3DSceneData scene, {
    required Set<String> selectedStrokeIds,
    required Set<String> selectedMeshIds,
  }) {
    final strokes = [
      for (final s in scene.strokes)
        if (selectedStrokeIds.contains(s.id)) s,
    ];
    final meshes = [
      for (final m in scene.meshes)
        if (selectedMeshIds.contains(m.id)) m,
    ];
    return Feather3DMeshOps.computeSelectionCentroid(
      strokes: strokes,
      meshes: meshes,
    );
  }

  /// Translates selected strokes and meshes by [delta].
  static Feather3DSceneData translateSelection(
    Feather3DSceneData scene, {
    required Set<String> selectedStrokeIds,
    required Set<String> selectedMeshIds,
    required Vec3 delta,
  }) {
    return scene.copyWith(
      strokes: [
        for (final s in scene.strokes)
          if (selectedStrokeIds.contains(s.id))
            s.copyWith(
              points: [
                for (final p in s.points)
                  p.copyWith(position: p.position + delta),
              ],
            )
          else
            s,
      ],
      meshes: [
        for (final m in scene.meshes)
          if (selectedMeshIds.contains(m.id)) m.translated(delta) else m,
      ],
    );
  }

  /// Rotates selected strokes and meshes around [pivot] along [axis] by [radians].
  static Feather3DSceneData rotateSelection(
    Feather3DSceneData scene, {
    required Set<String> selectedStrokeIds,
    required Set<String> selectedMeshIds,
    required Vec3 pivot,
    required String axis, // 'x' | 'y' | 'z'
    required double radians,
  }) {
    Vec3 rotVec(Vec3 v) => switch (axis) {
      'x' => v.rotateX(radians),
      'z' => v.rotateZ(radians),
      _ => v.rotateY(radians),
    };

    return scene.copyWith(
      strokes: [
        for (final s in scene.strokes)
          if (selectedStrokeIds.contains(s.id))
            s.copyWith(
              points: [
                for (final p in s.points)
                  p.copyWith(
                    position: pivot + rotVec(p.position - pivot),
                    normal: rotVec(p.normal).normalized(),
                  ),
              ],
            )
          else
            s,
      ],
      meshes: [
        for (final m in scene.meshes)
          if (selectedMeshIds.contains(m.id))
            (() {
              final verts = [
                for (final v in m.vertices) pivot + rotVec(v - pivot),
              ];
              final norms = Feather3DSculptEngine.recomputeSmoothNormals(
                verts,
                m.indices,
              );
              return m.copyWith(vertices: verts, normals: norms);
            })()
          else
            m,
      ],
    );
  }

  /// Scales selected strokes and meshes around [pivot] by [scaleFactors].
  static Feather3DSceneData scaleSelection(
    Feather3DSceneData scene, {
    required Set<String> selectedStrokeIds,
    required Set<String> selectedMeshIds,
    required Vec3 pivot,
    required Vec3 scaleFactors,
  }) {
    final sx = scaleFactors.x.clamp(0.15, 5.0);
    final sy = scaleFactors.y.clamp(0.15, 5.0);
    final sz = scaleFactors.z.clamp(0.15, 5.0);
    final uniformWidthScale = math.pow((sx * sy * sz).abs(), 1 / 3).toDouble();

    Vec3 scalePt(Vec3 p) {
      final rel = p - pivot;
      return Vec3(
        pivot.x + rel.x * sx,
        pivot.y + rel.y * sy,
        pivot.z + rel.z * sz,
      );
    }

    return scene.copyWith(
      strokes: [
        for (final s in scene.strokes)
          if (selectedStrokeIds.contains(s.id))
            s.copyWith(
              baseWidth: (s.baseWidth * uniformWidthScale).clamp(0.008, 1.5),
              points: [
                for (final p in s.points)
                  p.copyWith(position: scalePt(p.position)),
              ],
            )
          else
            s,
      ],
      meshes: [
        for (final m in scene.meshes)
          if (selectedMeshIds.contains(m.id))
            (() {
              final verts = [for (final v in m.vertices) scalePt(v)];
              final norms = Feather3DSculptEngine.recomputeSmoothNormals(
                verts,
                m.indices,
              );
              return m.copyWith(vertices: verts, normals: norms);
            })()
          else
            m,
      ],
    );
  }

  /// Snaps the lowest point/vertex of selected objects (or whole scene if none
  /// selected) cleanly onto the ground plane `y = 0`.
  static Feather3DSceneData snapToFloor(
    Feather3DSceneData scene, {
    Set<String> selectedStrokeIds = const {},
    Set<String> selectedMeshIds = const {},
  }) {
    final scoped = selectedStrokeIds.isNotEmpty || selectedMeshIds.isNotEmpty;
    var minY = double.infinity;
    for (final s in scene.strokes) {
      if (scoped && !selectedStrokeIds.contains(s.id)) continue;
      for (final p in s.points) {
        if (p.position.y < minY) minY = p.position.y;
      }
    }
    for (final m in scene.meshes) {
      if (scoped && !selectedMeshIds.contains(m.id)) continue;
      for (final v in m.vertices) {
        if (v.y < minY) minY = v.y;
      }
    }
    if (!minY.isFinite) return scene;
    final shift = Vec3(0, -minY, 0);
    return translateSelection(
      scene,
      selectedStrokeIds: scoped
          ? selectedStrokeIds
          : {for (final s in scene.strokes) s.id},
      selectedMeshIds: scoped
          ? selectedMeshIds
          : {for (final m in scene.meshes) m.id},
      delta: shift,
    );
  }

  /// Mirrors selected objects across X = 0 (creates mirrored duplicates).
  static Feather3DSceneData mirrorDuplicateX(
    Feather3DSceneData scene, {
    required Set<String> selectedStrokeIds,
    required Set<String> selectedMeshIds,
  }) {
    final newStrokes = <Feather3DStroke>[];
    for (final s in scene.strokes) {
      if (!selectedStrokeIds.contains(s.id)) continue;
      newStrokes.add(s.mirrored(mirrorX: true));
    }
    final newMeshes = <Feather3DMeshSurface>[];
    for (final m in scene.meshes) {
      if (!selectedMeshIds.contains(m.id)) continue;
      final verts = [for (final v in m.vertices) Vec3(-v.x, v.y, v.z)];
      // Flip triangle winding so outward normals stay outward after X mirror.
      final flippedIdx = <int>[];
      for (var i = 0; i + 2 < m.indices.length; i += 3) {
        flippedIdx.addAll([m.indices[i], m.indices[i + 2], m.indices[i + 1]]);
      }
      final norms = Feather3DSculptEngine.recomputeSmoothNormals(
        verts,
        flippedIdx,
      );
      newMeshes.add(
        m.copyWith(
          id: '${m.id}_mx',
          vertices: verts,
          normals: norms,
          indices: flippedIdx,
        ),
      );
    }
    return scene.copyWith(
      strokes: [...scene.strokes, ...newStrokes],
      meshes: [...scene.meshes, ...newMeshes],
    );
  }
}
