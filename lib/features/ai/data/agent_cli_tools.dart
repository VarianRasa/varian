import 'dart:async';
import 'dart:ui';

import 'package:uuid/uuid.dart';

import '../../../domain/models/connector_edge.dart';
import '../../../domain/models/node.dart';
import '../../../domain/models/node_payload.dart';
import '../domain/agent_cli_session.dart';
import '../domain/ai_canvas_agent_tools.dart';
import '../domain/ai_copilot_context.dart';
import 'agent_cli_protocol.dart';
import 'ai_canvas_actions.dart';

typedef AgentCliResolveToolContext =
    Future<AgentCliToolContext?> Function({
      required String sessionId,
      required String projectId,
      required String documentId,
    });

typedef AgentCliPreviewCanvasAction =
    Future<AgentCliActionProposal?> Function({
      required String projectId,
      required String documentId,
      required AICanvasAction action,
    });

typedef AgentCliApplyCanvasAction =
    Future<Map<String, Object?>?> Function({
      required String projectId,
      required String documentId,
      required String transactionId,
    });

typedef AgentCliRejectCanvasAction =
    Future<void> Function({
      required String projectId,
      required String transactionId,
    });

typedef AgentCliResolveCanvasHistory =
    Future<AgentCliCanvasHistoryState?> Function({
      required String projectId,
      required String documentId,
    });

typedef AgentCliApplyCanvasHistoryAction =
    Future<bool> Function({
      required String projectId,
      required String documentId,
      required bool redo,
      String? transactionId,
    });

typedef AgentCliRequestTerminalApproval =
    Future<bool> Function({
      required String sessionId,
      required String approvalId,
      required AgentCliMessageType type,
      required Map<String, Object?> payload,
      required Duration timeout,
    });

typedef AgentCliResolveMediaConfirmation =
    Future<AgentCliMediaConfirmation?> Function({
      required AgentCliToolContext context,
      required String toolName,
      required Map<String, dynamic> arguments,
    });

typedef AgentCliSubmitMediaJob =
    Future<Map<String, Object?>> Function(AgentCliMediaJobRequest request);

/// The bounded app context offered to one CLI turn.
///
/// The resolver must return live user, project, document, permission, and node
/// state. This object is re-resolved after a terminal approval before any
/// action is applied or media job is submitted.
final class AgentCliToolContext {
  final String userId;
  final String projectId;
  final String documentId;
  final bool canEditCanvas;
  final bool truncated;
  final AICopilotContextSnapshot snapshot;
  final List<CanvasNode> nodes;
  final List<CanvasEdge> edges;

  AgentCliToolContext({
    required this.userId,
    required this.projectId,
    required this.documentId,
    required this.canEditCanvas,
    this.truncated = false,
    required this.snapshot,
    required List<CanvasNode> nodes,
    List<CanvasEdge> edges = const [],
  }) : nodes = List.unmodifiable(nodes),
       edges = List.unmodifiable(edges);

  bool matches({
    required AgentCliReadyContext sessionContext,
    required String projectId,
    required String documentId,
  }) =>
      userId == sessionContext.userId &&
      this.projectId == projectId &&
      this.documentId == documentId &&
      snapshot.projectId == projectId &&
      sessionContext.projectId == projectId &&
      sessionContext.documentId == documentId;
}

/// A staged, typed transaction that can be shown to the terminal user.
final class AgentCliActionProposal {
  final String transactionId;
  final AICanvasAction action;
  final String summary;
  final String? previewText;
  final int plannedNodes;
  final int plannedEdges;
  final List<String> targetIds;

  AgentCliActionProposal({
    required this.transactionId,
    required this.action,
    required this.summary,
    this.previewText,
    this.plannedNodes = 0,
    this.plannedEdges = 0,
    List<String> targetIds = const [],
  }) : targetIds = List.unmodifiable(targetIds);
}

/// The live undo and redo boundary for one app-bound canvas session.
final class AgentCliCanvasHistoryState {
  final int undoDepth;
  final int redoDepth;
  final String? undoTransactionId;
  final String undoSummary;
  final List<String> undoTargetIds;
  final Object? undoBoundary;
  final Object? redoBoundary;

  AgentCliCanvasHistoryState({
    required this.undoDepth,
    required this.redoDepth,
    this.undoTransactionId,
    this.undoSummary = 'Undo the most recent canvas change',
    List<String> undoTargetIds = const [],
    this.undoBoundary,
    this.redoBoundary,
  }) : undoTargetIds = List.unmodifiable(undoTargetIds);

  bool get canUndo => undoDepth > 0;
  bool get canRedo => redoDepth > 0;
}

/// Safe metadata shown before one potentially billable media request.
final class AgentCliMediaConfirmation {
  final String operation;
  final String provider;
  final String model;
  final String outputSemantics;
  final String sourceSummary;
  final String billingNotice;
  final String? replacementNodeId;
  final String? providerSettingsBinding;

  const AgentCliMediaConfirmation({
    required this.provider,
    required this.model,
    required this.outputSemantics,
    required this.sourceSummary,
    required this.billingNotice,
    this.operation = '',
    this.replacementNodeId,
    this.providerSettingsBinding,
  });

  Map<String, Object?> toPayload({
    required String toolName,
    required String approvalId,
  }) => {
    'approvalId': approvalId,
    'operation': operation.isEmpty ? toolName : operation,
    'provider': provider,
    'model': model,
    'outputSemantics': outputSemantics,
    'sourceSummary': sourceSummary,
    'billingNotice': billingNotice,
    if (replacementNodeId != null) 'replacementNodeId': replacementNodeId,
  };
}

/// One approved media operation tied to the document that confirmed it.
final class AgentCliMediaJobRequest {
  final String sessionId;
  final String projectId;
  final String documentId;
  final String toolName;
  final String prompt;
  final String provider;
  final String model;
  final String outputSemantics;
  final String sourceSummary;
  final String? replacementNodeId;
  final String? providerSettingsBinding;
  final Map<String, dynamic> arguments;

  AgentCliMediaJobRequest({
    required this.sessionId,
    required this.projectId,
    required this.documentId,
    required this.toolName,
    required this.prompt,
    required this.provider,
    required this.model,
    required this.outputSemantics,
    required this.sourceSummary,
    this.replacementNodeId,
    this.providerSettingsBinding,
    required Map<String, dynamic> arguments,
  }) : arguments = Map.unmodifiable(arguments);
}

final class AgentCliToolResult {
  final bool ok;
  final Map<String, Object?> data;
  final String? error;

  const AgentCliToolResult._({
    required this.ok,
    this.data = const {},
    this.error,
  });

  factory AgentCliToolResult.success(Map<String, Object?> data) =>
      AgentCliToolResult._(ok: true, data: Map.unmodifiable(data));

  factory AgentCliToolResult.failure(String error, {String? status}) =>
      AgentCliToolResult._(
        ok: false,
        error: error,
        data: Map.unmodifiable({'status': ?status}),
      );

  Map<String, Object?> toJson() => {
    'ok': ok,
    ...data,
    if (error != null) 'error': error,
  };
}

