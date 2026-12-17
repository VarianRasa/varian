import 'dart:convert';

import 'package:flutter_quill/flutter_quill.dart' as quill;
import 'package:flutter_quill/quill_delta.dart' as qd;
import 'package:markdown/markdown.dart' as md;
import 'package:markdown_quill/markdown_quill.dart';
import 'package:varian/features/notes/domain/note_markdown_metadata.dart';
import 'package:varian/features/notes/domain/workspace_note_attachments.dart';

/// Bidirectional Markdown <-> Quill [qd.Delta] converter for Obsidian Docs mode.
///
/// Preserves leading YAML frontmatter, GFM blocks (headings H1..H6, lists,
/// checklists, blockquotes, fenced code blocks, dividers, tables), wikilinks,
/// `#tags`, attachment embeds (including per-embed settings), and extended Docs
/// formatting (`underline`, `highlight`, `color`, `font`, `size`, and line `align`).
class NotesMarkdownQuillBridge {
  const NotesMarkdownQuillBridge._();

  static const String noteAttachmentEmbedType = 'note-attachment';

  static const String defaultHighlightHex = '#FEF08A';

  static const String _alignSentinelPrefix = '\uE100align:';
  static const String _indentSentinelPrefix = '\uE100indent:';
  static const String _sentinelSuffix = '\uE101';

  static final RegExp _lineAlignComment = RegExp(
    r'^<!--\s*align:(left|center|right|justify)\s*-->\s*',
  );
  static final RegExp _lineIndentComment = RegExp(
    r'^<!--\s*indent:([1-8])\s*-->\s*',
  );
  static final RegExp _sentinelPattern = RegExp(
    r'\uE100(?:align:(left|center|right|justify)|indent:([1-8]))\uE101',
  );

  static md.Document _buildMarkdownDocument() => md.Document(
    encodeHtml: false,
    extensionSet: md.ExtensionSet.gitHubFlavored,
    blockSyntaxes: const [EmbeddableTableSyntax()],
    inlineSyntaxes: [
      _NoteAttachmentEmbedSyntax(),
      _UnderlineTagSyntax(),
      _HighlightEqualsSyntax(),
      _HighlightMarkTagSyntax(),
      _StyledSpanTagSyntax(),
    ],
  );

  static Map<String, ElementToEmbeddableConvertor> get _customEmbedAttrs => {
    noteAttachmentEmbedType: (elAttrs) =>
        quill.BlockEmbed(noteAttachmentEmbedType, elAttrs['src'] ?? ''),
  };

  static Map<String, ElementToAttributeConvertor> get _customBlockAttrs => {
    'h4': (_) => [const quill.HeaderAttribute(level: 4)],
    'h5': (_) => [const quill.HeaderAttribute(level: 5)],
    'h6': (_) => [const quill.HeaderAttribute(level: 6)],
  };

  static Map<String, ElementToAttributeConvertor> get _customInlineAttrs => {
    'u': (_) => [quill.Attribute.underline],
    'mark': (element) {
      final color = element.attributes['data-color'];
      return [
        quill.BackgroundAttribute(
          color != null && color.isNotEmpty ? color : defaultHighlightHex,
        ),
      ];
    },
    'quill-span': (element) {
      final attrs = <quill.Attribute<dynamic>>[];
      final color = element.attributes['data-color'];
      if (color != null && color.isNotEmpty) {
        attrs.add(quill.ColorAttribute(color));
      }
      final bg = element.attributes['data-bg'];
      if (bg != null && bg.isNotEmpty) {
        attrs.add(quill.BackgroundAttribute(bg));
      }
      final font = element.attributes['data-font'];
      if (font != null && font.isNotEmpty) {
        attrs.add(quill.FontAttribute(font));
      }
      final size = element.attributes['data-size'];
      if (size != null && size.isNotEmpty) {
        attrs.add(quill.SizeAttribute(size));
      }
      return attrs;
    },
  };

  /// Splits [fullMarkdown] into preserved YAML frontmatter metadata + Quill [quill.Document].
  static ({NoteMarkdownMetadata metadata, quill.Document document})
  fromFullMarkdown(String fullMarkdown) {
    final metadata = parseNoteMarkdownMetadata(fullMarkdown);
    return (metadata: metadata, document: bodyToQuillDocument(metadata.body));
  }

  /// Reassembles YAML [metadata] + converted Markdown body from [document].
  static String toFullMarkdown({
    required NoteMarkdownMetadata metadata,
    required quill.Document document,
  }) {
    final body = quillDocumentToMarkdownBody(document);
    final raw = metadata.frontmatterRaw;
    if (raw == null) return body;
    return '---\n$raw\n---\n$body';
  }

