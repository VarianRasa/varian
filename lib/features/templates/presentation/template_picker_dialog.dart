import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:flutter/material.dart';

import '../../../app/responsive.dart';
import '../../../app/theme.dart';
import '../../../app/widgets/ui_primitives.dart';
import '../data/diagram_templates.dart';

class TemplatePickerDialog extends StatelessWidget {
  final ValueChanged<DiagramTemplateMetadata> onSelected;
  final VoidCallback? onOpenWizard;

  const TemplatePickerDialog({
    required this.onSelected,
    this.onOpenWizard,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final dialogMaxHeight = AppResponsive.dialogHeight(context, preferred: 720);
    final templateGridMaxHeight = (dialogMaxHeight - 180).clamp(96.0, 460.0);
    final templates = DiagramTemplates.listTemplates()
        .where((template) => !template.isKit)
        .toList(growable: false);
    return UiDialog(
      semanticsLabel: 'Choose starter template',
      constraints: AppResponsive.dialogConstraints(
        context,
        maxWidth: 760,
        maxHeight: 720,
      ),
      builder: (dialogContext, style) => ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: Padding(
          padding: AppResponsive.dialogPadding(context),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppPageHeader(
                title: 'STARTER TEMPLATES',
                subtitle:
                    'Choose a structured starting point. Every insertion receives fresh IDs.',
                showRule: false,
              ),
              const SizedBox(height: AppSpacing.md),
              Flexible(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: templateGridMaxHeight),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final columns = constraints.maxWidth >= 480 ? 2 : 1;
                      return GridView.builder(
                        shrinkWrap: true,
                        padding: EdgeInsets.zero,
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: columns,
                          crossAxisSpacing: AppSpacing.md,
                          mainAxisSpacing: AppSpacing.md,
                        ),
                        itemCount: templates.length,
                        itemBuilder: (_, index) {
                          final template = templates[index];
                          return _TemplateCard(
                            template: template,
                            onPressed: () {
                              Navigator.of(dialogContext).pop();
                              onSelected(template);
                            },
                          );
                        },
                      );
                    },
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: [
                  if (onOpenWizard != null)
                    UiButton(
                      variant: UiButtonVariant.ghost,
                      prefix: const Icon(
                        LucideIcons.slidersHorizontal,
                        size: 16,
                      ),
                      onPressed: () {
                        Navigator.of(dialogContext).pop();
                        onOpenWizard!();
                      },
                      child: const Text('Advanced wizard'),
                    ),
                  if (onOpenWizard != null)
                    const SizedBox(width: AppSpacing.sm),
                  UiButton(
                    variant: UiButtonVariant.ghost,
                    onPressed: () => Navigator.of(dialogContext).pop(),
                    child: const Text('Cancel'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TemplateCard extends StatefulWidget {
  final DiagramTemplateMetadata template;
  final VoidCallback onPressed;

  const _TemplateCard({required this.template, required this.onPressed});

  @override
  State<_TemplateCard> createState() => _TemplateCardState();
}

class _TemplateCardState extends State<_TemplateCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final borderRadius = BorderRadius.circular(tokens.panelRadius);
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Semantics(
        button: true,
        label:
            'Use ${widget.template.name} template. ${widget.template.description}',
        child: Material(
          type: MaterialType.transparency,
          child: UiPressable(
            onTap: widget.onPressed,
            borderRadius: borderRadius,
            child: Ink(
              key: const ValueKey('template-picker-card-surface'),
              padding: const EdgeInsets.all(AppSpacing.md + AppSpacing.xxs),
              decoration: BoxDecoration(
                color: _hovered ? tokens.panelElevated : tokens.panel,
                borderRadius: borderRadius,
                border: Border.all(
                  color: tokens.panelBorder,
                  width: AppBorder.thin,
                ),
                boxShadow: _hovered
                    ? AppShadows.secondaryControl(tokens, dark: isDark)
                    : const [],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: tokens.panelElevated,
                      borderRadius: BorderRadius.circular(AppRadius.control),
                      border: Border.all(
                        color: tokens.panelBorder,
                        width: AppBorder.thin,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      LucideIcons.layoutGrid,
                      size: 16,
                      color: tokens.text,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    widget.template.name,
                    style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                      color: tokens.text,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Tooltip(
                    message: widget.template.description,
                    child: Text(
                      widget.template.description,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall!.copyWith(
                        color: tokens.textMuted,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