const _agentCliMediaTools = <AICanvasAgentToolDefinition>[
  AICanvasAgentToolDefinition(
    name: 'generate_image',
    description:
        'Generate an image using the app-configured provider after terminal confirmation.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'prompt': {'type': 'string', 'minLength': 1, 'maxLength': 4000},
        'outputMode': {
          'type': 'string',
          'enum': ['insert', 'replace'],
        },
        'replaceNodeId': {'type': 'string', 'maxLength': 128},
      },
      'required': ['prompt'],
      'additionalProperties': false,
    },
  ),
  AICanvasAgentToolDefinition(
    name: 'edit_image',
    description:
        'Edit an in-context image using the app-configured provider after terminal confirmation.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'prompt': {'type': 'string', 'minLength': 1, 'maxLength': 4000},
        'sourceNodeId': {'type': 'string', 'minLength': 1, 'maxLength': 128},
        'outputMode': {
          'type': 'string',
          'enum': ['insert', 'replace'],
        },
      },
      'required': ['prompt', 'sourceNodeId'],
      'additionalProperties': false,
    },
  ),
  AICanvasAgentToolDefinition(
    name: 'generate_video_from_image',
    description:
        'Generate a video from an in-context image using the configured video provider after terminal confirmation.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'prompt': {'type': 'string', 'minLength': 1, 'maxLength': 4000},
        'sourceNodeId': {'type': 'string', 'minLength': 1, 'maxLength': 128},
      },
      'required': ['prompt', 'sourceNodeId'],
      'additionalProperties': false,
    },
  ),
  AICanvasAgentToolDefinition(
    name: 'generate_3d',
    description:
        'Generate a 3D model from a prompt or an in-context image using the configured provider after terminal confirmation.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'prompt': {'type': 'string', 'minLength': 1, 'maxLength': 4000},
        'sourceNodeId': {'type': 'string', 'maxLength': 128},
        'outputMode': {
          'type': 'string',
          'enum': ['insert', 'replace'],
        },
        'replaceNodeId': {'type': 'string', 'maxLength': 128},
      },
      'required': ['prompt'],
      'additionalProperties': false,
    },
  ),
];

List<AICanvasAgentToolDefinition> get agentCliToolDefinitions => [
  ...aiCanvasAgentTools,
  ..._agentCliHistoryTools,
  ..._agentCliMediaTools,
];

const _agentCliHistoryTools = <AICanvasAgentToolDefinition>[
  AICanvasAgentToolDefinition(
    name: 'undo_canvas',
    description:
        'Undo the most recent canvas change after terminal approval. This follows the app canvas undo history.',
    inputSchema: {
      'type': 'object',
      'properties': <String, dynamic>{},
      'additionalProperties': false,
    },
  ),
  AICanvasAgentToolDefinition(
    name: 'redo_canvas',
    description:
        'Redo the most recently undone canvas change after terminal approval.',
    inputSchema: {
      'type': 'object',
      'properties': <String, dynamic>{},
      'additionalProperties': false,
    },
  ),
];

List<Map<String, dynamic>> get agentCliOpenAiTools =>
    agentCliToolDefinitions.map((tool) => tool.toOpenAiJson()).toList();

/// Implements the CLI's fixed tool allow-list and confirmation boundaries.
///
/// All persistence, permission checks, transaction freshness, and media job
/// creation remain behind injected app-owned callbacks.
final class AgentCliToolDispatcher {
  final AgentCliResolveToolContext resolveContext;
  final AgentCliResolveToolContext? resolveApprovedMediaContext;
  final AgentCliReadyContext sessionContext;
  final AgentCliPreviewCanvasAction previewAction;
  final AgentCliApplyCanvasAction applyAction;
  final AgentCliRejectCanvasAction rejectAction;
  final AgentCliResolveCanvasHistory? resolveCanvasHistory;
  final AgentCliApplyCanvasHistoryAction? applyCanvasHistoryAction;
  final AgentCliRequestTerminalApproval? requestApproval;
  final AgentCliResolveMediaConfirmation resolveMediaConfirmation;
  final AgentCliSubmitMediaJob submitMediaJob;
  final Duration approvalTimeout;
  final String Function() approvalIdFactory;
  final Set<String> _usedApprovalIds = <String>{};
  final Set<String> _createdNodeIds = <String>{};

  AgentCliToolDispatcher({
    required this.resolveContext,
    this.resolveApprovedMediaContext,
    required this.sessionContext,
    required this.previewAction,
    required this.applyAction,
    required this.rejectAction,
    this.resolveCanvasHistory,
    this.applyCanvasHistoryAction,
    required this.requestApproval,
    required this.resolveMediaConfirmation,
    required this.submitMediaJob,
    this.approvalTimeout = const Duration(seconds: 90),
    String Function()? approvalIdFactory,
  }) : approvalIdFactory = approvalIdFactory ?? _newApprovalId;

  static String _newApprovalId() => const Uuid().v4();

  Future<AgentCliToolResult> dispatch({
    required String sessionId,
    required String projectId,
    required String documentId,
    required String toolName,
    required Map<String, dynamic> arguments,
  }) async {
    if (!agentCliToolDefinitions.any((tool) => tool.name == toolName)) {
      return AgentCliToolResult.failure('Unknown Varian agent tool.');
    }
    final context = await _resolveMatchingContext(
      sessionId: sessionId,
      projectId: projectId,
      documentId: documentId,
      sessionContext: sessionContext,
    );
    if (context == null) {
      return AgentCliToolResult.failure(
        'The active account, project, or document changed.',
        status: 'stale_context',
      );
    }

    if (_agentCliMediaTools.any((tool) => tool.name == toolName)) {
      return _dispatchMedia(
        sessionId: sessionId,
        projectId: projectId,
        documentId: documentId,
        toolName: toolName,
        arguments: arguments,
        sessionContext: sessionContext,
        context: context,
      );
    }
    return _dispatchCanvas(
      sessionId: sessionId,
      projectId: projectId,
      documentId: documentId,
      toolName: toolName,
      arguments: arguments,
      sessionContext: sessionContext,
      context: context,
    );
  }

  Future<AgentCliToolContext?> _resolveMatchingContext({
    required String sessionId,
    required String projectId,
    required String documentId,
    required AgentCliReadyContext sessionContext,
    AgentCliResolveToolContext? resolver,
  }) async {
    final current = await (resolver ?? resolveContext)(
      sessionId: sessionId,
      projectId: projectId,
      documentId: documentId,
    );
    if (current == null ||
        !current.matches(
          sessionContext: sessionContext,
          projectId: projectId,
          documentId: documentId,
        )) {
      return null;
    }
    return current;
  }

