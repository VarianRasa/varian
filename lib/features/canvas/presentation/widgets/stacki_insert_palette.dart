import 'package:flutter/material.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;

import '../../../../app/theme.dart';
import '../../state/stacki_preview_provider.dart' show AtelierDragPayload;
import 'canvas_context_menu_primitives.dart';
import 'canvas_empty_context_menu.dart';

/// Stacki insert palette (batch 9 completion, study §5.12/§5.15):
/// a searchable quick-insert surface for Stacki mode that mirrors
/// the empty-canvas context menu's *Insert element* submenu as a
/// first-class palette — grouped, filterable, keyboard-friendly.
///
/// This is a presentation addition over the existing action enum:
/// selecting an entry returns the same [CanvasEmptyContextAction]
/// the context menu returns, so the surface's existing (already
/// inspect-vetoed) dispatch handles every tool spawn. While the
/// Stacki inspect gate is active the palette refuses to open
/// (mutations disabled) — the surface does not mount it, and this
/// widget asserts nothing itself (defense stays in the handlers).
///
/// The body is embeddable (merge plan, batch 3): the toolbar hosts it
/// directly in a dock follower via [onInsert] + [onFooterAction], so
/// the same widget serves the positioned dialog ([showStackiInsertPalette]),
/// the secondary-tap path, and the Atelier `+` dock panel. Width is
/// driven by the host (`width` null = shrink to available constraints;
/// the dialog wrapper passes the historical 340).
class StackiInsertPalette extends StatefulWidget {
  /// Live inspect/read-only state: when true every entry is
  /// disabled (mirrors the context menu's `canEdit`).
  final bool mutationsDisabled;

  /// Invoked with the chosen action (same enum the empty-canvas
  /// context menu returns). Null while disabled.
  final ValueChanged<CanvasEmptyContextAction> onInsert;

  /// Footer shortcut tapped (merge plan, batch 3): switches the dock
  /// to a secondary panel (Interactions, Code & attributes, Project
  /// settings, Audit, Help). Null hides the footer (dialog path).
  final ValueChanged<String>? onFooterAction;

  /// Host-driven width. Null = expand to the incoming constraints
  /// (follower); the dialog path passes 340.
  final double? width;

  /// Whether the search field grabs focus on mount. The dialog path
  /// autofocuses; the dock follower does not (it would fight the
  /// canvas keyboard focus handling asserted by the Escape tests).
  final bool autofocusSearch;

  const StackiInsertPalette({
    super.key,
    required this.mutationsDisabled,
    required this.onInsert,
    this.onFooterAction,
    this.width,
    this.autofocusSearch = true,
  });

  @override
  State<StackiInsertPalette> createState() => _StackiInsertPaletteState();
}

class _PaletteEntry {
  final CanvasEmptyContextAction action;
  final String label;
  final String group;
  final IconData icon;
  final List<String> keywords;

  const _PaletteEntry({
    required this.action,
    required this.label,
    required this.group,
    required this.icon,
    this.keywords = const [],
  });
}

