import 'dart:math';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' hide Viewport;
import 'package:varian/app/theme.dart';
import 'package:varian/domain/models/collaboration.dart';
import 'package:varian/domain/models/design_tokens.dart';
import 'grid_painter.dart';
import 'package:varian/domain/models/connector_edge.dart';
import 'package:varian/domain/models/drawing_payload.dart';
import 'package:varian/features/drawing_paper/domain/models/krita_brush_catalog.dart';
import 'package:varian/features/drawing_paper/domain/models/brush_engine_config.dart';
import 'package:varian/domain/models/component_payload.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/stacki_style.dart';
import 'package:varian/domain/models/vector_path_payload.dart';
import 'package:varian/domain/models/viewport.dart';
import 'package:varian/features/diagrams/domain/diagram_shape_catalog.dart';
import 'package:varian/features/canvas/domain/canvas_precision.dart';
import 'package:varian/features/canvas/domain/canvas_selection.dart';
import 'package:varian/features/canvas/domain/canvas_node_hit_geometry.dart';
import 'package:varian/features/canvas/domain/frame_projection.dart';
import 'package:varian/features/canvas/domain/moodboard_peek_state.dart';
import 'package:varian/features/canvas/domain/motion_timeline_engine.dart';
import 'package:varian/features/canvas/state/tool_provider.dart';
import 'package:varian/features/canvas/utils/auto_layout_engine.dart';
import 'package:varian/features/canvas/utils/brush_path_smoother.dart';
import 'package:varian/features/canvas/utils/connector_quick_create.dart';
import 'package:varian/features/canvas/utils/connector_router.dart';
import 'package:varian/features/canvas/utils/hit_tester.dart';
import 'package:varian/features/canvas/utils/snap_engine.dart';
import 'package:varian/features/canvas/utils/canvas_image_cache.dart';
import 'package:varian/features/collaboration/domain/facilitation_session.dart';
import 'package:varian/features/collaboration/presentation/painters/cursor_painter.dart';
import 'package:varian/features/dev_studio/domain/dev_studio_models.dart';
import 'package:varian/features/dev_studio/presentation/dev_canvas_redline_painter.dart';
import 'canvas_node_picture_cache.dart';
import 'edge_painter.dart';

export 'canvas_node_picture_cache.dart'
    show CanvasLodLevel, CanvasNodePictureCache, resolveCanvasLodLevel;
import 'node_painter.dart';
import 'skeuomorphic_card_painter.dart';
import 'stacki_style_painter.dart';

/// Lightweight mutable state for 60/120fps ephemeral canvas interactions
/// (freehand strokes, hover cursor rings, marquee selection, creation previews,
/// zoom marquee, and eraser trails) without rebuilding the widget tree.
class CanvasLiveInteractionState extends ChangeNotifier {
  Rect? selectionMarquee;
  List<Offset> activeBrushStroke = [];
  List<CanvasBrushPoint> activeBrushSamples = [];
  Rect? creationPreviewRect;
  (Offset, Offset)? creationPreviewLine;
  Offset? brushCursorPosition;
  Offset? penHoverPosition;
  Offset? arrowHoverPosition;
  (Offset, Offset)? connectorPreview;
  Rect? zoomMarquee;
  List<Offset> eraserTrail = [];
  List<Rect> eraserMarkedRects = [];

  void notify() => notifyListeners();
}

class CanvasPainter extends CustomPainter {
  final List<CanvasNode> nodes;
  final List<CanvasEdge> edges;
  final List<RemoteCursor> cursors;
  final Viewport viewport;
  final Set<String> selectedNodeIds;
  final Rect? selectionMarquee;
  final List<SnapGuide> snapGuides;
  final List<SpacingMeasurement> measurements;

  // Real-time ephemeral creation & editing previews
  final List<Offset> activeBrushStroke;
  final List<CanvasBrushPoint> activeBrushSamples;
  final BrushType activeBrushType;
  final BrushStudioConfig? activeBrushEngineConfig;
  final Color activeBrushColor;
  final double activeBrushWidth;
  final double activeBrushOpacity;
  final bool activeBrushSmooth;

  final CanvasTool? activeCreationTool;
  final String? activeDiagramShapeId;
  final Rect? creationPreviewRect;
  final (Offset, Offset)? creationPreviewLine;

  final (Offset, Offset)? connectorPreview;
  final CanvasEdge? connectorEditPreview;
  final String? connectorSnapNodeId;
  final Offset? connectorSnapPoint;

  final List<Offset> arrowDraftPoints;
  final Offset? arrowHoverPosition;
  final List<BezierPoint> activePenPoints;
  final Offset? penHoverPosition;
  final Offset? brushCursorPosition;
  final String? editingNodeId;
  final Map<String, double> spinnerAngleOverrides;
  final CanvasRenderTokens? renderTokens;
  final DesignTokenSet? designTokens;
  final bool renderEdges;
  final bool renderNodes;
  final bool renderForeground;
  final bool renderTopLevelEdgesOnly;
  final bool renderContainedEdgesOnly;
  final bool showEditorGuides;
  final bool showRotationHandle;
  final bool isRotatingSelection;
  final bool showObjectDimensions;
  final AutoLayoutDropZone? activeDropZone;
  final bool showQuickCreateHandles;
  final CanvasImageCache? imageCache;
  final List<CursorChatBubble> cursorChats;
  final List<CanvasEmojiReaction> emojiReactions;
  final bool privateModeMaskStickies;

  /// Stacki column-guide overlay (batch 6): when true, every frame's
  /// visible layout guides paint regardless of selection (Stacki's
  /// Guide switch paints on all frames). Default false keeps the
  /// selected-frame-only behavior.
  final bool showAllFrameGuides;

  /// Stacki framed-device overlay (batch 9 completion): framed node
  /// ids whose device outline + width grips paint even when a child
  /// is selected. Empty = feature off.
  final Set<String> stackiFramedNodeIds;

  /// Node id under the pointer for the Stacki hover spacing diagram
  /// (batch 9 completion), or null when nothing is hovered.
  final String? hoveredNodeId;

  /// Atelier hovered-container highlight (merge plan, batch 6): the
  /// id of the container/frame the pointer is inside (its nearest
  /// frame ancestor, or itself when it is a frame), or null. Painted
  /// as a soft outline only — deliberately NOT the dashed sibling
  /// insertion line (no insertion-index model exists; plan).
  final String? atelierHoveredContainerId;

  /// Atelier Canvas Settings view toggles (active only in Atelier mode).
  final bool atelierShowEdges;
  final bool atelierShowEmptyElements;
  final bool atelierXrayMode;
  final bool atelierShowSpacingOverlay;
  final double atelierTextZoomScale;

  /// Dev Studio on-canvas inspection overlays (active only in Dev Studio mode).
  final bool devStudioActive;
  final bool devShowRedlines;
  final bool devShowBoxModel;
  final bool devShowFocusOrder;
  final bool devShowStatusBadges;
  final bool devRtlPreview;
  final DevStudioDocumentMeta? devStudioMeta;
  final DevCodegenOptions? devCodegenOptions;

  /// Pre-resolved effective styles keyed by node id (e.g., breakpoint,
  /// hover/active pseudo-state, token bindings).
  final Map<String, StackiStyle>? styleOverrides;
  final ValueListenable<MoodboardPeekState>? moodboardPeekState;
  final CanvasLiveInteractionState? liveInteraction;
  final MotionTimelineState? motionTimeline;
  final List<CanvasNode>? motionBaseNodes;
  final CanvasNodePictureCache? pictureCache;
  final ({int subpathIndex, int pointIndex})? selectedVectorAnchor;

  const CanvasPainter({
    required this.nodes,
    this.edges = const [],
    this.cursors = const [],
    required this.viewport,
    required this.selectedNodeIds,
    this.selectionMarquee,
    this.snapGuides = const [],
    this.measurements = const [],
    this.activeBrushStroke = const [],
    this.activeBrushSamples = const [],
    this.activeBrushType = BrushType.ink,
    this.activeBrushEngineConfig,
    this.activeBrushColor = const Color(0xFFF97316),
    this.activeBrushWidth = 3.0,
    this.activeBrushOpacity = 1.0,
    this.activeBrushSmooth = true,
    this.activeCreationTool,
    this.activeDiagramShapeId,
    this.creationPreviewRect,
    this.creationPreviewLine,
    this.connectorPreview,
    this.connectorEditPreview,
    this.connectorSnapNodeId,
    this.connectorSnapPoint,
    this.arrowDraftPoints = const [],
    this.arrowHoverPosition,
    this.activePenPoints = const [],
    this.penHoverPosition,
    this.brushCursorPosition,
    this.editingNodeId,
    this.spinnerAngleOverrides = const {},
    this.renderTokens,
    this.designTokens,
    this.renderEdges = true,
    this.renderNodes = true,
    this.renderForeground = true,
    this.renderTopLevelEdgesOnly = false,
    this.renderContainedEdgesOnly = false,
    this.showEditorGuides = true,
    this.showRotationHandle = false,
    this.isRotatingSelection = false,
    this.showObjectDimensions = false,
    this.activeDropZone,
    this.showQuickCreateHandles = false,
    this.imageCache,
    this.cursorChats = const [],
    this.emojiReactions = const [],
    this.privateModeMaskStickies = false,
    this.showAllFrameGuides = false,
    this.stackiFramedNodeIds = const {},
    this.hoveredNodeId,
    this.atelierHoveredContainerId,
    this.atelierShowEdges = false,
    this.atelierShowEmptyElements = false,
    this.atelierXrayMode = false,
    this.atelierShowSpacingOverlay = false,
    this.atelierTextZoomScale = 1.0,
    this.devStudioActive = false,
    this.devShowRedlines = true,
    this.devShowBoxModel = true,
    this.devShowFocusOrder = false,
    this.devShowStatusBadges = true,
    this.devRtlPreview = false,
    this.devStudioMeta,
    this.devCodegenOptions,
    this.styleOverrides,
    this.moodboardPeekState,
    this.liveInteraction,
    this.motionTimeline,
    this.motionBaseNodes,
    this.pictureCache,
    this.selectedVectorAnchor,
  }) : super(repaint: liveInteraction ?? moodboardPeekState);

  static List<CanvasNode>? _fallbackLayoutSource;
  static List<CanvasNode>? _fallbackLayoutSequence;
  static int _fallbackLayoutSignature = 0;
  static CanvasPaintOrderSnapshot? _fallbackLayoutSnapshot;

  CanvasPaintOrderSnapshot _resolvePaintLayout(List<CanvasNode> sourceNodes) {
    final cache = pictureCache;
    if (cache != null && !cache.isDisposed) {
      return cache.resolvePaintOrder(sourceNodes);
    }
    var sig = sourceNodes.length;
    for (var i = 0; i < sourceNodes.length; i++) {
      sig = 0x1fffffff & (sig * 31 + identityHashCode(sourceNodes[i]));
    }
    final cached = _fallbackLayoutSnapshot;
    final seq = _fallbackLayoutSequence;
    if (cached != null &&
        seq != null &&
        seq.length == sourceNodes.length &&
        sig == _fallbackLayoutSignature) {
      var identicalSeq = identical(_fallbackLayoutSource, sourceNodes);
      if (identicalSeq) {
        for (var i = 0; i < sourceNodes.length; i++) {
          if (!identical(seq[i], sourceNodes[i])) {
            identicalSeq = false;
            break;
          }
        }
      } else {
        identicalSeq = true;
        for (var i = 0; i < sourceNodes.length; i++) {
          if (!identical(seq[i], sourceNodes[i])) {
            identicalSeq = false;
            break;
          }
        }
      }
      if (identicalSeq) return cached;
    }
    final computed = CanvasNodePictureCache.computePaintOrderSnapshot(
      sourceNodes,
    );
    _fallbackLayoutSource = sourceNodes;
    _fallbackLayoutSequence = List<CanvasNode>.of(sourceNodes, growable: false);
    _fallbackLayoutSignature = sig;
    _fallbackLayoutSnapshot = computed;
    return computed;
  }

  Rect? get _liveSelectionMarquee =>
      liveInteraction?.selectionMarquee ?? selectionMarquee;
  List<Offset> get _liveBrushStroke =>
      liveInteraction?.activeBrushStroke ?? activeBrushStroke;
  List<CanvasBrushPoint> get _liveBrushSamples =>
      liveInteraction?.activeBrushSamples ?? activeBrushSamples;
  Rect? get _liveCreationPreviewRect =>
      liveInteraction?.creationPreviewRect ?? creationPreviewRect;
  (Offset, Offset)? get _liveCreationPreviewLine =>
      liveInteraction?.creationPreviewLine ?? creationPreviewLine;
  Offset? get _liveBrushCursorPosition =>
      liveInteraction?.brushCursorPosition ?? brushCursorPosition;
  Offset? get _livePenHoverPosition =>
      liveInteraction?.penHoverPosition ?? penHoverPosition;
  Offset? get _liveArrowHoverPosition =>
      liveInteraction?.arrowHoverPosition ?? arrowHoverPosition;
  (Offset, Offset)? get _liveConnectorPreview =>
      liveInteraction?.connectorPreview ?? connectorPreview;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(viewport.x, viewport.y);
    canvas.scale(viewport.zoom, viewport.zoom);

    final double worldLeft = -viewport.x / viewport.zoom;
    final double worldTop = -viewport.y / viewport.zoom;
    final double worldWidth = size.width / viewport.zoom;
    final double worldHeight = size.height / viewport.zoom;
    final worldViewportRect = Rect.fromLTWH(
      worldLeft,
      worldTop,
      worldWidth,
      worldHeight,
    );

    final palette = renderTokens ?? CanvasRenderTokens.dark;
    final lodLevel = resolveCanvasLodLevel(viewport.zoom);
    final layoutSnapshot = (renderEdges || renderNodes || renderForeground)
        ? _resolvePaintLayout(nodes)
        : null;
    final edgeNodeMap = renderEdges
        ? (layoutSnapshot?.nodeMap ?? const <String, CanvasNode>{})
        : const <String, CanvasNode>{};
    final edgeParentIds = renderEdges
        ? (layoutSnapshot?.effectiveParentIds ?? const <String, String>{})
        : const <String, String>{};
    bool isContainedEdge(CanvasEdge edge) {
      if (edge.parentId != null) return true;
      final srcParent = edge.sourceNodeId == null
          ? null
          : edgeParentIds[edge.sourceNodeId!];
      final dstParent = edge.targetNodeId == null
          ? null
          : edgeParentIds[edge.targetNodeId!];
      return srcParent != null || dstParent != null;
    }

    void paintFilteredEdges({required bool contained}) {
      for (final edge in edges) {
        if (isContainedEdge(edge) != contained) continue;
        final preview = connectorEditPreview?.id == edge.id
            ? connectorEditPreview
            : null;
        final edgeToPaint = preview ?? edge;
        final isSelected = selectedNodeIds.contains(edge.id);
        EdgePainter.paint(
          canvas,
          edgeToPaint,
          edgeNodeMap,
          isSelected: isSelected,
          zoom: viewport.zoom,
          renderTokens: palette,
        );
      }
    }

    if (renderEdges && !renderContainedEdgesOnly) {
      paintFilteredEdges(contained: false);
    }

    if ((renderNodes || renderEdges) &&
        motionTimeline != null &&
        motionTimeline!.onionSkinEnabled &&
        !motionTimeline!.isPlaying &&
        motionBaseNodes != null &&
        motionBaseNodes!.isNotEmpty) {
      _paintMotionOnionSkins(canvas, worldViewportRect);
    }

