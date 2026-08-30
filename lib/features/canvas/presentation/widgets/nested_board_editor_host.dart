import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:uuid/uuid.dart';

import '../../../../app/theme.dart';
import '../../../../app/widgets/forui_primitives.dart';
import '../../../../domain/models/connector_edge.dart';
import '../../../../domain/models/node.dart';
import '../../../../domain/models/node_payload.dart';
import '../../../collaboration/state/collaboration_provider.dart';
import '../../../history/history_provider.dart';
import '../../../link_card/state/link_preview_controller.dart';
import '../../state/canvas_panel_preferences_provider.dart';
import '../../state/document_edges_provider.dart';
import '../../state/document_nodes_provider.dart';
import '../../state/selection_provider.dart';
import '../../state/tool_provider.dart';
import '../../state/viewport_provider.dart';
import 'canvas_editor_panel_controller.dart';
import 'canvas_editor_services.dart';
import 'canvas_editor_surface.dart';

class ImportedNestedDocument {
  final List<CanvasNode> nodes;
  final List<CanvasEdge> edges;

  const ImportedNestedDocument({required this.nodes, required this.edges});
}

class NestedDocumentCodec {
  static ImportedNestedDocument parse(
    String source, {
    Iterable<String> existingNodeIds = const [],
    Iterable<String> existingEdgeIds = const [],
  }) {
    final decoded = jsonDecode(source.trim());
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('The root value must be a JSON object.');
    }

    final rawNodes = decoded['nodes'] ?? decoded['subNodes'];
    final rawEdges = decoded['edges'] ?? decoded['subEdges'];
    if (rawNodes is! List<dynamic>) {
      throw const FormatException('JSON must contain a nodes array.');
    }
    if (rawEdges != null && rawEdges is! List<dynamic>) {
      throw const FormatException('The edges value must be an array.');
    }

    final usedNodeIds = existingNodeIds.toSet();
    final sourceIds = <String>{};
    final parsedNodes = <CanvasNode>[];
    for (final rawNode in rawNodes) {
      if (rawNode is! Map<String, dynamic>) {
        throw const FormatException('Every node must be a JSON object.');
      }
      final parsed = CanvasNode.fromJson(rawNode);
      if (!sourceIds.add(parsed.id)) {
        throw FormatException('Duplicate node ID: ${parsed.id}');
      }
      parsedNodes.add(parsed);
    }

    final nodeIdMap = <String, String>{};
    for (final node in parsedNodes) {
      final newId = _uniqueId(usedNodeIds);
      usedNodeIds.add(newId);
      nodeIdMap[node.id] = newId;
    }

    final importedNodes = parsedNodes.map((node) {
      final parentId = _remapOptionalId(
        node.parentId,
        nodeIdMap,
        sourceIds,
        'parentId',
      );
      final variantOfNodeId = _remapOptionalId(
        node.variantOfNodeId,
        nodeIdMap,
        sourceIds,
        'variantOfNodeId',
      );
      return node.copyWith(
        id: nodeIdMap[node.id],
        parentId: parentId,
        variantOfNodeId: variantOfNodeId,
        payload: _remapPayload(node.payload, nodeIdMap, sourceIds),
      );
    }).toList();

    final usedEdgeIds = existingEdgeIds.toSet();
    final importedEdges = <CanvasEdge>[];
    for (final rawEdge in (rawEdges as List<dynamic>? ?? const [])) {
      if (rawEdge is! Map<String, dynamic>) {
        throw const FormatException('Every edge must be a JSON object.');
      }
      final parsed = CanvasEdge.fromJson(rawEdge);
      final sourceId = _remapRequiredId(
        parsed.sourceNodeId,
        nodeIdMap,
        usedNodeIds,
        'sourceNodeId',
      );
      final targetId = _remapRequiredId(
        parsed.targetNodeId,
        nodeIdMap,
        usedNodeIds,
        'targetNodeId',
      );
      final edgeId = _uniqueId(usedEdgeIds);
      usedEdgeIds.add(edgeId);
      importedEdges.add(
        parsed.copyWith(
          id: edgeId,
          sourceNodeId: sourceId,
          targetNodeId: targetId,
        ),
      );
    }

