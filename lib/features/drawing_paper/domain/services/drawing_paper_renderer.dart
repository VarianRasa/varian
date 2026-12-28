import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/features/drawing_paper/domain/models/brush_engine_config.dart';
import 'package:varian/features/drawing_paper/domain/models/krita_brush_catalog.dart';
import 'package:varian/features/drawing_paper/domain/models/manga_frame.dart';
import 'package:varian/features/drawing_paper/domain/models/raster_edit_operation.dart';
import 'package:varian/features/drawing_paper/domain/models/selection_mask.dart';

import 'adjustment_filter_service.dart';
import 'brush_engines/native_bridge/native_engine_renderer.dart';
import 'brush_engines/unified_brush_engine.dart';
import 'krita_brush_engine.dart';
import 'layer_compositor_service.dart';
import 'raster_asset_store_contract.dart';
import 'raster_canvas_engine.dart';
import 'studio_filter_service.dart';

/// Composes Drawing Paper content for previews, thumbnails, and exports.
///
/// The payload remains the editable source. Raster surfaces and PNGs produced
/// here are derived output and may be rebuilt when a cache is unavailable.
class DrawingPaperRenderer {
  static const double defaultPreviewMaxDimension = 1024.0;
  static const double _legacyPageGap = 32.0;

  /// Returns the root paper and all embedded papers in one workspace space.
  ///
  /// Embedded payloads remain page-local so raster operations do not cross a
  /// tile boundary. Legacy pages created with the old 32px gap are normalized
  /// only when their coordinates exactly match that old lattice.
  static List<DrawingPaperPage> workspacePages(DrawingPaperPayload payload) {
    final pages = <DrawingPaperPage>[
      DrawingPaperPage(
        id: 'root-page',
        position: Offset.zero,
        payload: payload.copyWith(studioPages: const []),
      ),
      ...payload.studioPages.map(
        (page) => page.copyWith(
          payload: page.payload.copyWith(studioPages: const []),
        ),
      ),
    ];

    return pages
        .map(
          (page) => page.copyWith(
            position: page.id == 'root-page'
                ? Offset.zero
                : _normalizeLegacyPagePosition(page),
          ),
        )
        .toList();
  }

  static Rect workspaceBounds(DrawingPaperPayload payload) =>
      workspaceBoundsForPages(workspacePages(payload));

  static Rect workspaceBoundsForPages(Iterable<DrawingPaperPage> pages) {
    Rect? bounds;
    for (final page in pages) {
      final pageBounds = Rect.fromLTWH(
        page.position.dx,
        page.position.dy,
        page.payload.pixelWidth,
        page.payload.pixelHeight,
      );
      bounds = bounds == null ? pageBounds : bounds.expandToInclude(pageBounds);
    }
    return bounds ?? Rect.zero;
  }

  /// Maps updated workspace bounds into the canvas-node space used by the
  /// original workspace bounds and node rectangle.
  static Rect mapWorkspaceBoundsToCanvas({
    required Rect originalWorkspaceBounds,
    required Rect updatedWorkspaceBounds,
    required Rect canvasBounds,
  }) {
    final scaleX =
        canvasBounds.width / math.max(1.0, originalWorkspaceBounds.width);
    final scaleY =
        canvasBounds.height / math.max(1.0, originalWorkspaceBounds.height);
    return Rect.fromLTWH(
      canvasBounds.left +
          (updatedWorkspaceBounds.left - originalWorkspaceBounds.left) * scaleX,
      canvasBounds.top +
          (updatedWorkspaceBounds.top - originalWorkspaceBounds.top) * scaleY,
      updatedWorkspaceBounds.width * scaleX,
      updatedWorkspaceBounds.height * scaleY,
    );
  }

  static Offset _normalizeLegacyPagePosition(DrawingPaperPage page) {
    double normalize(double value, double size) {
      if (size <= 0 || value.abs() < 0.5) return value;
      final legacyStep = size + _legacyPageGap;
      final index = (value / legacyStep).round();
      if (index == 0) return value;
      final expected = index * legacyStep;
      return (value - expected).abs() <= 0.5 ? index * size : value;
    }

    return Offset(
      normalize(page.position.dx, page.payload.pixelWidth),
      normalize(page.position.dy, page.payload.pixelHeight),
    );
  }

  static ({RasterSurface surface, double scale}) buildWorkspacePreview(
    DrawingPaperPayload payload, {
    double? maxDimension = defaultPreviewMaxDimension,
  }) {
    final bounds = workspaceBounds(payload);
    final preview = _workspacePreviewSurface(payload, bounds, maxDimension);
    for (final page in workspacePages(payload)) {
      final pagePreview = buildRasterPreview(
        page.payload,
        scale: preview.scale,
      );
      _copyPageToWorkspace(preview, bounds, page, pagePreview.surface);
    }
    return preview;
  }

  static Future<({RasterSurface surface, double scale})>
  _buildRenderedWorkspacePreview(
    DrawingPaperPayload payload, {
    double? maxDimension = defaultPreviewMaxDimension,
    RasterAssetStore? assetStore,
  }) async {
    final bounds = workspaceBounds(payload);
    final preview = _workspacePreviewSurface(payload, bounds, maxDimension);
    for (final page in workspacePages(payload)) {
      final pagePreview = await buildRenderedRasterPreview(
        page.payload,
        scale: preview.scale,
        assetStore: assetStore,
      );
      _copyPageToWorkspace(preview, bounds, page, pagePreview.surface);
    }
    return preview;
  }

