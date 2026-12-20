import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'dart:math' as math;

import 'package:flutter/material.dart' hide Viewport;
import 'package:flutter/services.dart';
import '../../../../app/responsive.dart';
import '../../../../app/theme.dart';
import '../../../../app/widgets/ui_primitives.dart';
import '../../../../domain/models/connector_edge.dart';
import '../../../../domain/models/node.dart';
import '../../../../domain/models/node_payload.dart';
import '../../../../domain/models/viewport.dart';
import '../../domain/canvas_selection.dart';
import 'canvas_bezel_chrome.dart';
import 'canvas_zoom_controls.dart';
import '../../utils/connector_router.dart';
import '../../utils/minimap_geometry.dart';

class CanvasMinimap extends StatefulWidget {
  final List<CanvasNode> nodes;
  final List<CanvasEdge> edges;
  final Viewport viewport;
  final Set<String> selectedNodeIds;
  final Size canvasSize;
  final ValueChanged<Offset> onViewportCenterChanged;
  final VoidCallback onFit;
  final VoidCallback onZoomIn;
  final VoidCallback onZoomOut;
  final VoidCallback? onZoomLevelReset;
  final VoidCallback onReset;
  final bool showEdges;
  final bool initiallyCollapsed;
  final bool autoCollapseWhenEmpty;
  final bool isPinned;
  final ValueChanged<bool>? onPinnedChanged;
  final VoidCallback? onJumpToStartView;
  final VoidCallback? onSetStartView;
  final Alignment collapsedAlignment;
  final bool bezelMode;
  final bool bezelLiftedAboveDock;
  final double bezelLeftInset;
  final ValueChanged<bool>? onExpandedChanged;

  const CanvasMinimap({
    super.key,
    required this.nodes,
    this.edges = const [],
    required this.viewport,
    this.selectedNodeIds = const {},
    required this.canvasSize,
    required this.onViewportCenterChanged,
    required this.onFit,
    required this.onZoomIn,
    required this.onZoomOut,
    this.onZoomLevelReset,
    required this.onReset,
    this.showEdges = true,
    this.initiallyCollapsed = false,
    this.autoCollapseWhenEmpty = false,
    this.isPinned = false,
    this.onPinnedChanged,
    this.onJumpToStartView,
    this.onSetStartView,
    this.collapsedAlignment = Alignment.bottomRight,
    this.bezelMode = false,
    this.bezelLiftedAboveDock = false,
    this.bezelLeftInset = CanvasBezelMetrics.thickness,
    this.onExpandedChanged,
  });

  @override
  State<CanvasMinimap> createState() => _CanvasMinimapState();
}

class _CanvasMinimapState extends State<CanvasMinimap> {
  late bool _collapsed;
  bool _autoCollapsed = false;
  bool _userExpandedWhileEmpty = false;
  bool _isHovered = false;
  bool _hasKeyboardFocus = false;
  final ScrollController _controlsScrollController = ScrollController();
  bool _hasHiddenControls = false;
  bool _hasControlsAfter = false;
  Offset? _dragStart;
  Offset? _dragGrabOffset;
  MinimapTransform? _gestureTransform;
  bool _draggingViewport = false;
  bool _didDrag = false;

  bool get _showControls => _isHovered || _hasKeyboardFocus;

  bool get _shouldAutoCollapse =>
      widget.autoCollapseWhenEmpty && !widget.isPinned && widget.nodes.isEmpty;

  bool? _lastNotifiedExpanded;

