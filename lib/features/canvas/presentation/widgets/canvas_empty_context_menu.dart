import 'package:flutter/material.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn show LucideIcons;

import '../../../../app/theme.dart';
import 'canvas_context_menu_primitives.dart';
import 'canvas_tool_artwork.dart';
import '../../state/tool_provider.dart';

/// Actions available when right-clicking an empty region of the canvas.
enum CanvasEmptyContextAction {
  openAiPrompt,
  addDrawingPaper,
  addRectangle,
  addEllipse,
  addDiamond,
  addCylinder,
  addDiagramShape,
  addText,
  addStickyNote,
  addDocument,
  addCodeBlock,
  addMathNode,
  addFrame,
  addTodoList,
  addTableGrid,
  addColumnContainer,
  addMoodboard,
  addChart,
  addColorSwatch,
  addFileCard,
  addLinkCard,

  /// Webflow-mirror insert presets (merge plan, batch 9): the
  /// Add-panel tiles (Box / Quick Stack / Heading / Paragraph /
  /// Block Quote / Rich Text / Link Block / Text Link / Button /
  /// Collection List) map onto existing node kinds with preset
  /// sizes/payloads. Page Slot and the AI section banner stay
  /// honestly absent (no component-slot page model / guarded AI
  /// generator behind the inspect gate).
  addBox,
  addSection,
  addQuickStack,
  addPageSlot,
  addHeading,
  addParagraph,
  addBlockQuote,
  addRichText,
  addLinkBlock,
  addTextLink,
  addButton,
  addCollectionList,
  addImage,
  addVideo,
  addAudio,
  addMap,
  addEmbed,
  addForm,
  addTextInput,
  addTextarea,
  addSelect,
  addTabs,
  addDropdown,
  addModal,

  /// Page-structure blocks (merge plan, batch 10): a site-builder
  /// page is born with Body > Header (+ drop targets); these
  /// actions insert the landmark blocks (Header / Main / Footer)
  /// and the full skeleton. Blocks are frames carrying semantic
  /// Settings tags so Navigator/breadcrumb read Body > Header.
  addHeaderBlock,
  addMainBlock,
  addFooterBlock,
  insertPageStructure,
  insertHeroSection,
  insertNavbarSection,
  insertFeatureGridSection,
  insertFooterSection,
  insertFlowchartTemplate,
  insertSavedTemplate,
  pasteHere,
  undo,
  redo,
  selectAll,
  openSearch,
  zoomToFit,
  resetZoom,
  toggleGrid,
  toggleRulers,
}

/// Live canvas state snapshot driving enabled/active states in [showEmptyCanvasContextMenu].
class CanvasEmptyContextMenuData {
  /// Stacki inspect mode (batch 9 completion): when true, every
  /// insert/mutation entry in this menu is disabled (the surface
  /// vetoes them too, but the menu must not *offer* them). View
  /// actions (zoom, grid, search, select-all) stay enabled.
  final bool stackiInspecting;
  final bool readOnly;
  final bool aiEnabled;
  final bool canPaste;
  final bool canUndo;
  final bool canRedo;
  final bool canSelectAll;
  final bool canZoomToFit;
  final bool gridVisible;
  final bool rulersVisible;
  final double zoom;

  const CanvasEmptyContextMenuData({
    this.stackiInspecting = false,
    this.readOnly = false,
    this.aiEnabled = true,
    this.canPaste = false,
    this.canUndo = false,
    this.canRedo = false,
    this.canSelectAll = false,
    this.canZoomToFit = false,
    this.gridVisible = true,
    this.rulersVisible = false,
    this.zoom = 1.0,
  });
}

enum _EmptyMenuSubmenu { insert, templates }

class _QuickInsertSpec {
  final CanvasEmptyContextAction action;
  final CanvasTool tool;
  final String shortLabel;
  final String tooltip;

  const _QuickInsertSpec({
    required this.action,
    required this.tool,
    required this.shortLabel,
    required this.tooltip,
  });
}

