import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import 'package:varian/features/drawing_paper/domain/models/feather_3d_scene.dart';
import 'package:varian/features/drawing_paper/domain/services/feather_3d_sculpt_engine.dart';

/// Pure-Dart `.GLB` (Binary glTF 2.0) and `.OBJ` (Wavefront) importer for
/// 3D Drawing Studio with automatic floor-ground normalization and smart
/// spatial vertex-clustering LOD so external & AI-generated 3D models stay
/// responsive for 3D painting, sculpting, and overpainting.
abstract final class Feather3DImportService {
  static const _uuid = Uuid();

  /// Imports raw `.glb` or `.obj` bytes (auto-detected by GLB magic or extension).
  static Feather3DMeshSurface? importBytes(
    Uint8List bytes, {
    required String fileName,
    required String layerId,
    Color fallbackColor = const Color(0xFFDCE2EE),
    Feather3DMaterialKind material = Feather3DMaterialKind.matteClay,
    int maxTriangles = 5500,
    double targetExtent = 2.6,
  }) {
    if (bytes.isEmpty) return null;
    final isGlb =
        bytes.length >= 12 &&
        bytes[0] == 0x67 && // 'g'
        bytes[1] == 0x6C && // 'l'
        bytes[2] == 0x54 && // 'T'
        bytes[3] == 0x46; // 'F'

    final parsed = isGlb || fileName.toLowerCase().endsWith('.glb')
        ? _parseGlb(bytes, fallbackColor: fallbackColor)
        : _parseObj(bytes, fallbackColor: fallbackColor);
    if (parsed == null ||
        parsed.vertices.isEmpty ||
        parsed.indices.length < 3) {
      return null;
    }

    var verts = parsed.vertices;
    var indices = parsed.indices;
    var colors = parsed.colors;

    // Auto-normalize scale & center onto y = 0 floor.
    verts = _normalizeToStudioStage(verts, targetExtent: targetExtent);

    // Smart spatial decimation when triangle count exceeds interactive budget.
    if (indices.length ~/ 3 > maxTriangles) {
      final dec = _decimateBySpatialGrid(
        vertices: verts,
        indices: indices,
        colors: colors,
        maxTriangles: maxTriangles,
      );
      verts = dec.vertices;
      indices = dec.indices;
      colors = dec.colors;
    }

    final normals = Feather3DSculptEngine.recomputeSmoothNormals(
      verts,
      indices,
    );
    return Feather3DMeshSurface(
      id: 'imp_${_uuid.v4()}',
      layerId: layerId,
      kind: Feather3DMeshKind.imported,
      color: fallbackColor,
      material: material,
      vertices: verts,
      normals: normals,
      indices: indices,
      vertexColors: colors,
    );
  }

