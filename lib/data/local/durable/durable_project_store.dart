import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart';

import '../../../domain/models/document.dart';
import '../../../features/canvas/domain/canvas_navigation.dart';
import '../../../features/history/snapshot_manager.dart';
import '../../../features/assets/domain/asset_library.dart';
import 'durable_database_connection.dart';

/// The durable record kinds owned by the project persistence boundary.
///
/// Values are intentionally JSON envelopes instead of generated Drift tables
/// in this first migration slice. The table and transaction boundary are
/// durable, while the existing document codecs remain the compatibility
/// authority for each payload.
enum DurableProjectRecordKind {
  document,
  recovery,
  history,
  autoCheckpoint,
  viewport,
  assetIndex,
  assetLibrary,
  assetQueue,
  collaborationQueue,
  migration,
}

extension on DurableProjectRecordKind {
  String get wireName => name;
}

/// A small raw-SQL Drift database used by [DurableProjectStore].
///
/// The schema is deliberately additive and versioned. Keeping the payload as
/// JSON means document migrations can continue to evolve independently while
/// SQLite provides atomic replacement, per-project keys, and durable storage.
final class ProjectDurableDatabase extends GeneratedDatabase {
  ProjectDurableDatabase(super.executor);

  @override
  int get schemaVersion => 1;

  @override
  Iterable<TableInfo> get allTables => const <TableInfo>[];

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (Migrator migrator) async {
      await customStatement('''
        CREATE TABLE IF NOT EXISTS project_records (
          project_id TEXT NOT NULL,
          record_kind TEXT NOT NULL,
          record_key TEXT NOT NULL,
          payload TEXT NOT NULL,
          schema_version INTEGER NOT NULL,
          updated_at INTEGER NOT NULL,
          PRIMARY KEY (project_id, record_kind, record_key)
        )
      ''');
      await customStatement('''
        CREATE TABLE IF NOT EXISTS project_migration_state (
          migration_id TEXT PRIMARY KEY,
          state TEXT NOT NULL,
          updated_at INTEGER NOT NULL
        )
      ''');
      await customStatement('''
        CREATE INDEX IF NOT EXISTS project_records_kind_idx
        ON project_records(project_id, record_kind)
      ''');
    },
    onUpgrade: (Migrator migrator, int from, int to) async {
      if (from < 1) {
        await customStatement('''
          CREATE TABLE IF NOT EXISTS project_records (
            project_id TEXT NOT NULL,
            record_kind TEXT NOT NULL,
            record_key TEXT NOT NULL,
            payload TEXT NOT NULL,
            schema_version INTEGER NOT NULL,
            updated_at INTEGER NOT NULL,
            PRIMARY KEY (project_id, record_kind, record_key)
          )
        ''');
        await customStatement('''
          CREATE TABLE IF NOT EXISTS project_migration_state (
            migration_id TEXT PRIMARY KEY,
            state TEXT NOT NULL,
            updated_at INTEGER NOT NULL
          )
        ''');
      }
    },
  );
}

/// A project-keyed durable storage adapter.
///
/// Every project record carries its project ID in the primary key and every
/// public method checks the caller's project ID before writing. This makes a
/// stale autosave, recovery write, or queue retry unable to land in another
/// project record.
final class DurableProjectStore {
  DurableProjectStore({ProjectDurableDatabase? database})
    : _database = database ?? ProjectDurableDatabase(_openConnection());

  final ProjectDurableDatabase _database;
  Future<void>? _ready;
  bool _closed = false;

  static DatabaseConnection _openConnection() => openDurableDatabaseConnection(
    name: 'varian_project_runtime',
    sqlite3Wasm: Uri.parse('sqlite3.wasm'),
    driftWorker: Uri.parse('drift_worker.js'),
  );

  Future<void> get ready => _ensureReady();

  Future<void> _ensureReady() {
    if (_closed) {
      return Future<void>.error(StateError('Durable project store is closed.'));
    }
    final current = _ready;
    if (current != null) return current;
    final opening = _database.customStatement('PRAGMA foreign_keys = ON');
    _ready = opening.catchError((Object error, StackTrace stackTrace) {
      _ready = null;
      Error.throwWithStackTrace(error, stackTrace);
    });
    return _ready!;
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    await _database.close();
  }

