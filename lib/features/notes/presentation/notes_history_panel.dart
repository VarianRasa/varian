import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:flutter/material.dart';
import 'package:varian/app/responsive.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/features/notes/domain/workspace_note_version.dart';

class NotesHistoryPanel extends StatefulWidget {
  const NotesHistoryPanel({
    required this.versions,
    required this.loading,
    required this.onRestore,
    super.key,
  });

  final List<WorkspaceNoteVersion> versions;
  final bool loading;
  final Future<bool> Function(WorkspaceNoteVersion version) onRestore;

  @override
  State<NotesHistoryPanel> createState() => _NotesHistoryPanelState();
}

class _NotesHistoryPanelState extends State<NotesHistoryPanel> {
  String? _restoringVersionId;

  Future<void> _confirmRestore(WorkspaceNoteVersion version) async {
    final approved = await showUiDialog<bool>(
      context: context,
      builder: (context) => UiDialog(
        semanticsLabel: 'Restore this version?',
        constraints: AppResponsive.dialogConstraints(context, maxWidth: 440),
        builder: (context, _) => Padding(
          padding: AppResponsive.dialogPadding(context),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppDialogHeader(
                title: 'Restore this version?',
                subtitle:
                    'The current title and Markdown will be replaced. This creates a new history version; existing versions are not changed.',
                icon: shadcn.LucideIcons.clock,
                onClose: () => Navigator.pop(context, false),
              ),
              const SizedBox(height: AppSpacing.md),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: AppSpacing.sm,
                children: [
                  UiButton(
                    variant: UiButtonVariant.ghost,
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('Cancel'),
                  ),
                  UiButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('Restore version'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (approved != true || !mounted) return;
    setState(() => _restoringVersionId = version.id);
    await widget.onRestore(version);
    if (mounted) setState(() => _restoringVersionId = null);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Container(
      height: 224,
      decoration: BoxDecoration(
        color: tokens.canvas,
        border: Border(
          bottom: BorderSide(color: tokens.panelBorder, width: AppBorder.thin),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.xl,
              AppSpacing.md,
              AppSpacing.xl,
              AppSpacing.sm,
            ),
            child: Text(
              'History is retained indefinitely. Storage use can grow over time.',
              style: AppTypography.bodySmall(context, color: tokens.textMuted),
            ),
          ),
          const AppDivider(),
          Expanded(
            child: widget.loading
                ? const Center(child: UiLoadingState())
                : widget.versions.isEmpty
                ? const Center(child: Text('No history available.'))
                : ListView.separated(
                    itemCount: widget.versions.length,
                    separatorBuilder: (_, _) => const AppDivider(),
                    itemBuilder: (context, index) {
                      final version = widget.versions[index];
                      final restoring = _restoringVersionId == version.id;
                      final title =
                          'Revision ${version.revision}: ${version.title}';
                      return AppInteractiveRow(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.md,
                          vertical: AppSpacing.sm,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Tooltip(
                                    message: title,
                                    child: Text(
                                      title,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodyMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.w500,
                                          ),
                                    ),
                                  ),
                                  Text(
                                    version.createdAt.toLocal().toString(),
                                    style: AppTypography.bodySmall(
                                      context,
                                      color: tokens.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            UiButton(
                              variant: UiButtonVariant.ghost,
                              size: UiButtonSize.xs,
                              onPressed: _restoringVersionId != null
                                  ? null
                                  : () => _confirmRestore(version),
                              child: restoring
                                  ? const UiProgressIndicator(size: 14)
                                  : const Text('Restore'),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
