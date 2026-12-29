import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:varian/features/drawing_paper/domain/models/brush_engine_config.dart';
import 'package:varian/features/drawing_paper/domain/models/feather_3d_scene.dart';
import 'package:varian/features/drawing_paper/domain/services/brush_engines/saier_capy_engine.dart';
import 'package:varian/features/drawing_paper/domain/services/feather_3d_mesh_ops.dart';

/// Complete 3D Paint Engine toolset inspired by Krita, Procreate 3D, and Feather 3D.
enum Feather3DPaintMode {
  pigment('Pigment', 'Kubelka-Munk spectral pigment paint on 3D surfaces'),
  oilWet('Wet Oil', 'Picks up and carries wet surface paint as you stroke'),
  watercolor('Watercolor', 'Translucent paper-tooth wash with soft bleed'),
  gouache('Gouache', 'Rich velvety matte opaque paint'),
  acrylic('Acrylic', 'Vibrant satin opaque coverage'),
  airbrush('Airbrush', 'Soft feathered Gaussian mist for smooth shading'),
  wetSmudge('Wet Mix', 'Blends existing 3D colors together spectrally'),
  dodgeLight('Highlight', 'Brightens and warms lit 3D edges (Dodge)'),
  burnShadow('Shadow', 'Deepens and cools 3D creases (Burn)'),
  colorize(
    'Colorize',
    'Re-hues existing 3D paint while keeping light/dark values',
  ),
  bucketFill('Bucket Fill', 'ColorDrop flood-fill on meshes or closed strokes'),
  gradient('Gradient', 'Drag to paint linear or radial 3D color gradients');

  final String label;
  final String description;
  const Feather3DPaintMode(this.label, this.description);

  static Feather3DPaintMode fromName(String? name) {
    for (final v in values) {
      if (v.name == name) return v;
    }
    return Feather3DPaintMode.pigment;
  }
}

/// Pigment compositing blend modes for 3D surface painting (Krita / Procreate parity).
enum Feather3DPaintBlendMode {
  spectral('Spectral KM'),
  normal('Normal'),
  multiply('Multiply'),
  screen('Screen'),
  overlay('Overlay'),
  hue('Hue');

  final String label;
  const Feather3DPaintBlendMode(this.label);
}

/// Target PBR material channel for Procreate 3D-style surface painting.
enum Feather3DPbrChannel {
  albedo('Color', 'Paint base pigment color (Albedo)'),
  roughness('Rough', 'Paint matte (high) vs glossy mirror (low) finish'),
  metallic('Metal', 'Paint raw metallic reflectance locally'),
  emissive('Glow', 'Paint self-illuminating neon emissive glow');

  final String label;
  final String description;
  const Feather3DPbrChannel(this.label, this.description);
}

/// Mutable state carried across a single wet-oil or wet-smudge paint dab.
class Feather3DWetPaintCarry {
  Color? carriedColor;
  double paintLoad;

  Feather3DWetPaintCarry({this.carriedColor, this.paintLoad = 1.0});

  void reset(Color initialColor) {
    carriedColor = initialColor;
    paintLoad = 1.0;
  }
}

