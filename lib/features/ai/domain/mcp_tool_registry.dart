import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../domain/models/design_tokens.dart';
import '../../../domain/models/node.dart';
import '../../canvas/domain/motion_timeline_engine.dart';
import '../../canvas/state/workspace_studio_provider.dart';
import '../../dev_studio/domain/dev_layout_ir.dart';
import '../../dev_studio/domain/dev_qa_a11y_auditor.dart';
import '../../dev_studio/domain/dev_recursive_codegen.dart';
import '../../dev_studio/domain/dev_studio_models.dart';
import '../../dev_studio/domain/dev_token_exporter.dart';
import '../../project_files/data/project_file_mcp_tools.dart';
import 'ai_canvas_agent_tools.dart';

/// Structured JSON-RPC error raised by [McpToolRegistry] when a tool call
/// violates an access policy or protocol constraint before invoking a handler.
class McpJsonRpcException implements Exception {
  final int code;
  final String message;
  final Object? data;

  const McpJsonRpcException(this.code, this.message, {this.data});

  @override
  String toString() => message;
}

/// Read-only canvas tools in [aiCanvasAgentTools].
///
/// Any tool in [aiCanvasAgentTools] not listed here defaults to a write tool
/// (fail-closed) for external IDE access-policy enforcement.
const Set<String> aiCanvasReadOnlyToolNames = <String>{
  'get_ai_settings',
  'get_context',
  'search_canvas_nodes',
  'search_canvas_connectors',
  'get_selection',
  'read_notes',
};

/// Derived write-tool set for [aiCanvasAgentTools] (fail-closed).
final Set<String> aiCanvasWriteToolNames = Set<String>.unmodifiable({
  for (final tool in aiCanvasAgentTools)
    if (!aiCanvasReadOnlyToolNames.contains(tool.name)) tool.name,
});

/// Typed [AICanvasAgentToolDefinition] wrappers for [projectFileMcpTools].
final List<AICanvasAgentToolDefinition> projectFileMcpToolDefinitions =
    List<AICanvasAgentToolDefinition>.unmodifiable([
      for (final raw in projectFileMcpTools)
        AICanvasAgentToolDefinition(
          name: raw['name']?.toString() ?? '',
          description: raw['description']?.toString() ?? '',
          inputSchema: raw['inputSchema'] is Map
              ? Map<String, dynamic>.from(raw['inputSchema'] as Map)
              : const <String, dynamic>{
                  'type': 'object',
                  'properties': <String, dynamic>{},
                },
        ),
    ]);

/// Immutable live canvas snapshot consumed by read-only Dev Studio MCP tools.
@immutable
class DevStudioMcpContextSnapshot {
  final List<CanvasNode> nodes;
  final Set<String> selectedNodeIds;
  final DesignTokenSet tokenSet;
  final DevStudioDocumentMeta meta;
  final WorkspaceDevFramework defaultFramework;
  final MotionTimelineState? motionTimeline;
  final AppTokens fallbackTheme;
  final Color? canvasBackground;
  final bool rtl;

  const DevStudioMcpContextSnapshot({
    this.nodes = const [],
    this.selectedNodeIds = const {},
    this.tokenSet = const DesignTokenSet(),
    this.meta = DevStudioDocumentMeta.empty,
    this.defaultFramework = WorkspaceDevFramework.react,
    this.motionTimeline,
    this.fallbackTheme = AppTokens.dark,
    this.canvasBackground,
    this.rtl = false,
  });
}

typedef DevStudioMcpContextReader = DevStudioMcpContextSnapshot Function();

/// Modular set of MCP tools owned by a studio or subsystem.
class McpToolModule {
  final String id;
  final WorkspaceStudioMode? studioScope;
  final bool externalIdeVisible;
  final Set<String> writeToolNames;
  final List<AICanvasAgentToolDefinition> tools;
  final AIAgentCanvasToolHandler? handler;
  final Map<String, String> aliases;

  const McpToolModule({
    required this.id,
    this.studioScope,
    this.externalIdeVisible = true,
    this.writeToolNames = const <String>{},
    required this.tools,
    this.handler,
    this.aliases = const <String, String>{},
  });

  bool isWriteTool(String canonicalToolName) =>
      writeToolNames.contains(canonicalToolName);