    return ImportedNestedDocument(nodes: importedNodes, edges: importedEdges);
  }

  static NodePayload _remapPayload(
    NodePayload payload,
    Map<String, String> nodeIdMap,
    Set<String> sourceIds,
  ) {
    if (payload is! GroupPayload) return payload.clone();

    final childNodeIds = payload.childNodeIds.map((childId) {
      if (!sourceIds.contains(childId)) {
        throw FormatException(
          'childNodeIds references an unknown node: $childId',
        );
      }
      return nodeIdMap[childId]!;
    }).toList();
    return payload.copyWith(childNodeIds: childNodeIds);
  }

  static String? _remapOptionalId(
    String? sourceId,
    Map<String, String> nodeIdMap,
    Set<String> sourceIds,
    String field,
  ) {
    if (sourceId == null) return null;
    if (!sourceIds.contains(sourceId)) {
      throw FormatException('$field references an unknown node: $sourceId');
    }
    return nodeIdMap[sourceId];
  }

  static String _remapRequiredId(
    String sourceId,
    Map<String, String> nodeIdMap,
    Set<String> validIds,
    String field,
  ) {
    final remapped = nodeIdMap[sourceId];
    if (remapped != null) return remapped;
    if (validIds.contains(sourceId)) return sourceId;
    throw FormatException('$field references an unknown node: $sourceId');
  }

  static String _uniqueId(Set<String> used) {
    var id = const Uuid().v4();
    while (used.contains(id)) {
      id = const Uuid().v4();
    }
    return id;
  }
}

class NestedBoardEditorHost extends StatefulWidget {
  final CanvasNode node;
  final ValueChanged<CanvasNode> onSave;

  const NestedBoardEditorHost({
    required this.node,
    required this.onSave,
    super.key,
  });

  @override
  State<NestedBoardEditorHost> createState() => _NestedBoardEditorHostState();
}

class _NestedBoardEditorHostState extends State<NestedBoardEditorHost> {
  late final TextEditingController _titleController;
  late final TextEditingController _descriptionController;
  late final CanvasEditorPanelController _panelController;
  late NestedBoardPayload _payload;
  late final List<Override> _localOverrides;

  @override
  void initState() {
    super.initState();
    _payload = widget.node.payload is NestedBoardPayload
        ? (widget.node.payload as NestedBoardPayload).clone()
        : NestedBoardPayload();
    _titleController = TextEditingController(text: _payload.boardName);
    _descriptionController = TextEditingController(text: _payload.description);
    _panelController = CanvasEditorPanelController(
      initialShowLayers: true,
      initialShowInspector: true,
    );

    final initialNodes = _payload.subNodes
        .map((node) => node.copyWith(payload: node.payload.clone()))
        .toList();
    final initialEdges = _payload.subEdges
        .map((edge) => edge.copyWith())
        .toList();

    _localOverrides = [
      documentNodesProvider.overrideWith(
        (ref) => DocumentNodesNotifier(ref, initialNodes: initialNodes),
      ),
      documentEdgesProvider.overrideWith((ref) {
        final notifier = DocumentEdgesNotifier();
        notifier.setEdges(initialEdges);
        return notifier;
      }),
      selectionProvider.overrideWith((ref) => SelectionNotifier()),
      viewportProvider.overrideWith((ref) => ViewportNotifier()),
      activeToolProvider.overrideWith((ref) => ActiveToolNotifier()),
      activeBrushConfigProvider.overrideWith(
        (ref) => ActiveBrushConfigNotifier(),
      ),
      historyProvider.overrideWith((ref) => HistoryNotifier()),
      boardHistoryProvider.overrideWith((ref) => BoardHistoryNotifier()),
      nodeHistoryProvider.overrideWith((ref) => NodeHistoryNotifier()),
      commentsProvider.overrideWith((ref) => CommentsNotifier()),
      remoteCursorsProvider.overrideWith((ref) => RemoteCursorsNotifier()),
      linkPreviewControllerProvider.overrideWith(
        (ref) => LinkPreviewController(ref),
      ),
    ];
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _panelController.dispose();
    super.dispose();
  }

  String get _surfaceProjectId => _payload.subCanvasId.trim().isEmpty
      ? 'nested-${widget.node.id}'
      : _payload.subCanvasId;

