import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/node_payload.dart';

class AlignmentScaleInlineEditor extends StatefulWidget {
  const AlignmentScaleInlineEditor({
    super.key,
    required this.payload,
    required this.currentUserId,
    required this.onChanged,
    required this.onSave,
    required this.onCancel,
  });

  final AlignmentScalePayload payload;
  final String currentUserId;
  final ValueChanged<AlignmentScalePayload> onChanged;
  final VoidCallback onSave;
  final VoidCallback onCancel;

  @override
  State<AlignmentScaleInlineEditor> createState() =>
      _AlignmentScaleInlineEditorState();
}

class _AlignmentScaleInlineEditorState
    extends State<AlignmentScaleInlineEditor> {
  late final TextEditingController _titleController;
  late final Map<String, TextEditingController> _promptControllers;
  late final Map<String, TextEditingController> _minLabelControllers;
  late final Map<String, TextEditingController> _maxLabelControllers;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.payload.title);
    _promptControllers = {
      for (final question in widget.payload.questions)
        question.id: TextEditingController(text: question.prompt),
    };
    _minLabelControllers = {
      for (final question in widget.payload.questions)
        question.id: TextEditingController(text: question.minLabel),
    };
    _maxLabelControllers = {
      for (final question in widget.payload.questions)
        question.id: TextEditingController(text: question.maxLabel),
    };
  }

  @override
  void didUpdateWidget(covariant AlignmentScaleInlineEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.payload.title != widget.payload.title &&
        _titleController.text != widget.payload.title) {
      _titleController.text = widget.payload.title;
    }
    _syncControllers(
      _promptControllers,
      oldWidget.payload.questions,
      widget.payload.questions,
      (question) => question.prompt,
    );
    _syncControllers(
      _minLabelControllers,
      oldWidget.payload.questions,
      widget.payload.questions,
      (question) => question.minLabel,
    );
    _syncControllers(
      _maxLabelControllers,
      oldWidget.payload.questions,
      widget.payload.questions,
      (question) => question.maxLabel,
    );
  }

  void _syncControllers(
    Map<String, TextEditingController> controllers,
    List<AlignmentScaleQuestion> oldQuestions,
    List<AlignmentScaleQuestion> newQuestions,
    String Function(AlignmentScaleQuestion) textFor,
  ) {
    final newIds = newQuestions.map((question) => question.id).toSet();
    for (final id
        in controllers.keys.where((id) => !newIds.contains(id)).toList()) {
      controllers.remove(id)?.dispose();
    }
    for (final question in newQuestions) {
      final value = textFor(question);
      final controller = controllers[question.id];
      if (controller == null) {
        controllers[question.id] = TextEditingController(text: value);
      } else if (oldQuestions.any((old) => old.id == question.id) &&
          controller.text != value) {
        controller.text = value;
      }
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    for (final controller in [
      ..._promptControllers.values,
      ..._minLabelControllers.values,
      ..._maxLabelControllers.values,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  TextEditingController _controllerFor(
    Map<String, TextEditingController> controllers,
    String id,
  ) => controllers[id]!;

  AlignmentScaleQuestion _syncQuestion(AlignmentScaleQuestion question) =>
      question.copyWith(
        prompt: _controllerFor(_promptControllers, question.id).text,
        minLabel: _controllerFor(_minLabelControllers, question.id).text,
        maxLabel: _controllerFor(_maxLabelControllers, question.id).text,
      );

  AlignmentScalePayload _sync() => widget.payload.copyWith(
    title: _titleController.text,
    questions: [
      for (final question in widget.payload.questions) _syncQuestion(question),
    ],
  );

  void _emit() => widget.onChanged(_sync());

  void _addQuestion() {
    final synced = _sync();
    final nextIndex = synced.questions.length + 1;
    var suffix = nextIndex;
    var id = 'question-$suffix';
    while (synced.questions.any((question) => question.id == id)) {
      id = 'question-${++suffix}';
    }
    widget.onChanged(synced.addQuestion(id: id));
  }

  void _selectQuestion(String id) {
    widget.onChanged(_sync().setActiveQuestion(id));
  }

  void _removeQuestion(String id) {
    widget.onChanged(_sync().removeQuestion(id));
  }

  void _setMarker(double position) {
    widget.onChanged(_sync().withMarker(widget.currentUserId, position));
  }

  void _setMarkerAtFraction(double fraction) {
    _setMarker(fraction.clamp(0.0, 1.0).toDouble());
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final activeQuestion = widget.payload.activeQuestion;
    final minController = _controllerFor(
      _minLabelControllers,
      activeQuestion.id,
    );
    final maxController = _controllerFor(
      _maxLabelControllers,
      activeQuestion.id,
    );
    final position =
        activeQuestion.markersByUser[widget.currentUserId.trim()] ?? 0.5;
    final average = activeQuestion.averagePosition;
    final responseCount = activeQuestion.markersByUser.length;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color: Colors.transparent,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: isDark
                ? const [Color(0xFF283244), Color(0xFF171E2A)]
                : const [Color(0xFFF6F5F1), Color(0xFFE6E2D9)],
          ),
          border: Border.all(
            color: isDark
                ? Colors.white.withValues(alpha: 0.14)
                : const Color(0xFFB8B2A6),
            width: 1.2,
          ),
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.5 : 0.18),
              offset: const Offset(0, 8),
              blurRadius: 18,
            ),
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.42 : 0.16),
              offset: const Offset(0, 4),
              blurRadius: 0,
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(13),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: AppSpacing.xs,
                ),
                decoration: BoxDecoration(
                  color: Color.lerp(tokens.panelElevated, tokens.text, 0.06),
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(AppRadius.panel - AppBorder.thin),
                  ),
                  border: Border(
                    bottom: BorderSide(
                      color: tokens.panelBorder,
                      width: AppBorder.thin,
                    ),
                  ),
                ),
                child: Row(
                  children: [
                    const ExcludeSemantics(
                      child: Icon(
                        LucideIcons.slidersHorizontal,
                        size: AppIconSize.regular,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Expanded(
                      child: UiTextField(
                        key: const ValueKey('alignment-inline-title'),
                        controller: _titleController,
                        hint: 'Alignment Scale',
                        onChanged: (_) => _emit(),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm,
                        vertical: AppSpacing.xs,
                      ),
                      decoration: BoxDecoration(
                        color: tokens.panelBorder,
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                      ),
                      child: Text(
                        '$responseCount ${responseCount == 1 ? 'marker' : 'markers'}',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: tokens.textMuted,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                    UiIconButton(
                      icon: LucideIcons.check,
                      tooltip: 'Save alignment scale',
                      onPressed: widget.onSave,
                    ),
                    UiIconButton(
                      icon: LucideIcons.x,
                      tooltip: 'Cancel alignment scale changes',
                      onPressed: widget.onCancel,
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Semantics(
                          button: true,
                          label: 'Add alignment question',
                          sortKey: const OrdinalSortKey(4),
                          child: UiButton(
                            key: const ValueKey('alignment-add-question'),
                            variant: UiButtonVariant.outline,
                            prefix: const ExcludeSemantics(
                              child: Icon(LucideIcons.plus),
                            ),
                            onPressed: _addQuestion,
                            child: const Text('Add question'),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        UiTextField(
                          key: ValueKey(
                            'alignment-inline-prompt-${activeQuestion.id}',
                          ),
                          controller: _controllerFor(
                            _promptControllers,
                            activeQuestion.id,
                          ),
                          hint: 'Question',
                          onChanged: (_) => _emit(),
                        ),
                        if (widget.payload.questions.length > 1) ...[
                          const SizedBox(height: AppSpacing.sm),
                          Wrap(
                            spacing: AppSpacing.xs,
                            runSpacing: AppSpacing.xs,
                            children: [
                              for (
                                var i = 0;
                                i < widget.payload.questions.length;
                                i++
                              )
                                Semantics(
                                  button: true,
                                  label: 'Select question ${i + 1}',
                                  value:
                                      widget.payload.questions[i].id ==
                                          activeQuestion.id
                                      ? 'Selected'
                                      : 'Not selected',
                                  sortKey: OrdinalSortKey(10 + i.toDouble()),
                                  child: UiButton(
                                    key: ValueKey(
                                      'alignment-select-question-${widget.payload.questions[i].id}',
                                    ),
                                    size: UiButtonSize.sm,
                                    variant:
                                        widget.payload.questions[i].id ==
                                            activeQuestion.id
                                        ? UiButtonVariant.primary
                                        : UiButtonVariant.outline,
                                    onPressed: () => _selectQuestion(
                                      widget.payload.questions[i].id,
                                    ),
                                    child: Text('Q${i + 1}'),
                                  ),
                                ),
                            ],
                          ),
                        ],
                        const SizedBox(height: AppSpacing.lg),
                        Row(
                          children: [
                            Expanded(
                              child: UiTextField(
                                key: ValueKey(
                                  'alignment-inline-min-label-${activeQuestion.id}',
                                ),
                                controller: minController,
                                hint: 'Left label',
                                onChanged: (_) => _emit(),
                              ),
                            ),
                            const SizedBox(width: AppSpacing.xs),
                            Expanded(
                              child: UiTextField(
                                key: ValueKey(
                                  'alignment-inline-max-label-${activeQuestion.id}',
                                ),
                                controller: maxController,
                                hint: 'Right label',
                                onChanged: (_) => _emit(),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.md),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Your position',
                                style: Theme.of(context).textTheme.labelMedium
                                    ?.copyWith(color: tokens.text),
                              ),
                            ),
                            Text(
                              '${(position * 100).round()}%',
                              style: Theme.of(context).textTheme.labelMedium
                                  ?.copyWith(
                                    color: tokens.text,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                            ),
                            if (widget.payload.questions.length > 1)
                              Semantics(
                                button: true,
                                label: 'Remove active alignment question',
                                sortKey: const OrdinalSortKey(5),
                                child: IconButton(
                                  key: const ValueKey(
                                    'alignment-remove-question',
                                  ),
                                  tooltip: 'Remove question',
                                  onPressed: () =>
                                      _removeQuestion(activeQuestion.id),
                                  icon: const ExcludeSemantics(
                                    child: Icon(LucideIcons.trash2),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        Semantics(
                          container: true,
                          label: 'Your alignment position',
                          value: '${(position * 100).round()} percent',
                          child: Row(
                            children: [
                              Expanded(
                                child: Slider(
                                  key: const ValueKey(
                                    'alignment-inline-slider',
                                  ),
                                  value: position,
                                  min: 0,
                                  max: 1,
                                  divisions: 100,
                                  label: '${(position * 100).round()}%',
                                  onChanged: _setMarker,
                                ),
                              ),
                              Semantics(
                                button: true,
                                label: 'Move alignment marker left',
                                sortKey: const OrdinalSortKey(0),
                                child: IconButton(
                                  tooltip: 'Move marker left',
                                  onPressed: () =>
                                      _setMarkerAtFraction(position - 0.01),
                                  icon: const ExcludeSemantics(
                                    child: Icon(LucideIcons.chevronLeft),
                                  ),
                                ),
                              ),
                              Semantics(
                                button: true,
                                label: 'Move alignment marker right',
                                sortKey: const OrdinalSortKey(1),
                                child: IconButton(
                                  tooltip: 'Move marker right',
                                  onPressed: () =>
                                      _setMarkerAtFraction(position + 0.01),
                                  icon: const ExcludeSemantics(
                                    child: Icon(LucideIcons.chevronRight),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                minController.text.trim().isEmpty
                                    ? 'Strongly Disagree'
                                    : minController.text,
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(
                                      color: tokens.textMuted,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                              ),
                            ),
                            Text(
                              '${average == null ? 'No responses' : 'Average ${(average * 100).round()}%'} ? $responseCount ${responseCount == 1 ? 'marker' : 'markers'}',
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(
                                    color: tokens.textMuted,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                            ),
                            Expanded(
                              child: Text(
                                maxController.text.trim().isEmpty
                                    ? 'Strongly Agree'
                                    : maxController.text,
                                textAlign: TextAlign.end,
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(
                                      color: tokens.textMuted,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