  String? resolveCanonicalName(String rawName) {
    final aliased = aliases[rawName] ?? rawName;
    for (final tool in tools) {
      if (tool.name == aliased) return tool.name;
    }
    return null;
  }

  McpToolModule copyWith({
    WorkspaceStudioMode? studioScope,
    bool? externalIdeVisible,
    Set<String>? writeToolNames,
    List<AICanvasAgentToolDefinition>? tools,
    AIAgentCanvasToolHandler? handler,
    bool clearHandler = false,
    Map<String, String>? aliases,
  }) => McpToolModule(
    id: id,
    studioScope: studioScope ?? this.studioScope,
    externalIdeVisible: externalIdeVisible ?? this.externalIdeVisible,
    writeToolNames: writeToolNames ?? this.writeToolNames,
    tools: tools ?? this.tools,
    handler: clearHandler ? null : (handler ?? this.handler),
    aliases: aliases ?? this.aliases,
  );
}

/// Studio-aware MCP tool registry with centralized external-IDE access policy.
class McpToolRegistry {
  static const String canvasModuleId = 'canvas';
  static const String projectFilesModuleId = 'projectFiles';
  static const String devStudioModuleId = 'devStudio';

  final Map<String, McpToolModule> _modules = <String, McpToolModule>{};

  McpToolRegistry([Iterable<McpToolModule> initialModules = const []]) {
    for (final module in initialModules) {
      registerModule(module);
    }
  }

  /// Registers or replaces a module by [McpToolModule.id].
  void registerModule(McpToolModule module) {
    _modules[module.id] = module;
  }

  /// Removes a module by [id] if registered.
  void unregisterModule(String id) {
    _modules.remove(id);
  }

  /// Replaces the runtime handler for an already-registered module.
  void updateModuleHandler(String id, AIAgentCanvasToolHandler? handler) {
    final existing = _modules[id];
    if (existing == null) return;
    _modules[id] = handler == null
        ? existing.copyWith(clearHandler: true)
        : existing.copyWith(handler: handler);
  }

  McpToolModule? moduleById(String id) => _modules[id];

  List<String> get registeredModuleIds =>
      List<String>.unmodifiable(_modules.keys);

  List<String> visibleModuleIds({required bool externalIde}) =>
      List<String>.unmodifiable([
        for (final module in _modules.values)
          if (!externalIde || module.externalIdeVisible) module.id,
      ]);

  /// Lists tools visible to the caller under [externalIde] and [allowWrites].
  List<AICanvasAgentToolDefinition> listTools({
    required bool externalIde,
    required bool allowWrites,
  }) {
    final result = <AICanvasAgentToolDefinition>[];
    for (final module in _modules.values) {
      if (externalIde && !module.externalIdeVisible) continue;
      for (final tool in module.tools) {
        if (!allowWrites && module.isWriteTool(tool.name)) continue;
        result.add(tool);
      }
    }
    return List<AICanvasAgentToolDefinition>.unmodifiable(result);
  }

  /// Serializes [listTools] into MCP `tools/list` JSON payloads.
  List<Map<String, dynamic>> listMcpToolsJson({
    required bool externalIde,
    required bool allowWrites,
  }) => [
    for (final tool in listTools(
      externalIde: externalIde,
      allowWrites: allowWrites,
    ))
      tool.toMcpJson(),
  ];

  /// Invokes [name] with [arguments], enforcing external-IDE visibility and
  /// write-access policy centrally before dispatching to any module handler.
  Future<Map<String, dynamic>> invokeTool(
    String name,
    Map<String, dynamic> arguments, {
    required bool externalIde,
    required bool allowWrites,
  }) async {
    McpToolModule? matchedModule;
    String? canonicalName;
    for (final module in _modules.values) {
      final resolved = module.resolveCanonicalName(name);
      if (resolved != null) {
        matchedModule = module;
        canonicalName = resolved;
        break;
      }
    }

    if (matchedModule == null ||
        canonicalName == null ||
        (externalIde && !matchedModule.externalIdeVisible)) {
      return const {'ok': false, 'error': 'Unknown canvas tool.'};
    }

    if (!allowWrites && matchedModule.isWriteTool(canonicalName)) {
      throw McpJsonRpcException(
        -32001,
        externalIde
            ? 'External MCP server is in read-only mode. Enable "Allow canvas edits" '
                  'in Dev Studio -> Audit & MCP to run "$canonicalName".'
            : 'MCP tool "$canonicalName" is blocked in read-only mode.',
        data: <String, Object?>{
          'code': externalIde ? 'external_mcp_read_only' : 'mcp_read_only',
          'tool': canonicalName,
          'module': matchedModule.id,
        },
      );
    }

    final handler = matchedModule.handler;
    if (handler == null) {
      return const {
        'ok': false,
        'error': 'Canvas tools are not available for this request.',
      };
    }

    return handler(canonicalName, arguments);
  }