/// Physical-pigment 3D Surface & Vertex Paint Engine powered by Kubelka-Munk
/// [SpectralPigmentMixer] and [CapyPaperTooth] textures.
///
/// Paints directly onto existing [Feather3DStrokePoint]s and
/// [Feather3DMeshSurface] vertices (polypaint) without creating duplicate
/// floating strokes, and supports 3D ColorDrop Bucket Fill, 3D Linear/Radial
/// Gradients, Wet Oil / Watercolor / Gouache / Acrylic / Airbrush / Smudge /
/// Highlight / Shadow / Colorize, plus mesh subdivision for finer paint detail.
abstract final class Feather3DPaintEngine {
  /// Blends [dst] and [src] with strength [alpha] using [blendMode].
  static Color compositePigment(
    Color dst,
    Color src,
    double alpha,
    Feather3DPaintBlendMode blendMode,
  ) {
    final t = alpha.clamp(0.0, 1.0);
    if (t <= 0.001) return dst;

    switch (blendMode) {
      case Feather3DPaintBlendMode.spectral:
        return SpectralPigmentMixer.mix(dst, src, t);
      case Feather3DPaintBlendMode.normal:
        return Color.lerp(dst, src, t)!;
      case Feather3DPaintBlendMode.multiply:
        final mul = Color.from(
          alpha: dst.a,
          red: (dst.r * src.r).clamp(0.0, 1.0),
          green: (dst.g * src.g).clamp(0.0, 1.0),
          blue: (dst.b * src.b).clamp(0.0, 1.0),
        );
        return Color.lerp(dst, mul, t)!;
      case Feather3DPaintBlendMode.screen:
        final scr = Color.from(
          alpha: dst.a,
          red: (1.0 - (1.0 - dst.r) * (1.0 - src.r)).clamp(0.0, 1.0),
          green: (1.0 - (1.0 - dst.g) * (1.0 - src.g)).clamp(0.0, 1.0),
          blue: (1.0 - (1.0 - dst.b) * (1.0 - src.b)).clamp(0.0, 1.0),
        );
        return Color.lerp(dst, scr, t)!;
      case Feather3DPaintBlendMode.overlay:
        double ov(double b, double s) =>
            b < 0.5 ? (2.0 * b * s) : (1.0 - 2.0 * (1.0 - b) * (1.0 - s));
        final over = Color.from(
          alpha: dst.a,
          red: ov(dst.r, src.r).clamp(0.0, 1.0),
          green: ov(dst.g, src.g).clamp(0.0, 1.0),
          blue: ov(dst.b, src.b).clamp(0.0, 1.0),
        );
        return Color.lerp(dst, over, t)!;
      case Feather3DPaintBlendMode.hue:
        final dstHsl = HSLColor.fromColor(dst);
        final srcHsl = HSLColor.fromColor(src);
        final shifted = dstHsl
            .withHue(srcHsl.hue)
            .withSaturation(
              (dstHsl.saturation * 0.35 + srcHsl.saturation * 0.65).clamp(
                0.0,
                1.0,
              ),
            )
            .toColor();
        return Color.lerp(dst, shifted, t)!;
    }
  }

