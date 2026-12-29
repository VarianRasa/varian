import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import 'package:varian/features/drawing_paper/domain/models/feather_3d_scene.dart';
import 'package:varian/features/drawing_paper/domain/services/feather_3d_mesh_ops.dart';
import 'package:varian/features/drawing_paper/domain/services/feather_3d_sculpt_engine.dart';

/// Standard 3D blocking primitives ready for instant sketching, sculpting & painting.
enum Feather3DPrimitiveKind {
  cube('Cube'),
  sphere('Sphere'),
  cylinder('Cylinder'),
  cone('Cone'),
  torus('Torus'),
  tube('Tube'),
  plane('Plane');

  final String label;
  const Feather3DPrimitiveKind(this.label);
}

/// Poseable 3D Mannequin & anatomy reference blockout presets.
enum Feather3DMannequinPreset {
  standingFigure('Standing Figure'),
  actionPose('Action Pose'),
  headBust('Head Bust'),
  articulatedHand('Articulated Hand');

  final String label;
  const Feather3DMannequinPreset(this.label);
}

/// Generates 3D primitives, 3D Lasso Fill meshes, and poseable 3D Mannequins.
abstract final class Feather3DPrimitivesService {
  static const _uuid = Uuid();

  /// Creates a clean indexed 3D primitive mesh positioned at [center].
  static Feather3DMeshSurface createPrimitive(
    Feather3DPrimitiveKind kind, {
    required String layerId,
    required Color color,
    Feather3DMaterialKind material = Feather3DMaterialKind.matteClay,
    Vec3 center = const Vec3(0, 1.0, 0),
    double size = 1.0,
  }) {
    final s = size.clamp(0.2, 6.0);
    final ({List<Vec3> vertices, List<int> indices}) geom = switch (kind) {
      Feather3DPrimitiveKind.cube => _buildSubdividedBox(
        center: center,
        hx: s * 0.7,
        hy: s * 0.7,
        hz: s * 0.7,
        steps: 3,
      ),
      Feather3DPrimitiveKind.sphere => _buildUvSphere(
        center: center,
        rx: s * 0.78,
        ry: s * 0.78,
        rz: s * 0.78,
        latSteps: 12,
        lonSteps: 18,
      ),
      Feather3DPrimitiveKind.cylinder => _buildCylinder(
        center: center,
        radiusTop: s * 0.58,
        radiusBottom: s * 0.58,
        height: s * 1.45,
        radialSteps: 18,
        heightSteps: 4,
      ),
      Feather3DPrimitiveKind.cone => _buildCylinder(
        center: center,
        radiusTop: 0.02,
        radiusBottom: s * 0.72,
        height: s * 1.55,
        radialSteps: 18,
        heightSteps: 4,
      ),
      Feather3DPrimitiveKind.torus => _buildTorus(
        center: center,
        majorRadius: s * 0.72,
        minorRadius: s * 0.25,
        majorSteps: 20,
        minorSteps: 12,
      ),
      Feather3DPrimitiveKind.tube => _buildArchTube(
        center: center,
        span: s * 1.5,
        radius: s * 0.22,
      ),
      Feather3DPrimitiveKind.plane => _buildGridPlane(
        center: center,
        width: s * 1.8,
        depth: s * 1.8,
        steps: 6,
      ),
    };

    final normals = Feather3DSculptEngine.recomputeSmoothNormals(
      geom.vertices,
      geom.indices,
    );
    return Feather3DMeshSurface(
      id: 'prim_${kind.name}_${_uuid.v4()}',
      layerId: layerId,
      kind: Feather3DMeshKind.primitive,
      color: color,
      material: material,
      vertices: geom.vertices,
      normals: normals,
      indices: geom.indices,
    );
  }

