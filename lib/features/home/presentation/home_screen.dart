import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'dart:async';
import 'dart:math' as math show Random, max;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:varian/app/responsive.dart';
import 'package:varian/app/runtime_environment.dart';
import 'package:varian/app/localization/app_localizations.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/app/widgets/varian_logo.dart';
import 'package:varian/data/local/local_storage_service.dart';
import 'package:varian/data/local/durable/project_session.dart';
import 'package:varian/data/remote/supabase_service.dart';
import 'package:varian/domain/models/cloud_project_deletion.dart';
import 'package:varian/domain/models/document.dart';
import 'package:varian/domain/models/collaboration.dart';
import 'package:varian/features/home/presentation/widgets/backend_settings_dialog.dart';
import 'package:varian/features/home/presentation/widgets/collaboration_profile_dialog.dart';
import 'package:varian/features/templates/data/diagram_templates.dart';
import 'package:varian/features/templates/domain/project_template.dart';
import 'package:varian/features/templates/presentation/template_picker_dialog.dart';
import 'package:varian/features/templates/presentation/project_template_wizard_dialog.dart';
import 'package:varian/features/onboarding/presentation/onboarding_dialog.dart';
import 'package:varian/features/onboarding/state/onboarding_provider.dart';
import '../../auth/state/auth_provider.dart';
import '../../auth/state/auth_recovery.dart';
import '../../canvas/presentation/widgets/canvas_bezel_chrome.dart';
import '../../canvas/state/autosave_controller.dart';
import '../../capture/presentation/capture_inbox_panel.dart';
import '../../notes/domain/workspace_note.dart';
import '../../notes/state/workspace_notes_provider.dart';
import '../state/home_provider.dart';
import 'widgets/cloud_project_deletion_dialog.dart';
import 'widgets/home_library_widgets.dart';
import 'widgets/library_empty_state.dart';
import 'widgets/note_deck_card.dart';
import 'widgets/project_card.dart';
import 'widgets/project_grid_layout.dart';
import 'widgets/trash_deck_card.dart';

enum ProjectSort { lastModified, name, created }

enum NoteSort { lastModified, name, created }

enum _LibraryView {
  everything('Everything'),
  spaces('Spaces'),
  notes('Notes'),
  trash('Trash');

