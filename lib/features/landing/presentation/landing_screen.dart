import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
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
import 'package:varian/features/canvas/presentation/widgets/canvas_bezel_chrome.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_services.dart';

import 'docs_screen.dart';
import 'kinetic_mark.dart';
import 'landing_motion.dart';
import 'landing_orbit.dart';
import 'landing_showcase.dart';

class LandingScreen extends ConsumerStatefulWidget {
  const LandingScreen({super.key});

  @override
  ConsumerState<LandingScreen> createState() => _LandingScreenState();
}

class _LandingScreenState extends ConsumerState<LandingScreen>
    with SingleTickerProviderStateMixin {
  final _scrollController = ScrollController();
  final _canvasDemoKey = GlobalKey();
  final _featureSectionKey = GlobalKey();
  final _topKey = GlobalKey();
  bool _configureOpen = true;

  late final TabController _tabs;
  final _travel = ValueNotifier<double>(-1);
  final _bezelLatchController = CanvasBezelLatchController();

  @override
  void initState() {
    super.initState();
    _tabs = TabController(
      length: 5,
      vsync: this,
      animationDuration: AppMotion.smooth,
    );
    _scrollController.addListener(_syncScroll);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _tabs.dispose();
    _travel.dispose();
    _bezelLatchController.dispose();
    super.dispose();
  }

  double _offset(GlobalKey key) {
    final box = key.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return 0;
    return RenderAbstractViewport.of(box).getOffsetToReveal(box, 0).offset;
  }

  void _syncScroll() {
    if (!mounted ||
        !_scrollController.hasClients ||
        _scrollController.positions.length != 1) {
      return;
    }
    final pixels = _scrollController.offset;
    final gallery = _offset(_featureSectionKey);
    // Do not fetch the ring of posters until the showcase approaches.
    _travel.value =
        pixels + _scrollController.position.viewportDimension * 1.35 < gallery
        ? -1
        : math.max(0, pixels - gallery);
    final threshold =
        pixels + _scrollController.position.viewportDimension * .25;
    final index = threshold >= gallery
        ? 2
        : threshold >= _offset(_canvasDemoKey)
        ? 1
        : 0;
    if (_tabs.index != index) _tabs.animateTo(index);
  }

  void _scrollTo(GlobalKey key) {
    _tabs.animateTo(
      key == _topKey
          ? 0
          : key == _canvasDemoKey
          ? 1
          : 2,
    );
    revealLandingDestination(context, () {
      if (!mounted ||
          !_scrollController.hasClients ||
          _scrollController.positions.length != 1) {
        return;
      }
      _scrollController.jumpTo(
        _offset(key).clamp(0.0, _scrollController.position.maxScrollExtent),
      );
      _syncScroll();
    });
  }

  void _openPage(int index, String path) {
    _tabs.animateTo(index);
    revealLandingDestination(context, () async {
      if (!mounted) return;
      if (index == 3) {
        context.go(path);
      } else {
        await context.push(path);
        _syncScroll();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final signedIn = isSignedInUser(ref.watch(authUserProvider).asData?.value);
    final id = CreativeStudioLocalizations.of(context).isIndonesian;
    final compact = MediaQuery.sizeOf(context).width < 960;
    final condensed =
        compact ||
        MediaQuery.sizeOf(context).width < 1280 ||
        MediaQuery.textScalerOf(context).scale(16) > 19;
    final bezelPalette = CanvasBezelPalette.ofSurface(
      context,
      AppTokens.exhibitPaper,
      preferredForeground: AppTokens.exhibitInk,
    );

    final scrollContent = LayoutBuilder(
      builder: (context, constraints) {
        return NotificationListener<ScrollMetricsNotification>(
          onNotification: (event) {
            if (event.depth == 0) {
              WidgetsBinding.instance.addPostFrameCallback(
                (_) => _syncScroll(),
              );
            }
            return false;
          },
          child: SingleChildScrollView(
            controller: _scrollController,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Tour(
                  key: _topKey,
                  scroll: _scrollController,
                  viewport: constraints.biggest,
                  onExplore: () => _scrollTo(_canvasDemoKey),
                ),
                _ExhibitDivider(compact: compact),
                ColoredBox(
                  color: AppTokens.exhibitPaper,
                  child: Center(
                    child: Container(
                      key: _canvasDemoKey,
                      constraints: const BoxConstraints(maxWidth: 1344),
                      padding: EdgeInsets.fromLTRB(
                        compact ? 16 : 48,
                        compact ? 48 : 72,
                        compact ? 16 : 48,
                        compact ? 48 : 68,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            runSpacing: 16,
                            children: [
                              _sectionTitle(
                                id ? 'Coba kanvasnya.' : 'Try the canvas.',
                                compact,
                              ),
                              _exhibitPrimaryPill(
                                key: const ValueKey(
                                  'landing-hero-start-creating',
                                ),
                                label: id ? 'Mulai membuat' : 'Start creating',
                                onPressed: () => openWorkspaceCanvas(context),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 640),
                            child: Text(
                              id
                                  ? 'Edit contoh di bawah. Buka ruang kerja untuk membuat dan menyimpan papan sendiri.'
                                  : 'Edit this example. Open the workspace to create and save your own board.',
                              style: TextStyle(
                                color: AppTokens.exhibitInk.withValues(
                                  alpha: 0.72,
                                ),
                                fontSize: compact ? 15.5 : 17,
                                height: 1.5,
                                fontFamily: AppTypography.primaryFamily,
                              ),
                            ),
                          ),
                          const SizedBox(height: 28),
                          _buildCanvasDemo(context, compact: compact),
                          const SizedBox(height: 20),
                          Wrap(
                            spacing: 12,
                            runSpacing: 12,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            alignment: WrapAlignment.spaceBetween,
                            children: [
                              _buildConfigurePanel(context),
                              OutlinedButton.icon(
                                key: const ValueKey('landing-open-settings'),
                                style: OutlinedButton.styleFrom(
                                  backgroundColor: AppTokens.exhibitPaper,
                                  foregroundColor: AppTokens.exhibitInk,
                                  side: BorderSide(
                                    color: AppTokens.exhibitInk.withValues(
                                      alpha: 0.32,
                                    ),
                                    width: 1.2,
                                  ),
                                  shape: const StadiumBorder(),
                                  minimumSize: const Size(0, 44),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 18,
                                  ),
                                  textStyle: const TextStyle(
                                    fontFamily: AppTypography.primaryFamily,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 14,
                                  ),
                                ),
                                onPressed: () =>
                                    context.push('/settings/appearance'),
                                icon: const Icon(
                                  shadcn.LucideIcons.settings,
                                  size: 17,
                                ),
                                label: Text(
                                  id
                                      ? 'Pengaturan tampilan'
                                      : 'Appearance settings',
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                _ExhibitDivider(compact: compact, flipped: true),
                LandingShowcase(
                  key: _featureSectionKey,
                  travel: _travel,
                  viewport: constraints.biggest,
                  id: id,
                ),
                ColoredBox(
                  color: AppTokens.exhibitPaper,
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: compact ? 20 : 54,
                      vertical: 64,
                    ),
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      runSpacing: 24,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          id ? 'Buat papan Anda.' : 'Start your own board.',
                          style: TextStyle(
                            fontSize: compact ? 36 : 56,
                            fontWeight: FontWeight.w500,
                            letterSpacing: AppTypography.exhibitSectionTracking,
                            color: AppTokens.exhibitInk,
                          ),
                        ),
                        FilledButton.icon(
                          key: const ValueKey('landing-footer-start-creating'),
                          style: FilledButton.styleFrom(
                            backgroundColor: AppTokens.exhibitInk,
                            foregroundColor: AppTokens.exhibitPaper,
                            minimumSize: const Size(140, 52),
                            shape: const StadiumBorder(),
                            padding: const EdgeInsets.symmetric(horizontal: 26),
                            textStyle: const TextStyle(
                              fontFamily: AppTypography.primaryFamily,
                              fontWeight: FontWeight.w600,
                              fontSize: 16,
                            ),
                          ),
                          onPressed: () => openWorkspaceCanvas(context),
                          iconAlignment: IconAlignment.end,
                          icon: const Icon(
                            shadcn.LucideIcons.arrowUpRight,
                            size: 19,
                          ),
                          label: Text(id ? 'Mulai membuat' : 'Start creating'),
                        ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: compact ? 16 : 48,
                    vertical: 48,
                  ),
                  child: const VarianWordmark(),
                ),
              ],
            ),
          ),
        );
      },
    );

    return Scaffold(
      key: const ValueKey('landing-surface'),
      backgroundColor: AppTokens.exhibitPaper,
      body: LandingTrail(
        child: SafeArea(
          child: CanvasBezelPaletteScope(
            palette: bezelPalette,
            child: condensed
                ? Stack(
                    fit: StackFit.expand,
                    children: [
                      Column(
                        children: [
                          _header(id, signedIn, compact),
                          Expanded(child: scrollContent),
                        ],
                      ),
                      const Positioned.fill(
                        child: CanvasBezelPerimeterOverlay(),
                      ),
                    ],
                  )
                : CanvasBezelLatchScope(
                    controller: _bezelLatchController,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Listener(
                          behavior: HitTestBehavior.translucent,
                          onPointerDown: (_) =>
                              _bezelLatchController.collapseAll(),
                          child: Column(
                            children: [
                              const SizedBox(height: 44.0),
                              Expanded(child: scrollContent),
                            ],
                          ),
                        ),
                        const Positioned.fill(
                          child: CanvasBezelPerimeterOverlay(),
                        ),
                        ..._buildDesktopBezelChrome(
                          context,
                          id: id,
                          signedIn: signedIn,
                        ),
                      ],
                    ),
                  ),
          ),
        ),
      ),
    );
  }

  List<({String label, VoidCallback action, String key})> _landingNavLinks(
    bool id,
    bool signedIn,
  ) => [
    (
      label: id ? 'Kanvas langsung' : 'Live canvas',
      action: () => _scrollTo(_canvasDemoKey),
      key: 'landing-canvas-link',
    ),
    (
      label: id ? 'Fitur' : 'Features',
      action: () => _scrollTo(_featureSectionKey),
      key: 'landing-features',
    ),
    (
      label: id ? 'Panduan' : 'Docs',
      action: () => _openPage(3, '/docs'),
      key: 'landing-docs',
    ),
    if (signedIn)
      (
        label: id ? 'Proyek saya' : 'My projects',
        action: () => _openPage(4, '/library'),
        key: 'landing-return-projects',
      )
    else
      (
        label: id ? 'Masuk' : 'Sign in',
        action: () => _openPage(
          4,
          '/auth?returnTo=${Uri.encodeComponent(landingReturnPath)}',
        ),
        key: 'landing-sign-in',
      ),
  ];

  List<Widget> _buildDesktopBezelChrome(
    BuildContext context, {
    required bool id,
    required bool signedIn,
  }) {
    final links = _landingNavLinks(id, signedIn);
    final palette = CanvasBezelPalette.of(context);
    final viewport = MediaQuery.sizeOf(context);
    final maxRightWidth = math.max(320.0, viewport.width * 0.78);
    const lipHeight = 44.0;
    const pocketButtonHeight = 34.0;

    return [
      Positioned(
        top: 0,
        left: 0,
        child: Listener(
          behavior: HitTestBehavior.opaque,
          child: CanvasBezelLiquidReveal(
            key: const ValueKey('landing-bezel-reveal-top-left'),
            anchor: CanvasBezelEdgeAnchor.top,
            cornerAlignment: Alignment.topLeft,
            silhouetteLabel: 'VARIAN',
            featureTickCount: 2,
            child: CanvasBezelConcaveCorner(
              location: CanvasBezelCornerLocation.topLeft,
              fixedHeight: lipHeight,
              padding: const EdgeInsets.only(
                left: CanvasBezelMetrics.thickness + AppSpacing.xxs,
                right: AppSpacing.sm,
              ),
              child: TextButton(
                onPressed: () => _scrollTo(_topKey),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  minimumSize: const Size(44, lipHeight),
                  foregroundColor: AppTokens.exhibitInk,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const VarianBrandMark(size: 20),
                    const SizedBox(width: AppSpacing.xxs),
                    Icon(
                      shadcn.LucideIcons.chevronRight,
                      size: 13,
                      color: palette.foregroundMuted,
                    ),
                    const SizedBox(width: AppSpacing.xxs),
                    const Text(
                      'Varian',
                      style: TextStyle(
                        fontSize: 15,
                        letterSpacing: AppTypography.exhibitTitleTracking,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
      Positioned(
        top: 0,
        right: 0,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxRightWidth),
          child: Listener(
            behavior: HitTestBehavior.opaque,
            child: CanvasBezelLiquidReveal(
              key: const ValueKey('landing-bezel-reveal-top-right'),
              anchor: CanvasBezelEdgeAnchor.top,
              cornerAlignment: Alignment.topRight,
              silhouetteLabel: 'NAV',
              featureTickCount: 5,
              child: CanvasBezelConcaveCorner(
                location: CanvasBezelCornerLocation.topRight,
                fixedHeight: lipHeight,
                padding: const EdgeInsets.only(
                  left: AppSpacing.sm,
                  right: CanvasBezelMetrics.thickness + AppSpacing.xxs,
                ),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: SizedBox(
                    height: lipHeight,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TabBar(
                          controller: _tabs,
                          isScrollable: true,
                          splashBorderRadius: BorderRadius.circular(22),
                          tabAlignment: TabAlignment.start,
                          labelPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                          ),
                          labelColor: AppTokens.exhibitInk,
                          unselectedLabelColor: AppTokens.exhibitInk.withValues(
                            alpha: 0.72,
                          ),
                          labelStyle: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            fontFamily: AppTypography.primaryFamily,
                          ),
                          unselectedLabelStyle: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w500,
                            fontFamily: AppTypography.primaryFamily,
                          ),
                          indicatorSize: TabBarIndicatorSize.tab,
                          indicator: ShapeDecoration(
                            color: palette.hoverFill,
                            shape: const StadiumBorder(),
                          ),
                          dividerHeight: 0,
                          onTap: (i) {
                            if (i == 0) {
                              _scrollTo(_topKey);
                            } else {
                              links[i - 1].action();
                            }
                          },
                          tabs: [
                            Tab(
                              key: const ValueKey('landing-home'),
                              height: lipHeight,
                              text: id ? 'Beranda' : 'Home',
                            ),
                            for (final link in links)
                              Tab(
                                key: ValueKey(link.key),
                                height: lipHeight,
                                text: link.label,
                              ),
                          ],
                        ),
                        const GuideLanguageButton(color: AppTokens.exhibitInk),
                        const SizedBox(width: 4),
                        FilledButton.icon(
                          key: const ValueKey('landing-start-creating'),
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xffeaeaea),
                            foregroundColor: AppTokens.exhibitInk,
                            minimumSize: const Size(0, 36),
                            shape: const StadiumBorder(),
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.only(left: 14, right: 6),
                          ),
                          onPressed: () => openWorkspaceCanvas(context),
                          iconAlignment: IconAlignment.end,
                          icon: const CircleAvatar(
                            radius: 13,
                            backgroundColor: Colors.white,
                            child: Icon(
                              shadcn.LucideIcons.arrowUpRight,
                              color: AppTokens.exhibitInk,
                              size: 14,
                            ),
                          ),
                          label: Text(
                            id ? 'Mulai membuat' : 'Start creating',
                            maxLines: 1,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
      Positioned(
        left: 0,
        top: lipHeight + AppSpacing.md,
        bottom: AppSpacing.md,
        child: Align(
          alignment: Alignment.centerLeft,
          child: Listener(
            behavior: HitTestBehavior.opaque,
            child: CanvasBezelLiquidReveal(
              key: const ValueKey('landing-bezel-reveal-left'),
              anchor: CanvasBezelEdgeAnchor.left,
              cornerAlignment: Alignment.centerLeft,
              silhouetteLabel: 'JUMP',
              featureTickCount: 5,
              child: CanvasBezelConcaveSidePocket(
                side: SidebarPanelSide.left,
                children: [
                  CanvasBezelPocketButton(
                    side: SidebarPanelSide.left,
                    tooltip: id ? 'Beranda' : 'Overview',
                    semanticsLabel: id ? 'Beranda' : 'Overview',
                    icon: const Icon(shadcn.LucideIcons.compass),
                    visualHeight: pocketButtonHeight,
                    onPressed: () => _scrollTo(_topKey),
                  ),
                  CanvasBezelPocketButton(
                    side: SidebarPanelSide.left,
                    tooltip: id ? 'Kanvas langsung' : 'Live canvas',
                    semanticsLabel: id ? 'Kanvas langsung' : 'Live canvas',
                    icon: const Icon(shadcn.LucideIcons.layoutGrid),
                    visualHeight: pocketButtonHeight,
                    onPressed: () => _scrollTo(_canvasDemoKey),
                  ),
                  CanvasBezelPocketButton(
                    side: SidebarPanelSide.left,
                    tooltip: id ? 'Fitur' : 'Features',
                    semanticsLabel: id ? 'Fitur' : 'Features',
                    icon: const Icon(shadcn.LucideIcons.layers),
                    visualHeight: pocketButtonHeight,
                    onPressed: () => _scrollTo(_featureSectionKey),
                  ),
                  Container(
                    width: 14,
                    height: 2,
                    margin: const EdgeInsets.only(left: 12, top: 3, bottom: 3),
                    decoration: BoxDecoration(
                      color: palette.foreground.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                  ),
                  CanvasBezelPocketButton(
                    side: SidebarPanelSide.left,
                    tooltip: id ? 'Panduan' : 'Docs',
                    semanticsLabel: id ? 'Panduan' : 'Docs',
                    icon: const Icon(shadcn.LucideIcons.bookOpen),
                    visualHeight: pocketButtonHeight,
                    onPressed: () => _openPage(3, '/docs'),
                  ),
                  CanvasBezelPocketButton(
                    side: SidebarPanelSide.left,
                    tooltip: id ? 'Tampilan' : 'Appearance',
                    semanticsLabel: id ? 'Tampilan' : 'Appearance',
                    icon: const Icon(shadcn.LucideIcons.palette),
                    visualHeight: pocketButtonHeight,
                    onPressed: () => context.push('/settings/appearance'),
                  ),
                  CanvasBezelPocketButton(
                    side: SidebarPanelSide.left,
                    tooltip: id ? 'Buka kanvas' : 'Open canvas',
                    semanticsLabel: id ? 'Buka kanvas' : 'Open canvas',
                    icon: const Icon(shadcn.LucideIcons.arrowUpRight),
                    visualHeight: pocketButtonHeight,
                    onPressed: () => openWorkspaceCanvas(context),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ];
  }

  Widget _header(bool id, bool signedIn, bool compact) {
    final links = _landingNavLinks(id, signedIn);
    final tiny =
        MediaQuery.sizeOf(context).width < 568 ||
        MediaQuery.textScalerOf(context).scale(16) > 19;
    final shortLabel =
        MediaQuery.sizeOf(context).width < 480 ||
        MediaQuery.textScalerOf(context).scale(16) > 19;
    // The full TabBar only fits at wide widths; below 1280 the condensed
    // menu keeps the header inside the viewport at large text scales.
    final condensed =
        compact ||
        MediaQuery.sizeOf(context).width < 1280 ||
        MediaQuery.textScalerOf(context).scale(16) > 19;
    return Container(
      height: 58,
      margin: EdgeInsets.fromLTRB(
        compact ? 12 : MediaQuery.sizeOf(context).width * .042,
        10,
        compact ? 12 : MediaQuery.sizeOf(context).width * .042,
        6,
      ),
      decoration: ShapeDecoration(
        color: AppTokens.exhibitPaper,
        shape: StadiumBorder(
          side: BorderSide(
            color: AppTokens.exhibitInk.withValues(alpha: 0.14),
            width: AppBorder.thin,
          ),
        ),
      ),
      padding: EdgeInsets.only(left: tiny ? 6 : 20, right: tiny ? 0 : 10),
      child: Row(
        children: [
          TextButton.icon(
            onPressed: () => _scrollTo(_topKey),
            icon: VarianBrandMark(size: tiny ? 28 : 34),
            style: TextButton.styleFrom(
              padding: EdgeInsets.zero,
              minimumSize: const Size(44, 48),
              foregroundColor: AppTokens.exhibitInk,
            ),
            label: tiny
                ? const SizedBox.shrink()
                : const Text(
                    'Varian',
                    style: TextStyle(
                      fontSize: 18,
                      letterSpacing: AppTypography.exhibitTitleTracking,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
          ),
          const Spacer(),
          if (!condensed)
            TabBar(
              controller: _tabs,
              isScrollable: true,
              splashBorderRadius: BorderRadius.circular(24),
              tabAlignment: TabAlignment.start,
              labelPadding: const EdgeInsets.symmetric(horizontal: 15),
              labelColor: AppTokens.exhibitInk,
              unselectedLabelColor: AppTokens.exhibitInk,
              labelStyle: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                fontFamily: AppTypography.primaryFamily,
              ),
              indicatorSize: TabBarIndicatorSize.tab,
              indicator: const ShapeDecoration(
                color: Color(0xffeeeeec),
                shape: StadiumBorder(),
              ),
              dividerHeight: 0,
              onTap: (i) {
                if (i == 0) {
                  _scrollTo(_topKey);
                } else {
                  links[i - 1].action();
                }
              },
              tabs: [
                Tab(
                  key: const ValueKey('landing-home'),
                  height: 44,
                  text: id ? 'Beranda' : 'Home',
                ),
                for (final link in links)
                  Tab(key: ValueKey(link.key), height: 44, text: link.label),
              ],
            )
          else if (MediaQuery.sizeOf(context).width >= 380 &&
              MediaQuery.textScalerOf(context).scale(16) <= 17)
            SizedBox(
              width: 74,
              child: ListenableBuilder(
                listenable: _tabs,
                builder: (context, child) => TextButton(
                  onPressed: () => _scrollTo(_featureSectionKey),
                  style: TextButton.styleFrom(
                    backgroundColor: _tabs.index == 2
                        ? const Color(0xffeeeeec)
                        : Colors.transparent,
                    shape: const StadiumBorder(),
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    foregroundColor: AppTokens.exhibitInk,
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(id ? 'Fitur' : 'Features'),
                  ),
                ),
              ),
            ),
          const GuideLanguageButton(color: AppTokens.exhibitInk),
          const SizedBox(width: 6),
          ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: tiny ? MediaQuery.sizeOf(context).width - 198 : 240,
            ),
            child: FilledButton.icon(
              key: const ValueKey('landing-start-creating'),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xffeaeaea),
                foregroundColor: AppTokens.exhibitInk,
                minimumSize: const Size(0, 48),
                shape: const StadiumBorder(),
                visualDensity: VisualDensity.standard,
                padding: EdgeInsets.only(left: tiny ? 10 : 20, right: 6),
              ),
              onPressed: () => openWorkspaceCanvas(context),
              iconAlignment: IconAlignment.end,
              icon: const CircleAvatar(
                radius: 16,
                backgroundColor: Colors.white,
                child: Icon(
                  shadcn.LucideIcons.arrowUpRight,
                  color: AppTokens.exhibitInk,
                  size: 16,
                ),
              ),
              label: Text(
                shortLabel
                    ? (id ? 'Mulai' : 'Start')
                    : (id ? 'Mulai membuat' : 'Start creating'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
              ),
            ),
          ),
          if (condensed)
            PopupMenuButton<int>(
              key: const ValueKey('landing-menu'),
              icon: const Icon(
                shadcn.LucideIcons.menu,
                color: AppTokens.exhibitInk,
              ),
              onSelected: (i) => links[i].action(),
              itemBuilder: (_) => [
                for (final (i, item) in links.indexed)
                  PopupMenuItem(
                    value: i,
                    key: ValueKey(item.key),
                    child: Text(item.label),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildCanvasDemo(BuildContext context, {required bool compact}) {
    final tokens = context.appTokens;
    final previewHeight = compact ? 410.0 : 530.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RepaintBoundary(
          child: SizedBox(
            height: previewHeight + 7,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Padding(
                  padding: const EdgeInsets.all(3.5),
                  child: Container(
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: tokens.canvas,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: AppTokens.exhibitInk,
                        width: 1.4,
                      ),
                    ),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final previewSize = Size(
                          constraints.maxWidth,
                          constraints.maxHeight,
                        );
                        return MediaQuery(
                          data: MediaQuery.of(
                            context,
                          ).copyWith(size: previewSize),
                          child: CanvasScreen(
                            key: const ValueKey('landing-live-canvas'),
                            projectId: 'landing-live-canvas',
                            projectName: 'Untitled Project',
                            initialDocument: _landingDocument(
                              context,
                              previewSize,
                            ),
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
                ),
                Positioned.fill(
                  child: IgnorePointer(
                    child: ExcludeSemantics(
                      child: CustomPaint(
                        painter: _ExhibitFrameHandlesPainter(),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        _buildHintBar(context),
      ],
    );
  }

  Widget _buildConfigurePanel(BuildContext context) {
    final copy = CreativeStudioLocalizations.of(context);
    final isIndonesian = copy.isIndonesian;
    final tokens = context.appTokens;

    if (!_configureOpen) {
      return OutlinedButton.icon(
        key: const ValueKey('landing-configure-open'),
        style: OutlinedButton.styleFrom(
          backgroundColor: AppTokens.exhibitPaper,
          foregroundColor: AppTokens.exhibitInk,
          side: const BorderSide(color: AppTokens.exhibitInk, width: 1.4),
          shape: const StadiumBorder(),
          minimumSize: const Size(0, 44),
          padding: const EdgeInsets.symmetric(horizontal: 18),
          textStyle: const TextStyle(
            fontFamily: AppTypography.primaryFamily,
            fontWeight: FontWeight.w600,
            fontSize: 14,
          ),
        ),
        onPressed: () => setState(() => _configureOpen = true),
        icon: const Icon(shadcn.LucideIcons.palette, size: 17),
        label: Text(isIndonesian ? 'Tema' : 'Theme'),
      );
    }

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: tokens.panel,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppTokens.exhibitInk.withValues(alpha: 0.28),
          width: 1.2,
        ),
      ),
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
                  color: tokens.textMuted,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    isIndonesian ? 'Konfigurasi tema' : 'Theme configuration',
                    style: Theme.of(context).textTheme.bodySmall!.copyWith(
                      color: tokens.text,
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
    return Container(
      constraints: const BoxConstraints(minHeight: 44),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: AppTokens.exhibitPaper,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: AppTokens.exhibitInk.withValues(alpha: 0.22),
          width: 1.2,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            shadcn.LucideIcons.mousePointerClick,
            size: AppIconSize.compact,
            color: AppTokens.exhibitInk.withValues(alpha: 0.72),
          ),
          const SizedBox(width: AppSpacing.sm),
          Flexible(
            child: Text(
              isIndonesian
                  ? 'Geser untuk memindahkan · pilih catatan untuk mengedit'
                  : 'Drag to move · select a note to edit',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.bodySmall(
                context,
                color: AppTokens.exhibitInk.withValues(alpha: 0.8),
              ),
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
    return OutlinedButton.icon(
      key: const ValueKey('landing-open-workspace'),
      style: OutlinedButton.styleFrom(
        backgroundColor: AppTokens.exhibitPaper,
        foregroundColor: AppTokens.exhibitInk,
        side: const BorderSide(color: AppTokens.exhibitInk, width: 1.4),
        shape: const StadiumBorder(),
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 18),
        textStyle: const TextStyle(
          fontFamily: AppTypography.primaryFamily,
          fontWeight: FontWeight.w600,
          fontSize: 14,
        ),
      ),
      onPressed: () => openWorkspaceCanvas(context),
      icon: const Icon(shadcn.LucideIcons.layers, size: 17),
      label: Text(isIndonesian ? 'Workspace' : 'Workspace'),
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
          textColor: AppTokens.paperTextureShade,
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
          labelColor: shapeFill.computeLuminance() < .18
              ? AppTokens.paperTextureHighlight
              : AppTokens.paperTextureShade,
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

Widget _sectionTitle(String text, bool compact) => Semantics(
  header: true,
  child: Text(
    text,
    style: TextStyle(
      color: AppTokens.exhibitInk,
      fontSize: compact ? 36 : 56,
      letterSpacing: AppTypography.exhibitSectionTracking,
      height: 1.06,
      fontWeight: FontWeight.w500,
      fontFamily: AppTypography.primaryFamily,
    ),
  ),
);

Widget _exhibitPrimaryPill({
  Key? key,
  required String label,
  required VoidCallback onPressed,
}) => FilledButton.icon(
  key: key,
  style: FilledButton.styleFrom(
    backgroundColor: AppTokens.exhibitBlue,
    foregroundColor: AppTokens.exhibitPaper,
    minimumSize: const Size(0, 48),
    shape: const StadiumBorder(),
    padding: const EdgeInsets.symmetric(horizontal: 22),
    textStyle: const TextStyle(
      fontFamily: AppTypography.primaryFamily,
      fontWeight: FontWeight.w600,
      fontSize: 16,
    ),
  ),
  onPressed: onPressed,
  iconAlignment: IconAlignment.end,
  icon: const Icon(shadcn.LucideIcons.arrowUpRight, size: 19),
  label: Text(label),
);

class _ExhibitDivider extends StatelessWidget {
  const _ExhibitDivider({required this.compact, this.flipped = false});

  final bool compact;
  final bool flipped;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: AppTokens.exhibitPaper,
      child: Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 1344),
          padding: EdgeInsets.symmetric(horizontal: compact ? 16 : 48),
          child: ExcludeSemantics(
            child: SizedBox(
              height: 18,
              width: double.infinity,
              child: CustomPaint(painter: _ExhibitOrbitRulePainter(flipped)),
            ),
          ),
        ),
      ),
    );
  }
}

class _ExhibitOrbitRulePainter extends CustomPainter {
  const _ExhibitOrbitRulePainter(this.flipped);

  final bool flipped;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height * 0.5;
    final hairline = Paint()
      ..color = AppTokens.exhibitInk.withValues(alpha: 0.16)
      ..strokeWidth = 1.0
      ..style = PaintingStyle.stroke;
    canvas.drawLine(Offset(0, y), Offset(size.width, y), hairline);

    final startX = size.width * (flipped ? 0.62 : 0.14);
    final span = (size.width * 0.18).clamp(72.0, 180.0);
    final endX = (startX + span).clamp(0.0, size.width - 8.0);
    final cobalt = Paint()
      ..color = AppTokens.exhibitBlue
      ..strokeWidth = 1.4
      ..style = PaintingStyle.stroke;
    canvas.drawLine(Offset(startX, y), Offset(endX, y), cobalt);

    for (final x in [startX, (startX + endX) * 0.5, endX]) {
      final handle = Rect.fromCenter(center: Offset(x, y), width: 7, height: 7);
      canvas.drawRect(handle, Paint()..color = AppTokens.exhibitPaper);
      canvas.drawRect(handle, cobalt);
    }
  }

  @override
  bool shouldRepaint(_ExhibitOrbitRulePainter old) => old.flipped != flipped;
}

class _ExhibitFrameHandlesPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    const inset = 3.5;
    final fill = Paint()..color = AppTokens.exhibitPaper;
    final stroke = Paint()
      ..color = AppTokens.exhibitBlue
      ..strokeWidth = 1.4
      ..style = PaintingStyle.stroke;
    final points = [
      const Offset(inset, inset),
      Offset(size.width - inset, inset),
      Offset(inset, size.height - inset),
      Offset(size.width - inset, size.height - inset),
    ];
    for (final center in points) {
      final handle = Rect.fromCenter(center: center, width: 7, height: 7);
      canvas.drawRect(handle, fill);
      canvas.drawRect(handle, stroke);
    }
  }

  @override
  bool shouldRepaint(_ExhibitFrameHandlesPainter old) => false;
}

class _Tour extends StatefulWidget {
  const _Tour({
    super.key,
    required this.scroll,
    required this.viewport,
    required this.onExplore,
  });
  final ScrollController scroll;
  final Size viewport;
  final VoidCallback onExplore;
  @override
  State<_Tour> createState() => _TourState();
}

class _TourState extends State<_Tour> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final id = CreativeStudioLocalizations.of(context).isIndonesian;
    final stories = id
        ? const [
            (
              'Satu kanvas bersama.',
              'Buat sketsa, hubungkan ide, dan susun rencana bersama tim.',
            ),
            (
              'Hubungkan ide.',
              'Tarik panah dari satu catatan ke catatan lain untuk memetakan alur pengguna.',
            ),
            (
              'Susun lapisan.',
              'Kelompokkan sketsa dalam bingkai dan urutkan lapisan untuk presentasi.',
            ),
            (
              'Lihat dari setiap sisi.',
              'Taruh model GLB di papan lalu putar untuk memeriksa detail desain.',
            ),
          ]
        : const [
            (
              'One shared canvas.',
              'Sketch, connect ideas and plan your next project with your team.',
            ),
            (
              'Connect the dots.',
              'Draw arrows between notes to map a user journey from start to finish.',
            ),
            (
              'Work in layers.',
              'Group sketches in frames and reorder layers to prepare a presentation.',
            ),
            (
              'Explore in 3D.',
              'Drop a GLB model on the board and rotate it to review the details.',
            ),
          ];
    final w = widget.viewport.width;
    final narrow = w < 800 || MediaQuery.textScalerOf(context).scale(16) > 20;
    final gap = narrow ? 20.0 : w * .03;
    final description = Semantics(
      liveRegion: true,
      child: AnimatedSwitcher(
        duration: AppMotion.durationFor(context, AppMotion.standard),
        child: Column(
          key: ValueKey(_index),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              header: true,
              child: Text(
                stories[_index].$1,
                style: TextStyle(
                  fontWeight: FontWeight.w500,
                  color: AppTokens.exhibitInk,
                  height: 1.06,
                  letterSpacing: narrow ? -1 : -1.55,
                  fontSize: narrow ? 32 : (w * .034).clamp(28, 55),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              stories[_index].$2,
              style: TextStyle(
                fontSize: narrow ? 16 : (w * .014).clamp(16, 22),
                color: AppTokens.exhibitInk,
                height: 1.34,
              ),
            ),
          ],
        ),
      ),
    );
    Widget step(int delta) => IconButton.outlined(
      key: ValueKey(delta < 0 ? 'tour-previous' : 'tour-next'),
      tooltip: delta < 0
          ? (id ? 'Sebelumnya' : 'Previous example')
          : (id ? 'Berikutnya' : 'Next example'),
      onPressed: () =>
          setState(() => _index = (_index + delta) % stories.length),
      style: IconButton.styleFrom(
        side: const BorderSide(color: AppTokens.exhibitInk, width: 1.4),
        foregroundColor: AppTokens.exhibitInk,
        minimumSize: Size.square(narrow ? 46 : 52),
        shape: const CircleBorder(),
      ),
      icon: Icon(
        delta < 0
            ? shadcn.LucideIcons.arrowLeft
            : shadcn.LucideIcons.arrowRight,
        size: 24,
      ),
    );
    final pager = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '0${_index + 1} / 04',
          style: TextStyle(
            fontFeatures: const [FontFeature.tabularFigures()],
            fontSize: narrow ? 15 : 19,
            color: AppTokens.exhibitInk,
            fontWeight: FontWeight.w500,
          ),
        ),
        SizedBox(width: narrow ? 12 : 24),
        step(-1),
        const SizedBox(width: 12),
        step(1),
      ],
    );
    final cue = AnimatedBuilder(
      animation: widget.scroll,
      builder: (context, child) {
        final opacity =
            widget.scroll.hasClients && widget.scroll.positions.length == 1
            ? (1 - widget.scroll.offset / 120).clamp(0.0, 1.0)
            : 1.0;
        return IgnorePointer(
          ignoring: opacity == 0,
          child: Opacity(opacity: opacity, child: child),
        );
      },
      child: TextButton.icon(
        key: const ValueKey('landing-scroll-cue'),
        onPressed: widget.onExplore,
        style: TextButton.styleFrom(
          foregroundColor: AppTokens.exhibitInk,
          minimumSize: const Size(0, 48),
        ),
        iconAlignment: IconAlignment.end,
        icon: const Icon(shadcn.LucideIcons.arrowDown, size: 20),
        label: Text(id ? 'Jelajahi' : 'Explore'),
      ),
    );
    final mark = SizedBox(
      height: narrow ? 220 : 320,
      child: KineticMark(
        focusBottomInset: 0,
        slide: _index,
        scroll: widget.scroll,
        label: id ? 'Putar objek 3D' : 'Rotate 3D object',
      ),
    );
    final story = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [description, const SizedBox(height: 24), pager],
    );
    return Column(
      children: [
        SizedBox(
          width: double.infinity,
          height: math.max(340, widget.viewport.height - 106),
          child: LandingOrbit(scroll: widget.scroll, id: id),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(gap, 12, gap, 32),
          child: Row(
            children: [
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(text: id ? 'Ruang kerja\n' : 'Visual canvas\n'),
                      TextSpan(
                        text: id ? 'visual bersama' : 'and local notes',
                        style: const TextStyle(color: Color(0xff72726e)),
                      ),
                    ],
                  ),
                  style: TextStyle(
                    color: AppTokens.exhibitInk,
                    fontSize: narrow ? 21 : 29,
                    height: 1.02,
                    letterSpacing: AppTypography.exhibitTitleTracking,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              cue,
            ],
          ),
        ),
        const _ExhibitDivider(compact: true),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: gap, vertical: 64),
          child: Column(
            children: [
              Text(
                id
                    ? 'Satu ruang untuk\nsemua ide Anda.'
                    : 'One space for\nall your ideas.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: AppTokens.exhibitInk,
                  fontWeight: FontWeight.w500,
                  fontSize: (w * .067).clamp(40, 102),
                  height: 1,
                  letterSpacing: narrow ? -2 : -5,
                ),
              ),
              const SizedBox(height: 44),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1100),
                child: narrow
                    ? Column(
                        children: [mark, const SizedBox(height: 24), story],
                      )
                    : Row(
                        children: [
                          Expanded(child: mark),
                          const SizedBox(width: 48),
                          Expanded(child: story),
                        ],
                      ),
              ),
            ],
          ),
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
