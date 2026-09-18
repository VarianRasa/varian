import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/forui_primitives.dart';
import '../../../../data/local/local_storage_service.dart';
import '../../../onboarding/presentation/onboarding_dialog.dart';
import '../../../onboarding/state/onboarding_provider.dart';

class ProjectSummaryMetric {
  final String label;
  final int count;
  final IconData icon;

  const ProjectSummaryMetric({
    required this.label,
    required this.count,
    required this.icon,
  });
}

class ProjectSummaryStrip extends StatelessWidget {
  final List<ProjectSummaryMetric> metrics;

  const ProjectSummaryStrip({required this.metrics, super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = context.theme.appTokens;
    return LayoutBuilder(
      builder: (context, constraints) {
        final content = constraints.maxWidth < 560
            ? Wrap(
                spacing: 20,
                runSpacing: 10,
                children: [
                  for (final metric in metrics) _SummaryMetric(metric: metric),
                ],
              )
            : Row(
                children: [
                  for (var index = 0; index < metrics.length; index++) ...[
                    if (index > 0)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: SizedBox(
                          height: 28,
                          child: VerticalDivider(
                            width: 1,
                            color: tokens.panelBorder,
                          ),
                        ),
                      ),
                    Expanded(child: _SummaryMetric(metric: metrics[index])),
                  ],
                ],
              );

        return UiSurface(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          child: content,
        );
      },
    );
  }
}

class _SummaryMetric extends StatelessWidget {
  final ProjectSummaryMetric metric;

  const _SummaryMetric({required this.metric});

