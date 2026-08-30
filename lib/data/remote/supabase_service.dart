import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../domain/models/collaboration.dart';
import '../../domain/models/document.dart';
import '../../domain/models/node.dart';
import '../../features/ai/data/video_artifact_store.dart';
import '../../domain/models/node_payload.dart';

final supabaseClientProvider = Provider<SupabaseClient?>((ref) {
  try {
    return Supabase.instance.client;
  } catch (_) {
    return null;
  }
});

Future<(bool, String?)> testSupabaseConnection({
  required String url,
  required String publishableKey,
  http.Client? httpClient,
}) async {
  final normalizedUrl = url.trim().replaceFirst(RegExp(r'/+$'), '');
  final key = publishableKey.trim();
  if (normalizedUrl.isEmpty || key.isEmpty) {
    return (false, 'Supabase URL and Anon Key are required.');
  }
  final client = httpClient ?? http.Client();
  try {
    final response = await client
        .get(
          Uri.parse('$normalizedUrl/auth/v1/settings'),
          headers: {'apikey': key, 'Authorization': 'Bearer $key'},
        )
        .timeout(const Duration(seconds: 10));
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return (true, null);
    }
    if (response.statusCode == 401 || response.statusCode == 403) {
      return (
        false,
        'Supabase Anon Key ditolak (HTTP ${response.statusCode}).',
      );
    }
    if (response.statusCode == 404) {
      return (false, 'Supabase Project URL tidak ditemukan (HTTP 404).');
    }
    return (false, 'Supabase returned HTTP ${response.statusCode}.');
  } catch (error) {
    return (false, 'Supabase connection failed: $error');
  } finally {
    if (httpClient == null) client.close();
  }
}

Future<void> initializeSupabaseFromConfig({
  required String url,
  required String publishableKey,
}) async {
  final normalizedUrl = url.trim().replaceFirst(RegExp(r'/+$'), '');
  final key = publishableKey.trim();
  if (normalizedUrl.isEmpty || key.isEmpty) return;
  try {
    if (Supabase.instance.isInitialized) {
      await Supabase.instance.dispose();
    }
  } catch (_) {}
  await Supabase.initialize(url: normalizedUrl, publishableKey: key);
}

class SyncException implements Exception {
  final String message;
  final dynamic cause;
  const SyncException(this.message, [this.cause]);

  @override
  String toString() =>
      'SyncException: $message${cause != null ? ' ($cause)' : ''}';
}

Future<void> ensureAnonymousSupabaseSession(SupabaseClient client) async {
  if (client.auth.currentSession != null) return;
  await client.auth.signInAnonymously();
}

Future<Map<String, dynamic>> invokeAIVideoFunction(
  SupabaseClient client,
  Map<String, dynamic> body,
) async {
  await ensureAnonymousSupabaseSession(client);
  try {
    final response = await client.functions.invoke('ai-video', body: body);
    final data = response.data;
    if (data is Map) return Map<String, dynamic>.from(data);
    throw const SyncException(
      'AI video function returned an invalid response.',
    );
  } on FunctionsHttpException catch (error) {
    throw SyncException(
      'AI video function request failed (HTTP ${error.status}).',
    );
  }
}

class SupabaseCollaborationService {
  final SupabaseClient? _client;
  RealtimeChannel? _activeChannel;
  final void Function(RemoteCursor)? onRemoteCursor;
  final void Function(CanvasComment)? onRemoteComment;

  SupabaseCollaborationService(
    this._client, {
    this.onRemoteCursor,
    this.onRemoteComment,
  });

  bool get isConnected => _client != null && _activeChannel != null;