  /// Applies a single paint brush dab at [screenPos] onto visible 3D strokes
  /// and 3D meshes (scoped to selection when [selectedStrokeIds] /
  /// [selectedMeshIds] are non-empty).
  static ({
    List<Feather3DStroke> strokes,
    List<Feather3DMeshSurface> meshes,
    bool changed,
  })
  paintAtScreen({
    required Feather3DSceneData scene,
    required Set<String> visibleLayerIds,
    required Size viewportSize,
    required Offset screenPos,
    required Color paintColor,
    required Feather3DPaintMode mode,
    required Feather3DPaintBlendMode blendMode,
    required double radiusPx,
    required double flow,
    required CapyPaperTexture grainTexture,
    required Feather3DWetPaintCarry wetCarry,
    Feather3DPbrChannel pbrChannel = Feather3DPbrChannel.albedo,
    double pbrValue = 0.85,
    bool alphaLock = false,
    Set<String> selectedStrokeIds = const {},
    Set<String> selectedMeshIds = const {},
  }) {
    final cam = scene.camera;
    final scoped = selectedStrokeIds.isNotEmpty || selectedMeshIds.isNotEmpty;
    final effectiveRadius = switch (mode) {
      Feather3DPaintMode.airbrush => radiusPx * 1.65,
      Feather3DPaintMode.watercolor => radiusPx * 1.35,
      Feather3DPaintMode.wetSmudge => radiusPx * 1.2,
      _ => radiusPx,
    }.clamp(10.0, 180.0);

    // Procreate 3D-style local PBR Channel painting (Roughness / Metallic / Emissive)
    if (pbrChannel != Feather3DPbrChannel.albedo) {
      var changed = false;
      final target = pbrValue.clamp(0.0, 1.0);
      final nextMeshes = <Feather3DMeshSurface>[];
      for (final mesh in scene.meshes) {
        final eligible =
            visibleLayerIds.contains(mesh.layerId) &&
            (!scoped || selectedMeshIds.contains(mesh.id));
        if (!eligible || mesh.vertices.isEmpty) {
          nextMeshes.add(mesh);
          continue;
        }
        final values = List<double>.generate(mesh.vertices.length, (i) {
          return switch (pbrChannel) {
            Feather3DPbrChannel.roughness => mesh.roughnessAtVertex(i),
            Feather3DPbrChannel.metallic => mesh.metallicAtVertex(i),
            Feather3DPbrChannel.emissive => mesh.emissiveAtVertex(i),
            Feather3DPbrChannel.albedo => 0.0,
          };
        });
        var meshChanged = false;
        for (var i = 0; i < mesh.vertices.length; i++) {
          final proj = cam.project(mesh.vertices[i], viewportSize);
          if (proj == null) continue;
          final dist = (proj.screen - screenPos).distance;
          if (dist > effectiveRadius) continue;
          final falloff = (1.0 - dist / effectiveRadius).clamp(0.0, 1.0);
          final alpha = (flow * falloff * falloff).clamp(0.0, 1.0);
          final nextVal = (values[i] + (target - values[i]) * alpha).clamp(
            0.0,
            1.0,
          );
          if ((nextVal - values[i]).abs() > 0.002) {
            values[i] = nextVal;
            meshChanged = true;
            changed = true;
          }
        }
        if (meshChanged) {
          nextMeshes.add(switch (pbrChannel) {
            Feather3DPbrChannel.roughness => mesh.copyWith(
              vertexRoughness: values,
            ),
            Feather3DPbrChannel.metallic => mesh.copyWith(
              vertexMetallic: values,
            ),
            Feather3DPbrChannel.emissive => mesh.copyWith(
              vertexEmissive: values,
            ),
            Feather3DPbrChannel.albedo => mesh,
          });
        } else {
          nextMeshes.add(mesh);
        }
      }
      return (strokes: scene.strokes, meshes: nextMeshes, changed: changed);
    }

    // Sample average existing surface color under brush for Wet Oil / Wet Mix.
    Color? sampledSurface;
    if (mode == Feather3DPaintMode.oilWet ||
        mode == Feather3DPaintMode.wetSmudge) {
      sampledSurface = _sampleNearbyColor(
        scene: scene,
        visibleLayerIds: visibleLayerIds,
        viewportSize: viewportSize,
        screenPos: screenPos,
        radiusPx: effectiveRadius * 0.7,
      );
      if (sampledSurface != null) {
        if (mode == Feather3DPaintMode.wetSmudge) {
          wetCarry.carriedColor = wetCarry.carriedColor == null
              ? sampledSurface
              : SpectralPigmentMixer.mix(
                  wetCarry.carriedColor!,
                  sampledSurface,
                  0.45,
                );
        } else {
          // Wet Oil picks up surface paint and gradually blends with brush pigment.
          final base = wetCarry.carriedColor ?? paintColor;
          wetCarry.carriedColor = SpectralPigmentMixer.mix(
            base,
            sampledSurface,
            0.22,
          );
          wetCarry.paintLoad = (wetCarry.paintLoad * 0.985).clamp(0.28, 1.0);
        }
      }
    }

    Color evaluatePaint(Color existing, Vec3 worldPos, double normDist) {
      final radialFalloff = switch (mode) {
        Feather3DPaintMode.airbrush => math.exp(-normDist * normDist * 3.2),
        Feather3DPaintMode.watercolor => (1.0 - normDist * 0.75).clamp(
          0.0,
          1.0,
        ),
        Feather3DPaintMode.gouache || Feather3DPaintMode.acrylic =>
          normDist < 0.78 ? 1.0 : ((1.0 - normDist) / 0.22).clamp(0.0, 1.0),
        _ => math.pow(1.0 - normDist, 1.5).toDouble(),
      };

      final resolvedGrain = grainTexture != CapyPaperTexture.none
          ? grainTexture
          : switch (mode) {
              Feather3DPaintMode.watercolor => CapyPaperTexture.roughWatercolor,
              Feather3DPaintMode.gouache => CapyPaperTexture.cottonRag,
              Feather3DPaintMode.oilWet => CapyPaperTexture.heavyCanvas,
              _ => CapyPaperTexture.none,
            };
      final tooth = resolvedGrain == CapyPaperTexture.none
          ? 1.0
          : CapyPaperTooth.sample(
              resolvedGrain,
              worldPos.x * 28.0 + worldPos.z * 19.0,
              worldPos.y * 28.0,
              scale: 1.0,
            );
      final toothMod = resolvedGrain == CapyPaperTexture.none
          ? 1.0
          : (0.45 + 0.55 * tooth);

      final strength = (flow * radialFalloff * toothMod).clamp(0.0, 1.0);

      switch (mode) {
        case Feather3DPaintMode.pigment:
          return compositePigment(
            existing,
            paintColor,
            (strength * 0.82).clamp(0.0, 1.0),
            blendMode,
          );
        case Feather3DPaintMode.oilWet:
          final oilColor = wetCarry.carriedColor ?? paintColor;
          return compositePigment(
            existing,
            oilColor,
            (strength * 0.72 * wetCarry.paintLoad).clamp(0.0, 1.0),
            Feather3DPaintBlendMode.spectral,
          );
        case Feather3DPaintMode.watercolor:
          // Watercolor darkens slightly toward the rim (pigment edge bloom).
          final rimBoost = normDist > 0.65 ? 0.16 : 0.0;
          final washColor = rimBoost > 0
              ? Color.lerp(paintColor, const Color(0xFF0F172A), rimBoost)!
              : paintColor;
          return compositePigment(
            existing,
            washColor,
            (strength * 0.36).clamp(0.0, 0.75),
            Feather3DPaintBlendMode.spectral,
          );
        case Feather3DPaintMode.gouache:
          final matte = Color.lerp(paintColor, Colors.white, 0.05)!;
          return compositePigment(
            existing,
            matte,
            (strength * 0.92).clamp(0.0, 1.0),
            blendMode == Feather3DPaintBlendMode.spectral
                ? Feather3DPaintBlendMode.normal
                : blendMode,
          );
        case Feather3DPaintMode.acrylic:
          final hsl = HSLColor.fromColor(paintColor);
          final vivid = hsl
              .withSaturation((hsl.saturation * 1.08).clamp(0.0, 1.0))
              .toColor();
          return compositePigment(
            existing,
            vivid,
            (strength * 0.88).clamp(0.0, 1.0),
            blendMode,
          );
        case Feather3DPaintMode.airbrush:
          return compositePigment(
            existing,
            paintColor,
            (strength * 0.42).clamp(0.0, 0.85),
            blendMode,
          );
        case Feather3DPaintMode.wetSmudge:
          final target = wetCarry.carriedColor ?? sampledSurface;
          if (target == null) return existing;
          return SpectralPigmentMixer.mix(
            existing,
            target,
            (strength * 0.62).clamp(0.0, 0.85),
          );
        case Feather3DPaintMode.dodgeLight:
          final hsl = HSLColor.fromColor(existing);
          final lit = hsl
              .withLightness((hsl.lightness + 0.16 * strength).clamp(0.0, 0.98))
              .withSaturation(
                (hsl.saturation * (1.0 - 0.1 * strength)).clamp(0.0, 1.0),
              )
              .toColor();
          return Color.lerp(lit, const Color(0xFFFFF7E6), strength * 0.14)!;
        case Feather3DPaintMode.burnShadow:
          final hsl = HSLColor.fromColor(existing);
          final dark = hsl
              .withLightness((hsl.lightness - 0.16 * strength).clamp(0.03, 1.0))
              .withSaturation(
                (hsl.saturation + 0.08 * strength).clamp(0.0, 1.0),
              )
              .toColor();
          return Color.lerp(dark, const Color(0xFF0B1437), strength * 0.15)!;
        case Feather3DPaintMode.colorize:
          return compositePigment(
            existing,
            paintColor,
            (strength * 0.85).clamp(0.0, 1.0),
            Feather3DPaintBlendMode.hue,
          );
        case Feather3DPaintMode.bucketFill:
        case Feather3DPaintMode.gradient:
          return existing;
      }
    }

    var changed = false;
    final nextStrokes = <Feather3DStroke>[];
    for (final stroke in scene.strokes) {
      final eligible =
          visibleLayerIds.contains(stroke.layerId) &&
          (!scoped || selectedStrokeIds.contains(stroke.id));
      if (!eligible || stroke.points.isEmpty) {
        nextStrokes.add(stroke);
        continue;
      }
      var strokeChanged = false;
      final sourcePts = _densifyTouchedSegments(
        stroke.points,
        cam: cam,
        viewportSize: viewportSize,
        screenPos: screenPos,
        radiusPx: effectiveRadius,
        fallbackColor: stroke.color,
      );
      final nextPts = <Feather3DStrokePoint>[];
      for (final pt in sourcePts) {
        final proj = cam.project(pt.position, viewportSize);
        if (proj != null) {
          final dist = (proj.screen - screenPos).distance;
          if (dist <= effectiveRadius) {
            if (alphaLock && pt.color == null && !scoped) {
              nextPts.add(pt);
              continue;
            }
            final normDist = (dist / effectiveRadius).clamp(0.0, 1.0);
            final curColor = pt.color ?? stroke.color;
            final painted = evaluatePaint(curColor, pt.position, normDist);
            if (painted.toARGB32() != curColor.toARGB32()) {
              strokeChanged = true;
              changed = true;
              nextPts.add(pt.copyWith(color: painted));
              continue;
            }
          }
        }
        nextPts.add(pt);
      }
      nextStrokes.add(
        strokeChanged ? stroke.copyWith(points: nextPts) : stroke,
      );
    }

    final nextMeshes = <Feather3DMeshSurface>[];
    for (final mesh in scene.meshes) {
      final eligible =
          visibleLayerIds.contains(mesh.layerId) &&
          (!scoped || selectedMeshIds.contains(mesh.id));
      if (!eligible || mesh.vertices.isEmpty) {
        nextMeshes.add(mesh);
        continue;
      }
      var meshChanged = false;
      final colors = List<Color>.generate(
        mesh.vertices.length,
        (i) => mesh.colorAtVertex(i),
      );
      for (var i = 0; i < mesh.vertices.length; i++) {
        final proj = cam.project(mesh.vertices[i], viewportSize);
        if (proj == null) continue;
        final dist = (proj.screen - screenPos).distance;
        if (dist <= effectiveRadius) {
          if (alphaLock &&
              mesh.vertexColors != null &&
              mesh.vertexColors![i].toARGB32() == mesh.color.toARGB32() &&
              !scoped) {
            continue;
          }
          final normDist = (dist / effectiveRadius).clamp(0.0, 1.0);
          final painted = evaluatePaint(colors[i], mesh.vertices[i], normDist);
          if (painted.toARGB32() != colors[i].toARGB32()) {
            colors[i] = painted;
            meshChanged = true;
            changed = true;
          }
        }
      }
      nextMeshes.add(meshChanged ? mesh.copyWith(vertexColors: colors) : mesh);
    }

    return (strokes: nextStrokes, meshes: nextMeshes, changed: changed);
  }

