import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:varian/features/drawing_paper/domain/models/feather_3d_scene.dart';

/// Generated triangle mesh representation of a 3D Feather drawing.
class Feather3DGeneratedMesh {
  final List<Vec3> positions;
  final List<Vec3> normals;
  final List<Color> colors;
  final List<int> indices;

  const Feather3DGeneratedMesh({
    required this.positions,
    required this.normals,
    required this.colors,
    required this.indices,
  });

  bool get isEmpty => positions.isEmpty || indices.isEmpty;
}

/// Converts [Feather3DSceneData] strokes into real 3D polygonal meshes and
/// exports spec-compliant `.glb` (Binary glTF 2.0), `.obj` (Wavefront), and
/// `.stl` (3D printing) files just like Feather 3D (`feather.art`).
abstract final class Feather3DExporter {
  /// Builds a watertight tubular 3D triangle mesh from all [strokes]
  /// (optionally filtered by [visibleLayerIds]).
  static Feather3DGeneratedMesh buildMesh(
    Feather3DSceneData scene, {
    Set<String>? visibleLayerIds,
    int radialSegments = 8,
  }) {
    final positions = <Vec3>[];
    final normals = <Vec3>[];
    final colors = <Color>[];
    final indices = <int>[];

    final activeStrokes = [
      for (final stroke in scene.strokes)
        if (visibleLayerIds == null || visibleLayerIds.contains(stroke.layerId))
          stroke,
    ];

    for (final stroke in activeStrokes) {
      if (stroke.points.isEmpty) continue;
      if (stroke.points.length == 1) {
        if (stroke.isFlat) {
          _appendFlatDisc(
            positions: positions,
            normals: normals,
            colors: colors,
            indices: indices,
            center: stroke.points.first.position,
            normal: stroke.points.first.normal,
            radius: math.max(0.015, stroke.baseWidth * 0.5),
            color: (stroke.points.first.color ?? stroke.color).withValues(
              alpha: stroke.opacity,
            ),
          );
        } else {
          _appendDotOctahedron(
            positions: positions,
            normals: normals,
            colors: colors,
            indices: indices,
            center: stroke.points.first.position,
            radius: math.max(0.015, stroke.baseWidth * 0.5),
            color: (stroke.points.first.color ?? stroke.color).withValues(
              alpha: stroke.opacity,
            ),
          );
        }
        continue;
      }

      if (stroke.isFlat) {
        _appendFlatRibbonStroke(
          positions: positions,
          normals: normals,
          colors: colors,
          indices: indices,
          stroke: stroke,
        );
        continue;
      }

      final segs = stroke.exportsAsFlatRibbon ? 4 : radialSegments.clamp(4, 16);
      final flatScale = stroke.exportsAsFlatRibbon
          ? 0.28
          : stroke.exportsAsCalligraphyRibbon
          ? 0.42
          : 1.0;

      final pts = stroke.points;
      final n = pts.length;
      final ringStarts = <int>[];
      Vec3? prevNormal;

      for (var i = 0; i < n; i++) {
        final cur = pts[i];
        final Vec3 tangent;
        if (i == 0) {
          tangent = (pts[1].position - cur.position).normalized();
        } else if (i == n - 1) {
          tangent = (cur.position - pts[n - 2].position).normalized();
        } else {
          final a = (cur.position - pts[i - 1].position).normalized();
          final b = (pts[i + 1].position - cur.position).normalized();
          final sum = a + b;
          tangent = sum.lengthSquared > 1e-6 ? sum.normalized() : a;
        }
        final safeTangent = tangent.lengthSquared > 1e-6 ? tangent : Vec3.unitX;

        // Parallel transport frame to prevent twisting along curves.
        Vec3 frameN;
        if (prevNormal != null) {
          final projected =
              prevNormal - safeTangent * prevNormal.dot(safeTangent);
          frameN = projected.lengthSquared > 1e-6
              ? projected.normalized()
              : _orthogonalTo(safeTangent);
        } else {
          final hint = cur.normal.lengthSquared > 1e-6
              ? cur.normal
              : Vec3.unitY;
          final projected = hint - safeTangent * hint.dot(safeTangent);
          frameN = projected.lengthSquared > 1e-6
              ? projected.normalized()
              : _orthogonalTo(safeTangent);
        }
        prevNormal = frameN;
        final frameB = safeTangent.cross(frameN).normalized();

        // Taper smoothly at start and end like Feather pressure strokes.
        final t = n <= 1 ? 0.5 : i / (n - 1);
        final endTaper = math.min(
          1.0,
          math.min(t * 7.5 + 0.25, (1.0 - t) * 7.5 + 0.25),
        );
        final r = math.max(
          0.006,
          stroke.baseWidth * 0.5 * cur.pressure * endTaper,
        );
        final strokeColor = (cur.color ?? stroke.color).withValues(
          alpha: stroke.opacity,
        );

        ringStarts.add(positions.length);
        for (var s = 0; s < segs; s++) {
          final angle = (s / segs) * math.pi * 2.0;
          final ca = math.cos(angle);
          final sa = math.sin(angle);
          final dir = (frameN * (ca * flatScale) + frameB * sa).normalized();
          final offset = frameN * (ca * r * flatScale) + frameB * (sa * r);
          positions.add(cur.position + offset);
          normals.add(dir.lengthSquared > 1e-6 ? dir : frameN);
          colors.add(strokeColor);
        }
      }

      // Connect adjacent rings into quad strips (2 triangles per quad).
      for (var i = 0; i < n - 1; i++) {
        final r0 = ringStarts[i];
        final r1 = ringStarts[i + 1];
        for (var s = 0; s < segs; s++) {
          final sNext = (s + 1) % segs;
          final a = r0 + s;
          final b = r0 + sNext;
          final c = r1 + sNext;
          final d = r1 + s;
          indices.addAll([a, b, c, a, c, d]);
        }
      }

      // Start & end caps for watertight 3D mesh.
      final firstRing = ringStarts.first;
      final startCenterIdx = positions.length;
      final startTan = (pts[0].position - pts[1].position).normalized();
      positions.add(pts.first.position);
      normals.add(startTan.lengthSquared > 1e-6 ? startTan : -Vec3.unitZ);
      colors.add(
        (pts.first.color ?? stroke.color).withValues(alpha: stroke.opacity),
      );
      for (var s = 0; s < segs; s++) {
        final sNext = (s + 1) % segs;
        indices.addAll([startCenterIdx, firstRing + sNext, firstRing + s]);
      }

      final lastRing = ringStarts.last;
      final endCenterIdx = positions.length;
      final endTan = (pts[n - 1].position - pts[n - 2].position).normalized();
      positions.add(pts.last.position);
      normals.add(endTan.lengthSquared > 1e-6 ? endTan : Vec3.unitZ);
      colors.add(
        (pts.last.color ?? stroke.color).withValues(alpha: stroke.opacity),
      );
      for (var s = 0; s < segs; s++) {
        final sNext = (s + 1) % segs;
        indices.addAll([endCenterIdx, lastRing + s, lastRing + sNext]);
      }
    }

    // Append all Loft, 3D Fill, and Revolve surface meshes (double-sided for
    // crisp visibility from every angle in external 3D viewers & Blender).
    for (final surface in scene.meshes) {
      if (visibleLayerIds != null &&
          !visibleLayerIds.contains(surface.layerId)) {
        continue;
      }
      if (surface.vertices.isEmpty || surface.indices.length < 3) continue;
      final baseOffset = positions.length;
      for (var i = 0; i < surface.vertices.length; i++) {
        positions.add(surface.vertices[i]);
        normals.add(
          i < surface.normals.length ? surface.normals[i] : Vec3.unitY,
        );
        var vc = surface.colorAtVertex(i).withValues(alpha: surface.opacity);
        final em = surface.emissiveAtVertex(i);
        if (em > 0.05) {
          vc = Color.lerp(
            vc,
            Colors.white,
            (em * 0.45).clamp(0.0, 0.7),
          )!.withValues(alpha: surface.opacity);
        }
        colors.add(vc);
      }
      for (var i = 0; i + 2 < surface.indices.length; i += 3) {
        final a = surface.indices[i];
        final b = surface.indices[i + 1];
        final c = surface.indices[i + 2];
        if (a < surface.vertices.length &&
            b < surface.vertices.length &&
            c < surface.vertices.length) {
          indices.addAll([baseOffset + a, baseOffset + b, baseOffset + c]);
          indices.addAll([baseOffset + a, baseOffset + c, baseOffset + b]);
        }
      }
    }

    return Feather3DGeneratedMesh(
      positions: positions,
      normals: normals,
      colors: colors,
      indices: indices,
    );
  }