  void _syncMetadata() {
    final boardName = _titleController.text.trim().isEmpty
        ? 'Nested Board'
        : _titleController.text.trim();
    _payload = _payload.copyWith(
      boardName: boardName,
      description: _descriptionController.text.trim(),
      childNodeCount: _payload.subNodes.length,
    );
    widget.onSave(widget.node.copyWith(name: boardName, payload: _payload));
    if (mounted) setState(() {});
  }

  void _syncChildDocument(List<CanvasNode> nodes, List<CanvasEdge> edges) {
    final clonedNodes = nodes
        .map((node) => node.copyWith(payload: node.payload.clone()))
        .toList();
    final clonedEdges = edges.map((edge) => edge.copyWith()).toList();
    _payload = _payload.copyWith(
      subNodes: clonedNodes,
      subEdges: clonedEdges,
      childNodeCount: clonedNodes.length,
    );
    widget.onSave(
      widget.node.copyWith(name: _payload.boardName, payload: _payload),
    );
  }

  void _close() => Navigator.of(context).pop();

  void _copyJson() {
    final json = const JsonEncoder.withIndent('  ').convert({
      'boardName': _payload.boardName,
      'description': _payload.description,
      'tags': _payload.tags,
      'nodes': _payload.subNodes.map((node) => node.toJson()).toList(),
      'edges': _payload.subEdges.map((edge) => edge.toJson()).toList(),
    });
    Clipboard.setData(ClipboardData(text: json));
    showUiToast(
      context,
      'Nested board JSON copied to clipboard.',
      variant: UiToastVariant.success,
    );
  }

  Future<void> _importJson(WidgetRef ref) => showUiDialog<void>(
    context: context,
    builder: (dialogContext) => _NestedJsonImportDialog(
      onCancel: () => Navigator.pop(dialogContext),
      onImport: (source) => _applyImportedJson(dialogContext, ref, source),
    ),
  );

  void _applyImportedJson(
    BuildContext dialogContext,
    WidgetRef ref,
    String source,
  ) {
    try {
      final decoded = jsonDecode(source.trim());
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('The root value must be a JSON object.');
      }

      final imported = NestedDocumentCodec.parse(
        source,
        existingNodeIds: _payload.subNodes.map((node) => node.id),
        existingEdgeIds: _payload.subEdges.map((edge) => edge.id),
      );
      _payload = _payload.copyWith(
        boardName: decoded['boardName'] as String? ?? _payload.boardName,
        description: decoded['description'] as String? ?? _payload.description,
        subNodes: [..._payload.subNodes, ...imported.nodes],
        subEdges: [..._payload.subEdges, ...imported.edges],
        tags: _readTags(decoded['tags']) ?? _payload.tags,
      );
      final currentNodes = ref.read(documentNodesProvider);
      final currentEdges = ref.read(documentEdgesProvider);
      ref.read(documentNodesProvider.notifier).setNodes([
        ...currentNodes,
        ...imported.nodes,
      ]);
      ref.read(documentEdgesProvider.notifier).setEdges([
        ...currentEdges,
        ...imported.edges,
      ]);
      _titleController.text = _payload.boardName;
      _descriptionController.text = _payload.description;
      widget.onSave(
        widget.node.copyWith(name: _payload.boardName, payload: _payload),
      );
      if (mounted) setState(() {});
      Navigator.pop(dialogContext);
      showUiToast(
        context,
        'Imported ${imported.nodes.length} items and ${imported.edges.length} edges.',
        variant: UiToastVariant.success,
      );
    } catch (error) {
      showUiToast(
        context,
        'Import failed: $error',
        variant: UiToastVariant.error,
      );
    }
  }

  List<String>? _readTags(Object? rawTags) {
    if (rawTags == null) return null;
    if (rawTags is! List<dynamic>) {
      throw const FormatException('The tags value must be an array.');
    }
    return rawTags
        .map((tag) {
          if (tag is! String) {
            throw const FormatException('Every tag must be a string.');
          }
          return tag.trim();
        })
        .where((tag) => tag.isNotEmpty)
        .toSet()
        .toList();
  }

  Future<void> _showBoardSettings() => showUiDialog<void>(
    context: context,
    builder: (dialogContext) => _NestedBoardSettingsDialog(
      initialTags: _payload.tags,
      onSave: (tags) {
        _payload = _payload.copyWith(tags: tags);
        widget.onSave(
          widget.node.copyWith(name: _payload.boardName, payload: _payload),
        );
        if (mounted) setState(() {});
        Navigator.pop(dialogContext);
      },
    ),
  );

  @override
  Widget build(BuildContext context) => ProviderScope(
    overrides: _localOverrides,
    child: _NestedBoardEditorContent(
      payload: _payload,
      titleController: _titleController,
      panelController: _panelController,
      surfaceProjectId: _surfaceProjectId,
      onMetadataChanged: _syncMetadata,
      onChildDocumentChanged: _syncChildDocument,
      onClose: _close,
      onImport: _importJson,
      onCopy: _copyJson,
      onSettings: _showBoardSettings,
    ),
  );
}

