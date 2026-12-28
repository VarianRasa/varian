import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/models/node.dart';
import '../../../domain/models/node_payload.dart';
import '../../../domain/models/workspace_design_system.dart';
import '../../canvas/domain/deck_outline_generator.dart';
import '../../canvas/domain/deck_template_composer.dart';
import '../../canvas/state/design_token_provider.dart';
import '../../canvas/state/document_edges_provider.dart';
import '../../canvas/state/document_nodes_provider.dart';
import '../../canvas/state/motion_timeline_provider.dart';
import '../../canvas/state/selection_provider.dart';
import '../../canvas/state/workspace_studio_provider.dart';
import '../../components/state/design_system_provider.dart';
import '../../dev_studio/domain/dev_assets_and_schemas.dart';
import '../../dev_studio/state/dev_studio_provider.dart';
import '../data/ai_canvas_actions.dart';
import '../data/varian_mcp_server.dart';
import '../domain/ai_canvas_agent_tools.dart';
import '../domain/mcp_tool_registry.dart';
import 'ai_agent_provider.dart';

/// Lifecycle status of the external IDE loopback MCP bridge.
enum McpServerSessionStatus { stopped, running, unsupportedOnWeb }

/// Immutable UI-safe session snapshot for Dev Studio's Live MCP card.
///
/// The raw ephemeral bearer token is intentionally omitted from this state
/// object; callers retrieve ready-to-copy client config via
/// [VarianMcpServerNotifier.buildClientConfig].
@immutable
class McpServerSessionState {
  final McpServerSessionStatus status;
  final bool allowExternalCanvasWrites;
  final String? endpointUrl;
  final String? maskedToken;
  final List<String> activeModuleIds;
  final List<AICanvasAgentToolDefinition> registeredTools;
  final int requestCount;
  final String? errorMessage;

  const McpServerSessionState({
    required this.status,
    this.allowExternalCanvasWrites = false,
    this.endpointUrl,
    this.maskedToken,
    this.activeModuleIds = const [],
    this.registeredTools = const [],
    this.requestCount = 0,
    this.errorMessage,
  });

  bool get isRunning => status == McpServerSessionStatus.running;
  bool get isStopped => status == McpServerSessionStatus.stopped;
  bool get isUnsupportedOnWeb =>
      status == McpServerSessionStatus.unsupportedOnWeb;

  McpServerSessionState copyWith({
    McpServerSessionStatus? status,
    bool? allowExternalCanvasWrites,
    String? endpointUrl,
    bool clearEndpointUrl = false,
    String? maskedToken,
    bool clearMaskedToken = false,
    List<String>? activeModuleIds,
    List<AICanvasAgentToolDefinition>? registeredTools,
    int? requestCount,
    String? errorMessage,
    bool clearError = false,
  }) => McpServerSessionState(
    status: status ?? this.status,
    allowExternalCanvasWrites:
        allowExternalCanvasWrites ?? this.allowExternalCanvasWrites,
    endpointUrl: clearEndpointUrl ? null : (endpointUrl ?? this.endpointUrl),
    maskedToken: clearMaskedToken ? null : (maskedToken ?? this.maskedToken),
    activeModuleIds: activeModuleIds ?? this.activeModuleIds,
    registeredTools: registeredTools ?? this.registeredTools,
    requestCount: requestCount ?? this.requestCount,
    errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
  );
}

/// Optional canvas write/read tool handler override for external MCP sessions.
final varianMcpExternalCanvasHandlerProvider =
    StateProvider<AIAgentCanvasToolHandler?>((ref) => null);

/// Shared studio-aware [McpToolRegistry] wired to live canvas & Dev Studio state.
final mcpToolRegistryProvider = Provider<McpToolRegistry>((ref) {
  final registry = McpToolRegistry([
    McpToolRegistry.devStudioModule(
      readContext: () => DevStudioMcpContextSnapshot(
        nodes: ref.read(documentNodesProvider),
        selectedNodeIds: ref.read(selectionProvider),
        tokenSet: ref.read(designTokenSetProvider),
        meta: ref.read(devStudioMetaProvider),
        defaultFramework: ref.read(workspaceDevFrameworkProvider),
        motionTimeline: ref.read(motionTimelineProvider),
        rtl: ref.read(devRtlPreviewProvider),
      ),
    ),
    McpToolRegistry.canvasModule(
      handler: (toolName, arguments) async {
        final customHandler = ref.read(varianMcpExternalCanvasHandlerProvider);
        if (customHandler != null) {
          return customHandler(toolName, arguments);
        }
        return _defaultExternalCanvasHandler(ref, toolName, arguments);
      },
    ),
    // Registered for internal studio/agent parity; hidden from external IDE
    // MCP sessions (`externalIdeVisible: false`) until Wave 6 undo journal.
    McpToolRegistry.projectFilesModule(),
  ]);
  return registry;
});

