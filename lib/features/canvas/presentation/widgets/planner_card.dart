import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:uuid/uuid.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import '../../domain/planner_tasks.dart';
import '../../state/document_nodes_provider.dart';
import 'planner_task_dialog.dart';
import 'planner_timer.dart';

part 'planner_views.dart';

extension _PlannerLabel on PlannerView {
  String get label => switch (this) {
    PlannerView.calendar => 'Calendar',
    PlannerView.kanban => 'Kanban',
    PlannerView.agenda => 'Agenda',
    PlannerView.checklist => 'Checklist',
    PlannerView.focus => 'Focus Timer',
  };
  IconData get icon => switch (this) {
    PlannerView.calendar => LucideIcons.calendarDays,
    PlannerView.kanban => LucideIcons.kanban,
    PlannerView.agenda => LucideIcons.listOrdered,
    PlannerView.checklist => LucideIcons.clipboardList,
    PlannerView.focus => LucideIcons.timer,
  };
}

String _title(TodoListPayload p) =>
    p.title.trim().isEmpty ? p.plannerView!.label : p.title;

class PlannerNode extends ConsumerStatefulWidget {
  const PlannerNode({
    super.key,
    required this.node,
    required this.editable,
    this.panel = false,
  });
  final CanvasNode node;
  final bool editable;
  final bool panel;

  @override
  ConsumerState<PlannerNode> createState() => _PlannerNodeState();
}

final _calendarDay = StateProvider.autoDispose.family<DateTime, String>(
  (ref, id) => DateUtils.dateOnly(DateTime.now()),
);

class _PlannerNodeState extends ConsumerState<PlannerNode> {
  DateTime get day => ref.read(_calendarDay(widget.node.id));
  bool forward = true;
  bool turnPage = false;
  TodoListPayload get data => widget.node.planner;
  AppTokens get tokens => context.appTokens;
  bool get editable => widget.editable && !widget.node.locked;
  PlannerTasks? get latest {
    if (!mounted || !editable) return null;
    final nodes = ref.read(documentNodesProvider);
    final current = nodes
        .where((n) => n.id == widget.node.id && n.isPlanner && !n.locked)
        .firstOrNull;
    return current == null ? null : PlannerTasks(nodes, current);
  }

  void _settings(TodoListPayload payload) {
    final current = latest?.current;
    if (current == null) return;
    ref
        .read(documentNodesProvider.notifier)
        .updateNode(current.copyWith(payload: payload));
  }

  void _commit(List<CanvasNode> nodes, String label) {
    if (nodes.isEmpty) {
      showUiToast(
        context,
        'Check that all linked planners are unlocked and try again.',
      );
      return;
    }
    ref
        .read(documentNodesProvider.notifier)
        .updateNodes(nodes, historyName: label);
  }

  Future<void> _link(String id) async {
    final ok = await showUiConfirmationDialog(
      context: context,
      title: 'Share tasks?',
      message:
          'Combine both lists. Changes to tasks will appear on all linked cards. Titles, views and filters stay separate.',
      confirmLabel: 'Share tasks',
    );
    final tasks = latest;
    if (ok != true || tasks == null) return;
    final target = tasks.candidates.where((n) => n.id == id).firstOrNull;
    if (target != null) _commit(tasks.link(target), 'Link planners');
  }

  void _change(TodoItem task, {bool create = false, bool delete = false}) {
    final tasks = latest;
    if (tasks == null) return;
    _commit(
      tasks.change(task, create: create, delete: delete),
      delete
          ? 'Delete task'
          : create
          ? 'Add task'
          : 'Edit task',
    );
  }

  Future<void> _edit({TodoItem? item, TaskStage stage = TaskStage.todo}) async {
    if (!editable) return;
    final task =
        item ??
        TodoItem(
          id: const Uuid().v4(),
          text: '',
          dueDate: data.plannerView == PlannerView.calendar
              ? plannerDate(day)
              : null,
        ).copyWith(stage: stage);
    final result = await showDialog<Object>(
      context: context,
      builder: (_) => PlannerTaskDialog(task: task, creating: item == null),
    );
    if (!mounted || result == null || !editable) return;
    if (result == PlannerDeletion.confirmed) {
      _change(task, delete: true);
    } else if (result is TodoItem) {
      _change(result, create: item == null);
      if (result.dueDate != null && data.plannerView == PlannerView.calendar) {
        final date = DateTime.tryParse(result.dueDate!);
        if (date != null) _selectDay(date);
      }
    }
  }

  void _selectDay(DateTime date) {
    setState(() {
      turnPage = !DateUtils.isSameMonth(day, date);
      forward = date.isAfter(day);
    });
    ref.read(_calendarDay(widget.node.id).notifier).state = date;
  }

