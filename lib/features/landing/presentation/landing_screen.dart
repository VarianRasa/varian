import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;

import 'package:varian/app/localization/app_localizations.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/theme_mode_provider.dart';
import 'package:varian/app/web_host.dart';
import 'package:varian/app/web_host_launcher.dart';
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

/// Persuasion surface for the public landing host (`plus.*`) and its
/// `/plus` path alias on the apex host.
///
/// It introduces Varian, then lets visitors try the actual canvas before
/// opening the full workspace at the apex root.
class LandingScreen extends ConsumerStatefulWidget {
  const LandingScreen({super.key});

  @override
  ConsumerState<LandingScreen> createState() => _LandingScreenState();
}

class _LandingScreenState extends ConsumerState<LandingScreen> {
  final _scrollController = ScrollController();
  final _canvasDemoKey = GlobalKey();
  final _featureSectionKey = GlobalKey();
  bool _configureOpen = true;

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authUserProvider).asData?.value;
    final signedIn = isSignedInUser(user);
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < 960;

    return Scaffold(
      key: const ValueKey('landing-surface'),
      backgroundColor: context.appTokens.canvas,
      body: SingleChildScrollView(
        controller: _scrollController,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildTopBar(context, compact: compact, signedIn: signedIn),
            _buildHero(context, compact: compact),
            _buildFeatureStories(context, compact: compact),
            _buildFooter(context),
          ],
        ),
      ),
    );
  }

  void _scrollTo(BuildContext context, GlobalKey targetKey) {
    final target = targetKey.currentContext;
    if (target == null) return;
    Scrollable.ensureVisible(
      target,
      duration: AppMotion.durationFor(context, AppMotion.hover),
      curve: AppMotion.smoothCurve,
      alignment: 0.08,
    );
  }

  Widget _buildTopBar(
    BuildContext context, {
    required bool compact,
    required bool signedIn,
  }) {
    final tokens = context.appTokens;
    final copy = CreativeStudioLocalizations.of(context);
    final isIndonesian = copy.isIndonesian;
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
    final featureLink = UiButton(
      variant: UiButtonVariant.ghost,
      size: UiButtonSize.sm,
      onPressed: () => _scrollTo(context, _featureSectionKey),
      child: Text(isIndonesian ? 'Fitur' : 'Features'),
    );
    final canvasLink = UiButton(
      variant: UiButtonVariant.ghost,
      size: UiButtonSize.sm,
      onPressed: () => _scrollTo(context, _canvasDemoKey),
      child: Text(isIndonesian ? 'Kanvas langsung' : 'Live canvas'),
    );
    final appearanceButton = UiButton(
      key: const ValueKey('landing-open-settings'),
      variant: UiButtonVariant.ghost,
      size: UiButtonSize.sm,
      prefix: Icon(shadcn.LucideIcons.settings, size: AppIconSize.compact),
      semanticsLabel: isIndonesian
          ? 'Buka pengaturan tampilan'
          : 'Open appearance settings',
      onPressed: () => context.push('/settings/appearance'),
      child: Text(isIndonesian ? 'Tampilan' : 'Appearance'),
    );
    final signInButton = UiButton(
      key: const ValueKey('landing-sign-in'),
      variant: UiButtonVariant.outline,
      size: UiButtonSize.sm,
      prefix: Icon(shadcn.LucideIcons.logIn, size: AppIconSize.compact),
      onPressed: () => context.push(
        '/auth?returnTo=${Uri.encodeComponent(landingReturnPath)}',
      ),
      child: Text(isIndonesian ? 'Masuk' : 'Sign in'),
    );
    final startButton = UiButton(
      key: const ValueKey('landing-start-creating'),
      size: UiButtonSize.sm,
      prefix: Icon(shadcn.LucideIcons.arrowRight, size: AppIconSize.compact),
      semanticsLabel: isIndonesian
          ? 'Mulai membuat di workspace'
          : 'Start creating in the workspace',
      onPressed: () => openWorkspaceCanvas(context),
      child: Text(isIndonesian ? 'Mulai membuat' : 'Start creating'),
    );

    return SafeArea(
      bottom: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1280),
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              compact ? AppSpacing.lg : AppSpacing.xl * 2,
              AppSpacing.md,
              compact ? AppSpacing.lg : AppSpacing.xl * 2,
              AppSpacing.md,
            ),
            child: compact
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: AppSpacing.xs,
                        runSpacing: AppSpacing.xs,
                        children: [
                          brand,
                          if (!signedIn) signInButton,
                          startButton,
                        ],
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Wrap(
                        spacing: AppSpacing.xs,
                        runSpacing: AppSpacing.xs,
                        children: [featureLink, canvasLink, appearanceButton],
                      ),
                    ],
                  )
                : Row(
                    children: [
                      brand,
                      const SizedBox(width: AppSpacing.xl * 2),
                      featureLink,
                      canvasLink,
                      const Spacer(),
                      appearanceButton,
                      if (signedIn)
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.xs,
                          ),
                          child: _buildReturnBar(context),
                        ),
                      if (!signedIn) signInButton,
                      const SizedBox(width: AppSpacing.xs),
                      startButton,
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  Widget _buildHero(BuildContext context, {required bool compact}) {
    final tokens = context.appTokens;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        if (!compact) ...[
          Positioned(
            top: AppSpacing.xl,
            right: AppSpacing.xl * 5,
            child: _parallaxLayer(
              context,
              factor: 0.12,
              child: Transform.rotate(
                angle: -0.035,
                child: Container(
                  width: 220,
                  height: 168,
                  decoration: BoxDecoration(
                    color: tokens.panelElevated.withValues(alpha: 0.56),
                    borderRadius: BorderRadius.circular(tokens.panelRadius),
                    border: Border.all(color: tokens.panelBorder),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: AppSpacing.xl * 3,
            right: AppSpacing.xl * 2,
            child: _parallaxLayer(
              context,
              factor: 0.2,
              child: Container(
                width: 108,
                height: 84,
                decoration: BoxDecoration(
                  color: tokens.accentSoft.withValues(alpha: 0.62),
                  borderRadius: BorderRadius.circular(tokens.controlRadius),
                  border: Border.all(color: tokens.panelBorder),
                ),
              ),
            ),
          ),
        ],
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1280),
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                compact ? AppSpacing.lg : AppSpacing.xl * 2,
                AppSpacing.xl * 2,
                compact ? AppSpacing.lg : AppSpacing.xl * 2,
                AppSpacing.xl * 4,
              ),
              child: compact
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _buildHeroCopy(context),
                        const SizedBox(height: AppSpacing.xl * 2),
                        _buildCanvasDemo(context, compact: true),
                        const SizedBox(height: AppSpacing.xl * 2),
                        _buildConfigurePanel(context),
                      ],
                    )
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          flex: 5,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _buildHeroCopy(context),
                              const SizedBox(height: AppSpacing.xl * 2),
                              _buildConfigurePanel(context),
                            ],
                          ),
                        ),
                        const SizedBox(width: AppSpacing.xl * 3),
                        Expanded(
                          flex: 7,
                          child: _buildCanvasDemo(context, compact: false),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildHeroCopy(BuildContext context) {
    final tokens = context.appTokens;
    final isIndonesian = CreativeStudioLocalizations.of(context).isIndonesian;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          isIndonesian
              ? 'Ruang bersama untuk ide visual.'
              : 'A shared canvas for visual ideas.',
          style: Theme.of(context).textTheme.displaySmall!.copyWith(
            color: tokens.text,
            fontSize: 44,
            fontWeight: FontWeight.w700,
            height: 1.04,
            letterSpacing: AppTypography.landingHeroTracking,
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540),
          child: Text(
            isIndonesian
                ? 'Kumpulkan catatan, bentuk, dan alur dalam satu ruang yang bisa langsung kamu coba.'
                : 'Bring notes, shapes, and connected ideas into one workspace you can try right now.',
            style: Theme.of(context).textTheme.bodyLarge!.copyWith(
              color: tokens.textMuted,
              height: 1.5,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.xl * 2),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            UiButton(
              key: const ValueKey('landing-hero-start-creating'),
              size: UiButtonSize.md,
              prefix: Icon(
                shadcn.LucideIcons.arrowRight,
                size: AppIconSize.compact,
              ),
              onPressed: () => openWorkspaceCanvas(context),
              child: Text(isIndonesian ? 'Mulai membuat' : 'Start creating'),
            ),
            UiButton(
              variant: UiButtonVariant.outline,
              size: UiButtonSize.md,
              onPressed: () => _scrollTo(context, _featureSectionKey),
              child: Text(isIndonesian ? 'Jelajahi fitur' : 'Explore features'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildCanvasDemo(BuildContext context, {required bool compact}) {
    final tokens = context.appTokens;
    final isIndonesian = CreativeStudioLocalizations.of(context).isIndonesian;
    final previewHeight = compact ? 380.0 : 500.0;

    return Column(
      key: _canvasDemoKey,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(
            left: AppSpacing.xs,
            right: AppSpacing.xs,
            bottom: AppSpacing.sm,
          ),
          child: compact
              ? Wrap(
                  spacing: AppSpacing.lg,
                  runSpacing: AppSpacing.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: tokens.success,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Flexible(
                          child: Text(
                            isIndonesian ? 'Kanvas langsung' : 'Live canvas',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.labelLarge!
                                .copyWith(
                                  color: tokens.text,
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                        ),
                      ],
                    ),
                    Text(
                      isIndonesian ? 'Bisa dicoba' : 'Ready to explore',
                      style: AppTypography.bodySmall(
                        context,
                        color: tokens.textMuted,
                      ),
                    ),
                  ],
                )
              : Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: tokens.success,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Text(
                      isIndonesian ? 'Kanvas langsung' : 'Live canvas',
                      style: Theme.of(context).textTheme.labelLarge!.copyWith(
                        color: tokens.text,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      isIndonesian ? 'Bisa dicoba' : 'Ready to explore',
                      style: AppTypography.bodySmall(
                        context,
                        color: tokens.textMuted,
                      ),
                    ),
                  ],
                ),
        ),
        Container(
          height: previewHeight,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: tokens.canvas,
            borderRadius: BorderRadius.circular(tokens.panelRadius),
            border: Border.all(color: tokens.panelBorder),
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final previewSize = Size(
                constraints.maxWidth,
                constraints.maxHeight,
              );
              return MediaQuery(
                data: MediaQuery.of(context).copyWith(size: previewSize),
                child: CanvasScreen(
                  key: const ValueKey('landing-live-canvas'),
                  projectId: 'landing-live-canvas',
                  projectName: 'Untitled Project',
                  initialDocument: _landingDocument(context, previewSize),
                  services: CanvasEditorServices.root.copyWith(
                    enableCloudSync: false,
                    enableCollaboration: false,
                    stackPanelsOnCompact: true,
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        _buildHintBar(context),
      ],
    );
  }

  Widget _parallaxLayer(
    BuildContext context, {
    required double factor,
    required Widget child,
  }) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _scrollController,
        child: child,
        builder: (context, child) {
          final reducedMotion = MediaQuery.disableAnimationsOf(context);
          final scrollOffset = _scrollController.hasClients
              ? _scrollController.offset
              : 0.0;
          final offset = reducedMotion
              ? 0.0
              : (scrollOffset * factor).clamp(0.0, 72.0).toDouble();
          return Transform.translate(offset: Offset(0, -offset), child: child);
        },
      ),
    );
  }

  Widget _buildFeatureStories(BuildContext context, {required bool compact}) {
    final tokens = context.appTokens;
    final isIndonesian = CreativeStudioLocalizations.of(context).isIndonesian;

    return Container(
      key: _featureSectionKey,
      color: tokens.panel,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1280),
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              compact ? AppSpacing.lg : AppSpacing.xl * 2,
              AppSpacing.xl * 4,
              compact ? AppSpacing.lg : AppSpacing.xl * 2,
              AppSpacing.xl * 4,
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final narrow = constraints.maxWidth < 880;
                final firstStory = _buildFeatureStory(
                  context,
                  title: isIndonesian
                      ? 'Mulai dari catatan, bentuk, atau ide yang belum rapi.'
                      : 'Start with a note, a shape, or an unfinished thought.',
                  description: isIndonesian
                      ? 'Letakkan ide di kanvas, susun ulang sesukamu, lalu hubungkan bagian yang perlu terlihat bersama.'
                      : 'Place ideas on the canvas, arrange them as they evolve, and connect the parts that belong together.',
                  actionLabel: isIndonesian
                      ? 'Coba di kanvas'
                      : 'Try it on the canvas',
                  visual: _buildIdeaPreview(context),
                  visualFirst: false,
                  narrow: narrow,
                );
                final secondStory = _buildFeatureStory(
                  context,
                  title: isIndonesian
                      ? 'Jaga detail tetap dekat dengan gambaran besarnya.'
                      : 'Keep the details close to the bigger picture.',
                  description: isIndonesian
                      ? 'Gunakan frame, layer, dan inspector untuk menata isi tanpa kehilangan konteks papan.'
                      : 'Use frames, layers, and inspectors to organize the work without losing sight of the board.',
                  actionLabel: isIndonesian
                      ? 'Jelajahi workspace'
                      : 'Explore the workspace',
                  visual: _buildLayersPreview(context),
                  visualFirst: true,
                  narrow: narrow,
                );

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 760),
                        child: Text(
                          isIndonesian
                              ? 'Beri ruang pada setiap gagasan.'
                              : 'Give every idea room to take shape.',
                          style: Theme.of(context).textTheme.headlineMedium!
                              .copyWith(
                                color: tokens.text,
                                fontWeight: FontWeight.w700,
                                height: 1.12,
                              ),
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xl * 3),
                    firstStory,
                    SizedBox(height: AppSpacing.xl * 4),
                    secondStory,
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFeatureStory(
    BuildContext context, {
    required String title,
    required String description,
    required String actionLabel,
    required Widget visual,
    required bool visualFirst,
    required bool narrow,
  }) {
    final copy = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: Theme.of(context).textTheme.headlineSmall!.copyWith(
            color: context.appTokens.text,
            fontWeight: FontWeight.w600,
            height: 1.16,
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        Text(
          description,
          style: Theme.of(context).textTheme.bodyLarge!.copyWith(
            color: context.appTokens.textMuted,
            height: 1.5,
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
        UiButton(
          variant: UiButtonVariant.ghost,
          size: UiButtonSize.md,
          prefix: Icon(
            shadcn.LucideIcons.arrowRight,
            size: AppIconSize.compact,
          ),
          onPressed: () => _scrollTo(context, _canvasDemoKey),
          child: Text(actionLabel),
        ),
      ],
    );

    if (narrow) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (visualFirst) visual,
          if (visualFirst) const SizedBox(height: AppSpacing.xl * 2),
          copy,
          if (!visualFirst) const SizedBox(height: AppSpacing.xl * 2),
          if (!visualFirst) visual,
        ],
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        if (visualFirst) Expanded(flex: 6, child: visual),
        if (visualFirst) const SizedBox(width: AppSpacing.xl * 3),
        Expanded(flex: 5, child: copy),
        if (!visualFirst) const SizedBox(width: AppSpacing.xl * 3),
        if (!visualFirst) Expanded(flex: 6, child: visual),
      ],
    );
  }

  Widget _buildIdeaPreview(BuildContext context) {
    final tokens = context.appTokens;
    final isIndonesian = CreativeStudioLocalizations.of(context).isIndonesian;
    return SizedBox(
      height: 300,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(tokens.panelRadius),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: tokens.canvas,
            border: Border.all(color: tokens.panelBorder),
            borderRadius: BorderRadius.circular(tokens.panelRadius),
          ),
          child: Stack(
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _LandingConnectorPainter(tokens.selection),
                ),
              ),
              Positioned(
                left: 28,
                top: 54,
                child: Container(
                  width: 150,
                  height: 104,
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color: tokens.warning.withValues(alpha: 0.78),
                    borderRadius: BorderRadius.circular(tokens.controlRadius),
                    border: Border.all(color: tokens.panelBorder),
                  ),
                  child: Text(
                    isIndonesian ? 'Catatan ide' : 'Idea note',
                    style: Theme.of(context).textTheme.bodySmall!.copyWith(
                      color: tokens.text,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              Positioned(
                right: 34,
                top: 92,
                child: Container(
                  width: 126,
                  height: 90,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: tokens.panelElevated,
                    borderRadius: BorderRadius.circular(tokens.controlRadius),
                    border: Border.all(color: tokens.panelBorder),
                  ),
                  child: Text(
                    isIndonesian ? 'Bentuk' : 'Shape',
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall!.copyWith(color: tokens.text),
                  ),
                ),
              ),
              Positioned(
                left: 96,
                bottom: 44,
                child: Text(
                  isIndonesian
                      ? 'Hubungkan ide yang saling terkait'
                      : 'Connect related ideas',
                  style: AppTypography.bodySmall(
                    context,
                    color: tokens.textMuted,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLayersPreview(BuildContext context) {
    final tokens = context.appTokens;
    final isIndonesian = CreativeStudioLocalizations.of(context).isIndonesian;
    final itemLabels = isIndonesian
        ? ['Frame utama', 'Catatan', 'Bentuk']
        : ['Main frame', 'Sticky note', 'Shape'];

    Widget layerItem(int index, {bool compact = false}) {
      return Container(
        constraints: BoxConstraints(minHeight: compact ? 34 : 40),
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
        decoration: BoxDecoration(
          color: index == 0 ? tokens.accentSoft : tokens.panel,
          borderRadius: BorderRadius.circular(tokens.controlRadius),
          border: Border.all(color: tokens.panelBorder),
        ),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text(
            itemLabels[index],
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.bodySmall(context, color: tokens.text),
          ),
        ),
      );
    }

    Widget board({required bool compact}) => Container(
      width: compact ? 150 : 220,
      height: compact ? 120 : 190,
      decoration: BoxDecoration(
        color: tokens.panelElevated,
        borderRadius: BorderRadius.circular(tokens.panelRadius),
        border: Border.all(color: tokens.panelBorder),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: compact ? 112 : 150,
            height: compact ? 76 : 112,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(tokens.controlRadius),
              border: Border.all(color: tokens.selection, width: 1.5),
            ),
          ),
          Positioned(
            left: compact ? 28 : 42,
            top: compact ? 30 : 44,
            child: Container(
              width: compact ? 56 : 72,
              height: compact ? 40 : 56,
              decoration: BoxDecoration(
                color: tokens.warning.withValues(alpha: 0.72),
                borderRadius: BorderRadius.circular(tokens.controlRadius),
              ),
            ),
          ),
          Positioned(
            right: compact ? 26 : 40,
            bottom: compact ? 30 : 48,
            child: Container(
              width: compact ? 42 : 54,
              height: compact ? 34 : 46,
              decoration: BoxDecoration(
                color: tokens.accentSoft,
                borderRadius: BorderRadius.circular(tokens.controlRadius),
                border: Border.all(color: tokens.panelBorder),
              ),
            ),
          ),
        ],
      ),
    );

    return SizedBox(
      height: 300,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: tokens.canvas,
          borderRadius: BorderRadius.circular(tokens.panelRadius),
          border: Border.all(color: tokens.panelBorder),
        ),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth < 480) {
                return Column(
                  children: [
                    Expanded(child: Center(child: board(compact: true))),
                    Text(
                      isIndonesian ? 'Layer' : 'Layers',
                      style: Theme.of(context).textTheme.titleSmall!.copyWith(
                        color: tokens.text,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Row(
                      children: [
                        for (var index = 0; index < itemLabels.length; index++)
                          Expanded(
                            child: Padding(
                              padding: EdgeInsets.only(
                                right: index < itemLabels.length - 1
                                    ? AppSpacing.xs
                                    : 0,
                              ),
                              child: layerItem(index, compact: true),
                            ),
                          ),
                      ],
                    ),
                  ],
                );
              }

              return Row(
                children: [
                  Expanded(child: Center(child: board(compact: false))),
                  const SizedBox(width: AppSpacing.lg),
                  SizedBox(
                    width: 188,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          isIndonesian ? 'Layer' : 'Layers',
                          style: Theme.of(context).textTheme.titleSmall!
                              .copyWith(
                                color: tokens.text,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        for (
                          var index = 0;
                          index < itemLabels.length;
                          index++
                        ) ...[
                          layerItem(index),
                          if (index < itemLabels.length - 1)
                            const SizedBox(height: AppSpacing.xs),
                        ],
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildFooter(BuildContext context) {
    final tokens = context.appTokens;
    final isIndonesian = CreativeStudioLocalizations.of(context).isIndonesian;
    final compact = MediaQuery.sizeOf(context).width < 640;
    final startButton = UiButton(
      key: const ValueKey('landing-footer-start-creating'),
      size: UiButtonSize.md,
      prefix: Icon(shadcn.LucideIcons.arrowRight, size: AppIconSize.compact),
      onPressed: () => openWorkspaceCanvas(context),
      child: Text(isIndonesian ? 'Mulai membuat' : 'Start creating'),
    );
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1280),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            compact ? AppSpacing.lg : AppSpacing.xl * 2,
            AppSpacing.xl * 4,
            compact ? AppSpacing.lg : AppSpacing.xl * 2,
            AppSpacing.xl * 4,
          ),
          child: compact
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildFooterCopy(context, tokens, isIndonesian),
                    const SizedBox(height: AppSpacing.xl),
                    startButton,
                  ],
                )
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: _buildFooterCopy(context, tokens, isIndonesian),
                    ),
                    const SizedBox(width: AppSpacing.xl),
                    startButton,
                  ],
                ),
        ),
      ),
    );
  }

  Widget _buildFooterCopy(
    BuildContext context,
    AppTokens tokens,
    bool isIndonesian,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          isIndonesian
              ? 'Bawa ide berikutnya ke kanvas.'
              : 'Bring your next idea to the canvas.',
          style: Theme.of(context).textTheme.headlineSmall!.copyWith(
            color: tokens.text,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          isIndonesian
              ? 'Mulai dari ruang kosong dan bentuk sesuai kebutuhanmu.'
              : 'Start with an open space and shape it around your work.',
          style: Theme.of(
            context,
          ).textTheme.bodyMedium!.copyWith(color: tokens.textMuted),
        ),
      ],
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
                  ? 'Geser untuk memindahkan · pilih catatan untuk mengedit'
                  : 'Drag to move · select a note to edit',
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
    return LayoutBuilder(
      builder: (context, constraints) => constraints.maxWidth < 520
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildCanvasHint(context),
                const SizedBox(height: AppSpacing.sm),
                Align(
                  alignment: Alignment.centerRight,
                  child: _buildStudioLink(context),
                ),
              ],
            )
          : Row(
              children: [
                Expanded(child: _buildCanvasHint(context)),
                const SizedBox(width: AppSpacing.sm),
                _buildStudioLink(context),
              ],
            ),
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
      onPressed: () => openWorkspaceCanvas(context),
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

  /// Seeded starter document for the live landing canvas.
  ///
  /// Labeled synthetic demonstration content: a frame holding a sticky note,
  /// a shape, and a text node connected by an edge, so the visitor can
  /// immediately pan, zoom, select, and edit real product objects.
  CanvasDocument _landingDocument(BuildContext context, Size previewSize) {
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
        width: 360,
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

    final compact = previewSize.width < 840;
    final topChrome = previewSize.height * (compact ? 0.16 : 0.12);
    final bandHeight = previewSize.height * 0.68;
    final fitted = CanvasNavigationMath.fitBounds(
      CanvasNavigationMath.visibleBounds(nodes),
      Size(previewSize.width, bandHeight),
      padding: 32,
      minZoom: 0.15,
      maxZoom: 0.9,
    );
    final viewport = canvas_model.Viewport(
      x: fitted.x + previewSize.width * 0.04,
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

class _LandingConnectorPainter extends CustomPainter {
  final Color color;

  const _LandingConnectorPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color.withValues(alpha: 0.76)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    final path = Path()
      ..moveTo(size.width * 0.42, size.height * 0.4)
      ..cubicTo(
        size.width * 0.58,
        size.height * 0.22,
        size.width * 0.57,
        size.height * 0.68,
        size.width * 0.72,
        size.height * 0.5,
      );
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _LandingConnectorPainter oldDelegate) =>
      oldDelegate.color != color;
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
