import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import '../domain/strict_project_file_parser.dart';
import 'project_file_store.dart';

/// Desktop/CLI store over `dart:io` (spec §6.1).
///
/// Confinement (items 8/20/28/30): every path is validated lexically
/// (tracked `.varian/<kind>.json`, or a `.varian/.undo/journal-*.json`
/// journal file), resolved against the canonical root, symlink-resolved
/// where the target exists, and verified contained before any
/// read/write/delete. Journal ids are validated against the generated
/// format at every sink and taken from the file name, never the JSON
/// body, when scanning.
///
/// Resource bound (item 35): reads stat/stream-count the file and
/// refuse anything over [StrictProjectFileLimits.maxFileBytes] by
/// name before the parser ever sees it; the same bound applies to
/// journal reads in [latestUndo].
///
/// Writes are atomic (item 21): contents go to a temp file in the same
/// directory and are renamed over the target, so a reader never sees a
/// partial file and a crashed write leaves the previous file intact.
final class IoProjectFileStore implements ProjectFileStore {
  static const undoDirectoryName = '.undo';

  /// Tracked kinds a caller may address (identical to the service's).
  static const Set<String> trackedKinds = {'project.json', 'roles.json'};

  final String rootDirectory;

  /// Store-local journal HMAC secret (wave-final E4, option (a)).
  /// `writeUndo` stamps the tag and `latestUndo` never surfaces an
  /// unverifiable record. Production entrypoints load it from
  /// `JournalSecretStore` (per-user support directory, outside the
  /// repo) and pass it here explicitly; tests pass a fixture secret.
  @override
  final String? journalSecret;

  /// Serializes store-level file mutations so fingerprints re-verified
  /// by the service cannot race another store write on this instance.
  Future<void> _writeTail = Future<void>.value();

  IoProjectFileStore(this.rootDirectory, {this.journalSecret});

  @override
  bool get isPersistentStore => true;

  /// Phase-3 wiring gate: the disk store is ALWAYS a persistent write
  /// surface over journal bytes that outlive the process, so every
  /// mutation (`write`, `writeUndo`, `deleteUndo`) refuses with a
  /// named `journalSecretMissing` failure while [journalSecret] is
  /// null. There is no unauthenticated disk write path: a caller that
  /// cannot establish the secret (I/O failure, unsupported platform)
  /// gets a refused write by name, never a silent downgrade to the
  /// legacy unauthenticated behavior. Read paths stay available.
  void _requireSecretForWrite(String path) {
    if (journalSecret == null) {
      throw ProjectFileStoreFailure(
        ProjectFileStoreFailureKind.journalSecretMissing,
        path: path,
      );
    }
  }

  /// Canonical (realpath) root; falls back to the lexical absolute form
  /// when the root does not exist yet (write paths create it).
  Future<String> _canonicalRoot() async {
    final root = Directory(rootDirectory);
    try {
      if (await root.exists()) return await root.resolveSymbolicLinks();
    } on FileSystemException {
      return p.absolute(rootDirectory);
    }
    return p.absolute(rootDirectory);
  }

  /// Validates [path] lexically as a tracked file and returns its
  /// resolved absolute path under the canonical root. Throws a named
  /// [ProjectFileStoreFailure] on any escape attempt.
  Future<String> _resolveTracked(String path) async {
    if (!_isTrackedLexical(path)) {
      throw ProjectFileStoreFailure(
        ProjectFileStoreFailureKind.invalidPath,
        path: path,
      );
    }
    final root = await _canonicalRoot();
    final segments = path.split('/');
    var resolved = p.joinAll([root, ...segments]);
    // Resolve symlinks/junctions on the existing prefix so a linked
    // `.varian` directory cannot smuggle the target outside the root.
    resolved = await _resolveExistingPrefix(resolved);
    if (!_isWithin(root, resolved)) {
      throw ProjectFileStoreFailure(
        ProjectFileStoreFailureKind.invalidPath,
        path: path,
      );
    }
    return resolved;
  }

