import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:varian/features/canvas/domain/project_scan.dart';
import 'package:varian/features/media/preview_failure.dart';

/// In-memory directory tree shaped like a small Flutter project:
///
/// root/
///   lib/main.dart, lib/app.dart, lib/deep/leaf.dart
///   assets/logo.png, assets/banner.png
///   README.md
ProjectScanSource _fixture() {
  return MemoryProjectScanSource.memory(
    rootPath: '/proj',
    entries: const [
      ProjectScanEntry(path: 'README.md', isDirectory: false, sizeBytes: 120),
      ProjectScanEntry(path: 'assets', isDirectory: true, sizeBytes: 0),
      ProjectScanEntry(
        path: 'assets/banner.png',
        isDirectory: false,
        sizeBytes: 2048,
      ),
      ProjectScanEntry(
        path: 'assets/logo.png',
        isDirectory: false,
        sizeBytes: 1024,
      ),
      ProjectScanEntry(path: 'lib', isDirectory: true, sizeBytes: 0),
      ProjectScanEntry(
        path: 'lib/app.dart',
        isDirectory: false,
        sizeBytes: 4096,
      ),
      ProjectScanEntry(path: 'lib/deep', isDirectory: true, sizeBytes: 0),
      ProjectScanEntry(
        path: 'lib/deep/leaf.dart',
        isDirectory: false,
        sizeBytes: 512,
      ),
      ProjectScanEntry(
        path: 'lib/main.dart',
        isDirectory: false,
        sizeBytes: 8192,
      ),
    ],
  );
}

Future<List<ProjectScanEvent>> _collect(Stream<ProjectScanEvent> stream) =>
    stream.toList();

