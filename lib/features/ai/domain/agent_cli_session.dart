import 'dart:async';

/// The signed-in app context that an Agent CLI session is allowed to use.
///
/// This value is intentionally transient. It is never written to job history
/// or project storage.
final class AgentCliReadyContext {
  final String userId;
  final String projectId;
  final String documentId;
  final bool requiresCollaborationEditPermission;

  const AgentCliReadyContext({
    required this.userId,
    required this.projectId,
    required this.documentId,
    this.requiresCollaborationEditPermission = false,
  });

  bool get isValid =>
      userId.trim().isNotEmpty &&
      projectId.trim().isNotEmpty &&
      documentId.trim().isNotEmpty;

  @override
  bool operator ==(Object other) =>
      other is AgentCliReadyContext &&
      userId == other.userId &&
      projectId == other.projectId &&
      documentId == other.documentId &&
      requiresCollaborationEditPermission ==
          other.requiresCollaborationEditPermission;

  @override
  int get hashCode => Object.hash(
    userId,
    projectId,
    documentId,
    requiresCollaborationEditPermission,
  );
}

/// Rejects a stale canvas underneath another selected document tab.
///
/// A null [activeTabIsCanvas] means the app is on a direct canvas route that
/// does not participate in the desktop tab strip.
bool agentCliCanvasMatchesActiveTab({
  required String projectId,
  required bool? activeTabIsCanvas,
  required String? activeTabDocumentId,
}) {
  if (activeTabIsCanvas == false) return false;
  if (activeTabIsCanvas == true && activeTabDocumentId != projectId) {
    return false;
  }
  return true;
}

/// In-memory metadata for the single active CLI session.
///
/// Prompt and assistant content may be added to this object by the harness in
/// memory, but this class has no persistence API by design.
final class AgentCliSession {
  final String connectionId;
  final String requestId;
  final String sessionId;
  final DateTime createdAt;
  DateTime lastActivityAt;
  AgentCliReadyContext? readyContext;
  final Completer<void> _closedCompleter = Completer<void>();
  bool _isClosed = false;
  String? _endedReason;

  AgentCliSession({
    required this.connectionId,
    required this.requestId,
    required this.sessionId,
    required this.createdAt,
    required this.lastActivityAt,
    this.readyContext,
  });

  bool get isReady => readyContext != null;
  bool get isClosed => _isClosed;
  String? get endedReason => _endedReason;
  Future<void> get closed => _closedCompleter.future;

  void close(String reason) {
    if (_isClosed) return;
    _isClosed = true;
    _endedReason = reason;
    _closedCompleter.complete();
  }
}
