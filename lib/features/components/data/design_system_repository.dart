import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../data/local/local_storage_service.dart';
import '../../../data/remote/supabase_storage_path_resolver.dart';
import '../../../domain/models/workspace_design_system.dart';

/// Thrown when publishing a [WorkspaceDesignSystem] whose expected version
/// does not match the current stored version (optimistic concurrency failure).
class DesignSystemVersionConflictException implements Exception {
  final String designSystemId;
  final int? expectedVersion;
  final int? currentVersion;
  final String message;

  const DesignSystemVersionConflictException({
    required this.designSystemId,
    this.expectedVersion,
    this.currentVersion,
    required this.message,
  });

  @override
  String toString() => 'DesignSystemVersionConflictException: $message';
}

/// Thrown when a remote request fails due to authorization or server validation
/// (never silently downgraded into an offline fallback).
class DesignSystemAccessException implements Exception {
  final String code;
  final String message;

  const DesignSystemAccessException({
    required this.code,
    required this.message,
  });

  @override
  String toString() => 'DesignSystemAccessException($code): $message';
}

/// Describes whether a persisted design system write synced to Supabase or was
/// stored locally for guest/offline resilience.
enum DesignSystemSyncStatus { synced, localOnlyGuest, localOnlyOffline }

class DesignSystemPublishResult {
  final WorkspaceDesignSystem designSystem;
  final DesignSystemSyncStatus syncStatus;
  final String? notice;

  const DesignSystemPublishResult({
    required this.designSystem,
    required this.syncStatus,
    this.notice,
  });

  bool get isSyncedToCloud => syncStatus == DesignSystemSyncStatus.synced;
}

class DesignSystemUpdateAvailability {
  final String designSystemId;
  final String name;
  final int syncedVersion;
  final int latestVersion;
  final WorkspaceDesignSystem latestSystem;

  const DesignSystemUpdateAvailability({
    required this.designSystemId,
    required this.name,
    required this.syncedVersion,
    required this.latestVersion,
    required this.latestSystem,
  });

  bool get hasUpdate => latestVersion > syncedVersion;
}

/// Injectable remote gateway for Supabase `workspace_design_systems` and
/// `project_design_system_links`.
abstract class DesignSystemRemoteGateway {
  bool get isAuthenticated;
  String? get currentUserId;

  Future<List<WorkspaceDesignSystem>> listAccessible();

  Future<WorkspaceDesignSystem> upsertDesignSystem(
    WorkspaceDesignSystem system, {
    int? expectedVersion,
  });

  Future<void> linkToProject({
    required String projectId,
    required String designSystemId,
  });

  Future<void> unlinkFromProject({
    required String projectId,
    required String designSystemId,
  });

  Future<List<String>> listLinkedDesignSystemIds(String projectId);
}

/// Production Supabase implementation of [DesignSystemRemoteGateway].
class SupabaseDesignSystemRemoteGateway implements DesignSystemRemoteGateway {
  final SupabaseClient? _client;

  const SupabaseDesignSystemRemoteGateway(this._client);

  User? get _authenticatedNonAnonymousUser {
    final user = _client?.auth.currentUser;
    if (user == null || user.isAnonymous) return null;
    return user;
  }

  @override
  bool get isAuthenticated => _authenticatedNonAnonymousUser != null;

  @override
  String? get currentUserId => _authenticatedNonAnonymousUser?.id;

  SupabaseClient _requireClient() {
    final client = _client;
    if (client == null || !isAuthenticated) {
      throw const DesignSystemAccessException(
        code: '42501',
        message: 'Sign in is required to sync workspace design systems.',
      );
    }
    return client;
  }

  @override
  Future<List<WorkspaceDesignSystem>> listAccessible() async {
    final client = _requireClient();
    try {
      final rows = await client
          .from('workspace_design_systems')
          .select()
          .order('updated_at', ascending: false);
      return (rows as List<dynamic>)
          .whereType<Map>()
          .map(
            (row) => WorkspaceDesignSystem.fromSupabaseRow(
              Map<String, dynamic>.from(row),
            ),
          )
          .toList(growable: false);
    } on PostgrestException catch (error) {
      _rethrowPostgrest(error, designSystemId: '');
    }
  }

