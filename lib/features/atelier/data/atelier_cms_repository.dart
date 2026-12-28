import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../../data/local/local_storage_service.dart';
import '../../../data/remote/supabase_service.dart';
import '../../canvas/state/autosave_controller.dart';
import '../../media/domain/content_collections.dart';

/// Thrown when a CMS operation fails authorization or server validation
/// (fail-closed: never silently downgraded into an offline fallback).
class AtelierCmsAccessException implements Exception {
  final String code;
  final String message;

  const AtelierCmsAccessException({required this.code, required this.message});

  @override
  String toString() => 'AtelierCmsAccessException($code): $message';
}

enum AtelierCmsSyncStatus { synced, localOnlyGuest, localOnlyOffline }

class AtelierCmsSaveResult<T> {
  final T value;
  final AtelierCmsSyncStatus syncStatus;
  final String? notice;

  const AtelierCmsSaveResult({
    required this.value,
    required this.syncStatus,
    this.notice,
  });

  bool get isSyncedToCloud => syncStatus == AtelierCmsSyncStatus.synced;
}

class AtelierCmsCollectionRecord {
  final String id;
  final String projectId;
  final VarianCollection collection;
  final DateTime createdAt;
  final DateTime updatedAt;

  const AtelierCmsCollectionRecord({
    required this.id,
    required this.projectId,
    required this.collection,
    required this.createdAt,
    required this.updatedAt,
  });

  String get slug => collection.slug;
  String get name => collection.title;

  AtelierCmsCollectionRecord copyWith({
    String? id,
    String? projectId,
    VarianCollection? collection,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) => AtelierCmsCollectionRecord(
    id: id ?? this.id,
    projectId: projectId ?? this.projectId,
    collection: collection ?? this.collection,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'projectId': projectId,
    'collection': collection.toJson(),
    'createdAt': createdAt.toUtc().toIso8601String(),
    'updatedAt': updatedAt.toUtc().toIso8601String(),
  };

  factory AtelierCmsCollectionRecord.fromJson(Map<String, dynamic> json) {
    final now = DateTime.now().toUtc();
    final rawCollection = json['collection'];
    return AtelierCmsCollectionRecord(
      id: json['id']?.toString() ?? '',
      projectId: json['projectId']?.toString() ?? '',
      collection: rawCollection is Map
          ? VarianCollection.fromJson(
              rawCollection.map((k, v) => MapEntry(k.toString(), v)),
            )
          : const VarianCollection(
              slug: 'collection',
              title: 'Collection',
              fields: [
                VarianCollectionField(
                  name: 'title',
                  type: 'string',
                  required: true,
                ),
              ],
              source: VarianCollectionSource(
                kind: VarianCollectionSourceKind.local,
              ),
            ),
      createdAt:
          DateTime.tryParse(json['createdAt']?.toString() ?? '')?.toUtc() ??
          now,
      updatedAt:
          DateTime.tryParse(json['updatedAt']?.toString() ?? '')?.toUtc() ??
          now,
    );
  }

  factory AtelierCmsCollectionRecord.fromSupabaseRow(Map<String, dynamic> row) {
    final now = DateTime.now().toUtc();
    final schemaJson = row['schema_json'] is Map
        ? Map<String, dynamic>.from(row['schema_json'] as Map)
        : <String, dynamic>{};
    final sourceJson = row['source_json'] is Map
        ? Map<String, dynamic>.from(row['source_json'] as Map)
        : <String, dynamic>{'kind': 'local'};
    final rawFields = schemaJson['fields'];
    final rawMetadata = schemaJson['metadata'];
    final collection = VarianCollection(
      slug: row['slug']?.toString() ?? '',
      title: row['name']?.toString() ?? '',
      fields: [
        if (rawFields is List)
          for (final item in rawFields)
            if (item is Map)
              VarianCollectionField.fromJson(
                item.map((k, v) => MapEntry(k.toString(), v)),
              ),
      ],
      source: VarianCollectionSource.fromJson(sourceJson),
      metadata: rawMetadata is Map
          ? rawMetadata.map((k, v) => MapEntry(k.toString(), v))
          : const {},
    );
    return AtelierCmsCollectionRecord(
      id: row['id']?.toString() ?? '',
      projectId: row['project_id']?.toString() ?? '',
      collection: collection,
      createdAt:
          DateTime.tryParse(row['created_at']?.toString() ?? '')?.toUtc() ??
          now,
      updatedAt:
          DateTime.tryParse(row['updated_at']?.toString() ?? '')?.toUtc() ??
          now,
    );
  }
}

class AtelierCmsItemRecord {
  final String id;
  final String collectionId;
  final String projectId;
  final String slug;
  final VarianCollectionEntry entry;
  final DateTime? publishedAt;
  final DateTime createdAt;
  final DateTime updatedAt;

