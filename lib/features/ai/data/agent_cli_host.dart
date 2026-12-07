import 'dart:async';

import '../domain/agent_cli_session.dart';
import 'agent_cli_protocol.dart';
import 'agent_cli_transport.dart';

typedef AgentCliReadyContextResolver = Future<AgentCliReadyContext?> Function();
typedef AgentCliPromptHandler =
    Future<void> Function(AgentCliSession session, AgentCliFrame frame);
typedef AgentCliCancelHandler =
    Future<void> Function(AgentCliSession session, AgentCliFrame frame);
typedef AgentCliSessionEndedHandler =
    Future<void> Function(AgentCliSession session, String reason);

/// Coordinates the single transient CLI session hosted by the signed-in app.
///
/// This class deliberately has no persistence dependency. Session state is
/// cleared when the terminal ends, disconnects, loses app context, or the app
/// shuts down.
final class AgentCliHost {
  static const int defaultMaxConcurrentIncomingFrames = 32;
  static const int defaultMaxSeenRequestIds = 4096;

  final Duration readinessPollInterval;
  final Duration sessionIdleTimeout;
  final int maxConcurrentIncomingFrames;
  final int maxSeenRequestIds;
  final DateTime Function() clock;
  final AgentCliPromptHandler? onUserPrompt;
  final AgentCliCancelHandler? onCancelTurn;
  final AgentCliSessionEndedHandler? onSessionEnded;
  final void Function(Object error, StackTrace stackTrace)? onError;

  AgentCliTransport? _transport;
  AgentCliReadyContextResolver? _resolveReadyContext;
  StreamSubscription<AgentCliIncomingFrame>? _incomingSubscription;
  StreamSubscription<AgentCliConnectionState>? _connectionSubscription;
  Timer? _pollTimer;
  AgentCliSession? _activeSession;
  final Set<String> _connectedConnections = {};
  final Set<String> _overloadedConnections = {};
  final Set<String> _seenRequestIds = {};
  final Set<AgentCliSession> _closingSessions = {};
  final Map<String, _PendingAgentCliApproval> _pendingApprovals = {};
  AgentCliSession? _activeTurnSession;
  String? _activeTurnRequestId;
  Completer<void>? _activeTurnDone;
  bool _readinessCheckRunning = false;
  bool _started = false;
  bool _disposed = false;
  bool _waitingNoticeSent = false;
  int _incomingHandlersInFlight = 0;

  AgentCliHost({
    this.readinessPollInterval = const Duration(milliseconds: 500),
    this.sessionIdleTimeout = const Duration(minutes: 2),
    this.maxConcurrentIncomingFrames = defaultMaxConcurrentIncomingFrames,
    this.maxSeenRequestIds = defaultMaxSeenRequestIds,
    this.clock = DateTime.now,
    this.onUserPrompt,
    this.onCancelTurn,
    this.onSessionEnded,
    this.onError,
  }) : assert(readinessPollInterval > Duration.zero),
       assert(sessionIdleTimeout > Duration.zero),
       assert(maxConcurrentIncomingFrames > 0),
       assert(maxSeenRequestIds > 0);

  AgentCliSession? get activeSession => _activeSession;

  /// Streams an assistant text fragment to the active terminal turn.
  ///
  /// Each frame is bounded so a provider chunk cannot exceed the v1 frame
  /// limit. The text is sent only over the active local session and is never
  /// persisted by the host.
  Future<void> sendAssistantDelta(AgentCliSession session, String text) async {
    final chunks = _boundedTextChunks(text, 1600);
    for (final chunk in chunks) {
      if (!_isActiveTurn(session)) return;
      await _sendSessionEvent(session, AgentCliMessageType.assistantDelta, {
        'delta': chunk,
      });
    }
  }

  Future<void> sendAssistantStatus(AgentCliSession session, String status) =>
      _sendSessionEvent(session, AgentCliMessageType.assistantStatus, {
        'status': _clipText(status, 500),
      });