  Future<CanvasDocument?> loadCanvasDocument(String projectId) async {
    final raw = await readDocument(projectId);
    if (raw == null) return null;
    try {
      return CanvasDocument.fromJson(jsonDecode(raw));
    } catch (error) {
      final recovery = await readRecovery(projectId);
      if (recovery == null) rethrow;
      try {
        return CanvasDocument.fromJson(jsonDecode(recovery));
      } catch (_) {
        Error.throwWithStackTrace(error, StackTrace.current);
      }
    }
  }

  Future<void> saveCanvasDocument(
    CanvasDocument document, {
    CanvasNavigationState? navigation,
  }) async {
    final normalized = navigation == null
        ? document
        : document.copyWith(navigation: navigation.toJson());
    final encoded = jsonEncode(normalized.toJson());
    await writeProjectSnapshot(
      projectId: normalized.projectId,
      documentJson: encoded,
      recoveryJson: encoded,
      documentSchemaVersion: normalized.schemaVersion,
      recoverySchemaVersion: normalized.schemaVersion,
      viewportJson: jsonEncode(normalized.viewport.toJson()),
      assetIndexJson: jsonEncode(normalized.assets.toJson()),
    );
  }

  Future<List<DocumentSnapshotRecord>> loadHistory(String projectId) async {
    final raw = await readHistory(projectId);
    if (raw == null || raw.isEmpty) return const [];
    final decoded = jsonDecode(raw);
    if (decoded is! List) return const [];
    return [
      for (final item in decoded)
        if (item is Map)
          DocumentSnapshotRecord.fromJson(Map<String, dynamic>.from(item)),
    ];
  }

  Future<void> saveHistory(
    String projectId,
    Iterable<DocumentSnapshotRecord> records,
  ) async {
    final bounded = records.toList(growable: false);
    await writeHistory(
      projectId: projectId,
      historyJson: jsonEncode(
        bounded.map((record) => record.toJson()).toList(growable: false),
      ),
    );
  }

  Future<List<DocumentSnapshotRecord>> loadAutoCheckpoints(
    String projectId,
  ) async {
    final raw = await readAutoCheckpoint(projectId);
    if (raw == null || raw.isEmpty) return const [];
    final decoded = jsonDecode(raw);
    if (decoded is! List) return const [];
    return [
      for (final item in decoded)
        if (item is Map)
          DocumentSnapshotRecord.fromJson(Map<String, dynamic>.from(item)),
    ];
  }

  Future<void> saveAutoCheckpoints(
    String projectId,
    Iterable<DocumentSnapshotRecord> records,
  ) async {
    await writeAutoCheckpoint(
      projectId: projectId,
      checkpointJson: jsonEncode(
        records.map((record) => record.toJson()).toList(growable: false),
      ),
    );
  }

  Future<void> writeDocument({
    required String projectId,
    required String documentJson,
    int schemaVersion = 1,
  }) => _put(
    projectId: projectId,
    kind: DurableProjectRecordKind.document,
    payload: documentJson,
    schemaVersion: schemaVersion,
  );

  Future<String?> readDocument(String projectId) =>
      _get(projectId: projectId, kind: DurableProjectRecordKind.document);

