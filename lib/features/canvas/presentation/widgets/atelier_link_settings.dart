import 'package:flutter/material.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/stacki_style.dart';
import 'package:varian/features/link_card/domain/link_url_policy.dart';

typedef AtelierLinkEdit = ({String? label, String destination});

/// Editing an element only stores the target. It never fetches a preview.
Future<AtelierLinkEdit?> showAtelierLinkSettings(
  BuildContext context, {
  required String? label,
  required String destination,
}) {
  var nextLabel = label;
  var target = destination;
  String? error;
  return showUiDialog<AtelierLinkEdit>(
    context: context,
    builder: (dialogContext) => UiDialog(
      semanticsLabel: 'Link settings',
      builder: (context, style) => StatefulBuilder(
        builder: (context, setDialogState) {
          void save() {
            final value = target.trim();
            final local = value.startsWith('#') || value.startsWith('/');
            final normalized = value.isEmpty || local
                ? value
                : tryNormalizeLinkUrl(value)?.toString();
            if (normalized == null ||
                StackiSettingsAttributes.safeLinkDestination(normalized) ==
                    null) {
              setDialogState(
                () => error = 'Enter an HTTP or HTTPS URL, /path or #section.',
              );
              return;
            }
            Navigator.pop(dialogContext, (
              label: nextLabel,
              destination: normalized,
            ));
          }

          return SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Link settings', style: style.titleTextStyle),
                if (label != null) ...[
                  const SizedBox(height: AppSpacing.md),
                  UiTextField(
                    key: const ValueKey('atelier-link-label'),
                    label: 'Text',
                    initialValue: label,
                    onChanged: (value) => nextLabel = value,
                  ),
                ],
                const SizedBox(height: AppSpacing.md),
                UiTextField(
                  key: const ValueKey('atelier-link-destination'),
                  label: 'Destination',
                  initialValue: destination,
                  hint: 'https://example.com',
                  onChanged: (value) => target = value,
                  onSubmitted: (_) => save(),
                ),
                if (error != null)
                  Text(
                    error!,
                    style: TextStyle(color: context.appTokens.danger),
                  ),
                const SizedBox(height: AppSpacing.lg),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    UiButton(
                      variant: UiButtonVariant.ghost,
                      onPressed: () => Navigator.pop(dialogContext),
                      child: const Text('Cancel'),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    UiButton(
                      key: const ValueKey('atelier-link-save'),
                      onPressed: save,
                      child: const Text('Save link'),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    ),
  );
}