class _NestedJsonImportDialog extends StatefulWidget {
  final VoidCallback onCancel;
  final ValueChanged<String> onImport;

  const _NestedJsonImportDialog({
    required this.onCancel,
    required this.onImport,
  });

  @override
  State<_NestedJsonImportDialog> createState() =>
      _NestedJsonImportDialogState();
}

class _NestedJsonImportDialogState extends State<_NestedJsonImportDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FDialog(
    builder: (context, style) => SizedBox(
      width: 520,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Import Sub-Board JSON', style: style.titleTextStyle),
          const SizedBox(height: 12),
          UiTextField(
            controller: _controller,
            minLines: 8,
            maxLines: 8,
            hint: 'Paste Canvas / Nested Board JSON here...',
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              UiButton(
                onPressed: widget.onCancel,
                variant: FButtonVariant.ghost,
                child: const Text('Cancel'),
              ),
              const SizedBox(width: 8),
              UiButton(
                onPressed: () => widget.onImport(_controller.text),
                child: const Text('Import'),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

class _NestedBoardSettingsDialog extends StatefulWidget {
  final List<String> initialTags;
  final ValueChanged<List<String>> onSave;

  const _NestedBoardSettingsDialog({
    required this.initialTags,
    required this.onSave,
  });

  @override
  State<_NestedBoardSettingsDialog> createState() =>
      _NestedBoardSettingsDialogState();
}

class _NestedBoardSettingsDialogState
    extends State<_NestedBoardSettingsDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialTags.join(', '));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _save() {
    final tags = _controller.text
        .split(',')
        .map((tag) => tag.trim())
        .where((tag) => tag.isNotEmpty)
        .toSet()
        .toList();
    widget.onSave(tags);
  }

  @override
  Widget build(BuildContext context) => FDialog(
    builder: (context, style) => SizedBox(
      width: 420,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Nested Board Settings', style: style.titleTextStyle),
          const SizedBox(height: 12),
          UiTextField(
            controller: _controller,
            label: 'Tags',
            hint: 'Design, Sprint, Product',
          ),
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerRight,
            child: UiButton(
              onPressed: _save,
              child: const Text('Save Settings'),
            ),
          ),
        ],
      ),
    ),
  );
}

class _NestedBoardEditorContent extends ConsumerStatefulWidget {
  final NestedBoardPayload payload;
  final TextEditingController titleController;
  final CanvasEditorPanelController panelController;
  final String surfaceProjectId;
  final VoidCallback onMetadataChanged;
  final void Function(List<CanvasNode>, List<CanvasEdge>)
  onChildDocumentChanged;
  final VoidCallback onClose;
  final Future<void> Function(WidgetRef) onImport;
  final VoidCallback onCopy;
  final VoidCallback onSettings;

  const _NestedBoardEditorContent({
    required this.payload,
    required this.titleController,
    required this.panelController,
    required this.surfaceProjectId,
    required this.onMetadataChanged,
    required this.onChildDocumentChanged,
    required this.onClose,
    required this.onImport,
    required this.onCopy,
    required this.onSettings,
  });

  @override
  ConsumerState<_NestedBoardEditorContent> createState() =>
      _NestedBoardEditorContentState();
}

