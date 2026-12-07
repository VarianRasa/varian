class AIAgentDefinition {
  final String id;
  final String name;
  final String description;
  final String executable;
  final List<String> arguments;
  final Map<String, String> environment;
  final String setupInstructions;
  final bool supportsAgentAuthentication;
  final String? requiredSafeModeId;

  const AIAgentDefinition({
    required this.id,
    required this.name,
    required this.description,
    required this.executable,
    this.arguments = const [],
    this.environment = const {},
    required this.setupInstructions,
    this.supportsAgentAuthentication = true,
    this.requiredSafeModeId,
  });

  AIAgentDefinition copyWith({
    String? executable,
    List<String>? arguments,
    String? requiredSafeModeId,
  }) => AIAgentDefinition(
    id: id,
    name: name,
    description: description,
    executable: executable ?? this.executable,
    arguments: arguments ?? this.arguments,
    environment: environment,
    setupInstructions: setupInstructions,
    supportsAgentAuthentication: supportsAgentAuthentication,
    requiredSafeModeId: requiredSafeModeId ?? this.requiredSafeModeId,
  );
}

const openAICompatibleAgentId = 'openai-compatible-chat';
const customACPAgentId = 'custom-acp';

const aiAgentDefinitions = <AIAgentDefinition>[
  AIAgentDefinition(
    id: openAICompatibleAgentId,
    name: 'OpenAI compatible',
    description: 'Use the API provider configured in AI settings.',
    executable: '',
    setupInstructions: 'Configure an API endpoint and key in AI settings.',
    supportsAgentAuthentication: false,
  ),
  AIAgentDefinition(
    id: 'codex',
    name: 'Codex',
    description: 'Run Codex through its ACP adapter on this device.',
    executable: 'codex-acp',
    environment: {'INITIAL_AGENT_MODE': 'read-only'},
    requiredSafeModeId: 'read-only',
    setupInstructions:
        'Install with `npm install -g @agentclientprotocol/codex-acp`. Connect here, then use the sign-in method advertised by Codex.',
  ),
  AIAgentDefinition(
    id: 'claude-code',
    name: 'Claude Code',
    description: 'Run Claude Code through its official ACP adapter.',
    executable: 'claude-agent-acp',
    environment: {'CLAUDE_AGENT_ACP_PROTOCOL': 'v1'},
    requiredSafeModeId: 'plan',
    setupInstructions:
        'Install `@agentclientprotocol/claude-agent-acp`, connect, then complete a sign-in method advertised by its ACP adapter. You can also add an Anthropic API key in Varian settings.',
  ),
  AIAgentDefinition(
    id: 'opencode',
    name: 'OpenCode',
    description: 'Run OpenCode through ACP with sign-in from the Agent panel.',
    executable: 'opencode',
    arguments: ['acp'],
    environment: {
      'OPENCODE_CONFIG_CONTENT':
          '{"permissions":[{"action":"*","resource":"*","effect":"deny"},{"action":"varian_canvas_get_context","resource":"*","effect":"allow"},{"action":"varian_canvas_search_canvas_nodes","resource":"*","effect":"allow"},{"action":"varian_canvas_search_canvas_connectors","resource":"*","effect":"allow"},{"action":"varian_canvas_get_selection","resource":"*","effect":"allow"},{"action":"varian_canvas_read_notes","resource":"*","effect":"allow"},{"action":"varian_canvas_generate_diagram","resource":"*","effect":"allow"},{"action":"varian_canvas_connect_canvas_nodes","resource":"*","effect":"allow"},{"action":"varian_canvas_create_canvas_objects","resource":"*","effect":"allow"},{"action":"varian_canvas_move_canvas_objects","resource":"*","effect":"allow"},{"action":"varian_canvas_update_canvas_text","resource":"*","effect":"allow"},{"action":"varian_canvas_group_nodes","resource":"*","effect":"allow"},{"action":"varian_canvas_delete_canvas_objects","resource":"*","effect":"allow"},{"action":"varian_canvas_duplicate_canvas_objects","resource":"*","effect":"allow"},{"action":"varian_canvas_ungroup_canvas_objects","resource":"*","effect":"allow"},{"action":"varian_canvas_transform_canvas_objects","resource":"*","effect":"allow"},{"action":"varian_canvas_update_canvas_objects","resource":"*","effect":"allow"},{"action":"varian_canvas_reorder_canvas_layers","resource":"*","effect":"allow"},{"action":"varian_canvas_update_canvas_connectors","resource":"*","effect":"allow"},{"action":"varian_canvas_delete_canvas_connectors","resource":"*","effect":"allow"},{"action":"varian_canvas_tidy_nodes","resource":"*","effect":"allow"},{"action":"varian_canvas_suggest_title","resource":"*","effect":"allow"},{"action":"varian_canvas_generate_image","resource":"*","effect":"allow"},{"action":"varian_canvas_generate_3d","resource":"*","effect":"allow"},{"action":"varian_canvas_generate_video","resource":"*","effect":"allow"}],"policies":[{"action":"tool.use","resource":"shell:*","effect":"deny"},{"action":"tool.use","resource":"edit:*","effect":"deny"},{"action":"tool.use","resource":"write:*","effect":"deny"},{"action":"tool.use","resource":"patch:*","effect":"deny"},{"action":"tool.use","resource":"execute:*","effect":"deny"}]}',
    },
    requiredSafeModeId: 'plan',
    setupInstructions:
        'Install the `opencode` CLI and connect here. Then choose “Login with opencode” in the Agent panel to open its provider sign-in flow.',
    supportsAgentAuthentication: false,
  ),
  AIAgentDefinition(
    id: 'hermes',
    name: 'Hermes',
    description:
        'Run Hermes in Varian with an app-managed profile and canvas-only MCP tools.',
    executable: 'hermes',
    arguments: ['acp'],
    setupInstructions:
        'Install Hermes with ACP enabled, then use the sign-in method shown after connecting. Varian uses a separate Hermes profile and limits the ACP session to Varian canvas tools.',
  ),
  AIAgentDefinition(
    id: customACPAgentId,
    name: 'Custom ACP agent',
    description: 'Connect another locally installed ACP v1 agent.',
    executable: '',
    setupInstructions:
        'Set an executable and JSON argument list. Configure credentials in the agent itself; do not put secrets in arguments.',
  ),
];

AIAgentDefinition? aiAgentDefinitionById(String id) {
  for (final definition in aiAgentDefinitions) {
    if (definition.id == id) return definition;
  }
  return null;
}

bool isACPAgentId(String id) =>
    id != openAICompatibleAgentId && aiAgentDefinitionById(id) != null;
