import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:varian/features/drawing_paper/domain/models/feather_3d_scene.dart';

/// Krita / Procreate-style non-destructive 3D Color Grading, Adjustments, and
/// 3D Color Blur operating directly on 3D stroke points and mesh vertex colors.
abstract final class Feather3DAdjustmentService {
  /// Adjusts Hue (`-180..180`), Saturation (`-1..1`), and Brightness (`-1..1`).
  static Feather3DSceneData applyHsl(
    Feather3DSceneData scene, {
    double hueShiftDeg = 0.0,
    double saturationDelta = 0.0,
    double lightnessDelta = 0.0,
    Set<String>? visibleLayerIds,
    Set<String> selectedStrokeIds = const {},
    Set<String> selectedMeshIds = const {},
  }) {
    Color transform(Color c) {
      final hsl = HSLColor.fromColor(c);
      final h = (hsl.hue + hueShiftDeg) % 360.0;
      final s = (hsl.saturation + saturationDelta).clamp(0.0, 1.0);
      final l = (hsl.lightness + lightnessDelta).clamp(0.0, 1.0);
      return hsl
          .withHue(h < 0 ? h + 360.0 : h)
          .withSaturation(s)
          .withLightness(l)
          .toColor()
          .withValues(alpha: c.a);
    }

    return _mapColors(
      scene,
      transform,
      visibleLayerIds: visibleLayerIds,
      selectedStrokeIds: selectedStrokeIds,
      selectedMeshIds: selectedMeshIds,
    );
  }

  /// Adjusts RGB Color Balance across Shadows / Midtones / Highlights.
  static Feather3DSceneData applyColorBalance(
    Feather3DSceneData scene, {
    double redShift = 0.0,
    double greenShift = 0.0,
    double blueShift = 0.0,
    Set<String>? visibleLayerIds,
    Set<String> selectedStrokeIds = const {},
    Set<String> selectedMeshIds = const {},
  }) {
    Color transform(Color c) => Color.from(
      alpha: c.a,
      red: (c.r + redShift).clamp(0.0, 1.0),
      green: (c.g + greenShift).clamp(0.0, 1.0),
      blue: (c.b + blueShift).clamp(0.0, 1.0),
    );

    return _mapColors(
      scene,
      transform,
      visibleLayerIds: visibleLayerIds,
      selectedStrokeIds: selectedStrokeIds,
      selectedMeshIds: selectedMeshIds,
    );
  }

  /// Applies Curves (Contrast & Gamma midtone lift) to all targeted 3D colors.
  static Feather3DSceneData applyCurves(
    Feather3DSceneData scene, {
    double contrast = 0.0, // -1..1
    double gamma = 1.0, // 0.3..2.5
    Set<String>? visibleLayerIds,
    Set<String> selectedStrokeIds = const {},
    Set<String> selectedMeshIds = const {},
  }) {
    final cFactor = (1.0 + contrast.clamp(-0.9, 1.5)).clamp(0.1, 2.5);
    final invGamma = 1.0 / gamma.clamp(0.25, 3.0);

    double curve(double v) {
      final g = math.pow(v.clamp(0.0, 1.0), invGamma).toDouble();
      return ((g - 0.5) * cFactor + 0.5).clamp(0.0, 1.0);
    }

    Color transform(Color c) => Color.from(
      alpha: c.a,
      red: curve(c.r),
      green: curve(c.g),
      blue: curve(c.b),
    );

    return _mapColors(
      scene,
      transform,
      visibleLayerIds: visibleLayerIds,
      selectedStrokeIds: selectedStrokeIds,
      selectedMeshIds: selectedMeshIds,
    );
  }

  /// Remaps luminance of 3D strokes & vertices onto a 3-stop Gradient Map.
  static Feather3DSceneData applyGradientMap(
    Feather3DSceneData scene, {
    required Color shadowColor,
    required Color midtoneColor,
    required Color highlightColor,
    double strength = 1.0,
    Set<String>? visibleLayerIds,
    Set<String> selectedStrokeIds = const {},
    Set<String> selectedMeshIds = const {},
  }) {
    final tStr = strength.clamp(0.0, 1.0);
    Color transform(Color c) {
      final luma = (0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b).clamp(0.0, 1.0);
      final mapped = luma < 0.5
          ? Color.lerp(shadowColor, midtoneColor, luma * 2.0)!
          : Color.lerp(midtoneColor, highlightColor, (luma - 0.5) * 2.0)!;
      return Color.lerp(c, mapped, tStr)!.withValues(alpha: c.a);
    }

    return _mapColors(
      scene,
      transform,
      visibleLayerIds: visibleLayerIds,
      selectedStrokeIds: selectedStrokeIds,
      selectedMeshIds: selectedMeshIds,
    );
  }