  @override
  Widget build(BuildContext context) {
    final p = data;
    final view = p.plannerView!;
    if (view == PlannerView.calendar) ref.watch(_calendarDay(widget.node.id));
    final items = p.items
        .where(
          (i) => switch (p.filterMode) {
            'active' => !i.isDone,
            'completed' || 'done' => i.isDone,
            _ => true,
          },
        )
        .toList();
    final done = p.items.where((i) => i.isDone).length;
    final base = Theme.of(context);
    final theme = base.copyWith(
      visualDensity: VisualDensity.standard,
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: tokens.text,
          minimumSize: const Size.square(AppControlSize.minimumHitTarget),
          iconSize: AppIconSize.large,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: tokens.text,
          minimumSize: const Size(44, 44),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.control),
          ),
        ),
      ),
    );
    if (widget.panel) {
      final tasks = PlannerTasks(ref.watch(documentNodesProvider), widget.node);
      return Theme(
        data: theme,
        child: Material(type: MaterialType.transparency, child: _panel(tasks)),
      );
    }
    final paper = Color.alphaBlend(
      p.backgroundColor.withValues(alpha: .07),
      tokens.panelElevated.withValues(alpha: 1),
    );
    final radius = BorderRadius.circular(
      p.cornerRadius.clamp(0, AppRadius.dialog),
    );
    return Theme(
      data: theme,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: paper,
          borderRadius: radius,
          boxShadow: p.hasShadow
              ? [
                  BoxShadow(
                    color: Color.lerp(paper, tokens.text, .23)!,
                    offset: const Offset(0, 2),
                  ),
                  BoxShadow(
                    color: tokens.raisedShadow,
                    offset: const Offset(0, 5),
                    blurRadius: 7,
                  ),
                ]
              : null,
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: Material(
            color: paper,
            child: DefaultTextStyle(
              style: base.textTheme.bodyMedium!.copyWith(
                color: tokens.text,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
              child: Column(
                children: [
                  if (view == PlannerView.calendar && p.hasShadow) _binding(),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: p.hasShadow
                          ? LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Color.lerp(
                                  paper,
                                  view == PlannerView.calendar
                                      ? tokens.info
                                      : tokens.text,
                                  view == PlannerView.calendar ? .22 : .09,
                                )!,
                                paper,
                              ],
                            )
                          : null,
                      border: Border(
                        bottom: BorderSide(
                          color: p.borderColor.withValues(alpha: .28),
                        ),
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.only(
                        left: AppSpacing.lg,
                        right: AppSpacing.xs,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            view.icon,
                            size: AppIconSize.large,
                            color: tokens.text,
                          ),
                          const SizedBox(width: AppSpacing.md),
                          Expanded(
                            child: Text(
                              _title(p),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: AppTypography.sectionHeadingSize,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          if (p.plannerGroup.isNotEmpty &&
                              ref
                                  .watch(documentNodesProvider)
                                  .any(
                                    (n) =>
                                        n.id != widget.node.id &&
                                        n.isPlanner &&
                                        n.planner.plannerGroup ==
                                            p.plannerGroup,
                                  ))
                            const Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: AppSpacing.md,
                              ),
                              child: Icon(
                                LucideIcons.link,
                                size: AppIconSize.regular,
                                semanticLabel: 'Shared tasks',
                              ),
                            ),
                          if (p.showProgressBar)
                            Text(
                              '$done/${p.items.length}',
                              semanticsLabel:
                                  '$done of ${p.items.length} tasks complete',
                            ),
                          IconButton(
                            tooltip: 'Add task',
                            onPressed: editable ? () => _edit() : null,
                            icon: const Icon(LucideIcons.plus),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (p.showProgressBar)
                    LinearProgressIndicator(
                      value: p.items.isEmpty ? 0 : done / p.items.length,
                      minHeight: 3,
                      color: tokens.accent,
                      backgroundColor: tokens.panelBorder,
                    ),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, box) {
                        if (view == PlannerView.kanban && box.maxWidth >= 534) {
                          return _board(items);
                        }
                        return ListView(
                          primary: false,
                          padding: const EdgeInsets.all(AppSpacing.md),
                          children: switch (view) {
                            PlannerView.calendar => _calendar(items),
                            PlannerView.kanban => [
                              for (final s in TaskStage.values)
                                _lane(s, items, compact: true),
                            ],
                            PlannerView.agenda => _agenda(items),
                            PlannerView.focus => [
                              PlannerTimer(
                                session: p.session,
                                onChange: editable
                                    ? (s) =>
                                          _settings(data.copyWith(session: s))
                                    : null,
                              ),
                              for (final task in items) _row(task),
                            ],
                            PlannerView.checklist => [
                              if (items.isEmpty)
                                _empty()
                              else
                                for (final task in items) ...[
                                  _row(task),
                                  const Divider(height: 1),
                                ],
                            ],
                          },
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _panel(PlannerTasks tasks) {
    final p = data;
    final peers = tasks.group(widget.node).skip(1).toList();
    final options = tasks.candidates
        .where((n) => !tasks.group(n).any((m) => m.locked))
        .toList();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Planner', style: Theme.of(context).textTheme.titleMedium),
        if (p.plannerView == PlannerView.calendar)
          Text(MaterialLocalizations.of(context).formatMediumDate(day)),
        const SizedBox(height: AppSpacing.md),
        _PlannerTitle(
          value: p.title,
          hint: p.plannerView!.label,
          onChanged: editable
              ? (s) => _settings(data.copyWith(title: s))
              : null,
        ),
        const SizedBox(height: AppSpacing.md),
        DropdownButtonFormField<PlannerView>(
          key: ValueKey(p.plannerView),
          initialValue: p.plannerView,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'View'),
          items: [
            for (final v in PlannerView.values)
              DropdownMenuItem(value: v, child: Text(v.label)),
          ],
          onChanged: editable
              ? (v) => _settings(p.copyWith(plannerView: v))
              : null,
        ),
        const SizedBox(height: AppSpacing.md),
        DropdownButtonFormField<String>(
          key: ValueKey('filter-${p.filterMode}'),
          initialValue: const ['active', 'completed'].contains(p.filterMode)
              ? p.filterMode
              : 'all',
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Show tasks'),
          items: [
            for (final (id, label) in [
              ('all', 'All'),
              ('active', 'Active'),
              ('completed', 'Done'),
            ])
              DropdownMenuItem(value: id, child: Text(label)),
          ],
          onChanged: editable
              ? (v) => _settings(p.copyWith(filterMode: v))
              : null,
        ),
        if (p.plannerView == PlannerView.focus) ...[
          const SizedBox(height: AppSpacing.md),
          DropdownButtonFormField<int>(
            key: ValueKey(p.session.minutes),
            initialValue: p.session.minutes,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Session length'),
            items: [
              for (final n in FocusSession.durations)
                DropdownMenuItem(value: n, child: Text('$n minutes')),
            ],
            onChanged: editable
                ? (n) {
                    if (n != null && n != p.session.minutes) {
                      _settings(p.copyWith(session: FocusSession(minutes: n)));
                    }
                  }
                : null,
          ),
          if (p.session.endsAt != null || p.session.pausedSeconds != null)
            const Text('Changing the length resets this session.'),
          PlannerTimer(
            session: p.session,
            compact: true,
            onChange: editable
                ? (s) => _settings(data.copyWith(session: s))
                : null,
          ),
        ],
        for (final (name, value, update) in <(String, bool, TodoListPayload)>[
          if (p.plannerView == PlannerView.calendar)
            (
              'Monday first',
              p.mondayFirst,
              p.copyWith(mondayFirst: !p.mondayFirst),
            ),
          (
            'Progress',
            p.showProgressBar,
            p.copyWith(showProgressBar: !p.showProgressBar),
          ),
          ('Paper depth', p.hasShadow, p.copyWith(hasShadow: !p.hasShadow)),
        ])
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(name),
            value: value,
            onChanged: editable ? (_) => _settings(update) : null,
          ),
        const Divider(),
        if (peers.isNotEmpty) ...[
          Text(
            'Sharing with ${peers.map((n) => _title(n.planner)).join(', ')}',
          ),
          TextButton.icon(
            onPressed: editable
                ? () => _commit(tasks.unlink(), 'Separate planner tasks')
                : null,
            icon: const Icon(LucideIcons.unlink),
            label: const Text('Keep separate copy'),
          ),
        ] else if (options.isNotEmpty)
          PopupMenuButton<String>(
            tooltip: 'Share tasks with',
            enabled: editable,
            onSelected: _link,
            itemBuilder: (_) => [
              for (final (index, n) in options.indexed)
                PopupMenuItem(
                  value: n.id,
                  child: Text(
                    '${index + 1}. ${_title(n.planner)} (${n.planner.items.length})',
                  ),
                ),
            ],
            child: const SizedBox(
              height: 48,
              child: Row(
                children: [
                  Icon(LucideIcons.link, size: AppIconSize.regular),
                  SizedBox(width: AppSpacing.md),
                  Expanded(child: Text('Share tasks with')),
                ],
              ),
            ),
          )
        else
          const Text(
            'Add or unlock another planner on this page to share tasks.',
          ),
        const Divider(),
        TextButton.icon(
          onPressed: editable ? () => _edit() : null,
          icon: const Icon(LucideIcons.plus),
          label: const Text('Add task'),
        ),
        for (final item in p.items) _row(item),
      ],
    );
  }
}

class _PlannerTitle extends StatefulWidget {
  const _PlannerTitle({
    required this.value,
    required this.hint,
    required this.onChanged,
  });
  final String value;
  final String hint;
  final ValueChanged<String>? onChanged;
  @override
  State<_PlannerTitle> createState() => _PlannerTitleState();
}

class _PlannerTitleState extends State<_PlannerTitle> {
  late final controller = TextEditingController(text: widget.value);
  late final focus = FocusNode()..addListener(_save);

  void _save() {
    if (!focus.hasFocus && widget.value != controller.text.trim()) {
      widget.onChanged?.call(controller.text.trim());
    }
  }

  @override
  void didUpdateWidget(_PlannerTitle oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value && !focus.hasFocus) {
      controller.text = widget.value;
    }
  }

  @override
  void dispose() {
    focus.dispose();
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    focusNode: focus,
    enabled: widget.onChanged != null,
    decoration: InputDecoration(labelText: 'Card title', hintText: widget.hint),
    onTapOutside: (_) => focus.unfocus(),
    onSubmitted: (_) => focus.unfocus(),
  );
}
