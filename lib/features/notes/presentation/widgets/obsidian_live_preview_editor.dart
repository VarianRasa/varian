import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:varian/app/theme.dart';
import 'package:varian/features/notes/domain/note_markdown_metadata.dart';
import 'package:varian/features/notes/domain/workspace_note.dart';
import 'package:varian/features/notes/domain/workspace_note_callouts.dart';
import 'package:varian/features/notes/domain/workspace_note_checklist.dart';
import 'package:varian/features/notes/domain/workspace_note_links.dart';
import 'package:varian/features/notes/presentation/notes_markdown_syntax.dart';

enum LivePreviewBlockKind {
  blank,
  heading,
  callout,
  blockquote,
  codeFence,
  mathBlock,
  table,
  horizontalRule,
  listItem,
  paragraph,
}

class LivePreviewBlock {
  const LivePreviewBlock({
    required this.start,
    required this.end,
    required this.rawText,
    required this.kind,
  });

  final int start;
  final int end;
  final String rawText;
  final LivePreviewBlockKind kind;

  bool get isBlank => kind == LivePreviewBlockKind.blank;
}

final _fenceOpenPattern = RegExp(r'^ {0,3}(`{3,}|~{3,})');
final _mathFencePattern = RegExp(r'^ {0,3}\$\$\s*$');
final _hrPattern = RegExp(r'^ {0,3}([-*_])(?:[ \t]*\1){2,}[ \t]*$');
final _headingPattern = RegExp(r'^ {0,3}#{1,6}(?:[ \t]+.*)?$');
final _calloutLinePattern = RegExp(
  r'^ {0,3}>[ \t]*\[![A-Za-z][A-Za-z0-9_-]*\]',
);
final _quoteLinePattern = RegExp(r'^ {0,3}>');
final _listLinePattern = RegExp(r'^ {0,3}(?:[-*+]|\d+[.)])[ \t]+');
final _tableSeparatorPattern = RegExp(
  r'^[ \t]*\|?(?:[ \t]*:?-{1,}:?[ \t]*\|)+[ \t]*:?-{1,}:?[ \t]*\|?[ \t]*$',
);

bool _isFenceCloseLine(String line, String fenceChar, int fenceLen) {
  final indent = line.length - line.trimLeft().length;
  if (indent > 3) return false;
  final trimmed = line.substring(indent);
  var count = 0;
  while (count < trimmed.length && trimmed[count] == fenceChar) {
    count++;
  }
  return count >= fenceLen && trimmed.substring(count).trim().isEmpty;
}

