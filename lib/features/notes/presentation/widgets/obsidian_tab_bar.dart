import 'package:flutter/material.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:varian/app/responsive.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/features/notes/domain/workspace_note.dart';
import 'package:varian/features/notes/state/obsidian_workspace_state.dart';

class ObsidianTabItem {
  const ObsidianTabItem({required this.tabId, this.note, this.isDirty = false});

  final String tabId;
  final WorkspaceNote? note;
  final bool isDirty;
}

class ObsidianTabBar extends StatelessWidget {
  const ObsidianTabBar({
    required this.tabItems,
    required this.activeTabId,
    required this.rightSidebarOpen,
    required this.showLeftSidebarButton,
    required this.onToggleLeftSidebar,
    required this.onSelectTab,
    required this.onCloseTab,
    required this.onNewTab,
    required this.onToggleRightSidebar,
    this.routeLabel,
    this.trailingActions = const [],
    this.focusMode = false,
    this.onToggleFocusMode,
    super.key,
  });

  final List<ObsidianTabItem> tabItems;
  final String? activeTabId;
  final bool rightSidebarOpen;
  final bool showLeftSidebarButton;
  final VoidCallback onToggleLeftSidebar;
  final ValueChanged<String> onSelectTab;
  final ValueChanged<String> onCloseTab;
  final VoidCallback onNewTab;
  final VoidCallback onToggleRightSidebar;
  final String? routeLabel;
  final List<Widget> trailingActions;
  final bool focusMode;
  final VoidCallback? onToggleFocusMode;

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final seenNoteIds = <String>{};
    var seenEmpty = false;
    return Container(
      key: const ValueKey('obsidian-tab-bar'),
      height: 44,
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxs),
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
              tooltip: 'Expand sidebar',
              icon: shadcn.LucideIcons.panelLeft,
              size: UiButtonSize.sm,
              onPressed: onToggleLeftSidebar,
            ),
          ],
          if (routeLabel != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: 3,
                ),
                decoration: BoxDecoration(
                  color: tokens.panelElevated,
                  borderRadius: BorderRadius.circular(tokens.controlRadius),
                  border: Border.all(
                    color: tokens.panelBorder.withValues(alpha: 0.7),
                    width: AppBorder.thin,
                  ),
                ),
                child: Text(
                  routeLabel!,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: tokens.textMuted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          Expanded(
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxs),
              children: [
                for (final item in tabItems)
                  Builder(
                    builder: (_) {
                      final note = item.note;
                      final String keySuffix;
                      if (note == null) {
                        keySuffix = !seenEmpty ? 'empty' : item.tabId;
                        seenEmpty = true;
                      } else if (seenNoteIds.add(note.id)) {
                        keySuffix = note.id;
                      } else {
                        keySuffix = item.tabId;
                      }
                      return Padding(
                        padding: const EdgeInsets.only(right: AppSpacing.xs),
                        child: _TabChip(
                          note: note,
                          keySuffix: keySuffix,
                          active: item.tabId == activeTabId,
                          isDirty: item.isDirty,
                          onTap: () => onSelectTab(item.tabId),
                          onClose: () => onCloseTab(item.tabId),
                        ),
                      );
                    },
                  ),
                Center(
                  child: UiIconButton(
                    key: const ValueKey('obsidian-new-tab'),
                    tooltip: 'New tab',
                    icon: shadcn.LucideIcons.plus,
                    size: UiButtonSize.sm,
                    onPressed: onNewTab,
                  ),
                ),
              ],
            ),
          ),
          ...trailingActions,
          if (onToggleFocusMode != null)
            UiIconButton(
              key: const ValueKey('obsidian-focus-mode-toggle'),
              tooltip: focusMode ? 'Exit focus mode' : 'Minimize bars (Focus)',
              icon: focusMode
                  ? shadcn.LucideIcons.maximize2
                  : shadcn.LucideIcons.minimize2,
              selected: focusMode,
              size: UiButtonSize.sm,
              onPressed: onToggleFocusMode,
            ),
          UiIconButton(
            key: const ValueKey('obsidian-toggle-right-sidebar'),
            tooltip: rightSidebarOpen
                ? 'Minimize context panel'
                : 'Expand context panel',
            icon: shadcn.LucideIcons.panelRight,
            selected: rightSidebarOpen,
            size: UiButtonSize.sm,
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
    required this.keySuffix,
    required this.active,
    required this.isDirty,
    required this.onTap,
    required this.onClose,
  });

  final WorkspaceNote? note;
  final String keySuffix;
  final bool active;
  final bool isDirty;
  final VoidCallback onTap;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final label = note?.title ?? 'New tab';
    final radius = BorderRadius.circular(tokens.controlRadius);
    return Center(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: ValueKey('obsidian-tab-$keySuffix'),
          onTap: onTap,
          borderRadius: radius,
          child: AnimatedContainer(
            duration: AppMotion.durationFor(context, AppMotion.hover),
            curve: AppMotion.smoothCurve,
            height: 32,
            constraints: const BoxConstraints(minWidth: 108, maxWidth: 204),
            padding: const EdgeInsets.only(
              left: AppSpacing.sm,
              right: AppSpacing.xs,
            ),
            decoration: BoxDecoration(
              color: active ? tokens.panelElevated : Colors.transparent,
              borderRadius: radius,
              border: active
                  ? Border.all(
                      color: tokens.panelBorder.withValues(alpha: 0.85),
                      width: AppBorder.thin,
                    )
                  : null,
              boxShadow: active
                  ? AppShadows.secondaryControl(tokens, dark: isDark)
                  : const [],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  note == null
                      ? shadcn.LucideIcons.compass
                      : shadcn.LucideIcons.fileText,
                  size: 13,
                  color: active ? tokens.accent : tokens.textMuted,
                ),
                const SizedBox(width: AppSpacing.xs),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: active ? tokens.text : tokens.textMuted,
                      fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                    ),
                  ),
                ),
                if (isDirty) ...[
                  const SizedBox(width: AppSpacing.xs),
                  Tooltip(
                    message: 'Unsaved changes',
                    child: Container(
                      key: ValueKey('obsidian-tab-dirty-$keySuffix'),
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: tokens.accent,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ],
                const SizedBox(width: 2),
                Tooltip(
                  message: 'Close tab',
                  child: InkWell(
                    key: ValueKey('obsidian-close-tab-$keySuffix'),
                    onTap: onClose,
                    borderRadius: BorderRadius.circular(tokens.controlRadius),
                    child: SizedBox(
                      width: 24,
                      height: 24,
                      child: Center(
                        child: Icon(
                          shadcn.LucideIcons.x,
                          size: 12,
                          color: tokens.textMuted,
                        ),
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
    final buttonSize = narrow ? UiButtonSize.sm : UiButtonSize.md;
    return Container(
      height: 44,
      padding: EdgeInsets.symmetric(
        horizontal: narrow ? AppSpacing.xs : AppSpacing.sm,
      ),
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
          UiIconButton(
            key: const ValueKey('obsidian-history-back'),
            tooltip: 'Navigate back',
            icon: shadcn.LucideIcons.arrowLeft,
            size: buttonSize,
            onPressed: canGoBack ? onGoBack : null,
          ),
          UiIconButton(
            key: const ValueKey('obsidian-history-forward'),
            tooltip: 'Navigate forward',
            icon: shadcn.LucideIcons.arrowRight,
            size: buttonSize,
            onPressed: canGoForward ? onGoForward : null,
          ),
          const SizedBox(width: AppSpacing.xs),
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
                key: const ValueKey('obsidian-unsaved-indicator'),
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
            size: buttonSize,
            selected: isReading,
            onPressed: onToggleReadingMode,
          ),
          UiMenuButton<ObsidianViewMode>(
            key: const ValueKey('obsidian-view-mode-menu'),
            tooltip: 'Editor layout mode',
            icon: shadcn.LucideIcons.columns2,
            items: [
              UiMenuAction(
                value: ObsidianViewMode.livePreview,
                label: 'Live Preview',
                icon: shadcn.LucideIcons.sparkles,
                enabled: viewMode != ObsidianViewMode.livePreview,
              ),
              UiMenuAction(
                value: ObsidianViewMode.editing,
                label: 'Source (Editing)',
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
          if (!narrow) ...trailingActions,
        ],
      ),
    );
  }
}
