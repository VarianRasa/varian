import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/features/canvas/domain/tool_registry.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_tool_artwork.dart';
import 'package:varian/features/canvas/state/pinned_tools_provider.dart';
import 'package:varian/features/canvas/state/tool_provider.dart';
import 'package:varian/features/canvas/state/workspace_studio_provider.dart';

/// Searchable `+` tool launcher popover inspired by Miro's tools menu.
///
/// Displays a live search field, a pinned quick-access section, and a
/// categorized catalog of all registered [CanvasTool] items with pin/unpin
/// toggles.
class CanvasToolLauncherPopover extends ConsumerStatefulWidget {
  final ValueChanged<CanvasTool> onToolSelected;
  final bool showCollaborationTools;
  final VoidCallback? onClose;
  final bool embeddedInFloatingDock;
  final double? maxWidth;
  final double? maxHeight;
  final WorkspaceStudioMode? studioMode;

  const CanvasToolLauncherPopover({
    required this.onToolSelected,
    this.showCollaborationTools = true,
    this.onClose,
    this.embeddedInFloatingDock = false,
    this.maxWidth,
    this.maxHeight,
    this.studioMode,
    super.key,
  });

  @override
  ConsumerState<CanvasToolLauncherPopover> createState() =>
      _CanvasToolLauncherPopoverState();
}

