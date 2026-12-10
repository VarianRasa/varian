import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:varian/features/ai/data/agent_cli_host.dart';
import 'package:varian/features/ai/data/agent_cli_transport.dart';
import 'package:varian/features/ai/data/agent_cli_protocol.dart';
import 'package:varian/features/ai/domain/agent_cli_session.dart';

void main() {
  group('AgentCliHost', () {
    late _FakeAgentCliTransport transport;
    late AgentCliReadyContext? readyContext;
    late AgentCliHost host;

    setUp(() {
      transport = _FakeAgentCliTransport();
      readyContext = null;
      host = AgentCliHost(
        readinessPollInterval: const Duration(milliseconds: 5),
        sessionIdleTimeout: const Duration(seconds: 1),
      );
    });

    tearDown(() async {
      await host.dispose();
      await transport.dispose();
    });

    test('waits for authenticated writable project readiness', () async {
      await host.start(
        transport: transport,
        resolveReadyContext: () async => readyContext,
      );

      transport.connect('cli-1');
      transport.receive('cli-1', _helloFrame());
      await _flushEvents();

      expect(transport.sent.map((event) => event.frame.type), [
        AgentCliMessageType.hostWaitingForAppReady,
      ]);
      expect(host.activeSession?.isReady, isFalse);

      readyContext = _readyContext();
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(transport.sent.last.frame.type, AgentCliMessageType.hostReady);
      expect(transport.sent.last.frame.requestId, 'request-1');
      expect(transport.sent.last.frame.sessionId, 'session-1');
      expect(host.activeSession?.readyContext, readyContext);
    });

    test('returns a typed busy response for a second CLI connection', () async {
      readyContext = _readyContext();
      await host.start(
        transport: transport,
        resolveReadyContext: () async => readyContext,
      );
      transport.connect('cli-1');
      transport.receive('cli-1', _helloFrame());
      await _flushEvents();

      transport.connect('cli-2');
      transport.receive(
        'cli-2',
        _helloFrame(requestId: 'request-2', sessionId: 'session-2'),
      );
      await _flushEvents();

      expect(transport.sent.last.connectionId, 'cli-2');
      expect(transport.sent.last.frame.type, AgentCliMessageType.sessionBusy);
      expect(transport.sent.last.frame.requestId, 'request-2');
      expect(transport.sent.last.frame.sessionId, 'session-2');
      expect(host.activeSession?.connectionId, 'cli-1');
    });

    test(
      'rejects a duplicate hello request ID without creating a new session',
      () async {
        readyContext = _readyContext();
        await host.start(
          transport: transport,
          resolveReadyContext: () async => readyContext,
        );
        transport.connect('cli-1');
        transport.receive('cli-1', _helloFrame());
        await _flushEvents();
        final sessionBeforeDuplicate = host.activeSession;

        transport.receive('cli-1', _helloFrame());
        await _flushEvents();

        expect(transport.sent.last.frame.type, AgentCliMessageType.turnFailed);
        expect(
          transport.sent.last.frame.payload['code'],
          'duplicate_request_id',
        );
        expect(host.activeSession, same(sessionBeforeDuplicate));
      },
    );

    test('clears transient session state on end_session', () async {
      readyContext = _readyContext();
      await host.start(
        transport: transport,
        resolveReadyContext: () async => readyContext,
      );
      transport.connect('cli-1');
      transport.receive('cli-1', _helloFrame());
      await _flushEvents();
      expect(host.activeSession, isNotNull);

      transport.receive(
        'cli-1',
        _frame(type: AgentCliMessageType.endSession, requestId: 'request-end'),
      );
      await _flushEvents();

      expect(transport.sent.last.frame.type, AgentCliMessageType.sessionEnded);
      expect(host.activeSession, isNull);
    });

    test(
      'fails the session when sign-in or writable context is lost',
      () async {
        readyContext = _readyContext();
        await host.start(
          transport: transport,
          resolveReadyContext: () async => readyContext,
        );
        transport.connect('cli-1');
        transport.receive('cli-1', _helloFrame());
        await _flushEvents();
        expect(host.activeSession?.isReady, isTrue);

        readyContext = null;
        await Future<void>.delayed(const Duration(milliseconds: 20));

        expect(
          transport.sent.last.frame.type,
          AgentCliMessageType.sessionEnded,
        );
        expect(transport.sent.last.frame.payload['reason'], 'app_context_lost');
        expect(host.activeSession, isNull);
      },
    );

    test('clears transient session state on disconnect', () async {
      readyContext = _readyContext();
      await host.start(
        transport: transport,
        resolveReadyContext: () async => readyContext,
      );
      transport.connect('cli-1');
      transport.receive('cli-1', _helloFrame());
      await _flushEvents();
      expect(host.activeSession, isNotNull);

      transport.disconnect('cli-1');
      await _flushEvents();

      expect(host.activeSession, isNull);
    });

    test('acknowledges heartbeat and refreshes session activity', () async {
      readyContext = _readyContext();
      await host.start(
        transport: transport,
        resolveReadyContext: () async => readyContext,
      );
      transport.connect('cli-1');
      transport.receive('cli-1', _helloFrame());
      await _flushEvents();

      transport.receive(
        'cli-1',
        _frame(type: AgentCliMessageType.heartbeat, requestId: 'heartbeat-1'),
      );
      await _flushEvents();

      expect(transport.sent.last.frame.type, AgentCliMessageType.heartbeatAck);
      expect(transport.sent.last.frame.requestId, 'heartbeat-1');
      expect(host.activeSession, isNotNull);
    });

    test('acknowledges cancellation when no turn is active', () async {
      readyContext = _readyContext();
      await host.start(
        transport: transport,
        resolveReadyContext: () async => readyContext,
      );
      transport.connect('cli-1');
      transport.receive('cli-1', _helloFrame());
      await _flushEvents();

      transport.receive(
        'cli-1',
        _frame(type: AgentCliMessageType.cancelTurn, requestId: 'cancel-1'),
      );
      await _flushEvents();

      expect(transport.sent.last.frame.type, AgentCliMessageType.turnComplete);
      expect(transport.sent.last.frame.payload['cancelled'], isTrue);
      expect(host.activeSession, isNotNull);
    });

    test(
      'correlates terminal approval to the exact pending proposal ID',
      () async {
        final approvalResolved = Completer<bool>();
        host = AgentCliHost(
          readinessPollInterval: const Duration(seconds: 1),
          onUserPrompt: (session, _) async {
            approvalResolved.complete(
              await host.requestTerminalApproval(
                session: session,
                approvalId: 'canvas-approval-1',
                type: AgentCliMessageType.toolProposal,
                payload: const {'action': 'createCanvasObjects'},
                timeout: const Duration(seconds: 1),
              ),
            );
          },
        );
        await host.start(
          transport: transport,
          resolveReadyContext: () async => _readyContext(),
        );
        transport.connect('cli-1');
        transport.receive('cli-1', _helloFrame());
        await _flushEvents();
        final sessionId = host.activeSession!.sessionId;
        transport.receive(
          'cli-1',
          _frame(type: AgentCliMessageType.userPrompt, requestId: 'prompt-1'),
        );
        await _flushEvents();

        final proposal = transport.sent.singleWhere(
          (event) => event.frame.type == AgentCliMessageType.toolProposal,
        );
        expect(proposal.frame.payload['approvalId'], 'canvas-approval-1');
        transport.receive(
          'cli-1',
          _frame(
            type: AgentCliMessageType.approvalResponse,
            requestId: 'wrong-approval-response',
            sessionId: sessionId,
            payload: const {'approvalId': 'different-id', 'approved': true},
          ),
        );
        await _flushEvents();
        expect(transport.sent.last.frame.type, AgentCliMessageType.turnFailed);
        expect(approvalResolved.isCompleted, isFalse);

        transport.receive(
          'cli-1',
          _frame(
            type: AgentCliMessageType.approvalResponse,
            requestId: 'approval-response-1',
            sessionId: sessionId,
            payload: const {
              'approvalId': 'canvas-approval-1',
              'approved': true,
            },
          ),
        );
        await _flushEvents();

        expect(await approvalResolved.future, isTrue);
      },
    );

    test('cancelling a turn fails its pending terminal approval', () async {
      final approvalResolved = Completer<bool>();
      late AgentCliHost cancelHost;
      cancelHost = AgentCliHost(
        readinessPollInterval: const Duration(seconds: 1),
        onUserPrompt: (session, _) async {
          approvalResolved.complete(
            await cancelHost.requestTerminalApproval(
              session: session,
              approvalId: 'canvas-approval-cancel',
              type: AgentCliMessageType.toolProposal,
              payload: const {'action': 'createCanvasObjects'},
              timeout: const Duration(seconds: 5),
            ),
          );
        },
        onCancelTurn: (_, _) async {},
      );
      final cancelTransport = _FakeAgentCliTransport();
      addTearDown(() async {
        await cancelHost.dispose();
        await cancelTransport.dispose();
      });
      await cancelHost.start(
        transport: cancelTransport,
        resolveReadyContext: () async => _readyContext(),
      );
      cancelTransport.connect('cli-1');
      cancelTransport.receive('cli-1', _helloFrame());
      await _flushEvents();
      cancelTransport.receive(
        'cli-1',
        _frame(type: AgentCliMessageType.userPrompt, requestId: 'prompt-1'),
      );
      await _flushEvents();
      expect(
        cancelTransport.sent.any(
          (event) => event.frame.type == AgentCliMessageType.toolProposal,
        ),
        isTrue,
      );

      cancelTransport.receive(
        'cli-1',
        _frame(type: AgentCliMessageType.cancelTurn, requestId: 'cancel-1'),
      );
      await _flushEvents();

      expect(await approvalResolved.future, isFalse);
      expect(
        cancelTransport.sent.any(
          (event) =>
              event.frame.requestId == 'prompt-1' &&
              event.frame.type == AgentCliMessageType.turnComplete,
        ),
        isTrue,
      );
    });

    test(
      'does not claim an active turn was cancelled without a handler',
      () async {
        final activePrompt = Completer<void>();
        final cancelTransport = _FakeAgentCliTransport();
        final cancelHost = AgentCliHost(
          readinessPollInterval: const Duration(seconds: 1),
          onUserPrompt: (_, _) => activePrompt.future,
        );
        addTearDown(() async {
          if (!activePrompt.isCompleted) activePrompt.complete();
          await cancelHost.dispose();
          await cancelTransport.dispose();
        });
        await cancelHost.start(
          transport: cancelTransport,
          resolveReadyContext: () async => _readyContext(),
        );
        cancelTransport.connect('cli-1');
        cancelTransport.receive('cli-1', _helloFrame());
        await _flushEvents();
        cancelTransport.receive(
          'cli-1',
          _frame(type: AgentCliMessageType.userPrompt, requestId: 'prompt-1'),
        );
        await Future<void>.delayed(const Duration(milliseconds: 5));
        cancelTransport.receive(
          'cli-1',
          _frame(type: AgentCliMessageType.cancelTurn, requestId: 'cancel-1'),
        );
        await _flushEvents();

        expect(
          cancelTransport.sent.last.frame.type,
          AgentCliMessageType.turnFailed,
        );
        expect(
          cancelTransport.sent.last.frame.payload['code'],
          'cancel_unavailable',
        );
        expect(cancelHost.activeSession?.isClosed, isFalse);
        expect(activePrompt.isCompleted, isFalse);

        activePrompt.complete();
      },
    );

    test('acknowledges an active turn after its cancel handler runs', () async {
      final activePrompt = Completer<void>();
      final cancelTransport = _FakeAgentCliTransport();
      var cancelCalls = 0;
      final cancelHost = AgentCliHost(
        readinessPollInterval: const Duration(seconds: 1),
        onUserPrompt: (_, _) => activePrompt.future,
        onCancelTurn: (_, _) async {
          cancelCalls++;
          activePrompt.complete();
        },
      );
      addTearDown(() async {
        if (!activePrompt.isCompleted) activePrompt.complete();
        await cancelHost.dispose();
        await cancelTransport.dispose();
      });
      await cancelHost.start(
        transport: cancelTransport,
        resolveReadyContext: () async => _readyContext(),
      );
      cancelTransport.connect('cli-1');
      cancelTransport.receive('cli-1', _helloFrame());
      await _flushEvents();
      cancelTransport.receive(
        'cli-1',
        _frame(type: AgentCliMessageType.userPrompt, requestId: 'prompt-1'),
      );
      await Future<void>.delayed(const Duration(milliseconds: 5));
      cancelTransport.receive(
        'cli-1',
        _frame(type: AgentCliMessageType.cancelTurn, requestId: 'cancel-1'),
      );
      await _flushEvents();

      expect(cancelCalls, 1);
      expect(
        cancelTransport.sent.last.frame.type,
        AgentCliMessageType.turnComplete,
      );
      expect(cancelTransport.sent.last.frame.payload['cancelled'], isTrue);
      expect(cancelHost.activeSession, isNotNull);
    });

    test('sends at most one overload response per connection', () async {
      final activePrompt = Completer<void>();
      final overloadTransport = _FakeAgentCliTransport();
      final overloadHost = AgentCliHost(
        readinessPollInterval: const Duration(seconds: 1),
        maxConcurrentIncomingFrames: 1,
        onUserPrompt: (_, _) => activePrompt.future,
      );
      addTearDown(() async {
        if (!activePrompt.isCompleted) activePrompt.complete();
        await overloadHost.dispose();
        await overloadTransport.dispose();
      });
      await overloadHost.start(
        transport: overloadTransport,
        resolveReadyContext: () async => _readyContext(),
      );
      overloadTransport.connect('cli-1');
      overloadTransport.receive('cli-1', _helloFrame());
      await _flushEvents();
      overloadTransport.receive(
        'cli-1',
        _frame(type: AgentCliMessageType.userPrompt, requestId: 'prompt-1'),
      );
      await Future<void>.delayed(const Duration(milliseconds: 5));
      for (var index = 0; index < 100; index++) {
        overloadTransport.receive(
          'cli-1',
          _frame(
            type: AgentCliMessageType.heartbeat,
            requestId: 'heartbeat-$index',
          ),
        );
      }
      await _flushEvents();

      expect(
        overloadTransport.sent
            .where(
              (event) =>
                  event.frame.type == AgentCliMessageType.turnFailed &&
                  event.frame.payload['code'] == 'host_busy',
            )
            .length,
        1,
      );
      expect(overloadHost.activeSession, isNull);
      activePrompt.complete();
    });

    test('ends the transient session when the app host shuts down', () async {
      readyContext = _readyContext();
      await host.start(
        transport: transport,
        resolveReadyContext: () async => readyContext,
      );
      transport.connect('cli-1');
      transport.receive('cli-1', _helloFrame());
      await _flushEvents();

      await host.dispose();

      expect(transport.sent.last.frame.type, AgentCliMessageType.sessionEnded);
      expect(transport.sent.last.frame.payload['reason'], 'app_shutdown');
      expect(host.activeSession, isNull);
    });

    test('ends an idle session and permits a fresh session', () async {
      var now = DateTime(2026, 11, 24, 12);
      final timedTransport = _FakeAgentCliTransport();
      final timedHost = AgentCliHost(
        readinessPollInterval: const Duration(milliseconds: 5),
        sessionIdleTimeout: const Duration(milliseconds: 20),
        clock: () => now,
      );
      addTearDown(() async {
        await timedHost.dispose();
        await timedTransport.dispose();
      });
      await timedHost.start(
        transport: timedTransport,
        resolveReadyContext: () async => _readyContext(),
      );
      timedTransport.connect('cli-1');
      timedTransport.receive('cli-1', _helloFrame());
      await _flushEvents();
      expect(timedHost.activeSession, isNotNull);

      now = now.add(const Duration(seconds: 1));
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(
        timedTransport.sent.last.frame.type,
        AgentCliMessageType.sessionEnded,
      );
      expect(
        timedTransport.sent.last.frame.payload['reason'],
        'heartbeat_timeout',
      );
      expect(timedHost.activeSession, isNull);

      timedTransport.connect('cli-2');
      timedTransport.receive(
        'cli-2',
        _helloFrame(requestId: 'request-2', sessionId: 'session-2'),
      );
      await _flushEvents();
      expect(timedHost.activeSession?.connectionId, 'cli-2');
    });

    test('revalidates app context before dispatching a prompt', () async {
      AgentCliReadyContext? currentContext = _readyContext();
      var promptDispatched = false;
      final scopedTransport = _FakeAgentCliTransport();
      final scopedHost = AgentCliHost(
        readinessPollInterval: const Duration(seconds: 1),
        onUserPrompt: (_, _) async {
          promptDispatched = true;
        },
      );
      addTearDown(() async {
        await scopedHost.dispose();
        await scopedTransport.dispose();
      });
      await scopedHost.start(
        transport: scopedTransport,
        resolveReadyContext: () async => currentContext,
      );
      scopedTransport.connect('cli-1');
      scopedTransport.receive('cli-1', _helloFrame());
      await _flushEvents();

      currentContext = const AgentCliReadyContext(
        userId: 'user-1',
        projectId: 'project-2',
        documentId: 'document-2',
      );
      scopedTransport.receive(
        'cli-1',
        _frame(type: AgentCliMessageType.userPrompt, requestId: 'prompt-1'),
      );
      await Future<void>.delayed(const Duration(milliseconds: 10));

      expect(promptDispatched, isFalse);
      expect(
        scopedTransport.sent.last.frame.type,
        AgentCliMessageType.sessionEnded,
      );
      expect(scopedHost.activeSession, isNull);
    });

    test('rejects overlapping prompts while one turn is running', () async {
      final promptDone = Completer<void>();
      var promptCount = 0;
      final promptTransport = _FakeAgentCliTransport();
      final promptHost = AgentCliHost(
        readinessPollInterval: const Duration(seconds: 1),
        onUserPrompt: (_, _) {
          promptCount++;
          return promptDone.future;
        },
      );
      addTearDown(() async {
        if (!promptDone.isCompleted) promptDone.complete();
        await promptHost.dispose();
        await promptTransport.dispose();
      });
      await promptHost.start(
        transport: promptTransport,
        resolveReadyContext: () async => _readyContext(),
      );
      promptTransport.connect('cli-1');
      promptTransport.receive('cli-1', _helloFrame());
      await _flushEvents();
      promptTransport.receive(
        'cli-1',
        _frame(type: AgentCliMessageType.userPrompt, requestId: 'prompt-1'),
      );
      await Future<void>.delayed(const Duration(milliseconds: 5));
      promptTransport.receive(
        'cli-1',
        _frame(type: AgentCliMessageType.userPrompt, requestId: 'prompt-2'),
      );
      await Future<void>.delayed(const Duration(milliseconds: 5));

      expect(promptCount, 1);
      expect(
        promptTransport.sent.last.frame.type,
        AgentCliMessageType.turnFailed,
      );
      expect(
        promptTransport.sent.last.frame.payload['code'],
        'turn_in_progress',
      );
      promptDone.complete();
    });

    test(
      'disconnects the session while canceled work drains in the app',
      () async {
        final activePrompt = Completer<void>();
        final sessionTransport = _FakeAgentCliTransport();
        AgentCliSession? firstSession;
        var promptCount = 0;
        String? endedReason;
        final sessionHost = AgentCliHost(
          readinessPollInterval: const Duration(seconds: 1),
          onUserPrompt: (session, _) {
            promptCount++;
            if (promptCount == 1) {
              firstSession = session;
              return activePrompt.future;
            }
            return Future<void>.value();
          },
          onSessionEnded: (session, reason) async {
            endedReason = reason;
            expect(session.isClosed, isTrue);
            expect(session.endedReason, reason);
          },
        );
        addTearDown(() async {
          if (!activePrompt.isCompleted) activePrompt.complete();
          await sessionHost.dispose();
          await sessionTransport.dispose();
        });
        await sessionHost.start(
          transport: sessionTransport,
          resolveReadyContext: () async => _readyContext(),
        );
        sessionTransport.connect('cli-1');
        sessionTransport.receive('cli-1', _helloFrame());
        await _flushEvents();
        sessionTransport.receive(
          'cli-1',
          _frame(type: AgentCliMessageType.userPrompt, requestId: 'prompt-1'),
        );
        await Future<void>.delayed(const Duration(milliseconds: 5));
        expect(promptCount, 1);

        sessionTransport.disconnect('cli-1');
        await Future<void>.delayed(const Duration(milliseconds: 10));

        expect(endedReason, 'disconnected');
        expect(firstSession?.isClosed, isTrue);
        expect(sessionHost.activeSession, isNull);
        expect(activePrompt.isCompleted, isFalse);

        sessionTransport.connect('cli-2');
        sessionTransport.receive(
          'cli-2',
          _helloFrame(requestId: 'request-1', sessionId: 'session-2'),
        );
        await _flushEvents();
        sessionTransport.receive(
          'cli-2',
          _frame(
            type: AgentCliMessageType.userPrompt,
            requestId: 'prompt-1',
            sessionId: 'session-2',
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 5));

        expect(sessionHost.activeSession?.connectionId, 'cli-2');
        expect(promptCount, 2);
        expect(activePrompt.isCompleted, isFalse);
        activePrompt.complete();
        await _flushEvents();
      },
    );

    test('caps request IDs within one transient session', () async {
      final limitedTransport = _FakeAgentCliTransport();
      final limitedHost = AgentCliHost(
        readinessPollInterval: const Duration(seconds: 1),
        maxSeenRequestIds: 2,
      );
      addTearDown(() async {
        await limitedHost.dispose();
        await limitedTransport.dispose();
      });
      await limitedHost.start(
        transport: limitedTransport,
        resolveReadyContext: () async => _readyContext(),
      );
      limitedTransport.connect('cli-1');
      limitedTransport.receive('cli-1', _helloFrame());
      await _flushEvents();
      limitedTransport.receive(
        'cli-1',
        _frame(type: AgentCliMessageType.cancelTurn, requestId: 'cancel-1'),
      );
      await _flushEvents();
      limitedTransport.receive(
        'cli-1',
        _frame(type: AgentCliMessageType.cancelTurn, requestId: 'cancel-2'),
      );
      await Future<void>.delayed(const Duration(milliseconds: 5));

      expect(
        limitedTransport.sent.any(
          (event) =>
              event.frame.type == AgentCliMessageType.turnFailed &&
              event.frame.payload['code'] == 'request_limit_exceeded',
        ),
        isTrue,
      );
      expect(limitedHost.activeSession, isNull);
    });

    test('cancels an active turn when app context is lost', () async {
      final activePrompt = Completer<void>();
      final contextTransport = _FakeAgentCliTransport();
      AgentCliReadyContext? context = _readyContext();
      AgentCliSession? activeSession;
      var cancellationRequested = false;
      final contextHost = AgentCliHost(
        readinessPollInterval: const Duration(milliseconds: 5),
        onUserPrompt: (session, _) {
          activeSession = session;
          return activePrompt.future;
        },
        onSessionEnded: (session, reason) async {
          if (reason == 'app_context_lost') {
            cancellationRequested = true;
            activePrompt.complete();
          }
        },
      );
      addTearDown(() async {
        if (!activePrompt.isCompleted) activePrompt.complete();
        await contextHost.dispose();
        await contextTransport.dispose();
      });
      await contextHost.start(
        transport: contextTransport,
        resolveReadyContext: () async => context,
      );
      contextTransport.connect('cli-1');
      contextTransport.receive('cli-1', _helloFrame());
      await _flushEvents();
      contextTransport.receive(
        'cli-1',
        _frame(type: AgentCliMessageType.userPrompt, requestId: 'prompt-1'),
      );
      await Future<void>.delayed(const Duration(milliseconds: 5));

      context = null;
      await Future<void>.delayed(const Duration(milliseconds: 15));

      expect(cancellationRequested, isTrue);
      expect(activeSession?.isClosed, isTrue);
      expect(contextHost.activeSession, isNull);
    });

    test('signals cancellation before app shutdown closes transport', () async {
      final activePrompt = Completer<void>();
      final shutdownTransport = _FakeAgentCliTransport();
      AgentCliSession? activeSession;
      final shutdownHost = AgentCliHost(
        readinessPollInterval: const Duration(seconds: 1),
        onUserPrompt: (session, _) {
          activeSession = session;
          return activePrompt.future;
        },
        onSessionEnded: (session, reason) async {
          expect(reason, 'app_shutdown');
          expect(session.isClosed, isTrue);
          activePrompt.complete();
        },
      );
      addTearDown(() async {
        if (!activePrompt.isCompleted) activePrompt.complete();
        await shutdownHost.dispose();
        await shutdownTransport.dispose();
      });
      await shutdownHost.start(
        transport: shutdownTransport,
        resolveReadyContext: () async => _readyContext(),
      );
      shutdownTransport.connect('cli-1');
      shutdownTransport.receive('cli-1', _helloFrame());
      await _flushEvents();
      shutdownTransport.receive(
        'cli-1',
        _frame(type: AgentCliMessageType.userPrompt, requestId: 'prompt-1'),
      );
      await Future<void>.delayed(const Duration(milliseconds: 5));

      await shutdownHost.dispose();
      await Future<void>.delayed(const Duration(milliseconds: 5));

      expect(activeSession?.isClosed, isTrue);
      expect(
        shutdownTransport.sent.last.frame.type,
        AgentCliMessageType.sessionEnded,
      );
    });
  });

  group('agent CLI active canvas readiness', () {
    test('waits on a Notes tab and resumes on the matching canvas tab', () {
      expect(
        agentCliCanvasMatchesActiveTab(
          projectId: 'project-1',
          activeTabIsCanvas: false,
          activeTabDocumentId: 'note-1',
        ),
        isFalse,
      );
      expect(
        agentCliCanvasMatchesActiveTab(
          projectId: 'project-1',
          activeTabIsCanvas: true,
          activeTabDocumentId: 'project-2',
        ),
        isFalse,
      );
      expect(
        agentCliCanvasMatchesActiveTab(
          projectId: 'project-1',
          activeTabIsCanvas: true,
          activeTabDocumentId: 'project-1',
        ),
        isTrue,
      );
    });
  });
}