  @override
  Future<WorkspaceDesignSystem> upsertDesignSystem(
    WorkspaceDesignSystem system, {
    int? expectedVersion,
  }) async {
    final client = _requireClient();
    try {
      final raw = await client.rpc(
        'upsert_workspace_design_system',
        params: {
          'p_id': StorageAssetReference.isValidUuid(system.id)
              ? system.id
              : null,
          'p_source_project_id': system.sourceProjectId,
          'p_name': system.name.trim(),
          'p_payload_json': system.toPayloadJson(),
          'p_expected_version': expectedVersion,
        },
      );
      if (raw is! Map) {
        throw const FormatException(
          'Unexpected response from upsert_workspace_design_system.',
        );
      }
      return WorkspaceDesignSystem.fromSupabaseRow(
        Map<String, dynamic>.from(raw),
      );
    } on PostgrestException catch (error) {
      _rethrowPostgrest(
        error,
        designSystemId: system.id,
        expectedVersion: expectedVersion,
      );
    }
  }

  @override
  Future<void> linkToProject({
    required String projectId,
    required String designSystemId,
  }) async {
    final client = _requireClient();
    final userId = currentUserId!;
    try {
      await client.from('project_design_system_links').upsert({
        'project_id': projectId,
        'design_system_id': designSystemId,
        'linked_by': userId,
      });
    } on PostgrestException catch (error) {
      _rethrowPostgrest(error, designSystemId: designSystemId);
    }
  }

  @override
  Future<void> unlinkFromProject({
    required String projectId,
    required String designSystemId,
  }) async {
    final client = _requireClient();
    try {
      await client
          .from('project_design_system_links')
          .delete()
          .eq('project_id', projectId)
          .eq('design_system_id', designSystemId);
    } on PostgrestException catch (error) {
      _rethrowPostgrest(error, designSystemId: designSystemId);
    }
  }

  @override
  Future<List<String>> listLinkedDesignSystemIds(String projectId) async {
    final client = _requireClient();
    try {
      final rows = await client
          .from('project_design_system_links')
          .select('design_system_id')
          .eq('project_id', projectId)
          .order('created_at', ascending: true);
      return (rows as List<dynamic>)
          .whereType<Map>()
          .map((row) => row['design_system_id'])
          .whereType<String>()
          .where((id) => id.trim().isNotEmpty)
          .toList(growable: false);
    } on PostgrestException catch (error) {
      _rethrowPostgrest(error, designSystemId: '');
    }
  }

  Never _rethrowPostgrest(
    PostgrestException error, {
    required String designSystemId,
    int? expectedVersion,
  }) {
    final code = error.code ?? '';
    final lowerMessage = error.message.toLowerCase();
    if (code == '40001' || lowerMessage.contains('version conflict')) {
      throw DesignSystemVersionConflictException(
        designSystemId: designSystemId,
        expectedVersion: expectedVersion,
        message: error.message,
      );
    }
    if (code == '42501' || code == '22023' || code == '23514') {
      throw DesignSystemAccessException(code: code, message: error.message);
    }
    throw error;
  }
}

/// Local cache abstraction used for offline/guest resilience.
abstract class DesignSystemLocalStore {
  Future<List<WorkspaceDesignSystem>> loadAll({required String scopeKey});
  Future<void> saveAll(
    List<WorkspaceDesignSystem> systems, {
    required String scopeKey,
  });
  Future<void> upsert(WorkspaceDesignSystem system, {required String scopeKey});
  Future<List<String>> loadProjectLinks(
    String projectId, {
    required String scopeKey,
  });
  Future<void> saveProjectLinks(
    String projectId,
    List<String> designSystemIds, {
    required String scopeKey,
  });
}

