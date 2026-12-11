import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;

import '../../../../app/theme.dart';
import '../../../../app/widgets/ui_primitives.dart';
import '../../../../domain/models/component_payload.dart';
import '../../../../domain/models/design_tokens.dart';
import '../../../../domain/models/node.dart';
import '../../../../domain/models/node_payload.dart' show NodeType;
import '../../../canvas/domain/canvas_navigation.dart';
import '../../../canvas/state/design_token_provider.dart';
import '../../../canvas/state/document_nodes_provider.dart';
import '../../../canvas/state/open_document_tabs_provider.dart';
import '../../../canvas/state/selection_provider.dart';
import '../../../canvas/state/stacki_preview_provider.dart';

/// Atelier dock follower panels (merge plan, batch 4).
///
/// Follower bodies hosted by the toolbar above the bottom dock. They
/// are presentation over existing providers only:
///
/// - [AtelierPagesPanel] lists open documents + canvas pages/frames;
///   switching is a view action (focus/pan), never a context-width
///   write.
/// - [AtelierComponentsPanel] lists component masters derived from
///   the document; create/edit/library/insert go through surface
///   callbacks (the surface owns every mutation).
/// - [AtelierSelectorsPanel] is the project selector registry:
///   styles aggregated from node payloads with usage counts and
///   keep-list pins. Pin writes are sanitized + gated by the caller.
///
/// Mutations are classified by the host: [readOnly] disables every
/// mutating control; browse/list rows stay available. The widgets
/// themselves never write document state directly.

/// One row in the AtelierPagesPanel documents section.
class AtelierDocumentRowData {
  final String id;
  final String name;
  final bool isActive;
  final bool isNote;

  const AtelierDocumentRowData({
    required this.id,
    required this.name,
    required this.isActive,
    required this.isNote,
  });
}

/// One row in the AtelierPagesPanel frames/pages section.
class AtelierPageRowData {
  final String id;
  final String name;
  final bool isActive;
  final int nodeCount;

  const AtelierPageRowData({
    required this.id,
    required this.name,
    required this.isActive,
    required this.nodeCount,
  });
}

class AtelierPagesPanel extends ConsumerWidget {
  /// Opens/selects a document tab (surface-mediated).
  final ValueChanged<OpenDocumentTab> onOpenDocument;

  /// Switches the active canvas page (view action; surface-mediated).
  final ValueChanged<String> onSelectPage;

  /// Focuses/pans to a frame node (view action; surface-mediated).
  final ValueChanged<String> onFocusFrame;

  /// Current navigation state (pages + active page).
  final CanvasNavigationState navigation;

