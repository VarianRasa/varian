import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:uuid/uuid.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/domain/models/node_payload.dart';

import 'planner_shared.dart';
import 'planner_task_dialog.dart' show plannerDate;

/// Tactile skeuomorphic desk Calendar view with inline task creation/editing,
/// stage/priority indicators, and drag-to-reschedule directly onto day cells.
class PlannerCalendarView extends StatelessWidget {
  const PlannerCalendarView({
    super.key,
    required this.nodeId,
    required this.items,
    required this.allItems,
    required this.selectedDay,
    required this.mondayFirst,
    required this.editable,
    required this.hasShadow,
    required this.turnPage,
    required this.forward,
    required this.baseTint,
    required this.creatingInline,
    required this.editingTaskId,
    required this.onSelectDay,
    required this.onStartCreate,
    required this.onStartEdit,
    required this.onCancelEdit,
    required this.onCreateTask,
    required this.onUpdateTask,
    required this.onDeleteTask,
  });

  final String nodeId;
  final List<TodoItem> items;
  final List<TodoItem> allItems;
  final DateTime selectedDay;
  final bool mondayFirst;
  final bool editable;
  final bool hasShadow;
  final bool turnPage;
  final bool forward;
  final Color baseTint;
  final bool creatingInline;
  final String? editingTaskId;
  final ValueChanged<DateTime> onSelectDay;
  final VoidCallback onStartCreate;
  final ValueChanged<String> onStartEdit;
  final VoidCallback onCancelEdit;
  final ValueChanged<TodoItem> onCreateTask;
  final ValueChanged<TodoItem> onUpdateTask;
  final ValueChanged<TodoItem> onDeleteTask;

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final palette = PlannerPalette.of(context, tokens, baseTint);
    final local = MaterialLocalizations.of(context);
    final first = DateTime(selectedDay.year, selectedDay.month);
    final offset = (first.weekday - (mondayFirst ? 1 : 0)) % 7;
    final count = DateUtils.getDaysInMonth(selectedDay.year, selectedDay.month);
    final today = DateUtils.dateOnly(DateTime.now());
    final selectedIso = plannerDate(selectedDay);

    final byDate = <String, List<TodoItem>>{};
    for (final task in items) {
      if (task.dueDate != null) {
        (byDate[task.dueDate!] ??= []).add(task);
      }
    }
    final selectedTasks = byDate[selectedIso] ?? const [];
    final unscheduled = items
        .where((t) => t.dueDate == null)
        .toList(growable: false);

