import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/features/notes/domain/note_text_editing.dart';

void main() {
  group('toggleInlineFormat', () {
    test('wraps selection and selects inner text', () {
      final result = toggleInlineFormat(
        'hello world',
        (start: 0, end: 5),
        prefix: '**',
        suffix: '**',
      );
      expect(result.text, '**hello** world');
      expect(result.selection, (start: 2, end: 7));
    });

    test('unwraps already-wrapped selection', () {
      final result = toggleInlineFormat(
        '**hello** world',
        (start: 2, end: 7),
        prefix: '**',
        suffix: '**',
      );
      expect(result.text, 'hello world');
      expect(result.selection, (start: 0, end: 5));
    });

    test(
      'collapsed caret inside or touching word wraps and unwraps cleanly',
      () {
        final wrappedMid = toggleInlineFormat(
          'ab',
          (start: 1, end: 1),
          prefix: '**',
          suffix: '**',
        );
        expect(wrappedMid.text, '**ab**');
        expect(wrappedMid.selection, (start: 3, end: 3));

        final unwrappedMid = toggleInlineFormat(
          wrappedMid.text,
          wrappedMid.selection,
          prefix: '**',
          suffix: '**',
        );
        expect(unwrappedMid.text, 'ab');
        expect(unwrappedMid.selection, (start: 1, end: 1));

        final wrappedEnd = toggleInlineFormat(
          '## Notes',
          (start: 8, end: 8),
          prefix: '**',
          suffix: '**',
        );
        expect(wrappedEnd.text, '## **Notes**');
        expect(wrappedEnd.selection, (start: 10, end: 10));

        final unwrappedEnd = toggleInlineFormat(
          wrappedEnd.text,
          wrappedEnd.selection,
          prefix: '**',
          suffix: '**',
        );
        expect(unwrappedEnd.text, '## Notes');
        expect(unwrappedEnd.selection, (start: 8, end: 8));
      },
    );

    test(
      'collapsed caret on empty space inserts markers and second click unwraps',
      () {
        final inserted = toggleInlineFormat(
          'a  b',
          (start: 2, end: 2),
          prefix: '**',
          suffix: '**',
        );
        expect(inserted.text, 'a **** b');
        expect(inserted.selection, (start: 4, end: 4));

        final unwrapped = toggleInlineFormat(
          inserted.text,
          inserted.selection,
          prefix: '**',
          suffix: '**',
        );
        expect(unwrapped.text, 'a  b');
        expect(unwrapped.selection, (start: 2, end: 2));
      },
    );

    test(
      'italic inside bold word adds third asterisk without stripping bold',
      () {
        final boldItalic = toggleInlineFormat(
          '**Notes**',
          (start: 4, end: 4),
          prefix: '*',
          suffix: '*',
        );
        expect(boldItalic.text, '***Notes***');
        expect(boldItalic.selection, (start: 5, end: 5));

        final backToBold = toggleInlineFormat(
          boldItalic.text,
          boldItalic.selection,
          prefix: '*',
          suffix: '*',
        );
        expect(backToBold.text, '**Notes**');
        expect(backToBold.selection, (start: 4, end: 4));
      },
    );

    test('one-sided markers wrap instead of corrupting', () {
      final result = toggleInlineFormat(
        '**hello world',
        (start: 2, end: 7),
        prefix: '**',
        suffix: '**',
      );
      expect(result.text, '****hello** world');
    });

    test('inline code toggle', () {
      final wrapped = toggleInlineFormat(
        'run it',
        (start: 0, end: 3),
        prefix: '`',
        suffix: '`',
      );
      expect(wrapped.text, '`run` it');
      final unwrapped = toggleInlineFormat(
        wrapped.text,
        wrapped.selection,
        prefix: '`',
        suffix: '`',
      );
      expect(unwrapped.text, 'run it');
    });
  });

  group('toggleCodeBlock', () {
    test('fences selection and unwraps', () {
      final fenced = toggleCodeBlock('code', (start: 0, end: 4));
      expect(fenced.text, '```\ncode\n```');
      // Toggle-off selection must cover the whole fenced block.
      final unwrapped = toggleCodeBlock(fenced.text, (
        start: 0,
        end: fenced.text.length,
      ));
      expect(unwrapped.text, 'code');
    });
  });

  group('find/replace', () {
    test('finds literal case-insensitive matches', () {
      expect(findTextMatches('Foo foo FOO', 'foo').length, 3);
      expect(findTextMatches('Foo foo', 'foo', caseSensitive: true), [
        (start: 4, end: 7),
      ]);
    });

    test('whole-word matching treats Unicode letters as word characters', () {
      expect(findTextMatches('chat猫 chat', 'chat', wholeWord: true), [
        (start: 6, end: 10),
      ]);
    });

    test('matches Unicode case expansions using original UTF-16 offsets', () {
      const text = 'İ and i';
      final matches = findTextMatches(text, 'i');

      expect(matches, [(start: 0, end: 1), (start: 6, end: 7)]);
    });

    test('whole word respects boundaries', () {
      final matches = findTextMatches(
        'cat scatter cat',
        'cat',
        wholeWord: true,
      );
      expect(matches.length, 2);
    });

    test('empty query finds nothing', () {
      expect(findTextMatches('abc', ''), isEmpty);
    });

    test('replace one selects next match', () {
      const text = 'one two one';
      final matches = findTextMatches(text, 'one');
      final result = replaceTextMatch(text, matches, 0, '1');
      expect(result.text, '1 two one');
      expect(result.selection, (start: 6, end: 9));
    });

    test('replace all', () {
      const text = 'a-a-a';
      final result = replaceAllTextMatches(
        text,
        findTextMatches(text, 'a'),
        'b',
      );
      expect(result.text, 'b-b-b');
    });

    test('replace all uses leftmost non-overlapping matches', () {
      const text = 'aaa';
      final matches = findTextMatches(text, 'aa');

      expect(matches, [(start: 0, end: 2), (start: 1, end: 3)]);
      expect(replaceAllTextMatches(text, matches, 'x').text, 'xa');
    });
  });

  group('slash commands', () {
    test('detects slash at line start', () {
      expect(detectSlashQuery('/hea', 4)?.query, 'hea');
      expect(detectSlashQuery('text\n/task', 10)?.query, 'task');
      expect(detectSlashQuery('- /bul', 6)?.query, 'bul');
    });

    test('does not trigger mid-word or inside URLs', () {
      expect(detectSlashQuery('and/or', 6), isNull);
      expect(detectSlashQuery('see https://example.com', 24), isNull);
    });

    test('apply heading replaces query range', () {
      final result = applySlashCommand('/h1', (
        start: 0,
        end: 3,
        query: 'h1',
      ), NoteSlashCommand.heading1);
      expect(result.text, '# ');
      expect(result.selection, (start: 2, end: 2));
    });

    test('apply task list', () {
      final result = applySlashCommand('/task', (
        start: 0,
        end: 5,
        query: 'task',
      ), NoteSlashCommand.taskList);
      expect(result.text, '- [ ] ');
    });

    test('apply internal link with title', () {
      final result = applySlashCommand(
        '/link',
        (start: 0, end: 5, query: 'link'),
        NoteSlashCommand.internalLink,
        linkTitle: 'My Note',
      );
      expect(result.text, '[[My Note]]');
    });
  });

  group('heading/block at offset', () {
    const markdown =
        '# Top\n\nintro paragraph\n\n## Second Heading\n\nbody text here';

    test('headingAtOffset finds nearest preceding heading', () {
      final at = headingAtOffset(markdown, markdown.indexOf('body text'));
      expect(at?.title, 'Second Heading');
      expect(at?.slug, 'second-heading');
    });

    test('headingAtOffset uses body-relative lines after frontmatter', () {
      const document =
          '---\ntitle: Example\ncategory: Notes\nstatus: active\n---\n'
          '# First\nfirst paragraph\n## Second\nsecond paragraph';

      final beforeHeading = headingAtOffset(
        document,
        document.indexOf('Example'),
      );
      final inFirstSection = headingAtOffset(
        document,
        document.indexOf('first paragraph'),
      );

      expect(beforeHeading, isNull);
      expect(inFirstSection?.title, 'First');
      expect(inFirstSection?.slug, 'first');
    });

    test('blockAtOffset returns paragraph range', () {
      final block = blockAtOffset(markdown, markdown.indexOf('intro'))!;
      expect(markdown.substring(block.start, block.end), 'intro paragraph');
    });

    test('ensureBlockIdAtOffset appends id once', () {
      final ensured = ensureBlockIdAtOffset(
        markdown,
        markdown.indexOf('intro'),
        'abc123',
        selection: (start: 0, end: 0),
      );
      expect(ensured?.blockId, 'abc123');
      expect(ensured?.text, contains('intro paragraph ^abc123'));
      final again = ensureBlockIdAtOffset(
        ensured!.text,
        markdown.indexOf('intro'),
        'other',
        selection: (start: 0, end: 0),
      );
      expect(again?.text, ensured.text);
      expect(again?.blockId, 'abc123');
    });

    test('does not create a block anchor in unclosed frontmatter', () {
      const document = '---\ntitle: Draft\n';

      expect(
        ensureBlockIdAtOffset(
          document,
          document.indexOf('Draft'),
          'draft-id',
          selection: (start: 0, end: 0),
        ),
        isNull,
      );
    });

    test('treats four-space fence delimiters as code contents', () {
      const document = '```md\n    ```\nstill code\n```';

      expect(
        ensureBlockIdAtOffset(
          document,
          document.indexOf('still code'),
          'code-id',
          selection: (start: 0, end: 0),
        ),
        isNull,
      );
    });

    test('repairs duplicate existing block IDs before returning an anchor', () {
      const document = 'First ^dup\n\nSecond ^dup';

      final ensured = ensureBlockIdAtOffset(
        document,
        document.indexOf('Second'),
        'generated',
        selection: (start: 0, end: 0),
      );

      expect(ensured?.blockId, 'dup-1');
      expect(ensured?.text, 'First ^dup\n\nSecond ^dup-1');
    });

    test('does not create block anchors in frontmatter or fenced code', () {
      const document =
          '---\ntitle: Example\nstatus: active\n---\n'
          'Visible paragraph\n\n'
          '```dart\nfinal value = 1;\n```\n\n'
          'Another paragraph';

      final inFrontmatter = ensureBlockIdAtOffset(
        document,
        document.indexOf('Example'),
        'frontmatter-id',
        selection: (start: 0, end: 0),
      );
      final inCode = ensureBlockIdAtOffset(
        document,
        document.indexOf('final value'),
        'code-id',
        selection: (start: 0, end: 0),
      );
      final afterCodeFence = ensureBlockIdAtOffset(
        document,
        document.indexOf('```dart'),
        'fence-id',
        selection: (start: 0, end: 0),
      );

      expect(inFrontmatter, isNull);
      expect(inCode, isNull);
      expect(afterCodeFence, isNull);
    });

    test('does not create block anchors on headings', () {
      const document = '# Heading\nParagraph';
      expect(
        ensureBlockIdAtOffset(
          document,
          document.indexOf('Heading'),
          'heading-id',
          selection: (start: 0, end: 0),
        ),
        isNull,
      );
    });

    test('does not combine paragraphs across fenced-code boundaries', () {
      const document = 'Paragraph before\n```dart\nprint(1);\n```';
      final block = blockAtOffset(document, document.indexOf('Paragraph'))!;

      expect(document.substring(block.start, block.end), 'Paragraph before');
    });

    test('does not create a block ID already used in inline code', () {
      const document = 'First block `^shared-id`\n\nSecond block';
      final ensured = ensureBlockIdAtOffset(
        document,
        document.indexOf('Second block'),
        'shared-id',
        selection: (start: 0, end: 0),
      );
      expect(ensured?.blockId, 'shared-id-1');
    });

    test('generated block IDs remain unique within the note', () {
      const document = 'First block ^shared-id\n\nSecond block';

      final ensured = ensureBlockIdAtOffset(
        document,
        document.indexOf('Second block'),
        'shared-id',
        selection: (start: 0, end: 0),
      );

      expect(ensured?.blockId, 'shared-id-1');
      expect(
        ensured?.text,
        'First block ^shared-id\n\nSecond block ^shared-id-1',
      );
    });
  });

  group('toggleLinePrefix', () {
    test('prepends prefix at column 0 even when caret is mid-line', () {
      final added = toggleLinePrefix(
        const TextEditingValue(
          text: 'Notes here',
          selection: TextSelection.collapsed(offset: 5),
        ),
        '## ',
        stripPrefixes: const ['# ', '## ', '### '],
      );
      expect(added.text, '## Notes here');
      expect(added.selection, const TextSelection.collapsed(offset: 8));

      final removed = toggleLinePrefix(
        added,
        '## ',
        stripPrefixes: const ['# ', '## ', '### '],
      );
      expect(removed.text, 'Notes here');
      expect(removed.selection, const TextSelection.collapsed(offset: 5));
    });

    test('switches conflicting prefix and toggles multi-line selection', () {
      final switched = toggleLinePrefix(
        const TextEditingValue(
          text: '# Alpha\nBeta',
          selection: TextSelection(baseOffset: 2, extentOffset: 10),
        ),
        '- [ ] ',
        stripPrefixes: const ['# ', '## ', '### ', '- ', '- [ ] '],
      );
      expect(switched.text, '- [ ] Alpha\n- [ ] Beta');
      expect(
        switched.selection,
        const TextSelection(baseOffset: 6, extentOffset: 20),
      );

      final toggledOff = toggleLinePrefix(
        switched,
        '- [ ] ',
        stripPrefixes: const ['# ', '## ', '### ', '- ', '- [ ] '],
      );
      expect(toggledOff.text, 'Alpha\nBeta');
      expect(
        toggledOff.selection,
        const TextSelection(baseOffset: 0, extentOffset: 8),
      );
    });
  });

  group('cycleHeadingLevel', () {
    test('cycles none -> # -> ## -> ### -> none with mid-line caret', () {
      var value = const TextEditingValue(
        text: 'Section title',
        selection: TextSelection.collapsed(offset: 7),
      );
      value = cycleHeadingLevel(value);
      expect(value.text, '# Section title');
      expect(value.selection, const TextSelection.collapsed(offset: 9));

      value = cycleHeadingLevel(value);
      expect(value.text, '## Section title');
      expect(value.selection, const TextSelection.collapsed(offset: 10));

      value = cycleHeadingLevel(value);
      expect(value.text, '### Section title');
      expect(value.selection, const TextSelection.collapsed(offset: 11));

      value = cycleHeadingLevel(value);
      expect(value.text, 'Section title');
      expect(value.selection, const TextSelection.collapsed(offset: 7));
    });

    test('cycles multi-line selection and respects trailing newline', () {
      final value = cycleHeadingLevel(
        const TextEditingValue(
          text: 'Line one\nLine two',
          selection: TextSelection(baseOffset: 0, extentOffset: 9),
        ),
      );
      expect(value.text, '# Line one\nLine two');
    });
  });

  group('continueMarkdownListOnEnter', () {
    test('continues bullet, star, and task items', () {
      final bullet = continueMarkdownListOnEnter(
        const TextEditingValue(
          text: '- first item',
          selection: TextSelection.collapsed(offset: 12),
        ),
      );
      expect(bullet?.text, '- first item\n- ');
      expect(bullet?.selection, const TextSelection.collapsed(offset: 15));

      final star = continueMarkdownListOnEnter(
        const TextEditingValue(
          text: '  * nested',
          selection: TextSelection.collapsed(offset: 10),
        ),
      );
      expect(star?.text, '  * nested\n  * ');
      expect(star?.selection, const TextSelection.collapsed(offset: 15));

      final task = continueMarkdownListOnEnter(
        const TextEditingValue(
          text: '- [x] done task',
          selection: TextSelection.collapsed(offset: 15),
        ),
      );
      expect(task?.text, '- [x] done task\n- [ ] ');
      expect(task?.selection, const TextSelection.collapsed(offset: 22));
    });

    test('increments numbered list items', () {
      final numbered = continueMarkdownListOnEnter(
        const TextEditingValue(
          text: '1. first',
          selection: TextSelection.collapsed(offset: 8),
        ),
      );
      expect(numbered?.text, '1. first\n2. ');
      expect(numbered?.selection, const TextSelection.collapsed(offset: 12));
    });

    test('clears empty list prefix instead of continuing', () {
      final clearedBullet = continueMarkdownListOnEnter(
        const TextEditingValue(
          text: '- first\n- ',
          selection: TextSelection.collapsed(offset: 10),
        ),
      );
      expect(clearedBullet?.text, '- first\n');
      expect(
        clearedBullet?.selection,
        const TextSelection.collapsed(offset: 8),
      );

      final clearedTask = continueMarkdownListOnEnter(
        const TextEditingValue(
          text: '- [ ] ',
          selection: TextSelection.collapsed(offset: 6),
        ),
      );
      expect(clearedTask?.text, '');
      expect(clearedTask?.selection, const TextSelection.collapsed(offset: 0));
    });

    test('returns null on plain lines and inside fenced code', () {
      expect(
        continueMarkdownListOnEnter(
          const TextEditingValue(
            text: 'Plain paragraph',
            selection: TextSelection.collapsed(offset: 15),
          ),
        ),
        isNull,
      );
      expect(
        continueMarkdownListOnEnter(
          const TextEditingValue(
            text: '```md\n- item',
            selection: TextSelection.collapsed(offset: 12),
          ),
        ),
        isNull,
      );
    });
  });

  group('indentMarkdownLines, table, tags & wikilinks', () {
    test('indents and outdents selected lines cleanly', () {
      const initial = TextEditingValue(
        text: '- item one\n- item two',
        selection: TextSelection(baseOffset: 2, extentOffset: 15),
      );
      final indented = indentMarkdownLines(initial, outdent: false);
      expect(indented.text, '  - item one\n  - item two');
      final outdented = indentMarkdownLines(indented, outdent: true);
      expect(outdented.text, '- item one\n- item two');
    });

    test('applySlashCommand strips numbered list prefixes when converting', () {
      final result = applySlashCommand('1. /task', (
        start: 3,
        end: 8,
        query: 'task',
      ), NoteSlashCommand.taskList);
      expect(result.text, '- [ ] ');
    });

    test('buildMarkdownTableSkeleton formats GFM tables cleanly', () {
      expect(
        buildMarkdownTableSkeleton(rows: 3, cols: 2),
        '| Column 1 | Column 2 |\n| --- | --- |\n|   |   |\n|   |   |',
      );
    });

    test('detectTagQuery triggers on whitespace/line-start # outside code', () {
      expect(detectTagQuery('#des', 4)?.query, 'des');
      expect(detectTagQuery('text #pro', 9)?.query, 'pro');
      expect(detectTagQuery('## heading', 2), isNull);
      expect(detectTagQuery('foo#bar', 7), isNull);
      expect(detectTagQuery('`#code`', 6), isNull);
    });

    test('WikiSuggestionQuery parses heading, block, and alias syntax', () {
      final parsed = WikiSuggestionQuery.parse('Systems#Overview|Sys');
      expect(parsed.noteQuery, 'Systems');
      expect(parsed.anchorQuery, 'Overview');
      expect(parsed.aliasText, 'Sys');
      expect(parsed.hasAnchorSeparator, isTrue);
      expect(parsed.isBlockAnchor, isFalse);

      final blockParsed = WikiSuggestionQuery.parse('#^b1');
      expect(blockParsed.noteQuery, '');
      expect(blockParsed.anchorQuery, 'b1');
      expect(blockParsed.isBlockAnchor, isTrue);
    });
  });
}