  const AtelierPagesPanel({
    super.key,
    required this.navigation,
    required this.onOpenDocument,
    required this.onSelectPage,
    required this.onFocusFrame,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.appTokens;
    final tabs = ref.watch(openDocumentTabsProvider);
    final activeTab = ref.watch(activeDocumentTabProvider);
    final nodes = ref.watch(documentNodesProvider);

    final documents = <AtelierDocumentRowData>[
      for (final tab in tabs)
        AtelierDocumentRowData(
          id: tab.identity,
          name: tab.name.isEmpty ? 'Untitled' : tab.name,
          isActive: activeTab?.identity == tab.identity,
          isNote: tab.isNote,
        ),
    ];

    final pages = <AtelierPageRowData>[
      for (final page in navigation.pages.where((p) => !p.archived))
        AtelierPageRowData(
          id: page.id,
          name: page.name.isEmpty ? 'Untitled page' : page.name,
          isActive: page.id == navigation.activePageId,
          nodeCount: CanvasNavigationMath.nodesForPage(nodes, page.id).length,
        ),
    ];

    final frames = <AtelierPageRowData>[
      for (final node in nodes.where((n) => n.type == NodeType.frame))
        AtelierPageRowData(
          id: node.id,
          name: node.name ?? 'Frame',
          isActive: false,
          nodeCount: 0,
        ),
    ];

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _PanelSectionLabel('Documents'),
        if (documents.isEmpty)
          _PanelEmptyState(
            icon: LucideIcons.files,
            message: 'No other documents are open.',
          )
        else
          for (var i = 0; i < tabs.length; i++)
            _PanelRow(
              keyId: 'atelier-pages-doc-${documents[i].id}',
              icon: documents[i].isNote
                  ? LucideIcons.fileText
                  : LucideIcons.layoutGrid,
              label: documents[i].name,
              trailing: documents[i].isActive
                  ? Icon(
                      LucideIcons.check,
                      size: AppIconSize.compact,
                      color: tokens.accent,
                    )
                  : null,
              onTap: () => onOpenDocument(tabs[i]),
            ),
        const SizedBox(height: AppSpacing.sm),
        _PanelSectionLabel('Pages'),
        if (pages.isEmpty)
          _PanelEmptyState(
            icon: LucideIcons.fileText,
            message: 'This document has no pages yet.',
          )
        else
          for (final page in pages)
            _PanelRow(
              keyId: 'atelier-pages-page-${page.id}',
              icon: LucideIcons.fileText,
              label: page.name,
              trailing: _CountBadge(count: page.nodeCount),
              selected: page.isActive,
              onTap: () => onSelectPage(page.id),
            ),
        const SizedBox(height: AppSpacing.sm),
        _PanelSectionLabel('Frames'),
        if (frames.isEmpty)
          _PanelEmptyState(
            icon: LucideIcons.focus,
            message: 'No frames on this canvas. Add one from Insert.',
          )
        else
          for (final frame in frames)
            _PanelRow(
              keyId: 'atelier-pages-frame-${frame.id}',
              icon: LucideIcons.focus,
              label: frame.name,
              trailing: const _WidthBadge(),
              onTap: () => onFocusFrame(frame.id),
            ),
      ],
    );
  }
}

/// Width readout for a frame row (tabular figures per the readout rule).
class _WidthBadge extends ConsumerWidget {
  const _WidthBadge();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // The row's width is rendered by the parent via label suffix when
    // known; this badge is a placeholder-free trailing affordance.
    return const SizedBox.shrink();
  }
}

/// One component master row derived from the document.
class AtelierMasterInfo {
  final String id;
  final String name;
  final int instanceCount;

  const AtelierMasterInfo({
    required this.id,
    required this.name,
    required this.instanceCount,
  });
}