  void joinProjectRoom({
    required String projectId,
    required String userId,
    required String userName,
    required Color userColor,
  }) {
    if (_client == null) return;

    _activeChannel?.unsubscribe();
    final channel = _client.channel('canvas_room:$projectId');

    channel.onBroadcast(
      event: 'cursor_move',
      callback: (payload) {
        if (payload['userId'] == userId) return;
        final cursor = RemoteCursor(
          userId: payload['userId'] as String? ?? 'anon',
          userName: payload['userName'] as String? ?? 'Collaborator',
          userColor: Color(
            (payload['userColor'] as num?)?.toInt() ?? 0xFFF97316,
          ),
          x: (payload['x'] as num?)?.toDouble() ?? 0.0,
          y: (payload['y'] as num?)?.toDouble() ?? 0.0,
          lastActive: DateTime.now(),
        );
        onRemoteCursor?.call(cursor);
      },
    );

    channel.onBroadcast(
      event: 'new_comment',
      callback: (payload) {
        final comment = CanvasComment.fromJson(payload);
        onRemoteComment?.call(comment);
      },
    );

    channel.subscribe((status, [error]) {
      if (status == RealtimeSubscribeStatus.subscribed) {
        debugPrint(
          '[SupabaseCollaboration] Joined room canvas_room:$projectId',
        );
      } else if (error != null) {
        debugPrint('[SupabaseCollaboration] Realtime channel error: $error');
      }
    });
    _activeChannel = channel;
  }

  Future<void> broadcastCursorPosition({
    required String userId,
    required String userName,
    required Color userColor,
    required double x,
    required double y,
  }) async {
    if (_activeChannel == null) return;
    try {
      await _activeChannel!.sendBroadcastMessage(
        event: 'cursor_move',
        payload: {
          'userId': userId,
          'userName': userName,
          'userColor': userColor.toARGB32(),
          'x': x,
          'y': y,
        },
      );
    } catch (e) {
      debugPrint('[SupabaseCollaboration] Broadcast cursor failed: $e');
    }
  }

  Future<void> broadcastComment(CanvasComment comment) async {
    if (_activeChannel == null) return;
    try {
      await _activeChannel!.sendBroadcastMessage(
        event: 'new_comment',
        payload: comment.toJson(),
      );
    } catch (e) {
      debugPrint('[SupabaseCollaboration] Broadcast comment failed: $e');
    }
  }

  void leaveRoom() {
    _activeChannel?.unsubscribe();
    _activeChannel = null;
  }
}

class SupabaseSyncService {
  final SupabaseClient? _client;

  SupabaseSyncService(this._client);

  bool get isConfigured => _client != null;

  /// Test connection by querying canvas_snapshots table with limit 1
  Future<(bool, String?)> testConnection() async {
    if (_client == null) {
      return (
        false,
        'Supabase client is not initialized. Please verify URL & Anon Key.',
      );
    }
    try {
      await _client.from('canvas_snapshots').select('project_id').limit(1);
      return (true, null);
    } catch (err) {
      debugPrint('[SupabaseSync] testConnection error: $err');
      return (false, err.toString());
    }
  }

  /// Test storage bucket accessibility
  Future<(bool, String?)> testStorageAccess([String bucket = 'assets']) async {
    if (_client == null) {
      return (false, 'Supabase client is not initialized.');
    }
    try {
      await _client.storage
          .from(bucket)
          .list(path: '', searchOptions: const SearchOptions(limit: 1));
      return (true, null);
    } catch (err) {
      debugPrint('[SupabaseSync] testStorageAccess error: $err');
      return (false, err.toString());
    }
  }

  Future<void> syncDocumentSnapshot(CanvasDocument doc) async {
    if (_client == null) return;
    try {
      final user = _client.auth.currentUser;
      final userId = user?.id ?? 'local_user';

      await _client.from('projects').upsert({
        'id': doc.projectId,
        'updated_at': DateTime.now().toIso8601String(),
      });
      await _client.from('canvas_snapshots').upsert({
        'project_id': doc.projectId,
        'user_id': userId,
        'document_data': doc.toJson(),
        'updated_at': DateTime.now().toIso8601String(),
      });
    } catch (e) {
      debugPrint('[SupabaseSync] syncDocumentSnapshot failed: $e');
      throw SyncException('Failed to sync canvas snapshot to cloud', e);
    }
  }

  Future<CanvasDocument?> fetchDocumentSnapshot(String projectId) async {
    if (_client == null) return null;
    try {
      final res = await _client
          .from('canvas_snapshots')
          .select('document_data')
          .eq('project_id', projectId)
          .maybeSingle();

      if (res != null && res['document_data'] != null) {
        return _hydrateVideoArtifacts(
          CanvasDocument.fromJson(res['document_data'] as Map<String, dynamic>),
        );
      }
    } catch (e) {
      debugPrint('[SupabaseSync] fetchDocumentSnapshot failed: $e');
      throw SyncException(
        'Failed to fetch canvas snapshot for project: $projectId',
        e,
      );
    }
    return null;
  }