  /// 3D ColorDrop / Paint Bucket flood fill:
  /// - Clicking a 3D mesh fills it (or color-matched vertices) with [fillColor].
  /// - Clicking a closed 3D stroke creates a solid filled 3D surface inside it.
  /// - Clicking an open 3D stroke recolors the entire stroke cleanly.
  static ({
    List<Feather3DStroke> strokes,
    List<Feather3DMeshSurface> meshes,
    bool changed,
    String actionSummary,
  })
  bucketFillAtScreen({
    required Feather3DSceneData scene,
    required Set<String> visibleLayerIds,
    required Size viewportSize,
    required Offset screenPos,
    required Color fillColor,
    required Feather3DPaintBlendMode blendMode,
    required String activeLayerId,
    double colorTolerance = 0.28,
  }) {
    final cam = scene.camera;

    // 1. Hit-test 3D meshes first (flood-fill frontmost hit mesh).
    String? hitMeshId;
    Color? hitVertexColor;
    var bestMeshDepth = double.infinity;

    for (final mesh in scene.meshes) {
      if (!visibleLayerIds.contains(mesh.layerId) || mesh.vertices.isEmpty) {
        continue;
      }
      final projected = [
        for (final v in mesh.vertices) cam.project(v, viewportSize),
      ];
      for (var i = 0; i + 2 < mesh.indices.length; i += 3) {
        final ia = mesh.indices[i];
        final ib = mesh.indices[i + 1];
        final ic = mesh.indices[i + 2];
        final pa = projected[ia];
        final pb = projected[ib];
        final pc = projected[ic];
        if (pa == null || pb == null || pc == null) continue;
        final tri = Path()..addPolygon([pa.screen, pb.screen, pc.screen], true);
        if (tri.contains(screenPos)) {
          final depth = (pa.depth + pb.depth + pc.depth) / 3.0;
          if (depth < bestMeshDepth) {
            bestMeshDepth = depth;
            hitMeshId = mesh.id;
            hitVertexColor = mesh.colorAtVertex(ia);
          }
        }
      }
    }

    if (hitMeshId != null) {
      final nextMeshes = [
        for (final mesh in scene.meshes)
          if (mesh.id == hitMeshId)
            _floodFillMesh(
              mesh,
              seedColor: hitVertexColor ?? mesh.color,
              fillColor: fillColor,
              blendMode: blendMode,
              tolerance: colorTolerance,
            )
          else
            mesh,
      ];
      return (
        strokes: scene.strokes,
        meshes: nextMeshes,
        changed: true,
        actionSummary: 'Filled 3D surface',
      );
    }

    // 2. Hit-test 3D strokes (inside closed loop OR directly on a stroke).
    Feather3DStroke? hitStroke;
    var hitInsideLoop = false;
    var bestDist = 22.0;

    for (final stroke in scene.strokes) {
      if (!visibleLayerIds.contains(stroke.layerId) || stroke.points.isEmpty) {
        continue;
      }
      final pts2d = <Offset>[];
      for (final p in stroke.points) {
        final pr = cam.project(p.position, viewportSize);
        if (pr != null) pts2d.add(pr.screen);
      }
      if (pts2d.length >= 3) {
        final loopPath = Path()..addPolygon(pts2d, true);
        if (loopPath.contains(screenPos)) {
          hitStroke = stroke;
          hitInsideLoop = true;
          break;
        }
      }
      for (final pt in pts2d) {
        final d = (pt - screenPos).distance;
        if (d < bestDist) {
          bestDist = d;
          hitStroke = stroke;
        }
      }
    }

    if (hitStroke != null) {
      final isClosedLoop =
          hitInsideLoop ||
          (hitStroke.points.length >= 5 &&
              hitStroke.points.first.position.distanceTo(
                    hitStroke.points.last.position,
                  ) <
                  0.65);

      if (isClosedLoop) {
        final filled = Feather3DMeshOps.fillClosedStroke(
          hitStroke.copyWith(color: fillColor),
          layerId: activeLayerId,
          material: scene.activeMaterial,
        );
        if (filled != null) {
          return (
            strokes: scene.strokes,
            meshes: [...scene.meshes, filled],
            changed: true,
            actionSummary: 'ColorDrop filled closed 3D loop',
          );
        }
      }

      final nextStrokes = [
        for (final s in scene.strokes)
          if (s.id == hitStroke.id)
            s.copyWith(
              color: compositePigment(s.color, fillColor, 1.0, blendMode),
              points: [
                for (final pt in s.points)
                  pt.copyWith(
                    color: compositePigment(
                      pt.color ?? s.color,
                      fillColor,
                      1.0,
                      blendMode,
                    ),
                  ),
              ],
            )
          else
            s,
      ];
      return (
        strokes: nextStrokes,
        meshes: scene.meshes,
        changed: true,
        actionSummary: 'Filled 3D stroke color',
      );
    }

    return (
      strokes: scene.strokes,
      meshes: scene.meshes,
      changed: false,
      actionSummary: '',
    );
  }