  /// Exports the 3D drawing as a Wavefront `.obj` mesh with vertex colors and
  /// normals (compatible with Blender, Maya, Unity, Unreal, Cinema4D).
  static Uint8List exportObj(
    Feather3DSceneData scene, {
    Set<String>? visibleLayerIds,
    String objectName = 'VarianFeather3D',
  }) {
    final mesh = buildMesh(scene, visibleLayerIds: visibleLayerIds);
    final sb = StringBuffer()
      ..writeln('# Varian 3D Drawing Studio (Feather-compatible mesh)')
      ..writeln(
        '# Vertices: ${mesh.positions.length}, Triangles: ${mesh.indices.length ~/ 3}',
      )
      ..writeln('o $objectName');

    for (var i = 0; i < mesh.positions.length; i++) {
      final p = mesh.positions[i];
      final c = mesh.colors[i];
      sb.writeln(
        'v ${p.x.toStringAsFixed(5)} ${p.y.toStringAsFixed(5)} ${p.z.toStringAsFixed(5)} '
        '${c.r.toStringAsFixed(4)} ${c.g.toStringAsFixed(4)} ${c.b.toStringAsFixed(4)}',
      );
    }
    for (final n in mesh.normals) {
      sb.writeln(
        'vn ${n.x.toStringAsFixed(5)} ${n.y.toStringAsFixed(5)} ${n.z.toStringAsFixed(5)}',
      );
    }
    for (var i = 0; i + 2 < mesh.indices.length; i += 3) {
      final a = mesh.indices[i] + 1;
      final b = mesh.indices[i + 1] + 1;
      final c = mesh.indices[i + 2] + 1;
      sb.writeln('f $a//$a $b//$b $c//$c');
    }
    return Uint8List.fromList(utf8.encode(sb.toString()));
  }