  const AtelierCmsItemRecord({
    required this.id,
    required this.collectionId,
    required this.projectId,
    required this.slug,
    required this.entry,
    this.publishedAt,
    required this.createdAt,
    required this.updatedAt,
  });

  bool get isPublished => !entry.draft;
  String get statusWire => entry.draft ? 'draft' : 'published';

  AtelierCmsItemRecord copyWith({
    String? id,
    String? collectionId,
    String? projectId,
    String? slug,
    VarianCollectionEntry? entry,
    Object? publishedAt = _sentinel,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) => AtelierCmsItemRecord(
    id: id ?? this.id,
    collectionId: collectionId ?? this.collectionId,
    projectId: projectId ?? this.projectId,
    slug: slug ?? this.slug,
    entry: entry ?? this.entry,
    publishedAt: publishedAt == _sentinel
        ? this.publishedAt
        : publishedAt as DateTime?,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'collectionId': collectionId,
    'projectId': projectId,
    'slug': slug,
    'entry': entry.toJson(),
    'publishedAt': publishedAt?.toUtc().toIso8601String(),
    'createdAt': createdAt.toUtc().toIso8601String(),
    'updatedAt': updatedAt.toUtc().toIso8601String(),
  };

  factory AtelierCmsItemRecord.fromJson(Map<String, dynamic> json) {
    final now = DateTime.now().toUtc();
    final rawEntry = json['entry'];
    return AtelierCmsItemRecord(
      id: json['id']?.toString() ?? '',
      collectionId: json['collectionId']?.toString() ?? '',
      projectId: json['projectId']?.toString() ?? '',
      slug: json['slug']?.toString() ?? '',
      entry: rawEntry is Map
          ? VarianCollectionEntry.fromJson(
              rawEntry.map((k, v) => MapEntry(k.toString(), v)),
            )
          : const VarianCollectionEntry(id: '', values: {}),
      publishedAt: DateTime.tryParse(
        json['publishedAt']?.toString() ?? '',
      )?.toUtc(),
      createdAt:
          DateTime.tryParse(json['createdAt']?.toString() ?? '')?.toUtc() ??
          now,
      updatedAt:
          DateTime.tryParse(json['updatedAt']?.toString() ?? '')?.toUtc() ??
          now,
    );
  }

  factory AtelierCmsItemRecord.fromSupabaseRow(Map<String, dynamic> row) {
    final now = DateTime.now().toUtc();
    final id = row['id']?.toString() ?? '';
    final slug = row['slug']?.toString() ?? '';
    final rawValues = row['values_json'] is Map
        ? Map<String, dynamic>.from(row['values_json'] as Map)
        : <String, dynamic>{};
    final status = row['status']?.toString() ?? 'draft';
    final isDraft = status != 'published';
    final mergedValues = <String, dynamic>{
      ...rawValues,
      if (slug.isNotEmpty && !rawValues.containsKey('slug')) 'slug': slug,
    };
    return AtelierCmsItemRecord(
      id: id,
      collectionId: row['collection_id']?.toString() ?? '',
      projectId: row['project_id']?.toString() ?? '',
      slug: slug,
      entry: VarianCollectionEntry(
        id: id,
        values: mergedValues,
        draft: isDraft,
      ),
      publishedAt: DateTime.tryParse(
        row['published_at']?.toString() ?? '',
      )?.toUtc(),
      createdAt:
          DateTime.tryParse(row['created_at']?.toString() ?? '')?.toUtc() ??
          now,
      updatedAt:
          DateTime.tryParse(row['updated_at']?.toString() ?? '')?.toUtc() ??
          now,
    );
  }

  static const Object _sentinel = Object();
}

/// Injectable remote gateway for Supabase `public.cms_collections` and
/// `public.cms_items`.
abstract class AtelierCmsRemoteGateway {
  bool get isAuthenticated;
  String? get currentUserId;

