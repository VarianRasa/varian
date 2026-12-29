import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/features/drawing_paper/domain/models/brush_engine_config.dart';
import 'package:varian/features/drawing_paper/domain/models/feather_3d_scene.dart';
import 'package:varian/features/drawing_paper/domain/services/brush_engines/unified_brush_engine.dart';
import 'package:varian/features/drawing_paper/domain/services/feather_3d_transform_service.dart';
import 'package:varian/features/drawing_paper/domain/services/krita_brush_engine.dart';

/// Axis identifiers for the interactive 3D Selection Transform Gizmo.
enum Feather3DGizmoAxis { x, y, z }

/// Shared 3D scene renderer used inside the live Feather-style 3D Drawing
/// Studio, inside the Paper Studio card on Canvas Studio, and for high-res
/// PNG / transparent PNG exports.
class Feather3DScenePainter extends CustomPainter {
  final Feather3DSceneData scene;
  final Set<String>? visibleLayerIds;
  final Map<String, double>? layerOpacities;
  final List<Feather3DStroke> liveStrokes;
  final Set<String> selectedStrokeIds;
  final Set<String> selectedMeshIds;
  final Rect? marqueeRect;
  final Vec3? hoverPoint3d;
  final Vec3? gizmoOrigin3d;
  final Feather3DGizmoAxis? activeGizmoAxis;
  final Feather3DGizmoMode gizmoMode;
  final Offset? paintCursorScreen;
  final double? paintRadiusPx;
  final Color? paintCursorColor;
  final Offset? gradientStartScreen;
  final Offset? gradientEndScreen;
  final Color? gradientStartColor;
  final Color? gradientEndColor;
  final List<Offset> liveLassoScreenPoints;
  final Set<String> onionPrevLayerIds;
  final Set<String> onionNextLayerIds;
  final Map<String, ui.Image> referenceImages;
  final bool isDark;
  final Color accentColor;
  final Color textColor;
  final Color mutedColor;
  final bool compactCardPreview;
  final bool exportTransparentBackground;

  const Feather3DScenePainter({
    required this.scene,
    this.visibleLayerIds,
    this.layerOpacities,
    this.liveStrokes = const [],
    this.selectedStrokeIds = const {},
    this.selectedMeshIds = const {},
    this.marqueeRect,
    this.hoverPoint3d,
    this.gizmoOrigin3d,
    this.activeGizmoAxis,
    this.gizmoMode = Feather3DGizmoMode.translate,
    this.paintCursorScreen,
    this.paintRadiusPx,
    this.paintCursorColor,
    this.gradientStartScreen,
    this.gradientEndScreen,
    this.gradientStartColor,
    this.gradientEndColor,
    this.liveLassoScreenPoints = const [],
    this.onionPrevLayerIds = const {},
    this.onionNextLayerIds = const {},
    this.referenceImages = const {},
    required this.isDark,
    required this.accentColor,
    required this.textColor,
    required this.mutedColor,
    this.compactCardPreview = false,
    this.exportTransparentBackground = false,
  });

