import 'dart:convert';

import 'package:uuid/uuid.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';

extension PlannerData on CanvasNode {
  TodoListPayload get planner => payload as TodoListPayload;
  bool get isPlanner =>
      payload is TodoListPayload && planner.plannerView != null;
}

class PlannerTasks {
  PlannerTasks(this.nodes, this.current);

  final List<CanvasNode> nodes;
  final CanvasNode current;

  Iterable<CanvasNode> get candidates => nodes.where(
    (n) =>
        n.isPlanner &&
        n.id != current.id &&
        n.pageId == current.pageId &&
        n.visible,
  );

  List<CanvasNode> group(CanvasNode source) {
    final id = source.planner.plannerGroup;
    return [
      source,
      if (id.isNotEmpty)
        for (final n in nodes)
          if (n.id != source.id && n.isPlanner && n.planner.plannerGroup == id)
            n,
    ];
  }

  List<CanvasNode> link(CanvasNode target) {
    if (!candidates.contains(target) || group(current).length > 1) return [];
    final members = [...group(target), current];
    if (members.any((node) => node.locked)) return [];
    final groupId = const Uuid().v4();
    final tasks = <String, TodoItem>{};
    for (final member in members) {
      for (final task in member.planner.items) {
        final previous = tasks[task.id];
        if (previous == null) {
          tasks[task.id] = task;
        } else if (jsonEncode(previous.toJson()) != jsonEncode(task.toJson())) {
          final copy = task.copyWith(id: const Uuid().v4());
          tasks[copy.id] = copy;
        }
      }
    }
    final items = tasks.values.toList(growable: false);
    return [
      for (final node in members)
        node.copyWith(
          payload: node.planner.copyWith(plannerGroup: groupId, items: items),
        ),
    ];
  }

  List<CanvasNode> unlink() {
    if (current.locked) return [];
    final members = group(current);
    return [
      for (final n in members)
        if (n == current || (members.length == 2 && !n.locked))
          n.copyWith(payload: n.planner.copyWith(plannerGroup: '')),
    ];
  }

  List<CanvasNode> change(
    TodoItem item, {
    bool delete = false,
    bool create = false,
  }) {
    final members = group(current);
    if (members.any((n) => n.locked)) return [];
    if (current.planner.items.any((t) => t.id == item.id) == create) return [];
    return [
      for (final node in members)
        node.copyWith(
          payload: node.planner.copyWith(
            items: [
              for (final old in node.planner.items)
                if (old.id != item.id) old else if (!delete) item,
              if (create) item,
            ],
          ),
        ),
    ];
  }
}
