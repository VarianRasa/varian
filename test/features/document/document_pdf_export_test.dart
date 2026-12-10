import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/rich_text.dart';
import 'package:varian/features/export/export_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('exports supported Quill formatting to a valid PDF', () async {
    final payload = DocumentPayload(
      title: 'Formatting export',
      blocks: const [
        RichTextBlock(
          type: RichTextBlockType.heading,
          headingLevel: 3,
          alignment: TextAlign.center,
          indent: 1,
          textDirection: TextDirection.rtl,
          lineHeight: 1.5,
          spans: [RichTextSpan(text: 'Heading')],
        ),
        RichTextBlock(
          spans: [
            RichTextSpan(
              text: 'Formatted text',
              bold: true,
              inlineCode: true,
              script: RichTextScript.superscript,
              fontFamily: 'serif',
              fontSize: 14,
              color: Color(0xFFB91C1C),
              highlight: Color(0xFFFEF3C7),
            ),
          ],
        ),
        RichTextBlock(
          type: RichTextBlockType.bullet,
          checked: true,
          spans: [RichTextSpan(text: 'Completed item')],
        ),
      ],
    );

    final bytes = await ExportService.exportDocumentPdf(payload);

    expect(bytes.length, greaterThan(500));
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
  });
}