typedef VarianMcpServerStarter =
    Future<VarianMcpServer> Function({
      required McpToolRegistry registry,
      required bool externalIde,
      required bool allowWrites,
      VoidCallback? onRequestHandled,
    });

/// Session controller for Dev Studio's live loopback MCP server.
///
/// Starts stopped by default on Desktop and reports `unsupportedOnWeb` on Web.
final varianMcpServerProvider =
    StateNotifierProvider<VarianMcpServerNotifier, McpServerSessionState>((
      ref,
    ) {
      final registry = ref.watch(mcpToolRegistryProvider);
      return VarianMcpServerNotifier(registry: registry);
    });

class VarianMcpServerNotifier extends StateNotifier<McpServerSessionState> {
  final McpToolRegistry _registry;
  final bool _isSupportedOnPlatform;
  final VarianMcpServerStarter _serverStarter;
  VarianMcpServer? _server;
  bool _disposed = false;

  VarianMcpServerNotifier({
    required McpToolRegistry registry,
    bool? isSupportedOnPlatform,
    VarianMcpServerStarter? serverStarter,
  }) : _registry = registry,
       _isSupportedOnPlatform =
           isSupportedOnPlatform ?? VarianMcpServer.isSupportedOnPlatform,
       _serverStarter = serverStarter ?? _defaultServerStarter,
       super(
         McpServerSessionState(
           status:
               (isSupportedOnPlatform ?? VarianMcpServer.isSupportedOnPlatform)
               ? McpServerSessionStatus.stopped
               : McpServerSessionStatus.unsupportedOnWeb,
           allowExternalCanvasWrites: false,
           activeModuleIds: registry.visibleModuleIds(externalIde: true),
           registeredTools: registry.listTools(
             externalIde: true,
             allowWrites: false,
           ),
         ),
       );

  static Future<VarianMcpServer> _defaultServerStarter({
    required McpToolRegistry registry,
    required bool externalIde,
    required bool allowWrites,
    VoidCallback? onRequestHandled,
  }) => VarianMcpServer.start(
    registry: registry,
    externalIde: externalIde,
    allowWrites: allowWrites,
    onRequestHandled: onRequestHandled,
  );

  Future<void> _lifecycleQueue = Future<void>.value();

  Future<void> _enqueueLifecycle(Future<void> Function() action) {
    final next = _lifecycleQueue.then((_) => action());
    _lifecycleQueue = next.catchError((_) {});
    return next;
  }

  /// Starts the loopback MCP server with a fresh ephemeral URL path and token.
  Future<void> start() => _enqueueLifecycle(_startUnlocked);

  Future<void> _startUnlocked() async {
    if (_disposed) return;
    if (!_isSupportedOnPlatform) {
      state = state.copyWith(
        status: McpServerSessionStatus.unsupportedOnWeb,
        clearEndpointUrl: true,
        clearMaskedToken: true,
        clearError: true,
      );
      return;
    }
    if (_server != null && !_server!.isClosed && state.isRunning) return;
    try {
      final server = await _serverStarter(
        registry: _registry,
        externalIde: true,
        allowWrites: state.allowExternalCanvasWrites,
        onRequestHandled: _handleRequestTick,
      );
      if (_disposed) {
        await server.close();
        return;
      }
      final stale = _server;
      _server = server;
      if (stale != null && !identical(stale, server)) {
        await stale.close();
      }
      state = state.copyWith(
        status: McpServerSessionStatus.running,
        endpointUrl: server.endpointUrl,
        maskedToken: server.maskedToken,
        activeModuleIds: _registry.visibleModuleIds(externalIde: true),
        registeredTools: _registry.listTools(
          externalIde: true,
          allowWrites: state.allowExternalCanvasWrites,
        ),
        requestCount: server.requestCount,
        clearError: true,
      );
    } on UnsupportedError catch (error) {
      if (_disposed) return;
      state = state.copyWith(
        status: McpServerSessionStatus.unsupportedOnWeb,
        clearEndpointUrl: true,
        clearMaskedToken: true,
        errorMessage: error.message,
      );
    } catch (_) {
      if (_disposed) return;
      state = state.copyWith(
        status: McpServerSessionStatus.stopped,
        clearEndpointUrl: true,
        clearMaskedToken: true,
        errorMessage: 'Failed to start local loopback MCP server.',
      );
    }
  }

