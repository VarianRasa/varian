import 'dart:convert';
import 'dart:typed_data';

enum AgentCliMessageType {
  hello('hello'),
  hostReady('host_ready'),
  hostWaitingForAppReady('host_waiting_for_app_ready'),
  sessionBusy('session_busy'),
  heartbeat('heartbeat'),
  heartbeatAck('heartbeat_ack'),
  userPrompt('user_prompt'),
  approvalResponse('approval_response'),
  cancelTurn('cancel_turn'),
  endSession('end_session'),
  assistantDelta('assistant_delta'),
  assistantStatus('assistant_status'),
  toolProposal('tool_proposal'),
  mediaConfirmation('media_confirmation'),
  turnComplete('turn_complete'),
  turnFailed('turn_failed'),
  sessionEnded('session_ended');

  const AgentCliMessageType(this.wireName);

  final String wireName;

  static AgentCliMessageType? fromWireName(String value) {
    for (final type in values) {
      if (type.wireName == value) return type;
    }
    return null;
  }
}

class AgentCliFrame {
  static const int currentVersion = 1;
  static const int maxFrameBytes = 1024 * 1024;
  static const int maxIdLength = 256;
  static const Set<String> _fieldNames = {
    'version',
    'requestId',
    'sessionId',
    'type',
    'payload',
  };

  final int version;
  final String requestId;
  final String sessionId;
  final AgentCliMessageType type;
  final Map<String, Object?> payload;

  AgentCliFrame({
    required this.version,
    required this.requestId,
    required this.sessionId,
    required this.type,
    required Map<String, Object?> payload,
  }) : payload = Map.unmodifiable(payload) {
    _validate();
  }

  factory AgentCliFrame.decode(List<int> bytes) {
    if (bytes.length > maxFrameBytes) {
      throw const FormatException('Agent CLI frame exceeds the 1 MiB limit.');
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(bytes));
    } on FormatException {
      throw const FormatException(
        'Agent CLI frame must contain valid UTF-8 JSON.',
      );
    }
    if (decoded is! Map) {
      throw const FormatException('Agent CLI frame must be a JSON object.');
    }

    final frame = Map<Object?, Object?>.from(decoded);
    if (frame.keys.any((key) => key is! String || !_fieldNames.contains(key)) ||
        !_fieldNames.every(frame.containsKey)) {
      throw const FormatException(
        'Agent CLI frame has missing or unknown fields.',
      );
    }

    final version = frame['version'];
    final requestId = frame['requestId'];
    final sessionId = frame['sessionId'];
    final typeName = frame['type'];
    final rawPayload = frame['payload'];
    if (version is! int ||
        requestId is! String ||
        sessionId is! String ||
        typeName is! String ||
        rawPayload is! Map ||
        rawPayload.keys.any((key) => key is! String)) {
      throw const FormatException(
        'Agent CLI frame contains fields with invalid types.',
      );
    }

    final type = AgentCliMessageType.fromWireName(typeName);
    if (type == null) {
      throw const FormatException(
        'Agent CLI frame has an unsupported message type.',
      );
    }

    return AgentCliFrame(
      version: version,
      requestId: requestId,
      sessionId: sessionId,
      type: type,
      payload: Map<String, Object?>.from(rawPayload),
    );
  }

  Uint8List encode() {
    _validate();
    final List<int> bytes;
    try {
      bytes = utf8.encode(
        jsonEncode({
          'version': version,
          'requestId': requestId,
          'sessionId': sessionId,
          'type': type.wireName,
          'payload': payload,
        }),
      );
    } on JsonUnsupportedObjectError {
      throw const FormatException(
        'Agent CLI payload contains an unsupported value.',
      );
    }
    if (bytes.length > maxFrameBytes) {
      throw const FormatException('Agent CLI frame exceeds the 1 MiB limit.');
    }
    return Uint8List.fromList(bytes);
  }

  void _validate() {
    if (version != currentVersion) {
      throw const FormatException('Agent CLI protocol version is unsupported.');
    }
    if (!_validId(requestId) || !_validId(sessionId)) {
      throw const FormatException(
        'Agent CLI request and session IDs are invalid.',
      );
    }
    if (payload.keys.any((key) => key.isEmpty)) {
      throw const FormatException('Agent CLI payload keys must not be empty.');
    }
  }

  static bool _validId(String value) =>
      value.trim().isNotEmpty && value.length <= maxIdLength;
}
