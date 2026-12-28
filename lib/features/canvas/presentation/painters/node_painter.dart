import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'dart:math';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:varian/app/theme.dart';
import 'grid_painter.dart';
import 'skeuomorphic_card_painter.dart';
import 'package:varian/domain/models/component_payload.dart';
import 'package:varian/domain/models/design_tokens.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/domain/models/drawing_payload.dart';
import 'package:varian/domain/models/model3d_payload.dart';
import 'package:varian/features/drawing_paper/domain/models/krita_brush_catalog.dart';
import 'package:varian/features/drawing_paper/domain/models/brush_engine_config.dart';
import 'package:varian/features/drawing_paper/domain/services/drawing_paper_persistence.dart';
import 'package:varian/features/drawing_paper/domain/services/drawing_paper_renderer.dart';
import 'package:varian/features/drawing_paper/domain/services/krita_brush_engine.dart';
import 'package:varian/features/drawing_paper/domain/services/brush_engines/unified_brush_engine.dart';
import 'package:varian/domain/models/rich_text.dart';
import 'package:varian/domain/models/table_formula.dart';
import 'package:varian/domain/models/vector_path_payload.dart';
import 'package:varian/features/charts/presentation/chart_canvas_painter.dart';
import 'package:varian/features/media/domain/media_color_filter_builder.dart';
import 'package:varian/features/canvas/domain/code_block_highlighter.dart';
import 'package:varian/features/canvas/domain/text_on_path.dart';
import 'package:varian/features/canvas/domain/canvas_node_hit_geometry.dart';
import 'package:varian/features/canvas/domain/canvas_selection.dart';
import 'package:varian/features/canvas/domain/frame_projection.dart';
import 'package:varian/features/canvas/domain/moodboard_peek_state.dart';
import 'package:varian/domain/models/connector_edge.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/stacki_style.dart';
import '../../utils/brush_path_smoother.dart';
import 'package:varian/features/canvas/utils/canvas_image_cache.dart';
import 'package:varian/features/media/domain/image_background_remover.dart';
import 'arrowhead_painter.dart';
import 'edge_painter.dart';
import 'stacki_style_painter.dart';

class NodePainter {
  static final Expando<Map<String, String>> _workspacePreviewReferences =
      Expando<Map<String, String>>();

  static String _workspacePreviewReference(
    DrawingPaperPayload payload,
    String nodeId,
  ) {
    final references = _workspacePreviewReferences[payload] ??=
        <String, String>{};
    return references[nodeId] ??=
        DrawingPaperPersistence.previewReferenceForPayload(
          payload,
          nodeId: nodeId,
        );
  }

  /// Resolves the actual painted backdrop behind [node] by alpha-blending
  /// enclosing visible frame/shape ancestors over [fallbackCanvasColor].
  static Color resolveBackdropColor(
    CanvasNode node,
    Map<String, CanvasNode> nodesById, {
    Map<String, String>? parentIds,
    required Color fallbackCanvasColor,
  }) {
    final resolvedParents =
        parentIds ?? CanvasSelectionMath.effectiveParentIds(nodesById.values);
    final layers = <Color>[];
    final visited = <String>{node.id};
    var currentParentId = resolvedParents[node.id];
    while (currentParentId != null && visited.add(currentParentId)) {
      final ancestor = nodesById[currentParentId];
      if (ancestor == null) break;
      if (ancestor.visible) {
        final payload = ancestor.payload;
        if (ancestor.type == NodeType.frame && payload is FramePayload) {
          final bg = payload.background;
          if (bg.a > 0.0) {
            layers.add(bg);
            if (bg.a >= 0.99) break;
          }
        } else if (payload is ShapePayload) {
          final effectiveAlpha = (payload.fill.a * payload.fillOpacity).clamp(
            0.0,
            1.0,
          );
          if (effectiveAlpha >= 0.45) {
            layers.add(payload.fill.withValues(alpha: effectiveAlpha));
            if (effectiveAlpha >= 0.99) break;
          }
        }
      }
      currentParentId = resolvedParents[ancestor.id];
    }
    var effective = fallbackCanvasColor;
    for (var i = layers.length - 1; i >= 0; i--) {
      final layer = layers[i];
      effective = layer.a >= 0.99 ? layer : Color.alphaBlend(layer, effective);
    }
    return effective;
  }

  static void paint(
    Canvas canvas,
    CanvasNode node, {
    CanvasRenderTokens renderTokens = CanvasRenderTokens.dark,
    Color? backdropColor,
    CanvasNode? textPathNode,
    DesignTokenSet? designTokens,
    CanvasImageCache? imageCache,
    List<CanvasNode> frameAncestors = const [],
    int nestedDepth = 0,
    StackiStyle? stackiStyleOverride,
    bool applyStackiBoxStyle = true,
    double textZoomScale = 1.0,
    MoodboardPeekState moodboardPeekState = const MoodboardPeekState.idle(),
    bool isSelected = false,
    bool showEditorGuides = true,
  }) {
    final cache = imageCache ?? CanvasImageCache.instance;
    if (!node.visible) return;

    canvas.save();
    if (node.type == NodeType.frame && node.payload is FramePayload) {
      final framePayload = node.payload as FramePayload;
      final transform = framePayload.transform3d ?? const Frame3DTransform();
      if (transform.rotationX != 0 ||
          transform.rotationY != 0 ||
          transform.perspective != 0 ||
          FrameProjection.hasSpatialAncestors(frameAncestors)) {
        FrameProjection.applyMatrix(
          canvas,
          FrameProjection.canvasMatrixForFrame(node, frameAncestors, transform),
        );
      } else {
        canvas.translate(node.x, node.y);
        if (node.rotation != 0.0) {
          canvas.translate(node.width / 2, node.height / 2);
          canvas.rotate(node.rotation);
          canvas.translate(-node.width / 2, -node.height / 2);
        }
      }
    } else if (FrameProjection.hasSpatialAncestors(frameAncestors)) {
      FrameProjection.applyMatrix(
        canvas,
        FrameProjection.canvasMatrixForAncestors(frameAncestors),
      );
      canvas.translate(node.x, node.y);
      if (node.rotation != 0) {
        canvas.translate(node.width / 2, node.height / 2);
        canvas.rotate(node.rotation);
        canvas.translate(-node.width / 2, -node.height / 2);
      }
    } else {
      canvas.translate(node.x, node.y);
      if (node.rotation != 0.0) {
        canvas.translate(node.width / 2, node.height / 2);
        canvas.rotate(node.rotation);
        canvas.translate(-node.width / 2, -node.height / 2);
      }
    }

    // Stacki CSS store consumption (direct-paint path): display hide,
    // transform, underlay, clip, filter layer. Flow geometry (margin
    // reflow, flex/grid placement, absolute placement) is owned by
    // StackiLayoutEngine, which writes final x/y at edit time — so
    // paint must NOT add margin/position offsets again (double-offset).
    // Widget-path nodes get the same treatment in _buildCanvasNodeLayer.
    final stackiStyle = stackiStyleOverride ?? StackiStylePainter.styleOf(node);
    if (StackiStylePainter.hidesNode(stackiStyle)) {
      canvas.restore();
      return;
    }
    // display:contents generates no own box: skip transform/underlay/
    // clip/blend/filter/opacity-on-this-node below (children paint
    // through their own paint() calls). Falls through to the bare
    // body switch with box effects disabled.
    final isContents =
        !applyStackiBoxStyle || StackiStylePainter.isContents(stackiStyle);
    final nodeBox = Size(node.width, node.height);
    if (!isContents) {
      StackiStylePainter.applyTransform(
        canvas,
        stackiStyle.transformCss,
        nodeBox,
      );
    }
    final stackiClip = isContents
        ? null
        : StackiStylePainter.clipPathFor(stackiStyle, nodeBox);
    if (stackiClip != null) {
      canvas.save();
      canvas.clipPath(stackiClip);
    }
    if (!isContents) {
      StackiStylePainter.paintUnderlay(
        canvas,
        stackiStyle,
        nodeBox,
        imageCache: cache,
      );
    }
    final stackiFilter = isContents
        ? null
        : StackiStylePainter.filterFor(stackiStyle);
    final stackiBlend = isContents
        ? null
        : StackiStylePainter.blendModeFor(stackiStyle);
    var stackiFilterLayer = false;
    if (stackiFilter != null || stackiBlend != null) {
      canvas.saveLayer(
        Rect.fromLTWH(0, 0, node.width, node.height),
        Paint()
          ..imageFilter = stackiFilter
          ..blendMode = stackiBlend ?? BlendMode.srcOver,
      );
      stackiFilterLayer = true;
    }

    final double effectiveOpacity = isContents
        ? node.opacity.clamp(0.0, 1.0)
        : (node.opacity * StackiStylePainter.opacityOf(stackiStyle)).clamp(
            0.0,
            1.0,
          );
    if (effectiveOpacity < 1.0) {
      var layerRect = Rect.fromLTWH(0, 0, node.width, node.height);
      if (node.type == NodeType.drawing && node.payload is DrawingPayload) {
        final dp = node.payload as DrawingPayload;
        layerRect = layerRect.inflate(max(8.0, dp.strokeWidth * 3.0));
      }
      final clipBounds = canvas.getLocalClipBounds();
      final boundedRect = clipBounds.isEmpty
          ? layerRect
          : layerRect.intersect(clipBounds.inflate(4.0));
      canvas.saveLayer(
        boundedRect.isEmpty ? layerRect : boundedRect,
        Paint()..color = Color.fromRGBO(255, 255, 255, effectiveOpacity),
      );
    }

    // A moodboard paints separate shells for its cover and backing sheets.
    // Filling the entire node here would hide the gaps between those shells.
    final payload = node.payload;
    final isMoodboard = payload is NestedBoardPayload && payload.isMoodboard;
    final isSkeuomorphicCard =
        !isMoodboard &&
        SkeuomorphicCardPainter.isSkeuomorphicCardType(node.type);
    final skeuomorphicSuppressed = switch (payload) {
      VideoPayload p => p.frameless,
      AudioPayload p => p.frameless,
      EmbedPayload p => p.frameless,
      StickyNotePayload p => !p.hasShadow,
      CodeBlockPayload p => !p.hasShadow,
      _ => false,
    };
    final skeuomorphicCustomRadius = switch (payload) {
      VideoPayload p => p.cornerRadius,
      AudioPayload p => p.cornerRadius,
      EmbedPayload p => p.cornerRadius,
      StickyNotePayload p => p.cornerRadius,
      CodeBlockPayload p => p.cornerRadius,
      FlipCardPayload p => p.cornerRadius,
      ActionButtonPayload p => p.cornerRadius,
      ColorSwatchPayload p => p.cornerRadius,
      _ => null,
    };
    final nodeLocalRect = Rect.fromLTWH(0, 0, node.width, node.height);
    if (isSkeuomorphicCard) {
      SkeuomorphicCardPainter.paintCardBacking3D(
        canvas,
        node.type,
        nodeLocalRect,
        renderTokens: renderTokens,
        isSelected: isSelected,
        customCornerRadius: skeuomorphicCustomRadius,
        suppressed: skeuomorphicSuppressed,
      );
    }

    switch (node.type) {
      case NodeType.rectangle:
        _paintRectangle(
          canvas,
          node,
          renderTokens: renderTokens,
          backdropColor: backdropColor,
          imageCache: cache,
        );
        break;
      case NodeType.ellipse:
        _paintEllipse(
          canvas,
          node,
          renderTokens: renderTokens,
          backdropColor: backdropColor,
          imageCache: cache,
        );
        break;
      case NodeType.line:
        _paintLine(
          canvas,
          node,
          renderTokens: renderTokens,
          backdropColor: backdropColor,
        );
        break;
      case NodeType.arrow:
        _paintArrow(
          canvas,
          node,
          renderTokens: renderTokens,
          backdropColor: backdropColor,
        );
        break;
      case NodeType.stickyNote:
        _paintStickyNote(canvas, node);
        break;
      case NodeType.stickyStack:
        _paintStickyStack(canvas, node);
        break;
      case NodeType.text:
        _paintText(
          canvas,
          node,
          textPathNode: textPathNode,
          stackiStyle: stackiStyle,
          textZoomScale: textZoomScale,
        );
        break;
      case NodeType.frame:
        _paintFrame(
          canvas,
          node,
          renderTokens: renderTokens,
          stackiStyle: stackiStyle,
          isSelected: isSelected,
          showEditorGuides: showEditorGuides,
          imageCache: cache,
        );
        break;
      case NodeType.diamond:
        _paintDiamond(
          canvas,
          node,
          renderTokens: renderTokens,
          backdropColor: backdropColor,
          imageCache: cache,
        );
        break;
      case NodeType.cylinder:
        _paintCylinder(
          canvas,
          node,
          renderTokens: renderTokens,
          backdropColor: backdropColor,
        );
        break;
      case NodeType.parallelogram:
        _paintParallelogram(
          canvas,
          node,
          renderTokens: renderTokens,
          backdropColor: backdropColor,
        );
        break;
      case NodeType.drawing:
        _paintDrawing(
          canvas,
          node,
          paperColor: backdropColor ?? renderTokens.canvas,
        );
        break;
      case NodeType.vectorPath:
        _paintVectorPath(canvas, node, imageCache: cache);
        break;
      case NodeType.component:
        _paintComponent(
          canvas,
          node,
          designTokens: designTokens,
          renderTokens: renderTokens,
          imageCache: cache,
        );
        break;
      case NodeType.drawingPaper:
        _paintDrawingPaper(canvas, node, imageCache: cache);
        break;
      case NodeType.group:
        _paintGroup(canvas, node);
        break;
      case NodeType.image:
        _paintImage(canvas, node, imageCache: cache);
        break;
      case NodeType.fileCard:
        _paintFileCard(canvas, node, renderTokens: renderTokens);
        break;
      case NodeType.model3d:
        _paintModel3D(canvas, node);
        break;
      case NodeType.linkCard:
        _paintLinkCard(
          canvas,
          node,
          renderTokens: renderTokens,
          stackiStyle: stackiStyle,
        );
        break;
      case NodeType.videoCard:
        _paintVideoCard(canvas, node, imageCache: cache);
        break;
      case NodeType.audioCard:
        _paintAudioCard(canvas, node);
        break;
      case NodeType.mapCard:
        _paintMapCard(canvas, node);
        break;
      case NodeType.colorSwatch:
        _paintColorSwatch(canvas, node, renderTokens: renderTokens);
        break;
      case NodeType.sketchCard:
        _paintSketchCard(canvas, node);
        break;
      case NodeType.annotatedImage:
        _paintAnnotatedImage(canvas, node);
        break;
      case NodeType.columnContainer:
        _paintColumnContainer(canvas, node, renderTokens);
        break;
      case NodeType.nestedBoard:
        final board = node.payload;
        if (board is NestedBoardPayload && board.isMoodboard) {
          _paintMoodboard(
            canvas,
            node,
            board,
            renderTokens,
            cache,
            nestedDepth: nestedDepth,
            peekState: moodboardPeekState,
          );
        } else {
          _paintNestedBoard(
            canvas,
            node,
            renderTokens,
            nestedDepth: nestedDepth,
          );
        }
        break;
      case NodeType.tableGrid:
        _paintTableGrid(canvas, node, renderTokens);
        break;
      case NodeType.todoList:
        _paintTodoList(canvas, node, renderTokens);
        break;
      case NodeType.chart:
        ChartCanvasPainter.paint(
          canvas,
          node,
          node.payload is ChartPayload
              ? node.payload as ChartPayload
              : ChartPayload(),
          tokens: renderTokens,
        );
        break;
      case NodeType.document:
        _paintDocument(canvas, node);
        break;
      case NodeType.embed:
        _paintEmbed(canvas, node);
        break;
      case NodeType.mermaid:
        _paintMermaid(canvas, node, renderTokens: renderTokens);
        break;
      case NodeType.mindMap:
        _paintMindMap(canvas, node, renderTokens);
        break;
      case NodeType.codeBlock:
        _paintCodeBlock(canvas, node);
        break;
      case NodeType.flipCard:
        _paintFlipCard(canvas, node);
        break;
      case NodeType.actionButton:
        _paintActionButton(canvas, node);
        break;
      case NodeType.matrix2x2:
        _paintMatrix2x2(canvas, node, renderTokens: renderTokens);
        break;
      case NodeType.timeline:
        _paintTimeline(canvas, node);
        break;
      case NodeType.poll:
        _paintPoll(canvas, node, renderTokens);
        break;
      case NodeType.alignmentScale:
        _paintAlignmentScale(canvas, node, renderTokens);
        break;
      case NodeType.spinnerWheel:
        _paintSpinnerWheel(canvas, node, renderTokens);
        break;
      case NodeType.aiFlowNode:
        _paintAiFlowNode(canvas, node);
        break;
      case NodeType.mathNode:
        // Interactive Math workflow nodes are rendered live by MathNodeOverlay.
        break;
      case NodeType.binder:
        // Interactive 3D plush journal nodes are rendered live by BinderNode.
        break;
      case NodeType.sticker:
        // Global Canvas Sticker / Element nodes are rendered live by StickerCanvasNode.
        break;
      case NodeType.mindMapNode:
        _paintMindMapNode(canvas, node, renderTokens);
        break;
    }

    if (isSkeuomorphicCard && !skeuomorphicSuppressed) {
      SkeuomorphicCardPainter.paintBevelOverlay3D(
        canvas,
        node.type,
        nodeLocalRect,
        renderTokens: renderTokens,
        isSelected: isSelected,
      );
    }

    if (!isContents) {
      StackiStylePainter.paintVignetteAndTint(canvas, stackiStyle, nodeBox);
    }

    // Paint universal node pins if present (on any node type)
    if (node.pins.isNotEmpty) {
      _paintNodeAnnotationPins(canvas, node, renderTokens);
    }

    if (effectiveOpacity < 1.0) {
      canvas.restore();
    }
    if (stackiFilterLayer) {
      canvas.restore();
    }
    if (stackiClip != null) {
      canvas.restore();
    }
    canvas.restore();
  }

  static void _paintNodeAnnotationPins(
    Canvas canvas,
    CanvasNode node,
    CanvasRenderTokens renderTokens,
  ) {
    // Top-Right Corner Pin Badge Indicator placed outside top-right corner
    final unresolvedCount = node.pins.where((p) => !p.isResolved).length;
    final badgeColor = unresolvedCount > 0
        ? renderTokens.warning
        : renderTokens.success;
    final badgeWidth = unresolvedCount > 9 ? 48.0 : 40.0;
    const badgeHeight = 22.0;
    final badgeRect = RRect.fromRectAndCorners(
      Rect.fromLTWH(
        node.width - badgeWidth,
        -badgeHeight - 6,
        badgeWidth,
        badgeHeight,
      ),
      topLeft: const Radius.circular(11),
      topRight: const Radius.circular(11),
      bottomLeft: const Radius.circular(11),
      bottomRight: const Radius.circular(11),
    );

    // Subtle drop shadow for outside badge
    canvas.drawRRect(
      badgeRect.shift(const Offset(0, 2)),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.3)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );

    canvas.drawRRect(badgeRect, Paint()..color = badgeColor);
    canvas.drawRRect(
      badgeRect,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.5)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );

    final badgeText = unresolvedCount > 0 ? '📌 $unresolvedCount' : '✓ All';
    final badgeSpan = TextSpan(
      text: badgeText,
      style: const TextStyle(
        color: Colors.white,
        fontSize: 10,
        fontWeight: FontWeight.bold,
      ),
    );
    final badgePainter = TextPainter(
      text: badgeSpan,
      textDirection: TextDirection.ltr,
    )..layout();
    badgePainter.paint(
      canvas,
      Offset(
        (node.width - badgeWidth) + (badgeWidth - badgePainter.width) / 2,
        -badgeHeight - 6 + (badgeHeight - badgePainter.height) / 2,
      ),
    );

    // Render pin markers and tooltips placed outside the right edge of the node
    for (int i = 0; i < node.pins.length; i++) {
      final pin = node.pins[i];
      final targetPoint = pin.position;

      Color markerColor = pin.color;
      if (pin.isResolved) {
        markerColor = const Color(0xFF10B981);
      } else if (pin.status == AnnotationPinStatus.issue) {
        markerColor = const Color(0xFFEF4444);
      } else if (pin.status == AnnotationPinStatus.inProgress) {
        markerColor = const Color(0xFFF59E0B);
      }

      // Pin badge position on the outside right margin of the item
      final pinBadgeCenter = Offset(
        node.width + 16.0,
        (targetPoint.dy).clamp(12.0, node.height - 12.0),
      );

      // 1. Small dot target on the exact clicked position inside the item
      canvas.drawCircle(targetPoint, 3.5, Paint()..color = markerColor);
      canvas.drawCircle(
        targetPoint,
        3.5,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0,
      );

      // 2. Leader connection line from target point to outside pin badge
      final leaderPaint = Paint()
        ..color = markerColor.withValues(alpha: 0.65)
        ..strokeWidth = 1.2
        ..style = PaintingStyle.stroke;

      final leaderPath = Path()
        ..moveTo(targetPoint.dx, targetPoint.dy)
        ..cubicTo(
          targetPoint.dx + (pinBadgeCenter.dx - targetPoint.dx) * 0.5,
          targetPoint.dy,
          pinBadgeCenter.dx - 10,
          pinBadgeCenter.dy,
          pinBadgeCenter.dx - 12,
          pinBadgeCenter.dy,
        );
      canvas.drawPath(leaderPath, leaderPaint);

      // 3. Shadow for outside pin badge
      canvas.drawCircle(
        pinBadgeCenter.translate(0, 2),
        12,
        Paint()
          ..color = Colors.black.withValues(alpha: 0.35)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
      );

      // 4. Pin Pinhead outside
      canvas.drawCircle(pinBadgeCenter, 12, Paint()..color = markerColor);
      canvas.drawCircle(
        pinBadgeCenter,
        12,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.8,
      );

      // 5. Pin number / check icon
      final pinLabel = pin.isResolved ? '✓' : '${i + 1}';
      final numSpan = TextSpan(
        text: pinLabel,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.bold,
        ),
      );
      final numPainter = TextPainter(
        text: numSpan,
        textDirection: TextDirection.ltr,
      )..layout();
      numPainter.paint(
        canvas,
        Offset(
          pinBadgeCenter.dx - numPainter.width / 2,
          pinBadgeCenter.dy - numPainter.height / 2,
        ),
      );

      // 6. Comment bubble beside the outside pin badge
      if (pin.text.trim().isNotEmpty) {
        final commentText = pin.text.trim();
        final tooltipSpan = TextSpan(
          text: commentText.length > 20
              ? '${commentText.substring(0, 18)}...'
              : commentText,
          style: TextStyle(
            color: pin.isResolved ? const Color(0xFF94A3B8) : Colors.white,
            fontSize: 9,
            fontWeight: FontWeight.w500,
            decoration: pin.isResolved ? TextDecoration.lineThrough : null,
          ),
        );
        final tooltipPainter = TextPainter(
          text: tooltipSpan,
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: 140);
        final tooltipWidth = tooltipPainter.width + 12;
        const tooltipHeight = 20.0;

        final tooltipX = pinBadgeCenter.dx + 16.0;
        final tooltipY = pinBadgeCenter.dy - tooltipHeight / 2;

        final bubbleRect = RRect.fromRectAndRadius(
          Rect.fromLTWH(tooltipX, tooltipY, tooltipWidth, tooltipHeight),
          const Radius.circular(4),
        );
        canvas.drawRRect(
          bubbleRect.shift(const Offset(0, 2)),
          Paint()
            ..color = Colors.black.withValues(alpha: 0.35)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
        );
        canvas.drawRRect(
          bubbleRect,
          Paint()..color = const Color(0xFF0F172A).withValues(alpha: 0.95),
        );
        canvas.drawRRect(
          bubbleRect,
          Paint()
            ..color = markerColor.withValues(alpha: 0.6)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.8,
        );
        tooltipPainter.paint(
          canvas,
          Offset(
            tooltipX + 6,
            tooltipY + (tooltipHeight - tooltipPainter.height) / 2,
          ),
        );
      }
    }
  }

  static (Alignment, Alignment) _gradientAlignments(double angleDegrees) {
    final rad = angleDegrees * pi / 180.0;
    final dx = cos(rad);
    final dy = sin(rad);
    return (Alignment(-dx, -dy), Alignment(dx, dy));
  }

  static FontWeight _fontWeightFromInt(int weight) => switch (weight) {
    <= 150 => FontWeight.w100,
    <= 250 => FontWeight.w200,
    <= 350 => FontWeight.w300,
    <= 450 => FontWeight.w400,
    <= 550 => FontWeight.w500,
    <= 650 => FontWeight.w600,
    <= 750 => FontWeight.w700,
    <= 850 => FontWeight.w800,
    _ => FontWeight.w900,
  };

  static BoxFit _boxFitFromName(String fit) => switch (fit) {
    'contain' => BoxFit.contain,
    'fill' => BoxFit.fill,
    'fitWidth' => BoxFit.fitWidth,
    'fitHeight' => BoxFit.fitHeight,
    _ => BoxFit.cover,
  };

  static void _paintImageFillInPath(
    Canvas canvas,
    Path clipPath,
    Rect bounds, {
    required CanvasImageCache cache,
    String? localPath,
    String? url,
    String? storagePath,
    String fit = 'cover',
    double opacity = 1.0,
    BlendMode blendMode = BlendMode.srcOver,
  }) {
    if (bounds.isEmpty || opacity <= 0.001) return;
    final sourceKey = (localPath != null && localPath.isNotEmpty)
        ? localPath
        : (url != null && url.isNotEmpty)
        ? url
        : (storagePath != null && storagePath.isNotEmpty)
        ? storagePath
        : null;
    if (sourceKey == null) return;
    final image = cache.getImage(sourceKey);
    if (image == null) return;
    canvas.save();
    canvas.clipPath(clipPath);
    final paint = Paint()
      ..isAntiAlias = true
      ..filterQuality = FilterQuality.medium
      ..blendMode = blendMode
      ..color = Color.fromRGBO(255, 255, 255, opacity.clamp(0.0, 1.0));
    if (fit == 'tile') {
      paint.shader = ui.ImageShader(
        image,
        TileMode.repeated,
        TileMode.repeated,
        Matrix4.identity().storage,
      );
      canvas.drawRect(bounds, paint);
    } else {
      final srcSize = Size(image.width.toDouble(), image.height.toDouble());
      final fitted = applyBoxFit(_boxFitFromName(fit), srcSize, bounds.size);
      final srcRect = Alignment.center.inscribe(
        fitted.source,
        Offset.zero & srcSize,
      );
      final dstRect = Alignment.center.inscribe(fitted.destination, bounds);
      canvas.drawImageRect(image, srcRect, dstRect, paint);
    }
    canvas.restore();
  }

  static void _paintShapeStrokeWithOptions(
    Canvas canvas,
    Path path,
    Rect bounds,
    ShapePayload payload, {
    required int seed,
  }) {
    if (payload.strokeWidth <= 0) return;
    final strokePaint = Paint()
      ..color = payload.stroke
      ..style = PaintingStyle.stroke
      ..strokeWidth = payload.strokeWidth
      ..strokeCap = payload.strokeCap
      ..strokeJoin = payload.strokeJoin;

    void drawPathStroke(Path targetPath, Paint p) {
      if (payload.customDashPattern.length >= 2 &&
          payload.customDashPattern[0] > 0 &&
          payload.customDashPattern[1] > 0) {
        final dashPath = Path();
        for (final metric in targetPath.computeMetrics()) {
          var dist = 0.0;
          var idx = 0;
          while (dist < metric.length) {
            final segLen = payload
                .customDashPattern[idx % payload.customDashPattern.length];
            if (segLen <= 0) break;
            final next = min(dist + segLen, metric.length);
            if (idx.isEven) {
              dashPath.addPath(metric.extractPath(dist, next), Offset.zero);
            }
            dist = next;
            idx++;
          }
        }
        canvas.drawPath(dashPath, p);
      } else {
        _paintStyledPath(
          canvas,
          targetPath,
          p,
          payload.strokeStyle,
          seed: seed,
        );
      }
    }

    switch (payload.strokeAlign) {
      case FrameStrokePosition.inside:
        canvas.save();
        canvas.clipPath(path);
        drawPathStroke(
          path,
          strokePaint..strokeWidth = payload.strokeWidth * 2,
        );
        canvas.restore();
        break;
      case FrameStrokePosition.outside:
        canvas.save();
        final outerBounds = bounds.inflate(payload.strokeWidth * 2 + 8);
        final outsideClip = Path()
          ..fillType = PathFillType.evenOdd
          ..addRect(outerBounds)
          ..addPath(path, Offset.zero);
        canvas.clipPath(outsideClip);
        drawPathStroke(
          path,
          strokePaint..strokeWidth = payload.strokeWidth * 2,
        );
        canvas.restore();
        break;
      case FrameStrokePosition.center:
        drawPathStroke(path, strokePaint);
        break;
    }
  }

  static void _paintVectorPath(
    Canvas canvas,
    CanvasNode node, {
    CanvasImageCache? imageCache,
  }) {
    final payload = node.payload as VectorPathPayload;
    final subpaths = payload.allSubpaths;
    if (subpaths.isEmpty) return;

    final path = payload.toPath();
    final fillPath = payload.toPath(closeOpenSubpaths: true);
    final innerEffects = <VectorEffect>[];
    for (final effect in payload.effects) {
      if (!effect.enabled) continue;
      if (effect.type == VectorEffectType.innerShadow) {
        innerEffects.add(effect);
        continue;
      }
      final effectPaint = Paint()..style = PaintingStyle.fill;
      switch (effect.type) {
        case VectorEffectType.dropShadow:
          effectPaint.color = effect.color;
          if (effect.blurRadius > 0) {
            effectPaint.maskFilter = MaskFilter.blur(
              BlurStyle.normal,
              effect.blurRadius,
            );
          }
          canvas.drawPath(fillPath.shift(effect.offset), effectPaint);
        case VectorEffectType.blur:
          canvas.saveLayer(
            Rect.fromLTWH(0, 0, node.width, node.height),
            Paint()
              ..imageFilter = ui.ImageFilter.blur(
                sigmaX: effect.blurRadius,
                sigmaY: effect.blurRadius,
              ),
          );
          canvas.drawPath(fillPath, effectPaint..color = Colors.white);
          canvas.restore();
        case VectorEffectType.outline:
          canvas.drawPath(
            path,
            Paint()
              ..color = effect.color
              ..style = PaintingStyle.stroke
              ..strokeWidth = effect.spread.clamp(1.0, 1000.0),
          );
        case VectorEffectType.innerShadow:
          break;
      }
    }
    if (payload.allSubpaths.isNotEmpty) {
      final bounds = Rect.fromLTWH(0, 0, node.width, node.height);
      final fillPaint = Paint()..style = PaintingStyle.fill;
      if (payload.isGradientFill && payload.gradientType != FillType.image) {
        final colors = [payload.fill, payload.gradientEndColor];
        final (begin, end) = _gradientAlignments(payload.gradientAngle);
        fillPaint.shader = switch (payload.gradientType) {
          FillType.radialGradient => RadialGradient(
            colors: colors,
          ).createShader(bounds),
          FillType.angularGradient => SweepGradient(
            colors: colors,
          ).createShader(bounds),
          _ => LinearGradient(
            begin: begin,
            end: end,
            colors: colors,
          ).createShader(bounds),
        };
      } else {
        fillPaint.color = payload.fill;
      }
      canvas.drawPath(fillPath, fillPaint);
      if (payload.gradientType == FillType.image && imageCache != null) {
        _paintImageFillInPath(
          canvas,
          fillPath,
          bounds,
          cache: imageCache,
          localPath: payload.fillImageLocalPath,
          url: payload.fillImageUrl,
          storagePath: payload.fillImageStoragePath,
          fit: payload.fillImageFit,
          opacity: payload.fillImageOpacity,
        );
      }
    }

    if (payload.strokeWidth > 0) {
      final strokePaint = Paint()
        ..color = payload.stroke
        ..style = PaintingStyle.stroke
        ..strokeWidth = payload.strokeWidth
        // A square cap is flat but flush with the path endpoint. StrokeCap.square
        // extends beyond it by half the stroke width, creating a visible nub.
        ..strokeCap = payload.strokeCap == VectorStrokeCap.round
            ? StrokeCap.round
            : StrokeCap.butt
        ..strokeJoin = payload.strokeJoin == VectorStrokeJoin.miter
            ? StrokeJoin.miter
            : (payload.strokeJoin == VectorStrokeJoin.bevel
                  ? StrokeJoin.bevel
                  : StrokeJoin.round);

      if (payload.dashPattern.length >= 2) {
        final dashPath = Path();
        final metrics = path.computeMetrics();
        final dashOn = payload.dashPattern[0];
        final dashOff = payload.dashPattern[1];
        if (dashOn > 0 && dashOff > 0) {
          final cycle = dashOn + dashOff;
          var phase = payload.dashOffset % cycle;
          if (phase < 0) phase += cycle;
          var phaseIndex = 0;
          while (phase >= (phaseIndex == 0 ? dashOn : dashOff)) {
            phase -= phaseIndex == 0 ? dashOn : dashOff;
            phaseIndex = 1 - phaseIndex;
          }
          for (final metric in metrics) {
            double distance = 0.0;
            var patternIndex = phaseIndex;
            var remaining = (patternIndex == 0 ? dashOn : dashOff) - phase;
            while (distance < metric.length) {
              final length = min(remaining, metric.length - distance);
              if (patternIndex == 0 && length > 0) {
                dashPath.addPath(
                  metric.extractPath(distance, distance + length),
                  Offset.zero,
                );
              }
              distance += length;
              patternIndex = 1 - patternIndex;
              remaining = patternIndex == 0 ? dashOn : dashOff;
            }
          }
          canvas.drawPath(dashPath, strokePaint);
        } else {
          canvas.drawPath(path, strokePaint);
        }
      } else {
        canvas.drawPath(path, strokePaint);
      }
    }

    for (final effect in innerEffects) {
      _paintInnerShadow(canvas, fillPath, node, effect);
    }
  }

  static void _paintInnerShadow(
    Canvas canvas,
    Path fillPath,
    CanvasNode node,
    VectorEffect effect,
  ) {
    final blurRadius = effect.blurRadius.clamp(0.0, 1000.0).toDouble();
    final spread = max(0.0, effect.spread);
    if (effect.color.a == 0.0 ||
        (blurRadius == 0.0 && spread == 0.0 && effect.offset == Offset.zero)) {
      return;
    }

    final padding =
        blurRadius * 3.0 +
        max(effect.offset.dx.abs(), effect.offset.dy.abs()) +
        spread +
        4.0;
    final layerBounds = Rect.fromLTWH(
      -padding,
      -padding,
      node.width + padding * 2.0,
      node.height + padding * 2.0,
    );

    final shadowPaint = Paint()
      ..color = effect.color
      ..style = PaintingStyle.fill;
    if (blurRadius > 0.0) {
      shadowPaint.maskFilter = MaskFilter.blur(BlurStyle.normal, blurRadius);
    }

    final erasePaint = Paint()
      ..color = Colors.white
      ..blendMode = BlendMode.dstOut
      ..style = PaintingStyle.fill;
    if (blurRadius > 0.0) {
      erasePaint.maskFilter = MaskFilter.blur(BlurStyle.normal, blurRadius);
    }

    canvas.saveLayer(layerBounds, Paint());
    _drawSpreadPath(canvas, fillPath, shadowPaint, spread);
    _drawSpreadPath(canvas, fillPath.shift(effect.offset), erasePaint, spread);
    canvas.restore();
  }

  static void _drawSpreadPath(
    Canvas canvas,
    Path path,
    Paint paint,
    double spread,
  ) {
    canvas.drawPath(path, paint);
    if (spread <= 0.0) return;
    final outlinePaint = Paint()
      ..color = paint.color
      ..blendMode = paint.blendMode
      ..style = PaintingStyle.stroke
      ..strokeWidth = spread * 2.0
      ..maskFilter = paint.maskFilter;
    canvas.drawPath(path, outlinePaint);
  }

  static void _paintComponent(
    Canvas canvas,
    CanvasNode node, {
    DesignTokenSet? designTokens,
    CanvasRenderTokens renderTokens = CanvasRenderTokens.dark,
    CanvasImageCache? imageCache,
  }) {
    final payload = node.payload is ComponentPayload
        ? node.payload as ComponentPayload
        : ComponentPayload(
            masterComponentId: node.id,
            componentName: node.name ?? 'Component',
          );
    final resolvedBackground = _resolveComponentColor(
      payload,
      'backgroundColor',
      designTokens,
    );
    final resolvedBorder = _resolveComponentColor(
      payload,
      'borderColor',
      designTokens,
    );
    final resolvedTheme = _resolveComponentColor(
      payload,
      'themeColor',
      designTokens,
    );
    final rect = Rect.fromLTWH(0, 0, node.width, node.height);
    final rrect = RRect.fromRectAndRadius(
      rect,
      Radius.circular(payload.cornerRadius),
    );

    if (payload.hasShadow && payload.shadowBlur > 0) {
      canvas.drawRRect(
        rrect.shift(Offset(payload.shadowOffsetX, payload.shadowOffsetY)),
        Paint()
          ..color = payload.shadowColor
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, payload.shadowBlur),
      );
    }

    final bgColor = resolvedBackground ?? payload.backgroundColor;
    final bgPaint = Paint()..style = PaintingStyle.fill;
    if (payload.backgroundGradientEnd != null) {
      bgPaint.shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [bgColor, payload.backgroundGradientEnd!],
      ).createShader(rect);
    } else {
      bgPaint.color = bgColor;
    }
    canvas.drawRRect(rrect, bgPaint);

    final borderColor =
        resolvedBorder ??
        resolvedTheme ??
        (payload.borderColor != const Color(0xFFA855F7)
            ? payload.borderColor
            : (payload.isMaster
                  ? const Color(0xFF9333EA)
                  : const Color(0xFF38BDF8)));
    final borderPaint = Paint()
      ..color = borderColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = payload.borderWidth > 0 ? payload.borderWidth : 1.5;
    canvas.drawRRect(rrect, borderPaint);

    // Keep the canvas mark compact; the component name stays in the inspector.
    if (payload.showBadge) {
      final badgeBg = RRect.fromRectAndCorners(
        Rect.fromLTWH(0, 0, min(node.width, 22.0), 22),
        topLeft: Radius.circular(payload.cornerRadius),
        bottomRight: const Radius.circular(6),
      );
      canvas.drawRRect(
        badgeBg,
        Paint()..color = borderColor.withValues(alpha: 0.22),
      );

      final badgePainter = TextPainter(
        text: TextSpan(
          text: String.fromCharCode(payload.isMaster ? 0x2756 : 0x25C7),
          style: TextStyle(
            color: borderColor,
            fontSize: 11.0,
            fontWeight: FontWeight.bold,
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout(maxWidth: max(10, node.width - 8));
      badgePainter.paint(canvas, const Offset(6, 4));

      if (payload.readyForDev && node.width >= 56) {
        const devColor = Color(0xFF10B981);
        const badgeWidth = 28.0;
        final devBg = RRect.fromRectAndCorners(
          Rect.fromLTWH(node.width - badgeWidth, 0, badgeWidth, 20),
          topRight: Radius.circular(payload.cornerRadius),
          bottomLeft: const Radius.circular(6),
        );
        canvas.drawRRect(
          devBg,
          Paint()..color = devColor.withValues(alpha: 0.2),
        );
        final devPainter = TextPainter(
          text: const TextSpan(
            text: '</>',
            style: TextStyle(
              color: devColor,
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          textDirection: TextDirection.ltr,
          maxLines: 1,
        )..layout(maxWidth: badgeWidth);
        devPainter.paint(
          canvas,
          Offset(
            node.width - badgeWidth + (badgeWidth - devPainter.width) / 2,
            4,
          ),
        );
      }
    }

    // Render each template child through the same painter as a canvas node.
    if (payload.templateChildren.isNotEmpty) {
      canvas.save();
      if (payload.clipContent) {
        // Clip to component bounding box to prevent visual overflow
        canvas.clipRRect(rrect);
      }

      for (final child in payload.templateChildren) {
        final effectiveChild = _resolveComponentChild(
          child,
          payload,
          designTokens: designTokens,
        );
        if (!effectiveChild.visible) continue;

        NodePainter.paint(
          canvas,
          effectiveChild,
          designTokens: designTokens,
          renderTokens: renderTokens,
          imageCache: imageCache,
        );
      }

      for (final slot in payload.slots) {
        final slotChildren = payload.resolvedSlotChildren(slot.id);
        if (slotChildren.isEmpty) {
          if (payload.isMaster) _paintSlotPlaceholder(canvas, slot);
          continue;
        }
        for (final child in slotChildren) {
          final effectiveChild = _resolveComponentChild(
            child,
            payload,
            designTokens: designTokens,
          );
          if (!effectiveChild.visible) continue;
          canvas.save();
          canvas.clipRect(
            Rect.fromLTWH(slot.x, slot.y, slot.width, slot.height),
          );
          NodePainter.paint(
            canvas,
            effectiveChild.copyWith(
              x: slot.x + effectiveChild.x,
              y: slot.y + effectiveChild.y,
            ),
            designTokens: designTokens,
            renderTokens: renderTokens,
            imageCache: imageCache,
          );
          canvas.restore();
        }
      }

      canvas.restore();
    } else {
      // Show Props or Default content
      final propKeys = payload.propertyValues.keys.toList();
      if (propKeys.isNotEmpty) {
        for (int i = 0; i < min(propKeys.length, 2); i++) {
          final k = propKeys[i];
          final v = payload.propertyValues[k];
          final propY = 32.0 + (i * 18.0);
          if (propY + 14 <= node.height) {
            final propSpan = TextSpan(
              text: '$k: $v',
              style: const TextStyle(
                color: Color(0xFF94A3B8),
                fontSize: 9.5,
                fontFamily: 'monospace',
              ),
            );
            final pp = TextPainter(
              text: propSpan,
              textDirection: TextDirection.ltr,
            )..layout(maxWidth: max(10, node.width - 20));
            pp.paint(canvas, Offset(12, propY));
          }
        }
      }
    }
  }

  static void _paintMindMap(
    Canvas canvas,
    CanvasNode node,
    CanvasRenderTokens renderTokens,
  ) {
    final rect = Rect.fromLTWH(0, 0, node.width, node.height);
    final paint = Paint()
      ..color = renderTokens.panelElevated
      ..style = PaintingStyle.fill;
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(10)),
      paint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(10)),
      Paint()
        ..color = renderTokens.selection
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    final payload = node.payload as MindMapPayload;
    final text = TextPainter(
      text: TextSpan(
        text: payload.text,
        style: TextStyle(color: renderTokens.text, fontSize: 14),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 2,
      ellipsis: '…',
    )..layout(maxWidth: (node.width - 24).clamp(0, double.infinity));
    text.paint(canvas, Offset(12, (node.height - text.height) / 2));
  }

  static void _paintMindMapNode(
    Canvas canvas,
    CanvasNode node,
    CanvasRenderTokens renderTokens,
  ) {
    final payload = node.payload is MindMapNodePayload
        ? node.payload as MindMapNodePayload
        : MindMapNodePayload();
    final isRoot = payload.depth == 0;
    final radius = Radius.circular(isRoot ? 14 : 10);
    final rect = Rect.fromLTWH(0, 0, node.width, node.height);
    final rrect = RRect.fromRectAndRadius(rect, radius);

    // Subtle elevation shadow
    canvas.drawRRect(
      rrect.shift(const Offset(0, 2)),
      Paint()
        ..color = Colors.black.withValues(alpha: isRoot ? 0.22 : 0.14)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );

    if (isRoot) {
      canvas.drawRRect(rrect, Paint()..color = payload.branchColor);
      canvas.drawRRect(
        rrect,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.25)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    } else {
      canvas.drawRRect(rrect, Paint()..color = renderTokens.panelElevated);
      canvas.save();
      canvas.clipRRect(rrect);
      final accentX = payload.side == MindMapSide.left ? node.width - 5.0 : 0.0;
      canvas.drawRect(
        Rect.fromLTWH(accentX, 0, 5.0, node.height),
        Paint()..color = payload.branchColor,
      );
      canvas.restore();
      canvas.drawRRect(
        rrect,
        Paint()
          ..color = payload.branchColor.withValues(alpha: 0.55)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    }

    final textColor = isRoot
        ? (payload.branchColor.computeLuminance() > 0.5
              ? const Color(0xFF0F172A)
              : Colors.white)
        : renderTokens.text;
    final horizontalPad = isRoot ? 16.0 : 14.0;
    final titlePainter = TextPainter(
      text: TextSpan(
        text: payload.text.trim().isEmpty ? 'Topic' : payload.text,
        style: TextStyle(
          color: textColor,
          fontSize: isRoot ? 15 : 13.5,
          fontWeight: isRoot ? FontWeight.w700 : FontWeight.w600,
        ),
      ),
      textDirection: TextDirection.ltr,
      textAlign: isRoot ? TextAlign.center : TextAlign.left,
      maxLines: 2,
      ellipsis: '…',
    )..layout(maxWidth: max(12.0, node.width - horizontalPad * 2));

    final textX = isRoot
        ? (node.width - titlePainter.width) / 2
        : (payload.side == MindMapSide.left ? 12.0 : 14.0);
    titlePainter.paint(
      canvas,
      Offset(textX, (node.height - titlePainter.height) / 2),
    );

    if (payload.collapsed) {
      const badgeRadius = 10.0;
      final badgeCenterX = payload.side == MindMapSide.left
          ? -badgeRadius * 0.4
          : node.width + badgeRadius * 0.4;
      final badgeCenter = Offset(badgeCenterX, node.height / 2);
      canvas.drawCircle(
        badgeCenter,
        badgeRadius,
        Paint()..color = payload.branchColor,
      );
      canvas.drawCircle(
        badgeCenter,
        badgeRadius,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
      final badgePainter = TextPainter(
        text: const TextSpan(
          text: '+',
          style: TextStyle(
            color: Colors.white,
            fontSize: 12,
            fontWeight: FontWeight.w700,
            height: 1.0,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      badgePainter.paint(
        canvas,
        Offset(
          badgeCenter.dx - badgePainter.width / 2,
          badgeCenter.dy - badgePainter.height / 2,
        ),
      );
    }
  }

  static CanvasNode _resolveComponentChild(
    CanvasNode child,
    ComponentPayload component, {
    DesignTokenSet? designTokens,
  }) => ComponentInstanceFactory.resolveChildForRendering(
    child,
    component,
    designTokens: designTokens,
  );

  static Color? _resolveComponentColor(
    ComponentPayload component,
    String target,
    DesignTokenSet? designTokens,
  ) {
    final value = component.resolvedTargetValue(
      target,
      designTokens: designTokens,
    );
    return _colorFromValue(value);
  }

  static Color? _colorFromValue(Object? value) {
    if (value is Color) return value;
    if (value is num) return Color(value.toInt());
    if (value is! String) return null;
    var hex = value.trim().replaceFirst('#', '');
    if (hex.length == 6) hex = 'FF$hex';
    final parsed = int.tryParse(hex, radix: 16);
    return parsed == null ? null : Color(parsed);
  }

  static void _paintSlotPlaceholder(Canvas canvas, ComponentSlot slot) {
    final paint = Paint()
      ..color = const Color(0xFF94A3B8).withValues(alpha: 0.45)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final rect = Rect.fromLTWH(slot.x, slot.y, slot.width, slot.height);
    canvas.drawRect(rect, paint);
    final labelPainter = TextPainter(
      text: TextSpan(
        text: slot.name,
        style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 9),
      ),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: max(10, slot.width - 8));
    labelPainter.paint(canvas, Offset(slot.x + 4, slot.y + 4));
  }

  static bool _isSingleDotStroke(List<Offset> points) {
    if (points.length <= 1) return true;
    final first = points.first;
    for (int i = 1; i < points.length; i++) {
      if ((points[i] - first).distance >= 0.5) return false;
    }
    return true;
  }

  /// Paints a single-point brush dab matching the active [brushType] geometry.
  static void paintBrushDot(
    Canvas canvas, {
    required Offset center,
    required BrushType brushType,
    required Paint strokePaint,
    required double safeScale,
  }) {
    if (brushType == BrushType.eraser) return;
    KritaBrushEngine.paintDot(
      canvas,
      center: center,
      brush: KritaBrushCatalog.toStudioBrush(brushType),
      color: strokePaint.color,
      size: max(1.0, strokePaint.strokeWidth),
    );
  }

  /// Renders a brush stroke (or single-point dot) in scaled device coordinates.
  /// Shared between committed [NodePainter._paintDrawing] and live preview in
  /// [CanvasPainter._paintActiveBrushStroke].
  static void paintBrushStroke(
    Canvas canvas, {
    required List<Offset> points,
    List<CanvasBrushPoint> inputPoints = const [],
    BrushStudioConfig? engineConfig,
    required BrushType brushType,
    required Color strokeColor,
    required double strokeWidth,
    required double opacity,
    required bool isSmoothed,
    required double safeScale,
    Color paperColor = Colors.white,
  }) {
    if (points.isEmpty || brushType == BrushType.eraser) return;

    if (engineConfig != null) {
      final samples = inputPoints.isEmpty
          ? [
              for (final point in points)
                DrawingStrokePoint(
                  x: point.dx * safeScale,
                  y: point.dy * safeScale,
                ),
            ]
          : [
              for (final sample in inputPoints)
                DrawingStrokePoint(
                  x: sample.position.dx * safeScale,
                  y: sample.position.dy * safeScale,
                  pressure: sample.pressure,
                  tilt: sample.tilt,
                  azimuth: sample.azimuth,
                  speed: sample.speed,
                  tiltX: sample.tiltX,
                  tiltY: sample.tiltY,
                  timestamp: sample.timestamp,
                ),
            ];
      UnifiedBrushEngine.paintStroke(
        canvas,
        DrawingStroke(
          id: 'canvas_brush_${points.length}_${points.first.dx}_${points.first.dy}',
          brush: StudioBrushCategory.gPen,
          color: strokeColor,
          size: max(1.0, strokeWidth * safeScale),
          opacity: opacity,
          points: samples,
        ),
        engineConfig,
        paperColor: paperColor,
        layerOpacity: 1.0,
        zoom: safeScale,
      );
      return;
    }

    final studioBrush = KritaBrushCatalog.toStudioBrush(brushType);
    final effectiveColor = strokeColor.withValues(
      alpha: opacity.clamp(0.0, 1.0),
    );

    if (_isSingleDotStroke(points)) {
      KritaBrushEngine.paintDot(
        canvas,
        center: points.first * safeScale,
        brush: studioBrush,
        color: effectiveColor,
        size: max(1.0, strokeWidth * safeScale),
      );
      return;
    }

    final basePath = isSmoothed
        ? BrushPathSmoother.buildSmoothPath(
            points,
            simplificationTolerance:
                BrushPathSmoother.defaultToleranceForStroke(strokeWidth),
          )
        : BrushPathSmoother.buildLinearPath(points);
    final scaledPath = safeScale == 1.0
        ? basePath
        : basePath.transform(
            Matrix4.diagonal3Values(safeScale, safeScale, 1.0).storage,
          );

    KritaBrushEngine.paintPath(
      canvas,
      scaledPath,
      brush: studioBrush,
      color: effectiveColor,
      strokeWidth: max(0.8, strokeWidth * safeScale),
    );
  }

  static void _paintDrawing(
    Canvas canvas,
    CanvasNode node, {
    required Color paperColor,
  }) {
    final payload = node.payload as DrawingPayload;
    if (payload.points.isEmpty) return;
    if (payload.brushType == BrushType.eraser) return;

    final transform = canvas.getTransform();
    final scale = sqrt(
      transform[0] * transform[0] + transform[1] * transform[1],
    );
    final safeScale = scale.isFinite && scale > 0 ? scale : 1.0;

    void drawGeometry() {
      if (payload.hasGlow &&
          payload.glowBlur > 0 &&
          payload.points.length > 1) {
        final glowPath = Path()
          ..moveTo(
            payload.points.first.dx * safeScale,
            payload.points.first.dy * safeScale,
          );
        for (var i = 1; i < payload.points.length; i++) {
          glowPath.lineTo(
            payload.points[i].dx * safeScale,
            payload.points[i].dy * safeScale,
          );
        }
        canvas.drawPath(
          glowPath,
          Paint()
            ..color = (payload.glowColor ?? payload.strokeColor).withValues(
              alpha: (0.65 * payload.opacity).clamp(0.0, 1.0),
            )
            ..style = PaintingStyle.stroke
            ..strokeWidth = (payload.strokeWidth + 4.0) * safeScale
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..maskFilter = MaskFilter.blur(
              BlurStyle.normal,
              payload.glowBlur * safeScale,
            ),
        );
      }
      paintBrushStroke(
        canvas,
        points: payload.points,
        inputPoints: payload.inputPoints,
        engineConfig: BrushStudioConfig.fromStoredStroke(
          payload.engineConfigJson,
        ),
        brushType: payload.brushType,
        strokeColor: payload.strokeColor,
        strokeWidth: payload.strokeWidth,
        opacity: payload.opacity,
        isSmoothed: payload.isSmoothed,
        safeScale: safeScale,
        paperColor: paperColor,
      );
    }

    canvas.save();
    if (safeScale != 1.0) {
      canvas.scale(1.0 / safeScale, 1.0 / safeScale);
    }

    if (payload.cutouts.isNotEmpty) {
      // Paint with cutout masks subtracted, clamped to the visible clip rect
      // so high-zoom saveLayer calls never exceed GPU texture limits.
      final fullLayerRect = Rect.fromLTWH(
        0,
        0,
        node.width * safeScale,
        node.height * safeScale,
      ).inflate(max(12.0, payload.strokeWidth * 3.5 * safeScale));
      final clipBounds = canvas.getLocalClipBounds();
      final layerRect = clipBounds.isEmpty
          ? fullLayerRect
          : fullLayerRect.intersect(clipBounds.inflate(8.0));
      if (!layerRect.isEmpty) {
        canvas.saveLayer(layerRect, Paint());

        drawGeometry();

        final clearPaint = Paint()
          ..isAntiAlias = true
          ..blendMode = BlendMode.clear;
        for (final cut in payload.cutouts) {
          canvas.drawCircle(
            cut.position * safeScale,
            cut.radius * safeScale,
            clearPaint,
          );
        }

        canvas.restore();
      }
    } else {
      drawGeometry();
    }

    canvas.restore();
  }

  /// Builds the local-space outer contour path for any shape node so selection
  /// outlines follow the shape geometry instead of its bounding rectangle.
  static Path? buildShapeOutlinePath(CanvasNode node) =>
      CanvasNodeHitGeometry.shapeOutlinePath(node);

  static bool _paintDiagramShape(
    Canvas canvas,
    CanvasNode node,
    ShapePayload payload, {
    CanvasRenderTokens renderTokens = CanvasRenderTokens.dark,
    Color? backdropColor,
  }) {
    final path = CanvasNodeHitGeometry.customDiagramShapePath(node, payload);
    if (path == null) {
      return false;
    }
    if (payload.hasShadow && payload.shadowBlur > 0) {
      canvas.drawPath(
        path.shift(Offset(payload.shadowOffsetX, payload.shadowOffsetY)),
        Paint()
          ..color = payload.shadowColor
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, payload.shadowBlur),
      );
    }

    final fill = payload.fill.withValues(
      alpha: (payload.fill.a * payload.fillOpacity).clamp(0.0, 1.0),
    );
    if (fill.a > 0) {
      final fillPaint = Paint()..color = fill;
      if (payload.fillType == FillType.linearGradient &&
          payload.fillGradientEnd != null) {
        fillPaint.shader = LinearGradient(
          colors: [fill, payload.fillGradientEnd!],
        ).createShader(Offset.zero & Size(node.width, node.height));
      }
      canvas.drawPath(path, fillPaint);
    }
    if (payload.patternFill) {
      _paintPatternFill(
        canvas,
        path,
        Offset.zero & Size(node.width, node.height),
        payload.fill.a > 0 ? payload.fill : payload.stroke,
        payload.fillOpacity,
      );
    }

    if (payload.strokeWidth > 0 && payload.stroke.a > 0) {
      final strokePaint = Paint()
        ..color = payload.stroke
        ..style = PaintingStyle.stroke
        ..strokeWidth = payload.strokeWidth
        ..strokeJoin = StrokeJoin.round;
      _paintStyledPath(
        canvas,
        path,
        strokePaint,
        payload.strokeStyle,
        seed: node.id.hashCode,
      );
    }

    _paintShapeLabel(
      canvas,
      node,
      payload,
      renderTokens: renderTokens,
      backdropColor: backdropColor,
    );
    return true;
  }

  static Color _shapeLabelInkFor(
    ShapePayload payload,
    CanvasRenderTokens renderTokens, {
    Color? backdropColor,
  }) {
    final baseBackdrop = backdropColor ?? renderTokens.canvas;
    final fillAlpha = (payload.fill.a * payload.fillOpacity).clamp(0.0, 1.0);
    final effectiveBackdrop = fillAlpha >= 0.99
        ? payload.fill
        : (fillAlpha > 0.0
              ? Color.alphaBlend(
                  payload.fill.withValues(alpha: fillAlpha),
                  baseBackdrop,
                )
              : baseBackdrop);
    return ensureWcagTextContrast(
      payload.labelColor,
      effectiveBackdrop,
      darkFallback: const Color(0xFF0F172A),
      lightFallback: const Color(0xFFF8FAFC),
    );
  }

  static void _paintShapeLabel(
    Canvas canvas,
    CanvasNode node,
    ShapePayload payload, {
    CanvasRenderTokens renderTokens = CanvasRenderTokens.dark,
    Color? backdropColor,
  }) {
    if (payload.label.isEmpty) return;
    final maxW = max(0.0, node.width - 16.0);
    final textPainter = TextPainter(
      text: TextSpan(
        text: payload.label,
        style:
            _resolveTextStyle(
              fontFamily: payload.labelFontFamily,
              fontSize: payload.labelFontSize,
              fontWeight: _fontWeightFromInt(payload.labelFontWeight),
              fontStyle: FontStyle.normal,
              color: _shapeLabelInkFor(
                payload,
                renderTokens,
                backdropColor: backdropColor,
              ),
            ).copyWith(
              height: payload.labelLineHeight,
              letterSpacing: payload.labelLetterSpacing,
            ),
      ),
      textAlign: payload.labelTextAlign,
      textDirection: TextDirection.ltr,
    )..layout(minWidth: maxW, maxWidth: maxW);
    textPainter.paint(
      canvas,
      Offset(
        8.0,
        ((node.height - textPainter.height) / 2).clamp(0.0, node.height),
      ),
    );
  }

  static void _paintRectangle(
    Canvas canvas,
    CanvasNode node, {
    CanvasRenderTokens renderTokens = CanvasRenderTokens.dark,
    Color? backdropColor,
    CanvasImageCache? imageCache,
  }) {
    final payload = node.payload as ShapePayload;
    if (_paintDiagramShape(
      canvas,
      node,
      payload,
      renderTokens: renderTokens,
      backdropColor: backdropColor,
    )) {
      return;
    }
    final rect = Rect.fromLTWH(0, 0, node.width, node.height);
    final rrect = CanvasNodeHitGeometry.shapeRectangleRRect(node, payload);

    // Drop Shadow (with optional spread)
    if (payload.hasShadow &&
        (payload.shadowBlur > 0 || payload.shadowSpread != 0)) {
      final shadowPaint = Paint()..color = payload.shadowColor;
      if (payload.shadowBlur > 0) {
        shadowPaint.maskFilter = MaskFilter.blur(
          BlurStyle.normal,
          payload.shadowBlur,
        );
      }
      final spreadRRect = payload.shadowSpread != 0
          ? rrect.inflate(payload.shadowSpread)
          : rrect;
      canvas.drawRRect(
        spreadRRect.shift(Offset(payload.shadowOffsetX, payload.shadowOffsetY)),
        shadowPaint,
      );
    }

    // Fill (Solid, Linear/Radial/Angular Gradient, or Image Fill)
    final effectiveFillColor = payload.fill.withValues(
      alpha: (payload.fill.a * payload.fillOpacity).clamp(0.0, 1.0),
    );
    final endColor = (payload.fillGradientEnd ?? payload.fill).withValues(
      alpha: ((payload.fillGradientEnd ?? payload.fill).a * payload.fillOpacity)
          .clamp(0.0, 1.0),
    );
    final gradientColors = payload.fillGradientMidColor != null
        ? [
            effectiveFillColor,
            payload.fillGradientMidColor!.withValues(
              alpha: (payload.fillGradientMidColor!.a * payload.fillOpacity)
                  .clamp(0.0, 1.0),
            ),
            endColor,
          ]
        : [effectiveFillColor, endColor];
    final (gradBegin, gradEnd) = _gradientAlignments(payload.fillGradientAngle);
    final fillPaint = Paint()..style = PaintingStyle.fill;

    if (payload.fillType == FillType.linearGradient &&
        payload.fillGradientEnd != null) {
      fillPaint.shader = LinearGradient(
        begin: gradBegin,
        end: gradEnd,
        colors: gradientColors,
      ).createShader(rect);
    } else if (payload.fillType == FillType.radialGradient &&
        payload.fillGradientEnd != null) {
      fillPaint.shader = RadialGradient(
        center: Alignment.center,
        radius: 0.8,
        colors: gradientColors,
      ).createShader(rect);
    } else if (payload.fillType == FillType.angularGradient &&
        payload.fillGradientEnd != null) {
      fillPaint.shader = SweepGradient(
        colors: [...gradientColors, effectiveFillColor],
      ).createShader(rect);
    } else {
      fillPaint.color = effectiveFillColor;
    }
    canvas.drawRRect(rrect, fillPaint);
    final rectPath = Path()..addRRect(rrect);
    if (payload.fillType == FillType.image && imageCache != null) {
      _paintImageFillInPath(
        canvas,
        rectPath,
        rect,
        cache: imageCache,
        localPath: payload.fillImageLocalPath,
        url: payload.fillImageUrl,
        storagePath: payload.fillImageStoragePath,
        fit: payload.fillImageFit,
        opacity: payload.fillImageOpacity,
      );
    }
    if (payload.patternFill) {
      _paintPatternFill(
        canvas,
        rectPath,
        rect,
        payload.fill.a > 0 ? payload.fill : payload.stroke,
        payload.fillOpacity,
      );
    }

    // Stroke (with align, cap, join, custom dash)
    _paintShapeStrokeWithOptions(
      canvas,
      rectPath,
      rect,
      payload,
      seed: node.id.hashCode,
    );

    // Embedded Text Label (if present)
    _paintShapeLabel(
      canvas,
      node,
      payload,
      renderTokens: renderTokens,
      backdropColor: backdropColor,
    );
  }

  static void _paintEllipse(
    Canvas canvas,
    CanvasNode node, {
    CanvasRenderTokens renderTokens = CanvasRenderTokens.dark,
    Color? backdropColor,
    CanvasImageCache? imageCache,
  }) {
    final payload = node.payload as ShapePayload;
    if (_paintDiagramShape(
      canvas,
      node,
      payload,
      renderTokens: renderTokens,
      backdropColor: backdropColor,
    )) {
      return;
    }
    final rect = Rect.fromLTWH(0, 0, node.width, node.height);
    final path = CanvasNodeHitGeometry.shapeEllipsePath(node, payload);

    if (payload.hasShadow && payload.shadowBlur > 0) {
      final shadowPaint = Paint()
        ..color = payload.shadowColor
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, payload.shadowBlur);
      canvas.drawPath(
        path.shift(Offset(payload.shadowOffsetX, payload.shadowOffsetY)),
        shadowPaint,
      );
    }

    final fillStart = payload.fill.withValues(
      alpha: (payload.fill.a * payload.fillOpacity).clamp(0.0, 1.0),
    );
    final fillEnd = (payload.fillGradientEnd ?? payload.fill).withValues(
      alpha: ((payload.fillGradientEnd ?? payload.fill).a * payload.fillOpacity)
          .clamp(0.0, 1.0),
    );
    final (gradBegin, gradEnd) = _gradientAlignments(payload.fillGradientAngle);
    final colors = payload.fillGradientMidColor != null
        ? [
            fillStart,
            payload.fillGradientMidColor!.withValues(
              alpha: (payload.fillGradientMidColor!.a * payload.fillOpacity)
                  .clamp(0.0, 1.0),
            ),
            fillEnd,
          ]
        : [fillStart, fillEnd];
    final fillPaint = Paint()..style = PaintingStyle.fill;
    switch (payload.fillType) {
      case FillType.linearGradient:
        fillPaint.shader = LinearGradient(
          begin: gradBegin,
          end: gradEnd,
          colors: colors,
        ).createShader(rect);
        break;
      case FillType.radialGradient:
        fillPaint.shader = RadialGradient(colors: colors).createShader(rect);
        break;
      case FillType.angularGradient:
        fillPaint.shader = SweepGradient(
          colors: [...colors, fillStart],
        ).createShader(rect);
        break;
      case FillType.solid:
      case FillType.image:
        fillPaint.color = fillStart;
        break;
    }
    canvas.drawPath(path, fillPaint);
    if (payload.fillType == FillType.image && imageCache != null) {
      _paintImageFillInPath(
        canvas,
        path,
        rect,
        cache: imageCache,
        localPath: payload.fillImageLocalPath,
        url: payload.fillImageUrl,
        storagePath: payload.fillImageStoragePath,
        fit: payload.fillImageFit,
        opacity: payload.fillImageOpacity,
      );
    }
    if (payload.patternFill) {
      _paintPatternFill(
        canvas,
        path,
        Offset.zero & Size(node.width, node.height),
        payload.fill.a > 0 ? payload.fill : payload.stroke,
        payload.fillOpacity,
      );
    }

    _paintShapeStrokeWithOptions(
      canvas,
      path,
      rect,
      payload,
      seed: node.id.hashCode,
    );

    _paintShapeLabel(
      canvas,
      node,
      payload,
      renderTokens: renderTokens,
      backdropColor: backdropColor,
    );
  }

  static void _paintLine(
    Canvas canvas,
    CanvasNode node, {
    CanvasRenderTokens renderTokens = CanvasRenderTokens.dark,
    Color? backdropColor,
  }) {
    _renderLineOrArrow(
      canvas,
      node,
      isArrowDefault: false,
      renderTokens: renderTokens,
      backdropColor: backdropColor,
    );
  }

  static void _paintArrow(
    Canvas canvas,
    CanvasNode node, {
    CanvasRenderTokens renderTokens = CanvasRenderTokens.dark,
    Color? backdropColor,
  }) {
    _renderLineOrArrow(
      canvas,
      node,
      isArrowDefault: true,
      renderTokens: renderTokens,
      backdropColor: backdropColor,
    );
  }

  static void _renderLineOrArrow(
    Canvas canvas,
    CanvasNode node, {
    required bool isArrowDefault,
    CanvasRenderTokens renderTokens = CanvasRenderTokens.dark,
    Color? backdropColor,
  }) {
    final payload = node.payload is ShapePayload
        ? node.payload as ShapePayload
        : ShapePayload();
    final strokePaint = Paint()
      ..color = payload.stroke
      ..style = PaintingStyle.stroke
      ..strokeWidth = max(1.0, payload.strokeWidth)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final pStart = Offset(
      payload.startXRatio * node.width,
      payload.startYRatio * node.height,
    );
    final pEnd = Offset(
      payload.endXRatio * node.width,
      payload.endYRatio * node.height,
    );

    final path = CanvasNodeHitGeometry.pathForNode(node) ?? Path();

    final startM = payload.startMarker;
    final endM = payload.endMarker != LineMarker.none
        ? payload.endMarker
        : (isArrowDefault ? LineMarker.arrow : LineMarker.none);
    final markerInset = ArrowheadPainter.shaftInsetForStrokeWidth(
      strokePaint.strokeWidth,
    );
    final startHasDirectionalMarker =
        startM == LineMarker.arrow ||
        startM == LineMarker.diamond ||
        startM == LineMarker.square;
    final endHasDirectionalMarker =
        endM == LineMarker.arrow ||
        endM == LineMarker.diamond ||
        endM == LineMarker.square;
    final shaftPath = ArrowheadPainter.trimShaft(
      path,
      startInset: startHasDirectionalMarker ? markerInset : 0,
      endInset: endHasDirectionalMarker ? markerInset : 0,
    );

    if (payload.strokeWidth > 0 &&
        payload.hasShadow &&
        payload.shadowBlur > 0) {
      final shadowPaint = Paint()
        ..color = payload.shadowColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokePaint.strokeWidth
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, payload.shadowBlur);
      canvas.save();
      canvas.translate(payload.shadowOffsetX, payload.shadowOffsetY);
      canvas.drawPath(shaftPath, shadowPaint);
      canvas.restore();
    }

    if (payload.strokeWidth <= 0) {
      // The label remains visible when the line stroke is disabled.
    } else if (payload.strokeStyle == StrokeStyle.solid &&
        (isArrowDefault ||
            endM == LineMarker.arrow ||
            startM == LineMarker.arrow)) {
      ArrowheadPainter.paintPencilStroke(
        canvas,
        shaftPath,
        color: payload.stroke,
        strokeWidth: strokePaint.strokeWidth,
        seed: node.id.hashCode,
      );
    } else {
      _paintStyledPath(
        canvas,
        shaftPath,
        strokePaint,
        payload.strokeStyle,
        seed: node.id.hashCode,
      );
    }

    void drawMarker(Offset tip, double angle, LineMarker marker) {
      EdgePainter.paintLineMarker(
        canvas,
        tip,
        angle,
        marker,
        payload.stroke,
        payload.strokeWidth,
      );
    }

    // Calculate true tangent angles at endpoints according to line routing
    double startAngle;
    double endAngle;

    if (payload.lineRouting == LineRouting.curved) {
      final control = CanvasNodeHitGeometry.lineCurveControlPoint(
        pStart,
        pEnd,
        payload.curveDepth,
        curveTangentOffset: payload.curveTangentOffset,
      );
      final cx = control.dx;
      final cy = control.dy;

      // Start tangent is from control point to start point: atan2(pStart.dy - cy, pStart.dx - cx)
      startAngle = atan2(pStart.dy - cy, pStart.dx - cx);
      // End tangent is from control point to end point: atan2(pEnd.dy - cy, pEnd.dx - cx)
      endAngle = atan2(pEnd.dy - cy, pEnd.dx - cx);
    } else if (payload.lineRouting == LineRouting.orthogonal) {
      final route = CanvasNodeHitGeometry.orthogonalRoutePoints(node);
      if (route.length >= 2) {
        startAngle = atan2(
          route.first.dy - route[1].dy,
          route.first.dx - route[1].dx,
        );
        endAngle = atan2(
          route.last.dy - route[route.length - 2].dy,
          route.last.dx - route[route.length - 2].dx,
        );
      } else {
        startAngle = 0;
        endAngle = 0;
      }
    } else {
      final lineAngle = atan2(pEnd.dy - pStart.dy, pEnd.dx - pStart.dx);
      startAngle = lineAngle + pi;
      endAngle = lineAngle;
    }

    drawMarker(pStart, startAngle, startM);
    drawMarker(pEnd, endAngle, endM);

    if (payload.label.isNotEmpty) {
      _paintLineLabel(
        canvas,
        path,
        payload,
        renderTokens: renderTokens,
        backdropColor: backdropColor,
      );
    }
  }

  static void _paintLineLabel(
    Canvas canvas,
    Path path,
    ShapePayload payload, {
    CanvasRenderTokens renderTokens = CanvasRenderTokens.dark,
    Color? backdropColor,
  }) {
    final anchor = TextOnPathLayout.horizontalAnchor(
      path: path,
      position: payload.labelPosition,
      normalOffset: payload.labelOffset,
    );
    if (anchor == null) return;
    final effectiveColor = ensureWcagTextContrast(
      payload.labelColor,
      backdropColor ?? renderTokens.canvas,
      darkFallback: const Color(0xFF0F172A),
      lightFallback: const Color(0xFFF8FAFC),
    );
    final style = TextStyle(
      color: effectiveColor,
      fontSize: payload.labelFontSize,
      fontWeight: FontWeight.w600,
    );
    final painter = TextPainter(
      text: TextSpan(text: payload.label.replaceAll('\n', ' '), style: style),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    final textTopLeft = anchor - Offset(painter.width / 2, painter.height / 2);
    final pillRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        textTopLeft.dx - 6,
        textTopLeft.dy - 2,
        painter.width + 12,
        painter.height + 4,
      ),
      const Radius.circular(4),
    );
    canvas.drawRRect(
      pillRect,
      Paint()..color = renderTokens.canvas.withValues(alpha: 0.92),
    );
    painter.paint(canvas, textTopLeft);
  }

  static void _paintStickyNote(Canvas canvas, CanvasNode node) {
    final payload = node.payload as StickyNotePayload;
    final rect = Rect.fromLTWH(0, 0, node.width, node.height);
    final rrect = RRect.fromRectAndRadius(
      rect,
      Radius.circular(payload.cornerRadius),
    );

    if (payload.hasShadow) {
      final shadowPaint = Paint()
        ..color = Colors.black.withValues(alpha: 0.25)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.0);
      canvas.drawRRect(rrect.shift(const Offset(2, 4)), shadowPaint);
    }

    final bgPaint = Paint()
      ..color = payload.backgroundColor
      ..style = PaintingStyle.fill;
    canvas.drawRRect(rrect, bgPaint);

    if (payload.borderWidth > 0) {
      canvas.drawRRect(
        rrect,
        Paint()
          ..color =
              payload.borderColor ?? payload.textColor.withValues(alpha: 0.6)
          ..style = PaintingStyle.stroke
          ..strokeWidth = payload.borderWidth,
      );
    } else if (payload.backgroundColor.a < 0.9) {
      canvas.drawRRect(
        rrect,
        Paint()
          ..color = payload.textColor.withValues(alpha: 0.85)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    }

    final textClipRect = Rect.fromLTWH(
      0,
      0,
      node.width,
      max(0.0, node.height - 2.0),
    );
    canvas.save();
    canvas.clipRect(textClipRect);
    if (payload.blocks != null && payload.blocks!.isNotEmpty) {
      double y = 8.0;
      final maxWidth = max(10.0, node.width - 16.0);
      for (final block in payload.blocks!) {
        y += _richTextSpacing(block.spacingBefore);
        final blockIndent = block.indent.clamp(0, 12).toDouble() * 16.0;
        final blockWidth = max(10.0, maxWidth - blockIndent);
        final blockFontSize = _blockFontSize(block.type, payload.fontSize);
        final List<InlineSpan> inlineSpans = [];
        for (final span in block.spans) {
          final spanDecorations = <TextDecoration>[];
          if (span.underline) spanDecorations.add(TextDecoration.underline);
          if (span.strikethrough) {
            spanDecorations.add(TextDecoration.lineThrough);
          }

          final spanFontFamily = span.fontFamily?.trim();
          final spanFontSize =
              span.fontSize != null &&
                  span.fontSize!.isFinite &&
                  span.fontSize! > 0
              ? span.fontSize!
              : blockFontSize;
          inlineSpans.add(
            TextSpan(
              text: span.text,
              style: _resolveTextStyle(
                fontFamily: spanFontFamily == null || spanFontFamily.isEmpty
                    ? (block.type == RichTextBlockType.code
                          ? 'Fira Code'
                          : payload.fontFamily)
                    : spanFontFamily,
                fontSize: spanFontSize,
                fontWeight:
                    span.fontWeight ??
                    (span.bold ? FontWeight.bold : FontWeight.normal),
                fontStyle: span.italic ? FontStyle.italic : FontStyle.normal,
                color: span.color ?? payload.textColor,
                decoration: spanDecorations.isEmpty
                    ? null
                    : TextDecoration.combine(spanDecorations),
                backgroundColor: span.highlight,
                fontAxes: span.fontAxes,
              ),
            ),
          );
        }

        final remainingH = max(0.0, node.height - 8.0 - y);
        if (remainingH <= 0.0) break;
        final estLineH = max(10.0, blockFontSize * 1.25);
        final maxLinesForBlock = max(
          1,
          (remainingH / estLineH).floor(),
        ).clamp(1, 15);
        final tp = TextPainter(
          text: TextSpan(children: inlineSpans),
          textAlign: block.alignment ?? payload.textAlign,
          textDirection: TextDirection.ltr,
          maxLines: maxLinesForBlock,
          ellipsis: '...',
        );
        tp.layout(minWidth: blockWidth, maxWidth: blockWidth);
        tp.paint(canvas, Offset(8.0 + blockIndent, y));
        final defaultSpacing = block.type == RichTextBlockType.heading
            ? 8.0
            : 4.0;
        y +=
            tp.height +
            max(defaultSpacing, _richTextSpacing(block.spacingAfter));
        if (y >= node.height - 8.0) break;
      }
    } else {
      final textSpan = TextSpan(
        text: payload.text,
        style: _resolveTextStyle(
          fontFamily: payload.fontFamily,
          fontSize: payload.fontSize,
          fontWeight: FontWeight.w500,
          fontStyle: FontStyle.normal,
          color: payload.textColor,
        ),
      );
      final textW = max(10.0, node.width - 16.0);
      final availH = max(0.0, node.height - 16.0);
      final estLineH = max(10.0, payload.fontSize * 1.25);
      final maxLines = max(1, (availH / estLineH).floor()).clamp(1, 15);
      final textPainter = TextPainter(
        text: textSpan,
        textAlign: payload.textAlign,
        textDirection: TextDirection.ltr,
        maxLines: maxLines,
        ellipsis: '...',
      );
      textPainter.layout(minWidth: textW, maxWidth: textW);
      textPainter.paint(canvas, const Offset(8, 8));
    }
    canvas.restore();

    SkeuomorphicCardPainter.paintStickyPaperFinish3D(
      canvas,
      rect,
      payload.backgroundColor,
    );
  }

  static void _paintStickyStack(Canvas canvas, CanvasNode node) {
    final payload = node.payload as StickyStackPayload;
    final rect = Rect.fromLTWH(0, 0, node.width, node.height);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        rect.shift(const Offset(3, 5)),
        const Radius.circular(8),
      ),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.22)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    final hasItems = payload.items.isNotEmpty;
    final cardCount = hasItems ? min(3, payload.items.length) : 3;
    for (var card = cardCount - 1; card >= 0; card--) {
      final inset = card * 3.5;
      final shiftY = card * 2.5;
      final cardRect = Rect.fromLTWH(
        inset,
        inset + shiftY,
        max(8.0, node.width - inset * 2),
        max(8.0, node.height - inset * 2),
      );
      final baseColor = hasItems
          ? payload.items[card].backgroundColor
          : Color.lerp(payload.color, const Color(0xFF0F172A), card * 0.07) ??
                payload.color;
      SkeuomorphicCardPainter.paintMachinedChassis(
        canvas,
        cardRect,
        radius: 6.0,
        baseColor: baseColor,
        isDark: baseColor.computeLuminance() < 0.45,
        rimTint: const Color(0xFF1E293B).withValues(alpha: 0.22),
      );
      if (card == 0) {
        SkeuomorphicCardPainter.paintStickyPaperFinish3D(
          canvas,
          cardRect,
          baseColor,
        );
      }
    }

    final nextItem = payload.nextItem;
    final label = hasItems
        ? (nextItem == null || nextItem.text.trim().isEmpty
              ? 'Drag to create a note'
              : nextItem.text)
        : (payload.label.trim().isEmpty ? 'Sticky Stack' : payload.label);
    final textPainter = TextPainter(
      text: TextSpan(
        text: label,
        style: TextStyle(
          color: nextItem?.textColor ?? const Color(0xFF1E293B),
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 2,
      ellipsis: '…',
    )..layout(maxWidth: max(12, node.width - 24));
    textPainter.paint(
      canvas,
      Offset(12, max(10, (node.height - textPainter.height) / 2)),
    );

    final countText = hasItems
        ? '${payload.items.length}'
        : (payload.spawnCount > 0 ? '+${payload.spawnCount}' : '+');
    final countPainter = TextPainter(
      text: TextSpan(
        text: countText,
        style: const TextStyle(
          color: Color(0xFF1E293B),
          fontSize: 12,
          fontWeight: FontWeight.bold,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final badgeRect = Rect.fromLTWH(
      node.width - countPainter.width - 18,
      8,
      countPainter.width + 10,
      20,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(badgeRect, const Radius.circular(10)),
      Paint()..color = const Color(0xFFFFFFFF).withValues(alpha: 0.78),
    );
    countPainter.paint(canvas, Offset(badgeRect.left + 5, badgeRect.top + 3));
  }

  static TextStyle _resolveTextStyle({
    required String fontFamily,
    required double fontSize,
    required FontWeight fontWeight,
    required FontStyle fontStyle,
    required Color color,
    double? height,
    double? letterSpacing,
    TextDecoration? decoration,
    Color? backgroundColor,
    Paint? foreground,
    List<Shadow>? shadows,
    Map<String, double>? fontAxes,
    String? localeTag,
  }) {
    final fontVariations = fontAxes == null || fontAxes.isEmpty
        ? null
        : fontAxes.entries
              .map((entry) => ui.FontVariation(entry.key, entry.value))
              .toList(growable: false);
    TextStyle fallbackStyle = TextStyle(
      fontFamily: fontFamily.isEmpty ? 'Inter' : fontFamily,
      fontSize: fontSize,
      fontWeight: fontWeight,
      fontStyle: fontStyle,
      color: foreground == null ? color : null,
      foreground: foreground,
      height: height,
      letterSpacing: letterSpacing,
      decoration: decoration,
      backgroundColor: backgroundColor,
      shadows: shadows,
      fontVariations: fontVariations,
      locale: _localeFromTag(localeTag),
    );

    final normalizedFamily = fontFamily.toLowerCase().trim();
    final resolvedFamily = switch (normalizedFamily) {
      'roboto' => 'Roboto',
      'poppins' => 'Poppins',
      'fira code' || 'firacode' => 'Fira Code',
      'caveat' => 'Caveat',
      'playfair display' || 'playfair' => 'Playfair Display',
      'arial' => 'Arial',
      'monospace' => 'monospace',
      'sans-serif' => 'sans-serif',
      'system' => 'system',
      'inter' || '' => AppTypography.primaryFamily,
      _ => AppTypography.primaryFamily,
    };
    return fallbackStyle.copyWith(
      fontFamily: resolvedFamily,
      fontFamilyFallback:
          normalizedFamily == 'fira code' ||
              normalizedFamily == 'firacode' ||
              normalizedFamily == 'monospace'
          ? AppTypography.monoFallback
          : AppTypography.primaryFallback,
    );
  }

  static Locale? _localeFromTag(String? tag) {
    final value = tag?.trim();
    if (value == null || value.isEmpty) return null;
    final parts = value.split(RegExp(r'[-_]'));
    if (parts.first.isEmpty) return null;
    return Locale.fromSubtags(
      languageCode: parts.first,
      countryCode: parts.length > 1 && parts[1].isNotEmpty ? parts[1] : null,
      scriptCode: parts.length > 2 && parts[2].isNotEmpty ? parts[2] : null,
    );
  }

  static String _transformText(String text, TextTransformCase transform) {
    switch (transform) {
      case TextTransformCase.uppercase:
        return text.toUpperCase();
      case TextTransformCase.lowercase:
        return text.toLowerCase();
      case TextTransformCase.capitalize:
        return text
            .split(' ')
            .map((word) {
              if (word.isEmpty) return word;
              return word[0].toUpperCase() + word.substring(1).toLowerCase();
            })
            .join(' ');
      case TextTransformCase.none:
        return text;
    }
  }

  static void _paintText(
    Canvas canvas,
    CanvasNode node, {
    CanvasNode? textPathNode,
    StackiStyle? stackiStyle,
    double textZoomScale = 1.0,
  }) {
    final rawPayload = node.payload as TextPayload;
    final resolvedStyle = stackiStyle ?? StackiStylePainter.styleOf(node);
    final effectiveScale = textZoomScale.isFinite && textZoomScale > 0
        ? textZoomScale
        : 1.0;
    final effectiveFontSize =
        (resolvedStyle.fontSizeCss ?? rawPayload.fontSize) * effectiveScale;
    final effectiveColor = resolvedStyle.textColor ?? rawPayload.color;
    final payload =
        (effectiveFontSize != rawPayload.fontSize ||
            effectiveColor != rawPayload.color)
        ? rawPayload.copyWith(
            fontSize: effectiveFontSize,
            color: effectiveColor,
          )
        : rawPayload;

    if (payload.textPathNodeId != null && textPathNode != null) {
      _paintTextOnPath(
        canvas,
        node,
        textPathNode,
        stackiStyle: resolvedStyle,
        textZoomScale: effectiveScale,
      );
      return;
    }

    final clipText = payload.wrapMode != TextWrapMode.wrap;
    if (clipText) {
      canvas.save();
      canvas.clipRect(Rect.fromLTWH(0, 0, node.width, node.height));
    }

    if (payload.isMarkdown ||
        payload.text.contains(
          RegExp(r'(\*\*[^*]+\*\*|\*[^*]+\*|~~[^~]+~~|<u>[^<]+<\/u>|`[^`]+`)'),
        )) {
      _paintMarkdownText(canvas, node, payload, stackiStyle: resolvedStyle);
      if (clipText) canvas.restore();
      return;
    }

    if (payload.isRichText) {
      _paintRichText(canvas, node, payload, textZoomScale: effectiveScale);
      if (clipText) canvas.restore();
      return;
    }

    final displayText = _transformText(payload.text, payload.textTransform);

    // Render background badge if specified
    if (payload.backgroundColor != null) {
      final bgPaint = Paint()..color = payload.backgroundColor!;
      final bgRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(0, 0, node.width, node.height),
        Radius.circular(payload.backgroundRadius),
      );
      canvas.drawRRect(bgRect, bgPaint);
    }

    final List<Shadow> shadows = [];
    final shadowBlurRadius = payload.shadowBlurRadius.isFinite
        ? payload.shadowBlurRadius.clamp(0.0, 1000.0).toDouble()
        : 0.0;
    if (payload.shadowColor != null && shadowBlurRadius > 0) {
      shadows.add(
        Shadow(
          color: payload.shadowColor!,
          offset: payload.shadowOffset,
          blurRadius: shadowBlurRadius,
        ),
      );
    }
    // Stacki store text-shadow (painted under the native payload
    // shadow so the store twin is never inert).
    shadows.addAll(
      StackiStylePainter.parseTextShadows(resolvedStyle.textShadowCss),
    );

    final decorations = <TextDecoration>[];
    if (payload.underline) decorations.add(TextDecoration.underline);
    if (payload.strikethrough) decorations.add(TextDecoration.lineThrough);
    final decoration = decorations.isEmpty
        ? null
        : TextDecoration.combine(decorations);

    // Stroke / Outline pass (paint first under fill if enabled)
    final double padding = payload.backgroundColor != null
        ? payload.backgroundPadding
        : 0.0;
    final double availableWidth = max(10.0, node.width - (padding * 2));
    final double maxWidthConstraint = payload.sizeMode == TextSizeMode.autoWidth
        ? double.infinity
        : availableWidth;

    if (payload.strokeColor != null && payload.strokeWidth > 0) {
      final strokePaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = payload.strokeWidth * 2
        ..color = payload.strokeColor!
        ..strokeJoin = StrokeJoin.round;

      final strokeStyle = _resolveTextStyle(
        fontFamily: payload.fontFamily,
        fontSize: payload.fontSize,
        fontWeight: payload.fontWeight,
        fontStyle: payload.fontStyle,
        color: payload.strokeColor!,
        foreground: strokePaint,
        height: payload.lineHeight,
        letterSpacing: payload.letterSpacing,
        decoration: decoration,
        fontAxes: payload.fontAxes,
        localeTag: payload.localeTag,
      );

      final strokePainter = TextPainter(
        text: TextSpan(text: displayText, style: strokeStyle),
        textAlign: payload.textAlign,
        textDirection: TextDirection.ltr,
        maxLines: payload.wrapMode == TextWrapMode.ellipsis ? 1 : null,
        ellipsis: payload.wrapMode == TextWrapMode.ellipsis ? '\u2026' : null,
      );
      strokePainter.layout(
        minWidth: payload.sizeMode == TextSizeMode.autoWidth
            ? 0.0
            : availableWidth,
        maxWidth: maxWidthConstraint,
      );

      double strokeOffsetX = padding;
      if (payload.sizeMode == TextSizeMode.autoWidth) {
        if (payload.textAlign == TextAlign.center) {
          strokeOffsetX =
              padding +
              max(0.0, (node.width - (padding * 2) - strokePainter.width) / 2);
        } else if (payload.textAlign == TextAlign.right) {
          strokeOffsetX =
              padding +
              max(0.0, node.width - (padding * 2) - strokePainter.width);
        }
      }

      double offsetY = padding;
      if (payload.verticalAlign == TextVerticalAlign.middle) {
        offsetY = max(padding, (node.height - strokePainter.height) / 2);
      } else if (payload.verticalAlign == TextVerticalAlign.bottom) {
        offsetY = max(padding, node.height - strokePainter.height - padding);
      }
      strokePainter.paint(canvas, Offset(strokeOffsetX, offsetY));
    }

    Paint? gradientForeground;
    if (payload.gradientEndColor != null) {
      final (gradBegin, gradEnd) = _gradientAlignments(payload.gradientAngle);
      gradientForeground = Paint()
        ..shader = LinearGradient(
          begin: gradBegin,
          end: gradEnd,
          colors: [payload.color, payload.gradientEndColor!],
        ).createShader(Rect.fromLTWH(0, 0, node.width, node.height));
    }

    final fillStyle = _resolveTextStyle(
      fontFamily: payload.fontFamily,
      fontSize: payload.fontSize,
      fontWeight: payload.fontWeight,
      fontStyle: payload.fontStyle,
      color: payload.color,
      foreground: gradientForeground,
      height: payload.lineHeight,
      letterSpacing: payload.letterSpacing,
      decoration: decoration,
      shadows: shadows.isEmpty ? null : shadows,
      fontAxes: payload.fontAxes,
      localeTag: payload.localeTag,
    );

    final textPainter = TextPainter(
      text: TextSpan(text: displayText, style: fillStyle),
      textAlign: payload.textAlign,
      textDirection: TextDirection.ltr,
      maxLines: payload.wrapMode == TextWrapMode.ellipsis ? 1 : null,
      ellipsis: payload.wrapMode == TextWrapMode.ellipsis ? '\u2026' : null,
    );
    textPainter.layout(
      minWidth: payload.sizeMode == TextSizeMode.autoWidth
          ? 0.0
          : availableWidth,
      maxWidth: maxWidthConstraint,
    );

    double offsetX = padding;
    if (payload.sizeMode == TextSizeMode.autoWidth) {
      if (payload.textAlign == TextAlign.center) {
        offsetX =
            padding +
            max(0.0, (node.width - (padding * 2) - textPainter.width) / 2);
      } else if (payload.textAlign == TextAlign.right) {
        offsetX =
            padding + max(0.0, node.width - (padding * 2) - textPainter.width);
      }
    }

    double offsetY = padding;
    if (payload.verticalAlign == TextVerticalAlign.middle) {
      offsetY = max(padding, (node.height - textPainter.height) / 2);
    } else if (payload.verticalAlign == TextVerticalAlign.bottom) {
      offsetY = max(padding, node.height - textPainter.height - padding);
    }

    textPainter.paint(canvas, Offset(offsetX, offsetY));
    if (clipText) canvas.restore();
  }

  static void _paintTextOnPath(
    Canvas canvas,
    CanvasNode node,
    CanvasNode pathNode, {
    StackiStyle? stackiStyle,
    double textZoomScale = 1.0,
  }) {
    final placements = textPathGlyphPlacements(
      node,
      pathNode,
      stackiStyle: stackiStyle,
      textZoomScale: textZoomScale,
    );
    if (placements.isEmpty) return;

    canvas.save();
    canvas.translate(pathNode.x - node.x, pathNode.y - node.y);
    if (pathNode.rotation != 0.0) {
      canvas.translate(pathNode.width / 2, pathNode.height / 2);
      canvas.rotate(pathNode.rotation);
      canvas.translate(-pathNode.width / 2, -pathNode.height / 2);
    }
    for (final placement in placements) {
      final painter = TextPainter(
        text: TextSpan(text: placement.glyph, style: placement.style),
        textDirection: TextDirection.ltr,
      )..layout();
      canvas.save();
      canvas.translate(placement.position.dx, placement.position.dy);
      canvas.rotate(placement.angle);
      painter.paint(
        canvas,
        Offset(-placement.width / 2, -placement.height / 2),
      );
      canvas.restore();
    }
    canvas.restore();
  }

  /// Returns the glyph geometry used to paint text attached to a vector path.
  /// Hit testing uses the same placements so selection and dragging follow the
  /// visible glyphs instead of the text node's unrelated rectangular bounds.
  static List<TextPathGlyphPlacement> textPathGlyphPlacements(
    CanvasNode node,
    CanvasNode pathNode, {
    StackiStyle? stackiStyle,
    double textZoomScale = 1.0,
  }) {
    final rawPayload = node.payload;
    final pathPayload = pathNode.payload;
    if (rawPayload is! TextPayload || pathPayload is! VectorPathPayload) {
      return const [];
    }
    final resolvedStyle = stackiStyle ?? StackiStylePainter.styleOf(node);
    final effectiveScale = textZoomScale.isFinite && textZoomScale > 0
        ? textZoomScale
        : 1.0;
    final effectiveFontSize =
        (resolvedStyle.fontSizeCss ?? rawPayload.fontSize) * effectiveScale;
    final effectiveColor = resolvedStyle.textColor ?? rawPayload.color;
    final payload =
        (effectiveFontSize != rawPayload.fontSize ||
            effectiveColor != rawPayload.color)
        ? rawPayload.copyWith(
            fontSize: effectiveFontSize,
            color: effectiveColor,
          )
        : rawPayload;
    final style = _resolveTextStyle(
      fontFamily: payload.fontFamily,
      fontSize: payload.fontSize,
      fontWeight: payload.fontWeight,
      fontStyle: payload.fontStyle,
      color: payload.color,
      height: payload.lineHeight,
      letterSpacing: payload.letterSpacing,
      fontAxes: payload.fontAxes,
      localeTag: payload.localeTag,
      decoration: payload.underline
          ? TextDecoration.underline
          : (payload.strikethrough ? TextDecoration.lineThrough : null),
    );
    final richBlocks = payload.blocks;
    final hasRichBlocks = richBlocks != null && richBlocks.isNotEmpty;
    final glyphStyles = <TextStyle>[];
    final textBuffer = StringBuffer();
    if (hasRichBlocks) {
      for (var blockIndex = 0; blockIndex < richBlocks.length; blockIndex++) {
        final block = richBlocks[blockIndex];
        for (final span in block.spans) {
          final transformed = _transformText(span.text, payload.textTransform);
          textBuffer.write(transformed);
          final spanDecorations = <TextDecoration>[];
          if (span.underline || span.linkUrl != null || payload.underline) {
            spanDecorations.add(TextDecoration.underline);
          }
          if (span.strikethrough || payload.strikethrough) {
            spanDecorations.add(TextDecoration.lineThrough);
          }
          final spanFontFamily = span.fontFamily?.trim();
          final spanAxes = <String, double>{
            ...payload.fontAxes,
            ...span.fontAxes,
          };
          final spanFontSize =
              span.fontSize != null &&
                  span.fontSize!.isFinite &&
                  span.fontSize! > 0
              ? span.fontSize! * effectiveScale
              : _blockFontSize(block.type, payload.fontSize);
          final spanStyle = _resolveTextStyle(
            fontFamily: spanFontFamily == null || spanFontFamily.isEmpty
                ? (block.type == RichTextBlockType.code
                      ? 'Fira Code'
                      : payload.fontFamily)
                : spanFontFamily,
            fontSize: spanFontSize,
            fontWeight:
                span.fontWeight ??
                _blockFontWeight(block.type, span, payload.fontWeight),
            fontStyle: (span.italic || payload.fontStyle == FontStyle.italic)
                ? FontStyle.italic
                : FontStyle.normal,
            color: span.linkUrl != null
                ? const Color(0xFF38BDF8)
                : (span.color ?? payload.color),
            height: payload.lineHeight,
            letterSpacing: payload.letterSpacing,
            decoration: spanDecorations.isEmpty
                ? null
                : TextDecoration.combine(spanDecorations),
            backgroundColor: span.highlight,
            fontAxes: spanAxes,
            localeTag: payload.localeTag,
          );
          glyphStyles.addAll(
            List<TextStyle>.filled(transformed.runes.length, spanStyle),
          );
        }
        if (blockIndex < richBlocks.length - 1) {
          textBuffer.write('\n');
          glyphStyles.add(style);
        }
      }
    } else {
      textBuffer.write(_transformText(payload.text, payload.textTransform));
    }
    return TextOnPathLayout.layout(
      text: textBuffer.toString(),
      path: pathPayload.toPath(),
      style: style,
      glyphStyles: hasRichBlocks ? glyphStyles : null,
      alignment: payload.textPathAlignment,
      offset: payload.textPathOffset,
      normalOffset: payload.textPathNormalOffset,
      reversed: payload.textPathReversed,
    );
  }

  /// Returns a draggable pin and its path anchor in vector-path local space.
  static ({Offset pathPoint, Offset handlePoint})? textPathLabelHandleGeometry(
    CanvasNode textNode,
    CanvasNode pathNode,
  ) {
    if (textNode.payload is! TextPayload ||
        pathNode.payload is! VectorPathPayload) {
      return null;
    }
    final payload = textNode.payload as TextPayload;
    final placements = textPathGlyphPlacements(textNode, pathNode);
    if (placements.isEmpty) return null;

    ui.PathMetric? metric;
    for (final candidate
        in (pathNode.payload as VectorPathPayload).toPath().computeMetrics()) {
      if (metric == null || candidate.length > metric.length) {
        metric = candidate;
      }
    }
    if (metric == null || metric.length <= 0) return null;

    final totalWidth = placements.fold<double>(
      0.0,
      (sum, placement) => sum + placement.width,
    );
    final alignmentOffset = switch (payload.textPathAlignment) {
      TextPathAlignment.start => 0.0,
      TextPathAlignment.center => (metric.length - totalWidth) / 2,
      TextPathAlignment.end => metric.length - totalWidth,
    };
    final requestedOffset = payload.textPathOffset.isFinite
        ? payload.textPathOffset
        : 0.0;
    final cursor = (requestedOffset + alignmentOffset)
        .clamp(-totalWidth, metric.length)
        .toDouble();
    final firstPlacement = placements.first;
    final firstCenterDistance = payload.textPathReversed
        ? metric.length - cursor - firstPlacement.width / 2
        : cursor + firstPlacement.width / 2;
    final pinDistance =
        (firstCenterDistance +
                (payload.textPathReversed ? 1.0 : -1.0) *
                    (firstPlacement.width / 2 + 8.0))
            .clamp(0.0, metric.length)
            .toDouble();
    final tangent = metric.getTangentForOffset(pinDistance);
    if (tangent == null) return null;

    final normal = Offset(-sin(tangent.angle), cos(tangent.angle));
    return (
      pathPoint: tangent.position,
      handlePoint: tangent.position + normal * payload.textPathNormalOffset,
    );
  }

  /// Maps a vector-path local point into the linked text node's local space.
  static Offset textPathPointToNodeLocal(
    CanvasNode textNode,
    CanvasNode pathNode,
    Offset pathPoint,
  ) {
    final rotation = pathNode.rotation;
    var rotatedPoint = pathPoint;
    if (rotation.isFinite && rotation != 0.0) {
      final center = Offset(pathNode.width / 2, pathNode.height / 2);
      final delta = pathPoint - center;
      final cosine = cos(rotation);
      final sine = sin(rotation);
      rotatedPoint =
          center +
          Offset(
            delta.dx * cosine - delta.dy * sine,
            delta.dx * sine + delta.dy * cosine,
          );
    }
    return rotatedPoint +
        Offset(pathNode.x - textNode.x, pathNode.y - textNode.y);
  }

  static List<InlineSpan> _parseInlineMarkdown(
    String rawText,
    TextStyle baseStyle,
    TextPayload payload,
  ) {
    final List<InlineSpan> spans = [];
    final pattern = RegExp(
      r'(\*\*[^*]+\*\*|\*[^*]+\*|~~[^~]+~~|<u>[^<]+<\/u>|`[^`]+`)',
    );
    int lastEnd = 0;

    for (final match in pattern.allMatches(rawText)) {
      if (match.start > lastEnd) {
        spans.add(
          TextSpan(
            text: rawText.substring(lastEnd, match.start),
            style: baseStyle,
          ),
        );
      }
      final token = match.group(0)!;
      if (token.startsWith('**') && token.endsWith('**')) {
        spans.add(
          TextSpan(
            text: token.substring(2, token.length - 2),
            style: baseStyle.copyWith(fontWeight: FontWeight.bold),
          ),
        );
      } else if (token.startsWith('*') && token.endsWith('*')) {
        spans.add(
          TextSpan(
            text: token.substring(1, token.length - 1),
            style: baseStyle.copyWith(fontStyle: FontStyle.italic),
          ),
        );
      } else if (token.startsWith('~~') && token.endsWith('~~')) {
        spans.add(
          TextSpan(
            text: token.substring(2, token.length - 2),
            style: baseStyle.copyWith(decoration: TextDecoration.lineThrough),
          ),
        );
      } else if (token.startsWith('<u>') && token.endsWith('</u>')) {
        spans.add(
          TextSpan(
            text: token.substring(3, token.length - 4),
            style: baseStyle.copyWith(decoration: TextDecoration.underline),
          ),
        );
      } else if (token.startsWith('`') && token.endsWith('`')) {
        spans.add(
          TextSpan(
            text: token.substring(1, token.length - 1),
            style: _resolveTextStyle(
              fontFamily: 'Fira Code',
              fontSize: baseStyle.fontSize ?? payload.fontSize,
              fontWeight: FontWeight.w500,
              fontStyle: FontStyle.normal,
              color: const Color(0xFF38BDF8),
            ),
          ),
        );
      }
      lastEnd = match.end;
    }

    if (lastEnd < rawText.length) {
      spans.add(TextSpan(text: rawText.substring(lastEnd), style: baseStyle));
    }
    return spans;
  }

  static void _paintMarkdownText(
    Canvas canvas,
    CanvasNode node,
    TextPayload payload, {
    StackiStyle? stackiStyle,
  }) {
    final stackiShadows = StackiStylePainter.parseTextShadows(
      (stackiStyle ?? StackiStylePainter.styleOf(node)).textShadowCss,
    );
    final double padding = payload.backgroundColor != null
        ? payload.backgroundPadding
        : 0.0;
    final double availableWidth = max(10.0, node.width - (padding * 2));
    final double maxWidth = payload.sizeMode == TextSizeMode.autoWidth
        ? double.infinity
        : availableWidth;

    if (payload.backgroundColor != null) {
      final bgPaint = Paint()..color = payload.backgroundColor!;
      final bgRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(0, 0, node.width, node.height),
        Radius.circular(payload.backgroundRadius),
      );
      canvas.drawRRect(bgRect, bgPaint);
    }

    final lines = payload.text.split('\n');
    double y = padding;

    for (final line in lines) {
      if (line.isEmpty) {
        y += payload.fontSize * 0.8;
        continue;
      }

      TextStyle style;
      String text = line;
      double lineSpacing = 4.0;

      if (line.startsWith('# ')) {
        text = line.substring(2);
        style = _resolveTextStyle(
          fontFamily: payload.fontFamily,
          fontSize: payload.fontSize * 1.6,
          fontWeight: FontWeight.bold,
          fontStyle: FontStyle.normal,
          color: payload.color,
        );
        lineSpacing = 8.0;
      } else if (line.startsWith('## ')) {
        text = line.substring(3);
        style = _resolveTextStyle(
          fontFamily: payload.fontFamily,
          fontSize: payload.fontSize * 1.3,
          fontWeight: FontWeight.bold,
          fontStyle: FontStyle.normal,
          color: payload.color,
        );
        lineSpacing = 6.0;
      } else if (line.startsWith('### ')) {
        text = line.substring(4);
        style = _resolveTextStyle(
          fontFamily: payload.fontFamily,
          fontSize: payload.fontSize * 1.1,
          fontWeight: FontWeight.w600,
          fontStyle: FontStyle.normal,
          color: payload.color,
        );
        lineSpacing = 4.0;
      } else if (line.startsWith('> ')) {
        text = '│ ${line.substring(2)}';
        style = _resolveTextStyle(
          fontFamily: payload.fontFamily,
          fontSize: payload.fontSize * 0.95,
          fontWeight: FontWeight.normal,
          fontStyle: FontStyle.italic,
          color: const Color(0xFF94A3B8),
        );
      } else if (line.startsWith('- [ ] ') || line.startsWith('* [ ] ')) {
        text = '☐ ${line.substring(6)}';
        style = _resolveTextStyle(
          fontFamily: payload.fontFamily,
          fontSize: payload.fontSize,
          fontWeight: FontWeight.normal,
          fontStyle: FontStyle.normal,
          color: payload.color,
        );
      } else if (line.startsWith('- [x] ') || line.startsWith('* [x] ')) {
        text = '☑ ${line.substring(6)}';
        style = _resolveTextStyle(
          fontFamily: payload.fontFamily,
          fontSize: payload.fontSize,
          fontWeight: FontWeight.normal,
          fontStyle: FontStyle.normal,
          color: const Color(0xFF10B981),
          decoration: TextDecoration.lineThrough,
        );
      } else if (line.startsWith('- ') || line.startsWith('* ')) {
        text = '• ${line.substring(2)}';
        style = _resolveTextStyle(
          fontFamily: payload.fontFamily,
          fontSize: payload.fontSize,
          fontWeight: FontWeight.normal,
          fontStyle: FontStyle.normal,
          color: payload.color,
        );
      } else {
        style = _resolveTextStyle(
          fontFamily: payload.fontFamily,
          fontSize: payload.fontSize,
          fontWeight: payload.fontWeight,
          fontStyle: payload.fontStyle,
          color: payload.color,
          height: payload.lineHeight,
          letterSpacing: payload.letterSpacing,
        );
      }

      final inlineSpans = _parseInlineMarkdown(text, style, payload);
      final effectiveStyle = stackiShadows.isEmpty
          ? style
          : style.copyWith(shadows: stackiShadows);
      final textPainter = TextPainter(
        text: TextSpan(children: inlineSpans, style: effectiveStyle),
        textAlign: payload.textAlign,
        textDirection: TextDirection.ltr,
      );
      textPainter.layout(
        minWidth: payload.sizeMode == TextSizeMode.autoWidth
            ? 0.0
            : availableWidth,
        maxWidth: maxWidth,
      );

      double offsetX = padding;
      if (payload.sizeMode == TextSizeMode.autoWidth) {
        if (payload.textAlign == TextAlign.center) {
          offsetX =
              padding +
              max(0.0, (node.width - (padding * 2) - textPainter.width) / 2);
        } else if (payload.textAlign == TextAlign.right) {
          offsetX =
              padding +
              max(0.0, node.width - (padding * 2) - textPainter.width);
        }
      }

      textPainter.paint(canvas, Offset(offsetX, y));
      y += textPainter.height + lineSpacing;
    }
  }

  static void _paintRichText(
    Canvas canvas,
    CanvasNode node,
    TextPayload payload, {
    double textZoomScale = 1.0,
  }) {
    final effectiveScale = textZoomScale.isFinite && textZoomScale > 0
        ? textZoomScale
        : 1.0;
    final baseFontSize = payload.fontSize;
    final baseColor = payload.color;
    final double padding = payload.backgroundColor != null
        ? payload.backgroundPadding
        : 0.0;
    double y = padding;

    if (payload.backgroundColor != null) {
      final bgPaint = Paint()..color = payload.backgroundColor!;
      final bgRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(0, 0, node.width, node.height),
        Radius.circular(payload.backgroundRadius),
      );
      canvas.drawRRect(bgRect, bgPaint);
    }

    final blocks = payload.blocks != null && payload.blocks!.isNotEmpty
        ? payload.blocks!
        : [
            RichTextBlock(spans: [RichTextSpan(text: payload.text)]),
          ];
    for (final block in blocks) {
      y += _richTextSpacing(block.spacingBefore);

      final blockSpans = block.spans.isEmpty
          ? [const RichTextSpan(text: '')]
          : block.spans;
      final blockFontSize = _blockFontSize(block.type, baseFontSize);
      final blockIndent = block.indent.clamp(0, 12).toDouble() * 24.0;
      final blockAlignment = block.alignment ?? payload.textAlign;
      final availableWidth = max(
        10.0,
        node.width - (padding * 2) - blockIndent,
      );
      final maxWidth = payload.sizeMode == TextSizeMode.autoWidth
          ? double.infinity
          : availableWidth;
      final maxLines = payload.wrapMode == TextWrapMode.wrap ? null : 1;

      final List<InlineSpan> inlineSpans = [];
      for (final span in blockSpans) {
        final spanDecorations = <TextDecoration>[];
        if (span.underline || span.linkUrl != null || payload.underline) {
          spanDecorations.add(TextDecoration.underline);
        }
        if (span.strikethrough || payload.strikethrough) {
          spanDecorations.add(TextDecoration.lineThrough);
        }

        final spanFontFamily = span.fontFamily?.trim();
        final spanAxes = <String, double>{
          ...payload.fontAxes,
          ...span.fontAxes,
        };
        final spanFontSize =
            span.fontSize != null &&
                span.fontSize!.isFinite &&
                span.fontSize! > 0
            ? span.fontSize! * effectiveScale
            : blockFontSize;
        final spanStyle = _resolveTextStyle(
          fontFamily: spanFontFamily == null || spanFontFamily.isEmpty
              ? (block.type == RichTextBlockType.code
                    ? 'Fira Code'
                    : payload.fontFamily)
              : spanFontFamily,
          fontSize: spanFontSize,
          fontWeight:
              span.fontWeight ??
              _blockFontWeight(block.type, span, payload.fontWeight),
          fontStyle: (span.italic || payload.fontStyle == FontStyle.italic)
              ? FontStyle.italic
              : FontStyle.normal,
          color: span.linkUrl != null
              ? const Color(0xFF38BDF8)
              : (span.color ?? baseColor),
          height: payload.lineHeight,
          letterSpacing: payload.letterSpacing,
          decoration: spanDecorations.isEmpty
              ? null
              : TextDecoration.combine(spanDecorations),
          backgroundColor: span.highlight,
          fontAxes: spanAxes,
          localeTag: payload.localeTag,
        );

        inlineSpans.add(
          TextSpan(
            text: _transformText(span.text, payload.textTransform),
            style: spanStyle,
          ),
        );
      }

      final String prefix = switch (block.type) {
        RichTextBlockType.bullet => '\u2022 ',
        RichTextBlockType.numbered => '${_numberedIndex(blocks, block)}. ',
        RichTextBlockType.quote => '\u2502 ',
        _ => '',
      };

      final prefixStyle = _resolveTextStyle(
        fontFamily: block.type == RichTextBlockType.code
            ? 'Fira Code'
            : payload.fontFamily,
        fontSize: blockFontSize,
        fontWeight: _blockFontWeight(
          block.type,
          const RichTextSpan(text: ''),
          payload.fontWeight,
        ),
        fontStyle: FontStyle.normal,
        color: block.type == RichTextBlockType.quote
            ? const Color(0xFF94A3B8)
            : baseColor,
        height: payload.lineHeight,
        letterSpacing: payload.letterSpacing,
        fontAxes: payload.fontAxes,
        localeTag: payload.localeTag,
      );

      final TextSpan blockSpan = TextSpan(
        text: prefix,
        style: prefixStyle,
        children: inlineSpans,
      );

      final tp = TextPainter(
        text: blockSpan,
        textAlign: blockAlignment,
        textDirection: TextDirection.ltr,
        maxLines: maxLines,
        ellipsis: maxLines == 1 && payload.wrapMode == TextWrapMode.ellipsis
            ? '\u2026'
            : null,
      );

      tp.layout(
        minWidth: payload.sizeMode == TextSizeMode.autoWidth
            ? 0.0
            : availableWidth,
        maxWidth: maxWidth,
      );

      final blockX = padding + blockIndent;

      if (block.type == RichTextBlockType.code) {
        final codeBgPaint = Paint()..color = const Color(0xFF1E293B);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(blockX, y, availableWidth, tp.height + 8),
            const Radius.circular(4),
          ),
          codeBgPaint,
        );
        tp.paint(canvas, Offset(blockX + 6, y + 4));
        y += tp.height + max(12.0, _richTextSpacing(block.spacingAfter));
      } else {
        tp.paint(canvas, Offset(blockX, y));
        final defaultSpacing = block.type == RichTextBlockType.heading
            ? 8.0
            : 4.0;
        y +=
            tp.height +
            max(defaultSpacing, _richTextSpacing(block.spacingAfter));
      }
    }
  }

  static double _richTextSpacing(double value) {
    if (!value.isFinite) return 0.0;
    return value.clamp(0.0, 500.0).toDouble();
  }

  static double _blockFontSize(RichTextBlockType type, double base) {
    switch (type) {
      case RichTextBlockType.heading:
        return base * 1.5;
      case RichTextBlockType.quote:
        return base * 0.9;
      case RichTextBlockType.code:
        return base * 0.85;
      default:
        return base;
    }
  }

  static FontWeight _blockFontWeight(
    RichTextBlockType type,
    RichTextSpan span,
    FontWeight base,
  ) {
    if (type == RichTextBlockType.heading) return FontWeight.bold;
    if (span.bold) return FontWeight.bold;
    return base;
  }

  static int _numberedIndex(List<RichTextBlock> blocks, RichTextBlock target) {
    int count = 0;
    for (final b in blocks) {
      if (b.type == RichTextBlockType.numbered) count++;
      if (identical(b, target)) break;
    }
    return count;
  }

  static void _paintDiamond(
    Canvas canvas,
    CanvasNode node, {
    CanvasRenderTokens renderTokens = CanvasRenderTokens.dark,
    Color? backdropColor,
    CanvasImageCache? imageCache,
  }) {
    final payload = node.payload as ShapePayload;
    if (_paintDiagramShape(
      canvas,
      node,
      payload,
      renderTokens: renderTokens,
      backdropColor: backdropColor,
    )) {
      return;
    }
    final w = node.width;
    final h = node.height;
    final rect = Rect.fromLTWH(0, 0, w, h);
    final path = CanvasNodeHitGeometry.shapeDiamondPath(node, payload);

    if (payload.hasShadow && payload.shadowBlur > 0) {
      final shadowPaint = Paint()
        ..color = payload.shadowColor
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, payload.shadowBlur);
      canvas.drawPath(
        path.shift(Offset(payload.shadowOffsetX, payload.shadowOffsetY)),
        shadowPaint,
      );
    }

    final fillStart = payload.fill.withValues(
      alpha: (payload.fill.a * payload.fillOpacity).clamp(0.0, 1.0),
    );
    final fillEnd = (payload.fillGradientEnd ?? payload.fill).withValues(
      alpha: ((payload.fillGradientEnd ?? payload.fill).a * payload.fillOpacity)
          .clamp(0.0, 1.0),
    );
    final (gradBegin, gradEnd) = _gradientAlignments(payload.fillGradientAngle);
    final fillPaint = Paint()..style = PaintingStyle.fill;
    switch (payload.fillType) {
      case FillType.linearGradient:
        fillPaint.shader = LinearGradient(
          begin: gradBegin,
          end: gradEnd,
          colors: [fillStart, fillEnd],
        ).createShader(rect);
        break;
      case FillType.radialGradient:
        fillPaint.shader = RadialGradient(
          colors: [fillStart, fillEnd],
        ).createShader(rect);
        break;
      case FillType.angularGradient:
        fillPaint.shader = SweepGradient(
          colors: [fillStart, fillEnd, fillStart],
        ).createShader(rect);
        break;
      case FillType.solid:
      case FillType.image:
        fillPaint.color = fillStart;
        break;
    }
    canvas.drawPath(path, fillPaint);
    if (payload.fillType == FillType.image && imageCache != null) {
      _paintImageFillInPath(
        canvas,
        path,
        rect,
        cache: imageCache,
        localPath: payload.fillImageLocalPath,
        url: payload.fillImageUrl,
        storagePath: payload.fillImageStoragePath,
        fit: payload.fillImageFit,
        opacity: payload.fillImageOpacity,
      );
    }
    if (payload.patternFill) {
      _paintPatternFill(
        canvas,
        path,
        Offset.zero & Size(node.width, node.height),
        payload.fill.a > 0 ? payload.fill : payload.stroke,
        payload.fillOpacity,
      );
    }

    if (payload.strokeWidth > 0) {
      final strokePaint = Paint()
        ..color = payload.stroke
        ..style = PaintingStyle.stroke
        ..strokeWidth = payload.strokeWidth;
      _paintStyledPath(
        canvas,
        path,
        strokePaint,
        payload.strokeStyle,
        seed: node.id.hashCode,
      );
    }

    if (payload.label.isNotEmpty) {
      final safeW = max(16.0, min(w - 16.0, w * 0.68));
      final tp = TextPainter(
        text: TextSpan(
          text: payload.label,
          style: _resolveTextStyle(
            fontFamily: payload.labelFontFamily,
            fontSize: payload.labelFontSize,
            fontWeight: FontWeight.w600,
            fontStyle: FontStyle.normal,
            color: _shapeLabelInkFor(
              payload,
              renderTokens,
              backdropColor: backdropColor,
            ),
          ),
        ),
        textAlign: payload.labelTextAlign,
        textDirection: TextDirection.ltr,
      )..layout(minWidth: safeW, maxWidth: safeW);
      final dx = (w - tp.width) / 2;
      tp.paint(canvas, Offset(dx, (h - tp.height) / 2));
    }

    void paintBranchBadge(String text, Offset pos) {
      if (text.isEmpty) return;
      final badgeSpan = TextSpan(
        text: text,
        style: const TextStyle(
          color: Color(0xFFF9FAFB),
          fontSize: 10,
          fontWeight: FontWeight.bold,
        ),
      );
      final badgeTp = TextPainter(
        text: badgeSpan,
        textDirection: TextDirection.ltr,
      )..layout();
      final badgeRect = Rect.fromCenter(
        center: pos,
        width: badgeTp.width + 10,
        height: badgeTp.height + 4,
      );
      final bg = Paint()..color = const Color(0xFF1F2937);
      final border = Paint()
        ..color = const Color(0xFF4B5563)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0;
      canvas.drawRRect(
        RRect.fromRectAndRadius(badgeRect, const Radius.circular(4)),
        bg,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(badgeRect, const Radius.circular(4)),
        border,
      );
      badgeTp.paint(canvas, Offset(badgeRect.left + 5, badgeRect.top + 2));
    }

    paintBranchBadge(payload.branchTop, Offset(w / 2, -10));
    paintBranchBadge(payload.branchRight, Offset(w + 14, h / 2));
    paintBranchBadge(payload.branchBottom, Offset(w / 2, h + 10));
    paintBranchBadge(payload.branchLeft, Offset(-14, h / 2));
  }

  static void _paintCylinder(
    Canvas canvas,
    CanvasNode node, {
    CanvasRenderTokens renderTokens = CanvasRenderTokens.dark,
    Color? backdropColor,
  }) {
    final payload = node.payload as ShapePayload;
    if (_paintDiagramShape(
      canvas,
      node,
      payload,
      renderTokens: renderTokens,
      backdropColor: backdropColor,
    )) {
      return;
    }
    final w = node.width;
    final h = node.height;
    final capRatio = payload.cylinderCapRatio.clamp(0.1, 0.5);
    final double capHeight = (h * capRatio).clamp(8.0, h * 0.45);
    final partitions = payload.cylinderPartitions.clamp(1, 6);

    final topCapRect = Rect.fromLTWH(0, 0, w, capHeight);
    final botCapRect = Rect.fromLTWH(0, h - capHeight, w, capHeight);
    final bodyRect = Rect.fromLTWH(0, capHeight / 2, w, h - capHeight);

    final fullPath = CanvasNodeHitGeometry.shapeCylinderPath(node, payload);

    if (payload.hasShadow && payload.shadowBlur > 0) {
      final shadowPaint = Paint()
        ..color = payload.shadowColor
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, payload.shadowBlur);
      canvas.drawPath(
        fullPath.shift(Offset(payload.shadowOffsetX, payload.shadowOffsetY)),
        shadowPaint,
      );
    }

    final fillStart = payload.fill.withValues(
      alpha: (payload.fill.a * payload.fillOpacity).clamp(0.0, 1.0),
    );
    final fillEnd = (payload.fillGradientEnd ?? payload.fill).withValues(
      alpha: ((payload.fillGradientEnd ?? payload.fill).a * payload.fillOpacity)
          .clamp(0.0, 1.0),
    );

    final bodyPaint = Paint()..style = PaintingStyle.fill;
    final topCapPaint = Paint()..style = PaintingStyle.fill;

    if (payload.fillType == FillType.linearGradient) {
      bodyPaint.shader = LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: [
          fillEnd.withValues(alpha: (fillEnd.a * 0.75).clamp(0.0, 1.0)),
          fillStart,
          fillEnd.withValues(alpha: (fillEnd.a * 0.9).clamp(0.0, 1.0)),
        ],
      ).createShader(Rect.fromLTWH(0, 0, w, h));
      topCapPaint.shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [fillStart, fillEnd],
      ).createShader(topCapRect);
    } else if (payload.fillType == FillType.radialGradient) {
      bodyPaint.shader = RadialGradient(
        center: Alignment.center,
        radius: 0.8,
        colors: [fillStart, fillEnd],
      ).createShader(Rect.fromLTWH(0, 0, w, h));
      topCapPaint.shader = RadialGradient(
        center: Alignment.center,
        radius: 0.8,
        colors: [fillStart, fillEnd],
      ).createShader(topCapRect);
    } else if (payload.fillType == FillType.angularGradient) {
      bodyPaint.shader = SweepGradient(
        colors: [fillStart, fillEnd, fillStart],
      ).createShader(Rect.fromLTWH(0, 0, w, h));
      topCapPaint.shader = SweepGradient(
        colors: [fillStart, fillEnd, fillStart],
      ).createShader(topCapRect);
    } else {
      bodyPaint.color = fillStart;
      topCapPaint.color =
          fillStart.a >= 0.99 && fillStart.computeLuminance() > 0.85
          ? Color.lerp(fillStart, const Color(0xFF0F295C), 0.06)!
          : fillStart.withValues(alpha: min(1.0, fillStart.a * 1.15));
    }

    canvas.drawRect(bodyRect, bodyPaint);
    canvas.drawOval(botCapRect, bodyPaint);
    canvas.drawOval(topCapRect, topCapPaint);

    if (payload.strokeWidth > 0) {
      final strokePaint = Paint()
        ..color = payload.stroke
        ..style = PaintingStyle.stroke
        ..strokeWidth = payload.strokeWidth;

      void drawStrokePath(Path p) => _paintStyledPath(
        canvas,
        p,
        strokePaint,
        payload.strokeStyle,
        seed: node.id.hashCode,
      );

      final leftLine = Path()
        ..moveTo(0, capHeight / 2)
        ..lineTo(0, h - capHeight / 2);
      final rightLine = Path()
        ..moveTo(w, capHeight / 2)
        ..lineTo(w, h - capHeight / 2);
      final topOval = Path()..addOval(topCapRect);
      final botArc = Path()..addArc(botCapRect, 0, pi);

      drawStrokePath(leftLine);
      drawStrokePath(rightLine);
      drawStrokePath(topOval);
      drawStrokePath(botArc);

      if (partitions > 1) {
        final availableBodyHeight = h - capHeight;
        final step = availableBodyHeight / partitions;
        for (var i = 1; i < partitions; i++) {
          final yOffset = step * i;
          final partitionRect = Rect.fromLTWH(0, yOffset, w, capHeight);
          final partitionArc = Path()..addArc(partitionRect, 0, pi);
          drawStrokePath(partitionArc);
        }
      }
    }

    if (payload.label.isNotEmpty) {
      final maxW = max(0.0, w - 16.0);
      final tp = TextPainter(
        text: TextSpan(
          text: payload.label,
          style: _resolveTextStyle(
            fontFamily: payload.labelFontFamily,
            fontSize: payload.labelFontSize,
            fontWeight: FontWeight.bold,
            fontStyle: FontStyle.normal,
            color: _shapeLabelInkFor(
              payload,
              renderTokens,
              backdropColor: backdropColor,
            ),
          ),
        ),
        textAlign: payload.labelTextAlign,
        textDirection: TextDirection.ltr,
      )..layout(minWidth: maxW, maxWidth: maxW);
      tp.paint(canvas, Offset(8.0, (h - tp.height) / 2 + capHeight / 4));
    }

    if (payload.badgeText.isNotEmpty) {
      final badgeSpan = TextSpan(
        text: payload.badgeText,
        style: const TextStyle(
          color: Color(0xFFF9FAFB),
          fontSize: 9,
          fontWeight: FontWeight.bold,
        ),
      );
      final badgeTp = TextPainter(
        text: badgeSpan,
        textDirection: TextDirection.ltr,
      )..layout();
      final badgeRect = Rect.fromCenter(
        center: Offset(w - 10, capHeight / 2),
        width: badgeTp.width + 8,
        height: badgeTp.height + 4,
      );
      final bg = Paint()..color = const Color(0xFF047857);
      final border = Paint()
        ..color = const Color(0xFF10B981)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0;
      canvas.drawRRect(
        RRect.fromRectAndRadius(badgeRect, const Radius.circular(3)),
        bg,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(badgeRect, const Radius.circular(3)),
        border,
      );
      badgeTp.paint(canvas, Offset(badgeRect.left + 4, badgeRect.top + 2));
    }
  }

  static void _paintParallelogram(
    Canvas canvas,
    CanvasNode node, {
    CanvasRenderTokens renderTokens = CanvasRenderTokens.dark,
    Color? backdropColor,
  }) {
    final payload = node.payload as ShapePayload;
    if (_paintDiagramShape(
      canvas,
      node,
      payload,
      renderTokens: renderTokens,
      backdropColor: backdropColor,
    )) {
      return;
    }
    final w = node.width;
    final h = node.height;
    final path = CanvasNodeHitGeometry.shapeParallelogramPath(node, payload);

    if (payload.hasShadow) {
      final shadowPaint = Paint()
        ..color = payload.shadowColor
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, payload.shadowBlur);
      canvas.save();
      canvas.translate(payload.shadowOffsetX, payload.shadowOffsetY);
      canvas.drawPath(path, shadowPaint);
      canvas.restore();
    }

    final fillStart = payload.fill.withValues(
      alpha: (payload.fill.a * payload.fillOpacity).clamp(0.0, 1.0),
    );
    final fillEnd = (payload.fillGradientEnd ?? payload.fill).withValues(
      alpha: ((payload.fillGradientEnd ?? payload.fill).a * payload.fillOpacity)
          .clamp(0.0, 1.0),
    );

    final fillPaint = Paint()..style = PaintingStyle.fill;
    final bounds = Rect.fromLTWH(0, 0, w, h);

    if (payload.fillType == FillType.linearGradient) {
      fillPaint.shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [fillStart, fillEnd],
      ).createShader(bounds);
    } else if (payload.fillType == FillType.radialGradient) {
      fillPaint.shader = RadialGradient(
        center: Alignment.center,
        radius: 0.8,
        colors: [fillStart, fillEnd],
      ).createShader(bounds);
    } else if (payload.fillType == FillType.angularGradient) {
      fillPaint.shader = SweepGradient(
        colors: [fillStart, fillEnd, fillStart],
      ).createShader(bounds);
    } else {
      fillPaint.color = fillStart;
    }

    canvas.drawPath(path, fillPaint);
    if (payload.patternFill) {
      _paintPatternFill(
        canvas,
        path,
        bounds,
        payload.fill.a > 0 ? payload.fill : payload.stroke,
        payload.fillOpacity,
      );
    }

    if (payload.strokeWidth > 0) {
      final strokePaint = Paint()
        ..color = payload.stroke
        ..style = PaintingStyle.stroke
        ..strokeWidth = payload.strokeWidth;
      _paintStyledPath(
        canvas,
        path,
        strokePaint,
        payload.strokeStyle,
        seed: node.id.hashCode,
      );
    }

    // Direction/IO Type Badge
    if (payload.ioType.isNotEmpty || payload.badgeText.isNotEmpty) {
      final badgeText = payload.ioType.isNotEmpty
          ? payload.ioType
          : payload.badgeText;
      final isInput = badgeText.toLowerCase().contains('in');
      final isOutput = badgeText.toLowerCase().contains('out');

      final badgeColor = isInput
          ? const Color(0xFF3B82F6)
          : isOutput
          ? const Color(0xFF10B981)
          : const Color(0xFFF59E0B);

      final badgeTp = TextPainter(
        text: TextSpan(
          text: badgeText.toUpperCase(),
          style: const TextStyle(
            color: Colors.white,
            fontSize: 9.0,
            fontWeight: FontWeight.bold,
            letterSpacing: 0.5,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

      final badgeRect = Rect.fromLTWH(
        (CanvasNodeHitGeometry.parallelogramTopLeftX(w, payload) + 8).clamp(
          0.0,
          w - badgeTp.width - 12,
        ),
        6,
        badgeTp.width + 8,
        badgeTp.height + 4,
      );

      final bg = Paint()..color = badgeColor.withValues(alpha: 0.85);
      final border = Paint()
        ..color = Colors.white.withValues(alpha: 0.4)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0;

      canvas.drawRRect(
        RRect.fromRectAndRadius(badgeRect, const Radius.circular(3)),
        bg,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(badgeRect, const Radius.circular(3)),
        border,
      );
      badgeTp.paint(canvas, Offset(badgeRect.left + 4, badgeRect.top + 2));
    }

    // Embedded Main Label & Subtext / Schema Tag
    if (payload.label.isNotEmpty || payload.subText.isNotEmpty) {
      final labelInk = _shapeLabelInkFor(
        payload,
        renderTokens,
        backdropColor: backdropColor,
      );
      final textSpans = <InlineSpan>[];
      if (payload.label.isNotEmpty) {
        textSpans.add(
          TextSpan(
            text: payload.label,
            style: TextStyle(
              color: labelInk,
              fontSize: payload.labelFontSize,
              fontWeight: FontWeight.w600,
            ),
          ),
        );
      }
      if (payload.subText.isNotEmpty) {
        if (payload.label.isNotEmpty) {
          textSpans.add(const TextSpan(text: '\n'));
        }
        textSpans.add(
          TextSpan(
            text: '[ ${payload.subText} ]',
            style: TextStyle(
              color: labelInk.withValues(alpha: 0.78),
              fontSize: (payload.labelFontSize * 0.75).clamp(8.0, 16.0),
              fontFamily: 'monospace',
              fontWeight: FontWeight.normal,
            ),
          ),
        );
      }

      final maxW = max(10.0, w - 16.0);
      final labelPainter = TextPainter(
        text: TextSpan(children: textSpans),
        textAlign: payload.labelTextAlign,
        textDirection: TextDirection.ltr,
      )..layout(minWidth: maxW, maxWidth: maxW);

      labelPainter.paint(canvas, Offset(8.0, (h - labelPainter.height) / 2));
    }
  }

  static void _paintGroup(Canvas canvas, CanvasNode node) {
    final payload = node.payload as GroupPayload;
    final rect = Rect.fromLTWH(0, 0, node.width, node.height);

    final borderPaint = Paint()
      ..color = const Color(0xFFD97706).withValues(alpha: 0.4)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    canvas.drawRect(rect, borderPaint);

    final textSpan = TextSpan(
      text: '📁 ${payload.name}',
      style: const TextStyle(
        color: Color(0xFFD97706),
        fontSize: 10.0,
        fontWeight: FontWeight.bold,
      ),
    );
    final textPainter = TextPainter(
      text: textSpan,
      textDirection: TextDirection.ltr,
    );
    textPainter.layout();
    textPainter.paint(canvas, const Offset(4, -14));
  }

  static BlendMode _frameBlendMode(String value) => switch (value) {
    'multiply' => BlendMode.multiply,
    'screen' => BlendMode.screen,
    'overlay' => BlendMode.overlay,
    _ => BlendMode.srcOver,
  };

  static void _paintFrame(
    Canvas canvas,
    CanvasNode node, {
    CanvasRenderTokens renderTokens = CanvasRenderTokens.dark,
    StackiStyle? stackiStyle,
    bool isSelected = false,
    bool showEditorGuides = true,
    CanvasImageCache? imageCache,
  }) {
    final payload = node.payload as FramePayload;
    final rect = Rect.fromLTWH(0, 0, node.width, node.height);
    final radii =
        payload.cornerRadii ??
        FrameCornerRadii(
          topLeft: payload.cornerRadius,
          topRight: payload.cornerRadius,
          bottomRight: payload.cornerRadius,
          bottomLeft: payload.cornerRadius,
        );
    final rrect = RRect.fromRectAndCorners(
      rect,
      topLeft: Radius.circular(radii.topLeft),
      topRight: Radius.circular(radii.topRight),
      bottomRight: Radius.circular(radii.bottomRight),
      bottomLeft: Radius.circular(radii.bottomLeft),
    );

    // Drop/inner shadow and blur effects are painted in stored order.
    for (final effect in payload.effectiveEffects) {
      if (!effect.visible) continue;
      switch (effect.type) {
        case FrameEffectType.dropShadow:
          final effectPaint = Paint()
            ..color = effect.color.withValues(
              alpha: effect.opacity.clamp(0.0, 1.0),
            );
          if (effect.blurRadius > 0) {
            effectPaint.maskFilter = MaskFilter.blur(
              BlurStyle.normal,
              effect.blurRadius.clamp(0.0, 1000.0),
            );
          }
          canvas.drawRRect(
            rrect.shift(Offset(effect.offsetX, effect.offsetY)),
            effectPaint,
          );
        case FrameEffectType.innerShadow:
          final blur = effect.blurRadius.clamp(0.0, 1000.0).toDouble();
          final shadowRect = rrect.shift(
            Offset(effect.offsetX, effect.offsetY),
          );
          final shadowPaint = Paint()
            ..color = effect.color.withValues(
              alpha: effect.opacity.clamp(0.0, 1.0),
            )
            ..style = PaintingStyle.stroke
            ..strokeWidth = math.max(1, blur * 2)
            ..blendMode = BlendMode.srcOver;
          if (blur > 0) {
            shadowPaint.maskFilter = MaskFilter.blur(BlurStyle.normal, blur);
          }
          canvas.save();
          canvas.clipRRect(rrect);
          canvas.drawRRect(shadowRect, shadowPaint);
          canvas.restore();
        case FrameEffectType.layerBlur:
        case FrameEffectType.backgroundBlur:
          // CanvasPainter applies layer blur and reports unavailable backdrop blur.
          break;
      }
    }

    // Paint fills in stored order; canonical lists retain legacy fallback.
    final frameClipPath = Path()..addRRect(rrect);
    for (final fill in payload.effectiveFills) {
      if (!fill.visible || fill.opacity <= 0) continue;
      if (fill.hasImageSource && imageCache != null) {
        _paintImageFillInPath(
          canvas,
          frameClipPath,
          rect,
          cache: imageCache,
          localPath: fill.imageLocalPath,
          url: fill.imageUrl,
          storagePath: fill.imageStoragePath,
          fit: fill.imageFit,
          opacity: fill.opacity,
          blendMode: _frameBlendMode(fill.blendMode),
        );
        continue;
      }
      final fillPaint = Paint()
        ..style = PaintingStyle.fill
        ..blendMode = _frameBlendMode(fill.blendMode)
        ..color = fill.color.withValues(alpha: fill.opacity.clamp(0.0, 1.0));
      if (fill.gradientEnd != null) {
        final (begin, end) = _gradientAlignments(fill.gradientAngle);
        fillPaint.shader = LinearGradient(
          begin: begin,
          end: end,
          colors: [
            fill.color.withValues(alpha: fill.opacity.clamp(0.0, 1.0)),
            fill.gradientEnd!.withValues(alpha: fill.opacity.clamp(0.0, 1.0)),
          ],
        ).createShader(rect);
      }
      final hasRoundedCorners =
          radii.topLeft > 0 ||
          radii.topRight > 0 ||
          radii.bottomRight > 0 ||
          radii.bottomLeft > 0;
      if (hasRoundedCorners) {
        canvas.drawRRect(rrect, fillPaint);
      } else {
        canvas.drawRect(rect, fillPaint);
      }
    }

    // Stroke entries are painted after all fills.
    for (final stroke in payload.effectiveStrokes) {
      if (!stroke.visible || stroke.opacity <= 0 || stroke.weight <= 0) {
        continue;
      }
      final hasSideWeights =
          stroke.topWeight != null ||
          stroke.rightWeight != null ||
          stroke.bottomWeight != null ||
          stroke.leftWeight != null;
      if (hasSideWeights) {
        final sideWidths = <String, double>{
          'top': (stroke.topWeight ?? stroke.weight).clamp(0.0, 1000.0),
          'right': (stroke.rightWeight ?? stroke.weight).clamp(0.0, 1000.0),
          'bottom': (stroke.bottomWeight ?? stroke.weight).clamp(0.0, 1000.0),
          'left': (stroke.leftWeight ?? stroke.weight).clamp(0.0, 1000.0),
        };
        if (stroke.position == FrameStrokePosition.inside) {
          canvas.save();
          canvas.clipRect(rect);
        }
        final corners = radii;
        for (final side in sideWidths.entries) {
          final width = side.value;
          if (width <= 0) continue;
          final edgeOffset = switch (stroke.position) {
            FrameStrokePosition.inside => width / 2,
            FrameStrokePosition.center => 0.0,
            FrameStrokePosition.outside => -width / 2,
          };
          final path = Path();
          switch (side.key) {
            case 'top':
              path
                ..moveTo(corners.topLeft, edgeOffset)
                ..lineTo(node.width - corners.topRight, edgeOffset);
            case 'right':
              path
                ..moveTo(node.width - edgeOffset, corners.topRight)
                ..lineTo(
                  node.width - edgeOffset,
                  node.height - corners.bottomRight,
                );
            case 'bottom':
              path
                ..moveTo(
                  node.width - corners.bottomRight,
                  node.height - edgeOffset,
                )
                ..lineTo(corners.bottomLeft, node.height - edgeOffset);
            case 'left':
              path
                ..moveTo(edgeOffset, node.height - corners.bottomLeft)
                ..lineTo(edgeOffset, corners.topLeft);
          }
          final sidePaint = Paint()
            ..color = stroke.color.withValues(
              alpha: stroke.opacity.clamp(0.0, 1.0),
            )
            ..style = PaintingStyle.stroke
            ..strokeWidth = width
            ..strokeCap = StrokeCap.square
            ..blendMode = _frameBlendMode(stroke.blendMode);
          if (stroke.dashPattern.isEmpty) {
            canvas.drawPath(path, sidePaint);
          } else {
            final dashWidth = stroke.dashPattern.first
                .clamp(0.1, 1000.0)
                .toDouble();
            final dashSpace =
                (stroke.dashPattern.length > 1
                        ? stroke.dashPattern[1]
                        : dashWidth)
                    .clamp(0.1, 1000.0)
                    .toDouble();
            _drawDashedPath(
              canvas,
              path,
              sidePaint,
              dashWidth: dashWidth,
              dashSpace: dashSpace,
            );
          }
        }
        if (stroke.position == FrameStrokePosition.inside) canvas.restore();
        continue;
      }
      final strokePaint = Paint()
        ..color = stroke.color.withValues(alpha: stroke.opacity.clamp(0.0, 1.0))
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke.weight
        ..blendMode = _frameBlendMode(stroke.blendMode);
      final strokeRect = switch (stroke.position) {
        FrameStrokePosition.inside => rect.deflate(stroke.weight / 2),
        FrameStrokePosition.outside => rect.inflate(stroke.weight / 2),
        FrameStrokePosition.center => rect,
      };
      final strokeRadius = switch (stroke.position) {
        FrameStrokePosition.inside =>
          (payload.cornerRadius - stroke.weight / 2).clamp(0.0, 10000.0),
        FrameStrokePosition.outside => payload.cornerRadius + stroke.weight / 2,
        FrameStrokePosition.center => payload.cornerRadius,
      };
      final strokePath = Path()
        ..addRRect(
          RRect.fromRectAndRadius(strokeRect, Radius.circular(strokeRadius)),
        );
      if (stroke.dashPattern.isNotEmpty) {
        final dashWidth = stroke.dashPattern.first
            .clamp(0.1, 1000.0)
            .toDouble();
        final dashSpace =
            (stroke.dashPattern.length > 1 ? stroke.dashPattern[1] : dashWidth)
                .clamp(0.1, 1000.0)
                .toDouble();
        _drawDashedPath(
          canvas,
          strokePath,
          strokePaint,
          dashWidth: dashWidth,
          dashSpace: dashSpace,
        );
      } else {
        canvas.drawPath(strokePath, strokePaint);
      }
    }

    // Figma-style Auto-Layout Guides (Padding box & direction flow dividers in red/coral)
    // Only shown while selected in the editor, never after deselect or in Present mode.
    if (isSelected &&
        showEditorGuides &&
        payload.layoutDirection != AutoLayoutDirection.none) {
      _paintAutoLayoutGuides(canvas, node, payload, rect);
    }

    // Atelier web primitive UI cues (input, textarea, select, tabs, dropdown, modal).
    _paintAtelierPrimitiveCue(
      canvas,
      node,
      payload,
      rect,
      stackiStyle ?? StackiStylePainter.styleOf(node),
    );

    if (!showEditorGuides) return;

    // Top-left Frame Label Tag & Auto-layout Indicator (Figma style)
    String labelText = node.name ?? payload.name;
    if (isSelected) {
      if (payload.layoutDirection == AutoLayoutDirection.horizontal) {
        labelText =
            '$labelText  [||| ROW · ${payload.layoutAlign.name.toUpperCase()}]';
      } else if (payload.layoutDirection == AutoLayoutDirection.vertical) {
        labelText =
            '$labelText  [=== COL · ${payload.layoutAlign.name.toUpperCase()}]';
      }
    }

    final frameTagColor =
        isSelected && payload.layoutDirection != AutoLayoutDirection.none
        ? renderTokens.danger
        : ensureWcagTextContrast(
            payload.borderColor,
            renderTokens.canvas,
            darkFallback: renderTokens.textMuted,
            lightFallback: renderTokens.text,
          );
    final textSpan = TextSpan(
      text: labelText,
      style: TextStyle(
        color: frameTagColor,
        fontSize: 12.0,
        fontWeight: FontWeight.w600,
      ),
    );
    final textPainter = TextPainter(
      text: textSpan,
      textDirection: TextDirection.ltr,
    );
    textPainter.layout();
    textPainter.paint(canvas, const Offset(4, -18));
  }

  static void _paintAtelierPrimitiveCue(
    Canvas canvas,
    CanvasNode node,
    FramePayload payload,
    Rect rect,
    StackiStyle style,
  ) {
    final attrs = style.settingsAttributes;
    final tag = attrs.tag.trim().toLowerCase();
    String attrOf(String key) {
      for (final entry in attrs.attributes) {
        if (entry.key.trim().toLowerCase() == key) return entry.value.trim();
      }
      return '';
    }

    final widgetKind = attrOf('data-atelier-widget').toLowerCase();
    if (tag != 'input' &&
        tag != 'textarea' &&
        tag != 'select' &&
        tag != 'dialog' &&
        widgetKind != 'tabs' &&
        widgetKind != 'dropdown' &&
        widgetKind != 'modal') {
      return;
    }

    final padL = style.paddingLeft > 0
        ? style.paddingLeft
        : payload.paddingLeft;
    final padT = style.paddingTop > 0 ? style.paddingTop : payload.paddingTop;
    final padR = style.paddingRight > 0
        ? style.paddingRight
        : payload.paddingRight;
    final inner = Rect.fromLTRB(
      math.min(rect.right, padL),
      math.min(rect.bottom, padT),
      math.max(padL, rect.right - padR),
      rect.bottom,
    );
    if (inner.width < 24 || inner.height < 16) return;

    final mutedColor = (style.textColor ?? const Color(0xFF64748B)).withValues(
      alpha: 0.72,
    );
    final lineColor = (style.borderColor ?? payload.borderColor).withValues(
      alpha: 0.32,
    );

    void drawLabel(
      String text,
      Offset offset,
      double maxWidth, {
      Color? color,
      FontWeight weight = FontWeight.w500,
    }) {
      if (text.isEmpty || maxWidth <= 8) return;
      final tp = TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            color: color ?? mutedColor,
            fontSize: style.fontSizeCss ?? 13.0,
            fontWeight: weight,
          ),
        ),
        maxLines: 1,
        ellipsis: '…',
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: maxWidth);
      tp.paint(canvas, offset);
    }

    if (tag == 'input' || tag == 'textarea') {
      final placeholder = attrOf('placeholder');
      final text = placeholder.isNotEmpty
          ? placeholder
          : (tag == 'textarea' ? 'Write a message...' : 'Enter text...');
      final y = tag == 'input'
          ? math.max(4.0, (rect.height - 16) / 2)
          : math.max(8.0, padT);
      drawLabel(text, Offset(inner.left, y), inner.width);
      return;
    }

    if (tag == 'select' || widgetKind == 'dropdown') {
      final label = widgetKind == 'dropdown'
          ? (attrOf('data-toggle-label').isNotEmpty
                ? attrOf('data-toggle-label')
                : 'Dropdown')
          : (attrOf('data-options').split(',').first.trim().isNotEmpty
                ? attrOf('data-options').split(',').first.trim()
                : 'Select an option');
      final y = math.max(4.0, (rect.height - 16) / 2);
      drawLabel(label, Offset(inner.left, y), math.max(12.0, inner.width - 22));
      final cx = rect.right - math.max(12.0, padR) - 4;
      final cy = rect.height / 2;
      final chevron = Path()
        ..moveTo(cx - 4, cy - 2)
        ..lineTo(cx, cy + 2.5)
        ..lineTo(cx + 4, cy - 2);
      canvas.drawPath(
        chevron,
        Paint()
          ..color = mutedColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
      return;
    }

    if (widgetKind == 'tabs') {
      final rawLabels = attrOf('data-tab-labels');
      final labels = rawLabels.isEmpty
          ? const ['Tab 1', 'Tab 2', 'Tab 3']
          : rawLabels
                .split(',')
                .map((s) => s.trim())
                .where((s) => s.isNotEmpty)
                .take(5)
                .toList(growable: false);
      final barY = math.min(rect.height - 12, padT + 26);
      canvas.drawLine(
        Offset(inner.left, barY),
        Offset(inner.right, barY),
        Paint()
          ..color = lineColor
          ..strokeWidth = 1.0,
      );
      var x = inner.left;
      for (var i = 0; i < labels.length; i++) {
        final active = i == 0;
        final tabColor = active
            ? (style.textColor ?? const Color(0xFF2563EB))
            : mutedColor;
        drawLabel(
          labels[i],
          Offset(x, padT + 4),
          64,
          color: tabColor,
          weight: active ? FontWeight.w600 : FontWeight.w500,
        );
        if (active) {
          canvas.drawLine(
            Offset(x, barY),
            Offset(math.min(inner.right, x + 48), barY),
            Paint()
              ..color = tabColor
              ..strokeWidth = 2.0,
          );
        }
        x += 68;
        if (x >= inner.right - 20) break;
      }
      return;
    }

    if (tag == 'dialog' || widgetKind == 'modal') {
      final title = attrOf('data-modal-title').isNotEmpty
          ? attrOf('data-modal-title')
          : (node.name ?? 'Modal');
      final headerBottom = math.min(rect.height - 12, padT + 26);
      drawLabel(
        title,
        Offset(inner.left, padT + 2),
        math.max(16.0, inner.width - 24),
        color: style.textColor ?? const Color(0xFF0F172A),
        weight: FontWeight.w600,
      );
      drawLabel('×', Offset(inner.right - 12, padT + 1), 16);
      canvas.drawLine(
        Offset(inner.left, headerBottom),
        Offset(inner.right, headerBottom),
        Paint()
          ..color = lineColor
          ..strokeWidth = 1.0,
      );
    }
  }

  static void _paintAutoLayoutGuides(
    Canvas canvas,
    CanvasNode node,
    FramePayload payload,
    Rect rect,
  ) {
    const guideRed = Color(0xFFEF4444);
    final isHorizontal =
        payload.layoutDirection == AutoLayoutDirection.horizontal;

    // 1. Padding Content Box (dashed red boundary)
    final contentRect = Rect.fromLTRB(
      payload.paddingLeft,
      payload.paddingTop,
      node.width - payload.paddingRight,
      node.height - payload.paddingBottom,
    );

    if (contentRect.width > 0 && contentRect.height > 0) {
      // Soft red padding tint
      final padFill = Paint()
        ..color = guideRed.withValues(alpha: 0.05)
        ..style = PaintingStyle.fill;
      canvas.drawRect(contentRect, padFill);

      final padStroke = Paint()
        ..color = guideRed.withValues(alpha: 0.5)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0;
      final padPath = Path()..addRect(contentRect);
      _drawDashedPath(canvas, padPath, padStroke, dashWidth: 4, dashSpace: 3);

      // 2. Draw Figma-style alignment axis and item slot guides
      final trackStroke = Paint()
        ..color = guideRed.withValues(alpha: 0.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0;

      final spacing = payload.itemSpacing;

      if (isHorizontal) {
        // Draw cross-axis center alignment line
        final midY = contentRect.top + contentRect.height / 2;
        final axisPath = Path()
          ..moveTo(contentRect.left, midY)
          ..lineTo(contentRect.right, midY);
        _drawDashedPath(
          canvas,
          axisPath,
          trackStroke,
          dashWidth: 4,
          dashSpace: 4,
        );

        // Draw slots based on Alignment
        const slotWidth = 70.0;
        double startX = contentRect.left;
        const totalSpan = slotWidth * 3 + 2 * 16.0;
        if (payload.layoutAlign == AutoLayoutAlign.center) {
          startX =
              contentRect.left +
              (contentRect.width - totalSpan).clamp(0.0, double.infinity) / 2;
        } else if (payload.layoutAlign == AutoLayoutAlign.end) {
          startX = contentRect.right - totalSpan.clamp(0.0, contentRect.width);
        }

        double x = startX;
        while (x < contentRect.right && x >= contentRect.left) {
          final slotPath = Path()
            ..moveTo(x, contentRect.top)
            ..lineTo(x, contentRect.bottom);
          _drawDashedPath(
            canvas,
            slotPath,
            trackStroke,
            dashWidth: 3,
            dashSpace: 3,
          );
          x += slotWidth + spacing;
        }
      } else {
        // Draw cross-axis center alignment line
        final midX = contentRect.left + contentRect.width / 2;
        final axisPath = Path()
          ..moveTo(midX, contentRect.top)
          ..lineTo(midX, contentRect.bottom);
        _drawDashedPath(
          canvas,
          axisPath,
          trackStroke,
          dashWidth: 4,
          dashSpace: 4,
        );

        // Draw slots based on Alignment
        const slotHeight = 50.0;
        double startY = contentRect.top;
        const totalSpan = slotHeight * 3 + 2 * 16.0;
        if (payload.layoutAlign == AutoLayoutAlign.center) {
          startY =
              contentRect.top +
              (contentRect.height - totalSpan).clamp(0.0, double.infinity) / 2;
        } else if (payload.layoutAlign == AutoLayoutAlign.end) {
          startY =
              contentRect.bottom - totalSpan.clamp(0.0, contentRect.height);
        }

        double y = startY;
        while (y < contentRect.bottom && y >= contentRect.top) {
          final slotPath = Path()
            ..moveTo(contentRect.left, y)
            ..lineTo(contentRect.right, y);
          _drawDashedPath(
            canvas,
            slotPath,
            trackStroke,
            dashWidth: 3,
            dashSpace: 3,
          );
          y += slotHeight + spacing;
        }
      }
    }
  }

  static void _paintPatternFill(
    Canvas canvas,
    Path path,
    Rect bounds,
    Color baseColor,
    double opacity,
  ) {
    final hatchColor = baseColor.withValues(
      alpha: (opacity * 0.42).clamp(0.12, 0.55),
    );
    final hatchPaint = Paint()
      ..color = hatchColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round;
    canvas.save();
    canvas.clipPath(path);
    const step = 9.0;
    final total = bounds.width + bounds.height;
    for (double d = -bounds.height; d <= total; d += step) {
      canvas.drawLine(
        Offset(bounds.left + d, bounds.top),
        Offset(bounds.left + d - bounds.height, bounds.bottom),
        hatchPaint,
      );
    }
    canvas.restore();
  }

  static void _paintStyledPath(
    Canvas canvas,
    Path path,
    Paint paint,
    StrokeStyle style, {
    int seed = 0,
  }) {
    switch (style) {
      case StrokeStyle.solid:
        canvas.drawPath(path, paint);
        break;
      case StrokeStyle.dashed:
        _drawDashedPath(canvas, path, paint, dashWidth: 6, dashSpace: 4);
        break;
      case StrokeStyle.dotted:
        _drawDashedPath(canvas, path, paint, dashWidth: 2, dashSpace: 3);
        break;
      case StrokeStyle.draw:
        final primaryPath = _sketchifyPath(path, seed: seed, amplitude: 1.35);
        final secondaryPath = _sketchifyPath(
          path,
          seed: seed + 17,
          amplitude: 0.9,
        );
        final sketchPaint = Paint()
          ..color = paint.color
          ..style = PaintingStyle.stroke
          ..strokeWidth = paint.strokeWidth
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round;
        final overstrokePaint = Paint()
          ..color = paint.color.withValues(alpha: paint.color.a * 0.55)
          ..style = PaintingStyle.stroke
          ..strokeWidth = max(0.8, paint.strokeWidth * 0.65)
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round;
        canvas.drawPath(primaryPath, sketchPaint);
        canvas.drawPath(secondaryPath, overstrokePaint);
        break;
    }
  }

  static Path _sketchifyPath(
    Path source, {
    int seed = 0,
    double amplitude = 1.3,
  }) {
    final result = Path();
    var metricIndex = 0;
    for (final metric in source.computeMetrics()) {
      final length = metric.length;
      if (length <= 0) continue;
      final steps = max(4, (length / 10.0).ceil()).clamp(4, 180);
      for (var i = 0; i <= steps; i++) {
        final dist = (i / steps) * length;
        final tangent = metric.getTangentForOffset(dist);
        if (tangent == null) continue;
        final normal = Offset(-tangent.vector.dy, tangent.vector.dx);
        final phase = (seed * 0.13) + (metricIndex * 2.1) + (dist * 0.085);
        final jitter =
            (sin(phase) * 0.65 + cos(phase * 1.7 + 0.9) * 0.35) * amplitude;
        final pt = tangent.position + normal * jitter;
        if (i == 0) {
          result.moveTo(pt.dx, pt.dy);
        } else {
          result.lineTo(pt.dx, pt.dy);
        }
      }
      metricIndex++;
    }
    return result;
  }

  static void _drawDashedPath(
    Canvas canvas,
    Path path,
    Paint paint, {
    double dashWidth = 5.0,
    double dashSpace = 3.0,
  }) {
    for (final metric in path.computeMetrics()) {
      double distance = 0.0;
      while (distance < metric.length) {
        final double len = (distance + dashWidth < metric.length)
            ? dashWidth
            : metric.length - distance;
        final extract = metric.extractPath(distance, distance + len);
        canvas.drawPath(extract, paint);
        distance += dashWidth + dashSpace;
      }
    }
  }

  static void _paintImage(
    Canvas canvas,
    CanvasNode node, {
    required CanvasImageCache imageCache,
  }) {
    final payload = node.payload is ImagePayload
        ? node.payload as ImagePayload
        : ImagePayload();
    final rect = Rect.fromLTWH(0, 0, node.width, node.height);
    final hasMockup = payload.mockupFrame != ImageMockupFrame.none;
    final mockupSpec = hasMockup
        ? _computeImageMockupLayout(payload.mockupFrame, rect)
        : null;
    final imageRect = mockupSpec?.contentRect ?? rect;

    // Calculate corner radius RRect for default (non-shaped) bounds
    final RRect rrect;
    if (mockupSpec != null) {
      rrect = RRect.fromRectAndRadius(
        imageRect,
        Radius.circular(mockupSpec.contentCornerRadius),
      );
    } else if (payload.independentCorners) {
      rrect = RRect.fromRectAndCorners(
        imageRect,
        topLeft: Radius.circular(payload.topLeftRadius),
        topRight: Radius.circular(payload.topRightRadius),
        bottomRight: Radius.circular(payload.bottomRightRadius),
        bottomLeft: Radius.circular(payload.bottomLeftRadius),
      );
    } else {
      rrect = RRect.fromRectAndRadius(
        imageRect,
        Radius.circular(payload.cornerRadius),
      );
    }

    final shapeMaskPath = buildImageShapeMaskPath(payload.shapeMask, imageRect);

    // Drop shadow
    if (payload.hasShadow && payload.shadowBlur > 0) {
      final shadowPaint = Paint()
        ..color = payload.shadowColor
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, payload.shadowBlur);
      canvas.save();
      canvas.translate(payload.shadowOffsetX, payload.shadowOffsetY);
      if (mockupSpec != null) {
        canvas.drawRRect(mockupSpec.outerShell, shadowPaint);
      } else if (shapeMaskPath != null) {
        canvas.drawPath(shapeMaskPath, shadowPaint);
      } else {
        canvas.drawRRect(rrect, shadowPaint);
      }
      canvas.restore();
    }

    // Mockup background chrome shell (behind the photo viewport)
    if (mockupSpec != null) {
      _paintImageMockupBackdrop(canvas, payload.mockupFrame, rect, mockupSpec);
    }

    final imageKey =
        (payload.imageArtifactReference != null &&
            payload.imageArtifactReference!.isNotEmpty)
        ? payload.imageArtifactReference
        : (payload.storagePath != null && payload.storagePath!.isNotEmpty)
        ? payload.storagePath
        : (payload.localPath != null && payload.localPath!.isNotEmpty)
        ? payload.localPath
        : payload.url;
    ui.Image? cachedImg;
    if (imageKey != null && imageKey.isNotEmpty) {
      cachedImg = imageCache.getImage(imageKey);
      if (cachedImg == null) {
        imageCache.requestImage(
          storagePath: payload.storagePath,
          localPath: payload.localPath,
          url: payload.url,
          imageArtifactReference: payload.imageArtifactReference,
        );
      }
    }

    ui.Image? cachedMask;
    final backgroundMask = payload.backgroundMask;
    final maskKey = backgroundMask?.sourceKey;
    if (backgroundMask != null &&
        backgroundMask.enabled &&
        maskKey != null &&
        maskKey.isNotEmpty) {
      cachedMask = imageCache.getImage(maskKey);
      if (cachedMask == null) {
        imageCache.requestImage(
          storagePath: backgroundMask.storagePath,
          localPath: backgroundMask.localPath,
          url: backgroundMask.url,
          imageArtifactReference: backgroundMask.imageArtifactReference,
        );
      }
    }

    // Clip to shape mask (when set) or rounded borders
    canvas.save();
    if (shapeMaskPath != null) {
      canvas.clipPath(shapeMaskPath);
    } else {
      canvas.clipRRect(rrect);
    }

    if (cachedImg != null) {
      // Setup image paint with filter effects
      final imagePaint = Paint();

      // Flips (centered inside imageRect)
      if (payload.flipHorizontal || payload.flipVertical) {
        canvas.translate(
          payload.flipHorizontal ? imageRect.left + imageRect.right : 0,
          payload.flipVertical ? imageRect.top + imageRect.bottom : 0,
        );
        canvas.scale(
          payload.flipHorizontal ? -1 : 1,
          payload.flipVertical ? -1 : 1,
        );
      }

      // Matrix color filter (Grayscale, Sepia, Invert, Brightness, Contrast, filterPresetId)
      final matrix = _calculateColorFilterMatrix(payload);
      if (matrix != null) {
        imagePaint.colorFilter = ColorFilter.matrix(matrix);
      }

      // Blur filter
      final effectiveBlur = _effectiveBlur(payload);
      if (effectiveBlur > 0) {
        imagePaint.imageFilter = ui.ImageFilter.blur(
          sigmaX: effectiveBlur,
          sigmaY: effectiveBlur,
          tileMode: TileMode.clamp,
        );
      }

      // Calculate source & destination rect based on BoxFit & crop factors
      final srcRect = _imageCropRect(payload, cachedImg);

      final localDstRect = _applyBoxFit(
        payload.fit,
        srcRect.size,
        imageRect.size,
        focalPointX: payload.focalPointX,
        focalPointY: payload.focalPointY,
      );
      final dstRect = localDstRect.shift(imageRect.topLeft);

      final maskIsReady =
          backgroundMask != null &&
          backgroundMask.enabled &&
          cachedMask != null;
      if (maskIsReady) {
        canvas.saveLayer(imageRect, Paint());
      }
      canvas.drawImageRect(cachedImg, srcRect, dstRect, imagePaint);
      if (maskIsReady) {
        final maskImage = cachedMask;
        final maskSrcRect = _imageCropRect(payload, maskImage);
        final maskPaint = Paint()
          ..blendMode = BlendMode.dstIn
          ..colorFilter = ColorFilter.matrix(
            _maskColorFilterMatrix(backgroundMask.mode, backgroundMask.opacity),
          );
        canvas.drawImageRect(maskImage, maskSrcRect, dstRect, maskPaint);
        canvas.restore();
      }
    } else {
      // Placeholder background when loading or without image
      final bgPaint = Paint()..color = const Color(0xFF262C38);
      canvas.drawRect(imageRect, bgPaint);

      // Grid background accent
      final linePaint = Paint()
        ..color = const Color(0xFF333C4D)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0;
      canvas.drawLine(imageRect.topLeft, imageRect.bottomRight, linePaint);
      canvas.drawLine(imageRect.bottomLeft, imageRect.topRight, linePaint);

      // Placeholder icon & label
      final textSpan = TextSpan(
        text:
            (payload.imageArtifactReference != null ||
                payload.storagePath != null ||
                payload.localPath != null ||
                payload.url != null)
            ? '⏳ Loading Image...'
            : '🖼 Image Asset\n(Double-click or Inspector to edit)',
        style: const TextStyle(
          color: Color(0xFF94A3B8),
          fontSize: 11.0,
          fontWeight: FontWeight.w500,
          height: 1.4,
        ),
      );
      final textPainter = TextPainter(
        text: textSpan,
        textAlign: TextAlign.center,
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: max(10.0, imageRect.width - 24));

      textPainter.paint(
        canvas,
        Offset(
          imageRect.left + (imageRect.width - textPainter.width) / 2,
          imageRect.top + (imageRect.height - textPainter.height) / 2,
        ),
      );
    }

    // Caption overlay at bottom
    if (payload.caption != null &&
        payload.caption!.isNotEmpty &&
        !(payload.showDescription &&
            payload.descriptionPlacement == 'inside')) {
      const captionHeight = 24.0;
      final captionBar = Rect.fromLTWH(
        imageRect.left,
        imageRect.bottom - captionHeight,
        imageRect.width,
        captionHeight,
      );
      canvas.drawRect(
        captionBar,
        Paint()..color = Colors.black.withValues(alpha: 0.65),
      );

      final captionSpan = TextSpan(
        text: payload.caption!,
        style: const TextStyle(
          color: Color(0xFFF3F4F6),
          fontSize: 11,
          fontWeight: FontWeight.w500,
        ),
      );
      final captionPainter = TextPainter(
        text: captionSpan,
        textDirection: TextDirection.ltr,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: max(10.0, imageRect.width - 16));
      captionPainter.paint(
        canvas,
        Offset(
          imageRect.left + 8,
          imageRect.bottom -
              captionHeight +
              (captionHeight - captionPainter.height) / 2,
        ),
      );
    }

    canvas.restore();

    // Foreground mockup chrome details (notches, camera dots, browser dots, chin)
    if (mockupSpec != null) {
      _paintImageMockupForeground(
        canvas,
        payload.mockupFrame,
        rect,
        mockupSpec,
      );
    }

    // Border Stroke
    if (payload.strokeColor != null && payload.strokeWidth > 0) {
      final borderPaint = Paint()
        ..color = payload.strokeColor!
        ..style = PaintingStyle.stroke
        ..strokeWidth = payload.strokeWidth;

      if (shapeMaskPath != null) {
        if (payload.strokeStyle == StrokeStyle.dashed) {
          _drawDashedPath(
            canvas,
            shapeMaskPath,
            borderPaint,
            dashWidth: 6,
            dashSpace: 4,
          );
        } else if (payload.strokeStyle == StrokeStyle.dotted) {
          _drawDashedPath(
            canvas,
            shapeMaskPath,
            borderPaint,
            dashWidth: 2,
            dashSpace: 3,
          );
        } else {
          canvas.drawPath(shapeMaskPath, borderPaint);
        }
      } else if (payload.strokeStyle == StrokeStyle.dashed) {
        final path = Path()..addRRect(rrect);
        _drawDashedPath(canvas, path, borderPaint, dashWidth: 6, dashSpace: 4);
      } else if (payload.strokeStyle == StrokeStyle.dotted) {
        final path = Path()..addRRect(rrect);
        _drawDashedPath(canvas, path, borderPaint, dashWidth: 2, dashSpace: 3);
      } else {
        canvas.drawRRect(rrect, borderPaint);
      }
    }
  }

  /// Builds the vector clip [Path] for Canva [ImageShapeMask] variants, or
  /// returns `null` when [mask] is [ImageShapeMask.none].
  @visibleForTesting
  static Path? buildImageShapeMaskPath(ImageShapeMask mask, Rect rect) {
    if (mask == ImageShapeMask.none || rect.width <= 0 || rect.height <= 0) {
      return null;
    }
    final minSide = min(rect.width, rect.height);
    switch (mask) {
      case ImageShapeMask.none:
        return null;
      case ImageShapeMask.circle:
        return Path()
          ..addOval(Rect.fromCircle(center: rect.center, radius: minSide / 2));
      case ImageShapeMask.roundedRect:
        return Path()..addRRect(
          RRect.fromRectAndRadius(rect, Radius.circular(minSide * 0.16)),
        );
      case ImageShapeMask.pill:
        return Path()..addRRect(
          RRect.fromRectAndRadius(rect, Radius.circular(minSide / 2)),
        );
      case ImageShapeMask.arch:
        final archRadius = min(rect.width / 2, rect.height * 0.5);
        return Path()
          ..moveTo(rect.left, rect.bottom)
          ..lineTo(rect.left, rect.top + archRadius)
          ..arcToPoint(
            Offset(rect.right, rect.top + archRadius),
            radius: Radius.circular(archRadius),
            clockwise: true,
          )
          ..lineTo(rect.right, rect.bottom)
          ..close();
      case ImageShapeMask.hexagon:
        final cx = rect.center.dx;
        final cy = rect.center.dy;
        final rx = rect.width / 2;
        final ry = rect.height / 2;
        final path = Path();
        for (var i = 0; i < 6; i++) {
          final angle = (math.pi / 3) * i - (math.pi / 2);
          final px = cx + rx * math.cos(angle);
          final py = cy + ry * math.sin(angle);
          if (i == 0) {
            path.moveTo(px, py);
          } else {
            path.lineTo(px, py);
          }
        }
        path.close();
        return path;
      case ImageShapeMask.star:
        final cx = rect.center.dx;
        final cy = rect.center.dy;
        final outerR = minSide / 2;
        final innerR = outerR * 0.42;
        final path = Path();
        for (var i = 0; i < 10; i++) {
          final r = i.isEven ? outerR : innerR;
          final angle = (math.pi / 5) * i - (math.pi / 2);
          final px = cx + r * math.cos(angle);
          final py = cy + r * math.sin(angle);
          if (i == 0) {
            path.moveTo(px, py);
          } else {
            path.lineTo(px, py);
          }
        }
        path.close();
        return path;
    }
  }

  static ({RRect outerShell, Rect contentRect, double contentCornerRadius})
  _computeImageMockupLayout(ImageMockupFrame frame, Rect rect) {
    final w = rect.width;
    final h = rect.height;
    final minSide = min(w, h);
    switch (frame) {
      case ImageMockupFrame.phone:
        final bezel = (minSide * 0.055).clamp(6.0, 18.0);
        final outerRadius = (minSide * 0.14).clamp(14.0, 36.0);
        final contentRadius = max(4.0, outerRadius - bezel * 0.7);
        return (
          outerShell: RRect.fromRectAndRadius(
            rect,
            Radius.circular(outerRadius),
          ),
          contentRect: Rect.fromLTWH(
            rect.left + bezel,
            rect.top + bezel,
            max(8.0, w - bezel * 2),
            max(8.0, h - bezel * 2),
          ),
          contentCornerRadius: contentRadius,
        );
      case ImageMockupFrame.laptop:
        final baseH = (h * 0.085).clamp(10.0, 24.0);
        final lidInsetX = (w * 0.065).clamp(8.0, 28.0);
        final bezel = (minSide * 0.04).clamp(6.0, 14.0);
        final lidRect = Rect.fromLTWH(
          rect.left + lidInsetX,
          rect.top,
          max(16.0, w - lidInsetX * 2),
          max(16.0, h - baseH),
        );
        return (
          outerShell: RRect.fromRectAndRadius(
            lidRect,
            const Radius.circular(10),
          ),
          contentRect: Rect.fromLTWH(
            lidRect.left + bezel,
            lidRect.top + bezel,
            max(8.0, lidRect.width - bezel * 2),
            max(8.0, lidRect.height - bezel * 1.8),
          ),
          contentCornerRadius: 4.0,
        );
      case ImageMockupFrame.browser:
        final topBarH = (h * 0.11).clamp(22.0, 34.0);
        return (
          outerShell: RRect.fromRectAndRadius(rect, const Radius.circular(10)),
          contentRect: Rect.fromLTWH(
            rect.left + 1.5,
            rect.top + topBarH,
            max(8.0, w - 3.0),
            max(8.0, h - topBarH - 1.5),
          ),
          contentCornerRadius: 2.0,
        );
      case ImageMockupFrame.polaroid:
        final sidePad = (minSide * 0.065).clamp(8.0, 22.0);
        final bottomChin = (h * 0.19).clamp(24.0, 64.0);
        return (
          outerShell: RRect.fromRectAndRadius(rect, const Radius.circular(3)),
          contentRect: Rect.fromLTWH(
            rect.left + sidePad,
            rect.top + sidePad,
            max(8.0, w - sidePad * 2),
            max(8.0, h - sidePad - bottomChin),
          ),
          contentCornerRadius: 1.5,
        );
      case ImageMockupFrame.printCard:
        final matPad = (minSide * 0.08).clamp(10.0, 26.0);
        return (
          outerShell: RRect.fromRectAndRadius(rect, const Radius.circular(6)),
          contentRect: Rect.fromLTWH(
            rect.left + matPad,
            rect.top + matPad,
            max(8.0, w - matPad * 2),
            max(8.0, h - matPad * 2),
          ),
          contentCornerRadius: 2.0,
        );
      case ImageMockupFrame.none:
        return (
          outerShell: RRect.fromRectAndRadius(rect, Radius.zero),
          contentRect: rect,
          contentCornerRadius: 0.0,
        );
    }
  }

  static void _paintImageMockupBackdrop(
    Canvas canvas,
    ImageMockupFrame frame,
    Rect rect,
    ({RRect outerShell, Rect contentRect, double contentCornerRadius}) spec,
  ) {
    switch (frame) {
      case ImageMockupFrame.phone:
        canvas.drawRRect(
          spec.outerShell,
          Paint()..color = const Color(0xFF11141B),
        );
        canvas.drawRRect(
          spec.outerShell,
          Paint()
            ..color = const Color(0xFF475569)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5,
        );
      case ImageMockupFrame.laptop:
        canvas.drawRRect(
          spec.outerShell,
          Paint()..color = const Color(0xFF131720),
        );
        canvas.drawRRect(
          spec.outerShell,
          Paint()
            ..color = const Color(0xFF475569)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2,
        );
        // Metallic bottom deck / hinge
        final baseH = max(8.0, rect.bottom - spec.outerShell.bottom);
        final baseRect = Rect.fromLTWH(
          rect.left,
          rect.bottom - baseH,
          rect.width,
          baseH,
        );
        final baseRRect = RRect.fromRectAndCorners(
          baseRect,
          topLeft: const Radius.circular(2),
          topRight: const Radius.circular(2),
          bottomLeft: Radius.circular(baseH * 0.6),
          bottomRight: Radius.circular(baseH * 0.6),
        );
        canvas.drawRRect(baseRRect, Paint()..color = const Color(0xFFCBD5E1));
        canvas.drawRRect(
          baseRRect,
          Paint()
            ..color = const Color(0xFF64748B)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.0,
        );
        // Center thumb notch
        final notchW = (rect.width * 0.14).clamp(24.0, 64.0);
        canvas.drawRRect(
          RRect.fromRectAndCorners(
            Rect.fromLTWH(
              rect.center.dx - notchW / 2,
              baseRect.top,
              notchW,
              baseH * 0.38,
            ),
            bottomLeft: const Radius.circular(4),
            bottomRight: const Radius.circular(4),
          ),
          Paint()..color = const Color(0xFF94A3B8),
        );
      case ImageMockupFrame.browser:
        canvas.drawRRect(
          spec.outerShell,
          Paint()..color = const Color(0xFF1E2430),
        );
        canvas.drawRRect(
          spec.outerShell,
          Paint()
            ..color = const Color(0xFF334155)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2,
        );
      case ImageMockupFrame.polaroid:
        canvas.drawRRect(
          spec.outerShell,
          Paint()..color = const Color(0xFFFAF9F6),
        );
        canvas.drawRRect(
          spec.outerShell,
          Paint()
            ..color = const Color(0xFFD6D3D1)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.0,
        );
      case ImageMockupFrame.printCard:
        canvas.drawRRect(
          spec.outerShell,
          Paint()..color = const Color(0xFFF8FAFC),
        );
        canvas.drawRRect(
          spec.outerShell,
          Paint()
            ..color = const Color(0xFFCBD5E1)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2,
        );
      case ImageMockupFrame.none:
        break;
    }
  }

  static void _paintImageMockupForeground(
    Canvas canvas,
    ImageMockupFrame frame,
    Rect rect,
    ({RRect outerShell, Rect contentRect, double contentCornerRadius}) spec,
  ) {
    switch (frame) {
      case ImageMockupFrame.phone:
        // Dynamic Island pill at top of screen
        final pillW = (spec.contentRect.width * 0.28).clamp(24.0, 74.0);
        final pillH = (spec.contentRect.height * 0.032).clamp(6.0, 14.0);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset(
                spec.contentRect.center.dx,
                spec.contentRect.top + pillH * 1.15,
              ),
              width: pillW,
              height: pillH,
            ),
            Radius.circular(pillH / 2),
          ),
          Paint()..color = const Color(0xFF090B10),
        );
        // Bottom home indicator bar
        final barW = (spec.contentRect.width * 0.34).clamp(28.0, 96.0);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset(
                spec.contentRect.center.dx,
                spec.contentRect.bottom - 7.0,
              ),
              width: barW,
              height: 3.5,
            ),
            const Radius.circular(2),
          ),
          Paint()..color = Colors.white.withValues(alpha: 0.72),
        );
      case ImageMockupFrame.laptop:
        // Subtle webcam dot centered in top lid bezel
        final camY = (spec.outerShell.top + spec.contentRect.top) / 2;
        canvas.drawCircle(
          Offset(spec.outerShell.center.dx, camY),
          2.2,
          Paint()..color = const Color(0xFF64748B),
        );
      case ImageMockupFrame.browser:
        final barH = spec.contentRect.top - rect.top;
        final dotY = rect.top + barH / 2;
        const dotColors = [
          Color(0xFFEF4444),
          Color(0xFFF59E0B),
          Color(0xFF22C55E),
        ];
        for (var i = 0; i < dotColors.length; i++) {
          canvas.drawCircle(
            Offset(rect.left + 14.0 + i * 13.0, dotY),
            3.8,
            Paint()..color = dotColors[i],
          );
        }
        // Address bar pill
        final urlW = max(24.0, rect.width * 0.45);
        final urlH = (barH * 0.52).clamp(10.0, 18.0);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset(rect.center.dx, dotY),
              width: urlW,
              height: urlH,
            ),
            Radius.circular(urlH / 2),
          ),
          Paint()..color = const Color(0xFF0F172A),
        );
        // Divider under browser chrome bar
        canvas.drawLine(
          Offset(rect.left, spec.contentRect.top),
          Offset(rect.right, spec.contentRect.top),
          Paint()
            ..color = const Color(0xFF334155)
            ..strokeWidth = 1.0,
        );
      case ImageMockupFrame.polaroid:
        // Subtle recessed inner photo border
        canvas.drawRect(
          spec.contentRect,
          Paint()
            ..color = const Color(0xFFE7E5E4)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.0,
        );
      case ImageMockupFrame.printCard:
        // Crisp inner bevel frame + subtle corner registration ticks
        canvas.drawRect(
          spec.contentRect,
          Paint()
            ..color = const Color(0xFF94A3B8)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.8,
        );
        final tick = Paint()
          ..color = const Color(0xFF94A3B8)
          ..strokeWidth = 0.8;
        const t = 5.0;
        const gap = 3.0;
        // Top-left & bottom-right subtle print registration accents
        canvas.drawLine(
          Offset(rect.left + gap, rect.top + gap + t),
          Offset(rect.left + gap, rect.top + gap),
          tick,
        );
        canvas.drawLine(
          Offset(rect.left + gap, rect.top + gap),
          Offset(rect.left + gap + t, rect.top + gap),
          tick,
        );
        canvas.drawLine(
          Offset(rect.right - gap, rect.bottom - gap - t),
          Offset(rect.right - gap, rect.bottom - gap),
          tick,
        );
        canvas.drawLine(
          Offset(rect.right - gap, rect.bottom - gap),
          Offset(rect.right - gap - t, rect.bottom - gap),
          tick,
        );
      case ImageMockupFrame.none:
        break;
    }
  }

  static Rect _imageCropRect(ImagePayload payload, ui.Image image) {
    final sourceWidth = image.width.toDouble();
    final sourceHeight = image.height.toDouble();
    final selection = ImageCropSelection(
      x: payload.cropX,
      y: payload.cropY,
      width: payload.cropWidth,
      height: payload.cropHeight,
    ).normalized;
    final left = (selection.x * sourceWidth)
        .clamp(0.0, max(0.0, sourceWidth - 1.0))
        .toDouble();
    final top = (selection.y * sourceHeight)
        .clamp(0.0, max(0.0, sourceHeight - 1.0))
        .toDouble();
    final width = (selection.width * sourceWidth)
        .clamp(1.0, max(1.0, sourceWidth - left))
        .toDouble();
    final height = (selection.height * sourceHeight)
        .clamp(1.0, max(1.0, sourceHeight - top))
        .toDouble();
    return Rect.fromLTWH(left, top, width, height);
  }

  static Rect _applyBoxFit(
    String fit,
    Size inputSize,
    Size outputSize, {
    double focalPointX = 0.5,
    double focalPointY = 0.5,
  }) {
    if (inputSize.width <= 0 ||
        inputSize.height <= 0 ||
        outputSize.width <= 0 ||
        outputSize.height <= 0) {
      return Rect.fromLTWH(0, 0, outputSize.width, outputSize.height);
    }

    final double srcW = inputSize.width;
    final double srcH = inputSize.height;
    final double dstW = outputSize.width;
    final double dstH = outputSize.height;
    final focalX = focalPointX.clamp(0.0, 1.0).toDouble();
    final focalY = focalPointY.clamp(0.0, 1.0).toDouble();

    switch (fit) {
      case 'contain':
        final double scale = min(dstW / srcW, dstH / srcH);
        final double w = srcW * scale;
        final double h = srcH * scale;
        return Rect.fromLTWH((dstW - w) * focalX, (dstH - h) * focalY, w, h);

      case 'fitWidth':
        final double scale = dstW / srcW;
        final double w = dstW;
        final double h = srcH * scale;
        return Rect.fromLTWH(0, (dstH - h) * focalY, w, h);

      case 'fitHeight':
        final double scale = dstH / srcH;
        final double w = srcW * scale;
        final double h = dstH;
        return Rect.fromLTWH((dstW - w) * focalX, 0, w, h);

      case 'fill':
        return Rect.fromLTWH(0, 0, dstW, dstH);

      case 'cover':
      default:
        final double scale = max(dstW / srcW, dstH / srcH);
        final double w = srcW * scale;
        final double h = srcH * scale;
        return Rect.fromLTWH((dstW - w) * focalX, (dstH - h) * focalY, w, h);
    }
  }

  static List<double>? _calculateColorFilterMatrix(ImagePayload p) {
    final presetAdjustments = ImageFilterPresetCatalog.adjustmentsFor(
      p.filterPresetId,
    );
    final enabledAdjustments = <ImageAdjustment>[
      for (final adjustment in presetAdjustments)
        if (adjustment.enabled && adjustment.type != ImageAdjustmentType.blur)
          adjustment,
      for (final adjustment in p.adjustments)
        if (adjustment.enabled && adjustment.type != ImageAdjustmentType.blur)
          adjustment,
    ];
    if (!p.grayscale &&
        !p.sepia &&
        !p.invert &&
        p.brightness == 0.0 &&
        p.contrast == 1.0 &&
        enabledAdjustments.isEmpty) {
      return null;
    }

    // Base identity matrix with brightness & contrast
    // c' = (c - 0.5) * contrast + 0.5 + brightness * 255
    final double c = p.contrast;
    final double b = (p.brightness * 255.0) + (1.0 - c) * 128.0;

    List<double> matrix = [
      c,
      0,
      0,
      0,
      b,
      0,
      c,
      0,
      0,
      b,
      0,
      0,
      c,
      0,
      b,
      0,
      0,
      0,
      1,
      0,
    ];

    if (p.grayscale) {
      matrix = _multiplyMatrices(matrix, const [
        0.2126,
        0.7152,
        0.0722,
        0,
        0,
        0.2126,
        0.7152,
        0.0722,
        0,
        0,
        0.2126,
        0.7152,
        0.0722,
        0,
        0,
        0,
        0,
        0,
        1,
        0,
      ]);
    }

    if (p.sepia) {
      matrix = _multiplyMatrices(matrix, const [
        0.393,
        0.769,
        0.189,
        0,
        0,
        0.349,
        0.686,
        0.168,
        0,
        0,
        0.272,
        0.534,
        0.131,
        0,
        0,
        0,
        0,
        0,
        1,
        0,
      ]);
    }

    if (p.invert) {
      matrix = _multiplyMatrices(matrix, const [
        -1,
        0,
        0,
        0,
        255,
        0,
        -1,
        0,
        0,
        255,
        0,
        0,
        -1,
        0,
        255,
        0,
        0,
        0,
        1,
        0,
      ]);
    }

    for (final adjustment in enabledAdjustments) {
      final adjustmentMatrix = _adjustmentColorFilterMatrix(adjustment);
      if (adjustmentMatrix != null) {
        matrix = _multiplyMatrices(matrix, adjustmentMatrix);
      }
    }

    return matrix;
  }

  static double _effectiveBlur(ImagePayload payload) {
    var blur = payload.blur;
    for (final adjustment in ImageFilterPresetCatalog.adjustmentsFor(
      payload.filterPresetId,
    )) {
      if (adjustment.enabled && adjustment.type == ImageAdjustmentType.blur) {
        blur += max(0.0, adjustment.amount);
      }
    }
    for (final adjustment in payload.adjustments) {
      if (adjustment.enabled && adjustment.type == ImageAdjustmentType.blur) {
        blur += max(0.0, adjustment.amount);
      }
    }
    return blur;
  }

  static List<double>? _adjustmentColorFilterMatrix(
    ImageAdjustment adjustment,
  ) {
    final amount = adjustment.amount;
    switch (adjustment.type) {
      case ImageAdjustmentType.brightness:
        return [
          1,
          0,
          0,
          0,
          amount * 255,
          0,
          1,
          0,
          0,
          amount * 255,
          0,
          0,
          1,
          0,
          amount * 255,
          0,
          0,
          0,
          1,
          0,
        ];
      case ImageAdjustmentType.contrast:
        final contrast = amount.clamp(0.0, 4.0).toDouble();
        final offset = (1.0 - contrast) * 128.0;
        return [
          contrast,
          0,
          0,
          0,
          offset,
          0,
          contrast,
          0,
          0,
          offset,
          0,
          0,
          contrast,
          0,
          offset,
          0,
          0,
          0,
          1,
          0,
        ];
      case ImageAdjustmentType.saturation:
        final saturation = amount.clamp(0.0, 4.0).toDouble();
        final inverse = 1.0 - saturation;
        final red = 0.2126 * inverse;
        final green = 0.7152 * inverse;
        final blue = 0.0722 * inverse;
        return [
          red + saturation,
          green,
          blue,
          0,
          0,
          red,
          green + saturation,
          blue,
          0,
          0,
          red,
          green,
          blue + saturation,
          0,
          0,
          0,
          0,
          0,
          1,
          0,
        ];
      case ImageAdjustmentType.exposure:
        final factor = pow(2.0, amount).toDouble();
        return [
          factor,
          0,
          0,
          0,
          0,
          0,
          factor,
          0,
          0,
          0,
          0,
          0,
          factor,
          0,
          0,
          0,
          0,
          0,
          1,
          0,
        ];
      case ImageAdjustmentType.temperature:
        final shift = amount.clamp(-1.0, 1.0).toDouble() * 64.0;
        return [
          1,
          0,
          0,
          0,
          shift,
          0,
          1,
          0,
          0,
          0,
          0,
          0,
          1,
          0,
          -shift,
          0,
          0,
          0,
          1,
          0,
        ];
      case ImageAdjustmentType.highlights:
      case ImageAdjustmentType.shadows:
        final lift = amount.clamp(-1.0, 1.0).toDouble() * 80.0;
        return [
          1,
          0,
          0,
          0,
          lift,
          0,
          1,
          0,
          0,
          lift,
          0,
          0,
          1,
          0,
          lift,
          0,
          0,
          0,
          1,
          0,
        ];
      case ImageAdjustmentType.grayscale:
        final strength = amount.clamp(0.0, 1.0).toDouble();
        final inverse = 1.0 - strength;
        return [
          0.2126 * strength + inverse,
          0.7152 * strength,
          0.0722 * strength,
          0,
          0,
          0.2126 * strength,
          0.7152 * strength + inverse,
          0.0722 * strength,
          0,
          0,
          0.2126 * strength,
          0.7152 * strength,
          0.0722 * strength + inverse,
          0,
          0,
          0,
          0,
          0,
          1,
          0,
        ];
      case ImageAdjustmentType.sepia:
        final strength = amount.clamp(0.0, 1.0).toDouble();
        final inverse = 1.0 - strength;
        return [
          0.393 * strength + inverse,
          0.769 * strength,
          0.189 * strength,
          0,
          0,
          0.349 * strength,
          0.686 * strength + inverse,
          0.168 * strength,
          0,
          0,
          0.272 * strength,
          0.534 * strength,
          0.131 * strength + inverse,
          0,
          0,
          0,
          0,
          0,
          1,
          0,
        ];
      case ImageAdjustmentType.invert:
        final strength = amount.clamp(0.0, 1.0).toDouble();
        return [
          1 - 2 * strength,
          0,
          0,
          0,
          255 * strength,
          0,
          1 - 2 * strength,
          0,
          0,
          255 * strength,
          0,
          0,
          1 - 2 * strength,
          0,
          255 * strength,
          0,
          0,
          0,
          1,
          0,
        ];
      case ImageAdjustmentType.opacity:
        final opacity = amount.clamp(0.0, 1.0).toDouble();
        return [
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
          opacity,
          0,
        ];
      case ImageAdjustmentType.hue:
        return MediaColorFilterBuilder.hueRotateMatrix(amount);
      case ImageAdjustmentType.sharpness:
        return MediaColorFilterBuilder.sharpnessMatrix(amount);
      case ImageAdjustmentType.vignette:
        return null;
      case ImageAdjustmentType.blur:
        return null;
    }
  }

  static List<double> _maskColorFilterMatrix(
    ImageMaskMode mode,
    double opacity,
  ) {
    final alpha = opacity.clamp(0.0, 1.0).toDouble();
    switch (mode) {
      case ImageMaskMode.alpha:
        return [1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, alpha, 0];
      case ImageMaskMode.luminance:
        return [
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
          0.2126 * alpha,
          0.7152 * alpha,
          0.0722 * alpha,
          0,
          0,
        ];
      case ImageMaskMode.invertedLuminance:
        return [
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
          -0.2126 * alpha,
          -0.7152 * alpha,
          -0.0722 * alpha,
          0,
          255 * alpha,
        ];
    }
  }

  static List<double> _multiplyMatrices(List<double> m1, List<double> m2) {
    final result = List<double>.filled(20, 0.0);
    for (int row = 0; row < 4; row++) {
      for (int col = 0; col < 4; col++) {
        double sum = 0.0;
        for (int k = 0; k < 4; k++) {
          sum += m1[row * 5 + k] * m2[k * 5 + col];
        }
        result[row * 5 + col] = sum;
      }
      // Offset addition
      result[row * 5 + 4] =
          m1[row * 5 + 0] * m2[4] +
          m1[row * 5 + 1] * m2[9] +
          m1[row * 5 + 2] * m2[14] +
          m1[row * 5 + 3] * m2[19] +
          m1[row * 5 + 4];
    }
    return result;
  }

  // -------------------------------------------------------------
  // INFINITE BOARD - CONTENT NODES RENDERERS
  // -------------------------------------------------------------

  static Color _getFileTypeBadgeColor(String ext) {
    final clean = ext.replaceAll('.', '').toLowerCase();
    switch (clean) {
      case 'pdf':
        return const Color(0xFFEF4444); // Red
      case 'doc':
      case 'docx':
      case 'txt':
      case 'rtf':
      case 'odt':
        return const Color(0xFF3B82F6); // Blue
      case 'xls':
      case 'xlsx':
      case 'csv':
      case 'numbers':
        return const Color(0xFF10B981); // Green
      case 'ppt':
      case 'pptx':
      case 'keynote':
        return const Color(0xFFF97316); // Orange
      case 'zip':
      case 'rar':
      case '7z':
      case 'tar':
      case 'gz':
        return const Color(0xFFA855F7); // Purple
      case 'json':
      case 'xml':
      case 'yaml':
      case 'yml':
      case 'html':
      case 'css':
      case 'js':
      case 'ts':
      case 'dart':
      case 'py':
      case 'cpp':
      case 'c':
      case 'java':
        return const Color(0xFF06B6D4); // Cyan
      case 'mp3':
      case 'wav':
      case 'ogg':
      case 'm4a':
      case 'flac':
        return const Color(0xFFEC4899); // Pink
      case 'mp4':
      case 'mov':
      case 'avi':
      case 'mkv':
      case 'webm':
        return const Color(0xFFE11D48); // Rose
      case 'fig':
      case 'sketch':
      case 'psd':
      case 'ai':
        return const Color(0xFF8B5CF6); // Indigo
      default:
        return const Color(0xFF6B7280); // Gray
    }
  }

  static void _paintFileCard(
    Canvas canvas,
    CanvasNode node, {
    CanvasRenderTokens renderTokens = CanvasRenderTokens.dark,
  }) {
    final payload = node.payload as FilePayload;
    final rect = Rect.fromLTWH(0, 0, node.width, node.height);
    final isDarkCard = payload.backgroundColor.computeLuminance() < 0.45;
    final titleColor = isDarkCard
        ? const Color(0xFFF3F4F6)
        : const Color(0xFF0F172A);
    final descColor = isDarkCard
        ? const Color(0xFFD1D5DB)
        : const Color(0xFF334155);
    final sizeColor = isDarkCard
        ? const Color(0xFFCBD5E1)
        : const Color(0xFF475569);

    // Physical document jacket folder chassis with beveled tab.
    SkeuomorphicCardPainter.paintMachinedChassis(
      canvas,
      rect,
      radius: max(8.0, payload.cornerRadius),
      baseColor: payload.backgroundColor,
      isDark: isDarkCard,
      rimTint: payload.borderWidth > 0 ? payload.borderColor : null,
    );

    // Badge color
    final badgeColor =
        payload.customBadgeColor ??
        _getFileTypeBadgeColor(payload.fileExtension);
    final badgeH = min(44.0, max(28.0, node.height - 24));
    final badgeW = badgeH;
    const badgeMargin = 12.0;

    final badgeBox = Rect.fromLTWH(
      badgeMargin,
      (node.height - badgeH) / 2,
      badgeW,
      badgeH,
    );
    SkeuomorphicCardPainter.paintRaisedKeycap(
      canvas,
      badgeBox,
      radius: max(5.0, payload.cornerRadius / 2),
      color: badgeColor,
      skirtHeight: 2.2,
    );

    // Badge Text (Extension)
    String extText = payload.fileExtension.toUpperCase().replaceAll('.', '');
    if (extText.length > 5) extText = extText.substring(0, 5);
    final badgeFgColor = badgeColor.computeLuminance() > 0.5
        ? const Color(0xFF0F172A)
        : Colors.white;
    final extSpan = TextSpan(
      text: extText.isEmpty ? 'FILE' : extText,
      style: TextStyle(
        color: badgeFgColor,
        fontSize: badgeW > 36 ? 11 : 9,
        fontWeight: FontWeight.bold,
        letterSpacing: 0.5,
      ),
    );
    final extPainter = TextPainter(
      text: extSpan,
      textDirection: TextDirection.ltr,
    )..layout();
    extPainter.paint(
      canvas,
      Offset(
        badgeMargin + (badgeW - extPainter.width) / 2,
        (node.height - extPainter.height) / 2,
      ),
    );

    final leftOffset = badgeMargin + badgeW + 12;
    final textMaxWidth = max(20.0, node.width - leftOffset - 16);

    final hasDesc =
        payload.description != null && payload.description!.trim().isNotEmpty;

    // File name
    final nameSpan = TextSpan(
      text: payload.fileName,
      style: TextStyle(
        color: titleColor,
        fontSize: 13,
        fontWeight: FontWeight.w600,
      ),
    );
    final namePainter = TextPainter(
      text: nameSpan,
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '..',
    )..layout(maxWidth: textMaxWidth);

    if (node.height >= 75 && hasDesc) {
      namePainter.paint(canvas, Offset(leftOffset, 12));

      final descSpan = TextSpan(
        text: payload.description!,
        style: TextStyle(color: descColor, fontSize: 10),
      );
      final descPainter = TextPainter(
        text: descSpan,
        textDirection: TextDirection.ltr,
        maxLines: 1,
        ellipsis: '..',
      )..layout(maxWidth: textMaxWidth);
      descPainter.paint(canvas, Offset(leftOffset, 30));

      final sizeSpan = TextSpan(
        text: payload.fileSizeText,
        style: TextStyle(color: sizeColor, fontSize: 10),
      );
      final sizePainter = TextPainter(
        text: sizeSpan,
        textDirection: TextDirection.ltr,
      )..layout();
      sizePainter.paint(canvas, Offset(leftOffset, 46));
    } else {
      namePainter.paint(
        canvas,
        Offset(leftOffset, max(8.0, (node.height / 2) - 18)),
      );

      final sizeSpan = TextSpan(
        text: payload.fileSizeText,
        style: TextStyle(color: sizeColor, fontSize: 11),
      );
      final sizePainter = TextPainter(
        text: sizeSpan,
        textDirection: TextDirection.ltr,
      )..layout();
      sizePainter.paint(
        canvas,
        Offset(leftOffset, max(26.0, (node.height / 2) + 2)),
      );
    }
  }

  static void _paintModel3D(Canvas canvas, CanvasNode node) {
    final payload = node.payload is Model3DPayload
        ? node.payload as Model3DPayload
        : Model3DPayload();
    final rect = Rect.fromLTWH(0, 0, node.width, node.height);
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(8));

    canvas.drawRRect(rrect, Paint()..color = const Color(0xFF172033));
    canvas.drawRRect(
      rrect,
      Paint()
        ..color = const Color(0xFF38BDF8).withValues(alpha: 0.65)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );

    canvas.save();
    canvas.clipRRect(rrect);
    final gridPaint = Paint()
      ..color = const Color(0xFF334155).withValues(alpha: 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (double x = 0; x < node.width; x += 28) {
      canvas.drawLine(Offset(x, 0), Offset(x, node.height), gridPaint);
    }
    for (double y = 0; y < node.height; y += 28) {
      canvas.drawLine(Offset(0, y), Offset(node.width, y), gridPaint);
    }
    canvas.restore();

    final center = Offset(node.width / 2, node.height / 2 - 8);
    final cube = Path()
      ..moveTo(center.dx, center.dy - 38)
      ..lineTo(center.dx + 34, center.dy - 18)
      ..lineTo(center.dx + 34, center.dy + 20)
      ..lineTo(center.dx, center.dy + 40)
      ..lineTo(center.dx - 34, center.dy + 20)
      ..lineTo(center.dx - 34, center.dy - 18)
      ..close();
    canvas.drawPath(cube, Paint()..color = const Color(0xFF0EA5E9));
    canvas.drawLine(
      Offset(center.dx, center.dy - 38),
      Offset(center.dx, center.dy + 40),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.75)
        ..strokeWidth = 1.2,
    );
    canvas.drawLine(
      Offset(center.dx - 34, center.dy - 18),
      Offset(center.dx, center.dy),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.75)
        ..strokeWidth = 1.2,
    );
    canvas.drawLine(
      Offset(center.dx + 34, center.dy - 18),
      Offset(center.dx, center.dy),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.75)
        ..strokeWidth = 1.2,
    );

    final title = TextPainter(
      text: TextSpan(
        text: payload.displayName,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: max(24, node.width - 24));
    title.paint(canvas, Offset(12, max(8, node.height - 34)));

    final subtitle = TextPainter(
      text: TextSpan(
        text: payload.sourceError?.trim().isNotEmpty == true
            ? 'Interactive preview unavailable'
            : 'GLB • ${payload.fileSizeText}',
        style: TextStyle(
          color: payload.sourceError?.trim().isNotEmpty == true
              ? const Color(0xFFFBBF24)
              : const Color(0xFFBAE6FD),
          fontSize: 10,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: max(24, node.width - 24));
    subtitle.paint(canvas, Offset(12, max(8, node.height - 18)));
  }

  static void _paintLinkCard(
    Canvas canvas,
    CanvasNode node, {
    CanvasRenderTokens renderTokens = CanvasRenderTokens.dark,
    StackiStyle? stackiStyle,
  }) {
    final payload = node.payload as LinkPayload;
    final style = stackiStyle ?? StackiStylePainter.styleOf(node);
    final isWebControl =
        style.backgroundColor != null ||
        style.textColor != null ||
        style.fontSizeCss != null ||
        style.fontWeight != null ||
        style.textDecoration != StackiTextDecorationMode.none ||
        ((payload.url.isEmpty || payload.url == '#') &&
            (payload.description == null || payload.description!.isEmpty));
    if (isWebControl) {
      final hasFill =
          style.backgroundColor != null && style.backgroundColor!.a > 0;
      final labelColor =
          style.textColor ??
          (hasFill
              ? (style.backgroundColor!.computeLuminance() > 0.5
                    ? const Color(0xFF0F172A)
                    : Colors.white)
              : renderTokens.text);
      final rawWeight = style.fontWeight ?? (hasFill ? 600 : 500);
      final fontWeight =
          FontWeight.values.where((w) => w.value == rawWeight).firstOrNull ??
          FontWeight.w600;
      final decoration = switch (style.textDecoration) {
        StackiTextDecorationMode.underline => TextDecoration.underline,
        StackiTextDecorationMode.strikethrough => TextDecoration.lineThrough,
        StackiTextDecorationMode.overline => TextDecoration.overline,
        StackiTextDecorationMode.none => null,
      };
      final textAlign = hasFill && style.textAlign == StackiTextAlignMode.left
          ? TextAlign.center
          : switch (style.textAlign) {
              StackiTextAlignMode.center => TextAlign.center,
              StackiTextAlignMode.right => TextAlign.right,
              StackiTextAlignMode.justify => TextAlign.justify,
              StackiTextAlignMode.left => TextAlign.left,
            };
      final textPainter =
          TextPainter(
            text: TextSpan(
              text: payload.title.isEmpty ? 'Link' : payload.title,
              style: TextStyle(
                color: labelColor,
                fontSize: style.fontSizeCss ?? (hasFill ? 14.0 : 15.0),
                fontWeight: fontWeight,
                fontFamily: style.fontFamilyCss,
                decoration: decoration,
                decorationColor: labelColor,
              ),
            ),
            textDirection: TextDirection.ltr,
            textAlign: textAlign,
            maxLines: 2,
            ellipsis: '..',
          )..layout(
            minWidth: max(10, node.width - 24),
            maxWidth: max(10, node.width - 24),
          );
      final dy = ((node.height - textPainter.height) / 2).clamp(
        4.0,
        node.height,
      );
      textPainter.paint(canvas, Offset(12, dy));
      return;
    }

    final rect = Rect.fromLTWH(0, 0, node.width, node.height);
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(6));
    final cardBg = style.backgroundColor ?? renderTokens.cardSurface;
    final primaryInk = ensureWcagTextContrast(renderTokens.text, cardBg);
    final mutedInk = ensureWcagTextContrast(
      renderTokens.textMuted,
      cardBg,
      darkFallback: const Color(0xFF475569),
      lightFallback: const Color(0xFFCBD5E1),
    );

    final isDarkCard = cardBg.computeLuminance() < 0.45;
    if (style.backgroundColor == null) {
      SkeuomorphicCardPainter.paintMachinedChassis(
        canvas,
        rect,
        radius: 10.0,
        baseColor: cardBg,
        isDark: isDarkCard,
        rimTint: renderTokens.panelBorder,
      );
    } else {
      canvas.drawRRect(rrect, Paint()..color = cardBg);
      canvas.drawRRect(
        rrect,
        Paint()
          ..color = renderTokens.panelBorder
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
      );
    }
    if (node.width >= 90 && node.height >= 48) {
      SkeuomorphicCardPainter.paintBrassGrommet(
        canvas,
        Offset(node.width - 15, 15),
        5.0,
        renderTokens.canvas,
      );
    }

    // Title
    final titleSpan = TextSpan(
      text: '🔗 ${payload.title}',
      style: TextStyle(
        color: primaryInk,
        fontSize: 13,
        fontWeight: FontWeight.bold,
      ),
    );
    final titlePainter = TextPainter(
      text: titleSpan,
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '..',
    )..layout(maxWidth: max(10, node.width - 24));
    titlePainter.paint(canvas, const Offset(12, 12));

    // URL
    final urlSpan = TextSpan(
      text: payload.url,
      style: TextStyle(
        color: mutedInk,
        fontSize: 11,
        decoration: TextDecoration.underline,
      ),
    );
    final urlPainter = TextPainter(
      text: urlSpan,
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '..',
    )..layout(maxWidth: max(10, node.width - 24));
    urlPainter.paint(canvas, const Offset(12, 32));

    // Description
    if (payload.description != null &&
        payload.description!.isNotEmpty &&
        node.height > 65) {
      final descSpan = TextSpan(
        text: payload.description!,
        style: TextStyle(color: primaryInk, fontSize: 11),
      );
      final descPainter = TextPainter(
        text: descSpan,
        textDirection: TextDirection.ltr,
        maxLines: 2,
        ellipsis: '..',
      )..layout(maxWidth: max(10, node.width - 24));
      descPainter.paint(canvas, const Offset(12, 52));
    }
  }

  static void _paintVideoCard(
    Canvas canvas,
    CanvasNode node, {
    required CanvasImageCache imageCache,
  }) {
    final payload = node.payload as VideoPayload;
    final rect = Rect.fromLTWH(0, 0, node.width, node.height);
    final outerRRect = RRect.fromRectAndRadius(
      rect,
      Radius.circular(payload.cornerRadius),
    );
    if (payload.hasShadow && payload.shadowBlur > 0) {
      canvas.drawRRect(
        outerRRect.shift(Offset(payload.shadowOffsetX, payload.shadowOffsetY)),
        Paint()
          ..color = payload.shadowColor
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, payload.shadowBlur),
      );
    }

    final Rect screenWell;
    final RRect rrect;
    if (payload.frameless) {
      screenWell = rect;
      rrect = outerRRect;
      canvas.drawRRect(rrect, Paint()..color = const Color(0xFF090F1A));
    } else {
      // Machined cinema monitor bezel with recessed glass screen well.
      SkeuomorphicCardPainter.paintMachinedChassis(
        canvas,
        rect,
        radius: payload.cornerRadius,
        baseColor: const Color(0xFF1E293B),
        isDark: true,
        drawScrews: true,
        screwInset: 7.5,
        screwRadius: 2.3,
      );
      screenWell = rect.deflate(6.0);
      rrect = RRect.fromRectAndRadius(
        screenWell,
        Radius.circular(max(0.0, payload.cornerRadius - 6.0)),
      );
      SkeuomorphicCardPainter.paintRecessedWell(
        canvas,
        screenWell,
        radius: max(0.0, payload.cornerRadius - 6.0),
        fillColor: const Color(0xFF090F1A),
        isDark: true,
      );
    }

    ui.Image? poster;
    final posterKey =
        payload.posterArtifactReference ??
        payload.posterStoragePath ??
        payload.posterPath ??
        payload.posterUrl;
    if (posterKey != null && posterKey.isNotEmpty) {
      poster = imageCache.getImage(posterKey);
      if (poster == null) {
        imageCache.requestImage(
          storagePath: payload.posterStoragePath,
          localPath: payload.posterPath,
          url: payload.posterUrl,
          imageArtifactReference: payload.posterArtifactReference,
        );
      }
    } else {
      poster = imageCache.getVideoThumbnail(payload);
      if (poster == null) {
        imageCache.requestVideoThumbnail(payload);
      }
    }
    if (poster != null) {
      canvas.save();
      canvas.clipRRect(rrect);
      if (payload.flipHorizontal || payload.flipVertical) {
        canvas.translate(screenWell.center.dx, screenWell.center.dy);
        canvas.scale(
          payload.flipHorizontal ? -1.0 : 1.0,
          payload.flipVertical ? -1.0 : 1.0,
        );
        canvas.translate(-screenWell.center.dx, -screenWell.center.dy);
      }
      final src = Rect.fromLTWH(
        0,
        0,
        poster.width.toDouble(),
        poster.height.toDouble(),
      );
      final dst = _applyBoxFit(
        payload.fit,
        src.size,
        screenWell.size,
      ).shift(screenWell.topLeft);
      final posterPaint = Paint();
      final gradingMatrix = MediaColorFilterBuilder.buildMatrix(
        payload.grading,
      );
      if (gradingMatrix != null) {
        posterPaint.colorFilter = ColorFilter.matrix(gradingMatrix);
      }
      if (payload.grading.blur > 0.01) {
        final sigma = payload.grading.blur / 2.0;
        posterPaint.imageFilter = ui.ImageFilter.blur(
          sigmaX: sigma,
          sigmaY: sigma,
        );
      }
      canvas.drawImageRect(poster, src, dst, posterPaint);
      MediaColorFilterBuilder.paintOverlays(
        canvas,
        screenWell,
        payload.grading,
        clipRRect: rrect,
      );
      canvas.restore();
    }

    if (payload.borderWidth > 0) {
      canvas.drawRRect(
        outerRRect,
        Paint()
          ..color = payload.borderColor ?? const Color(0xFF64748B)
          ..style = PaintingStyle.stroke
          ..strokeWidth = payload.borderWidth,
      );
    }

    if (payload.sourceError != null && payload.sourceError!.isNotEmpty) {
      final errorPainter = TextPainter(
        text: TextSpan(
          text: payload.sourceError,
          style: const TextStyle(color: Color(0xFFFCA5A5), fontSize: 11),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 2,
        ellipsis: '…',
      )..layout(maxWidth: max(10, node.width - 32));
      errorPainter.paint(
        canvas,
        Offset(16, node.height / 2 - errorPainter.height / 2),
      );
    }

    if (payload.caption != null &&
        payload.caption!.trim().isNotEmpty &&
        !payload.showDescription) {
      final descriptionPainter = TextPainter(
        text: TextSpan(
          text: payload.caption!.trim(),
          style: const TextStyle(color: Color(0xFFE2E8F0), fontSize: 10),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 2,
        ellipsis: '…',
      )..layout(maxWidth: max(10, node.width - 16));
      final descriptionTop = max(8.0, node.height - 54.0);
      canvas.drawRect(
        Rect.fromLTWH(0, descriptionTop - 4, node.width, 24),
        Paint()..color = Colors.black54,
      );
      descriptionPainter.paint(canvas, Offset(8, descriptionTop));
    }

    // Title and Duration bottom bar
    final barRect = Rect.fromLTWH(0, node.height - 30, node.width, 30);
    canvas.drawRect(barRect, Paint()..color = Colors.black45);

    final titleSpan = TextSpan(
      text: '▶ ${payload.title}',
      style: const TextStyle(
        color: Colors.white,
        fontSize: 11,
        fontWeight: FontWeight.bold,
      ),
    );
    final titlePainter = TextPainter(
      text: titleSpan,
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: max(10, node.width - 60));
    titlePainter.paint(canvas, Offset(8, node.height - 22));

    final durSpan = TextSpan(
      text: payload.durationText,
      style: const TextStyle(
        color: Color(0xFFF97316),
        fontSize: 10,
        fontWeight: FontWeight.bold,
      ),
    );
    final durPainter = TextPainter(
      text: durSpan,
      textDirection: TextDirection.ltr,
    )..layout();
    durPainter.paint(
      canvas,
      Offset(node.width - durPainter.width - 8, node.height - 22),
    );
  }

  static void _paintAudioCard(Canvas canvas, CanvasNode node) {
    final payload = node.payload as AudioPayload;
    final rect = Rect.fromLTWH(0, 0, node.width, node.height);
    final bgColor = payload.backgroundColor ?? const Color(0xFF1E222A);
    final accent = payload.accentColor ?? const Color(0xFF10B981);
    final waveColor = payload.waveformColor ?? accent;
    final textColor = payload.textColor ?? const Color(0xFFF1F5F9);
    final rrect = RRect.fromRectAndRadius(
      rect,
      Radius.circular(payload.cornerRadius),
    );
    if (payload.hasShadow) {
      canvas.drawRRect(
        rrect.shift(const Offset(0, 4)),
        Paint()
          ..color = const Color(0x66000000)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12),
      );
    }
    if (payload.frameless) {
      canvas.drawRRect(rrect, Paint()..color = bgColor);
    } else {
      SkeuomorphicCardPainter.paintMachinedChassis(
        canvas,
        rect,
        radius: payload.cornerRadius,
        baseColor: bgColor,
        isDark: bgColor.computeLuminance() < 0.45,
        drawScrews: true,
        screwInset: 8.0,
        screwRadius: 2.5,
        rimTint: accent.withValues(alpha: 0.45),
      );
    }
    if (payload.borderWidth > 0) {
      canvas.drawRRect(
        rrect,
        Paint()
          ..color = payload.borderColor ?? accent
          ..style = PaintingStyle.stroke
          ..strokeWidth = payload.borderWidth,
      );
    }

    const barCount = 14;
    final startX = max(14.0, node.width - (barCount * 7.0) - 20.0);
    final wellRect = Rect.fromLTWH(
      max(10.0, startX - 6.0),
      10.0,
      max(20.0, node.width - max(10.0, startX - 6.0) - 12.0),
      max(18.0, node.height - 20.0),
    );
    SkeuomorphicCardPainter.paintRecessedWell(
      canvas,
      wellRect,
      radius: 8.0,
      fillColor: const Color(0xFF0A0F18),
      isDark: true,
    );

    // Illuminated VU LED waveform bars inside recessed glass bay.
    for (int i = 0; i < barCount; i++) {
      final h = (sin(i * 0.8) * 10 + 14).clamp(6.0, wellRect.height - 10);
      final bx = startX + i * 7.0;
      if (bx + 4 > wellRect.right - 3) break;
      final barRect = Rect.fromLTWH(bx, wellRect.center.dy - h / 2, 4.0, h);
      SkeuomorphicCardPainter.paintGlossyCapsuleBar(
        canvas,
        barRect,
        color: i >= barCount - 3 ? const Color(0xFFF59E0B) : waveColor,
        radius: 2.0,
      );
    }

    SkeuomorphicCardPainter.paintLedDome(
      canvas,
      const Offset(20, 22),
      3.5,
      accent,
    );
    final trackSpan = TextSpan(
      text: payload.trackName,
      style: TextStyle(
        color: textColor,
        fontSize: 12,
        fontWeight: FontWeight.w700,
      ),
    );
    final trackPainter = TextPainter(
      text: trackSpan,
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: max(10, startX - 34));
    trackPainter.paint(canvas, const Offset(29, 14));

    final artistSpan = TextSpan(
      text: '${payload.artist} · ${payload.durationText}',
      style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 10),
    );
    final artistPainter = TextPainter(
      text: artistSpan,
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: max(10, startX - 24));
    artistPainter.paint(canvas, const Offset(16, 34));
  }

  static void _paintMapCard(Canvas canvas, CanvasNode node) {
    final payload = node.payload as MapPayload;
    final rect = Rect.fromLTWH(0, 0, node.width, node.height);
    SkeuomorphicCardPainter.paintMachinedChassis(
      canvas,
      rect,
      radius: 12.0,
      baseColor: const Color(0xFF1E293B),
      isDark: true,
      drawScrews: true,
      screwInset: 8.0,
      screwRadius: 2.5,
    );
    final mapWell = rect.deflate(6.0);
    SkeuomorphicCardPainter.paintRecessedWell(
      canvas,
      mapWell,
      radius: 8.0,
      fillColor: const Color(0xFF162235),
      isDark: true,
    );
    final mapClip = RRect.fromRectAndRadius(mapWell, const Radius.circular(8));
    canvas.save();
    canvas.clipRRect(mapClip);
    final gridPaint = Paint()
      ..color = const Color(0xFF334155).withValues(alpha: 0.72)
      ..strokeWidth = 0.9;
    for (double gx = mapWell.left; gx < mapWell.right; gx += 26) {
      canvas.drawLine(
        Offset(gx, mapWell.top),
        Offset(gx, mapWell.bottom),
        gridPaint,
      );
    }
    for (double gy = mapWell.top; gy < mapWell.bottom; gy += 26) {
      canvas.drawLine(
        Offset(mapWell.left, gy),
        Offset(mapWell.right, gy),
        gridPaint,
      );
    }
    canvas.restore();

    final hasLocation =
        payload.locationTitle.trim().isNotEmpty ||
        payload.address.trim().isNotEmpty;
    if (!hasLocation) {
      final emptyPainter = TextPainter(
        text: const TextSpan(
          text: 'Set location',
          style: TextStyle(color: Color(0xFFCBD5E1), fontSize: 12),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: max(10, node.width - 24));
      emptyPainter.paint(
        canvas,
        Offset(
          (node.width - emptyPainter.width) / 2,
          (node.height - emptyPainter.height) / 2,
        ),
      );
      return;
    }

    final center = Offset(node.width / 2, node.height / 2 - 12);
    // Physical domed enamel map pushpin casting a soft drop shadow.
    canvas.drawOval(
      Rect.fromCenter(
        center: center + const Offset(2, 13),
        width: 14,
        height: 5,
      ),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.42)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5),
    );
    canvas.drawLine(
      center + const Offset(0, 6),
      center + const Offset(0, 14),
      Paint()
        ..color = const Color(0xFFCBD5E1)
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round,
    );
    SkeuomorphicCardPainter.paintLedDome(
      canvas,
      center,
      11.0,
      const Color(0xFFEF4444),
    );

    final tagRect = Rect.fromCenter(
      center: Offset(node.width / 2, node.height / 2 + 20),
      width: max(40.0, node.width - 28),
      height: 22,
    );
    SkeuomorphicCardPainter.paintRaisedKeycap(
      canvas,
      tagRect,
      radius: 6.0,
      color: const Color(0xFF0F172A),
      skirtHeight: 2.0,
    );

    final titleSpan = TextSpan(
      text: payload.locationTitle.trim().isEmpty
          ? payload.address
          : payload.locationTitle,
      style: const TextStyle(
        color: Colors.white,
        fontSize: 11,
        fontWeight: FontWeight.w700,
      ),
    );
    final titlePainter = TextPainter(
      text: titleSpan,
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: max(10, tagRect.width - 14));
    titlePainter.paint(
      canvas,
      Offset((node.width - titlePainter.width) / 2, node.height / 2 + 12),
    );
  }

  static void _paintColorSwatch(
    Canvas canvas,
    CanvasNode node, {
    CanvasRenderTokens renderTokens = CanvasRenderTokens.dark,
  }) {
    final payload = node.payload as ColorSwatchPayload;
    final rect = Rect.fromLTWH(0, 0, node.width, node.height);
    final isDark = renderTokens.cardSurface.computeLuminance() < 0.45;
    final footerBg = renderTokens.cardSurface;
    final primaryInk = ensureWcagTextContrast(renderTokens.text, footerBg);
    final secondaryInk = ensureWcagTextContrast(
      renderTokens.textMuted,
      footerBg,
      darkFallback: const Color(0xFF475569),
      lightFallback: const Color(0xFFCBD5E1),
    );

    // Physical Pantone fan cardstock chassis.
    SkeuomorphicCardPainter.paintMachinedChassis(
      canvas,
      rect,
      radius: payload.cornerRadius,
      baseColor: footerBg,
      isDark: isDark,
    );
    if (payload.borderWidth > 0) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(payload.cornerRadius)),
        Paint()
          ..color = payload.borderColor ?? primaryInk.withValues(alpha: 0.4)
          ..style = PaintingStyle.stroke
          ..strokeWidth = payload.borderWidth,
      );
    }

    // Recessed glossy lacquered color sample pocket.
    final chipRect = Rect.fromLTWH(
      5,
      5,
      max(12.0, node.width - 10),
      max(20.0, node.height - 48),
    );
    final chipRR = RRect.fromRectAndRadius(chipRect, const Radius.circular(6));
    canvas.drawRRect(
      chipRR,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(payload.color, Colors.white, 0.22)!,
            payload.color,
            Color.lerp(payload.color, const Color(0xFF060A14), 0.16)!,
          ],
          stops: const [0.0, 0.5, 1.0],
        ).createShader(chipRect),
    );
    // Diagonal studio gloss reflection across the lacquered chip.
    canvas.save();
    canvas.clipRRect(chipRR);
    final gloss = Path()
      ..moveTo(chipRect.left, chipRect.top)
      ..lineTo(chipRect.left + chipRect.width * 0.62, chipRect.top)
      ..lineTo(chipRect.left + chipRect.width * 0.26, chipRect.bottom)
      ..lineTo(chipRect.left, chipRect.bottom)
      ..close();
    canvas.drawPath(
      gloss,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: 0.26),
            Colors.white.withValues(alpha: 0.0),
          ],
        ).createShader(chipRect),
    );
    canvas.restore();
    canvas.drawRRect(
      chipRR,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.14)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8,
    );

    // Punched brass binder grommet in top-left corner like a real swatch deck.
    if (node.width >= 56 && node.height >= 64) {
      SkeuomorphicCardPainter.paintBrassGrommet(
        canvas,
        const Offset(16, 16),
        6.0,
        renderTokens.canvas,
      );
    }

    final maxTextWidth = max(0.0, node.width - 18.0);
    final hexSpan = TextSpan(
      text: payload.colorHex,
      style: TextStyle(
        color: primaryInk,
        fontSize: 12,
        fontWeight: FontWeight.w700,
        fontFamily: 'monospace',
      ),
    );
    final hexPainter = TextPainter(
      text: hexSpan,
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: maxTextWidth);
    hexPainter.paint(canvas, Offset(9, node.height - 36));

    final labelSpan = TextSpan(
      text: payload.label,
      style: TextStyle(color: secondaryInk, fontSize: 10),
    );
    final labelPainter = TextPainter(
      text: labelSpan,
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: maxTextWidth);
    labelPainter.paint(canvas, Offset(9, node.height - 19));
  }

  // -------------------------------------------------------------
  // INFINITE BOARD - CREATIVE NODES RENDERERS
  // -------------------------------------------------------------

  static void _paintSketchCard(Canvas canvas, CanvasNode node) {
    final payload = node.payload as SketchCardPayload;
    final rect = Rect.fromLTWH(0, 0, node.width, node.height);
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(8));

    // Tactile spiral-bound drafting sketchbook card.
    final isDarkCard = payload.backgroundColor.computeLuminance() < 0.45;
    SkeuomorphicCardPainter.paintMachinedChassis(
      canvas,
      rect,
      radius: 10.0,
      baseColor: payload.backgroundColor,
      isDark: isDarkCard,
      rimTint: payload.strokeColor.withValues(alpha: 0.45),
    );

    // Metallic spiral wire coil rings along top edge.
    final ringCount = max(3, ((node.width - 28) / 22).floor());
    final spacingX = (node.width - 28) / max(1, ringCount - 1);
    for (var i = 0; i < ringCount; i++) {
      final rx = 14.0 + i * spacingX;
      canvas.drawCircle(
        Offset(rx, 8.0),
        2.6,
        Paint()..color = Colors.black.withValues(alpha: 0.42),
      );
      canvas.drawArc(
        Rect.fromLTWH(rx - 3.0, -3.5, 6.0, 12.0),
        0,
        pi,
        false,
        Paint()
          ..color = const Color(0xFFCBD5E1)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0
          ..strokeCap = StrokeCap.round,
      );
    }

    // 2. Card Patterns (Dots or Grid)
    if (payload.cardPattern == 'dots') {
      final dotPaint = Paint()..color = Colors.white.withValues(alpha: 0.08);
      const spacing = 16.0;
      for (double x = 16.0; x < node.width - 8.0; x += spacing) {
        for (double y = 32.0; y < node.height - 8.0; y += spacing) {
          canvas.drawCircle(Offset(x, y), 1.0, dotPaint);
        }
      }
    } else if (payload.cardPattern == 'grid') {
      final gridPaint = Paint()
        ..color = Colors.white.withValues(alpha: 0.05)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8;
      const spacing = 20.0;
      for (double x = 20.0; x < node.width; x += spacing) {
        canvas.drawLine(Offset(x, 28), Offset(x, node.height - 4), gridPaint);
      }
      for (double y = 40.0; y < node.height; y += spacing) {
        canvas.drawLine(Offset(8, y), Offset(node.width - 8, y), gridPaint);
      }
    }

    // 3. Card Border
    canvas.drawRRect(
      rrect,
      Paint()
        ..color = payload.strokeColor.withValues(alpha: 0.45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );

    // 4. Header title badge
    final titleSpan = TextSpan(
      text: '✏ ${payload.title}',
      style: TextStyle(
        color: payload.strokeColor,
        fontSize: 11,
        fontWeight: FontWeight.bold,
        letterSpacing: 0.2,
      ),
    );
    final titlePainter = TextPainter(
      text: titleSpan,
      textDirection: TextDirection.ltr,
    )..layout();
    titlePainter.paint(canvas, const Offset(10, 8));

    // 5. Internal Multi-Strokes Rendering with Smooth/Linear option & Clip to Card Bounds
    if (payload.strokes.isNotEmpty) {
      canvas.save();
      canvas.clipRRect(rrect);

      final strokePaint = Paint()
        ..color = payload.strokeColor
        ..strokeWidth = payload.strokeWidth
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;

      for (final stroke in payload.strokes) {
        if (stroke.isEmpty) continue;
        final Path path;
        if (payload.smoothCurves) {
          path = BrushPathSmoother.buildSmoothPath(stroke);
        } else {
          path = BrushPathSmoother.buildLinearPath(stroke);
        }
        canvas.drawPath(path, strokePaint);
      }

      canvas.restore();
    }
  }

  static void _paintAnnotatedImage(Canvas canvas, CanvasNode node) {
    final payload = node.payload as AnnotatedImagePayload;
    final rect = Rect.fromLTWH(0, 0, node.width, node.height);
    final rrect = RRect.fromRectAndRadius(
      rect,
      Radius.circular(payload.cornerRadius),
    );

    if (payload.hasShadow && payload.shadowBlur > 0) {
      canvas.drawRRect(
        rrect.shift(const Offset(0, 4)),
        Paint()
          ..color = payload.shadowColor
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, payload.shadowBlur),
      );
    }

    // Base background & container border
    canvas.drawRRect(rrect, Paint()..color = const Color(0xFF1E293B));
    if (payload.strokeWidth > 0) {
      canvas.drawRRect(
        rrect,
        Paint()
          ..color = payload.strokeColor ?? const Color(0xFF64748B)
          ..style = PaintingStyle.stroke
          ..strokeWidth = payload.strokeWidth,
      );
    }
    if (payload.grading.hasOverlay) {
      MediaColorFilterBuilder.paintOverlays(
        canvas,
        rect,
        payload.grading,
        clipRRect: rrect,
      );
    }

    const span = TextSpan(
      text: '📷 Annotated Visual Layer',
      style: TextStyle(
        color: Color(0xFF94A3B8),
        fontSize: 12,
        fontWeight: FontWeight.bold,
      ),
    );
    final tp = TextPainter(text: span, textDirection: TextDirection.ltr)
      ..layout();
    tp.paint(canvas, const Offset(12, 10));

    // Top-Right Corner Pin Badge Indicator placed outside top-right corner
    if (payload.showCornerBadge && payload.pins.isNotEmpty) {
      final unresolvedCount = payload.pins.where((p) => !p.isResolved).length;
      final badgeColor = unresolvedCount > 0
          ? const Color(0xFFEC4899)
          : const Color(0xFF10B981);
      final badgeWidth = unresolvedCount > 9 ? 48.0 : 40.0;
      const badgeHeight = 22.0;
      final badgeRect = RRect.fromRectAndCorners(
        Rect.fromLTWH(
          node.width - badgeWidth,
          -badgeHeight - 6,
          badgeWidth,
          badgeHeight,
        ),
        topLeft: const Radius.circular(11),
        topRight: const Radius.circular(11),
        bottomLeft: const Radius.circular(11),
        bottomRight: const Radius.circular(11),
      );

      // Subtle drop shadow for outside badge
      canvas.drawRRect(
        badgeRect.shift(const Offset(0, 2)),
        Paint()
          ..color = Colors.black.withValues(alpha: 0.3)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
      );

      canvas.drawRRect(badgeRect, Paint()..color = badgeColor);
      canvas.drawRRect(
        badgeRect,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.5)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      );

      final badgeText = unresolvedCount > 0 ? '📌 $unresolvedCount' : '✓ All';
      final badgeSpan = TextSpan(
        text: badgeText,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 10,
          fontWeight: FontWeight.bold,
        ),
      );
      final badgePainter = TextPainter(
        text: badgeSpan,
        textDirection: TextDirection.ltr,
      )..layout();
      badgePainter.paint(
        canvas,
        Offset(
          (node.width - badgeWidth) + (badgeWidth - badgePainter.width) / 2,
          -badgeHeight - 6 + (badgeHeight - badgePainter.height) / 2,
        ),
      );
    }

    // Render pins with teardrop / modern pin marker & optional callout leader lines
    for (int i = 0; i < payload.pins.length; i++) {
      final pin = payload.pins[i];
      final pinCenter = pin.position;

      // Status color resolution
      Color markerColor = pin.color;
      if (pin.isResolved) {
        markerColor = const Color(0xFF10B981);
      } else if (pin.status == AnnotationPinStatus.issue) {
        markerColor = const Color(0xFFEF4444);
      } else if (pin.status == AnnotationPinStatus.inProgress) {
        markerColor = const Color(0xFFF59E0B);
      }

      // Draw shadow
      canvas.drawCircle(
        pinCenter.translate(0, 2),
        12,
        Paint()
          ..color = Colors.black.withValues(alpha: 0.35)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
      );

      // Pin Pinhead
      final pinPaint = Paint()..color = markerColor;
      canvas.drawCircle(pinCenter, 12, pinPaint);
      canvas.drawCircle(
        pinCenter,
        12,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.8,
      );

      // Pin text/index
      final pinLabel = pin.isResolved ? '✓' : '${i + 1}';
      final numSpan = TextSpan(
        text: pinLabel,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.bold,
        ),
      );
      final numPainter = TextPainter(
        text: numSpan,
        textDirection: TextDirection.ltr,
      )..layout();
      numPainter.paint(
        canvas,
        Offset(
          pinCenter.dx - numPainter.width / 2,
          pinCenter.dy - numPainter.height / 2,
        ),
      );

      // Optional mini comment preview / leader tooltip beside pin placed outside the item
      if (payload.showLeaderLines && pin.text.trim().isNotEmpty) {
        final commentText = pin.text.trim();
        final tooltipSpan = TextSpan(
          text: commentText.length > 20
              ? '${commentText.substring(0, 18)}...'
              : commentText,
          style: TextStyle(
            color: pin.isResolved ? const Color(0xFF94A3B8) : Colors.white,
            fontSize: 9,
            fontWeight: FontWeight.w500,
            decoration: pin.isResolved ? TextDecoration.lineThrough : null,
          ),
        );
        final tooltipPainter = TextPainter(
          text: tooltipSpan,
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: 140);
        final tooltipWidth = tooltipPainter.width + 12;
        const tooltipHeight = 18.0;

        // Position comment bubble on the outside right of the node
        final tooltipX = node.width + 18.0;
        final tooltipY = (pinCenter.dy - tooltipHeight / 2).clamp(
          -10.0,
          node.height + 10.0,
        );

        final leaderPaint = Paint()
          ..color = markerColor.withValues(alpha: 0.65)
          ..strokeWidth = 1.2
          ..style = PaintingStyle.stroke;

        final leaderPath = Path()
          ..moveTo(pinCenter.dx, pinCenter.dy)
          ..cubicTo(
            pinCenter.dx + (tooltipX - pinCenter.dx) * 0.5,
            pinCenter.dy,
            tooltipX - 10,
            tooltipY + tooltipHeight / 2,
            tooltipX,
            tooltipY + tooltipHeight / 2,
          );
        canvas.drawPath(leaderPath, leaderPaint);

        final bubbleRect = RRect.fromRectAndRadius(
          Rect.fromLTWH(tooltipX, tooltipY, tooltipWidth, tooltipHeight),
          const Radius.circular(4),
        );
        // Bubble drop shadow
        canvas.drawRRect(
          bubbleRect.shift(const Offset(0, 2)),
          Paint()
            ..color = Colors.black.withValues(alpha: 0.35)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
        );
        canvas.drawRRect(
          bubbleRect,
          Paint()..color = const Color(0xFF0F172A).withValues(alpha: 0.95),
        );
        canvas.drawRRect(
          bubbleRect,
          Paint()
            ..color = markerColor.withValues(alpha: 0.6)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.8,
        );
        tooltipPainter.paint(
          canvas,
          Offset(
            tooltipX + 6,
            tooltipY + (tooltipHeight - tooltipPainter.height) / 2,
          ),
        );
      }
    }
  }

  // -------------------------------------------------------------
  // INFINITE BOARD - ORGANIZATION NODES RENDERERS
  // -------------------------------------------------------------

  static void _paintShadcnCardShell(
    Canvas canvas,
    Rect rect,
    CanvasRenderTokens renderTokens, {
    bool hasShadow = true,
    Color? borderColor,
    double borderWidth = 1.0,
  }) {
    final isDark = renderTokens.cardSurface.computeLuminance() < 0.5;
    final radius = renderTokens.panelRadius;
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(radius));
    if (hasShadow) {
      canvas.drawRRect(
        rrect.shift(const Offset(0, 3)),
        Paint()
          ..color = Colors.black.withValues(alpha: isDark ? 0.34 : 0.12)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6.0),
      );
    }
    SkeuomorphicCardPainter.paintMachinedChassis(
      canvas,
      rect,
      radius: radius,
      baseColor: renderTokens.cardSurface,
      isDark: isDark,
      rimTint: borderWidth > 0 ? borderColor ?? renderTokens.panelBorder : null,
    );
  }

  static void _paintShadcnCheckbox(
    Canvas canvas,
    Rect boxRect,
    bool checked,
    CanvasRenderTokens renderTokens,
  ) {
    final isDark = renderTokens.cardSurface.computeLuminance() < 0.5;
    final radius = min(4.0, max(2.0, renderTokens.controlRadius * 0.5));
    if (checked) {
      SkeuomorphicCardPainter.paintRaisedKeycap(
        canvas,
        boxRect,
        radius: radius,
        color: renderTokens.primaryFill,
        skirtHeight: 1.4,
      );
      final checkPath = Path()
        ..moveTo(
          boxRect.left + boxRect.width * 0.24,
          boxRect.top + boxRect.height * 0.52,
        )
        ..lineTo(
          boxRect.left + boxRect.width * 0.44,
          boxRect.top + boxRect.height * 0.72,
        )
        ..lineTo(
          boxRect.left + boxRect.width * 0.78,
          boxRect.top + boxRect.height * 0.30,
        );
      canvas.drawPath(
        checkPath,
        Paint()
          ..color = renderTokens.primaryForeground
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.65
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    } else {
      SkeuomorphicCardPainter.paintRecessedWell(
        canvas,
        boxRect,
        radius: radius,
        fillColor: renderTokens.cardSurface,
        isDark: isDark,
      );
    }
  }

  static double _paintCardPillBadge(
    Canvas canvas,
    Offset origin, {
    required String label,
    required Color foreground,
    required Color background,
    required Color borderColor,
    double fontSize = 8.5,
    double height = 15.0,
    double horizontalPadding = 6.0,
    double maxWidth = 120.0,
    double? radius,
    bool tabular = true,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: label,
        style: TextStyle(
          color: foreground,
          fontSize: fontSize,
          fontWeight: FontWeight.w600,
          fontFeatures: tabular ? const [FontFeature.tabularFigures()] : null,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: max(8.0, maxWidth - horizontalPadding * 2));

    final width = min(maxWidth, painter.width + horizontalPadding * 2);
    final pillRRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(origin.dx, origin.dy, width, height),
      Radius.circular(radius ?? height / 2),
    );
    canvas.drawRRect(pillRRect, Paint()..color = background);
    canvas.drawRRect(
      pillRRect,
      Paint()
        ..color = borderColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8,
    );
    painter.paint(
      canvas,
      Offset(
        origin.dx + horizontalPadding,
        origin.dy + (height - painter.height) / 2,
      ),
    );
    return width;
  }

  static void _paintAlertTriangleIcon(Canvas canvas, Rect bounds, Color color) {
    final cx = bounds.center.dx;
    final top = bounds.top + 1.0;
    final bottom = bounds.bottom - 1.0;
    final left = bounds.left + 0.8;
    final right = bounds.right - 0.8;
    final path = Path()
      ..moveTo(cx, top)
      ..lineTo(right, bottom)
      ..lineTo(left, bottom)
      ..close();
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(path, paint);
    canvas.drawLine(
      Offset(cx, top + bounds.height * 0.34),
      Offset(cx, bottom - bounds.height * 0.28),
      paint..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(
      Offset(cx, bottom - bounds.height * 0.14),
      0.7,
      Paint()..color = color,
    );
  }

  static void _paintCalendarMicroIcon(Canvas canvas, Rect bounds, Color color) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final body = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        bounds.left + 1,
        bounds.top + 2,
        bounds.width - 2,
        bounds.height - 2.5,
      ),
      const Radius.circular(1.5),
    );
    canvas.drawRRect(body, paint);
    canvas.drawLine(
      Offset(bounds.left + 1, bounds.top + 4.5),
      Offset(bounds.right - 1, bounds.top + 4.5),
      paint,
    );
    canvas.drawLine(
      Offset(bounds.left + 3, bounds.top + 0.8),
      Offset(bounds.left + 3, bounds.top + 2.6),
      paint,
    );
    canvas.drawLine(
      Offset(bounds.right - 3, bounds.top + 0.8),
      Offset(bounds.right - 3, bounds.top + 2.6),
      paint,
    );
  }

  static void _paintUserMicroIcon(Canvas canvas, Rect bounds, Color color) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..strokeCap = StrokeCap.round;
    final cx = bounds.center.dx;
    canvas.drawCircle(
      Offset(cx, bounds.top + bounds.height * 0.32),
      bounds.width * 0.2,
      paint,
    );
    final arcRect = Rect.fromLTWH(
      bounds.left + 1.2,
      bounds.top + bounds.height * 0.58,
      bounds.width - 2.4,
      bounds.height * 0.5,
    );
    canvas.drawArc(arcRect, pi, pi, false, paint);
  }

  static void _paintLayersIcon(Canvas canvas, Rect bounds, Color color) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final cx = bounds.center.dx;
    final topPath = Path()
      ..moveTo(cx, bounds.top + 1)
      ..lineTo(bounds.right - 1, bounds.top + bounds.height * 0.34)
      ..lineTo(cx, bounds.top + bounds.height * 0.58)
      ..lineTo(bounds.left + 1, bounds.top + bounds.height * 0.34)
      ..close();
    canvas.drawPath(topPath, paint);
    final midPath = Path()
      ..moveTo(bounds.left + 1, bounds.top + bounds.height * 0.56)
      ..lineTo(cx, bounds.top + bounds.height * 0.78)
      ..lineTo(bounds.right - 1, bounds.top + bounds.height * 0.56);
    canvas.drawPath(midPath, paint);
    final botPath = Path()
      ..moveTo(bounds.left + 1, bounds.top + bounds.height * 0.76)
      ..lineTo(cx, bounds.bottom - 1)
      ..lineTo(bounds.right - 1, bounds.top + bounds.height * 0.76);
    canvas.drawPath(botPath, paint);
  }

  static void _paintArrowUpRightIcon(Canvas canvas, Rect bounds, Color color) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawLine(
      Offset(bounds.left + 1.5, bounds.bottom - 1.5),
      Offset(bounds.right - 1.5, bounds.top + 1.5),
      paint,
    );
    final head = Path()
      ..moveTo(bounds.left + bounds.width * 0.38, bounds.top + 1.5)
      ..lineTo(bounds.right - 1.5, bounds.top + 1.5)
      ..lineTo(bounds.right - 1.5, bounds.bottom - bounds.height * 0.38);
    canvas.drawPath(head, paint);
  }

  static void _paintColumnContainer(
    Canvas canvas,
    CanvasNode node,
    CanvasRenderTokens renderTokens,
  ) {
    final payload = node.payload as ColumnPayload;
    final rect = Rect.fromLTWH(0, 0, node.width, node.height);
    final rrect = RRect.fromRectAndRadius(
      rect,
      Radius.circular(renderTokens.panelRadius),
    );
    final totalCards = payload.cards.length;
    final isWipExceeded = payload.wipLimit > 0 && totalCards > payload.wipLimit;

    _paintShadcnCardShell(
      canvas,
      rect,
      renderTokens,
      hasShadow: payload.hasShadow,
      borderColor: isWipExceeded
          ? renderTokens.danger
          : renderTokens.panelBorder,
      borderWidth: isWipExceeded ? 1.4 : 1.0,
    );

    canvas.save();
    canvas.clipRRect(rrect);

    // Header band
    const headerHeight = 36.0;
    final headerBg = isWipExceeded
        ? Color.alphaBlend(
            renderTokens.danger.withValues(alpha: 0.10),
            renderTokens.cardMutedSurface,
          )
        : renderTokens.cardMutedSurface;
    canvas.drawRect(
      Rect.fromLTWH(0, 0, node.width, headerHeight),
      Paint()..color = headerBg,
    );
    canvas.drawLine(
      const Offset(0, headerHeight),
      Offset(node.width, headerHeight),
      Paint()
        ..color = renderTokens.panelBorder
        ..strokeWidth = 1.0,
    );

    final totalPoints = payload.totalStoryPoints;
    final wipLabel = payload.wipLimit > 0
        ? '$totalCards/${payload.wipLimit}'
        : '$totalCards';

    // Measure right-side badges first so the title never overlaps them.
    final countTextPainter = TextPainter(
      text: TextSpan(
        text: wipLabel,
        style: TextStyle(
          color: isWipExceeded ? renderTokens.danger : renderTokens.textMuted,
          fontSize: 9.5,
          fontWeight: FontWeight.w600,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    final countBadgeWidth = countTextPainter.width + 12.0;

    double pointsBadgeWidth = 0.0;
    if (totalPoints > 0) {
      final ptsPainter = TextPainter(
        text: TextSpan(
          text: '$totalPoints pts',
          style: TextStyle(
            color: renderTokens.textMuted,
            fontSize: 9.0,
            fontWeight: FontWeight.w600,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();
      pointsBadgeWidth = ptsPainter.width + 12.0;
    }

    final rightReserved =
        10.0 +
        countBadgeWidth +
        (pointsBadgeWidth > 0 ? pointsBadgeWidth + 4.0 : 0.0) +
        (isWipExceeded ? 16.0 : 0.0);

    final headerPainter = TextPainter(
      text: TextSpan(
        text: payload.headerTitle.isEmpty ? 'Column' : payload.headerTitle,
        style: TextStyle(
          color: renderTokens.text,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: max(12.0, node.width - 14.0 - rightReserved));
    headerPainter.paint(
      canvas,
      Offset(12, (headerHeight - headerPainter.height) / 2),
    );

    double rightCursor = node.width - 10.0;
    if (isWipExceeded) {
      rightCursor -= 12.0;
      _paintAlertTriangleIcon(
        canvas,
        Rect.fromLTWH(rightCursor, (headerHeight - 12.0) / 2, 12.0, 12.0),
        renderTokens.danger,
      );
      rightCursor -= 4.0;
    }

    rightCursor -= countBadgeWidth;
    _paintCardPillBadge(
      canvas,
      Offset(rightCursor, (headerHeight - 18.0) / 2),
      label: wipLabel,
      foreground: isWipExceeded ? renderTokens.danger : renderTokens.text,
      background: isWipExceeded
          ? Color.alphaBlend(
              renderTokens.danger.withValues(alpha: 0.14),
              renderTokens.cardSurface,
            )
          : renderTokens.cardSurface,
      borderColor: isWipExceeded
          ? renderTokens.danger.withValues(alpha: 0.5)
          : renderTokens.panelBorder,
      fontSize: 9.5,
      height: 18.0,
      horizontalPadding: 6.0,
    );

    if (totalPoints > 0) {
      rightCursor -= pointsBadgeWidth + 4.0;
      _paintCardPillBadge(
        canvas,
        Offset(rightCursor, (headerHeight - 18.0) / 2),
        label: '$totalPoints pts',
        foreground: renderTokens.textMuted,
        background: renderTokens.cardSurface,
        borderColor: renderTokens.panelBorder,
        fontSize: 9.0,
        height: 18.0,
        horizontalPadding: 6.0,
      );
    }

    if (payload.isCollapsed) {
      final collapsedPainter = TextPainter(
        text: TextSpan(
          text: 'Lane collapsed • Double-click to open',
          style: TextStyle(color: renderTokens.textMuted, fontSize: 10.5),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: max(10.0, node.width - 24.0));
      collapsedPainter.paint(canvas, const Offset(12, 46));
      canvas.restore();
      return;
    }

    final visibleCards = payload.cards.where((c) {
      if (payload.filterMode == 'active') return !c.isDone;
      if (payload.filterMode == 'done') return c.isDone;
      return true;
    }).toList();

    double curY = 44.0;
    final itemRadius = min(8.0, renderTokens.controlRadius);

    for (int i = 0; i < visibleCards.length; i++) {
      final card = visibleCards[i];
      final hasMetadata =
          card.priority != ColumnCardPriority.none ||
          card.storyPoints != null ||
          card.tshirtSize != null ||
          (card.statusTag != null && card.statusTag!.isNotEmpty) ||
          card.tags.isNotEmpty ||
          card.dueDate != null ||
          (card.assignee != null && card.assignee!.isNotEmpty) ||
          card.description.isNotEmpty;
      final cardHeight = hasMetadata ? 50.0 : 34.0;

      if (curY + cardHeight > node.height - 8) {
        final remaining = visibleCards.length - i;
        if (remaining > 0) {
          final overflowPainter = TextPainter(
            text: TextSpan(
              text: '+$remaining more card${remaining > 1 ? 's' : ''}',
              style: TextStyle(
                color: renderTokens.textMuted,
                fontSize: 10,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            textDirection: TextDirection.ltr,
          )..layout(maxWidth: max(10.0, node.width - 24.0));
          overflowPainter.paint(canvas, Offset(12, curY + 2));
        }
        break;
      }

      final cardRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(8, curY, node.width - 16, cardHeight),
        Radius.circular(itemRadius),
      );
      final cardBg = card.cardColor != null
          ? Color.alphaBlend(
              card.cardColor!.withValues(alpha: 0.12),
              renderTokens.panelElevated,
            )
          : renderTokens.panelElevated;
      canvas.drawRRect(cardRect, Paint()..color = cardBg);
      canvas.drawRRect(
        cardRect,
        Paint()
          ..color = card.cardColor != null
              ? card.cardColor!.withValues(alpha: 0.48)
              : renderTokens.panelBorder
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0,
      );

      final boxRect = Rect.fromLTWH(16, curY + 9.5, 14, 14);
      _paintShadcnCheckbox(canvas, boxRect, card.isDone, renderTokens);

      final titlePainter = TextPainter(
        text: TextSpan(
          text: card.title.isEmpty ? 'Untitled card' : card.title,
          style: TextStyle(
            color: card.isDone ? renderTokens.textMuted : renderTokens.text,
            fontSize: 11.5,
            fontWeight: FontWeight.w500,
            decoration: card.isDone ? TextDecoration.lineThrough : null,
            decorationColor: renderTokens.textMuted,
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: max(10, node.width - 52));
      titlePainter.paint(canvas, Offset(36, curY + 8.5));

      if (hasMetadata) {
        final chips = <(String label, Color fg, Color bg, Color border)>[];
        if (card.priority != ColumnCardPriority.none) {
          final pColor = switch (card.priority) {
            ColumnCardPriority.high => renderTokens.danger,
            ColumnCardPriority.medium => renderTokens.warning,
            ColumnCardPriority.low => renderTokens.semanticInfo,
            ColumnCardPriority.none => renderTokens.textMuted,
          };
          final pLabel = switch (card.priority) {
            ColumnCardPriority.high => 'High',
            ColumnCardPriority.medium => 'Med',
            ColumnCardPriority.low => 'Low',
            ColumnCardPriority.none => '',
          };
          chips.add((
            pLabel,
            pColor,
            Color.alphaBlend(
              pColor.withValues(alpha: 0.14),
              renderTokens.cardSurface,
            ),
            pColor.withValues(alpha: 0.45),
          ));
        }
        if (card.storyPoints != null) {
          chips.add((
            '${card.storyPoints} pts',
            renderTokens.textMuted,
            renderTokens.cardMutedSurface,
            renderTokens.panelBorder,
          ));
        }
        if (card.tshirtSize != null) {
          chips.add((
            card.tshirtSize!.label,
            renderTokens.textMuted,
            renderTokens.cardMutedSurface,
            renderTokens.panelBorder,
          ));
        }
        if (card.assignee != null && card.assignee!.trim().isNotEmpty) {
          final handle = card.assignee!.trim().replaceFirst(RegExp(r'^@'), '');
          chips.add((
            '@$handle',
            renderTokens.text,
            renderTokens.cardMutedSurface,
            renderTokens.panelBorder,
          ));
        }
        if (card.statusTag != null && card.statusTag!.trim().isNotEmpty) {
          chips.add((
            card.statusTag!.trim(),
            renderTokens.success,
            Color.alphaBlend(
              renderTokens.success.withValues(alpha: 0.12),
              renderTokens.cardSurface,
            ),
            renderTokens.success.withValues(alpha: 0.42),
          ));
        } else if (card.tags.isNotEmpty) {
          chips.add((
            '#${card.tags.first}',
            renderTokens.textMuted,
            renderTokens.cardMutedSurface,
            renderTokens.panelBorder,
          ));
        }
        if (card.dueDate != null && card.dueDate!.trim().isNotEmpty) {
          chips.add((
            card.dueDate!.trim(),
            renderTokens.warning,
            Color.alphaBlend(
              renderTokens.warning.withValues(alpha: 0.12),
              renderTokens.cardSurface,
            ),
            renderTokens.warning.withValues(alpha: 0.42),
          ));
        }

        if (chips.isNotEmpty) {
          double chipX = 36.0;
          final maxRight = node.width - 14.0;
          const chipHeight = 15.0;
          final chipY = curY + 27.5;

          for (final (label, fg, bg, border) in chips) {
            final remaining = maxRight - chipX;
            if (remaining < 20.0) break;
            final w = _paintCardPillBadge(
              canvas,
              Offset(chipX, chipY),
              label: label,
              foreground: fg,
              background: bg,
              borderColor: border,
              fontSize: 8.5,
              height: chipHeight,
              horizontalPadding: 5.0,
              maxWidth: remaining,
              radius: min(4.0, itemRadius * 0.5),
            );
            chipX += w + 4.0;
          }
        } else if (card.description.isNotEmpty) {
          final metaPainter = TextPainter(
            text: TextSpan(
              text: card.description.trim(),
              style: TextStyle(color: renderTokens.textMuted, fontSize: 9.5),
            ),
            textDirection: TextDirection.ltr,
            maxLines: 1,
            ellipsis: '…',
          )..layout(maxWidth: max(10, node.width - 52));
          metaPainter.paint(canvas, Offset(36, curY + 28));
        }
      }

      curY += cardHeight + 6.0;
    }
    canvas.restore();
  }

  /// Computes the `(scale, worldOrigin)` transform that fits [subNodes] and
  /// [subEdges] centered inside [viewportRect].
  static ({double scale, Offset worldOrigin}) computeSubBoardFitTransform({
    required List<CanvasNode> subNodes,
    List<CanvasEdge> subEdges = const [],
    required Rect viewportRect,
    double padding = 10.0,
    double minScale = 0.08,
    double maxScale = 0.85,
  }) {
    final visibleNodes = subNodes.where((n) => n.visible).toList();
    if (visibleNodes.isEmpty) {
      return (scale: 0.65, worldOrigin: Offset.zero);
    }
    var minX = visibleNodes.first.x;
    var minY = visibleNodes.first.y;
    var maxX = visibleNodes.first.x + visibleNodes.first.width;
    var maxY = visibleNodes.first.y + visibleNodes.first.height;
    for (final item in visibleNodes.skip(1)) {
      minX = min(minX, item.x);
      minY = min(minY, item.y);
      maxX = max(maxX, item.x + item.width);
      maxY = max(maxY, item.y + item.height);
    }
    for (final edge in subEdges) {
      if (edge.sourcePoint != null) {
        minX = min(minX, edge.sourcePoint!.dx);
        minY = min(minY, edge.sourcePoint!.dy);
        maxX = max(maxX, edge.sourcePoint!.dx);
        maxY = max(maxY, edge.sourcePoint!.dy);
      }
      if (edge.targetPoint != null) {
        minX = min(minX, edge.targetPoint!.dx);
        minY = min(minY, edge.targetPoint!.dy);
        maxX = max(maxX, edge.targetPoint!.dx);
        maxY = max(maxY, edge.targetPoint!.dy);
      }
      for (final wp in edge.waypoints) {
        minX = min(minX, wp.dx);
        minY = min(minY, wp.dy);
        maxX = max(maxX, wp.dx);
        maxY = max(maxY, wp.dy);
      }
    }

    final rawW = max(60.0, maxX - minX);
    final rawH = max(40.0, maxY - minY);
    final availW = max(12.0, viewportRect.width - padding * 2);
    final availH = max(12.0, viewportRect.height - padding * 2);
    final scale = min(availW / rawW, availH / rawH).clamp(minScale, maxScale);
    final centerWorld = Offset((minX + maxX) / 2, (minY + maxY) / 2);
    final worldOrigin =
        centerWorld -
        Offset(viewportRect.width / 2, viewportRect.height / 2) / scale;
    return (scale: scale, worldOrigin: worldOrigin);
  }

  /// Paints sub-board edges and nodes into [viewportRect] using [scale] and
  /// [worldOrigin].
  static void paintSubBoardContents(
    Canvas canvas, {
    required List<CanvasNode> subNodes,
    List<CanvasEdge> subEdges = const [],
    required Rect viewportRect,
    required double scale,
    required Offset worldOrigin,
    required CanvasRenderTokens renderTokens,
    int nestedDepth = 0,
  }) {
    if (nestedDepth >= 2) return;
    canvas.save();
    canvas.clipRect(viewportRect);
    canvas.translate(viewportRect.left, viewportRect.top);
    canvas.scale(scale, scale);
    canvas.translate(-worldOrigin.dx, -worldOrigin.dy);

    final nodeById = <String, CanvasNode>{
      for (final item in subNodes) item.id: item,
    };
    for (final edge in subEdges) {
      final sourceNode = edge.sourceNodeId != null
          ? nodeById[edge.sourceNodeId!]
          : null;
      final targetNode = edge.targetNodeId != null
          ? nodeById[edge.targetNodeId!]
          : null;
      final start = sourceNode != null
          ? Offset(
              sourceNode.x + sourceNode.width / 2,
              sourceNode.y + sourceNode.height / 2,
            )
          : edge.sourcePoint;
      final end = targetNode != null
          ? Offset(
              targetNode.x + targetNode.width / 2,
              targetNode.y + targetNode.height / 2,
            )
          : edge.targetPoint;
      if (start != null && end != null) {
        final edgePaint = Paint()
          ..color = edge.strokeColor
          ..strokeWidth = max(1.2, edge.strokeWidth)
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round;
        final path = Path()..moveTo(start.dx, start.dy);
        for (final wp in edge.waypoints) {
          path.lineTo(wp.dx, wp.dy);
        }
        path.lineTo(end.dx, end.dy);
        canvas.drawPath(path, edgePaint);
      }
    }

    for (final subNode in subNodes) {
      if (!subNode.visible) continue;
      NodePainter.paint(
        canvas,
        subNode,
        renderTokens: renderTokens,
        nestedDepth: nestedDepth + 1,
      );
    }
    canvas.restore();
  }

  // Reflow the cover at canvas scale. Only miniature cards need to shrink
  // their contents, and both axes must use the same scale.
  static double _moodboardScale(Size size) =>
      min(1.0, min(size.width / 148, size.height / 120));

  static const double _moodboardFooterHeight = 34;

  static double moodboardFooterTop(Size size) =>
      size.height - _moodboardFooterHeight * _moodboardScale(size);

  static const int _moodboardMaxStackLayers = 6;

  static void _paintMoodboard(
    Canvas canvas,
    CanvasNode node,
    NestedBoardPayload board,
    CanvasRenderTokens tokens,
    CanvasImageCache cache, {
    int nestedDepth = 0,
    MoodboardPeekState peekState = const MoodboardPeekState.idle(),
  }) {
    if (node.width <= 0 || node.height <= 0) return;
    canvas.save();
    final scale = _moodboardScale(node.bounds.size);
    canvas.scale(scale);
    final face = Rect.fromLTRB(
      0,
      8,
      node.width / scale - 20,
      node.height / scale,
    );
    const inset = 14.0;
    final right = face.right - inset;
    final dividerY = face.bottom - _moodboardFooterHeight;
    final titleBottom = dividerY - 11;
    final radius = Radius.circular(tokens.panelRadius);
    final isPeeking = peekState.isPeekingBoard(node.id);
    final peekProgress = isPeeking ? peekState.progress.clamp(0.0, 1.0) : 0.0;
    final seenIds = <String>{};
    final visibleSubNodes = [
      for (final item in board.subNodes)
        if (item.visible && seenIds.add(item.id)) item,
    ];
    final remainingSubNodes = isPeeking
        ? visibleSubNodes
              .where((n) => !peekState.peekingItemIds.contains(n.id))
              .toList(growable: false)
        : visibleSubNodes;
    final layerCount = math.min(
      visibleSubNodes.length,
      _moodboardMaxStackLayers,
    );
    final stepX = switch (layerCount) {
      <= 0 => 0.0,
      1 => 12.0,
      2 => 10.0,
      _ => 20.0 / layerCount,
    };
    final stepY = switch (layerCount) {
      <= 0 => 0.0,
      1 => 5.0,
      2 => 4.0,
      _ => 8.0 / layerCount,
    };
    for (var i = layerCount; i > 0; i--) {
      final stackFactor = (isPeeking && remainingSubNodes.length < i)
          ? (1.0 - peekProgress)
          : 1.0;
      if (stackFactor <= 0.001) continue;
      final sheet = face.shift(
        Offset(i * stepX * stackFactor, -i * stepY * stackFactor),
      );
      _paintShadcnCardShell(canvas, sheet, tokens, hasShadow: board.hasShadow);
      if (nestedDepth < 2 && remainingSubNodes.length >= i) {
        _paintMoodboardSheetPreview(
          canvas,
          sheet,
          radius,
          remainingSubNodes[i - 1],
          tokens,
          cache,
          nestedDepth: nestedDepth,
        );
      }
    }
    _paintShadcnCardShell(canvas, face, tokens, hasShadow: board.hasShadow);
    _paintLayersIcon(canvas, const Rect.fromLTWH(14, 23, 17, 17), tokens.text);
    final count = visibleSubNodes.length;
    _paintCardPillBadge(
      canvas,
      const Offset(38, 22),
      label: '$count',
      foreground: tokens.text,
      background: tokens.cardMutedSurface,
      borderColor: tokens.panelBorder,
      fontSize: 10,
      height: 18,
      horizontalPadding: 6,
    );
    final title = TextPainter(
      text: TextSpan(
        text: board.boardName,
        style: TextStyle(
          color: tokens.text,
          fontSize: 18,
          fontWeight: FontWeight.w700,
          height: 1.12,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: ((titleBottom - 48) / (18 * 1.12)).floor().clamp(1, 4),
      ellipsis: '…',
    )..layout(maxWidth: face.width - 2 * inset);
    title.paint(canvas, Offset(inset, titleBottom - title.height));
    title.dispose();
    canvas.drawLine(
      Offset(inset, dividerY),
      Offset(right, dividerY),
      Paint()..color = tokens.panelBorder,
    );
    final label = TextPainter(
      text: TextSpan(
        text: count == 0 ? 'Add content' : 'Browse',
        style: TextStyle(
          color: tokens.textMuted,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    label.paint(canvas, Offset(right - 15 - label.width, dividerY + 9));
    label.dispose();
    _paintArrowUpRightIcon(
      canvas,
      Rect.fromLTWH(right - 10, dividerY + 11, 10, 10),
      tokens.textMuted,
    );
    canvas.restore();
  }

  static void _paintMoodboardSheetPreview(
    Canvas canvas,
    Rect sheet,
    Radius radius,
    CanvasNode item,
    CanvasRenderTokens tokens,
    CanvasImageCache cache, {
    required int nestedDepth,
  }) {
    if (sheet.isEmpty) return;
    canvas.save();
    canvas.clipRRect(RRect.fromRectAndRadius(sheet, radius));
    if (item.payload is ImagePayload) {
      canvas.translate(sheet.left, sheet.top);
      _paintImage(
        canvas,
        item.copyWith(
          width: sheet.width,
          height: sheet.height,
          payload: (item.payload as ImagePayload).copyWith(fit: 'cover'),
        ),
        imageCache: cache,
      );
    } else if (item.width > 0 && item.height > 0) {
      // Cover-scale non-image tools so their edge fill reaches the exposed
      // right/top slit instead of leaving blank white padding.
      final previewScale = math.max(
        sheet.width / item.width,
        sheet.height / item.height,
      );
      canvas.translate(sheet.center.dx, sheet.center.dy);
      canvas.scale(previewScale);
      canvas.translate(-item.width / 2, -item.height / 2);
      NodePainter.paint(
        canvas,
        item.copyWith(x: 0, y: 0, rotation: 0),
        renderTokens: tokens,
        imageCache: cache,
        nestedDepth: nestedDepth + 1,
      );
    }
    canvas.restore();
  }

  static void _paintNestedBoard(
    Canvas canvas,
    CanvasNode node,
    CanvasRenderTokens renderTokens, {
    int nestedDepth = 0,
  }) {
    final payload = node.payload is NestedBoardPayload
        ? node.payload as NestedBoardPayload
        : NestedBoardPayload();
    final rect = Rect.fromLTWH(0, 0, node.width, node.height);
    final rrect = RRect.fromRectAndRadius(
      rect,
      Radius.circular(renderTokens.panelRadius),
    );

    _paintShadcnCardShell(
      canvas,
      rect,
      renderTokens,
      hasShadow: payload.hasShadow,
    );

    canvas.save();
    canvas.clipRRect(rrect);

    const headerHeight = 34.0;
    canvas.drawRect(
      Rect.fromLTWH(0, 0, node.width, headerHeight),
      Paint()..color = renderTokens.cardMutedSurface,
    );
    canvas.drawLine(
      const Offset(0, headerHeight),
      Offset(node.width, headerHeight),
      Paint()
        ..color = renderTokens.panelBorder
        ..strokeWidth = 1.0,
    );

    _paintLayersIcon(
      canvas,
      const Rect.fromLTWH(10, 10, 14, 14),
      renderTokens.textMuted,
    );

    final count = payload.subNodes.isNotEmpty
        ? payload.subNodes.length
        : payload.childNodeCount;
    final countLabel = '$count';
    final countPainter = TextPainter(
      text: TextSpan(
        text: countLabel,
        style: TextStyle(
          color: renderTokens.textMuted,
          fontSize: 9.5,
          fontWeight: FontWeight.w600,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    final countBadgeWidth = countPainter.width + 12.0;

    final titlePainter = TextPainter(
      text: TextSpan(
        text: payload.boardName.isEmpty ? 'Nested Board' : payload.boardName,
        style: TextStyle(
          color: renderTokens.text,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: max(12.0, node.width - 42.0 - countBadgeWidth));
    titlePainter.paint(
      canvas,
      Offset(30, (headerHeight - titlePainter.height) / 2),
    );

    _paintCardPillBadge(
      canvas,
      Offset(node.width - 10.0 - countBadgeWidth, (headerHeight - 18.0) / 2),
      label: countLabel,
      foreground: renderTokens.textMuted,
      background: renderTokens.cardSurface,
      borderColor: renderTokens.panelBorder,
      fontSize: 9.5,
      height: 18.0,
      horizontalPadding: 6.0,
    );

    // Sub-canvas mini viewport
    if (node.height > 84) {
      final previewRect = Rect.fromLTWH(
        10,
        42,
        node.width - 20,
        node.height - 74,
      );
      final previewRadius = min(8.0, renderTokens.controlRadius);
      final previewRRect = RRect.fromRectAndRadius(
        previewRect,
        Radius.circular(previewRadius),
      );

      canvas.drawRRect(previewRRect, Paint()..color = renderTokens.canvas);
      canvas.drawRRect(
        previewRRect,
        Paint()
          ..color = renderTokens.panelBorder
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0,
      );

      if (payload.showGridPreview) {
        final dotPaint = Paint()
          ..color = renderTokens.canvasGrid.withValues(alpha: 0.75);
        for (
          double gx = previewRect.left + 8;
          gx < previewRect.right - 4;
          gx += 12
        ) {
          for (
            double gy = previewRect.top + 8;
            gy < previewRect.bottom - 4;
            gy += 12
          ) {
            canvas.drawCircle(Offset(gx, gy), 0.75, dotPaint);
          }
        }
      }

      if (payload.subNodes.isNotEmpty && nestedDepth < 2) {
        final fit = computeSubBoardFitTransform(
          subNodes: payload.subNodes,
          subEdges: payload.subEdges,
          viewportRect: previewRect,
        );
        paintSubBoardContents(
          canvas,
          subNodes: payload.subNodes,
          subEdges: payload.subEdges,
          viewportRect: previewRect,
          scale: fit.scale,
          worldOrigin: fit.worldOrigin,
          renderTokens: renderTokens,
          nestedDepth: nestedDepth,
        );
      } else if (payload.subNodes.isEmpty) {
        final emptyPainter = TextPainter(
          text: TextSpan(
            text: payload.description.trim().isNotEmpty
                ? payload.description.trim()
                : 'Empty sub-canvas',
            style: TextStyle(color: renderTokens.textMuted, fontSize: 10),
          ),
          textDirection: TextDirection.ltr,
          maxLines: 2,
          textAlign: TextAlign.center,
          ellipsis: '…',
        )..layout(maxWidth: max(12.0, previewRect.width - 16.0));
        emptyPainter.paint(
          canvas,
          Offset(
            previewRect.left + (previewRect.width - emptyPainter.width) / 2,
            previewRect.top + (previewRect.height - emptyPainter.height) / 2,
          ),
        );
      }
    }

    // Bottom status line
    final footerY = max(10.0, node.height - 23.0);
    const openLabel = 'Open';
    final openPainter = TextPainter(
      text: TextSpan(
        text: openLabel,
        style: TextStyle(
          color: renderTokens.text,
          fontSize: 9.5,
          fontWeight: FontWeight.w600,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    final openTotalWidth = openPainter.width + 13.0;
    final openX = max(10.0, node.width - 10.0 - openTotalWidth);
    openPainter.paint(canvas, Offset(openX, footerY));
    _paintArrowUpRightIcon(
      canvas,
      Rect.fromLTWH(openX + openPainter.width + 2.0, footerY + 1.5, 9.0, 9.0),
      renderTokens.text,
    );

    final tagText = payload.tags.isNotEmpty ? ' • #${payload.tags.first}' : '';
    final summaryText = '$count item${count == 1 ? '' : 's'}$tagText';
    final summaryPainter = TextPainter(
      text: TextSpan(
        text: summaryText,
        style: TextStyle(
          color: renderTokens.textMuted,
          fontSize: 9.5,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: max(10.0, openX - 18.0));
    summaryPainter.paint(canvas, Offset(10, footerY));

    canvas.restore();
  }

  static void _paintTableGrid(
    Canvas canvas,
    CanvasNode node,
    CanvasRenderTokens renderTokens,
  ) {
    final payload = node.payload as TablePayload;
    final rect = Rect.fromLTWH(0, 0, node.width, node.height);
    final rrect = RRect.fromRectAndRadius(
      rect,
      Radius.circular(renderTokens.panelRadius),
    );

    _paintShadcnCardShell(
      canvas,
      rect,
      renderTokens,
      hasShadow: payload.hasShadow,
    );

    canvas.save();
    canvas.clipRRect(rrect);

    final colCount = max(1, payload.columns.length);
    final colWidth = node.width / colCount;
    final hasTitle = payload.name.trim().isNotEmpty;
    final titleBarHeight = hasTitle ? 24.0 : 0.0;
    const headerRowHeight = 28.0;
    const rowHeight = 24.0;
    const summaryHeight = 24.0;

    final gridLinePaint = Paint()
      ..color = renderTokens.panelBorder
      ..strokeWidth = 1.0;
    final subtleColumnLinePaint = Paint()
      ..color = renderTokens.panelBorder.withValues(alpha: 0.6)
      ..strokeWidth = 1.0;

    if (hasTitle) {
      canvas.drawRect(
        Rect.fromLTWH(0, 0, node.width, titleBarHeight),
        Paint()..color = renderTokens.cardSurface,
      );
      final titlePainter = TextPainter(
        text: TextSpan(
          text: payload.name.trim(),
          style: TextStyle(
            color: renderTokens.text,
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: max(10.0, node.width - 20.0));
      titlePainter.paint(
        canvas,
        Offset(10, (titleBarHeight - titlePainter.height) / 2),
      );
      canvas.drawLine(
        Offset(0, titleBarHeight),
        Offset(node.width, titleBarHeight),
        gridLinePaint,
      );
    }

    // Header background
    final headerTop = titleBarHeight;
    canvas.drawRect(
      Rect.fromLTWH(0, headerTop, node.width, headerRowHeight),
      Paint()..color = renderTokens.cardMutedSurface,
    );

    // Header Column Labels & Vertical Dividers
    for (int i = 0; i < colCount; i++) {
      if (i > 0) {
        canvas.drawLine(
          Offset(i * colWidth, headerTop),
          Offset(i * colWidth, node.height),
          subtleColumnLinePaint,
        );
      }
      final colTitle = i < payload.columns.length
          ? payload.columns[i]
          : 'Column ${i + 1}';
      final tp = TextPainter(
        text: TextSpan(
          text: colTitle,
          style: TextStyle(
            color: renderTokens.textMuted,
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: max(8.0, colWidth - 16.0));
      tp.paint(
        canvas,
        Offset(i * colWidth + 8, headerTop + (headerRowHeight - tp.height) / 2),
      );
    }

    // Data Rows
    double rowY = headerTop + headerRowHeight;
    final bottomReserve = payload.showSummaryRow ? summaryHeight : 0.0;

    for (int r = 0; r < payload.rows.length; r++) {
      if (rowY + rowHeight > node.height - bottomReserve) {
        break;
      }

      final row = payload.rows[r];
      if (r % 2 == 1) {
        canvas.drawRect(
          Rect.fromLTWH(0, rowY, node.width, rowHeight),
          Paint()
            ..color = renderTokens.cardMutedSurface.withValues(alpha: 0.35),
        );
      }

      canvas.drawLine(Offset(0, rowY), Offset(node.width, rowY), gridLinePaint);
      for (int c = 0; c < min(colCount, row.length); c++) {
        final cellType = payload.typeForColumn(c);
        final raw = row[c];
        final display = cellType == TableCellType.formula
            ? TableFormula.evaluate(raw, payload)
            : _formatTableCell(raw, cellType);
        final isCheckbox = cellType == TableCellType.checkbox;

        if (isCheckbox) {
          final boxRect = Rect.fromLTWH(c * colWidth + 8, rowY + 5, 14, 14);
          final checked =
              raw.toLowerCase() == 'true' ||
              raw == '1' ||
              raw.toLowerCase() == 'x';
          _paintShadcnCheckbox(canvas, boxRect, checked, renderTokens);
        } else {
          final isInvalid = !_isValidTableCell(raw, cellType);
          final isNumeric =
              cellType == TableCellType.number ||
              cellType == TableCellType.currency ||
              cellType == TableCellType.percentage ||
              cellType == TableCellType.date ||
              cellType == TableCellType.time ||
              cellType == TableCellType.formula;

          if (isInvalid) {
            canvas.drawRect(
              Rect.fromLTWH(
                c * colWidth + 1,
                rowY + 1,
                colWidth - 2,
                rowHeight - 2,
              ),
              Paint()..color = renderTokens.danger.withValues(alpha: 0.10),
            );
            _paintAlertTriangleIcon(
              canvas,
              Rect.fromLTWH(c * colWidth + 7, rowY + 6.5, 11, 11),
              renderTokens.danger,
            );
          }

          final textLeft = c * colWidth + (isInvalid ? 21.0 : 8.0);
          final valPainter = TextPainter(
            text: TextSpan(
              text: isInvalid ? raw : display,
              style: TextStyle(
                color: isInvalid ? renderTokens.danger : renderTokens.text,
                fontSize: 10.5,
                fontFamily: cellType == TableCellType.formula
                    ? AppTypography.monoFamily
                    : null,
                fontFeatures: isNumeric
                    ? const [FontFeature.tabularFigures()]
                    : null,
                fontWeight: isInvalid ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
            textDirection: TextDirection.ltr,
            maxLines: 1,
            ellipsis: '…',
          )..layout(maxWidth: max(6.0, colWidth - (isInvalid ? 27.0 : 14.0)));
          valPainter.paint(
            canvas,
            Offset(textLeft, rowY + (rowHeight - valPainter.height) / 2),
          );
        }
      }
      rowY += rowHeight;
    }

    // Summary Row
    if (payload.showSummaryRow && rowY + summaryHeight <= node.height + 1) {
      final summaryTop = node.height - summaryHeight;
      canvas.drawRect(
        Rect.fromLTWH(0, summaryTop, node.width, summaryHeight),
        Paint()..color = renderTokens.cardMutedSurface,
      );
      canvas.drawLine(
        Offset(0, summaryTop),
        Offset(node.width, summaryTop),
        gridLinePaint,
      );

      for (int c = 0; c < colCount; c++) {
        final cellType = payload.typeForColumn(c);
        String summaryText = '';
        if (cellType == TableCellType.number ||
            cellType == TableCellType.currency ||
            cellType == TableCellType.percentage) {
          double sum = 0;
          for (final r in payload.rows) {
            if (c < r.length) {
              final parsed = double.tryParse(
                r[c].replaceAll(RegExp(r'[^0-9.-]'), ''),
              );
              if (parsed != null) sum += parsed;
            }
          }
          summaryText =
              'Sum ${sum == sum.roundToDouble() ? sum.toInt() : sum.toStringAsFixed(2)}';
        } else if (c == 0) {
          summaryText = 'Total ${payload.rows.length}';
        }

        if (summaryText.isNotEmpty) {
          final sumPainter = TextPainter(
            text: TextSpan(
              text: summaryText,
              style: TextStyle(
                color: renderTokens.text,
                fontSize: 10,
                fontWeight: FontWeight.w600,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            textDirection: TextDirection.ltr,
            maxLines: 1,
            ellipsis: '…',
          )..layout(maxWidth: max(6.0, colWidth - 14.0));
          sumPainter.paint(
            canvas,
            Offset(
              c * colWidth + 8,
              summaryTop + (summaryHeight - sumPainter.height) / 2,
            ),
          );
        }
      }
    }

    canvas.restore();
  }

  static bool _isValidTableCell(String val, TableCellType type) {
    if (val.trim().isEmpty) return true;
    switch (type) {
      case TableCellType.number:
        return double.tryParse(val.trim()) != null;
      case TableCellType.currency:
        final clean = val.replaceAll(RegExp(r'[\$,Rp\s]'), '');
        return double.tryParse(clean) != null;
      case TableCellType.percentage:
        final clean = val.replaceAll(RegExp(r'[%\s]'), '');
        return double.tryParse(clean) != null;
      case TableCellType.date:
        return DateTime.tryParse(val.trim()) != null ||
            RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(val.trim()) ||
            RegExp(r'^\d{1,2}/\d{1,2}/\d{4}$').hasMatch(val.trim());
      case TableCellType.time:
        return RegExp(r'^\d{1,2}:\d{2}(:\d{2})?$').hasMatch(val.trim());
      case TableCellType.formula:
        return val.trim().startsWith('=');
      case TableCellType.checkbox:
      case TableCellType.text:
        return true;
    }
  }

  static String _formatTableCell(String raw, TableCellType type) {
    switch (type) {
      case TableCellType.currency:
        final v = double.tryParse(raw);
        return v == null ? raw : '\$${v.toStringAsFixed(2)}';
      case TableCellType.percentage:
        final v = double.tryParse(raw);
        return v == null ? raw : '${v.toStringAsFixed(1)}%';
      case TableCellType.number:
        return raw;
      case TableCellType.text:
      case TableCellType.checkbox:
      case TableCellType.date:
      case TableCellType.time:
      case TableCellType.formula:
        return raw;
    }
  }

  static void _paintTodoList(
    Canvas canvas,
    CanvasNode node,
    CanvasRenderTokens renderTokens,
  ) {
    final payload = node.payload as TodoListPayload;
    final rect = Rect.fromLTWH(0, 0, node.width, node.height);
    final rrect = RRect.fromRectAndRadius(
      rect,
      Radius.circular(renderTokens.panelRadius),
    );

    _paintShadcnCardShell(
      canvas,
      rect,
      renderTokens,
      hasShadow: payload.hasShadow,
    );

    canvas.save();
    canvas.clipRRect(rrect);

    final primaryTextColor = renderTokens.text;
    final secondaryTextColor = renderTokens.textMuted;

    // Calculate completed statistics
    final totalItems = payload.items.length;
    final completedItems = payload.items.where((i) => i.isDone).length;
    final progress = totalItems > 0 ? (completedItems / totalItems) : 0.0;

    // Filter displayed items according to payload.filterMode
    final displayedItems = payload.items.where((item) {
      if (payload.filterMode == 'active') return !item.isDone;
      if (payload.filterMode == 'completed') return item.isDone;
      return true;
    }).toList();

    // 1. Header Title & Count Pill
    double titleMaxWidth = max(10.0, node.width - 24.0);
    double countBadgeWidth = 0.0;
    if (totalItems > 0) {
      final countLabel = '$completedItems/$totalItems';
      final countPainter = TextPainter(
        text: TextSpan(
          text: countLabel,
          style: TextStyle(
            color: secondaryTextColor,
            fontSize: 9.5,
            fontWeight: FontWeight.w600,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      countBadgeWidth = countPainter.width + 12.0;
      titleMaxWidth = max(10.0, node.width - 30.0 - countBadgeWidth);

      _paintCardPillBadge(
        canvas,
        Offset(node.width - 12.0 - countBadgeWidth, 9),
        label: countLabel,
        foreground: secondaryTextColor,
        background: renderTokens.cardMutedSurface,
        borderColor: renderTokens.panelBorder,
        fontSize: 9.5,
        height: 17.0,
        horizontalPadding: 6.0,
      );
    }

    final titlePainter = TextPainter(
      text: TextSpan(
        text: payload.title.isEmpty ? 'To-do List' : payload.title,
        style: TextStyle(
          color: primaryTextColor,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: titleMaxWidth);
    titlePainter.paint(canvas, const Offset(12, 10));

    double itemY = 28.0;

    // 2. Progress Bar
    if (payload.showProgressBar && totalItems > 0) {
      final barWidth = max(10.0, node.width - 24);
      final barRect = Rect.fromLTWH(12, itemY + 2, barWidth, 4);
      canvas.drawRRect(
        RRect.fromRectAndRadius(barRect, const Radius.circular(2)),
        Paint()..color = renderTokens.cardMutedSurface,
      );

      if (progress > 0) {
        final fillWidth = barWidth * progress.clamp(0.0, 1.0);
        final fillRect = Rect.fromLTWH(12, itemY + 2, fillWidth, 4);
        canvas.drawRRect(
          RRect.fromRectAndRadius(fillRect, const Radius.circular(2)),
          Paint()..color = renderTokens.primaryFill,
        );
      }
      itemY += 14.0;
    } else {
      itemY += 6.0;
    }

    // 3. Render items
    int visibleCount = 0;
    for (int i = 0; i < displayedItems.length; i++) {
      final item = displayedItems[i];
      final hasMeta =
          item.dueDate != null ||
          item.assignee != null ||
          item.priority != TodoPriority.none ||
          item.tags.isNotEmpty;
      final requiredHeight = hasMeta ? 36.0 : 24.0;

      if (itemY + requiredHeight > node.height - 8) {
        final remaining = displayedItems.length - visibleCount;
        if (remaining > 0) {
          final morePainter = TextPainter(
            text: TextSpan(
              text: '+$remaining more',
              style: TextStyle(
                color: secondaryTextColor,
                fontSize: 9.5,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            textDirection: TextDirection.ltr,
          )..layout();
          morePainter.paint(canvas, Offset(12, itemY + 2));
        }
        break;
      }

      visibleCount++;

      // Checkbox Box
      final boxRect = Rect.fromLTWH(12, itemY + 3, 14, 14);
      _paintShadcnCheckbox(canvas, boxRect, item.isDone, renderTokens);

      // Main Item Text & Strikethrough
      final itemPainter = TextPainter(
        text: TextSpan(
          text: item.text.isEmpty ? 'Untitled task' : item.text,
          style: TextStyle(
            color: item.isDone ? secondaryTextColor : primaryTextColor,
            fontSize: 11,
            fontWeight: item.isDone ? FontWeight.w400 : FontWeight.w500,
            decoration: item.isDone ? TextDecoration.lineThrough : null,
            decorationColor: secondaryTextColor,
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: max(10, node.width - 42));
      itemPainter.paint(canvas, Offset(32, itemY + 3));

      // Metadata: Priority, DueDate, Assignee, Tags (vector icons, no emojis)
      if (hasMeta) {
        double metaX = 32.0;
        final metaY = itemY + 18.0;
        final maxMetaRight = node.width - 10.0;

        if (item.priority != TodoPriority.none) {
          final priorityColor = switch (item.priority) {
            TodoPriority.high => renderTokens.danger,
            TodoPriority.medium => renderTokens.warning,
            TodoPriority.low => renderTokens.semanticInfo,
            TodoPriority.none => renderTokens.textMuted,
          };
          final badgeWidth = _paintCardPillBadge(
            canvas,
            Offset(metaX, metaY - 1),
            label: item.priority.label,
            foreground: priorityColor,
            background: Color.alphaBlend(
              priorityColor.withValues(alpha: 0.14),
              renderTokens.cardSurface,
            ),
            borderColor: priorityColor.withValues(alpha: 0.45),
            fontSize: 8.0,
            height: 13.0,
            horizontalPadding: 4.5,
            maxWidth: max(18.0, maxMetaRight - metaX),
            radius: min(4.0, renderTokens.controlRadius * 0.5),
            tabular: false,
          );
          metaX += badgeWidth + 6.0;
        }

        if (item.dueDate != null &&
            item.dueDate!.isNotEmpty &&
            metaX + 18.0 < maxMetaRight) {
          _paintCalendarMicroIcon(
            canvas,
            Rect.fromLTWH(metaX, metaY + 1.0, 9.0, 9.0),
            secondaryTextColor,
          );
          metaX += 11.5;
          final duePainter = TextPainter(
            text: TextSpan(
              text: item.dueDate!,
              style: TextStyle(
                color: secondaryTextColor,
                fontSize: 8.5,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            textDirection: TextDirection.ltr,
            maxLines: 1,
            ellipsis: '…',
          )..layout(maxWidth: max(8.0, maxMetaRight - metaX));
          duePainter.paint(canvas, Offset(metaX, metaY));
          metaX += duePainter.width + 6.0;
        }

        if (item.assignee != null &&
            item.assignee!.isNotEmpty &&
            metaX + 18.0 < maxMetaRight) {
          _paintUserMicroIcon(
            canvas,
            Rect.fromLTWH(metaX, metaY + 1.0, 9.0, 9.0),
            secondaryTextColor,
          );
          metaX += 11.5;
          final assigneePainter = TextPainter(
            text: TextSpan(
              text: item.assignee!,
              style: TextStyle(color: secondaryTextColor, fontSize: 8.5),
            ),
            textDirection: TextDirection.ltr,
            maxLines: 1,
            ellipsis: '…',
          )..layout(maxWidth: max(8.0, maxMetaRight - metaX));
          assigneePainter.paint(canvas, Offset(metaX, metaY));
          metaX += assigneePainter.width + 6.0;
        }

        if (item.tags.isNotEmpty && metaX + 14.0 < maxMetaRight) {
          final tagPainter = TextPainter(
            text: TextSpan(
              text: '#${item.tags.join(" #")}',
              style: TextStyle(color: secondaryTextColor, fontSize: 8.5),
            ),
            textDirection: TextDirection.ltr,
            maxLines: 1,
            ellipsis: '…',
          )..layout(maxWidth: max(8.0, maxMetaRight - metaX));
          tagPainter.paint(canvas, Offset(metaX, metaY));
        }

        itemY += 36.0;
      } else {
        itemY += 24.0;
      }
    }

    // Physical brushed-steel clipboard spring clip at top center of To-do pad.
    if (node.width >= 96 && node.height >= 64) {
      final clipRect = Rect.fromCenter(
        center: Offset(node.width / 2, 4.0),
        width: min(76.0, node.width * 0.36),
        height: 11.0,
      );
      SkeuomorphicCardPainter.paintRaisedKeycap(
        canvas,
        clipRect,
        radius: 5.0,
        color: const Color(0xFF94A3B8),
        skirtHeight: 2.2,
      );
      SkeuomorphicCardPainter.paintCornerScrew(
        canvas,
        Offset(clipRect.left + 8, clipRect.center.dy),
        2.0,
        const Color(0xFFE2E8F0),
        angle: 0.3,
      );
      SkeuomorphicCardPainter.paintCornerScrew(
        canvas,
        Offset(clipRect.right - 8, clipRect.center.dy),
        2.0,
        const Color(0xFFE2E8F0),
        angle: -0.5,
      );
    }

    canvas.restore();
  }

  static void _paintDocument(Canvas canvas, CanvasNode node) {
    final payload = node.payload as DocumentPayload;
    final rect = Rect.fromLTWH(0, 0, node.width, node.height);

    // Layered physical paper folio stack + warm cotton sheet finish.
    final isDarkDoc = payload.backgroundColor.computeLuminance() < 0.45;
    final backEdge = rect.shift(const Offset(3, 4));
    canvas.drawRRect(
      RRect.fromRectAndRadius(backEdge, Radius.circular(payload.cornerRadius)),
      Paint()
        ..color = Color.lerp(
          payload.backgroundColor,
          const Color(0xFF0F172A),
          isDarkDoc ? 0.35 : 0.14,
        )!,
    );
    SkeuomorphicCardPainter.paintMachinedChassis(
      canvas,
      rect,
      radius: max(8.0, payload.cornerRadius),
      baseColor: payload.backgroundColor,
      isDark: isDarkDoc,
      rimTint: payload.borderWidth > 0 ? payload.borderColor : null,
    );

    // Determine text colors based on card background brightness
    final isDarkCard = payload.backgroundColor.computeLuminance() < 0.5;
    final defaultTitleColor = isDarkCard
        ? const Color(0xFFF3F4F6)
        : const Color(0xFF111827);
    final defaultTextColor = isDarkCard
        ? const Color(0xFFD1D5DB)
        : const Color(0xFF374151);
    final defaultSubColor = isDarkCard
        ? const Color(0xFF9CA3AF)
        : const Color(0xFF6B7280);

    // Render document content directly matching editor page
    double y = 14.0;
    for (final block in payload.blocks) {
      if (y + 14 > node.height - 22) break;

      final text = block.plainText;
      if (text.isEmpty || text.trim().isEmpty) {
        y += 18.0; // Preserve blank lines
        continue;
      }

      final inlineSpans = <InlineSpan>[];
      for (final span in block.spans) {
        if (span.text.isEmpty) continue;
        inlineSpans.add(
          TextSpan(
            text: span.text,
            style: TextStyle(
              color:
                  span.color ??
                  (block.type == RichTextBlockType.heading
                      ? defaultTitleColor
                      : block.type == RichTextBlockType.quote
                      ? defaultSubColor
                      : defaultTextColor),
              fontSize: block.type == RichTextBlockType.heading ? 13 : 11,
              fontWeight: (block.type == RichTextBlockType.heading || span.bold)
                  ? FontWeight.bold
                  : FontWeight.normal,
              fontStyle: (span.italic || block.type == RichTextBlockType.quote)
                  ? FontStyle.italic
                  : FontStyle.normal,
              decoration: TextDecoration.combine([
                if (span.underline || span.linkUrl != null)
                  TextDecoration.underline,
                if (span.strikethrough) TextDecoration.lineThrough,
              ]),
              backgroundColor: span.highlight,
              fontFamily: block.type == RichTextBlockType.code
                  ? 'monospace'
                  : null,
            ),
          ),
        );
      }

      final prefix = switch (block.type) {
        RichTextBlockType.bullet => '• ',
        RichTextBlockType.numbered => '1. ',
        RichTextBlockType.quote => '│ ',
        _ => '',
      };

      final blockSpan = TextSpan(
        text: prefix,
        style: TextStyle(
          color: defaultSubColor,
          fontSize: block.type == RichTextBlockType.heading ? 13 : 11,
          fontWeight: block.type == RichTextBlockType.heading
              ? FontWeight.bold
              : FontWeight.normal,
        ),
        children: inlineSpans,
      );

      final tp = TextPainter(
        text: blockSpan,
        textDirection: TextDirection.ltr,
        maxLines: 4,
        ellipsis: '…',
      )..layout(maxWidth: max(10.0, node.width - 24));

      if (block.type == RichTextBlockType.code) {
        final bgPaint = Paint()
          ..color = isDarkCard
              ? const Color(0xFF282B36)
              : const Color(0xFFF3F4F6);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(10, y - 2, node.width - 20, tp.height + 4),
            const Radius.circular(3),
          ),
          bgPaint,
        );
        tp.paint(canvas, Offset(14, y));
        y += tp.height + 8;
      } else {
        tp.paint(canvas, Offset(12, y));
        y += tp.height + (block.type == RichTextBlockType.heading ? 6 : 4);
      }
    }

    // Footer hint
    final hintSpan = TextSpan(
      text: 'Double-click to open document',
      style: TextStyle(
        color: defaultSubColor.withValues(alpha: 0.6),
        fontSize: 9,
        fontStyle: FontStyle.italic,
      ),
    );
    final hintPainter = TextPainter(
      text: hintSpan,
      textDirection: TextDirection.ltr,
    )..layout();
    hintPainter.paint(canvas, Offset(12, max(12.0, node.height - 18)));
  }

  static void _paintMermaid(
    Canvas canvas,
    CanvasNode node, {
    CanvasRenderTokens renderTokens = CanvasRenderTokens.dark,
  }) {
    final payload = node.payload as MermaidPayload;
    final rect = Rect.fromLTWH(0, 0, node.width, node.height);
    final cardBg = renderTokens.cardSurface;
    final primaryInk = ensureWcagTextContrast(renderTokens.text, cardBg);
    final mutedInk = ensureWcagTextContrast(
      renderTokens.textMuted,
      cardBg,
      darkFallback: const Color(0xFF475569),
      lightFallback: const Color(0xFFCBD5E1),
    );
    final border = Paint()
      ..color = renderTokens.panelBorder
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    canvas.drawRect(rect, Paint()..color = cardBg);
    canvas.drawRect(rect, border);

    final title = payload.diagramType == 'unknown'
        ? 'Mermaid diagram'
        : payload.diagramType;
    final painter = TextPainter(
      text: TextSpan(
        text: title,
        style: TextStyle(
          color: primaryInk,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: max(0.0, node.width - 24.0));
    painter.paint(canvas, const Offset(12, 10));

    final status = payload.lastError == null
        ? 'Preview unavailable'
        : 'Mermaid error';
    final statusPainter = TextPainter(
      text: TextSpan(
        text: status,
        style: TextStyle(color: mutedInk, fontSize: 11),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 2,
      ellipsis: '…',
    )..layout(maxWidth: max(0.0, node.width - 24.0));
    statusPainter.paint(canvas, Offset(12, max(32, node.height / 2 - 8)));
  }

  static void _paintEmbed(Canvas canvas, CanvasNode node) {
    final payload = node.payload as EmbedPayload;
    final rect = Rect.fromLTWH(0, 0, node.width, node.height);

    // Anodized hardware embed frame with corner screws and recessed glass bay.
    SkeuomorphicCardPainter.paintMachinedChassis(
      canvas,
      rect,
      radius: 12.0,
      baseColor: const Color(0xFF1F2937),
      isDark: true,
      drawScrews: true,
      screwInset: 8.0,
      screwRadius: 2.4,
      rimTint: const Color(0xFFF59E0B).withValues(alpha: 0.55),
    );
    final embedWell = rect.deflate(6.0);
    SkeuomorphicCardPainter.paintRecessedWell(
      canvas,
      embedWell,
      radius: 8.0,
      fillColor: const Color(0xFF0B1120),
      isDark: true,
    );

    final center = Offset(node.width / 2, node.height / 2 - 10);
    SkeuomorphicCardPainter.paintLedDome(
      canvas,
      center,
      19.0,
      const Color(0xFFF59E0B),
    );
    final playPath = Path()
      ..moveTo(center.dx - 5, center.dy - 8)
      ..lineTo(center.dx + 8, center.dy)
      ..lineTo(center.dx - 5, center.dy + 8)
      ..close();
    canvas.drawPath(playPath, Paint()..color = Colors.black87);

    final titleSpan = TextSpan(
      text: '▶ ${payload.provider} Embed',
      style: const TextStyle(
        color: Color(0xFFFBBF24),
        fontSize: 12,
        fontWeight: FontWeight.bold,
      ),
    );
    final titlePainter = TextPainter(
      text: titleSpan,
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '..',
    )..layout(maxWidth: max(10, node.width - 24));
    titlePainter.paint(canvas, const Offset(12, 12));

    final urlSpan = TextSpan(
      text: payload.title ?? payload.url,
      style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 10),
    );
    final urlPainter = TextPainter(
      text: urlSpan,
      textDirection: TextDirection.ltr,
      maxLines: 2,
      ellipsis: '..',
    )..layout(maxWidth: max(10, node.width - 24));
    urlPainter.paint(canvas, Offset(12, node.height - 34));
  }

  static bool _drawingLayerVisible(
    DrawingPaperPayload payload,
    DrawingLayer layer,
  ) {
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

  static void _paintDrawingPaperOverlays(
    Canvas canvas,
    DrawingPaperPayload payload,
  ) => DrawingPaperRenderer.paintOverlays(canvas, payload);

  static void _paintDrawingPaperWorkspace(
    Canvas canvas,
    CanvasNode node,
    DrawingPaperPayload payload, {
    required CanvasImageCache imageCache,
  }) {
    final workspaceBounds = DrawingPaperRenderer.workspaceBounds(payload);
    if (workspaceBounds.isEmpty) return;
    final rect = Rect.fromLTWH(0, 0, node.width, node.height);

    final shadowPath = Path()..addRect(rect);
    canvas.drawShadow(shadowPath, Colors.black, 8.0, true);
    canvas.drawRect(rect, Paint()..color = payload.paperColor);

    if (payload.showMangaBleed ||
        payload.presetName.toLowerCase().contains('manga')) {
      final bleedMargin = node.width * 0.05;
      final safeRect = Rect.fromLTWH(
        bleedMargin,
        bleedMargin,
        node.width - bleedMargin * 2,
        node.height - bleedMargin * 2,
      );
      canvas.drawRect(
        safeRect,
        Paint()
          ..color = const Color(0xFF38BDF8).withValues(alpha: 0.4)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0,
      );
    }

    final scaleX = node.width / max(1.0, workspaceBounds.width);
    final scaleY = node.height / max(1.0, workspaceBounds.height);
    final previewReference = _workspacePreviewReference(payload, node.id);
    final cachedPreview = imageCache.getImage(previewReference);
    canvas.save();
    canvas.clipRect(rect);
    if (cachedPreview != null) {
      canvas.drawImageRect(
        cachedPreview,
        Rect.fromLTWH(
          0,
          0,
          cachedPreview.width.toDouble(),
          cachedPreview.height.toDouble(),
        ),
        rect,
        Paint()..filterQuality = FilterQuality.high,
      );
    } else {
      DrawingPaperRenderer.paintWorkspaceVectorContent(
        canvas,
        payload,
        bounds: workspaceBounds,
        scaleX: scaleX,
        scaleY: scaleY,
      );
    }
    canvas.restore();

    canvas.drawRect(
      rect,
      Paint()
        ..color = const Color(0xFF94A3B8).withValues(alpha: 0.8)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );

    final tagRect = Rect.fromLTWH(0, -22, min(node.width, 180.0), 20);
    canvas.drawRRect(
      RRect.fromRectAndCorners(
        tagRect,
        topLeft: const Radius.circular(4),
        topRight: const Radius.circular(4),
      ),
      Paint()..color = const Color(0xFF1E293B),
    );
    final infoSpan = TextSpan(
      text: '📄 ${payload.presetName} (${payload.dpi.toInt()} DPI)',
      style: const TextStyle(
        color: Color(0xFFF97316),
        fontSize: 10,
        fontWeight: FontWeight.bold,
      ),
    );
    final textPainter = TextPainter(
      text: infoSpan,
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: 170);
    textPainter.paint(canvas, const Offset(6, -18));
  }

  static void _paintDrawingPaper(
    Canvas canvas,
    CanvasNode node, {
    required CanvasImageCache imageCache,
  }) {
    final payload = node.payload as DrawingPaperPayload;
    if (payload.studioPages.isNotEmpty) {
      _paintDrawingPaperWorkspace(
        canvas,
        node,
        payload,
        imageCache: imageCache,
      );
      return;
    }
    final rect = Rect.fromLTWH(0, 0, node.width, node.height);

    // 1. Drop shadow fisik kertas
    final shadowPath = Path()..addRect(rect);
    canvas.drawShadow(shadowPath, Colors.black, 8.0, true);

    // 2. Background Kertas
    canvas.drawRect(rect, Paint()..color = payload.paperColor);

    // 3. Border presisi kertas
    canvas.drawRect(
      rect,
      Paint()
        ..color = const Color(0xFF94A3B8).withValues(alpha: 0.8)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );

    // 4. Safe Bleed line guide jika manga page
    if (payload.showMangaBleed ||
        payload.presetName.toLowerCase().contains('manga')) {
      final bleedMargin = node.width * 0.05;
      final safeRect = Rect.fromLTWH(
        bleedMargin,
        bleedMargin,
        node.width - bleedMargin * 2,
        node.height - bleedMargin * 2,
      );
      canvas.drawRect(
        safeRect,
        Paint()
          ..color = const Color(0xFF38BDF8).withValues(alpha: 0.4)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0,
      );
    }

    // 5. Render Layers preview (strokes scaling)
    final scaleX = node.width / max(1.0, payload.pixelWidth);
    final scaleY = node.height / max(1.0, payload.pixelHeight);
    final previewReference = _workspacePreviewReference(payload, node.id);
    final cachedPreview = imageCache.getImage(previewReference);

    canvas.save();
    canvas.clipRect(rect);
    if (cachedPreview != null) {
      canvas.drawImageRect(
        cachedPreview,
        Rect.fromLTWH(
          0,
          0,
          cachedPreview.width.toDouble(),
          cachedPreview.height.toDouble(),
        ),
        rect,
        Paint()..filterQuality = FilterQuality.high,
      );
    } else {
      canvas.scale(scaleX, scaleY);

      for (final layer in payload.layers.reversed) {
        if (!_drawingLayerVisible(payload, layer)) continue;
        final layerOpacity = layer.opacity.clamp(0.0, 1.0);
        if (layerOpacity <= 0.0) continue;

        for (final stroke in layer.strokes) {
          DrawingPaperRenderer.paintStudioStroke(
            canvas,
            stroke,
            paperColor: payload.paperColor,
            layerOpacity: layerOpacity,
          );
        }
      }
      _paintDrawingPaperOverlays(canvas, payload);
    }
    canvas.restore();

    // 6. Header Tag Preset Kertas di atas sudut kiri
    final tagRect = Rect.fromLTWH(0, -22, min(node.width, 180.0), 20);
    canvas.drawRRect(
      RRect.fromRectAndCorners(
        tagRect,
        topLeft: const Radius.circular(4),
        topRight: const Radius.circular(4),
      ),
      Paint()..color = const Color(0xFF1E293B),
    );

    final infoSpan = TextSpan(
      text: '📄 ${payload.presetName} (${payload.dpi.toInt()} DPI)',
      style: const TextStyle(
        color: Color(0xFFF97316),
        fontSize: 10,
        fontWeight: FontWeight.bold,
      ),
    );
    final tp = TextPainter(text: infoSpan, textDirection: TextDirection.ltr)
      ..layout(maxWidth: 170);
    tp.paint(canvas, const Offset(6, -18));
  }

  static Color _codeTokenColor(CodeTokenKind kind) {
    return switch (kind) {
      CodeTokenKind.keyword => const Color(0xFFC084FC),
      CodeTokenKind.string => const Color(0xFF86EFAC),
      CodeTokenKind.comment => const Color(0xFF64748B),
      CodeTokenKind.number => const Color(0xFFFCA5A5),
      CodeTokenKind.plain => const Color(0xFFE2E8F0),
    };
  }

  static (Color base, Color headerTop, Color headerBottom, bool isDark)
  _codeBlockThemePalette(String theme) => switch (theme) {
    'light' => (
      const Color(0xFFF8FAFC),
      const Color(0xFFE2E8F0),
      const Color(0xFFF1F5F9),
      false,
    ),
    'nord' => (
      const Color(0xFF2E3440),
      const Color(0xFF3B4252),
      const Color(0xFF2E3440),
      true,
    ),
    'dracula' => (
      const Color(0xFF282A36),
      const Color(0xFF44475A),
      const Color(0xFF282A36),
      true,
    ),
    'monokai' => (
      const Color(0xFF272822),
      const Color(0xFF3E3D32),
      const Color(0xFF272822),
      true,
    ),
    'blueprint' => (
      const Color(0xFF10205F),
      const Color(0xFF1A3280),
      const Color(0xFF10205F),
      true,
    ),
    _ => (
      const Color(0xFF1E293B),
      const Color(0xFF334155),
      const Color(0xFF1E293B),
      true,
    ),
  };

  static void _paintCodeBlock(Canvas canvas, CanvasNode node) {
    final payload = node.payload is CodeBlockPayload
        ? node.payload as CodeBlockPayload
        : CodeBlockPayload();

    final rect = Rect.fromLTWH(0, 0, node.width, node.height);
    final rrect = RRect.fromRectAndRadius(
      rect,
      Radius.circular(payload.cornerRadius),
    );
    final (baseColor, headerTop, headerBottom, isDarkTheme) =
        _codeBlockThemePalette(payload.codeTheme);

    // Machined terminal enclosure with themed surface.
    SkeuomorphicCardPainter.paintMachinedChassis(
      canvas,
      rect,
      radius: payload.cornerRadius,
      baseColor: baseColor,
      isDark: isDarkTheme,
      drawScrews: true,
      screwInset: 8.5,
      screwRadius: 2.6,
    );
    if (payload.borderWidth > 0) {
      canvas.drawRRect(
        rrect,
        Paint()
          ..color = payload.borderColor ?? const Color(0xFF6366F1)
          ..style = PaintingStyle.stroke
          ..strokeWidth = payload.borderWidth,
      );
    }

    canvas.save();
    canvas.clipRRect(rrect);

    const headerHeight = 36.0;
    final headerRect = Rect.fromLTWH(0, 0, node.width, headerHeight);
    canvas.drawRect(
      headerRect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [headerTop, headerBottom],
        ).createShader(headerRect),
    );

    // Three glossy 3D glass status LEDs.
    SkeuomorphicCardPainter.paintLedDome(
      canvas,
      const Offset(22, 18),
      4.0,
      const Color(0xFFEF4444),
    );
    SkeuomorphicCardPainter.paintLedDome(
      canvas,
      const Offset(35, 18),
      4.0,
      const Color(0xFFF59E0B),
    );
    SkeuomorphicCardPainter.paintLedDome(
      canvas,
      const Offset(48, 18),
      4.0,
      const Color(0xFF10B981),
    );

    // Language recessed LCD readout pill on right of header.
    final langLabel =
        (payload.language.trim().isEmpty ? 'TEXT' : payload.language.trim())
            .toUpperCase();
    final langTp = TextPainter(
      text: TextSpan(
        text: langLabel,
        style: const TextStyle(
          color: Color(0xFF93C5FD),
          fontSize: 9.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.7,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: max(24.0, node.width * 0.35));

    final pillWidth = langTp.width + 14;
    const pillHeight = 20.0;
    final pillRect = Rect.fromLTWH(
      max(16.0, node.width - pillWidth - 18),
      (headerHeight - pillHeight) / 2,
      pillWidth,
      pillHeight,
    );
    SkeuomorphicCardPainter.paintRecessedWell(
      canvas,
      pillRect,
      radius: 5.0,
      fillColor: const Color(0xFF0A1220),
      isDark: true,
    );
    langTp.paint(
      canvas,
      Offset(
        pillRect.left + 7,
        pillRect.top + (pillHeight - langTp.height) / 2,
      ),
    );

    // Engraved title beside status LEDs.
    final titleText = payload.title.trim().isEmpty
        ? 'Code Block'
        : payload.title.trim();
    final titleMaxWidth = max(24.0, pillRect.left - 66);
    final titleTp = TextPainter(
      text: TextSpan(
        text: titleText,
        style: const TextStyle(
          color: Color(0xFFE2E8F0),
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: titleMaxWidth);
    titleTp.paint(canvas, Offset(60, (headerHeight - titleTp.height) / 2));

    // Recessed obsidian code screen well.
    final screenRect = Rect.fromLTWH(
      7,
      headerHeight,
      max(12.0, node.width - 14),
      max(12.0, node.height - headerHeight - 8),
    );
    SkeuomorphicCardPainter.paintRecessedWell(
      canvas,
      screenRect,
      radius: 8.0,
      fillColor: const Color(0xFF090F1A),
      isDark: true,
    );
    final bodyTop = headerHeight + 10;
    final bodyBottom = node.height - 10;
    final gutterWidth = payload.showLineNumbers ? 36.0 : 0.0;
    if (payload.showLineNumbers) {
      canvas.drawRect(
        Rect.fromLTWH(
          0,
          headerHeight,
          gutterWidth,
          max(0.0, node.height - headerHeight),
        ),
        Paint()..color = const Color(0xFF0B1220),
      );
      canvas.drawLine(
        Offset(gutterWidth, headerHeight),
        Offset(gutterWidth, node.height),
        Paint()
          ..color = const Color(0xFF1E293B)
          ..strokeWidth = 1,
      );
    }

    final codeLeft = gutterWidth + 12;
    final codeMaxWidth = max(20.0, node.width - codeLeft - 12);
    const lineHeight = 18.0;
    final rawLines = payload.code.isEmpty
        ? const ['// Empty code block']
        : payload.code.split('\n');

    var y = bodyTop;
    for (var i = 0; i < rawLines.length; i++) {
      if (y + lineHeight > bodyBottom + 4) break;
      final line = rawLines[i];

      if (payload.showLineNumbers) {
        final numTp = TextPainter(
          text: TextSpan(
            text: '${i + 1}',
            style: const TextStyle(
              color: Color(0xFF64748B),
              fontSize: 11,
              fontFamily: 'monospace',
            ),
          ),
          textDirection: TextDirection.ltr,
          maxLines: 1,
        )..layout();
        numTp.paint(
          canvas,
          Offset(
            gutterWidth - numTp.width - 8,
            y + (lineHeight - numTp.height) / 2,
          ),
        );
      }

      final tokens = CodeBlockHighlighter.tokenizeLine(line, payload.language);
      final spans = tokens.isEmpty
          ? const [
              TextSpan(
                text: ' ',
                style: TextStyle(
                  color: Color(0xFFE2E8F0),
                  fontSize: 12,
                  fontFamily: 'monospace',
                ),
              ),
            ]
          : [
              for (final token in tokens)
                TextSpan(
                  text: token.text,
                  style: TextStyle(
                    color: _codeTokenColor(token.kind),
                    fontSize: 12,
                    fontFamily: 'monospace',
                    fontStyle: token.kind == CodeTokenKind.comment
                        ? FontStyle.italic
                        : FontStyle.normal,
                    fontWeight: token.kind == CodeTokenKind.keyword
                        ? FontWeight.w600
                        : FontWeight.normal,
                  ),
                ),
            ];

      final lineTp = TextPainter(
        text: TextSpan(children: spans),
        textDirection: TextDirection.ltr,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: codeMaxWidth);
      lineTp.paint(
        canvas,
        Offset(codeLeft, y + (lineHeight - lineTp.height) / 2),
      );

      y += lineHeight;
    }

    canvas.restore();

    // Outer border
    canvas.drawRRect(
      rrect,
      Paint()
        ..color = const Color(0xFF334155)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
  }

  static void _paintFlipCard(Canvas canvas, CanvasNode node) {
    final payload = node.payload is FlipCardPayload
        ? node.payload as FlipCardPayload
        : FlipCardPayload();

    final rect = Rect.fromLTWH(0, 0, node.width, node.height);
    final rrect = RRect.fromRectAndRadius(
      rect,
      Radius.circular(payload.cornerRadius),
    );
    final fillColor = payload.isFlipped
        ? payload.backColor
        : payload.frontColor;
    final isDarkCard = fillColor.computeLuminance() <= 0.5;
    final textColor =
        payload.textColor ??
        (isDarkCard ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A));

    // Visible back card peeking subtly behind the front card like a real flashcard.
    final underCardColor = payload.isFlipped
        ? payload.frontColor
        : payload.backColor;
    final underRect = Rect.fromLTWH(2, 4, max(0, node.width - 4), node.height);
    canvas.drawRRect(
      RRect.fromRectAndRadius(underRect, Radius.circular(payload.cornerRadius)),
      Paint()..color = Color.lerp(underCardColor, Colors.black, 0.22)!,
    );

    // Heavy matte linen index cardstock face with subtle directional sheen.
    SkeuomorphicCardPainter.paintMachinedChassis(
      canvas,
      rect,
      radius: payload.cornerRadius,
      baseColor: fillColor,
      isDark: isDarkCard,
      rimTint: textColor.withValues(alpha: 0.20),
    );
    if (payload.borderWidth > 0) {
      canvas.drawRRect(
        rrect,
        Paint()
          ..color = payload.borderColor ?? textColor.withValues(alpha: 0.4)
          ..style = PaintingStyle.stroke
          ..strokeWidth = payload.borderWidth,
      );
    }

    canvas.save();
    canvas.clipRRect(rrect);

    // Horizontal index-card ruling lines for tactile cardstock authenticity.
    final rulePaint = Paint()
      ..color = textColor.withValues(alpha: isDarkCard ? 0.08 : 0.07)
      ..strokeWidth = 0.8;
    for (double ry = 42.0; ry < node.height - 14; ry += 22.0) {
      canvas.drawLine(Offset(14, ry), Offset(node.width - 14, ry), rulePaint);
    }

    // Accent header margin rule like a physical study card.
    canvas.drawLine(
      const Offset(0, 32),
      Offset(node.width, 32),
      Paint()
        ..color =
            (payload.isFlipped
                    ? const Color(0xFF0D9488)
                    : const Color(0xFFE11D48))
                .withValues(alpha: 0.36)
        ..strokeWidth = 1.2,
    );

    // Embossed brass/paper stamp badge (FRONT / BACK).
    final badgeText = payload.isFlipped ? 'BACK' : 'FRONT';
    final badgeTp = TextPainter(
      text: TextSpan(
        text: badgeText,
        style: TextStyle(
          color: textColor.withValues(alpha: 0.85),
          fontSize: 9.0,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.9,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();

    final badgeWidth = badgeTp.width + 14;
    const badgeHeight = 18.0;
    final badgeRect = Rect.fromLTWH(
      max(8.0, node.width - badgeWidth - 10),
      7,
      badgeWidth,
      badgeHeight,
    );
    SkeuomorphicCardPainter.paintRecessedWell(
      canvas,
      badgeRect,
      radius: 9.0,
      fillColor: Color.lerp(fillColor, textColor, 0.06)!,
      isDark: isDarkCard,
    );
    badgeTp.paint(
      canvas,
      Offset(
        badgeRect.left + 7,
        badgeRect.top + (badgeHeight - badgeTp.height) / 2,
      ),
    );

    // Binder punch eyelet on left header corner.
    if (node.width >= 90) {
      SkeuomorphicCardPainter.paintBrassGrommet(
        canvas,
        const Offset(18, 16),
        5.0,
        isDarkCard ? const Color(0xFF0F172A) : const Color(0xFFE2E8F0),
      );
    }

    // Card face text
    final displayText = payload.isFlipped
        ? payload.backText
        : payload.frontText;
    final contentWidth = max(24.0, node.width - 32);
    final contentMaxHeight = max(20.0, node.height - 48);
    final textTp = TextPainter(
      text: TextSpan(
        text: displayText,
        style: TextStyle(
          color: textColor,
          fontSize: payload.fontSize,
          fontWeight: FontWeight.w600,
          height: 1.35,
        ),
      ),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
      maxLines: max(1, (contentMaxHeight / 20).floor()),
      ellipsis: '…',
    )..layout(maxWidth: contentWidth);

    textTp.paint(
      canvas,
      Offset(
        (node.width - textTp.width) / 2,
        max(34.0, (node.height - textTp.height) / 2),
      ),
    );

    canvas.restore();
  }

  static IconData _actionButtonIcon(CanvasActionButtonType type) {
    return switch (type) {
      CanvasActionButtonType.jumpToFrame => LucideIcons.focus,
      CanvasActionButtonType.jumpToBookmark => LucideIcons.bookmark,
      CanvasActionButtonType.runCommand => LucideIcons.zap,
      CanvasActionButtonType.openUrl => LucideIcons.externalLink,
    };
  }

  static void _paintActionButton(Canvas canvas, CanvasNode node) {
    final payload = node.payload is ActionButtonPayload
        ? node.payload as ActionButtonPayload
        : ActionButtonPayload();

    final rect = Rect.fromLTWH(0, 0, node.width, node.height);
    final radius = min(node.height / 2, payload.cornerRadius);
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(radius));
    final fgColor =
        payload.textColor ??
        (payload.accentColor.computeLuminance() > 0.55
            ? const Color(0xFF0F172A)
            : Colors.white);

    // Recessed mechanical switch collar housing around the tactile keycap.
    final collarRect = rect.inflate(3.0);
    SkeuomorphicCardPainter.paintRecessedWell(
      canvas,
      collarRect,
      radius: radius + 3.0,
      fillColor: Color.lerp(
        payload.accentColor,
        const Color(0xFF0B1120),
        0.72,
      )!,
      isDark: true,
    );

    // Physical extruded 3D domed push-button keycap (or gradient fill).
    if (payload.gradientEndColor != null) {
      canvas.drawRRect(
        rrect,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [payload.accentColor, payload.gradientEndColor!],
          ).createShader(rect),
      );
    } else {
      SkeuomorphicCardPainter.paintRaisedKeycap(
        canvas,
        rect.deflate(0.5),
        radius: radius,
        color: payload.accentColor,
        skirtHeight: 4.5,
      );
    }
    if (payload.borderWidth > 0) {
      canvas.drawRRect(
        rrect,
        Paint()
          ..color = payload.borderColor ?? fgColor.withValues(alpha: 0.45)
          ..style = PaintingStyle.stroke
          ..strokeWidth = payload.borderWidth,
      );
    }

    canvas.save();
    canvas.clipRRect(rrect);

    final iconData = _actionButtonIcon(payload.actionType);
    final iconSize = min(18.0, max(12.0, node.height * 0.42));
    final iconTp = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(iconData.codePoint),
        style: TextStyle(
          color: fgColor,
          fontSize: iconSize,
          fontFamily: iconData.fontFamily,
          package: iconData.fontPackage,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    final labelText = payload.label.trim().isEmpty
        ? 'Run Action'
        : payload.label.trim();
    const gap = 8.0;
    final maxLabelWidth = max(20.0, node.width - iconTp.width - gap - 28);
    final labelTp = TextPainter(
      text: TextSpan(
        text: labelText,
        style: TextStyle(
          color: fgColor,
          fontSize: payload.fontSize,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.1,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: maxLabelWidth);

    final totalWidth = iconTp.width + gap + labelTp.width;
    final startX = max(12.0, (node.width - totalWidth) / 2);

    iconTp.paint(canvas, Offset(startX, (node.height - iconTp.height) / 2));
    labelTp.paint(
      canvas,
      Offset(startX + iconTp.width + gap, (node.height - labelTp.height) / 2),
    );

    canvas.restore();
  }

  static void _paintMatrix2x2(
    Canvas canvas,
    CanvasNode node, {
    CanvasRenderTokens renderTokens = CanvasRenderTokens.dark,
  }) {
    final payload = node.payload is Matrix2x2Payload
        ? node.payload as Matrix2x2Payload
        : Matrix2x2Payload();

    final width = max(1.0, node.width);
    final height = max(1.0, node.height);
    final rect = Rect.fromLTWH(0, 0, width, height);
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(14));

    // Soft card drop shadow
    canvas.drawRRect(
      rrect.shift(const Offset(0, 4)),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.08)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10),
    );

    // Framed 2x2 pinboard chassis with corner screws.
    SkeuomorphicCardPainter.paintMachinedChassis(
      canvas,
      rect,
      radius: 14.0,
      baseColor: const Color(0xFFFFFFFF),
      isDark: false,
      drawScrews: true,
      screwInset: 8.0,
      screwRadius: 2.4,
      rimTint: renderTokens.panelBorder,
    );

    canvas.save();
    canvas.clipRRect(rrect);

    final headerHeight = min(40.0, height * 0.22);
    final headerRect = Rect.fromLTWH(0, 0, width, headerHeight);
    canvas.drawRect(headerRect, Paint()..color = const Color(0xFFF8FAFC));
    canvas.drawLine(
      Offset(0, headerHeight),
      Offset(width, headerHeight),
      Paint()
        ..color = const Color(0xFFE2E8F0)
        ..strokeWidth = 1,
    );

    // Header title
    final titleText = payload.title.trim().isEmpty
        ? 'Prioritization Matrix'
        : payload.title.trim();
    final titleTp = TextPainter(
      text: TextSpan(
        text: titleText,
        style: const TextStyle(
          color: Color(0xFF0F172A),
          fontSize: 13.5,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.1,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: max(20.0, width - 32));
    titleTp.paint(canvas, Offset(16, (headerHeight - titleTp.height) / 2));

    // Plot area with gutters for Y (left) and X (bottom) axis labels
    final leftGutter = min(30.0, width * 0.14);
    final bottomGutter = min(28.0, height * 0.14);
    const rightPad = 14.0;
    const topPad = 12.0;
    final plotLeft = leftGutter;
    final plotTop = headerHeight + topPad;
    final plotWidth = max(4.0, width - plotLeft - rightPad);
    final plotHeight = max(4.0, height - plotTop - bottomGutter);
    final plotRect = Rect.fromLTWH(plotLeft, plotTop, plotWidth, plotHeight);

    final halfW = plotRect.width / 2;
    final halfH = plotRect.height / 2;
    final quadrantRects = [
      Rect.fromLTWH(plotRect.left, plotRect.top, halfW, halfH),
      Rect.fromLTWH(plotRect.left + halfW, plotRect.top, halfW, halfH),
      Rect.fromLTWH(plotRect.left, plotRect.top + halfH, halfW, halfH),
      Rect.fromLTWH(plotRect.left + halfW, plotRect.top + halfH, halfW, halfH),
    ];

    // Fill 2x2 tinted quadrants
    for (var i = 0; i < 4; i++) {
      final qRect = quadrantRects[i];
      canvas.drawRect(qRect, Paint()..color = payload.quadrantColors[i]);
    }

    // Crisp outer plot border
    canvas.drawRect(
      plotRect,
      Paint()
        ..color = const Color(0xFFCBD5E1)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );

    // Crisp center axis lines
    final axisPaint = Paint()
      ..color = const Color(0xFF475569)
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;

    final centerX = plotRect.center.dx;
    final centerY = plotRect.center.dy;
    canvas.drawLine(
      Offset(centerX, plotRect.top),
      Offset(centerX, plotRect.bottom),
      axisPaint,
    );
    canvas.drawLine(
      Offset(plotRect.left, centerY),
      Offset(plotRect.right, centerY),
      axisPaint,
    );

    // Subtle directional arrowheads on top of Y-axis and right of X-axis
    const arrowLen = 5.0;
    final yArrow = Path()
      ..moveTo(centerX, plotRect.top + 1)
      ..lineTo(centerX - arrowLen * 0.7, plotRect.top + arrowLen + 1)
      ..lineTo(centerX + arrowLen * 0.7, plotRect.top + arrowLen + 1)
      ..close();
    canvas.drawPath(yArrow, Paint()..color = const Color(0xFF475569));

    final xArrow = Path()
      ..moveTo(plotRect.right - 1, centerY)
      ..lineTo(plotRect.right - arrowLen - 1, centerY - arrowLen * 0.7)
      ..lineTo(plotRect.right - arrowLen - 1, centerY + arrowLen * 0.7)
      ..close();
    canvas.drawPath(xArrow, Paint()..color = const Color(0xFF475569));

    // Quadrant titles in each corner
    for (var i = 0; i < 4; i++) {
      final qRect = quadrantRects[i];
      final label = payload.quadrantLabels[i].trim();
      if (label.isEmpty || qRect.width < 28 || qRect.height < 20) continue;

      final qTp = TextPainter(
        text: TextSpan(
          text: label,
          style: const TextStyle(
            color: Color(0xFF1E293B),
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: max(12.0, qRect.width - 24));

      final pillRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(
          qRect.left + 8,
          qRect.top + 8,
          qTp.width + 12,
          qTp.height + 6,
        ),
        const Radius.circular(6),
      );
      canvas.drawRRect(
        pillRect,
        Paint()..color = Colors.white.withValues(alpha: 0.78),
      );
      qTp.paint(canvas, Offset(qRect.left + 14, qRect.top + 11));
    }

    // X-axis label (bottom)
    final xLabel = payload.xAxisLabel.trim().isEmpty
        ? 'Effort'
        : payload.xAxisLabel.trim();
    final xTp = TextPainter(
      text: TextSpan(
        text: '$xLabel →',
        style: const TextStyle(
          color: Color(0xFF475569),
          fontSize: 11,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.2,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: max(20.0, plotRect.width));
    xTp.paint(
      canvas,
      Offset(
        plotRect.center.dx - xTp.width / 2,
        plotRect.bottom + max(2.0, (bottomGutter - xTp.height) / 2),
      ),
    );

    // Y-axis label (left, rotated -90°)
    final yLabel = payload.yAxisLabel.trim().isEmpty
        ? 'Impact'
        : payload.yAxisLabel.trim();
    final yTp = TextPainter(
      text: TextSpan(
        text: '$yLabel →',
        style: const TextStyle(
          color: Color(0xFF475569),
          fontSize: 11,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.2,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: max(20.0, plotRect.height));
    canvas.save();
    canvas.translate(leftGutter / 2, plotRect.center.dy);
    canvas.rotate(-pi / 2);
    yTp.paint(canvas, Offset(-yTp.width / 2, -yTp.height / 2));
    canvas.restore();

    canvas.restore();

    // Outer card border
    canvas.drawRRect(
      rrect,
      Paint()
        ..color = const Color(0xFFCBD5E1)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
  }

  static void _paintTimeline(Canvas canvas, CanvasNode node) {
    final payload = node.payload is TimelinePayload
        ? node.payload as TimelinePayload
        : TimelinePayload();

    final width = max(1.0, node.width);
    final height = max(1.0, node.height);
    final rect = Rect.fromLTWH(0, 0, width, height);
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(14));

    // Machined roadmap rail board with corner screws and recessed header.
    SkeuomorphicCardPainter.paintMachinedChassis(
      canvas,
      rect,
      radius: 14.0,
      baseColor: const Color(0xFFFFFFFF),
      isDark: false,
      drawScrews: true,
      screwInset: 8.0,
      screwRadius: 2.4,
    );

    canvas.save();
    canvas.clipRRect(rrect);

    // Header bar
    final headerHeight = min(40.0, height * 0.22);
    canvas.drawRect(
      Rect.fromLTWH(0, 0, width, headerHeight),
      Paint()..color = const Color(0xFFF8FAFC),
    );
    canvas.drawLine(
      Offset(0, headerHeight),
      Offset(width, headerHeight),
      Paint()
        ..color = const Color(0xFFE2E8F0)
        ..strokeWidth = 1,
    );

    final titleText = payload.title.trim().isEmpty
        ? 'Project Roadmap'
        : payload.title.trim();
    final titleTp = TextPainter(
      text: TextSpan(
        text: titleText,
        style: const TextStyle(
          color: Color(0xFF0F172A),
          fontSize: 13.5,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.1,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: max(20.0, width - 96));
    titleTp.paint(canvas, Offset(16, (headerHeight - titleTp.height) / 2));

    // Subtle item count chip in header
    final countLabel =
        '${payload.items.length} ${payload.items.length == 1 ? 'item' : 'items'}';
    final countTp = TextPainter(
      text: TextSpan(
        text: countLabel,
        style: const TextStyle(
          color: Color(0xFF64748B),
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    if (width > titleTp.width + countTp.width + 48) {
      final chipW = countTp.width + 14;
      final chipH = countTp.height + 6;
      final chipRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(
          width - chipW - 14,
          (headerHeight - chipH) / 2,
          chipW,
          chipH,
        ),
        const Radius.circular(999),
      );
      canvas.drawRRect(chipRect, Paint()..color = const Color(0xFFE2E8F0));
      countTp.paint(canvas, Offset(chipRect.left + 7, chipRect.top + 3));
    }

    // Period header strip & vertical columns
    final periods = payload.periodLabels.isEmpty
        ? TimelinePayload.defaultPeriodLabels
        : payload.periodLabels;
    final periodHeaderHeight = min(26.0, max(16.0, height * 0.12));
    final periodTop = headerHeight;
    final lanesTop = periodTop + periodHeaderHeight;
    final lanesHeight = max(12.0, height - lanesTop - 8);
    const sidePad = 12.0;
    final bodyLeft = sidePad;
    final bodyWidth = max(12.0, width - sidePad * 2);
    final bodyRight = bodyLeft + bodyWidth;

    canvas.drawRect(
      Rect.fromLTWH(0, periodTop, width, periodHeaderHeight),
      Paint()..color = const Color(0xFFF1F5F9),
    );
    canvas.drawLine(
      Offset(0, lanesTop),
      Offset(width, lanesTop),
      Paint()
        ..color = const Color(0xFFE2E8F0)
        ..strokeWidth = 1,
    );

    final colWidth = bodyWidth / periods.length;
    final gridPaint = Paint()
      ..color = const Color(0xFFE2E8F0)
      ..strokeWidth = 1;

    for (var i = 0; i < periods.length; i++) {
      final colLeft = bodyLeft + i * colWidth;
      if (i.isOdd) {
        canvas.drawRect(
          Rect.fromLTWH(colLeft, lanesTop, colWidth, lanesHeight + 8),
          Paint()..color = const Color(0xFFF8FAFC),
        );
      }
      if (i > 0) {
        canvas.drawLine(
          Offset(colLeft, periodTop),
          Offset(colLeft, height),
          gridPaint,
        );
      }
      final pTp = TextPainter(
        text: TextSpan(
          text: periods[i],
          style: const TextStyle(
            color: Color(0xFF475569),
            fontSize: 11,
            fontWeight: FontWeight.w700,
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: max(12.0, colWidth - 8));
      pTp.paint(
        canvas,
        Offset(
          colLeft + (colWidth - pTp.width) / 2,
          periodTop + (periodHeaderHeight - pTp.height) / 2,
        ),
      );
    }

    // Horizontal lanes
    final maxLaneIndex = payload.items.isEmpty
        ? 2
        : payload.items.map((item) => item.lane).reduce(max);
    final laneCount = max(3, maxLaneIndex + 1);
    final laneHeight = max(22.0, lanesHeight / laneCount);

    final laneDividerPaint = Paint()
      ..color = const Color(0xFFF1F5F9)
      ..strokeWidth = 1;
    for (var lane = 1; lane < laneCount; lane++) {
      final y = lanesTop + lane * laneHeight;
      canvas.drawLine(Offset(0, y), Offset(width, y), laneDividerPaint);
    }

    // Precompute geometry & anchors for items (used for dependency arrows + drawing)
    final barHeight = min(26.0, max(14.0, laneHeight * 0.56));
    final diamondRadius = min(10.0, barHeight * 0.46);
    final anchors = <String, ({Offset left, Offset right})>{};
    final barRects = <String, Rect>{};
    final milestoneCenters = <String, Offset>{};

    for (final item in payload.items) {
      final yCenter = lanesTop + (item.lane + 0.5) * laneHeight;
      final startX = bodyLeft + item.startFraction * bodyWidth;
      final rawEndX = bodyLeft + item.endFraction * bodyWidth;
      if (item.isMilestone) {
        final cx = startX
            .clamp(
              bodyLeft + diamondRadius,
              max(bodyLeft + diamondRadius, bodyRight - diamondRadius),
            )
            .toDouble();
        final center = Offset(cx, yCenter);
        milestoneCenters[item.id] = center;
        anchors[item.id] = (
          left: Offset(cx - diamondRadius, yCenter),
          right: Offset(cx + diamondRadius, yCenter),
        );
      } else {
        final minBarW = min(22.0, bodyWidth);
        final leftX = startX
            .clamp(bodyLeft, max(bodyLeft, bodyRight - minBarW))
            .toDouble();
        final rightX = max(
          leftX + minBarW,
          rawEndX,
        ).clamp(leftX + minBarW, bodyRight).toDouble();
        final barRect = Rect.fromLTWH(
          leftX,
          yCenter - barHeight / 2,
          rightX - leftX,
          barHeight,
        );
        barRects[item.id] = barRect;
        anchors[item.id] = (
          left: Offset(barRect.left, yCenter),
          right: Offset(barRect.right, yCenter),
        );
      }
    }

    // Paint subtle dependency arrows between dependsOnIds items
    final depPaint = Paint()
      ..color = const Color(0xFF94A3B8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final depArrowFill = Paint()..color = const Color(0xFF94A3B8);

    for (final item in payload.items) {
      final target = anchors[item.id];
      if (target == null) continue;
      for (final depId in item.dependsOnIds) {
        if (depId == item.id) continue;
        final source = anchors[depId];
        if (source == null) continue;

        final start = source.right;
        final end = target.left;
        final dx = max(14.0, (end.dx - start.dx).abs() * 0.45);
        final path = Path()
          ..moveTo(start.dx, start.dy)
          ..cubicTo(
            start.dx + dx,
            start.dy,
            end.dx - dx,
            end.dy,
            end.dx - 4,
            end.dy,
          );
        canvas.drawPath(path, depPaint);

        // Small arrowhead pointing into target left edge
        final head = Path()
          ..moveTo(end.dx, end.dy)
          ..lineTo(end.dx - 5.5, end.dy - 3.2)
          ..lineTo(end.dx - 5.5, end.dy + 3.2)
          ..close();
        canvas.drawPath(head, depArrowFill);
      }
    }

    // Paint timeline bars and milestone diamonds
    for (final item in payload.items) {
      if (item.isMilestone) {
        final center = milestoneCenters[item.id];
        if (center == null) continue;
        final diamond = Path()
          ..moveTo(center.dx, center.dy - diamondRadius)
          ..lineTo(center.dx + diamondRadius, center.dy)
          ..lineTo(center.dx, center.dy + diamondRadius)
          ..lineTo(center.dx - diamondRadius, center.dy)
          ..close();
        canvas.drawPath(diamond, Paint()..color = item.color);
        canvas.drawPath(
          diamond,
          Paint()
            ..color = Colors.white
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5,
        );

        final label = item.title.trim();
        if (label.isNotEmpty) {
          final spaceRight = bodyRight - (center.dx + diamondRadius + 6);
          final spaceLeft = (center.dx - diamondRadius - 6) - bodyLeft;
          final placeRight = spaceRight >= 64 || spaceRight >= spaceLeft;
          final maxW = max(20.0, placeRight ? spaceRight : spaceLeft);
          final tp = TextPainter(
            text: TextSpan(
              text: label,
              style: const TextStyle(
                color: Color(0xFF0F172A),
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
            textDirection: TextDirection.ltr,
            maxLines: 1,
            ellipsis: '…',
          )..layout(maxWidth: maxW);
          final labelX = placeRight
              ? center.dx + diamondRadius + 6
              : center.dx - diamondRadius - 6 - tp.width;
          tp.paint(canvas, Offset(labelX, center.dy - tp.height / 2));
        }
      } else {
        final barRect = barRects[item.id];
        if (barRect == null) continue;
        final barRRect = RRect.fromRectAndRadius(
          barRect,
          const Radius.circular(6),
        );
        canvas.drawRRect(barRRect, Paint()..color = item.color);
        canvas.drawRRect(
          barRRect.deflate(0.5),
          Paint()
            ..color = Colors.white.withValues(alpha: 0.22)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1,
        );

        final label = item.title.trim();
        if (label.isNotEmpty && barRect.width > 24) {
          final fgColor = item.color.computeLuminance() > 0.55
              ? const Color(0xFF0F172A)
              : Colors.white;
          final tp = TextPainter(
            text: TextSpan(
              text: label,
              style: TextStyle(
                color: fgColor,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
            textDirection: TextDirection.ltr,
            maxLines: 1,
            ellipsis: '…',
          )..layout(maxWidth: max(8.0, barRect.width - 14));
          tp.paint(
            canvas,
            Offset(barRect.left + 7, barRect.center.dy - tp.height / 2),
          );
        }
      }
    }

    canvas.restore();

    // Outer card border
    canvas.drawRRect(
      rrect,
      Paint()
        ..color = const Color(0xFFCBD5E1)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
  }

  static void _paintPoll(
    Canvas canvas,
    CanvasNode node,
    CanvasRenderTokens renderTokens,
  ) {
    final payload = node.payload is PollPayload
        ? node.payload as PollPayload
        : PollPayload();
    final width = max(120.0, node.width);
    final height = max(100.0, node.height);
    final rect = Rect.fromLTWH(0, 0, width, height);
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(12));
    final isDark = renderTokens.canvas.computeLuminance() < 0.35;
    final cardBackground = isDark
        ? renderTokens.panelElevated
        : const Color(0xFFFFFFFF);
    final headerBackground = isDark
        ? Color.lerp(renderTokens.panelElevated, renderTokens.text, 0.06)!
        : const Color(0xFFF8FAFC);
    final badgeBackground = isDark
        ? renderTokens.panelBorder
        : const Color(0xFFE2E8F0);
    final primaryText = isDark ? renderTokens.text : const Color(0xFF0F172A);
    final secondaryText = isDark
        ? renderTokens.textMuted
        : const Color(0xFF475569);
    final trackColor = isDark
        ? renderTokens.panelBorder
        : const Color(0xFFF1F5F9);
    final cardBorder = isDark
        ? renderTokens.panelBorder
        : const Color(0xFFCBD5E1);

    // Machined hardware tally board enclosure with corner screws.
    SkeuomorphicCardPainter.paintMachinedChassis(
      canvas,
      rect,
      radius: 14.0,
      baseColor: cardBackground,
      isDark: isDark,
      drawScrews: true,
      screwInset: 8.5,
      screwRadius: 2.6,
      rimTint: cardBorder,
    );

    canvas.save();
    canvas.clipRRect(rrect);

    // Brushed header nameplate band.
    final headerHeight = min(46.0, height * 0.28);
    final headerRect = Rect.fromLTWH(0, 0, width, headerHeight);
    canvas.drawRect(
      headerRect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color.lerp(headerBackground, Colors.white, isDark ? 0.08 : 0.45)!,
            headerBackground,
            Color.lerp(headerBackground, Colors.black, isDark ? 0.22 : 0.05)!,
          ],
        ).createShader(headerRect),
    );
    canvas.drawLine(
      Offset(0, headerHeight),
      Offset(width, headerHeight),
      Paint()
        ..color = isDark
            ? Colors.black.withValues(alpha: 0.5)
            : const Color(0xFFCBD5E1)
        ..strokeWidth = 1,
    );
    canvas.drawLine(
      Offset(0, headerHeight + 1),
      Offset(width, headerHeight + 1),
      Paint()
        ..color = Colors.white.withValues(alpha: isDark ? 0.1 : 0.8)
        ..strokeWidth = 0.8,
    );

    // Total votes badge on right of header
    final totalVotes = payload.totalVotes;
    final badgeText = totalVotes == 1 ? '1 vote' : '$totalVotes votes';
    final badgeTp = TextPainter(
      text: TextSpan(
        text: badgeText,
        style: TextStyle(
          color: secondaryText,
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    final badgeWidth = badgeTp.width + 14;
    final badgeHeight = 20.0;
    final badgeRect = Rect.fromLTWH(
      max(12.0, width - badgeWidth - 12),
      (headerHeight - badgeHeight) / 2,
      badgeWidth,
      badgeHeight,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(badgeRect, const Radius.circular(10)),
      Paint()..color = badgeBackground,
    );
    badgeTp.paint(
      canvas,
      Offset(badgeRect.left + 7, badgeRect.center.dy - badgeTp.height / 2),
    );

    // Question title
    final questionMaxW = max(32.0, badgeRect.left - 22);
    final questionTp = TextPainter(
      text: TextSpan(
        text: payload.question,
        style: TextStyle(
          color: primaryText,
          fontSize: 13.5,
          fontWeight: FontWeight.w700,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: questionMaxW);
    questionTp.paint(
      canvas,
      Offset(14, (headerHeight - questionTp.height) / 2),
    );

    // Option rows with progress bars
    final options = payload.options;
    final bodyTop = headerHeight + 12;
    final bodyBottom = height - 12;
    final bodyHeight = max(24.0, bodyBottom - bodyTop);
    const barPalette = <Color>[
      Color(0xFF2563EB),
      Color(0xFF0D9488),
      Color(0xFF7C3AED),
      Color(0xFFD97706),
      Color(0xFFDB2777),
      Color(0xFF059669),
    ];

    if (options.isNotEmpty) {
      final rowGap = 8.0;
      final availableRowHeight =
          (bodyHeight - rowGap * (options.length - 1)) / options.length;
      final rowHeight = max(22.0, min(52.0, availableRowHeight));
      final barTrackLeft = 14.0;
      final barTrackWidth = max(24.0, width - 28.0);

      for (var i = 0; i < options.length; i++) {
        final option = options[i];
        final y = bodyTop + i * (rowHeight + rowGap);
        if (y + 16 > height) break;

        final votes = option.voterIds.length;
        final fraction = totalVotes > 0 ? votes / totalVotes : 0.0;
        final pct = (fraction * 100).round();
        final accent = barPalette[i % barPalette.length];
        final isSelected = option.voterIds.isNotEmpty;

        // Count & percentage on right
        final statTp = TextPainter(
          text: TextSpan(
            text: '$votes ($pct%)',
            style: TextStyle(
              color: secondaryText,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
          textDirection: TextDirection.ltr,
          maxLines: 1,
        )..layout();
        const indicatorSize = 14.0;
        const indicatorGap = 7.0;
        final labelMaxW = max(
          24.0,
          barTrackWidth - statTp.width - 10 - indicatorSize - indicatorGap,
        );
        final labelTp = TextPainter(
          text: TextSpan(
            text: option.label,
            style: TextStyle(
              color: primaryText,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          textDirection: TextDirection.ltr,
          maxLines: 1,
          ellipsis: '…',
        )..layout(maxWidth: labelMaxW);

        final indicatorRect = Rect.fromLTWH(
          barTrackLeft,
          y + (labelTp.height - indicatorSize) / 2,
          indicatorSize,
          indicatorSize,
        );
        final indicatorColor = isSelected ? renderTokens.accent : secondaryText;
        if (payload.allowMultiple) {
          if (isSelected) {
            SkeuomorphicCardPainter.paintRaisedKeycap(
              canvas,
              indicatorRect,
              radius: 3.5,
              color: indicatorColor,
              skirtHeight: 1.2,
            );
            final check = Path()
              ..moveTo(indicatorRect.left + 3.5, indicatorRect.center.dy)
              ..lineTo(indicatorRect.left + 6, indicatorRect.bottom - 3.5)
              ..lineTo(indicatorRect.right - 3, indicatorRect.top + 3.5);
            canvas.drawPath(
              check,
              Paint()
                ..color = Colors.white
                ..style = PaintingStyle.stroke
                ..strokeWidth = 1.6
                ..strokeCap = StrokeCap.round
                ..strokeJoin = StrokeJoin.round,
            );
          } else {
            SkeuomorphicCardPainter.paintRecessedWell(
              canvas,
              indicatorRect,
              radius: 3.5,
              fillColor: cardBackground,
              isDark: isDark,
            );
          }
        } else {
          if (isSelected) {
            SkeuomorphicCardPainter.paintLedDome(
              canvas,
              indicatorRect.center,
              indicatorSize / 2,
              indicatorColor,
            );
          } else {
            SkeuomorphicCardPainter.paintRecessedWell(
              canvas,
              indicatorRect,
              radius: indicatorSize / 2,
              fillColor: cardBackground,
              isDark: isDark,
            );
          }
        }

        labelTp.paint(
          canvas,
          Offset(barTrackLeft + indicatorSize + indicatorGap, y),
        );
        statTp.paint(
          canvas,
          Offset(barTrackLeft + barTrackWidth - statTp.width, y),
        );

        // Physically recessed glass level-meter channel.
        final barY = y + labelTp.height + 5;
        final barH = max(7.0, min(11.0, rowHeight - labelTp.height - 8));
        final trackRect = Rect.fromLTWH(
          barTrackLeft,
          barY,
          barTrackWidth,
          barH,
        );
        SkeuomorphicCardPainter.paintRecessedWell(
          canvas,
          trackRect,
          radius: barH / 2,
          fillColor: trackColor,
          isDark: isDark,
        );

        if (fraction > 0) {
          final fillW = max(barH, barTrackWidth * fraction);
          final fillRect = Rect.fromLTWH(
            barTrackLeft + 1.0,
            barY + 1.0,
            min(barTrackWidth - 2.0, fillW - 1.0),
            max(4.0, barH - 2.0),
          );
          SkeuomorphicCardPainter.paintGlossyCapsuleBar(
            canvas,
            fillRect,
            color: accent,
            radius: fillRect.height / 2,
          );
        }
      }
    }

    canvas.restore();

    // Outer card border
    canvas.drawRRect(
      rrect,
      Paint()
        ..color = cardBorder
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
  }

  static void _paintAlignmentMarker({
    required Canvas canvas,
    required double x,
    required double centerY,
    required double position,
    required double markerWidth,
    required double trackLeft,
    required double trackRight,
    required Color markerColor,
    required Color labelColor,
    required Color labelBackground,
    required Color labelBorder,
  }) {
    // Physical studio fader knob casting a soft shadow onto the recessed track.
    canvas.drawCircle(
      Offset(x, centerY + 1.5),
      markerWidth * 0.56,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.28)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5),
    );
    SkeuomorphicCardPainter.paintLedDome(
      canvas,
      Offset(x, centerY),
      markerWidth * 0.52,
      markerColor,
    );

    final percentageTp = TextPainter(
      text: TextSpan(
        text: '${(position * 100).round()}%',
        style: TextStyle(
          color: labelColor,
          fontSize: 9.5,
          fontWeight: FontWeight.w700,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    final labelWidth = percentageTp.width + 10;
    final labelHeight = percentageTp.height + 4;
    final labelLeft = (x - labelWidth / 2)
        .clamp(trackLeft, max(trackLeft, trackRight - labelWidth))
        .toDouble();
    final labelRect = Rect.fromLTWH(
      labelLeft,
      centerY - 29,
      labelWidth,
      labelHeight,
    );
    SkeuomorphicCardPainter.paintRaisedKeycap(
      canvas,
      labelRect,
      radius: 4.5,
      color: labelBackground,
      skirtHeight: 1.5,
    );
    percentageTp.paint(
      canvas,
      Offset(labelRect.left + 5, labelRect.center.dy - percentageTp.height / 2),
    );
  }

  static void _paintAlignmentScale(
    Canvas canvas,
    CanvasNode node,
    CanvasRenderTokens renderTokens,
  ) {
    final payload = node.payload is AlignmentScalePayload
        ? node.payload as AlignmentScalePayload
        : AlignmentScalePayload();
    final activeQuestion = payload.activeQuestion;
    final width = max(160.0, node.width);
    final height = max(100.0, node.height);
    final rect = Rect.fromLTWH(0, 0, width, height);
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(12));
    final isDark = renderTokens.canvas.computeLuminance() < 0.35;
    final cardBackground = isDark
        ? renderTokens.panelElevated
        : const Color(0xFFFFFFFF);
    final headerBackground = isDark
        ? Color.lerp(renderTokens.panelElevated, renderTokens.text, 0.06)!
        : const Color(0xFFF8FAFC);
    final badgeBackground = isDark
        ? renderTokens.panelBorder
        : const Color(0xFFE2E8F0);
    final primaryText = isDark ? renderTokens.text : const Color(0xFF0F172A);
    final secondaryText = isDark
        ? renderTokens.textMuted
        : const Color(0xFF475569);
    final cardBorder = isDark
        ? renderTokens.panelBorder
        : const Color(0xFFCBD5E1);

    // Machined studio mixer chassis with corner screws.
    SkeuomorphicCardPainter.paintMachinedChassis(
      canvas,
      rect,
      radius: 14.0,
      baseColor: cardBackground,
      isDark: isDark,
      drawScrews: true,
      screwInset: 8.5,
      screwRadius: 2.6,
      rimTint: cardBorder,
    );

    canvas.save();
    canvas.clipRRect(rrect);

    // Header nameplate band.
    final headerHeight = min(44.0, height * 0.3);
    final headerRect = Rect.fromLTWH(0, 0, width, headerHeight);
    canvas.drawRect(
      headerRect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color.lerp(headerBackground, Colors.white, isDark ? 0.08 : 0.45)!,
            headerBackground,
            Color.lerp(headerBackground, Colors.black, isDark ? 0.22 : 0.05)!,
          ],
        ).createShader(headerRect),
    );
    canvas.drawLine(
      Offset(0, headerHeight),
      Offset(width, headerHeight),
      Paint()
        ..color = isDark
            ? Colors.black.withValues(alpha: 0.48)
            : const Color(0xFFCBD5E1)
        ..strokeWidth = 1,
    );

    final count = activeQuestion.markersByUser.length;
    final questionIndex = payload.questions.indexOf(activeQuestion) + 1;
    final countLabel = payload.questions.length == 1
        ? (count == 1 ? '1 marker' : '$count markers')
        : 'Q$questionIndex/${payload.questions.length} · $count ${count == 1 ? 'marker' : 'markers'}';
    final countTp = TextPainter(
      text: TextSpan(
        text: countLabel,
        style: TextStyle(
          color: secondaryText,
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    final badgeW = countTp.width + 14;
    final badgeRect = Rect.fromLTWH(
      max(12.0, width - badgeW - 12),
      (headerHeight - 20) / 2,
      badgeW,
      20,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(badgeRect, const Radius.circular(10)),
      Paint()..color = badgeBackground,
    );
    countTp.paint(
      canvas,
      Offset(badgeRect.left + 7, badgeRect.center.dy - countTp.height / 2),
    );

    if (payload.questions.length > 1) {
      final titleTp = TextPainter(
        text: TextSpan(
          text: payload.title,
          style: TextStyle(
            color: primaryText,
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: max(32.0, badgeRect.left - 22));
      titleTp.paint(canvas, Offset(14, (headerHeight - titleTp.height) / 2));

      final rowTop = headerHeight + 8.0;
      final contentHeight = max(1.0, height - rowTop - 8.0);
      final rowHeight = contentHeight / payload.questions.length;
      const dotPalette = <Color>[
        Color(0xFF2563EB),
        Color(0xFF7C3AED),
        Color(0xFF0D9488),
        Color(0xFFD97706),
        Color(0xFFDB2777),
        Color(0xFF4F46E5),
      ];

      for (var index = 0; index < payload.questions.length; index++) {
        final question = payload.questions[index];
        final top = rowTop + index * rowHeight;
        final promptTp = TextPainter(
          text: TextSpan(
            text: question.prompt,
            style: TextStyle(
              color: primaryText,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          textDirection: TextDirection.ltr,
          maxLines: 1,
          ellipsis: '…',
        )..layout(maxWidth: max(32.0, width - 120));
        final questionVotes = question.markersByUser.length;
        final questionSummary = question.averagePosition == null
            ? 'No responses'
            : 'Avg ${(question.averagePosition! * 100).round()}% · $questionVotes ${questionVotes == 1 ? 'marker' : 'markers'}';
        final summaryTp = TextPainter(
          text: TextSpan(
            text: questionSummary,
            style: TextStyle(
              color: secondaryText,
              fontSize: 9.5,
              fontWeight: FontWeight.w500,
            ),
          ),
          textDirection: TextDirection.ltr,
          maxLines: 1,
          ellipsis: '…',
        )..layout(maxWidth: max(40.0, width - promptTp.width - 38));
        promptTp.paint(canvas, Offset(14, top));
        summaryTp.paint(canvas, Offset(width - summaryTp.width - 14, top + 1));

        final scaleLeft = 20.0;
        final scaleRight = max(scaleLeft + 40.0, width - 20.0);
        final trackTop = top + 20.0;
        final trackHeight = 8.0;
        final scaleRect = Rect.fromLTWH(
          scaleLeft,
          trackTop,
          scaleRight - scaleLeft,
          trackHeight,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(scaleRect, const Radius.circular(4)),
          Paint()
            ..shader = const LinearGradient(
              colors: [Color(0xFFF87171), Color(0xFFFBBF24), Color(0xFF34D399)],
            ).createShader(scaleRect),
        );
        final sortedUsers = question.markersByUser.keys.toList()..sort();
        for (
          var markerIndex = 0;
          markerIndex < sortedUsers.length;
          markerIndex++
        ) {
          final userPosition =
              question.markersByUser[sortedUsers[markerIndex]]!;
          final markerX = scaleLeft + userPosition * (scaleRight - scaleLeft);
          _paintAlignmentMarker(
            canvas: canvas,
            x: markerX,
            centerY: scaleRect.center.dy,
            position: userPosition,
            markerWidth: 12,
            trackLeft: scaleLeft,
            trackRight: scaleRight,
            markerColor: dotPalette[markerIndex % dotPalette.length],
            labelColor: primaryText,
            labelBackground: cardBackground,
            labelBorder: cardBorder,
          );
        }
        final labelY = trackTop + trackHeight + 4;
        final minLabelTp = TextPainter(
          text: TextSpan(
            text: question.minLabel,
            style: TextStyle(
              color: secondaryText,
              fontSize: 9.5,
              fontWeight: FontWeight.w500,
            ),
          ),
          textDirection: TextDirection.ltr,
          maxLines: 1,
          ellipsis: '…',
        )..layout(maxWidth: max(30.0, (width - 36) * 0.48));
        final maxLabelTp = TextPainter(
          text: TextSpan(
            text: question.maxLabel,
            style: TextStyle(
              color: secondaryText,
              fontSize: 9.5,
              fontWeight: FontWeight.w500,
            ),
          ),
          textDirection: TextDirection.ltr,
          maxLines: 1,
          ellipsis: '…',
        )..layout(maxWidth: max(30.0, (width - 36) * 0.48));
        minLabelTp.paint(canvas, Offset(14, labelY));
        maxLabelTp.paint(canvas, Offset(width - 14 - maxLabelTp.width, labelY));
        if (index < payload.questions.length - 1) {
          canvas.drawLine(
            Offset(14, top + rowHeight - 3),
            Offset(width - 14, top + rowHeight - 3),
            Paint()
              ..color = isDark
                  ? renderTokens.panelBorder.withValues(alpha: 0.55)
                  : const Color(0xFFE2E8F0)
              ..strokeWidth = 0.7,
          );
        }
      }

      canvas.restore();
      canvas.drawRRect(
        rrect,
        Paint()
          ..color = cardBorder
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
      );
      return;
    }

    final titleTp = TextPainter(
      text: TextSpan(
        text: payload.title,
        style: TextStyle(
          color: primaryText,
          fontSize: 13.5,
          fontWeight: FontWeight.w700,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: max(32.0, badgeRect.left - 22));
    titleTp.paint(canvas, Offset(14, (headerHeight - titleTp.height) / 2));

    final questionTp = TextPainter(
      text: TextSpan(
        text: activeQuestion.prompt,
        style: TextStyle(
          color: primaryText,
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: width - 28);
    questionTp.paint(canvas, Offset(14, headerHeight + 8));

    // Gradient horizontal track
    final trackLeft = 20.0;
    final trackRight = max(trackLeft + 40.0, width - 20.0);
    final trackWidth = trackRight - trackLeft;
    final trackCenterY = headerHeight + (height - headerHeight) * 0.46;
    const trackHeight = 10.0;
    final trackRect = Rect.fromLTWH(
      trackLeft,
      trackCenterY - trackHeight / 2,
      trackWidth,
      trackHeight,
    );
    final trackRRect = RRect.fromRectAndRadius(
      trackRect,
      const Radius.circular(5),
    );
    canvas.drawRRect(
      trackRRect,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFFF87171), Color(0xFFFBBF24), Color(0xFF34D399)],
        ).createShader(trackRect),
    );

    // Subtle tick marks at 0%, 50%, 100%
    final tickPaint = Paint()
      ..color = const Color(0xFF94A3B8)
      ..strokeWidth = 1;
    for (final frac in const [0.0, 0.5, 1.0]) {
      final tx = trackLeft + frac * trackWidth;
      canvas.drawLine(
        Offset(tx, trackRect.bottom + 3),
        Offset(tx, trackRect.bottom + 8),
        tickPaint,
      );
    }

    // Question selector
    if (payload.questions.length > 1) {
      final questionIndex = payload.questions.indexOf(activeQuestion) + 1;
      final selectorLabel = 'Q$questionIndex/${payload.questions.length}';
      final selectorTp = TextPainter(
        text: TextSpan(
          text: selectorLabel,
          style: TextStyle(
            color: secondaryText,
            fontSize: 10,
            fontWeight: FontWeight.w600,
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();
      final selectorRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(
          (width - selectorTp.width - 20) / 2,
          trackRect.bottom + 14,
          selectorTp.width + 20,
          24,
        ),
        const Radius.circular(12),
      );
      canvas.drawRRect(selectorRect, Paint()..color = badgeBackground);
      selectorTp.paint(
        canvas,
        Offset(
          selectorRect.left + 10,
          selectorRect.center.dy - selectorTp.height / 2,
        ),
      );
      final leftArrow = TextPainter(
        text: TextSpan(
          text: '‹',
          style: TextStyle(color: secondaryText, fontSize: 18),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final rightArrow = TextPainter(
        text: TextSpan(
          text: '›',
          style: TextStyle(color: secondaryText, fontSize: 18),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      leftArrow.paint(
        canvas,
        Offset(
          selectorRect.left - 20,
          selectorRect.center.dy - leftArrow.height / 2,
        ),
      );
      rightArrow.paint(
        canvas,
        Offset(
          selectorRect.right + 8,
          selectorRect.center.dy - rightArrow.height / 2,
        ),
      );
    }

    // Participant dots
    const dotPalette = <Color>[
      Color(0xFF2563EB),
      Color(0xFF7C3AED),
      Color(0xFF0D9488),
      Color(0xFFD97706),
      Color(0xFFDB2777),
      Color(0xFF4F46E5),
    ];
    final sortedKeys = activeQuestion.markersByUser.keys.toList()..sort();
    for (var i = 0; i < sortedKeys.length; i++) {
      final pos = activeQuestion.markersByUser[sortedKeys[i]]!.clamp(0.0, 1.0);
      final cx = trackLeft + pos * trackWidth;
      _paintAlignmentMarker(
        canvas: canvas,
        x: cx,
        centerY: trackCenterY,
        position: pos,
        markerWidth: 16,
        trackLeft: trackLeft,
        trackRight: trackRight,
        markerColor: dotPalette[i % dotPalette.length],
        labelColor: primaryText,
        labelBackground: cardBackground,
        labelBorder: cardBorder,
      );
    }

    // Average indicator marker (diamond above track)
    final avg = activeQuestion.averagePosition;
    if (avg != null) {
      final avgX = trackLeft + avg.clamp(0.0, 1.0) * trackWidth;
      final tipY = trackRect.top - 4;
      final diamond = Path()
        ..moveTo(avgX, tipY)
        ..lineTo(avgX - 6, tipY - 8)
        ..lineTo(avgX, tipY - 16)
        ..lineTo(avgX + 6, tipY - 8)
        ..close();
      canvas.drawPath(diamond, Paint()..color = const Color(0xFF0F172A));
      canvas.drawPath(
        diamond,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
      );

      final avgTp = TextPainter(
        text: TextSpan(
          text: 'Avg ${(avg * 100).round()}%',
          style: TextStyle(
            color: primaryText,
            fontSize: 10,
            fontWeight: FontWeight.w700,
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();
      final avgLabelX = (avgX - avgTp.width / 2)
          .clamp(10.0, max(10.0, width - avgTp.width - 10.0))
          .toDouble();
      final avgLabelY = max(headerHeight + 4, tipY - 16 - avgTp.height - 2);
      avgTp.paint(canvas, Offset(avgLabelX, avgLabelY));
    }

    // Min & max labels below track
    final labelY = min(height - 22.0, trackRect.bottom + 12.0);
    final halfWidth = max(24.0, trackWidth * 0.46);
    final minTp = TextPainter(
      text: TextSpan(
        text: activeQuestion.minLabel,
        style: TextStyle(
          color: secondaryText,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: halfWidth);
    minTp.paint(canvas, Offset(trackLeft, labelY));

    final maxTp = TextPainter(
      text: TextSpan(
        text: activeQuestion.maxLabel,
        style: TextStyle(
          color: secondaryText,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: halfWidth);
    maxTp.paint(canvas, Offset(trackRight - maxTp.width, labelY));

    canvas.restore();

    // Outer card border
    canvas.drawRRect(
      rrect,
      Paint()
        ..color = cardBorder
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
  }

  static void _paintSpinnerWheel(
    Canvas canvas,
    CanvasNode node,
    CanvasRenderTokens renderTokens,
  ) {
    final payload = node.payload is SpinnerWheelPayload
        ? node.payload as SpinnerWheelPayload
        : SpinnerWheelPayload();
    final width = max(140.0, node.width);
    final height = max(160.0, node.height);
    final rect = Rect.fromLTWH(0, 0, width, height);
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(16));

    final isDark = renderTokens.canvas.computeLuminance() < 0.35;
    final boardSurface =
        payload.backgroundColor ??
        (isDark ? const Color(0xFF1B2330) : const Color(0xFFECEAE4));
    final headerSurface = isDark
        ? const Color(0xFF273142)
        : const Color(0xFFE2DDD3);
    final primaryText = ensureWcagTextContrast(renderTokens.text, boardSurface);
    final mutedText = ensureWcagTextContrast(
      renderTokens.textMuted,
      boardSurface,
      darkFallback: const Color(0xFF475569),
      lightFallback: const Color(0xFFCBD5E1),
    );

    // 1. Real machined tabletop prize-wheel casing with 4 corner screws.
    SkeuomorphicCardPainter.paintMachinedChassis(
      canvas,
      rect,
      radius: 16.0,
      baseColor: boardSurface,
      isDark: isDark,
      drawScrews: true,
      screwInset: 10.0,
      screwRadius: 3.0,
    );

    canvas.save();
    canvas.clipRRect(rrect);

    // 2. Engraved top header nameplate strip.
    final headerHeight = min(40.0, height * 0.17);
    final headerRect = Rect.fromLTWH(0, 0, width, headerHeight);
    canvas.drawRect(
      headerRect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color.lerp(headerSurface, Colors.white, isDark ? 0.12 : 0.45)!,
            headerSurface,
            Color.lerp(headerSurface, Colors.black, isDark ? 0.28 : 0.08)!,
          ],
        ).createShader(headerRect),
    );
    canvas.drawLine(
      Offset(0, headerHeight),
      Offset(width, headerHeight),
      Paint()
        ..color = Colors.black.withValues(alpha: isDark ? 0.55 : 0.2)
        ..strokeWidth = 1.0,
    );
    canvas.drawLine(
      Offset(0, headerHeight + 1.0),
      Offset(width, headerHeight + 1.0),
      Paint()
        ..color = Colors.white.withValues(alpha: isDark ? 0.12 : 0.72)
        ..strokeWidth = 0.8,
    );

    final titleTp = TextPainter(
      text: TextSpan(
        text: payload.title,
        style: TextStyle(
          color: primaryText,
          fontSize: 13,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.2,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: max(24.0, width - 52));
    titleTp.paint(
      canvas,
      Offset((width - titleTp.width) / 2, (headerHeight - titleTp.height) / 2),
    );

    final hasWinner =
        payload.selectedIndex != null &&
        payload.selectedIndex! >= 0 &&
        payload.selectedIndex! < payload.segments.length;
    final statusTp = TextPainter(
      text: TextSpan(
        text: hasWinner
            ? 'Winner selected'
            : 'Click to spin · Double-click to edit',
        style: TextStyle(
          color: mutedText,
          fontSize: 9.5,
          fontWeight: FontWeight.w600,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: max(24.0, width - 24));
    statusTp.paint(
      canvas,
      Offset((width - statusTp.width) / 2, headerHeight + 4),
    );

    final bannerReserve = hasWinner ? 44.0 : 16.0;
    final bodyTop = headerHeight + 22;
    final bodyBottom = max(bodyTop + 28.0, height - bannerReserve);
    final bodyHeight = bodyBottom - bodyTop;
    final bezelThickness = (min(width, bodyHeight) * 0.032).clamp(5.0, 9.0);
    final radius = max(
      18.0,
      min((width - 36) / 2, bodyHeight / 2) - bezelThickness,
    );
    final center = Offset(width / 2, bodyTop + bodyHeight / 2);

    // 3. Recessed circular wheel well casting an ambient shadow below the disk.
    final wellRadius = radius + bezelThickness + 3.5;
    canvas.drawCircle(
      center,
      wellRadius,
      Paint()
        ..color = Colors.black.withValues(alpha: isDark ? 0.56 : 0.22)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.0),
    );
    canvas.drawCircle(
      center + const Offset(0, 5.0),
      radius + bezelThickness + 1.0,
      Paint()
        ..color = Colors.black.withValues(alpha: isDark ? 0.48 : 0.24)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9.0),
    );

    final baseSliceColors = payload.segmentColors.isNotEmpty
        ? payload.segmentColors
        : const <Color>[
            Color(0xFF334155),
            Color(0xFF1E3A5F),
            Color(0xFF0F766E),
            Color(0xFFD97706),
            Color(0xFFBE123C),
            Color(0xFF475569),
            Color(0xFF7C3AED),
            Color(0xFF059669),
          ];

    final segments = payload.segments;
    final sliceCount = segments.length;
    if (sliceCount > 0) {
      final sweep = (2 * pi) / sliceCount;
      final wheelRect = Rect.fromCircle(center: center, radius: radius);

      // Pass A: Seamless overlapping painted enamel wedges (eliminates seam gaps).
      canvas.save();
      canvas.clipPath(Path()..addOval(wheelRect));
      for (var i = 0; i < sliceCount; i++) {
        final startAngle = payload.spinAngleRadians + i * sweep;
        final isWinner = hasWinner && payload.selectedIndex == i;
        final baseColor = baseSliceColors[i % baseSliceColors.length];
        final brighter = Color.lerp(
          baseColor,
          Colors.white,
          isWinner ? 0.34 : 0.16,
        )!;
        final deeper = Color.lerp(baseColor, const Color(0xFF060A14), 0.22)!;
        canvas.drawArc(
          wheelRect,
          startAngle - 0.004,
          sweep + 0.008,
          true,
          Paint()
            ..shader = RadialGradient(
              center: Alignment.center,
              radius: 1.0,
              colors: [brighter, baseColor, deeper],
              stops: const [0.18, 0.72, 1.0],
            ).createShader(wheelRect),
        );
        if (isWinner) {
          canvas.drawArc(
            wheelRect,
            startAngle,
            sweep,
            true,
            Paint()
              ..color = const Color(0xFFFDE68A).withValues(alpha: 0.22)
              ..style = PaintingStyle.fill,
          );
        }
      }

      // Pass B: Uniform brushed-metal divider ribs & crisp slice typography.
      for (var i = 0; i < sliceCount; i++) {
        final startAngle = payload.spinAngleRadians + i * sweep;
        final isWinner = hasWinner && payload.selectedIndex == i;
        final ribEnd = Offset(
          center.dx + cos(startAngle) * radius,
          center.dy + sin(startAngle) * radius,
        );
        canvas.drawLine(
          center,
          ribEnd,
          Paint()
            ..color = Colors.black.withValues(alpha: 0.32)
            ..strokeWidth = 2.4,
        );
        canvas.drawLine(
          center,
          ribEnd,
          Paint()
            ..color = const Color(0xFFE2E8F0).withValues(alpha: 0.85)
            ..strokeWidth = 1.0,
        );

        final midAngle = startAngle + sweep / 2;
        final labelRadius = radius * 0.62;
        final labelPos = Offset(
          center.dx + cos(midAngle) * labelRadius,
          center.dy + sin(midAngle) * labelRadius,
        );
        final maxLabelW = max(16.0, radius * 0.68);
        final sliceBg = baseSliceColors[i % baseSliceColors.length];
        final ink = ensureWcagTextContrast(
          Colors.white,
          sliceBg,
          darkFallback: const Color(0xFF0F172A),
          lightFallback: Colors.white,
        );
        final segTp = TextPainter(
          text: TextSpan(
            text: segments[i],
            style: TextStyle(
              color: ink,
              fontSize: radius < 56 ? 8.5 : 10.5,
              fontWeight: isWinner ? FontWeight.w800 : FontWeight.w700,
              shadows: [
                Shadow(
                  color: Colors.black.withValues(alpha: 0.38),
                  offset: const Offset(0, 1),
                  blurRadius: 1.5,
                ),
              ],
            ),
          ),
          textDirection: TextDirection.ltr,
          maxLines: 1,
          ellipsis: '…',
        )..layout(maxWidth: maxLabelW);

        canvas.save();
        canvas.translate(labelPos.dx, labelPos.dy);
        var textAngle = midAngle % (2 * pi);
        if (textAngle < 0) textAngle += 2 * pi;
        if (textAngle > pi / 2 && textAngle < 3 * pi / 2) {
          textAngle += pi;
        }
        canvas.rotate(textAngle);
        segTp.paint(canvas, Offset(-segTp.width / 2, -segTp.height / 2));
        canvas.restore();
      }

      // Pass C: Subtle overhead glossy acrylic dome reflection across the wheel.
      canvas.drawOval(
        wheelRect,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Colors.white.withValues(alpha: 0.22),
              Colors.white.withValues(alpha: 0.04),
              Colors.transparent,
              Colors.black.withValues(alpha: 0.20),
            ],
            stops: const [0.0, 0.32, 0.56, 1.0],
          ).createShader(wheelRect),
      );
      // Inner recessed rim shadow around the disk edge.
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..color = Colors.black.withValues(alpha: 0.32)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4.0
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5),
      );
      canvas.restore();

      // 4. Multi-stop brushed brass outer bezel ring around the wheel.
      SkeuomorphicCardPainter.paintMetallicRing(
        canvas,
        center,
        radius + bezelThickness / 2,
        thickness: bezelThickness,
        highlight: const Color(0xFFFEF3C7),
        midtone: const Color(0xFFD97706),
        shadow: const Color(0xFF78350F),
      );

      // 5. Physical metallic peg pins mounted at every slice boundary.
      final pegRadius = (bezelThickness * 0.44).clamp(2.2, 4.0);
      final pegOrbit = radius + bezelThickness * 0.45;
      for (var i = 0; i < sliceCount; i++) {
        final angle = payload.spinAngleRadians + i * sweep;
        final pegPos = Offset(
          center.dx + cos(angle) * pegOrbit,
          center.dy + sin(angle) * pegOrbit,
        );
        SkeuomorphicCardPainter.paintLedDome(
          canvas,
          pegPos,
          pegRadius,
          const Color(0xFFFDE68A),
        );
      }

      // 6. Raised 3D domed chrome/brass center spindle hub cap.
      final hubR = max(12.0, radius * 0.14);
      canvas.drawCircle(
        center + const Offset(0, 3.0),
        hubR + 2.0,
        Paint()
          ..color = Colors.black.withValues(alpha: 0.45)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.0),
      );
      final hubRect = Rect.fromCircle(center: center, radius: hubR);
      canvas.drawCircle(
        center,
        hubR,
        Paint()
          ..shader = const SweepGradient(
            startAngle: -pi * 0.75,
            colors: [
              Color(0xFFFEF3C7),
              Color(0xFFCBD5E1),
              Color(0xFF475569),
              Color(0xFFD97706),
              Color(0xFFFEF3C7),
            ],
          ).createShader(hubRect),
      );
      canvas.drawCircle(
        center,
        hubR * 0.68,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(-0.3, -0.35),
            radius: 0.9,
            colors: [
              Colors.white.withValues(alpha: 0.92),
              const Color(0xFFD4A34A),
              const Color(0xFF78350F),
            ],
          ).createShader(hubRect),
      );
      SkeuomorphicCardPainter.paintCornerScrew(
        canvas,
        center,
        hubR * 0.28,
        const Color(0xFFFEF3C7),
        angle: payload.spinAngleRadians,
      );

      // 7. Articulated brass flapper pointer that physically flicks over pegs.
      final phase = ((-pi / 2 - payload.spinAngleRadians) / sweep) % 1.0;
      final normPhase = phase < 0 ? phase + 1.0 : phase;
      final flapperTilt = normPhase < 0.22
          ? (1.0 - normPhase / 0.22) * 0.34
          : (normPhase > 0.88 ? ((normPhase - 0.88) / 0.12) * 0.10 : 0.0);
      final pivot = Offset(
        center.dx,
        max(headerHeight + 6, center.dy - radius - bezelThickness - 3),
      );
      final tipLen = max(14.0, bezelThickness + 13.0);
      canvas.save();
      canvas.translate(pivot.dx, pivot.dy);
      canvas.rotate(flapperTilt);
      final flapperPath = Path()
        ..moveTo(0, tipLen)
        ..cubicTo(-8.0, tipLen * 0.45, -7.0, -4.0, 0, -5.0)
        ..cubicTo(7.0, -4.0, 8.0, tipLen * 0.45, 0, tipLen)
        ..close();
      // Drop shadow onto wheel wedges.
      canvas.drawPath(
        flapperPath.shift(const Offset(1.0, 3.0)),
        Paint()
          ..color = Colors.black.withValues(alpha: 0.38)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5),
      );
      final flapperRect = Rect.fromLTWH(-8, -5, 16, tipLen + 5);
      canvas.drawPath(
        flapperPath,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: [
              Color(0xFF92400E),
              Color(0xFFFDE68A),
              Color(0xFFF59E0B),
              Color(0xFF78350F),
            ],
            stops: [0.0, 0.35, 0.65, 1.0],
          ).createShader(flapperRect),
      );
      canvas.drawPath(
        flapperPath,
        Paint()
          ..color = const Color(0xFF451A03).withValues(alpha: 0.72)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.9,
      );
      // Mounting pivot rivet pin.
      SkeuomorphicCardPainter.paintCornerScrew(
        canvas,
        Offset.zero,
        3.2,
        const Color(0xFFFDE68A),
        angle: 0.2,
      );
      canvas.restore();
    }

    // 8. Embossed brass/cream trophy winner plaque at the bottom.
    if (hasWinner) {
      final winnerText = 'Winner: ${segments[payload.selectedIndex!]}';
      final bannerRect = Rect.fromLTWH(14, height - 36, width - 28, 25);
      final plaqueColor = isDark
          ? const Color(0xFF423215)
          : const Color(0xFFFEF3C7);
      SkeuomorphicCardPainter.paintRaisedKeycap(
        canvas,
        bannerRect,
        radius: 7.0,
        color: plaqueColor,
        skirtHeight: 2.5,
      );
      final winnerInk = ensureWcagTextContrast(
        isDark ? const Color(0xFFFEF3C7) : const Color(0xFF451A03),
        plaqueColor,
      );
      final winnerTp = TextPainter(
        text: TextSpan(
          text: winnerText,
          style: TextStyle(
            color: winnerInk,
            fontSize: 11.5,
            fontWeight: FontWeight.w800,
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: max(20.0, bannerRect.width - 20));
      winnerTp.paint(
        canvas,
        Offset(
          bannerRect.center.dx - winnerTp.width / 2,
          bannerRect.center.dy - winnerTp.height / 2,
        ),
      );
    }

    canvas.restore();
  }

  static void _paintAiFlowNode(Canvas canvas, CanvasNode node) {
    final payload = node.payload is AiFlowNodePayload
        ? node.payload as AiFlowNodePayload
        : AiFlowNodePayload();
    final width = max(180.0, node.width);
    final height = max(120.0, node.height);
    final rect = Rect.fromLTWH(0, 0, width, height);
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(14));

    // Card surface
    canvas.drawRRect(rrect, Paint()..color = const Color(0xFFFFFFFF));

    canvas.save();
    canvas.clipRRect(rrect);

    // AI violet header band
    final headerHeight = min(44.0, height * 0.28);
    canvas.drawRect(
      Rect.fromLTWH(0, 0, width, headerHeight),
      Paint()..color = const Color(0xFFEDE9FE),
    );
    canvas.drawLine(
      Offset(0, headerHeight),
      Offset(width, headerHeight),
      Paint()
        ..color = const Color(0xFFDDD6FE)
        ..strokeWidth = 1,
    );

    // Sparkle icon badge (4-point diamond star)
    const sparkleCenter = Offset(22, 22);
    final sparklePath = Path()
      ..moveTo(sparkleCenter.dx, sparkleCenter.dy - 7)
      ..quadraticBezierTo(
        sparkleCenter.dx + 1.5,
        sparkleCenter.dy - 1.5,
        sparkleCenter.dx + 7,
        sparkleCenter.dy,
      )
      ..quadraticBezierTo(
        sparkleCenter.dx + 1.5,
        sparkleCenter.dy + 1.5,
        sparkleCenter.dx,
        sparkleCenter.dy + 7,
      )
      ..quadraticBezierTo(
        sparkleCenter.dx - 1.5,
        sparkleCenter.dy + 1.5,
        sparkleCenter.dx - 7,
        sparkleCenter.dy,
      )
      ..quadraticBezierTo(
        sparkleCenter.dx - 1.5,
        sparkleCenter.dy - 1.5,
        sparkleCenter.dx,
        sparkleCenter.dy - 7,
      )
      ..close();
    canvas.drawPath(sparklePath, Paint()..color = const Color(0xFF7C3AED));

    // Status pill colors
    final (statusBg, statusFg, statusLabel) = switch (payload.status) {
      'running' => (
        const Color(0xFFDBEAFE),
        const Color(0xFF1D4ED8),
        'Running',
      ),
      'completed' => (const Color(0xFFD1FAE5), const Color(0xFF047857), 'Done'),
      'error' => (const Color(0xFFFEE2E2), const Color(0xFFB91C1C), 'Error'),
      _ => (const Color(0xFFF3E8FF), const Color(0xFF6D28D9), 'Idle'),
    };

    final statusTp = TextPainter(
      text: TextSpan(
        text: statusLabel,
        style: TextStyle(
          color: statusFg,
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    final pillWidth = statusTp.width + 16;
    const pillHeight = 20.0;
    final pillRect = Rect.fromLTWH(
      width - pillWidth - 12,
      (headerHeight - pillHeight) / 2,
      pillWidth,
      pillHeight,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(pillRect, const Radius.circular(10)),
      Paint()..color = statusBg,
    );
    statusTp.paint(
      canvas,
      Offset(pillRect.left + 8, pillRect.center.dy - statusTp.height / 2),
    );

    // Title text
    final titleMaxWidth = max(40.0, pillRect.left - 44);
    final titleTp = TextPainter(
      text: TextSpan(
        text: payload.title,
        style: const TextStyle(
          color: Color(0xFF3B0764),
          fontSize: 13.5,
          fontWeight: FontWeight.w700,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: titleMaxWidth);
    titleTp.paint(canvas, Offset(36, (headerHeight - titleTp.height) / 2));

    // Prompt preview box
    final bodyTop = headerHeight + 12;
    final footerHeight = 28.0;
    final promptBoxHeight = max(36.0, height - bodyTop - footerHeight - 12);
    final promptRect = Rect.fromLTWH(14, bodyTop, width - 28, promptBoxHeight);
    canvas.drawRRect(
      RRect.fromRectAndRadius(promptRect, const Radius.circular(8)),
      Paint()..color = const Color(0xFFF8FAFC),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(promptRect, const Radius.circular(8)),
      Paint()
        ..color = const Color(0xFFE2E8F0)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );

    final promptText = payload.prompt.trim().isEmpty
        ? 'Enter AI flow prompt…'
        : payload.prompt.trim();
    final promptTp = TextPainter(
      text: TextSpan(
        text: promptText,
        style: const TextStyle(
          color: Color(0xFF334155),
          fontSize: 12,
          height: 1.35,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 3,
      ellipsis: '…',
    )..layout(maxWidth: max(20.0, promptRect.width - 16));
    promptTp.paint(canvas, Offset(promptRect.left + 8, promptRect.top + 8));

    // Footer output format & summary hint
    final formatLabel = switch (payload.outputFormat) {
      'document' => 'Output: Document',
      'summary' => 'Output: Summary',
      _ => 'Output: Sticky Notes',
    };
    final footerTp = TextPainter(
      text: TextSpan(
        text: formatLabel,
        style: const TextStyle(
          color: Color(0xFF6D28D9),
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: max(20.0, width - 28));
    footerTp.paint(canvas, Offset(14, height - footerHeight + 4));

    canvas.restore();

    // Accent outer border
    canvas.drawRRect(
      rrect,
      Paint()
        ..color = const Color(0xFF7C3AED)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );

    // Input port (left) and Output port (right)
    final portPaintFill = Paint()..color = const Color(0xFFFFFFFF);
    final portPaintStroke = Paint()
      ..color = const Color(0xFF7C3AED)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;
    final leftPort = Offset(0, height / 2);
    final rightPort = Offset(width, height / 2);
    canvas.drawCircle(leftPort, 5.5, portPaintFill);
    canvas.drawCircle(leftPort, 5.5, portPaintStroke);
    canvas.drawCircle(rightPort, 5.5, portPaintFill);
    canvas.drawCircle(rightPort, 5.5, portPaintStroke);
  }
}
