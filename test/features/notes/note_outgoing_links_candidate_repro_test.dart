import 'package:flutter_test/flutter_test.dart';
import 'package:varian/features/notes/domain/workspace_note.dart';
import 'package:varian/features/notes/domain/workspace_notes_index.dart';

void main() {
  test(
    'outgoing links resolve and deduplicate targets within the same scope',
    () {
      final now = DateTime.utc(2026);
      WorkspaceNote note(
        String id,
        String title,
        String markdown, {
        String projectId = 'project-a',
      }) => WorkspaceNote(
        id: id,
        ownerUserId: 'owner-a',
        projectId: projectId,
        title: title,
        markdownContent: markdown,
        createdAt: now,
        updatedAt: now,
      );

      const targetAId = '123e4567-e89b-12d3-a456-426614174000';
      const targetBId = '123e4567-e89b-12d3-a456-426614174001';
      final source = note(
        '123e4567-e89b-12d3-a456-426614174002',
        'Source',
        '[[Target A]]<!--varian-note-id:$targetAId--> '
            '[[Target B]]<!--varian-note-id:$targetBId--> '
            '[[Target A]]<!--varian-note-id:$targetAId-->',
      );
      final targetA = note(targetAId, 'Target A', '');
      final targetB = note(targetBId, 'Target B', '');
      final otherScope = note(
        '123e4567-e89b-12d3-a456-426614174003',
        'Other scope',
        '',
        projectId: 'project-b',
      );
      final index = WorkspaceNotesIndex([source, targetA, targetB, otherScope]);

      expect(index.outgoingLinksFor(source.id).map((note) => note.title), [
        'Target A',
        'Target B',
      ]);
    },
  );
}
