import 'dart:math' as math;

import 'package:flutter/material.dart' hide Viewport;
import 'package:flutter/services.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;

import '../../../../app/theme.dart';
import '../../../../app/widgets/ui_primitives.dart';
import '../../../../domain/models/connector_edge.dart';
import '../../../../domain/models/design_tokens.dart';
import '../../../../domain/models/node.dart';
import '../../../../domain/models/node_payload.dart';
import '../../../../domain/models/viewport.dart';
import '../../utils/canvas_image_cache.dart';
import '../painters/canvas_painter.dart';
import '../painters/grid_painter.dart';

/// Fullscreen slideshow presentation overlay for Canva & Decks [NodeType.frame] slides.
class DeckPresentOverlay extends StatefulWidget {
  final List<CanvasNode> allPageNodes;
  final List<CanvasEdge> edges;
  final List<CanvasNode> slides;
  final int initialIndex;
  final DesignTokenSet? designTokens;
  final CanvasImageCache? imageCache;
  final ValueChanged<int>? onIndexChanged;
  final ValueChanged<CanvasNode>? onFocusOnCanvas;
  final VoidCallback onClose;

  const DeckPresentOverlay({
    super.key,
    required this.allPageNodes,
    this.edges = const [],
    required this.slides,
    this.initialIndex = 0,
    this.designTokens,
    this.imageCache,
    this.onIndexChanged,
    this.onFocusOnCanvas,
    required this.onClose,
  });

  @override
  State<DeckPresentOverlay> createState() => _DeckPresentOverlayState();
}

class _DeckPresentOverlayState extends State<DeckPresentOverlay> {
  late int _index;

  @override
  void initState() {
    super.initState();
    _index = _clampIndex(widget.initialIndex);
  }

  @override
  void didUpdateWidget(covariant DeckPresentOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    final clamped = _clampIndex(_index);
    if (clamped != _index) {
      _index = clamped;
    }
  }

  int _clampIndex(int raw) {
    if (widget.slides.isEmpty) return 0;
    return raw.clamp(0, widget.slides.length - 1);
  }

  void _goTo(int next) {
    if (widget.slides.isEmpty) return;
    final clamped = _clampIndex(next);
    if (clamped == _index) return;
    setState(() => _index = clamped);
    widget.onIndexChanged?.call(clamped);
  }