  @override
  Widget build(BuildContext context) {
    final tokens = context.theme.appTokens;
    return Semantics(
      label: '${metric.label}: ${metric.count}',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(metric.icon, size: 16, color: tokens.textMuted),
          const SizedBox(width: 8),
          Text(
            '${metric.count}',
            style: context.theme.typography.body.sm.copyWith(
              color: tokens.text,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(width: 5),
          Text(
            metric.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.theme.typography.body.xs.copyWith(
              color: tokens.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}

class WorkspaceHelpButton extends ConsumerWidget {
  const WorkspaceHelpButton({super.key});

  Future<void> _resumeOnboarding(BuildContext context, WidgetRef ref) async {
    await ref.read(onboardingProvider.notifier).resume();
    if (context.mounted) await showOnboardingDialog(context);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => FPopover(
    key: const ValueKey('workspace-help-popover'),
    constraints: const FPortalConstraints(maxWidth: 320),
    popoverAnchor: Alignment.topRight,
    childAnchor: Alignment.bottomRight,
    semanticsLabel: 'Workspace quick help',
    barrierSemanticsLabel: 'Close workspace quick help',
    popoverBuilder: (context, controller) {
      final tokens = context.theme.appTokens;
      return UiSurface(
        color: tokens.panelElevated,
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.lightbulb_outline, size: 18, color: tokens.accent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Quick start',
                    style: context.theme.typography.body.sm.copyWith(
                      color: tokens.text,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                UiIconButton(
                  icon: Icons.close,
                  tooltip: 'Close quick help',
                  size: FButtonSizeVariant.sm,
                  onPressed: () => controller.hide(),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const _HelpStep(
              number: '1',
              text: 'Create a blank canvas or start from a template.',
            ),
            const SizedBox(height: 8),
            const _HelpStep(
              number: '2',
              text: 'Add nodes, media, and connections to shape your idea.',
            ),
            const SizedBox(height: 8),
            const _HelpStep(
              number: '3',
              text: 'Changes save automatically. Open a card to continue.',
            ),
            const SizedBox(height: 8),
            const _HelpStep(
              number: '4',
              text: 'Use Share or Publish when your canvas is ready.',
            ),
            const SizedBox(height: 14),
            UiButton(
              key: const ValueKey('resume-onboarding-button'),
              onPressed: () {
                controller.hide();
                unawaited(_resumeOnboarding(context, ref));
              },
              variant: FButtonVariant.outline,
              prefix: const Icon(Icons.school_outlined),
              child: const Text('RESUME GUIDE'),
            ),
          ],
        ),
      );
    },
    builder: (context, controller, _) => UiIconButton(
      key: const ValueKey('workspace-help-button'),
      icon: Icons.help_outline,
      tooltip: 'Workspace help',
      onPressed: () => controller.toggle(),
    ),
  );
}

class _HelpStep extends StatelessWidget {
  final String number;
  final String text;

  const _HelpStep({required this.number, required this.text});

  @override
  Widget build(BuildContext context) {
    final tokens = context.theme.appTokens;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: tokens.accentSoft,
            shape: BoxShape.circle,
          ),
          child: SizedBox(
            width: 20,
            height: 20,
            child: Center(
              child: Text(
                number,
                style: context.theme.typography.body.xs.copyWith(
                  color: tokens.text,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: context.theme.typography.body.xs.copyWith(
              color: tokens.textMuted,
              height: 1.35,
            ),
          ),
        ),
      ],
    );
  }
}

class BulkProjectActionDialog extends StatefulWidget {
  final ProjectStatus status;
  final int count;
  final bool permanent;
  final VoidCallback onCancel;
  final VoidCallback onConfirm;

  const BulkProjectActionDialog({
    required this.status,
    required this.count,
    required this.permanent,
    required this.onCancel,
    required this.onConfirm,
    super.key,
  });

  @override
  State<BulkProjectActionDialog> createState() =>
      _BulkProjectActionDialogState();
}

class _BulkProjectActionDialogState extends State<BulkProjectActionDialog> {
  late final TextEditingController _confirmationController;

  bool get _canConfirm =>
      !widget.permanent ||
      _confirmationController.text.trim().toUpperCase() == 'DELETE';

  @override
  void initState() {
    super.initState();
    _confirmationController = TextEditingController();
  }

  @override
  void dispose() {
    _confirmationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FDialog(
    constraints: const BoxConstraints(minWidth: 0, maxWidth: 460),
    semanticsLabel: widget.permanent
        ? 'Confirm empty trash'
        : 'Confirm moving all documents to trash',
    builder: (context, style) {
      final tokens = context.theme.appTokens;
      final title = widget.permanent
          ? 'Delete all permanently?'
          : 'Move all to Trash?';
      final description = widget.permanent
          ? 'This permanently removes ${widget.count} documents and their local history. This action cannot be undone.'
          : 'This moves ${widget.count} ${_statusLabel(widget.status).toLowerCase()} documents to Trash. You can restore them later.';

      return Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: tokens.accentSoft,
                    borderRadius: BorderRadius.circular(tokens.controlRadius),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(9),
                    child: Icon(
                      widget.permanent
                          ? Icons.delete_forever_outlined
                          : Icons.delete_outline,
                      color: tokens.danger,
                      size: 20,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(child: Text(title, style: style.titleTextStyle)),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              description,
              style: context.theme.typography.body.sm.copyWith(
                color: tokens.textMuted,
                height: 1.4,
              ),
            ),
            if (widget.permanent) ...[
              const SizedBox(height: 16),
              UiTextField(
                key: const ValueKey('bulk-delete-confirmation'),
                controller: _confirmationController,
                label: 'Type DELETE to confirm',
                hint: 'DELETE',
                autofocus: true,
                onChanged: (_) => setState(() {}),
              ),
            ],
            const SizedBox(height: 20),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              runSpacing: 8,
              children: [
                UiButton(
                  onPressed: widget.onCancel,
                  variant: FButtonVariant.ghost,
                  child: const Text('CANCEL'),
                ),
                UiButton(
                  onPressed: _canConfirm ? widget.onConfirm : null,
                  variant: FButtonVariant.destructive,
                  prefix: Icon(
                    widget.permanent
                        ? Icons.delete_forever_outlined
                        : Icons.delete_outline,
                  ),
                  child: Text(
                    widget.permanent
                        ? 'DELETE ALL PERMANENTLY'
                        : 'MOVE ALL TO TRASH',
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    },
  );

  String _statusLabel(ProjectStatus status) => switch (status) {
    ProjectStatus.active => 'active',
    ProjectStatus.archived => 'archived',
    ProjectStatus.trashed => 'trashed',
  };
}

class ProjectStatusTabLabel extends StatelessWidget {
  final String label;
  final int count;
  final bool compact;

  const ProjectStatusTabLabel({
    required this.label,
    required this.count,
    required this.compact,
    super.key,
  });

  @override
  Widget build(BuildContext context) => Semantics(
    label: '$label, $count documents',
    child: compact
        ? Text(label)
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(label),
              const SizedBox(width: 8),
              UiBadge('$count', variant: FBadgeVariant.secondary),
            ],
          ),
  );
}

class DeleteProjectDialog extends StatelessWidget {
  final LocalProjectMetadata project;
  final bool permanent;
  final VoidCallback onCancel;
  final VoidCallback onConfirm;

  const DeleteProjectDialog({
    required this.project,
    required this.permanent,
    required this.onCancel,
    required this.onConfirm,
    super.key,
  });

  @override
  Widget build(BuildContext context) => FDialog(
    constraints: const BoxConstraints(minWidth: 0, maxWidth: 440),
    semanticsLabel: permanent
        ? 'Confirm permanent document deletion'
        : 'Confirm moving document to trash',
    builder: (context, style) {
      final tokens = context.theme.appTokens;
      return Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: tokens.accentSoft,
                    borderRadius: BorderRadius.circular(tokens.controlRadius),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(9),
                    child: Icon(
                      permanent
                          ? Icons.delete_forever_outlined
                          : Icons.delete_outline,
                      color: tokens.danger,
                      size: 20,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    permanent ? 'Delete permanently?' : 'Move to Trash?',
                    style: style.titleTextStyle,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              '“${project.name}”',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: context.theme.typography.body.md.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              permanent
                  ? 'This removes the document and its local history. This action cannot be undone.'
                  : 'The document will move to Trash. You can restore it later from the Trash tab.',
              style: context.theme.typography.body.sm.copyWith(
                color: tokens.textMuted,
              ),
            ),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                UiButton(
                  onPressed: onCancel,
                  variant: FButtonVariant.ghost,
                  child: const Text('CANCEL'),
                ),
                const SizedBox(width: 8),
                UiButton(
                  onPressed: onConfirm,
                  variant: FButtonVariant.destructive,
                  prefix: Icon(
                    permanent
                        ? Icons.delete_forever_outlined
                        : Icons.delete_outline,
                  ),
                  child: Text(
                    permanent ? 'DELETE PERMANENTLY' : 'MOVE TO TRASH',
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    },
  );
}
