import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;

import 'package:varian/app/localization/app_localizations.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/theme_mode_provider.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/app/widgets/varian_logo.dart';
import 'package:varian/domain/models/connector_edge.dart';
import 'package:varian/domain/models/document.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/viewport.dart' as canvas_model;
import 'package:varian/features/auth/state/auth_provider.dart';
import 'package:varian/features/canvas/domain/canvas_navigation.dart';
import 'package:varian/features/canvas/presentation/canvas_screen.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_services.dart';

/// Landing surface for `/plus` and the `plus.*` host.
///
/// The main domain root opens the canvas directly, Excalidraw style. This
/// surface is the persuasion counterpart: the first viewport is the real
/// collaborative canvas editor with the product offer set into its chrome,
/// a floating top bar carries the brand, the one-line offer, and the
/// primary action, while a bottom dock exposes the same live appearance
/// configuration (palette, corner radius, scaling) that Settings offers.
/// Starting hands the visitor over to the complete workspace canvas at `/`.
class LandingScreen extends ConsumerStatefulWidget {
  const LandingScreen({super.key});

  @override
  ConsumerState<LandingScreen> createState() => _LandingScreenState();
}

class _LandingScreenState extends ConsumerState<LandingScreen> {
  bool _configureOpen = true;

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authUserProvider).asData?.value;
    final signedIn = isSignedInUser(user);
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < 840;

    return Scaffold(
      key: const ValueKey('landing-surface'),
      backgroundColor: context.appTokens.canvas,
      body: Stack(
        children: [
          Positioned.fill(
            child: CanvasScreen(
              key: const ValueKey('landing-live-canvas'),
              projectId: 'landing-live-canvas',
              projectName: 'Untitled Project',
              initialDocument: _landingDocument(context),
              services: CanvasEditorServices.root.copyWith(
                enableCloudSync: false,
                enableCollaboration: false,
                stackPanelsOnCompact: true,
              ),
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.lg,
                  AppSpacing.lg,
                  0,
                ),
                child: AppStaggeredEntrance(
                  index: 0,
                  child: _buildTopBar(context, compact: compact),
                ),
              ),
            ),
          ),
          // Reserve the lower-right corner for the canvas's own minimap HUD
          // so the landing dock never renders underneath it.
          Positioned(
            left: 0,
            right: compact ? 0 : 304,
            bottom: 0,
            child: SafeArea(
              top: false,
              child: Padding(
                // On compact widths the canvas minimap collapses to a bar in
                // the lower-right corner; raise the dock clear of it.
                padding: EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.lg,
                  AppSpacing.lg,
                  compact ? AppSpacing.lg + 76 : AppSpacing.lg,
                ),
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: AppStaggeredEntrance(
                    index: 2,
                    child: compact
                        ? Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _buildConfigurePanel(context),
                              const SizedBox(height: AppSpacing.sm),
                              _buildHintBar(context),
                            ],
                          )
                        : ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 560),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _buildConfigurePanel(context),
                                const SizedBox(height: AppSpacing.sm),
                                _buildHintBar(context),
                              ],
                            ),
                          ),
                  ),
                ),
              ),
            ),
          ),
          if (signedIn)
            Positioned(
              right: AppSpacing.lg,
              bottom: 128,
              child: AppStaggeredEntrance(
                index: 3,
                child: _buildReturnBar(context),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildTopBar(BuildContext context, {required bool compact}) {
    final tokens = context.appTokens;
    final copy = CreativeStudioLocalizations.of(context);
    final isIndonesian = copy.isIndonesian;
    final user = ref.watch(authUserProvider).asData?.value;
    final signedIn = isSignedInUser(user);

    final brand = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const VarianBrandMark(size: 26),
        const SizedBox(width: AppSpacing.sm),
        Flexible(
          child: Text(
            'VARIAN',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall!.copyWith(
              color: tokens.text,
              fontWeight: FontWeight.w700,
              letterSpacing: AppTypography.brandWordmarkTracking,
            ),
          ),
        ),
      ],
    );

    final actions = Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      alignment: WrapAlignment.end,
      children: [
        UiButton(
          key: const ValueKey('landing-open-settings'),
          variant: UiButtonVariant.ghost,
          size: UiButtonSize.sm,
          prefix: Icon(shadcn.LucideIcons.settings, size: AppIconSize.compact),
          semanticsLabel: isIndonesian
              ? 'Buka pengaturan tampilan'
              : 'Open appearance settings',
          onPressed: () => context.push('/settings/appearance'),
          child: Text(isIndonesian ? 'Tampilan' : 'Appearance'),
        ),
        if (!signedIn)
          UiButton(
            key: const ValueKey('landing-sign-in'),
            variant: UiButtonVariant.outline,
            size: UiButtonSize.sm,
            prefix: Icon(shadcn.LucideIcons.logIn, size: AppIconSize.compact),
            onPressed: () => context.push('/auth?returnTo=/plus'),
            child: Text(isIndonesian ? 'Masuk' : 'Sign in'),
          ),
        UiButton(
          key: const ValueKey('landing-start-creating'),
          size: UiButtonSize.sm,
          prefix: Icon(
            shadcn.LucideIcons.arrowRight,
            size: AppIconSize.compact,
          ),
          semanticsLabel: isIndonesian
              ? 'Mulai membuat di workspace'
              : 'Start creating in the workspace',
          onPressed: () => context.go('/'),
          child: Text(isIndonesian ? 'Mulai membuat' : 'Start creating'),
        ),
      ],
    );

    final offer = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          isIndonesian
              ? 'Canvas kolaboratif untuk ide visual Anda.'
              : 'A collaborative canvas for your visual ideas.',
          style: Theme.of(context).textTheme.titleLarge!.copyWith(
            color: tokens.text,
            fontWeight: FontWeight.w600,
            letterSpacing: AppTypography.sectionHeadingTracking,
            height: 1.2,
          ),
        ),
        const SizedBox(height: AppSpacing.xxs),
        Text(
          isIndonesian
              ? 'Coba langsung di bawah ini — kanvas ini yang akan Anda gunakan.'
              : 'Try it right below — this is the canvas you will work on.',
          style: AppTypography.bodySmall(context, color: tokens.textMuted),
        ),
      ],
    );

    return AppFloatingBar(
      elevated: true,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.md,
      ),
      child: compact
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    brand,
                    const Spacer(),
                    Flexible(child: actions),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                offer,
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                brand,
                const SizedBox(width: AppSpacing.xl),
                Expanded(child: offer),
                const SizedBox(width: AppSpacing.xl),
                actions,
              ],
            ),
    );
  }

  Widget _buildConfigurePanel(BuildContext context) {
    final copy = CreativeStudioLocalizations.of(context);
    final isIndonesian = copy.isIndonesian;

    if (!_configureOpen) {
      return AppFloatingBar(
        elevated: true,
        padding: const EdgeInsets.all(AppSpacing.xs),
        child: UiButton(
          key: const ValueKey('landing-configure-open'),
          variant: UiButtonVariant.ghost,
          size: UiButtonSize.sm,
          prefix: Icon(shadcn.LucideIcons.palette, size: AppIconSize.compact),
          semanticsLabel: isIndonesian
              ? 'Buka konfigurasi tema'
              : 'Open theme configuration',
          onPressed: () => setState(() => _configureOpen = true),
          child: Text(isIndonesian ? 'Tema' : 'Theme'),
        ),
      );
    }

    return AppFloatingBar(
      elevated: true,
      padding: const EdgeInsets.all(AppSpacing.md),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: double.infinity),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  shadcn.LucideIcons.palette,
                  size: AppIconSize.compact,
                  color: context.appTokens.textMuted,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    isIndonesian ? 'Konfigurasi tema' : 'Theme configuration',
                    style: Theme.of(context).textTheme.bodySmall!.copyWith(
                      color: context.appTokens.text,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                UiIconButton(
                  key: const ValueKey('landing-configure-close'),
                  icon: shadcn.LucideIcons.x,
                  tooltip: isIndonesian ? 'Tutup' : 'Close',
                  onPressed: () => setState(() => _configureOpen = false),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            const _LandingAppearanceControls(),
          ],
        ),
      ),
    );
  }

  Widget _buildCanvasHint(BuildContext context) {
    final copy = CreativeStudioLocalizations.of(context);
    final isIndonesian = copy.isIndonesian;
    final tokens = context.appTokens;
    return AppFloatingBar(
      elevated: true,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            shadcn.LucideIcons.mousePointerClick,
            size: AppIconSize.compact,
            color: tokens.textMuted,
          ),
          const SizedBox(width: AppSpacing.sm),
          Flexible(
            child: Text(
              isIndonesian
                  ? 'Geser untuk menjelajah · cubitan untuk zoom'
                  : 'Drag to pan · pinch to zoom',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.bodySmall(context, color: tokens.textMuted),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHintBar(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(child: _buildCanvasHint(context)),
        const SizedBox(width: AppSpacing.sm),
        _buildStudioLink(context),
      ],
    );
  }

  Widget _buildStudioLink(BuildContext context) {
    final copy = CreativeStudioLocalizations.of(context);
    final isIndonesian = copy.isIndonesian;
    return UiButton(
      key: const ValueKey('landing-open-workspace'),
      variant: UiButtonVariant.secondary,
      size: UiButtonSize.md,
      prefix: Icon(shadcn.LucideIcons.layers, size: AppIconSize.compact),
      semanticsLabel: isIndonesian ? 'Buka workspace' : 'Open the workspace',
      onPressed: () => context.go('/'),
      child: Text(isIndonesian ? 'Workspace' : 'Workspace'),
    );
  }

  Widget _buildReturnBar(BuildContext context) {
    final copy = CreativeStudioLocalizations.of(context);
    final isIndonesian = copy.isIndonesian;
    return AppFloatingBar(
      elevated: true,
      padding: const EdgeInsets.all(AppSpacing.xs),
      child: UiButton(
        key: const ValueKey('landing-return-projects'),
        variant: UiButtonVariant.ghost,
        size: UiButtonSize.sm,
        prefix: Icon(shadcn.LucideIcons.folderOpen, size: AppIconSize.compact),
        semanticsLabel: isIndonesian
            ? 'Kembali ke proyek saya'
            : 'Return to my projects',
        onPressed: () => context.push('/library'),
        child: Text(isIndonesian ? 'Proyek saya' : 'My projects'),
      ),
    );
  }

  /// Shared seeded starter document for the live landing canvas.
  ///
  /// Labeled synthetic demonstration content: a frame holding a sticky note,
  /// a shape, and a text node connected by an edge, so the visitor can
  /// immediately pan, zoom, select, and edit real product objects.
  CanvasDocument _landingDocument(BuildContext context) {
    final tokens = context.appTokens;
    final copy = CreativeStudioLocalizations.of(context);
    final isIndonesian = copy.isIndonesian;
    final ink = tokens.blueprintInk;
    final shapeFill = tokens.blueprintCanvas.computeLuminance() < 0.8
        ? ink
        : tokens.accent;

    final nodes = <CanvasNode>[
      CanvasNode(
        id: 'landing-frame',
        type: NodeType.frame,
        x: -180,
        y: 60,
        width: 560,
        height: 360,
        zIndex: 0,
        name: isIndonesian ? 'Mulai di sini' : 'Start here',
        payload: FramePayload(
          name: isIndonesian ? 'Mulai di sini' : 'Start here',
          background: tokens.panelElevated.withValues(alpha: 0.9),
          borderColor: tokens.panelBorder,
          cornerRadius: tokens.panelRadius,
        ),
      ),
      CanvasNode(
        id: 'landing-sticky',
        type: NodeType.stickyNote,
        x: -120,
        y: 130,
        width: 190,
        height: 140,
        zIndex: 1,
        payload: StickyNotePayload(
          text: isIndonesian
              ? 'Seret catatan ini. Edit teksnya.'
              : 'Drag this note. Edit its text.',
          backgroundColor: tokens.warning.withValues(alpha: 0.85),
          textColor: tokens.text,
          fontSize: 14,
        ),
      ),
      CanvasNode(
        id: 'landing-shape',
        type: NodeType.rectangle,
        x: 140,
        y: 170,
        width: 170,
        height: 110,
        zIndex: 2,
        payload: ShapePayload(
          fill: shapeFill,
          stroke: tokens.selection,
          strokeWidth: 1.5,
          cornerRadius: tokens.controlRadius,
          label: isIndonesian ? 'Bentuk' : 'Shape',
          labelColor: CanvasObjectDefaults.forTokens(tokens).shapeLabelInk,
          labelFontSize: 13,
        ),
      ),
      CanvasNode(
        id: 'landing-text',
        type: NodeType.text,
        x: -120,
        y: 310,
        width: 430,
        height: 60,
        zIndex: 3,
        payload: TextPayload(
          text: isIndonesian
              ? 'Semuanya bisa diedit — ini kanvas yang asli.'
              : 'Everything here is editable — this is the real canvas.',
          fontSize: 16,
          fontWeight: FontWeight.w500,
          color: ink,
          backgroundColor: tokens.panelElevated.withValues(alpha: 0.75),
          backgroundRadius: tokens.controlRadius,
          backgroundPadding: 10,
        ),
      ),
    ];

    // Fit the seeded frame into the visible canvas band between the floating
    // top bar and the bottom dock. fitBounds centers content inside the
    // target rect, so offset the fitted origin down by the top chrome
    // height; the content then starts fully visible instead of clipped
    // under the top bar or the dock. On compact widths the dock is taller,
    // so the band is shorter and starts lower.
    final screenSize = MediaQuery.sizeOf(context);
    final compact = screenSize.width < 840;
    final topChrome = compact
        ? screenSize.height * 0.27
        : screenSize.height * 0.13;
    final bandHeight = compact
        ? screenSize.height * 0.22
        : screenSize.height * 0.42;
    final fitted = CanvasNavigationMath.fitBounds(
      CanvasNavigationMath.visibleBounds(nodes),
      Size(screenSize.width, bandHeight),
      padding: 40,
      minZoom: 0.15,
      maxZoom: 0.9,
    );
    final viewport = canvas_model.Viewport(
      x: fitted.x + screenSize.width * 0.04,
      y: fitted.y + topChrome,
      zoom: fitted.zoom,
    );

    return CanvasDocument(
      projectId: 'landing-live-canvas',
      viewport: viewport,
      updatedAt: DateTime.utc(2026, 1, 1),
      nodes: nodes,
      edges: const [
        CanvasEdge(
          id: 'landing-edge-1',
          sourceNodeId: 'landing-sticky',
          sourceAnchor: AnchorPosition.right,
          targetNodeId: 'landing-shape',
          targetAnchor: AnchorPosition.left,
          routing: ConnectorRouting.curved,
          isAnimated: false,
        ),
      ],
    );
  }
}