  /// Exports the 3D drawing as an ASCII `.stl` mesh for 3D printing & CAD.
  static Uint8List exportStl(
    Feather3DSceneData scene, {
    Set<String>? visibleLayerIds,
    String solidName = 'VarianFeather3D',
  }) {
    final mesh = buildMesh(scene, visibleLayerIds: visibleLayerIds);
    final sb = StringBuffer()..writeln('solid $solidName');
    for (var i = 0; i + 2 < mesh.indices.length; i += 3) {
      final a = mesh.positions[mesh.indices[i]];
      final b = mesh.positions[mesh.indices[i + 1]];
      final c = mesh.positions[mesh.indices[i + 2]];
      final fn = (b - a).cross(c - a).normalized();
      sb
        ..writeln(
          '  facet normal ${fn.x.toStringAsFixed(5)} ${fn.y.toStringAsFixed(5)} ${fn.z.toStringAsFixed(5)}',
        )
        ..writeln('    outer loop')
        ..writeln(
          '      vertex ${a.x.toStringAsFixed(5)} ${a.y.toStringAsFixed(5)} ${a.z.toStringAsFixed(5)}',
        )
        ..writeln(
          '      vertex ${b.x.toStringAsFixed(5)} ${b.y.toStringAsFixed(5)} ${b.z.toStringAsFixed(5)}',
        )
        ..writeln(
          '      vertex ${c.x.toStringAsFixed(5)} ${c.y.toStringAsFixed(5)} ${c.z.toStringAsFixed(5)}',
        )
        ..writeln('    endloop')
        ..writeln('  endfacet');
    }
    sb.writeln('endsolid $solidName');
    return Uint8List.fromList(utf8.encode(sb.toString()));
  }

