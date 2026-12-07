import 'package:flutter/material.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:varian/app/responsive.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/features/notes/domain/workspace_note.dart';
import 'package:varian/features/notes/state/obsidian_workspace_state.dart';

class ObsidianTabBar extends StatelessWidget {
  const ObsidianTabBar({
    required this.openTabs,
    required this.activeNoteId,
    required this.rightSidebarOpen,
    required this.showLeftSidebarButton,
    required this.onToggleLeftSidebar,
    required this.onSelectTab,
    required this.onCloseTab,
    required this.onNewTab,
    required this.onToggleRightSidebar,
    this.routeLabel,
    this.trailingActions = const [],
    super.key,
  });

  final List<WorkspaceNote> openTabs;
  final String? activeNoteId;
  final bool rightSidebarOpen;
  final bool showLeftSidebarButton;
  final VoidCallback onToggleLeftSidebar;
  final ValueChanged<String> onSelectTab;
  final ValueChanged<String> onCloseTab;
  final VoidCallback onNewTab;
  final VoidCallback onToggleRightSidebar;
  final String? routeLabel;
  final List<Widget> trailingActions;

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Container(
      key: const ValueKey('obsidian-tab-bar'),
      height: 44,
      decoration: BoxDecoration(
        color: tokens.panel,
        border: Border(
          bottom: BorderSide(color: tokens.panelBorder, width: AppBorder.thin),
        ),
      ),
      child: Row(
        children: [
          if (showLeftSidebarButton) ...[
            const SizedBox(width: AppSpacing.xs),
            UiIconButton(
              tooltip: 'Toggle sidebar',
              icon: shadcn.LucideIcons.panelLeft,
              onPressed: onToggleLeftSidebar,
            ),
          ],
          if (routeLabel != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
              child: Text(
                routeLabel!,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: tokens.textMuted,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          Expanded(
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final note in openTabs)
                  _TabChip(
                    note: note,
                    active: note.id == activeNoteId,
                    onTap: () => onSelectTab(note.id),
                    onClose: () => onCloseTab(note.id),
                  ),
                Center(
                  child: UiIconButton(
                    key: const ValueKey('obsidian-new-tab'),
                    tooltip: 'New tab',
                    icon: shadcn.LucideIcons.plus,
                    onPressed: onNewTab,
                  ),
                ),
              ],
            ),
          ),
          ...trailingActions,
          UiIconButton(
            key: const ValueKey('obsidian-toggle-right-sidebar'),
            tooltip: rightSidebarOpen ? 'Hide right panel' : 'Show right panel',
            icon: shadcn.LucideIcons.panelRight,
            selected: rightSidebarOpen,
            onPressed: onToggleRightSidebar,
          ),
          const SizedBox(width: AppSpacing.xs),
        ],
      ),
    );
  }
}

class _TabChip extends StatelessWidget {
  const _TabChip({
    required this.note,
    required this.active,
    required this.onTap,
    required this.onClose,
  });

