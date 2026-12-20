part of 'planner_card.dart';

extension _PlannerViews on _PlannerNodeState {
  Widget _binding() => Row(
    mainAxisAlignment: MainAxisAlignment.spaceAround,
    children: [
      for (var i = 0; i < 8; i++)
        Container(
          width: 7,
          height: 15,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.control),
            gradient: LinearGradient(
              colors: [
                tokens.panelBorder,
                tokens.text,
                tokens.textMuted,
                tokens.panelBorder,
              ],
            ),
            boxShadow: [
              BoxShadow(
                color: tokens.pressedShadow,
                offset: const Offset(0, 2),
                blurRadius: 2,
              ),
            ],
          ),
        ),
    ],
  );

  Widget _empty([String? message]) => Padding(
    padding: const EdgeInsets.all(AppSpacing.xl),
    child: Center(
      child: Text(
        message ?? (data.items.isEmpty ? 'No tasks yet' : 'No matching tasks'),
        textAlign: TextAlign.center,
      ),
    ),
  );

  Widget _row(TodoItem task, {bool showDate = true}) {
    final meta = [
      if (showDate && task.dueDate != null) task.dueDate!,
      if (task.stage == TaskStage.doing) 'Doing',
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
            onPressed: editable ? () => _edit(item: task) : null,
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
                      color: tokens.text,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _agenda(List<TodoItem> items) {
    final groups = <String, List<TodoItem>>{};
    for (final task in items) {
      (groups[task.dueDate ?? 'No due date'] ??= []).add(task);
    }
    return [
      if (items.isEmpty) _empty(),
      for (final date in groups.keys.toList()..sort()) ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.lg,
            0,
            AppSpacing.xs,
          ),
          child: Text(
            date == plannerDate(DateTime.now()) ? 'Today' : date,
            style: const TextStyle(
              fontSize: AppTypography.sectionSize,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const Divider(height: 1),
        for (final task in groups[date]!) _row(task, showDate: false),
      ],
    ];
  }

  List<Widget> _calendar(List<TodoItem> items) {
    final local = MaterialLocalizations.of(context);
    final first = DateTime(day.year, day.month);
    final offset = (first.weekday - (data.mondayFirst ? 1 : 0)) % 7;
    final count = DateUtils.getDaysInMonth(day.year, day.month);
    final dates = <String, int>{};
    for (final task in items) {
      if (task.dueDate != null) {
        dates.update(task.dueDate!, (n) => n + 1, ifAbsent: () => 1);
      }
    }
    final today = DateTime.now();
    final selected = items.where((t) => t.dueDate == plannerDate(day)).toList();
    final unscheduled = items.where((t) => t.dueDate == null).toList();
    return [
      Row(
        children: [
          IconButton(
            tooltip: 'Previous month',
            onPressed: first.year == 1 && first.month == 1
                ? null
                : () => _selectDay(DateTime(day.year, day.month - 1)),
            icon: const Icon(LucideIcons.chevronLeft),
          ),
          Expanded(
            child: Text(
              local.formatMonthYear(day),
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: AppTypography.sectionHeadingSize,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Next month',
            onPressed: first.year == 9999 && first.month == 12
                ? null
                : () => _selectDay(DateTime(day.year, day.month + 1)),
            icon: const Icon(LucideIcons.chevronRight),
          ),
          TextButton(
            onPressed: () => _selectDay(DateUtils.dateOnly(today)),
            child: const Text('Today'),
          ),
        ],
      ),
      Row(
        children: [
          for (int i = 0; i < 7; i++)
            Expanded(
              child: Center(
                child: Text(
                  local.narrowWeekdays[(i + (data.mondayFirst ? 1 : 0)) % 7],
                ),
              ),
            ),
        ],
      ),
      TweenAnimationBuilder<double>(
        key: ValueKey(first),
        tween: Tween(
          begin:
              turnPage &&
                  data.hasShadow &&
                  !MediaQuery.disableAnimationsOf(context)
              ? (forward ? -.24 : .24)
              : 0,
          end: 0,
        ),
        duration: AppMotion.durationFor(context, AppMotion.standard),
        curve: AppMotion.smoothCurve,
        builder: (_, angle, child) => Transform(
          alignment: Alignment.topCenter,
          transform: Matrix4.identity()
            ..setEntry(3, 2, .001)
            ..rotateX(angle),
          child: child,
        ),
        child: Column(
          children: [
            for (int row = 0; row < count + offset; row += 7)
              Row(
                children: [
                  for (int col = 0; col < 7; col++)
                    Expanded(
                      child: Builder(
                        builder: (_) {
                          final n = row + col - offset + 1;
                          if (n < 1 || n > count) {
                            return const SizedBox.shrink();
                          }
                          final date = DateTime(day.year, day.month, n);
                          final number = dates[plannerDate(date)] ?? 0;
                          final active = n == day.day;
                          final ink = active
                              ? tokens.accentForeground
                              : tokens.text;
                          return Semantics(
                            selected: active,
                            label:
                                '${local.formatFullDate(date)}, $number tasks',
                            child: TextButton(
                              style: TextButton.styleFrom(
                                minimumSize: const Size(44, 44),
                                padding: EdgeInsets.zero,
                                foregroundColor: ink,
                                backgroundColor: active ? tokens.accent : null,
                                side: DateUtils.isSameDay(today, date)
                                    ? BorderSide(color: tokens.text)
                                    : null,
                              ),
                              onPressed: () => _selectDay(date),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    '$n',
                                    style: const TextStyle(
                                      fontFeatures: [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                  if (number > 0)
                                    Container(
                                      width: math.min(number, 3) * 6.0,
                                      height: 3,
                                      decoration: BoxDecoration(
                                        color: ink,
                                        borderRadius: BorderRadius.circular(2),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
      const Divider(),
      Row(
        children: [
          Expanded(
            child: Text(
              local.formatMediumDate(day),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          TextButton.icon(
            onPressed: editable ? () => _edit() : null,
            icon: const Icon(LucideIcons.plus, size: AppIconSize.regular),
            label: const Text('Add task'),
          ),
        ],
      ),
      if (selected.isEmpty) _empty('No tasks for this day'),
      for (final task in selected) _row(task, showDate: false),
      if (unscheduled.isNotEmpty) ...[
        const Divider(),
        const Text(
          'No due date',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        for (final task in unscheduled) _row(task, showDate: false),
      ],
    ];
  }

  Widget _board(List<TodoItem> items) => Padding(
    padding: const EdgeInsets.all(AppSpacing.md),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final stage in TaskStage.values)
          Expanded(child: _lane(stage, items, compact: false)),
      ],
    ),
  );

  Widget _lane(TaskStage stage, List<TodoItem> items, {required bool compact}) {
    final lane = items.where((t) => t.stage == stage).toList();
    return DragTarget<(String, TodoItem)>(
      key: ValueKey('lane-${stage.name}'),
      onWillAcceptWithDetails: (d) =>
          editable && d.data.$1 == widget.node.id && d.data.$2.stage != stage,
      onAcceptWithDetails: (d) {
        final current = data.items
            .where((t) => t.id == d.data.$2.id)
            .firstOrNull;
        if (current != null && d.data.$1 == widget.node.id) {
          _change(current.copyWith(stage: stage));
        }
      },
      builder: (_, incoming, _) => Container(
        margin: const EdgeInsets.all(AppSpacing.xs),
        padding: const EdgeInsets.all(AppSpacing.sm),
        decoration: BoxDecoration(
          color: tokens.text.withValues(alpha: incoming.isEmpty ? .05 : .13),
          borderRadius: BorderRadius.circular(AppRadius.control),
          border: incoming.isEmpty
              ? null
              : Border.all(color: tokens.accent, width: AppBorder.focus),
        ),
        child: Column(
          mainAxisSize: compact ? MainAxisSize.min : MainAxisSize.max,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${stage.label}  ${lane.length}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                IconButton(
                  tooltip: 'Add to ${stage.label}',
                  onPressed: editable ? () => _edit(stage: stage) : null,
                  icon: const Icon(LucideIcons.plus),
                ),
              ],
            ),
            if (compact) ...[
              for (final t in lane) _ticket(t),
            ] else
              Expanded(
                child: lane.isEmpty
                    ? _empty('No tasks')
                    : ListView.builder(
                        primary: false,
                        itemCount: lane.length,
                        itemBuilder: (_, i) => _ticket(lane[i]),
                      ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _ticket(TodoItem task) {
    final card = Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Material(
        borderRadius: BorderRadius.circular(AppRadius.control),
        elevation: data.hasShadow ? 2 : 0,
        shadowColor: tokens.raisedShadow,
        color: Color.lerp(
          tokens.panelElevated,
          tokens.text,
          Theme.of(context).brightness == Brightness.dark ? .115 : 0,
        ),
        child: TextButton(
          style: TextButton.styleFrom(
            alignment: Alignment.centerLeft,
            padding: const EdgeInsets.all(AppSpacing.lg),
            disabledForegroundColor: tokens.text,
          ),
          onPressed: editable ? () => _edit(item: task) : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                task.text,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  decoration: task.isDone ? TextDecoration.lineThrough : null,
                ),
              ),
              if (task.dueDate != null || task.priority != TodoPriority.none)
                const SizedBox(height: AppSpacing.sm),
              if (task.dueDate != null)
                Text(
                  task.dueDate!,
                  style: const TextStyle(fontSize: AppTypography.labelSize),
                ),
              if (task.priority != TodoPriority.none)
                Text(
                  '${task.priority.label} priority',
                  style: const TextStyle(fontSize: AppTypography.labelSize),
                ),
            ],
          ),
        ),
      ),
    );
    if (!editable) return card;
    final feedback = Transform.rotate(
      angle: MediaQuery.disableAnimationsOf(context) ? 0 : -.035,
      child: Material(
        color: tokens.panelElevated,
        elevation: 7,
        borderRadius: BorderRadius.circular(AppRadius.control),
        child: SizedBox(
          width: 164,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Text(
              task.text,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: tokens.text),
            ),
          ),
        ),
      ),
    );
    final touch =
        Theme.of(context).platform == TargetPlatform.android ||
        Theme.of(context).platform == TargetPlatform.iOS;
    final drag = (widget.node.id, task);
    final ghost = Opacity(opacity: .32, child: card);
    return touch
        ? LongPressDraggable(
            data: drag,
            feedback: feedback,
            childWhenDragging: ghost,
            child: card,
          )
        : Draggable(
            data: drag,
            feedback: feedback,
            childWhenDragging: ghost,
            child: card,
          );
  }
}