  /// Creates a shaded 3D Lasso Fill silhouette mesh directly from drawn 3D points
  /// (with optional shell thickness so it is immediately volumetric & sculptable).
  static Feather3DMeshSurface? createLassoFillMesh(
    List<Vec3> contour, {
    required String layerId,
    required Color color,
    Feather3DMaterialKind material = Feather3DMaterialKind.matteClay,
    double thickness = 0.0,
  }) {
    if (contour.length < 3) return null;
    final ring = Feather3DMeshOps.resampleCurve(
      contour,
      contour.length.clamp(8, 36),
    );
    var cx = 0.0;
    var cy = 0.0;
    var cz = 0.0;
    for (final v in ring) {
      cx += v.x;
      cy += v.y;
      cz += v.z;
    }
    final center = Vec3(cx / ring.length, cy / ring.length, cz / ring.length);
    // Add an inner ring halfway to center for better polypaint & sculpt density.
    final midRing = [for (final v in ring) Vec3.lerp(center, v, 0.52)];
    final n = ring.length;
    final vertices = <Vec3>[center, ...midRing, ...ring];
    final indices = <int>[];
    for (var i = 0; i < n; i++) {
      final iNext = (i + 1) % n;
      final m0 = 1 + i;
      final m1 = 1 + iNext;
      final o0 = 1 + n + i;
      final o1 = 1 + n + iNext;
      indices.addAll([0, m0, m1]);
      indices.addAll([m0, o0, o1, m0, o1, m1]);
    }
    final normals = Feather3DSculptEngine.recomputeSmoothNormals(
      vertices,
      indices,
    );
    final baseMesh = Feather3DMeshSurface(
      id: 'lasso_${_uuid.v4()}',
      layerId: layerId,
      kind: Feather3DMeshKind.lassoFill,
      color: color,
      material: material,
      vertices: vertices,
      normals: normals,
      indices: indices,
    );
    if (thickness > 0.02) {
      return Feather3DSculptEngine.extrudeMeshShell(
        baseMesh,
        thickness: thickness,
      ).copyWith(kind: Feather3DMeshKind.lassoFill);
    }
    return baseMesh;
  }