  static ({RasterSurface surface, double scale}) _workspacePreviewSurface(
    DrawingPaperPayload payload,
    Rect bounds,
    double? maxDimension,
  ) {
    final largestDimension = math.max(bounds.width, bounds.height);
    final resolvedScale =
        maxDimension != null && largestDimension > maxDimension
        ? maxDimension / largestDimension
        : 1.0;
    final scale = resolvedScale.isFinite && resolvedScale > 0
        ? resolvedScale
        : 1.0;
    final surface = RasterSurface.solid(
      math.max(1, (bounds.width * scale).round()),
      math.max(1, (bounds.height * scale).round()),
      payload.paperColor,
    );

    return (surface: surface, scale: scale);
  }

  static void _copyPageToWorkspace(
    ({RasterSurface surface, double scale}) preview,
    Rect bounds,
    DrawingPaperPage page,
    RasterSurface pageSurface,
  ) {
    final offsetX = ((page.position.dx - bounds.left) * preview.scale).round();
    final offsetY = ((page.position.dy - bounds.top) * preview.scale).round();
    for (int y = 0; y < pageSurface.height; y++) {
      for (int x = 0; x < pageSurface.width; x++) {
        preview.surface.setColor(
          offsetX + x,
          offsetY + y,
          pageSurface.colorAt(x, y),
        );
      }
    }
  }

  static void paintWorkspaceOverlays(
    Canvas canvas,
    DrawingPaperPayload payload, {
    Rect? bounds,
    double scale = 1.0,
  }) {
    final workspace = bounds ?? workspaceBounds(payload);
    for (final page in workspacePages(payload)) {
      canvas.save();
      canvas.translate(
        (page.position.dx - workspace.left) * scale,
        (page.position.dy - workspace.top) * scale,
      );
      canvas.clipRect(
        Rect.fromLTWH(
          0,
          0,
          page.payload.pixelWidth * scale,
          page.payload.pixelHeight * scale,
        ),
      );
      paintOverlays(canvas, page.payload, scaleX: scale, scaleY: scale);
      canvas.restore();
    }
  }

  /// Paints the vector portion of a complete workspace into the caller's
  /// node-sized canvas. Raster operations stay in the page preview path.
  static void paintWorkspaceVectorContent(
    Canvas canvas,
    DrawingPaperPayload payload, {
    required Rect bounds,
    required double scaleX,
    required double scaleY,
  }) {
    canvas.save();
    canvas.translate(-bounds.left * scaleX, -bounds.top * scaleY);
    canvas.scale(scaleX, scaleY);
    for (final page in workspacePages(payload)) {
      canvas.save();
      canvas.translate(page.position.dx, page.position.dy);
      final pageRect = Rect.fromLTWH(
        0,
        0,
        page.payload.pixelWidth,
        page.payload.pixelHeight,
      );
      canvas.drawRect(pageRect, Paint()..color = page.payload.paperColor);
      canvas.clipRect(pageRect);
      for (int i = page.payload.layers.length - 1; i >= 0; i--) {
        final layer = page.payload.layers[i];
        if (!_isLayerVisible(page.payload, layer) ||
            layer.type == LayerType.folder) {
          continue;
        }
        for (final stroke in layer.strokes) {
          _paintVectorStroke(canvas, stroke, layer.opacity, page.payload);
        }
      }
      paintOverlays(canvas, page.payload);
      canvas.restore();
    }
    canvas.restore();
  }

  static void _paintVectorStroke(
    Canvas canvas,
    DrawingStroke stroke,
    double layerOpacity,
    DrawingPaperPayload payload,
  ) {
    paintStudioStroke(
      canvas,
      stroke,
      paperColor: payload.paperColor,
      layerOpacity: layerOpacity,
    );
  }

