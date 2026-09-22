import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/forui_primitives.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/domain/models/model3d_payload.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/component_payload.dart';
import '../../state/document_nodes_provider.dart';
import '../../state/selection_provider.dart';
import '../../state/viewport_provider.dart';

class LayersPanel extends ConsumerStatefulWidget {
  final bool readOnly;
  final double width;

  const LayersPanel({super.key, this.readOnly = false, this.width = 250});

  @override
  ConsumerState<LayersPanel> createState() => _LayersPanelState();
}

class _LayersPanelState extends ConsumerState<LayersPanel> {
  final Set<String> _collapsedIds = {};
  final TextEditingController _filterController = TextEditingController();
  String _filterQuery = '';

  @override
  void dispose() {
    _filterController.dispose();
    super.dispose();
  }

  void _clearFilter() {
    _filterController.clear();
    setState(() => _filterQuery = '');
  }

  Set<String> _visibleNodeIds(
    List<CanvasNode> nodes,
    Map<String, CanvasNode> byId,
  ) {
    final query = _filterQuery.trim().toLowerCase();
    if (query.isEmpty) return byId.keys.toSet();

    final childrenById = <String, List<CanvasNode>>{};
    for (final node in nodes) {
      final parentId = node.parentId;
      if (parentId != null && byId.containsKey(parentId)) {
        childrenById.putIfAbsent(parentId, () => []).add(node);
      }
    }

    final visible = <String>{};
    bool includeNode(CanvasNode node, Set<String> path) {
      if (!path.add(node.id)) return false;
      final matches = _nodeSearchText(node).contains(query);
      final descendantMatches = (childrenById[node.id] ?? const <CanvasNode>[])
          .any((child) => includeNode(child, path));
      path.remove(node.id);
      if (matches || descendantMatches) visible.add(node.id);
      return matches || descendantMatches;
    }

    for (final node in nodes) {
      includeNode(node, <String>{});
    }
    return visible;
  }

  void _selectNode(CanvasNode node) {
    ref.read(selectionProvider.notifier).select(node.id);
  }

  void _focusNode(CanvasNode node) {
    _selectNode(node);
    final viewportSize = MediaQuery.sizeOf(context);
    final canvasSize = Size(
      (viewportSize.width - 250).clamp(1.0, viewportSize.width),
      viewportSize.height,
    );
    ref
        .read(viewportProvider.notifier)
        .panToNodeCenter(node.bounds, canvasSize);
  }

