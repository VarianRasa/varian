import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/features/drawing_paper/domain/models/feather_3d_scene.dart';
import 'package:varian/features/drawing_paper/domain/services/feather_3d_sculpt_engine.dart';
import 'package:varian/features/drawing_paper/presentation/studio/feather_3d_painter.dart';

/// 3D Keyframe Transform evaluator and Animated GIF / Turntable GIF / Sprite
/// Sheet exporter for 3D Drawing Studio.
abstract final class Feather3DAnimationService {
  /// Returns the maximum keyframe duration in seconds (at least 2.0s).
  static double totalDurationSeconds(Feather3DSceneData scene) {
    var maxT = 0.0;
    for (final kf in scene.keyframes) {
      if (kf.timeSeconds > maxT) maxT = kf.timeSeconds;
    }
    if (scene.sequenceShots.length >= 2) {
      var seqT = 0.0;
      for (final shot in scene.sequenceShots) {
        seqT += shot.durationSeconds;
      }
      if (seqT > maxT) maxT = seqT;
    }
    return math.max(2.0, maxT);
  }

  /// Evaluates per-layer [Feather3DLayerKeyframe] transforms AND camera
  /// sequence interpolation at [timeSeconds], returning a posed scene snapshot.
  static Feather3DSceneData evaluateAtTime(
    Feather3DSceneData scene,
    double timeSeconds,
  ) {
    var nextCamera = scene.camera;
    if (scene.sequenceShots.length >= 2) {
      final shots = scene.sequenceShots;
      var cursor = 0.0;
      for (var i = 0; i < shots.length; i++) {
        final dur = math.max(0.2, shots[i].durationSeconds);
        if (timeSeconds <= cursor + dur || i == shots.length - 1) {
          final nextIdx = (i + 1) % shots.length;
          final t = ((timeSeconds - cursor) / dur).clamp(0.0, 1.0);
          final eased = Curves.easeInOutCubic.transform(t);
          nextCamera = Feather3DCameraState.lerp(
            shots[i].camera,
            shots[nextIdx].camera,
            eased,
          );
          break;
        }
        cursor += dur;
      }
    }

    if (scene.keyframes.isEmpty) {
      return scene.copyWith(camera: nextCamera);
    }

    // Group keyframes by layerId
    final byLayer = <String, List<Feather3DLayerKeyframe>>{};
    for (final kf in scene.keyframes) {
      byLayer.putIfAbsent(kf.layerId, () => []).add(kf);
    }
    final layerTransforms = <String, ({Vec3 t, Vec3 r, double s})>{};
    for (final entry in byLayer.entries) {
      final sorted = entry.value
        ..sort((a, b) => a.timeSeconds.compareTo(b.timeSeconds));
      if (timeSeconds <= sorted.first.timeSeconds) {
        layerTransforms[entry.key] = (
          t: sorted.first.translation,
          r: sorted.first.rotationEuler,
          s: sorted.first.scale,
        );
      } else if (timeSeconds >= sorted.last.timeSeconds) {
        layerTransforms[entry.key] = (
          t: sorted.last.translation,
          r: sorted.last.rotationEuler,
          s: sorted.last.scale,
        );
      } else {
        for (var i = 0; i < sorted.length - 1; i++) {
          final a = sorted[i];
          final b = sorted[i + 1];
          if (timeSeconds >= a.timeSeconds && timeSeconds <= b.timeSeconds) {
            final span = math.max(1e-4, b.timeSeconds - a.timeSeconds);
            final alpha = Curves.easeInOutCubic.transform(
              ((timeSeconds - a.timeSeconds) / span).clamp(0.0, 1.0),
            );
            layerTransforms[entry.key] = (
              t: Vec3.lerp(a.translation, b.translation, alpha),
              r: Vec3.lerp(a.rotationEuler, b.rotationEuler, alpha),
              s: a.scale + (b.scale - a.scale) * alpha,
            );
            break;
          }
        }
      }
    }

    Vec3 applyXform(Vec3 p, ({Vec3 t, Vec3 r, double s}) xf) {
      var v = p * xf.s;
      if (xf.r.x != 0) v = v.rotateX(xf.r.x);
      if (xf.r.y != 0) v = v.rotateY(xf.r.y);
      if (xf.r.z != 0) v = v.rotateZ(xf.r.z);
      return v + xf.t;
    }

    final nextStrokes = [
      for (final s in scene.strokes)
        if (layerTransforms.containsKey(s.layerId))
          s.copyWith(
            points: [
              for (final p in s.points)
                p.copyWith(
                  position: applyXform(p.position, layerTransforms[s.layerId]!),
                ),
            ],
          )
        else
          s,
    ];
    final nextMeshes = [
      for (final m in scene.meshes)
        if (layerTransforms.containsKey(m.layerId))
          (() {
            final xf = layerTransforms[m.layerId]!;
            final verts = [for (final v in m.vertices) applyXform(v, xf)];
            return m.copyWith(
              vertices: verts,
              normals: Feather3DSculptEngine.recomputeSmoothNormals(
                verts,
                m.indices,
              ),
            );
          })()
        else
          m,
    ];

    return scene.copyWith(
      camera: nextCamera,
      strokes: nextStrokes,
      meshes: nextMeshes,
    );
  }

