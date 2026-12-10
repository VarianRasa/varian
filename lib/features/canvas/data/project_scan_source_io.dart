import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:varian/features/canvas/domain/project_scan.dart';

/// Real-filesystem [ProjectScanSource] for desktop platforms (phase 4B
/// task 5). Selected by the conditional export in
/// `project_scan_source.dart` — never imported unconditionally, so the
/// web build never sees `dart:io`.
///
/// Per-entry failures (vanished files, permission errors, broken links)
/// are yielded as [ProjectScanFailureItem] data; the walk always
/// continues with the remaining siblings. Directory listing is
/// depth-first with siblings visited in sorted order, but the scanner
/// re-sorts anyway, so output order does not depend on the OS.
class IoProjectScanSource implements ProjectScanSource {
  const IoProjectScanSource();

  @override
  Stream<ProjectScanEntryOrFailure> listEntries(String rootPath) async* {
    final root = Directory(rootPath);
    if (!await root.exists()) {
      yield ProjectScanFailureItem(
        ProjectScanEntryException(
          kind: ProjectScanWarningKind.unreadableEntry,
          path: rootPath,
          message: 'Scan root does not exist or is not readable.',
        ),
      );
      return;
    }
    yield* _walk(root, rootPath);
  }

  Stream<ProjectScanEntryOrFailure> _walk(
    Directory dir,
    String rootPath,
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
        if (entity is Directory) {
          yield ProjectScanEntryItem(
            ProjectScanEntry(path: relative, isDirectory: true, sizeBytes: 0),
          );
          yield* _walk(entity, rootPath);
        } else if (entity is File) {
          int size = 0;
          try {
            size = await entity.length();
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
          // Links and special files: listed but never followed, so a
          // symlink cycle cannot loop the walk.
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
