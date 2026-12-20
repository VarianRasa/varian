import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:uuid/uuid.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/node_payload.dart';

class TodoListInlineEditor extends StatefulWidget {
  final TodoListPayload payload;
  final ValueChanged<TodoListPayload> onSave;
  final VoidCallback onCancel;

  const TodoListInlineEditor({
    super.key,
    required this.payload,
    required this.onSave,
    required this.onCancel,
  });

  @override
  State<TodoListInlineEditor> createState() => _TodoListInlineEditorState();
}

class _TodoListInlineEditorState extends State<TodoListInlineEditor> {
  late final TextEditingController _titleController;
  late final TextEditingController _newItemController;
  late final ScrollController _scrollController;
  late List<TodoItem> _items;
  late String _filterMode;
  late bool _showProgressBar;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.payload.title);
    _newItemController = TextEditingController();
    _scrollController = ScrollController();
    _items = List<TodoItem>.of(widget.payload.items);
    _filterMode = widget.payload.filterMode;
    _showProgressBar = widget.payload.showProgressBar;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _newItemController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _addTask() {
    final text = _newItemController.text.trim();
    if (text.isEmpty) return;
    setState(() {
      _items.add(TodoItem(id: const Uuid().v4(), text: text));
      _newItemController.clear();
    });
  }

  void _save() {
    widget.onSave(
      widget.payload.copyWith(
        title: _titleController.text.trim().isEmpty
            ? 'To-do List'
            : _titleController.text.trim(),
        items: List<TodoItem>.unmodifiable(_items),
        filterMode: _filterMode,
        showProgressBar: _showProgressBar,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final boldText = MediaQuery.boldTextOf(context);
    final completedCount = _items.where((item) => item.isDone).length;
    final progress = _items.isEmpty ? 0.0 : completedCount / _items.length;
    final visibleItems = _items
        .where((item) {
          if (_filterMode == 'active') return !item.isDone;
          if (_filterMode == 'completed') return item.isDone;
          return true;
        })
        .toList(growable: false);

    final isDark = Theme.of(context).brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(tokens.panelRadius),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.45 : 0.16),
            offset: const Offset(0, 7),
            blurRadius: 16,
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.4 : 0.14),
            offset: const Offset(0, 3.5),
            blurRadius: 0,
          ),
        ],
      ),
      child: UiSurface(
        padding: EdgeInsets.zero,
        color: tokens.panel,
        borderColor: tokens.panelBorder,
        borderRadius: BorderRadius.circular(tokens.panelRadius),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(tokens.panelRadius),
          child: Column(
            children: [
              // Mirrors the preview card's flat header: inline title + count pill
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.xs,
                  AppSpacing.xs,
                  0,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: UiTextField(
                        key: const ValueKey('todo-inline-title'),
                        controller: _titleController,
                        hint: 'To-do List',
                        minimal: true,
                        textStyle: Theme.of(context).textTheme.bodyMedium
                            ?.copyWith(
                              fontSize: 12.5,
                              fontWeight: boldText
                                  ? FontWeight.w700
                                  : FontWeight.w600,
                            ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    UiBadge(
                      '$completedCount/${_items.length}',
                      variant: UiBadgeVariant.secondary,
                    ),
                    UiIconButton(
                      icon: LucideIcons.x,
                      tooltip: 'Cancel changes',
                      size: UiButtonSize.xs,
                      onPressed: widget.onCancel,
                    ),
                  ],
                ),
              ),

              // Scrollable progress + borderless task list + quick add + filters
              Expanded(
                child: Scrollbar(
                  controller: _scrollController,
                  thumbVisibility: true,
                  child: CustomScrollView(
                    controller: _scrollController,
                    slivers: [
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(
                            AppSpacing.lg,
                            AppSpacing.xxs,
                            AppSpacing.sm,
                            AppSpacing.xs,
                          ),
                          child: _showProgressBar
                              ? Row(
                                  children: [
                                    Expanded(
                                      child: UiLinearProgressIndicator(
                                        semanticsLabel:
                                            'Task completion progress',
                                        value: progress,
                                        height: 4,
                                      ),
                                    ),
                                    const SizedBox(width: AppSpacing.sm),
                                    Text(
                                      '${(progress * 100).round()}%',
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall
                                          ?.copyWith(
                                            color: tokens.textMuted,
                                            fontFeatures: const [
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                    ),
                                    Semantics(
                                      button: true,
                                      label: 'Hide progress bar',
                                      sortKey: const OrdinalSortKey(0),
                                      child: UiIconButton(
                                        icon: LucideIcons.eyeOff,
                                        tooltip: 'Hide progress bar',
                                        size: UiButtonSize.xs,
                                        onPressed: () => setState(
                                          () => _showProgressBar = false,
                                        ),
                                      ),
                                    ),
                                  ],
                                )
                              : Align(
                                  alignment: Alignment.centerRight,
                                  child: UiButton(
                                    size: UiButtonSize.xs,
                                    variant: UiButtonVariant.ghost,
                                    onPressed: () =>
                                        setState(() => _showProgressBar = true),
                                    child: const Text('Show progress'),
                                  ),
                                ),
                        ),
                      ),
                      if (visibleItems.isEmpty)
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.lg,
                              vertical: AppSpacing.sm,
                            ),
                            child: Text(
                              _items.isEmpty
                                  ? 'No tasks yet. Add one below.'
                                  : 'No ${_filterMode == 'active' ? 'active' : 'completed'} tasks',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: tokens.textMuted),
                            ),
                          ),
                        )
                      else
                        SliverPadding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.sm,
                          ),
                          sliver: SliverList(
                            delegate: SliverChildBuilderDelegate((
                              context,
                              index,
                            ) {
                              final item = visibleItems[index];
                              final itemIndex = _items.indexWhere(
                                (candidate) => candidate.id == item.id,
                              );
                              final isCompleted = item.isDone;
                              return Padding(
                                padding: const EdgeInsets.only(
                                  bottom: AppSpacing.xxs,
                                ),
                                child: Semantics(
                                  container: true,
                                  label: item.text.isEmpty ? 'Task' : item.text,
                                  value: isCompleted
                                      ? 'Completed'
                                      : 'Not completed',
                                  sortKey: OrdinalSortKey(index + 1.0),
                                  child: Row(
                                    children: [
                                      Semantics(
                                        button: true,
                                        label: isCompleted
                                            ? 'Mark ${item.text} active'
                                            : 'Mark ${item.text} complete',
                                        sortKey: const OrdinalSortKey(0),
                                        child: UiCheckbox(
                                          value: isCompleted,
                                          semanticsLabel: isCompleted
                                              ? 'Mark ${item.text} active'
                                              : 'Mark ${item.text} complete',
                                          onChange: (value) {
                                            if (itemIndex < 0) return;
                                            setState(() {
                                              _items[itemIndex] = item.copyWith(
                                                isDone: value,
                                              );
                                            });
                                          },
                                        ),
                                      ),
                                      const SizedBox(width: AppSpacing.xxs),
                                      Expanded(
                                        child: UiTextField(
                                          key: ValueKey(
                                            'todo-inline-item-${item.id}',
                                          ),
                                          initialValue: item.text,
                                          hint: 'Task',
                                          minimal: true,
                                          textStyle: Theme.of(context)
                                              .textTheme
                                              .bodySmall
                                              ?.copyWith(
                                                fontSize: 12,
                                                color: isCompleted
                                                    ? tokens.textMuted
                                                    : tokens.text,
                                                decoration: isCompleted
                                                    ? TextDecoration.lineThrough
                                                    : null,
                                                decorationColor:
                                                    tokens.textMuted,
                                                fontWeight: isCompleted
                                                    ? FontWeight.w400
                                                    : FontWeight.w500,
                                              ),
                                          onChanged: (text) {
                                            if (itemIndex >= 0) {
                                              _items[itemIndex] = item.copyWith(
                                                text: text,
                                              );
                                            }
                                          },
                                        ),
                                      ),
                                      UiIconButton(
                                        icon: LucideIcons.trash2,
                                        tooltip: 'Remove task ${index + 1}',
                                        color: tokens.textMuted,
                                        size: UiButtonSize.xs,
                                        onPressed: () {
                                          if (itemIndex >= 0) {
                                            setState(
                                              () => _items.removeAt(itemIndex),
                                            );
                                          }
                                        },
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            }, childCount: visibleItems.length),
                          ),
                        ),
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.sm,
                          AppSpacing.xs,
                          AppSpacing.sm,
                          AppSpacing.xs,
                        ),
                        sliver: SliverToBoxAdapter(
                          child: Row(
                            children: [
                              Expanded(
                                child: UiTextField(
                                  key: const ValueKey('todo-inline-new-item'),
                                  controller: _newItemController,
                                  hint: 'Add a new task...',
                                  minimal: true,
                                  prefix: Icon(
                                    LucideIcons.plus,
                                    size: AppIconSize.small,
                                    color: tokens.textMuted,
                                  ),
                                  onSubmitted: (_) => _addTask(),
                                ),
                              ),
                              UiIconButton(
                                icon: LucideIcons.plus,
                                tooltip: 'Add task',
                                size: UiButtonSize.xs,
                                onPressed: _addTask,
                              ),
                            ],
                          ),
                        ),
                      ),
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.sm,
                          0,
                          AppSpacing.sm,
                          AppSpacing.xs,
                        ),
                        sliver: SliverToBoxAdapter(
                          child: LayoutBuilder(
                            builder: (context, constraints) {
                              final compact = constraints.maxWidth < 300;
                              return Wrap(
                                spacing: AppSpacing.xxs,
                                runSpacing: AppSpacing.xxs,
                                children: [
                                  for (final mode in [
                                    'all',
                                    'active',
                                    'completed',
                                  ])
                                    UiButton(
                                      size: UiButtonSize.xs,
                                      variant: mode == _filterMode
                                          ? UiButtonVariant.secondary
                                          : UiButtonVariant.ghost,
                                      onPressed: () =>
                                          setState(() => _filterMode = mode),
                                      child: Text(
                                        compact
                                            ? mode == 'all'
                                                  ? 'All'
                                                  : mode == 'active'
                                                  ? 'Active'
                                                  : 'Done'
                                            : mode == 'all'
                                            ? 'All (${_items.length})'
                                            : mode == 'active'
                                            ? 'Active (${_items.length - completedCount})'
                                            : 'Done ($completedCount)',
                                      ),
                                    ),
                                ],
                              );
                            },
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Minimal single-row hairline footer with Cancel/Save
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: AppSpacing.xxs,
                ),
                decoration: BoxDecoration(
                  color: tokens.panel,
                  border: Border(
                    top: BorderSide(
                      color: tokens.panelBorder,
                      width: AppBorder.thin,
                    ),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    UiButton(
                      size: UiButtonSize.xs,
                      variant: UiButtonVariant.ghost,
                      onPressed: widget.onCancel,
                      child: const Text('Cancel'),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    UiButton(
                      size: UiButtonSize.xs,
                      variant: UiButtonVariant.primary,
                      onPressed: _save,
                      child: const Text('Save'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