  /// Stops the active loopback MCP server and clears ephemeral credentials.
  Future<void> stop() => _enqueueLifecycle(_stopUnlocked);

  Future<void> _stopUnlocked() async {
    final server = _server;
    _server = null;
    if (server != null) {
      await server.close();
    }
    if (_disposed) return;
    state = state.copyWith(
      status: _isSupportedOnPlatform
          ? McpServerSessionStatus.stopped
          : McpServerSessionStatus.unsupportedOnWeb,
      clearEndpointUrl: true,
      clearMaskedToken: true,
      requestCount: 0,
      clearError: true,
    );
  }

  /// Restarts the listener with a brand new random path and Bearer token,
  /// immediately invalidating previous credentials.
  Future<void> rotateToken() => _enqueueLifecycle(() async {
    if (_disposed || !_isSupportedOnPlatform) return;
    final previous = _server;
    _server = null;
    if (previous != null) {
      await previous.close();
    }
    if (_disposed) return;
    await _startUnlocked();
  });

  /// Toggles whether external IDE clients may invoke canvas write tools.
  ///
  /// Read-only by default. Project file tools remain hidden in Wave 0.
  void setAllowExternalCanvasWrites(bool allow) {
    _server?.setAllowWrites(allow);
    state = state.copyWith(
      allowExternalCanvasWrites: allow,
      activeModuleIds: _registry.visibleModuleIds(externalIde: true),
      registeredTools: _registry.listTools(
        externalIde: true,
        allowWrites: allow,
      ),
    );
  }

  /// Builds ready-to-paste MCP client configuration JSON for [preset].
  ///
  /// When [maskToken] is true (e.g., for on-screen preview), the bearer token
  /// is replaced with [McpServerSessionState.maskedToken].
  String buildClientConfig(
    DevMcpClientPreset preset, {
    bool maskToken = false,
  }) {
    final server = _server;
    if (server != null && !server.isClosed && state.isRunning) {
      return DevAssetsAndSchemas.buildMcpClientConfig(
        preset,
        endpointUrl: server.endpointUrl,
        bearerToken: maskToken ? server.maskedToken : server.token,
      );
    }
    return DevAssetsAndSchemas.buildMcpClientConfig(preset);
  }

  void _handleRequestTick() {
    if (_disposed) return;
    final server = _server;
    if (server == null) return;
    state = state.copyWith(requestCount: server.requestCount);
  }

  @override
  void dispose() {
    _disposed = true;
    final server = _server;
    _server = null;
    if (server != null) {
      unawaited(server.close());
    }
    super.dispose();
  }
}

