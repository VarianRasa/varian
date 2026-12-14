import 'package:flutter/material.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/features/notes/domain/note_markdown_metadata.dart';
import 'package:varian/features/notes/domain/workspace_note.dart';
import 'package:varian/features/notes/domain/workspace_note_links.dart';
import 'package:varian/features/notes/state/obsidian_workspace_state.dart';

class ObsidianStatusBar extends StatelessWidget {
  const ObsidianStatusBar({
    required this.accountLabel,
    required this.isLocalVault,
    required this.activeNote,
    required this.backlinkCount,
    required this.viewMode,
    required this.onBacklinksTap,
    required this.onToggleViewMode,
    required this.onOpenQuickSwitcher,
    required this.onOpenCommandPalette,
    required this.onBackToCanvas,
    this.liveMarkdownContent,
    this.onSelectViewMode,
    super.key,
  });

  final String accountLabel;
  final bool isLocalVault;
  final WorkspaceNote? activeNote;
  final String? liveMarkdownContent;
  final int backlinkCount;
  final ObsidianViewMode viewMode;
  final VoidCallback onBacklinksTap;
  final VoidCallback onToggleViewMode;
  final ValueChanged<ObsidianViewMode>? onSelectViewMode;
  final VoidCallback onOpenQuickSwitcher;
  final VoidCallback onOpenCommandPalette;
  final VoidCallback onBackToCanvas;

  static ({int words, int chars}) countStats(String text) {
    final body = parseNoteMarkdownMetadata(text).body;
    final clean = stripWorkspaceNoteIdMarkers(body);
    final trimmed = clean.trim();
    if (trimmed.isEmpty) return (words: 0, chars: clean.length);
    final words = trimmed
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .length;
    return (words: words, chars: clean.length);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final activeMarkdown = liveMarkdownContent ?? activeNote?.markdownContent;
    final stats = activeNote == null || activeMarkdown == null
        ? null
        : countStats(activeMarkdown);
    final modeLabel = switch (viewMode) {
      ObsidianViewMode.editing => 'Editing',
      ObsidianViewMode.livePreview => 'Live Preview',
      ObsidianViewMode.reading => 'Reading',
      ObsidianViewMode.split => 'Split',
    };
    final modeIcon = switch (viewMode) {
      ObsidianViewMode.reading => shadcn.LucideIcons.bookOpen,
      ObsidianViewMode.livePreview => shadcn.LucideIcons.sparkles,
      ObsidianViewMode.split => shadcn.LucideIcons.columns2,
      ObsidianViewMode.editing => shadcn.LucideIcons.pencil,
    };

    return Container(
      key: const ValueKey('obsidian-status-bar'),
      constraints: const BoxConstraints(
        minHeight: AppControlSize.minimumHitTarget + AppBorder.thin,
      ),
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      decoration: BoxDecoration(
        color: tokens.panel,
        border: Border(
          top: BorderSide(color: tokens.panelBorder, width: AppBorder.thin),
        ),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _StatusAction(
              icon: isLocalVault
                  ? shadcn.LucideIcons.hardDrive
                  : shadcn.LucideIcons.cloud,
              label: isLocalVault
                  ? 'Local Vault · $accountLabel'
                  : accountLabel,
              onTap: null,
            ),
            const SizedBox(width: AppSpacing.md),
            _StatusAction(
              icon: shadcn.LucideIcons.arrowLeft,
              label: 'Canvas Studio',
              onTap: onBackToCanvas,
            ),
            const SizedBox(width: AppSpacing.md),
            _StatusAction(
              icon: shadcn.LucideIcons.compass,
              label: 'Ctrl+O',
              onTap: onOpenQuickSwitcher,
            ),
            const SizedBox(width: AppSpacing.sm),
            _StatusAction(
              icon: shadcn.LucideIcons.terminal,
              label: 'Ctrl+P',
              onTap: onOpenCommandPalette,
            ),
            if (stats != null) ...[
              const SizedBox(width: AppSpacing.md),
              _StatusAction(
                key: const ValueKey('obsidian-status-backlinks'),
                icon: shadcn.LucideIcons.link2,
                label:
                    '$backlinkCount ${backlinkCount == 1 ? 'backlink' : 'backlinks'}',
                onTap: onBacklinksTap,
              ),
              const SizedBox(width: AppSpacing.md),
              if (MediaQuery.sizeOf(context).width >= 1000) ...[
                Text(
                  '${stats.words} ${stats.words == 1 ? 'word' : 'words'} · ${stats.chars} characters',
                  key: const ValueKey('obsidian-status-counts'),
                  style: Theme.of(
                    context,
                  ).textTheme.labelSmall?.copyWith(color: tokens.textMuted),
                ),
                const SizedBox(width: AppSpacing.md),
              ],
              if (onSelectViewMode != null)
                UiMenuButton<ObsidianViewMode>(
                  buttonKey: const ValueKey('obsidian-status-view-mode'),
                  tooltip: 'Editor view mode',
                  trigger: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minWidth: AppControlSize.minimumHitTarget,
                      minHeight: AppControlSize.minimumHitTarget,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.xs,
                      ),
                      child: _StatusLabel(icon: modeIcon, label: modeLabel),
                    ),
                  ),
                  items: [
                    UiMenuAction(
                      value: ObsidianViewMode.livePreview,
                      label: 'Live Preview',
                      icon: shadcn.LucideIcons.sparkles,
                      selected: viewMode == ObsidianViewMode.livePreview,
                    ),
                    UiMenuAction(
                      value: ObsidianViewMode.editing,
                      label: 'Source (Editing)',
                      icon: shadcn.LucideIcons.pencil,
                      selected: viewMode == ObsidianViewMode.editing,
                    ),
                    UiMenuAction(
                      value: ObsidianViewMode.split,
                      label: 'Split Source & Preview',
                      icon: shadcn.LucideIcons.columns2,
                      selected: viewMode == ObsidianViewMode.split,
                    ),
                    UiMenuAction(
                      value: ObsidianViewMode.reading,
                      label: 'Reading view',
                      icon: shadcn.LucideIcons.bookOpen,
                      selected: viewMode == ObsidianViewMode.reading,
                    ),
                  ],
                  onSelected: onSelectViewMode!,
                )
              else
                _StatusAction(
                  key: const ValueKey('obsidian-status-view-mode'),
                  icon: modeIcon,
                  label: modeLabel,
                  onTap: onToggleViewMode,
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _StatusLabel extends StatelessWidget {
  const _StatusLabel({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 12, color: tokens.textMuted),
        const SizedBox(width: 4),
        Text(
          label,
          style: Theme.of(
            context,
          ).textTheme.labelSmall?.copyWith(color: tokens.textMuted),
        ),
      ],
    );
  }
}

class _StatusAction extends StatelessWidget {
  const _StatusAction({
    required this.icon,
    required this.label,
    required this.onTap,
    super.key,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final content = _StatusLabel(icon: icon, label: label);
    if (onTap == null) return content;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.control),
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minWidth: AppControlSize.minimumHitTarget,
          minHeight: AppControlSize.minimumHitTarget,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
          child: content,
        ),
      ),
    );
  }
}
