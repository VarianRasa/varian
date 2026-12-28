import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:uuid/uuid.dart';

import '../../../app/responsive.dart';
import '../../../app/theme.dart';
import '../../../app/widgets/ui_primitives.dart';
import '../../../domain/models/component_payload.dart';
import '../../../domain/models/design_tokens.dart';
import '../../../domain/models/node.dart';
import '../../../domain/models/node_payload.dart';
import '../../../domain/models/workspace_design_system.dart';
import '../../canvas/state/design_token_provider.dart';
import '../../canvas/state/document_nodes_provider.dart';
import '../data/design_system_repository.dart';
import '../domain/component_library.dart';
import '../state/design_system_provider.dart';

class ComponentLibraryDialog extends StatelessWidget {
  final List<CanvasNode> nodes;
  final bool readOnly;
  final ValueChanged<CanvasNode>? onInsert;
  final ComponentLibrary? initialLibrary;
  final Future<void> Function(ComponentLibrary library)? onLibraryChanged;
  final String? projectId;
  final Map<String, dynamic>? documentMetadata;
  final FutureOr<void> Function(List<DesignSystemSubscription> subscriptions)?
  onSubscriptionsChanged;
  final ValueChanged<List<CanvasNode>>? onInsertNodes;
  final FutureOr<void> Function(
    DesignTokenSet mergedTokens,
    List<DesignSystemSubscription> updatedSubscriptions,
  )?
  onTokensPulled;
  final Set<String>? locallyOverriddenTokenIds;

  const ComponentLibraryDialog({
    required this.nodes,
    this.readOnly = false,
    this.onInsert,
    this.initialLibrary,
    this.onLibraryChanged,
    this.projectId,
    this.documentMetadata,
    this.onSubscriptionsChanged,
    this.onInsertNodes,
    this.onTokensPulled,
    this.locallyOverriddenTokenIds,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final hasAmbientScope = _hasAmbientProviderScope(context);
    final body = _ComponentLibraryDialogBody(
      nodes: nodes,
      readOnly: readOnly,
      onInsert: onInsert,
      initialLibrary: initialLibrary,
      onLibraryChanged: onLibraryChanged,
      projectId: projectId,
      documentMetadata: documentMetadata,
      onSubscriptionsChanged: onSubscriptionsChanged,
      onInsertNodes: onInsertNodes,
      onTokensPulled: onTokensPulled,
      locallyOverriddenTokenIds: locallyOverriddenTokenIds,
      hasAmbientProviderScope: hasAmbientScope,
    );
    if (hasAmbientScope) return body;
    return ProviderScope(
      overrides: [
        designSystemRepositoryProvider.overrideWithValue(
          DesignSystemRepository(localStore: _MemoryDesignSystemLocalStore()),
        ),
      ],
      child: body,
    );
  }

  static bool _hasAmbientProviderScope(BuildContext context) {
    try {
      ProviderScope.containerOf(context, listen: false);
      return true;
    } on StateError {
      return false;
    }
  }
}

class _ComponentLibraryDialogBody extends ConsumerStatefulWidget {
  final List<CanvasNode> nodes;
  final bool readOnly;
  final ValueChanged<CanvasNode>? onInsert;
  final ComponentLibrary? initialLibrary;
  final Future<void> Function(ComponentLibrary library)? onLibraryChanged;
  final String? projectId;
  final Map<String, dynamic>? documentMetadata;
  final FutureOr<void> Function(List<DesignSystemSubscription> subscriptions)?
  onSubscriptionsChanged;
  final ValueChanged<List<CanvasNode>>? onInsertNodes;
  final FutureOr<void> Function(
    DesignTokenSet mergedTokens,
    List<DesignSystemSubscription> updatedSubscriptions,
  )?
  onTokensPulled;
  final Set<String>? locallyOverriddenTokenIds;
  final bool hasAmbientProviderScope;

  const _ComponentLibraryDialogBody({
    required this.nodes,
    required this.readOnly,
    required this.onInsert,
    required this.initialLibrary,
    required this.onLibraryChanged,
    required this.projectId,
    required this.documentMetadata,
    required this.onSubscriptionsChanged,
    required this.onInsertNodes,
    required this.onTokensPulled,
    required this.locallyOverriddenTokenIds,
    required this.hasAmbientProviderScope,
  });

