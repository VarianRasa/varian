import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:flutter/material.dart';
import 'package:varian/app/responsive.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/node_payload.dart';

/// Result returned when the user saves or runs an [AiFlowNodeDialog].
class AiFlowDialogResult {
  final AiFlowNodePayload payload;
  final bool shouldRunNow;

  const AiFlowDialogResult({required this.payload, required this.shouldRunNow});
}

/// Interactive editor and runner dialog for a visual AI Flow canvas node.
class AiFlowNodeDialog extends StatefulWidget {
  final AiFlowNodePayload initialPayload;
  final int upstreamInputCount;
  final bool canRun;

  const AiFlowNodeDialog({
    super.key,
    required this.initialPayload,
    required this.upstreamInputCount,
    this.canRun = true,
  });

  static const Map<String, String> outputFormatItems = <String, String>{
    'Sticky Notes': 'stickyNotes',
    'Document': 'document',
    'Summary Card': 'summary',
  };

  @override
  State<AiFlowNodeDialog> createState() => _AiFlowNodeDialogState();
}

class _AiFlowNodeDialogState extends State<AiFlowNodeDialog> {
  late final TextEditingController _titleController;
  late final TextEditingController _promptController;
  late String _outputFormat;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.initialPayload.title);
    _promptController = TextEditingController(
      text: widget.initialPayload.prompt,
    );
    _outputFormat = widget.initialPayload.outputFormat;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _promptController.dispose();
    super.dispose();
  }

  void _submit({required bool shouldRunNow}) {
    final trimmedTitle = _titleController.text.trim();
    final updatedPayload = widget.initialPayload.copyWith(
      title: trimmedTitle.isEmpty ? 'AI Flow' : trimmedTitle,
      prompt: _promptController.text.trim(),
      outputFormat: _outputFormat,
    );
    Navigator.of(context).pop(
      AiFlowDialogResult(payload: updatedPayload, shouldRunNow: shouldRunNow),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final compact = AppResponsive.isNarrow(context);
    final width = AppResponsive.dialogWidth(context, preferred: 520);
    final lastSummary = widget.initialPayload.lastRunSummary?.trim();
    final hasLastRun =
        (lastSummary != null && lastSummary.isNotEmpty) ||
        widget.initialPayload.status != 'idle';
    final isDocked = UiDockedPanelScope.isDockedOf(context);

    return UiDialog(
      semanticsLabel: 'Edit AI Flow Node',
      constraints: AppResponsive.dialogConstraints(
        context,
        maxWidth: 520,
        maxHeight: 640,
      ),
      builder: (context, style) => SizedBox(
        width: width,
        child: Container(
          decoration: isDocked
              ? const BoxDecoration(color: Colors.transparent)
              : BoxDecoration(
                  color: tokens.panel,
                  borderRadius: BorderRadius.circular(AppRadius.dialog),
                  border: Border.all(
                    color: tokens.panelBorder,
                    width: AppBorder.thin,
                  ),
                ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.lg,
                  AppSpacing.lg,
                  AppSpacing.md,
                ),
                child: AppDialogHeader(
                  title: 'AI Flow Node',
                  subtitle:
                      'Configure prompt instructions and synthesize connected canvas inputs.',
                  icon: LucideIcons.sparkles,
                  onClose: () => Navigator.of(context).pop(),
                  showRule: true,
                ),
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg,
                    AppSpacing.xs,
                    AppSpacing.lg,
                    AppSpacing.lg,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: AppSpacing.sm,
                        runSpacing: AppSpacing.xs,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          _InfoBadge(
                            key: const ValueKey('ai-flow-upstream-badge'),
                            icon: LucideIcons.hexagon,
                            label:
                                '${widget.upstreamInputCount} connected input(s)',
                            color: tokens.accent,
                            backgroundColor: tokens.accent.withValues(
                              alpha: 0.12,
                            ),
                          ),
                          if (hasLastRun)
                            _StatusBadge(status: widget.initialPayload.status),
                        ],
                      ),
                      if (lastSummary != null && lastSummary.isNotEmpty) ...[
                        const SizedBox(height: AppSpacing.md),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(AppSpacing.md),
                          decoration: BoxDecoration(
                            color: tokens.panelElevated,
                            borderRadius: BorderRadius.circular(
                              AppRadius.panel,
                            ),
                            border: Border.all(
                              color: tokens.panelBorder,
                              width: AppBorder.thin,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Last Run Summary',
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(
                                      color: tokens.textMuted,
                                      fontWeight: FontWeight.w600,
                                    ),
                              ),
                              const SizedBox(height: AppSpacing.xs),
                              Text(
                                lastSummary,
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(color: tokens.text),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: AppSpacing.lg),
                      _FieldLabel(text: 'Title', tokens: tokens),
                      const SizedBox(height: AppSpacing.xs),
                      UiTextField(
                        key: const ValueKey('ai-flow-title-field'),
                        controller: _titleController,
                        hint: 'e.g. Research Synthesizer',
                      ),
                      const SizedBox(height: AppSpacing.md),
                      _FieldLabel(
                        text: 'AI Prompt / Instruction',
                        tokens: tokens,
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      UiTextField(
                        key: const ValueKey('ai-flow-prompt-field'),
                        controller: _promptController,
                        hint:
                            'Describe how to transform or summarize connected inputs...',
                        minLines: 4,
                        maxLines: 6,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      _FieldLabel(text: 'Output Format', tokens: tokens),
                      const SizedBox(height: AppSpacing.xs),
                      UiSelect<String>(
                        key: const ValueKey('ai-flow-output-format'),
                        items: AiFlowNodeDialog.outputFormatItems,
                        value: _outputFormat,
                        label: 'OUTPUT FORMAT',
                        onChanged: (value) {
                          if (value != null) {
                            setState(() => _outputFormat = value);
                          }
                        },
                      ),
                    ],
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.lg,
                  vertical: AppSpacing.md,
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
                          UiButton(
                            key: const ValueKey('ai-flow-run'),
                            variant: UiButtonVariant.primary,
                            prefix: const Icon(LucideIcons.play, size: 16),
                            onPressed: widget.canRun
                                ? () => _submit(shouldRunNow: true)
                                : null,
                            child: const Text('Save & Run Flow'),
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              UiButton(
                                variant: UiButtonVariant.ghost,
                                onPressed: () => Navigator.of(context).pop(),
                                child: const Text('Cancel'),
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              UiButton(
                                key: const ValueKey('ai-flow-save'),
                                variant: UiButtonVariant.outline,
                                onPressed: () => _submit(shouldRunNow: false),
                                child: const Text('Save'),
                              ),
                            ],
                          ),
                        ],
                      )
                    : Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          UiButton(
                            variant: UiButtonVariant.ghost,
                            onPressed: () => Navigator.of(context).pop(),
                            child: const Text('Cancel'),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          UiButton(
                            key: const ValueKey('ai-flow-save'),
                            variant: UiButtonVariant.outline,
                            onPressed: () => _submit(shouldRunNow: false),
                            child: const Text('Save'),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          UiButton(
                            key: const ValueKey('ai-flow-run'),
                            variant: UiButtonVariant.primary,
                            prefix: const Icon(LucideIcons.play, size: 16),
                            onPressed: widget.canRun
                                ? () => _submit(shouldRunNow: true)
                                : null,
                            child: const Text('Save & Run Flow'),
                          ),
                        ],
                      ),
              ),
            ],
          ),
        ),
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

class _InfoBadge extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final Color backgroundColor;

  const _InfoBadge({
    super.key,
    required this.icon,
    required this.label,
    required this.color,
    required this.backgroundColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: AppSpacing.xs),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: AppTypography.labelSize,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  final String status;

  const _StatusBadge({required this.status});

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final (label, color) = switch (status) {
      'completed' => ('Completed', tokens.success),
      'running' => ('Running', tokens.accent),
      'error' => ('Error', tokens.danger),
      _ => ('Idle', tokens.textMuted),
    };
    return _InfoBadge(
      icon: status == 'completed'
          ? LucideIcons.circleCheck
          : status == 'error'
          ? LucideIcons.circleAlert
          : LucideIcons.clock,
      label: label,
      color: color,
      backgroundColor: color.withValues(alpha: 0.12),
    );
  }
}
