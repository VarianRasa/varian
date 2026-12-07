import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/remote/backend_config.dart';
import '../../../domain/models/ai_job.dart';
import '../../../domain/models/durable_asset_reference.dart';
import '../../../domain/models/node.dart';
import '../../../domain/models/node_payload.dart';
import '../../auth/state/auth_provider.dart';
import '../../canvas/state/autosave_controller.dart';
import '../../canvas/state/document_assets_provider.dart';
import '../../canvas/state/document_edges_provider.dart';
import '../../canvas/state/document_nodes_provider.dart';
import '../../canvas/state/open_document_tabs_provider.dart';
import '../../canvas/state/selection_provider.dart';
import '../../collaboration/state/collaboration_session_provider.dart';
import '../domain/agent_cli_session.dart';
import '../domain/ai_copilot_context.dart';
import '../domain/ai_canvas_transaction.dart';
import '../state/ai_canvas_transaction_provider.dart';
import '../state/ai_provider.dart';
import 'agent_cli_host.dart';
import 'agent_cli_protocol.dart';
import 'agent_cli_provider_binding.dart';
import 'agent_cli_tools.dart';
import 'ai_service.dart';
import 'ai_canvas_actions.dart';

typedef AgentCliReadyContextResolver = Future<AgentCliReadyContext?> Function();

/// Bridges the ephemeral terminal session to app-owned model, transaction,
/// permission, and media job services.
final class AgentCliSessionExecutor {
  final WidgetRef _ref;
  final AgentCliHost _host;
  final AgentCliReadyContextResolver _resolveReadyContext;
  final Duration modelTimeout;
  final Map<AgentCliSession, List<Map<String, dynamic>>> _history = {};
  final Map<AgentCliSession, _AgentCliCancellation> _activeTurns = {};

  AgentCliSessionExecutor(
    this._ref,
    this._host,
    this._resolveReadyContext, {
    this.modelTimeout = const Duration(seconds: 90),
  });

  Future<void> handlePrompt(
    AgentCliSession session,
    AgentCliFrame frame,
  ) async {
    final sessionContext = session.readyContext;
    final prompt = frame.payload['prompt'];
    if (sessionContext == null ||
        prompt is! String ||
        prompt.trim().isEmpty ||
        prompt.length > 4000) {
      throw const AgentCliModelException(
        'The terminal prompt is invalid or the app context is unavailable.',
      );
    }
    final currentContext = await _resolveReadyContext();
    if (session.isClosed ||
        currentContext == null ||
        currentContext != sessionContext) {
      throw const AgentCliModelException(
        'The active account, project, or document changed.',
      );
    }

    final cancellation = _AgentCliCancellation();
    _activeTurns[session] = cancellation;
    final dispatcher = _createDispatcher(session, sessionContext);
    var deltaQueue = Future<void>.value();
    try {
      await _host.sendAssistantStatus(session, 'Working in the active canvas.');
      final result = await _ref
          .read(aiServiceProvider)
          .runAgentCliTurn(
            prompt: prompt,
            contextPrompt: _contextPromptFor(sessionContext),
            conversationHistory: _history[session] ?? const [],
            onDelta: (delta) {
              deltaQueue = deltaQueue.then(
                (_) => _host.sendAssistantDelta(session, delta),
              );
            },
            onToolCall: (toolName, arguments) async {
              final toolResult = await dispatcher.dispatch(
                sessionId: session.sessionId,
                projectId: sessionContext.projectId,
                documentId: sessionContext.documentId,
                toolName: toolName,
                arguments: arguments,
              );
              return Map<String, dynamic>.from(toolResult.toJson());
            },
            isCancelled: () => cancellation.isCancelled || session.isClosed,
            abortTrigger: cancellation.aborted,
            timeout: modelTimeout,
          );
      await deltaQueue;
      if (!session.isClosed && !cancellation.isCancelled) {
        _history[session] = result.conversationHistory;
      }
    } finally {
      await deltaQueue;
      _activeTurns.remove(session);
    }
  }

  Future<void> cancelTurn(AgentCliSession session) async {
    _activeTurns[session]?.cancel();
  }

  Future<void> endSession(AgentCliSession session, String reason) async {
    _history.remove(session);
    _activeTurns.remove(session)?.cancel();
  }

