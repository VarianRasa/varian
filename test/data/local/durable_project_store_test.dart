import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/document.dart';
import 'package:varian/data/local/durable/durable_project_store.dart';

void main() {
  late Directory tempDirectory;
  late String databasePath;

  setUp(() async {
    tempDirectory = await Directory.systemTemp.createTemp('varian-durable-');
    databasePath =
        '${tempDirectory.path}${Platform.pathSeparator}runtime.sqlite';
  });

  tearDown(() async {
    if (await tempDirectory.exists()) {
      await tempDirectory.delete(recursive: true);
    }
  });

  Future<DurableProjectStore> openStore() async {
    final database = ProjectDurableDatabase(NativeDatabase(File(databasePath)));
    final store = DurableProjectStore(database: database);
    await store.ready;
    return store;
  }

  test(
    'document survives store recreation on the durable SQLite backend',
    () async {
      final first = await openStore();
      addTearDown(first.close);
      final document = jsonEncode({
        'schemaVersion': 7,
        'projectId': 'project-a',
        'nodes': [
          {'id': 'node-a', 'type': 'rectangle'},
        ],
      });

      await first.writeDocument(
        projectId: 'project-a',
        documentJson: document,
        schemaVersion: 7,
      );
      await first.close();

      final second = await openStore();
      addTearDown(second.close);

      expect(await second.readDocument('project-a'), document);
    },
  );

  test(
    'project records, queues, recovery, and history cannot cross project IDs',
    () async {
      final store = await openStore();
      addTearDown(store.close);

      await store.writeDocument(
        projectId: 'project-a',
        documentJson: jsonEncode({'projectId': 'project-a', 'node': 'a'}),
      );
      await store.writeDocument(
        projectId: 'project-b',
        documentJson: jsonEncode({'projectId': 'project-b', 'node': 'b'}),
      );
      await store.writeRecovery(
        projectId: 'project-a',
        recoveryJson: jsonEncode({'projectId': 'project-a', 'recovery': 'a'}),
      );
      await store.writeHistory(
        projectId: 'project-b',
        historyJson: jsonEncode({'projectId': 'project-b', 'history': 'b'}),
      );
      await store.writeCollaborationQueue(
        projectId: 'project-a',
        queueJson: jsonEncode([
          {'projectId': 'project-a', 'op': 'a'},
        ]),
      );

      expect(jsonDecode((await store.readDocument('project-a'))!), {
        'projectId': 'project-a',
        'node': 'a',
      });
      expect(jsonDecode((await store.readDocument('project-b'))!), {
        'projectId': 'project-b',
        'node': 'b',
      });
      expect(await store.readRecovery('project-b'), isNull);
      expect(await store.readHistory('project-a'), isNull);
      expect(jsonDecode((await store.readCollaborationQueue('project-a'))!), [
        {'projectId': 'project-a', 'op': 'a'},
      ]);
    },
  );

  test(
    'project snapshot writes document, recovery, viewport, and assets atomically',
    () async {
      final store = await openStore();
      addTearDown(store.close);

      await store.writeProjectSnapshot(
        projectId: 'project-snapshot',
        documentJson: jsonEncode({'kind': 'document'}),
        recoveryJson: jsonEncode({'kind': 'recovery'}),
        viewportJson: jsonEncode({'x': 12, 'y': 4, 'zoom': 1.5}),
        assetIndexJson: jsonEncode({
          'items': ['asset-a'],
        }),
      );

      expect(
        await store.readDocument('project-snapshot'),
        jsonEncode({'kind': 'document'}),
      );
      expect(
        await store.readRecovery('project-snapshot'),
        jsonEncode({'kind': 'recovery'}),
      );
      expect(
        await store.readViewport('project-snapshot'),
        jsonEncode({'x': 12, 'y': 4, 'zoom': 1.5}),
      );
      expect(
        await store.readAssetIndex('project-snapshot'),
        jsonEncode({
          'items': ['asset-a'],
        }),
      );

      await store.deleteRecord(
        projectId: 'project-snapshot',
        kind: DurableProjectRecordKind.viewport,
      );
      expect(await store.readViewport('project-snapshot'), isNull);
      expect(
        await store.readDocument('project-snapshot'),
        jsonEncode({'kind': 'document'}),
      );
    },
  );

  test(
    'legacy migration keeps the legacy value and resumes after verification failure',
    () async {
      final store = await openStore();
      addTearDown(store.close);
      var legacy = jsonEncode({'projectId': 'project-a', 'version': 1});

      final blocked = await store.migrateLegacyRecord(
        migrationId: 'document-project-a-v1',
        projectId: 'project-a',
        kind: DurableProjectRecordKind.document,
        readLegacy: () async => legacy,
        verify: (_) => false,
      );

      expect(blocked, isFalse);
      expect(await store.readDocument('project-a'), isNull);
      expect(await store.getMigrationState('document-project-a-v1'), 'blocked');
      expect(legacy, jsonEncode({'projectId': 'project-a', 'version': 1}));

      final migrated = await store.migrateLegacyRecord(
        migrationId: 'document-project-a-v1',
        projectId: 'project-a',
        kind: DurableProjectRecordKind.document,
        readLegacy: () async => legacy,
      );

      expect(migrated, isTrue);
      expect(await store.readDocument('project-a'), legacy);
      expect(
        await store.getMigrationState('document-project-a-v1'),
        'complete',
      );
    },
  );

  test(
    'malformed durable payload remains readable for compatibility recovery',
    () async {
      final store = await openStore();
      addTearDown(store.close);

      await store.writeDocument(
        projectId: 'project-corrupt',
        documentJson: '{not-json',
      );

      final raw = await store.readDocument('project-corrupt');
      expect(raw, '{not-json');
      expect(() => jsonDecode(raw!), throwsFormatException);
    },
  );

  test(
    'CanvasDocument survives restart and falls back to its recovery record',
    () async {
      final first = await openStore();
      final document = CanvasDocument(
        projectId: 'project-document',
        nodes: const [],
        updatedAt: DateTime.utc(2026, 1, 2),
      );
      await first.saveCanvasDocument(document);
      await first.close();

      final second = await openStore();
      addTearDown(second.close);
      expect(
        (await second.loadCanvasDocument('project-document'))?.projectId,
        'project-document',
      );

      await second.writeDocument(
        projectId: 'project-document',
        documentJson: '{corrupt',
      );
      expect(
        (await second.loadCanvasDocument('project-document'))?.projectId,
        'project-document',
      );
    },
  );
}
