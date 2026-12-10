import 'dart:async';

import 'package:varian/features/media/preview_failure.dart';

/// Named limits for project scanning (Stacki phase 4B).
///
/// These budgets live on the domain contract — not scattered as magic
/// numbers in widgets or adapters — so the scan stays observable and
/// bounded no matter how large the user's project tree is.
abstract final class ProjectScanLimits {
  /// Maximum directory depth below the scan root.
  static const int maxDepth = 24;

  /// Files larger than this are reported as [ProjectScanWarningKind.tooLarge]
  /// and skipped instead of being read.
  static const int maxFileBytes = 8 * 1024 * 1024;

  /// Maximum number of entries a single scan will enumerate.
  static const int maxEntries = 20000;

  /// Entries per [ProjectScanSlice] event.
  static const int sliceSize = 128;
}

/// Kinds of non-fatal findings during a scan. Warnings are data: the scan
/// keeps going and finishes with a partial result instead of throwing.
enum ProjectScanWarningKind {
  /// An entry could not be read (missing, locked, or vanished mid-scan).
  unreadableEntry,

  /// A file exceeded [ProjectScanLimits.maxFileBytes] and was skipped.
  tooLarge,

  /// An entry sat deeper than [ProjectScanLimits.maxDepth] and was skipped.
  tooDeep,

  /// The OS denied access to an entry (permissions).
  permissionDenied,

  /// The scan enumerated past [ProjectScanLimits.maxEntries]; the
  /// remaining entries were not visited.
  tooManyEntries,
}

enum ProjectScanSeverity { warning, error }

/// A single non-fatal scan finding, carried as data on the event stream.
class ProjectScanWarning {
  final ProjectScanWarningKind kind;

  /// Root-relative path (`/`-separated), or null when not entry-specific.
  final String? path;

  final String message;
  final ProjectScanSeverity severity;

