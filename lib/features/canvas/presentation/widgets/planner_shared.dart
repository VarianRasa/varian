import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:varian/app/theme.dart';
import 'package:varian/domain/models/node_payload.dart';

import 'planner_skeuo_controls.dart';
import 'planner_task_dialog.dart' show StageLabel, plannerDate;

const kPlannerMonthsShort = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

const kPlannerSuggestedTags = [
  'Design',
  'Development',
  'Marketing',
  'Production',
];

String formatPlannerDueDate(String raw) {
  final parsed = DateTime.tryParse(raw);
  if (parsed == null) return raw;
  return '${kPlannerMonthsShort[parsed.month - 1]} ${parsed.day}, ${parsed.year}';
}

String formatPlannerShortDate(String raw) {
  final parsed = DateTime.tryParse(raw);
  if (parsed == null) return raw;
  return '${kPlannerMonthsShort[parsed.month - 1]} ${parsed.day}';
}

bool isPlannerOverdue(String? raw, bool isDone) {
  if (isDone || raw == null) return false;
  final parsed = DateTime.tryParse(raw);
  if (parsed == null) return false;
  final today = DateUtils.dateOnly(DateTime.now());
  return DateUtils.dateOnly(parsed).isBefore(today);
}

String initialsForPerson(String name) {
  final parts = name
      .trim()
      .split(RegExp(r'\s+'))
      .where((p) => p.isNotEmpty)
      .toList();
  if (parts.isEmpty) return '?';
  if (parts.length == 1) {
    final word = parts.first.replaceFirst(RegExp(r'^@+'), '');
    return (word.isEmpty ? '?' : word.substring(0, math.min(2, word.length)))
        .toUpperCase();
  }
  final first = parts.first.replaceFirst(RegExp(r'^@+'), '');
  final last = parts.last.replaceFirst(RegExp(r'^@+'), '');
  final a = first.isEmpty ? '' : first[0];
  final b = last.isEmpty ? '' : last[0];
  final result = '$a$b'.toUpperCase();
  return result.isEmpty ? '?' : result;
}

/// Shared tactile skeuomorphic surface tokens for all Planner cards
/// (Kanban, Calendar, Agenda, Checklist, and Focus Timer).
class PlannerPalette {
  const PlannerPalette({
    required this.isDark,
    required this.highContrast,
    required this.boardSurface,
    required this.trayTop,
    required this.trayBottom,
    required this.trayBorder,
    required this.cardSurface,
    required this.cardTop,
    required this.cardBottom,
    required this.cardBorder,
    required this.cardShadow,
    required this.trayShadow,
    required this.specularTop,
    required this.divider,
    required this.tagBg,
    required this.tagFg,
    required this.countBg,
    required this.countFg,
    required this.inputBg,
    required this.inputBorder,
  });

  final bool isDark;
  final bool highContrast;
  final Color boardSurface;
  final Color trayTop;
  final Color trayBottom;
  final Color trayBorder;
  final Color cardSurface;
  final Color cardTop;
  final Color cardBottom;
  final Color cardBorder;
  final Color cardShadow;
  final Color trayShadow;
  final Color specularTop;
  final Color divider;
  final Color tagBg;
  final Color tagFg;
  final Color countBg;
  final Color countFg;
  final Color inputBg;
  final Color inputBorder;

  factory PlannerPalette.of(
    BuildContext context,
    AppTokens tokens,
    Color baseTint,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final highContrast =
        tokens.panelBorder == tokens.text && tokens.textMuted == tokens.text;
    final panelBase = Color.alphaBlend(
      baseTint.withValues(alpha: isDark ? 0.06 : 0.03),
      tokens.panelElevated.withValues(alpha: 1),
    );
    final boardSurface = isDark
        ? Color.lerp(panelBase, const Color(0xFF000000), 0.14)!
        : Color.lerp(panelBase, tokens.text, 0.035)!;
    final trayTop = isDark
        ? Color.lerp(panelBase, Colors.white, 0.045)!
        : Color.lerp(panelBase, Colors.white, 0.65)!;
    final trayBottom = isDark
        ? Color.lerp(panelBase, Colors.black, 0.08)!
        : Color.lerp(panelBase, tokens.text, 0.015)!;
    final cardSurface = isDark
        ? Color.lerp(panelBase, Colors.white, 0.075)!
        : Color.lerp(panelBase, Colors.white, 0.92)!;
    final cardTop = isDark
        ? Color.lerp(cardSurface, Colors.white, 0.035)!
        : Colors.white;
    final cardBottom = isDark
        ? Color.lerp(cardSurface, Colors.black, 0.08)!
        : Color.lerp(cardSurface, tokens.text, 0.012)!;
    return PlannerPalette(
      isDark: isDark,
      highContrast: highContrast,
      boardSurface: boardSurface,
      trayTop: trayTop,
      trayBottom: trayBottom,
      trayBorder: highContrast
          ? tokens.text
          : tokens.text.withValues(alpha: isDark ? 0.14 : 0.08),
      cardSurface: cardSurface,
      cardTop: cardTop,
      cardBottom: cardBottom,
      cardBorder: highContrast
          ? tokens.text
          : tokens.text.withValues(alpha: isDark ? 0.16 : 0.09),
      cardShadow: const Color(
        0xFF020617,
      ).withValues(alpha: isDark ? 0.38 : 0.07),
      trayShadow: const Color(
        0xFF020617,
      ).withValues(alpha: isDark ? 0.28 : 0.05),
      specularTop: Colors.white.withValues(alpha: isDark ? 0.08 : 0.92),
      divider: highContrast
          ? tokens.text.withValues(alpha: 0.45)
          : tokens.text.withValues(alpha: isDark ? 0.10 : 0.07),
      tagBg: tokens.text.withValues(alpha: isDark ? 0.10 : 0.055),
      tagFg: ensureWcagTextContrast(
        tokens.textMuted,
        Color.alphaBlend(
          tokens.text.withValues(alpha: isDark ? 0.10 : 0.055),
          cardSurface,
        ),
        darkFallback: tokens.text,
        lightFallback: tokens.text,
      ),
      countBg: tokens.text.withValues(alpha: isDark ? 0.12 : 0.065),
      countFg: tokens.textMuted,
      inputBg: isDark
          ? Color.lerp(cardSurface, Colors.black, 0.18)!
          : Color.lerp(cardSurface, tokens.text, 0.025)!,
      inputBorder: highContrast
          ? tokens.text
          : tokens.text.withValues(alpha: isDark ? 0.18 : 0.12),
    );
  }

