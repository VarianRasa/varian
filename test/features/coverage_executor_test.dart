import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/features/ai/data/agent_cli_host.dart';
import 'package:varian/features/ai/data/agent_cli_protocol.dart';
import 'package:varian/features/ai/data/agent_cli_session_executor.dart';
import 'package:varian/features/ai/data/ai_service.dart';
import 'package:varian/features/ai/domain/agent_cli_session.dart';

AgentCliSession _session({AgentCliReadyContext? ctx}) => AgentCliSession(
  connectionId: 'conn-1',
  requestId: 'req-1',
  sessionId: 'sess-1',
  createdAt: DateTime.utc(2026),
  lastActivityAt: DateTime.utc(2026),
  readyContext: ctx,
);

AgentCliFrame _promptFrame(String prompt) => AgentCliFrame(
  version: 1,
  requestId: 'req-1',
  sessionId: 'sess-1',
  type: AgentCliMessageType.userPrompt,
  payload: {'prompt': prompt},
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('executor rejects prompts without ready context', (tester) async {
    late WidgetRef capturedRef;
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Consumer(
            builder: (context, ref, _) {
              capturedRef = ref;
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );
    final host = AgentCliHost();
    final ready = AgentCliReadyContext(
      userId: 'u1',
      projectId: 'p1',
      documentId: 'd1',
    );
    final executor = AgentCliSessionExecutor(
      capturedRef,
      host,
      () async => ready,
    );

    // No readyContext on session.
    await expectLater(
      executor.handlePrompt(_session(), _promptFrame('hello')),
      throwsA(isA<AgentCliModelException>()),
    );
    // Empty prompt.
    await expectLater(
      executor.handlePrompt(_session(ctx: ready), _promptFrame('   ')),
      throwsA(isA<AgentCliModelException>()),
    );
    // Overlong prompt.
    await expectLater(
      executor.handlePrompt(_session(ctx: ready), _promptFrame('x' * 4001)),
      throwsA(isA<AgentCliModelException>()),
    );
    // Non-string prompt payload.
    final badFrame = AgentCliFrame(
      version: 1,
      requestId: 'req-1',
      sessionId: 'sess-1',
      type: AgentCliMessageType.userPrompt,
      payload: {'prompt': 42},
    );
    await expectLater(
      executor.handlePrompt(_session(ctx: ready), badFrame),
      throwsA(isA<AgentCliModelException>()),
    );
    await executor.cancelTurn(_session(ctx: ready));
    await executor.endSession(_session(ctx: ready), 'done');
  });

  testWidgets('executor rejects stale ready context', (tester) async {
    late WidgetRef capturedRef;
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Consumer(
            builder: (context, ref, _) {
              capturedRef = ref;
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );
    final host = AgentCliHost();
    final ready = AgentCliReadyContext(
      userId: 'u1',
      projectId: 'p1',
      documentId: 'd1',
    );
    final stale = AgentCliReadyContext(
      userId: 'u1',
      projectId: 'p2',
      documentId: 'd1',
    );
    final executor = AgentCliSessionExecutor(
      capturedRef,
      host,
      () async => stale,
    );
    await expectLater(
      executor.handlePrompt(_session(ctx: ready), _promptFrame('hello')),
      throwsA(isA<AgentCliModelException>()),
    );
    final closed = _session(ctx: ready)..close('gone');
    final executor2 = AgentCliSessionExecutor(
      capturedRef,
      host,
      () async => ready,
    );
    await expectLater(
      executor2.handlePrompt(closed, _promptFrame('hello')),
      throwsA(isA<AgentCliModelException>()),
    );
  });

  test('ready context validity and equality', () {
    const a = AgentCliReadyContext(
      userId: 'u',
      projectId: 'p',
      documentId: 'd',
    );
    const b = AgentCliReadyContext(
      userId: 'u',
      projectId: 'p',
      documentId: 'd',
    );
    expect(a.isValid, isTrue);
    expect(a, b);
    expect(a.hashCode, b.hashCode);
    const blank = AgentCliReadyContext(
      userId: ' ',
      projectId: 'p',
      documentId: 'd',
    );
    expect(blank.isValid, isFalse);
  });

  test('canvas tab matching guard', () {
    expect(
      agentCliCanvasMatchesActiveTab(
        projectId: 'p1',
        activeTabIsCanvas: null,
        activeTabDocumentId: null,
      ),
      isTrue,
    );
    expect(
      agentCliCanvasMatchesActiveTab(
        projectId: 'p1',
        activeTabIsCanvas: false,
        activeTabDocumentId: 'p1',
      ),
      isFalse,
    );
    expect(
      agentCliCanvasMatchesActiveTab(
        projectId: 'p1',
        activeTabIsCanvas: true,
        activeTabDocumentId: 'p1',
      ),
      isTrue,
    );
    expect(
      agentCliCanvasMatchesActiveTab(
        projectId: 'p1',
        activeTabIsCanvas: true,
        activeTabDocumentId: 'p2',
      ),
      isFalse,
    );
  });

  test('session close is idempotent', () async {
    final s = _session();
    expect(s.isClosed, isFalse);
    s.close('bye');
    s.close('again');
    expect(s.isClosed, isTrue);
    expect(s.endedReason, 'bye');
    await s.closed;
  });
}
