import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/mermaid/presentation/mermaid_node_preview.dart';
import 'package:varian/features/notes/domain/notes_canvas_bridge.dart';
import 'package:varian/features/notes/domain/workspace_note.dart';
import 'package:varian/features/notes/presentation/widgets/note_hover_preview.dart';

const _maxInlineMathBytes = 4096;
const _maxBlockMathBytes = 16 * 1024;
final _blockMathDelimiter = RegExp(r'^ {0,3}\$\$\s*$');
final _renderedCalloutHeaderPattern = RegExp(
  r'^ {0,3}>[ \t]*\[([A-Za-z][A-Za-z0-9_-]*)[ \t]+([▸▾])\]\((varian-callout://toggle/\d+/[01])\)(?:[ \t]+(.*))?[ \t]*$',
);
final _rawCalloutHeaderPattern = RegExp(
  r'^ {0,3}>[ \t]*\[!([A-Za-z][A-Za-z0-9_-]*)\]([+-])?(?:[ \t]+(.*))?[ \t]*$',
);
final _blockquoteContinuationPattern = RegExp(r'^ {0,3}> ?(.*)$');

/// Parses `[[canvas://<projectId>]]` and `[[canvas://<projectId>|label]]`
/// shorthand links into standard `varian-canvas://<projectId>` anchors.
class NotesCanvasWikiLinkSyntax extends md.InlineSyntax {
  NotesCanvasWikiLinkSyntax()
    : super(
        r'\[\[[cC][aA][nN][vV][aA][sS]://([^\]\n|]+)(?:\|([^\]\n]*))?\]\]',
        startCharacter: 0x5B,
      );

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    final parsed = NotesCanvasBridge.parseCanvasLink(match[0]!);
    if (parsed == null) return false;
    final label = parsed.label ?? parsed.projectId;
    final anchor = md.Element('a', [md.Text('Canvas: $label')])
      ..attributes['href'] = NotesCanvasBridge.buildCanvasUri(parsed.projectId);
    parser.addNode(anchor);
    return true;
  }
}

class NotesInlineMathSyntax extends md.InlineSyntax {
  NotesInlineMathSyntax()
    : super(r'\$(?!\$)([^$\n]+)\$(?!\$)', startCharacter: 0x24);

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    final expression = match[1]!;
    if (utf8.encode(expression).length > _maxInlineMathBytes) {
      parser.advanceBy(match[0]!.length);
      return false;
    }
    final element = md.Element('notes-inline-math', [md.Text(expression)])
      ..attributes['source'] = match[0]!;
    parser.addNode(element);
    return true;
  }
}

class NotesBlockMathSyntax extends md.BlockSyntax {
  const NotesBlockMathSyntax();

  @override
  RegExp get pattern => _blockMathDelimiter;

  @override
  bool canParse(md.BlockParser parser) {
    if (!pattern.hasMatch(parser.current.content)) return false;
    var sourceBytes = 0;
    var sourceLines = 0;
    for (var ahead = 1; ; ahead++) {
      final line = parser.peek(ahead);
      if (line == null) return false;
      if (pattern.hasMatch(line.content)) {
        return sourceBytes <= _maxBlockMathBytes && sourceLines <= 512;
      }
      sourceBytes += utf8.encode(line.content).length + 1;
      sourceLines++;
      if (sourceBytes > _maxBlockMathBytes || sourceLines > 512) return false;
    }
  }

  @override
  md.Node? parse(md.BlockParser parser) {
    parser.advance();
    final lines = <String>[];
    while (!parser.isDone && !pattern.hasMatch(parser.current.content)) {
      lines.add(parser.current.content);
      parser.advance();
    }
    if (parser.isDone) return null;
    parser.advance();
    final expression = lines.join('\n');
    final element = md.Element('notes-block-math', [md.Text(expression)])
      ..attributes['source'] = '\$\$\n$expression\n\$\$';
    return element;
  }
}

/// Parses Obsidian callout blockquotes (both `renderWorkspaceCallouts`
/// transformed headers and raw `> [!type]` syntax) into `<notes-callout>` nodes.
class NotesCalloutBlockSyntax extends md.BlockSyntax {
  const NotesCalloutBlockSyntax();

