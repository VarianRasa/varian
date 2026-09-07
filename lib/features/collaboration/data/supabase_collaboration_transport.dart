import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../data/remote/supabase_service.dart';
import '../../../domain/models/collaboration.dart';
import '../../../domain/models/document.dart';
import '../domain/crdt_engine.dart';

enum CollaborationConnectionState {
  disconnected,
  connecting,
  catchingUp,
  live,
  offline,
  error,
}

class CrdtDelta {
  final CanvasDocument? document;
  final CrdtVersionVector version;
  final Map<String, dynamic> state;
  final List<CanvasComment> comments;
  final List<CrdtOperation> operations;

  CrdtDelta({
    this.document,
    CrdtVersionVector? version,
    this.state = const {},
    this.comments = const [],
    this.operations = const [],
  }) : version = version ?? CrdtVersionVector();
}

class SupabaseCollaborationTransport {
  final SupabaseClient? _client;
  final void Function(CrdtOperation operation)? onRemoteOperation;
  final void Function(Map<String, dynamic> presence)? onRemotePresence;
  final void Function(String userId)? onPresenceLeave;
  final void Function(CollaborationConnectionState state, Object? error)?
  onConnectionStateChanged;

  RealtimeChannel? _channel;
  bool _subscribed = false;

  SupabaseCollaborationTransport(
    this._client, {
    this.onRemoteOperation,
    this.onRemotePresence,
    this.onPresenceLeave,
    this.onConnectionStateChanged,
  });

  bool get isConfigured => _client != null;
  bool get isConnected => _subscribed;

  Future<void> join({
    required String projectId,
    required String userId,
    required String userName,
    required Color userColor,
  }) async {
    final client = _client;
    if (client == null) return;
    if (client.auth.currentUser == null) {
      throw const SyncException(
        'Sign in is required before joining a collaboration room.',
      );
    }

    await leave();
    _setState(CollaborationConnectionState.connecting);
    final channel = client.channel('canvas_room:$projectId');

    channel.onBroadcast(
      event: 'crdt_operation',
      callback: (payload) {
        if (payload['actorId'] == userId) return;
        try {
          final operation = CrdtOperation.fromJson(payload);
          if (operation.projectId == projectId) {
            onRemoteOperation?.call(operation);
          }
        } catch (error) {
          debugPrint('[CollaborationTransport] Invalid operation: $error');
        }
      },
    );

    channel.onBroadcast(
      event: 'comment_operation',
      callback: (payload) {
        if (payload['actorId'] == userId) return;
        try {
          final operation = CrdtOperation.fromJson(payload);
          if (operation.projectId == projectId) {
            onRemoteOperation?.call(operation);
          }
        } catch (error) {
          debugPrint(
            '[CollaborationTransport] Invalid comment operation: $error',
          );
        }
      },
    );

    channel.onPresenceSync((_) => _publishPresenceState(userId));
    channel.onPresenceJoin((payload) {
      for (final presence in payload.newPresences) {
        _publishPresencePayload(presence.payload, userId);
      }
    });
    channel.onPresenceLeave((payload) {
      for (final presence in payload.leftPresences) {
        final remoteId = presence.payload['userId']?.toString();
        if (remoteId != null && remoteId != userId) {
          onPresenceLeave?.call(remoteId);
        }
      }
    });

    channel.subscribe((status, [error]) {
      if (status == RealtimeSubscribeStatus.subscribed) {
        _subscribed = true;
        _setState(CollaborationConnectionState.catchingUp);
        unawaited(
          channel.track({
            'userId': userId,
            'userName': userName,
            'userColor': userColor.toARGB32(),
            'x': 0.0,
            'y': 0.0,
            'selectedNodeIds': const <String>[],
            'activeNodeId': null,
            'editing': false,
          }),
        );
      } else if (status == RealtimeSubscribeStatus.closed) {
        _subscribed = false;
        _setState(CollaborationConnectionState.offline, error);
      } else if (error != null) {
        _subscribed = false;
        _setState(CollaborationConnectionState.error, error);
      }
    });
    _channel = channel;
  }

