import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../data/local/local_storage_service.dart';
import '../../../data/remote/supabase_service.dart';
import '../../canvas/state/autosave_controller.dart';

/// Thrown when a Forms Inbox operation fails authorization or validation
/// (fail-closed: never silently hidden as an offline fallback).
class AtelierFormsAccessException implements Exception {
  final String code;
  final String message;

  const AtelierFormsAccessException({
    required this.code,
    required this.message,
  });

  @override
  String toString() => 'AtelierFormsAccessException($code): $message';
}

enum AtelierFormSubmissionStatus {
  newSubmission('new', 'New'),
  read('read', 'Read'),
  archived('archived', 'Archived'),
  spam('spam', 'Spam');

  final String wireName;
  final String label;

  const AtelierFormSubmissionStatus(this.wireName, this.label);

  static AtelierFormSubmissionStatus fromWireName(String? raw) =>
      switch (raw?.trim().toLowerCase()) {
        'read' => AtelierFormSubmissionStatus.read,
        'archived' => AtelierFormSubmissionStatus.archived,
        'spam' => AtelierFormSubmissionStatus.spam,
        _ => AtelierFormSubmissionStatus.newSubmission,
      };
}

class AtelierFormSubmission {
  final String id;
  final String projectId;
  final String pageId;
  final String formName;
  final Map<String, dynamic> payload;
  final String ipHash;
  final AtelierFormSubmissionStatus status;
  final DateTime createdAt;

  const AtelierFormSubmission({
    required this.id,
    required this.projectId,
    this.pageId = '',
    required this.formName,
    this.payload = const {},
    this.ipHash = '',
    this.status = AtelierFormSubmissionStatus.newSubmission,
    required this.createdAt,
  });

  AtelierFormSubmission copyWith({
    String? id,
    String? projectId,
    String? pageId,
    String? formName,
    Map<String, dynamic>? payload,
    String? ipHash,
    AtelierFormSubmissionStatus? status,
    DateTime? createdAt,
  }) => AtelierFormSubmission(
    id: id ?? this.id,
    projectId: projectId ?? this.projectId,
    pageId: pageId ?? this.pageId,
    formName: formName ?? this.formName,
    payload: payload ?? this.payload,
    ipHash: ipHash ?? this.ipHash,
    status: status ?? this.status,
    createdAt: createdAt ?? this.createdAt,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'projectId': projectId,
    'pageId': pageId,
    'formName': formName,
    'payload': payload,
    'ipHash': ipHash,
    'status': status.wireName,
    'createdAt': createdAt.toUtc().toIso8601String(),
  };

  factory AtelierFormSubmission.fromJson(Map<String, dynamic> json) {
    final rawPayload = json['payload'];
    return AtelierFormSubmission(
      id: json['id']?.toString() ?? '',
      projectId: json['projectId']?.toString() ?? '',
      pageId: json['pageId']?.toString() ?? '',
      formName: json['formName']?.toString() ?? 'Form',
      payload: rawPayload is Map
          ? rawPayload.map((k, v) => MapEntry(k.toString(), v))
          : const {},
      ipHash: json['ipHash']?.toString() ?? '',
      status: AtelierFormSubmissionStatus.fromWireName(
        json['status']?.toString(),
      ),
      createdAt:
          DateTime.tryParse(json['createdAt']?.toString() ?? '')?.toUtc() ??
          DateTime.now().toUtc(),
    );
  }