Future<Map<String, dynamic>> _defaultExternalCanvasHandler(
  Ref ref,
  String toolName,
  Map<String, dynamic> arguments,
) async {
  final nodes = ref.read(documentNodesProvider);
  final selectedIds = ref.read(selectionProvider);
  switch (toolName) {
    case 'get_context':
      final offset =
          (arguments['offset'] is int ? arguments['offset'] as int : 0).clamp(
            0,
            nodes.length,
          );
      final limit = (arguments['limit'] is int ? arguments['limit'] as int : 50)
          .clamp(1, 100);
      final page = nodes.skip(offset).take(limit).toList(growable: false);
      return {
        'ok': true,
        'nodeCount': nodes.length,
        'selectedNodeIds': selectedIds.toList(growable: false),
        'offset': offset,
        'limit': limit,
        'nodes': [for (final n in page) _summarizeNode(n)],
      };
    case 'get_selection':
      final selected = [
        for (final n in nodes)
          if (selectedIds.contains(n.id)) _summarizeNode(n),
      ];
      return {
        'ok': true,
        'selectedNodeIds': selectedIds.toList(growable: false),
        'nodes': selected,
      };
    case 'search_canvas_nodes':
      final query = arguments['query']?.toString().trim().toLowerCase() ?? '';
      final nodeType = arguments['nodeType']?.toString().trim().toLowerCase();
      final parentId = arguments['parentId']?.toString().trim();
      final visible = arguments['visible'] is bool
          ? arguments['visible'] as bool
          : null;
      final matches = <Map<String, dynamic>>[];
      for (final node in nodes) {
        if (visible != null && node.visible != visible) continue;
        if (parentId != null &&
            parentId.isNotEmpty &&
            node.parentId != parentId) {
          continue;
        }
        if (nodeType != null &&
            nodeType.isNotEmpty &&
            node.type.name.toLowerCase() != nodeType) {
          continue;
        }
        if (query.isNotEmpty) {
          final haystack = '${node.id} ${node.name ?? ''} ${node.type.name}'
              .toLowerCase();
          if (!haystack.contains(query)) continue;
        }
        matches.add(_summarizeNode(node));
      }
      final offset =
          (arguments['offset'] is int ? arguments['offset'] as int : 0).clamp(
            0,
            matches.length,
          );
      final limit = (arguments['limit'] is int ? arguments['limit'] as int : 50)
          .clamp(1, 100);
      return {
        'ok': true,
        'totalMatches': matches.length,
        'nodes': matches.skip(offset).take(limit).toList(growable: false),
      };
    case 'get_ai_settings':
      final agentState = ref.read(aiAgentSettingsProvider);
      return {
        'ok': true,
        'settings': {
          'providerId': agentState.selectedProviderId,
          'connected': agentState.isConnected,
          'canvasTools': agentState.supportsCanvasTools,
          'toolAccessMode': agentState.toolAccessMode.name,
          'designMode': agentState.designMode.name,
        },
      };
    case 'search_canvas_connectors':
      final query = arguments['query']?.toString().trim().toLowerCase() ?? '';
      final nodeId = arguments['nodeId']?.toString().trim();
      final edges = ref.read(documentEdgesProvider);
      final matches = <Map<String, dynamic>>[];
      for (final edge in edges) {
        if (nodeId != null &&
            nodeId.isNotEmpty &&
            edge.sourceNodeId != nodeId &&
            edge.targetNodeId != nodeId) {
          continue;
        }
        if (query.isNotEmpty) {
          final hay =
              '${edge.id} ${edge.label ?? ''} ${edge.sourceNodeId ?? ''} ${edge.targetNodeId ?? ''}'
                  .toLowerCase();
          if (!hay.contains(query)) continue;
        }
        matches.add({
          'id': edge.id,
          'sourceNodeId': edge.sourceNodeId,
          'targetNodeId': edge.targetNodeId,
          'label': edge.label,
          'routing': edge.routing.name,
          'strokeStyle': edge.strokeStyle.name,
          'strokeWidth': edge.strokeWidth,
        });
      }
      final offset =
          (arguments['offset'] is int ? arguments['offset'] as int : 0).clamp(
            0,
            matches.length,
          );
      final limit = (arguments['limit'] is int ? arguments['limit'] as int : 50)
          .clamp(1, 100);
      return {
        'ok': true,
        'totalMatches': matches.length,
        'connectors': matches.skip(offset).take(limit).toList(growable: false),
      };
    case 'read_notes':
      final filterIds = arguments['nodeIds'] is List
          ? {
              for (final id in arguments['nodeIds'] as List)
                if (id != null) id.toString(),
            }
          : const <String>{};
      final notes = <Map<String, dynamic>>[];
      for (final node in nodes) {
        if (node.type != NodeType.stickyNote) continue;
        if (filterIds.isNotEmpty && !filterIds.contains(node.id)) continue;
        final payload = node.payload;
        notes.add({
          'id': node.id,
          'name': node.name ?? 'Sticky Note',
          'text': payload is StickyNotePayload ? payload.text : '',
        });
      }
      return {'ok': true, 'notes': notes};
    case 'generate_deck':
      return _handleGenerateDeckTool(ref, arguments);
    default:
      final actionWireType = _externalCanvasToolToActionWireType[toolName];
      if (actionWireType != null) {
        try {
          final action = AICanvasAction.fromJson({
            'actionType': actionWireType,
            'payload': Map<String, dynamic>.from(arguments),
            if (arguments['description'] is String)
              'description': arguments['description'],
          });
          final result = await ref
              .read(aiCanvasActionsProvider.notifier)
              .execute(action, confirmed: true);
          return {
            'ok': result.status == AICanvasActionStatus.completed,
            'status': result.status.name,
            if (result.message != null) 'message': result.message,
            'affectedNodeIds': result.affectedNodeIds,
            if (result.text != null) 'text': result.text,
            if (result.suggestedTitle != null)
              'suggestedTitle': result.suggestedTitle,
          };
        } on AICanvasActionValidationException catch (error) {
          return {
            'ok': false,
            'error': 'invalid_arguments',
            'message': error.message,
          };
        }
      }
      return {
        'ok': false,
        'error': 'canvas_handler_unavailable',
        'message':
            'Tool "$toolName" requires an in-app AI creative session and is not available via standalone external MCP.',
      };
  }
}