  @override
  RegExp get pattern => RegExp(
    r'^ {0,3}>[ \t]*(?:\[[A-Za-z][A-Za-z0-9_-]*[ \t]+[▸▾]\]\(varian-callout://toggle/|\[![A-Za-z][A-Za-z0-9_-]*\])',
  );

  @override
  bool canParse(md.BlockParser parser) {
    final line = parser.current.content;
    return _renderedCalloutHeaderPattern.hasMatch(line) ||
        _rawCalloutHeaderPattern.hasMatch(line);
  }

  @override
  md.Node? parse(md.BlockParser parser) {
    final headerLine = parser.current.content;
    final renderedMatch = _renderedCalloutHeaderPattern.firstMatch(headerLine);
    final rawMatch = renderedMatch == null
        ? _rawCalloutHeaderPattern.firstMatch(headerLine)
        : null;
    if (renderedMatch == null && rawMatch == null) return null;

    final String type;
    final bool collapsed;
    final bool foldable;
    final String href;
    final String rawTitle;
    if (renderedMatch != null) {
      type = renderedMatch.group(1)!.toLowerCase();
      collapsed = renderedMatch.group(2) == '▸';
      foldable = true;
      href = renderedMatch.group(3)!;
      rawTitle = (renderedMatch.group(4) ?? '').trim();
    } else {
      type = rawMatch!.group(1)!.toLowerCase();
      final foldMarker = rawMatch.group(2);
      collapsed = foldMarker == '-';
      foldable = foldMarker != null;
      href = '';
      rawTitle = (rawMatch.group(3) ?? '').trim();
    }

    parser.advance();
    final bodyLines = <String>[];
    while (!parser.isDone) {
      final line = parser.current.content;
      final cont = _blockquoteContinuationPattern.firstMatch(line);
      if (cont == null) break;
      bodyLines.add(cont.group(1) ?? '');
      parser.advance();
    }

    var body = bodyLines.join('\n').trimRight();
    if (collapsed && body.trim() == '…') {
      body = '';
    }
    final title = rawTitle.isNotEmpty
        ? rawTitle
        : '${type[0].toUpperCase()}${type.substring(1)}';

    return md.Element('notes-callout', const [])
      ..attributes['type'] = type
      ..attributes['title'] = title
      ..attributes['collapsed'] = collapsed ? '1' : '0'
      ..attributes['foldable'] = foldable ? '1' : '0'
      ..attributes['href'] = href
      ..attributes['body'] = body;
  }
}

/// Parses `[☐](varian-task://toggle/N)` and `[☑](varian-task://toggle/N)`
/// interactive task checkboxes, wrapping checked task text in `<del>`.
class NotesTaskCheckboxSyntax extends md.InlineSyntax {
  NotesTaskCheckboxSyntax()
    : super(
        r'\[(☐|☑)\]\((varian-task://toggle/\d+)\)(?:[ \t]+([^\n]*))?',
        startCharacter: 0x5B,
      );

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    final symbol = match[1]!;
    final href = match[2]!;
    final checked = symbol == '☑';
    final rest = match[3];
    if (!checked) {
      // Only consume the checkbox token so following inline links/text parse normally.
      final endOfCheckbox = match.start + '[$symbol]($href)'.length;
      final consumedDelta = match[0]!.length - (endOfCheckbox - match.start);
      if (consumedDelta > 0) {
        parser.pos -= consumedDelta;
      }
      final checkbox = md.Element('notes-task-checkbox', [md.Text(symbol)])
        ..attributes['checked'] = 'false'
        ..attributes['href'] = href;
      parser.addNode(checkbox);
      return true;
    }

    final checkbox = md.Element('notes-task-checkbox', [md.Text(symbol)])
      ..attributes['checked'] = 'true'
      ..attributes['href'] = href;
    parser.addNode(checkbox);
    if (rest != null && rest.isNotEmpty) {
      parser.addNode(md.Text(' '));
      final inlineNodes = md.InlineParser(rest, parser.document).parse();
      parser.addNode(md.Element('del', inlineNodes));
    }
    return true;
  }
}

