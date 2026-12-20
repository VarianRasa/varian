import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:uuid/uuid.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/domain/models/node_payload.dart';

import 'planner_shared.dart';
import 'planner_task_dialog.dart' show StageLabel;

/// Tactile, inline-editable 4-column Kanban board rendered directly inside a
/// [PlannerNode] card without modal task popups.
class PlannerKanbanBoard extends StatefulWidget {
  const PlannerKanbanBoard({
    super.key,
    required this.nodeId,
    required this.items,
    required this.allItems,
    required this.editable,
    required this.hasShadow,
    required this.baseTint,
    required this.creatingStage,
    required this.editingTaskId,
    required this.onStartCreate,
    required this.onStartEdit,
    required this.onCancelEdit,
    required this.onCreateTask,
    required this.onUpdateTask,
    required this.onDeleteTask,
    required this.onDuplicateTask,
    this.showFilters = false,
  });

  final String nodeId;
  final List<TodoItem> items;
  final List<TodoItem> allItems;
  final bool editable;
  final bool hasShadow;
  final Color baseTint;
  final TaskStage? creatingStage;
  final String? editingTaskId;
  final ValueChanged<TaskStage> onStartCreate;
  final ValueChanged<String> onStartEdit;
  final VoidCallback onCancelEdit;
  final ValueChanged<TodoItem> onCreateTask;
  final ValueChanged<TodoItem> onUpdateTask;
  final ValueChanged<TodoItem> onDeleteTask;
  final ValueChanged<TodoItem> onDuplicateTask;
  final bool showFilters;

  @override
  State<PlannerKanbanBoard> createState() => _PlannerKanbanBoardState();
}

class _PlannerKanbanBoardState extends State<PlannerKanbanBoard> {
  final _searchController = TextEditingController();
  String _query = '';
  TodoPriority? _priorityFilter;
  String? _tagFilter;
  String? _confirmDeleteId;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<String> get _availableTags {
    final tags = <String>{};
    for (final item in widget.allItems) {
      for (final tag in item.tags) {
        final trimmed = tag.trim();
        if (trimmed.isNotEmpty) tags.add(trimmed);
      }
    }
    return tags.toList()..sort();
  }

  bool get _hasActiveFilter =>
      _query.trim().isNotEmpty || _priorityFilter != null || _tagFilter != null;

  List<TodoItem> _filterItems(List<TodoItem> source) {
    final q = _query.trim().toLowerCase();
    return source
        .where((item) {
          if (_priorityFilter != null && item.priority != _priorityFilter) {
            return false;
          }
          if (_tagFilter != null &&
              !item.tags.any(
                (t) => t.trim().toLowerCase() == _tagFilter!.toLowerCase(),
              )) {
            return false;
          }
          if (q.isNotEmpty) {
            final hay = [
              item.text,
              item.description,
              item.assignee ?? '',
              ...item.tags,
            ].join(' ').toLowerCase();
            if (!hay.contains(q)) return false;
          }
          return true;
        })
        .toList(growable: false);
  }

