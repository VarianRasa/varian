import 'dart:convert';

import '../../../domain/models/ai_job.dart';
import '../../../domain/models/node.dart';
import '../domain/ai_agent_registry.dart';
import '../domain/ai_agent_system_prompt.dart';
import '../domain/ai_canvas_agent_tools.dart';
import '../domain/ai_copilot_context.dart';
import '../domain/ai_provider_executor.dart';
import 'ai_agent_runtime_contract.dart';

class AIAgentACPProviderExecutor implements AIProviderExecutor {
  @override
  final String provider;
  final AIAgentRuntime runtime;

  AIAgentACPProviderExecutor({required this.provider, required this.runtime});

  final Map<String, AIAgentCanvasToolHandler> _toolHandlersByProject = {};

  void setCanvasToolHandler(
    String projectId,
    AIAgentCanvasToolHandler? handler,
  ) {
    if (handler == null) {
      _toolHandlersByProject.remove(projectId);
    } else {
      _toolHandlersByProject[projectId] = handler;
    }
  }

  Future<void> cancelPrompt(String projectId) =>
      runtime.cancelPrompt(agentId: provider, projectId: projectId);

  @override
  Future<AIJob> execute({
    required AIJob job,
    required List<CanvasNode> currentNodes,
  }) async {
    final definition = aiAgentDefinitionById(provider);
    if (definition == null || provider == openAICompatibleAgentId) {
      throw const AIAgentRuntimeException('The selected agent is unavailable.');
    }
    if (job.category != AICreativeCategory.aiAssistant) {
      throw AIAgentRuntimeException(
        '${definition.name} is connected for AI assistant conversations only.',
      );
    }

    final AIAgentRuntimeConversationState? conversationState =
        runtime is AIAgentRuntimeConversationState
        ? runtime as AIAgentRuntimeConversationState
        : null;
    final conversationHistory =
        conversationState != null &&
            conversationState.hasConversation(provider, job.projectId)
        ? const <Map<String, String>>[]
        : job.creativeParams?.conversationHistory ?? const [];
    final prompt = _buildPrompt(
      job,
      currentNodes,
      canvasToolsAvailable: _toolHandlersByProject.containsKey(job.projectId),
      conversationHistory: conversationHistory,
    );
    final imageBase64 = job.creativeParams?.sourceImageBase64;
    final response = await runtime.sendPrompt(
      agentId: provider,
      projectId: job.projectId,
      prompt: prompt,
      imageBase64: imageBase64,
      imageMimeType: job.creativeParams?.sourceImageMimeType,
      canvasToolHandler: _toolHandlersByProject[job.projectId],
    );
    return job.copyWith(
      status: AIJobStatus.completed,
      isSimulated: false,
      resultText: response,
      provider: provider,
      model: 'ACP agent-managed',
      proposedActions: const [],
      updatedAt: DateTime.now(),
    );
  }

  String _buildPrompt(
    AIJob job,
    List<CanvasNode> currentNodes, {
    required bool canvasToolsAvailable,
    required List<Map<String, String>> conversationHistory,
  }) {
    final rawContext = job.creativeParams?.extraConfig['copilotContext'];
    final context = rawContext is Map
        ? AICopilotContextSnapshot.fromJson(
            Map<String, dynamic>.from(rawContext),
          ).toPrompt()
        : jsonEncode(
            currentNodes
                .map(
                  (node) => {
                    'id': node.id,
                    'type': node.type.name,
                    'name': node.name,
                    'x': node.x,
                    'y': node.y,
                    'width': node.width,
                    'height': node.height,
                  },
                )
                .toList(growable: false),
          );
    final boundedContext = context.length <= 12000
        ? context
        : '${context.substring(0, 12000)}…[context truncated]';

    final boundedConversation = conversationHistory
        .take(16)
        .map((message) {
          final speaker = message['role'] == 'assistant' ? 'Agent' : 'User';
          final content = message['content']?.trim() ?? '';
          if (content.isEmpty) return '';
          return '$speaker: ${content.length <= 4000 ? content : content.substring(0, 4000)}';
        })
        .where((message) => message.isNotEmpty)
        .join('\n');
    final accessMode = aiAgentToolAccessModeFromName(
      job.creativeParams?.extraConfig['canvasToolAccessMode'],
    );
    final designMode = aiAgentDesignModeFromName(
      job.creativeParams?.extraConfig['canvasAgentDesignMode'],
    );

    return '''${buildVarianCanvasAgentSystemPrompt(canvasToolsAvailable: canvasToolsAvailable, toolAccessMode: accessMode, designMode: designMode)}

${boundedConversation.isEmpty ? '' : 'Recent conversation for continuity (use it to resolve follow-ups; do not repeat completed actions):\n$boundedConversation\n'}

${job.creativeParams?.sourceImageBase64?.trim().isNotEmpty == true ? 'The user attached an image. Inspect it as part of the request.' : ''}

Canvas context:
$boundedContext

User request:
${job.prompt}''';
  }
}
