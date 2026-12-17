import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart' as quill;
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/features/notes/domain/notes_markdown_quill_bridge.dart';
import 'package:varian/features/notes/presentation/widgets/obsidian_docs_editor.dart';

import '../../test_app.dart';

void main() {
  group('NotesMarkdownQuillBridge', () {
    test(
      'preserves frontmatter, wikilinks, tags, headings, checklists, and styles',
      () {
        const source = '''---
owner: varian
tags: [docs]
---
# Roadmap Heading

Write **bold**, *italic*, <u>underlined</u>, and ==highlighted== text with [[Project Alpha]] and #priority.

- [ ] First task
- [x] Done task

<!-- align:center --> Centered paragraph''';

        final parsed = NotesMarkdownQuillBridge.fromFullMarkdown(source);
        expect(parsed.metadata.frontmatterRaw, contains('owner: varian'));

        final plain = parsed.document.toPlainText();
        expect(plain, contains('Roadmap Heading'));
        expect(
          plain,
          contains('bold, italic, underlined, and highlighted text'),
        );
        expect(plain, contains('[[Project Alpha]]'));
        expect(plain, contains('#priority'));
        expect(plain, contains('First task'));
        expect(plain, contains('Centered paragraph'));

        final roundtrip = NotesMarkdownQuillBridge.toFullMarkdown(
          metadata: parsed.metadata,
          document: parsed.document,
        );
        expect(roundtrip, startsWith('---\nowner: varian\ntags: [docs]\n---'));
        expect(roundtrip, contains('# Roadmap Heading'));
        expect(roundtrip, contains('**bold**'));
        expect(roundtrip, contains('*italic*'));
        expect(roundtrip, contains('<u>underlined</u>'));
        expect(roundtrip, contains('==highlighted=='));
        expect(roundtrip, contains('[[Project Alpha]]'));
        expect(roundtrip, contains('#priority'));
        expect(roundtrip, contains('- [ ] First task'));
        expect(roundtrip, contains('- [x] Done task'));
        expect(roundtrip, contains('<!-- align:center -->'));
      },
    );

    test('empty markdown yields empty body on roundtrip', () {
      final parsed = NotesMarkdownQuillBridge.fromFullMarkdown('');
      final roundtrip = NotesMarkdownQuillBridge.toFullMarkdown(
        metadata: parsed.metadata,
        document: parsed.document,
      );
      expect(roundtrip, isEmpty);
    });
  });

  group('ObsidianDocsEditor selection toolbar', () {
    testWidgets(
      'shows rich floating toolbar when text is highlighted and applies styles',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(1280, 800);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final markdownController = TextEditingController(
          text: 'Select this sample sentence inside docs mode.',
        );
        final focusNode = FocusNode();
        final scrollController = ScrollController();
        addTearDown(() {
          markdownController.dispose();
          focusNode.dispose();
          scrollController.dispose();
        });

        await tester.pumpWidget(
          testApp(
            SizedBox.expand(
              child: ObsidianDocsEditor(
                markdownController: markdownController,
                focusNode: focusNode,
                scrollController: scrollController,
                onTapLink: (_) async {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Toolbar stays hidden when nothing is highlighted.
        expect(
          find.byKey(const ValueKey('notes-selection-floating-toolbar')),
          findsNothing,
        );

        // Highlight "this sample" after focusing the editor.
        focusNode.requestFocus();
        await tester.pumpAndSettle();

        final editorState = tester.state<ObsidianDocsEditorState>(
          find.byType(ObsidianDocsEditor),
        );
        editorState.controller.updateSelection(
          const TextSelection(baseOffset: 7, extentOffset: 18),
          quill.ChangeSource.local,
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('notes-selection-floating-toolbar')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('selection-bold-action')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('selection-underline-action')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('selection-emoji-btn')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('selection-text-style-btn')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('selection-font-btn')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('selection-size-btn')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('selection-text-color-btn')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('selection-highlight-color-btn')),
          findsOneWidget,
        );

        // Apply Bold via the floating selection toolbar.
        await tester.tap(find.byKey(const ValueKey('selection-bold-action')));
        await tester.pumpAndSettle();
        expect(markdownController.text, contains('**this sample**'));

        // Apply Underline via the floating selection toolbar.
        await tester.tap(
          find.byKey(const ValueKey('selection-underline-action')),
        );
        await tester.pumpAndSettle();
        expect(markdownController.text, contains('<u>'));

        // Insert emoji from the floating popover drawer.
        await tester.tap(find.byKey(const ValueKey('selection-emoji-btn')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('✨'));
        await tester.pumpAndSettle();
        expect(markdownController.text, contains('✨'));

        // Re-select a range and apply Heading 1 via the inline Text style selector.
        editorState.controller.updateSelection(
          const TextSelection(baseOffset: 0, extentOffset: 6),
          quill.ChangeSource.local,
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('selection-text-style-btn')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Heading 1'));
        await tester.pumpAndSettle();
        expect(markdownController.text, startsWith('# '));
        expect(tester.takeException(), isNull);
      },
    );
  });
}
