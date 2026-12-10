import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:varian/features/project_files/data/project_file_store.dart';
import 'package:varian/features/project_files/data/project_file_store_io.dart';
import 'package:varian/features/project_files/data/project_file_store_stub.dart';

void main() {
  group('MemoryProjectFileStore', () {
    test('read/write/exists/list round-trip', () async {
      final store = MemoryProjectFileStore();
      expect(await store.read('.varian/project.json'), isNull);
      expect(await store.exists('.varian/project.json'), isFalse);
      await store.write('.varian/project.json', '{"a":1}');
      await store.write('.varian/roles.json', '{"b":2}');
      // Journal files under `.varian/.undo/` are addressed ONLY through
      // writeUndo (items 8/20/30) — a raw write there is an untracked
      // path and is refused by name.
      expect(
        () => store.write('.varian/.undo/j.json', '{}'),
        throwsA(isA<ProjectFileStoreFailure>()),
      );
      expect(await store.read('.varian/project.json'), '{"a":1}');
      expect(await store.exists('.varian/project.json'), isTrue);
      final listed = await store.list('.varian');
      expect(listed, ['.varian/project.json', '.varian/roles.json']);
    });

    test('undo journal round-trip and latest-wins', () async {
      final store = MemoryProjectFileStore();
      ProjectFileUndoRecord record(String id, int after) =>
          ProjectFileUndoRecord(
            journalId: id,
            path: '.varian/project.json',
            beforeJson: '{"revision":1}',
            revisionBefore: 1,
            revisionAfter: after,
            fingerprintAfter: 'fp$after',
            // Item 19: writeUndo refuses records without it.
            fingerprintBefore: 'fbg$after',
          );
      await store.writeUndo(record('journal-001', 2));
      await store.writeUndo(record('journal-002', 3));
      final latest = await store.latestUndo('.varian/project.json');
      expect(latest?.journalId, 'journal-002');
      expect(latest?.revisionAfter, 3);
      await store.deleteUndo('journal-002');
      expect(
        (await store.latestUndo('.varian/project.json'))?.journalId,
        'journal-001',
      );
      expect(await store.latestUndo('.varian/roles.json'), isNull);
    });

    test('untracked path is refused by name (item 20)', () async {
      final store = MemoryProjectFileStore();
      Object? error;
      try {
        await store.read('../escape.json');
      } catch (e) {
        error = e;
      }
      expect(error, isA<ProjectFileStoreFailure>());
      expect(
        (error as ProjectFileStoreFailure).kind,
        ProjectFileStoreFailureKind.invalidPath,
      );
    });

    test('undo record encodes and decodes losslessly', () {
      const record = ProjectFileUndoRecord(
        journalId: 'journal-007',
        path: '.varian/project.json',
        beforeJson: '{"revision":4}',
        revisionBefore: 4,
        revisionAfter: 5,
        fingerprintAfter: 'abc123',
      );
      final decoded = decodeUndoRecord(encodeUndoRecord(record));
      expect(decoded.journalId, record.journalId);
      expect(decoded.beforeJson, record.beforeJson);
      expect(decoded.revisionBefore, 4);
      expect(decoded.revisionAfter, 5);
      expect(decoded.fingerprintAfter, 'abc123');
    });
  });

  group('UnsupportedProjectFileStore (web stub)', () {
    test('every operation rejects unsupportedPlatform by name', () async {
      const store = UnsupportedProjectFileStore();
      Future<Object?> capture(Future<dynamic> Function() run) async {
        try {
          await run();
          return null;
        } catch (error) {
          return error;
        }
      }

      final read = await capture(() => store.read('.varian/project.json'));
      expect(read, isA<ProjectFileStoreFailure>());
      expect(
        (read as ProjectFileStoreFailure).kind,
        ProjectFileStoreFailureKind.unsupportedPlatform,
      );
      expect(
        await capture(() => store.write('.varian/project.json', '{}')),
        isA<ProjectFileStoreFailure>(),
      );
      expect(
        await capture(() => store.latestUndo('.varian/project.json')),
        isA<ProjectFileStoreFailure>(),
      );
    });
  });

  group('IoProjectFileStore', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('varian_store_');
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('write/read/list and journal under .varian/.undo', () async {
      // Phase-3 wiring gate: the disk store refuses mutations
      // without a journal secret (fail-closed), so this store test
      // runs with an explicit fixture secret.
      final store = IoProjectFileStore(
        tempDir.path,
        journalSecret: 'store-test-secret-0123456789abcdef01',
      );
      await store.write('.varian/project.json', '{"revision":1}');
      expect(await store.read('.varian/project.json'), '{"revision":1}');
      final listed = await store.list(p.join(tempDir.path, '.varian'));
      expect(listed, ['.varian/project.json']);

      const record = ProjectFileUndoRecord(
        journalId: 'journal-001',
        path: '.varian/project.json',
        beforeJson: '{"revision":1}',
        revisionBefore: 1,
        revisionAfter: 2,
        fingerprintAfter: 'fp',
        fingerprintBefore: 'fbg',
      );
      await store.writeUndo(record);
      final journalFile = File(
        p.join(tempDir.path, '.varian', '.undo', 'journal-001.json'),
      );
      expect(await journalFile.exists(), isTrue);
      final latest = await store.latestUndo('.varian/project.json');
      expect(latest?.journalId, 'journal-001');
      await store.deleteUndo('journal-001');
      expect(await journalFile.exists(), isFalse);
    });

    test('path traversal outside root is rejected by name', () async {
      final store = IoProjectFileStore(tempDir.path);
      Object? error;
      try {
        await store.write('../escape.json', '{}');
      } catch (e) {
        error = e;
      }
      expect(error, isA<ProjectFileStoreFailure>());
      expect(
        (error as ProjectFileStoreFailure).kind,
        ProjectFileStoreFailureKind.invalidPath,
      );
      expect(
        File(p.join(tempDir.path, '..', 'escape.json')).existsSync(),
        isFalse,
      );
    });
  });
}