  /// Exports the 3D drawing as a spec-compliant Binary glTF 2.0 (`.glb`) file
  /// with vertex positions, normals, linear RGBA vertex colors, and PBR material.
  static Uint8List exportGlb(
    Feather3DSceneData scene, {
    Set<String>? visibleLayerIds,
    String meshName = 'VarianFeather3D',
  }) {
    var mesh = buildMesh(scene, visibleLayerIds: visibleLayerIds);
    // Guarantee a valid minimal glTF asset even if the canvas has no strokes yet.
    if (mesh.isEmpty) {
      final pos = <Vec3>[];
      final nrm = <Vec3>[];
      final col = <Color>[];
      final idx = <int>[];
      _appendDotOctahedron(
        positions: pos,
        normals: nrm,
        colors: col,
        indices: idx,
        center: Vec3.zero,
        radius: 0.05,
        color: const Color(0xFF4F6EF7),
      );
      mesh = Feather3DGeneratedMesh(
        positions: pos,
        normals: nrm,
        colors: col,
        indices: idx,
      );
    }

    final vertexCount = mesh.positions.length;
    final indexCount = mesh.indices.length;

    final posBytes = Float32List(vertexCount * 3);
    final nrmBytes = Float32List(vertexCount * 3);
    final colBytes = Float32List(vertexCount * 4);
    final idxBytes = Uint32List(indexCount);

    var minX = double.infinity;
    var minY = double.infinity;
    var minZ = double.infinity;
    var maxX = double.negativeInfinity;
    var maxY = double.negativeInfinity;
    var maxZ = double.negativeInfinity;

    for (var i = 0; i < vertexCount; i++) {
      final p = mesh.positions[i];
      final n = mesh.normals[i];
      final c = mesh.colors[i];
      if (p.x < minX) minX = p.x;
      if (p.y < minY) minY = p.y;
      if (p.z < minZ) minZ = p.z;
      if (p.x > maxX) maxX = p.x;
      if (p.y > maxY) maxY = p.y;
      if (p.z > maxZ) maxZ = p.z;

      posBytes[i * 3] = p.x;
      posBytes[i * 3 + 1] = p.y;
      posBytes[i * 3 + 2] = p.z;

      nrmBytes[i * 3] = n.x;
      nrmBytes[i * 3 + 1] = n.y;
      nrmBytes[i * 3 + 2] = n.z;

      // glTF COLOR_0 expects linear-space RGB.
      colBytes[i * 4] = _srgbToLinear(c.r);
      colBytes[i * 4 + 1] = _srgbToLinear(c.g);
      colBytes[i * 4 + 2] = _srgbToLinear(c.b);
      colBytes[i * 4 + 3] = c.a;
    }
    for (var i = 0; i < indexCount; i++) {
      idxBytes[i] = mesh.indices[i];
    }

    final posRaw = posBytes.buffer.asUint8List();
    final nrmRaw = nrmBytes.buffer.asUint8List();
    final colRaw = colBytes.buffer.asUint8List();
    final idxRaw = idxBytes.buffer.asUint8List();

    final posOffset = 0;
    final nrmOffset = posRaw.length;
    final colOffset = nrmOffset + nrmRaw.length;
    final idxOffset = colOffset + colRaw.length;
    final rawBinLength = idxOffset + idxRaw.length;
    final paddedBinLength = (rawBinLength + 3) & ~3;

    final binBuffer = Uint8List(paddedBinLength);
    binBuffer.setRange(posOffset, posOffset + posRaw.length, posRaw);
    binBuffer.setRange(nrmOffset, nrmOffset + nrmRaw.length, nrmRaw);
    binBuffer.setRange(colOffset, colOffset + colRaw.length, colRaw);
    binBuffer.setRange(idxOffset, idxOffset + idxRaw.length, idxRaw);

    // Aggregate painted PBR channels across visible meshes for glTF material factors
    var roughSum = 0.0;
    var metalSum = 0.0;
    var emissiveSum = 0.0;
    var pbrCount = 0;
    for (final surface in scene.meshes) {
      if (visibleLayerIds != null &&
          !visibleLayerIds.contains(surface.layerId)) {
        continue;
      }
      for (var i = 0; i < surface.vertices.length; i++) {
        roughSum += surface.roughnessAtVertex(i);
        metalSum += surface.metallicAtVertex(i);
        emissiveSum += surface.emissiveAtVertex(i);
        pbrCount++;
      }
    }
    final avgRoughness = pbrCount > 0
        ? (roughSum / pbrCount).clamp(0.05, 1.0)
        : 0.65;
    final avgMetallic = pbrCount > 0
        ? (metalSum / pbrCount).clamp(0.0, 1.0)
        : 0.05;
    final avgEmissive = pbrCount > 0
        ? (emissiveSum / pbrCount).clamp(0.0, 1.0)
        : 0.0;

    final gltfJson = {
      'asset': {'version': '2.0', 'generator': 'Varian 3D Drawing Studio'},
      'scene': 0,
      'scenes': [
        {
          'name': meshName,
          'nodes': [0],
        },
      ],
      'nodes': [
        {'name': meshName, 'mesh': 0},
      ],
      'materials': [
        {
          'name': 'FeatherStrokeMaterial',
          'doubleSided': true,
          'pbrMetallicRoughness': {
            'baseColorFactor': [1.0, 1.0, 1.0, 1.0],
            'metallicFactor': avgMetallic,
            'roughnessFactor': avgRoughness,
          },
          if (avgEmissive > 0.05)
            'emissiveFactor': [
              avgEmissive * 0.45,
              avgEmissive * 0.45,
              avgEmissive * 0.45,
            ],
        },
      ],
      'meshes': [
        {
          'name': meshName,
          'primitives': [
            {
              'attributes': {'POSITION': 0, 'NORMAL': 1, 'COLOR_0': 2},
              'indices': 3,
              'material': 0,
            },
          ],
        },
      ],
      'buffers': [
        {'byteLength': paddedBinLength},
      ],
      'bufferViews': [
        {
          'buffer': 0,
          'byteOffset': posOffset,
          'byteLength': posRaw.length,
          'target': 34962,
        },
        {
          'buffer': 0,
          'byteOffset': nrmOffset,
          'byteLength': nrmRaw.length,
          'target': 34962,
        },
        {
          'buffer': 0,
          'byteOffset': colOffset,
          'byteLength': colRaw.length,
          'target': 34962,
        },
        {
          'buffer': 0,
          'byteOffset': idxOffset,
          'byteLength': idxRaw.length,
          'target': 34963,
        },
      ],
      'accessors': [
        {
          'bufferView': 0,
          'componentType': 5126, // FLOAT
          'count': vertexCount,
          'type': 'VEC3',
          'min': [minX, minY, minZ],
          'max': [maxX, maxY, maxZ],
        },
        {
          'bufferView': 1,
          'componentType': 5126, // FLOAT
          'count': vertexCount,
          'type': 'VEC3',
        },
        {
          'bufferView': 2,
          'componentType': 5126, // FLOAT
          'count': vertexCount,
          'type': 'VEC4',
        },
        {
          'bufferView': 3,
          'componentType': 5125, // UNSIGNED_INT
          'count': indexCount,
          'type': 'SCALAR',
        },
      ],
    };

    final jsonBytesRaw = utf8.encode(jsonEncode(gltfJson));
    final paddedJsonLength = (jsonBytesRaw.length + 3) & ~3;
    final jsonChunk = Uint8List(paddedJsonLength)
      ..fillRange(0, paddedJsonLength, 0x20);
    jsonChunk.setRange(0, jsonBytesRaw.length, jsonBytesRaw);

    final totalLength = 12 + 8 + paddedJsonLength + 8 + paddedBinLength;
    final out = ByteData(totalLength);
    var offset = 0;

    // GLB Header: magic "glTF" (0x46546C67), version 2, totalLength
    out.setUint32(offset, 0x46546C67, Endian.little);
    offset += 4;
    out.setUint32(offset, 2, Endian.little);
    offset += 4;
    out.setUint32(offset, totalLength, Endian.little);
    offset += 4;

    // JSON Chunk: length, type 0x4E4F534A ("JSON")
    out.setUint32(offset, paddedJsonLength, Endian.little);
    offset += 4;
    out.setUint32(offset, 0x4E4F534A, Endian.little);
    offset += 4;
    final bytes = out.buffer.asUint8List();
    bytes.setRange(offset, offset + paddedJsonLength, jsonChunk);
    offset += paddedJsonLength;

    // BIN Chunk: length, type 0x004E4942 ("BIN\0")
    out.setUint32(offset, paddedBinLength, Endian.little);
    offset += 4;
    out.setUint32(offset, 0x004E4942, Endian.little);
    offset += 4;
    bytes.setRange(offset, offset + paddedBinLength, binBuffer);

    return bytes;
  }

