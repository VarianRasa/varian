import 'package:flutter/material.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_bezel_chrome.dart';
import 'package:varian/features/notes/state/obsidian_workspace_state.dart';

class ObsidianRibbon extends StatelessWidget {
  const ObsidianRibbon({
    required this.leftSidebarOpen,
    required this.onToggleLeftSidebar,
    required this.onQuickSwitcher,
    required this.onNewNote,
    required this.onDailyNote,
    required this.onOpenGraph,
    required this.onOpenCanvasBoards,
    required this.onOpenTemplates,
    required this.onCommandPalette,
    required this.onOpenTrash,
    required this.onBackToCanvas,
    required this.leftTab,
    required this.onSelectLeftTab,
    required this.onOpenSettings,
    this.loading = false,
    this.bezelMode = false,
    this.focusMode = false,
    this.onToggleFocusMode,
    super.key,
  });

  final bool leftSidebarOpen;
  final VoidCallback onToggleLeftSidebar;
  final VoidCallback onQuickSwitcher;
  final VoidCallback onNewNote;
  final VoidCallback? onDailyNote;
  final VoidCallback onOpenGraph;
  final VoidCallback onOpenCanvasBoards;
  final VoidCallback onOpenTemplates;
  final VoidCallback onCommandPalette;
  final VoidCallback onOpenTrash;
  final VoidCallback onBackToCanvas;
  final ObsidianLeftTab leftTab;
  final ValueChanged<ObsidianLeftTab> onSelectLeftTab;
  final VoidCallback onOpenSettings;
  final bool loading;
  final bool bezelMode;
  final bool focusMode;
  final VoidCallback? onToggleFocusMode;

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final bezelPalette = bezelMode ? CanvasBezelPalette.of(context) : null;
    final buttonSize = bezelMode ? UiButtonSize.sm : UiButtonSize.md;

