import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:varian/app/responsive.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/theme_mode_provider.dart';
import 'package:varian/app/widgets/appearance_configurator.dart';
import 'package:varian/app/widgets/ui_primitives.dart';

import '../../../app/localization/app_localizations.dart';
import '../../canvas/state/canvas_panel_preferences_provider.dart';
import '../../export/video_export_worker.dart';
import '../../governance/state/accessibility_settings_provider.dart';
import '../../notes/domain/notes_settings.dart';
import '../../notes/state/notes_preferences_provider.dart';
import '../state/settings_controller.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  final String? section;
  final VoidCallback? onClose;

  const SettingsScreen({this.section, this.onClose, super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  String? _localSection;

  @override
  void initState() {
    super.initState();
    _localSection = widget.section?.trim().isEmpty == true
        ? null
        : widget.section;
  }

  @override
  void didUpdateWidget(covariant SettingsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.onClose == null && widget.section != oldWidget.section) {
      _localSection = widget.section?.trim().isEmpty == true
          ? null
          : widget.section;
    }
  }

  @override
  Widget build(BuildContext context) {
    final copy = CreativeStudioLocalizations.of(context);
    final selected = widget.onClose != null
        ? _localSection
        : (widget.section?.trim().isEmpty == true ? null : widget.section);
    final readiness = ref.watch(settingsReadinessProvider);
    final accessibilityReadiness = ref.watch(
      accessibilitySettingsReadyProvider,
    );
    return UiPageScaffold(
      title: Text(copy.settingsTitle),
      actions: [
        UiButton(
          onPressed: () {
            if (widget.onClose != null) {
              widget.onClose!();
            } else {
              context.go('/');
            }
          },
          variant: UiButtonVariant.ghost,
          child: Text(copy.close),
        ),
      ],
      child: readiness.when(
        loading: () => _SettingsReadinessState(
          icon: shadcn.LucideIcons.hourglass,
          title: copy.settingsLoading,
          message: copy.settingsReadinessDescription,
        ),
        error: (error, stackTrace) => _SettingsReadinessState(
          icon: shadcn.LucideIcons.settings,
          title: copy.settingsUnavailable,
          message: copy.settingsUnavailableDescription,
          action: UiButton(
            onPressed: () => ref.invalidate(settingsReadinessProvider),
            child: Text(copy.retry),
          ),
        ),
        data: (_) => accessibilityReadiness.when(
          loading: () => selected == 'accessibility'
              ? _SettingsReadinessState(
                  icon: shadcn.LucideIcons.hourglass,
                  title: copy.settingsLoading,
                  message: copy.settingsReadinessDescription,
                )
              : _settingsLayout(context, selected),
          error: (error, stackTrace) => selected == 'accessibility'
              ? _SettingsReadinessState(
                  icon: shadcn.LucideIcons.settings,
                  title: copy.settingsUnavailable,
                  message: copy.settingsUnavailableDescription,
                  action: UiButton(
                    onPressed: () =>
                        ref.invalidate(accessibilitySettingsReadyProvider),
                    child: Text(copy.retry),
                  ),
                )
              : _settingsLayout(context, selected),
          data: (_) => _settingsLayout(context, selected),
        ),
      ),
    );
  }

  Widget _settingsLayout(
    BuildContext context,
    String? selected,
  ) => LayoutBuilder(
    builder: (context, constraints) {
      final compact = constraints.maxWidth < AppBreakpoints.medium;
      final navigation = _SettingsNavigation(
        selected: selected,
        compact: compact,
        onSelected: (value) {
          if (widget.onClose != null) {
            setState(() => _localSection = value);
            return;
          }
          final route = value == null ? '/settings' : '/settings/$value';
          context.go(route);
        },
      );
      final content = AnimatedSwitcher(
        duration: AppMotion.durationFor(context, AppMotion.smooth),
        switchInCurve: AppMotion.smoothCurve,
        switchOutCurve: AppMotion.easeInCurve,
        child: KeyedSubtree(
          key: ValueKey(selected ?? 'overview'),
          child: _SettingsContent(section: selected),
        ),
      );
      final padding = AppResponsive.pagePadding(context);
      if (compact) {
        return AppScrollFade(
          child: ListView(
            padding: padding.copyWith(bottom: AppSpacing.xl),
            children: [
              navigation,
              const SizedBox(height: AppSpacing.md),
              content,
            ],
          ),
        );
      }
      return AppScrollFade(
        child: SingleChildScrollView(
          padding: padding.copyWith(bottom: AppSpacing.xl),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: AppBreakpoints.wide),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(width: AppLayoutGrid.railWidth, child: navigation),
                  const SizedBox(width: AppSpacing.xl),
                  Expanded(child: content),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _SettingsReadinessState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  const _SettingsReadinessState({
    required this.icon,
    required this.title,
    required this.message,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: UiSurface(
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        color: tokens.panel,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: tokens.panelBorder,
                          width: AppBorder.thin,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        icon,
                        size: AppControlSize.regular,
                        color: tokens.textMuted,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      message,
                      textAlign: TextAlign.center,
                      style: AppTypography.body(
                        context,
                        color: tokens.textMuted,
                      ),
                    ),
                    const AppDivider(
                      variant: AppDividerVariant.small,
                      alignment: Alignment.center,
                      padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
                    ),
                    ?action,
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SettingsNavigation extends StatelessWidget {
  final String? selected;
  final bool compact;
  final ValueChanged<String?> onSelected;

  const _SettingsNavigation({
    required this.selected,
    required this.compact,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final copy = CreativeStudioLocalizations.of(context);
    final sections = <(String?, String, IconData)>[
      (null, copy.settingsOverview, shadcn.LucideIcons.slidersHorizontal),
      ('appearance', copy.settingsAppearance, shadcn.LucideIcons.palette),
      (
        'accessibility',
        copy.settingsAccessibility,
        shadcn.LucideIcons.accessibility,
      ),
      ('notes', copy.settingsNotes, shadcn.LucideIcons.notebookPen),
      ('integrations', copy.settingsIntegrations, shadcn.LucideIcons.blocks),
    ];
    final tokens = context.appTokens;
    if (compact) {
      return UiSurface(
        color: Colors.transparent,
        bordered: false,
        padding: EdgeInsets.zero,
        child: SingleChildScrollView(
          key: const ValueKey('settings-compact-nav-strip'),
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (var i = 0; i < sections.length; i++) ...[
                if (i > 0) const SizedBox(width: AppSpacing.sm),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: sections[i].$1 == selected
                        ? Colors.transparent
                        : tokens.panelElevated,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    border: Border.all(
                      color: sections[i].$1 == selected
                          ? tokens.selection
                          : tokens.panelBorder,
                      width: AppBorder.thin,
                    ),
                  ),
                  child: AppInteractiveRow(
                    semanticsKey: ValueKey(
                      'settings-section-${sections[i].$1 ?? 'overview'}',
                    ),
                    semanticsLabel: sections[i].$2,
                    selected: sections[i].$1 == selected,
                    onTap: () => onSelected(sections[i].$1),
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: AppSpacing.sm,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          sections[i].$3,
                          size: AppIconSize.compact,
                          color: sections[i].$1 == selected
                              ? tokens.text
                              : tokens.textMuted,
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Text(
                          sections[i].$2,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: sections[i].$1 == selected
                                    ? tokens.text
                                    : tokens.textMuted,
                                fontWeight: sections[i].$1 == selected
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                              ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }
    final list = AppHoverListScope(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final item in sections)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.xxs),
              child: AppHoverListItem(
                itemId: item.$1 ?? 'overview',
                child: AppInteractiveRow(
                  semanticsKey: ValueKey(
                    'settings-section-${item.$1 ?? 'overview'}',
                  ),
                  semanticsLabel: item.$2,
                  selected: item.$1 == selected,
                  onTap: () => onSelected(item.$1),
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: AppSpacing.md,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        item.$3,
                        size: AppIconSize.regular,
                        color: item.$1 == selected
                            ? tokens.text
                            : tokens.textMuted,
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text(
                          item.$2,
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(
                                color: item.$1 == selected
                                    ? tokens.text
                                    : tokens.textMuted,
                                fontWeight: item.$1 == selected
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                              ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
    return UiSurface(
      color: Colors.transparent,
      bordered: false,
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: list,
    );
  }
}

class _SettingsContent extends ConsumerWidget {
  final String? section;

  const _SettingsContent({required this.section});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final copy = CreativeStudioLocalizations.of(context);
    if (section == 'accessibility') {
      return _AccessibilitySettingsPanel(copy: copy);
    }
    if (section == 'appearance') {
      return _AppearanceSettingsPanel(copy: copy);
    }
    if (section == 'integrations') {
      return _IntegrationsSettingsPanel(copy: copy);
    }
    if (section == 'notes') {
      return _NotesSettingsPanel(copy: copy);
    }
    return _SettingsOverviewPanel(copy: copy);
  }
}

class _SettingsOverviewPanel extends StatelessWidget {
  final CreativeStudioLocalizations copy;

  const _SettingsOverviewPanel({required this.copy});

  @override
  Widget build(BuildContext context) {
    return UiSurface(
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppPageHeader(
            title: copy.settingsOverview,
            subtitle: copy.settingsOverviewDescription,
          ),
          const AppDivider(
            padding: EdgeInsets.symmetric(vertical: AppSpacing.lg),
          ),
          _SettingsOverviewLink(
            id: 'appearance',
            icon: shadcn.LucideIcons.palette,
            title: copy.settingsAppearance,
            description: copy.settingsAppearanceDescription,
            onTap: () => context.go('/settings/appearance'),
          ),
          const AppDivider(
            padding: EdgeInsets.symmetric(vertical: AppSpacing.xs),
          ),
          _SettingsOverviewLink(
            id: 'accessibility',
            icon: shadcn.LucideIcons.accessibility,
            title: copy.settingsAccessibility,
            description: copy.settingsAccessibilityDescription,
            onTap: () => context.go('/settings/accessibility'),
          ),
          const AppDivider(
            padding: EdgeInsets.symmetric(vertical: AppSpacing.xs),
          ),
          _SettingsOverviewLink(
            id: 'notes',
            icon: shadcn.LucideIcons.notebookPen,
            title: copy.settingsNotes,
            description: copy.settingsNotesDescription,
            onTap: () => context.go('/settings/notes'),
          ),
          if (_isDesktopPlatform) ...[
            const AppDivider(
              padding: EdgeInsets.symmetric(vertical: AppSpacing.lg),
            ),
            const _DesktopVideoEncoderSection(),
          ],
        ],
      ),
    );
  }
}

bool get _isDesktopPlatform =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.macOS ||
        defaultTargetPlatform == TargetPlatform.linux);

class _DesktopVideoEncoderSection extends ConsumerStatefulWidget {
  const _DesktopVideoEncoderSection();

  @override
  ConsumerState<_DesktopVideoEncoderSection> createState() =>
      _DesktopVideoEncoderSectionState();
}

class _DesktopVideoEncoderSectionState
    extends ConsumerState<_DesktopVideoEncoderSection> {
  late final TextEditingController _pathController;
  VideoExportCapability? _probeResult;
  bool _probing = false;
  bool _dirty = false;

  @override
  void initState() {
    super.initState();
    final initialPath =
        ref.read(videoEncoderSettingsProvider).normalizedFfmpegExecutablePath ??
        '';
    _pathController = TextEditingController(text: initialPath);
  }

  @override
  void dispose() {
    _pathController.dispose();
    super.dispose();
  }

  Future<void> _savePath() async {
    final trimmed = _pathController.text.trim();
    await ref
        .read(videoEncoderSettingsProvider.notifier)
        .setFfmpegExecutablePath(trimmed.isEmpty ? null : trimmed);
    if (!mounted) return;
    setState(() {
      _dirty = false;
    });
  }

  Future<void> _testEncoder() async {
    if (_probing) return;
    await _savePath();
    if (!mounted) return;
    setState(() {
      _probing = true;
    });
    final configuredPath = _pathController.text.trim();
    final worker = ref.read(videoExportWorkerProvider);
    try {
      final result = await worker.probeCapability(
        configuredFfmpegPath: configuredPath.isEmpty ? null : configuredPath,
      );
      if (!mounted) return;
      setState(() {
        _probeResult = result;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _probeResult = VideoExportCapability(
          supportedFormats: const <VideoExportFormat>{},
          reason: 'Encoder check failed: $error',
          recommendedFallback: 'gif',
        );
      });
    } finally {
      if (mounted) {
        setState(() {
          _probing = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final persistedPath =
        ref
            .watch(videoEncoderSettingsProvider)
            .normalizedFfmpegExecutablePath ??
        '';
    if (!_dirty && _pathController.text != persistedPath) {
      _pathController.value = TextEditingValue(
        text: persistedPath,
        selection: TextSelection.collapsed(offset: persistedPath.length),
      );
    }

    final probe = _probeResult;
    final badgeLabel = _probing
        ? 'Testing...'
        : probe == null
        ? 'Auto-detect'
        : probe.isAvailable
        ? 'FFmpeg ready'
        : 'Unavailable';
    final badgeVariant = _probing
        ? UiBadgeVariant.info
        : probe == null
        ? UiBadgeVariant.outline
        : probe.isAvailable
        ? UiBadgeVariant.success
        : UiBadgeVariant.warning;

    return Column(
      key: const ValueKey('settings-desktop-ffmpeg-section'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          alignment: WrapAlignment.spaceBetween,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  shadcn.LucideIcons.film,
                  size: AppIconSize.regular,
                  color: tokens.textMuted,
                ),
                const SizedBox(width: AppSpacing.sm),
                Text(
                  'Video encoder (FFmpeg)',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: tokens.text,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            UiBadge(
              badgeLabel,
              key: const ValueKey('settings-ffmpeg-status-badge'),
              variant: badgeVariant,
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          'Optional FFmpeg executable path for MP4/WebM export. Leave empty to auto-detect on PATH, or export GIF / PNG ZIP when unavailable.',
          style: AppTypography.bodySmall(context, color: tokens.textMuted),
        ),
        const SizedBox(height: AppSpacing.md),
        UiTextField(
          key: const ValueKey('settings-ffmpeg-path-field'),
          controller: _pathController,
          label: 'FFmpeg executable path',
          hint: 'Auto-detect (ffmpeg on PATH)',
          clearable: true,
          textStyle: AppTypography.mono(
            context,
            fontSize: AppTypography.bodySmallSize,
            color: tokens.text,
          ),
          onChanged: (_) {
            if (!_dirty) {
              setState(() => _dirty = true);
            }
          },
          onSubmitted: (_) => _savePath(),
        ),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            UiButton(
              key: const ValueKey('settings-ffmpeg-save-button'),
              variant: UiButtonVariant.secondary,
              onPressed: _probing ? null : _savePath,
              child: const Text('Save path'),
            ),
            UiButton(
              key: const ValueKey('settings-ffmpeg-test-button'),
              variant: UiButtonVariant.primary,
              onPressed: _probing ? null : _testEncoder,
              prefix: Icon(
                shadcn.LucideIcons.activity,
                size: AppIconSize.compact,
              ),
              child: Text(_probing ? 'Testing encoder...' : 'Test encoder'),
            ),
          ],
        ),
        if (probe != null) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(
            probe.isAvailable
                ? '${probe.reason}${probe.resolvedExecutable != null ? ' (${probe.resolvedExecutable})' : ''}'
                : probe.reason,
            key: const ValueKey('settings-ffmpeg-status-message'),
            style: AppTypography.bodySmall(
              context,
              color: probe.isAvailable ? tokens.success : tokens.warning,
            ),
          ),
        ],
      ],
    );
  }
}

class _SettingsOverviewLink extends StatelessWidget {
  final String id;
  final IconData icon;
  final String title;
  final String description;
  final VoidCallback onTap;

  const _SettingsOverviewLink({
    required this.id,
    required this.icon,
    required this.title,
    required this.description,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    return AppInteractiveRow(
      semanticsKey: ValueKey('settings-overview-$id'),
      semanticsLabel: title,
      onTap: onTap,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.sm,
      ),
      child: Row(
        children: [
          Icon(icon, size: AppIconSize.regular, color: tokens.textMuted),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: tokens.text,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: AppSpacing.xxs),
                Text(
                  description,
                  style: AppTypography.body(context, color: tokens.textMuted),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          Icon(
            isRtl
                ? shadcn.LucideIcons.chevronLeft
                : shadcn.LucideIcons.chevronRight,
            size: AppIconSize.regular,
            color: tokens.textMuted,
          ),
        ],
      ),
    );
  }
}

AppColorTheme _canonicalColorTheme(AppColorTheme palette) => switch (palette) {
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

String _localizedThemeModeLabel(
  CreativeStudioLocalizations copy,
  ThemeMode mode,
) => switch (mode) {
  ThemeMode.system => copy.settingsThemeModeSystem,
  ThemeMode.light => copy.settingsThemeModeLight,
  ThemeMode.dark => copy.settingsThemeModeDark,
};

class _AppearanceSettingsPanel extends ConsumerWidget {
  final CreativeStudioLocalizations copy;

  const _AppearanceSettingsPanel({required this.copy});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = ref.watch(appColorThemeProvider);
    final themeMode = ref.watch(themeModeProvider);
    final radius = ref.watch(appThemeRadiusProvider);
    final scaling = ref.watch(appThemeScalingProvider);
    final keepPanelsMaximized = ref.watch(
      canvasPanelPreferencesProvider.select((p) => p.keepBezelPanelsMaximized),
    );
    final tokens = context.appTokens;
    final activeBrightness = switch (themeMode) {
      ThemeMode.dark => Brightness.dark,
      ThemeMode.light => Brightness.light,
      ThemeMode.system => Theme.of(context).brightness,
    };
    final activeScheme = shadcnColorSchemeFor(palette, activeBrightness);
    final canonicalPalette = _canonicalColorTheme(palette);

    return UiSurface(
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppPageHeader(
            title: copy.settingsAppearance,
            subtitle: copy.settingsAppearanceDescription,
          ),
          const AppDivider(
            padding: EdgeInsets.symmetric(vertical: AppSpacing.lg),
          ),
          _AppearanceSectionHeading(
            title: copy.settingsThemeMode,
            subtitle: copy.settingsThemeModeDescription,
          ),
          const SizedBox(height: AppSpacing.md),
          _AppearanceSegmentedControl<ThemeMode>(
            selected: themeMode,
            activeScheme: activeScheme,
            onChanged: (mode) =>
                ref.read(themeModeProvider.notifier).setMode(mode),
            options: [
              for (final mode in ThemeMode.values)
                (
                  value: mode,
                  key: ValueKey('settings-theme-mode-${mode.name}'),
                  label: _localizedThemeModeLabel(copy, mode),
                  icon: switch (mode) {
                    ThemeMode.system => shadcn.LucideIcons.monitor,
                    ThemeMode.light => shadcn.LucideIcons.sun,
                    ThemeMode.dark => shadcn.LucideIcons.moon,
                  },
                ),
            ],
          ),
          const AppDivider(
            padding: EdgeInsets.symmetric(vertical: AppSpacing.lg),
          ),
          _AppearanceSectionHeading(
            title: copy.settingsColorScheme,
            subtitle: copy.settingsColorSchemeDescription,
            trailing: Container(
              key: const ValueKey('settings-active-palette-readout'),
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.sm,
                vertical: AppSpacing.xs,
              ),
              decoration: BoxDecoration(
                color: tokens.panel,
                borderRadius: BorderRadius.circular(AppRadius.pill),
                border: Border.all(
                  color: tokens.panelBorder,
                  width: AppBorder.thin,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _DualSchemeSwatch(scheme: activeScheme, size: 16),
                  const SizedBox(width: AppSpacing.sm),
                  Text(
                    palette.label,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: tokens.text,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              for (final choice in appColorThemeChoices)
                _ColorSchemeChip(
                  choice: choice,
                  scheme: shadcnColorSchemeFor(choice, activeBrightness),
                  activeScheme: activeScheme,
                  selected: choice == canonicalPalette,
                  onTap: () => ref
                      .read(appColorThemeProvider.notifier)
                      .setPalette(choice),
                ),
            ],
          ),
          const AppDivider(
            padding: EdgeInsets.symmetric(vertical: AppSpacing.lg),
          ),
          _AppearanceSectionHeading(
            title: copy.settingsCornerRadius,
            subtitle: copy.settingsCornerRadiusDescription,
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              for (final value in appThemeRadiusChoices)
                _RadiusChoiceButton(
                  copy: copy,
                  value: value,
                  selected: (radius - value).abs() < 0.001,
                  activeScheme: activeScheme,
                  onTap: () => ref
                      .read(appThemeRadiusProvider.notifier)
                      .setRadius(value),
                ),
            ],
          ),
          const AppDivider(
            padding: EdgeInsets.symmetric(vertical: AppSpacing.lg),
          ),
          _AppearanceSectionHeading(
            title: copy.settingsInterfaceScaling,
            subtitle: copy.settingsInterfaceScalingDescription,
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              for (final value in appThemeScalingChoices)
                _ScalingChoiceButton(
                  copy: copy,
                  value: value,
                  selected: (scaling - value).abs() < 0.001,
                  activeScheme: activeScheme,
                  onTap: () => ref
                      .read(appThemeScalingProvider.notifier)
                      .setScaling(value),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          AppScalingSliderRow(
            value: scaling,
            activeScheme: activeScheme,
            onChanged: (next) =>
                ref.read(appThemeScalingProvider.notifier).setScaling(next),
          ),
          const AppDivider(
            padding: EdgeInsets.symmetric(vertical: AppSpacing.lg),
          ),
          _AppearanceSectionHeading(
            title: copy.settingsCanvasPanels,
            subtitle: copy.settingsCanvasPanelsDescription,
          ),
          const SizedBox(height: AppSpacing.md),
          _AppearanceSegmentedControl<bool>(
            selected: keepPanelsMaximized,
            activeScheme: activeScheme,
            onChanged: (maximize) => ref
                .read(canvasPanelPreferencesProvider.notifier)
                .setKeepBezelPanelsMaximized(maximize),
            options: [
              (
                value: false,
                key: const ValueKey('settings-canvas-panels-minimize'),
                label: copy.settingsCanvasPanelsMinimize,
                icon: shadcn.LucideIcons.minimize2,
              ),
              (
                value: true,
                key: const ValueKey('settings-canvas-panels-maximize'),
                label: copy.settingsCanvasPanelsMaximize,
                icon: shadcn.LucideIcons.maximize2,
              ),
            ],
          ),
          const AppDivider(
            padding: EdgeInsets.symmetric(vertical: AppSpacing.lg),
          ),
          _AppearanceSectionHeading(
            title: copy.settingsLivePreview,
            subtitle: copy.settingsLivePreviewDescription,
          ),
          const SizedBox(height: AppSpacing.md),
          _AppearancePreviewStrip(
            copy: copy,
            palette: palette,
            themeMode: themeMode,
            scheme: activeScheme,
            radius: radius,
            scaling: scaling,
          ),
        ],
      ),
    );
  }
}

class _AppearanceSectionHeading extends StatelessWidget {
  final String title;
  final String subtitle;
  final Widget? trailing;

  const _AppearanceSectionHeading({
    required this.title,
    required this.subtitle,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final textBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: tokens.text,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: AppSpacing.xxs),
        Text(
          subtitle,
          style: AppTypography.bodySmall(context, color: tokens.textMuted),
        ),
      ],
    );
    if (trailing == null) return textBlock;
    return SizedBox(
      width: double.infinity,
      child: Wrap(
        spacing: AppSpacing.md,
        runSpacing: AppSpacing.sm,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [textBlock, trailing!],
      ),
    );
  }
}

class _AppearanceChoiceSurface extends StatefulWidget {
  final Key controlKey;
  final String semanticsLabel;
  final bool selected;
  final VoidCallback onTap;
  final Color backgroundColor;
  final Color? hoverBackgroundColor;
  final Color borderColor;
  final double borderWidth;
  final double minWidth;
  final Widget child;

  const _AppearanceChoiceSurface({
    required this.controlKey,
    required this.semanticsLabel,
    required this.selected,
    required this.onTap,
    required this.backgroundColor,
    required this.borderColor,
    required this.child,
    this.hoverBackgroundColor,
    this.borderWidth = AppBorder.thin,
    this.minWidth = 0,
  });

  @override
  State<_AppearanceChoiceSurface> createState() =>
      _AppearanceChoiceSurfaceState();
}

class _AppearanceChoiceSurfaceState extends State<_AppearanceChoiceSurface> {
  bool _hovered = false;
  bool _focused = false;

  void _activate() => widget.onTap();

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final duration = AppMotion.durationFor(context, AppMotion.hover);
    final radius = BorderRadius.circular(tokens.controlRadius);
    final resolvedBackground = !widget.selected && _hovered
        ? (widget.hoverBackgroundColor ?? tokens.accentSoft)
        : widget.backgroundColor;

    return Semantics(
      key: widget.controlKey,
      button: true,
      enabled: true,
      selected: widget.selected,
      label: widget.semanticsLabel,
      onTap: _activate,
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
            onInvoke: (intent) {
              _activate();
              return null;
            },
          ),
          ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
            onInvoke: (intent) {
              _activate();
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _activate,
          child: AnimatedContainer(
            duration: duration,
            curve: AppMotion.smoothCurve,
            constraints: BoxConstraints(
              minHeight: AppControlSize.minimumHitTarget,
              minWidth: widget.minWidth,
            ),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.sm,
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
              color: resolvedBackground,
              borderRadius: radius,
              border: Border.all(
                color: widget.borderColor,
                width: widget.borderWidth,
              ),
            ),
            child: Center(widthFactor: 1, heightFactor: 1, child: widget.child),
          ),
        ),
      ),
    );
  }
}

class _AppearanceSegmentedControl<T> extends StatelessWidget {
  final T selected;
  final shadcn.ColorScheme activeScheme;
  final ValueChanged<T> onChanged;
  final List<({T value, Key key, String label, IconData icon})> options;

  const _AppearanceSegmentedControl({
    required this.selected,
    required this.activeScheme,
    required this.onChanged,
    required this.options,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return LayoutBuilder(
      builder: (context, constraints) {
        final scaledText = MediaQuery.textScalerOf(context).scale(14);
        final useRow = constraints.maxWidth >= 320 && scaledText <= 18;
        final controlRadius = tokens.controlRadius;
        return Container(
          padding: const EdgeInsets.all(AppSpacing.xs),
          decoration: BoxDecoration(
            color: tokens.panel,
            borderRadius: BorderRadius.circular(controlRadius + 2),
            border: Border.all(
              color: tokens.panelBorder,
              width: AppBorder.thin,
            ),
          ),
          child: useRow
              ? Row(
                  children: [
                    for (var i = 0; i < options.length; i++) ...[
                      if (i > 0) const SizedBox(width: AppSpacing.xs),
                      Expanded(
                        child: _AppearanceSegmentPill(
                          controlKey: options[i].key,
                          label: options[i].label,
                          icon: options[i].icon,
                          selected: options[i].value == selected,
                          activeScheme: activeScheme,
                          onTap: () => onChanged(options[i].value),
                        ),
                      ),
                    ],
                  ],
                )
              : Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  children: [
                    for (final option in options)
                      _AppearanceSegmentPill(
                        controlKey: option.key,
                        label: option.label,
                        icon: option.icon,
                        selected: option.value == selected,
                        activeScheme: activeScheme,
                        onTap: () => onChanged(option.value),
                      ),
                  ],
                ),
        );
      },
    );
  }
}

class _AppearanceSegmentPill extends StatelessWidget {
  final Key controlKey;
  final String label;
  final IconData icon;
  final bool selected;
  final shadcn.ColorScheme activeScheme;
  final VoidCallback onTap;

  const _AppearanceSegmentPill({
    required this.controlKey,
    required this.label,
    required this.icon,
    required this.selected,
    required this.activeScheme,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return _AppearanceChoiceSurface(
      controlKey: controlKey,
      semanticsLabel: label,
      selected: selected,
      onTap: onTap,
      backgroundColor: selected ? tokens.panelElevated : Colors.transparent,
      hoverBackgroundColor: tokens.panelElevated.withValues(alpha: 0.65),
      borderColor: selected ? activeScheme.ring : Colors.transparent,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            icon,
            size: AppIconSize.compact,
            color: selected ? tokens.text : tokens.textMuted,
          ),
          const SizedBox(width: AppSpacing.sm),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: selected ? tokens.text : tokens.textMuted,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DualSchemeSwatch extends StatelessWidget {
  final shadcn.ColorScheme scheme;
  final double size;

  const _DualSchemeSwatch({required this.scheme, this.size = 20});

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

class _ColorSchemeChip extends StatelessWidget {
  final AppColorTheme choice;
  final shadcn.ColorScheme scheme;
  final shadcn.ColorScheme activeScheme;
  final bool selected;
  final VoidCallback onTap;

  const _ColorSchemeChip({
    required this.choice,
    required this.scheme,
    required this.activeScheme,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return _AppearanceChoiceSurface(
      controlKey: ValueKey('settings-color-scheme-${choice.name}'),
      semanticsLabel: choice.label,
      selected: selected,
      onTap: onTap,
      minWidth: 108,
      backgroundColor: selected ? tokens.accentSoft : tokens.panel,
      borderColor: selected ? activeScheme.ring : tokens.panelBorder,
      borderWidth: selected ? 1.5 : AppBorder.thin,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _DualSchemeSwatch(scheme: scheme, size: 18),
          const SizedBox(width: AppSpacing.sm),
          Text(
            choice.label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: selected ? tokens.text : tokens.textMuted,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            ),
          ),
          if (selected) ...[
            const SizedBox(width: AppSpacing.sm),
            Icon(
              shadcn.LucideIcons.check,
              size: AppIconSize.compact,
              color: activeScheme.primary,
            ),
          ],
        ],
      ),
    );
  }
}

class _RadiusChoiceButton extends StatelessWidget {
  final CreativeStudioLocalizations copy;
  final double value;
  final bool selected;
  final shadcn.ColorScheme activeScheme;
  final VoidCallback onTap;

  const _RadiusChoiceButton({
    required this.copy,
    required this.value,
    required this.selected,
    required this.activeScheme,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final label = value == value.roundToDouble()
        ? value.toStringAsFixed(1)
        : value.toString();
    return _AppearanceChoiceSurface(
      controlKey: ValueKey('settings-radius-$value'),
      semanticsLabel: copy.settingsCornerRadiusSemantics(label),
      selected: selected,
      onTap: onTap,
      backgroundColor: selected ? tokens.accentSoft : tokens.panel,
      borderColor: selected ? activeScheme.ring : tokens.panelBorder,
      borderWidth: selected ? 1.5 : AppBorder.thin,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 14,
            height: 14,
            decoration: BoxDecoration(
              color: selected
                  ? activeScheme.primary.withValues(alpha: 0.16)
                  : Colors.transparent,
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(value * 10),
                topRight: Radius.circular(value * 3),
                bottomLeft: Radius.circular(value * 3),
                bottomRight: Radius.circular(value * 3),
              ),
              border: Border.all(
                color: selected ? activeScheme.primary : tokens.textMuted,
                width: 1.5,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Text(
            label,
            style: AppTypography.mono(
              context,
              fontSize: AppTypography.labelSize,
              color: selected ? tokens.text : tokens.textMuted,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _ScalingChoiceButton extends StatelessWidget {
  final CreativeStudioLocalizations copy;
  final double value;
  final bool selected;
  final shadcn.ColorScheme activeScheme;
  final VoidCallback onTap;

  const _ScalingChoiceButton({
    required this.copy,
    required this.value,
    required this.selected,
    required this.activeScheme,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final label = '${(value * 100).round()}%';
    return _AppearanceChoiceSurface(
      controlKey: ValueKey('settings-scaling-$value'),
      semanticsLabel: copy.settingsInterfaceScalingSemantics(label),
      selected: selected,
      onTap: onTap,
      minWidth: 72,
      backgroundColor: selected ? tokens.accentSoft : tokens.panel,
      borderColor: selected ? activeScheme.ring : tokens.panelBorder,
      borderWidth: selected ? 1.5 : AppBorder.thin,
      child: Text(
        label,
        style: AppTypography.mono(
          context,
          fontSize: AppTypography.labelSize,
          color: selected ? tokens.text : tokens.textMuted,
          fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
        ),
      ),
    );
  }
}

class _AppearancePreviewStrip extends StatelessWidget {
  final CreativeStudioLocalizations copy;
  final AppColorTheme palette;
  final ThemeMode themeMode;
  final shadcn.ColorScheme scheme;
  final double radius;
  final double scaling;

  const _AppearancePreviewStrip({
    required this.copy,
    required this.palette,
    required this.themeMode,
    required this.scheme,
    required this.radius,
    required this.scaling,
  });

  @override
  Widget build(BuildContext context) {
    final outerRadius = BorderRadius.circular(12 * radius);
    final controlRadius = BorderRadius.circular(8 * radius);
    final badgeRadius = BorderRadius.circular(6 * radius);
    final baseFontSize = 12 * scaling;
    final padH = 12 * scaling;
    final padV = 7 * scaling;
    final radiusLabel = radius == radius.roundToDouble()
        ? radius.toStringAsFixed(1)
        : radius.toString();

    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(12 * scaling),
      decoration: BoxDecoration(
        color: scheme.background,
        borderRadius: outerRadius,
        border: Border.all(color: scheme.border, width: AppBorder.thin),
      ),
      child: Wrap(
        spacing: AppSpacing.md,
        runSpacing: AppSpacing.sm,
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.spaceBetween,
        children: [
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: EdgeInsets.symmetric(horizontal: padH, vertical: padV),
                decoration: BoxDecoration(
                  color: scheme.primary,
                  borderRadius: controlRadius,
                ),
                child: Text(
                  copy.settingsPreviewPrimary,
                  style: TextStyle(
                    fontFamily: AppTypography.primaryFamily,
                    fontFamilyFallback: AppTypography.primaryFallback,
                    fontSize: baseFontSize,
                    fontWeight: FontWeight.w600,
                    color: scheme.primaryForeground,
                  ),
                ),
              ),
              Container(
                padding: EdgeInsets.symmetric(
                  horizontal: 10 * scaling,
                  vertical: 5 * scaling,
                ),
                decoration: BoxDecoration(
                  color: scheme.secondary,
                  borderRadius: badgeRadius,
                  border: Border.all(
                    color: scheme.border,
                    width: AppBorder.thin,
                  ),
                ),
                child: Text(
                  copy.settingsPreviewSecondary,
                  style: TextStyle(
                    fontFamily: AppTypography.primaryFamily,
                    fontFamilyFallback: AppTypography.primaryFallback,
                    fontSize: baseFontSize,
                    fontWeight: FontWeight.w500,
                    color: scheme.secondaryForeground,
                  ),
                ),
              ),
              Container(
                padding: EdgeInsets.symmetric(
                  horizontal: 10 * scaling,
                  vertical: 5 * scaling,
                ),
                decoration: BoxDecoration(
                  color: scheme.muted,
                  borderRadius: badgeRadius,
                  border: Border.all(
                    color: scheme.border,
                    width: AppBorder.thin,
                  ),
                ),
                child: Text(
                  copy.settingsPreviewMutedSurface,
                  style: TextStyle(
                    fontFamily: AppTypography.primaryFamily,
                    fontFamilyFallback: AppTypography.primaryFallback,
                    fontSize: baseFontSize,
                    fontWeight: FontWeight.w500,
                    color: scheme.mutedForeground,
                  ),
                ),
              ),
            ],
          ),
          Text(
            '${palette.label} · ${_localizedThemeModeLabel(copy, themeMode)} · r $radiusLabel · ${(scaling * 100).round()}%',
            style: AppTypography.mono(
              context,
              fontSize: AppTypography.compactMetadataSize * scaling,
              color: scheme.mutedForeground,
            ),
          ),
        ],
      ),
    );
  }
}

class _IntegrationsSettingsPanel extends StatelessWidget {
  final CreativeStudioLocalizations copy;

  const _IntegrationsSettingsPanel({required this.copy});

  @override
  Widget build(BuildContext context) {
    return UiSurface(
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppPageHeader(title: copy.settingsIntegrations),
          const AppDivider(
            padding: EdgeInsets.symmetric(vertical: AppSpacing.lg),
          ),
          UiEmptyState(
            icon: shadcn.LucideIcons.blocks,
            title: copy.settingsIntegrationsEmptyTitle,
            message: copy.settingsIntegrationsEmptyDescription,
          ),
        ],
      ),
    );
  }
}

class _AccessibilitySettingsPanel extends ConsumerWidget {
  final CreativeStudioLocalizations copy;

  const _AccessibilitySettingsPanel({required this.copy});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(accessibilitySettingsProvider);
    final notifier = ref.read(accessibilitySettingsProvider.notifier);
    return UiSurface(
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppPageHeader(
            title: copy.settingsAccessibility,
            subtitle: copy.settingsAccessibilityDescription,
          ),
          const AppDivider(
            padding: EdgeInsets.symmetric(vertical: AppSpacing.lg),
          ),
          UiSwitch(
            label: Text(copy.settingsReducedMotion),
            value: settings.reducedMotion,
            onChange: (value) =>
                notifier.update(settings.copyWith(reducedMotion: value)),
          ),
          const AppDivider(
            padding: EdgeInsets.symmetric(vertical: AppSpacing.xs),
          ),
          UiSwitch(
            label: Text(copy.settingsHighContrast),
            value: settings.highContrast,
            onChange: (value) =>
                notifier.update(settings.copyWith(highContrast: value)),
          ),
          const AppDivider(
            padding: EdgeInsets.symmetric(vertical: AppSpacing.xs),
          ),
          UiSwitch(
            label: Text(copy.settingsKeyboardOnly),
            value: settings.keyboardOnly,
            onChange: (value) =>
                notifier.update(settings.copyWith(keyboardOnly: value)),
          ),
          const AppDivider(
            padding: EdgeInsets.symmetric(vertical: AppSpacing.xs),
          ),
          UiSwitch(
            label: Text(copy.settingsAlwaysShowFocus),
            value: settings.alwaysShowFocus,
            onChange: (value) =>
                notifier.update(settings.copyWith(alwaysShowFocus: value)),
          ),
          const AppDivider(
            padding: EdgeInsets.symmetric(vertical: AppSpacing.xs),
          ),
          UiSwitch(
            label: Text(copy.settingsForceRtl),
            value: settings.forceRtl,
            onChange: (value) =>
                notifier.update(settings.copyWith(forceRtl: value)),
          ),
          const AppDivider(
            padding: EdgeInsets.symmetric(vertical: AppSpacing.xs),
          ),
          UiSwitch(
            label: Text(copy.settingsLargerText),
            value: settings.largerText,
            onChange: (value) => notifier.update(
              settings.copyWith(
                largerText: value,
                textScaleFactor: value ? 1.2 : 1.0,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

int _notesDefaultViewModeIndex(NotesDefaultViewMode mode) =>
    NotesDefaultViewMode.values.indexOf(mode);

class _NotesSettingsPanel extends ConsumerWidget {
  final CreativeStudioLocalizations copy;

  const _NotesSettingsPanel({required this.copy});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(notesSettingsProvider);
    final notifier = ref.read(notesSettingsProvider.notifier);
    const viewModes = NotesDefaultViewMode.values;
    return UiSurface(
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppPageHeader(
            title: copy.settingsNotes,
            subtitle: copy.settingsNotesDescription,
          ),
          const AppDivider(
            padding: EdgeInsets.symmetric(vertical: AppSpacing.lg),
          ),
          _NotesSettingsSectionHeading(
            title: copy.settingsDefaultViewMode,
            subtitle: copy.settingsDefaultViewModeDescription,
          ),
          const SizedBox(height: AppSpacing.md),
          UiTabs(
            key: const ValueKey('notes-settings-default-view-mode'),
            index: _notesDefaultViewModeIndex(settings.defaultViewMode),
            onChanged: (index) => notifier.update(
              settings.copyWith(defaultViewMode: viewModes[index]),
            ),
            tabs: [
              for (final mode in viewModes)
                UiTabEntry(
                  label: Text(_notesViewModeLabel(copy, mode)),
                  child: const SizedBox.shrink(),
                ),
            ],
          ),
          const AppDivider(
            padding: EdgeInsets.symmetric(vertical: AppSpacing.lg),
          ),
          UiSwitch(
            key: const ValueKey('notes-settings-left-sidebar'),
            label: Text(copy.settingsStartWithLeftSidebar),
            description: Text(copy.settingsStartWithLeftSidebarDescription),
            value: settings.startWithLeftSidebarOpen,
            onChange: (value) => notifier.update(
              settings.copyWith(startWithLeftSidebarOpen: value),
            ),
          ),
          const AppDivider(
            padding: EdgeInsets.symmetric(vertical: AppSpacing.xs),
          ),
          UiSwitch(
            key: const ValueKey('notes-settings-right-sidebar'),
            label: Text(copy.settingsStartWithRightSidebar),
            description: Text(copy.settingsStartWithRightSidebarDescription),
            value: settings.startWithRightSidebarOpen,
            onChange: (value) => notifier.update(
              settings.copyWith(startWithRightSidebarOpen: value),
            ),
          ),
          const AppDivider(
            padding: EdgeInsets.symmetric(vertical: AppSpacing.xs),
          ),
          UiSwitch(
            key: const ValueKey('notes-settings-sort-alphabetical'),
            label: Text(copy.settingsSortAlphabeticalByDefault),
            description: Text(
              copy.settingsSortAlphabeticalByDefaultDescription,
            ),
            value: settings.sortAlphabeticalByDefault,
            onChange: (value) => notifier.update(
              settings.copyWith(sortAlphabeticalByDefault: value),
            ),
          ),
          const AppDivider(
            padding: EdgeInsets.symmetric(vertical: AppSpacing.lg),
          ),
          _NotesSettingsSectionHeading(title: copy.settingsNotesQuickLinks),
          const SizedBox(height: AppSpacing.md),
          _SettingsOverviewLink(
            id: 'notes-vault',
            icon: shadcn.LucideIcons.notebookPen,
            title: copy.settingsNotesVault,
            description: copy.settingsNotesVaultDescription,
            onTap: () => context.go('/notes'),
          ),
          const AppDivider(
            padding: EdgeInsets.symmetric(vertical: AppSpacing.xs),
          ),
          _SettingsOverviewLink(
            id: 'notes-canvas',
            icon: shadcn.LucideIcons.layoutGrid,
            title: copy.settingsNotesCanvas,
            description: copy.settingsNotesCanvasDescription,
            onTap: () => context.go('/notes/canvas'),
          ),
          const AppDivider(
            padding: EdgeInsets.symmetric(vertical: AppSpacing.xs),
          ),
          _SettingsOverviewLink(
            id: 'templates',
            icon: shadcn.LucideIcons.layoutTemplate,
            title: copy.settingsNotesTemplates,
            description: copy.settingsNotesTemplatesDescription,
            onTap: () => context.go('/notes/templates'),
          ),
          const AppDivider(
            padding: EdgeInsets.symmetric(vertical: AppSpacing.xs),
          ),
          _SettingsOverviewLink(
            id: 'graph',
            icon: shadcn.LucideIcons.waypoints,
            title: copy.settingsNotesGraph,
            description: copy.settingsNotesGraphDescription,
            onTap: () => context.go('/notes/graph'),
          ),
          const AppDivider(
            padding: EdgeInsets.symmetric(vertical: AppSpacing.xs),
          ),
          _SettingsOverviewLink(
            id: 'trash',
            icon: shadcn.LucideIcons.trash2,
            title: copy.settingsNotesTrash,
            description: copy.settingsNotesTrashDescription,
            onTap: () => context.go('/notes/trash'),
          ),
        ],
      ),
    );
  }
}

class _NotesSettingsSectionHeading extends StatelessWidget {
  final String title;
  final String? subtitle;

  const _NotesSettingsSectionHeading({required this.title, this.subtitle});

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: tokens.text,
            fontWeight: FontWeight.w600,
          ),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: AppSpacing.xxs),
          Text(
            subtitle!,
            style: AppTypography.bodySmall(context, color: tokens.textMuted),
          ),
        ],
      ],
    );
  }
}

String _notesViewModeLabel(
  CreativeStudioLocalizations copy,
  NotesDefaultViewMode mode,
) => switch (mode) {
  NotesDefaultViewMode.docs => 'Docs',
  NotesDefaultViewMode.editing => copy.settingsViewModeEditing,
  NotesDefaultViewMode.reading => copy.settingsViewModeReading,
  NotesDefaultViewMode.split => copy.settingsViewModeSplit,
};
