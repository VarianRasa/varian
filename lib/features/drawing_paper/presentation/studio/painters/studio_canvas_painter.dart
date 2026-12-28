import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/features/drawing_paper/domain/models/brush_engine_config.dart';
import 'package:varian/features/drawing_paper/domain/models/manga_frame.dart';
import 'package:varian/features/drawing_paper/domain/models/ruler_guide.dart';
import 'package:varian/features/drawing_paper/domain/services/adjustment_filter_service.dart';
import 'package:varian/features/drawing_paper/domain/services/brush_engines/unified_brush_engine.dart';
import 'package:varian/features/drawing_paper/domain/services/drawing_paper_renderer.dart';
import 'package:varian/features/drawing_paper/domain/services/ruler_assist_service.dart';
import 'package:varian/features/drawing_paper/domain/services/studio_item_selection_service.dart';
import 'package:varian/features/drawing_paper/domain/models/selection_mask.dart';

import 'studio_item_selection_painter.dart';

class StudioCanvasPainter extends CustomPainter {
  final DrawingPaperPayload payload;
  final ui.Image? rasterImage;
  final double rasterImageScale;
  final List<DrawingStrokePoint> activePoints;
  final String? activeStrokeId;
  final StudioBrushCategory activeBrush;
  final BrushStudioConfig? activeEngineConfig;
  final Color activeColor;
  final double activeSize;
  final double activeOpacity;
  final bool isEraser;
  final SelectionMask? selection;
  final List<FocusStudioItemEntry> selectedItems;
  final Rect? itemMarquee;
  final List<RulerGuide> rulers;
  final MangaStructure? mangaStructure;
  final double zoom;
  final double rotation;
  final Offset pan;
  final Size canvasPixelSize;
  final int activeLayerIndex;
  final bool applyTransform;
  final bool paintPaperChrome;
  final bool animationAssistEnabled;
  final bool onionSkinEnabled;
  final Offset? gradientPreviewStart;
  final Offset? gradientPreviewEnd;
  final bool gradientPreviewRadial;
  final Color gradientSecondaryColor;
  final List<Offset>? transformCagePoints;
  final bool transformCageIsMesh;
  final Rect? freeTransformBounds;

  const StudioCanvasPainter({
    required this.payload,
    this.rasterImage,
    this.rasterImageScale = 1.0,
    this.activePoints = const [],
    this.activeStrokeId,
    this.activeBrush = StudioBrushCategory.gPen,
    this.activeEngineConfig,
    this.activeColor = Colors.black,
    this.activeSize = 6.0,
    this.activeOpacity = 1.0,
    this.isEraser = false,
    this.selection,
    this.selectedItems = const [],
    this.itemMarquee,
    this.rulers = const [],
    this.mangaStructure,
    this.zoom = 1.0,
    this.rotation = 0.0,
    this.pan = Offset.zero,
    required this.canvasPixelSize,
    this.activeLayerIndex = 0,
    this.applyTransform = true,
    this.paintPaperChrome = true,
    this.animationAssistEnabled = false,
    this.onionSkinEnabled = true,
    this.gradientPreviewStart,
    this.gradientPreviewEnd,
    this.gradientPreviewRadial = false,
    this.gradientSecondaryColor = Colors.transparent,
    this.transformCagePoints,
    this.transformCageIsMesh = false,
    this.freeTransformBounds,
  });

  /// Returns true when the canvas should paint the pre-composited [rasterImage]
  /// instead of the pure-vector layer stack.
  static bool shouldUseRasterImage(
    DrawingPaperPayload payload, {
    required bool hasRasterImage,
    bool animationAssistEnabled = false,
  }) {
    if (animationAssistEnabled || !hasRasterImage) return false;
    final hasNativeStrokes = DrawingPaperRenderer.hasBrushStudioStrokes(
      payload,
    );
    final hasEmbeddedImages = payload.layers.any(
      (l) => l.visible && (l.imageDataBase64?.isNotEmpty ?? false),
    );
    final hasLayerEffects = payload.layers.any(
      (l) => l.visible && l.effects.isActive,
    );
    final hasRasterBacking = payload.layers.any(
      (l) => l.visible && l.hasRasterBacking,
    );
    return payload.rasterOperations.isNotEmpty ||
        hasNativeStrokes ||
        hasEmbeddedImages ||
        hasLayerEffects ||
        hasRasterBacking;
  }

