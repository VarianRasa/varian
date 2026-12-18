import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/design_tokens.dart';
import 'package:varian/domain/models/document.dart';
import 'package:varian/domain/models/viewport.dart' as canvas_model;
import 'package:varian/features/canvas/domain/canvas_precision.dart';
import 'package:varian/features/canvas/presentation/painters/grid_painter.dart';
import 'package:varian/features/canvas/utils/canvas_image_cache.dart';
import 'package:varian/features/export/domain/canvas_export_options.dart';
import 'package:varian/features/export/presentation/canvas_export_surface.dart';

enum _CropDragMode {
  move,
  topLeft,
  topCenter,
  topRight,
  centerRight,
  bottomRight,
  bottomCenter,
  bottomLeft,
  centerLeft,
}

/// Interactive print-style preview that shows active canvas features (grid,
/// guides, rulers, objects, background) and allows dragging or resizing the
/// export crop region directly over the canvas.
class CanvasExportPreview extends StatefulWidget {
  final CanvasExportOptions options;
  final ValueChanged<CanvasExportOptions> onOptionsChanged;
  final CanvasDocument? document;
  final CanvasRenderTokens renderTokens;
  final DesignTokenSet? designTokens;
  final CanvasImageCache? imageCache;
  final CanvasPrecisionState? precision;
  final Set<String> stackiFramedNodeIds;
  final bool showAllFrameGuides;
  final bool forceOpaqueBackground;
  final Rect contentBounds;
  final Rect? viewportWorldBounds;
  final double previewHeight;

  const CanvasExportPreview({
    required this.options,
    required this.onOptionsChanged,
    this.document,
    required this.renderTokens,
    this.designTokens,
    this.imageCache,
    this.precision,
    this.stackiFramedNodeIds = const {},
    this.showAllFrameGuides = false,
    this.forceOpaqueBackground = false,
    this.contentBounds = const Rect.fromLTWH(0, 0, 800, 600),
    this.viewportWorldBounds,
    this.previewHeight = 228,
    super.key,
  });

  @override
  State<CanvasExportPreview> createState() => _CanvasExportPreviewState();
}

class _CanvasExportPreviewState extends State<CanvasExportPreview> {
  _CropDragMode? _activeDragMode;
  Rect? _dragStartRegion;
  Offset _dragAccumulatedDelta = Offset.zero;
  double _contextMarginFactor = 1.38;

  Rect _computeFocusWorld() {
    final region = widget.options.region;
    final focus = widget.document == null
        ? region
        : region.expandToInclude(widget.contentBounds);
    final padX = math.max(80.0, focus.width * (_contextMarginFactor - 1.0) / 2);
    final padY = math.max(
      60.0,
      focus.height * (_contextMarginFactor - 1.0) / 2,
    );
    return Rect.fromLTRB(
      focus.left - padX,
      focus.top - padY,
      focus.right + padX,
      focus.bottom + padY,
    );
  }

  ({canvas_model.Viewport viewport, Rect cropScreenRect, double zoom})
  _computeLayout(Size boxSize) {
    final focusWorld = _computeFocusWorld();
    final safeW = math.max(1.0, boxSize.width);
    final safeH = math.max(1.0, boxSize.height);
    final zoomX = safeW / math.max(1.0, focusWorld.width);
    final zoomY = safeH / math.max(1.0, focusWorld.height);
    final zoom = math.min(zoomX, zoomY).clamp(0.02, 4.0);
    final panX = (safeW - focusWorld.width * zoom) / 2 - focusWorld.left * zoom;
    final panY = (safeH - focusWorld.height * zoom) / 2 - focusWorld.top * zoom;
    final viewport = canvas_model.Viewport(x: panX, y: panY, zoom: zoom);

    final region = widget.options.region;
    final cropScreenRect = Rect.fromLTWH(
      region.left * zoom + panX,
      region.top * zoom + panY,
      math.max(12.0, region.width * zoom),
      math.max(12.0, region.height * zoom),
    );
    return (viewport: viewport, cropScreenRect: cropScreenRect, zoom: zoom);
  }

