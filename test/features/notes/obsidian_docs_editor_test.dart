import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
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

    test('round-trips note attachment embeds and custom settings', () {
      const id1 = '123e4567-e89b-12d3-a456-426614174000';
      const id2 = '223e4567-e89b-12d3-a456-426614174001';
      const source =
          'Above\n\n![[attachment:$id1]]\n\n'
          '![[attachment:$id2|display=card&size=full&align=center&caption=Spec%20sheet]]';

      final parsed = NotesMarkdownQuillBridge.fromFullMarkdown(source);
      expect(parsed.document.toPlainText(), isNot(contains('attachment:$id1')));

      final roundtrip = NotesMarkdownQuillBridge.toFullMarkdown(
        metadata: parsed.metadata,
        document: parsed.document,
      );
      expect(roundtrip, contains('![[attachment:$id1]]'));
      expect(
        roundtrip,
        contains(
          '![[attachment:$id2|display=card&size=full&align=center&caption=Spec+sheet]]',
        ),
      );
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

    testWidgets(
      'shows floating toolbar after mouse drag across 1 character or multiple characters',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(1280, 800);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final markdownController = TextEditingController(
          text: 'asdfasdfasdfasdf',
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

        final editorState = tester.state<ObsidianDocsEditorState>(
          find.byType(ObsidianDocsEditor),
        );
        final quillFinder = find.byKey(
          const ValueKey('note-docs-quill-editor'),
        );
        final editorTopLeft = tester.getTopLeft(quillFinder);

        // Drag across just one character from unfocused state: padding is 32px left, 16px top.
        final singleCharStart = editorTopLeft + const Offset(34, 24);
        final gesture1 = await tester.startGesture(
          singleCharStart,
          kind: PointerDeviceKind.mouse,
        );
        await gesture1.moveBy(const Offset(10, 0));
        await tester.pump(const Duration(milliseconds: 60));
        await gesture1.up();
        await tester.pumpAndSettle();

        final singleSel = editorState.controller.selection;
        expect(
          singleSel.isCollapsed,
          isFalse,
          reason:
              'Mouse drag across one character should produce non-collapsed selection (got $singleSel)',
        );
        expect(
          find.byKey(const ValueKey('notes-selection-floating-toolbar')),
          findsOneWidget,
          reason:
              'Floating toolbar should appear after dragging across 1 character',
        );

        // Apply Bold to the 1-character selection.
        await tester.tap(find.byKey(const ValueKey('selection-bold-action')));
        await tester.pumpAndSettle();
        expect(markdownController.text, contains('**'));

        // Clear selection by tapping below the floating toolbar, then drag a 5px single-char slice while focused.
        await tester.tapAt(editorTopLeft + const Offset(200, 280));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('notes-selection-floating-toolbar')),
          findsNothing,
        );

        final tinyFocusedDrag = await tester.startGesture(
          editorTopLeft + const Offset(62, 24),
          kind: PointerDeviceKind.mouse,
        );
        await tinyFocusedDrag.moveBy(const Offset(12, 0));
        await tester.pump(const Duration(milliseconds: 60));
        await tinyFocusedDrag.up();
        await tester.pumpAndSettle();
        final tinySel = editorState.controller.selection;
        expect(tinySel.isCollapsed, isFalse);
        expect(tinySel.end - tinySel.start, 1);
        expect(
          find.byKey(const ValueKey('notes-selection-floating-toolbar')),
          findsOneWidget,
        );

        // Clear selection again, then drag several characters and release outside editor bounds.
        await tester.tapAt(editorTopLeft + const Offset(200, 280));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('notes-selection-floating-toolbar')),
          findsNothing,
        );

        final multiGesture = await tester.startGesture(
          editorTopLeft + const Offset(48, 24),
          kind: PointerDeviceKind.mouse,
        );
        await multiGesture.moveBy(const Offset(55, 0));
        await tester.pump(const Duration(milliseconds: 60));
        // Move pointer above top edge (outside editor Listener) before releasing.
        await multiGesture.moveTo(const Offset(120, -20));
        await multiGesture.up();
        await tester.pumpAndSettle();

        expect(editorState.controller.selection.isCollapsed, isFalse);
        expect(
          find.byKey(const ValueKey('notes-selection-floating-toolbar')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'renders attachmentBuilder widget instead of raw attachment embed ID in docs mode',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(1280, 800);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        const id = '1c1aca15-de6b-45ae-bfeb-5ad1bb9a1111';
        final markdownController = TextEditingController(
          text: 'Hello docs\n![[attachment:$id|size=compact&align=center]]',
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
                attachmentBuilder: (uri) => Container(
                  key: ValueKey('docs-preview-${uri.host}'),
                  padding: const EdgeInsets.all(8),
                  child: Text('Preview for ${uri.queryParameters['size']}'),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('docs-preview-$id')), findsOneWidget);
        expect(find.text('Preview for compact'), findsOneWidget);
        expect(find.textContaining('![[attachment:'), findsNothing);
      },
    );

    testWidgets(
      'schedules frame on mouse drag release so toolbar opens immediately without keypress',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(1280, 800);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final markdownController = TextEditingController(text: 'Notes');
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

        final editorTopLeft = tester.getTopLeft(
          find.byKey(const ValueKey('note-docs-quill-editor')),
        );
        final gesture = await tester.startGesture(
          editorTopLeft + const Offset(77, 24),
          kind: PointerDeviceKind.mouse,
        );
        await gesture.moveBy(const Offset(30, 0));
        // Advance past the 50ms drag throttle so selection already settled while mouse stays down.
        await tester.pump(const Duration(milliseconds: 120));
        expect(
          find.byKey(const ValueKey('notes-selection-floating-toolbar')),
          findsNothing,
        );

        await gesture.up();
        expect(
          SchedulerBinding.instance.hasScheduledFrame,
          isTrue,
          reason:
              'Releasing pointer after drag must schedule a visual frame immediately',
        );

        // Drain only scheduled frames (simulates natural browser vsync without any keypress).
        await tester.pump();
        if (SchedulerBinding.instance.hasScheduledFrame) {
          await tester.pump();
        }

        expect(
          find.byKey(const ValueKey('notes-selection-floating-toolbar')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'preserves varian-canvas:// and varian-note:// schemes without prepending https:// in Docs mode',
      (tester) async {
        final markdownController = TextEditingController(
          text:
              '[Open Canvas: My Board](varian-canvas://proj-123)\n\n[Internal](varian-note://note-9)',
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

        final quillEditor = tester.widget<quill.QuillEditor>(
          find.byKey(const ValueKey('note-docs-quill-editor')),
        );
        expect(
          quillEditor.config.customLinkPrefixes,
          containsAll(['varian-canvas://', 'varian-note://']),
        );
        final transform = quillEditor.config.transformLink;
        expect(transform, isNotNull);
        expect(
          transform!('varian-canvas://proj-123'),
          'varian-canvas://proj-123',
        );
        expect(transform('varian-note://note-9'), 'varian-note://note-9');
        expect(transform('example.com'), 'https://example.com');
      },
    );
  });
}