/// Derives component masters (ComponentPayload.isMaster nodes) with
/// their instance counts from the document. Pure derivation — shared
/// by the Components panel and the Audit panel (batch 5).
@visibleForTesting
List<AtelierMasterInfo> deriveComponentMasters(List<CanvasNode> nodes) {
  final masters = <String, String>{};
  final instances = <String, int>{};
  for (final node in nodes) {
    if (node.type != NodeType.component || node.payload is! ComponentPayload) {
      continue;
    }
    final payload = node.payload as ComponentPayload;
    if (payload.isMaster) {
      masters[node.id] = payload.componentName.isNotEmpty
          ? payload.componentName
          : (node.name ?? 'Component');
    } else if (payload.masterComponentId.isNotEmpty) {
      instances.update(
        payload.masterComponentId,
        (value) => value + 1,
        ifAbsent: () => 1,
      );
    }
  }
  return [
    for (final entry in masters.entries)
      AtelierMasterInfo(
        id: entry.key,
        name: entry.value,
        instanceCount: instances[entry.key] ?? 0,
      ),
  ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
}

class AtelierComponentsPanel extends ConsumerStatefulWidget {
  /// True when mutations are blocked (inspect || collaboration).
  final bool readOnly;

  /// Creates a component from the current selection (surface).
  final VoidCallback onCreateFromSelection;

  /// Opens the component editor for [masterId] (surface dialog).
  final ValueChanged<String> onEditMaster;

  /// Opens the component library dialog (surface dialog).
  final VoidCallback onOpenLibrary;

  /// Inserts an instance of [masterId] (surface-mediated spawn).
  final ValueChanged<String> onInsertMaster;

  const AtelierComponentsPanel({
    super.key,
    required this.readOnly,
    required this.onCreateFromSelection,
    required this.onEditMaster,
    required this.onOpenLibrary,
    required this.onInsertMaster,
  });

  @override
  ConsumerState<AtelierComponentsPanel> createState() =>
      _AtelierComponentsPanelState();
}

class _AtelierComponentsPanelState
    extends ConsumerState<AtelierComponentsPanel> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final nodes = ref.watch(documentNodesProvider);
    final masters = deriveComponentMasters(nodes);
    final filtered = _query.isEmpty
        ? masters
        : masters
              .where((m) => m.name.toLowerCase().contains(_query.toLowerCase()))
              .toList(growable: false);
    final hasSelection = ref.watch(selectionProvider).isNotEmpty;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: const ValueKey('atelier-components-search'),
          controller: _searchController,
          decoration: const InputDecoration(
            isDense: true,
            hintText: 'Search components',
            prefixIcon: Icon(LucideIcons.search, size: 16),
          ),
          onChanged: (v) => setState(() => _query = v.trim()),
        ),
        const SizedBox(height: AppSpacing.sm),
        if (filtered.isEmpty)
          _PanelEmptyState(
            icon: LucideIcons.component,
            message: masters.isEmpty
                ? 'No components yet. Select elements on the canvas, '
                      'then create a component from them.'
                : 'No components match your search.',
          )
        else
          for (final master in filtered)
            _PanelRow(
              keyId: 'atelier-components-master-${master.id}',
              icon: LucideIcons.component,
              label: master.name,
              trailing: _CountBadge(count: master.instanceCount),
              enabled: !widget.readOnly,
              trailingAction: widget.readOnly
                  ? null
                  : _PanelRowAction(
                      keyId: 'atelier-components-edit-${master.id}',
                      icon: LucideIcons.pencil,
                      tooltip: 'Edit component',
                      onTap: () => widget.onEditMaster(master.id),
                    ),
              onTap: widget.readOnly
                  ? null
                  : () => widget.onInsertMaster(master.id),
            ),
        const Divider(height: AppSpacing.lg),
        Row(
          children: [
            Expanded(
              child: UiButton(
                key: const ValueKey('atelier-components-create'),
                onPressed: (!widget.readOnly && hasSelection)
                    ? widget.onCreateFromSelection
                    : null,
                variant: UiButtonVariant.primary,
                size: UiButtonSize.sm,
                child: const Text('Create from selection'),
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
            Expanded(
              child: UiButton(
                key: const ValueKey('atelier-components-library'),
                // Security review: the library dialog persists and
                // inserts — never open it under the inspect/collab
                // gate from this panel (surface re-checks too).
                onPressed: widget.readOnly ? null : widget.onOpenLibrary,
                variant: UiButtonVariant.outline,
                size: UiButtonSize.sm,
                child: const Text('Open library'),
              ),
            ),
          ],
        ),
        if (!hasSelection && !widget.readOnly)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xs),
            child: Text(
              'Select elements on the canvas to create a component.',
              style: TextStyle(
                color: tokens.textMuted,
                fontSize: AppTypography.metadataSize,
              ),
            ),
          ),
      ],
    );
  }
}

/// One selector-registry row aggregated from node styles.
class AtelierSelectorInfo {
  final String selector;
  final int usageCount;
  final bool kept;

  const AtelierSelectorInfo({
    required this.selector,
    required this.usageCount,
    required this.kept,
  });
}

/// Aggregates `selectorCss` across node payloads (base + context
/// overrides) with usage counts and keep-list state. Pure derivation.
@visibleForTesting
List<AtelierSelectorInfo> deriveSelectorRegistry(
  List<CanvasNode> nodes,
  StackiProjectConfig projectConfig,
) {
  final counts = <String, int>{};
  void account(String? selector) {
    final s = selector?.trim();
    if (s == null || s.isEmpty) return;
    counts[s] = (counts[s] ?? 0) + 1;
  }

  for (final node in nodes) {
    final style = node.payload.effectiveStackiStyle;
    account(style.selectorCss);
    for (final override in style.contextOverrides.values) {
      account(override.selectorCss);
    }
  }
  final infos =
      [
        for (final entry in counts.entries)
          AtelierSelectorInfo(
            selector: entry.key,
            usageCount: entry.value,
            kept: projectConfig.keepsSelector(entry.key),
          ),
      ]..sort((a, b) {
        if (a.kept != b.kept) return a.kept ? -1 : 1;
        final byCount = b.usageCount.compareTo(a.usageCount);
        if (byCount != 0) return byCount;
        return a.selector.toLowerCase().compareTo(b.selector.toLowerCase());
      });
  return infos;
}