  @override
  ConsumerState<_ComponentLibraryDialogBody> createState() =>
      _ComponentLibraryDialogBodyState();
}

class _ComponentLibraryDialogBodyState
    extends ConsumerState<_ComponentLibraryDialogBody> {
  final _queryController = TextEditingController();
  final _publishNameController = TextEditingController(
    text: 'Workspace Design System',
  );
  String _query = '';
  late ComponentLibrary _library;
  bool _publishedOnly = false;
  bool _pinnedOnly = false;
  int _tabIndex = 0;

  late List<DesignSystemSubscription> _subscriptions;
  List<DesignSystemUpdateAvailability> _checkedUpdates = const [];
  bool _publishing = false;
  bool _pulling = false;
  bool _resetLocalOverrides = false;
  bool _publishNameEdited = false;
  DesignSystemPublishResult? _lastPublishResult;
  int _updateCheckGeneration = 0;

  @override
  void initState() {
    super.initState();
    final discovered = ComponentLibrary.discover(widget.nodes);
    _library = (widget.initialLibrary ?? const ComponentLibrary()).merge(
      discovered,
    );
    _subscriptions = DesignSystemSubscription.listFromDocumentMetadata(
      widget.documentMetadata ?? const {},
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_refreshUpdateChecks());
    });
  }

  @override
  void didUpdateWidget(covariant _ComponentLibraryDialogBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.documentMetadata != widget.documentMetadata) {
      _subscriptions = DesignSystemSubscription.listFromDocumentMetadata(
        widget.documentMetadata ?? const {},
      );
      unawaited(_refreshUpdateChecks());
    }
  }

  @override
  void dispose() {
    _queryController.dispose();
    _publishNameController.dispose();
    super.dispose();
  }

  Future<void> _refreshUpdateChecks() async {
    if (!mounted) return;
    if (_subscriptions.isEmpty) {
      if (_checkedUpdates.isNotEmpty) {
        setState(() => _checkedUpdates = const []);
      }
      return;
    }
    final generation = ++_updateCheckGeneration;
    try {
      final updates = await ref
          .read(designSystemRepositoryProvider)
          .checkUpdates(_subscriptions);
      if (!mounted || generation != _updateCheckGeneration) return;
      setState(() => _checkedUpdates = updates);
    } catch (_) {
      // Fall back cleanly to in-memory comparison against loaded systems.
    }
  }

  List<DesignSystemUpdateAvailability> _effectiveUpdates(
    List<WorkspaceDesignSystem> systems,
  ) {
    if (_checkedUpdates.isNotEmpty) return _checkedUpdates;
    if (_subscriptions.isEmpty || systems.isEmpty) return const [];
    final byId = {for (final system in systems) system.id: system};
    final result = <DesignSystemUpdateAvailability>[];
    for (final sub in _subscriptions) {
      final latest = byId[sub.designSystemId];
      if (latest != null && latest.version > sub.syncedVersion) {
        result.add(
          DesignSystemUpdateAvailability(
            designSystemId: latest.id,
            name: latest.name,
            syncedVersion: sub.syncedVersion,
            latestVersion: latest.version,
            latestSystem: latest,
          ),
        );
      }
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final allEntries = _library.search(_query);
    final entries = _publishedOnly
        ? allEntries.where((entry) => entry.published).toList(growable: false)
        : allEntries;
    final visibleEntries = _pinnedOnly
        ? entries.where((entry) => entry.pinned).toList(growable: false)
        : entries;
    final systemsAsync = ref.watch(workspaceDesignSystemsProvider);
    final systems = systemsAsync.valueOrNull ?? const <WorkspaceDesignSystem>[];
    final updates = _effectiveUpdates(systems);

    if (!_publishNameEdited && widget.projectId != null) {
      final existingForProject = systems
          .where((s) => s.sourceProjectId == widget.projectId)
          .firstOrNull;
      if (existingForProject != null &&
          _publishNameController.text != existingForProject.name) {
        _publishNameController.text = existingForProject.name;
      }
    }

    final width = AppResponsive.dialogWidth(context, preferred: 760);
    final height = AppResponsive.dialogHeight(context, preferred: 600);

    return UiDialog(
      key: const ValueKey('component-library-dialog'),
      semanticsLabel: 'Component library',
      constraints: AppResponsive.dialogConstraints(
        context,
        maxWidth: 760,
        maxHeight: 600,
      ),
      builder: (context, style) => SizedBox(
        width: width,
        height: height,
        child: Padding(
          padding: AppResponsive.dialogPadding(context),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LayoutBuilder(
                builder: (context, constraints) {
                  final title = AppDialogHeader(
                    title: 'Component Library',
                    icon: LucideIcons.box,
                    closeTooltip: 'Close component library',
                    onClose: () => Navigator.of(context).pop(),
                    showRule: false,
                  );
                  final count = _tabIndex == 0
                      ? UiBadge('${visibleEntries.length} components')
                      : UiBadge(
                          '${systems.length} ${systems.length == 1 ? 'library' : 'libraries'}',
                          variant: updates.isNotEmpty
                              ? UiBadgeVariant.warning
                              : UiBadgeVariant.outline,
                        );
                  if (constraints.maxWidth < 420) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        title,
                        const SizedBox(height: AppSpacing.xs),
                        Align(alignment: Alignment.centerLeft, child: count),
                      ],
                    );
                  }
                  return Row(
                    children: [
                      Expanded(child: title),
                      const SizedBox(width: AppSpacing.sm),
                      count,
                    ],
                  );
                },
              ),
              const SizedBox(height: AppSpacing.sm),
              Expanded(
                child: UiTabs(
                  index: _tabIndex,
                  expands: true,
                  onChanged: (next) {
                    setState(() => _tabIndex = next);
                    if (next == 1) {
                      unawaited(_refreshUpdateChecks());
                    }
                  },
                  tabs: [
                    UiTabEntry(
                      label: const Text(
                        'Local',
                        key: ValueKey('component-library-tab-local'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.only(top: AppSpacing.sm),
                        child: _buildLocalTab(context, visibleEntries),
                      ),
                    ),
                    UiTabEntry(
                      label: Row(
                        key: const ValueKey('component-library-tab-team'),
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Flexible(
                            child: Text(
                              'Team Libraries',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (updates.isNotEmpty) ...[
                            const SizedBox(width: AppSpacing.xs),
                            UiBadge(
                              '${updates.length}',
                              variant: UiBadgeVariant.warning,
                            ),
                          ],
                        ],
                      ),
                      child: Padding(
                        padding: const EdgeInsets.only(top: AppSpacing.sm),
                        child: _buildTeamLibrariesTab(
                          context,
                          systemsAsync: systemsAsync,
                          systems: systems,
                          updates: updates,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Align(
                alignment: Alignment.centerRight,
                child: UiButton(
                  onPressed: () => Navigator.of(context).pop(),
                  variant: UiButtonVariant.ghost,
                  child: const Text('Close'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLocalTab(
    BuildContext context,
    List<ComponentLibraryEntry> visibleEntries,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        UiSurface(
          color: context.appTokens.panelElevated,
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            children: [
              UiTextField(
                controller: _queryController,
                label: 'Search components',
                hint: 'Name, description, or tag',
                prefix: const Icon(LucideIcons.search),
                onChanged: (value) => setState(() => _query = value),
              ),
              const SizedBox(height: AppSpacing.xs),
              UiSwitch(
                key: const ValueKey('component-published-only'),
                label: const Text('Show published only'),
                semanticsLabel: 'Show published components only',
                value: _publishedOnly,
                onChange: (value) => setState(() => _publishedOnly = value),
              ),
              UiSwitch(
                key: const ValueKey('component-pinned-only'),
                label: const Text('Show pinned only'),
                semanticsLabel: 'Show pinned components only',
                value: _pinnedOnly,
                onChange: (value) => setState(() => _pinnedOnly = value),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Expanded(
          child: visibleEntries.isEmpty
              ? UiSurface(
                  color: context.appTokens.panelElevated,
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: UiEmptyState(
                    icon: _pinnedOnly ? LucideIcons.pin : LucideIcons.box,
                    title: _pinnedOnly
                        ? 'NO PINNED COMPONENTS'
                        : _publishedOnly
                        ? 'NO PUBLISHED COMPONENTS'
                        : 'NO COMPONENTS FOUND',
                    message: _query.isEmpty
                        ? 'Try another filter to find a reusable component.'
                        : 'No components match “$_query”.',
                  ),
                )
              : ListView.separated(
                  itemCount: visibleEntries.length,
                  separatorBuilder: (_, _) =>
                      const SizedBox(height: AppSpacing.sm),
                  itemBuilder: (context, index) {
                    final entry = visibleEntries[index];
                    final source = widget.nodes
                        .where((node) => node.id == entry.sourceNodeId)
                        .firstOrNull;
                    final tokens = context.appTokens;
                    final metadata =
                        '${entry.description.isEmpty ? 'Component' : entry.description} / v${entry.version} / Used ${ComponentLibrary.usageCount(widget.nodes, entry.id)}x${entry.tags.isEmpty ? '' : ' / ${entry.tags.join(', ')}'}';
                    return UiSurface(
                      key: ValueKey('component-entry-${entry.id}'),
                      padding: const EdgeInsets.all(AppSpacing.md),
                      color: tokens.panelElevated,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(LucideIcons.box, color: tokens.accent),
                              const SizedBox(
                                width: AppSpacing.md - AppSpacing.xxs,
                              ),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Tooltip(
                                      message: entry.name,
                                      child: Text(
                                        entry.name,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodyMedium!
                                            .copyWith(
                                              fontWeight: FontWeight.w700,
                                            ),
                                      ),
                                    ),
                                    const SizedBox(height: AppSpacing.xxs + 1),
                                    Tooltip(
                                      message: metadata,
                                      child: Text(
                                        metadata,
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelSmall!
                                            .copyWith(color: tokens.textMuted),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          Wrap(
                            alignment: WrapAlignment.end,
                            spacing: AppSpacing.sm,
                            runSpacing: AppSpacing.sm,
                            children: [
                              UiIconButton(
                                key: ValueKey('component-pin-${entry.id}'),
                                icon: LucideIcons.pin,
                                tooltip: entry.pinned
                                    ? 'Unpin component'
                                    : 'Pin component',
                                selected: entry.pinned,
                                onPressed: widget.readOnly
                                    ? null
                                    : () => unawaited(
                                        _setPinned(entry.id, !entry.pinned),
                                      ),
                              ),
                              UiBadge(
                                entry.published ? 'Published' : 'Draft',
                                variant: entry.published
                                    ? UiBadgeVariant.success
                                    : UiBadgeVariant.outline,
                              ),
                              if (!widget.readOnly && source != null)
                                UiButton(
                                  key: ValueKey(
                                    'component-${entry.published ? 'un' : ''}publish-${entry.id}',
                                  ),
                                  onPressed: () => unawaited(
                                    _setPublished(entry.id, !entry.published),
                                  ),
                                  variant: UiButtonVariant.ghost,
                                  size: UiButtonSize.sm,
                                  child: Text(
                                    entry.published ? 'Unpublish' : 'Publish',
                                  ),
                                ),
                              if (entry.published &&
                                  !widget.readOnly &&
                                  source != null &&
                                  widget.onInsert != null)
                                UiButton(
                                  key: ValueKey('component-insert-${entry.id}'),
                                  onPressed: () {
                                    final instance =
                                        ComponentInstanceFactory.createInstance(
                                          source,
                                          origin: const Offset(100, 100),
                                        );
                                    widget.onInsert!(instance);
                                    if (Navigator.of(context).canPop()) {
                                      Navigator.of(context).pop();
                                    }
                                  },
                                  size: UiButtonSize.sm,
                                  child: const Text('Insert'),
                                ),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildTeamLibrariesTab(
    BuildContext context, {
    required AsyncValue<List<WorkspaceDesignSystem>> systemsAsync,
    required List<WorkspaceDesignSystem> systems,
    required List<DesignSystemUpdateAvailability> updates,
  }) {
    final tokens = context.appTokens;
    final repository = ref.watch(designSystemRepositoryProvider);
    final tokenSet = ref.watch(designTokenSetProvider);
    final activeBrandKit = ref.watch(activeBrandKitProvider);
    final masterCount = _localMasterNodes().length;
    final syncNotice = _lastPublishResult?.notice ?? repository.statusNotice;
    final subscribedById = {
      for (final sub in _subscriptions) sub.designSystemId: sub,
    };

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (syncNotice != null || _lastPublishResult != null) ...[
            UiSurface(
              key: const ValueKey('team-library-sync-notice'),
              color: tokens.panelElevated,
              padding: const EdgeInsets.all(AppSpacing.sm),
              child: Row(
                children: [
                  Icon(
                    _lastPublishResult?.isSyncedToCloud == true
                        ? LucideIcons.cloud
                        : LucideIcons.cloudOff,
                    size: AppIconSize.regular,
                    color: _lastPublishResult?.isSyncedToCloud == true
                        ? tokens.success
                        : tokens.warning,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      syncNotice ??
                          'Synced v${_lastPublishResult!.designSystem.version} to workspace',
                      style: Theme.of(
                        context,
                      ).textTheme.labelMedium!.copyWith(color: tokens.text),
                    ),
                  ),
                  UiBadge(
                    _syncStatusLabel(
                      _lastPublishResult?.syncStatus,
                      repository.isAuthenticated,
                    ),
                    variant: _lastPublishResult?.isSyncedToCloud == true
                        ? UiBadgeVariant.success
                        : UiBadgeVariant.outline,
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
          UiSurface(
            color: tokens.panelElevated,
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Publish current document',
                  style: Theme.of(
                    context,
                  ).textTheme.bodyMedium!.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: AppSpacing.xxs),
                Text(
                  '${tokenSet.entries.length} tokens · Brand Kit: ${activeBrandKit.name} · $masterCount master ${masterCount == 1 ? 'component' : 'components'}',
                  style: Theme.of(
                    context,
                  ).textTheme.labelSmall!.copyWith(color: tokens.textMuted),
                ),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: UiTextField(
                        key: const ValueKey('team-library-publish-name'),
                        controller: _publishNameController,
                        enabled: !widget.readOnly && !_publishing,
                        label: 'Library name',
                        hint: 'Workspace Design System',
                        onChanged: (_) => _publishNameEdited = true,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    UiButton(
                      key: const ValueKey('team-library-publish-button'),
                      onPressed: widget.readOnly || _publishing
                          ? null
                          : () => unawaited(_publishCurrentLibrary(systems)),
                      prefix: const Icon(LucideIcons.upload, size: 14),
                      size: UiButtonSize.sm,
                      child: Text(
                        _publishing
                            ? 'Publishing...'
                            : 'Publish to Workspace Library',
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (updates.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            UiSurface(
              key: const ValueKey('team-library-updates-banner'),
              color: tokens.accentSoft,
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(
                        LucideIcons.refreshCw,
                        size: AppIconSize.regular,
                        color: tokens.accent,
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text(
                          'Updates available (${updates.map((u) => '${u.name}: v${u.syncedVersion} -> v${u.latestVersion}').join(', ')})',
                          style: Theme.of(context).textTheme.bodySmall!
                              .copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.sm,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          UiCheckbox(
                            key: const ValueKey(
                              'team-library-reset-overrides-checkbox',
                            ),
                            value: _resetLocalOverrides,
                            enabled: !widget.readOnly && !_pulling,
                            semanticsLabel: 'Reset local overrides',
                            onChange: (value) =>
                                setState(() => _resetLocalOverrides = value),
                          ),
                          const SizedBox(width: AppSpacing.xs),
                          Text(
                            'Reset local overrides',
                            style: Theme.of(context).textTheme.labelMedium,
                          ),
                        ],
                      ),
                      UiButton(
                        key: const ValueKey('team-library-pull-updates-button'),
                        onPressed: widget.readOnly || _pulling
                            ? null
                            : () => unawaited(_pullUpdates(systems, updates)),
                        size: UiButtonSize.sm,
                        prefix: const Icon(LucideIcons.download, size: 14),
                        child: Text(_pulling ? 'Pulling...' : 'Pull Updates'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          if (systemsAsync.isLoading && systems.isEmpty)
            const Padding(
              padding: EdgeInsets.all(AppSpacing.lg),
              child: UiLoadingState(label: 'Loading workspace libraries'),
            )
          else if (systems.isEmpty)
            UiSurface(
              color: tokens.panelElevated,
              padding: const EdgeInsets.all(AppSpacing.md),
              child: const UiEmptyState(
                icon: LucideIcons.library,
                title: 'NO TEAM LIBRARIES YET',
                message:
                    'Publish your current tokens, brand kit, and master components to share across projects.',
              ),
            )
          else
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < systems.length; i++) ...[
                  if (i > 0) const SizedBox(height: AppSpacing.sm),
                  _buildTeamLibraryCard(
                    context,
                    system: systems[i],
                    subscription: subscribedById[systems[i].id],
                  ),
                ],
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildTeamLibraryCard(
    BuildContext context, {
    required WorkspaceDesignSystem system,
    required DesignSystemSubscription? subscription,
  }) {
    final tokens = context.appTokens;
    final isSubscribed = subscription != null;
    final hasUpdate =
        subscription != null && system.version > subscription.syncedVersion;
    final componentIds = <String>{
      ...system.components.entries.keys,
      ...system.componentMasterSubtrees.keys,
    }.toList()..sort();

    return UiSurface(
      key: ValueKey('team-library-card-${system.id}'),
      color: tokens.panelElevated,
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(LucideIcons.library, color: tokens.accent),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      system.name,
                      style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xxs),
                    Text(
                      'v${system.version} · ${system.effectiveTokens().entries.length} tokens · ${componentIds.length} ${componentIds.length == 1 ? 'component' : 'components'}${system.activeBrandKit != null ? ' · Brand: ${system.activeBrandKit!.name}' : ''}',
                      style: Theme.of(
                        context,
                      ).textTheme.labelSmall!.copyWith(color: tokens.textMuted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (hasUpdate)
                    UiBadge(
                      'v${subscription.syncedVersion} -> v${system.version}',
                      variant: UiBadgeVariant.warning,
                    )
                  else if (isSubscribed)
                    const UiBadge('Linked', variant: UiBadgeVariant.success),
                  UiButton(
                    key: ValueKey(
                      'team-library-${isSubscribed ? 'unlink' : 'link'}-${system.id}',
                    ),
                    variant: isSubscribed
                        ? UiButtonVariant.ghost
                        : UiButtonVariant.secondary,
                    size: UiButtonSize.sm,
                    onPressed: widget.readOnly
                        ? null
                        : () => unawaited(
                            _toggleSubscription(
                              system,
                              subscribe: !isSubscribed,
                            ),
                          ),
                    child: Text(isSubscribed ? 'Unlink' : 'Link'),
                  ),
                ],
              ),
            ],
          ),
          if (componentIds.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            const Divider(height: 1),
            const SizedBox(height: AppSpacing.sm),
            for (final componentId in componentIds) ...[
              _buildTeamComponentRow(
                context,
                system: system,
                componentId: componentId,
              ),
              const SizedBox(height: AppSpacing.xs),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildTeamComponentRow(
    BuildContext context, {
    required WorkspaceDesignSystem system,
    required String componentId,
  }) {
    final tokens = context.appTokens;
    final entry = system.components.entries[componentId];
    final subtree = system.componentMasterSubtrees[componentId];
    final name = entry?.name ?? subtree?.firstOrNull?.name ?? componentId;
    final description = entry?.description ?? '';

    return Row(
      children: [
        Icon(LucideIcons.box, size: 14, color: tokens.textMuted),
        const SizedBox(width: AppSpacing.xs),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall!.copyWith(fontWeight: FontWeight.w600),
              ),
              if (description.isNotEmpty)
                Text(
                  description,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(
                    context,
                  ).textTheme.labelSmall!.copyWith(color: tokens.textMuted),
                ),
            ],
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        UiButton(
          key: ValueKey('team-component-insert-${system.id}-$componentId'),
          size: UiButtonSize.sm,
          onPressed: widget.readOnly
              ? null
              : () => _insertTeamComponent(system, componentId),
          child: const Text('Insert Team Component'),
        ),
      ],
    );
  }

  List<CanvasNode> _localMasterNodes() => widget.nodes
      .where(
        (node) =>
            node.type == NodeType.component &&
            node.payload is ComponentPayload &&
            (node.payload as ComponentPayload).isMaster,
      )
      .toList(growable: false);

  List<CanvasNode> _collectMasterSubtree(CanvasNode master) {
    final result = <CanvasNode>[master];
    final visited = <String>{master.id};
    final queue = <String>[master.id];
    while (queue.isNotEmpty) {
      final parentId = queue.removeAt(0);
      for (final node in widget.nodes) {
        if (node.parentId == parentId && visited.add(node.id)) {
          result.add(node);
          queue.add(node.id);
        }
      }
    }
    return List<CanvasNode>.unmodifiable(result);
  }

  Future<void> _publishCurrentLibrary(
    List<WorkspaceDesignSystem> existingSystems,
  ) async {
    if (widget.readOnly || _publishing) return;
    final name = _publishNameController.text.trim();
    if (name.isEmpty) {
      showUiToast(
        context,
        'Enter a library name before publishing.',
        variant: UiToastVariant.error,
      );
      return;
    }

    setState(() => _publishing = true);
    try {
      final tokenSet = ref.read(designTokenSetProvider);
      final brandKit = ref.read(activeBrandKitProvider);
      final repository = ref.read(designSystemRepositoryProvider);
      final masters = _localMasterNodes();

      var publishedLibrary = _library;
      final subtrees = <String, List<CanvasNode>>{};
      for (final master in masters) {
        final payload = master.payload as ComponentPayload;
        final componentId = payload.masterComponentId.isEmpty
            ? master.id
            : payload.masterComponentId;
        final existingEntry = publishedLibrary.entries[componentId];
        publishedLibrary = publishedLibrary.upsert(
          (existingEntry ??
                  ComponentLibraryEntry(
                    id: componentId,
                    sourceNodeId: master.id,
                    name: payload.componentName,
                    description: payload.description,
                    updatedAt: DateTime.now().toUtc(),
                  ))
              .copyWith(
                sourceNodeId: master.id,
                name: payload.componentName,
                description: payload.description,
                published: true,
                updatedAt: DateTime.now().toUtc(),
              ),
        );
        subtrees[componentId] = _collectMasterSubtree(master);
      }

      WorkspaceDesignSystem? existing;
      if (widget.projectId != null && widget.projectId!.trim().isNotEmpty) {
        existing = existingSystems
            .where((s) => s.sourceProjectId == widget.projectId)
            .firstOrNull;
      }
      existing ??= existingSystems
          .where((s) => s.name.toLowerCase() == name.toLowerCase())
          .firstOrNull;

      final mergedBrandKits = <WorkspaceBrandKit>[
        brandKit,
        for (final kit in existing?.brandKits ?? const <WorkspaceBrandKit>[])
          if (kit.id != brandKit.id) kit,
      ];

      final ownerId = repository.remoteGateway?.currentUserId ?? 'guest';
      final draft = WorkspaceDesignSystem(
        id: existing?.id ?? const Uuid().v4(),
        ownerId: existing?.ownerId.isNotEmpty == true
            ? existing!.ownerId
            : ownerId,
        sourceProjectId: widget.projectId ?? existing?.sourceProjectId,
        name: name,
        version: existing?.version ?? 1,
        tokens: tokenSet,
        brandKits: mergedBrandKits,
        activeBrandKitId: brandKit.id,
        components: publishedLibrary,
        componentMasterSubtrees: subtrees,
        updatedAt: DateTime.now().toUtc(),
      );

      final result = await ref
          .read(workspaceDesignSystemsProvider.notifier)
          .publish(draft, expectedVersion: existing?.version);

      if (!mounted) return;
      setState(() => _lastPublishResult = result);
      unawaited(_refreshUpdateChecks());
      showUiToast(
        context,
        result.notice ??
            'Published "${result.designSystem.name}" (v${result.designSystem.version}).',
        variant: result.isSyncedToCloud
            ? UiToastVariant.success
            : UiToastVariant.info,
      );
    } catch (error) {
      if (!mounted) return;
      showUiToast(
        context,
        'Publish failed: $error',
        variant: UiToastVariant.error,
      );
    } finally {
      if (mounted) setState(() => _publishing = false);
    }
  }

  Future<void> _toggleSubscription(
    WorkspaceDesignSystem system, {
    required bool subscribe,
  }) async {
    if (widget.readOnly) return;
    final notifier = ref.read(workspaceDesignSystemsProvider.notifier);
    final projectId = widget.projectId?.trim();
    try {
      if (projectId != null && projectId.isNotEmpty) {
        if (subscribe) {
          await notifier.linkToProject(projectId, system.id);
        } else {
          await notifier.unlinkFromProject(projectId, system.id);
        }
      }

      final nextSubscriptions = <DesignSystemSubscription>[
        for (final sub in _subscriptions)
          if (sub.designSystemId != system.id) sub,
        if (subscribe)
          DesignSystemSubscription(
            designSystemId: system.id,
            name: system.name,
            syncedVersion: system.version,
            syncedAt: DateTime.now().toUtc(),
          ),
      ];
      if (!mounted) return;
      setState(() {
        _subscriptions = List<DesignSystemSubscription>.unmodifiable(
          nextSubscriptions,
        );
      });
      await widget.onSubscriptionsChanged?.call(_subscriptions);
      unawaited(_refreshUpdateChecks());
    } catch (error) {
      if (!mounted) return;
      showUiToast(
        context,
        'Failed to update library link: $error',
        variant: UiToastVariant.error,
      );
    }
  }

  Set<String> _resolveLocallyOverriddenTokenIds(
    DesignTokenSet currentTokens,
    List<DesignSystemSubscription> subscriptions,
  ) {
    final result = <String>{...?widget.locallyOverriddenTokenIds};
    final rawMetaIds = widget.documentMetadata?['locallyOverriddenTokenIds'];
    if (rawMetaIds is List) {
      for (final item in rawMetaIds) {
        if (item is String && item.trim().isNotEmpty) {
          result.add(item.trim());
        }
      }
    }
    if (subscriptions.isNotEmpty) {
      DateTime? latestSyncAt;
      for (final sub in subscriptions) {
        if (latestSyncAt == null || sub.syncedAt.isAfter(latestSyncAt)) {
          latestSyncAt = sub.syncedAt;
        }
      }
      if (latestSyncAt != null && latestSyncAt.millisecondsSinceEpoch > 0) {
        for (final token in currentTokens.entries.values) {
          if (token.updatedAt.isAfter(latestSyncAt)) {
            result.add(token.id);
          }
        }
      }
    }
    return result;
  }

  Future<void> _pullUpdates(
    List<WorkspaceDesignSystem> systems,
    List<DesignSystemUpdateAvailability> updates,
  ) async {
    if (widget.readOnly || _pulling || updates.isEmpty) return;
    setState(() => _pulling = true);
    try {
      final latestById = <String, WorkspaceDesignSystem>{
        for (final system in systems) system.id: system,
        for (final update in updates)
          update.designSystemId: update.latestSystem,
      };
      final orderedSystems = <WorkspaceDesignSystem>[
        for (final sub in _subscriptions)
          if (latestById[sub.designSystemId] != null)
            latestById[sub.designSystemId]!,
      ];
      final currentTokens = ref.read(designTokenSetProvider);
      final overriddenIds = _resolveLocallyOverriddenTokenIds(
        currentTokens,
        _subscriptions,
      );
      final pullResult = DesignSystemPullPlanner.planTokenPull(
        currentTokens: currentTokens,
        subscribedSystems: orderedSystems,
        locallyOverriddenTokenIds: overriddenIds,
        resetLocalOverrides: _resetLocalOverrides,
      );

      ref.read(designTokenSetProvider.notifier).setSet(pullResult.mergedTokens);

      final now = DateTime.now().toUtc();
      final nextSubscriptions = _subscriptions
          .map((sub) {
            final latest = latestById[sub.designSystemId];
            if (latest == null) return sub;
            return sub.copyWith(
              name: latest.name,
              syncedVersion: latest.version,
              syncedAt: now,
            );
          })
          .toList(growable: false);

      if (!mounted) return;
      setState(() {
        _subscriptions = List<DesignSystemSubscription>.unmodifiable(
          nextSubscriptions,
        );
        _checkedUpdates = const [];
      });
      await widget.onSubscriptionsChanged?.call(_subscriptions);
      await widget.onTokensPulled?.call(
        pullResult.mergedTokens,
        _subscriptions,
      );
      if (!mounted) return;
      final preservedCount = pullResult.preservedOverrideTokenIds.length;
      final updatedCount = pullResult.updatedTokenIds.length;
      final summary = preservedCount > 0
          ? 'Pulled $updatedCount token update(s); preserved $preservedCount local override(s).'
          : 'Pulled $updatedCount token update(s).';
      showUiToast(context, summary, variant: UiToastVariant.success);
    } catch (error) {
      if (!mounted) return;
      showUiToast(
        context,
        'Pull updates failed: $error',
        variant: UiToastVariant.error,
      );
    } finally {
      if (mounted) setState(() => _pulling = false);
    }
  }

  void _insertTeamComponent(WorkspaceDesignSystem system, String componentId) {
    if (widget.readOnly) return;
    try {
      final insertion = DesignSystemPullPlanner.buildCachedMasterAndInstance(
        system: system,
        componentId: componentId,
        position: const Offset(120, 120),
      );
      final insertedNodes = <CanvasNode>[
        insertion.cachedMaster,
        insertion.instance,
      ];

      if (widget.onInsertNodes != null) {
        widget.onInsertNodes!(insertedNodes);
      } else if (widget.hasAmbientProviderScope) {
        final nodesNotifier = ref.read(documentNodesProvider.notifier);
        nodesNotifier.beginTransaction(name: 'Insert team component');
        try {
          nodesNotifier.addNode(
            insertion.cachedMaster,
            adoptContainedNodes: false,
          );
          nodesNotifier.addNode(insertion.instance, adoptContainedNodes: false);
          nodesNotifier.commitTransaction();
        } catch (_) {
          nodesNotifier.cancelTransaction();
          rethrow;
        }
      } else if (widget.onInsert != null) {
        widget.onInsert!(insertion.cachedMaster);
        widget.onInsert!(insertion.instance);
      }

      if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      }
    } catch (error) {
      showUiToast(
        context,
        'Component insert failed: $error',
        variant: UiToastVariant.error,
      );
    }
  }

  String _syncStatusLabel(
    DesignSystemSyncStatus? status,
    bool isAuthenticated,
  ) {
    if (status == DesignSystemSyncStatus.synced) return 'Synced';
    if (status == DesignSystemSyncStatus.localOnlyOffline) return 'Offline';
    if (status == DesignSystemSyncStatus.localOnlyGuest || !isAuthenticated) {
      return 'Local only';
    }
    return 'Ready';
  }

  Future<void> _setPublished(String id, bool published) async {
    final next = _library.setPublished(id, published);
    if (next == _library) return;
    setState(() => _library = next);
    final callback = widget.onLibraryChanged;
    if (callback == null) return;
    try {
      await callback(next);
    } catch (error) {
      if (!mounted) return;
      showUiToast(
        context,
        'Component library save failed: $error',
        variant: UiToastVariant.error,
      );
    }
  }

  Future<void> _setPinned(String id, bool pinned) async {
    final next = _library.setPinned(id, pinned);
    if (next == _library) return;
    setState(() => _library = next);
    final callback = widget.onLibraryChanged;
    if (callback == null) return;
    try {
      await callback(next);
    } catch (error) {
      if (!mounted) return;
      showUiToast(
        context,
        'Component library save failed: $error',
        variant: UiToastVariant.error,
      );
    }
  }
}

class _MemoryDesignSystemLocalStore implements DesignSystemLocalStore {
  final Map<String, List<WorkspaceDesignSystem>> _systemsByScope = {};
  final Map<String, List<String>> _linksByScope = {};

  @override
  Future<List<WorkspaceDesignSystem>> loadAll({
    required String scopeKey,
  }) async => List<WorkspaceDesignSystem>.unmodifiable(
    _systemsByScope[scopeKey] ?? const [],
  );

  @override
  Future<void> saveAll(
    List<WorkspaceDesignSystem> systems, {
    required String scopeKey,
  }) async {
    _systemsByScope[scopeKey] = List<WorkspaceDesignSystem>.unmodifiable(
      systems,
    );
  }

  @override
  Future<void> upsert(
    WorkspaceDesignSystem system, {
    required String scopeKey,
  }) async {
    final existing = _systemsByScope[scopeKey] ?? const [];
    _systemsByScope[scopeKey] = List<WorkspaceDesignSystem>.unmodifiable([
      system,
      for (final item in existing)
        if (item.id != system.id) item,
    ]);
  }

  @override
  Future<List<String>> loadProjectLinks(
    String projectId, {
    required String scopeKey,
  }) async => List<String>.unmodifiable(
    _linksByScope['$scopeKey:$projectId'] ?? const [],
  );

  @override
  Future<void> saveProjectLinks(
    String projectId,
    List<String> designSystemIds, {
    required String scopeKey,
  }) async {
    _linksByScope['$scopeKey:$projectId'] = List<String>.unmodifiable(
      designSystemIds,
    );
  }
}