class _LandingAppearanceControls extends ConsumerWidget {
  const _LandingAppearanceControls();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final copy = CreativeStudioLocalizations.of(context);
    final palette = ref.watch(appColorThemeProvider);
    final radius = ref.watch(appThemeRadiusProvider);
    final scaling = ref.watch(appThemeScalingProvider);
    final tokens = context.appTokens;
    final brightness = Theme.of(context).brightness;
    final activeScheme = shadcnColorSchemeFor(palette, brightness);
    final isIndonesian = copy.isIndonesian;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _LandingChoiceLabel(
          label: isIndonesian ? 'Palet warna' : 'Color palette',
          value: palette.label,
        ),
        const SizedBox(height: AppSpacing.xs),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final choice in appColorThemeChoices) ...[
                _LandingPaletteChip(
                  choice: choice,
                  scheme: shadcnColorSchemeFor(choice, brightness),
                  activeScheme: activeScheme,
                  selected: choice == palette,
                  onTap: () => ref
                      .read(appColorThemeProvider.notifier)
                      .setPalette(choice),
                ),
                const SizedBox(width: AppSpacing.xs),
              ],
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Wrap(
          spacing: AppSpacing.xl,
          runSpacing: AppSpacing.md,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                _LandingChoiceLabel(
                  label: copy.settingsCornerRadius,
                  value: radius.toStringAsFixed(1),
                ),
                const SizedBox(height: AppSpacing.xs),
                Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  children: [
                    for (final value in appThemeRadiusChoices)
                      _LandingValueChip(
                        label: value.toStringAsFixed(1),
                        semanticsLabel: copy.settingsCornerRadiusSemantics(
                          value.toStringAsFixed(1),
                        ),
                        selected: (radius - value).abs() < 0.001,
                        activeScheme: activeScheme,
                        onTap: () => ref
                            .read(appThemeRadiusProvider.notifier)
                            .setRadius(value),
                      ),
                  ],
                ),
              ],
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                _LandingChoiceLabel(
                  label: copy.settingsInterfaceScaling,
                  value: '${(scaling * 100).round()}%',
                ),
                const SizedBox(height: AppSpacing.xs),
                Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  children: [
                    for (final value in appThemeScalingChoices)
                      _LandingValueChip(
                        label: '${(value * 100).round()}%',
                        semanticsLabel: copy.settingsInterfaceScalingSemantics(
                          '${(value * 100).round()}%',
                        ),
                        selected: (scaling - value).abs() < 0.001,
                        activeScheme: activeScheme,
                        onTap: () => ref
                            .read(appThemeScalingProvider.notifier)
                            .setScaling(value),
                      ),
                  ],
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        const AppDivider(),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _LandingPreviewSwatch(
              color: activeScheme.primary,
              label: 'Primary',
            ),
            _LandingPreviewSwatch(
              color: activeScheme.secondary,
              label: 'Secondary',
            ),
            _LandingPreviewSwatch(
              color: activeScheme.muted,
              label: 'Muted',
              borderColor: tokens.panelBorder,
            ),
            Text(
              '${isIndonesian ? 'Radius' : 'Radius'} ${radius.toStringAsFixed(1)} · ${isIndonesian ? 'Skala' : 'Scaling'} ${(scaling * 100).round()}%',
              style: AppTypography.mono(context),
            ),
          ],
        ),
      ],
    );
  }
}

