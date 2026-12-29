import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;

import 'package:varian/app/responsive.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/features/canvas/presentation/widgets/frame_preset_thumbnail.dart';
import 'package:varian/features/canvas/utils/frame_presets.dart';

class FramePresetDialog extends StatefulWidget {
  final FramePreset? currentPreset;
  final bool isLandscape;
  final void Function(FramePreset preset, bool isLandscape) onSelectPreset;

  const FramePresetDialog({
    super.key,
    this.currentPreset,
    this.isLandscape = false,
    required this.onSelectPreset,
  });

  @override
  State<FramePresetDialog> createState() => _FramePresetDialogState();
}

class _FramePresetDialogState extends State<FramePresetDialog> {
  late bool _isLandscape;
  FramePresetCategory _activeTab = FramePresetCategory.mobile;
  late final TextEditingController _searchController;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController();
    _isLandscape = widget.isLandscape;
    if (widget.currentPreset != null) {
      _activeTab = widget.currentPreset!.category;
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String _ratioLabel(double w, double h) {
    final iw = w.round();
    final ih = h.round();
    if (iw <= 0 || ih <= 0) return '';
    if (iw == ih) return '1:1';
    final g = _gcd(iw, ih);
    final rw = iw ~/ g;
    final rh = ih ~/ g;
    if (rw <= 21 && rh <= 21) return '$rw:$rh';
    final ratio = w / h;
    if ((ratio - 16 / 9).abs() < 0.04) return '16:9';
    if ((ratio - 9 / 16).abs() < 0.04) return '9:16';
    if ((ratio - 4 / 3).abs() < 0.04) return '4:3';
    if ((ratio - 3 / 4).abs() < 0.04) return '3:4';
    if ((ratio - 16 / 10).abs() < 0.05) return '16:10';
    if ((ratio - 10 / 16).abs() < 0.05) return '10:16';
    if ((ratio - 3 / 1).abs() < 0.05) return '3:1';
    if ((ratio - 1 / 3).abs() < 0.05) return '1:3';
    if (w > h) return '${ratio.toStringAsFixed(1)}:1';
    return '1:${(h / w).toStringAsFixed(1)}';
  }

  int _gcd(int a, int b) {
    var x = a.abs();
    var y = b.abs();
    while (y != 0) {
      final t = x % y;
      x = y;
      y = t;
    }
    return math.max(1, x);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final compact = AppResponsive.isCompact(context);
    final query = _searchController.text.trim().toLowerCase();
    final filtered = FramePresetsCatalog.presets.where((preset) {
      if (query.isEmpty) return preset.category == _activeTab;
      return preset.name.toLowerCase().contains(query) ||
          preset.description.toLowerCase().contains(query) ||
          preset.category.label.toLowerCase().contains(query);
    }).toList();
    final width = AppResponsive.dialogWidth(context, preferred: 680);
    final height = AppResponsive.dialogHeight(context, preferred: 580);
    final crossAxisCount = width >= 560 ? 3 : (width >= 340 ? 2 : 1);

    return UiDialog(
      semanticsLabel: 'Frame device and artboard presets',
      constraints: AppResponsive.dialogConstraints(
        context,
        maxWidth: 680,
        maxHeight: 580,
      ),
      builder: (context, style) => SizedBox(
        width: width,
        height: height,
        child: Padding(
          padding: AppResponsive.dialogPadding(context),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. Clean single-row header: icon + title + close
              Row(
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: tokens.panel,
                      borderRadius: BorderRadius.circular(AppRadius.control),
                      border: Border.all(
                        color: tokens.panelBorder,
                        width: AppBorder.thin,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      LucideIcons.focus,
                      color: tokens.text,
                      size: AppIconSize.regular,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      'FRAME DEVICE & ARTBOARD PRESETS',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.sectionHeading(
                        context,
                        fontSize: compact
                            ? AppTypography.controlLabelSize
                            : AppTypography.sectionSize,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  UiIconButton(
                    icon: LucideIcons.x,
                    tooltip: 'Close frame presets',
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),

              // 2. Search bar + Portrait / Landscape segmented switcher
              if (compact) ...[
                _buildSearchField(tokens, query),
                const SizedBox(height: AppSpacing.sm),
                _buildOrientationSegment(tokens, expand: true),
              ] else
                Row(
                  children: [
                    Expanded(child: _buildSearchField(tokens, query)),
                    const SizedBox(width: AppSpacing.sm),
                    _buildOrientationSegment(tokens, expand: false),
                  ],
                ),
              const SizedBox(height: AppSpacing.sm),

              // 3. Unclipped wrapped category filter strip
              if (query.isEmpty) ...[
                Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  children: FramePresetCategory.values.map((cat) {
                    final selected = _activeTab == cat;
                    return UiButton(
                      key: ValueKey('frame-preset-tab-${cat.name}'),
                      onPressed: () => setState(() => _activeTab = cat),
                      variant: selected
                          ? UiButtonVariant.primary
                          : UiButtonVariant.outline,
                      size: UiButtonSize.sm,
                      child: Text(
                        cat.label,
                        style: const TextStyle(
                          fontSize: AppTypography.metadataSize,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: AppSpacing.md),
              ] else ...[
                Text(
                  '${filtered.length} matching presets',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: tokens.textMuted,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
              ],

              // 4. Symmetric visual template preview grid
              Expanded(
                child: filtered.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              LucideIcons.search,
                              size: 24,
                              color: tokens.textMuted,
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            Text(
                              'No matching frame presets',
                              style: Theme.of(context).textTheme.bodyMedium
                                  ?.copyWith(color: tokens.textMuted),
                            ),
                          ],
                        ),
                      )
                    : GridView.builder(
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: crossAxisCount,
                          childAspectRatio: crossAxisCount == 1 ? 2.0 : 0.94,
                          crossAxisSpacing: AppSpacing.md,
                          mainAxisSpacing: AppSpacing.md,
                        ),
                        itemCount: filtered.length,
                        itemBuilder: (context, index) {
                          final preset = filtered[index];
                          final selected =
                              widget.currentPreset?.id == preset.id;
                          return _FramePresetPreviewCard(
                            preset: preset,
                            isLandscape: _isLandscape,
                            selected: selected,
                            ratioLabel: _ratioLabel(
                              preset.getWidth(_isLandscape),
                              preset.getHeight(_isLandscape),
                            ),
                            showCategoryBadge: query.isNotEmpty,
                            onSelect: () {
                              Navigator.pop(context);
                              widget.onSelectPreset(preset, _isLandscape);
                            },
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSearchField(AppTokens tokens, String query) {
    return UiTextField(
      controller: _searchController,
      onChanged: (_) => setState(() {}),
      textInputAction: TextInputAction.search,
      hint: 'Search devices and frame sizes',
      prefix: Icon(
        LucideIcons.search,
        size: AppIconSize.regular,
        color: tokens.textMuted,
      ),
      suffix: query.isEmpty
          ? null
          : UiIconButton(
              tooltip: 'Clear search',
              size: UiButtonSize.xs,
              icon: LucideIcons.x,
              iconSize: AppIconSize.compact,
              onPressed: () {
                _searchController.clear();
                setState(() {});
              },
            ),
    );
  }

  Widget _buildOrientationSegment(AppTokens tokens, {required bool expand}) {
    final portraitBtn = _buildOrientationButton(
      key: const ValueKey('frame-preset-orientation-portrait'),
      icon: LucideIcons.rectangleVertical,
      label: 'Portrait',
      isSelected: !_isLandscape,
      onTap: () => setState(() => _isLandscape = false),
    );
    final landscapeBtn = _buildOrientationButton(
      key: const ValueKey('frame-preset-orientation-landscape'),
      icon: LucideIcons.rectangleHorizontal,
      label: 'Landscape',
      isSelected: _isLandscape,
      onTap: () => setState(() => _isLandscape = true),
    );
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: tokens.panel,
        borderRadius: BorderRadius.circular(AppRadius.control + 2),
        border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
      ),
      child: Row(
        mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
        children: [
          if (expand) Expanded(child: portraitBtn) else portraitBtn,
          const SizedBox(width: 2),
          if (expand) Expanded(child: landscapeBtn) else landscapeBtn,
        ],
      ),
    );
  }

  Widget _buildOrientationButton({
    Key? key,
    required IconData icon,
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
  }) => UiButton(
    key: key,
    onPressed: onTap,
    variant: isSelected ? UiButtonVariant.primary : UiButtonVariant.ghost,
    size: UiButtonSize.sm,
    prefix: Icon(icon, size: 13),
    child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
  );
}

class _FramePresetPreviewCard extends StatelessWidget {
  final FramePreset preset;
  final bool isLandscape;
  final bool selected;
  final String ratioLabel;
  final bool showCategoryBadge;
  final VoidCallback onSelect;

  const _FramePresetPreviewCard({
    required this.preset,
    required this.isLandscape,
    required this.selected,
    required this.ratioLabel,
    required this.showCategoryBadge,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final theme = Theme.of(context);
    final w = preset.getWidth(isLandscape).toInt();
    final h = preset.getHeight(isLandscape).toInt();

    return Semantics(
      button: true,
      selected: selected,
      label: '${preset.name}, $w by $h pixels',
      child: UiPressable(
        key: ValueKey('frame-preset-card-${preset.id}'),
        onTap: onSelect,
        borderRadius: BorderRadius.circular(AppRadius.panel),
        child: AnimatedContainer(
          duration: AppMotion.durationFor(context, AppMotion.hover),
          curve: AppMotion.smoothCurve,
          decoration: BoxDecoration(
            color: selected ? tokens.accentSoft : tokens.panelElevated,
            borderRadius: BorderRadius.circular(AppRadius.panel),
            border: Border.all(
              color: selected ? tokens.accent : tokens.panelBorder,
              width: selected ? 1.5 : AppBorder.thin,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Visual template preview stage
              Expanded(
                child: Container(
                  color: selected
                      ? tokens.accent.withValues(alpha: 0.06)
                      : tokens.panel,
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: FramePresetThumbnail(
                          preset: preset,
                          isLandscape: isLandscape,
                          selected: selected,
                        ),
                      ),
                      if (showCategoryBadge)
                        Positioned(
                          top: 0,
                          right: 0,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: tokens.panelElevated.withValues(
                                alpha: 0.92,
                              ),
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(
                                color: tokens.panelBorder,
                                width: AppBorder.thin,
                              ),
                            ),
                            child: Text(
                              preset.category.label,
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w600,
                                color: tokens.textMuted,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              Divider(
                height: AppBorder.thin,
                thickness: AppBorder.thin,
                color: selected
                    ? tokens.accent.withValues(alpha: 0.25)
                    : tokens.panelBorder,
              ),
              // Card metadata footer
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.sm,
                  AppSpacing.md,
                  AppSpacing.sm,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Tooltip(
                      message: preset.name,
                      child: Text(
                        preset.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium!.copyWith(
                          color: tokens.text,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xxs),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '$w × $h px',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall!.copyWith(
                              color: tokens.accent,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        if (ratioLabel.isNotEmpty) ...[
                          const SizedBox(width: AppSpacing.xs),
                          Text(
                            ratioLabel,
                            style: TextStyle(
                              fontSize: 10,
                              color: tokens.textMuted,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