  static ({List<Vec3> vertices, List<int> indices, List<Color>? colors})?
  _parseObj(Uint8List bytes, {required Color fallbackColor}) {
    final text = utf8.decode(bytes, allowMalformed: true);
    final verts = <Vec3>[];
    final colors = <Color>[];
    var hasVertexColors = false;
    final indices = <int>[];

    for (final rawLine in const LineSplitter().convert(text)) {
      final line = rawLine.trim();
      if (line.isEmpty || line.startsWith('#')) continue;
      if (line.startsWith('v ')) {
        final parts = line.split(RegExp(r'\s+'));
        if (parts.length >= 4) {
          final x = double.tryParse(parts[1]) ?? 0.0;
          final y = double.tryParse(parts[2]) ?? 0.0;
          final z = double.tryParse(parts[3]) ?? 0.0;
          verts.add(Vec3(x, y, z));
          if (parts.length >= 7) {
            final r = (double.tryParse(parts[4]) ?? 0.85).clamp(0.0, 1.0);
            final g = (double.tryParse(parts[5]) ?? 0.85).clamp(0.0, 1.0);
            final b = (double.tryParse(parts[6]) ?? 0.85).clamp(0.0, 1.0);
            colors.add(Color.from(alpha: 1.0, red: r, green: g, blue: b));
            hasVertexColors = true;
          } else {
            colors.add(fallbackColor);
          }
        }
      } else if (line.startsWith('f ')) {
        final parts = line.split(RegExp(r'\s+'));
        final faceIdx = <int>[];
        for (var i = 1; i < parts.length; i++) {
          final token = parts[i].split('/').first;
          final rawIdx = int.tryParse(token);
          if (rawIdx == null || rawIdx == 0) continue;
          final resolved = rawIdx > 0 ? rawIdx - 1 : verts.length + rawIdx;
          if (resolved >= 0 && resolved < verts.length) {
            faceIdx.add(resolved);
          }
        }
        // Fan-triangulate quads & n-gons.
        for (var i = 1; i + 1 < faceIdx.length; i++) {
          indices.addAll([faceIdx[0], faceIdx[i], faceIdx[i + 1]]);
        }
      }
    }

    if (verts.isEmpty || indices.length < 3) return null;
    return (
      vertices: verts,
      indices: indices,
      colors: hasVertexColors && colors.length == verts.length ? colors : null,
    );
  }