void main() {
  group('ProjectScanWarning', () {
    test('carries kind, path, message, and severity as data', () {
      const warning = ProjectScanWarning(
        kind: ProjectScanWarningKind.tooLarge,
        path: 'assets/banner.png',
        message: 'File exceeds the scan size budget.',
        severity: ProjectScanSeverity.warning,
      );

      expect(warning.kind, ProjectScanWarningKind.tooLarge);
      expect(warning.path, 'assets/banner.png');
      expect(warning.severity, ProjectScanSeverity.warning);
      expect(warning.toString(), contains('tooLarge'));
    });
  });

  group('named scan limits', () {
    test('limits are public constants on the domain contract', () {
      expect(ProjectScanLimits.maxDepth, greaterThan(0));
      expect(ProjectScanLimits.maxFileBytes, greaterThan(0));
      expect(ProjectScanLimits.maxEntries, greaterThan(0));
      expect(ProjectScanLimits.sliceSize, greaterThan(0));
    });
  });

  group('ProjectScanner over a fake filesystem', () {
    test('emits slices in deterministic order and finishes', () async {
      final events = await _collect(ProjectScanner(_fixture()).scan('/proj'));

      expect(events.last, isA<ProjectScanCompleted>());
      final completed = events.last as ProjectScanCompleted;
      expect(completed.totalEntries, 9);
      expect(completed.warningCount, 0);
      expect(completed.cancelled, isFalse);

      final sliced = events.whereType<ProjectScanSlice>().toList();
      expect(sliced, isNotEmpty);
      final paths = [for (final s in sliced) ...s.entries.map((e) => e.path)];
      expect(paths, [
        'README.md',
        'assets',
        'assets/banner.png',
        'assets/logo.png',
        'lib',
        'lib/app.dart',
        'lib/deep',
        'lib/deep/leaf.dart',
        'lib/main.dart',
      ]);
    });

    test('deterministic order across runs', () async {
      final scanner = ProjectScanner(_fixture());
      final first = await _collect(scanner.scan('/proj'));
      final second = await _collect(scanner.scan('/proj'));

      String describe(List<ProjectScanEvent> events) => events
          .map(
            (e) => switch (e) {
              ProjectScanSlice(entries: var es) =>
                'slice:${es.map((x) => x.path).join(',')}',
              ProjectScanWarningEvent(warning: var w) =>
                'warn:${w.kind.name}:${w.path}',
              ProjectScanCompleted() => 'done',
              ProjectScanUnavailable(kind: var k) => 'unavail:${k.name}',
            },
          )
          .join('|');

      expect(describe(first), describe(second));
    });

    test(
      'a large tree is yielded as more than one slice before completion',
      () async {
        // ~500 entries; slice budget must split this into several events
        // instead of one buffered Future result.
        final entries = <ProjectScanEntry>[
          for (var i = 0; i < 250; i++)
            ProjectScanEntry(
              path: 'src/a${i.toString().padLeft(3, '0')}.dart',
              isDirectory: false,
              sizeBytes: 10,
            ),
          for (var i = 0; i < 250; i++)
            ProjectScanEntry(
              path: 'src/b${i.toString().padLeft(3, '0')}.dart',
              isDirectory: false,
              sizeBytes: 10,
            ),
        ];
        final scanner = ProjectScanner(
          MemoryProjectScanSource.memory(rootPath: '/big', entries: entries),
        );

        final events = await _collect(scanner.scan('/big'));
        final slices = events.whereType<ProjectScanSlice>().toList();

        expect(slices.length, greaterThan(1));
        // Every slice event arrives before the completed event.
        expect(events.indexOf(slices.last), lessThan(events.length - 1));
        expect((events.last as ProjectScanCompleted).totalEntries, 500);
      },
    );

    test(
      'unreadable entries become warnings and the scan still completes',
      () async {
        final source = MemoryProjectScanSource.memory(
          rootPath: '/proj',
          entries: const [
            ProjectScanEntry(path: 'lib', isDirectory: true, sizeBytes: 0),
            ProjectScanEntry(
              path: 'lib/main.dart',
              isDirectory: false,
              sizeBytes: 100,
            ),
          ],
          unreadablePaths: const {'lib/main.dart'},
        );

        final events = await _collect(ProjectScanner(source).scan('/proj'));

        final warnings = events.whereType<ProjectScanWarningEvent>().toList();
        expect(warnings, hasLength(1));
        expect(
          warnings.single.warning.kind,
          ProjectScanWarningKind.unreadableEntry,
        );
        expect(warnings.single.warning.path, 'lib/main.dart');
        expect(events.last, isA<ProjectScanCompleted>());
        final completed = events.last as ProjectScanCompleted;
        // Partial result is kept as data, not thrown away.
        expect(completed.totalEntries, 1);
        expect(completed.warningCount, 1);
      },
    );

    test('entries beyond max depth warn as tooDeep and are skipped', () async {
      final deepPath = 'a/${List.generate(40, (i) => 'd$i').join('/')}';
      final source = MemoryProjectScanSource.memory(
        rootPath: '/proj',
        entries: [
          const ProjectScanEntry(path: 'a', isDirectory: true, sizeBytes: 0),
          ProjectScanEntry(path: deepPath, isDirectory: false, sizeBytes: 1),
        ],
      );

      final events = await _collect(ProjectScanner(source).scan('/proj'));
      final warnings = events.whereType<ProjectScanWarningEvent>().toList();

      expect(
        warnings.map((w) => w.warning.kind),
        contains(ProjectScanWarningKind.tooDeep),
      );
      expect(events.last, isA<ProjectScanCompleted>());
    });

    test(
      'files beyond the size budget warn as tooLarge and are skipped',
      () async {
        final source = MemoryProjectScanSource.memory(
          rootPath: '/proj',
          entries: [
            ProjectScanEntry(
              path: 'assets/huge.bin',
              isDirectory: false,
              sizeBytes: ProjectScanLimits.maxFileBytes + 1,
            ),
          ],
        );

        final events = await _collect(ProjectScanner(source).scan('/proj'));
        final warnings = events.whereType<ProjectScanWarningEvent>().toList();

        expect(warnings, hasLength(1));
        expect(warnings.single.warning.kind, ProjectScanWarningKind.tooLarge);
        expect((events.last as ProjectScanCompleted).totalEntries, 0);
      },
    );

    test(
      'permission-denied entries warn as permissionDenied, not throw',
      () async {
        final source = MemoryProjectScanSource.memory(
          rootPath: '/proj',
          entries: const [
            ProjectScanEntry(path: 'secret', isDirectory: true, sizeBytes: 0),
          ],
          deniedPaths: const {'secret'},
        );

        final events = await _collect(ProjectScanner(source).scan('/proj'));
        final warnings = events.whereType<ProjectScanWarningEvent>().toList();

        expect(
          warnings.single.warning.kind,
          ProjectScanWarningKind.permissionDenied,
        );
        expect(events.last, isA<ProjectScanCompleted>());
      },
    );

    test(
      'cancelling the subscription stops the stream without more events',
      () async {
        // A gated source guarantees the scan is still running when the
        // subscription is cancelled (a fast in-memory fixture would
        // legitimately finish first). Cancellation must win the race.
        final gate = Completer<void>();
        final source = _GatedScanSource(
          entries: _fixtureEntries(),
          gate: gate.future,
        );
        final scanner = ProjectScanner(source);
        final events = <ProjectScanEvent>[];
        final sub = scanner.scan('/proj').listen(events.add);

        await Future<void>.delayed(const Duration(milliseconds: 20));
        unawaited(sub.cancel());
        gate.complete();
        final countAtCancel = events.length;

        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(events.length, countAtCancel);
        expect(events.whereType<ProjectScanCompleted>(), isEmpty);
      },
    );

    test('entry count beyond the budget warns as tooManyEntries', () async {
      final entries = <ProjectScanEntry>[
        for (var i = 0; i < ProjectScanLimits.maxEntries + 5; i++)
          ProjectScanEntry(
            path: 'f${i.toString().padLeft(6, '0')}.txt',
            isDirectory: false,
            sizeBytes: 1,
          ),
      ];
      final source = MemoryProjectScanSource.memory(
        rootPath: '/proj',
        entries: entries,
      );

      final events = await _collect(ProjectScanner(source).scan('/proj'));
      final warnings = events.whereType<ProjectScanWarningEvent>().toList();

      expect(
        warnings.map((w) => w.warning.kind),
        contains(ProjectScanWarningKind.tooManyEntries),
      );
      final completed = events.last as ProjectScanCompleted;
      expect(completed.totalEntries, ProjectScanLimits.maxEntries);
    });

    test('unbounded source is cancelled at ingestion budget, '
        'without collecting the whole tree (item 6)', () async {
      final source = _CountingUnboundedSource();

      final events = await _collect(ProjectScanner(source).scan('/proj'));
      final completed = events.last as ProjectScanCompleted;
      final warnings = events.whereType<ProjectScanWarningEvent>().toList();

      // Budget enforced during ingestion: the source was cancelled,
      // not drained. A collect-then-check implementation would have
      // consumed the entire (here: 1e9-entry) stream before stopping.
      expect(completed.totalEntries, ProjectScanLimits.maxEntries);
      expect(
        warnings.map((w) => w.warning.kind),
        contains(ProjectScanWarningKind.tooManyEntries),
      );
      expect(
        source.yielded,
        // +2: the budget-tripping item itself, plus the one extra item
        // the flag-based loop exit consumes before cancelling (the
        // structural minimum for an async* source — cf. the bounded
        // buffer of maxEntries+1 in the scanner docs, plus this
        // loop-exit item). A draining implementation would report
        // ~1e9 here instead.
        lessThanOrEqualTo(ProjectScanLimits.maxEntries + 2),
        reason: 'source kept enumerating past the ingestion budget',
      );
      expect(
        source.consumedFully,
        isFalse,
        reason: 'source must be cancelled, not fully collected',
      );
    });

    test('stored warnings are capped during ingestion (item 6)', () async {
      final source = _ManyFailuresSource(
        count: ProjectScanLimits.maxEntries * 3,
      );

      final events = await _collect(ProjectScanner(source).scan('/proj'));
      final warningEvents = events
          .whereType<ProjectScanWarningEvent>()
          .toList();
      final completed = events.last as ProjectScanCompleted;

      expect(
        warningEvents.length,
        lessThanOrEqualTo(ProjectScanLimits.maxEntries),
        reason: 'warning buffer must stay bounded',
      );
      // warningCount counts every warning seen during ingestion; only
      // the stored/emitted list is capped.
      expect(completed.warningCount, ProjectScanLimits.maxEntries * 3);
      expect(completed.totalEntries, 0);
    });
  });

  group('unsupported platform (web stub contract)', () {
    test('scan emits unsupportedPlatform as data, never throws', () async {
      final events = await _collect(unsupportedProjectScan('/proj'));

      expect(events, hasLength(1));
      final event = events.single;
      expect(event, isA<ProjectScanUnavailable>());
      expect(
        (event as ProjectScanUnavailable).kind,
        PreviewFailureKind.unsupportedPlatform,
      );
    });
  });
}