  Future<CrdtDelta> fetchDelta({
    required String projectId,
    required CrdtVersionVector version,
  }) async {
    final client = _client;
    if (client == null) return CrdtDelta();
    final response = await client.rpc(
      'get_canvas_crdt_delta',
      params: {'p_project_id': projectId, 'p_version_vector': version.toJson()},
    );
    if (response is! List) return CrdtDelta();

    CanvasDocument? document;
    var nextVersion = version;
    var state = <String, dynamic>{};
    final comments = <CanvasComment>[];
    final operations = <CrdtOperation>[];

    for (final rawRow in response) {
      if (rawRow is! Map) continue;
      final row = Map<String, dynamic>.from(rawRow);
      final rawSnapshot = row['snapshot'];
      if (rawSnapshot is Map) {
        final snapshot = Map<String, dynamic>.from(rawSnapshot);
        nextVersion = CrdtVersionVector.fromJson(snapshot['version']);
        final rawState = snapshot['state'];
        if (rawState is Map) {
          final envelope = Map<String, dynamic>.from(rawState);
          final rawDocument = envelope['document'];
          final rawCrdt = envelope['crdt'];
          if (rawDocument is Map) {
            document = CanvasDocument.fromJson(
              Map<String, dynamic>.from(rawDocument),
            );
          }
          if (rawCrdt is Map) {
            state = Map<String, dynamic>.from(rawCrdt);
          }
          final rawComments = envelope['comments'];
          if (rawComments is List) {
            comments.addAll(
              rawComments.whereType<Map>().map(
                (comment) =>
                    CanvasComment.fromJson(Map<String, dynamic>.from(comment)),
              ),
            );
          }
        }
      }
      final rawOperation = row['operation'];
      if (rawOperation is Map) {
        try {
          operations.add(
            CrdtOperation.fromJson(Map<String, dynamic>.from(rawOperation)),
          );
        } catch (error) {
          debugPrint('[CollaborationTransport] Ignoring invalid delta: $error');
        }
      }
    }

    return CrdtDelta(
      document: document,
      version: nextVersion,
      state: state,
      comments: comments,
      operations: operations,
    );
  }

  Future<void> append(CrdtOperation operation) async {
    final client = _client;
    if (client == null) return;
    await client.rpc(
      'append_canvas_crdt_operation',
      params: {
        'p_project_id': operation.projectId,
        'p_operation': operation.toJson(),
      },
    );
  }

  Future<void> broadcast(CrdtOperation operation) async {
    final channel = _channel;
    if (channel == null || !_subscribed) return;
    final event = operation.kind.name.startsWith('comment')
        ? 'comment_operation'
        : 'crdt_operation';
    await channel.sendBroadcastMessage(
      event: event,
      payload: operation.toJson(),
    );
  }

  Future<void> publish(CrdtOperation operation) async {
    await append(operation);
    await broadcast(operation);
  }

  Future<void> updateCheckpoint({
    required String projectId,
    required CrdtVersionVector version,
  }) async {
    final client = _client;
    final userId = client?.auth.currentUser?.id;
    if (client == null || userId == null) return;
    await client.from('canvas_collaboration_checkpoints').upsert({
      'project_id': projectId,
      'user_id': userId,
      'version_vector': version.toJson(),
      'updated_at': DateTime.now().toIso8601String(),
    });
  }

  Future<void> saveSnapshot({
    required String projectId,
    required Map<String, dynamic> state,
    required CrdtVersionVector version,
  }) async {
    final client = _client;
    if (client == null) return;
    await client.rpc(
      'save_canvas_crdt_snapshot',
      params: {
        'p_project_id': projectId,
        'p_state_json': state,
        'p_version_vector': version.toJson(),
      },
    );
  }

  Future<void> trackPresence(Map<String, dynamic> presence) async {
    final channel = _channel;
    if (channel == null || !_subscribed) return;
    await channel.track(presence);
  }

  Future<void> leave() async {
    final channel = _channel;
    _channel = null;
    _subscribed = false;
    if (channel != null) await channel.unsubscribe();
    _setState(CollaborationConnectionState.disconnected);
  }

  void _publishPresenceState(String localUserId) {
    final channel = _channel;
    if (channel == null) return;
    for (final entry in channel.presenceState()) {
      for (final presence in entry.presences) {
        _publishPresencePayload(presence.payload, localUserId);
      }
    }
  }

  void _publishPresencePayload(
    Map<String, dynamic> payload,
    String localUserId,
  ) {
    if (payload['userId']?.toString() == localUserId) return;
    onRemotePresence?.call(Map<String, dynamic>.from(payload));
  }

  void _setState(CollaborationConnectionState state, [Object? error]) {
    onConnectionStateChanged?.call(state, error);
  }
}
