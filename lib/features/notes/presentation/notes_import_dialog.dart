import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:flutter/material.dart';
import 'package:varian/app/responsive.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/features/notes/data/notes_import_service.dart';
import 'package:varian/features/notes/domain/workspace_note.dart';

class NotesImportDialog extends StatefulWidget {
  const NotesImportDialog({
    required this.preview,
    required this.projectId,
    required this.onImport,
    required this.onImported,
    super.key,
  });

  final NotesImportPreview preview;
  final String? projectId;
  final Future<List<WorkspaceNote>?> Function(List<PreparedNoteImport>, String?)
  onImport;
  final Future<void> Function(List<WorkspaceNote>) onImported;

  @override
  State<NotesImportDialog> createState() => _NotesImportDialogState();
}

class _NotesImportDialogState extends State<NotesImportDialog> {
  final _titles = <String, TextEditingController>{};
  final _skipped = <String>{};
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    for (final controller in _titles.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _confirm() async {
    List<PreparedNoteImport> resolved;
    try {
      resolved = widget.preview.resolveDuplicateTitles(
        renamedTitles: {
          for (final entry in _titles.entries)
            if (entry.value.text.trim().isNotEmpty) entry.key: entry.value.text,
        },
        skippedNoteIds: _skipped,
      );
    } on NotesImportException catch (error) {
      setState(() => _error = error.message);
      return;
    }
    if (resolved.isEmpty) {
      setState(() => _error = 'Select at least one note to import.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final imported = await widget.onImport(resolved, widget.projectId);
      if (!mounted) return;
      if (imported == null) {
        setState(() {
          _saving = false;
          _error = 'Import failed. Review the workspace error and retry.';
        });
        return;
      }
      Navigator.of(context).pop();
      await widget.onImported(imported);
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Import failed. Review the workspace error and retry.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return UiDialog(
      semanticsLabel: 'Import notes',
      constraints: AppResponsive.dialogConstraints(
        context,
        maxWidth: 540,
        maxHeight: 620,
      ),
      builder: (context, _) => Padding(
        padding: AppResponsive.dialogPadding(context),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppDialogHeader(
              title: 'Import notes',
              subtitle:
                  'Destination: ${widget.projectId == null ? 'Private notes' : 'Selected project'}',
              icon: shadcn.LucideIcons.arrowUpToLine,
              onClose: _saving ? null : () => Navigator.of(context).pop(),
            ),
            const SizedBox(height: AppSpacing.md),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final note in widget.preview.notes)
                    Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                      child: UiSurface(
                        color: tokens.panel,
                        padding: const EdgeInsets.all(AppSpacing.md),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              note.sourcePath,
                              style: AppTypography.mono(
                                context,
                                color: tokens.textMuted,
                              ),
                            ),
                            if (note.folderPath != null) ...[
                              const SizedBox(height: AppSpacing.xxs),
                              Text(
                                'Folder: ${note.folderPath}',
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(color: tokens.textMuted),
                              ),
                            ],
                            const SizedBox(height: AppSpacing.xs),
                            if (note.duplicateTitle) ...[
                              Text(
                                'Title “${note.title}” already exists. Rename or skip.',
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(color: tokens.warning),
                              ),
                              const SizedBox(height: AppSpacing.xs),
                              if (_skipped.contains(note.newId))
                                Text(
                                  'Will skip this note.',
                                  style: AppTypography.bodySmall(
                                    context,
                                    color: tokens.textMuted,
                                  ),
                                )
                              else
                                UiTextField(
                                  key: ValueKey('import-rename-${note.newId}'),
                                  controller: _titles.putIfAbsent(
                                    note.newId,
                                    TextEditingController.new,
                                  ),
                                  label: 'New title',
                                ),
                              const SizedBox(height: AppSpacing.xs),
                              UiButton(
                                variant: UiButtonVariant.ghost,
                                size: UiButtonSize.xs,
                                onPressed: () => setState(() {
                                  if (!_skipped.add(note.newId)) {
                                    _skipped.remove(note.newId);
                                  }
                                }),
                                child: Text(
                                  _skipped.contains(note.newId)
                                      ? 'Choose rename instead'
                                      : 'Skip',
                                ),
                              ),
                            ] else
                              Text(
                                note.title,
                                style: Theme.of(context).textTheme.bodyMedium
                                    ?.copyWith(fontWeight: FontWeight.w500),
                              ),
                          ],
                        ),
                      ),
                    ),
                  if (_error != null)
                    UiAlert(
                      title: _error!,
                      icon: shadcn.LucideIcons.circleAlert,
                      variant: UiAlertVariant.destructive,
                      liveRegion: true,
                    ),
                ],
              ),
            ),
            const AppDivider(
              padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
            ),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: AppSpacing.sm,
              children: [
                UiButton(
                  variant: UiButtonVariant.ghost,
                  onPressed: _saving ? null : () => Navigator.of(context).pop(),
                  child: const Text('Cancel'),
                ),
                UiButton(
                  onPressed: _saving ? null : _confirm,
                  child: Text(_saving ? 'Importing…' : 'Import'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