  Future<List<AtelierCmsCollectionRecord>> listCollections(String projectId);

  Future<AtelierCmsCollectionRecord> upsertCollection({
    required String projectId,
    String? id,
    required VarianCollection collection,
  });

  Future<void> deleteCollection({
    required String projectId,
    required String collectionId,
  });

  Future<List<AtelierCmsItemRecord>> listItems({
    required String projectId,
    required String collectionId,
  });

  Future<AtelierCmsItemRecord> upsertItem({
    required String projectId,
    required String collectionId,
    String? id,
    required String slug,
    required VarianCollectionEntry entry,
  });

  Future<void> deleteItem({required String projectId, required String itemId});
}

/// Production Supabase implementation of [AtelierCmsRemoteGateway].
class SupabaseAtelierCmsRemoteGateway implements AtelierCmsRemoteGateway {
  final SupabaseClient? _client;

  const SupabaseAtelierCmsRemoteGateway(this._client);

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
      throw const AtelierCmsAccessException(
        code: '42501',
        message: 'Sign in is required to sync Atelier CMS collections.',
      );
    }
    return client;
  }

  @override
  Future<List<AtelierCmsCollectionRecord>> listCollections(
    String projectId,
  ) async {
    final client = _requireClient();
    try {
      final rows = await client
          .from('cms_collections')
          .select()
          .eq('project_id', projectId)
          .order('updated_at', ascending: false);
      return (rows as List<dynamic>)
          .whereType<Map>()
          .map(
            (row) => AtelierCmsCollectionRecord.fromSupabaseRow(
              Map<String, dynamic>.from(row),
            ),
          )
          .toList(growable: false);
    } on PostgrestException catch (error) {
      _rethrowPostgrest(error);
    }
  }

  @override
  Future<AtelierCmsCollectionRecord> upsertCollection({
    required String projectId,
    String? id,
    required VarianCollection collection,
  }) async {
    final client = _requireClient();
    final userId = currentUserId!;
    final payload = <String, dynamic>{
      if (id != null && id.trim().isNotEmpty) 'id': id.trim(),
      'project_id': projectId,
      'slug': collection.slug,
      'name': collection.title.trim(),
      'schema_json': {
        'fields': [for (final f in collection.fields) f.toJson()],
        'metadata': collection.metadata,
      },
      'source_json': collection.source.toJson(),
      'created_by': userId,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };
    try {
      final row = await client
          .from('cms_collections')
          .upsert(payload, onConflict: 'project_id,slug')
          .select()
          .single();
      return AtelierCmsCollectionRecord.fromSupabaseRow(
        Map<String, dynamic>.from(row),
      );
    } on PostgrestException catch (error) {
      _rethrowPostgrest(error);
    }
  }

  @override
  Future<void> deleteCollection({
    required String projectId,
    required String collectionId,
  }) async {
    final client = _requireClient();
    try {
      await client
          .from('cms_collections')
          .delete()
          .eq('project_id', projectId)
          .eq('id', collectionId);
    } on PostgrestException catch (error) {
      _rethrowPostgrest(error);
    }
  }