  Future<String> _resolveExistingPrefix(String absolutePath) async {
    var current = absolutePath;
    // Walk up to the deepest existing ancestor, resolve it, re-append.
    while (true) {
      final type = await FileSystemEntity.type(current, followLinks: false);
      if (type != FileSystemEntityType.notFound) break;
      final parent = p.dirname(current);
      if (parent == current) break;
      current = parent;
    }
    final type = await FileSystemEntity.type(current, followLinks: false);
    if (type == FileSystemEntityType.notFound) return absolutePath;
    final entity = type == FileSystemEntityType.directory
        ? Directory(current)
        : File(current);
    final resolved = await entity.resolveSymbolicLinks();
    if (resolved == absolutePath) return absolutePath;
    final suffix = absolutePath.substring(current.length);
    return p.normalize(
      p.join(
        resolved,
        suffix.startsWith(p.separator)
            ? suffix.substring(p.separator.length)
            : suffix,
      ),
    );
  }

  static bool _isTrackedLexical(String path) {
    if (path.contains('\\') || path.contains(':')) return false;
    if (p.isAbsolute(path)) return false;
    if (path.startsWith('/')) return false;
    final segments = path.split('/');
    if (segments.length != 2 || segments[0] != '.varian') return false;
    if (!trackedKinds.contains(segments[1])) return false;
    if (segments.any((s) => s.isEmpty || s == '.' || s == '..')) return false;
    return true;
  }

  static bool _isWithin(String root, String candidate) {
    final normalizedRoot = p.normalize(root);
    final normalizedCandidate = p.normalize(candidate);
    return p.equals(normalizedCandidate, normalizedRoot) ||
        normalizedCandidate.startsWith('$normalizedRoot${p.separator}');
  }

  /// Journal file path for [journalId], validated + contained (items
  /// 8/20/30). The id must match the generated format — this is the
  /// single funnel every journal sink (write/delete) goes through.
  ///
  /// Item 8/20: the undo directory itself must be symlink-resolved
  /// exactly like tracked paths (`_resolveExistingPrefix`): a
  /// `.varian/.undo` symlink pointing outside the root previously
  /// let writeUndo/deleteUndo escape confinement entirely, because
  /// only the lexical path was checked. The RESOLVED undo dir and
  /// the file's resolved parent must both stay within the canonical
  /// root, and the file must be a direct child of the resolved dir.
  Future<String> _resolveJournal(String journalId) async {
    if (!isValidJournalId(journalId)) {
      throw ProjectFileStoreFailure(
        ProjectFileStoreFailureKind.invalidPath,
        path: journalId,
      );
    }
    final root = await _canonicalRoot();
    final undoDir = p.join(root, '.varian', undoDirectoryName);
    final resolvedUndoDir = await _resolveExistingPrefix(undoDir);
    // The resolved undo dir must stay inside the canonical root. (A
    // legitimate in-root symlink for `.varian` itself resolves under
    // the root and passes; an escape symlink does not.)
    if (!_isWithin(root, resolvedUndoDir)) {
      throw ProjectFileStoreFailure(
        ProjectFileStoreFailureKind.invalidPath,
        path: journalId,
      );
    }
    final file = p.join(resolvedUndoDir, '$journalId.json');
    final resolvedFile = await _resolveExistingPrefix(file);
    if (!_isWithin(resolvedUndoDir, resolvedFile) ||
        p.dirname(p.normalize(resolvedFile)) != p.normalize(resolvedUndoDir)) {
      throw ProjectFileStoreFailure(
        ProjectFileStoreFailureKind.invalidPath,
        path: journalId,
      );
    }
    return file;
  }

  String get _undoDirectoryPath =>
      p.join(rootDirectory, '.varian', undoDirectoryName);

  /// Reads [file] with the byte bound (item 35): stats first, then
  /// streams with a counter and aborts past the cap. Returns null when
  /// the file does not exist.

  @override
  Future<String?> read(String path) async {
    final resolved = await _resolveTracked(path);
    final file = File(resolved);
    try {
      return await _readBoundedBytes(file, path);
    } on FileSystemException {
      return null;
    }
  }

