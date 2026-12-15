import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:flutter/material.dart';

import '../../../app/localization/app_localizations.dart';
import '../../../app/responsive.dart';
import '../../../app/theme.dart';
import '../../../app/widgets/ui_primitives.dart';
import '../data/diagram_templates.dart';

/// Where a template shown in the picker comes from. Only [custom] (the
/// templates bundled with the app) can be inserted today; [community] and
/// [yours] are placeholders for the upcoming template sharing features and
/// render as disabled "Coming soon" cards.
enum TemplateSource { custom, community, yours }

/// One row in the picker catalog: a bundled template users can insert, or a
/// coming-soon slot describing a future source.
class TemplateCatalogEntry {
  final TemplateSource source;

  /// Bundled template metadata; null for coming-soon slots.
  final DiagramTemplateMetadata? template;

  /// Display name for coming-soon slots (bundled entries use the template).
  final String? comingSoonTitle;

  /// One-line description for coming-soon slots.
  final String? comingSoonDescription;

  const TemplateCatalogEntry.custom(DiagramTemplateMetadata this.template)
    : source = TemplateSource.custom,
      comingSoonTitle = null,
      comingSoonDescription = null;

  const TemplateCatalogEntry.comingSoon(
    this.source, {
    required String title,
    required String description,
  }) : template = null,
       comingSoonTitle = title,
       comingSoonDescription = description;

  bool get isCustom => source == TemplateSource.custom;

  String get name => template?.name ?? comingSoonTitle ?? '';
  String get description =>
      template?.description ?? comingSoonDescription ?? '';
}

/// The picker catalog grouped by source, in display order: bundled custom
/// templates first (insertable), then the coming-soon community and
/// personal libraries. Pure and exported for tests.
List<TemplateCatalogEntry> templateCatalogEntries({
  required String communityTitle,
  required String communityDescription,
  required String yoursTitle,
  required String yoursDescription,
}) {
  return [
    for (final template in DiagramTemplates.listTemplates().where(
      (template) => !template.isKit,
    ))
      TemplateCatalogEntry.custom(template),
    TemplateCatalogEntry.comingSoon(
      TemplateSource.community,
      title: communityTitle,
      description: communityDescription,
    ),
    TemplateCatalogEntry.comingSoon(
      TemplateSource.yours,
      title: yoursTitle,
      description: yoursDescription,
    ),
  ];
}

/// Starter-template picker shown from the library TEMPLATE button and the
/// canvas workspace panel. Columns: bundled templates insert a fresh
/// canvas; Community and Yours are coming-soon slots (disabled cards) until
/// template sharing ships.
class TemplatePickerDialog extends StatelessWidget {
  final ValueChanged<DiagramTemplateMetadata> onSelected;
  final VoidCallback? onOpenWizard;

  const TemplatePickerDialog({
    required this.onSelected,
    this.onOpenWizard,
    super.key,
  });

  IconData _iconFor(DiagramTemplateMetadata template) {
    return switch (template.id) {
      'flowchart' => LucideIcons.gitFork,
      'mind-map' => LucideIcons.network,
      'roadmap' => LucideIcons.milestone,
      'kanban-board' => LucideIcons.columns3,
      'swot-analysis' => LucideIcons.layoutGrid,
      'project-brief' => LucideIcons.fileText,
      'brainstorm' => LucideIcons.lightbulb,
      'moodboard' => LucideIcons.image,
      'storyboard' => LucideIcons.clapperboard,
      'pitch-deck' => LucideIcons.presentation,
      _ => LucideIcons.layoutGrid,
    };
  }

