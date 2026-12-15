import 'package:flutter/material.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:varian/app/localization/app_localizations.dart';
import 'package:varian/app/responsive.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/data/local/local_storage_service.dart';
import 'package:varian/features/home/presentation/widgets/note_deck_card.dart';
import 'package:varian/features/notes/domain/workspace_note.dart';

/// A trashed item in the deck language: same stacked-collage silhouette as
/// [SpaceDeckCard] but desaturated, dashed-edged, and quiet — with its own
/// Restore / Delete-forever actions instead of open/rename/archive.
class TrashDeckCard extends StatefulWidget {
  const TrashDeckCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.isNote,
    required this.onRestore,
    required this.onDeleteForever,
    this.canRestore = true,
    this.canDeleteForever = true,
    this.selected = false,
    this.onSelectionChanged,
  });

  /// Project name or note title.
  final String title;

  /// e.g. project update line, or note excerpt/date line.
  final String subtitle;

  final bool isNote;
  final VoidCallback onRestore;
  final VoidCallback onDeleteForever;
  final bool canRestore;
  final bool canDeleteForever;

  /// Bulk-selection state. The checkbox sits at the top-start corner of the
  /// card face; it is always visible (empty when unselected) so selection is
  /// discoverable without hover, and checked carries a filled accent.
  final bool selected;
  final ValueChanged<bool>? onSelectionChanged;

  @override
  State<TrashDeckCard> createState() => _TrashDeckCardState();
}