  AgentCliToolDispatcher _createDispatcher(
    AgentCliSession session,
    AgentCliReadyContext sessionContext,
  ) => AgentCliToolDispatcher(
    sessionContext: sessionContext,
    resolveContext:
        ({required sessionId, required projectId, required documentId}) =>
            _resolveToolContext(
              session: session,
              sessionContext: sessionContext,
              sessionId: sessionId,
              projectId: projectId,
              documentId: documentId,
            ),
    resolveApprovedMediaContext:
        ({required sessionId, required projectId, required documentId}) =>
            _resolveToolContext(
              session: session,
              sessionContext: sessionContext,
              sessionId: sessionId,
              projectId: projectId,
              documentId: documentId,
              allowDetachedSession: true,
            ),
    previewAction:
        ({required projectId, required documentId, required action}) async {
          if (!_isBoundCanvasEditable(sessionContext)) return null;
          final transactions = _ref.read(
            aiCanvasTransactionProvider(projectId).notifier,
          );
          final entry = await transactions.previewAction(
            action,
            canEditCanvas: () => _isBoundCanvasEditable(sessionContext),
          );
          if (entry == null || !entry.canApply) return null;
          return AgentCliActionProposal(
            transactionId: entry.id,
            action: entry.action,
            summary: entry.action.description?.trim().isNotEmpty == true
                ? entry.action.description!.trim()
                : _canvasActionLabel(entry.action),
            previewText: entry.preview?.text ?? entry.preview?.message,
            plannedNodes: entry.preview?.plannedNodes.length ?? 0,
            plannedEdges: entry.preview?.plannedEdges.length ?? 0,
            targetIds: <String>{
              ...entry.affectedNodeIds,
              ...entry.action.selectionIds,
              ...entry.action.connectionSpecs.expand(
                (connection) => [
                  connection.sourceNodeId,
                  connection.targetNodeId,
                ],
              ),
              ...entry.action.nodeMoves.map((move) => move.nodeId),
              ...entry.action.textEdits.map((edit) => edit.nodeId),
              ...entry.action.nodeTransforms.map((item) => item.nodeId),
              ...entry.action.nodePropertiesEdits.map((item) => item.nodeId),
              ...entry.action.connectorEdits.map((item) => item.edgeId),
              ...entry.action.connectorEdits
                  .map((item) => item.sourceNodeId)
                  .whereType<String>(),
              ...entry.action.connectorEdits
                  .map((item) => item.targetNodeId)
                  .whereType<String>(),
              ...entry.action.connectorIds,
            }.toList(growable: false),
          );
        },
    applyAction:
        ({
          required projectId,
          required documentId,
          required transactionId,
        }) async {
          if (!_isBoundCanvasEditable(sessionContext)) {
            return const {
              'ok': false,
              'status': 'rejected',
              'error': 'Canvas permission or target document changed.',
            };
          }
          final result = await _ref
              .read(aiCanvasTransactionProvider(projectId).notifier)
              .apply(
                transactionId,
                canEditCanvas: () => _isBoundCanvasEditable(sessionContext),
              );
          if (result == null || !result.isSuccess) {
            return {
              'ok': false,
              'status': 'rejected',
              'error': result?.message ?? 'The canvas transaction is stale.',
            };
          }
          return {
            'ok': true,
            'status': 'applied',
            'action': result.action.type.wireName,
            'message': result.message,
            'text': result.text,
            'suggestedTitle': result.suggestedTitle,
            'affectedNodeIds': result.affectedNodeIds,
            'createdNodeIds': result.createdNodes
                .map((node) => node.id)
                .toList(),
          };
        },
    rejectAction: ({required projectId, required transactionId}) => _ref
        .read(aiCanvasTransactionProvider(projectId).notifier)
        .reject(transactionId),
    resolveCanvasHistory: ({required projectId, required documentId}) async {
      if (projectId != sessionContext.projectId ||
          documentId != sessionContext.documentId ||
          !_isBoundCanvasEditable(sessionContext)) {
        return null;
      }
      final history = _ref.read(historyProvider);
      final transactions = _ref.read(aiCanvasTransactionProvider(projectId));
      String? undoTransactionId;
      String? undoSummary;
      List<String> undoTargetIds = const [];
      for (final entry in transactions.entries) {
        if (entry.phase.canUndo &&
            entry.undoDepth == history.undoStack.length) {
          final description = entry.action.description?.trim();
          undoTransactionId = entry.id;
          undoSummary = description?.isNotEmpty == true
              ? 'Undo: $description'
              : 'Undo the most recent Varian agent change';
          undoTargetIds = entry.affectedNodeIds;
          break;
        }
      }
      return AgentCliCanvasHistoryState(
        undoDepth: history.undoStack.length,
        redoDepth: history.redoStack.length,
        undoTransactionId: undoTransactionId,
        undoSummary: undoSummary ?? 'Undo the most recent canvas change',
        undoTargetIds: undoTargetIds,
        undoBoundary: history.undoStack.isEmpty ? null : history.undoStack.last,
        redoBoundary: history.redoStack.isEmpty ? null : history.redoStack.last,
      );
    },
    applyCanvasHistoryAction:
        ({
          required projectId,
          required documentId,
          required redo,
          transactionId,
        }) async {
          if (projectId != sessionContext.projectId ||
              documentId != sessionContext.documentId ||
              !_isBoundCanvasEditable(sessionContext)) {
            return false;
          }
          if (redo) {
            if (!_ref.read(historyProvider).canRedo) return false;
            _ref.read(documentNodesProvider.notifier).redo();
            return true;
          }
          if (transactionId != null) {
            return _ref
                .read(aiCanvasTransactionProvider(projectId).notifier)
                .undo(transactionId);
          }
          if (!_ref.read(historyProvider).canUndo) return false;
          _ref.read(documentNodesProvider.notifier).undo();
          return true;
        },
    requestApproval:
        ({
          required sessionId,
          required approvalId,
          required type,
          required payload,
          required timeout,
        }) {
          if (session.sessionId != sessionId) return Future.value(false);
          return _host.requestTerminalApproval(
            session: session,
            approvalId: approvalId,
            type: type,
            payload: payload,
            timeout: timeout,
          );
        },
    resolveMediaConfirmation:
        ({required context, required toolName, required arguments}) async =>
            _resolveMediaConfirmation(context, toolName, arguments),
    submitMediaJob: (request) =>
        _submitMediaJob(sessionContext: sessionContext, request: request),
  );

