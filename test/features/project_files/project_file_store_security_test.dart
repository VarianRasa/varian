import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:varian/features/project_files/data/project_file_store.dart';
import 'package:varian/features/project_files/data/project_file_store_io.dart';

Map<String, dynamic> projectDoc({int revision = 1, String name = 'Demo'}) => {
  'schemaVersion': 1,
  'scope': 'project',
  'subjectId': 'proj-1',
  'revision': revision,
  'updatedAt': '2026-12-10T00:00:00.000Z',
  'value': {'name': name, 'settings': <String, dynamic>{}},
  'extensions': <String, dynamic>{},
};

void main() {
  group('store security regression (items 8-10, 20, 30, 35)', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('varian_store_sec_');
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('item8/30: writeUndo rejects traversal journalId', () async {
      final store = IoProjectFileStore(tempDir.path);
      ProjectFileUndoRecord evil(String id) => ProjectFileUndoRecord(
        journalId: id,
        path: '.varian/project.json',
        beforeJson: '{}',
        revisionBefore: 1,
        revisionAfter: 2,
        fingerprintAfter: 'fp',
      );
      for (final bad in [
        '../escape',
        '..\\escape',
        'journal-../../escape',
        '/abs',
        '',
        'no-prefix',
        'journal-',
      ]) {
        Object? error;
        try {
          await store.writeUndo(evil(bad));
        } catch (e) {
          error = e;
        }
        expect(error, isA<ProjectFileStoreFailure>(), reason: 'id=$bad');
      }
      // Nothing escaped the undo dir.
      expect(File(p.join(tempDir.path, 'escape.json')).existsSync(), isFalse);
    });

    test(
      'item8/30: deleteUndo rejects traversal journalId, deletes nothing',
      () async {
        final store = IoProjectFileStore(tempDir.path);
        final victim = File(p.join(tempDir.path, '.varian', 'project.json'));
        await victim.create(recursive: true);
        await victim.writeAsString('victim');
        Object? error;
        try {
          await store.deleteUndo('../project');
        } catch (e) {
          error = e;
        }
        expect(error, isA<ProjectFileStoreFailure>());
        expect(await victim.readAsString(), 'victim');
      },
    );

    test(
      'item9/10: malformed journal entries are skipped, latest valid wins',
      () async {
        final store = IoProjectFileStore(tempDir.path);
        final undoDir = Directory(p.join(tempDir.path, '.varian', '.undo'));
        await undoDir.create(recursive: true);
        // Corrupt entry with a huge id that would win lexicographically.
        await File(p.join(undoDir.path, 'journal-9999.json')).writeAsString(
          '{"journalId":42,"path":".varian/project.json",'
          '"revisionBefore":"NaN"}',
        );
        await File(p.join(undoDir.path, 'journal-0001.json')).writeAsString(
          encodeUndoRecord(
            const ProjectFileUndoRecord(
              journalId: 'journal-0001',
              path: '.varian/project.json',
              beforeJson: '{}',
              revisionBefore: 1,
              revisionAfter: 2,
              fingerprintAfter: 'fp',
            ),
          ),
        );
        final latest = await store.latestUndo('.varian/project.json');
        expect(latest?.journalId, 'journal-0001');
      },
    );

    test(
      'item10: non-JSON journal file does not throw out of latestUndo',
      () async {
        final store = IoProjectFileStore(tempDir.path);
        final undoDir = Directory(p.join(tempDir.path, '.varian', '.undo'));
        await undoDir.create(recursive: true);
        await File(
          p.join(undoDir.path, 'journal-garbage.json'),
        ).writeAsString('not json at all');
        expect(await store.latestUndo('.varian/project.json'), isNull);
      },
    );

    test('item10: decodeUndoRecord is defensive on wrong types', () {
      expect(
        () => decodeUndoRecord('{"revisionBefore":"NaN"}'),
        throwsA(isA<ProjectFileStoreFailure>()),
      );
      expect(
        () => decodeUndoRecord('[1,2]'),
        throwsA(isA<ProjectFileStoreFailure>()),
      );
      expect(
        () => decodeUndoRecord('not json'),
        throwsA(isA<ProjectFileStoreFailure>()),
      );
    });

    test('item35: oversized tracked file -> named tooLarge on read', () async {
      final store = IoProjectFileStore(tempDir.path);
      final file = File(p.join(tempDir.path, '.varian', 'project.json'));
      await file.create(recursive: true);
      await file.writeAsString('x' * (1024 * 1024 + 1));
      Object? error;
      try {
        await store.read('.varian/project.json');
      } catch (e) {
        error = e;
      }
      expect(error, isA<ProjectFileStoreFailure>());
      expect(
        (error as ProjectFileStoreFailure).kind,
        ProjectFileStoreFailureKind.tooLarge,
      );
    });

    test('item35: oversized journal file skipped by latestUndo', () async {
      final store = IoProjectFileStore(tempDir.path);
      final undoDir = Directory(p.join(tempDir.path, '.varian', '.undo'));
      await undoDir.create(recursive: true);
      await File(
        p.join(undoDir.path, 'journal-big.json'),
      ).writeAsString('x' * (1024 * 1024 + 1));
      expect(await store.latestUndo('.varian/project.json'), isNull);
    });

    test('item20: store rejects absolute and rooted paths', () async {
      final store = IoProjectFileStore(tempDir.path);
      for (final bad in [
        '/etc/passwd',
        r'C:\Windows\win.ini',
        r'\\server\share\file.json',
      ]) {
        Object? error;
        try {
          await store.read(bad);
        } catch (e) {
          error = e;
        }
        expect(error, isA<ProjectFileStoreFailure>(), reason: bad);
      }
    });

    test('item9: journalId is derived from filename, not JSON body', () async {
      final store = IoProjectFileStore(tempDir.path);
      final undoDir = Directory(p.join(tempDir.path, '.varian', '.undo'));
      await undoDir.create(recursive: true);
      // Body claims a traversal id; filename is well-formed.
      await File(p.join(undoDir.path, 'journal-0007.json')).writeAsString(
        '{"journalId":"../evil","path":".varian/project.json",'
        '"beforeJson":"{}","revisionBefore":1,"revisionAfter":2,'
        '"fingerprintAfter":"fp"}',
      );
      final latest = await store.latestUndo('.varian/project.json');
      // Either skipped as untrusted, or id normalized to the filename.
      expect(latest == null || latest.journalId == 'journal-0007', isTrue);
    });

    test(
      'memory store: decode defensive path also applies via round-trip',
      () async {
        final store = MemoryProjectFileStore();
        const record = ProjectFileUndoRecord(
          journalId: 'journal-0001',
          path: '.varian/project.json',
          beforeJson: '{}',
          revisionBefore: 1,
          revisionAfter: 2,
          fingerprintAfter: 'fp',
          // Item 19: writeUndo now refused records without it.
          fingerprintBefore: 'fbg',
        );
        await store.writeUndo(record);
        expect(
          (await store.latestUndo('.varian/project.json'))?.journalId,
          'journal-0001',
        );
        await store.deleteUndo('journal-0001');
        expect(await store.latestUndo('.varian/project.json'), isNull);
      },
    );

    test(
      'item8/20: .undo symlink escaping root -> write/delete refused',
      () async {
        // Symlink creation needs privilege (or Developer Mode) on
        // Windows; where the platform refuses, skip instead of
        // failing the suite — the gate is native-resolution based.
        final store = IoProjectFileStore(tempDir.path);
        final outside = await Directory.systemTemp.createTemp(
          'varian_outside_',
        );
        addTearDown(() async {
          if (await outside.exists()) {
            await outside.delete(recursive: true);
          }
        });
        final varianDir = Directory(p.join(tempDir.path, '.varian'));
        await varianDir.create(recursive: true);
        bool linkCreated = false;
        try {
          await Link(p.join(varianDir.path, '.undo')).create(outside.path);
          linkCreated = true;
        } on FileSystemException {
          linkCreated = false;
        }
        if (!linkCreated) return; // platform without symlink privilege
        final record = ProjectFileUndoRecord(
          journalId: 'journal-0001',
          path: '.varian/project.json',
          beforeJson: '{}',
          revisionBefore: 1,
          revisionAfter: 2,
          fingerprintAfter: 'fp',
          fingerprintBefore: 'fb',
        );
        Object? writeError;
        try {
          await store.writeUndo(record);
        } catch (e) {
          writeError = e;
        }
        expect(writeError, isA<ProjectFileStoreFailure>());
        expect(
          File(p.join(outside.path, 'journal-0001.json')).existsSync(),
          isFalse,
        );
        Object? deleteError;
        try {
          await store.deleteUndo('journal-0001');
        } catch (e) {
          deleteError = e;
        }
        expect(deleteError, isA<ProjectFileStoreFailure>());
      },
    );

    test(
      'item10: journal with revisionBefore=1e999 skipped, latestUndo no throw',
      () async {
        final store = IoProjectFileStore(tempDir.path);
        final undoDir = Directory(p.join(tempDir.path, '.varian', '.undo'));
        await undoDir.create(recursive: true);
        await File(p.join(undoDir.path, 'journal-9999.json')).writeAsString(
          '{"journalId":"journal-9999","path":".varian/project.json",'
          '"beforeJson":"{}","revisionBefore":1e999,"revisionAfter":2,'
          '"fingerprintAfter":"fp","fingerprintBefore":"fb"}',
        );
        await File(p.join(undoDir.path, 'journal-0001.json')).writeAsString(
          encodeUndoRecord(
            const ProjectFileUndoRecord(
              journalId: 'journal-0001',
              path: '.varian/project.json',
              beforeJson: '{}',
              revisionBefore: 1,
              revisionAfter: 2,
              fingerprintAfter: 'fp',
              fingerprintBefore: 'fbg',
            ),
          ),
        );
        final latest = await store.latestUndo('.varian/project.json');
        expect(latest?.journalId, 'journal-0001');
      },
    );

    test('projectDoc fixture is valid (sanity for this suite)', () {
      expect(jsonEncode(projectDoc()), contains('proj-1'));
    });
  });
}