/// Parses [markdown] (skipping valid leading YAML frontmatter) into logical
/// Live Preview blocks with exact character offsets in [markdown].
List<LivePreviewBlock> parseLivePreviewBlocks(String markdown) {
  final metadata = parseNoteMarkdownMetadata(markdown);
  final body = metadata.body;
  final bodyOffset = markdown.length - body.length;
  if (body.isEmpty) {
    return [
      LivePreviewBlock(
        start: bodyOffset,
        end: markdown.length,
        rawText: '',
        kind: LivePreviewBlockKind.blank,
      ),
    ];
  }

  final rawLines = body.split('\n');
  final lineStarts = <int>[];
  final lineEnds = <int>[];
  var cursor = bodyOffset;
  for (final rawLine in rawLines) {
    lineStarts.add(cursor);
    final cleanLen = rawLine.endsWith('\r')
        ? rawLine.length - 1
        : rawLine.length;
    lineEnds.add(cursor + cleanLen);
    cursor += rawLine.length + 1;
  }

  String lineAt(int i) => markdown.substring(lineStarts[i], lineEnds[i]);

  final blocks = <LivePreviewBlock>[];
  var i = 0;
  while (i < rawLines.length) {
    final line = lineAt(i);
    if (line.trim().isEmpty) {
      blocks.add(
        LivePreviewBlock(
          start: lineStarts[i],
          end: lineEnds[i],
          rawText: line,
          kind: LivePreviewBlockKind.blank,
        ),
      );
      i++;
      continue;
    }

    final fenceMatch = _fenceOpenPattern.firstMatch(line);
    if (fenceMatch != null) {
      final run = fenceMatch.group(1)!;
      final fenceChar = run[0];
      final fenceLen = run.length;
      final startLine = i;
      i++;
      while (i < rawLines.length &&
          !_isFenceCloseLine(lineAt(i), fenceChar, fenceLen)) {
        i++;
      }
      final endLine = i < rawLines.length ? i : rawLines.length - 1;
      if (i < rawLines.length) i++;
      blocks.add(
        LivePreviewBlock(
          start: lineStarts[startLine],
          end: lineEnds[endLine],
          rawText: markdown.substring(lineStarts[startLine], lineEnds[endLine]),
          kind: LivePreviewBlockKind.codeFence,
        ),
      );
      continue;
    }

    if (_mathFencePattern.hasMatch(line)) {
      final startLine = i;
      i++;
      while (i < rawLines.length && !_mathFencePattern.hasMatch(lineAt(i))) {
        i++;
      }
      final endLine = i < rawLines.length ? i : rawLines.length - 1;
      if (i < rawLines.length) i++;
      blocks.add(
        LivePreviewBlock(
          start: lineStarts[startLine],
          end: lineEnds[endLine],
          rawText: markdown.substring(lineStarts[startLine], lineEnds[endLine]),
          kind: LivePreviewBlockKind.mathBlock,
        ),
      );
      continue;
    }

    if (_quoteLinePattern.hasMatch(line)) {
      final isCallout = _calloutLinePattern.hasMatch(line);
      final startLine = i;
      i++;
      while (i < rawLines.length && _quoteLinePattern.hasMatch(lineAt(i))) {
        i++;
      }
      final endLine = i - 1;
      blocks.add(
        LivePreviewBlock(
          start: lineStarts[startLine],
          end: lineEnds[endLine],
          rawText: markdown.substring(lineStarts[startLine], lineEnds[endLine]),
          kind: isCallout
              ? LivePreviewBlockKind.callout
              : LivePreviewBlockKind.blockquote,
        ),
      );
      continue;
    }

    if (line.contains('|') &&
        i + 1 < rawLines.length &&
        _tableSeparatorPattern.hasMatch(lineAt(i + 1))) {
      final startLine = i;
      i += 2;
      while (i < rawLines.length &&
          lineAt(i).trim().isNotEmpty &&
          lineAt(i).contains('|')) {
        i++;
      }
      final endLine = i - 1;
      blocks.add(
        LivePreviewBlock(
          start: lineStarts[startLine],
          end: lineEnds[endLine],
          rawText: markdown.substring(lineStarts[startLine], lineEnds[endLine]),
          kind: LivePreviewBlockKind.table,
        ),
      );
      continue;
    }

    if (_hrPattern.hasMatch(line)) {
      blocks.add(
        LivePreviewBlock(
          start: lineStarts[i],
          end: lineEnds[i],
          rawText: line,
          kind: LivePreviewBlockKind.horizontalRule,
        ),
      );
      i++;
      continue;
    }

    if (_headingPattern.hasMatch(line)) {
      blocks.add(
        LivePreviewBlock(
          start: lineStarts[i],
          end: lineEnds[i],
          rawText: line,
          kind: LivePreviewBlockKind.heading,
        ),
      );
      i++;
      continue;
    }

    if (_listLinePattern.hasMatch(line)) {
      blocks.add(
        LivePreviewBlock(
          start: lineStarts[i],
          end: lineEnds[i],
          rawText: line,
          kind: LivePreviewBlockKind.listItem,
        ),
      );
      i++;
      continue;
    }

    final startLine = i;
    i++;
    while (i < rawLines.length) {
      final next = lineAt(i);
      if (next.trim().isEmpty ||
          _fenceOpenPattern.hasMatch(next) ||
          _mathFencePattern.hasMatch(next) ||
          _quoteLinePattern.hasMatch(next) ||
          _hrPattern.hasMatch(next) ||
          _headingPattern.hasMatch(next) ||
          _listLinePattern.hasMatch(next) ||
          (next.contains('|') &&
              i + 1 < rawLines.length &&
              _tableSeparatorPattern.hasMatch(lineAt(i + 1)))) {
        break;
      }
      i++;
    }
    final endLine = i - 1;
    blocks.add(
      LivePreviewBlock(
        start: lineStarts[startLine],
        end: lineEnds[endLine],
        rawText: markdown.substring(lineStarts[startLine], lineEnds[endLine]),
        kind: LivePreviewBlockKind.paragraph,
      ),
    );
  }

  return List.unmodifiable(blocks);
}