  /// Renders a smooth 360-degree Turntable Animated GIF (GIF89a) of the 3D scene.
  static Future<Uint8List?> exportTurntableGif(
    Feather3DSceneData scene, {
    int frameCount = 24,
    int fps = 12,
    int width = 480,
    int height = 360,
    Set<String>? visibleLayerIds,
    bool isDark = false,
  }) async {
    final frames = frameCount.clamp(6, 48);
    final durationCentis = math.max(2, (100 / fps.clamp(1, 30)).round());
    final encoder = img.GifEncoder(repeat: 0);

    for (var i = 0; i < frames; i++) {
      final yaw = scene.camera.yaw + (i / frames) * math.pi * 2.0;
      final posed = scene.copyWith(camera: scene.camera.copyWith(yaw: yaw));
      final frameImg = await _renderSceneFrameImage(
        posed,
        width: width,
        height: height,
        visibleLayerIds: visibleLayerIds,
        isDark: isDark,
      );
      if (frameImg != null) {
        encoder.addFrame(frameImg, duration: durationCentis);
      }
    }
    return encoder.finish();
  }

  /// Renders frame-by-frame layers (Animation Assist) OR keyframe timeline
  /// animation into a looping GIF89a binary.
  static Future<Uint8List?> exportAnimationGif(
    DrawingPaperPayload payload, {
    int fps = 12,
    int width = 480,
    int height = 360,
    bool isDark = false,
  }) async {
    final scene = payload.scene3d;
    final durationCentis = math.max(2, (100 / fps.clamp(1, 30)).round());
    final encoder = img.GifEncoder(repeat: 0);

    if (scene.keyframes.isNotEmpty || scene.sequenceShots.length >= 2) {
      final total = totalDurationSeconds(scene);
      final steps = (total * fps.clamp(4, 24)).round().clamp(6, 48);
      final visibleIds = {
        for (final l in payload.layers)
          if (l.visible) l.id,
      };
      for (var i = 0; i < steps; i++) {
        final t = (i / steps) * total;
        final posed = evaluateAtTime(scene, t);
        final frameImg = await _renderSceneFrameImage(
          posed,
          width: width,
          height: height,
          visibleLayerIds: visibleIds,
          isDark: isDark,
        );
        if (frameImg != null) {
          encoder.addFrame(frameImg, duration: durationCentis);
        }
      }
      return encoder.finish();
    }

    // Fallback: layer-per-frame Animation Assist export (bottom-to-top).
    final frameLayers = [
      for (var i = payload.layers.length - 1; i >= 0; i--)
        if (payload.layers[i].type != LayerType.folder &&
            payload.layers[i].type != LayerType.adjustment)
          payload.layers[i],
    ];
    if (frameLayers.isEmpty) return null;
    for (final layer in frameLayers) {
      final frameImg = await _renderSceneFrameImage(
        scene,
        width: width,
        height: height,
        visibleLayerIds: {layer.id},
        isDark: isDark,
      );
      if (frameImg != null) {
        encoder.addFrame(frameImg, duration: durationCentis);
      }
    }
    return encoder.finish();
  }

  /// Renders a horizontal PNG Sprite Sheet of the 3D animation frames.
  static Future<Uint8List?> exportSpriteSheetPng(
    DrawingPaperPayload payload, {
    int frameWidth = 320,
    int frameHeight = 240,
    bool isDark = false,
  }) async {
    final frameLayers = [
      for (var i = payload.layers.length - 1; i >= 0; i--)
        if (payload.layers[i].type != LayerType.folder &&
            payload.layers[i].type != LayerType.adjustment)
          payload.layers[i],
    ];
    if (frameLayers.isEmpty) return null;

    final sheet = img.Image(
      width: frameWidth * frameLayers.length,
      height: frameHeight,
      numChannels: 4,
    );
    for (var f = 0; f < frameLayers.length; f++) {
      final frameImg = await _renderSceneFrameImage(
        payload.scene3d,
        width: frameWidth,
        height: frameHeight,
        visibleLayerIds: {frameLayers[f].id},
        isDark: isDark,
      );
      if (frameImg != null) {
        img.compositeImage(sheet, frameImg, dstX: f * frameWidth, dstY: 0);
      }
    }
    return Uint8List.fromList(img.encodePng(sheet));
  }

  static Future<img.Image?> _renderSceneFrameImage(
    Feather3DSceneData scene, {
    required int width,
    required int height,
    Set<String>? visibleLayerIds,
    bool isDark = false,
  }) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    Feather3DScenePainter(
      scene: scene.copyWith(showGuideWireframe: false),
      visibleLayerIds: visibleLayerIds,
      isDark: isDark,
      accentColor: const Color(0xFF4F6EF7),
      textColor: isDark ? Colors.white : const Color(0xFF0F172A),
      mutedColor: const Color(0xFF64748B),
      compactCardPreview: true,
    ).paint(canvas, Size(width.toDouble(), height.toDouble()));
    final picture = recorder.endRecording();
    final uiImage = await picture.toImage(width, height);
    final rawRgba = await uiImage.toByteData(
      format: ui.ImageByteFormat.rawRgba,
    );
    uiImage.dispose();
    picture.dispose();
    if (rawRgba == null) return null;
    return img.Image.fromBytes(
      width: width,
      height: height,
      bytes: rawRgba.buffer,
      numChannels: 4,
    );
  }
}
