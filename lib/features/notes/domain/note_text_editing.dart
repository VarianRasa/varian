import 'note_markdown_metadata.dart';
import 'workspace_note_links.dart';

/// Result of a pure text-editing transform: the new text plus the
/// selection the editor should restore afterwards.
class NoteTextEditResult {
  const NoteTextEditResult(this.text, this.selection);

  final String text;
  final ({int start, int end}) selection;
}

int _clampOffset(int offset, int length) => offset.clamp(0, length);

({int start, int end}) _boundedSelection(
  String text, {
  required int start,
  required int end,
}) {
  final a = _clampOffset(start, text.length);
  final b = _clampOffset(end, text.length);
  return a <= b ? (start: a, end: b) : (start: b, end: a);
}

/// Toggles inline markers (`**`, `*`, `` ` ``, `~~`, `==`) around a
/// selection.
///
/// - Non-empty selection already wrapped on BOTH sides: unwrap and keep
///   the inner text selected.
/// - Non-empty selection otherwise: wrap and select the inner text.
/// - Collapsed caret: insert both markers with the caret between them
///   (legacy toolbar behaviour).
/// - Markers present on only one side are treated as plain text to wrap,
///   so partial markup is never corrupted into stray markers.
NoteTextEditResult toggleInlineFormat(
  String text,
  ({int start, int end}) selection, {
  required String prefix,
  required String suffix,
}) {
  final sel = _boundedSelection(
    text,
    start: selection.start,
    end: selection.end,
  );
  final start = sel.start;
  final end = sel.end;

  if (start == end) {
    final updated = text.replaceRange(start, end, '$prefix$suffix');
    final caret = start + prefix.length;
    return NoteTextEditResult(updated, (start: caret, end: caret));
  }

  final hasOpening =
      start >= prefix.length &&
      text.substring(start - prefix.length, start) == prefix;
  final hasClosing =
      end + suffix.length <= text.length &&
      text.substring(end, end + suffix.length) == suffix;

  if (hasOpening && hasClosing) {
    final innerStart = start - prefix.length;
    final innerEnd = end + suffix.length;
    final updated = text.replaceRange(
      innerStart,
      innerEnd,
      text.substring(start, end),
    );
    return NoteTextEditResult(updated, (
      start: innerStart,
      end: innerStart + (end - start),
    ));
  }

  final selected = text.substring(start, end);
  final updated = text.replaceRange(start, end, '$prefix$selected$suffix');
  final innerStart = start + prefix.length;
  return NoteTextEditResult(updated, (
    start: innerStart,
    end: innerStart + selected.length,
  ));
}

/// Wraps the current line (or selection spanning lines) in a fenced code
/// block. Unwraps when the selection is already exactly a fenced block.
NoteTextEditResult toggleCodeBlock(
  String text,
  ({int start, int end}) selection, {
  String language = '',
}) {
  final sel = _boundedSelection(
    text,
    start: selection.start,
    end: selection.end,
  );
  final block = text.substring(sel.start, sel.end);
  final trimmed = block.trim();
  final fence = RegExp(r'^```([A-Za-z0-9_-]*)\n([\s\S]*?)\n```$');
  final match = fence.firstMatch(trimmed);
  if (match != null) {
    final inner = match.group(2)!;
    final updated = text.replaceRange(sel.start, sel.end, inner);
    return NoteTextEditResult(updated, (
      start: sel.start,
      end: sel.start + inner.length,
    ));
  }
  final fenced = '```$language\n$block\n```';
  final updated = text.replaceRange(sel.start, sel.end, fenced);
  final innerStart = sel.start + 3 + language.length + 1;
  return NoteTextEditResult(updated, (
    start: innerStart,
    end: innerStart + block.length,
  ));
}

bool _isWordChar(String ch) =>
    RegExp(r'^[\p{L}\p{N}_]$', unicode: true).hasMatch(ch);

bool _isMarkdownFenceClose(String line, String fenceChar, int fenceLength) {
  final indentation = line.length - line.trimLeft().length;
  if (indentation > 3) return false;
  final trimmedLine = line.substring(indentation);
  var closingRunLength = 0;
  while (closingRunLength < trimmedLine.length &&
      trimmedLine[closingRunLength] == fenceChar) {
    closingRunLength++;
  }
  return closingRunLength >= fenceLength &&
      trimmedLine.substring(closingRunLength).trim().isEmpty;
}

