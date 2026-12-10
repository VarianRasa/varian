import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:varian/features/canvas/data/project_scan_source.dart';
import 'package:varian/features/canvas/domain/project_scan.dart';

void main() {
  group('IoProjectScanSource over a real temp tree', () {
    late Directory root;

    setUp(() async {
      root = await Directory.systemTemp.createTemp('varian_scan_test_');
      await Directory(p.join(root.path, 'lib', 'deep')).create(recursive: true);
      await Directory(p.join(root.path, 'assets')).create();
      await File(p.join(root.path, 'README.md')).writeAsString('# Fixture');
      await File(
        p.join(root.path, 'lib', 'main.dart'),
      ).writeAsString('void main() {}');
      await File(
        p.join(root.path, 'lib', 'deep', 'leaf.dart'),
      ).writeAsString('leaf');
      await File(
        p.join(root.path, 'assets', 'logo.png'),
      ).writeAsBytes([1, 2, 3]);
    });

    tearDown(() async {
      if (await root.exists()) await root.delete(recursive: true);
    });

    test('scans the tree into deterministic slices', () async {
      final scanner = ProjectScanner(createProjectScanSource());
      final events = await scanner.scan(root.path).toList();

      expect(events.last, isA<ProjectScanCompleted>());
      final completed = events.last as ProjectScanCompleted;
      expect(completed.warningCount, 0);
      expect(completed.totalEntries, 7);

      final slices = events.whereType<ProjectScanSlice>().toList();
      final paths = [for (final s in slices) ...s.entries.map((e) => e.path)];
      expect(paths, [
        'README.md',
        'assets',
        'assets/logo.png',
        'lib',
        'lib/deep',
        'lib/deep/leaf.dart',
        'lib/main.dart',
      ]);
      // Sizes come from the real filesystem.
      final readme = slices
          .expand((s) => s.entries)
          .firstWhere((e) => e.path == 'README.md');
      expect(readme.sizeBytes, greaterThan(0));
      expect(readme.isDirectory, isFalse);
    });

    test('missing root completes with a warning, never throws', () async {
      final scanner = ProjectScanner(createProjectScanSource());
      final events = await scanner
          .scan(p.join(root.path, 'does-not-exist'))
          .toList();

      final warnings = events.whereType<ProjectScanWarningEvent>().toList();
      expect(warnings, hasLength(1));
      expect(
        warnings.single.warning.kind,
        ProjectScanWarningKind.unreadableEntry,
      );
      expect(events.last, isA<ProjectScanCompleted>());
    });

    test('result does not depend on enumeration order across runs', () async {
      final scanner = ProjectScanner(createProjectScanSource());
      Future<List<String>> pathsOf() async {
        final events = await scanner.scan(root.path).toList();
        return [
          for (final e in events.whereType<ProjectScanSlice>())
            ...e.entries.map((x) => x.path),
        ];
      }

      expect(await pathsOf(), await pathsOf());
    });

    test(
      'symlink/junction to outside root is a leaf, never followed (item 7)',
      () async {
        // Target lives OUTSIDE the scan root; following the link would
        // leak its contents into the scan (information disclosure).
        final outside = await Directory.systemTemp.createTemp(
          'varian_scan_outside_',
        );
        addTearDown(() async {
          if (await outside.exists()) await outside.delete(recursive: true);
        });
        await File(
          p.join(outside.path, 'secret.txt'),
        ).writeAsString('outside-the-root');

        // Link.create auto-detects file vs directory on most platforms
        // (and creates a junction-equivalent for directories on
        // Windows). Some hosts deny link creation (privilege/developer
        // mode); then this test skips instead of failing spuriously.
        var linkCreated = false;
        try {
          await Link(p.join(root.path, 'escape')).create(outside.path);
          linkCreated = true;
        } on FileSystemException {
          // Fall through to the skip below.
        }
        if (!linkCreated) {
          markTestSkipped(
            'Cannot create a directory symlink/junction on this host.',
          );
          return;
        }

        final scanner = ProjectScanner(createProjectScanSource());
        final events = await scanner.scan(root.path).toList();
        final paths = [
          for (final e in events.whereType<ProjectScanSlice>())
            ...e.entries.map((x) => x.path),
        ];

        // The link itself is listed as a leaf entry...
        expect(paths, contains('escape'));
        // ...but nothing from the outside target appears as scan
        // content under it.
        expect(
          paths.where((path) => path.startsWith('escape/')),
          isEmpty,
          reason: 'symlink target contents leaked into the scan: $paths',
        );
        expect(paths, isNot(contains('escape/secret.txt')));
      },
    );
  });
}