class _TrashDeckCardState extends State<TrashDeckCard> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final copy = CreativeStudioLocalizations.of(context);
    final muted = tokens.textMuted;
    final touchLayout = AppResponsive.usesTouchLayout(context);
    final lifted = _hovered || _focused || touchLayout;
    final seed = widget.title.hashCode;

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Focus(
        canRequestFocus: false,
        onFocusChange: (focused) => setState(() => _focused = focused),
        child: Semantics(
          container: true,
          label: copy.homeTrashItemSemantics(widget.title, widget.subtitle),
          explicitChildNodes: true,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Column(
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.sm),
                      child: AspectRatio(
                        aspectRatio: 1.32,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            _sheet(
                              context,
                              background: Color.lerp(
                                muted,
                                tokens.panelElevated,
                                .3,
                              )!,
                              width: .72,
                              height: .9,
                              turns: lifted
                                  ? .018
                                  : seed.isEven
                                  ? .024
                                  : -.02,
                            ),
                            _sheet(
                              context,
                              background: tokens.panelElevated,
                              width: .88,
                              height: .88,
                              turns: lifted
                                  ? 0
                                  : seed.isEven
                                  ? -.01
                                  : .012,
                              dashed: true,
                              child: _face(context, muted),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  SizedBox(
                    height: AppControlSize.regular,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppControlSize.compact,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            LucideIcons.trash2,
                            size: AppIconSize.small,
                            color: tokens.danger,
                          ),
                          const SizedBox(width: AppSpacing.xs),
                          Flexible(
                            child: Tooltip(
                              message: '${widget.title}\n${widget.subtitle}',
                              child: Text(
                                widget.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.bodySmall(
                                  context,
                                  color: tokens.textMuted,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              // Selection checkbox: always visible at the top-start corner
              // of the card face (empty box when unselected).
              Positioned(
                top: AppSpacing.sm,
                left: AppSpacing.sm,
                child: UiCheckbox(
                  key: ValueKey('trash-select-${widget.title}'),
                  value: widget.selected,
                  onChange: widget.onSelectionChanged,
                  semanticsLabel: copy.homeSelectTrashItemSemantics(
                    widget.title,
                  ),
                  hitTargetSize: AppControlSize.touch,
                ),
              ),
              // Per-item actions float at the top-end corner — clear of the
              // bottom label row — and fade in on hover/focus (always
              // visible on touch layouts).
              Positioned(
                top: AppSpacing.xs,
                right: AppSpacing.xs,
                child: AnimatedOpacity(
                  opacity: lifted ? 1 : 0,
                  duration: AppMotion.durationFor(context, AppMotion.hover),
                  child: IgnorePointer(
                    ignoring: !lifted,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        UiIconButton(
                          key: ValueKey('trash-restore-${widget.title}'),
                          icon: LucideIcons.rotateCcw,
                          tooltip: copy.homeRestoreTrashSemantics(widget.title),
                          size: UiButtonSize.md,
                          onPressed: widget.canRestore
                              ? widget.onRestore
                              : null,
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        UiIconButton(
                          key: ValueKey('trash-delete-${widget.title}'),
                          icon: LucideIcons.trash2,
                          tooltip: copy.homeDeleteTrashSemantics(widget.title),
                          size: UiButtonSize.md,
                          color: tokens.danger,
                          onPressed: widget.canDeleteForever
                              ? widget.onDeleteForever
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

  Widget _face(BuildContext context, Color muted) {
    final tokens = context.appTokens;
    return Padding(
      // Top padding clears the floating checkbox glyph (top-start) and the
      // restore/delete actions (top-end) so the content row sits below both.
      // The type glyph shares the title row to keep the fixed height inside
      // the smallest card without overflowing.
      padding: const EdgeInsets.fromLTRB(12, 30, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                // Align the small type glyph with the first title line.
                padding: const EdgeInsets.only(top: 2),
                child: Icon(
                  widget.isNote
                      ? LucideIcons.notebookPen
                      : LucideIcons.layoutGrid,
                  size: 14,
                  color: muted,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Flexible(
                child: Text(
                  widget.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'Playfair Display',
                    fontStyle: FontStyle.italic,
                    fontSize: 16,
                    height: 1.2,
                    color: tokens.textMuted,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Expanded(
            child: Text(
              widget.subtitle,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                height: 1.4,
                color: tokens.textMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sheet(
    BuildContext context, {
    required Color background,
    required double width,
    required double height,
    required double turns,
    bool dashed = false,
    Widget? child,
  }) {
    final tokens = context.appTokens;
    return FractionallySizedBox(
      widthFactor: width,
      heightFactor: height,
      child: AnimatedRotation(
        turns: turns,
        duration: AppMotion.durationFor(context, AppMotion.hover),
        curve: AppMotion.smoothCurve,
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(AppSpacing.xs),
            border: dashed
                ? Border.all(color: tokens.danger.withValues(alpha: .45))
                : null,
            boxShadow: [
              BoxShadow(
                color: tokens.raisedShadow.withValues(alpha: .14),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: child,
        ),
      ),
    );
  }
}

/// Builds the trash entries for the Trash tab: trashed projects first
/// (newest trashed on top), then deleted notes (newest deleted on top).
/// [notes] must be the provider's trash list (deleted notes never appear
/// in the active list). Pure and exported for tests.
List<({String title, String subtitle, bool isNote, String id})> trashEntriesOf({
  required List<LocalProjectMetadata> projects,
  required List<WorkspaceNote> notes,
}) {
  final trashedProjects =
      projects.where((p) => p.status == ProjectStatus.trashed).toList()..sort(
        (a, b) =>
            (b.trashedAt ?? b.updatedAt).compareTo(a.trashedAt ?? a.updatedAt),
      );
  final deletedNotes = notes.where((n) => n.deletedAt != null).toList()
    ..sort((a, b) => b.deletedAt!.compareTo(a.deletedAt!));
  return [
    for (final p in trashedProjects)
      (
        title: p.name,
        subtitle: _when(p.trashedAt ?? p.updatedAt),
        isNote: false,
        id: p.id,
      ),
    for (final n in deletedNotes)
      (
        title: n.title.trim().isEmpty ? 'Untitled note' : n.title,
        subtitle: noteExcerptOf(n.markdownContent).isEmpty
            ? _when(n.deletedAt!)
            : noteExcerptOf(n.markdownContent),
        isNote: true,
        id: n.id,
      ),
  ];
}

String _when(DateTime value) {
  final local = value.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${local.year}-${two(local.month)}-${two(local.day)} '
      '${two(local.hour)}:${two(local.minute)}';
}
