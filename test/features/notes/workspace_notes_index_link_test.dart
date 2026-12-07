import 'package:flutter_test/flutter_test.dart';
import 'package:varian/features/notes/domain/workspace_note.dart';
import 'package:varian/features/notes/domain/workspace_notes_index.dart';

void main() {
  final now = DateTime.utc(2026);

  WorkspaceNote note(
    String id,
    String title, {
    String markdown = '',
    String ownerId = 'owner',
  }) => WorkspaceNote(
    id: id,
    ownerUserId: ownerId,
    title: title,
    markdownContent: markdown,
    createdAt: now,
    updatedAt: now,
  );

  group('linked / unlinked / outgoing', () {
    test('linked backlink excludes mention-only notes', () {
      final target = note('target', 'Target');
      final linked = note('linked', 'Linked', markdown: 'see [[Target]]');
      final mentioned = note(
        'mentioned',
        'Mentioned',
        markdown: 'we talked about Target today',
      );
      final index = WorkspaceNotesIndex([target, linked, mentioned]);

      expect(index.linkedBacklinksFor('target').map((n) => n.id), ['linked']);
      expect(index.unlinkedMentionsFor('target').map((n) => n.id), [
        'mentioned',
      ]);
      // Combined backlinksFor still includes both.
      expect(index.backlinksFor('target').map((n) => n.id).toSet(), {
        'linked',
        'mentioned',
      });
    });

    test('outgoing links resolve and de-duplicate', () {
      final a = note('a', 'A');
      final b = note('b', 'B');
      final source = note(
        's',
        'Source',
        markdown: '[[A]] and [[B]] and [[A]] again',
      );
      final index = WorkspaceNotesIndex([a, b, source]);
      expect(index.outgoingLinksFor('s').map((n) => n.id), ['a', 'b']);
      expect(index.outgoingLinksFor('a'), isEmpty);
    });

    test('unknown note returns empty lists', () {
      final index = WorkspaceNotesIndex([note('a', 'A')]);
      expect(index.linkedBacklinksFor('missing'), isEmpty);
      expect(index.unlinkedMentionsFor('missing'), isEmpty);
      expect(index.outgoingLinksFor('missing'), isEmpty);
    });

    test('operator search: tag:, file:, [property]', () {
      final planned = note(
        'p',
        'Planning',
        markdown: '---\nstatus: draft\ntags: [project]\n---\n#weekly',
      );
      final index = WorkspaceNotesIndex([planned]);
      expect(index.search('tag:project'), [planned]);
      expect(index.search('file:plan'), [planned]);
      expect(index.search('[status:draft]'), [planned]);
      expect(index.search('tag:missing'), isEmpty);
      expect(index.search('[status:published]'), isEmpty);
      expect(index.search('"absent phrase"'), isEmpty);
    });
  });
}
