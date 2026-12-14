import 'dart:math' as math;

import 'package:flutter/services.dart';

import 'note_fuzzy_match.dart';
import 'note_markdown_metadata.dart';
import 'workspace_note.dart';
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

bool _hasBalancedInlineDelimiters(
  String text,
  int contentStart,
  int contentEnd,
  String prefix,
  String suffix,
) {
  if (contentStart < prefix.length ||
      contentEnd + suffix.length > text.length) {
    return false;
  }
  if (text.substring(contentStart - prefix.length, contentStart) != prefix ||
      text.substring(contentEnd, contentEnd + suffix.length) != suffix) {
    return false;
  }
  if (prefix == '*' && suffix == '*') {
    var beforeStars = 0;
    while (contentStart - 1 - beforeStars >= 0 &&
        text[contentStart - 1 - beforeStars] == '*') {
      beforeStars++;
    }
    var afterStars = 0;
    while (contentEnd + afterStars < text.length &&
        text[contentEnd + afterStars] == '*') {
      afterStars++;
    }
    if (beforeStars.isEven || afterStars.isEven) {
      return false;
    }
  }
  return true;
}

/// Toggles inline markers (`**`, `*`, `` ` ``, `~~`, `==`) around a
/// selection or the word at a collapsed caret.
///
/// - Non-empty selection already wrapped on BOTH sides: unwrap and keep
///   the inner text selected.
/// - Non-empty selection otherwise: wrap and select the inner text.
/// - Collapsed caret directly inside empty delimiters (`**|**`): unwrap.
/// - Collapsed caret inside or touching a word: toggle wrapping on that word
///   while preserving relative caret position.
/// - Collapsed caret on whitespace or an empty line: insert `$prefix$suffix`
///   with the caret placed between the delimiters.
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
    final caret = start;
    if (_hasBalancedInlineDelimiters(text, caret, caret, prefix, suffix)) {
      final removeStart = caret - prefix.length;
      final removeEnd = caret + suffix.length;
      final updated = text.replaceRange(removeStart, removeEnd, '');
      return NoteTextEditResult(updated, (
        start: removeStart,
        end: removeStart,
      ));
    }

    var wordStart = caret;
    while (wordStart > 0 && _isWordChar(text[wordStart - 1])) {
      wordStart--;
    }
    var wordEnd = caret;
    while (wordEnd < text.length && _isWordChar(text[wordEnd])) {
      wordEnd++;
    }

    if (wordStart < wordEnd) {
      if (_hasBalancedInlineDelimiters(
        text,
        wordStart,
        wordEnd,
        prefix,
        suffix,
      )) {
        final removeStart = wordStart - prefix.length;
        final removeEnd = wordEnd + suffix.length;
        final updated = text.replaceRange(
          removeStart,
          removeEnd,
          text.substring(wordStart, wordEnd),
        );
        final nextCaret = caret - prefix.length;
        return NoteTextEditResult(updated, (start: nextCaret, end: nextCaret));
      }
      final word = text.substring(wordStart, wordEnd);
      final updated = text.replaceRange(
        wordStart,
        wordEnd,
        '$prefix$word$suffix',
      );
      final nextCaret = caret + prefix.length;
      return NoteTextEditResult(updated, (start: nextCaret, end: nextCaret));
    }

    final updated = text.replaceRange(caret, caret, '$prefix$suffix');
    final nextCaret = caret + prefix.length;
    return NoteTextEditResult(updated, (start: nextCaret, end: nextCaret));
  }

  if (_hasBalancedInlineDelimiters(text, start, end, prefix, suffix)) {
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

typedef _LineSpan = ({int index, int start, int end, String text});

({List<_LineSpan> allLines, List<_LineSpan> intersecting}) _intersectingLines(
  String text,
  int selStart,
  int selEnd,
) {
  final allLines = <_LineSpan>[];
  var lineStart = 0;
  var index = 0;
  for (var i = 0; i <= text.length; i++) {
    if (i == text.length || text[i] == '\n') {
      allLines.add((
        index: index++,
        start: lineStart,
        end: i,
        text: text.substring(lineStart, i),
      ));
      lineStart = i + 1;
    }
  }
  final effectiveEnd = selEnd > selStart && text[selEnd - 1] == '\n'
      ? selEnd - 1
      : selEnd;
  final intersecting = <_LineSpan>[
    for (final line in allLines)
      if (line.end >= selStart && line.start <= effectiveEnd) line,
  ];
  return (allLines: allLines, intersecting: intersecting);
}

TextEditingValue _transformLinePrefixes(
  TextEditingValue value,
  ({int removed, String added}) Function(String line) transform,
) {
  final text = value.text;
  final selection = value.selection;
  final rawBase = selection.isValid ? selection.baseOffset : text.length;
  final rawExtent = selection.isValid ? selection.extentOffset : text.length;
  final clampedBase = rawBase.clamp(0, text.length);
  final clampedExtent = rawExtent.clamp(0, text.length);
  final isReversed = clampedBase > clampedExtent;
  final selStart = math.min(clampedBase, clampedExtent);
  final selEnd = math.max(clampedBase, clampedExtent);

  final (:allLines, :intersecting) = _intersectingLines(text, selStart, selEnd);
  if (intersecting.isEmpty) return value;

  final edits = <({int lineStart, int removed, int added})>[];
  final buffer = StringBuffer();
  final intersectingIndices = {for (final line in intersecting) line.index};
  for (final line in allLines) {
    if (line.index > 0) buffer.write('\n');
    if (intersectingIndices.contains(line.index)) {
      final edit = transform(line.text);
      final removed = edit.removed.clamp(0, line.text.length);
      edits.add((
        lineStart: line.start,
        removed: removed,
        added: edit.added.length,
      ));
      buffer.write(edit.added);
      buffer.write(line.text.substring(removed));
    } else {
      buffer.write(line.text);
    }
  }

  int mapOffset(int offset) {
    var shift = 0;
    for (final edit in edits) {
      if (offset < edit.lineStart) break;
      if (offset < edit.lineStart + edit.removed) {
        return edit.lineStart + shift + edit.added;
      }
      shift += edit.added - edit.removed;
    }
    return offset + shift;
  }

  final updatedText = buffer.toString();
  final mappedStart = mapOffset(selStart).clamp(0, updatedText.length);
  final mappedEnd = mapOffset(selEnd).clamp(0, updatedText.length);
  return TextEditingValue(
    text: updatedText,
    selection: selStart == selEnd
        ? TextSelection.collapsed(offset: mappedStart)
        : TextSelection(
            baseOffset: isReversed ? mappedEnd : mappedStart,
            extentOffset: isReversed ? mappedStart : mappedEnd,
          ),
  );
}

/// Toggles a Markdown line prefix at column 0 of every line intersecting
/// [value.selection].
///
/// If every intersecting line already starts with [prefix] (and not a longer
/// prefix in [stripPrefixes]), [prefix] is removed from each line. Otherwise,
/// any matching prefix from [stripPrefixes] is stripped and [prefix] is
/// prepended at line start.
TextEditingValue toggleLinePrefix(
  TextEditingValue value,
  String prefix, {
  List<String> stripPrefixes = const [],
}) {
  final text = value.text;
  final selStart = value.selection.isValid
      ? math.min(value.selection.baseOffset, value.selection.extentOffset)
      : text.length;
  final selEnd = value.selection.isValid
      ? math.max(value.selection.baseOffset, value.selection.extentOffset)
      : text.length;
  final (:allLines, :intersecting) = _intersectingLines(
    text,
    selStart.clamp(0, text.length),
    selEnd.clamp(0, text.length),
  );
  if (intersecting.isEmpty) return value;

  final sortedStrip = [
    for (final sp in stripPrefixes)
      if (sp.isNotEmpty && sp != prefix) sp,
  ]..sort((a, b) => b.length.compareTo(a.length));

  String? matchingStrip(String line) {
    for (final sp in sortedStrip) {
      if (line.startsWith(sp)) return sp;
    }
    return null;
  }

  final allHavePrefix = intersecting.every((line) {
    if (!line.text.startsWith(prefix)) return false;
    final conflicting = matchingStrip(line.text);
    return conflicting == null || conflicting.length <= prefix.length;
  });

  return _transformLinePrefixes(value, (line) {
    if (allHavePrefix) {
      return (removed: prefix.length, added: '');
    }
    final conflicting = matchingStrip(line);
    if (line.startsWith(prefix) &&
        (conflicting == null || conflicting.length <= prefix.length)) {
      return (removed: 0, added: '');
    }
    if (conflicting != null) {
      return (removed: conflicting.length, added: prefix);
    }
    return (removed: 0, added: prefix);
  });
}

const _allHeadingPrefixes = ['# ', '## ', '### ', '#### ', '##### ', '###### '];

/// Cycles Markdown heading levels on every line intersecting
/// [value.selection]: `none -> #  -> ##  -> ###  -> none`.
TextEditingValue cycleHeadingLevel(TextEditingValue value, {int maxLevel = 3}) {
  final boundedMax = maxLevel.clamp(1, 6);
  final text = value.text;
  final selStart = value.selection.isValid
      ? math.min(value.selection.baseOffset, value.selection.extentOffset)
      : text.length;
  final selEnd = value.selection.isValid
      ? math.max(value.selection.baseOffset, value.selection.extentOffset)
      : text.length;
  final (:allLines, :intersecting) = _intersectingLines(
    text,
    selStart.clamp(0, text.length),
    selEnd.clamp(0, text.length),
  );
  if (intersecting.isEmpty) return value;

  final firstLine = intersecting.first.text;
  final match = RegExp(r'^(#{1,6})\s+').firstMatch(firstLine);
  final currentLevel = match?.group(1)!.length ?? 0;
  final nextLevel = currentLevel < boundedMax ? currentLevel + 1 : 0;

  if (nextLevel == 0) {
    return _transformLinePrefixes(value, (line) {
      final lineMatch = RegExp(r'^#{1,6}\s+').firstMatch(line);
      return (removed: lineMatch?.end ?? 0, added: '');
    });
  }

  return toggleLinePrefix(
    value,
    '${'#' * nextLevel} ',
    stripPrefixes: _allHeadingPrefixes,
  );
}

/// Continues or exits Markdown lists (`- [ ] `, `- [x] `, `- `, `* `, `1. `)
/// when Enter is pressed at a collapsed caret.
///
/// Returns `null` when the caret is not on a list item (or inside fenced code),
/// letting the editor handle Enter normally. If the current list line has no
/// content after its prefix, clears the prefix instead of inserting a new item.
TextEditingValue? continueMarkdownListOnEnter(TextEditingValue value) {
  final selection = value.selection;
  if (!selection.isValid || !selection.isCollapsed) return null;

  final text = value.text;
  final caret = selection.extentOffset.clamp(0, text.length);
  final prevNewline = caret > 0 ? text.lastIndexOf('\n', caret - 1) : -1;
  final lineStart = prevNewline < 0 ? 0 : prevNewline + 1;
  final nextNewline = text.indexOf('\n', caret);
  final lineEnd = nextNewline < 0 ? text.length : nextNewline;
  final line = text.substring(lineStart, lineEnd);

  // Skip auto-continuation inside fenced code blocks.
  final linesBefore = lineStart == 0
      ? const <String>[]
      : text.substring(0, lineStart - 1).split('\n');
  var inFence = false;
  var fenceChar = '';
  var fenceLen = 0;
  for (final prior in linesBefore) {
    final openMatch = RegExp(r'^ {0,3}(`{3,}|~{3,})').firstMatch(prior);
    if (!inFence && openMatch != null) {
      final run = openMatch.group(1)!;
      fenceChar = run[0];
      fenceLen = run.length;
      inFence = true;
    } else if (inFence && _isMarkdownFenceClose(prior, fenceChar, fenceLen)) {
      inFence = false;
      fenceChar = '';
      fenceLen = 0;
    }
  }
  if (inFence) return null;

  final taskMatch = RegExp(
    r'^(\s*)([-*+]\s+\[(?: |x|X)\]\s+)(.*)$',
  ).firstMatch(line);
  String? fullPrefix;
  String? nextPrefix;
  String? content;
  if (taskMatch != null) {
    final indent = taskMatch.group(1)!;
    final rawMarker = taskMatch.group(2)!;
    final bullet = rawMarker[0];
    fullPrefix = '$indent$rawMarker';
    nextPrefix = '$indent$bullet [ ] ';
    content = taskMatch.group(3)!;
  } else {
    final bulletMatch = RegExp(r'^(\s*)([-*+]\s+)(.*)$').firstMatch(line);
    if (bulletMatch != null) {
      final indent = bulletMatch.group(1)!;
      final marker = bulletMatch.group(2)!;
      fullPrefix = '$indent$marker';
      nextPrefix = fullPrefix;
      content = bulletMatch.group(3)!;
    } else {
      final orderedMatch = RegExp(
        r'^(\s*)(\d+)([.)]\s+)(.*)$',
      ).firstMatch(line);
      if (orderedMatch != null) {
        final indent = orderedMatch.group(1)!;
        final number = int.tryParse(orderedMatch.group(2)!);
        final punct = orderedMatch.group(3)!;
        if (number != null) {
          fullPrefix = '$indent${orderedMatch.group(2)!}$punct';
          nextPrefix = '$indent${number + 1}$punct';
          content = orderedMatch.group(4)!;
        }
      }
    }
  }

  if (fullPrefix == null || nextPrefix == null || content == null) {
    return null;
  }

  final caretInLine = caret - lineStart;
  if (caretInLine < fullPrefix.length) return null;

  if (content.trim().isEmpty) {
    final updated = text.replaceRange(lineStart, lineEnd, '');
    return TextEditingValue(
      text: updated,
      selection: TextSelection.collapsed(offset: lineStart),
    );
  }

  final updated = text.replaceRange(caret, caret, '\n$nextPrefix');
  final nextCaret = caret + 1 + nextPrefix.length;
  return TextEditingValue(
    text: updated,
    selection: TextSelection.collapsed(offset: nextCaret),
  );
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
  canvasLink,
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
    NoteSlashCommand.canvasLink => 'Canvas link',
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
    NoteSlashCommand.canvasLink => 'Link to a Canvas Studio project',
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
    NoteSlashCommand.canvasLink => ['canvas', 'board', 'project', 'link'],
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
    NoteSlashCommand.canvasLink => (
      text: linkTitle.isEmpty
          ? '[Canvas: ](varian-canvas://)'
          : '[Canvas: ${linkTitle.trim()}](varian-canvas://${linkTitle.trim()})',
      caret: linkTitle.isEmpty ? 9 : 9 + linkTitle.trim().length,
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
  final start = query.start.clamp(0, text.length);
  final end = query.end.clamp(start, text.length);
  final linePrefix = switch (command) {
    NoteSlashCommand.heading1 => '# ',
    NoteSlashCommand.heading2 => '## ',
    NoteSlashCommand.heading3 => '### ',
    NoteSlashCommand.bulletList => '- ',
    NoteSlashCommand.numberedList => '1. ',
    NoteSlashCommand.taskList => '- [ ] ',
    NoteSlashCommand.blockquote => '> ',
    _ => null,
  };
  if (linePrefix != null) {
    final strippedText = text.replaceRange(start, end, '');
    final value = TextEditingValue(
      text: strippedText,
      selection: TextSelection.collapsed(offset: start),
    );
    const conflictingPrefixes = [
      '- [ ] ',
      '- [x] ',
      '- [X] ',
      '1. ',
      '### ',
      '## ',
      '# ',
      '- ',
      '* ',
      '+ ',
      '> ',
    ];
    final prevNl = start > 0 ? strippedText.lastIndexOf('\n', start - 1) : -1;
    final lineStart = prevNl < 0 ? 0 : prevNl + 1;
    if (strippedText.startsWith(linePrefix, lineStart)) {
      return NoteTextEditResult(strippedText, (start: start, end: start));
    }
    final nextNl = strippedText.indexOf('\n', lineStart);
    final currentLine = strippedText.substring(
      lineStart,
      nextNl < 0 ? strippedText.length : nextNl,
    );
    final orderedMatch = RegExp(r'^(\s*\d+[.)]\s+)').firstMatch(currentLine);
    final effectiveStrip = orderedMatch != null
        ? [...conflictingPrefixes, orderedMatch.group(1)!]
        : conflictingPrefixes;
    final nextValue = toggleLinePrefix(
      value,
      linePrefix,
      stripPrefixes: effectiveStrip,
    );
    return NoteTextEditResult(nextValue.text, (
      start: nextValue.selection.start,
      end: nextValue.selection.end,
    ));
  }
  final insertion = slashCommandInsertion(command, linkTitle: linkTitle);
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

/// Indents or outdents every line intersecting [value.selection].
TextEditingValue indentMarkdownLines(
  TextEditingValue value, {
  required bool outdent,
  int spaces = 2,
}) {
  final indentUnit = ' ' * spaces.clamp(1, 8);
  return _transformLinePrefixes(value, (line) {
    if (!outdent) {
      return (removed: 0, added: indentUnit);
    }
    if (line.startsWith('\t')) {
      return (removed: 1, added: '');
    }
    var leadingSpaces = 0;
    while (leadingSpaces < spaces &&
        leadingSpaces < line.length &&
        line[leadingSpaces] == ' ') {
      leadingSpaces++;
    }
    return (removed: leadingSpaces, added: '');
  });
}

/// Builds a GFM Markdown table skeleton with [cols] columns and [rows] total
/// rows (1 header row + separator + at least 1 body row).
String buildMarkdownTableSkeleton({required int rows, required int cols}) {
  final safeCols = cols.clamp(1, 12);
  final safeBodyRows = math.max(1, rows - 1).clamp(1, 20);
  final header =
      '| ${[for (var c = 1; c <= safeCols; c++) 'Column $c'].join(' | ')} |';
  final separator = '| ${List.filled(safeCols, '---').join(' | ')} |';
  final emptyRow = '| ${List.filled(safeCols, ' ').join(' | ')} |';
  return [
    header,
    separator,
    for (var r = 0; r < safeBodyRows; r++) emptyRow,
  ].join('\n');
}

/// Inline `#tag` query detection result: the `#query` range in the text.
typedef TagQuery = ({int start, int end, String query});

/// Detects an inline `#tag` query ending at [caret] when `#` is preceded by
/// start-of-line or whitespace, outside fenced/inline code, and not a heading.
TagQuery? detectTagQuery(String text, int caret) {
  if (caret <= 0 || caret > text.length) return null;
  final before = text.substring(0, caret);
  final lineStart = before.lastIndexOf('\n') + 1;
  final hash = before.lastIndexOf('#');
  if (hash < lineStart) return null;
  if (hash > lineStart) {
    final prevChar = before[hash - 1];
    if (prevChar != ' ' && prevChar != '\t') return null;
  }
  final query = before.substring(hash + 1);
  if (query.isNotEmpty &&
      !RegExp(r'^[\p{L}\p{N}_/-]+$', unicode: true).hasMatch(query)) {
    return null;
  }
  final codeMask = workspaceMarkdownCodeContextMask(text);
  if (hash < codeMask.length && codeMask[hash]) return null;
  return (start: hash, end: caret, query: query);
}

/// Collects tags across [notes] and optional [extraMarkdown] sorted by
/// frequency and prefix/fuzzy match against [query].
List<({String tag, int count})> rankVaultTagSuggestions({
  required List<WorkspaceNote> notes,
  required String query,
  String? extraMarkdown,
  int limit = 8,
}) {
  final counts = <String, int>{};
  void addTagsFrom(String markdown) {
    for (final tag in parseNoteMarkdownMetadata(markdown).tags) {
      final normalized = tag.trim();
      if (normalized.isEmpty) continue;
      counts[normalized] = (counts[normalized] ?? 0) + 1;
    }
  }

  for (final note in notes) {
    if (note.deletedAt == null) addTagsFrom(note.markdownContent);
  }
  if (extraMarkdown != null) addTagsFrom(extraMarkdown);

  final normalizedQuery = query.trim().toLowerCase();
  final scored = <({String tag, int count, int score, bool prefix})>[];
  for (final entry in counts.entries) {
    final tagLower = entry.key.toLowerCase();
    if (normalizedQuery.isEmpty) {
      scored.add((tag: entry.key, count: entry.value, score: 0, prefix: true));
      continue;
    }
    final prefix = tagLower.startsWith(normalizedQuery);
    final score = fuzzyMatchScore(normalizedQuery, entry.key);
    if (score != null) {
      scored.add((
        tag: entry.key,
        count: entry.value,
        score: score + (prefix ? 200 : 0),
        prefix: prefix,
      ));
    }
  }
  scored.sort((a, b) {
    if (a.prefix != b.prefix) return a.prefix ? -1 : 1;
    final byScore = b.score.compareTo(a.score);
    if (byScore != 0) return byScore;
    final byCount = b.count.compareTo(a.count);
    if (byCount != 0) return byCount;
    return a.tag.toLowerCase().compareTo(b.tag.toLowerCase());
  });
  return scored
      .take(limit)
      .map((item) => (tag: item.tag, count: item.count))
      .toList(growable: false);
}

/// Parsed `[[wikilink]]` autocomplete query supporting `Note`, `Note#Heading`,
/// `Note#^block`, `#Heading`, and `Note|Alias` syntax.
class WikiSuggestionQuery {
  const WikiSuggestionQuery({
    required this.noteQuery,
    required this.anchorQuery,
    required this.aliasText,
    required this.hasAnchorSeparator,
    required this.isBlockAnchor,
  });

  final String noteQuery;
  final String? anchorQuery;
  final String? aliasText;
  final bool hasAnchorSeparator;
  final bool isBlockAnchor;

  factory WikiSuggestionQuery.parse(String raw) {
    final pipeIdx = raw.indexOf('|');
    final targetPart = pipeIdx < 0 ? raw : raw.substring(0, pipeIdx);
    final aliasPart = pipeIdx < 0 ? null : raw.substring(pipeIdx + 1);
    final hashIdx = targetPart.indexOf('#');
    if (hashIdx < 0) {
      return WikiSuggestionQuery(
        noteQuery: targetPart.trim(),
        anchorQuery: null,
        aliasText: aliasPart,
        hasAnchorSeparator: false,
        isBlockAnchor: false,
      );
    }
    final notePart = targetPart.substring(0, hashIdx).trim();
    final rawAnchor = targetPart.substring(hashIdx + 1);
    final isBlock = rawAnchor.startsWith('^');
    return WikiSuggestionQuery(
      noteQuery: notePart,
      anchorQuery: (isBlock ? rawAnchor.substring(1) : rawAnchor).trim(),
      aliasText: aliasPart,
      hasAnchorSeparator: true,
      isBlockAnchor: isBlock,
    );
  }
}

/// Ranks scoped candidate notes by title and aliases using prefix + fuzzy score.
List<WorkspaceNote> rankWikiNoteSuggestions({
  required WorkspaceNote source,
  required List<WorkspaceNote> notes,
  required String query,
  int limit = 6,
}) {
  final scoped = notes.where(
    (note) => note.deletedAt == null && notesShareLinkScope(source, note),
  );
  final normalized = query.trim().toLowerCase();
  if (normalized.isEmpty) {
    return scoped.take(limit).toList(growable: false);
  }
  final scored = <({WorkspaceNote note, int score, bool prefix})>[];
  for (final note in scoped) {
    int? bestScore;
    var bestPrefix = false;
    for (final name in workspaceNoteNames(note)) {
      final candidateLower = name.trim().toLowerCase();
      final prefix = candidateLower.startsWith(normalized);
      final score = fuzzyMatchScore(normalized, name);
      if (score == null) continue;
      final weighted = score + (prefix ? 200 : 0);
      if (bestScore == null || weighted > bestScore) {
        bestScore = weighted;
        bestPrefix = prefix;
      }
    }
    if (bestScore != null) {
      scored.add((note: note, score: bestScore, prefix: bestPrefix));
    }
  }
  scored.sort((a, b) {
    if (a.prefix != b.prefix) return a.prefix ? -1 : 1;
    final byScore = b.score.compareTo(a.score);
    if (byScore != 0) return byScore;
    return a.note.title.toLowerCase().compareTo(b.note.title.toLowerCase());
  });
  return scored.take(limit).map((e) => e.note).toList(growable: false);
}

typedef WikiAnchorSuggestion = ({
  WorkspaceNote target,
  String fragment,
  String label,
  bool isBlock,
});

/// Ranks `#heading` or `^block` anchor suggestions inside [target].
List<WikiAnchorSuggestion> rankWikiAnchorSuggestions({
  required WorkspaceNote target,
  required String anchorQuery,
  required bool isBlockAnchor,
  int limit = 8,
}) {
  final normalized = anchorQuery.trim().toLowerCase();
  final candidates = <({WikiAnchorSuggestion item, int score, bool prefix})>[];
  if (!isBlockAnchor) {
    for (final heading in extractWorkspaceOutlineHeadings(
      target.markdownContent,
    )) {
      final label = heading.title;
      if (normalized.isEmpty) {
        candidates.add((
          item: (
            target: target,
            fragment: heading.title,
            label: '${'#' * heading.level} $label',
            isBlock: false,
          ),
          score: 0,
          prefix: true,
        ));
        continue;
      }
      final prefix =
          label.toLowerCase().startsWith(normalized) ||
          heading.slug.toLowerCase().startsWith(normalized);
      final score =
          fuzzyMatchScore(normalized, label) ??
          fuzzyMatchScore(normalized, heading.slug);
      if (score != null) {
        candidates.add((
          item: (
            target: target,
            fragment: heading.title,
            label: '${'#' * heading.level} $label',
            isBlock: false,
          ),
          score: score + (prefix ? 200 : 0),
          prefix: prefix,
        ));
      }
    }
  }
  for (final anchor in parseWorkspaceNoteAnchors(target.markdownContent)) {
    if (anchor.kind != WorkspaceNoteAnchorKind.block) continue;
    if (normalized.isEmpty) {
      candidates.add((
        item: (
          target: target,
          fragment: '^${anchor.id}',
          label: '^${anchor.id}',
          isBlock: true,
        ),
        score: isBlockAnchor ? 10 : -10,
        prefix: true,
      ));
      continue;
    }
    final prefix = anchor.id.toLowerCase().startsWith(normalized);
    final score = fuzzyMatchScore(normalized, anchor.id);
    if (score != null) {
      candidates.add((
        item: (
          target: target,
          fragment: '^${anchor.id}',
          label: '^${anchor.id}',
          isBlock: true,
        ),
        score: score + (prefix ? 200 : 0),
        prefix: prefix,
      ));
    }
  }
  candidates.sort((a, b) {
    if (a.prefix != b.prefix) return a.prefix ? -1 : 1;
    final byScore = b.score.compareTo(a.score);
    if (byScore != 0) return byScore;
    return a.item.label.toLowerCase().compareTo(b.item.label.toLowerCase());
  });
  return candidates.take(limit).map((e) => e.item).toList(growable: false);
}