  @override
  void paint(Canvas canvas, Size size) {
    // 1. Center transform
    canvas.save();
    if (applyTransform) {
      canvas.translate(size.width / 2 + pan.dx, size.height / 2 + pan.dy);
      if (rotation != 0) canvas.rotate(rotation);
      canvas.scale(zoom, zoom);
      canvas.translate(-canvasPixelSize.width / 2, -canvasPixelSize.height / 2);
    }

    final paperRect = Rect.fromLTWH(
      0,
      0,
      canvasPixelSize.width,
      canvasPixelSize.height,
    );

    // 2. Paper background. Workspace mode draws one shared chrome around all
    // tiles, while each tile still paints its own background color.
    if (paintPaperChrome) {
      final shadowPath = Path()..addRect(paperRect);
      canvas.drawShadow(shadowPath, Colors.black, 16.0, true);
    }
    canvas.drawRect(paperRect, Paint()..color = payload.paperColor);

    // 3. Paper Texture Simulation
    _paintPaperTexture(canvas, paperRect);

    // 4. Manga Bleed Guides
    if (payload.showMangaBleed ||
        payload.presetName.toLowerCase().contains('manga')) {
      _paintMangaBleedGuidelines(canvas, paperRect);
    }

    // 5. Render Layers
    canvas.save();
    canvas.clipRect(paperRect);

    final useRasterImage = shouldUseRasterImage(
      payload,
      hasRasterImage: rasterImage != null,
      animationAssistEnabled: animationAssistEnabled,
    );
    if (useRasterImage) {
      final sourceRect = Rect.fromLTWH(
        0,
        0,
        canvasPixelSize.width * rasterImageScale,
        canvasPixelSize.height * rasterImageScale,
      );
      canvas.drawImageRect(
        rasterImage!,
        sourceRect,
        paperRect,
        Paint()..filterQuality = FilterQuality.high,
      );
    }

    if (!useRasterImage) {
      // Collect active adjustment layers and wrap the stack beneath each one so
      // ColorFilter / ImageFilter genuinely transforms layers underneath.
      final visibleLayers = <DrawingLayer>[];
      for (int i = payload.layers.length - 1; i >= 0; i--) {
        final layer = payload.layers[i];
        if (!FocusStudioItemCatalog.isLayerVisible(payload, layer) ||
            layer.type == LayerType.folder) {
          continue;
        }
        visibleLayers.add(layer);
      }

      // Open saveLayers in reverse (top adjustment wraps everything below it).
      var openedAdjustments = 0;
      for (int i = visibleLayers.length - 1; i >= 0; i--) {
        final layer = visibleLayers[i];
        if (layer.type == LayerType.adjustment) {
          final filter = AdjustmentFilterService.imageFilterForLayer(layer);
          if (filter != null) {
            canvas.saveLayer(paperRect, Paint()..imageFilter = filter);
            openedAdjustments++;
          }
        }
      }

      // Paint content layers bottom-to-top with real Clipping Mask groups,
      // Animation Assist Onion Skinning, and Adjustment Layer closures.
      if (animationAssistEnabled && visibleLayers.isNotEmpty) {
        final active = payload.layers.isEmpty
            ? null
            : payload.layers[activeLayerIndex.clamp(
                0,
                payload.layers.length - 1,
              )];
        final frameLayers = payload.layers
            .where(
              (l) =>
                  l.type != LayerType.folder && l.type != LayerType.adjustment,
            )
            .toList(growable: false);
        final activeFramePos = active == null
            ? 0
            : frameLayers.indexWhere((l) => l.id == active.id);
        final currentPos = activeFramePos >= 0 ? activeFramePos : 0;

        // Note: frameLayers[0] is top of layer stack; previous frame in time is +1.
        if (onionSkinEnabled && currentPos + 1 < frameLayers.length) {
          canvas.saveLayer(
            paperRect,
            Paint()
              ..colorFilter = const ColorFilter.mode(
                Color(0x552563EB),
                BlendMode.srcATop,
              ),
          );
          _paintLayerWithBlendAndMask(
            canvas,
            frameLayers[currentPos + 1].copyWith(opacity: 0.35),
            paperRect,
          );
          canvas.restore();
        }
        if (onionSkinEnabled && currentPos - 1 >= 0) {
          canvas.saveLayer(
            paperRect,
            Paint()
              ..colorFilter = const ColorFilter.mode(
                Color(0x5516A34A),
                BlendMode.srcATop,
              ),
          );
          _paintLayerWithBlendAndMask(
            canvas,
            frameLayers[currentPos - 1].copyWith(opacity: 0.28),
            paperRect,
          );
          canvas.restore();
        }
        if (currentPos < frameLayers.length) {
          _paintLayerWithBlendAndMask(
            canvas,
            frameLayers[currentPos],
            paperRect,
          );
        }
      } else {
        var remainingToClose = openedAdjustments;
        int idx = 0;
        while (idx < visibleLayers.length) {
          final layer = visibleLayers[idx];
          if (layer.type == LayerType.adjustment) {
            final filter = AdjustmentFilterService.imageFilterForLayer(layer);
            if (filter != null && remainingToClose > 0) {
              canvas.restore();
              remainingToClose--;
            }
            idx++;
            continue;
          }

          // Check if one or more subsequent layers clip onto this base layer.
          final hasClippedChildren =
              idx + 1 < visibleLayers.length &&
              visibleLayers[idx + 1].type != LayerType.adjustment &&
              visibleLayers[idx + 1].clipToBelow;
          if (hasClippedChildren) {
            canvas.saveLayer(paperRect, Paint());
            _paintLayerWithBlendAndMask(canvas, layer, paperRect);
            idx++;
            while (idx < visibleLayers.length &&
                visibleLayers[idx].type != LayerType.adjustment &&
                visibleLayers[idx].clipToBelow) {
              canvas.saveLayer(
                paperRect,
                Paint()..blendMode = BlendMode.srcATop,
              );
              _paintLayerWithBlendAndMask(
                canvas,
                visibleLayers[idx],
                paperRect,
              );
              canvas.restore();
              idx++;
            }
            canvas.restore();
          } else {
            _paintLayerWithBlendAndMask(canvas, layer, paperRect);
            idx++;
          }
        }
        while (remainingToClose > 0) {
          canvas.restore();
          remainingToClose--;
        }
      }
    }
    DrawingPaperRenderer.paintOverlays(canvas, payload);

    final clampedActiveIdx = payload.layers.isEmpty
        ? 0
        : activeLayerIndex.clamp(0, payload.layers.length - 1);
    final activeLayer = payload.layers.isEmpty
        ? null
        : payload.layers[clampedActiveIdx];
    if (activeLayer != null &&
        FocusStudioItemCatalog.isLayerVisible(payload, activeLayer) &&
        activeLayer.type != LayerType.folder &&
        activeLayer.type != LayerType.adjustment &&
        activePoints.isNotEmpty) {
      _paintLiveStrokeWithLayerCompositing(
        canvas,
        paperRect: paperRect,
        activeLayer: activeLayer,
        activeIdx: clampedActiveIdx,
      );
    }

    // Live Gradient Tool drag preview line + fill preview
    if (gradientPreviewStart != null && gradientPreviewEnd != null) {
      _paintGradientFill(
        canvas,
        StudioGradientFill(
          id: 'live_grad',
          start: gradientPreviewStart!,
          end: gradientPreviewEnd!,
          startColor: activeColor,
          endColor: gradientSecondaryColor,
          isRadial: gradientPreviewRadial,
          opacity: activeOpacity,
        ),
        paperRect,
      );
      final guidePaint = Paint()
        ..color = const Color(0xFF2563EB)
        ..strokeWidth = 1.5 / zoom;
      canvas.drawLine(gradientPreviewStart!, gradientPreviewEnd!, guidePaint);
      canvas.drawCircle(
        gradientPreviewStart!,
        4.5 / zoom,
        Paint()..color = activeColor,
      );
      canvas.drawCircle(
        gradientPreviewEnd!,
        4.5 / zoom,
        Paint()
          ..color = const Color(0xFFFFFFFF)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5 / zoom,
      );
    }

    // 6. Grid & Pixel Grid Overlays
    if (payload.showGrid) {
      _paintGridOverlay(canvas, paperRect);
    }

    if (payload.showPixelGrid || zoom >= 6.0) {
      _paintPixelGridOverlay(canvas, paperRect);
    }

    // Manga structures are rendered by DrawingPaperRenderer above. Keep the
    // legacy fallback for callers that provide a structure outside payload.
    if (mangaStructure != null && payload.mangaStructure == null) {
      _paintMangaPanelsAndBalloons(canvas, mangaStructure!);
    }

    canvas.restore(); // end clip

    // 7. Rulers Overlay
    _paintRulers(canvas, paperRect);

    // 8. Selection Mask / Marching Ants
    if (selection != null && selection!.isNotEmpty) {
      _paintSelectionOverlay(canvas, selection!, paperRect);
    }
    StudioItemSelectionPainter.paint(canvas, items: selectedItems, zoom: zoom);
    if (itemMarquee != null) {
      StudioItemSelectionPainter.paintMarquee(canvas, itemMarquee!, zoom);
    }

    // Interactive Transform / Perspective / Mesh Warp Cage overlay
    if (transformCagePoints != null && transformCagePoints!.length >= 4) {
      _paintTransformCage(canvas, transformCagePoints!, transformCageIsMesh);
    } else if (freeTransformBounds != null && !freeTransformBounds!.isEmpty) {
      _paintFreeTransformHandles(canvas, freeTransformBounds!);
    }

    // 9. Paper Outer Border
    if (paintPaperChrome) {
      canvas.drawRect(
        paperRect,
        Paint()
          ..color = const Color(0xFF64748B)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0 / zoom,
      );
    }

    canvas.restore();
  }

