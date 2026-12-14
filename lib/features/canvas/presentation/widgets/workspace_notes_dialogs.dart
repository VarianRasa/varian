import 'package:flutter/material.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:varian/app/responsive.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/features/notes/domain/workspace_note.dart';

enum SendSelectionToNoteMode { createNew, appendExisting }

@immutable
class SendSelectionToNoteResult {
  const SendSelectionToNoteResult({
    required this.mode,
    required this.title,
    this.targetNote,
  });

  final SendSelectionToNoteMode mode;
  final String title;
  final WorkspaceNote? targetNote;
}

Future<String?> showWorkspaceNoteRenameDialog(
  BuildContext context, {
  required String initialTitle,
}) => showUiDialog<String>(
  context: context,
  builder: (_) => _WorkspaceNoteRenameDialog(initialTitle: initialTitle),
);

Future<SendSelectionToNoteResult?> showSendSelectionToNoteDialog(
  BuildContext context, {
  required String defaultTitle,
  required String markdownPreview,
  required List<WorkspaceNote> existingNotes,
}) => showUiDialog<SendSelectionToNoteResult>(
  context: context,
  builder: (_) => _SendSelectionToNoteDialog(
    defaultTitle: defaultTitle,
    markdownPreview: markdownPreview,
    existingNotes: existingNotes,
  ),
);

class _WorkspaceNoteRenameDialog extends StatefulWidget {
  const _WorkspaceNoteRenameDialog({required this.initialTitle});

  final String initialTitle;

  @override
  State<_WorkspaceNoteRenameDialog> createState() =>
      _WorkspaceNoteRenameDialogState();
}

class _WorkspaceNoteRenameDialogState
    extends State<_WorkspaceNoteRenameDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialTitle);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final trimmed = _controller.text.trim();
    if (trimmed.isEmpty) return;
    Navigator.of(context).pop(trimmed);
  }

  @override
  Widget build(BuildContext context) => UiDialog(
    key: const ValueKey('workspace-note-rename-dialog'),
    semanticsLabel: 'Rename Note',
    constraints: AppResponsive.dialogConstraints(context, maxWidth: 400),
    builder: (dialogContext, _) => Padding(
      padding: AppResponsive.dialogPadding(dialogContext),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppDialogHeader(
            title: 'Rename Note',
            icon: LucideIcons.pencil,
            onClose: () => Navigator.of(context).pop(),
          ),
          const SizedBox(height: AppSpacing.md),
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: _controller,
            builder: (context, value, _) {
              final canSave = value.text.trim().isNotEmpty;
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  UiTextField(
                    key: const ValueKey('workspace-note-rename-input'),
                    controller: _controller,
                    autofocus: true,
                    hint: 'Note title',
                    maxLength: 160,
                    onSubmitted: (_) => _submit(),
                  ),
                  const AppDivider(
                    padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
                  ),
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
                        key: const ValueKey('workspace-note-rename-save'),
                        onPressed: canSave ? _submit : null,
                        child: const Text('Save'),
                      ),
                    ],
                  ),
                ],
              );
            },
          ),
        ],
      ),
    ),
  );
}

class _SendSelectionToNoteDialog extends StatefulWidget {
  const _SendSelectionToNoteDialog({
    required this.defaultTitle,
    required this.markdownPreview,
    required this.existingNotes,
  });

  final String defaultTitle;
  final String markdownPreview;
  final List<WorkspaceNote> existingNotes;

  @override
  State<_SendSelectionToNoteDialog> createState() =>
      _SendSelectionToNoteDialogState();
}

