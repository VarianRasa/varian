import 'package:flutter/material.dart';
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
    final tokens = theme.extension<AppTokens>();
    final surfaceColor = tokens?.panelElevated ?? theme.colorScheme.surface;
    final borderColor = tokens?.panelBorder ?? theme.dividerColor;
    final textColor = tokens?.text ?? theme.colorScheme.onSurface;
    final mutedColor =
        tokens?.textMuted ?? theme.colorScheme.onSurface.withValues(alpha: 0.7);
    final accentColor = tokens?.accent ?? theme.colorScheme.primary;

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

    return Dialog(
      backgroundColor: surfaceColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.dialog),
        side: BorderSide(color: borderColor),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 540, maxHeight: 560),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.accessibility_new,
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
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(Icons.close, color: mutedColor),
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
                    color: const Color(0xFFDC2626),
                    backgroundColor: const Color(0xFFFEE2E2),
                  ),
                  _SummaryChip(
                    label: '$warningCount Warnings',
                    color: const Color(0xFFD97706),
                    backgroundColor: const Color(0xFFFEF3C7),
                  ),
                  _SummaryChip(
                    label: '$passedCount Passed',
                    color: const Color(0xFF059669),
                    backgroundColor: const Color(0xFFD1FAE5),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),
              if (issues.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
                  child: Column(
                    children: [
                      const Icon(
                        Icons.check_circle_outline,
                        size: 40,
                        color: Color(0xFF059669),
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
                          Icons.error_outline,
                          const Color(0xFFDC2626),
                        ),
                        BoardA11ySeverity.warning => (
                          Icons.warning_amber_rounded,
                          const Color(0xFFD97706),
                        ),
                        BoardA11ySeverity.info => (
                          Icons.info_outline,
                          const Color(0xFF2563EB),
                        ),
                      };
                      return Material(
                        color: Colors.transparent,
                        child: InkWell(
                          key: ValueKey('a11y-issue-${issue.id}'),
                          borderRadius: BorderRadius.circular(AppRadius.panel),
                          onTap: () => onFocusNode(issue.nodeId),
                          child: Container(
                            padding: const EdgeInsets.all(AppSpacing.md),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(
                                AppRadius.panel,
                              ),
                              border: Border.all(color: borderColor),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(icon, color: badgeColor, size: 20),
                                const SizedBox(width: AppSpacing.md),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        issue.message,
                                        style: theme.textTheme.bodyMedium
                                            ?.copyWith(
                                              color: textColor,
                                              fontWeight: FontWeight.w600,
                                            ),
                                      ),
                                      const SizedBox(height: AppSpacing.xs),
                                      Text(
                                        issue.suggestion,
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(color: mutedColor),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: AppSpacing.sm),
                                Icon(
                                  Icons.my_location,
                                  size: 18,
                                  color: mutedColor,
                                ),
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