  static ({List<Vec3> vertices, List<int> indices, List<Color>? colors})?
  _parseGlb(Uint8List bytes, {required Color fallbackColor}) {
    if (bytes.length < 20) return null;
    final bd = ByteData.sublistView(bytes);
    final magic = bd.getUint32(0, Endian.little);
    if (magic != 0x46546C67) return null; // 'glTF'

    Map<String, dynamic>? jsonRoot;
    Uint8List? binChunk;
    var offset = 12;
    while (offset + 8 <= bytes.length) {
      final chunkLen = bd.getUint32(offset, Endian.little);
      final chunkType = bd.getUint32(offset + 4, Endian.little);
      final dataStart = offset + 8;
      final dataEnd = math.min(bytes.length, dataStart + chunkLen);
      if (chunkType == 0x4E4F534A) {
        // JSON
        final jsonText = utf8.decode(
          bytes.sublist(dataStart, dataEnd),
          allowMalformed: true,
        );
        final decoded = jsonDecode(jsonText);
        if (decoded is Map<String, dynamic>) jsonRoot = decoded;
      } else if (chunkType == 0x004E4942) {
        // BIN
        binChunk = bytes.sublist(dataStart, dataEnd);
      }
      offset = dataEnd;
    }

    if (jsonRoot == null || binChunk == null) return null;
    final accessors = jsonRoot['accessors'] as List<dynamic>? ?? const [];
    final bufferViews = jsonRoot['bufferViews'] as List<dynamic>? ?? const [];
    final meshes = jsonRoot['meshes'] as List<dynamic>? ?? const [];
    final materials = jsonRoot['materials'] as List<dynamic>? ?? const [];
    if (meshes.isEmpty) return null;

    final binData = ByteData.sublistView(binChunk);
    final outVerts = <Vec3>[];
    final outColors = <Color>[];
    var anyVertexColor = false;
    final outIndices = <int>[];

    for (final rawMesh in meshes) {
      if (rawMesh is! Map) continue;
      final primitives = rawMesh['primitives'] as List<dynamic>? ?? const [];
      for (final rawPrim in primitives) {
        if (rawPrim is! Map) continue;
        final attrs = rawPrim['attributes'] as Map? ?? const {};
        final posAccIdx = attrs['POSITION'] as int?;
        if (posAccIdx == null || posAccIdx >= accessors.length) continue;

        final posFloats = _readAccessorFloats(
          binData,
          accessors[posAccIdx] as Map,
          bufferViews,
          3,
        );
        if (posFloats == null || posFloats.isEmpty) continue;

        final vertCount = posFloats.length ~/ 3;
        final baseVertex = outVerts.length;
        for (var i = 0; i < vertCount; i++) {
          outVerts.add(
            Vec3(posFloats[i * 3], posFloats[i * 3 + 1], posFloats[i * 3 + 2]),
          );
        }

        // Resolve primitive material baseColorFactor fallback
        var matColor = fallbackColor;
        final matIdx = rawPrim['material'] as int?;
        if (matIdx != null && matIdx >= 0 && matIdx < materials.length) {
          final mat = materials[matIdx];
          if (mat is Map) {
            final pbr = mat['pbrMetallicRoughness'];
            if (pbr is Map && pbr['baseColorFactor'] is List) {
              final f = pbr['baseColorFactor'] as List;
              if (f.length >= 3) {
                matColor = Color.from(
                  alpha: f.length >= 4
                      ? (f[3] as num).toDouble().clamp(0.0, 1.0)
                      : 1.0,
                  red: (f[0] as num).toDouble().clamp(0.0, 1.0),
                  green: (f[1] as num).toDouble().clamp(0.0, 1.0),
                  blue: (f[2] as num).toDouble().clamp(0.0, 1.0),
                );
              }
            }
          }
        }

        final colorAccIdx = attrs['COLOR_0'] as int?;
        if (colorAccIdx != null && colorAccIdx < accessors.length) {
          final colAcc = accessors[colorAccIdx] as Map;
          final comps = colAcc['type'] == 'VEC4' ? 4 : 3;
          final colFloats = _readAccessorNormalizedColors(
            binData,
            colAcc,
            bufferViews,
            comps,
          );
          if (colFloats != null && colFloats.length >= vertCount * comps) {
            anyVertexColor = true;
            for (var i = 0; i < vertCount; i++) {
              final r = colFloats[i * comps].clamp(0.0, 1.0);
              final g = colFloats[i * comps + 1].clamp(0.0, 1.0);
              final b = colFloats[i * comps + 2].clamp(0.0, 1.0);
              final a = comps == 4
                  ? colFloats[i * comps + 3].clamp(0.0, 1.0)
                  : 1.0;
              outColors.add(Color.from(alpha: a, red: r, green: g, blue: b));
            }
          } else {
            outColors.addAll(List<Color>.filled(vertCount, matColor));
          }
        } else {
          outColors.addAll(List<Color>.filled(vertCount, matColor));
        }

        final idxAccIdx = rawPrim['indices'] as int?;
        if (idxAccIdx != null && idxAccIdx < accessors.length) {
          final primIdx = _readAccessorIndices(
            binData,
            accessors[idxAccIdx] as Map,
            bufferViews,
          );
          for (final id in primIdx) {
            if (id >= 0 && id < vertCount) {
              outIndices.add(baseVertex + id);
            }
          }
        } else {
          for (var i = 0; i + 2 < vertCount; i += 3) {
            outIndices.addAll([
              baseVertex + i,
              baseVertex + i + 1,
              baseVertex + i + 2,
            ]);
          }
        }
      }
    }

    if (outVerts.isEmpty || outIndices.length < 3) return null;
    return (
      vertices: outVerts,
      indices: outIndices,
      colors: anyVertexColor || outColors.length == outVerts.length
          ? outColors
          : null,
    );
  }

  static List<double>? _readAccessorFloats(
    ByteData bin,
    Map accessor,
    List<dynamic> bufferViews,
    int components,
  ) {
    final bvIdx = accessor['bufferView'] as int?;
    final count = accessor['count'] as int? ?? 0;
    final compType = accessor['componentType'] as int? ?? 5126;
    if (bvIdx == null || bvIdx >= bufferViews.length || count <= 0) return null;
    if (compType != 5126) return null; // FLOAT
    final bv = bufferViews[bvIdx] as Map;
    final baseOffset =
        (bv['byteOffset'] as int? ?? 0) + (accessor['byteOffset'] as int? ?? 0);
    final stride = bv['byteStride'] as int? ?? (components * 4);
    final out = <double>[];
    for (var i = 0; i < count; i++) {
      final pos = baseOffset + i * stride;
      if (pos + components * 4 > bin.lengthInBytes) break;
      for (var c = 0; c < components; c++) {
        out.add(bin.getFloat32(pos + c * 4, Endian.little));
      }
    }
    return out;
  }