  /// Paints a smooth Linear or Radial 3D Gradient from [startScreen] to
  /// [endScreen] across selected (or all visible) 3D strokes and meshes.
  static ({
    List<Feather3DStroke> strokes,
    List<Feather3DMeshSurface> meshes,
    bool changed,
  })
  applyGradient3D({
    required Feather3DSceneData scene,
    required Set<String> visibleLayerIds,
    required Size viewportSize,
    required Offset startScreen,
    required Offset endScreen,
    required Color startColor,
    required Color endColor,
    required bool radial,
    required Feather3DPaintBlendMode blendMode,
    required double opacity,
    Set<String> selectedStrokeIds = const {},
    Set<String> selectedMeshIds = const {},
  }) {
    final axis = endScreen - startScreen;
    final axisLen = axis.distance;
    if (axisLen < 4.0) {
      return (strokes: scene.strokes, meshes: scene.meshes, changed: false);
    }
    final cam = scene.camera;
    final scoped = selectedStrokeIds.isNotEmpty || selectedMeshIds.isNotEmpty;

    Color sampleGrad(Offset screenPt) {
      final double t;
      if (radial) {
        t = ((screenPt - startScreen).distance / axisLen).clamp(0.0, 1.0);
      } else {
        final rel = screenPt - startScreen;
        t = ((rel.dx * axis.dx + rel.dy * axis.dy) / (axisLen * axisLen)).clamp(
          0.0,
          1.0,
        );
      }
      return blendMode == Feather3DPaintBlendMode.spectral
          ? SpectralPigmentMixer.mix(startColor, endColor, t)
          : Color.lerp(startColor, endColor, t)!;
    }

    var changed = false;
    final nextStrokes = <Feather3DStroke>[];
    for (final stroke in scene.strokes) {
      final eligible =
          visibleLayerIds.contains(stroke.layerId) &&
          (!scoped || selectedStrokeIds.contains(stroke.id));
      if (!eligible || stroke.points.isEmpty) {
        nextStrokes.add(stroke);
        continue;
      }
      final nextPts = <Feather3DStrokePoint>[];
      for (final pt in stroke.points) {
        final proj = cam.project(pt.position, viewportSize);
        if (proj != null) {
          final gColor = sampleGrad(proj.screen);
          final cur = pt.color ?? stroke.color;
          final blended = compositePigment(cur, gColor, opacity, blendMode);
          changed = true;
          nextPts.add(pt.copyWith(color: blended));
        } else {
          nextPts.add(pt);
        }
      }
      nextStrokes.add(stroke.copyWith(points: nextPts));
    }

    final nextMeshes = <Feather3DMeshSurface>[];
    for (final mesh in scene.meshes) {
      final eligible =
          visibleLayerIds.contains(mesh.layerId) &&
          (!scoped || selectedMeshIds.contains(mesh.id));
      if (!eligible || mesh.vertices.isEmpty) {
        nextMeshes.add(mesh);
        continue;
      }
      final colors = List<Color>.generate(mesh.vertices.length, (i) {
        final proj = cam.project(mesh.vertices[i], viewportSize);
        final cur = mesh.colorAtVertex(i);
        if (proj == null) return cur;
        changed = true;
        return compositePigment(
          cur,
          sampleGrad(proj.screen),
          opacity,
          blendMode,
        );
      });
      nextMeshes.add(mesh.copyWith(vertexColors: colors));
    }

    return (strokes: nextStrokes, meshes: nextMeshes, changed: changed);
  }