    return ColoredBox(
      color: palette.boardSurface,
      child: ListView(
        primary: false,
        padding: const EdgeInsets.all(AppSpacing.md),
        children: [
          // Sculpted month calendar tray
          Container(
            padding: const EdgeInsets.all(AppSpacing.sm),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.dialog),
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [palette.trayTop, palette.trayBottom],
              ),
              border: Border.all(color: palette.trayBorder),
              boxShadow: hasShadow && !palette.highContrast
                  ? [
                      BoxShadow(
                        color: palette.trayShadow,
                        offset: const Offset(0, 2),
                        blurRadius: 6,
                      ),
                    ]
                  : null,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Month navigation header
                Row(
                  children: [
                    IconButton(
                      tooltip: 'Previous month',
                      visualDensity: VisualDensity.compact,
                      constraints: const BoxConstraints(
                        minWidth: 34,
                        minHeight: 34,
                      ),
                      onPressed: first.year == 1 && first.month == 1
                          ? null
                          : () => onSelectDay(
                              DateTime(selectedDay.year, selectedDay.month - 1),
                            ),
                      icon: Icon(
                        LucideIcons.chevronLeft,
                        size: AppIconSize.regular,
                        color: tokens.text,
                      ),
                    ),
                    Expanded(
                      child: Text(
                        local.formatMonthYear(selectedDay),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: tokens.text,
                          fontWeight: FontWeight.w700,
                          fontSize: AppTypography.sectionSize,
                          letterSpacing: -0.2,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Next month',
                      visualDensity: VisualDensity.compact,
                      constraints: const BoxConstraints(
                        minWidth: 34,
                        minHeight: 34,
                      ),
                      onPressed: first.year == 9999 && first.month == 12
                          ? null
                          : () => onSelectDay(
                              DateTime(selectedDay.year, selectedDay.month + 1),
                            ),
                      icon: Icon(
                        LucideIcons.chevronRight,
                        size: AppIconSize.regular,
                        color: tokens.text,
                      ),
                    ),
                    const SizedBox(width: 2),
                    InkWell(
                      borderRadius: BorderRadius.circular(AppRadius.control),
                      onTap: () => onSelectDay(today),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: DateUtils.isSameDay(selectedDay, today)
                              ? tokens.accent.withValues(alpha: 0.14)
                              : palette.cardSurface,
                          borderRadius: BorderRadius.circular(
                            AppRadius.control,
                          ),
                          border: Border.all(
                            color: DateUtils.isSameDay(selectedDay, today)
                                ? tokens.accent
                                : palette.cardBorder,
                          ),
                        ),
                        child: Text(
                          'Today',
                          style: TextStyle(
                            color: DateUtils.isSameDay(selectedDay, today)
                                ? tokens.accent
                                : tokens.text,
                            fontSize: AppTypography.metadataSize,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                // Weekday labels
                Row(
                  children: [
                    for (var i = 0; i < 7; i++)
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Center(
                            child: Text(
                              local.narrowWeekdays[(i + (mondayFirst ? 1 : 0)) %
                                  7],
                              style: TextStyle(
                                color: tokens.textMuted,
                                fontSize: AppTypography.compactMetadataSize,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                // Day grid with drag-target rescheduling
                TweenAnimationBuilder<double>(
                  key: ValueKey(first),
                  tween: Tween(
                    begin:
                        turnPage &&
                            hasShadow &&
                            !MediaQuery.disableAnimationsOf(context)
                        ? (forward ? -0.18 : 0.18)
                        : 0,
                    end: 0,
                  ),
                  duration: AppMotion.durationFor(context, AppMotion.standard),
                  curve: AppMotion.smoothCurve,
                  builder: (_, angle, child) => Transform(
                    alignment: Alignment.topCenter,
                    transform: Matrix4.identity()
                      ..setEntry(3, 2, 0.001)
                      ..rotateX(angle),
                    child: child,
                  ),
                  child: Column(
                    children: [
                      for (var row = 0; row < count + offset; row += 7)
                        Row(
                          children: [
                            for (var col = 0; col < 7; col++)
                              Expanded(
                                child: Builder(
                                  builder: (_) {
                                    final n = row + col - offset + 1;
                                    if (n < 1 || n > count) {
                                      return const SizedBox(height: 40);
                                    }
                                    final date = DateTime(
                                      selectedDay.year,
                                      selectedDay.month,
                                      n,
                                    );
                                    final iso = plannerDate(date);
                                    final dayTasks = byDate[iso] ?? const [];
                                    return _CalendarDayCell(
                                      nodeId: nodeId,
                                      date: date,
                                      iso: iso,
                                      dayTasks: dayTasks,
                                      isSelected: n == selectedDay.day,
                                      isToday: DateUtils.isSameDay(today, date),
                                      editable: editable,
                                      tokens: tokens,
                                      palette: palette,
                                      onSelect: () => onSelectDay(date),
                                      onDropTask: (dropped) {
                                        final current = allItems
                                            .where((t) => t.id == dropped.id)
                                            .firstOrNull;
                                        if (current != null) {
                                          onUpdateTask(
                                            current.copyWith(dueDate: iso),
                                          );
                                          onSelectDay(date);
                                        }
                                      },
                                    );
                                  },
                                ),
                              ),
                          ],
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: AppSpacing.md),

          // Selected day task tray with inline composer & editor
          Container(
            padding: const EdgeInsets.all(AppSpacing.sm),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.dialog),
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [palette.trayTop, palette.trayBottom],
              ),
              border: Border.all(color: palette.trayBorder),
              boxShadow: hasShadow && !palette.highContrast
                  ? [
                      BoxShadow(
                        color: palette.trayShadow,
                        offset: const Offset(0, 2),
                        blurRadius: 6,
                      ),
                    ]
                  : null,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.sm,
                    AppSpacing.xs,
                    AppSpacing.xs,
                    AppSpacing.sm,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          local.formatMediumDate(selectedDay),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: tokens.text,
                            fontSize: AppTypography.controlLabelSize,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: palette.countBg,
                          borderRadius: BorderRadius.circular(
                            AppRadius.control,
                          ),
                        ),
                        child: Text(
                          '${selectedTasks.length}',
                          style: TextStyle(
                            color: palette.countFg,
                            fontSize: AppTypography.compactMetadataSize,
                            fontWeight: FontWeight.w600,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          minimumSize: const Size(44, 32),
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: editable ? onStartCreate : null,
                        icon: const Icon(
                          LucideIcons.plus,
                          size: AppIconSize.small,
                        ),
                        label: const Text(
                          'Add task',
                          style: TextStyle(fontSize: AppTypography.labelSize),
                        ),
                      ),
                    ],
                  ),
                ),
                if (creatingInline) ...[
                  PlannerInlineTaskEditor(
                    key: ValueKey('cal-create-$selectedIso'),
                    initialTask: TodoItem(
                      id: const Uuid().v4(),
                      text: '',
                      dueDate: selectedIso,
                    ),
                    creating: true,
                    showStageSelectorWhenCreating: true,
                    tokens: tokens,
                    palette: palette,
                    onCancel: onCancelEdit,
                    onSave: (task) {
                      onCreateTask(task);
                      onCancelEdit();
                      final date = DateTime.tryParse(task.dueDate ?? '');
                      if (date != null) onSelectDay(date);
                    },
                  ),
                  const SizedBox(height: AppSpacing.sm),
                ],
                if (selectedTasks.isEmpty && !creatingInline)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: AppSpacing.lg,
                    ),
                    child: Center(
                      child: Text(
                        'No tasks for this day',
                        style: TextStyle(
                          color: tokens.textMuted,
                          fontSize: AppTypography.labelSize,
                        ),
                      ),
                    ),
                  )
                else
                  for (final (i, task) in selectedTasks.indexed) ...[
                    if (i > 0) const SizedBox(height: AppSpacing.sm),
                    _buildDraggableTask(context, task, tokens, palette),
                  ],
              ],
            ),
          ),

          if (unscheduled.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            Container(
              padding: const EdgeInsets.all(AppSpacing.sm),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppRadius.dialog),
                color: palette.trayBottom,
                border: Border.all(color: palette.trayBorder),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.sm,
                      AppSpacing.xs,
                      AppSpacing.sm,
                      AppSpacing.sm,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          LucideIcons.calendarClock,
                          size: 13,
                          color: tokens.textMuted,
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        Text(
                          'No due date',
                          style: TextStyle(
                            color: tokens.text,
                            fontSize: AppTypography.labelSize,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: palette.countBg,
                            borderRadius: BorderRadius.circular(
                              AppRadius.control,
                            ),
                          ),
                          child: Text(
                            '${unscheduled.length}',
                            style: TextStyle(
                              color: palette.countFg,
                              fontSize: AppTypography.compactMetadataSize,
                              fontWeight: FontWeight.w600,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  for (final (i, task) in unscheduled.indexed) ...[
                    if (i > 0) const SizedBox(height: AppSpacing.sm),
                    _buildDraggableTask(context, task, tokens, palette),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildDraggableTask(
    BuildContext context,
    TodoItem task,
    AppTokens tokens,
    PlannerPalette palette,
  ) {
    if (editable && editingTaskId == task.id) {
      return PlannerInlineTaskEditor(
        key: ValueKey('cal-edit-${task.id}'),
        initialTask: task,
        creating: false,
        tokens: tokens,
        palette: palette,
        onCancel: onCancelEdit,
        onSave: (updated) {
          onUpdateTask(updated);
          onCancelEdit();
          final date = DateTime.tryParse(updated.dueDate ?? '');
          if (date != null) onSelectDay(date);
        },
        onDelete: () {
          onDeleteTask(task);
          onCancelEdit();
        },
      );
    }

    final tile = PlannerTaskTileCard(
      key: ValueKey('cal-task-${task.id}'),
      task: task,
      editable: editable,
      hasShadow: hasShadow,
      showDueDate: false,
      tokens: tokens,
      palette: palette,
      onTapEdit: () => onStartEdit(task.id),
      onToggleDone: () => onUpdateTask(task.copyWith(isDone: !task.isDone)),
      onChangeStage: (stage) => onUpdateTask(task.copyWith(stage: stage)),
      onChangePriority: (priority) =>
          onUpdateTask(task.copyWith(priority: priority)),
    );

    if (!editable) return tile;

    final feedback = Material(
      color: Colors.transparent,
      child: Transform.rotate(
        angle: MediaQuery.disableAnimationsOf(context) ? 0 : -0.02,
        child: SizedBox(width: 220, child: Opacity(opacity: 0.94, child: tile)),
      ),
    );
    final ghost = Opacity(opacity: 0.3, child: tile);
    final dragData = (nodeId, task);
    final touch =
        Theme.of(context).platform == TargetPlatform.android ||
        Theme.of(context).platform == TargetPlatform.iOS;
    return touch
        ? LongPressDraggable<(String, TodoItem)>(
            data: dragData,
            feedback: feedback,
            childWhenDragging: ghost,
            child: tile,
          )
        : Draggable<(String, TodoItem)>(
            data: dragData,
            feedback: feedback,
            childWhenDragging: ghost,
            child: tile,
          );
  }
}

class _CalendarDayCell extends StatelessWidget {
  const _CalendarDayCell({
    required this.nodeId,
    required this.date,
    required this.iso,
    required this.dayTasks,
    required this.isSelected,
    required this.isToday,
    required this.editable,
    required this.tokens,
    required this.palette,
    required this.onSelect,
    required this.onDropTask,
  });

  final String nodeId;
  final DateTime date;
  final String iso;
  final List<TodoItem> dayTasks;
  final bool isSelected;
  final bool isToday;
  final bool editable;
  final AppTokens tokens;
  final PlannerPalette palette;
  final VoidCallback onSelect;
  final ValueChanged<TodoItem> onDropTask;

  @override
  Widget build(BuildContext context) {
    final local = MaterialLocalizations.of(context);
    final fg = isSelected ? tokens.accentForeground : tokens.text;
    final hasOverdue = dayTasks.any(
      (t) => isPlannerOverdue(t.dueDate, t.isDone),
    );

    return DragTarget<(String, TodoItem)>(
      key: ValueKey('cal-day-$iso'),
      onWillAcceptWithDetails: (d) =>
          editable && d.data.$1 == nodeId && d.data.$2.dueDate != iso,
      onAcceptWithDetails: (d) => onDropTask(d.data.$2),
      builder: (_, incoming, _) {
        final hovered = incoming.isNotEmpty;
        return Semantics(
          selected: isSelected,
          label: '${local.formatFullDate(date)}, ${dayTasks.length} tasks',
          child: Padding(
            padding: const EdgeInsets.all(2),
            child: InkWell(
              borderRadius: BorderRadius.circular(AppRadius.control),
              onTap: onSelect,
              child: AnimatedContainer(
                duration: AppMotion.durationFor(context, AppMotion.short),
                height: 36,
                decoration: BoxDecoration(
                  color: hovered
                      ? tokens.accent.withValues(alpha: 0.16)
                      : isSelected
                      ? tokens.accent
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(AppRadius.control),
                  border: hovered
                      ? Border.all(color: tokens.accent, width: 1.5)
                      : isToday && !isSelected
                      ? Border.all(color: tokens.accent, width: 1.2)
                      : null,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      '${date.day}',
                      style: TextStyle(
                        color: fg,
                        fontSize: AppTypography.labelSize,
                        fontWeight: isSelected || isToday
                            ? FontWeight.w700
                            : FontWeight.w500,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    if (dayTasks.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (final t in dayTasks.take(
                            math.min(3, dayTasks.length),
                          ))
                            Container(
                              width: 4.5,
                              height: 4.5,
                              margin: const EdgeInsets.symmetric(horizontal: 1),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: isSelected
                                    ? fg.withValues(alpha: 0.9)
                                    : (hasOverdue && !t.isDone
                                          ? tokens.danger
                                          : palette.stageAccent(
                                              t.stage,
                                              tokens,
                                            )),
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
      },
    );
  }
}
