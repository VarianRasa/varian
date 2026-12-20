import 'package:flutter/material.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/node_payload.dart';

extension StageLabel on TaskStage {
  String get label => switch (this) {
    TaskStage.todo => 'To-do',
    TaskStage.doing => 'In progress',
    TaskStage.review => 'Review',
    TaskStage.done => 'Done',
  };
}

String plannerDate(DateTime date) => date.toIso8601String().split('T').first;

class PlannerTaskDialog extends StatefulWidget {
  const PlannerTaskDialog({
    super.key,
    required this.task,
    required this.creating,
  });
  final TodoItem task;
  final bool creating;

  @override
  State<PlannerTaskDialog> createState() => _PlannerTaskDialogState();
}

class _PlannerTaskDialogState extends State<PlannerTaskDialog> {
  final form = GlobalKey<FormState>();
  late String text = widget.task.text;
  late TaskStage stage = widget.task.stage;
  late TodoPriority priority = widget.task.priority;
  late String? due = widget.task.dueDate;

  Future<void> _pickDay() async {
    final first = DateTime(1);
    final last = DateTime(9999, 12, 31);
    final current = DateTime.tryParse(due ?? '');
    final picked = await showDatePicker(
      context: context,
      firstDate: first,
      lastDate: last,
      initialDate:
          current != null && !current.isBefore(first) && !current.isAfter(last)
          ? current
          : DateTime.now(),
    );
    if (mounted && picked != null) setState(() => due = plannerDate(picked));
  }

  void _save() {
    if (!form.currentState!.validate()) return;
    Navigator.pop(
      context,
      widget.task.copyWith(
        text: text.trim(),
        stage: stage,
        priority: priority,
        dueDate: due,
        clearDueDate: due == null,
      ),
    );
  }

  Future<void> _delete() async {
    final confirmed = await showUiConfirmationDialog(
      context: context,
      title: 'Delete task?',
      message: 'This removes the task from every view of this planner.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (mounted && confirmed == true) {
      Navigator.pop(context, PlannerDeletion.confirmed);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      insetPadding: const EdgeInsets.all(AppSpacing.lg),
      scrollable: true,
      title: Text(widget.creating ? 'New task' : 'Edit task'),
      content: SizedBox(
        width: 340,
        child: Form(
          key: form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                autofocus: true,
                initialValue: text,
                maxLength: 240,
                decoration: const InputDecoration(labelText: 'Task'),
                validator: (s) =>
                    s == null || s.trim().isEmpty ? 'Enter a task name' : null,
                onChanged: (s) => text = s,
                onFieldSubmitted: (_) => _save(),
              ),
              const SizedBox(height: AppSpacing.md),
              DropdownButtonFormField<TaskStage>(
                decoration: const InputDecoration(labelText: 'Status'),
                initialValue: stage,
                items: [
                  for (final s in TaskStage.values)
                    DropdownMenuItem(value: s, child: Text(s.label)),
                ],
                onChanged: (s) {
                  if (s != null) stage = s;
                },
              ),
              const SizedBox(height: AppSpacing.lg),
              DropdownButtonFormField<TodoPriority>(
                decoration: const InputDecoration(labelText: 'Priority'),
                initialValue: priority,
                items: [
                  for (final p in TodoPriority.values)
                    DropdownMenuItem(value: p, child: Text(p.label)),
                ],
                onChanged: (p) {
                  if (p != null) priority = p;
                },
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  Expanded(
                    child: TextButton.icon(
                      icon: const Icon(
                        LucideIcons.calendarDays,
                        size: AppIconSize.regular,
                      ),
                      label: Text(due ?? 'Set due date'),
                      onPressed: _pickDay,
                    ),
                  ),
                  if (due != null)
                    IconButton(
                      tooltip: 'Clear due date',
                      onPressed: () => setState(() => due = null),
                      icon: const Icon(LucideIcons.x),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: [
        if (!widget.creating)
          IconButton(
            tooltip: 'Delete task',
            onPressed: _delete,
            icon: const Icon(LucideIcons.trash2),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _save,
          child: Text(widget.creating ? 'Add task' : 'Save'),
        ),
      ],
    );
  }
}

enum PlannerDeletion { confirmed }
