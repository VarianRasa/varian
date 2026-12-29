import 'dart:async';
import 'dart:math' as math;
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:varian/app/responsive.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/prototype_interaction.dart';
import 'package:varian/features/canvas/domain/canvas_navigation.dart';
import 'package:varian/features/canvas/domain/tool_registry.dart';
import 'package:varian/features/canvas/presentation/widgets/atelier_dock_panels.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_bezel_chrome.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_tool_artwork.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_wind_drag_preview.dart';
import 'package:varian/features/canvas/state/open_document_tabs_provider.dart';
import 'package:varian/features/canvas/state/pinned_tools_provider.dart';
import 'package:varian/features/canvas/state/stacki_preview_provider.dart';
import 'package:varian/features/canvas/presentation/widgets/stacki_insert_palette.dart';
import 'package:varian/features/canvas/presentation/widgets/tool_launcher_popover.dart';
import 'package:varian/features/canvas/presentation/widgets/workspace_studio_switcher.dart';
import 'package:varian/features/canvas/state/tool_provider.dart';
import 'package:varian/features/canvas/state/workspace_studio_provider.dart';
import 'package:varian/features/drawing_paper/presentation/studio/widgets/studio_inline_chrome.dart';
import 'package:varian/features/drawing_paper/state/drawing_paper_provider.dart';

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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isInstrument = CanvasToolArtwork.isDrawingInstrument(widget.tool);
    final artworkWidth = isInstrument ? 44.0 : 62.0;
    final artworkHeight = isInstrument ? 90.0 : 76.0;
    final inkColor = isDark ? tokens.text : const Color(0xFF182030);
    final restAngle = CanvasToolArtwork.restingAngleFor(widget.tool);
    final targetAngle = widget.isSelected
        ? 0.0
        : _isHovered
        ? restAngle * 0.25
        : restAngle;
    // Miniatures stay deeply embedded (~45-50% cropped) inside the bottom
    // screen rim across rest, hover, and selection so hovering glides upward
    // smoothly while keeping the lower half anchored and half-cropped.
    const restLift = 0.0;
    final hoverLift = isInstrument ? -0.05 : -0.055;
    final selectedLift = isInstrument
        ? (_isHovered ? -0.09 : -0.075)
        : (_isHovered ? -0.10 : -0.085);
    final lift = widget.isSelected
        ? selectedLift
        : _isHovered
        ? hoverLift
        : restLift;
    final scale = widget.isSelected
        ? (_isHovered ? 1.07 : 1.05)
        : _isHovered
        ? 1.03
        : 1.0;
    final baseBottom = isInstrument
        ? -46.0
        : -38.0 + (CanvasToolArtwork.restingLiftPxFor(widget.tool) * 0.25);

    return MouseRegion(
      onEnter: (_) => _setHovered(true),
      onExit: (_) => _setHovered(false),
      child: SizedBox.expand(
        child: Stack(
          alignment: Alignment.bottomCenter,
          clipBehavior: Clip.none,
          children: [
            Positioned(
              bottom: baseBottom,
              child: AnimatedSlide(
                offset: Offset(0, lift),
                duration: duration,
                curve: AppMotion.snappyCurve,
                child: AnimatedScale(
                  scale: scale,
                  alignment: Alignment.bottomCenter,
                  duration: duration,
                  curve: AppMotion.snappyCurve,
                  child: AnimatedRotation(
                    turns: targetAngle / (2 * math.pi),
                    alignment: Alignment.bottomCenter,
                    duration: duration,
                    curve: AppMotion.snappyCurve,
                    child: CanvasToolArtwork(
                      tool: widget.tool,
                      size: artworkWidth,
                      height: artworkHeight,
                      iconColor: inkColor,
                      isSelected: widget.isSelected,
                      dockAnchored: isInstrument,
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

  /// Optional listener notified when any toolbar flyout, launcher, or Atelier
  /// panel opens or closes so sibling bottom-dock overlays can yield space.
  final ValueChanged<bool>? onOverlayOpenChanged;

  const CanvasToolbar({
    super.key,
    this.aiActive = false,
    this.showCollaborationTools = true,
    this.coveredByCompactPanel = false,
    this.panelTopInset = AppSpacing.md,
    this.bezelBottomInset,
    this.onOverlayOpenChanged,
    this.onModel3dPressed,
    this.onBulkStickyPressed,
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

class _CanvasToolbarState extends ConsumerState<CanvasToolbar> {
  String? _expandedCategoryId;
  bool _toolLauncherOpen = false;
  bool _drawingProToolsOpen = false;
  final Object _toolLauncherTapGroup = Object();
  final LayerLink _dockLink = LayerLink();
  final Map<String, CanvasTool> _lastGroupTools = {};
  final ScrollController _toolsScrollController = ScrollController();
  bool _canScrollToolsLeft = false;
  bool _canScrollToolsRight = false;
  bool? _lastOverlayOpenNotified;

  @override
  void initState() {
    super.initState();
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

  @override
  void didUpdateWidget(covariant CanvasToolbar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.coveredByCompactPanel && !oldWidget.coveredByCompactPanel) {
      if (_expandedCategoryId != null ||
          _toolLauncherOpen ||
          _drawingProToolsOpen) {
        _expandedCategoryId = null;
        _toolLauncherOpen = false;
        _drawingProToolsOpen = false;
      }
      _closeAtelierPanel();
    }
  }

  void _selectStudioMode(WorkspaceStudioMode studioMode) {
    setState(() {
      _expandedCategoryId = null;
      _toolLauncherOpen = false;
      _drawingProToolsOpen = false;
    });
    _closeAtelierPanel();
    if (studioMode != WorkspaceStudioMode.drawing &&
        studioMode != WorkspaceStudioMode.canvas &&
        studioMode != WorkspaceStudioMode.motion &&
        studioMode != WorkspaceStudioMode.decks) {
      final activeTool = ref.read(activeToolProvider);
      if (activeTool == CanvasTool.brush ||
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
      _drawingProToolsOpen = false;
      _toolLauncherOpen = !_toolLauncherOpen;
    });
    if (_toolLauncherOpen) _closeAtelierPanel();
  }

  void _toggleDrawingProTools() {
    setState(() {
      _expandedCategoryId = null;
      _toolLauncherOpen = false;
      _drawingProToolsOpen = !_drawingProToolsOpen;
    });
    if (_drawingProToolsOpen) _closeAtelierPanel();
  }

  void _handleLauncherToolSelected(CanvasTool tool) {
    setState(() => _toolLauncherOpen = false);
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
        ToolItem(CanvasTool.pen, LucideIcons.penTool, 'Vector Pen Tool (P)'),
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
        ToolItem(CanvasTool.calendar, LucideIcons.calendarDays, 'Calendar'),
        ToolItem(CanvasTool.kanban, LucideIcons.kanban, 'Kanban'),
        ToolItem(CanvasTool.agenda, LucideIcons.listOrdered, 'Agenda'),
        ToolItem(CanvasTool.checklist, LucideIcons.clipboardList, 'Checklist'),
        ToolItem(CanvasTool.focusTimer, LucideIcons.timer, 'Focus Timer'),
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

  // Single unified category mode for the infinite Canvas workspace, exposing
  // every tool available across all specialized studios.
  static const List<ToolMode> _modes = [
    ToolMode(
      id: 'canvas',
      title: 'Canvas Tools',
      icon: LucideIcons.layoutGrid,
      categoryIds: [
        'shapes',
        'creative',
        'text',
        'org',
        'diagrams',
        'charts',
        'media',
        'collab',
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
      categoryId: 'drawing',
      title: 'Draw & Markup',
      icon: LucideIcons.paintbrush,
      defaultTool: CanvasTool.brush,
      tools: [
        CanvasTool.brush,
        CanvasTool.highlight,
        CanvasTool.eraser,
        CanvasTool.drawingPaper,
        CanvasTool.sketchCard,
        CanvasTool.annotate,
      ],
    ),
    _DockToolGroup(
      modeId: 'canvas',
      categoryId: 'productivity',
      title: 'Productivity',
      icon: LucideIcons.calendarDays,
      defaultTool: CanvasTool.calendar,
      tools: [
        CanvasTool.calendar,
        CanvasTool.kanban,
        CanvasTool.agenda,
        CanvasTool.checklist,
        CanvasTool.focusTimer,
      ],
    ),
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
    final usesClassicIcon = CanvasToolArtwork.usesClassicIcon(item.tool);
    final slotWidth = _toolSlotWidth(item.tool);
    final toolButton = SizedBox(
      key: ValueKey('canvas-toolbar-tool-${item.tool.name}'),
      width: slotWidth,
      height: AppControlSize.minimumHitTarget,
      child: Center(
        child: AnimatedContainer(
          duration: AppMotion.durationFor(context, AppMotion.hover),
          curve: AppMotion.snappyCurve,
          width: usesClassicIcon ? AppControlSize.regular : slotWidth,
          height: usesClassicIcon
              ? AppControlSize.regular
              : AppControlSize.minimumHitTarget,
          decoration: BoxDecoration(
            color: usesClassicIcon && isActive
                ? tokens.accent
                : Colors.transparent,
            borderRadius: BorderRadius.circular(AppRadius.pill),
            border: usesClassicIcon && isActive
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
              if (usesClassicIcon)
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
                  right: 2,
                  bottom: 0,
                  child: Icon(
                    LucideIcons.chevronDown,
                    size: 11,
                    color: usesClassicIcon && isActive
                        ? tokens.accentForeground
                        : (isActive ? tokens.accent : tokens.textMuted),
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
            hoverColor: usesClassicIcon ? null : Colors.transparent,
            highlightColor: usesClassicIcon ? null : Colors.transparent,
            splashColor: usesClassicIcon ? null : Colors.transparent,
            onTap: () => _activateTool(item),
            child: toolButton,
          ),
        ),
      ),
    );

    if (!isDraggableCanvasTool(item.tool)) {
      return interactiveButton;
    }

    final isInstrument = CanvasToolArtwork.isDrawingInstrument(item.tool);
    final previewWidth = isInstrument ? 72.0 : 108.0;
    final previewHeight = isInstrument ? 114.0 : 108.0;
    return Draggable<CanvasTool>(
      data: item.tool,
      dragAnchorStrategy: pointerDragAnchorStrategy,
      onDragStarted: () {
        if (_expandedCategoryId != null) {
          setState(() => _expandedCategoryId = null);
        }
      },
      feedback: CanvasWindDragPreview(
        offset: Offset(-previewWidth / 2, -24),
        child: CanvasToolArtwork(
          tool: item.tool,
          size: previewWidth,
          height: previewHeight,
          isSelected: true,
        ),
      ),
      childWhenDragging: Opacity(opacity: 0.45, child: interactiveButton),
      child: interactiveButton,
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

  static double _toolSlotWidth(CanvasTool tool) {
    if (CanvasToolArtwork.usesClassicIcon(tool)) {
      return AppControlSize.minimumHitTarget;
    }
    return CanvasToolArtwork.isDrawingInstrument(tool) ? 56.0 : 68.0;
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
    final atelierPanel = ref.watch(atelierPanelProvider);
    final navigatorVisible = ref.watch(stackiNavigatorVisibleProvider);
    final tokens = context.appTokens;

    return TooltipTheme(
      data: TooltipTheme.of(context).copyWith(waitDuration: Duration.zero),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final dockPadding = AppSpacing.xs * 4;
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
          final inlineDrawingPayload = studioMode == WorkspaceStudioMode.drawing
              ? ref.watch(activeInlineDrawingPaperPayloadProvider)
              : null;
          final showDrawingProToolsTrigger = inlineDrawingPayload != null;
          final compactModeSelector =
              constraints.maxWidth < AppBreakpoints.medium;
          final showToolLockButton = !compactModeSelector;
          final launcherTargetCount =
              (showToolLockButton ? 2 : 1) +
              (showDrawingProToolsTrigger ? 1 : 0);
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
          final modeItemsWidth = modeItems.fold<double>(
            0.0,
            (sum, item) => sum + _toolSlotWidth(item.tool),
          );
          final atelierExtraWidth = isAtelier
              ? (_atelierFeatureItems.length + _atelierActionItems.length) *
                    AppControlSize.minimumHitTarget
              : 0.0;
          final totalToolsWidth = modeItemsWidth + atelierExtraWidth;
          final requestedToolWidth = math
              .min(totalToolsWidth, 12 * 78.0)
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
          final hasFlyoutCategory =
              expandedCategory != null && expandedCategory.items.length > 1;
          final flyoutCategory = hasFlyoutCategory ? expandedCategory : null;
          final showLauncherPanel = _toolLauncherOpen && !widget.aiActive;
          final showDrawingProToolsPanel =
              showDrawingProToolsTrigger &&
              _drawingProToolsOpen &&
              !widget.aiActive;
          // Atelier dock panel (merge plan, batch 2): one follower branch
          // below launcher/flyout precedence; stays usable alongside docked AI.
          final showAtelierPanel = isAtelier && atelierPanel != null;
          final anyOverlayOpen =
              showLauncherPanel ||
              showDrawingProToolsPanel ||
              hasFlyoutCategory ||
              showAtelierPanel;
          if (_lastOverlayOpenNotified != anyOverlayOpen &&
              widget.onOverlayOpenChanged != null) {
            _lastOverlayOpenNotified = anyOverlayOpen;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) widget.onOverlayOpenChanged?.call(anyOverlayOpen);
            });
          }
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
              : showDrawingProToolsPanel
              ? const ValueKey<String>('drawing-pro-tools')
              : hasFlyoutCategory
              ? ValueKey<String>('category-${expandedCategory.id}')
              : showAtelierPanel
              ? ValueKey<String>('atelier-${atelierPanel.name}')
              : const ValueKey<String>('canvas-toolbar-panel');

          final isDark = Theme.of(context).brightness == Brightness.dark;
          final dockBottomRadius = BorderRadius.vertical(
            top: const Radius.circular(20),
            bottom: Radius.zero,
          );
          final dockEdgeBorder = Border.all(
            color: tokens.panelBorder.withValues(alpha: isDark ? 0.90 : 0.85),
            width: AppBorder.thin,
          );
          final dockEdgeShadow = <BoxShadow>[
            BoxShadow(
              color: Theme.of(
                context,
              ).shadowColor.withValues(alpha: isDark ? 0.42 : 0.08),
              blurRadius: 20,
              offset: const Offset(0, -4),
            ),
            BoxShadow(
              color: Theme.of(
                context,
              ).shadowColor.withValues(alpha: isDark ? 0.24 : 0.04),
              blurRadius: 5,
              offset: const Offset(0, -1),
            ),
          ];

          final dockHeight = AppControlSize.minimumHitTarget + 6.0;

          final dockStack = Stack(
            clipBehavior: Clip.none,
            children: [
              if (dockedToBezel) ...[
                const Positioned(
                  left: -15,
                  bottom: 0,
                  child: CanvasBezelDockCradleWing(isLeft: true),
                ),
                const Positioned(
                  right: -15,
                  bottom: 0,
                  child: CanvasBezelDockCradleWing(isLeft: false),
                ),
              ],
              SizedBox(
                key: const ValueKey('canvas-toolbar-sidebar-scroll'),
                width: dockWidth,
                height: dockHeight,
                child: CompositedTransformTarget(
                  link: _dockLink,
                  child: AppFloatingBar(
                    clipContent: false,
                    color: tokens.panelElevated.withValues(
                      alpha: isDark ? 0.96 : 0.98,
                    ),
                    border: dockEdgeBorder,
                    boxShadow: dockEdgeShadow,
                    borderRadius: dockBottomRadius,
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.xs,
                      AppSpacing.xxs,
                      AppSpacing.xs,
                      0,
                    ),
                    child: SizedBox(
                      height: dockHeight - AppSpacing.xxs,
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
                            key: const ValueKey(
                              'canvas-toolbar-tools-viewport',
                            ),
                            width: toolViewportWidth,
                            height: dockHeight - AppSpacing.xxs,
                            child: ClipRect(
                              clipper: const _HorizontalToolbarClipper(
                                topOverflow: 120.0,
                                bottomOverflow: 0.0,
                              ),
                              child: NotificationListener<ScrollMetricsNotification>(
                                onNotification: (_) {
                                  WidgetsBinding.instance.addPostFrameCallback((
                                    _,
                                  ) {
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
                                                        CanvasTool.rectangle &&
                                                    _legacyShapeTools.contains(
                                                      activeTool,
                                                    ) &&
                                                    !modeItems.any(
                                                      (m) =>
                                                          m.tool == activeTool,
                                                    )),
                                            tokens: tokens,
                                          ),
                                        if (isAtelier) ...[
                                          _buildSeparator(tokens),
                                          TapRegion(
                                            groupId: _toolLauncherTapGroup,
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                for (final feature
                                                    in _atelierFeatureItems)
                                                  _buildAtelierFeatureButton(
                                                    keyId:
                                                        'atelier-dock-${feature.panel.name}',
                                                    icon: feature.icon,
                                                    tooltip: feature.tooltip,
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
                                                  isActive: navigatorVisible,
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
                                                      _toolLauncherOpen = false;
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
                          if (showDrawingProToolsTrigger)
                            Builder(
                              builder: (proBtnContext) {
                                final studioState = ref.watch(
                                  drawingStudioProviderFamily(
                                    inlineDrawingPayload,
                                  ),
                                );
                                final activePro = isAdvancedDrawingStudioTool(
                                  studioState.activeTool,
                                );
                                final proIcon = activePro
                                    ? iconForDrawingStudioTool(
                                        studioState.activeTool,
                                      )
                                    : LucideIcons.wandSparkles;
                                final proTooltip = activePro
                                    ? 'Drawing Tools (${labelForDrawingStudioTool(studioState.activeTool)})'
                                    : 'More Drawing Tools (Fill, Liquify, Select, Guides)';
                                return TapRegion(
                                  groupId: _toolLauncherTapGroup,
                                  child: UiFollowerSafeTooltip(
                                    message: proTooltip,
                                    preferBelow: false,
                                    child: Semantics(
                                      button: true,
                                      toggled:
                                          _drawingProToolsOpen || activePro,
                                      label: proTooltip,
                                      onTap: _toggleDrawingProTools,
                                      excludeSemantics: true,
                                      child: Material(
                                        color: Colors.transparent,
                                        child: UiPressable(
                                          borderRadius: BorderRadius.circular(
                                            AppRadius.pill,
                                          ),
                                          onTap: _toggleDrawingProTools,
                                          child: SizedBox(
                                            key: const ValueKey(
                                              'drawing-studio-pro-tools-button',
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
                                                      (_drawingProToolsOpen ||
                                                          activePro)
                                                      ? tokens.accent
                                                      : tokens.accentSoft,
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                        AppRadius.pill,
                                                      ),
                                                  border: Border.all(
                                                    color:
                                                        (_drawingProToolsOpen ||
                                                            activePro)
                                                        ? tokens
                                                              .accentForeground
                                                              .withValues(
                                                                alpha: 0.2,
                                                              )
                                                        : tokens.panelBorder,
                                                    width: AppBorder.thin,
                                                  ),
                                                ),
                                                child: Icon(
                                                  proIcon,
                                                  size: AppIconSize.compact,
                                                  color:
                                                      (_drawingProToolsOpen ||
                                                          activePro)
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
                                );
                              },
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
                                onTap: _toggleToolLauncher,
                                excludeSemantics: true,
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
                                            color: _toolLauncherOpen
                                                ? tokens.accent
                                                : tokens.accentSoft,
                                            borderRadius: BorderRadius.circular(
                                              AppRadius.pill,
                                            ),
                                            border: Border.all(
                                              color: _toolLauncherOpen
                                                  ? tokens.accentForeground
                                                        .withValues(alpha: 0.2)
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
                  forceExpanded:
                      showLauncherPanel ||
                      showDrawingProToolsPanel ||
                      hasFlyoutCategory ||
                      showAtelierPanel,
                  child: dockStack,
                )
              : dockStack;

          return Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: dockLeft,
                bottom: safeBottomInset - AppBorder.thin,
                width: dockWidth,
                height: dockHeight + AppBorder.thin,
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
                            if (showDrawingProToolsPanel)
                              TapRegion(
                                groupId: _toolLauncherTapGroup,
                                onTapOutside: (_) {
                                  if (mounted && _drawingProToolsOpen) {
                                    setState(
                                      () => _drawingProToolsOpen = false,
                                    );
                                  }
                                },
                                child: AppFloatingBar(
                                  elevated: true,
                                  padding: const EdgeInsets.all(AppSpacing.md),
                                  child: ConstrainedBox(
                                    constraints: BoxConstraints(
                                      maxWidth: math.min(
                                        400.0,
                                        launcherPanelWidth,
                                      ),
                                      maxHeight: launcherPanelHeight,
                                    ),
                                    child: SingleChildScrollView(
                                      child: StudioProToolsPopover(
                                        initialPayload: inlineDrawingPayload,
                                        onClose: () {
                                          if (mounted) {
                                            setState(
                                              () =>
                                                  _drawingProToolsOpen = false,
                                            );
                                          }
                                        },
                                      ),
                                    ),
                                  ),
                                ),
                              ),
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
                          ],
                        );

                        final panelContent =
                            showLauncherPanel ||
                                showDrawingProToolsPanel ||
                                hasFlyoutCategory ||
                                showAtelierPanel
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

                        if (constraints.maxWidth < 760 && !showAtelierPanel) {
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
  final double bottomOverflow;

  const _HorizontalToolbarClipper({
    required this.topOverflow,
    this.bottomOverflow = 0.0,
  });

  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(0, -topOverflow, size.width, size.height + bottomOverflow);

  @override
  bool shouldReclip(covariant _HorizontalToolbarClipper oldClipper) =>
      oldClipper.topOverflow != topOverflow ||
      oldClipper.bottomOverflow != bottomOverflow;
}