  DrawingLayer? _findClipBaseLayer(int activeIdx) {
    for (int i = activeIdx + 1; i < payload.layers.length; i++) {
      final candidate = payload.layers[i];
      if (!FocusStudioItemCatalog.isLayerVisible(payload, candidate) ||
          candidate.type == LayerType.folder ||
          candidate.type == LayerType.adjustment) {
        continue;
      }
      if (!candidate.clipToBelow) return candidate;
    }
    return null;
  }

  bool _canBuildVectorSilhouette(DrawingLayer layer) {
    final hasRasterOnly =
        (layer.hasRasterBacking ||
            (layer.imageDataBase64?.isNotEmpty ?? false)) &&
        layer.strokes.isEmpty &&
        layer.gradients.isEmpty;
    return !hasRasterOnly;
  }

  void _paintLiveStrokeWithLayerCompositing(
    Canvas canvas, {
    required Rect paperRect,
    required DrawingLayer activeLayer,
    required int activeIdx,
  }) {
    final previewGroups = RulerAssistService.expandSymmetryPointLists(
      activePoints,
      rulers,
    );
    final clipBaseLayer = activeLayer.clipToBelow
        ? _findClipBaseLayer(activeIdx)
        : null;
    final applyAlphaLockMask =
        !isEraser &&
        activeLayer.alphaLocked &&
        _canBuildVectorSilhouette(activeLayer);
    final applyClipBaseMask =
        !isEraser &&
        activeLayer.clipToBelow &&
        clipBaseLayer != null &&
        _canBuildVectorSilhouette(clipBaseLayer);
    final needsLayerSave =
        activeLayer.blendMode != BlendMode.srcOver ||
        applyAlphaLockMask ||
        applyClipBaseMask;

    void drawLiveGroups() {
      for (int g = 0; g < previewGroups.length; g++) {
        final liveStroke = DrawingStroke(
          id: '${activeStrokeId ?? 'live_stroke'}_$g',
          brush: activeBrush,
          color: activeColor,
          size: activeSize,
          opacity: activeOpacity,
          points: previewGroups[g],
          isEraser: isEraser,
        );
        if (!isEraser && activeEngineConfig != null) {
          // Avoid deep JSON serialization + re-parsing on every PointerMove frame.
          UnifiedBrushEngine.paintStroke(
            canvas,
            liveStroke,
            activeEngineConfig!,
            paperColor: payload.paperColor,
            layerOpacity: activeLayer.opacity,
            zoom: zoom,
          );
        } else {
          _paintStroke(canvas, liveStroke, activeLayer.opacity);
        }
      }
    }

    if (!needsLayerSave) {
      drawLiveGroups();
      return;
    }

    canvas.saveLayer(paperRect, Paint()..blendMode = activeLayer.blendMode);
    drawLiveGroups();

    if (applyAlphaLockMask) {
      canvas.saveLayer(paperRect, Paint()..blendMode = BlendMode.dstIn);
      _paintLayerContents(canvas, activeLayer, paperRect);
      canvas.restore();
    }

    if (applyClipBaseMask) {
      canvas.saveLayer(paperRect, Paint()..blendMode = BlendMode.dstIn);
      _paintLayerContents(canvas, clipBaseLayer, paperRect);
      canvas.restore();
    }

    canvas.restore();
  }

