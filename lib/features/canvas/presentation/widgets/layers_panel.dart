import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:varian/app/responsive.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/component_payload.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/domain/models/model3d_payload.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import '../../domain/canvas_selection.dart';
import '../../state/canvas_selection_provider.dart';
import '../../state/document_nodes_provider.dart';
import '../../state/selection_provider.dart';
import '../../state/viewport_provider.dart';
import 'object_tree_branch_guide.dart';

enum _ObjectTreeCategoryFilter {
  all('All'),
  groups('Groups'),
  shapes('Shapes'),
  text('Text'),
  media('Media'),
  drawing('Drawing'),
  locked('Locked'),
  hidden('Hidden');

  final String label;
  const _ObjectTreeCategoryFilter(this.label);
}

class _LayerRenameDialog extends StatefulWidget {
  final String title;
  final String fieldLabel;
  final String initialValue;
  final String? hint;
  final String? description;

  const _LayerRenameDialog({
    required this.title,
    required this.fieldLabel,
    required this.initialValue,
    this.hint,
    this.description,
    super.key,
  });

  @override
  State<_LayerRenameDialog> createState() => _LayerRenameDialogState();
}

class _LayerRenameDialogState extends State<_LayerRenameDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => UiDialog(
    semanticsLabel: widget.title,
    constraints: AppResponsive.dialogConstraints(
      context,
      maxWidth: 460,
      maxHeight: 300,
    ),
    builder: (dialogContext, style) => Padding(
      padding: AppResponsive.dialogPadding(context),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.title, style: style.titleTextStyle),
          const SizedBox(height: AppSpacing.md),
          UiTextField(
            key: widget.description == null
                ? const ValueKey('rename-layer-field')
                : const ValueKey('bulk-rename-pattern'),
            controller: _controller,
            autofocus: true,
            label: widget.fieldLabel,
            hint: widget.hint,
            onSubmitted: (value) => Navigator.of(dialogContext).pop(value),
          ),
          if (widget.description != null) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(widget.description!, style: style.bodyTextStyle),
          ],
          const SizedBox(height: AppSpacing.md),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              UiButton(
                variant: UiButtonVariant.ghost,
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('Cancel'),
              ),
              UiButton(
                onPressed: () =>
                    Navigator.of(dialogContext).pop(_controller.text),
                child: Text(widget.description == null ? 'Save' : 'Apply'),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

class LayersPanel extends ConsumerStatefulWidget {
  final bool readOnly;
  final double width;
  final String projectId;
  final Widget? headerAction;

  const LayersPanel({
    super.key,
    this.readOnly = false,
    this.width = 250,
    this.projectId = 'default',
    this.headerAction,
  });

  @override
  ConsumerState<LayersPanel> createState() => _LayersPanelState();
}

class _LayersPanelState extends ConsumerState<LayersPanel> {
  final Set<String> _collapsedIds = {};
  final Map<String, FocusNode> _rowFocusNodes = {};
  final TextEditingController _filterController = TextEditingController();
  String _filterQuery = '';
  String? _hoveredNodeId;
  _ObjectTreeCategoryFilter _categoryFilter = _ObjectTreeCategoryFilter.all;
  ObjectTreeBranchStyle _branchStyle = ObjectTreeBranchStyle.path;

  bool get _hasActiveFilter =>
      _filterQuery.trim().isNotEmpty ||
      _categoryFilter != _ObjectTreeCategoryFilter.all;

  @override
  void dispose() {
    _filterController.dispose();
    for (final focusNode in _rowFocusNodes.values) {
      focusNode.dispose();
    }
    _rowFocusNodes.clear();
    super.dispose();
  }

  FocusNode _focusNodeFor(String id) =>
      _rowFocusNodes.putIfAbsent(id, () => FocusNode(debugLabel: 'layer-$id'));

  void _pruneStaleFocusNodes(Set<String> activeIds) {
    final staleIds = _rowFocusNodes.keys
        .where((id) => !activeIds.contains(id))
        .toList(growable: false);
    for (final id in staleIds) {
      _rowFocusNodes.remove(id)?.dispose();
    }
  }

  void _clearFilter() {
    _filterController.clear();
    setState(() {
      _filterQuery = '';
      _categoryFilter = _ObjectTreeCategoryFilter.all;
    });
  }

  String _templateChildLayerId(String componentId, int index, String childId) =>
      '$componentId::template-child::$index::$childId';

  bool _matchesCategoryFilter(
    CanvasNode node,
    _ObjectTreeCategoryFilter filter,
  ) {
    return switch (filter) {
      _ObjectTreeCategoryFilter.all => true,
      _ObjectTreeCategoryFilter.groups =>
        node.type == NodeType.group ||
            node.type == NodeType.frame ||
            node.type == NodeType.component ||
            node.type == NodeType.nestedBoard ||
            node.type == NodeType.columnContainer,
      _ObjectTreeCategoryFilter.shapes =>
        node.type == NodeType.rectangle ||
            node.type == NodeType.ellipse ||
            node.type == NodeType.diamond ||
            node.type == NodeType.cylinder ||
            node.type == NodeType.parallelogram ||
            node.type == NodeType.line ||
            node.type == NodeType.arrow ||
            node.type == NodeType.vectorPath,
      _ObjectTreeCategoryFilter.text =>
        node.type == NodeType.text ||
            node.type == NodeType.stickyNote ||
            node.type == NodeType.document ||
            node.type == NodeType.todoList ||
            node.type == NodeType.tableGrid,
      _ObjectTreeCategoryFilter.media =>
        node.type == NodeType.image ||
            node.type == NodeType.annotatedImage ||
            node.type == NodeType.videoCard ||
            node.type == NodeType.audioCard ||
            node.type == NodeType.model3d ||
            node.type == NodeType.fileCard ||
            node.type == NodeType.linkCard ||
            node.type == NodeType.embed ||
            node.type == NodeType.mapCard,
      _ObjectTreeCategoryFilter.drawing =>
        node.type == NodeType.drawing ||
            node.type == NodeType.drawingPaper ||
            node.type == NodeType.sketchCard,
      _ObjectTreeCategoryFilter.locked => node.locked,
      _ObjectTreeCategoryFilter.hidden => !node.visible,
    };
  }

  List<(_ObjectTreeCategoryFilter, int)> _availableCategoryFilters(
    List<CanvasNode> nodes,
  ) {
    final counts = <_ObjectTreeCategoryFilter, int>{};
    for (final filter in _ObjectTreeCategoryFilter.values) {
      if (filter == _ObjectTreeCategoryFilter.all) continue;
      final count = nodes
          .where((node) => _matchesCategoryFilter(node, filter))
          .length;
      if (count > 0 || _categoryFilter == filter) {
        counts[filter] = count;
      }
    }
    if (counts.length < 2 && _categoryFilter == _ObjectTreeCategoryFilter.all) {
      return const [];
    }
    return [
      (_ObjectTreeCategoryFilter.all, nodes.length),
      for (final entry in counts.entries) (entry.key, entry.value),
    ];
  }

  Set<String> _visibleNodeIds(
    List<CanvasNode> nodes,
    Map<String, CanvasNode> byId,
  ) {
    final query = _filterQuery.trim().toLowerCase();
    if (query.isEmpty && _categoryFilter == _ObjectTreeCategoryFilter.all) {
      return byId.keys.toSet();
    }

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
      final matchesText =
          query.isEmpty || _nodeSearchText(node).contains(query);
      final matchesCategory = _matchesCategoryFilter(node, _categoryFilter);
      final matches = matchesText && matchesCategory;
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

  Set<String> _computeSelectedBranchIds(
    List<CanvasNode> roots,
    Map<String, List<CanvasNode>> childrenById,
    Set<String> selectedIds,
    Map<String, String> templateOwnerByLayerId,
  ) {
    final activeIds = <String>{};
    bool visit(CanvasNode node, Set<String> path) {
      if (!path.add(node.id)) return false;
      final isSelected =
          selectedIds.contains(node.id) ||
          selectedIds.contains(templateOwnerByLayerId[node.id]);
      var anyDescendantActive = false;
      for (final child in childrenById[node.id] ?? const <CanvasNode>[]) {
        if (visit(child, path)) {
          anyDescendantActive = true;
        }
      }
      path.remove(node.id);
      if (isSelected || anyDescendantActive) {
        activeIds.add(node.id);
        return true;
      }
      return false;
    }

    for (final root in roots) {
      visit(root, <String>{});
    }
    return activeIds;
  }

  List<CanvasNode> _flattenedVisibleOrder(
    List<CanvasNode> roots,
    Map<String, List<CanvasNode>> childrenById,
  ) {
    final result = <CanvasNode>[];
    void visit(CanvasNode node, Set<String> path) {
      if (!path.add(node.id)) return;
      result.add(node);
      final children = childrenById[node.id] ?? const <CanvasNode>[];
      final showChildren =
          children.isNotEmpty &&
          (!_collapsedIds.contains(node.id) || _hasActiveFilter);
      if (showChildren) {
        for (final child in children) {
          visit(child, path);
        }
      }
      path.remove(node.id);
    }

    for (final root in roots) {
      visit(root, <String>{});
    }
    return result;
  }

  void _selectLayerNode(
    CanvasNode node,
    Map<String, String> templateOwnerByLayerId,
  ) {
    final selectedId = templateOwnerByLayerId[node.id] ?? node.id;
    ref.read(selectionProvider.notifier).select(selectedId);
  }

  void _focusNode(CanvasNode node, Map<String, String> templateOwnerByLayerId) {
    final ownerId = templateOwnerByLayerId[node.id];
    final owner = ownerId == null
        ? null
        : ref
              .read(documentNodesProvider)
              .where((candidate) => candidate.id == ownerId)
              .firstOrNull;
    _selectLayerNode(node, templateOwnerByLayerId);
    final viewportSize = MediaQuery.sizeOf(context);
    final canvasSize = Size(
      (viewportSize.width - 250).clamp(1.0, viewportSize.width),
      viewportSize.height,
    );
    final focusBounds = owner == null
        ? node.bounds
        : Rect.fromLTWH(
            owner.x + node.x,
            owner.y + node.y,
            node.width,
            node.height,
          );
    ref
        .read(viewportProvider.notifier)
        .panToNodeCenter(focusBounds, canvasSize);
  }

  @override
  Widget build(BuildContext context) {
    final nodes = ref.watch(documentNodesProvider);
    final selectedIds = ref.watch(selectionProvider);
    final selectionPreferences = ref.watch(
      canvasSelectionPreferencesProvider(widget.projectId),
    );
    final tokens = context.appTokens;
    final colorScheme = shadcn.Theme.of(context).colorScheme;
    final textScale = MediaQuery.textScalerOf(context).scale(1);

    final displayNodes = nodes
        .where(
          (node) =>
              (selectionPreferences.showHidden ||
              node.visible ||
              selectedIds.contains(node.id) ||
              _categoryFilter == _ObjectTreeCategoryFilter.hidden),
        )
        .toList(growable: false);
    final treeNodes = <CanvasNode>[...displayNodes];
    final templateOwnerByLayerId = <String, String>{};
    for (final component in displayNodes) {
      final payload = component.payload;
      if (component.type != NodeType.component ||
          payload is! ComponentPayload) {
        continue;
      }
      for (var index = 0; index < payload.templateChildren.length; index++) {
        final child = payload.templateChildren[index];
        if (!selectionPreferences.showHidden && !child.visible) continue;
        final layerId = _templateChildLayerId(component.id, index, child.id);
        templateOwnerByLayerId[layerId] = component.id;
        treeNodes.add(child.copyWith(id: layerId, parentId: component.id));
      }
    }
    final byId = {for (final n in treeNodes) n.id: n};
    _pruneStaleFocusNodes(byId.keys.toSet());

    final visibleNodeIds = _visibleNodeIds(treeNodes, byId);
    final childrenById = <String, List<CanvasNode>>{};
    for (final n in treeNodes) {
      if (!visibleNodeIds.contains(n.id)) continue;
      final p = n.parentId;
      if (p == null || !visibleNodeIds.contains(p)) continue;
      childrenById.putIfAbsent(p, () => []).add(n);
    }
    for (final list in childrenById.values) {
      list.sort((a, b) => b.zIndex.compareTo(a.zIndex));
    }

    final allRoots =
        displayNodes
            .where((n) => n.parentId == null || !byId.containsKey(n.parentId))
            .toList()
          ..sort((a, b) => b.zIndex.compareTo(a.zIndex));
    final roots = allRoots.where((n) => visibleNodeIds.contains(n.id)).toList();

    final expandableIds = childrenById.keys.toSet();
    final hasExpandableNodes = expandableIds.isNotEmpty;
    final allCollapsed =
        hasExpandableNodes && expandableIds.every(_collapsedIds.contains);
    final selectedBranchIds = _computeSelectedBranchIds(
      roots,
      childrenById,
      selectedIds,
      templateOwnerByLayerId,
    );
    final flattenedOrder = _flattenedVisibleOrder(roots, childrenById);
    final categoryFilters = textScale >= 1.5
        ? const <(_ObjectTreeCategoryFilter, int)>[]
        : _availableCategoryFilters(treeNodes);

    final countLabel = selectedIds.length > 1
        ? '${selectedIds.length} sel'
        : _hasActiveFilter
        ? '${visibleNodeIds.length}/${treeNodes.length}'
        : '${treeNodes.length}';

    return Container(
      width: widget.width,
      color: tokens.canvas,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.xxs,
            ),
            child: Row(
              children: [
                Icon(LucideIcons.layers, color: tokens.textMuted, size: 15),
                const SizedBox(width: AppSpacing.xs + AppSpacing.xxs),
                const Expanded(child: UiSectionHeader(title: 'OBJECT TREE')),
                if (treeNodes.isNotEmpty && textScale < 1.5)
                  Padding(
                    padding: const EdgeInsets.only(right: AppSpacing.xxs),
                    child: Container(
                      key: const Key('layers-count-badge'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.xs + AppSpacing.xxs,
                        vertical: AppSpacing.xxs,
                      ),
                      decoration: BoxDecoration(
                        color: selectedIds.length > 1
                            ? tokens.accent.withValues(alpha: 0.14)
                            : colorScheme.muted,
                        borderRadius: BorderRadius.circular(AppRadius.control),
                        border: Border.all(
                          color: selectedIds.length > 1
                              ? tokens.accent.withValues(alpha: 0.35)
                              : tokens.panelBorder,
                          width: AppBorder.thin,
                        ),
                      ),
                      child: Text(
                        countLabel,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: selectedIds.length > 1
                              ? tokens.accent
                              : tokens.textMuted,
                          fontWeight: FontWeight.w600,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ),
                if (hasExpandableNodes)
                  UiIconButton(
                    key: const Key('layers-expand-collapse-all'),
                    icon: allCollapsed
                        ? LucideIcons.chevronsUpDown
                        : LucideIcons.chevronsDownUp,
                    tooltip: allCollapsed
                        ? 'Expand all layers'
                        : 'Collapse all layers',
                    size: UiButtonSize.sm,
                    onPressed: () => setState(() {
                      if (allCollapsed) {
                        _collapsedIds.clear();
                      } else {
                        _collapsedIds.addAll(expandableIds);
                      }
                    }),
                  ),
                UiMenuButton<String>(
                  key: const Key('layers-selection-mode-menu'),
                  tooltip: 'Selection mode',
                  icon: LucideIcons.scan,
                  items: [
                    for (final mode in CanvasSelectionMode.values)
                      UiMenuAction<String>(
                        value: 'mode:${mode.name}',
                        icon: mode == CanvasSelectionMode.selectThrough
                            ? LucideIcons.layers
                            : mode == CanvasSelectionMode.deep
                            ? LucideIcons.gitBranch
                            : LucideIcons.pointer,
                        label: '${_selectionModeLabel(mode)} selection',
                        selected: mode == selectionPreferences.mode,
                      ),
                    UiMenuAction<String>(
                      value: 'branch:path',
                      icon: LucideIcons.gitBranch,
                      label: 'Tree lines: Connected',
                      selected: _branchStyle == ObjectTreeBranchStyle.path,
                    ),
                    UiMenuAction<String>(
                      value: 'branch:line',
                      icon: LucideIcons.alignLeft,
                      label: 'Tree lines: Vertical guides',
                      selected: _branchStyle == ObjectTreeBranchStyle.line,
                    ),
                    UiMenuAction<String>(
                      value: 'branch:none',
                      icon: LucideIcons.minus,
                      label: 'Tree lines: Hidden',
                      selected: _branchStyle == ObjectTreeBranchStyle.none,
                    ),
                    UiMenuAction<String>(
                      value: 'toggle_locked',
                      icon: LucideIcons.lock,
                      label: selectionPreferences.showLocked
                          ? 'Disable selecting locked objects'
                          : 'Allow selecting locked objects',
                      selected: selectionPreferences.showLocked,
                    ),
                    UiMenuAction<String>(
                      value: 'toggle_hidden',
                      icon: LucideIcons.eyeOff,
                      label: selectionPreferences.showHidden
                          ? 'Hide hidden layers'
                          : 'Show hidden layers',
                      selected: selectionPreferences.showHidden,
                    ),
                    if (hasExpandableNodes)
                      UiMenuAction<String>(
                        value: allCollapsed ? 'expand_all' : 'collapse_all',
                        icon: allCollapsed
                            ? LucideIcons.chevronsUpDown
                            : LucideIcons.chevronsDownUp,
                        label: allCollapsed
                            ? 'Expand all layers'
                            : 'Collapse all layers',
                      ),
                    if (selectionPreferences.isolateNodeId != null)
                      const UiMenuAction<String>(
                        value: 'clear_isolate',
                        icon: LucideIcons.copy,
                        label: 'Exit isolate mode',
                      ),
                  ],
                  onSelected: (value) {
                    final notifier = ref.read(
                      canvasSelectionPreferencesProvider(
                        widget.projectId,
                      ).notifier,
                    );
                    if (value.startsWith('mode:')) {
                      final modeName = value.substring(5);
                      final mode = CanvasSelectionMode.values.firstWhere(
                        (candidate) => candidate.name == modeName,
                      );
                      notifier.setMode(mode);
                    } else if (value.startsWith('branch:')) {
                      final styleName = value.substring(7);
                      final style = ObjectTreeBranchStyle.values.firstWhere(
                        (candidate) => candidate.name == styleName,
                      );
                      setState(() => _branchStyle = style);
                    } else if (value == 'toggle_locked') {
                      notifier.setShowLocked(!selectionPreferences.showLocked);
                    } else if (value == 'toggle_hidden') {
                      notifier.setShowHidden(!selectionPreferences.showHidden);
                    } else if (value == 'expand_all') {
                      setState(_collapsedIds.clear);
                    } else if (value == 'collapse_all') {
                      setState(() => _collapsedIds.addAll(expandableIds));
                    } else if (value == 'clear_isolate') {
                      notifier.clearIsolate();
                    }
                  },
                ),
                if (widget.headerAction case final headerAction?) ...[
                  const SizedBox(width: AppSpacing.xxs),
                  headerAction,
                ],
                if (!widget.readOnly && selectedIds.length > 1)
                  UiMenuButton<String>(
                    key: const Key('layers-bulk-actions-menu'),
                    tooltip: 'Selection actions',
                    icon: LucideIcons.squareCheck,
                    items: [
                      const UiMenuAction<String>(
                        value: 'rename',
                        icon: LucideIcons.pencil,
                        label: 'Rename selected',
                      ),
                      UiMenuAction<String>(
                        value: 'lock',
                        icon: LucideIcons.lock,
                        label:
                            displayNodes
                                .where((node) => selectedIds.contains(node.id))
                                .every((node) => node.locked)
                            ? 'Unlock selected'
                            : 'Lock selected',
                      ),
                      UiMenuAction<String>(
                        value: 'visibility',
                        icon: LucideIcons.eye,
                        label:
                            displayNodes
                                .where((node) => selectedIds.contains(node.id))
                                .every((node) => node.visible)
                            ? 'Hide selected'
                            : 'Show selected',
                      ),
                      for (final color in CanvasSelectionMath.layerColorPalette)
                        UiMenuAction<String>(
                          value: 'color:$color',
                          icon: LucideIcons.paintbrush,
                          label: 'Color ${_colorLabel(color)}',
                        ),
                      const UiMenuAction<String>(
                        value: 'color:none',
                        icon: LucideIcons.palette,
                        label: 'Clear selected colors',
                      ),
                      const UiMenuAction<String>(
                        value: 'delete',
                        icon: LucideIcons.trash2,
                        label: 'Delete selected',
                        destructive: true,
                      ),
                    ],
                    onSelected: (action) =>
                        _performBulkAction(action, selectedIds, displayNodes),
                  ),
                if (selectionPreferences.isolateNodeId != null)
                  UiIconButton(
                    icon: LucideIcons.copy,
                    tooltip: 'Exit isolate mode',
                    size: UiButtonSize.sm,
                    onPressed: ref
                        .read(
                          canvasSelectionPreferencesProvider(
                            widget.projectId,
                          ).notifier,
                        )
                        .clearIsolate,
                  ),
              ],
            ),
          ),
          Divider(height: AppBorder.thin, color: tokens.panelBorder),
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm,
              vertical: AppSpacing.sm,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: UiTextField(
                        key: const Key('layers-filter-field'),
                        controller: _filterController,
                        hint: 'Filter layers...',
                        prefix: Icon(
                          LucideIcons.search,
                          size: 15,
                          color: tokens.textMuted,
                        ),
                        clearable: true,
                        onChanged: (value) =>
                            setState(() => _filterQuery = value),
                      ),
                    ),
                    if (_filterQuery.trim().isNotEmpty)
                      UiIconButton(
                        icon: LucideIcons.x,
                        tooltip: 'Clear layer filter',
                        onPressed: _clearFilter,
                      ),
                  ],
                ),
                if (categoryFilters.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.sm),
                  SingleChildScrollView(
                    key: const Key('layers-category-filter-strip'),
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (var i = 0; i < categoryFilters.length; i++) ...[
                          if (i > 0) const SizedBox(width: AppSpacing.xs),
                          _buildCategoryChip(
                            context,
                            filter: categoryFilters[i].$1,
                            count: categoryFilters[i].$2,
                            selected: _categoryFilter == categoryFilters[i].$1,
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          Divider(height: AppBorder.thin, color: tokens.panelBorder),
          Expanded(
            child: roots.isEmpty
                ? _buildEmptyState(context)
                : (widget.readOnly || _hasActiveFilter
                      ? ListView.builder(
                          padding: const EdgeInsets.symmetric(
                            vertical: AppSpacing.xs,
                          ),
                          itemCount: roots.length,
                          itemBuilder: (context, index) => _rootItem(
                            roots[index],
                            childrenById,
                            selectedIds,
                            selectedBranchIds: selectedBranchIds,
                            flattenedOrder: flattenedOrder,
                            templateOwnerByLayerId: templateOwnerByLayerId,
                            index: index,
                            rootIndex: null,
                            rootCount: 0,
                          ),
                        )
                      : ReorderableListView.builder(
                          padding: const EdgeInsets.symmetric(
                            vertical: AppSpacing.xs,
                          ),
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
                            selectedBranchIds: selectedBranchIds,
                            flattenedOrder: flattenedOrder,
                            templateOwnerByLayerId: templateOwnerByLayerId,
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

  Widget _buildCategoryChip(
    BuildContext context, {
    required _ObjectTreeCategoryFilter filter,
    required int count,
    required bool selected,
  }) {
    final tokens = context.appTokens;
    final colorScheme = shadcn.Theme.of(context).colorScheme;
    final foreground = selected
        ? colorScheme.primaryForeground
        : tokens.textMuted;
    final background = selected ? colorScheme.primary : colorScheme.muted;
    final borderColor = selected ? colorScheme.primary : tokens.panelBorder;

    return Tooltip(
      message: 'Filter by ${filter.label}',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: ValueKey('layers-filter-chip-${filter.name}'),
          borderRadius: BorderRadius.circular(AppRadius.control),
          onTap: () => setState(() {
            _categoryFilter =
                selected && filter != _ObjectTreeCategoryFilter.all
                ? _ObjectTreeCategoryFilter.all
                : filter;
          }),
          child: AnimatedContainer(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : AppMotion.short,
            curve: AppMotion.smoothCurve,
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm,
              vertical: AppSpacing.xs,
            ),
            decoration: BoxDecoration(
              color: background,
              borderRadius: BorderRadius.circular(AppRadius.control),
              border: Border.all(color: borderColor, width: AppBorder.thin),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  filter.label,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: foreground,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                Text(
                  '$count',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: foreground.withValues(alpha: selected ? 0.85 : 0.7),
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context) {
    final tokens = context.appTokens;
    final colorScheme = shadcn.Theme.of(context).colorScheme;
    final isFiltered = _hasActiveFilter;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: colorScheme.muted,
                borderRadius: BorderRadius.circular(AppRadius.control),
                border: Border.all(
                  color: tokens.panelBorder,
                  width: AppBorder.thin,
                ),
              ),
              child: Icon(
                isFiltered ? LucideIcons.searchX : LucideIcons.layers,
                size: 16,
                color: tokens.textMuted,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              isFiltered ? 'No matching elements' : 'No elements on canvas',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: tokens.text,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              isFiltered
                  ? 'Try another search term or switch the category filter.'
                  : 'Add shapes, frames, or notes to organize them here.',
              textAlign: TextAlign.center,
              style: Theme.of(
                context,
              ).textTheme.labelSmall?.copyWith(color: tokens.textMuted),
            ),
            if (isFiltered) ...[
              const SizedBox(height: AppSpacing.md),
              UiButton(
                key: const Key('layers-reset-filters-button'),
                variant: UiButtonVariant.outline,
                size: UiButtonSize.sm,
                onPressed: _clearFilter,
                child: const Text('Reset filters'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _rootItem(
    CanvasNode node,
    Map<String, List<CanvasNode>> childrenById,
    Set<String> selectedIds, {
    required Set<String> selectedBranchIds,
    required List<CanvasNode> flattenedOrder,
    required Map<String, String> templateOwnerByLayerId,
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
        ancestorHasNextSibling: const [],
        ancestorIsActive: const [],
        isLastChild: index == rootCount - 1,
        selectedBranchIds: selectedBranchIds,
        flattenedOrder: flattenedOrder,
        templateOwnerByLayerId: templateOwnerByLayerId,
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
    required List<bool> ancestorHasNextSibling,
    required List<bool> ancestorIsActive,
    required bool isLastChild,
    required Set<String> selectedBranchIds,
    required List<CanvasNode> flattenedOrder,
    required Map<String, String> templateOwnerByLayerId,
    int index = 0,
    int? reorderIndex,
    int reorderCount = 0,
  }) {
    final tokens = context.appTokens;
    final colorScheme = shadcn.Theme.of(context).colorScheme;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final children = childrenById[node.id] ?? const <CanvasNode>[];
    final hasChildren = children.isNotEmpty;
    final isCollapsed = _collapsedIds.contains(node.id);
    final showChildren = hasChildren && (!isCollapsed || _hasActiveFilter);
    final isTemplateChild = templateOwnerByLayerId.containsKey(node.id);
    final isSelected =
        selectedIds.contains(node.id) ||
        selectedIds.contains(templateOwnerByLayerId[node.id]);
    final isActiveBranch = selectedBranchIds.contains(node.id);
    final isHovered = _hoveredNodeId == node.id;
    final isHidden = !node.visible;
    final pinCount = node.pins.isNotEmpty
        ? node.pins.length
        : (node.type == NodeType.annotatedImage
              ? (node.payload as AnnotatedImagePayload).pins.length
              : 0);
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    final isNarrowOrScaled = textScale >= 1.4;
    final rowFocusNode = _focusNodeFor(node.id);
    final indentWidth = widget.width < 280 ? 14.0 : 16.0;
    final subtleActionOpacity = (isHovered || isSelected) ? 1.0 : 0.62;

    final leadingControls = <Widget>[
      if (reorderIndex != null)
        ReorderableDragStartListener(
          index: reorderIndex,
          child: MouseRegion(
            cursor: SystemMouseCursors.grab,
            child: Tooltip(
              message: 'Drag to reorder',
              child: Padding(
                padding: const EdgeInsets.only(right: AppSpacing.xxs),
                child: Icon(
                  LucideIcons.gripVertical,
                  size: 13,
                  color: tokens.textMuted.withValues(
                    alpha: (isHovered || isSelected) ? 0.92 : 0.45,
                  ),
                ),
              ),
            ),
          ),
        ),
      if (hasChildren)
        UiIconButton(
          icon: LucideIcons.chevronRight,
          iconWidget: AnimatedRotation(
            turns: showChildren ? 0.25 : 0.0,
            duration: disableAnimations ? Duration.zero : AppMotion.short,
            curve: AppMotion.snappyCurve,
            child: Icon(
              LucideIcons.chevronRight,
              size: 14,
              color: isSelected ? tokens.text : tokens.textMuted,
            ),
          ),
          tooltip: isCollapsed ? 'Expand layer' : 'Collapse layer',
          size: UiButtonSize.sm,
          onPressed: () => setState(() {
            if (isCollapsed) {
              _collapsedIds.remove(node.id);
            } else {
              _collapsedIds.add(node.id);
            }
          }),
        ),
      Padding(
        padding: const EdgeInsets.only(
          left: AppSpacing.xxs,
          right: AppSpacing.xs,
        ),
        child: Icon(
          _getNodeIcon(node.type.name),
          size: 14,
          color: isSelected
              ? tokens.accent
              : tokens.textMuted.withValues(alpha: isHidden ? 0.48 : 0.92),
        ),
      ),
      if (node.layerColor != null) ...[
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(
            color: Color(node.layerColor!),
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: AppSpacing.xs),
      ],
    ];

    final selectionLabel = Expanded(
      child: Focus(
        key: ValueKey('layer-focus-${node.id}'),
        focusNode: rowFocusNode,
        onKeyEvent: (focusNode, event) {
          if (event is! KeyDownEvent) return KeyEventResult.ignored;
          final key = event.logicalKey;
          if (key == LogicalKeyboardKey.enter ||
              key == LogicalKeyboardKey.space) {
            _selectLayerNode(node, templateOwnerByLayerId);
            return KeyEventResult.handled;
          }
          if (HardwareKeyboard.instance.isAltPressed &&
              reorderIndex != null &&
              (key == LogicalKeyboardKey.arrowUp ||
                  key == LogicalKeyboardKey.arrowDown)) {
            if (key == LogicalKeyboardKey.arrowUp && reorderIndex > 0) {
              ref
                  .read(documentNodesProvider.notifier)
                  .reorderRootNodes(reorderIndex, reorderIndex - 1);
              return KeyEventResult.handled;
            }
            if (key == LogicalKeyboardKey.arrowDown &&
                reorderIndex < reorderCount - 1) {
              ref
                  .read(documentNodesProvider.notifier)
                  .reorderRootNodes(reorderIndex, reorderIndex + 1);
              return KeyEventResult.handled;
            }
          }
          if (key == LogicalKeyboardKey.arrowRight &&
              hasChildren &&
              isCollapsed) {
            setState(() => _collapsedIds.remove(node.id));
            return KeyEventResult.handled;
          }
          if (key == LogicalKeyboardKey.arrowLeft &&
              hasChildren &&
              !isCollapsed) {
            setState(() => _collapsedIds.add(node.id));
            return KeyEventResult.handled;
          }
          if (key == LogicalKeyboardKey.arrowDown ||
              key == LogicalKeyboardKey.arrowUp) {
            final currentIndex = flattenedOrder.indexWhere(
              (candidate) => candidate.id == node.id,
            );
            if (currentIndex == -1) return KeyEventResult.ignored;
            final nextIndex = key == LogicalKeyboardKey.arrowDown
                ? currentIndex + 1
                : currentIndex - 1;
            if (nextIndex >= 0 && nextIndex < flattenedOrder.length) {
              final targetNode = flattenedOrder[nextIndex];
              _focusNodeFor(targetNode.id).requestFocus();
              _selectLayerNode(targetNode, templateOwnerByLayerId);
              return KeyEventResult.handled;
            }
          }
          return KeyEventResult.ignored;
        },
        child: MergeSemantics(
          child: Semantics(
            button: true,
            selected: isSelected,
            focusable: true,
            child: UiPressable(
              key: ValueKey('layer-selection-${node.id}'),
              onTap: () => _selectLayerNode(node, templateOwnerByLayerId),
              onDoubleTap: () => _focusNode(node, templateOwnerByLayerId),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _nodeLabel(node),
                      maxLines: isNarrowOrScaled ? null : 1,
                      overflow: isNarrowOrScaled ? null : TextOverflow.ellipsis,
                      semanticsLabel: node.locked
                          ? '${_nodeLabel(node)} (${_typeLabel(node.type)}), locked'
                          : '${_nodeLabel(node)} (${_typeLabel(node.type)})',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: (isSelected ? tokens.text : tokens.textMuted)
                            .withValues(alpha: isHidden ? 0.55 : 1.0),
                        fontWeight: isSelected
                            ? FontWeight.w600
                            : FontWeight.w400,
                      ),
                    ),
                  ),
                  if (hasChildren && !isNarrowOrScaled)
                    Padding(
                      padding: const EdgeInsets.only(left: AppSpacing.xs),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? tokens.accent.withValues(alpha: 0.14)
                              : colorScheme.muted,
                          borderRadius: BorderRadius.circular(
                            AppRadius.control,
                          ),
                        ),
                        child: Text(
                          '${children.length}',
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                fontSize: 10.5,
                                color: isSelected
                                    ? tokens.accent
                                    : tokens.textMuted,
                                fontWeight: FontWeight.w600,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                        ),
                      ),
                    ),
                  if (isHidden)
                    Padding(
                      padding: const EdgeInsets.only(left: AppSpacing.xs),
                      child: Tooltip(
                        message: 'Hidden layer',
                        child: Icon(
                          LucideIcons.eyeOff,
                          size: 12,
                          color: tokens.textMuted,
                        ),
                      ),
                    ),
                  if (node.locked)
                    Padding(
                      padding: const EdgeInsets.only(
                        left: AppSpacing.xs,
                        right: AppSpacing.xs,
                      ),
                      child: Tooltip(
                        message: 'Locked layer',
                        child: Icon(
                          LucideIcons.lock,
                          size: 12,
                          color: tokens.warning,
                        ),
                      ),
                    ),
                  if (pinCount > 0)
                    Padding(
                      padding: const EdgeInsets.only(right: AppSpacing.xs),
                      child: Semantics(
                        label: '$pinCount pinned annotations',
                        child: ExcludeSemantics(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                LucideIcons.pin,
                                size: AppIconSize.small,
                                color: tokens.warning,
                              ),
                              const SizedBox(width: AppSpacing.xxs),
                              Text(
                                '$pinCount',
                                style: Theme.of(context).textTheme.labelSmall!
                                    .copyWith(
                                      color: tokens.warning,
                                      fontWeight: FontWeight.bold,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    final actionControls = <Widget>[
      if (!widget.readOnly && !isTemplateChild) ...[
        Opacity(
          opacity: isHidden ? 1.0 : subtleActionOpacity,
          child: UiIconButton(
            key: ValueKey('layer-quick-visibility-${node.id}'),
            icon: node.visible ? LucideIcons.eye : LucideIcons.eyeOff,
            tooltip: node.visible ? 'Hide layer' : 'Show layer',
            selected: isHidden,
            size: UiButtonSize.xs,
            onPressed: () => ref
                .read(documentNodesProvider.notifier)
                .updateNode(node.copyWith(visible: !node.visible)),
          ),
        ),
        Opacity(
          opacity: node.locked ? 1.0 : subtleActionOpacity,
          child: UiIconButton(
            key: ValueKey('layer-quick-lock-${node.id}'),
            icon: node.locked ? LucideIcons.lock : LucideIcons.lockOpen,
            iconWidget: node.locked
                ? Icon(LucideIcons.lock, size: 14, color: tokens.warning)
                : null,
            tooltip: node.locked ? 'Unlock layer' : 'Lock layer',
            selected: node.locked,
            size: UiButtonSize.xs,
            onPressed: () => ref
                .read(documentNodesProvider.notifier)
                .updateNode(node.copyWith(locked: !node.locked)),
          ),
        ),
      ],
      Opacity(
        opacity: subtleActionOpacity,
        child: UiIconButton(
          icon: LucideIcons.crosshair,
          tooltip: 'Focus on canvas',
          size: UiButtonSize.xs,
          onPressed: () => _focusNode(node, templateOwnerByLayerId),
        ),
      ),
      if (!widget.readOnly && !isTemplateChild)
        Opacity(
          opacity: subtleActionOpacity,
          child: UiMenuButton<String>(
            tooltip: 'Object actions',
            icon: LucideIcons.ellipsis,
            items: [
              UiMenuAction(
                value: 'visibility',
                icon: node.visible ? LucideIcons.eye : LucideIcons.eyeOff,
                label: node.visible ? 'Hide' : 'Show',
                selected: node.visible,
              ),
              UiMenuAction(
                value: 'lock',
                icon: node.locked ? LucideIcons.lock : LucideIcons.lockOpen,
                label: node.locked ? 'Unlock' : 'Lock',
                selected: node.locked,
              ),
              UiMenuAction(
                value: 'isolate',
                icon: LucideIcons.copy,
                label: 'Isolate this layer',
                selected:
                    ref
                        .read(
                          canvasSelectionPreferencesProvider(widget.projectId),
                        )
                        .isolateNodeId ==
                    node.id,
              ),
              const UiMenuAction(
                value: 'rename',
                icon: LucideIcons.pencil,
                label: 'Rename',
              ),
              if (reorderIndex != null && reorderIndex > 0)
                const UiMenuAction(
                  value: 'move_up',
                  icon: LucideIcons.arrowUp,
                  label: 'Move up',
                ),
              if (reorderIndex != null && reorderIndex < reorderCount - 1)
                const UiMenuAction(
                  value: 'move_down',
                  icon: LucideIcons.arrowDown,
                  label: 'Move down',
                ),
              const UiMenuAction(
                value: 'bring_front',
                icon: LucideIcons.arrowUpToLine,
                label: 'Bring to front',
              ),
              const UiMenuAction(
                value: 'send_back',
                icon: LucideIcons.arrowDownToLine,
                label: 'Send to back',
              ),
              if (node.type == NodeType.group)
                const UiMenuAction(
                  value: 'ungroup',
                  icon: LucideIcons.ungroup,
                  label: 'Ungroup',
                ),
              for (final color in CanvasSelectionMath.layerColorPalette)
                UiMenuAction(
                  value: 'color:$color',
                  icon: LucideIcons.circle,
                  label: 'Layer color',
                  suffix: Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: Color(color),
                      shape: BoxShape.circle,
                    ),
                  ),
                  selected: node.layerColor == color,
                ),
              if (node.layerColor != null)
                const UiMenuAction(
                  value: 'color:none',
                  icon: LucideIcons.palette,
                  label: 'Clear layer color',
                ),
              const UiMenuAction(
                value: 'delete',
                icon: LucideIcons.trash2,
                label: 'Delete',
                destructive: true,
              ),
            ],
            onSelected: (action) => _performAction(
              action,
              node,
              selectedIds,
              reorderIndex: reorderIndex,
              reorderCount: reorderCount,
            ),
          ),
        ),
    ];

    final nextAncestorHasSibling = <bool>[
      ...ancestorHasNextSibling,
      if (depth > 0) !isLastChild,
    ];
    final nextAncestorIsActive = <bool>[
      ...ancestorIsActive,
      if (depth > 0) isActiveBranch,
    ];

    final renderedGuideDepth = depth > ObjectTreeBranchGuide.maxRenderedDepth
        ? ObjectTreeBranchGuide.maxRenderedDepth
        : depth;
    final guideWidth = renderedGuideDepth * indentWidth;
    final showGuideOverlay =
        depth > 0 ||
        (showChildren &&
            _branchStyle == ObjectTreeBranchStyle.path &&
            depth < ObjectTreeBranchGuide.maxRenderedDepth);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MouseRegion(
          onEnter: (_) {
            if (_hoveredNodeId != node.id) {
              setState(() => _hoveredNodeId = node.id);
            }
          },
          onExit: (_) {
            if (_hoveredNodeId == node.id) {
              setState(() => _hoveredNodeId = null);
            }
          },
          child: Padding(
            padding: const EdgeInsets.only(
              left: AppSpacing.xs,
              right: AppSpacing.xs,
            ),
            child: Stack(
              children: [
                if (showGuideOverlay)
                  Positioned(
                    left: 0,
                    top: 0,
                    bottom: 0,
                    child: IgnorePointer(
                      child: ObjectTreeBranchGuide(
                        nodeId: node.id,
                        depth: depth,
                        style: _branchStyle,
                        ancestorHasNextSibling: ancestorHasNextSibling,
                        ancestorIsActive: ancestorIsActive,
                        isLastChild: isLastChild,
                        isActiveBranch: isActiveBranch,
                        hasVisibleChildren: showChildren,
                        indentWidth: indentWidth,
                      ),
                    ),
                  ),
                Padding(
                  padding: EdgeInsets.only(
                    left: guideWidth,
                    top: 1.5,
                    bottom: 1.5,
                  ),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(AppRadius.control),
                      border: isSelected
                          ? Border.all(
                              color: tokens.accent.withValues(alpha: 0.35),
                              width: AppBorder.thin,
                            )
                          : null,
                    ),
                    child: AppInteractiveRow(
                      selected: isSelected,
                      borderRadius: BorderRadius.circular(AppRadius.control),
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.xs + AppSpacing.xxs,
                        vertical: AppSpacing.xxs + 1,
                      ),
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final compactThreshold = hasChildren ? 340.0 : 300.0;
                          final compactLayout =
                              constraints.maxWidth < compactThreshold ||
                              isNarrowOrScaled;
                          if (compactLayout) {
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  children: [
                                    ...leadingControls,
                                    selectionLabel,
                                  ],
                                ),
                                if (actionControls.isNotEmpty)
                                  Align(
                                    alignment: Alignment.centerRight,
                                    child: Wrap(
                                      spacing: AppSpacing.xxs,
                                      children: actionControls,
                                    ),
                                  ),
                              ],
                            );
                          }
                          return Row(
                            children: [
                              ...leadingControls,
                              selectionLabel,
                              if (actionControls.isNotEmpty)
                                const SizedBox(width: AppSpacing.xxs),
                              ...actionControls,
                            ],
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (showChildren)
          for (var childIndex = 0; childIndex < children.length; childIndex++)
            _buildNodeRow(
              children[childIndex],
              childrenById,
              selectedIds,
              depth + 1,
              ancestorHasNextSibling: nextAncestorHasSibling,
              ancestorIsActive: nextAncestorIsActive,
              isLastChild: childIndex == children.length - 1,
              selectedBranchIds: selectedBranchIds,
              flattenedOrder: flattenedOrder,
              templateOwnerByLayerId: templateOwnerByLayerId,
              index: childIndex,
            ),
      ],
    );
  }

  void _performAction(
    String action,
    CanvasNode node,
    Set<String> selectedIds, {
    int? reorderIndex,
    int reorderCount = 0,
  }) {
    if (widget.readOnly) return;
    final notifier = ref.read(documentNodesProvider.notifier);
    if (action == 'visibility') {
      notifier.updateNode(node.copyWith(visible: !node.visible));
    } else if (action == 'lock') {
      notifier.updateNode(node.copyWith(locked: !node.locked));
    } else if (action == 'isolate') {
      final preferences = ref.read(
        canvasSelectionPreferencesProvider(widget.projectId),
      );
      final selectionNotifier = ref.read(
        canvasSelectionPreferencesProvider(widget.projectId).notifier,
      );
      if (preferences.isolateNodeId == node.id) {
        selectionNotifier.clearIsolate();
      } else {
        selectionNotifier.setIsolateNode(node.id);
      }
    } else if (action == 'rename') {
      _renameNode(node);
    } else if (action == 'move_up' &&
        reorderIndex != null &&
        reorderIndex > 0) {
      notifier.reorderRootNodes(reorderIndex, reorderIndex - 1);
    } else if (action == 'move_down' &&
        reorderIndex != null &&
        reorderIndex < reorderCount - 1) {
      notifier.reorderRootNodes(reorderIndex, reorderIndex + 1);
    } else if (action == 'bring_front') {
      notifier.bringToFront(node.id);
    } else if (action == 'send_back') {
      notifier.sendToBack(node.id);
    } else if (action == 'ungroup') {
      notifier.ungroupNodes(node.id);
    } else if (action.startsWith('color:')) {
      final value = action.substring(6);
      notifier.setLayerColor([
        node.id,
      ], value == 'none' ? null : int.tryParse(value));
    } else if (action == 'delete') {
      notifier.deleteNodes([node.id]);
      if (selectedIds.contains(node.id)) {
        ref.read(selectionProvider.notifier).toggle(node.id);
      }
    }
  }

  void _performBulkAction(
    String action,
    Set<String> selectedIds,
    List<CanvasNode> availableNodes,
  ) {
    if (widget.readOnly) return;
    final ids = selectedIds.toList(growable: false);
    final targets = availableNodes
        .where((node) => selectedIds.contains(node.id))
        .toList(growable: false);
    if (targets.length < 2) return;
    final notifier = ref.read(documentNodesProvider.notifier);

    if (action == 'rename') {
      unawaited(_renameSelectedNodes(targets));
      return;
    }
    if (action == 'lock') {
      notifier.setLocked(ids, targets.any((node) => !node.locked));
      return;
    }
    if (action == 'visibility') {
      notifier.setVisible(ids, targets.any((node) => !node.visible));
      return;
    }
    if (action.startsWith('color:')) {
      final raw = action.substring(6);
      notifier.setLayerColor(ids, raw == 'none' ? null : int.tryParse(raw));
      return;
    }
    if (action == 'delete') {
      unawaited(_deleteSelectedNodes(ids));
    }
  }

  Future<void> _renameSelectedNodes(List<CanvasNode> nodes) async {
    final value = await showUiDialog<String>(
      context: context,
      builder: (_) => const _LayerRenameDialog(
        key: ValueKey('bulk-rename-dialog'),
        title: 'Rename selected layers',
        fieldLabel: 'Name pattern',
        initialValue: 'Layer {index:02}',
        hint: 'Layer {index:02}',
        description: '{index}, {index:02}, {name}, or # are supported.',
      ),
    );
    final resultPattern = value?.trim();
    if (!mounted || resultPattern == null || resultPattern.isEmpty) return;
    final ordered = List<CanvasNode>.from(nodes)
      ..sort((left, right) {
        final z = right.zIndex.compareTo(left.zIndex);
        return z == 0 ? left.id.compareTo(right.id) : z;
      });
    ref
        .read(documentNodesProvider.notifier)
        .renameNodes(CanvasSelectionMath.batchRename(ordered, resultPattern));
  }

  Future<void> _deleteSelectedNodes(List<String> ids) async {
    final confirmed = await showUiDialog<bool>(
      context: context,
      builder: (dialogContext) => UiDialog(
        semanticsLabel: 'Delete selected layers',
        constraints: AppResponsive.dialogConstraints(
          dialogContext,
          maxWidth: 420,
          maxHeight: 240,
        ),
        builder: (context, style) => Padding(
          padding: AppResponsive.dialogPadding(context),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Delete selected layers?', style: style.titleTextStyle),
              const SizedBox(height: AppSpacing.md),
              Text('${ids.length} layers will be removed.'),
              const SizedBox(height: AppSpacing.md),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: [
                  UiButton(
                    variant: UiButtonVariant.ghost,
                    onPressed: () => Navigator.of(dialogContext).pop(false),
                    child: const Text('Cancel'),
                  ),
                  UiButton(
                    variant: UiButtonVariant.destructive,
                    onPressed: () => Navigator.of(dialogContext).pop(true),
                    child: const Text('Delete'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || confirmed != true) return;
    ref.read(documentNodesProvider.notifier).deleteNodes(ids);
    final remaining = ref
        .read(documentNodesProvider)
        .where((node) => ids.contains(node.id))
        .map((node) => node.id)
        .toList(growable: false);
    ref.read(selectionProvider.notifier).selectAll(remaining);
  }

  String _colorLabel(int color) =>
      '#${color.toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}';

  Future<void> _renameNode(CanvasNode node) async {
    final value = await showUiDialog<String>(
      context: context,
      builder: (_) => _LayerRenameDialog(
        title: 'Rename layer',
        fieldLabel: 'Layer name',
        initialValue: _nodeLabel(node),
      ),
    );
    final name = value?.trim();
    if (!mounted || name == null || name.isEmpty) return;
    ref.read(documentNodesProvider.notifier).renameNodes({node.id: name});
  }

  String _selectionModeLabel(CanvasSelectionMode mode) => switch (mode) {
    CanvasSelectionMode.direct => 'Direct',
    CanvasSelectionMode.deep => 'Deep',
    CanvasSelectionMode.selectThrough => 'Select-through',
  };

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
        return LucideIcons.square;
      case 'ellipse':
        return LucideIcons.circle;
      case 'diamond':
        return LucideIcons.triangle;
      case 'cylinder':
        return LucideIcons.inbox;
      case 'parallelogram':
        return LucideIcons.panelLeft;
      case 'line':
        return LucideIcons.minus;
      case 'arrow':
        return LucideIcons.arrowRight;
      case 'stickyNote':
        return LucideIcons.fileText;
      case 'text':
        return LucideIcons.type;
      case 'frame':
        return LucideIcons.focus;
      case 'image':
        return LucideIcons.image;
      case 'vectorPath':
        return LucideIcons.pipette;
      case 'component':
        return LucideIcons.box;
      case 'group':
        return LucideIcons.folder;
      case 'drawing':
        return LucideIcons.penLine;
      case 'drawingPaper':
        return LucideIcons.fileText;
      case 'fileCard':
        return LucideIcons.file;
      case 'model3d':
        return LucideIcons.package;
      case 'linkCard':
        return LucideIcons.link;
      case 'videoCard':
        return LucideIcons.film;
      case 'audioCard':
        return LucideIcons.music;
      case 'mapCard':
        return LucideIcons.map;
      case 'document':
        return LucideIcons.fileText;
      case 'embed':
        return LucideIcons.globe;
      case 'sketchCard':
        return LucideIcons.penTool;
      case 'annotatedImage':
        return LucideIcons.search;
      case 'columnContainer':
        return LucideIcons.columns3;
      case 'nestedBoard':
        return LucideIcons.layoutGrid;
      case 'tableGrid':
        return LucideIcons.table;
      case 'todoList':
        return LucideIcons.squareCheck;
      default:
        return LucideIcons.layers;
    }
  }
}