class _LiveTagSyntax extends md.InlineSyntax {
  _LiveTagSyntax()
    : super(r'(?:(?<=^)|(?<=\s))#([\p{L}\p{N}_/-]+)', startCharacter: 0x23);

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    final tag = match[1]!;
    parser.addNode(md.Element('notes-live-tag', [md.Text('#$tag')]));
    return true;
  }
}

class _LiveTagBuilder extends MarkdownElementBuilder {
  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    final tokens = context.appTokens;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: tokens.accentSoft,
        borderRadius: BorderRadius.circular(AppRadius.control),
      ),
      child: Text(
        element.textContent,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: tokens.accent,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}

/// Block-hybrid Live Preview editor: renders formatted Obsidian Markdown blocks
/// while expanding the active block / cursor line into an inline Markdown editor.
class ObsidianLivePreviewEditor extends StatefulWidget {
  const ObsidianLivePreviewEditor({
    required this.markdownController,
    required this.focusNode,
    required this.scrollController,
    required this.notes,
    required this.sourceNote,
    required this.collapsedCallouts,
    required this.transformAttachmentEmbeds,
    required this.imageBuilder,
    required this.onTapLink,
    required this.borderlessDecoration,
    required this.hasAutocompleteOverlay,
    this.requestedScrollOffset,
    this.anchorRequestToken = 0,
    super.key,
  });

  final TextEditingController markdownController;
  final FocusNode focusNode;
  final ScrollController scrollController;
  final List<WorkspaceNote> notes;
  final WorkspaceNote? sourceNote;
  final Map<int, bool> collapsedCallouts;
  final String Function(String blockMarkdown) transformAttachmentEmbeds;
  final MarkdownImageBuilder imageBuilder;
  final Future<void> Function(String? href) onTapLink;
  final InputDecoration Function({
    required String hintText,
    TextStyle? hintStyle,
    EdgeInsetsGeometry contentPadding,
  })
  borderlessDecoration;
  final bool hasAutocompleteOverlay;
  final int? requestedScrollOffset;
  final int anchorRequestToken;

  @override
  State<ObsidianLivePreviewEditor> createState() =>
      ObsidianLivePreviewEditorState();
}

class ObsidianLivePreviewEditorState extends State<ObsidianLivePreviewEditor> {
  final TextEditingController _blockController = TextEditingController();
  late List<LivePreviewBlock> _blocks = parseLivePreviewBlocks(
    widget.markdownController.text,
  );
  int? _activeBlockIndex;
  final GlobalKey _activeBlockKey = GlobalKey();
  final Map<int, GlobalKey> _blockKeys = {};
  bool _syncingFromBlock = false;
  bool _syncingToBlock = false;
  String _lastFullText = '';