  void _paintLayerWithBlendAndMask(
    Canvas canvas,
    DrawingLayer layer,
    Rect paperRect,
  ) {
    final needsLayerSave =
        layer.blendMode != BlendMode.srcOver ||
        layer.alphaLocked ||
        layer.effects.isActive ||
        (layer.hasMask && layer.maskEnabled);
    if (!needsLayerSave) {
      _paintLayerContents(canvas, layer, paperRect);
      return;
    }

    canvas.saveLayer(paperRect, Paint()..blendMode = layer.blendMode);
    if (layer.effects.dropShadowEnabled) {
      canvas.saveLayer(
        paperRect,
        Paint()
          ..imageFilter = ui.ImageFilter.blur(
            sigmaX: layer.effects.shadowBlur.clamp(0.5, 24.0),
            sigmaY: layer.effects.shadowBlur.clamp(0.5, 24.0),
          )
          ..colorFilter = ColorFilter.mode(
            layer.effects.shadowColor,
            BlendMode.srcIn,
          ),
      );
      canvas.translate(
        layer.effects.shadowOffset.dx,
        layer.effects.shadowOffset.dy,
      );
      _paintLayerContents(canvas, layer, paperRect);
      canvas.restore();
    }
    if (layer.effects.outerGlowEnabled) {
      canvas.saveLayer(
        paperRect,
        Paint()
          ..imageFilter = ui.ImageFilter.blur(
            sigmaX: layer.effects.glowRadius.clamp(1.0, 24.0),
            sigmaY: layer.effects.glowRadius.clamp(1.0, 24.0),
          )
          ..colorFilter = ColorFilter.mode(
            layer.effects.glowColor,
            BlendMode.srcIn,
          ),
      );
      _paintLayerContents(canvas, layer, paperRect);
      canvas.restore();
    }
    if (layer.effects.strokeEnabled) {
      final r = layer.effects.strokeWidth.clamp(1.0, 12.0);
      canvas.saveLayer(
        paperRect,
        Paint()
          ..colorFilter = ColorFilter.mode(
            layer.effects.strokeColor,
            BlendMode.srcIn,
          ),
      );
      for (final offset in [
        Offset(-r, 0),
        Offset(r, 0),
        Offset(0, -r),
        Offset(0, r),
        Offset(-r * 0.7, -r * 0.7),
        Offset(r * 0.7, -r * 0.7),
        Offset(-r * 0.7, r * 0.7),
        Offset(r * 0.7, r * 0.7),
      ]) {
        canvas.save();
        canvas.translate(offset.dx, offset.dy);
        _paintLayerContents(canvas, layer, paperRect);
        canvas.restore();
      }
      canvas.restore();
    }
    _paintLayerContents(canvas, layer, paperRect);

    if (layer.hasMask && layer.maskEnabled) {
      canvas.saveLayer(paperRect, Paint()..blendMode = BlendMode.dstIn);
      // Base alpha: visible everywhere unless inverted.
      canvas.drawRect(
        paperRect,
        Paint()
          ..color = layer.maskInverted
              ? const Color(0x00000000)
              : const Color(0xFFFFFFFF),
      );
      for (final ms in layer.maskStrokes) {
        final luminance =
            0.2126 * ms.color.r + 0.7152 * ms.color.g + 0.0722 * ms.color.b;
        final reveals = !ms.isEraser && luminance > 0.5;
        final maskStroke = ms.copyWith(
          color: const Color(0xFFFFFFFF),
          blendMode: reveals ? BlendMode.srcOver : BlendMode.dstOut,
          isEraser: false,
        );
        DrawingPaperRenderer.paintStudioStroke(
          canvas,
          maskStroke,
          paperColor: const Color(0x00000000),
          layerOpacity: 1.0,
        );
      }
      canvas.restore();
    }

    canvas.restore();
  }