  /// Generates a poseable 3D Mannequin (figure, head bust, or articulated hand)
  /// with configurable pose angles (headYaw, leftArmPitch, rightArmPitch, torsoTwist).
  static Feather3DMeshSurface createMannequin(
    Feather3DMannequinPreset preset, {
    required String layerId,
    Color color = const Color(0xFFD8D2C5),
    Feather3DMaterialKind material = Feather3DMaterialKind.matteClay,
    double headYawDeg = 0.0,
    double leftArmPitchDeg = 0.0,
    double rightArmPitchDeg = 0.0,
    double torsoTwistDeg = 0.0,
  }) {
    final allVerts = <Vec3>[];
    final allIdx = <int>[];
    final allColors = <Color>[];

    void addPart(
      ({List<Vec3> vertices, List<int> indices}) geom, {
      Color? tint,
      Vec3? pivot,
      double rotX = 0.0,
      double rotY = 0.0,
      double rotZ = 0.0,
    }) {
      final offset = allVerts.length;
      final p = pivot ?? Vec3.zero;
      for (final raw in geom.vertices) {
        var v = raw - p;
        if (rotX != 0.0) v = v.rotateX(rotX);
        if (rotY != 0.0) v = v.rotateY(rotY);
        if (rotZ != 0.0) v = v.rotateZ(rotZ);
        allVerts.add(v + p);
        allColors.add(tint ?? color);
      }
      for (final idx in geom.indices) {
        allIdx.add(offset + idx);
      }
    }

    final jointTint = Color.lerp(color, const Color(0xFF64748B), 0.25)!;
    final headYaw = headYawDeg * math.pi / 180.0;
    final lArm = leftArmPitchDeg * math.pi / 180.0;
    final rArm = rightArmPitchDeg * math.pi / 180.0;
    final twist = torsoTwistDeg * math.pi / 180.0;

    switch (preset) {
      case Feather3DMannequinPreset.standingFigure:
      case Feather3DMannequinPreset.actionPose:
        final isAction = preset == Feather3DMannequinPreset.actionPose;
        final leftArmAngle = isAction ? (lArm - 0.85) : lArm;
        final rightArmAngle = isAction ? (rArm + 0.55) : rArm;
        final leftLegAngle = isAction ? 0.35 : 0.0;
        final rightLegAngle = isAction ? -0.32 : 0.0;

        // Pelvis
        addPart(
          _buildSubdividedBox(
            center: const Vec3(0, 1.48, 0),
            hx: 0.24,
            hy: 0.14,
            hz: 0.15,
            steps: 2,
          ),
        );
        // Torso / Ribcage
        addPart(
          _buildSubdividedBox(
            center: const Vec3(0, 1.98, 0),
            hx: 0.28,
            hy: 0.32,
            hz: 0.17,
            steps: 2,
          ),
          pivot: const Vec3(0, 1.65, 0),
          rotY: twist,
        );
        // Neck & Head
        addPart(
          _buildCylinder(
            center: const Vec3(0, 2.38, 0),
            radiusTop: 0.08,
            radiusBottom: 0.09,
            height: 0.18,
            radialSteps: 10,
            heightSteps: 1,
          ),
          tint: jointTint,
        );
        addPart(
          _buildUvSphere(
            center: const Vec3(0, 2.66, 0.02),
            rx: 0.19,
            ry: 0.24,
            rz: 0.21,
            latSteps: 10,
            lonSteps: 14,
          ),
          pivot: const Vec3(0, 2.48, 0),
          rotY: headYaw + twist * 0.5,
        );
        // Shoulders + Arms
        for (final side in [-1.0, 1.0]) {
          final shoulder = Vec3(side * 0.38, 2.22, 0);
          final armPitch = side < 0 ? leftArmAngle : rightArmAngle;
          addPart(
            _buildUvSphere(
              center: shoulder,
              rx: 0.1,
              ry: 0.1,
              rz: 0.1,
              latSteps: 6,
              lonSteps: 8,
            ),
            tint: jointTint,
            pivot: const Vec3(0, 1.65, 0),
            rotY: twist,
          );
          addPart(
            _buildCylinder(
              center: Vec3(side * 0.42, 1.78, 0),
              radiusTop: 0.08,
              radiusBottom: 0.065,
              height: 0.82,
              radialSteps: 10,
              heightSteps: 2,
            ),
            pivot: shoulder,
            rotX: armPitch,
            rotZ: side * (isAction ? 0.28 : 0.12),
          );
        }
        // Legs + Feet
        for (final side in [-1.0, 1.0]) {
          final hip = Vec3(side * 0.15, 1.38, 0);
          final legAngle = side < 0 ? leftLegAngle : rightLegAngle;
          addPart(
            _buildUvSphere(
              center: hip,
              rx: 0.1,
              ry: 0.1,
              rz: 0.1,
              latSteps: 6,
              lonSteps: 8,
            ),
            tint: jointTint,
          );
          addPart(
            _buildCylinder(
              center: Vec3(side * 0.16, 0.72, 0),
              radiusTop: 0.1,
              radiusBottom: 0.07,
              height: 1.32,
              radialSteps: 10,
              heightSteps: 3,
            ),
            pivot: hip,
            rotX: legAngle,
          );
        }
      case Feather3DMannequinPreset.headBust:
        // Loomis-style sculpted head & bust
        addPart(
          _buildUvSphere(
            center: const Vec3(0, 1.52, 0),
            rx: 0.52,
            ry: 0.64,
            rz: 0.58,
            latSteps: 14,
            lonSteps: 20,
          ),
          pivot: const Vec3(0, 1.1, 0),
          rotY: headYaw,
        );
        // Jaw plane
        addPart(
          _buildSubdividedBox(
            center: const Vec3(0, 1.05, 0.16),
            hx: 0.28,
            hy: 0.22,
            hz: 0.32,
            steps: 2,
          ),
          pivot: const Vec3(0, 1.1, 0),
          rotY: headYaw,
        );
        // Nose bridge
        addPart(
          _buildSubdividedBox(
            center: const Vec3(0, 1.42, 0.58),
            hx: 0.07,
            hy: 0.16,
            hz: 0.1,
            steps: 1,
          ),
          tint: jointTint,
          pivot: const Vec3(0, 1.1, 0),
          rotY: headYaw,
        );
        // Neck & shoulders pedestal
        addPart(
          _buildCylinder(
            center: const Vec3(0, 0.68, -0.04),
            radiusTop: 0.24,
            radiusBottom: 0.28,
            height: 0.56,
            radialSteps: 14,
            heightSteps: 2,
          ),
        );
        addPart(
          _buildSubdividedBox(
            center: const Vec3(0, 0.24, -0.04),
            hx: 0.72,
            hy: 0.24,
            hz: 0.34,
            steps: 2,
          ),
        );
      case Feather3DMannequinPreset.articulatedHand:
        // Palm block
        addPart(
          _buildSubdividedBox(
            center: const Vec3(0, 0.75, 0),
            hx: 0.52,
            hy: 0.56,
            hz: 0.14,
            steps: 2,
          ),
        );
        // 4 fingers with bend angle driven by leftArmPitchDeg
        final curl = leftArmPitchDeg * math.pi / 180.0;
        const fingerLengths = [0.72, 0.84, 0.76, 0.6];
        for (var f = 0; f < 4; f++) {
          final fx = -0.38 + f * 0.25;
          final len = fingerLengths[f];
          final knuckle = Vec3(fx, 1.32, 0);
          addPart(
            _buildUvSphere(
              center: knuckle,
              rx: 0.08,
              ry: 0.08,
              rz: 0.08,
              latSteps: 6,
              lonSteps: 8,
            ),
            tint: jointTint,
          );
          addPart(
            _buildCylinder(
              center: Vec3(fx, 1.32 + len * 0.5, 0),
              radiusTop: 0.065,
              radiusBottom: 0.08,
              height: len,
              radialSteps: 8,
              heightSteps: 2,
            ),
            pivot: knuckle,
            rotX: curl,
          );
        }
        // Thumb
        addPart(
          _buildCylinder(
            center: const Vec3(-0.76, 0.78, 0.1),
            radiusTop: 0.075,
            radiusBottom: 0.09,
            height: 0.62,
            radialSteps: 8,
            heightSteps: 2,
          ),
          pivot: const Vec3(-0.52, 0.52, 0.04),
          rotZ: 0.65,
          rotX: rArm * 0.5,
        );
    }

    final normals = Feather3DSculptEngine.recomputeSmoothNormals(
      allVerts,
      allIdx,
    );
    return Feather3DMeshSurface(
      id: 'mannequin_${preset.name}_${_uuid.v4()}',
      layerId: layerId,
      kind: Feather3DMeshKind.mannequin,
      color: color,
      material: material,
      vertices: allVerts,
      normals: normals,
      indices: allIdx,
      vertexColors: allColors,
    );
  }

