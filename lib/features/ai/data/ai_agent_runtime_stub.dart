import '../domain/ai_agent_registry.dart';
import '../domain/ai_canvas_agent_tools.dart';
import 'ai_agent_runtime_contract.dart';

AIAgentRuntime createAIAgentRuntime({String? hermesProfileNameOverride}) =>
    const _UnsupportedAIAgentRuntime();

class _UnsupportedAIAgentRuntime implements AIAgentRuntime {
  const _UnsupportedAIAgentRuntime();

  AIAgentRuntimeException get _unsupported => const AIAgentRuntimeException(
    'Local ACP agents are available in the desktop app. The web app cannot launch local agent processes.',
  );

  @override
  Future<AIAgentConnectionInfo> connect(
    AIAgentDefinition definition, {
    Map<String, String> environment = const {},
  }) async => throw _unsupported;

  @override
  Future<void> authenticate(String agentId, String methodId) async =>
      throw _unsupported;

  @override
  Future<AIAgentTerminalAuthSession> startTerminalAuthentication(
    String agentId,
    String methodId,
  ) async => throw _unsupported;

  @override
  Future<void> logout(String agentId) async => throw _unsupported;

  @override
  Future<List<AIAgentSessionConfigOption>> prepareSession(
    String agentId,
    String projectId, {
    AIAgentCanvasToolHandler? canvasToolHandler,
  }) async => throw _unsupported;

  @override
  Future<List<AIAgentSessionConfigOption>> setSessionConfigOption(
    String agentId,
    String projectId,
    String configId,
    Object value, {
    AIAgentCanvasToolHandler? canvasToolHandler,
  }) async => throw _unsupported;

  @override
  Future<void> disconnect(String agentId) async {}

  @override
  Future<void> dispose() async {}

  @override
  Future<String> sendPrompt({
    required String agentId,
    required String projectId,
    required String prompt,
    String? imageBase64,
    String? imageMimeType,
    AIAgentCanvasToolHandler? canvasToolHandler,
  }) async => throw _unsupported;

  @override
  Future<void> cancelPrompt({
    required String agentId,
    required String projectId,
  }) async => throw _unsupported;
}