  /// Converts a Markdown [body] string (without YAML frontmatter) into a [quill.Document].
  static quill.Document bodyToQuillDocument(String body) {
    final normalized = body.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    if (normalized.trim().isEmpty) {
      return quill.Document();
    }

    // Replace optional per-line metadata comments (`<!-- align:... -->`, `<!-- indent:... -->`)
    // with inline private-use sentinels so blank lines never shift line indices.
    final rawLines = normalized.split('\n');
    final cleanedLines = <String>[];
    var hasSentinels = false;
    for (final rawLine in rawLines) {
      var line = rawLine;
      final prefix = StringBuffer();
      final alignMatch = _lineAlignComment.firstMatch(line);
      if (alignMatch != null) {
        prefix.write(
          '$_alignSentinelPrefix${alignMatch.group(1)}$_sentinelSuffix',
        );
        line = line.substring(alignMatch.end);
        hasSentinels = true;
      }
      final indentMatch = _lineIndentComment.firstMatch(line);
      if (indentMatch != null) {
        prefix.write(
          '$_indentSentinelPrefix${indentMatch.group(1)}$_sentinelSuffix',
        );
        line = line.substring(indentMatch.end);
        hasSentinels = true;
      }
      cleanedLines.add('${prefix.toString()}$line');
    }

    try {
      final converter = MarkdownToDelta(
        markdownDocument: _buildMarkdownDocument(),
        customElementToBlockAttribute: _customBlockAttrs,
        customElementToInlineAttribute: _customInlineAttrs,
        customElementToEmbeddable: _customEmbedAttrs,
        softLineBreak: true,
      );
      var delta = converter.convert(cleanedLines.join('\n'));
      if (delta.isEmpty) {
        return quill.Document();
      }
      if (hasSentinels) {
        delta = _applyLineSentinels(delta);
      }
      final last = delta.last.value;
      if (last is! String || !last.endsWith('\n')) {
        delta.insert('\n');
      }
      return quill.Document.fromDelta(delta);
    } catch (_) {
      final fallback = qd.Delta()..insert('$normalized\n');
      return quill.Document.fromDelta(fallback);
    }
  }

  static qd.Delta _applyLineSentinels(qd.Delta source) {
    final result = qd.Delta();
    String? pendingAlign;
    int? pendingIndent;

    for (final op in source.toList()) {
      final data = op.data;
      if (data is! String) {
        result.push(op);
        continue;
      }

      final cleanedText = data.replaceAllMapped(_sentinelPattern, (match) {
        if (match[1] != null) pendingAlign = match[1];
        if (match[2] != null) pendingIndent = int.tryParse(match[2]!);
        return '';
      });

      if (!cleanedText.contains('\n')) {
        if (cleanedText.isNotEmpty) {
          result.insert(cleanedText, op.attributes);
        }
        continue;
      }

      final parts = cleanedText.split('\n');
      for (var i = 0; i < parts.length; i++) {
        final segment = parts[i];
        if (segment.isNotEmpty) {
          result.insert(segment, op.attributes);
        }
        if (i < parts.length - 1) {
          Map<String, dynamic>? attrs = op.attributes == null
              ? null
              : Map<String, dynamic>.from(op.attributes!);
          if (pendingAlign != null || pendingIndent != null) {
            attrs ??= <String, dynamic>{};
            if (pendingAlign != null) {
              attrs[quill.Attribute.align.key] = pendingAlign;
            }
            if (pendingIndent != null &&
                !attrs.containsKey(quill.Attribute.list.key)) {
              attrs[quill.Attribute.indent.key] = pendingIndent;
            }
            pendingAlign = null;
            pendingIndent = null;
          }
          result.insert('\n', attrs == null || attrs.isEmpty ? null : attrs);
        }
      }
    }
    return result;
  }

  /// Converts a [quill.Document] cleanly back into Markdown body text.
  static String quillDocumentToMarkdownBody(quill.Document document) {
    if (document.toPlainText().trim().isEmpty &&
        document.toDelta().toList().every((op) => op.data is String)) {
      return '';
    }

    final converter = DeltaToMarkdown(
      customContentHandler: _writeUnescapedText,
      customTextAttrsHandlers: _customExportTextHandlers,
      customEmbedHandlers: {
        noteAttachmentEmbedType: (embed, out) {
          final raw = embed.value.data?.toString() ?? '';
          final uri = Uri.tryParse(raw);
          if (uri != null &&
              uri.scheme == 'varian-note-attachment' &&
              uri.host.isNotEmpty) {
            final settings = NoteAttachmentSettings.fromUri(uri);
            out.write(settings.toEmbedMarkdown(uri.host));
          }
        },
      },
    );

    // Export line by line so we can keep clean Markdown while preserving
    // alignment and paragraph indentation metadata if present.
    final delta = document.toDelta();
    var markdown = converter.convert(delta);

    // Post-process alignment / non-list indent from Quill document lines.
    markdown = _injectLineMetadataComments(document, markdown);

    // Trim trailing newline noise added by DeltaToMarkdown while keeping single spacing neat.
    while (markdown.endsWith('\n\n\n')) {
      markdown = markdown.substring(0, markdown.length - 1);
    }
    return markdown.trimRight();
  }

