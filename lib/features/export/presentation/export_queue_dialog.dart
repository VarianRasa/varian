import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:flutter/material.dart';

import '../../../app/responsive.dart';
import '../../../app/theme.dart';
import '../../../app/widgets/ui_primitives.dart';
import '../export_queue.dart';

class ExportQueueDialog extends StatelessWidget {
  final ExportQueue queue;

  const ExportQueueDialog({required this.queue, super.key});

  @override
  Widget build(BuildContext context) {
    final width = AppResponsive.dialogWidth(context, preferred: 620);
    final height = AppResponsive.dialogHeight(context, preferred: 520);
    return UiDialog(
      semanticsLabel: 'Export queue',
      constraints: AppResponsive.dialogConstraints(
        context,
        maxWidth: 620,
        maxHeight: 520,
      ),
      builder: (context, style) => SizedBox(
        width: width,
        height: height,
        child: AnimatedBuilder(
          animation: queue,
          builder: (context, _) => Padding(
            padding: AppResponsive.dialogPadding(context),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppDialogHeader(
                  title: 'EXPORT QUEUE',
                  subtitle: '${queue.jobs.length} job(s) tracked',
                  icon: LucideIcons.list,
                  closeTooltip: 'Close export queue',
                  onClose: () => Navigator.pop(context),
                ),
                const SizedBox(height: AppSpacing.md),
                Expanded(
                  child: queue.jobs.isEmpty
                      ? const UiEmptyState(
                          icon: LucideIcons.inbox,
                          title: 'No export jobs yet.',
                          message:
                              'Queued PNG, SVG, PDF, and archive exports appear here.',
                        )
                      : ListView.separated(
                          itemCount: queue.jobs.length,
                          separatorBuilder: (_, _) => const AppDivider(),
                          itemBuilder: (context, index) => _ExportQueueJobTile(
                            queue: queue,
                            job: queue.jobs[index],
                          ),
                        ),
                ),
                const AppDivider(
                  padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
                ),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  children: [
                    UiButton(
                      onPressed: queue.jobs.any((job) => job.isTerminal)
                          ? queue.clearTerminal
                          : null,
                      variant: UiButtonVariant.ghost,
                      child: const Text('Clear finished'),
                    ),
                    UiButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Close'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ExportQueueJobTile extends StatelessWidget {
  final ExportQueue queue;
  final ExportQueueJob job;

  const _ExportQueueJobTile({required this.queue, required this.job});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Tooltip(
                message: job.preset.label,
                child: Text(
                  job.preset.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Semantics(
                liveRegion: true,
                child: Text(
                  '${job.id} • ${_statusLabel(job.status)}${job.error == null ? '' : ' • ${job.error}'}',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: context.appTokens.textMuted,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (job.status == ExportQueueJobStatus.queued ||
            job.status == ExportQueueJobStatus.running)
          UiIconButton(
            icon: LucideIcons.x,
            tooltip: 'Cancel ${job.preset.label}',
            onPressed: () => queue.cancel(job.id),
          ),
        if (job.status == ExportQueueJobStatus.failed ||
            job.status == ExportQueueJobStatus.canceled)
          UiButton(
            onPressed: () => queue.retry(job.id),
            variant: UiButtonVariant.ghost,
            size: UiButtonSize.sm,
            prefix: const Icon(LucideIcons.refreshCw, size: 15),
            child: const Text('Retry'),
          ),
      ],
    ),
  );
}

String _statusLabel(ExportQueueJobStatus status) => switch (status) {
  ExportQueueJobStatus.queued => 'queued',
  ExportQueueJobStatus.running => 'running',
  ExportQueueJobStatus.completed => 'completed',
  ExportQueueJobStatus.failed => 'failed',
  ExportQueueJobStatus.canceled => 'canceled',
};
