typedef AIAgentCanvasToolHandler =
    Future<Map<String, dynamic>> Function(
      String toolName,
      Map<String, dynamic> arguments,
    );

enum AIAgentToolAccessMode { ask, editAutomatically, readOnly }

AIAgentToolAccessMode? aiAgentToolAccessModeFromName(Object? value) {
  if (value is! String) return null;
  for (final mode in AIAgentToolAccessMode.values) {
    if (mode.name == value) return mode;
  }
  return null;
}

extension AIAgentToolAccessModeLabel on AIAgentToolAccessMode {
  String get label => switch (this) {
    AIAgentToolAccessMode.ask => 'Ask before changes',
    AIAgentToolAccessMode.editAutomatically => 'Edit automatically',
    AIAgentToolAccessMode.readOnly => 'Read-only',
  };
}

class AICanvasAgentToolDefinition {
  final String name;
  final String description;
  final Map<String, dynamic> inputSchema;

  const AICanvasAgentToolDefinition({
    required this.name,
    required this.description,
    required this.inputSchema,
  });

  Map<String, dynamic> toMcpJson() => {
    'name': name,
    'description': description,
    'inputSchema': inputSchema,
  };

  Map<String, dynamic> toOpenAiJson() => {
    'type': 'function',
    'function': {
      'name': 'varian_canvas_$name',
      'description': description,
      'parameters': inputSchema,
    },
  };
}

const _emptyObject = <String, dynamic>{
  'type': 'object',
  'properties': <String, dynamic>{},
  'additionalProperties': false,
};

const _selectionSchema = <String, dynamic>{
  'type': 'object',
  'properties': <String, dynamic>{
    'nodeIds': {
      'type': 'array',
      'items': {'type': 'string', 'maxLength': 128},
      'maxItems': 100,
      'description': 'Node IDs from the supplied canvas context.',
    },
    'description': {'type': 'string', 'maxLength': 500},
  },
  'additionalProperties': false,
};

const _emptySettingsSchema = <String, dynamic>{
  'type': 'object',
  'properties': <String, dynamic>{},
  'additionalProperties': false,
};

