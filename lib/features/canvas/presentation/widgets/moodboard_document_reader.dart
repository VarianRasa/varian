import 'dart:convert';

import 'package:flutter/material.dart';

import '../../../../app/theme.dart';
import '../../../../domain/models/node.dart';
import '../../../../domain/models/node_payload.dart';
import '../../../../domain/models/rich_text.dart';
import '../../../document/utils/quill_document_adapter.dart';

/// Flips `blocks[blockIndex].checked` and keeps `deltaJson` in sync so the
/// two representations never disagree.
///
/// When [DocumentPayload.deltaJson] holds a valid delta, the list
/// attribute is patched in place (every other op — including image/video
/// embeds, which the blocks expose only as `[Image]`/`[Video]` label
/// spans — survives verbatim); if the target block cannot be located in
/// the saved delta the payload is returned unchanged rather than rebuilt
/// from blocks, which would silently destroy embeds. Only a payload with
/// no valid delta rebuilds its delta from the flipped blocks.
///
/// Returns [p] unchanged when [blockIndex] is out of range or the block is
/// not a checklist row (`checked == null`).
DocumentPayload toggleDocumentBlock(DocumentPayload p, int blockIndex) {
  if (blockIndex < 0 || blockIndex >= p.blocks.length) return p;
  final current = p.blocks[blockIndex].checked;
  if (current == null) return p;
  final blocks = [
    for (var i = 0; i < p.blocks.length; i++)
      if (i == blockIndex)
        p.blocks[i].copyWith(checked: !current)
      else
        p.blocks[i],
  ];
  final savedDelta = _patchedDeltaJson(p.deltaJson, blockIndex, !current);
  if (savedDelta != null) {
    return p.copyWith(blocks: blocks, deltaJson: savedDelta);
  }
  if (p.deltaJson != null) {
    // A delta exists but could not be mapped to the checklist row: fail
    // closed. Rebuilding it from blocks would destroy embed ops the blocks
    // only carry as label spans.
    return p;
  }
  // No saved delta to lose: rebuild it from a delta-less copy of the
  // flipped blocks (all other fields carried over explicitly) — blocks
  // are the only representation, so nothing is lost.
  final flipped = DocumentPayload(
    title: p.title,
    blocks: blocks,
    paperPresetId: p.paperPresetId,
    isLandscape: p.isLandscape,
    customWidth: p.customWidth,
    customHeight: p.customHeight,
    themeId: p.themeId,
    marginPreset: p.marginPreset,
    backgroundColor: p.backgroundColor,
    borderColor: p.borderColor,
    borderWidth: p.borderWidth,
    cornerRadius: p.cornerRadius,
    hasShadow: p.hasShadow,
    showHeaderBar: p.showHeaderBar,
    stackiStyle: p.stackiStyle,
  );
  final rebuilt = QuillDocumentAdapter.fromQuillDocument(
    title: p.title,
    document: QuillDocumentAdapter.toQuillDocument(flipped),
  );
  return p.copyWith(blocks: blocks, deltaJson: rebuilt.deltaJson);
}

/// Returns [deltaJson] with the `list` attribute of the newline-terminated
/// op ending block [blockIndex] set to `checked`/`unchecked` (matching
/// [checked]), preserving every other op byte-for-byte at the op level
/// (embeds included). Returns null when the delta is not a decodable op
/// list, has fewer newline terminators than [blockIndex], or has no
/// checklist attribute on that block's terminator.
String? _patchedDeltaJson(String? deltaJson, int blockIndex, bool checked) {
  if (deltaJson == null) return null;
  final List<dynamic> ops;
  try {
    final decoded = jsonDecode(deltaJson);
    if (decoded is! List) return null;
    ops = decoded;
  } on FormatException {
    return null;
  }
  // Blocks end at every '\n' (`fromQuillDocument` finishes a block per
  // newline), so locate the target by cumulative newline count, not op
  // index. The target's op must be unambiguous: the target newline is
  // that op's first (and only) newline and its final character.
  var terminatorsBefore = 0;
  for (var i = 0; i < ops.length; i++) {
    final op = ops[i];
    if (op is! Map) return null;
    final insert = op['insert'];
    if (insert is! String) continue; // embed op: never a block terminator
    final newlineCount = '\n'.allMatches(insert).length;
    if (newlineCount == 0) continue;
    if (terminatorsBefore + newlineCount <= blockIndex) {
      terminatorsBefore += newlineCount;
      continue;
    }
    // This op carries the target newline terminator.
    if (newlineCount > 1 || !insert.endsWith('\n')) return null;
    final attributes = op['attributes'];
    if (attributes is! Map) return null;
    final list = attributes['list'];
    // Verify the premise: the saved value must be the opposite of the
    // desired one (`checked` is the new state). A desynced payload fails
    // closed instead of being "repaired" onto the wrong op.
    final expectedExisting = checked ? 'unchecked' : 'checked';
    if (list != expectedExisting) return null;
    final patched = [
      for (var j = 0; j < ops.length; j++)
        if (j == i)
          <String, dynamic>{
            ...Map<String, dynamic>.from(op),
            'attributes': <String, dynamic>{
              ...Map<String, dynamic>.from(attributes),
              'list': checked ? 'checked' : 'unchecked',
            },
          }
        else
          ops[j],
    ];
    try {
      return jsonEncode(patched);
    } catch (_) {
      // e.g. a crafted huge-number literal decoded to Infinity.
      return null;
    }
  }
  return null;
}