  Future<AgentCliToolContext?> _resolveToolContext({
    required AgentCliSession session,
    required AgentCliReadyContext sessionContext,
    required String sessionId,
    required String projectId,
    required String documentId,
    bool allowDetachedSession = false,
  }) async {
    if (session.sessionId != sessionId ||
        !allowDetachedSession &&
            (session.isClosed || !identical(_host.activeSession, session))) {
      return null;
    }
    final current = await _resolveReadyContext();
    if ((!allowDetachedSession && session.isClosed) ||
        current == null ||
        current != sessionContext) {
      return null;
    }
    final allNodes = _ref.read(documentNodesProvider);
    final allEdges = _ref.read(documentEdgesProvider);
    final allAssets = _ref.read(documentAssetsProvider).entries.values;
    final nodes = allNodes.toList(growable: false);
    final assets = allAssets.take(50).toList();
    final selected = _ref.read(selectionProvider).take(100).toList();
    return AgentCliToolContext(
      userId: current.userId,
      projectId: current.projectId,
      documentId: current.documentId,
      canEditCanvas: _isBoundCanvasEditable(sessionContext),
      truncated: allNodes.length > 100 || allAssets.length > assets.length,
      snapshot: AICopilotContextSnapshot.fromCanvas(
        projectId: projectId,
        scope: AICopilotContextScope.project,
        allNodes: nodes.take(100),
        assets: assets,
        selectedNodeIds: selected,
      ),
      nodes: nodes,
      edges: allEdges,
    );
  }

  AICopilotContextSnapshot _snapshotFor(AgentCliReadyContext context) {
    final nodes = _ref.read(documentNodesProvider).take(100).toList();
    final assets = _ref
        .read(documentAssetsProvider)
        .entries
        .values
        .take(50)
        .toList();
    final selected = _ref.read(selectionProvider).take(100).toList();
    return AICopilotContextSnapshot.fromCanvas(
      projectId: context.projectId,
      scope: AICopilotContextScope.project,
      allNodes: nodes,
      assets: assets,
      selectedNodeIds: selected,
    );
  }

  String _contextPromptFor(AgentCliReadyContext context) {
    final nodeCount = _ref.read(documentNodesProvider).length;
    final assetCount = _ref.read(documentAssetsProvider).entries.length;
    return [
      if (nodeCount > 100 || assetCount > 50)
        'The initial context shows up to 100 nodes and 50 assets. Use search_canvas_nodes or get_context with offset to inspect the full active canvas before editing.',
      'Use search_canvas_connectors to find connector IDs before editing or deleting connectors.',
      _snapshotFor(context).toPrompt(),
    ].join('\n');
  }