  /// Built-in Canvas tool module backed by [aiCanvasAgentTools].
  static McpToolModule canvasModule({AIAgentCanvasToolHandler? handler}) =>
      McpToolModule(
        id: canvasModuleId,
        studioScope: WorkspaceStudioMode.canvas,
        externalIdeVisible: true,
        writeToolNames: aiCanvasWriteToolNames,
        tools: aiCanvasAgentTools,
        handler: handler,
      );

  /// Built-in Project Files module (internal desktop AI sessions only in Wave 0).
  static McpToolModule projectFilesModule({
    AIAgentCanvasToolHandler? handler,
  }) => McpToolModule(
    id: projectFilesModuleId,
    studioScope: null,
    externalIdeVisible: false,
    writeToolNames: const <String>{'varian_project_apply'},
    tools: projectFileMcpToolDefinitions,
    handler: handler,
  );

  /// Built-in read-only Dev Studio tool definitions.
  static final List<AICanvasAgentToolDefinition>
  devStudioTools = List<AICanvasAgentToolDefinition>.unmodifiable(<
    AICanvasAgentToolDefinition
  >[
    const AICanvasAgentToolDefinition(
      name: 'varian_canvas_inspect',
      description:
          'Inspect selected or specified canvas node layout IR, bounds, styles, typography, interactions, and design token bindings (alias: inspect_ir).',
      inputSchema: <String, dynamic>{
        'type': 'object',
        'properties': <String, dynamic>{
          'nodeId': {'type': 'string', 'maxLength': 128},
          'includeChildren': {'type': 'boolean'},
          'maxDepth': {'type': 'integer', 'minimum': 0, 'maximum': 10},
        },
        'additionalProperties': false,
      },
    ),
    AICanvasAgentToolDefinition(
      name: 'varian_canvas_export_code',
      description:
          'Generate multi-framework source code and optional SPEC.md for the active selection or specified node (alias: export_code).',
      inputSchema: <String, dynamic>{
        'type': 'object',
        'properties': <String, dynamic>{
          'nodeId': {'type': 'string', 'maxLength': 128},
          'framework': {
            'type': 'string',
            'enum': [for (final f in WorkspaceDevFramework.values) f.name],
          },
          'includeSpec': {'type': 'boolean'},
          'useDesignTokens': {'type': 'boolean'},
          'includeComments': {'type': 'boolean'},
          'useCodeConnect': {'type': 'boolean'},
        },
        'additionalProperties': false,
      },
    ),
    const AICanvasAgentToolDefinition(
      name: 'varian_canvas_audit_selection',
      description:
          'Run WCAG 2.1 contrast, 44px touch-target, naming hygiene, and focus-order readiness audit on the active selection or specified nodes.',
      inputSchema: <String, dynamic>{
        'type': 'object',
        'properties': <String, dynamic>{
          'nodeIds': {
            'type': 'array',
            'items': {'type': 'string', 'maxLength': 128},
            'maxItems': 200,
          },
          'rtl': {'type': 'boolean'},
        },
        'additionalProperties': false,
      },
    ),
    AICanvasAgentToolDefinition(
      name: 'varian_canvas_export_tokens',
      description:
          'Export active document design tokens in CSS, W3C DTCG JSON, Tailwind v4, Flutter Dart, SwiftUI, Jetpack Compose, or SCSS.',
      inputSchema: <String, dynamic>{
        'type': 'object',
        'properties': <String, dynamic>{
          'format': {
            'type': 'string',
            'enum': [for (final f in DevTokenExportFormat.values) f.name],
          },
        },
        'additionalProperties': false,
      },
    ),
  ]);