  /// Renders a [DrawingStroke] with authentic per-brush geometry, taper, grain,
  /// wash, or halftone characteristics. Shared by both committed layers
  /// ([DrawingPaperRenderer]) and live drawing preview ([StudioCanvasPainter]).
  static void paintStudioStroke(
    Canvas canvas,
    DrawingStroke stroke, {
    required Color paperColor,
    required double layerOpacity,
  }) {
    if (stroke.points.isEmpty) return;

    final config = BrushStudioConfig.fromStoredStroke(stroke.engineConfigJson);
    if (config != null) {
      UnifiedBrushEngine.paintStroke(
        canvas,
        stroke,
        config,
        paperColor: paperColor,
        layerOpacity: layerOpacity,
      );
      return;
    }

    final clampedLayerOpacity = layerOpacity.clamp(0.0, 1.0).toDouble();
    final baseAlpha = (stroke.opacity * clampedLayerOpacity)
        .clamp(0.0, 1.0)
        .toDouble();
    final baseColor = stroke.isEraser
        ? paperColor
        : stroke.color.withValues(alpha: baseAlpha);
    final size = math.max(1.0, stroke.size);

    if (stroke.brush == StudioBrushCategory.bucketFill ||
        stroke.brush == StudioBrushCategory.lassoFill) {
      if (stroke.points.length < 2) return;
      final fill = Path()..moveTo(stroke.points.first.x, stroke.points.first.y);
      for (int i = 1; i < stroke.points.length; i++) {
        fill.lineTo(stroke.points[i].x, stroke.points[i].y);
      }
      fill.close();
      canvas.drawPath(
        fill,
        Paint()
          ..isAntiAlias = true
          ..color = baseColor
          ..style = PaintingStyle.fill
          ..blendMode = stroke.blendMode,
      );
      return;
    }

    // Handle single-point tap/dot cleanly.
    final isSingleDot =
        stroke.points.length == 1 ||
        stroke.points.every(
          (p) => (p.offset - stroke.points.first.offset).distance < 0.5,
        );
    if (isSingleDot) {
      if (stroke.isEraser) {
        final soft =
            stroke.brush == StudioBrushCategory.eraserSoft ||
            stroke.brush == StudioBrushCategory.eraserKneaded;
        canvas.drawCircle(
          stroke.points.first.offset,
          size / 2.0,
          Paint()
            ..isAntiAlias = true
            ..color = paperColor
            ..style = PaintingStyle.fill
            ..blendMode = stroke.blendMode
            ..maskFilter = soft
                ? MaskFilter.blur(
                    BlurStyle.normal,
                    (size * 0.45).clamp(1.5, 36.0).toDouble(),
                  )
                : null,
        );
      } else {
        KritaBrushEngine.paintDot(
          canvas,
          center: stroke.points.first.offset,
          brush: stroke.brush,
          color: baseColor,
          size: size,
          blendMode: stroke.blendMode,
        );
      }
      return;
    }

    // Build smooth quadratic Bezier path through midpoints.
    final path = Path()..moveTo(stroke.points.first.x, stroke.points.first.y);
    if (stroke.points.length == 2) {
      path.lineTo(stroke.points.last.x, stroke.points.last.y);
    } else {
      for (int i = 0; i < stroke.points.length - 1; i++) {
        final p0 = stroke.points[i];
        final p1 = stroke.points[i + 1];
        final midX = (p0.x + p1.x) / 2.0;
        final midY = (p0.y + p1.y) / 2.0;
        path.quadraticBezierTo(p0.x, p0.y, midX, midY);
      }
      path.lineTo(stroke.points.last.x, stroke.points.last.y);
    }

    if (stroke.isEraser) {
      final soft =
          stroke.brush == StudioBrushCategory.eraserSoft ||
          stroke.brush == StudioBrushCategory.eraserKneaded;
      final erasePaint = Paint()
        ..isAntiAlias = true
        ..color = paperColor
        ..strokeWidth = stroke.brush == StudioBrushCategory.eraserSoft
            ? size * 1.35
            : size
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke
        ..blendMode = stroke.blendMode;
      if (soft) {
        erasePaint.maskFilter = MaskFilter.blur(
          BlurStyle.normal,
          (size * 0.45).clamp(1.5, 36.0).toDouble(),
        );
      }
      canvas.drawPath(path, erasePaint);
      return;
    }

    KritaBrushEngine.paintPath(
      canvas,
      path,
      brush: stroke.brush,
      color: baseColor,
      strokeWidth: size,
      blendMode: stroke.blendMode,
    );
  }

  static void _applyAdjustmentLayer(RasterSurface surface, DrawingLayer layer) {
    final filterType = layer.adjustmentFilter;
    if (filterType == null || layer.opacity <= 0.0) return;
    if (filterType == AdjustmentFilterType.gaussianBlur) {
      final sigma = ((layer.adjustmentParams['sigma'] ?? 4.0) * layer.opacity)
          .clamp(0.5, 18.0);
      final blurred = StudioFilterService.apply(
        surface,
        StudioRasterFilterKind.gaussianBlur,
        radius: sigma,
      );
      surface.pixels.setAll(0, blurred.pixels);
    } else if (filterType == AdjustmentFilterType.gradientMap) {
      AdjustmentFilterService.applyGradientMapToRgbaBytes(
        surface.pixels,
        presetIndex: (layer.adjustmentParams['preset'] ?? 0.0).round(),
        strength: ((layer.adjustmentParams['amount'] ?? 1.0) * layer.opacity)
            .clamp(0.0, 1.0),
      );
    } else {
      final matrix = AdjustmentFilterService.matrixFor(
        filterType,
        layer.adjustmentParams,
        strength: layer.opacity,
      );
      AdjustmentFilterService.applyMatrixToRgbaBytes(surface.pixels, matrix);
    }
  }

