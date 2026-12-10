import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart' as quill;
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/rich_text.dart';
import 'package:varian/features/document/utils/quill_document_adapter.dart';

void main() {
  group('QuillDocumentAdapter', () {
    test('converts legacy rich text blocks into Quill Delta', () {
      final payload = DocumentPayload(
        title: 'Project brief',
        blocks: const [
          RichTextBlock(
            type: RichTextBlockType.heading,
            spans: [RichTextSpan(text: 'Overview', bold: true)],
          ),
          RichTextBlock(
            type: RichTextBlockType.bullet,
            spans: [RichTextSpan(text: 'First item', italic: true)],
          ),
        ],
      );

      final operations = QuillDocumentAdapter.toQuillDocument(
        payload,
      ).toDelta().toJson();

      expect(operations[0]['insert'], 'Overview');
      expect(operations[0]['attributes']['bold'], true);
      expect(operations[1]['attributes']['header'], 1);
      expect(operations[3]['attributes']['list'], 'bullet');
    });

    test('preserves Delta formatting and produces canvas preview blocks', () {
      final document = quill.Document.fromJson([
        {
          'insert': 'Architecture',
          'attributes': {'bold': true},
        },
        {
          'insert': '\n',
          'attributes': {'header': 2},
        },
        {
          'insert': 'Reference',
          'attributes': {
            'italic': true,
            'underline': true,
            'color': '#F97316',
            'link': 'https://example.com',
          },
        },
        {
          'insert': '\n',
          'attributes': {'blockquote': true},
        },
      ]);

      final payload = QuillDocumentAdapter.fromQuillDocument(
        title: 'Design notes',
        document: document,
      );

      expect(payload.title, 'Design notes');
      expect(payload.blocks[0].type, RichTextBlockType.heading);
      expect(payload.blocks[0].spans.first.bold, true);
      expect(payload.blocks[1].type, RichTextBlockType.quote);
      expect(payload.blocks[1].spans.first.italic, true);
      expect(payload.blocks[1].spans.first.underline, true);
      expect(payload.blocks[1].spans.first.linkUrl, 'https://example.com');
      expect(payload.blocks[1].spans.first.color, const Color(0xFFF97316));
      expect(jsonDecode(payload.deltaJson!), document.toDelta().toJson());
    });

    test('round trips the formatting exposed by the document toolbar', () {
      final document = quill.Document.fromJson([
        {
          'insert': 'Styled text',
          'attributes': {
            'bold': true,
            'small': true,
            'code': true,
            'script': 'super',
            'font': 'serif',
            'size': 14,
            'color': '#F97316',
            'background': '#FEF3C7',
          },
        },
        {
          'insert': '\n',
          'attributes': {
            'header': 3,
            'align': 'center',
            'indent': 2,
            'direction': 'rtl',
            'line-height': 1.5,
          },
        },
        {'insert': 'Checked item'},
        {
          'insert': '\n',
          'attributes': {'list': 'checked'},
        },
      ]);

      final payload = QuillDocumentAdapter.fromQuillDocument(
        title: 'Formatting',
        document: document,
      );
      final heading = payload.blocks.first;
      final span = heading.spans.single;

      expect(heading.type, RichTextBlockType.heading);
      expect(heading.headingLevel, 3);
      expect(heading.alignment, TextAlign.center);
      expect(heading.indent, 2);
      expect(heading.textDirection, TextDirection.rtl);
      expect(heading.lineHeight, 1.5);
      expect(span.bold, isTrue);
      expect(span.small, isTrue);
      expect(span.inlineCode, isTrue);
      expect(span.script, RichTextScript.superscript);
      expect(span.fontFamily, 'serif');
      expect(span.fontSize, 14);
      expect(span.color, const Color(0xFFF97316));
      expect(span.highlight, const Color(0xFFFEF3C7));
      expect(payload.blocks[1].checked, isTrue);

      final legacyPayload = DocumentPayload(
        title: payload.title,
        blocks: payload.blocks,
      );
      final restored = QuillDocumentAdapter.toQuillDocument(
        legacyPayload,
      ).toDelta().toJson();
      final restoredTextAttributes = Map<String, dynamic>.from(
        restored.firstWhere(
              (operation) => operation['insert'] == 'Styled text',
            )['attributes']
            as Map,
      );
      final restoredHeadingAttributes = Map<String, dynamic>.from(
        restored.firstWhere(
              (operation) =>
                  operation['insert'] == '\n' &&
                  (operation['attributes'] as Map?)?['header'] == 3,
            )['attributes']
            as Map,
      );
      final restoredListAttributes = Map<String, dynamic>.from(
        restored.firstWhere(
              (operation) =>
                  operation['insert'] == '\n' &&
                  (operation['attributes'] as Map?)?['list'] == 'checked',
            )['attributes']
            as Map,
      );

      expect(restoredTextAttributes['script'], 'super');
      expect(restoredTextAttributes['font'], 'serif');
      expect(restoredTextAttributes['size'], '14.0');
      expect(restoredTextAttributes['background'], '#FEF3C7');
      expect(restoredHeadingAttributes['align'], 'center');
      expect(restoredHeadingAttributes['indent'], 2);
      expect(restoredHeadingAttributes['direction'], 'rtl');
      expect(restoredHeadingAttributes['line-height'], 1.5);
      expect(restoredListAttributes['list'], 'checked');
    });

    test('keeps unsupported embeds visible in the preview projection', () {
      final document = quill.Document.fromJson([
        {
          'insert': {'image': 'https://example.com/preview.png'},
        },
        {'insert': '\n'},
      ]);

      final payload = QuillDocumentAdapter.fromQuillDocument(
        title: 'Embed',
        document: document,
      );

      expect(payload.blocks.single.plainText, '[Image]');
      expect(jsonDecode(payload.deltaJson!).first['insert'], {
        'image': 'https://example.com/preview.png',
      });
    });

    test('portable Delta omits Flutter-only line-height only', () {
      final document = quill.Document.fromJson([
        {
          'insert': 'Portable line',
          'attributes': {'bold': true},
        },
        {
          'insert': '\n',
          'attributes': {'align': 'center', 'line-height': 1.6},
        },
      ]);

      final portable =
          jsonDecode(QuillDocumentAdapter.toPortableDeltaJson(document))
              as List;
      final saved = QuillDocumentAdapter.fromQuillDocument(
        title: 'Portable',
        document: document,
      );

      expect(portable.first['attributes'], {'bold': true});
      expect(portable.last['attributes'], {'align': 'center'});
      expect(
        jsonDecode(saved.deltaJson!).last['attributes']['line-height'],
        1.6,
      );
    });

    test('DocumentPayload JSON remains backward compatible', () {
      final legacy = DocumentPayload.fromJson({
        'title': 'Legacy',
        'blocks': [
          {
            'type': 'paragraph',
            'spans': [
              {'text': 'Old document'},
            ],
          },
        ],
      });

      expect(legacy.deltaJson, isNull);
      expect(legacy.blocks.single.plainText, 'Old document');
      expect(legacy.paperPresetId, 'a4');
      expect(legacy.isLandscape, false);
      expect(legacy.themeId, 'default_light');
      expect(legacy.hasShadow, true);
      expect(
        QuillDocumentAdapter.toQuillDocument(legacy).toPlainText(),
        'Old document\n',
      );
    });
  });
}