  static ({List<Vec3> vertices, List<int> indices}) _buildSubdividedBox({
    required Vec3 center,
    required double hx,
    required double hy,
    required double hz,
    required int steps,
  }) {
    final verts = <Vec3>[];
    final idx = <int>[];
    final s = steps.clamp(1, 8);

    void addFace(Vec3 origin, Vec3 uAxis, Vec3 vAxis) {
      final base = verts.length;
      for (var r = 0; r <= s; r++) {
        final v = r / s;
        for (var c = 0; c <= s; c++) {
          final u = c / s;
          verts.add(origin + uAxis * u + vAxis * v);
        }
      }
      final stride = s + 1;
      for (var r = 0; r < s; r++) {
        for (var c = 0; c < s; c++) {
          final a = base + r * stride + c;
          final b = a + 1;
          final d = a + stride;
          final e = d + 1;
          idx.addAll([a, b, e, a, e, d]);
        }
      }
    }

    final x0 = center.x - hx;
    final x1 = center.x + hx;
    final y0 = center.y - hy;
    final y1 = center.y + hy;
    final z0 = center.z - hz;
    final z1 = center.z + hz;
    final dx = Vec3(hx * 2, 0, 0);
    final dy = Vec3(0, hy * 2, 0);
    final dz = Vec3(0, 0, hz * 2);

    addFace(Vec3(x0, y0, z1), dx, dy); // Front +Z
    addFace(Vec3(x1, y0, z0), -dx, dy); // Back -Z
    addFace(Vec3(x1, y0, z1), -dz, dy); // Right +X
    addFace(Vec3(x0, y0, z0), dz, dy); // Left -X
    addFace(Vec3(x0, y1, z1), dx, -dz); // Top +Y
    addFace(Vec3(x0, y0, z0), dx, dz); // Bottom -Y

    return (vertices: verts, indices: idx);
  }

