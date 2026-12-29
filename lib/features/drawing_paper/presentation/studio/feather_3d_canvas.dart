import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:uuid/uuid.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/features/drawing_paper/domain/models/brush_engine_config.dart';
import 'package:varian/features/drawing_paper/domain/models/feather_3d_scene.dart';
import 'package:varian/features/drawing_paper/domain/models/krita_brush_catalog.dart';
import 'package:varian/features/drawing_paper/domain/services/brush_engines/unified_brush_engine.dart';
import 'package:varian/features/drawing_paper/domain/services/feather_3d_exporter.dart';
import 'package:varian/features/drawing_paper/domain/services/krita_brush_engine.dart';
import 'package:varian/features/drawing_paper/state/drawing_paper_provider.dart';
import 'package:varian/features/export/data/export_file_saver.dart';

/// Shared 3D scene renderer used both inside the live Feather-style 3D Drawing
/// Studio and inside the Paper Studio card on the infinite Canvas Studio.
class Feather3DScenePainter extends CustomPainter {
  final Feather3DSceneData scene;
  final Set<String>? visibleLayerIds;
  final Map<String, double>? layerOpacities;
  final List<Feather3DStroke> liveStrokes;
  final Set<String> selectedStrokeIds;
  final Rect? marqueeRect;
  final Vec3? hoverPoint3d;
  final bool isDark;
  final Color accentColor;
  final Color textColor;
  final Color mutedColor;
  final bool compactCardPreview;

  const Feather3DScenePainter({
    required this.scene,
    this.visibleLayerIds,
    this.layerOpacities,
    this.liveStrokes = const [],
    this.selectedStrokeIds = const {},
    this.marqueeRect,
    this.hoverPoint3d,
    required this.isDark,
    required this.accentColor,
    required this.textColor,
    required this.mutedColor,
    this.compactCardPreview = false,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    // 1. Atmospheric studio backdrop
    final bgTop = isDark ? const Color(0xFF0E162B) : const Color(0xFFF3F6FC);
    final bgBottom = isDark ? const Color(0xFF15203C) : const Color(0xFFE7EEF9);
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [bgTop, bgBottom],
        ).createShader(Offset.zero & size),
    );

    final cam = scene.camera;

    // 2. Perspective 3D floor grid (XZ plane at y = 0)
    if (scene.showFloorGrid) {
      _paintFloorGrid(canvas, size, cam);
    }

    // 3. Mirror symmetry plane indicator
    if (!compactCardPreview && (scene.mirrorX || scene.mirrorZ)) {
      _paintMirrorPlanes(canvas, size, cam);
    }

    // 4. Active 3D drawing guide (plane or sphere/cylinder/box/cone wireframe)
    if (scene.showGuideWireframe && !compactCardPreview) {
      _paintActiveGuide(canvas, size, cam);
    }

    // Collect visible strokes + live drawing strokes
    final renderStrokes = <Feather3DStroke>[
      for (final stroke in scene.strokes)
        if (visibleLayerIds == null ||
            visibleLayerIds!.contains(stroke.layerId))
          stroke,
      ...liveStrokes,
    ];

    // 5. Floor drop shadow projection onto y = 0 (Feather "Lighting" drop shadow)
    if (scene.floorShadowEnabled && renderStrokes.isNotEmpty) {
      _paintFloorShadows(canvas, size, cam, renderStrokes);
    }

    // 6. Depth-sorted 3D stroke segments with directional key-light shading
    _paintStrokes3D(canvas, size, cam, renderStrokes);

    // 6b. 3D stroke selection highlight & bounding box + marquee box
    if (!compactCardPreview && selectedStrokeIds.isNotEmpty) {
      _paintSelectionOverlay(canvas, size, cam, renderStrokes);
    }
    if (!compactCardPreview && marqueeRect != null && !marqueeRect!.isEmpty) {
      _paintMarqueeBox(canvas, marqueeRect!);
    }

    // 7. Hover 3D cursor dot on active guide surface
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

