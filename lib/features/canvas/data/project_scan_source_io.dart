import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:varian/features/canvas/domain/project_scan.dart';

/// Real-filesystem [ProjectScanSource] for desktop platforms (phase 4B
/// task 5, hardened in phase 4 item 7). Selected by the conditional
/// export in `project_scan_source.dart` — never imported
/// unconditionally, so the web build never sees `dart:io`.
///
/// Symlink/junction escape (item 7): every child is dispatched by
/// [FileSystemEntity.typeSync] with `followLinks: false`, NEVER by
/// `entity is Directory/File` (which follows links):
/// * `directory` → yielded, then recursed into ONLY after its
///   [Directory.resolveSymbolicLinks] result is asserted inside the
///   resolved scan root (`isWithin`);
/// * `file` → stat'ed (`length`) and yielded;
/// * `link` (and anything else: sockets, fifos, ...) → yielded as a
///   leaf entry and NEVER recursed into or stat'ed, so a link to
///   outside the root (or a link cycle) cannot leak outside content
///   into the scan.
///
/// Per-entry failures (vanished files, permission errors, broken
/// links) are yielded as [ProjectScanFailureItem] data; the walk
/// always continues with the remaining siblings. Directory listing is
/// depth-first with siblings visited in sorted order; the scanner owns
/// final ordering and budgets.
class IoProjectScanSource implements ProjectScanSource {
  const IoProjectScanSource();

  @override
  Stream<ProjectScanEntryOrFailure> listEntries(String rootPath) async* {
    String resolvedRoot;
    try {
      resolvedRoot = await Directory(rootPath).resolveSymbolicLinks();
    } on FileSystemException catch (error) {
      yield ProjectScanFailureItem(
        ProjectScanEntryException(
          kind: ProjectScanWarningKind.unreadableEntry,
          path: rootPath,
          message: error.message,
        ),
      );
      return;
    }
    if (!await Directory(resolvedRoot).exists()) {
      yield ProjectScanFailureItem(
        ProjectScanEntryException(
          kind: ProjectScanWarningKind.unreadableEntry,
          path: rootPath,
          message: 'Scan root does not exist or is not readable.',
        ),
      );
      return;
    }
    yield* _walk(Directory(resolvedRoot), rootPath, resolvedRoot);
  }

  Stream<ProjectScanEntryOrFailure> _walk(
    Directory dir,
    String rootPath,
    String resolvedRoot,
  ) async* {
    List<FileSystemEntity> children;
    try {
      children = await dir.list(followLinks: false).toList();
    } on FileSystemException catch (error) {
      yield ProjectScanFailureItem(
        ProjectScanEntryException(
          kind: ProjectScanWarningKind.permissionDenied,
          path: _relative(dir.path, rootPath),
          message: error.message,
        ),
      );
      return;
    }
    children.sort((a, b) => a.path.compareTo(b.path));

    for (final entity in children) {
      final relative = _relative(entity.path, rootPath).replaceAll(r'\', '/');
      if (relative.isEmpty) continue;
      try {
        // Dispatch by type WITHOUT following links (item 7). `entity
        // is Directory` would happily follow a junction/symlink out
        // of the root; typeSync(followLinks: false) cannot.
        final type = FileSystemEntity.typeSync(entity.path, followLinks: false);
        if (type == FileSystemEntityType.directory) {
          yield ProjectScanEntryItem(
            ProjectScanEntry(path: relative, isDirectory: true, sizeBytes: 0),
          );
          // Defense in depth: recurse only inside the resolved root.
          final resolved = await entity.resolveSymbolicLinks();
          if (!p.isWithin(resolvedRoot, resolved) && resolved != resolvedRoot) {
            continue;
          }
          yield* _walk(Directory(resolved), rootPath, resolvedRoot);
        } else if (type == FileSystemEntityType.file) {
          int size = 0;
          try {
            size = await File(entity.path).length();
          } on FileSystemException catch (error) {
            yield ProjectScanFailureItem(
              ProjectScanEntryException(
                kind: ProjectScanWarningKind.unreadableEntry,
                path: relative,
                message: error.message,
              ),
            );
            continue;
          }
          yield ProjectScanEntryItem(
            ProjectScanEntry(
              path: relative,
              isDirectory: false,
              sizeBytes: size,
            ),
          );
        } else {
          // Link or special file: listed as a leaf, never followed,
          // never stat'ed — so outside content and cycles stay out.
          yield ProjectScanEntryItem(
            ProjectScanEntry(path: relative, isDirectory: false, sizeBytes: 0),
          );
        }
      } on FileSystemException catch (error) {
        yield ProjectScanFailureItem(
          ProjectScanEntryException(
            kind: ProjectScanWarningKind.unreadableEntry,
            path: relative,
            message: error.message,
          ),
        );
      }
    }
  }

  String _relative(String path, String rootPath) {
    final rel = p.relative(path, from: rootPath);
    return rel == '.' ? '' : rel;
  }
}

/// Creates the platform-appropriate scan source: the io walker on
/// desktop, an unsupported stub on web (see `project_scan_source_stub.dart`).
ProjectScanSource createProjectScanSource() => const IoProjectScanSource();