  /// Byte-reading variant of [_readBounded] returning the decoded text;
  /// malformed UTF-8 surfaces as a named [ProjectFileStoreFailure]
  /// (item 36) instead of a raw [FormatException].
  Future<String?> _readBoundedBytes(File file, String displayPath) async {
    if (!await file.exists()) return null;
    final stat = await file.stat();
    if (stat.size > StrictProjectFileLimits.maxFileBytes) {
      throw ProjectFileStoreFailure(
        ProjectFileStoreFailureKind.tooLarge,
        path: displayPath,
      );
    }
    final buffer = BytesBuilder(copy: false);
    var total = 0;
    await for (final chunk in file.openRead()) {
      total += chunk.length;
      if (total > StrictProjectFileLimits.maxFileBytes) {
        throw ProjectFileStoreFailure(
          ProjectFileStoreFailureKind.tooLarge,
          path: displayPath,
        );
      }
      buffer.add(chunk);
    }
    try {
      return utf8.decode(buffer.takeBytes());
    } on FormatException {
      // Invalid UTF-8 is malformed input, not a crash (item 36): the
      // service maps this to the general-failure exit code.
      throw ProjectFileStoreFailure(
        ProjectFileStoreFailureKind.malformedJournal,
        path: displayPath,
      );
    }
  }

  @override
  Future<void> write(String path, String contents) {
    return _serializedWrite(() async {
      // Path validation runs FIRST (a traversal attempt is refused
      // as invalidPath even on a secret-less store); the secret gate
      // then guards the actual mutation (fail-closed naming).
      final resolved = await _resolveTracked(path);
      _requireSecretForWrite(path);
      final file = File(resolved);
      await _atomicWrite(file, contents);
    });
  }

  /// Atomic write (item 21): temp file in the same directory, flush,
  /// then rename over the target. The fingerprint re-verification the
  /// service performs happens under its lock immediately before this
  /// call; the rename here makes the swap itself atomic.
  Future<void> _atomicWrite(File target, String contents) async {
    await target.parent.create(recursive: true);
    final temp = File(
      p.join(
        target.parent.path,
        '.${p.basename(target.path)}.tmp-${DateTime.now().microsecondsSinceEpoch}',
      ),
    );
    await temp.writeAsString(contents, flush: true);
    try {
      await temp.rename(target.path);
    } on FileSystemException {
      // Windows cannot rename over an existing file in some states;
      // fall back to copy+delete within the same directory.
      await temp.copy(target.path);
      await temp.delete();
    }
  }

  Future<void> _serializedWrite(Future<void> Function() operation) {
    final previous = _writeTail;
    final completer = Completer<void>();
    _writeTail = previous.then((_) async {
      try {
        await operation();
        if (!completer.isCompleted) completer.complete();
      } catch (error, stackTrace) {
        if (!completer.isCompleted) completer.completeError(error, stackTrace);
      }
    });
    return completer.future;
  }

  @override
  Future<List<String>> list(String directory) async {
    // Listing is confined to the tracked `.varian` directory itself.
    if (directory != '.varian' && !directory.endsWith('/.varian')) {
      // Accept the legacy absolute-root form used by older callers by
      // reducing it to its relative tail; anything else is refused.
      final normalized = p.normalize(directory);
      if (!normalized.endsWith(p.join('.varian'))) {
        throw ProjectFileStoreFailure(
          ProjectFileStoreFailureKind.invalidPath,
          path: directory,
        );
      }
    }
    final root = await _canonicalRoot();
    final dir = Directory(p.join(root, '.varian'));
    if (!await dir.exists()) return const [];
    final entries = await dir
        .list(followLinks: false)
        .where((entity) => entity is File)
        .map((entity) => '.varian/${p.basename(entity.path)}')
        .toList();
    entries.sort();
    return entries;
  }

  @override
  Future<bool> exists(String path) async =>
      File(await _resolveTracked(path)).exists();

