import 'package:flutter/material.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn show LucideIcons;

import '../../../../app/theme.dart';
import '../../../../domain/models/connector_edge.dart';
import '../../../../domain/models/node_payload.dart';
import 'canvas_context_menu_primitives.dart';
import 'object_context_toolbar.dart' show LineMarkerGlyph;

/// Actions available when right-clicking a bound or freehand [CanvasEdge].
enum CanvasEdgeContextAction {
  editLabel,
  patchEdge,
  flipDirection,
  openStylePanel,
  duplicate,
  delete,
}

/// Typed result returned from [showEdgeContextMenu].
class CanvasEdgeContextResult {
  final CanvasEdgeContextAction action;
  final CanvasEdge? patchedEdge;

  const CanvasEdgeContextResult(this.action, {this.patchedEdge});
}

/// Snapshot driving [showEdgeContextMenu].
class CanvasEdgeContextMenuData {
  final CanvasEdge edge;
  final bool readOnly;

  const CanvasEdgeContextMenuData({required this.edge, this.readOnly = false});
}

enum _EdgeMenuSubmenu {
  routing,
  strokeStyle,
  startMarker,
  endMarker,
  strokeWidth,
}

typedef _EdgeMenuEntry =
    CanvasMenuEntrySpec<CanvasEdgeContextResult, _EdgeMenuSubmenu>;
typedef _EdgeSubmenuGroup =
    CanvasMenuSubmenuGroupSpec<CanvasEdgeContextResult, _EdgeMenuSubmenu>;

/// Displays the grouped right-click context menu for any selected [CanvasEdge].
Future<CanvasEdgeContextResult?> showEdgeContextMenu({
  required BuildContext context,
  required Offset position,
  required CanvasEdgeContextMenuData data,
}) {
  return showCanvasContextMenuDialog<CanvasEdgeContextResult>(
    context: context,
    barrierLabel: 'Arrow and connector context menu',
    pageBuilder: (_) => _EdgeContextMenuOverlay(position: position, data: data),
  );
}

class _EdgeContextMenuOverlay extends StatefulWidget {
  final Offset position;
  final CanvasEdgeContextMenuData data;

  const _EdgeContextMenuOverlay({required this.position, required this.data});

  @override
  State<_EdgeContextMenuOverlay> createState() =>
      _EdgeContextMenuOverlayState();
}

class _EdgeContextMenuOverlayState extends State<_EdgeContextMenuOverlay> {
  static const double _menuWidth = 264;
  static const double _submenuWidth = 212;
  static const double _maxMenuHeight = 520;
  static const double _maxSubmenuHeight = 360;

  static const List<Color> _quickSwatches = <Color>[
    Color(0xFF0F172A),
    Color(0xFF2563EB),
    Color(0xFF0D9488),
    Color(0xFFF97316),
    Color(0xFFDC2626),
    Color(0xFFFFFFFF),
  ];

  _EdgeMenuSubmenu? _activeSubmenu;
  double _submenuAnchorTop = 120;

  void _select(CanvasEdgeContextResult result) {
    Navigator.of(context).pop(result);
  }