  /// 3D Color Blur / Soften tool: smoothly averages neighboring stroke-point
  /// colors and mesh vertex colors inside the brush radius around [screenPos].
  static ({
    List<Feather3DStroke> strokes,
    List<Feather3DMeshSurface> meshes,
    bool changed,
  })
  blurColorAtScreen({
    required Feather3DSceneData scene,
    required Set<String> visibleLayerIds,
    required Size viewportSize,
    required Offset screenPos,
    required double radiusPx,
    required double strength,
    Set<String> selectedStrokeIds = const {},
    Set<String> selectedMeshIds = const {},
  }) {
    final cam = scene.camera;
    final rPx = radiusPx.clamp(12.0, 160.0);
    final str = strength.clamp(0.08, 1.0);
    final scoped = selectedStrokeIds.isNotEmpty || selectedMeshIds.isNotEmpty;
    var anyChanged = false;

    final nextStrokes = <Feather3DStroke>[];
    for (final stroke in scene.strokes) {
      if (!visibleLayerIds.contains(stroke.layerId) ||
          (scoped && !selectedStrokeIds.contains(stroke.id)) ||
          stroke.points.length < 2) {
        nextStrokes.add(stroke);
        continue;
      }
      var strokeChanged = false;
      final newPoints = List<Feather3DStrokePoint>.of(stroke.points);
      for (var i = 0; i < stroke.points.length; i++) {
        final proj = cam.project(stroke.points[i].position, viewportSize);
        if (proj == null) continue;
        final d = (proj.screen - screenPos).distance;
        if (d > rPx) continue;
        final falloff = (1.0 - d / rPx) * str * 0.6;
        final prevC = stroke.points[math.max(0, i - 1)].color ?? stroke.color;
        final curC = stroke.points[i].color ?? stroke.color;
        final nextC =
            stroke.points[math.min(stroke.points.length - 1, i + 1)].color ??
            stroke.color;
        final avg = Color.from(
          alpha: 1.0,
          red: ((prevC.r + curC.r + nextC.r) / 3.0).clamp(0.0, 1.0),
          green: ((prevC.g + curC.g + nextC.g) / 3.0).clamp(0.0, 1.0),
          blue: ((prevC.b + curC.b + nextC.b) / 3.0).clamp(0.0, 1.0),
        );
        final blended = Color.lerp(curC, avg, falloff)!;
        if (blended.toARGB32() != curC.toARGB32()) {
          newPoints[i] = stroke.points[i].copyWith(color: blended);
          strokeChanged = true;
        }
      }
      if (strokeChanged) {
        anyChanged = true;
        nextStrokes.add(stroke.copyWith(points: newPoints));
      } else {
        nextStrokes.add(stroke);
      }
    }

    final nextMeshes = <Feather3DMeshSurface>[];
    for (final mesh in scene.meshes) {
      if (!visibleLayerIds.contains(mesh.layerId) ||
          (scoped && !selectedMeshIds.contains(mesh.id)) ||
          mesh.vertices.isEmpty) {
        nextMeshes.add(mesh);
        continue;
      }
      final neighbors = List.generate(mesh.vertices.length, (_) => <int>[]);
      for (var i = 0; i + 2 < mesh.indices.length; i += 3) {
        final a = mesh.indices[i];
        final b = mesh.indices[i + 1];
        final c = mesh.indices[i + 2];
        if (a < mesh.vertices.length &&
            b < mesh.vertices.length &&
            c < mesh.vertices.length) {
          neighbors[a].addAll([b, c]);
          neighbors[b].addAll([a, c]);
          neighbors[c].addAll([a, b]);
        }
      }
      final vc = List<Color>.generate(mesh.vertices.length, mesh.colorAtVertex);
      var meshChanged = false;
      for (var i = 0; i < mesh.vertices.length; i++) {
        final proj = cam.project(mesh.vertices[i], viewportSize);
        if (proj == null) continue;
        final d = (proj.screen - screenPos).distance;
        if (d > rPx || neighbors[i].isEmpty) continue;
        final falloff = (1.0 - d / rPx) * str * 0.6;
        var sr = mesh.colorAtVertex(i).r;
        var sg = mesh.colorAtVertex(i).g;
        var sb = mesh.colorAtVertex(i).b;
        for (final ni in neighbors[i]) {
          final nc = mesh.colorAtVertex(ni);
          sr += nc.r;
          sg += nc.g;
          sb += nc.b;
        }
        final denom = neighbors[i].length + 1;
        final avg = Color.from(
          alpha: 1.0,
          red: (sr / denom).clamp(0.0, 1.0),
          green: (sg / denom).clamp(0.0, 1.0),
          blue: (sb / denom).clamp(0.0, 1.0),
        );
        final blended = Color.lerp(vc[i], avg, falloff)!;
        if (blended.toARGB32() != vc[i].toARGB32()) {
          vc[i] = blended;
          meshChanged = true;
        }
      }
      if (meshChanged) {
        anyChanged = true;
        nextMeshes.add(mesh.copyWith(vertexColors: vc));
      } else {
        nextMeshes.add(mesh);
      }
    }

    return (strokes: nextStrokes, meshes: nextMeshes, changed: anyChanged);
  }

  static Feather3DSceneData _mapColors(
    Feather3DSceneData scene,
    Color Function(Color) transform, {
    Set<String>? visibleLayerIds,
    Set<String> selectedStrokeIds = const {},
    Set<String> selectedMeshIds = const {},
  }) {
    final scoped = selectedStrokeIds.isNotEmpty || selectedMeshIds.isNotEmpty;
    final nextStrokes = [
      for (final s in scene.strokes)
        if ((visibleLayerIds == null || visibleLayerIds.contains(s.layerId)) &&
            (!scoped || selectedStrokeIds.contains(s.id)))
          s.copyWith(
            color: transform(s.color),
            points: [
              for (final p in s.points)
                p.color != null ? p.copyWith(color: transform(p.color!)) : p,
            ],
          )
        else
          s,
    ];
    final nextMeshes = [
      for (final m in scene.meshes)
        if ((visibleLayerIds == null || visibleLayerIds.contains(m.layerId)) &&
            (!scoped || selectedMeshIds.contains(m.id)))
          m.copyWith(
            color: transform(m.color),
            vertexColors: m.vertexColors == null
                ? null
                : [for (final c in m.vertexColors!) transform(c)],
          )
        else
          m,
    ];
    return scene.copyWith(strokes: nextStrokes, meshes: nextMeshes);
  }
}
