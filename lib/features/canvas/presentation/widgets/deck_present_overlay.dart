import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart' hide Viewport;
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart'
    as shadcn
    show LucideIcons, Theme;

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
import 'deck_present_painters.dart';
import 'presentation_fullscreen.dart';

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

class _DeckPresentOverlayState extends State<DeckPresentOverlay>
    with SingleTickerProviderStateMixin {
  static const Duration _laserTrailLifetime = Duration(milliseconds: 650);

  late int _index;
  int _navDirection = 1;
  late final FocusNode _focusNode;

  DeckPresenterTool _tool = DeckPresenterTool.navigate;
  Color _laserColor = DeckPresenterColors.crimson;
  Color _inkColor = DeckPresenterColors.crimson;
  bool _blackout = false;
  bool _showSlideGrid = false;
  bool _showShortcutsHelp = false;
  bool _showSpeakerNotes = false;
  bool _isFullscreen = false;

  // Presentation elapsed timer state.
  Timer? _elapsedTimer;
  int _elapsedSeconds = 0;
  bool _timerRunning = true;

  // Ephemeral laser pointer trail & spotlight position in normalized (0..1) coords.
  final List<DeckLaserSample> _laserSamples = <DeckLaserSample>[];
  Offset? _laserPosition;
  Offset? _spotlightPosition;
  DateTime _laserNow = DateTime.now();
  Ticker? _laserTicker;

  // Ephemeral per-slide presenter ink strokes keyed by slide id.
  final Map<String, List<DeckPresenterStroke>> _slideStrokes =
      <String, List<DeckPresenterStroke>>{};
  DeckPresenterStroke? _activeStroke;

  @override
  void initState() {
    super.initState();
    _index = _clampIndex(widget.initialIndex);
    _focusNode = FocusNode(debugLabel: 'deck-present-overlay-focus');
    _isFullscreen = isBrowserFullscreenActive;
    _startElapsedTimer();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _focusNode.requestFocus();
      }
    });
  }

  @override
  void didUpdateWidget(covariant DeckPresentOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    final clamped = _clampIndex(_index);
    if (clamped != _index) {
      _index = clamped;
    }
  }

  @override
  void dispose() {
    _elapsedTimer?.cancel();
    _laserTicker?.dispose();
    _focusNode.dispose();
    if (_isFullscreen) {
      unawaited(exitBrowserFullscreen());
    }
    super.dispose();
  }

  void _startElapsedTimer() {
    _elapsedTimer?.cancel();
    _elapsedTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || !_timerRunning) return;
      setState(() => _elapsedSeconds++);
    });
  }

  void _toggleTimerRunning() {
    setState(() => _timerRunning = !_timerRunning);
  }

  void _resetTimer() {
    setState(() {
      _elapsedSeconds = 0;
      _timerRunning = true;
    });
  }

  int _clampIndex(int raw) {
    if (widget.slides.isEmpty) return 0;
    return raw.clamp(0, widget.slides.length - 1);
  }

  void _goTo(int next) {
    if (widget.slides.isEmpty) return;
    final clamped = _clampIndex(next);
    if (clamped == _index) return;
    setState(() {
      _navDirection = clamped > _index ? 1 : -1;
      _index = clamped;
      _activeStroke = null;
      _laserSamples.clear();
      _laserPosition = null;
      _showSlideGrid = false;
    });
    widget.onIndexChanged?.call(clamped);
  }

  void _setTool(DeckPresenterTool next) {
    setState(() {
      _tool = next;
      _activeStroke = null;
      if (next != DeckPresenterTool.laser) {
        _laserSamples.clear();
        _laserPosition = null;
        _stopLaserTickerIfIdle();
      }
      if (next == DeckPresenterTool.spotlight) {
        _spotlightPosition ??= const Offset(0.5, 0.5);
      }
      _blackout = false;
    });
  }

  void _ensureLaserTicker() {
    _laserTicker ??= createTicker(_onLaserTick);
    if (!_laserTicker!.isActive) {
      _laserTicker!.start();
    }
  }

  void _stopLaserTickerIfIdle() {
    if (_laserSamples.isEmpty && (_laserTicker?.isActive ?? false)) {
      _laserTicker?.stop();
    }
  }

  void _onLaserTick(Duration _) {
    if (!mounted) return;
    final now = DateTime.now();
    _laserSamples.removeWhere(
      (sample) => now.difference(sample.timestamp) > _laserTrailLifetime,
    );
    setState(() => _laserNow = now);
    _stopLaserTickerIfIdle();
  }

  void _recordLaserPosition(Offset local, Size slideSize) {
    if (slideSize.width <= 0 || slideSize.height <= 0) return;
    final norm = Offset(
      (local.dx / slideSize.width).clamp(0.0, 1.0),
      (local.dy / slideSize.height).clamp(0.0, 1.0),
    );
    final now = DateTime.now();
    setState(() {
      _laserNow = now;
      _laserPosition = norm;
      _laserSamples.add(
        DeckLaserSample(normalizedPosition: norm, timestamp: now),
      );
      if (_laserSamples.length > 96) {
        _laserSamples.removeRange(0, _laserSamples.length - 96);
      }
    });
    _ensureLaserTicker();
  }

  void _clearLaserHover() {
    if (_laserPosition == null) return;
    setState(() => _laserPosition = null);
  }

  void _updateSpotlightPosition(Offset local, Size slideSize) {
    if (slideSize.width <= 0 || slideSize.height <= 0) return;
    final norm = Offset(
      (local.dx / slideSize.width).clamp(0.0, 1.0),
      (local.dy / slideSize.height).clamp(0.0, 1.0),
    );
    setState(() => _spotlightPosition = norm);
  }

  void _beginInkStroke(Offset local, Size slideSize) {
    if (slideSize.width <= 0 || slideSize.height <= 0) return;
    final norm = Offset(
      (local.dx / slideSize.width).clamp(0.0, 1.0),
      (local.dy / slideSize.height).clamp(0.0, 1.0),
    );
    setState(() {
      _activeStroke = DeckPresenterStroke(
        normalizedPoints: [norm],
        color: _inkColor,
        strokeWidth: 4.0,
        isHighlighter: _tool == DeckPresenterTool.highlighter,
      );
    });
  }

  void _extendInkStroke(Offset local, Size slideSize) {
    final active = _activeStroke;
    if (active == null || slideSize.width <= 0 || slideSize.height <= 0) {
      return;
    }
    final norm = Offset(
      (local.dx / slideSize.width).clamp(0.0, 1.0),
      (local.dy / slideSize.height).clamp(0.0, 1.0),
    );
    setState(() {
      _activeStroke = active.copyWithPoint(norm);
    });
  }

  void _finishInkStroke(String slideId) {
    final active = _activeStroke;
    if (active == null) return;
    setState(() {
      _slideStrokes
          .putIfAbsent(slideId, () => <DeckPresenterStroke>[])
          .add(active);
      _activeStroke = null;
    });
  }

  void _undoInkStroke(String slideId) {
    final strokes = _slideStrokes[slideId];
    if (strokes == null || strokes.isEmpty) return;
    setState(() {
      strokes.removeLast();
    });
  }

  void _clearSlideInk(String slideId) {
    final hasAny =
        (_slideStrokes[slideId]?.isNotEmpty ?? false) || _activeStroke != null;
    if (!hasAny) return;
    setState(() {
      _slideStrokes.remove(slideId);
      _activeStroke = null;
    });
  }

  Future<void> _toggleFullscreen() async {
    final next = await toggleBrowserFullscreen();
    if (!mounted) return;
    setState(() => _isFullscreen = next);
  }

  List<CanvasNode> _nodesForSlide(
    CanvasNode slide,
    Map<String, CanvasNode> nodeById,
    Set<String> topLevelSlideIds,
  ) {
    final slideRect = slide.bounds;

    bool belongsToThisSlide(CanvasNode node) {
      if (node.id == slide.id) return true;
      var cursorId = node.parentId;
      var hops = 0;
      while (cursorId != null && hops < 32) {
        if (cursorId == slide.id) return true;
        if (topLevelSlideIds.contains(cursorId)) {
          return false;
        }
        cursorId = nodeById[cursorId]?.parentId;
        hops++;
      }
      if (node.type == NodeType.frame) return false;
      return slideRect.overlaps(node.bounds);
    }

    return widget.allPageNodes
        .where(belongsToThisSlide)
        .toList(growable: false);
  }

  KeyEventResult _handleKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final primaryMod =
        HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed;
    final shift = HardwareKeyboard.instance.isShiftPressed;

    if (key == LogicalKeyboardKey.escape) {
      if (_showShortcutsHelp) {
        setState(() => _showShortcutsHelp = false);
      } else if (_showSlideGrid) {
        setState(() => _showSlideGrid = false);
      } else if (_blackout) {
        setState(() => _blackout = false);
      } else {
        widget.onClose();
      }
      return KeyEventResult.handled;
    }

    if (key == LogicalKeyboardKey.f1 ||
        (shift && key == LogicalKeyboardKey.slash)) {
      setState(() {
        _showShortcutsHelp = !_showShortcutsHelp;
        if (_showShortcutsHelp) _showSlideGrid = false;
      });
      return KeyEventResult.handled;
    }

    if (key == LogicalKeyboardKey.keyG && !primaryMod) {
      setState(() {
        _showSlideGrid = !_showSlideGrid;
        if (_showSlideGrid) _showShortcutsHelp = false;
      });
      return KeyEventResult.handled;
    }

    if (key == LogicalKeyboardKey.keyB && !primaryMod) {
      setState(() => _blackout = !_blackout);
      return KeyEventResult.handled;
    }

    if (key == LogicalKeyboardKey.keyN && !primaryMod) {
      setState(() => _showSpeakerNotes = !_showSpeakerNotes);
      return KeyEventResult.handled;
    }

    if (key == LogicalKeyboardKey.keyF &&
        !primaryMod &&
        isBrowserFullscreenSupported) {
      unawaited(_toggleFullscreen());
      return KeyEventResult.handled;
    }

    if (key == LogicalKeyboardKey.keyT && !primaryMod) {
      _toggleTimerRunning();
      return KeyEventResult.handled;
    }

    if (key == LogicalKeyboardKey.keyV || key == LogicalKeyboardKey.digit1) {
      _setTool(DeckPresenterTool.navigate);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyL || key == LogicalKeyboardKey.digit2) {
      _setTool(
        _tool == DeckPresenterTool.laser
            ? DeckPresenterTool.navigate
            : DeckPresenterTool.laser,
      );
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyP || key == LogicalKeyboardKey.digit3) {
      _setTool(
        _tool == DeckPresenterTool.pen
            ? DeckPresenterTool.navigate
            : DeckPresenterTool.pen,
      );
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyH || key == LogicalKeyboardKey.digit4) {
      _setTool(
        _tool == DeckPresenterTool.highlighter
            ? DeckPresenterTool.navigate
            : DeckPresenterTool.highlighter,
      );
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyS || key == LogicalKeyboardKey.digit5) {
      _setTool(
        _tool == DeckPresenterTool.spotlight
            ? DeckPresenterTool.navigate
            : DeckPresenterTool.spotlight,
      );
      return KeyEventResult.handled;
    }

    if (widget.slides.isNotEmpty) {
      final currentSlideId = widget.slides[_index].id;
      if (key == LogicalKeyboardKey.keyC && !primaryMod) {
        _clearSlideInk(currentSlideId);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.keyZ) {
        _undoInkStroke(currentSlideId);
        return KeyEventResult.handled;
      }
    }

    if (_showSlideGrid || _showShortcutsHelp || _blackout) {
      return KeyEventResult.ignored;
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
    if (key == LogicalKeyboardKey.home) {
      _goTo(0);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.end) {
      _goTo(widget.slides.length - 1);
      return KeyEventResult.handled;
    }

    return KeyEventResult.ignored;
  }

  String _formatElapsed(int totalSeconds) {
    final mins = totalSeconds ~/ 60;
    final secs = totalSeconds % 60;
    return '${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final appIsDark = Theme.of(context).brightness == Brightness.dark;
    final renderTokens = appIsDark
        ? CanvasRenderTokens.dark
        : CanvasRenderTokens.light;
    final stageTheme = AppTheme.darkTheme;
    final stageTokens = stageTheme.appTokens;

    return Theme(
      data: stageTheme,
      child: shadcn.Theme(
        data: AppTheme.shadcnThemeFor(
          AppColorTheme.slate,
          brightness: Brightness.dark,
        ),
        child: Builder(
          builder: (context) => _buildStage(
            context,
            stageTokens: stageTokens,
            renderTokens: renderTokens,
          ),
        ),
      ),
    );
  }

  Widget _buildStage(
    BuildContext context, {
    required AppTokens stageTokens,
    required CanvasRenderTokens renderTokens,
  }) {
    if (widget.slides.isEmpty) {
      return Material(
        color: stageTokens.canvas,
        child: SafeArea(
          key: const ValueKey('deck-present-overlay'),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'No slides available on this page',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: stageTokens.text,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                UiButton(
                  key: const ValueKey('deck-present-close-btn'),
                  onPressed: widget.onClose,
                  child: const Text('Close Present Mode'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final slide = widget.slides[_index];
    final slidePayload = slide.payload as FramePayload;
    final nodeById = <String, CanvasNode>{
      for (final n in widget.allPageNodes) n.id: n,
    };
    final topLevelSlideIds = widget.slides.map((s) => s.id).toSet();
    final slideNodes = _nodesForSlide(slide, nodeById, topLevelSlideIds);
    final slideStrokes =
        _slideStrokes[slide.id] ?? const <DeckPresenterStroke>[];
    final hasInkOnSlide = slideStrokes.isNotEmpty || _activeStroke != null;
    final isInkTool =
        _tool == DeckPresenterTool.pen ||
        _tool == DeckPresenterTool.highlighter;

    return Focus(
      focusNode: _focusNode,
      autofocus: true,
      onKeyEvent: _handleKey,
      child: Material(
        color: stageTokens.canvas,
        child: SafeArea(
          key: const ValueKey('deck-present-overlay'),
          child: LayoutBuilder(
            builder: (context, rootConstraints) {
              final isCompactWidth = rootConstraints.maxWidth < 640;
              final isVeryCompact = rootConstraints.maxWidth < 460;

              return Stack(
                children: [
                  Column(
                    children: [
                      // Top presentation header HUD — Expanded left prevents right-button displacement or overlap.
                      Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: isCompactWidth
                              ? AppSpacing.sm
                              : AppSpacing.md,
                          vertical: AppSpacing.xs + 2,
                        ),
                        decoration: BoxDecoration(
                          color: stageTokens.panel,
                          border: Border(
                            bottom: BorderSide(
                              color: stageTokens.panelBorder,
                              width: AppBorder.thin,
                            ),
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Row(
                                children: [
                                  Icon(
                                    shadcn.LucideIcons.monitor,
                                    size: AppIconSize.regular,
                                    color: stageTokens.accent,
                                  ),
                                  const SizedBox(width: AppSpacing.xs),
                                  Flexible(
                                    child: Text(
                                      slidePayload.name,
                                      overflow: TextOverflow.ellipsis,
                                      maxLines: 1,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleSmall
                                          ?.copyWith(
                                            color: stageTokens.text,
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                  ),
                                  if (!isCompactWidth) ...[
                                    const SizedBox(width: AppSpacing.sm),
                                    UiBadge(
                                      '${slide.width.round()} × ${slide.height.round()}',
                                    ),
                                  ],
                                  const SizedBox(width: AppSpacing.sm),
                                  _PresentationTimerChip(
                                    key: const ValueKey(
                                      'deck-present-timer-btn',
                                    ),
                                    formattedTime: _formatElapsed(
                                      _elapsedSeconds,
                                    ),
                                    running: _timerRunning,
                                    onTap: _toggleTimerRunning,
                                    onLongPress: _resetTimer,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            if (isBrowserFullscreenSupported) ...[
                              UiIconButton(
                                key: const ValueKey(
                                  'deck-present-fullscreen-btn',
                                ),
                                icon: _isFullscreen
                                    ? shadcn.LucideIcons.minimize2
                                    : shadcn.LucideIcons.maximize2,
                                tooltip: _isFullscreen
                                    ? 'Exit Fullscreen (F)'
                                    : 'Enter Fullscreen (F)',
                                selected: _isFullscreen,
                                onPressed: () => unawaited(_toggleFullscreen()),
                              ),
                              const SizedBox(width: AppSpacing.xxs),
                            ],
                            if (widget.onFocusOnCanvas != null) ...[
                              UiButton(
                                key: const ValueKey('deck-present-edit-btn'),
                                variant: UiButtonVariant.secondary,
                                size: UiButtonSize.sm,
                                prefix: const Icon(
                                  shadcn.LucideIcons.pencil,
                                  size: AppIconSize.compact,
                                ),
                                onPressed: () {
                                  widget.onFocusOnCanvas!(slide);
                                  widget.onClose();
                                },
                                child: Text(
                                  isVeryCompact ? 'Edit' : 'Edit Slide',
                                ),
                              ),
                              const SizedBox(width: AppSpacing.xs),
                            ],
                            UiIconButton(
                              key: const ValueKey('deck-present-close-btn'),
                              icon: shadcn.LucideIcons.x,
                              tooltip: 'Exit Present (Esc)',
                              onPressed: widget.onClose,
                            ),
                          ],
                        ),
                      ),
                      // Main live-canvas slide stage
                      Expanded(
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: isCompactWidth
                                ? AppSpacing.sm
                                : AppSpacing.xl,
                            vertical: AppSpacing.sm,
                          ),
                          child: _blackout
                              ? _BlackoutCurtain(
                                  slideIndex: _index,
                                  totalSlides: widget.slides.length,
                                  onResume: () =>
                                      setState(() => _blackout = false),
                                )
                              : LayoutBuilder(
                                  builder: (context, constraints) {
                                    final stageW = math.max(
                                      120.0,
                                      constraints.maxWidth,
                                    );
                                    final stageH = math.max(
                                      120.0,
                                      constraints.maxHeight,
                                    );
                                    final zoom = math
                                        .min(
                                          stageW / math.max(1.0, slide.width),
                                          stageH / math.max(1.0, slide.height),
                                        )
                                        .clamp(
                                          Viewport.minZoom,
                                          Viewport.maxZoom,
                                        );
                                    final slideDisplayW = slide.width * zoom;
                                    final slideDisplayH = slide.height * zoom;
                                    final slideDisplaySize = Size(
                                      slideDisplayW,
                                      slideDisplayH,
                                    );
                                    final vx = -slide.x * zoom;
                                    final vy = -slide.y * zoom;
                                    final clipRadius =
                                        (slidePayload.cornerRadius * zoom)
                                            .clamp(4.0, 16.0);

                                    final cursor = switch (_tool) {
                                      DeckPresenterTool.laser =>
                                        SystemMouseCursors.none,
                                      DeckPresenterTool.pen ||
                                      DeckPresenterTool.highlighter ||
                                      DeckPresenterTool.spotlight =>
                                        SystemMouseCursors.precise,
                                      DeckPresenterTool.navigate =>
                                        _index < widget.slides.length - 1
                                            ? SystemMouseCursors.click
                                            : SystemMouseCursors.basic,
                                    };

                                    final slideStageCard = Center(
                                      child: Container(
                                        width: slideDisplayW,
                                        height: slideDisplayH,
                                        decoration: BoxDecoration(
                                          borderRadius: BorderRadius.circular(
                                            clipRadius,
                                          ),
                                          boxShadow: AppShadows.popover(
                                            stageTokens,
                                            dark: true,
                                          ),
                                        ),
                                        child: ClipRRect(
                                          borderRadius: BorderRadius.circular(
                                            clipRadius,
                                          ),
                                          child: MouseRegion(
                                            cursor: cursor,
                                            onHover: (event) {
                                              if (_tool ==
                                                  DeckPresenterTool.laser) {
                                                _recordLaserPosition(
                                                  event.localPosition,
                                                  slideDisplaySize,
                                                );
                                              } else if (_tool ==
                                                  DeckPresenterTool.spotlight) {
                                                _updateSpotlightPosition(
                                                  event.localPosition,
                                                  slideDisplaySize,
                                                );
                                              }
                                            },
                                            onExit: (_) {
                                              if (_tool ==
                                                  DeckPresenterTool.laser) {
                                                _clearLaserHover();
                                              }
                                            },
                                            child: GestureDetector(
                                              behavior: HitTestBehavior.opaque,
                                              onTapDown: (details) {
                                                if (_tool ==
                                                    DeckPresenterTool.laser) {
                                                  _recordLaserPosition(
                                                    details.localPosition,
                                                    slideDisplaySize,
                                                  );
                                                } else if (_tool ==
                                                    DeckPresenterTool
                                                        .spotlight) {
                                                  _updateSpotlightPosition(
                                                    details.localPosition,
                                                    slideDisplaySize,
                                                  );
                                                }
                                              },
                                              onTap: () {
                                                if (_tool ==
                                                        DeckPresenterTool
                                                            .navigate &&
                                                    _index <
                                                        widget.slides.length -
                                                            1) {
                                                  _goTo(_index + 1);
                                                }
                                              },
                                              onPanStart: (details) {
                                                if (_tool ==
                                                    DeckPresenterTool.laser) {
                                                  _recordLaserPosition(
                                                    details.localPosition,
                                                    slideDisplaySize,
                                                  );
                                                } else if (_tool ==
                                                    DeckPresenterTool
                                                        .spotlight) {
                                                  _updateSpotlightPosition(
                                                    details.localPosition,
                                                    slideDisplaySize,
                                                  );
                                                } else if (isInkTool) {
                                                  _beginInkStroke(
                                                    details.localPosition,
                                                    slideDisplaySize,
                                                  );
                                                }
                                              },
                                              onPanUpdate: (details) {
                                                if (_tool ==
                                                    DeckPresenterTool.laser) {
                                                  _recordLaserPosition(
                                                    details.localPosition,
                                                    slideDisplaySize,
                                                  );
                                                } else if (_tool ==
                                                    DeckPresenterTool
                                                        .spotlight) {
                                                  _updateSpotlightPosition(
                                                    details.localPosition,
                                                    slideDisplaySize,
                                                  );
                                                } else if (isInkTool) {
                                                  _extendInkStroke(
                                                    details.localPosition,
                                                    slideDisplaySize,
                                                  );
                                                }
                                              },
                                              onPanEnd: (_) {
                                                if (isInkTool) {
                                                  _finishInkStroke(slide.id);
                                                }
                                              },
                                              onPanCancel: () {
                                                if (isInkTool) {
                                                  _finishInkStroke(slide.id);
                                                }
                                              },
                                              child: AnimatedSwitcher(
                                                duration: AppMotion.durationFor(
                                                  context,
                                                  AppMotion.snappy,
                                                ),
                                                switchInCurve:
                                                    AppMotion.smoothCurve,
                                                switchOutCurve:
                                                    AppMotion.easeInCurve,
                                                transitionBuilder:
                                                    (child, animation) {
                                                      final offsetTween =
                                                          Tween<Offset>(
                                                            begin: Offset(
                                                              0.025 *
                                                                  _navDirection,
                                                              0,
                                                            ),
                                                            end: Offset.zero,
                                                          );
                                                      return FadeTransition(
                                                        opacity: animation,
                                                        child: SlideTransition(
                                                          position: animation
                                                              .drive(
                                                                offsetTween,
                                                              ),
                                                          child: child,
                                                        ),
                                                      );
                                                    },
                                                child: SizedBox(
                                                  key: ValueKey(slide.id),
                                                  width: slideDisplayW,
                                                  height: slideDisplayH,
                                                  child: Stack(
                                                    fit: StackFit.expand,
                                                    children: [
                                                      CustomPaint(
                                                        size: slideDisplaySize,
                                                        painter: CanvasPainter(
                                                          nodes: slideNodes,
                                                          edges: widget.edges,
                                                          viewport: Viewport(
                                                            x: vx,
                                                            y: vy,
                                                            zoom: zoom,
                                                          ),
                                                          selectedNodeIds:
                                                              const <String>{},
                                                          renderTokens:
                                                              renderTokens,
                                                          designTokens: widget
                                                              .designTokens,
                                                          renderEdges: true,
                                                          renderNodes: true,
                                                          renderForeground:
                                                              false,
                                                          showQuickCreateHandles:
                                                              false,
                                                          showEditorGuides:
                                                              false,
                                                          imageCache:
                                                              widget.imageCache,
                                                        ),
                                                      ),
                                                      if (hasInkOnSlide)
                                                        CustomPaint(
                                                          key: const ValueKey(
                                                            'deck-present-ink-layer',
                                                          ),
                                                          size:
                                                              slideDisplaySize,
                                                          painter: DeckInkPainter(
                                                            strokes:
                                                                slideStrokes,
                                                            activeStroke:
                                                                _activeStroke,
                                                          ),
                                                        ),
                                                      if (_tool ==
                                                              DeckPresenterTool
                                                                  .spotlight &&
                                                          _spotlightPosition !=
                                                              null)
                                                        CustomPaint(
                                                          key: const ValueKey(
                                                            'deck-present-spotlight-layer',
                                                          ),
                                                          size:
                                                              slideDisplaySize,
                                                          painter: DeckSpotlightPainter(
                                                            normalizedCenter:
                                                                _spotlightPosition!,
                                                            accentColor:
                                                                stageTokens
                                                                    .accent,
                                                          ),
                                                        ),
                                                      if (_tool ==
                                                          DeckPresenterTool
                                                              .laser)
                                                        CustomPaint(
                                                          key: const ValueKey(
                                                            'deck-present-laser-layer',
                                                          ),
                                                          size:
                                                              slideDisplaySize,
                                                          painter: DeckLaserPainter(
                                                            samples:
                                                                _laserSamples,
                                                            currentNormalizedPosition:
                                                                _laserPosition,
                                                            color: _laserColor,
                                                            now: _laserNow,
                                                            trailLifetime:
                                                                _laserTrailLifetime,
                                                          ),
                                                        ),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    );

                                    return Stack(
                                      fit: StackFit.expand,
                                      children: [
                                        slideStageCard,
                                        if (!isCompactWidth &&
                                            widget.slides.length > 1 &&
                                            _index > 0)
                                          Positioned(
                                            left: AppSpacing.xs,
                                            top: 0,
                                            bottom: 0,
                                            child: Center(
                                              child: _StageEdgeNavButton(
                                                icon: shadcn
                                                    .LucideIcons
                                                    .chevronLeft,
                                                tooltip: 'Previous Slide (←)',
                                                onPressed: () =>
                                                    _goTo(_index - 1),
                                              ),
                                            ),
                                          ),
                                        if (!isCompactWidth &&
                                            widget.slides.length > 1 &&
                                            _index < widget.slides.length - 1)
                                          Positioned(
                                            right: AppSpacing.xs,
                                            top: 0,
                                            bottom: 0,
                                            child: Center(
                                              child: _StageEdgeNavButton(
                                                icon: shadcn
                                                    .LucideIcons
                                                    .chevronRight,
                                                tooltip: 'Next Slide (→)',
                                                onPressed: () =>
                                                    _goTo(_index + 1),
                                              ),
                                            ),
                                          ),
                                      ],
                                    );
                                  },
                                ),
                        ),
                      ),
                      if (_showSpeakerNotes && !_blackout)
                        _PresenterSpeakerNotesBar(
                          slideTitle: slidePayload.name,
                          notes: slidePayload.speakerNotes,
                          onClose: () =>
                              setState(() => _showSpeakerNotes = false),
                        ),
                      // Bottom floating presenter control dock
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
                            vertical: AppSpacing.xs,
                          ),
                          decoration: BoxDecoration(
                            color: stageTokens.panelElevated,
                            borderRadius: BorderRadius.circular(AppRadius.pill),
                            border: Border.all(
                              color: stageTokens.panelBorder,
                              width: AppBorder.thin,
                            ),
                            boxShadow: AppShadows.dock(stageTokens, dark: true),
                          ),
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                UiIconButton(
                                  key: const ValueKey('deck-present-prev-btn'),
                                  icon: shadcn.LucideIcons.chevronLeft,
                                  tooltip: 'Previous Slide (←)',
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
                                        color: stageTokens.text,
                                        fontWeight: FontWeight.w600,
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                ),
                                const SizedBox(width: AppSpacing.sm),
                                for (
                                  var i = 0;
                                  i < widget.slides.length;
                                  i++
                                ) ...[
                                  UiPressable(
                                    key: ValueKey('deck-present-dot-$i'),
                                    semanticsLabel: 'Go to slide ${i + 1}',
                                    onTap: () => _goTo(i),
                                    borderRadius: BorderRadius.circular(
                                      AppRadius.pill,
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: AppSpacing.xs,
                                      ),
                                      child: AnimatedContainer(
                                        duration: AppMotion.durationFor(
                                          context,
                                          AppMotion.short,
                                        ),
                                        width: i == _index ? 18 : 8,
                                        height: 8,
                                        decoration: BoxDecoration(
                                          color: i == _index
                                              ? stageTokens.accent
                                              : stageTokens.panelBorder,
                                          borderRadius: BorderRadius.circular(
                                            AppRadius.pill,
                                          ),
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
                                  icon: shadcn.LucideIcons.chevronRight,
                                  tooltip: 'Next Slide (→)',
                                  size: UiButtonSize.sm,
                                  onPressed: _index < widget.slides.length - 1
                                      ? () => _goTo(_index + 1)
                                      : null,
                                ),
                                _DockDivider(color: stageTokens.panelBorder),
                                // Presenter interactive tools
                                UiIconButton(
                                  key: const ValueKey(
                                    'deck-present-tool-navigate',
                                  ),
                                  icon: shadcn.LucideIcons.mousePointer2,
                                  tooltip: DeckPresenterTool.navigate.tooltip,
                                  size: UiButtonSize.sm,
                                  selected: _tool == DeckPresenterTool.navigate,
                                  onPressed: () =>
                                      _setTool(DeckPresenterTool.navigate),
                                ),
                                const SizedBox(width: 2),
                                UiIconButton(
                                  key: const ValueKey(
                                    'deck-present-tool-laser',
                                  ),
                                  icon: shadcn.LucideIcons.crosshair,
                                  tooltip: DeckPresenterTool.laser.tooltip,
                                  size: UiButtonSize.sm,
                                  selected: _tool == DeckPresenterTool.laser,
                                  onPressed: () =>
                                      _setTool(DeckPresenterTool.laser),
                                ),
                                const SizedBox(width: 2),
                                UiIconButton(
                                  key: const ValueKey('deck-present-tool-pen'),
                                  icon: shadcn.LucideIcons.pencil,
                                  tooltip: DeckPresenterTool.pen.tooltip,
                                  size: UiButtonSize.sm,
                                  selected: _tool == DeckPresenterTool.pen,
                                  onPressed: () =>
                                      _setTool(DeckPresenterTool.pen),
                                ),
                                const SizedBox(width: 2),
                                UiIconButton(
                                  key: const ValueKey(
                                    'deck-present-tool-highlighter',
                                  ),
                                  icon: shadcn.LucideIcons.highlighter,
                                  tooltip:
                                      DeckPresenterTool.highlighter.tooltip,
                                  size: UiButtonSize.sm,
                                  selected:
                                      _tool == DeckPresenterTool.highlighter,
                                  onPressed: () =>
                                      _setTool(DeckPresenterTool.highlighter),
                                ),
                                const SizedBox(width: 2),
                                UiIconButton(
                                  key: const ValueKey(
                                    'deck-present-tool-spotlight',
                                  ),
                                  icon: shadcn.LucideIcons.focus,
                                  tooltip: DeckPresenterTool.spotlight.tooltip,
                                  size: UiButtonSize.sm,
                                  selected:
                                      _tool == DeckPresenterTool.spotlight,
                                  onPressed: () =>
                                      _setTool(DeckPresenterTool.spotlight),
                                ),
                                if (_tool == DeckPresenterTool.laser) ...[
                                  _DockDivider(color: stageTokens.panelBorder),
                                  for (
                                    var i = 0;
                                    i < DeckPresenterColors.laserOptions.length;
                                    i++
                                  ) ...[
                                    _ColorSwatchChip(
                                      key: ValueKey(
                                        'deck-present-laser-color-$i',
                                      ),
                                      color: DeckPresenterColors
                                          .laserOptions[i]
                                          .color,
                                      label: DeckPresenterColors
                                          .laserOptions[i]
                                          .name,
                                      selected:
                                          _laserColor ==
                                          DeckPresenterColors
                                              .laserOptions[i]
                                              .color,
                                      onTap: () => setState(
                                        () => _laserColor = DeckPresenterColors
                                            .laserOptions[i]
                                            .color,
                                      ),
                                    ),
                                    if (i <
                                        DeckPresenterColors
                                                .laserOptions
                                                .length -
                                            1)
                                      const SizedBox(width: AppSpacing.xs),
                                  ],
                                ],
                                if (isInkTool) ...[
                                  _DockDivider(color: stageTokens.panelBorder),
                                  for (
                                    var i = 0;
                                    i < DeckPresenterColors.inkOptions.length;
                                    i++
                                  ) ...[
                                    _ColorSwatchChip(
                                      key: ValueKey(
                                        'deck-present-ink-color-$i',
                                      ),
                                      color: DeckPresenterColors
                                          .inkOptions[i]
                                          .color,
                                      label: DeckPresenterColors
                                          .inkOptions[i]
                                          .name,
                                      selected:
                                          _inkColor ==
                                          DeckPresenterColors
                                              .inkOptions[i]
                                              .color,
                                      onTap: () => setState(
                                        () => _inkColor = DeckPresenterColors
                                            .inkOptions[i]
                                            .color,
                                      ),
                                    ),
                                    const SizedBox(width: AppSpacing.xs),
                                  ],
                                  UiIconButton(
                                    key: const ValueKey(
                                      'deck-present-ink-undo-btn',
                                    ),
                                    icon: shadcn.LucideIcons.undo2,
                                    tooltip: 'Undo stroke (Z)',
                                    size: UiButtonSize.sm,
                                    onPressed: slideStrokes.isNotEmpty
                                        ? () => _undoInkStroke(slide.id)
                                        : null,
                                  ),
                                  const SizedBox(width: 2),
                                  UiIconButton(
                                    key: const ValueKey(
                                      'deck-present-ink-clear-btn',
                                    ),
                                    icon: shadcn.LucideIcons.trash2,
                                    tooltip: 'Clear slide ink (C)',
                                    size: UiButtonSize.sm,
                                    onPressed: hasInkOnSlide
                                        ? () => _clearSlideInk(slide.id)
                                        : null,
                                  ),
                                ],
                                _DockDivider(color: stageTokens.panelBorder),
                                UiIconButton(
                                  key: const ValueKey('deck-present-grid-btn'),
                                  icon: shadcn.LucideIcons.layoutGrid,
                                  tooltip: 'Slide Overview Grid (G)',
                                  size: UiButtonSize.sm,
                                  selected: _showSlideGrid,
                                  onPressed: () => setState(() {
                                    _showSlideGrid = !_showSlideGrid;
                                    if (_showSlideGrid) {
                                      _showShortcutsHelp = false;
                                    }
                                  }),
                                ),
                                const SizedBox(width: 2),
                                UiIconButton(
                                  key: const ValueKey(
                                    'deck-present-blackout-btn',
                                  ),
                                  icon: shadcn.LucideIcons.eyeOff,
                                  tooltip: _blackout
                                      ? 'Resume Slide (B)'
                                      : 'Pause / Blackout Screen (B)',
                                  size: UiButtonSize.sm,
                                  selected: _blackout,
                                  onPressed: () =>
                                      setState(() => _blackout = !_blackout),
                                ),
                                const SizedBox(width: 2),
                                UiIconButton(
                                  key: const ValueKey('deck-present-notes-btn'),
                                  icon: shadcn.LucideIcons.fileText,
                                  tooltip: 'Speaker Notes (N)',
                                  size: UiButtonSize.sm,
                                  selected: _showSpeakerNotes,
                                  onPressed: () => setState(
                                    () =>
                                        _showSpeakerNotes = !_showSpeakerNotes,
                                  ),
                                ),
                                const SizedBox(width: 2),
                                UiIconButton(
                                  key: const ValueKey('deck-present-help-btn'),
                                  icon: shadcn.LucideIcons.circleHelp,
                                  tooltip: 'Keyboard Shortcuts (?)',
                                  size: UiButtonSize.sm,
                                  selected: _showShortcutsHelp,
                                  onPressed: () => setState(() {
                                    _showShortcutsHelp = !_showShortcutsHelp;
                                    if (_showShortcutsHelp) {
                                      _showSlideGrid = false;
                                    }
                                  }),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (_showSlideGrid)
                    Positioned.fill(
                      child: _SlideOverviewGridModal(
                        slides: widget.slides,
                        currentIndex: _index,
                        allPageNodes: widget.allPageNodes,
                        edges: widget.edges,
                        renderTokens: renderTokens,
                        designTokens: widget.designTokens,
                        imageCache: widget.imageCache,
                        nodesForSlide: (s) =>
                            _nodesForSlide(s, nodeById, topLevelSlideIds),
                        onSelectSlide: _goTo,
                        onClose: () => setState(() => _showSlideGrid = false),
                      ),
                    ),
                  if (_showShortcutsHelp)
                    Positioned.fill(
                      child: _ShortcutsHelpModal(
                        onClose: () =>
                            setState(() => _showShortcutsHelp = false),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _PresenterSpeakerNotesBar extends StatelessWidget {
  final String slideTitle;
  final String notes;
  final VoidCallback onClose;

  const _PresenterSpeakerNotesBar({
    required this.slideTitle,
    required this.notes,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final trimmed = notes.trim();
    return Container(
      key: const ValueKey('deck-present-notes-panel'),
      width: double.infinity,
      constraints: const BoxConstraints(maxWidth: 760, maxHeight: 132),
      margin: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.xs,
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: tokens.panelElevated,
        borderRadius: BorderRadius.circular(AppRadius.panel),
        border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                shadcn.LucideIcons.fileText,
                size: AppIconSize.compact,
                color: tokens.accent,
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text(
                  'Speaker Notes · $slideTitle',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: tokens.text,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              UiIconButton(
                key: const ValueKey('deck-present-notes-close-btn'),
                icon: shadcn.LucideIcons.x,
                tooltip: 'Hide Speaker Notes (N)',
                size: UiButtonSize.xs,
                onPressed: onClose,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Flexible(
            child: SingleChildScrollView(
              child: Text(
                trimmed.isEmpty ? 'No speaker notes for this slide.' : trimmed,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: trimmed.isEmpty ? tokens.textMuted : tokens.text,
                  fontStyle: trimmed.isEmpty
                      ? FontStyle.italic
                      : FontStyle.normal,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DockDivider extends StatelessWidget {
  final Color color;

  const _DockDivider({required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: AppBorder.thin,
      height: 20,
      margin: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
      color: color,
    );
  }
}

class _PresentationTimerChip extends StatelessWidget {
  final String formattedTime;
  final bool running;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  const _PresentationTimerChip({
    super.key,
    required this.formattedTime,
    required this.running,
    required this.onTap,
    required this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Tooltip(
      message: running
          ? 'Presentation timer (tap to pause, long-press to reset)'
          : 'Timer paused (tap to resume, long-press to reset)',
      child: UiPressable(
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        semanticsLabel: 'Presentation timer $formattedTime',
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: AppSpacing.xs,
          ),
          decoration: BoxDecoration(
            color: tokens.panelElevated,
            borderRadius: BorderRadius.circular(AppRadius.pill),
            border: Border.all(
              color: running ? tokens.panelBorder : tokens.warning,
              width: AppBorder.thin,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                running ? shadcn.LucideIcons.pause : shadcn.LucideIcons.play,
                size: AppIconSize.small,
                color: running ? tokens.textMuted : tokens.warning,
              ),
              const SizedBox(width: AppSpacing.xs),
              Text(
                formattedTime,
                style: AppTypography.mono(
                  context,
                  fontSize: AppTypography.labelSize,
                  color: tokens.text,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ColorSwatchChip extends StatelessWidget {
  final Color color;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _ColorSwatchChip({
    super.key,
    required this.color,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Tooltip(
      message: label,
      child: UiPressable(
        onTap: onTap,
        semanticsLabel: label,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        child: Container(
          width: 24,
          height: 24,
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: selected ? tokens.text : tokens.panelBorder,
              width: selected ? AppBorder.focus : AppBorder.thin,
            ),
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
        ),
      ),
    );
  }
}

class _StageEdgeNavButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  const _StageEdgeNavButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: tokens.panelElevated.withValues(alpha: 0.88),
        shape: BoxShape.circle,
        border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
        boxShadow: AppShadows.dock(tokens, dark: true),
      ),
      child: UiIconButton(
        icon: icon,
        tooltip: tooltip,
        size: UiButtonSize.md,
        onPressed: onPressed,
      ),
    );
  }
}

class _BlackoutCurtain extends StatelessWidget {
  final int slideIndex;
  final int totalSlides;
  final VoidCallback onResume;

  const _BlackoutCurtain({
    required this.slideIndex,
    required this.totalSlides,
    required this.onResume,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Center(
      key: const ValueKey('deck-present-blackout-curtain'),
      child: UiSurface(
        color: tokens.panelElevated,
        borderColor: tokens.panelBorder,
        borderRadius: BorderRadius.circular(AppRadius.dialog),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.xl * 1.5,
          vertical: AppSpacing.xl,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              shadcn.LucideIcons.eyeOff,
              size: AppIconSize.display,
              color: tokens.textMuted,
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              'Presentation paused',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: tokens.text,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Slide ${slideIndex + 1} of $totalSlides hidden · Press B to resume',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: tokens.textMuted),
            ),
            const SizedBox(height: AppSpacing.lg),
            UiButton(
              key: const ValueKey('deck-present-blackout-resume-btn'),
              onPressed: onResume,
              prefix: const Icon(
                shadcn.LucideIcons.play,
                size: AppIconSize.compact,
              ),
              child: const Text('Resume Slide'),
            ),
          ],
        ),
      ),
    );
  }
}

class _SlideOverviewGridModal extends StatelessWidget {
  final List<CanvasNode> slides;
  final int currentIndex;
  final List<CanvasNode> allPageNodes;
  final List<CanvasEdge> edges;
  final CanvasRenderTokens renderTokens;
  final DesignTokenSet? designTokens;
  final CanvasImageCache? imageCache;
  final List<CanvasNode> Function(CanvasNode slide) nodesForSlide;
  final ValueChanged<int> onSelectSlide;
  final VoidCallback onClose;

  const _SlideOverviewGridModal({
    required this.slides,
    required this.currentIndex,
    required this.allPageNodes,
    required this.edges,
    required this.renderTokens,
    required this.designTokens,
    required this.imageCache,
    required this.nodesForSlide,
    required this.onSelectSlide,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return ColoredBox(
      key: const ValueKey('deck-present-grid-modal'),
      color: tokens.canvas.withValues(alpha: 0.94),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.xl,
              vertical: AppSpacing.md,
            ),
            child: Row(
              children: [
                Icon(
                  shadcn.LucideIcons.layoutGrid,
                  size: AppIconSize.regular,
                  color: tokens.accent,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    'All Slides (${slides.length})',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: stageTextColor(tokens),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                UiButton(
                  key: const ValueKey('deck-present-grid-close-btn'),
                  variant: UiButtonVariant.secondary,
                  size: UiButtonSize.sm,
                  onPressed: onClose,
                  child: const Text('Close Grid'),
                ),
              ],
            ),
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final columns = math.max(
                  1,
                  (constraints.maxWidth / 280).floor().clamp(1, 4),
                );
                return GridView.builder(
                  padding: const EdgeInsets.all(AppSpacing.xl),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: columns,
                    crossAxisSpacing: AppSpacing.lg,
                    mainAxisSpacing: AppSpacing.lg,
                    childAspectRatio: 16 / 11,
                  ),
                  itemCount: slides.length,
                  itemBuilder: (context, i) {
                    final slide = slides[i];
                    final payload = slide.payload as FramePayload;
                    final isCurrent = i == currentIndex;
                    return UiPressable(
                      key: ValueKey('deck-present-grid-item-$i'),
                      semanticsLabel: 'Slide ${i + 1}: ${payload.name}',
                      onTap: () => onSelectSlide(i),
                      borderRadius: BorderRadius.circular(AppRadius.panel),
                      child: Container(
                        decoration: BoxDecoration(
                          color: tokens.panelElevated,
                          borderRadius: BorderRadius.circular(AppRadius.panel),
                          border: Border.all(
                            color: isCurrent
                                ? tokens.accent
                                : tokens.panelBorder,
                            width: isCurrent ? AppBorder.focus : AppBorder.thin,
                          ),
                        ),
                        padding: const EdgeInsets.all(AppSpacing.sm),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              child: LayoutBuilder(
                                builder: (context, thumbConstraints) {
                                  final tw = math.max(
                                    40.0,
                                    thumbConstraints.maxWidth,
                                  );
                                  final th = math.max(
                                    30.0,
                                    thumbConstraints.maxHeight,
                                  );
                                  final z = math
                                      .min(
                                        tw / math.max(1.0, slide.width),
                                        th / math.max(1.0, slide.height),
                                      )
                                      .clamp(
                                        Viewport.minZoom,
                                        Viewport.maxZoom,
                                      );
                                  final previewW = slide.width * z;
                                  final previewH = slide.height * z;
                                  return Center(
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(
                                        AppRadius.control,
                                      ),
                                      child: SizedBox(
                                        width: previewW,
                                        height: previewH,
                                        child: CustomPaint(
                                          size: Size(previewW, previewH),
                                          painter: CanvasPainter(
                                            nodes: nodesForSlide(slide),
                                            edges: edges,
                                            viewport: Viewport(
                                              x: -slide.x * z,
                                              y: -slide.y * z,
                                              zoom: z,
                                            ),
                                            selectedNodeIds: const <String>{},
                                            renderTokens: renderTokens,
                                            designTokens: designTokens,
                                            renderEdges: true,
                                            renderNodes: true,
                                            renderForeground: false,
                                            showQuickCreateHandles: false,
                                            showEditorGuides: false,
                                            imageCache: imageCache,
                                          ),
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            Row(
                              children: [
                                UiBadge(
                                  '${i + 1}',
                                  variant: isCurrent
                                      ? UiBadgeVariant.primary
                                      : UiBadgeVariant.outline,
                                ),
                                const SizedBox(width: AppSpacing.xs),
                                Expanded(
                                  child: Text(
                                    payload.name,
                                    overflow: TextOverflow.ellipsis,
                                    maxLines: 1,
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelMedium
                                        ?.copyWith(
                                          color: tokens.text,
                                          fontWeight: isCurrent
                                              ? FontWeight.w600
                                              : FontWeight.w500,
                                        ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Color stageTextColor(AppTokens tokens) => tokens.text;
}

class _ShortcutsHelpModal extends StatelessWidget {
  final VoidCallback onClose;

  const _ShortcutsHelpModal({required this.onClose});

  static const List<({String keys, String action})> _items = [
    (keys: '← / → / Space', action: 'Previous or next slide'),
    (keys: 'Home / End', action: 'Jump to first or last slide'),
    (keys: 'V / 1', action: 'Pointer navigation mode'),
    (keys: 'L / 2', action: 'Laser pointer with fading trail'),
    (keys: 'P / 3', action: 'Pen annotation mode'),
    (keys: 'H / 4', action: 'Highlighter annotation mode'),
    (keys: 'S / 5', action: 'Spotlight focus mode'),
    (keys: 'Z / C', action: 'Undo stroke or clear slide ink'),
    (keys: 'G', action: 'Toggle slide overview grid'),
    (keys: 'N', action: 'Toggle speaker notes panel'),
    (keys: 'B', action: 'Pause / blackout presentation screen'),
    (keys: 'T', action: 'Pause or resume elapsed timer'),
    (keys: 'F', action: 'Toggle browser fullscreen'),
    (keys: 'Esc', action: 'Close modal or exit presentation'),
  ];

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return GestureDetector(
      key: const ValueKey('deck-present-help-modal'),
      behavior: HitTestBehavior.opaque,
      onTap: onClose,
      child: ColoredBox(
        color: Colors.black.withValues(alpha: 0.62),
        child: Center(
          child: GestureDetector(
            onTap: () {},
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: UiSurface(
                  color: tokens.panelElevated,
                  borderColor: tokens.panelBorder,
                  borderRadius: BorderRadius.circular(AppRadius.dialog),
                  padding: const EdgeInsets.all(AppSpacing.xl),
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Presentation Shortcuts',
                                style: Theme.of(context).textTheme.titleMedium
                                    ?.copyWith(
                                      color: tokens.text,
                                      fontWeight: FontWeight.w600,
                                    ),
                              ),
                            ),
                            UiIconButton(
                              key: const ValueKey(
                                'deck-present-help-close-btn',
                              ),
                              icon: shadcn.LucideIcons.x,
                              tooltip: 'Close Shortcuts (Esc)',
                              onPressed: onClose,
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.md),
                        for (final item in _items)
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: AppSpacing.xs,
                            ),
                            child: Row(
                              children: [
                                SizedBox(
                                  width: 132,
                                  child: Text(
                                    item.keys,
                                    style: AppTypography.mono(
                                      context,
                                      fontSize: AppTypography.labelSize,
                                      color: tokens.accent,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: AppSpacing.sm),
                                Expanded(
                                  child: Text(
                                    item.action,
                                    style: Theme.of(context).textTheme.bodySmall
                                        ?.copyWith(color: tokens.text),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
