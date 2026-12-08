import 'package:flutter/material.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/features/notes/domain/note_markdown_metadata.dart';
import 'package:varian/features/notes/domain/workspace_note.dart';
import 'package:varian/features/notes/domain/workspace_notes_index.dart';
import 'package:varian/features/notes/state/obsidian_workspace_state.dart';

class ObsidianRightSidebar extends StatelessWidget {
  const ObsidianRightSidebar({
    required this.note,
    required this.index,
    required this.activeTab,
    required this.onSelectTab,
    required this.onOpenNote,
    this.onOpenProperties,
    this.onJumpToHeading,
    super.key,
  });

  final WorkspaceNote? note;
  final WorkspaceNotesIndex index;
  final ObsidianRightTab activeTab;
  final ValueChanged<ObsidianRightTab> onSelectTab;
  final ValueChanged<WorkspaceNote> onOpenNote;
  final VoidCallback? onOpenProperties;
  final ValueChanged<String>? onJumpToHeading;

  Widget _mentionRow(
    BuildContext context,
    AppTokens tokens,
    WorkspaceNote item, {
    String keyPrefix = 'obsidian-mention-',
  }) {
    return AppInteractiveRow(
      key: ValueKey('$keyPrefix${item.id}'),
      onTap: () => onOpenNote(item),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.sm,
      ),
      child: Row(
        children: [
          Icon(shadcn.LucideIcons.fileText, size: 13, color: tokens.accent),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Text(
              item.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: tokens.text,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _propertyValue(Object? value) {
    if (value is Iterable && value is! String) {
      return value.map(_propertyValue).join(', ');
    }
    if (value is Map) {
      return value.entries
          .map((entry) => '${entry.key}: ${_propertyValue(entry.value)}')
          .join(', ');
    }
    return value?.toString() ?? 'null';
  }

  List<({int level, String title})> _extractHeadings(String markdown) {
    final result = <({int level, String title})>[];
    var inCode = false;
    for (final line in markdown.split('\n')) {
      final trimmed = line.trim();
      if (trimmed.startsWith('```') || trimmed.startsWith('~~~')) {
        inCode = !inCode;
        continue;
      }
      if (inCode) continue;
      final match = RegExp(r'^(#{1,6})\s+(.+?)\s*#*$').firstMatch(trimmed);
      if (match != null) {
        result.add((level: match.group(1)!.length, title: match.group(2)!));
      }
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final active = note;
    final backlinks = active == null
        ? const <WorkspaceNote>[]
        : index.backlinksFor(active.id);
    final linkedMentions = active == null
        ? const <WorkspaceNote>[]
        : index.linkedBacklinksFor(active.id);
    final unlinkedMentions = active == null
        ? const <WorkspaceNote>[]
        : index.unlinkedMentionsFor(active.id);
    final outgoingLinks = active == null
        ? const <WorkspaceNote>[]
        : index.outgoingLinksFor(active.id);
    final metadata = active == null
        ? null
        : parseNoteMarkdownMetadata(active.markdownContent);
    final headings = active == null
        ? const <({int level, String title})>[]
        : _extractHeadings(active.markdownContent);

    return Container(
      key: const ValueKey('obsidian-right-sidebar'),
      width: 276,
      decoration: BoxDecoration(
        color: tokens.panel,
        border: BorderDirectional(
          start: BorderSide(color: tokens.panelBorder, width: AppBorder.thin),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            constraints: const BoxConstraints(
              minHeight: AppControlSize.minimumHitTarget,
            ),
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: tokens.panelBorder,
                  width: AppBorder.thin,
                ),
              ),
            ),
            child: Row(
              children: [
                _RightTabIcon(
                  key: const ValueKey('obsidian-right-tab-backlinks'),
                  tooltip: 'Backlinks (${backlinks.length})',
                  icon: shadcn.LucideIcons.link2,
                  selected: activeTab == ObsidianRightTab.backlinks,
                  onPressed: () => onSelectTab(ObsidianRightTab.backlinks),
                ),
                _RightTabIcon(
                  key: const ValueKey('obsidian-right-tab-outgoing'),
                  tooltip: 'Outgoing links (${outgoingLinks.length})',
                  icon: shadcn.LucideIcons.arrowUpRight,
                  selected: activeTab == ObsidianRightTab.outgoing,
                  onPressed: () => onSelectTab(ObsidianRightTab.outgoing),
                ),
                _RightTabIcon(
                  key: const ValueKey('obsidian-right-tab-outline'),
                  tooltip: 'Outline',
                  icon: shadcn.LucideIcons.listTree,
                  selected: activeTab == ObsidianRightTab.outline,
                  onPressed: () => onSelectTab(ObsidianRightTab.outline),
                ),
                _RightTabIcon(
                  key: const ValueKey('obsidian-right-tab-tags'),
                  tooltip: 'Tags & Properties',
                  icon: shadcn.LucideIcons.tags,
                  selected: activeTab == ObsidianRightTab.tags,
                  onPressed: () => onSelectTab(ObsidianRightTab.tags),
                ),
              ],
            ),
          ),
          Expanded(
            child: active == null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      child: Text(
                        'Open a note to inspect backlinks, outline, and properties.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: tokens.textMuted,
                        ),
                      ),
                    ),
                  )
                : switch (activeTab) {
                    ObsidianRightTab.backlinks => ListView(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      children: [
                        UiSectionHeader(
                          title: 'Linked mentions (${linkedMentions.length})',
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        if (linkedMentions.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: AppSpacing.md,
                            ),
                            child: Text(
                              'No backlinks found.',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: tokens.textMuted),
                            ),
                          )
                        else
                          for (final item in linkedMentions)
                            _mentionRow(context, tokens, item),
                        const SizedBox(height: AppSpacing.md),
                        UiSectionHeader(
                          title:
                              'Unlinked mentions (${unlinkedMentions.length})',
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        if (unlinkedMentions.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: AppSpacing.md,
                            ),
                            child: Text(
                              'No unlinked mentions.',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: tokens.textMuted),
                            ),
                          )
                        else
                          for (final item in unlinkedMentions)
                            _mentionRow(context, tokens, item),
                      ],
                    ),
                    ObsidianRightTab.outgoing => ListView(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      children: [
                        UiSectionHeader(
                          title: 'Outgoing links (${outgoingLinks.length})',
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        if (outgoingLinks.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: AppSpacing.md,
                            ),
                            child: Text(
                              'No outgoing links in this note.',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: tokens.textMuted),
                            ),
                          )
                        else
                          for (final item in outgoingLinks)
                            _mentionRow(
                              context,
                              tokens,
                              item,
                              keyPrefix: 'obsidian-outgoing-',
                            ),
                      ],
                    ),
                    ObsidianRightTab.outline => ListView(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      children: [
                        const UiSectionHeader(title: 'Outline'),
                        const SizedBox(height: AppSpacing.xs),
                        if (headings.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: AppSpacing.md,
                            ),
                            child: Text(
                              'Add Markdown headings (# Heading) to populate the outline.',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: tokens.textMuted),
                            ),
                          )
                        else
                          for (final heading in headings)
                            AppInteractiveRow(
                              key: ValueKey(
                                'obsidian-outline-${heading.title}',
                              ),
                              padding: EdgeInsetsDirectional.only(
                                start: (heading.level - 1) * 12.0,
                                end: AppSpacing.xs,
                                top: 5,
                                bottom: 5,
                              ),
                              onTap: onJumpToHeading == null
                                  ? null
                                  : () => onJumpToHeading!(heading.title),
                              child: Text(
                                heading.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(
                                      color: heading.level == 1
                                          ? tokens.text
                                          : tokens.textMuted,
                                      fontWeight: heading.level <= 2
                                          ? FontWeight.w600
                                          : FontWeight.w400,
                                    ),
                              ),
                            ),
                      ],
                    ),
                    ObsidianRightTab.tags => ListView(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      children: [
                        const UiSectionHeader(title: 'Tags'),
                        const SizedBox(height: AppSpacing.xs),
                        if (metadata == null || metadata.tags.isEmpty)
                          Text(
                            'No #tags in this note.',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: tokens.textMuted),
                          )
                        else
                          Wrap(
                            spacing: AppSpacing.xs,
                            runSpacing: AppSpacing.xs,
                            children: [
                              for (final tag in metadata.tags)
                                UiBadge(
                                  '#$tag',
                                  variant: UiBadgeVariant.secondary,
                                ),
                            ],
                          ),
                        const AppDivider(
                          padding: EdgeInsets.symmetric(
                            vertical: AppSpacing.md,
                          ),
                        ),
                        Row(
                          children: [
                            const Expanded(
                              child: UiSectionHeader(title: 'Properties'),
                            ),
                            if (onOpenProperties != null)
                              UiIconButton(
                                tooltip: 'Edit Properties',
                                icon: shadcn.LucideIcons.slidersHorizontal,
                                size: UiButtonSize.sm,
                                onPressed: onOpenProperties,
                              ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        if (metadata?.parseError != null)
                          Text(
                            'Malformed YAML frontmatter',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: tokens.danger),
                          )
                        else if (metadata?.yaml is Map &&
                            (metadata!.yaml as Map).isNotEmpty)
                          for (final entry in (metadata.yaml as Map).entries)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  SizedBox(
                                    width: 88,
                                    child: Text(
                                      '${entry.key}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall
                                          ?.copyWith(color: tokens.textMuted),
                                    ),
                                  ),
                                  Expanded(
                                    child: Text(
                                      _propertyValue(entry.value),
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(color: tokens.text),
                                    ),
                                  ),
                                ],
                              ),
                            )
                        else
                          Text(
                            'No YAML properties set.',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: tokens.textMuted),
                          ),
                      ],
                    ),
                  },
          ),
        ],
      ),
    );
  }
}

class _RightTabIcon extends StatelessWidget {
  const _RightTabIcon({
    required this.tooltip,
    required this.icon,
    required this.selected,
    required this.onPressed,
    super.key,
  });

  final String tooltip;
  final IconData icon;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Expanded(
      child: Tooltip(
        message: tooltip,
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(tokens.controlRadius),
          child: Container(
            height: AppControlSize.minimumHitTarget,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected ? tokens.panelElevated : Colors.transparent,
              borderRadius: BorderRadius.circular(tokens.controlRadius),
            ),
            child: Icon(
              icon,
              size: 15,
              color: selected ? tokens.text : tokens.textMuted,
            ),
          ),
        ),
      ),
    );
  }
}
