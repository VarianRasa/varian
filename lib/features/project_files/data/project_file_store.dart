import '../domain/canonical_json.dart';

/// Named store failures: a value the service maps to CLI exit code 1,
/// never a raw exception crossing the core boundary (spec §3.3).
enum ProjectFileStoreFailureKind {
  /// No file exists at the requested path.
  notFound,

  /// The platform has no repo filesystem (web): write-store unsupported.
  unsupportedPlatform,
}

class ProjectFileStoreFailure implements Exception {
  final ProjectFileStoreFailureKind kind;
  final String path;

  const ProjectFileStoreFailure(this.kind, {required this.path});

  @override
  String toString() => 'ProjectFileStoreFailure(${kind.name}, $path)';
}

/// One undo-journal entry (spec §3.3): full envelope JSON before the
/// apply plus the revisions before/after, so `undo` can restore the
/// exact prior bytes under the same guard.
class ProjectFileUndoRecord {
  /// Journal file name inside `.varian/.undo/` (also the id).
  final String journalId;

  /// Tracked file this record restores.
  final String path;

  /// Full canonical JSON of the file before the apply.
  final String beforeJson;

  /// Envelope revision before the apply.
  final int revisionBefore;

  /// Envelope revision after the apply.
  final int revisionAfter;

  /// Canonical fingerprint of the content after the apply.
  final String fingerprintAfter;

  const ProjectFileUndoRecord({
    required this.journalId,
    required this.path,
    required this.beforeJson,
    required this.revisionBefore,
    required this.revisionAfter,
    required this.fingerprintAfter,
  });

  Map<String, dynamic> toJson() => {
    'journalId': journalId,
    'path': path,
    'beforeJson': beforeJson,
    'revisionBefore': revisionBefore,
    'revisionAfter': revisionAfter,
    'fingerprintAfter': fingerprintAfter,
  };

  factory ProjectFileUndoRecord.fromJson(Map<String, dynamic> json) =>
      ProjectFileUndoRecord(
        journalId: json['journalId']?.toString() ?? '',
        path: json['path']?.toString() ?? '',
        beforeJson: json['beforeJson']?.toString() ?? '',
        revisionBefore: (json['revisionBefore'] as num?)?.toInt() ?? 0,
        revisionAfter: (json['revisionAfter'] as num?)?.toInt() ?? 0,
        fingerprintAfter: json['fingerprintAfter']?.toString() ?? '',
      );
}

/// Pure-Dart file access for `.varian/*.json` (spec §6.1). The core
/// service depends only on this interface; `dart:io` lives in the IO
/// adapter and the web stub rejects with [ProjectFileStoreFailureKind].
abstract interface class ProjectFileStore {
  /// Raw file contents, or null when absent.
  Future<String?> read(String path);

  /// Writes [contents] at [path], creating parent directories.
  Future<void> write(String path, String contents);

  /// Tracked files directly under [directory] (never `.undo/`).
  Future<List<String>> list(String directory);

  Future<bool> exists(String path);

  /// Persists one undo record before a write (journal-before-write).
  Future<void> writeUndo(ProjectFileUndoRecord record);

  /// Latest undo record for [path], or null.
  Future<ProjectFileUndoRecord?> latestUndo(String path);

  /// Removes a journal record after a successful undo.
  Future<void> deleteUndo(String journalId);
}

/// In-memory store for tests and the in-app MCP surface: same contract,
/// no filesystem. Memory is per-instance; nothing survives the process.
final class MemoryProjectFileStore implements ProjectFileStore {
  final Map<String, String> _files;
  final Map<String, ProjectFileUndoRecord> _undo = {};

  MemoryProjectFileStore([Map<String, String>? initial])
    : _files = Map.of(initial ?? const {});

  /// Inspection seam for tests: current contents of [path].
  String? peek(String path) => _files[path];

  @override
  Future<String?> read(String path) async => _files[path];

  @override
  Future<void> write(String path, String contents) async {
    _files[path] = contents;
  }

  @override
  Future<List<String>> list(String directory) async {
    final prefix = directory.endsWith('/') ? directory : '$directory/';
    final paths =
        _files.keys
            .where((path) => path.startsWith(prefix))
            .where((path) => !path.substring(prefix.length).contains('/'))
            .toList()
          ..sort();
    return paths;
  }

  @override
  Future<bool> exists(String path) async => _files.containsKey(path);

  @override
  Future<void> writeUndo(ProjectFileUndoRecord record) async {
    _undo[record.journalId] = record;
  }

  @override
  Future<ProjectFileUndoRecord?> latestUndo(String path) async {
    ProjectFileUndoRecord? latest;
    for (final record in _undo.values) {
      if (record.path != path) continue;
      if (latest == null || record.journalId.compareTo(latest.journalId) > 0) {
        latest = record;
      }
    }
    return latest;
  }

  @override
  Future<void> deleteUndo(String journalId) async {
    _undo.remove(journalId);
  }
}

/// Canonical one-line-per-record journal encoding shared by the memory
/// and IO stores (format frozen in spec task 4).
String encodeUndoRecord(ProjectFileUndoRecord record) =>
    canonicalJsonEncode(record.toJson());

ProjectFileUndoRecord decodeUndoRecord(String source) =>
    ProjectFileUndoRecord.fromJson(
      canonicalJsonDecode(source) as Map<String, dynamic>,
    );