const aiCanvasAgentTools = <AICanvasAgentToolDefinition>[
  AICanvasAgentToolDefinition(
    name: 'get_ai_settings',
    description:
        'Read the active Varian AI agent, access mode, design mode, and capability status. Secrets and credentials are never returned.',
    inputSchema: _emptySettingsSchema,
  ),
  AICanvasAgentToolDefinition(
    name: 'set_ai_settings',
    description:
        'Change the Varian AI access mode or design mode. This is allowed only in Edit automatically mode and never changes providers or credentials.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'toolAccessMode': {
          'type': 'string',
          'enum': ['ask', 'editAutomatically', 'readOnly'],
        },
        'designMode': {
          'type': 'string',
          'enum': ['general', 'layout', 'style', 'creative'],
        },
      },
      'minProperties': 1,
      'additionalProperties': false,
    },
  ),
  AICanvasAgentToolDefinition(
    name: 'get_context',
    description:
        'Read one page of the current canvas context. Use offset to continue through large documents.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'offset': {'type': 'integer', 'minimum': 0, 'maximum': 1000000},
        'limit': {'type': 'integer', 'minimum': 1, 'maximum': 100},
      },
      'additionalProperties': false,
    },
  ),
  AICanvasAgentToolDefinition(
    name: 'search_canvas_nodes',
    description:
        'Search all nodes in the active canvas by name, ID, type, parent, or visibility. Results are paginated.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'query': {'type': 'string', 'maxLength': 160},
        'nodeType': {'type': 'string', 'maxLength': 40},
        'parentId': {'type': 'string', 'maxLength': 128},
        'visible': {'type': 'boolean'},
        'offset': {'type': 'integer', 'minimum': 0, 'maximum': 1000000},
        'limit': {'type': 'integer', 'minimum': 1, 'maximum': 100},
      },
      'additionalProperties': false,
    },
  ),
  AICanvasAgentToolDefinition(
    name: 'search_canvas_connectors',
    description:
        'Search connectors in the active canvas by label or endpoint ID. Results are paginated.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'query': {'type': 'string', 'maxLength': 160},
        'nodeId': {'type': 'string', 'maxLength': 128},
        'offset': {'type': 'integer', 'minimum': 0, 'maximum': 1000000},
        'limit': {'type': 'integer', 'minimum': 1, 'maximum': 100},
      },
      'additionalProperties': false,
    },
  ),
  AICanvasAgentToolDefinition(
    name: 'get_selection',
    description:
        'Read selected nodes in the current context. An empty selection is returned when none are selected.',
    inputSchema: _emptyObject,
  ),
  AICanvasAgentToolDefinition(
    name: 'read_notes',
    description: 'Read sticky note text from the current canvas context.',
    inputSchema: _selectionSchema,
  ),
  AICanvasAgentToolDefinition(
    name: 'generate_diagram',
    description:
        'Propose a connected flow diagram on the canvas. The result is previewed before it is applied.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'title': {'type': 'string', 'maxLength': 100},
        'x': {'type': 'number', 'minimum': -100000, 'maximum': 100000},
        'y': {'type': 'number', 'minimum': -100000, 'maximum': 100000},
        'description': {'type': 'string', 'maxLength': 500},
      },
      'additionalProperties': false,
    },
  ),
  AICanvasAgentToolDefinition(
    name: 'connect_canvas_nodes',
    description:
        'Create labeled arrow connectors between existing nodes in the current canvas context. The user reviews the proposed connections before they are added.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'connections': {
          'type': 'array',
          'minItems': 1,
          'maxItems': 40,
          'items': {
            'type': 'object',
            'properties': {
              'sourceNodeId': {
                'type': 'string',
                'minLength': 1,
                'maxLength': 128,
              },
              'targetNodeId': {
                'type': 'string',
                'minLength': 1,
                'maxLength': 128,
              },
              'label': {'type': 'string', 'maxLength': 120},
            },
            'required': ['sourceNodeId', 'targetNodeId'],
            'additionalProperties': false,
          },
        },
        'description': {'type': 'string', 'maxLength': 500},
      },
      'required': ['connections'],
      'additionalProperties': false,
    },
  ),
  AICanvasAgentToolDefinition(
    name: 'create_canvas_objects',
    description:
        'Create canvas objects of any supported Varian tool type (text, sticky_note, rectangle, ellipse, diamond, frame, flip_card, code_block, action_button, matrix_2x2, timeline, poll, alignment_scale, spinner_wheel, sticky_stack, mind_map, mermaid, ai_flow_node, chart, table, todo_list). The user reviews proposed objects before they are added unless automatic edits are enabled.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'objects': {
          'type': 'array',
          'minItems': 1,
          'maxItems': 20,
          'items': {
            'type': 'object',
            'properties': {
              'type': {
                'type': 'string',
                'enum': [
                  'text',
                  'sticky_note',
                  'rectangle',
                  'ellipse',
                  'diamond',
                  'frame',
                  'flip_card',
                  'code_block',
                  'action_button',
                  'matrix_2x2',
                  'timeline',
                  'poll',
                  'alignment_scale',
                  'spinner_wheel',
                  'sticky_stack',
                  'mind_map',
                  'mermaid',
                  'ai_flow_node',
                  'chart',
                  'table',
                  'todo_list',
                ],
              },
              'text': {'type': 'string', 'minLength': 1, 'maxLength': 2000},
              'x': {'type': 'number', 'minimum': -100000, 'maximum': 100000},
              'y': {'type': 'number', 'minimum': -100000, 'maximum': 100000},
              'width': {'type': 'number', 'minimum': 40, 'maximum': 2000},
              'height': {'type': 'number', 'minimum': 40, 'maximum': 2000},
              'backText': {'type': 'string', 'maxLength': 2000},
              'language': {'type': 'string', 'maxLength': 40},
              'options': {
                'type': 'array',
                'items': {'type': 'string', 'maxLength': 200},
                'maxItems': 20,
              },
              'segments': {
                'type': 'array',
                'items': {'type': 'string', 'maxLength': 120},
                'maxItems': 24,
              },
              'prompt': {'type': 'string', 'maxLength': 2000},
              'source': {'type': 'string', 'maxLength': 4000},
              'items': {
                'type': 'array',
                'items': {'type': 'string', 'maxLength': 240},
                'maxItems': 30,
              },
            },
            'required': ['type', 'text', 'x', 'y'],
            'additionalProperties': false,
          },
        },
        'description': {'type': 'string', 'maxLength': 500},
      },
      'required': ['objects'],
      'additionalProperties': false,
    },
  ),
  AICanvasAgentToolDefinition(
    name: 'move_canvas_objects',
    description:
        'Move canvas objects in the current context to exact canvas coordinates. Locked objects cannot be moved. The user reviews the proposed positions before they change.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'moves': {
          'type': 'array',
          'minItems': 1,
          'maxItems': 100,
          'items': {
            'type': 'object',
            'properties': {
              'nodeId': {'type': 'string', 'minLength': 1, 'maxLength': 200},
              'x': {'type': 'number', 'minimum': -100000, 'maximum': 100000},
              'y': {'type': 'number', 'minimum': -100000, 'maximum': 100000},
            },
            'required': ['nodeId', 'x', 'y'],
            'additionalProperties': false,
          },
        },
        'description': {'type': 'string', 'maxLength': 500},
      },
      'required': ['moves'],
      'additionalProperties': false,
    },
  ),
  AICanvasAgentToolDefinition(
    name: 'update_canvas_text',
    description:
        'Edit the text of in-context text nodes, sticky notes, or basic shape labels. Locked or unsupported nodes cannot be edited. The user reviews the proposed text before it changes.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'edits': {
          'type': 'array',
          'minItems': 1,
          'maxItems': 100,
          'items': {
            'type': 'object',
            'properties': {
              'nodeId': {'type': 'string', 'minLength': 1, 'maxLength': 200},
              'text': {'type': 'string', 'minLength': 1, 'maxLength': 2000},
            },
            'required': ['nodeId', 'text'],
            'additionalProperties': false,
          },
        },
        'description': {'type': 'string', 'maxLength': 500},
      },
      'required': ['edits'],
      'additionalProperties': false,
    },
  ),
  AICanvasAgentToolDefinition(
    name: 'group_nodes',
    description:
        'Propose grouping nodes from the current context. The user reviews the change before it is applied.',
    inputSchema: _selectionSchema,
  ),
  AICanvasAgentToolDefinition(
    name: 'delete_canvas_objects',
    description:
        'Delete unlocked canvas objects and their attached connectors after user review. Child objects are included when a parent is deleted.',
    inputSchema: _selectionSchema,
  ),
  AICanvasAgentToolDefinition(
    name: 'duplicate_canvas_objects',
    description:
        'Duplicate canvas objects, their child objects, and connectors between duplicated objects after user review.',
    inputSchema: _selectionSchema,
  ),
  AICanvasAgentToolDefinition(
    name: 'ungroup_canvas_objects',
    description:
        'Ungroup one or more groups after user review. Groups containing locked children cannot be ungrouped.',
    inputSchema: _selectionSchema,
  ),
  AICanvasAgentToolDefinition(
    name: 'transform_canvas_objects',
    description:
        'Resize or rotate unlocked canvas objects. Width and height use canvas units; rotationDegrees uses degrees.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'transforms': {
          'type': 'array',
          'minItems': 1,
          'maxItems': 100,
          'items': {
            'type': 'object',
            'properties': {
              'nodeId': {'type': 'string', 'minLength': 1, 'maxLength': 128},
              'width': {'type': 'number', 'minimum': 40, 'maximum': 5000},
              'height': {'type': 'number', 'minimum': 40, 'maximum': 5000},
              'rotationDegrees': {
                'type': 'number',
                'minimum': -3600,
                'maximum': 3600,
              },
            },
            'required': ['nodeId'],
            'additionalProperties': false,
          },
        },
        'description': {'type': 'string', 'maxLength': 500},
      },
      'required': ['transforms'],
      'additionalProperties': false,
    },
  ),
  AICanvasAgentToolDefinition(
    name: 'update_canvas_objects',
    description:
        'Rename objects, change visibility or opacity, and update basic shape or text colors. Colors use #RRGGBB or #AARRGGBB.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'edits': {
          'type': 'array',
          'minItems': 1,
          'maxItems': 100,
          'items': {
            'type': 'object',
            'properties': {
              'nodeId': {'type': 'string', 'minLength': 1, 'maxLength': 128},
              'name': {'type': 'string', 'minLength': 1, 'maxLength': 160},
              'visible': {'type': 'boolean'},
              'opacity': {'type': 'number', 'minimum': 0, 'maximum': 1},
              'layerColor': {'type': 'string', 'maxLength': 9},
              'fillColor': {'type': 'string', 'maxLength': 9},
              'strokeColor': {'type': 'string', 'maxLength': 9},
              'textColor': {'type': 'string', 'maxLength': 9},
              'strokeWidth': {'type': 'number', 'minimum': 0, 'maximum': 64},
            },
            'required': ['nodeId'],
            'additionalProperties': false,
          },
        },
        'description': {'type': 'string', 'maxLength': 500},
      },
      'required': ['edits'],
      'additionalProperties': false,
    },
  ),
  AICanvasAgentToolDefinition(
    name: 'reorder_canvas_layers',
    description:
        'Move unlocked canvas objects to the front or back, or one layer forward or backward, after user review.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'nodeIds': {
          'type': 'array',
          'items': {'type': 'string', 'maxLength': 128},
          'minItems': 1,
          'maxItems': 100,
        },
        'operation': {
          'type': 'string',
          'enum': ['front', 'back', 'forward', 'backward'],
        },
        'description': {'type': 'string', 'maxLength': 500},
      },
      'required': ['nodeIds', 'operation'],
      'additionalProperties': false,
    },
  ),
  AICanvasAgentToolDefinition(
    name: 'update_canvas_connectors',
    description:
        'Edit connector labels, endpoints, route, line style, markers, animation, and width or color. Endpoints must be unlocked objects in this canvas.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'edits': {
          'type': 'array',
          'minItems': 1,
          'maxItems': 100,
          'items': {
            'type': 'object',
            'properties': {
              'edgeId': {'type': 'string', 'minLength': 1, 'maxLength': 128},
              'sourceNodeId': {'type': 'string', 'maxLength': 128},
              'targetNodeId': {'type': 'string', 'maxLength': 128},
              'label': {'type': 'string', 'maxLength': 120},
              'strokeColor': {'type': 'string', 'maxLength': 9},
              'strokeWidth': {'type': 'number', 'minimum': 0.5, 'maximum': 24},
              'routing': {
                'type': 'string',
                'enum': ['straight', 'orthogonal', 'curved'],
              },
              'strokeStyle': {
                'type': 'string',
                'enum': ['solid', 'dashed', 'dotted'],
              },
              'startMarker': {
                'type': 'string',
                'enum': ['none', 'arrow', 'circle', 'diamond'],
              },
              'endMarker': {
                'type': 'string',
                'enum': ['none', 'arrow', 'circle', 'diamond'],
              },
              'isAnimated': {'type': 'boolean'},
            },
            'required': ['edgeId'],
            'additionalProperties': false,
          },
        },
        'description': {'type': 'string', 'maxLength': 500},
      },
      'required': ['edits'],
      'additionalProperties': false,
    },
  ),
  AICanvasAgentToolDefinition(
    name: 'delete_canvas_connectors',
    description: 'Delete connectors from the active canvas after user review.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'edgeIds': {
          'type': 'array',
          'items': {'type': 'string', 'maxLength': 128},
          'minItems': 1,
          'maxItems': 100,
        },
        'description': {'type': 'string', 'maxLength': 500},
      },
      'required': ['edgeIds'],
      'additionalProperties': false,
    },
  ),
  AICanvasAgentToolDefinition(
    name: 'tidy_nodes',
    description:
        'Propose a layout for nodes from the current context. The user reviews the change before it is applied.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'nodeIds': {
          'type': 'array',
          'items': {'type': 'string', 'maxLength': 128},
          'maxItems': 100,
        },
        'strategy': {
          'type': 'string',
          'enum': [
            'smart_grid',
            'grid',
            'horizontal',
            'vertical',
            'align_left',
            'align_top',
          ],
        },
        'gap': {'type': 'number', 'minimum': 0, 'maximum': 500},
        'description': {'type': 'string', 'maxLength': 500},
      },
      'additionalProperties': false,
    },
  ),
  AICanvasAgentToolDefinition(
    name: 'suggest_title',
    description:
        'Propose a title for the current canvas context for user review.',
    inputSchema: _selectionSchema,
  ),
  AICanvasAgentToolDefinition(
    name: 'generate_image',
    description:
        'Generate an image from a text prompt (or edit/transform a selected or attached image) and place it directly onto the active canvas.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'prompt': {'type': 'string', 'minLength': 1, 'maxLength': 2000},
        'mode': {
          'type': 'string',
          'enum': [
            'text_to_image',
            'edit_image',
            'sketch_to_image',
            'reference_to_image',
          ],
        },
        'stylePreset': {'type': 'string', 'maxLength': 120},
        'sourceNodeId': {'type': 'string', 'maxLength': 128},
        'x': {'type': 'number', 'minimum': -100000, 'maximum': 100000},
        'y': {'type': 'number', 'minimum': -100000, 'maximum': 100000},
      },
      'required': ['prompt'],
      'additionalProperties': false,
    },
  ),
  AICanvasAgentToolDefinition(
    name: 'generate_3d',
    description:
        'Generate a 3D model from a text prompt or selected/attached image and place it onto the active canvas.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'prompt': {'type': 'string', 'minLength': 1, 'maxLength': 2000},
        'mode': {
          'type': 'string',
          'enum': ['text_to_3d', 'image_to_3d'],
        },
        'sourceNodeId': {'type': 'string', 'maxLength': 128},
        'x': {'type': 'number', 'minimum': -100000, 'maximum': 100000},
        'y': {'type': 'number', 'minimum': -100000, 'maximum': 100000},
      },
      'required': ['prompt'],
      'additionalProperties': false,
    },
  ),
  AICanvasAgentToolDefinition(
    name: 'generate_video',
    description:
        'Generate a video from a prompt and an attached or selected canvas image, then place the video card onto the active canvas.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'prompt': {'type': 'string', 'minLength': 1, 'maxLength': 2000},
        'sourceNodeId': {'type': 'string', 'maxLength': 128},
        'cameraMotion': {'type': 'string', 'maxLength': 120},
        'x': {'type': 'number', 'minimum': -100000, 'maximum': 100000},
        'y': {'type': 'number', 'minimum': -100000, 'maximum': 100000},
      },
      'required': ['prompt'],
      'additionalProperties': false,
    },
  ),
  AICanvasAgentToolDefinition(
    name: 'generate_deck',
    description:
        'Generate a multi-slide presentation deck from markdown notes or a structured slide outline, styled with the active Workspace Brand Kit, and add the slides to the active canvas.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'markdown': {
          'type': 'string',
          'maxLength': 20000,
          'description':
              'Markdown document with headings, bullets, KPI lines, quotes, and optional speaker notes.',
        },
        'title': {'type': 'string', 'maxLength': 200},
        'subtitle': {'type': 'string', 'maxLength': 300},
        'slides': {
          'type': 'array',
          'maxItems': 40,
          'items': {
            'type': 'object',
            'properties': {
              'title': {'type': 'string', 'minLength': 1, 'maxLength': 200},
              'subtitle': {'type': 'string', 'maxLength': 300},
              'bullets': {
                'type': 'array',
                'maxItems': 12,
                'items': {'type': 'string', 'maxLength': 400},
              },
              'metrics': {
                'type': 'array',
                'maxItems': 4,
                'items': {
                  'type': 'object',
                  'properties': {
                    'metric': {'type': 'string', 'maxLength': 60},
                    'label': {'type': 'string', 'maxLength': 120},
                  },
                  'required': ['metric', 'label'],
                  'additionalProperties': false,
                },
              },
              'quote': {'type': 'string', 'maxLength': 600},
              'quoteAttribution': {'type': 'string', 'maxLength': 160},
              'speakerNotes': {'type': 'string', 'maxLength': 2000},
              'layout': {
                'type': 'string',
                'enum': [
                  'title',
                  'section',
                  'bullets',
                  'twoColumn',
                  'kpi',
                  'quote',
                ],
              },
            },
            'required': ['title'],
            'additionalProperties': false,
          },
        },
        'format': {
          'type': 'string',
          'enum': [
            'slide16x9',
            'bannerWide',
            'socialSquare',
            'portraitPoster',
            'instagramStory',
            'linkedInCarousel',
            'youtubeThumbnail',
          ],
        },
        'brandKitId': {'type': 'string', 'maxLength': 128},
        'description': {'type': 'string', 'maxLength': 500},
      },
      'additionalProperties': false,
    },
  ),
];

List<Map<String, dynamic>> get aiCanvasAgentOpenAiTools =>
    aiCanvasAgentTools.map((tool) => tool.toOpenAiJson()).toList();

List<Map<String, dynamic>> get aiCanvasAgentMcpTools =>
    aiCanvasAgentTools.map((tool) => tool.toMcpJson()).toList();

String? aiCanvasAgentToolNameFromOpenAi(String name) {
  const prefix = 'varian_canvas_';
  if (!name.startsWith(prefix)) return null;
  final toolName = name.substring(prefix.length);
  return aiCanvasAgentTools.any((tool) => tool.name == toolName)
      ? toolName
      : null;
}