  /// Subdivides every triangle of [mesh] into 4 sub-triangles (preserving
  /// vertex colors!) so artists can paint high-resolution polypaint details.
  static Feather3DMeshSurface subdivideMeshForPainting(
    Feather3DMeshSurface mesh,
  ) {
    if (mesh.vertices.isEmpty ||
        mesh.indices.length < 3 ||
        mesh.vertices.length > 2400) {
      return mesh;
    }
    final newVerts = <Vec3>[...mesh.vertices];
    final newNorms = <Vec3>[
      for (var i = 0; i < mesh.vertices.length; i++)
        i < mesh.normals.length ? mesh.normals[i] : Vec3.unitY,
    ];
    final newColors = <Color>[
      for (var i = 0; i < mesh.vertices.length; i++) mesh.colorAtVertex(i),
    ];
    final hasRough = mesh.vertexRoughness != null;
    final hasMetal = mesh.vertexMetallic != null;
    final hasEmissive = mesh.vertexEmissive != null;
    final newRough = hasRough
        ? <double>[
            for (var i = 0; i < mesh.vertices.length; i++)
              mesh.roughnessAtVertex(i),
          ]
        : null;
    final newMetal = hasMetal
        ? <double>[
            for (var i = 0; i < mesh.vertices.length; i++)
              mesh.metallicAtVertex(i),
          ]
        : null;
    final newEmissive = hasEmissive
        ? <double>[
            for (var i = 0; i < mesh.vertices.length; i++)
              mesh.emissiveAtVertex(i),
          ]
        : null;
    final midpointCache = <(int, int), int>{};

    int midpoint(int a, int b) {
      final key = a < b ? (a, b) : (b, a);
      final existing = midpointCache[key];
      if (existing != null) return existing;
      final idx = newVerts.length;
      newVerts.add((newVerts[a] + newVerts[b]) * 0.5);
      final n = (newNorms[a] + newNorms[b]).normalized();
      newNorms.add(n.lengthSquared > 1e-6 ? n : Vec3.unitY);
      newColors.add(Color.lerp(newColors[a], newColors[b], 0.5)!);
      if (newRough != null) newRough.add((newRough[a] + newRough[b]) * 0.5);
      if (newMetal != null) newMetal.add((newMetal[a] + newMetal[b]) * 0.5);
      if (newEmissive != null) {
        newEmissive.add((newEmissive[a] + newEmissive[b]) * 0.5);
      }
      midpointCache[key] = idx;
      return idx;
    }

    final newIndices = <int>[];
    for (var i = 0; i + 2 < mesh.indices.length; i += 3) {
      final a = mesh.indices[i];
      final b = mesh.indices[i + 1];
      final c = mesh.indices[i + 2];
      final ab = midpoint(a, b);
      final bc = midpoint(b, c);
      final ca = midpoint(c, a);
      newIndices.addAll([a, ab, ca, ab, b, bc, ca, bc, c, ab, bc, ca]);
    }
    return mesh.copyWith(
      vertices: newVerts,
      normals: newNorms,
      indices: newIndices,
      vertexColors: newColors,
      vertexRoughness: newRough,
      vertexMetallic: newMetal,
      vertexEmissive: newEmissive,
    );
  }