  void _paintLayerContents(Canvas canvas, DrawingLayer layer, Rect paperRect) {
    final op = layer.opacity.clamp(0.0, 1.0).toDouble();
    for (final grad in layer.gradients) {
      _paintGradientFill(canvas, grad, paperRect, layerOpacity: op);
    }
    if (!layer.alphaLocked || layer.strokes.length <= 1) {
      for (final stroke in layer.strokes) {
        _paintStroke(canvas, stroke, op);
      }
      return;
    }
    // Alpha-locked: paint initial base stroke, then restrict subsequent strokes
    // strictly inside existing opaque pixels via srcATop.
    _paintStroke(canvas, layer.strokes.first, op);
    for (int i = 1; i < layer.strokes.length; i++) {
      canvas.saveLayer(paperRect, Paint()..blendMode = BlendMode.srcATop);
      _paintStroke(canvas, layer.strokes[i], op);
      canvas.restore();
    }
  }

  void _paintGradientFill(
    Canvas canvas,
    StudioGradientFill grad,
    Rect paperRect, {
    double layerOpacity = 1.0,
  }) {
    final alpha = (grad.opacity * layerOpacity).clamp(0.0, 1.0);
    if (alpha <= 0.001) return;
    final c0 = grad.startColor.withValues(alpha: grad.startColor.a * alpha);
    final c1 = grad.endColor.withValues(alpha: grad.endColor.a * alpha);
    final shader = grad.isRadial
        ? ui.Gradient.radial(
            grad.start,
            max(1.0, (grad.end - grad.start).distance),
            [c0, c1],
          )
        : ui.Gradient.linear(grad.start, grad.end, [c0, c1]);
    canvas.drawRect(
      paperRect,
      Paint()
        ..shader = shader
        ..blendMode = grad.blendMode,
    );
  }

