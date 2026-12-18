import 'package:flutter/material.dart';
import 'package:varian/domain/models/connector_edge.dart';
import 'package:varian/domain/models/design_tokens.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/viewport.dart' as canvas_model;
import 'package:varian/features/canvas/domain/canvas_precision.dart';
import 'package:varian/features/canvas/presentation/painters/canvas_painter.dart';
import 'package:varian/features/canvas/presentation/painters/grid_painter.dart';
import 'package:varian/features/canvas/utils/canvas_image_cache.dart';
import 'package:varian/features/export/domain/canvas_export_options.dart';

/// A clean, editor-free canvas surface used for raster/PDF export captures and
/// live print-style export previews.
class CanvasExportSurface extends StatelessWidget {
  final GlobalKey? boundaryKey;
  final List<CanvasNode> nodes;
  final List<CanvasEdge> edges;
  final canvas_model.Viewport viewport;
  final Size size;
  final CanvasRenderTokens renderTokens;
  final DesignTokenSet? designTokens;
  final CanvasImageCache? imageCache;
  final CanvasPrecisionState? precision;
  final CanvasExportOptions? options;
  final bool forceOpaqueBackground;
  final Set<String> stackiFramedNodeIds;
  final bool showAllFrameGuides;

  const CanvasExportSurface({
    this.boundaryKey,
    required this.nodes,
    required this.edges,
    required this.viewport,
    required this.size,
    required this.renderTokens,
    this.designTokens,
    this.imageCache,
    this.precision,
    this.options,
    this.forceOpaqueBackground = false,
    this.stackiFramedNodeIds = const {},
    this.showAllFrameGuides = false,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final effectiveOptions = options;
    final precisionState = precision;
    final includeBackground =
        forceOpaqueBackground || (effectiveOptions?.includeBackground ?? true);
    final includeGrid =
        precisionState != null &&
        (effectiveOptions?.includeGrid ?? true) &&
        precisionState.gridVisible &&
        precisionState.gridPreset != CanvasGridPreset.none;
    final includeGuides =
        precisionState != null &&
        (effectiveOptions?.includeGuides ?? false) &&
        precisionState.guidesVisible &&
        precisionState.guides.isNotEmpty;
    final includeRulers =
        precisionState != null && (effectiveOptions?.includeRulers ?? false);
    final includeDimensions =
        effectiveOptions?.includeDimensions ??
        precisionState?.showObjectDimensions ??
        false;
    final includeFrameGuides =
        showAllFrameGuides || (effectiveOptions?.includeFrameGuides ?? false);

    final backgroundColor = includeBackground
        ? renderTokens.canvas
        : Colors.transparent;

    Widget surface;
    if (!includeGrid && !includeGuides && !includeRulers) {
      surface = ColoredBox(
        color: backgroundColor,
        child: CustomPaint(
          painter: CanvasPainter(
            nodes: nodes,
            edges: edges,
            viewport: viewport,
            selectedNodeIds: const {},
            renderTokens: renderTokens,
            designTokens: designTokens,
            imageCache: imageCache,
            showObjectDimensions: includeDimensions,
            showAllFrameGuides: includeFrameGuides,
            stackiFramedNodeIds: stackiFramedNodeIds,
          ),
          size: size,
        ),
      );
    } else {
      final rulerBand = (22.0 * viewport.zoom.clamp(0.7, 1.5)).toDouble();
      surface = ColoredBox(
        color: backgroundColor,
        child: ClipRect(
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (includeGrid)
                CustomPaint(
                  painter: GridPainter(
                    panX: viewport.x,
                    panY: viewport.y,
                    zoom: viewport.zoom,
                    tokens: renderTokens,
                    gridVisible: precisionState.gridVisible,
                    gridPreset: precisionState.gridPreset,
                    gridSpacing: precisionState.gridSpacing,
                    gridSubdivisions: precisionState.gridSubdivisions,
                    paintBackground: false,
                  ),
                ),
              CustomPaint(
                painter: CanvasPainter(
                  nodes: nodes,
                  edges: edges,
                  viewport: viewport,
                  selectedNodeIds: const {},
                  renderTokens: renderTokens,
                  designTokens: designTokens,
                  imageCache: imageCache,
                  showObjectDimensions: includeDimensions,
                  showAllFrameGuides: includeFrameGuides,
                  stackiFramedNodeIds: stackiFramedNodeIds,
                ),
              ),
              if (includeGuides)
                CustomPaint(
                  painter: CanvasGuidesPainter(
                    guides: precisionState.guides,
                    viewport: viewport,
                    visible: true,
                    color: renderTokens.accent,
                    rulerOriginX: precisionState.rulerOriginX,
                    rulerOriginY: precisionState.rulerOriginY,
                    unit: precisionState.measurementUnit,
                    scaleDenominator: precisionState.drawingScaleDenominator,
                    topInset: 0,
                    leftInset: 0,
                    rulerSize: includeRulers ? rulerBand : 0,
                    showLabels: includeRulers,
                  ),
                ),
              if (includeRulers)
                CustomPaint(
                  painter: CanvasRulersPainter(
                    viewport: viewport,
                    visible: true,
                    backgroundColor: renderTokens.panelElevated.withValues(
                      alpha: 0.94,
                    ),
                    foregroundColor: renderTokens.textMuted,
                    borderColor: renderTokens.panelBorder,
                    accentColor: renderTokens.accent,
                    rulerSize: rulerBand,
                    topInset: 0,
                    leftInset: 0,
                    originX: precisionState.rulerOriginX,
                    originY: precisionState.rulerOriginY,
                    unit: precisionState.measurementUnit,
                    scaleDenominator: precisionState.drawingScaleDenominator,
                  ),
                ),
            ],
          ),
        ),
      );
    }

    final sized = SizedBox(
      width: size.width,
      height: size.height,
      child: surface,
    );

    if (boundaryKey == null) return sized;
    return RepaintBoundary(key: boundaryKey, child: sized);
  }
}