  /// Built-in Dev Studio read-only module backed by [DevLayoutIrBuilder],
  /// [DevRecursiveCodegen], [DevQaA11yAuditor], and [DevTokenExporter].
  static McpToolModule devStudioModule({
    required DevStudioMcpContextReader readContext,
  }) => McpToolModule(
    id: devStudioModuleId,
    studioScope: WorkspaceStudioMode.dev,
    externalIdeVisible: true,
    writeToolNames: const <String>{},
    tools: devStudioTools,
    aliases: const <String, String>{
      'inspect_ir': 'varian_canvas_inspect',
      'export_code': 'varian_canvas_export_code',
      'audit_selection': 'varian_canvas_audit_selection',
      'export_tokens': 'varian_canvas_export_tokens',
    },
    handler: (toolName, arguments) async =>
        _handleDevStudioTool(toolName, arguments, readContext()),
  );

  static Map<String, dynamic> _handleDevStudioTool(
    String toolName,
    Map<String, dynamic> arguments,
    DevStudioMcpContextSnapshot snapshot,
  ) {
    switch (toolName) {
      case 'varian_canvas_inspect':
        return _handleInspectIr(arguments, snapshot);
      case 'varian_canvas_export_code':
        return _handleExportCode(arguments, snapshot);
      case 'varian_canvas_audit_selection':
        return _handleAuditSelection(arguments, snapshot);
      case 'varian_canvas_export_tokens':
        return _handleExportTokens(arguments, snapshot);
      default:
        return {'ok': false, 'error': 'Unknown Dev Studio tool: $toolName'};
    }
  }

  static ({CanvasNode? node, String? error}) _resolveTargetNode(
    Map<String, dynamic> arguments,
    DevStudioMcpContextSnapshot snapshot,
  ) {
    final requestedId = arguments['nodeId']?.toString().trim();
    if (requestedId != null && requestedId.isNotEmpty) {
      for (final node in snapshot.nodes) {
        if (node.id == requestedId) {
          return (node: node, error: null);
        }
      }
      return (
        node: null,
        error: 'Node "$requestedId" was not found on the active canvas.',
      );
    }
    if (snapshot.selectedNodeIds.isNotEmpty) {
      for (final node in snapshot.nodes) {
        if (snapshot.selectedNodeIds.contains(node.id)) {
          return (node: node, error: null);
        }
      }
    }
    for (final node in snapshot.nodes) {
      if (node.visible && node.parentId == null) {
        return (node: node, error: null);
      }
    }
    return (
      node: snapshot.nodes.isEmpty ? null : snapshot.nodes.first,
      error: null,
    );
  }

  static Map<String, dynamic> _handleInspectIr(
    Map<String, dynamic> arguments,
    DevStudioMcpContextSnapshot snapshot,
  ) {
    final resolved = _resolveTargetNode(arguments, snapshot);
    if (resolved.error != null) {
      return {
        'ok': false,
        'error': 'node_not_found',
        'message': resolved.error,
      };
    }

    final includeChildren = arguments['includeChildren'] is bool
        ? arguments['includeChildren'] as bool
        : true;
    final rawMaxDepth = arguments['maxDepth'];
    final maxDepth = rawMaxDepth is int
        ? rawMaxDepth.clamp(0, DevLayoutIrBuilder.maxDepth)
        : DevLayoutIrBuilder.maxDepth;

    final ir = DevLayoutIrBuilder.build(
      root: resolved.node,
      allNodes: snapshot.nodes,
      designTokens: snapshot.tokenSet,
      meta: snapshot.meta,
      motionTimeline: snapshot.motionTimeline,
    );

    final target = resolved.node;
    return {
      'ok': true,
      'rootNodeId': target?.id,
      'selectedNodeIds': snapshot.selectedNodeIds.toList(growable: false),
      'totalNodeCount': snapshot.nodes.length,
      'ir': _serializeIrNode(
        ir,
        depth: 0,
        includeChildren: includeChildren,
        maxDepth: maxDepth,
      ),
      if (target != null) 'status': snapshot.meta.statusOf(target.id).name,
      if (target != null)
        'annotations': [
          for (final a in snapshot.meta.annotationsFor(target.id))
            {
              'id': a.id,
              'category': a.category.name,
              'title': a.title,
              'body': a.body,
              'resolved': a.resolved,
            },
        ],
    };
  }