  /// Sends a canvas or media confirmation and waits for one correlated answer.
  /// Any malformed answer, timeout, session loss, or changed app context is a
  /// denial. The caller must still revalidate its transaction/job boundary.
  Future<bool> requestTerminalApproval({
    required AgentCliSession session,
    required String approvalId,
    required AgentCliMessageType type,
    required Map<String, Object?> payload,
    required Duration timeout,
  }) async {
    if (type != AgentCliMessageType.toolProposal &&
        type != AgentCliMessageType.mediaConfirmation) {
      throw ArgumentError.value(type, 'type', 'Not a terminal approval event.');
    }
    final normalizedId = approvalId.trim();
    if (normalizedId.isEmpty ||
        normalizedId.length > AgentCliFrame.maxIdLength ||
        timeout <= Duration.zero ||
        !_isActiveTurn(session) ||
        _pendingApprovals.containsKey(normalizedId)) {
      return false;
    }
    if (!await _sessionContextIsCurrent(session) || !_isActiveTurn(session)) {
      return false;
    }

    final pending = _PendingAgentCliApproval(session);
    _pendingApprovals[normalizedId] = pending;
    final eventPayload = <String, Object?>{
      ...payload,
      'approvalId': normalizedId,
    };
    try {
      await _sendSessionEvent(session, type, eventPayload);
      return await Future.any<bool>([
        pending.completer.future,
        session.closed.then((_) => false),
        Future<void>.delayed(timeout).then((_) => false),
      ]);
    } finally {
      if (identical(_pendingApprovals[normalizedId], pending)) {
        _pendingApprovals.remove(normalizedId);
      }
      if (!pending.completer.isCompleted) pending.completer.complete(false);
    }
  }

  void _cancelPendingApprovals(AgentCliSession session) {
    for (final entry in _pendingApprovals.entries.toList(growable: false)) {
      if (!identical(entry.value.session, session)) continue;
      _pendingApprovals.remove(entry.key);
      if (!entry.value.completer.isCompleted) {
        entry.value.completer.complete(false);
      }
    }
  }

  bool _isActiveTurn(AgentCliSession session) =>
      !_disposed &&
      !session.isClosed &&
      identical(_activeSession, session) &&
      identical(_activeTurnSession, session) &&
      _activeTurnRequestId != null;

  Future<void> _sendSessionEvent(
    AgentCliSession session,
    AgentCliMessageType type,
    Map<String, Object?> payload,
  ) async {
    if (!_isActiveTurn(session)) return;
    final frame = AgentCliFrame(
      version: AgentCliFrame.currentVersion,
      requestId: _activeTurnRequestId!,
      sessionId: session.sessionId,
      type: type,
      payload: payload,
    );
    await _send(session.connectionId, frame);
  }

  static List<String> _boundedTextChunks(String value, int maxRunes) {
    if (value.isEmpty) return const [];
    final runes = value.runes.toList(growable: false);
    return [
      for (var start = 0; start < runes.length; start += maxRunes)
        String.fromCharCodes(runes.skip(start).take(maxRunes)),
    ];
  }

  static String _clipText(String value, int maxRunes) {
    final runes = value.runes.toList(growable: false);
    if (runes.length <= maxRunes) return value;
    return '${String.fromCharCodes(runes.take(maxRunes))}…';
  }

  Future<void> start({
    required AgentCliTransport transport,
    required AgentCliReadyContextResolver resolveReadyContext,
  }) async {
    if (_started || _disposed) {
      throw StateError('Agent CLI host can only be started once.');
    }
    _started = true;
    _transport = transport;
    _resolveReadyContext = resolveReadyContext;
    _connectionSubscription = transport.connectionState.listen(
      _handleConnectionState,
      onError: _reportError,
    );
    _incomingSubscription = transport.incoming.listen(
      _acceptIncoming,
      onError: _reportError,
    );
    _pollTimer = Timer.periodic(readinessPollInterval, (_) {
      unawaited(_pollActiveSession());
    });
  }

