import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:varian/app/responsive.dart';
import 'package:varian/app/runtime_environment.dart';
import 'package:go_router/go_router.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/desktop_window_title_bar.dart';
import 'package:varian/app/widgets/forui_primitives.dart';
import 'package:varian/app/widgets/varian_logo.dart';
import 'package:varian/data/local/local_storage_service.dart';
import 'package:varian/data/remote/supabase_service.dart';
import 'package:varian/domain/models/document.dart';
import 'package:varian/domain/models/collaboration.dart';
import 'package:varian/features/canvas/state/document_edges_provider.dart';
import 'package:varian/features/home/presentation/widgets/backend_settings_dialog.dart';
import 'package:varian/features/home/presentation/widgets/collaboration_profile_dialog.dart';
import 'package:varian/features/import/presentation/import_dialog.dart';
import 'package:varian/features/templates/data/diagram_templates.dart';
import 'package:varian/features/templates/domain/project_template.dart';
import 'package:varian/features/templates/presentation/template_picker_dialog.dart';
import 'package:varian/features/templates/presentation/project_template_wizard_dialog.dart';
import 'package:varian/features/onboarding/presentation/onboarding_dialog.dart';
import 'package:varian/features/onboarding/state/onboarding_provider.dart';
import '../../canvas/presentation/canvas_screen.dart';
import '../../canvas/state/document_nodes_provider.dart';
import '../../canvas/state/document_assets_provider.dart';
import '../../canvas/state/open_document_tabs_provider.dart';
import '../../canvas/state/viewport_provider.dart';
import '../../canvas/state/autosave_controller.dart';
import '../../auth/state/auth_provider.dart';
import '../../auth/state/auth_recovery.dart';
import '../state/home_provider.dart';
import 'widgets/home_library_widgets.dart';
import 'widgets/project_card.dart';
import 'widgets/project_grid_layout.dart';