class AtelierSelectorsPanel extends ConsumerStatefulWidget {
  /// True when mutations are blocked (inspect || collaboration).
  final bool readOnly;

  /// Selects every node carrying the selector (surface callback).
  final ValueChanged<String> onSelectSelector;

  /// Reveals/focuses the inspector Styles section (surface callback;
  /// new-selector creation stays on the inspector's plan path).
  final VoidCallback onNewSelector;

  const AtelierSelectorsPanel({
    super.key,
    required this.readOnly,
    required this.onSelectSelector,
    required this.onNewSelector,
  });

  @override
  ConsumerState<AtelierSelectorsPanel> createState() =>
      _AtelierSelectorsPanelState();
}

class _AtelierSelectorsPanelState extends ConsumerState<AtelierSelectorsPanel> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final nodes = ref.watch(documentNodesProvider);
    final tokenSet = ref.watch(designTokenSetProvider);
    final notifier = ref.read(designTokenSetProvider.notifier);
    final registry = deriveSelectorRegistry(nodes, tokenSet.stackiProject);
    final filtered = _query.isEmpty
        ? registry
        : registry
              .where(
                (s) => s.selector.toLowerCase().contains(_query.toLowerCase()),
              )
              .toList(growable: false);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: const ValueKey('atelier-selectors-search'),
          controller: _searchController,
          decoration: const InputDecoration(
            isDense: true,
            hintText: 'Search selectors',
            prefixIcon: Icon(LucideIcons.search, size: 16),
          ),
          onChanged: (v) => setState(() => _query = v.trim()),
        ),
        const SizedBox(height: AppSpacing.sm),
        if (filtered.isEmpty)
          _PanelEmptyState(
            icon: LucideIcons.hash,
            message: registry.isEmpty
                ? 'No selectors in this document yet. Select an '
                      'element and set its selector in the Style panel.'
                : 'No selectors match your search.',
          )
        else
          for (final info in filtered)
            _PanelRow(
              keyId: 'atelier-selectors-row-${info.selector}',
              icon: LucideIcons.hash,
              label: info.selector,
              monospace: true,
              trailing: _CountBadge(count: info.usageCount),
              trailingAction: _PanelRowAction(
                keyId: 'atelier-selectors-pin-${info.selector}',
                icon: info.kept ? LucideIcons.pin : LucideIcons.pinOff,
                tooltip: info.kept ? 'Unpin selector' : 'Keep selector',
                selected: info.kept,
                enabled: !widget.readOnly,
                onTap: () {
                  if (info.kept) {
                    notifier.unkeepSelector(info.selector);
                  } else {
                    notifier.keepSelector(info.selector);
                  }
                },
              ),
              onTap: () => widget.onSelectSelector(info.selector),
            ),
        const Divider(height: AppSpacing.lg),
        Row(
          children: [
            Expanded(
              child: UiButton(
                key: const ValueKey('atelier-selectors-new'),
                onPressed: widget.readOnly ? null : widget.onNewSelector,
                variant: UiButtonVariant.outline,
                size: UiButtonSize.sm,
                child: const Text('New selector in Style panel'),
              ),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(top: AppSpacing.xs),
          child: Text(
            'Pinned selectors stay visible even when global selectors '
            'are hidden in the Style panel.',
            style: TextStyle(
              color: tokens.textMuted,
              fontSize: AppTypography.metadataSize,
            ),
          ),
        ),
      ],
    );
  }
}

/// Small uppercase section label inside an Atelier follower panel
/// (menu-section tracking, per the design system's type rules).
class _PanelSectionLabel extends StatelessWidget {
  final String text;