/// Shared fixture entries (same tree as [_fixture]).
List<ProjectScanEntry> _fixtureEntries() => const [
  ProjectScanEntry(path: 'README.md', isDirectory: false, sizeBytes: 120),
  ProjectScanEntry(path: 'assets', isDirectory: true, sizeBytes: 0),
  ProjectScanEntry(path: 'lib', isDirectory: true, sizeBytes: 0),
  ProjectScanEntry(path: 'lib/main.dart', isDirectory: false, sizeBytes: 8192),
];

/// Source that suspends mid-iteration until [gate] completes, so a test
/// can cancel the subscription while a scan is genuinely in flight.
class _GatedScanSource implements ProjectScanSource {
  final List<ProjectScanEntry> entries;
  final Future<void> gate;

  const _GatedScanSource({required this.entries, required this.gate});

  @override
  Stream<ProjectScanEntryOrFailure> listEntries(String rootPath) async* {
    for (final entry in entries) {
      await gate;
      yield ProjectScanEntryItem(entry);
    }
  }
}

/// Source that would yield an effectively unbounded stream. Records how
/// many items it actually produced and whether the consumer drained it
/// to the end, so the ingestion-budget test can prove cancellation.
class _CountingUnboundedSource implements ProjectScanSource {
  int yielded = 0;
  bool consumedFully = false;

  @override
  Stream<ProjectScanEntryOrFailure> listEntries(String rootPath) async* {
    for (var i = 0; i < 1000000000; i++) {
      yielded++;
      yield ProjectScanEntryItem(
        ProjectScanEntry(
          path: 'f${i.toString().padLeft(10, '0')}.txt',
          isDirectory: false,
          sizeBytes: 1,
        ),
      );
    }
    consumedFully = true;
  }
}

/// Source that yields only per-entry failures, to prove the stored
/// warning list stays bounded during ingestion.
class _ManyFailuresSource implements ProjectScanSource {
  final int count;

  const _ManyFailuresSource({required this.count});

  @override
  Stream<ProjectScanEntryOrFailure> listEntries(String rootPath) async* {
    for (var i = 0; i < count; i++) {
      yield ProjectScanFailureItem(
        ProjectScanEntryException(
          kind: ProjectScanWarningKind.unreadableEntry,
          path: 'f$i.txt',
          message: 'Entry f$i.txt could not be read.',
        ),
      );
    }
  }
}