  Future<AgentCliToolResult> _dispatchCanvas({
    required String sessionId,
    required String projectId,
    required String documentId,
    required String toolName,
    required Map<String, dynamic> arguments,
    required AgentCliReadyContext sessionContext,
    required AgentCliToolContext context,
  }) async {
    try {
      final allowedNodeIds = _allowedNodeIds(context);
      switch (toolName) {
        case 'undo_canvas':
        case 'redo_canvas':
          _validateKeys(arguments, const {});
          return _dispatchHistoryAction(
            sessionId: sessionId,
            projectId: projectId,
            documentId: documentId,
            toolName: toolName,
            sessionContext: sessionContext,
            context: context,
          );
        case 'get_context':
          _validateKeys(arguments, const {'offset', 'limit'});
          final offset = _boundedInteger(
            arguments['offset'] ?? 0,
            'offset',
            minimum: 0,
            maximum: 1000000,
          );
          final limit = _boundedInteger(
            arguments['limit'] ?? 100,
            'limit',
            minimum: 1,
            maximum: 100,
          );
          final pageNodes = context.nodes.skip(offset).take(limit).toList();
          final nextOffset = offset + pageNodes.length;
          return AgentCliToolResult.success({
            'context': {
              'projectId': context.projectId,
              'documentId': context.documentId,
              'scope': context.snapshot.scope.name,
              'frameId': context.snapshot.frameId,
              'pageId': context.snapshot.pageId,
              'selectedNodeIds': context.snapshot.selectedNodeIds
                  .where(allowedNodeIds.contains)
                  .take(100)
                  .toList(growable: false),
              'nodes': pageNodes
                  .map(_canvasNodeSummary)
                  .toList(growable: false),
              'totalNodes': context.nodes.length,
              'offset': offset,
              'nextOffset': nextOffset,
              'hasMoreNodes': nextOffset < context.nodes.length,
              'connectors': context.edges
                  .take(100)
                  .map(_canvasEdgeSummary)
                  .toList(growable: false),
              'totalConnectors': context.edges.length,
              'connectorsTruncated': context.edges.length > 100,
              'assets': context.snapshot.assets
                  .take(50)
                  .map(_boundedAssetSummary)
                  .toList(growable: false),
              'truncated':
                  context.truncated ||
                  context.nodes.length > pageNodes.length ||
                  context.snapshot.assets.length > 50,
            },
          });
        case 'search_canvas_nodes':
          _validateKeys(arguments, const {
            'query',
            'nodeType',
            'parentId',
            'visible',
            'offset',
            'limit',
          });
          final query = _optionalSearchString(arguments['query'], 'query');
          final nodeType = _optionalSearchString(
            arguments['nodeType'],
            'nodeType',
          );
          final parentId = arguments['parentId'];
          if (parentId != null &&
              (parentId is! String ||
                  parentId.isEmpty ||
                  parentId.length > 128 ||
                  !allowedNodeIds.contains(parentId))) {
            throw const FormatException(
              'parentId must reference a node in the active canvas.',
            );
          }
          final visible = arguments['visible'];
          if (visible != null && visible is! bool) {
            throw const FormatException('visible must be a boolean.');
          }
          final offset = _boundedInteger(
            arguments['offset'] ?? 0,
            'offset',
            minimum: 0,
            maximum: 1000000,
          );
          final limit = _boundedInteger(
            arguments['limit'] ?? 50,
            'limit',
            minimum: 1,
            maximum: 100,
          );
          final normalizedQuery = query?.toLowerCase();
          final matches = context.nodes
              .where((node) {
                if (nodeType != null && node.type.name != nodeType) {
                  return false;
                }
                if (parentId != null && node.parentId != parentId) return false;
                if (visible != null && node.visible != visible) return false;
                if (normalizedQuery == null) return true;
                return node.id.toLowerCase().contains(normalizedQuery) ||
                    node.type.name.toLowerCase().contains(normalizedQuery) ||
                    (node.name?.toLowerCase().contains(normalizedQuery) ??
                        false);
              })
              .toList(growable: false);
          final results = matches.skip(offset).take(limit).toList();
          return AgentCliToolResult.success({
            'results': results.map(_canvasNodeSummary).toList(),
            'totalMatches': matches.length,
            'offset': offset,
            'nextOffset': offset + results.length,
            'hasMore': offset + results.length < matches.length,
          });
        case 'search_canvas_connectors':
          _validateKeys(arguments, const {
            'query',
            'nodeId',
            'offset',
            'limit',
          });
          final query = _optionalSearchString(arguments['query'], 'query');
          final nodeId = arguments['nodeId'];
          if (nodeId != null &&
              (nodeId is! String ||
                  nodeId.isEmpty ||
                  nodeId.length > 128 ||
                  !allowedNodeIds.contains(nodeId))) {
            throw const FormatException(
              'nodeId must reference a node in the active canvas.',
            );
          }
          final offset = _boundedInteger(
            arguments['offset'] ?? 0,
            'offset',
            minimum: 0,
            maximum: 1000000,
          );
          final limit = _boundedInteger(
            arguments['limit'] ?? 50,
            'limit',
            minimum: 1,
            maximum: 100,
          );
          final normalizedQuery = query?.toLowerCase();
          final matches = context.edges
              .where((edge) {
                if (nodeId != null &&
                    edge.sourceNodeId != nodeId &&
                    edge.targetNodeId != nodeId) {
                  return false;
                }
                if (normalizedQuery == null) return true;
                return edge.id.toLowerCase().contains(normalizedQuery) ||
                    (edge.label?.toLowerCase().contains(normalizedQuery) ??
                        false) ||
                    (edge.sourceNodeId?.toLowerCase().contains(
                          normalizedQuery,
                        ) ??
                        false) ||
                    (edge.targetNodeId?.toLowerCase().contains(
                          normalizedQuery,
                        ) ??
                        false);
              })
              .toList(growable: false);
          final results = matches.skip(offset).take(limit).toList();
          return AgentCliToolResult.success({
            'results': results.map(_canvasEdgeSummary).toList(),
            'totalMatches': matches.length,
            'offset': offset,
            'nextOffset': offset + results.length,
            'hasMore': offset + results.length < matches.length,
          });
        case 'get_selection':
          if (arguments.isNotEmpty) {
            return AgentCliToolResult.failure(
              'This canvas tool does not accept arguments.',
            );
          }
          final selectedIds = context.snapshot.selectedNodeIds
              .where(allowedNodeIds.contains)
              .toList(growable: false);
          return AgentCliToolResult.success({
            'selectedNodeIds': selectedIds,
            'nodes': context.snapshot.nodes
                .where((node) => selectedIds.contains(node['id']))
                .take(100)
                .map(_boundedNodeSummary)
                .toList(growable: false),
          });
        case 'read_notes':
          _validateKeys(arguments, const {'nodeIds', 'description'});
          _toolDescription(arguments);
          final ids = _requestedNodeIds(
            arguments,
            allowedNodeIds,
            defaults: context.snapshot.selectedNodeIds.isNotEmpty
                ? context.snapshot.selectedNodeIds
                : allowedNodeIds.take(100),
          );
          final notes = context.nodes
              .where((node) => ids.contains(node.id))
              .where((node) => node.payload is StickyNotePayload)
              .take(20)
              .map((node) {
                final payload = node.payload as StickyNotePayload;
                return {
                  'id': _clip(node.id, 128),
                  'name': _clip(node.name, 160),
                  'text': _clip(payload.text.trim(), 1000),
                };
              })
              .toList(growable: false);
          return AgentCliToolResult.success({'notes': notes});
        case 'generate_diagram':
          _validateKeys(arguments, const {'title', 'x', 'y', 'description'});
          final title = _boundedString(
            arguments['title'] ?? 'Flow',
            'title',
            100,
          );
          final action = AICanvasAction.generateDiagram(
            title: title,
            origin: Offset(
              _coordinate(arguments['x'], 'x', defaultValue: 200),
              _coordinate(arguments['y'], 'y', defaultValue: 200),
            ),
            description: _toolDescription(arguments),
          );
          return _proposeAction(
            sessionId: sessionId,
            projectId: projectId,
            documentId: documentId,
            sessionContext: sessionContext,
            context: context,
            action: action,
          );
        case 'connect_canvas_nodes':
          _validateKeys(arguments, const {'connections', 'description'});
          final raw = arguments['connections'];
          if (raw is! List || raw.isEmpty || raw.length > 40) {
            throw const FormatException(
              'connections must contain between 1 and 40 canvas links.',
            );
          }
          final connections = raw
              .map((value) {
                if (value is! Map) {
                  throw const FormatException(
                    'Each canvas connection must be an object.',
                  );
                }
                final item = Map<String, dynamic>.from(value);
                _validateKeys(item, const {
                  'sourceNodeId',
                  'targetNodeId',
                  'label',
                });
                final source = _nodeId(item['sourceNodeId']);
                final target = _nodeId(item['targetNodeId']);
                final label = item['label'];
                if (label != null && label is! String) {
                  throw const FormatException('Connection label must be text.');
                }
                if (!allowedNodeIds.contains(source) ||
                    !allowedNodeIds.contains(target)) {
                  throw const FormatException(
                    'A connection endpoint is outside the selected canvas context.',
                  );
                }
                return AICanvasConnectionSpec(
                  sourceNodeId: source,
                  targetNodeId: target,
                  label: label as String?,
                );
              })
              .toList(growable: false);
          return _proposeAction(
            sessionId: sessionId,
            projectId: projectId,
            documentId: documentId,
            sessionContext: sessionContext,
            context: context,
            action: AICanvasAction.connectCanvasNodes(
              connections: connections,
              description: _toolDescription(arguments),
            ),
          );
        case 'create_canvas_objects':
          _validateKeys(arguments, const {'objects', 'description'});
          final raw = arguments['objects'];
          if (raw is! List || raw.isEmpty || raw.length > 20) {
            throw const FormatException(
              'objects must contain between 1 and 20 canvas objects.',
            );
          }
          final objects = raw
              .map((value) {
                if (value is! Map) {
                  throw const FormatException(
                    'Each canvas object must be an object.',
                  );
                }
                final item = Map<String, dynamic>.from(value);
                _validateKeys(item, const {
                  'type',
                  'text',
                  'x',
                  'y',
                  'width',
                  'height',
                });
                return AICanvasObjectSpec(
                  type: _boundedString(item['type'], 'type', 32),
                  text: _boundedString(item['text'], 'text', 2000),
                  position: Offset(
                    _coordinate(item['x'], 'x'),
                    _coordinate(item['y'], 'y'),
                  ),
                  width: _coordinate(item['width'] ?? 240, 'width'),
                  height: _coordinate(item['height'] ?? 160, 'height'),
                );
              })
              .toList(growable: false);
          return _proposeAction(
            sessionId: sessionId,
            projectId: projectId,
            documentId: documentId,
            sessionContext: sessionContext,
            context: context,
            action: AICanvasAction.createCanvasObjects(
              objects: objects,
              description: _toolDescription(arguments),
            ),
          );
        case 'move_canvas_objects':
          _validateKeys(arguments, const {'moves', 'description'});
          final raw = arguments['moves'];
          if (raw is! List || raw.isEmpty || raw.length > 100) {
            throw const FormatException(
              'moves must contain between 1 and 100 canvas objects.',
            );
          }
          final moves = raw
              .map((value) {
                if (value is! Map) {
                  throw const FormatException(
                    'Each canvas move must be an object.',
                  );
                }
                final item = Map<String, dynamic>.from(value);
                _validateKeys(item, const {'nodeId', 'x', 'y'});
                final nodeId = _nodeId(item['nodeId']);
                if (!allowedNodeIds.contains(nodeId)) {
                  throw const FormatException(
                    'A requested node is outside the selected canvas context.',
                  );
                }
                return AICanvasNodeMove(
                  nodeId: nodeId,
                  position: Offset(
                    _coordinate(item['x'], 'x'),
                    _coordinate(item['y'], 'y'),
                  ),
                );
              })
              .toList(growable: false);
          return _proposeAction(
            sessionId: sessionId,
            projectId: projectId,
            documentId: documentId,
            sessionContext: sessionContext,
            context: context,
            action: AICanvasAction.moveCanvasObjects(
              moves: moves,
              description: _toolDescription(arguments),
            ),
          );
        case 'update_canvas_text':
          _validateKeys(arguments, const {'edits', 'description'});
          final raw = arguments['edits'];
          if (raw is! List || raw.isEmpty || raw.length > 100) {
            throw const FormatException(
              'edits must contain between 1 and 100 canvas objects.',
            );
          }
          final edits = raw
              .map((value) {
                if (value is! Map) {
                  throw const FormatException(
                    'Each canvas text edit must be an object.',
                  );
                }
                final item = Map<String, dynamic>.from(value);
                _validateKeys(item, const {'nodeId', 'text'});
                final nodeId = _nodeId(item['nodeId']);
                if (!allowedNodeIds.contains(nodeId)) {
                  throw const FormatException(
                    'A requested node is outside the selected canvas context.',
                  );
                }
                return AICanvasTextEdit(
                  nodeId: nodeId,
                  text: _boundedString(item['text'], 'text', 2000),
                );
              })
              .toList(growable: false);
          return _proposeAction(
            sessionId: sessionId,
            projectId: projectId,
            documentId: documentId,
            sessionContext: sessionContext,
            context: context,
            action: AICanvasAction.updateCanvasText(
              edits: edits,
              description: _toolDescription(arguments),
            ),
          );
        case 'transform_canvas_objects':
          _validateKeys(arguments, const {'transforms', 'description'});
          final raw = arguments['transforms'];
          if (raw is! List || raw.isEmpty || raw.length > 100) {
            throw const FormatException(
              'transforms must contain between 1 and 100 canvas objects.',
            );
          }
          final transforms = raw
              .map((value) {
                if (value is! Map) {
                  throw const FormatException(
                    'Each canvas transform must be an object.',
                  );
                }
                final item = Map<String, dynamic>.from(value);
                _validateKeys(item, const {
                  'nodeId',
                  'width',
                  'height',
                  'rotationDegrees',
                });
                final nodeId = _nodeId(item['nodeId']);
                if (!allowedNodeIds.contains(nodeId)) {
                  throw const FormatException(
                    'A requested node is outside the active canvas.',
                  );
                }
                final degrees = item['rotationDegrees'];
                if (degrees != null && degrees is! num) {
                  throw const FormatException(
                    'rotationDegrees must be a number.',
                  );
                }
                return AICanvasNodeTransform(
                  nodeId: nodeId,
                  width: item['width'] == null
                      ? null
                      : _boundedDouble(
                          item['width'],
                          'width',
                          minimum: 40,
                          maximum: 5000,
                        ),
                  height: item['height'] == null
                      ? null
                      : _boundedDouble(
                          item['height'],
                          'height',
                          minimum: 40,
                          maximum: 5000,
                        ),
                  rotation: degrees == null
                      ? null
                      : (degrees as num).toDouble() * 0.017453292519943295,
                );
              })
              .toList(growable: false);
          return _proposeAction(
            sessionId: sessionId,
            projectId: projectId,
            documentId: documentId,
            sessionContext: sessionContext,
            context: context,
            action: AICanvasAction.transformCanvasObjects(
              transforms: transforms,
              description: _toolDescription(arguments),
            ),
          );
        case 'update_canvas_objects':
          _validateKeys(arguments, const {'edits', 'description'});
          final raw = arguments['edits'];
          if (raw is! List || raw.isEmpty || raw.length > 100) {
            throw const FormatException(
              'edits must contain between 1 and 100 canvas objects.',
            );
          }
          final edits = raw
              .map((value) {
                if (value is! Map) {
                  throw const FormatException(
                    'Each canvas property edit must be an object.',
                  );
                }
                final item = Map<String, dynamic>.from(value);
                _validateKeys(item, const {
                  'nodeId',
                  'name',
                  'visible',
                  'opacity',
                  'layerColor',
                  'fillColor',
                  'strokeColor',
                  'textColor',
                  'strokeWidth',
                });
                final nodeId = _nodeId(item['nodeId']);
                if (!allowedNodeIds.contains(nodeId)) {
                  throw const FormatException(
                    'A requested node is outside the active canvas.',
                  );
                }
                return AICanvasNodePropertiesEdit(
                  nodeId: nodeId,
                  name: item['name'] == null
                      ? null
                      : _boundedString(item['name'], 'name', 160),
                  visible: _optionalBool(item['visible'], 'visible'),
                  opacity: item['opacity'] == null
                      ? null
                      : _boundedUnitInterval(item['opacity'], 'opacity'),
                  layerColor: _optionalColor(item['layerColor'], 'layerColor'),
                  fillColor: _optionalColor(item['fillColor'], 'fillColor'),
                  strokeColor: _optionalColor(
                    item['strokeColor'],
                    'strokeColor',
                  ),
                  textColor: _optionalColor(item['textColor'], 'textColor'),
                  strokeWidth: item['strokeWidth'] == null
                      ? null
                      : _boundedDouble(
                          item['strokeWidth'],
                          'strokeWidth',
                          minimum: 0,
                          maximum: 64,
                        ),
                );
              })
              .toList(growable: false);
          return _proposeAction(
            sessionId: sessionId,
            projectId: projectId,
            documentId: documentId,
            sessionContext: sessionContext,
            context: context,
            action: AICanvasAction.updateCanvasObjects(
              edits: edits,
              description: _toolDescription(arguments),
            ),
          );
        case 'group_nodes':
          _validateKeys(arguments, const {'nodeIds', 'description'});
          final ids = _requestedNodeIds(
            arguments,
            allowedNodeIds,
            defaults: context.snapshot.selectedNodeIds,
            requireNonEmpty: true,
          );
          return _proposeAction(
            sessionId: sessionId,
            projectId: projectId,
            documentId: documentId,
            sessionContext: sessionContext,
            context: context,
            action: AICanvasAction.groupSelectedNodes(
              selectionIds: ids,
              description: _toolDescription(arguments),
            ),
          );
        case 'delete_canvas_objects':
        case 'duplicate_canvas_objects':
        case 'ungroup_canvas_objects':
          _validateKeys(arguments, const {'nodeIds', 'description'});
          final ids = _requestedNodeIds(
            arguments,
            allowedNodeIds,
            defaults: context.snapshot.selectedNodeIds,
            requireNonEmpty: true,
          );
          final description = _toolDescription(arguments);
          final action = switch (toolName) {
            'delete_canvas_objects' => AICanvasAction.deleteNodes(
              nodeIds: ids,
              description: description,
            ),
            'duplicate_canvas_objects' => AICanvasAction.duplicateNodes(
              nodeIds: ids,
              description: description,
            ),
            _ => AICanvasAction.ungroupNodes(
              nodeIds: ids,
              description: description,
            ),
          };
          return _proposeAction(
            sessionId: sessionId,
            projectId: projectId,
            documentId: documentId,
            sessionContext: sessionContext,
            context: context,
            action: action,
          );
        case 'reorder_canvas_layers':
          _validateKeys(arguments, const {
            'nodeIds',
            'operation',
            'description',
          });
          final operation = arguments['operation'];
          if (operation is! String) {
            throw const FormatException('operation must be text.');
          }
          final ids = _requestedNodeIds(
            arguments,
            allowedNodeIds,
            defaults: const [],
            requireNonEmpty: true,
          );
          return _proposeAction(
            sessionId: sessionId,
            projectId: projectId,
            documentId: documentId,
            sessionContext: sessionContext,
            context: context,
            action: AICanvasAction.reorderCanvasLayers(
              nodeIds: ids,
              operation: operation,
              description: _toolDescription(arguments),
            ),
          );
        case 'update_canvas_connectors':
          _validateKeys(arguments, const {'edits', 'description'});
          final raw = arguments['edits'];
          if (raw is! List || raw.isEmpty || raw.length > 100) {
            throw const FormatException(
              'edits must contain between 1 and 100 connectors.',
            );
          }
          final edits = raw
              .map((value) {
                if (value is! Map) {
                  throw const FormatException(
                    'Each connector edit must be an object.',
                  );
                }
                final item = Map<String, dynamic>.from(value);
                _validateKeys(item, const {
                  'edgeId',
                  'sourceNodeId',
                  'targetNodeId',
                  'label',
                  'strokeColor',
                  'strokeWidth',
                  'routing',
                  'strokeStyle',
                  'startMarker',
                  'endMarker',
                  'isAnimated',
                });
                final edit = AICanvasConnectorEdit(
                  edgeId: _nodeId(item['edgeId']),
                  sourceNodeId: item['sourceNodeId'] == null
                      ? null
                      : _nodeId(item['sourceNodeId']),
                  targetNodeId: item['targetNodeId'] == null
                      ? null
                      : _nodeId(item['targetNodeId']),
                  label: item['label'] == null
                      ? null
                      : _boundedString(item['label'], 'label', 120),
                  strokeColor: _optionalColor(
                    item['strokeColor'],
                    'strokeColor',
                  ),
                  strokeWidth: item['strokeWidth'] == null
                      ? null
                      : _boundedDouble(
                          item['strokeWidth'],
                          'strokeWidth',
                          minimum: 0.5,
                          maximum: 24,
                        ),
                  routing: _optionalString(item['routing'], 'routing'),
                  strokeStyle: _optionalString(
                    item['strokeStyle'],
                    'strokeStyle',
                  ),
                  startMarker: _optionalString(
                    item['startMarker'],
                    'startMarker',
                  ),
                  endMarker: _optionalString(item['endMarker'], 'endMarker'),
                  isAnimated: _optionalBool(item['isAnimated'], 'isAnimated'),
                );
                if (item['sourceNodeId'] != null &&
                        !allowedNodeIds.contains(edit.sourceNodeId) ||
                    item['targetNodeId'] != null &&
                        !allowedNodeIds.contains(edit.targetNodeId)) {
                  throw const FormatException(
                    'Connector endpoints must be inside the active canvas.',
                  );
                }
                return edit;
              })
              .toList(growable: false);
          return _proposeAction(
            sessionId: sessionId,
            projectId: projectId,
            documentId: documentId,
            sessionContext: sessionContext,
            context: context,
            action: AICanvasAction.updateCanvasConnectors(
              edits: edits,
              description: _toolDescription(arguments),
            ),
          );
        case 'delete_canvas_connectors':
          _validateKeys(arguments, const {'edgeIds', 'description'});
          final raw = arguments['edgeIds'];
          if (raw is! List || raw.isEmpty || raw.length > 100) {
            throw const FormatException(
              'edgeIds must contain between 1 and 100 connector IDs.',
            );
          }
          final edgeIds = raw.map((id) => _nodeId(id)).toList(growable: false);
          if (edgeIds.toSet().length != edgeIds.length) {
            throw const FormatException('edgeIds must be unique.');
          }
          return _proposeAction(
            sessionId: sessionId,
            projectId: projectId,
            documentId: documentId,
            sessionContext: sessionContext,
            context: context,
            action: AICanvasAction.deleteCanvasConnectors(
              edgeIds: edgeIds,
              description: _toolDescription(arguments),
            ),
          );
        case 'tidy_nodes':
          _validateKeys(arguments, const {
            'nodeIds',
            'strategy',
            'gap',
            'description',
          });
          final ids = _requestedNodeIds(
            arguments,
            allowedNodeIds,
            defaults: context.snapshot.selectedNodeIds,
            requireNonEmpty: true,
          );
          final strategy = arguments['strategy'] ?? 'smart_grid';
          if (strategy is! String) {
            throw const FormatException('strategy must be text.');
          }
          return _proposeAction(
            sessionId: sessionId,
            projectId: projectId,
            documentId: documentId,
            sessionContext: sessionContext,
            context: context,
            action: AICanvasAction.tidySelectedNodes(
              selectionIds: ids,
              strategy: strategy,
              gap: _coordinate(arguments['gap'] ?? 40, 'gap'),
              description: _toolDescription(arguments),
            ),
          );
        case 'suggest_title':
          _validateKeys(arguments, const {'nodeIds', 'description'});
          final ids = _requestedNodeIds(
            arguments,
            allowedNodeIds,
            defaults: context.snapshot.selectedNodeIds.isEmpty
                ? allowedNodeIds.take(100)
                : context.snapshot.selectedNodeIds,
          );
          return _proposeAction(
            sessionId: sessionId,
            projectId: projectId,
            documentId: documentId,
            sessionContext: sessionContext,
            context: context,
            action: AICanvasAction.suggestTitle(
              selectionIds: ids,
              description: _toolDescription(arguments),
            ),
          );
        default:
          return AgentCliToolResult.failure('Unknown Varian canvas tool.');
      }
    } on AICanvasActionValidationException catch (error) {
      return AgentCliToolResult.failure(error.message);
    } on FormatException catch (error) {
      return AgentCliToolResult.failure(error.message);
    }
  }