enum ProjectSort { lastModified, name, created }

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  late final TextEditingController _searchController;
  String _query = '';
  ProjectSort _sort = ProjectSort.lastModified;
  bool _firstFrameReady = false;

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
    final tokens = context.theme.appTokens;
    final compactHeader = MediaQuery.sizeOf(context).width < 640;

    return DesktopWindowTitleBar(
      onCreateProject: (tabContext) => _createNewProject(tabContext),
      onSelectDocument: (tabContext, tab) =>
          _openProject(tabContext, tab.projectId, tab.name),
      onCloseDocument: _closeDocumentTab,
      child: UiPageScaffold(
        title: Semantics(
          label: 'Creative Workstation',
          child: compactHeader
              ? const VarianBrandMark(size: 24)
              : Row(
                  children: [
                    const VarianBrandMark(size: 26),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Text(
                        'CREATIVE WORKSTATION',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.theme.typography.body.sm.copyWith(
                          color: tokens.text,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.5,
                        ),
                      ),
                    ),
                  ],
                ),
        ),
        actions: [
          UiIconButton(
            icon: Icons.refresh,
            tooltip: 'Refresh projects',
            onPressed: () =>
                ref.read(homeProjectsProvider.notifier).loadProjects(),
          ),
          const WorkspaceHelpButton(),
          UiIconButton(
            icon: Icons.meeting_room_outlined,
            tooltip: 'Join collaboration room',
            onPressed: () => _joinRoom(context),
          ),
          const UiThemeModeButton(),
          UiIconButton(
            icon: Icons.settings_ethernet,
            tooltip: 'Backend integrations',
            onPressed: () => showUiDialog(
              context: context,
              builder: (_) => const BackendSettingsDialog(),
            ),
          ),
          Consumer(
            builder: (context, ref, _) {
              final user = ref.watch(authUserProvider).asData?.value;
              return Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (user != null)
                    UiIconButton(
                      icon: Icons.account_circle_outlined,
                      tooltip: 'Edit collaboration profile',
                      onPressed: () => showCollaborationProfileDialog(context),
                    ),
                  UiIconButton(
                    icon: user == null ? Icons.login : Icons.logout,
                    tooltip: user == null
                        ? 'Sign in to collaborate'
                        : 'Sign out',
                    onPressed: user == null
                        ? () => context.push('/auth')
                        : () async {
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
                          },
                  ),
                ],
              );
            },
          ),
        ],
        child: projectsAsync.when(
          loading: () => const UiLoadingState(),
          error: (err, _) => _buildLoadError(context, err),
          data: (projects) => _buildLibrary(context, projects, selectedStatus),
        ),
      ),
    );
  }

  Widget _buildLoadError(BuildContext context, Object error) {
    final tokens = context.theme.appTokens;
    return Center(
      child: UiSurface(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.cloud_off_outlined, color: tokens.danger, size: 32),
            const SizedBox(height: 12),
            Text(
              'PROJECTS UNAVAILABLE',
              style: context.theme.typography.body.md.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'We could not read your local project library.',
              style: context.theme.typography.body.sm.copyWith(
                color: tokens.textMuted,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            UiButton(
              onPressed: () =>
                  ref.read(homeProjectsProvider.notifier).loadProjects(),
              prefix: const Icon(Icons.refresh_outlined),
              child: const Text('TRY AGAIN'),
            ),
            const SizedBox(height: 8),
            Text(
              '$error',
              style: context.theme.typography.body.xs.copyWith(
                color: tokens.textMuted,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLibrary(
    BuildContext context,
    List<LocalProjectMetadata> projects,
    ProjectStatus selectedStatus,
  ) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < AppBreakpoints.medium;
        final pagePadding = AppResponsive.pagePadding(context);
        return SingleChildScrollView(
          padding: pagePadding.copyWith(bottom: 18),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: AppBreakpoints.wide),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildIntro(context, compact),
                  const SizedBox(height: 18),
                  _buildSummary(context, projects),
                  const SizedBox(height: 16),
                  _buildToolbar(context, compact),
                  const SizedBox(height: 14),
                  _buildStatusTabs(context, projects, selectedStatus),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildIntro(BuildContext context, bool compact) {
    final tokens = context.theme.appTokens;
    final title = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Project library',
          style: context.theme.typography.display.lg.copyWith(
            color: tokens.text,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.2,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Your canvas projects, in one place.',
          style: context.theme.typography.body.sm.copyWith(
            color: tokens.textMuted,
          ),
        ),
      ],
    );

    final actions = Wrap(
      spacing: 8,
      runSpacing: 8,
      alignment: compact ? WrapAlignment.start : WrapAlignment.end,
      children: [
        UiButton(
          onPressed: () => _showTemplatePicker(context),
          variant: FButtonVariant.outline,
          size: FButtonSizeVariant.sm,
          prefix: const Icon(Icons.account_tree_outlined),
          child: const Text('TEMPLATE'),
        ),
        UiButton(
          onPressed: () => showUiDialog(
            context: context,
            builder: (_) => const ImportDialog(),
          ),
          variant: FButtonVariant.outline,
          size: FButtonSizeVariant.sm,
          prefix: const Icon(Icons.input_outlined),
          child: const Text('IMPORT'),
        ),
        UiButton(
          onPressed: () => _createNewProject(context),
          size: FButtonSizeVariant.sm,
          prefix: const Icon(Icons.add),
          child: const Text('NEW DOCUMENT'),
        ),
      ],
    );

    if (compact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [title, const SizedBox(height: 16), actions],
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(child: title),
        const SizedBox(width: 20),
        actions,
      ],
    );
  }

  Widget _buildSummary(
    BuildContext context,
    List<LocalProjectMetadata> projects,
  ) {
    return ProjectSummaryStrip(
      metrics: [
        ProjectSummaryMetric(
          label: 'Active docs',
          count: _countFor(projects, ProjectStatus.active),
          icon: Icons.folder_open_outlined,
        ),
        ProjectSummaryMetric(
          label: 'Archived docs',
          count: _countFor(projects, ProjectStatus.archived),
          icon: Icons.archive_outlined,
        ),
        ProjectSummaryMetric(
          label: 'In trash',
          count: _countFor(projects, ProjectStatus.trashed),
          icon: Icons.delete_outline,
        ),
      ],
    );
  }

  Widget _buildToolbar(BuildContext context, bool compact) {
    final search = UiTextField(
      key: const ValueKey('project-search-field'),
      controller: _searchController,
      label: 'Search documents',
      hint: 'Search by document name',
      prefix: const Icon(Icons.search_outlined),
      clearable: true,
      onChanged: (value) => setState(() => _query = value),
    );
    final sort = UiSelect<ProjectSort>(
      key: const ValueKey('project-sort-select'),
      items: const {
        'Last modified': ProjectSort.lastModified,
        'Name': ProjectSort.name,
        'Created': ProjectSort.created,
      },
      value: _sort,
      label: 'Sort by',
      onChanged: (value) {
        if (value != null) setState(() => _sort = value);
      },
    );
    final clear = UiButton(
      key: const ValueKey('clear-project-filters'),
      onPressed: _clearFilters,
      variant: FButtonVariant.ghost,
      size: FButtonSizeVariant.sm,
      prefix: const Icon(Icons.filter_alt_off_outlined),
      child: const Text('CLEAR FILTERS'),
    );

    if (compact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          search,
          const SizedBox(height: 12),
          sort,
          if (_hasFilters) ...[
            const SizedBox(height: 4),
            Align(alignment: Alignment.centerLeft, child: clear),
          ],
        ],
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(child: search),
        const SizedBox(width: 12),
        SizedBox(width: 190, child: sort),
        if (_hasFilters) ...[const SizedBox(width: 4), clear],
      ],
    );
  }

  Widget _buildStatusTabs(
    BuildContext context,
    List<LocalProjectMetadata> projects,
    ProjectStatus selectedStatus,
  ) {
    final compact = MediaQuery.sizeOf(context).width < 420;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildBulkActionBar(context, projects, selectedStatus),
        const SizedBox(height: 10),
        FTabs(
          key: const ValueKey('project-status-tabs'),
          control: FTabControl.lifted(
            index: ProjectStatus.values.indexOf(selectedStatus),
            onChange: (index) =>
                ref.read(homeProjectStatusProvider.notifier).state =
                    ProjectStatus.values[index],
          ),
          scrollable: true,
          children: [
            for (final status in ProjectStatus.values)
              FTabEntry(
                label: ProjectStatusTabLabel(
                  label: _statusLabel(status),
                  count: _countFor(projects, status),
                  compact: compact,
                ),
                child: _buildProjectCollection(context, projects, status),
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
        variant: FButtonVariant.destructive,
        size: FButtonSizeVariant.sm,
        prefix: Icon(
          permanent ? Icons.delete_forever_outlined : Icons.delete_outline,
        ),
        child: Text(permanent ? 'EMPTY TRASH' : 'MOVE ALL TO TRASH'),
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
        for (final id in ids) {
          if (permanent) {
            await notifier.purgeProject(id);
          } else {
            await notifier.deleteProject(id);
          }
        }
      },
      successMessage: permanent
          ? '${projects.length} documents permanently deleted.'
          : '${projects.length} documents moved to Trash.',
    );
  }

  Widget _buildProjectCollection(
    BuildContext context,
    List<LocalProjectMetadata> projects,
    ProjectStatus status,
  ) {
    final statusProjects = projects
        .where((project) => project.status == status)
        .toList(growable: false);
    final visibleProjects = _filterAndSort(statusProjects);

    if (visibleProjects.isEmpty) {
      if (statusProjects.isNotEmpty && _query.trim().isNotEmpty) {
        return SizedBox(
          height: 260,
          child: UiEmptyState(
            icon: Icons.search_off_outlined,
            title: 'NO MATCHES',
            message: 'No documents match "${_query.trim()}" in this view.',
            action: UiButton(
              onPressed: _clearSearch,
              variant: FButtonVariant.outline,
              prefix: const Icon(Icons.close),
              child: const Text('CLEAR SEARCH'),
            ),
          ),
        );
      }
      return SizedBox(
        height: 260,
        child: _buildStatusEmptyState(context, status),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final availableWidth = constraints.maxWidth;
        if (!hasUsableProjectGridWidth(availableWidth)) {
          return const SizedBox.shrink();
        }
        final cardHeight = availableWidth < AppBreakpoints.compact
            ? 196.0
            : 214.0;
        return GridView.builder(
          key: ValueKey('project-grid-${status.name}'),
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.only(top: 8, bottom: 20),
          gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 320,
            mainAxisExtent: cardHeight,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
          ),
          itemCount: visibleProjects.length,
          itemBuilder: (context, index) {
            final project = visibleProjects[index];
            final notifier = ref.read(homeProjectsProvider.notifier);
            return ProjectCard(
              key: ValueKey(project.id),
              project: project,
              onTap: () => _openProject(context, project.id, project.name),
              onDelete: () => _confirmDelete(context, project),
              onRename: (newName) => _runProjectAction(
                context,
                () => notifier.renameProject(project.id, newName),
                successMessage: 'Document renamed.',
              ),
              onTogglePinned: () => _runProjectAction(
                context,
                () => notifier.togglePinned(project.id),
                successMessage: project.isPinned
                    ? 'Document unpinned.'
                    : 'Document pinned.',
              ),
              onArchive: () => _runProjectAction(
                context,
                () => notifier.archiveProject(project.id),
                successMessage: 'Document archived.',
              ),
              onRestore: () => _runProjectAction(
                context,
                () => notifier.restoreProject(project.id),
                successMessage: 'Document restored.',
              ),
              onDuplicate: () => _runProjectAction(
                context,
                () => notifier.duplicateProject(project.id),
                successMessage: 'Document duplicated.',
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
          spacing: 8,
          runSpacing: 8,
          children: [
            UiButton(
              onPressed: () => _createNewProject(context),
              prefix: const Icon(Icons.add),
              child: const Text('NEW DOCUMENT'),
            ),
            UiButton(
              onPressed: () => _createFlowchartProject(context),
              variant: FButtonVariant.outline,
              prefix: const Icon(Icons.account_tree_outlined),
              child: const Text('USE TEMPLATE'),
            ),
          ],
        );
      case ProjectStatus.archived:
        action = UiButton(
          onPressed: () => _setStatus(ProjectStatus.active),
          variant: FButtonVariant.outline,
          prefix: const Icon(Icons.folder_open_outlined),
          child: const Text('VIEW ACTIVE DOCUMENTS'),
        );
      case ProjectStatus.trashed:
        action = UiButton(
          onPressed: () => _setStatus(ProjectStatus.active),
          variant: FButtonVariant.outline,
          prefix: const Icon(Icons.arrow_back_outlined),
          child: const Text('BACK TO LIBRARY'),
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

  String _statusLabel(ProjectStatus status) => switch (status) {
    ProjectStatus.active => 'Active',
    ProjectStatus.archived => 'Archived',
    ProjectStatus.trashed => 'Trash',
  };

  IconData _statusIcon(ProjectStatus status) => switch (status) {
    ProjectStatus.active => Icons.dashboard_customize_outlined,
    ProjectStatus.archived => Icons.archive_outlined,
    ProjectStatus.trashed => Icons.delete_outline,
  };

  String _emptyTitle(ProjectStatus status) => switch (status) {
    ProjectStatus.active => 'NO ACTIVE DOCUMENTS',
    ProjectStatus.archived => 'ARCHIVE EMPTY',
    ProjectStatus.trashed => 'TRASH IS EMPTY',
  };

  String _emptyMessage(ProjectStatus status) => switch (status) {
    ProjectStatus.active =>
      'Start with a blank canvas or use a template to shape your next idea.',
    ProjectStatus.archived =>
      'Archived documents stay here until you are ready to bring them back.',
    ProjectStatus.trashed =>
      'Deleted documents can be restored from here before they are permanently removed.',
  };

  Future<void> _runProjectAction(
    BuildContext context,
    Future<void> Function() action, {
    String? successMessage,
  }) async {
    try {
      await action();
      if (context.mounted && successMessage != null) {
        showUiToast(context, successMessage, variant: UiToastVariant.success);
      }
    } catch (error) {
      if (context.mounted) {
        showUiToast(
          context,
          'Project action failed: $error',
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
          ? 'Document permanently deleted.'
          : 'Document moved to Trash.',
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
    } catch (error) {
      if (context.mounted) {
        showUiToast(
          context,
          'Could not create document: $error',
          variant: UiToastVariant.error,
        );
      }
    }
  }

  Future<void> _joinRoom(BuildContext context) async {
    final room = await context.push<CanvasRoom>('/join');
    if (!context.mounted || room == null) return;
    final storage = ref.read(localStorageServiceProvider);
    final projects = await storage.getProjects();
    if (!projects.any((project) => project.id == room.projectId)) {
      final now = DateTime.now();
      await storage.saveProjectMetadata(
        LocalProjectMetadata(
          id: room.projectId,
          name: room.projectName,
          createdAt: now,
          updatedAt: now,
        ),
      );
    }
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
      final nodes = instance.nodes;
      final edges = instance.edges;
      ref.read(documentNodesProvider.notifier).setNodes(nodes);
      ref.read(documentEdgesProvider.notifier).setEdges(edges);
      ref.read(viewportProvider.notifier).reset();

      if (context.mounted) {
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => CanvasScreen(
              projectId: meta.id,
              projectName: meta.name,
              onProjectNameChanged: (newName) => ref
                  .read(homeProjectsProvider.notifier)
                  .renameProject(meta.id, newName),
              onCreateProject: (tabContext) =>
                  _createNewProject(tabContext, replaceCurrent: true),
              onSelectDocument: (tabContext, tab) => _openProject(
                tabContext,
                tab.projectId,
                tab.name,
                replaceCurrent: true,
              ),
              onCloseDocument: _closeDocumentTab,
            ),
          ),
        );
      }
    } catch (error) {
      if (context.mounted) {
        showUiToast(
          context,
          'Could not create template: $error',
          variant: UiToastVariant.error,
        );
      }
    }
  }

  Future<void> _closeDocumentTab(
    BuildContext context,
    OpenDocumentTab tab,
    OpenDocumentTab? replacement,
    bool active,
  ) async {
    await ref.read(openDocumentTabsProvider.notifier).close(tab.projectId);
    if (!active || !context.mounted) return;

    if (replacement == null) {
      await Navigator.of(context).maybePop();
      return;
    }

    await _openProject(
      context,
      replacement.projectId,
      replacement.name,
      replaceCurrent: true,
    );
  }

  Future<void> _openProject(
    BuildContext context,
    String projectId,
    String name, {
    bool replaceCurrent = false,
    CollaborationRole? collaborationRole,
  }) async {
    final storage = ref.read(localStorageServiceProvider);
    final effectiveRole = collaborationRole;
    final CanvasDocument? doc;
    try {
      doc = await storage.loadDocument(projectId);
    } on LocalStorageException catch (error) {
      if (context.mounted) {
        showUiToast(context, error.message, variant: UiToastVariant.error);
      }
      return;
    }

    if (doc != null) {
      ref.read(documentNodesProvider.notifier).setNodes(doc.nodes);
      ref.read(documentEdgesProvider.notifier).setEdges(doc.edges);
      ref.read(documentAssetsProvider.notifier).setManifest(doc.assets);
      ref
          .read(viewportProvider.notifier)
          .setPosition(doc.viewport.x, doc.viewport.y);
      ref.read(viewportProvider.notifier).setZoom(doc.viewport.zoom);
    } else {
      ref.read(documentNodesProvider.notifier).setNodes([]);
      ref.read(documentEdgesProvider.notifier).setEdges([]);
      ref.read(documentAssetsProvider.notifier).clear();
      ref.read(viewportProvider.notifier).reset();
    }

    if (context.mounted) {
      final route = MaterialPageRoute(
        builder: (_) => CanvasScreen(
          projectId: projectId,
          projectName: name,
          collaborationRole: effectiveRole,
          onProjectNameChanged: (newName) => ref
              .read(homeProjectsProvider.notifier)
              .renameProject(projectId, newName),
          onCreateProject: (tabContext) =>
              _createNewProject(tabContext, replaceCurrent: true),
          onSelectDocument: (tabContext, tab) => _openProject(
            tabContext,
            tab.projectId,
            tab.name,
            replaceCurrent: true,
          ),
          onCloseDocument: _closeDocumentTab,
        ),
      );
      if (replaceCurrent) {
        await Navigator.pushReplacement(context, route);
      } else {
        await Navigator.push(context, route);
      }
    }
  }
}
