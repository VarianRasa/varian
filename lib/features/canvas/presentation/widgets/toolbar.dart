import 'dart:async';
import 'dart:math' as math;
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/app/responsive.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/domain/models/drawing_payload.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_tool_artwork.dart';
import 'package:varian/features/canvas/presentation/widgets/color_picker_dialog.dart';
import 'package:varian/features/canvas/presentation/widgets/tool_launcher_popover.dart';
import 'package:varian/features/canvas/state/tool_provider.dart';

class ToolItem {
  final CanvasTool tool;
  final IconData icon;
  final String label;
  final String? sectionTitle;

  const ToolItem(this.tool, this.icon, this.label, {this.sectionTitle});
}

class ToolCategory {
  final String id;
  final String title;
  final IconData defaultIcon;
  final List<ToolItem> items;

  const ToolCategory({
    required this.id,
    required this.title,
    required this.defaultIcon,
    required this.items,
  });
}

class ToolMode {
  final String id;
  final String title;
  final IconData icon;
  final List<String> categoryIds;
  final List<CanvasTool>? includedTools;
  final List<CanvasTool> excludedTools;

  const ToolMode({
    required this.id,
    required this.title,
    required this.icon,
    required this.categoryIds,
    this.includedTools,
    this.excludedTools = const [],
  });
}

class _DockToolGroup {
  final String modeId;
  final String categoryId;
  final String title;
  final IconData icon;
  final CanvasTool defaultTool;
  final List<CanvasTool> tools;

  const _DockToolGroup({
    required this.modeId,
    required this.categoryId,
    required this.title,
    required this.icon,
    required this.defaultTool,
    required this.tools,
  });
}

class _ToolbarToolArtwork extends StatefulWidget {
  final CanvasTool tool;
  final bool isSelected;

  const _ToolbarToolArtwork({required this.tool, required this.isSelected});

  @override
  State<_ToolbarToolArtwork> createState() => _ToolbarToolArtworkState();
}

class _ToolbarToolArtworkState extends State<_ToolbarToolArtwork> {
  bool _isHovered = false;
  bool? _pendingHover;
  int _hoverUpdateRevision = 0;

  void _setHovered(bool isHovered) {
    if (!mounted || (_isHovered == isHovered && _pendingHover == null)) return;

    _pendingHover = isHovered;
    final revision = ++_hoverUpdateRevision;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || revision != _hoverUpdateRevision) return;

      final nextHovered = _pendingHover;
      _pendingHover = null;
      if (nextHovered == null || _isHovered == nextHovered) return;
      setState(() => _isHovered = nextHovered);
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  void deactivate() {
    _pendingHover = null;
    _hoverUpdateRevision++;
    super.deactivate();
  }

