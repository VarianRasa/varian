import 'note_search_query.dart';

enum WorkspaceNoteBookmarkType { file, heading, block, search }

WorkspaceNoteBookmarkType? workspaceNoteBookmarkTypeFromName(String? name) {
  for (final type in WorkspaceNoteBookmarkType.values) {
    if (type.name == name) return type;
  }
  return null;
}

/// A bookmark targeting a whole note, one heading, one block, or a
/// saved search. Search bookmarks have no [noteId].
class WorkspaceNoteBookmark {
  const WorkspaceNoteBookmark({
    required this.id,
    required this.type,
    required this.label,
    this.noteId,
    this.fragment,
    this.blockId,
    this.searchQuery,
    this.createdAt,
  });

  final String id;
  final WorkspaceNoteBookmarkType type;
  final String? noteId;
  final String? fragment;
  final String? blockId;
  final String? searchQuery;
  final String label;
  final DateTime? createdAt;

  String get identityKey => switch (type) {
    WorkspaceNoteBookmarkType.file => 'file|$noteId',
    WorkspaceNoteBookmarkType.heading => 'heading|$noteId|$fragment',
    WorkspaceNoteBookmarkType.block => 'block|$noteId|$blockId',
    WorkspaceNoteBookmarkType.search =>
      'search|${NoteSearchQuery.parse(searchQuery ?? '').normalizedKey}',
  };

  bool get isValid => switch (type) {
    WorkspaceNoteBookmarkType.file =>
      noteId != null &&
          noteId!.isNotEmpty &&
          fragment == null &&
          blockId == null &&
          (searchQuery == null || searchQuery!.isEmpty),
    WorkspaceNoteBookmarkType.heading =>
      noteId != null &&
          noteId!.isNotEmpty &&
          fragment != null &&
          fragment!.isNotEmpty &&
          blockId == null &&
          (searchQuery == null || searchQuery!.isEmpty),
    WorkspaceNoteBookmarkType.block =>
      noteId != null &&
          noteId!.isNotEmpty &&
          blockId != null &&
          blockId!.isNotEmpty &&
          fragment == null &&
          (searchQuery == null || searchQuery!.isEmpty),
    WorkspaceNoteBookmarkType.search =>
      searchQuery != null &&
          searchQuery!.trim().isNotEmpty &&
          fragment == null &&
          blockId == null,
  };

  WorkspaceNoteBookmark copyWith({
    String? label,
    String? noteId,
    String? fragment,
    String? blockId,
    String? searchQuery,
    DateTime? createdAt,
    bool clearFragment = false,
    bool clearBlockId = false,
    bool clearSearchQuery = false,
  }) => WorkspaceNoteBookmark(
    id: id,
    type: type,
    label: label ?? this.label,
    noteId: noteId ?? this.noteId,
    fragment: clearFragment ? null : (fragment ?? this.fragment),
    blockId: clearBlockId ? null : (blockId ?? this.blockId),
    searchQuery: clearSearchQuery ? null : (searchQuery ?? this.searchQuery),
    createdAt: createdAt ?? this.createdAt,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'type': type.name,
    if (noteId != null) 'noteId': noteId,
    if (fragment != null) 'fragment': fragment,
    if (blockId != null) 'blockId': blockId,
    if (searchQuery != null) 'searchQuery': searchQuery,
    'label': label,
    if (createdAt != null) 'createdAt': createdAt!.toUtc().toIso8601String(),
  };

  /// Tolerant parser: returns `null` for malformed or invalid entries so
  /// one corrupt bookmark never breaks a whole bookmark list.
  static WorkspaceNoteBookmark? tryFromJson(Map<String, dynamic> json) {
    final type = workspaceNoteBookmarkTypeFromName(json['type']?.toString());
    final id = json['id']?.toString().trim() ?? '';
    final label = (json['label']?.toString() ?? '').trim();
    if (type == null || id.isEmpty) return null;
    final parsed = WorkspaceNoteBookmark(
      id: id,
      type: type,
      label: label,
      noteId: json['noteId']?.toString(),
      fragment: json['fragment']?.toString(),
      blockId: json['blockId']?.toString(),
      searchQuery: json['searchQuery']?.toString(),
      createdAt: DateTime.tryParse(json['createdAt']?.toString() ?? ''),
    );
    return parsed.isValid ? parsed : null;
  }

  factory WorkspaceNoteBookmark.fromJson(Map<String, dynamic> json) =>
      tryFromJson(json) ??
      (throw FormatException('Invalid note bookmark', json));

  @override
  bool operator ==(Object other) =>
      other is WorkspaceNoteBookmark &&
      other.id == id &&
      other.type == type &&
      other.noteId == noteId &&
      other.fragment == fragment &&
      other.blockId == blockId &&
      other.searchQuery == searchQuery &&
      other.label == label;

  @override
  int get hashCode =>
      Object.hash(id, type, noteId, fragment, blockId, searchQuery, label);

  @override
  String toString() =>
      'WorkspaceNoteBookmark(id: $id, type: ${type.name}, noteId: $noteId, label: $label)';
}