  static ({RasterSurface surface, double scale}) buildRasterPreview(
    DrawingPaperPayload payload, {
    double? maxDimension = defaultPreviewMaxDimension,
    double? scale,
    Map<String, RasterSurface>? layerBackingOverrides,
  }) {
    final largestDimension = math.max(payload.pixelWidth, payload.pixelHeight);
    final resolvedScale =
        scale ??
        (maxDimension != null && largestDimension > maxDimension
            ? maxDimension / largestDimension
            : 1.0);
    final previewScale = resolvedScale.isFinite && resolvedScale > 0
        ? resolvedScale
        : 1.0;
    final surface = RasterSurface.solid(
      math.max(1, (payload.pixelWidth * previewScale).round()),
      math.max(1, (payload.pixelHeight * previewScale).round()),
      payload.paperColor,
    );
    final engine = RasterCanvasEngine(surface);

    // Track the most recent non-clipped base layer alpha buffer so any
    // consecutive `clipToBelow` layers clip strictly to their base layer.
    RasterSurface? clipBaseSurface;

    for (int i = payload.layers.length - 1; i >= 0; i--) {
      final layer = payload.layers[i];
      if (!_isLayerVisible(payload, layer) || layer.type == LayerType.folder) {
        continue;
      }
      if (layer.type == LayerType.adjustment) {
        _applyAdjustmentLayer(surface, layer);
        continue;
      }

      final overrideSurface = layerBackingOverrides?[layer.id];
      final needsDedicatedLayer =
          overrideSurface != null ||
          layer.hasRasterBacking ||
          layer.blendMode != BlendMode.srcOver ||
          layer.clipToBelow ||
          layer.alphaLocked ||
          (layer.hasMask && layer.maskEnabled) ||
          layer.effects.isActive ||
          layer.gradients.isNotEmpty ||
          (layer.imageDataBase64?.isNotEmpty ?? false) ||
          // Keep base layer alpha buffer ready if the layer above clips to it.
          (i > 0 && payload.layers[i - 1].clipToBelow);

      if (needsDedicatedLayer) {
        final layerSurface = LayerCompositorService.renderLayerToSurface(
          layer,
          width: surface.width,
          height: surface.height,
          scale: previewScale,
          overrideBackingSurface: overrideSurface,
        );
        LayerCompositorService.compositeSurface(
          source: layerSurface,
          destination: surface,
          blendMode: layer.blendMode,
          opacity: layer.opacity,
          clipAlphaMask: layer.clipToBelow ? clipBaseSurface?.pixels : null,
        );
        if (!layer.clipToBelow) {
          clipBaseSurface = layerSurface;
        }
        continue;
      }

      clipBaseSurface = null;
      for (final stroke in layer.strokes) {
        final config = BrushStudioConfig.fromStoredStroke(
          stroke.engineConfigJson,
        );
        if (config != null) {
          final scaledStroke = stroke.copyWith(
            points: stroke.points
                .map(
                  (point) => point.copyWith(
                    x: point.x * previewScale,
                    y: point.y * previewScale,
                  ),
                )
                .toList(),
            size: stroke.size * previewScale,
          );
          UnifiedBrushEngine.rasterizeStroke(
            surface,
            scaledStroke,
            config,
            layerOpacity: layer.opacity,
          );
          continue;
        }
        engine.drawStroke(
          points: stroke.points
              .map((point) => point.offset * previewScale)
              .toList(),
          pressures: stroke.points.map((point) => point.pressure).toList(),
          color: stroke.color,
          size: stroke.size * previewScale,
          opacity: stroke.opacity * layer.opacity,
          eraser: stroke.isEraser,
          soft: KritaBrushCatalog.isSoftRasterBrush(stroke.brush),
          brush: stroke.brush,
        );
      }
    }

    _replayRasterOperations(payload, engine, previewScale);
    return (surface: surface, scale: previewScale);
  }

  static bool hasBrushStudioStrokes(DrawingPaperPayload payload) =>
      payload.layers.any(
        (layer) =>
            layer.strokes.any((stroke) => stroke.engineConfigJson != null),
      );

  static bool hasDurableRasterBacking(DrawingPaperPayload payload) =>
      payload.layers.any(
        (layer) => _isLayerVisible(payload, layer) && layer.hasRasterBacking,
      );

  static bool _pageRequiresRasterPipeline(DrawingPaperPayload payload) {
    if (payload.rasterOperations.isNotEmpty) return true;
    if (hasBrushStudioStrokes(payload)) return true;
    if (hasDurableRasterBacking(payload)) return true;
    for (final layer in payload.layers) {
      if (!_isLayerVisible(payload, layer) || layer.type == LayerType.folder) {
        continue;
      }
      if (layer.type == LayerType.adjustment ||
          layer.blendMode != BlendMode.srcOver ||
          layer.clipToBelow ||
          layer.alphaLocked ||
          (layer.hasMask && layer.maskEnabled) ||
          layer.effects.isActive ||
          layer.gradients.isNotEmpty ||
          (layer.imageDataBase64?.isNotEmpty ?? false)) {
        return true;
      }
    }
    return false;
  }