  Future<AgentCliToolResult> _proposeAction({
    required String sessionId,
    required String projectId,
    required String documentId,
    required AgentCliReadyContext sessionContext,
    required AgentCliToolContext context,
    required AICanvasAction action,
  }) async {
    if (!context.canEditCanvas) {
      return AgentCliToolResult.failure(
        'Current canvas permissions do not allow edits.',
        status: 'permission_denied',
      );
    }
    final scopeError = _validateActionScope(
      action,
      _allowedNodeIds(context),
      _allowedEdgeIds(context),
    );
    if (scopeError != null) return AgentCliToolResult.failure(scopeError);
    final nodeError = action.validateAgainstNodes(context.nodes);
    if (nodeError != null) return AgentCliToolResult.failure(nodeError);

    final proposal = await previewAction(
      projectId: projectId,
      documentId: documentId,
      action: action,
    );
    if (proposal == null || proposal.transactionId.trim().isEmpty) {
      return AgentCliToolResult.failure(
        'The canvas action could not be previewed.',
        status: 'rejected',
      );
    }
    if (proposal.action.type != action.type ||
        proposal.action.toJson().toString() != action.toJson().toString()) {
      await _reject(projectId, proposal.transactionId);
      return AgentCliToolResult.failure(
        'The typed canvas proposal changed before review.',
        status: 'stale_transaction',
      );
    }

    final approvalId = approvalIdFactory().trim();
    if (approvalId.isEmpty || !_usedApprovalIds.add(approvalId)) {
      await _reject(projectId, proposal.transactionId);
      return AgentCliToolResult.failure(
        'A unique terminal approval could not be created.',
        status: 'duplicate_approval_id',
      );
    }
    final payload = <String, Object?>{
      'approvalId': approvalId,
      'action': action.type.wireName,
      'targetIds': proposal.targetIds.isEmpty
          ? _actionTargetIds(action)
          : proposal.targetIds,
      'summary': _clip(proposal.summary, 500),
      'typedAction': action.toJson(),
      if (proposal.previewText != null)
        'preview': _clip(proposal.previewText, 1200),
      'plannedNodes': proposal.plannedNodes,
      'plannedEdges': proposal.plannedEdges,
    };
    final approved = await _requestApproval(
      sessionId: sessionId,
      approvalId: approvalId,
      type: AgentCliMessageType.toolProposal,
      payload: payload,
    );
    if (!approved) {
      await _reject(projectId, proposal.transactionId);
      return AgentCliToolResult.failure(
        'The canvas proposal was denied or expired.',
        status: 'rejected',
      );
    }

    final current = await _resolveMatchingContext(
      sessionId: sessionId,
      projectId: projectId,
      documentId: documentId,
      sessionContext: sessionContext,
    );
    if (current == null || !current.canEditCanvas) {
      await _reject(projectId, proposal.transactionId);
      return AgentCliToolResult.failure(
        current == null
            ? 'The active account, project, or document changed.'
            : 'Current canvas permissions do not allow edits.',
        status: current == null ? 'stale_context' : 'permission_denied',
      );
    }
    final currentScopeError = _validateActionScope(
      action,
      _allowedNodeIds(current),
      _allowedEdgeIds(current),
    );
    final currentNodeError = action.validateAgainstNodes(current.nodes);
    if (currentScopeError != null || currentNodeError != null) {
      await _reject(projectId, proposal.transactionId);
      return AgentCliToolResult.failure(
        currentScopeError ?? currentNodeError!,
        status: 'stale_transaction',
      );
    }

    final result = await applyAction(
      projectId: projectId,
      documentId: documentId,
      transactionId: proposal.transactionId,
    );
    if (result == null ||
        result['ok'] != true ||
        result['status'] != 'applied') {
      return AgentCliToolResult.failure(
        _safeActionFailure(result) ??
            'The approved canvas transaction could not be applied.',
        status: 'rejected',
      );
    }
    final newIds = result['createdNodeIds'];
    if (newIds is List) _createdNodeIds.addAll(newIds.whereType<String>());
    return AgentCliToolResult.success(result);
  }

