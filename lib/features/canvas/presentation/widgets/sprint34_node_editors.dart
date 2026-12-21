import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:varian/app/responsive.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/node_payload.dart';

/// Shared Varian dialog container used by Sprint 3/4 interactive node editors.
class _NodeEditorDialogShell extends StatelessWidget {
  final String semanticsLabel;
  final bool embedded;
  final String title;
  final String subtitle;
  final IconData icon;
  final double maxWidth;
  final double maxHeight;
  final Widget body;
  final Widget? leadingFooterAction;
  final Key saveButtonKey;
  final VoidCallback onSave;

  const _NodeEditorDialogShell({
    required this.semanticsLabel,
    this.embedded = false,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.body,
    required this.saveButtonKey,
    required this.onSave,
    this.maxWidth = 560,
    this.maxHeight = 680,
    this.leadingFooterAction,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final compact = AppResponsive.isNarrow(context);
    final isDocked = UiDockedPanelScope.isDockedOf(context);
    final content = Container(
      decoration: isDocked || embedded
          ? BoxDecoration(
              color: tokens.panel,
              borderRadius: BorderRadius.circular(tokens.panelRadius),
              border: Border.all(
                color: tokens.panelBorder,
                width: AppBorder.thin,
              ),
            )
          : BoxDecoration(
              color: tokens.panel,
              borderRadius: BorderRadius.circular(AppRadius.dialog),
              border: Border.all(
                color: tokens.panelBorder,
                width: AppBorder.thin,
              ),
            ),
      child: Column(
        mainAxisSize: embedded ? MainAxisSize.max : MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.md,
              AppSpacing.md,
              AppSpacing.sm,
            ),
            child: AppDialogHeader(
              title: title,
              subtitle: subtitle,
              icon: icon,
              onClose: embedded || isDocked
                  ? null
                  : () => Navigator.of(context).pop(),
              showRule: true,
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              child: body,
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.sm,
            ),
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(
                  color: tokens.panelBorder,
                  width: AppBorder.thin,
                ),
              ),
            ),
            child: compact
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (leadingFooterAction != null) ...[
                        leadingFooterAction!,
                        const SizedBox(height: AppSpacing.sm),
                      ],
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          if (!embedded) ...[
                            UiButton(
                              variant: UiButtonVariant.ghost,
                              onPressed: () => Navigator.of(context).pop(),
                              child: const Text('Cancel'),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                          ],
                          UiButton(
                            key: saveButtonKey,
                            variant: UiButtonVariant.primary,
                            onPressed: onSave,
                            child: Text(embedded ? 'Save' : 'Save'),
                          ),
                        ],
                      ),
                    ],
                  )
                : Row(
                    children: [
                      ?leadingFooterAction,
                      const Spacer(),
                      if (!embedded) ...[
                        UiButton(
                          variant: UiButtonVariant.ghost,
                          onPressed: () => Navigator.of(context).pop(),
                          child: const Text('Cancel'),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                      ],
                      UiButton(
                        key: saveButtonKey,
                        variant: UiButtonVariant.primary,
                        onPressed: onSave,
                        child: const Text('Save'),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
    if (embedded) return content;
    return UiDialog(
      semanticsLabel: semanticsLabel,
      constraints: AppResponsive.dialogConstraints(
        context,
        maxWidth: maxWidth,
        maxHeight: maxHeight,
      ),
      builder: (context, style) => SizedBox(
        width: AppResponsive.dialogWidth(context, preferred: maxWidth),
        height: AppResponsive.dialogHeight(context, preferred: maxHeight),
        child: content,
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  final String text;
  final AppTokens tokens;

  const _FieldLabel({required this.text, required this.tokens});

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
        color: tokens.textMuted,
        fontWeight: FontWeight.w600,
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 1. CodeBlockEditorDialog
// ---------------------------------------------------------------------------

/// Interactive editor dialog for [CodeBlockPayload] nodes.
class CodeBlockEditorDialog extends StatefulWidget {
  final CodeBlockPayload initialPayload;

  const CodeBlockEditorDialog({super.key, required this.initialPayload});

  static const Map<String, String> languageItems = <String, String>{
    'Dart': 'dart',
    'TypeScript': 'typescript',
    'Python': 'python',
    'SQL': 'sql',
    'JSON': 'json',
    'YAML': 'yaml',
  };

  @override
  State<CodeBlockEditorDialog> createState() => _CodeBlockEditorDialogState();
}

class _CodeBlockEditorDialogState extends State<CodeBlockEditorDialog> {
  late final TextEditingController _titleController;
  late final TextEditingController _codeController;
  late String _language;
  late bool _showLineNumbers;
  bool _copied = false;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.initialPayload.title);
    _codeController = TextEditingController(text: widget.initialPayload.code);
    _language = widget.initialPayload.language.trim().isEmpty
        ? 'dart'
        : widget.initialPayload.language;
    _showLineNumbers = widget.initialPayload.showLineNumbers;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  Map<String, String> get _availableLanguages {
    if (CodeBlockEditorDialog.languageItems.containsValue(_language)) {
      return CodeBlockEditorDialog.languageItems;
    }
    return <String, String>{
      ...CodeBlockEditorDialog.languageItems,
      _language.toUpperCase(): _language,
    };
  }

  Future<void> _copyCode() async {
    await Clipboard.setData(ClipboardData(text: _codeController.text));
    if (!mounted) return;
    setState(() => _copied = true);
  }

  void _save() {
    final trimmedTitle = _titleController.text.trim();
    Navigator.of(context).pop(
      widget.initialPayload.copyWith(
        title: trimmedTitle.isEmpty ? 'Code Block' : trimmedTitle,
        language: _language,
        showLineNumbers: _showLineNumbers,
        code: _codeController.text,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return _NodeEditorDialogShell(
      semanticsLabel: 'Edit Code Block',
      title: 'Code Block',
      subtitle: 'Edit source snippet, syntax language, and display options.',
      icon: LucideIcons.code,
      maxWidth: 600,
      maxHeight: 680,
      saveButtonKey: const ValueKey('code-block-save'),
      onSave: _save,
      leadingFooterAction: UiButton(
        key: const ValueKey('code-block-copy'),
        variant: UiButtonVariant.outline,
        prefix: Icon(
          _copied ? LucideIcons.check : LucideIcons.files,
          size: AppIconSize.regular,
        ),
        onPressed: _copyCode,
        child: Text(_copied ? 'Copied' : 'Copy code'),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _FieldLabel(text: 'Title', tokens: tokens),
          const SizedBox(height: AppSpacing.xs),
          UiTextField(
            key: const ValueKey('code-block-title-field'),
            controller: _titleController,
            hint: 'e.g. API Request Handler',
          ),
          const SizedBox(height: AppSpacing.md),
          _FieldLabel(text: 'Language', tokens: tokens),
          const SizedBox(height: AppSpacing.xs),
          UiSelect<String>(
            key: const ValueKey('code-block-language-select'),
            items: _availableLanguages,
            value: _language,
            label: 'LANGUAGE',
            onChanged: (value) {
              if (value != null) {
                setState(() => _language = value);
              }
            },
          ),
          const SizedBox(height: AppSpacing.md),
          UiSwitch(
            key: const ValueKey('code-block-line-numbers-switch'),
            value: _showLineNumbers,
            label: const Text('Show line numbers'),
            onChange: (value) => setState(() => _showLineNumbers = value),
          ),
          const SizedBox(height: AppSpacing.md),
          _FieldLabel(text: 'Code', tokens: tokens),
          const SizedBox(height: AppSpacing.xs),
          UiTextField(
            key: const ValueKey('code-block-code-field'),
            controller: _codeController,
            hint: 'Paste or write code...',
            minLines: 8,
            maxLines: 14,
            autocorrect: false,
            enableSuggestions: false,
            keyboardType: TextInputType.multiline,
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 2. PollInteractionDialog
// ---------------------------------------------------------------------------

/// Interactive voting and editing dialog for [PollPayload] nodes.
/// Inline (non-dialog) poll editor hosted inside a canvas card.
/// Edits the question and option labels, reporting each change via
/// [onChanged]; [onSave]/[onCancel] fire from the footer actions.
/// The poll-inline-question key is the test/host contract.
class PollInlineEditor extends StatefulWidget {
  final PollPayload payload;
  final String? currentUserId;
  final ValueChanged<PollPayload> onChanged;
  final VoidCallback onSave;
  final VoidCallback onCancel;

  const PollInlineEditor({
    super.key,
    required this.payload,
    this.currentUserId,
    required this.onChanged,
    required this.onSave,
    required this.onCancel,
  });

  @override
  State<PollInlineEditor> createState() => _PollInlineEditorState();
}

class _PollInlineEditorState extends State<PollInlineEditor> {
  late final TextEditingController _questionController;
  final Map<String, TextEditingController> _optionControllers =
      <String, TextEditingController>{};

  @override
  void initState() {
    super.initState();
    _questionController = TextEditingController(text: widget.payload.question);
    _questionController.addListener(_emit);
    for (final option in widget.payload.options) {
      final controller = TextEditingController(text: option.label);
      controller.addListener(_emit);
      _optionControllers[option.id] = controller;
    }
  }

  @override
  void dispose() {
    _questionController.removeListener(_emit);
    _questionController.dispose();
    for (final controller in _optionControllers.values) {
      controller.removeListener(_emit);
      controller.dispose();
    }
    super.dispose();
  }

  void _emit() {
    final trimmed = _questionController.text.trim();
    final options = <PollOption>[
      for (final option in widget.payload.options)
        option.copyWith(
          label: _optionControllers[option.id]?.text.trim().isNotEmpty == true
              ? _optionControllers[option.id]!.text.trim()
              : option.label,
        ),
    ];
    widget.onChanged(
      widget.payload.copyWith(
        question: trimmed.isEmpty ? 'Team Poll' : trimmed,
        options: options,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final voterId = widget.currentUserId;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        UiTextField(
          key: const ValueKey('poll-inline-question'),
          controller: _questionController,
          hint: 'Ask the team a question...',
        ),
        const SizedBox(height: AppSpacing.sm),
        for (final option in widget.payload.options) ...[
          Row(
            children: [
              Expanded(
                child: UiTextField(
                  key: ValueKey('poll-inline-option-${option.id}'),
                  controller: _optionControllers[option.id],
                  hint: option.label,
                ),
              ),
              if (voterId != null) ...[
                const SizedBox(width: AppSpacing.xs),
                UiButton(
                  key: ValueKey('poll-inline-vote-${option.id}'),
                  size: UiButtonSize.sm,
                  variant: option.voterIds.contains(voterId)
                      ? UiButtonVariant.primary
                      : UiButtonVariant.outline,
                  onPressed: () {
                    final voted = widget.payload.withVote(option.id, voterId);
                    widget.onChanged(voted);
                  },
                  child: Text('${option.voterIds.length}'),
                ),
              ],
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
        ],
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            UiButton(
              variant: UiButtonVariant.ghost,
              onPressed: widget.onCancel,
              child: const Text('Cancel'),
            ),
            const SizedBox(width: AppSpacing.sm),
            UiButton(
              variant: UiButtonVariant.primary,
              onPressed: widget.onSave,
              child: const Text('Save'),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xxs),
        // Muted hint keeps token usage explicit for the inline host.
        Text('', style: TextStyle(color: tokens.textMuted, fontSize: 0)),
      ],
    );
  }
}

class PollInteractionDialog extends StatefulWidget {
  final PollPayload initialPayload;
  final String currentUserId;

  const PollInteractionDialog({
    super.key,
    required this.initialPayload,
    required this.currentUserId,
  });

  @override
  State<PollInteractionDialog> createState() => _PollInteractionDialogState();
}

class _PollInteractionDialogState extends State<PollInteractionDialog> {
  late final TextEditingController _questionController;
  late final TextEditingController _newOptionController;
  late final Map<String, TextEditingController> _optionControllers;
  late PollPayload _payload;
  int _nextOptionSeq = 1;

  @override
  void initState() {
    super.initState();
    _payload = widget.initialPayload.clone();
    _questionController = TextEditingController(text: _payload.question);
    _newOptionController = TextEditingController();
    _optionControllers = <String, TextEditingController>{
      for (final option in _payload.options)
        option.id: TextEditingController(text: option.label),
    };
  }

  @override
  void dispose() {
    _questionController.dispose();
    _newOptionController.dispose();
    for (final controller in _optionControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  PollPayload _syncedPayload() {
    final trimmedQuestion = _questionController.text.trim();
    final updatedOptions = <PollOption>[
      for (final option in _payload.options)
        option.copyWith(
          label:
              (_optionControllers[option.id]?.text.trim().isNotEmpty ?? false)
              ? _optionControllers[option.id]!.text.trim()
              : option.label,
        ),
    ];
    return _payload.copyWith(
      question: trimmedQuestion.isEmpty ? 'Team Poll' : trimmedQuestion,
      options: updatedOptions,
    );
  }

  void _toggleVote(String optionId) {
    setState(() {
      _payload = _syncedPayload().withVote(optionId, widget.currentUserId);
    });
  }

  void _addOption() {
    final existingIds = _payload.options.map((o) => o.id).toSet();
    var candidateId = 'opt-${_payload.options.length + _nextOptionSeq}';
    while (existingIds.contains(candidateId)) {
      _nextOptionSeq++;
      candidateId = 'opt-${_payload.options.length + _nextOptionSeq}';
    }
    _nextOptionSeq++;

    final rawLabel = _newOptionController.text.trim();
    final label = rawLabel.isEmpty
        ? 'Option ${_payload.options.length + 1}'
        : rawLabel;

    final controller = TextEditingController(text: label);
    _optionControllers[candidateId] = controller;
    _newOptionController.clear();

    setState(() {
      final synced = _syncedPayload();
      _payload = synced.copyWith(
        options: [
          ...synced.options,
          PollOption(id: candidateId, label: label),
        ],
      );
    });
  }

  void _removeOption(String optionId) {
    if (_payload.options.length <= 1) return;
    final removedController = _optionControllers.remove(optionId);
    removedController?.dispose();
    setState(() {
      final synced = _syncedPayload();
      _payload = synced.copyWith(
        options: synced.options.where((o) => o.id != optionId).toList(),
      );
    });
  }

  void _save() {
    Navigator.of(context).pop(_syncedPayload());
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final totalVotes = _payload.totalVotes;

    return _NodeEditorDialogShell(
      semanticsLabel: 'Edit Poll',
      title: 'Team Poll',
      subtitle: 'Click an option to cast or toggle your vote, or edit choices.',
      icon: LucideIcons.chartColumn,
      maxWidth: 560,
      maxHeight: 680,
      saveButtonKey: const ValueKey('poll-save'),
      onSave: _save,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _FieldLabel(text: 'Question', tokens: tokens),
          const SizedBox(height: AppSpacing.xs),
          UiTextField(
            key: const ValueKey('poll-question-field'),
            controller: _questionController,
            hint: 'Ask the team a question...',
          ),
          const SizedBox(height: AppSpacing.md),
          UiSwitch(
            key: const ValueKey('poll-allow-multiple-switch'),
            value: _payload.allowMultiple,
            label: const Text('Allow multiple selections'),
            onChange: (value) {
              setState(() {
                _payload = _syncedPayload().copyWith(allowMultiple: value);
              });
            },
          ),
          const SizedBox(height: AppSpacing.md),
          _FieldLabel(
            text:
                'Options ($totalVotes total ${totalVotes == 1 ? 'vote' : 'votes'})',
            tokens: tokens,
          ),
          const SizedBox(height: AppSpacing.sm),
          for (final option in _payload.options) ...[
            _PollOptionCard(
              option: option,
              controller: _optionControllers[option.id]!,
              voted: option.voterIds.contains(widget.currentUserId.trim()),
              totalVotes: totalVotes,
              allowMultiple: _payload.allowMultiple,
              canRemove: _payload.options.length > 1,
              onToggleVote: () => _toggleVote(option.id),
              onLabelChanged: (_) => setState(() {}),
              onRemove: () => _removeOption(option.id),
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
          const SizedBox(height: AppSpacing.xs),
          Row(
            children: [
              Expanded(
                child: UiTextField(
                  key: const ValueKey('poll-new-option-field'),
                  controller: _newOptionController,
                  hint: 'Add another option...',
                  onSubmitted: (_) => _addOption(),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              UiButton(
                key: const ValueKey('poll-add-option'),
                variant: UiButtonVariant.outline,
                prefix: const Icon(LucideIcons.plus, size: AppIconSize.regular),
                onPressed: _addOption,
                child: const Text('Add Option'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PollOptionCard extends StatelessWidget {
  final PollOption option;
  final TextEditingController controller;
  final bool voted;
  final int totalVotes;
  final bool allowMultiple;
  final bool canRemove;
  final VoidCallback onToggleVote;
  final ValueChanged<String> onLabelChanged;
  final VoidCallback onRemove;

  const _PollOptionCard({
    required this.option,
    required this.controller,
    required this.voted,
    required this.totalVotes,
    required this.allowMultiple,
    required this.canRemove,
    required this.onToggleVote,
    required this.onLabelChanged,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final votes = option.voterIds.length;
    final ratio = totalVotes > 0 ? votes / totalVotes : 0.0;
    final percent = (ratio * 100).round();
    final displayLabel = controller.text.trim().isEmpty
        ? option.label
        : controller.text.trim();

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: tokens.panelElevated,
        borderRadius: BorderRadius.circular(AppRadius.panel),
        border: Border.all(
          color: voted ? tokens.accent : tokens.panelBorder,
          width: AppBorder.thin,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Material(
            color: Colors.transparent,
            child: UiPressable(
              key: ValueKey('poll-option-vote-${option.id}'),
              onTap: onToggleVote,
              borderRadius: BorderRadius.circular(AppRadius.control),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.xs,
                  vertical: AppSpacing.xs,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Icon(
                          voted
                              ? (allowMultiple
                                    ? LucideIcons.squareCheckBig
                                    : LucideIcons.circleCheck)
                              : (allowMultiple
                                    ? LucideIcons.square
                                    : LucideIcons.circle),
                          size: AppIconSize.large,
                          color: voted ? tokens.accent : tokens.textMuted,
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Text(
                            displayLabel,
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(
                                  color: tokens.text,
                                  fontWeight: voted
                                      ? FontWeight.w600
                                      : FontWeight.w500,
                                ),
                          ),
                        ),
                        Text(
                          '$votes ($percent%)',
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                color: voted ? tokens.accent : tokens.textMuted,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                      child: UiLinearProgressIndicator(
                        value: ratio,
                        height: AppSpacing.sm,
                        semanticsLabel: 'Poll option votes',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Expanded(
                child: UiTextField(
                  key: ValueKey('poll-option-label-${option.id}'),
                  controller: controller,
                  hint: 'Option label',
                  onChanged: onLabelChanged,
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              UiIconButton(
                key: ValueKey('poll-option-remove-${option.id}'),
                icon: LucideIcons.delete,
                tooltip: 'Remove option',
                onPressed: canRemove ? onRemove : null,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 3. AlignmentScaleInteractionDialog
// ---------------------------------------------------------------------------

/// Interactive marker-placement and editing dialog for [AlignmentScalePayload].
class AlignmentScaleInteractionDialog extends StatefulWidget {
  final AlignmentScalePayload initialPayload;
  final String currentUserId;

  const AlignmentScaleInteractionDialog({
    super.key,
    required this.initialPayload,
    required this.currentUserId,
  });

  @override
  State<AlignmentScaleInteractionDialog> createState() =>
      _AlignmentScaleInteractionDialogState();
}

class _AlignmentScaleInteractionDialogState
    extends State<AlignmentScaleInteractionDialog> {
  late final TextEditingController _promptController;
  late final TextEditingController _minLabelController;
  late final TextEditingController _maxLabelController;
  late AlignmentScalePayload _payload;
  late double _sliderValue;

  @override
  void initState() {
    super.initState();
    _payload = widget.initialPayload.clone();
    _promptController = TextEditingController(text: _payload.prompt);
    _minLabelController = TextEditingController(text: _payload.minLabel);
    _maxLabelController = TextEditingController(text: _payload.maxLabel);
    _sliderValue = _payload.markersByUser[widget.currentUserId.trim()] ?? 0.5;
  }

  @override
  void dispose() {
    _promptController.dispose();
    _minLabelController.dispose();
    _maxLabelController.dispose();
    super.dispose();
  }

  void _onSliderChanged(double value) {
    setState(() {
      _sliderValue = value;
      _payload = _payload.withMarker(widget.currentUserId, value);
    });
  }

  void _save() {
    final trimmedPrompt = _promptController.text.trim();
    final trimmedMin = _minLabelController.text.trim();
    final trimmedMax = _maxLabelController.text.trim();
    Navigator.of(context).pop(
      _payload.copyWith(
        prompt: trimmedPrompt.isEmpty ? 'How aligned are we?' : trimmedPrompt,
        minLabel: trimmedMin.isEmpty ? 'Strongly Disagree' : trimmedMin,
        maxLabel: trimmedMax.isEmpty ? 'Strongly Agree' : trimmedMax,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final avg = _payload.averagePosition;
    final responseCount = _payload.markersByUser.length;
    final averageText = avg == null
        ? 'No responses yet'
        : 'Average: ${(avg * 100).round()}% ($responseCount ${responseCount == 1 ? 'response' : 'responses'})';

    return _NodeEditorDialogShell(
      semanticsLabel: 'Edit Alignment Scale',
      title: 'Alignment Scale',
      subtitle: 'Place your marker on the spectrum and customize scale labels.',
      icon: LucideIcons.slidersHorizontal,
      maxWidth: 540,
      maxHeight: 620,
      saveButtonKey: const ValueKey('alignment-save'),
      onSave: _save,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _FieldLabel(text: 'Prompt', tokens: tokens),
          const SizedBox(height: AppSpacing.xs),
          UiTextField(
            key: const ValueKey('alignment-prompt-field'),
            controller: _promptController,
            hint: 'How aligned are we?',
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _FieldLabel(text: 'Left Label (0%)', tokens: tokens),
                    const SizedBox(height: AppSpacing.xs),
                    UiTextField(
                      key: const ValueKey('alignment-min-label-field'),
                      controller: _minLabelController,
                      hint: 'Strongly Disagree',
                      onChanged: (_) => setState(() {}),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _FieldLabel(text: 'Right Label (100%)', tokens: tokens),
                    const SizedBox(height: AppSpacing.xs),
                    UiTextField(
                      key: const ValueKey('alignment-max-label-field'),
                      controller: _maxLabelController,
                      hint: 'Strongly Agree',
                      onChanged: (_) => setState(() {}),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: tokens.panelElevated,
              borderRadius: BorderRadius.circular(AppRadius.panel),
              border: Border.all(
                color: tokens.panelBorder,
                width: AppBorder.thin,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xs,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      'Your position: ${(_sliderValue * 100).round()}%',
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: tokens.text,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      averageText,
                      key: const ValueKey('alignment-average-readout'),
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: tokens.accent,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                UiSlider(
                  key: const ValueKey('alignment-slider'),
                  value: _sliderValue,
                  min: 0.0,
                  max: 1.0,
                  activeColor: tokens.accent,
                  onChanged: _onSliderChanged,
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Text(
                        _minLabelController.text.trim().isEmpty
                            ? 'Strongly Disagree'
                            : _minLabelController.text.trim(),
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: tokens.textMuted,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Flexible(
                      child: Text(
                        _maxLabelController.text.trim().isEmpty
                            ? 'Strongly Agree'
                            : _maxLabelController.text.trim(),
                        textAlign: TextAlign.end,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: tokens.textMuted,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 4. Matrix2x2EditorDialog
// ---------------------------------------------------------------------------

/// Interactive editor dialog for [Matrix2x2Payload] nodes.
class Matrix2x2EditorDialog extends StatefulWidget {
  final Matrix2x2Payload initialPayload;
  final bool embedded;
  final ValueChanged<Matrix2x2Payload>? onSave;
  final VoidCallback? onCancel;

  const Matrix2x2EditorDialog({
    super.key,
    required this.initialPayload,
    this.embedded = false,
    this.onSave,
    this.onCancel,
  });

  @override
  State<Matrix2x2EditorDialog> createState() => _Matrix2x2EditorDialogState();
}

class _Matrix2x2EditorDialogState extends State<Matrix2x2EditorDialog> {
  static const List<String> _quadrantPositionLabels = <String>[
    'Top-Left Quadrant',
    'Top-Right Quadrant',
    'Bottom-Left Quadrant',
    'Bottom-Right Quadrant',
  ];

  late final TextEditingController _titleController;
  late final TextEditingController _xAxisController;
  late final TextEditingController _yAxisController;
  late final List<TextEditingController> _quadrantControllers;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.initialPayload.title);
    _xAxisController = TextEditingController(
      text: widget.initialPayload.xAxisLabel,
    );
    _yAxisController = TextEditingController(
      text: widget.initialPayload.yAxisLabel,
    );
    _quadrantControllers = List<TextEditingController>.generate(
      4,
      (index) => TextEditingController(
        text: widget.initialPayload.quadrantLabels[index],
      ),
    );
  }

  @override
  void dispose() {
    _titleController.dispose();
    _xAxisController.dispose();
    _yAxisController.dispose();
    for (final controller in _quadrantControllers) {
      controller.dispose();
    }
    super.dispose();
  }

  void _save() {
    final trimmedTitle = _titleController.text.trim();
    final trimmedX = _xAxisController.text.trim();
    final trimmedY = _yAxisController.text.trim();
    final labels = List<String>.generate(4, (index) {
      final value = _quadrantControllers[index].text.trim();
      return value.isEmpty
          ? Matrix2x2Payload.defaultQuadrantLabels[index]
          : value;
    });
    final updated = widget.initialPayload.copyWith(
      title: trimmedTitle.isEmpty ? 'Prioritization Matrix' : trimmedTitle,
      xAxisLabel: trimmedX.isEmpty ? 'Effort' : trimmedX,
      yAxisLabel: trimmedY.isEmpty ? 'Impact' : trimmedY,
      quadrantLabels: labels,
    );
    if (widget.embedded) {
      widget.onSave?.call(updated);
    } else {
      Navigator.of(context).pop(updated);
    }
  }

  Widget _buildQuadrantField(int index, AppTokens tokens) {
    final swatchColor = widget.initialPayload.quadrantColors[index];
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: tokens.panelElevated,
        borderRadius: BorderRadius.circular(AppRadius.panel),
        border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: swatchColor,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: tokens.panelBorder,
                    width: AppBorder.thin,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: _FieldLabel(
                  text: _quadrantPositionLabels[index],
                  tokens: tokens,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          UiTextField(
            key: ValueKey('matrix-quadrant-$index'),
            controller: _quadrantControllers[index],
            hint: Matrix2x2Payload.defaultQuadrantLabels[index],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return _NodeEditorDialogShell(
      semanticsLabel: 'Edit 2x2 Matrix',
      embedded: widget.embedded,
      title: '2x2 Matrix',
      subtitle: 'Customize matrix title, axes, and quadrant labels.',
      icon: LucideIcons.layoutGrid,
      maxWidth: 560,
      maxHeight: 640,
      saveButtonKey: const ValueKey('matrix-save'),
      onSave: _save,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _FieldLabel(text: 'Matrix Title', tokens: tokens),
          const SizedBox(height: AppSpacing.xs),
          UiTextField(
            key: const ValueKey('matrix-title-field'),
            controller: _titleController,
            hint: 'Prioritization Matrix',
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _FieldLabel(text: 'X-Axis Label', tokens: tokens),
                    const SizedBox(height: AppSpacing.xs),
                    UiTextField(
                      key: const ValueKey('matrix-x-axis-field'),
                      controller: _xAxisController,
                      hint: 'Effort',
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _FieldLabel(text: 'Y-Axis Label', tokens: tokens),
                    const SizedBox(height: AppSpacing.xs),
                    UiTextField(
                      key: const ValueKey('matrix-y-axis-field'),
                      controller: _yAxisController,
                      hint: 'Impact',
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          _FieldLabel(text: 'Quadrants', tokens: tokens),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Expanded(child: _buildQuadrantField(0, tokens)),
              const SizedBox(width: AppSpacing.sm),
              Expanded(child: _buildQuadrantField(1, tokens)),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Expanded(child: _buildQuadrantField(2, tokens)),
              const SizedBox(width: AppSpacing.sm),
              Expanded(child: _buildQuadrantField(3, tokens)),
            ],
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 5. TimelineEditorDialog
// ---------------------------------------------------------------------------

class _EditableTimelineRow {
  TimelineItem item;
  final TextEditingController titleController;

  _EditableTimelineRow({required this.item})
    : titleController = TextEditingController(text: item.title);

  void dispose() {
    titleController.dispose();
  }
}

/// Interactive editor dialog for [TimelinePayload] nodes.
class TimelineEditorDialog extends StatefulWidget {
  final TimelinePayload initialPayload;
  final bool embedded;
  final ValueChanged<TimelinePayload>? onSave;
  final VoidCallback? onCancel;

  const TimelineEditorDialog({
    super.key,
    required this.initialPayload,
    this.embedded = false,
    this.onSave,
    this.onCancel,
  });

  @override
  State<TimelineEditorDialog> createState() => _TimelineEditorDialogState();
}

class _TimelineEditorDialogState extends State<TimelineEditorDialog> {
  static const List<Color> _itemPalette = <Color>[
    Color(0xFF2563EB),
    Color(0xFF0D9488),
    Color(0xFFD97706),
    Color(0xFF7C3AED),
    Color(0xFFDB2777),
  ];

  late final TextEditingController _titleController;
  late final List<_EditableTimelineRow> _rows;
  int _nextItemSeq = 1;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.initialPayload.title);
    _rows = [
      for (final item in widget.initialPayload.items)
        _EditableTimelineRow(item: item.clone()),
    ];
  }

  @override
  void dispose() {
    _titleController.dispose();
    for (final row in _rows) {
      row.dispose();
    }
    super.dispose();
  }

  void _addItem() {
    final existingIds = _rows.map((row) => row.item.id).toSet();
    var candidateId = 'item-${_rows.length + _nextItemSeq}';
    while (existingIds.contains(candidateId)) {
      _nextItemSeq++;
      candidateId = 'item-${_rows.length + _nextItemSeq}';
    }
    _nextItemSeq++;

    final color = _itemPalette[_rows.length % _itemPalette.length];
    final newItem = TimelineItem(
      id: candidateId,
      title: 'Timeline Item ${_rows.length + 1}',
      startFraction: 0.15,
      endFraction: 0.45,
      lane: _rows.length,
      color: color,
    );
    setState(() {
      _rows.add(_EditableTimelineRow(item: newItem));
    });
  }

  void _removeItem(int index) {
    if (index < 0 || index >= _rows.length) return;
    setState(() {
      final removed = _rows.removeAt(index);
      removed.dispose();
    });
  }

  void _save() {
    final trimmedTitle = _titleController.text.trim();
    final updatedItems = <TimelineItem>[
      for (var i = 0; i < _rows.length; i++)
        _rows[i].item.copyWith(
          title: _rows[i].titleController.text.trim().isEmpty
              ? 'Untitled'
              : _rows[i].titleController.text.trim(),
          lane: i,
        ),
    ];
    final updated = widget.initialPayload.copyWith(
      title: trimmedTitle.isEmpty ? 'Project Roadmap' : trimmedTitle,
      items: updatedItems,
    );
    if (widget.embedded) {
      widget.onSave?.call(updated);
    } else {
      Navigator.of(context).pop(updated);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return _NodeEditorDialogShell(
      semanticsLabel: 'Edit Timeline',
      embedded: widget.embedded,
      title: 'Timeline',
      subtitle: 'Add, remove, and adjust roadmap items and milestones.',
      icon: LucideIcons.squareDashed,
      maxWidth: 600,
      maxHeight: 680,
      saveButtonKey: const ValueKey('timeline-save'),
      onSave: _save,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _FieldLabel(text: 'Timeline Title', tokens: tokens),
          const SizedBox(height: AppSpacing.xs),
          UiTextField(
            key: const ValueKey('timeline-title-field'),
            controller: _titleController,
            hint: 'Project Roadmap',
          ),
          const SizedBox(height: AppSpacing.lg),
          Row(
            children: [
              _FieldLabel(text: 'Items (${_rows.length})', tokens: tokens),
              const Spacer(),
              UiButton(
                key: const ValueKey('timeline-add-item'),
                variant: UiButtonVariant.outline,
                size: UiButtonSize.sm,
                prefix: const Icon(LucideIcons.plus, size: AppIconSize.regular),
                onPressed: _addItem,
                child: const Text('Add Item'),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          if (_rows.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(AppSpacing.lg),
              decoration: BoxDecoration(
                color: tokens.panelElevated,
                borderRadius: BorderRadius.circular(AppRadius.panel),
                border: Border.all(
                  color: tokens.panelBorder,
                  width: AppBorder.thin,
                ),
              ),
              child: Text(
                'No timeline items yet. Click Add Item to create one.',
                textAlign: TextAlign.center,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: tokens.textMuted),
              ),
            ),
          for (var i = 0; i < _rows.length; i++) ...[
            _buildItemCard(i, _rows[i], tokens),
            const SizedBox(height: AppSpacing.sm),
          ],
        ],
      ),
    );
  }

  Widget _buildItemCard(int index, _EditableTimelineRow row, AppTokens tokens) {
    final item = row.item;
    final startPct = (item.startFraction * 100).round();
    final endPct = (item.endFraction * 100).round();

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: tokens.panelElevated,
        borderRadius: BorderRadius.circular(AppRadius.panel),
        border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: item.color,
                  shape: item.isMilestone
                      ? BoxShape.rectangle
                      : BoxShape.circle,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: UiTextField(
                  key: ValueKey('timeline-item-title-$index'),
                  controller: row.titleController,
                  hint: 'Item title',
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              UiIconButton(
                key: ValueKey('timeline-item-remove-$index'),
                icon: LucideIcons.delete,
                tooltip: 'Remove item',
                onPressed: () => _removeItem(index),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            item.isMilestone
                ? 'Milestone at $startPct%'
                : 'Span: $startPct% – $endPct%',
            style: Theme.of(
              context,
            ).textTheme.labelSmall?.copyWith(color: tokens.textMuted),
          ),
          const SizedBox(height: AppSpacing.xs),
          UiSwitch(
            key: ValueKey('timeline-item-milestone-$index'),
            value: item.isMilestone,
            label: const Text('Milestone'),
            onChange: (value) {
              setState(() {
                if (value) {
                  row.item = item.copyWith(
                    isMilestone: true,
                    endFraction: item.startFraction,
                  );
                } else {
                  final nextEnd = item.endFraction <= item.startFraction
                      ? (item.startFraction + 0.15).clamp(0.0, 1.0)
                      : item.endFraction;
                  row.item = item.copyWith(
                    isMilestone: false,
                    endFraction: nextEnd.toDouble(),
                  );
                }
              });
            },
          ),
          if (item.isMilestone)
            UiSlider(
              key: ValueKey('timeline-item-milestone-slider-$index'),
              value: item.startFraction,
              min: 0.0,
              max: 1.0,
              activeColor: item.color,
              onChanged: (value) {
                setState(() {
                  row.item = item.copyWith(
                    startFraction: value,
                    endFraction: value,
                  );
                });
              },
            )
          else
            RangeSlider(
              key: ValueKey('timeline-item-range-$index'),
              values: RangeValues(item.startFraction, item.endFraction),
              min: 0.0,
              max: 1.0,
              activeColor: item.color,
              onChanged: (values) {
                setState(() {
                  row.item = item.copyWith(
                    startFraction: values.start,
                    endFraction: values.end,
                  );
                });
              },
            ),
        ],
      ),
    );
  }
}