  /// Rasterizes native-rendered & pure-Dart brush content layer-by-layer with
  /// full compositing parity (`blendMode`, `clipToBelow`, `alphaLocked`,
  /// `hasMask`/`maskEnabled`, `effects`, `gradients`, embedded images, durable
  /// per-layer raster backings, and `LayerType.adjustment`) before replaying
  /// any legacy pixel operations.
  static Future<({RasterSurface surface, double scale})>
  buildRenderedRasterPreview(
    DrawingPaperPayload payload, {
    double? maxDimension = defaultPreviewMaxDimension,
    double? scale,
    Map<String, RasterSurface>? layerBackingOverrides,
    RasterAssetStore? assetStore,
  }) async {
    final needsStoreHydration =
        assetStore != null &&
        payload.layers.any(
          (layer) =>
              _isLayerVisible(payload, layer) &&
              (layerBackingOverrides?[layer.id] == null) &&
              (layer.rasterBackingBase64?.isEmpty ?? true) &&
              (layer.rasterBackingRef?.isNotEmpty ?? false),
        );
    if (!hasBrushStudioStrokes(payload) && !needsStoreHydration) {
      return buildRasterPreview(
        payload,
        maxDimension: maxDimension,
        scale: scale,
        layerBackingOverrides: layerBackingOverrides,
      );
    }

    final largest = math.max(payload.pixelWidth, payload.pixelHeight);
    final requestedScale =
        scale ??
        (maxDimension != null && largest > maxDimension
            ? maxDimension / largest
            : 1.0);
    final previewScale = requestedScale.isFinite && requestedScale > 0
        ? requestedScale
        : 1.0;
    final width = math.max(1, (payload.pixelWidth * previewScale).round());
    final height = math.max(1, (payload.pixelHeight * previewScale).round());
    final surface = RasterSurface.solid(width, height, payload.paperColor);

    RasterSurface? clipBaseSurface;

    for (int i = payload.layers.length - 1; i >= 0; i--) {
      final layer = payload.layers[i];
      if (!_isLayerVisible(payload, layer) || layer.type == LayerType.folder) {
        continue;
      }
      if (layer.type == LayerType.adjustment) {
        _applyAdjustmentLayer(surface, layer);
        continue;
      }

      final overrideSurface = layerBackingOverrides?[layer.id];
      Uint8List? hydratedBackingBytes;
      if (overrideSurface == null &&
          (layer.rasterBackingBase64?.isEmpty ?? true) &&
          (layer.rasterBackingRef?.isNotEmpty ?? false) &&
          assetStore != null) {
        try {
          hydratedBackingBytes = await assetStore.read(layer.rasterBackingRef!);
        } catch (_) {
          hydratedBackingBytes = null;
        }
      }

      final layerSurface = RasterSurface(width: width, height: height);
      final layerEngine = RasterCanvasEngine(layerSurface);

      // 0. Durable per-layer raster backing.
      final hasBacking = LayerCompositorService.paintRasterBacking(
        layerSurface,
        base64Data: layer.rasterBackingBase64,
        backingPngBytes: hydratedBackingBytes,
        overrideSurface: overrideSurface,
      );

      // 1. Embedded imported raster image.
      if (layer.imageDataBase64 != null && layer.imageDataBase64!.isNotEmpty) {
        LayerCompositorService.paintEmbeddedImage(
          layerSurface,
          layer.imageDataBase64!,
          layer.imageBounds,
          previewScale,
        );
      }

      // 2. Linear/Radial gradient fills.
      for (final grad in layer.gradients) {
        LayerCompositorService.paintGradientFill(
          layerSurface,
          grad,
          previewScale,
          alphaLocked: layer.alphaLocked,
        );
      }

      // 3. Strokes (native Rust/WASM/JS engines with Dart fallback, honoring Alpha Lock).
      final hasBaseContent =
          hasBacking ||
          (layer.imageDataBase64?.isNotEmpty ?? false) ||
          layer.gradients.isNotEmpty;
      for (int si = 0; si < layer.strokes.length; si++) {
        final stroke = layer.strokes[si];
        final clipToExistingAlpha =
            layer.alphaLocked && (si > 0 || hasBaseContent);
        final config = BrushStudioConfig.fromStoredStroke(
          stroke.engineConfigJson,
        );
        if (config != null) {
          final nativeResult =
              await NativeBrushEngineRenderer.renderStrokePixels(
                stroke: stroke,
                config: config,
                width: width,
                height: height,
                scale: previewScale,
              );
          if (nativeResult != null) {
            final nativeSurface = RasterSurface(
              width: nativeResult.width,
              height: nativeResult.height,
              pixels: nativeResult.rgba,
            );
            final strokeOpacity =
                (config.engine == BrushEngineKind.capycanvas ||
                    config.engine == BrushEngineKind.p5brush)
                ? 1.0
                : stroke.opacity.clamp(0.0, 1.0);
            LayerCompositorService.compositeSurface(
              source: nativeSurface,
              destination: layerSurface,
              blendMode: stroke.isEraser ? BlendMode.clear : config.blendMode,
              opacity: strokeOpacity,
              clipAlphaMask: clipToExistingAlpha ? layerSurface.pixels : null,
            );
            continue;
          }

          final target = clipToExistingAlpha
              ? RasterSurface(width: width, height: height)
              : layerSurface;
          final scaledStroke = stroke.copyWith(
            points: stroke.points
                .map(
                  (p) =>
                      p.copyWith(x: p.x * previewScale, y: p.y * previewScale),
                )
                .toList(growable: false),
            size: stroke.size * previewScale,
          );
          UnifiedBrushEngine.rasterizeStroke(
            target,
            scaledStroke,
            config,
            layerOpacity: 1.0,
          );
          if (clipToExistingAlpha) {
            LayerCompositorService.compositeSurface(
              source: target,
              destination: layerSurface,
              blendMode: stroke.isEraser ? BlendMode.clear : config.blendMode,
              opacity: 1.0,
              clipAlphaMask: layerSurface.pixels,
            );
          }
          continue;
        }

        final target = clipToExistingAlpha
            ? RasterSurface(width: width, height: height)
            : layerSurface;
        final strokeEngine = clipToExistingAlpha
            ? RasterCanvasEngine(target)
            : layerEngine;
        strokeEngine.drawStroke(
          points: stroke.points.map((p) => p.offset * previewScale).toList(),
          pressures: stroke.points.map((p) => p.pressure).toList(),
          color: stroke.color,
          size: stroke.size * previewScale,
          opacity: stroke.opacity,
          eraser: stroke.isEraser,
          soft: KritaBrushCatalog.isSoftRasterBrush(stroke.brush),
          brush: stroke.brush,
        );
        if (clipToExistingAlpha) {
          LayerCompositorService.compositeSurface(
            source: target,
            destination: layerSurface,
            blendMode: stroke.blendMode,
            opacity: 1.0,
            clipAlphaMask: layerSurface.pixels,
          );
        }
      }

      // 4 & 5. Non-destructive Layer Mask & Layer Effects.
      final finalLayerSurface = LayerCompositorService.applyMaskAndEffects(
        layerSurface,
        layer,
        scale: previewScale,
      );

      // 6. Composite layer onto document honoring blendMode, opacity & clipToBelow.
      LayerCompositorService.compositeSurface(
        source: finalLayerSurface,
        destination: surface,
        blendMode: layer.blendMode,
        opacity: layer.opacity,
        clipAlphaMask: layer.clipToBelow ? clipBaseSurface?.pixels : null,
      );
      if (!layer.clipToBelow) {
        clipBaseSurface = finalLayerSurface;
      }
    }

    _replayRasterOperations(payload, RasterCanvasEngine(surface), previewScale);
    return (surface: surface, scale: previewScale);
  }