    // 8. Subtle 3D orbit pivot reticle & axis compass
    if (!compactCardPreview) {
      _paintPivotReticle(canvas, size, cam);
      _paintAxisGizmo(canvas, size, cam);
    }
  }

  void _paintFloorGrid(Canvas canvas, Size size, Feather3DCameraState cam) {
    const halfExtent = 6;
    final minorColor = (isDark ? Colors.white : const Color(0xFF0F172A))
        .withValues(alpha: isDark ? 0.08 : 0.09);
    final majorColor = (isDark ? Colors.white : const Color(0xFF0F172A))
        .withValues(alpha: isDark ? 0.16 : 0.16);
    final minorPaint = Paint()
      ..color = minorColor
      ..strokeWidth = 0.9;
    final majorPaint = Paint()
      ..color = majorColor
      ..strokeWidth = 1.1;

    for (var i = -halfExtent; i <= halfExtent; i++) {
      final isAxis = i == 0;
      final isMajor = i % 2 == 0;
      // Line parallel to Z
      _drawLine3D(
        canvas,
        size,
        cam,
        Vec3(i.toDouble(), 0, -halfExtent.toDouble()),
        Vec3(i.toDouble(), 0, halfExtent.toDouble()),
        isAxis
            ? (Paint()
                ..color = const Color(0xFF3B82F6).withValues(alpha: 0.45)
                ..strokeWidth = 1.4)
            : (isMajor ? majorPaint : minorPaint),
      );
      // Line parallel to X
      _drawLine3D(
        canvas,
        size,
        cam,
        Vec3(-halfExtent.toDouble(), 0, i.toDouble()),
        Vec3(halfExtent.toDouble(), 0, i.toDouble()),
        isAxis
            ? (Paint()
                ..color = const Color(0xFFEF4444).withValues(alpha: 0.45)
                ..strokeWidth = 1.4)
            : (isMajor ? majorPaint : minorPaint),
      );
    }
  }

  void _paintMirrorPlanes(Canvas canvas, Size size, Feather3DCameraState cam) {
    final paint = Paint()
      ..color = accentColor.withValues(alpha: 0.12)
      ..style = PaintingStyle.fill;
    final edgePaint = Paint()
      ..color = accentColor.withValues(alpha: 0.48)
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
        paint,
        edgePaint,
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
        paint,
        edgePaint,
      );
    }
  }

  void _paintActiveGuide(Canvas canvas, Size size, Feather3DCameraState cam) {
    final fillPaint = Paint()
      ..color = accentColor.withValues(alpha: isDark ? 0.08 : 0.07)
      ..style = PaintingStyle.fill;
    final wirePaint = Paint()
      ..color = accentColor.withValues(alpha: isDark ? 0.42 : 0.48)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    final r = scene.guideRadius;
    final off = scene.guideOffset;

    switch (scene.activeGuide) {
      case Feather3DGuideKind.cameraPlane:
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
            ..color = accentColor.withValues(alpha: 0.22)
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
            Vec3(-2.4, 0, off),
            Vec3(2.4, 0, off),
            Vec3(2.4, 3.0, off),
            Vec3(-2.4, 3.0, off),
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
            Vec3(off, 0, -2.4),
            Vec3(off, 0, 2.4),
            Vec3(off, 3.0, 2.4),
            Vec3(off, 3.0, -2.4),
          ],
          fillPaint,
          wirePaint,
        );
      case Feather3DGuideKind.sphere:
        final center = Vec3(0, r, 0);
        // Latitude rings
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
        // Meridian rings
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
    }
  }

  void _paintFloorShadows(
    Canvas canvas,
    Size size,
    Feather3DCameraState cam,
    List<Feather3DStroke> strokes,
  ) {
    final shadowBase = (isDark ? Colors.black : const Color(0xFF0F172A))
        .withValues(alpha: isDark ? 0.28 : 0.12);
    for (final stroke in strokes) {
      if (stroke.points.length < 2) continue;
      for (var i = 0; i < stroke.points.length - 1; i++) {
        final a = stroke.points[i].position;
        final b = stroke.points[i + 1].position;
        // Directional soft sun offset onto y = 0.
        final sa = Vec3(a.x + a.y * 0.22, 0.002, a.z + a.y * 0.18);
        final sb = Vec3(b.x + b.y * 0.22, 0.002, b.z + b.y * 0.18);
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
            ..color = shadowBase
            ..strokeWidth = w
            ..strokeCap = StrokeCap.round,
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
    bool preserveVividColor = false,
  }) {
    var segColor = baseColor;
    if (scene.lightingEnabled && !preserveVividColor) {
      final n = avgNormal.normalized();
      final ndl = n.lengthSquared > 0.1
          ? (n.dot(lightDir) * 0.5 + 0.5).clamp(0.0, 1.0)
          : 0.72;
      if (ndl > 0.6) {
        segColor = Color.lerp(segColor, Colors.white, (ndl - 0.6) * 0.24)!;
      } else {
        segColor = Color.lerp(
          segColor,
          const Color(0xFF08124F),
          (0.6 - ndl) * 0.28,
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

  void _paintStrokes3D(
    Canvas canvas,
    Size size,
    Feather3DCameraState cam,
    List<Feather3DStroke> strokes,
  ) {
    final lightDir = const Vec3(0.45, 0.78, 0.42).normalized();
    final fogColor = isDark ? const Color(0xFF15203C) : const Color(0xFFE7EEF9);
    final items = <_Projected3DDrawItem>[];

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

      // Authentic per-brush ink rendering using Drawing Studio's Krita 5 and
      // Unified (libmypaint / Hokusai / Saier / CapyCanvas / p5.brush) engines.
      if (studioBrush != null || engineConfig != null) {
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

      // Fallback for legacy 3D strokes without studio brush metadata.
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
        final segColor = _shadeColor3D(
          baseColor: stroke.color,
          avgNormal: p0.normal + p1.normal,
          avgDepth: avgDepth,
          cam: cam,
          lightDir: lightDir,
          fogColor: fogColor,
        );

        items.add(
          _Projected3DSegment(
            a: pr0.screen,
            b: pr1.screen,
            depth: avgDepth,
            width: screenW,
            color: segColor.withValues(alpha: totalAlpha),
            style: stroke.brushStyle,
            isDot: stroke.brushStyle == Feather3DBrushStyle.dotted,
          ),
        );
      }
    }

    // Painter's algorithm: far -> near
    items.sort((x, y) => y.depth.compareTo(x.depth));

    for (final item in items) {
      if (item is _Projected3DBrushRun) {
        _paintProjectedBrushRun(canvas, item, fogColor);
      } else if (item is _Projected3DSegment) {
        _paintLegacySegment(canvas, item);
      }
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
      for (final (proj, src) in current) {
        depthSum += proj.depth;
        scaleSum += proj.scale;
        pressureSum += src.pressure;
        nx += src.normal.x;
        ny += src.normal.y;
        nz += src.normal.z;
      }
      final n = current.length;
      final avgDepth = depthSum / n;
      final avgScale = scaleSum / n;
      final avgPressure = pressureSum / n;
      final screenW = (stroke.baseWidth * avgPressure * avgScale).clamp(
        1.2,
        110.0,
      );
      final shaded = _shadeColor3D(
        baseColor: stroke.color,
        avgNormal: Vec3(nx, ny, nz),
        avgDepth: avgDepth,
        cam: cam,
        lightDir: lightDir,
        fogColor: fogColor,
        preserveVividColor: preserveVivid,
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
          studioBrush: studioBrush,
          engineConfig: engineConfig,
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
      current.add(entry);
      if (d < minRunDepth) minRunDepth = d;
      if (d > maxRunDepth) maxRunDepth = d;

      // Split long strokes that curve across 3D depth (e.g. wrapped on a sphere)
      // so far and near arcs sort accurately without breaking brush continuity.
      if (current.length >= 18 && (maxRunDepth - minRunDepth) > 0.4) {
        flushRun();
        current = [entry];
        minRunDepth = d;
        maxRunDepth = d;
      }
    }
    flushRun();
  }

  Path _buildSmoothPath(List<Offset> points) {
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

    // Optional 3D Post-FX glow / toon outline under-passes.
    if (scene.postFx == Feather3DPostFx.glow ||
        run.style == Feather3DBrushStyle.neonGlow) {
      canvas.drawPath(
        path,
        Paint()
          ..isAntiAlias = true
          ..style = PaintingStyle.stroke
          ..color = effectiveColor.withValues(alpha: effectiveColor.a * 0.34)
          ..strokeWidth = run.width * 2.1
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5.0),
      );
    }

    if (scene.postFx == Feather3DPostFx.toonOutline ||
        run.style == Feather3DBrushStyle.toonInk) {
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

    // Subtle tubular 3D specular highlight only for smooth round ink pens so
    // textured, watercolor, charcoal, bristle, stamp, and pixel brushes keep
    // their exact authentic ink surface.
    if (run.style == Feather3DBrushStyle.smoothTube &&
        scene.lightingEnabled &&
        run.width >= 4.0 &&
        _glossyTubeBrushes.contains(run.studioBrush)) {
      final offset = Offset(-run.width * 0.12, -run.width * 0.12);
      canvas.drawPath(
        path.shift(offset),
        Paint()
          ..isAntiAlias = true
          ..style = PaintingStyle.stroke
          ..color = Colors.white.withValues(alpha: effectiveColor.a * 0.22)
          ..strokeWidth = (run.width * 0.26).clamp(0.8, 10.0)
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }
  }

  void _paintLegacySegment(Canvas canvas, _Projected3DSegment seg) {
    if (scene.postFx == Feather3DPostFx.glow ||
        seg.style == Feather3DBrushStyle.neonGlow) {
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
        seg.style == Feather3DBrushStyle.toonInk) {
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
  ) {
    var minX = double.infinity;
    var minY = double.infinity;
    var maxX = double.negativeInfinity;
    var maxY = double.negativeInfinity;
    var anyPoint = false;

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
        if (proj.screen.dx < minX) minX = proj.screen.dx;
        if (proj.screen.dy < minY) minY = proj.screen.dy;
        if (proj.screen.dx > maxX) maxX = proj.screen.dx;
        if (proj.screen.dy > maxY) maxY = proj.screen.dy;
        anyPoint = true;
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
            ..color = accentColor.withValues(alpha: 0.24)
            ..strokeWidth = screenW + 8.0
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round,
        );
        canvas.drawPath(path, haloPaint..strokeWidth = 1.6);
      }
    }

    if (!anyPoint) return;
    final bounds = Rect.fromLTRB(minX, minY, maxX, maxY).inflate(10.0);
    canvas.drawRect(
      bounds,
      Paint()
        ..color = accentColor.withValues(alpha: 0.06)
        ..style = PaintingStyle.fill,
    );
    canvas.drawRect(
      bounds,
      Paint()
        ..color = accentColor.withValues(alpha: 0.9)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );

    final handleFill = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;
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
      ..color = mutedColor.withValues(alpha: 0.45)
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

  void _paintAxisGizmo(Canvas canvas, Size size, Feather3DCameraState cam) {
    if (size.width < 260 || size.height < 220) return;
    final origin = Offset(size.width - 36, size.height - 82);
    const axisLen = 18.0;
    final axes = [
      (Vec3.unitX, const Color(0xFFEF4444), 'X'),
      (Vec3.unitY, const Color(0xFF22C55E), 'Y'),
      (Vec3.unitZ, const Color(0xFF3B82F6), 'Z'),
    ];
    for (final (axis, color, label) in axes) {
      final sx = axis.dot(cam.right) * axisLen;
      final sy = -axis.dot(cam.up) * axisLen;
      final end = origin + Offset(sx, sy);
      canvas.drawLine(
        origin,
        end,
        Paint()
          ..color = color.withValues(alpha: 0.85)
          ..strokeWidth = 1.6
          ..strokeCap = StrokeCap.round,
      );
      final tp = TextPainter(
        text: TextSpan(
          text: label,
          style: TextStyle(
            color: color,
            fontSize: 9,
            fontWeight: FontWeight.w700,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, end - Offset(tp.width / 2, tp.height / 2));
    }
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
      oldDelegate.marqueeRect != marqueeRect ||
      oldDelegate.hoverPoint3d != hoverPoint3d ||
      oldDelegate.isDark != isDark ||
      oldDelegate.accentColor != accentColor ||
      oldDelegate.visibleLayerIds != visibleLayerIds;
}

sealed class _Projected3DDrawItem {
  double get depth;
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
  final StudioBrushCategory? studioBrush;
  final BrushStudioConfig? engineConfig;

  _Projected3DBrushRun({
    required this.strokeId,
    required this.points,
    required this.pressures,
    required this.depth,
    required this.width,
    required this.color,
    required this.alpha,
    required this.style,
    this.studioBrush,
    this.engineConfig,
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
  final bool isDot;

  _Projected3DSegment({
    required this.a,
    required this.b,
    required this.depth,
    required this.width,
    required this.color,
    required this.style,
    required this.isDot,
  });
}

/// Interactive Feather-inspired 3D Drawing Studio canvas with turntable orbit,
/// 3D guides (planes & primitives), 3D brushes, 3D mirror symmetry, 3D Liquify,
/// gaming transform joystick, camera sequences, and direct 3D export.
class Feather3DCanvasWidget extends ConsumerStatefulWidget {
  final DrawingPaperPayload initialPayload;
  final double leftInset;
  final double topInset;
  final double rightInset;
  final double bottomInset;
  final VoidCallback? onSceneMutated;

  const Feather3DCanvasWidget({
    super.key,
    required this.initialPayload,
    this.leftInset = 0.0,
    this.topInset = 0.0,
    this.rightInset = 0.0,
    this.bottomInset = 0.0,
    this.onSceneMutated,
  });

  @override
  ConsumerState<Feather3DCanvasWidget> createState() =>
      _Feather3DCanvasWidgetState();
}

enum _JoystickMode { move, rotate, scale }

class _Feather3DCanvasWidgetState extends ConsumerState<Feather3DCanvasWidget>
    with SingleTickerProviderStateMixin {
  final List<Feather3DStrokePoint> _activePoints = [];
  final Set<String> _selectedStrokeIds = {};
  Vec3? _hoverPoint3d;
  bool _orbitDragging = false;
  bool _panDragging = false;
  bool _drawing = false;
  bool _erasing = false;
  bool _liquifying = false;
  bool _draggingSelection = false;
  bool _selectionMoved = false;
  Offset? _marqueeStart;
  Offset? _marqueeCurrent;
  Offset? _lastDragPos;
  bool _showJoystick = false;
  _JoystickMode _joystickMode = _JoystickMode.move;
  Offset _joystickDelta = Offset.zero;
  Timer? _sequenceTimer;
  bool _playingSequence = false;
  int _sequenceIndex = 0;
  double _sequenceT = 0.0;

  bool _isSelectionTool(StudioTool tool) =>
      tool == StudioTool.itemSelection ||
      tool == StudioTool.selection ||
      tool == StudioTool.transform;

  double _pointToSegmentDistance(Offset p, Offset a, Offset b) {
    final ab = b - a;
    final lenSq = ab.distanceSquared;
    if (lenSq < 1e-6) return (p - a).distance;
    final t = (((p.dx - a.dx) * ab.dx) + ((p.dy - a.dy) * ab.dy)) / lenSq;
    final proj = Offset(
      a.dx + ab.dx * t.clamp(0.0, 1.0),
      a.dy + ab.dy * t.clamp(0.0, 1.0),
    );
    return (p - proj).distance;
  }

  String? _hitTestStrokeAt(
    Offset screenPos,
    Size viewportSize,
    Feather3DSceneData scene,
    Set<String> visibleLayerIds,
  ) {
    final cam = scene.camera;
    String? bestId;
    var bestDepth = double.infinity;
    var bestDist = double.infinity;

    for (final stroke in scene.strokes) {
      if (!visibleLayerIds.contains(stroke.layerId) || stroke.points.isEmpty) {
        continue;
      }
      if (stroke.points.length == 1) {
        final proj = cam.project(stroke.points.first.position, viewportSize);
        if (proj == null) continue;
        final hitRadius = math.max(16.0, stroke.baseWidth * proj.scale * 0.65);
        final d = (proj.screen - screenPos).distance;
        if (d <= hitRadius &&
            (proj.depth < bestDepth - 0.1 ||
                ((proj.depth - bestDepth).abs() <= 0.1 && d < bestDist))) {
          bestId = stroke.id;
          bestDepth = proj.depth;
          bestDist = d;
        }
        continue;
      }

      for (var i = 0; i < stroke.points.length - 1; i++) {
        final p0 = cam.project(stroke.points[i].position, viewportSize);
        final p1 = cam.project(stroke.points[i + 1].position, viewportSize);
        if (p0 == null || p1 == null) continue;
        final avgScale = (p0.scale + p1.scale) * 0.5;
        final avgDepth = (p0.depth + p1.depth) * 0.5;
        final hitRadius = math.max(14.0, stroke.baseWidth * avgScale * 0.65);
        final d = _pointToSegmentDistance(screenPos, p0.screen, p1.screen);
        if (d <= hitRadius &&
            (avgDepth < bestDepth - 0.1 ||
                ((avgDepth - bestDepth).abs() <= 0.1 && d < bestDist))) {
          bestId = stroke.id;
          bestDepth = avgDepth;
          bestDist = d;
        }
      }
    }
    return bestId;
  }

  void _selectStrokesInMarquee(
    Rect marquee,
    Size viewportSize,
    Feather3DSceneData scene,
    Set<String> visibleLayerIds,
  ) {
    final cam = scene.camera;
    final matched = <String>{};
    for (final stroke in scene.strokes) {
      if (!visibleLayerIds.contains(stroke.layerId)) continue;
      for (final pt in stroke.points) {
        final proj = cam.project(pt.position, viewportSize);
        if (proj != null && marquee.contains(proj.screen)) {
          matched.add(stroke.id);
          break;
        }
      }
    }
    setState(() {
      _selectedStrokeIds
        ..clear()
        ..addAll(matched);
    });
  }

  void _translateSelectedStrokes(Offset screenDelta, Size viewportSize) {
    if (screenDelta == Offset.zero || _selectedStrokeIds.isEmpty) return;
    final scene = _state.payload.scene3d;
    final cam = scene.camera;
    final worldScale =
        cam.distance / math.max(1.0, cam.focalLengthPx(viewportSize));
    final worldDelta =
        cam.right * (screenDelta.dx * worldScale) -
        cam.up * (screenDelta.dy * worldScale);
    final updated = <Feather3DStroke>[
      for (final stroke in scene.strokes)
        if (_selectedStrokeIds.contains(stroke.id))
          stroke.copyWith(
            points: [
              for (final pt in stroke.points)
                pt.copyWith(position: pt.position + worldDelta),
            ],
          )
        else
          stroke,
    ];
    _selectionMoved = true;
    _notifier.replaceFeather3dStrokes(
      updated,
      recordHistory: false,
      historyLabel: '3D Move Selection',
    );
    widget.onSceneMutated?.call();
  }

  void _duplicateSelectedStrokes() {
    if (_selectedStrokeIds.isEmpty) return;
    final scene = _state.payload.scene3d;
    final offset = scene.camera.right * 0.35;
    final clones = <Feather3DStroke>[];
    final nextSelected = <String>{};
    for (final stroke in scene.strokes) {
      if (!_selectedStrokeIds.contains(stroke.id)) continue;
      final newId = const Uuid().v4();
      clones.add(
        stroke.copyWith(
          id: newId,
          points: [
            for (final pt in stroke.points)
              pt.copyWith(position: pt.position + offset),
          ],
        ),
      );
      nextSelected.add(newId);
    }
    if (clones.isEmpty) return;
    _notifier.addFeather3dStrokes(clones);
    setState(() {
      _selectedStrokeIds
        ..clear()
        ..addAll(nextSelected);
    });
    widget.onSceneMutated?.call();
  }

  void _deleteSelectedStrokes() {
    if (_selectedStrokeIds.isEmpty) return;
    final scene = _state.payload.scene3d;
    final kept = [
      for (final stroke in scene.strokes)
        if (!_selectedStrokeIds.contains(stroke.id)) stroke,
    ];
    _notifier.replaceFeather3dStrokes(
      kept,
      historyLabel: '3D Delete Selection',
    );
    setState(_selectedStrokeIds.clear);
    widget.onSceneMutated?.call();
  }

  @override
  void dispose() {
    _sequenceTimer?.cancel();
    super.dispose();
  }

  DrawingStudioNotifier get _notifier =>
      ref.read(drawingStudioProviderFamily(widget.initialPayload).notifier);

  DrawingStudioState get _state =>
      ref.read(drawingStudioProviderFamily(widget.initialPayload));

  bool _isAltPressed() {
    final keys = HardwareKeyboard.instance.logicalKeysPressed;
    return keys.contains(LogicalKeyboardKey.altLeft) ||
        keys.contains(LogicalKeyboardKey.altRight);
  }

  bool _isShiftPressed() {
    final keys = HardwareKeyboard.instance.logicalKeysPressed;
    return keys.contains(LogicalKeyboardKey.shiftLeft) ||
        keys.contains(LogicalKeyboardKey.shiftRight);
  }

  bool _isSpacePressed() {
    return HardwareKeyboard.instance.logicalKeysPressed.contains(
      LogicalKeyboardKey.space,
    );
  }

  void _stopSequence() {
    _sequenceTimer?.cancel();
    _sequenceTimer = null;
    if (_playingSequence && mounted) {
      setState(() => _playingSequence = false);
    }
  }

  void _toggleSequencePlayback(Feather3DSceneData scene) {
    if (_playingSequence) {
      _stopSequence();
      return;
    }
    if (scene.sequenceShots.length < 2) return;
    setState(() {
      _playingSequence = true;
      _sequenceIndex = 0;
      _sequenceT = 0.0;
    });
    _sequenceTimer = Timer.periodic(const Duration(milliseconds: 24), (_) {
      if (!mounted) return;
      final shots = _state.payload.scene3d.sequenceShots;
      if (shots.length < 2) {
        _stopSequence();
        return;
      }
      _sequenceT += 0.02;
      if (_sequenceT >= 1.0) {
        _sequenceT = 0.0;
        _sequenceIndex = (_sequenceIndex + 1) % shots.length;
      }
      final from = shots[_sequenceIndex].camera;
      final to = shots[(_sequenceIndex + 1) % shots.length].camera;
      final eased = Curves.easeInOutCubic.transform(_sequenceT);
      _notifier.updateScene3d(
        (s) => s.copyWith(camera: Feather3DCameraState.lerp(from, to, eased)),
      );
    });
  }

  double _strokeWidthWorld(DrawingStudioState state) =>
      (state.brushSize / 100.0).clamp(0.015, 0.85);

  void _handlePointerDown(PointerDownEvent event, Size viewportSize) {
    _stopSequence();
    _lastDragPos = event.localPosition;
    final state = _state;
    final scene = state.payload.scene3d;

    final isSecondaryOrMiddle =
        (event.buttons & kSecondaryMouseButton) != 0 ||
        (event.buttons & kMiddleMouseButton) != 0;
    final wantsOrbit =
        isSecondaryOrMiddle ||
        _isAltPressed() ||
        _isSpacePressed() ||
        state.activeTool == StudioTool.hand;

    if (wantsOrbit) {
      if (_isShiftPressed()) {
        setState(() => _panDragging = true);
      } else {
        setState(() => _orbitDragging = true);
      }
      return;
    }

    if (_isSelectionTool(state.activeTool)) {
      final visibleLayerIds = {
        for (final layer in state.payload.layers)
          if (layer.visible) layer.id,
      };
      final hitId = _hitTestStrokeAt(
        event.localPosition,
        viewportSize,
        scene,
        visibleLayerIds,
      );
      final shift = _isShiftPressed();
      if (hitId != null) {
        setState(() {
          if (shift) {
            if (_selectedStrokeIds.contains(hitId)) {
              _selectedStrokeIds.remove(hitId);
            } else {
              _selectedStrokeIds.add(hitId);
            }
          } else if (!_selectedStrokeIds.contains(hitId)) {
            _selectedStrokeIds
              ..clear()
              ..add(hitId);
          }
          _draggingSelection = _selectedStrokeIds.isNotEmpty;
          _selectionMoved = false;
          _marqueeStart = null;
          _marqueeCurrent = null;
        });
      } else {
        setState(() {
          if (!shift) {
            _selectedStrokeIds.clear();
          }
          _draggingSelection = false;
          _selectionMoved = false;
          _marqueeStart = event.localPosition;
          _marqueeCurrent = event.localPosition;
        });
      }
      return;
    }

    if (state.activeTool == StudioTool.eyedropper) {
      final visibleLayerIds = {
        for (final layer in state.payload.layers)
          if (layer.visible) layer.id,
      };
      final hitId = _hitTestStrokeAt(
        event.localPosition,
        viewportSize,
        scene,
        visibleLayerIds,
      );
      if (hitId != null) {
        for (final stroke in scene.strokes) {
          if (stroke.id == hitId) {
            _notifier.setPrimaryColor(stroke.color);
            break;
          }
        }
      }
      return;
    }

    if (state.activeTool == StudioTool.eraser ||
        KritaBrushCatalog.isStudioEraser(state.activeBrush)) {
      setState(() => _erasing = true);
      _eraseNearScreen(event.localPosition, viewportSize);
      return;
    }

    if (state.activeTool == StudioTool.liquify) {
      setState(() => _liquifying = true);
      return;
    }

    // Primary draw stroke on active 3D guide surface!
    final ray = scene.camera.unprojectRay(event.localPosition, viewportSize);
    final hit = Feather3DRaycaster.intersectGuide(ray, scene);
    if (hit == null) return;
    final pressure = event.pressureMax > event.pressureMin
        ? ((event.pressure - event.pressureMin) /
                  (event.pressureMax - event.pressureMin))
              .clamp(0.25, 1.5)
        : 1.0;
    setState(() {
      _drawing = true;
      _activePoints
        ..clear()
        ..add(
          Feather3DStrokePoint(
            position: hit.point,
            normal: hit.normal,
            pressure: pressure,
          ),
        );
    });
  }

  void _handlePointerMove(PointerMoveEvent event, Size viewportSize) {
    final prev = _lastDragPos ?? event.localPosition;
    final delta = event.localPosition - prev;
    _lastDragPos = event.localPosition;
    final state = _state;
    final scene = state.payload.scene3d;

    if (_orbitDragging) {
      _notifier.updateScene3d(
        (s) => s.copyWith(
          camera: s.camera.copyWith(
            yaw: s.camera.yaw - delta.dx * 0.0085,
            pitch: s.camera.pitch + delta.dy * 0.0085,
          ),
        ),
      );
      return;
    }

    if (_panDragging) {
      final cam = scene.camera;
      final panScale = cam.distance * 0.0018;
      final nextTarget =
          cam.target -
          cam.right * (delta.dx * panScale) +
          cam.up * (delta.dy * panScale);
      _notifier.updateScene3d(
        (s) => s.copyWith(camera: s.camera.copyWith(target: nextTarget)),
      );
      return;
    }

    if (_draggingSelection) {
      _translateSelectedStrokes(delta, viewportSize);
      return;
    }

    if (_marqueeStart != null) {
      setState(() => _marqueeCurrent = event.localPosition);
      final marquee = Rect.fromPoints(_marqueeStart!, event.localPosition);
      final visibleLayerIds = {
        for (final layer in state.payload.layers)
          if (layer.visible) layer.id,
      };
      _selectStrokesInMarquee(marquee, viewportSize, scene, visibleLayerIds);
      return;
    }

    if (_erasing) {
      _eraseNearScreen(event.localPosition, viewportSize);
      return;
    }

    if (_liquifying) {
      _liquify3DAt(event.localPosition, delta, viewportSize);
      return;
    }

    if (_drawing) {
      final ray = scene.camera.unprojectRay(event.localPosition, viewportSize);
      final hit = Feather3DRaycaster.intersectGuide(ray, scene);
      if (hit == null) return;
      if (_activePoints.isNotEmpty &&
          _activePoints.last.position.distanceTo(hit.point) < 0.03) {
        return;
      }
      final pressure = event.pressureMax > event.pressureMin
          ? ((event.pressure - event.pressureMin) /
                    (event.pressureMax - event.pressureMin))
                .clamp(0.25, 1.5)
          : 1.0;
      setState(() {
        _activePoints.add(
          Feather3DStrokePoint(
            position: hit.point,
            normal: hit.normal,
            pressure: pressure,
          ),
        );
      });
    }
  }

  void _handlePointerUp() {
    if (_drawing && _activePoints.isNotEmpty) {
      final state = _state;
      final scene = state.payload.scene3d;
      final layerId = state.activeLayer?.id ?? 'layer_1';
      final baseStroke = Feather3DStroke(
        id: const Uuid().v4(),
        layerId: layerId,
        color: state.primaryColor,
        baseWidth: _strokeWidthWorld(state),
        opacity: state.brushOpacity,
        brushStyle: scene.activeBrushStyle,
        studioBrushName: state.activeBrush.name,
        engineConfigJson: state.activeEngineConfig?.toJson(),
        points: List<Feather3DStrokePoint>.of(_activePoints),
      );
      final toAdd = <Feather3DStroke>[baseStroke];
      if (scene.mirrorX) {
        toAdd.add(baseStroke.mirrored(mirrorX: true));
      }
      if (scene.mirrorZ) {
        toAdd.add(baseStroke.mirrored(mirrorZ: true));
      }
      if (scene.mirrorX && scene.mirrorZ) {
        toAdd.add(baseStroke.mirrored(mirrorX: true, mirrorZ: true));
      }
      _notifier.addFeather3dStrokes(toAdd);
      widget.onSceneMutated?.call();
    }
    if (_draggingSelection && _selectionMoved) {
      _notifier.replaceFeather3dStrokes(
        _state.payload.scene3d.strokes,
        recordHistory: true,
        historyLabel: '3D Move Selection',
      );
      widget.onSceneMutated?.call();
    }
    setState(() {
      _drawing = false;
      _orbitDragging = false;
      _panDragging = false;
      _erasing = false;
      _liquifying = false;
      _draggingSelection = false;
      _selectionMoved = false;
      _marqueeStart = null;
      _marqueeCurrent = null;
      _activePoints.clear();
      _lastDragPos = null;
    });
  }

  void _eraseNearScreen(Offset screenPos, Size viewportSize) {
    final scene = _state.payload.scene3d;
    final cam = scene.camera;
    const hitRadius = 18.0;
    final kept = <Feather3DStroke>[];
    var changed = false;
    for (final stroke in scene.strokes) {
      var hit = false;
      for (final pt in stroke.points) {
        final proj = cam.project(pt.position, viewportSize);
        if (proj != null && (proj.screen - screenPos).distance <= hitRadius) {
          hit = true;
          break;
        }
      }
      if (hit) {
        changed = true;
      } else {
        kept.add(stroke);
      }
    }
    if (changed) {
      _notifier.replaceFeather3dStrokes(kept, historyLabel: '3D Erase');
      widget.onSceneMutated?.call();
    }
  }

  void _liquify3DAt(Offset screenPos, Offset screenDelta, Size viewportSize) {
    if (screenDelta == Offset.zero) return;
    final scene = _state.payload.scene3d;
    final cam = scene.camera;
    const influencePx = 56.0;
    final worldScale = cam.distance * 0.0022;
    final pushWorld =
        cam.right * (screenDelta.dx * worldScale) -
        cam.up * (screenDelta.dy * worldScale);
    var changed = false;
    final updated = <Feather3DStroke>[];
    for (final stroke in scene.strokes) {
      final newPoints = <Feather3DStrokePoint>[];
      for (final pt in stroke.points) {
        final proj = cam.project(pt.position, viewportSize);
        if (proj != null) {
          final dist = (proj.screen - screenPos).distance;
          if (dist < influencePx) {
            final falloff = math.pow(1.0 - dist / influencePx, 2).toDouble();
            newPoints.add(
              pt.copyWith(position: pt.position + pushWorld * falloff),
            );
            changed = true;
            continue;
          }
        }
        newPoints.add(pt);
      }
      updated.add(stroke.copyWith(points: newPoints));
    }
    if (changed) {
      _notifier.replaceFeather3dStrokes(
        updated,
        recordHistory: false,
        historyLabel: '3D Liquify',
      );
      widget.onSceneMutated?.call();
    }
  }

  void _applyJoystickDelta(Offset normDelta) {
    final state = _state;
    final scene = state.payload.scene3d;
    if (scene.strokes.isEmpty) return;
    final activeLayerId = state.activeLayer?.id;
    final hasSelection = _selectedStrokeIds.isNotEmpty;
    Vec3 pivot = scene.camera.target;
    if (hasSelection) {
      var sx = 0.0;
      var sy = 0.0;
      var sz = 0.0;
      var count = 0;
      for (final stroke in scene.strokes) {
        if (!_selectedStrokeIds.contains(stroke.id)) continue;
        for (final pt in stroke.points) {
          sx += pt.position.x;
          sy += pt.position.y;
          sz += pt.position.z;
          count++;
        }
      }
      if (count > 0) {
        pivot = Vec3(sx / count, sy / count, sz / count);
      }
    }
    final updated = <Feather3DStroke>[];
    for (final stroke in scene.strokes) {
      final matchesTarget = hasSelection
          ? _selectedStrokeIds.contains(stroke.id)
          : (activeLayerId == null || stroke.layerId == activeLayerId);
      if (!matchesTarget) {
        updated.add(stroke);
        continue;
      }
      final newPts = [
        for (final pt in stroke.points)
          switch (_joystickMode) {
            _JoystickMode.move => pt.copyWith(
              position:
                  pt.position +
                  scene.camera.right * (normDelta.dx * 0.08) -
                  scene.camera.up * (normDelta.dy * 0.08),
            ),
            _JoystickMode.rotate => pt.copyWith(
              position:
                  pivot +
                  (pt.position - pivot)
                      .rotateY(normDelta.dx * 0.06)
                      .rotateX(normDelta.dy * 0.04),
            ),
            _JoystickMode.scale => pt.copyWith(
              position:
                  pivot +
                  (pt.position - pivot) *
                      (1.0 - normDelta.dy * 0.04).clamp(0.5, 1.5),
            ),
          },
      ];
      updated.add(stroke.copyWith(points: newPts));
    }
    _notifier.replaceFeather3dStrokes(
      updated,
      recordHistory: false,
      historyLabel: '3D Joystick Transform',
    );
    widget.onSceneMutated?.call();
  }

  Future<void> _export3D(String format) async {
    final state = _state;
    final scene = state.payload.scene3d;
    final visibleIds = {
      for (final l in state.payload.layers)
        if (l.visible) l.id,
    };
    final saver = ExportFileSaver();
    try {
      final Uint8List bytes;
      final String fileName;
      final String mime;
      switch (format) {
        case 'glb':
          bytes = Feather3DExporter.exportGlb(
            scene,
            visibleLayerIds: visibleIds,
          );
          fileName = 'varian_feather_3d.glb';
          mime = 'model/gltf-binary';
        case 'obj':
          bytes = Feather3DExporter.exportObj(
            scene,
            visibleLayerIds: visibleIds,
          );
          fileName = 'varian_feather_3d.obj';
          mime = 'text/plain';
        default:
          bytes = Feather3DExporter.exportStl(
            scene,
            visibleLayerIds: visibleIds,
          );
          fileName = 'varian_feather_3d.stl';
          mime = 'model/stl';
      }
      final outcome = await saver.save(
        fileName: fileName,
        bytes: bytes,
        mimeType: mime,
        dialogTitle: 'Export 3D Model (${format.toUpperCase()})',
      );
      if (!mounted) return;
      if (outcome == ExportSaveOutcome.saved) {
        showUiToast(context, 'Exported $fileName');
      }
    } catch (err) {
      if (!mounted) return;
      showUiToast(context, '3D export failed: $err');
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(drawingStudioProviderFamily(widget.initialPayload));
    final scene = state.payload.scene3d;
    final tokens = context.appTokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final visibleLayerIds = {
      for (final layer in state.payload.layers)
        if (layer.visible) layer.id,
    };
    final layerOpacities = {
      for (final layer in state.payload.layers) layer.id: layer.opacity,
    };

    final liveStrokes = <Feather3DStroke>[];
    if (_drawing && _activePoints.isNotEmpty) {
      final live = Feather3DStroke(
        id: 'live',
        layerId: state.activeLayer?.id ?? 'layer_1',
        color: state.primaryColor,
        baseWidth: _strokeWidthWorld(state),
        opacity: state.brushOpacity,
        brushStyle: scene.activeBrushStyle,
        studioBrushName: state.activeBrush.name,
        engineConfigJson: state.activeEngineConfig?.toJson(),
        points: _activePoints,
      );
      liveStrokes.add(live);
      if (scene.mirrorX) liveStrokes.add(live.mirrored(mirrorX: true));
      if (scene.mirrorZ) liveStrokes.add(live.mirrored(mirrorZ: true));
      if (scene.mirrorX && scene.mirrorZ) {
        liveStrokes.add(live.mirrored(mirrorX: true, mirrorZ: true));
      }
    }

    final existingStrokeIds = {for (final s in scene.strokes) s.id};
    final activeSelectionIds = _selectedStrokeIds
        .where(existingStrokeIds.contains)
        .toSet();
    final marqueeRect = _marqueeStart != null && _marqueeCurrent != null
        ? Rect.fromPoints(_marqueeStart!, _marqueeCurrent!)
        : null;
    final isSelectTool = _isSelectionTool(state.activeTool);

    final cursor = _orbitDragging || _panDragging
        ? SystemMouseCursors.grabbing
        : _draggingSelection
        ? SystemMouseCursors.move
        : state.activeTool == StudioTool.hand
        ? SystemMouseCursors.grab
        : isSelectTool
        ? SystemMouseCursors.basic
        : state.activeTool == StudioTool.eyedropper
        ? SystemMouseCursors.click
        : SystemMouseCursors.precise;

    return LayoutBuilder(
      builder: (context, constraints) {
        final viewportSize = Size(constraints.maxWidth, constraints.maxHeight);
        return Stack(
          fit: StackFit.expand,
          children: [
            Listener(
              key: const ValueKey('feather-3d-canvas-surface'),
              behavior: HitTestBehavior.opaque,
              onPointerDown: (e) => _handlePointerDown(e, viewportSize),
              onPointerMove: (e) => _handlePointerMove(e, viewportSize),
              onPointerUp: (_) => _handlePointerUp(),
              onPointerCancel: (_) => _handlePointerUp(),
              onPointerSignal: (signal) {
                if (signal is PointerScrollEvent) {
                  final factor = signal.scrollDelta.dy > 0 ? 1.09 : 0.92;
                  _notifier.updateScene3d(
                    (s) => s.copyWith(
                      camera: s.camera.copyWith(
                        distance: s.camera.distance * factor,
                      ),
                    ),
                  );
                }
              },
              child: MouseRegion(
                key: const ValueKey('drawing-studio-pointer-surface'),
                cursor: cursor,
                onHover: (event) {
                  if (_orbitDragging || _panDragging) return;
                  final ray = scene.camera.unprojectRay(
                    event.localPosition,
                    viewportSize,
                  );
                  final hit = Feather3DRaycaster.intersectGuide(ray, scene);
                  setState(() => _hoverPoint3d = hit?.point);
                },
                onExit: (_) => setState(() => _hoverPoint3d = null),
                child: CustomPaint(
                  key: const ValueKey('drawing-studio-canvas'),
                  size: Size.infinite,
                  painter: Feather3DScenePainter(
                    scene: scene,
                    visibleLayerIds: visibleLayerIds,
                    layerOpacities: layerOpacities,
                    liveStrokes: liveStrokes,
                    selectedStrokeIds: activeSelectionIds,
                    marqueeRect: marqueeRect,
                    hoverPoint3d: isSelectTool ? null : _hoverPoint3d,
                    isDark: isDark,
                    accentColor: tokens.accent,
                    textColor: tokens.text,
                    mutedColor: tokens.textMuted,
                  ),
                ),
              ),
            ),

            // Top compact Feather 3D Studio bar (Guides, Camera Views, Mirror, Lighting, Export 3D)
            Positioned(
              top: widget.topInset + AppSpacing.sm,
              left: widget.leftInset + AppSpacing.md,
              right: widget.rightInset + AppSpacing.md,
              child: Align(
                alignment: Alignment.topCenter,
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: UiSurface(
                    key: const ValueKey('feather-3d-top-hud'),
                    color: tokens.panelElevated.withValues(alpha: 0.94),
                    borderRadius: BorderRadius.circular(AppRadius.panel),
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.xs,
                      vertical: AppSpacing.xxs,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // 3D Guides quick selector
                        for (final guide in Feather3DGuideKind.values)
                          UiButton(
                            key: ValueKey('feather-3d-guide-${guide.name}'),
                            size: UiButtonSize.xs,
                            variant: scene.activeGuide == guide
                                ? UiButtonVariant.primary
                                : UiButtonVariant.ghost,
                            onPressed: () => _notifier.updateScene3d(
                              (s) => s.copyWith(activeGuide: guide),
                            ),
                            child: Text(switch (guide) {
                              Feather3DGuideKind.cameraPlane => 'Free',
                              Feather3DGuideKind.floorPlane => 'Floor',
                              Feather3DGuideKind.frontPlane => 'Front',
                              Feather3DGuideKind.sidePlane => 'Side',
                              Feather3DGuideKind.sphere => 'Sphere',
                              Feather3DGuideKind.cylinder => 'Cyl',
                              Feather3DGuideKind.box => 'Box',
                              Feather3DGuideKind.cone => 'Cone',
                            }),
                          ),
                        _hudDivider(tokens),
                        // Quick camera snaps
                        _viewSnapBtn('Iso', Feather3DCameraState.iso),
                        _viewSnapBtn('Top', Feather3DCameraState.top),
                        _viewSnapBtn('Side', Feather3DCameraState.rightView),
                        _hudDivider(tokens),
                        UiButton(
                          key: const ValueKey('feather-3d-mirror-btn'),
                          size: UiButtonSize.xs,
                          variant: scene.mirrorX
                              ? UiButtonVariant.primary
                              : UiButtonVariant.ghost,
                          onPressed: () => _notifier.updateScene3d(
                            (s) => s.copyWith(mirrorX: !s.mirrorX),
                          ),
                          child: const Text('Mirror'),
                        ),
                        UiButton(
                          key: const ValueKey('feather-3d-joystick-toggle'),
                          size: UiButtonSize.xs,
                          variant: _showJoystick
                              ? UiButtonVariant.primary
                              : UiButtonVariant.ghost,
                          onPressed: () =>
                              setState(() => _showJoystick = !_showJoystick),
                          child: const Text('Joystick'),
                        ),
                        if (scene.sequenceShots.length >= 2)
                          UiButton(
                            key: const ValueKey('feather-3d-sequence-play'),
                            size: UiButtonSize.xs,
                            variant: _playingSequence
                                ? UiButtonVariant.primary
                                : UiButtonVariant.outline,
                            onPressed: () => _toggleSequencePlayback(scene),
                            child: Text(_playingSequence ? 'Stop' : 'Play'),
                          ),
                        _hudDivider(tokens),
                        UiButton(
                          key: const ValueKey('feather-3d-export-glb-btn'),
                          size: UiButtonSize.xs,
                          variant: UiButtonVariant.outline,
                          prefix: const Icon(shadcn.LucideIcons.box, size: 12),
                          onPressed: () => _export3D('glb'),
                          child: const Text('GLB'),
                        ),
                        const SizedBox(width: AppSpacing.xxs),
                        UiButton(
                          key: const ValueKey('feather-3d-export-obj-btn'),
                          size: UiButtonSize.xs,
                          variant: UiButtonVariant.outline,
                          onPressed: () => _export3D('obj'),
                          child: const Text('OBJ'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

            // Compact 3D Selection Action Bar when 1+ 3D strokes are selected
            if (activeSelectionIds.isNotEmpty)
              Positioned(
                top: widget.topInset + AppSpacing.sm + 42,
                left: widget.leftInset + AppSpacing.md,
                right: widget.rightInset + AppSpacing.md,
                child: Align(
                  alignment: Alignment.topCenter,
                  child: UiSurface(
                    key: const ValueKey('feather-3d-selection-bar'),
                    color: tokens.panelElevated.withValues(alpha: 0.96),
                    borderRadius: BorderRadius.circular(AppRadius.panel),
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.sm,
                      vertical: AppSpacing.xxs,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '${activeSelectionIds.length} selected',
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                color: tokens.text,
                                fontWeight: FontWeight.w600,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                        ),
                        _hudDivider(tokens),
                        UiButton(
                          key: const ValueKey('feather-3d-selection-duplicate'),
                          size: UiButtonSize.xs,
                          variant: UiButtonVariant.ghost,
                          prefix: const Icon(shadcn.LucideIcons.copy, size: 12),
                          onPressed: _duplicateSelectedStrokes,
                          child: const Text('Duplicate'),
                        ),
                        UiButton(
                          key: const ValueKey('feather-3d-selection-delete'),
                          size: UiButtonSize.xs,
                          variant: UiButtonVariant.ghost,
                          prefix: const Icon(
                            shadcn.LucideIcons.trash2,
                            size: 12,
                          ),
                          onPressed: _deleteSelectedStrokes,
                          child: const Text('Delete'),
                        ),
                        UiButton(
                          key: const ValueKey('feather-3d-selection-clear'),
                          size: UiButtonSize.xs,
                          variant: UiButtonVariant.ghost,
                          onPressed: () => setState(_selectedStrokeIds.clear),
                          child: const Text('Done'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

            // Feather-style Gaming Joystick Pad for Move / Rotate / Scale in 3D space
            if (_showJoystick)
              Positioned(
                right: widget.rightInset + AppSpacing.md,
                bottom: widget.bottomInset + AppSpacing.md,
                child: _buildGamingJoystick(tokens),
              ),
          ],
        );
      },
    );
  }

  Widget _hudDivider(AppTokens tokens) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
    child: SizedBox(
      width: AppBorder.thin,
      height: 18,
      child: ColoredBox(color: tokens.panelBorder),
    ),
  );

  Widget _viewSnapBtn(String label, Feather3DCameraState preset) => UiButton(
    key: ValueKey('feather-3d-view-${label.toLowerCase()}'),
    size: UiButtonSize.xs,
    variant: UiButtonVariant.ghost,
    onPressed: () => _notifier.updateScene3d((s) => s.copyWith(camera: preset)),
    child: Text(label),
  );

  Widget _buildGamingJoystick(AppTokens tokens) {
    return UiSurface(
      key: const ValueKey('feather-3d-joystick-panel'),
      color: tokens.panelElevated.withValues(alpha: 0.96),
      borderRadius: BorderRadius.circular(AppRadius.panel),
      padding: const EdgeInsets.all(AppSpacing.sm),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final mode in _JoystickMode.values)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: UiButton(
                    size: UiButtonSize.xs,
                    variant: _joystickMode == mode
                        ? UiButtonVariant.primary
                        : UiButtonVariant.ghost,
                    onPressed: () => setState(() => _joystickMode = mode),
                    child: Text(switch (mode) {
                      _JoystickMode.move => 'Move',
                      _JoystickMode.rotate => 'Rotate',
                      _JoystickMode.scale => 'Scale',
                    }),
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          GestureDetector(
            onPanUpdate: (d) {
              final next = _joystickDelta + d.delta;
              final clamped = next.distance > 28
                  ? Offset.fromDirection(next.direction, 28)
                  : next;
              setState(() => _joystickDelta = clamped);
              _applyJoystickDelta(clamped / 28.0);
            },
            onPanEnd: (_) => setState(() => _joystickDelta = Offset.zero),
            child: Container(
              width: 84,
              height: 84,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: tokens.panel,
                border: Border.all(color: tokens.panelBorder),
              ),
              child: Center(
                child: Transform.translate(
                  offset: _joystickDelta,
                  child: Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: tokens.accent,
                    ),
                    child: Icon(
                      shadcn.LucideIcons.move,
                      size: 13,
                      color: tokens.accentForeground,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