  /// Exact Per-Vertex & Per-Point 3D Eyedropper: samples the blended Kubelka-Munk
  /// color directly at the hit triangle barycentric point or nearest stroke sample.
  static Color? sampleColorAtScreen({
    required Feather3DSceneData scene,
    required Set<String> visibleLayerIds,
    required Size viewportSize,
    required Offset screenPos,
  }) {
    final cam = scene.camera;
    final ray = cam.unprojectRay(screenPos, viewportSize);
    final meshHit = Feather3DRaycaster.intersectMeshes(
      ray,
      scene.meshes,
      visibleLayerIds: visibleLayerIds,
    );

    Color? bestStrokeColor;
    var bestStrokeDist = 22.0;
    var bestStrokeDepth = double.infinity;
    for (final stroke in scene.strokes) {
      if (!visibleLayerIds.contains(stroke.layerId)) continue;
      for (final pt in stroke.points) {
        final proj = cam.project(pt.position, viewportSize);
        if (proj == null) continue;
        final d = (proj.screen - screenPos).distance;
        if (d < bestStrokeDist && proj.depth < bestStrokeDepth) {
          bestStrokeDist = d;
          bestStrokeDepth = proj.depth;
          bestStrokeColor = pt.color ?? stroke.color;
        }
      }
    }

    if (meshHit != null && bestStrokeColor != null) {
      final meshDepth = (meshHit.point - cam.eyePosition).dot(cam.forward);
      return bestStrokeDepth < meshDepth ? bestStrokeColor : meshHit.color;
    }
    return bestStrokeColor ?? meshHit?.color;
  }