  void _startDrag(_CropDragMode mode) {
    setState(() {
      _activeDragMode = mode;
      _dragStartRegion = widget.options.region;
      _dragAccumulatedDelta = Offset.zero;
    });
  }

  void _updateDrag(Offset screenDelta, double zoom) {
    final mode = _activeDragMode;
    final start = _dragStartRegion;
    if (mode == null || start == null || zoom <= 0) return;

    _dragAccumulatedDelta += screenDelta;
    final dx = _dragAccumulatedDelta.dx / zoom;
    final dy = _dragAccumulatedDelta.dy / zoom;

    const minDim = CanvasExportGeometry.minRegionDimension;
    const maxDim = CanvasExportGeometry.maxRegionDimension;
    Rect next = start;

    switch (mode) {
      case _CropDragMode.move:
        next = start.shift(Offset(dx, dy));
        break;
      case _CropDragMode.topLeft:
        final newLeft = math.min(start.right - minDim, start.left + dx);
        final newTop = math.min(start.bottom - minDim, start.top + dy);
        next = Rect.fromLTRB(
          math.max(start.right - maxDim, newLeft),
          math.max(start.bottom - maxDim, newTop),
          start.right,
          start.bottom,
        );
        break;
      case _CropDragMode.topCenter:
        final newTop = math.min(start.bottom - minDim, start.top + dy);
        next = Rect.fromLTRB(
          start.left,
          math.max(start.bottom - maxDim, newTop),
          start.right,
          start.bottom,
        );
        break;
      case _CropDragMode.topRight:
        final newRight = math.max(start.left + minDim, start.right + dx);
        final newTop = math.min(start.bottom - minDim, start.top + dy);
        next = Rect.fromLTRB(
          start.left,
          math.max(start.bottom - maxDim, newTop),
          math.min(start.left + maxDim, newRight),
          start.bottom,
        );
        break;
      case _CropDragMode.centerRight:
        final newRight = math.max(start.left + minDim, start.right + dx);
        next = Rect.fromLTRB(
          start.left,
          start.top,
          math.min(start.left + maxDim, newRight),
          start.bottom,
        );
        break;
      case _CropDragMode.bottomRight:
        final newRight = math.max(start.left + minDim, start.right + dx);
        final newBottom = math.max(start.top + minDim, start.bottom + dy);
        next = Rect.fromLTRB(
          start.left,
          start.top,
          math.min(start.left + maxDim, newRight),
          math.min(start.top + maxDim, newBottom),
        );
        break;
      case _CropDragMode.bottomCenter:
        final newBottom = math.max(start.top + minDim, start.bottom + dy);
        next = Rect.fromLTRB(
          start.left,
          start.top,
          start.right,
          math.min(start.top + maxDim, newBottom),
        );
        break;
      case _CropDragMode.bottomLeft:
        final newLeft = math.min(start.right - minDim, start.left + dx);
        final newBottom = math.max(start.top + minDim, start.bottom + dy);
        next = Rect.fromLTRB(
          math.max(start.right - maxDim, newLeft),
          start.top,
          start.right,
          math.min(start.top + maxDim, newBottom),
        );
        break;
      case _CropDragMode.centerLeft:
        final newLeft = math.min(start.right - minDim, start.left + dx);
        next = Rect.fromLTRB(
          math.max(start.right - maxDim, newLeft),
          start.top,
          start.right,
          start.bottom,
        );
        break;
    }

    final sizeChanged = mode != _CropDragMode.move;
    widget.onOptionsChanged(
      widget.options.copyWith(
        sizeTemplate: sizeChanged
            ? ExportSizeTemplate.custom
            : widget.options.sizeTemplate,
        positionTemplate:
            mode == _CropDragMode.move ||
                mode == _CropDragMode.topLeft ||
                mode == _CropDragMode.topCenter ||
                mode == _CropDragMode.topRight ||
                mode == _CropDragMode.centerLeft ||
                mode == _CropDragMode.bottomLeft
            ? ExportPositionTemplate.custom
            : widget.options.positionTemplate,
        region: CanvasExportGeometry.sanitizeRect(next),
      ),
    );
  }