  factory AtelierFormSubmission.fromSupabaseRow(Map<String, dynamic> row) {
    final rawPayload = row['payload_json'];
    return AtelierFormSubmission(
      id: row['id']?.toString() ?? '',
      projectId: row['project_id']?.toString() ?? '',
      pageId: row['page_id']?.toString() ?? '',
      formName: row['form_name']?.toString() ?? 'Form',
      payload: rawPayload is Map
          ? rawPayload.map((k, v) => MapEntry(k.toString(), v))
          : const {},
      ipHash: row['ip_hash']?.toString() ?? '',
      status: AtelierFormSubmissionStatus.fromWireName(
        row['status']?.toString(),
      ),
      createdAt:
          DateTime.tryParse(row['created_at']?.toString() ?? '')?.toUtc() ??
          DateTime.now().toUtc(),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is AtelierFormSubmission &&
      other.id == id &&
      other.projectId == projectId &&
      other.pageId == pageId &&
      other.formName == formName &&
      other.ipHash == ipHash &&
      other.status == status &&
      other.createdAt == createdAt;

  @override
  int get hashCode =>
      Object.hash(id, projectId, pageId, formName, ipHash, status, createdAt);
}

/// Injectable remote gateway for `public.atelier_form_submissions`.
///
/// Deliberately omits `insert` — public form intake happens exclusively via
/// the `form-submit` Edge Function using service-role credentials.
abstract class AtelierFormsRemoteGateway {
  bool get isAuthenticated;
  String? get currentUserId;

  Future<List<AtelierFormSubmission>> listSubmissions(
    String projectId, {
    AtelierFormSubmissionStatus? statusFilter,
    int limit = 200,
  });

  Future<AtelierFormSubmission> updateStatus({
    required String projectId,
    required String submissionId,
    required AtelierFormSubmissionStatus status,
  });

  Future<void> deleteSubmission({
    required String projectId,
    required String submissionId,
  });
}

class SupabaseAtelierFormsRemoteGateway implements AtelierFormsRemoteGateway {
  final SupabaseClient? _client;

  const SupabaseAtelierFormsRemoteGateway(this._client);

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
      throw const AtelierFormsAccessException(
        code: '42501',
        message: 'Sign in is required to inspect form submissions.',
      );
    }
    return client;
  }

  @override
  Future<List<AtelierFormSubmission>> listSubmissions(
    String projectId, {
    AtelierFormSubmissionStatus? statusFilter,
    int limit = 200,
  }) async {
    final client = _requireClient();
    final safeLimit = limit.clamp(1, 500);
    try {
      var query = client
          .from('atelier_form_submissions')
          .select()
          .eq('project_id', projectId);
      if (statusFilter != null) {
        query = query.eq('status', statusFilter.wireName);
      }
      final rows = await query
          .order('created_at', ascending: false)
          .limit(safeLimit);
      return (rows as List<dynamic>)
          .whereType<Map>()
          .map(
            (row) => AtelierFormSubmission.fromSupabaseRow(
              Map<String, dynamic>.from(row),
            ),
          )
          .toList(growable: false);
    } on PostgrestException catch (error) {
      _rethrowPostgrest(error);
    }
  }

  @override
  Future<AtelierFormSubmission> updateStatus({
    required String projectId,
    required String submissionId,
    required AtelierFormSubmissionStatus status,
  }) async {
    final client = _requireClient();
    try {
      final row = await client
          .from('atelier_form_submissions')
          .update({'status': status.wireName})
          .eq('project_id', projectId)
          .eq('id', submissionId)
          .select()
          .single();
      return AtelierFormSubmission.fromSupabaseRow(
        Map<String, dynamic>.from(row),
      );
    } on PostgrestException catch (error) {
      _rethrowPostgrest(error);
    }
  }

  @override
  Future<void> deleteSubmission({
    required String projectId,
    required String submissionId,
  }) async {
    final client = _requireClient();
    try {
      await client
          .from('atelier_form_submissions')
          .delete()
          .eq('project_id', projectId)
          .eq('id', submissionId);
    } on PostgrestException catch (error) {
      _rethrowPostgrest(error);
    }
  }

  Never _rethrowPostgrest(PostgrestException error) {
    final code = error.code ?? '';
    if (code == '42501' || code == '22023' || code == '23514') {
      throw AtelierFormsAccessException(code: code, message: error.message);
    }
    throw error;
  }
}

abstract class AtelierFormsLocalStore {
  Future<List<AtelierFormSubmission>> loadSubmissions({
    required String scopeKey,
    required String projectId,
  });

  Future<void> saveSubmissions(
    List<AtelierFormSubmission> submissions, {
    required String scopeKey,
    required String projectId,
  });
}