  static Map<String, dynamic> _handleExportCode(
    Map<String, dynamic> arguments,
    DevStudioMcpContextSnapshot snapshot,
  ) {
    final resolved = _resolveTargetNode(arguments, snapshot);
    if (resolved.error != null) {
      return {
        'ok': false,
        'error': 'node_not_found',
        'message': resolved.error,
      };
    }

    WorkspaceDevFramework framework = snapshot.defaultFramework;
    final rawFramework = arguments['framework']?.toString().trim();
    if (rawFramework != null && rawFramework.isNotEmpty) {
      WorkspaceDevFramework? matched;
      for (final candidate in WorkspaceDevFramework.values) {
        if (candidate.name.toLowerCase() == rawFramework.toLowerCase()) {
          matched = candidate;
          break;
        }
      }
      if (matched == null) {
        return {
          'ok': false,
          'error': 'invalid_framework',
          'message':
              'Unsupported framework "$rawFramework". Use one of: '
              '${WorkspaceDevFramework.values.map((f) => f.name).join(', ')}.',
        };
      }
      framework = matched;
    }

    final options = DevCodegenOptions(
      useDesignTokens: arguments['useDesignTokens'] is bool
          ? arguments['useDesignTokens'] as bool
          : true,
      includeComments: arguments['includeComments'] is bool
          ? arguments['includeComments'] as bool
          : true,
      useCodeConnect: arguments['useCodeConnect'] is bool
          ? arguments['useCodeConnect'] as bool
          : true,
    );
    final includeSpec = arguments['includeSpec'] == true;

    final target = resolved.node;
    final ir = DevLayoutIrBuilder.build(
      root: target,
      allNodes: snapshot.nodes,
      designTokens: snapshot.tokenSet,
      meta: snapshot.meta,
      motionTimeline: snapshot.motionTimeline,
    );
    final mockData = target == null
        ? null
        : snapshot.meta.parsedMockJsonFor(target.id);
    final code = DevRecursiveCodegen.generate(
      framework,
      ir,
      options: options,
      mockData: mockData,
    );

    return {
      'ok': true,
      'framework': framework.name,
      'frameworkLabel': framework.label,
      'languageId': framework.languageId,
      'fileName': framework.sampleFileName,
      'rootNodeId': target?.id,
      'componentIdentifier': ir.identifier,
      'code': code,
      if (includeSpec)
        'specMarkdown': DevRecursiveCodegen.generateSpecMarkdown(
          ir: ir,
          framework: framework,
          options: options,
          annotations: target == null
              ? const []
              : snapshot.meta.annotationsFor(target.id),
          mockData: mockData,
        ),
    };
  }

  static Map<String, dynamic> _handleAuditSelection(
    Map<String, dynamic> arguments,
    DevStudioMcpContextSnapshot snapshot,
  ) {
    final requestedIds = <String>{};
    final rawNodeIds = arguments['nodeIds'];
    if (rawNodeIds is List) {
      for (final item in rawNodeIds) {
        final id = item?.toString().trim();
        if (id != null && id.isNotEmpty) requestedIds.add(id);
      }
    }

    final seedIds = requestedIds.isNotEmpty
        ? requestedIds
        : snapshot.selectedNodeIds;
    final targetNodes = seedIds.isEmpty
        ? snapshot.nodes
        : _collectSubtreeNodes(snapshot.nodes, seedIds);

    final rtl = arguments['rtl'] is bool
        ? arguments['rtl'] as bool
        : snapshot.rtl;
    final report = DevQaA11yAuditor.audit(
      nodes: targetNodes,
      tokenSet: snapshot.tokenSet,
      canvasBackground:
          snapshot.canvasBackground ?? snapshot.fallbackTheme.canvas,
      rtl: rtl,
    );

    return {
      'ok': true,
      'readinessScore': report.readinessScore,
      'auditedNodeCount': report.auditedNodeCount,
      'errorCount': report.errorCount,
      'warningCount': report.warningCount,
      'findings': [
        for (final finding in report.findings)
          {
            'id': finding.id,
            'nodeId': finding.nodeId,
            'nodeName': finding.nodeName,
            'category': finding.category.name,
            'severity': finding.severity.name,
            'message': finding.message,
            'suggestion': finding.suggestion,
            if (finding.contrastRatio != null)
              'contrastRatio': finding.contrastRatio,
            if (finding.suggestedForeground != null)
              'suggestedForeground': DevLayoutIrBuilder.hexColor(
                finding.suggestedForeground!,
              ),
          },
      ],
      'focusOrder': [
        for (final entry in report.focusOrder)
          {
            'index': entry.index,
            'nodeId': entry.nodeId,
            'label': entry.label,
            'role': entry.role,
            'bounds': {
              'x': entry.bounds.left,
              'y': entry.bounds.top,
              'width': entry.bounds.width,
              'height': entry.bounds.height,
            },
          },
      ],
    };
  }