  static List<Feather3DStrokePoint> _densifyTouchedSegments(
    List<Feather3DStrokePoint> points, {
    required Feather3DCameraState cam,
    required Size viewportSize,
    required Offset screenPos,
    required double radiusPx,
    required Color fallbackColor,
  }) {
    if (points.length < 2 || points.length >= 160) return points;
    final out = <Feather3DStrokePoint>[points.first];
    var subdivided = false;
    for (var i = 0; i < points.length - 1; i++) {
      final a = points[i];
      final b = points[i + 1];
      final pa = cam.project(a.position, viewportSize);
      final pb = cam.project(b.position, viewportSize);
      if (pa != null && pb != null && out.length < 160) {
        final seg = pb.screen - pa.screen;
        final segLen = seg.distance;
        if (segLen > 14.0) {
          final lenSq = seg.distanceSquared;
          final t =
              (((screenPos.dx - pa.screen.dx) * seg.dx) +
                  ((screenPos.dy - pa.screen.dy) * seg.dy)) /
              lenSq;
          final closest = Offset(
            pa.screen.dx + seg.dx * t.clamp(0.0, 1.0),
            pa.screen.dy + seg.dy * t.clamp(0.0, 1.0),
          );
          if ((screenPos - closest).distance <= radiusPx) {
            final divs = (segLen / 12.0).ceil().clamp(2, 12);
            final ca = a.color ?? fallbackColor;
            final cb = b.color ?? fallbackColor;
            for (var d = 1; d < divs; d++) {
              final f = d / divs;
              out.add(
                Feather3DStrokePoint(
                  position: Vec3.lerp(a.position, b.position, f),
                  normal: Vec3.lerp(a.normal, b.normal, f).normalized(),
                  pressure: a.pressure + (b.pressure - a.pressure) * f,
                  color: (a.color != null || b.color != null)
                      ? Color.lerp(ca, cb, f)
                      : null,
                ),
              );
            }
            subdivided = true;
          }
        }
      }
      out.add(b);
    }
    return subdivided ? out : points;
  }

  static Feather3DMeshSurface _floodFillMesh(
    Feather3DMeshSurface mesh, {
    required Color seedColor,
    required Color fillColor,
    required Feather3DPaintBlendMode blendMode,
    required double tolerance,
  }) {
    if (mesh.vertexColors == null) {
      final nextColor = compositePigment(mesh.color, fillColor, 1.0, blendMode);
      return mesh.copyWith(color: nextColor, clearVertexColors: true);
    }
    final nextColors = List<Color>.generate(mesh.vertices.length, (i) {
      final c = mesh.colorAtVertex(i);
      final dr = (c.r - seedColor.r).abs();
      final dg = (c.g - seedColor.g).abs();
      final db = (c.b - seedColor.b).abs();
      if ((dr + dg + db) / 3.0 <= tolerance) {
        return compositePigment(c, fillColor, 1.0, blendMode);
      }
      return c;
    });
    return mesh.copyWith(vertexColors: nextColors);
  }

  static Color? _sampleNearbyColor({
    required Feather3DSceneData scene,
    required Set<String> visibleLayerIds,
    required Size viewportSize,
    required Offset screenPos,
    required double radiusPx,
  }) {
    final cam = scene.camera;
    var r = 0.0;
    var g = 0.0;
    var b = 0.0;
    var count = 0;

    for (final stroke in scene.strokes) {
      if (!visibleLayerIds.contains(stroke.layerId)) continue;
      for (final pt in stroke.points) {
        final proj = cam.project(pt.position, viewportSize);
        if (proj != null && (proj.screen - screenPos).distance <= radiusPx) {
          final c = pt.color ?? stroke.color;
          r += c.r;
          g += c.g;
          b += c.b;
          count++;
        }
      }
    }
    for (final mesh in scene.meshes) {
      if (!visibleLayerIds.contains(mesh.layerId)) continue;
      for (var i = 0; i < mesh.vertices.length; i++) {
        final proj = cam.project(mesh.vertices[i], viewportSize);
        if (proj != null && (proj.screen - screenPos).distance <= radiusPx) {
          final c = mesh.colorAtVertex(i);
          r += c.r;
          g += c.g;
          b += c.b;
          count++;
        }
      }
    }
    if (count == 0) return null;
    return Color.from(
      alpha: 1.0,
      red: (r / count).clamp(0.0, 1.0),
      green: (g / count).clamp(0.0, 1.0),
      blue: (b / count).clamp(0.0, 1.0),
    );
  }
}