    final activeFrameBlurLayers = <(String frameId, bool restoresClip)>[];
    if (renderNodes) {
      final resolvedLayout = layoutSnapshot ?? _resolvePaintLayout(nodes);
      final nodeMap = resolvedLayout.nodeMap;
      final parentIds = resolvedLayout.effectiveParentIds;
      final sortedNodes = resolvedLayout.paintOrder;
      final activePeek =
          moodboardPeekState?.value ?? const MoodboardPeekState.idle();
      final effectiveShowEditorGuides =
          lodLevel == CanvasLodLevel.full && showEditorGuides;

      bool isDescendantOf(String nodeId, String frameId) {
        final visited = <String>{nodeId};
        var parentId = parentIds[nodeId];
        while (parentId != null && visited.add(parentId)) {
          if (parentId == frameId) return true;
          parentId = parentIds[parentId];
        }
        return false;
      }

      // Render frame containers first, then children with clipping if enabled
      for (final node in sortedNodes) {
        while (activeFrameBlurLayers.isNotEmpty &&
            node.id != activeFrameBlurLayers.last.$1 &&
            !isDescendantOf(node.id, activeFrameBlurLayers.last.$1)) {
          final (_, restoresClip) = activeFrameBlurLayers.removeLast();
          canvas.restore();
          if (restoresClip) canvas.restore();
        }
        if (!CanvasSelectionMath.isVisibleInTree(
          node,
          nodeMap,
          parentIds: parentIds,
        )) {
          continue;
        }
        final effectiveBounds =
            node.type == NodeType.drawing && node.payload is DrawingPayload
            ? node.bounds.inflate(
                math.max(8.0, (node.payload as DrawingPayload).strokeWidth * 3),
              )
            : node.bounds;
        if (!effectiveBounds.overlaps(worldViewportRect)) continue;
        // Do not paint canvas node text if it is currently being edited in the inline TextField.
        if (node.id == editingNodeId && node.type == NodeType.text) continue;
        // Interactive Browser cards render at fixed 100% scale via InlineEmbedCardWidget;
        // skipping the zoom-scaled placeholder avoids ghost edges peeking behind when zoomed.
        if (node.type == NodeType.embed) continue;
        final CanvasNode nodeToPaint;
        if (node.id == editingNodeId && node.payload is ShapePayload) {
          nodeToPaint = node.copyWith(
            payload: (node.payload as ShapePayload).copyWith(label: ''),
          );
        } else if (node.id == editingNodeId &&
            node.payload is StickyNotePayload) {
          nodeToPaint = node.copyWith(
            payload: (node.payload as StickyNotePayload).copyWith(
              text: '',
              blocks: const [],
            ),
          );
        } else if (node.id == editingNodeId &&
            node.payload is FlipCardPayload) {
          final fp = node.payload as FlipCardPayload;
          nodeToPaint = node.copyWith(
            payload: fp.isFlipped
                ? fp.copyWith(backText: '')
                : fp.copyWith(frontText: ''),
          );
        } else if (node.id == editingNodeId && node.payload is MindMapPayload) {
          nodeToPaint = node.copyWith(
            payload: (node.payload as MindMapPayload).copyWith(text: ''),
          );
        } else if (node.id == editingNodeId &&
            node.payload is MindMapNodePayload) {
          nodeToPaint = node.copyWith(
            payload: (node.payload as MindMapNodePayload).copyWith(text: ''),
          );
        } else if (node.payload is SpinnerWheelPayload &&
            spinnerAngleOverrides.containsKey(node.id)) {
          final sp = node.payload as SpinnerWheelPayload;
          nodeToPaint = node.copyWith(
            payload: sp.copyWith(
              spinAngleRadians: spinnerAngleOverrides[node.id]!,
              clearSelectedIndex: true,
            ),
          );
        } else {
          nodeToPaint = node;
        }

        if (lodLevel == CanvasLodLevel.silhouette) {
          final clippingFrames = CanvasSelectionMath.clippingFrameAncestors(
            node,
            nodeMap,
            parentIds: parentIds,
          );
          if (clippingFrames.isNotEmpty) {
            canvas.save();
            for (final frame in clippingFrames) {
              final framePayload = frame.payload as FramePayload;
              clipToFrame(
                canvas,
                frameRect: frame.bounds,
                rotation: frame.rotation,
                cornerRadius: framePayload.cornerRadius,
              );
            }
          }
          _paintNodeSilhouette(canvas, nodeToPaint, palette);
          if (clippingFrames.isNotEmpty) {
            canvas.restore();
          }
          continue;
        }

        final textPathNode = nodeToPaint.payload is TextPayload
            ? nodeMap[(nodeToPaint.payload as TextPayload).textPathNodeId]
            : null;

        final vectorMask = nodeToPaint.payload is VectorPathPayload
            ? nodeMap[(nodeToPaint.payload as VectorPathPayload).maskNodeId]
            : null;
        final vectorMaskPayload = vectorMask?.payload is VectorPathPayload
            ? vectorMask!.payload as VectorPathPayload
            : null;
        final hasVectorMask = vectorMaskPayload != null;
        final maskLayerBounds = hasVectorMask
            ? _maskLayerBounds(nodeToPaint, vectorMask!)
            : Rect.zero;
        if (hasVectorMask) {
          canvas.saveLayer(maskLayerBounds, Paint());
        }

        final clippingFrames = CanvasSelectionMath.clippingFrameAncestors(
          node,
          nodeMap,
          parentIds: parentIds,
        );
        if (clippingFrames.isNotEmpty) {
          canvas.save();
          for (final frame in clippingFrames) {
            final framePayload = frame.payload as FramePayload;
            clipToFrame(
              canvas,
              frameRect: frame.bounds,
              rotation: frame.rotation,
              cornerRadius: framePayload.cornerRadius,
            );
          }
        }

        var deferClippingRestore = false;
        final projectionAncestors = FrameProjection.ancestorsFor(
          node,
          nodeMap,
          parentIds: parentIds,
        );
        final hasSpatialProjection =
            (node.type == NodeType.frame &&
                FrameProjection.hasSpatialTransform(
                  node,
                  includeRotation: false,
                )) ||
            FrameProjection.hasSpatialAncestors(projectionAncestors);
        var closesOwnProjectionClip = false;
        if (node.type == NodeType.frame && node.payload is FramePayload) {
          final framePayload = node.payload as FramePayload;
          if (framePayload.clipContent && hasSpatialProjection) {
            final polygon = FrameProjection.projectNodePolygon(
              node,
              projectionAncestors,
            );
            if (polygon.length >= 3) {
              canvas.save();
              canvas.clipPath(_polygonPath(polygon));
              closesOwnProjectionClip = true;
            }
          }
        }
        // NodePainter receives frameAncestors below and applies the
        // ancestor projection itself (canvasMatrixForAncestors/Frame +
        // child translate). Applying _projectedCanvasMatrix here as well
        // double-transformed projected children off-canvas.
        var hasLayerBlur = false;
        if (node.type == NodeType.frame && node.payload is FramePayload) {
          final framePayload = node.payload as FramePayload;
          final layerBlur = framePayload.effectiveEffects
              .where(
                (effect) =>
                    effect.visible &&
                    effect.type == FrameEffectType.layerBlur &&
                    effect.blurRadius > 0,
              )
              .fold<double>(0, (radius, effect) => radius + effect.blurRadius);
          if (layerBlur > 0) {
            hasLayerBlur = true;
            final restoresClip = clippingFrames.isNotEmpty;
            if (restoresClip) {
              canvas.save();
            }
            canvas.saveLayer(
              node.bounds.inflate(layerBlur * 3),
              Paint()
                ..imageFilter = ui.ImageFilter.blur(
                  sigmaX: layerBlur,
                  sigmaY: layerBlur,
                ),
            );
            activeFrameBlurLayers.add((node.id, restoresClip));
            deferClippingRestore = restoresClip;
          }
        }
        final nodeBackdropColor = NodePainter.resolveBackdropColor(
          nodeToPaint,
          nodeMap,
          parentIds: parentIds,
          fallbackCanvasColor: palette.canvas,
        );
        final isNodeSelected = selectedNodeIds.contains(nodeToPaint.id);
        final nodeStyleOverride = styleOverrides?[nodeToPaint.id];
        final canCacheNode =
            pictureCache != null &&
            !pictureCache!.isDisposed &&
            node.id != editingNodeId &&
            motionTimeline?.isPlaying != true &&
            !hasVectorMask &&
            !hasSpatialProjection &&
            !hasLayerBlur &&
            !spinnerAngleOverrides.containsKey(node.id) &&
            activePeek.isIdle &&
            !(privateModeMaskStickies &&
                nodeToPaint.type == NodeType.stickyNote) &&
            !_isNodeWaitingForImageCache(nodeToPaint, imageCache);

        if (canCacheNode) {
          final cacheKey = _nodePictureCacheKey(
            nodeToPaint,
            lodLevel: lodLevel,
            palette: palette,
            backdropColor: nodeBackdropColor,
            isSelected: isNodeSelected,
            showEditorGuides: effectiveShowEditorGuides,
            textPathNode: textPathNode,
            designTokens: designTokens,
            styleOverride: nodeStyleOverride,
            textZoomScale: atelierTextZoomScale,
            imageCacheGeneration: imageCache?.generation ?? 0,
          );
          final picture = pictureCache!.getOrRecord(cacheKey, (recordCanvas) {
            recordCanvas.translate(-nodeToPaint.x, -nodeToPaint.y);
            NodePainter.paint(
              recordCanvas,
              nodeToPaint,
              renderTokens: palette,
              backdropColor: nodeBackdropColor,
              textPathNode: textPathNode,
              designTokens: designTokens,
              imageCache: imageCache,
              isSelected: isNodeSelected,
              showEditorGuides: effectiveShowEditorGuides,
              frameAncestors: projectionAncestors,
              stackiStyleOverride: nodeStyleOverride,
              textZoomScale: atelierTextZoomScale,
              moodboardPeekState: activePeek,
            );
          }, nodeId: nodeToPaint.id);
          canvas.save();
          canvas.translate(nodeToPaint.x, nodeToPaint.y);
          canvas.drawPicture(picture);
          canvas.restore();
        } else {
          NodePainter.paint(
            canvas,
            nodeToPaint,
            renderTokens: palette,
            backdropColor: nodeBackdropColor,
            textPathNode: textPathNode,
            designTokens: designTokens,
            imageCache: imageCache,
            isSelected: isNodeSelected,
            showEditorGuides: effectiveShowEditorGuides,
            // NodePainter applies the ancestor projection itself; do not
            // also apply _projectedCanvasMatrix above (double transform).
            frameAncestors: projectionAncestors,
            stackiStyleOverride: nodeStyleOverride,
            textZoomScale: atelierTextZoomScale,
            moodboardPeekState: activePeek,
          );
        }
        if (privateModeMaskStickies &&
            nodeToPaint.type == NodeType.stickyNote) {
          _paintPrivateModeStickyMask(canvas, nodeToPaint, palette);
        }
        if (clippingFrames.isNotEmpty && !deferClippingRestore) {
          canvas.restore();
        }
        // projectedNode no longer opens a save here (see above); the
        // legacy restore is kept balanced by closesOwnProjectionClip.
        if (closesOwnProjectionClip) canvas.restore();
        if (hasVectorMask) {
          _paintVectorMask(
            canvas,
            vectorMask!,
            vectorMaskPayload,
            maskMode: (nodeToPaint.payload as VectorPathPayload).maskMode,
            layerBounds: maskLayerBounds,
          );
          canvas.restore();
        }
      }
    }
    while (activeFrameBlurLayers.isNotEmpty) {
      final (_, restoresClip) = activeFrameBlurLayers.removeLast();
      canvas.restore();
      if (restoresClip) canvas.restore();
    }

    if (renderEdges && !renderTopLevelEdgesOnly) {
      paintFilteredEdges(contained: true);
    }

    if (renderForeground) {
      // Paint real-time ephemeral layers
      _paintSelectedFrameLayoutGrids(canvas);
      _paintActiveBrushStroke(canvas);
      _paintCreationPreview(canvas);
      _paintConnectorPreview(canvas);
      _paintConnectorControls(canvas, palette);
      _paintConnectorSnapTarget(canvas, palette);
      _paintPenPathPreview(canvas);
      _paintBrushCursor(canvas);

      _paintSelectionHighlights(canvas);
      _paintMotionPaths(canvas, palette);
      _paintStackiOverlays(canvas, layoutSnapshot: layoutSnapshot);
      _paintQuickCreateHandles(canvas, palette);
      _paintAutoLayoutDropZone(canvas, palette);
      _paintSelectionDimensionsBadge(canvas);
      _paintSnapGuides(canvas, worldViewportRect);
      _paintMeasurements(canvas);
      _paintRemoteSelections(canvas);

      for (final cursor in cursors) {
        CursorPainter.paint(canvas, cursor, viewport.zoom);
      }

      _paintCursorChatBubbles(canvas, palette);
      _paintEmojiReactions(canvas, palette);

      final safeMarqueeZoom = viewport.zoom.isFinite && viewport.zoom > 0
          ? viewport.zoom
          : 1.0;
      final activeMarquee = _liveSelectionMarquee;
      if (activeMarquee != null) {
        final marqueeFill = Paint()
          ..color = palette.selection.withValues(alpha: 0.12)
          ..style = PaintingStyle.fill;
        final marqueeStroke = Paint()
          ..color = palette.selection
          ..style = PaintingStyle.stroke
          ..strokeWidth =
              CanvasSelectionGeometry.selectionOutlineStrokeWidth /
              safeMarqueeZoom;

        canvas.drawRect(activeMarquee, marqueeFill);
        canvas.drawRect(activeMarquee, marqueeStroke);
      }
    }