  @override
  Future<void> writeUndo(ProjectFileUndoRecord record) {
    // Phase-3 wiring gate: never mint an unauthenticated journal on
    // disk (see `_requireSecretForWrite`).
    _requireSecretForWrite(record.path);
    // Item 19: a journal record without fingerprintBefore can never
    // be a genuine service-written journal — refuse it at the store
    // boundary too, so no caller can plant an unverifiable journal.
    if (record.fingerprintBefore.isEmpty) {
      throw ProjectFileStoreFailure(
        ProjectFileStoreFailureKind.malformedJournal,
        path: record.path,
      );
    }
    // Wave-final E4: a secret-bearing store stamps the HMAC tag over
    // the canonical record itself — a caller-supplied tag computed
    // under a different secret is always overwritten here.
    final secret = journalSecret;
    final stamped = secret == null
        ? record
        : ProjectFileUndoRecord(
            journalId: record.journalId,
            path: record.path,
            beforeJson: record.beforeJson,
            revisionBefore: record.revisionBefore,
            revisionAfter: record.revisionAfter,
            fingerprintAfter: record.fingerprintAfter,
            fingerprintBefore: record.fingerprintBefore,
            journalMac: computeJournalMac(record, secret),
          );
    return _serializedWrite(() async {
      final filePath = await _resolveJournal(stamped.journalId);
      final file = File(filePath);
      await _atomicWrite(file, encodeUndoRecord(stamped));
    });
  }

  @override
  Future<ProjectFileUndoRecord?> latestUndo(String path) async {
    // Untrusted journal scan (items 9/10/30/35): the id comes from the
    // file name (never the body), malformed/oversized entries are
    // skipped, and selection is by filename order among well-formed
    // names — an attacker-controlled *body* id can never win.
    final undoDir = Directory(_undoDirectoryPath);
    final root = await _canonicalRoot();
    final canonicalUndo = p.join(root, '.varian', undoDirectoryName);
    if (!await undoDir.exists()) return null;
    ProjectFileUndoRecord? latest;
    String? latestName;
    await for (final entity in undoDir.list(followLinks: false)) {
      if (entity is! File) continue;
      final name = p.basename(entity.path);
      if (!name.endsWith('.json')) continue;
      final idFromName = name.substring(0, name.length - '.json'.length);
      if (!isValidJournalId(idFromName)) continue;
      final resolved = await _resolveExistingPrefix(entity.path);
      if (!_isWithin(canonicalUndo, resolved)) continue;
      try {
        final source = await _readBoundedBytes(entity, idFromName);
        if (source == null) continue;
        final decoded = decodeUndoRecord(source);
        if (decoded.path != path) continue;
        // Wave-final E4: a secret-bearing store never surfaces a
        // record whose tag does not verify under its secret — the
        // filename id is substituted BEFORE verification so a body
        // id swap cannot borrow a genuine record's tag.
        final secret = journalSecret;
        final normalized = ProjectFileUndoRecord(
          journalId: idFromName,
          path: decoded.path,
          beforeJson: decoded.beforeJson,
          revisionBefore: decoded.revisionBefore,
          revisionAfter: decoded.revisionAfter,
          fingerprintAfter: decoded.fingerprintAfter,
          fingerprintBefore: decoded.fingerprintBefore,
          journalMac: decoded.journalMac,
        );
        if (secret != null && !verifyJournalMac(normalized, secret)) {
          continue;
        }
        if (latest == null || idFromName.compareTo(latestName!) > 0) {
          latest = normalized;
          latestName = idFromName;
        }
      } on ProjectFileStoreFailure {
        continue; // corrupt/oversized entry: skip, never throw (item 10)
      } on FileSystemException {
        continue;
      } catch (_) {
        // Item 10 belt-and-braces: a hostile journal entry must never
        // throw ANYTHING (Error included) out of latestUndo — skip it.
        continue;
      }
    }
    return latest;
  }

  @override
  Future<void> deleteUndo(String journalId) async {
    _requireSecretForWrite(journalId);
    final file = File(await _resolveJournal(journalId));
    if (await file.exists()) await file.delete();
  }
}