  static ({List<Vec3> vertices, List<int> indices}) _buildUvSphere({
    required Vec3 center,
    required double rx,
    required double ry,
    required double rz,
    required int latSteps,
    required int lonSteps,
  }) {
    final verts = <Vec3>[];
    final idx = <int>[];
    for (var r = 0; r <= latSteps; r++) {
      final phi = (r / latSteps) * math.pi;
      final sp = math.sin(phi);
      final cp = math.cos(phi);
      for (var c = 0; c <= lonSteps; c++) {
        final theta = (c / lonSteps) * math.pi * 2.0;
        verts.add(
          Vec3(
            center.x + rx * sp * math.cos(theta),
            center.y + ry * cp,
            center.z + rz * sp * math.sin(theta),
          ),
        );
      }
    }
    final stride = lonSteps + 1;
    for (var r = 0; r < latSteps; r++) {
      for (var c = 0; c < lonSteps; c++) {
        final a = r * stride + c;
        final b = a + 1;
        final d = a + stride;
        final e = d + 1;
        idx.addAll([a, d, e, a, e, b]);
      }
    }
    return (vertices: verts, indices: idx);
  }

  static ({List<Vec3> vertices, List<int> indices}) _buildCylinder({
    required Vec3 center,
    required double radiusTop,
    required double radiusBottom,
    required double height,
    required int radialSteps,
    required int heightSteps,
  }) {
    final verts = <Vec3>[];
    final idx = <int>[];
    final halfH = height * 0.5;
    for (var r = 0; r <= heightSteps; r++) {
      final t = r / heightSteps;
      final y = center.y - halfH + height * t;
      final rad = radiusBottom + (radiusTop - radiusBottom) * t;
      for (var c = 0; c < radialSteps; c++) {
        final angle = (c / radialSteps) * math.pi * 2.0;
        verts.add(
          Vec3(
            center.x + math.cos(angle) * rad,
            y,
            center.z + math.sin(angle) * rad,
          ),
        );
      }
    }
    for (var r = 0; r < heightSteps; r++) {
      for (var c = 0; c < radialSteps; c++) {
        final cNext = (c + 1) % radialSteps;
        final a = r * radialSteps + c;
        final b = r * radialSteps + cNext;
        final d = (r + 1) * radialSteps + c;
        final e = (r + 1) * radialSteps + cNext;
        idx.addAll([a, b, e, a, e, d]);
      }
    }
    // Bottom & top caps
    final botCenter = verts.length;
    verts.add(Vec3(center.x, center.y - halfH, center.z));
    final topCenter = verts.length;
    verts.add(Vec3(center.x, center.y + halfH, center.z));
    final topStart = heightSteps * radialSteps;
    for (var c = 0; c < radialSteps; c++) {
      final cNext = (c + 1) % radialSteps;
      idx.addAll([botCenter, cNext, c]);
      idx.addAll([topCenter, topStart + c, topStart + cNext]);
    }
    return (vertices: verts, indices: idx);
  }

