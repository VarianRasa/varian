import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:flutter/material.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/features/canvas/domain/board_a11y_checker.dart';

/// Dialog presenting board accessibility audit results with summary counts
/// and clickable rows that focus the offending node on the canvas.
class BoardA11yDialog extends StatelessWidget {
  final List<BoardA11yIssue> issues;
  final int totalNodesAudited;
  final ValueChanged<String> onFocusNode;

  const BoardA11yDialog({
    super.key,
    required this.issues,
    required this.onFocusNode,
    this.totalNodesAudited = 0,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Fall back to the dark slate tokens when no AppTheme extension is
    // installed (bare MaterialApp in isolated tests / previews). Production
    // always installs AppTokens via AppThemeScope, so this only affects
    // standalone harnesses. Mirrors UiDialog's own tolerance for missing
    // extensions in docked/test contexts.
    final tokens = theme.extension<AppTokens>() ?? AppTokens.dark;
    final borderColor = tokens.panelBorder;
    final textColor = tokens.text;
    final mutedColor = tokens.textMuted;
    final accentColor = tokens.accent;

    final errorCount = issues
        .where((i) => i.severity == BoardA11ySeverity.error)
        .length;
    final warningCount = issues
        .where((i) => i.severity == BoardA11ySeverity.warning)
        .length;
    final affectedNodeIds = issues.map((i) => i.nodeId).toSet();
    final passedCount = totalNodesAudited > 0
        ? (totalNodesAudited - affectedNodeIds.length).clamp(
            0,
            totalNodesAudited,
          )
        : (issues.isEmpty ? 1 : 0);

    return UiDialog(
      constraints: const BoxConstraints(maxWidth: 556, maxHeight: 576),
      builder: (dialogContext, _) => Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  LucideIcons.circleUser,
                  color: accentColor,
                  size: AppIconSize.large,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    'Board Accessibility Checker',
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: textColor,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                UiIconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: LucideIcons.x,
                  color: mutedColor,
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                _SummaryChip(
                  label: '$errorCount Errors',
                  color: tokens.danger,
                  backgroundColor: tokens.danger.withValues(alpha: 0.12),
                ),
                _SummaryChip(
                  label: '$warningCount Warnings',
                  color: tokens.warning,
                  backgroundColor: tokens.warning.withValues(alpha: 0.12),
                ),
                _SummaryChip(
                  label: '$passedCount Passed',
                  color: tokens.success,
                  backgroundColor: tokens.success.withValues(alpha: 0.12),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),
            if (issues.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
                child: Column(
                  children: [
                    Icon(
                      LucideIcons.circleCheck,
                      size: 40,
                      color: tokens.success,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      'No accessibility issues found.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: textColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              )
            else
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: issues.length,
                  separatorBuilder: (_, _) =>
                      const SizedBox(height: AppSpacing.sm),
                  itemBuilder: (context, index) {
                    final issue = issues[index];
                    final (icon, badgeColor) = switch (issue.severity) {
                      BoardA11ySeverity.error => (
                        LucideIcons.circleAlert,
                        tokens.danger,
                      ),
                      BoardA11ySeverity.warning => (
                        LucideIcons.triangleAlert,
                        tokens.warning,
                      ),
                      BoardA11ySeverity.info => (LucideIcons.info, tokens.info),
                    };
                    return UiPressable(
                      key: ValueKey('a11y-issue-${issue.id}'),
                      borderRadius: BorderRadius.circular(AppRadius.panel),
                      onTap: () => onFocusNode(issue.nodeId),
                      child: Container(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(AppRadius.panel),
                          border: Border.all(color: borderColor),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(icon, color: badgeColor, size: 20),
                            const SizedBox(width: AppSpacing.md),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    issue.message,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: textColor,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: AppSpacing.xs),
                                  Text(
                                    issue.suggestion,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: mutedColor,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Icon(
                              LucideIcons.mousePointer2,
                              size: 18,
                              color: mutedColor,
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _SummaryChip extends StatelessWidget {
  final String label;
  final Color color;
  final Color backgroundColor;

  const _SummaryChip({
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
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