  void _openSubmenu(_EdgeMenuSubmenu submenu, {double? anchorTop}) {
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

  String _routingLabel(ConnectorRouting r) => switch (r) {
    ConnectorRouting.straight => 'Straight',
    ConnectorRouting.orthogonal => 'Elbow',
    ConnectorRouting.curved => 'Curved',
  };

  String _styleLabel(StrokeStyle s) => switch (s) {
    StrokeStyle.solid => 'Solid',
    StrokeStyle.dashed => 'Dashed',
    StrokeStyle.dotted => 'Dotted',
    StrokeStyle.draw => 'Draw',
  };

  String _markerLabel(LineMarker m) => switch (m) {
    LineMarker.none => 'None',
    LineMarker.arrow => 'Arrow',
    LineMarker.circle => 'Circle',
    LineMarker.diamond => 'Diamond',
    LineMarker.square => 'Square',
  };

  List<List<_EdgeMenuEntry>> _sections() {
    final edge = widget.data.edge;
    final canEdit = !widget.data.readOnly;
    return [
      [
        _EdgeMenuEntry(
          action: const CanvasEdgeContextResult(
            CanvasEdgeContextAction.editLabel,
          ),
          label: edge.label?.isNotEmpty == true ? 'Edit Label' : 'Add Label',
          icon: shadcn.LucideIcons.pencil,
          enabled: canEdit,
        ),
        _EdgeMenuEntry(
          submenu: _EdgeMenuSubmenu.routing,
          label: 'Routing',
          icon: shadcn.LucideIcons.gitBranch,
          trailingText: _routingLabel(edge.routing),
          enabled: canEdit,
        ),
        _EdgeMenuEntry(
          submenu: _EdgeMenuSubmenu.strokeStyle,
          label: 'Stroke Style',
          icon: shadcn.LucideIcons.penLine,
          trailingText: _styleLabel(edge.strokeStyle),
          enabled: canEdit,
        ),
        _EdgeMenuEntry(
          submenu: _EdgeMenuSubmenu.strokeWidth,
          label: 'Stroke Width',
          icon: shadcn.LucideIcons.minus,
          trailingText: '${edge.strokeWidth.round()} px',
          enabled: canEdit,
        ),
        _EdgeMenuEntry(
          submenu: _EdgeMenuSubmenu.startMarker,
          label: 'Start Head',
          icon: shadcn.LucideIcons.chevronLeft,
          leadingWidget: LineMarkerGlyph(
            marker: edge.startMarker,
            isStart: true,
          ),
          trailingText: _markerLabel(edge.startMarker),
          enabled: canEdit,
        ),
        _EdgeMenuEntry(
          submenu: _EdgeMenuSubmenu.endMarker,
          label: 'End Head',
          icon: shadcn.LucideIcons.chevronRight,
          leadingWidget: LineMarkerGlyph(
            marker: edge.endMarker,
            isStart: false,
          ),
          trailingText: _markerLabel(edge.endMarker),
          enabled: canEdit,
        ),
        _EdgeMenuEntry(
          action: const CanvasEdgeContextResult(
            CanvasEdgeContextAction.flipDirection,
          ),
          label: 'Flip Direction',
          icon: shadcn.LucideIcons.arrowLeftRight,
          enabled: canEdit,
        ),
      ],
      [
        const _EdgeMenuEntry(
          action: CanvasEdgeContextResult(
            CanvasEdgeContextAction.openStylePanel,
          ),
          label: 'Style Panel',
          icon: shadcn.LucideIcons.slidersHorizontal,
        ),
        _EdgeMenuEntry(
          action: const CanvasEdgeContextResult(
            CanvasEdgeContextAction.duplicate,
          ),
          label: 'Duplicate',
          icon: shadcn.LucideIcons.files,
          shortcut: CanvasContextShortcuts.mod('D'),
          enabled: canEdit,
        ),
      ],
      [
        _EdgeMenuEntry(
          action: const CanvasEdgeContextResult(CanvasEdgeContextAction.delete),
          label: 'Delete Arrow',
          icon: shadcn.LucideIcons.trash2,
          shortcut: 'Del',
          enabled: canEdit,
          destructive: true,
        ),
      ],
    ];
  }

  List<_EdgeSubmenuGroup> _submenuGroups(_EdgeMenuSubmenu submenu) {
    final edge = widget.data.edge;
    final canEdit = !widget.data.readOnly;
    switch (submenu) {
      case _EdgeMenuSubmenu.routing:
        return [
          _EdgeSubmenuGroup(
            label: 'Path Routing',
            items: [
              for (final r in ConnectorRouting.values)
                _EdgeMenuEntry(
                  action: CanvasEdgeContextResult(
                    CanvasEdgeContextAction.patchEdge,
                    patchedEdge: edge.copyWith(routing: r),
                  ),
                  label: _routingLabel(r),
                  icon: shadcn.LucideIcons.gitBranch,
                  checked: edge.routing == r,
                  enabled: canEdit,
                ),
            ],
          ),
        ];
      case _EdgeMenuSubmenu.strokeStyle:
        return [
          _EdgeSubmenuGroup(
            label: 'Stroke Dash',
            items: [
              for (final s in StrokeStyle.values)
                _EdgeMenuEntry(
                  action: CanvasEdgeContextResult(
                    CanvasEdgeContextAction.patchEdge,
                    patchedEdge: edge.copyWith(strokeStyle: s),
                  ),
                  label: _styleLabel(s),
                  icon: shadcn.LucideIcons.penLine,
                  checked: edge.strokeStyle == s,
                  enabled: canEdit,
                ),
            ],
          ),
        ];
      case _EdgeMenuSubmenu.strokeWidth:
        return [
          _EdgeSubmenuGroup(
            label: 'Stroke Thickness',
            items: [
              for (final w in const [1.0, 2.0, 3.0, 4.0, 6.0, 8.0, 12.0])
                _EdgeMenuEntry(
                  action: CanvasEdgeContextResult(
                    CanvasEdgeContextAction.patchEdge,
                    patchedEdge: edge.copyWith(strokeWidth: w),
                  ),
                  label: '${w.round()} px',
                  icon: shadcn.LucideIcons.minus,
                  checked: (edge.strokeWidth - w).abs() < 0.4,
                  enabled: canEdit,
                ),
            ],
          ),
        ];
      case _EdgeMenuSubmenu.startMarker:
        return [
          _EdgeSubmenuGroup(
            label: 'Start Head',
            items: [
              for (final m in LineMarker.values)
                _EdgeMenuEntry(
                  action: CanvasEdgeContextResult(
                    CanvasEdgeContextAction.patchEdge,
                    patchedEdge: edge.copyWith(startMarker: m),
                  ),
                  label: _markerLabel(m),
                  icon: shadcn.LucideIcons.chevronLeft,
                  leadingWidget: LineMarkerGlyph(marker: m, isStart: true),
                  checked: edge.startMarker == m,
                  enabled: canEdit,
                ),
            ],
          ),
        ];
      case _EdgeMenuSubmenu.endMarker:
        return [
          _EdgeSubmenuGroup(
            label: 'End Head',
            items: [
              for (final m in LineMarker.values)
                _EdgeMenuEntry(
                  action: CanvasEdgeContextResult(
                    CanvasEdgeContextAction.patchEdge,
                    patchedEdge: edge.copyWith(endMarker: m),
                  ),
                  label: _markerLabel(m),
                  icon: shadcn.LucideIcons.chevronRight,
                  leadingWidget: LineMarkerGlyph(marker: m, isStart: false),
                  checked: edge.endMarker == m,
                  enabled: canEdit,
                ),
            ],
          ),
        ];
    }
  }

  String _submenuTitle(_EdgeMenuSubmenu submenu) => switch (submenu) {
    _EdgeMenuSubmenu.routing => 'Routing',
    _EdgeMenuSubmenu.strokeStyle => 'Stroke Style',
    _EdgeMenuSubmenu.strokeWidth => 'Stroke Width',
    _EdgeMenuSubmenu.startMarker => 'Start Head',
    _EdgeMenuSubmenu.endMarker => 'End Head',
  };

  @override
  Widget build(BuildContext context) {
    final activeGroups = _activeSubmenu == null
        ? const <_EdgeSubmenuGroup>[]
        : _submenuGroups(_activeSubmenu!);
    return CanvasMenuOverlayFrame<_EdgeMenuSubmenu>(
      position: widget.position,
      menuWidth: _menuWidth,
      maxMenuHeight: _maxMenuHeight,
      activeSubmenuWidth: _submenuWidth,
      maxSubmenuHeight: _maxSubmenuHeight,
      activeSubmenu: _activeSubmenu,
      submenuAnchorTop: _submenuAnchorTop,
      rootSemanticsLabel: 'Arrow and connector context menu',
      submenuSemanticsLabel: _activeSubmenu == null
          ? null
          : _submenuTitle(_activeSubmenu!),
      onDismiss: () => Navigator.of(context).pop(),
      onCloseSubmenu: _closeSubmenu,
      buildRootBody: (ctx, menuTop) =>
          _buildRootBody(ctx, ctx.appTokens, menuTop: menuTop),
      buildInlineSubmenuBody: (ctx, tokens) =>
          _buildInlineDrilldownBody(ctx, tokens, activeGroups),
      buildFlyoutSubmenuBody: (ctx, tokens) =>
          CanvasMenuSubmenuList<CanvasEdgeContextResult, _EdgeMenuSubmenu>(
            groups: activeGroups,
            onSelectAction: _select,
          ),
    );
  }

  Widget _buildRootBody(
    BuildContext context,
    AppTokens tokens, {
    required double menuTop,
  }) {
    final edge = widget.data.edge;
    final sections = _sections();
    final canEdit = !widget.data.readOnly;
    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MouseRegion(
            onEnter: (_) => _closeSubmenu(),
            child: _EdgeMenuHeader(
              edge: edge,
              routingLabel: _routingLabel(edge.routing),
            ),
          ),
          if (canEdit) ...[
            MouseRegion(
              onEnter: (_) => _closeSubmenu(),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.sm,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    for (final c in _quickSwatches)
                      _ContextMenuSwatchDot(
                        color: c,
                        selected: edge.strokeColor.toARGB32() == c.toARGB32(),
                        onTap: () => _select(
                          CanvasEdgeContextResult(
                            CanvasEdgeContextAction.patchEdge,
                            patchedEdge: edge.copyWith(strokeColor: c),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const CanvasMenuDivider(),
          ],
          for (
            var sectionIndex = 0;
            sectionIndex < sections.length;
            sectionIndex++
          ) ...[
            if (sectionIndex > 0) const CanvasMenuDivider(),
            for (final entry in sections[sectionIndex])
              CanvasMenuRow<CanvasEdgeContextResult, _EdgeMenuSubmenu>(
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
                            : menuTop + 96,
                      );
                    }
                  } else if (entry.action != null && entry.enabled) {
                    _select(entry.action!);
                  }
                },
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildInlineDrilldownBody(
    BuildContext context,
    AppTokens tokens,
    List<_EdgeSubmenuGroup> groups,
  ) {
    final title = _activeSubmenu == null
        ? 'Options'
        : _submenuTitle(_activeSubmenu!);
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
          child:
              CanvasMenuSubmenuList<CanvasEdgeContextResult, _EdgeMenuSubmenu>(
                groups: groups,
                onSelectAction: _select,
              ),
        ),
      ],
    );
  }
}

class _EdgeMenuHeader extends StatelessWidget {
  final CanvasEdge edge;
  final String routingLabel;