  Future<AgentCliToolResult> _dispatchMedia({
    required String sessionId,
    required String projectId,
    required String documentId,
    required String toolName,
    required Map<String, dynamic> arguments,
    required AgentCliReadyContext sessionContext,
    required AgentCliToolContext context,
  }) async {
    try {
      if (!context.canEditCanvas) {
        return AgentCliToolResult.failure(
          'Current canvas permissions do not allow media jobs.',
          status: 'permission_denied',
        );
      }
      final sourceNodeId = _validateMediaArguments(
        toolName: toolName,
        arguments: arguments,
        allowedNodeIds: _allowedNodeIds(context),
      );
      if (toolName == 'generate_3d' &&
          sourceNodeId != null &&
          !context.nodes.any(
            (node) =>
                node.id == sourceNodeId &&
                (node.payload is ImagePayload ||
                    node.payload is LinkPayload &&
                        (node.payload as LinkPayload).mediaType == 'image'),
          )) {
        return AgentCliToolResult.failure(
          'A 3D source must be an image in the current canvas context.',
          status: 'invalid_source',
        );
      }
      final prompt = _boundedString(arguments['prompt'], 'prompt', 4000);
      final confirmation = await resolveMediaConfirmation(
        context: context,
        toolName: toolName,
        arguments: Map.unmodifiable(arguments),
      );
      if (confirmation == null ||
          confirmation.provider.trim().isEmpty ||
          confirmation.model.trim().isEmpty ||
          confirmation.billingNotice.trim().isEmpty) {
        return AgentCliToolResult.failure(
          'The configured media provider is unavailable.',
          status: 'provider_unavailable',
        );
      }
      final replaceOutput =
          confirmation.outputSemantics.trim().toLowerCase() == 'replace';
      if (replaceOutput &&
          (confirmation.replacementNodeId == null ||
              !_allowedNodeIds(
                context,
              ).contains(confirmation.replacementNodeId))) {
        return AgentCliToolResult.failure(
          'Replace output needs a compatible target in the current canvas context.',
          status: 'invalid_output_target',
        );
      }
      final approvalId = approvalIdFactory().trim();
      if (approvalId.isEmpty || !_usedApprovalIds.add(approvalId)) {
        return AgentCliToolResult.failure(
          'A unique terminal confirmation could not be created.',
          status: 'duplicate_approval_id',
        );
      }
      final payload = confirmation.toPayload(
        toolName: toolName,
        approvalId: approvalId,
      );
      payload['sourceNodeId'] = sourceNodeId;
      final approved = await _requestApproval(
        sessionId: sessionId,
        approvalId: approvalId,
        type: AgentCliMessageType.mediaConfirmation,
        payload: payload,
      );
      if (!approved) {
        return AgentCliToolResult.failure(
          'The media request was denied or expired.',
          status: 'rejected',
        );
      }
      final current = await _resolveMatchingContext(
        sessionId: sessionId,
        projectId: projectId,
        documentId: documentId,
        sessionContext: sessionContext,
        resolver: resolveApprovedMediaContext,
      );
      if (current == null || !current.canEditCanvas) {
        return AgentCliToolResult.failure(
          current == null
              ? 'The active account, project, or document changed.'
              : 'Current canvas permissions do not allow media jobs.',
          status: current == null ? 'stale_context' : 'permission_denied',
        );
      }
      if (sourceNodeId != null &&
          !_allowedNodeIds(current).contains(sourceNodeId)) {
        return AgentCliToolResult.failure(
          'The media source is outside the current canvas context.',
          status: 'stale_context',
        );
      }
      if (replaceOutput &&
          (confirmation.replacementNodeId == null ||
              !_allowedNodeIds(
                current,
              ).contains(confirmation.replacementNodeId))) {
        return AgentCliToolResult.failure(
          'The approved Replace target is outside the current canvas context.',
          status: 'stale_context',
        );
      }
      final request = AgentCliMediaJobRequest(
        sessionId: sessionId,
        projectId: projectId,
        documentId: documentId,
        toolName: toolName,
        prompt: prompt,
        provider: confirmation.provider,
        model: confirmation.model,
        outputSemantics: confirmation.outputSemantics,
        sourceSummary: confirmation.sourceSummary,
        replacementNodeId: confirmation.replacementNodeId,
        providerSettingsBinding: confirmation.providerSettingsBinding,
        arguments: arguments,
      );
      return AgentCliToolResult.success(await submitMediaJob(request));
    } on FormatException catch (error) {
      return AgentCliToolResult.failure(error.message);
    }
  }

