import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/features/ai/data/ai_agent_runtime_contract.dart';
import 'package:varian/features/ai/domain/ai_canvas_agent_tools.dart';
import 'package:varian/features/ai/domain/ai_agent_registry.dart';
import 'package:varian/features/ai/state/ai_agent_provider.dart';

class _FakeAIAgentRuntime implements AIAgentRuntime {
  final disconnectStarted = Completer<String>();
  final sessionOption = const AIAgentSessionConfigOption(
    id: 'model',
    name: 'Model',
    category: 'model',
    type: AIAgentSessionConfigType.select,
    currentValue: 'provider/model-a',
    choices: [
      AIAgentSessionConfigChoice(value: 'provider/model-a', name: 'Model A'),
      AIAgentSessionConfigChoice(value: 'provider/model-b', name: 'Model B'),
    ],
  );
  Completer<void>? disconnectGate;
  Object? disconnectError;
  String? selectedModel;

  @override
  Future<AIAgentConnectionInfo> connect(
    AIAgentDefinition definition, {
    Map<String, String> environment = const {},
  }) async => const AIAgentConnectionInfo(
    agentName: 'Fake ACP Agent',
    authMethods: [AIAgentAuthMethod(id: 'login', name: 'Login')],
    supportsCanvasTools: true,
  );

  @override
  Future<void> authenticate(String agentId, String methodId) async {}

  @override
  Future<void> cancelPrompt({
    required String agentId,
    required String projectId,
  }) async {}

  @override
  Future<void> disconnect(String agentId) async {
    if (!disconnectStarted.isCompleted) disconnectStarted.complete(agentId);
    final gate = disconnectGate;
    if (gate != null) await gate.future;
    final error = disconnectError;
    if (error != null) throw error;
  }

  @override
  Future<void> dispose() async {}

  @override
  Future<void> logout(String agentId) async {}

  @override
  Future<List<AIAgentSessionConfigOption>> prepareSession(
    String agentId,
    String projectId, {
    AIAgentCanvasToolHandler? canvasToolHandler,
  }) async => [sessionOption];

  @override
  Future<AIAgentTerminalAuthSession> startTerminalAuthentication(
    String agentId,
    String methodId,
  ) async => throw UnimplementedError();

  @override
  Future<String> sendPrompt({
    required String agentId,
    required String projectId,
    required String prompt,
    String? imageBase64,
    String? imageMimeType,
    AIAgentCanvasToolHandler? canvasToolHandler,
  }) async => 'OK';

  @override
  Future<List<AIAgentSessionConfigOption>> setSessionConfigOption(
    String agentId,
    String projectId,
    String configId,
    Object value, {
    AIAgentCanvasToolHandler? canvasToolHandler,
  }) async {
    selectedModel = value.toString();
    return [sessionOption.withCurrentValue(value)];
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('selects a session model and completes agent disconnect', () async {
    final runtime = _FakeAIAgentRuntime()..disconnectGate = Completer<void>();
    final container = ProviderContainer(
      overrides: [aiAgentRuntimeProvider.overrideWithValue(runtime)],
    );
    addTearDown(container.dispose);
    final notifier = container.read(aiAgentSettingsProvider.notifier);
    await notifier.ready;
    await notifier.selectProvider('opencode');
    await notifier.connectSelected();
    await notifier.refreshSessionConfiguration(projectId: 'project-1');

    await notifier.setSessionConfigurationOption(
      projectId: 'project-1',
      configId: 'model',
      value: 'provider/model-b',
    );
    expect(runtime.selectedModel, 'provider/model-b');
    expect(
      container
          .read(aiAgentSettingsProvider)
          .sessionConfigOptions
          .single
          .currentValue,
      'provider/model-b',
    );

    final disconnecting = notifier.disconnectSelected();
    expect(await runtime.disconnectStarted.future, 'opencode');
    expect(container.read(aiAgentSettingsProvider).isDisconnecting, isTrue);
    runtime.disconnectGate!.complete();
    await disconnecting;

    final state = container.read(aiAgentSettingsProvider);
    expect(state.isConnected, isFalse);
    expect(state.isDisconnecting, isFalse);
    expect(state.message, 'OpenCode disconnected.');
  });

  test('a failed disconnect remains visible and can be retried', () async {
    final runtime = _FakeAIAgentRuntime()
      ..disconnectError = const AIAgentRuntimeException(
        'Process still running.',
      );
    final container = ProviderContainer(
      overrides: [aiAgentRuntimeProvider.overrideWithValue(runtime)],
    );
    addTearDown(container.dispose);
    final notifier = container.read(aiAgentSettingsProvider.notifier);
    await notifier.ready;
    await notifier.selectProvider('codex');
    await notifier.connectSelected();

    await notifier.disconnectSelected();

    final state = container.read(aiAgentSettingsProvider);
    expect(state.isConnected, isTrue);
    expect(state.isDisconnecting, isFalse);
    expect(state.message, contains('Process still running.'));
    expect(state.messageIsError, isTrue);
  });

  test('provider switching reports a failed previous-agent shutdown', () async {
    final runtime = _FakeAIAgentRuntime()
      ..disconnectError = const AIAgentRuntimeException(
        'Process still running.',
      );
    final container = ProviderContainer(
      overrides: [aiAgentRuntimeProvider.overrideWithValue(runtime)],
    );
    addTearDown(container.dispose);
    final notifier = container.read(aiAgentSettingsProvider.notifier);
    await notifier.ready;
    await notifier.selectProvider('codex');
    await notifier.connectSelected();

    await notifier.selectProvider('opencode');

    final state = container.read(aiAgentSettingsProvider);
    expect(state.selectedProviderId, 'opencode');
    expect(state.message, 'Process still running.');
    expect(state.messageIsError, isTrue);
  });
}