  Color stageAccent(TaskStage stage, AppTokens tokens) => switch (stage) {
    TaskStage.todo => tokens.textMuted,
    TaskStage.doing => const Color(0xFF2563EB),
    TaskStage.review => const Color(0xFF7C3AED),
    TaskStage.done => tokens.success,
  };

  (Color bg, Color fg) stageColors(TaskStage stage, AppTokens tokens) {
    final seed = stageAccent(stage, tokens);
    final bg = Color.alphaBlend(
      seed.withValues(alpha: isDark ? 0.2 : 0.1),
      cardSurface,
    );
    final preferredFg = isDark
        ? Color.lerp(seed, Colors.white, 0.4)!
        : Color.lerp(seed, const Color(0xFF0F172A), 0.2)!;
    final fg = ensureWcagTextContrast(
      preferredFg,
      bg,
      darkFallback: const Color(0xFF0F172A),
      lightFallback: const Color(0xFFF8FAFC),
    );
    return (bg, fg);
  }

  (Color bg, Color fg) priorityColors(TodoPriority priority, AppTokens tokens) {
    final seed = switch (priority) {
      TodoPriority.high => tokens.danger,
      TodoPriority.medium => const Color(0xFFD97706),
      TodoPriority.low => const Color(0xFF0D9488),
      TodoPriority.none => tokens.textMuted,
    };
    final bg = Color.alphaBlend(
      seed.withValues(alpha: isDark ? 0.22 : 0.11),
      cardSurface,
    );
    final preferredFg = isDark
        ? Color.lerp(seed, Colors.white, 0.42)!
        : Color.lerp(seed, const Color(0xFF0F172A), 0.22)!;
    final fg = ensureWcagTextContrast(
      preferredFg,
      bg,
      darkFallback: const Color(0xFF0F172A),
      lightFallback: const Color(0xFFF8FAFC),
    );
    return (bg, fg);
  }

  Color avatarColor(String name) {
    final palette = isDark
        ? const [
            Color(0xFF3B82F6),
            Color(0xFF8B5CF6),
            Color(0xFF14B8A6),
            Color(0xFFF59E0B),
            Color(0xFFF43F5E),
            Color(0xFF64748B),
          ]
        : const [
            Color(0xFF1E293B),
            Color(0xFF1D4ED8),
            Color(0xFF6D28D9),
            Color(0xFF0F766E),
            Color(0xFFB45309),
            Color(0xFFBE123C),
          ];
    var hash = 0;
    for (final code in name.codeUnits) {
      hash = (hash * 31 + code) & 0x7FFFFFFF;
    }
    return palette[hash % palette.length];
  }
}

class StageStatusIcon extends StatelessWidget {
  const StageStatusIcon({
    super.key,
    required this.stage,
    required this.color,
    this.size = 14,
  });

  final TaskStage stage;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _StageIconPainter(stage: stage, color: color),
      ),
    );
  }
}

class _StageIconPainter extends CustomPainter {
  const _StageIconPainter({required this.stage, required this.color});
  final TaskStage stage;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2 - 1.2;
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;