  /// Renders [scene] into a high-resolution PNG byte buffer (with optional
  /// alpha transparency for stickers/compositing).
  static Future<Uint8List> renderHighResPng(
    Feather3DSceneData scene, {
    int width = 1600,
    int height = 1200,
    bool transparentBackground = false,
    Set<String>? visibleLayerIds,
    Map<String, double>? layerOpacities,
    bool isDark = false,
  }) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final size = Size(width.toDouble(), height.toDouble());
    Feather3DScenePainter(
      scene: scene.copyWith(
        showFloorGrid: !transparentBackground && scene.showFloorGrid,
        showGuideWireframe: false,
      ),
      visibleLayerIds: visibleLayerIds,
      layerOpacities: layerOpacities,
      isDark: isDark,
      accentColor: const Color(0xFF4F6EF7),
      textColor: isDark ? Colors.white : const Color(0xFF0F172A),
      mutedColor: const Color(0xFF64748B),
      compactCardPreview: true,
      exportTransparentBackground: transparentBackground,
    ).paint(canvas, size);
    final picture = recorder.endRecording();
    final image = await picture.toImage(width, height);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    picture.dispose();
    return data?.buffer.asUint8List() ?? Uint8List(0);
  }

  /// Projects the 3D Transform Gizmo X/Y/Z handles into screen space so the
  /// canvas can hit-test and paint them identically.
  static Map<Feather3DGizmoAxis, ({Offset origin, Offset tip})>
  projectGizmoHandles(
    Vec3 origin3d,
    Feather3DCameraState cam,
    Size viewportSize,
  ) {
    final originProj = cam.project(origin3d, viewportSize);
    if (originProj == null) return const {};
    final axisWorldLen = (cam.distance * 0.14).clamp(0.45, 2.2);
    final out = <Feather3DGizmoAxis, ({Offset origin, Offset tip})>{};
    for (final entry in const [
      (Feather3DGizmoAxis.x, Vec3.unitX),
      (Feather3DGizmoAxis.y, Vec3.unitY),
      (Feather3DGizmoAxis.z, Vec3.unitZ),
    ]) {
      final tipProj = cam.project(
        origin3d + entry.$2 * axisWorldLen,
        viewportSize,
      );
      if (tipProj != null) {
        out[entry.$1] = (origin: originProj.screen, tip: tipProj.screen);
      }
    }
    return out;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    // 1. Studio backdrop (supports Transparent alpha, Bright, Warm, Dark, Blueprint)
    final bgColors = _backdropColors();
    if (!exportTransparentBackground) {
      if (scene.backdrop == Feather3DBackdropPreset.transparent) {
        _paintCheckerboardBackdrop(canvas, size);
      } else {
        canvas.drawRect(
          Offset.zero & size,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [bgColors.$1, bgColors.$2],
            ).createShader(Offset.zero & size),
        );
      }
    }

    final cam = scene.camera;

    // 2. Perspective 3D floor grid (XZ plane at y = 0)
    if (scene.showFloorGrid && !exportTransparentBackground) {
      _paintFloorGrid(canvas, size, cam);
    }

    // 3. Mirror & Radial symmetry indicators
    if (!compactCardPreview &&
        (scene.mirrorX || scene.mirrorZ || scene.radialSymmetryCount > 1)) {
      _paintSymmetryIndicators(canvas, size, cam);
    }

    // 4. Floating 2D Reference Image Planes in 3D space
    if (scene.referencePlanes.isNotEmpty) {
      _paintReferencePlanes(canvas, size, cam);
    }

    // 5. Active 3D drawing guide (planes, primitives, or curved Bend Guide)
    if (scene.showGuideWireframe && !compactCardPreview) {
      _paintActiveGuide(canvas, size, cam);
    }

    // Collect visible strokes + live drawing strokes + visible 3D meshes
    final renderStrokes = <Feather3DStroke>[
      for (final stroke in scene.strokes)
        if (visibleLayerIds == null ||
            visibleLayerIds!.contains(stroke.layerId))
          stroke,
      ...liveStrokes,
    ];
    final renderMeshes = <Feather3DMeshSurface>[
      for (final mesh in scene.meshes)
        if (visibleLayerIds == null || visibleLayerIds!.contains(mesh.layerId))
          mesh,
    ];

    // 6. Floor drop shadow projection onto y = 0
    if (scene.floorShadowEnabled &&
        scene.shadowStrength > 0.01 &&
        (renderStrokes.isNotEmpty || renderMeshes.isNotEmpty)) {
      _paintFloorShadows(canvas, size, cam, renderStrokes, renderMeshes);
    }

    // 7. Depth-sorted 3D strokes + Loft/Fill/Revolve meshes with material shading
    _paintGeometry3D(
      canvas,
      size,
      cam,
      renderStrokes,
      renderMeshes,
      bgColors.$2,
    );

    // 7b. 3D Onion Skinning ghosts (previous = warm coral, next = cool cyan)
    if (!compactCardPreview &&
        (onionPrevLayerIds.isNotEmpty || onionNextLayerIds.isNotEmpty)) {
      _paintOnionSkin3D(canvas, size, cam);
    }

    // 7c. 3D Pattern Stamps along strokes
    _paintStrokePatternStamps(canvas, size, cam, renderStrokes);

    // 7d. 3D Decal / Image Stamps projected onto surfaces
    if (scene.decals.isNotEmpty) {
      _paintDecals3D(canvas, size, cam);
    }

    // 7e. 3D Text Labels & Comic Speech Balloons
    if (scene.textAnnotations.isNotEmpty) {
      _paintTextAnnotations3D(canvas, size, cam);
    }

    // 7f. Live 3D Lasso Fill polygon preview
    if (!compactCardPreview && liveLassoScreenPoints.length >= 2) {
      final path = Path()..addPolygon(liveLassoScreenPoints, true);
      canvas.drawPath(
        path,
        Paint()
          ..color = (paintCursorColor ?? accentColor).withValues(alpha: 0.22)
          ..style = PaintingStyle.fill,
      );
      canvas.drawPath(
        path,
        Paint()
          ..color = (paintCursorColor ?? accentColor).withValues(alpha: 0.9)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );
    }

    // 8. 3D Selection highlight, bounding box, 3D Transform Gizmo & Marquee
    if (!compactCardPreview &&
        (selectedStrokeIds.isNotEmpty || selectedMeshIds.isNotEmpty)) {
      _paintSelectionOverlay(canvas, size, cam, renderStrokes, renderMeshes);
      if (gizmoOrigin3d != null) {
        _paintTransformGizmo(canvas, size, cam, gizmoOrigin3d!);
      }
    }
    if (!compactCardPreview && marqueeRect != null && !marqueeRect!.isEmpty) {
      _paintMarqueeBox(canvas, marqueeRect!);
    }

    // 9. Hover 3D cursor dot on active guide surface
    if (!compactCardPreview && hoverPoint3d != null) {
      final projected = cam.project(hoverPoint3d!, size);
      if (projected != null) {
        canvas.drawCircle(
          projected.screen,
          5.0,
          Paint()
            ..color = accentColor.withValues(alpha: 0.24)
            ..style = PaintingStyle.fill,
        );
        canvas.drawCircle(
          projected.screen,
          3.2,
          Paint()
            ..color = accentColor
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.4,
        );
      }
    }

    // 9b. Live 3D Paint Brush ring cursor & 3D Gradient guide line
    if (!compactCardPreview &&
        paintCursorScreen != null &&
        paintRadiusPx != null) {
      final r = paintRadiusPx!.clamp(8.0, 180.0);
      canvas.drawCircle(
        paintCursorScreen!,
        r,
        Paint()
          ..color = (paintCursorColor ?? accentColor).withValues(alpha: 0.14)
          ..style = PaintingStyle.fill,
      );
      canvas.drawCircle(
        paintCursorScreen!,
        r,
        Paint()
          ..color = (paintCursorColor ?? accentColor).withValues(alpha: 0.85)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4,
      );
      canvas.drawCircle(
        paintCursorScreen!,
        2.5,
        Paint()..color = paintCursorColor ?? accentColor,
      );
    }
    if (!compactCardPreview &&
        gradientStartScreen != null &&
        gradientEndScreen != null) {
      final sCol = gradientStartColor ?? accentColor;
      final eCol = gradientEndColor ?? Colors.white;
      canvas.drawLine(
        gradientStartScreen!,
        gradientEndScreen!,
        Paint()
          ..shader = LinearGradient(colors: [sCol, eCol]).createShader(
            Rect.fromPoints(gradientStartScreen!, gradientEndScreen!),
          )
          ..strokeWidth = 3.0
          ..strokeCap = StrokeCap.round,
      );
      for (final handle in [
        (gradientStartScreen!, sCol),
        (gradientEndScreen!, eCol),
      ]) {
        canvas.drawCircle(handle.$1, 6.5, Paint()..color = handle.$2);
        canvas.drawCircle(
          handle.$1,
          6.5,
          Paint()
            ..color = Colors.white
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.8,
        );
      }
    }

    // 10. Subtle 3D orbit pivot reticle
    if (!compactCardPreview) {
      _paintPivotReticle(canvas, size, cam);
    }
  }

  (Color, Color) _backdropColors() => switch (scene.backdrop) {
    Feather3DBackdropPreset.studioBright =>
      isDark
          ? (const Color(0xFF0E162B), const Color(0xFF15203C))
          : (const Color(0xFFF5F8FD), const Color(0xFFE8EFFA)),
    Feather3DBackdropPreset.warmPaper => const (
      Color(0xFFFAF6EE),
      Color(0xFFF1E8D9),
    ),
    Feather3DBackdropPreset.darkSlate => const (
      Color(0xFF0B1120),
      Color(0xFF17223B),
    ),
    Feather3DBackdropPreset.blueprint => const (
      Color(0xFF0D2854),
      Color(0xFF143C78),
    ),
    Feather3DBackdropPreset.transparent => (
      isDark ? const Color(0xFF1E293B) : const Color(0xFFF8FAFC),
      isDark ? const Color(0xFF0F172A) : const Color(0xFFE2E8F0),
    ),
  };

  bool get _isDarkBackdrop =>
      scene.backdrop == Feather3DBackdropPreset.darkSlate ||
      scene.backdrop == Feather3DBackdropPreset.blueprint ||
      (scene.backdrop == Feather3DBackdropPreset.studioBright && isDark);

  void _paintCheckerboardBackdrop(Canvas canvas, Size size) {
    const cell = 16.0;
    final c1 = isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9);
    final c2 = isDark ? const Color(0xFF172033) : const Color(0xFFE2E8F0);
    canvas.drawRect(Offset.zero & size, Paint()..color = c1);
    final p2 = Paint()..color = c2;
    for (double y = 0; y < size.height; y += cell) {
      for (double x = ((y ~/ cell) % 2) * cell; x < size.width; x += cell * 2) {
        canvas.drawRect(Rect.fromLTWH(x, y, cell, cell), p2);
      }
    }
  }

  void _paintFloorGrid(Canvas canvas, Size size, Feather3DCameraState cam) {
    const halfExtent = 6;
    final gridInk = scene.backdrop == Feather3DBackdropPreset.blueprint
        ? const Color(0xFF93C5FD)
        : (_isDarkBackdrop ? Colors.white : const Color(0xFF0F172A));
    final minorPaint = Paint()
      ..color = gridInk.withValues(alpha: _isDarkBackdrop ? 0.1 : 0.08)
      ..strokeWidth = 0.9;
    final majorPaint = Paint()
      ..color = gridInk.withValues(alpha: _isDarkBackdrop ? 0.2 : 0.15)
      ..strokeWidth = 1.1;

    for (var i = -halfExtent; i <= halfExtent; i++) {
      final isAxis = i == 0;
      final isMajor = i % 2 == 0;
      _drawLine3D(
        canvas,
        size,
        cam,
        Vec3(i.toDouble(), 0, -halfExtent.toDouble()),
        Vec3(i.toDouble(), 0, halfExtent.toDouble()),
        isAxis
            ? (Paint()
                ..color = const Color(0xFF3B82F6).withValues(alpha: 0.5)
                ..strokeWidth = 1.4)
            : (isMajor ? majorPaint : minorPaint),
      );
      _drawLine3D(
        canvas,
        size,
        cam,
        Vec3(-halfExtent.toDouble(), 0, i.toDouble()),
        Vec3(halfExtent.toDouble(), 0, i.toDouble()),
        isAxis
            ? (Paint()
                ..color = const Color(0xFFEF4444).withValues(alpha: 0.5)
                ..strokeWidth = 1.4)
            : (isMajor ? majorPaint : minorPaint),
      );
    }
  }

  void _paintSymmetryIndicators(
    Canvas canvas,
    Size size,
    Feather3DCameraState cam,
  ) {
    final fill = Paint()
      ..color = accentColor.withValues(alpha: 0.1)
      ..style = PaintingStyle.fill;
    final edge = Paint()
      ..color = accentColor.withValues(alpha: 0.45)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1;

    if (scene.mirrorX) {
      _drawQuad3D(
        canvas,
        size,
        cam,
        const [
          Vec3(0, 0, -3.0),
          Vec3(0, 3.2, -3.0),
          Vec3(0, 3.2, 3.0),
          Vec3(0, 0, 3.0),
        ],
        fill,
        edge,
      );
    }
    if (scene.mirrorZ) {
      _drawQuad3D(
        canvas,
        size,
        cam,
        const [
          Vec3(-3.0, 0, 0),
          Vec3(-3.0, 3.2, 0),
          Vec3(3.0, 3.2, 0),
          Vec3(3.0, 0, 0),
        ],
        fill,
        edge,
      );
    }
    if (scene.radialSymmetryCount > 1) {
      final n = scene.radialSymmetryCount;
      final rayPaint = Paint()
        ..color = accentColor.withValues(alpha: 0.38)
        ..strokeWidth = 1.0;
      for (var i = 0; i < n; i++) {
        final a = (i / n) * math.pi * 2.0;
        _drawLine3D(
          canvas,
          size,
          cam,
          Vec3.zero,
          Vec3(math.cos(a) * 3.0, 0, math.sin(a) * 3.0),
          rayPaint,
        );
      }
      _drawCircle3D(canvas, size, cam, Vec3.zero, 2.2, Vec3.unitY, rayPaint);
    }
  }

  void _paintReferencePlanes(
    Canvas canvas,
    Size size,
    Feather3DCameraState cam,
  ) {
    for (final refPlane in scene.referencePlanes) {
      if (!refPlane.visible) continue;
      final hw = refPlane.width * 0.5;
      final hh = refPlane.height * 0.5;
      final right = Vec3.unitX.rotateY(refPlane.yaw) * hw;
      final up = Vec3.unitY * hh;
      final c = refPlane.center;
      final corners3d = [
        c - right + up,
        c + right + up,
        c + right - up,
        c - right - up,
      ];
      final projected = <Offset>[];
      for (final corner in corners3d) {
        final p = cam.project(corner, size);
        if (p == null) break;
        projected.add(p.screen);
      }
      if (projected.length != 4) continue;

      final poly = Path()..addPolygon(projected, true);
      final img = referenceImages[refPlane.id];
      if (img != null) {
        final bounds = poly.getBounds();
        canvas.save();
        canvas.clipPath(poly);
        paintImage(
          canvas: canvas,
          rect: bounds,
          image: img,
          fit: BoxFit.cover,
          opacity: refPlane.opacity,
          filterQuality: FilterQuality.medium,
        );
        canvas.restore();
      } else {
        canvas.drawPath(
          poly,
          Paint()
            ..color = accentColor.withValues(alpha: refPlane.opacity * 0.14),
        );
      }
      canvas.drawPath(
        poly,
        Paint()
          ..color = accentColor.withValues(alpha: 0.45)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1,
      );
    }
  }

  void _paintActiveGuide(Canvas canvas, Size size, Feather3DCameraState cam) {
    final fillPaint = Paint()
      ..color = accentColor.withValues(alpha: _isDarkBackdrop ? 0.09 : 0.07)
      ..style = PaintingStyle.fill;
    final wirePaint = Paint()
      ..color = accentColor.withValues(alpha: _isDarkBackdrop ? 0.46 : 0.5)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    final r = scene.guideRadius;
    final off = scene.guideOffset;
    final yaw = scene.guideYaw;

    switch (scene.activeGuide) {
      case Feather3DGuideKind.cameraPlane:
      case Feather3DGuideKind.surfaceSnap:
        final center = cam.target + cam.forward * off;
        final right = cam.right * 2.2;
        final up = cam.up * 1.65;
        _drawQuad3D(
          canvas,
          size,
          cam,
          [
            center - right - up,
            center + right - up,
            center + right + up,
            center - right + up,
          ],
          Paint()
            ..color = accentColor.withValues(alpha: 0.03)
            ..style = PaintingStyle.fill,
          Paint()
            ..color = accentColor.withValues(alpha: 0.24)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.9,
        );
      case Feather3DGuideKind.floorPlane:
        _drawQuad3D(
          canvas,
          size,
          cam,
          [
            Vec3(-2.6, off, -2.6),
            Vec3(2.6, off, -2.6),
            Vec3(2.6, off, 2.6),
            Vec3(-2.6, off, 2.6),
          ],
          fillPaint,
          wirePaint,
        );
      case Feather3DGuideKind.frontPlane:
        _drawQuad3D(
          canvas,
          size,
          cam,
          [
            Vec3(-2.4, 0, off).rotateY(yaw),
            Vec3(2.4, 0, off).rotateY(yaw),
            Vec3(2.4, 3.0, off).rotateY(yaw),
            Vec3(-2.4, 3.0, off).rotateY(yaw),
          ],
          fillPaint,
          wirePaint,
        );
      case Feather3DGuideKind.sidePlane:
        _drawQuad3D(
          canvas,
          size,
          cam,
          [
            Vec3(off, 0, -2.4).rotateY(yaw),
            Vec3(off, 0, 2.4).rotateY(yaw),
            Vec3(off, 3.0, 2.4).rotateY(yaw),
            Vec3(off, 3.0, -2.4).rotateY(yaw),
          ],
          fillPaint,
          wirePaint,
        );
      case Feather3DGuideKind.sphere:
        final center = Vec3(0, r, 0);
        for (final lat in [-0.55, 0.0, 0.55]) {
          final ringY = center.y + math.sin(lat) * r;
          final ringR = math.cos(lat) * r;
          _drawCircle3D(
            canvas,
            size,
            cam,
            Vec3(0, ringY, 0),
            ringR,
            Vec3.unitY,
            wirePaint,
          );
        }
        for (final lon in [0.0, math.pi / 3, 2 * math.pi / 3]) {
          _drawCircle3D(
            canvas,
            size,
            cam,
            center,
            r,
            Vec3(math.cos(lon), 0, math.sin(lon)),
            wirePaint,
          );
        }
      case Feather3DGuideKind.cylinder:
        final cr = r * 0.72;
        final h = r * 2.1;
        for (final y in [0.0, h * 0.5, h]) {
          _drawCircle3D(
            canvas,
            size,
            cam,
            Vec3(0, y, 0),
            cr,
            Vec3.unitY,
            wirePaint,
          );
        }
        for (var i = 0; i < 8; i++) {
          final a = i * math.pi / 4;
          _drawLine3D(
            canvas,
            size,
            cam,
            Vec3(math.cos(a) * cr, 0, math.sin(a) * cr),
            Vec3(math.cos(a) * cr, h, math.sin(a) * cr),
            wirePaint,
          );
        }
      case Feather3DGuideKind.box:
        final hx = r * 0.8;
        final hy = r * 1.6;
        final c = [
          Vec3(-hx, 0, -hx),
          Vec3(hx, 0, -hx),
          Vec3(hx, 0, hx),
          Vec3(-hx, 0, hx),
          Vec3(-hx, hy, -hx),
          Vec3(hx, hy, -hx),
          Vec3(hx, hy, hx),
          Vec3(-hx, hy, hx),
        ];
        const edges = [
          (0, 1),
          (1, 2),
          (2, 3),
          (3, 0),
          (4, 5),
          (5, 6),
          (6, 7),
          (7, 4),
          (0, 4),
          (1, 5),
          (2, 6),
          (3, 7),
        ];
        for (final (a, b) in edges) {
          _drawLine3D(canvas, size, cam, c[a], c[b], wirePaint);
        }
      case Feather3DGuideKind.cone:
        final cr = r * 0.85;
        final h = r * 2.0;
        final apex = Vec3(0, h, 0);
        _drawCircle3D(canvas, size, cam, Vec3.zero, cr, Vec3.unitY, wirePaint);
        _drawCircle3D(
          canvas,
          size,
          cam,
          Vec3(0, h * 0.5, 0),
          cr * 0.5,
          Vec3.unitY,
          wirePaint,
        );
        for (var i = 0; i < 8; i++) {
          final a = i * math.pi / 4;
          _drawLine3D(
            canvas,
            size,
            cam,
            Vec3(math.cos(a) * cr, 0, math.sin(a) * cr),
            apex,
            wirePaint,
          );
        }
      case Feather3DGuideKind.curvedSurface:
        final spine = scene.curvedGuideSpine.length >= 2
            ? scene.curvedGuideSpine
            : Feather3DRaycaster.defaultCurvedSpine(r);
        final h = scene.curvedGuideHeight;
        for (var i = 0; i < spine.length - 1; i++) {
          final a0 = spine[i].rotateY(yaw);
          final b0 = spine[i + 1].rotateY(yaw);
          final a1 = a0 + Vec3(0, h, 0);
          final b1 = b0 + Vec3(0, h, 0);
          _drawQuad3D(
            canvas,
            size,
            cam,
            [a0, b0, b1, a1],
            fillPaint,
            wirePaint,
          );
          if (i % 2 == 0) {
            _drawLine3D(
              canvas,
              size,
              cam,
              a0 + Vec3(0, h * 0.5, 0),
              b0 + Vec3(0, h * 0.5, 0),
              wirePaint,
            );
          }
        }
    }
  }

  void _paintFloorShadows(
    Canvas canvas,
    Size size,
    Feather3DCameraState cam,
    List<Feather3DStroke> strokes,
    List<Feather3DMeshSurface> meshes,
  ) {
    final lightDir = scene.lightDirection.normalized();
    final sunY = math.max(0.28, lightDir.y.abs());
    final sxFactor = -lightDir.x / sunY * 0.45;
    final szFactor = -lightDir.z / sunY * 0.45;
    final alpha = (_isDarkBackdrop ? 0.45 : 0.24) * scene.shadowStrength;
    final shadowColor = const Color(0xFF0F172A).withValues(alpha: alpha);

    for (final stroke in strokes) {
      if (stroke.points.length < 2) continue;
      for (var i = 0; i < stroke.points.length - 1; i++) {
        final a = stroke.points[i].position;
        final b = stroke.points[i + 1].position;
        final sa = Vec3(a.x + a.y * sxFactor, 0.002, a.z + a.y * szFactor);
        final sb = Vec3(b.x + b.y * sxFactor, 0.002, b.z + b.y * szFactor);
        final pa = cam.project(sa, size);
        final pb = cam.project(sb, size);
        if (pa == null || pb == null) continue;
        final w = (stroke.baseWidth * (pa.scale + pb.scale) * 0.42).clamp(
          1.2,
          28.0,
        );
        canvas.drawLine(
          pa.screen,
          pb.screen,
          Paint()
            ..color = shadowColor
            ..strokeWidth = w
            ..strokeCap = StrokeCap.round,
        );
      }
    }

    final meshShadowPaint = Paint()
      ..color = shadowColor.withValues(alpha: alpha * 0.72)
      ..style = PaintingStyle.fill;
    for (final mesh in meshes) {
      for (var i = 0; i + 2 < mesh.indices.length; i += 3) {
        final v0 = mesh.vertices[mesh.indices[i]];
        final v1 = mesh.vertices[mesh.indices[i + 1]];
        final v2 = mesh.vertices[mesh.indices[i + 2]];
        final p0 = cam.project(
          Vec3(v0.x + v0.y * sxFactor, 0.002, v0.z + v0.y * szFactor),
          size,
        );
        final p1 = cam.project(
          Vec3(v1.x + v1.y * sxFactor, 0.002, v1.z + v1.y * szFactor),
          size,
        );
        final p2 = cam.project(
          Vec3(v2.x + v2.y * sxFactor, 0.002, v2.z + v2.y * szFactor),
          size,
        );
        if (p0 == null || p1 == null || p2 == null) continue;
        canvas.drawPath(
          Path()..addPolygon([p0.screen, p1.screen, p2.screen], true),
          meshShadowPaint,
        );
      }
    }
  }

  static final Map<String, StudioBrushCategory> _studioBrushByName = {
    for (final brush in StudioBrushCategory.values) brush.name: brush,
  };

  static const Set<StudioBrushCategory> _glossyTubeBrushes = {
    StudioBrushCategory.inkPen,
    StudioBrushCategory.basicSize,
    StudioBrushCategory.gPen,
    StudioBrushCategory.maruPen,
    StudioBrushCategory.inkPrecision,
  };

  static const Set<StudioBrushCategory> _unshadedVividBrushes = {
    StudioBrushCategory.fxRainbow,
    StudioBrushCategory.fxGlow,
    StudioBrushCategory.highlighter,
  };

  Color _shadeColor3D({
    required Color baseColor,
    required Vec3 avgNormal,
    required double avgDepth,
    required Feather3DCameraState cam,
    required Vec3 lightDir,
    required Color fogColor,
    required Feather3DMaterialKind material,
    bool preserveVividColor = false,
    double? roughnessOverride,
    double? metallicOverride,
    double? emissiveOverride,
  }) {
    if (material == Feather3DMaterialKind.emissiveGlow ||
        (emissiveOverride != null && emissiveOverride > 0.72)) {
      final boost = ((emissiveOverride ?? 0.85) * 0.35).clamp(0.1, 0.55);
      return Color.lerp(baseColor, Colors.white, boost)!;
    }

    var segColor = baseColor;
    if (scene.lightingEnabled && !preserveVividColor) {
      final n = avgNormal.normalized();
      final rawDot = n.lengthSquared > 0.1 ? n.dot(lightDir) : 0.45;
      final ndl = (rawDot * 0.5 + 0.5).clamp(0.0, 1.0);
      final viewDir = -cam.forward;
      final halfVec = (lightDir + viewDir).normalized();
      final rough = (roughnessOverride ?? 0.55).clamp(0.05, 1.0);
      final shininess = (4.0 + (1.0 - rough) * 44.0).clamp(4.0, 48.0);
      final spec = n.lengthSquared > 0.1
          ? math.pow(math.max(0.0, n.dot(halfVec).abs()), shininess).toDouble()
          : 0.0;

      switch (material) {
        case Feather3DMaterialKind.matteClay:
          if (ndl > 0.58) {
            segColor = Color.lerp(
              segColor,
              scene.lightColor,
              (ndl - 0.58) * 0.28,
            )!;
          } else {
            segColor = Color.lerp(
              segColor,
              const Color(0xFF0B132B),
              (0.58 - ndl) * 0.34,
            )!;
          }
        case Feather3DMaterialKind.smoothPlastic:
          segColor = ndl > 0.55
              ? Color.lerp(segColor, scene.lightColor, (ndl - 0.55) * 0.35)!
              : Color.lerp(
                  segColor,
                  const Color(0xFF08123A),
                  (0.55 - ndl) * 0.38,
                )!;
          if (spec > 0.06) {
            segColor = Color.lerp(
              segColor,
              Colors.white,
              (spec * 0.65).clamp(0.0, 0.6),
            )!;
          }
        case Feather3DMaterialKind.metallic:
          final band = (ndl * 1.45 - 0.22).clamp(0.0, 1.0);
          segColor = Color.lerp(const Color(0xFF090D1C), segColor, band)!;
          if (spec > 0.03) {
            segColor = Color.lerp(
              segColor,
              Color.lerp(scene.lightColor, Colors.white, 0.5)!,
              (spec * 0.92).clamp(0.0, 0.85),
            )!;
          }
        case Feather3DMaterialKind.toonCel:
          if (ndl > 0.72) {
            segColor = Color.lerp(segColor, scene.lightColor, 0.22)!;
          } else if (ndl < 0.42) {
            segColor = Color.lerp(segColor, const Color(0xFF0F172A), 0.32)!;
          }
        case Feather3DMaterialKind.watercolorPaper:
          segColor = Color.lerp(
            segColor,
            Colors.white,
            0.14 + (1.0 - ndl) * 0.08,
          )!;
        case Feather3DMaterialKind.emissiveGlow:
          break;
      }

      // Per-vertex painted PBR overrides (Procreate 3D Roughness / Metallic / Emissive)
      if (roughnessOverride != null &&
          roughnessOverride < 0.45 &&
          spec > 0.04) {
        final glossBoost = ((0.45 - roughnessOverride) * 1.8 * spec).clamp(
          0.0,
          0.75,
        );
        segColor = Color.lerp(segColor, Colors.white, glossBoost)!;
      }
      if (metallicOverride != null && metallicOverride > 0.25) {
        final m = metallicOverride.clamp(0.0, 1.0);
        final metalBand = (ndl * 1.5 - 0.25).clamp(0.0, 1.0);
        final metalBase = Color.lerp(
          const Color(0xFF090D1C),
          segColor,
          metalBand,
        )!;
        segColor = Color.lerp(segColor, metalBase, m * 0.7)!;
        if (spec > 0.03) {
          segColor = Color.lerp(
            segColor,
            Colors.white,
            (spec * m * 0.9).clamp(0.0, 0.85),
          )!;
        }
      }
      if (emissiveOverride != null && emissiveOverride > 0.05) {
        segColor = Color.lerp(
          segColor,
          Color.lerp(baseColor, Colors.white, 0.45)!,
          emissiveOverride.clamp(0.0, 1.0),
        )!;
      }
    }

    if (scene.postFx == Feather3DPostFx.depthFog) {
      final fogFactor =
          ((avgDepth - cam.distance * 0.75) / (cam.distance * 1.35)).clamp(
            0.0,
            0.72,
          );
      segColor = Color.lerp(segColor, fogColor, fogFactor)!;
    }
    return segColor;
  }

  void _paintGeometry3D(
    Canvas canvas,
    Size size,
    Feather3DCameraState cam,
    List<Feather3DStroke> strokes,
    List<Feather3DMeshSurface> meshes,
    Color fogColor,
  ) {
    final lightDir = scene.lightDirection.normalized();
    final items = <_Projected3DDrawItem>[];

    // 1. Collect Z-sorted triangles from Loft, 3D Fill & Revolve meshes
    for (final mesh in meshes) {
      final layerAlpha = (layerOpacities?[mesh.layerId] ?? 1.0).clamp(0.0, 1.0);
      final totalAlpha = (mesh.opacity * layerAlpha).clamp(0.0, 1.0);
      if (totalAlpha <= 0.01 || mesh.vertices.isEmpty) continue;

      final projectedVerts = <Projected3DPoint?>[
        for (final v in mesh.vertices) cam.project(v, size),
      ];
      for (var i = 0; i + 2 < mesh.indices.length; i += 3) {
        final ia = mesh.indices[i];
        final ib = mesh.indices[i + 1];
        final ic = mesh.indices[i + 2];
        if (ia >= projectedVerts.length ||
            ib >= projectedVerts.length ||
            ic >= projectedVerts.length) {
          continue;
        }
        final pa = projectedVerts[ia];
        final pb = projectedVerts[ib];
        final pc = projectedVerts[ic];
        if (pa == null || pb == null || pc == null) continue;

        final avgDepth = (pa.depth + pb.depth + pc.depth) / 3.0;
        final n = (mesh.vertices[ib] - mesh.vertices[ia])
            .cross(mesh.vertices[ic] - mesh.vertices[ia])
            .normalized();
        final faceNormal = n.dot(-cam.forward) < 0 ? -n : n;
        final ca = mesh.colorAtVertex(ia);
        final cb = mesh.colorAtVertex(ib);
        final cc = mesh.colorAtVertex(ic);
        final baseTriColor = mesh.vertexColors == null
            ? mesh.color
            : Color.from(
                alpha: ((ca.a + cb.a + cc.a) / 3.0).clamp(0.0, 1.0),
                red: ((ca.r + cb.r + cc.r) / 3.0).clamp(0.0, 1.0),
                green: ((ca.g + cb.g + cc.g) / 3.0).clamp(0.0, 1.0),
                blue: ((ca.b + cb.b + cc.b) / 3.0).clamp(0.0, 1.0),
              );
        final avgRough = mesh.vertexRoughness == null
            ? null
            : (mesh.roughnessAtVertex(ia) +
                      mesh.roughnessAtVertex(ib) +
                      mesh.roughnessAtVertex(ic)) /
                  3.0;
        final avgMetal = mesh.vertexMetallic == null
            ? null
            : (mesh.metallicAtVertex(ia) +
                      mesh.metallicAtVertex(ib) +
                      mesh.metallicAtVertex(ic)) /
                  3.0;
        final avgEmissive = mesh.vertexEmissive == null
            ? null
            : (mesh.emissiveAtVertex(ia) +
                      mesh.emissiveAtVertex(ib) +
                      mesh.emissiveAtVertex(ic)) /
                  3.0;
        final shaded = _shadeColor3D(
          baseColor: baseTriColor,
          avgNormal: faceNormal,
          avgDepth: avgDepth,
          cam: cam,
          lightDir: lightDir,
          fogColor: fogColor,
          material: mesh.material,
          roughnessOverride: avgRough,
          metallicOverride: avgMetal,
          emissiveOverride: avgEmissive,
        );
        items.add(
          _Projected3DTriangle(
            a: pa.screen,
            b: pb.screen,
            c: pc.screen,
            depth: avgDepth,
            color: shaded.withValues(alpha: totalAlpha),
            material: mesh.material,
          ),
        );
      }
    }

    // 2. Collect strokes (Krita / Unified brush engines + legacy fallback)
    for (final stroke in strokes) {
      final layerAlpha = (layerOpacities?[stroke.layerId] ?? 1.0).clamp(
        0.0,
        1.0,
      );
      final totalAlpha = (stroke.opacity * layerAlpha).clamp(0.0, 1.0);
      if (totalAlpha <= 0.01 || stroke.points.isEmpty) continue;

      final studioBrush = stroke.studioBrushName != null
          ? _studioBrushByName[stroke.studioBrushName!]
          : null;
      final engineConfig = stroke.engineConfigJson != null
          ? BrushStudioConfig.fromStoredStroke(stroke.engineConfigJson)
          : null;

      if (stroke.isFlat &&
          (stroke.paintModeName != null ||
              (studioBrush == null && engineConfig == null))) {
        _collectProjectedFlatRibbons(
          items: items,
          stroke: stroke,
          totalAlpha: totalAlpha,
          size: size,
          cam: cam,
          lightDir: lightDir,
          fogColor: fogColor,
        );
        continue;
      }

      if (stroke.paintModeName != null ||
          studioBrush != null ||
          engineConfig != null) {
        if (stroke.isFlat) {
          // Check average viewing foreshortening: when viewed sideways (edge-on),
          // collapse authentic Krita/Unified brushes into a razor-thin 3D flat ribbon!
          var nx = 0.0;
          var ny = 0.0;
          var nz = 0.0;
          for (final pt in stroke.points) {
            nx += pt.normal.x;
            ny += pt.normal.y;
            nz += pt.normal.z;
          }
          final avgN = Vec3(nx, ny, nz).lengthSquared > 1e-6
              ? Vec3(nx, ny, nz).normalized()
              : Vec3.unitZ;
          final edgeDot = avgN.dot(-cam.forward).abs().clamp(0.0, 1.0);
          if (edgeDot <= 0.34) {
            _collectProjectedFlatRibbons(
              items: items,
              stroke: stroke,
              totalAlpha: totalAlpha,
              size: size,
              cam: cam,
              lightDir: lightDir,
              fogColor: fogColor,
            );
            continue;
          }
        }
        _collectProjectedBrushRuns(
          items: items,
          stroke: stroke,
          studioBrush: studioBrush,
          engineConfig: engineConfig,
          totalAlpha: totalAlpha,
          size: size,
          cam: cam,
          lightDir: lightDir,
          fogColor: fogColor,
        );
        continue;
      }

      if (stroke.points.length == 1) {
        final p = stroke.points.first;
        final proj = cam.project(p.position, size);
        if (proj != null) {
          final w = (stroke.baseWidth * p.pressure * proj.scale).clamp(
            1.5,
            80.0,
          );
          items.add(
            _Projected3DSegment(
              a: proj.screen,
              b: proj.screen,
              depth: proj.depth,
              width: w,
              color: stroke.color.withValues(alpha: totalAlpha),
              style: stroke.brushStyle,
              material: stroke.material,
              isDot: true,
            ),
          );
        }
        continue;
      }

      final pts = stroke.points;
      final count = pts.length;
      for (var i = 0; i < count - 1; i++) {
        final p0 = pts[i];
        final p1 = pts[i + 1];
        final pr0 = cam.project(p0.position, size);
        final pr1 = cam.project(p1.position, size);
        if (pr0 == null || pr1 == null) continue;

        final avgDepth = (pr0.depth + pr1.depth) * 0.5;
        final avgScale = (pr0.scale + pr1.scale) * 0.5;
        final t = count <= 2 ? 0.5 : (i + 0.5) / (count - 1);
        final taper = math.min(
          1.0,
          math.min(t * 7.0 + 0.25, (1.0 - t) * 7.0 + 0.25),
        );
        final pressure = (p0.pressure + p1.pressure) * 0.5;
        final screenW = (stroke.baseWidth * pressure * taper * avgScale).clamp(
          1.0,
          96.0,
        );
        final segBase = Color.lerp(
          p0.color ?? stroke.color,
          p1.color ?? stroke.color,
          0.5,
        )!;
        final segColor = _shadeColor3D(
          baseColor: segBase,
          avgNormal: p0.normal + p1.normal,
          avgDepth: avgDepth,
          cam: cam,
          lightDir: lightDir,
          fogColor: fogColor,
          material: stroke.material,
        );
        items.add(
          _Projected3DSegment(
            a: pr0.screen,
            b: pr1.screen,
            depth: avgDepth,
            width: screenW,
            color: segColor.withValues(alpha: totalAlpha),
            style: stroke.brushStyle,
            material: stroke.material,
            isDot: stroke.brushStyle == Feather3DBrushStyle.dotted,
          ),
        );
      }
    }

    // Painter's algorithm: far -> near across ALL triangles & brush strokes
    items.sort((x, y) => y.depth.compareTo(x.depth));

    for (final item in items) {
      switch (item) {
        case _Projected3DTriangle():
          final triPath = Path()..addPolygon([item.a, item.b, item.c], true);
          if (scene.postFx == Feather3DPostFx.glow ||
              item.material == Feather3DMaterialKind.emissiveGlow) {
            canvas.drawPath(
              triPath,
              Paint()
                ..color = item.color.withValues(alpha: item.color.a * 0.28)
                ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6.0),
            );
          }
          canvas.drawPath(
            triPath,
            Paint()
              ..color = item.color
              ..style = PaintingStyle.fill
              ..isAntiAlias = true,
          );
          // Subtle anti-seam hairline matching triangle color (or ink outline for Toon)
          canvas.drawPath(
            triPath,
            Paint()
              ..color =
                  (item.material == Feather3DMaterialKind.toonCel ||
                      scene.postFx == Feather3DPostFx.toonOutline)
                  ? const Color(0xFF0B1222).withValues(alpha: 0.25)
                  : item.color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 0.65,
          );
        case _Projected3DFlatRibbon():
          _paintFlatRibbon(canvas, item);
        case _Projected3DBrushRun():
          _paintProjectedBrushRun(canvas, item, fogColor);
        case _Projected3DSegment():
          _paintLegacySegment(canvas, item);
      }
    }
  }

  /// Projects a true 3D planar flat ribbon (Paint Brush or Flat Draw Brush)
  /// strictly inside each point's 3D drawing plane so orbiting sideways
  /// naturally foreshortens the stroke into a razor-thin flat sheet (Feather 3D style).
  void _collectProjectedFlatRibbons({
    required List<_Projected3DDrawItem> items,
    required Feather3DStroke stroke,
    required double totalAlpha,
    required Size size,
    required Feather3DCameraState cam,
    required Vec3 lightDir,
    required Color fogColor,
  }) {
    final pts = stroke.points;
    if (pts.isEmpty) return;

    Vec3 orthoTo(Vec3 v) {
      final ref = v.y.abs() < 0.9 ? Vec3.unitY : Vec3.unitX;
      return v.cross(ref).normalized();
    }

    // Single-tap dot: build a true 3D planar flat disc in the surface plane.
    if (pts.length == 1) {
      final pt = pts.first;
      final n = pt.normal.lengthSquared > 1e-6
          ? pt.normal.normalized()
          : Vec3.unitZ;
      final u = orthoTo(n);
      final v = n.cross(u).normalized();
      final r = math.max(0.008, stroke.baseWidth * 0.5 * pt.pressure);
      final centerProj = cam.project(pt.position, size);
      if (centerProj == null) return;
      final poly = <Offset>[];
      const steps = 16;
      for (var s = 0; s < steps; s++) {
        final a = (s / steps) * math.pi * 2.0;
        final wp = pt.position + u * (math.cos(a) * r) + v * (math.sin(a) * r);
        final pr = cam.project(wp, size);
        if (pr != null) poly.add(pr.screen);
      }
      if (poly.length < 3) return;
      final edgeDot = n.dot(-cam.forward).abs().clamp(0.0, 1.0);
      final shaded = _shadeColor3D(
        baseColor: pt.color ?? stroke.color,
        avgNormal: n,
        avgDepth: centerProj.depth,
        cam: cam,
        lightDir: lightDir,
        fogColor: fogColor,
        material: stroke.material,
        preserveVividColor: stroke.paintModeName != null,
      );
      items.add(
        _Projected3DFlatRibbon(
          polygon: poly,
          centerLine: [centerProj.screen],
          depth: centerProj.depth,
          color: shaded,
          alpha: totalAlpha,
          edgeDot: edgeDot,
          screenWidthHint: (r * 2.0 * centerProj.scale).clamp(2.0, 220.0),
          paintModeName: stroke.paintModeName,
          paintBlendModeName: stroke.paintBlendModeName,
          material: stroke.material,
          style: stroke.brushStyle,
        ),
      );
      return;
    }

    // Build continuous planar left/right 3D ribbon edge vertices.
    final nCount = pts.length;
    final left3d = List<Vec3>.filled(nCount, Vec3.zero);
    final right3d = List<Vec3>.filled(nCount, Vec3.zero);
    final tans = List<Vec3>.filled(nCount, Vec3.unitX);
    final sides = List<Vec3>.filled(nCount, Vec3.unitY);
    final halfWidths = List<double>.filled(nCount, 0.02);
    Vec3? prevSide;

    for (var i = 0; i < nCount; i++) {
      final cur = pts[i];
      final surfN = cur.normal.lengthSquared > 1e-6
          ? cur.normal.normalized()
          : Vec3.unitZ;
      final Vec3 rawTan;
      if (i == 0) {
        rawTan = pts[1].position - cur.position;
      } else if (i == nCount - 1) {
        rawTan = cur.position - pts[nCount - 2].position;
      } else {
        rawTan = pts[i + 1].position - pts[i - 1].position;
      }
      final planarTan = rawTan - surfN * rawTan.dot(surfN);
      final tan = planarTan.lengthSquared > 1e-6
          ? planarTan.normalized()
          : orthoTo(surfN);
      var side = tan.cross(surfN);
      side = side.lengthSquared > 1e-6 ? side.normalized() : orthoTo(tan);
      if (prevSide != null && side.dot(prevSide) < 0) side = -side;
      prevSide = side;

      final t = i / (nCount - 1);
      final endTaper = stroke.paintModeName != null
          ? 1.0
          : math.min(1.0, math.min(t * 7.5 + 0.35, (1.0 - t) * 7.5 + 0.35));
      final hw = math.max(
        0.006,
        stroke.baseWidth * 0.5 * cur.pressure * endTaper,
      );
      tans[i] = tan;
      sides[i] = side;
      halfWidths[i] = hw;
      left3d[i] = cur.position - side * hw;
      right3d[i] = cur.position + side * hw;
    }

    // Split into depth/color-consistent ribbon chunks for accurate 3D Z-sorting.
    var startIdx = 0;
    while (startIdx < nCount - 1) {
      var endIdx = math.min(nCount - 1, startIdx + 10);
      final cStart = pts[startIdx].color ?? stroke.color;
      for (var k = startIdx + 1; k <= endIdx; k++) {
        final ck = pts[k].color ?? stroke.color;
        final diff =
            (ck.r - cStart.r).abs() +
            (ck.g - cStart.g).abs() +
            (ck.b - cStart.b).abs();
        if (diff > 0.05) {
          endIdx = k;
          break;
        }
      }

      final leftScreen = <Offset>[];
      final rightScreen = <Offset>[];
      final centerScreen = <Offset>[];
      var depthSum = 0.0;
      var scaleSum = 0.0;
      var nx = 0.0;
      var ny = 0.0;
      var nz = 0.0;
      var cr = 0.0;
      var cg = 0.0;
      var cb = 0.0;
      var validSamples = 0;

      for (var i = startIdx; i <= endIdx; i++) {
        final pl = cam.project(left3d[i], size);
        final pr = cam.project(right3d[i], size);
        final pc = cam.project(pts[i].position, size);
        if (pl == null || pr == null || pc == null) continue;
        leftScreen.add(pl.screen);
        rightScreen.add(pr.screen);
        centerScreen.add(pc.screen);
        depthSum += pc.depth;
        scaleSum += pc.scale;
        nx += pts[i].normal.x;
        ny += pts[i].normal.y;
        nz += pts[i].normal.z;
        final col = pts[i].color ?? stroke.color;
        cr += col.r;
        cg += col.g;
        cb += col.b;
        validSamples++;
      }

      if (validSamples >= 2) {
        final poly = <Offset>[...leftScreen];
        // Planar 3D rounded end cap at stroke end
        if (endIdx == nCount - 1) {
          final endPos = pts[endIdx].position;
          final sVec = sides[endIdx];
          final tVec = tans[endIdx];
          final hw = halfWidths[endIdx];
          for (var c = 1; c < 6; c++) {
            final ang = (c / 6.0) * math.pi;
            final wp =
                endPos -
                sVec * (math.cos(ang) * hw) +
                tVec * (math.sin(ang) * hw);
            final proj = cam.project(wp, size);
            if (proj != null) poly.add(proj.screen);
          }
        }
        poly.addAll(rightScreen.reversed);
        // Planar 3D rounded start cap at stroke start
        if (startIdx == 0) {
          final startPos = pts[0].position;
          final sVec = sides[0];
          final tVec = tans[0];
          final hw = halfWidths[0];
          for (var c = 1; c < 6; c++) {
            final ang = (c / 6.0) * math.pi;
            final wp =
                startPos +
                sVec * (math.cos(ang) * hw) -
                tVec * (math.sin(ang) * hw);
            final proj = cam.project(wp, size);
            if (proj != null) poly.add(proj.screen);
          }
        }

        final avgDepth = depthSum / validSamples;
        final avgScale = scaleSum / validSamples;
        final avgNormal = Vec3(nx, ny, nz).lengthSquared > 1e-6
            ? Vec3(nx, ny, nz).normalized()
            : Vec3.unitZ;
        final edgeDot = avgNormal.dot(-cam.forward).abs().clamp(0.0, 1.0);
        final avgCol = Color.from(
          alpha: 1.0,
          red: (cr / validSamples).clamp(0.0, 1.0),
          green: (cg / validSamples).clamp(0.0, 1.0),
          blue: (cb / validSamples).clamp(0.0, 1.0),
        );
        final shaded = _shadeColor3D(
          baseColor: avgCol,
          avgNormal: avgNormal,
          avgDepth: avgDepth,
          cam: cam,
          lightDir: lightDir,
          fogColor: fogColor,
          material: stroke.material,
          preserveVividColor: stroke.paintModeName != null,
        );
        items.add(
          _Projected3DFlatRibbon(
            polygon: poly,
            centerLine: centerScreen,
            depth: avgDepth,
            color: shaded,
            alpha: totalAlpha,
            edgeDot: edgeDot,
            screenWidthHint: (stroke.baseWidth * avgScale).clamp(2.0, 220.0),
            paintModeName: stroke.paintModeName,
            paintBlendModeName: stroke.paintBlendModeName,
            material: stroke.material,
            style: stroke.brushStyle,
          ),
        );
      }

      startIdx = endIdx;
    }
  }

  void _paintFlatRibbon(Canvas canvas, _Projected3DFlatRibbon ribbon) {
    if (ribbon.polygon.length < 3) return;
    final poly = Path()..addPolygon(ribbon.polygon, true);
    final a = ribbon.alpha.clamp(0.05, 1.0);
    final base = ribbon.color;
    final blend = switch (ribbon.paintBlendModeName) {
      'multiply' => BlendMode.multiply,
      'screen' => BlendMode.screen,
      'overlay' => BlendMode.overlay,
      'hue' => BlendMode.hue,
      _ => BlendMode.srcOver,
    };
    // Blur / bloom radius scales strictly with `edgeDot` so when orbited sideways
    // (edge-on), the ribbon collapses cleanly into a razor-thin flat edge!
    final flatBlurScale = ribbon.edgeDot * ribbon.edgeDot;

    if (scene.postFx == Feather3DPostFx.glow ||
        ribbon.style == Feather3DBrushStyle.neonGlow ||
        ribbon.material == Feather3DMaterialKind.emissiveGlow) {
      final glowBlur = (8.0 * flatBlurScale).clamp(0.5, 10.0);
      canvas.drawPath(
        poly,
        Paint()
          ..color = base.withValues(alpha: (a * 0.34).clamp(0.05, 0.55))
          ..style = PaintingStyle.fill
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, glowBlur),
      );
    }

    switch (ribbon.paintModeName) {
      case 'airbrush':
        final blurR = (ribbon.screenWidthHint * 0.32 * flatBlurScale).clamp(
          0.6,
          28.0,
        );
        canvas.drawPath(
          poly,
          Paint()
            ..color = base.withValues(alpha: (a * 0.52).clamp(0.06, 0.85))
            ..style = PaintingStyle.fill
            ..blendMode = blend
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, blurR),
        );
      case 'watercolor':
        final edgeCol = Color.lerp(base, const Color(0xFF0F172A), 0.24)!;
        canvas.drawPath(
          poly,
          Paint()
            ..color = base.withValues(alpha: (a * 0.44).clamp(0.08, 0.72))
            ..style = PaintingStyle.fill
            ..blendMode = blend,
        );
        canvas.drawPath(
          poly,
          Paint()
            ..color = edgeCol.withValues(alpha: (a * 0.34).clamp(0.06, 0.6))
            ..style = PaintingStyle.stroke
            ..strokeWidth = (2.2 * ribbon.edgeDot).clamp(0.6, 2.5)
            ..blendMode = blend,
        );
      case 'oilWet':
        canvas.drawPath(
          poly,
          Paint()
            ..color = base.withValues(alpha: (a * 0.94).clamp(0.1, 1.0))
            ..style = PaintingStyle.fill
            ..blendMode = blend,
        );
        if (ribbon.centerLine.length >= 2 && ribbon.edgeDot > 0.2) {
          canvas.drawPath(
            _buildSmoothPath(ribbon.centerLine),
            Paint()
              ..color = Color.lerp(base, Colors.white, 0.2)!.withValues(
                alpha: (a * 0.32 * ribbon.edgeDot).clamp(0.04, 0.45),
              )
              ..style = PaintingStyle.stroke
              ..strokeCap = StrokeCap.round
              ..strokeWidth = (ribbon.screenWidthHint * 0.16 * ribbon.edgeDot)
                  .clamp(0.8, 12.0),
          );
        }
      case 'gouache':
        canvas.drawPath(
          poly,
          Paint()
            ..color = Color.lerp(
              base,
              Colors.white,
              0.04,
            )!.withValues(alpha: (a * 0.96).clamp(0.1, 1.0))
            ..style = PaintingStyle.fill
            ..blendMode = blend,
        );
      case 'acrylic':
        final hsl = HSLColor.fromColor(base);
        final vivid = hsl
            .withSaturation((hsl.saturation * 1.08).clamp(0.0, 1.0))
            .toColor();
        canvas.drawPath(
          poly,
          Paint()
            ..color = vivid.withValues(alpha: (a * 0.94).clamp(0.1, 1.0))
            ..style = PaintingStyle.fill
            ..blendMode = blend,
        );
      case 'colorize':
        canvas.drawPath(
          poly,
          Paint()
            ..color = base.withValues(alpha: (a * 0.56).clamp(0.08, 0.85))
            ..style = PaintingStyle.fill
            ..blendMode = BlendMode.color,
        );
      case 'pigment':
        final softEdge = (ribbon.screenWidthHint * 0.06 * flatBlurScale).clamp(
          0.0,
          4.0,
        );
        canvas.drawPath(
          poly,
          Paint()
            ..color = base.withValues(alpha: (a * 0.92).clamp(0.12, 1.0))
            ..style = PaintingStyle.fill
            ..blendMode = blend
            ..maskFilter = softEdge > 0.6
                ? MaskFilter.blur(BlurStyle.normal, softEdge)
                : null,
        );
      default:
        // Flat Draw Brush ribbon
        canvas.drawPath(
          poly,
          Paint()
            ..color = base.withValues(alpha: a)
            ..style = PaintingStyle.fill
            ..isAntiAlias = true,
        );
        if (ribbon.material == Feather3DMaterialKind.toonCel ||
            ribbon.style == Feather3DBrushStyle.toonInk ||
            scene.postFx == Feather3DPostFx.toonOutline) {
          canvas.drawPath(
            poly,
            Paint()
              ..color = const Color(0xFF0B1222).withValues(alpha: a * 0.72)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.2,
          );
        }
    }

    // Crisp 1.1px razor-thin edge hairline when viewed nearly edge-on (side view)
    // so flat strokes visibly read as ultra-thin paper planes when orbited 90°.
    if (ribbon.edgeDot < 0.24 && ribbon.centerLine.length >= 2) {
      canvas.drawPath(
        _buildSmoothPath(ribbon.centerLine),
        Paint()
          ..color = base.withValues(alpha: (a * 0.9).clamp(0.15, 1.0))
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 1.2,
      );
    }
  }

  void _collectProjectedBrushRuns({
    required List<_Projected3DDrawItem> items,
    required Feather3DStroke stroke,
    required StudioBrushCategory? studioBrush,
    required BrushStudioConfig? engineConfig,
    required double totalAlpha,
    required Size size,
    required Feather3DCameraState cam,
    required Vec3 lightDir,
    required Color fogColor,
  }) {
    final projectedPts = <(Projected3DPoint, Feather3DStrokePoint)?>[
      for (final pt in stroke.points)
        if (cam.project(pt.position, size) case final proj?)
          (proj, pt)
        else
          null,
    ];

    final preserveVivid =
        studioBrush != null && _unshadedVividBrushes.contains(studioBrush);

    var runIndex = 0;
    var current = <(Projected3DPoint, Feather3DStrokePoint)>[];
    var minRunDepth = double.infinity;
    var maxRunDepth = double.negativeInfinity;

    void flushRun() {
      if (current.isEmpty) return;
      var depthSum = 0.0;
      var scaleSum = 0.0;
      var pressureSum = 0.0;
      var nx = 0.0;
      var ny = 0.0;
      var nz = 0.0;
      var cr = 0.0;
      var cg = 0.0;
      var cb = 0.0;
      for (final (proj, src) in current) {
        depthSum += proj.depth;
        scaleSum += proj.scale;
        pressureSum += src.pressure;
        nx += src.normal.x;
        ny += src.normal.y;
        nz += src.normal.z;
        final ptCol = src.color ?? stroke.color;
        cr += ptCol.r;
        cg += ptCol.g;
        cb += ptCol.b;
      }
      final n = current.length;
      final avgDepth = depthSum / n;
      final avgScale = scaleSum / n;
      final avgPressure = pressureSum / n;
      final avgBaseColor = Color.from(
        alpha: 1.0,
        red: (cr / n).clamp(0.0, 1.0),
        green: (cg / n).clamp(0.0, 1.0),
        blue: (cb / n).clamp(0.0, 1.0),
      );
      final maxW = stroke.paintModeName != null ? 240.0 : 110.0;
      final minW = stroke.paintModeName != null ? 4.0 : 1.2;
      final avgNormal = Vec3(nx, ny, nz).lengthSquared > 1e-6
          ? Vec3(nx, ny, nz).normalized()
          : Vec3.unitZ;
      final foreshorten = stroke.isFlat
          ? (0.28 + 0.72 * avgNormal.dot(-cam.forward).abs().clamp(0.0, 1.0))
          : 1.0;
      final screenW = (stroke.baseWidth * avgPressure * avgScale * foreshorten)
          .clamp(minW, maxW);
      final shaded = _shadeColor3D(
        baseColor: avgBaseColor,
        avgNormal: Vec3(nx, ny, nz),
        avgDepth: avgDepth,
        cam: cam,
        lightDir: lightDir,
        fogColor: fogColor,
        material: stroke.material,
        preserveVividColor: preserveVivid || stroke.paintModeName != null,
      );
      items.add(
        _Projected3DBrushRun(
          strokeId: '${stroke.id}_r$runIndex',
          points: [for (final (proj, _) in current) proj.screen],
          pressures: [for (final (_, src) in current) src.pressure],
          depth: avgDepth,
          width: screenW,
          color: shaded,
          alpha: totalAlpha,
          style: stroke.brushStyle,
          material: stroke.material,
          studioBrush: studioBrush,
          engineConfig: engineConfig,
          paintModeName: stroke.paintModeName,
          paintBlendModeName: stroke.paintBlendModeName,
        ),
      );
      runIndex++;
    }

    for (final entry in projectedPts) {
      if (entry == null) {
        flushRun();
        current = [];
        minRunDepth = double.infinity;
        maxRunDepth = double.negativeInfinity;
        continue;
      }
      final d = entry.$1.depth;
      final entryColor = entry.$2.color ?? stroke.color;
      final prevColor = current.isNotEmpty
          ? (current.last.$2.color ?? stroke.color)
          : entryColor;
      final colorShift =
          (entryColor.r - prevColor.r).abs() +
          (entryColor.g - prevColor.g).abs() +
          (entryColor.b - prevColor.b).abs();

      current.add(entry);
      if (d < minRunDepth) minRunDepth = d;
      if (d > maxRunDepth) maxRunDepth = d;

      if ((current.length >= 18 && (maxRunDepth - minRunDepth) > 0.4) ||
          (current.length >= 2 && colorShift > 0.045)) {
        flushRun();
        current = [entry];
        minRunDepth = d;
        maxRunDepth = d;
      }
    }
    flushRun();
  }

  void _paint3DPaintBrushRun(Canvas canvas, _Projected3DBrushRun run) {
    final pts = run.points;
    if (pts.isEmpty) return;
    final w = run.width.clamp(4.0, 240.0);
    final a = run.alpha.clamp(0.05, 1.0);
    final base = run.color;
    final blend = switch (run.paintBlendModeName) {
      'multiply' => BlendMode.multiply,
      'screen' => BlendMode.screen,
      'overlay' => BlendMode.overlay,
      'hue' => BlendMode.hue,
      _ => BlendMode.srcOver,
    };

    final isSingleDot =
        pts.length == 1 || pts.every((p) => (p - pts.first).distance < 0.8);
    final path = isSingleDot ? null : _buildSmoothPath(pts);

    void drawStrokeOrDot(Paint paint) {
      paint.blendMode = blend;
      if (isSingleDot) {
        final radius = paint.strokeWidth * 0.5;
        paint.style = PaintingStyle.fill;
        canvas.drawCircle(pts.first, radius, paint);
      } else {
        paint.style = PaintingStyle.stroke;
        paint.strokeCap = StrokeCap.round;
        paint.strokeJoin = StrokeJoin.round;
        canvas.drawPath(path!, paint);
      }
    }

    switch (run.paintModeName) {
      case 'airbrush':
        // Soft wide Gaussian mist + smooth central glow
        drawStrokeOrDot(
          Paint()
            ..color = base.withValues(alpha: (a * 0.34).clamp(0.04, 0.7))
            ..strokeWidth = w * 1.45
            ..maskFilter = MaskFilter.blur(
              BlurStyle.normal,
              (w * 0.42).clamp(4.0, 36.0),
            ),
        );
        drawStrokeOrDot(
          Paint()
            ..color = base.withValues(alpha: (a * 0.48).clamp(0.06, 0.85))
            ..strokeWidth = w * 0.72
            ..maskFilter = MaskFilter.blur(
              BlurStyle.normal,
              (w * 0.2).clamp(2.0, 18.0),
            ),
        );

      case 'watercolor':
        // Wet-on-wet translucent wash with darker pigment edge bloom
        final edgeCol = Color.lerp(base, const Color(0xFF0F172A), 0.24)!;
        drawStrokeOrDot(
          Paint()
            ..color = edgeCol.withValues(alpha: (a * 0.26).clamp(0.05, 0.55))
            ..strokeWidth = w * 1.18
            ..maskFilter = MaskFilter.blur(
              BlurStyle.normal,
              (w * 0.14).clamp(1.5, 10.0),
            ),
        );
        drawStrokeOrDot(
          Paint()
            ..color = base.withValues(alpha: (a * 0.42).clamp(0.08, 0.72))
            ..strokeWidth = w * 0.96,
        );
        drawStrokeOrDot(
          Paint()
            ..color = Color.lerp(
              base,
              Colors.white,
              0.18,
            )!.withValues(alpha: (a * 0.18).clamp(0.04, 0.38))
            ..strokeWidth = w * 0.55,
        );

      case 'oilWet':
        // Thick multi-bristle impasto oil paint with wet sheen ridge
        drawStrokeOrDot(
          Paint()
            ..color = Color.lerp(
              base,
              const Color(0xFF0F172A),
              0.14,
            )!.withValues(alpha: (a * 0.9).clamp(0.1, 1.0))
            ..strokeWidth = w * 1.04,
        );
        drawStrokeOrDot(
          Paint()
            ..color = base.withValues(alpha: (a * 0.92).clamp(0.1, 1.0))
            ..strokeWidth = w * 0.86,
        );
        if (!isSingleDot) {
          // Parallel bristle ridges & wet specular streak
          canvas.save();
          canvas.translate(-w * 0.12, -w * 0.12);
          drawStrokeOrDot(
            Paint()
              ..color = Color.lerp(
                base,
                Colors.white,
                0.22,
              )!.withValues(alpha: (a * 0.42).clamp(0.06, 0.65))
              ..strokeWidth = (w * 0.24).clamp(1.5, 22.0),
          );
          canvas.restore();
        }

      case 'gouache':
        // Velvety opaque matte flat-paint coverage
        final matte = Color.lerp(base, Colors.white, 0.04)!;
        drawStrokeOrDot(
          Paint()
            ..color = matte.withValues(alpha: (a * 0.96).clamp(0.1, 1.0))
            ..strokeWidth = w * 1.05,
        );

      case 'acrylic':
        // Vibrant satin opaque body with crisp satin sheen
        final hsl = HSLColor.fromColor(base);
        final vivid = hsl
            .withSaturation((hsl.saturation * 1.08).clamp(0.0, 1.0))
            .toColor();
        drawStrokeOrDot(
          Paint()
            ..color = vivid.withValues(alpha: (a * 0.94).clamp(0.1, 1.0))
            ..strokeWidth = w,
        );
        if (!isSingleDot) {
          canvas.save();
          canvas.translate(0, -w * 0.14);
          drawStrokeOrDot(
            Paint()
              ..color = Colors.white.withValues(
                alpha: (a * 0.18).clamp(0.03, 0.3),
              )
              ..strokeWidth = (w * 0.22).clamp(1.5, 16.0),
          );
          canvas.restore();
        }

      case 'colorize':
        // Translucent hue glaze wash
        final glazePaint = Paint()
          ..color = base.withValues(alpha: (a * 0.52).clamp(0.08, 0.85))
          ..strokeWidth = w * 1.15
          ..maskFilter = MaskFilter.blur(
            BlurStyle.normal,
            (w * 0.12).clamp(1.0, 10.0),
          )
          ..blendMode = BlendMode.color;
        if (isSingleDot) {
          glazePaint.style = PaintingStyle.fill;
          canvas.drawCircle(pts.first, w * 0.58, glazePaint);
        } else {
          glazePaint
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round;
          canvas.drawPath(path!, glazePaint);
        }

      default:
        // 'pigment': lush Kubelka-Munk spectral paint brush with soft textured body
        drawStrokeOrDot(
          Paint()
            ..color = base.withValues(alpha: (a * 0.45).clamp(0.08, 0.78))
            ..strokeWidth = w * 1.16
            ..maskFilter = MaskFilter.blur(
              BlurStyle.normal,
              (w * 0.08).clamp(1.0, 6.0),
            ),
        );
        drawStrokeOrDot(
          Paint()
            ..color = base.withValues(alpha: (a * 0.92).clamp(0.12, 1.0))
            ..strokeWidth = w * 0.92,
        );
    }
  }

  static Path _buildSmoothPath(List<Offset> points) {
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    if (points.length == 2) {
      path.lineTo(points.last.dx, points.last.dy);
    } else {
      for (var i = 0; i < points.length - 1; i++) {
        final p0 = points[i];
        final p1 = points[i + 1];
        path.quadraticBezierTo(
          p0.dx,
          p0.dy,
          (p0.dx + p1.dx) * 0.5,
          (p0.dy + p1.dy) * 0.5,
        );
      }
      path.lineTo(points.last.dx, points.last.dy);
    }
    return path;
  }

  void _paintProjectedBrushRun(
    Canvas canvas,
    _Projected3DBrushRun run,
    Color paperBg,
  ) {
    final pts = run.points;
    if (pts.isEmpty) return;

    if (run.paintModeName != null) {
      _paint3DPaintBrushRun(canvas, run);
      return;
    }

    final effectiveColor = run.color.withValues(alpha: run.alpha);
    final isSingleDot =
        pts.length == 1 || pts.every((p) => (p - pts.first).distance < 0.5);

    if (isSingleDot) {
      if (run.engineConfig != null) {
        final drawingStroke = DrawingStroke(
          id: run.strokeId,
          brush: run.studioBrush ?? StudioBrushCategory.gPen,
          color: run.color,
          size: run.width,
          opacity: run.alpha,
          points: [
            DrawingStrokePoint(
              x: pts.first.dx,
              y: pts.first.dy,
              pressure: run.pressures.first.clamp(0.1, 1.0),
              timestamp: 0,
            ),
          ],
        );
        UnifiedBrushEngine.paintStroke(
          canvas,
          drawingStroke,
          run.engineConfig!,
          paperColor: paperBg,
          layerOpacity: 1.0,
        );
      } else if (run.studioBrush != null) {
        KritaBrushEngine.paintDot(
          canvas,
          center: pts.first,
          brush: run.studioBrush!,
          color: effectiveColor,
          size: run.width,
        );
      }
      return;
    }

    final path = _buildSmoothPath(pts);

    if (scene.postFx == Feather3DPostFx.glow ||
        run.style == Feather3DBrushStyle.neonGlow ||
        run.material == Feather3DMaterialKind.emissiveGlow) {
      canvas.drawPath(
        path,
        Paint()
          ..isAntiAlias = true
          ..style = PaintingStyle.stroke
          ..color = effectiveColor.withValues(alpha: effectiveColor.a * 0.36)
          ..strokeWidth = run.width * 2.1
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5.5),
      );
    }

    if (scene.postFx == Feather3DPostFx.toonOutline ||
        run.style == Feather3DBrushStyle.toonInk ||
        run.material == Feather3DMaterialKind.toonCel) {
      canvas.drawPath(
        path,
        Paint()
          ..isAntiAlias = true
          ..style = PaintingStyle.stroke
          ..color = const Color(
            0xFF0B1222,
          ).withValues(alpha: effectiveColor.a * 0.85)
          ..strokeWidth = run.width + 2.4
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }

    if (run.engineConfig != null) {
      final strokePts = <DrawingStrokePoint>[];
      for (var i = 0; i < pts.length; i++) {
        final p = pts[i];
        final prev = i > 0 ? pts[i - 1] : p;
        final next = i + 1 < pts.length ? pts[i + 1] : p;
        final dir = next - prev;
        final azimuth = dir.distanceSquared > 1e-4
            ? math.atan2(dir.dy, dir.dx)
            : 0.0;
        strokePts.add(
          DrawingStrokePoint(
            x: p.dx,
            y: p.dy,
            pressure: run.pressures[i].clamp(0.08, 1.0),
            tilt: 0.25,
            azimuth: azimuth,
            timestamp: i * 16,
          ),
        );
      }
      final drawingStroke = DrawingStroke(
        id: run.strokeId,
        brush: run.studioBrush ?? StudioBrushCategory.gPen,
        color: run.color,
        size: run.width,
        opacity: run.alpha,
        points: strokePts,
      );
      final isolateBlend =
          run.engineConfig!.engine == BrushEngineKind.p5brush &&
          run.engineConfig!.p5.tipType == P5TipType.marker &&
          run.engineConfig!.p5.blend;
      if (isolateBlend) {
        final bounds = DrawingStroke.boundsOf(pts).inflate(run.width * 2.5);
        canvas.saveLayer(bounds, Paint());
      }
      UnifiedBrushEngine.paintStroke(
        canvas,
        drawingStroke,
        run.engineConfig!,
        paperColor: paperBg,
        layerOpacity: 1.0,
      );
      if (isolateBlend) {
        canvas.restore();
      }
      return;
    }

    if (run.style == Feather3DBrushStyle.dotted) {
      for (final pt in pts) {
        KritaBrushEngine.paintDot(
          canvas,
          center: pt,
          brush: run.studioBrush!,
          color: effectiveColor,
          size: run.width * 0.9,
        );
      }
      return;
    }

    KritaBrushEngine.paintPath(
      canvas,
      path,
      brush: run.studioBrush!,
      color: effectiveColor,
      strokeWidth: run.width,
    );

    final glossyMaterial =
        run.material == Feather3DMaterialKind.smoothPlastic ||
        run.material == Feather3DMaterialKind.metallic;
    if ((glossyMaterial ||
            (run.style == Feather3DBrushStyle.smoothTube &&
                _glossyTubeBrushes.contains(run.studioBrush))) &&
        scene.lightingEnabled &&
        run.width >= 4.0) {
      final offset = Offset(-run.width * 0.12, -run.width * 0.12);
      canvas.drawPath(
        path.shift(offset),
        Paint()
          ..isAntiAlias = true
          ..style = PaintingStyle.stroke
          ..color = Colors.white.withValues(
            alpha: effectiveColor.a * (glossyMaterial ? 0.36 : 0.22),
          )
          ..strokeWidth = (run.width * 0.26).clamp(0.8, 10.0)
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }
  }

  void _paintLegacySegment(Canvas canvas, _Projected3DSegment seg) {
    if (scene.postFx == Feather3DPostFx.glow ||
        seg.style == Feather3DBrushStyle.neonGlow ||
        seg.material == Feather3DMaterialKind.emissiveGlow) {
      canvas.drawLine(
        seg.a,
        seg.b,
        Paint()
          ..color = seg.color.withValues(alpha: seg.color.a * 0.32)
          ..strokeWidth = seg.width * 2.1
          ..strokeCap = StrokeCap.round
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5.0),
      );
    }

    if (scene.postFx == Feather3DPostFx.toonOutline ||
        seg.style == Feather3DBrushStyle.toonInk ||
        seg.material == Feather3DMaterialKind.toonCel) {
      canvas.drawLine(
        seg.a,
        seg.b,
        Paint()
          ..color = const Color(
            0xFF0B1222,
          ).withValues(alpha: seg.color.a * 0.85)
          ..strokeWidth = seg.width + 2.4
          ..strokeCap = StrokeCap.round,
      );
    }

    if (seg.isDot) {
      canvas.drawCircle(seg.a, seg.width * 0.5, Paint()..color = seg.color);
      return;
    }

    final strokeCap =
        seg.style == Feather3DBrushStyle.flatRibbon ||
            seg.style == Feather3DBrushStyle.calligraphy
        ? StrokeCap.square
        : StrokeCap.round;

    canvas.drawLine(
      seg.a,
      seg.b,
      Paint()
        ..color = seg.color
        ..strokeWidth = seg.width
        ..strokeCap = strokeCap,
    );

    if (seg.style == Feather3DBrushStyle.smoothTube &&
        scene.lightingEnabled &&
        seg.width >= 3.5) {
      canvas.drawLine(
        seg.a - Offset(seg.width * 0.12, seg.width * 0.12),
        seg.b - Offset(seg.width * 0.12, seg.width * 0.12),
        Paint()
          ..color = Colors.white.withValues(alpha: seg.color.a * 0.24)
          ..strokeWidth = (seg.width * 0.28).clamp(0.8, 12.0)
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  void _paintSelectionOverlay(
    Canvas canvas,
    Size size,
    Feather3DCameraState cam,
    List<Feather3DStroke> strokes,
    List<Feather3DMeshSurface> meshes,
  ) {
    var minX = double.infinity;
    var minY = double.infinity;
    var maxX = double.negativeInfinity;
    var maxY = double.negativeInfinity;
    var anyPoint = false;

    void includePt(Offset p) {
      if (p.dx < minX) minX = p.dx;
      if (p.dy < minY) minY = p.dy;
      if (p.dx > maxX) maxX = p.dx;
      if (p.dy > maxY) maxY = p.dy;
      anyPoint = true;
    }

    final haloPaint = Paint()
      ..isAntiAlias = true
      ..style = PaintingStyle.stroke
      ..color = accentColor.withValues(alpha: 0.55)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    for (final stroke in strokes) {
      if (!selectedStrokeIds.contains(stroke.id)) continue;
      final projected = <Offset>[];
      var avgScale = 0.0;
      for (final pt in stroke.points) {
        final proj = cam.project(pt.position, size);
        if (proj == null) continue;
        projected.add(proj.screen);
        avgScale += proj.scale;
        includePt(proj.screen);
      }
      if (projected.isEmpty) continue;
      final screenW = (stroke.baseWidth * (avgScale / projected.length)).clamp(
        2.0,
        96.0,
      );
      if (projected.length == 1) {
        canvas.drawCircle(
          projected.first,
          screenW * 0.6 + 4.0,
          haloPaint..strokeWidth = 2.0,
        );
      } else {
        final path = _buildSmoothPath(projected);
        canvas.drawPath(
          path,
          Paint()
            ..isAntiAlias = true
            ..style = PaintingStyle.stroke
            ..color = accentColor.withValues(alpha: 0.22)
            ..strokeWidth = screenW + 8.0
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round,
        );
        canvas.drawPath(path, haloPaint..strokeWidth = 1.6);
      }
    }

    for (final mesh in meshes) {
      if (!selectedMeshIds.contains(mesh.id)) continue;
      for (final v in mesh.vertices) {
        final proj = cam.project(v, size);
        if (proj != null) includePt(proj.screen);
      }
    }

    if (!anyPoint) return;
    final bounds = Rect.fromLTRB(minX, minY, maxX, maxY).inflate(10.0);
    canvas.drawRect(
      bounds,
      Paint()
        ..color = accentColor.withValues(alpha: 0.05)
        ..style = PaintingStyle.fill,
    );
    canvas.drawRect(
      bounds,
      Paint()
        ..color = accentColor.withValues(alpha: 0.85)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3,
    );

    final handleFill = Paint()..color = Colors.white;
    final handleStroke = Paint()
      ..color = accentColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    for (final corner in [
      bounds.topLeft,
      bounds.topRight,
      bounds.bottomRight,
      bounds.bottomLeft,
    ]) {
      final r = Rect.fromCenter(center: corner, width: 7, height: 7);
      canvas.drawRect(r, handleFill);
      canvas.drawRect(r, handleStroke);
    }
  }

  void _paintTransformGizmo(
    Canvas canvas,
    Size size,
    Feather3DCameraState cam,
    Vec3 origin3d,
  ) {
    final handles = projectGizmoHandles(origin3d, cam, size);
    if (handles.isEmpty) return;

    const specs = [
      (Feather3DGizmoAxis.x, Vec3.unitX, Color(0xFFEF4444), 'X'),
      (Feather3DGizmoAxis.y, Vec3.unitY, Color(0xFF22C55E), 'Y'),
      (Feather3DGizmoAxis.z, Vec3.unitZ, Color(0xFF3B82F6), 'Z'),
    ];
    final ringRadius = (cam.distance * 0.12).clamp(0.38, 1.8);

    for (final (axis, normal, color, label) in specs) {
      final h = handles[axis];
      if (h == null) continue;
      final isActive = activeGizmoAxis == axis;
      final strokeW = isActive ? 3.2 : 2.2;

      if (gizmoMode == Feather3DGizmoMode.rotate) {
        _drawCircle3D(
          canvas,
          size,
          cam,
          origin3d,
          ringRadius,
          normal,
          Paint()
            ..color = color.withValues(alpha: isActive ? 0.95 : 0.65)
            ..style = PaintingStyle.stroke
            ..strokeWidth = strokeW,
        );
      } else {
        canvas.drawLine(
          h.origin,
          h.tip,
          Paint()
            ..color = color
            ..strokeWidth = strokeW
            ..strokeCap = StrokeCap.round,
        );
      }

      if (gizmoMode == Feather3DGizmoMode.scale) {
        final rect = Rect.fromCenter(
          center: h.tip,
          width: isActive ? 14 : 11,
          height: isActive ? 14 : 11,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(2.5)),
          Paint()..color = color,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(2.5)),
          Paint()
            ..color = Colors.white
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.4,
        );
      } else {
        canvas.drawCircle(h.tip, isActive ? 7.5 : 6.0, Paint()..color = color);
        canvas.drawCircle(
          h.tip,
          isActive ? 7.5 : 6.0,
          Paint()
            ..color = Colors.white
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.4,
        );
      }
      final tp = TextPainter(
        text: TextSpan(
          text: label,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 8.5,
            fontWeight: FontWeight.w800,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, h.tip - Offset(tp.width / 2, tp.height / 2));
    }

    final origin = handles.values.first.origin;
    canvas.drawCircle(origin, 4.5, Paint()..color = Colors.white);
    canvas.drawCircle(
      origin,
      4.5,
      Paint()
        ..color = accentColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );
  }

  void _paintOnionSkin3D(Canvas canvas, Size size, Feather3DCameraState cam) {
    void paintGhost(Set<String> layerIds, Color tint) {
      if (layerIds.isEmpty) return;
      final strokePaint = Paint()
        ..color = tint.withValues(alpha: 0.28)
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 2.4;
      for (final s in scene.strokes) {
        if (!layerIds.contains(s.layerId) || s.points.length < 2) continue;
        final path = Path();
        var started = false;
        for (final p in s.points) {
          final proj = cam.project(p.position, size);
          if (proj == null) continue;
          if (!started) {
            path.moveTo(proj.screen.dx, proj.screen.dy);
            started = true;
          } else {
            path.lineTo(proj.screen.dx, proj.screen.dy);
          }
        }
        if (started) canvas.drawPath(path, strokePaint);
      }
      final meshPaint = Paint()
        ..color = tint.withValues(alpha: 0.16)
        ..style = PaintingStyle.fill;
      for (final m in scene.meshes) {
        if (!layerIds.contains(m.layerId)) continue;
        for (var i = 0; i + 2 < m.indices.length; i += 3) {
          final pa = cam.project(m.vertices[m.indices[i]], size);
          final pb = cam.project(m.vertices[m.indices[i + 1]], size);
          final pc = cam.project(m.vertices[m.indices[i + 2]], size);
          if (pa == null || pb == null || pc == null) continue;
          canvas.drawPath(
            Path()..addPolygon([pa.screen, pb.screen, pc.screen], true),
            meshPaint,
          );
        }
      }
    }

    paintGhost(onionPrevLayerIds, const Color(0xFFEF4444));
    paintGhost(onionNextLayerIds, const Color(0xFF06B6D4));
  }

  void _paintStrokePatternStamps(
    Canvas canvas,
    Size size,
    Feather3DCameraState cam,
    List<Feather3DStroke> strokes,
  ) {
    for (final stroke in strokes) {
      if (stroke.patternStamp == Feather3DPatternStamp.none ||
          stroke.points.length < 2) {
        continue;
      }
      final step = math.max(1, (stroke.points.length / 18).round());
      for (var i = 0; i < stroke.points.length; i += step) {
        final pt = stroke.points[i];
        final proj = cam.project(pt.position, size);
        if (proj == null) continue;
        final col = (pt.color ?? stroke.color).withValues(
          alpha: stroke.opacity,
        );
        final sz = (stroke.baseWidth * proj.scale * 0.95).clamp(4.0, 26.0);
        final pos = proj.screen;

        switch (stroke.patternStamp) {
          case Feather3DPatternStamp.none:
            break;
          case Feather3DPatternStamp.leaf:
            final p = Path()
              ..moveTo(pos.dx, pos.dy - sz)
              ..quadraticBezierTo(
                pos.dx + sz * 0.85,
                pos.dy,
                pos.dx,
                pos.dy + sz,
              )
              ..quadraticBezierTo(
                pos.dx - sz * 0.85,
                pos.dy,
                pos.dx,
                pos.dy - sz,
              );
            canvas.drawPath(p, Paint()..color = col);
          case Feather3DPatternStamp.chain:
            canvas.drawOval(
              Rect.fromCenter(center: pos, width: sz * 1.4, height: sz * 0.85),
              Paint()
                ..color = col
                ..style = PaintingStyle.stroke
                ..strokeWidth = (sz * 0.22).clamp(1.2, 4.0),
            );
          case Feather3DPatternStamp.stitch:
            canvas.drawLine(
              pos + Offset(-sz * 0.7, -sz * 0.35),
              pos + Offset(sz * 0.7, sz * 0.35),
              Paint()
                ..color = col
                ..strokeWidth = (sz * 0.22).clamp(1.2, 3.6)
                ..strokeCap = StrokeCap.round,
            );
          case Feather3DPatternStamp.sparkle:
            final sp = Path()
              ..moveTo(pos.dx, pos.dy - sz)
              ..lineTo(pos.dx + sz * 0.28, pos.dy - sz * 0.28)
              ..lineTo(pos.dx + sz, pos.dy)
              ..lineTo(pos.dx + sz * 0.28, pos.dy + sz * 0.28)
              ..lineTo(pos.dx, pos.dy + sz)
              ..lineTo(pos.dx - sz * 0.28, pos.dy + sz * 0.28)
              ..lineTo(pos.dx - sz, pos.dy)
              ..lineTo(pos.dx - sz * 0.28, pos.dy - sz * 0.28)
              ..close();
            canvas.drawPath(sp, Paint()..color = col);
          case Feather3DPatternStamp.grass:
            final gp = Paint()
              ..color = col
              ..strokeWidth = (sz * 0.18).clamp(1.0, 3.0)
              ..strokeCap = StrokeCap.round;
            canvas.drawLine(pos, pos + Offset(-sz * 0.45, -sz), gp);
            canvas.drawLine(pos, pos + Offset(0, -sz * 1.25), gp);
            canvas.drawLine(pos, pos + Offset(sz * 0.45, -sz * 0.95), gp);
        }
      }
    }
  }

  void _paintDecals3D(Canvas canvas, Size size, Feather3DCameraState cam) {
    for (final decal in scene.decals) {
      if (visibleLayerIds != null &&
          !visibleLayerIds!.contains(decal.layerId)) {
        continue;
      }
      final n = decal.normal.normalized();
      final ref = n.y.abs() < 0.9 ? Vec3.unitY : Vec3.unitX;
      final u = n.cross(ref).normalized();
      final v = n.cross(u).normalized();
      final half = decal.size * 0.5;
      final corners = [
        decal.position - u * half + v * half,
        decal.position + u * half + v * half,
        decal.position + u * half - v * half,
        decal.position - u * half - v * half,
      ];
      final proj = <Offset>[];
      for (final c in corners) {
        final p = cam.project(c, size);
        if (p == null) break;
        proj.add(p.screen);
      }
      if (proj.length != 4) continue;
      final poly = Path()..addPolygon(proj, true);
      final img = referenceImages[decal.id];
      if (img != null) {
        canvas.save();
        canvas.clipPath(poly);
        paintImage(
          canvas: canvas,
          rect: poly.getBounds(),
          image: img,
          fit: BoxFit.cover,
          opacity: decal.opacity,
          filterQuality: FilterQuality.medium,
        );
        canvas.restore();
      } else {
        canvas.drawPath(
          poly,
          Paint()..color = accentColor.withValues(alpha: decal.opacity * 0.25),
        );
      }
    }
  }

  void _paintTextAnnotations3D(
    Canvas canvas,
    Size size,
    Feather3DCameraState cam,
  ) {
    for (final ann in scene.textAnnotations) {
      if (visibleLayerIds != null && !visibleLayerIds!.contains(ann.layerId)) {
        continue;
      }
      if (ann.text.trim().isEmpty) continue;
      final proj = cam.project(ann.position, size);
      if (proj == null) continue;
      final depthScale = (proj.scale / 520.0).clamp(0.55, 1.85);
      final tp = TextPainter(
        text: TextSpan(
          text: ann.text,
          style: TextStyle(
            color: ann.color,
            fontSize: (ann.fontSize * depthScale).clamp(10.0, 48.0),
            fontWeight: FontWeight.w700,
          ),
        ),
        textAlign: TextAlign.center,
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: 220);

      final padX = ann.isSpeechBalloon ? 14.0 : 6.0;
      final padY = ann.isSpeechBalloon ? 9.0 : 4.0;
      final box = Rect.fromCenter(
        center: proj.screen,
        width: tp.width + padX * 2,
        height: tp.height + padY * 2,
      );

      if (ann.isSpeechBalloon) {
        final tailTip = proj.screen + ann.tailOffset * depthScale;
        final bubble = RRect.fromRectAndRadius(
          box,
          Radius.circular(box.height * 0.42),
        );
        final tail = Path()
          ..moveTo(box.center.dx - 7, box.bottom - 2)
          ..lineTo(tailTip.dx, tailTip.dy)
          ..lineTo(box.center.dx + 7, box.bottom - 2)
          ..close();
        canvas.drawPath(tail, Paint()..color = ann.backgroundColor);
        canvas.drawRRect(bubble, Paint()..color = ann.backgroundColor);
        final border = Paint()
          ..color = ann.color.withValues(alpha: 0.85)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6;
        canvas.drawRRect(bubble, border);
        canvas.drawPath(tail, border);
      } else {
        final rrect = RRect.fromRectAndRadius(box, const Radius.circular(6));
        canvas.drawRRect(
          rrect,
          Paint()..color = ann.backgroundColor.withValues(alpha: 0.72),
        );
      }
      tp.paint(
        canvas,
        Offset(proj.screen.dx - tp.width / 2, proj.screen.dy - tp.height / 2),
      );
    }
  }

  void _paintMarqueeBox(Canvas canvas, Rect rect) {
    canvas.drawRect(
      rect,
      Paint()
        ..color = accentColor.withValues(alpha: 0.12)
        ..style = PaintingStyle.fill,
    );
    canvas.drawRect(
      rect,
      Paint()
        ..color = accentColor.withValues(alpha: 0.85)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
  }

  void _paintPivotReticle(Canvas canvas, Size size, Feather3DCameraState cam) {
    final p = cam.project(cam.target, size);
    if (p == null) return;
    final paint = Paint()
      ..color = mutedColor.withValues(alpha: 0.42)
      ..strokeWidth = 1.0;
    canvas.drawLine(
      p.screen + const Offset(-5, 0),
      p.screen + const Offset(5, 0),
      paint,
    );
    canvas.drawLine(
      p.screen + const Offset(0, -5),
      p.screen + const Offset(0, 5),
      paint,
    );
  }

  void _drawLine3D(
    Canvas canvas,
    Size size,
    Feather3DCameraState cam,
    Vec3 a,
    Vec3 b,
    Paint paint,
  ) {
    final pa = cam.project(a, size);
    final pb = cam.project(b, size);
    if (pa == null || pb == null) return;
    canvas.drawLine(pa.screen, pb.screen, paint);
  }

  void _drawQuad3D(
    Canvas canvas,
    Size size,
    Feather3DCameraState cam,
    List<Vec3> corners,
    Paint fill,
    Paint border,
  ) {
    final projected = <Offset>[];
    for (final c in corners) {
      final p = cam.project(c, size);
      if (p == null) return;
      projected.add(p.screen);
    }
    final path = Path()..addPolygon(projected, true);
    canvas.drawPath(path, fill);
    canvas.drawPath(path, border);
  }

  void _drawCircle3D(
    Canvas canvas,
    Size size,
    Feather3DCameraState cam,
    Vec3 center,
    double radius,
    Vec3 normal,
    Paint paint,
  ) {
    final n = normal.normalized();
    final ref = n.y.abs() < 0.9 ? Vec3.unitY : Vec3.unitX;
    final u = n.cross(ref).normalized();
    final v = n.cross(u).normalized();
    const steps = 36;
    Offset? prev;
    for (var i = 0; i <= steps; i++) {
      final angle = (i / steps) * math.pi * 2;
      final world =
          center +
          u * (math.cos(angle) * radius) +
          v * (math.sin(angle) * radius);
      final proj = cam.project(world, size);
      if (proj != null && prev != null) {
        canvas.drawLine(prev, proj.screen, paint);
      }
      prev = proj?.screen;
    }
  }

  @override
  bool shouldRepaint(covariant Feather3DScenePainter oldDelegate) =>
      oldDelegate.scene != scene ||
      oldDelegate.liveStrokes != liveStrokes ||
      oldDelegate.selectedStrokeIds != selectedStrokeIds ||
      oldDelegate.selectedMeshIds != selectedMeshIds ||
      oldDelegate.marqueeRect != marqueeRect ||
      oldDelegate.hoverPoint3d != hoverPoint3d ||
      oldDelegate.gizmoOrigin3d != gizmoOrigin3d ||
      oldDelegate.activeGizmoAxis != activeGizmoAxis ||
      oldDelegate.gizmoMode != gizmoMode ||
      oldDelegate.paintCursorScreen != paintCursorScreen ||
      oldDelegate.paintRadiusPx != paintRadiusPx ||
      oldDelegate.paintCursorColor != paintCursorColor ||
      oldDelegate.gradientStartScreen != gradientStartScreen ||
      oldDelegate.gradientEndScreen != gradientEndScreen ||
      oldDelegate.liveLassoScreenPoints != liveLassoScreenPoints ||
      oldDelegate.onionPrevLayerIds != onionPrevLayerIds ||
      oldDelegate.onionNextLayerIds != onionNextLayerIds ||
      oldDelegate.referenceImages != referenceImages ||
      oldDelegate.isDark != isDark ||
      oldDelegate.accentColor != accentColor ||
      oldDelegate.visibleLayerIds != visibleLayerIds;
}

sealed class _Projected3DDrawItem {
  double get depth;
}

class _Projected3DTriangle extends _Projected3DDrawItem {
  final Offset a;
  final Offset b;
  final Offset c;
  @override
  final double depth;
  final Color color;
  final Feather3DMaterialKind material;

  _Projected3DTriangle({
    required this.a,
    required this.b,
    required this.c,
    required this.depth,
    required this.color,
    required this.material,
  });
}

class _Projected3DFlatRibbon extends _Projected3DDrawItem {
  final List<Offset> polygon;
  final List<Offset> centerLine;
  @override
  final double depth;
  final Color color;
  final double alpha;
  final double edgeDot;
  final double screenWidthHint;
  final String? paintModeName;
  final String? paintBlendModeName;
  final Feather3DMaterialKind material;
  final Feather3DBrushStyle style;

  _Projected3DFlatRibbon({
    required this.polygon,
    required this.centerLine,
    required this.depth,
    required this.color,
    required this.alpha,
    required this.edgeDot,
    required this.screenWidthHint,
    this.paintModeName,
    this.paintBlendModeName,
    required this.material,
    required this.style,
  });
}

class _Projected3DBrushRun extends _Projected3DDrawItem {
  final String strokeId;
  final List<Offset> points;
  final List<double> pressures;
  @override
  final double depth;
  final double width;
  final Color color;
  final double alpha;
  final Feather3DBrushStyle style;
  final Feather3DMaterialKind material;
  final StudioBrushCategory? studioBrush;
  final BrushStudioConfig? engineConfig;
  final String? paintModeName;
  final String? paintBlendModeName;

  _Projected3DBrushRun({
    required this.strokeId,
    required this.points,
    required this.pressures,
    required this.depth,
    required this.width,
    required this.color,
    required this.alpha,
    required this.style,
    required this.material,
    this.studioBrush,
    this.engineConfig,
    this.paintModeName,
    this.paintBlendModeName,
  });
}

class _Projected3DSegment extends _Projected3DDrawItem {
  final Offset a;
  final Offset b;
  @override
  final double depth;
  final double width;
  final Color color;
  final Feather3DBrushStyle style;
  final Feather3DMaterialKind material;
  final bool isDot;

  _Projected3DSegment({
    required this.a,
    required this.b,
    required this.depth,
    required this.width,
    required this.color,
    required this.style,
    required this.material,
    required this.isDot,
  });
}