  static double _srgbToLinear(double c) {
    final clamped = c.clamp(0.0, 1.0);
    if (clamped <= 0.04045) return clamped / 12.92;
    return math.pow((clamped + 0.055) / 1.055, 2.4).toDouble();
  }

  static Vec3 _orthogonalTo(Vec3 v) {
    final ref = v.y.abs() < 0.9 ? Vec3.unitY : Vec3.unitX;
    return v.cross(ref).normalized();
  }

  static void _appendFlatDisc({
    required List<Vec3> positions,
    required List<Vec3> normals,
    required List<Color> colors,
    required List<int> indices,
    required Vec3 center,
    required Vec3 normal,
    required double radius,
    required Color color,
  }) {
    final n = normal.lengthSquared > 1e-6 ? normal.normalized() : Vec3.unitZ;
    final u = _orthogonalTo(n);
    final v = n.cross(u).normalized();
    const segs = 12;
    final centerIdx = positions.length;
    positions.add(center);
    normals.add(n);
    colors.add(color);
    for (var s = 0; s < segs; s++) {
      final a = (s / segs) * math.pi * 2.0;
      positions.add(
        center + u * (math.cos(a) * radius) + v * (math.sin(a) * radius),
      );
      normals.add(n);
      colors.add(color);
    }
    for (var s = 0; s < segs; s++) {
      final a = centerIdx + 1 + s;
      final b = centerIdx + 1 + ((s + 1) % segs);
      indices.addAll([centerIdx, a, b, centerIdx, b, a]);
    }
  }

