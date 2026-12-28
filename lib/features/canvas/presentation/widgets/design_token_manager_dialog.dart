import 'dart:async';

import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/responsive.dart';
import '../../../../app/theme.dart';
import '../../../../app/widgets/ui_primitives.dart';
import '../../../../domain/models/design_tokens.dart';
import '../../../../domain/models/workspace_design_system.dart';
import '../../../components/data/design_system_repository.dart';
import '../../../components/state/design_system_provider.dart';
import '../../state/design_token_provider.dart';

class DesignTokenManagerDialog extends ConsumerStatefulWidget {
  final bool readOnly;
  final Map<String, dynamic>? documentMetadata;
  final FutureOr<void> Function(List<DesignSystemSubscription> subscriptions)?
  onSubscriptionsChanged;
  final FutureOr<void> Function(
    DesignTokenSet mergedTokens,
    List<DesignSystemSubscription> updatedSubscriptions,
  )?
  onTokensPulled;
  final Set<String>? locallyOverriddenTokenIds;

  const DesignTokenManagerDialog({
    this.readOnly = false,
    this.documentMetadata,
    this.onSubscriptionsChanged,
    this.onTokensPulled,
    this.locallyOverriddenTokenIds,
    super.key,
  });

  @override
  ConsumerState<DesignTokenManagerDialog> createState() =>
      _DesignTokenManagerDialogState();
}