typedef _MenuEntrySpec =
    CanvasMenuEntrySpec<CanvasEmptyContextAction, _EmptyMenuSubmenu>;
typedef _SubmenuGroupSpec =
    CanvasMenuSubmenuGroupSpec<CanvasEmptyContextAction, _EmptyMenuSubmenu>;

const List<_QuickInsertSpec> _quickInsertSpecs = [
  _QuickInsertSpec(
    action: CanvasEmptyContextAction.addStickyNote,
    tool: CanvasTool.stickyNote,
    shortLabel: 'Note',
    tooltip: 'Add Sticky Note',
  ),
  _QuickInsertSpec(
    action: CanvasEmptyContextAction.addText,
    tool: CanvasTool.text,
    shortLabel: 'Text',
    tooltip: 'Add Text',
  ),
  _QuickInsertSpec(
    action: CanvasEmptyContextAction.addRectangle,
    tool: CanvasTool.rectangle,
    shortLabel: 'Shape',
    tooltip: 'Add Rectangle',
  ),
  _QuickInsertSpec(
    action: CanvasEmptyContextAction.addFrame,
    tool: CanvasTool.frame,
    shortLabel: 'Frame',
    tooltip: 'Add Frame Container',
  ),
  _QuickInsertSpec(
    action: CanvasEmptyContextAction.addDrawingPaper,
    tool: CanvasTool.drawingPaper,
    shortLabel: 'Paper',
    tooltip: 'Drawing Paper Studio',
  ),
];

/// Displays the grouped right-click context menu for empty canvas regions.
Future<CanvasEmptyContextAction?> showEmptyCanvasContextMenu({
  required BuildContext context,
  required Offset position,
  required CanvasEmptyContextMenuData data,
}) {
  return showCanvasContextMenuDialog<CanvasEmptyContextAction>(
    context: context,
    barrierLabel: 'Canvas context menu',
    pageBuilder: (_) =>
        _EmptyCanvasContextMenuOverlay(position: position, data: data),
  );
}

class _EmptyCanvasContextMenuOverlay extends StatefulWidget {
  final Offset position;
  final CanvasEmptyContextMenuData data;

  const _EmptyCanvasContextMenuOverlay({
    required this.position,
    required this.data,
  });

  @override
  State<_EmptyCanvasContextMenuOverlay> createState() =>
      _EmptyCanvasContextMenuOverlayState();
}