class _NestedBoardEditorContentState
    extends ConsumerState<_NestedBoardEditorContent> {
  ProviderSubscription<List<CanvasNode>>? _nodesSubscription;
  ProviderSubscription<List<CanvasEdge>>? _edgesSubscription;

  @override
  void initState() {
    super.initState();
    widget.panelController.addListener(_onPanelControllerChanged);
    _nodesSubscription = ref.listenManual<List<CanvasNode>>(
      documentNodesProvider,
      (_, nodes) => _emitDocument(nodes, ref.read(documentEdgesProvider)),
    );
    _edgesSubscription = ref.listenManual<List<CanvasEdge>>(
      documentEdgesProvider,
      (_, edges) => _emitDocument(ref.read(documentNodesProvider), edges),
    );
  }

  @override
  void dispose() {
    widget.panelController.removeListener(_onPanelControllerChanged);
    _nodesSubscription?.close();
    _edgesSubscription?.close();
    super.dispose();
  }

  void _onPanelControllerChanged() {
    if (mounted) setState(() {});
  }

  void _emitDocument(List<CanvasNode> nodes, List<CanvasEdge> edges) {
    widget.onChildDocumentChanged(nodes, edges);
  }

  Widget _buildTopBar(BuildContext context) {
    final tokens = context.theme.appTokens;
    final panelPreferences = ref.watch(canvasPanelPreferencesProvider);
    return UiSurface(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      color: tokens.panel,
      borderRadius: BorderRadius.zero,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final titleWidth = constraints.maxWidth < 480
              ? (constraints.maxWidth - 20).clamp(180.0, 280.0)
              : 280.0;
          return Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              UiIconButton(
                icon: Icons.arrow_back,
                tooltip: 'Return to Main Canvas',
                onPressed: widget.onClose,
              ),
              SizedBox(
                width: titleWidth,
                child: Semantics(
                  textField: true,
                  label: 'Nested board title',
                  child: UiTextField(
                    controller: widget.titleController,
                    label: 'Board title',
                    hint: 'Board name',
                    onChanged: (_) => widget.onMetadataChanged(),
                  ),
                ),
              ),
              if (panelPreferences.showLayersButton)
                UiIconButton(
                  key: const ValueKey('nested-toggle-object-tree'),
                  icon: Icons.layers_outlined,
                  tooltip: widget.panelController.showLayers
                      ? 'Hide Object Tree'
                      : 'Show Object Tree',
                  selected: widget.panelController.showLayers,
                  onPressed: widget.panelController.toggleLayers,
                ),
              if (panelPreferences.showInspectorButton)
                UiIconButton(
                  key: const ValueKey('nested-toggle-inspector'),
                  icon: Icons.tune_outlined,
                  tooltip: widget.panelController.showInspector
                      ? 'Hide Inspector'
                      : 'Show Inspector',
                  selected: widget.panelController.showInspector,
                  onPressed: widget.panelController.toggleInspector,
                ),
              UiButton(
                onPressed: widget.onSettings,
                variant: FButtonVariant.outline,
                size: FButtonSizeVariant.sm,
                prefix: const Icon(Icons.tune, size: 14),
                child: Text('Tags (${widget.payload.tags.length})'),
              ),
              UiButton(
                onPressed: () => widget.onImport(ref),
                variant: FButtonVariant.outline,
                size: FButtonSizeVariant.sm,
                prefix: const Icon(Icons.download_rounded, size: 14),
                child: const Text('Import JSON'),
              ),
              UiButton(
                onPressed: widget.onCopy,
                variant: FButtonVariant.outline,
                size: FButtonSizeVariant.sm,
                prefix: const Icon(Icons.copy_rounded, size: 14),
                child: const Text('Copy JSON'),
              ),
              UiButton(
                onPressed: widget.onClose,
                size: FButtonSizeVariant.sm,
                prefix: const Icon(Icons.check, size: 14),
                child: const Text('Save & Close'),
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Column(
      children: [
        _buildTopBar(context),
        Expanded(
          child: CanvasEditorSurface(
            projectId: widget.surfaceProjectId,
            projectName: widget.payload.boardName,
            services: CanvasEditorServices.embedded,
            panelController: widget.panelController,
          ),
        ),
      ],
    ),
  );
}