  static ({List<Vec3> vertices, List<int> indices}) _buildTorus({
    required Vec3 center,
    required double majorRadius,
    required double minorRadius,
    required int majorSteps,
    required int minorSteps,
  }) {
    final verts = <Vec3>[];
    final idx = <int>[];
    for (var i = 0; i < majorSteps; i++) {
      final u = (i / majorSteps) * math.pi * 2.0;
      final cu = math.cos(u);
      final su = math.sin(u);
      for (var j = 0; j < minorSteps; j++) {
        final v = (j / minorSteps) * math.pi * 2.0;
        final cv = math.cos(v);
        final sv = math.sin(v);
        final r = majorRadius + minorRadius * cv;
        verts.add(
          Vec3(
            center.x + r * cu,
            center.y + minorRadius * sv,
            center.z + r * su,
          ),
        );
      }
    }
    for (var i = 0; i < majorSteps; i++) {
      final iNext = (i + 1) % majorSteps;
      for (var j = 0; j < minorSteps; j++) {
        final jNext = (j + 1) % minorSteps;
        final a = i * minorSteps + j;
        final b = iNext * minorSteps + j;
        final c = iNext * minorSteps + jNext;
        final d = i * minorSteps + jNext;
        idx.addAll([a, b, c, a, c, d]);
      }
    }
    return (vertices: verts, indices: idx);
  }

  static ({List<Vec3> vertices, List<int> indices}) _buildArchTube({
    required Vec3 center,
    required double span,
    required double radius,
  }) {
    const pathSteps = 16;
    const radialSteps = 10;
    final verts = <Vec3>[];
    final idx = <int>[];
    for (var i = 0; i <= pathSteps; i++) {
      final t = i / pathSteps;
      final angle = t * math.pi;
      final p = Vec3(
        center.x - math.cos(angle) * span * 0.5,
        center.y - span * 0.25 + math.sin(angle) * span * 0.55,
        center.z,
      );
      final radialDir = Vec3(math.cos(angle), -math.sin(angle), 0).normalized();
      const binormal = Vec3.unitZ;
      for (var s = 0; s < radialSteps; s++) {
        final a = (s / radialSteps) * math.pi * 2.0;
        verts.add(
          p +
              radialDir * (math.cos(a) * radius) +
              binormal * (math.sin(a) * radius),
        );
      }
    }
    for (var i = 0; i < pathSteps; i++) {
      for (var s = 0; s < radialSteps; s++) {
        final sNext = (s + 1) % radialSteps;
        final a = i * radialSteps + s;
        final b = i * radialSteps + sNext;
        final c = (i + 1) * radialSteps + sNext;
        final d = (i + 1) * radialSteps + s;
        idx.addAll([a, b, c, a, c, d]);
      }
    }
    return (vertices: verts, indices: idx);
  }

  static ({List<Vec3> vertices, List<int> indices}) _buildGridPlane({
    required Vec3 center,
    required double width,
    required double depth,
    required int steps,
  }) {
    final verts = <Vec3>[];
    final idx = <int>[];
    final s = steps.clamp(1, 16);
    for (var r = 0; r <= s; r++) {
      final v = (r / s - 0.5) * depth;
      for (var c = 0; c <= s; c++) {
        final u = (c / s - 0.5) * width;
        verts.add(Vec3(center.x + u, center.y, center.z + v));
      }
    }
    final stride = s + 1;
    for (var r = 0; r < s; r++) {
      for (var c = 0; c < s; c++) {
        final a = r * stride + c;
        final b = a + 1;
        final d = a + stride;
        final e = d + 1;
        idx.addAll([a, d, e, a, e, b]);
      }
    }
    return (vertices: verts, indices: idx);
  }
}
