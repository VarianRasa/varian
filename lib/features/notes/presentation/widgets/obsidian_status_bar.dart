import 'package:flutter/material.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:varian/app/theme.dart';
import 'package:varian/features/notes/domain/workspace_note.dart';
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
    super.key,
  });

  final String accountLabel;
  final bool isLocalVault;
  final WorkspaceNote? activeNote;
  final int backlinkCount;
  final ObsidianViewMode viewMode;
  final VoidCallback onBacklinksTap;
  final VoidCallback onToggleViewMode;
  final VoidCallback onOpenQuickSwitcher;
  final VoidCallback onOpenCommandPalette;
  final VoidCallback onBackToCanvas;

  static ({int words, int chars}) countStats(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return (words: 0, chars: text.length);
    final words = trimmed
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .length;
    return (words: words, chars: text.length);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final stats = activeNote == null
        ? null
        : countStats(activeNote!.markdownContent);
    final modeLabel = switch (viewMode) {
      ObsidianViewMode.editing => 'Editing',
      ObsidianViewMode.reading => 'Reading',
      ObsidianViewMode.split => 'Split',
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
            ...[
              _StatusAction(
                icon: shadcn.LucideIcons.search,
                label: 'Ctrl+O',
                onTap: onOpenQuickSwitcher,
              ),
              const SizedBox(width: AppSpacing.sm),
              _StatusAction(
                icon: shadcn.LucideIcons.terminal,
                label: 'Ctrl+P',
                onTap: onOpenCommandPalette,
              ),
            ],
            const SizedBox(width: AppSpacing.md),
            if (stats != null) ...[
              _StatusAction(
                icon: shadcn.LucideIcons.link2,
                label:
                    '$backlinkCount ${backlinkCount == 1 ? 'backlink' : 'backlinks'}',
                onTap: onBacklinksTap,
              ),
              const SizedBox(width: AppSpacing.md),
              if (MediaQuery.sizeOf(context).width >= 1000)
                Text(
                  '${stats.words} ${stats.words == 1 ? 'word' : 'words'} · ${stats.chars} characters',
                  style: Theme.of(
                    context,
                  ).textTheme.labelSmall?.copyWith(color: tokens.textMuted),
                ),
              const SizedBox(width: AppSpacing.md),
              _StatusAction(
                icon: viewMode == ObsidianViewMode.reading
                    ? shadcn.LucideIcons.bookOpen
                    : shadcn.LucideIcons.pencil,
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

class _StatusAction extends StatelessWidget {
  const _StatusAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final content = Row(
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