class _LandingChoiceLabel extends StatelessWidget {
  final String label;
  final String value;

  const _LandingChoiceLabel({required this.label, required this.value});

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
            style: Theme.of(context).textTheme.bodySmall!.copyWith(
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

class _LandingPaletteChip extends StatelessWidget {
  final AppColorTheme choice;
  final shadcn.ColorScheme scheme;
  final shadcn.ColorScheme activeScheme;
  final bool selected;
  final VoidCallback onTap;

  const _LandingPaletteChip({
    required this.choice,
    required this.scheme,
    required this.activeScheme,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return _LandingChoiceSurface(
      semanticsLabel: choice.label,
      selected: selected,
      onTap: onTap,
      backgroundColor: selected ? tokens.accentSoft : tokens.panel,
      borderColor: selected ? activeScheme.ring : tokens.panelBorder,
      borderWidth: selected ? 1.5 : AppBorder.thin,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _LandingDualSwatch(scheme: scheme, size: 16),
          const SizedBox(width: AppSpacing.sm),
          Text(
            choice.label,
            style: Theme.of(context).textTheme.bodySmall!.copyWith(
              color: selected ? tokens.text : tokens.textMuted,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            ),
          ),
          if (selected) ...[
            const SizedBox(width: AppSpacing.xs),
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

class _LandingValueChip extends StatelessWidget {
  final String label;
  final String semanticsLabel;
  final bool selected;
  final shadcn.ColorScheme activeScheme;
  final VoidCallback onTap;

  const _LandingValueChip({
    required this.label,
    required this.semanticsLabel,
    required this.selected,
    required this.activeScheme,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return _LandingChoiceSurface(
      semanticsLabel: semanticsLabel,
      selected: selected,
      onTap: onTap,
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

class _LandingChoiceSurface extends StatefulWidget {
  final String semanticsLabel;
  final bool selected;
  final VoidCallback onTap;
  final Color backgroundColor;
  final Color borderColor;
  final double borderWidth;
  final Widget child;

  const _LandingChoiceSurface({
    required this.semanticsLabel,
    required this.selected,
    required this.onTap,
    required this.backgroundColor,
    required this.borderColor,
    required this.borderWidth,
    required this.child,
  });

  @override
  State<_LandingChoiceSurface> createState() => _LandingChoiceSurfaceState();
}

class _LandingChoiceSurfaceState extends State<_LandingChoiceSurface> {
  bool _hovered = false;
  bool _focused = false;

  void _activate() => widget.onTap();

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final radius = BorderRadius.circular(tokens.controlRadius);
    final resolvedBackground = !widget.selected && _hovered
        ? tokens.accentSoft
        : widget.backgroundColor;

    return Semantics(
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
            duration: AppMotion.durationFor(context, AppMotion.hover),
            curve: AppMotion.smoothCurve,
            constraints: const BoxConstraints(
              minHeight: AppControlSize.minimumHitTarget,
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

class _LandingDualSwatch extends StatelessWidget {
  final shadcn.ColorScheme scheme;
  final double size;

  const _LandingDualSwatch({required this.scheme, this.size = 16});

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

class _LandingPreviewSwatch extends StatelessWidget {
  final Color color;
  final String label;
  final Color? borderColor;

  const _LandingPreviewSwatch({
    required this.color,
    required this.label,
    this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 16,
          height: 16,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(tokens.controlRadius * 0.5),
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
