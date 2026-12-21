part of 'planner_card.dart';

extension _PlannerViews on _PlannerNodeState {
  /// Refined double-ring metallic spiral binding for the skeuomorphic Calendar.
  Widget _binding(PlannerPalette palette) => Container(
    height: 18,
    color: palette.trayTop,
    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceAround,
      children: [
        for (var i = 0; i < 8; i++)
          SizedBox(
            width: 12,
            height: 18,
            child: Stack(
              alignment: Alignment.center,
              children: [
                // Punched paper slot
                Positioned(
                  bottom: 2,
                  child: Container(
                    width: 8,
                    height: 5,
                    decoration: BoxDecoration(
                      color: tokens.text.withValues(
                        alpha: palette.isDark ? 0.55 : 0.22,
                      ),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ),
                // Metallic wire ring
                Positioned(
                  top: 0,
                  child: Container(
                    width: 5,
                    height: 14,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(3),
                      gradient: LinearGradient(
                        begin: Alignment.centerLeft,
                        end: Alignment.centerRight,
                        colors: [
                          tokens.textMuted.withValues(alpha: 0.45),
                          Colors.white.withValues(
                            alpha: palette.isDark ? 0.55 : 0.95,
                          ),
                          tokens.text.withValues(alpha: 0.65),
                        ],
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(
                            0xFF020617,
                          ).withValues(alpha: palette.isDark ? 0.4 : 0.16),
                          offset: const Offset(0, 1.5),
                          blurRadius: 1.5,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );

  Widget _empty([String? message]) => Padding(
    padding: const EdgeInsets.all(AppSpacing.xl),
    child: Center(
      child: Text(
        message ?? (data.items.isEmpty ? 'No tasks yet' : 'No matching tasks'),
        textAlign: TextAlign.center,
        style: TextStyle(
          color: tokens.textMuted,
          fontSize: AppTypography.labelSize,
        ),
      ),
    ),
  );

  Widget _row(TodoItem task, {bool showDate = true}) {
    final meta = [
      if (showDate && task.dueDate != null)
        formatPlannerShortDate(task.dueDate!),
      if (task.stage == TaskStage.doing) 'In progress',
      if (task.stage == TaskStage.review) 'Review',
      if (task.priority != TodoPriority.none) task.priority.label,
    ];
    return Row(
      key: ValueKey(task.id),
      children: [
        IconButton(
          tooltip: task.isDone
              ? 'Reopen ${task.text}'
              : 'Complete ${task.text}',
          onPressed: editable
              ? () => _change(task.copyWith(isDone: !task.isDone))
              : null,
          icon: TweenAnimationBuilder<double>(
            tween: Tween(end: task.isDone ? 1 : 0),
            duration: AppMotion.durationFor(context, AppMotion.short),
            curve: AppMotion.smoothCurve,
            builder: (_, value, child) => Transform.scale(
              scale: 1 - .09 * math.sin(value * math.pi),
              child: child,
            ),
            child: Icon(
              task.isDone ? LucideIcons.squareCheck : LucideIcons.square,
              color: tokens.text,
            ),
          ),
        ),
        Expanded(
          child: TextButton(
            style: TextButton.styleFrom(alignment: Alignment.centerLeft),
            onPressed: editable ? () => _startInlineEdit(task.id) : null,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  task.text,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: tokens.text,
                    fontWeight: FontWeight.w600,
                    decoration: task.isDone ? TextDecoration.lineThrough : null,
                  ),
                ),
                if (meta.isNotEmpty)
                  Text(
                    meta.join(' · '),
                    style: TextStyle(
                      fontSize: AppTypography.labelSize,
                      color: tokens.textMuted,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _inlineTaskOrCard(
    TodoItem task,
    PlannerPalette palette, {
    bool showDueDate = true,
    Widget? trailingAction,
  }) {
    if (editable && _editingTaskId == task.id) {
      return PlannerInlineTaskEditor(
        key: ValueKey('inline-edit-${task.id}'),
        initialTask: task,
        creating: false,
        tokens: tokens,
        palette: palette,
        onCancel: _cancelInlineEdit,
        onSave: (updated) {
          _change(updated);
          _cancelInlineEdit();
        },
        onDelete: () {
          _change(task, delete: true);
          _cancelInlineEdit();
        },
      );
    }
    return PlannerTaskTileCard(
      key: ValueKey('tile-${task.id}'),
      task: task,
      editable: editable,
      hasShadow: data.hasShadow,
      showDueDate: showDueDate,
      tokens: tokens,
      palette: palette,
      trailingAction: trailingAction,
      onTapEdit: () => _startInlineEdit(task.id),
      onToggleDone: () => _change(task.copyWith(isDone: !task.isDone)),
      onChangeStage: (stage) => _change(task.copyWith(stage: stage)),
      onChangePriority: (priority) =>
          _change(task.copyWith(priority: priority)),
    );
  }

  List<Widget> _agenda(List<TodoItem> items, PlannerPalette palette) {
    final today = DateUtils.dateOnly(DateTime.now());
    final todayIso = plannerDate(today);
    final tomorrowIso = plannerDate(today.add(const Duration(days: 1)));

    final overdue = <TodoItem>[];
    final dueToday = <TodoItem>[];
    final dueTomorrow = <TodoItem>[];
    final upcoming = <String, List<TodoItem>>{};
    final unscheduled = <TodoItem>[];

    for (final task in items) {
      final raw = task.dueDate;
      if (raw == null) {
        unscheduled.add(task);
      } else if (isPlannerOverdue(raw, task.isDone)) {
        overdue.add(task);
      } else if (raw == todayIso) {
        dueToday.add(task);
      } else if (raw == tomorrowIso) {
        dueTomorrow.add(task);
      } else {
        (upcoming[raw] ??= []).add(task);
      }
    }

    final sections = <(String, Color, List<TodoItem>, bool)>[
      if (overdue.isNotEmpty) ('Overdue', tokens.danger, overdue, true),
      if (dueToday.isNotEmpty) ('Today', tokens.accent, dueToday, false),
      if (dueTomorrow.isNotEmpty) ('Tomorrow', tokens.info, dueTomorrow, false),
      for (final date in upcoming.keys.toList()..sort())
        (formatPlannerDueDate(date), tokens.text, upcoming[date]!, false),
      if (unscheduled.isNotEmpty)
        ('No due date', tokens.textMuted, unscheduled, false),
    ];

    return [
      if (_creatingInline) ...[
        PlannerInlineTaskEditor(
          key: const ValueKey('agenda-create'),
          initialTask: TodoItem(
            id: const Uuid().v4(),
            text: '',
            dueDate: todayIso,
          ),
          creating: true,
          showStageSelectorWhenCreating: true,
          tokens: tokens,
          palette: palette,
          onCancel: _cancelInlineEdit,
          onSave: (task) {
            _change(task, create: true);
            _cancelInlineEdit();
          },
        ),
        const SizedBox(height: AppSpacing.md),
      ],
      if (sections.isEmpty && !_creatingInline)
        _empty()
      else
        for (final (i, (label, accent, groupTasks, showDate))
            in sections.indexed) ...[
          if (i > 0) const SizedBox(height: AppSpacing.md),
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
                      Text(
                        label,
                        style: TextStyle(
                          color: accent,
                          fontSize: AppTypography.labelSize,
                          fontWeight: FontWeight.w700,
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
                          '${groupTasks.length}',
                          style: TextStyle(
                            color: palette.countFg,
                            fontSize: AppTypography.compactMetadataSize,
                            fontWeight: FontWeight.w600,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                for (final (j, task) in groupTasks.indexed) ...[
                  if (j > 0) const SizedBox(height: AppSpacing.sm),
                  _inlineTaskOrCard(task, palette, showDueDate: showDate),
                ],
              ],
            ),
          ),
        ],
    ];
  }

  List<Widget> _checklist(List<TodoItem> items, PlannerPalette palette) {
    return [
      if (editable) ...[
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: AppSpacing.xs,
          ),
          decoration: BoxDecoration(
            color: palette.cardSurface,
            borderRadius: BorderRadius.circular(AppRadius.panel),
            border: Border.all(color: palette.cardBorder),
          ),
          child: Row(
            children: [
              Icon(
                LucideIcons.plus,
                size: AppIconSize.regular,
                color: tokens.textMuted,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: TextField(
                  controller: _quickAddController,
                  onSubmitted: _quickAddChecklist,
                  style: TextStyle(
                    fontSize: AppTypography.bodySmallSize,
                    color: tokens.text,
                  ),
                  decoration: InputDecoration(
                    isDense: true,
                    filled: false,
                    fillColor: Colors.transparent,
                    hoverColor: Colors.transparent,
                    hintText: 'Add task and press Enter',
                    hintStyle: TextStyle(
                      fontSize: AppTypography.bodySmallSize,
                      color: tokens.textMuted,
                    ),
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    errorBorder: InputBorder.none,
                    focusedErrorBorder: InputBorder.none,
                    disabledBorder: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(vertical: 6),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
      ],
      if (_creatingInline) ...[
        PlannerInlineTaskEditor(
          key: const ValueKey('checklist-create'),
          initialTask: TodoItem(id: const Uuid().v4(), text: ''),
          creating: true,
          showStageSelectorWhenCreating: true,
          tokens: tokens,
          palette: palette,
          onCancel: _cancelInlineEdit,
          onSave: (task) {
            _change(task, create: true);
            _cancelInlineEdit();
          },
        ),
        const SizedBox(height: AppSpacing.md),
      ],
      if (items.isEmpty && !_creatingInline)
        _empty()
      else
        for (final (i, task) in items.indexed) ...[
          if (i > 0) const SizedBox(height: AppSpacing.sm),
          _inlineTaskOrCard(task, palette),
        ],
    ];
  }

  List<Widget> _focus(
    List<TodoItem> items,
    FocusSession session,
    PlannerPalette palette,
  ) {
    final activeTask = session.taskId == null
        ? null
        : data.items.where((t) => t.id == session.taskId).firstOrNull;
    return [
      Container(
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadius.dialog),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [palette.trayTop, palette.trayBottom],
          ),
          border: Border.all(color: palette.trayBorder),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            PlannerTimer(
              session: session,
              onChange: editable
                  ? (s) => _settings(data.copyWith(session: s))
                  : null,
            ),
            if (activeTask != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Container(
                padding: const EdgeInsets.all(AppSpacing.sm),
                decoration: BoxDecoration(
                  color: palette.cardSurface,
                  borderRadius: BorderRadius.circular(AppRadius.panel),
                  border: Border.all(color: palette.cardBorder),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        StageStatusIcon(
                          stage: activeTask.stage,
                          color: palette.stageAccent(activeTask.stage, tokens),
                          size: 13,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            activeTask.text,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: AppTypography.labelSize,
                              fontWeight: FontWeight.w600,
                              color: tokens.text,
                            ),
                          ),
                        ),
                        if (editable)
                          InkWell(
                            borderRadius: BorderRadius.circular(6),
                            onTap: () => _settings(
                              data.copyWith(
                                session: session.copyWith(clearTaskId: true),
                              ),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(3),
                              child: Icon(
                                LucideIcons.x,
                                size: 13,
                                color: tokens.textMuted,
                              ),
                            ),
                          ),
                      ],
                    ),
                    if (editable && !activeTask.isDone) ...[
                      const SizedBox(height: AppSpacing.xs),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          TactileKeycapButton(
                            label: 'Move to Review',
                            active: activeTask.stage == TaskStage.review,
                            ledColor: palette.stageAccent(
                              TaskStage.review,
                              tokens,
                            ),
                            height: 24,
                            horizontalPadding: 8,
                            onPressed: () => _change(
                              activeTask.copyWith(stage: TaskStage.review),
                            ),
                          ),
                          TactileKeycapButton(
                            label: 'Mark Done',
                            accent: true,
                            height: 24,
                            horizontalPadding: 8,
                            onPressed: () => _change(
                              activeTask.copyWith(stage: TaskStage.done),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
      const SizedBox(height: AppSpacing.md),
      if (_creatingInline) ...[
        PlannerInlineTaskEditor(
          key: const ValueKey('focus-create'),
          initialTask: TodoItem(id: const Uuid().v4(), text: ''),
          creating: true,
          showStageSelectorWhenCreating: true,
          tokens: tokens,
          palette: palette,
          onCancel: _cancelInlineEdit,
          onSave: (task) {
            _change(task, create: true);
            _cancelInlineEdit();
          },
        ),
        const SizedBox(height: AppSpacing.md),
      ],
      for (final (i, task) in items.indexed) ...[
        if (i > 0) const SizedBox(height: AppSpacing.sm),
        _inlineTaskOrCard(
          task,
          palette,
          trailingAction: editable
              ? Tooltip(
                  message: session.taskId == task.id
                      ? 'Active focus task'
                      : 'Focus on this task',
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => _settings(
                      data.copyWith(session: session.copyWith(taskId: task.id)),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Icon(
                        LucideIcons.crosshair,
                        size: 14,
                        color: session.taskId == task.id
                            ? tokens.accent
                            : tokens.textMuted,
                      ),
                    ),
                  ),
                )
              : null,
        ),
      ],
    ];
  }
}