  void _clearFilters() {
    setState(() {
      _searchController.clear();
      _query = '';
      _priorityFilter = null;
      _tagFilter = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final palette = PlannerPalette.of(context, tokens, widget.baseTint);
    final filtered = _filterItems(widget.items);
    final tags = _availableTags;

    return ColoredBox(
      color: palette.boardSurface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.showFilters) _buildFilterBar(tokens, palette, tags),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth;
                if (width >= 680) {
                  return Padding(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final (idx, stage)
                            in TaskStage.values.indexed) ...[
                          if (idx > 0) const SizedBox(width: AppSpacing.md),
                          Expanded(
                            child: _buildColumn(
                              context,
                              tokens,
                              palette,
                              stage,
                              filtered,
                              maxHeight: math.max(
                                120.0,
                                constraints.maxHeight - AppSpacing.lg * 2,
                              ),
                              compact: false,
                            ),
                          ),
                        ],
                      ],
                    ),
                  );
                }
                if (width >= 480) {
                  return SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final (idx, stage)
                            in TaskStage.values.indexed) ...[
                          if (idx > 0) const SizedBox(width: AppSpacing.md),
                          SizedBox(
                            width: 224,
                            child: _buildColumn(
                              context,
                              tokens,
                              palette,
                              stage,
                              filtered,
                              maxHeight: math.max(
                                120.0,
                                constraints.maxHeight - AppSpacing.md * 2,
                              ),
                              compact: false,
                            ),
                          ),
                        ],
                      ],
                    ),
                  );
                }
                return ListView(
                  primary: false,
                  padding: const EdgeInsets.all(AppSpacing.md),
                  children: [
                    for (final (idx, stage) in TaskStage.values.indexed) ...[
                      if (idx > 0) const SizedBox(height: AppSpacing.md),
                      _buildColumn(
                        context,
                        tokens,
                        palette,
                        stage,
                        filtered,
                        compact: true,
                      ),
                    ],
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterBar(
    AppTokens tokens,
    PlannerPalette palette,
    List<String> tags,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: palette.trayTop,
        border: Border(bottom: BorderSide(color: palette.divider)),
      ),
      child: Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.xs,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SizedBox(
            width: 196,
            height: 30,
            child: TextField(
              controller: _searchController,
              onChanged: (v) => setState(() => _query = v),
              style: TextStyle(
                fontSize: AppTypography.labelSize,
                color: tokens.text,
              ),
              decoration: InputDecoration(
                isDense: true,
                hintText: 'Search tasks, tags, people',
                hintStyle: TextStyle(
                  fontSize: AppTypography.labelSize,
                  color: tokens.textMuted,
                ),
                prefixIcon: Icon(
                  LucideIcons.search,
                  size: AppIconSize.small,
                  color: tokens.textMuted,
                ),
                prefixIconConstraints: const BoxConstraints(
                  minWidth: 28,
                  minHeight: 28,
                ),
                suffixIcon: _query.isEmpty
                    ? null
                    : InkWell(
                        onTap: () => setState(() {
                          _searchController.clear();
                          _query = '';
                        }),
                        child: Icon(
                          LucideIcons.x,
                          size: AppIconSize.small,
                          color: tokens.textMuted,
                        ),
                      ),
                filled: true,
                fillColor: palette.inputBg,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: 6,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppRadius.control),
                  borderSide: BorderSide(color: palette.inputBorder),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppRadius.control),
                  borderSide: BorderSide(color: palette.inputBorder),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppRadius.control),
                  borderSide: BorderSide(color: tokens.accent, width: 1.5),
                ),
              ),
            ),
          ),
          for (final p in const [
            TodoPriority.high,
            TodoPriority.medium,
            TodoPriority.low,
          ])
            _FilterChipButton(
              label: p.label,
              selected: _priorityFilter == p,
              accent: palette.priorityColors(p, tokens).$2,
              tokens: tokens,
              palette: palette,
              onTap: () => setState(() {
                _priorityFilter = _priorityFilter == p ? null : p;
              }),
            ),
          for (final tag in tags.take(6))
            _FilterChipButton(
              label: tag,
              selected: _tagFilter == tag,
              accent: tokens.accent,
              tokens: tokens,
              palette: palette,
              onTap: () => setState(() {
                _tagFilter = _tagFilter == tag ? null : tag;
              }),
            ),
          if (_hasActiveFilter)
            InkWell(
              borderRadius: BorderRadius.circular(AppRadius.control),
              onTap: _clearFilters,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: 4,
                ),
                child: Text(
                  'Reset',
                  style: TextStyle(
                    fontSize: AppTypography.labelSize,
                    fontWeight: FontWeight.w600,
                    color: tokens.accent,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildColumn(
    BuildContext context,
    AppTokens tokens,
    PlannerPalette palette,
    TaskStage stage,
    List<TodoItem> visibleItems, {
    double? maxHeight,
    required bool compact,
  }) {
    final laneItems = visibleItems
        .where((item) => item.stage == stage)
        .toList(growable: false);
    final isCreatingHere = widget.editable && widget.creatingStage == stage;
    final stageColor = palette.stageAccent(stage, tokens);

    return DragTarget<(String, TodoItem)>(
      key: ValueKey('lane-${stage.name}'),
      onWillAcceptWithDetails: (d) =>
          widget.editable &&
          d.data.$1 == widget.nodeId &&
          d.data.$2.stage != stage,
      onAcceptWithDetails: (d) {
        final current = widget.allItems
            .where((t) => t.id == d.data.$2.id)
            .firstOrNull;
        if (current != null && d.data.$1 == widget.nodeId) {
          widget.onUpdateTask(current.copyWith(stage: stage));
        }
      },
      builder: (context, incoming, _) {
        final isDragTarget = incoming.isNotEmpty;
        final trayContent = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _ColumnHeader(
              stage: stage,
              count: laneItems.length,
              accent: stageColor,
              editable: widget.editable,
              tokens: tokens,
              palette: palette,
              onAdd: () => widget.onStartCreate(stage),
            ),
            if (isCreatingHere)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.sm,
                  0,
                  AppSpacing.sm,
                  AppSpacing.sm,
                ),
                child: SingleChildScrollView(
                  child: PlannerInlineTaskEditor(
                    key: ValueKey('create-${stage.name}'),
                    initialTask: TodoItem(
                      id: const Uuid().v4(),
                      text: '',
                    ).copyWith(stage: stage),
                    creating: true,
                    tokens: tokens,
                    palette: palette,
                    onCancel: widget.onCancelEdit,
                    onSave: (task) {
                      widget.onCreateTask(task);
                      widget.onCancelEdit();
                    },
                  ),
                ),
              ),
            if (laneItems.isEmpty && !isCreatingHere)
              _EmptyLanePlaceholder(
                stage: stage,
                editable: widget.editable,
                hasActiveFilter: _hasActiveFilter,
                isDragTarget: isDragTarget,
                tokens: tokens,
                palette: palette,
                onAdd: () => widget.onStartCreate(stage),
              )
            else if (compact)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.sm,
                  0,
                  AppSpacing.sm,
                  AppSpacing.sm,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final (i, task) in laneItems.indexed) ...[
                      if (i > 0) const SizedBox(height: AppSpacing.sm),
                      _buildTaskCard(context, tokens, palette, task),
                    ],
                  ],
                ),
              )
            else
              Flexible(
                child: ListView.separated(
                  primary: false,
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.sm,
                    0,
                    AppSpacing.sm,
                    AppSpacing.sm,
                  ),
                  itemCount: laneItems.length,
                  separatorBuilder: (_, _) =>
                      const SizedBox(height: AppSpacing.sm),
                  itemBuilder: (_, index) => _buildTaskCard(
                    context,
                    tokens,
                    palette,
                    laneItems[index],
                  ),
                ),
              ),
          ],
        );

        return AnimatedContainer(
          duration: AppMotion.durationFor(context, AppMotion.short),
          curve: AppMotion.smoothCurve,
          constraints: maxHeight != null
              ? BoxConstraints(maxHeight: maxHeight)
              : null,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.dialog),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: isDragTarget
                  ? [
                      Color.alphaBlend(
                        stageColor.withValues(alpha: 0.08),
                        palette.trayTop,
                      ),
                      Color.alphaBlend(
                        stageColor.withValues(alpha: 0.05),
                        palette.trayBottom,
                      ),
                    ]
                  : [palette.trayTop, palette.trayBottom],
            ),
            border: Border.all(
              color: isDragTarget ? stageColor : palette.trayBorder,
              width: isDragTarget ? 1.5 : 1,
            ),
            boxShadow: widget.hasShadow && !palette.highContrast
                ? [
                    BoxShadow(
                      color: palette.trayShadow,
                      offset: const Offset(0, 2),
                      blurRadius: 6,
                    ),
                  ]
                : null,
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.dialog - 1),
            child: trayContent,
          ),
        );
      },
    );
  }

  Widget _buildTaskCard(
    BuildContext context,
    AppTokens tokens,
    PlannerPalette palette,
    TodoItem task,
  ) {
    final isEditing = widget.editable && widget.editingTaskId == task.id;
    if (isEditing) {
      return PlannerInlineTaskEditor(
        key: ValueKey('edit-${task.id}'),
        initialTask: task,
        creating: false,
        tokens: tokens,
        palette: palette,
        onCancel: widget.onCancelEdit,
        onSave: (updated) {
          widget.onUpdateTask(updated);
          widget.onCancelEdit();
        },
        onDelete: () {
          widget.onDeleteTask(task);
          widget.onCancelEdit();
        },
      );
    }

    final confirmingDelete = _confirmDeleteId == task.id;
    final card = _KanbanTaskCard(
      key: ValueKey('task-${task.id}'),
      task: task,
      editable: widget.editable,
      hasShadow: widget.hasShadow,
      confirmingDelete: confirmingDelete,
      tokens: tokens,
      palette: palette,
      onTapEdit: () => widget.onStartEdit(task.id),
      onChangePriority: (priority) =>
          widget.onUpdateTask(task.copyWith(priority: priority)),
      onMoveStage: (stage) => widget.onUpdateTask(task.copyWith(stage: stage)),
      onDuplicate: () => widget.onDuplicateTask(task),
      onRequestDelete: () => setState(() => _confirmDeleteId = task.id),
      onCancelDelete: () => setState(() => _confirmDeleteId = null),
      onConfirmDelete: () {
        setState(() => _confirmDeleteId = null);
        widget.onDeleteTask(task);
      },
    );

    if (!widget.editable || confirmingDelete) return card;

    final dragData = (widget.nodeId, task);
    final feedback = Material(
      color: Colors.transparent,
      child: Transform.rotate(
        angle: MediaQuery.disableAnimationsOf(context) ? 0 : -0.025,
        child: SizedBox(
          width: 220,
          child: Opacity(
            opacity: 0.96,
            child: _KanbanTaskCard(
              task: task,
              editable: false,
              hasShadow: true,
              confirmingDelete: false,
              isDragFeedback: true,
              tokens: tokens,
              palette: palette,
              onTapEdit: () {},
              onChangePriority: (_) {},
              onMoveStage: (_) {},
              onDuplicate: () {},
              onRequestDelete: () {},
              onCancelDelete: () {},
              onConfirmDelete: () {},
            ),
          ),
        ),
      ),
    );
    final ghost = Opacity(opacity: 0.3, child: card);
    final touch =
        Theme.of(context).platform == TargetPlatform.android ||
        Theme.of(context).platform == TargetPlatform.iOS;
    return touch
        ? LongPressDraggable<(String, TodoItem)>(
            data: dragData,
            feedback: feedback,
            childWhenDragging: ghost,
            child: card,
          )
        : Draggable<(String, TodoItem)>(
            data: dragData,
            feedback: feedback,
            childWhenDragging: ghost,
            child: card,
          );
  }
}