class NotesTaskCheckboxBuilder extends MarkdownElementBuilder {
  NotesTaskCheckboxBuilder({this.onToggleTask});

  final void Function(String href)? onToggleTask;

  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    final checked = element.attributes['checked'] == 'true';
    final href = element.attributes['href'] ?? '';
    final tokens = context.appTokens;
    return Semantics(
      button: true,
      checked: checked,
      label: checked ? 'Completed task' : 'Open task',
      child: InkWell(
        onTap: href.isEmpty ? null : () => onToggleTask?.call(href),
        borderRadius: BorderRadius.circular(4),
        child: Padding(
          padding: const EdgeInsets.only(right: 4, top: 1, bottom: 1),
          child: Icon(
            checked
                ? shadcn.LucideIcons.squareCheck
                : shadcn.LucideIcons.square,
            size: 16,
            color: checked ? tokens.accent : tokens.textMuted,
          ),
        ),
      ),
    );
  }
}

class NotesCalloutElementBuilder extends MarkdownElementBuilder {
  NotesCalloutElementBuilder({
    this.onTapLink,
    this.imageBuilder,
    this.styleSheet,
  });

  final void Function(String href)? onTapLink;
  final MarkdownImageBuilder? imageBuilder;
  final MarkdownStyleSheet? styleSheet;

  @override
  bool isBlockElement() => true;

  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    final type = element.attributes['type'] ?? 'note';
    final title = element.attributes['title'] ?? 'Note';
    final collapsed = element.attributes['collapsed'] == '1';
    final foldable = element.attributes['foldable'] == '1';
    final href = element.attributes['href'] ?? '';
    final body = element.attributes['body'] ?? '';
    final tokens = context.appTokens;
    final (:color, :icon) = _calloutStyle(type, tokens);

