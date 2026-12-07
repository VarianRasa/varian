import 'dart:math' as math;

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart'
    as shadcn
    show LucideIcons, SurfaceCard;

import '../../../../app/theme.dart';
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
  addChart,
  addColorSwatch,
  addFileCard,
  addLinkCard,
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

class _MenuEntrySpec {
  final CanvasEmptyContextAction? action;
  final _EmptyMenuSubmenu? submenu;
  final String label;
  final IconData icon;
  final String? shortcut;
  final bool enabled;
  final bool checked;
  final bool accentTint;
  final String? trailingText;

  const _MenuEntrySpec({
    this.action,
    this.submenu,
    required this.label,
    required this.icon,
    this.shortcut,
    this.enabled = true,
    this.checked = false,
    this.accentTint = false,
    this.trailingText,
  });
}

class _SubmenuGroupSpec {
  final String label;
  final List<_MenuEntrySpec> items;

  const _SubmenuGroupSpec({required this.label, required this.items});
}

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
  return showGeneralDialog<CanvasEmptyContextAction>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Canvas context menu',
    barrierColor: Colors.transparent,
    transitionDuration: AppMotion.durationFor(context, AppMotion.short),
    pageBuilder: (menuContext, _, _) =>
        _EmptyCanvasContextMenuOverlay(position: position, data: data),
    transitionBuilder: (context, animation, _, child) => FadeTransition(
      opacity: CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
      child: ScaleTransition(
        scale: Tween<double>(begin: 0.96, end: 1.0).animate(
          CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
        ),
        alignment: Alignment.topLeft,
        child: child,
      ),
    ),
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
  static const double _screenMargin = 12;
  static const double _maxMenuHeight = 480;
  static const double _maxSubmenuHeight = 480;
  static const double _submenuGap = 6;

  _EmptyMenuSubmenu? _activeSubmenu;
  double _submenuAnchorTop = 88;

  bool get _useMacShortcuts =>
      defaultTargetPlatform == TargetPlatform.macOS ||
      defaultTargetPlatform == TargetPlatform.iOS;

  String _mod(String key) => _useMacShortcuts ? '⌘$key' : 'Ctrl+$key';

  String _modShift(String key) =>
      _useMacShortcuts ? '⌘⇧$key' : 'Ctrl+Shift+$key';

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
    final canEdit = !widget.data.readOnly;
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
    final canEdit = !widget.data.readOnly;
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
    final canEdit = !d.readOnly;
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
    final screenSize = MediaQuery.sizeOf(context);
    final tokens = context.appTokens;
    final menuWidth = math.min(
      _menuWidth,
      math.max(180.0, screenSize.width - _screenMargin * 2),
    );
    final menuHeight = math.min(
      _maxMenuHeight,
      math.max(160.0, screenSize.height - _screenMargin * 2),
    );
    final left = widget.position.dx
        .clamp(
          _screenMargin,
          math.max(_screenMargin, screenSize.width - menuWidth - _screenMargin),
        )
        .toDouble();
    final top = widget.position.dy
        .clamp(
          _screenMargin,
          math.max(
            _screenMargin,
            screenSize.height - menuHeight - _screenMargin,
          ),
        )
        .toDouble();

    final activeSubmenuWidth = _activeSubmenu == _EmptyMenuSubmenu.insert
        ? _insertSubmenuWidth
        : _templatesSubmenuWidth;
    final canShowSideSubmenu =
        screenSize.width >=
        menuWidth + _insertSubmenuWidth + _submenuGap + _screenMargin * 2;

    final double? submenuLeft;
    if (canShowSideSubmenu && _activeSubmenu != null) {
      final fitsRight =
          left + menuWidth + _submenuGap + activeSubmenuWidth <=
          screenSize.width - _screenMargin;
      submenuLeft = fitsRight
          ? left + menuWidth + _submenuGap
          : math.max(_screenMargin, left - activeSubmenuWidth - _submenuGap);
    } else {
      submenuLeft = null;
    }

    final submenuHeight = math.min(
      _maxSubmenuHeight,
      math.max(120.0, screenSize.height - _screenMargin * 2),
    );
    final submenuTop = (_submenuAnchorTop)
        .clamp(
          _screenMargin,
          math.max(
            _screenMargin,
            screenSize.height - submenuHeight - _screenMargin,
          ),
        )
        .toDouble();

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () {
          if (_activeSubmenu != null && !canShowSideSubmenu) {
            _closeSubmenu();
          } else {
            Navigator.of(context).pop();
          }
        },
      },
      child: Focus(
        autofocus: true,
        child: Material(
          type: MaterialType.transparency,
          child: SafeArea(
            child: Stack(
              children: [
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onTap: () => Navigator.of(context).pop(),
                    onSecondaryTapUp: (_) => Navigator.of(context).pop(),
                  ),
                ),
                Positioned(
                  left: left,
                  top: top,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minWidth: menuWidth,
                      maxWidth: menuWidth,
                      maxHeight: menuHeight,
                    ),
                    child: _MenuSurface(
                      semanticsLabel: 'Canvas creation and view actions',
                      child: (!canShowSideSubmenu && _activeSubmenu != null)
                          ? _buildInlineDrilldownBody(context, tokens)
                          : _buildRootMenuBody(context, tokens, menuTop: top),
                    ),
                  ),
                ),
                if (canShowSideSubmenu &&
                    _activeSubmenu != null &&
                    submenuLeft != null)
                  Positioned(
                    left: submenuLeft,
                    top: submenuTop,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minWidth: activeSubmenuWidth,
                        maxWidth: activeSubmenuWidth,
                        maxHeight: submenuHeight,
                      ),
                      child: _MenuSurface(
                        semanticsLabel:
                            _activeSubmenu == _EmptyMenuSubmenu.insert
                            ? 'Insert element submenu'
                            : 'Templates submenu',
                        child: _buildSubmenuList(
                          context,
                          tokens,
                          _activeSubmenu == _EmptyMenuSubmenu.insert
                              ? _insertSubmenuGroups()
                              : _templateSubmenuGroups(),
                          twoColumns:
                              _activeSubmenu == _EmptyMenuSubmenu.insert,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildRootMenuBody(
    BuildContext context,
    AppTokens tokens, {
    required double menuTop,
  }) {
    final sections = _rootMenuSections();
    final canEdit = !widget.data.readOnly;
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
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
            child: Divider(
              height: AppBorder.thin,
              thickness: AppBorder.thin,
              color: tokens.panelBorder,
            ),
          ),
          for (
            var sectionIndex = 0;
            sectionIndex < sections.length;
            sectionIndex++
          ) ...[
            if (sectionIndex > 0)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                child: Divider(
                  height: AppBorder.thin,
                  thickness: AppBorder.thin,
                  color: tokens.panelBorder,
                ),
              ),
            for (final entry in sections[sectionIndex])
              _ContextMenuRow(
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
            children: [_BackHeaderButton(title: title, onTap: _closeSubmenu)],
          ),
        ),
        Divider(
          height: AppBorder.thin,
          thickness: AppBorder.thin,
          color: tokens.panelBorder,
        ),
        Flexible(child: _buildSubmenuList(context, tokens, groups)),
      ],
    );
  }

  Widget _buildSubmenuList(
    BuildContext context,
    AppTokens tokens,
    List<_SubmenuGroupSpec> groups, {
    bool twoColumns = false,
  }) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < groups.length; i++) ...[
            if (i > 0)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                child: Divider(
                  height: AppBorder.thin,
                  thickness: AppBorder.thin,
                  color: tokens.panelBorder,
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.xs,
                AppSpacing.md,
                AppSpacing.xxs,
              ),
              child: Text(
                groups[i].label,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: tokens.textMuted,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  letterSpacing: AppTypography.menuSectionTracking,
                ),
              ),
            ),
            if (twoColumns)
              for (var j = 0; j < groups[i].items.length; j += 2)
                Row(
                  children: [
                    Expanded(
                      child: _ContextMenuRow(
                        entry: groups[i].items[j],
                        onTap: (_) {
                          final entry = groups[i].items[j];
                          if (entry.action != null && entry.enabled) {
                            _selectAction(entry.action!);
                          }
                        },
                      ),
                    ),
                    Expanded(
                      child: j + 1 < groups[i].items.length
                          ? _ContextMenuRow(
                              entry: groups[i].items[j + 1],
                              onTap: (_) {
                                final entry = groups[i].items[j + 1];
                                if (entry.action != null && entry.enabled) {
                                  _selectAction(entry.action!);
                                }
                              },
                            )
                          : const SizedBox.shrink(),
                    ),
                  ],
                )
            else
              for (final entry in groups[i].items)
                _ContextMenuRow(
                  entry: entry,
                  onTap: (_) {
                    if (entry.action != null && entry.enabled) {
                      _selectAction(entry.action!);
                    }
                  },
                ),
          ],
        ],
      ),
    );
  }
}

