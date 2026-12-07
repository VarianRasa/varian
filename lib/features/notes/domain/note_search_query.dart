import 'package:varian/features/notes/domain/note_markdown_metadata.dart';
import 'package:varian/features/notes/domain/workspace_note.dart';
import 'package:varian/features/notes/domain/workspace_note_folder.dart';

/// A parsed Obsidian-style search query.
///
/// Operators (from Obsidian's search pane):
/// - `path:` match folder path of the file
/// - `file:` match file name (title)
/// - `tag:` search for tags (`#tag` also works unquoted)
/// - `line:` search keywords on the same line
/// - `section:` search keywords under the same heading
/// - `[property]` match a frontmatter property (`[key]` or `[key:value]`)
///
/// Remaining terms are free-text matched against title, tags, property
/// values, and body. All terms must match (AND semantics).
class NoteSearchQuery {
  const NoteSearchQuery({
    this.pathTerms = const [],
    this.fileTerms = const [],
    this.tagTerms = const [],
    this.lineTerms = const [],
    this.sectionTerms = const [],
    this.propertyTerms = const [],
    this.freeTerms = const [],
  });

  final List<String> pathTerms;
  final List<String> fileTerms;
  final List<String> tagTerms;
  final List<String> lineTerms;
  final List<String> sectionTerms;
  final List<String> propertyTerms;
  final List<String> freeTerms;

  bool get isEmpty =>
      pathTerms.isEmpty &&
      fileTerms.isEmpty &&
      tagTerms.isEmpty &&
      lineTerms.isEmpty &&
      sectionTerms.isEmpty &&
      propertyTerms.isEmpty &&
      freeTerms.isEmpty;

  static NoteSearchQuery parse(String raw) {
    final path = <String>[];
    final file = <String>[];
    final tag = <String>[];
    final line = <String>[];
    final section = <String>[];
    final property = <String>[];
    final free = <String>[];

    for (final token in _tokenize(raw)) {
      final lower = token.toLowerCase();
      if (lower.startsWith('path:')) {
        _add(path, token.substring(5));
      } else if (lower.startsWith('file:')) {
        _add(file, token.substring(5));
      } else if (lower.startsWith('tag:')) {
        _add(tag, token.substring(4).replaceFirst('#', ''));
      } else if (lower.startsWith('line:')) {
        _add(line, token.substring(5));
      } else if (lower.startsWith('section:')) {
        _add(section, token.substring(8));
      } else if (token.startsWith('[') && token.endsWith(']')) {
        _add(property, token.substring(1, token.length - 1));
      } else if (token.startsWith('#') && token.length > 1) {
        _add(tag, token.substring(1));
      } else {
        _add(free, token);
      }
    }
    return NoteSearchQuery(
      pathTerms: List.unmodifiable(path),
      fileTerms: List.unmodifiable(file),
      tagTerms: List.unmodifiable(tag),
      lineTerms: List.unmodifiable(line),
      sectionTerms: List.unmodifiable(section),
      propertyTerms: List.unmodifiable(property),
      freeTerms: List.unmodifiable(free),
    );
  }

  static void _add(List<String> sink, String value) {
    final trimmed = value.trim().toLowerCase();
    if (trimmed.isNotEmpty) sink.add(trimmed);
  }

  static List<String> _tokenize(String raw) {
    final tokens = <String>[];
    final buf = StringBuffer();
    var inQuotes = false;
    void flush() {
      if (buf.isNotEmpty) {
        tokens.add(buf.toString());
        buf.clear();
      }
    }

    for (var i = 0; i < raw.length; i++) {
      final ch = raw[i];
      if (ch == '"') {
        inQuotes = !inQuotes;
        continue;
      }
      if (!inQuotes && ch.trim().isEmpty) {
        flush();
        continue;
      }
      buf.write(ch);
    }
    flush();
    return tokens;
  }

  bool matches({
    required WorkspaceNote note,
    required NoteMarkdownMetadata metadata,
    required String folderPath,
  }) {
    final title = note.title.toLowerCase();
    if (!fileTerms.every(title.contains)) return false;
    if (!pathTerms.every(folderPath.toLowerCase().contains)) return false;
    if (!tagTerms.every((t) => metadata.tags.contains(t))) return false;
    if (lineTerms.isNotEmpty &&
        !lineTerms.every(
          (t) =>
              metadata.body.split('\n').any((l) => l.toLowerCase().contains(t)),
        )) {
      return false;
    }
    if (sectionTerms.isNotEmpty &&
        !_sectionContains(metadata.body, sectionTerms)) {
      return false;
    }
    if (propertyTerms.isNotEmpty &&
        !propertyTerms.every((t) => _propertyContains(metadata, t))) {
      return false;
    }
    if (freeTerms.isNotEmpty) {
      final haystacks = <String>[
        title,
        for (final v in metadata.searchableValues) v.toLowerCase(),
      ];
      if (!freeTerms.every((t) => haystacks.any((h) => h.contains(t)))) {
        // Property keys/values and tags are also searchable free text.
        final extra = '${_propertiesText(metadata)} ${metadata.tags.join(' ')}';
        if (!freeTerms.every(
          (t) => extra.contains(t) || haystacks.any((h) => h.contains(t)),
        )) {
          return false;
        }
      }
    }
    return true;
  }

  static bool _sectionContains(String body, List<String> terms) {
    // Split into heading sections; every term must appear in one section
    // (the section headed by the first matching term's heading, or any).
    final sections = <String>[];
    final current = StringBuffer();
    for (final l in body.split('\n')) {
      if (RegExp(r'^\s{0,3}#{1,6}\s').hasMatch(l) && current.isNotEmpty) {
        sections.add(current.toString());
        current.clear();
      }
      current.write(l);
      current.write('\n');
    }
    if (current.isNotEmpty) sections.add(current.toString());
    return sections.any((s) => terms.every((t) => s.toLowerCase().contains(t)));
  }

  static bool _propertyContains(NoteMarkdownMetadata metadata, String term) {
    if (metadata.yaml is! Map) return false;
    final yaml = metadata.yaml as Map;
    final colon = term.indexOf(':');
    if (colon >= 0) {
      final key = term.substring(0, colon).trim().toLowerCase();
      final value = term.substring(colon + 1).trim().toLowerCase();
      for (final e in yaml.entries) {
        if ('${e.key}'.toLowerCase() == key &&
            '${e.value}'.toLowerCase().contains(value)) {
          return true;
        }
      }
      return false;
    }
    return yaml.keys.any((k) => '$k'.toLowerCase().contains(term));
  }

  static String _propertiesText(NoteMarkdownMetadata metadata) {
    if (metadata.yaml is! Map) return '';
    return (metadata.yaml as Map).entries
        .map((e) => '${e.key} ${e.value}')
        .join(' ')
        .toLowerCase();
  }
}

/// Builds the folder path for [note] from [folders] (e.g. "Work/Projects").
String noteFolderPath(WorkspaceNote note, List<WorkspaceNoteFolder> folders) {
  final byId = {for (final f in folders) f.id: f};
  final parts = <String>[];
  var currentId = note.folderId;
  final seen = <String>{};
  while (currentId != null && seen.add(currentId)) {
    final folder = byId[currentId];
    if (folder == null) break;
    parts.add(folder.name);
    currentId = folder.parentFolderId;
  }
  return parts.reversed.join('/');
}
