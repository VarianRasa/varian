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
import 'planner_calendar_view.dart';
import 'planner_kanban_board.dart';
import 'planner_shared.dart';
import 'planner_task_dialog.dart' show plannerDate;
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
  Size get companionSize => switch (this) {
    PlannerView.kanban => const Size(920, 540),
    PlannerView.calendar => const Size(420, 660),
    PlannerView.focus => const Size(398, 520),
    PlannerView.agenda || PlannerView.checklist => const Size(398, 460),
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
  TaskStage? _creatingStage;
  bool _creatingInline = false;
  String? _editingTaskId;
  bool _showKanbanFilters = false;
  bool _editingBoardTitle = false;
  TextEditingController? _boardTitleController;
  FocusNode? _boardTitleFocus;
  final _quickAddController = TextEditingController();

  TodoListPayload get data => widget.node.planner;
  AppTokens get tokens => context.appTokens;
  bool get editable => widget.editable && !widget.node.locked;

  @override
  void dispose() {
    _boardTitleFocus?.dispose();
    _boardTitleController?.dispose();
    _quickAddController.dispose();
    super.dispose();
  }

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

  void _beginBoardTitleEdit() {
    if (!editable) return;
    _boardTitleController?.dispose();
    _boardTitleFocus?.dispose();
    _boardTitleController = TextEditingController(text: data.title);
    _boardTitleFocus = FocusNode()
      ..addListener(() {
        if (!(_boardTitleFocus?.hasFocus ?? true) && mounted) {
          _commitBoardTitleEdit();
        }
      });
    setState(() => _editingBoardTitle = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _boardTitleFocus?.requestFocus();
    });
  }

  void _commitBoardTitleEdit() {
    if (!_editingBoardTitle) return;
    final nextTitle = (_boardTitleController?.text ?? '').trim();
    if (nextTitle != data.title) {
      _settings(data.copyWith(title: nextTitle));
    }
    setState(() => _editingBoardTitle = false);
  }

  void _startInlineCreate({TaskStage stage = TaskStage.todo}) {
    if (!editable) return;
    setState(() {
      _creatingStage = stage;
      _creatingInline = true;
      _editingTaskId = null;
    });
  }

  void _startInlineEdit(String taskId) {
    if (!editable) return;
    setState(() {
      _creatingStage = null;
      _creatingInline = false;
      _editingTaskId = taskId;
    });
  }

  void _cancelInlineEdit() {
    setState(() {
      _creatingStage = null;
      _creatingInline = false;
      _editingTaskId = null;
    });
  }

  void _duplicateTask(TodoItem task) {
    _change(
      task.copyWith(id: const Uuid().v4(), text: '${task.text} (copy)'),
      create: true,
    );
  }

  Future<void> _link(String id, {bool confirm = true}) async {
    if (confirm) {
      final ok = await showUiConfirmationDialog(
        context: context,
        title: 'Share tasks?',
        message:
            'Combine both lists. Changes to tasks will appear on all linked cards. Titles, views and filters stay separate.',
        confirmLabel: 'Share tasks',
      );
      if (ok != true) return;
    }
    final tasks = latest;
    if (tasks == null) return;
    final target = tasks.candidates.where((n) => n.id == id).firstOrNull;
    if (target != null) _commit(tasks.link(target), 'Link planners');
  }

  void _spawnLinkedCompanion(PlannerView view) {
    final tasks = latest;
    if (tasks == null) return;
    final current = tasks.current;
    final members = tasks.group(current);
    final groupId = current.planner.plannerGroup.isNotEmpty
        ? current.planner.plannerGroup
        : const Uuid().v4();
    final size = view.companionSize;
    final companion = CanvasNode(
      id: const Uuid().v4(),
      pageId: current.pageId,
      type: NodeType.todoList,
      x: current.x + current.width + 28,
      y: current.y,
      width: size.width,
      height: size.height,
      payload: TodoListPayload(
        title: '',
        plannerView: view,
        plannerGroup: groupId,
        items: List<TodoItem>.from(current.planner.items),
        backgroundColor: current.planner.backgroundColor,
        accentColor: current.planner.accentColor,
        borderColor: current.planner.borderColor,
      ),
    );
    final notifier = ref.read(documentNodesProvider.notifier);
    final updatedMembers = current.planner.plannerGroup.isEmpty
        ? [
            for (final m in members)
              m.copyWith(payload: m.planner.copyWith(plannerGroup: groupId)),
          ]
        : const <CanvasNode>[];
    if (updatedMembers.isNotEmpty) {
      notifier.updateNodes(updatedMembers, historyName: 'Share planner tasks');
    }
    notifier.addNode(companion);
    showUiToast(context, 'Added linked ${view.label}');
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

  void _quickAddChecklist(String raw) {
    final text = raw.trim();
    if (text.isEmpty || !editable) return;
    _quickAddController.clear();
    _change(TodoItem(id: const Uuid().v4(), text: text), create: true);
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
    final allNodes = ref.watch(documentNodesProvider);
    final tasksHelper = PlannerTasks(allNodes, widget.node);
    if (widget.panel) {
      return Theme(
        data: theme,
        child: Material(
          type: MaterialType.transparency,
          child: _panel(tasksHelper),
        ),
      );
    }

    final palette = PlannerPalette.of(context, tokens, p.backgroundColor);
    final peers = tasksHelper.group(widget.node).skip(1).toList();
    final linkOptions = tasksHelper.candidates
        .where(
          (n) =>
              n.planner.plannerGroup.isEmpty ||
              n.planner.plannerGroup != p.plannerGroup,
        )
        .where((n) => !tasksHelper.group(n).any((m) => m.locked))
        .toList();

    final radius = BorderRadius.circular(
      p.cornerRadius.clamp(0, AppRadius.dialog),
    );
    return Theme(
      data: theme,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: palette.boardSurface,
          borderRadius: radius,
          border: Border.all(color: palette.trayBorder),
          boxShadow: p.hasShadow && !palette.highContrast
              ? [
                  BoxShadow(
                    color: palette.trayShadow,
                    offset: const Offset(0, 4),
                    blurRadius: 12,
                  ),
                ]
              : null,
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: Material(
            color: palette.boardSurface,
            child: DefaultTextStyle(
              style: base.textTheme.bodyMedium!.copyWith(
                color: tokens.text,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
              child: Column(
                children: [
                  if (view == PlannerView.calendar && p.hasShadow)
                    _binding(palette),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: palette.trayTop,
                      border: Border(
                        bottom: BorderSide(color: palette.divider),
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.only(
                        left: AppSpacing.lg,
                        right: AppSpacing.xs,
                        top: 2,
                        bottom: 2,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            view.icon,
                            size: AppIconSize.large,
                            color: tokens.text,
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: _editingBoardTitle
                                ? TextField(
                                    controller: _boardTitleController,
                                    focusNode: _boardTitleFocus,
                                    onSubmitted: (_) => _commitBoardTitleEdit(),
                                    onTapOutside: (_) =>
                                        _commitBoardTitleEdit(),
                                    style: const TextStyle(
                                      fontSize:
                                          AppTypography.sectionHeadingSize,
                                      fontWeight: FontWeight.w700,
                                    ),
                                    decoration: InputDecoration(
                                      isDense: true,
                                      hintText: view.label,
                                      border: InputBorder.none,
                                      enabledBorder: InputBorder.none,
                                      focusedBorder: InputBorder.none,
                                      contentPadding: EdgeInsets.zero,
                                    ),
                                  )
                                : GestureDetector(
                                    onTap: editable
                                        ? _beginBoardTitleEdit
                                        : null,
                                    child: Text(
                                      _title(p),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize:
                                            AppTypography.sectionHeadingSize,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: -0.2,
                                      ),
                                    ),
                                  ),
                          ),
                          if (editable)
                            _PlannerSyncMenuButton(
                              currentView: view,
                              peers: peers,
                              linkOptions: linkOptions,
                              tokens: tokens,
                              palette: palette,
                              onLinkExisting: (id) => _link(id, confirm: false),
                              onUnlink: () => _commit(
                                tasksHelper.unlink(),
                                'Separate planner tasks',
                              ),
                              onSpawnCompanion: _spawnLinkedCompanion,
                              onSwitchView: (next) =>
                                  _settings(p.copyWith(plannerView: next)),
                            )
                          else if (peers.isNotEmpty)
                            const Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: AppSpacing.xs,
                              ),
                              child: Icon(
                                LucideIcons.link2,
                                size: AppIconSize.regular,
                                semanticLabel: 'Shared tasks',
                              ),
                            ),
                          if (view == PlannerView.kanban)
                            IconButton(
                              tooltip: _showKanbanFilters
                                  ? 'Hide filters'
                                  : 'Search and filter',
                              constraints: const BoxConstraints(
                                minWidth: 36,
                                minHeight: 36,
                              ),
                              padding: EdgeInsets.zero,
                              onPressed: () => setState(
                                () => _showKanbanFilters = !_showKanbanFilters,
                              ),
                              icon: Icon(
                                LucideIcons.slidersHorizontal,
                                size: AppIconSize.regular,
                                color: _showKanbanFilters
                                    ? tokens.accent
                                    : tokens.textMuted,
                              ),
                            ),
                          if (p.showProgressBar)
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.xs,
                              ),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: palette.countBg,
                                  borderRadius: BorderRadius.circular(
                                    AppRadius.control,
                                  ),
                                ),
                                child: Text(
                                  '$done/${p.items.length}',
                                  semanticsLabel:
                                      '$done of ${p.items.length} tasks complete',
                                  style: TextStyle(
                                    fontSize: AppTypography.compactMetadataSize,
                                    fontWeight: FontWeight.w600,
                                    color: palette.countFg,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          IconButton(
                            tooltip: 'Add task',
                            constraints: const BoxConstraints(
                              minWidth: 36,
                              minHeight: 36,
                            ),
                            padding: EdgeInsets.zero,
                            onPressed: editable
                                ? () =>
                                      _startInlineCreate(stage: TaskStage.todo)
                                : null,
                            icon: const Icon(LucideIcons.plus),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (p.showProgressBar)
                    LinearProgressIndicator(
                      value: p.items.isEmpty ? 0 : done / p.items.length,
                      minHeight: 2.5,
                      color: tokens.accent,
                      backgroundColor: palette.divider,
                    ),
                  Expanded(
                    child: switch (view) {
                      PlannerView.kanban => PlannerKanbanBoard(
                        nodeId: widget.node.id,
                        items: items,
                        allItems: p.items,
                        editable: editable,
                        hasShadow: p.hasShadow,
                        baseTint: p.backgroundColor,
                        creatingStage: _creatingStage,
                        editingTaskId: _editingTaskId,
                        showFilters: _showKanbanFilters,
                        onStartCreate: (s) => _startInlineCreate(stage: s),
                        onStartEdit: _startInlineEdit,
                        onCancelEdit: _cancelInlineEdit,
                        onCreateTask: (task) => _change(task, create: true),
                        onUpdateTask: _change,
                        onDeleteTask: (task) => _change(task, delete: true),
                        onDuplicateTask: _duplicateTask,
                      ),
                      PlannerView.calendar => PlannerCalendarView(
                        nodeId: widget.node.id,
                        items: items,
                        allItems: p.items,
                        selectedDay: day,
                        mondayFirst: p.mondayFirst,
                        editable: editable,
                        hasShadow: p.hasShadow,
                        turnPage: turnPage,
                        forward: forward,
                        baseTint: p.backgroundColor,
                        creatingInline: _creatingInline,
                        editingTaskId: _editingTaskId,
                        onSelectDay: _selectDay,
                        onStartCreate: () => _startInlineCreate(),
                        onStartEdit: _startInlineEdit,
                        onCancelEdit: _cancelInlineEdit,
                        onCreateTask: (task) => _change(task, create: true),
                        onUpdateTask: _change,
                        onDeleteTask: (task) => _change(task, delete: true),
                      ),
                      PlannerView.agenda => ColoredBox(
                        color: palette.boardSurface,
                        child: ListView(
                          primary: false,
                          padding: const EdgeInsets.all(AppSpacing.md),
                          children: _agenda(items, palette),
                        ),
                      ),
                      PlannerView.checklist => ColoredBox(
                        color: palette.boardSurface,
                        child: ListView(
                          primary: false,
                          padding: const EdgeInsets.all(AppSpacing.md),
                          children: _checklist(items, palette),
                        ),
                      ),
                      PlannerView.focus => ColoredBox(
                        color: palette.boardSurface,
                        child: ListView(
                          primary: false,
                          padding: const EdgeInsets.all(AppSpacing.md),
                          children: _focus(items, p.session, palette),
                        ),
                      ),
                    },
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
    final palette = PlannerPalette.of(context, tokens, p.backgroundColor);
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
                      _settings(
                        p.copyWith(
                          session: FocusSession(
                            minutes: n,
                            taskId: p.session.taskId,
                          ),
                        ),
                      );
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
        // Inline add & edit inside the inspector panel for ALL planner views.
        if (_creatingInline)
          PlannerInlineTaskEditor(
            key: const ValueKey('panel-create'),
            initialTask: TodoItem(
              id: const Uuid().v4(),
              text: '',
              dueDate: p.plannerView == PlannerView.calendar
                  ? plannerDate(day)
                  : null,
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
          )
        else
          TextButton.icon(
            onPressed: editable ? () => _startInlineCreate() : null,
            icon: const Icon(LucideIcons.plus),
            label: const Text('Add task'),
          ),
        for (final item in p.items)
          _editingTaskId == item.id
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                  child: PlannerInlineTaskEditor(
                    key: ValueKey('panel-edit-${item.id}'),
                    initialTask: item,
                    creating: false,
                    tokens: tokens,
                    palette: palette,
                    onCancel: _cancelInlineEdit,
                    onSave: (updated) {
                      _change(updated);
                      _cancelInlineEdit();
                    },
                    onDelete: () {
                      _change(item, delete: true);
                      _cancelInlineEdit();
                    },
                  ),
                )
              : _row(item),
      ],
    );
  }
}

class _PlannerSyncMenuButton extends StatelessWidget {
  const _PlannerSyncMenuButton({
    required this.currentView,
    required this.peers,
    required this.linkOptions,
    required this.tokens,
    required this.palette,
    required this.onLinkExisting,
    required this.onUnlink,
    required this.onSpawnCompanion,
    required this.onSwitchView,
  });

  final PlannerView currentView;
  final List<CanvasNode> peers;
  final List<CanvasNode> linkOptions;
  final AppTokens tokens;
  final PlannerPalette palette;
  final ValueChanged<String> onLinkExisting;
  final VoidCallback onUnlink;
  final ValueChanged<PlannerView> onSpawnCompanion;
  final ValueChanged<PlannerView> onSwitchView;

  @override
  Widget build(BuildContext context) {
    final synced = peers.isNotEmpty;
    return PopupMenuButton<String>(
      tooltip: synced
          ? 'Synced with ${peers.length} ${peers.length == 1 ? 'card' : 'cards'}'
          : 'Sync and integrate tools',
      constraints: const BoxConstraints(minWidth: 210),
      padding: EdgeInsets.zero,
      onSelected: (value) {
        if (value == 'unlink') {
          onUnlink();
        } else if (value.startsWith('link:')) {
          onLinkExisting(value.substring(5));
        } else if (value.startsWith('spawn:')) {
          final target = PlannerView.values
              .where((v) => v.name == value.substring(6))
              .firstOrNull;
          if (target != null) onSpawnCompanion(target);
        } else if (value.startsWith('switch:')) {
          final target = PlannerView.values
              .where((v) => v.name == value.substring(7))
              .firstOrNull;
          if (target != null) onSwitchView(target);
        }
      },
      itemBuilder: (_) => [
        if (synced) ...[
          PopupMenuItem(
            enabled: false,
            height: 30,
            child: Text(
              'Synced with ${peers.map((n) => _title(n.planner)).join(', ')}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: AppTypography.compactMetadataSize,
                fontWeight: FontWeight.w600,
                color: tokens.success,
              ),
            ),
          ),
          const PopupMenuItem(
            value: 'unlink',
            height: 34,
            child: Row(
              children: [
                Icon(LucideIcons.unlink, size: 14),
                SizedBox(width: AppSpacing.sm),
                Text('Keep separate copy'),
              ],
            ),
          ),
          const PopupMenuDivider(height: 8),
        ],
        if (linkOptions.isNotEmpty && !synced) ...[
          PopupMenuItem(
            enabled: false,
            height: 26,
            child: Text(
              'LINK EXISTING',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: tokens.textMuted,
                letterSpacing: 0.4,
              ),
            ),
          ),
          for (final n in linkOptions)
            PopupMenuItem(
              value: 'link:${n.id}',
              height: 34,
              child: Row(
                children: [
                  Icon(n.planner.plannerView!.icon, size: 14),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      '${_title(n.planner)} (${n.planner.items.length})',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          const PopupMenuDivider(height: 8),
        ],
        PopupMenuItem(
          enabled: false,
          height: 26,
          child: Text(
            'ADD LINKED CARD',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: tokens.textMuted,
              letterSpacing: 0.4,
            ),
          ),
        ),
        for (final v in PlannerView.values)
          if (v != currentView)
            PopupMenuItem(
              value: 'spawn:${v.name}',
              height: 34,
              child: Row(
                children: [
                  Icon(v.icon, size: 14),
                  const SizedBox(width: AppSpacing.sm),
                  Text('New linked ${v.label}'),
                ],
              ),
            ),
        const PopupMenuDivider(height: 8),
        PopupMenuItem(
          enabled: false,
          height: 26,
          child: Text(
            'SWITCH VIEW',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: tokens.textMuted,
              letterSpacing: 0.4,
            ),
          ),
        ),
        for (final v in PlannerView.values)
          if (v != currentView)
            PopupMenuItem(
              value: 'switch:${v.name}',
              height: 34,
              child: Row(
                children: [
                  Icon(v.icon, size: 14, color: tokens.textMuted),
                  const SizedBox(width: AppSpacing.sm),
                  Text(v.label),
                ],
              ),
            ),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: synced ? 6 : 4,
            vertical: 3,
          ),
          decoration: synced
              ? BoxDecoration(
                  color: tokens.success.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(AppRadius.control),
                  border: Border.all(
                    color: tokens.success.withValues(alpha: 0.45),
                  ),
                )
              : null,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                LucideIcons.link2,
                size: AppIconSize.regular,
                color: synced ? tokens.success : tokens.textMuted,
              ),
              if (synced) ...[
                const SizedBox(width: 3),
                Text(
                  '${peers.length}',
                  style: TextStyle(
                    fontSize: AppTypography.compactMetadataSize,
                    fontWeight: FontWeight.w700,
                    color: tokens.success,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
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
