import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;

import '../localization/app_localizations.dart';
import '../theme.dart';
import '../theme_mode_provider.dart';
import '../../features/canvas/state/canvas_panel_preferences_provider.dart';

/// Shared appearance configurator used across the landing page, canvas theme
/// dialog, and compact settings overlays.
///
/// Updates [themeModeProvider], [appColorThemeProvider],
/// [appThemeRadiusProvider], [appThemeScalingProvider], and optionally
/// [canvasPanelPreferencesProvider] live with immediate preview feedback.
class AppAppearanceConfigurator extends ConsumerWidget {
  final bool compact;
  final bool showThemeMode;
  final bool showCanvasPanelsOption;
  final bool showPreview;
  final bool showReset;
  final bool showScalingSlider;
  final bool horizontalPalettes;
  final ValueChanged<AppColorTheme>? onPaletteChanged;

  const AppAppearanceConfigurator({
    this.compact = false,
    this.showThemeMode = true,
    this.showCanvasPanelsOption = false,
    this.showPreview = true,
    this.showReset = true,
    this.showScalingSlider = true,
    this.horizontalPalettes = false,
    this.onPaletteChanged,
    super.key,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final copy = CreativeStudioLocalizations.of(context);
    final isIndonesian = copy.isIndonesian;
    final palette = ref.watch(appColorThemeProvider);
    final themeMode = ref.watch(themeModeProvider);
    final radius = ref.watch(appThemeRadiusProvider);
    final scaling = ref.watch(appThemeScalingProvider);
    final keepPanelsMaximized = ref.watch(
      canvasPanelPreferencesProvider.select((p) => p.keepBezelPanelsMaximized),
    );
    final tokens = context.appTokens;
    final brightness = switch (themeMode) {
      ThemeMode.dark => Brightness.dark,
      ThemeMode.light => Brightness.light,
      ThemeMode.system => MediaQuery.platformBrightnessOf(context),
    };
    final activeScheme = shadcnColorSchemeFor(palette, brightness);
    final canonicalPalette = canonicalAppearancePalette(palette);
    final isDefault =
        canonicalPalette == AppColorTheme.slate &&
        themeMode == ThemeMode.system &&
        (radius - appDefaultThemeRadius).abs() < 0.001 &&
        (scaling - appDefaultThemeScaling).abs() < 0.001 &&
        (!showCanvasPanelsOption || !keepPanelsMaximized);
    final sectionGap = compact ? AppSpacing.sm : AppSpacing.md;

    final paletteChildren = [
      for (final choice in appColorThemeChoices)
        _ConfiguratorPaletteChip(
          choice: choice,
          scheme: shadcnColorSchemeFor(choice, brightness),
          activeScheme: activeScheme,
          selected: choice == canonicalPalette,
          compact: compact,
          onTap: () {
            ref.read(appColorThemeProvider.notifier).setPalette(choice);
            onPaletteChanged?.call(choice);
          },
        ),
    ];

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showThemeMode) ...[
          _ConfiguratorLabel(
            label: copy.settingsThemeMode,
            value: _localizedModeLabel(copy, themeMode),
          ),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              for (final mode in ThemeMode.values)
                _ConfiguratorChipSurface(
                  key: ValueKey('appearance-theme-mode-${mode.name}'),
                  semanticsLabel: _localizedModeLabel(copy, mode),
                  selected: themeMode == mode,
                  compact: compact,
                  activeScheme: activeScheme,
                  onTap: () =>
                      ref.read(themeModeProvider.notifier).setMode(mode),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        switch (mode) {
                          ThemeMode.system => shadcn.LucideIcons.monitor,
                          ThemeMode.light => shadcn.LucideIcons.sun,
                          ThemeMode.dark => shadcn.LucideIcons.moon,
                        },
                        size: compact ? AppIconSize.small : AppIconSize.compact,
                        color: themeMode == mode
                            ? tokens.text
                            : tokens.textMuted,
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      Text(
                        _localizedModeLabel(copy, mode),
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: themeMode == mode
                              ? tokens.text
                              : tokens.textMuted,
                          fontWeight: themeMode == mode
                              ? FontWeight.w600
                              : FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          SizedBox(height: sectionGap),
        ],
        _ConfiguratorLabel(
          label: isIndonesian ? 'Palet warna' : 'Color palette',
          value: palette.label,
        ),
        const SizedBox(height: AppSpacing.xs),
        if (horizontalPalettes)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < paletteChildren.length; i++) ...[
                  if (i > 0) const SizedBox(width: AppSpacing.xs),
                  paletteChildren[i],
                ],
              ],
            ),
          )
        else
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: paletteChildren,
          ),
        SizedBox(height: sectionGap),
        Wrap(
          spacing: compact ? AppSpacing.md : AppSpacing.xl,
          runSpacing: sectionGap,
          crossAxisAlignment: WrapCrossAlignment.start,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                _ConfiguratorLabel(
                  label: copy.settingsCornerRadius,
                  value: formatThemeRadiusLabel(radius),
                ),
                const SizedBox(height: AppSpacing.xs),
                Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  children: [
                    for (final value in appThemeRadiusChoices)
                      _ConfiguratorChipSurface(
                        key: ValueKey('appearance-radius-$value'),
                        semanticsLabel: copy.settingsCornerRadiusSemantics(
                          formatThemeRadiusLabel(value),
                        ),
                        selected: (radius - value).abs() < 0.001,
                        compact: compact,
                        activeScheme: activeScheme,
                        onTap: () => ref
                            .read(appThemeRadiusProvider.notifier)
                            .setRadius(value),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AppRadiusGlyph(
                              value: value,
                              selected: (radius - value).abs() < 0.001,
                              activeScheme: activeScheme,
                            ),
                            const SizedBox(width: AppSpacing.xs),
                            Text(
                              formatThemeRadiusLabel(value),
                              style: AppTypography.mono(
                                context,
                                fontSize: AppTypography.labelSize,
                                color: (radius - value).abs() < 0.001
                                    ? tokens.text
                                    : tokens.textMuted,
                                fontWeight: (radius - value).abs() < 0.001
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ],
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                _ConfiguratorLabel(
                  label: copy.settingsInterfaceScaling,
                  value: formatThemeScalingLabel(scaling),
                ),
                const SizedBox(height: AppSpacing.xs),
                Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  children: [
                    for (final value in appThemeScalingChoices)
                      _ConfiguratorChipSurface(
                        key: ValueKey('appearance-scaling-$value'),
                        semanticsLabel: copy.settingsInterfaceScalingSemantics(
                          formatThemeScalingLabel(value),
                        ),
                        selected: (scaling - value).abs() < 0.001,
                        compact: compact,
                        activeScheme: activeScheme,
                        onTap: () => ref
                            .read(appThemeScalingProvider.notifier)
                            .setScaling(value),
                        child: Text(
                          formatThemeScalingLabel(value),
                          style: AppTypography.mono(
                            context,
                            fontSize: AppTypography.labelSize,
                            color: (scaling - value).abs() < 0.001
                                ? tokens.text
                                : tokens.textMuted,
                            fontWeight: (scaling - value).abs() < 0.001
                                ? FontWeight.w600
                                : FontWeight.w500,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ],
        ),
        if (showScalingSlider) ...[
          const SizedBox(height: AppSpacing.sm),
          AppScalingSliderRow(
            value: scaling,
            activeScheme: activeScheme,
            compact: compact,
            onChanged: (next) =>
                ref.read(appThemeScalingProvider.notifier).setScaling(next),
          ),
        ],
        if (showCanvasPanelsOption) ...[
          SizedBox(height: sectionGap),
          _ConfiguratorLabel(
            label: copy.settingsCanvasPanels,
            value: keepPanelsMaximized
                ? copy.settingsCanvasPanelsMaximize
                : copy.settingsCanvasPanelsMinimize,
          ),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              _ConfiguratorChipSurface(
                key: const ValueKey('appearance-canvas-panels-minimize'),
                semanticsLabel: copy.settingsCanvasPanelsMinimize,
                selected: !keepPanelsMaximized,
                compact: compact,
                activeScheme: activeScheme,
                onTap: () => ref
                    .read(canvasPanelPreferencesProvider.notifier)
                    .setKeepBezelPanelsMaximized(false),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      shadcn.LucideIcons.minimize2,
                      size: compact ? AppIconSize.small : AppIconSize.compact,
                      color: !keepPanelsMaximized
                          ? tokens.text
                          : tokens.textMuted,
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Flexible(
                      child: Text(
                        copy.settingsCanvasPanelsMinimize,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: !keepPanelsMaximized
                              ? tokens.text
                              : tokens.textMuted,
                          fontWeight: !keepPanelsMaximized
                              ? FontWeight.w600
                              : FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              _ConfiguratorChipSurface(
                key: const ValueKey('appearance-canvas-panels-maximize'),
                semanticsLabel: copy.settingsCanvasPanelsMaximize,
                selected: keepPanelsMaximized,
                compact: compact,
                activeScheme: activeScheme,
                onTap: () => ref
                    .read(canvasPanelPreferencesProvider.notifier)
                    .setKeepBezelPanelsMaximized(true),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      shadcn.LucideIcons.maximize2,
                      size: compact ? AppIconSize.small : AppIconSize.compact,
                      color: keepPanelsMaximized
                          ? tokens.text
                          : tokens.textMuted,
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Flexible(
                      child: Text(
                        copy.settingsCanvasPanelsMaximize,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: keepPanelsMaximized
                              ? tokens.text
                              : tokens.textMuted,
                          fontWeight: keepPanelsMaximized
                              ? FontWeight.w600
                              : FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
        if (showPreview || showReset) ...[
          SizedBox(height: sectionGap),
          Divider(
            height: AppBorder.thin,
            thickness: AppBorder.thin,
            color: tokens.panelBorder,
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              if (showPreview)
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _PreviewSwatch(
                      color: activeScheme.primary,
                      label: copy.settingsPreviewPrimary,
                      radius: tokens.controlRadius * 0.5,
                    ),
                    _PreviewSwatch(
                      color: activeScheme.secondary,
                      label: copy.settingsPreviewSecondary,
                      radius: tokens.controlRadius * 0.5,
                    ),
                    _PreviewSwatch(
                      color: activeScheme.muted,
                      label: isIndonesian ? 'Redup' : 'Muted',
                      borderColor: tokens.panelBorder,
                      radius: tokens.controlRadius * 0.5,
                    ),
                    Text(
                      '${isIndonesian ? 'Radius' : 'Radius'} ${formatThemeRadiusLabel(radius)} · ${isIndonesian ? 'Skala' : 'Scaling'} ${formatThemeScalingLabel(scaling)}',
                      style: AppTypography.mono(
                        context,
                        color: tokens.textMuted,
                      ),
                    ),
                  ],
                ),
              if (showReset)
                TextButton.icon(
                  key: const ValueKey('appearance-reset-defaults'),
                  onPressed: isDefault
                      ? null
                      : () {
                          ref
                              .read(appColorThemeProvider.notifier)
                              .setPalette(AppColorTheme.slate);
                          ref
                              .read(themeModeProvider.notifier)
                              .setMode(ThemeMode.system);
                          ref
                              .read(appThemeRadiusProvider.notifier)
                              .setRadius(appDefaultThemeRadius);
                          ref
                              .read(appThemeScalingProvider.notifier)
                              .setScaling(appDefaultThemeScaling);
                          if (showCanvasPanelsOption) {
                            ref
                                .read(canvasPanelPreferencesProvider.notifier)
                                .setKeepBezelPanelsMaximized(true);
                          }
                        },
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.sm,
                      vertical: AppSpacing.xs,
                    ),
                    minimumSize: const Size(0, 30),
                  ),
                  icon: const Icon(
                    shadcn.LucideIcons.rotateCcw,
                    size: AppIconSize.small,
                  ),
                  label: Text(
                    isIndonesian ? 'Reset default' : 'Reset defaults',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: isDefault ? tokens.textMuted : tokens.text,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

/// Maps legacy [AppColorTheme] aliases onto their canonical shadcn palette.
AppColorTheme canonicalAppearancePalette(AppColorTheme palette) =>
    switch (palette) {
      AppColorTheme.blueprint => AppColorTheme.blue,
      AppColorTheme.dark ||
      AppColorTheme.light ||
      AppColorTheme.system ||
      AppColorTheme.midnight => AppColorTheme.slate,
      AppColorTheme.forest => AppColorTheme.green,
      AppColorTheme.indigo => AppColorTheme.violet,
      AppColorTheme.crimson => AppColorTheme.rose,
      _ => palette,
    };

String _localizedModeLabel(CreativeStudioLocalizations copy, ThemeMode mode) =>
    switch (mode) {
      ThemeMode.system => copy.settingsThemeModeSystem,
      ThemeMode.light => copy.settingsThemeModeLight,
      ThemeMode.dark => copy.settingsThemeModeDark,
    };

/// Precision 50% to 150% interface-scaling slider in 5% increments.
class AppScalingSliderRow extends StatelessWidget {
  final double value;
  final shadcn.ColorScheme activeScheme;
  final ValueChanged<double> onChanged;
  final bool compact;

  const AppScalingSliderRow({
    required this.value,
    required this.activeScheme,
    required this.onChanged,
    this.compact = false,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final copy = CreativeStudioLocalizations.of(context);
    final tokens = context.appTokens;
    final clamped = value
        .clamp(appMinThemeScaling, appMaxThemeScaling)
        .toDouble();
    final pctLabel = formatThemeScalingLabel(clamped);
    final atDefault = (clamped - appDefaultThemeScaling).abs() < 0.001;

    return LayoutBuilder(
      builder: (context, constraints) {
        final showEdgeLabels =
            constraints.maxWidth >= 300 &&
            MediaQuery.textScalerOf(context).scale(12) <= 15;
        return Row(
          children: [
            if (showEdgeLabels) ...[
              Text(
                '50%',
                style: AppTypography.mono(
                  context,
                  fontSize: AppTypography.compactMetadataSize,
                  color: tokens.textMuted,
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
            ],
            Expanded(
              child: Semantics(
                label: copy.settingsInterfaceScalingSemantics(pctLabel),
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    activeTrackColor: activeScheme.primary,
                    inactiveTrackColor: tokens.panelBorder,
                    thumbColor: activeScheme.primary,
                    overlayColor: activeScheme.primary.withValues(alpha: 0.14),
                    trackHeight: compact ? 3.0 : 4.0,
                    thumbShape: RoundSliderThumbShape(
                      enabledThumbRadius: compact ? 6.0 : 7.0,
                    ),
                  ),
                  child: Slider(
                    key: const ValueKey('appearance-scaling-slider'),
                    value: clamped,
                    min: appMinThemeScaling,
                    max: appMaxThemeScaling,
                    divisions: 20,
                    label: pctLabel,
                    onChanged: (next) =>
                        onChanged((next * 20).roundToDouble() / 20.0),
                  ),
                ),
              ),
            ),
            if (showEdgeLabels) ...[
              const SizedBox(width: AppSpacing.xs),
              Text(
                '150%',
                style: AppTypography.mono(
                  context,
                  fontSize: AppTypography.compactMetadataSize,
                  color: tokens.textMuted,
                ),
              ),
            ],
            const SizedBox(width: AppSpacing.xs),
            Container(
              constraints: const BoxConstraints(minWidth: 44),
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.xs,
                vertical: 2,
              ),
              decoration: BoxDecoration(
                color: atDefault ? tokens.panel : tokens.accentSoft,
                borderRadius: BorderRadius.circular(tokens.controlRadius * 0.6),
                border: Border.all(
                  color: atDefault ? tokens.panelBorder : activeScheme.ring,
                  width: AppBorder.thin,
                ),
              ),
              alignment: Alignment.center,
              child: Text(
                pctLabel,
                maxLines: 1,
                softWrap: false,
                style: AppTypography.mono(
                  context,
                  fontSize: AppTypography.compactMetadataSize,
                  color: tokens.text,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Miniature corner glyph communicating normalized corner-radius settings.
class AppRadiusGlyph extends StatelessWidget {
  final double value;
  final bool selected;
  final shadcn.ColorScheme activeScheme;

  const AppRadiusGlyph({
    required this.value,
    required this.selected,
    required this.activeScheme,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Container(
      width: 13,
      height: 13,
      decoration: BoxDecoration(
        color: selected
            ? activeScheme.primary.withValues(alpha: 0.16)
            : Colors.transparent,
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(value * 9),
          topRight: Radius.circular(value * 2.5),
          bottomLeft: Radius.circular(value * 2.5),
          bottomRight: Radius.circular(value * 2.5),
        ),
        border: Border.all(
          color: selected ? activeScheme.primary : tokens.textMuted,
          width: 1.4,
        ),
      ),
    );
  }
}

/// Dual-tone circular swatch showing primary, background, and accent colors.
class AppDualSchemeSwatch extends StatelessWidget {
  final shadcn.ColorScheme scheme;
  final double size;

  const AppDualSchemeSwatch({required this.scheme, this.size = 16, super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: scheme.border, width: AppBorder.thin),
      ),
      child: ClipOval(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: ColoredBox(
                color: scheme.primary,
                child: const SizedBox.expand(),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: ColoredBox(
                      color: scheme.background,
                      child: const SizedBox.expand(),
                    ),
                  ),
                  Expanded(
                    child: ColoredBox(
                      color: scheme.accent,
                      child: const SizedBox.expand(),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ConfiguratorLabel extends StatelessWidget {
  final String label;
  final String value;

  const _ConfiguratorLabel({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: tokens.textMuted,
              fontWeight: FontWeight.w600,
              letterSpacing: AppTypography.sectionHeaderTracking,
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Flexible(
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.mono(context, color: tokens.text),
          ),
        ),
      ],
    );
  }
}

class _ConfiguratorPaletteChip extends StatelessWidget {
  final AppColorTheme choice;
  final shadcn.ColorScheme scheme;
  final shadcn.ColorScheme activeScheme;
  final bool selected;
  final bool compact;
  final VoidCallback onTap;

  const _ConfiguratorPaletteChip({
    required this.choice,
    required this.scheme,
    required this.activeScheme,
    required this.selected,
    required this.compact,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return _ConfiguratorChipSurface(
      key: ValueKey('appearance-palette-${choice.name}'),
      semanticsLabel: choice.label,
      selected: selected,
      compact: compact,
      activeScheme: activeScheme,
      onTap: onTap,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppDualSchemeSwatch(scheme: scheme, size: compact ? 14 : 16),
          SizedBox(width: compact ? AppSpacing.xs + 2 : AppSpacing.sm),
          Text(
            choice.label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: selected ? tokens.text : tokens.textMuted,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            ),
          ),
          if (selected) ...[
            const SizedBox(width: AppSpacing.xs),
            Icon(
              shadcn.LucideIcons.check,
              size: compact ? AppIconSize.small : AppIconSize.compact,
              color: activeScheme.primary,
            ),
          ],
        ],
      ),
    );
  }
}

class _ConfiguratorChipSurface extends StatefulWidget {
  final String semanticsLabel;
  final bool selected;
  final bool compact;
  final shadcn.ColorScheme activeScheme;
  final VoidCallback onTap;
  final Widget child;

  const _ConfiguratorChipSurface({
    super.key,
    required this.semanticsLabel,
    required this.selected,
    required this.compact,
    required this.activeScheme,
    required this.onTap,
    required this.child,
  });

  @override
  State<_ConfiguratorChipSurface> createState() =>
      _ConfiguratorChipSurfaceState();
}

class _ConfiguratorChipSurfaceState extends State<_ConfiguratorChipSurface> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final radius = BorderRadius.circular(tokens.controlRadius);
    final bg = widget.selected
        ? tokens.accentSoft
        : _hovered
        ? tokens.accentSoft.withValues(alpha: 0.65)
        : tokens.panel;
    final borderColor = widget.selected
        ? widget.activeScheme.ring
        : _hovered
        ? tokens.textMuted.withValues(alpha: 0.45)
        : tokens.panelBorder;

    return Semantics(
      button: true,
      enabled: true,
      selected: widget.selected,
      label: widget.semanticsLabel,
      onTap: widget.onTap,
      excludeSemantics: true,
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        onShowHoverHighlight: (hovered) {
          if (_hovered != hovered) setState(() => _hovered = hovered);
        },
        onShowFocusHighlight: (focused) {
          if (_focused != focused) setState(() => _focused = focused);
        },
        shortcuts: const <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        },
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onTap();
              return null;
            },
          ),
          ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
            onInvoke: (_) {
              widget.onTap();
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: AppMotion.durationFor(context, AppMotion.hover),
            curve: AppMotion.smoothCurve,
            constraints: BoxConstraints(minHeight: widget.compact ? 30 : 38),
            padding: EdgeInsets.symmetric(
              horizontal: widget.compact ? AppSpacing.sm : AppSpacing.md,
              vertical: widget.compact ? AppSpacing.xs : AppSpacing.sm,
            ),
            foregroundDecoration: _focused
                ? BoxDecoration(
                    borderRadius: radius,
                    border: Border.all(
                      color: tokens.selection,
                      width: AppBorder.focus,
                    ),
                  )
                : null,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: radius,
              border: Border.all(
                color: borderColor,
                width: widget.selected ? 1.5 : AppBorder.thin,
              ),
            ),
            child: Center(widthFactor: 1, heightFactor: 1, child: widget.child),
          ),
        ),
      ),
    );
  }
}

class _PreviewSwatch extends StatelessWidget {
  final Color color;
  final String label;
  final double radius;
  final Color? borderColor;

  const _PreviewSwatch({
    required this.color,
    required this.label,
    required this.radius,
    this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 14,
          height: 14,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(
              color: borderColor ?? tokens.panelBorder,
              width: AppBorder.thin,
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.xs),
        Text(
          label,
          style: AppTypography.bodySmall(context, color: tokens.textMuted),
        ),
      ],
    );
  }
}