AgentCliReadyContext _readyContext() => const AgentCliReadyContext(
  userId: 'user-1',
  projectId: 'project-1',
  documentId: 'document-1',
);

AgentCliFrame _helloFrame({
  String requestId = 'request-1',
  String sessionId = 'session-1',
}) => AgentCliFrame(
  version: AgentCliFrame.currentVersion,
  requestId: requestId,
  sessionId: sessionId,
  type: AgentCliMessageType.hello,
  payload: const {'client': 'varian_cli'},
);

AgentCliFrame _frame({
  required AgentCliMessageType type,
  String requestId = 'request-1',
  String sessionId = 'session-1',
  Map<String, Object?> payload = const {},
}) => AgentCliFrame(
  version: AgentCliFrame.currentVersion,
  requestId: requestId,
  sessionId: sessionId,
  type: type,
  payload: payload,
);

Future<void> _flushEvents() => Future<void>.delayed(Duration.zero);

final class _FakeAgentCliTransport implements AgentCliTransport {
  final _incoming = StreamController<AgentCliIncomingFrame>.broadcast();
  final _connectionStates =
      StreamController<AgentCliConnectionState>.broadcast();
  final sent = <AgentCliOutgoingFrame>[];

  @override
  Stream<AgentCliIncomingFrame> get incoming => _incoming.stream;

  @override
  Stream<AgentCliConnectionState> get connectionState =>
      _connectionStates.stream;

  @override
  Future<void> send(AgentCliOutgoingFrame frame) async {
    sent.add(frame);
  }

  @override
  Future<void> close() async {}

  void connect(String connectionId) => _connectionStates.add(
    AgentCliConnectionState(
      connectionId: connectionId,
      status: AgentCliConnectionStatus.connected,
    ),
  );

  void disconnect(String connectionId) => _connectionStates.add(
    AgentCliConnectionState(
      connectionId: connectionId,
      status: AgentCliConnectionStatus.disconnected,
    ),
  );

  void receive(String connectionId, AgentCliFrame frame) => _incoming.add(
    AgentCliIncomingFrame(connectionId: connectionId, frame: frame),
  );

  Future<void> dispose() async {
    await _incoming.close();
    await _connectionStates.close();
  }
}