    List<Widget> buildButtons({required bool useSpacer}) {
      final divider = Container(
        width: 18,
        height: 1,
        color: (bezelPalette?.foreground ?? tokens.panelBorder).withValues(
          alpha: bezelPalette != null ? 0.2 : 1.0,
        ),
      );
      final primary = <Widget>[
        const SizedBox(height: AppSpacing.xs),
        UiIconButton(
          key: const ValueKey('obsidian-toggle-left-sidebar'),
          tooltip: leftSidebarOpen ? 'Minimize sidebar' : 'Expand sidebar',
          icon: shadcn.LucideIcons.panelLeft,
          selected: leftSidebarOpen,
          size: buttonSize,
          onPressed: onToggleLeftSidebar,
        ),
        const SizedBox(height: AppSpacing.xs),
        divider,
        const SizedBox(height: AppSpacing.xs),
        if (bezelMode) ...[
          UiIconButton(
            key: const ValueKey('obsidian-ribbon-files'),
            tooltip: 'File explorer',
            icon: shadcn.LucideIcons.folder,
            selected: leftTab == ObsidianLeftTab.files,
            size: buttonSize,
            onPressed: () => onSelectLeftTab(ObsidianLeftTab.files),
          ),
          UiIconButton(
            key: const ValueKey('obsidian-ribbon-search'),
            tooltip: 'Search',
            icon: shadcn.LucideIcons.search,
            selected: leftTab == ObsidianLeftTab.search,
            size: buttonSize,
            onPressed: () => onSelectLeftTab(ObsidianLeftTab.search),
          ),
          UiIconButton(
            key: const ValueKey('obsidian-ribbon-bookmarks'),
            tooltip: 'Bookmarks',
            icon: shadcn.LucideIcons.bookmark,
            selected: leftTab == ObsidianLeftTab.bookmarks,
            size: buttonSize,
            onPressed: () => onSelectLeftTab(ObsidianLeftTab.bookmarks),
          ),
          UiIconButton(
            key: const ValueKey('obsidian-ribbon-new-note'),
            tooltip: 'New note',
            icon: shadcn.LucideIcons.squarePen,
            size: buttonSize,
            onPressed: onNewNote,
          ),
          const SizedBox(height: AppSpacing.xs),
          divider,
          const SizedBox(height: AppSpacing.xs),
        ],
        UiIconButton(
          key: const ValueKey('obsidian-quick-switcher-btn'),
          tooltip: 'Quick switcher (Ctrl+O)',
          icon: shadcn.LucideIcons.compass,
          size: buttonSize,
          onPressed: onQuickSwitcher,
        ),
        UiIconButton(
          key: const ValueKey('notes-daily-note-action'),
          tooltip: 'Open Daily Note',
          icon: shadcn.LucideIcons.calendarDays,
          size: buttonSize,
          onPressed: loading ? null : onDailyNote,
        ),
        UiIconButton(
          key: const ValueKey('obsidian-ribbon-graph'),
          tooltip: 'Knowledge graph',
          icon: shadcn.LucideIcons.hexagon,
          size: buttonSize,
          onPressed: onOpenGraph,
        ),
        UiIconButton(
          key: const ValueKey('notes-canvas-action'),
          tooltip: 'Notes Canvas',
          icon: shadcn.LucideIcons.layoutGrid,
          size: buttonSize,
          onPressed: onOpenCanvasBoards,
        ),
        UiIconButton(
          key: const ValueKey('obsidian-command-palette-btn'),
          tooltip: 'Command palette (Ctrl+P)',
          icon: shadcn.LucideIcons.terminal,
          size: buttonSize,
          onPressed: onCommandPalette,
        ),
      ];
      final secondary = <Widget>[
        if (bezelMode) ...[
          const SizedBox(height: AppSpacing.xs),
          divider,
          const SizedBox(height: AppSpacing.xs),
          UiIconButton(
            key: const ValueKey('notes-templates-action'),
            tooltip: 'Manage templates',
            icon: shadcn.LucideIcons.fileText,
            size: buttonSize,
            onPressed: onOpenTemplates,
          ),
          UiIconButton(
            key: const ValueKey('obsidian-ribbon-trash'),
            tooltip: 'Trash',
            icon: shadcn.LucideIcons.trash2,
            size: buttonSize,
            onPressed: onOpenTrash,
          ),
        ],
        UiIconButton(
          key: const ValueKey('obsidian-ribbon-settings'),
          tooltip: 'Settings',
          icon: shadcn.LucideIcons.settings,
          size: buttonSize,
          onPressed: onOpenSettings,
        ),
        UiIconButton(
          key: const ValueKey('obsidian-back-to-canvas'),
          tooltip: 'Back to Canvas',
          icon: shadcn.LucideIcons.chevronLeft,
          size: buttonSize,
          onPressed: onBackToCanvas,
        ),
        const SizedBox(height: AppSpacing.xs),
      ];

      if (!useSpacer) {
        return [
          ...primary,
          const SizedBox(height: AppSpacing.xs),
          ...secondary,
        ];
      }
      return [...primary, const Spacer(), ...secondary];
    }

    if (bezelMode) {
      return SingleChildScrollView(
        child: CanvasBezelConcaveSidePocket(
          key: const ValueKey('obsidian-ribbon'),
          side: SidebarPanelSide.left,
          width: 44,
          children: [
            Padding(
              padding: const EdgeInsets.only(left: 4),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: buildButtons(useSpacer: false),
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      key: const ValueKey('obsidian-ribbon'),
      width: 44,
      decoration: BoxDecoration(
        color: tokens.panel,
        border: BorderDirectional(
          end: BorderSide(color: tokens.panelBorder, width: AppBorder.thin),
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final canStretch = constraints.maxHeight >= 680;
          if (!canStretch) {
            return SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: buildButtons(useSpacer: false),
              ),
            );
          }
          return Column(children: buildButtons(useSpacer: true));
        },
      ),
    );
  }
}