  Future<AgentCliToolResult> _dispatchHistoryAction({
    required String sessionId,
    required String projectId,
    required String documentId,
    required String toolName,
    required AgentCliReadyContext sessionContext,
    required AgentCliToolContext context,
  }) async {
    final resolveHistory = resolveCanvasHistory;
    final applyHistory = applyCanvasHistoryAction;
    final redo = toolName == 'redo_canvas';
    final actionName = redo ? 'redoCanvas' : 'undoCanvas';
    if (!context.canEditCanvas) {
      return AgentCliToolResult.failure(
        'Current canvas permissions do not allow edits.',
        status: 'permission_denied',
      );
    }
    if (resolveHistory == null || applyHistory == null) {
      return AgentCliToolResult.failure(
        'Canvas history operations are unavailable.',
        status: 'unsupported',
      );
    }
    final history = await resolveHistory(
      projectId: projectId,
      documentId: documentId,
    );
    if (history == null || (redo ? !history.canRedo : !history.canUndo)) {
      return AgentCliToolResult.failure(
        redo
            ? 'There is no canvas change to redo.'
            : 'There is no canvas change to undo.',
        status: 'history_unavailable',
      );
    }

    final approvalId = approvalIdFactory().trim();
    if (approvalId.isEmpty || !_usedApprovalIds.add(approvalId)) {
      return AgentCliToolResult.failure(
        'A unique terminal approval could not be created.',
        status: 'duplicate_approval_id',
      );
    }
    final summary = redo
        ? 'Redo the most recently undone canvas change'
        : history.undoSummary;
    final targetIds = redo ? const <String>[] : history.undoTargetIds;
    final approved = await _requestApproval(
      sessionId: sessionId,
      approvalId: approvalId,
      type: AgentCliMessageType.toolProposal,
      payload: <String, Object?>{
        'approvalId': approvalId,
        'action': actionName,
        'targetIds': targetIds,
        'summary': _clip(summary, 500),
        'typedAction': <String, Object?>{
          'actionType': actionName,
          'payload': {
            if (!redo && history.undoTransactionId != null)
              'transactionId': history.undoTransactionId,
          },
        },
        'historyDepth': history.undoDepth,
        'redoDepth': history.redoDepth,
      },
    );
    if (!approved) {
      return AgentCliToolResult.failure(
        'The canvas history change was denied or expired.',
        status: 'rejected',
      );
    }

    final current = await _resolveMatchingContext(
      sessionId: sessionId,
      projectId: projectId,
      documentId: documentId,
      sessionContext: sessionContext,
    );
    if (current == null || !current.canEditCanvas) {
      return AgentCliToolResult.failure(
        current == null
            ? 'The active account, project, or document changed.'
            : 'Current canvas permissions do not allow edits.',
        status: current == null ? 'stale_context' : 'permission_denied',
      );
    }
    final freshHistory = await resolveHistory(
      projectId: projectId,
      documentId: documentId,
    );
    if (freshHistory == null ||
        freshHistory.undoDepth != history.undoDepth ||
        freshHistory.redoDepth != history.redoDepth ||
        freshHistory.undoTransactionId != history.undoTransactionId ||
        !identical(freshHistory.undoBoundary, history.undoBoundary) ||
        !identical(freshHistory.redoBoundary, history.redoBoundary) ||
        (redo ? !freshHistory.canRedo : !freshHistory.canUndo)) {
      return AgentCliToolResult.failure(
        'Canvas history changed while awaiting approval.',
        status: 'stale_history',
      );
    }
    final applied = await applyHistory(
      projectId: projectId,
      documentId: documentId,
      redo: redo,
      transactionId: redo ? null : history.undoTransactionId,
    );
    if (!applied) {
      return AgentCliToolResult.failure(
        'The approved canvas history change could not be applied.',
        status: 'rejected',
      );
    }
    return AgentCliToolResult.success({
      'status': 'applied',
      'action': actionName,
      'message': redo ? 'Canvas change redone.' : 'Canvas change undone.',
    });
  }

