import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:varian/features/ai/data/agent_cli_protocol.dart';

void main() {
  group('AgentCliFrame', () {
    test('parses a version-one hello frame', () {
      final frame = AgentCliFrame.decode(
        utf8.encode(
          jsonEncode({
            'version': 1,
            'requestId': 'request-1',
            'sessionId': 'session-1',
            'type': 'hello',
            'payload': {'client': 'varian-cli'},
          }),
        ),
      );

      expect(frame.version, 1);
      expect(frame.requestId, 'request-1');
      expect(frame.sessionId, 'session-1');
      expect(frame.type, AgentCliMessageType.hello);
      expect(frame.payload, {'client': 'varian-cli'});
    });

    test('accepts every protocol message type', () {
      for (final type in AgentCliMessageType.values) {
        final frame = AgentCliFrame.decode(_encodedFrame(type: type.wireName));
        expect(frame.type, type);
      }
    });

    test('encodes a valid frame as UTF-8 JSON', () {
      final frame = AgentCliFrame(
        version: 1,
        requestId: 'request-2',
        sessionId: 'session-2',
        type: AgentCliMessageType.userPrompt,
        payload: const {'text': 'buat diagram'},
      );

      expect(jsonDecode(utf8.decode(frame.encode())), {
        'version': 1,
        'requestId': 'request-2',
        'sessionId': 'session-2',
        'type': 'user_prompt',
        'payload': {'text': 'buat diagram'},
      });
    });

    test('rejects malformed JSON and non-object JSON', () {
      expect(
        () => AgentCliFrame.decode(utf8.encode('{invalid')),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => AgentCliFrame.decode(utf8.encode('[]')),
        throwsA(isA<FormatException>()),
      );
    });

    test('rejects missing fields and unsupported additional fields', () {
      expect(
        () => AgentCliFrame.decode(utf8.encode(jsonEncode({'version': 1}))),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => AgentCliFrame.decode(
          _encodedFrame(extra: {'providerKey': 'secret'}),
        ),
        throwsA(isA<FormatException>()),
      );
    });

    test('rejects unsupported version and message type', () {
      expect(
        () => AgentCliFrame.decode(_encodedFrame(version: 2)),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => AgentCliFrame.decode(_encodedFrame(type: 'unknown')),
        throwsA(isA<FormatException>()),
      );
    });

    test('rejects empty and oversized request/session IDs', () {
      expect(
        () => AgentCliFrame.decode(_encodedFrame(requestId: '')),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => AgentCliFrame.decode(
          _encodedFrame(requestId: List<String>.filled(257, 'r').join()),
        ),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => AgentCliFrame.decode(
          _encodedFrame(sessionId: List<String>.filled(257, 's').join()),
        ),
        throwsA(isA<FormatException>()),
      );
    });

    test('rejects inbound frames larger than one MiB', () {
      final bytes = Uint8List(AgentCliFrame.maxFrameBytes + 1);
      expect(
        () => AgentCliFrame.decode(bytes),
        throwsA(isA<FormatException>()),
      );
    });

    test('rejects outbound frames larger than one MiB', () {
      final frame = AgentCliFrame(
        version: 1,
        requestId: 'request-3',
        sessionId: 'session-3',
        type: AgentCliMessageType.assistantDelta,
        payload: {
          'text': List<String>.filled(AgentCliFrame.maxFrameBytes, 'x').join(),
        },
      );

      expect(frame.encode, throwsA(isA<FormatException>()));
    });
  });
}

List<int> _encodedFrame({
  int version = 1,
  String requestId = 'request-1',
  String sessionId = 'session-1',
  String type = 'hello',
  Map<String, Object?> extra = const {},
}) => utf8.encode(
  jsonEncode({
    'version': version,
    'requestId': requestId,
    'sessionId': sessionId,
    'type': type,
    'payload': <String, Object?>{'ok': true},
    ...extra,
  }),
);
