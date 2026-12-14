import 'package:flutter_test/flutter_test.dart';
import 'package:varian/features/notes/domain/workspace_note.dart';
import 'package:varian/features/notes/domain/workspace_note_links.dart';
import 'package:varian/features/notes/domain/workspace_notes_index.dart';

void main() {
  final now = DateTime.utc(2026);

  WorkspaceNote note(
    String id,
    String title, {
    String ownerId = 'owner',
    String? projectId,
    String markdown = '',
    DateTime? deletedAt,
  }) => WorkspaceNote(
    id: id,
    ownerUserId: ownerId,
    projectId: projectId,
    title: title,
    markdownContent: markdown,
    createdAt: now,
    updatedAt: now,
    deletedAt: deletedAt,
  );

  test('searches active notes across title, Markdown, YAML and tags', () {
    final indexed = note(
      'a',
      'Planning',
      markdown: '---\nsummary: searchable-value\ntags: [project]\n---\n#weekly',
    );
    final deleted = note(
      'gone',
      'Planning archive',
      markdown: 'needle #archive',
      deletedAt: now,
    );
    final index = WorkspaceNotesIndex([indexed, deleted]);

    expect(index.search('PLAN'), [indexed]);
    expect(index.search('searchable-value'), [indexed]);
    expect(index.search('weekly'), [indexed]);
    expect(index.search('project'), [indexed]);
    expect(index.search('  '), [indexed]);
    expect(index.tags, ['project', 'weekly']);
  });

  test('backlinks resolve stable IDs and unique titles only once per source', () {
    const targetId = '123e4567-e89b-12d3-a456-426614174000';
    final target = note(targetId, 'Target');
    final marked = note(
      'marked',
      'Marked',
      markdown:
          '[[Old label]]<!--varian-note-id:123e4567-e89b-12d3-a456-426614174000--> [[Target]]',
    );
    final legacy = note('legacy', 'Legacy', markdown: '[[tArGeT|T]]');
    final stale = note(
      'stale',
      'Stale',
      markdown:
          '[[Target]]<!--varian-note-id:123e4567-e89b-12d3-a456-426614174999-->',
    );
    final trashed = note(
      'trash',
      'Trash',
      markdown: '[[Target]]',
      deletedAt: now,
    );
    final index = WorkspaceNotesIndex([target, marked, legacy, stale, trashed]);

    expect(index.backlinksFor(targetId), [marked, legacy]);
  });

  test('resolves note aliases and indexes linked mentions', () {
    final target = note(
      'target',
      'Current title',
      markdown: '---\naliases: [Old title]\n---\nTarget body',
    );
    final linked = note('linked', 'Linked', markdown: '[[Old title]]');
    final mentioned = note(
      'mentioned',
      'Mentioned',
      markdown: 'The Old title appears here.',
    );
    final codeOnly = note(
      'code',
      'Code',
      markdown:
          '---\nsummary: Old title\n---\n`Old title`\n[link](https://example.test/Old%20title)',
    );
    final index = WorkspaceNotesIndex([target, linked, mentioned, codeOnly]);

    expect(index.backlinksFor('target'), [linked, mentioned]);
    expect(
      renderWorkspaceMarkdown(linked.markdownContent, [target], source: linked),
      contains('varian-note://target'),
    );
  });

  test('ambiguous aliases do not produce guessed backlinks or mentions', () {
    final first = note(
      'first',
      'First',
      markdown: '---\naliases: [Shared name]\n---\n',
    );
    final second = note(
      'second',
      'Second',
      markdown: '---\naliases: [Shared name]\n---\n',
    );
    final source = note('source', 'Source', markdown: 'Shared name appears.');
    final index = WorkspaceNotesIndex([first, second, source]);

    expect(index.backlinksFor('first'), isEmpty);
    expect(index.backlinksFor('second'), isEmpty);
  });

  test(
    'does not create linked mentions from frontmatter, code or destinations',
    () {
      final target = note(
        'target',
        'Target',
        markdown: '---\naliases: [Old title]\n---\nBody',
      );
      final source = note(
        'source',
        'Source',
        markdown:
            '---\nsummary: Old title\n---\n`Old title`\n[link](https://example.test/Old%20title)',
      );

      expect(
        WorkspaceNotesIndex([target, source]).backlinksFor('target'),
        isEmpty,
      );
    },
  );

  test('ambiguous title links do not produce guessed backlinks', () {
    const firstId = '123e4567-e89b-12d3-a456-426614174000';
    final first = note(firstId, 'Duplicate');
    final second = note('second', 'Duplicate');
    final source = note('source', 'Source', markdown: '[[Duplicate]]');
    final marked = note(
      'marked',
      'Marked',
      markdown:
          '[[Duplicate]]<!--varian-note-id:123e4567-e89b-12d3-a456-426614174000-->',
    );
    final index = WorkspaceNotesIndex([first, second, source, marked]);

    expect(index.backlinksFor(firstId), [marked]);
    expect(index.backlinksFor('second'), isEmpty);
  });

  test(
    'graph preserves directed unique edges and includes optional isolates',
    () {
      final a = note('a', 'Alpha', markdown: '[[Beta]] [[Beta]] [[Alpha]]');
      final b = note('b', 'Beta', markdown: '[[Alpha]]');
      final isolated = note('c', 'Charlie');
      final deleted = note(
        'd',
        'Deleted',
        markdown: '[[Alpha]]',
        deletedAt: now,
      );
      final index = WorkspaceNotesIndex([a, b, isolated, deleted]);

      final linked = index.graph();
      expect(linked.nodes.map((node) => node.id), ['a', 'b']);
      expect(linked.edges.map((edge) => '${edge.sourceId}->${edge.targetId}'), [
        'a->a',
        'a->b',
        'b->a',
      ]);

      final all = index.graph(includeUnlinked: true);
      expect(all.nodes.map((node) => node.id), ['a', 'b', 'c']);
      expect(all.totalNodeCount, 3);
    },
  );

  test('graph applies AND tag filters and one-hop focus', () {
    final a = note(
      'a',
      'Alpha',
      markdown: '---\ntags: [one, two]\n---\n[[Beta]]',
    );
    final b = note('b', 'Beta', markdown: '---\ntags: [one]\n---\n[[Gamma]]');
    final c = note('c', 'Gamma', markdown: '---\ntags: [one, two]\n---');
    final d = note('d', 'Delta', markdown: '---\ntags: [two]\n---');
    final index = WorkspaceNotesIndex([a, b, c, d]);

    expect(
      index
          .graph(selectedTags: {'one', 'two'}, includeUnlinked: true)
          .nodes
          .map((node) => node.id),
      ['a', 'c'],
    );
    expect(
      index
          .graph(focusNoteId: 'b', includeUnlinked: true)
          .nodes
          .map((node) => node.id),
      ['b', 'a', 'c'],
    );
  });

  test('graph caps rendered nodes while reporting filtered total', () {
    final notes = List.generate(502, (i) => note('id-$i', 'Note $i'));
    final graph = WorkspaceNotesIndex(notes).graph(includeUnlinked: true);

    expect(graph.nodes, hasLength(500));
    expect(graph.totalNodeCount, 502);
    expect(graph.isCapped, isTrue);
    expect(
      graph.nodes.map((item) => item.title).toList(),
      [...graph.nodes.map((item) => item.title)].toList()..sort(),
    );
    expect(
      WorkspaceNotesIndex(notes).graph(limit: 0, includeUnlinked: true).nodes,
      isEmpty,
    );
    expect(
      WorkspaceNotesIndex(
        notes,
      ).graph(limit: 0, includeUnlinked: true).totalNodeCount,
      502,
    );
    expect(
      WorkspaceNotesIndex(notes).graph(limit: 600, includeUnlinked: true).nodes,
      hasLength(500),
    );
  });

  test('rename rewrites marked and uniquely resolved links only', () {
    const targetId = '123e4567-e89b-12d3-a456-426614174000';
    final target = note(targetId, 'Target');
    final marked = note(
      'marked',
      'Marked',
      markdown:
          'prefix [[stale label|alias]]<!--varian-note-id:123e4567-e89b-12d3-a456-426614174000--> suffix `[[Target]]`',
    );
    final legacy = note(
      'legacy',
      'Legacy',
      markdown: '[[ Target ]] and [[Target|T]]',
    );
    final unrelated = note('unrelated', 'Unrelated', markdown: 'no links');
    final plan = planWorkspaceNoteRename(
      activeNotes: [target, marked, legacy, unrelated],
      targetId: targetId,
      requestedTitle: '  Renamed  ',
    );

    expect(plan.markdownReplacements, {
      'marked':
          'prefix [[Renamed|alias]]<!--varian-note-id:123e4567-e89b-12d3-a456-426614174000--> suffix `[[Target]]`',
      'legacy': '[[ Renamed ]] and [[Renamed|T]]',
    });
    expect(plan.ambiguousSourceIds, isEmpty);
    expect(target.title, 'Target');
  });

  test('rename reports ambiguous legacy sources but rewrites marked links', () {
    const targetId = '123e4567-e89b-12d3-a456-426614174000';
    final target = note(targetId, 'Duplicate');
    final other = note('other', 'Duplicate');
    final source = note(
      'source',
      'Source',
      markdown:
          '[[Duplicate]] [[old|alias]]<!--varian-note-id:123e4567-e89b-12d3-a456-426614174000-->',
    );
    final plan = planWorkspaceNoteRename(
      activeNotes: [target, other, source],
      targetId: targetId,
      requestedTitle: 'New name',
    );

    expect(plan.ambiguousSourceIds, {'source'});
    expect(plan.markdownReplacements, {
      'source':
          '[[Duplicate]] [[New name|alias]]<!--varian-note-id:123e4567-e89b-12d3-a456-426614174000-->',
    });
  });

  test('rename de-duplicates self-links and omits unchanged bodies', () {
    final target = note(
      'target',
      'Target',
      markdown:
          '[[Target]] [[Other]]<!--varian-note-id:123e4567-e89b-12d3-a456-426614174111-->',
    );
    final plan = planWorkspaceNoteRename(
      activeNotes: [target],
      targetId: 'target',
      requestedTitle: 'Next',
    );

    expect(plan.markdownReplacements, {
      'target':
          '[[Next]] [[Other]]<!--varian-note-id:123e4567-e89b-12d3-a456-426614174111-->',
    });
  });

  test('rename rejects missing targets and blank titles', () {
    expect(
      () => planWorkspaceNoteRename(
        activeNotes: [],
        targetId: 'missing',
        requestedTitle: 'Title',
      ),
      throwsArgumentError,
    );
    expect(
      () => planWorkspaceNoteRename(
        activeNotes: [note('target', 'Target')],
        targetId: 'target',
        requestedTitle: '  ',
      ),
      throwsArgumentError,
    );
  });

  test('links, backlinks, graph and rename stay within note scope', () {
    const targetId = '123e4567-e89b-12d3-a456-426614174000';
    final target = note(targetId, 'Target', projectId: 'project-a');
    final sameProject = note(
      'same-project',
      'Same project source',
      projectId: 'project-a',
      markdown: '[[Target]]',
    );
    final otherProject = note(
      'other-project',
      'Other project source',
      projectId: 'project-b',
      markdown:
          '[[Target]]<!--varian-note-id:123e4567-e89b-12d3-a456-426614174000-->',
    );
    final privateNote = note(
      'private',
      'Private source',
      ownerId: 'another-owner',
      markdown: '[[Target]]',
    );
    final notes = [target, sameProject, otherProject, privateNote];
    final index = WorkspaceNotesIndex(notes);

    expect(index.backlinksFor(targetId), [sameProject]);
    expect(
      index.graph().edges.map((edge) => '${edge.sourceId}->${edge.targetId}'),
      ['same-project->$targetId'],
    );
    final rename = planWorkspaceNoteRename(
      activeNotes: notes,
      targetId: targetId,
      requestedTitle: 'Renamed',
    );
    expect(rename.markdownReplacements.keys, {'same-project'});
  });

  test('unresolvedOutgoingLinksFor extracts unique unresolved link titles', () {
    final existing = note('existing', 'Existing Note');
    final source = note(
      'source',
      'Source',
      markdown:
          'See [[Existing Note]], [[Missing One]], [[missing one]], [[Missing Two#Heading|Alias]], and `[[Ignored Code]]`.',
    );
    final index = WorkspaceNotesIndex([existing, source]);

    expect(index.outgoingLinksFor('source'), [existing]);
    expect(index.unresolvedOutgoingLinksFor('source'), [
      'Missing One',
      'Missing Two',
    ]);
  });

  test(
    'extractWorkspaceOutlineHeadings excludes YAML comments and disambiguates duplicates',
    () {
      const markdown = '''---
# comment in frontmatter
title: Sample
# another yaml comment
---
# Intro
## Notes
First body
## Notes
Second body
```markdown
# Fake Heading in Code
```
''';
      final headings = extractWorkspaceOutlineHeadings(markdown);

      expect(headings.map((h) => (h.level, h.title, h.slug)), [
        (1, 'Intro', 'intro'),
        (2, 'Notes', 'notes'),
        (2, 'Notes', 'notes-1'),
      ]);
      expect(headings[1].line, lessThan(headings[2].line));
      expect(
        resolveWorkspaceNoteAnchor(markdown, headings[1].slug)?.line,
        headings[1].line,
      );
      expect(
        resolveWorkspaceNoteAnchor(markdown, headings[2].slug)?.line,
        headings[2].line,
      );
    },
  );

  test(
    'linked/unlinked mention details provide snippets, counts, and 1-click link conversion',
    () {
      const targetId = '123e4567-e89b-12d3-a456-426614174000';
      final target = note(
        targetId,
        'Project Atlas',
        markdown: '---\naliases: [Atlas]\n---\nCore note',
      );
      final linked = note(
        'linked',
        'Linked Source',
        markdown:
            'First [[Project Atlas]]<!--varian-note-id:$targetId--> and second [[Project Atlas]].',
      );
      final unlinked = note(
        'unlinked',
        'Unlinked Source',
        markdown:
            '---\nsummary: Project Atlas\n---\nWe discussed Project Atlas and Atlas today.\n`Project Atlas` stays code.',
      );
      final index = WorkspaceNotesIndex([target, linked, unlinked]);

      final linkedDetails = index.linkedMentionDetailsFor(targetId);
      expect(linkedDetails, hasLength(1));
      expect(linkedDetails.single.matchCount, 2);
      expect(
        linkedDetails.single.snippets.first.text,
        isNot(contains('varian-note-id')),
      );

      final unlinkedDetails = index.unlinkedMentionDetailsFor(targetId);
      expect(unlinkedDetails, hasLength(1));
      expect(unlinkedDetails.single.matchCount, 2);
      expect(unlinkedDetails.single.snippets, hasLength(2));

      final converted = index.linkUnlinkedMentions(
        sourceId: 'unlinked',
        targetId: targetId,
      );
      expect(
        converted,
        '---\nsummary: Project Atlas\n---\n'
        'We discussed [[Project Atlas]]<!--varian-note-id:$targetId--> and [[Project Atlas|Atlas]]<!--varian-note-id:$targetId--> today.\n'
        '`Project Atlas` stays code.',
      );

      final updatedIndex = WorkspaceNotesIndex([
        target,
        linked,
        unlinked.copyWith(markdownContent: converted),
      ]);
      expect(updatedIndex.linkedBacklinksFor(targetId).map((n) => n.id), [
        'linked',
        'unlinked',
      ]);
      expect(updatedIndex.unlinkedMentionsFor(targetId), isEmpty);
    },
  );

  test(
    'searchWithMatches produces highlighted line snippets and match counts',
    () {
      final alpha = note(
        'alpha',
        'Alpha Plan',
        markdown:
            '---\ntags: [planning]\n---\nFirst roadmap item\nSecond roadmap milestone',
      );
      final beta = note('beta', 'Beta', markdown: 'Nothing here');
      final index = WorkspaceNotesIndex([alpha, beta]);

      final hits = index.searchWithMatches('roadmap');
      expect(hits, hasLength(1));
      expect(hits.single.note.id, 'alpha');
      expect(hits.single.matchCount, 2);
      expect(hits.single.snippets, hasLength(2));
      expect(hits.single.snippets[0].lineNumber, 0);
      expect(hits.single.snippets[1].lineNumber, 1);
    },
  );

  test(
    'graph supports multi-hop focus, virtual tags/unresolved nodes, and degrees',
    () {
      final a = note(
        'a',
        'Alpha',
        markdown: '---\ntags: [design]\n---\n[[Beta]] [[Missing Ghost]]',
      );
      final b = note('b', 'Beta', markdown: '[[Gamma]] #design');
      final c = note('c', 'Gamma', markdown: '[[Delta]]');
      final d = note('d', 'Delta', markdown: 'Leaf');
      final index = WorkspaceNotesIndex([a, b, c, d]);

      final hop1 = index.graph(focusNoteId: 'a', depth: 1);
      expect(hop1.nodes.map((n) => n.id), ['a', 'b']);

      final hop2 = index.graph(focusNoteId: 'a', depth: 2);
      expect(hop2.nodes.map((n) => n.id), ['a', 'b', 'c']);

      final hop3 = index.graph(focusNoteId: 'a', depth: 3);
      expect(hop3.nodes.map((n) => n.id), ['a', 'b', 'd', 'c']);

      final enriched = index.graph(
        includeTags: true,
        includeUnresolved: true,
        includeUnlinked: true,
      );
      final tagNode = enriched.graphNodes.singleWhere(
        (n) => n.kind == WorkspaceNotesGraphNodeKind.tag,
      );
      expect(tagNode.tag, 'design');
      expect(tagNode.label, '#design');
      expect(tagNode.edgeCount, 2);

      final ghostNode = enriched.graphNodes.singleWhere(
        (n) => n.kind == WorkspaceNotesGraphNodeKind.unresolved,
      );
      expect(ghostNode.unresolvedTitle, 'Missing Ghost');
      expect(ghostNode.edgeCount, 1);

      final alphaNode = enriched.graphNodes.singleWhere((n) => n.id == 'a');
      expect(alphaNode.edgeCount, 3); // a->b, a->#design, a->Missing Ghost
      expect(enriched.nodeDegrees['b'], 3); // a->b, b->c, b->#design
    },
  );
}