/// Finds literal (non-regex) occurrences of [query] in [text].
List<({int start, int end})> findTextMatches(
  String text,
  String query, {
  bool caseSensitive = false,
  bool wholeWord = false,
}) {
  if (query.isEmpty || text.isEmpty) return const [];
  final results = <({int start, int end})>[];
  final queryRunes = query.runes.toList(growable: false);
  final textRunes = text.runes.toList(growable: false);
  final runeToUtf16 = <int>[];
  var utf16Offset = 0;
  for (final rune in textRunes) {
    runeToUtf16.add(utf16Offset);
    utf16Offset += rune > 0xFFFF ? 2 : 1;
  }
  final needle = caseSensitive
      ? String.fromCharCodes(queryRunes)
      : String.fromCharCodes(queryRunes).toLowerCase();
  for (
    var startRune = 0;
    startRune <= textRunes.length - queryRunes.length;
    startRune++
  ) {
    final startOffset = runeToUtf16[startRune];
    final lastRune = startRune + queryRunes.length - 1;
    final endOffset =
        runeToUtf16[lastRune] + (textRunes[lastRune] > 0xFFFF ? 2 : 1);
    final candidate = text.substring(startOffset, endOffset);
    final matches = caseSensitive
        ? candidate == needle
        : candidate.toLowerCase() == needle;
    if (!matches) continue;
    final beforeOk =
        !wholeWord ||
        startRune == 0 ||
        !_isWordChar(String.fromCharCode(textRunes[startRune - 1]));
    final afterOk =
        !wholeWord ||
        startRune + queryRunes.length >= textRunes.length ||
        !_isWordChar(
          String.fromCharCode(textRunes[startRune + queryRunes.length]),
        );
    if (beforeOk && afterOk) {
      results.add((start: startOffset, end: endOffset));
    }
  }
  return List.unmodifiable(results);
}

/// Replaces the match at [index] in [matches] and returns the new text
/// plus the selection for the replacement (or the next match).
NoteTextEditResult replaceTextMatch(
  String text,
  List<({int start, int end})> matches,
  int index,
  String replacement,
) {
  if (matches.isEmpty || index < 0 || index >= matches.length) {
    return NoteTextEditResult(text, (start: 0, end: 0));
  }
  final match = matches[index];
  final updated = text.replaceRange(match.start, match.end, replacement);
  final replacementEnd = match.start + replacement.length;
  // Prefer selecting the next match in the updated text.
  if (index + 1 < matches.length) {
    final next = matches[index + 1];
    final delta = replacement.length - (match.end - match.start);
    return NoteTextEditResult(updated, (
      start: next.start + delta,
      end: next.end + delta,
    ));
  }
  return NoteTextEditResult(updated, (
    start: replacementEnd,
    end: replacementEnd,
  ));
}

NoteTextEditResult replaceAllTextMatches(
  String text,
  List<({int start, int end})> matches,
  String replacement,
) {
  if (matches.isEmpty) {
    return NoteTextEditResult(text, (start: 0, end: 0));
  }
  final buffer = StringBuffer();
  var cursor = 0;
  var replacedAny = false;
  for (final match in matches) {
    if (match.start < cursor) continue;
    buffer.write(text.substring(cursor, match.start));
    buffer.write(replacement);
    cursor = match.end;
    replacedAny = true;
  }
  if (!replacedAny) {
    return NoteTextEditResult(text, (start: 0, end: text.length));
  }
  buffer.write(text.substring(cursor));
  final updated = buffer.toString();
  return NoteTextEditResult(updated, (start: 0, end: updated.length));
}

/// Slash-command detection result: the `/query` range in the text.
typedef SlashQuery = ({int start, int end, String query});

/// Detects a slash query ending at [caret]. Triggers only when the slash
/// is at line start (after optional list markers/whitespace) so URLs and
/// paths such as `and/or` never open the menu.
SlashQuery? detectSlashQuery(String text, int caret) {
  if (caret <= 0 || caret > text.length) return null;
  final before = text.substring(0, caret);
  final lineStart = before.lastIndexOf('\n') + 1;
  final slash = before.lastIndexOf('/');
  if (slash < lineStart) return null;
  final prefix = before.substring(lineStart, slash);
  final query = before.substring(slash + 1);
  if (query.contains('\n') ||
      query.contains(' ') ||
      query.contains('[') ||
      query.contains(']')) {
    return null;
  }
  final trimmedPrefix = prefix.trim();
  final allowedPrefix =
      trimmedPrefix.isEmpty ||
      trimmedPrefix == '-' ||
      trimmedPrefix == '*' ||
      trimmedPrefix == '+' ||
      trimmedPrefix == '>' ||
      RegExp(r'^\d+[.)]$').hasMatch(trimmedPrefix);
  if (!allowedPrefix) return null;
  return (start: slash, end: caret, query: query);
}