  /// Replaces the primary document and its recovery copy in one SQLite
  /// transaction. The recovery copy is intentionally retained after a
  /// successful write so a later decode failure can still recover the last
  /// known-good payload.
  Future<void> writeProjectSnapshot({
    required String projectId,
    required String documentJson,
    required String recoveryJson,
    int documentSchemaVersion = 1,
    int recoverySchemaVersion = 1,
    String? viewportJson,
    String? assetIndexJson,
  }) async {
    _validateProjectId(projectId);
    if (documentJson.isEmpty) {
      throw ArgumentError.value(
        documentJson,
        'documentJson',
        'Durable document payload is empty.',
      );
    }
    if (recoveryJson.isEmpty) {
      throw ArgumentError.value(
        recoveryJson,
        'recoveryJson',
        'Durable recovery payload is empty.',
      );
    }
    await _ensureReady();
    await _database.transaction(() async {
      await _putUnlocked(
        projectId: projectId,
        kind: DurableProjectRecordKind.recovery,
        payload: recoveryJson,
        schemaVersion: recoverySchemaVersion,
      );
      await _putUnlocked(
        projectId: projectId,
        kind: DurableProjectRecordKind.document,
        payload: documentJson,
        schemaVersion: documentSchemaVersion,
      );
      if (viewportJson != null) {
        await _putUnlocked(
          projectId: projectId,
          kind: DurableProjectRecordKind.viewport,
          payload: viewportJson,
          schemaVersion: documentSchemaVersion,
        );
      }
      if (assetIndexJson != null) {
        await _putUnlocked(
          projectId: projectId,
          kind: DurableProjectRecordKind.assetIndex,
          payload: assetIndexJson,
          schemaVersion: documentSchemaVersion,
        );
      }
    });
  }

  Future<void> writeRecovery({
    required String projectId,
    required String recoveryJson,
    int schemaVersion = 1,
  }) => _put(
    projectId: projectId,
    kind: DurableProjectRecordKind.recovery,
    payload: recoveryJson,
    schemaVersion: schemaVersion,
  );

  Future<String?> readRecovery(String projectId) =>
      _get(projectId: projectId, kind: DurableProjectRecordKind.recovery);

  Future<void> writeHistory({
    required String projectId,
    required String historyJson,
    int schemaVersion = 1,
  }) => _put(
    projectId: projectId,
    kind: DurableProjectRecordKind.history,
    payload: historyJson,
    schemaVersion: schemaVersion,
  );

  Future<String?> readHistory(String projectId) =>
      _get(projectId: projectId, kind: DurableProjectRecordKind.history);

  Future<void> writeAutoCheckpoint({
    required String projectId,
    required String checkpointJson,
    int schemaVersion = 1,
  }) => _put(
    projectId: projectId,
    kind: DurableProjectRecordKind.autoCheckpoint,
    payload: checkpointJson,
    schemaVersion: schemaVersion,
  );

  Future<String?> readAutoCheckpoint(String projectId) =>
      _get(projectId: projectId, kind: DurableProjectRecordKind.autoCheckpoint);

  Future<void> writeViewport({
    required String projectId,
    required String viewportJson,
    int schemaVersion = 1,
  }) => _put(
    projectId: projectId,
    kind: DurableProjectRecordKind.viewport,
    payload: viewportJson,
    schemaVersion: schemaVersion,
  );

  Future<String?> readViewport(String projectId) =>
      _get(projectId: projectId, kind: DurableProjectRecordKind.viewport);

  Future<void> writeAssetIndex({
    required String projectId,
    required String assetIndexJson,
    int schemaVersion = 1,
  }) => _put(
    projectId: projectId,
    kind: DurableProjectRecordKind.assetIndex,
    payload: assetIndexJson,
    schemaVersion: schemaVersion,
  );

  Future<String?> readAssetIndex(String projectId) =>
      _get(projectId: projectId, kind: DurableProjectRecordKind.assetIndex);