  Future<bool> _requestApproval({
    required String sessionId,
    required String approvalId,
    required AgentCliMessageType type,
    required Map<String, Object?> payload,
  }) async {
    final request = requestApproval;
    if (request == null) return false;
    try {
      return await request(
        sessionId: sessionId,
        approvalId: approvalId,
        type: type,
        payload: Map.unmodifiable(payload),
        timeout: approvalTimeout,
      );
    } on TimeoutException {
      return false;
    } catch (_) {
      return false;
    }
  }

  Future<void> _reject(String projectId, String transactionId) async {
    try {
      await rejectAction(projectId: projectId, transactionId: transactionId);
    } catch (_) {
      // Reject remains best-effort after disconnect; the transaction executor
      // revalidates state and will refuse an expired preview on any later use.
    }
  }

  Set<String> _allowedNodeIds(AgentCliToolContext context) => {
    for (final node in context.nodes) node.id,
    ..._createdNodeIds,
  };

  Set<String> _allowedEdgeIds(AgentCliToolContext context) => {
    for (final edge in context.edges) edge.id,
  };

  static String? _validateActionScope(
    AICanvasAction action,
    Set<String> allowedNodeIds,
    Set<String> allowedEdgeIds,
  ) {
    final targets = _actionTargetIds(action);
    if (targets.any((id) => !allowedNodeIds.contains(id))) {
      return 'The requested nodes are outside the selected canvas context.';
    }
    final edgeTargets = <String>{
      ...action.connectorIds,
      ...action.connectorEdits.map((edit) => edit.edgeId),
    };
    if (edgeTargets.any((id) => !allowedEdgeIds.contains(id))) {
      return 'The requested connectors are outside the active canvas.';
    }
    return null;
  }

  static List<String> _actionTargetIds(AICanvasAction action) => <String>{
    ...action.selectionIds,
    ...action.connectionSpecs.expand(
      (item) => [item.sourceNodeId, item.targetNodeId],
    ),
    ...action.nodeMoves.map((item) => item.nodeId),
    ...action.textEdits.map((item) => item.nodeId),
    ...action.nodeTransforms.map((item) => item.nodeId),
    ...action.nodePropertiesEdits.map((item) => item.nodeId),
    ...action.connectorEdits.expand(
      (item) => [
        if (item.sourceNodeId != null) item.sourceNodeId!,
        if (item.targetNodeId != null) item.targetNodeId!,
      ],
    ),
  }.toList(growable: false);

  static String? _safeActionFailure(Map<String, Object?>? result) {
    final message = result?['error'] ?? result?['message'];
    if (message is! String || message.trim().isEmpty) {
      return 'The approved canvas transaction could not be applied.';
    }
    return _clip(message, 500);
  }

  static List<String> _requestedNodeIds(
    Map<String, dynamic> arguments,
    Set<String> allowedNodeIds, {
    required Iterable<String> defaults,
    bool requireNonEmpty = false,
  }) {
    final raw = arguments['nodeIds'];
    final ids = raw == null
        ? defaults.toList(growable: false)
        : raw is List && raw.length <= 100
        ? raw.every((id) => id is String)
              ? raw.cast<String>().map((id) => id.trim()).toList()
              : throw const FormatException(
                  'nodeIds must contain only strings.',
                )
        : throw const FormatException(
            'nodeIds must be an array with at most 100 items.',
          );
    if (ids.length > 100 || ids.any((id) => id.isEmpty || id.length > 128)) {
      throw const FormatException('Canvas node IDs are invalid.');
    }
    if (ids.any((id) => !allowedNodeIds.contains(id))) {
      throw const FormatException(
        'The requested nodes are outside the selected canvas context.',
      );
    }
    final unique = ids.toSet().toList(growable: false);
    if (requireNonEmpty && unique.isEmpty) {
      throw const FormatException(
        'Select nodes or provide nodeIds from the current canvas context.',
      );
    }
    return unique;
  }

