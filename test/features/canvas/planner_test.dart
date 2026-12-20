import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/domain/planner_tasks.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_node_context_menu.dart';
import 'package:varian/features/canvas/presentation/widgets/planner_card.dart';
import 'package:varian/features/canvas/presentation/widgets/planner_task_dialog.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import '../../test_app.dart';

CanvasNode planner(PlannerView view, {List<TodoItem> items = const []}) =>
    CanvasNode(
      id: view.name,
      type: NodeType.todoList,
      x: 0,
      y: 0,
      width: 400,
      height: 580,
      payload: TodoListPayload(plannerView: view, items: items, title: ''),
    );

void main() {
  final today = plannerDate(DateTime.now());
  final task = TodoItem(id: 'a', text: 'Review draft', dueDate: today);
  final a = planner(PlannerView.calendar, items: [task]);
  final b = planner(
    PlannerView.kanban,
    items: [TodoItem(id: 'b', text: 'Export')],
  );

  test(
    'separate by default, linked edits survive reload, detach preserves tasks',
    () {
      final solo = PlannerTasks([a, b], a);
      expect(solo.change(task.copyWith(isDone: true)), hasLength(1));
      final linked = solo.link(b);
      expect(linked, hasLength(2));
      final reloaded = linked
          .map((n) => CanvasNode.fromJson(n.toJson()))
          .toList();
      final edited = PlannerTasks(
        reloaded,
        reloaded.first,
      ).change(task.copyWith(stage: TaskStage.doing));
      for (final node in edited) {
        final items = node.planner.clone().items;
        expect(items.length, 2);
        expect(items.last.stage, TaskStage.doing);
        expect(items.last.dueDate, today);
      }
      final split = PlannerTasks(edited, edited.first).unlink();
      expect(split.every((n) => n.planner.plannerGroup.isEmpty), isTrue);
      expect(
        PlannerTasks(
          split,
          split.first,
        ).change(task, delete: true).single.planner.items,
        hasLength(1),
      );
      expect(split.last.planner.items, hasLength(2));
      expect(TodoListPayload.fromJson({}).plannerView, isNull);
      expect(
        TodoListPayload.fromJson({'plannerView': 'future'}).plannerView,
        isNull,
      );
    },
  );

  test('link keeps conflicting copies and rejects other pages or locks', () {
    final fork = b.copyWith(
      payload: b.planner.copyWith(items: [task.copyWith(text: 'Revised')]),
    );
    final linked = PlannerTasks([a, fork], a).link(fork);
    expect(linked.first.planner.items.map((i) => i.id).toSet(), hasLength(2));
    expect(
      PlannerTasks([a, fork.copyWith(pageId: 'foreign')], a).candidates,
      isEmpty,
    );
    final locked = linked.first.copyWith(locked: true);
    expect(
      PlannerTasks([locked, linked.last], linked.last).change(task),
      isEmpty,
    );
    expect(
      PlannerTasks([locked, linked.last], linked.last).unlink().single.id,
      a.id,
    );
  });

  Future<ProviderContainer> mount(
    WidgetTester tester,
    List<CanvasNode> nodes, {
    double width = 660,
    bool panel = false,
    bool editable = true,
    Brightness brightness = Brightness.light,
    bool reduce = false,
  }) async {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    c.read(documentNodesProvider.notifier).setNodes(nodes);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: testApp(
          MediaQuery(
            data: MediaQueryData.fromView(
              tester.view,
            ).copyWith(disableAnimations: reduce),
            child: Center(
              child: SizedBox(
                width: width,
                height: 590,
                child: Consumer(
                  builder: (context, ref, _) {
                    final node = ref.watch(documentNodesProvider).first;
                    final card = PlannerNode(
                      key: ValueKey(node.id),
                      node: node,
                      editable: editable,
                      panel: panel,
                    );
                    return panel ? SingleChildScrollView(child: card) : card;
                  },
                ),
              ),
            ),
          ),
          data: AppTheme.themeForPalette(
            AppColorTheme.slate,
            brightness: brightness,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return c;
  }

  Future<void> tap(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pumpAndSettle();
  }

  testWidgets(
    'Calendar and settings share the selected day and planner metadata',
    (t) async {
      expect(CanvasNodeToolMetadata.labelForNode(a), 'Calendar');
      expect(CanvasNodeToolMetadata.labelForNode(b), 'Kanban');
      final c = ProviderContainer();
      addTearDown(c.dispose);
      final nodes = c.read(documentNodesProvider.notifier);
      nodes.setNodes([a, b]);
      await t.pumpWidget(
        UncontrolledProviderScope(
          container: c,
          child: testApp(
            Consumer(
              builder: (context, ref, _) {
                final node = ref.watch(documentNodesProvider).first;
                return Row(
                  children: [
                    SizedBox(
                      width: 390,
                      height: 580,
                      child: PlannerNode(node: node, editable: true),
                    ),
                    SizedBox(
                      width: 218,
                      child: SingleChildScrollView(
                        child: PlannerNode(
                          node: node,
                          editable: true,
                          panel: true,
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      await tap(t, find.text('12'));
      await tap(t, find.text('Add task').last);
      await t.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        ),
        'Review',
      );
      await tap(t, find.widgetWithText(FilledButton, 'Add task'));
      expect(
        c.read(documentNodesProvider).first.planner.items.last.dueDate,
        endsWith('-12'),
      );
    },
  );

  test('timer deadline survives reload, pausing and restart', () {
    final started = const FocusSession(minutes: 5).toggle(1000);
    final loaded = FocusSession.fromJson(started.toJson());
    expect(loaded.remaining(11000), 290);
    final paused = loaded.toggle(11000);
    expect(paused.remaining(101000), 290);
    final resumed = paused.toggle(101000);
    expect(resumed.remaining(391000), 0);
    expect(resumed.toggle(400000).remaining(400000), 300);
  });

  testWidgets('timer controls and session length persist on the card', (
    t,
  ) async {
    final c = await mount(
      t,
      [planner(PlannerView.focus)],
      panel: true,
      width: 232,
    );
    FocusSession session() =>
        c.read(documentNodesProvider).single.planner.session;
    await tap(t, find.text('25 minutes'));
    await tap(t, find.text('10 minutes').last);
    expect(session().minutes, 10);
    await tap(t, find.text('Start'));
    expect(session().endsAt, isNotNull);
    await tap(t, find.text('Pause'));
    expect(session().pausedSeconds, isNotNull);
    await tap(t, find.text('Resume'));
    expect(session().endsAt, isNotNull);
    await tap(t, find.byTooltip('Reset timer'));
    expect(session().endsAt, isNull);
    expect(find.text('10:00'), findsOneWidget);
  });

  testWidgets('settings link, toggle, undo and keep independent copy', (
    t,
  ) async {
    final c = await mount(t, [a, b], panel: true, width: 232);
    List<CanvasNode> nodes() => c.read(documentNodesProvider);
    await t.enterText(find.byType(TextField), 'Sprint');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pumpAndSettle();
    expect(nodes().first.planner.title, 'Sprint');
    await tap(t, find.text('Share tasks with'));
    await tap(t, find.textContaining('Kanban'));
    await tap(t, find.text('Share tasks'));
    expect(nodes().every((n) => n.planner.items.length == 2), isTrue);
    await tap(t, find.byTooltip('Complete Review draft'));
    expect(nodes().every((n) => n.planner.items.last.isDone), isTrue);
    c.read(documentNodesProvider.notifier).undo();
    await t.pumpAndSettle();
    expect(nodes().every((n) => !n.planner.items.last.isDone), isTrue);
    await tap(t, find.text('Keep separate copy'));
    await tap(t, find.byTooltip('Complete Review draft'));
    expect(nodes().first.planner.items.last.isDone, isTrue);
    expect(nodes().last.planner.items.last.isDone, isFalse);
    await tap(t, find.text('Monday first'));
    await tap(t, find.text('Progress'));
    await tap(t, find.text('Paper depth'));
    expect(nodes().first.planner.mondayFirst, isFalse);
    expect(nodes().first.planner.showProgressBar, isFalse);
    expect(nodes().first.planner.hasShadow, isFalse);
    await tap(t, find.byType(DropdownButtonFormField<PlannerView>));
    await tap(t, find.text('Agenda').last);
    expect(nodes().first.planner.plannerView, PlannerView.agenda);
    await tap(t, find.text('All').first);
    await tap(t, find.text('Active').last);
    expect(nodes().first.planner.filterMode, 'active');
  });

  testWidgets(
    'Kanban drag updates stage, edit status and priority, confirm delete',
    (t) async {
      final c = await mount(t, [b]);
      List<TodoItem> items() =>
          c.read(documentNodesProvider).first.planner.items;
      final target = find.byKey(const ValueKey('lane-doing'));
      final drag = await t.startGesture(t.getCenter(find.text('Export')));
      await t.pump(const Duration(milliseconds: 600));
      await drag.moveTo(t.getCenter(target));
      await t.pump();
      await drag.up();
      await t.pumpAndSettle();
      expect(items().single.stage, TaskStage.doing);
      await tap(t, find.text('Export'));
      await tap(t, find.text('Doing').first);
      await tap(t, find.text('Done').last);
      await tap(t, find.text('None').first);
      await tap(t, find.text('High').last);
      await tap(t, find.text('Set due date'));
      await tap(t, find.text('OK'));
      await tap(t, find.text('Save'));
      expect(items().single.isDone, isTrue);
      expect(items().single.priority, TodoPriority.high);
      expect(items().single.dueDate, today);
      await tap(t, find.text('Export'));
      await tap(t, find.byTooltip('Clear due date'));
      await tap(t, find.text('Save'));
      expect(items().single.dueDate, isNull);
      await tap(t, find.text('Export'));
      await tap(t, find.byTooltip('Delete task'));
      await tap(t, find.text('Delete'));
      expect(items(), isEmpty);
    },
  );

  testWidgets(
    'Calendar navigation, validation, keyboard dismissal and selected due date',
    (t) async {
      final c = await mount(t, [a], width: 324, reduce: true);
      await tap(t, find.byTooltip('Next month'));
      expect(find.text('Review draft'), findsNothing);
      await tap(t, find.byTooltip('Previous month'));
      await tap(t, find.text('Today'));
      expect(find.text('Review draft'), findsOneWidget);
      await tap(t, find.text('14'));
      await tap(t, find.byTooltip('Add task'));
      await tap(t, find.widgetWithText(FilledButton, 'Add task'));
      expect(find.text('Enter a task name'), findsOneWidget);
      await t.enterText(find.byType(TextField), 'Draft');
      await tap(t, find.widgetWithText(FilledButton, 'Add task'));
      expect(
        c.read(documentNodesProvider).first.planner.items.last.dueDate,
        endsWith('-14'),
      );
      await tap(t, find.text('Draft'));
      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await t.pumpAndSettle();
      expect(find.byType(PlannerTaskDialog), findsNothing);
    },
  );

  testWidgets('checklist and agenda allow task edits and reopening', (t) async {
    for (final v in [PlannerView.checklist, PlannerView.agenda]) {
      final c = await mount(
        t,
        [
          planner(v, items: [task]),
        ],
        width: 324,
        brightness: Brightness.dark,
      );
      await tap(t, find.byTooltip('Complete Review draft'));
      expect(
        c.read(documentNodesProvider).first.planner.items.first.isDone,
        isTrue,
      );
      await tap(t, find.byTooltip('Reopen Review draft'));
      expect(
        c.read(documentNodesProvider).first.planner.items.first.isDone,
        isFalse,
      );
      await tap(t, find.text('Review draft'));
      await tap(t, find.text('Cancel'));
      expect(find.byType(PlannerTaskDialog), findsNothing);
    }
  });

  testWidgets(
    'compact cards render in both themes and read-only actions stay disabled',
    (t) async {
      for (final mode in Brightness.values) {
        for (final v in PlannerView.values) {
          final c = await mount(
            t,
            [
              planner(v, items: [task.copyWith(text: 'Review draft ' * 40)]),
            ],
            width: 324,
            brightness: mode,
            editable: false,
          );
          await tap(t, find.byTooltip('Add task'));
          expect(find.byType(PlannerTaskDialog), findsNothing);
          expect(
            c.read(documentNodesProvider).single.planner.items,
            hasLength(1),
          );
          expect(t.takeException(), isNull);
        }
      }
    },
  );
}