    canvas.restore();
  }

  Float64List? _projectedCanvasMatrix(
    CanvasNode node,
    List<CanvasNode> ancestors,
  ) {
    final hasOwnProjection =
        node.type == NodeType.frame &&
        FrameProjection.hasSpatialTransform(node, includeRotation: false);
    final hasAncestorProjection = FrameProjection.hasSpatialAncestors(
      ancestors,
    );
    if (!hasOwnProjection && !hasAncestorProjection) return null;
    if (hasOwnProjection) {
      final transform =
          (node.payload as FramePayload).transform3d ??
          const Frame3DTransform();
      return FrameProjection.canvasMatrixForFrame(node, ancestors, transform);
    }
    if (hasAncestorProjection) {
      return FrameProjection.canvasMatrixForNode(node, ancestors);
    }
    return null;
  }

  static Path _polygonPath(List<Offset> polygon) {
    if (polygon.length < 3) return Path();
    final path = Path()..moveTo(polygon.first.dx, polygon.first.dy);
    for (final point in polygon.skip(1)) {
      path.lineTo(point.dx, point.dy);
    }
    return path..close();
  }

  void _paintSelectedFrameLayoutGrids(Canvas canvas) {
    for (final frame in nodes) {
      if ((!showAllFrameGuides && !selectedNodeIds.contains(frame.id)) ||
          !frame.visible ||
          frame.type != NodeType.frame ||
          frame.payload is! FramePayload) {
        continue;
      }

      final payload = frame.payload as FramePayload;
      // Single paint pass below; _paintGridGuides previously painted the
      // same guides a second time (double alpha compositing).
      final visibleGuides = payload.effectiveLayoutGuides
          .where((guide) => guide.visible)
          .toList(growable: false);
      if (visibleGuides.isEmpty) continue;

      canvas.save();
      final projectionAncestors = FrameProjection.ancestorsFor(frame, {
        for (final node in nodes) node.id: node,
      });
      final projectionMatrix = _projectedCanvasMatrix(
        frame,
        projectionAncestors,
      );
      if (projectionMatrix != null) {
        FrameProjection.applyMatrix(canvas, projectionMatrix);
      } else {
        canvas.translate(frame.x, frame.y);
        if (frame.rotation != 0.0) {
          canvas.translate(frame.width / 2, frame.height / 2);
          canvas.rotate(frame.rotation);
          canvas.translate(-frame.width / 2, -frame.height / 2);
        }
      }

      final frameRect = Rect.fromLTWH(0, 0, frame.width, frame.height);
      final projection = payload.transform3d ?? const Frame3DTransform();
      if (projectionMatrix != null &&
          (projection.rotationX != 0 ||
              projection.rotationY != 0 ||
              projection.perspective != 0)) {
        canvas.clipPath(
          _polygonPath(
            FrameProjection.projectPolygon(
              frame,
              projectionAncestors,
              projection,
            ),
          ),
        );
      } else {
        canvas.clipRRect(
          RRect.fromRectAndRadius(
            frameRect,
            Radius.circular(payload.cornerRadius),
          ),
        );
      }
      for (final guide in visibleGuides) {
        _paintFrameLayoutGuide(canvas, frameRect, guide);
      }
      canvas.restore();
    }
  }

  void _paintFrameLayoutGuide(
    Canvas canvas,
    Rect frameRect,
    FrameLayoutGuide guide,
  ) {
    final color = guide.color.withValues(
      alpha: guide.opacity.clamp(0.0, 1.0).toDouble(),
    );
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0 / viewport.zoom.clamp(0.1, 8.0);

    switch (guide.type) {
      case FrameLayoutGridType.grid:
        final step = guide.size.clamp(2.0, 256.0).toDouble();
        for (var x = step; x < frameRect.width; x += step) {
          canvas.drawLine(Offset(x, 0), Offset(x, frameRect.height), stroke);
        }
        for (var y = step; y < frameRect.height; y += step) {
          canvas.drawLine(Offset(0, y), Offset(frameRect.width, y), stroke);
        }
      case FrameLayoutGridType.columns:
        final count = guide.count.clamp(1, 24).toInt();
        final margin = guide.margin.clamp(0.0, frameRect.width / 2).toDouble();
        final gutter = guide.gutter.clamp(0.0, frameRect.width).toDouble();
        final availableWidth =
            frameRect.width - margin * 2 - gutter * (count - 1);
        final contentHeight = (frameRect.height - margin * 2).clamp(
          0.0,
          frameRect.height,
        );
        if (availableWidth <= 0 || contentHeight <= 0) return;
        final width = availableWidth / count;
        final fill = Paint()
          ..color = color
          ..style = PaintingStyle.fill;
        for (var index = 0; index < count; index++) {
          canvas.drawRect(
            Rect.fromLTWH(
              margin + index * (width + gutter),
              margin,
              width,
              contentHeight,
            ),
            fill,
          );
        }
      case FrameLayoutGridType.rows:
        final count = guide.count.clamp(1, 24).toInt();
        final margin = guide.margin.clamp(0.0, frameRect.height / 2).toDouble();
        final gutter = guide.gutter.clamp(0.0, frameRect.height).toDouble();
        final availableHeight =
            frameRect.height - margin * 2 - gutter * (count - 1);
        final contentWidth = (frameRect.width - margin * 2).clamp(
          0.0,
          frameRect.width,
        );
        if (availableHeight <= 0 || contentWidth <= 0) return;
        final height = availableHeight / count;
        final fill = Paint()
          ..color = color
          ..style = PaintingStyle.fill;
        for (var index = 0; index < count; index++) {
          canvas.drawRect(
            Rect.fromLTWH(
              margin,
              margin + index * (height + gutter),
              contentWidth,
              height,
            ),
            fill,
          );
        }
    }
  }

  /// Clips to a frame boundary while preserving the child's current canvas
  /// transform. The path is transformed instead of the canvas so a child
  /// that already carries its own rotation is not rotated twice.
  static void clipToFrame(
    Canvas canvas, {
    required Rect frameRect,
    required double rotation,
    required double cornerRadius,
  }) {
    if (!rotation.isFinite || rotation == 0.0) {
      if (cornerRadius > 0) {
        canvas.clipRRect(
          RRect.fromRectAndRadius(frameRect, Radius.circular(cornerRadius)),
        );
      } else {
        canvas.clipRect(frameRect);
      }
      return;
    }
    canvas.clipPath(
      rotatedFrameClipPath(
        frameRect: frameRect,
        rotation: rotation,
        cornerRadius: cornerRadius,
      ),
    );
  }

  static Path rotatedFrameClipPath({
    required Rect frameRect,
    required double rotation,
    required double cornerRadius,
  }) {
    final path = Path();
    if (cornerRadius > 0) {
      path.addRRect(
        RRect.fromRectAndRadius(frameRect, Radius.circular(cornerRadius)),
      );
    } else {
      path.addRect(frameRect);
    }

    if (!rotation.isFinite || rotation == 0.0) return path;
    final center = frameRect.center;
    final cosine = math.cos(rotation);
    final sine = math.sin(rotation);
    // Path.transform takes a column-major 4x4 matrix:
    //   x' = m[0]*x + m[4]*y + m[12], y' = m[1]*x + m[5]*y + m[13].
    // Rotating about the center by +rotation in canvas space
    // (x' = cx + (x-cx)cos - (y-cy)sin, y' = cy + (x-cx)sin + (y-cy)cos)
    // needs m[4] = -sin. The previous matrix had m[4] = +sin AND
    // m[1] = +sin, which shears the rect (x' grows with both x and y)
    // instead of rotating it, pushing the clip off the child pixels.
    final translateX = center.dx - cosine * center.dx + sine * center.dy;
    final translateY = center.dy - sine * center.dx - cosine * center.dy;
    return path.transform(
      Float64List.fromList([
        cosine,
        sine,
        0,
        0,
        -sine,
        cosine,
        0,
        0,
        0,
        0,
        1,
        0,
        translateX,
        translateY,
        0,
        1,
      ]),
    );
  }

  static Rect _maskLayerBounds(CanvasNode node, CanvasNode mask) {
    final nodeBounds = _rotatedNodeBounds(node);
    final maskBounds = _rotatedNodeBounds(mask);
    final left = math.min(nodeBounds.left, maskBounds.left);
    final top = math.min(nodeBounds.top, maskBounds.top);
    final right = math.max(nodeBounds.right, maskBounds.right);
    final bottom = math.max(nodeBounds.bottom, maskBounds.bottom);
    return Rect.fromLTRB(left, top, right, bottom).inflate(1.0);
  }

  static Rect _rotatedNodeBounds(CanvasNode node) {
    final cosine = math.cos(node.rotation).abs();
    final sine = math.sin(node.rotation).abs();
    final width = node.width * cosine + node.height * sine;
    final height = node.width * sine + node.height * cosine;
    final center = Offset(
      node.x + node.width / 2.0,
      node.y + node.height / 2.0,
    );
    return Rect.fromCenter(center: center, width: width, height: height);
  }

  static void _paintVectorMask(
    Canvas canvas,
    CanvasNode maskNode,
    VectorPathPayload maskPayload, {
    required VectorMaskMode maskMode,
    required Rect layerBounds,
  }) {
    final path = maskPayload.toPath(closeOpenSubpaths: true);
    if (maskPayload.allSubpaths.isEmpty) return;

    final maskPaint = Paint()
      ..style = PaintingStyle.fill
      ..colorFilter = ColorFilter.matrix(
        _vectorMaskColorFilterMatrix(maskMode),
      );
    if (maskPayload.isGradientFill) {
      final colors = [maskPayload.fill, maskPayload.gradientEndColor];
      final bounds = Rect.fromLTWH(0, 0, maskNode.width, maskNode.height);
      maskPaint.shader = switch (maskPayload.gradientType) {
        FillType.radialGradient => RadialGradient(
          colors: colors,
        ).createShader(bounds),
        FillType.angularGradient => SweepGradient(
          colors: colors,
        ).createShader(bounds),
        _ => LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: colors,
        ).createShader(bounds),
      };
    } else {
      maskPaint.color = maskPayload.fill;
    }

    canvas.saveLayer(layerBounds, Paint()..blendMode = BlendMode.dstIn);
    canvas.save();
    canvas.translate(maskNode.x, maskNode.y);
    if (maskNode.rotation != 0.0) {
      canvas.translate(maskNode.width / 2.0, maskNode.height / 2.0);
      canvas.rotate(maskNode.rotation);
      canvas.translate(-maskNode.width / 2.0, -maskNode.height / 2.0);
    }
    canvas.drawPath(path, maskPaint);
    canvas.restore();
    canvas.restore();
  }

  static List<double> _vectorMaskColorFilterMatrix(VectorMaskMode mode) {
    switch (mode) {
      case VectorMaskMode.alpha:
        return const [
          1,
          0,
          0,
          0,
          0,
          0,
          1,
          0,
          0,
          0,
          0,
          0,
          1,
          0,
          0,
          0,
          0,
          0,
          1,
          0,
        ];
      case VectorMaskMode.luminance:
        return const [
          1,
          0,
          0,
          0,
          0,
          0,
          1,
          0,
          0,
          0,
          0,
          0,
          1,
          0,
          0,
          0.2126,
          0.7152,
          0.0722,
          0,
          0,
        ];
      case VectorMaskMode.invertedLuminance:
        return const [
          1,
          0,
          0,
          0,
          0,
          0,
          1,
          0,
          0,
          0,
          0,
          0,
          1,
          0,
          0,
          -0.2126,
          -0.7152,
          -0.0722,
          0,
          255,
        ];
    }
  }

  void _paintRemoteSelections(Canvas canvas) {
    final nodesById = {for (final node in nodes) node.id: node};
    for (final cursor in cursors) {
      final selectedIds = <String>{
        ...cursor.selectedNodeIds,
        if (cursor.selectedNodeId != null) cursor.selectedNodeId!,
      };
      if (selectedIds.isEmpty) continue;
      final paint = Paint()
        ..color = cursor.userColor.withValues(alpha: 0.75)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0 / viewport.zoom;
      for (final nodeId in selectedIds) {
        final node = nodesById[nodeId];
        if (node == null) continue;
        canvas.drawRRect(
          RRect.fromRectAndRadius(node.bounds, const Radius.circular(4)),
          paint,
        );
      }
    }
  }

  void _paintActiveBrushStroke(Canvas canvas) {
    final points = _liveBrushStroke;
    if (points.isEmpty) return;
    if (activeBrushType == BrushType.eraser) return;

    final safeScale = viewport.zoom.isFinite && viewport.zoom > 0
        ? viewport.zoom
        : 1.0;

    canvas.save();
    if (safeScale != 1.0) {
      canvas.scale(1.0 / safeScale, 1.0 / safeScale);
    }
    NodePainter.paintBrushStroke(
      canvas,
      points: points,
      inputPoints: _liveBrushSamples,
      engineConfig: activeBrushEngineConfig,
      brushType: activeBrushType,
      strokeColor: activeBrushColor,
      strokeWidth: activeBrushWidth,
      opacity: activeBrushOpacity,
      isSmoothed: activeBrushSmooth,
      safeScale: safeScale,
      paperColor: (renderTokens ?? CanvasRenderTokens.dark).canvas,
    );
    canvas.restore();
  }

  void _paintBrushCursor(Canvas canvas) {
    final palette = renderTokens ?? CanvasRenderTokens.dark;
    final pos = _liveBrushCursorPosition;
    if (pos == null) return;

    final double radius = switch (activeBrushType) {
      BrushType.highlighter ||
      BrushType.dryRoller ||
      BrushType.fxGlow => activeBrushWidth * 1.25,
      BrushType.watercolor ||
      BrushType.airbrushLinear ||
      BrushType.bristlesLargeSmooth ||
      BrushType.bristlesGlaze ||
      BrushType.wetBristles ||
      BrushType.wetPaintPlus => activeBrushWidth * 0.9,
      BrushType.fudeBrush ||
      BrushType.inkSumiE ||
      BrushType.bristlesFlatRough ||
      BrushType.bristlesFlat ||
      BrushType.rgbaImpasto => activeBrushWidth * 0.75,
      BrushType.oilPastel ||
      BrushType.chalkGrainy ||
      BrushType.charcoalSoft ||
      BrushType.pencil4B ||
      BrushType.pencilTilted => activeBrushWidth * 0.65,
      BrushType.maruPen ||
      BrushType.inkPrecision ||
      BrushType.basicDetails ||
      BrushType.pencilHard => activeBrushWidth * 0.35,
      _ => activeBrushWidth / 2.0,
    };

    final outlinePaint = Paint()
      ..color = activeBrushColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5 / viewport.zoom;

    if (activeBrushType == BrushType.eraser) {
      outlinePaint.color = palette.danger;
      final fillPaint = Paint()
        ..color = palette.danger.withValues(alpha: 0.12)
        ..style = PaintingStyle.fill;
      canvas.drawCircle(pos, radius, fillPaint);
      canvas.drawCircle(pos, radius, outlinePaint);
      return;
    }

    switch (activeBrushType) {
      case BrushType.marker:
      case BrushType.markerDry:
      case BrushType.highlighter:
      case BrushType.oilPastel:
      case BrushType.chalkGrainy:
      case BrushType.waxCrayon:
      case BrushType.pixelArt:
      case BrushType.pixelDither:
      case BrushType.bristlesFlat:
      case BrushType.bristlesFlatRough:
      case BrushType.bristlesGlaze:
      case BrushType.dryRoller:
        canvas.drawRect(
          Rect.fromCenter(center: pos, width: radius * 2, height: radius * 2),
          outlinePaint,
        );
        break;
      case BrushType.airbrush:
      case BrushType.airbrushLinear:
      case BrushType.watercolor:
      case BrushType.wetBristles:
      case BrushType.wetBristlesRough:
      case BrushType.wetPaintPlus:
      case BrushType.wetTexturedSoft:
      case BrushType.fxGlow:
      case BrushType.fxSprayMist:
      case BrushType.stampClouds:
        final fillPaint = Paint()
          ..color = activeBrushColor.withValues(alpha: 0.15)
          ..style = PaintingStyle.fill;
        canvas.drawCircle(pos, radius, fillPaint);
        canvas.drawCircle(pos, radius, outlinePaint);
        break;
      case BrushType.calligraphy:
      case BrushType.fudeBrush:
      case BrushType.inkSumiE:
      case BrushType.quillFeather:
      case BrushType.wetKnife:
      case BrushType.pencilTilted:
        final calPaint = Paint()
          ..color = activeBrushColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0 / viewport.zoom;
        canvas.drawLine(
          pos - Offset(radius, radius),
          pos + Offset(radius, radius),
          calPaint,
        );
        break;
      case BrushType.blenderRake:
        canvas.drawCircle(
          pos,
          radius,
          outlinePaint..color = activeBrushColor.withValues(alpha: 0.72),
        );
        for (int i = -1; i <= 1; i++) {
          canvas.drawCircle(
            pos + Offset(i * radius * 0.45, 0),
            max(1.0, radius * 0.14),
            outlinePaint..style = PaintingStyle.fill,
          );
        }
        break;
      default:
        outlinePaint.color =
            KritaBrushCatalog.canvasFamily(activeBrushType) ==
                KritaBrushFamily.pencil
            ? activeBrushColor.withValues(alpha: 0.8)
            : activeBrushColor;
        canvas.drawCircle(pos, radius, outlinePaint);
        break;
    }
  }

  void _paintCreationPreview(Canvas canvas) {
    final palette = renderTokens ?? CanvasRenderTokens.dark;
    final arrowHover = _liveArrowHoverPosition;
    if (arrowDraftPoints.isNotEmpty) {
      final previewPoints = <Offset>[
        ...arrowDraftPoints,
        if (arrowHover != null &&
            (arrowHover - arrowDraftPoints.last).distance > 0.5)
          arrowHover,
      ];
      final strokePaint = Paint()
        ..color = palette.accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      if (previewPoints.length >= 2) {
        final previewPath = Path()
          ..moveTo(previewPoints.first.dx, previewPoints.first.dy);
        if (previewPoints.length >= 3) {
          ConnectorRouter.addCatmullRomCurve(previewPath, previewPoints);
        } else {
          previewPath.lineTo(previewPoints[1].dx, previewPoints[1].dy);
        }
        canvas.drawPath(previewPath, strokePaint);
        final fallbackAngle = atan2(
          previewPoints.last.dy - previewPoints[previewPoints.length - 2].dy,
          previewPoints.last.dx - previewPoints[previewPoints.length - 2].dx,
        );
        final endAngle = previewPoints.length >= 3
            ? ConnectorRouter.endpointAngle(
                previewPath,
                isStart: false,
                fallback: fallbackAngle,
              )
            : fallbackAngle;
        EdgePainter.paintLineMarker(
          canvas,
          previewPoints.last,
          endAngle,
          LineMarker.arrow,
          palette.accent,
          2.5,
        );
      }
      final pointFill = Paint()
        ..color = palette.canvas
        ..style = PaintingStyle.fill;
      final pointStroke = Paint()
        ..color = palette.accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6 / viewport.zoom;
      final pointRadius = 3.8 / viewport.zoom;
      for (final point in arrowDraftPoints) {
        canvas.drawCircle(point, pointRadius, pointFill);
        canvas.drawCircle(point, pointRadius, pointStroke);
      }
      return;
    }

    final linePreview = _liveCreationPreviewLine;
    if (linePreview != null) {
      final (p1, p2) = linePreview;
      final strokePaint = Paint()
        ..color = palette.accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5;

      canvas.drawLine(p1, p2, strokePaint);

      if (activeCreationTool == CanvasTool.arrow && p2 != p1) {
        EdgePainter.paintLineMarker(
          canvas,
          p2,
          atan2(p2.dy - p1.dy, p2.dx - p1.dx),
          LineMarker.arrow,
          palette.accent,
          2.5,
        );
      }
      return;
    }

    final rectPreview = _liveCreationPreviewRect;
    if (rectPreview == null || activeCreationTool == null) return;
    final rect = rectPreview;

    final previewFill = Paint()
      ..color = palette.text.withValues(alpha: 0.14)
      ..style = PaintingStyle.fill;

    final previewStroke = Paint()
      ..color = palette.text
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5 / viewport.zoom;

    if (activeCreationTool == CanvasTool.diagramShape &&
        activeDiagramShapeId != null) {
      final shapeRect = DiagramShapeCatalog.normalizeCreationRect(
        activeDiagramShapeId,
        rect,
      );
      final path = DiagramShapeCatalog.resolve(
        activeDiagramShapeId!,
      ).buildPath(shapeRect.size);
      canvas.drawPath(path.shift(shapeRect.topLeft), previewFill);
      canvas.drawPath(path.shift(shapeRect.topLeft), previewStroke);
      return;
    }

    switch (activeCreationTool!) {
      case CanvasTool.rectangle:
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(4)),
          previewFill,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(4)),
          previewStroke,
        );
        break;
      case CanvasTool.ellipse:
        canvas.drawOval(rect, previewFill);
        canvas.drawOval(rect, previewStroke);
        break;
      case CanvasTool.diamond:
        final path = Path()
          ..moveTo(rect.center.dx, rect.top)
          ..lineTo(rect.right, rect.center.dy)
          ..lineTo(rect.center.dx, rect.bottom)
          ..lineTo(rect.left, rect.center.dy)
          ..close();
        canvas.drawPath(path, previewFill);
        canvas.drawPath(path, previewStroke);
        break;
      case CanvasTool.cylinder:
        final capHeight = (rect.height * 0.25).clamp(8.0, 24.0);
        canvas.drawRect(
          Rect.fromLTWH(
            rect.left,
            rect.top + capHeight / 2,
            rect.width,
            rect.height - capHeight,
          ),
          previewFill,
        );
        canvas.drawOval(
          Rect.fromLTWH(rect.left, rect.top, rect.width, capHeight),
          previewFill,
        );
        canvas.drawOval(
          Rect.fromLTWH(
            rect.left,
            rect.bottom - capHeight,
            rect.width,
            capHeight,
          ),
          previewFill,
        );
        canvas.drawRect(
          Rect.fromLTWH(
            rect.left,
            rect.top + capHeight / 2,
            rect.width,
            rect.height - capHeight,
          ),
          previewStroke,
        );
        canvas.drawOval(
          Rect.fromLTWH(rect.left, rect.top, rect.width, capHeight),
          previewStroke,
        );
        canvas.drawOval(
          Rect.fromLTWH(
            rect.left,
            rect.bottom - capHeight,
            rect.width,
            capHeight,
          ),
          previewStroke,
        );
        break;
      case CanvasTool.parallelogram:
        final offset = (rect.width * 0.2).clamp(10.0, 25.0);
        final path = Path()
          ..moveTo(rect.left + offset, rect.top)
          ..lineTo(rect.right, rect.top)
          ..lineTo(rect.right - offset, rect.bottom)
          ..lineTo(rect.left, rect.bottom)
          ..close();
        canvas.drawPath(path, previewFill);
        canvas.drawPath(path, previewStroke);
        break;
      case CanvasTool.stickyNote:
        final noteFill = Paint()
          ..color = CanvasBlueprintDefaults.stickyNoteBackground
          ..style = PaintingStyle.fill;
        canvas.drawRect(rect, noteFill);
        canvas.drawRect(rect, previewStroke);
        break;
      case CanvasTool.frame:
        final frameFill = Paint()
          ..color = palette.panelElevated.withValues(alpha: 0.85)
          ..style = PaintingStyle.fill;
        final frameStroke = Paint()
          ..color = palette.text
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5 / viewport.zoom;
        canvas.drawRect(rect, frameFill);
        canvas.drawRect(rect, frameStroke);
        break;
      case CanvasTool.text:
        canvas.drawRect(rect, previewFill);
        canvas.drawRect(rect, previewStroke);
        break;
      case CanvasTool.component:
        final compFill = Paint()
          ..color = palette.panelElevated.withValues(alpha: 0.9)
          ..style = PaintingStyle.fill;
        final compStroke = Paint()
          ..color = palette.text
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5 / viewport.zoom;
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(8)),
          compFill,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(8)),
          compStroke,
        );
        break;
      default:
        canvas.drawRect(rect, previewFill);
        canvas.drawRect(rect, previewStroke);
        break;
    }
  }

  void _paintConnectorControls(Canvas canvas, CanvasRenderTokens palette) {
    final nodeMap = {for (final node in nodes) node.id: node};
    for (final edge in edges) {
      if (!selectedNodeIds.contains(edge.id)) continue;
      final edgeToPaint = connectorEditPreview?.id == edge.id
          ? connectorEditPreview!
          : edge;
      EdgePainter.paintControls(
        canvas,
        edgeToPaint,
        nodeMap,
        zoom: viewport.zoom,
        renderTokens: palette,
      );
    }
  }

  void _paintConnectorSnapTarget(Canvas canvas, CanvasRenderTokens palette) {
    final point = connectorSnapPoint;
    if (point == null) return;
    final node = connectorSnapNodeId == null
        ? null
        : nodes
              .where((candidate) => candidate.id == connectorSnapNodeId)
              .firstOrNull;
    if (node != null) {
      final outline = Paint()
        ..color = palette.accent.withValues(alpha: 0.85)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.75 / viewport.zoom;
      final shapePath = ConnectorRouter.nodeWorldShapePath(node);
      canvas.drawPath(shapePath, outline);
      canvas.drawPath(
        shapePath,
        Paint()
          ..color = palette.accent.withValues(alpha: 0.06)
          ..style = PaintingStyle.fill,
      );

      final portRadius = 4.5 / viewport.zoom;
      final portFill = Paint()
        ..color = palette.canvas
        ..style = PaintingStyle.fill;
      final portStroke = Paint()
        ..color = palette.accent.withValues(alpha: 0.85)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5 / viewport.zoom;
      for (final port in ConnectorRouter.cardinalPorts(node)) {
        canvas.drawCircle(port.point, portRadius, portFill);
        canvas.drawCircle(port.point, portRadius, portStroke);
      }
    }
    final halo = Paint()
      ..color = palette.accent.withValues(alpha: 0.24)
      ..style = PaintingStyle.fill;
    final fill = Paint()
      ..color = palette.accent.withValues(alpha: 0.95)
      ..style = PaintingStyle.fill;
    final stroke = Paint()
      ..color = palette.canvas
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5 / viewport.zoom;
    canvas.drawCircle(point, 10.5 / viewport.zoom, halo);
    canvas.drawCircle(point, 5.5 / viewport.zoom, fill);
    canvas.drawCircle(point, 5.5 / viewport.zoom, stroke);
  }

  void _paintConnectorPreview(Canvas canvas) {
    final palette = renderTokens ?? CanvasRenderTokens.dark;
    final preview = _liveConnectorPreview;
    if (preview == null) return;
    final (start, end) = preview;

    final linePaint = Paint()
      ..color = palette.accent
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0 / viewport.zoom;

    // Draw dashed connection line
    final path = Path()
      ..moveTo(start.dx, start.dy)
      ..lineTo(end.dx, end.dy);

    canvas.drawPath(path, linePaint);

    final dotPaint = Paint()
      ..color = palette.accent
      ..style = PaintingStyle.fill;
    canvas.drawCircle(start, 4.0 / viewport.zoom, dotPaint);
    canvas.drawCircle(end, 4.0 / viewport.zoom, dotPaint);
  }

  void _paintPenPathPreview(Canvas canvas) {
    final palette = renderTokens ?? CanvasRenderTokens.dark;
    if (activePenPoints.isEmpty) return;

    final strokePaint = Paint()
      ..color = palette.info
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0 / viewport.zoom;

    final path = Path();
    path.moveTo(activePenPoints.first.point.dx, activePenPoints.first.point.dy);

    for (int i = 0; i < activePenPoints.length - 1; i++) {
      final p1 = activePenPoints[i];
      final p2 = activePenPoints[i + 1];
      final cp1 = p1.point + p1.handleOut;
      final cp2 = p2.point + p2.handleIn;
      path.cubicTo(cp1.dx, cp1.dy, cp2.dx, cp2.dy, p2.point.dx, p2.point.dy);
    }

    final penHover = _livePenHoverPosition;
    if (penHover != null && activePenPoints.isNotEmpty) {
      final last = activePenPoints.last;
      final cp1 = last.point + last.handleOut;
      path.cubicTo(
        cp1.dx,
        cp1.dy,
        penHover.dx,
        penHover.dy,
        penHover.dx,
        penHover.dy,
      );
    }

    canvas.drawPath(path, strokePaint);

    final handleLinePaint = Paint()
      ..color = palette.textMuted
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0 / viewport.zoom;

    final anchorPaint = Paint()
      ..color = palette.info
      ..style = PaintingStyle.fill;

    final handleDotPaint = Paint()
      ..color = palette.warning
      ..style = PaintingStyle.fill;

    for (int i = 0; i < activePenPoints.length; i++) {
      final bp = activePenPoints[i];
      // Highlight the first anchor with a pulsing close loop target if cursor is hovering near it
      final isFirst = i == 0;
      final isHoveringFirst =
          isFirst &&
          penHover != null &&
          activePenPoints.length >= 2 &&
          (penHover - bp.point).distance < 14.0;

      if (isHoveringFirst) {
        final closeGlow = Paint()
          ..color = palette.success.withValues(alpha: 0.4)
          ..style = PaintingStyle.fill;
        final closeBorder = Paint()
          ..color = palette.success
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0 / viewport.zoom;
        canvas.drawCircle(bp.point, 8.0 / viewport.zoom, closeGlow);
        canvas.drawCircle(bp.point, 8.0 / viewport.zoom, closeBorder);
      }

      // Draw anchor
      canvas.drawCircle(bp.point, 4.0 / viewport.zoom, anchorPaint);

      // Draw handles
      if (bp.handleIn != Offset.zero) {
        final inPos = bp.point + bp.handleIn;
        canvas.drawLine(bp.point, inPos, handleLinePaint);
        canvas.drawCircle(inPos, 3.0 / viewport.zoom, handleDotPaint);
      }
      if (bp.handleOut != Offset.zero) {
        final outPos = bp.point + bp.handleOut;
        canvas.drawLine(bp.point, outPos, handleLinePaint);
        canvas.drawCircle(outPos, 3.0 / viewport.zoom, handleDotPaint);
      }
    }
  }

  void _paintSnapGuides(Canvas canvas, Rect bounds) {
    final palette = renderTokens ?? CanvasRenderTokens.dark;
    final safeZoom = viewport.zoom <= 0 ? 1.0 : viewport.zoom;
    final guidePaint = Paint()
      ..color = palette.info
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0 / safeZoom;
    final markerPaint = Paint()
      ..color = palette.info
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3 / safeZoom
      ..strokeCap = StrokeCap.round;
    final crossArm = 3.2 / safeZoom;

    for (final guide in snapGuides) {
      if (guide.isVertical) {
        final yStart = guide.start ?? bounds.top;
        final yEnd = guide.end ?? bounds.bottom;
        canvas.drawLine(
          Offset(guide.position, yStart),
          Offset(guide.position, yEnd),
          guidePaint,
        );
      } else {
        final xStart = guide.start ?? bounds.left;
        final xEnd = guide.end ?? bounds.right;
        canvas.drawLine(
          Offset(xStart, guide.position),
          Offset(xEnd, guide.position),
          guidePaint,
        );
      }
      for (final pt in guide.markers) {
        canvas.drawLine(
          Offset(pt.dx - crossArm, pt.dy - crossArm),
          Offset(pt.dx + crossArm, pt.dy + crossArm),
          markerPaint,
        );
        canvas.drawLine(
          Offset(pt.dx + crossArm, pt.dy - crossArm),
          Offset(pt.dx - crossArm, pt.dy + crossArm),
          markerPaint,
        );
      }
    }
  }

  void _paintMeasurements(Canvas canvas) {
    final palette = renderTokens ?? CanvasRenderTokens.dark;
    if (measurements.isEmpty) return;

    final measurePaint = Paint()
      ..color = palette.danger
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0 / viewport.zoom;

    final tickLen = 4.0 / viewport.zoom;

    for (final m in measurements) {
      canvas.drawLine(m.a, m.b, measurePaint);

      final tickDir = m.isVertical ? const Offset(1, 0) : const Offset(0, 1);
      canvas.drawLine(
        m.a - tickDir * tickLen,
        m.a + tickDir * tickLen,
        measurePaint,
      );
      canvas.drawLine(
        m.b - tickDir * tickLen,
        m.b + tickDir * tickLen,
        measurePaint,
      );

      final labelText =
          '${m.distance.toStringAsFixed(m.distance >= 10 ? 0 : 1)} px';
      final tp = TextPainter(
        text: TextSpan(
          text: labelText,
          style: TextStyle(
            color: palette.text,
            fontSize: 11.0 / viewport.zoom,
            fontWeight: FontWeight.w600,
            fontFamily: 'monospace',
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

      final pad = 3.0 / viewport.zoom;
      final center = Offset((m.a.dx + m.b.dx) / 2, (m.a.dy + m.b.dy) / 2);
      final labelRect = Rect.fromCenter(
        center: center,
        width: tp.width + pad * 2,
        height: tp.height + pad * 2,
      );

      final bgPaint = Paint()..color = palette.danger;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          labelRect,
          Radius.circular(3.0 / viewport.zoom),
        ),
        bgPaint,
      );
      tp.paint(canvas, Offset(labelRect.left + pad, labelRect.top + pad));
    }
  }

  void _paintTextPathLabelControl(
    Canvas canvas, {
    required CanvasNode textNode,
    required CanvasNode pathNode,
    required CanvasNode coordinateNode,
    required CanvasRenderTokens palette,
  }) {
    final geometry = NodePainter.textPathLabelHandleGeometry(
      textNode,
      pathNode,
    );
    if (geometry == null) return;

    Offset toCoordinateLocal(Offset pathPoint) {
      final textLocal = NodePainter.textPathPointToNodeLocal(
        textNode,
        pathNode,
        pathPoint,
      );
      final world = CanvasNodeHitGeometry.toWorld(textNode, textLocal);
      return CanvasNodeHitGeometry.toLocal(coordinateNode, world);
    }

    final pathPoint = toCoordinateLocal(geometry.pathPoint);
    final handlePoint = toCoordinateLocal(geometry.handlePoint);
    final safeZoom = viewport.zoom.isFinite && viewport.zoom > 0
        ? viewport.zoom
        : 1.0;
    canvas.drawLine(
      pathPoint,
      handlePoint,
      Paint()
        ..color = palette.info.withValues(alpha: 0.75)
        ..strokeWidth =
            CanvasSelectionGeometry.selectionOutlineStrokeWidth / safeZoom,
    );
    final handleFill = Paint()
      ..color = palette.info
      ..style = PaintingStyle.fill;
    final handleStroke = Paint()
      ..color = palette.handle
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0 / safeZoom;
    canvas.drawCircle(
      handlePoint,
      CanvasSelectionGeometry.selectionHandleRadius / safeZoom,
      handleFill,
    );
    canvas.drawCircle(
      handlePoint,
      CanvasSelectionGeometry.selectionHandleRadius / safeZoom,
      handleStroke,
    );
  }

  void _paintSelectionHighlights(Canvas canvas) {
    final palette = renderTokens ?? CanvasRenderTokens.dark;
    final safeZoom = viewport.zoom.isFinite && viewport.zoom > 0
        ? viewport.zoom
        : 1.0;
    for (final node in nodes) {
      if (!selectedNodeIds.contains(node.id) || !node.visible) continue;
      if (node.type == NodeType.binder) continue;
      if (node.id == editingNodeId && node.type == NodeType.text) continue;
      // Physical skeuomorphic cards express selection via lifted 3D shadow and
      // rim lighting rather than 2D CAD wireframe outlines, dots, or badges.
      if (SkeuomorphicCardPainter.isSkeuomorphicCardType(node.type)) continue;

      canvas.save();
      final nodeMap = {for (final item in nodes) item.id: item};
      final ancestors = FrameProjection.ancestorsFor(node, nodeMap);
      final projectedMatrix = _projectedCanvasMatrix(node, ancestors);
      final ownFrameProjectionClip =
          node.type == NodeType.frame &&
          node.payload is FramePayload &&
          (FrameProjection.hasSpatialTransform(node, includeRotation: false) ||
              FrameProjection.hasSpatialAncestors(ancestors)) &&
          (node.payload as FramePayload).clipContent;
      if (ownFrameProjectionClip) {
        final polygon = FrameProjection.projectNodePolygon(node, ancestors);
        if (polygon.length >= 3) {
          canvas.save();
          canvas.clipPath(_polygonPath(polygon));
        }
      }
      if (projectedMatrix != null) {
        FrameProjection.applyMatrix(canvas, projectedMatrix);
      } else {
        canvas.translate(node.x, node.y);
        if (node.rotation != 0.0) {
          canvas.translate(node.width / 2, node.height / 2);
          canvas.rotate(node.rotation);
          canvas.translate(-node.width / 2, -node.height / 2);
        }
      }

      final outlinePaint = Paint()
        ..color = palette.selection
        ..style = PaintingStyle.stroke
        ..strokeWidth =
            CanvasSelectionGeometry.selectionOutlineStrokeWidth / safeZoom;

      final double handleRadius =
          CanvasSelectionGeometry.selectionHandleRadius / safeZoom;
      final handleFill = Paint()
        ..color = palette.handle
        ..style = PaintingStyle.fill;
      final handleStroke = Paint()
        ..color = palette.selection
        ..style = PaintingStyle.stroke
        ..strokeWidth =
            CanvasSelectionGeometry.selectionHandleStrokeWidth / safeZoom;

      if (showRotationHandle && selectedNodeIds.length == 1) {
        _paintRotationHandle(canvas, node, palette);
      }

      if (node.type == NodeType.vectorPath &&
          node.payload is VectorPathPayload) {
        final vp = node.payload as VectorPathPayload;
        if (vp.points.isNotEmpty) {
          final path = vp.toPath();

          final vectorGlow = Paint()
            ..color = palette.selection.withValues(alpha: 0.25)
            ..style = PaintingStyle.stroke
            ..strokeWidth = max(2.5, vp.strokeWidth + 2.5 / safeZoom)
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round;
          canvas.drawPath(path, vectorGlow);

          final handleLinePaint = Paint()
            ..color = palette.textMuted
            ..style = PaintingStyle.stroke
            ..strokeWidth =
                CanvasSelectionGeometry.selectionOutlineStrokeWidth / safeZoom;
          final handleDotFill = Paint()
            ..color = palette.warning
            ..style = PaintingStyle.fill;
          final handleDotStroke = Paint()
            ..color = palette.handle
            ..style = PaintingStyle.stroke
            ..strokeWidth =
                CanvasSelectionGeometry.selectionHandleStrokeWidth / safeZoom;

          final selectedAnchorFill = Paint()
            ..color = palette.selection
            ..style = PaintingStyle.fill;
          final selectedAnchorStroke = Paint()
            ..color = palette.handle
            ..style = PaintingStyle.stroke
            ..strokeWidth =
                (CanvasSelectionGeometry.selectionHandleStrokeWidth * 1.35) /
                safeZoom;
          final selectedAnchorHalo = Paint()
            ..color = palette.selection.withValues(alpha: 0.35)
            ..style = PaintingStyle.fill;

          final contours = vp.allSubpaths;
          final activeSelectedAnchor = selectedNodeIds.length == 1
              ? selectedVectorAnchor
              : null;

          for (
            var subpathIndex = 0;
            subpathIndex < contours.length;
            subpathIndex++
          ) {
            final contour = contours[subpathIndex];
            for (
              var pointIndex = 0;
              pointIndex < contour.length;
              pointIndex++
            ) {
              final bp = contour[pointIndex];
              final isSelectedAnchor =
                  activeSelectedAnchor != null &&
                  activeSelectedAnchor.subpathIndex == subpathIndex &&
                  activeSelectedAnchor.pointIndex == pointIndex;

              if (bp.handleIn != Offset.zero) {
                final inPos = bp.point + bp.handleIn;
                canvas.drawLine(bp.point, inPos, handleLinePaint);
                canvas.drawCircle(inPos, 2.4 / safeZoom, handleDotFill);
                canvas.drawCircle(inPos, 2.4 / safeZoom, handleDotStroke);
              }
              if (bp.handleOut != Offset.zero) {
                final outPos = bp.point + bp.handleOut;
                canvas.drawLine(bp.point, outPos, handleLinePaint);
                canvas.drawCircle(outPos, 2.4 / safeZoom, handleDotFill);
                canvas.drawCircle(outPos, 2.4 / safeZoom, handleDotStroke);
              }

              final radius = isSelectedAnchor
                  ? handleRadius * 1.35
                  : handleRadius;
              if (isSelectedAnchor) {
                canvas.drawCircle(bp.point, radius * 1.85, selectedAnchorHalo);
              }
              final fillPaint = isSelectedAnchor
                  ? selectedAnchorFill
                  : handleFill;
              final strokePaint = isSelectedAnchor
                  ? selectedAnchorStroke
                  : handleStroke;

              // Draw vertex anchor (square for sharp corners, circle for smooth/disconnected)
              if (bp.type == PointType.corner) {
                final rect = Rect.fromCenter(
                  center: bp.point,
                  width: radius * 2,
                  height: radius * 2,
                );
                canvas.drawRect(rect, fillPaint);
                canvas.drawRect(rect, strokePaint);
              } else {
                canvas.drawCircle(bp.point, radius, fillPaint);
                canvas.drawCircle(bp.point, radius, strokePaint);
              }
            }
          }
        }

        for (final linkedTextNode in nodes) {
          if (!linkedTextNode.visible ||
              linkedTextNode.locked ||
              selectedNodeIds.contains(linkedTextNode.id) ||
              linkedTextNode.payload is! TextPayload ||
              (linkedTextNode.payload as TextPayload).textPathNodeId !=
                  node.id) {
            continue;
          }
          _paintTextPathLabelControl(
            canvas,
            textNode: linkedTextNode,
            pathNode: node,
            coordinateNode: node,
            palette: palette,
          );
        }

        canvas.restore();
        continue;
      }

      if (node.type == NodeType.drawing && node.payload is DrawingPayload) {
        final dp = node.payload as DrawingPayload;
        if (dp.points.isNotEmpty) {
          final strokePath = dp.isSmoothed
              ? BrushPathSmoother.buildSmoothPath(dp.points)
              : BrushPathSmoother.buildLinearPath(dp.points);

          final strokeGlow = Paint()
            ..color = palette.selection.withValues(alpha: 0.25)
            ..style = PaintingStyle.stroke
            ..strokeWidth = max(2.5, dp.strokeWidth + 2.5 / safeZoom)
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round;

          canvas.drawPath(strokePath, strokeGlow);

          final pStart = dp.points.first;
          final pEnd = dp.points.last;

          canvas.drawCircle(pStart, handleRadius, handleFill);
          canvas.drawCircle(pStart, handleRadius, handleStroke);
          canvas.drawCircle(pEnd, handleRadius, handleFill);
          canvas.drawCircle(pEnd, handleRadius, handleStroke);

          for (final idx in dp.controlPointIndices) {
            if (idx >= 0 && idx < dp.points.length) {
              final pt = dp.points[idx];
              final cpFill = Paint()
                ..color = const Color(0xFFF97316)
                ..style = PaintingStyle.fill;
              final cpStroke = Paint()
                ..color = palette.handle
                ..style = PaintingStyle.stroke
                ..strokeWidth =
                    CanvasSelectionGeometry.selectionHandleStrokeWidth /
                    safeZoom;
              canvas.drawCircle(pt, handleRadius, cpFill);
              canvas.drawCircle(pt, handleRadius, cpStroke);
            }
          }
        }

        canvas.restore();
        continue;
      }

      if (node.type == NodeType.line || node.type == NodeType.arrow) {
        final p = node.payload is ShapePayload
            ? node.payload as ShapePayload
            : null;
        final sx = p != null ? p.startXRatio : 0.0;
        final sy = p != null ? p.startYRatio : 0.0;
        final ex = p != null ? p.endXRatio : 1.0;
        final ey = p != null ? p.endYRatio : 1.0;
        final pStart = Offset(sx * node.width, sy * node.height);
        final pEnd = Offset(ex * node.width, ey * node.height);

        final linePath = Path();
        final midX = (pStart.dx + pEnd.dx) / 2;
        final midY = (pStart.dy + pEnd.dy) / 2;
        Offset curveHandlePt = Offset(midX, midY);
        List<Offset>? orthogonalHandlePoints;
        if (p?.lineRouting == LineRouting.orthogonal) {
          final route = CanvasNodeHitGeometry.orthogonalRoutePoints(node);
          linePath.moveTo(route.first.dx, route.first.dy);
          for (final point in route.skip(1)) {
            linePath.lineTo(point.dx, point.dy);
          }
          orthogonalHandlePoints =
              CanvasNodeHitGeometry.orthogonalSegmentHandlePoints(node);
        } else if (p?.lineRouting == LineRouting.curved) {
          final depth = p?.curveDepth ?? 0.25;
          final tangentOffset = p?.curveTangentOffset ?? 0.0;
          final controlPt = CanvasNodeHitGeometry.lineCurveControlPoint(
            pStart,
            pEnd,
            depth,
            curveTangentOffset: tangentOffset,
          );
          curveHandlePt = Offset(
            0.25 * pStart.dx + 0.5 * controlPt.dx + 0.25 * pEnd.dx,
            0.25 * pStart.dy + 0.5 * controlPt.dy + 0.25 * pEnd.dy,
          );
          linePath.moveTo(pStart.dx, pStart.dy);
          linePath.quadraticBezierTo(
            controlPt.dx,
            controlPt.dy,
            pEnd.dx,
            pEnd.dy,
          );
        } else {
          linePath.moveTo(pStart.dx, pStart.dy);
          linePath.lineTo(pEnd.dx, pEnd.dy);
        }

        final lineSelectionGlow = Paint()
          ..color = palette.selection.withValues(alpha: 0.25)
          ..style = PaintingStyle.stroke
          ..strokeWidth = max(2.5, (p?.strokeWidth ?? 2.0) + 2.5) / safeZoom
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round;

        canvas.drawPath(linePath, lineSelectionGlow);

        // Orthogonal routes expose one drag handle per straight segment.
        final attachedRing = Paint()
          ..color = palette.accent.withValues(alpha: 0.9)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1 / safeZoom;
        final attachedRingRadius = handleRadius + (1.75 / safeZoom);
        if (p?.startBindingNodeId != null) {
          canvas.drawCircle(pStart, attachedRingRadius, attachedRing);
        }
        canvas.drawCircle(pStart, handleRadius, handleFill);
        canvas.drawCircle(pStart, handleRadius, handleStroke);
        for (final handlePoint in orthogonalHandlePoints ?? [curveHandlePt]) {
          canvas.drawCircle(handlePoint, handleRadius, handleFill);
          canvas.drawCircle(handlePoint, handleRadius, handleStroke);
        }
        if (p?.endBindingNodeId != null) {
          canvas.drawCircle(pEnd, attachedRingRadius, attachedRing);
        }
        canvas.drawCircle(pEnd, handleRadius, handleFill);
        canvas.drawCircle(pEnd, handleRadius, handleStroke);

        final labelHandleGeometry =
            CanvasNodeHitGeometry.lineLabelHandleGeometry(node);
        if (labelHandleGeometry != null) {
          final labelHandle = CanvasNodeHitGeometry.toLocal(
            node,
            labelHandleGeometry.handlePoint,
          );
          final pathPoint = CanvasNodeHitGeometry.toLocal(
            node,
            labelHandleGeometry.pathPoint,
          );
          canvas.drawLine(
            pathPoint,
            labelHandle,
            Paint()
              ..color = palette.info.withValues(alpha: 0.75)
              ..strokeWidth =
                  CanvasSelectionGeometry.selectionOutlineStrokeWidth /
                  safeZoom,
          );
          final labelHandleFill = Paint()
            ..color = palette.info
            ..style = PaintingStyle.fill;
          final labelHandleStroke = Paint()
            ..color = palette.handle
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.0 / safeZoom;
          canvas.drawCircle(labelHandle, handleRadius, labelHandleFill);
          canvas.drawCircle(labelHandle, handleRadius, labelHandleStroke);
        }

        canvas.restore();
        continue;
      }

      if (node.type == NodeType.text && node.payload is TextPayload) {
        final payload = node.payload as TextPayload;
        final pathNodeId = payload.textPathNodeId;
        final pathNode = pathNodeId == null
            ? null
            : nodes
                  .where((candidate) => candidate.id == pathNodeId)
                  .firstOrNull;
        if (pathNode != null && pathNode.payload is VectorPathPayload) {
          _paintTextPathLabelControl(
            canvas,
            textNode: node,
            pathNode: pathNode,
            coordinateNode: node,
            palette: palette,
          );
        }
      }

      final rect = CanvasNodeHitGeometry.shapeSelectionLocalBounds(node);
      final shapeOutlinePath = CanvasNodeHitGeometry.shapeOutlinePath(node);
      if (shapeOutlinePath != null) {
        final shapeOutlinePaint = Paint()
          ..color = outlinePaint.color
          ..style = PaintingStyle.stroke
          ..strokeWidth = outlinePaint.strokeWidth
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round;
        canvas.drawPath(shapeOutlinePath, shapeOutlinePaint);
      } else {
        canvas.drawRect(rect, outlinePaint);
      }

      final handles = [
        rect.topLeft,
        rect.topRight,
        rect.bottomRight,
        rect.bottomLeft,
      ];

      for (final h in handles) {
        canvas.drawCircle(h, handleRadius, handleFill);
        canvas.drawCircle(h, handleRadius, handleStroke);
      }

      // Figma-style interactive corner radius handle (inner circle)
      final shapePayload = node.payload is ShapePayload
          ? node.payload as ShapePayload
          : null;
      final diagramDefinition = shapePayload == null
          ? null
          : DiagramShapeCatalog.resolve(
              shapePayload.diagramShapeId ?? 'rectangle',
            );
      final cornerHandle = diagramDefinition?.cornerRadiusHandlePosition(
        Size(node.width, node.height),
        shapePayload?.cornerRadius ?? 0.0,
      );
      if (cornerHandle != null) {
        final cornerFill = Paint()
          ..color = const Color(0xFF3B82F6)
          ..style = PaintingStyle.fill;
        final cornerInner = Paint()
          ..color = palette.handle
          ..style = PaintingStyle.fill;

        canvas.drawCircle(cornerHandle, 2.6 / safeZoom, cornerFill);
        canvas.drawCircle(cornerHandle, 1.1 / safeZoom, cornerInner);
      }

      if (node.type == NodeType.ellipse && node.payload is ShapePayload) {
        final payload = node.payload as ShapePayload;
        Offset polar(double angle, double ratio) {
          final radians = (angle - 90.0) * pi / 180.0;
          return Offset(
            rect.center.dx + cos(radians) * rect.width / 2 * ratio,
            rect.center.dy + sin(radians) * rect.height / 2 * ratio,
          );
        }

        final arcHandles = [
          polar(payload.startAngle, 1.0),
          polar(payload.startAngle + payload.sweepAngle, 1.0),
          polar(
            payload.startAngle + payload.sweepAngle / 2,
            payload.innerRadiusRatio,
          ),
        ];
        final arcColors = [
          const Color(0xFFF97316),
          const Color(0xFFF97316),
          const Color(0xFF3B82F6),
        ];
        for (var i = 0; i < arcHandles.length; i++) {
          canvas.drawCircle(
            arcHandles[i],
            handleRadius,
            Paint()..color = arcColors[i],
          );
          canvas.drawCircle(
            arcHandles[i],
            1.2 / safeZoom,
            Paint()..color = palette.handle,
          );
        }
      } else if (node.type == NodeType.parallelogram &&
          node.payload is ShapePayload) {
        final payload = node.payload as ShapePayload;
        final skewOffset = (payload.skewRatio * node.width).clamp(
          -node.width * 0.48,
          node.width * 0.48,
        );
        final baseTopLeftX = skewOffset >= 0 ? skewOffset : 0.0;
        final skewHandlePos = Offset(baseTopLeftX, 0);

        final skewFill = Paint()
          ..color = const Color(0xFF10B981)
          ..style = PaintingStyle.fill;
        final skewInner = Paint()
          ..color = palette.handle
          ..style = PaintingStyle.fill;

        canvas.drawCircle(skewHandlePos, handleRadius, skewFill);
        canvas.drawCircle(skewHandlePos, 1.2 / safeZoom, skewInner);
      }

      canvas.restore();
      if (ownFrameProjectionClip) canvas.restore();
    }
  }

  /// Formats a rotation angle in radians as a compact integer degree readout
  /// normalized into `(-180, 180]`, avoiding `-0°`.
  static String formatRotationDegrees(double radians) {
    if (!radians.isFinite) return '0°';
    var degrees = (radians * 180.0 / math.pi) % 360.0;
    if (degrees > 180.0) degrees -= 360.0;
    if (degrees <= -180.0) degrees += 360.0;
    final rounded = degrees.round();
    final normalized = rounded == 0 ? 0 : (rounded == -180 ? 180 : rounded);
    return '$normalized°';
  }

  void _paintRotationHandle(
    Canvas canvas,
    CanvasNode node,
    CanvasRenderTokens palette,
  ) {
    final safeZoom = viewport.zoom.isFinite && viewport.zoom > 0
        ? viewport.zoom
        : 1.0;
    final bounds = CanvasNodeHitGeometry.shapeSelectionLocalBounds(node);
    final handleDistance =
        CanvasSelectionGeometry.rotationHandleDistance / safeZoom;
    final handleCenter = Offset(bounds.center.dx, bounds.top - handleDistance);
    final topCenter = bounds.topCenter;
    final handleRadius =
        CanvasSelectionGeometry.rotationHandleRadius / safeZoom;
    final active = isRotatingSelection;
    final stemPaint = Paint()
      ..color = palette.selection
      ..style = PaintingStyle.stroke
      ..strokeWidth =
          (active
              ? CanvasSelectionGeometry.selectionOutlineStrokeWidth * 1.35
              : CanvasSelectionGeometry.selectionOutlineStrokeWidth) /
          safeZoom;
    final fillPaint = Paint()
      ..color = active ? palette.selection : palette.handle
      ..style = PaintingStyle.fill;
    final borderPaint = Paint()
      ..color = palette.selection
      ..style = PaintingStyle.stroke
      ..strokeWidth =
          CanvasSelectionGeometry.selectionHandleStrokeWidth / safeZoom;
    final iconPaint = Paint()
      ..color = active
          ? ensureWcagTextContrast(palette.handle, palette.selection)
          : palette.selection
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.05 / safeZoom
      ..strokeCap = StrokeCap.round;

    canvas.drawLine(
      topCenter,
      handleCenter + Offset(0, handleRadius),
      stemPaint,
    );
    if (active) {
      canvas.drawCircle(
        handleCenter,
        handleRadius + 3.0 / safeZoom,
        Paint()
          ..color = palette.selection.withValues(alpha: 0.22)
          ..style = PaintingStyle.fill,
      );
    }
    canvas.drawCircle(handleCenter, handleRadius, fillPaint);
    canvas.drawCircle(handleCenter, handleRadius, borderPaint);

    final iconRadius = 2.25 / safeZoom;
    final iconRect = Rect.fromCircle(center: handleCenter, radius: iconRadius);
    const startAngle = -math.pi * 0.85;
    const sweepAngle = math.pi * 1.45;
    canvas.drawArc(iconRect, startAngle, sweepAngle, false, iconPaint);
    const arrowAngle = startAngle + sweepAngle;
    final arrowTip = Offset(
      handleCenter.dx + math.cos(arrowAngle) * iconRadius,
      handleCenter.dy + math.sin(arrowAngle) * iconRadius,
    );
    final tangent = Offset(-math.sin(arrowAngle), math.cos(arrowAngle));
    final arrowPath = Path()
      ..moveTo(arrowTip.dx, arrowTip.dy)
      ..lineTo(
        arrowTip.dx - tangent.dx * 1.7 / safeZoom,
        arrowTip.dy - tangent.dy * 1.7 / safeZoom,
      )
      ..lineTo(
        arrowTip.dx -
            tangent.dx * 1.7 / safeZoom -
            math.cos(arrowAngle) * 1.7 / safeZoom,
        arrowTip.dy -
            tangent.dy * 1.7 / safeZoom -
            math.sin(arrowAngle) * 1.7 / safeZoom,
      );
    canvas.drawPath(arrowPath, iconPaint);

    if (active) {
      _paintRotationDegreeBadge(canvas, node, handleCenter, palette, safeZoom);
    }
  }

  void _paintRotationDegreeBadge(
    Canvas canvas,
    CanvasNode node,
    Offset handleCenter,
    CanvasRenderTokens palette,
    double safeZoom,
  ) {
    final label = formatRotationDegrees(node.rotation);
    final parsedDegrees = int.tryParse(label.replaceAll('°', '')) ?? 0;
    final isCardinalSnap = parsedDegrees % 15 == 0;
    final bgColor = isCardinalSnap ? palette.selection : palette.panelElevated;
    final fgColor = ensureWcagTextContrast(
      isCardinalSnap ? palette.handle : palette.text,
      bgColor,
    );
    final borderColor = isCardinalSnap
        ? palette.selection
        : palette.selection.withValues(alpha: 0.72);

    final fontSize = 10.5 / safeZoom;
    final textPainter = TextPainter(
      text: TextSpan(
        text: label,
        style: TextStyle(
          fontFamily: AppTypography.monoFamily,
          fontSize: fontSize,
          fontWeight: FontWeight.w600,
          height: 1.0,
          letterSpacing: 0.2 / safeZoom,
          color: fgColor,
          fontFeatures: const [ui.FontFeature.tabularFigures()],
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();

    final padX = 6.0 / safeZoom;
    final padY = 4.0 / safeZoom;
    final badgeW = math.max(32.0 / safeZoom, textPainter.width + padX * 2);
    final badgeH = textPainter.height + padY * 2;
    final radius = Radius.circular(5.0 / safeZoom);
    final gap = (CanvasSelectionGeometry.rotationHandleRadius + 9.0) / safeZoom;

    canvas.save();
    canvas.translate(handleCenter.dx, handleCenter.dy);
    if (node.rotation.isFinite && node.rotation != 0.0) {
      // Keep the degree badge upright and readable regardless of node tilt.
      canvas.rotate(-node.rotation);
    }

    final badgeRect = Rect.fromLTWH(gap, -badgeH / 2, badgeW, badgeH);
    final badgeRRect = RRect.fromRectAndRadius(badgeRect, radius);

    canvas.drawRRect(
      badgeRRect.shift(Offset(0, 2.0 / safeZoom)),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.18)
        ..maskFilter = ui.MaskFilter.blur(ui.BlurStyle.normal, 4.0 / safeZoom),
    );
    canvas.drawRRect(
      badgeRRect,
      Paint()
        ..color = bgColor
        ..style = PaintingStyle.fill,
    );
    canvas.drawRRect(
      badgeRRect,
      Paint()
        ..color = borderColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0 / safeZoom,
    );
    textPainter.paint(
      canvas,
      Offset(
        badgeRect.left + (badgeW - textPainter.width) / 2,
        badgeRect.top + (badgeH - textPainter.height) / 2,
      ),
    );
    textPainter.dispose();
    canvas.restore();
  }

  /// Stacki overlays (batch 9 completion):
  /// - framed-device outline + right-edge width grip for each id in
  ///   [stackiFramedNodeIds] (paints even when a child is selected);
  /// - clip handles (polygon vertices / circle + ellipse points) for
  ///   a single selected node with a Stacki clip mode;
  /// - hover spacing diagram (margin box outside, padding box
  ///   inside) for [hoveredNodeId] with per-side labels.
  void _paintStackiOverlays(
    Canvas canvas, {
    CanvasPaintOrderSnapshot? layoutSnapshot,
  }) {
    final palette = renderTokens ?? CanvasRenderTokens.dark;
    final zoom = viewport.zoom > 0 && viewport.zoom.isFinite
        ? viewport.zoom
        : 1.0;
    final resolvedLayout = layoutSnapshot ?? _resolvePaintLayout(nodes);
    final byId = resolvedLayout.nodeMap;
    final parentIds = resolvedLayout.effectiveParentIds;

    StackiStyle effectiveStyleOf(CanvasNode node) =>
        styleOverrides?[node.id] ?? node.payload.effectiveStackiStyle;

    void withNodeTransform(CanvasNode node, VoidCallback body) {
      final ancestors = FrameProjection.ancestorsFor(
        node,
        byId,
        parentIds: parentIds,
      );
      final matrix = _projectedCanvasMatrix(node, ancestors);
      canvas.save();
      if (matrix != null) {
        FrameProjection.applyMatrix(canvas, matrix);
      } else {
        canvas.translate(node.x, node.y);
        if (node.rotation != 0.0) {
          canvas.translate(node.width / 2, node.height / 2);
          canvas.rotate(node.rotation);
          canvas.translate(-node.width / 2, -node.height / 2);
        }
      }
      body();
      canvas.restore();
    }

    // Subtle 1px element boundary hairlines (Atelier Show element edges).
    if (atelierShowEdges && !atelierXrayMode) {
      final edgePaint = Paint()
        ..color = palette.selection.withValues(alpha: 0.25)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0 / zoom;
      for (final node in nodes) {
        if (!CanvasSelectionMath.isVisibleInTree(
          node,
          byId,
          parentIds: parentIds,
        )) {
          continue;
        }
        if (StackiStylePainter.hidesNode(effectiveStyleOf(node))) continue;
        withNodeTransform(node, () {
          canvas.drawRect(
            Rect.fromLTWH(0, 0, node.width, node.height),
            edgePaint,
          );
        });
      }
    }

    // X-ray wireframe outlines: outer bounds + inner padding box if any.
    if (atelierXrayMode) {
      final outerStroke = Paint()
        ..color = palette.selection.withValues(alpha: 0.78)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0 / zoom;
      final outerTint = Paint()
        ..color = palette.selection.withValues(alpha: 0.03)
        ..style = PaintingStyle.fill;
      final innerStroke = Paint()
        ..color = palette.accent.withValues(alpha: 0.58)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0 / zoom;
      for (final node in nodes) {
        if (!CanvasSelectionMath.isVisibleInTree(
          node,
          byId,
          parentIds: parentIds,
        )) {
          continue;
        }
        final style = effectiveStyleOf(node);
        if (StackiStylePainter.hidesNode(style)) continue;
        withNodeTransform(node, () {
          final box = Rect.fromLTWH(0, 0, node.width, node.height);
          canvas.drawRect(box, outerTint);
          canvas.drawRect(box, outerStroke);
          final hasPadding =
              style.paddingLeft > 0 ||
              style.paddingTop > 0 ||
              style.paddingRight > 0 ||
              style.paddingBottom > 0;
          if (hasPadding) {
            final inner = Rect.fromLTRB(
              style.paddingLeft,
              style.paddingTop,
              node.width - style.paddingRight,
              node.height - style.paddingBottom,
            );
            if (inner.width > 0 && inner.height > 0) {
              canvas.drawRect(inner, innerStroke);
            }
          }
        });
      }
    }

    // Framed-device outlines + width grips.
    for (final node in nodes) {
      if (!stackiFramedNodeIds.contains(node.id) || !node.visible) continue;
      withNodeTransform(node, () {
        final box = Rect.fromLTWH(0, 0, node.width, node.height);
        final outline = Paint()
          ..color = palette.selection.withValues(alpha: 0.85)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5 / zoom;
        canvas.drawRect(box, outline);
        final gripCenter = Offset(node.width, node.height / 2);
        final gripR = 6.0 / zoom;
        canvas.drawCircle(
          gripCenter,
          gripR,
          Paint()..color = palette.selection,
        );
        canvas.drawCircle(
          gripCenter,
          gripR,
          Paint()
            ..color = Colors.white
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2 / zoom,
        );
      });
    }

    // Clip handles for a single selected clipped node.
    if (selectedNodeIds.length == 1) {
      final node = byId[selectedNodeIds.first];
      if (node != null && node.visible) {
        final style = effectiveStyleOf(node);
        final pts = _stackiClipHandlePoints(
          style,
          Size(node.width, node.height),
        );
        if (pts.isNotEmpty) {
          withNodeTransform(node, () {
            for (final pt in pts) {
              canvas.drawCircle(
                pt,
                4.5 / zoom,
                Paint()..color = palette.warning,
              );
              canvas.drawCircle(
                pt,
                4.5 / zoom,
                Paint()
                  ..color = Colors.white
                  ..style = PaintingStyle.stroke
                  ..strokeWidth = 1.2 / zoom,
              );
            }
          });
        }
      }
    }

    // Atelier hovered-container highlight (merge plan, batch 6):
    // a soft selection-tinted fill + outline on the frame the
    // pointer is inside. Outline only — no dashed insertion line
    // (there is no insertion-index model; plan decision).
    final containerId = atelierHoveredContainerId;
    if (containerId != null) {
      final node = byId[containerId];
      if (node != null && node.visible) {
        withNodeTransform(node, () {
          final box = Rect.fromLTWH(0, 0, node.width, node.height);
          canvas.drawRect(
            box,
            Paint()
              ..color = palette.selection.withValues(alpha: 0.10)
              ..style = PaintingStyle.fill,
          );
          canvas.drawRect(
            box,
            Paint()
              ..color = palette.selection.withValues(alpha: 0.75)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.5 / zoom,
          );
        });
      }
    }

    // Hover spacing diagram + persistent selected-node spacing bands.
    final hoverId = hoveredNodeId;
    if (hoverId != null) {
      final node = byId[hoverId];
      if (node != null && node.visible) {
        _paintNodeSpacingDiagram(
          canvas,
          node,
          effectiveStyleOf(node),
          palette,
          zoom,
          withNodeTransform,
        );
      }
    }
    if (atelierShowSpacingOverlay) {
      for (final selectedId in selectedNodeIds) {
        if (selectedId == hoverId) continue;
        final node = byId[selectedId];
        if (node == null || !node.visible) continue;
        _paintNodeSpacingDiagram(
          canvas,
          node,
          effectiveStyleOf(node),
          palette,
          zoom,
          withNodeTransform,
        );
      }
    }

    if (devStudioActive) {
      DevCanvasRedlinePainter.paint(
        canvas: canvas,
        nodes: nodes,
        selectedNodeIds: selectedNodeIds,
        hoveredNodeId: hoveredNodeId,
        zoom: zoom,
        meta: devStudioMeta ?? DevStudioDocumentMeta.empty,
        codegenOptions: devCodegenOptions ?? const DevCodegenOptions(),
        showRedlines: devShowRedlines,
        showBoxModel: devShowBoxModel,
        showFocusOrder: devShowFocusOrder,
        showStatusBadges: devShowStatusBadges,
        rtl: devRtlPreview,
      );
    }
  }

  void _paintNodeSpacingDiagram(
    Canvas canvas,
    CanvasNode node,
    StackiStyle style,
    CanvasRenderTokens palette,
    double zoom,
    void Function(CanvasNode node, VoidCallback body) withNodeTransform,
  ) {
    final hasSpacing =
        style.marginTop != 0 ||
        style.marginRight != 0 ||
        style.marginBottom != 0 ||
        style.marginLeft != 0 ||
        style.paddingTop != 0 ||
        style.paddingRight != 0 ||
        style.paddingBottom != 0 ||
        style.paddingLeft != 0;
    if (!hasSpacing) return;
    withNodeTransform(node, () {
      final box = Rect.fromLTWH(0, 0, node.width, node.height);
      final marginBox = Rect.fromLTRB(
        -style.marginLeft,
        -style.marginTop,
        node.width + style.marginRight,
        node.height + style.marginBottom,
      );
      final paddingBox = Rect.fromLTRB(
        style.paddingLeft,
        style.paddingTop,
        node.width - style.paddingRight,
        node.height - style.paddingBottom,
      );
      final marginPaint = Paint()
        ..color = palette.warning.withValues(alpha: 0.25)
        ..style = PaintingStyle.fill;
      final marginStroke = Paint()
        ..color = palette.warning
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0 / zoom;
      canvas.drawRect(marginBox, marginPaint);
      canvas.drawRect(marginBox, marginStroke);
      final paddingStroke = Paint()
        ..color = palette.selection
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0 / zoom;
      canvas.drawRect(paddingBox, paddingStroke);
      _paintSpacingLabels(canvas, style, box, palette, zoom);
    });
  }

  /// Clip handle positions in node-local coords, mirroring
  /// `StackiStylePainter.clipPathFor` percentage mapping (batch 9
  /// completion). Empty for modes without draggable handles.
  List<Offset> _stackiClipHandlePoints(StackiStyle style, Size box) {
    switch (style.clipMode) {
      case StackiClipMode.polygon:
        final pts = style.clipPolygonPoints.isEmpty
            ? const [0.0, 0.0, 100.0, 0.0, 100.0, 100.0, 0.0, 100.0]
            : style.clipPolygonPoints;
        return [
          for (var i = 0; i + 1 < pts.length; i += 2)
            Offset(pts[i] / 100 * box.width, pts[i + 1] / 100 * box.height),
        ];
      case StackiClipMode.circle:
        final r = math.min(box.width, box.height) * style.clipRadius / 100;
        return [Offset(box.width / 2 + r, box.height / 2)];
      case StackiClipMode.ellipse:
        return [
          Offset(
            box.width / 2 + box.width * style.clipEllipseRx / 200,
            box.height / 2,
          ),
          Offset(
            box.width / 2,
            box.height / 2 + box.height * style.clipEllipseRy / 200,
          ),
        ];
      default:
        return const [];
    }
  }

  /// Per-side spacing value labels (batch 9 completion): margin above
  /// the box, padding inside the top edge. Compact `12` numerals so
  /// the diagram stays readable at any zoom.
  void _paintSpacingLabels(
    Canvas canvas,
    StackiStyle style,
    Rect box,
    CanvasRenderTokens palette,
    double zoom,
  ) {
    void label(String text, Offset at, Color color) {
      final tp = TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            color: color,
            fontSize: 11.0 / zoom,
            fontWeight: FontWeight.w600,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, at - Offset(tp.width / 2, tp.height / 2));
    }

    if (style.marginTop != 0) {
      label(
        '${style.marginTop.round()}',
        Offset(box.width / 2, -style.marginTop / 2 - 14.0 / zoom),
        palette.warning,
      );
    }
    if (style.marginBottom != 0) {
      label(
        '${style.marginBottom.round()}',
        Offset(
          box.width / 2,
          box.height + style.marginBottom / 2 + 14.0 / zoom,
        ),
        palette.warning,
      );
    }
    if (style.paddingTop != 0) {
      label(
        '${style.paddingTop.round()}',
        Offset(box.width / 2, style.paddingTop / 2),
        palette.selection,
      );
    }
    if (style.paddingBottom != 0) {
      label(
        '${style.paddingBottom.round()}',
        Offset(box.width / 2, box.height - style.paddingBottom / 2),
        palette.selection,
      );
    }
  }

  void _paintSelectionDimensionsBadge(Canvas canvas) {
    if (!showObjectDimensions || selectedNodeIds.isEmpty) return;

    Rect? unionBounds;
    for (final node in nodes) {
      if (!selectedNodeIds.contains(node.id) || !node.visible) continue;
      if (node.type == NodeType.binder) continue;
      if (node.id == editingNodeId && node.type == NodeType.text) continue;
      // Physical skeuomorphic cards express selection via lifted 3D shadow and
      // rim lighting rather than 2D CAD wireframe outlines, dots, or badges.
      if (SkeuomorphicCardPainter.isSkeuomorphicCardType(node.type)) continue;
      final ancestors = FrameProjection.ancestorsFor(node, {
        for (final item in nodes) item.id: item,
      });
      final bounds = CanvasNodeHitGeometry.visualWorldBounds(
        node,
        ancestors: ancestors,
      );
      unionBounds = unionBounds == null
          ? bounds
          : unionBounds.expandToInclude(bounds);
    }
    if (unionBounds == null) return;

    final palette = renderTokens ?? CanvasRenderTokens.dark;
    final safeZoom = viewport.zoom.isFinite && viewport.zoom > 0
        ? viewport.zoom
        : 1.0;
    final labelText = CanvasErgonomicsMath.formatObjectDimensions(
      unionBounds.width,
      unionBounds.height,
    );
    final textColor = palette.selection.computeLuminance() > 0.5
        ? Colors.black
        : Colors.white;
    final tp = TextPainter(
      text: TextSpan(
        text: labelText,
        style: TextStyle(
          color: textColor,
          fontSize: 11.0 / safeZoom,
          fontWeight: FontWeight.w600,
          fontFamily: 'monospace',
        ),
      ),
      textDirection: TextDirection.ltr,
    );
    try {
      tp.layout();

      final padX = 6.0 / safeZoom;
      final padY = 3.0 / safeZoom;
      final badgeWidth = tp.width + padX * 2;
      final badgeHeight = tp.height + padY * 2;
      final badgeOffset = 10.0 / safeZoom;
      final badgeRect = Rect.fromCenter(
        center: Offset(
          unionBounds.center.dx,
          unionBounds.bottom + badgeOffset + badgeHeight / 2,
        ),
        width: badgeWidth,
        height: badgeHeight,
      );

      final bgPaint = Paint()
        ..color = palette.selection
        ..style = PaintingStyle.fill;
      canvas.drawRRect(
        RRect.fromRectAndRadius(badgeRect, Radius.circular(6.0 / safeZoom)),
        bgPaint,
      );
      tp.paint(canvas, Offset(badgeRect.left + padX, badgeRect.top + padY));
    } finally {
      tp.dispose();
    }
  }

  void _paintAutoLayoutDropZone(Canvas canvas, CanvasRenderTokens palette) {
    final dropZone = activeDropZone;
    if (dropZone == null) return;
    final safeZoom = viewport.zoom.isFinite && viewport.zoom > 0
        ? viewport.zoom
        : 1.0;

    final linePaint = Paint()
      ..color = palette.selection
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5 / safeZoom
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(dropZone.lineStart, dropZone.lineEnd, linePaint);

    final dotRadius = 4.0 / safeZoom;
    final dotFill = Paint()
      ..color = palette.selection
      ..style = PaintingStyle.fill;
    final dotStroke = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5 / safeZoom;

    for (final endpoint in [dropZone.lineStart, dropZone.lineEnd]) {
      canvas.drawCircle(endpoint, dotRadius, dotFill);
      canvas.drawCircle(endpoint, dotRadius, dotStroke);
    }
  }

  void _paintQuickCreateHandles(Canvas canvas, CanvasRenderTokens palette) {
    if (!showQuickCreateHandles || selectedNodeIds.length != 1) return;
    final selectedId = selectedNodeIds.first;
    CanvasNode? selectedNode;
    for (final node in nodes) {
      if (node.id == selectedId) {
        selectedNode = node;
        break;
      }
    }
    if (selectedNode == null ||
        (selectedNode.id == editingNodeId &&
            selectedNode.type == NodeType.text) ||
        SkeuomorphicCardPainter.isSkeuomorphicCardType(selectedNode.type) ||
        !selectedNode.visible ||
        selectedNode.locked ||
        !ConnectorQuickCreateEngine.supportsQuickCreate(selectedNode)) {
      return;
    }

    final safeZoom = viewport.zoom.isFinite && viewport.zoom > 0
        ? viewport.zoom
        : 1.0;
    final handles = ConnectorQuickCreateEngine.handlesForNode(
      selectedNode,
      offset: 28.0 / safeZoom,
    );
    final circleRadius = 8.5 / safeZoom;
    final plusHalf = 3.5 / safeZoom;

    final fillPaint = Paint()
      ..color = palette.selection.withValues(alpha: 0.14)
      ..style = PaintingStyle.fill;
    final strokePaint = Paint()
      ..color = palette.selection
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4 / safeZoom;
    final plusPaint = Paint()
      ..color = palette.selection
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6 / safeZoom
      ..strokeCap = StrokeCap.round;

    for (final handle in handles) {
      final center = handle.worldCenter;
      canvas.drawCircle(center, circleRadius, fillPaint);
      canvas.drawCircle(center, circleRadius, strokePaint);
      canvas.drawLine(
        Offset(center.dx - plusHalf, center.dy),
        Offset(center.dx + plusHalf, center.dy),
        plusPaint,
      );
      canvas.drawLine(
        Offset(center.dx, center.dy - plusHalf),
        Offset(center.dx, center.dy + plusHalf),
        plusPaint,
      );
    }
  }

  void _paintPrivateModeStickyMask(
    Canvas canvas,
    CanvasNode node,
    CanvasRenderTokens palette,
  ) {
    final bounds = node.bounds;
    final safeZoom = viewport.zoom.isFinite && viewport.zoom > 0
        ? viewport.zoom
        : 1.0;
    final radius = Radius.circular(6.0 / safeZoom);
    final rrect = RRect.fromRectAndRadius(bounds, radius);

    final maskFill = Paint()
      ..color = palette.panelElevated.withValues(alpha: 0.94)
      ..style = PaintingStyle.fill;
    final maskBorder = Paint()
      ..color = palette.panelBorder
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0 / safeZoom;

    canvas.drawRRect(rrect, maskFill);
    canvas.drawRRect(rrect, maskBorder);

    final tp = TextPainter(
      text: TextSpan(
        text: 'Private',
        style: TextStyle(
          color: palette.textMuted,
          fontSize: 11.0 / safeZoom,
          fontWeight: FontWeight.w600,
        ),
      ),
      textDirection: TextDirection.ltr,
    );
    try {
      tp.layout(maxWidth: math.max(0.0, bounds.width - 12.0 / safeZoom));
      final offset = Offset(
        bounds.center.dx - tp.width / 2,
        bounds.center.dy - tp.height / 2,
      );
      tp.paint(canvas, offset);
    } finally {
      tp.dispose();
    }
  }

  void _paintCursorChatBubbles(Canvas canvas, CanvasRenderTokens palette) {
    if (cursorChats.isEmpty) return;
    final safeZoom = viewport.zoom.isFinite && viewport.zoom > 0
        ? viewport.zoom
        : 1.0;

    final bgPaint = Paint()
      ..color = palette.panelElevated
      ..style = PaintingStyle.fill;
    final borderPaint = Paint()
      ..color = palette.accent
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2 / safeZoom;

    for (final bubble in cursorChats) {
      final label = bubble.displayName.isEmpty
          ? bubble.text
          : '${bubble.displayName}: ${bubble.text}';
      final tp = TextPainter(
        text: TextSpan(
          text: label,
          style: TextStyle(
            color: palette.text,
            fontSize: 11.0 / safeZoom,
            fontWeight: FontWeight.w500,
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 2,
        ellipsis: '…',
      );
      try {
        tp.layout(maxWidth: 220.0 / safeZoom);
        final padH = 8.0 / safeZoom;
        final padV = 5.0 / safeZoom;
        final origin = Offset(
          bubble.worldPosition.dx + 14.0 / safeZoom,
          bubble.worldPosition.dy - tp.height - padV * 2 - 6.0 / safeZoom,
        );
        final rect = Rect.fromLTWH(
          origin.dx,
          origin.dy,
          tp.width + padH * 2,
          tp.height + padV * 2,
        );
        final rrect = RRect.fromRectAndRadius(
          rect,
          Radius.circular(10.0 / safeZoom),
        );
        canvas.drawRRect(rrect, bgPaint);
        canvas.drawRRect(rrect, borderPaint);
        tp.paint(canvas, Offset(origin.dx + padH, origin.dy + padV));
      } finally {
        tp.dispose();
      }
    }
  }

  void _paintEmojiReactions(Canvas canvas, CanvasRenderTokens palette) {
    if (emojiReactions.isEmpty) return;
    final safeZoom = viewport.zoom.isFinite && viewport.zoom > 0
        ? viewport.zoom
        : 1.0;

    final pillPaint = Paint()
      ..color = palette.panelElevated.withValues(alpha: 0.92)
      ..style = PaintingStyle.fill;
    final borderPaint = Paint()
      ..color = palette.panelBorder
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0 / safeZoom;

    for (final reaction in emojiReactions) {
      final tp = TextPainter(
        text: TextSpan(
          text: reaction.emoji,
          style: TextStyle(fontSize: 18.0 / safeZoom),
        ),
        textDirection: TextDirection.ltr,
      );
      try {
        tp.layout();
        final radius = math.max(tp.width, tp.height) * 0.72;
        final center = Offset(
          reaction.worldPosition.dx,
          reaction.worldPosition.dy - 18.0 / safeZoom,
        );
        canvas.drawCircle(center, radius, pillPaint);
        canvas.drawCircle(center, radius, borderPaint);
        tp.paint(
          canvas,
          Offset(center.dx - tp.width / 2, center.dy - tp.height / 2),
        );
      } finally {
        tp.dispose();
      }
    }
  }

  @override
  bool shouldRepaint(covariant CanvasPainter oldDelegate) {
    return oldDelegate.nodes != nodes ||
        oldDelegate.edges != edges ||
        oldDelegate.cursors != cursors ||
        oldDelegate.viewport != viewport ||
        oldDelegate.selectedNodeIds != selectedNodeIds ||
        oldDelegate.selectionMarquee != selectionMarquee ||
        oldDelegate.snapGuides != snapGuides ||
        oldDelegate.measurements != measurements ||
        oldDelegate.activeBrushStroke != activeBrushStroke ||
        oldDelegate.activeBrushType != activeBrushType ||
        oldDelegate.activeBrushColor != activeBrushColor ||
        oldDelegate.activeBrushWidth != activeBrushWidth ||
        oldDelegate.activeBrushOpacity != activeBrushOpacity ||
        oldDelegate.activeBrushSmooth != activeBrushSmooth ||
        oldDelegate.activeCreationTool != activeCreationTool ||
        oldDelegate.activeDiagramShapeId != activeDiagramShapeId ||
        oldDelegate.creationPreviewRect != creationPreviewRect ||
        oldDelegate.creationPreviewLine != creationPreviewLine ||
        oldDelegate.connectorPreview != connectorPreview ||
        oldDelegate.connectorEditPreview != connectorEditPreview ||
        oldDelegate.connectorSnapNodeId != connectorSnapNodeId ||
        oldDelegate.connectorSnapPoint != connectorSnapPoint ||
        oldDelegate.arrowDraftPoints != arrowDraftPoints ||
        oldDelegate.arrowHoverPosition != arrowHoverPosition ||
        oldDelegate.activePenPoints != activePenPoints ||
        oldDelegate.penHoverPosition != penHoverPosition ||
        oldDelegate.brushCursorPosition != brushCursorPosition ||
        oldDelegate.renderTokens != renderTokens ||
        oldDelegate.renderEdges != renderEdges ||
        oldDelegate.renderNodes != renderNodes ||
        oldDelegate.renderForeground != renderForeground ||
        oldDelegate.renderTopLevelEdgesOnly != renderTopLevelEdgesOnly ||
        oldDelegate.renderContainedEdgesOnly != renderContainedEdgesOnly ||
        oldDelegate.showEditorGuides != showEditorGuides ||
        oldDelegate.showRotationHandle != showRotationHandle ||
        oldDelegate.isRotatingSelection != isRotatingSelection ||
        oldDelegate.showObjectDimensions != showObjectDimensions ||
        oldDelegate.activeDropZone != activeDropZone ||
        oldDelegate.showQuickCreateHandles != showQuickCreateHandles ||
        oldDelegate.cursorChats != cursorChats ||
        oldDelegate.emojiReactions != emojiReactions ||
        oldDelegate.privateModeMaskStickies != privateModeMaskStickies ||
        oldDelegate.showAllFrameGuides != showAllFrameGuides ||
        oldDelegate.stackiFramedNodeIds != stackiFramedNodeIds ||
        oldDelegate.hoveredNodeId != hoveredNodeId ||
        oldDelegate.atelierHoveredContainerId != atelierHoveredContainerId ||
        oldDelegate.atelierShowEdges != atelierShowEdges ||
        oldDelegate.atelierShowEmptyElements != atelierShowEmptyElements ||
        oldDelegate.atelierXrayMode != atelierXrayMode ||
        oldDelegate.atelierShowSpacingOverlay != atelierShowSpacingOverlay ||
        oldDelegate.atelierTextZoomScale != atelierTextZoomScale ||
        oldDelegate.devStudioActive != devStudioActive ||
        oldDelegate.devShowRedlines != devShowRedlines ||
        oldDelegate.devShowBoxModel != devShowBoxModel ||
        oldDelegate.devShowFocusOrder != devShowFocusOrder ||
        oldDelegate.devShowStatusBadges != devShowStatusBadges ||
        oldDelegate.devRtlPreview != devRtlPreview ||
        oldDelegate.devStudioMeta != devStudioMeta ||
        oldDelegate.devCodegenOptions != devCodegenOptions ||
        !mapEquals(oldDelegate.styleOverrides, styleOverrides) ||
        oldDelegate.moodboardPeekState != moodboardPeekState ||
        oldDelegate.liveInteraction != liveInteraction ||
        oldDelegate.motionTimeline != motionTimeline ||
        oldDelegate.motionBaseNodes != motionBaseNodes ||
        oldDelegate.spinnerAngleOverrides != spinnerAngleOverrides ||
        oldDelegate.selectedVectorAnchor != selectedVectorAnchor ||
        !identical(oldDelegate.pictureCache, pictureCache);
  }

  static String _nodePictureCacheKey(
    CanvasNode node, {
    required CanvasLodLevel lodLevel,
    required CanvasRenderTokens palette,
    required Color backdropColor,
    required bool isSelected,
    required bool showEditorGuides,
    required CanvasNode? textPathNode,
    required DesignTokenSet? designTokens,
    required StackiStyle? styleOverride,
    required double textZoomScale,
    required int imageCacheGeneration,
  }) {
    return '${node.id}|'
        '${identityHashCode(node)}|'
        '${identityHashCode(node.payload)}|'
        '${lodLevel.index}|'
        '${palette.canvas.toARGB32()}|'
        '${palette.selection.toARGB32()}|'
        '${backdropColor.toARGB32()}|'
        '${isSelected ? 1 : 0}|'
        '${showEditorGuides ? 1 : 0}|'
        '${textPathNode == null ? 0 : identityHashCode(textPathNode)}|'
        '${designTokens == null ? 0 : identityHashCode(designTokens)}|'
        '${styleOverride == null ? 0 : identityHashCode(styleOverride)}|'
        '${textZoomScale.toStringAsFixed(3)}|'
        '$imageCacheGeneration';
  }

  static bool _isNodeWaitingForImageCache(
    CanvasNode node,
    CanvasImageCache? cache,
  ) {
    return _payloadWaitingForImageCache(node.payload, cache);
  }

  static bool _payloadWaitingForImageCache(
    NodePayload payload,
    CanvasImageCache? cache,
  ) {
    final effectiveCache = cache ?? CanvasImageCache.instance;
    switch (payload) {
      case ImagePayload():
        final source =
            payload.imageArtifactReference?.trim() ??
            payload.storagePath?.trim() ??
            payload.localPath?.trim() ??
            payload.url?.trim();
        if (source != null &&
            source.isNotEmpty &&
            effectiveCache.getImage(source) == null) {
          return true;
        }
        final mask = payload.backgroundMask;
        if (mask != null && mask.enabled) {
          final maskSource =
              mask.imageArtifactReference?.trim() ??
              mask.storagePath?.trim() ??
              mask.localPath?.trim() ??
              mask.url?.trim();
          if (maskSource != null &&
              maskSource.isNotEmpty &&
              effectiveCache.getImage(maskSource) == null) {
            return true;
          }
        }
        return false;
      case VideoPayload():
        final posterSource =
            payload.posterArtifactReference?.trim() ??
            payload.posterStoragePath?.trim() ??
            payload.posterPath?.trim() ??
            payload.posterUrl?.trim();
        if (posterSource != null && posterSource.isNotEmpty) {
          return effectiveCache.getImage(posterSource) == null;
        }
        final thumbKey = effectiveCache.videoThumbnailCacheKey(payload);
        if (thumbKey != null &&
            effectiveCache.getVideoThumbnail(payload) == null) {
          return true;
        }
        return false;
      case AnnotatedImagePayload():
        final source =
            payload.imageArtifactReference?.trim() ?? payload.imagePath?.trim();
        if (source != null &&
            source.isNotEmpty &&
            effectiveCache.getImage(source) == null) {
          return true;
        }
        return false;
      case DrawingPaperPayload():
        final preview = payload.compositePreviewRef?.trim();
        if (preview != null &&
            preview.isNotEmpty &&
            effectiveCache.getImage(preview) == null) {
          return true;
        }
        final refSource = payload.referenceConfig.storagePath?.trim();
        if (refSource != null &&
            refSource.isNotEmpty &&
            effectiveCache.getImage(refSource) == null) {
          return true;
        }
        return false;
      case ComponentPayload():
        for (final child in payload.templateChildren) {
          if (_payloadWaitingForImageCache(child.payload, cache)) return true;
        }
        for (final content in payload.slotContent.values) {
          for (final child in content) {
            if (_payloadWaitingForImageCache(child.payload, cache)) return true;
          }
        }
        return false;
      case NestedBoardPayload():
        for (final child in payload.subNodes) {
          if (_payloadWaitingForImageCache(child.payload, cache)) return true;
        }
        return false;
      default:
        return false;
    }
  }

  void _paintNodeSilhouette(
    Canvas canvas,
    CanvasNode node,
    CanvasRenderTokens palette,
  ) {
    if (!node.visible || node.opacity <= 0) return;
    canvas.save();
    canvas.translate(node.x, node.y);
    if (node.rotation != 0.0) {
      canvas.translate(node.width / 2, node.height / 2);
      canvas.rotate(node.rotation);
      canvas.translate(-node.width / 2, -node.height / 2);
    }

    final rect = Rect.fromLTWH(0, 0, node.width, node.height);
    final Color baseColor = _silhouetteColorForNode(node, palette);
    final effectiveAlpha = (baseColor.a * node.opacity).clamp(0.0, 1.0);
    if (effectiveAlpha > 0) {
      final fillPaint = Paint()
        ..color = baseColor.withValues(alpha: effectiveAlpha)
        ..style = PaintingStyle.fill
        ..isAntiAlias = false;

      if (node.type == NodeType.ellipse) {
        canvas.drawOval(rect, fillPaint);
      } else {
        canvas.drawRect(rect, fillPaint);
      }
    }

    if (node.type == NodeType.frame && node.payload is FramePayload) {
      final fp = node.payload as FramePayload;
      if (fp.borderColor.a > 0) {
        final safeZoom = viewport.zoom.isFinite && viewport.zoom > 0
            ? viewport.zoom
            : 1.0;
        final borderPaint = Paint()
          ..color = fp.borderColor.withValues(
            alpha: (fp.borderColor.a * node.opacity).clamp(0.0, 1.0),
          )
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0 / safeZoom
          ..isAntiAlias = false;
        canvas.drawRect(rect, borderPaint);
      }
    }

    canvas.restore();
  }

  static Color _silhouetteColorForNode(
    CanvasNode node,
    CanvasRenderTokens palette,
  ) {
    final payload = node.payload;
    if (payload is ShapePayload) {
      if (payload.fill.a > 0 && payload.fillOpacity > 0) {
        return payload.fill.withValues(
          alpha: (payload.fill.a * payload.fillOpacity).clamp(0.0, 1.0),
        );
      }
      if (payload.stroke.a > 0) return payload.stroke;
      return palette.selection.withValues(alpha: 0.45);
    }
    if (payload is FramePayload) {
      return payload.background.a > 0
          ? payload.background
          : palette.panelElevated.withValues(alpha: 0.35);
    }
    if (payload is StickyNotePayload) {
      return payload.backgroundColor;
    }
    if (payload is VectorPathPayload) {
      if (payload.fill.a > 0) return payload.fill;
      if (payload.stroke.a > 0) return payload.stroke;
      return palette.selection.withValues(alpha: 0.55);
    }
    if (payload is TextPayload) {
      return payload.color.withValues(alpha: 0.45);
    }
    if (payload is DrawingPayload) {
      return payload.strokeColor;
    }
    if (node.layerColor != null) {
      return Color(node.layerColor!).withValues(alpha: 0.65);
    }
    return palette.panelElevated.withValues(alpha: 0.75);
  }

  void _paintMotionOnionSkins(Canvas canvas, Rect worldViewportRect) {
    final timeline = motionTimeline;
    final baseNodes = motionBaseNodes;
    if (timeline == null || baseNodes == null || baseNodes.isEmpty) return;
    final step = timeline.frameDurationSeconds;
    final frames = timeline.onionSkinFrames.clamp(1, 5);
    final t = timeline.playheadSeconds;

    final samples = <({double time, Color tint, double alpha})>[
      for (var i = frames; i >= 1; i--)
        if (t - step * i >= 0.0)
          (
            time: (t - step * i).clamp(0.0, timeline.durationSeconds),
            tint: const Color(0xFF2563EB),
            alpha: (0.28 / i).clamp(0.08, 0.28),
          ),
      for (var i = 1; i <= math.min(2, frames); i++)
        if (t + step * i <= timeline.durationSeconds)
          (
            time: (t + step * i).clamp(0.0, timeline.durationSeconds),
            tint: const Color(0xFFE76E50),
            alpha: (0.22 / i).clamp(0.08, 0.22),
          ),
    ];

    for (final sample in samples) {
      final evaluated = MotionTimelineEngine.evaluateNodes(
        baseNodes,
        timeline,
        overrideTimeSeconds: sample.time,
      );
      final evaluatedById = {for (final n in evaluated) n.id: n};
      final evaluatedParents = CanvasSelectionMath.effectiveParentIds(
        evaluated,
      );
      final orderedEvaluated = CanvasSelectionMath.paintOrder(evaluated);
      canvas.saveLayer(
        worldViewportRect,
        Paint()
          ..color = Color.fromRGBO(255, 255, 255, sample.alpha)
          ..colorFilter = ColorFilter.mode(
            sample.tint.withValues(alpha: 0.45),
            BlendMode.srcATop,
          ),
      );
      for (final node in orderedEvaluated) {
        if (node.type == NodeType.embed || node.type == NodeType.group) {
          continue;
        }
        if (!CanvasSelectionMath.isVisibleInTree(
          node,
          evaluatedById,
          parentIds: evaluatedParents,
        )) {
          continue;
        }
        final inflateBy =
            node.type == NodeType.drawing && node.payload is DrawingPayload
            ? math.max(24.0, (node.payload as DrawingPayload).strokeWidth * 3)
            : 24.0;
        if (!node.bounds.inflate(inflateBy).overlaps(worldViewportRect)) {
          continue;
        }
        NodePainter.paint(
          canvas,
          node,
          isSelected: false,
          renderTokens: renderTokens ?? CanvasRenderTokens.dark,
          designTokens: designTokens,
          imageCache: imageCache,
        );
      }
      canvas.restore();
    }
  }

  void _paintMotionPaths(Canvas canvas, CanvasRenderTokens palette) {
    final timeline = motionTimeline;
    final baseNodes = motionBaseNodes;
    if (timeline == null ||
        baseNodes == null ||
        !timeline.showMotionPaths ||
        timeline.tracks.isEmpty) {
      return;
    }
    final safeZoom = viewport.zoom.isFinite && viewport.zoom > 0
        ? viewport.zoom
        : 1.0;
    final paths = MotionTimelineEngine.computeMotionPaths(
      baseNodes,
      timeline,
      selectedNodeIds: selectedNodeIds,
    );
    if (paths.isEmpty) return;

    for (final motionPath in paths) {
      final strokeColor = motionPath.selected
          ? palette.selection
          : palette.selection.withValues(alpha: 0.45);
      final linePaint = Paint()
        ..color = strokeColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = (motionPath.selected ? 1.8 : 1.2) / safeZoom;

      final samples = motionPath.samples;
      if (samples.length >= 2) {
        final path = Path()..moveTo(samples.first.dx, samples.first.dy);
        for (var i = 1; i < samples.length; i++) {
          path.lineTo(samples[i].dx, samples[i].dy);
        }
        canvas.drawPath(path, linePaint);

        // Velocity dots along the trajectory communicate easing spacing.
        final dotPaint = Paint()
          ..color = strokeColor.withValues(
            alpha: motionPath.selected ? 0.72 : 0.4,
          )
          ..style = PaintingStyle.fill;
        final dotRadius = 2.0 / safeZoom;
        for (var i = 1; i < samples.length - 1; i += 2) {
          canvas.drawCircle(samples[i], dotRadius, dotPaint);
        }
      }

      // Keyframe diamond anchors on canvas.
      final diamondSize = (motionPath.selected ? 5.5 : 4.0) / safeZoom;
      final fillPaint = Paint()
        ..color = motionPath.selected ? palette.selection : palette.canvas
        ..style = PaintingStyle.fill;
      final borderPaint = Paint()
        ..color = motionPath.selected ? palette.canvas : strokeColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4 / safeZoom;
      for (final point in motionPath.keyframePoints) {
        final diamond = Path()
          ..moveTo(point.dx, point.dy - diamondSize)
          ..lineTo(point.dx + diamondSize, point.dy)
          ..lineTo(point.dx, point.dy + diamondSize)
          ..lineTo(point.dx - diamondSize, point.dy)
          ..close();
        canvas.drawPath(diamond, fillPaint);
        canvas.drawPath(diamond, borderPaint);
      }
    }
  }
}
