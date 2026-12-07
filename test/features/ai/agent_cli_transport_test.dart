import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/features/ai/data/agent_cli_protocol.dart';
import 'package:varian/features/ai/data/agent_cli_transport.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'acknowledges each native frame after delivering it to listeners',
    () async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      const eventChannel = EventChannel('varian/agent_cli/events');
      const methodChannel = MethodChannel('varian/agent_cli/methods');
      final sinkReady = Completer<MockStreamHandlerEventSink>();
      final methodCalls = <MethodCall>[];
      messenger.setMockStreamHandler(
        eventChannel,
        MockStreamHandler.inline(
          onListen: (_, events) => sinkReady.complete(events),
        ),
      );
      messenger.setMockMethodCallHandler(methodChannel, (call) async {
        methodCalls.add(call);
        return null;
      });

      final transport = MethodChannelAgentCliTransport();
      final frameReceived = Completer<AgentCliIncomingFrame>();
      final subscription = transport.incoming.listen(frameReceived.complete);
      addTearDown(() async {
        await subscription.cancel();
        await transport.close();
        messenger.setMockStreamHandler(eventChannel, null);
        messenger.setMockMethodCallHandler(methodChannel, null);
      });

      final sink = await sinkReady.future;
      sink.success(<String, Object?>{
        'kind': 'frame',
        'connectionId': 'pipe-1',
        'frame': AgentCliFrame(
          version: AgentCliFrame.currentVersion,
          requestId: 'request-1',
          sessionId: 'session-1',
          type: AgentCliMessageType.heartbeat,
          payload: const <String, Object?>{},
        ).encode(),
      });

      final received = await frameReceived.future.timeout(
        const Duration(seconds: 1),
      );
      await messenger.platformMessagesFinished;

      expect(received.connectionId, 'pipe-1');
      expect(received.frame.type, AgentCliMessageType.heartbeat);
      expect(
        methodCalls.where((call) => call.method == 'ackFrame'),
        hasLength(1),
      );
      expect(
        methodCalls.singleWhere((call) => call.method == 'ackFrame').arguments,
        <String, Object?>{'connectionId': 'pipe-1'},
      );
    },
  );

  test(
    'acknowledges malformed native frames so the pipe can continue',
    () async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      const eventChannel = EventChannel('varian/agent_cli/events');
      const methodChannel = MethodChannel('varian/agent_cli/methods');
      final sinkReady = Completer<MockStreamHandlerEventSink>();
      final malformedFrame = Completer<Object>();
      final methodCalls = <MethodCall>[];
      messenger.setMockStreamHandler(
        eventChannel,
        MockStreamHandler.inline(
          onListen: (_, events) => sinkReady.complete(events),
        ),
      );
      messenger.setMockMethodCallHandler(methodChannel, (call) async {
        methodCalls.add(call);
        return null;
      });

      final transport = MethodChannelAgentCliTransport();
      final subscription = transport.incoming.listen(
        (_) {},
        onError: malformedFrame.complete,
      );
      addTearDown(() async {
        await subscription.cancel();
        await transport.close();
        messenger.setMockStreamHandler(eventChannel, null);
        messenger.setMockMethodCallHandler(methodChannel, null);
      });

      final sink = await sinkReady.future;
      sink.success(<String, Object?>{
        'kind': 'frame',
        'connectionId': 'pipe-1',
        'frame': Uint8List(0),
      });

      expect(await malformedFrame.future, isA<FormatException>());
      await messenger.platformMessagesFinished;
      expect(
        methodCalls.where((call) => call.method == 'ackFrame'),
        hasLength(1),
      );
    },
  );
}