class _MenuSurface extends StatelessWidget {
  final String semanticsLabel;
  final Widget child;

  const _MenuSurface({required this.semanticsLabel, required this.child});

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Semantics(
      container: true,
      label: semanticsLabel,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(tokens.panelRadius),
          boxShadow: AppShadows.popover(
            tokens,
            dark: Theme.of(context).brightness == Brightness.dark,
          ),
        ),
        child: shadcn.SurfaceCard(
          filled: true,
          fillColor: tokens.panelElevated.withValues(alpha: 0.98),
          borderColor: tokens.panelBorder,
          borderWidth: AppBorder.thin,
          borderRadius: BorderRadius.circular(tokens.panelRadius),
          padding: EdgeInsets.zero,
          clipBehavior: Clip.antiAlias,
          child: child,
        ),
      ),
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
                      fontSize: 10.5,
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

class _ContextMenuRow extends StatefulWidget {
  final _MenuEntrySpec entry;
  final bool activeSubmenu;
  final ValueChanged<double>? onHoverEnter;
  final ValueChanged<double> onTap;

  const _ContextMenuRow({
    required this.entry,
    this.activeSubmenu = false,
    this.onHoverEnter,
    required this.onTap,
  });

  @override
  State<_ContextMenuRow> createState() => _ContextMenuRowState();
}