    return Container(
      key: ValueKey('notes-callout-card-$type'),
      margin: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(tokens.controlRadius),
        border: Border.all(
          color: color.withValues(alpha: 0.28),
          width: AppBorder.thin,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(tokens.controlRadius),
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border(left: BorderSide(color: color, width: 3)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              InkWell(
                onTap: href.isEmpty ? null : () => onTapLink?.call(href),
                borderRadius: BorderRadius.circular(tokens.controlRadius),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: AppSpacing.sm,
                  ),
                  child: Row(
                    children: [
                      Icon(icon, size: 15, color: color),
                      const SizedBox(width: AppSpacing.xs),
                      Expanded(
                        child: Text(
                          title,
                          style: Theme.of(context).textTheme.labelLarge
                              ?.copyWith(
                                color: color,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                      ),
                      if (foldable || href.isNotEmpty)
                        Icon(
                          collapsed
                              ? shadcn.LucideIcons.chevronRight
                              : shadcn.LucideIcons.chevronDown,
                          size: 14,
                          color: color,
                        ),
                    ],
                  ),
                ),
              ),
              if (!collapsed && body.trim().isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.md,
                    0,
                    AppSpacing.md,
                    AppSpacing.sm,
                  ),
                  child: MarkdownBody(
                    data: body,
                    selectable: true,
                    shrinkWrap: true,
                    styleSheet: styleSheet,
                    imageBuilder: imageBuilder,
                    blockSyntaxes: const [NotesBlockMathSyntax()],
                    inlineSyntaxes: [
                      NotesInlineMathSyntax(),
                      NotesTaskCheckboxSyntax(),
                      NotesCanvasWikiLinkSyntax(),
                    ],
                    builders: {
                      'notes-inline-math': NotesMathElementBuilder.inline(),
                      'notes-block-math': NotesMathElementBuilder.block(),
                      'notes-task-checkbox': NotesTaskCheckboxBuilder(
                        onToggleTask: onTapLink,
                      ),
                      'pre': NotesCodeBlockBuilder(),
                    },
                    onTapLink: (_, linkHref, _) {
                      if (linkHref != null) onTapLink?.call(linkHref);
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  static ({Color color, IconData icon}) _calloutStyle(
    String type,
    AppTokens tokens,
  ) {
    return switch (type.toLowerCase()) {
      'tip' || 'hint' || 'important' => (
        color: tokens.success,
        icon: shadcn.LucideIcons.lightbulb,
      ),
      'success' ||
      'check' ||
      'done' => (color: tokens.success, icon: shadcn.LucideIcons.check),
      'warning' || 'caution' || 'attention' => (
        color: tokens.warning,
        icon: shadcn.LucideIcons.triangleAlert,
      ),
      'question' ||
      'help' ||
      'faq' => (color: tokens.warning, icon: shadcn.LucideIcons.circleHelp),
      'danger' ||
      'error' ||
      'bug' ||
      'failure' ||
      'fail' => (color: tokens.danger, icon: shadcn.LucideIcons.octagonAlert),
      'info' => (color: tokens.info, icon: shadcn.LucideIcons.info),
      'todo' => (color: tokens.info, icon: shadcn.LucideIcons.circleCheck),
      'abstract' ||
      'summary' ||
      'tldr' => (color: tokens.accent, icon: shadcn.LucideIcons.clipboardList),
      'example' => (color: tokens.info, icon: shadcn.LucideIcons.list),
      'quote' ||
      'cite' => (color: tokens.textMuted, icon: shadcn.LucideIcons.quote),
      _ => (color: tokens.accent, icon: shadcn.LucideIcons.pencil),
    };
  }
}

class NotesMathElementBuilder extends MarkdownElementBuilder {
  NotesMathElementBuilder.inline() : _display = false;
  NotesMathElementBuilder.block() : _display = true;

  final bool _display;

  @override
  bool isBlockElement() => _display;

  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    final expression = element.textContent;
    final source = element.attributes['source'] ?? expression;
    return Math.tex(
      expression,
      mathStyle: _display ? MathStyle.display : MathStyle.text,
      textStyle: parentStyle ?? preferredStyle,
      onErrorFallback: (_) => Text(source),
    );
  }
}

/// Renders fenced code blocks with a language pill header and one-click Copy
/// action, delegating `language-mermaid` blocks to [NotesMermaidBlockPreview].
class NotesCodeBlockBuilder extends MarkdownElementBuilder {
  NotesCodeBlockBuilder();

  @override
  bool isBlockElement() => true;

  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    final code = element.children?.whereType<md.Element>().firstOrNull;
    final rawClass = code?.attributes['class']?.trim() ?? '';
    final language = rawClass.toLowerCase().startsWith('language-')
        ? rawClass.substring('language-'.length).trim()
        : '';
    if (language.toLowerCase() == 'mermaid') {
      return NotesMermaidBlockPreview(source: code!.textContent);
    }
    var source = code?.textContent ?? element.textContent;
    if (source.endsWith('\n')) {
      source = source.substring(0, source.length - 1);
    }
    return _NotesCodeBlockCard(language: language, source: source);
  }
}

typedef NotesMermaidCodeBlockBuilder = NotesCodeBlockBuilder;

class _NotesCodeBlockCard extends StatefulWidget {
  const _NotesCodeBlockCard({required this.language, required this.source});

  final String language;
  final String source;

  @override
  State<_NotesCodeBlockCard> createState() => _NotesCodeBlockCardState();
}

class _NotesCodeBlockCardState extends State<_NotesCodeBlockCard> {
  bool _copied = false;

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.source));
    if (!mounted) return;
    setState(() => _copied = true);
    try {
      showUiToast(context, 'Code copied to clipboard.');
    } catch (_) {
      // Widget tests without an Overlay/Toast host still update inline state.
    }
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final label = widget.language.isEmpty ? 'code' : widget.language;
    return Container(
      key: ValueKey('notes-code-block-$label'),
      margin: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      decoration: BoxDecoration(
        color: tokens.panelElevated,
        borderRadius: BorderRadius.circular(tokens.controlRadius),
        border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm,
              vertical: AppSpacing.xxs,
            ),
            decoration: BoxDecoration(
              color: tokens.panel,
              borderRadius: BorderRadius.vertical(
                top: Radius.circular(tokens.controlRadius),
              ),
              border: Border(
                bottom: BorderSide(
                  color: tokens.panelBorder,
                  width: AppBorder.thin,
                ),
              ),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.xs,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: tokens.accentSoft,
                    borderRadius: BorderRadius.circular(AppRadius.control),
                  ),
                  child: Text(
                    label,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: tokens.accent,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const Spacer(),
                UiButton(
                  key: const ValueKey('notes-code-copy-button'),
                  variant: UiButtonVariant.ghost,
                  size: UiButtonSize.sm,
                  onPressed: _copy,
                  prefix: Icon(
                    _copied
                        ? shadcn.LucideIcons.check
                        : shadcn.LucideIcons.copy,
                    size: 13,
                    color: _copied ? tokens.success : tokens.textMuted,
                  ),
                  child: Text(_copied ? 'Copied' : 'Copy'),
                ),
              ],
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.all(AppSpacing.md),
            child: SelectableText(
              widget.source,
              style: TextStyle(
                fontFamily: 'FiraCode',
                fontSize: 13,
                height: 1.5,
                color: tokens.text,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class NotesMermaidBlockPreview extends StatefulWidget {
  const NotesMermaidBlockPreview({required this.source, super.key});

  final String source;

  @override
  State<NotesMermaidBlockPreview> createState() =>
      _NotesMermaidBlockPreviewState();
}

class _NotesMermaidBlockPreviewState extends State<NotesMermaidBlockPreview> {
  bool _renderFailed = false;

  @override
  Widget build(BuildContext context) {
    final sourceError = MermaidSourceLimits.validate(widget.source);
    if (_renderFailed || sourceError != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            sourceError?.message ??
                'Mermaid preview failed. Source is preserved:',
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 220),
            child: SingleChildScrollView(child: SelectableText(widget.source)),
          ),
        ],
      );
    }
    return SizedBox(
      height: 220,
      child: MermaidNodePreview(
        payload: MermaidPayload(source: widget.source),
        onRenderStateChanged: (payload) {
          if (payload.cachedSvg == null && mounted) {
            setState(() => _renderFailed = true);
          }
        },
      ),
    );
  }
}

MarkdownStyleSheet buildNotesMarkdownStyleSheet(BuildContext context) {
  final tokens = context.appTokens;
  final theme = Theme.of(context);
  final base = MarkdownStyleSheet.fromTheme(theme);
  return base.copyWith(
    p: theme.textTheme.bodyMedium?.copyWith(
      color: tokens.text,
      height: 1.65,
      fontSize: 15,
    ),
    h1: theme.textTheme.headlineMedium?.copyWith(
      color: tokens.text,
      fontWeight: FontWeight.w700,
    ),
    h2: theme.textTheme.headlineSmall?.copyWith(
      color: tokens.text,
      fontWeight: FontWeight.w600,
    ),
    h3: theme.textTheme.titleLarge?.copyWith(
      color: tokens.text,
      fontWeight: FontWeight.w600,
    ),
    a: TextStyle(color: tokens.accent, decoration: TextDecoration.underline),
    del: TextStyle(
      color: tokens.textMuted,
      decoration: TextDecoration.lineThrough,
      decorationColor: tokens.textMuted,
    ),
    blockquoteDecoration: BoxDecoration(
      color: tokens.panel.withValues(alpha: 0.5),
      border: Border(left: BorderSide(color: tokens.accent, width: 3)),
    ),
    blockquotePadding: const EdgeInsets.symmetric(
      horizontal: AppSpacing.md,
      vertical: AppSpacing.xs,
    ),
    code: TextStyle(
      fontFamily: 'FiraCode',
      fontSize: 13,
      color: tokens.text,
      backgroundColor: tokens.panelElevated,
    ),
    codeblockDecoration: const BoxDecoration(),
    codeblockPadding: EdgeInsets.zero,
    horizontalRuleDecoration: BoxDecoration(
      border: Border(
        top: BorderSide(color: tokens.panelBorder, width: AppBorder.thin),
      ),
    ),
    tableBorder: TableBorder.all(
      color: tokens.panelBorder,
      width: AppBorder.thin,
    ),
    tableHead: theme.textTheme.labelMedium?.copyWith(
      color: tokens.text,
      fontWeight: FontWeight.w600,
    ),
    tableBody: theme.textTheme.bodySmall?.copyWith(color: tokens.text),
  );
}

class NotesLinkElementBuilder extends MarkdownElementBuilder {
  NotesLinkElementBuilder({this.onTapLink, this.resolveNoteById});