  static List<double>? _readAccessorNormalizedColors(
    ByteData bin,
    Map accessor,
    List<dynamic> bufferViews,
    int components,
  ) {
    final bvIdx = accessor['bufferView'] as int?;
    final count = accessor['count'] as int? ?? 0;
    final compType = accessor['componentType'] as int? ?? 5126;
    if (bvIdx == null || bvIdx >= bufferViews.length || count <= 0) return null;
    final bv = bufferViews[bvIdx] as Map;
    final baseOffset =
        (bv['byteOffset'] as int? ?? 0) + (accessor['byteOffset'] as int? ?? 0);
    final compBytes = switch (compType) {
      5121 => 1, // UNSIGNED_BYTE
      5123 => 2, // UNSIGNED_SHORT
      _ => 4, // FLOAT
    };
    final stride = bv['byteStride'] as int? ?? (components * compBytes);
    final out = <double>[];
    for (var i = 0; i < count; i++) {
      final pos = baseOffset + i * stride;
      if (pos + components * compBytes > bin.lengthInBytes) break;
      for (var c = 0; c < components; c++) {
        final v = switch (compType) {
          5121 => bin.getUint8(pos + c) / 255.0,
          5123 => bin.getUint16(pos + c * 2, Endian.little) / 65535.0,
          _ => bin.getFloat32(pos + c * 4, Endian.little),
        };
        out.add(v.clamp(0.0, 1.0));
      }
    }
    return out;
  }

  static List<int> _readAccessorIndices(
    ByteData bin,
    Map accessor,
    List<dynamic> bufferViews,
  ) {
    final bvIdx = accessor['bufferView'] as int?;
    final count = accessor['count'] as int? ?? 0;
    final compType = accessor['componentType'] as int? ?? 5123;
    if (bvIdx == null || bvIdx >= bufferViews.length || count <= 0) {
      return const [];
    }
    final bv = bufferViews[bvIdx] as Map;
    final baseOffset =
        (bv['byteOffset'] as int? ?? 0) + (accessor['byteOffset'] as int? ?? 0);
    final compBytes = switch (compType) {
      5121 => 1,
      5123 => 2,
      5125 => 4,
      _ => 2,
    };
    final stride = bv['byteStride'] as int? ?? compBytes;
    final out = <int>[];
    for (var i = 0; i < count; i++) {
      final pos = baseOffset + i * stride;
      if (pos + compBytes > bin.lengthInBytes) break;
      final idx = switch (compType) {
        5121 => bin.getUint8(pos),
        5123 => bin.getUint16(pos, Endian.little),
        5125 => bin.getUint32(pos, Endian.little),
        _ => bin.getUint16(pos, Endian.little),
      };
      out.add(idx);
    }
    return out;
  }

  static List<Vec3> _normalizeToStudioStage(
    List<Vec3> verts, {
    required double targetExtent,
  }) {
    var minX = double.infinity;
    var minY = double.infinity;
    var minZ = double.infinity;
    var maxX = double.negativeInfinity;
    var maxY = double.negativeInfinity;
    var maxZ = double.negativeInfinity;
    for (final v in verts) {
      if (v.x < minX) minX = v.x;
      if (v.y < minY) minY = v.y;
      if (v.z < minZ) minZ = v.z;
      if (v.x > maxX) maxX = v.x;
      if (v.y > maxY) maxY = v.y;
      if (v.z > maxZ) maxZ = v.z;
    }
    final extent = math.max(
      1e-4,
      math.max(maxX - minX, math.max(maxY - minY, maxZ - minZ)),
    );
    final scale = targetExtent / extent;
    final cx = (minX + maxX) * 0.5;
    final cz = (minZ + maxZ) * 0.5;
    return [
      for (final v in verts)
        Vec3((v.x - cx) * scale, (v.y - minY) * scale, (v.z - cz) * scale),
    ];
  }

