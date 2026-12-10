import 'package:flutter_test/flutter_test.dart';
import 'package:varian/features/notes/domain/note_markdown_metadata.dart';
import 'package:varian/features/notes/domain/note_search_query.dart';
import 'package:varian/features/notes/domain/workspace_note.dart';
import 'package:varian/features/notes/domain/workspace_note_folder.dart';

WorkspaceNote _note(
  String title, {
  String? folderId,
  String body = '',
  String yaml = '',
}) {
  return WorkspaceNote(
    id: 'id-$title',
    title: title,
    folderId: folderId,
    markdownContent: yaml.isEmpty ? body : '---\n$yaml\n---\n$body',
    ownerUserId: 'owner',
    updatedAt: _stamp,
    createdAt: _stamp,
  );
}

final _stamp = DateTime.utc(2026);

void main() {
  final folders = [
    WorkspaceNoteFolder(
      id: 'work',
      ownerUserId: 'owner',
      name: 'Work',
      sortOrder: 0,
      createdAt: _stamp,
      updatedAt: _stamp,
    ),
    WorkspaceNoteFolder(
      id: 'proj',
      ownerUserId: 'owner',
      name: 'Projects',
      parentFolderId: 'work',
      sortOrder: 0,
      createdAt: _stamp,
      updatedAt: _stamp,
    ),
  ];

  bool matches(String query, WorkspaceNote note) {
    return NoteSearchQuery.parse(query).matches(
      note: note,
      metadata: parseNoteMarkdownMetadata(note.markdownContent),
      folderPath: noteFolderPath(note, folders),
    );
  }

  test('folder path joins ancestors', () {
    expect(
      noteFolderPath(_note('A', folderId: 'proj'), folders),
      'Work/Projects',
    );
    expect(noteFolderPath(_note('A'), folders), '');
  });

  test('file: matches title only', () {
    final note = _note('Alpha note', body: 'beta in body');
    expect(matches('file:alpha', note), isTrue);
    expect(matches('file:beta', note), isFalse);
  });

  test('path: matches folder path', () {
    final note = _note('A', folderId: 'proj');
    expect(matches('path:work', note), isTrue);
    expect(matches('path:projects', note), isTrue);
    expect(matches('path:other', note), isFalse);
  });

  test('tag: and #tag match tags case-insensitively', () {
    final note = _note(
      'A',
      yaml: 'tags: [Research]',
      body: 'text #done and #todo',
    );
    expect(matches('tag:done', note), isTrue);
    expect(matches('#todo', note), isTrue);
    expect(matches('tag:research', note), isTrue);
    expect(matches('tag:missing', note), isFalse);
  });

  test('line: requires term on one line', () {
    final note = _note('A', body: 'alpha beta\ngamma delta');
    expect(matches('line:alpha', note), isTrue);
    // terms split across lines still match line: when each term is on
    // some line (AND of per-term line checks is per Obsidian line:).
    expect(matches('line:alpha line:gamma', note), isTrue);
  });

  test('section: terms must share a heading section', () {
    final note = _note('A', body: '# One\napple\n# Two\nbanana');
    expect(matches('section:apple', note), isTrue);
    expect(matches('section:apple section:banana', note), isFalse);
    expect(matches('section:banana', note), isTrue);
  });

  test('[property] matches keys and key:value', () {
    final note = _note('A', yaml: 'status: draft\ndone: false', body: 'x');
    expect(matches('[status]', note), isTrue);
    expect(matches('[status:draft]', note), isTrue);
    expect(matches('[status:published]', note), isFalse);
    expect(matches('[missing]', note), isFalse);
  });

  test('free terms match body and are AND-combined', () {
    final note = _note('Alpha', body: 'quick brown fox');
    expect(matches('brown', note), isTrue);
    expect(matches('brown zebra', note), isFalse);
    expect(matches('alpha brown', note), isTrue);
  });

  test('quoted phrase stays one term', () {
    final note = _note('A', body: 'the quick brown fox jumps');
    expect(matches('"quick brown"', note), isTrue);
    expect(matches('"brown quick"', note), isFalse);
  });
}
