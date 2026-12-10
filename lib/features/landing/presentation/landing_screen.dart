import 'dart:math' as math;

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
import 'package:varian/features/landing/presentation/landing_feature_video.dart';

/// Persuasion surface for the public landing host (`plus.*`) and its
/// `/plus` path alias on the apex host.
///
/// The landing is staged as a kinetic blueprint theatre: a perspective
/// field carries the colossal outlined VARIAN wordmark, the real live
/// canvas slab tilts in 3D and unfolds flat on scroll, and the same
/// spatial grammar carries the feature stories, the live theme dock,
/// and the manifest footer. Visitors try the actual canvas before
/// opening the full workspace at the apex root.
class LandingScreen extends ConsumerStatefulWidget {
  const LandingScreen({super.key});

  @override
  ConsumerState<LandingScreen> createState() => _LandingScreenState();
}

class _LandingScreenState extends ConsumerState<LandingScreen>
    with TickerProviderStateMixin {
  final _scrollController = ScrollController();
  final _topBarKey = GlobalKey();
  final _canvasDemoKey = GlobalKey();
  final _featureSectionKey = GlobalKey();
  bool _configureOpen = true;

  // Pointer-driven tilt for the hero slab (hover-tracking perspective).
  double _pointerTiltX = 0;
  double _pointerTiltY = 0;

  // Entrance choreography: exponential ease-out from a visible default,
  // each beat staggered so the stage assembles instead of fading in flat.
  late final AnimationController _entrance = AnimationController(
    vsync: this,
    duration: AppMotion.settle,
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _entrance.forward();
    });
  }

  @override
  void dispose() {
    _entrance.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  bool get _reducedMotion => MediaQuery.disableAnimationsOf(context);

  double _scrollProgress() {
    if (!_scrollController.hasClients) return 0;
    // Before the first layout the position has no extents yet; reading
    // maxScrollExtent there throws, so rest at the top until ready.
    if (!_scrollController.position.hasContentDimensions) return 0;
    final maxExtent = _scrollController.position.maxScrollExtent;
    if (maxExtent <= 0) return 0;
    return (_scrollController.offset / maxExtent).clamp(0.0, 1.0).toDouble();
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authUserProvider).asData?.value;
    final signedIn = isSignedInUser(user);
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < 960;

    final topBar = _buildTopBar(context, compact: compact, signedIn: signedIn);
    // The pinned bar occupies flow space so the first viewport starts
    // below it, while the overlay copy stays fixed during scrolling. The
    // compact bar wraps to two rows, so reserve its measured height and
    // let the spacer attach to it rather than hard-coding a guess.
    final topBarHeight = compact ? 124.0 : 68.0;

    return Scaffold(
      key: const ValueKey('landing-surface'),
      backgroundColor: context.appTokens.canvas,
      body: Stack(
        children: [
          // Blueprint field: the world's own material as the ground.
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                painter: _BlueprintFieldPainter(context.appTokens),
              ),
            ),
          ),
          SingleChildScrollView(
            controller: _scrollController,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(key: _topBarKey, height: topBarHeight),
                _buildHero(context, compact: compact),
                _buildFeatureTheatre(context, compact: compact),
                _buildManifestFooter(context),
              ],
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: context.appTokens.canvas.withValues(alpha: 0.88),
                border: Border(
                  bottom: BorderSide(color: context.appTokens.panelBorder),
                ),
              ),
              child: topBar,
            ),
          ),
          // Fold cue: visible on arrival, fades once the visitor starts
          // scrolling. It lives in the viewport stack (not the scroll
          // column) so it truly sits at the fold and can receive taps.
          Positioned(
            left: 0,
            right: 0,
            bottom: AppSpacing.xl,
            child: _buildScrollCue(context),
          ),
          // Scroll progress hairline on the leading edge.
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: 2,
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: _scrollController,
                builder: (context, _) {
                  final tokens = context.appTokens;
                  return Align(
                    alignment: Alignment.topCenter,
                    child: Container(
                      width: 2,
                      height: 120 * _scrollProgress() + 24,
                      color: tokens.selection.withValues(alpha: 0.9),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _scrollTo(BuildContext context, GlobalKey targetKey) {
    final target = targetKey.currentContext;
    if (target == null) return;
    // Land the target just below the pinned top bar instead of beneath
    // its overlay. Fall back to a small leading margin before layout.
    final viewportHeight = MediaQuery.sizeOf(context).height;
    final barBottom =
        _topBarKey.currentContext?.findRenderObject() as RenderBox?;
    final topInset =
        barBottom != null && barBottom.hasSize && viewportHeight > 0
        ? (barBottom.localToGlobal(Offset.zero).dy + barBottom.size.height) /
              viewportHeight
        : 0.08;
    Scrollable.ensureVisible(
      target,
      duration: AppMotion.durationFor(context, AppMotion.hover),
      curve: AppMotion.smoothCurve,
      alignment: topInset.clamp(0.0, 0.85).toDouble(),
    );
  }

  /// Viewport-pinned scroll cue. Fades out over the first 120px of
  /// scrolling and ignores pointers once gone; under reduced motion it
  /// simply rests at the fold without the entrance beat.
  Widget _buildScrollCue(BuildContext context) {
    final tokens = context.appTokens;
    final isIndonesian = CreativeStudioLocalizations.of(context).isIndonesian;
    final cue = _entranceLayer(
      beat: 5,
      rise: 10,
      child: AnimatedBuilder(
        animation: _scrollController,
        child: Center(
          child: UiButton(
            key: const ValueKey('landing-scroll-cue'),
            variant: UiButtonVariant.ghost,
            size: UiButtonSize.sm,
            semanticsLabel: isIndonesian
                ? 'Gulir ke fitur'
                : 'Scroll to features',
            onPressed: () => _scrollTo(context, _featureSectionKey),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  isIndonesian ? 'Gulir' : 'Scroll',
                  style: AppTypography.overline(
                    context,
                    color: tokens.textMuted,
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                Icon(
                  shadcn.LucideIcons.arrowDown,
                  size: AppIconSize.compact,
                  color: tokens.textMuted,
                ),
              ],
            ),
          ),
        ),
        builder: (context, child) {
          if (_reducedMotion) return child!;
          final offset = _scrollController.hasClients
              ? _scrollController.offset
              : 0.0;
          final opacity = (1 - (offset / 120)).clamp(0.0, 1.0).toDouble();
          return IgnorePointer(
            ignoring: opacity <= 0.05,
            child: Opacity(opacity: opacity, child: child),
          );
        },
      ),
    );
    return cue;
  }

  Curve _beat(int index) => Interval(
    (index * 0.12).clamp(0.0, 0.8),
    ((index * 0.12) + 0.45).clamp(0.0, 1.0),
    curve: AppMotion.settleCurve,
  );

  Widget _entranceLayer({
    required int beat,
    required double rise,
    required Widget child,
  }) {
    if (_reducedMotion) return child;
    return AnimatedBuilder(
      animation: _entrance,
      child: child,
      builder: (context, child) {
        final t = _beat(beat).transform(_entrance.value);
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, (1 - t) * rise),
            child: child,
          ),
        );
      },
    );
  }

  // ---------------------------------------------------------------------------
  // Top bar — set into the blueprint field, always visible.
  // ---------------------------------------------------------------------------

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
      child: _entranceLayer(
        beat: 0,
        rise: 14,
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
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Hero — colossal outlined wordmark + perspective canvas slab.
  // ---------------------------------------------------------------------------

  Widget _buildHero(BuildContext context, {required bool compact}) {
    final tokens = context.appTokens;
    // The wordmark gets a real leading band on both widths so its stroke
    // never crosses the copy; the live slab still begins inside the
    // first viewport instead of below it.
    final heroHeight = compact ? 104.0 : 168.0;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        // Colossal outlined wordmark behind the slab, on every width.
        Positioned(
          top: compact ? 0 : 8,
          left: 0,
          right: 0,
          child: IgnorePointer(
            child: _entranceLayer(
              beat: 1,
              rise: 24,
              child: AnimatedBuilder(
                animation: _scrollController,
                child: _ColossalWordmark(tokens: tokens),
                builder: (context, child) {
                  final drift = _reducedMotion
                      ? 0.0
                      : (_scrollProgress() * -40).clamp(-40.0, 0.0);
                  return Transform.translate(
                    offset: Offset(0, drift),
                    child: child,
                  );
                },
              ),
            ),
          ),
        ),
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1280),
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                compact ? AppSpacing.lg : AppSpacing.xl * 2,
                compact ? AppSpacing.md : AppSpacing.sm,
                compact ? AppSpacing.lg : AppSpacing.xl * 2,
                AppSpacing.xl * 4,
              ),
              child: compact
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(height: heroHeight),
                        _entranceLayer(
                          beat: 2,
                          rise: 28,
                          child: _buildHeroCopy(context, compact: true),
                        ),
                        const SizedBox(height: AppSpacing.xl * 2),
                        _entranceLayer(
                          beat: 3,
                          rise: 36,
                          child: _buildCanvasDemo(context, compact: true),
                        ),
                        const SizedBox(height: AppSpacing.xl * 2),
                        _entranceLayer(
                          beat: 4,
                          rise: 24,
                          child: _buildConfigurePanel(context),
                        ),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(height: heroHeight),
                        _entranceLayer(
                          beat: 2,
                          rise: 28,
                          child: _buildHeroCopy(context, compact: false),
                        ),
                        const SizedBox(height: AppSpacing.xl * 2),
                        _entranceLayer(
                          beat: 3,
                          rise: 36,
                          child: _buildCanvasDemo(context, compact: false),
                        ),
                        const SizedBox(height: AppSpacing.xl),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: _buildConfigurePanel(context),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildHeroCopy(BuildContext context, {required bool compact}) {
    final tokens = context.appTokens;
    final isIndonesian = CreativeStudioLocalizations.of(context).isIndonesian;

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 720),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            isIndonesian
                ? 'Ruang bersama untuk ide visual.'
                : 'A shared canvas for visual ideas.',
            style: Theme.of(context).textTheme.displaySmall!.copyWith(
              color: tokens.text,
              fontSize: compact ? 36 : 48,
              fontWeight: FontWeight.w700,
              height: 1.02,
              letterSpacing: AppTypography.landingHeroTracking,
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Text(
              isIndonesian
                  ? 'Kumpulkan catatan, bentuk, dan alur dalam satu ruang yang bisa langsung kamu coba — kanvas di bawah ini asli dan bisa diedit.'
                  : 'Bring notes, shapes, and connected ideas into one workspace you can try right now — the canvas below is real and editable.',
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
                semanticsLabel: isIndonesian
                    ? 'Mulai membuat di workspace'
                    : 'Start creating in the workspace',
                onPressed: () => openWorkspaceCanvas(context),
                child: Text(isIndonesian ? 'Mulai membuat' : 'Start creating'),
              ),
              UiButton(
                variant: UiButtonVariant.outline,
                size: UiButtonSize.md,
                onPressed: () => _scrollTo(context, _featureSectionKey),
                child: Text(
                  isIndonesian ? 'Jelajahi fitur' : 'Explore features',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Perspective slab carrying the live canvas. Tilts toward the pointer
  /// and unfolds flat as the visitor scrolls into the demo; under
  /// reduced-motion it rests flat and plainly.
  Widget _buildCanvasDemo(BuildContext context, {required bool compact}) {
    final tokens = context.appTokens;
    final isIndonesian = CreativeStudioLocalizations.of(context).isIndonesian;
    final previewHeight = compact ? 380.0 : 540.0;
    final reduced = _reducedMotion;

    return MouseRegion(
      onExit: (_) => setState(() {
        _pointerTiltX = 0;
        _pointerTiltY = 0;
      }),
      onHover: reduced
          ? null
          : (event) {
              final box = context.findRenderObject() as RenderBox?;
              if (box == null || !box.hasSize) return;
              final local = box.globalToLocal(event.position);
              final nx = ((local.dx / box.size.width) - 0.5).clamp(-0.5, 0.5);
              final ny = ((local.dy / box.size.height) - 0.5).clamp(-0.5, 0.5);
              setState(() {
                _pointerTiltX = nx * 0.10;
                _pointerTiltY = ny * -0.08;
              });
            },
      child: Column(
        key: _canvasDemoKey,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(
              left: AppSpacing.xs,
              right: AppSpacing.xs,
              bottom: AppSpacing.sm,
            ),
            // Wrap (not a bare Row) so the heading pair survives 2x text
            // scaling on compact widths without overflowing.
            child: Wrap(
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
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelLarge!.copyWith(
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
            ),
          ),
          AnimatedBuilder(
            animation: _scrollController,
            child: Container(
              height: previewHeight,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: tokens.canvas,
                borderRadius: BorderRadius.circular(tokens.panelRadius),
                border: Border.all(color: tokens.panelBorder),
                boxShadow: AppShadows.popover(
                  tokens,
                  dark: Theme.of(context).brightness == Brightness.dark,
                ),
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
            builder: (context, child) {
              if (reduced) return child!;
              // Unfold: ~16° rest tilt eases to flat over the first
              // quarter of the page scroll; pointer tilt layers on top.
              final unfold = (_scrollProgress() / 0.25).clamp(0.0, 1.0);
              final restX = (1 - unfold) * 0.28;
              final restY = (1 - unfold) * -0.06;
              final eased = Curves.easeOutCubic.transform(unfold);
              final matrix = Matrix4.identity()
                ..setEntry(3, 2, 0.0012)
                ..rotateX(restX * (1 - eased) + _pointerTiltX)
                ..rotateY(restY * (1 - eased) + _pointerTiltY);
              return Transform(
                transform: matrix,
                alignment: Alignment.center,
                child: child,
              );
            },
          ),
          const SizedBox(height: AppSpacing.sm),
          _buildHintBar(context),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Feature theatre — two anchored stories over the blueprint field.
  // ---------------------------------------------------------------------------

  Widget _buildFeatureTheatre(BuildContext context, {required bool compact}) {
    final tokens = context.appTokens;
    final isIndonesian = CreativeStudioLocalizations.of(context).isIndonesian;

    return Container(
      key: _featureSectionKey,
      color: tokens.panel.withValues(alpha: 0.55),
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
                  visual: LandingFeatureVideo(
                    slug: 'connectors',
                    title: isIndonesian ? 'Hubungkan gagasan' : 'Connect ideas',
                    description: isIndonesian
                        ? 'Tarik panah antar frame — keputusan dan alur menjadi terbaca.'
                        : 'Draw arrows between frames — decisions and flows read at a glance.',
                    playLabel: isIndonesian
                        ? 'Putar video Menghubungkan gagasan'
                        : 'Play video: Connect ideas',
                    pauseLabel: isIndonesian
                        ? 'Jeda video Menghubungkan gagasan'
                        : 'Pause video: Connect ideas',
                    unavailableLabel: isIndonesian
                        ? 'Video tidak dapat dimuat.'
                        : 'Video unavailable.',
                  ),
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
                  visual: LandingFeatureVideo(
                    slug: 'frames-layers',
                    title: isIndonesian ? 'Frame & layer' : 'Frames & layers',
                    description: isIndonesian
                        ? 'Susun frame bersarang, atur warnanya, dan buka panel layer untuk melihat strukturnya.'
                        : 'Nest frames, tint them, and open the layers panel to see the structure.',
                    playLabel: isIndonesian
                        ? 'Putar video Frame dan layer'
                        : 'Play video: Frames and layers',
                    pauseLabel: isIndonesian
                        ? 'Jeda video Frame dan layer'
                        : 'Pause video: Frames and layers',
                    unavailableLabel: isIndonesian
                        ? 'Video tidak dapat dimuat.'
                        : 'Video unavailable.',
                  ),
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
                                fontSize: 34,
                                height: 1.08,
                                letterSpacing:
                                    AppTypography.landingHeroTracking,
                              ),
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xl * 3),
                    firstStory,
                    SizedBox(height: AppSpacing.xl * 4),
                    secondStory,
                    SizedBox(height: AppSpacing.xl * 4),
                    _buildFeatureVideoGrid(context, narrow: narrow),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  /// Per-feature clips recorded from the real app on a local guest
  /// profile. Every card is a genuine screen recording of the working
  /// feature — no mockups, no fabricated results.
  Widget _buildFeatureVideoGrid(BuildContext context, {required bool narrow}) {
    final tokens = context.appTokens;
    final isIndonesian = CreativeStudioLocalizations.of(context).isIndonesian;

    ({
      String slug,
      String titleEn,
      String titleId,
      String descEn,
      String descId,
    })
    card(String slug, String en, String id, String descEn, String descId) =>
        (slug: slug, titleEn: en, titleId: id, descEn: descEn, descId: descId);

    final cards = <({String slug, String titleEn, String titleId, String descEn, String descId})>[
      card(
        'canvas-basics',
        'Start anywhere on the canvas',
        'Mulai dari mana saja di kanvas',
        'Frames, flyouts, and tools — the board is ready before you are.',
        'Frame, flyout, dan tool — papan siap sebelum kamu mulai.',
      ),
      card(
        'canvas-search',
        'Find anything on the board',
        'Temukan apa saja di papan',
        'Search the canvas by text and jump straight to the node.',
        'Cari di kanvas berdasarkan teks dan lompat langsung ke node-nya.',
      ),
      card(
        'freehand-drawing',
        'Sketch right on the board',
        'Sketsa langsung di papan',
        'Brush strokes land on the canvas like ink on paper.',
        'Goresan brush mendarat di kanvas seperti tinta di kertas.',
      ),
      card(
        'drawing-studio',
        'Drawing Paper Studio',
        'Studio Kertas Gambar',
        'A dedicated paper workspace with size, opacity, and stabilizer.',
        'Ruang kertas khusus dengan ukuran, opasitas, dan stabilizer.',
      ),
      card(
        'charts',
        'Charts on the board',
        'Chart di papan',
        'Turn numbers into a chart you can edit in place.',
        'Ubah angka menjadi chart yang bisa kamu edit di tempat.',
      ),
      card(
        'mermaid',
        'Mermaid diagrams, live',
        'Diagram Mermaid, langsung',
        'Write Mermaid code and watch the diagram render.',
        'Tulis kode Mermaid dan lihat diagramnya ter-render.',
      ),
      card(
        'document-blocks',
        'Document blocks',
        'Blok dokumen',
        'Drop a document block on the board and open it in a full editor.',
        'Letakkan blok dokumen di papan dan buka di editor lengkap.',
      ),
      card(
        'present-mode',
        'Present mode',
        'Mode presentasi',
        'Present the board fullscreen, one frame at a time.',
        'Presentasikan papan fullscreen, satu frame setiap kali.',
      ),
      card(
        'planning-nodes',
        'Planning nodes',
        'Node perencanaan',
        'To-do lists and tables keep the plan next to the ideas.',
        'Daftar to-do dan tabel menjaga rencana tetap di samping ide.',
      ),
      card(
        'history-undo',
        'Undo and redo',
        'Undo dan redo',
        'One keystroke back, one forward — the board keeps up.',
        'Satu keystroke kembali, satu maju — papan mengikuti.',
      ),
      card(
        'capture-inbox',
        'Capture inbox',
        'Kotak tangkapan',
        'Catch a thought now, place it on a canvas when ready.',
        'Tangkap ide sekarang, tempatkan di kanvas saat siap.',
      ),
      card(
        'notes-writing',
        'Private notes vault',
        'Vault catatan pribadi',
        'Your notes live privately on this device — create a page in one click.',
        'Catatanmu hidup pribadi di perangkat ini — buat halaman dalam satu klik.',
      ),
      card(
        'appearance',
        'Make it yours',
        'Sesuaikan dengan gayamu',
        'Palettes, corner radius, and scaling — tune the studio live.',
        'Palet, radius sudut, dan skala — atur studio secara langsung.',
      ),
      card(
        'ai-panel',
        'AI panel',
        'Panel AI',
        'Your own endpoint, your own model — configure it when ready.',
        'Endpoint milikmu, model milikmu — konfigurasikan kapan siap.',
      ),
      card(
        'guest-save-prompt',
        'No account needed to start',
        'Tanpa akun untuk memulai',
        'Start as a guest — your board saves on this device.',
        'Mulai sebagai tamu — papanmu tersimpan di perangkat ini.',
      ),
      card(
        'sign-in-form',
        'Sign in when you are ready',
        'Masuk saat kamu siap',
        'Pick up your visual work where you left off.',
        'Lanjutkan pekerjaan visualmu dari tempat terakhir.',
      ),
      card(
        'project-library',
        'Project library',
        'Pustaka proyek',
        'Your local canvas projects in one place. Search by name, sort, and filter by Active, Archived, or Trash.',
        'Semua proyek canvas lokalmu di satu tempat. Cari berdasarkan nama, urutkan, dan saring menurut Aktif, Arsip, atau Sampah.',
      ),
      card(
        'onboarding-dialog',
        'Work locally first',
        'Bekerja lokal terlebih dahulu',
        'Create and edit projects on this device even when cloud services are unavailable — start blank or from a template.',
        'Buat dan edit proyek di perangkat ini meskipun layanan cloud tidak tersedia — mulai dari kosong atau template.',
      ),
      card(
        'quick-capture',
        'Command palette (Ctrl+K)',
        'Palette perintah (Ctrl+K)',
        'The command palette opens from the keyboard — jump to any canvas action without hunting through menus.',
        'Palette perintah terbuka dari keyboard — lompat ke aksi kanvas mana pun tanpa berburu di menu.',
      ),
      card(
        'import-dialog',
        'Import a diagram or document',
        'Impor diagram atau dokumen',
        'Paste Mermaid code, preview the node and asset counts, then import onto this canvas — locally in your browser.',
        'Tempel kode Mermaid, pratinjau jumlah node dan asetnya, lalu impor ke kanvas ini — lokal di browsermu.',
      ),
      card(
        'components',
        'Reusable components',
        'Komponen reusable',
        'Press K to place a master on the board, then publish it and insert instances from the Component Library.',
        'Tekan K untuk menaruh master di papan, lalu publikasikan dan sisipkan instansinya dari Pustaka Komponen.',
      ),
      card(
        'math-swatches',
        'Math and color swatches',
        'Matematika dan swatch warna',
        'Math formulas and color swatches drop straight onto the board — no account needed.',
        'Rumus matematika dan swatch warna langsung mendarat di papan — tanpa perlu akun.',
      ),
      card(
        'engage-activities',
        'Engage activities',
        'Aktivitas engagement',
        'A team poll and a spinner wheel you can spin — inserted and run locally on this board.',
        'Poll tim dan roda spinner yang bisa kamu putar — disisipkan dan berjalan lokal di papan ini.',
      ),
      card(
        'inspect-handoff',
        'Inspect and hand off',
        'Inspect dan serahkan',
        'Inspect any selection and hand it off as CSS, Flutter, SVG, or JSON.',
        'Inspect seleksi mana pun dan serahkan sebagai CSS, Flutter, SVG, atau JSON.',
      ),
      card(
        'export-center',
        'Export center',
        'Pusat export',
        'Choose what to export — the current canvas, a selection, or a frame — and a format like PNG, SVG, or JSON, right in the browser.',
        'Pilih yang akan diexport — kanvas saat ini, seleksi, atau frame — dan format seperti PNG, SVG, atau JSON, langsung di browser.',
      ),
      card(
        'canvas-chrome',
        'Bookmarks and precision',
        'Bookmark dan presisi',
        'Viewport bookmarks save named camera positions, and precision settings bring back rulers and grid — the chrome that keeps big boards tidy.',
        'Bookmark viewport menyimpan posisi kamera bernama, dan pengaturan presisi mengembalikan ruler dan grid — chrome yang menjaga papan besar tetap rapi.',
      ),
      card(
        'project-templates',
        'Start from a template',
        'Mulai dari template',
        'Choose a structured starter, or use the advanced wizard to name your project and pick a template — creation stays on this device.',
        'Pilih starter terstruktur, atau pakai wizard lanjutan untuk memberi nama proyek dan memilih template — pembuatan tetap di perangkat ini.',
      ),
      card(
        'notes-templates-trash',
        'Notes templates and trash',
        'Template dan sampah catatan',
        'Create a reusable Markdown template with {{date}} tokens — deleted notes stay restorable from Trash. Guest notes never leave this browser.',
        'Buat template Markdown reusable dengan token {{date}} — catatan terhapus tetap bisa dipulihkan dari Sampah. Catatan tamu tidak pernah meninggalkan browser ini.',
      ),
      card(
        'media-cards',
        'Images on the board',
        'Gambar di papan',
        'Drop an image onto the board and it lands as a card you can resize and crop.',
        'Taruh gambar di papan dan gambar itu menjadi kartu yang bisa kamu ubah ukuran dan potong.',
      ),
      card(
        'pdf-viewer',
        'PDFs, read on the board',
        'PDF, dibaca di papan',
        'Attach a PDF and read it right on the card — then open it in the full viewer.',
        'Lampirkan PDF dan baca langsung di kartunya — lalu buka di penampil penuh.',
      ),
      card(
        'asset-library-local',
        'Asset Library, on-device',
        'Pustaka aset, di perangkat',
        'The Asset Library ships ready-made graphics you can insert onto the canvas with one click — and they stay on this device.',
        'Pustaka Aset menyediakan grafis siap pakai yang bisa kamu sisipkan ke kanvas dengan satu klik — dan tetap di perangkat ini.',
      ),
      card(
        'notes-graph',
        'Knowledge graph',
        'Graf pengetahuan',
        'Your notes become nodes, and [[wiki-links]] become edges between them — filter by tag or note and explore how ideas connect.',
        'Catatanmu menjadi node, dan tautan [[wiki]] menjadi edge di antaranya — saring berdasarkan tag atau catatan dan jelajahi cara ide-ide terhubung.',
      ),
      card(
        'language-switch',
        'English and Bahasa Indonesia',
        'Bahasa Inggris dan Bahasa Indonesia',
        'The whole interface is available in English and Bahasa Indonesia.',
        'Seluruh antarmuka tersedia dalam Bahasa Inggris dan Bahasa Indonesia.',
      ),
      card(
        'model3d',
        'Interactive 3D on the board',
        '3D interaktif di papan',
        'Import a .glb file and see it live right on the canvas — open it in the 3D Studio when you want more room.',
        'Impor file .glb dan lihat langsung di kanvas — buka di 3D Studio saat kamu membutuhkan ruang lebih.',
      ),
      card(
        'embed-map',
        'Maps and embeds',
        'Peta dan embed',
        'Embed a video right on the board — or pin a real map location and pan and zoom it in place.',
        'Sematkan video langsung di papan — atau sematkan lokasi peta nyata dan geser serta zoom di tempat.',
      ),
    ];

    Widget buildCard(
      ({
        String slug,
        String titleEn,
        String titleId,
        String descEn,
        String descId,
      })
      item,
    ) {
      final title = isIndonesian ? item.titleId : item.titleEn;
      return LandingFeatureVideo(
        key: ValueKey('landing-feature-video-card-${item.slug}'),
        slug: item.slug,
        title: title,
        description: isIndonesian ? item.descId : item.descEn,
        playLabel: isIndonesian
            ? 'Putar video $title'
            : 'Play video: ${item.titleEn}',
        pauseLabel: isIndonesian
            ? 'Jeda video $title'
            : 'Pause video: ${item.titleEn}',
        unavailableLabel: isIndonesian
            ? 'Video tidak dapat dimuat.'
            : 'Video unavailable.',
      );
    }

    final columns = narrow ? 1 : 2;
    final rows = <Widget>[];
    for (var i = 0; i < cards.length; i += columns) {
      final slice = cards.sublist(i, (i + columns).clamp(0, cards.length));
      rows.add(
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var j = 0; j < slice.length; j++) ...[
              Expanded(child: buildCard(slice[j])),
              if (j < slice.length - 1)
                const SizedBox(width: AppSpacing.xl * 2),
            ],
          ],
        ),
      );
      if (i + columns < cards.length) {
        rows.add(const SizedBox(height: AppSpacing.xl * 3));
      }
    }

    return Column(
      key: const ValueKey('landing-feature-videos-section'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Text(
              isIndonesian
                  ? 'Lihat setiap fitur bekerja.'
                  : 'See every feature at work.',
              style: Theme.of(context).textTheme.headlineMedium!.copyWith(
                color: tokens.text,
                fontWeight: FontWeight.w700,
                fontSize: 30,
                height: 1.12,
                letterSpacing: AppTypography.landingHeroTracking,
              ),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.xl * 2),
        ...rows,
      ],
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

  // ---------------------------------------------------------------------------
  // Manifest footer — the close, set as one token panel.
  // ---------------------------------------------------------------------------

  Widget _buildManifestFooter(BuildContext context) {
    final tokens = context.appTokens;
    final isIndonesian = CreativeStudioLocalizations.of(context).isIndonesian;
    final compact = MediaQuery.sizeOf(context).width < 640;
    final startButton = UiButton(
      key: const ValueKey('landing-footer-start-creating'),
      size: UiButtonSize.md,
      prefix: Icon(shadcn.LucideIcons.arrowRight, size: AppIconSize.compact),
      semanticsLabel: isIndonesian
          ? 'Mulai membuat di workspace'
          : 'Start creating in the workspace',
      onPressed: () => openWorkspaceCanvas(context),
      child: Text(isIndonesian ? 'Mulai membuat' : 'Start creating'),
    );

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1280),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            compact ? AppSpacing.lg : AppSpacing.xl * 2,
            AppSpacing.xl * 3,
            compact ? AppSpacing.lg : AppSpacing.xl * 2,
            AppSpacing.xl * 4,
          ),
          child: Container(
            padding: EdgeInsets.all(
              compact ? AppSpacing.xl : AppSpacing.xl * 2,
            ),
            decoration: BoxDecoration(
              color: tokens.panelElevated,
              borderRadius: BorderRadius.circular(tokens.panelRadius),
              border: Border.all(color: tokens.panelBorder),
              boxShadow: AppShadows.popover(
                tokens,
                dark: Theme.of(context).brightness == Brightness.dark,
              ),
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
            fontSize: 26,
            height: 1.12,
            letterSpacing: AppTypography.landingHeroTracking,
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

  // ---------------------------------------------------------------------------
  // Live theme configuration dock (same providers Settings uses).
  // ---------------------------------------------------------------------------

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

/// Colossal outlined VARIAN wordmark — the stage's graphic thesis.
/// Stroke-only type over the blueprint field; value comes from the
/// token border color, never a hardcoded hue.
class _ColossalWordmark extends StatelessWidget {
  final AppTokens tokens;

  const _ColossalWordmark({required this.tokens});

  @override
  Widget build(BuildContext context) {
    final strokeColor = tokens.selection.withValues(alpha: 0.55);
    // Size by measured text width so VARIAN always fits one line at any
    // viewport (no clipped overflow), capped at a colossal display size.
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        var fontSize = 420.0;
        TextStyle styleFor(double size) => TextStyle(
          fontFamily: AppTypography.primaryFamily,
          fontFamilyFallback: AppTypography.primaryFallback,
          fontSize: size,
          fontWeight: FontWeight.w800,
          height: 0.9,
          letterSpacing: -fontSize * 0.02,
        );
        final painter = TextPainter(
          text: TextSpan(text: 'VARIAN', style: styleFor(fontSize)),
          textDirection: TextDirection.ltr,
          maxLines: 1,
        )..layout();
        if (painter.width > maxWidth && painter.width > 0) {
          fontSize = (fontSize * maxWidth / painter.width).clamp(48.0, 420.0);
        }
        painter.dispose();
        // Purely theatrical type: keep it out of the accessibility tree so
        // screen-reader users only hear the real brand text in the top bar.
        return ExcludeSemantics(
          child: SizedBox(
            width: double.infinity,
            child: Text(
              'VARIAN',
              textAlign: TextAlign.center,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.visible,
              style: styleFor(fontSize).copyWith(
                foreground: Paint()
                  ..style = PaintingStyle.stroke
                  ..strokeWidth = math.max(1.2, fontSize * 0.006)
                  ..color = strokeColor,
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Blueprint drafting field painted behind the whole landing: a fine
/// token grid with a soft accent wash near the horizon. All colors
/// come from [AppTokens], so palette changes re-draft the field live.
class _BlueprintFieldPainter extends CustomPainter {
  final AppTokens tokens;

  const _BlueprintFieldPainter(this.tokens);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final fill = Paint()..color = tokens.canvas;
    canvas.drawRect(Offset.zero & size, fill);

    // Full-strength token grid at drafting-board density: perceptible as
    // material at shipping sizes without inventing a non-token hue.
    final gridPaint = Paint()
      ..color = tokens.canvasGrid
      ..strokeWidth = 1;
    const step = 40.0;
    final path = Path();
    for (double x = 0; x <= size.width; x += step) {
      path.moveTo(x, 0);
      path.lineTo(x, size.height);
    }
    for (double y = 0; y <= size.height; y += step) {
      path.moveTo(0, y);
      path.lineTo(size.width, y);
    }
    canvas.drawPath(path, gridPaint);

    // Accent wash pooled along the lower third — the stage floor.
    final washTop = size.height * 0.62;
    final washPaint = Paint()
      ..shader =
          LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              tokens.selection.withValues(alpha: 0),
              tokens.selection.withValues(alpha: 0.10),
              tokens.selection.withValues(alpha: 0.16),
            ],
            stops: const [0, 0.55, 1],
          ).createShader(
            Rect.fromLTWH(0, washTop, size.width, size.height - washTop),
          );
    canvas.drawRect(
      Rect.fromLTWH(0, washTop, size.width, size.height - washTop),
      washPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _BlueprintFieldPainter oldDelegate) =>
      oldDelegate.tokens != tokens;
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