  void _acceptIncoming(AgentCliIncomingFrame incoming) {
    if (_disposed) return;
    if (_overloadedConnections.contains(incoming.connectionId)) return;
    if (_incomingHandlersInFlight >= maxConcurrentIncomingFrames) {
      if (!_connectedConnections.contains(incoming.connectionId)) return;
      _overloadedConnections.add(incoming.connectionId);
      final active = _activeSession;
      unawaited(
        _sendFailure(
          incoming.connectionId,
          incoming.frame,
          code: 'host_busy',
          message: 'The Varian agent host is handling too many requests.',
        ),
      );
      if (active?.connectionId == incoming.connectionId) {
        unawaited(_endSession(active!, reason: 'inbound_queue_overflow'));
      }
      return;
    }
    _incomingHandlersInFlight++;
    unawaited(
      _handleIncoming(incoming)
          .catchError((Object error, StackTrace stackTrace) {
            _reportError(error, stackTrace);
          })
          .whenComplete(() => _incomingHandlersInFlight--),
    );
  }

  void _handleConnectionState(AgentCliConnectionState state) {
    if (state.status == AgentCliConnectionStatus.connected) {
      _connectedConnections.add(state.connectionId);
      return;
    }
    _connectedConnections.remove(state.connectionId);
    _overloadedConnections.remove(state.connectionId);
    final active = _activeSession;
    if (active?.connectionId == state.connectionId) {
      unawaited(_terminateSession(active!, reason: 'disconnected'));
    }
  }