  @override
  void initState() {
    super.initState();
    _lastFullText = widget.markdownController.text;
    widget.markdownController.addListener(_onFullMarkdownChanged);
    widget.focusNode.addListener(_onFocusChanged);
    _blockController.addListener(_onBlockEdited);
    if (widget.focusNode.hasFocus || _blocks.every((b) => b.isBlank)) {
      _syncActiveBlockFromCaret(requestFocus: false);
    }
    if (widget.requestedScrollOffset != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.requestedScrollOffset != null) {
          _revealOffset(widget.requestedScrollOffset!);
        }
      });
    }
  }

  @override
  void didUpdateWidget(covariant ObsidianLivePreviewEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.markdownController != widget.markdownController) {
      oldWidget.markdownController.removeListener(_onFullMarkdownChanged);
      widget.markdownController.addListener(_onFullMarkdownChanged);
      _lastFullText = widget.markdownController.text;
      _blocks = parseLivePreviewBlocks(_lastFullText);
      _syncActiveBlockFromCaret(requestFocus: false);
    }
    if (oldWidget.focusNode != widget.focusNode) {
      oldWidget.focusNode.removeListener(_onFocusChanged);
      widget.focusNode.addListener(_onFocusChanged);
    }
    if ((oldWidget.requestedScrollOffset != widget.requestedScrollOffset ||
            oldWidget.anchorRequestToken != widget.anchorRequestToken) &&
        widget.requestedScrollOffset != null) {
      _revealOffset(widget.requestedScrollOffset!);
    }
  }

  @override
  void dispose() {
    widget.markdownController.removeListener(_onFullMarkdownChanged);
    widget.focusNode.removeListener(_onFocusChanged);
    _blockController.removeListener(_onBlockEdited);
    _blockController.dispose();
    super.dispose();
  }

  void _onFocusChanged() {
    if (!mounted) return;
    if (widget.focusNode.hasFocus && _activeBlockIndex == null) {
      setState(() => _syncActiveBlockFromCaret(requestFocus: false));
    } else if (!widget.focusNode.hasFocus && !_blocks.every((b) => b.isBlank)) {
      // Keep active block open while autocomplete/toolbar interacts, unless
      // another widget took focus and text is non-empty.
      setState(() {});
    }
  }

  void _onFullMarkdownChanged() {
    if (_syncingFromBlock) return;
    final fullText = widget.markdownController.text;
    final textChanged = fullText != _lastFullText;
    _lastFullText = fullText;
    _blocks = parseLivePreviewBlocks(fullText);
    if (textChanged || widget.focusNode.hasFocus) {
      if (_activeBlockIndex != null || widget.focusNode.hasFocus) {
        _syncActiveBlockFromCaret(requestFocus: false);
      }
    }
    if (mounted) setState(() {});
  }

  int _blockIndexForOffset(int offset) {
    for (var i = 0; i < _blocks.length; i++) {
      final block = _blocks[i];
      if (offset >= block.start && offset <= block.end) {
        return i;
      }
    }
    if (_blocks.isEmpty) return 0;
    if (offset < _blocks.first.start) return 0;
    return _blocks.length - 1;
  }

  void _syncActiveBlockFromCaret({required bool requestFocus}) {
    if (_blocks.isEmpty) {
      _activeBlockIndex = null;
      return;
    }
    final sel = widget.markdownController.selection;
    final extent = sel.isValid
        ? sel.extentOffset.clamp(0, widget.markdownController.text.length)
        : widget.markdownController.text.length;
    final base = sel.isValid
        ? sel.baseOffset.clamp(0, widget.markdownController.text.length)
        : extent;
    final idx = _blockIndexForOffset(extent);
    final block = _blocks[idx];
    _activeBlockIndex = idx;
    _syncingToBlock = true;
    _blockController.value = TextEditingValue(
      text: block.rawText,
      selection: TextSelection(
        baseOffset: (base - block.start).clamp(0, block.rawText.length),
        extentOffset: (extent - block.start).clamp(0, block.rawText.length),
      ),
    );
    _syncingToBlock = false;
    if (requestFocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.focusNode.requestFocus();
      });
    }
  }

  void _activateBlock(int index, {int? localOffset}) {
    if (index < 0 || index >= _blocks.length) return;
    final block = _blocks[index];
    final clamped = (localOffset ?? block.rawText.length).clamp(
      0,
      block.rawText.length,
    );
    setState(() {
      _activeBlockIndex = index;
      _syncingToBlock = true;
      _blockController.value = TextEditingValue(
        text: block.rawText,
        selection: TextSelection.collapsed(offset: clamped),
      );
      _syncingToBlock = false;
    });
    _syncingFromBlock = true;
    widget.markdownController.value = widget.markdownController.value.copyWith(
      selection: TextSelection.collapsed(offset: block.start + clamped),
      composing: TextRange.empty,
    );
    _syncingFromBlock = false;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.focusNode.requestFocus();
    });
  }

  void _onBlockEdited() {
    if (_syncingToBlock || _activeBlockIndex == null) return;
    if (_activeBlockIndex! < 0 || _activeBlockIndex! >= _blocks.length) return;
    final block = _blocks[_activeBlockIndex!];
    final fullText = widget.markdownController.text;
    final blockVal = _blockController.value;
    final updatedFull = fullText.replaceRange(
      block.start,
      block.end,
      blockVal.text,
    );
    final sel = blockVal.selection;
    final fullBase = sel.isValid
        ? (block.start + sel.baseOffset).clamp(0, updatedFull.length)
        : (block.start + blockVal.text.length).clamp(0, updatedFull.length);
    final fullExtent = sel.isValid
        ? (block.start + sel.extentOffset).clamp(0, updatedFull.length)
        : fullBase;

    _syncingFromBlock = true;
    _lastFullText = updatedFull;
    widget.markdownController.value = TextEditingValue(
      text: updatedFull,
      selection: TextSelection(baseOffset: fullBase, extentOffset: fullExtent),
      composing: TextRange.empty,
    );
    _syncingFromBlock = false;

    final reparsed = parseLivePreviewBlocks(updatedFull);
    final nextIdx = _blockIndexForOffsetInList(reparsed, fullExtent);
    final nextBlock = reparsed[nextIdx];
    final splitOccurred =
        reparsed.length != _blocks.length || nextBlock.rawText != blockVal.text;
    setState(() {
      _blocks = reparsed;
      _activeBlockIndex = nextIdx;
      if (splitOccurred) {
        _syncingToBlock = true;
        _blockController.value = TextEditingValue(
          text: nextBlock.rawText,
          selection: TextSelection(
            baseOffset: (fullBase - nextBlock.start).clamp(
              0,
              nextBlock.rawText.length,
            ),
            extentOffset: (fullExtent - nextBlock.start).clamp(
              0,
              nextBlock.rawText.length,
            ),
          ),
        );
        _syncingToBlock = false;
      }
    });
    if (splitOccurred) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.focusNode.requestFocus();
      });
    }
  }

  int _blockIndexForOffsetInList(List<LivePreviewBlock> blocks, int offset) {
    for (var i = 0; i < blocks.length; i++) {
      if (offset >= blocks[i].start && offset <= blocks[i].end) return i;
    }
    if (blocks.isEmpty) return 0;
    return offset < blocks.first.start ? 0 : blocks.length - 1;
  }

  void _revealOffset(int offset) {
    final idx = _blockIndexForOffset(offset);
    _activateBlock(idx, localOffset: 0);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ctx =
          _activeBlockKey.currentContext ?? _blockKeys[idx]?.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(
          ctx,
          alignment: 0.2,
          duration: const Duration(milliseconds: 180),
        );
      }
    });
  }

  /// Handles ArrowUp / ArrowDown / Backspace across block boundaries when
  /// autocomplete overlays are closed.
  KeyEventResult handleKeyEvent(KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    if (widget.hasAutocompleteOverlay || _activeBlockIndex == null) {
      return KeyEventResult.ignored;
    }
    final activeIdx = _activeBlockIndex!;
    if (activeIdx < 0 || activeIdx >= _blocks.length) {
      return KeyEventResult.ignored;
    }
    final sel = _blockController.selection;
    final text = _blockController.text;
    if (!sel.isValid || !sel.isCollapsed) return KeyEventResult.ignored;

    if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
      final beforeCaret = text.substring(0, sel.extentOffset);
      if (!beforeCaret.contains('\n') && activeIdx > 0) {
        var target = activeIdx - 1;
        while (target > 0 && _blocks[target].isBlank) {
          target--;
        }
        _activateBlock(target, localOffset: _blocks[target].rawText.length);
        return KeyEventResult.handled;
      }
    } else if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
      final afterCaret = text.substring(sel.extentOffset);
      if (!afterCaret.contains('\n') && activeIdx < _blocks.length - 1) {
        var target = activeIdx + 1;
        while (target < _blocks.length - 1 && _blocks[target].isBlank) {
          target++;
        }
        _activateBlock(target, localOffset: 0);
        return KeyEventResult.handled;
      }
    } else if (event.logicalKey == LogicalKeyboardKey.backspace &&
        sel.extentOffset == 0 &&
        activeIdx > 0) {
      final currentBlock = _blocks[activeIdx];
      if (currentBlock.start > 0) {
        final fullText = widget.markdownController.text;
        final mergeOffset = currentBlock.start - 1;
        if (fullText[mergeOffset] == '\n') {
          final merged = fullText.replaceRange(
            mergeOffset,
            mergeOffset + 1,
            '',
          );
          widget.markdownController.value = TextEditingValue(
            text: merged,
            selection: TextSelection.collapsed(offset: mergeOffset),
          );
          return KeyEventResult.handled;
        }
      }
    }
    return KeyEventResult.ignored;
  }

  String _renderBlockMarkdown(LivePreviewBlock block) {
    final withAttachments = widget.transformAttachmentEmbeds(block.rawText);
    final withChecklists = renderWorkspaceTaskCheckboxes(
      withAttachments,
      baseOffset: block.start,
    );
    final withCallouts = renderWorkspaceCallouts(
      withChecklists,
      collapsedCallouts: widget.collapsedCallouts,
      baseOffset: block.start,
    );
    return renderWorkspaceMarkdown(
      withCallouts,
      widget.notes,
      source: widget.sourceNote,
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final styleSheet = buildNotesMarkdownStyleSheet(context);
    WorkspaceNote? resolveNoteById(String noteId) {
      final source = widget.sourceNote;
      for (final candidate in widget.notes) {
        if (candidate.deletedAt != null || candidate.id != noteId) continue;
        if (source != null && !notesShareLinkScope(source, candidate)) {
          continue;
        }
        return candidate;
      }
      return null;
    }

    final builders = {
      ...buildNotesMarkdownElementBuilders(
        onTapLink: (href) => widget.onTapLink(href),
        imageBuilder: widget.imageBuilder,
        styleSheet: styleSheet,
        resolveNoteById: resolveNoteById,
      ),
      'notes-live-tag': _LiveTagBuilder(),
    };
    final activeIdx =
        _activeBlockIndex != null &&
            _activeBlockIndex! >= 0 &&
            _activeBlockIndex! < _blocks.length
        ? _activeBlockIndex
        : (_blocks.length == 1 && _blocks.first.isBlank ? 0 : null);

    return GestureDetector(
      key: const ValueKey('note-live-preview-surface'),
      behavior: HitTestBehavior.translucent,
      onTap: () {
        if (_blocks.isNotEmpty && _activeBlockIndex == null) {
          _activateBlock(_blocks.length - 1);
        } else {
          widget.focusNode.requestFocus();
        }
      },
      child: ListView(
        controller: widget.scrollController,
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.xl,
          AppSpacing.md,
          AppSpacing.xl,
          AppSpacing.xl * 2,
        ),
        children: [
          for (var i = 0; i < _blocks.length; i++)
            if (i == activeIdx)
              Container(
                key: _activeBlockKey,
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: TextField(
                  key: const ValueKey('note-markdown-editor'),
                  controller: _blockController,
                  focusNode: widget.focusNode,
                  maxLines: null,
                  minLines: 1,
                  keyboardType: TextInputType.multiline,
                  style: TextStyle(
                    color: tokens.text,
                    height: 1.65,
                    fontSize: 15,
                  ),
                  cursorColor: tokens.accent,
                  decoration: widget.borderlessDecoration(
                    hintText: i == 0 && _blocks.length == 1
                        ? 'Start writing… (type / for blocks, [[ to link)'
                        : '',
                    hintStyle: TextStyle(
                      color: tokens.textMuted.withValues(alpha: 0.6),
                      height: 1.65,
                      fontSize: 15,
                    ),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              )
            else if (_blocks[i].isBlank)
              GestureDetector(
                key: ValueKey('live-block-blank-$i'),
                behavior: HitTestBehavior.opaque,
                onTap: () => _activateBlock(i, localOffset: 0),
                child: const SizedBox(height: 14),
              )
            else
              GestureDetector(
                key: _blockKeys.putIfAbsent(i, () => GlobalKey()),
                behavior: HitTestBehavior.opaque,
                onTap: () => _activateBlock(i),
                child: Padding(
                  key: ValueKey('live-block-rendered-$i'),
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: MarkdownBody(
                    data: _renderBlockMarkdown(_blocks[i]),
                    selectable: false,
                    shrinkWrap: true,
                    styleSheet: styleSheet,
                    imageBuilder: widget.imageBuilder,
                    blockSyntaxes: const [
                      NotesBlockMathSyntax(),
                      NotesCalloutBlockSyntax(),
                    ],
                    inlineSyntaxes: [
                      NotesInlineMathSyntax(),
                      NotesTaskCheckboxSyntax(),
                      NotesCanvasWikiLinkSyntax(),
                      _LiveTagSyntax(),
                    ],
                    builders: builders,
                    onTapLink: (_, href, _) => widget.onTapLink(href),
                  ),
                ),
              ),
          SizedBox(
            height: math.max(120, 0),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                if (_blocks.isNotEmpty) {
                  _activateBlock(_blocks.length - 1);
                }
              },
            ),
          ),
        ],
      ),
    );
  }
}
