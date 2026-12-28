import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/ai_job.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/ai/data/ai_canvas_actions.dart';
import 'package:varian/features/ai/domain/ai_agent_registry.dart';
import 'package:varian/features/ai/domain/ai_canvas_agent_tools.dart';
import 'package:varian/features/ai/presentation/ai_panel.dart';

void main() {
  group('AI canvas agent tools', () {
    const expectedNames = {
      'get_ai_settings',
      'set_ai_settings',
      'get_context',
      'search_canvas_nodes',
      'search_canvas_connectors',
      'get_selection',
      'read_notes',
      'generate_diagram',
      'connect_canvas_nodes',
      'create_canvas_objects',
      'move_canvas_objects',
      'update_canvas_text',
      'group_nodes',
      'delete_canvas_objects',
      'duplicate_canvas_objects',
      'ungroup_canvas_objects',
      'transform_canvas_objects',
      'update_canvas_objects',
      'reorder_canvas_layers',
      'update_canvas_connectors',
      'delete_canvas_connectors',
      'tidy_nodes',
      'suggest_title',
      'generate_image',
      'generate_3d',
      'generate_video',
      'generate_deck',
    };
    // OpenCode keeps a frozen explicit permission allowlist. Settings and deck
    // generation tools are available through MCP and the OpenAI-compatible
    // executor first, and will be added to the ACP policy in a separate adapter
    // update.
    final expectedOpenCodeNames = {...expectedNames}
      ..removeWhere(
        (name) =>
            name == 'get_ai_settings' ||
            name == 'set_ai_settings' ||
            name == 'generate_deck',
      );

    test('exposes the same bounded allowlist to MCP and API providers', () {
      expect(
        aiCanvasAgentMcpTools.map((tool) => tool['name']).toSet(),
        expectedNames,
      );
      expect(aiCanvasAgentOpenAiTools, hasLength(expectedNames.length));
      expect(
        aiCanvasAgentOpenAiTools
            .map((tool) => (tool['function'] as Map)['name'])
            .toSet(),
        expectedNames.map((name) => 'varian_canvas_$name').toSet(),
      );
    });

    test('accepts only exact registered API function names', () {
      expect(
        aiCanvasAgentToolNameFromOpenAi('varian_canvas_generate_diagram'),
        'generate_diagram',
      );
      expect(aiCanvasAgentToolNameFromOpenAi('shell'), isNull);
      expect(aiCanvasAgentToolNameFromOpenAi('varian_canvas_shell'), isNull);
      expect(
        aiCanvasAgentToolNameFromOpenAi('varian_canvas_generate_diagram_v2'),
        isNull,
      );
    });

    test('labels access modes with the expected safety behavior', () {
      expect(AIAgentToolAccessMode.ask.label, 'Ask before changes');
      expect(
        AIAgentToolAccessMode.editAutomatically.label,
        'Edit automatically',
      );
      expect(AIAgentToolAccessMode.readOnly.label, 'Read-only');
    });

    test('OpenCode allowlist stays within approved canvas actions', () {
      final opencode = aiAgentDefinitionById('opencode')!;
      final config =
          jsonDecode(opencode.environment['OPENCODE_CONFIG_CONTENT']!)
              as Map<String, dynamic>;
      final permissions = config['permissions'] as List;
      final allowedActions = permissions
          .whereType<Map<String, dynamic>>()
          .where((permission) => permission['effect'] == 'allow')
          .map((permission) => permission['action'])
          .toSet();

      expect(
        allowedActions,
        expectedOpenCodeNames.map((name) => 'varian_canvas_$name').toSet(),
      );
      expect(
        permissions.whereType<Map<String, dynamic>>().where(
          (permission) => permission['effect'] == 'deny',
        ),
        isNotEmpty,
      );
    });

    test('AICanvasObjectSpec supports all extended canvas tool node types', () {
      final pollNode = AICanvasObjectSpec(
        type: 'poll',
        text: 'Which direction should we pick?',
        position: const Offset(100, 100),
        options: const ['Option Alpha', 'Option Beta'],
      ).toNode();
      expect(pollNode.type, NodeType.poll);
      expect((pollNode.payload as PollPayload).options, hasLength(2));

      final wheelNode = AICanvasObjectSpec(
        type: 'spinner_wheel',
        text: 'Sprint Roulette',
        position: const Offset(200, 100),
        segments: const ['Alice', 'Bob', 'Charlie'],
      ).toNode();
      expect(wheelNode.type, NodeType.spinnerWheel);
      expect((wheelNode.payload as SpinnerWheelPayload).segments, hasLength(3));

      final flipNode = AICanvasObjectSpec(
        type: 'flip_card',
        text: 'Front Question',
        backText: 'Back Answer',
        position: const Offset(300, 100),
      ).toNode();
      expect(flipNode.type, NodeType.flipCard);
      expect((flipNode.payload as FlipCardPayload).backText, 'Back Answer');

      final codeNode = AICanvasObjectSpec(
        type: 'code_block',
        text: 'print("hello");',
        language: 'python',
        position: const Offset(400, 100),
      ).toNode();
      expect(codeNode.type, NodeType.codeBlock);
      expect((codeNode.payload as CodeBlockPayload).language, 'python');

      final aiFlowNode = AICanvasObjectSpec(
        type: 'ai_flow_node',
        text: 'Summarize ideas',
        prompt: 'Cluster sticky notes into 3 themes',
        position: const Offset(500, 100),
      ).toNode();
      expect(aiFlowNode.type, NodeType.aiFlowNode);
      expect(
        (aiFlowNode.payload as AiFlowNodePayload).prompt,
        'Cluster sticky notes into 3 themes',
      );
    });

    test(
      'detectImplicitMediaCapability routes natural EN/ID prompts without mode switches',
      () {
        expect(
          detectImplicitMediaCapability(
            'Buatkan gambar kucing cyberpunk neon',
            hasImageSource: false,
          ),
          AICapability.textToImage,
        );
        expect(
          detectImplicitMediaCapability(
            'Generate an image of a minimalist studio',
            hasImageSource: false,
          ),
          AICapability.textToImage,
        );
        expect(
          detectImplicitMediaCapability(
            'Buat model 3D kursi kayu modern',
            hasImageSource: false,
          ),
          AICapability.textTo3D,
        );
        expect(
          detectImplicitMediaCapability(
            'Generate a 3D model from this photo',
            hasImageSource: true,
          ),
          AICapability.imageTo3D,
        );
        expect(
          detectImplicitMediaCapability(
            'Animate this image with slow zoom',
            hasImageSource: true,
          ),
          AICapability.imageToVideo,
        );
        expect(
          detectImplicitMediaCapability(
            'Summarize the sticky notes on this board',
            hasImageSource: false,
          ),
          isNull,
        );
      },
    );
  });
}
