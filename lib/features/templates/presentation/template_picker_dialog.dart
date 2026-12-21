import 'dart:math' as math;

import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:flutter/material.dart';

import '../../../app/localization/app_localizations.dart';
import '../../../app/responsive.dart';
import '../../../app/theme.dart';
import '../../../app/widgets/ui_primitives.dart';
import '../../../domain/models/viewport.dart' as canvas_model;
import '../../canvas/presentation/painters/canvas_painter.dart';
import '../../canvas/presentation/painters/grid_painter.dart';
import '../../canvas/domain/canvas_precision.dart';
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

/// Height of the visual preview inside a template card.
const double templatePreviewHeight = 176;

/// Total height of a template card cell: card padding (10 top + 10 bottom)
/// + icon chip (32) + gap (8) + title (~23) + gap (4) + description
/// (up to 3 lines ≈ 54) + gap (8) + preview ([templatePreviewHeight]),
/// plus a small safety margin for font-metric variance across themes.
/// The grid uses this as `mainAxisExtent` so preview cards fit instead of
/// overflowing the default 1.0 aspect-ratio cell.
const double templateCardHeight =
    20 +
    32 +
    AppSpacing.md +
    23 +
    AppSpacing.xs +
    54 +
    AppSpacing.md +
    templatePreviewHeight +
    8;

/// Bounds of a template instance, inflated by [padding] on every side.
/// Pure and exported for tests; returns a zero rect for an empty instance.
Rect templatePreviewBounds(
  DiagramTemplateInstance instance, {
  double padding = 24,
}) {
  final visibleNodes = instance.nodes.where((node) => node.visible).toList();
  if (visibleNodes.isEmpty) return Rect.zero;
  var bounds = visibleNodes.first.bounds;
  for (final node in visibleNodes.skip(1)) {
    bounds = bounds.expandToInclude(node.bounds);
  }
  return bounds.inflate(padding);
}

