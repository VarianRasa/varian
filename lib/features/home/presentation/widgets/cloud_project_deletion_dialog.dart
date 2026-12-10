import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:flutter/material.dart';
import 'package:varian/app/localization/app_localizations.dart';
import 'package:varian/app/responsive.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/cloud_project_deletion.dart';

class CloudProjectDeletionConfirmationDialog extends StatelessWidget {
  const CloudProjectDeletionConfirmationDialog({
    required this.projectName,
    required this.onCancel,
    required this.onConfirm,
    super.key,
  });

  final String projectName;
  final VoidCallback onCancel;
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) {
    final copy = CreativeStudioLocalizations.of(context);
    return UiDialog(
      semanticsLabel: copy.homeProjectDeleteFromCloudTitle,
      builder: (context, style) => Padding(
        padding: AppResponsive.dialogPadding(context),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppDialogHeader(
              title: copy.homeProjectDeleteFromCloudTitle,
              subtitle: '“$projectName”',
              icon: LucideIcons.cloud,
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              copy.homeProjectDeleteFromCloudDescription(projectName),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: context.appTokens.textMuted,
                height: 1.45,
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
                  onPressed: onCancel,
                  variant: UiButtonVariant.ghost,
                  child: Text(copy.cancel.toUpperCase()),
                ),
                UiButton(
                  onPressed: onConfirm,
                  variant: UiButtonVariant.destructive,
                  prefix: const Icon(LucideIcons.cloud),
                  child: Text(copy.homeProjectDeleteFromCloudConfirm),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class CloudProjectDeletionStatusDialog extends StatefulWidget {
  const CloudProjectDeletionStatusDialog({
    required this.initialResult,
    required this.loadStatus,
    required this.retry,
    required this.onStatusChanged,
    required this.onCompleted,
    super.key,
  });

  final CloudProjectDeletionResult initialResult;
  final Future<CloudProjectDeletionResult?> Function() loadStatus;
  final Future<void> Function(String jobId) retry;
  final ValueChanged<CloudProjectDeletionResult> onStatusChanged;
  final Future<void> Function() onCompleted;

  @override
  State<CloudProjectDeletionStatusDialog> createState() =>
      _CloudProjectDeletionStatusDialogState();
}

class _CloudProjectDeletionStatusDialogState
    extends State<CloudProjectDeletionStatusDialog> {
  late CloudProjectDeletionResult _result = widget.initialResult;
  bool _working = false;
  String? _error;

  Future<void> _refresh({bool showBusy = true}) async {
    if (_working && showBusy) return;
    if (showBusy) setState(() => _working = true);
    setState(() => _error = null);
    try {
      final result = await widget.loadStatus();
      if (!mounted) return;
      if (result == null) {
        setState(() {
          _error = CreativeStudioLocalizations.of(
            context,
          ).homeProjectCloudDeletionError;
        });
      } else {
        setState(() => _result = result);
        widget.onStatusChanged(result);
        if (result.status == CloudProjectDeletionStatus.complete) {
          await widget.onCompleted();
        }
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = CreativeStudioLocalizations.of(
            context,
          ).homeProjectCloudDeletionError;
        });
      }
    } finally {
      if (mounted && showBusy) setState(() => _working = false);
    }
  }

  Future<void> _retry() async {
    final jobId = _result.jobId;
    if (_working ||
        jobId == null ||
        _result.status != CloudProjectDeletionStatus.failed) {
      return;
    }
    setState(() {
      _working = true;
      _error = null;
    });
    try {
      await widget.retry(jobId);
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = CreativeStudioLocalizations.of(
            context,
          ).homeProjectCloudDeletionError;
        });
      }
    }
    if (mounted) await _refresh(showBusy: false);
    if (mounted) setState(() => _working = false);
  }

  @override
  Widget build(BuildContext context) {
    final copy = CreativeStudioLocalizations.of(context);
    final statusColor = switch (_result.status) {
      CloudProjectDeletionStatus.failed => Theme.of(context).colorScheme.error,
      CloudProjectDeletionStatus.complete => context.appTokens.accent,
      _ => Theme.of(context).colorScheme.primary,
    };
    return UiDialog(
      semanticsLabel: copy.homeProjectCloudDeletionTitle,
      constraints: AppResponsive.dialogConstraints(context, maxWidth: 460),
      builder: (context, _) => Padding(
        padding: AppResponsive.dialogPadding(context),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppDialogHeader(
              title: copy.homeProjectCloudDeletionTitle,
              icon: _result.status == CloudProjectDeletionStatus.failed
                  ? LucideIcons.circleAlert
                  : _result.status == CloudProjectDeletionStatus.complete
                  ? LucideIcons.cloud
                  : LucideIcons.cloud,
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              copy.homeProjectCloudDeletionLabel(_result.status.name),
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                color: statusColor,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              copy.homeProjectCloudDeletionMessage(_result.status.name),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: context.appTokens.textMuted,
              ),
            ),
            if (_result.attemptCount > 0) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(
                copy.homeProjectCloudDeletionAttempts(_result.attemptCount),
                style: AppTypography.bodySmall(
                  context,
                  color: context.appTokens.textMuted,
                ),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: AppSpacing.sm),
              UiAlert(
                title: _error!,
                icon: LucideIcons.circleAlert,
                variant: UiAlertVariant.destructive,
                liveRegion: true,
              ),
            ],
            if (_working) ...[
              const SizedBox(height: AppSpacing.md),
              const UiLinearProgressIndicator(),
            ],
            const AppDivider(
              padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
            ),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                UiButton(
                  onPressed: _working ? null : () => _refresh(),
                  variant: UiButtonVariant.ghost,
                  child: Text(copy.homeProjectCloudDeletionRefresh),
                ),
                if (_result.status == CloudProjectDeletionStatus.failed &&
                    _result.jobId != null)
                  UiButton(
                    onPressed: _working ? null : _retry,
                    child: Text(copy.homeProjectCloudDeletionRetry),
                  ),
                UiButton(
                  onPressed: _working
                      ? null
                      : () => Navigator.of(context).pop(),
                  variant: UiButtonVariant.outline,
                  child: Text(copy.close),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