  void _paintTransformCage(Canvas canvas, List<Offset> pts, bool isMesh) {
    final strokePaint = Paint()
      ..color = const Color(0xFF2563EB)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5 / zoom;
    final handleFill = Paint()..color = const Color(0xFFFFFFFF);
    final handleRadius = 5.5 / zoom;

    if (isMesh && pts.length == 9) {
      // 3x3 mesh grid lines
      for (int r = 0; r < 3; r++) {
        canvas.drawLine(pts[r * 3], pts[r * 3 + 1], strokePaint);
        canvas.drawLine(pts[r * 3 + 1], pts[r * 3 + 2], strokePaint);
      }
      for (int c = 0; c < 3; c++) {
        canvas.drawLine(pts[c], pts[c + 3], strokePaint);
        canvas.drawLine(pts[c + 3], pts[c + 6], strokePaint);
      }
    } else if (pts.length >= 4) {
      final path = Path()
        ..moveTo(pts[0].dx, pts[0].dy)
        ..lineTo(pts[1].dx, pts[1].dy)
        ..lineTo(pts[2].dx, pts[2].dy)
        ..lineTo(pts[3].dx, pts[3].dy)
        ..close();
      canvas.drawPath(path, strokePaint);
    }

    for (final pt in pts) {
      canvas.drawCircle(pt, handleRadius, handleFill);
      canvas.drawCircle(pt, handleRadius, strokePaint);
    }
  }

  void _paintStroke(Canvas canvas, DrawingStroke stroke, double layerOpacity) {
    if (stroke.points.isEmpty) return;

    if (stroke.toneType != ScreenToneType.none &&
        stroke.brush != StudioBrushCategory.screentoneBrush &&
        stroke.points.length >= 2) {
      final path = Path()..moveTo(stroke.points.first.x, stroke.points.first.y);
      for (int i = 0; i < stroke.points.length - 1; i++) {
        final p0 = stroke.points[i];
        final p1 = stroke.points[i + 1];
        path.quadraticBezierTo(
          p0.x,
          p0.y,
          (p0.x + p1.x) / 2,
          (p0.y + p1.y) / 2,
        );
      }
      path.lineTo(stroke.points.last.x, stroke.points.last.y);
      _paintScreenToneArea(
        canvas,
        path,
        stroke.toneType,
        stroke.toneFrequency,
        stroke.toneAngle,
        stroke.color.withValues(alpha: stroke.opacity * layerOpacity),
      );
      return;
    }

    DrawingPaperRenderer.paintStudioStroke(
      canvas,
      stroke,
      paperColor: payload.paperColor,
      layerOpacity: layerOpacity,
    );
  }

  void _paintScreenToneArea(
    Canvas canvas,
    Path path,
    ScreenToneType toneType,
    double freq,
    double angle,
    Color toneColor,
  ) {
    canvas.save();
    canvas.clipPath(path);

    final tonePaint = Paint()
      ..color = toneColor.withValues(alpha: 0.6)
      ..style = PaintingStyle.fill;

    final bounds = path.getBounds();
    final step = (100.0 / freq).clamp(4.0, 40.0);

    for (double x = bounds.left; x < bounds.right; x += step) {
      for (double y = bounds.top; y < bounds.bottom; y += step) {
        if (toneType == ScreenToneType.dot) {
          canvas.drawCircle(Offset(x, y), step * 0.25, tonePaint);
        } else if (toneType == ScreenToneType.line) {
          canvas.drawLine(
            Offset(x, y),
            Offset(x + step * 0.8, y + step * 0.8),
            tonePaint
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.5,
          );
        } else if (toneType == ScreenToneType.cross) {
          canvas.drawLine(
            Offset(x - 2, y - 2),
            Offset(x + 2, y + 2),
            tonePaint
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.2,
          );
          canvas.drawLine(
            Offset(x + 2, y - 2),
            Offset(x - 2, y + 2),
            tonePaint
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.2,
          );
        }
      }
    }
    canvas.restore();
  }

  void _paintGridOverlay(Canvas canvas, Rect paperRect) {
    final gridPaint = Paint()
      ..color = const Color(0xFF64748B).withValues(alpha: 0.2)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0 / zoom;

    const step = 50.0;
    for (double x = paperRect.left; x <= paperRect.right; x += step) {
      canvas.drawLine(
        Offset(x, paperRect.top),
        Offset(x, paperRect.bottom),
        gridPaint,
      );
    }
    for (double y = paperRect.top; y <= paperRect.bottom; y += step) {
      canvas.drawLine(
        Offset(paperRect.left, y),
        Offset(paperRect.right, y),
        gridPaint,
      );
    }
  }

