import 'dart:async';
import 'dart:math' as math;
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:varian/app/responsive.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/domain/models/drawing_payload.dart';
import 'package:varian/domain/models/prototype_interaction.dart';
import 'package:varian/features/canvas/domain/canvas_navigation.dart';
import 'package:varian/features/canvas/domain/tool_registry.dart';
import 'package:varian/features/canvas/presentation/widgets/atelier_dock_panels.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_bezel_chrome.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_tool_artwork.dart';
import 'package:varian/features/canvas/presentation/widgets/color_picker_dialog.dart';
import 'package:varian/features/canvas/state/open_document_tabs_provider.dart';
import 'package:varian/features/canvas/state/pinned_tools_provider.dart';
import 'package:varian/features/canvas/state/stacki_preview_provider.dart';
import 'package:varian/features/canvas/presentation/widgets/stacki_insert_palette.dart';
import 'package:varian/features/canvas/presentation/widgets/tool_launcher_popover.dart';
import 'package:varian/features/canvas/presentation/widgets/workspace_studio_switcher.dart';
import 'package:varian/features/canvas/state/tool_provider.dart';
import 'package:varian/features/canvas/state/workspace_studio_provider.dart';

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
    final hasFocus = _focusNode.hasFocus;
    return SizedBox(
      width: 64,
      height: AppControlSize.minimumHitTarget,
      child: Semantics(
        textField: true,
        label: 'Custom brush width',
        hint: 'Enter a width from $minBrushWidth to $maxBrushWidth',
        child: Stack(
          alignment: Alignment.center,
          children: [
            AnimatedContainer(
              key: const ValueKey('custom-brush-width-box'),
              duration: AppMotion.short,
              width: 64,
              height: AppControlSize.compact,
              decoration: BoxDecoration(
                color: tokens.panel,
                borderRadius: BorderRadius.circular(tokens.controlRadius),
                border: Border.all(
                  color: hasFocus ? tokens.accent : tokens.panelBorder,
                  width: hasFocus ? AppBorder.focus : AppBorder.thin,
                ),
              ),
            ),
            Theme(
              data: Theme.of(context).copyWith(
                inputDecorationTheme: const InputDecorationTheme(
                  border: OutlineInputBorder(
                    borderSide: BorderSide.none,
                    gapPadding: 0,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderSide: BorderSide.none,
                    gapPadding: 0,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderSide: BorderSide.none,
                    gapPadding: 0,
                  ),
                  disabledBorder: OutlineInputBorder(
                    borderSide: BorderSide.none,
                    gapPadding: 0,
                  ),
                  errorBorder: OutlineInputBorder(
                    borderSide: BorderSide.none,
                    gapPadding: 0,
                  ),
                  focusedErrorBorder: OutlineInputBorder(
                    borderSide: BorderSide.none,
                    gapPadding: 0,
                  ),
                  filled: false,
                  isDense: true,
                  contentPadding: EdgeInsets.zero,
                ),
              ),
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
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                ],
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: tokens.text,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  height: 1.0,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
                decoration: const InputDecoration(
                  border: OutlineInputBorder(
                    borderSide: BorderSide.none,
                    gapPadding: 0,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderSide: BorderSide.none,
                    gapPadding: 0,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderSide: BorderSide.none,
                    gapPadding: 0,
                  ),
                  disabledBorder: OutlineInputBorder(
                    borderSide: BorderSide.none,
                    gapPadding: 0,
                  ),
                  errorBorder: OutlineInputBorder(
                    borderSide: BorderSide.none,
                    gapPadding: 0,
                  ),
                  focusedErrorBorder: OutlineInputBorder(
                    borderSide: BorderSide.none,
                    gapPadding: 0,
                  ),
                  filled: false,
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(vertical: 19.5),
                ),
                onSubmitted: (_) => _commit(),
                onEditingComplete: _commit,
              ),
            ),
          ],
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
  final ValueChanged<WorkspaceStudioMode>? onStudioModeChanged;
  final VoidCallback? onOpenDrawingStudioPressed;

  /// Opens the design-token (Variables) dialog from the Atelier dock.
  /// Wired by the canvas surface so the dialog inherits the surface's
  /// read-only classification (inspect || collaboration).
  final VoidCallback? onAtelierVariablesPressed;

  /// Receives an Insert-palette tile choice (action enum name) from
  /// the Atelier dock. The surface consumes it via
  /// `atelierInsertRequestProvider` with consume-time vetoes; the
  /// toolbar never dispatches directly.
  final ValueChanged<String>? onAtelierInsertRequested;

  /// Atelier Pages/Components/Selectors panel callbacks (merge plan,
  /// batch 4). All surface-mediated: the toolbar only forwards
  /// intents; the surface owns document state and vetoes.
  final ValueChanged<OpenDocumentTab>? onAtelierOpenDocument;
  final ValueChanged<String>? onAtelierSelectPage;

  /// Creates a new canvas page (merge plan, batch 8): the Pages
  /// panel's `+` forwards here; the surface owns the name prompt,
  /// order allocation, and the inspect/collaboration veto.
  final VoidCallback? onAtelierCreatePage;
  final ValueChanged<String>? onAtelierRenamePage;
  final ValueChanged<String>? onAtelierDuplicatePage;
  final ValueChanged<String>? onAtelierOpenPageSettings;
  final ValueChanged<String>? onAtelierArchivePage;
  final ValueChanged<String>? onAtelierFocusFrame;
  final VoidCallback? onAtelierCreateComponent;
  final ValueChanged<String>? onAtelierEditComponent;
  final ValueChanged<String>? onAtelierEditSelectedComponent;
  final ValueChanged<String>? onAtelierResetSelectedComponentProps;
  final VoidCallback? onAtelierOpenComponentLibrary;
  final ValueChanged<String>? onAtelierInsertComponent;
  final ValueChanged<String>? onAtelierSelectSelector;
  final ValueChanged<String>? onAtelierRenameSelector;
  final ValueChanged<String>? onAtelierApplySelector;

  /// Atelier secondary-panel callbacks (merge plan, batch 5). All
  /// surface-mediated; the toolbar only forwards intents.
  final void Function(String itemId, bool fromDocument)? onAtelierInsertAsset;
  final String atelierProjectId;
  final bool atelierAiEnabled;
  final VoidCallback? onAtelierOpenAiPanel;
  final ValueChanged<String>? onAtelierEditInteractions;
  final void Function(String nodeId, PrototypeTrigger trigger)?
  onAtelierEditInteractionTrigger;
  final void Function(String nodeId, PrototypeInteraction preset)?
  onAtelierQuickAddInteraction;
  final void Function(String nodeId, String interactionId, bool enabled)?
  onAtelierToggleInteractionEnabled;
  final void Function(String nodeId, String interactionId)?
  onAtelierRemoveInteraction;
  final VoidCallback? onAtelierOpenShortcutHelp;
  final ValueChanged<String>? onAtelierFocusIssueNode;
  final VoidCallback? onAtelierOpenStyleSettings;
  final VoidCallback? onAtelierImportHtmlCss;
  final VoidCallback? onAtelierOpenFullLibrary;

  /// Mutation gate for Atelier panels (inspect || collaboration).
  /// Browse/list rows stay available; mutating controls disable.
  final bool atelierPanelReadOnly;

  /// Canvas navigation state for the Pages panel (pages + active).
  final CanvasNavigationState? atelierNavigation;

  /// When set, the toolbar sits flush against the inner edge of the bottom
  /// canvas bezel instead of floating with page padding.
  final double? bezelBottomInset;

  const CanvasToolbar({
    super.key,
    this.aiActive = false,
    this.showCollaborationTools = true,
    this.coveredByCompactPanel = false,
    this.panelTopInset = AppSpacing.md,
    this.bezelBottomInset,
    this.onModel3dPressed,
    this.onBulkStickyPressed,
    this.onDrawingPaperPresetChanged,
    this.onStudioModeChanged,
    this.onOpenDrawingStudioPressed,
    this.onAtelierVariablesPressed,
    this.onAtelierInsertRequested,
    this.onAtelierOpenDocument,
    this.onAtelierSelectPage,
    this.onAtelierCreatePage,
    this.onAtelierRenamePage,
    this.onAtelierDuplicatePage,
    this.onAtelierOpenPageSettings,
    this.onAtelierArchivePage,
    this.onAtelierFocusFrame,
    this.onAtelierCreateComponent,
    this.onAtelierEditComponent,
    this.onAtelierEditSelectedComponent,
    this.onAtelierResetSelectedComponentProps,
    this.onAtelierOpenComponentLibrary,
    this.onAtelierInsertComponent,
    this.onAtelierSelectSelector,
    this.onAtelierRenameSelector,
    this.onAtelierApplySelector,
    this.onAtelierInsertAsset,
    this.atelierProjectId = '',
    this.atelierAiEnabled = false,
    this.onAtelierOpenAiPanel,
    this.onAtelierEditInteractions,
    this.onAtelierEditInteractionTrigger,
    this.onAtelierQuickAddInteraction,
    this.onAtelierToggleInteractionEnabled,
    this.onAtelierRemoveInteraction,
    this.onAtelierOpenShortcutHelp,
    this.onAtelierFocusIssueNode,
    this.onAtelierOpenStyleSettings,
    this.onAtelierImportHtmlCss,
    this.onAtelierOpenFullLibrary,
    this.atelierPanelReadOnly = false,
    this.atelierNavigation,
  });

  @override
  ConsumerState<CanvasToolbar> createState() => _CanvasToolbarState();
}

class _RadialCategorySpec {
  final String id;
  final String label;
  final IconData icon;
  final List<ToolItem> items;
  final bool isAtelierActions;

  const _RadialCategorySpec({
    required this.id,
    required this.label,
    required this.icon,
    required this.items,
    this.isAtelierActions = false,
  });
}