class _SendSelectionToNoteDialogState
    extends State<_SendSelectionToNoteDialog> {
  late final TextEditingController _titleController;
  SendSelectionToNoteMode _mode = SendSelectionToNoteMode.createNew;
  String? _selectedNoteId;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.defaultTitle);
    if (widget.existingNotes.isNotEmpty) {
      _selectedNoteId = widget.existingNotes.first.id;
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  WorkspaceNote? get _selectedTargetNote {
    final targetId = _selectedNoteId;
    if (targetId == null) return null;
    for (final note in widget.existingNotes) {
      if (note.id == targetId) return note;
    }
    return null;
  }

  void _submit() {
    if (_mode == SendSelectionToNoteMode.createNew) {
      final title = _titleController.text.trim();
      if (title.isEmpty) return;
      Navigator.of(context).pop(
        SendSelectionToNoteResult(
          mode: SendSelectionToNoteMode.createNew,
          title: title,
        ),
      );
      return;
    }
    final target = _selectedTargetNote;
    if (target == null) return;
    Navigator.of(context).pop(
      SendSelectionToNoteResult(
        mode: SendSelectionToNoteMode.appendExisting,
        title: target.title,
        targetNote: target,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return UiDialog(
      key: const ValueKey('send-selection-to-note-dialog'),
      semanticsLabel: 'Send Selection to Note',
      constraints: AppResponsive.dialogConstraints(
        context,
        maxWidth: 460,
        maxHeight: 560,
      ),
      builder: (dialogContext, style) => Padding(
        padding: AppResponsive.dialogPadding(dialogContext),
        child: ValueListenableBuilder<TextEditingValue>(
          valueListenable: _titleController,
          builder: (context, titleValue, _) {
            final canConfirm = _mode == SendSelectionToNoteMode.createNew
                ? titleValue.text.trim().isNotEmpty
                : _selectedTargetNote != null;
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppDialogHeader(
                  title: 'Send Selection to Note',
                  icon: LucideIcons.squarePen,
                  onClose: () => Navigator.of(context).pop(),
                ),
                const SizedBox(height: AppSpacing.md),
                Row(
                  children: [
                    Expanded(
                      child: UiButton(
                        key: const ValueKey('send-selection-mode-new'),
                        variant: _mode == SendSelectionToNoteMode.createNew
                            ? UiButtonVariant.secondary
                            : UiButtonVariant.ghost,
                        selected: _mode == SendSelectionToNoteMode.createNew,
                        prefix: const Icon(LucideIcons.plus, size: 14),
                        onPressed: () => setState(
                          () => _mode = SendSelectionToNoteMode.createNew,
                        ),
                        child: const Text('New Note'),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: UiButton(
                        key: const ValueKey('send-selection-mode-append'),
                        variant: _mode == SendSelectionToNoteMode.appendExisting
                            ? UiButtonVariant.secondary
                            : UiButtonVariant.ghost,
                        selected:
                            _mode == SendSelectionToNoteMode.appendExisting,
                        prefix: const Icon(LucideIcons.fileText, size: 14),
                        onPressed: widget.existingNotes.isEmpty
                            ? null
                            : () => setState(
                                () => _mode =
                                    SendSelectionToNoteMode.appendExisting,
                              ),
                        child: const Text('Append to Note'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                if (_mode == SendSelectionToNoteMode.createNew)
                  UiTextField(
                    key: const ValueKey('send-selection-title-input'),
                    controller: _titleController,
                    label: 'Note title',
                    hint: 'Enter note title',
                    autofocus: true,
                    maxLength: 160,
                    onSubmitted: (_) => _submit(),
                  )
                else
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 180),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: tokens.panel,
                        borderRadius: BorderRadius.circular(
                          tokens.controlRadius,
                        ),
                        border: Border.all(
                          color: tokens.panelBorder,
                          width: AppBorder.thin,
                        ),
                      ),
                      child: ListView.builder(
                        shrinkWrap: true,
                        itemCount: widget.existingNotes.length,
                        itemBuilder: (context, index) {
                          final note = widget.existingNotes[index];
                          final selected = note.id == _selectedNoteId;
                          return AppInteractiveRow(
                            key: ValueKey('send-selection-target-${note.id}'),
                            selected: selected,
                            onTap: () =>
                                setState(() => _selectedNoteId = note.id),
                            child: Row(
                              children: [
                                Icon(
                                  LucideIcons.fileText,
                                  size: 14,
                                  color: selected
                                      ? tokens.accent
                                      : tokens.textMuted,
                                ),
                                const SizedBox(width: AppSpacing.sm),
                                Expanded(
                                  child: Text(
                                    note.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (selected)
                                  Icon(
                                    LucideIcons.check,
                                    size: 14,
                                    color: tokens.accent,
                                  ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  'Markdown Preview',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: tokens.textMuted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Container(
                  constraints: const BoxConstraints(maxHeight: 120),
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  decoration: BoxDecoration(
                    color: tokens.panel,
                    borderRadius: BorderRadius.circular(tokens.controlRadius),
                    border: Border.all(
                      color: tokens.panelBorder,
                      width: AppBorder.thin,
                    ),
                  ),
                  child: SingleChildScrollView(
                    child: Text(
                      widget.markdownPreview,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: tokens.textMuted,
                        fontFamily: 'monospace',
                        fontSize: AppTypography.compactMetadataSize,
                      ),
                    ),
                  ),
                ),
                const AppDivider(
                  padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
                ),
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
                      key: const ValueKey('send-selection-to-note-confirm'),
                      onPressed: canConfirm ? _submit : null,
                      child: Text(
                        _mode == SendSelectionToNoteMode.createNew
                            ? 'Create Note'
                            : 'Append to Note',
                      ),
                    ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