  @override
  Widget build(BuildContext context) {
    final duration = AppMotion.durationFor(context, AppMotion.hover);
    final tokens = context.appTokens;
    final shadowColor = Theme.of(context).shadowColor;
    const artworkSize = AppIconSize.large;
    final iconColor = widget.isSelected
        ? tokens.accentForeground
        : _isHovered
        ? tokens.text
        : tokens.textMuted;
    // Selected tool sits at the highest position; hovered tool lifts above resting.
    final lift = widget.isSelected
        ? (_isHovered ? -0.42 : -0.36)
        : _isHovered
        ? -0.20
        : 0.0;
    final scale = widget.isSelected
        ? (_isHovered ? 1.18 : 1.14)
        : _isHovered
        ? 1.08
        : 1.0;

    return MouseRegion(
      onEnter: (_) => _setHovered(true),
      onExit: (_) => _setHovered(false),
      child: SizedBox.expand(
        child: Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            Positioned(
              bottom: AppSpacing.xxs,
              child: AnimatedContainer(
                duration: duration,
                curve: Curves.easeOutCubic,
                width: widget.isSelected
                    ? 24
                    : _isHovered
                    ? 18
                    : 8,
                height: widget.isSelected
                    ? 4
                    : _isHovered
                    ? 3
                    : 2,
                decoration: BoxDecoration(
                  color: shadowColor.withValues(
                    alpha: widget.isSelected
                        ? 0.24
                        : _isHovered
                        ? 0.16
                        : 0,
                  ),
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                  boxShadow: [
                    BoxShadow(
                      color: shadowColor.withValues(
                        alpha: widget.isSelected
                            ? 0.22
                            : _isHovered
                            ? 0.14
                            : 0,
                      ),
                      blurRadius: widget.isSelected
                          ? 7.0
                          : _isHovered
                          ? 5.0
                          : 1.0,
                      offset: Offset(
                        0,
                        widget.isSelected
                            ? 2
                            : _isHovered
                            ? 1.5
                            : 0,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            AnimatedSlide(
              offset: Offset(0, lift),
              duration: duration,
              curve: AppMotion.snappyCurve,
              child: AnimatedScale(
                scale: scale,
                duration: duration,
                curve: AppMotion.snappyCurve,
                child: CanvasToolArtwork(
                  tool: widget.tool,
                  size: artworkSize,
                  iconColor: iconColor,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BrushWidthField extends StatefulWidget {
  final double value;
  final ValueChanged<double> onChanged;

  const _BrushWidthField({required this.value, required this.onChanged});

  @override
  State<_BrushWidthField> createState() => _BrushWidthFieldState();
}

class _BrushWidthFieldState extends State<_BrushWidthField> {
  late final TextEditingController _controller;
  late final FocusNode _focusNode;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: _format(widget.value));
    _focusNode = FocusNode()..addListener(_handleFocusChange);
  }

  @override
  void didUpdateWidget(covariant _BrushWidthField oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncController();
  }

  @override
  void dispose() {
    _focusNode
      ..removeListener(_handleFocusChange)
      ..dispose();
    _controller.dispose();
    super.dispose();
  }

  static String _format(double value) {
    final rounded = (value * 10).round() / 10;
    return rounded % 1 == 0
        ? rounded.toInt().toString()
        : rounded.toStringAsFixed(1);
  }

  void _syncController({bool force = false}) {
    if (_focusNode.hasFocus && !force) return;
    final text = _format(widget.value);
    if (_controller.text == text) return;
    _controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  void _handleFocusChange() {
    if (mounted) setState(() {});
    if (!_focusNode.hasFocus) _commit();
  }

  void _commit() {
    final parsed = double.tryParse(_controller.text.trim());
    if (parsed == null || !parsed.isFinite) {
      _syncController(force: true);
      return;
    }
    final next = parsed.clamp(minBrushWidth, maxBrushWidth).toDouble();
    widget.onChanged(next);
    final text = _format(next);
    if (_controller.text == text) return;
    _controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return SizedBox(
      width: 64,
      height: AppControlSize.minimumHitTarget + 2,
      child: Center(
        child: Semantics(
          textField: true,
          label: 'Custom brush width',
          hint: 'Enter a width from $minBrushWidth to $maxBrushWidth',
          child: Container(
            height: AppControlSize.minimumHitTarget + 2,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: tokens.panel,
              borderRadius: BorderRadius.circular(tokens.controlRadius),
              border: Border.all(
                color: _focusNode.hasFocus ? tokens.accent : tokens.panelBorder,
                width: AppBorder.thin,
              ),
            ),
            child: SizedBox(
              width: double.infinity,
              height: AppControlSize.minimumHitTarget + 2,
              child: TextField(
                key: const ValueKey('custom-brush-width'),
                controller: _controller,
                focusNode: _focusNode,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                textInputAction: TextInputAction.done,
                textAlign: TextAlign.center,
                textAlignVertical: TextAlignVertical.center,
                cursorColor: tokens.accent,
                maxLines: 1,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: tokens.text,
                  fontWeight: FontWeight.w600,
                  height: 1.0,
                ),
                decoration: const InputDecoration(
                  border: InputBorder.none,
                  isCollapsed: true,
                  contentPadding: EdgeInsets.symmetric(vertical: AppSpacing.sm),
                ),
                onSubmitted: (_) => _commit(),
                onEditingComplete: _commit,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Returns true when [tool] creates a placeable canvas object and can be
/// dragged directly from the toolbar onto the canvas.
bool isDraggableCanvasTool(CanvasTool tool) {
  switch (tool) {
    case CanvasTool.select:
    case CanvasTool.hand:
    case CanvasTool.brush:
    case CanvasTool.eraser:
    case CanvasTool.highlight:
    case CanvasTool.laser:
    case CanvasTool.zoom:
    case CanvasTool.connector:
    case CanvasTool.annotate:
      return false;
    default:
      return true;
  }
}

class CanvasToolbar extends ConsumerStatefulWidget {
  final bool aiActive;
  final bool showCollaborationTools;
  final bool coveredByCompactPanel;
  final double panelTopInset;
  final VoidCallback? onModel3dPressed;
  final VoidCallback? onBulkStickyPressed;
  final ValueChanged<PaperPresetSpec>? onDrawingPaperPresetChanged;

  const CanvasToolbar({
    super.key,
    this.aiActive = false,
    this.showCollaborationTools = true,
    this.coveredByCompactPanel = false,
    this.panelTopInset = AppSpacing.md,
    this.onModel3dPressed,
    this.onBulkStickyPressed,
    this.onDrawingPaperPresetChanged,
  });

  @override
  ConsumerState<CanvasToolbar> createState() => _CanvasToolbarState();
}

class _CanvasToolbarState extends ConsumerState<CanvasToolbar> {
  static const _selectedModePreferenceKey = 'canvas_toolbar_mode_v1';

  String? _expandedCategoryId;
  bool _brushPickerOpen = false;
  PaperPresetSpec _selectedPaperPreset = PaperPresetSpec.presets.first;
  final LayerLink _dockLink = LayerLink();
  final LayerLink _brushToolLink = LayerLink();
  String _selectedModeId = 'design';
  final Map<String, CanvasTool> _lastGroupTools = {};
  int _modeTransitionDirection = 1;
  int _modeSelectionRevision = 0;
  Future<void> _modePersistenceQueue = Future<void>.value();
  final Map<String, LayerLink> _categoryLinks = {};
  final ScrollController _toolsScrollController = ScrollController();
  bool _canScrollToolsLeft = false;
  bool _canScrollToolsRight = false;

  @override
  void initState() {
    super.initState();
    _toolsScrollController.addListener(_syncToolsScrollState);
    unawaited(_restoreSelectedMode());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _syncToolsScrollState();
    });
  }

  @override
  void dispose() {
    _toolsScrollController.removeListener(_syncToolsScrollState);
    _toolsScrollController.dispose();
    super.dispose();
  }

  void _syncToolsScrollState() {
    if (!mounted) return;
    if (!_toolsScrollController.hasClients) {
      if (_canScrollToolsLeft || _canScrollToolsRight) {
        setState(() {
          _canScrollToolsLeft = false;
          _canScrollToolsRight = false;
        });
      }
      return;
    }
    final position = _toolsScrollController.position;
    final canLeft = position.pixels > position.minScrollExtent + 0.5;
    final canRight = position.pixels < position.maxScrollExtent - 0.5;
    if (canLeft != _canScrollToolsLeft || canRight != _canScrollToolsRight) {
      setState(() {
        _canScrollToolsLeft = canLeft;
        _canScrollToolsRight = canRight;
      });
    }
  }

  void _scrollToolsBy(double delta) {
    if (!_toolsScrollController.hasClients) return;
    final position = _toolsScrollController.position;
    final target = (position.pixels + delta).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    unawaited(
      _toolsScrollController.animateTo(
        target,
        duration: AppMotion.durationFor(context, AppMotion.smooth),
        curve: Curves.easeOutCubic,
      ),
    );
  }

  void _resetToolsScroll() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_toolsScrollController.hasClients) return;
      _toolsScrollController.jumpTo(
        _toolsScrollController.position.minScrollExtent,
      );
      _syncToolsScrollState();
    });
  }

  @override
  void didUpdateWidget(covariant CanvasToolbar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.coveredByCompactPanel &&
        !oldWidget.coveredByCompactPanel &&
        _expandedCategoryId != null) {
      _expandedCategoryId = null;
    }
  }

  Future<void> _restoreSelectedMode() async {
    final selectionRevision = _modeSelectionRevision;
    try {
      final preferences = await SharedPreferences.getInstance();
      final savedModeId = preferences.getString(_selectedModePreferenceKey);
      if (!mounted ||
          selectionRevision != _modeSelectionRevision ||
          savedModeId == null ||
          !_modes.any((mode) => mode.id == savedModeId) ||
          savedModeId == _selectedModeId) {
        return;
      }
      _updateModeTransitionDirection(savedModeId);
      setState(() => _selectedModeId = savedModeId);
      _resetToolsScroll();
    } catch (error) {
      debugPrint('[CanvasToolbar] Could not restore selected mode: $error');
    }
  }

  void _setSelectedMode(String modeId) {
    if (_selectedModeId == modeId) return;
    _updateModeTransitionDirection(modeId);
    _selectedModeId = modeId;
    _modeSelectionRevision++;
    _modePersistenceQueue = _modePersistenceQueue
        .then<void>((_) async {
          final preferences = await SharedPreferences.getInstance();
          if (_selectedModeId == modeId) {
            await preferences.setString(_selectedModePreferenceKey, modeId);
          }
        })
        .catchError((Object error) {
          debugPrint('[CanvasToolbar] Could not save selected mode: $error');
        });
  }

  void _updateModeTransitionDirection(String modeId) {
    final currentIndex = _modes.indexWhere(
      (mode) => mode.id == _selectedModeId,
    );
    final nextIndex = _modes.indexWhere((mode) => mode.id == modeId);
    if (currentIndex >= 0 && nextIndex >= 0 && currentIndex != nextIndex) {
      _modeTransitionDirection = nextIndex > currentIndex ? 1 : -1;
    }
  }

  void _selectMode(ToolMode mode) {
    final modeChanged = mode.id != _selectedModeId;
    final activeTool = ref.read(activeToolProvider);
    final modeItems = _itemsForMode(
      mode,
      showCollaborationTools: widget.showCollaborationTools,
    );
    setState(() {
      _setSelectedMode(mode.id);
      _expandedCategoryId = null;
    });
    if (modeChanged) _resetToolsScroll();
    if (!modeItems.any((item) => item.tool == activeTool)) {
      ref.read(activeToolProvider.notifier).setTool(CanvasTool.select);
    }
  }

  LayerLink _categoryLink(String categoryId) =>
      _categoryLinks.putIfAbsent(categoryId, LayerLink.new);

  Future<void> _openToolLauncher(
    BuildContext context, {
    required Set<String> visibleCategoryIds,
  }) {
    setState(() => _expandedCategoryId = null);
    return showUiDialog<void>(
      context: context,
      builder: (dialogContext) => CanvasToolLauncherPopover(
        showCollaborationTools: widget.showCollaborationTools,
        onClose: () => Navigator.of(dialogContext).pop(),
        onToolSelected: (tool) {
          final mode = _modeForTool(tool);
          if (mode != null && mode.id != _selectedModeId) {
            setState(() {
              _setSelectedMode(mode.id);
            });
            _resetToolsScroll();
          }
          ref.read(activeToolProvider.notifier).setTool(tool);
          if (tool == CanvasTool.model3d) {
            widget.onModel3dPressed?.call();
          }
        },
      ),
    );
  }

  static const List<ToolCategory> _categories = [
    ToolCategory(
      id: 'pointer',
      title: 'Navigation',
      defaultIcon: LucideIcons.mousePointer,
      items: [
        ToolItem(CanvasTool.select, LucideIcons.mousePointer, 'Select (V)'),
        ToolItem(CanvasTool.hand, LucideIcons.hand, 'Hand / Pan (H)'),
      ],
    ),
    ToolCategory(
      id: 'shapes',
      title: 'Shapes & Links',
      defaultIcon: LucideIcons.square,
      items: [
        ToolItem(CanvasTool.frame, LucideIcons.focus, 'Frame Container (F)'),
        ToolItem(CanvasTool.rectangle, LucideIcons.square, 'Shape (R)'),
        ToolItem(CanvasTool.line, LucideIcons.minus, 'Line (L)'),
        ToolItem(CanvasTool.arrow, LucideIcons.arrowRight, 'Arrow (A)'),
        ToolItem(
          CanvasTool.connector,
          LucideIcons.hexagon,
          'Smart Connector (C)',
        ),
      ],
    ),
    ToolCategory(
      id: 'diagrams',
      title: 'Diagrams',
      defaultIcon: LucideIcons.gitBranch,
      items: [
        ToolItem(CanvasTool.mindMap, LucideIcons.gitBranch, 'Mind map'),
        ToolItem(CanvasTool.mermaid, LucideIcons.gitBranch, 'Mermaid source'),
        ToolItem(CanvasTool.aiFlowNode, LucideIcons.sparkles, 'AI Flow'),
        ToolItem(CanvasTool.mathNode, LucideIcons.sigma, 'Math'),
      ],
    ),
    ToolCategory(
      id: 'charts',
      title: 'Charts',
      defaultIcon: LucideIcons.chartBar,
      items: [ToolItem(CanvasTool.chart, LucideIcons.chartBar, 'Chart')],
    ),
    ToolCategory(
      id: 'creative',
      title: 'Draw & Vector',
      defaultIcon: LucideIcons.penLine,
      items: [
        ToolItem(
          CanvasTool.drawingPaper,
          LucideIcons.files,
          'Drawing Paper Studio',
        ),
        ToolItem(CanvasTool.brush, LucideIcons.penLine, 'Brush / Freehand (B)'),
        ToolItem(
          CanvasTool.highlight,
          LucideIcons.penTool,
          'Highlighter (Shift+D)',
        ),
        ToolItem(CanvasTool.eraser, LucideIcons.eraser, 'Eraser (E)'),
        ToolItem(CanvasTool.pen, LucideIcons.pipette, 'Vector Pen Tool (P)'),
        ToolItem(CanvasTool.sketchCard, LucideIcons.penTool, 'Sketch Card'),
        ToolItem(CanvasTool.annotate, LucideIcons.pin, 'Annotate Image'),
      ],
    ),
    ToolCategory(
      id: 'text',
      title: 'Text & Notes',
      defaultIcon: LucideIcons.type,
      items: [
        ToolItem(CanvasTool.text, LucideIcons.type, 'Text (T)'),
        ToolItem(
          CanvasTool.stickyNote,
          LucideIcons.fileText,
          'Sticky Note (N)',
        ),
        ToolItem(CanvasTool.stickyStack, LucideIcons.fileText, 'Sticky Stack'),
        ToolItem(CanvasTool.document, LucideIcons.fileText, 'Document'),
        ToolItem(
          CanvasTool.colorSwatch,
          LucideIcons.paintbrush,
          'Color Swatch',
        ),
        ToolItem(CanvasTool.codeBlock, LucideIcons.code, 'Code Block'),
        ToolItem(CanvasTool.flipCard, LucideIcons.arrowLeftRight, 'Flip Card'),
      ],
    ),
    ToolCategory(
      id: 'org',
      title: 'Structure',
      defaultIcon: LucideIcons.table,
      items: [
        ToolItem(
          CanvasTool.todoList,
          LucideIcons.squareCheck,
          'To-do List (X)',
        ),
        ToolItem(CanvasTool.tableGrid, LucideIcons.table, 'Table Matrix (G)'),
        ToolItem(
          CanvasTool.columnContainer,
          LucideIcons.columns3,
          'Column Card (U)',
        ),
        ToolItem(
          CanvasTool.nestedBoard,
          LucideIcons.layoutGrid,
          'Nested Board',
        ),
        ToolItem(CanvasTool.component, LucideIcons.box, 'Component (K)'),
        ToolItem(CanvasTool.actionButton, LucideIcons.pointer, 'Action Button'),
        ToolItem(CanvasTool.matrix2x2, LucideIcons.layoutGrid, '2×2 Matrix'),
        ToolItem(CanvasTool.timeline, LucideIcons.chartBar, 'Timeline'),
      ],
    ),
    ToolCategory(
      id: 'media',
      title: 'Media & Cards',
      defaultIcon: LucideIcons.images,
      items: [
        ToolItem(CanvasTool.fileCard, LucideIcons.images, 'Media & Link (I)'),
        ToolItem(CanvasTool.mapCard, LucideIcons.map, 'Map Location'),
      ],
    ),
    ToolCategory(
      id: 'collab',
      title: 'Feedback',
      defaultIcon: LucideIcons.messageCircle,
      items: [
        ToolItem(CanvasTool.comment, LucideIcons.messageCircle, 'Comment (M)'),
        ToolItem(CanvasTool.poll, LucideIcons.chartColumn, 'Poll'),
        ToolItem(
          CanvasTool.alignmentScale,
          LucideIcons.slidersHorizontal,
          'Alignment Scale',
        ),
        ToolItem(CanvasTool.spinnerWheel, LucideIcons.box, 'Spinner Wheel'),
        ToolItem(
          CanvasTool.laser,
          LucideIcons.wandSparkles,
          'Laser Pointer (Shift+K)',
        ),
      ],
    ),
  ];

  static const List<ToolMode> _modes = [
    ToolMode(
      id: 'design',
      title: 'Design',
      icon: LucideIcons.layoutGrid,
      categoryIds: ['shapes', 'text'],
      excludedTools: [
        CanvasTool.stickyNote,
        CanvasTool.stickyStack,
        CanvasTool.document,
        CanvasTool.codeBlock,
        CanvasTool.flipCard,
      ],
    ),
    ToolMode(
      id: 'draw',
      title: 'Draw',
      icon: LucideIcons.penLine,
      categoryIds: ['creative'],
    ),
    ToolMode(
      id: 'diagram_plan',
      title: 'Diagram & Plan',
      icon: LucideIcons.gitBranch,
      categoryIds: ['shapes', 'diagrams', 'charts', 'org'],
      excludedTools: [
        CanvasTool.frame,
        CanvasTool.component,
        CanvasTool.actionButton,
      ],
    ),
    ToolMode(
      id: 'workshop_collab',
      title: 'Workshop/Collab',
      icon: LucideIcons.messageCircle,
      categoryIds: ['collab', 'text'],
      includedTools: [
        CanvasTool.stickyNote,
        CanvasTool.stickyStack,
        CanvasTool.flipCard,
        CanvasTool.comment,
        CanvasTool.poll,
        CanvasTool.alignmentScale,
        CanvasTool.spinnerWheel,
        CanvasTool.laser,
      ],
    ),
    ToolMode(
      id: 'dev_media',
      title: 'Dev & Media',
      icon: LucideIcons.images,
      categoryIds: ['media', 'text', 'org'],
      includedTools: [
        CanvasTool.document,
        CanvasTool.codeBlock,
        CanvasTool.component,
        CanvasTool.actionButton,
        CanvasTool.fileCard,
        CanvasTool.mapCard,
      ],
    ),
  ];

  List<ToolItem> _itemsForMode(
    ToolMode mode, {
    required bool showCollaborationTools,
  }) {
    final categoryIds = mode.categoryIds.toSet();
    return _categories
        .where(
          (category) =>
              categoryIds.contains(category.id) &&
              (showCollaborationTools || category.id != 'collab'),
        )
        .expand((category) => category.items)
        .where((item) {
          final includedTools = mode.includedTools;
          if (includedTools != null) return includedTools.contains(item.tool);
          return !mode.excludedTools.contains(item.tool);
        })
        .toList(growable: false);
  }

  static const Set<CanvasTool> _legacyConsolidatedMediaTools = {
    CanvasTool.image,
    CanvasTool.videoCard,
    CanvasTool.audioCard,
    CanvasTool.model3d,
    CanvasTool.linkCard,
    CanvasTool.embed,
  };

  static const Set<CanvasTool> _legacyShapeTools = {
    CanvasTool.ellipse,
    CanvasTool.diamond,
    CanvasTool.cylinder,
    CanvasTool.parallelogram,
    CanvasTool.diagramShape,
  };

  ToolMode? _modeForTool(CanvasTool tool) {
    final effectiveTool = _legacyConsolidatedMediaTools.contains(tool)
        ? CanvasTool.fileCard
        : _legacyShapeTools.contains(tool)
        ? CanvasTool.rectangle
        : tool;
    final selectedMode = _modes.firstWhere(
      (mode) => mode.id == _selectedModeId,
    );
    if (_itemsForMode(
      selectedMode,
      showCollaborationTools: widget.showCollaborationTools,
    ).any((item) => item.tool == effectiveTool)) {
      return selectedMode;
    }

    for (final mode in _modes) {
      if (_itemsForMode(
        mode,
        showCollaborationTools: widget.showCollaborationTools,
      ).any((item) => item.tool == effectiveTool)) {
        return mode;
      }
    }
    return null;
  }

  static const List<_DockToolGroup> _dockGroups = [
    _DockToolGroup(
      modeId: 'design',
      categoryId: 'links',
      title: 'Lines & Connectors',
      icon: LucideIcons.arrowRight,
      defaultTool: CanvasTool.arrow,
      tools: [CanvasTool.line, CanvasTool.arrow, CanvasTool.connector],
    ),
    _DockToolGroup(
      modeId: 'diagram_plan',
      categoryId: 'links',
      title: 'Lines & Connectors',
      icon: LucideIcons.arrowRight,
      defaultTool: CanvasTool.arrow,
      tools: [CanvasTool.line, CanvasTool.arrow, CanvasTool.connector],
    ),
    _DockToolGroup(
      modeId: 'diagram_plan',
      categoryId: 'diagram_flows',
      title: 'Diagrams',
      icon: LucideIcons.gitBranch,
      defaultTool: CanvasTool.mindMap,
      tools: [CanvasTool.mindMap, CanvasTool.mermaid, CanvasTool.aiFlowNode],
    ),
    _DockToolGroup(
      modeId: 'diagram_plan',
      categoryId: 'org',
      title: 'Structure & Planning',
      icon: LucideIcons.table,
      defaultTool: CanvasTool.tableGrid,
      tools: [
        CanvasTool.tableGrid,
        CanvasTool.columnContainer,
        CanvasTool.todoList,
        CanvasTool.nestedBoard,
        CanvasTool.matrix2x2,
        CanvasTool.timeline,
      ],
    ),
    _DockToolGroup(
      modeId: 'workshop_collab',
      categoryId: 'workshop_notes',
      title: 'Sticky & Cards',
      icon: LucideIcons.fileText,
      defaultTool: CanvasTool.stickyNote,
      tools: [
        CanvasTool.stickyNote,
        CanvasTool.stickyStack,
        CanvasTool.flipCard,
      ],
    ),
    _DockToolGroup(
      modeId: 'workshop_collab',
      categoryId: 'workshop_activities',
      title: 'Activities',
      icon: LucideIcons.chartColumn,
      defaultTool: CanvasTool.poll,
      tools: [
        CanvasTool.poll,
        CanvasTool.alignmentScale,
        CanvasTool.spinnerWheel,
      ],
    ),
    _DockToolGroup(
      modeId: 'dev_media',
      categoryId: 'dev_docs',
      title: 'Docs & Dev',
      icon: LucideIcons.code,
      defaultTool: CanvasTool.document,
      tools: [
        CanvasTool.document,
        CanvasTool.codeBlock,
        CanvasTool.component,
        CanvasTool.actionButton,
      ],
    ),
  ];

  String? _paletteCategoryIdFor(CanvasTool tool, {String? modeId}) {
    return _dockGroupForTool(tool, modeId: modeId)?.categoryId;
  }

  _DockToolGroup? _dockGroupForTool(CanvasTool tool, {String? modeId}) {
    for (final group in _dockGroups) {
      if ((modeId == null || group.modeId == modeId) &&
          group.tools.contains(tool)) {
        return group;
      }
    }
    return null;
  }

  ToolItem? _findToolItem(CanvasTool tool) {
    for (final category in _categories) {
      for (final item in category.items) {
        if (item.tool == tool) return item;
      }
    }
    return null;
  }

  ToolCategory? _findFlyoutCategory(String? categoryId) {
    if (categoryId == null) return null;
    for (final category in _categories) {
      if (category.id == categoryId) return category;
    }
    for (final group in _dockGroups) {
      if (group.categoryId == categoryId) {
        return ToolCategory(
          id: group.categoryId,
          title: group.title,
          defaultIcon: group.icon,
          items: [for (final tool in group.tools) ?_findToolItem(tool)],
        );
      }
    }
    return null;
  }

  List<ToolItem> _dockItemsForMode(
    ToolMode mode, {
    required CanvasTool activeTool,
    required bool showCollaborationTools,
  }) {
    final rawItems = _itemsForMode(
      mode,
      showCollaborationTools: showCollaborationTools,
    );
    final result = <ToolItem>[];
    final emittedGroups = <String>{};

    for (final item in rawItems) {
      final group = _dockGroupForTool(item.tool, modeId: mode.id);
      if (group == null) {
        result.add(item);
        continue;
      }
      if (!emittedGroups.add(group.categoryId)) continue;
      final selectedTool = group.tools.contains(activeTool)
          ? activeTool
          : (_lastGroupTools[group.categoryId] ?? group.defaultTool);
      final representative =
          _findToolItem(selectedTool) ??
          _findToolItem(group.defaultTool) ??
          item;
      result.add(representative);
    }
    return result;
  }

  void _activateTool(ToolItem item, {bool fromFlyout = false}) {
    final mode = _modeForTool(item.tool);
    final modeChanged = mode != null && mode.id != _selectedModeId;
    final targetModeId = mode?.id ?? _selectedModeId;
    final group = _dockGroupForTool(item.tool, modeId: targetModeId);
    final paletteCategoryId = _paletteCategoryIdFor(
      item.tool,
      modeId: targetModeId,
    );

    setState(() {
      if (mode != null) _setSelectedMode(mode.id);
      if (group != null) _lastGroupTools[group.categoryId] = item.tool;
      if (fromFlyout) {
        if (item.tool != CanvasTool.diagramShape) {
          _expandedCategoryId = null;
        }
      } else if (paletteCategoryId == null) {
        _expandedCategoryId = null;
      } else {
        _expandedCategoryId = _expandedCategoryId == paletteCategoryId
            ? null
            : paletteCategoryId;
      }
    });
    if (modeChanged) _resetToolsScroll();

    ref.read(activeToolProvider.notifier).setTool(item.tool);
    if (item.tool == CanvasTool.model3d) widget.onModel3dPressed?.call();
  }

  Widget _buildToolButton(
    BuildContext context, {
    required ToolItem item,
    required bool isActive,
    required AppTokens tokens,
  }) {
    final paletteCategoryId = _paletteCategoryIdFor(
      item.tool,
      modeId: _selectedModeId,
    );
    final isExpanded =
        paletteCategoryId != null && _expandedCategoryId == paletteCategoryId;
    final toolButton = SizedBox(
      key: ValueKey('canvas-toolbar-tool-${item.tool.name}'),
      width: AppControlSize.minimumHitTarget,
      height: AppControlSize.minimumHitTarget,
      child: Center(
        child: AnimatedContainer(
          duration: AppMotion.durationFor(context, AppMotion.hover),
          curve: AppMotion.snappyCurve,
          width: AppControlSize.regular,
          height: AppControlSize.regular,
          decoration: BoxDecoration(
            color: isActive ? tokens.accent : Colors.transparent,
            borderRadius: BorderRadius.circular(AppRadius.pill),
            border: isActive
                ? Border.all(
                    color: tokens.accentForeground.withValues(alpha: 0.16),
                    width: AppBorder.thin,
                  )
                : null,
          ),
          child: Stack(
            alignment: Alignment.center,
            clipBehavior: Clip.none,
            children: [
              if (CanvasToolArtwork.usesClassicIcon(item.tool))
                CanvasToolArtwork(
                  tool: item.tool,
                  size: AppIconSize.regular,
                  iconColor: isActive
                      ? tokens.accentForeground
                      : tokens.textMuted,
                )
              else
                _ToolbarToolArtwork(tool: item.tool, isSelected: isActive),
              if (paletteCategoryId != null)
                Positioned(
                  right: 0,
                  bottom: -1,
                  child: Icon(
                    LucideIcons.chevronDown,
                    size: 12,
                    color: isActive
                        ? tokens.accentForeground
                        : tokens.textMuted,
                  ),
                ),
            ],
          ),
        ),
      ),
    );

    final interactiveButton = UiFollowerSafeTooltip(
      message: item.label,
      preferBelow: false,
      child: Semantics(
        button: true,
        label: item.label,
        onTap: () => _activateTool(item),
        selected: isActive,
        expanded: isExpanded,
        child: Material(
          color: Colors.transparent,
          child: UiPressable(
            borderRadius: BorderRadius.circular(AppRadius.pill),
            onTap: () => _activateTool(item),
            child: item.tool == CanvasTool.brush
                ? CompositedTransformTarget(
                    link: _brushToolLink,
                    child: toolButton,
                  )
                : toolButton,
          ),
        ),
      ),
    );

    if (!isDraggableCanvasTool(item.tool)) {
      return interactiveButton;
    }

    final cleanLabel = item.label.split(' (').first;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Draggable<CanvasTool>(
      data: item.tool,
      dragAnchorStrategy: pointerDragAnchorStrategy,
      onDragStarted: () {
        if (_expandedCategoryId != null) {
          setState(() => _expandedCategoryId = null);
        }
      },
      feedback: IgnorePointer(
        child: Material(
          color: Colors.transparent,
          child: Transform.translate(
            offset: const Offset(-20, -20),
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.sm + 2,
                vertical: AppSpacing.xs + 2,
              ),
              decoration: BoxDecoration(
                color: tokens.panelElevated,
                borderRadius: BorderRadius.circular(AppRadius.pill),
                border: Border.all(
                  color: tokens.accent.withValues(alpha: 0.7),
                  width: 1.2,
                ),
                boxShadow: AppShadows.dock(tokens, dark: isDark),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 22,
                    height: 22,
                    child: Center(
                      child: CanvasToolArtwork(
                        tool: item.tool,
                        size: AppIconSize.regular,
                        iconColor: tokens.accent,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Text(
                    cleanLabel,
                    style: Theme.of(context).textTheme.labelSmall!.copyWith(
                      color: tokens.text,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      childWhenDragging: Opacity(opacity: 0.45, child: interactiveButton),
      child: interactiveButton,
    );
  }

  static const double _modeSwitcherSlotWidth = 40.0;
  static const double _modeSwitcherSlotHeight = 30.0;
  static const double _modeSwitcherTrackPadding = 3.0;
  static const double _modeSwitcherRightInset = 2.0;

  double _modeSwitcherWidth(int count) =>
      (_modeSwitcherSlotWidth * count) +
      (_modeSwitcherTrackPadding * 2) +
      (AppBorder.thin * 2) +
      _modeSwitcherRightInset;

  Widget _buildModeSwitcher(
    BuildContext context, {
    required List<ToolMode> visibleModes,
    required AppTokens tokens,
  }) {
    const double slotWidth = _modeSwitcherSlotWidth;
    const double slotHeight = _modeSwitcherSlotHeight;
    const double trackPadding = _modeSwitcherTrackPadding;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final selectedIndex = visibleModes
        .indexWhere((m) => m.id == _selectedModeId)
        .clamp(0, math.max(0, visibleModes.length - 1));
    final slideDuration = AppMotion.durationFor(
      context,
      const Duration(milliseconds: 220),
    );

    return Padding(
      padding: const EdgeInsets.only(right: _modeSwitcherRightInset),
      child: Container(
        key: const ValueKey('canvas-toolbar-mode-switcher'),
        padding: const EdgeInsets.all(trackPadding),
        decoration: BoxDecoration(
          color: isDark
              ? Color.alphaBlend(
                  Colors.black.withValues(alpha: 0.28),
                  tokens.panel,
                )
              : Color.alphaBlend(
                  Colors.black.withValues(alpha: 0.06),
                  tokens.panel,
                ),
          borderRadius: BorderRadius.circular(
            tokens.controlRadius + trackPadding,
          ),
          border: Border.all(
            color: tokens.panelBorder.withValues(alpha: isDark ? 0.65 : 0.8),
            width: AppBorder.thin,
          ),
        ),
        child: SizedBox(
          width: slotWidth * visibleModes.length,
          height: slotHeight,
          child: Stack(
            children: [
              AnimatedPositioned(
                duration: slideDuration,
                curve: Curves.easeOutCubic,
                left: selectedIndex * slotWidth,
                top: 0,
                bottom: 0,
                width: slotWidth,
                child: IgnorePointer(
                  child: DecoratedBox(
                    key: const ValueKey(
                      'canvas-toolbar-mode-sliding-highlight',
                    ),
                    decoration: BoxDecoration(
                      color: isDark
                          ? Color.alphaBlend(
                              tokens.accent.withValues(alpha: 0.20),
                              tokens.panel,
                            )
                          : Color.alphaBlend(
                              Colors.white.withValues(alpha: 0.92),
                              tokens.panel,
                            ),
                      borderRadius: BorderRadius.circular(tokens.controlRadius),
                      border: Border.all(
                        color: tokens.accent.withValues(
                          alpha: isDark ? 0.55 : 0.40,
                        ),
                        width: AppBorder.thin,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Theme.of(
                            context,
                          ).shadowColor.withValues(alpha: isDark ? 0.34 : 0.14),
                          blurRadius: 6,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final toolbarMode in visibleModes)
                    _buildModeButton(
                      context,
                      mode: toolbarMode,
                      isSelected: toolbarMode.id == _selectedModeId,
                      tokens: tokens,
                      width: slotWidth,
                      height: slotHeight,
                      duration: slideDuration,
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildModeButton(
    BuildContext context, {
    required ToolMode mode,
    required bool isSelected,
    required AppTokens tokens,
    required double width,
    required double height,
    required Duration duration,
  }) => UiFollowerSafeTooltip(
    message: '${mode.title} tools',
    preferBelow: false,
    child: Semantics(
      button: true,
      label: '${mode.title} tools',
      selected: isSelected,
      child: Material(
        color: Colors.transparent,
        child: UiPressable(
          borderRadius: BorderRadius.circular(tokens.controlRadius),
          hoverColor: tokens.text.withValues(alpha: 0.08),
          splashColor: tokens.accent.withValues(alpha: 0.14),
          onTap: () => _selectMode(mode),
          child: SizedBox(
            key: ValueKey('canvas-toolbar-mode-target-${mode.id}'),
            width: width,
            height: height,
            child: CompositedTransformTarget(
              link: _categoryLink(mode.id),
              child: Center(
                child: TweenAnimationBuilder<Color?>(
                  key: ValueKey('canvas-toolbar-mode-visual-${mode.id}'),
                  tween: ColorTween(
                    end: isSelected ? tokens.accent : tokens.textMuted,
                  ),
                  duration: duration,
                  curve: Curves.easeOutCubic,
                  builder: (context, color, _) =>
                      Icon(mode.icon, size: AppIconSize.regular, color: color),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _buildCompactModeMenu(
    BuildContext context, {
    required ToolMode selectedMode,
    required AppTokens tokens,
  }) => UiMenuButton<String>(
    buttonKey: const ValueKey('canvas-toolbar-mode-menu'),
    tooltip: '${selectedMode.title} tools',
    onSelected: (modeId) =>
        _selectMode(_modes.firstWhere((mode) => mode.id == modeId)),
    items: [
      for (final mode in _modes)
        UiMenuAction<String>(
          value: mode.id,
          label: mode.title,
          icon: mode.icon,
          selected: mode.id == selectedMode.id,
        ),
    ],
    trigger: SizedBox(
      key: ValueKey('canvas-toolbar-mode-target-${selectedMode.id}'),
      width: AppControlSize.minimumHitTarget,
      height: AppControlSize.minimumHitTarget,
      child: CompositedTransformTarget(
        link: _categoryLink(selectedMode.id),
        child: Center(
          child: AnimatedContainer(
            key: ValueKey('canvas-toolbar-mode-visual-${selectedMode.id}'),
            duration: AppMotion.durationFor(context, AppMotion.hover),
            curve: AppMotion.snappyCurve,
            width: AppControlSize.regular + AppSpacing.sm,
            height: AppControlSize.regular + AppSpacing.sm,
            decoration: BoxDecoration(
              color: tokens.accent,
              borderRadius: BorderRadius.circular(tokens.controlRadius),
              border: Border.all(
                color: tokens.accentForeground.withValues(alpha: 0.16),
                width: AppBorder.thin,
              ),
            ),
            child: Icon(
              selectedMode.icon,
              size: AppIconSize.regular,
              color: tokens.accentForeground,
            ),
          ),
        ),
      ),
    ),
  );

  Widget _buildBulkStickyButton(AppTokens tokens) => UiFollowerSafeTooltip(
    message: 'Bulk Create Stickies',
    preferBelow: false,
    child: Semantics(
      label: 'Bulk Create Stickies',
      button: true,
      key: const ValueKey('canvas-toolbar-bulk-sticky'),
      child: Material(
        color: Colors.transparent,
        child: UiPressable(
          borderRadius: BorderRadius.circular(AppRadius.pill),
          onTap: () {
            setState(() => _expandedCategoryId = null);
            widget.onBulkStickyPressed?.call();
          },
          child: SizedBox(
            width: AppControlSize.minimumHitTarget,
            height: AppControlSize.minimumHitTarget,
            child: Center(
              child: Icon(
                LucideIcons.plus,
                size: AppIconSize.large,
                color: tokens.textMuted,
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _buildDrawingPaperPresetPanel({
    required AppTokens tokens,
    required double width,
  }) {
    final compactCardWidth = math.max(
      128.0,
      math.min(150.0, (width - AppSpacing.md - AppSpacing.xs) / 2),
    );

    return AppFloatingBar(
      elevated: true,
      padding: const EdgeInsets.all(AppSpacing.sm),
      child: SizedBox(
        width: width,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  LucideIcons.files,
                  size: AppIconSize.regular,
                  color: tokens.accent,
                ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Drawing Paper',
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          color: tokens.text,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        'Choose a preset, then click the canvas',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: tokens.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                UiFollowerSafeTooltip(
                  message: 'Close paper presets',
                  child: UiButton(
                    onPressed: () => ref
                        .read(activeToolProvider.notifier)
                        .setTool(CanvasTool.select),
                    variant: UiButtonVariant.ghost,
                    size: UiButtonSize.sm,
                    semanticsLabel: 'Close paper presets',
                    iconOnly: true,
                    child: const Icon(LucideIcons.x, size: 16),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              children: [
                for (final preset in PaperPresetSpec.presets)
                  SizedBox(
                    width: compactCardWidth,
                    child: Semantics(
                      button: true,
                      selected: identical(preset, _selectedPaperPreset),
                      label:
                          '${preset.name}, ${preset.pixelWidth} by ${preset.pixelHeight} pixels, ${preset.defaultDpi.toInt()} DPI',
                      child: UiButton(
                        key: ValueKey(
                          'canvas-toolbar-paper-preset-${preset.name}',
                        ),
                        onPressed: () {
                          setState(() => _selectedPaperPreset = preset);
                          widget.onDrawingPaperPresetChanged?.call(preset);
                        },
                        variant: identical(preset, _selectedPaperPreset)
                            ? UiButtonVariant.primary
                            : UiButtonVariant.outline,
                        size: UiButtonSize.sm,
                        mainAxisSize: MainAxisSize.max,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: AppSpacing.xxs,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                preset.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(fontWeight: FontWeight.w600),
                              ),
                              Text(
                                '${preset.pixelWidth} × ${preset.pixelHeight} px · ${preset.defaultDpi.toInt()} DPI',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(
                                      color: tokens.textMuted,
                                      fontSize: 10,
                                    ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSeparator(AppTokens tokens) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxs),
    child: SizedBox(
      width: AppBorder.thin,
      height: 22,
      child: ColoredBox(color: tokens.panelBorder),
    ),
  );

  Widget _buildToolScrollButton(
    BuildContext context, {
    required Key key,
    required IconData icon,
    required String tooltip,
    required bool enabled,
    required AppTokens tokens,
    required VoidCallback onPressed,
  }) {
    final button = SizedBox(
      key: key,
      width: 28,
      height: AppControlSize.minimumHitTarget,
      child: Center(
        child: Material(
          color: Colors.transparent,
          child: UiPressable(
            borderRadius: BorderRadius.circular(AppRadius.pill),
            onTap: enabled ? onPressed : null,
            semanticsLabel: tooltip,
            child: SizedBox(
              width: 24,
              height: 28,
              child: Center(
                child: Icon(
                  icon,
                  size: 14,
                  color: enabled
                      ? tokens.text
                      : tokens.textMuted.withValues(alpha: 0.28),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    if (!enabled) return button;
    return UiFollowerSafeTooltip(
      message: tooltip,
      preferBelow: false,
      child: button,
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(activeToolProvider, (previous, next) {
      final mode = _modeForTool(next);
      final targetModeId = mode?.id ?? _selectedModeId;
      final group = _dockGroupForTool(next, modeId: targetModeId);
      final modeChanged = mode != null && mode.id != _selectedModeId;
      final groupChanged =
          group != null && _lastGroupTools[group.categoryId] != next;
      if (modeChanged || groupChanged) {
        setState(() {
          if (modeChanged) _setSelectedMode(mode.id);
          if (group != null) _lastGroupTools[group.categoryId] = next;
        });
        if (modeChanged) _resetToolsScroll();
      }
    });

    final activeTool = ref.watch(activeToolProvider);
    final brushConfig = ref.watch(activeBrushConfigProvider);
    final tokens = context.appTokens;

    return TooltipTheme(
      data: TooltipTheme.of(context).copyWith(waitDuration: Duration.zero),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final dockPadding = AppSpacing.xxs * 4;
          final separatorWidth = (AppSpacing.xxs * 2) + AppBorder.thin;
          final canvasInsets = AppResponsive.pagePadding(context);
          final safeBottomInset = MediaQuery.paddingOf(context).bottom;
          final dockBottomInset = canvasInsets.bottom + safeBottomInset;
          final maxDockWidth = math.max(
            0.0,
            constraints.maxWidth - canvasInsets.horizontal,
          );
          final visibleModes = _modes;
          final mode = visibleModes.firstWhere(
            (candidate) => candidate.id == _selectedModeId,
          );
          final navigationTools = _categories
              .firstWhere((category) => category.id == 'pointer')
              .items;
          final visibleCategories = _categories
              .where(
                (category) =>
                    widget.showCollaborationTools || category.id != 'collab',
              )
              .toList(growable: false);
          final modeItems = _dockItemsForMode(
            mode,
            activeTool: activeTool,
            showCollaborationTools: widget.showCollaborationTools,
          );
          final expandedCategory =
              (!widget.showCollaborationTools &&
                  (_expandedCategoryId == 'collab' ||
                      _expandedCategoryId == 'workshop_notes' ||
                      _expandedCategoryId == 'workshop_activities'))
              ? null
              : _findFlyoutCategory(_expandedCategoryId);
          final compactModeSelector =
              constraints.maxWidth < AppBreakpoints.medium;
          final showToolLockButton = !compactModeSelector;
          final launcherTargetCount = showToolLockButton ? 2 : 1;
          final modeGroupWidth = compactModeSelector
              ? AppControlSize.minimumHitTarget
              : _modeSwitcherWidth(visibleModes.length);
          final navigationWidth =
              navigationTools.length * AppControlSize.minimumHitTarget;
          final fixedDockWidth =
              navigationWidth +
              (launcherTargetCount * AppControlSize.minimumHitTarget) +
              modeGroupWidth +
              (separatorWidth * 2) +
              dockPadding;
          final availableToolWidth = math
              .max(0.0, maxDockWidth - fixedDockWidth)
              .toDouble();
          final totalToolCount =
              modeItems.length +
              (mode.id == 'workshop_collab' &&
                      widget.onBulkStickyPressed != null
                  ? 1
                  : 0);
          final totalToolsWidth =
              (totalToolCount * AppControlSize.minimumHitTarget).toDouble();
          final requestedToolWidth =
              (math.min(totalToolCount, 8) * AppControlSize.minimumHitTarget)
                  .toDouble();
          final initialToolViewportWidth = math
              .min(availableToolWidth, requestedToolWidth)
              .toDouble();
          const scrollButtonWidth = 28.0;
          final hasOverflowTools =
              totalToolsWidth > initialToolViewportWidth + 0.5;
          final scrollControlsWidth =
              hasOverflowTools &&
                  availableToolWidth >
                      (scrollButtonWidth * 2) + AppControlSize.minimumHitTarget
              ? scrollButtonWidth * 2
              : 0.0;
          final toolViewportWidth = math
              .min(
                math.max(0.0, availableToolWidth - scrollControlsWidth),
                requestedToolWidth,
              )
              .toDouble();
          final dockWidth = math
              .min(
                maxDockWidth,
                fixedDockWidth + scrollControlsWidth + toolViewportWidth,
              )
              .toDouble();
          final maxToolbarHeight = math.max(
            0.0,
            constraints.maxHeight -
                widget.panelTopInset -
                AppControlSize.minimumHitTarget -
                dockBottomInset,
          );
          final maxPopoverHeight = math.min(
            maxToolbarHeight,
            AppOverlaySize.menuMaxHeight,
          );
          const flyoutPadding = AppSpacing.xs + AppSpacing.xxs;
          final flyoutContentHeight = math.max(
            0.0,
            maxPopoverHeight - (flyoutPadding * 2) - (AppBorder.thin * 2),
          );
          final brushContentHeight = math.max(
            0.0,
            maxPopoverHeight - (AppSpacing.sm * 2) - (AppBorder.thin * 2),
          );
          final hasFlyoutCategory =
              expandedCategory != null && expandedCategory.items.length > 1;
          final flyoutCategory = hasFlyoutCategory ? expandedCategory : null;
          final showBrushPanel =
              activeTool == CanvasTool.brush &&
              !widget.aiActive &&
              expandedCategory == null;
          final showDrawingPaperPanel =
              activeTool == CanvasTool.drawingPaper &&
              !widget.aiActive &&
              expandedCategory == null;
          final dockLeft = (constraints.maxWidth - dockWidth) / 2;
          final panelKey = hasFlyoutCategory
              ? ValueKey<String>('category-${expandedCategory.id}')
              : showDrawingPaperPanel
              ? const ValueKey<String>('drawing-paper-presets')
              : const ValueKey<String>('brush-settings');

          return Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: dockLeft,
                bottom: dockBottomInset,
                width: dockWidth,
                height: AppControlSize.minimumHitTarget,
                child: SizedBox(
                  key: const ValueKey('canvas-toolbar-sidebar-scroll'),
                  width: dockWidth,
                  height: AppControlSize.minimumHitTarget,
                  child: CompositedTransformTarget(
                    link: _dockLink,
                    child: AppFloatingBar(
                      clipContent: false,
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.xxs,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (final item in navigationTools)
                            _buildToolButton(
                              context,
                              item: item,
                              isActive: activeTool == item.tool,
                              tokens: tokens,
                            ),
                          _buildSeparator(tokens),
                          if (scrollControlsWidth > 0)
                            _buildToolScrollButton(
                              context,
                              key: const ValueKey('canvas-toolbar-scroll-left'),
                              icon: LucideIcons.chevronLeft,
                              tooltip: 'Previous tools',
                              enabled: _canScrollToolsLeft,
                              tokens: tokens,
                              onPressed: () => _scrollToolsBy(
                                -math.max(
                                  AppControlSize.minimumHitTarget * 2,
                                  toolViewportWidth * 0.7,
                                ),
                              ),
                            ),
                          SizedBox(
                            width: toolViewportWidth,
                            height: AppControlSize.minimumHitTarget,
                            child: ClipRect(
                              clipper: const _HorizontalToolbarClipper(
                                topOverflow: 28.0,
                              ),
                              child:
                                  NotificationListener<
                                    ScrollMetricsNotification
                                  >(
                                    onNotification: (_) {
                                      WidgetsBinding.instance
                                          .addPostFrameCallback((_) {
                                            _syncToolsScrollState();
                                          });
                                      return false;
                                    },
                                    child: ScrollConfiguration(
                                      behavior: ScrollConfiguration.of(
                                        context,
                                      ).copyWith(scrollbars: false),
                                      child: SingleChildScrollView(
                                        key: const ValueKey(
                                          'canvas-toolbar-tools-scroll',
                                        ),
                                        controller: _toolsScrollController,
                                        scrollDirection: Axis.horizontal,
                                        clipBehavior: Clip.none,
                                        child: AnimatedSwitcher(
                                          duration: AppMotion.durationFor(
                                            context,
                                            AppMotion.standard,
                                          ),
                                          switchInCurve: AppMotion.smoothCurve,
                                          switchOutCurve: AppMotion.easeInCurve,
                                          layoutBuilder:
                                              (
                                                currentChild,
                                                previousChildren,
                                              ) => Stack(
                                                alignment: Alignment.centerLeft,
                                                clipBehavior: Clip.none,
                                                children: [
                                                  for (final previousChild
                                                      in previousChildren)
                                                    IgnorePointer(
                                                      key: previousChild.key,
                                                      child: ExcludeSemantics(
                                                        child: previousChild,
                                                      ),
                                                    ),
                                                  ?currentChild,
                                                ],
                                              ),
                                          transitionBuilder: (child, animation) {
                                            const travelDistance = 0.12;
                                            final outgoing =
                                                animation.status ==
                                                AnimationStatus.reverse;
                                            final slide = outgoing
                                                ? Tween<Offset>(
                                                    begin: Offset.zero,
                                                    end: Offset(
                                                      0,
                                                      -_modeTransitionDirection *
                                                          travelDistance,
                                                    ),
                                                  ).animate(animation)
                                                : Tween<Offset>(
                                                    begin: Offset(
                                                      0,
                                                      _modeTransitionDirection *
                                                          travelDistance,
                                                    ),
                                                    end: Offset.zero,
                                                  ).animate(animation);
                                            return FadeTransition(
                                              opacity: animation,
                                              child: SlideTransition(
                                                position: slide,
                                                child: child,
                                              ),
                                            );
                                          },
                                          child: Row(
                                            key: ValueKey(
                                              'canvas-toolbar-tools-${mode.id}',
                                            ),
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              for (final item in modeItems)
                                                _buildToolButton(
                                                  context,
                                                  item: item,
                                                  isActive:
                                                      activeTool == item.tool ||
                                                      (item.tool ==
                                                              CanvasTool
                                                                  .rectangle &&
                                                          _legacyShapeTools
                                                              .contains(
                                                                activeTool,
                                                              )),
                                                  tokens: tokens,
                                                ),
                                              if (mode.id ==
                                                      'workshop_collab' &&
                                                  widget.onBulkStickyPressed !=
                                                      null)
                                                _buildBulkStickyButton(tokens),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                            ),
                          ),
                          if (scrollControlsWidth > 0)
                            _buildToolScrollButton(
                              context,
                              key: const ValueKey(
                                'canvas-toolbar-scroll-right',
                              ),
                              icon: LucideIcons.chevronRight,
                              tooltip: 'More tools',
                              enabled: _canScrollToolsRight,
                              tokens: tokens,
                              onPressed: () => _scrollToolsBy(
                                math.max(
                                  AppControlSize.minimumHitTarget * 2,
                                  toolViewportWidth * 0.7,
                                ),
                              ),
                            ),
                          if (showToolLockButton)
                            UiFollowerSafeTooltip(
                              message: ref.watch(isToolLockedProvider)
                                  ? 'Unlock Tool (Q) — Auto-return to Select'
                                  : 'Lock Active Tool (Q) — Keep drawing multiple',
                              preferBelow: false,
                              child: Semantics(
                                button: true,
                                toggled: ref.watch(isToolLockedProvider),
                                label: 'Lock Active Tool (Q)',
                                child: Material(
                                  color: Colors.transparent,
                                  child: UiPressable(
                                    borderRadius: BorderRadius.circular(
                                      AppRadius.pill,
                                    ),
                                    onTap: () {
                                      final current = ref.read(
                                        isToolLockedProvider,
                                      );
                                      ref
                                              .read(
                                                isToolLockedProvider.notifier,
                                              )
                                              .state =
                                          !current;
                                    },
                                    child: SizedBox(
                                      key: const ValueKey(
                                        'canvas-toolbar-tool-lock',
                                      ),
                                      width: AppControlSize.minimumHitTarget,
                                      height: AppControlSize.minimumHitTarget,
                                      child: Center(
                                        child: AnimatedContainer(
                                          duration: AppMotion.durationFor(
                                            context,
                                            AppMotion.hover,
                                          ),
                                          width: AppControlSize.regular,
                                          height: AppControlSize.regular,
                                          decoration: BoxDecoration(
                                            color:
                                                ref.watch(isToolLockedProvider)
                                                ? tokens.accent
                                                : Colors.transparent,
                                            borderRadius: BorderRadius.circular(
                                              AppRadius.pill,
                                            ),
                                            border:
                                                ref.watch(isToolLockedProvider)
                                                ? Border.all(
                                                    color: tokens
                                                        .accentForeground
                                                        .withValues(alpha: 0.2),
                                                    width: AppBorder.thin,
                                                  )
                                                : null,
                                          ),
                                          child: Icon(
                                            ref.watch(isToolLockedProvider)
                                                ? LucideIcons.lock
                                                : LucideIcons.lockOpen,
                                            size: AppIconSize.compact,
                                            color:
                                                ref.watch(isToolLockedProvider)
                                                ? tokens.accentForeground
                                                : tokens.textMuted,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          UiFollowerSafeTooltip(
                            message: 'Tools & Search (+)',
                            preferBelow: false,
                            child: Semantics(
                              button: true,
                              label: 'Tools & Search (+)',
                              child: Material(
                                color: Colors.transparent,
                                child: UiPressable(
                                  borderRadius: BorderRadius.circular(
                                    AppRadius.pill,
                                  ),
                                  onTap: () => _openToolLauncher(
                                    context,
                                    visibleCategoryIds: {
                                      for (final category in visibleCategories)
                                        category.id,
                                    },
                                  ),
                                  child: SizedBox(
                                    key: const ValueKey(
                                      'canvas-toolbar-launcher-button',
                                    ),
                                    width: AppControlSize.minimumHitTarget,
                                    height: AppControlSize.minimumHitTarget,
                                    child: Center(
                                      child: Container(
                                        width: AppControlSize.regular,
                                        height: AppControlSize.regular,
                                        decoration: BoxDecoration(
                                          color: tokens.accentSoft,
                                          borderRadius: BorderRadius.circular(
                                            AppRadius.pill,
                                          ),
                                          border: Border.all(
                                            color: tokens.panelBorder,
                                            width: AppBorder.thin,
                                          ),
                                        ),
                                        child: Icon(
                                          LucideIcons.plus,
                                          size: 19,
                                          color: tokens.text,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          _buildSeparator(tokens),
                          if (compactModeSelector)
                            _buildCompactModeMenu(
                              context,
                              selectedMode: mode,
                              tokens: tokens,
                            )
                          else
                            _buildModeSwitcher(
                              context,
                              visibleModes: visibleModes,
                              tokens: tokens,
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              // Tool panels emerge centered above the toolbar dock.
              Positioned(
                left: 0,
                top: 0,
                child: CompositedTransformFollower(
                  link: _dockLink,
                  showWhenUnlinked: false,
                  targetAnchor: Alignment.topCenter,
                  followerAnchor: Alignment.bottomCenter,
                  offset: const Offset(0, -AppSpacing.xs),
                  child: UiFollowerSafeScope(
                    child: LayoutBuilder(
                      builder: (context, panelConstraints) {
                        final panels = Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Category flyout panel.
                            if (flyoutCategory != null)
                              AppFloatingBar(
                                elevated: true,
                                padding: const EdgeInsets.all(
                                  AppSpacing.xs + AppSpacing.xxs,
                                ),
                                child: ConstrainedBox(
                                  constraints: BoxConstraints(
                                    maxHeight: flyoutContentHeight,
                                  ),
                                  child: _FlyoutScrollContainer(
                                    key: ValueKey(
                                      'flyout-scroll-${flyoutCategory.id}',
                                    ),
                                    thumbVisibility: true,
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal:
                                                AppSpacing.xs + AppSpacing.xxs,
                                            vertical: AppSpacing.xs,
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text(
                                                flyoutCategory.title
                                                    .toUpperCase(),
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .labelSmall!
                                                    .copyWith(
                                                      color: tokens.textMuted,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      letterSpacing:
                                                          AppTypography
                                                              .overlineTracking,
                                                    ),
                                              ),
                                              const SizedBox(
                                                width: AppSpacing.lg,
                                              ),
                                              UiFollowerSafeTooltip(
                                                message:
                                                    'Close ${flyoutCategory.title} tools',
                                                child: UiButton(
                                                  onPressed: () => setState(
                                                    () => _expandedCategoryId =
                                                        null,
                                                  ),
                                                  variant:
                                                      UiButtonVariant.ghost,
                                                  size: UiButtonSize.sm,
                                                  semanticsLabel:
                                                      'Close ${flyoutCategory.title} tools',
                                                  iconOnly: true,
                                                  child: const Padding(
                                                    padding:
                                                        EdgeInsets.symmetric(
                                                          vertical:
                                                              AppSpacing.xs,
                                                        ),
                                                    child: Icon(
                                                      LucideIcons.x,
                                                      size: 16,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(height: AppSpacing.xs),
                                        ConstrainedBox(
                                          constraints: BoxConstraints(
                                            maxWidth: math.max(
                                              0.0,
                                              constraints.maxWidth -
                                                  AppResponsive.pagePadding(
                                                    context,
                                                  ).horizontal -
                                                  (flyoutPadding * 2) -
                                                  (AppBorder.thin * 2),
                                            ),
                                          ),
                                          child: ScrollConfiguration(
                                            behavior: ScrollConfiguration.of(
                                              context,
                                            ).copyWith(scrollbars: false),
                                            child: SingleChildScrollView(
                                              scrollDirection: Axis.horizontal,
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  for (
                                                    var i = 0;
                                                    i <
                                                        flyoutCategory
                                                            .items
                                                            .length;
                                                    i++
                                                  ) ...[
                                                    if (i > 0)
                                                      const SizedBox(
                                                        width: AppSpacing.xs,
                                                      ),
                                                    _FlyoutToolChip(
                                                      item: flyoutCategory
                                                          .items[i],
                                                      itemKey: ValueKey(
                                                        'canvas-toolbar-flyout-tool-${flyoutCategory.items[i].tool.name}',
                                                      ),
                                                      minHitHeight:
                                                          AppControlSize
                                                              .minimumHitTarget,
                                                      selected:
                                                          activeTool ==
                                                          flyoutCategory
                                                              .items[i]
                                                              .tool,
                                                      onTap: () =>
                                                          _activateTool(
                                                            flyoutCategory
                                                                .items[i],
                                                            fromFlyout: true,
                                                          ),
                                                    ),
                                                  ],
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                        if (flyoutCategory.id == 'text' &&
                                            widget.onBulkStickyPressed !=
                                                null) ...[
                                          const SizedBox(height: AppSpacing.xs),
                                          Semantics(
                                            label: 'Bulk Create Stickies',
                                            button: true,
                                            key: const ValueKey(
                                              'canvas-toolbar-bulk-sticky',
                                            ),
                                            child: Material(
                                              color: Colors.transparent,
                                              child: UiPressable(
                                                borderRadius:
                                                    BorderRadius.circular(
                                                      tokens.controlRadius,
                                                    ),
                                                onTap: () {
                                                  setState(() {
                                                    _expandedCategoryId = null;
                                                  });
                                                  widget.onBulkStickyPressed!();
                                                },
                                                child: ExcludeSemantics(
                                                  child: ConstrainedBox(
                                                    constraints:
                                                        const BoxConstraints(
                                                          minHeight: AppControlSize
                                                              .minimumHitTarget,
                                                        ),
                                                    child: Container(
                                                      alignment:
                                                          Alignment.centerLeft,
                                                      padding:
                                                          const EdgeInsets.symmetric(
                                                            horizontal:
                                                                AppSpacing.sm,
                                                            vertical:
                                                                AppSpacing.xs +
                                                                AppSpacing.xxs,
                                                          ),
                                                      child: Row(
                                                        mainAxisSize:
                                                            MainAxisSize.min,
                                                        children: [
                                                          Icon(
                                                            Icons
                                                                .library_add_outlined,
                                                            size: 16,
                                                            color: tokens
                                                                .textMuted,
                                                          ),
                                                          const SizedBox(
                                                            width:
                                                                AppSpacing.sm,
                                                          ),
                                                          Text(
                                                            'Bulk Create Stickies',
                                                            style: Theme.of(context)
                                                                .textTheme
                                                                .labelMedium!
                                                                .copyWith(
                                                                  color: tokens
                                                                      .textMuted,
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .w400,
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
                                        ],
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            // Contextual brush settings panel (Figma Draw minimalist pill + Brushes popover).
                            if (showBrushPanel)
                              Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  if (_brushPickerOpen) ...[
                                    UiSurface(
                                      key: const ValueKey(
                                        'brush-picker-popover',
                                      ),
                                      padding: const EdgeInsets.all(
                                        AppSpacing.sm,
                                      ),
                                      color: tokens.panelElevated.withValues(
                                        alpha: 0.98,
                                      ),
                                      borderRadius: BorderRadius.circular(
                                        tokens.controlRadius + 2,
                                      ),
                                      child: SizedBox(
                                        width: 248,
                                        child: ConstrainedBox(
                                          constraints: BoxConstraints(
                                            maxHeight: math.max(
                                              120.0,
                                              math.min(
                                                320.0,
                                                brushContentHeight - 64,
                                              ),
                                            ),
                                          ),
                                          child: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            crossAxisAlignment:
                                                CrossAxisAlignment.stretch,
                                            children: [
                                              Row(
                                                children: [
                                                  Text(
                                                    'Brushes',
                                                    style: Theme.of(context)
                                                        .textTheme
                                                        .labelLarge!
                                                        .copyWith(
                                                          color: tokens.text,
                                                          fontWeight:
                                                              FontWeight.w600,
                                                        ),
                                                  ),
                                                  const Spacer(),
                                                  UiFollowerSafeTooltip(
                                                    message: 'Close brushes',
                                                    child: UiButton(
                                                      onPressed: () => setState(
                                                        () => _brushPickerOpen =
                                                            false,
                                                      ),
                                                      size: UiButtonSize.sm,
                                                      variant:
                                                          UiButtonVariant.ghost,
                                                      semanticsLabel:
                                                          'Close brushes',
                                                      iconOnly: true,
                                                      child: const Padding(
                                                        padding:
                                                            EdgeInsets.symmetric(
                                                              vertical:
                                                                  AppSpacing.xs,
                                                            ),
                                                        child: Icon(
                                                          LucideIcons.x,
                                                          size: 16,
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              const SizedBox(
                                                height: AppSpacing.xxs,
                                              ),
                                              Row(
                                                children: [
                                                  if (brushConfig.brushType ==
                                                      BrushType.eraser)
                                                    Expanded(
                                                      child: UiButton(
                                                        variant: UiButtonVariant
                                                            .outline,
                                                        size: UiButtonSize.sm,
                                                        onPressed: () {
                                                          final nextMode =
                                                              brushConfig
                                                                      .eraserMode ==
                                                                  EraserMode
                                                                      .stroke
                                                              ? EraserMode
                                                                    .segment
                                                              : EraserMode
                                                                    .stroke;
                                                          ref
                                                              .read(
                                                                activeBrushConfigProvider
                                                                    .notifier,
                                                              )
                                                              .setEraserMode(
                                                                nextMode,
                                                              );
                                                        },
                                                        child: Text(
                                                          brushConfig.eraserMode ==
                                                                  EraserMode
                                                                      .stroke
                                                              ? 'Eraser: Stroke'
                                                              : 'Eraser: Partial',
                                                        ),
                                                      ),
                                                    )
                                                  else
                                                    Expanded(
                                                      child: UiButton(
                                                        variant:
                                                            brushConfig
                                                                .smoothCurves
                                                            ? UiButtonVariant
                                                                  .secondary
                                                            : UiButtonVariant
                                                                  .outline,
                                                        size: UiButtonSize.sm,
                                                        onPressed: () => ref
                                                            .read(
                                                              activeBrushConfigProvider
                                                                  .notifier,
                                                            )
                                                            .setSmoothCurves(
                                                              !brushConfig
                                                                  .smoothCurves,
                                                            ),
                                                        child: Text(
                                                          brushConfig
                                                                  .smoothCurves
                                                              ? 'Smooth: ON'
                                                              : 'Smooth: OFF',
                                                        ),
                                                      ),
                                                    ),
                                                ],
                                              ),
                                              const SizedBox(
                                                height: AppSpacing.xs,
                                              ),
                                              Flexible(
                                                child: SingleChildScrollView(
                                                  child: Column(
                                                    mainAxisSize:
                                                        MainAxisSize.min,
                                                    children: BrushType.values.map((
                                                      b,
                                                    ) {
                                                      final isSel =
                                                          brushConfig
                                                              .brushType ==
                                                          b;
                                                      final isEraser =
                                                          b == BrushType.eraser;
                                                      final label =
                                                          b.displayLabel;
                                                      return Padding(
                                                        padding:
                                                            const EdgeInsets.only(
                                                              bottom: AppSpacing
                                                                  .xxs,
                                                            ),
                                                        child: Semantics(
                                                          button: true,
                                                          label:
                                                              'Brush type ${b.name}',
                                                          selected: isSel,
                                                          child: Material(
                                                            color: Colors
                                                                .transparent,
                                                            child: UiPressable(
                                                              borderRadius:
                                                                  BorderRadius.circular(
                                                                    tokens
                                                                        .controlRadius,
                                                                  ),
                                                              onTap: () {
                                                                ref
                                                                    .read(
                                                                      activeBrushConfigProvider
                                                                          .notifier,
                                                                    )
                                                                    .setBrushType(
                                                                      b,
                                                                    );
                                                              },
                                                              child: Container(
                                                                padding: const EdgeInsets.symmetric(
                                                                  horizontal:
                                                                      AppSpacing
                                                                          .sm,
                                                                  vertical:
                                                                      AppSpacing
                                                                          .xs,
                                                                ),
                                                                decoration: BoxDecoration(
                                                                  color: isSel
                                                                      ? tokens
                                                                            .accentSoft
                                                                      : Colors
                                                                            .transparent,
                                                                  borderRadius:
                                                                      BorderRadius.circular(
                                                                        tokens
                                                                            .controlRadius,
                                                                      ),
                                                                  border: Border.all(
                                                                    color: isSel
                                                                        ? (isEraser
                                                                              ? tokens.danger
                                                                              : tokens.accent)
                                                                        : Colors
                                                                              .transparent,
                                                                    width:
                                                                        AppBorder
                                                                            .thin,
                                                                  ),
                                                                ),
                                                                child: Column(
                                                                  crossAxisAlignment:
                                                                      CrossAxisAlignment
                                                                          .start,
                                                                  children: [
                                                                    Row(
                                                                      children: [
                                                                        if (isSel) ...[
                                                                          Icon(
                                                                            Icons.check,
                                                                            size:
                                                                                14,
                                                                            color:
                                                                                isEraser
                                                                                ? tokens.danger
                                                                                : tokens.accent,
                                                                          ),
                                                                          const SizedBox(
                                                                            width:
                                                                                AppSpacing.xxs,
                                                                          ),
                                                                        ],
                                                                        Flexible(
                                                                          child: Text(
                                                                            label,
                                                                            maxLines:
                                                                                1,
                                                                            overflow:
                                                                                TextOverflow.ellipsis,
                                                                            style:
                                                                                Theme.of(
                                                                                  context,
                                                                                ).textTheme.labelMedium!.copyWith(
                                                                                  color: isSel
                                                                                      ? tokens.text
                                                                                      : tokens.textMuted,
                                                                                  fontWeight: isSel
                                                                                      ? FontWeight.w600
                                                                                      : FontWeight.w500,
                                                                                ),
                                                                          ),
                                                                        ),
                                                                      ],
                                                                    ),
                                                                    const SizedBox(
                                                                      height: 4,
                                                                    ),
                                                                    SizedBox(
                                                                      width: double
                                                                          .infinity,
                                                                      height:
                                                                          22,
                                                                      child: CustomPaint(
                                                                        painter: _BrushStrokePreviewPainter(
                                                                          brushType:
                                                                              b,
                                                                          color:
                                                                              isEraser
                                                                              ? tokens.danger
                                                                              : tokens.text,
                                                                          strokeWidth:
                                                                              4.5,
                                                                        ),
                                                                      ),
                                                                    ),
                                                                  ],
                                                                ),
                                                              ),
                                                            ),
                                                          ),
                                                        ),
                                                      );
                                                    }).toList(),
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: AppSpacing.xs),
                                  ],
                                  // Minimalist single-row Figma Draw pill.
                                  UiSurface(
                                    key: const ValueKey('brush-settings-pill'),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: AppSpacing.xs + 2,
                                      vertical: AppSpacing.xxs + 2,
                                    ),
                                    color: tokens.panelElevated.withValues(
                                      alpha: 0.96,
                                    ),
                                    borderRadius: BorderRadius.circular(
                                      tokens.controlRadius + 4,
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        // 1. Color swatch square
                                        UiFollowerSafeTooltip(
                                          message:
                                              brushConfig.brushType ==
                                                  BrushType.eraser
                                              ? 'Color disabled in Eraser mode'
                                              : 'Pick brush color',
                                          child: Semantics(
                                            button: true,
                                            label: 'Pick brush color',
                                            child: UiPressable(
                                              borderRadius:
                                                  BorderRadius.circular(
                                                    AppRadius.control,
                                                  ),
                                              onTap:
                                                  brushConfig.brushType ==
                                                      BrushType.eraser
                                                  ? null
                                                  : () {
                                                      showUiDialog<void>(
                                                        context: context,
                                                        builder: (dialogContext) =>
                                                            ColorPickerDialog(
                                                              dialogContext:
                                                                  dialogContext,
                                                              dialogLabel:
                                                                  'Pick brush color',
                                                              title:
                                                                  'Brush Color',
                                                              currentColor:
                                                                  brushConfig
                                                                      .color,
                                                              onColorChanged:
                                                                  (color) => ref
                                                                      .read(
                                                                        activeBrushConfigProvider
                                                                            .notifier,
                                                                      )
                                                                      .setColor(
                                                                        color,
                                                                      ),
                                                            ),
                                                      );
                                                    },
                                              child: SizedBox(
                                                key: const ValueKey(
                                                  'brush-color-swatch-target',
                                                ),
                                                width: AppControlSize
                                                    .minimumHitTarget,
                                                height: AppControlSize
                                                    .minimumHitTarget,
                                                child: Center(
                                                  child: Opacity(
                                                    opacity:
                                                        brushConfig.brushType ==
                                                            BrushType.eraser
                                                        ? 0.35
                                                        : 1.0,
                                                    child: Container(
                                                      width: 28,
                                                      height: 28,
                                                      decoration: BoxDecoration(
                                                        color:
                                                            brushConfig.color,
                                                        borderRadius:
                                                            BorderRadius.circular(
                                                              AppRadius.control,
                                                            ),
                                                        border: Border.all(
                                                          color: tokens
                                                              .panelBorder,
                                                          width: AppBorder.thin,
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: AppSpacing.xxs),
                                        // 2. Numeric stroke width input
                                        _BrushWidthField(
                                          value: brushConfig.strokeWidth,
                                          onChanged: (width) => ref
                                              .read(
                                                activeBrushConfigProvider
                                                    .notifier,
                                              )
                                              .setStrokeWidth(width),
                                        ),
                                        // 3. Compact horizontal width slider
                                        SizedBox(
                                          width: 112,
                                          height:
                                              AppControlSize.minimumHitTarget,
                                          child: UiSlider(
                                            key: const ValueKey(
                                              'brush-width-slider',
                                            ),
                                            min: minBrushWidth,
                                            max: maxBrushWidth,
                                            value: brushConfig.strokeWidth
                                                .clamp(
                                                  minBrushWidth,
                                                  maxBrushWidth,
                                                )
                                                .toDouble(),
                                            activeColor: tokens.accent,
                                            onChanged: (value) => ref
                                                .read(
                                                  activeBrushConfigProvider
                                                      .notifier,
                                                )
                                                .setStrokeWidth(
                                                  value.roundToDouble(),
                                                ),
                                          ),
                                        ),
                                        const SizedBox(width: AppSpacing.xxs),
                                        // 4. Brush style preview selector button
                                        UiFollowerSafeTooltip(
                                          message:
                                              'Brush style (${brushConfig.brushType.displayLabel})',
                                          child: Semantics(
                                            button: true,
                                            label: 'Brush style selector',
                                            child: UiPressable(
                                              key: const ValueKey(
                                                'brush-style-selector',
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(
                                                    tokens.controlRadius,
                                                  ),
                                              onTap: () => setState(
                                                () => _brushPickerOpen =
                                                    !_brushPickerOpen,
                                              ),
                                              child: Container(
                                                height: AppControlSize
                                                    .minimumHitTarget,
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal:
                                                          AppSpacing.xs + 2,
                                                    ),
                                                decoration: BoxDecoration(
                                                  color: _brushPickerOpen
                                                      ? tokens.accentSoft
                                                      : tokens.panel,
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                        tokens.controlRadius,
                                                      ),
                                                  border: Border.all(
                                                    color: _brushPickerOpen
                                                        ? tokens.accent
                                                        : tokens.panelBorder,
                                                    width: AppBorder.thin,
                                                  ),
                                                ),
                                                child: Row(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    SizedBox(
                                                      key: const ValueKey(
                                                        'brush-stroke-preview',
                                                      ),
                                                      width: 92,
                                                      height: 20,
                                                      child: CustomPaint(
                                                        painter: _BrushStrokePreviewPainter(
                                                          brushType: brushConfig
                                                              .brushType,
                                                          color:
                                                              brushConfig
                                                                      .brushType ==
                                                                  BrushType
                                                                      .eraser
                                                              ? tokens.danger
                                                              : brushConfig
                                                                    .color
                                                                    .withValues(
                                                                      alpha: brushConfig
                                                                          .opacity
                                                                          .clamp(
                                                                            0.3,
                                                                            1.0,
                                                                          ),
                                                                    ),
                                                          strokeWidth:
                                                              brushConfig
                                                                  .strokeWidth
                                                                  .clamp(
                                                                    1.8,
                                                                    7.5,
                                                                  ),
                                                        ),
                                                      ),
                                                    ),
                                                    const SizedBox(
                                                      width: AppSpacing.xxs,
                                                    ),
                                                    Icon(
                                                      _brushPickerOpen
                                                          ? LucideIcons
                                                                .chevronUp
                                                          : Icons
                                                                .keyboard_arrow_down,
                                                      size: 16,
                                                      color: tokens.textMuted,
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            if (showDrawingPaperPanel)
                              _buildDrawingPaperPresetPanel(
                                tokens: tokens,
                                width: math.min(
                                  760.0,
                                  math.max(
                                    0.0,
                                    panelConstraints.maxWidth -
                                        (AppSpacing.md * 2),
                                  ),
                                ),
                              ),
                          ],
                        );

                        final panelContent =
                            hasFlyoutCategory ||
                                showBrushPanel ||
                                showDrawingPaperPanel
                            ? KeyedSubtree(key: panelKey, child: panels)
                            : const SizedBox.shrink(
                                key: ValueKey('canvas-toolbar-flyout-empty'),
                              );
                        final animatedPanels = AnimatedSwitcher(
                          duration: AppMotion.durationFor(
                            context,
                            AppMotion.settle,
                          ),
                          reverseDuration: AppMotion.durationFor(
                            context,
                            AppMotion.settle,
                          ),
                          switchInCurve: AppMotion.settleCurve,
                          switchOutCurve: AppMotion.easeInCurve,
                          layoutBuilder: (currentChild, previousChildren) =>
                              Stack(
                                alignment: Alignment.bottomCenter,
                                clipBehavior: Clip.none,
                                children: [...previousChildren, ?currentChild],
                              ),
                          transitionBuilder: (child, animation) {
                            final scale = Tween<double>(
                              begin: 0.94,
                              end: 1,
                            ).animate(animation);
                            final slide = Tween<Offset>(
                              begin: const Offset(0, 0.06),
                              end: Offset.zero,
                            ).animate(animation);
                            return FadeTransition(
                              opacity: animation,
                              child: SlideTransition(
                                position: slide,
                                child: ScaleTransition(
                                  scale: scale,
                                  alignment: Alignment.bottomCenter,
                                  child: child,
                                ),
                              ),
                            );
                          },
                          child: panelContent,
                        );

                        if (panelConstraints.maxWidth < 760) {
                          final maxPanelWidth = math.max(
                            0.0,
                            panelConstraints.maxWidth - (AppSpacing.md * 2),
                          );
                          if (showBrushPanel) {
                            return SizedBox(
                              width: maxPanelWidth,
                              child: SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                hitTestBehavior: HitTestBehavior.deferToChild,
                                child: animatedPanels,
                              ),
                            );
                          }
                          return ConstrainedBox(
                            constraints: BoxConstraints(
                              maxWidth: maxPanelWidth,
                            ),
                            child: SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              hitTestBehavior: HitTestBehavior.deferToChild,
                              child: animatedPanels,
                            ),
                          );
                        }
                        return animatedPanels;
                      },
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _BrushStrokePreviewPainter extends CustomPainter {
  final BrushType brushType;
  final Color color;
  final double strokeWidth;

  const _BrushStrokePreviewPainter({
    required this.brushType,
    required this.color,
    required this.strokeWidth,
  });

  void _paintTapered(
    Canvas canvas,
    Path path, {
    required double maxWidth,
    required double minWidth,
    required Color paintColor,
    double taperPower = 0.85,
  }) {
    final dotPaint = Paint()
      ..isAntiAlias = true
      ..color = paintColor
      ..style = PaintingStyle.fill;
    for (final metric in path.computeMetrics()) {
      if (metric.length <= 0.0) continue;
      final steps = (metric.length / 0.85).ceil().clamp(64, 220);
      for (int i = 0; i <= steps; i++) {
        final t = i / steps;
        final tangent = metric.getTangentForOffset(metric.length * t);
        if (tangent == null) continue;
        final env = math.pow(math.sin(t * math.pi), taperPower).toDouble();
        final r = math.max(0.4, (minWidth + (maxWidth - minWidth) * env) / 2.0);
        canvas.drawCircle(tangent.position, r, dotPaint);
      }
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(4, size.height * 0.65)
      ..cubicTo(
        size.width * 0.28,
        size.height * 0.12,
        size.width * 0.68,
        size.height * 0.92,
        size.width - 4,
        size.height * 0.35,
      );

    switch (brushType) {
      case BrushType.gPen:
        _paintTapered(
          canvas,
          path,
          maxWidth: math.max(strokeWidth * 1.15, 4.8),
          minWidth: 0.9,
          paintColor: color,
          taperPower: 0.7,
        );
        return;
      case BrushType.maruPen:
        _paintTapered(
          canvas,
          path,
          maxWidth: 2.0,
          minWidth: 0.55,
          paintColor: color,
          taperPower: 0.9,
        );
        return;
      case BrushType.fudeBrush:
        _paintTapered(
          canvas,
          path,
          maxWidth: math.max(strokeWidth * 1.85, 8.2),
          minWidth: 0.65,
          paintColor: color,
          taperPower: 1.2,
        );
        final dryTip = Paint()
          ..color = color.withValues(alpha: 0.45)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0
          ..strokeCap = StrokeCap.round;
        canvas.drawPath(path.shift(const Offset(1.5, 2.0)), dryTip);
        return;
      case BrushType.oilPastel:
        final body = Paint()
          ..color = color.withValues(alpha: 0.72)
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(strokeWidth * 1.35, 6.0)
          ..strokeCap = StrokeCap.round;
        final wax = Paint()
          ..color = color.withValues(alpha: 0.45)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4
          ..strokeCap = StrokeCap.square;
        canvas.drawPath(path, body);
        canvas.drawPath(path.shift(const Offset(0, -1.7)), wax);
        canvas.drawPath(path.shift(const Offset(1.0, 1.9)), wax);
        return;
      case BrushType.watercolor:
        final outer = Paint()
          ..color = color.withValues(alpha: 0.28)
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(strokeWidth * 2.1, 9.5)
          ..strokeCap = StrokeCap.round
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.4);
        final inner = Paint()
          ..color = color.withValues(alpha: 0.34)
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(strokeWidth * 1.15, 5.0)
          ..strokeCap = StrokeCap.round
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.0);
        canvas.drawPath(path, outer);
        canvas.drawPath(path.shift(const Offset(0, 0.8)), inner);
        return;
      case BrushType.screentone:
        final dotPaint = Paint()
          ..color = color.withValues(alpha: 0.9)
          ..style = PaintingStyle.fill;
        for (final metric in path.computeMetrics()) {
          const steps = 22;
          for (int i = 0; i <= steps; i++) {
            final t = i / steps;
            final tangent = metric.getTangentForOffset(metric.length * t);
            if (tangent == null) continue;
            final p = tangent.position;
            canvas.drawCircle(p + const Offset(0, -2.0), 1.0, dotPaint);
            canvas.drawCircle(p + const Offset(1.6, 0), 1.2, dotPaint);
            canvas.drawCircle(p + const Offset(0, 2.0), 1.0, dotPaint);
          }
        }
        return;
      case BrushType.specialPen:
        final main = Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4
          ..strokeCap = StrokeCap.round;
        final accent = Paint()
          ..color = color.withValues(alpha: 0.45)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0
          ..strokeCap = StrokeCap.round;
        canvas.drawPath(path, main);
        canvas.drawPath(path.shift(const Offset(0, -3.0)), accent);
        canvas.drawPath(path.shift(const Offset(0, 3.0)), accent);
        return;
      case BrushType.ink:
      case BrushType.marker:
      case BrushType.airbrush:
      case BrushType.highlighter:
      case BrushType.calligraphy:
      case BrushType.pencil:
      case BrushType.eraser:
        break;
    }

    final effectiveWidth = switch (brushType) {
      BrushType.pencil => math.min(strokeWidth, 2.2),
      BrushType.marker => math.max(strokeWidth, 5.0),
      BrushType.highlighter => math.max(strokeWidth, 6.5),
      BrushType.airbrush => math.max(strokeWidth, 5.5),
      BrushType.calligraphy => math.max(strokeWidth, 4.5),
      BrushType.eraser => math.min(strokeWidth, 3.0),
      _ => strokeWidth,
    };

    final paint = Paint()
      ..color = brushType == BrushType.highlighter
          ? color.withValues(alpha: 0.45)
          : color
      ..style = PaintingStyle.stroke
      ..strokeWidth = effectiveWidth
      ..strokeCap =
          brushType == BrushType.highlighter ||
              brushType == BrushType.calligraphy
          ? StrokeCap.square
          : StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    if (brushType == BrushType.airbrush) {
      paint.maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5);
    }

    if (brushType == BrushType.eraser) {
      final metrics = path.computeMetrics();
      for (final metric in metrics) {
        var dist = 0.0;
        while (dist < metric.length) {
          final next = math.min(dist + 6.0, metric.length);
          canvas.drawPath(metric.extractPath(dist, next), paint);
          dist += 11.0;
        }
      }
      return;
    }

    canvas.drawPath(path, paint);
    if (brushType == BrushType.pencil) {
      final secondary = Paint()
        ..color = color.withValues(alpha: 0.45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..strokeCap = StrokeCap.round;
      canvas.drawPath(path.shift(const Offset(0, 1.5)), secondary);
    }
  }

  @override
  bool shouldRepaint(covariant _BrushStrokePreviewPainter oldDelegate) =>
      oldDelegate.brushType != brushType ||
      oldDelegate.color != color ||
      oldDelegate.strokeWidth != strokeWidth;
}

class _FlyoutToolChip extends StatelessWidget {
  final ToolItem item;
  final bool selected;
  final VoidCallback onTap;
  final Key? itemKey;
  final double minHitHeight;

  const _FlyoutToolChip({
    required this.item,
    required this.selected,
    required this.onTap,
    this.itemKey,
    this.minHitHeight = 32,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final compactLabel = switch (item.tool) {
      CanvasTool.diagramShape => 'Shapes',
      CanvasTool.mermaid => 'Mermaid',
      _ => item.label,
    };
    return Semantics(
      label: item.label,
      button: true,
      onTap: onTap,
      key: itemKey ?? ValueKey('canvas-toolbar-tool-${item.tool.name}'),
      selected: selected,
      child: Material(
        color: Colors.transparent,
        child: UiPressable(
          borderRadius: BorderRadius.circular(tokens.controlRadius),
          onTap: onTap,
          child: ExcludeSemantics(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: minHitHeight),
              child: Center(
                child: Container(
                  height: 32,
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm,
                  ),
                  decoration: BoxDecoration(
                    color: selected ? tokens.accentSoft : Colors.transparent,
                    borderRadius: BorderRadius.circular(tokens.controlRadius),
                    border: Border.all(
                      color: selected ? tokens.panelBorder : Colors.transparent,
                      width: AppBorder.thin,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CanvasToolArtwork(
                        tool: item.tool,
                        size: AppIconSize.compact,
                        iconColor: selected ? tokens.text : tokens.textMuted,
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      Text(
                        compactLabel,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: selected ? tokens.text : tokens.textMuted,
                          fontWeight: selected
                              ? FontWeight.w600
                              : FontWeight.w500,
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
  }
}

class _FlyoutScrollContainer extends StatefulWidget {
  final bool thumbVisibility;
  final Widget child;

  const _FlyoutScrollContainer({
    super.key,
    required this.thumbVisibility,
    required this.child,
  });

  @override
  State<_FlyoutScrollContainer> createState() => _FlyoutScrollContainerState();
}

class _FlyoutScrollContainerState extends State<_FlyoutScrollContainer> {
  final ScrollController _controller = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scrollbar(
      controller: _controller,
      thumbVisibility: widget.thumbVisibility,
      trackVisibility: widget.thumbVisibility,
      thickness: 4,
      radius: const Radius.circular(AppRadius.pill),
      child: SingleChildScrollView(
        key: const ValueKey('canvas-toolbar-flyout-scroll'),
        controller: _controller,
        child: widget.child,
      ),
    );
  }
}

class _HorizontalToolbarClipper extends CustomClipper<Rect> {
  final double topOverflow;

  const _HorizontalToolbarClipper({required this.topOverflow});

  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(0, -topOverflow, size.width, size.height + 6.0);

  @override
  bool shouldReclip(covariant _HorizontalToolbarClipper oldClipper) =>
      oldClipper.topOverflow != topOverflow;
}