  @override
  Widget build(BuildContext context) {
    final nodes = ref.watch(documentNodesProvider);
    final selectedIds = ref.watch(selectionProvider);
    final tokens = context.theme.appTokens;

    final byId = {for (final n in nodes) n.id: n};
    final visibleNodeIds = _visibleNodeIds(nodes, byId);
    final childrenById = <String, List<CanvasNode>>{};
    for (final n in nodes) {
      if (!visibleNodeIds.contains(n.id)) continue;
      final p = n.parentId;
      if (p == null || !visibleNodeIds.contains(p)) continue;
      childrenById.putIfAbsent(p, () => []).add(n);
    }
    for (final list in childrenById.values) {
      list.sort((a, b) => b.zIndex.compareTo(a.zIndex));
    }

    final allRoots =
        nodes
            .where((n) => n.parentId == null || !byId.containsKey(n.parentId))
            .toList()
          ..sort((a, b) => b.zIndex.compareTo(a.zIndex));
    final roots = allRoots.where((n) => visibleNodeIds.contains(n.id)).toList();

    return Container(
      width: widget.width,
      decoration: BoxDecoration(
        color: tokens.panel,
        border: Border(
          right: BorderSide(color: tokens.panelBorder, width: 1.2),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: 14.0,
              vertical: 12.0,
            ),
            child: Row(
              children: [
                Icon(Icons.layers_outlined, color: tokens.accent, size: 16),
                const SizedBox(width: 8),
                const Expanded(child: UiSectionHeader(title: 'OBJECT TREE')),
              ],
            ),
          ),
          Divider(height: 1, color: tokens.panelBorder),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
            child: Row(
              children: [
                Expanded(
                  child: UiTextField(
                    key: const Key('layers-filter-field'),
                    controller: _filterController,
                    hint: 'Filter layers...',
                    onChanged: (value) => setState(() => _filterQuery = value),
                  ),
                ),
                if (_filterQuery.trim().isNotEmpty)
                  UiIconButton(
                    icon: Icons.clear,
                    tooltip: 'Clear layer filter',
                    onPressed: _clearFilter,
                  ),
              ],
            ),
          ),
          Divider(height: 1, color: tokens.panelBorder),
          Expanded(
            child: roots.isEmpty
                ? Center(
                    child: Text(
                      _filterQuery.trim().isEmpty
                          ? 'No elements on canvas'
                          : 'No matching elements',
                      style: TextStyle(color: tokens.textMuted, fontSize: 12),
                    ),
                  )
                : (widget.readOnly || _filterQuery.trim().isNotEmpty
                      ? ListView.builder(
                          itemCount: roots.length,
                          itemBuilder: (context, index) => _rootItem(
                            roots[index],
                            childrenById,
                            selectedIds,
                            index: index,
                            rootIndex: null,
                            rootCount: 0,
                          ),
                        )
                      : ReorderableListView.builder(
                          buildDefaultDragHandles: false,
                          itemCount: roots.length,
                          onReorderItem: (oldIndex, newIndex) {
                            ref
                                .read(documentNodesProvider.notifier)
                                .reorderRootNodes(oldIndex, newIndex);
                          },
                          itemBuilder: (context, index) => _rootItem(
                            roots[index],
                            childrenById,
                            selectedIds,
                            index: index,
                            rootIndex: index,
                            rootCount: roots.length,
                          ),
                        )),
          ),
        ],
      ),
    );
  }

  Widget _rootItem(
    CanvasNode node,
    Map<String, List<CanvasNode>> childrenById,
    Set<String> selectedIds, {
    required int index,
    required int? rootIndex,
    required int rootCount,
  }) {
    return KeyedSubtree(
      key: ValueKey(node.id),
      child: _buildNodeRow(
        node,
        childrenById,
        selectedIds,
        0,
        index: index,
        reorderIndex: rootIndex,
        reorderCount: rootCount,
      ),
    );
  }

  Widget _buildNodeRow(
    CanvasNode node,
    Map<String, List<CanvasNode>> childrenById,
    Set<String> selectedIds,
    int depth, {
    int index = 0,
    int? reorderIndex,
    int reorderCount = 0,
  }) {
    final tokens = context.theme.appTokens;
    final children = childrenById[node.id] ?? const <CanvasNode>[];
    final hasChildren = children.isNotEmpty;
    final isCollapsed = _collapsedIds.contains(node.id);
    final showChildren =
        hasChildren && (!isCollapsed || _filterQuery.trim().isNotEmpty);
    final isSelected = selectedIds.contains(node.id);
    final pinCount = node.pins.isNotEmpty
        ? node.pins.length
        : (node.type == NodeType.annotatedImage
              ? (node.payload as AnnotatedImagePayload).pins.length
              : 0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.only(
            left: depth * 14.0,
            right: 4,
            top: 1,
            bottom: 1,
          ),
          child: UiSurface(
            padding: const EdgeInsets.symmetric(horizontal: 6.0, vertical: 5.0),
            color: isSelected ? tokens.accentSoft : Colors.transparent,
            borderRadius: BorderRadius.circular(4),
            bordered: isSelected,
            child: Row(
              children: [
                if (reorderIndex != null)
                  ReorderableDragStartListener(
                    index: reorderIndex,
                    child: Padding(
                      padding: const EdgeInsets.only(right: 6.0),
                      child: Icon(
                        Icons.drag_handle,
                        size: 14,
                        color: tokens.textMuted,
                      ),
                    ),
                  ),
                if (hasChildren)
                  UiIconButton(
                    icon: isCollapsed ? Icons.chevron_right : Icons.expand_more,
                    tooltip: isCollapsed ? 'Expand layer' : 'Collapse layer',
                    size: FButtonSizeVariant.sm,
                    onPressed: () => setState(() {
                      if (isCollapsed) {
                        _collapsedIds.remove(node.id);
                      } else {
                        _collapsedIds.add(node.id);
                      }
                    }),
                  )
                else
                  Icon(
                    _getNodeIcon(node.type.name),
                    size: 15,
                    color: isSelected ? tokens.accent : tokens.textMuted,
                  ),
                const SizedBox(width: 6),
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _selectNode(node),
                    onDoubleTap: () => _focusNode(node),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            _nodeLabel(node),
                            semanticsLabel:
                                '${_nodeLabel(node)} (${_typeLabel(node.type)})',
                            style: TextStyle(
                              color: isSelected
                                  ? tokens.text
                                  : tokens.textMuted,
                              fontSize: 11,
                              fontWeight: isSelected
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                              letterSpacing: 0.8,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (pinCount > 0)
                          Padding(
                            padding: const EdgeInsets.only(right: 4),
                            child: Text(
                              '📌 $pinCount',
                              style: TextStyle(
                                color: tokens.warning,
                                fontSize: 9,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                UiIconButton(
                  icon: Icons.center_focus_strong,
                  tooltip: 'Focus on canvas',
                  size: FButtonSizeVariant.sm,
                  onPressed: () => _focusNode(node),
                ),
                if (reorderIndex != null) ...[
                  UiIconButton(
                    icon: Icons.keyboard_arrow_up,
                    tooltip: 'Move Up (Bring Forward)',
                    size: FButtonSizeVariant.sm,
                    onPressed: reorderIndex > 0
                        ? () => ref
                              .read(documentNodesProvider.notifier)
                              .reorderRootNodes(reorderIndex, reorderIndex - 1)
                        : null,
                  ),
                  UiIconButton(
                    icon: Icons.keyboard_arrow_down,
                    tooltip: 'Move Down (Send Backward)',
                    size: FButtonSizeVariant.sm,
                    onPressed: reorderIndex < reorderCount - 1
                        ? () => ref
                              .read(documentNodesProvider.notifier)
                              .reorderRootNodes(reorderIndex, reorderIndex + 1)
                        : null,
                  ),
                ],
                if (!widget.readOnly)
                  UiMenuButton<String>(
                    tooltip: 'Object actions',
                    icon: Icons.more_horiz,
                    items: [
                      UiMenuAction(
                        value: 'visibility',
                        icon: node.visible
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                        label: node.visible ? 'Hide' : 'Show',
                        selected: node.visible,
                      ),
                      UiMenuAction(
                        value: 'lock',
                        icon: node.locked
                            ? Icons.lock
                            : Icons.lock_open_outlined,
                        label: node.locked ? 'Unlock' : 'Lock',
                        selected: node.locked,
                      ),
                      const UiMenuAction(
                        value: 'delete',
                        icon: Icons.delete_outline,
                        label: 'Delete',
                        destructive: true,
                      ),
                    ],
                    onSelected: (action) =>
                        _performAction(action, node, selectedIds),
                  ),
              ],
            ),
          ),
        ),
        if (showChildren)
          ...children.map(
            (child) =>
                _buildNodeRow(child, childrenById, selectedIds, depth + 1),
          ),
      ],
    );
  }

  void _performAction(String action, CanvasNode node, Set<String> selectedIds) {
    if (widget.readOnly) return;
    final notifier = ref.read(documentNodesProvider.notifier);
    if (action == 'visibility') {
      notifier.updateNode(node.copyWith(visible: !node.visible));
    } else if (action == 'lock') {
      notifier.updateNode(node.copyWith(locked: !node.locked));
    } else if (action == 'delete') {
      notifier.deleteNodes([node.id]);
      if (selectedIds.contains(node.id)) {
        ref.read(selectionProvider.notifier).toggle(node.id);
      }
    }
  }

  String _nodeLabel(CanvasNode node) {
    final explicit = node.name?.trim();
    if (explicit != null && explicit.isNotEmpty) return explicit;
    final payload = node.payload;
    String? value;
    if (payload is TextPayload) {
      value = payload.text;
    } else if (payload is StickyNotePayload) {
      value = payload.text;
    } else if (payload is ShapePayload) {
      value = payload.label;
    } else if (payload is FramePayload) {
      value = payload.name;
    } else if (payload is GroupPayload) {
      value = payload.name;
    } else if (payload is ComponentPayload) {
      value = payload.componentName;
    } else if (payload is FilePayload) {
      value = payload.fileName;
    } else if (payload is Model3DPayload) {
      value = payload.displayName;
    } else if (payload is DocumentPayload) {
      value = payload.title;
    } else if (payload is EmbedPayload) {
      value = payload.title?.trim().isNotEmpty == true
          ? payload.title
          : payload.provider;
    } else if (payload is LinkPayload) {
      value = payload.title;
    } else if (payload is VideoPayload) {
      value = payload.title;
    } else if (payload is AudioPayload) {
      value = payload.trackName;
    } else if (payload is MapPayload) {
      value = payload.locationTitle;
    } else if (payload is ColumnPayload) {
      value = payload.headerTitle;
    } else if (payload is NestedBoardPayload) {
      value = payload.boardName;
    } else if (payload is TablePayload) {
      value = payload.name;
    } else if (payload is TodoListPayload) {
      value = payload.title;
    } else if (payload is DrawingPaperPayload) {
      value = payload.presetName;
    }
    final trimmed = value?.trim();
    return trimmed == null || trimmed.isEmpty
        ? _typeLabel(node.type)
        : trimmed.split('\n').first;
  }

  String _nodeSearchText(CanvasNode node) =>
      '${_nodeLabel(node)} ${_typeLabel(node.type)}'.toLowerCase();

  String _typeLabel(NodeType type) {
    if (type == NodeType.model3d) return '3D Model';
    final spaced = type.name.replaceAllMapped(
      RegExp(r'([a-z])([A-Z])'),
      (match) => '${match.group(1)} ${match.group(2)}',
    );
    return spaced
        .split(' ')
        .map(
          (part) => part.isEmpty
              ? part
              : '${part[0].toUpperCase()}${part.substring(1)}',
        )
        .join(' ');
  }

  IconData _getNodeIcon(String type) {
    switch (type) {
      case 'rectangle':
        return Icons.crop_square;
      case 'ellipse':
        return Icons.circle_outlined;
      case 'diamond':
        return Icons.change_history;
      case 'cylinder':
        return Icons.storage_outlined;
      case 'parallelogram':
        return Icons.view_sidebar_outlined;
      case 'line':
        return Icons.horizontal_rule;
      case 'arrow':
        return Icons.arrow_right_alt;
      case 'stickyNote':
        return Icons.sticky_note_2_outlined;
      case 'text':
        return Icons.title;
      case 'frame':
        return Icons.crop_free;
      case 'image':
        return Icons.image_outlined;
      case 'vectorPath':
        return Icons.colorize;
      case 'component':
        return Icons.widgets_outlined;
      case 'group':
        return Icons.folder_outlined;
      case 'drawing':
        return Icons.draw_outlined;
      case 'drawingPaper':
        return Icons.description_outlined;
      case 'fileCard':
        return Icons.insert_drive_file_outlined;
      case 'model3d':
        return Icons.view_in_ar_outlined;
      case 'linkCard':
        return Icons.link;
      case 'videoCard':
        return Icons.video_library_outlined;
      case 'audioCard':
        return Icons.audiotrack_outlined;
      case 'mapCard':
        return Icons.map_outlined;
      case 'document':
        return Icons.article_outlined;
      case 'embed':
        return Icons.public;
      case 'sketchCard':
        return Icons.gesture;
      case 'annotatedImage':
        return Icons.image_search_outlined;
      case 'columnContainer':
        return Icons.view_column_outlined;
      case 'nestedBoard':
        return Icons.dashboard_outlined;
      case 'tableGrid':
        return Icons.table_chart_outlined;
      case 'todoList':
        return Icons.checklist;
      default:
        return Icons.layers;
    }
  }
}