class _CanvasToolbarState extends ConsumerState<CanvasToolbar>
    with TickerProviderStateMixin {
  String? _expandedCategoryId;
  bool _brushPickerOpen = false;
  bool _toolLauncherOpen = false;
  final Object _toolLauncherTapGroup = Object();
  PaperPresetSpec _selectedPaperPreset = PaperPresetSpec.presets.first;
  final LayerLink _dockLink = LayerLink();
  final LayerLink _brushToolLink = LayerLink();
  final Map<String, CanvasTool> _lastGroupTools = {};
  final ScrollController _toolsScrollController = ScrollController();
  bool _canScrollToolsLeft = false;
  bool _canScrollToolsRight = false;
  late final AnimationController _radialCategoryController;
  int _radialCategoryIndex = 0;
  int? _outgoingRadialCategoryIndex;
  int _radialTurnStep = 0;

  @override
  void initState() {
    super.initState();
    _radialCategoryController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 360),
      value: 1.0,
    );
    _toolsScrollController.addListener(_syncToolsScrollState);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _syncToolsScrollState();
    });
  }

  CanvasPage? _activeAtelierPage() {
    final nav = widget.atelierNavigation;
    final activeId = nav?.activePageId;
    if (nav == null || activeId == null) return null;
    for (final page in nav.pages) {
      if (page.id == activeId) return page;
    }
    return null;
  }

  String _activeAtelierPageTitle(CanvasPage? page) {
    if (page == null) return 'Atelier Page';
    if (page.title.trim().isNotEmpty) return page.title.trim();
    if (page.name.trim().isNotEmpty) return page.name.trim();
    return 'Atelier Page';
  }

  @override
  void dispose() {
    _radialCategoryController.dispose();
    _toolsScrollController.removeListener(_syncToolsScrollState);
    _toolsScrollController.dispose();
    super.dispose();
  }

  List<_RadialCategorySpec> _buildRadialCategories({
    required WorkspaceStudioMode studioMode,
    required bool showCollaborationTools,
    List<CanvasTool> pinnedTools = const [],
  }) {
    List<ToolItem> pick(List<CanvasTool> tools) => [
      for (final tool in tools) ?_findToolItem(tool),
    ];

    if (studioMode == WorkspaceStudioMode.atelier) {
      return const [
        _RadialCategorySpec(
          id: 'atelier',
          label: 'Atelier',
          icon: LucideIcons.sparkles,
          items: [],
          isAtelierActions: true,
        ),
      ];
    }

    const defaultQuickBase = <CanvasTool>[
      CanvasTool.frame,
      CanvasTool.rectangle,
      CanvasTool.text,
    ];
    const defaultStockPinned = <CanvasTool>{
      CanvasTool.select,
      CanvasTool.hand,
      CanvasTool.frame,
      CanvasTool.rectangle,
      CanvasTool.arrow,
      CanvasTool.text,
      CanvasTool.stickyNote,
      CanvasTool.image,
      CanvasTool.diagramShape,
      CanvasTool.fileCard,
    };
    final extraPinned = [
      for (final tool in pinnedTools)
        if (!defaultStockPinned.contains(tool) &&
            (showCollaborationTools || tool != CanvasTool.comment))
          tool,
    ];
    final quickCreationSlots = <CanvasTool>[...defaultQuickBase];
    if (extraPinned.isNotEmpty) {
      final customTail = extraPinned.reversed.take(3).toList().reversed;
      var replaceIndex = quickCreationSlots.length - 1;
      for (final custom in customTail) {
        if (!quickCreationSlots.contains(custom) && replaceIndex >= 0) {
          quickCreationSlots[replaceIndex] = custom;
          replaceIndex--;
        }
      }
    }

    final list = <_RadialCategorySpec>[
      if (studioMode == WorkspaceStudioMode.drawing)
        _RadialCategorySpec(
          id: 'draw_primary',
          label: 'Draw',
          icon: LucideIcons.paintbrush,
          items: pick([
            CanvasTool.brush,
            CanvasTool.highlight,
            CanvasTool.pen,
            CanvasTool.eraser,
            CanvasTool.drawingPaper,
          ]),
        ),
      _RadialCategorySpec(
        id: 'quick',
        label: 'Quick',
        icon: LucideIcons.navigation,
        items: pick([
          CanvasTool.select,
          CanvasTool.hand,
          ...quickCreationSlots,
        ]),
      ),
      _RadialCategorySpec(
        id: 'shapes',
        label: 'Shapes',
        icon: LucideIcons.shapes,
        items: pick([
          CanvasTool.rectangle,
          CanvasTool.line,
          CanvasTool.arrow,
          CanvasTool.connector,
          CanvasTool.mindMap,
        ]),
      ),
      _RadialCategorySpec(
        id: 'notes',
        label: 'Notes',
        icon: LucideIcons.stickyNote,
        items: pick([
          CanvasTool.stickyNote,
          CanvasTool.stickyStack,
          CanvasTool.document,
          CanvasTool.codeBlock,
          showCollaborationTools ? CanvasTool.comment : CanvasTool.flipCard,
        ]),
      ),
      _RadialCategorySpec(
        id: 'boards',
        label: 'Boards',
        icon: LucideIcons.table,
        items: pick([
          CanvasTool.todoList,
          CanvasTool.tableGrid,
          CanvasTool.columnContainer,
          CanvasTool.timeline,
          CanvasTool.chart,
        ]),
      ),
      _RadialCategorySpec(
        id: 'media',
        label: 'Media',
        icon: LucideIcons.images,
        items: pick([
          CanvasTool.mermaid,
          CanvasTool.aiFlowNode,
          CanvasTool.fileCard,
          CanvasTool.mapCard,
          showCollaborationTools ? CanvasTool.poll : CanvasTool.component,
        ]),
      ),
      if (studioMode != WorkspaceStudioMode.drawing)
        _RadialCategorySpec(
          id: 'draw',
          label: 'Vector',
          icon: LucideIcons.paintbrush,
          items: pick([
            CanvasTool.brush,
            CanvasTool.highlight,
            CanvasTool.pen,
            CanvasTool.eraser,
            CanvasTool.drawingPaper,
          ]),
        ),
    ];
    return list;
  }

  void _rotateToNextRadialCategory({int delta = 1}) {
    final studioMode = ref.read(workspaceStudioModeProvider);
    final pinnedTools = ref.read(pinnedToolsProvider);
    final categories = _buildRadialCategories(
      studioMode: studioMode,
      showCollaborationTools: widget.showCollaborationTools,
      pinnedTools: pinnedTools,
    );
    if (categories.length <= 1) return;
    final current = _radialCategoryIndex % categories.length;
    final next = (current + delta) % categories.length;
    final normalizedNext = next < 0 ? next + categories.length : next;
    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    setState(() {
      _outgoingRadialCategoryIndex = current;
      _radialCategoryIndex = normalizedNext;
      _radialTurnStep += delta;
      _expandedCategoryId = null;
      _toolLauncherOpen = false;
    });
    if (disableAnimations) {
      _outgoingRadialCategoryIndex = null;
      _radialCategoryController.value = 1.0;
    } else {
      _radialCategoryController
        ..reset()
        ..forward().whenComplete(() {
          if (mounted) {
            setState(() {
              _outgoingRadialCategoryIndex = null;
            });
          }
        });
    }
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

  @override
  void didUpdateWidget(covariant CanvasToolbar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.coveredByCompactPanel && !oldWidget.coveredByCompactPanel) {
      if (_expandedCategoryId != null || _toolLauncherOpen) {
        _expandedCategoryId = null;
        _toolLauncherOpen = false;
      }
      _closeAtelierPanel();
    }
  }

  void _selectStudioMode(WorkspaceStudioMode studioMode) {
    setState(() {
      _expandedCategoryId = null;
      _toolLauncherOpen = false;
      if (studioMode != WorkspaceStudioMode.drawing) {
        _brushPickerOpen = false;
      }
    });
    _closeAtelierPanel();
    if (studioMode != WorkspaceStudioMode.drawing) {
      final activeTool = ref.read(activeToolProvider);
      if (activeTool == CanvasTool.brush ||
          activeTool == CanvasTool.pen ||
          activeTool == CanvasTool.highlight ||
          activeTool == CanvasTool.eraser ||
          activeTool == CanvasTool.drawingPaper ||
          activeTool == CanvasTool.sketchCard ||
          activeTool == CanvasTool.annotate) {
        ref.read(activeToolProvider.notifier).setTool(CanvasTool.select);
      }
    }
    ref.read(workspaceStudioModeProvider.notifier).state = studioMode;
    widget.onStudioModeChanged?.call(studioMode);
  }

  void _toggleToolLauncher() {
    // Merge plan, batch 3: in Atelier mode the fixed '+' opens the
    // Insert panel (no duplicate plus button; generic tool search
    // stays available via F2/Ctrl+E/'/').
    if (ref.read(workspaceStudioModeProvider) == WorkspaceStudioMode.atelier) {
      _toggleAtelierPanel(AtelierPanel.insert);
      return;
    }
    setState(() {
      _expandedCategoryId = null;
      _brushPickerOpen = false;
      _toolLauncherOpen = !_toolLauncherOpen;
    });
    if (_toolLauncherOpen) _closeAtelierPanel();
  }

  void _handleLauncherToolSelected(CanvasTool tool) {
    setState(() => _toolLauncherOpen = false);
    if ((tool == CanvasTool.drawingPaper || tool == CanvasTool.sketchCard) &&
        ref.read(workspaceStudioModeProvider) != WorkspaceStudioMode.drawing) {
      _selectStudioMode(WorkspaceStudioMode.drawing);
      return;
    }
    ref.read(activeToolProvider.notifier).setTool(tool);
    if (tool == CanvasTool.model3d) {
      widget.onModel3dPressed?.call();
    }
  }

  static const List<ToolCategory> _categories = [
    ToolCategory(
      id: 'pointer',
      title: 'Navigation',
      defaultIcon: LucideIcons.navigation,
      items: [
        ToolItem(CanvasTool.select, LucideIcons.navigation, 'Select (V)'),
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
        ToolItem(CanvasTool.arrow, LucideIcons.arrowUpRight, 'Arrow (A)'),
        ToolItem(
          CanvasTool.connector,
          LucideIcons.route,
          'Smart Connector (C)',
        ),
      ],
    ),
    ToolCategory(
      id: 'diagrams',
      title: 'Diagrams',
      defaultIcon: LucideIcons.waypoints,
      items: [
        ToolItem(CanvasTool.mindMap, LucideIcons.waypoints, 'Mind map'),
        ToolItem(CanvasTool.mermaid, LucideIcons.workflow, 'Mermaid source'),
        ToolItem(CanvasTool.aiFlowNode, LucideIcons.sparkles, 'AI Flow'),
        ToolItem(CanvasTool.mathNode, LucideIcons.squareFunction, 'Math'),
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
      defaultIcon: LucideIcons.paintbrush,
      items: [
        ToolItem(
          CanvasTool.drawingPaper,
          LucideIcons.bookOpen,
          'Drawing Paper Studio',
        ),
        ToolItem(
          CanvasTool.brush,
          LucideIcons.paintbrush,
          'Brush / Freehand (B)',
        ),
        ToolItem(
          CanvasTool.highlight,
          LucideIcons.highlighter,
          'Highlighter (Shift+D)',
        ),
        ToolItem(CanvasTool.eraser, LucideIcons.eraser, 'Eraser (E)'),
        ToolItem(CanvasTool.pen, LucideIcons.penTool, 'Vector Pen Tool (P)'),
        ToolItem(CanvasTool.sketchCard, LucideIcons.squarePen, 'Sketch Card'),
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
          LucideIcons.stickyNote,
          'Sticky Note (N)',
        ),
        ToolItem(CanvasTool.stickyStack, LucideIcons.layers, 'Sticky Stack'),
        ToolItem(CanvasTool.document, LucideIcons.fileText, 'Document'),
        ToolItem(CanvasTool.colorSwatch, LucideIcons.palette, 'Color Swatch'),
        ToolItem(CanvasTool.codeBlock, LucideIcons.code, 'Code Block'),
        ToolItem(CanvasTool.flipCard, LucideIcons.flipHorizontal2, 'Flip Card'),
      ],
    ),
    ToolCategory(
      id: 'org',
      title: 'Structure',
      defaultIcon: LucideIcons.table,
      items: [
        ToolItem(CanvasTool.todoList, LucideIcons.listTodo, 'To-do List (X)'),
        ToolItem(CanvasTool.tableGrid, LucideIcons.table, 'Table Matrix (G)'),
        ToolItem(
          CanvasTool.columnContainer,
          LucideIcons.columns3,
          'Column Card (U)',
        ),
        ToolItem(
          CanvasTool.moodboard,
          LucideIcons.galleryVerticalEnd,
          'Moodboard',
        ),
        ToolItem(
          CanvasTool.nestedBoard,
          LucideIcons.folderKanban,
          'Nested Board',
        ),
        ToolItem(CanvasTool.component, LucideIcons.component, 'Component (K)'),
        ToolItem(
          CanvasTool.actionButton,
          LucideIcons.mousePointerClick,
          'Action Button',
        ),
        ToolItem(CanvasTool.matrix2x2, LucideIcons.grid2x2, '2×2 Matrix'),
        ToolItem(CanvasTool.timeline, LucideIcons.chartGantt, 'Timeline'),
      ],
    ),
    ToolCategory(
      id: 'media',
      title: 'Media & Cards',
      defaultIcon: LucideIcons.paperclip,
      items: [
        ToolItem(
          CanvasTool.fileCard,
          LucideIcons.paperclip,
          'Media & Link (I)',
        ),
        ToolItem(CanvasTool.mapCard, LucideIcons.map, 'Map Location'),
      ],
    ),
    ToolCategory(
      id: 'collab',
      title: 'Feedback',
      defaultIcon: LucideIcons.messageSquareText,
      items: [
        ToolItem(
          CanvasTool.comment,
          LucideIcons.messageSquareText,
          'Comment (M)',
        ),
        ToolItem(CanvasTool.poll, LucideIcons.chartColumn, 'Poll'),
        ToolItem(
          CanvasTool.alignmentScale,
          LucideIcons.slidersHorizontal,
          'Alignment Scale',
        ),
        ToolItem(
          CanvasTool.spinnerWheel,
          LucideIcons.refreshCw,
          'Spinner Wheel',
        ),
        ToolItem(
          CanvasTool.laser,
          LucideIcons.wandSparkles,
          'Laser Pointer (Shift+K)',
        ),
      ],
    ),
  ];

  // Single unified category mode for the infinite Canvas workspace.
  // Drawing tools live separately in the full-page Drawing Studio workspace.
  static const List<ToolMode> _modes = [
    ToolMode(
      id: 'canvas',
      title: 'Canvas Tools',
      icon: LucideIcons.layoutGrid,
      categoryIds: [
        'shapes',
        'text',
        'org',
        'diagrams',
        'charts',
        'media',
        'collab',
      ],
      excludedTools: [
        CanvasTool.drawingPaper,
        CanvasTool.sketchCard,
        CanvasTool.brush,
        CanvasTool.highlight,
        CanvasTool.eraser,
        CanvasTool.pen,
        CanvasTool.annotate,
        CanvasTool.laser,
      ],
    ),
  ];

  static const Set<CanvasTool> _legacyShapeTools = {
    CanvasTool.ellipse,
    CanvasTool.diamond,
    CanvasTool.cylinder,
    CanvasTool.parallelogram,
    CanvasTool.diagramShape,
  };

  static const List<_DockToolGroup> _dockGroups = [
    _DockToolGroup(
      modeId: 'canvas',
      categoryId: 'notes',
      title: 'Notes & Cards',
      icon: LucideIcons.fileText,
      defaultTool: CanvasTool.stickyNote,
      tools: [
        CanvasTool.stickyNote,
        CanvasTool.stickyStack,
        CanvasTool.flipCard,
        CanvasTool.comment,
      ],
    ),
    _DockToolGroup(
      modeId: 'canvas',
      categoryId: 'boards',
      title: 'Boards & Planning',
      icon: LucideIcons.table,
      defaultTool: CanvasTool.tableGrid,
      tools: [
        CanvasTool.tableGrid,
        CanvasTool.columnContainer,
        CanvasTool.todoList,
        CanvasTool.matrix2x2,
        CanvasTool.timeline,
        CanvasTool.moodboard,
        CanvasTool.nestedBoard,
      ],
    ),
    _DockToolGroup(
      modeId: 'canvas',
      categoryId: 'diagrams',
      title: 'Diagrams & AI Flow',
      icon: LucideIcons.gitBranch,
      defaultTool: CanvasTool.mindMap,
      tools: [CanvasTool.mindMap, CanvasTool.mermaid, CanvasTool.aiFlowNode],
    ),
    _DockToolGroup(
      modeId: 'canvas',
      categoryId: 'blocks',
      title: 'Blocks & Components',
      icon: LucideIcons.code,
      defaultTool: CanvasTool.document,
      tools: [
        CanvasTool.document,
        CanvasTool.codeBlock,
        CanvasTool.component,
        CanvasTool.actionButton,
        CanvasTool.colorSwatch,
      ],
    ),
    _DockToolGroup(
      modeId: 'canvas',
      categoryId: 'media',
      title: 'Media, Embed & Map',
      icon: LucideIcons.images,
      defaultTool: CanvasTool.fileCard,
      tools: [CanvasTool.fileCard, CanvasTool.mapCard],
    ),
    _DockToolGroup(
      modeId: 'canvas',
      categoryId: 'activities',
      title: 'Interactive Activities',
      icon: LucideIcons.chartColumn,
      defaultTool: CanvasTool.poll,
      tools: [
        CanvasTool.poll,
        CanvasTool.alignmentScale,
        CanvasTool.spinnerWheel,
      ],
    ),
  ];

  String? _paletteCategoryIdFor(
    CanvasTool tool, {
    String? modeId,
    WorkspaceStudioMode studioMode = WorkspaceStudioMode.canvas,
  }) {
    if (studioMode != WorkspaceStudioMode.canvas) return null;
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
    if (tool == CanvasTool.zoom) {
      return const ToolItem(CanvasTool.zoom, LucideIcons.zoomIn, 'Zoom (Z)');
    }
    for (final category in _categories) {
      for (final item in category.items) {
        if (item.tool == tool) return item;
      }
    }
    final descriptor = CanvasToolRegistry.byTool(tool);
    if (descriptor == null) return null;
    final tooltip = descriptor.shortcut == null
        ? descriptor.label
        : '${descriptor.label} (${descriptor.shortcut})';
    return ToolItem(descriptor.tool, descriptor.icon, tooltip);
  }

  ToolCategory? _findFlyoutCategory(String? categoryId) {
    if (categoryId == null) return null;
    for (final group in _dockGroups) {
      if (group.categoryId == categoryId) {
        return ToolCategory(
          id: group.categoryId,
          title: group.title,
          defaultIcon: group.icon,
          items: [
            for (final tool in group.tools)
              if (widget.showCollaborationTools || tool != CanvasTool.comment)
                ?_findToolItem(tool),
          ],
        );
      }
    }
    for (final category in _categories) {
      if (category.id == categoryId) return category;
    }
    return null;
  }

  List<ToolItem> _dockItemsForStudio(
    ToolMode mode, {
    required WorkspaceStudioMode studioMode,
    required CanvasTool activeTool,
    required List<CanvasTool> pinnedTools,
    required bool showCollaborationTools,
  }) {
    if (studioMode == WorkspaceStudioMode.atelier) {
      // Atelier has NO dock creation tools on purpose: the page is built
      // from Insert/Components panels; only pointer tools + permanent Atelier
      // feature buttons stay in the dock.
      return const <ToolItem>[];
    }

    final eligibleTools = {
      for (final descriptor in CanvasToolRegistry.studioToolsFor(
        studioMode,
        includeCollaboration: showCollaborationTools,
      ))
        descriptor.tool,
    };
    final visiblePinned = [
      for (final tool in pinnedTools)
        if (eligibleTools.contains(tool)) tool,
    ];

    final result = <ToolItem>[];
    final emitted = <CanvasTool>{};
    for (final pinnedTool in visiblePinned) {
      var displayTool = pinnedTool;
      if (studioMode == WorkspaceStudioMode.canvas) {
        final group = _dockGroupForTool(pinnedTool, modeId: mode.id);
        if (group != null) {
          final lastTool = _lastGroupTools[group.categoryId];
          if (lastTool != null &&
              lastTool != pinnedTool &&
              group.tools.contains(lastTool) &&
              !visiblePinned.contains(lastTool) &&
              (showCollaborationTools || lastTool != CanvasTool.comment)) {
            displayTool = lastTool;
          }
        }
      }
      if (!emitted.add(displayTool)) continue;
      final item = _findToolItem(displayTool);
      if (item != null) result.add(item);
    }
    return result;
  }

  /// Permanent Atelier feature buttons (merge plan, batch 2): dock
  /// actions that open follower panels above the toolbar (or toggle
  /// existing surfaces). Six permanent slots (batch 8 removed the
  /// creation tools, so they are the only mode items; ≤12 clamp);
  /// the remaining panels (Interactions, Code & attributes, Project
  /// settings, Audit, Help) are reached from the Insert footer.
  static const List<({AtelierPanel panel, IconData icon, String tooltip})>
  _atelierFeatureItems = [
    (panel: AtelierPanel.pages, icon: LucideIcons.files, tooltip: 'Pages'),
    (
      panel: AtelierPanel.components,
      icon: LucideIcons.component,
      tooltip: 'Components',
    ),
    (
      panel: AtelierPanel.selectors,
      icon: LucideIcons.hash,
      tooltip: 'Selectors',
    ),
    (panel: AtelierPanel.assets, icon: LucideIcons.image, tooltip: 'Assets'),
  ];

  /// Atelier dock actions that do not open followers: Navigator toggles
  /// the existing navigator overlay provider; Variables opens the
  /// existing token dialog. Both are permanent slots (counted in the
  /// dock width math like every other item).
  static const List<({String id, IconData icon, String tooltip})>
  _atelierActionItems = [
    (id: 'navigator', icon: LucideIcons.layers, tooltip: 'Navigator'),
    (id: 'variables', icon: LucideIcons.palette, tooltip: 'Variables'),
  ];

  void _closeAtelierPanel() {
    ref.read(atelierPanelProvider.notifier).state = null;
  }

  /// Reveals the Style panel's Base section (merge plan, batch 4):
  /// the Selectors panel's "New selector" lands here because selector
  /// creation goes through the inspector's plan->Apply path, never a
  /// direct style write. Reuses the existing section-focus provider
  /// (Shift+click surface) so the panel scrolls the Base section
  /// into view and expands it.
  void _revealAtelierStylePanel(BuildContext context) {
    final current = ref.read(stackiSectionFocusProvider);
    ref.read(stackiSectionFocusProvider.notifier).state = StackiSectionFocus(
      'Base',
      (current?.seq ?? 0) + 1,
    );
    // Ensure the panel is the active tab (0 = Style) for narrow
    // sheet mode where the tab state lives in the provider.
    ref.read(stackiPanelTabProvider.notifier).state = 0;
  }

  void _toggleAtelierPanel(AtelierPanel panel) {
    setState(() {
      _expandedCategoryId = null;
      _brushPickerOpen = false;
      _toolLauncherOpen = false;
    });
    final current = ref.read(atelierPanelProvider);
    ref.read(atelierPanelProvider.notifier).state = current == panel
        ? null
        : panel;
  }

  void _toggleAtelierNavigator() {
    setState(() {
      _expandedCategoryId = null;
      _brushPickerOpen = false;
      _toolLauncherOpen = false;
    });
    _closeAtelierPanel();
    final notifier = ref.read(stackiNavigatorVisibleProvider.notifier);
    notifier.state = !notifier.state;
  }

  Widget _buildAtelierFeatureButton({
    required String keyId,
    required IconData icon,
    required String tooltip,
    required bool isActive,
    required AppTokens tokens,
    required VoidCallback onTap,
  }) {
    return UiFollowerSafeTooltip(
      message: tooltip,
      preferBelow: false,
      child: Semantics(
        button: true,
        label: tooltip,
        selected: isActive,
        child: Material(
          color: Colors.transparent,
          child: UiPressable(
            borderRadius: BorderRadius.circular(AppRadius.pill),
            onTap: onTap,
            child: SizedBox(
              key: ValueKey(keyId),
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
                            color: tokens.accentForeground.withValues(
                              alpha: 0.16,
                            ),
                            width: AppBorder.thin,
                          )
                        : null,
                  ),
                  child: Icon(
                    icon,
                    size: AppIconSize.regular,
                    color: isActive
                        ? tokens.accentForeground
                        : tokens.textMuted,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _activateTool(ToolItem item, {bool fromFlyout = false}) {
    final targetModeId = _modes.first.id;
    final studioMode = ref.read(workspaceStudioModeProvider);
    final group = _dockGroupForTool(item.tool, modeId: targetModeId);
    final paletteCategoryId = _paletteCategoryIdFor(
      item.tool,
      modeId: targetModeId,
      studioMode: studioMode,
    );

    setState(() {
      _toolLauncherOpen = false;
      if (group != null) _lastGroupTools[group.categoryId] = item.tool;
      _closeAtelierPanel();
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

    _closeAtelierPanel();
    ref.read(activeToolProvider.notifier).setTool(item.tool);
    if (item.tool == CanvasTool.model3d) widget.onModel3dPressed?.call();
  }

  Widget _buildToolButton(
    BuildContext context, {
    required ToolItem item,
    required bool isActive,
    required AppTokens tokens,
  }) {
    final studioMode = ref.watch(workspaceStudioModeProvider);
    final paletteCategoryId = _paletteCategoryIdFor(
      item.tool,
      modeId: _modes.first.id,
      studioMode: studioMode,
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
                                      fontSize: AppTypography.metadataSize,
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
    return KeyedSubtree(
      key: key,
      child: enabled
          ? UiFollowerSafeTooltip(
              message: tooltip,
              preferBelow: false,
              child: button,
            )
          : button,
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(activeToolProvider, (previous, next) {
      final group = _dockGroupForTool(next, modeId: _modes.first.id);
      final groupChanged =
          group != null && _lastGroupTools[group.categoryId] != next;
      if (groupChanged) {
        setState(() {
          _lastGroupTools[group.categoryId] = next;
        });
      }
    });

    final activeTool = ref.watch(activeToolProvider);
    final studioMode = ref.watch(workspaceStudioModeProvider);
    final pinnedTools = ref.watch(pinnedToolsProvider);
    final brushConfig = ref.watch(activeBrushConfigProvider);
    final atelierPanel = ref.watch(atelierPanelProvider);
    final navigatorVisible = ref.watch(stackiNavigatorVisibleProvider);
    final tokens = context.appTokens;

    return TooltipTheme(
      data: TooltipTheme.of(context).copyWith(waitDuration: Duration.zero),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final dockPadding = AppSpacing.xxs * 4;
          final separatorWidth = (AppSpacing.xxs * 2) + AppBorder.thin;
          final canvasInsets = AppResponsive.pagePadding(context);
          final safeBottomInset = MediaQuery.paddingOf(context).bottom;
          final dockedToBezel = widget.bezelBottomInset != null;
          final dockBottomInset =
              (widget.bezelBottomInset ?? canvasInsets.bottom) +
              safeBottomInset;
          final maxDockWidth = math.max(
            0.0,
            constraints.maxWidth - canvasInsets.horizontal,
          );
          final mode = _modes.first;
          final navigationTools = _categories
              .firstWhere((category) => category.id == 'pointer')
              .items;
          final modeItems = _dockItemsForStudio(
            mode,
            studioMode: studioMode,
            activeTool: activeTool,
            pinnedTools: pinnedTools,
            showCollaborationTools: widget.showCollaborationTools,
          );
          final expandedCategory =
              studioMode != WorkspaceStudioMode.canvas ||
                  (!widget.showCollaborationTools &&
                      (_expandedCategoryId == 'collab' ||
                          _expandedCategoryId == 'activities'))
              ? null
              : _findFlyoutCategory(_expandedCategoryId);
          final isAtelier = studioMode == WorkspaceStudioMode.atelier;
          final compactModeSelector =
              constraints.maxWidth < AppBreakpoints.medium;
          final showToolLockButton = !compactModeSelector;
          final launcherTargetCount = showToolLockButton ? 2 : 1;
          final modeGroupWidth = WorkspaceStudioSwitcher.preferredWidth(
            count: WorkspaceStudioMode.values.length,
            compact: compactModeSelector,
          );
          final navigationWidth =
              navigationTools.length * AppControlSize.minimumHitTarget;
          // Atelier feature buttons live INSIDE the scrolling tool
          // viewport (after the creation tools), so the existing width
          // math stays honest at every dock width: they are counted in
          // totalToolCount below instead of in the fixed width.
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
              (isAtelier
                  ? _atelierFeatureItems.length + _atelierActionItems.length
                  : 0);
          final totalToolsWidth =
              (totalToolCount * AppControlSize.minimumHitTarget).toDouble();
          final requestedToolWidth =
              (math.min(totalToolCount, 12) * AppControlSize.minimumHitTarget)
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
          final radialScale = maxDockWidth < 336.0
              ? (maxDockWidth / 336.0).clamp(0.78, 1.0)
              : 1.0;
          final radialWidth = 316.0 * radialScale;
          final radialHeight = 164.0 * radialScale;
          final effectiveDockWidth = dockedToBezel ? radialWidth : dockWidth;
          final effectiveDockHeight = dockedToBezel
              ? radialHeight
              : AppControlSize.minimumHitTarget;
          final effectiveDockLeft =
              (constraints.maxWidth - effectiveDockWidth) / 2;
          final maxToolbarHeight = math.max(
            0.0,
            constraints.maxHeight -
                widget.panelTopInset -
                effectiveDockHeight -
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
          final showLauncherPanel = _toolLauncherOpen && !widget.aiActive;
          // Atelier dock panel (merge plan, batch 2): one follower branch
          // below launcher/flyout precedence; stays usable alongside docked AI.
          final showAtelierPanel = isAtelier && atelierPanel != null;
          final isDrawTool =
              studioMode == WorkspaceStudioMode.drawing &&
              (activeTool == CanvasTool.brush ||
                  activeTool == CanvasTool.pen ||
                  activeTool == CanvasTool.highlight ||
                  activeTool == CanvasTool.eraser);
          final showBrushPanel =
              !showLauncherPanel &&
              !showAtelierPanel &&
              isDrawTool &&
              !widget.aiActive &&
              expandedCategory == null;
          final showDrawingPaperPanel =
              studioMode == WorkspaceStudioMode.drawing &&
              !showLauncherPanel &&
              !showAtelierPanel &&
              activeTool == CanvasTool.drawingPaper &&
              !widget.aiActive &&
              expandedCategory == null;
          final dockLeft = (constraints.maxWidth - dockWidth) / 2;
          final inserting =
              showAtelierPanel && atelierPanel == AtelierPanel.insert;
          final launcherPanelWidth = math.min(
            inserting ? 332.0 : 468.0,
            math.max(
              260.0,
              constraints.maxWidth -
                  canvasInsets.horizontal -
                  (AppSpacing.sm * 2) -
                  (AppBorder.thin * 2),
            ),
          );
          final launcherPanelHeight = inserting
              ? math.min(800.0, math.max(0.0, maxToolbarHeight - AppSpacing.xl))
              : math.min(maxPopoverHeight, 360.0);
          final panelKey = showLauncherPanel
              ? const ValueKey<String>('tool-launcher')
              : hasFlyoutCategory
              ? ValueKey<String>('category-${expandedCategory.id}')
              : showAtelierPanel
              ? ValueKey<String>('atelier-${atelierPanel.name}')
              : showDrawingPaperPanel
              ? const ValueKey<String>('drawing-paper-presets')
              : const ValueKey<String>('brush-settings');

          final dockStack = dockedToBezel
              ? _buildSemicircularRadialDock(
                  context,
                  width: radialWidth,
                  height: radialHeight,
                  scale: radialScale,
                  activeTool: activeTool,
                  studioMode: studioMode,
                  pinnedTools: pinnedTools,
                  brushConfig: brushConfig,
                  atelierPanel: atelierPanel,
                  navigatorVisible: navigatorVisible,
                  tokens: tokens,
                )
              : Stack(
                  clipBehavior: Clip.none,
                  children: [
                    SizedBox(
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
                                  key: const ValueKey(
                                    'canvas-toolbar-scroll-left',
                                  ),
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
                                key: const ValueKey(
                                  'canvas-toolbar-tools-viewport',
                                ),
                                width: toolViewportWidth,
                                height: AppControlSize.minimumHitTarget,
                                child: ClipRect(
                                  clipper: const _HorizontalToolbarClipper(
                                    topOverflow: 28.0,
                                  ),
                                  child: NotificationListener<ScrollMetricsNotification>(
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
                                                            ) &&
                                                        !modeItems.any(
                                                          (m) =>
                                                              m.tool ==
                                                              activeTool,
                                                        )),
                                                tokens: tokens,
                                              ),
                                            if (isAtelier) ...[
                                              _buildSeparator(tokens),
                                              TapRegion(
                                                groupId: _toolLauncherTapGroup,
                                                child: Row(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    for (final feature
                                                        in _atelierFeatureItems)
                                                      _buildAtelierFeatureButton(
                                                        keyId:
                                                            'atelier-dock-${feature.panel.name}',
                                                        icon: feature.icon,
                                                        tooltip:
                                                            feature.tooltip,
                                                        isActive:
                                                            atelierPanel ==
                                                            feature.panel,
                                                        tokens: tokens,
                                                        onTap: () =>
                                                            _toggleAtelierPanel(
                                                              feature.panel,
                                                            ),
                                                      ),
                                                    _buildAtelierFeatureButton(
                                                      keyId:
                                                          'atelier-dock-navigator',
                                                      icon: LucideIcons.layers,
                                                      tooltip: 'Navigator',
                                                      isActive:
                                                          navigatorVisible,
                                                      tokens: tokens,
                                                      onTap:
                                                          _toggleAtelierNavigator,
                                                    ),
                                                    _buildAtelierFeatureButton(
                                                      keyId:
                                                          'atelier-dock-variables',
                                                      icon: LucideIcons.palette,
                                                      tooltip: 'Variables',
                                                      isActive: false,
                                                      tokens: tokens,
                                                      onTap: () {
                                                        setState(() {
                                                          _expandedCategoryId =
                                                              null;
                                                          _brushPickerOpen =
                                                              false;
                                                          _toolLauncherOpen =
                                                              false;
                                                        });
                                                        _closeAtelierPanel();
                                                        widget
                                                            .onAtelierVariablesPressed
                                                            ?.call();
                                                      },
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ],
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
                                                    isToolLockedProvider
                                                        .notifier,
                                                  )
                                                  .state =
                                              !current;
                                        },
                                        child: SizedBox(
                                          key: const ValueKey(
                                            'canvas-toolbar-tool-lock',
                                          ),
                                          width:
                                              AppControlSize.minimumHitTarget,
                                          height:
                                              AppControlSize.minimumHitTarget,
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
                                                    ref.watch(
                                                      isToolLockedProvider,
                                                    )
                                                    ? tokens.accent
                                                    : Colors.transparent,
                                                borderRadius:
                                                    BorderRadius.circular(
                                                      AppRadius.pill,
                                                    ),
                                                border:
                                                    ref.watch(
                                                      isToolLockedProvider,
                                                    )
                                                    ? Border.all(
                                                        color: tokens
                                                            .accentForeground
                                                            .withValues(
                                                              alpha: 0.2,
                                                            ),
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
                                                    ref.watch(
                                                      isToolLockedProvider,
                                                    )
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
                              TapRegion(
                                groupId: _toolLauncherTapGroup,
                                child: UiFollowerSafeTooltip(
                                  message: 'Tools & Search (+)',
                                  preferBelow: false,
                                  child: Semantics(
                                    button: true,
                                    toggled: _toolLauncherOpen,
                                    label: 'Tools & Search (+)',
                                    child: Material(
                                      color: Colors.transparent,
                                      child: UiPressable(
                                        borderRadius: BorderRadius.circular(
                                          AppRadius.pill,
                                        ),
                                        onTap: _toggleToolLauncher,
                                        child: SizedBox(
                                          key: const ValueKey(
                                            'canvas-toolbar-launcher-button',
                                          ),
                                          width:
                                              AppControlSize.minimumHitTarget,
                                          height:
                                              AppControlSize.minimumHitTarget,
                                          child: Center(
                                            child: AnimatedContainer(
                                              duration: AppMotion.durationFor(
                                                context,
                                                AppMotion.hover,
                                              ),
                                              width: AppControlSize.regular,
                                              height: AppControlSize.regular,
                                              decoration: BoxDecoration(
                                                color: _toolLauncherOpen
                                                    ? tokens.accent
                                                    : tokens.accentSoft,
                                                borderRadius:
                                                    BorderRadius.circular(
                                                      AppRadius.pill,
                                                    ),
                                                border: Border.all(
                                                  color: _toolLauncherOpen
                                                      ? tokens.accentForeground
                                                            .withValues(
                                                              alpha: 0.2,
                                                            )
                                                      : tokens.panelBorder,
                                                  width: AppBorder.thin,
                                                ),
                                              ),
                                              child: Icon(
                                                LucideIcons.plus,
                                                size: 19,
                                                color: _toolLauncherOpen
                                                    ? tokens.accentForeground
                                                    : tokens.text,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              _buildSeparator(tokens),
                              WorkspaceStudioSwitcher(
                                selectedMode: studioMode,
                                compact: compactModeSelector,
                                onSelected: _selectStudioMode,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                );

          final revealToolbar = dockedToBezel
              ? CanvasBezelLiquidReveal(
                  key: const ValueKey('canvas-bezel-reveal-bottom-center'),
                  anchor: CanvasBezelEdgeAnchor.bottom,
                  cornerAlignment: Alignment.bottomCenter,
                  silhouetteLabel: 'TOOLS',
                  featureTickCount: 5,
                  hasActiveIndicator: activeTool != CanvasTool.select,
                  revealStyle: CanvasBezelRevealStyle.rotationalWheel,
                  forceExpanded:
                      showLauncherPanel ||
                      hasFlyoutCategory ||
                      showAtelierPanel ||
                      showDrawingPaperPanel,
                  child: Padding(
                    padding: EdgeInsets.only(bottom: dockBottomInset),
                    child: dockStack,
                  ),
                )
              : dockStack;

          return Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: dockedToBezel ? effectiveDockLeft : dockLeft,
                bottom: dockedToBezel ? 0.0 : dockBottomInset,
                width: effectiveDockWidth,
                height:
                    effectiveDockHeight +
                    (dockedToBezel ? dockBottomInset : 0.0),
                child: revealToolbar,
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
                            // Atelier dock panel (merge plan, batch 2):
                            // one follower branch; the feature buttons and
                            // this panel share the launcher TapRegion group
                            // so a single outside tap clears both states.
                            if (showAtelierPanel)
                              TapRegion(
                                groupId: _toolLauncherTapGroup,
                                onTapOutside: (_) {
                                  if (mounted) _closeAtelierPanel();
                                },
                                child: AppFloatingBar(
                                  key: ValueKey(
                                    'atelier-panel-flyout-${atelierPanel.name}',
                                  ),
                                  elevated: true,
                                  padding: const EdgeInsets.all(AppSpacing.sm),
                                  child: ConstrainedBox(
                                    constraints: BoxConstraints(
                                      maxWidth: launcherPanelWidth,
                                      maxHeight: launcherPanelHeight,
                                    ),
                                    child: switch (atelierPanel) {
                                      AtelierPanel.pages => AtelierPagesPanel(
                                        readOnly: widget.atelierPanelReadOnly,
                                        navigation:
                                            widget.atelierNavigation ??
                                            const CanvasNavigationState(),
                                        onCreatePage: () {
                                          _closeAtelierPanel();
                                          widget.onAtelierCreatePage?.call();
                                        },
                                        onOpenDocument: (tab) {
                                          _closeAtelierPanel();
                                          widget.onAtelierOpenDocument?.call(
                                            tab,
                                          );
                                        },
                                        onSelectPage: (pageId) {
                                          _closeAtelierPanel();
                                          widget.onAtelierSelectPage?.call(
                                            pageId,
                                          );
                                        },
                                        onRenamePage: (pageId) {
                                          _closeAtelierPanel();
                                          widget.onAtelierRenamePage?.call(
                                            pageId,
                                          );
                                        },
                                        onDuplicatePage: (pageId) {
                                          _closeAtelierPanel();
                                          widget.onAtelierDuplicatePage?.call(
                                            pageId,
                                          );
                                        },
                                        onOpenPageSettings: (pageId) {
                                          _closeAtelierPanel();
                                          widget.onAtelierOpenPageSettings
                                              ?.call(pageId);
                                        },
                                        onArchivePage: (pageId) {
                                          _closeAtelierPanel();
                                          widget.onAtelierArchivePage?.call(
                                            pageId,
                                          );
                                        },
                                        onFocusFrame: (nodeId) {
                                          _closeAtelierPanel();
                                          widget.onAtelierFocusFrame?.call(
                                            nodeId,
                                          );
                                        },
                                      ),
                                      AtelierPanel.components =>
                                        AtelierComponentsPanel(
                                          readOnly: widget.atelierPanelReadOnly,
                                          onCreateFromSelection: () {
                                            _closeAtelierPanel();
                                            widget.onAtelierCreateComponent
                                                ?.call();
                                          },
                                          onEditMaster: (masterId) {
                                            _closeAtelierPanel();
                                            widget.onAtelierEditComponent?.call(
                                              masterId,
                                            );
                                          },
                                          onOpenLibrary: () {
                                            _closeAtelierPanel();
                                            widget.onAtelierOpenComponentLibrary
                                                ?.call();
                                          },
                                          onInsertMaster: (masterId) {
                                            _closeAtelierPanel();
                                            widget.onAtelierInsertComponent
                                                ?.call(masterId);
                                          },
                                          onEditSelectedComponent:
                                              widget.onAtelierEditSelectedComponent ==
                                                  null
                                              ? null
                                              : (nodeId) {
                                                  _closeAtelierPanel();
                                                  widget
                                                      .onAtelierEditSelectedComponent
                                                      ?.call(nodeId);
                                                },
                                          onResetSelectedComponentProps: widget
                                              .onAtelierResetSelectedComponentProps,
                                        ),
                                      AtelierPanel.selectors =>
                                        AtelierSelectorsPanel(
                                          readOnly: widget.atelierPanelReadOnly,
                                          onSelectSelector: (selector) {
                                            _closeAtelierPanel();
                                            widget.onAtelierSelectSelector
                                                ?.call(selector);
                                          },
                                          onApplySelector:
                                              widget.onAtelierApplySelector ==
                                                  null
                                              ? null
                                              : (selector) {
                                                  _closeAtelierPanel();
                                                  widget.onAtelierApplySelector
                                                      ?.call(selector);
                                                },
                                          onRenameSelector:
                                              widget.onAtelierRenameSelector ==
                                                  null
                                              ? null
                                              : (selector) {
                                                  _closeAtelierPanel();
                                                  widget.onAtelierRenameSelector
                                                      ?.call(selector);
                                                },
                                          onNewSelector: () {
                                            _closeAtelierPanel();
                                            _revealAtelierStylePanel(context);
                                          },
                                        ),
                                      AtelierPanel.assets => AtelierAssetsPanel(
                                        readOnly: widget.atelierPanelReadOnly,
                                        projectId: widget.atelierProjectId,
                                        onInsertAsset: (itemId, fromDoc) {
                                          _closeAtelierPanel();
                                          widget.onAtelierInsertAsset?.call(
                                            itemId,
                                            fromDoc,
                                          );
                                        },
                                        onUpload: () {
                                          _closeAtelierPanel();
                                          // Upload lives in the full
                                          // library dialog (picker +
                                          // progress); open it.
                                          widget.onAtelierOpenFullLibrary
                                              ?.call();
                                        },
                                        onOpenFullLibrary: () {
                                          _closeAtelierPanel();
                                          widget.onAtelierOpenFullLibrary
                                              ?.call();
                                        },
                                      ),
                                      AtelierPanel.interactions =>
                                        AtelierInteractionsPanel(
                                          readOnly: widget.atelierPanelReadOnly,
                                          onEditInteractions: (nodeId) {
                                            _closeAtelierPanel();
                                            widget.onAtelierEditInteractions
                                                ?.call(nodeId);
                                          },
                                          onEditInteractionTrigger:
                                              widget.onAtelierEditInteractionTrigger ==
                                                  null
                                              ? null
                                              : (nodeId, trigger) {
                                                  _closeAtelierPanel();
                                                  widget
                                                      .onAtelierEditInteractionTrigger
                                                      ?.call(nodeId, trigger);
                                                },
                                          onQuickAddInteraction: widget
                                              .onAtelierQuickAddInteraction,
                                          onToggleInteractionEnabled: widget
                                              .onAtelierToggleInteractionEnabled,
                                          onRemoveInteraction:
                                              widget.onAtelierRemoveInteraction,
                                        ),
                                      AtelierPanel.codeAttributes => () {
                                        final activePage = _activeAtelierPage();
                                        return AtelierCodeAttributesPanel(
                                          readOnly: widget.atelierPanelReadOnly,
                                          aiEnabled: widget.atelierAiEnabled,
                                          activePageId: widget
                                              .atelierNavigation
                                              ?.activePageId,
                                          pageTitle: _activeAtelierPageTitle(
                                            activePage,
                                          ),
                                          excludePageFromSearch:
                                              activePage?.excludeFromSearch ??
                                              false,
                                          pageMetaDescription:
                                              activePage?.metaDescription ?? '',
                                          pageSchemaJsonLd:
                                              activePage?.schemaJsonLd ?? '',
                                          pageHeadCode:
                                              activePage?.headCode ?? '',
                                          pageFooterCode:
                                              activePage?.footerCode ?? '',
                                          onOpenAiPanel: () {
                                            _closeAtelierPanel();
                                            widget.onAtelierOpenAiPanel?.call();
                                          },
                                          onInsertCodeBlock: () {
                                            _closeAtelierPanel();
                                            widget.onAtelierInsertRequested
                                                ?.call('addCodeBlock');
                                          },
                                          onOpenStyleSettings: () {
                                            _closeAtelierPanel();
                                            widget.onAtelierOpenStyleSettings
                                                ?.call();
                                          },
                                          onImportHtmlCss:
                                              widget.onAtelierImportHtmlCss ==
                                                  null
                                              ? null
                                              : () {
                                                  _closeAtelierPanel();
                                                  widget.onAtelierImportHtmlCss
                                                      ?.call();
                                                },
                                        );
                                      }(),
                                      AtelierPanel.projectSettings =>
                                        AtelierProjectSettingsPanel(
                                          readOnly: widget.atelierPanelReadOnly,
                                        ),
                                      AtelierPanel.audit => AtelierAuditPanel(
                                        activePage: _activeAtelierPage(),
                                        onFocusNode: (nodeId) {
                                          _closeAtelierPanel();
                                          widget.onAtelierFocusIssueNode?.call(
                                            nodeId,
                                          );
                                        },
                                      ),
                                      AtelierPanel.help => AtelierHelpPanel(
                                        onOpenShortcutHelp: () {
                                          _closeAtelierPanel();
                                          widget.onAtelierOpenShortcutHelp
                                              ?.call();
                                        },
                                      ),
                                      AtelierPanel.insert =>
                                        StackiInsertPalette(
                                          key: const ValueKey(
                                            'atelier-insert-palette',
                                          ),
                                          // Security review (batch 8
                                          // follow-up): fail closed —
                                          // tiles/drag sources disable
                                          // under inspect||collab like
                                          // every sibling panel; the
                                          // surface re-vetoes at
                                          // consume time regardless.
                                          mutationsDisabled:
                                              widget.atelierPanelReadOnly,
                                          autofocusSearch: false,
                                          onAiSection:
                                              widget.atelierAiEnabled &&
                                                  widget.onAtelierOpenAiPanel !=
                                                      null
                                              ? () {
                                                  _closeAtelierPanel();
                                                  widget
                                                      .onAtelierInsertRequested
                                                      ?.call('addSection');
                                                  widget.onAtelierOpenAiPanel
                                                      ?.call();
                                                }
                                              : null,
                                          onInsert: (action) {
                                            _closeAtelierPanel();
                                            widget.onAtelierInsertRequested
                                                ?.call(action.name);
                                          },
                                          onFooterAction: (id) {
                                            for (final panel
                                                in AtelierPanel.values) {
                                              if (panel.name == id) {
                                                ref
                                                        .read(
                                                          atelierPanelProvider
                                                              .notifier,
                                                        )
                                                        .state =
                                                    panel;
                                                break;
                                              }
                                            }
                                          },
                                        ),
                                    },
                                  ),
                                ),
                              ),
                            // Tools & Search floating dock panel.
                            if (showLauncherPanel)
                              TapRegion(
                                groupId: _toolLauncherTapGroup,
                                onTapOutside: (_) {
                                  if (_toolLauncherOpen && mounted) {
                                    setState(() => _toolLauncherOpen = false);
                                  }
                                },
                                child: AppFloatingBar(
                                  key: const ValueKey(
                                    'canvas-toolbar-launcher-flyout',
                                  ),
                                  elevated: true,
                                  padding: const EdgeInsets.all(AppSpacing.sm),
                                  child: CanvasToolLauncherPopover(
                                    embeddedInFloatingDock: true,
                                    studioMode: studioMode,
                                    maxWidth: launcherPanelWidth,
                                    maxHeight: launcherPanelHeight,
                                    showCollaborationTools:
                                        widget.showCollaborationTools,
                                    onClose: () => setState(
                                      () => _toolLauncherOpen = false,
                                    ),
                                    onToolSelected: _handleLauncherToolSelected,
                                  ),
                                ),
                              ),
                            // Category flyout panel.
                            if (!showLauncherPanel && flyoutCategory != null)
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
                                        if (flyoutCategory.id == 'notes' &&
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
                                  ConstrainedBox(
                                    constraints: BoxConstraints(
                                      maxWidth: math.max(
                                        0.0,
                                        constraints.maxWidth -
                                            (AppSpacing.md * 2),
                                      ),
                                    ),
                                    child: UiSurface(
                                      key: const ValueKey(
                                        'brush-settings-pill',
                                      ),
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
                                      child: SingleChildScrollView(
                                        scrollDirection: Axis.horizontal,
                                        hitTestBehavior:
                                            HitTestBehavior.deferToChild,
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
                                                            builder: (dialogContext) => ColorPickerDialog(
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
                                                            brushConfig
                                                                    .brushType ==
                                                                BrushType.eraser
                                                            ? 0.35
                                                            : 1.0,
                                                        child: Container(
                                                          width: 28,
                                                          height: 28,
                                                          decoration: BoxDecoration(
                                                            color: brushConfig
                                                                .color,
                                                            borderRadius:
                                                                BorderRadius.circular(
                                                                  AppRadius
                                                                      .control,
                                                                ),
                                                            border: Border.all(
                                                              color: tokens
                                                                  .panelBorder,
                                                              width: AppBorder
                                                                  .thin,
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                            const SizedBox(
                                              width: AppSpacing.xxs,
                                            ),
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
                                              height: AppControlSize
                                                  .minimumHitTarget,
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
                                            const SizedBox(
                                              width: AppSpacing.xxs,
                                            ),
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
                                                            tokens
                                                                .controlRadius,
                                                          ),
                                                      border: Border.all(
                                                        color: _brushPickerOpen
                                                            ? tokens.accent
                                                            : tokens
                                                                  .panelBorder,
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
                                                              brushType:
                                                                  brushConfig
                                                                      .brushType,
                                                              color:
                                                                  brushConfig
                                                                          .brushType ==
                                                                      BrushType
                                                                          .eraser
                                                                  ? tokens
                                                                        .danger
                                                                  : brushConfig.color.withValues(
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
                                                          color:
                                                              tokens.textMuted,
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                            _buildSeparator(tokens),
                                            // 5. Quick ink swatches
                                            ..._buildQuickInkSwatches(
                                              tokens: tokens,
                                              brushConfig: brushConfig,
                                            ),
                                            _buildSeparator(tokens),
                                            // 6. Opacity preset cycler
                                            _buildDrawOpacityChip(
                                              tokens: tokens,
                                              brushConfig: brushConfig,
                                            ),
                                            const SizedBox(
                                              width: AppSpacing.xxs,
                                            ),
                                            // 7. Auto-Shape Snap toggle
                                            _buildDrawShapeSnapChip(tokens),
                                            if (studioMode ==
                                                    WorkspaceStudioMode
                                                        .drawing &&
                                                widget.onOpenDrawingStudioPressed !=
                                                    null) ...[
                                              const SizedBox(
                                                width: AppSpacing.xxs,
                                              ),
                                              _buildOpenPaperStudioChip(tokens),
                                            ],
                                          ],
                                        ),
                                      ),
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
                                    constraints.maxWidth - (AppSpacing.md * 2),
                                  ),
                                ),
                              ),
                          ],
                        );

                        final panelContent =
                            showLauncherPanel ||
                                hasFlyoutCategory ||
                                showAtelierPanel ||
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

                        if (constraints.maxWidth < 760 &&
                            !showBrushPanel &&
                            !showAtelierPanel) {
                          final maxPanelWidth = math.max(
                            0.0,
                            constraints.maxWidth - (AppSpacing.md * 2),
                          );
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

  List<Widget> _buildQuickInkSwatches({
    required AppTokens tokens,
    required BrushConfig brushConfig,
  }) {
    final swatches = <Color>[
      tokens.text,
      const Color(0xFF2563EB),
      const Color(0xFF10B981),
      const Color(0xFFF59E0B),
      const Color(0xFFEF4444),
    ];
    final eraserActive = brushConfig.brushType == BrushType.eraser;
    return [
      for (var i = 0; i < swatches.length; i++) ...[
        if (i > 0) const SizedBox(width: 4),
        UiFollowerSafeTooltip(
          message: eraserActive ? 'Disabled in Eraser mode' : 'Quick ink color',
          child: Semantics(
            button: true,
            label: 'Quick ink swatch ${i + 1}',
            selected:
                !eraserActive &&
                brushConfig.color.toARGB32() == swatches[i].toARGB32(),
            child: UiPressable(
              key: ValueKey('brush-quick-swatch-$i'),
              borderRadius: BorderRadius.circular(AppRadius.pill),
              onTap: eraserActive
                  ? null
                  : () => ref
                        .read(activeBrushConfigProvider.notifier)
                        .setColor(swatches[i]),
              child: Padding(
                padding: const EdgeInsets.all(3),
                child: AnimatedContainer(
                  duration: AppMotion.short,
                  width: 16,
                  height: 16,
                  decoration: BoxDecoration(
                    color: swatches[i].withValues(
                      alpha: eraserActive ? 0.35 : 1.0,
                    ),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color:
                          !eraserActive &&
                              brushConfig.color.toARGB32() ==
                                  swatches[i].toARGB32()
                          ? tokens.accent
                          : tokens.panelBorder,
                      width:
                          !eraserActive &&
                              brushConfig.color.toARGB32() ==
                                  swatches[i].toARGB32()
                          ? 2.0
                          : AppBorder.thin,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    ];
  }

  Widget _buildDrawOpacityChip({
    required AppTokens tokens,
    required BrushConfig brushConfig,
  }) {
    const levels = <double>[1.0, 0.75, 0.45, 0.25];
    final pct = (brushConfig.opacity * 100).round();
    return UiFollowerSafeTooltip(
      message: 'Cycle stroke opacity ($pct%)',
      child: Semantics(
        button: true,
        label: 'Stroke opacity $pct percent',
        child: UiPressable(
          key: const ValueKey('brush-opacity-toggle'),
          borderRadius: BorderRadius.circular(tokens.controlRadius),
          onTap: () {
            var idx = levels.indexWhere(
              (v) => (v - brushConfig.opacity).abs() < 0.08,
            );
            if (idx < 0) idx = 0;
            final next = levels[(idx + 1) % levels.length];
            ref.read(activeBrushConfigProvider.notifier).setOpacity(next);
          },
          child: Container(
            height: 28,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: brushConfig.opacity < 0.99
                  ? tokens.accentSoft
                  : tokens.panel,
              borderRadius: BorderRadius.circular(tokens.controlRadius),
              border: Border.all(
                color: brushConfig.opacity < 0.99
                    ? tokens.accent
                    : tokens.panelBorder,
                width: AppBorder.thin,
              ),
            ),
            child: Text(
              '$pct%',
              style: TextStyle(
                color: brushConfig.opacity < 0.99
                    ? tokens.accent
                    : tokens.textMuted,
                fontSize: AppTypography.metadataSize,
                fontWeight: FontWeight.w600,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDrawShapeSnapChip(AppTokens tokens) {
    final autoSnap = ref.watch(drawAutoSnapShapeProvider);
    return UiFollowerSafeTooltip(
      message: autoSnap
          ? 'Auto-Shape Snap ON (lines, circles, boxes)'
          : 'Auto-Shape Snap OFF (raw freehand)',
      child: Semantics(
        button: true,
        selected: autoSnap,
        label: 'Auto-Shape Snap',
        child: UiPressable(
          key: const ValueKey('brush-shape-snap-toggle'),
          borderRadius: BorderRadius.circular(tokens.controlRadius),
          onTap: () =>
              ref.read(drawAutoSnapShapeProvider.notifier).state = !autoSnap,
          child: Container(
            height: 28,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
            decoration: BoxDecoration(
              color: autoSnap ? tokens.accentSoft : tokens.panel,
              borderRadius: BorderRadius.circular(tokens.controlRadius),
              border: Border.all(
                color: autoSnap ? tokens.accent : tokens.panelBorder,
                width: AppBorder.thin,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  LucideIcons.wandSparkles,
                  size: 13,
                  color: autoSnap ? tokens.accent : tokens.textMuted,
                ),
                const SizedBox(width: 4),
                Text(
                  'Snap',
                  style: TextStyle(
                    color: autoSnap ? tokens.text : tokens.textMuted,
                    fontSize: AppTypography.metadataSize,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildOpenPaperStudioChip(AppTokens tokens) {
    return UiFollowerSafeTooltip(
      message: 'Open layered raster Paper Studio',
      child: Semantics(
        button: true,
        label: 'Open Paper Studio',
        child: UiPressable(
          key: const ValueKey('draw-open-paper-studio'),
          borderRadius: BorderRadius.circular(tokens.controlRadius),
          onTap: widget.onOpenDrawingStudioPressed,
          child: Container(
            height: 28,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs + 2),
            decoration: BoxDecoration(
              color: tokens.panel,
              borderRadius: BorderRadius.circular(tokens.controlRadius),
              border: Border.all(
                color: tokens.panelBorder,
                width: AppBorder.thin,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(LucideIcons.penLine, size: 13, color: tokens.accent),
                const SizedBox(width: 4),
                Text(
                  'Paper Studio',
                  style: TextStyle(
                    color: tokens.text,
                    fontSize: AppTypography.metadataSize,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSemicircularRadialDock(
    BuildContext context, {
    required double width,
    required double height,
    required double scale,
    required CanvasTool activeTool,
    required WorkspaceStudioMode studioMode,
    required List<CanvasTool> pinnedTools,
    required BrushConfig brushConfig,
    required AtelierPanel? atelierPanel,
    required bool navigatorVisible,
    required AppTokens tokens,
  }) {
    final palette = CanvasBezelPalette.of(context);
    final categories = _buildRadialCategories(
      studioMode: studioMode,
      showCollaborationTools: widget.showCollaborationTools,
      pinnedTools: pinnedTools,
    );
    final activeCatIndex = categories.isEmpty
        ? 0
        : _radialCategoryIndex % categories.length;
    final currentCategory = categories[activeCatIndex];
    final outgoingCategory =
        (_outgoingRadialCategoryIndex != null &&
            _outgoingRadialCategoryIndex! < categories.length &&
            _outgoingRadialCategoryIndex! != activeCatIndex)
        ? categories[_outgoingRadialCategoryIndex!]
        : null;

    final cx = width / 2;
    final cy = height - 26.0 * scale;
    final rMain = 70.0 * scale;
    final bandThickness = 48.0 * scale;
    final rOrbit = 116.0 * scale;

    const toolAngles = <double>[
      0.93 * math.pi,
      0.715 * math.pi,
      0.50 * math.pi,
      0.285 * math.pi,
      0.07 * math.pi,
    ];

    const orbitAngles = <double>[
      0.955 * math.pi,
      0.826 * math.pi,
      0.697 * math.pi,
      0.568 * math.pi,
      0.432 * math.pi,
      0.303 * math.pi,
      0.174 * math.pi,
      0.045 * math.pi,
    ];

    final quickSwatches = <({Color color, String label})>[
      (color: tokens.text, label: 'Primary ink swatch'),
      (color: tokens.accent, label: 'Accent ink swatch'),
      (color: tokens.success, label: 'Emerald ink swatch'),
    ];
    final isLocked = ref.watch(isToolLockedProvider);

    Widget buildCategoryToolSlice(
      _RadialCategorySpec category, {
      required double angleOffset,
      required bool interactive,
    }) {
      if (category.isAtelierActions) {
        final atelierArchActions =
            <
              ({
                String keyId,
                IconData icon,
                String tooltip,
                bool isActive,
                VoidCallback onTap,
              })
            >[
              for (final feature in _atelierFeatureItems)
                (
                  keyId: 'atelier-dock-${feature.panel.name}',
                  icon: feature.icon,
                  tooltip: feature.tooltip,
                  isActive: atelierPanel == feature.panel,
                  onTap: () => _toggleAtelierPanel(feature.panel),
                ),
              (
                keyId: 'atelier-dock-navigator',
                icon: LucideIcons.layers,
                tooltip: 'Navigator',
                isActive: navigatorVisible,
                onTap: _toggleAtelierNavigator,
              ),
            ];
        return IgnorePointer(
          ignoring: !interactive,
          child: TapRegion(
            groupId: _toolLauncherTapGroup,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                for (
                  var i = 0;
                  i < atelierArchActions.length && i < toolAngles.length;
                  i++
                )
                  () {
                    final action = atelierArchActions[i];
                    final angle = toolAngles[i] + angleOffset;
                    final px = cx + rMain * math.cos(angle);
                    final py = cy - rMain * math.sin(angle);
                    const hitSize = AppControlSize.minimumHitTarget;
                    final visualSize = 38.0 * scale;
                    return Positioned(
                      left: px - hitSize / 2,
                      top: py - hitSize / 2,
                      width: hitSize,
                      height: hitSize,
                      child: _buildRadialButtonCircle(
                        context,
                        key: interactive ? ValueKey(action.keyId) : null,
                        visualSize: visualSize,
                        tooltip: action.tooltip,
                        selected: action.isActive,
                        fill: action.isActive
                            ? tokens.accent
                            : Colors.transparent,
                        borderColor: action.isActive
                            ? tokens.accentForeground.withValues(alpha: 0.16)
                            : null,
                        tokens: tokens,
                        onTap: action.onTap,
                        child: Icon(
                          action.icon,
                          size: AppIconSize.regular,
                          color: action.isActive
                              ? tokens.accentForeground
                              : tokens.text,
                        ),
                      ),
                    );
                  }(),
              ],
            ),
          ),
        );
      }

      return IgnorePointer(
        ignoring: !interactive,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            for (
              var i = 0;
              i < category.items.length && i < toolAngles.length;
              i++
            )
              () {
                final item = category.items[i];
                final angle = toolAngles[i] + angleOffset;
                final px = cx + rMain * math.cos(angle);
                final py = cy - rMain * math.sin(angle);
                final isSelected = activeTool == item.tool;
                const hitSize = AppControlSize.minimumHitTarget;
                final visualSize = 38.0 * scale;
                return Positioned(
                  left: px - hitSize / 2,
                  top: py - hitSize / 2,
                  width: hitSize,
                  height: hitSize,
                  child: _buildRadialButtonCircle(
                    context,
                    key: interactive
                        ? ValueKey('canvas-toolbar-tool-${item.tool.name}')
                        : null,
                    visualSize: visualSize,
                    tooltip: item.label,
                    selected: isSelected,
                    fill: isSelected ? tokens.accent : Colors.transparent,
                    borderColor: isSelected
                        ? tokens.accentForeground.withValues(alpha: 0.16)
                        : null,
                    tokens: tokens,
                    onTap: () => _activateTool(item),
                    child: CanvasToolArtwork.usesClassicIcon(item.tool)
                        ? CanvasToolArtwork(
                            tool: item.tool,
                            size: AppIconSize.regular,
                            iconColor: isSelected
                                ? tokens.accentForeground
                                : tokens.text,
                          )
                        : _ToolbarToolArtwork(
                            tool: item.tool,
                            isSelected: isSelected,
                          ),
                  ),
                );
              }(),
          ],
        ),
      );
    }

    Positioned placeOrbitWidget({
      required int index,
      required double hitSize,
      required Widget child,
    }) {
      final angle = orbitAngles[index];
      final px = cx + rOrbit * math.cos(angle);
      final py = cy - rOrbit * math.sin(angle);
      return Positioned(
        left: px - hitSize / 2,
        top: py - hitSize / 2,
        width: hitSize,
        height: hitSize,
        child: child,
      );
    }

    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;

    return SizedBox(
      key: const ValueKey('canvas-toolbar-sidebar-scroll'),
      width: width,
      height: height,
      child: CompositedTransformTarget(
        link: _dockLink,
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.bottomCenter,
          children: [
            // Seamless concave cradle fillets anchored into the bottom bezel.
            Positioned(
              left: cx - (rMain + bandThickness * 0.5) - 13.0 * scale,
              bottom: 0,
              child: const CanvasBezelDockCradleWing(isLeft: true),
            ),
            Positioned(
              left: cx + (rMain + bandThickness * 0.5) - 3.0 * scale,
              bottom: 0,
              child: const CanvasBezelDockCradleWing(isLeft: false),
            ),
            // Semicircular outer satellite halo + thick rounded horseshoe arch.
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  painter: _RadialSemicirclePainter(
                    center: Offset(cx, cy),
                    radius: rMain,
                    bandThickness: bandThickness,
                    surfaceColor: tokens.panel,
                    borderColor: palette.innerBorder,
                    shadowColor: tokens.raisedShadow,
                    bezelBaseColor: palette.bezelFill,
                  ),
                ),
              ),
            ),
            // Rotating category tools on the semicircular horseshoe arch (no fade-out).
            Positioned.fill(
              child: ClipRect(
                clipper: _RadialHorizonClipper(horizonY: cy + 28.0 * scale),
                child: AnimatedBuilder(
                  animation: _radialCategoryController,
                  builder: (context, _) {
                    final rawT = disableAnimations
                        ? 1.0
                        : _radialCategoryController.value;
                    final t = AppMotion.smoothCurve.transform(rawT);
                    final deltaSign = _radialTurnStep < 0 ? -1.0 : 1.0;
                    final incomingOffset = (1.0 - t) * math.pi * deltaSign;
                    final outgoingOffset = -t * math.pi * deltaSign;
                    return Stack(
                      clipBehavior: Clip.none,
                      children: [
                        if (outgoingCategory != null && rawT < 1.0)
                          buildCategoryToolSlice(
                            outgoingCategory,
                            angleOffset: outgoingOffset,
                            interactive: false,
                          ),
                        buildCategoryToolSlice(
                          currentCategory,
                          angleOffset: incomingOffset,
                          interactive: true,
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
            // Outer satellites 0..3: Atelier pointer & Variables orbs, or Color Wheel + Ink Swatches.
            if (studioMode == WorkspaceStudioMode.atelier) ...[
              for (var p = 0; p < 2; p++)
                placeOrbitWidget(
                  index: p,
                  hitSize: AppControlSize.minimumHitTarget,
                  child: () {
                    final toolItem = _findToolItem(
                      p == 0 ? CanvasTool.select : CanvasTool.hand,
                    )!;
                    final isSelected = activeTool == toolItem.tool;
                    return _buildRadialButtonCircle(
                      context,
                      key: ValueKey(
                        'canvas-toolbar-tool-${toolItem.tool.name}',
                      ),
                      visualSize: 34.0 * scale,
                      tooltip: toolItem.label,
                      selected: isSelected,
                      fill: isSelected ? tokens.accent : tokens.panelElevated,
                      borderColor: isSelected
                          ? tokens.accentForeground.withValues(alpha: 0.2)
                          : tokens.panelBorder,
                      shadowColor: tokens.raisedShadow,
                      tokens: tokens,
                      onTap: () => _activateTool(toolItem),
                      child: CanvasToolArtwork(
                        tool: toolItem.tool,
                        size: AppIconSize.regular,
                        iconColor: isSelected
                            ? tokens.accentForeground
                            : tokens.text,
                      ),
                    );
                  }(),
                ),
              placeOrbitWidget(
                index: 2,
                hitSize: AppControlSize.minimumHitTarget,
                child: _buildRadialButtonCircle(
                  context,
                  key: const ValueKey('atelier-dock-variables'),
                  visualSize: 34.0 * scale,
                  tooltip: 'Variables',
                  fill: tokens.panelElevated,
                  borderColor: tokens.panelBorder,
                  shadowColor: tokens.raisedShadow,
                  tokens: tokens,
                  onTap: () {
                    setState(() {
                      _expandedCategoryId = null;
                      _brushPickerOpen = false;
                      _toolLauncherOpen = false;
                    });
                    _closeAtelierPanel();
                    widget.onAtelierVariablesPressed?.call();
                  },
                  child: Icon(
                    LucideIcons.palette,
                    size: 16.0 * scale,
                    color: tokens.text,
                  ),
                ),
              ),
              placeOrbitWidget(
                index: 3,
                hitSize: AppControlSize.minimumHitTarget,
                child: Builder(
                  builder: (orbContext) => _buildRadialButtonCircle(
                    orbContext,
                    key: const ValueKey('canvas-toolbar-radial-color-wheel'),
                    visualSize: 34.0 * scale,
                    tooltip: 'Brush & Ink Color',
                    fill: tokens.panelElevated,
                    borderColor: tokens.panelBorder,
                    shadowColor: tokens.raisedShadow,
                    tokens: tokens,
                    onTap: () {
                      showUiDialog<void>(
                        context: orbContext,
                        anchorContext: orbContext,
                        dockEdge: UiDialogDockEdge.bottomCenter,
                        builder: (dialogContext) => ColorPickerDialog(
                          dialogContext: dialogContext,
                          dialogLabel: 'Pick brush color',
                          title: 'Ink & Brush Color',
                          currentColor: brushConfig.color,
                          onColorChanged: (color) => ref
                              .read(activeBrushConfigProvider.notifier)
                              .setColor(color),
                        ),
                      );
                    },
                    child: CustomPaint(
                      size: Size.square(22.0 * scale),
                      painter: _RadialColorWheelPainter(
                        activeColor: brushConfig.color,
                        centerHoleColor: tokens.panelElevated,
                      ),
                    ),
                  ),
                ),
              ),
            ] else ...[
              // Outer satellite 0: Color wheel opens anchored brush ColorPickerDialog.
              placeOrbitWidget(
                index: 0,
                hitSize: AppControlSize.minimumHitTarget,
                child: Builder(
                  builder: (orbContext) => _buildRadialButtonCircle(
                    orbContext,
                    key: const ValueKey('canvas-toolbar-radial-color-wheel'),
                    visualSize: 34.0 * scale,
                    tooltip: 'Brush & Ink Color',
                    fill: tokens.panelElevated,
                    borderColor: tokens.panelBorder,
                    shadowColor: tokens.raisedShadow,
                    tokens: tokens,
                    onTap: () {
                      showUiDialog<void>(
                        context: orbContext,
                        anchorContext: orbContext,
                        dockEdge: UiDialogDockEdge.bottomCenter,
                        builder: (dialogContext) => ColorPickerDialog(
                          dialogContext: dialogContext,
                          dialogLabel: 'Pick brush color',
                          title: 'Ink & Brush Color',
                          currentColor: brushConfig.color,
                          onColorChanged: (color) => ref
                              .read(activeBrushConfigProvider.notifier)
                              .setColor(color),
                        ),
                      );
                    },
                    child: CustomPaint(
                      size: Size.square(22.0 * scale),
                      painter: _RadialColorWheelPainter(
                        activeColor: brushConfig.color,
                        centerHoleColor: tokens.panelElevated,
                      ),
                    ),
                  ),
                ),
              ),
              // Outer satellites 1..3: Theme-token quick color swatches.
              for (var s = 0; s < quickSwatches.length; s++)
                placeOrbitWidget(
                  index: s + 1,
                  hitSize: AppControlSize.minimumHitTarget,
                  child: () {
                    final swatch = quickSwatches[s];
                    final isCurrent =
                        brushConfig.color.toARGB32() == swatch.color.toARGB32();
                    return _buildRadialButtonCircle(
                      context,
                      key: ValueKey('canvas-toolbar-radial-swatch-$s'),
                      visualSize: 34.0 * scale,
                      tooltip: swatch.label,
                      selected: isCurrent,
                      fill: tokens.panelElevated,
                      borderColor: isCurrent
                          ? tokens.warning
                          : tokens.panelBorder,
                      borderWidth: isCurrent ? 2.0 : AppBorder.thin,
                      shadowColor: tokens.raisedShadow,
                      tokens: tokens,
                      onTap: () => ref
                          .read(activeBrushConfigProvider.notifier)
                          .setColor(swatch.color),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: swatch.color,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: tokens.panelBorder,
                            width: AppBorder.thin,
                          ),
                        ),
                        child: SizedBox.square(dimension: 18.0 * scale),
                      ),
                    );
                  }(),
                ),
            ],
            // Outer satellite 4: Compact Studio Switcher orb.
            placeOrbitWidget(
              index: 4,
              hitSize: AppControlSize.minimumHitTarget,
              child: Container(
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: tokens.panelElevated,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: tokens.panelBorder,
                    width: AppBorder.thin,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: tokens.raisedShadow.withValues(alpha: 0.14),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                width: 34.0 * scale,
                height: 34.0 * scale,
                child: Semantics(
                  container: true,
                  explicitChildNodes: true,
                  label: '${studioMode.title} studio',
                  child: WorkspaceStudioSwitcher(
                    selectedMode: studioMode,
                    compact: true,
                    onSelected: _selectStudioMode,
                  ),
                ),
              ),
            ),
            // Outer satellite 5: Tool Lock (Q) orb.
            placeOrbitWidget(
              index: 5,
              hitSize: AppControlSize.minimumHitTarget,
              child: _buildRadialButtonCircle(
                context,
                key: const ValueKey('canvas-toolbar-tool-lock'),
                visualSize: 34.0 * scale,
                tooltip: isLocked
                    ? 'Unlock Tool (Q) - Auto-return to Select'
                    : 'Lock Active Tool (Q) - Keep drawing multiple',
                selected: isLocked,
                fill: isLocked ? tokens.accent : tokens.panelElevated,
                borderColor: isLocked
                    ? tokens.accentForeground.withValues(alpha: 0.2)
                    : tokens.panelBorder,
                shadowColor: tokens.raisedShadow,
                tokens: tokens,
                onTap: () {
                  ref.read(isToolLockedProvider.notifier).state = !isLocked;
                },
                child: Icon(
                  isLocked ? LucideIcons.lock : LucideIcons.lockOpen,
                  size: 16.0 * scale,
                  color: isLocked ? tokens.accentForeground : tokens.text,
                ),
              ),
            ),
            // Outer satellite 6: All Tools Launcher grid orb.
            placeOrbitWidget(
              index: 6,
              hitSize: AppControlSize.minimumHitTarget,
              child: TapRegion(
                groupId: _toolLauncherTapGroup,
                child: _buildRadialButtonCircle(
                  context,
                  key: const ValueKey('canvas-toolbar-launcher-button'),
                  visualSize: 34.0 * scale,
                  tooltip: 'Tools & Search (+)',
                  selected: _toolLauncherOpen,
                  fill: _toolLauncherOpen
                      ? tokens.accent
                      : tokens.panelElevated,
                  borderColor: _toolLauncherOpen
                      ? tokens.accentForeground.withValues(alpha: 0.2)
                      : tokens.panelBorder,
                  shadowColor: tokens.raisedShadow,
                  tokens: tokens,
                  onTap: _toggleToolLauncher,
                  child: Icon(
                    LucideIcons.layoutGrid,
                    size: 16.0 * scale,
                    color: _toolLauncherOpen
                        ? tokens.accentForeground
                        : tokens.text,
                  ),
                ),
              ),
            ),
            // Outer satellite 7: Next Category chevron rotator orb (>).
            placeOrbitWidget(
              index: 7,
              hitSize: AppControlSize.minimumHitTarget,
              child: _buildRadialButtonCircle(
                context,
                key: const ValueKey('canvas-toolbar-radial-next-category'),
                visualSize: 34.0 * scale,
                tooltip: 'Rotate Tool Category',
                fill: tokens.panelElevated,
                borderColor: tokens.panelBorder,
                shadowColor: tokens.raisedShadow,
                tokens: tokens,
                onTap: () => _rotateToNextRadialCategory(delta: 1),
                child: Icon(
                  LucideIcons.chevronRight,
                  size: 17.0 * scale,
                  color: tokens.text,
                ),
              ),
            ),
            // Center clickable Category Hub medallion.
            Positioned(
              left: cx - 26.0 * scale,
              top: cy - 26.0 * scale,
              width: 52.0 * scale,
              height: 52.0 * scale,
              child: UiFollowerSafeTooltip(
                message: 'Category: ${currentCategory.label} (tap to rotate)',
                preferBelow: false,
                child: Semantics(
                  button: true,
                  label: 'Tool category ${currentCategory.label}',
                  child: Material(
                    color: Colors.transparent,
                    child: UiPressable(
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                      onTap: () => _rotateToNextRadialCategory(delta: 1),
                      child: DecoratedBox(
                        key: const ValueKey(
                          'canvas-toolbar-center-category-hub',
                        ),
                        decoration: BoxDecoration(
                          color: tokens.panel,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: palette.innerBorder,
                            width: AppBorder.thin,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: tokens.raisedShadow.withValues(
                                alpha: 0.16,
                              ),
                              blurRadius: 12,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            AnimatedRotation(
                              turns: _radialTurnStep * 0.25,
                              duration: AppMotion.durationFor(
                                context,
                                AppMotion.smooth,
                              ),
                              curve: AppMotion.smoothCurve,
                              child: Icon(
                                currentCategory.icon,
                                size: 17.0 * scale,
                                color: tokens.accent,
                              ),
                            ),
                            SizedBox(height: 1.5 * scale),
                            Text(
                              currentCategory.label.toUpperCase(),
                              maxLines: 1,
                              overflow: TextOverflow.clip,
                              style: TextStyle(
                                color: tokens.textMuted,
                                fontSize: (8.5 * scale).clamp(7.0, 9.5),
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.5,
                                height: 1.0,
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
        ),
      ),
    );
  }

  Widget _buildRadialButtonCircle(
    BuildContext context, {
    Key? key,
    required double visualSize,
    required String tooltip,
    required AppTokens tokens,
    required VoidCallback onTap,
    required Widget child,
    Color fill = Colors.transparent,
    Color? borderColor,
    double borderWidth = AppBorder.thin,
    Color? shadowColor,
    bool selected = false,
  }) {
    return UiFollowerSafeTooltip(
      message: tooltip,
      preferBelow: false,
      child: Semantics(
        button: true,
        selected: selected,
        label: tooltip,
        child: Material(
          color: Colors.transparent,
          child: UiPressable(
            borderRadius: BorderRadius.circular(AppRadius.pill),
            onTap: onTap,
            child: SizedBox(
              key: key,
              width: AppControlSize.minimumHitTarget,
              height: AppControlSize.minimumHitTarget,
              child: Center(
                child: AnimatedContainer(
                  duration: AppMotion.durationFor(context, AppMotion.hover),
                  curve: AppMotion.snappyCurve,
                  width: visualSize,
                  height: visualSize,
                  decoration: BoxDecoration(
                    color: fill,
                    shape: BoxShape.circle,
                    border: borderColor == null
                        ? null
                        : Border.all(color: borderColor, width: borderWidth),
                    boxShadow: shadowColor == null
                        ? null
                        : [
                            BoxShadow(
                              color: shadowColor.withValues(alpha: 0.14),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ],
                  ),
                  child: Center(child: child),
                ),
              ),
            ),
          ),
        ),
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

class _RadialHorizonClipper extends CustomClipper<Rect> {
  final double horizonY;

  const _RadialHorizonClipper({required this.horizonY});

  @override
  Rect getClip(Size size) => Rect.fromLTRB(-24, -24, size.width + 24, horizonY);

  @override
  bool shouldReclip(covariant _RadialHorizonClipper oldClipper) =>
      oldClipper.horizonY != horizonY;
}

class _RadialSemicirclePainter extends CustomPainter {
  final Offset center;
  final double radius;
  final double bandThickness;
  final Color surfaceColor;
  final Color borderColor;
  final Color shadowColor;
  final Color bezelBaseColor;

  const _RadialSemicirclePainter({
    required this.center,
    required this.radius,
    required this.bandThickness,
    required this.surfaceColor,
    required this.borderColor,
    required this.shadowColor,
    required this.bezelBaseColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final outerRadius = radius + bandThickness / 2;
    final innerRadius = radius - bandThickness / 2;
    final capRadius = bandThickness / 2;

    // Thick horseshoe semicircle path from left bottom cap to right bottom cap.
    final archPath = Path()
      ..moveTo(center.dx - innerRadius, center.dy)
      ..arcToPoint(
        Offset(center.dx - outerRadius, center.dy),
        radius: Radius.circular(capRadius),
        clockwise: false,
      )
      ..arcToPoint(
        Offset(center.dx + outerRadius, center.dy),
        radius: Radius.circular(outerRadius),
        largeArc: true,
        clockwise: true,
      )
      ..arcToPoint(
        Offset(center.dx + innerRadius, center.dy),
        radius: Radius.circular(capRadius),
        clockwise: false,
      )
      ..arcToPoint(
        Offset(center.dx - innerRadius, center.dy),
        radius: Radius.circular(innerRadius),
        largeArc: false,
        clockwise: false,
      )
      ..close();

    // Base seam line joining the horseshoe nicely into the bottom bezel.
    final shadowPaint = Paint()
      ..color = shadowColor.withValues(alpha: 0.16)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12);
    canvas.drawPath(archPath.shift(const Offset(0, 2)), shadowPaint);

    final fillPaint = Paint()
      ..color = surfaceColor
      ..style = PaintingStyle.fill;
    canvas.drawPath(archPath, fillPaint);

    final borderPaint = Paint()
      ..color = borderColor.withValues(alpha: 0.35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1;
    canvas.drawPath(archPath, borderPaint);

    // Subtle bezel skirt under the central arch opening.
    final skirtPaint = Paint()
      ..color = bezelBaseColor.withValues(alpha: 0.08)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    canvas.drawLine(
      Offset(center.dx - outerRadius, size.height),
      Offset(center.dx + outerRadius, size.height),
      skirtPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _RadialSemicirclePainter oldDelegate) =>
      oldDelegate.center != center ||
      oldDelegate.radius != radius ||
      oldDelegate.bandThickness != bandThickness ||
      oldDelegate.surfaceColor != surfaceColor ||
      oldDelegate.borderColor != borderColor ||
      oldDelegate.shadowColor != shadowColor ||
      oldDelegate.bezelBaseColor != bezelBaseColor;
}

class _RadialColorWheelPainter extends CustomPainter {
  final Color activeColor;
  final Color centerHoleColor;

  const _RadialColorWheelPainter({
    required this.activeColor,
    required this.centerHoleColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final outerRadius = math.min(size.width, size.height) / 2;
    const spectrum = [
      Color(0xFFFF4D4F),
      Color(0xFFFFB020),
      Color(0xFFFADB14),
      Color(0xFF52C41A),
      Color(0xFF13C2C2),
      Color(0xFF1677FF),
      Color(0xFF722ED1),
      Color(0xFFFF4D4F),
    ];
    final sweepPaint = Paint()
      ..shader = const SweepGradient(
        colors: spectrum,
      ).createShader(Rect.fromCircle(center: center, radius: outerRadius))
      ..style = PaintingStyle.stroke
      ..strokeWidth = outerRadius * 0.44;
    canvas.drawCircle(center, outerRadius * 0.72, sweepPaint);

    canvas.drawCircle(
      center,
      outerRadius * 0.46,
      Paint()..color = centerHoleColor,
    );
    canvas.drawCircle(center, outerRadius * 0.28, Paint()..color = activeColor);
  }

  @override
  bool shouldRepaint(covariant _RadialColorWheelPainter oldDelegate) =>
      oldDelegate.activeColor != activeColor ||
      oldDelegate.centerHoleColor != centerHoleColor;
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
