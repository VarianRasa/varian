import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:flutter/material.dart';
import 'package:varian/app/responsive.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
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
    final width = AppResponsive.dialogWidth(context, preferred: 620);
    final height = AppResponsive.dialogHeight(context, preferred: 520);

    return UiDialog(
      semanticsLabel: 'Frame device and artboard presets',
      constraints: AppResponsive.dialogConstraints(
        context,
        maxWidth: 620,
        maxHeight: 520,
      ),
      builder: (context, style) => SizedBox(
        width: width,
        height: height,
        child: Padding(
          padding: AppResponsive.dialogPadding(context),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (compact)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AppDialogHeader(
                      title: 'FRAME DEVICE & ARTBOARD PRESETS',
                      icon: LucideIcons.focus,
                      closeTooltip: 'Close frame presets',
                      onClose: () => Navigator.pop(context),
                      showRule: false,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Wrap(
                      spacing: AppSpacing.xs,
                      runSpacing: AppSpacing.xs,
                      children: [
                        _buildOrientationButton(
                          icon: LucideIcons.smartphone,
                          label: 'Portrait',
                          isSelected: !_isLandscape,
                          onTap: () => setState(() => _isLandscape = false),
                        ),
                        _buildOrientationButton(
                          icon: LucideIcons.smartphone,
                          label: 'Landscape',
                          isSelected: _isLandscape,
                          onTap: () => setState(() => _isLandscape = true),
                        ),
                      ],
                    ),
                    const AppDivider(
                      variant: AppDividerVariant.small,
                      padding: EdgeInsets.only(top: AppSpacing.sm),
                    ),
                  ],
                )
              else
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
                        size: 16,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        'FRAME DEVICE & ARTBOARD PRESETS',
                        style: AppTypography.sectionHeading(
                          context,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    _buildOrientationButton(
                      icon: LucideIcons.smartphone,
                      label: 'Portrait',
                      isSelected: !_isLandscape,
                      onTap: () => setState(() => _isLandscape = false),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    _buildOrientationButton(
                      icon: LucideIcons.smartphone,
                      label: 'Landscape',
                      isSelected: _isLandscape,
                      onTap: () => setState(() => _isLandscape = true),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    UiIconButton(
                      icon: LucideIcons.x,
                      tooltip: 'Close frame presets',
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              const SizedBox(height: AppSpacing.sm),
              UiTextField(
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
              ),
              const SizedBox(height: AppSpacing.sm),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: FramePresetCategory.values.map((cat) {
                    final selected = _activeTab == cat;
                    return Padding(
                      padding: const EdgeInsets.only(right: AppSpacing.sm),
                      child: UiButton(
                        onPressed: () => setState(() => _activeTab = cat),
                        variant: selected
                            ? UiButtonVariant.primary
                            : UiButtonVariant.outline,
                        size: UiButtonSize.sm,
                        child: Text(cat.label.toUpperCase()),
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              Expanded(
                child: filtered.isEmpty
                    ? Center(
                        child: Text(
                          'No matching frame presets',
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(color: tokens.textMuted),
                        ),
                      )
                    : GridView.builder(
                        gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                          maxCrossAxisExtent: width < 480 ? 420 : 280,
                          childAspectRatio: 2.8,
                          crossAxisSpacing: AppSpacing.md,
                          mainAxisSpacing: AppSpacing.md,
                        ),
                        itemCount: filtered.length,
                        itemBuilder: (context, index) {
                          final preset = filtered[index];
                          final selected =
                              widget.currentPreset?.id == preset.id;
                          final w = preset.getWidth(_isLandscape).toInt();
                          final h = preset.getHeight(_isLandscape).toInt();
                          return Semantics(
                            button: true,
                            selected: selected,
                            label: '${preset.name}, $w by $h pixels',
                            child: UiButton(
                              onPressed: () {
                                Navigator.pop(context);
                                widget.onSelectPreset(preset, _isLandscape);
                              },
                              variant: selected
                                  ? UiButtonVariant.primary
                                  : UiButtonVariant.outline,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    preset.icon,
                                    color: selected
                                        ? tokens.accent
                                        : tokens.info,
                                    size: 20,
                                  ),
                                  const SizedBox(width: AppSpacing.md),
                                  Flexible(
                                    fit: FlexFit.loose,
                                    child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Tooltip(
                                          message: preset.name,
                                          child: Text(
                                            preset.name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodyMedium!
                                                .copyWith(
                                                  color: tokens.text,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                          ),
                                        ),
                                        const SizedBox(height: AppSpacing.xxs),
                                        Text(
                                          '$w × $h px',
                                          style: Theme.of(context)
                                              .textTheme
                                              .labelSmall!
                                              .copyWith(
                                                color: tokens.accent,
                                                fontWeight: FontWeight.bold,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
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

  Widget _buildOrientationButton({
    required IconData icon,
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
  }) => UiButton(
    onPressed: onTap,
    variant: isSelected ? UiButtonVariant.primary : UiButtonVariant.outline,
    size: UiButtonSize.sm,
    prefix: Icon(icon),
    child: Text(label),
  );
}