  static void _writeUnescapedText(quill.QuillText text, StringSink out) {
    out.write(text.value);
  }

  static Map<String, CustomAttributeHandler> get _customExportTextHandlers => {
    quill.Attribute.italic.key: CustomAttributeHandler(
      beforeContent: (attr, node, out) {
        if (!_prevHasAttr(node, attr.key)) out.write('*');
      },
      afterContent: (attr, node, out) {
        if (!_nextHasAttr(node, attr.key)) out.write('*');
      },
    ),
    quill.Attribute.underline.key: CustomAttributeHandler(
      beforeContent: (attr, node, out) {
        if (!_prevHasAttr(node, attr.key)) out.write('<u>');
      },
      afterContent: (attr, node, out) {
        if (!_nextHasAttr(node, attr.key)) out.write('</u>');
      },
    ),
    quill.Attribute.background.key: CustomAttributeHandler(
      beforeContent: (attr, node, out) {
        final color = attr.value?.toString() ?? defaultHighlightHex;
        if (!_prevHasAttrValue(node, attr.key, color)) {
          if (color.toUpperCase() == defaultHighlightHex) {
            out.write('==');
          } else {
            out.write('<mark data-color="$color">');
          }
        }
      },
      afterContent: (attr, node, out) {
        final color = attr.value?.toString() ?? defaultHighlightHex;
        if (!_nextHasAttrValue(node, attr.key, color)) {
          if (color.toUpperCase() == defaultHighlightHex) {
            out.write('==');
          } else {
            out.write('</mark>');
          }
        }
      },
    ),
    quill.Attribute.color.key: CustomAttributeHandler(
      beforeContent: (attr, node, out) {
        final val = attr.value?.toString();
        if (val != null && !_prevHasAttrValue(node, attr.key, val)) {
          out.write('<span style="color:$val">');
        }
      },
      afterContent: (attr, node, out) {
        final val = attr.value?.toString();
        if (val != null && !_nextHasAttrValue(node, attr.key, val)) {
          out.write('</span>');
        }
      },
    ),
    quill.Attribute.font.key: CustomAttributeHandler(
      beforeContent: (attr, node, out) {
        final val = attr.value?.toString();
        if (val != null && !_prevHasAttrValue(node, attr.key, val)) {
          out.write('<span style="font-family:$val">');
        }
      },
      afterContent: (attr, node, out) {
        final val = attr.value?.toString();
        if (val != null && !_nextHasAttrValue(node, attr.key, val)) {
          out.write('</span>');
        }
      },
    ),
    quill.Attribute.size.key: CustomAttributeHandler(
      beforeContent: (attr, node, out) {
        final val = attr.value?.toString();
        if (val != null && !_prevHasAttrValue(node, attr.key, val)) {
          out.write('<span style="font-size:$val">');
        }
      },
      afterContent: (attr, node, out) {
        final val = attr.value?.toString();
        if (val != null && !_nextHasAttrValue(node, attr.key, val)) {
          out.write('</span>');
        }
      },
    ),
  };

  static bool _prevHasAttr(quill.Node node, String key) =>
      node.previous?.style.containsKey(key) == true;

  static bool _nextHasAttr(quill.Node node, String key) =>
      node.next?.style.containsKey(key) == true;

  static bool _prevHasAttrValue(quill.Node node, String key, Object value) {
    final prev = node.previous;
    if (prev == null || !prev.style.containsKey(key)) return false;
    return prev.style.attributes[key]?.value?.toString() == value.toString();
  }

  static bool _nextHasAttrValue(quill.Node node, String key, Object value) {
    final next = node.next;
    if (next == null || !next.style.containsKey(key)) return false;
    return next.style.attributes[key]?.value?.toString() == value.toString();
  }