  @override
  Future<List<AtelierCmsItemRecord>> listItems({
    required String projectId,
    required String collectionId,
  }) async {
    final client = _requireClient();
    try {
      final rows = await client
          .from('cms_items')
          .select()
          .eq('project_id', projectId)
          .eq('collection_id', collectionId)
          .order('updated_at', ascending: false);
      return (rows as List<dynamic>)
          .whereType<Map>()
          .map(
            (row) => AtelierCmsItemRecord.fromSupabaseRow(
              Map<String, dynamic>.from(row),
            ),
          )
          .toList(growable: false);
    } on PostgrestException catch (error) {
      _rethrowPostgrest(error);
    }
  }

  @override
  Future<AtelierCmsItemRecord> upsertItem({
    required String projectId,
    required String collectionId,
    String? id,
    required String slug,
    required VarianCollectionEntry entry,
  }) async {
    final client = _requireClient();
    final userId = currentUserId!;
    final nowIso = DateTime.now().toUtc().toIso8601String();
    final status = entry.draft ? 'draft' : 'published';
    final payload = <String, dynamic>{
      if (id != null && id.trim().isNotEmpty) 'id': id.trim(),
      'collection_id': collectionId,
      'project_id': projectId,
      'slug': slug.trim(),
      'values_json': entry.values,
      'status': status,
      'published_at': entry.draft ? null : nowIso,
      'created_by': userId,
      'updated_at': nowIso,
    };
    try {
      final row = await client
          .from('cms_items')
          .upsert(payload, onConflict: 'collection_id,slug')
          .select()
          .single();
      return AtelierCmsItemRecord.fromSupabaseRow(
        Map<String, dynamic>.from(row),
      );
    } on PostgrestException catch (error) {
      _rethrowPostgrest(error);
    }
  }

  @override
  Future<void> deleteItem({
    required String projectId,
    required String itemId,
  }) async {
    final client = _requireClient();
    try {
      await client
          .from('cms_items')
          .delete()
          .eq('project_id', projectId)
          .eq('id', itemId);
    } on PostgrestException catch (error) {
      _rethrowPostgrest(error);
    }
  }

  Never _rethrowPostgrest(PostgrestException error) {
    final code = error.code ?? '';
    if (code == '42501' ||
        code == '22023' ||
        code == '23514' ||
        code == '23505') {
      throw AtelierCmsAccessException(code: code, message: error.message);
    }
    throw error;
  }
}

/// Local cache abstraction for guest/offline Atelier CMS persistence.
abstract class AtelierCmsLocalStore {
  Future<List<AtelierCmsCollectionRecord>> loadCollections({
    required String scopeKey,
    required String projectId,
  });

  Future<void> saveCollections(
    List<AtelierCmsCollectionRecord> collections, {
    required String scopeKey,
    required String projectId,
  });

  Future<List<AtelierCmsItemRecord>> loadItems({
    required String scopeKey,
    required String projectId,
    required String collectionId,
  });

  Future<void> saveItems(
    List<AtelierCmsItemRecord> items, {
    required String scopeKey,
    required String projectId,
    required String collectionId,
  });
}

class SharedPreferencesAtelierCmsLocalStore implements AtelierCmsLocalStore {
  static const String _collectionsPrefix = 'ccs_atelier_cms_collections_';
  static const String _itemsPrefix = 'ccs_atelier_cms_items_';

  final Future<SharedPreferences> Function() _prefsLoader;

  const SharedPreferencesAtelierCmsLocalStore({
    Future<SharedPreferences> Function()? prefsLoader,
  }) : _prefsLoader = prefsLoader ?? SharedPreferences.getInstance;

  String _collectionsKey(String scopeKey, String projectId) =>
      '$_collectionsPrefix${scopeKey}_$projectId';

  String _itemsKey(String scopeKey, String projectId, String collectionId) =>
      '$_itemsPrefix${scopeKey}_${projectId}_$collectionId';

