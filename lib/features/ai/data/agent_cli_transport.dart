import 'dart:async';

import 'package:flutter/services.dart';

import 'agent_cli_protocol.dart';

enum AgentCliConnectionStatus { connected, disconnected }

final class AgentCliIncomingFrame {
  final String connectionId;
  final AgentCliFrame frame;

  const AgentCliIncomingFrame({
    required this.connectionId,
    required this.frame,
  });
}

final class AgentCliConnectionState {
  final String connectionId;
  final AgentCliConnectionStatus status;

  const AgentCliConnectionState({
    required this.connectionId,
    required this.status,
  });
}

final class AgentCliOutgoingFrame {
  final String connectionId;
  final AgentCliFrame frame;

  const AgentCliOutgoingFrame({
    required this.connectionId,
    required this.frame,
  });
}

abstract interface class AgentCliTransport {
  Stream<AgentCliIncomingFrame> get incoming;
  Stream<AgentCliConnectionState> get connectionState;
  Future<void> send(AgentCliOutgoingFrame frame);
  Future<void> close();
}

/// Flutter method/event channel adapter for the Windows runner's named pipe.
///
/// The native runner transports the frame bytes unchanged. Only the named-pipe
/// handshake is outside the JSON frame stream.
final class MethodChannelAgentCliTransport implements AgentCliTransport {
  static const EventChannel _events = EventChannel('varian/agent_cli/events');
  static const MethodChannel _methods = MethodChannel(
    'varian/agent_cli/methods',
  );

  late final StreamController<AgentCliIncomingFrame> _incoming =
      StreamController<AgentCliIncomingFrame>.broadcast(sync: true);
  late final StreamController<AgentCliConnectionState> _connectionStates =
      StreamController<AgentCliConnectionState>.broadcast(sync: true);
  StreamSubscription<Object?>? _subscription;
  bool _closed = false;

  MethodChannelAgentCliTransport() {
    _subscription = _events.receiveBroadcastStream().listen(
      _handleEvent,
      onError: (Object error, StackTrace stackTrace) {
        if (!_closed) {
          _incoming.addError(error, stackTrace);
        }
      },
    );
  }

  @override
  Stream<AgentCliIncomingFrame> get incoming => _incoming.stream;

  @override
  Stream<AgentCliConnectionState> get connectionState =>
      _connectionStates.stream;

  void _handleEvent(Object? event) {
    if (_closed || event is! Map) return;
    final kind = event['kind'];
    if (kind == 'unavailable') {
      _incoming.addError(
        PlatformException(
          code: 'host_unavailable',
          message: 'The Windows Agent CLI pipe host could not start.',
        ),
      );
      return;
    }
    final connectionId = event['connectionId'];
    if (kind is! String || connectionId is! String || connectionId.isEmpty) {
      return;
    }

    if (kind == 'connected') {
      _connectionStates.add(
        AgentCliConnectionState(
          connectionId: connectionId,
          status: AgentCliConnectionStatus.connected,
        ),
      );
      return;
    }
    if (kind == 'disconnected') {
      _connectionStates.add(
        AgentCliConnectionState(
          connectionId: connectionId,
          status: AgentCliConnectionStatus.disconnected,
        ),
      );
      return;
    }
    if (kind != 'frame') return;

    final rawFrame = event['frame'];
    try {
      if (rawFrame is! Uint8List) {
        throw const FormatException('Invalid Agent CLI frame bytes.');
      }
      _incoming.add(
        AgentCliIncomingFrame(
          connectionId: connectionId,
          frame: AgentCliFrame.decode(rawFrame),
        ),
      );
    } on FormatException catch (error, stackTrace) {
      _incoming.addError(error, stackTrace);
    } finally {
      unawaited(_ackFrame(connectionId));
    }
  }

  Future<void> _ackFrame(String connectionId) async {
    try {
      await _methods.invokeMethod<void>('ackFrame', <String, Object?>{
        'connectionId': connectionId,
      });
    } catch (error, stackTrace) {
      if (!_closed) _incoming.addError(error, stackTrace);
    }
  }

  @override
  Future<void> send(AgentCliOutgoingFrame outgoing) async {
    if (_closed) throw StateError('Agent CLI transport is closed.');
    await _methods.invokeMethod<void>('sendFrame', <String, Object?>{
      'connectionId': outgoing.connectionId,
      'frame': outgoing.frame.encode(),
    });
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    await _subscription?.cancel();
    await _incoming.close();
    await _connectionStates.close();
  }
}