  const ProjectScanWarning({
    required this.kind,
    this.path,
    required this.message,
    this.severity = ProjectScanSeverity.warning,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ProjectScanWarning &&
          other.kind == kind &&
          other.path == path &&
          other.message == message &&
          other.severity == severity;

  @override
  int get hashCode => Object.hash(kind, path, message, severity);

  @override
  String toString() =>
      'ProjectScanWarning(kind: ${kind.name}, path: $path, '
      'severity: ${severity.name}, message: $message)';
}

/// One filesystem entry discovered by a scan. Paths are root-relative and
/// `/`-separated on every platform so ordering is deterministic.
class ProjectScanEntry {
  final String path;
  final bool isDirectory;
  final int sizeBytes;

  const ProjectScanEntry({
    required this.path,
    required this.isDirectory,
    required this.sizeBytes,
  });

  /// Depth below the scan root (1 == directly under the root).
  int get depth => path.isEmpty ? 0 : '/'.allMatches(path).length + 1;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ProjectScanEntry &&
          other.path == path &&
          other.isDirectory == isDirectory &&
          other.sizeBytes == sizeBytes;

  @override
  int get hashCode => Object.hash(path, isDirectory, sizeBytes);

  @override
  String toString() =>
      'ProjectScanEntry(path: $path, isDirectory: $isDirectory, '
      'sizeBytes: $sizeBytes)';
}

/// Events emitted by a project scan. The stream is *yielding*: callers
/// receive slices incrementally and can cancel at any point; cancelling
/// stops the underlying work instead of leaving it running.
sealed class ProjectScanEvent {
  const ProjectScanEvent();
}

/// A deterministically ordered chunk of discovered entries.
class ProjectScanSlice extends ProjectScanEvent {
  final List<ProjectScanEntry> entries;

  ProjectScanSlice(List<ProjectScanEntry> entries)
    : entries = List.unmodifiable(entries);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ProjectScanSlice && _listEquals(other.entries, entries);

  @override
  int get hashCode => Object.hashAll(entries);

  @override
  String toString() => 'ProjectScanSlice(${entries.length} entries)';
}

/// A non-fatal finding. The scan continues after a warning event.
class ProjectScanWarningEvent extends ProjectScanEvent {
  final ProjectScanWarning warning;

  const ProjectScanWarningEvent(this.warning);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ProjectScanWarningEvent && other.warning == warning;

  @override
  int get hashCode => warning.hashCode;

  @override
  String toString() => 'ProjectScanWarningEvent($warning)';
}

/// Terminal event: the scan finished (possibly with warnings and a
/// partial result, which is preserved as data).
class ProjectScanCompleted extends ProjectScanEvent {
  /// Entries actually delivered in slices.
  final int totalEntries;

  final int warningCount;

  /// True when the stream ended because the caller cancelled; no further
  /// events followed. Partial results delivered earlier remain data.
  final bool cancelled;

  const ProjectScanCompleted({
    required this.totalEntries,
    required this.warningCount,
    this.cancelled = false,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ProjectScanCompleted &&
          other.totalEntries == totalEntries &&
          other.warningCount == warningCount &&
          other.cancelled == cancelled;

  @override
  int get hashCode => Object.hash(totalEntries, warningCount, cancelled);

  @override
  String toString() =>
      'ProjectScanCompleted(totalEntries: $totalEntries, '
      'warningCount: $warningCount, cancelled: $cancelled)';
}

/// The platform cannot run scans at all (web). Emitted as data instead of
/// throwing, using the shared phase-4 failure vocabulary.
class ProjectScanUnavailable extends ProjectScanEvent {
  final PreviewFailureKind kind;

  const ProjectScanUnavailable(this.kind);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ProjectScanUnavailable && other.kind == kind;

  @override
  int get hashCode => kind.hashCode;

  @override
  String toString() => 'ProjectScanUnavailable(${kind.name})';
}

bool _listEquals<T>(List<T> a, List<T> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// Raised by a [ProjectScanSource] when one entry cannot be read. The
/// scanner converts it into a [ProjectScanWarningEvent] data event.
class ProjectScanEntryException implements Exception {
  final ProjectScanWarningKind kind;
  final String path;
  final String message;

  const ProjectScanEntryException({
    required this.kind,
    required this.path,
    required this.message,
  });

  @override
  String toString() =>
      'ProjectScanEntryException(${kind.name}, $path: $message)';
}

/// Source of directory entries for a scan. Implementations adapt a real
/// filesystem (`*_io.dart`) or an in-memory fixture; the scanner owns
/// ordering, slice budgets, and warning conversion.
///
/// [listEntries] yields entries one by one. When a single entry fails,
/// implementations throw [ProjectScanEntryException] for that entry and
/// may keep yielding the rest — an `async*` generator cannot both throw
/// for one item and continue, so adapters that need per-entry resilience
/// surface failures through [ProjectScanEntryEvent]-style wrapping: see
/// [ProjectScanEntryOrFailure].
abstract interface class ProjectScanSource {
  Stream<ProjectScanEntryOrFailure> listEntries(String rootPath);
}

/// One item from a [ProjectScanSource]: either a discovered entry or a
/// per-entry failure the scanner turns into a warning.
sealed class ProjectScanEntryOrFailure {
  const ProjectScanEntryOrFailure();
}

class ProjectScanEntryItem extends ProjectScanEntryOrFailure {
  final ProjectScanEntry entry;

  const ProjectScanEntryItem(this.entry);
}

class ProjectScanFailureItem extends ProjectScanEntryOrFailure {
  final ProjectScanEntryException failure;

  const ProjectScanFailureItem(this.failure);
}

/// In-memory [ProjectScanSource] for tests and fixtures.
///
/// Entries are emitted in sorted order; [unreadablePaths] fail with
/// `unreadableEntry` and [deniedPaths] with `permissionDenied`, mimicking
/// real disk failures while the rest of the tree still scans.
class MemoryProjectScanSource implements ProjectScanSource {
  final String _rootPath;
  final List<ProjectScanEntry> _entries;
  final Set<String> _unreadablePaths;
  final Set<String> _deniedPaths;

  // ignore_for_file: prefer_initializing_formals
  const MemoryProjectScanSource._(
    this._rootPath, {
    required List<ProjectScanEntry> entries,
    Set<String> unreadablePaths = const {},
    Set<String> deniedPaths = const {},
  }) : _entries = entries,
       _unreadablePaths = unreadablePaths,
       _deniedPaths = deniedPaths;

  /// Named constructor: `ProjectScanSource.memory(rootPath: ..., entries: ...)`.
  factory MemoryProjectScanSource.memory({
    required String rootPath,
    required List<ProjectScanEntry> entries,
    Set<String> unreadablePaths = const {},
    Set<String> deniedPaths = const {},
  }) => MemoryProjectScanSource._(
    rootPath,
    entries: List.unmodifiable(entries),
    unreadablePaths: Set.unmodifiable(unreadablePaths),
    deniedPaths: Set.unmodifiable(deniedPaths),
  );

  @override
  Stream<ProjectScanEntryOrFailure> listEntries(String rootPath) async* {
    if (rootPath != _rootPath) {
      yield ProjectScanFailureItem(
        ProjectScanEntryException(
          kind: ProjectScanWarningKind.unreadableEntry,
          path: rootPath,
          message: 'Scan root is not available in this source.',
        ),
      );
      return;
    }
    final sorted = [..._entries]..sort((a, b) => a.path.compareTo(b.path));
    for (final entry in sorted) {
      if (_deniedPaths.contains(entry.path)) {
        yield ProjectScanFailureItem(
          ProjectScanEntryException(
            kind: ProjectScanWarningKind.permissionDenied,
            path: entry.path,
            message: 'Access to ${entry.path} was denied.',
          ),
        );
        continue;
      }
      if (_unreadablePaths.contains(entry.path)) {
        yield ProjectScanFailureItem(
          ProjectScanEntryException(
            kind: ProjectScanWarningKind.unreadableEntry,
            path: entry.path,
            message: 'Entry ${entry.path} could not be read.',
          ),
        );
        continue;
      }
      yield ProjectScanEntryItem(entry);
    }
  }
}

/// Convenience so call sites read `ProjectScanSource.memory(...)`.
extension ProjectScanSourceMemoryFactory on ProjectScanSource {
  static MemoryProjectScanSource memory({
    required String rootPath,
    required List<ProjectScanEntry> entries,
    Set<String> unreadablePaths = const {},
    Set<String> deniedPaths = const {},
  }) => MemoryProjectScanSource.memory(
    rootPath: rootPath,
    entries: entries,
    unreadablePaths: unreadablePaths,
    deniedPaths: deniedPaths,
  );
}

/// Yielding project scanner (phase 4B domain contract, item 6).
///
/// Consumes a [ProjectScanSource] incrementally, converts per-entry
/// failures into [ProjectScanWarningEvent] data, applies the named
/// [ProjectScanLimits] **during ingestion**, and re-emits entries in
/// deterministic (sorted) slices. Cancelling the returned stream stops
/// source enumeration promptly and no further events are emitted —
/// partial slices already delivered remain valid data.
///
/// Resource bounds at ingestion (item 6): every item is counted as it
/// arrives. `tooDeep`/`tooLarge` entries are skipped immediately,
/// stored failures/warnings are capped at [ProjectScanLimits.maxEntries],
/// and on the `(maxEntries + 1)`-th admissible entry the scanner stops
/// consuming and breaks out of the `await for` — cancelling the source —
/// after recording a single `tooManyEntries` warning. Memory therefore
/// stays bounded by `maxEntries + 1` buffered entries no matter how
/// large the tree is. (The stop uses a flag checked at the top of the
/// loop, because a `break` inside the ingestion `switch` would only
/// leave the switch, not the loop.)
///
/// Ordering trade-off (explicit): ingestion order is source order, and
/// the budget cut therefore keeps the first `maxEntries` admissible
/// entries in *source* order; the retained entries are then sorted for
/// output. For the IO source (depth-first, siblings sorted) that is
/// deterministic, but which entries survive a truncated scan depends on
/// traversal order — a fully sorted-then-truncated result would require
/// buffering (and paying for) the entire tree first, which is exactly
/// what this bound refuses to do.
class ProjectScanner {
  final ProjectScanSource source;

  /// Cooperative pacing hook between slices (tests use zero). Production
  /// adapters may keep the default; yielding to the event loop between
  /// slices is what keeps the UI responsive on huge trees.
  final Duration sliceDelay;

  const ProjectScanner(this.source, {this.sliceDelay = Duration.zero});

  Stream<ProjectScanEvent> scan(String rootPath) async* {
    final buffer = <ProjectScanEntry>[];
    final failures = <ProjectScanWarning>[];
    var warnings = 0;
    var budgetExhausted = false;

    void recordWarning(ProjectScanWarning warning) {
      warnings++;
      // Stored warnings stay bounded (cap = maxEntries); once full,
      // later warnings still count in warningCount but are not kept.
      if (failures.length < ProjectScanLimits.maxEntries) {
        failures.add(warning);
      }
    }

    // Ingestion with budgets enforced as items arrive (item 6). Depth
    // and size rejects are skipped here — never buffered — and the
    // entry budget stops the loop below, cancelling the source instead
    // of draining the whole tree into memory before checking limits.
    // NOTE: `break` inside the switch would only leave the switch, so
    // the budget path sets a flag and the loop breaks outside it.
    await for (final item in source.listEntries(rootPath)) {
      if (budgetExhausted) break;
      switch (item) {
        case ProjectScanFailureItem(failure: var failure):
          recordWarning(
            ProjectScanWarning(
              kind: failure.kind,
              path: failure.path,
              message: failure.message,
            ),
          );
        case ProjectScanEntryItem(entry: var entry):
          if (entry.depth > ProjectScanLimits.maxDepth) {
            recordWarning(
              ProjectScanWarning(
                kind: ProjectScanWarningKind.tooDeep,
                path: entry.path,
                message:
                    'Entry exceeds the maximum scan depth '
                    '(${ProjectScanLimits.maxDepth}).',
              ),
            );
            continue;
          }
          if (!entry.isDirectory &&
              entry.sizeBytes > ProjectScanLimits.maxFileBytes) {
            recordWarning(
              ProjectScanWarning(
                kind: ProjectScanWarningKind.tooLarge,
                path: entry.path,
                message:
                    'File exceeds the scan size budget '
                    '(${ProjectScanLimits.maxFileBytes} bytes).',
              ),
            );
            continue;
          }
          if (buffer.length >= ProjectScanLimits.maxEntries) {
            budgetExhausted = true;
            recordWarning(
              const ProjectScanWarning(
                kind: ProjectScanWarningKind.tooManyEntries,
                message:
                    'Scan stopped at the maximum entry budget; '
                    'remaining entries were not visited.',
              ),
            );
          } else {
            buffer.add(entry);
          }
      }
    }

    // Retained entries are sorted for deterministic output (see the
    // ordering trade-off above); at most maxEntries of them exist.
    buffer.sort((a, b) => a.path.compareTo(b.path));

    var total = 0;
    var slice = <ProjectScanEntry>[];

    for (final failure in failures) {
      yield ProjectScanWarningEvent(failure);
    }
    if (budgetExhausted &&
        !failures.any((w) => w.kind == ProjectScanWarningKind.tooManyEntries)) {
      // The tooManyEntries warning was counted but fell past the
      // stored-warning cap; still surface it as data.
      yield ProjectScanWarningEvent(
        const ProjectScanWarning(
          kind: ProjectScanWarningKind.tooManyEntries,
          message:
              'Scan stopped at the maximum entry budget; '
              'remaining entries were not visited.',
        ),
      );
    }

    for (final entry in buffer) {
      slice.add(entry);
      if (slice.length >= ProjectScanLimits.sliceSize) {
        yield ProjectScanSlice(slice);
        total += slice.length;
        slice = <ProjectScanEntry>[];
        if (sliceDelay > Duration.zero) {
          await Future<void>.delayed(sliceDelay);
        }
      }
    }
    if (slice.isNotEmpty) {
      yield ProjectScanSlice(slice);
      total += slice.length;
    }
    yield ProjectScanCompleted(totalEntries: total, warningCount: warnings);
  }
}

/// Web/unsupported-platform scan stream: emits exactly one
/// [ProjectScanUnavailable] data event carrying
/// [PreviewFailureKind.unsupportedPlatform]. Never throws.
Stream<ProjectScanEvent> unsupportedProjectScan(String rootPath) =>
    Stream<ProjectScanEvent>.value(
      const ProjectScanUnavailable(PreviewFailureKind.unsupportedPlatform),
    );
