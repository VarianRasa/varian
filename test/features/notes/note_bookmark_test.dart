import 'package:flutter_test/flutter_test.dart';
import 'package:varian/features/notes/domain/note_bookmark.dart';
import 'package:varian/features/notes/domain/note_search_query.dart';
import 'package:varian/features/notes/domain/notes_settings.dart';

void main() {
  group('WorkspaceNoteBookmark validation', () {
    test('file bookmark requires noteId only', () {
      expect(
        const WorkspaceNoteBookmark(
          id: '1',
          type: WorkspaceNoteBookmarkType.file,
          noteId: 'n1',
          label: 'Note',
        ).isValid,
        isTrue,
      );
      expect(
        const WorkspaceNoteBookmark(
          id: '2',
          type: WorkspaceNoteBookmarkType.file,
          label: 'Missing note',
        ).isValid,
        isFalse,
      );
    });

    test('heading/block/search validation', () {
      expect(
        const WorkspaceNoteBookmark(
          id: '3',
          type: WorkspaceNoteBookmarkType.heading,
          noteId: 'n1',
          fragment: 'my-heading',
          label: 'My Heading',
        ).isValid,
        isTrue,
      );
      expect(
        const WorkspaceNoteBookmark(
          id: '4',
          type: WorkspaceNoteBookmarkType.block,
          noteId: 'n1',
          blockId: 'abc',
          label: 'Block',
        ).isValid,
        isTrue,
      );
      expect(
        const WorkspaceNoteBookmark(
          id: '5',
          type: WorkspaceNoteBookmarkType.search,
          searchQuery: 'tag:work',
          label: 'Work search',
        ).isValid,
        isTrue,
      );
      expect(
        const WorkspaceNoteBookmark(
          id: '6',
          type: WorkspaceNoteBookmarkType.search,
          searchQuery: '  ',
          label: 'Empty',
        ).isValid,
        isFalse,
      );
    });
  });

  group('JSON round-trip', () {
    test('round-trips all fields', () {
      final bookmark = WorkspaceNoteBookmark(
        id: 'b1',
        type: WorkspaceNoteBookmarkType.heading,
        noteId: 'n1',
        fragment: 'intro',
        label: 'Intro',
        createdAt: DateTime.utc(2026, 12, 8),
      );
      final restored = WorkspaceNoteBookmark.tryFromJson(bookmark.toJson());
      expect(restored, bookmark);
    });

    test('tryFromJson rejects malformed entries', () {
      expect(
        WorkspaceNoteBookmark.tryFromJson({'id': 'x', 'type': 'nope'}),
        isNull,
      );
      expect(
        WorkspaceNoteBookmark.tryFromJson({'id': '', 'type': 'file'}),
        isNull,
      );
      expect(
        WorkspaceNoteBookmark.tryFromJson({
          'id': 'x',
          'type': 'heading',
          'label': 'No fragment',
        }),
        isNull,
      );
    });
  });

  group('identity keys', () {
    test('search identity normalizes term order and duplicates', () {
      final a = WorkspaceNoteBookmark(
        id: 'a',
        type: WorkspaceNoteBookmarkType.search,
        searchQuery: 'tag:work tag:work file:plan',
        label: 'A',
      );
      final b = WorkspaceNoteBookmark(
        id: 'b',
        type: WorkspaceNoteBookmarkType.search,
        searchQuery: 'file:plan tag:work',
        label: 'B',
      );
      expect(a.identityKey, b.identityKey);
    });

    test('heading identity differs by fragment', () {
      WorkspaceNoteBookmark heading(String fragment) => WorkspaceNoteBookmark(
        id: 'h',
        type: WorkspaceNoteBookmarkType.heading,
        noteId: 'n1',
        fragment: fragment,
        label: fragment,
      );
      expect(heading('a').identityKey, isNot(heading('b').identityKey));
    });
  });

  group('NoteSearchQuery serialization', () {
    test('raw round-trips through parse with same normalized key', () {
      final parsed = NoteSearchQuery.parse(
        'path:work file:plan tag:work "quick brown" [status:draft]',
      );
      final reparsed = NoteSearchQuery.parse(parsed.raw);
      expect(reparsed.normalizedKey, parsed.normalizedKey);
    });
  });

  group('NotesSettings', () {
    test('defaults and JSON round-trip', () {
      expect(
        NotesSettings.defaults.defaultViewMode,
        NotesDefaultViewMode.editing,
      );
      const custom = NotesSettings(
        defaultViewMode: NotesDefaultViewMode.split,
        startWithLeftSidebarOpen: false,
        sortAlphabeticalByDefault: true,
      );
      expect(NotesSettings.fromJson(custom.toJson()), custom);
    });

    test('fromJson tolerates garbage', () {
      expect(NotesSettings.fromJson(null), NotesSettings.defaults);
      expect(NotesSettings.fromJson('junk'), NotesSettings.defaults);
      expect(
        NotesSettings.fromJson({'defaultViewMode': 'bogus'}).defaultViewMode,
        NotesDefaultViewMode.editing,
      );
    });
  });
}