  static String _injectLineMetadataComments(
    quill.Document document,
    String markdown,
  ) {
    final lineAttrs = <({String? align, int? indent})>[];
    for (final child in document.root.children) {
      if (child is quill.Line) {
        if (child.toPlainText().trim().isEmpty) continue;
        final align = child.style.attributes[quill.Attribute.align.key]?.value
            ?.toString();
        final indentRaw =
            child.style.attributes[quill.Attribute.indent.key]?.value;
        final isList = child.style.containsKey(quill.Attribute.list.key);
        final indent = !isList && indentRaw is int && indentRaw > 0
            ? indentRaw
            : null;
        lineAttrs.add((align: align, indent: indent));
      } else if (child is quill.Block) {
        for (final line in child.children) {
          if (line.toPlainText().trim().isEmpty) continue;
          lineAttrs.add((
            align: line.style.attributes[quill.Attribute.align.key]?.value
                ?.toString(),
            indent: null,
          ));
        }
      }
    }

    final hasCustomLineAttrs = lineAttrs.any(
      (item) =>
          (item.align != null && item.align != 'left') || item.indent != null,
    );
    if (!hasCustomLineAttrs) return markdown;

    final outLines = const LineSplitter().convert(markdown);
    final buffer = StringBuffer();
    var metaIdx = 0;
    for (var i = 0; i < outLines.length; i++) {
      final line = outLines[i];
      if (metaIdx < lineAttrs.length &&
          line.trim().isNotEmpty &&
          !line.trimLeft().startsWith('```')) {
        final meta = lineAttrs[metaIdx];
        if (meta.align != null && meta.align != 'left') {
          buffer.write('<!-- align:${meta.align} --> ');
        }
        if (meta.indent != null) {
          buffer.write('<!-- indent:${meta.indent} --> ');
        }
        metaIdx++;
      }
      buffer.write(line);
      if (i < outLines.length - 1) buffer.writeln();
    }
    return buffer.toString();
  }
}

class _NoteAttachmentEmbedSyntax extends md.InlineSyntax {
  _NoteAttachmentEmbedSyntax()
    : super(
        r'!\[\[attachment:([0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12})(?:\|([^\[\]\r\n]+))?\]\]',
      );

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    var slashCount = 0;
    for (var i = match.start - 1; i >= 0 && parser.source[i] == r'\'; i--) {
      slashCount++;
    }
    if (slashCount.isOdd) {
      return false;
    }
    final attachmentId = (match[1] ?? '').toLowerCase();
    final settings = NoteAttachmentSettings.fromQueryString(match[2]);
    final element = md.Element.empty(
      NotesMarkdownQuillBridge.noteAttachmentEmbedType,
    );
    element.attributes['src'] = settings.toEmbedUri(attachmentId).toString();
    parser.addNode(element);
    return true;
  }
}

class _UnderlineTagSyntax extends md.InlineSyntax {
  _UnderlineTagSyntax() : super(r'<u>(.*?)</u>');

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    final inner = match[1] ?? '';
    parser.addNode(
      md.Element('u', md.InlineParser(inner, parser.document).parse()),
    );
    return true;
  }
}

class _HighlightEqualsSyntax extends md.InlineSyntax {
  _HighlightEqualsSyntax() : super(r'==([^\n=]+)==', startCharacter: 0x3D);

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    final inner = match[1] ?? '';
    parser.addNode(
      md.Element('mark', md.InlineParser(inner, parser.document).parse()),
    );
    return true;
  }
}

class _HighlightMarkTagSyntax extends md.InlineSyntax {
  _HighlightMarkTagSyntax()
    : super(r'<mark\s+data-color="([^"]+)">(.*?)</mark>');

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    final color = match[1] ?? '';
    final inner = match[2] ?? '';
    final el = md.Element(
      'mark',
      md.InlineParser(inner, parser.document).parse(),
    );
    el.attributes['data-color'] = color;
    parser.addNode(el);
    return true;
  }
}

class _StyledSpanTagSyntax extends md.InlineSyntax {
  _StyledSpanTagSyntax() : super(r'<span\s+style="([^"]+)">(.*?)</span>');

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    final styleText = match[1] ?? '';
    final inner = match[2] ?? '';
    final el = md.Element(
      'quill-span',
      md.InlineParser(inner, parser.document).parse(),
    );
    for (final declaration in styleText.split(';')) {
      final parts = declaration.split(':');
      if (parts.length != 2) continue;
      final prop = parts[0].trim().toLowerCase();
      final val = parts[1].trim();
      if (val.isEmpty) continue;
      switch (prop) {
        case 'color':
          el.attributes['data-color'] = val;
        case 'background-color':
          el.attributes['data-bg'] = val;
        case 'font-family':
          el.attributes['data-font'] = val;
        case 'font-size':
          el.attributes['data-size'] = val;
      }
    }
    parser.addNode(el);
    return true;
  }
}
