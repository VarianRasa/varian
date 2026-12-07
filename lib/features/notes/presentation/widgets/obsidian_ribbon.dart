import 'package:flutter/material.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';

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
    this.loading = false,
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
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Container(
      key: const ValueKey('obsidian-ribbon'),
      width: 44,
      decoration: BoxDecoration(
        color: tokens.panel,
        border: Border(
          right: BorderSide(color: tokens.panelBorder, width: AppBorder.thin),
        ),
      ),
      child: Column(
        children: [
          const SizedBox(height: AppSpacing.xs),
          UiIconButton(
            key: const ValueKey('obsidian-toggle-left-sidebar'),
            tooltip: leftSidebarOpen ? 'Hide sidebar' : 'Show sidebar',
            icon: shadcn.LucideIcons.panelLeft,
            selected: leftSidebarOpen,
            size: UiButtonSize.sm,
            onPressed: onToggleLeftSidebar,
          ),
          const SizedBox(height: AppSpacing.xs),
          Container(width: 22, height: 1, color: tokens.panelBorder),
          const SizedBox(height: AppSpacing.xs),
          UiIconButton(
            key: const ValueKey('obsidian-quick-switcher-btn'),
            tooltip: 'Quick switcher (Ctrl+O)',
            icon: shadcn.LucideIcons.search,
            size: UiButtonSize.sm,
            onPressed: onQuickSwitcher,
          ),
          UiIconButton(
            key: const ValueKey('obsidian-ribbon-new-note'),
            tooltip: 'New note',
            icon: shadcn.LucideIcons.squarePen,
            size: UiButtonSize.sm,
            onPressed: onNewNote,
          ),
          UiIconButton(
            key: const ValueKey('notes-daily-note-action'),
            tooltip: 'Open Daily Note',
            icon: shadcn.LucideIcons.calendarDays,
            size: UiButtonSize.sm,
            onPressed: loading ? null : onDailyNote,
          ),
          UiIconButton(
            key: const ValueKey('obsidian-ribbon-graph'),
            tooltip: 'Knowledge graph',
            icon: shadcn.LucideIcons.hexagon,
            size: UiButtonSize.sm,
            onPressed: onOpenGraph,
          ),
          UiIconButton(
            key: const ValueKey('notes-canvas-action'),
            tooltip: 'Notes Canvas',
            icon: shadcn.LucideIcons.layoutGrid,
            size: UiButtonSize.sm,
            onPressed: onOpenCanvasBoards,
          ),
          UiIconButton(
            key: const ValueKey('notes-templates-action'),
            tooltip: 'Manage templates',
            icon: shadcn.LucideIcons.fileText,
            size: UiButtonSize.sm,
            onPressed: onOpenTemplates,
          ),
          UiIconButton(
            key: const ValueKey('obsidian-command-palette-btn'),
            tooltip: 'Command palette (Ctrl+P)',
            icon: shadcn.LucideIcons.terminal,
            size: UiButtonSize.sm,
            onPressed: onCommandPalette,
          ),
          const Spacer(),
          UiIconButton(
            key: const ValueKey('obsidian-ribbon-trash'),
            tooltip: 'Trash',
            icon: shadcn.LucideIcons.trash2,
            size: UiButtonSize.sm,
            onPressed: onOpenTrash,
          ),
          UiIconButton(
            key: const ValueKey('obsidian-back-to-canvas'),
            tooltip: 'Back to Canvas',
            icon: shadcn.LucideIcons.chevronLeft,
            size: UiButtonSize.sm,
            onPressed: onBackToCanvas,
          ),
          const SizedBox(height: AppSpacing.xs),
        ],
      ),
    );
  }
}