const Map<String, String> _externalCanvasToolToActionWireType = {
  'generate_diagram': 'generateDiagram',
  'connect_canvas_nodes': 'connectCanvasNodes',
  'create_canvas_objects': 'createCanvasObjects',
  'move_canvas_objects': 'moveCanvasObjects',
  'update_canvas_text': 'updateCanvasText',
  'group_nodes': 'groupNodes',
  'delete_canvas_objects': 'deleteNodes',
  'duplicate_canvas_objects': 'duplicateNodes',
  'ungroup_canvas_objects': 'ungroupNodes',
  'transform_canvas_objects': 'transformCanvasObjects',
  'update_canvas_objects': 'updateCanvasObjects',
  'reorder_canvas_layers': 'reorderCanvasLayers',
  'update_canvas_connectors': 'updateCanvasConnectors',
  'delete_canvas_connectors': 'deleteCanvasConnectors',
  'tidy_nodes': 'tidyNodes',
  'suggest_title': 'suggestTitle',
};

Map<String, dynamic> _summarizeNode(CanvasNode node) => {
  'id': node.id,
  'name': node.name ?? node.type.name,
  'type': node.type.name,
  'x': node.x,
  'y': node.y,
  'width': node.width,
  'height': node.height,
  'visible': node.visible,
  'locked': node.locked,
  if (node.parentId != null) 'parentId': node.parentId,
};