class _ColumnHeader extends StatelessWidget {
  const _ColumnHeader({
    required this.stage,
    required this.count,
    required this.accent,
    required this.editable,
    required this.tokens,
    required this.palette,
    required this.onAdd,
  });

  final TaskStage stage;
  final int count;
  final Color accent;
  final bool editable;
  final AppTokens tokens;
  final PlannerPalette palette;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.xs,
        AppSpacing.sm,
      ),
      child: Row(
        children: [
          StageStatusIcon(stage: stage, color: accent),
          const SizedBox(width: AppSpacing.sm),
          Flexible(
            child: Text(
              stage.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: tokens.text,
                fontSize: AppTypography.controlLabelSize,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.1,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
            decoration: BoxDecoration(
              color: palette.countBg,
              borderRadius: BorderRadius.circular(AppRadius.control),
            ),
            child: Text(
              '$count',
              semanticsLabel: '$count tasks',
              style: TextStyle(
                color: palette.countFg,
                fontSize: AppTypography.compactMetadataSize,
                fontWeight: FontWeight.w600,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const Spacer(),
          IconButton(
            tooltip: 'Add to ${stage.label}',
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            padding: EdgeInsets.zero,
            onPressed: editable ? onAdd : null,
            icon: Icon(
              LucideIcons.plus,
              size: AppIconSize.regular,
              color: editable
                  ? tokens.textMuted
                  : tokens.textMuted.withValues(alpha: 0.4),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyLanePlaceholder extends StatelessWidget {
  const _EmptyLanePlaceholder({
    required this.stage,
    required this.editable,
    required this.hasActiveFilter,
    required this.isDragTarget,
    required this.tokens,
    required this.palette,
    required this.onAdd,
  });

  final TaskStage stage;
  final bool editable;
  final bool hasActiveFilter;
  final bool isDragTarget;
  final AppTokens tokens;
  final PlannerPalette palette;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final label = isDragTarget
        ? 'Drop here'
        : hasActiveFilter
        ? 'No matching tasks'
        : editable
        ? 'Add task'
        : 'No tasks';
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.sm,
        0,
        AppSpacing.sm,
        AppSpacing.sm,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.panel),
          onTap: editable && !isDragTarget ? onAdd : null,
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.lg,
            ),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.panel),
              border: Border.all(
                color: isDragTarget
                    ? palette.stageAccent(stage, tokens)
                    : palette.trayBorder,
              ),
              color: isDragTarget
                  ? palette.stageAccent(stage, tokens).withValues(alpha: 0.06)
                  : Colors.transparent,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (editable && !isDragTarget && !hasActiveFilter) ...[
                  Icon(
                    LucideIcons.plus,
                    size: AppIconSize.small,
                    color: tokens.textMuted,
                  ),
                  const SizedBox(width: AppSpacing.xs),
                ],
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: AppTypography.labelSize,
                      color: tokens.textMuted,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _KanbanTaskCard extends StatelessWidget {
  const _KanbanTaskCard({
    super.key,
    required this.task,
    required this.editable,
    required this.hasShadow,
    required this.confirmingDelete,
    required this.tokens,
    required this.palette,
    required this.onTapEdit,
    required this.onChangePriority,
    required this.onMoveStage,
    required this.onDuplicate,
    required this.onRequestDelete,
    required this.onCancelDelete,
    required this.onConfirmDelete,
    this.isDragFeedback = false,
  });

  final TodoItem task;
  final bool editable;
  final bool hasShadow;
  final bool confirmingDelete;
  final bool isDragFeedback;
  final AppTokens tokens;
  final PlannerPalette palette;
  final VoidCallback onTapEdit;
  final ValueChanged<TodoPriority> onChangePriority;
  final ValueChanged<TaskStage> onMoveStage;
  final VoidCallback onDuplicate;
  final VoidCallback onRequestDelete;
  final VoidCallback onCancelDelete;
  final VoidCallback onConfirmDelete;

  @override
  Widget build(BuildContext context) {
    final assignees = task.assigneeList;
    final hasFooter = assignees.isNotEmpty || task.dueDate != null;
    final hasTopRow =
        task.tags.isNotEmpty || task.priority != TodoPriority.none || editable;
    final overdue = isPlannerOverdue(task.dueDate, task.isDone);

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.panel),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [palette.cardTop, palette.cardBottom],
        ),
        border: Border.all(
          color: confirmingDelete ? tokens.danger : palette.cardBorder,
          width: confirmingDelete ? 1.4 : 1,
        ),
        boxShadow: isDragFeedback
            ? [
                BoxShadow(
                  color: const Color(0xFF020617).withValues(alpha: 0.2),
                  offset: const Offset(0, 10),
                  blurRadius: 18,
                ),
              ]
            : hasShadow && !palette.highContrast
            ? [
                BoxShadow(
                  color: palette.cardShadow,
                  offset: const Offset(0, 1.5),
                  blurRadius: 3,
                ),
              ]
            : null,
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(AppRadius.panel),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.panel),
          onTap: editable && !confirmingDelete ? onTapEdit : null,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (hasTopRow) ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Wrap(
                          spacing: AppSpacing.xs,
                          runSpacing: AppSpacing.xs,
                          children: [
                            for (final tag in task.tags.take(3))
                              PlannerTagPill(label: tag, palette: palette),
                            if (task.priority != TodoPriority.none)
                              PlannerPriorityPill(
                                priority: task.priority,
                                editable: editable,
                                tokens: tokens,
                                palette: palette,
                                onSelected: onChangePriority,
                              ),
                          ],
                        ),
                      ),
                      if (editable)
                        _CardMenuButton(
                          task: task,
                          tokens: tokens,
                          palette: palette,
                          onEdit: onTapEdit,
                          onMoveStage: onMoveStage,
                          onDuplicate: onDuplicate,
                          onDelete: onRequestDelete,
                        ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                ],
                Text(
                  task.text,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: task.isDone ? tokens.textMuted : tokens.text,
                    fontSize: AppTypography.bodySize,
                    fontWeight: FontWeight.w600,
                    height: 1.3,
                    letterSpacing: -0.15,
                    decoration: task.isDone ? TextDecoration.lineThrough : null,
                    decorationColor: tokens.textMuted,
                  ),
                ),
                if (task.description.trim().isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    task.description.trim(),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: tokens.textMuted,
                      fontSize: AppTypography.labelSize,
                      height: 1.38,
                    ),
                  ),
                ],
                if (confirmingDelete) ...[
                  const SizedBox(height: AppSpacing.md),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.sm,
                      vertical: AppSpacing.xs,
                    ),
                    decoration: BoxDecoration(
                      color: tokens.danger.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(AppRadius.control),
                    ),
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 4,
                      runSpacing: 4,
                      children: [
                        Text(
                          'Delete task?',
                          style: TextStyle(
                            fontSize: AppTypography.labelSize,
                            fontWeight: FontWeight.w600,
                            color: tokens.text,
                          ),
                        ),
                        Wrap(
                          spacing: 4,
                          children: [
                            TextButton(
                              style: TextButton.styleFrom(
                                minimumSize: const Size(36, 28),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                ),
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              onPressed: onCancelDelete,
                              child: Text(
                                'Cancel',
                                style: TextStyle(
                                  fontSize: AppTypography.metadataSize,
                                  color: tokens.textMuted,
                                ),
                              ),
                            ),
                            FilledButton(
                              style: FilledButton.styleFrom(
                                backgroundColor: tokens.danger,
                                foregroundColor: Colors.white,
                                minimumSize: const Size(44, 28),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                ),
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(
                                    AppRadius.control,
                                  ),
                                ),
                              ),
                              onPressed: onConfirmDelete,
                              child: const Text(
                                'Delete',
                                style: TextStyle(
                                  fontSize: AppTypography.metadataSize,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ] else if (hasFooter) ...[
                  const SizedBox(height: AppSpacing.lg),
                  Divider(height: 1, color: palette.divider),
                  const SizedBox(height: AppSpacing.md),
                  Row(
                    children: [
                      if (assignees.isNotEmpty)
                        PlannerAvatarStack(
                          names: assignees,
                          ringColor: palette.cardSurface,
                          tokens: tokens,
                          palette: palette,
                        ),
                      if (assignees.isNotEmpty && task.dueDate != null)
                        const SizedBox(width: AppSpacing.xs),
                      if (task.dueDate != null)
                        Expanded(
                          child: Text(
                            formatPlannerDueDate(task.dueDate!),
                            textAlign: TextAlign.right,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: overdue ? tokens.danger : tokens.textMuted,
                              fontSize: AppTypography.metadataSize,
                              fontWeight: overdue
                                  ? FontWeight.w600
                                  : FontWeight.w500,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CardMenuButton extends StatelessWidget {
  const _CardMenuButton({
    required this.task,
    required this.tokens,
    required this.palette,
    required this.onEdit,
    required this.onMoveStage,
    required this.onDuplicate,
    required this.onDelete,
  });

  final TodoItem task;
  final AppTokens tokens;
  final PlannerPalette palette;
  final VoidCallback onEdit;
  final ValueChanged<TaskStage> onMoveStage;
  final VoidCallback onDuplicate;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      tooltip: 'Task actions',
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 168),
      icon: Icon(
        LucideIcons.ellipsisVertical,
        size: AppIconSize.regular,
        color: tokens.textMuted,
      ),
      style: IconButton.styleFrom(
        minimumSize: const Size(24, 24),
        padding: EdgeInsets.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      onSelected: (value) {
        if (value == 'edit') {
          onEdit();
        } else if (value == 'duplicate') {
          onDuplicate();
        } else if (value == 'delete') {
          onDelete();
        } else if (value.startsWith('move:')) {
          final stageName = value.substring(5);
          final target = TaskStage.values
              .where((s) => s.name == stageName)
              .firstOrNull;
          if (target != null) onMoveStage(target);
        }
      },
      itemBuilder: (_) => [
        const PopupMenuItem(
          value: 'edit',
          height: 36,
          child: Row(
            children: [
              Icon(LucideIcons.pencil, size: 14),
              SizedBox(width: AppSpacing.sm),
              Text('Edit inline'),
            ],
          ),
        ),
        const PopupMenuItem(
          value: 'duplicate',
          height: 36,
          child: Row(
            children: [
              Icon(LucideIcons.copy, size: 14),
              SizedBox(width: AppSpacing.sm),
              Text('Duplicate'),
            ],
          ),
        ),
        const PopupMenuDivider(height: 8),
        for (final s in TaskStage.values)
          if (s != task.stage)
            PopupMenuItem(
              value: 'move:${s.name}',
              height: 34,
              child: Row(
                children: [
                  StageStatusIcon(
                    stage: s,
                    color: palette.stageAccent(s, tokens),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Text('Move to ${s.label}'),
                ],
              ),
            ),
        const PopupMenuDivider(height: 8),
        PopupMenuItem(
          value: 'delete',
          height: 36,
          child: Row(
            children: [
              Icon(LucideIcons.trash2, size: 14, color: tokens.danger),
              const SizedBox(width: AppSpacing.sm),
              Text('Delete', style: TextStyle(color: tokens.danger)),
            ],
          ),
        ),
      ],
    );
  }
}

class _FilterChipButton extends StatelessWidget {
  const _FilterChipButton({
    required this.label,
    required this.selected,
    required this.accent,
    required this.tokens,
    required this.palette,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final Color accent;
  final AppTokens tokens;
  final PlannerPalette palette;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(AppRadius.control),
      onTap: onTap,
      child: AnimatedContainer(
        duration: AppMotion.durationFor(context, AppMotion.short),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4.5),
        decoration: BoxDecoration(
          color: selected ? accent.withValues(alpha: 0.14) : palette.inputBg,
          borderRadius: BorderRadius.circular(AppRadius.control),
          border: Border.all(color: selected ? accent : palette.inputBorder),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: AppTypography.metadataSize,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? accent : tokens.textMuted,
          ),
        ),
      ),
    );
  }
}