  static void _appendFlatRibbonStroke({
    required List<Vec3> positions,
    required List<Vec3> normals,
    required List<Color> colors,
    required List<int> indices,
    required Feather3DStroke stroke,
  }) {
    final pts = stroke.points;
    final n = pts.length;
    if (n < 2) return;
    final leftIndices = <int>[];
    final rightIndices = <int>[];
    Vec3? prevSide;

    for (var i = 0; i < n; i++) {
      final cur = pts[i];
      final surfN = cur.normal.lengthSquared > 1e-6
          ? cur.normal.normalized()
          : Vec3.unitZ;
      final Vec3 rawTan;
      if (i == 0) {
        rawTan = pts[1].position - cur.position;
      } else if (i == n - 1) {
        rawTan = cur.position - pts[n - 2].position;
      } else {
        rawTan = pts[i + 1].position - pts[i - 1].position;
      }
      final planarTan = rawTan - surfN * rawTan.dot(surfN);
      final tan = planarTan.lengthSquared > 1e-6
          ? planarTan.normalized()
          : _orthogonalTo(surfN);
      var side = tan.cross(surfN);
      side = side.lengthSquared > 1e-6 ? side.normalized() : _orthogonalTo(tan);
      if (prevSide != null && side.dot(prevSide) < 0) side = -side;
      prevSide = side;

      final t = n <= 1 ? 0.5 : i / (n - 1);
      final endTaper = math.min(
        1.0,
        math.min(t * 7.5 + 0.35, (1.0 - t) * 7.5 + 0.35),
      );
      final hw = math.max(
        0.008,
        stroke.baseWidth * 0.5 * cur.pressure * endTaper,
      );
      final col = (cur.color ?? stroke.color).withValues(alpha: stroke.opacity);
      leftIndices.add(positions.length);
      positions.add(cur.position - side * hw);
      normals.add(surfN);
      colors.add(col);
      rightIndices.add(positions.length);
      positions.add(cur.position + side * hw);
      normals.add(surfN);
      colors.add(col);
    }

    for (var i = 0; i < n - 1; i++) {
      final l0 = leftIndices[i];
      final r0 = rightIndices[i];
      final l1 = leftIndices[i + 1];
      final r1 = rightIndices[i + 1];
      // Double-sided flat planar quad strip so visible from front & back
      indices.addAll([l0, r0, r1, l0, r1, l1]);
      indices.addAll([l0, r1, r0, l0, l1, r1]);
    }
  }

  static void _appendDotOctahedron({
    required List<Vec3> positions,
    required List<Vec3> normals,
    required List<Color> colors,
    required List<int> indices,
    required Vec3 center,
    required double radius,
    required Color color,
  }) {
    final base = positions.length;
    final dirs = const [
      Vec3(0, 1, 0),
      Vec3(1, 0, 0),
      Vec3(0, 0, 1),
      Vec3(-1, 0, 0),
      Vec3(0, 0, -1),
      Vec3(0, -1, 0),
    ];
    for (final d in dirs) {
      positions.add(center + d * radius);
      normals.add(d);
      colors.add(color);
    }
    indices.addAll([
      base + 0,
      base + 1,
      base + 2,
      base + 0,
      base + 2,
      base + 3,
      base + 0,
      base + 3,
      base + 4,
      base + 0,
      base + 4,
      base + 1,
      base + 5,
      base + 2,
      base + 1,
      base + 5,
      base + 3,
      base + 2,
      base + 5,
      base + 4,
      base + 3,
      base + 5,
      base + 1,
      base + 4,
    ]);
  }
}