class _EmptyCanvasContextMenuOverlayState
    extends State<_EmptyCanvasContextMenuOverlay> {
  static const double _menuWidth = 268;
  static const double _insertSubmenuWidth = 348;
  static const double _templatesSubmenuWidth = 236;
  static const double _maxMenuHeight = 480;
  static const double _maxSubmenuHeight = 480;

  _EmptyMenuSubmenu? _activeSubmenu;
  double _submenuAnchorTop = 88;

  bool get _useMacShortcuts => CanvasContextShortcuts.useMac;

  String _mod(String key) => CanvasContextShortcuts.mod(key);

  String _modShift(String key) => CanvasContextShortcuts.modShift(key);

  void _selectAction(CanvasEmptyContextAction action) {
    Navigator.of(context).pop(action);
  }

  void _openSubmenu(_EmptyMenuSubmenu submenu, {double? anchorTop}) {
    setState(() {
      _activeSubmenu = submenu;
      if (anchorTop != null) {
        _submenuAnchorTop = anchorTop;
      }
    });
  }

  void _closeSubmenu() {
    if (_activeSubmenu == null) return;
    setState(() => _activeSubmenu = null);
  }

  List<_SubmenuGroupSpec> _insertSubmenuGroups() {
    final canEdit = !widget.data.readOnly && !widget.data.stackiInspecting;
    return [
      _SubmenuGroupSpec(
        label: 'Shapes & Flow',
        items: [
          _MenuEntrySpec(
            action: CanvasEmptyContextAction.addRectangle,
            label: 'Rectangle',
            icon: CanvasToolArtwork.iconFor(CanvasTool.rectangle),
            enabled: canEdit,
          ),
          _MenuEntrySpec(
            action: CanvasEmptyContextAction.addEllipse,
            label: 'Ellipse',
            icon: CanvasToolArtwork.iconFor(CanvasTool.ellipse),
            enabled: canEdit,
          ),
          _MenuEntrySpec(
            action: CanvasEmptyContextAction.addDiamond,
            label: 'Diamond',
            icon: CanvasToolArtwork.iconFor(CanvasTool.diamond),
            enabled: canEdit,
          ),
          _MenuEntrySpec(
            action: CanvasEmptyContextAction.addCylinder,
            label: 'Database',
            icon: CanvasToolArtwork.iconFor(CanvasTool.cylinder),
            enabled: canEdit,
          ),
          _MenuEntrySpec(
            action: CanvasEmptyContextAction.addDiagramShape,
            label: 'Diagram Shape',
            icon: CanvasToolArtwork.iconFor(CanvasTool.diagramShape),
            enabled: canEdit,
          ),
        ],
      ),
      _SubmenuGroupSpec(
        label: 'Notes & Blocks',
        items: [
          _MenuEntrySpec(
            action: CanvasEmptyContextAction.addText,
            label: 'Text',
            icon: CanvasToolArtwork.iconFor(CanvasTool.text),
            enabled: canEdit,
          ),
          _MenuEntrySpec(
            action: CanvasEmptyContextAction.addStickyNote,
            label: 'Sticky Note',
            icon: CanvasToolArtwork.iconFor(CanvasTool.stickyNote),
            enabled: canEdit,
          ),
          _MenuEntrySpec(
            action: CanvasEmptyContextAction.addDocument,
            label: 'Document',
            icon: CanvasToolArtwork.iconFor(CanvasTool.document),
            enabled: canEdit,
          ),
          _MenuEntrySpec(
            action: CanvasEmptyContextAction.addCodeBlock,
            label: 'Code Block',
            icon: CanvasToolArtwork.iconFor(CanvasTool.codeBlock),
            enabled: canEdit,
          ),
          _MenuEntrySpec(
            action: CanvasEmptyContextAction.addMathNode,
            label: 'Math Card',
            icon: CanvasToolArtwork.iconFor(CanvasTool.mathNode),
            enabled: canEdit,
          ),
        ],
      ),
      _SubmenuGroupSpec(
        label: 'Layout & Data',
        items: [
          _MenuEntrySpec(
            action: CanvasEmptyContextAction.addFrame,
            label: 'Frame',
            icon: CanvasToolArtwork.iconFor(CanvasTool.frame),
            enabled: canEdit,
          ),
          _MenuEntrySpec(
            action: CanvasEmptyContextAction.addTodoList,
            label: 'To-do List',
            icon: CanvasToolArtwork.iconFor(CanvasTool.todoList),
            enabled: canEdit,
          ),
          _MenuEntrySpec(
            action: CanvasEmptyContextAction.addTableGrid,
            label: 'Table Matrix',
            icon: CanvasToolArtwork.iconFor(CanvasTool.tableGrid),
            enabled: canEdit,
          ),
          _MenuEntrySpec(
            action: CanvasEmptyContextAction.addMoodboard,
            label: 'Moodboard',
            icon: CanvasToolArtwork.iconFor(CanvasTool.moodboard),
            enabled: canEdit,
          ),
          _MenuEntrySpec(
            action: CanvasEmptyContextAction.addColumnContainer,
            label: 'Column Card',
            icon: CanvasToolArtwork.iconFor(CanvasTool.columnContainer),
            enabled: canEdit,
          ),
          _MenuEntrySpec(
            action: CanvasEmptyContextAction.addChart,
            label: 'Chart',
            icon: CanvasToolArtwork.iconFor(CanvasTool.chart),
            enabled: canEdit,
          ),
        ],
      ),
      _SubmenuGroupSpec(
        label: 'Media & Studio',
        items: [
          _MenuEntrySpec(
            action: CanvasEmptyContextAction.addDrawingPaper,
            label: 'Drawing Paper',
            icon: CanvasToolArtwork.iconFor(CanvasTool.drawingPaper),
            enabled: canEdit,
          ),
          _MenuEntrySpec(
            action: CanvasEmptyContextAction.addColorSwatch,
            label: 'Color Swatch',
            icon: CanvasToolArtwork.iconFor(CanvasTool.colorSwatch),
            enabled: canEdit,
          ),
          _MenuEntrySpec(
            action: CanvasEmptyContextAction.addFileCard,
            label: 'File Card',
            icon: CanvasToolArtwork.iconFor(CanvasTool.fileCard),
            enabled: canEdit,
          ),
          _MenuEntrySpec(
            action: CanvasEmptyContextAction.addLinkCard,
            label: 'Link Bookmark',
            icon: CanvasToolArtwork.iconFor(CanvasTool.linkCard),
            enabled: canEdit,
          ),
        ],
      ),
    ];
  }

  List<_SubmenuGroupSpec> _templateSubmenuGroups() {
    final canEdit = !widget.data.readOnly && !widget.data.stackiInspecting;
    return [
      _SubmenuGroupSpec(
        label: 'Canvas Templates',
        items: [
          _MenuEntrySpec(
            action: CanvasEmptyContextAction.insertFlowchartTemplate,
            label: 'Insert Flowchart Template',
            icon: shadcn.LucideIcons.gitBranch,
            enabled: canEdit,
          ),
          _MenuEntrySpec(
            action: CanvasEmptyContextAction.insertSavedTemplate,
            label: 'Insert Saved Template',
            icon: shadcn.LucideIcons.bookmark,
            enabled: canEdit,
          ),
        ],
      ),
    ];
  }

  List<List<_MenuEntrySpec>> _rootMenuSections() {
    final d = widget.data;
    final canEdit = !d.readOnly && !d.stackiInspecting;
    final safeZoom = d.zoom.isFinite && d.zoom > 0 ? d.zoom : 1.0;
    final zoomPct = '${(safeZoom * 100).round()}%';

    return [
      [
        if (d.aiEnabled)
          _MenuEntrySpec(
            action: CanvasEmptyContextAction.openAiPrompt,
            label: 'Show or focus AI prompt',
            icon: shadcn.LucideIcons.sparkles,
            enabled: canEdit,
            accentTint: canEdit,
          ),
        _MenuEntrySpec(
          submenu: _EmptyMenuSubmenu.insert,
          label: 'Insert element',
          icon: shadcn.LucideIcons.plus,
          enabled: canEdit,
        ),
        _MenuEntrySpec(
          submenu: _EmptyMenuSubmenu.templates,
          label: 'Templates',
          icon: shadcn.LucideIcons.layoutGrid,
          enabled: canEdit,
        ),
      ],
      [
        _MenuEntrySpec(
          action: CanvasEmptyContextAction.pasteHere,
          label: 'Paste here',
          icon: shadcn.LucideIcons.clipboard,
          shortcut: _mod('V'),
          enabled: canEdit && d.canPaste,
        ),
        _MenuEntrySpec(
          action: CanvasEmptyContextAction.undo,
          label: 'Undo',
          icon: shadcn.LucideIcons.undo2,
          shortcut: _mod('Z'),
          enabled: canEdit && d.canUndo,
        ),
        _MenuEntrySpec(
          action: CanvasEmptyContextAction.redo,
          label: 'Redo',
          icon: shadcn.LucideIcons.redo2,
          shortcut: _useMacShortcuts ? _modShift('Z') : _mod('Y'),
          enabled: canEdit && d.canRedo,
        ),
        _MenuEntrySpec(
          action: CanvasEmptyContextAction.selectAll,
          label: 'Select all',
          icon: shadcn.LucideIcons.squareCheck,
          shortcut: _mod('A'),
          enabled: d.canSelectAll,
        ),
      ],
      [
        const _MenuEntrySpec(
          action: CanvasEmptyContextAction.openSearch,
          label: 'Search canvas',
          icon: shadcn.LucideIcons.search,
          shortcut: '/',
        ),
        _MenuEntrySpec(
          action: CanvasEmptyContextAction.zoomToFit,
          label: 'Zoom to fit',
          icon: shadcn.LucideIcons.maximize2,
          enabled: d.canZoomToFit,
        ),
        _MenuEntrySpec(
          action: CanvasEmptyContextAction.resetZoom,
          label: 'Reset View (100%)',
          icon: shadcn.LucideIcons.crosshair,
          trailingText: safeZoom == 1.0 ? null : zoomPct,
        ),
        _MenuEntrySpec(
          action: CanvasEmptyContextAction.toggleGrid,
          label: 'Show grid',
          icon: shadcn.LucideIcons.grid3x3,
          checked: d.gridVisible,
        ),
        _MenuEntrySpec(
          action: CanvasEmptyContextAction.toggleRulers,
          label: 'Show rulers',
          icon: shadcn.LucideIcons.scaling,
          shortcut: _useMacShortcuts ? '⇧R' : 'Shift+R',
          checked: d.rulersVisible,
        ),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final activeSubmenuWidth = _activeSubmenu == _EmptyMenuSubmenu.insert
        ? _insertSubmenuWidth
        : _templatesSubmenuWidth;
    return CanvasMenuOverlayFrame<_EmptyMenuSubmenu>(
      position: widget.position,
      menuWidth: _menuWidth,
      maxMenuHeight: _maxMenuHeight,
      activeSubmenuWidth: activeSubmenuWidth,
      maxSubmenuHeight: _maxSubmenuHeight,
      activeSubmenu: _activeSubmenu,
      submenuAnchorTop: _submenuAnchorTop,
      rootSemanticsLabel: 'Canvas creation and view actions',
      submenuSemanticsLabel: _activeSubmenu == _EmptyMenuSubmenu.insert
          ? 'Insert element submenu'
          : 'Templates submenu',
      onDismiss: () => Navigator.of(context).pop(),
      onCloseSubmenu: _closeSubmenu,
      buildRootBody: (ctx, menuTop) =>
          _buildRootMenuBody(ctx, ctx.appTokens, menuTop: menuTop),
      buildInlineSubmenuBody: _buildInlineDrilldownBody,
      buildFlyoutSubmenuBody: (ctx, tokens) => CanvasMenuSubmenuList(
        groups: _activeSubmenu == _EmptyMenuSubmenu.insert
            ? _insertSubmenuGroups()
            : _templateSubmenuGroups(),
        twoColumns: _activeSubmenu == _EmptyMenuSubmenu.insert,
        onSelectAction: _selectAction,
      ),
    );
  }

  Widget _buildRootMenuBody(
    BuildContext context,
    AppTokens tokens, {
    required double menuTop,
  }) {
    final sections = _rootMenuSections();
    final canEdit = !widget.data.readOnly && !widget.data.stackiInspecting;
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _QuickInsertStrip(
            enabled: canEdit,
            onSelect: (action) => _selectAction(action),
            onHover: _closeSubmenu,
          ),
          const CanvasMenuDivider(),
          for (
            var sectionIndex = 0;
            sectionIndex < sections.length;
            sectionIndex++
          ) ...[
            if (sectionIndex > 0) const CanvasMenuDivider(),
            for (final entry in sections[sectionIndex])
              CanvasMenuRow<CanvasEmptyContextAction, _EmptyMenuSubmenu>(
                entry: entry,
                activeSubmenu:
                    _activeSubmenu == entry.submenu && entry.submenu != null,
                onHoverEnter: (rowGlobalTop) {
                  if (entry.submenu != null && entry.enabled) {
                    _openSubmenu(entry.submenu!, anchorTop: rowGlobalTop - 8);
                  } else {
                    _closeSubmenu();
                  }
                },
                onTap: (rowGlobalTop) {
                  if (entry.submenu != null && entry.enabled) {
                    if (_activeSubmenu == entry.submenu) {
                      _closeSubmenu();
                    } else {
                      _openSubmenu(
                        entry.submenu!,
                        anchorTop: rowGlobalTop > 0
                            ? rowGlobalTop - 8
                            : menuTop + 64,
                      );
                    }
                  } else if (entry.action != null && entry.enabled) {
                    _selectAction(entry.action!);
                  }
                },
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildInlineDrilldownBody(BuildContext context, AppTokens tokens) {
    final submenu = _activeSubmenu!;
    final title = submenu == _EmptyMenuSubmenu.insert
        ? 'Insert element'
        : 'Templates';
    final groups = submenu == _EmptyMenuSubmenu.insert
        ? _insertSubmenuGroups()
        : _templateSubmenuGroups();

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.xs,
            AppSpacing.xs,
            AppSpacing.sm,
            AppSpacing.xs,
          ),
          child: Row(
            children: [
              CanvasMenuBackButton(title: title, onTap: _closeSubmenu),
            ],
          ),
        ),
        Divider(
          height: AppBorder.thin,
          thickness: AppBorder.thin,
          color: tokens.panelBorder,
        ),
        Flexible(
          child: CanvasMenuSubmenuList(
            groups: groups,
            onSelectAction: _selectAction,
          ),
        ),
      ],
    );
  }
}

class _QuickInsertStrip extends StatelessWidget {
  final bool enabled;
  final ValueChanged<CanvasEmptyContextAction> onSelect;
  final VoidCallback onHover;

  const _QuickInsertStrip({
    required this.enabled,
    required this.onSelect,
    required this.onHover,
  });

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => onHover(),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
        child: Row(
          children: [
            for (var i = 0; i < _quickInsertSpecs.length; i++) ...[
              if (i > 0) const SizedBox(width: AppSpacing.xxs),
              Expanded(
                child: _QuickInsertTile(
                  spec: _quickInsertSpecs[i],
                  enabled: enabled,
                  onTap: () => onSelect(_quickInsertSpecs[i].action),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _QuickInsertTile extends StatefulWidget {
  final _QuickInsertSpec spec;
  final bool enabled;
  final VoidCallback onTap;

  const _QuickInsertTile({
    required this.spec,
    required this.enabled,
    required this.onTap,
  });

  @override
  State<_QuickInsertTile> createState() => _QuickInsertTileState();
}

class _QuickInsertTileState extends State<_QuickInsertTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final foreground = widget.enabled
        ? (_hovered ? tokens.text : tokens.textMuted)
        : tokens.textMuted.withValues(alpha: AppOpacity.disabled);

    return Tooltip(
      message: widget.spec.tooltip,
      waitDuration: const Duration(milliseconds: 350),
      child: Semantics(
        button: true,
        enabled: widget.enabled,
        label: widget.spec.tooltip,
        child: MouseRegion(
          cursor: widget.enabled
              ? SystemMouseCursors.click
              : SystemMouseCursors.basic,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.enabled ? widget.onTap : null,
            child: AnimatedContainer(
              duration: AppMotion.durationFor(context, AppMotion.short),
              padding: const EdgeInsets.symmetric(
                vertical: AppSpacing.xs,
                horizontal: AppSpacing.xxs,
              ),
              decoration: BoxDecoration(
                color: _hovered && widget.enabled
                    ? tokens.panel
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(tokens.controlRadius),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    CanvasToolArtwork.iconFor(widget.spec.tool),
                    size: AppIconSize.regular,
                    color: _hovered && widget.enabled
                        ? tokens.accent
                        : foreground,
                  ),
                  const SizedBox(height: AppSpacing.xxs),
                  Text(
                    widget.spec.shortLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      fontSize: AppTypography.metadataSize,
                      height: 1.1,
                      fontWeight: FontWeight.w500,
                      color: foreground,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Draws a single row cleanly inside [_QuickInsertTile].