class _ContextMenuRowState extends State<_ContextMenuRow> {
  bool _hovered = false;

  double _rowGlobalTop() {
    final renderObject = context.findRenderObject();
    if (renderObject is RenderBox && renderObject.hasSize) {
      return renderObject.localToGlobal(Offset.zero).dy;
    }
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final entry = widget.entry;
    final highlighted = (_hovered || widget.activeSubmenu) && entry.enabled;
    final foreground = entry.enabled
        ? tokens.text
        : tokens.textMuted.withValues(alpha: AppOpacity.disabled);
    final iconColor = !entry.enabled
        ? tokens.textMuted.withValues(alpha: AppOpacity.disabled)
        : entry.accentTint || entry.checked
        ? tokens.accent
        : highlighted
        ? tokens.text
        : tokens.textMuted;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
      child: Semantics(
        button: true,
        enabled: entry.enabled,
        selected: entry.checked,
        label: entry.label,
        child: MouseRegion(
          cursor: entry.enabled
              ? SystemMouseCursors.click
              : SystemMouseCursors.basic,
          onEnter: (_) {
            setState(() => _hovered = true);
            widget.onHoverEnter?.call(_rowGlobalTop());
          },
          onExit: (_) => setState(() => _hovered = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: entry.enabled ? () => widget.onTap(_rowGlobalTop()) : null,
            child: AnimatedContainer(
              duration: AppMotion.durationFor(context, AppMotion.short),
              height: 31,
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
              decoration: BoxDecoration(
                color: highlighted ? tokens.panel : Colors.transparent,
                borderRadius: BorderRadius.circular(
                  math.max(4.0, tokens.controlRadius - 2),
                ),
              ),
              child: Row(
                children: [
                  Icon(entry.icon, size: 15, color: iconColor),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Text(
                      entry.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontSize: 12.5,
                        color: foreground,
                        fontWeight: entry.checked
                            ? FontWeight.w600
                            : FontWeight.w500,
                        letterSpacing: AppTypography.menuItemTracking,
                      ),
                    ),
                  ),
                  if (entry.trailingText != null) ...[
                    const SizedBox(width: AppSpacing.sm),
                    Text(
                      entry.trailingText!,
                      style:
                          AppTypography.mono(
                            context,
                            color: tokens.textMuted,
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                          ).copyWith(
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                    ),
                  ],
                  if (entry.shortcut != null) ...[
                    const SizedBox(width: AppSpacing.sm),
                    Text(
                      entry.shortcut!,
                      style:
                          AppTypography.mono(
                            context,
                            color: entry.enabled
                                ? tokens.textMuted
                                : tokens.textMuted.withValues(
                                    alpha: AppOpacity.disabled,
                                  ),
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                          ).copyWith(
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                    ),
                  ],
                  if (entry.checked) ...[
                    const SizedBox(width: AppSpacing.sm),
                    Icon(
                      shadcn.LucideIcons.check,
                      size: AppIconSize.compact,
                      color: tokens.accent,
                    ),
                  ],
                  if (entry.submenu != null) ...[
                    const SizedBox(width: AppSpacing.xs),
                    Icon(
                      shadcn.LucideIcons.chevronRight,
                      size: AppIconSize.compact,
                      color: entry.enabled
                          ? tokens.textMuted
                          : tokens.textMuted.withValues(
                              alpha: AppOpacity.disabled,
                            ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BackHeaderButton extends StatefulWidget {
  final String title;
  final VoidCallback onTap;

  const _BackHeaderButton({required this.title, required this.onTap});

  @override
  State<_BackHeaderButton> createState() => _BackHeaderButtonState();
}

class _BackHeaderButtonState extends State<_BackHeaderButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Expanded(
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Container(
            height: 30,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
            decoration: BoxDecoration(
              color: _hovered ? tokens.panel : Colors.transparent,
              borderRadius: BorderRadius.circular(
                math.max(4.0, tokens.controlRadius - 2),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  shadcn.LucideIcons.chevronLeft,
                  size: AppIconSize.compact,
                  color: tokens.textMuted,
                ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Text(
                    widget.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: tokens.text,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