  Future<CanvasDocument> _hydrateVideoArtifacts(CanvasDocument document) async {
    final nodes = <CanvasNode>[];
    for (final node in document.nodes) {
      final payload = node.payload;
      if (payload is VideoPayload &&
          payload.videoArtifactReference?.isNotEmpty == true) {
        final artifact = await hydrateVideoArtifact(
          payload.videoArtifactReference!,
        );
        if (artifact != null) {
          nodes.add(
            node.copyWith(
              payload: payload.copyWith(
                videoPath: artifact.path,
                videoUrl: artifact.url,
                isTemporary: false,
              ),
            ),
          );
          continue;
        }
      }
      nodes.add(node);
    }
    return document.copyWith(nodes: nodes);
  }

  Future<void> syncComment(CanvasComment comment, String projectId) async {
    if (_client == null) return;
    try {
      await _client.from('projects').upsert({
        'id': projectId,
        'updated_at': DateTime.now().toIso8601String(),
      });
      await _client.from('comments').upsert({
        'id': comment.id,
        'project_id': projectId,
        'author_id': comment.authorId,
        'author_name': comment.authorName,
        'text': comment.text,
        'node_id': comment.nodeId,
        'x': comment.x,
        'y': comment.y,
        'resolved': comment.resolved,
        'replies': comment.replies.map((r) => r.toJson()).toList(),
        'reactions': comment.reactions,
        'created_at': comment.createdAt.toIso8601String(),
      });
    } catch (e) {
      debugPrint('[SupabaseSync] syncComment failed: $e');
      throw SyncException('Failed to sync comment to Supabase', e);
    }
  }

  Future<List<CanvasComment>> fetchComments(String projectId) async {
    if (_client == null) return [];
    try {
      final res = await _client
          .from('comments')
          .select()
          .eq('project_id', projectId)
          .order('created_at');
      return res.map((row) {
        final m = row;
        return CanvasComment(
          id: m['id'] as String,
          authorId: m['author_id'] as String? ?? 'anon',
          authorName: m['author_name'] as String? ?? 'Collaborator',
          text: m['text'] as String? ?? '',
          x: (m['x'] as num?)?.toDouble() ?? 0.0,
          y: (m['y'] as num?)?.toDouble() ?? 0.0,
          resolved: m['resolved'] as bool? ?? false,
          createdAt:
              DateTime.tryParse(m['created_at'] as String? ?? '') ??
              DateTime.now(),
          replies:
              (m['replies'] as List<dynamic>?)
                  ?.map((r) => CommentReply.fromJson(r as Map<String, dynamic>))
                  .toList() ??
              const [],
          reactions:
              (m['reactions'] as Map<String, dynamic>?)?.map(
                (k, v) => MapEntry(k, (v as num).toInt()),
              ) ??
              const {},
        );
      }).toList();
    } catch (e) {
      debugPrint('[SupabaseSync] fetchComments failed: $e');
      return [];
    }
  }

  Future<void> syncProjectSharing(String projectId, bool shared) async {
    if (_client == null) return;
    try {
      await _client.from('projects').upsert({
        'id': projectId,
        'is_shared': shared,
        'updated_at': DateTime.now().toIso8601String(),
      });
    } catch (e) {
      debugPrint('[SupabaseSync] syncProjectSharing failed: $e');
      throw SyncException('Failed to update project share status', e);
    }
  }

  Future<String?> uploadAsset({
    required String bucket,
    required String path,
    required Uint8List bytes,
    String? contentType,
  }) async {
    if (_client == null) return null;
    try {
      await _client.storage
          .from(bucket)
          .uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(upsert: true, contentType: contentType),
          );
      return _client.storage.from(bucket).getPublicUrl(path);
    } catch (e) {
      debugPrint('[SupabaseSync] uploadAsset failed: $e');
      return null;
    }
  }
}