  static Map<String, dynamic> _handleExportTokens(
    Map<String, dynamic> arguments,
    DevStudioMcpContextSnapshot snapshot,
  ) {
    var format = DevTokenExportFormat.css;
    final rawFormat = arguments['format']?.toString().trim();
    if (rawFormat != null && rawFormat.isNotEmpty) {
      DevTokenExportFormat? matched;
      for (final candidate in DevTokenExportFormat.values) {
        if (candidate.name.toLowerCase() == rawFormat.toLowerCase()) {
          matched = candidate;
          break;
        }
      }
      if (matched == null) {
        return {
          'ok': false,
          'error': 'invalid_format',
          'message':
              'Unsupported token export format "$rawFormat". Use one of: '
              '${DevTokenExportFormat.values.map((f) => f.name).join(', ')}.',
        };
      }
      format = matched;
    }

    final output = DevTokenExporter.export(
      format: format,
      tokenSet: snapshot.tokenSet,
      fallbackTheme: snapshot.fallbackTheme,
    );

    return {
      'ok': true,
      'format': format.name,
      'formatLabel': format.label,
      'fileName': format.fileName,
      'languageId': format.languageId,
      'activeMode': snapshot.tokenSet.activeMode,
      'tokenCount': snapshot.tokenSet.entries.length,
      'output': output,
    };
  }

  static List<CanvasNode> _collectSubtreeNodes(
    List<CanvasNode> allNodes,
    Set<String> seedIds,
  ) {
    final included = <String>{...seedIds};
    var grew = true;
    while (grew) {
      grew = false;
      for (final node in allNodes) {
        final parentId = node.parentId;
        if (parentId != null &&
            included.contains(parentId) &&
            included.add(node.id)) {
          grew = true;
        }
      }
    }
    return [
      for (final node in allNodes)
        if (included.contains(node.id)) node,
    ];
  }

  static Map<String, dynamic> _serializeIrNode(
    DevIrNode node, {
    required int depth,
    required bool includeChildren,
    required int maxDepth,
  }) => {
    'id': node.id,
    'name': node.name,
    'identifier': node.identifier,
    'nodeType': node.nodeType.name,
    'semanticTag': node.semanticTag,
    'layoutMode': node.layoutMode.name,
    'bounds': {
      'x': node.x,
      'y': node.y,
      'localX': node.localX,
      'localY': node.localY,
      'width': node.width,
      'height': node.height,
    },
    'opacity': node.opacity,
    'rotationDeg': node.rotationDeg,
    if (node.backgroundColor != null)
      'backgroundColor': DevLayoutIrBuilder.hexColor(node.backgroundColor!),
    if (node.backgroundTokenName != null)
      'backgroundTokenName': node.backgroundTokenName,
    if (node.borderColor != null)
      'borderColor': DevLayoutIrBuilder.hexColor(node.borderColor!),
    if (node.borderTokenName != null) 'borderTokenName': node.borderTokenName,
    'borderWidth': node.borderWidth,
    'cornerRadius': node.cornerRadius,
    'padding': {
      'top': node.padding.top,
      'right': node.padding.right,
      'bottom': node.padding.bottom,
      'left': node.padding.left,
    },
    'gap': node.gap,
    if (node.text != null) 'text': node.text,
    if (node.textTokenName != null) 'textTokenName': node.textTokenName,
    if (node.typography != null)
      'typography': {
        'fontFamily': node.typography!.fontFamily,
        'fontSize': node.typography!.fontSize,
        'fontWeight': node.typography!.fontWeight.value,
        'lineHeight': node.typography!.lineHeight,
        'letterSpacing': node.typography!.letterSpacing,
        'color': DevLayoutIrBuilder.hexColor(node.typography!.color),
      },
    'isInteractive': node.isInteractive,
    'subtreeCount': node.subtreeCount,
    'children': includeChildren && depth < maxDepth
        ? [
            for (final child in node.children)
              _serializeIrNode(
                child,
                depth: depth + 1,
                includeChildren: includeChildren,
                maxDepth: maxDepth,
              ),
          ]
        : const <Map<String, dynamic>>[],
  };
}