    switch (stage) {
      case TaskStage.todo:
        const segments = 8;
        const sweep = (math.pi * 2) / segments;
        for (var i = 0; i < segments; i++) {
          canvas.drawArc(
            Rect.fromCircle(center: center, radius: radius),
            i * sweep,
            sweep * 0.56,
            false,
            stroke,
          );
        }
      case TaskStage.doing:
        canvas.drawCircle(
          center,
          radius,
          stroke..color = color.withValues(alpha: 0.28),
        );
        canvas.drawArc(
          Rect.fromCircle(center: center, radius: radius),
          -math.pi / 2,
          math.pi * 1.15,
          false,
          stroke..color = color,
        );
      case TaskStage.review:
        canvas.drawCircle(center, radius, stroke);
        canvas.drawCircle(
          center,
          size.shortestSide * 0.16,
          Paint()
            ..color = color
            ..style = PaintingStyle.fill,
        );
      case TaskStage.done:
        canvas.drawCircle(center, radius, stroke);
        final s = size.shortestSide / 14.0;
        final path = Path()
          ..moveTo(center.dx - 2.6 * s, center.dy + 0.1 * s)
          ..lineTo(center.dx - 0.7 * s, center.dy + 2.0 * s)
          ..lineTo(center.dx + 2.8 * s, center.dy - 1.9 * s);
        canvas.drawPath(path, stroke..strokeWidth = 1.45);
    }
  }

  @override
  bool shouldRepaint(_StageIconPainter old) =>
      old.stage != stage || old.color != color;
}

class PlannerTagPill extends StatelessWidget {
  const PlannerTagPill({super.key, required this.label, required this.palette});
  final String label;
  final PlannerPalette palette;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
      decoration: BoxDecoration(
        color: palette.tagBg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: palette.tagFg,
          fontSize: AppTypography.compactMetadataSize,
          fontWeight: FontWeight.w500,
          height: 1.2,
        ),
      ),
    );
  }
}

class PlannerPriorityPill extends StatelessWidget {
  const PlannerPriorityPill({
    super.key,
    required this.priority,
    required this.editable,
    required this.tokens,
    required this.palette,
    required this.onSelected,
  });

  final TodoPriority priority;
  final bool editable;
  final AppTokens tokens;
  final PlannerPalette palette;
  final ValueChanged<TodoPriority> onSelected;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = palette.priorityColors(priority, tokens);
    final pill = Container(
      padding: const EdgeInsets.symmetric(horizontal: 6.5, vertical: 2.5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(LucideIcons.flag, size: 10.5, color: fg),
          const SizedBox(width: 3),
          Text(
            priority.label,
            style: TextStyle(
              color: fg,
              fontSize: AppTypography.compactMetadataSize,
              fontWeight: FontWeight.w600,
              height: 1.2,
            ),
          ),
        ],
      ),
    );
    if (!editable) return pill;
    return PopupMenuButton<TodoPriority>(
      tooltip: 'Change priority',
      padding: EdgeInsets.zero,
      initialValue: priority,
      onSelected: onSelected,
      itemBuilder: (_) => [
        for (final p in TodoPriority.values)
          PopupMenuItem(
            value: p,
            height: 36,
            child: Row(
              children: [
                Icon(
                  LucideIcons.flag,
                  size: 13,
                  color: p == TodoPriority.none
                      ? tokens.textMuted
                      : palette.priorityColors(p, tokens).$2,
                ),
                const SizedBox(width: AppSpacing.sm),
                Text(p.label),
              ],
            ),
          ),
      ],
      child: pill,
    );
  }
}

class PlannerStagePill extends StatelessWidget {
  const PlannerStagePill({
    super.key,
    required this.stage,
    required this.editable,
    required this.tokens,
    required this.palette,
    required this.onSelected,
  });

  final TaskStage stage;
  final bool editable;
  final AppTokens tokens;
  final PlannerPalette palette;
  final ValueChanged<TaskStage> onSelected;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = palette.stageColors(stage, tokens);
    final pill = Container(
      padding: const EdgeInsets.symmetric(horizontal: 6.5, vertical: 2.5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          StageStatusIcon(stage: stage, color: fg, size: 11),
          const SizedBox(width: 4),
          Text(
            stage.label,
            style: TextStyle(
              color: fg,
              fontSize: AppTypography.compactMetadataSize,
              fontWeight: FontWeight.w600,
              height: 1.2,
            ),
          ),
        ],
      ),
    );
    if (!editable) return pill;
    return PopupMenuButton<TaskStage>(
      tooltip: 'Change status',
      padding: EdgeInsets.zero,
      initialValue: stage,
      onSelected: onSelected,
      itemBuilder: (_) => [
        for (final s in TaskStage.values)
          PopupMenuItem(
            value: s,
            height: 36,
            child: Row(
              children: [
                StageStatusIcon(
                  stage: s,
                  color: palette.stageAccent(s, tokens),
                  size: 13,
                ),
                const SizedBox(width: AppSpacing.sm),
                Text(s.label),
              ],
            ),
          ),
      ],
      child: pill,
    );
  }
}

class PlannerAvatarStack extends StatelessWidget {
  const PlannerAvatarStack({
    super.key,
    required this.names,
    required this.ringColor,
    required this.tokens,
    required this.palette,
    this.size = 22,
  });

  final List<String> names;
  final Color ringColor;
  final AppTokens tokens;
  final PlannerPalette palette;
  final double size;