  static void _replayRasterOperations(
    DrawingPaperPayload payload,
    RasterCanvasEngine engine,
    double previewScale,
  ) {
    SelectionMask? scaleSelection(SelectionMask? selection) {
      if (selection == null) return null;
      return selection.copyWith(
        outlinePoints: selection.outlinePoints
            .map((point) => point * previewScale)
            .toList(),
        boundingBox: selection.boundingBox == null
            ? null
            : Rect.fromLTWH(
                selection.boundingBox!.left * previewScale,
                selection.boundingBox!.top * previewScale,
                selection.boundingBox!.width * previewScale,
                selection.boundingBox!.height * previewScale,
              ),
      );
    }

    for (final operation in payload.rasterOperations) {
      if (operation.kind == RasterEditKind.liquify ||
          operation.kind == RasterEditKind.filter) {
        // Per-layer liquify & filter results are baked durably into
        // DrawingLayer.rasterBackingBase64 / rasterBackingRef.
        continue;
      }
      if (operation.layerId != null &&
          payload.layers.any(
            (layer) => layer.id == operation.layerId && layer.hasRasterBacking,
          )) {
        // Already baked into the layer's durable raster backing.
        continue;
      }
      final selection = scaleSelection(operation.selection);
      switch (operation.kind) {
        case RasterEditKind.bucketFill:
          engine.bucketFill(
            seedPoint: operation.seedPoint * previewScale,
            color: operation.color,
            tolerance: operation.tolerance,
            selection: selection,
          );
        case RasterEditKind.smudge:
          engine.smudge(
            points: operation.points
                .map((point) => point * previewScale)
                .toList(),
            radius: operation.radius * previewScale,
            strength: operation.strength,
            selection: selection,
          );
        case RasterEditKind.blur:
          engine.blur(
            points: operation.points
                .map((point) => point * previewScale)
                .toList(),
            radius: operation.radius * previewScale,
            strength: operation.strength,
            selection: selection,
          );
        case RasterEditKind.transform:
          final bounds = operation.bounds;
          if (bounds != null) {
            engine.transform(
              bounds: Rect.fromLTWH(
                bounds.left * previewScale,
                bounds.top * previewScale,
                bounds.width * previewScale,
                bounds.height * previewScale,
              ),
              translation: operation.translation * previewScale,
              scale: operation.scale,
              rotation: operation.rotation,
              flipH: operation.flipH,
              flipV: operation.flipV,
              selection: selection,
            );
          }
        case RasterEditKind.liquify:
        case RasterEditKind.filter:
          break;
      }
    }
  }

  /// Paints all persisted non-raster objects in payload coordinates.
  static void paintOverlays(
    Canvas canvas,
    DrawingPaperPayload payload, {
    double scaleX = 1.0,
    double scaleY = 1.0,
  }) {
    canvas.save();
    if (scaleX != 1.0 || scaleY != 1.0) canvas.scale(scaleX, scaleY);

    for (final layer in payload.layers.reversed) {
      if (!_isLayerVisible(payload, layer) || layer.type == LayerType.folder) {
        continue;
      }
      final opacity = layer.opacity.clamp(0.0, 1.0).toDouble();
      if (opacity <= 0.0) continue;

      canvas.saveLayer(
        null,
        Paint()
          ..blendMode = layer.blendMode
          ..color = Colors.white.withValues(alpha: opacity),
      );
      for (final shape in layer.shapes) {
        _paintShape(canvas, shape);
      }
      for (final text in layer.texts) {
        _paintText(canvas, text);
      }
      canvas.restore();
    }

    final structure = payload.mangaStructure;
    if (structure != null) _paintMangaStructure(canvas, structure);
    canvas.restore();
  }

  static Future<Uint8List?> renderPng(
    DrawingPaperPayload payload, {
    double? maxDimension = defaultPreviewMaxDimension,
    RasterAssetStore? assetStore,
  }) async {
    final hasEmbeddedPages = payload.studioPages.isNotEmpty;
    final hasAnyRasterPipeline = hasEmbeddedPages
        ? workspacePages(
            payload,
          ).any((page) => _pageRequiresRasterPipeline(page.payload))
        : _pageRequiresRasterPipeline(payload);

    if (!hasAnyRasterPipeline) {
      final bounds = hasEmbeddedPages
          ? workspaceBounds(payload)
          : Rect.fromLTWH(0, 0, payload.pixelWidth, payload.pixelHeight);
      final largestDimension = math.max(bounds.width, bounds.height);
      final scale = maxDimension != null && largestDimension > maxDimension
          ? maxDimension / largestDimension
          : 1.0;
      final outWidth = math.max(1, (bounds.width * scale).round());
      final outHeight = math.max(1, (bounds.height * scale).round());
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      paintWorkspaceVectorContent(
        canvas,
        payload,
        bounds: bounds,
        scaleX: scale,
        scaleY: scale,
      );
      final picture = recorder.endRecording();
      final image = await picture.toImage(outWidth, outHeight);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      picture.dispose();
      return bytes?.buffer.asUint8List();
    }

    final preview = hasEmbeddedPages
        ? await _buildRenderedWorkspacePreview(
            payload,
            maxDimension: maxDimension,
            assetStore: assetStore,
          )
        : await buildRenderedRasterPreview(
            payload,
            maxDimension: maxDimension,
            assetStore: assetStore,
          );
    final rasterImage = await _decodeSurface(preview.surface);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final outputRect = Rect.fromLTWH(
      0,
      0,
      preview.surface.width.toDouble(),
      preview.surface.height.toDouble(),
    );
    canvas.drawImageRect(
      rasterImage,
      Rect.fromLTWH(
        0,
        0,
        rasterImage.width.toDouble(),
        rasterImage.height.toDouble(),
      ),
      outputRect,
      Paint(),
    );
    if (hasEmbeddedPages) {
      paintWorkspaceOverlays(canvas, payload, scale: preview.scale);
    } else {
      paintOverlays(
        canvas,
        payload,
        scaleX: preview.scale,
        scaleY: preview.scale,
      );
    }
    final picture = recorder.endRecording();
    final image = await picture.toImage(
      preview.surface.width,
      preview.surface.height,
    );
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    rasterImage.dispose();
    image.dispose();
    picture.dispose();
    return bytes?.buffer.asUint8List();
  }