  const _EdgeMenuHeader({required this.edge, required this.routingLabel});

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.sm + 1,
        AppSpacing.md,
        AppSpacing.sm + 1,
      ),
      decoration: BoxDecoration(
        color: tokens.panel.withValues(alpha: 0.55),
        border: Border(
          bottom: BorderSide(color: tokens.panelBorder, width: AppBorder.thin),
        ),
      ),
      child: Row(
        children: [
          Icon(shadcn.LucideIcons.moveUpRight, size: 14, color: tokens.accent),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              (edge.sourceNodeId != null || edge.targetNodeId != null)
                  ? 'Smart Connector'
                  : 'Arrow',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: tokens.text,
                letterSpacing: AppTypography.menuItemTracking,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Text(
            '${edge.strokeWidth.round()}px · $routingLabel',
            style: AppTypography.mono(
              context,
              color: tokens.textMuted,
              fontSize: AppTypography.metadataSize,
              fontWeight: FontWeight.w500,
            ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
          ),
        ],
      ),
    );
  }
}

class _ContextMenuSwatchDot extends StatefulWidget {
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  const _ContextMenuSwatchDot({
    required this.color,
    required this.selected,
    required this.onTap,
  });

  @override
  State<_ContextMenuSwatchDot> createState() => _ContextMenuSwatchDotState();
}

class _ContextMenuSwatchDotState extends State<_ContextMenuSwatchDot> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _hovered ? 1.14 : 1.0,
          duration: AppMotion.durationFor(context, AppMotion.short),
          child: Container(
            width: 24,
            height: 24,
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: widget.selected
                    ? tokens.accent
                    : (_hovered ? tokens.panelBorder : Colors.transparent),
                width: widget.selected ? 2.0 : 1.0,
              ),
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: widget.color,
                shape: BoxShape.circle,
                border: Border.all(
                  color: tokens.panelBorder,
                  width: AppBorder.thin,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