  Future<void> _handleIncoming(AgentCliIncomingFrame incoming) async {
    if (_disposed) return;
    final frame = incoming.frame;
    if (frame.type == AgentCliMessageType.hello) {
      await _handleHello(incoming.connectionId, frame);
      return;
    }

    final session = _activeSession;
    if (session == null ||
        session.isClosed ||
        incoming.connectionId != session.connectionId ||
        frame.sessionId != session.sessionId) {
      await _sendFailure(
        incoming.connectionId,
        frame,
        code: 'session_not_found',
        message: 'No active Agent CLI session matches this request.',
      );
      return;
    }

    if (frame.type == AgentCliMessageType.heartbeat) {
      session.lastActivityAt = clock();
      await _send(
        incoming.connectionId,
        _response(
          frame,
          AgentCliMessageType.heartbeatAck,
          const <String, Object?>{},
        ),
      );
      return;
    }

    if (_seenRequestIds.contains(frame.requestId)) {
      await _sendFailure(
        incoming.connectionId,
        frame,
        code: 'duplicate_request_id',
        message: 'Request IDs may only be used once per session.',
      );
      return;
    }
    if (_seenRequestIds.length >= maxSeenRequestIds) {
      await _sendFailure(
        incoming.connectionId,
        frame,
        code: 'request_limit_exceeded',
        message: 'This CLI session has reached its request limit.',
      );
      await _endSession(session, reason: 'request_limit_exceeded');
      return;
    }
    _rememberRequestId(frame.requestId);
    session.lastActivityAt = clock();

    switch (frame.type) {
      case AgentCliMessageType.endSession:
        await _terminateSession(
          session,
          reason: 'user_exit',
          response: _response(
            frame,
            AgentCliMessageType.sessionEnded,
            const <String, Object?>{'reason': 'user_exit'},
          ),
        );
      case AgentCliMessageType.cancelTurn:
        final cancelHandler = onCancelTurn;
        final turnIsActive =
            identical(_activeTurnSession, session) &&
            _activeTurnRequestId != null;
        if (turnIsActive) _cancelPendingApprovals(session);
        if (cancelHandler == null && turnIsActive) {
          await _sendFailure(
            incoming.connectionId,
            frame,
            code: 'cancel_unavailable',
            message: 'The active agent turn cannot be cancelled right now.',
          );
        } else if (cancelHandler == null) {
          await _send(
            incoming.connectionId,
            _response(
              frame,
              AgentCliMessageType.turnComplete,
              const <String, Object?>{'cancelled': true},
            ),
          );
        } else {
          try {
            await cancelHandler(session, frame);
            await _send(
              incoming.connectionId,
              _response(
                frame,
                AgentCliMessageType.turnComplete,
                const <String, Object?>{'cancelled': true},
              ),
            );
          } catch (error, stackTrace) {
            _reportError(error, stackTrace);
            await _sendFailure(
              incoming.connectionId,
              frame,
              code: 'cancel_failed',
              message: 'The active turn could not be cancelled.',
            );
          }
        }
      case AgentCliMessageType.userPrompt:
        if (!session.isReady) {
          await _sendFailure(
            incoming.connectionId,
            frame,
            code: 'app_not_ready',
            message: 'Sign in and open a writable document in Varian first.',
          );
          return;
        }
        if (_activeTurnRequestId != null) {
          await _sendFailure(
            incoming.connectionId,
            frame,
            code: 'turn_in_progress',
            message: 'Wait for the active agent turn to finish.',
          );
          return;
        }
        _activeTurnRequestId = frame.requestId;
        _activeTurnSession = session;
        final turnDone = Completer<void>();
        _activeTurnDone = turnDone;
        final promptHandler = onUserPrompt;
        if (promptHandler == null) {
          _activeTurnRequestId = null;
          _activeTurnSession = null;
          _activeTurnDone = null;
          turnDone.complete();
          await _sendFailure(
            incoming.connectionId,
            frame,
            code: 'agent_not_ready',
            message: 'The in-app agent is not available yet.',
          );
          return;
        }
        try {
          if (!await _sessionContextIsCurrent(session)) return;
          await promptHandler(session, frame);
          if (_isActiveTurn(session)) {
            await _sendSessionEvent(
              session,
              AgentCliMessageType.turnComplete,
              const <String, Object?>{'cancelled': false},
            );
          }
        } catch (error, stackTrace) {
          _reportError(error, stackTrace);
          await _sendFailure(
            incoming.connectionId,
            frame,
            code: 'turn_failed',
            message: 'The agent turn failed.',
          );
        } finally {
          if (identical(_activeTurnSession, session) &&
              _activeTurnRequestId == frame.requestId) {
            _activeTurnRequestId = null;
            _activeTurnSession = null;
            _activeTurnDone = null;
          }
          if (!turnDone.isCompleted) turnDone.complete();
        }
      case AgentCliMessageType.approvalResponse:
        final approvalId = frame.payload['approvalId'];
        final approved = frame.payload['approved'];
        final pending = approvalId is String
            ? _pendingApprovals[approvalId]
            : null;
        if (approvalId is! String ||
            approvalId.isEmpty ||
            approved is! bool ||
            pending == null ||
            !identical(pending.session, session) ||
            !identical(_activeTurnSession, session)) {
          await _sendFailure(
            incoming.connectionId,
            frame,
            code: 'approval_not_available',
            message:
                'This terminal approval is not pending for the active turn.',
          );
        } else {
          _pendingApprovals.remove(approvalId);
          if (!pending.completer.isCompleted) {
            pending.completer.complete(approved);
          }
        }
      case AgentCliMessageType.hello:
      case AgentCliMessageType.hostReady:
      case AgentCliMessageType.hostWaitingForAppReady:
      case AgentCliMessageType.sessionBusy:
      case AgentCliMessageType.heartbeat:
      case AgentCliMessageType.heartbeatAck:
      case AgentCliMessageType.assistantDelta:
      case AgentCliMessageType.assistantStatus:
      case AgentCliMessageType.toolProposal:
      case AgentCliMessageType.mediaConfirmation:
      case AgentCliMessageType.turnComplete:
      case AgentCliMessageType.turnFailed:
      case AgentCliMessageType.sessionEnded:
        await _sendFailure(
          incoming.connectionId,
          frame,
          code: 'unsupported_message',
          message: 'This message type is not valid from the CLI.',
        );
    }
  }