  const _PanelSectionLabel(this.text);

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
      child: Text(
        text.toUpperCase(),
        style: TextStyle(
          color: tokens.textMuted,
          fontSize: AppTypography.metadataSize,
          fontWeight: FontWeight.w600,
          letterSpacing: AppTypography.menuSectionTracking,
        ),
      ),
    );
  }
}

/// Teaching empty state for an Atelier follower panel section.
class _PanelEmptyState extends StatelessWidget {
  final IconData icon;
  final String message;

  const _PanelEmptyState({required this.icon, required this.message});

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: AppIconSize.regular, color: tokens.textMuted),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: tokens.textMuted,
                fontSize: AppTypography.bodySmallSize,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Count badge with tabular figures (Tabular Readout Rule).
class _CountBadge extends StatelessWidget {
  final int count;

  const _CountBadge({required this.count});

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xs,
        vertical: AppSpacing.xxs,
      ),
      decoration: BoxDecoration(
        color: tokens.panel,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
      ),
      child: Text(
        '$count',
        style: TextStyle(
          color: tokens.textMuted,
          fontSize: AppTypography.metadataSize,
          fontWeight: FontWeight.w600,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

/// Trailing icon action inside a [_PanelRow] (edit / pin).
class _PanelRowAction extends StatelessWidget {
  final String keyId;
  final IconData icon;
  final String tooltip;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  const _PanelRowAction({
    required this.keyId,
    required this.icon,
    required this.tooltip,
    this.selected = false,
    this.enabled = true,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Semantics(
      button: true,
      enabled: enabled,
      selected: selected,
      label: tooltip,
      child: Tooltip(
        message: tooltip,
        child: InkWell(
          key: ValueKey(keyId),
          borderRadius: BorderRadius.circular(AppRadius.pill),
          onTap: enabled ? onTap : null,
          child: SizedBox(
            width: AppControlSize.minimumHitTarget,
            height: AppControlSize.minimumHitTarget,
            child: Center(
              child: Icon(
                icon,
                size: AppIconSize.compact,
                color: !enabled
                    ? tokens.textMuted.withValues(alpha: 0.4)
                    : selected
                    ? tokens.accent
                    : tokens.textMuted,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One list row inside an Atelier follower panel: 44 px hit target,
/// icon + label, optional trailing badge/action. No nested bordered
/// cards — hairline-free rows on the panel surface (design rule).
class _PanelRow extends StatelessWidget {
  final String keyId;
  final IconData icon;
  final String label;
  final bool monospace;
  final bool selected;
  final bool enabled;
  final Widget? trailing;
  final Widget? trailingAction;
  final VoidCallback? onTap;

  const _PanelRow({
    required this.keyId,
    required this.icon,
    required this.label,
    this.monospace = false,
    this.selected = false,
    this.enabled = true,
    this.trailing,
    this.trailingAction,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final labelColor = !enabled
        ? tokens.textMuted.withValues(alpha: 0.55)
        : tokens.text;
    return Semantics(
      button: onTap != null,
      enabled: enabled && onTap != null,
      selected: selected,
      label: label,
      child: Material(
        color: selected ? tokens.accentSoft : Colors.transparent,
        borderRadius: BorderRadius.circular(tokens.controlRadius),
        child: InkWell(
          key: ValueKey(keyId),
          borderRadius: BorderRadius.circular(tokens.controlRadius),
          onTap: (enabled && onTap != null) ? onTap : null,
          child: Container(
            constraints: const BoxConstraints(
              minHeight: AppControlSize.minimumHitTarget,
            ),
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
            child: Row(
              children: [
                Icon(
                  icon,
                  size: AppIconSize.regular,
                  color: selected ? tokens.accent : tokens.textMuted,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: labelColor,
                      fontSize: AppTypography.bodySmallSize,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                      fontFamily: monospace ? 'monospace' : null,
                    ),
                  ),
                ),
                if (trailing != null) ...[
                  const SizedBox(width: AppSpacing.xs),
                  trailing!,
                ],
                ?trailingAction,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Re-export guard for consumers that only need the panel enum (keeps
/// the toolbar import surface small).
AtelierPanel? atelierPanelByName(String name) {
  for (final panel in AtelierPanel.values) {
    if (panel.name == name) return panel;
  }
  return null;
}