class SharedPreferencesAtelierFormsLocalStore
    implements AtelierFormsLocalStore {
  static const String _submissionsPrefix = 'ccs_atelier_form_submissions_';

  final Future<SharedPreferences> Function() _prefsLoader;

  const SharedPreferencesAtelierFormsLocalStore({
    Future<SharedPreferences> Function()? prefsLoader,
  }) : _prefsLoader = prefsLoader ?? SharedPreferences.getInstance;

  String _key(String scopeKey, String projectId) =>
      '$_submissionsPrefix${scopeKey}_$projectId';

  @override
  Future<List<AtelierFormSubmission>> loadSubmissions({
    required String scopeKey,
    required String projectId,
  }) async {
    final prefs = await _prefsLoader();
    final raw = prefs.getString(_key(scopeKey, projectId));
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return List<AtelierFormSubmission>.unmodifiable([
        for (final item in decoded.whereType<Map>())
          AtelierFormSubmission.fromJson(Map<String, dynamic>.from(item)),
      ]);
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<void> saveSubmissions(
    List<AtelierFormSubmission> submissions, {
    required String scopeKey,
    required String projectId,
  }) async {
    final prefs = await _prefsLoader();
    await prefs.setString(
      _key(scopeKey, projectId),
      jsonEncode(submissions.map((s) => s.toJson()).toList(growable: false)),
    );
  }
}

/// Repository for reading, triaging, and deleting Atelier Form submissions
/// with Supabase online sync and guest/offline local fallback.
class AtelierFormsRepository {
  final AtelierFormsRemoteGateway? remoteGateway;
  final AtelierFormsLocalStore _localStore;
  final LocalStorageService? localStorageService;

  AtelierFormsRepository({
    this.remoteGateway,
    AtelierFormsLocalStore? localStore,
    this.localStorageService,
  }) : _localStore =
           localStore ?? const SharedPreferencesAtelierFormsLocalStore();

  bool get isAuthenticated => remoteGateway?.isAuthenticated == true;

  String get _scopeKey =>
      isAuthenticated ? (remoteGateway!.currentUserId ?? 'guest') : 'guest';

  Future<List<AtelierFormSubmission>> listSubmissions(
    String projectId, {
    AtelierFormSubmissionStatus? statusFilter,
    int limit = 200,
  }) async {
    final normalizedProject = _requireProjectId(projectId);
    final scopeKey = _scopeKey;
    final safeLimit = limit.clamp(1, 500);

    if (!isAuthenticated) {
      final cached = await _localStore.loadSubmissions(
        scopeKey: scopeKey,
        projectId: normalizedProject,
      );
      return _filterAndCap(
        cached,
        statusFilter: statusFilter,
        limit: safeLimit,
      );
    }

    try {
      final remote = await remoteGateway!.listSubmissions(
        normalizedProject,
        statusFilter: statusFilter,
        limit: safeLimit,
      );
      if (statusFilter == null) {
        await _localStore.saveSubmissions(
          remote,
          scopeKey: scopeKey,
          projectId: normalizedProject,
        );
      }
      return remote;
    } on AtelierFormsAccessException {
      rethrow;
    } catch (_) {
      final cached = await _localStore.loadSubmissions(
        scopeKey: scopeKey,
        projectId: normalizedProject,
      );
      return _filterAndCap(
        cached,
        statusFilter: statusFilter,
        limit: safeLimit,
      );
    }
  }

  Future<AtelierFormSubmission> updateStatus({
    required String projectId,
    required String submissionId,
    required AtelierFormSubmissionStatus status,
  }) async {
    final normalizedProject = _requireProjectId(projectId);
    final normalizedId = submissionId.trim();
    if (normalizedId.isEmpty) {
      throw ArgumentError.value(submissionId, 'submissionId', 'Required.');
    }
    final scopeKey = _scopeKey;

    if (isAuthenticated) {
      try {
        final updated = await remoteGateway!.updateStatus(
          projectId: normalizedProject,
          submissionId: normalizedId,
          status: status,
        );
        await _upsertLocalCache(updated, scopeKey: scopeKey);
        return updated;
      } on AtelierFormsAccessException {
        rethrow;
      } catch (_) {
        // Offline fallback updates local cache below.
      }
    }

    final existing = await _localStore.loadSubmissions(
      scopeKey: scopeKey,
      projectId: normalizedProject,
    );
    AtelierFormSubmission? updated;
    final next = <AtelierFormSubmission>[];
    for (final item in existing) {
      if (item.id == normalizedId) {
        updated = item.copyWith(status: status);
        next.add(updated);
      } else {
        next.add(item);
      }
    }
    if (updated == null) {
      throw StateError('Form submission "$normalizedId" not found.');
    }
    await _localStore.saveSubmissions(
      next,
      scopeKey: scopeKey,
      projectId: normalizedProject,
    );
    return updated;
  }

  Future<void> deleteSubmission({
    required String projectId,
    required String submissionId,
  }) async {
    final normalizedProject = _requireProjectId(projectId);
    final normalizedId = submissionId.trim();
    if (normalizedId.isEmpty) {
      throw ArgumentError.value(submissionId, 'submissionId', 'Required.');
    }
    final scopeKey = _scopeKey;

    if (isAuthenticated) {
      try {
        await remoteGateway!.deleteSubmission(
          projectId: normalizedProject,
          submissionId: normalizedId,
        );
      } on AtelierFormsAccessException {
        rethrow;
      } catch (_) {
        // Offline fallback updates local cache below.
      }
    }

    final existing = await _localStore.loadSubmissions(
      scopeKey: scopeKey,
      projectId: normalizedProject,
    );
    await _localStore.saveSubmissions(
      existing.where((item) => item.id != normalizedId).toList(growable: false),
      scopeKey: scopeKey,
      projectId: normalizedProject,
    );
  }

  /// Stores a submission in the local cache only (for offline preview & QA).
  /// Never writes directly to Supabase.
  Future<void> seedLocalSubmission(AtelierFormSubmission submission) async {
    _requireProjectId(submission.projectId);
    await _upsertLocalCache(submission, scopeKey: _scopeKey);
  }

  /// Exports [submissions] as RFC-4180 CSV with formula-injection protection.
  static String exportSubmissionsCsv(List<AtelierFormSubmission> submissions) {
    final payloadKeys = <String>{};
    for (final sub in submissions) {
      payloadKeys.addAll(sub.payload.keys);
    }
    final sortedKeys = payloadKeys.toList()..sort();
    final headers = <String>[
      'id',
      'created_at',
      'form_name',
      'page_id',
      'status',
      ...sortedKeys,
    ];
    final buf = StringBuffer()..writeln(headers.map(_csvCell).join(','));
    for (final sub in submissions) {
      final row = <String>[
        sub.id,
        sub.createdAt.toUtc().toIso8601String(),
        sub.formName,
        sub.pageId,
        sub.status.wireName,
        for (final key in sortedKeys) _stringifyCsvValue(sub.payload[key]),
      ];
      buf.writeln(row.map(_csvCell).join(','));
    }
    return buf.toString();
  }

  static String _stringifyCsvValue(dynamic value) {
    if (value == null) return '';
    if (value is String) return value;
    if (value is num || value is bool) return value.toString();
    return jsonEncode(value);
  }

  static String _csvCell(String raw) {
    var safe = raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    if (safe.isNotEmpty) {
      final first = safe[0];
      if (first == '=' ||
          first == '+' ||
          first == '-' ||
          first == '@' ||
          first == '\t') {
        safe = "'$safe";
      }
    }
    final escaped = safe.replaceAll('"', '""');
    if (escaped.contains(',') ||
        escaped.contains('"') ||
        escaped.contains('\n')) {
      return '"$escaped"';
    }
    return escaped;
  }

  Future<void> _upsertLocalCache(
    AtelierFormSubmission submission, {
    required String scopeKey,
  }) async {
    final existing = await _localStore.loadSubmissions(
      scopeKey: scopeKey,
      projectId: submission.projectId,
    );
    final next = <AtelierFormSubmission>[
      submission,
      for (final item in existing)
        if (item.id != submission.id) item,
    ]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    await _localStore.saveSubmissions(
      next,
      scopeKey: scopeKey,
      projectId: submission.projectId,
    );
  }

  List<AtelierFormSubmission> _filterAndCap(
    List<AtelierFormSubmission> list, {
    required AtelierFormSubmissionStatus? statusFilter,
    required int limit,
  }) {
    final filtered = statusFilter == null
        ? list
        : list.where((s) => s.status == statusFilter).toList(growable: false);
    if (filtered.length <= limit) return filtered;
    return List<AtelierFormSubmission>.unmodifiable(filtered.sublist(0, limit));
  }

  String _requireProjectId(String projectId) {
    final trimmed = projectId.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError.value(projectId, 'projectId', 'Required.');
    }
    return trimmed;
  }
}

final atelierFormsRepositoryProvider = Provider<AtelierFormsRepository>((ref) {
  final client = ref.watch(supabaseClientProvider);
  final localStorage = ref.watch(localStorageServiceProvider);
  return AtelierFormsRepository(
    remoteGateway: SupabaseAtelierFormsRemoteGateway(client),
    localStorageService: localStorage,
  );
});