/// Viewport that centers [bounds] inside a preview of [size] while keeping
/// the whole template visible. Pure and exported for tests.
canvas_model.Viewport templatePreviewViewport(Rect bounds, Size size) {
  if (bounds.isEmpty || size.width <= 0 || size.height <= 0) {
    return const canvas_model.Viewport();
  }
  final scale = math
      .min(size.width / bounds.width, size.height / bounds.height)
      .clamp(0.02, 1.0)
      .toDouble();
  return canvas_model.Viewport(
    x: size.width / 2 - bounds.center.dx * scale,
    y: size.height / 2 - bounds.center.dy * scale,
    zoom: scale,
  );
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

  static Future<void> show(
    BuildContext context, {
    required ValueChanged<DiagramTemplateMetadata> onSelected,
    VoidCallback? onOpenWizard,
  }) => showUiDialog<void>(
    context: context,
    builder: (dialogContext) => TemplatePickerDialog(
      onSelected: onSelected,
      onOpenWizard: onOpenWizard,
    )._buildDialog(dialogContext),
  );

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
  Widget build(BuildContext context) => _buildDialog(context);

  UiDialog _buildDialog(BuildContext context) {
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
                                    // The default 1.0 aspect ratio would
                                    // squeeze icon + title + description +
                                    // preview. Pin the cell height to the
                                    // card's full content height instead.
                                    mainAxisExtent: templateCardHeight,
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
                                  previewSource: () =>
                                      DiagramTemplates.previewSource(
                                        template.id,
                                      ),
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
  final DiagramTemplateInstancePreviewSource previewSource;
  final VoidCallback onPressed;

  const _TemplateCard({
    required this.template,
    required this.icon,
    required this.useLabel,
    required this.previewSource,
    required this.onPressed,
  });

  @override
  State<_TemplateCard> createState() => _TemplateCardState();
}

/// Builds the visual preview for a bundled template. The picker supplies a
/// closure over `DiagramTemplates.previewSource(template.id)` — the raw,
/// original-id source data — so the preview renders exactly what insertion
/// creates without minting fresh ids or cloning payloads for display.
typedef DiagramTemplateInstancePreviewSource =
    DiagramTemplateInstance Function();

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
                  const SizedBox(height: AppSpacing.md),
                  _TemplatePreview(
                    template: widget.template,
                    previewSource: widget.previewSource,
                    hovered: _hovered,
                    tokens: tokens,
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

/// Visual preview of a bundled template, rendered with the real canvas
/// painter into the card's empty area below the copy. The instance is built
/// once per mounted card (in `initState`) and excluded from semantics — the
/// card itself carries the single "Use <template>" action label.
class _TemplatePreview extends StatefulWidget {
  final DiagramTemplateMetadata template;
  final DiagramTemplateInstancePreviewSource previewSource;
  final bool hovered;
  final AppTokens tokens;

  const _TemplatePreview({
    required this.template,
    required this.previewSource,
    required this.hovered,
    required this.tokens,
  });

  @override
  State<_TemplatePreview> createState() => _TemplatePreviewState();
}

class _TemplatePreviewState extends State<_TemplatePreview> {
  DiagramTemplateInstance? _instance;
  Rect? _bounds;

  @override
  void initState() {
    super.initState();
    _loadPreview();
  }

  @override
  void didUpdateWidget(covariant _TemplatePreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.template.id != widget.template.id) {
      _loadPreview();
    }
  }

  void _loadPreview() {
    try {
      final instance = widget.previewSource();
      _instance = instance;
      _bounds = templatePreviewBounds(instance);
    } catch (_) {
      _instance = null;
      _bounds = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = widget.tokens;
    final borderRadius = BorderRadius.circular(tokens.controlRadius);
    final instance = _instance;
    final bounds = _bounds;
    return ExcludeSemantics(
      child: AnimatedContainer(
        duration: AppMotion.durationFor(context, AppMotion.hover),
        curve: AppMotion.smoothCurve,
        height: templatePreviewHeight,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: tokens.panelElevated,
          borderRadius: borderRadius,
          border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
          boxShadow: widget.hovered
              ? AppShadows.secondaryControl(
                  tokens,
                  dark: Theme.of(context).brightness == Brightness.dark,
                )
              : const [],
        ),
        child: instance == null || bounds == null || bounds.isEmpty
            ? Center(
                child: Icon(
                  widget.template.id == 'mind-map'
                      ? LucideIcons.network
                      : LucideIcons.layoutGrid,
                  size: AppIconSize.large,
                  color: tokens.textMuted,
                ),
              )
            : RepaintBoundary(
                child: ClipRect(
                  child: CustomPaint(
                    key: ValueKey('template-preview-${widget.template.id}'),
                    painter: _TemplatePreviewPainter(
                      instance: instance,
                      bounds: bounds,
                      tokens: tokens,
                    ),
                    size: const Size(double.infinity, templatePreviewHeight),
                  ),
                ),
              ),
      ),
    );
  }
}

class _TemplatePreviewPainter extends CustomPainter {
  final DiagramTemplateInstance instance;
  final Rect bounds;
  final AppTokens tokens;

  const _TemplatePreviewPainter({
    required this.instance,
    required this.bounds,
    required this.tokens,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0 || bounds.isEmpty) return;

    final palette = CanvasRenderTokens.fromAppTokens(tokens);
    GridPainter(
      panX: 0,
      panY: 0,
      zoom: 1,
      tokens: palette,
      gridPreset: CanvasGridPreset.pixel,
      gridSpacing: CanvasPrecisionState.defaultGridSpacing,
    ).paint(canvas, size);

    final visibleNodes = instance.nodes
        .where((node) => node.visible)
        .toList(growable: false);
    if (visibleNodes.isEmpty) return;

    CanvasPainter(
      nodes: visibleNodes,
      edges: instance.edges,
      viewport: templatePreviewViewport(bounds, size),
      selectedNodeIds: const {},
      renderTokens: palette,
      renderForeground: false,
    ).paint(canvas, size);
  }

  @override
  bool shouldRepaint(covariant _TemplatePreviewPainter oldDelegate) =>
      oldDelegate.instance != instance ||
      oldDelegate.bounds != bounds ||
      oldDelegate.tokens != tokens;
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
