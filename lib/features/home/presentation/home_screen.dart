import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'dart:async';
import 'dart:math' show Random;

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
import '../../canvas/state/autosave_controller.dart';
import '../../capture/presentation/capture_inbox_panel.dart';
import '../../notes/state/workspace_notes_provider.dart';
import '../state/home_provider.dart';
import 'widgets/cloud_project_deletion_dialog.dart';
import 'widgets/home_library_widgets.dart';
import 'widgets/project_card.dart';
import 'widgets/project_grid_layout.dart';

enum ProjectSort { lastModified, name, created }

enum _LibraryView {
  everything('Everything'),
  spaces('Spaces'),
  serendipity('Serendipity');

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
  _LibraryView _view = _LibraryView.spaces;
  bool _showFilters = false;
  bool _inboxExpanded = false;
  final _inboxKey = GlobalKey();

  void _showInbox() {
    setState(() {
      _view = _LibraryView.everything;
      _inboxExpanded = true;
    });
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

  int _recallIndex = 0;
  int _noteIndex = 0;

  int _differentIndex(int index, int count) =>
      count < 2 ? 0 : (index + 1 + Random().nextInt(count - 1)) % count;

  String _query = '';
  ProjectSort _sort = ProjectSort.lastModified;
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

    final actions = <Widget>[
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
        onPressed: () => ref.read(homeProjectsProvider.notifier).loadProjects(),
      ),
      const WorkspaceHelpButton(),
      const UiThemeModeButton(),
      if (compactHeader)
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
        )
      else ...[
        if (signedIn)
          UiIconButton(
            icon: LucideIcons.users,
            tooltip: localizations.homeJoinCollaborationRoom,
            onPressed: () => _joinRoom(context),
          ),
        UiIconButton(
          icon: LucideIcons.settings,
          tooltip: localizations.homeBackendIntegrations,
          onPressed: () => showUiDialog(
            context: context,
            builder: (_) => const BackendSettingsDialog(),
          ),
        ),
        if (signedIn)
          UiIconButton(
            icon: LucideIcons.circleUser,
            tooltip: localizations.homeEditCollaborationProfile,
            onPressed: () => showCollaborationProfileDialog(context),
          ),
        UiIconButton(
          icon: !signedIn ? LucideIcons.logIn : LucideIcons.logOut,
          tooltip: !signedIn
              ? localizations.homeSignInToCollaborate
              : localizations.homeSignOut,
          onPressed: !signedIn
              ? () => context.push('/auth')
              : () => unawaited(_signOut(context)),
        ),
      ],
    ];
    final body = Expanded(
      child: projectsAsync.when(
        loading: () => const UiLoadingState(),
        error: (err, _) => _buildLoadError(context, err),
        data: (projects) =>
            _buildLibrary(context, projects, selectedStatus, user),
      ),
    );
    final mark = Semantics(
      label: 'Creative Workstation',
      child: const VarianBrandMark(size: 22),
    );
    return Scaffold(
      backgroundColor: Color.alphaBlend(
        tokens.text.withValues(alpha: .035),
        tokens.canvas,
      ),
      body: SafeArea(
        child: compactHeader
            ? Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                    ),
                    child: Row(children: [mark, const Spacer(), ...actions]),
                  ),
                  body,
                ],
              )
            : Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 52,
                    child: LayoutBuilder(
                      builder: (context, constraints) => SingleChildScrollView(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight: constraints.maxHeight,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: AppSpacing.xl,
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: AppSpacing.xl,
                                  ),
                                  child: Column(
                                    children: [
                                      mark,
                                      const SizedBox(height: AppSpacing.sm),
                                      RotatedBox(
                                        quarterTurns: 1,
                                        child: Text(
                                          'varian',
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleMedium
                                              ?.copyWith(
                                                color: tokens.text,
                                                letterSpacing: 1,
                                              ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Column(children: actions),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  body,
                  const SizedBox(width: 52),
                ],
              ),
      ),
    );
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
    User? user,
  ) {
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
                  _buildViewTabs(context),
                  const SizedBox(height: AppSpacing.xl),
                  _buildIntro(context, compact, projects, selectedStatus),
                  Divider(
                    color: context.appTokens.panelBorder,
                    height: AppSpacing.xl,
                  ),
                  // Preserve an unfinished capture across library tab changes.
                  // maintainState keeps the draft/controller alive, but the
                  // hidden panel must not occupy space, paint, or receive
                  // hits while another library view is active.
                  Visibility(
                    visible: _view == _LibraryView.everything,
                    maintainState: true,
                    child: CaptureInboxPanel(
                      key: _inboxKey,
                      expanded: _inboxExpanded,
                      onExpansionChanged: (value) =>
                          setState(() => _inboxExpanded = value),
                    ),
                  ),
                  if (_view == _LibraryView.everything) ...[
                    const SizedBox(height: AppSpacing.md),
                    _buildNotesQuickEntryRow(context),
                    const SizedBox(height: AppSpacing.md),
                  ],
                  if (_view == _LibraryView.serendipity)
                    _buildRecall(context, projects, user)
                  else if (_view == _LibraryView.everything ||
                      _showFilters) ...[
                    _buildToolbar(context, compact),
                    const SizedBox(height: AppSpacing.sm),
                    _buildStatusTabs(context, projects, selectedStatus, user),
                  ] else
                    _buildProjectCollection(
                      context,
                      projects,
                      selectedStatus,
                      user,
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildViewTabs(BuildContext context) {
    final tokens = context.appTokens;
    return Align(
      alignment: Alignment.centerRight,
      child: Wrap(
        alignment: WrapAlignment.end,
        children: [
          for (final view in _LibraryView.values)
            Semantics(
              selected: _view == view,
              child: TextButton(
                onPressed: () => setState(() => _view = view),
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, AppControlSize.touch),
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                  ),
                  foregroundColor: _view == view
                      ? tokens.text
                      : tokens.textMuted,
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
                    padding: const EdgeInsets.symmetric(
                      vertical: AppSpacing.sm,
                    ),
                    child: Text(
                      view.label,
                      style: TextStyle(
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
      ),
    );
  }

  Widget _buildIntro(
    BuildContext context,
    bool compact,
    List<LocalProjectMetadata> projects,
    ProjectStatus selected,
  ) {
    final tokens = context.appTokens;
    final copy = CreativeStudioLocalizations.of(context);
    final title = Text(
      switch (_view) {
        _LibraryView.spaces => 'All Spaces',
        _LibraryView.everything => copy.homeProjectLibraryTitle,
        _LibraryView.serendipity => 'Rediscover',
      },
      style: TextStyle(
        fontFamily: 'Playfair Display',
        fontStyle: FontStyle.italic,
        fontSize: compact ? 32 : 38,
        height: 1.25,
        color: tokens.text,
      ),
    );
    if (_view == _LibraryView.serendipity) return title;
    final actions = Wrap(
      spacing: AppSpacing.xs,
      runSpacing: AppSpacing.xs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (_view == _LibraryView.spaces) ...[
          if (!_showFilters)
            UiMenuButton<ProjectStatus>(
              tooltip: _statusLabel(selected),
              trigger: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${_statusLabel(selected)} (${_countFor(projects, selected)})',
                    style:
                        AppTypography.bodySmall(
                          context,
                          color: tokens.textMuted,
                        ).copyWith(
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                  ),
                  Icon(
                    LucideIcons.chevronDown,
                    size: AppIconSize.compact,
                    color: tokens.textMuted,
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
            minimumSize: const Size(0, AppControlSize.regular),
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
              letterSpacing: 0.65,
            ),
          ),
        ),
      ],
    );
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

  Widget _buildRecall(
    BuildContext context,
    List<LocalProjectMetadata> projects,
    User? user,
  ) {
    final active = projects
        .where((project) => project.status == ProjectStatus.active)
        .toList();
    final state = ref.watch(workspaceNotesProvider);
    final notes = state.notes
        .where(
          (note) =>
              note.deletedAt == null &&
              !state.accessPausedNoteIds.contains(note.id),
        )
        .toList();
    final note = notes.isEmpty ? null : notes[_noteIndex % notes.length];
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Column(
          children: [
            UiButton(
              prefix: const Icon(Icons.shuffle),
              onPressed: active.length < 2 && notes.length < 2
                  ? null
                  : () => setState(() {
                      _recallIndex = _differentIndex(
                        _recallIndex,
                        active.length,
                      );
                      _noteIndex = _differentIndex(_noteIndex, notes.length);
                    }),
              child: const Text('Shuffle'),
            ),
            if (active.isNotEmpty)
              _buildProjectCollection(
                context,
                [active[_recallIndex % active.length]],
                ProjectStatus.active,
                user,
              )
            else
              _buildStatusEmptyState(context, ProjectStatus.active),
            if (note != null)
              ListTile(
                leading: const Icon(LucideIcons.notebookPen),
                title: Text(
                  note.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                onTap: () =>
                    context.go('/notes/${Uri.encodeComponent(note.id)}'),
              )
            else
              _buildNotesQuickEntryRow(context),
          ],
        ),
      ),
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
          'Notes',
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
    final search = UiTextField(
      key: const ValueKey('project-search-field'),
      controller: _searchController,
      label: CreativeStudioLocalizations.of(context).homeSearchLabel,
      hint: CreativeStudioLocalizations.of(context).homeSearchHint,
      prefix: const Icon(LucideIcons.search),
      clearable: true,
      onChanged: (value) => setState(() => _query = value),
    );
    final sort = UiSelect<ProjectSort>(
      key: const ValueKey('project-sort-select'),
      items: {
        CreativeStudioLocalizations.of(context).homeSortLastModified:
            ProjectSort.lastModified,
        CreativeStudioLocalizations.of(context).homeSortName: ProjectSort.name,
        CreativeStudioLocalizations.of(context).homeSortCreated:
            ProjectSort.created,
      },
      value: _sort,
      label: CreativeStudioLocalizations.of(context).homeSortLabel,
      onChanged: (value) {
        if (value != null) setState(() => _sort = value);
      },
    );
    final clear = UiButton(
      key: const ValueKey('clear-project-filters'),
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

  Widget _buildStatusTabs(
    BuildContext context,
    List<LocalProjectMetadata> projects,
    ProjectStatus selectedStatus,
    User? user,
  ) {
    final compact =
        MediaQuery.sizeOf(context).width < AppBreakpoints.compactStatusTabs;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildBulkActionBar(context, projects, selectedStatus),
        const SizedBox(height: AppSpacing.md),
        UiTabs(
          key: const ValueKey('project-status-tabs'),
          index: ProjectStatus.values.indexOf(selectedStatus),
          onChanged: (index) =>
              ref.read(homeProjectStatusProvider.notifier).state =
                  ProjectStatus.values[index],
          scrollable: true,
          tabs: [
            for (final status in ProjectStatus.values)
              UiTabEntry(
                label: ProjectStatusTabLabel(
                  label: _statusLabel(status),
                  count: _countFor(projects, status),
                  compact: compact,
                ),
                child: _buildProjectCollection(context, projects, status, user),
              ),
          ],
        ),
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

  Future<void> _confirmBulkAction(
    BuildContext context,
    List<LocalProjectMetadata> projects, {
    required bool permanent,
  }) async {
    if (projects.isEmpty) return;
    final status = projects.first.status;
    final confirmed = await showUiDialog<bool>(
      context: context,
      builder: (dialogContext) => BulkProjectActionDialog(
        status: status,
        count: projects.length,
        permanent: permanent,
        onCancel: () => Navigator.of(dialogContext).pop(false),
        onConfirm: () => Navigator.of(dialogContext).pop(true),
      ),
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
    final visibleProjects = _view == _LibraryView.serendipity
        ? statusProjects
        : _filterAndSort(statusProjects);

    if (visibleProjects.isEmpty) {
      if (statusProjects.isNotEmpty && _query.trim().isNotEmpty) {
        return ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 260),
          child: UiEmptyState(
            icon: LucideIcons.search,
            title: CreativeStudioLocalizations.of(context).homeNoMatchesTitle,
            message: CreativeStudioLocalizations.of(
              context,
            ).homeNoMatchesMessage(_query.trim()),
            action: UiButton(
              onPressed: _clearSearch,
              variant: UiButtonVariant.outline,
              prefix: const Icon(LucideIcons.x),
              child: Text(
                CreativeStudioLocalizations.of(context).homeClearSearch,
              ),
            ),
          ),
        );
      }
      return ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 260),
        child: _buildStatusEmptyState(context, status),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final availableWidth = constraints.maxWidth;
        if (!hasUsableProjectGridWidth(availableWidth)) {
          return const SizedBox.shrink();
        }
        final deck = _view != _LibraryView.everything;
        final columns = _view == _LibraryView.serendipity
            ? 1
            : switch (availableWidth) {
                >= 900 => 5,
                >= 580 => 3,
                >= 370 => 2,
                _ => 1,
              };
        final baseCardHeight = availableWidth < AppBreakpoints.compact
            ? 196.0
            : 214.0;
        final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
        final scaledTextExtra = textScale > 1 ? (textScale - 1) * 60 : 0.0;
        final cardHeight =
            (deck
                ? (availableWidth / columns * .68 + 42).clamp(166.0, 240.0)
                : baseCardHeight) +
            scaledTextExtra;
        return GridView.builder(
          key: ValueKey('project-grid-${status.name}'),
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.only(
            top: AppSpacing.sm,
            bottom: AppSpacing.pageWide,
          ),
          gridDelegate: deck
              ? SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  mainAxisExtent: cardHeight,
                  mainAxisSpacing: AppSpacing.md,
                  crossAxisSpacing: AppSpacing.md,
                )
              : SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 320,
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
              deck: deck,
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
    final Widget action;
    switch (status) {
      case ProjectStatus.active:
        action = Wrap(
          alignment: WrapAlignment.center,
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            UiButton(
              onPressed: () => _createNewProject(context),
              prefix: const Icon(LucideIcons.plus),
              child: Text(
                CreativeStudioLocalizations.of(context).homeNewDocumentAction,
              ),
            ),
            UiButton(
              onPressed: () => _createFlowchartProject(context),
              variant: UiButtonVariant.outline,
              prefix: const Icon(LucideIcons.gitBranch),
              child: Text(
                CreativeStudioLocalizations.of(context).homeUseTemplateAction,
              ),
            ),
          ],
        );
      case ProjectStatus.archived:
        action = UiButton(
          onPressed: () => _setStatus(ProjectStatus.active),
          variant: UiButtonVariant.outline,
          prefix: const Icon(LucideIcons.folderOpen),
          child: Text(
            CreativeStudioLocalizations.of(
              context,
            ).homeViewActiveDocumentsAction,
          ),
        );
      case ProjectStatus.trashed:
        action = UiButton(
          onPressed: () => _setStatus(ProjectStatus.active),
          variant: UiButtonVariant.outline,
          prefix: const Icon(LucideIcons.chevronLeft),
          child: Text(
            CreativeStudioLocalizations.of(context).homeBackToLibraryAction,
          ),
        );
    }

    return UiEmptyState(
      icon: _statusIcon(status),
      title: _emptyTitle(status),
      message: _emptyMessage(status),
      action: action,
    );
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

  bool get _hasFilters =>
      _query.trim().isNotEmpty || _sort != ProjectSort.lastModified;

  void _clearSearch() {
    _searchController.clear();
    setState(() => _query = '');
  }

  void _clearFilters() {
    _searchController.clear();
    setState(() {
      _query = '';
      _sort = ProjectSort.lastModified;
    });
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

  String _emptyTitle(ProjectStatus status) {
    final copy = CreativeStudioLocalizations.of(context);
    return switch (status) {
      ProjectStatus.active => copy.homeNoActiveDocumentsTitle,
      ProjectStatus.archived => copy.homeArchiveEmptyTitle,
      ProjectStatus.trashed => copy.homeTrashEmptyTitle,
    };
  }

  String _emptyMessage(ProjectStatus status) {
    final copy = CreativeStudioLocalizations.of(context);
    return switch (status) {
      ProjectStatus.active => copy.homeNoActiveDocumentsMessage,
      ProjectStatus.archived => copy.homeArchivedDocumentsMessage,
      ProjectStatus.trashed => copy.homeTrashedDocumentsMessage,
    };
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