/// [SharedPreferences]-backed local cache scoped by account ID (or `'guest'`)
/// so signed-in accounts never share cached design system state.
class SharedPreferencesDesignSystemLocalStore
    implements DesignSystemLocalStore {
  static const String _systemsPrefix = 'ccs_workspace_design_systems_';
  static const String _linksPrefix = 'ccs_project_design_system_links_';

  final Future<SharedPreferences> Function() _prefsLoader;

  const SharedPreferencesDesignSystemLocalStore({
    Future<SharedPreferences> Function()? prefsLoader,
  }) : _prefsLoader = prefsLoader ?? SharedPreferences.getInstance;

  String _systemsKey(String scopeKey) => '$_systemsPrefix$scopeKey';
  String _linksKey(String scopeKey, String projectId) =>
      '$_linksPrefix${scopeKey}_$projectId';

  @override
  Future<List<WorkspaceDesignSystem>> loadAll({
    required String scopeKey,
  }) async {
    final prefs = await _prefsLoader();
    final raw = prefs.getString(_systemsKey(scopeKey));
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      final systems = <WorkspaceDesignSystem>[];
      for (final item in decoded) {
        if (item is! Map) continue;
        try {
          systems.add(
            WorkspaceDesignSystem.fromJson(Map<String, dynamic>.from(item)),
          );
        } on FormatException {
          // Skip corrupted cached entries without blocking remaining systems.
        }
      }
      return List<WorkspaceDesignSystem>.unmodifiable(systems);
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<void> saveAll(
    List<WorkspaceDesignSystem> systems, {
    required String scopeKey,
  }) async {
    final prefs = await _prefsLoader();
    final encoded = jsonEncode(
      systems.map((system) => system.toJson()).toList(growable: false),
    );
    await prefs.setString(_systemsKey(scopeKey), encoded);
  }

  @override
  Future<void> upsert(
    WorkspaceDesignSystem system, {
    required String scopeKey,
  }) async {
    final existing = await loadAll(scopeKey: scopeKey);
    final next = <WorkspaceDesignSystem>[
      system,
      for (final item in existing)
        if (item.id != system.id) item,
    ];
    await saveAll(next, scopeKey: scopeKey);
  }

  @override
  Future<List<String>> loadProjectLinks(
    String projectId, {
    required String scopeKey,
  }) async {
    final prefs = await _prefsLoader();
    final raw = prefs.getString(_linksKey(scopeKey, projectId));
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return List<String>.unmodifiable(
        decoded.whereType<String>().where((id) => id.trim().isNotEmpty),
      );
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<void> saveProjectLinks(
    String projectId,
    List<String> designSystemIds, {
    required String scopeKey,
  }) async {
    final prefs = await _prefsLoader();
    final deduped = <String>[];
    final seen = <String>{};
    for (final id in designSystemIds) {
      final trimmed = id.trim();
      if (trimmed.isEmpty || !seen.add(trimmed)) continue;
      deduped.add(trimmed);
    }
    await prefs.setString(_linksKey(scopeKey, projectId), jsonEncode(deduped));
  }
}

/// Repository coordinating Supabase persistence and local offline/guest caching
/// for [WorkspaceDesignSystem]s.
class DesignSystemRepository {
  static const String guestSyncNotice = 'Sign in to sync across projects';
  static const String offlineSyncNotice =
      'Saved locally while offline; cloud sync pending';

  final DesignSystemRemoteGateway? remoteGateway;
  final DesignSystemLocalStore _localStore;
  final LocalStorageService? localStorageService;

  DesignSystemRepository({
    this.remoteGateway,
    DesignSystemLocalStore? localStore,
    this.localStorageService,
  }) : _localStore =
           localStore ?? const SharedPreferencesDesignSystemLocalStore();

  bool get isAuthenticated => remoteGateway?.isAuthenticated == true;

  String get _scopeKey =>
      isAuthenticated ? (remoteGateway!.currentUserId ?? 'guest') : 'guest';

  String? get statusNotice => isAuthenticated ? null : guestSyncNotice;

  /// Lists all accessible design systems, mirroring remote rows to local cache
  /// and falling back cleanly to the local cache when guest or offline.
  Future<List<WorkspaceDesignSystem>> listAccessible() async {
    final scopeKey = _scopeKey;
    if (!isAuthenticated) {
      return _localStore.loadAll(scopeKey: scopeKey);
    }
    try {
      final remote = await remoteGateway!.listAccessible();
      await _localStore.saveAll(remote, scopeKey: scopeKey);
      return remote;
    } on DesignSystemAccessException {
      rethrow;
    } catch (_) {
      return _localStore.loadAll(scopeKey: scopeKey);
    }
  }

  /// Publishes (creates or updates) a [WorkspaceDesignSystem] with optimistic
  /// version conflict protection and automatic local caching.
  Future<DesignSystemPublishResult> publish(
    WorkspaceDesignSystem system, {
    int? expectedVersion,
  }) async {
    _validateDesignSystem(system);
    final scopeKey = _scopeKey;

    if (!isAuthenticated) {
      final saved = await _upsertLocally(
        system,
        scopeKey: scopeKey,
        expectedVersion: expectedVersion,
      );
      return DesignSystemPublishResult(
        designSystem: saved,
        syncStatus: DesignSystemSyncStatus.localOnlyGuest,
        notice: guestSyncNotice,
      );
    }

    try {
      final saved = await remoteGateway!.upsertDesignSystem(
        system,
        expectedVersion: expectedVersion,
      );
      await _localStore.upsert(saved, scopeKey: scopeKey);
      await _mirrorComponentLibraryIfPossible(saved);
      return DesignSystemPublishResult(
        designSystem: saved,
        syncStatus: DesignSystemSyncStatus.synced,
      );
    } on DesignSystemVersionConflictException {
      rethrow;
    } on DesignSystemAccessException {
      rethrow;
    } on PostgrestException {
      rethrow;
    } on ArgumentError {
      rethrow;
    } on FormatException {
      rethrow;
    } catch (_) {
      final saved = await _upsertLocally(
        system,
        scopeKey: scopeKey,
        expectedVersion: expectedVersion,
      );
      return DesignSystemPublishResult(
        designSystem: saved,
        syncStatus: DesignSystemSyncStatus.localOnlyOffline,
        notice: offlineSyncNotice,
      );
    }
  }

  /// Links [designSystemId] to [projectId], preserving deterministic order in
  /// the local cache and syncing remotely when authenticated.
  Future<void> linkToProject(String projectId, String designSystemId) async {
    final normalizedProject = projectId.trim();
    final normalizedSystem = designSystemId.trim();
    if (normalizedProject.isEmpty || normalizedSystem.isEmpty) {
      throw ArgumentError('projectId and designSystemId must be non-empty.');
    }
    final scopeKey = _scopeKey;
    if (isAuthenticated) {
      try {
        await remoteGateway!.linkToProject(
          projectId: normalizedProject,
          designSystemId: normalizedSystem,
        );
      } on DesignSystemAccessException {
        rethrow;
      } catch (_) {
        // Offline fallback: persist link locally below.
      }
    }
    final current = await _localStore.loadProjectLinks(
      normalizedProject,
      scopeKey: scopeKey,
    );
    if (!current.contains(normalizedSystem)) {
      await _localStore.saveProjectLinks(normalizedProject, [
        ...current,
        normalizedSystem,
      ], scopeKey: scopeKey);
    }
  }

  /// Unlinks [designSystemId] from [projectId].
  Future<void> unlinkFromProject(
    String projectId,
    String designSystemId,
  ) async {
    final normalizedProject = projectId.trim();
    final normalizedSystem = designSystemId.trim();
    if (normalizedProject.isEmpty || normalizedSystem.isEmpty) {
      throw ArgumentError('projectId and designSystemId must be non-empty.');
    }
    final scopeKey = _scopeKey;
    if (isAuthenticated) {
      try {
        await remoteGateway!.unlinkFromProject(
          projectId: normalizedProject,
          designSystemId: normalizedSystem,
        );
      } on DesignSystemAccessException {
        rethrow;
      } catch (_) {
        // Offline fallback: update local links below.
      }
    }
    final current = await _localStore.loadProjectLinks(
      normalizedProject,
      scopeKey: scopeKey,
    );
    final updated = current
        .where((id) => id != normalizedSystem)
        .toList(growable: false);
    await _localStore.saveProjectLinks(
      normalizedProject,
      updated,
      scopeKey: scopeKey,
    );
  }

  /// Lists linked design system IDs for [projectId] in deterministic order.
  Future<List<String>> listLinkedDesignSystemIds(String projectId) async {
    final normalizedProject = projectId.trim();
    if (normalizedProject.isEmpty) return const [];
    final scopeKey = _scopeKey;
    if (!isAuthenticated) {
      return _localStore.loadProjectLinks(
        normalizedProject,
        scopeKey: scopeKey,
      );
    }
    try {
      final remote = await remoteGateway!.listLinkedDesignSystemIds(
        normalizedProject,
      );
      await _localStore.saveProjectLinks(
        normalizedProject,
        remote,
        scopeKey: scopeKey,
      );
      return remote;
    } on DesignSystemAccessException {
      rethrow;
    } catch (_) {
      return _localStore.loadProjectLinks(
        normalizedProject,
        scopeKey: scopeKey,
      );
    }
  }

  /// Compares document [subscriptions] against the latest accessible design
  /// systems and returns upgrade notices in deterministic subscription order.
  Future<List<DesignSystemUpdateAvailability>> checkUpdates(
    List<DesignSystemSubscription> subscriptions,
  ) async {
    if (subscriptions.isEmpty) return const [];
    final accessible = await listAccessible();
    final byId = <String, WorkspaceDesignSystem>{
      for (final system in accessible) system.id: system,
    };
    final updates = <DesignSystemUpdateAvailability>[];
    for (final subscription in subscriptions) {
      final latest = byId[subscription.designSystemId];
      if (latest == null) continue;
      if (latest.version > subscription.syncedVersion) {
        updates.add(
          DesignSystemUpdateAvailability(
            designSystemId: latest.id,
            name: latest.name,
            syncedVersion: subscription.syncedVersion,
            latestVersion: latest.version,
            latestSystem: latest,
          ),
        );
      }
    }
    return List<DesignSystemUpdateAvailability>.unmodifiable(updates);
  }

  Future<WorkspaceDesignSystem> _upsertLocally(
    WorkspaceDesignSystem system, {
    required String scopeKey,
    int? expectedVersion,
  }) async {
    final existingList = await _localStore.loadAll(scopeKey: scopeKey);
    WorkspaceDesignSystem? existing;
    for (final item in existingList) {
      if (item.id == system.id) {
        existing = item;
        break;
      }
    }
    if (existing != null) {
      if (expectedVersion == null || existing.version != expectedVersion) {
        throw DesignSystemVersionConflictException(
          designSystemId: system.id,
          expectedVersion: expectedVersion,
          currentVersion: existing.version,
          message:
              'Design system version conflict: expected $expectedVersion but local version is ${existing.version}.',
        );
      }
    } else if (expectedVersion != null && expectedVersion != 0) {
      throw DesignSystemVersionConflictException(
        designSystemId: system.id,
        expectedVersion: expectedVersion,
        currentVersion: null,
        message:
            'Design system version conflict: expected version $expectedVersion for missing design system.',
      );
    }

    final nextVersion = existing == null
        ? (system.version >= 1 ? system.version : 1)
        : existing.version + 1;
    final saved = system.copyWith(
      name: system.name.trim(),
      version: nextVersion,
      updatedAt: DateTime.now().toUtc(),
    );
    await _localStore.upsert(saved, scopeKey: scopeKey);
    await _mirrorComponentLibraryIfPossible(saved);
    return saved;
  }

  Future<void> _mirrorComponentLibraryIfPossible(
    WorkspaceDesignSystem system,
  ) async {
    final storage = localStorageService;
    final projectId = system.sourceProjectId;
    if (storage == null || projectId == null || projectId.trim().isEmpty) {
      return;
    }
    try {
      await storage.saveComponentLibrary(projectId, system.components);
    } catch (_) {
      // Best-effort mirror into per-project component library cache.
    }
  }

  static void _validateDesignSystem(WorkspaceDesignSystem system) {
    final trimmedName = system.name.trim();
    if (trimmedName.isEmpty ||
        trimmedName.length > WorkspaceDesignSystem.maxNameLength) {
      throw ArgumentError.value(
        system.name,
        'name',
        'Design system name must be between 1 and ${WorkspaceDesignSystem.maxNameLength} characters.',
      );
    }
    final byteLength = system.encodedPayloadByteLength();
    if (byteLength > WorkspaceDesignSystem.maxPayloadBytes) {
      throw ArgumentError.value(
        byteLength,
        'payload',
        'Design system payload exceeds the ${WorkspaceDesignSystem.maxPayloadBytes}-byte (2 MiB) limit.',
      );
    }
  }
}
