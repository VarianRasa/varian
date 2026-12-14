import 'package:flutter/material.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/features/notes/domain/workspace_notes_index.dart';

/// Renders a single [WorkspaceNoteTextSnippet] with its matched range
/// highlighted using semantic theme tokens.
class ObsidianHighlightedSnippet extends StatelessWidget {
  const ObsidianHighlightedSnippet({required this.snippet, super.key});

  final WorkspaceNoteTextSnippet snippet;

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final baseStyle = Theme.of(
      context,
    ).textTheme.labelSmall?.copyWith(color: tokens.textMuted);
    final text = snippet.text;
    final start = snippet.matchStart.clamp(0, text.length);
    final end = snippet.matchEnd.clamp(start, text.length);
    if (start >= end) {
      return Text(
        text,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: baseStyle,
      );
    }
    return Text.rich(
      TextSpan(
        style: baseStyle,
        children: [
          if (start > 0) TextSpan(text: text.substring(0, start)),
          TextSpan(
            text: text.substring(start, end),
            style: baseStyle?.copyWith(
              color: tokens.text,
              backgroundColor: tokens.accentSoft,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (end < text.length) TextSpan(text: text.substring(end)),
        ],
      ),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    );
  }
}