  Future<void> _handleHello(String connectionId, AgentCliFrame frame) async {
    final active = _activeSession;
    if (active != null) {
      if (active.connectionId == connectionId &&
          _seenRequestIds.contains(frame.requestId)) {
        await _sendFailure(
          connectionId,
          frame,
          code: 'duplicate_request_id',
          message: 'Request IDs may only be used once per session.',
        );
        return;
      }
      await _send(
        connectionId,
        _response(
          frame,
          AgentCliMessageType.sessionBusy,
          const <String, Object?>{'active': true},
        ),
      );
      return;
    }

    if (!_connectedConnections.contains(connectionId)) {
      await _sendFailure(
        connectionId,
        frame,
        code: 'connection_not_ready',
        message: 'The named-pipe connection is not ready.',
      );
      return;
    }

    _seenRequestIds.clear();
    _rememberRequestId(frame.requestId);
    final now = clock();
    final session = AgentCliSession(
      connectionId: connectionId,
      requestId: frame.requestId,
      sessionId: frame.sessionId,
      createdAt: now,
      lastActivityAt: now,
    );
    _activeSession = session;
    _waitingNoticeSent = false;
    await _pollActiveSession();
  }

  bool _rememberRequestId(String requestId) => _seenRequestIds.add(requestId);

  Future<bool> _sessionContextIsCurrent(AgentCliSession session) async {
    final resolver = _resolveReadyContext;
    if (resolver == null ||
        session.isClosed ||
        !identical(_activeSession, session)) {
      return false;
    }
    AgentCliReadyContext? current;
    try {
      current = await resolver();
    } catch (error, stackTrace) {
      _reportError(error, stackTrace);
    }
    if (session.isClosed || !identical(_activeSession, session)) return false;
    if (current == null || current != session.readyContext) {
      await _endSession(
        session,
        reason: 'app_context_lost',
        waitForActiveTurn: false,
      );
      return false;
    }
    return true;
  }

  Future<void> _pollActiveSession() async {
    if (_disposed || _readinessCheckRunning) return;
    final session = _activeSession;
    final resolver = _resolveReadyContext;
    if (session == null || session.isClosed || resolver == null) return;

    if (clock().difference(session.lastActivityAt) >= sessionIdleTimeout) {
      await _endSession(session, reason: 'heartbeat_timeout');
      return;
    }

    _readinessCheckRunning = true;
    AgentCliReadyContext? context;
    try {
      context = await resolver();
    } catch (error, stackTrace) {
      _reportError(error, stackTrace);
    } finally {
      _readinessCheckRunning = false;
    }
    if (_disposed || !identical(_activeSession, session)) return;

    if (context == null || !context.isValid) {
      if (session.isReady) {
        await _endSession(session, reason: 'app_context_lost');
      } else if (!_waitingNoticeSent) {
        _waitingNoticeSent = true;
        await _send(
          session.connectionId,
          _response(
            AgentCliFrame(
              version: AgentCliFrame.currentVersion,
              requestId: session.requestId,
              sessionId: session.sessionId,
              type: AgentCliMessageType.hello,
              payload: const <String, Object?>{'client': 'varian_cli'},
            ),
            AgentCliMessageType.hostWaitingForAppReady,
            const <String, Object?>{},
          ),
        );
      }
      return;
    }

    if (session.readyContext case final readyContext?) {
      if (readyContext != context) {
        await _endSession(session, reason: 'app_context_lost');
      }
      return;
    }

    session.readyContext = context;
    await _send(
      session.connectionId,
      AgentCliFrame(
        version: AgentCliFrame.currentVersion,
        requestId: session.requestId,
        sessionId: session.sessionId,
        type: AgentCliMessageType.hostReady,
        payload: const <String, Object?>{'ready': true},
      ),
    );
  }

  Future<void> _endSession(
    AgentCliSession session, {
    required String reason,
    bool waitForActiveTurn = false,
  }) async {
    await _terminateSession(
      session,
      reason: reason,
      waitForActiveTurn: waitForActiveTurn,
      response: AgentCliFrame(
        version: AgentCliFrame.currentVersion,
        requestId: session.requestId,
        sessionId: session.sessionId,
        type: AgentCliMessageType.sessionEnded,
        payload: <String, Object?>{'reason': reason},
      ),
    );
  }