enum NoteSlashCommand {
  heading1,
  heading2,
  heading3,
  bulletList,
  numberedList,
  taskList,
  blockquote,
  callout,
  codeBlock,
  table,
  horizontalRule,
  internalLink,
  embedAttachment;

  String get label => switch (this) {
    NoteSlashCommand.heading1 => 'Heading 1',
    NoteSlashCommand.heading2 => 'Heading 2',
    NoteSlashCommand.heading3 => 'Heading 3',
    NoteSlashCommand.bulletList => 'Bullet list',
    NoteSlashCommand.numberedList => 'Numbered list',
    NoteSlashCommand.taskList => 'Task list',
    NoteSlashCommand.blockquote => 'Blockquote',
    NoteSlashCommand.callout => 'Callout',
    NoteSlashCommand.codeBlock => 'Code block',
    NoteSlashCommand.table => 'Table',
    NoteSlashCommand.horizontalRule => 'Horizontal rule',
    NoteSlashCommand.internalLink => 'Internal link',
    NoteSlashCommand.embedAttachment => 'Embed attachment',
  };

  String get description => switch (this) {
    NoteSlashCommand.heading1 => 'Large section heading',
    NoteSlashCommand.heading2 => 'Medium section heading',
    NoteSlashCommand.heading3 => 'Small section heading',
    NoteSlashCommand.bulletList => 'Bulleted list item',
    NoteSlashCommand.numberedList => 'Ordered list item',
    NoteSlashCommand.taskList => 'Checkable task item',
    NoteSlashCommand.blockquote => 'Quoted text block',
    NoteSlashCommand.callout => 'Foldable callout block',
    NoteSlashCommand.codeBlock => 'Fenced code block',
    NoteSlashCommand.table => 'Markdown table skeleton',
    NoteSlashCommand.horizontalRule => 'Divider line',
    NoteSlashCommand.internalLink => 'Link to another note',
    NoteSlashCommand.embedAttachment => 'Attach an image or PDF',
  };

  List<String> get keywords => switch (this) {
    NoteSlashCommand.heading1 => ['h1', 'title', 'heading'],
    NoteSlashCommand.heading2 => ['h2', 'heading'],
    NoteSlashCommand.heading3 => ['h3', 'heading'],
    NoteSlashCommand.bulletList => ['bullet', 'list', 'ul'],
    NoteSlashCommand.numberedList => ['numbered', 'ordered', 'list', 'ol'],
    NoteSlashCommand.taskList => ['task', 'todo', 'checklist', 'checkbox'],
    NoteSlashCommand.blockquote => ['quote', 'blockquote'],
    NoteSlashCommand.callout => ['callout', 'note', 'alert'],
    NoteSlashCommand.codeBlock => ['code', 'fence', 'snippet'],
    NoteSlashCommand.table => ['table', 'grid'],
    NoteSlashCommand.horizontalRule => ['divider', 'hr', 'rule'],
    NoteSlashCommand.internalLink => ['link', 'wikilink', 'note'],
    NoteSlashCommand.embedAttachment => ['embed', 'attach', 'image', 'file'],
  };
}