const List<_PaletteEntry> _entries = [
  _PaletteEntry(
    action: CanvasEmptyContextAction.addRectangle,
    label: 'Rectangle',
    group: 'Shapes & Flow',
    icon: Icons.rectangle_outlined,
    keywords: ['box', 'shape'],
  ),
  _PaletteEntry(
    action: CanvasEmptyContextAction.addEllipse,
    label: 'Ellipse',
    group: 'Shapes & Flow',
    icon: Icons.circle_outlined,
    keywords: ['oval', 'circle'],
  ),
  _PaletteEntry(
    action: CanvasEmptyContextAction.addDiamond,
    label: 'Diamond',
    group: 'Shapes & Flow',
    icon: Icons.diamond_outlined,
  ),
  _PaletteEntry(
    action: CanvasEmptyContextAction.addCylinder,
    label: 'Database',
    group: 'Shapes & Flow',
    icon: Icons.storage_outlined,
    keywords: ['cylinder', 'db'],
  ),
  _PaletteEntry(
    action: CanvasEmptyContextAction.addDiagramShape,
    label: 'Diagram Shape',
    group: 'Shapes & Flow',
    icon: Icons.pentagon_outlined,
  ),
  _PaletteEntry(
    action: CanvasEmptyContextAction.addText,
    label: 'Text',
    group: 'Notes & Blocks',
    icon: Icons.text_fields,
    keywords: ['type', 'label'],
  ),
  _PaletteEntry(
    action: CanvasEmptyContextAction.addStickyNote,
    label: 'Sticky Note',
    group: 'Notes & Blocks',
    icon: Icons.sticky_note_2_outlined,
    keywords: ['note', 'post-it'],
  ),
  _PaletteEntry(
    action: CanvasEmptyContextAction.addDocument,
    label: 'Document',
    group: 'Notes & Blocks',
    icon: Icons.description_outlined,
  ),
  _PaletteEntry(
    action: CanvasEmptyContextAction.addCodeBlock,
    label: 'Code Block',
    group: 'Notes & Blocks',
    icon: Icons.code,
    keywords: ['code', 'snippet'],
  ),
  _PaletteEntry(
    action: CanvasEmptyContextAction.addMathNode,
    label: 'Math Card',
    group: 'Notes & Blocks',
    icon: Icons.functions,
    keywords: ['math', 'equation'],
  ),
  _PaletteEntry(
    action: CanvasEmptyContextAction.addFrame,
    label: 'Frame',
    group: 'Layout & Data',
    icon: Icons.crop_outlined,
    keywords: ['artboard', 'container'],
  ),
  _PaletteEntry(
    action: CanvasEmptyContextAction.addTodoList,
    label: 'To-do List',
    group: 'Layout & Data',
    icon: Icons.checklist,
    keywords: ['todo', 'tasks'],
  ),
  _PaletteEntry(
    action: CanvasEmptyContextAction.addTableGrid,
    label: 'Table Matrix',
    group: 'Layout & Data',
    icon: Icons.table_chart_outlined,
    keywords: ['table', 'grid'],
  ),
  _PaletteEntry(
    action: CanvasEmptyContextAction.addColumnContainer,
    label: 'Column Card',
    group: 'Layout & Data',
    icon: Icons.view_column_outlined,
    keywords: ['kanban', 'column'],
  ),
  _PaletteEntry(
    action: CanvasEmptyContextAction.addChart,
    label: 'Chart',
    group: 'Layout & Data',
    icon: Icons.bar_chart,
    keywords: ['graph', 'data'],
  ),
  _PaletteEntry(
    action: CanvasEmptyContextAction.addDrawingPaper,
    label: 'Drawing Paper',
    group: 'Media & Studio',
    icon: Icons.draw_outlined,
    keywords: ['sketch', 'paper'],
  ),
  _PaletteEntry(
    action: CanvasEmptyContextAction.addColorSwatch,
    label: 'Color Swatch',
    group: 'Media & Studio',
    icon: Icons.palette_outlined,
    keywords: ['color', 'swatch'],
  ),
  _PaletteEntry(
    action: CanvasEmptyContextAction.addFileCard,
    label: 'File Card',
    group: 'Media & Studio',
    icon: Icons.insert_drive_file_outlined,
    keywords: ['file', 'upload'],
  ),
  _PaletteEntry(
    action: CanvasEmptyContextAction.addLinkCard,
    label: 'Link Bookmark',
    group: 'Media & Studio',
    icon: Icons.link,
    keywords: ['url', 'bookmark'],
  ),
];