  static String? _validateMediaArguments({
    required String toolName,
    required Map<String, dynamic> arguments,
    required Set<String> allowedNodeIds,
  }) {
    final requiredAndAllowed = switch (toolName) {
      'generate_image' => const {'prompt', 'outputMode', 'replaceNodeId'},
      'edit_image' => const {'prompt', 'sourceNodeId', 'outputMode'},
      'generate_video_from_image' => const {'prompt', 'sourceNodeId'},
      'generate_3d' => const {
        'prompt',
        'sourceNodeId',
        'outputMode',
        'replaceNodeId',
      },
      _ => const <String>{},
    };
    _validateKeys(arguments, requiredAndAllowed);
    final prompt = _boundedString(arguments['prompt'], 'prompt', 4000).trim();
    if (prompt.isEmpty) {
      throw const FormatException('prompt must contain text.');
    }
    final sourceNodeId = arguments['sourceNodeId'];
    if (toolName == 'edit_image' || toolName == 'generate_video_from_image') {
      if (sourceNodeId is! String ||
          sourceNodeId.trim().isEmpty ||
          sourceNodeId.length > 128 ||
          !allowedNodeIds.contains(sourceNodeId)) {
        throw const FormatException(
          'The media source is outside the selected canvas context.',
        );
      }
    } else if (sourceNodeId != null &&
        (sourceNodeId is! String ||
            sourceNodeId.trim().isEmpty ||
            sourceNodeId.length > 128 ||
            !allowedNodeIds.contains(sourceNodeId))) {
      throw const FormatException(
        'The media source is outside the selected canvas context.',
      );
    }
    final outputMode = arguments['outputMode'];
    if (outputMode != null &&
        outputMode != 'insert' &&
        outputMode != 'replace') {
      throw const FormatException('outputMode must be insert or replace.');
    }
    final replaceNodeId = arguments['replaceNodeId'];
    if (replaceNodeId != null &&
        (replaceNodeId is! String ||
            replaceNodeId.trim().isEmpty ||
            replaceNodeId.length > 128 ||
            !allowedNodeIds.contains(replaceNodeId))) {
      throw const FormatException(
        'The replacement target is outside the selected canvas context.',
      );
    }
    return sourceNodeId is String ? sourceNodeId : null;
  }

  static String _nodeId(Object? value) {
    if (value is! String || value.trim().isEmpty || value.length > 128) {
      throw const FormatException('A valid canvas node ID is required.');
    }
    return value;
  }

  static double _coordinate(
    Object? value,
    String field, {
    double? defaultValue,
  }) {
    if (value == null && defaultValue != null) return defaultValue;
    if (value is! num) throw FormatException('$field must be a number.');
    final number = value.toDouble();
    if (!number.isFinite ||
        number.abs() > 100000 ||
        number < 0 && field == 'gap' ||
        (field == 'width' || field == 'height') &&
            (number < 40 || number > 2000)) {
      throw FormatException('$field is outside the allowed range.');
    }
    return number;
  }

  static int _boundedInteger(
    Object? value,
    String field, {
    required int minimum,
    required int maximum,
  }) {
    if (value is! num ||
        !value.isFinite ||
        value.toInt() != value ||
        value < minimum ||
        value > maximum) {
      throw FormatException(
        '$field must be an integer from $minimum to $maximum.',
      );
    }
    return value.toInt();
  }

  static double _boundedDouble(
    Object? value,
    String field, {
    required double minimum,
    required double maximum,
  }) {
    if (value is! num ||
        !value.isFinite ||
        value < minimum ||
        value > maximum) {
      throw FormatException('$field must be from $minimum to $maximum.');
    }
    return value.toDouble();
  }

  static double _boundedUnitInterval(Object? value, String field) =>
      _boundedDouble(value, field, minimum: 0, maximum: 1);

  static bool? _optionalBool(Object? value, String field) {
    if (value == null) return null;
    if (value is! bool) throw FormatException('$field must be a boolean.');
    return value;
  }

  static String? _optionalString(Object? value, String field) {
    if (value == null) return null;
    if (value is! String || value.isEmpty || value.length > 32) {
      throw FormatException(
        '$field must be a string of at most 32 characters.',
      );
    }
    return value;
  }

  static String? _optionalSearchString(Object? value, String field) {
    if (value == null) return null;
    if (value is! String || value.length > 160) {
      throw FormatException(
        '$field must be a string of at most 160 characters.',
      );
    }
    final normalized = value.trim();
    return normalized.isEmpty ? null : normalized;
  }

  static int? _optionalColor(Object? value, String field) {
    if (value == null) return null;
    if (value is! String) {
      throw FormatException('$field must be a #RRGGBB or #AARRGGBB string.');
    }
    final raw = value.trim();
    if (!RegExp(r'^#[0-9a-fA-F]{6}([0-9a-fA-F]{2})?$').hasMatch(raw)) {
      throw FormatException('$field must be a #RRGGBB or #AARRGGBB string.');
    }
    final hex = raw.substring(1);
    final normalized = hex.length == 6 ? 'FF$hex' : hex;
    return int.parse(normalized, radix: 16);
  }

  static String _boundedString(Object? value, String field, int maximum) {
    if (value is! String || value.isEmpty || value.length > maximum) {
      throw FormatException('$field must contain 1 to $maximum characters.');
    }
    return value;
  }

  static String? _toolDescription(Map<String, dynamic> arguments) {
    final value = arguments['description'];
    if (value == null) return null;
    if (value is! String || value.length > 500) {
      throw const FormatException(
        'description must be a string of at most 500 characters.',
      );
    }
    return value.trim().isEmpty ? null : value.trim();
  }

  static void _validateKeys(
    Map<String, dynamic> arguments,
    Set<String> allowedKeys,
  ) {
    if (arguments.keys.any((key) => !allowedKeys.contains(key))) {
      throw const FormatException('Tool arguments contain unknown fields.');
    }
  }

  static Map<String, Object?> _boundedNodeSummary(Map<String, dynamic> node) =>
      {
        if (node['id'] is String) 'id': _clip(node['id'], 128),
        if (node['type'] is String) 'type': _clip(node['type'], 40),
        if (node['name'] is String) 'name': _clip(node['name'], 160),
        if (node['x'] is num) 'x': node['x'],
        if (node['y'] is num) 'y': node['y'],
        if (node['width'] is num) 'width': node['width'],
        if (node['height'] is num) 'height': node['height'],
      };

  static Map<String, Object?> _canvasNodeSummary(CanvasNode node) => {
    'id': _clip(node.id, 128),
    'type': node.type.name,
    'name': _clip(node.name, 160),
    'x': node.x,
    'y': node.y,
    'width': node.width,
    'height': node.height,
    'rotation': node.rotation,
    'opacity': node.opacity,
    'visible': node.visible,
    'locked': node.locked,
    'zIndex': node.zIndex,
    'parentId': _clip(node.parentId, 128),
    'pageId': _clip(node.pageId, 128),
  };

  static Map<String, Object?> _canvasEdgeSummary(CanvasEdge edge) => {
    'id': _clip(edge.id, 128),
    'sourceNodeId': _clip(edge.sourceNodeId, 128),
    'targetNodeId': _clip(edge.targetNodeId, 128),
    'label': _clip(edge.label, 120),
    'routing': edge.routing.name,
    'strokeStyle': edge.strokeStyle.name,
    'strokeWidth': edge.strokeWidth,
    'strokeColor':
        '#${edge.strokeColor.toARGB32().toRadixString(16).padLeft(8, '0').toUpperCase()}',
  };

  static Map<String, Object?> _boundedAssetSummary(
    Map<String, dynamic> asset,
  ) => {
    if (asset['id'] is String) 'id': _clip(asset['id'], 128),
    if (asset['kind'] is String) 'kind': _clip(asset['kind'], 40),
    if (asset['name'] is String) 'name': _clip(asset['name'], 160),
    if (asset['mimeType'] is String) 'mimeType': _clip(asset['mimeType'], 100),
    if (asset['sizeBytes'] is num) 'sizeBytes': asset['sizeBytes'],
  };

  static String? _clip(Object? value, int maxLength) {
    if (value == null) return null;
    final text = value.toString();
    return text.length <= maxLength
        ? text
        : '${text.substring(0, maxLength)}…[truncated]';
  }
}