  bool _isBoundCanvasEditable(AgentCliReadyContext context) {
    final user = _ref.read(authUserProvider).asData?.value;
    if (user == null || user.isAnonymous || user.id != context.userId) {
      return false;
    }
    final autosave = _ref.read(autosaveControllerProvider);
    if (autosave.activeProjectId != context.projectId ||
        autosave.currentDocument().projectId != context.documentId) {
      return false;
    }
    final tab = _ref.read(activeDocumentTabProvider);
    if (!agentCliCanvasMatchesActiveTab(
      projectId: context.projectId,
      activeTabIsCanvas: tab?.isCanvas,
      activeTabDocumentId: tab?.documentId,
    )) {
      return false;
    }
    if (context.requiresCollaborationEditPermission) {
      if (!_ref.exists(collaborationSessionProvider(context.projectId)) ||
          !_ref
              .read(collaborationSessionProvider(context.projectId).notifier)
              .canEditCanvas) {
        return false;
      }
    }
    return true;
  }

  AgentCliMediaConfirmation? _resolveMediaConfirmation(
    AgentCliToolContext context,
    String toolName,
    Map<String, dynamic> arguments,
  ) {
    final config = _ref.read(backendConfigProvider);
    final activeOutputMode =
        arguments['outputMode'] as String? ??
        _ref.read(aiCreativeEngineProvider).outputMode.name;
    if (activeOutputMode != 'insert' && activeOutputMode != 'replace') {
      return null;
    }
    final replacementNodeId = activeOutputMode == 'replace'
        ? _replacementNodeId(context, toolName, arguments)
        : null;
    if (activeOutputMode == 'replace' && replacementNodeId == null) {
      return null;
    }

    final sourceNodeId = arguments['sourceNodeId'] as String?;
    final sourceNode = sourceNodeId == null
        ? null
        : context.nodes.where((node) => node.id == sourceNodeId).firstOrNull;
    final imageSource = sourceNode == null
        ? null
        : _imageSourceForNode(sourceNode);
    if (toolName == 'generate_3d' &&
        sourceNodeId != null &&
        imageSource == null) {
      throw const FormatException(
        'The 3D source must be a readable image in the current canvas context.',
      );
    }
    final generatesReferenceImage =
        toolName == 'generate_3d' &&
        sourceNodeId == null &&
        agentCliThreeDProviderNeedsImage(config.threeDProvider);
    final providerBinding = resolveAgentCliProviderBinding(
      config,
      toolName,
      generatesReferenceImage: generatesReferenceImage,
    );
    if (providerBinding == null) return null;
    if ((toolName == 'edit_image' || toolName == 'generate_video_from_image') &&
        imageSource == null) {
      return null;
    }
    return AgentCliMediaConfirmation(
      operation: switch (toolName) {
        'generate_image' => 'Image generation',
        'edit_image' => 'Image editing',
        'generate_video_from_image' => 'Image-to-video generation',
        'generate_3d' when generatesReferenceImage =>
          '3D generation with a generated reference image',
        'generate_3d' => '3D generation',
        _ => toolName,
      },
      provider: providerBinding.provider,
      model: providerBinding.model,
      outputSemantics: activeOutputMode == 'replace' ? 'Replace' : 'Insert',
      sourceSummary: sourceNode == null
          ? generatesReferenceImage
                ? 'Varian will generate a reference image first.'
                : 'Text prompt only'
          : 'Source ${sourceNode.name?.trim().isNotEmpty == true ? sourceNode.name : sourceNode.id} (${sourceNode.type.name})',
      billingNotice: generatesReferenceImage
          ? 'The configured image and 3D providers may charge fees or credits for this job.'
          : 'The configured provider may charge fees or credits for this job.',
      replacementNodeId: replacementNodeId,
      providerSettingsBinding: providerBinding.settingsFingerprint,
    );
  }

