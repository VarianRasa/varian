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

    test('collapsed caret inserts markers with caret between', () {
      final result = toggleInlineFormat(
        'ab',
        (start: 1, end: 1),
        prefix: '**',
        suffix: '**',
      );
      expect(result.text, 'a****b');
      expect(result.selection, (start: 3, end: 3));
    });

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
}