/// Read-only document/todo reader used inside the moodboard explorer.
///
/// Renders directly from `DocumentPayload.blocks` (or `TodoListPayload.items`).
/// Checkbox rows report through [onToggleBlock]/[onToggleTodo]; when
/// [editable] is false they render disabled (`onChanged: null`).
class MoodboardDocumentReader extends StatelessWidget {
  const MoodboardDocumentReader({
    super.key,
    required this.node,
    required this.editable,
    required this.onToggleBlock,
    required this.onToggleTodo,
  });

  final CanvasNode node;
  final bool editable;
  final void Function(int blockIndex, bool checked) onToggleBlock;
  final void Function(String todoId, bool done) onToggleTodo;

  @override
  Widget build(BuildContext context) {
    final p = node.payload;
    if (p is DocumentPayload) {
      return _document(context, p);
    }
    if (p is TodoListPayload) {
      return _todo(context, p);
    }
    return const SizedBox.shrink();
  }

  Widget _document(BuildContext context, DocumentPayload p) {
    final titleStyle = Theme.of(
      context,
    ).textTheme.headlineLarge?.copyWith(fontWeight: FontWeight.w700);
    final headingStyle = Theme.of(context).textTheme.titleLarge;
    var firstBlock = true;
    final children = <Widget>[
      Text(p.title, style: titleStyle),
      const SizedBox(height: AppSpacing.xl),
    ];
    for (var i = 0; i < p.blocks.length; i++) {
      final b = p.blocks[i];
      if (b.type == RichTextBlockType.heading) {
        children.add(
          Padding(
            padding: EdgeInsets.only(
              top: firstBlock ? 0 : AppSpacing.xl,
              bottom: AppSpacing.sm,
            ),
            child: SelectableText(b.plainText, style: headingStyle),
          ),
        );
        firstBlock = false;
        continue;
      }
      firstBlock = false;
      if (b.checked != null) {
        children.add(
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(b.plainText),
            value: b.checked!,
            onChanged: editable ? (v) => onToggleBlock(i, v!) : null,
          ),
        );
      } else if (b.type == RichTextBlockType.bullet) {
        children.add(_row('•  ', b.plainText));
      } else {
        children.add(_paragraph(b));
      }
    }
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [for (final child in children) child],
    );
  }

  Widget _row(String marker, String text) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(marker),
        Expanded(
          child: SelectableText(text, style: const TextStyle(height: 1.55)),
        ),
      ],
    ),
  );

  Widget _paragraph(RichTextBlock b) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
    child: SelectableText(b.plainText, style: const TextStyle(height: 1.55)),
  );

  Widget _todo(BuildContext context, TodoListPayload p) {
    final titleStyle = Theme.of(
      context,
    ).textTheme.headlineLarge?.copyWith(fontWeight: FontWeight.w700);
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text(p.title, style: titleStyle),
        const SizedBox(height: AppSpacing.xl),
        for (final task in p.items)
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(task.text),
            value: task.isDone,
            onChanged: editable ? (v) => onToggleTodo(task.id, v!) : null,
          ),
      ],
    );
  }
}