  /// Fast spatial grid vertex clustering decimation keeping interactive frame
  /// rates smooth even when importing dense AI-generated 3D meshes.
  static ({List<Vec3> vertices, List<int> indices, List<Color>? colors})
  _decimateBySpatialGrid({
    required List<Vec3> vertices,
    required List<int> indices,
    required List<Color>? colors,
    required int maxTriangles,
  }) {
    final currentTris = indices.length ~/ 3;
    final ratio = math.sqrt(maxTriangles / math.max(1, currentTris));
    final cells = (ratio * 42.0).round().clamp(14, 48);

    var minX = double.infinity;
    var minY = double.infinity;
    var minZ = double.infinity;
    var maxX = double.negativeInfinity;
    var maxY = double.negativeInfinity;
    var maxZ = double.negativeInfinity;
    for (final v in vertices) {
      if (v.x < minX) minX = v.x;
      if (v.y < minY) minY = v.y;
      if (v.z < minZ) minZ = v.z;
      if (v.x > maxX) maxX = v.x;
      if (v.y > maxY) maxY = v.y;
      if (v.z > maxZ) maxZ = v.z;
    }
    final spanX = math.max(1e-4, maxX - minX);
    final spanY = math.max(1e-4, maxY - minY);
    final spanZ = math.max(1e-4, maxZ - minZ);

    final cellToNewIndex = <(int, int, int), int>{};
    final posSum = <Vec3>[];
    final colR = <double>[];
    final colG = <double>[];
    final colB = <double>[];
    final counts = <int>[];
    final remap = List<int>.filled(vertices.length, 0);

    for (var i = 0; i < vertices.length; i++) {
      final v = vertices[i];
      final gx = ((v.x - minX) / spanX * cells).floor();
      final gy = ((v.y - minY) / spanY * cells).floor();
      final gz = ((v.z - minZ) / spanZ * cells).floor();
      final key = (gx, gy, gz);
      var ni = cellToNewIndex[key];
      if (ni == null) {
        ni = posSum.length;
        cellToNewIndex[key] = ni;
        posSum.add(v);
        if (colors != null) {
          colR.add(colors[i].r);
          colG.add(colors[i].g);
          colB.add(colors[i].b);
        }
        counts.add(1);
      } else {
        posSum[ni] = posSum[ni] + v;
        if (colors != null) {
          colR[ni] += colors[i].r;
          colG[ni] += colors[i].g;
          colB[ni] += colors[i].b;
        }
        counts[ni]++;
      }
      remap[i] = ni;
    }

    final newVerts = [
      for (var i = 0; i < posSum.length; i++) posSum[i] / counts[i].toDouble(),
    ];
    final newColors = colors == null
        ? null
        : [
            for (var i = 0; i < posSum.length; i++)
              Color.from(
                alpha: 1.0,
                red: (colR[i] / counts[i]).clamp(0.0, 1.0),
                green: (colG[i] / counts[i]).clamp(0.0, 1.0),
                blue: (colB[i] / counts[i]).clamp(0.0, 1.0),
              ),
          ];

    final newIndices = <int>[];
    for (var i = 0; i + 2 < indices.length; i += 3) {
      final a = remap[indices[i]];
      final b = remap[indices[i + 1]];
      final c = remap[indices[i + 2]];
      if (a != b && b != c && a != c) {
        newIndices.addAll([a, b, c]);
      }
    }

    return (vertices: newVerts, indices: newIndices, colors: newColors);
  }
}
