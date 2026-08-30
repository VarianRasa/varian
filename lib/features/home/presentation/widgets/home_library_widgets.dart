import 'package:flutter/material.dart';
import 'package:forui/forui.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/forui_primitives.dart';
import '../../../../data/local/local_storage_service.dart';

class ProjectSummaryCard extends StatelessWidget {
  final String label;
  final int count;
  final IconData icon;

  const ProjectSummaryCard({
    required this.label,
    required this.count,
    required this.icon,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.theme.appTokens;
    return FCard(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: tokens.accentSoft,
                borderRadius: BorderRadius.circular(tokens.controlRadius),
              ),
              child: Padding(
                padding: const EdgeInsets.all(9),
                child: Icon(icon, size: 18, color: tokens.accent),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '$count',
                    style: context.theme.typography.display.lg.copyWith(
                      fontWeight: FontWeight.w700,
                      height: 1.1,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.theme.typography.body.xs.copyWith(
                      color: tokens.textMuted,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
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
    constraints: const BoxConstraints(minWidth: 280, maxWidth: 440),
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
