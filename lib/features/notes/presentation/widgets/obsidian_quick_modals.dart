import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:varian/app/responsive.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/features/notes/domain/workspace_note.dart';
import 'package:varian/features/notes/domain/workspace_note_folder.dart';

class ObsidianPaletteCommand {
  const ObsidianPaletteCommand({
    required this.id,
    required this.label,
    required this.icon,
    required this.onExecute,
    this.shortcutHint,
  });

  final String id;
  final String label;
  final IconData icon;
  final VoidCallback onExecute;
  final String? shortcutHint;
}

class ObsidianQuickSwitcherDialog extends StatefulWidget {
  const ObsidianQuickSwitcherDialog({
    required this.notes,
    required this.folders,
    required this.onSelectNote,
    required this.onCreateNote,
    super.key,
  });

  final List<WorkspaceNote> notes;
  final List<WorkspaceNoteFolder> folders;
  final ValueChanged<WorkspaceNote> onSelectNote;
  final ValueChanged<String> onCreateNote;

  @override
  State<ObsidianQuickSwitcherDialog> createState() =>
      _ObsidianQuickSwitcherDialogState();
}

class _ObsidianQuickSwitcherDialogState
    extends State<ObsidianQuickSwitcherDialog> {
  String _query = '';
  int _selectedIndex = 0;

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final folderById = {for (final f in widget.folders) f.id: f.name};
    final needle = _query.trim().toLowerCase();
    final filtered = widget.notes
        .where(
          (note) =>
              needle.isEmpty ||
              note.title.toLowerCase().contains(needle) ||
              (note.folderId != null &&
                  (folderById[note.folderId]?.toLowerCase().contains(needle) ??
                      false)),
        )
        .take(25)
        .toList(growable: false);
    final showCreate =
        needle.isNotEmpty &&
        !filtered.any((n) => n.title.trim().toLowerCase() == needle);
    final totalCount = filtered.length + (showCreate ? 1 : 0);
    final activeIdx = totalCount == 0
        ? 0
        : _selectedIndex.clamp(0, totalCount - 1);

    void activateSelected() {
      if (totalCount == 0) return;
      if (activeIdx < filtered.length) {
        final chosen = filtered[activeIdx];
        Navigator.of(context).pop();
        widget.onSelectNote(chosen);
      } else if (showCreate) {
        final title = _query.trim();
        Navigator.of(context).pop();
        widget.onCreateNote(title);
      }
    }

    return UiDialog(
      semanticsLabel: 'Quick switcher',
      constraints: AppResponsive.dialogConstraints(
        context,
        maxWidth: 540,
        maxHeight: 460,
      ),
      builder: (dialogContext, _) => CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.arrowDown): () => setState(
            () {
              if (totalCount > 0) _selectedIndex = (activeIdx + 1) % totalCount;
            },
          ),
          const SingleActivator(LogicalKeyboardKey.arrowUp): () => setState(() {
            if (totalCount > 0) {
              _selectedIndex = (activeIdx - 1 + totalCount) % totalCount;
            }
          }),
        },
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              UiTextField(
                key: const ValueKey('obsidian-quick-switcher-input'),
                autofocus: true,
                prefix: const Icon(shadcn.LucideIcons.search),
                hint: 'Find or create a note…',
                onChanged: (value) => setState(() {
                  _query = value;
                  _selectedIndex = 0;
                }),
                onSubmitted: (_) => activateSelected(),
              ),
              const SizedBox(height: AppSpacing.sm),
              Flexible(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 330),
                  child: totalCount == 0
                      ? Padding(
                          padding: const EdgeInsets.all(AppSpacing.lg),
                          child: Text(
                            'Type a note title to search or create.',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: tokens.textMuted),
                          ),
                        )
                      : ListView.builder(
                          shrinkWrap: true,
                          itemCount: totalCount,
                          itemBuilder: (context, idx) {
                            if (idx >= filtered.length) {
                              return AppInteractiveRow(
                                key: const ValueKey('quick-switcher-create'),
                                selected: idx == activeIdx,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: AppSpacing.md,
                                  vertical: AppSpacing.sm,
                                ),
                                onTap: () {
                                  final title = _query.trim();
                                  Navigator.of(context).pop();
                                  widget.onCreateNote(title);
                                },
                                child: Row(
                                  children: [
                                    Icon(
                                      shadcn.LucideIcons.plus,
                                      size: 15,
                                      color: tokens.accent,
                                    ),
                                    const SizedBox(width: AppSpacing.sm),
                                    Expanded(
                                      child: Text(
                                        'Create "${_query.trim()}"',
                                        style: TextStyle(color: tokens.text),
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            }
                            final note = filtered[idx];
                            final folderName = note.folderId == null
                                ? null
                                : folderById[note.folderId];
                            return AppInteractiveRow(
                              key: ValueKey('quick-switcher-note-${note.id}'),
                              selected: idx == activeIdx,
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.md,
                                vertical: AppSpacing.sm,
                              ),
                              onTap: () {
                                Navigator.of(context).pop();
                                widget.onSelectNote(note);
                              },
                              child: Row(
                                children: [
                                  Icon(
                                    shadcn.LucideIcons.fileText,
                                    size: 14,
                                    color: tokens.textMuted,
                                  ),
                                  const SizedBox(width: AppSpacing.sm),
                                  Expanded(
                                    child: Text(
                                      note.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(color: tokens.text),
                                    ),
                                  ),
                                  if (folderName != null)
                                    Text(
                                      folderName,
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall
                                          ?.copyWith(color: tokens.textMuted),
                                    ),
                                ],
                              ),
                            );
                          },
                        ),
                ),
              ),
              const AppDivider(
                padding: EdgeInsets.symmetric(vertical: AppSpacing.xs),
              ),
              Text(
                'Enter to open · ↑↓ to navigate · Esc to close',
                style: Theme.of(
                  context,
                ).textTheme.labelSmall?.copyWith(color: tokens.textMuted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ObsidianCommandPaletteDialog extends StatefulWidget {
  const ObsidianCommandPaletteDialog({required this.commands, super.key});

  final List<ObsidianPaletteCommand> commands;

  @override
  State<ObsidianCommandPaletteDialog> createState() =>
      _ObsidianCommandPaletteDialogState();
}

class _ObsidianCommandPaletteDialogState
    extends State<ObsidianCommandPaletteDialog> {
  String _query = '';
  int _selectedIndex = 0;

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final needle = _query.trim().toLowerCase();
    final filtered = widget.commands
        .where(
          (cmd) => needle.isEmpty || cmd.label.toLowerCase().contains(needle),
        )
        .toList(growable: false);
    final activeIdx = filtered.isEmpty
        ? 0
        : _selectedIndex.clamp(0, filtered.length - 1);

    void runSelected() {
      if (filtered.isEmpty) return;
      final cmd = filtered[activeIdx];
      Navigator.of(context).pop();
      cmd.onExecute();
    }

    return UiDialog(
      semanticsLabel: 'Command palette',
      constraints: AppResponsive.dialogConstraints(
        context,
        maxWidth: 540,
        maxHeight: 480,
      ),
      builder: (dialogContext, _) => CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.arrowDown): () =>
              setState(() {
                if (filtered.isNotEmpty) {
                  _selectedIndex = (activeIdx + 1) % filtered.length;
                }
              }),
          const SingleActivator(LogicalKeyboardKey.arrowUp): () => setState(() {
            if (filtered.isNotEmpty) {
              _selectedIndex =
                  (activeIdx - 1 + filtered.length) % filtered.length;
            }
          }),
        },
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              UiTextField(
                key: const ValueKey('obsidian-command-palette-input'),
                autofocus: true,
                prefix: const Icon(shadcn.LucideIcons.terminal),
                hint: 'Type a command…',
                onChanged: (value) => setState(() {
                  _query = value;
                  _selectedIndex = 0;
                }),
                onSubmitted: (_) => runSelected(),
              ),
              const SizedBox(height: AppSpacing.sm),
              Flexible(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 340),
                  child: filtered.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.all(AppSpacing.lg),
                          child: Text(
                            'No matching commands.',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: tokens.textMuted),
                          ),
                        )
                      : ListView.builder(
                          shrinkWrap: true,
                          itemCount: filtered.length,
                          itemBuilder: (context, idx) {
                            final cmd = filtered[idx];
                            return AppInteractiveRow(
                              key: ValueKey('command-palette-${cmd.id}'),
                              selected: idx == activeIdx,
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.md,
                                vertical: AppSpacing.sm,
                              ),
                              onTap: () {
                                Navigator.of(context).pop();
                                cmd.onExecute();
                              },
                              child: Row(
                                children: [
                                  Icon(
                                    cmd.icon,
                                    size: 14,
                                    color: tokens.textMuted,
                                  ),
                                  const SizedBox(width: AppSpacing.sm),
                                  Expanded(
                                    child: Text(
                                      cmd.label,
                                      style: TextStyle(color: tokens.text),
                                    ),
                                  ),
                                  if (cmd.shortcutHint != null)
                                    UiBadge(
                                      cmd.shortcutHint!,
                                      variant: UiBadgeVariant.secondary,
                                    ),
                                ],
                              ),
                            );
                          },
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