/// Builds the Markdown inserted for [command], replacing the slash query
/// range. Returns the inserted text and the caret offset inside it
/// (relative to the insertion start).
({String text, int caret}) slashCommandInsertion(
  NoteSlashCommand command, {
  String linkTitle = '',
}) {
  return switch (command) {
    NoteSlashCommand.heading1 => (text: '# ', caret: 2),
    NoteSlashCommand.heading2 => (text: '## ', caret: 3),
    NoteSlashCommand.heading3 => (text: '### ', caret: 4),
    NoteSlashCommand.bulletList => (text: '- ', caret: 2),
    NoteSlashCommand.numberedList => (text: '1. ', caret: 3),
    NoteSlashCommand.taskList => (text: '- [ ] ', caret: 6),
    NoteSlashCommand.blockquote => (text: '> ', caret: 2),
    NoteSlashCommand.callout => (text: '> [!note]\n> ', caret: 11),
    NoteSlashCommand.codeBlock => (text: '```\n\n```', caret: 4),
    NoteSlashCommand.table => (
      text: '| Column 1 | Column 2 |\n| --- | --- |\n|  |  |',
      caret: 14,
    ),
    NoteSlashCommand.horizontalRule => (text: '---\n', caret: 4),
    NoteSlashCommand.internalLink => (
      text: linkTitle.isEmpty ? '[[]]' : '[[${linkTitle.trim()}]]',
      caret: linkTitle.isEmpty ? 2 : 2 + linkTitle.trim().length,
    ),
    NoteSlashCommand.embedAttachment => (text: '![[]]', caret: 3),
  };
}

/// Applies a slash command over the detected query range.
NoteTextEditResult applySlashCommand(
  String text,
  SlashQuery query,
  NoteSlashCommand command, {
  String linkTitle = '',
}) {
  final insertion = slashCommandInsertion(command, linkTitle: linkTitle);
  final start = query.start.clamp(0, text.length);
  final end = query.end.clamp(start, text.length);
  final updated = text.replaceRange(start, end, insertion.text);
  final caret = start + insertion.caret;
  return NoteTextEditResult(updated, (start: caret, end: caret));
}

/// Heading at or before [offset] (the nearest preceding heading).
({String title, String slug, int line, int offset})? headingAtOffset(
  String markdown,
  int offset,
) {
  final metadata = parseNoteMarkdownMetadata(markdown);
  final body = metadata.body;
  final bodyOffset = markdown.length - body.length;
  final boundedOffset = offset.clamp(0, markdown.length);
  if (boundedOffset < bodyOffset) return null;
  final bodyCaret = (boundedOffset - bodyOffset).clamp(0, body.length);
  final bodyLine = _lineAtOffset(body, bodyCaret);
  final anchors = parseWorkspaceNoteAnchors(markdown);
  WorkspaceNoteAnchor? best;
  for (final anchor in anchors) {
    if (anchor.kind != WorkspaceNoteAnchorKind.heading) continue;
    if (anchor.line <= bodyLine) {
      best = anchor;
    }
  }
  if (best == null) return null;
  final lines = body.split('\n');
  if (best.line < 0 || best.line >= lines.length) return null;
  final raw = lines[best.line];
  final match = RegExp(r'^ {0,3}#{1,6}\s+(.+?)\s*#*\s*$').firstMatch(raw);
  final title = match?.group(1)?.trim() ?? best.id;
  final lineStart = _lineStartOffset(markdown, best.line);
  return (title: title, slug: best.id, line: best.line, offset: lineStart);
}

int _lineAtOffset(String text, int offset) {
  final bounded = offset.clamp(0, text.length);
  return '\n'.allMatches(text.substring(0, bounded)).length;
}

int _lineStartOffset(String markdown, int lineIndex) {
  final body = parseNoteMarkdownMetadata(markdown).body;
  final bodyOffset = markdown.length - body.length;
  final lines = body.split('\n');
  var offset = bodyOffset;
  for (var i = 0; i < lineIndex && i < lines.length; i++) {
    offset += lines[i].length + 1;
  }
  return offset;
}