  void _endDrag() {
    setState(() {
      _activeDragMode = null;
      _dragStartRegion = null;
      _dragAccumulatedDelta = Offset.zero;
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final options = widget.options;
    final outputSize = options.outputPixelSize;
    final isTransparent =
        !widget.forceOpaqueBackground && !options.includeBackground;
    final activePrecision =
        widget.precision ?? const CanvasPrecisionState(gridVisible: false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              children: [
                Icon(
                  LucideIcons.printer,
                  size: AppIconSize.compact,
                  color: tokens.textMuted,
                ),
                Text(
                  'Print & Crop Preview',
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600),
                ),
                UiBadge(
                  '${outputSize.width.round()} × ${outputSize.height.round()} px',
                ),
              ],
            ),
            Wrap(
              spacing: AppSpacing.xxs,
              children: [
                UiButton(
                  key: const ValueKey('export-preview-fit-content'),
                  variant: UiButtonVariant.ghost,
                  size: UiButtonSize.xs,
                  onPressed: () => widget.onOptionsChanged(
                    options.copyWith(
                      sizeTemplate: ExportSizeTemplate.fitContent,
                      positionTemplate: ExportPositionTemplate.centerOnContent,
                      region: CanvasExportGeometry.resolveRegion(
                        sizeTemplate: ExportSizeTemplate.fitContent,
                        positionTemplate:
                            ExportPositionTemplate.centerOnContent,
                        targetBounds: widget.contentBounds,
                        viewportBounds: widget.viewportWorldBounds,
                        currentRegion: options.region,
                        padding: options.padding,
                      ),
                    ),
                  ),
                  child: const Text('Fit content'),
                ),
                if (widget.viewportWorldBounds != null)
                  UiButton(
                    key: const ValueKey('export-preview-current-view'),
                    variant: UiButtonVariant.ghost,
                    size: UiButtonSize.xs,
                    onPressed: () => widget.onOptionsChanged(
                      options.copyWith(
                        sizeTemplate: ExportSizeTemplate.currentViewport,
                        positionTemplate:
                            ExportPositionTemplate.currentViewportCenter,
                        region: CanvasExportGeometry.resolveRegion(
                          sizeTemplate: ExportSizeTemplate.currentViewport,
                          positionTemplate:
                              ExportPositionTemplate.currentViewportCenter,
                          targetBounds: widget.contentBounds,
                          viewportBounds: widget.viewportWorldBounds,
                          currentRegion: options.region,
                          padding: options.padding,
                        ),
                      ),
                    ),
                    child: const Text('Current view'),
                  ),
                UiIconButton(
                  icon: _contextMarginFactor > 1.35
                      ? LucideIcons.zoomIn
                      : LucideIcons.zoomOut,
                  tooltip: _contextMarginFactor > 1.35
                      ? 'Zoom in preview'
                      : 'Show more surrounding canvas',
                  onPressed: () => setState(() {
                    _contextMarginFactor = _contextMarginFactor > 1.35
                        ? 1.14
                        : 1.55;
                  }),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        Container(
          key: const ValueKey('export-preview-surface'),
          height: widget.previewHeight,
          decoration: BoxDecoration(
            color: tokens.canvas,
            borderRadius: BorderRadius.circular(tokens.panelRadius),
            border: Border.all(color: tokens.panelBorder),
          ),
          clipBehavior: Clip.antiAlias,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final boxSize = Size(constraints.maxWidth, constraints.maxHeight);
              final layout = _computeLayout(boxSize);
              final cropRect = layout.cropScreenRect;
              final zoom = layout.zoom;

              return Stack(
                fit: StackFit.expand,
                children: [
                  if (isTransparent)
                    CustomPaint(
                      painter: _TransparencyCheckerPainter(
                        lightColor: tokens.panelElevated,
                        darkColor: tokens.panelBorder.withValues(alpha: 0.45),
                      ),
                    ),
                  CanvasExportSurface(
                    nodes: widget.document?.nodes ?? const [],
                    edges: widget.document?.edges ?? const [],
                    viewport: layout.viewport,
                    size: boxSize,
                    renderTokens: widget.renderTokens,
                    designTokens: widget.designTokens,
                    imageCache: widget.imageCache,
                    precision: activePrecision,
                    options: options.copyWith(
                      // Preview renders rulers inside cropRect directly below.
                      includeRulers: false,
                    ),
                    forceOpaqueBackground: widget.forceOpaqueBackground,
                    stackiFramedNodeIds: widget.stackiFramedNodeIds,
                    showAllFrameGuides: widget.showAllFrameGuides,
                  ),
                  // Dim everything outside the active export region so the
                  // user immediately sees what falls inside vs outside print bounds.
                  IgnorePointer(
                    child: CustomPaint(
                      painter: _OutsideCropDimmerPainter(
                        cropRect: cropRect,
                        scrimColor: Colors.black.withValues(alpha: 0.44),
                      ),
                    ),
                  ),
                  // Render rulers clipped strictly inside the export sheet when enabled.
                  if (options.includeRulers && widget.precision != null)
                    Positioned.fromRect(
                      rect: cropRect,
                      child: IgnorePointer(
                        child: ClipRect(
                          child: CustomPaint(
                            painter: CanvasRulersPainter(
                              viewport: canvas_model.Viewport(
                                x: layout.viewport.x - cropRect.left,
                                y: layout.viewport.y - cropRect.top,
                                zoom: layout.viewport.zoom,
                              ),
                              visible: true,
                              backgroundColor: widget.renderTokens.panelElevated
                                  .withValues(alpha: 0.94),
                              foregroundColor: widget.renderTokens.textMuted,
                              borderColor: widget.renderTokens.panelBorder,
                              accentColor: widget.renderTokens.accent,
                              rulerSize: (16.0 * zoom.clamp(0.65, 1.35))
                                  .toDouble(),
                              topInset: 0,
                              leftInset: 0,
                              originX: widget.precision!.rulerOriginX,
                              originY: widget.precision!.rulerOriginY,
                              unit: widget.precision!.measurementUnit,
                              scaleDenominator:
                                  widget.precision!.drawingScaleDenominator,
                            ),
                          ),
                        ),
                      ),
                    ),
                  // Interactive drag-to-move body for the export crop frame.
                  Positioned.fromRect(
                    rect: cropRect,
                    child: MouseRegion(
                      cursor: SystemMouseCursors.move,
                      child: GestureDetector(
                        key: const ValueKey('export-preview-crop-box'),
                        behavior: HitTestBehavior.translucent,
                        onPanStart: (_) => _startDrag(_CropDragMode.move),
                        onPanUpdate: (d) => _updateDrag(d.delta, zoom),
                        onPanEnd: (_) => _endDrag(),
                        onPanCancel: _endDrag,
                        child: Container(
                          decoration: BoxDecoration(
                            border: Border.all(
                              color: tokens.accent,
                              width: 1.5,
                            ),
                          ),
                          child: Align(
                            alignment: Alignment.bottomRight,
                            child: Padding(
                              padding: const EdgeInsets.all(AppSpacing.xs),
                              child: IgnorePointer(
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: tokens.panelElevated.withValues(
                                      alpha: 0.9,
                                    ),
                                    borderRadius: BorderRadius.circular(
                                      tokens.controlRadius,
                                    ),
                                    border: Border.all(
                                      color: tokens.panelBorder,
                                    ),
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: AppSpacing.xs,
                                      vertical: 2,
                                    ),
                                    child: Text(
                                      '${options.region.left.round()}, ${options.region.top.round()} · ${options.region.width.round()} × ${options.region.height.round()}',
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall
                                          ?.copyWith(fontSize: 10),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  ..._buildResizeHandles(cropRect, zoom, tokens),
                ],
              );
            },
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          'Drag inside the frame to choose the exported canvas area, or drag any handle to resize.',
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: tokens.textMuted),
        ),
      ],
    );
  }

  List<Widget> _buildResizeHandles(
    Rect cropRect,
    double zoom,
    AppTokens tokens,
  ) {
    const hitSize = 16.0;
    const dotSize = 8.0;
    final half = hitSize / 2;
    final specs = <(_CropDragMode mode, Offset pos, MouseCursor cursor)>[
      (
        _CropDragMode.topLeft,
        cropRect.topLeft,
        SystemMouseCursors.resizeUpLeftDownRight,
      ),
      (
        _CropDragMode.topCenter,
        cropRect.topCenter,
        SystemMouseCursors.resizeUpDown,
      ),
      (
        _CropDragMode.topRight,
        cropRect.topRight,
        SystemMouseCursors.resizeUpRightDownLeft,
      ),
      (
        _CropDragMode.centerRight,
        cropRect.centerRight,
        SystemMouseCursors.resizeLeftRight,
      ),
      (
        _CropDragMode.bottomRight,
        cropRect.bottomRight,
        SystemMouseCursors.resizeUpLeftDownRight,
      ),
      (
        _CropDragMode.bottomCenter,
        cropRect.bottomCenter,
        SystemMouseCursors.resizeUpDown,
      ),
      (
        _CropDragMode.bottomLeft,
        cropRect.bottomLeft,
        SystemMouseCursors.resizeUpRightDownLeft,
      ),
      (
        _CropDragMode.centerLeft,
        cropRect.centerLeft,
        SystemMouseCursors.resizeLeftRight,
      ),
    ];

    return [
      for (final spec in specs)
        Positioned(
          left: spec.$2.dx - half,
          top: spec.$2.dy - half,
          width: hitSize,
          height: hitSize,
          child: MouseRegion(
            cursor: spec.$3,
            child: GestureDetector(
              key: ValueKey('export-crop-handle-${spec.$1.name}'),
              behavior: HitTestBehavior.opaque,
              onPanStart: (_) => _startDrag(spec.$1),
              onPanUpdate: (d) => _updateDrag(d.delta, zoom),
              onPanEnd: (_) => _endDrag(),
              onPanCancel: _endDrag,
              child: Center(
                child: Container(
                  width: dotSize,
                  height: dotSize,
                  decoration: BoxDecoration(
                    color: tokens.panelElevated,
                    border: Border.all(color: tokens.accent, width: 1.5),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ),
          ),
        ),
    ];
  }
}

class _OutsideCropDimmerPainter extends CustomPainter {
  final Rect cropRect;
  final Color scrimColor;

  _OutsideCropDimmerPainter({required this.cropRect, required this.scrimColor});

  @override
  void paint(Canvas canvas, Size size) {
    final full = Path()..addRect(Offset.zero & size);
    final hole = Path()..addRect(cropRect);
    final outer = Path.combine(PathOperation.difference, full, hole);
    canvas.drawPath(outer, Paint()..color = scrimColor);
  }

  @override
  bool shouldRepaint(covariant _OutsideCropDimmerPainter oldDelegate) =>
      oldDelegate.cropRect != cropRect || oldDelegate.scrimColor != scrimColor;
}

class _TransparencyCheckerPainter extends CustomPainter {
  final Color lightColor;
  final Color darkColor;

  _TransparencyCheckerPainter({
    required this.lightColor,
    required this.darkColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const cell = 10.0;
    final lightPaint = Paint()..color = lightColor;
    final darkPaint = Paint()..color = darkColor;
    canvas.drawRect(Offset.zero & size, lightPaint);
    for (double y = 0; y < size.height; y += cell) {
      final row = (y / cell).floor();
      for (double x = 0; x < size.width; x += cell) {
        final col = (x / cell).floor();
        if ((row + col).isOdd) {
          canvas.drawRect(Rect.fromLTWH(x, y, cell, cell), darkPaint);
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _TransparencyCheckerPainter oldDelegate) =>
      oldDelegate.lightColor != lightColor ||
      oldDelegate.darkColor != darkColor;
}
