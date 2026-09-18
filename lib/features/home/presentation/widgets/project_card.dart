import 'package:flutter/material.dart';
import 'package:forui/forui.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/forui_primitives.dart';
import '../../../../data/local/local_storage_service.dart';
import 'project_preview_gate.dart';

class ProjectCard extends StatelessWidget {
  final LocalProjectMetadata project;
  final VoidCallback onTap;
  final VoidCallback onDelete;
  final ValueChanged<String> onRename;
  final VoidCallback? onTogglePinned;
  final VoidCallback? onArchive;
  final VoidCallback? onRestore;
  final VoidCallback? onDuplicate;
  final VoidCallback? onPurge;

  const ProjectCard({
    super.key,
    required this.project,
    required this.onTap,
    required this.onDelete,
    required this.onRename,
    this.onTogglePinned,
    this.onArchive,
    this.onRestore,
    this.onDuplicate,
    this.onPurge,
  });

  @override
  Widget build(BuildContext context) {
    return FCard(
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: FButton.raw(
              onPress: onTap,
              variant: FButtonVariant.ghost,
              semanticsLabel: 'Open document ${project.name}',
              semanticsTooltip: 'Open document',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: DeferredProjectPreview(project: project)),
                  _buildFooter(context),
                ],
              ),
            ),
          ),
          Positioned(
            right: 8,
            bottom: 8,
            child: FPopoverMenu(
              semanticsLabel: 'Project actions menu',
              menu: [
                .group(
                  children: [
                    .item(
                      title: Text(project.isPinned ? 'Unpin' : 'Pin'),
                      prefix: Icon(
                        project.isPinned
                            ? Icons.push_pin
                            : Icons.push_pin_outlined,
                      ),
                      semanticsLabel: project.isPinned
                          ? 'Unpin document'
                          : 'Pin document',
                      onPress: onTogglePinned,
                    ),
                    .item(
                      title: const Text('Rename'),
                      prefix: const Icon(Icons.drive_file_rename_outline),
                      semanticsLabel: 'Rename document',
                      onPress: () => _showRenameDialog(context),
                    ),
                    .item(
                      title: const Text('Duplicate'),
                      prefix: const Icon(Icons.copy_outlined),
                      semanticsLabel: 'Duplicate document',
                      onPress: onDuplicate,
                    ),
                    if (project.status == ProjectStatus.trashed) ...[
                      .item(
                        title: const Text('Restore'),
                        prefix: const Icon(Icons.restore),
                        semanticsLabel: 'Restore document',
                        onPress: onRestore,
                      ),
                      .item(
                        variant: FItemVariant.destructive,
                        title: const Text('Delete permanently'),
                        prefix: const Icon(Icons.delete_forever),
                        semanticsLabel: 'Delete document permanently',
                        onPress: onPurge,
                      ),
                    ] else if (project.status == ProjectStatus.archived) ...[
                      .item(
                        title: const Text('Restore'),
                        prefix: const Icon(Icons.unarchive_outlined),
                        semanticsLabel: 'Restore archived document',
                        onPress: onRestore,
                      ),
                      .item(
                        variant: FItemVariant.destructive,
                        title: const Text('Delete'),
                        prefix: const Icon(Icons.delete_outline),
                        semanticsLabel: 'Move document to trash',
                        onPress: onDelete,
                      ),
                    ] else ...[
                      .item(
                        title: const Text('Archive'),
                        prefix: const Icon(Icons.archive_outlined),
                        semanticsLabel: 'Archive document',
                        onPress: onArchive,
                      ),
                      .item(
                        variant: FItemVariant.destructive,
                        title: const Text('Delete'),
                        prefix: const Icon(Icons.delete_outline),
                        semanticsLabel: 'Move document to trash',
                        onPress: onDelete,
                      ),
                    ],
                  ],
                ),
              ],
              builder: (_, controller, _) => UiIconButton(
                tooltip: 'Project actions',
                icon: Icons.more_horiz,
                onPressed: controller.toggle,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFooter(BuildContext context) {
    final tokens = context.theme.appTokens;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 52, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            project.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.theme.typography.body.sm.copyWith(
              color: tokens.text,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            'MODIFIED ${_formatDate(project.updatedAt)}',
            style: context.theme.typography.body.xs.copyWith(
              color: tokens.textMuted,
              fontFamily: 'monospace',
              letterSpacing: .2,
            ),
          ),
        ],
      ),
    );
  }

  void _showRenameDialog(BuildContext context) {
    final controller = TextEditingController(text: project.name);
    showUiDialog(
      context: context,
      builder: (dialogContext) => FDialog(
        constraints: const BoxConstraints(minWidth: 280, maxWidth: 420),
        semanticsLabel: 'Rename document',
        builder: (context, style) => Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.drive_file_rename_outline,
                    color: context.theme.appTokens.accent,
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Text('Rename document', style: style.titleTextStyle),
                ],
              ),
              const SizedBox(height: 16),
              UiTextField(
                controller: controller,
                label: 'Document name',
                hint: 'Enter document name',
                autofocus: true,
                onSubmitted: (_) {
                  if (controller.text.trim().isNotEmpty) {
                    onRename(controller.text.trim());
                    Navigator.pop(dialogContext);
                  }
                },
              ),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  UiButton(
                    onPressed: () => Navigator.pop(dialogContext),
                    variant: FButtonVariant.ghost,
                    child: const Text('CANCEL'),
                  ),
                  const SizedBox(width: 8),
                  UiButton(
                    onPressed: () {
                      final name = controller.text.trim();
                      if (name.isEmpty) return;
                      onRename(name);
                      Navigator.pop(dialogContext);
                    },
                    child: const Text('SAVE'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ).whenComplete(controller.dispose);
  }

  String _formatDate(DateTime dt) =>
      '${dt.day.toString().padLeft(2, '0')}.${dt.month.toString().padLeft(2, '0')}.${dt.year} ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
}