/// Finds the paragraph (consecutive non-empty lines) containing [offset]
/// and its existing block id, if any. Frontmatter, headings, and code are not
/// valid block-bookmark targets.
({int start, int end, String? blockId, int line})? blockAtOffset(
  String text,
  int offset,
) {
  final bounded = offset.clamp(0, text.length);
  final metadata = parseNoteMarkdownMetadata(text);
  final body = metadata.body;
  if (metadata.frontmatterRaw != null && body == text) return null;
  final bodyOffset = text.length - body.length;
  if (bounded < bodyOffset) return null;
  final bodyCaret = (bounded - bodyOffset).clamp(0, body.length);
  final lines = body.split('\n');
  final line = _lineAtOffset(
    body,
    bodyCaret,
  ).clamp(0, lines.isEmpty ? 0 : lines.length - 1);
  bool isHeadingLine(int index) =>
      RegExp(r'^ {0,3}#{1,6}(?:\s|$)').hasMatch(lines[index]);
  bool isFenceLine(int index) =>
      RegExp(r'^ {0,3}(?:`{3,}|~{3,})').hasMatch(lines[index]);
  var inFence = false;
  String? fenceChar;
  var fenceLength = 0;
  for (var i = 0; i <= line; i++) {
    final lineText = lines[i];
    final delimiter = RegExp(r'^ {0,3}(`{3,}|~{3,})').firstMatch(lineText);
    var isCodeLine = inFence;
    if (!inFence && delimiter != null) {
      final run = delimiter.group(1)!;
      fenceChar = run[0];
      fenceLength = run.length;
      inFence = true;
      isCodeLine = true;
    } else if (inFence) {
      if (_isMarkdownFenceClose(lineText, fenceChar!, fenceLength)) {
        inFence = false;
      }
      isCodeLine = true;
      if (!inFence) {
        fenceChar = null;
        fenceLength = 0;
      }
    }
    if (i == line && (isCodeLine || isHeadingLine(i))) return null;
  }
  bool isBlockBoundary(int index) =>
      lines[index].trim().isEmpty || isHeadingLine(index) || isFenceLine(index);
  var startLine = line;
  while (startLine > 0 && !isBlockBoundary(startLine - 1)) {
    startLine--;
  }
  var endLine = line;
  while (endLine + 1 < lines.length && !isBlockBoundary(endLine + 1)) {
    endLine++;
  }
  final anchors = parseWorkspaceNoteAnchors(text).where(
    (anchor) =>
        anchor.kind == WorkspaceNoteAnchorKind.block &&
        anchor.line >= startLine &&
        anchor.line <= endLine,
  );
  final blockIds = anchors.map((anchor) => anchor.id).toList(growable: false);
  final blockId = blockIds.length == 1 ? blockIds.single : null;
  var start = bodyOffset;
  for (var i = 0; i < startLine; i++) {
    start += lines[i].length + 1;
  }
  var end = start;
  for (var i = startLine; i <= endLine; i++) {
    end += lines[i].length;
    if (i < endLine) end += 1;
  }
  return (start: start, end: end, blockId: blockId, line: line);
}

/// Ensures the paragraph at [offset] ends with ` ^blockId`.
/// Returns the block id and, when a change was needed, the updated text
/// and caret selection (caret preserved relative to the insertion).
({String? blockId, String text, ({int start, int end}) selection})?
ensureBlockIdAtOffset(
  String text,
  int offset,
  String generatedBlockId, {
  required ({int start, int end}) selection,
}) {
  final block = blockAtOffset(text, offset);
  if (block == null) return null;
  final anchors = parseWorkspaceNoteAnchors(text)
      .where((anchor) => anchor.kind == WorkspaceNoteAnchorKind.block)
      .toList(growable: false);
  if (block.blockId != null &&
      anchors.where((anchor) => anchor.id == block.blockId).length == 1) {
    return (blockId: block.blockId, text: text, selection: selection);
  }
  final paragraph = text.substring(block.start, block.end);
  if (paragraph.trim().isEmpty) return null;
  final existingBlockId = block.blockId;
  var baseText = text;
  if (existingBlockId != null) {
    final existingMarker = RegExp(
      r'(?:^|\s)\^' + RegExp.escape(existingBlockId) + r'\s*$',
      multiLine: true,
    ).allMatches(paragraph).lastOrNull;
    if (existingMarker == null) return null;
    final markerStart = block.start + existingMarker.start;
    baseText = text.replaceRange(markerStart, block.end, '');
  }
  final existingIds = <String>{
    for (final match in RegExp(r'\^([A-Za-z0-9_-]+)').allMatches(baseText))
      match.group(1)!,
  };
  final baseId = block.blockId ?? generatedBlockId;
  var uniqueId = baseId;
  var suffix = 1;
  while (existingIds.contains(uniqueId)) {
    uniqueId = '$baseId-$suffix';
    suffix++;
  }
  final uniqueInsertion = ' ^$uniqueId';
  final uniqueText = baseText.replaceRange(
    block.end - (text.length - baseText.length),
    block.end - (text.length - baseText.length),
    uniqueInsertion,
  );
  var sel = selection;
  if (sel.start >= block.end) {
    final delta = uniqueInsertion.length - (text.length - baseText.length);
    sel = (start: sel.start + delta, end: sel.end + delta);
  }
  return (blockId: uniqueId, text: uniqueText, selection: sel);
}