  static Future<ui.Image> _decodeSurface(RasterSurface surface) {
    final completer = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      Uint8List.fromList(surface.pixels),
      surface.width,
      surface.height,
      ui.PixelFormat.rgba8888,
      completer.complete,
    );
    return completer.future;
  }

  static bool _isLayerVisible(DrawingPaperPayload payload, DrawingLayer layer) {
    if (!layer.visible) return false;
    final visited = <String>{};
    var parentId = layer.parentFolderId;
    while (parentId != null && visited.add(parentId)) {
      final parent = payload.layers.firstWhere(
        (candidate) => candidate.id == parentId,
        orElse: () => const DrawingLayer(id: '', name: '', visible: false),
      );
      if (!parent.visible) return false;
      parentId = parent.parentFolderId;
    }
    return true;
  }

  static void _paintShape(Canvas canvas, VectorShapeObject shape) {
    final path = shape.toPath();
    final bounds = shape.bounds;
    if (bounds == null) return;
    canvas.save();
    if (shape.rotation != 0.0) {
      canvas.translate(bounds.center.dx, bounds.center.dy);
      canvas.rotate(shape.rotation);
      canvas.translate(-bounds.center.dx, -bounds.center.dy);
    }

    if (shape.toneType != ScreenToneType.none) {
      _paintScreenToneArea(
        canvas,
        path,
        shape.toneType,
        shape.toneFrequency,
        shape.toneAngle,
        shape.stroke,
      );
    } else if (shape.fill.a > 0) {
      canvas.drawPath(path, Paint()..color = shape.fill);
    }
    if (shape.stroke.a > 0 && shape.strokeWidth > 0) {
      canvas.drawPath(
        path,
        Paint()
          ..color = shape.stroke
          ..style = PaintingStyle.stroke
          ..strokeWidth = shape.strokeWidth,
      );
    }
    canvas.restore();
  }

  static void _paintText(Canvas canvas, TextObjectData text) {
    if (text.text.isEmpty) return;
    final style = TextStyle(
      color: text.color,
      fontFamily: text.fontFamily,
      fontSize: text.fontSize,
      fontWeight: text.fontWeight,
      decoration: text.hasDecoration ? TextDecoration.underline : null,
      decorationColor: text.decorationColor,
    );
    canvas.save();
    canvas.translate(text.x, text.y);
    final localCenter = Offset(
      text.width / 2,
      math.max(
            text.fontSize * 1.2,
            text.fontSize * text.text.split('\n').length * 1.2,
          ) /
          2,
    );
    if (text.rotation != 0.0) {
      canvas.translate(localCenter.dx, localCenter.dy);
      canvas.rotate(text.rotation);
      canvas.translate(-localCenter.dx, -localCenter.dy);
    }
    if (text.isVertical) {
      double y = 0;
      for (final character in text.text.split('')) {
        final painter = TextPainter(
          text: TextSpan(text: character, style: style),
          textDirection: TextDirection.ltr,
        )..layout();
        painter.paint(canvas, Offset(0, y));
        y += painter.height * 0.9;
      }
    } else {
      if (text.outlineWidth > 0 && text.outlineColor.a > 0) {
        final outlinePainter = TextPainter(
          text: TextSpan(
            text: text.text,
            style: style.copyWith(
              foreground: Paint()
                ..color = text.outlineColor
                ..style = PaintingStyle.stroke
                ..strokeWidth = text.outlineWidth,
            ),
          ),
          textDirection: TextDirection.ltr,
          textAlign: text.textAlign,
        )..layout(maxWidth: math.max(1.0, text.width));
        outlinePainter.paint(canvas, Offset.zero);
      }
      final painter = TextPainter(
        text: TextSpan(text: text.text, style: style),
        textDirection: TextDirection.ltr,
        textAlign: text.textAlign,
      )..layout(maxWidth: math.max(1.0, text.width));
      painter.paint(canvas, Offset.zero);
    }
    canvas.restore();
  }

  static void _paintMangaStructure(Canvas canvas, MangaStructure structure) {
    for (final panel in structure.panels) {
      canvas.save();
      canvas.translate(panel.rect.center.dx, panel.rect.center.dy);
      canvas.rotate(panel.rotation);
      canvas.translate(-panel.rect.center.dx, -panel.rect.center.dy);
      if (panel.backgroundColor.a > 0) {
        canvas.drawRect(panel.rect, Paint()..color = panel.backgroundColor);
      }
      canvas.drawRect(
        panel.rect,
        Paint()
          ..color = panel.borderColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = panel.borderWidth,
      );
      canvas.restore();
    }

    for (final balloon in structure.balloons) {
      _paintBalloon(canvas, balloon);
    }
  }

  static void _paintBalloon(Canvas canvas, SpeechBalloon balloon) {
    final rect = Rect.fromLTWH(
      balloon.position.dx,
      balloon.position.dy,
      balloon.size.width,
      balloon.size.height,
    );
    canvas.save();
    if (balloon.rotation != 0.0) {
      canvas.translate(rect.center.dx, rect.center.dy);
      canvas.rotate(balloon.rotation);
      canvas.translate(-rect.center.dx, -rect.center.dy);
    }
    final body = _balloonPath(balloon, rect);
    canvas.drawPath(body, Paint()..color = balloon.balloonColor);
    canvas.drawPath(
      body,
      Paint()
        ..color = balloon.borderColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = balloon.borderWidth,
    );

    final tailTarget = balloon.rotation == 0.0
        ? balloon.tailTarget
        : _rotate(balloon.tailTarget, rect.center, -balloon.rotation);
    final tail = Path()
      ..moveTo(rect.center.dx - 8, rect.bottom - 2)
      ..lineTo(tailTarget.dx, tailTarget.dy)
      ..lineTo(rect.center.dx + 8, rect.bottom - 2)
      ..close();
    canvas.drawPath(tail, Paint()..color = balloon.balloonColor);
    canvas.drawPath(
      tail,
      Paint()
        ..color = balloon.borderColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = balloon.borderWidth,
    );

    if (balloon.isVerticalText) {
      double y = rect.top + 8;
      for (final character in balloon.text.split('')) {
        final painter = TextPainter(
          text: TextSpan(
            text: character,
            style: TextStyle(
              color: balloon.textColor,
              fontSize: balloon.fontSize,
              fontWeight: FontWeight.bold,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        painter.paint(canvas, Offset(rect.center.dx - painter.width / 2, y));
        y += painter.height * 0.9;
      }
      canvas.restore();
      return;
    }

    final painter = TextPainter(
      text: TextSpan(
        text: balloon.text,
        style: TextStyle(
          color: balloon.textColor,
          fontSize: balloon.fontSize,
          fontWeight: FontWeight.bold,
        ),
      ),
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
    )..layout(maxWidth: math.max(1.0, rect.width - 16));
    painter.paint(
      canvas,
      Offset(
        rect.center.dx - painter.width / 2,
        rect.center.dy - painter.height / 2,
      ),
    );
    canvas.restore();
  }

  static Path _balloonPath(SpeechBalloon balloon, Rect rect) {
    final path = Path();
    switch (balloon.type) {
      case SpeechBalloonType.speechOval:
        path.addOval(rect);
        break;
      case SpeechBalloonType.thoughtCloud:
        path.addRRect(
          RRect.fromRectAndRadius(
            rect,
            Radius.circular(rect.shortestSide * 0.35),
          ),
        );
        break;
      case SpeechBalloonType.squareWhisper:
        path.addRRect(RRect.fromRectAndRadius(rect, const Radius.circular(4)));
        break;
      case SpeechBalloonType.shoutExplosion:
        final center = rect.center;
        final radius = rect.shortestSide / 2;
        const points = 16;
        for (int i = 0; i < points; i++) {
          final angle = -math.pi / 2 + i * 2 * math.pi / points;
          final currentRadius = i.isEven ? radius : radius * 0.72;
          final point = Offset(
            center.dx + math.cos(angle) * currentRadius,
            center.dy + math.sin(angle) * currentRadius,
          );
          if (i == 0) {
            path.moveTo(point.dx, point.dy);
          } else {
            path.lineTo(point.dx, point.dy);
          }
        }
        path.close();
        break;
    }
    return path;
  }

  static void _paintScreenToneArea(
    Canvas canvas,
    Path path,
    ScreenToneType toneType,
    double frequency,
    double angle,
    Color color,
  ) {
    canvas.save();
    canvas.clipPath(path);
    final bounds = path.getBounds();
    final step = (100.0 / math.max(1.0, frequency)).clamp(4.0, 40.0);
    final tonePaint = Paint()
      ..color = color.withValues(alpha: color.a * 0.6)
      ..style = PaintingStyle.fill;
    final radians = angle * math.pi / 180.0;
    canvas.translate(bounds.center.dx, bounds.center.dy);
    canvas.rotate(radians);
    canvas.translate(-bounds.center.dx, -bounds.center.dy);

    for (
      double x = bounds.left - bounds.height;
      x < bounds.right + bounds.height;
      x += step
    ) {
      for (
        double y = bounds.top - bounds.width;
        y < bounds.bottom + bounds.width;
        y += step
      ) {
        final point = Offset(x, y);
        switch (toneType) {
          case ScreenToneType.dot:
            canvas.drawCircle(point, step * 0.25, tonePaint);
            break;
          case ScreenToneType.line:
          case ScreenToneType.wave:
            canvas.drawLine(
              point,
              Offset(x + step * 0.8, y + step * 0.8),
              tonePaint
                ..style = PaintingStyle.stroke
                ..strokeWidth = 1.5,
            );
            break;
          case ScreenToneType.cross:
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
              tonePaint,
            );
            break;
          case ScreenToneType.none:
            break;
        }
      }
    }
    canvas.restore();
  }

  static Offset _rotate(Offset point, Offset center, double angle) {
    final dx = point.dx - center.dx;
    final dy = point.dy - center.dy;
    final cosA = math.cos(angle);
    final sinA = math.sin(angle);
    return Offset(
      center.dx + dx * cosA - dy * sinA,
      center.dy + dx * sinA + dy * cosA,
    );
  }
}