class _StackiInsertPaletteState extends State<StackiInsertPalette> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool _matches(_PaletteEntry e) {
    if (_query.isEmpty) return true;
    final q = _query.toLowerCase();
    return e.label.toLowerCase().contains(q) ||
        e.group.toLowerCase().contains(q) ||
        e.keywords.any((k) => k.toLowerCase().contains(q));
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final filtered = _entries.where(_matches).toList(growable: false);
    final groups = <String, List<_PaletteEntry>>{};
    for (final e in filtered) {
      groups.putIfAbsent(e.group, () => []).add(e);
    }
    return CanvasMenuSurface(
      semanticsLabel: 'Insert element palette',
      child: SizedBox(
        width: widget.width,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.md,
                AppSpacing.md,
                AppSpacing.sm,
              ),
              child: Row(
                children: [
                  Icon(
                    LucideIcons.plus,
                    size: AppIconSize.regular,
                    color: tokens.textMuted,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      'Insert element',
                      style: TextStyle(
                        color: tokens.text,
                        fontSize: AppTypography.labelSize,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (widget.mutationsDisabled)
                    Text(
                      'Inspecting',
                      style: TextStyle(
                        color: tokens.textMuted,
                        fontSize: AppTypography.metadataSize,
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              child: TextField(
                key: const ValueKey('stacki-insert-search'),
                controller: _searchController,
                autofocus: widget.autofocusSearch,
                enabled: !widget.mutationsDisabled,
                decoration: const InputDecoration(
                  isDense: true,
                  hintText: 'Search elements…',
                  prefixIcon: Icon(Icons.search, size: 16),
                ),
                onChanged: (v) => setState(() => _query = v.trim()),
              ),
            ),
            Flexible(
              child: filtered.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      child: Text(
                        'No matching elements',
                        style: TextStyle(color: tokens.textMuted),
                      ),
                    )
                  : SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(
                        vertical: AppSpacing.xs,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final group in groups.entries) ...[
                            Padding(
                              padding: const EdgeInsets.fromLTRB(
                                AppSpacing.md,
                                AppSpacing.sm,
                                AppSpacing.md,
                                AppSpacing.xxs,
                              ),
                              child: Text(
                                group.key,
                                style: TextStyle(
                                  color: tokens.textMuted,
                                  fontSize: AppTypography.metadataSize,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing:
                                      AppTypography.menuSectionTracking,
                                ),
                              ),
                            ),
                            for (final entry in group.value)
                              _PaletteRow(
                                entry: entry,
                                enabled: !widget.mutationsDisabled,
                                onTap: () => widget.onInsert(entry.action),
                              ),
                          ],
                        ],
                      ),
                    ),
            ),
            if (widget.onFooterAction != null && _query.isEmpty) ...[
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: AppSpacing.xs,
                ),
                child: Wrap(
                  spacing: AppSpacing.xxs,
                  runSpacing: AppSpacing.xxs,
                  children: [
                    for (final entry in _footerEntries)
                      Semantics(
                        button: true,
                        label: 'Open ${entry.label}',
                        child: InkWell(
                          key: ValueKey('stacki-insert-footer-${entry.id}'),
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                          onTap: () => widget.onFooterAction!(entry.id),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.sm,
                              vertical: AppSpacing.xs,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  entry.icon,
                                  size: AppIconSize.compact,
                                  color: tokens.accent,
                                ),
                                const SizedBox(width: AppSpacing.xxs),
                                Text(
                                  entry.label,
                                  style: TextStyle(
                                    color: tokens.text,
                                    fontSize: AppTypography.metadataSize,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Footer shortcuts shown at the bottom of the dock-hosted palette
/// (merge plan, batch 3): cross-links to the secondary Atelier panels.
/// `id` is the `AtelierPanel` enum name the host switches to.
class _FooterEntry {
  final String id;
  final String label;
  final IconData icon;

  const _FooterEntry({
    required this.id,
    required this.label,
    required this.icon,
  });
}

const List<_FooterEntry> _footerEntries = [
  _FooterEntry(
    id: 'interactions',
    label: 'Interactions',
    icon: LucideIcons.zap,
  ),
  _FooterEntry(
    id: 'codeAttributes',
    label: 'Code & attributes',
    icon: LucideIcons.code,
  ),
  _FooterEntry(
    id: 'projectSettings',
    label: 'Project settings',
    icon: LucideIcons.settings,
  ),
  _FooterEntry(id: 'audit', label: 'Audit', icon: LucideIcons.shieldCheck),
  _FooterEntry(
    id: 'help',
    label: 'Help & shortcuts',
    icon: LucideIcons.circleHelp,
  ),
];

class _PaletteRow extends StatelessWidget {
  final _PaletteEntry entry;
  final bool enabled;
  final VoidCallback onTap;

  const _PaletteRow({
    required this.entry,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final row = Semantics(
      button: true,
      enabled: enabled,
      label: entry.label,
      child: InkWell(
        onTap: enabled ? onTap : null,
        child: Container(
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
          child: Row(
            children: [
              Icon(
                entry.icon,
                size: AppIconSize.regular,
                color: enabled
                    ? tokens.textMuted
                    : tokens.textMuted.withValues(alpha: 0.4),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Text(
                  entry.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: enabled ? tokens.text : tokens.textMuted,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    // Drag source (merge plan, batch 8): dragging a tile onto the
    // canvas inserts at the drop position on the active page; the
    // surface's DragTarget consumes. Tap-to-insert stays the
    // fallback. Disabled while inspecting (mutationsDisabled).
    if (!enabled) return row;
    return Draggable<AtelierDragPayload>(
      data: AtelierDragPayload.insert(entry.action.name),
      feedback: Material(
        color: tokens.panel,
        elevation: 6,
        borderRadius: BorderRadius.circular(tokens.controlRadius),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 220),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(entry.icon, size: AppIconSize.regular, color: tokens.accent),
              const SizedBox(width: AppSpacing.sm),
              Flexible(
                child: Text(
                  entry.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: tokens.text,
                    fontSize: AppTypography.bodySmallSize,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      childWhenDragging: Opacity(opacity: 0.4, child: row),
      child: row,
    );
  }
}

/// Opens the Stacki insert palette as a positioned dialog and
/// returns the chosen action (null = dismissed). The empty-canvas
/// context menu remains the primary path; this palette is the
/// Stacki-mode quick-insert surface (study §5.12/§5.15).
Future<CanvasEmptyContextAction?> showStackiInsertPalette({
  required BuildContext context,
  required Offset position,
  required bool mutationsDisabled,
}) {
  return showCanvasContextMenuDialog<CanvasEmptyContextAction>(
    context: context,
    barrierLabel: 'Insert element palette',
    pageBuilder: (_) => Stack(
      children: [
        Positioned(
          left: position.dx.clamp(8.0, double.infinity),
          top: position.dy.clamp(8.0, double.infinity),
          child: StackiInsertPalette(
            mutationsDisabled: mutationsDisabled,
            width: 340,
            onInsert: (action) => Navigator.of(context).pop(action),
          ),
        ),
      ],
    ),
  );
}