  final WorkspaceNote note;
  final bool active;
  final VoidCallback onTap;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Material(
      color: active ? tokens.canvas : Colors.transparent,
      child: InkWell(
        key: ValueKey('obsidian-tab-${note.id}'),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minWidth: 110, maxWidth: 200),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
          decoration: BoxDecoration(
            border: Border(
              right: BorderSide(
                color: tokens.panelBorder,
                width: AppBorder.thin,
              ),
              top: BorderSide(
                color: active ? tokens.accent : Colors.transparent,
                width: 2,
              ),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                shadcn.LucideIcons.fileText,
                size: 13,
                color: active ? tokens.text : tokens.textMuted,
              ),
              const SizedBox(width: AppSpacing.xs),
              Flexible(
                child: Text(
                  note.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: active ? tokens.text : tokens.textMuted,
                    fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              InkWell(
                key: ValueKey('obsidian-close-tab-${note.id}'),
                onTap: onClose,
                borderRadius: BorderRadius.circular(4),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minWidth: AppControlSize.minimumHitTarget,
                    minHeight: AppControlSize.minimumHitTarget,
                  ),
                  child: Icon(
                    shadcn.LucideIcons.x,
                    size: 12,
                    color: tokens.textMuted,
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

class ObsidianPaneSubheader extends StatelessWidget {
  const ObsidianPaneSubheader({
    required this.canGoBack,
    required this.canGoForward,
    required this.onGoBack,
    required this.onGoForward,
    required this.breadcrumb,
    required this.viewMode,
    required this.onToggleReadingMode,
    required this.onSelectViewMode,
    this.isSaving = false,
    this.isDirty = false,
    this.trailingActions = const [],
    super.key,
  });

  final bool canGoBack;
  final bool canGoForward;
  final VoidCallback onGoBack;
  final VoidCallback onGoForward;
  final String breadcrumb;
  final ObsidianViewMode viewMode;
  final VoidCallback onToggleReadingMode;
  final ValueChanged<ObsidianViewMode> onSelectViewMode;
  final bool isSaving;
  final bool isDirty;
  final List<Widget> trailingActions;

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final narrow = AppResponsive.isNarrow(context);
    final isReading = viewMode == ObsidianViewMode.reading;
    return Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
      decoration: BoxDecoration(
        color: tokens.canvas,
        border: Border(
          bottom: BorderSide(
            color: tokens.panelBorder.withValues(alpha: 0.6),
            width: AppBorder.thin,
          ),
        ),
      ),
      child: Row(
        children: [
          if (!narrow) ...[
            UiIconButton(
              key: const ValueKey('obsidian-history-back'),
              tooltip: 'Navigate back',
              icon: shadcn.LucideIcons.arrowLeft,
              onPressed: canGoBack ? onGoBack : null,
            ),
            UiIconButton(
              key: const ValueKey('obsidian-history-forward'),
              tooltip: 'Navigate forward',
              icon: shadcn.LucideIcons.arrowRight,
              onPressed: canGoForward ? onGoForward : null,
            ),
            const SizedBox(width: AppSpacing.xs),
          ],
          Expanded(
            child: Text(
              breadcrumb,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(
                context,
              ).textTheme.labelSmall?.copyWith(color: tokens.textMuted),
            ),
          ),
          if (isSaving)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: AppSpacing.xs),
              child: UiProgressIndicator(
                semanticsLabel: 'Saving note',
                size: 14,
              ),
            )
          else if (isDirty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
              child: Text(
                'Unsaved',
                style: Theme.of(
                  context,
                ).textTheme.labelSmall?.copyWith(color: tokens.textMuted),
              ),
            ),
          UiIconButton(
            key: const ValueKey('note-source-preview-toggle'),
            tooltip: isReading
                ? 'Switch to Editing view'
                : 'Switch to Reading view',
            icon: isReading
                ? shadcn.LucideIcons.pencil
                : shadcn.LucideIcons.bookOpen,
            selected: isReading,
            onPressed: onToggleReadingMode,
          ),
          if (!narrow) ...[
            UiMenuButton<ObsidianViewMode>(
              key: const ValueKey('obsidian-view-mode-menu'),
              tooltip: 'Editor layout mode',
              icon: shadcn.LucideIcons.columns2,
              items: [
                UiMenuAction(
                  value: ObsidianViewMode.editing,
                  label: 'Editing (Single pane)',
                  icon: shadcn.LucideIcons.pencil,
                  enabled: viewMode != ObsidianViewMode.editing,
                ),
                UiMenuAction(
                  value: ObsidianViewMode.reading,
                  label: 'Reading view',
                  icon: shadcn.LucideIcons.bookOpen,
                  enabled: viewMode != ObsidianViewMode.reading,
                ),
                UiMenuAction(
                  value: ObsidianViewMode.split,
                  label: 'Split Source & Preview',
                  icon: shadcn.LucideIcons.columns2,
                  enabled: viewMode != ObsidianViewMode.split,
                ),
              ],
              onSelected: onSelectViewMode,
            ),
            ...trailingActions,
          ],
        ],
      ),
    );
  }
}