  String? _replacementNodeId(
    AgentCliToolContext context,
    String toolName,
    Map<String, dynamic> arguments,
  ) {
    final expectedType = switch (toolName) {
      'generate_image' || 'edit_image' => NodeType.image,
      'generate_video_from_image' => NodeType.videoCard,
      'generate_3d' => NodeType.model3d,
      _ => null,
    };
    if (expectedType == null) return null;
    final allowed = context.snapshot.nodes
        .map((node) => node['id'])
        .whereType<String>()
        .toSet();
    final explicit = arguments['replaceNodeId'] as String?;
    final source = arguments['sourceNodeId'] as String?;
    final preferred = explicit ?? source;
    if (preferred != null &&
        allowed.contains(preferred) &&
        context.nodes.any(
          (node) => node.id == preferred && node.type == expectedType,
        )) {
      return preferred;
    }
    final selected = _ref.read(selectionProvider);
    return context.nodes
        .where(
          (node) =>
              selected.contains(node.id) &&
              allowed.contains(node.id) &&
              node.type == expectedType,
        )
        .map((node) => node.id)
        .firstOrNull;
  }

  Future<Map<String, Object?>> _submitMediaJob({
    required AgentCliReadyContext sessionContext,
    required AgentCliMediaJobRequest request,
  }) async {
    final current = await _resolveReadyContext();
    if (current != sessionContext) {
      throw const AgentCliModelException(
        'The approved target document is no longer active.',
      );
    }
    if (!_isBoundCanvasEditable(sessionContext)) {
      throw const AgentCliModelException(
        'Canvas permission or the approved target document changed.',
      );
    }
    final config = _ref.read(backendConfigProvider);
    final sourceNodeId = request.arguments['sourceNodeId'] as String?;
    final generatesReferenceImage =
        request.toolName == 'generate_3d' &&
        sourceNodeId == null &&
        agentCliThreeDProviderNeedsImage(config.threeDProvider);
    final providerBinding = resolveAgentCliProviderBinding(
      config,
      request.toolName,
      generatesReferenceImage: generatesReferenceImage,
    );
    if (providerBinding == null ||
        request.provider != providerBinding.provider ||
        request.model != providerBinding.model ||
        request.providerSettingsBinding !=
            providerBinding.settingsFingerprint) {
      throw const AgentCliModelException(
        'The media provider settings changed after terminal confirmation.',
      );
    }
    final currentNodes = _ref.read(documentNodesProvider);
    final sourceNode = sourceNodeId == null
        ? null
        : currentNodes.where((node) => node.id == sourceNodeId).firstOrNull;
    final source = sourceNode == null ? null : _imageSourceForNode(sourceNode);
    if ((request.toolName == 'edit_image' ||
            request.toolName == 'generate_video_from_image' ||
            request.toolName == 'generate_3d' && sourceNodeId != null) &&
        source == null) {
      throw const AgentCliModelException(
        'The approved image source is no longer available.',
      );
    }

    final capability = switch (request.toolName) {
      'generate_image' => AICapability.textToImage,
      'edit_image' => AICapability.imageToImage,
      'generate_video_from_image' => AICapability.imageToVideo,
      'generate_3d' =>
        source == null ? AICapability.textTo3D : AICapability.imageTo3D,
      _ => throw const AgentCliModelException('Unsupported media operation.'),
    };
    final outputMode = request.outputSemantics.toLowerCase() == 'replace'
        ? AIOutputMode.replace
        : AIOutputMode.insert;
    if (outputMode == AIOutputMode.replace) {
      final replacementNodeId = request.replacementNodeId;
      final expectedType = switch (request.toolName) {
        'generate_image' || 'edit_image' => NodeType.image,
        'generate_video_from_image' => NodeType.videoCard,
        'generate_3d' => NodeType.model3d,
        _ => null,
      };
      if (replacementNodeId == null ||
          expectedType == null ||
          !currentNodes.any(
            (node) => node.id == replacementNodeId && node.type == expectedType,
          )) {
        throw const AgentCliModelException(
          'The approved Replace target is no longer available.',
        );
      }
    }
    final notifier = _ref.read(aiCreativeEngineProvider.notifier);
    final job = await notifier.executeSequence(
      projectId: request.projectId,
      requestedCapability: capability,
      requestedPrompt: request.prompt,
      requestedOutputMode: outputMode,
      threeDProviderOverride: request.toolName == 'generate_3d'
          ? config.threeDProvider
          : null,
      sourceImageBase64: source?.base64,
      sourceImageUrl: source?.url,
      sourceImageArtifactReference: source?.artifactReference,
      sourceImageStoragePath: source?.storagePath,
      sourceImageMimeType: source?.mimeType,
      sourceImageByteLength: source?.byteLength,
      variantOfNodeId: request.replacementNodeId ?? sourceNodeId,
      canEditCanvas: () => _isBoundCanvasEditable(sessionContext),
      targetDocumentId: request.documentId,
      targetDocumentIsCurrent: () => _isBoundCanvasEditable(sessionContext),
      canSubmitApprovedJob: () async =>
          await _resolveReadyContext() == sessionContext &&
          _isBoundCanvasEditable(sessionContext),
      approvedProviderSettingsAreCurrent: () {
        final currentConfig = _ref.read(backendConfigProvider);
        final currentGeneratesReferenceImage =
            request.toolName == 'generate_3d' &&
            sourceNodeId == null &&
            agentCliThreeDProviderNeedsImage(currentConfig.threeDProvider);
        final currentProviderBinding = resolveAgentCliProviderBinding(
          currentConfig,
          request.toolName,
          generatesReferenceImage: currentGeneratesReferenceImage,
        );
        return currentProviderBinding?.provider == providerBinding.provider &&
            currentProviderBinding?.model == providerBinding.model &&
            currentProviderBinding?.settingsFingerprint ==
                providerBinding.settingsFingerprint;
      },
    );
    return {
      'ok': job.status == AIJobStatus.completed,
      'status': job.status.name,
      'jobId': job.id,
      'resultText': job.resultText,
      'placementStatus': job.provenance['agentCliPlacementStatus'],
    };
  }

