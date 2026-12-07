import 'package:flutter/material.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/features/notes/domain/note_markdown_metadata.dart';
import 'package:varian/features/notes/domain/workspace_notes_index.dart';
import 'package:varian/features/notes/domain/workspace_note.dart';

class NotesContextPanel extends StatelessWidget {
  const NotesContextPanel({
    required this.note,
    required this.index,
    this.onOpen,
    super.key,
  });
  final WorkspaceNote note;
  final WorkspaceNotesIndex index;
  final ValueChanged<WorkspaceNote>? onOpen;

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

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final metadata = parseNoteMarkdownMetadata(note.markdownContent);
    final links = index.backlinksFor(note.id);
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.xl),
      children: [
        UiSectionHeader(title: 'Backlinks (${links.length})'),
        ...links.map(
          (item) => AppInteractiveRow(
            onTap: () => onOpen?.call(item),
            child: Text(item.title, style: TextStyle(color: tokens.text)),
          ),
        ),
        const AppDivider(
          padding: EdgeInsets.symmetric(vertical: AppSpacing.sm),
        ),
        const UiSectionHeader(title: 'Tags'),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.xs,
          children: metadata.tags
              .map((tag) => UiBadge(tag, variant: UiBadgeVariant.secondary))
              .toList(),
        ),
        const AppDivider(
          padding: EdgeInsets.symmetric(vertical: AppSpacing.sm),
        ),
        const UiSectionHeader(title: 'Properties'),
        if (metadata.parseError != null)
          const Text('Malformed YAML frontmatter'),
        if (metadata.yaml is Map)
          ...(metadata.yaml as Map).entries.map(
            (entry) => Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.sm,
                vertical: AppSpacing.xs,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('${entry.key}', style: TextStyle(color: tokens.text)),
                  Text(
                    _propertyValue(entry.value),
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: tokens.textMuted),
                  ),
                ],
              ),
            ),
          )
        else if (metadata.yaml != null)
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm,
              vertical: AppSpacing.xs,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Frontmatter', style: TextStyle(color: tokens.text)),
                Text(
                  _propertyValue(metadata.yaml),
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: tokens.textMuted),
                ),
              ],
            ),
          ),
        const AppDivider(
          padding: EdgeInsets.symmetric(vertical: AppSpacing.sm),
        ),
        const UiSectionHeader(title: 'Outline'),
        ...RegExp(r'^#{1,6}\s+(.+)$', multiLine: true)
            .allMatches(metadata.body)
            .map(
              (match) => Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: AppSpacing.xs,
                ),
                child: Text(
                  match.group(1)!,
                  style: TextStyle(color: tokens.text),
                ),
              ),
            ),
      ],
    );
  }
}