  void _paintPixelGridOverlay(Canvas canvas, Rect paperRect) {
    final pxPaint = Paint()
      ..color = const Color(0xFF38BDF8).withValues(alpha: 0.25)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.5 / zoom;

    const step = 10.0;
    for (double x = paperRect.left; x <= paperRect.right; x += step * 4) {
      canvas.drawLine(
        Offset(x, paperRect.top),
        Offset(x, paperRect.bottom),
        pxPaint,
      );
    }
    for (double y = paperRect.top; y <= paperRect.bottom; y += step * 4) {
      canvas.drawLine(
        Offset(paperRect.left, y),
        Offset(paperRect.right, y),
        pxPaint,
      );
    }
  }

  void _paintPaperTexture(Canvas canvas, Rect paperRect) {
    if (payload.paperTexture == PaperTextureType.none) return;

    final texturePaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.03)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    // Fast noise hatch pattern
    const step = 8.0;
    for (double x = paperRect.left; x < paperRect.right; x += step) {
      canvas.drawLine(
        Offset(x, paperRect.top),
        Offset(x + step * 2, paperRect.bottom),
        texturePaint,
      );
    }
  }

  void _paintMangaBleedGuidelines(Canvas canvas, Rect paperRect) {
    final margin = paperRect.width * 0.06;
    final liveRect = Rect.fromLTWH(
      paperRect.left + margin,
      paperRect.top + margin,
      paperRect.width - margin * 2,
      paperRect.height - margin * 2,
    );

    final guidePaint = Paint()
      ..color = const Color(0xFF38BDF8).withValues(alpha: 0.45)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2 / zoom;

    canvas.drawRect(liveRect, guidePaint);

    // Center crop tick marks
    final midX = paperRect.center.dx;
    final midY = paperRect.center.dy;
    canvas.drawLine(
      Offset(midX, paperRect.top - 10),
      Offset(midX, paperRect.top + 10),
      guidePaint,
    );
    canvas.drawLine(
      Offset(midX, paperRect.bottom - 10),
      Offset(midX, paperRect.bottom + 10),
      guidePaint,
    );
    canvas.drawLine(
      Offset(paperRect.left - 10, midY),
      Offset(paperRect.left + 10, midY),
      guidePaint,
    );
    canvas.drawLine(
      Offset(paperRect.right - 10, midY),
      Offset(paperRect.right + 10, midY),
      guidePaint,
    );
  }

  void _paintMangaPanelsAndBalloons(Canvas canvas, MangaStructure structure) {
    for (final panel in structure.panels) {
      canvas.drawRect(
        panel.rect,
        Paint()
          ..color = panel.borderColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = panel.borderWidth,
      );
    }

    for (final b in structure.balloons) {
      final balloonRect = Rect.fromLTWH(
        b.position.dx,
        b.position.dy,
        b.size.width,
        b.size.height,
      );
      final rrect = RRect.fromRectAndRadius(
        balloonRect,
        Radius.circular(b.size.width * 0.35),
      );

      canvas.drawRRect(rrect, Paint()..color = b.balloonColor);
      canvas.drawRRect(
        rrect,
        Paint()
          ..color = b.borderColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = b.borderWidth,
      );

      // Tail
      final tailPath = Path()
        ..moveTo(balloonRect.center.dx - 8, balloonRect.bottom - 2)
        ..lineTo(b.tailTarget.dx, b.tailTarget.dy)
        ..lineTo(balloonRect.center.dx + 8, balloonRect.bottom - 2)
        ..close();
      canvas.drawPath(tailPath, Paint()..color = b.balloonColor);
      canvas.drawPath(
        tailPath,
        Paint()
          ..color = b.borderColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = b.borderWidth,
      );

      // Text inside balloon
      final textSpan = TextSpan(
        text: b.text,
        style: TextStyle(
          color: b.textColor,
          fontSize: b.fontSize,
          fontWeight: FontWeight.bold,
        ),
      );
      final tp = TextPainter(
        text: textSpan,
        textDirection: TextDirection.ltr,
        textAlign: TextAlign.center,
      )..layout(maxWidth: b.size.width - 16);
      tp.paint(
        canvas,
        Offset(
          balloonRect.center.dx - tp.width / 2,
          balloonRect.center.dy - tp.height / 2,
        ),
      );
    }
  }

  void _paintRulers(Canvas canvas, Rect paperRect) {
    for (final r in rulers) {
      if (!r.active || !r.visible) continue;
      final rulerPaint = Paint()
        ..color = const Color(0xFFF59E0B).withValues(alpha: 0.75)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5 / zoom;

      switch (r.type) {
        case RulerType.straight:
          canvas.drawLine(r.origin, r.target, rulerPaint);
          break;
        case RulerType.circular:
          canvas.drawCircle(r.origin, r.radius, rulerPaint);
          break;
        case RulerType.radialFocus:
          for (int i = 0; i < 16; i++) {
            final angle = (i / 16) * 2 * pi;
            final endX = r.origin.dx + cos(angle) * paperRect.width;
            final endY = r.origin.dy + sin(angle) * paperRect.height;
            canvas.drawLine(r.origin, Offset(endX, endY), rulerPaint);
          }
          break;
        case RulerType.symmetryMirror:
          canvas.drawLine(
            Offset(paperRect.center.dx, paperRect.top),
            Offset(paperRect.center.dx, paperRect.bottom),
            rulerPaint..strokeWidth = 2.0 / zoom,
          );
          break;
        case RulerType.perspective1Point:
        case RulerType.perspective2Point:
        case RulerType.perspective3Point:
          for (final vp in r.vanishingPoints) {
            canvas.drawCircle(
              vp,
              6.0 / zoom,
              Paint()..color = const Color(0xFFEF4444),
            );
            for (int k = -5; k <= 5; k++) {
              canvas.drawLine(
                vp,
                Offset(paperRect.left + k * 100, paperRect.bottom),
                rulerPaint,
              );
            }
          }
          break;
      }
    }
  }

  void _paintFreeTransformHandles(Canvas canvas, Rect bounds) {
    final strokeW = 1.5 / zoom;
    final handleSize = 8.0 / zoom;
    final stemLen = 22.0 / zoom;
    final linePaint = Paint()
      ..color = const Color(0xFF2563EB)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeW;
    final fillPaint = Paint()..color = const Color(0xFFFFFFFF);
    canvas.drawRect(bounds, linePaint);

    // Top rotation stem + knob
    final topMid = bounds.topCenter;
    final rotKnob = Offset(topMid.dx, topMid.dy - stemLen);
    canvas.drawLine(topMid, rotKnob, linePaint);
    canvas.drawCircle(rotKnob, handleSize * 0.55, fillPaint);
    canvas.drawCircle(rotKnob, handleSize * 0.55, linePaint);

    // 4 corner + 4 edge midpoint handles
    final handles = <Offset>[
      bounds.topLeft,
      bounds.topCenter,
      bounds.topRight,
      bounds.centerRight,
      bounds.bottomRight,
      bounds.bottomCenter,
      bounds.bottomLeft,
      bounds.centerLeft,
    ];
    for (final h in handles) {
      final rect = Rect.fromCenter(
        center: h,
        width: handleSize,
        height: handleSize,
      );
      canvas.drawRect(rect, fillPaint);
      canvas.drawRect(rect, linePaint);
    }
  }

  void _paintSelectionOverlay(
    Canvas canvas,
    SelectionMask mask,
    Rect paperRect,
  ) {
    final antsPaint = Paint()
      ..color = const Color(0xFF3B82F6)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5 / zoom;

    if (mask.boundingBox != null) {
      canvas.drawRect(mask.boundingBox!, antsPaint);
    } else if (mask.outlinePoints.isNotEmpty) {
      final p = Path()
        ..moveTo(mask.outlinePoints.first.dx, mask.outlinePoints.first.dy);
      for (int i = 1; i < mask.outlinePoints.length; i++) {
        p.lineTo(mask.outlinePoints[i].dx, mask.outlinePoints[i].dy);
      }
      p.close();
      canvas.drawPath(p, antsPaint);
    }
  }

  @override
  bool shouldRepaint(covariant StudioCanvasPainter oldDelegate) =>
      !identical(oldDelegate.payload, payload) ||
      !identical(oldDelegate.rasterImage, rasterImage) ||
      oldDelegate.rasterImageScale != rasterImageScale ||
      oldDelegate.activePoints.length != activePoints.length ||
      (activePoints.isNotEmpty &&
          (oldDelegate.activePoints.isEmpty ||
              oldDelegate.activePoints.last != activePoints.last)) ||
      oldDelegate.activeStrokeId != activeStrokeId ||
      oldDelegate.activeBrush != activeBrush ||
      oldDelegate.activeEngineConfig != activeEngineConfig ||
      oldDelegate.activeColor != activeColor ||
      oldDelegate.activeSize != activeSize ||
      oldDelegate.activeOpacity != activeOpacity ||
      oldDelegate.isEraser != isEraser ||
      oldDelegate.selection != selection ||
      oldDelegate.selectedItems != selectedItems ||
      oldDelegate.itemMarquee != itemMarquee ||
      oldDelegate.rulers != rulers ||
      oldDelegate.zoom != zoom ||
      oldDelegate.rotation != rotation ||
      oldDelegate.pan != pan ||
      oldDelegate.activeLayerIndex != activeLayerIndex ||
      oldDelegate.freeTransformBounds != freeTransformBounds;
}