  Future<void> _terminateSession(
    AgentCliSession session, {
    required String reason,
    AgentCliFrame? response,
    bool waitForActiveTurn = false,
  }) async {
    if (!identical(_activeSession, session) || !_closingSessions.add(session)) {
      return;
    }
    session.close(reason);
    for (final entry in _pendingApprovals.entries.toList(growable: false)) {
      if (identical(entry.value.session, session)) {
        _pendingApprovals.remove(entry.key);
        if (!entry.value.completer.isCompleted) {
          entry.value.completer.complete(false);
        }
      }
    }
    if (response != null) {
      await _send(session.connectionId, response, terminateOnFailure: false);
    }
    try {
      final onEnded = onSessionEnded;
      if (onEnded != null) await onEnded(session, reason);
    } catch (error, stackTrace) {
      _reportError(error, stackTrace);
    } finally {
      final turnDone = _activeTurnSession == session ? _activeTurnDone : null;
      if (turnDone != null) {
        if (waitForActiveTurn) {
          await turnDone.future;
        } else {
          _activeTurnSession = null;
          _activeTurnRequestId = null;
          _activeTurnDone = null;
          if (!turnDone.isCompleted) turnDone.complete();
        }
      }
      _clearSession(session);
      _closingSessions.remove(session);
    }
  }

  void _clearSession(AgentCliSession session) {
    if (!identical(_activeSession, session)) return;
    _activeSession = null;
    _seenRequestIds.clear();
    _pendingApprovals.clear();
    if (identical(_activeTurnSession, session)) {
      if (_activeTurnDone?.isCompleted ?? true) {
        _activeTurnSession = null;
        _activeTurnRequestId = null;
        _activeTurnDone = null;
      }
    }
    _waitingNoticeSent = false;
  }

  AgentCliFrame _response(
    AgentCliFrame request,
    AgentCliMessageType type,
    Map<String, Object?> payload,
  ) => AgentCliFrame(
    version: AgentCliFrame.currentVersion,
    requestId: request.requestId,
    sessionId: request.sessionId,
    type: type,
    payload: payload,
  );

  Future<void> _sendFailure(
    String connectionId,
    AgentCliFrame request, {
    required String code,
    required String message,
  }) => _send(
    connectionId,
    _response(request, AgentCliMessageType.turnFailed, <String, Object?>{
      'code': code,
      'message': message,
    }),
  );

  Future<void> _send(
    String connectionId,
    AgentCliFrame frame, {
    bool terminateOnFailure = true,
  }) async {
    final transport = _transport;
    if (transport == null || _disposed) return;
    try {
      await transport.send(
        AgentCliOutgoingFrame(connectionId: connectionId, frame: frame),
      );
    } catch (error, stackTrace) {
      _reportError(error, stackTrace);
      final active = _activeSession;
      if (terminateOnFailure && active?.connectionId == connectionId) {
        unawaited(_terminateSession(active!, reason: 'transport_error'));
      }
    }
  }

  void _reportError(Object error, StackTrace stackTrace) {
    onError?.call(error, stackTrace);
  }

  Future<void> dispose() async {
    if (_disposed) return;
    final session = _activeSession;
    if (session != null) {
      await _endSession(
        session,
        reason: 'app_shutdown',
        waitForActiveTurn: false,
      );
    }
    _disposed = true;
    _pollTimer?.cancel();
    await _incomingSubscription?.cancel();
    await _connectionSubscription?.cancel();
    _activeSession = null;
    _seenRequestIds.clear();
    _connectedConnections.clear();
    _overloadedConnections.clear();
    await _transport?.close();
    _transport = null;
  }
}

final class _PendingAgentCliApproval {
  final AgentCliSession session;
  final Completer<bool> completer = Completer<bool>();

  _PendingAgentCliApproval(this.session);
}