  const _LibraryView(this.label);
  final String label;
}

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  late final TextEditingController _searchController;
  final CanvasBezelLatchController _bezelLatchController =
      CanvasBezelLatchController();
  _LibraryView _view = _LibraryView.spaces;
  bool _showFilters = false;
  bool _inboxExpanded = false;
  final _inboxKey = GlobalKey();

  void _showInbox() {
    setState(() {
      _view = _LibraryView.notes;
      _inboxExpanded = true;
    });
    _ensureTrashLoaded();
    _ensureNoteBodiesHydrated();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final panel = _inboxKey.currentContext;
      if (panel != null) {
        unawaited(
          Scrollable.ensureVisible(
            panel,
            duration: AppMotion.durationFor(panel, AppMotion.smooth),
            curve: AppMotion.smoothCurve,
          ),
        );
      }
    });
  }

  int _noteSeed = 0;

  /// Stable shuffle for the notes deck: seed 0 keeps the newest-first
  /// order; each shuffle advances the seed and re-rolls deterministically.
  List<WorkspaceNote> _shuffledNotes(List<WorkspaceNote> notes, int seed) {
    if (seed <= 0 || notes.length < 2) return notes;
    // Membership-stable seed: based on ids (not list length) so adding or
    // removing a note does not silently re-roll the existing deck.
    var membership = 0;
    for (final note in notes) {
      membership = (membership * 31 + note.id.hashCode) & 0x7fffffff;
    }
    var attempt = seed;
    List<WorkspaceNote> shuffled;
    do {
      shuffled = List<WorkspaceNote>.of(notes);
      final random = math.Random(attempt * 7919 + membership);
      for (var i = shuffled.length - 1; i > 0; i--) {
        final j = random.nextInt(i + 1);
        final tmp = shuffled[i];
        shuffled[i] = shuffled[j];
        shuffled[j] = tmp;
      }
      attempt++;
    } while (_sameNoteOrder(shuffled, notes) && attempt < seed + 64);
    return shuffled;
  }

  static bool _sameNoteOrder(List<WorkspaceNote> a, List<WorkspaceNote> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].id != b[i].id) return false;
    }
    return true;
  }

  String? _trashLoadedAccountId;
  String? _hydratedAccountId;

  /// Selected trash ids for bulk restore/delete. Keyed as `space:<id>` /
  /// `note:<id>` so a space and a note can never collide. Pruned whenever
  /// the trash contents change underneath (restore/delete/refresh).
  final Set<String> _trashSelection = {};

  void _ensureTrashLoaded() {
    final accountId = ref.read(workspaceNotesProvider).accountId;
    if (accountId == null || _trashLoadedAccountId == accountId) return;
    _trashLoadedAccountId = accountId;
    unawaited(ref.read(workspaceNotesProvider.notifier).loadTrash());
    // Also pick up deletes made elsewhere in this session.
    unawaited(
      ref.read(workspaceNotesProvider.notifier).load().then((_) {
        if (mounted) {
          unawaited(ref.read(workspaceNotesProvider.notifier).loadTrash());
        }
      }),
    );
  }

  void _ensureNoteBodiesHydrated() {
    final state = ref.read(workspaceNotesProvider);
    final accountId = state.accountId;
    if (accountId == null || state.notes.isEmpty) return;
    if (_hydratedAccountId == accountId) return;
    final needsBody = state.notes.any(
      (note) => note.deletedAt == null && !note.hasMarkdownContent,
    );
    if (!needsBody) {
      _hydratedAccountId = accountId;
      return;
    }
    _hydratedAccountId = accountId;
    unawaited(ref.read(workspaceNotesProvider.notifier).hydrateAllNoteBodies());
  }

  String _query = '';
  ProjectSort _sort = ProjectSort.lastModified;
  NoteSort _noteSort = NoteSort.lastModified;
  bool _firstFrameReady = false;
  String? _cloudDeletionStatusAccountId;
  final Map<String, CloudProjectDeletionResult> _cloudDeletionStatuses = {};

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(ref.read(homeProjectsProvider.notifier).loadProjects());
      unawaited(_maybeShowOnboarding());
      setState(() => _firstFrameReady = true);
    });
  }

  Future<void> _maybeShowOnboarding() async {
    if (isFlutterTestEnvironmentRuntime) return;
    final onboarding = ref.read(onboardingProvider.notifier);
    await onboarding.load();
    if (!mounted ||
        !ref.read(onboardingProvider).shouldShow ||
        ref.read(authCallbackCoordinatorProvider).status !=
            AuthCallbackStatus.idle) {
      return;
    }
    await Future<void>.delayed(Duration.zero);
    if (!mounted ||
        !ref.read(onboardingProvider).shouldShow ||
        ref.read(authCallbackCoordinatorProvider).status !=
            AuthCallbackStatus.idle) {
      return;
    }
    await showOnboardingDialog(context);
  }

  @override
  void dispose() {
    _bezelLatchController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final loadedProjects = ref.watch(homeProjectsProvider);
    final projectsAsync = _firstFrameReady
        ? loadedProjects
        : const AsyncValue<List<LocalProjectMetadata>>.loading();
    final selectedStatus = ref.watch(homeProjectStatusProvider);
    final user = ref.watch(authUserProvider).asData?.value;
    final signedIn = isSignedInUser(user);
    if (_cloudDeletionStatusAccountId != user?.id) {
      _cloudDeletionStatusAccountId = user?.id;
      _cloudDeletionStatuses.clear();
    }
    final localizations = CreativeStudioLocalizations.of(context);
    final tokens = context.appTokens;
    final compactHeader = AppResponsive.isNarrow(context);
    final librarySurface = Color.alphaBlend(
      tokens.text.withValues(alpha: .035),
      tokens.canvas,
    );
    final bezelPalette = CanvasBezelPalette.ofSurface(context, librarySurface);

    final mark = Semantics(
      label: 'Creative Workstation',
      child: const VarianBrandMark(size: 22),
    );
    final projectsList = projectsAsync.asData?.value ?? const [];

    Widget compactBarActions() => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        UiIconButton(
          icon: LucideIcons.layoutGrid,
          tooltip: 'Back to Canvas',
          onPressed: () => context.go('/'),
        ),
        UiIconButton(
          icon: LucideIcons.inbox,
          tooltip: 'Capture Inbox',
          onPressed: _showInbox,
        ),
        UiIconButton(
          icon: LucideIcons.refreshCw,
          tooltip: localizations.homeRefreshProjects,
          onPressed: () =>
              ref.read(homeProjectsProvider.notifier).loadProjects(),
        ),
        const WorkspaceHelpButton(),
        const UiThemeModeButton(),
        UiMenuButton<String>(
          buttonKey: const ValueKey('home-more-actions'),
          tooltip: localizations.homeMoreActions,
          icon: LucideIcons.ellipsis,
          items: [
            if (signedIn)
              UiMenuAction<String>(
                value: 'join',
                label: localizations.homeJoinCollaborationRoom,
                icon: LucideIcons.users,
              ),
            UiMenuAction<String>(
              value: 'backend',
              label: localizations.homeBackendIntegrations,
              icon: LucideIcons.settings,
            ),
            if (signedIn)
              UiMenuAction<String>(
                value: 'profile',
                label: localizations.homeEditCollaborationProfile,
                icon: LucideIcons.circleUser,
              ),
            UiMenuAction<String>(
              value: 'auth',
              label: !signedIn
                  ? localizations.homeSignInToCollaborate
                  : localizations.homeSignOut,
              icon: !signedIn ? LucideIcons.logIn : LucideIcons.logOut,
            ),
          ],
          onSelected: (action) {
            switch (action) {
              case 'join':
                if (signedIn) _joinRoom(context);
              case 'backend':
                showUiDialog(
                  context: context,
                  builder: (_) => const BackendSettingsDialog(),
                );
              case 'profile':
                if (signedIn) showCollaborationProfileDialog(context);
              case 'auth':
                if (!signedIn) {
                  context.push('/auth');
                } else {
                  unawaited(_signOut(context));
                }
            }
          },
        ),
      ],
    );

    final libraryContent = projectsAsync.when(
      loading: () => const UiLoadingState(),
      error: (err, _) => _buildLoadError(context, err),
      data: (projects) => _buildLibrary(
        context,
        projects,
        selectedStatus,
        user,
        showInlineChrome: compactHeader,
      ),
    );

    return Scaffold(
      backgroundColor: librarySurface,
      body: SafeArea(
        child: CanvasBezelPaletteScope(
          palette: bezelPalette,
          child: compactHeader
              ? Stack(
                  fit: StackFit.expand,
                  children: [
                    Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.md,
                          ),
                          child: Row(
                            children: [
                              mark,
                              const Spacer(),
                              compactBarActions(),
                            ],
                          ),
                        ),
                        Expanded(child: libraryContent),
                      ],
                    ),
                    const Positioned.fill(child: CanvasBezelPerimeterOverlay()),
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
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 52),
                          child: libraryContent,
                        ),
                      ),
                      const Positioned.fill(
                        child: CanvasBezelPerimeterOverlay(),
                      ),
                      ..._buildDesktopBezelChrome(
                        context,
                        localizations: localizations,
                        signedIn: signedIn,
                        projects: projectsList,
                        selectedStatus: selectedStatus,
                        mark: mark,
                      ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }

  List<Widget> _buildDesktopBezelChrome(
    BuildContext context, {
    required CreativeStudioLocalizations localizations,
    required bool signedIn,
    required List<LocalProjectMetadata> projects,
    required ProjectStatus selectedStatus,
    required Widget mark,
  }) {
    final palette = CanvasBezelPalette.of(context);
    final tokens = context.appTokens;
    final viewportSize = MediaQuery.sizeOf(context);
    final concaveSpan = viewportSize.width < AppBreakpoints.compact
        ? 14.0
        : CanvasBezelMetrics.concaveSpan;
    final maxSideHeight = math.max(
      180.0,
      viewportSize.height -
          CanvasBezelMetrics.topLipHeight -
          AppControlSize.minimumHitTarget -
          AppSpacing.xl,
    );
    const pocketButtonHeight = 34.0;

    return [
      Positioned(
        top: 0,
        left: 0,
        child: Listener(
          behavior: HitTestBehavior.opaque,
          child: CanvasBezelLiquidReveal(
            key: const ValueKey('home-bezel-reveal-top-left'),
            anchor: CanvasBezelEdgeAnchor.top,
            cornerAlignment: Alignment.topLeft,
            silhouetteLabel: 'VARIAN',
            featureTickCount: 2,
            child: CanvasBezelConcaveCorner(
              location: CanvasBezelCornerLocation.topLeft,
              fixedHeight: CanvasBezelMetrics.topLipHeight,
              concaveSpan: concaveSpan,
              padding: const EdgeInsets.only(
                left: CanvasBezelMetrics.thickness + AppSpacing.xxs,
                right: AppSpacing.sm,
              ),
              child: Tooltip(
                message: 'Back to Canvas',
                child: InkWell(
                  onTap: () => context.go('/'),
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                  child: SizedBox(
                    height: CanvasBezelMetrics.topLipHeight,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Transform.scale(scale: 0.85, child: mark),
                        const SizedBox(width: AppSpacing.xxs),
                        Icon(
                          LucideIcons.chevronRight,
                          size: 13,
                          color: palette.foregroundMuted,
                        ),
                        const SizedBox(width: AppSpacing.xxs),
                        Text(
                          'varian',
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(
                                color: palette.foreground,
                                letterSpacing:
                                    AppTypography.sidebarBrandTracking,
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
        top: 0,
        right: 0,
        child: Listener(
          behavior: HitTestBehavior.opaque,
          child: CanvasBezelLiquidReveal(
            key: const ValueKey('home-bezel-reveal-top-right'),
            anchor: CanvasBezelEdgeAnchor.top,
            cornerAlignment: Alignment.topRight,
            silhouetteLabel: 'VIEWS',
            featureTickCount: 4,
            hasActiveIndicator: _view != _LibraryView.spaces,
            child: CanvasBezelConcaveCorner(
              location: CanvasBezelCornerLocation.topRight,
              fixedHeight: CanvasBezelMetrics.topLipHeight,
              concaveSpan: concaveSpan,
              padding: const EdgeInsets.only(
                left: AppSpacing.sm,
                right: CanvasBezelMetrics.thickness + AppSpacing.xxs,
              ),
              child: SizedBox(
                height: CanvasBezelMetrics.topLipHeight,
                child: _buildViewTabs(context, bezelCompact: true),
              ),
            ),
          ),
        ),
      ),
      Positioned(
        left: 0,
        top: CanvasBezelMetrics.topLipHeight + AppSpacing.md,
        bottom: AppControlSize.minimumHitTarget + AppSpacing.md,
        child: Align(
          alignment: Alignment.centerLeft,
          child: Listener(
            behavior: HitTestBehavior.opaque,
            child: CanvasBezelLiquidReveal(
              key: const ValueKey('home-bezel-reveal-left'),
              anchor: CanvasBezelEdgeAnchor.left,
              cornerAlignment: Alignment.centerLeft,
              silhouetteLabel: 'TOOLS',
              featureTickCount: 5,
              hasActiveIndicator: _view == _LibraryView.notes && _inboxExpanded,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: maxSideHeight),
                child: SingleChildScrollView(
                  child: CanvasBezelConcaveSidePocket(
                    side: SidebarPanelSide.left,
                    children: [
                      CanvasBezelPocketButton(
                        side: SidebarPanelSide.left,
                        tooltip: 'Back to Canvas',
                        semanticsLabel: 'Back to Canvas',
                        icon: const Icon(LucideIcons.layoutGrid),
                        visualHeight: pocketButtonHeight,
                        onPressed: () => context.go('/'),
                      ),
                      CanvasBezelPocketButton(
                        side: SidebarPanelSide.left,
                        tooltip: 'Capture Inbox',
                        semanticsLabel: 'Capture Inbox',
                        selected: _view == _LibraryView.notes && _inboxExpanded,
                        icon: const Icon(LucideIcons.inbox),
                        visualHeight: pocketButtonHeight,
                        onPressed: _showInbox,
                      ),
                      CanvasBezelPocketButton(
                        side: SidebarPanelSide.left,
                        tooltip: localizations.homeRefreshProjects,
                        semanticsLabel: localizations.homeRefreshProjects,
                        icon: const Icon(LucideIcons.refreshCw),
                        visualHeight: pocketButtonHeight,
                        onPressed: () => ref
                            .read(homeProjectsProvider.notifier)
                            .loadProjects(),
                      ),
                      Container(
                        width: 14,
                        height: 2,
                        margin: const EdgeInsets.only(
                          left: 12,
                          top: 3,
                          bottom: 3,
                        ),
                        decoration: BoxDecoration(
                          color: palette.foreground.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                        ),
                      ),
                      WorkspaceHelpButton(
                        triggerBuilder: (_, controller, tooltip) =>
                            CanvasBezelPocketButton(
                              key: const ValueKey('workspace-help-button'),
                              side: SidebarPanelSide.left,
                              tooltip: tooltip,
                              semanticsLabel: tooltip,
                              selected: controller.isOpen,
                              icon: const Icon(LucideIcons.circleHelp),
                              visualHeight: pocketButtonHeight,
                              onPressed: () => controller.isOpen
                                  ? controller.close()
                                  : controller.open(),
                            ),
                      ),
                      UiThemeModeButton(
                        buttonBuilder: (_, tooltip, onPressed) =>
                            CanvasBezelPocketButton(
                              side: SidebarPanelSide.left,
                              tooltip: tooltip,
                              semanticsLabel: tooltip,
                              icon: const Icon(LucideIcons.paintbrush),
                              visualHeight: pocketButtonHeight,
                              onPressed: onPressed,
                            ),
                      ),
                      if (signedIn)
                        CanvasBezelPocketButton(
                          side: SidebarPanelSide.left,
                          tooltip: localizations.homeJoinCollaborationRoom,
                          semanticsLabel:
                              localizations.homeJoinCollaborationRoom,
                          icon: const Icon(LucideIcons.users),
                          visualHeight: pocketButtonHeight,
                          onPressed: () => _joinRoom(context),
                        ),
                      CanvasBezelPocketButton(
                        side: SidebarPanelSide.left,
                        tooltip: localizations.homeBackendIntegrations,
                        semanticsLabel: localizations.homeBackendIntegrations,
                        icon: const Icon(LucideIcons.settings),
                        visualHeight: pocketButtonHeight,
                        onPressed: () => showUiDialog(
                          context: context,
                          builder: (_) => const BackendSettingsDialog(),
                        ),
                      ),
                      if (signedIn)
                        CanvasBezelPocketButton(
                          side: SidebarPanelSide.left,
                          tooltip: localizations.homeEditCollaborationProfile,
                          semanticsLabel:
                              localizations.homeEditCollaborationProfile,
                          icon: const Icon(LucideIcons.circleUser),
                          visualHeight: pocketButtonHeight,
                          onPressed: () =>
                              showCollaborationProfileDialog(context),
                        ),
                      CanvasBezelPocketButton(
                        side: SidebarPanelSide.left,
                        tooltip: !signedIn
                            ? localizations.homeSignInToCollaborate
                            : localizations.homeSignOut,
                        semanticsLabel: !signedIn
                            ? localizations.homeSignInToCollaborate
                            : localizations.homeSignOut,
                        icon: Icon(
                          !signedIn ? LucideIcons.logIn : LucideIcons.logOut,
                        ),
                        visualHeight: pocketButtonHeight,
                        onPressed: !signedIn
                            ? () => context.push('/auth')
                            : () => unawaited(_signOut(context)),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
      Positioned(
        left: 0,
        right: 0,
        bottom: 0,
        child: Align(
          alignment: Alignment.bottomCenter,
          child: Listener(
            behavior: HitTestBehavior.opaque,
            child: CanvasBezelLiquidReveal(
              key: const ValueKey('home-bezel-reveal-bottom'),
              anchor: CanvasBezelEdgeAnchor.bottom,
              cornerAlignment: Alignment.bottomCenter,
              silhouetteLabel: 'WORKSPACE',
              featureTickCount: 4,
              hasActiveIndicator: _showFilters || _hasFilters,
              forceExpanded: _showFilters || _hasFilters,
              child: Padding(
                padding: const EdgeInsets.only(
                  bottom: CanvasBezelMetrics.thickness,
                ),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    const Positioned(
                      left: -15,
                      bottom: 0,
                      child: CanvasBezelDockCradleWing(isLeft: true),
                    ),
                    const Positioned(
                      right: -15,
                      bottom: 0,
                      child: CanvasBezelDockCradleWing(isLeft: false),
                    ),
                    UiOverlayHeaderScope(
                      foreground: palette.foreground,
                      foregroundMuted: palette.foregroundMuted,
                      accentForeground: palette.activeForeground,
                      surfaceTint: palette.bezelFill,
                      borderColor: palette.innerBorder,
                      child: AppFloatingBar(
                        clipContent: false,
                        color: palette.bezelFill,
                        border: Border.all(color: Colors.transparent, width: 0),
                        boxShadow: const [],
                        borderRadius: BorderRadius.vertical(
                          top: Radius.circular(tokens.panelRadius),
                          bottom: Radius.zero,
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.sm,
                          vertical: AppSpacing.xxs,
                        ),
                        child: _buildIntroActions(
                          context,
                          projects,
                          selectedStatus,
                          bezelDocked: true,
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
    ];
  }

  Widget _buildLoadError(BuildContext context, Object _) {
    final tokens = context.appTokens;
    final copy = CreativeStudioLocalizations.of(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: UiSurface(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: tokens.danger.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Icon(
                  LucideIcons.cloud,
                  color: tokens.danger,
                  size: AppControlSize.compact,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                copy.projectLibraryUnavailable,
                textAlign: TextAlign.center,
                style: Theme.of(
                  context,
                ).textTheme.titleMedium!.copyWith(fontWeight: FontWeight.w500),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                copy.projectLibraryUnavailableDescription,
                style: AppTypography.body(context, color: tokens.textMuted),
                textAlign: TextAlign.center,
              ),
              const AppDivider(
                variant: AppDividerVariant.small,
                alignment: Alignment.center,
                padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
              ),
              UiButton(
                onPressed: () =>
                    ref.read(homeProjectsProvider.notifier).loadProjects(),
                prefix: const Icon(LucideIcons.refreshCw),
                child: Text(copy.retry),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLibrary(
    BuildContext context,
    List<LocalProjectMetadata> projects,
    ProjectStatus selectedStatus,
    User? user, {
    required bool showInlineChrome,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact =
            AppResponsive.isNarrow(context) || constraints.maxWidth < 680;
        final pagePadding = AppResponsive.pagePadding(context);
        return SingleChildScrollView(
          padding: pagePadding.copyWith(bottom: AppSpacing.lg),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: AppBreakpoints.wide),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (showInlineChrome) ...[
                    _buildViewTabs(context),
                    const SizedBox(height: AppSpacing.xl),
                  ] else
                    const SizedBox(height: 24.0),
                  _buildIntro(
                    context,
                    compact,
                    projects,
                    selectedStatus,
                    showActions: showInlineChrome,
                  ),
                  Divider(
                    color: context.appTokens.panelBorder,
                    height: AppSpacing.xl,
                  ),
                  // The capture panel lives at library level so its draft
                  // survives tab switches; it is only visible on Notes.
                  Visibility(
                    visible: _view == _LibraryView.notes,
                    maintainState: true,
                    child: _buildCapturePanel(),
                  ),
                  if (_view == _LibraryView.notes)
                    const SizedBox(height: AppSpacing.md),
                  if (_showFilters && _view != _LibraryView.spaces) ...[
                    _buildToolbar(context, compact),
                    const SizedBox(height: AppSpacing.md),
                  ],
                  switch (_view) {
                    _LibraryView.everything => _buildEverything(
                      context,
                      projects,
                      user,
                    ),
                    _LibraryView.spaces =>
                      _showFilters
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _buildToolbar(context, compact),
                                const SizedBox(height: AppSpacing.sm),
                                _buildStatusTabs(context, projects, user),
                              ],
                            )
                          : _buildProjectCollection(
                              context,
                              projects,
                              selectedStatus,
                              user,
                            ),
                    _LibraryView.notes => _buildNotesTab(context, user),
                    _LibraryView.trash => _buildTrashTab(context, projects),
                  },
                  if (!showInlineChrome)
                    const SizedBox(
                      height: AppControlSize.minimumHitTarget + AppSpacing.md,
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  /// Everything: one combined deck stream of spaces + notes. It uses the
  /// same search toggle and filter drawer pattern as Spaces, adapted to
  /// search both space names and note title/content.
  Widget _buildEverything(
    BuildContext context,
    List<LocalProjectMetadata> projects,
    User? user,
  ) {
    final spaces = _filterAndSort(
      projects.where((p) => p.status == ProjectStatus.active).toList(),
    );
    final state = ref.watch(workspaceNotesProvider);
    final query = _query.trim().toLowerCase();
    final notes = _filterAndSortNotes(
      state.notes
          .where(
            (note) =>
                note.deletedAt == null &&
                !state.accessPausedNoteIds.contains(note.id),
          )
          .toList(),
    );

    final copy = CreativeStudioLocalizations.of(context);
    if (spaces.isEmpty && notes.isEmpty) {
      if (query.isNotEmpty) {
        return LibraryEmptyState(
          title: copy.homeNothingMatchesTitle(query),
          message: copy.homeNothingMatchesMessage,
          icon: LucideIcons.search,
          actions: [
            UiButton(
              onPressed: _clearSearch,
              variant: UiButtonVariant.outline,
              prefix: const Icon(LucideIcons.x),
              child: Text(copy.homeClearSearchAction),
            ),
          ],
        );
      }
      return LibraryEmptyState(
        title: copy.homeQuietBeginningTitle,
        message: copy.homeQuietBeginningMessage,
        icon: LucideIcons.layoutGrid,
        actions: [
          UiButton(
            onPressed: () => _createNewProject(context),
            prefix: const Icon(LucideIcons.plus),
            child: Text(copy.homeCreateSpaceAction),
          ),
          UiButton(
            onPressed: () => GoRouter.maybeOf(context)?.go('/notes'),
            variant: UiButtonVariant.outline,
            prefix: const Icon(LucideIcons.notebookPen),
            child: Text(copy.homeOpenNotesAction),
          ),
        ],
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final availableWidth = constraints.maxWidth;
        if (!hasUsableProjectGridWidth(availableWidth)) {
          return const SizedBox.shrink();
        }
        final columns = switch (availableWidth) {
          >= 900 => 5,
          >= 580 => 3,
          >= 370 => 2,
          _ => 1,
        };
        final cardHeight = (availableWidth / columns * .68 + 42).clamp(
          166.0,
          240.0,
        );
        final durableStore = ref.watch(durableProjectStoreProvider);
        final total = spaces.length + notes.length;
        final grid = GridView.builder(
          key: const ValueKey('everything-deck-grid'),
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.only(
            top: AppSpacing.sm,
            bottom: AppSpacing.pageWide,
          ),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            mainAxisExtent: cardHeight,
            mainAxisSpacing: AppSpacing.md,
            crossAxisSpacing: AppSpacing.md,
          ),
          itemCount: total,
          itemBuilder: (context, index) {
            if (index < spaces.length) {
              final project = spaces[index];
              return ProjectCard(
                key: ValueKey(project.id),
                deck: true,
                project: project,
                durableStore: durableStore,
                onTap: () => _openProject(context, project.id, project.name),
                onDelete: () => _confirmDelete(context, project),
                onRename: (newName) => _runProjectAction(
                  context,
                  () => ref
                      .read(homeProjectsProvider.notifier)
                      .renameProject(project.id, newName),
                  successMessage: CreativeStudioLocalizations.of(
                    context,
                  ).homeDocumentRenamedSuccess,
                ),
                onTogglePinned: () => _runProjectAction(
                  context,
                  () => ref
                      .read(homeProjectsProvider.notifier)
                      .togglePinned(project.id),
                  successMessage: project.isPinned
                      ? CreativeStudioLocalizations.of(
                          context,
                        ).homeDocumentUnpinnedSuccess
                      : CreativeStudioLocalizations.of(
                          context,
                        ).homeDocumentPinnedSuccess,
                ),
                onArchive: () => _runProjectAction(
                  context,
                  () => ref
                      .read(homeProjectsProvider.notifier)
                      .archiveProject(project.id),
                  successMessage: CreativeStudioLocalizations.of(
                    context,
                  ).homeDocumentArchivedSuccess,
                ),
                onDuplicate: () => _runProjectAction(
                  context,
                  () => ref
                      .read(homeProjectsProvider.notifier)
                      .duplicateProject(project.id),
                  successMessage: CreativeStudioLocalizations.of(
                    context,
                  ).homeDocumentDuplicatedSuccess,
                ),
              );
            }
            final note = notes[index - spaces.length];
            return NoteDeckCard(
              key: ValueKey('note-${note.id}'),
              note: note,
              onTap: () => context.go('/notes/${Uri.encodeComponent(note.id)}'),
            );
          },
        );
        if (query.isEmpty) return grid;
        final copy = CreativeStudioLocalizations.of(context);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: UiButton(
                key: const ValueKey('everything-clear-query'),
                size: UiButtonSize.sm,
                variant: UiButtonVariant.outline,
                prefix: const Icon(LucideIcons.search, size: 14),
                onPressed: _clearSearch,
                child: Text('${copy.homeQueryActiveLabel}: “${_query.trim()}”'),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            grid,
          ],
        );
      },
    );
  }

  Widget _buildCapturePanel() {
    return CaptureInboxPanel(
      key: _inboxKey,
      expanded: _inboxExpanded,
      onExpansionChanged: (value) => setState(() => _inboxExpanded = value),
    );
  }

  /// Notes: capture inbox + quick entries on top, then the deck of note
  /// cards (paper-collage character of their own). Shuffle re-rolls the
  /// deck order for a serendipitous revisit.
  Widget _buildNotesTab(BuildContext context, User? user) {
    final state = ref.watch(workspaceNotesProvider);
    final copy = CreativeStudioLocalizations.of(context);
    final allNotes = state.notes
        .where(
          (note) =>
              note.deletedAt == null &&
              !state.accessPausedNoteIds.contains(note.id),
        )
        .toList();
    final notes = _filterAndSortNotes(allNotes);
    final query = _query.trim().toLowerCase();
    final ordered = _shuffledNotes(notes, _noteSeed);
    if (state.loading && notes.isEmpty) {
      return const Center(child: UiLoadingState());
    }
    if (state.error != null && notes.isEmpty) {
      return LibraryEmptyState(
        title: copy.homeNotesLoadFailedTitle,
        message: copy.homeTrashLoadFailedMessage,
        icon: LucideIcons.circleAlert,
        actions: [
          UiButton(
            variant: UiButtonVariant.outline,
            onPressed: () =>
                unawaited(ref.read(workspaceNotesProvider.notifier).load()),
            child: Text(copy.homeRetryAction),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildNotesQuickEntryRow(context),
        const SizedBox(height: AppSpacing.md),
        if (notes.isEmpty && query.isNotEmpty)
          LibraryEmptyState(
            title: copy.homeNothingMatchesTitle(_query.trim()),
            message: copy.homeNotesNothingMatchesMessage,
            icon: LucideIcons.search,
            actions: [
              UiButton(
                onPressed: _clearSearch,
                variant: UiButtonVariant.outline,
                prefix: const Icon(LucideIcons.x),
                child: Text(copy.homeClearSearchAction),
              ),
            ],
          )
        else if (notes.isEmpty)
          LibraryEmptyState(
            title: copy.homeNoNotesYetTitle,
            message: copy.homeNoNotesYetMessage,
            icon: LucideIcons.notebookPen,
            actions: [
              UiButton(
                key: const ValueKey('home-empty-open-vault'),
                onPressed: () => GoRouter.maybeOf(context)?.go('/notes'),
                prefix: const Icon(LucideIcons.notebookPen),
                child: Text(copy.homeOpenNotesVaultAction),
              ),
              UiButton(
                key: const ValueKey('home-empty-daily-note'),
                onPressed: () =>
                    GoRouter.maybeOf(context)?.go('/notes?daily=1'),
                variant: UiButtonVariant.outline,
                prefix: const Icon(LucideIcons.calendarDays),
                child: Text(copy.homeTodaysDailyNoteAction),
              ),
            ],
          )
        else ...[
          Align(
            alignment: Alignment.centerRight,
            child: UiButton(
              key: const ValueKey('home-notes-shuffle'),
              prefix: const Icon(Icons.shuffle),
              variant: UiButtonVariant.outline,
              size: UiButtonSize.sm,
              onPressed: notes.length < 2
                  ? null
                  : () => setState(() => _noteSeed++),
              child: Text(copy.homeShuffleDeckAction),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          LayoutBuilder(
            builder: (context, constraints) {
              final availableWidth = constraints.maxWidth;
              if (!hasUsableProjectGridWidth(availableWidth)) {
                return const SizedBox.shrink();
              }
              final columns = switch (availableWidth) {
                >= 900 => 5,
                >= 580 => 3,
                >= 370 => 2,
                _ => 1,
              };
              final cardHeight = (availableWidth / columns * .68 + 42).clamp(
                166.0,
                240.0,
              );
              return GridView.builder(
                key: const ValueKey('notes-deck-grid'),
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                padding: const EdgeInsets.only(
                  top: AppSpacing.sm,
                  bottom: AppSpacing.pageWide,
                ),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  mainAxisExtent: cardHeight,
                  mainAxisSpacing: AppSpacing.md,
                  crossAxisSpacing: AppSpacing.md,
                ),
                itemCount: ordered.length,
                itemBuilder: (context, index) {
                  final note = ordered[index];
                  return NoteDeckCard(
                    key: ValueKey('note-${note.id}'),
                    note: note,
                    onTap: () =>
                        context.go('/notes/${Uri.encodeComponent(note.id)}'),
                  );
                },
              );
            },
          ),
        ],
      ],
    );
  }

  /// Trash: trashed spaces + deleted notes in their own quiet deck —
  /// desaturated dashed sheets with Restore / Delete-forever actions.
  Widget _buildTrashTab(
    BuildContext context,
    List<LocalProjectMetadata> projects,
  ) {
    final state = ref.watch(workspaceNotesProvider);
    final copy = CreativeStudioLocalizations.of(context);
    final entries = trashEntriesOf(notes: state.trashNotes, projects: projects);
    // Prune selection ids whose items have left the trash (restored,
    // permanently deleted, or refreshed away) so counts never go stale.
    final entryKeys = <String>{
      for (final entry in entries) _trashSelectionKey(entry.id, entry.isNote),
    };
    if (!_trashSelection.every(entryKeys.contains)) {
      _trashSelection.removeWhere((key) => !entryKeys.contains(key));
    }
    if (state.trashLoading && entries.isEmpty) {
      return const Center(child: UiLoadingState());
    }
    if (state.trashError != null && entries.isEmpty) {
      return LibraryEmptyState(
        title: copy.homeTrashLoadFailedTitle,
        message: copy.homeTrashLoadFailedMessage,
        icon: LucideIcons.circleAlert,
        actions: [
          UiButton(
            variant: UiButtonVariant.outline,
            onPressed: () => unawaited(
              ref.read(workspaceNotesProvider.notifier).loadTrash(),
            ),
            child: Text(copy.homeRetryAction),
          ),
        ],
      );
    }
    if (entries.isEmpty) {
      return LibraryEmptyState(
        title: copy.homeTrashEmptyTitleNew,
        message: copy.homeTrashEmptyMessageNew,
        icon: LucideIcons.trash2,
        actions: [
          UiButton(
            onPressed: () => setState(() => _view = _LibraryView.spaces),
            variant: UiButtonVariant.outline,
            prefix: const Icon(LucideIcons.layoutGrid),
            child: Text(copy.homeBackToSpacesAction),
          ),
        ],
      );
    }
    final notifier = ref.read(homeProjectsProvider.notifier);
    final trashedProjects = projects
        .where((project) => project.status == ProjectStatus.trashed)
        .toList(growable: false);
    final visibleEntries = _filterAndSortTrashEntries(entries, projects, state);
    final visibleEntryKeys = <String>{
      for (final entry in visibleEntries)
        _trashSelectionKey(entry.id, entry.isNote),
    };
    if (!_trashSelection.every(entryKeys.contains)) {
      _trashSelection.removeWhere((key) => !entryKeys.contains(key));
    }
    final allSelected =
        visibleEntries.isNotEmpty &&
        visibleEntries.every(
          (entry) => _trashSelection.contains(
            _trashSelectionKey(entry.id, entry.isNote),
          ),
        );
    final tokens = context.appTokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // One bulk toolbar for the whole trash: Select all + selected count
        // on the start side, restore/delete-selected and the single
        // (merged) Empty Trash action on the end side.
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppSpacing.md,
          runSpacing: AppSpacing.sm,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                UiCheckbox(
                  key: const ValueKey('trash-select-all'),
                  value: allSelected,
                  onChange: (checked) => setState(() {
                    if (checked) {
                      // Select all covers the visible (filtered) entries;
                      // any prior selection outside the filter is kept.
                      _trashSelection.addAll(visibleEntryKeys);
                    } else {
                      _trashSelection.removeAll(visibleEntryKeys);
                    }
                  }),
                  semanticsLabel: copy.homeSelectAllAction,
                  hitTargetSize: AppControlSize.touch,
                ),
                const SizedBox(width: AppSpacing.xs),
                Text(
                  copy.homeSelectAllAction,
                  style: AppTypography.bodySmall(
                    context,
                    color: tokens.textMuted,
                  ),
                ),
                if (_trashSelection.isNotEmpty) ...[
                  const SizedBox(width: AppSpacing.sm),
                  Text(
                    '· ${copy.homeSelectedTrashCount(_trashSelection.length)}',
                    style: AppTypography.bodySmall(
                      context,
                      color: tokens.textMuted,
                    ),
                  ),
                ],
              ],
            ),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                UiButton(
                  key: const ValueKey('trash-restore-selected-button'),
                  onPressed: _trashSelection.isEmpty || state.trashLoading
                      ? null
                      : () => _restoreSelectedTrash(context, projects, state),
                  variant: UiButtonVariant.outline,
                  size: UiButtonSize.sm,
                  prefix: const Icon(LucideIcons.rotateCcw),
                  child: Text(copy.homeRestoreSelectedAction),
                ),
                UiButton(
                  key: const ValueKey('trash-delete-selected-button'),
                  onPressed: _trashSelection.isEmpty || state.trashLoading
                      ? null
                      : () => _confirmDeleteSelectedTrash(
                          context,
                          projects,
                          state,
                        ),
                  variant: UiButtonVariant.destructive,
                  size: UiButtonSize.sm,
                  prefix: const Icon(LucideIcons.trash),
                  child: Text(copy.homeDeleteSelectedAction),
                ),
                UiButton(
                  key: const ValueKey('empty-trash-button'),
                  onPressed: state.trashLoading
                      ? null
                      : () => _confirmEmptyTrashAll(
                          context,
                          trashedProjects,
                          state,
                        ),
                  variant: UiButtonVariant.destructive,
                  size: UiButtonSize.sm,
                  prefix: const Icon(LucideIcons.trash),
                  child: Text(copy.homeEmptyTrashAction),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        if (visibleEntries.isEmpty)
          LibraryEmptyState(
            title: copy.homeNothingMatchesTitle(_query.trim()),
            message: copy.homeTrashNothingMatchesMessage,
            icon: LucideIcons.search,
            actions: [
              UiButton(
                onPressed: _clearSearch,
                variant: UiButtonVariant.outline,
                prefix: const Icon(LucideIcons.x),
                child: Text(copy.homeClearSearchAction),
              ),
            ],
          )
        else
          LayoutBuilder(
            builder: (context, constraints) {
              final availableWidth = constraints.maxWidth;
              if (!hasUsableProjectGridWidth(availableWidth)) {
                return const SizedBox.shrink();
              }
              final columns = switch (availableWidth) {
                >= 900 => 5,
                >= 580 => 3,
                >= 370 => 2,
                _ => 1,
              };
              final cardHeight = (availableWidth / columns * .68 + 42).clamp(
                166.0,
                240.0,
              );
              return GridView.builder(
                key: const ValueKey('trash-deck-grid'),
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                padding: const EdgeInsets.only(
                  top: AppSpacing.sm,
                  bottom: AppSpacing.pageWide,
                ),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  mainAxisExtent: cardHeight,
                  mainAxisSpacing: AppSpacing.md,
                  crossAxisSpacing: AppSpacing.md,
                ),
                itemCount: visibleEntries.length,
                itemBuilder: (context, index) {
                  final entry = visibleEntries[index];
                  final accountId = state.accountId;
                  WorkspaceNote? foundTrashNote;
                  var canModifyNote = false;
                  if (entry.isNote) {
                    for (final candidate in state.trashNotes) {
                      if (candidate.id == entry.id) {
                        foundTrashNote = candidate;
                        break;
                      }
                    }
                    canModifyNote =
                        foundTrashNote != null &&
                        accountId != null &&
                        (foundTrashNote.projectId != null ||
                            foundTrashNote.ownerUserId == accountId);
                  }
                  final trashNote = foundTrashNote;
                  final selectionKey = _trashSelectionKey(
                    entry.id,
                    entry.isNote,
                  );
                  return TrashDeckCard(
                    key: ValueKey('trash-${entry.id}'),
                    title: entry.title,
                    subtitle: entry.subtitle,
                    isNote: entry.isNote,
                    selected: _trashSelection.contains(selectionKey),
                    onSelectionChanged: (checked) => setState(() {
                      if (checked) {
                        _trashSelection.add(selectionKey);
                      } else {
                        _trashSelection.remove(selectionKey);
                      }
                    }),
                    canRestore: entry.isNote ? canModifyNote : true,
                    canDeleteForever: entry.isNote ? canModifyNote : true,
                    onRestore: entry.isNote
                        ? (trashNote == null || !canModifyNote
                              ? () {}
                              : () async {
                                  final restored = await ref
                                      .read(workspaceNotesProvider.notifier)
                                      .restoreNote(trashNote);
                                  if (!context.mounted) return;
                                  if (!restored) {
                                    showUiToast(
                                      context,
                                      copy.homeNoteActionFailedToast,
                                      variant: UiToastVariant.error,
                                    );
                                  }
                                })
                        : () => _runProjectAction(
                            context,
                            () => notifier.restoreProject(entry.id),
                            successMessage: CreativeStudioLocalizations.of(
                              context,
                            ).homeDocumentRestoredSuccess,
                          ),
                    onDeleteForever: entry.isNote
                        ? (trashNote == null || !canModifyNote
                              ? () {}
                              : () => _confirmDeleteTrashNote(
                                  context,
                                  trashNote,
                                  accountId!,
                                ))
                        : () => _confirmDelete(
                            context,
                            projects.firstWhere((p) => p.id == entry.id),
                            permanent: true,
                          ),
                  );
                },
              );
            },
          ),
      ],
    );
  }

  String _viewLabel(_LibraryView view) {
    final copy = CreativeStudioLocalizations.of(context);
    return switch (view) {
      _LibraryView.everything => copy.homeLibraryEverythingTitle,
      _LibraryView.spaces => copy.homeLibrarySpacesTitle,
      _LibraryView.notes => copy.homeLibraryNotesTitle,
      _LibraryView.trash => copy.homeLibraryTrashTitle,
    };
  }

  void _selectView(_LibraryView view) {
    setState(() => _view = view);
    if (view == _LibraryView.trash) _ensureTrashLoaded();
    if (view == _LibraryView.notes || view == _LibraryView.everything) {
      _ensureNoteBodiesHydrated();
    }
  }

  Widget _buildViewTabs(BuildContext context, {bool bezelCompact = false}) {
    final tokens = context.appTokens;
    final palette = bezelCompact ? CanvasBezelPalette.of(context) : null;
    final tabs = Wrap(
      alignment: WrapAlignment.end,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final view in _LibraryView.values)
          Semantics(
            selected: _view == view,
            child: TextButton(
              onPressed: () => _selectView(view),
              style: TextButton.styleFrom(
                minimumSize: Size(
                  0,
                  bezelCompact
                      ? CanvasBezelMetrics.topLipHeight
                      : AppControlSize.touch,
                ),
                padding: EdgeInsets.symmetric(
                  horizontal: bezelCompact ? AppSpacing.sm : AppSpacing.md,
                ),
                foregroundColor: _view == view
                    ? (palette?.foreground ?? tokens.text)
                    : (palette?.foregroundMuted ?? tokens.textMuted),
              ),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border(
                    top: BorderSide(
                      color: _view == view ? tokens.info : Colors.transparent,
                      width: AppBorder.focus,
                    ),
                  ),
                ),
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    vertical: bezelCompact ? AppSpacing.xs : AppSpacing.sm,
                  ),
                  child: Text(
                    _viewLabel(view),
                    style: TextStyle(
                      fontSize: bezelCompact ? 12 : null,
                      fontWeight: _view == view
                          ? FontWeight.w600
                          : FontWeight.w400,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
    if (bezelCompact) return tabs;
    return Align(alignment: Alignment.centerRight, child: tabs);
  }

  Widget _buildIntroActions(
    BuildContext context,
    List<LocalProjectMetadata> projects,
    ProjectStatus selected, {
    bool bezelDocked = false,
  }) {
    final tokens = context.appTokens;
    final palette = bezelDocked ? CanvasBezelPalette.of(context) : null;
    final copy = CreativeStudioLocalizations.of(context);
    final mutedFg = palette?.foregroundMuted ?? tokens.textMuted;
    final children = <Widget>[
      if (_view == _LibraryView.spaces) ...[
        if (!_showFilters)
          UiMenuButton<ProjectStatus>(
            buttonKey: const ValueKey('home-status-menu'),
            tooltip: _statusLabel(selected),
            trigger: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${_statusLabel(selected)} (${_countFor(projects, selected)})',
                  style: AppTypography.bodySmall(context, color: mutedFg)
                      .copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                ),
                Icon(
                  LucideIcons.chevronDown,
                  size: AppIconSize.compact,
                  color: mutedFg,
                ),
              ],
            ),
            onSelected: _setStatus,
            items: [
              for (final status in ProjectStatus.values)
                UiMenuAction(
                  value: status,
                  label:
                      '${_statusLabel(status)} (${_countFor(projects, status)})',
                  icon: _statusIcon(status),
                ),
            ],
          ),
        UiIconButton(
          key: const ValueKey('home-search-toggle'),
          icon: LucideIcons.search,
          tooltip: copy.homeSearchLabel,
          selected: _showFilters || _hasFilters,
          onPressed: () => setState(() => _showFilters = !_showFilters),
        ),
      ],
      if (_view == _LibraryView.everything ||
          _view == _LibraryView.notes ||
          _view == _LibraryView.trash) ...[
        if (!_showFilters)
          UiMenuButton<NoteSort>(
            buttonKey: ValueKey('home-${_view.name}-sort-menu'),
            tooltip: _noteSortLabelText,
            trigger: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '$_noteSortLabelText (${_visibleCountForView(projects)})',
                  style: AppTypography.bodySmall(context, color: mutedFg)
                      .copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                ),
                Icon(
                  LucideIcons.chevronDown,
                  size: AppIconSize.compact,
                  color: mutedFg,
                ),
              ],
            ),
            onSelected: (value) => setState(() => _noteSort = value),
            items: [
              for (final sort in NoteSort.values)
                UiMenuAction(
                  value: sort,
                  label: _noteSortOptionLabel(sort),
                  icon: _noteSortIcon(sort),
                ),
            ],
          ),
        UiIconButton(
          key: ValueKey('home-${_view.name}-search-toggle'),
          icon: LucideIcons.search,
          tooltip: switch (_view) {
            _LibraryView.everything => copy.homeSearchAllLabel,
            _LibraryView.notes => copy.homeSearchNotesLabel,
            _LibraryView.trash => copy.homeSearchTrashLabel,
            _LibraryView.spaces => copy.homeSearchLabel,
          },
          selected: _showFilters || _hasFilters,
          onPressed: () => setState(() => _showFilters = !_showFilters),
        ),
      ],
      UiIconButton(
        icon: LucideIcons.gitBranch,
        tooltip: copy.homeTemplateAction,
        onPressed: () => _showTemplatePicker(context),
      ),
      OutlinedButton.icon(
        onPressed: () => _createNewProject(context),
        style: OutlinedButton.styleFrom(
          shape: const StadiumBorder(),
          side: BorderSide(color: tokens.panelBorder),
          backgroundColor: tokens.panelElevated,
          foregroundColor: tokens.text,
          minimumSize: Size(
            0,
            bezelDocked ? AppControlSize.compact : AppControlSize.regular,
          ),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
        ),
        icon: Icon(
          Icons.radio_button_unchecked,
          size: AppIconSize.compact,
          color: tokens.info,
        ),
        label: Text(
          'CREATE A NEW SPACE',
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: tokens.text,
            letterSpacing: AppTypography.spacedCtaTracking,
          ),
        ),
      ),
    ];

    if (bezelDocked) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const SizedBox(width: AppSpacing.xs),
            children[i],
          ],
        ],
      );
    }
    return Wrap(
      spacing: AppSpacing.xs,
      runSpacing: AppSpacing.xs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: children,
    );
  }

  Widget _buildIntro(
    BuildContext context,
    bool compact,
    List<LocalProjectMetadata> projects,
    ProjectStatus selected, {
    bool showActions = true,
  }) {
    final tokens = context.appTokens;
    final copy = CreativeStudioLocalizations.of(context);
    final title = Text(
      switch (_view) {
        _LibraryView.spaces => 'All Spaces',
        _LibraryView.everything => copy.homeProjectLibraryTitle,
        _LibraryView.notes => copy.homeLibraryNotesTitle,
        _LibraryView.trash => copy.homeLibraryTrashTitle,
      },
      style: TextStyle(
        fontFamily: 'Playfair Display',
        fontStyle: FontStyle.italic,
        fontSize: compact ? 32 : 38,
        height: 1.25,
        color: tokens.text,
      ),
    );
    if (!showActions) return title;
    final actions = _buildIntroActions(context, projects, selected);
    if (compact || MediaQuery.textScalerOf(context).scale(14) > 17) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          title,
          const SizedBox(height: AppSpacing.sm),
          actions,
        ],
      );
    }
    return Row(
      children: [
        Expanded(child: title),
        Flexible(
          flex: 2,
          child: Align(alignment: Alignment.centerRight, child: actions),
        ),
      ],
    );
  }

  Widget _buildNotesQuickEntryRow(BuildContext context) {
    final tokens = context.appTokens;
    return Wrap(
      key: const ValueKey('home-notes-quick-entry'),
      spacing: AppSpacing.xs,
      runSpacing: AppSpacing.xs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          CreativeStudioLocalizations.of(context).homeLibraryNotesTitle,
          style: AppTypography.bodySmall(context, color: tokens.textMuted),
        ),
        const SizedBox(width: AppSpacing.xs),
        UiButton(
          key: const ValueKey('home-quick-notes-vault'),
          variant: UiButtonVariant.outline,
          size: UiButtonSize.sm,
          prefix: const Icon(LucideIcons.notebookPen, size: 14),
          onPressed: () => GoRouter.maybeOf(context)?.go('/notes'),
          child: const Text('Notes Vault'),
        ),
        UiButton(
          key: const ValueKey('home-quick-daily-note'),
          variant: UiButtonVariant.outline,
          size: UiButtonSize.sm,
          prefix: const Icon(LucideIcons.calendarDays, size: 14),
          onPressed: () => GoRouter.maybeOf(context)?.go('/notes?daily=1'),
          child: const Text("Today's Daily Note"),
        ),
        UiButton(
          key: const ValueKey('home-quick-notes-graph'),
          variant: UiButtonVariant.outline,
          size: UiButtonSize.sm,
          prefix: const Icon(LucideIcons.gitFork, size: 14),
          onPressed: () => GoRouter.maybeOf(context)?.go('/notes/graph'),
          child: const Text('Knowledge Graph'),
        ),
        UiButton(
          key: const ValueKey('home-quick-notes-canvas'),
          variant: UiButtonVariant.outline,
          size: UiButtonSize.sm,
          prefix: const Icon(LucideIcons.layoutGrid, size: 14),
          onPressed: () => GoRouter.maybeOf(context)?.go('/notes/canvas'),
          child: const Text('Notes Canvas'),
        ),
      ],
    );
  }

  Widget _buildToolbar(BuildContext context, bool compact) {
    final copy = CreativeStudioLocalizations.of(context);
    final isSpaces = _view == _LibraryView.spaces;
    final search = UiTextField(
      key: ValueKey(
        isSpaces ? 'project-search-field' : '${_view.name}-search-field',
      ),
      controller: _searchController,
      label: switch (_view) {
        _LibraryView.everything => copy.homeSearchAllLabel,
        _LibraryView.notes => copy.homeSearchNotesLabel,
        _LibraryView.trash => copy.homeSearchTrashLabel,
        _LibraryView.spaces => copy.homeSearchLabel,
      },
      hint: switch (_view) {
        _LibraryView.everything => copy.homeSearchAllHint,
        _LibraryView.notes => copy.homeSearchNotesHint,
        _LibraryView.trash => copy.homeSearchTrashHint,
        _LibraryView.spaces => copy.homeSearchHint,
      },
      prefix: const Icon(LucideIcons.search),
      clearable: true,
      onChanged: (value) => setState(() => _query = value),
    );
    final sort = isSpaces
        ? UiSelect<ProjectSort>(
            key: const ValueKey('project-sort-select'),
            items: {
              copy.homeSortLastModified: ProjectSort.lastModified,
              copy.homeSortName: ProjectSort.name,
              copy.homeSortCreated: ProjectSort.created,
            },
            value: _sort,
            label: copy.homeSortLabel,
            onChanged: (value) {
              if (value != null) setState(() => _sort = value);
            },
          )
        : UiSelect<NoteSort>(
            key: ValueKey('${_view.name}-sort-select'),
            items: {
              copy.homeSortLastModified: NoteSort.lastModified,
              copy.homeSortName: NoteSort.name,
              copy.homeSortCreated: NoteSort.created,
            },
            value: _noteSort,
            label: switch (_view) {
              _LibraryView.everything => copy.homeLibrarySortLabel,
              _LibraryView.notes => copy.homeNotesSortLabel,
              _LibraryView.trash => copy.homeTrashSortLabel,
              _LibraryView.spaces => copy.homeSortLabel,
            },
            onChanged: (value) {
              if (value != null) setState(() => _noteSort = value);
            },
          );
    final clear = UiButton(
      key: ValueKey(
        _view == _LibraryView.spaces
            ? 'clear-project-filters'
            : 'clear-${_view.name}-filters',
      ),
      onPressed: _clearFilters,
      variant: UiButtonVariant.ghost,
      size: UiButtonSize.sm,
      prefix: const Icon(LucideIcons.listFilter),
      child: Text(CreativeStudioLocalizations.of(context).homeClearFilters),
    );

    final content = compact
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              search,
              const SizedBox(height: AppSpacing.sm),
              sort,
              if (_hasFilters) ...[
                const SizedBox(height: AppSpacing.xs),
                Align(alignment: Alignment.centerLeft, child: clear),
              ],
            ],
          )
        : Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(child: search),
              const SizedBox(width: AppSpacing.sm),
              SizedBox(width: 168, child: sort),
              if (_hasFilters) ...[const SizedBox(width: AppSpacing.xs), clear],
            ],
          );

    return UiSurface(
      padding: const EdgeInsets.all(AppSpacing.sm),
      child: content,
    );
  }

  /// Filter drawer for the Spaces tab (search/sort via [_buildToolbar] plus
  /// the bulk bar). Status switching now lives in the header menu and the
  /// top-level Trash tab, so this no longer renders nested status tabs.
  Widget _buildStatusTabs(
    BuildContext context,
    List<LocalProjectMetadata> projects,
    User? user,
  ) {
    final selectedStatus = ref.watch(homeProjectStatusProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildBulkActionBar(context, projects, selectedStatus),
        const SizedBox(height: AppSpacing.md),
        _buildProjectCollection(context, projects, selectedStatus, user),
      ],
    );
  }

  Widget _buildBulkActionBar(
    BuildContext context,
    List<LocalProjectMetadata> projects,
    ProjectStatus status,
  ) {
    final statusProjects = projects
        .where((project) => project.status == status)
        .toList(growable: false);
    if (statusProjects.isEmpty) return const SizedBox.shrink();

    final permanent = status == ProjectStatus.trashed;
    return Align(
      alignment: Alignment.centerRight,
      child: UiButton(
        key: ValueKey(
          permanent
              ? 'empty-trash-button'
              : 'move-all-${status.name}-to-trash-button',
        ),
        onPressed: () =>
            _confirmBulkAction(context, statusProjects, permanent: permanent),
        variant: UiButtonVariant.destructive,
        size: UiButtonSize.sm,
        prefix: Icon(permanent ? LucideIcons.trash : LucideIcons.trash2),
        child: Text(
          permanent
              ? CreativeStudioLocalizations.of(context).homeEmptyTrashAction
              : CreativeStudioLocalizations.of(
                  context,
                ).homeMoveAllToTrashAction,
        ),
      ),
    );
  }

  /// Bulk project action from the Spaces filter drawer. Uses the plain
  /// confirmation dialog (no typed-DELETE field), matching the Trash tab's
  /// merged Empty Trash / delete-selected confirmations.
  Future<void> _confirmBulkAction(
    BuildContext context,
    List<LocalProjectMetadata> projects, {
    required bool permanent,
  }) async {
    if (projects.isEmpty) return;
    final copy = CreativeStudioLocalizations.of(context);
    final statusLabel = switch (projects.first.status) {
      ProjectStatus.active => copy.homeStatusActive.toLowerCase(),
      ProjectStatus.archived => copy.homeStatusArchived.toLowerCase(),
      ProjectStatus.trashed => copy.homeStatusTrash.toLowerCase(),
    };
    final confirmed = await showUiConfirmationDialog(
      context: context,
      title: permanent
          ? copy.homeDeleteAllPermanentlyTitle
          : copy.homeMoveAllToTrashTitle,
      message: permanent
          ? copy.homeDeleteAllPermanentlyDescription(projects.length)
          : copy.homeMoveAllToTrashDescription(projects.length, statusLabel),
      confirmLabel: permanent
          ? copy.homeDeleteAllPermanentlyAction
          : copy.homeMoveAllToTrashConfirmAction,
      icon: permanent ? LucideIcons.trash : LucideIcons.trash2,
      destructive: true,
    );
    if (!context.mounted || confirmed != true) return;

    final ids = projects.map((project) => project.id).toSet();
    final notifier = ref.read(homeProjectsProvider.notifier);
    await _runProjectAction(
      context,
      () async {
        if (permanent) {
          await notifier.purgeProjects(ids);
        } else {
          await notifier.moveProjectsToTrash(ids);
        }
      },
      successMessage: permanent
          ? CreativeStudioLocalizations.of(
              context,
            ).homeEmptyTrashSuccess(projects.length)
          : CreativeStudioLocalizations.of(
              context,
            ).homeMoveDocumentsToTrashSuccess(projects.length),
    );
  }

  bool _canAdoptProject(LocalProjectMetadata project, User? user) =>
      user != null &&
      !user.isAnonymous &&
      project.cloudOwnerId == null &&
      !project.cloudDeletionDetached &&
      !project.isCollaborationRoom &&
      project.status != ProjectStatus.trashed;

  Future<void> _confirmAdoptProject(
    BuildContext context,
    LocalProjectMetadata project,
  ) async {
    final copy = CreativeStudioLocalizations.of(context);
    String? confirmedAccountId;
    final confirmed = await showUiDialog<bool>(
      context: context,
      builder: (dialogContext) => UiDialog(
        semanticsLabel: copy.homeProjectAdoptTitle,
        builder: (context, style) => Padding(
          padding: AppResponsive.dialogPadding(context),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(copy.homeProjectAdoptTitle, style: style.titleTextStyle),
              const SizedBox(height: AppSpacing.md),
              Text(copy.homeProjectAdoptDescription(project.name)),
              const SizedBox(height: AppSpacing.lg),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: [
                  UiButton(
                    onPressed: () => Navigator.of(dialogContext).pop(false),
                    variant: UiButtonVariant.ghost,
                    child: Text(copy.cancel.toUpperCase()),
                  ),
                  UiButton(
                    onPressed: () {
                      final client = ref.read(supabaseClientProvider);
                      confirmedAccountId =
                          client?.auth.currentUser?.id ??
                          client?.auth.currentSession?.user.id;
                      Navigator.of(dialogContext).pop(true);
                    },
                    prefix: const Icon(LucideIcons.cloudUpload),
                    child: Text(copy.homeProjectAdoptConfirm),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (!context.mounted || confirmed != true) return;

    final accountId = confirmedAccountId;
    final confirmedUser = ref.read(authUserProvider).asData?.value;
    if (accountId == null ||
        confirmedUser?.id != accountId ||
        confirmedUser?.isAnonymous != false) {
      showUiToast(
        context,
        copy.homeProjectAdoptRequiresSignIn,
        variant: UiToastVariant.error,
      );
      return;
    }

    await _runProjectAction(
      context,
      () => ref
          .read(homeProjectsProvider.notifier)
          .adoptProjectToCloud(project.id, expectedAccountId: accountId),
      successMessage: copy.homeProjectAdoptSuccess,
      failureMessage: copy.homeProjectAdoptFailure,
    );
  }

  bool _cloudAccountIsCurrent(String accountId) {
    final client = ref.read(supabaseClientProvider);
    final sessionUser =
        client?.auth.currentUser ?? client?.auth.currentSession?.user;
    final profileUser = ref.read(authUserProvider).asData?.value;
    return sessionUser?.id == accountId &&
        sessionUser?.isAnonymous == false &&
        profileUser?.id == accountId &&
        profileUser?.isAnonymous == false;
  }

  void _rememberCloudDeletionStatus(
    String projectId,
    CloudProjectDeletionResult result,
  ) {
    if (!mounted) return;
    setState(() => _cloudDeletionStatuses[projectId] = result);
  }

  Future<void> _manageCloudProjectDeletion(
    BuildContext context,
    LocalProjectMetadata project,
    String accountId,
  ) async {
    final copy = CreativeStudioLocalizations.of(context);
    if (project.cloudOwnerId != accountId ||
        project.isCollaborationRoom ||
        !_cloudAccountIsCurrent(accountId)) {
      showUiToast(
        context,
        copy.homeProjectCloudDeletionSignIn,
        variant: UiToastVariant.error,
      );
      return;
    }

    final sync = ref.read(supabaseSyncServiceProvider);
    CloudProjectDeletionResult? result;
    try {
      result = await sync.getOwnedProjectDeletionStatus(
        project.id,
        expectedUserId: accountId,
      );
    } catch (_) {
      if (context.mounted) {
        showUiToast(
          context,
          copy.homeProjectCloudDeletionError,
          variant: UiToastVariant.error,
        );
      }
      return;
    }
    if (!context.mounted) return;

    if (result == null) {
      final confirmed = await showUiDialog<bool>(
        context: context,
        builder: (dialogContext) => CloudProjectDeletionConfirmationDialog(
          projectName: project.name,
          onCancel: () => Navigator.of(dialogContext).pop(false),
          onConfirm: () => Navigator.of(dialogContext).pop(true),
        ),
      );
      if (!context.mounted || confirmed != true) return;
      if (project.cloudOwnerId != accountId ||
          !_cloudAccountIsCurrent(accountId)) {
        showUiToast(
          context,
          copy.homeProjectCloudDeletionSignIn,
          variant: UiToastVariant.error,
        );
        return;
      }
      try {
        result = await sync.deleteOwnedProject(
          project.id,
          expectedUserId: accountId,
        );
      } catch (_) {
        try {
          result = await sync.getOwnedProjectDeletionStatus(
            project.id,
            expectedUserId: accountId,
          );
        } catch (_) {
          result = null;
        }
        if (result == null) {
          if (context.mounted) {
            showUiToast(
              context,
              copy.homeProjectCloudDeletionError,
              variant: UiToastVariant.error,
            );
          }
          return;
        }
      }
    }

    if (!context.mounted) return;
    final deletionResult = result;
    if (deletionResult.status == CloudProjectDeletionStatus.complete) {
      try {
        await ref
            .read(homeProjectsProvider.notifier)
            .detachDeletedCloudProject(
              projectId: project.id,
              expectedAccountId: accountId,
            );
      } catch (_) {
        if (context.mounted) {
          showUiToast(
            context,
            copy.homeProjectCloudDeletionError,
            variant: UiToastVariant.error,
          );
        }
      }
    }
    if (!context.mounted) return;
    _rememberCloudDeletionStatus(project.id, deletionResult);
    await showUiDialog<void>(
      context: context,
      builder: (_) => CloudProjectDeletionStatusDialog(
        initialResult: deletionResult,
        loadStatus: () => sync.getOwnedProjectDeletionStatus(
          project.id,
          expectedUserId: accountId,
        ),
        retry: (jobId) => sync.retryOwnedProjectDeletion(
          jobId: jobId,
          expectedUserId: accountId,
        ),
        onStatusChanged: (updated) =>
            _rememberCloudDeletionStatus(project.id, updated),
        onCompleted: () => ref
            .read(homeProjectsProvider.notifier)
            .detachDeletedCloudProject(
              projectId: project.id,
              expectedAccountId: accountId,
            ),
      ),
    );
  }

  Widget _buildProjectCollection(
    BuildContext context,
    List<LocalProjectMetadata> projects,
    ProjectStatus status,
    User? user,
  ) {
    final durableStore = ref.watch(durableProjectStoreProvider);
    final statusProjects = projects
        .where((project) => project.status == status)
        .toList(growable: false);
    final visibleProjects = _filterAndSort(statusProjects);

    if (visibleProjects.isEmpty) {
      if (statusProjects.isNotEmpty && _query.trim().isNotEmpty) {
        return LibraryEmptyState(
          title: CreativeStudioLocalizations.of(context).homeNoMatchesTitle,
          message: CreativeStudioLocalizations.of(
            context,
          ).homeNoMatchesMessage(_query.trim()),
          icon: LucideIcons.search,
          actions: [
            UiButton(
              onPressed: _clearSearch,
              variant: UiButtonVariant.outline,
              prefix: const Icon(LucideIcons.x),
              child: Text(
                CreativeStudioLocalizations.of(context).homeClearSearch,
              ),
            ),
          ],
        );
      }
      return _buildStatusEmptyState(context, status);
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final availableWidth = constraints.maxWidth;
        if (!hasUsableProjectGridWidth(availableWidth)) {
          return const SizedBox.shrink();
        }
        final columns = switch (availableWidth) {
          >= 900 => 5,
          >= 580 => 3,
          >= 370 => 2,
          _ => 1,
        };
        final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
        final scaledTextExtra = textScale > 1 ? (textScale - 1) * 60 : 0.0;
        final cardHeight =
            (availableWidth / columns * .68 + 42).clamp(166.0, 240.0) +
            scaledTextExtra;
        return GridView.builder(
          key: ValueKey('project-grid-${status.name}'),
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.only(
            top: AppSpacing.sm,
            bottom: AppSpacing.pageWide,
          ),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            mainAxisExtent: cardHeight,
            mainAxisSpacing: AppSpacing.md,
            crossAxisSpacing: AppSpacing.md,
          ),
          itemCount: visibleProjects.length,
          itemBuilder: (context, index) {
            final project = visibleProjects[index];
            final notifier = ref.read(homeProjectsProvider.notifier);
            final canDeleteFromCloud =
                user != null &&
                !user.isAnonymous &&
                project.cloudOwnerId == user.id &&
                !project.isCollaborationRoom;
            final cloudDeletionStatus = _cloudDeletionStatuses[project.id];
            return ProjectCard(
              key: ValueKey(project.id),
              deck: true,
              project: project,
              durableStore: durableStore,
              onTap: () => _openProject(context, project.id, project.name),
              onDelete: () => _confirmDelete(context, project),
              onAdopt:
                  _canAdoptProject(
                        project,
                        ref.watch(authUserProvider).asData?.value,
                      ) &&
                      ref
                              .watch(
                                homeProjectAdoptionEligibilityProvider(
                                  project.id,
                                ),
                              )
                              .asData
                              ?.value ==
                          true
                  ? () => _confirmAdoptProject(context, project)
                  : null,
              onCloudDelete: canDeleteFromCloud
                  ? () => _manageCloudProjectDeletion(context, project, user.id)
                  : null,
              cloudDeletionStatusLabel:
                  canDeleteFromCloud && cloudDeletionStatus != null
                  ? CreativeStudioLocalizations.of(
                      context,
                    ).homeProjectCloudDeletionLabel(
                      cloudDeletionStatus.status.name,
                    )
                  : null,
              cloudDeletionFailed:
                  cloudDeletionStatus?.status ==
                  CloudProjectDeletionStatus.failed,
              onRename: (newName) => _runProjectAction(
                context,
                () => notifier.renameProject(project.id, newName),
                successMessage: CreativeStudioLocalizations.of(
                  context,
                ).homeDocumentRenamedSuccess,
              ),
              onTogglePinned: () => _runProjectAction(
                context,
                () => notifier.togglePinned(project.id),
                successMessage: project.isPinned
                    ? CreativeStudioLocalizations.of(
                        context,
                      ).homeDocumentUnpinnedSuccess
                    : CreativeStudioLocalizations.of(
                        context,
                      ).homeDocumentPinnedSuccess,
              ),
              onArchive: () => _runProjectAction(
                context,
                () => notifier.archiveProject(project.id),
                successMessage: CreativeStudioLocalizations.of(
                  context,
                ).homeDocumentArchivedSuccess,
              ),
              onRestore: () => _runProjectAction(
                context,
                () => notifier.restoreProject(project.id),
                successMessage: CreativeStudioLocalizations.of(
                  context,
                ).homeDocumentRestoredSuccess,
              ),
              onDuplicate: () => _runProjectAction(
                context,
                () => notifier.duplicateProject(project.id),
                successMessage: CreativeStudioLocalizations.of(
                  context,
                ).homeDocumentDuplicatedSuccess,
              ),
              onPurge: () => _confirmDelete(context, project, permanent: true),
            );
          },
        );
      },
    );
  }

  Widget _buildStatusEmptyState(BuildContext context, ProjectStatus status) {
    final copy = CreativeStudioLocalizations.of(context);
    return switch (status) {
      ProjectStatus.active => LibraryEmptyState(
        title: copy.homeNoSpacesYetTitle,
        message: copy.homeNoSpacesYetMessage,
        icon: LucideIcons.layoutGrid,
        actions: [
          UiButton(
            key: const ValueKey('home-empty-new-document'),
            onPressed: () => _createNewProject(context),
            prefix: const Icon(LucideIcons.plus),
            child: Text(copy.homeNewDocumentAction),
          ),
          UiButton(
            key: const ValueKey('home-empty-use-template'),
            onPressed: () => _createFlowchartProject(context),
            variant: UiButtonVariant.outline,
            prefix: const Icon(LucideIcons.gitBranch),
            child: Text(copy.homeUseTemplateAction),
          ),
        ],
      ),
      ProjectStatus.archived => LibraryEmptyState(
        title: copy.homeArchiveQuietTitle,
        message: copy.homeArchivedDocumentsMessage,
        icon: LucideIcons.folderOpen,
        actions: [
          UiButton(
            onPressed: () => _setStatus(ProjectStatus.active),
            variant: UiButtonVariant.outline,
            prefix: const Icon(LucideIcons.folderOpen),
            child: Text(copy.homeViewActiveDocumentsAction),
          ),
        ],
      ),
      ProjectStatus.trashed => LibraryEmptyState(
        title: copy.homeTrashEmptyTitleNew,
        message: copy.homeTrashedDocumentsMessage,
        icon: LucideIcons.trash2,
        actions: [
          UiButton(
            onPressed: () => _setStatus(ProjectStatus.active),
            variant: UiButtonVariant.outline,
            prefix: const Icon(LucideIcons.chevronLeft),
            child: Text(copy.homeBackToLibraryAction),
          ),
        ],
      ),
    };
  }

  List<LocalProjectMetadata> _filterAndSort(
    List<LocalProjectMetadata> projects,
  ) {
    final query = _query.trim().toLowerCase();
    final visible = projects
        .where(
          (project) =>
              query.isEmpty || project.name.toLowerCase().contains(query),
        )
        .toList();

    visible.sort((a, b) {
      if (a.isPinned != b.isPinned) return a.isPinned ? -1 : 1;
      return switch (_sort) {
        ProjectSort.name => a.name.toLowerCase().compareTo(
          b.name.toLowerCase(),
        ),
        ProjectSort.created => b.createdAt.compareTo(a.createdAt),
        ProjectSort.lastModified => b.updatedAt.compareTo(a.updatedAt),
      };
    });
    return visible;
  }

  /// Whether the current tab has an active search or non-default sort.
  /// Spaces use [_sort]; the notes-bearing tabs share [_noteSort].
  bool get _hasFilters {
    if (_query.trim().isNotEmpty) return true;
    return switch (_view) {
      _LibraryView.spaces => _sort != ProjectSort.lastModified,
      _LibraryView.everything ||
      _LibraryView.notes ||
      _LibraryView.trash => _noteSort != NoteSort.lastModified,
    };
  }

  void _clearSearch() {
    _searchController.clear();
    setState(() => _query = '');
  }

  void _clearFilters() {
    _searchController.clear();
    setState(() {
      _query = '';
      _sort = ProjectSort.lastModified;
      _noteSort = NoteSort.lastModified;
    });
  }

  String get _noteSortLabelText {
    final copy = CreativeStudioLocalizations.of(context);
    return switch (_view) {
      _LibraryView.everything => copy.homeLibrarySortLabel,
      _LibraryView.notes => copy.homeNotesSortLabel,
      _LibraryView.trash => copy.homeTrashSortLabel,
      _LibraryView.spaces => copy.homeSortLabel,
    };
  }

  String _noteSortOptionLabel(NoteSort sort) {
    final copy = CreativeStudioLocalizations.of(context);
    return switch (sort) {
      NoteSort.lastModified => copy.homeSortLastModified,
      NoteSort.name => copy.homeSortName,
      NoteSort.created => copy.homeSortCreated,
    };
  }

  IconData _noteSortIcon(NoteSort sort) => switch (sort) {
    NoteSort.lastModified => LucideIcons.clock,
    NoteSort.name => LucideIcons.arrowDownAZ,
    NoteSort.created => LucideIcons.calendarDays,
  };

  bool _matchesNoteQuery(WorkspaceNote note, String query) {
    if (query.isEmpty) return true;
    return note.title.toLowerCase().contains(query) ||
        note.markdownContent.toLowerCase().contains(query);
  }

  List<WorkspaceNote> _filterAndSortNotes(List<WorkspaceNote> notes) {
    final query = _query.trim().toLowerCase();
    final visible = notes
        .where((note) => _matchesNoteQuery(note, query))
        .toList();
    visible.sort((a, b) {
      final byTitle = _noteTitleOf(
        a,
      ).toLowerCase().compareTo(_noteTitleOf(b).toLowerCase());
      return switch (_noteSort) {
        NoteSort.name =>
          byTitle != 0 ? byTitle : b.updatedAt.compareTo(a.updatedAt),
        NoteSort.created => b.createdAt.compareTo(a.createdAt),
        NoteSort.lastModified => b.updatedAt.compareTo(a.updatedAt),
      };
    });
    return visible;
  }

  String _noteTitleOf(WorkspaceNote note) {
    final title = note.title.trim();
    return title.isEmpty
        ? CreativeStudioLocalizations.of(context).homeUntitledNoteLabel
        : title;
  }

  int _visibleCountForView(List<LocalProjectMetadata> projects) {
    return switch (_view) {
      _LibraryView.everything =>
        _filterAndSort(
              projects.where((p) => p.status == ProjectStatus.active).toList(),
            ).length +
            _filterAndSortNotes(
              ref
                  .read(workspaceNotesProvider)
                  .notes
                  .where(
                    (note) =>
                        note.deletedAt == null &&
                        !ref
                            .read(workspaceNotesProvider)
                            .accessPausedNoteIds
                            .contains(note.id),
                  )
                  .toList(),
            ).length,
      _LibraryView.notes => _filterAndSortNotes(
        ref
            .read(workspaceNotesProvider)
            .notes
            .where(
              (note) =>
                  note.deletedAt == null &&
                  !ref
                      .read(workspaceNotesProvider)
                      .accessPausedNoteIds
                      .contains(note.id),
            )
            .toList(),
      ).length,
      _LibraryView.trash => _filterAndSortTrashEntries(
        trashEntriesOf(
          notes: ref.read(workspaceNotesProvider).trashNotes,
          projects: projects,
        ),
        projects,
        ref.read(workspaceNotesProvider),
      ).length,
      _LibraryView.spaces => _countFor(projects, ProjectStatus.active),
    };
  }

  List<({String title, String subtitle, bool isNote, String id})>
  _filterAndSortTrashEntries(
    List<({String title, String subtitle, bool isNote, String id})> entries,
    List<LocalProjectMetadata> projects,
    WorkspaceNotesState state,
  ) {
    final query = _query.trim().toLowerCase();
    final visible = entries.where((entry) {
      if (query.isEmpty) return true;
      if (entry.isNote) {
        for (final note in state.trashNotes) {
          if (note.id == entry.id) return _matchesNoteQuery(note, query);
        }
        return entry.title.toLowerCase().contains(query) ||
            entry.subtitle.toLowerCase().contains(query);
      }
      return entry.title.toLowerCase().contains(query) ||
          entry.subtitle.toLowerCase().contains(query);
    }).toList();

    DateTime entryTime(
      ({String title, String subtitle, bool isNote, String id}) entry,
    ) {
      if (entry.isNote) {
        for (final note in state.trashNotes) {
          if (note.id == entry.id) {
            return switch (_noteSort) {
              NoteSort.created => note.createdAt,
              NoteSort.name => note.deletedAt ?? note.updatedAt,
              NoteSort.lastModified => note.deletedAt ?? note.updatedAt,
            };
          }
        }
        return DateTime.fromMillisecondsSinceEpoch(0);
      }
      for (final project in projects) {
        if (project.id == entry.id) {
          return switch (_noteSort) {
            NoteSort.created => project.createdAt,
            NoteSort.name => project.trashedAt ?? project.updatedAt,
            NoteSort.lastModified => project.trashedAt ?? project.updatedAt,
          };
        }
      }
      return DateTime.fromMillisecondsSinceEpoch(0);
    }

    visible.sort((a, b) {
      if (_noteSort == NoteSort.name) {
        final byTitle = a.title.toLowerCase().compareTo(b.title.toLowerCase());
        if (byTitle != 0) return byTitle;
      }
      return entryTime(b).compareTo(entryTime(a));
    });
    return visible;
  }

  void _setStatus(ProjectStatus status) {
    ref.read(homeProjectStatusProvider.notifier).state = status;
  }

  int _countFor(List<LocalProjectMetadata> projects, ProjectStatus status) =>
      projects.where((project) => project.status == status).length;

  String _statusLabel(ProjectStatus status) {
    final copy = CreativeStudioLocalizations.of(context);
    return switch (status) {
      ProjectStatus.active => copy.homeStatusActive,
      ProjectStatus.archived => copy.homeStatusArchived,
      ProjectStatus.trashed => copy.homeStatusTrash,
    };
  }

  IconData _statusIcon(ProjectStatus status) => switch (status) {
    ProjectStatus.active => LucideIcons.layoutGrid,
    ProjectStatus.archived => LucideIcons.archive,
    ProjectStatus.trashed => LucideIcons.trash2,
  };

  Future<void> _confirmDeleteTrashNote(
    BuildContext context,
    WorkspaceNote note,
    String accountId,
  ) async {
    if (note.projectId == null && note.ownerUserId != accountId) return;
    final copy = CreativeStudioLocalizations.of(context);
    final confirmed = await showUiConfirmationDialog(
      context: context,
      title: copy.homeDeleteNotePermanentlyTitle,
      message: copy.homeDeleteNotePermanentlyMessage(
        note.title.trim().isEmpty ? copy.homeUntitledNoteLabel : note.title,
      ),
      confirmLabel: copy.homeDeletePermanentlyAction,
      icon: LucideIcons.trash2,
      destructive: true,
    );
    if (confirmed != true ||
        !mounted ||
        ref.read(workspaceNotesProvider).accountId != accountId) {
      return;
    }
    final deleted = await ref
        .read(workspaceNotesProvider.notifier)
        .permanentlyDeleteNote(note);
    if (!mounted || ref.read(workspaceNotesProvider).accountId != accountId) {
      return;
    }
    if (!deleted && context.mounted) {
      showUiToast(
        context,
        copy.homeNoteActionFailedToast,
        variant: UiToastVariant.error,
      );
    }
  }

  String _trashSelectionKey(String id, bool isNote) =>
      isNote ? 'note:$id' : 'space:$id';

  /// Splits the current selection into the spaces / notes it covers.
  /// Notes the account may not modify are excluded from bulk actions so a
  /// shared-note selection never silently deletes beyond its permission.
  ({List<LocalProjectMetadata> spaces, List<WorkspaceNote> notes})
  _selectedTrashItems(
    List<LocalProjectMetadata> projects,
    WorkspaceNotesState state,
  ) {
    final accountId = state.accountId;
    final spaces = <LocalProjectMetadata>[];
    final notes = <WorkspaceNote>[];
    for (final key in _trashSelection) {
      if (key.startsWith('space:')) {
        final id = key.substring('space:'.length);
        for (final project in projects) {
          if (project.id == id && project.status == ProjectStatus.trashed) {
            spaces.add(project);
            break;
          }
        }
      } else if (key.startsWith('note:') && accountId != null) {
        final id = key.substring('note:'.length);
        for (final note in state.trashNotes) {
          if (note.id == id &&
              (note.projectId != null || note.ownerUserId == accountId)) {
            notes.add(note);
            break;
          }
        }
      }
    }
    return (spaces: spaces, notes: notes);
  }

  Future<void> _restoreSelectedTrash(
    BuildContext context,
    List<LocalProjectMetadata> projects,
    WorkspaceNotesState state,
  ) async {
    final selected = _selectedTrashItems(projects, state);
    if (selected.spaces.isEmpty && selected.notes.isEmpty) return;
    final copy = CreativeStudioLocalizations.of(context);
    final notesNotifier = ref.read(workspaceNotesProvider.notifier);
    final projectsNotifier = ref.read(homeProjectsProvider.notifier);
    var failed = false;
    for (final note in selected.notes) {
      if (!await notesNotifier.restoreNote(note)) failed = true;
    }
    for (final space in selected.spaces) {
      try {
        await projectsNotifier.restoreProject(space.id);
      } catch (_) {
        failed = true;
      }
    }
    if (!context.mounted) return;
    if (failed) {
      showUiToast(
        context,
        copy.homeNoteActionFailedToast,
        variant: UiToastVariant.error,
      );
    }
  }

  /// Permanent delete for the checkbox-selected items. The user asked for a
  /// single plain confirmation (no typed-DELETE dialog) for these bulk
  /// trash actions — [showUiConfirmationDialog] matches the notes flow.
  Future<void> _confirmDeleteSelectedTrash(
    BuildContext context,
    List<LocalProjectMetadata> projects,
    WorkspaceNotesState state,
  ) async {
    final accountId = state.accountId;
    if (accountId == null) return;
    final selected = _selectedTrashItems(projects, state);
    final count = selected.spaces.length + selected.notes.length;
    if (count == 0) return;
    final copy = CreativeStudioLocalizations.of(context);
    final confirmed = await showUiConfirmationDialog(
      context: context,
      title: copy.homeDeletePermanentlyAction,
      message: copy.homeDeleteSelectedTrashMessage(count),
      confirmLabel: copy.homeDeletePermanentlyAction,
      icon: LucideIcons.trash2,
      destructive: true,
    );
    if (confirmed != true ||
        !mounted ||
        ref.read(workspaceNotesProvider).accountId != accountId) {
      return;
    }
    final notesNotifier = ref.read(workspaceNotesProvider.notifier);
    var failed = false;
    for (final note in selected.notes) {
      if (!await notesNotifier.permanentlyDeleteNote(note)) failed = true;
    }
    try {
      await ref
          .read(homeProjectsProvider.notifier)
          .purgeProjects(selected.spaces.map((space) => space.id));
    } catch (_) {
      failed = true;
    }
    if (!mounted || ref.read(workspaceNotesProvider).accountId != accountId) {
      return;
    }
    if (failed && context.mounted) {
      showUiToast(
        context,
        copy.homeNoteActionFailedToast,
        variant: UiToastVariant.error,
      );
    }
  }

  /// Notes in the trash that this account may permanently delete. Mirrors
  /// the guard in `WorkspaceNotesNotifier.permanentlyDeleteNote`: shared
  /// notes (project-scoped) or notes owned by the account.
  List<WorkspaceNote> _deletableTrashNotes(WorkspaceNotesState state) {
    final accountId = state.accountId;
    if (accountId == null) return const [];
    return state.trashNotes
        .where(
          (note) => note.projectId != null || note.ownerUserId == accountId,
        )
        .toList(growable: false);
  }

  /// The single merged Empty Trash action: every trashed space (purged via
  /// the projects notifier) and every deletable deleted note, behind one
  /// plain confirmation — no typed-DELETE dialog.
  ///
  /// Confirmation/execution scope must match exactly: the deletable set is
  /// captured before the dialog, its sizes drive the message, and after the
  /// dialog only those captured ids are deleted (per-note, never
  /// `emptyTrash()`), so notes that enter the trash — or become shared —
  /// while the dialog is open are never silently swept into this action.
  Future<void> _confirmEmptyTrashAll(
    BuildContext context,
    List<LocalProjectMetadata> trashedProjects,
    WorkspaceNotesState state,
  ) async {
    final accountId = state.accountId;
    if (accountId == null) return;
    final confirmedSpaces = List<LocalProjectMetadata>.of(trashedProjects);
    final confirmedNotes = _deletableTrashNotes(state);
    if (confirmedSpaces.isEmpty && confirmedNotes.isEmpty) return;
    final copy = CreativeStudioLocalizations.of(context);
    final confirmed = await showUiConfirmationDialog(
      context: context,
      title: copy.homeEmptyTrashQuestionsTitle,
      message: copy.homeEmptyTrashAllMessage(
        confirmedSpaces.length,
        confirmedNotes.length,
      ),
      confirmLabel: copy.homeEmptyTrashAction,
      icon: LucideIcons.trash2,
      destructive: true,
    );
    if (confirmed != true || !mounted) return;
    if (ref.read(workspaceNotesProvider).accountId != accountId) {
      return;
    }
    // Re-validate the captured notes against the live trash list: only
    // notes still present AND still deletable by this account are deleted.
    final liveState = ref.read(workspaceNotesProvider);
    if (liveState.accountId != accountId) return;
    final stillDeletable = {
      for (final note in _deletableTrashNotes(liveState)) note.id,
    };
    final notesToDelete = confirmedNotes
        .where((note) => stillDeletable.contains(note.id))
        .toList(growable: false);
    var failed = false;
    if (confirmedSpaces.isNotEmpty) {
      try {
        await ref
            .read(homeProjectsProvider.notifier)
            .purgeProjects(confirmedSpaces.map((project) => project.id));
      } catch (_) {
        failed = true;
      }
    }
    final notesNotifier = ref.read(workspaceNotesProvider.notifier);
    for (final note in notesToDelete) {
      if (!await notesNotifier.permanentlyDeleteNote(note)) failed = true;
    }
    if (!mounted) return;
    if (failed && context.mounted) {
      showUiToast(
        context,
        copy.homeNoteActionFailedToast,
        variant: UiToastVariant.error,
      );
    }
  }

  Future<void> _runProjectAction(
    BuildContext context,
    Future<void> Function() action, {
    String? successMessage,
    String? failureMessage,
  }) async {
    try {
      await action();
      if (context.mounted && successMessage != null) {
        showUiToast(context, successMessage, variant: UiToastVariant.success);
      }
    } catch (_) {
      if (context.mounted) {
        showUiToast(
          context,
          failureMessage ??
              CreativeStudioLocalizations.of(context).projectActionUnavailable,
          variant: UiToastVariant.error,
        );
      }
    }
  }

  Future<void> _confirmDelete(
    BuildContext context,
    LocalProjectMetadata project, {
    bool permanent = false,
  }) async {
    final confirmed = await showUiDialog<bool>(
      context: context,
      builder: (dialogContext) => DeleteProjectDialog(
        project: project,
        permanent: permanent,
        onCancel: () => Navigator.of(dialogContext).pop(false),
        onConfirm: () => Navigator.of(dialogContext).pop(true),
      ),
    );
    if (!context.mounted || confirmed != true) return;

    final notifier = ref.read(homeProjectsProvider.notifier);
    await _runProjectAction(
      context,
      permanent
          ? () => notifier.purgeProject(project.id)
          : () => notifier.deleteProject(project.id),
      successMessage: permanent
          ? CreativeStudioLocalizations.of(
              context,
            ).homeDocumentPermanentlyDeletedSuccess
          : CreativeStudioLocalizations.of(context).homeDocumentDeletedSuccess,
    );
  }

  Future<void> _createNewProject(
    BuildContext context, {
    bool replaceCurrent = false,
  }) async {
    try {
      final meta = await ref
          .read(homeProjectsProvider.notifier)
          .createProject('Untitled Doc');
      if (context.mounted) {
        await _openProject(
          context,
          meta.id,
          meta.name,
          replaceCurrent: replaceCurrent,
        );
      }
    } catch (_) {
      if (context.mounted) {
        showUiToast(
          context,
          CreativeStudioLocalizations.of(context).projectActionUnavailable,
          variant: UiToastVariant.error,
        );
      }
    }
  }

  Future<void> _signOut(BuildContext context) async {
    try {
      await ref.read(authServiceProvider).signOut();
    } catch (error) {
      if (!context.mounted) return;
      showUiToast(
        context,
        AuthService.friendlyError(error),
        variant: UiToastVariant.error,
      );
    }
  }

  Future<void> _joinRoom(BuildContext context) async {
    final client = ref.read(supabaseClientProvider);
    final startingAccountId =
        client?.auth.currentUser?.id ?? client?.auth.currentSession?.user.id;
    final room = await context.push<CanvasRoom>('/join');
    if (!context.mounted || room == null) return;
    final currentClient = ref.read(supabaseClientProvider);
    final currentAccountId =
        currentClient?.auth.currentUser?.id ??
        currentClient?.auth.currentSession?.user.id;
    if (startingAccountId == null || currentAccountId != startingAccountId) {
      return;
    }
    await ref
        .read(homeProjectsProvider.notifier)
        .rememberCollaborationRoom(room, expectedAccountId: startingAccountId);
    await ref.read(homeProjectsProvider.notifier).loadProjects();
    if (!context.mounted) return;
    await _openProject(
      context,
      room.projectId,
      room.projectName,
      collaborationRole: CollaborationRole.fromWire(room.role),
    );
  }

  Future<void> _createFlowchartProject(BuildContext context) async {
    await _createTemplateProject(context, 'flowchart');
  }

  Future<void> _showTemplatePicker(BuildContext context) async {
    await showUiDialog<void>(
      context: context,
      builder: (_) => TemplatePickerDialog(
        onSelected: (template) {
          _createTemplateProject(context, template.id);
        },
        onOpenWizard: () => unawaited(_showProjectTemplateWizard(context)),
      ),
    );
  }

  Future<void> _showProjectTemplateWizard(BuildContext context) async {
    final storage = ref.read(localStorageServiceProvider);
    ProjectTemplateCatalog catalog;
    try {
      catalog = await storage.loadProjectTemplates('local');
    } catch (_) {
      catalog = ProjectTemplateCatalog.withBuiltIns();
    }
    if (!context.mounted) return;
    final request = await showUiDialog<StarterProjectRequest>(
      context: context,
      builder: (_) => ProjectTemplateWizardDialog(catalog: catalog),
    );
    if (!context.mounted || request == null) return;
    final template = catalog.templates
        .where((item) => item.id == request.templateId)
        .firstOrNull;
    final templateId = template?.diagramTemplateId;
    if (templateId == null) {
      await _createNewProject(context);
      return;
    }
    await _createTemplateProject(
      context,
      templateId,
      projectName: request.projectName,
    );
  }

  Future<void> _createTemplateProject(
    BuildContext context,
    String templateId, {
    String? projectName,
  }) async {
    try {
      final metadata = DiagramTemplates.listTemplates().firstWhere(
        (template) => template.id == templateId,
      );
      final meta = await ref
          .read(homeProjectsProvider.notifier)
          .createProject(projectName ?? metadata.name);
      final instance = DiagramTemplates.instantiate(templateId);
      await ref
          .read(localStorageServiceProvider)
          .saveDocument(
            CanvasDocument(
              projectId: meta.id,
              nodes: instance.nodes,
              edges: instance.edges,
              updatedAt: DateTime.now(),
            ),
          );
      if (context.mounted) {
        await _openProject(context, meta.id, meta.name, replaceCurrent: true);
      }
    } catch (_) {
      if (context.mounted) {
        showUiToast(
          context,
          CreativeStudioLocalizations.of(context).projectActionUnavailable,
          variant: UiToastVariant.error,
        );
      }
    }
  }

  Future<void> _openProject(
    BuildContext context,
    String projectId,
    String name, {
    bool replaceCurrent = false,
    CollaborationRole? collaborationRole,
  }) async {
    if (!context.mounted) return;
    final query = collaborationRole == null
        ? null
        : {'role': collaborationRole.wireName};
    final location = Uri(
      path: '/project/${Uri.encodeComponent(projectId)}',
      queryParameters: query,
    ).toString();
    if (replaceCurrent) {
      context.go(location);
    } else {
      await context.push(location);
    }
  }
}