  @override
  Widget build(BuildContext context) {
    final copy = CreativeStudioLocalizations.of(context);
    final dialogMaxHeight = AppResponsive.dialogHeight(context, preferred: 720);
    final entries = templateCatalogEntries(
      communityTitle: copy.templateCommunityTitle,
      communityDescription: copy.templateCommunityDescription,
      yoursTitle: copy.templateYoursTitle,
      yoursDescription: copy.templateYoursDescription,
    );
    final sections =
        <({TemplateSource source, List<TemplateCatalogEntry> items})>[];
    for (final source in TemplateSource.values) {
      final items = entries.where((entry) => entry.source == source).toList();
      if (items.isNotEmpty) sections.add((source: source, items: items));
    }
    return UiDialog(
      semanticsLabel: copy.templatePickerTitle,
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
                title: copy.templatePickerTitle.toUpperCase(),
                subtitle: copy.templatePickerSubtitle,
                showRule: false,
              ),
              const SizedBox(height: AppSpacing.md),
              Flexible(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: (dialogMaxHeight - 180).clamp(96.0, 540.0),
                  ),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final columns = constraints.maxWidth >= 480 ? 2 : 1;
                      return ListView(
                        shrinkWrap: true,
                        padding: EdgeInsets.zero,
                        children: [
                          for (final section in sections) ...[
                            _SectionHeader(
                              title: switch (section.source) {
                                TemplateSource.custom =>
                                  copy.templateSourceCustom,
                                TemplateSource.community =>
                                  copy.templateSourceCommunity,
                                TemplateSource.yours =>
                                  copy.templateSourceYours,
                              },
                              count: section.items
                                  .where((entry) => entry.isCustom)
                                  .length,
                              comingSoon:
                                  section.source != TemplateSource.custom,
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            GridView.builder(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              padding: EdgeInsets.zero,
                              gridDelegate:
                                  SliverGridDelegateWithFixedCrossAxisCount(
                                    crossAxisCount: columns,
                                    crossAxisSpacing: AppSpacing.md,
                                    mainAxisSpacing: AppSpacing.md,
                                  ),
                              itemCount: section.items.length,
                              itemBuilder: (_, index) {
                                final entry = section.items[index];
                                final template = entry.template;
                                if (template == null) {
                                  return _ComingSoonCard(
                                    icon:
                                        entry.source == TemplateSource.community
                                        ? LucideIcons.users
                                        : LucideIcons.bookmark,
                                    title: entry.name,
                                    description: entry.description,
                                    comingSoonLabel:
                                        copy.templateComingSoonLabel,
                                  );
                                }
                                return _TemplateCard(
                                  template: template,
                                  icon: _iconFor(template),
                                  useLabel:
                                      '${copy.templateUseAction} ${template.name}',
                                  onPressed: () {
                                    Navigator.of(dialogContext).pop();
                                    onSelected(template);
                                  },
                                );
                              },
                            ),
                            const SizedBox(height: AppSpacing.lg),
                          ],
                        ],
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
                      child: Text(copy.templateAdvancedWizardAction),
                    ),
                  UiButton(
                    variant: UiButtonVariant.ghost,
                    onPressed: () => Navigator.of(dialogContext).pop(),
                    child: Text(copy.cancel),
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

class _SectionHeader extends StatelessWidget {
  final String title;

  /// Number of insertable templates in the section; 0 for coming-soon.
  final int count;
  final bool comingSoon;

  const _SectionHeader({
    required this.title,
    required this.count,
    required this.comingSoon,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Row(
      children: [
        Text(
          title.toUpperCase(),
          style: AppTypography.bodySmall(context, color: tokens.textMuted)
              .copyWith(
                fontWeight: FontWeight.w600,
                letterSpacing: AppTypography.sectionHeaderTracking,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
        ),
        const SizedBox(width: AppSpacing.sm),
        if (count > 0)
          UiBadge('$count', variant: UiBadgeVariant.secondary)
        else if (comingSoon)
          UiBadge('Soon', variant: UiBadgeVariant.secondary),
      ],
    );
  }
}

class _TemplateCard extends StatefulWidget {
  final DiagramTemplateMetadata template;
  final IconData icon;
  final String useLabel;
  final VoidCallback onPressed;

  const _TemplateCard({
    required this.template,
    required this.icon,
    required this.useLabel,
    required this.onPressed,
  });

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
        label: '${widget.useLabel}. ${widget.template.description}',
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
                    child: Icon(widget.icon, size: 16, color: tokens.text),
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

/// Disabled placeholder for a future template source (Community / Yours).
/// Dashed border + muted surface distinguish it from insertable cards; it
/// exposes a single "Coming soon" semantics label and ignores taps.
class _ComingSoonCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String description;
  final String comingSoonLabel;

  const _ComingSoonCard({
    required this.icon,
    required this.title,
    required this.description,
    required this.comingSoonLabel,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final borderRadius = BorderRadius.circular(tokens.panelRadius);
    return Semantics(
      label: '$title. $comingSoonLabel. $description',
      child: Ink(
        key: const ValueKey('template-coming-soon-card-surface'),
        padding: const EdgeInsets.all(AppSpacing.md + AppSpacing.xxs),
        decoration: BoxDecoration(
          color: tokens.panel.withValues(alpha: .55),
          borderRadius: borderRadius,
          border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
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
                  child: Icon(icon, size: 16, color: tokens.textMuted),
                ),
                const Spacer(),
                UiBadge(comingSoonLabel, variant: UiBadgeVariant.secondary),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              title,
              style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                color: tokens.textMuted,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Tooltip(
              message: description,
              child: Text(
                description,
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
    );
  }
}