  final void Function(String href)? onTapLink;
  final WorkspaceNote? Function(String noteId)? resolveNoteById;

  @override
  bool isBlockElement() => false;

  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    final href = element.attributes['href'];
    if (href == null || href.isEmpty) return null;

    final tokens = context.appTokens;
    final noteId = NotesCanvasBridge.parseNoteIdFromUri(href);
    if (noteId != null && resolveNoteById != null) {
      final target = resolveNoteById!(noteId);
      if (target == null) return null;
      final label = element.textContent.trim().isEmpty
          ? target.title
          : element.textContent;
      return NoteHoverPreviewTrigger(
        note: target,
        child: InkWell(
          key: ValueKey('wikilink-preview-chip-${target.id}'),
          onTap: onTapLink == null ? null : () => onTapLink!(href),
          borderRadius: BorderRadius.circular(AppRadius.control),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
            decoration: BoxDecoration(
              color: tokens.accentSoft,
              borderRadius: BorderRadius.circular(AppRadius.control),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  shadcn.LucideIcons.fileText,
                  size: 12,
                  color: tokens.accent,
                ),
                const SizedBox(width: 4),
                Text(
                  label,
                  style: (parentStyle ?? preferredStyle ?? const TextStyle())
                      .copyWith(
                        color: tokens.accent,
                        decoration: TextDecoration.underline,
                        decorationColor: tokens.accent,
                      ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final canvasProjectId = NotesCanvasBridge.parseCanvasProjectId(href);
    if (canvasProjectId != null && resolveNoteById != null) {
      final label = element.textContent.trim().isEmpty
          ? 'Canvas: $canvasProjectId'
          : element.textContent;
      return InkWell(
        key: ValueKey('canvas-link-preview-chip-$canvasProjectId'),
        onTap: onTapLink == null ? null : () => onTapLink!(href),
        borderRadius: BorderRadius.circular(AppRadius.control),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
          decoration: BoxDecoration(
            color: tokens.accentSoft,
            borderRadius: BorderRadius.circular(AppRadius.control),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                shadcn.LucideIcons.layoutGrid,
                size: 12,
                color: tokens.accent,
              ),
              const SizedBox(width: 4),
              Text(
                label,
                style: (parentStyle ?? preferredStyle ?? const TextStyle())
                    .copyWith(
                      color: tokens.accent,
                      fontWeight: FontWeight.w500,
                    ),
              ),
            ],
          ),
        ),
      );
    }

    return null;
  }
}

Map<String, MarkdownElementBuilder> buildNotesMarkdownElementBuilders({
  void Function(String href)? onTapLink,
  MarkdownImageBuilder? imageBuilder,
  MarkdownStyleSheet? styleSheet,
  WorkspaceNote? Function(String noteId)? resolveNoteById,
}) => <String, MarkdownElementBuilder>{
  if (resolveNoteById != null)
    'a': NotesLinkElementBuilder(
      onTapLink: onTapLink,
      resolveNoteById: resolveNoteById,
    ),
  'notes-inline-math': NotesMathElementBuilder.inline(),
  'notes-block-math': NotesMathElementBuilder.block(),
  'notes-callout': NotesCalloutElementBuilder(
    onTapLink: onTapLink,
    imageBuilder: imageBuilder,
    styleSheet: styleSheet,
  ),
  'notes-task-checkbox': NotesTaskCheckboxBuilder(onToggleTask: onTapLink),
  'pre': NotesCodeBlockBuilder(),
};

final notesMarkdownElementBuilders = <String, MarkdownElementBuilder>{
  'notes-inline-math': NotesMathElementBuilder.inline(),
  'notes-block-math': NotesMathElementBuilder.block(),
  'notes-callout': NotesCalloutElementBuilder(),
  'notes-task-checkbox': NotesTaskCheckboxBuilder(),
  'pre': NotesCodeBlockBuilder(),
};