class _CanvasToolLauncherPopoverState
    extends ConsumerState<CanvasToolLauncherPopover> {
  late final TextEditingController _searchController;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _selectTool(CanvasTool tool) {
    widget.onToolSelected(tool);
    if (widget.onClose != null) {
      widget.onClose!();
    } else {
      Navigator.of(context).maybePop();
    }
  }

  void _clearSearch() {
    _searchController.clear();
    setState(() => _query = '');
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final activeTool = ref.watch(activeToolProvider);
    final WorkspaceStudioMode activeStudioMode =
        widget.studioMode ?? ref.watch(workspaceStudioModeProvider);
    final watchedPinned = ref.watch(pinnedToolsProvider);
    final pinnedTools = widget.studioMode == null
        ? watchedPinned
        : ref.read(pinnedToolsProvider.notifier).pinnedFor(activeStudioMode);
    final studioCatalog = CanvasToolRegistry.studioToolsFor(
      activeStudioMode,
      includeCollaboration: widget.showCollaborationTools,
    );
    final studioToolSet = {for (final d in studioCatalog) d.tool};
    final scopedPinnedTools = [
      for (final tool in pinnedTools)
        if (studioToolSet.contains(tool)) tool,
    ];
    final pinnedSet = scopedPinnedTools.toSet();
    final mediaSize = MediaQuery.sizeOf(context);
    final resolvedMaxWidth =
        widget.maxWidth ??
        math.min(460.0, math.max(280.0, mediaSize.width - 32));
    final resolvedMaxHeight =
        widget.maxHeight ??
        math.min(540.0, math.max(300.0, mediaSize.height - 64));

    final isSearching = _query.trim().isNotEmpty;
    final filteredTools = isSearching
        ? CanvasToolRegistry.searchForStudio(
            _query,
            studioMode: activeStudioMode,
            includeCollaboration: widget.showCollaborationTools,
          )
        : studioCatalog;

    final pinnedDescriptors = scopedPinnedTools
        .map(CanvasToolRegistry.byTool)
        .whereType<CanvasToolDescriptor>()
        .where(
          (descriptor) =>
              widget.showCollaborationTools ||
              !descriptor.requiresCollaboration,
        )
        .toList(growable: false);

    // Group filtered tools by category while preserving search order.
    // Outside search, pinned tools move exclusively to the top PINNED section
    // so they are never duplicated in the category list below.
    final groupedByCategory = <String, List<CanvasToolDescriptor>>{};
    final categoryTitles = <String, String>{};
    for (final descriptor in filteredTools) {
      if (!isSearching && pinnedSet.contains(descriptor.tool)) continue;
      groupedByCategory
          .putIfAbsent(descriptor.categoryId, () => <CanvasToolDescriptor>[])
          .add(descriptor);
      categoryTitles.putIfAbsent(
        descriptor.categoryId,
        () => descriptor.categoryTitle,
      );
    }

    void closeAction() {
      if (widget.onClose != null) {
        widget.onClose!();
      } else {
        Navigator.of(context).maybePop();
      }
    }

    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.symmetric(
            horizontal: widget.embeddedInFloatingDock ? AppSpacing.xxs : 0,
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  widget.embeddedInFloatingDock
                      ? 'TOOLS & SEARCH · ${activeStudioMode.shortLabel.toUpperCase()}'
                      : 'Tools & Search · ${activeStudioMode.shortLabel}',
                  style: widget.embeddedInFloatingDock
                      ? Theme.of(context).textTheme.labelSmall!.copyWith(
                          color: tokens.textMuted,
                          fontWeight: FontWeight.w600,
                          letterSpacing: AppTypography.overlineTracking,
                        )
                      : AppTypography.sectionHeading(
                          context,
                          fontSize: AppTypography.compactSectionHeadingSize,
                        ),
                ),
              ),
              UiButton(
                onPressed: closeAction,
                variant: UiButtonVariant.ghost,
                size: UiButtonSize.sm,
                semanticsLabel: 'Close tool launcher',
                iconOnly: true,
                child: const Icon(LucideIcons.x, size: 16),
              ),
            ],
          ),
        ),
        SizedBox(
          height: widget.embeddedInFloatingDock ? AppSpacing.xs : AppSpacing.md,
        ),
        UiTextField(
          key: const ValueKey('tool-launcher-search'),
          controller: _searchController,
          hint: 'Search tools or shortcuts...',
          autofocus: true,
          clearable: true,
          prefix: Icon(
            LucideIcons.search,
            size: AppIconSize.regular,
            color: tokens.textMuted,
          ),
          onChanged: (value) => setState(() => _query = value),
          onSubmitted: (_) {
            if (filteredTools.isNotEmpty) {
              _selectTool(filteredTools.first.tool);
            }
          },
        ),
        SizedBox(
          height: widget.embeddedInFloatingDock ? AppSpacing.sm : AppSpacing.md,
        ),
        Flexible(
          child: isSearching && filteredTools.isEmpty
              ? _EmptySearchState(query: _query.trim(), onClear: _clearSearch)
              : SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (!isSearching && pinnedDescriptors.isNotEmpty) ...[
                        _SectionHeader(
                          title: 'PINNED',
                          trailing: UiButton(
                            variant: UiButtonVariant.ghost,
                            size: UiButtonSize.sm,
                            onPressed: () => ref
                                .read(pinnedToolsProvider.notifier)
                                .resetDefaults(activeStudioMode),
                            child: const Text('Reset'),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Wrap(
                          spacing: AppSpacing.xs,
                          runSpacing: AppSpacing.xs,
                          children: [
                            for (final descriptor in pinnedDescriptors)
                              _PinnedToolChip(
                                descriptor: descriptor,
                                isActive: activeTool == descriptor.tool,
                                onSelect: () => _selectTool(descriptor.tool),
                                onUnpin: () => ref
                                    .read(pinnedToolsProvider.notifier)
                                    .unpin(descriptor.tool, activeStudioMode),
                              ),
                          ],
                        ),
                        SizedBox(
                          height: widget.embeddedInFloatingDock
                              ? AppSpacing.md
                              : AppSpacing.lg,
                        ),
                      ],
                      for (final entry in groupedByCategory.entries) ...[
                        _SectionHeader(
                          title: categoryTitles[entry.key]!.toUpperCase(),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        if (widget.embeddedInFloatingDock && !isSearching)
                          Wrap(
                            spacing: AppSpacing.xs,
                            runSpacing: AppSpacing.xs,
                            children: [
                              for (final descriptor in entry.value)
                                _CompactLauncherToolChip(
                                  descriptor: descriptor,
                                  isActive: activeTool == descriptor.tool,
                                  isPinned: pinnedSet.contains(descriptor.tool),
                                  onSelect: () => _selectTool(descriptor.tool),
                                  onTogglePin: () => ref
                                      .read(pinnedToolsProvider.notifier)
                                      .togglePin(
                                        descriptor.tool,
                                        activeStudioMode,
                                      ),
                                ),
                            ],
                          )
                        else
                          for (final descriptor in entry.value)
                            _ToolCatalogRow(
                              descriptor: descriptor,
                              isActive: activeTool == descriptor.tool,
                              isPinned: pinnedSet.contains(descriptor.tool),
                              onSelect: () => _selectTool(descriptor.tool),
                              onTogglePin: () => ref
                                  .read(pinnedToolsProvider.notifier)
                                  .togglePin(descriptor.tool, activeStudioMode),
                            ),
                        SizedBox(
                          height: widget.embeddedInFloatingDock
                              ? AppSpacing.xs
                              : AppSpacing.md,
                        ),
                      ],
                    ],
                  ),
                ),
        ),
      ],
    );

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: resolvedMaxWidth,
        maxHeight: resolvedMaxHeight,
      ),
      child: widget.embeddedInFloatingDock
          ? content
          : UiSurface(
              padding: const EdgeInsets.all(AppSpacing.lg),
              color: tokens.panelElevated,
              bordered: false,
              borderRadius: BorderRadius.circular(AppRadius.dialog),
              child: content,
            ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final Widget? trailing;

  const _SectionHeader({required this.title, this.trailing});

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: Theme.of(context).textTheme.labelSmall!.copyWith(
              color: tokens.textMuted,
              fontWeight: FontWeight.w600,
              letterSpacing: AppTypography.overlineTracking,
            ),
          ),
        ),
        ?trailing,
      ],
    );
  }
}