  void _scheduleExpandedNotification() {
    final expanded = !_collapsed;
    if (_lastNotifiedExpanded == expanded) return;
    _lastNotifiedExpanded = expanded;
    final callback = widget.onExpandedChanged;
    if (callback == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) callback(expanded);
    });
  }

  @override
  void initState() {
    super.initState();
    _controlsScrollController.addListener(_syncControlsScrollState);
    if (widget.initiallyCollapsed) {
      _collapsed = true;
    } else if (_shouldAutoCollapse) {
      _collapsed = true;
      _autoCollapsed = true;
    } else {
      _collapsed = false;
    }
    _scheduleExpandedNotification();
  }

  @override
  void dispose() {
    _controlsScrollController.dispose();
    super.dispose();
  }

  void _syncControlsScrollState() {
    if (!_controlsScrollController.hasClients) return;
    final position = _controlsScrollController.position;
    if (!position.hasContentDimensions) return;

    final hasHiddenControls = position.maxScrollExtent > 1;
    final hasControlsAfter = position.pixels < position.maxScrollExtent - 1;
    if (hasHiddenControls == _hasHiddenControls &&
        hasControlsAfter == _hasControlsAfter) {
      return;
    }
    if (!mounted) {
      _hasHiddenControls = hasHiddenControls;
      _hasControlsAfter = hasControlsAfter;
      return;
    }
    setState(() {
      _hasHiddenControls = hasHiddenControls;
      _hasControlsAfter = hasControlsAfter;
    });
  }

  void _scrollControlsToMore() {
    if (!_controlsScrollController.hasClients) return;
    final position = _controlsScrollController.position;
    if (!position.hasContentDimensions) return;

    final scrollDelta = math.max(96.0, position.viewportDimension * 0.75);
    final target = _hasControlsAfter
        ? math.min(position.maxScrollExtent, position.pixels + scrollDelta)
        : math.max(0.0, position.pixels - scrollDelta);
    _controlsScrollController.animateTo(
      target,
      duration: AppMotion.durationFor(context, AppMotion.hover),
      curve: AppMotion.smoothCurve,
    );
  }

  @override
  void didUpdateWidget(covariant CanvasMinimap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initiallyCollapsed != widget.initiallyCollapsed) {
      _collapsed = widget.initiallyCollapsed;
      _autoCollapsed = false;
      _userExpandedWhileEmpty = false;
    }
    if (oldWidget.autoCollapseWhenEmpty &&
        !widget.autoCollapseWhenEmpty &&
        _autoCollapsed) {
      _autoCollapsed = false;
      _collapsed = widget.initiallyCollapsed;
    }
    if (oldWidget.isPinned && !widget.isPinned && _shouldAutoCollapse) {
      _userExpandedWhileEmpty = false;
      _collapsed = true;
      _autoCollapsed = true;
    }
    if (widget.nodes.isNotEmpty) {
      _userExpandedWhileEmpty = false;
      if (_autoCollapsed) {
        _collapsed = false;
        _autoCollapsed = false;
      }
    } else if (widget.isPinned && _autoCollapsed) {
      _collapsed = false;
      _autoCollapsed = false;
    } else if (_shouldAutoCollapse && !_collapsed && !_userExpandedWhileEmpty) {
      _collapsed = true;
      _autoCollapsed = true;
    }
    _scheduleExpandedNotification();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = math.min(280.0, constraints.maxWidth);
        final height = math.min(170.0, constraints.maxHeight);
        final controlsVisible = _showControls || context.isCompactLayout;
        if (width < 96 || height < AppControlSize.minimumHitTarget) {
          return const SizedBox.shrink();
        }

        if (_collapsed) {
          final zoomControls = CanvasZoomControls(
            zoom: widget.viewport.zoom,
            compact: width < 240,
            bezelMode: widget.bezelMode,
            onZoomOut: widget.onZoomOut,
            onReset: widget.onZoomLevelReset ?? widget.onReset,
            onZoomIn: widget.onZoomIn,
          );
          void expandMinimap() {
            setState(() {
              _collapsed = false;
              _autoCollapsed = false;
              _userExpandedWhileEmpty = widget.nodes.isEmpty;
            });
            _scheduleExpandedNotification();
          }

          if (widget.bezelMode) {
            final uiScale = CanvasBezelMetrics.scaleOf(context);
            final rim = CanvasBezelMetrics.thicknessFor(uiScale);
            final lipHeight = CanvasBezelMetrics.bottomLipHeightFor(uiScale);
            final mapBtnSize = CanvasBezelMetrics.compactIconButtonSizeFor(
              uiScale,
            );
            final innerCluster = Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Semantics(
                  button: true,
                  label:
                      'Expand minimap. Current zoom ${(widget.viewport.zoom * 100).round()}%',
                  onTap: expandMinimap,
                  child: ExcludeSemantics(
                    child: CanvasBezelIconButton(
                      key: const ValueKey('canvas-minimap-collapsed-frame'),
                      icon: LucideIcons.map,
                      tooltip: 'Expand minimap',
                      visualSize: mapBtnSize,
                      onPressed: expandMinimap,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.xxs),
                zoomControls,
              ],
            );
            if (!widget.bezelLiftedAboveDock) {
              return Align(
                alignment: widget.collapsedAlignment,
                child: CanvasBezelLiquidReveal(
                  key: const ValueKey('canvas-bezel-reveal-bottom-left'),
                  anchor: CanvasBezelEdgeAnchor.bottom,
                  cornerAlignment: Alignment.bottomLeft,
                  silhouetteLabel: 'ZOOM',
                  featureTickCount: 2,
                  child: CanvasBezelConcaveCorner(
                    location: CanvasBezelCornerLocation.bottomLeft,
                    fixedHeight: lipHeight,
                    padding: EdgeInsets.only(
                      left: rim + 1.0,
                      right: AppSpacing.xs,
                    ),
                    child: innerCluster,
                  ),
                ),
              );
            }
            const cornerRadius = BorderRadius.horizontal(
              right: Radius.circular(AppRadius.panel),
            );
            const border = Border.fromBorderSide(BorderSide.none);
            return Align(
              alignment: widget.collapsedAlignment,
              child: CanvasBezelLiquidReveal(
                key: const ValueKey('canvas-bezel-reveal-bottom-left'),
                anchor: CanvasBezelEdgeAnchor.bottom,
                cornerAlignment: Alignment.bottomLeft,
                silhouetteLabel: 'ZOOM',
                featureTickCount: 2,
                child: CanvasBezelEdgeCluster(
                  minHeight: lipHeight,
                  borderRadius: cornerRadius,
                  border: border,
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.xs,
                  ),
                  child: innerCluster,
                ),
              ),
            );
          }
          final expandButton = _CollapsedMinimapButton(
            zoomLabel: '${(widget.viewport.zoom * 100).round()}%',
            onPressed: expandMinimap,
          );
          final anchorLeft = widget.collapsedAlignment.x < 0;
          return Align(
            alignment: widget.collapsedAlignment,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: anchorLeft
                  ? [
                      expandButton,
                      const SizedBox(width: AppSpacing.xxs),
                      zoomControls,
                    ]
                  : [
                      zoomControls,
                      const SizedBox(width: AppSpacing.xxs),
                      expandButton,
                    ],
            ),
          );
        }

        final size = Size(width, height);
        final transform = _buildTransform(size);
        final viewportWorld = _viewportWorldRect();
        final viewportMini = transform.worldRectToMinimap(viewportWorld);

        return Semantics(
          container: true,
          explicitChildNodes: true,
          label:
              'Canvas minimap. Tap or drag to navigate. When focused, use arrow keys to pan.',
          hint: 'Tab through the zoom, fit, reset, and collapse controls.',
          child: Focus(
            canRequestFocus: true,
            skipTraversal: false,
            onFocusChange: (hasFocus) {
              final keyboardFocus =
                  hasFocus &&
                  FocusManager.instance.highlightMode ==
                      FocusHighlightMode.traditional;
              if (_hasKeyboardFocus != keyboardFocus) {
                setState(() => _hasKeyboardFocus = keyboardFocus);
              }
            },
            onKeyEvent: _handleKeyboardNavigation,
            child: MouseRegion(
              onEnter: (_) {
                if (!_isHovered) {
                  setState(() => _isHovered = true);
                }
              },
              onExit: (_) {
                if (_isHovered || _hasKeyboardFocus) {
                  setState(() {
                    _isHovered = false;
                    if (FocusManager.instance.highlightMode !=
                        FocusHighlightMode.traditional) {
                      _hasKeyboardFocus = false;
                    }
                  });
                }
              },
              child: Listener(
                child: () {
                  final frameBorderRadius = widget.bezelMode
                      ? BorderRadius.only(
                          topRight: Radius.circular(tokens.controlRadius),
                        )
                      : BorderRadius.circular(tokens.controlRadius);
                  final minimapFrame = DecoratedBox(
                    key: const ValueKey('canvas-minimap-frame'),
                    decoration: BoxDecoration(
                      color: widget.bezelMode
                          ? tokens.panel
                          : tokens.panelElevated.withValues(alpha: 0.97),
                      borderRadius: frameBorderRadius,
                      border: widget.bezelMode
                          ? null
                          : Border.all(
                              color: tokens.panelBorder,
                              width: AppBorder.thin,
                            ),
                      boxShadow: widget.bezelMode || tokens.isBlueprintChrome
                          ? const []
                          : [
                              BoxShadow(
                                color: tokens.raisedShadow.withValues(
                                  alpha: 0.28,
                                ),
                                blurRadius: 14,
                                offset: const Offset(0, 5),
                              ),
                            ],
                    ),
                    child: ClipRRect(
                      borderRadius: frameBorderRadius,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTapUp: (details) {
                              if (_didDrag) return;
                              widget.onViewportCenterChanged(
                                transform.minimapToWorld(details.localPosition),
                              );
                            },
                            onPanStart: (details) {
                              _didDrag = false;
                              _gestureTransform = transform;
                              _dragStart = details.localPosition;
                              _draggingViewport = viewportMini.contains(
                                details.localPosition,
                              );
                              final pointerWorld = transform.minimapToWorld(
                                details.localPosition,
                              );
                              _dragGrabOffset = _draggingViewport
                                  ? viewportWorld.center - pointerWorld
                                  : Offset.zero;
                              if (!_draggingViewport) {
                                widget.onViewportCenterChanged(pointerWorld);
                              }
                            },
                            onPanUpdate: (details) {
                              final start = _dragStart;
                              final gestureTransform = _gestureTransform;
                              if (start == null || gestureTransform == null) {
                                return;
                              }
                              if ((details.localPosition - start).distance >
                                  2) {
                                _didDrag = true;
                              }

                              final pointerWorld = gestureTransform
                                  .minimapToWorld(details.localPosition);
                              widget.onViewportCenterChanged(
                                pointerWorld + (_dragGrabOffset ?? Offset.zero),
                              );
                            },
                            onPanEnd: (_) {
                              _dragStart = null;
                              _dragGrabOffset = null;
                              _gestureTransform = null;
                              _draggingViewport = false;
                              _didDrag = false;
                            },
                            onPanCancel: () {
                              _dragStart = null;
                              _dragGrabOffset = null;
                              _gestureTransform = null;
                              _draggingViewport = false;
                              _didDrag = false;
                            },
                            child: CustomPaint(
                              painter: _CanvasMinimapPainter(
                                nodes: widget.nodes,
                                edges: widget.edges,
                                selectedNodeIds: widget.selectedNodeIds,
                                transform: transform,
                                viewportRect: viewportMini,
                                tokens: tokens,
                                showEdges: widget.showEdges,
                                emptyStateStyle: Theme.of(context)
                                    .textTheme
                                    .labelSmall!
                                    .copyWith(
                                      color: tokens.blueprintInkMuted,
                                      fontWeight: FontWeight.w600,
                                      letterSpacing:
                                          AppTypography.overlineTracking,
                                    ),
                              ),
                              child: const SizedBox.expand(),
                            ),
                          ),
                          if (height >= 52)
                            Positioned(
                              left: AppSpacing.sm,
                              bottom: AppSpacing.xs + AppSpacing.xxs,
                              child: IgnorePointer(
                                child: Text(
                                  'MINIMAP',
                                  style: Theme.of(context).textTheme.labelSmall!
                                      .copyWith(
                                        color: tokens.blueprintInkMuted,
                                        fontWeight: FontWeight.w600,
                                        letterSpacing:
                                            AppTypography.overlineTracking,
                                      ),
                                ),
                              ),
                            ),
                          Positioned(
                            right: AppBorder.thin,
                            top: AppBorder.thin,
                            width: math.max(0.0, width - AppBorder.thin * 2),
                            height: AppControlSize.minimumHitTarget,
                            child: IgnorePointer(
                              ignoring: !controlsVisible,
                              child: AnimatedOpacity(
                                key: const ValueKey('canvas-minimap-controls'),
                                opacity: controlsVisible ? 1.0 : 0.0,
                                duration: AppMotion.durationFor(
                                  context,
                                  AppMotion.hover,
                                ),
                                curve: AppMotion.smoothCurve,
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: tokens.panelElevated.withValues(
                                      alpha: 0.92,
                                    ),
                                    borderRadius: BorderRadius.circular(
                                      tokens.controlRadius,
                                    ),
                                    border: Border.all(
                                      color: tokens.panelBorder,
                                      width: AppBorder.thin,
                                    ),
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: AppSpacing.xxs,
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: NotificationListener<ScrollMetricsNotification>(
                                            onNotification: (_) {
                                              _syncControlsScrollState();
                                              return false;
                                            },
                                            child: SingleChildScrollView(
                                              controller:
                                                  _controlsScrollController,
                                              scrollDirection: Axis.horizontal,
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  _MiniMapIconButton(
                                                    icon: LucideIcons.minus,
                                                    tooltip: 'Zoom out canvas',
                                                    onPressed: widget.onZoomOut,
                                                  ),
                                                  GestureDetector(
                                                    key: const ValueKey(
                                                      'canvas-minimap-zoom-level',
                                                    ),
                                                    onDoubleTap:
                                                        widget
                                                            .onZoomLevelReset ??
                                                        widget.onReset,
                                                    child: Tooltip(
                                                      message:
                                                          'Zoom level. Double-click to reset to 100%',
                                                      child: UiBadge(
                                                        '${(widget.viewport.zoom * 100).round()}%',
                                                        variant: UiBadgeVariant
                                                            .secondary,
                                                      ),
                                                    ),
                                                  ),
                                                  _MiniMapIconButton(
                                                    icon: LucideIcons.plus,
                                                    tooltip: 'Zoom in canvas',
                                                    onPressed: widget.onZoomIn,
                                                  ),
                                                  _MiniMapIconButton(
                                                    icon: LucideIcons.focus,
                                                    tooltip:
                                                        'Fit canvas content',
                                                    onPressed: widget.onFit,
                                                  ),
                                                  _MiniMapIconButton(
                                                    icon: LucideIcons.refreshCw,
                                                    tooltip:
                                                        'Reset canvas view',
                                                    onPressed: widget.onReset,
                                                  ),
                                                  if (widget.onJumpToStartView !=
                                                          null ||
                                                      widget.onSetStartView !=
                                                          null)
                                                    _MiniMapIconButton(
                                                      key: const ValueKey(
                                                        'minimap-start-view',
                                                      ),
                                                      icon:
                                                          widget.onJumpToStartView !=
                                                              null
                                                          ? LucideIcons.house
                                                          : LucideIcons.flag,
                                                      tooltip:
                                                          widget.onJumpToStartView !=
                                                              null
                                                          ? 'Jump to start view'
                                                          : 'Set start view',
                                                      onPressed:
                                                          widget
                                                              .onJumpToStartView ??
                                                          widget
                                                              .onSetStartView!,
                                                    ),
                                                  if (widget.onPinnedChanged !=
                                                      null)
                                                    _MiniMapIconButton(
                                                      key: const ValueKey(
                                                        'minimap-pin-toggle',
                                                      ),
                                                      icon: widget.isPinned
                                                          ? LucideIcons.pin
                                                          : Icons
                                                                .push_pin_outlined,
                                                      tooltip: widget.isPinned
                                                          ? 'Unpin minimap'
                                                          : 'Pin minimap',
                                                      onPressed: () =>
                                                          widget
                                                              .onPinnedChanged!(
                                                            !widget.isPinned,
                                                          ),
                                                    ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                        if (_hasHiddenControls &&
                                            width >=
                                                AppControlSize
                                                            .minimumHitTarget *
                                                        3 +
                                                    AppSpacing.xxs * 2 +
                                                    AppBorder.thin * 2)
                                          _MiniMapIconButton(
                                            key: const ValueKey(
                                              'canvas-minimap-scroll-more',
                                            ),
                                            icon: _hasControlsAfter
                                                ? LucideIcons.chevronRight
                                                : LucideIcons.chevronLeft,
                                            tooltip: _hasControlsAfter
                                                ? 'More controls to the right'
                                                : 'Scroll left for earlier controls',
                                            onPressed: _scrollControlsToMore,
                                          ),
                                        _MiniMapIconButton(
                                          key: const ValueKey(
                                            'canvas-minimap-collapse',
                                          ),
                                          icon: LucideIcons.minimize2,
                                          tooltip: 'Collapse minimap',
                                          onPressed: () {
                                            setState(() {
                                              _collapsed = true;
                                              _autoCollapsed = false;
                                              _userExpandedWhileEmpty = false;
                                              _isHovered = false;
                                              _hasKeyboardFocus = false;
                                            });
                                            _scheduleExpandedNotification();
                                          },
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                  if (!widget.bezelMode) return minimapFrame;
                  final palette = CanvasBezelPalette.of(context);
                  final cradleBorder = BorderRadius.only(
                    topRight: Radius.circular(tokens.controlRadius + 3),
                  );
                  return Padding(
                    padding: EdgeInsets.only(
                      left: 0.0,
                      bottom: widget.bezelLiftedAboveDock
                          ? 0
                          : CanvasBezelMetrics.thicknessFor(
                              CanvasBezelMetrics.scaleOf(context),
                            ),
                    ),
                    child: TweenAnimationBuilder<double>(
                      tween: Tween<double>(begin: 0, end: 1),
                      duration: AppMotion.durationFor(
                        context,
                        AppMotion.snappy,
                      ),
                      curve: AppMotion.settleCurve,
                      builder: (context, progress, child) => ClipRect(
                        child: Align(
                          alignment: Alignment.bottomLeft,
                          heightFactor: progress.clamp(0.08, 1.0),
                          child: Opacity(
                            opacity: progress.clamp(0.0, 1.0),
                            child: child,
                          ),
                        ),
                      ),
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          const Positioned(
                            right: -15,
                            bottom: 0,
                            child: CanvasBezelDockCradleWing(isLeft: false),
                          ),
                          DecoratedBox(
                            decoration: BoxDecoration(
                              color: palette.bezelFill,
                              borderRadius: cradleBorder,
                            ),
                            child: Padding(
                              padding: EdgeInsets.only(
                                left: widget.bezelLeftInset > 0
                                    ? widget.bezelLeftInset
                                    : 0.0,
                                top: 3.0,
                                right: 3.0,
                              ),
                              child: minimapFrame,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }(),
              ),
            ),
          ),
        );
      },
    );
  }

  KeyEventResult _handleKeyboardNavigation(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final viewport = _viewportWorldRect();
    final step = Offset(viewport.width * 0.1, viewport.height * 0.1);
    final delta = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowLeft => Offset(-step.dx, 0),
      LogicalKeyboardKey.arrowRight => Offset(step.dx, 0),
      LogicalKeyboardKey.arrowUp => Offset(0, -step.dy),
      LogicalKeyboardKey.arrowDown => Offset(0, step.dy),
      _ => null,
    };
    if (delta == null) return KeyEventResult.ignored;
    widget.onViewportCenterChanged(viewport.center + delta);
    return KeyEventResult.handled;
  }

  Rect _viewportWorldRect() {
    final zoom = widget.viewport.zoom.isFinite && widget.viewport.zoom > 0
        ? widget.viewport.zoom
        : 1.0;
    final width =
        widget.canvasSize.width.isFinite && widget.canvasSize.width > 0
        ? widget.canvasSize.width / zoom
        : 1.0;
    final height =
        widget.canvasSize.height.isFinite && widget.canvasSize.height > 0
        ? widget.canvasSize.height / zoom
        : 1.0;
    final x = widget.viewport.x.isFinite ? -widget.viewport.x / zoom : 0.0;
    final y = widget.viewport.y.isFinite ? -widget.viewport.y / zoom : 0.0;
    return Rect.fromLTWH(x, y, width, height);
  }

  MinimapTransform _buildTransform(Size mapSize) {
    return MinimapTransform.fromWorldBounds(
      MinimapTransform.worldBoundsFor(
        nodeBounds: widget.nodes
            .where((node) => node.visible)
            .map((node) => node.bounds),
        viewportBounds: _viewportWorldRect(),
      ),
      mapSize,
    );
  }
}

class _CollapsedMinimapButton extends StatelessWidget {
  final String zoomLabel;
  final VoidCallback onPressed;

  const _CollapsedMinimapButton({
    required this.zoomLabel,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return DecoratedBox(
      key: const ValueKey('canvas-minimap-collapsed-frame'),
      decoration: BoxDecoration(
        color: tokens.panelElevated.withValues(alpha: 0.97),
        borderRadius: BorderRadius.circular(tokens.controlRadius),
        border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
      ),
      child: Tooltip(
        message: 'Expand minimap',
        excludeFromSemantics: true,
        child: UiButton(
          onPressed: onPressed,
          variant: UiButtonVariant.ghost,
          size: UiButtonSize.xs,
          semanticsLabel: 'Expand minimap. Current zoom $zoomLabel',
          child: const Icon(LucideIcons.map, size: AppIconSize.regular),
        ),
      ),
    );
  }
}

class _MiniMapIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  const _MiniMapIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return UiIconButton(
      icon: icon,
      tooltip: tooltip,
      size: UiButtonSize.sm,
      onPressed: onPressed,
    );
  }
}

class _CanvasMinimapPainter extends CustomPainter {
  final List<CanvasNode> nodes;
  final List<CanvasEdge> edges;
  final Set<String> selectedNodeIds;
  final MinimapTransform transform;
  final Rect viewportRect;
  final AppTokens tokens;
  final bool showEdges;
  final TextStyle emptyStateStyle;
  _CanvasMinimapPainter({
    required this.nodes,
    required this.edges,
    required this.selectedNodeIds,
    required this.transform,
    required this.viewportRect,
    required this.tokens,
    required this.showEdges,
    required this.emptyStateStyle,
  });

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = tokens.blueprintCanvas,
    );

    final mapRect = transform.mapRect;
    canvas.save();
    canvas.clipRect(mapRect);
    _paintGrid(canvas, mapRect);

    final visibleNodes = CanvasSelectionMath.paintOrder(
      nodes.where((node) => node.visible),
    );
    final nodeMap = {for (final node in visibleNodes) node.id: node};

    if (showEdges) {
      _paintEdges(canvas, nodeMap);
    }
    for (final node in visibleNodes) {
      _paintNode(canvas, node);
    }

    final viewportPaint = Paint()
      ..color = tokens.blueprintInk.withValues(alpha: 0.16)
      ..style = PaintingStyle.fill;
    final viewportStroke = Paint()
      ..color = tokens.blueprintInk
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    final visibleViewport = viewportRect.intersect(mapRect);
    if (!visibleViewport.isEmpty) {
      canvas.drawRect(visibleViewport, viewportPaint);
      canvas.drawRect(visibleViewport, viewportStroke);
    }
    canvas.restore();

    if (visibleNodes.isEmpty) {
      final textPainter = TextPainter(
        text: TextSpan(text: 'NO NODES', style: emptyStateStyle),
        textDirection: TextDirection.ltr,
      )..layout();
      textPainter.paint(
        canvas,
        Offset(
          (size.width - textPainter.width) / 2,
          (size.height - textPainter.height) / 2,
        ),
      );
    }
  }

  void _paintGrid(Canvas canvas, Rect mapRect) {
    final paint = Paint()
      ..color = tokens.blueprintGrid.withValues(alpha: 0.12)
      ..strokeWidth = 0.5;
    const step = 16.0;
    for (double x = mapRect.left; x <= mapRect.right; x += step) {
      canvas.drawLine(Offset(x, mapRect.top), Offset(x, mapRect.bottom), paint);
    }
    for (double y = mapRect.top; y <= mapRect.bottom; y += step) {
      canvas.drawLine(Offset(mapRect.left, y), Offset(mapRect.right, y), paint);
    }
  }

  void _paintEdges(Canvas canvas, Map<String, CanvasNode> nodeMap) {
    for (final edge in edges) {
      final points = ConnectorRouter.routePointsForEdge(edge, nodeMap);
      if (points.length < 2) continue;
      final path = ConnectorRouter.routeEdge(
        points.first,
        edge.sourceAnchor,
        points.last,
        edge.targetAnchor,
        edge.routing,
        waypoints: edge.waypoints,
      );
      final mapped = _mapPath(path);
      final paint = Paint()
        ..color = edge.strokeColor.withValues(alpha: 0.52)
        ..style = PaintingStyle.stroke
        ..strokeWidth = selectedNodeIds.contains(edge.id) ? 1.5 : 0.8;
      canvas.drawPath(mapped, paint);
    }
  }

  Path _mapPath(Path path) {
    final result = Path();
    for (final metric in path.computeMetrics()) {
      final length = metric.length;
      final steps = math.max(2, (length / 24).ceil());
      for (int i = 0; i <= steps; i++) {
        final tangent = metric.getTangentForOffset(length * i / steps);
        if (tangent == null) continue;
        final point = transform.worldToMinimap(tangent.position);
        if (i == 0) {
          result.moveTo(point.dx, point.dy);
        } else {
          result.lineTo(point.dx, point.dy);
        }
      }
    }
    return result;
  }

  void _paintNode(Canvas canvas, CanvasNode node) {
    final rect = transform.worldRectToMinimap(node.bounds);
    if (rect.isEmpty) return;
    final color = _nodeColor(node.type);
    final isSelected = selectedNodeIds.contains(node.id);
    final fill = Paint()
      ..color = color.withValues(
        alpha: node.type == NodeType.frame ? 0.16 : 0.78,
      )
      ..style = PaintingStyle.fill;
    final stroke = Paint()
      ..color = isSelected ? tokens.selection : color
      ..style = PaintingStyle.stroke
      ..strokeWidth = isSelected ? 1.8 : 0.7;

    if (node.type == NodeType.ellipse) {
      canvas.drawOval(rect, fill);
      canvas.drawOval(rect, stroke);
    } else {
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(1.5)),
        fill,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(1.5)),
        stroke,
      );
    }
  }

  Color _nodeColor(NodeType type) {
    switch (type) {
      case NodeType.frame:
      case NodeType.group:
      case NodeType.nestedBoard:
        return tokens.blueprintHighlight;
      case NodeType.stickyNote:
      case NodeType.todoList:
        return tokens.blueprintInk;
      case NodeType.image:
      case NodeType.annotatedImage:
      case NodeType.model3d:
      case NodeType.videoCard:
      case NodeType.audioCard:
        return tokens.blueprintInkMuted;
      case NodeType.line:
      case NodeType.arrow:
        return tokens.blueprintInkMuted;
      default:
        return tokens.blueprintInk;
    }
  }

  @override
  bool shouldRepaint(covariant _CanvasMinimapPainter oldDelegate) {
    return oldDelegate.nodes != nodes ||
        oldDelegate.edges != edges ||
        oldDelegate.selectedNodeIds != selectedNodeIds ||
        oldDelegate.transform != transform ||
        oldDelegate.viewportRect != viewportRect ||
        oldDelegate.tokens != tokens ||
        oldDelegate.showEdges != showEdges ||
        oldDelegate.emptyStateStyle != emptyStateStyle;
  }
}
