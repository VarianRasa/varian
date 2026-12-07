import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:flutter/material.dart';
import 'package:varian/app/responsive.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';

class NotesFolderDialog extends StatefulWidget {
  const NotesFolderDialog({super.key, this.initialName});

  final String? initialName;

  @override
  State<NotesFolderDialog> createState() => _NotesFolderDialogState();
}

class _NotesFolderDialogState extends State<NotesFolderDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialName ?? '',
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.initialName == null
        ? 'Create folder'
        : 'Rename folder';
    return UiDialog(
      semanticsLabel: title,
      constraints: AppResponsive.dialogConstraints(context, maxWidth: 420),
      builder: (context, _) => Padding(
        padding: AppResponsive.dialogPadding(context),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppDialogHeader(
              title: title,
              icon: shadcn.LucideIcons.folderPlus,
              onClose: () => Navigator.pop(context),
            ),
            const SizedBox(height: AppSpacing.md),
            UiTextField(
              controller: _controller,
              autofocus: true,
              maxLength: 80,
              label: 'Folder name',
              onSubmitted: (_) => _submit(context),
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
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
                UiButton(
                  onPressed: () => _submit(context),
                  child: const Text('Save'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _submit(BuildContext context) {
    final name = _controller.text.trim();
    if (name.isNotEmpty) Navigator.pop(context, name);
  }
}