class _CompactLauncherToolChip extends StatelessWidget {
  final CanvasToolDescriptor descriptor;
  final bool isActive;
  final bool isPinned;
  final VoidCallback onSelect;
  final VoidCallback onTogglePin;

  const _CompactLauncherToolChip({
    required this.descriptor,
    required this.isActive,
    required this.isPinned,
    required this.onSelect,
    required this.onTogglePin,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: isActive ? tokens.accentSoft : tokens.panel,
        borderRadius: BorderRadius.circular(AppRadius.control),
        border: Border.all(
          color: isActive
              ? tokens.accent.withValues(alpha: 0.55)
              : tokens.panelBorder,
          width: AppBorder.thin,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Material(
            color: Colors.transparent,
            child: UiPressable(
              key: ValueKey('tool-launcher-item-${descriptor.tool.name}'),
              borderRadius: BorderRadius.circular(AppRadius.control),
              onTap: onSelect,
              child: Padding(
                padding: const EdgeInsets.only(
                  left: AppSpacing.sm + 2,
                  right: AppSpacing.xs,
                  top: AppSpacing.xs + 2,
                  bottom: AppSpacing.xs + 2,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CanvasToolArtwork(
                      tool: descriptor.tool,
                      size: 18,
                      iconColor: tokens.text,
                      accentColor: tokens.accent,
                      isSelected: isActive,
                    ),
                    const SizedBox(width: AppSpacing.xs + 2),
                    Text(
                      descriptor.label,
                      style: Theme.of(context).textTheme.labelMedium!.copyWith(
                        color: tokens.text,
                        fontWeight: isActive
                            ? FontWeight.w600
                            : FontWeight.w500,
                      ),
                    ),
                    if (descriptor.shortcut != null) ...[
                      const SizedBox(width: AppSpacing.xs),
                      Text(
                        '(${descriptor.shortcut!})',
                        style: AppTypography.mono(
                          context,
                          fontSize: AppTypography.compactMetadataSize,
                          color: tokens.textMuted,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          UiFollowerSafeTooltip(
            message: isPinned
                ? 'Unpin ${descriptor.label}'
                : 'Pin ${descriptor.label}',
            child: Material(
              color: Colors.transparent,
              child: UiPressable(
                key: ValueKey('tool-pin-${descriptor.tool.name}'),
                borderRadius: BorderRadius.circular(AppRadius.control),
                onTap: onTogglePin,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.xs,
                    vertical: AppSpacing.xs + 2,
                  ),
                  child: Icon(
                    LucideIcons.pin,
                    size: 12,
                    color: isPinned ? tokens.accent : tokens.textMuted,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PinnedToolChip extends StatelessWidget {
  final CanvasToolDescriptor descriptor;
  final bool isActive;
  final VoidCallback onSelect;
  final VoidCallback onUnpin;

  const _PinnedToolChip({
    required this.descriptor,
    required this.isActive,
    required this.onSelect,
    required this.onUnpin,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: isActive ? tokens.accentSoft : tokens.panel,
        borderRadius: BorderRadius.circular(AppRadius.control),
        border: Border.all(
          color: isActive ? tokens.accent : tokens.panelBorder,
          width: AppBorder.thin,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Material(
            color: Colors.transparent,
            child: UiPressable(
              borderRadius: BorderRadius.circular(AppRadius.control),
              onTap: onSelect,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm + 2,
                  vertical: AppSpacing.xs + 2,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CanvasToolArtwork(
                      tool: descriptor.tool,
                      size: 17,
                      iconColor: tokens.text,
                      accentColor: tokens.accent,
                      isSelected: isActive,
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Text(
                      descriptor.label,
                      style: Theme.of(context).textTheme.labelMedium!.copyWith(
                        color: tokens.text,
                        fontWeight: isActive
                            ? FontWeight.w600
                            : FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          UiIconButton(
            key: ValueKey('tool-pinned-unpin-${descriptor.tool.name}'),
            icon: LucideIcons.x,
            iconSize: AppIconSize.compact,
            tooltip: 'Unpin ${descriptor.label}',
            onPressed: onUnpin,
          ),
        ],
      ),
    );
  }
}

class _ToolCatalogRow extends StatelessWidget {
  final CanvasToolDescriptor descriptor;
  final bool isActive;
  final bool isPinned;
  final VoidCallback onSelect;
  final VoidCallback onTogglePin;

  const _ToolCatalogRow({
    required this.descriptor,
    required this.isActive,
    required this.isPinned,
    required this.onSelect,
    required this.onTogglePin,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xxs),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: isActive ? tokens.accentSoft : Colors.transparent,
          borderRadius: BorderRadius.circular(AppRadius.control),
          border: isActive
              ? Border.all(color: tokens.panelBorder, width: AppBorder.thin)
              : null,
        ),
        child: Row(
          children: [
            Expanded(
              child: Material(
                color: Colors.transparent,
                child: UiPressable(
                  key: ValueKey('tool-launcher-item-${descriptor.tool.name}'),
                  borderRadius: BorderRadius.circular(AppRadius.control),
                  onTap: onSelect,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minHeight: AppControlSize.minimumHitTarget,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                        vertical: AppSpacing.sm,
                      ),
                      child: Row(
                        children: [
                          CanvasToolArtwork(
                            tool: descriptor.tool,
                            size: AppIconSize.regular + AppSpacing.xxs,
                            iconColor: tokens.text,
                            accentColor: tokens.accent,
                            isSelected: isActive,
                          ),
                          const SizedBox(width: AppSpacing.md),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        descriptor.label,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelMedium!
                                            .copyWith(
                                              color: tokens.text,
                                              fontWeight: isActive
                                                  ? FontWeight.w600
                                                  : FontWeight.w500,
                                            ),
                                      ),
                                    ),
                                    if (descriptor.variantGroupLabel !=
                                        null) ...[
                                      const SizedBox(width: AppSpacing.xs),
                                      Flexible(
                                        child: Text(
                                          '· ${descriptor.variantGroupLabel!}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: Theme.of(context)
                                              .textTheme
                                              .labelSmall!
                                              .copyWith(
                                                color: tokens.textMuted,
                                              ),
                                        ),
                                      ),
                                    ],
                                    if (descriptor.shortcut != null) ...[
                                      const SizedBox(width: AppSpacing.sm),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: AppSpacing.xs + 2,
                                          vertical: 1,
                                        ),
                                        decoration: BoxDecoration(
                                          color: tokens.panel,
                                          borderRadius: BorderRadius.circular(
                                            AppRadius.control,
                                          ),
                                          border: Border.all(
                                            color: tokens.panelBorder,
                                            width: AppBorder.thin,
                                          ),
                                        ),
                                        child: Text(
                                          descriptor.shortcut!,
                                          style: AppTypography.mono(
                                            context,
                                            fontSize: AppTypography
                                                .compactMetadataSize,
                                            color: tokens.textMuted,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: AppSpacing.xxs),
                                Text(
                                  descriptor.description,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTypography.bodySmall(context),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            UiIconButton(
              key: ValueKey('tool-pin-${descriptor.tool.name}'),
              icon: isPinned ? LucideIcons.pin : LucideIcons.pin,
              color: isPinned ? tokens.accent : tokens.textMuted,
              tooltip: isPinned
                  ? 'Unpin ${descriptor.label}'
                  : 'Pin ${descriptor.label}',
              onPressed: onTogglePin,
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptySearchState extends StatelessWidget {
  final String query;
  final VoidCallback onClear;

  const _EmptySearchState({required this.query, required this.onClear});

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.xl,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            LucideIcons.search,
            size: AppIconSize.display,
            color: tokens.textMuted,
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            'No tools match "$query"',
            textAlign: TextAlign.center,
            style: AppTypography.body(context, fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Try searching by tool name, category, or shortcut.',
            textAlign: TextAlign.center,
            style: AppTypography.bodySmall(context),
          ),
          const SizedBox(height: AppSpacing.md),
          UiButton(
            variant: UiButtonVariant.secondary,
            size: UiButtonSize.sm,
            onPressed: onClear,
            child: const Text('Clear search'),
          ),
        ],
      ),
    );
  }
}