  @override
  Widget build(BuildContext context) {
    final visible = names.take(3).toList(growable: false);
    final overflow = names.length - visible.length;
    final overlap = size * 0.68;
    final totalCount = visible.length + (overflow > 0 ? 1 : 0);
    return Tooltip(
      message: names.join(', '),
      child: SizedBox(
        width: size + math.max(0, totalCount - 1) * overlap,
        height: size,
        child: Stack(
          children: [
            for (final (i, name) in visible.indexed)
              Positioned(
                left: i * overlap,
                child: Container(
                  width: size,
                  height: size,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: palette.avatarColor(name),
                    border: Border.all(color: ringColor, width: 1.5),
                  ),
                  child: Text(
                    initialsForPerson(name),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 9,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.2,
                    ),
                  ),
                ),
              ),
            if (overflow > 0)
              Positioned(
                left: visible.length * overlap,
                child: Container(
                  width: size,
                  height: size,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: palette.countBg,
                    border: Border.all(color: ringColor, width: 1.5),
                  ),
                  child: Text(
                    '+$overflow',
                    style: TextStyle(
                      color: tokens.text,
                      fontSize: 9,
                      fontWeight: FontWeight.w700,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class PlannerMiniOptionChip extends StatelessWidget {
  const PlannerMiniOptionChip({
    super.key,
    required this.label,
    required this.selected,
    required this.accent,
    required this.tokens,
    required this.palette,
    required this.onTap,
    this.icon,
  });

  final String label;
  final bool selected;
  final Color accent;
  final IconData? icon;
  final AppTokens tokens;
  final PlannerPalette palette;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        decoration: BoxDecoration(
          color: selected ? accent.withValues(alpha: 0.14) : palette.inputBg,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: selected ? accent : palette.inputBorder),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 10, color: selected ? accent : tokens.textMuted),
              const SizedBox(width: 3),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                color: selected ? accent : tokens.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Shared inline task composer and editor card used across Kanban, Calendar,
/// Agenda, Checklist, and Focus Timer without opening modal popups.
class PlannerInlineTaskEditor extends StatefulWidget {
  const PlannerInlineTaskEditor({
    super.key,
    required this.initialTask,
    required this.creating,
    required this.tokens,
    required this.palette,
    required this.onCancel,
    required this.onSave,
    this.onDelete,
    this.showStageSelectorWhenCreating = false,
  });

  final TodoItem initialTask;
  final bool creating;
  final AppTokens tokens;
  final PlannerPalette palette;
  final VoidCallback onCancel;
  final ValueChanged<TodoItem> onSave;
  final VoidCallback? onDelete;
  final bool showStageSelectorWhenCreating;

  @override
  State<PlannerInlineTaskEditor> createState() =>
      _PlannerInlineTaskEditorState();
}

class _PlannerInlineTaskEditorState extends State<PlannerInlineTaskEditor> {
  late final _titleController = TextEditingController(
    text: widget.initialTask.text,
  );
  late final _descController = TextEditingController(
    text: widget.initialTask.description,
  );
  final _tagController = TextEditingController();
  final _assigneeController = TextEditingController();
  final _titleFocus = FocusNode();

  late TaskStage _stage = widget.initialTask.stage;
  late TodoPriority _priority = widget.initialTask.priority;
  late final List<String> _tags = List<String>.from(widget.initialTask.tags);
  late final List<String> _assignees = List<String>.from(
    widget.initialTask.assigneeList,
  );
  late String? _dueDate = widget.initialTask.dueDate;

  String? _titleError;
  bool _showTagInput = false;
  bool _showAssigneeInput = false;
  bool _showCalendar = false;
  bool _confirmDelete = false;
  late DateTime _calendarMonth =
      DateTime.tryParse(widget.initialTask.dueDate ?? '') ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _titleFocus.requestFocus();
    });
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descController.dispose();
    _tagController.dispose();
    _assigneeController.dispose();
    _titleFocus.dispose();
    super.dispose();
  }

  void _addTag(String raw) {
    final clean = raw.replaceAll(',', '').trim();
    if (clean.isEmpty) return;
    if (_tags.any((t) => t.toLowerCase() == clean.toLowerCase())) {
      _tagController.clear();
      return;
    }
    setState(() {
      _tags.add(clean);
      _tagController.clear();
    });
  }

  void _addAssignee(String raw) {
    final clean = raw.replaceAll(',', '').trim();
    if (clean.isEmpty) return;
    if (_assignees.any((a) => a.toLowerCase() == clean.toLowerCase())) {
      _assigneeController.clear();
      return;
    }
    setState(() {
      _assignees.add(clean);
      _assigneeController.clear();
    });
  }

  void _submit() {
    final pendingTag = _tagController.text.trim();
    if (pendingTag.isNotEmpty) _addTag(pendingTag);
    final pendingAssignee = _assigneeController.text.trim();
    if (pendingAssignee.isNotEmpty) _addAssignee(pendingAssignee);

    final title = _titleController.text.trim();
    if (title.isEmpty) {
      setState(() => _titleError = 'Enter a task name');
      _titleFocus.requestFocus();
      return;
    }
    final joinedAssignees = _assignees.isEmpty ? null : _assignees.join(', ');
    widget.onSave(
      widget.initialTask.copyWith(
        text: title,
        description: _descController.text.trim(),
        stage: _stage,
        priority: _priority,
        tags: List<String>.from(_tags),
        assignee: joinedAssignees,
        clearAssignee: joinedAssignees == null,
        dueDate: _dueDate,
        clearDueDate: _dueDate == null,
      ),
    );
  }

  InputDecoration _bareInputDecoration({required String hint}) =>
      InputDecoration(
        isDense: true,
        hintText: hint,
        hintStyle: TextStyle(
          color: widget.tokens.textMuted.withValues(alpha: 0.72),
        ),
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        errorBorder: InputBorder.none,
        focusedErrorBorder: InputBorder.none,
        disabledBorder: InputBorder.none,
        contentPadding: EdgeInsets.zero,
        counterText: '',
      );

  @override
  Widget build(BuildContext context) {
    final tokens = widget.tokens;
    final palette = widget.palette;
    final today = DateUtils.dateOnly(DateTime.now());
    final tomorrow = today.add(const Duration(days: 1));
    final nextWeek = today.add(const Duration(days: 7));
    final showStage = !widget.creating || widget.showStageSelectorWhenCreating;

    return Focus(
      onKeyEvent: (_, event) {
        if (event is KeyDownEvent &&
            event.logicalKey == LogicalKeyboardKey.escape) {
          widget.onCancel();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadius.panel),
          color: palette.cardSurface,
          border: Border.all(color: tokens.accent, width: 1.5),
          boxShadow: [
            BoxShadow(
              color: palette.cardShadow,
              offset: const Offset(0, 3),
              blurRadius: 8,
            ),
          ],
        ),
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _titleController,
              focusNode: _titleFocus,
              maxLength: 240,
              maxLines: 3,
              minLines: 1,
              textInputAction: TextInputAction.done,
              onChanged: (_) {
                if (_titleError != null) setState(() => _titleError = null);
              },
              onSubmitted: (_) => _submit(),
              style: TextStyle(
                color: tokens.text,
                fontSize: AppTypography.bodySize,
                fontWeight: FontWeight.w600,
                height: 1.3,
              ),
              decoration: _bareInputDecoration(hint: 'Task title'),
            ),
            if (_titleError != null) ...[
              const SizedBox(height: 2),
              Text(
                _titleError!,
                style: TextStyle(
                  color: tokens.danger,
                  fontSize: AppTypography.compactMetadataSize,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.xs),
            TextField(
              controller: _descController,
              minLines: 2,
              maxLines: 4,
              style: TextStyle(
                color: tokens.textMuted,
                fontSize: AppTypography.labelSize,
                height: 1.36,
              ),
              decoration: _bareInputDecoration(hint: 'Add description...'),
            ),
            const SizedBox(height: AppSpacing.sm),
            Divider(height: 1, color: palette.divider),
            const SizedBox(height: AppSpacing.sm),

            if (showStage) ...[
              Wrap(
                spacing: 4,
                runSpacing: 4,
                children: [
                  for (final s in TaskStage.values)
                    PlannerMiniOptionChip(
                      label: s.label,
                      selected: _stage == s,
                      accent: palette.stageAccent(s, tokens),
                      tokens: tokens,
                      palette: palette,
                      onTap: () => setState(() => _stage = s),
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
            ],

            Wrap(
              spacing: 4,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final p in TodoPriority.values)
                  PlannerMiniOptionChip(
                    label: p.label,
                    selected: _priority == p,
                    accent: p == TodoPriority.none
                        ? tokens.textMuted
                        : palette.priorityColors(p, tokens).$2,
                    icon: p == TodoPriority.none ? null : LucideIcons.flag,
                    tokens: tokens,
                    palette: palette,
                    onTap: () => setState(() => _priority = p),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),

            Wrap(
              spacing: 4,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final tag in _tags)
                  _RemovableChip(
                    label: tag,
                    tokens: tokens,
                    palette: palette,
                    onRemove: () => setState(() => _tags.remove(tag)),
                  ),
                _InlineAddTrigger(
                  label: _showTagInput ? 'Hide tags' : 'Tag',
                  icon: LucideIcons.tag,
                  tokens: tokens,
                  palette: palette,
                  onTap: () => setState(() => _showTagInput = !_showTagInput),
                ),
                _InlineAddTrigger(
                  label: _showAssigneeInput ? 'Hide people' : 'Assignee',
                  icon: LucideIcons.userPlus,
                  tokens: tokens,
                  palette: palette,
                  onTap: () =>
                      setState(() => _showAssigneeInput = !_showAssigneeInput),
                ),
                _InlineAddTrigger(
                  label: _dueDate != null
                      ? formatPlannerDueDate(_dueDate!)
                      : 'Due date',
                  icon: LucideIcons.calendarDays,
                  active: _dueDate != null || _showCalendar,
                  tokens: tokens,
                  palette: palette,
                  onTap: () => setState(() => _showCalendar = !_showCalendar),
                ),
                if (_dueDate != null)
                  Tooltip(
                    message: 'Clear due date',
                    child: InkWell(
                      borderRadius: BorderRadius.circular(6),
                      onTap: () => setState(() => _dueDate = null),
                      child: Padding(
                        padding: const EdgeInsets.all(3),
                        child: Icon(
                          LucideIcons.x,
                          size: 12,
                          color: tokens.textMuted,
                        ),
                      ),
                    ),
                  ),
              ],
            ),

            if (_assignees.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.xs),
              Wrap(
                spacing: 4,
                runSpacing: 4,
                children: [
                  for (final name in _assignees)
                    _RemovableChip(
                      label: name,
                      leading: Container(
                        width: 14,
                        height: 14,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: palette.avatarColor(name),
                        ),
                        child: Text(
                          initialsForPerson(name).substring(0, 1),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 8,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      tokens: tokens,
                      palette: palette,
                      onRemove: () => setState(() => _assignees.remove(name)),
                    ),
                ],
              ),
            ],

            if (_showTagInput) ...[
              const SizedBox(height: AppSpacing.sm),
              _InlineTextAdd(
                controller: _tagController,
                hint: 'Add tag and press Enter',
                onAdd: _addTag,
                tokens: tokens,
                palette: palette,
              ),
              const SizedBox(height: 4),
              Wrap(
                spacing: 4,
                runSpacing: 4,
                children: [
                  for (final preset in kPlannerSuggestedTags)
                    if (!_tags.any(
                      (t) => t.toLowerCase() == preset.toLowerCase(),
                    ))
                      InkWell(
                        borderRadius: BorderRadius.circular(6),
                        onTap: () => _addTag(preset),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: palette.inputBg,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: palette.inputBorder),
                          ),
                          child: Text(
                            '+ $preset',
                            style: TextStyle(
                              fontSize: 10.5,
                              color: tokens.textMuted,
                            ),
                          ),
                        ),
                      ),
                ],
              ),
            ],

            if (_showAssigneeInput) ...[
              const SizedBox(height: AppSpacing.sm),
              _InlineTextAdd(
                controller: _assigneeController,
                hint: 'Name and press Enter',
                onAdd: _addAssignee,
                tokens: tokens,
                palette: palette,
              ),
            ],

            if (_showCalendar) ...[
              const SizedBox(height: AppSpacing.sm),
              Container(
                padding: const EdgeInsets.all(AppSpacing.sm),
                decoration: BoxDecoration(
                  color: palette.inputBg,
                  borderRadius: BorderRadius.circular(AppRadius.control),
                  border: Border.all(color: palette.inputBorder),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Wrap(
                      spacing: 4,
                      runSpacing: 4,
                      children: [
                        PlannerMiniOptionChip(
                          label: 'Today',
                          selected: _dueDate == plannerDate(today),
                          accent: tokens.accent,
                          tokens: tokens,
                          palette: palette,
                          onTap: () => setState(() {
                            _dueDate = plannerDate(today);
                            _calendarMonth = today;
                            _showCalendar = false;
                          }),
                        ),
                        PlannerMiniOptionChip(
                          label: 'Tomorrow',
                          selected: _dueDate == plannerDate(tomorrow),
                          accent: tokens.accent,
                          tokens: tokens,
                          palette: palette,
                          onTap: () => setState(() {
                            _dueDate = plannerDate(tomorrow);
                            _calendarMonth = tomorrow;
                            _showCalendar = false;
                          }),
                        ),
                        PlannerMiniOptionChip(
                          label: '+7 days',
                          selected: _dueDate == plannerDate(nextWeek),
                          accent: tokens.accent,
                          tokens: tokens,
                          palette: palette,
                          onTap: () => setState(() {
                            _dueDate = plannerDate(nextWeek);
                            _calendarMonth = nextWeek;
                            _showCalendar = false;
                          }),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    PlannerMiniCalendarGrid(
                      month: _calendarMonth,
                      selectedIso: _dueDate,
                      tokens: tokens,
                      onMonthChange: (m) => setState(() => _calendarMonth = m),
                      onPick: (date) => setState(() {
                        _dueDate = plannerDate(date);
                        _showCalendar = false;
                      }),
                    ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: AppSpacing.sm),
            Divider(height: 1, color: palette.divider),
            const SizedBox(height: AppSpacing.sm),

            // Overflow-safe footer actions for narrow Kanban lanes & compact cards.
            if (_confirmDelete)
              Wrap(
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
                      color: tokens.danger,
                    ),
                  ),
                  Wrap(
                    spacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      TextButton(
                        style: TextButton.styleFrom(
                          minimumSize: const Size(36, 28),
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: () => setState(() => _confirmDelete = false),
                        child: Text(
                          'Keep',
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
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(
                              AppRadius.control,
                            ),
                          ),
                        ),
                        onPressed: widget.onDelete,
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
              )
            else
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 4,
                runSpacing: 4,
                children: [
                  if (!widget.creating && widget.onDelete != null)
                    IconButton(
                      tooltip: 'Delete task',
                      visualDensity: VisualDensity.compact,
                      constraints: const BoxConstraints(
                        minWidth: 28,
                        minHeight: 28,
                      ),
                      padding: EdgeInsets.zero,
                      onPressed: () => setState(() => _confirmDelete = true),
                      icon: Icon(
                        LucideIcons.trash2,
                        size: AppIconSize.small,
                        color: tokens.textMuted,
                      ),
                    )
                  else
                    const SizedBox.shrink(),
                  Wrap(
                    spacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      TextButton(
                        style: TextButton.styleFrom(
                          minimumSize: const Size(36, 28),
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: widget.onCancel,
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
                          backgroundColor: tokens.accent,
                          foregroundColor: tokens.accentForeground,
                          minimumSize: const Size(44, 28),
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(
                              AppRadius.control,
                            ),
                          ),
                        ),
                        onPressed: _submit,
                        child: Text(
                          widget.creating ? 'Add' : 'Save',
                          style: const TextStyle(
                            fontSize: AppTypography.metadataSize,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _InlineTextAdd extends StatelessWidget {
  const _InlineTextAdd({
    required this.controller,
    required this.hint,
    required this.onAdd,
    required this.tokens,
    required this.palette,
  });

  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onAdd;
  final AppTokens tokens;
  final PlannerPalette palette;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 28,
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: controller,
              style: TextStyle(
                fontSize: AppTypography.metadataSize,
                color: tokens.text,
              ),
              onSubmitted: onAdd,
              decoration: InputDecoration(
                isDense: true,
                hintText: hint,
                hintStyle: TextStyle(
                  fontSize: AppTypography.metadataSize,
                  color: tokens.textMuted,
                ),
                filled: true,
                fillColor: palette.inputBg,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 5,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(6),
                  borderSide: BorderSide(color: palette.inputBorder),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(6),
                  borderSide: BorderSide(color: palette.inputBorder),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(6),
                  borderSide: BorderSide(color: tokens.accent),
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          InkWell(
            borderRadius: BorderRadius.circular(6),
            onTap: () => onAdd(controller.text),
            child: Container(
              height: 28,
              width: 28,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: tokens.accent.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Icon(LucideIcons.plus, size: 13, color: tokens.accent),
            ),
          ),
        ],
      ),
    );
  }
}

class _RemovableChip extends StatelessWidget {
  const _RemovableChip({
    required this.label,
    required this.tokens,
    required this.palette,
    required this.onRemove,
    this.leading,
  });

  final String label;
  final Widget? leading;
  final AppTokens tokens;
  final PlannerPalette palette;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(5, 2.5, 4, 2.5),
      decoration: BoxDecoration(
        color: palette.tagBg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: 4)],
          Text(
            label,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w500,
              color: palette.tagFg,
            ),
          ),
          const SizedBox(width: 2),
          InkWell(
            onTap: onRemove,
            child: Icon(LucideIcons.x, size: 10, color: tokens.textMuted),
          ),
        ],
      ),
    );
  }
}

class _InlineAddTrigger extends StatelessWidget {
  const _InlineAddTrigger({
    required this.label,
    required this.icon,
    required this.tokens,
    required this.palette,
    required this.onTap,
    this.active = false,
  });

  final String label;
  final IconData icon;
  final bool active;
  final AppTokens tokens;
  final PlannerPalette palette;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        decoration: BoxDecoration(
          color: active
              ? tokens.accent.withValues(alpha: 0.12)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: active ? tokens.accent : palette.inputBorder,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 10.5,
              color: active ? tokens.accent : tokens.textMuted,
            ),
            const SizedBox(width: 3),
            Text(
              label,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                color: active ? tokens.accent : tokens.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class PlannerMiniCalendarGrid extends StatelessWidget {
  const PlannerMiniCalendarGrid({
    super.key,
    required this.month,
    required this.selectedIso,
    required this.tokens,
    required this.onMonthChange,
    required this.onPick,
  });

  final DateTime month;
  final String? selectedIso;
  final AppTokens tokens;
  final ValueChanged<DateTime> onMonthChange;
  final ValueChanged<DateTime> onPick;

  @override
  Widget build(BuildContext context) {
    final first = DateTime(month.year, month.month);
    final offset = (first.weekday - 1) % 7;
    final days = DateUtils.getDaysInMonth(month.year, month.month);
    final selected = DateTime.tryParse(selectedIso ?? '');
    const weekdays = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            InkWell(
              borderRadius: BorderRadius.circular(6),
              onTap: () => onMonthChange(DateTime(month.year, month.month - 1)),
              child: Padding(
                padding: const EdgeInsets.all(2),
                child: Icon(
                  LucideIcons.chevronLeft,
                  size: 14,
                  color: tokens.text,
                ),
              ),
            ),
            Expanded(
              child: Text(
                '${kPlannerMonthsShort[month.month - 1]} ${month.year}',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: AppTypography.compactMetadataSize,
                  fontWeight: FontWeight.w600,
                  color: tokens.text,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            InkWell(
              borderRadius: BorderRadius.circular(6),
              onTap: () => onMonthChange(DateTime(month.year, month.month + 1)),
              child: Padding(
                padding: const EdgeInsets.all(2),
                child: Icon(
                  LucideIcons.chevronRight,
                  size: 14,
                  color: tokens.text,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Row(
          children: [
            for (final w in weekdays)
              Expanded(
                child: Center(
                  child: Text(
                    w,
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w600,
                      color: tokens.textMuted,
                    ),
                  ),
                ),
              ),
          ],
        ),
        for (int row = 0; row < days + offset; row += 7)
          Row(
            children: [
              for (int col = 0; col < 7; col++)
                Expanded(
                  child: Builder(
                    builder: (_) {
                      final dayNum = row + col - offset + 1;
                      if (dayNum < 1 || dayNum > days) {
                        return const SizedBox(height: 22);
                      }
                      final d = DateTime(month.year, month.month, dayNum);
                      final isPicked =
                          selected != null && DateUtils.isSameDay(selected, d);
                      return InkWell(
                        borderRadius: BorderRadius.circular(5),
                        onTap: () => onPick(d),
                        child: Container(
                          height: 22,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: isPicked ? tokens.accent : null,
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: Text(
                            '$dayNum',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: isPicked
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: isPicked
                                  ? tokens.accentForeground
                                  : tokens.text,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

/// Unified compact skeuomorphic task card shared by Calendar, Agenda,
/// Checklist, and Focus views.
class PlannerTaskTileCard extends StatelessWidget {
  const PlannerTaskTileCard({
    super.key,
    required this.task,
    required this.editable,
    required this.hasShadow,
    required this.tokens,
    required this.palette,
    required this.onTapEdit,
    required this.onToggleDone,
    required this.onChangeStage,
    required this.onChangePriority,
    this.showDueDate = true,
    this.trailingAction,
  });

  final TodoItem task;
  final bool editable;
  final bool hasShadow;
  final AppTokens tokens;
  final PlannerPalette palette;
  final VoidCallback onTapEdit;
  final VoidCallback onToggleDone;
  final ValueChanged<TaskStage> onChangeStage;
  final ValueChanged<TodoPriority> onChangePriority;
  final bool showDueDate;
  final Widget? trailingAction;

  @override
  Widget build(BuildContext context) {
    final assignees = task.assigneeList;
    final overdue = isPlannerOverdue(task.dueDate, task.isDone);
    final showTopMeta =
        task.tags.isNotEmpty ||
        task.priority != TodoPriority.none ||
        task.stage != TaskStage.todo;
    final showFooter =
        assignees.isNotEmpty || (showDueDate && task.dueDate != null);

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.panel),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [palette.cardTop, palette.cardBottom],
        ),
        border: Border.all(color: palette.cardBorder),
        boxShadow: hasShadow && !palette.highContrast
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
          onTap: editable ? onTapEdit : null,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Tooltip(
                  message: task.isDone
                      ? 'Reopen ${task.text}'
                      : 'Complete ${task.text}',
                  child: InkWell(
                    borderRadius: BorderRadius.circular(5),
                    onTap: editable ? onToggleDone : null,
                    child: Padding(
                      padding: const EdgeInsets.all(2),
                      child: PencilCheckBox(
                        checked: task.isDone,
                        color: task.isDone
                            ? tokens.success
                            : palette.stageAccent(task.stage, tokens),
                        boxColor: palette.inputBg,
                        borderColor: task.isDone
                            ? tokens.success
                            : palette.cardBorder,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (showTopMeta) ...[
                        Wrap(
                          spacing: 4,
                          runSpacing: 4,
                          children: [
                            if (task.stage != TaskStage.todo)
                              PlannerStagePill(
                                stage: task.stage,
                                editable: editable,
                                tokens: tokens,
                                palette: palette,
                                onSelected: onChangeStage,
                              ),
                            for (final tag in task.tags.take(2))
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
                        const SizedBox(height: 5),
                      ],
                      PencilStrikeText(
                        text: task.text,
                        struck: task.isDone,
                        maxLines: 2,
                        strikeColor: tokens.textMuted,
                        style: TextStyle(
                          color: task.isDone ? tokens.textMuted : tokens.text,
                          fontSize: AppTypography.bodySmallSize,
                          fontWeight: FontWeight.w600,
                          height: 1.3,
                        ),
                      ),
                      if (task.description.trim().isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          task.description.trim(),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: tokens.textMuted,
                            fontSize: AppTypography.metadataSize,
                            height: 1.35,
                          ),
                        ),
                      ],
                      if (showFooter) ...[
                        const SizedBox(height: AppSpacing.sm),
                        Row(
                          children: [
                            if (assignees.isNotEmpty)
                              PlannerAvatarStack(
                                names: assignees,
                                ringColor: palette.cardSurface,
                                tokens: tokens,
                                palette: palette,
                                size: 20,
                              ),
                            if (assignees.isNotEmpty &&
                                showDueDate &&
                                task.dueDate != null)
                              const SizedBox(width: AppSpacing.xs),
                            if (showDueDate && task.dueDate != null)
                              Expanded(
                                child: Text(
                                  formatPlannerDueDate(task.dueDate!),
                                  textAlign: TextAlign.right,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: overdue
                                        ? tokens.danger
                                        : tokens.textMuted,
                                    fontSize: AppTypography.compactMetadataSize,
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
                if (trailingAction != null) ...[
                  const SizedBox(width: 2),
                  trailingAction!,
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