  static _AgentCliImageSource? _imageSourceForNode(CanvasNode node) {
    final payload = node.payload;
    if (payload is ImagePayload) {
      var base64 = payload.url?.trim();
      String? url = base64;
      if (base64?.toLowerCase().startsWith('data:image/') == true) {
        url = null;
      } else {
        base64 = null;
      }
      final artifact = validImageArtifactReference(
        payload.imageArtifactReference,
      );
      final storage = durableAssetReference(payload.storagePath);
      if (base64 == null &&
          artifact == null &&
          storage == null &&
          url?.trim().isEmpty != false) {
        return null;
      }
      return _AgentCliImageSource(
        base64: base64,
        url: url,
        artifactReference: artifact,
        storagePath: storage,
        mimeType: payload.mimeType,
        byteLength: payload.byteLength,
      );
    }
    if (payload is LinkPayload && payload.mediaType == 'image') {
      final url = payload.imageUrl?.trim().isNotEmpty == true
          ? payload.imageUrl!.trim()
          : payload.url.trim();
      if (url.startsWith('https://') || url.startsWith('http://')) {
        return _AgentCliImageSource(url: url);
      }
    }
    return null;
  }

  static String _canvasActionLabel(AICanvasAction action) =>
      switch (action.type) {
        AICanvasActionType.generateDiagram => 'Create a diagram',
        AICanvasActionType.connectCanvasNodes => 'Connect canvas objects',
        AICanvasActionType.createCanvasObjects => 'Create canvas objects',
        AICanvasActionType.moveCanvasObjects => 'Move canvas objects',
        AICanvasActionType.updateCanvasText => 'Edit canvas text',
        AICanvasActionType.groupNodes => 'Group canvas objects',
        AICanvasActionType.deleteNodes => 'Delete canvas objects',
        AICanvasActionType.duplicateNodes => 'Duplicate canvas objects',
        AICanvasActionType.ungroupNodes => 'Ungroup canvas objects',
        AICanvasActionType.transformCanvasObjects => 'Transform canvas objects',
        AICanvasActionType.updateCanvasObjects => 'Update canvas objects',
        AICanvasActionType.reorderCanvasLayers => 'Reorder canvas layers',
        AICanvasActionType.updateCanvasConnectors => 'Edit canvas connectors',
        AICanvasActionType.deleteCanvasConnectors => 'Delete canvas connectors',
        AICanvasActionType.tidyNodes => 'Arrange canvas objects',
        AICanvasActionType.suggestTitle => 'Suggest a canvas title',
        AICanvasActionType.summarizeNotes => 'Summarize notes',
        AICanvasActionType.placeGeneratedOutput => 'Place generated output',
      };
}

final class _AgentCliCancellation {
  final Completer<void> _aborted = Completer<void>();
  bool isCancelled = false;
  Future<void> get aborted => _aborted.future;

  void cancel() {
    if (isCancelled) return;
    isCancelled = true;
    _aborted.complete();
  }
}

final class _AgentCliImageSource {
  final String? base64;
  final String? url;
  final String? artifactReference;
  final String? storagePath;
  final String? mimeType;
  final int? byteLength;

  const _AgentCliImageSource({
    this.base64,
    this.url,
    this.artifactReference,
    this.storagePath,
    this.mimeType,
    this.byteLength,
  });
}