  @override
  Future<List<AtelierCmsCollectionRecord>> loadCollections({
    required String scopeKey,
    required String projectId,
  }) async {
    final prefs = await _prefsLoader();
    final raw = prefs.getString(_collectionsKey(scopeKey, projectId));
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return List<AtelierCmsCollectionRecord>.unmodifiable([
        for (final item in decoded.whereType<Map>())
          AtelierCmsCollectionRecord.fromJson(Map<String, dynamic>.from(item)),
      ]);
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<void> saveCollections(
    List<AtelierCmsCollectionRecord> collections, {
    required String scopeKey,
    required String projectId,
  }) async {
    final prefs = await _prefsLoader();
    await prefs.setString(
      _collectionsKey(scopeKey, projectId),
      jsonEncode(collections.map((c) => c.toJson()).toList(growable: false)),
    );
  }

  @override
  Future<List<AtelierCmsItemRecord>> loadItems({
    required String scopeKey,
    required String projectId,
    required String collectionId,
  }) async {
    final prefs = await _prefsLoader();
    final raw = prefs.getString(_itemsKey(scopeKey, projectId, collectionId));
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return List<AtelierCmsItemRecord>.unmodifiable([
        for (final item in decoded.whereType<Map>())
          AtelierCmsItemRecord.fromJson(Map<String, dynamic>.from(item)),
      ]);
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<void> saveItems(
    List<AtelierCmsItemRecord> items, {
    required String scopeKey,
    required String projectId,
    required String collectionId,
  }) async {
    final prefs = await _prefsLoader();
    await prefs.setString(
      _itemsKey(scopeKey, projectId, collectionId),
      jsonEncode(items.map((item) => item.toJson()).toList(growable: false)),
    );
  }
}

/// Repository coordinating Supabase `cms_collections`/`cms_items` persistence
/// with offline/guest local caching.
class AtelierCmsRepository {
  static const String guestNotice =
      'Saved locally in guest mode; sign in to sync CMS collections.';
  static const String offlineNotice =
      'Saved locally while offline; cloud CMS sync pending.';

  static final RegExp _itemSlugPattern = RegExp(
    r'^[A-Za-z0-9][A-Za-z0-9_-]{0,127}$',
  );

  final AtelierCmsRemoteGateway? remoteGateway;
  final AtelierCmsLocalStore _localStore;
  final LocalStorageService? localStorageService;
  final Uuid _uuid;

  AtelierCmsRepository({
    this.remoteGateway,
    AtelierCmsLocalStore? localStore,
    this.localStorageService,
    Uuid? uuid,
  }) : _localStore =
           localStore ?? const SharedPreferencesAtelierCmsLocalStore(),
       _uuid = uuid ?? const Uuid();

  bool get isAuthenticated => remoteGateway?.isAuthenticated == true;

  String get _scopeKey =>
      isAuthenticated ? (remoteGateway!.currentUserId ?? 'guest') : 'guest';

  Future<List<AtelierCmsCollectionRecord>> listCollections(
    String projectId,
  ) async {
    final normalizedProject = _requireProjectId(projectId);
    final scopeKey = _scopeKey;
    if (!isAuthenticated) {
      return _localStore.loadCollections(
        scopeKey: scopeKey,
        projectId: normalizedProject,
      );
    }
    try {
      final remote = await remoteGateway!.listCollections(normalizedProject);
      await _localStore.saveCollections(
        remote,
        scopeKey: scopeKey,
        projectId: normalizedProject,
      );
      return remote;
    } on AtelierCmsAccessException {
      rethrow;
    } catch (_) {
      return _localStore.loadCollections(
        scopeKey: scopeKey,
        projectId: normalizedProject,
      );
    }
  }

  Future<AtelierCmsSaveResult<AtelierCmsCollectionRecord>> saveCollection({
    required String projectId,
    String? id,
    required VarianCollection collection,
  }) async {
    final normalizedProject = _requireProjectId(projectId);
    final validationErrors = collection.validate();
    if (validationErrors.isNotEmpty) {
      throw ArgumentError.value(
        collection.slug,
        'collection',
        validationErrors.join(' '),
      );
    }

    final scopeKey = _scopeKey;
    if (!isAuthenticated) {
      final local = await _upsertCollectionLocally(
        scopeKey: scopeKey,
        projectId: normalizedProject,
        id: id,
        collection: collection,
      );
      return AtelierCmsSaveResult(
        value: local,
        syncStatus: AtelierCmsSyncStatus.localOnlyGuest,
        notice: guestNotice,
      );
    }

    try {
      final saved = await remoteGateway!.upsertCollection(
        projectId: normalizedProject,
        id: id,
        collection: collection,
      );
      await _cacheCollection(saved, scopeKey: scopeKey);
      return AtelierCmsSaveResult(
        value: saved,
        syncStatus: AtelierCmsSyncStatus.synced,
      );
    } on AtelierCmsAccessException {
      rethrow;
    } on PostgrestException {
      rethrow;
    } catch (_) {
      final local = await _upsertCollectionLocally(
        scopeKey: scopeKey,
        projectId: normalizedProject,
        id: id,
        collection: collection,
      );
      return AtelierCmsSaveResult(
        value: local,
        syncStatus: AtelierCmsSyncStatus.localOnlyOffline,
        notice: offlineNotice,
      );
    }
  }

  Future<void> deleteCollection({
    required String projectId,
    required String collectionId,
  }) async {
    final normalizedProject = _requireProjectId(projectId);
    final normalizedId = collectionId.trim();
    if (normalizedId.isEmpty) {
      throw ArgumentError.value(collectionId, 'collectionId', 'Required.');
    }
    final scopeKey = _scopeKey;
    if (isAuthenticated) {
      try {
        await remoteGateway!.deleteCollection(
          projectId: normalizedProject,
          collectionId: normalizedId,
        );
      } on AtelierCmsAccessException {
        rethrow;
      } catch (_) {
        // Offline fallback updates local store below.
      }
    }
    final existing = await _localStore.loadCollections(
      scopeKey: scopeKey,
      projectId: normalizedProject,
    );
    await _localStore.saveCollections(
      existing.where((c) => c.id != normalizedId).toList(growable: false),
      scopeKey: scopeKey,
      projectId: normalizedProject,
    );
    await _localStore.saveItems(
      const [],
      scopeKey: scopeKey,
      projectId: normalizedProject,
      collectionId: normalizedId,
    );
  }

  Future<List<AtelierCmsItemRecord>> listItems({
    required String projectId,
    required String collectionId,
  }) async {
    final normalizedProject = _requireProjectId(projectId);
    final normalizedCollection = collectionId.trim();
    if (normalizedCollection.isEmpty) return const [];
    final scopeKey = _scopeKey;
    if (!isAuthenticated) {
      return _localStore.loadItems(
        scopeKey: scopeKey,
        projectId: normalizedProject,
        collectionId: normalizedCollection,
      );
    }
    try {
      final remote = await remoteGateway!.listItems(
        projectId: normalizedProject,
        collectionId: normalizedCollection,
      );
      await _localStore.saveItems(
        remote,
        scopeKey: scopeKey,
        projectId: normalizedProject,
        collectionId: normalizedCollection,
      );
      return remote;
    } on AtelierCmsAccessException {
      rethrow;
    } catch (_) {
      return _localStore.loadItems(
        scopeKey: scopeKey,
        projectId: normalizedProject,
        collectionId: normalizedCollection,
      );
    }
  }

  Future<AtelierCmsSaveResult<AtelierCmsItemRecord>> saveItem({
    required String projectId,
    required String collectionId,
    String? id,
    required String slug,
    required VarianCollectionEntry entry,
    VarianCollection? schema,
  }) async {
    final normalizedProject = _requireProjectId(projectId);
    final normalizedCollection = collectionId.trim();
    if (normalizedCollection.isEmpty) {
      throw ArgumentError.value(collectionId, 'collectionId', 'Required.');
    }
    final normalizedSlug = slug.trim();
    if (!_itemSlugPattern.hasMatch(normalizedSlug)) {
      throw ArgumentError.value(
        slug,
        'slug',
        'CMS item slug must match ^[A-Za-z0-9][A-Za-z0-9_-]{0,127}\$.',
      );
    }
    if (schema != null) {
      final entryErrors = validateCollectionEntry(schema, entry);
      if (entryErrors.isNotEmpty) {
        throw ArgumentError.value(entry.id, 'entry', entryErrors.join(' '));
      }
    }

    final scopeKey = _scopeKey;
    if (!isAuthenticated) {
      final local = await _upsertItemLocally(
        scopeKey: scopeKey,
        projectId: normalizedProject,
        collectionId: normalizedCollection,
        id: id,
        slug: normalizedSlug,
        entry: entry,
      );
      return AtelierCmsSaveResult(
        value: local,
        syncStatus: AtelierCmsSyncStatus.localOnlyGuest,
        notice: guestNotice,
      );
    }

    try {
      final saved = await remoteGateway!.upsertItem(
        projectId: normalizedProject,
        collectionId: normalizedCollection,
        id: id,
        slug: normalizedSlug,
        entry: entry,
      );
      await _cacheItem(saved, scopeKey: scopeKey);
      return AtelierCmsSaveResult(
        value: saved,
        syncStatus: AtelierCmsSyncStatus.synced,
      );
    } on AtelierCmsAccessException {
      rethrow;
    } on PostgrestException {
      rethrow;
    } catch (_) {
      final local = await _upsertItemLocally(
        scopeKey: scopeKey,
        projectId: normalizedProject,
        collectionId: normalizedCollection,
        id: id,
        slug: normalizedSlug,
        entry: entry,
      );
      return AtelierCmsSaveResult(
        value: local,
        syncStatus: AtelierCmsSyncStatus.localOnlyOffline,
        notice: offlineNotice,
      );
    }
  }

  Future<void> deleteItem({
    required String projectId,
    required String collectionId,
    required String itemId,
  }) async {
    final normalizedProject = _requireProjectId(projectId);
    final normalizedCollection = collectionId.trim();
    final normalizedItem = itemId.trim();
    if (normalizedCollection.isEmpty || normalizedItem.isEmpty) {
      throw ArgumentError('collectionId and itemId must be non-empty.');
    }
    final scopeKey = _scopeKey;
    if (isAuthenticated) {
      try {
        await remoteGateway!.deleteItem(
          projectId: normalizedProject,
          itemId: normalizedItem,
        );
      } on AtelierCmsAccessException {
        rethrow;
      } catch (_) {
        // Offline fallback updates local store below.
      }
    }
    final existing = await _localStore.loadItems(
      scopeKey: scopeKey,
      projectId: normalizedProject,
      collectionId: normalizedCollection,
    );
    await _localStore.saveItems(
      existing.where((item) => item.id != normalizedItem).toList(),
      scopeKey: scopeKey,
      projectId: normalizedProject,
      collectionId: normalizedCollection,
    );
  }

  /// Loads all collections and their entries keyed by collection slug for
  /// direct consumption by `AtelierSiteCompiler` and `DevFrameworkCodegen`.
  Future<Map<String, List<VarianCollectionEntry>>> loadSiteCmsData(
    String projectId, {
    bool publishedOnly = true,
  }) async {
    final collections = await listCollections(projectId);
    final result = <String, List<VarianCollectionEntry>>{};
    for (final col in collections) {
      final items = await listItems(projectId: projectId, collectionId: col.id);
      final entries = <VarianCollectionEntry>[];
      for (final item in items) {
        if (publishedOnly && item.entry.draft) continue;
        final values = <String, dynamic>{
          ...item.entry.values,
          if (!item.entry.values.containsKey('slug')) 'slug': item.slug,
        };
        entries.add(
          VarianCollectionEntry(
            id: item.id,
            values: values,
            draft: item.entry.draft,
          ),
        );
      }
      result[col.slug] = List<VarianCollectionEntry>.unmodifiable(entries);
    }
    return Map<String, List<VarianCollectionEntry>>.unmodifiable(result);
  }

  Future<AtelierCmsCollectionRecord> _upsertCollectionLocally({
    required String scopeKey,
    required String projectId,
    String? id,
    required VarianCollection collection,
  }) async {
    final existingList = await _localStore.loadCollections(
      scopeKey: scopeKey,
      projectId: projectId,
    );
    AtelierCmsCollectionRecord? existing;
    for (final item in existingList) {
      if ((id != null && item.id == id) || item.slug == collection.slug) {
        existing = item;
        break;
      }
    }
    final now = DateTime.now().toUtc();
    final record = AtelierCmsCollectionRecord(
      id:
          existing?.id ??
          (id?.trim().isNotEmpty == true ? id!.trim() : _uuid.v4()),
      projectId: projectId,
      collection: collection,
      createdAt: existing?.createdAt ?? now,
      updatedAt: now,
    );
    await _cacheCollection(record, scopeKey: scopeKey);
    return record;
  }

  Future<void> _cacheCollection(
    AtelierCmsCollectionRecord record, {
    required String scopeKey,
  }) async {
    final existing = await _localStore.loadCollections(
      scopeKey: scopeKey,
      projectId: record.projectId,
    );
    final next = <AtelierCmsCollectionRecord>[
      record,
      for (final item in existing)
        if (item.id != record.id && item.slug != record.slug) item,
    ];
    await _localStore.saveCollections(
      next,
      scopeKey: scopeKey,
      projectId: record.projectId,
    );
  }

  Future<AtelierCmsItemRecord> _upsertItemLocally({
    required String scopeKey,
    required String projectId,
    required String collectionId,
    String? id,
    required String slug,
    required VarianCollectionEntry entry,
  }) async {
    final existingList = await _localStore.loadItems(
      scopeKey: scopeKey,
      projectId: projectId,
      collectionId: collectionId,
    );
    AtelierCmsItemRecord? existing;
    for (final item in existingList) {
      if ((id != null && item.id == id) || item.slug == slug) {
        existing = item;
        break;
      }
    }
    final now = DateTime.now().toUtc();
    final itemId =
        existing?.id ??
        (id?.trim().isNotEmpty == true
            ? id!.trim()
            : (entry.id.trim().isNotEmpty ? entry.id.trim() : _uuid.v4()));
    final mergedValues = <String, dynamic>{
      ...entry.values,
      if (!entry.values.containsKey('slug')) 'slug': slug,
    };
    final record = AtelierCmsItemRecord(
      id: itemId,
      collectionId: collectionId,
      projectId: projectId,
      slug: slug,
      entry: VarianCollectionEntry(
        id: itemId,
        values: mergedValues,
        draft: entry.draft,
      ),
      publishedAt: entry.draft ? null : (existing?.publishedAt ?? now),
      createdAt: existing?.createdAt ?? now,
      updatedAt: now,
    );
    await _cacheItem(record, scopeKey: scopeKey);
    return record;
  }

  Future<void> _cacheItem(
    AtelierCmsItemRecord record, {
    required String scopeKey,
  }) async {
    final existing = await _localStore.loadItems(
      scopeKey: scopeKey,
      projectId: record.projectId,
      collectionId: record.collectionId,
    );
    final next = <AtelierCmsItemRecord>[
      record,
      for (final item in existing)
        if (item.id != record.id && item.slug != record.slug) item,
    ];
    await _localStore.saveItems(
      next,
      scopeKey: scopeKey,
      projectId: record.projectId,
      collectionId: record.collectionId,
    );
  }

  String _requireProjectId(String projectId) {
    final trimmed = projectId.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError.value(projectId, 'projectId', 'Required.');
    }
    return trimmed;
  }
}

final atelierCmsRepositoryProvider = Provider<AtelierCmsRepository>((ref) {
  final client = ref.watch(supabaseClientProvider);
  final localStorage = ref.watch(localStorageServiceProvider);
  return AtelierCmsRepository(
    remoteGateway: SupabaseAtelierCmsRemoteGateway(client),
    localStorageService: localStorage,
  );
});