class _DesignTokenManagerDialogState
    extends ConsumerState<DesignTokenManagerDialog> {
  static const List<String> _sizeUnits = [
    'px',
    'rem',
    'em',
    'vh',
    'vw',
    'dvh',
    'dvw',
    '%',
    'ch',
  ];
  static const Map<String, String> _breakpointItems = {
    'Large (>=1280px)': 'large',
    'Medium (<=991px)': 'medium',
    'Small (<=767px)': 'small',
    'Tiny (<=479px)': 'tiny',
  };
  static const String _allCollectionsKey = '__all__';

  final _idController = TextEditingController();
  final _nameController = TextEditingController();
  final _valueController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _modesController = TextEditingController(text: 'base');
  final _modeValuesController = TextEditingController();
  final _stylesheetController = TextEditingController();
  final _collectionNameController = TextEditingController();
  final _collectionModesController = TextEditingController(text: 'base');
  DesignTokenType _type = DesignTokenType.string;
  String? _unit = 'px';
  String _selectedCollectionId = _allCollectionsKey;
  String _formCollectionId = 'default';
  String _bpBindingKey = 'medium';
  bool _creatingCollection = false;
  String? _editingId;
  String _previewMode = 'base';
  String _query = '';
  late List<DesignSystemSubscription> _subscriptions;
  List<DesignSystemUpdateAvailability> _checkedUpdates = const [];
  bool _pullingTeamUpdates = false;
  int _updateCheckGeneration = 0;

  @override
  void initState() {
    super.initState();
    _subscriptions = DesignSystemSubscription.listFromDocumentMetadata(
      widget.documentMetadata ?? const {},
    );
    if (_subscriptions.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        unawaited(_refreshTeamUpdates());
      });
    }
  }

  @override
  void didUpdateWidget(covariant DesignTokenManagerDialog oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.documentMetadata != widget.documentMetadata) {
      _subscriptions = DesignSystemSubscription.listFromDocumentMetadata(
        widget.documentMetadata ?? const {},
      );
      unawaited(_refreshTeamUpdates());
    }
  }

  Future<void> _refreshTeamUpdates() async {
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
      // Fallback to in-memory comparison against workspaceDesignSystemsProvider.
    }
  }

  List<DesignSystemUpdateAvailability> _resolveTeamUpdates(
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

  Set<String> _resolveLocallyOverriddenTokenIds(DesignTokenSet currentTokens) {
    final result = <String>{...?widget.locallyOverriddenTokenIds};
    final rawMetaIds = widget.documentMetadata?['locallyOverriddenTokenIds'];
    if (rawMetaIds is List) {
      for (final item in rawMetaIds) {
        if (item is String && item.trim().isNotEmpty) {
          result.add(item.trim());
        }
      }
    }
    if (_subscriptions.isNotEmpty) {
      DateTime? latestSyncAt;
      for (final sub in _subscriptions) {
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

  Future<void> _pullTeamTokenUpdates(
    List<WorkspaceDesignSystem> systems,
    List<DesignSystemUpdateAvailability> updates,
  ) async {
    if (widget.readOnly || _pullingTeamUpdates || updates.isEmpty) return;
    setState(() => _pullingTeamUpdates = true);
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
      final pullResult = DesignSystemPullPlanner.planTokenPull(
        currentTokens: currentTokens,
        subscribedSystems: orderedSystems,
        locallyOverriddenTokenIds: _resolveLocallyOverriddenTokenIds(
          currentTokens,
        ),
        resetLocalOverrides: false,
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
      showUiToast(
        context,
        'Pulled ${pullResult.updatedTokenIds.length} token update(s) from Team Libraries.',
        variant: UiToastVariant.success,
      );
    } catch (error) {
      if (!mounted) return;
      showUiToast(
        context,
        'Failed to pull token updates: $error',
        variant: UiToastVariant.error,
      );
    } finally {
      if (mounted) setState(() => _pullingTeamUpdates = false);
    }
  }

  @override
  void dispose() {
    _idController.dispose();
    _nameController.dispose();
    _valueController.dispose();
    _descriptionController.dispose();
    _modesController.dispose();
    _modeValuesController.dispose();
    _stylesheetController.dispose();
    _collectionNameController.dispose();
    _collectionModesController.dispose();
    super.dispose();
  }

  void _resetForm() {
    setState(() {
      _editingId = null;
      _idController.clear();
      _nameController.clear();
      _valueController.clear();
      _descriptionController.clear();
      _modesController.text = ref.read(designTokenSetProvider).modes.join(', ');
      _modeValuesController.clear();
      _type = DesignTokenType.string;
      _unit = 'px';
      _formCollectionId = _selectedCollectionId == _allCollectionsKey
          ? 'default'
          : _selectedCollectionId;
    });
  }

  void _edit(DesignToken token) {
    final set = ref.read(designTokenSetProvider);
    final modeValues = token.modeValues.entries
        .map((entry) => '${entry.key}=${entry.value}')
        .join(', ');
    setState(() {
      _editingId = token.id;
      _idController.text = token.id;
      _nameController.text = token.name;
      _valueController.text = token.value.toString();
      _descriptionController.text = token.description ?? '';
      _modesController.text = set.modes.join(', ');
      _modeValuesController.text = modeValues;
      _type = token.type;
      _unit =
          token.unit ?? (token.type == DesignTokenType.percentage ? '%' : 'px');
      _formCollectionId = token.collectionId.isEmpty
          ? 'default'
          : token.collectionId;
    });
  }

  Object? _parseTypedValue(String raw) {
    final value = raw.trim();
    if (value.isEmpty) return null;
    switch (_type) {
      case DesignTokenType.number:
        return double.tryParse(value);
      case DesignTokenType.boolean:
        if (value.toLowerCase() == 'true') return true;
        if (value.toLowerCase() == 'false') return false;
        return null;
      case DesignTokenType.size:
      case DesignTokenType.percentage:
        final intVal = int.tryParse(value);
        if (intVal != null) return intVal;
        final dblVal = double.tryParse(value);
        if (dblVal != null && dblVal.isFinite) return dblVal;
        return value;
      case DesignTokenType.color:
      case DesignTokenType.string:
      case DesignTokenType.fontFamily:
        return value;
    }
  }

  Object? _parseValue(String raw) => _parseTypedValue(raw);

  Object? _parseModeValue(String raw) => _parseTypedValue(raw);

  void _createCollection() {
    if (widget.readOnly) return;
    final name = _collectionNameController.text.trim();
    if (name.isEmpty) return;
    final current = ref.read(designTokenSetProvider);
    var baseId = name
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9_-]+'), '-')
        .replaceAll(RegExp(r'-{2,}'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    if (baseId.isEmpty || baseId == 'default' || baseId == _allCollectionsKey) {
      baseId = 'collection-${current.collections.length + 1}';
    }
    var id = baseId;
    var suffix = 2;
    while (current.collections.any((c) => c.id == id)) {
      id = '$baseId-$suffix';
      suffix++;
    }
    final modes = _collectionModesController.text
        .split(',')
        .map((m) => m.trim())
        .where((m) => m.isNotEmpty)
        .toSet()
        .toList(growable: false);
    final collection = DesignTokenCollection(
      id: id,
      name: name,
      order: current.collections.length,
      modes: modes.isEmpty ? const ['base'] : modes,
    );
    ref.read(designTokenSetProvider.notifier).upsertCollection(collection);
    setState(() {
      _selectedCollectionId = id;
      _formCollectionId = id;
      _creatingCollection = false;
      _collectionNameController.clear();
      _collectionModesController.text = 'base';
    });
  }

  void _setCollectionBreakpointMode(
    DesignTokenCollection collection,
    String breakpointKey,
    String mode,
  ) {
    if (widget.readOnly) return;
    final nextMap = Map<String, String>.from(collection.breakpointModes);
    final trimmed = mode.trim();
    if (trimmed.isEmpty) {
      nextMap.remove(breakpointKey);
    } else {
      nextMap[breakpointKey] = trimmed;
    }
    ref
        .read(designTokenSetProvider.notifier)
        .upsertCollection(
          collection.copyWith(
            breakpointModes: Map<String, String>.unmodifiable(nextMap),
          ),
        );
  }

  void _save() {
    if (widget.readOnly) return;
    final id = _idController.text.trim();
    final name = _nameController.text.trim();
    final value = _parseValue(_valueController.text);
    if (id.isEmpty || name.isEmpty || value == null) return;

    final modes = _modesController.text
        .split(',')
        .map((mode) => mode.trim())
        .where((mode) => mode.isNotEmpty)
        .toSet()
        .toList(growable: false);
    if (modes.isEmpty) modes.add('base');
    final modeValues = <String, Object>{};
    for (final part in _modeValuesController.text.split(',')) {
      final separator = part.indexOf('=');
      if (separator <= 0) continue;
      final mode = part.substring(0, separator).trim();
      final parsed = _parseModeValue(part.substring(separator + 1));
      if (mode.isNotEmpty && parsed != null) modeValues[mode] = parsed;
    }
    final current = ref.read(designTokenSetProvider);
    final resolvedUnit = _type == DesignTokenType.size
        ? (_sizeUnits.contains(_unit) ? _unit : 'px')
        : (_type == DesignTokenType.percentage ? '%' : null);
    final resolvedCollectionId = _selectedCollectionId != _allCollectionsKey
        ? _selectedCollectionId
        : _formCollectionId;
    final token = DesignToken(
      id: id,
      name: name,
      type: _type,
      value: value,
      modeValues: modeValues,
      description: _descriptionController.text.trim().isEmpty
          ? null
          : _descriptionController.text.trim(),
      unit: resolvedUnit,
      collectionId: resolvedCollectionId,
      updatedAt: DateTime.now().toUtc(),
    );
    ref
        .read(designTokenSetProvider.notifier)
        .setSet(
          current.copyWith(
            version: current.version + 1,
            modes: modes,
            entries: {...current.entries, token.id: token},
          ),
        );
    _previewMode = modes.contains(_previewMode) ? _previewMode : modes.first;
    _resetForm();
  }

  void _delete(DesignToken token) {
    if (widget.readOnly) return;
    final current = ref.read(designTokenSetProvider);
    ref
        .read(designTokenSetProvider.notifier)
        .setSet(
          current.copyWith(
            version: current.version + 1,
            entries: {...current.entries}..remove(token.id),
          ),
        );
    if (_editingId == token.id) _resetForm();
  }

  @override
  Widget build(BuildContext context) {
    final tokenSet = ref.watch(designTokenSetProvider);
    final teamSystems = _subscriptions.isEmpty
        ? const <WorkspaceDesignSystem>[]
        : (ref.watch(workspaceDesignSystemsProvider).valueOrNull ??
              const <WorkspaceDesignSystem>[]);
    final teamUpdates = _resolveTeamUpdates(teamSystems);
    final allModes = <String>{
      ...tokenSet.modes,
      for (final collection in tokenSet.collections) ...collection.modes,
    }.toList(growable: false);
    if (_selectedCollectionId != _allCollectionsKey &&
        _selectedCollectionId != 'default' &&
        !tokenSet.collections.any((c) => c.id == _selectedCollectionId)) {
      _selectedCollectionId = _allCollectionsKey;
    }
    final normalizedQuery = _query.trim().toLowerCase();
    final tokens = tokenSet.entries.values.where((token) {
      if (_selectedCollectionId != _allCollectionsKey) {
        final col = token.collectionId.isEmpty ? 'default' : token.collectionId;
        if (col != _selectedCollectionId) return false;
      }
      if (normalizedQuery.isEmpty) return true;
      return '${token.id} ${token.name} ${token.description ?? ''}'
          .toLowerCase()
          .contains(normalizedQuery);
    }).toList()..sort((left, right) => left.id.compareTo(right.id));
    if (!allModes.contains(_previewMode) && allModes.isNotEmpty) {
      _previewMode = allModes.first;
    }

    final compact = AppResponsive.isNarrow(context);
    final maxHeight = AppResponsive.dialogHeight(context, preferred: 640);
    final width = AppResponsive.dialogWidth(context, preferred: 860);
    return UiDialog(
      key: const ValueKey('design-token-manager-dialog'),
      semanticsLabel: 'Design tokens',
      constraints: AppResponsive.dialogConstraints(
        context,
        maxWidth: width,
        maxHeight: maxHeight,
      ),
      builder: (dialogContext, style) => ConstrainedBox(
        constraints: BoxConstraints(maxWidth: width, maxHeight: maxHeight),
        child: Padding(
          padding: AppResponsive.dialogPadding(context),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppDialogHeader(
                title: 'Design Tokens',
                icon: LucideIcons.paintbrush,
                closeTooltip: 'Close design tokens',
                onClose: () => Navigator.of(dialogContext).pop(),
              ),
              if (teamUpdates.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.sm),
                UiSurface(
                  key: const ValueKey('token-manager-team-updates-banner'),
                  color: context.appTokens.accentSoft,
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: AppSpacing.sm,
                  ),
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.xs,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            LucideIcons.library,
                            size: AppIconSize.regular,
                            color: context.appTokens.accent,
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Text(
                            'Team Libraries: ${teamUpdates.map((u) => '${u.name} (v${u.syncedVersion} -> v${u.latestVersion})').join(', ')}',
                            style: Theme.of(context).textTheme.labelMedium!
                                .copyWith(fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                      UiButton(
                        key: const ValueKey(
                          'token-manager-pull-updates-button',
                        ),
                        size: UiButtonSize.sm,
                        prefix: const Icon(LucideIcons.download, size: 14),
                        onPressed: widget.readOnly || _pullingTeamUpdates
                            ? null
                            : () => unawaited(
                                _pullTeamTokenUpdates(teamSystems, teamUpdates),
                              ),
                        child: Text(
                          _pullingTeamUpdates
                              ? 'Pulling...'
                              : 'Pull Token Updates',
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.md),
              Flexible(
                child: compact
                    ? SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SizedBox(
                              height: 220,
                              child: _buildTokenList(
                                tokens,
                                tokenSet,
                                allModes,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.md),
                            _buildTokenEditor(tokenSet),
                          ],
                        ),
                      )
                    : Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SizedBox(
                            width: 300,
                            child: _buildTokenList(tokens, tokenSet, allModes),
                          ),
                          const VerticalDivider(width: AppSpacing.xl),
                          Expanded(child: _buildTokenEditor(tokenSet)),
                        ],
                      ),
              ),
              const SizedBox(height: AppSpacing.md),
              Align(
                alignment: Alignment.centerRight,
                child: UiButton(
                  variant: UiButtonVariant.ghost,
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('Close'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTokenList(
    List<DesignToken> tokens,
    DesignTokenSet tokenSet,
    List<String> allModes,
  ) {
    final appTokens = context.appTokens;
    final previewMode = allModes.contains(_previewMode)
        ? _previewMode
        : allModes.firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        UiTextField(
          key: const ValueKey('token-search'),
          label: 'Search tokens',
          hint: 'ID, name, or description',
          prefix: const Icon(LucideIcons.search),
          clearable: true,
          onChanged: (value) => setState(() => _query = value),
        ),
        const SizedBox(height: AppSpacing.md - AppSpacing.xxs),
        UiSelect<String>(
          label: 'Preview mode',
          items: {for (final mode in allModes) mode: mode},
          value: previewMode,
          enabled: allModes.isNotEmpty,
          onChanged: (value) {
            if (value != null) setState(() => _previewMode = value);
          },
        ),
        const SizedBox(height: AppSpacing.md - AppSpacing.xxs),
        Expanded(
          child: tokens.isEmpty
              ? Center(
                  child: Text(
                    'No tokens yet',
                    style: TextStyle(color: appTokens.textMuted),
                  ),
                )
              : ListView.separated(
                  itemCount: tokens.length,
                  separatorBuilder: (_, _) =>
                      const SizedBox(height: AppSpacing.sm),
                  itemBuilder: (context, index) {
                    final token = tokens[index];
                    final selected = token.id == _editingId;
                    return Semantics(
                      button: true,
                      selected: selected,
                      label: 'Edit token ${token.name}',
                      child: UiSurface(
                        key: ValueKey('token-row-${token.id}'),
                        color: selected ? appTokens.accentSoft : null,
                        padding: const EdgeInsets.all(
                          AppSpacing.md - AppSpacing.xxs,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () => _edit(token),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Tooltip(
                                      message: token.name,
                                      child: Text(
                                        token.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: AppSpacing.xxs + 1),
                                    Tooltip(
                                      message:
                                          '${token.id} / ${token.cssValue(previewMode ?? 'base')}',
                                      child: Text(
                                        '${token.id} / ${token.cssValue(previewMode ?? 'base')}',
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelSmall!
                                            .copyWith(
                                              color: appTokens.textMuted,
                                            ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            if (!widget.readOnly)
                              UiIconButton(
                                icon: LucideIcons.trash2,
                                tooltip: 'Delete token ${token.name}',
                                onPressed: () => _delete(token),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Map<String, String> _collectionItems(DesignTokenSet tokenSet) {
    final items = <String, String>{
      'All collections': _allCollectionsKey,
      'Default': 'default',
    };
    final sorted = [...tokenSet.collections]
      ..sort((a, b) => a.order.compareTo(b.order));
    for (final c in sorted) {
      if (c.id == 'default' || c.id == _allCollectionsKey) continue;
      final label = items.containsKey(c.name) ? '${c.name} (${c.id})' : c.name;
      items[label] = c.id;
    }
    return items;
  }

  Widget _buildTokenEditor(DesignTokenSet tokenSet) {
    final sortedCollections = [...tokenSet.collections]
      ..sort((a, b) => a.order.compareTo(b.order));
    final selectedCollection = sortedCollections
        .where((c) => c.id == _selectedCollectionId)
        .firstOrNull;
    final collectionItems = _collectionItems(tokenSet);
    final selectedCollectionValue =
        collectionItems.containsValue(_selectedCollectionId)
        ? _selectedCollectionId
        : _allCollectionsKey;
    final valueHint = switch (_type) {
      DesignTokenType.size => '16',
      DesignTokenType.percentage => '50',
      DesignTokenType.fontFamily => 'Inter, system-ui, sans-serif',
      DesignTokenType.color => '#3366ff',
      DesignTokenType.number => '1.5',
      DesignTokenType.boolean => 'true',
      DesignTokenType.string => 'value',
    };

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            _editingId == null ? 'Create token' : 'Edit token',
            style: Theme.of(
              context,
            ).textTheme.bodyLarge!.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: AppSpacing.md - AppSpacing.xxs),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: UiSelect<String>(
                  key: const ValueKey('token-collection-select'),
                  label: 'Collection',
                  items: collectionItems,
                  value: selectedCollectionValue,
                  onChanged: (value) {
                    if (value == null) return;
                    setState(() {
                      _selectedCollectionId = value;
                      if (value != _allCollectionsKey) {
                        _formCollectionId = value;
                      }
                    });
                  },
                ),
              ),
              if (!widget.readOnly) ...[
                const SizedBox(width: AppSpacing.sm),
                UiButton(
                  key: const ValueKey('token-collection-add'),
                  variant: UiButtonVariant.secondary,
                  size: UiButtonSize.sm,
                  prefix: const Icon(LucideIcons.plus, size: 14),
                  onPressed: () => setState(
                    () => _creatingCollection = !_creatingCollection,
                  ),
                  child: const Text('Collection'),
                ),
              ],
            ],
          ),
          if (_creatingCollection && !widget.readOnly) ...[
            const SizedBox(height: AppSpacing.sm),
            UiSurface(
              padding: const EdgeInsets.all(AppSpacing.sm),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  UiTextField(
                    key: const ValueKey('token-collection-name-input'),
                    controller: _collectionNameController,
                    label: 'Collection name',
                    hint: 'Theme',
                  ),
                  UiTextField(
                    key: const ValueKey('token-collection-modes-input'),
                    controller: _collectionModesController,
                    label: 'Collection modes',
                    hint: 'base, dark, compact',
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      UiButton(
                        variant: UiButtonVariant.ghost,
                        size: UiButtonSize.xs,
                        onPressed: () =>
                            setState(() => _creatingCollection = false),
                        child: const Text('Cancel'),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      UiButton(
                        key: const ValueKey('token-collection-create-confirm'),
                        size: UiButtonSize.xs,
                        onPressed: _createCollection,
                        child: const Text('Add collection'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
          if (selectedCollection != null && !widget.readOnly) ...[
            const SizedBox(height: AppSpacing.sm),
            UiSurface(
              padding: const EdgeInsets.all(AppSpacing.sm),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Breakpoint mode binding (${selectedCollection.name})',
                          style: Theme.of(context).textTheme.labelMedium!
                              .copyWith(fontWeight: FontWeight.w600),
                        ),
                      ),
                      UiIconButton(
                        key: const ValueKey('token-collection-delete'),
                        icon: LucideIcons.trash2,
                        tooltip: 'Delete collection ${selectedCollection.name}',
                        onPressed: () {
                          ref
                              .read(designTokenSetProvider.notifier)
                              .removeCollection(selectedCollection.id);
                          setState(() {
                            _selectedCollectionId = _allCollectionsKey;
                            _formCollectionId = 'default';
                          });
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Row(
                    children: [
                      Expanded(
                        child: UiSelect<String>(
                          key: const ValueKey('token-collection-bp-select'),
                          label: 'Breakpoint',
                          items: _breakpointItems,
                          value: _bpBindingKey,
                          onChanged: (value) {
                            if (value != null) {
                              setState(() => _bpBindingKey = value);
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: UiSelect<String>(
                          key: const ValueKey(
                            'token-collection-bp-mode-select',
                          ),
                          label: 'Mode',
                          items: {
                            'None': '',
                            for (final mode in selectedCollection.modes)
                              mode: mode,
                          },
                          value:
                              selectedCollection.modes.contains(
                                selectedCollection
                                    .breakpointModes[_bpBindingKey],
                              )
                              ? selectedCollection
                                    .breakpointModes[_bpBindingKey]
                              : '',
                          onChanged: (mode) => _setCollectionBreakpointMode(
                            selectedCollection,
                            _bpBindingKey,
                            mode ?? '',
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (selectedCollection.breakpointModes.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.xs),
                    Wrap(
                      spacing: AppSpacing.xs,
                      runSpacing: AppSpacing.xs,
                      children: [
                        for (final entry
                            in selectedCollection.breakpointModes.entries)
                          UiBadge(
                            '${entry.key} → ${entry.value}',
                            variant: UiBadgeVariant.outline,
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
          UiTextField(
            key: const ValueKey('token-id'),
            controller: _idController,
            enabled: !widget.readOnly,
            label: 'ID',
            hint: 'color.brand.primary',
          ),
          UiTextField(
            key: const ValueKey('token-name'),
            controller: _nameController,
            enabled: !widget.readOnly,
            label: 'Name',
          ),
          UiSelect<DesignTokenType>(
            key: const ValueKey('token-type-select'),
            label: 'Type',
            items: {for (final type in DesignTokenType.values) type.name: type},
            value: _type,
            enabled: !widget.readOnly,
            onChanged: (value) {
              if (value == null) return;
              setState(() {
                _type = value;
                if (value == DesignTokenType.size) {
                  _unit = _sizeUnits.contains(_unit) ? _unit : 'px';
                } else if (value == DesignTokenType.percentage) {
                  _unit = '%';
                } else {
                  _unit = null;
                }
              });
            },
          ),
          if (_type == DesignTokenType.size)
            UiSelect<String>(
              key: const ValueKey('token-unit-select'),
              label: 'Unit',
              items: {for (final u in _sizeUnits) u: u},
              value: _sizeUnits.contains(_unit) ? _unit : 'px',
              enabled: !widget.readOnly,
              onChanged: (value) {
                if (value != null) setState(() => _unit = value);
              },
            ),
          UiTextField(
            key: const ValueKey('token-value'),
            controller: _valueController,
            enabled: !widget.readOnly,
            label: 'Base value',
            hint: valueHint,
          ),
          UiTextField(
            key: const ValueKey('token-modes'),
            controller: _modesController,
            enabled: !widget.readOnly,
            label: 'Modes',
            hint: 'base, dark, compact',
          ),
          UiTextField(
            key: const ValueKey('token-mode-values'),
            controller: _modeValuesController,
            enabled: !widget.readOnly,
            label: 'Mode values',
            hint: 'dark=#ffffff, compact=#ff0000',
          ),
          UiTextField(
            key: const ValueKey('token-description'),
            controller: _descriptionController,
            enabled: !widget.readOnly,
            label: 'Description',
            minLines: 2,
            maxLines: 3,
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(
            'Stylesheet variables (Atelier project)',
            style: Theme.of(
              context,
            ).textTheme.bodyLarge!.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: AppSpacing.md - AppSpacing.xxs),
          UiTextField(
            key: const ValueKey('stylesheet-css-import'),
            controller: _stylesheetController,
            enabled: !widget.readOnly,
            label: 'CSS text',
            hint: ':root { --brand: #3366FF; --space-md: 16px; }',
            minLines: 3,
            maxLines: 5,
          ),
          if (!widget.readOnly) ...[
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                UiButton(
                  key: const ValueKey('stylesheet-import'),
                  onPressed: () {
                    ref
                        .read(designTokenSetProvider.notifier)
                        .importStylesheetVariables(_stylesheetController.text);
                    _stylesheetController.clear();
                  },
                  child: const Text('Import variables'),
                ),
              ],
            ),
          ],
          if (!widget.readOnly) ...[
            const SizedBox(height: AppSpacing.md + AppSpacing.xxs),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                UiButton(
                  variant: UiButtonVariant.ghost,
                  onPressed: _resetForm,
                  child: const Text('Clear'),
                ),
                UiButton(
                  key: const ValueKey('save-token'),
                  onPressed: _save,
                  prefix: const Icon(LucideIcons.save, size: 16),
                  child: Text(_editingId == null ? 'Create' : 'Save'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
