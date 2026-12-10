import 'dart:io';

import 'package:path/path.dart' as p;

import '../domain/canonical_json.dart';
import 'project_file_store.dart';

/// Desktop/CLI store over `dart:io` (spec §6.1). Paths are resolved
/// under [rootDirectory]; `..` segments are rejected with a named
/// failure so a hostile path can never escape the project root.
final class IoProjectFileStore implements ProjectFileStore {
  static const undoDirectoryName = '.undo';

  final String rootDirectory;

  IoProjectFileStore(this.rootDirectory);

  String _resolve(String path) {
    final parts = p.split(path).where((part) => part.isNotEmpty).toList();
    if (parts.any((part) => part == '..')) {
      throw ProjectFileStoreFailure(
        ProjectFileStoreFailureKind.notFound,
        path: path,
      );
    }
    return p.joinAll([rootDirectory, ...parts]);
  }

  String get _undoDirectory =>
      p.join(rootDirectory, '.varian', undoDirectoryName);

  @override
  Future<String?> read(String path) async {
    final file = File(_resolve(path));
    if (!await file.exists()) return null;
    return file.readAsString();
  }

  @override
  Future<void> write(String path, String contents) async {
    final file = File(_resolve(path));
    await file.parent.create(recursive: true);
    await file.writeAsString(contents, flush: true);
  }

  @override
  Future<List<String>> list(String directory) async {
    final dir = Directory(_resolve(directory));
    if (!await dir.exists()) return const [];
    final entries = await dir
        .list(followLinks: false)
        .where((entity) => entity is File)
        .map((entity) => entity.path)
        .toList();
    entries.sort();
    return entries;
  }

  @override
  Future<bool> exists(String path) async => File(_resolve(path)).exists();

  @override
  Future<void> writeUndo(ProjectFileUndoRecord record) async {
    final dir = Directory(_undoDirectory);
    await dir.create(recursive: true);
    final file = File(p.join(_undoDirectory, '${record.journalId}.json'));
    await file.writeAsString(encodeUndoRecord(record), flush: true);
  }

  @override
  Future<ProjectFileUndoRecord?> latestUndo(String path) async {
    final dir = Directory(_undoDirectory);
    if (!await dir.exists()) return null;
    ProjectFileUndoRecord? latest;
    await for (final entity in dir.list(followLinks: false)) {
      if (entity is! File || !entity.path.endsWith('.json')) continue;
      final record = decodeUndoRecord(await entity.readAsString());
      if (record.path != path) continue;
      if (latest == null || record.journalId.compareTo(latest.journalId) > 0) {
        latest = record;
      }
    }
    return latest;
  }

  @override
  Future<void> deleteUndo(String journalId) async {
    final file = File(p.join(_undoDirectory, '$journalId.json'));
    if (await file.exists()) await file.delete();
  }
}

/// Canonical fingerprint of a stored document's parsed value; used by
/// the journal guard. Raw bytes are never fingerprinted (spec §3.2).
String fingerprintOfSource(String source) =>
    canonicalFingerprint(canonicalJsonDecode(source));