Map<String, dynamic> _handleGenerateDeckTool(
  Ref ref,
  Map<String, dynamic> arguments,
) {
  final markdown = arguments['markdown'] is String
      ? (arguments['markdown'] as String).trim()
      : '';
  final rawTitle = arguments['title'] is String
      ? (arguments['title'] as String).trim()
      : '';
  final rawSubtitle = arguments['subtitle'] is String
      ? (arguments['subtitle'] as String).trim()
      : '';
  final rawSlides = arguments['slides'];

  if (markdown.isEmpty &&
      rawTitle.isEmpty &&
      (rawSlides is! List || rawSlides.isEmpty)) {
    return const {
      'ok': false,
      'error': 'invalid_arguments',
      'message':
          'Provide either "markdown" or "title"/"slides" to generate a deck.',
    };
  }

  final rawFormat = arguments['format']?.toString().trim();
  final format = WorkspaceDeckFormat.values.firstWhere(
    (value) => value.name == rawFormat,
    orElse: () => WorkspaceDeckFormat.slide16x9,
  );

  final requestedBrandKitId = arguments['brandKitId']?.toString().trim();
  WorkspaceBrandKit brandKit = ref.read(activeBrandKitProvider);
  if (requestedBrandKitId != null && requestedBrandKitId.isNotEmpty) {
    WorkspaceBrandKit? matched;
    final systems =
        ref.read(workspaceDesignSystemsProvider).valueOrNull ??
        const <WorkspaceDesignSystem>[];
    for (final system in systems) {
      for (final kit in system.brandKits) {
        if (kit.id == requestedBrandKitId) {
          matched = kit;
          break;
        }
      }
      if (matched != null) break;
    }
    matched ??= WorkspaceBrandKit.starterById(requestedBrandKitId);
    if (matched != null) {
      brandKit = matched;
    }
  }

  final existingNodes = ref.read(documentNodesProvider);
  final existingFrames = DeckTemplateComposer.sortedSlideFrames(existingNodes);

  final List<CanvasNode> generatedNodes;
  final String resolvedDeckTitle;
  if (markdown.isNotEmpty) {
    final spec = DeckOutlineGenerator.parseMarkdown(markdown);
    resolvedDeckTitle = spec.deckTitle;
    generatedNodes = DeckOutlineGenerator.fromOutline(
      spec,
      brandKit: brandKit,
      format: format,
      existingFrames: existingFrames,
    );
  } else {
    final parsedSlides = <DeckOutlineSlideSpec>[];
    if (rawSlides is List) {
      for (final entry in rawSlides) {
        if (entry is! Map) continue;
        final slideMap = Map<String, dynamic>.from(entry);
        final slideTitle = slideMap['title']?.toString().trim() ?? '';
        if (slideTitle.isEmpty) continue;
        final slideSubtitle = slideMap['subtitle']?.toString().trim();
        final bullets = <String>[
          if (slideMap['bullets'] is List)
            for (final b in slideMap['bullets'] as List)
              if (b != null && b.toString().trim().isNotEmpty)
                b.toString().trim(),
        ];
        final metrics = <({String metric, String label})>[
          if (slideMap['metrics'] is List)
            for (final m in slideMap['metrics'] as List)
              if (m is Map &&
                  m['metric'] != null &&
                  m['label'] != null &&
                  m['metric'].toString().trim().isNotEmpty)
                (
                  metric: m['metric'].toString().trim(),
                  label: m['label'].toString().trim(),
                ),
        ];
        final quote = slideMap['quote']?.toString().trim();
        final quoteAttr = slideMap['quoteAttribution']?.toString().trim();
        final notes = slideMap['speakerNotes']?.toString().trim() ?? '';
        final rawLayout = slideMap['layout']?.toString().trim();
        final layout = DeckOutlineSlideLayout.values.firstWhere(
          (value) => value.name == rawLayout,
          orElse: () {
            if (quote != null && quote.isNotEmpty) {
              return DeckOutlineSlideLayout.quote;
            }
            if (metrics.length >= 2) return DeckOutlineSlideLayout.kpi;
            if (bullets.length >= 6) return DeckOutlineSlideLayout.twoColumn;
            return DeckOutlineSlideLayout.bullets;
          },
        );
        final mid = (bullets.length / 2).ceil();
        parsedSlides.add(
          DeckOutlineSlideSpec(
            title: slideTitle,
            subtitle: (slideSubtitle == null || slideSubtitle.isEmpty)
                ? null
                : slideSubtitle,
            bullets: bullets,
            metrics: metrics,
            quote: (quote == null || quote.isEmpty) ? null : quote,
            quoteAttribution: (quoteAttr == null || quoteAttr.isEmpty)
                ? null
                : quoteAttr,
            speakerNotes: notes,
            layout: layout,
            leftBullets: layout == DeckOutlineSlideLayout.twoColumn
                ? bullets.sublist(0, mid)
                : const [],
            rightBullets: layout == DeckOutlineSlideLayout.twoColumn
                ? bullets.sublist(mid)
                : const [],
          ),
        );
      }
    }
    resolvedDeckTitle = rawTitle.isNotEmpty
        ? rawTitle
        : (parsedSlides.isNotEmpty
              ? parsedSlides.first.title
              : 'Generated Deck');
    final spec = DeckOutlineSpec(
      deckTitle: resolvedDeckTitle,
      subtitle: rawSubtitle.isEmpty ? null : rawSubtitle,
      slides: parsedSlides.isEmpty
          ? [
              DeckOutlineSlideSpec(
                title: resolvedDeckTitle,
                subtitle: rawSubtitle.isEmpty ? null : rawSubtitle,
                layout: DeckOutlineSlideLayout.title,
              ),
            ]
          : parsedSlides,
    );
    generatedNodes = DeckOutlineGenerator.fromOutline(
      spec,
      brandKit: brandKit,
      format: format,
      existingFrames: existingFrames,
    );
  }

  final nodesNotifier = ref.read(documentNodesProvider.notifier);
  nodesNotifier.beginTransaction(name: 'Generate Deck');
  for (final node in generatedNodes) {
    nodesNotifier.addNode(node, adoptContainedNodes: false);
  }
  nodesNotifier.commitTransaction();

  final slideIds = [
    for (final node in generatedNodes)
      if (node.type == NodeType.frame && node.parentId == null) node.id,
  ];
  if (slideIds.isNotEmpty) {
    ref.read(selectionProvider.notifier).select(slideIds.first);
  }

  return {
    'ok': true,
    'status': 'completed',
    'deckTitle': resolvedDeckTitle,
    'format': format.name,
    'brandKitId': brandKit.id,
    'brandKitName': brandKit.name,
    'slideCount': slideIds.length,
    'nodeCount': generatedNodes.length,
    'slideIds': slideIds,
    'affectedNodeIds': [for (final n in generatedNodes) n.id],
  };
}