  KeyEventResult _handleKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      widget.onClose();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowRight ||
        key == LogicalKeyboardKey.space ||
        key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.pageDown) {
      if (_index < widget.slides.length - 1) {
        _goTo(_index + 1);
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.pageUp) {
      if (_index > 0) {
        _goTo(_index - 1);
      }
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (widget.slides.isEmpty) {
      return ColoredBox(
        color: tokens.canvas,
        child: Center(
          child: UiButton(
            onPressed: widget.onClose,
            child: const Text('Close Present Mode'),
          ),
        ),
      );
    }

    final slide = widget.slides[_index];
    final slidePayload = slide.payload as FramePayload;
    final slideRect = slide.bounds;
    final slideNodes = widget.allPageNodes
        .where((node) {
          if (node.id == slide.id) return true;
          if (node.parentId == slide.id) return true;
          return slideRect.overlaps(node.bounds);
        })
        .toList(growable: false);
    final renderTokens = isDark
        ? CanvasRenderTokens.dark
        : CanvasRenderTokens.light;

    return Focus(
      autofocus: true,
      onKeyEvent: _handleKey,
      child: Material(
        color: tokens.canvas,
        child: SafeArea(
          key: const ValueKey('deck-present-overlay'),
          child: Column(
            children: [
              // Top presentation header HUD
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.sm,
                ),
                child: Row(
                  children: [
                    Icon(LucideIcons.monitor, size: 16, color: tokens.accent),
                    const SizedBox(width: AppSpacing.xs),
                    Flexible(
                      child: Text(
                        slidePayload.name,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          color: tokens.text,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    UiBadge('${slide.width.round()} × ${slide.height.round()}'),
                    const Spacer(),
                    if (widget.onFocusOnCanvas != null) ...[
                      UiButton(
                        key: const ValueKey('deck-present-edit-btn'),
                        variant: UiButtonVariant.secondary,
                        size: UiButtonSize.sm,
                        onPressed: () {
                          widget.onFocusOnCanvas!(slide);
                          widget.onClose();
                        },
                        child: const Text('Edit Slide'),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                    ],
                    UiIconButton(
                      key: const ValueKey('deck-present-close-btn'),
                      icon: LucideIcons.x,
                      tooltip: 'Exit Present (Esc)',
                      onPressed: widget.onClose,
                    ),
                  ],
                ),
              ),
              // Main live-canvas slide stage
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.lg,
                    vertical: AppSpacing.xs,
                  ),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final stageW = math.max(120.0, constraints.maxWidth);
                      final stageH = math.max(120.0, constraints.maxHeight);
                      final zoom = math
                          .min(
                            stageW / math.max(1.0, slide.width),
                            stageH / math.max(1.0, slide.height),
                          )
                          .clamp(Viewport.minZoom, Viewport.maxZoom);
                      final vx =
                          (stageW - slide.width * zoom) / 2 - slide.x * zoom;
                      final vy =
                          (stageH - slide.height * zoom) / 2 - slide.y * zoom;

                      return GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          if (_index < widget.slides.length - 1) {
                            _goTo(_index + 1);
                          }
                        },
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(AppRadius.panel),
                          child: Container(
                            width: stageW,
                            height: stageH,
                            decoration: BoxDecoration(
                              color: tokens.panel,
                              border: Border.all(
                                color: tokens.panelBorder,
                                width: AppBorder.thin,
                              ),
                              borderRadius: BorderRadius.circular(
                                AppRadius.panel,
                              ),
                            ),
                            child: CustomPaint(
                              size: Size(stageW, stageH),
                              painter: CanvasPainter(
                                nodes: slideNodes,
                                edges: widget.edges,
                                viewport: Viewport(x: vx, y: vy, zoom: zoom),
                                selectedNodeIds: const <String>{},
                                renderTokens: renderTokens,
                                designTokens: widget.designTokens,
                                renderEdges: true,
                                renderNodes: true,
                                renderForeground: false,
                                showQuickCreateHandles: false,
                                showEditorGuides: false,
                                imageCache: widget.imageCache,
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
              // Bottom slide navigator pill
              Padding(
                padding: const EdgeInsets.only(
                  bottom: AppSpacing.md,
                  top: AppSpacing.xs,
                  left: AppSpacing.md,
                  right: AppSpacing.md,
                ),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm,
                    vertical: AppSpacing.xxs + 2,
                  ),
                  decoration: BoxDecoration(
                    color: tokens.panelElevated,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    border: Border.all(
                      color: tokens.panelBorder,
                      width: AppBorder.thin,
                    ),
                  ),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        UiIconButton(
                          key: const ValueKey('deck-present-prev-btn'),
                          icon: LucideIcons.chevronLeft,
                          tooltip: 'Previous Slide',
                          size: UiButtonSize.sm,
                          onPressed: _index > 0
                              ? () => _goTo(_index - 1)
                              : null,
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        Text(
                          '${_index + 1} / ${widget.slides.length}',
                          key: const ValueKey('deck-present-counter'),
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(
                                color: tokens.text,
                                fontWeight: FontWeight.w600,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        for (var i = 0; i < widget.slides.length; i++) ...[
                          UiPressable(
                            key: ValueKey('deck-present-dot-$i'),
                            onTap: () => _goTo(i),
                            borderRadius: BorderRadius.circular(AppRadius.pill),
                            child: AnimatedContainer(
                              duration: AppMotion.short,
                              width: i == _index ? 18 : 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: i == _index
                                    ? tokens.accent
                                    : tokens.panelBorder,
                                borderRadius: BorderRadius.circular(
                                  AppRadius.pill,
                                ),
                              ),
                            ),
                          ),
                          if (i < widget.slides.length - 1)
                            const SizedBox(width: 6),
                        ],
                        const SizedBox(width: AppSpacing.xs),
                        UiIconButton(
                          key: const ValueKey('deck-present-next-btn'),
                          icon: LucideIcons.chevronRight,
                          tooltip: 'Next Slide',
                          size: UiButtonSize.sm,
                          onPressed: _index < widget.slides.length - 1
                              ? () => _goTo(_index + 1)
                              : null,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