  Future<List<AssetLibraryItem>> loadAssetLibrary(String projectId) async {
    final raw = await _get(
      projectId: projectId,
      kind: DurableProjectRecordKind.assetLibrary,
    );
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      final items = <AssetLibraryItem>[];
      for (final value in decoded) {
        if (value is! Map) continue;
        try {
          items.add(
            AssetLibraryItem.fromJson(Map<String, dynamic>.from(value)),
          );
        } catch (_) {
          // Ignore one malformed catalog item and recover the rest.
        }
      }
      return items;
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveAssetLibrary(
    String projectId,
    Iterable<AssetLibraryItem> items,
  ) => _put(
    projectId: projectId,
    kind: DurableProjectRecordKind.assetLibrary,
    payload: jsonEncode(
      items
          .where((item) => item.scopeId == projectId)
          .map((item) => item.toJson())
          .toList(growable: false),
    ),
    schemaVersion: 1,
  );

  Future<void> writeAssetQueue({
    required String projectId,
    required String queueJson,
    int schemaVersion = 1,
  }) => _put(
    projectId: projectId,
    kind: DurableProjectRecordKind.assetQueue,
    payload: queueJson,
    schemaVersion: schemaVersion,
  );

  Future<String?> readAssetQueue(String projectId) =>
      _get(projectId: projectId, kind: DurableProjectRecordKind.assetQueue);

  Future<void> writeCollaborationQueue({
    required String projectId,
    required String queueJson,
    int schemaVersion = 1,
  }) => _put(
    projectId: projectId,
    kind: DurableProjectRecordKind.collaborationQueue,
    payload: queueJson,
    schemaVersion: schemaVersion,
  );

  Future<String?> readCollaborationQueue(String projectId) => _get(
    projectId: projectId,
    kind: DurableProjectRecordKind.collaborationQueue,
  );

  Future<void> clearCollaborationQueue(String projectId) => deleteRecord(
    projectId: projectId,
    kind: DurableProjectRecordKind.collaborationQueue,
  );

  Future<void> clearAutoCheckpoints(String projectId) => deleteRecord(
    projectId: projectId,
    kind: DurableProjectRecordKind.autoCheckpoint,
  );

  Future<void> clearHistory(String projectId) => deleteRecord(
    projectId: projectId,
    kind: DurableProjectRecordKind.history,
  );

  Future<void> deleteRecord({
    required String projectId,
    required DurableProjectRecordKind kind,
  }) async {
    _validateProjectId(projectId);
    await _ensureReady();
    await _database.transaction(() async {
      await _database.customStatement(
        '''
        DELETE FROM project_records
        WHERE project_id = ? AND record_kind = ? AND record_key = 'default'
        ''',
        [projectId, kind.wireName],
      );
    });
  }

  /// Atomically marks a migration as in progress or complete.
  Future<void> setMigrationState({
    required String migrationId,
    required String state,
  }) async {
    _validateMigrationId(migrationId);
    if (state.trim().isEmpty) {
      throw ArgumentError.value(state, 'state', 'Migration state is required.');
    }
    await _ensureReady();
    await _database.transaction(() async {
      await _database.customStatement(
        '''
        INSERT INTO project_migration_state (migration_id, state, updated_at)
        VALUES (?, ?, ?)
        ON CONFLICT(migration_id) DO UPDATE SET
          state = excluded.state,
          updated_at = excluded.updated_at
        ''',
        [migrationId, state, DateTime.now().toUtc().millisecondsSinceEpoch],
      );
    });
  }

  Future<String?> getMigrationState(String migrationId) async {
    _validateMigrationId(migrationId);
    await _ensureReady();
    final rows = await _database
        .customSelect(
          'SELECT state FROM project_migration_state WHERE migration_id = ?',
          variables: [Variable.withString(migrationId)],
        )
        .get();
    if (rows.isEmpty) return null;
    return rows.single.data['state'] as String?;
  }

  /// Migrates one verified legacy payload atomically.
  ///
  /// The caller supplies a read callback so the legacy adapter can keep its
  /// existing compatibility rules. The legacy value is not removed here.
  /// This is intentional: a verified durable row is required before cleanup.
  Future<bool> migrateLegacyRecord({
    required String migrationId,
    required String projectId,
    required DurableProjectRecordKind kind,
    required Future<String?> Function() readLegacy,
    int schemaVersion = 1,
    bool Function(String payload)? verify = _defaultVerify,
  }) async {
    _validateProjectId(projectId);
    _validateMigrationId(migrationId);
    await _ensureReady();
    final existing = await _get(projectId: projectId, kind: kind);
    if (existing != null) {
      await setMigrationState(migrationId: migrationId, state: 'complete');
      return true;
    }
    await setMigrationState(migrationId: migrationId, state: 'running');
    final legacy = await readLegacy();
    if (legacy == null || legacy.isEmpty || !(verify?.call(legacy) ?? true)) {
      await setMigrationState(migrationId: migrationId, state: 'blocked');
      return false;
    }
    try {
      await _database.transaction(() async {
        await _putUnlocked(
          projectId: projectId,
          kind: kind,
          payload: legacy,
          schemaVersion: schemaVersion,
        );
        final verified = await _getUnlocked(projectId: projectId, kind: kind);
        if (verified != legacy) {
          throw StateError('Durable migration verification failed.');
        }
        await _database.customStatement(
          '''
          INSERT INTO project_migration_state (migration_id, state, updated_at)
          VALUES (?, 'complete', ?)
          ON CONFLICT(migration_id) DO UPDATE SET
            state = 'complete', updated_at = excluded.updated_at
          ''',
          [migrationId, DateTime.now().toUtc().millisecondsSinceEpoch],
        );
      });
      return true;
    } catch (_) {
      await setMigrationState(migrationId: migrationId, state: 'retryable');
      rethrow;
    }
  }

  Future<void> _put({
    required String projectId,
    required DurableProjectRecordKind kind,
    required String payload,
    required int schemaVersion,
  }) async {
    _validateProjectId(projectId);
    if (payload.isEmpty) {
      throw ArgumentError.value(
        payload,
        'payload',
        'Durable payload is empty.',
      );
    }
    if (schemaVersion < 1) {
      throw ArgumentError.value(
        schemaVersion,
        'schemaVersion',
        'Durable schema version must be positive.',
      );
    }
    await _ensureReady();
    await _database.transaction(
      () => _putUnlocked(
        projectId: projectId,
        kind: kind,
        payload: payload,
        schemaVersion: schemaVersion,
      ),
    );
  }

  Future<void> _putUnlocked({
    required String projectId,
    required DurableProjectRecordKind kind,
    required String payload,
    required int schemaVersion,
  }) async {
    await _database.customStatement(
      '''
      INSERT INTO project_records
        (project_id, record_kind, record_key, payload, schema_version, updated_at)
      VALUES (?, ?, 'default', ?, ?, ?)
      ON CONFLICT(project_id, record_kind, record_key) DO UPDATE SET
        payload = excluded.payload,
        schema_version = excluded.schema_version,
        updated_at = excluded.updated_at
      ''',
      [
        projectId,
        kind.wireName,
        payload,
        schemaVersion,
        DateTime.now().toUtc().millisecondsSinceEpoch,
      ],
    );
  }

  Future<String?> _get({
    required String projectId,
    required DurableProjectRecordKind kind,
  }) async {
    _validateProjectId(projectId);
    await _ensureReady();
    return _getUnlocked(projectId: projectId, kind: kind);
  }

  Future<String?> _getUnlocked({
    required String projectId,
    required DurableProjectRecordKind kind,
  }) async {
    final rows = await _database
        .customSelect(
          '''
      SELECT payload FROM project_records
      WHERE project_id = ? AND record_kind = ? AND record_key = 'default'
      ''',
          variables: [
            Variable.withString(projectId),
            Variable.withString(kind.wireName),
          ],
        )
        .get();
    if (rows.isEmpty) return null;
    return rows.single.data['payload'] as String?;
  }

  static bool _defaultVerify(String payload) {
    try {
      final decoded = jsonDecode(payload);
      return decoded is Map || decoded is List;
    } catch (_) {
      return false;
    }
  }

  static void _validateProjectId(String value) {
    if (value.trim().isEmpty || value != value.trim()) {
      throw ArgumentError.value(value, 'projectId', 'Project ID is required.');
    }
  }

  static void _validateMigrationId(String value) {
    if (value.trim().isEmpty || value != value.trim()) {
      throw ArgumentError.value(
        value,
        'migrationId',
        'Migration ID is required.',
      );
    }
  }
}

/// Encodes a JSON-safe payload for a store method that accepts bytes.
String durableJsonFromBytes(Uint8List bytes) => utf8.decode(bytes);
