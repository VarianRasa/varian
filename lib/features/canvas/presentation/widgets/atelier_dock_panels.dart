import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;

import '../../../../app/theme.dart';
import '../../../../app/widgets/ui_primitives.dart';
import '../../../../data/remote/supabase_app_config.dart';
import '../../../../data/remote/supabase_service.dart';
import 'canvas_wind_drag_preview.dart';
import '../../../../domain/models/component_payload.dart';
import '../../../../domain/models/design_tokens.dart';
import '../../../../domain/models/document_asset.dart';
import '../../../../domain/models/node.dart';
import '../../../../domain/models/node_payload.dart' show NodeType;
import '../../../../domain/models/prototype_interaction.dart';
import '../../../../domain/models/stacki_style.dart'
    show StackiBreakpointContext;
import '../../../assets/domain/asset_library.dart';
import '../../../assets/presentation/asset_library_catalog_panel.dart';
import '../../../assets/state/asset_library_provider.dart';
import '../../../atelier/data/atelier_cms_repository.dart';
import '../../../atelier/data/atelier_forms_repository.dart';
import '../../../atelier/data/atelier_hosting_deploy_service.dart';
import '../../../browser/data/atelier_live_preview_server.dart';
import '../../../browser/presentation/widgets/browser_live_view.dart';
import '../../../canvas/domain/atelier_site_compiler.dart';
import '../../../canvas/domain/canvas_navigation.dart';
import '../../../canvas/domain/dev_framework_codegen.dart';
import '../../../canvas/domain/motion_timeline_engine.dart';
import '../../../canvas/domain/page_audit.dart';
import '../../../canvas/state/design_token_provider.dart';
import '../../../canvas/state/document_assets_provider.dart';
import '../../../canvas/state/document_nodes_provider.dart';
import '../../../canvas/state/motion_timeline_provider.dart';
import '../../../canvas/state/open_document_tabs_provider.dart';
import '../../../canvas/state/selection_provider.dart';
import '../../../canvas/state/stacki_preview_provider.dart';
import '../../../export/data/export_file_saver.dart';
import '../../../media/domain/content_collections.dart';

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
/// Merge plan, batch 5 adds the secondary followers:
/// [AtelierAssetsPanel] (document manifest + reusable-library
/// catalog), [AtelierInteractionsPanel] (selection prototype
/// interactions, list-only), [AtelierCodeAttributesPanel] (AI /
/// code block / custom attributes), [AtelierProjectSettingsPanel]
/// (stylesheet variables, breakpoint display config, keep-list,
/// canvas chrome toggles), [AtelierAuditPanel] (read-only
/// [PageAudit]), and [AtelierHelpPanel] (shortcuts + onboarding).
///
/// Mutations are classified by the host: [readOnly] disables every
/// mutating control; browse/list rows stay available. The widgets
/// themselves never write document state directly — except the
/// Project-settings chrome toggles and keep-list/import writes,
/// which go through the existing `designTokenSetProvider`
/// notifier / chrome providers with the same host gate (the
/// Variables dialog remains the primary variables surface).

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
  final double width;
  final String? sectionId;
  final String slug;
  final String title;
  final bool isUtility;
  final bool excludeFromSearch;

  const AtelierPageRowData({
    required this.id,
    required this.name,
    required this.isActive,
    required this.nodeCount,
    this.width = 0,
    this.sectionId,
    this.slug = '',
    this.title = '',
    this.isUtility = false,
    this.excludeFromSearch = false,
  });
}

class AtelierPagesPanel extends ConsumerStatefulWidget {
  /// True when mutations are blocked (inspect || collaboration):
  /// the New page and page management actions disable; switching/browse
  /// stays allowed.
  final bool readOnly;

  /// Creates a new canvas page (merge plan, batch 8): surface-owned
  /// name prompt + order allocation + veto. Null hides the action.
  final VoidCallback? onCreatePage;

  /// Opens/selects a document tab (surface-mediated).
  final ValueChanged<OpenDocumentTab> onOpenDocument;

  /// Switches the active canvas page (view action; surface-mediated).
  final ValueChanged<String> onSelectPage;

  /// Focuses/pans to a frame node (view action; surface-mediated).
  final ValueChanged<String> onFocusFrame;

  /// Renames a canvas page by ID (surface-mediated).
  final ValueChanged<String>? onRenamePage;

  /// Duplicates a canvas page and its scoped nodes (surface-mediated).
  final ValueChanged<String>? onDuplicatePage;

  /// Opens the Page Settings dialog for a page (surface-mediated).
  final ValueChanged<String>? onOpenPageSettings;

  /// Archives a canvas page by ID (surface-mediated).
  final ValueChanged<String>? onArchivePage;

  /// Current navigation state (pages + active page + sections).
  final CanvasNavigationState navigation;

  /// Optional project ID passed to CMS / Forms / Publish tools.
  final String? projectId;

  /// Optional 1-click callbacks for Atelier Pro site tools. When omitted,
  /// the panel opens the corresponding tool in a dialog directly.
  final VoidCallback? onOpenCms;
  final VoidCallback? onOpenFormsInbox;
  final VoidCallback? onOpenSitePublish;

  const AtelierPagesPanel({
    super.key,
    this.readOnly = false,
    this.onCreatePage,
    required this.navigation,
    required this.onOpenDocument,
    required this.onSelectPage,
    required this.onFocusFrame,
    this.onRenamePage,
    this.onDuplicatePage,
    this.onOpenPageSettings,
    this.onArchivePage,
    this.projectId,
    this.onOpenCms,
    this.onOpenFormsInbox,
    this.onOpenSitePublish,
  });

  @override
  ConsumerState<AtelierPagesPanel> createState() => _AtelierPagesPanelState();
}

class _AtelierPagesPanelState extends ConsumerState<AtelierPagesPanel> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  String? _expandedActionsPageId;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Widget _buildPageEntry(
    BuildContext context,
    AppTokens tokens,
    AtelierPageRowData page, {
    required int activePageCount,
  }) {
    final canArchive = widget.onArchivePage != null && activePageCount > 1;
    final hasActions =
        !widget.readOnly &&
        (widget.onOpenPageSettings != null ||
            widget.onRenamePage != null ||
            widget.onDuplicatePage != null ||
            canArchive);
    final actionsOpen = hasActions && _expandedActionsPageId == page.id;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _PanelRow(
          keyId: 'atelier-pages-page-${page.id}',
          icon: page.isUtility
              ? LucideIcons.slidersHorizontal
              : LucideIcons.fileText,
          label: page.name,
          trailing: _CountBadge(count: page.nodeCount),
          trailingAction: hasActions
              ? _PanelRowAction(
                  keyId: 'atelier-pages-actions-${page.id}',
                  icon: LucideIcons.ellipsis,
                  tooltip: 'Page actions',
                  selected: actionsOpen,
                  onTap: () => setState(() {
                    _expandedActionsPageId = actionsOpen ? null : page.id;
                  }),
                )
              : null,
          selected: page.isActive,
          onTap: () => widget.onSelectPage(page.id),
        ),
        if (actionsOpen)
          Padding(
            padding: const EdgeInsets.only(
              left: AppSpacing.lg,
              right: AppSpacing.xs,
              bottom: AppSpacing.xs,
            ),
            child: Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              children: [
                if (widget.onOpenPageSettings != null)
                  _PageInlineActionChip(
                    key: ValueKey('atelier-pages-settings-${page.id}'),
                    icon: LucideIcons.settings,
                    label: 'Page settings',
                    onTap: () => widget.onOpenPageSettings!(page.id),
                  ),
                if (widget.onRenamePage != null)
                  _PageInlineActionChip(
                    key: ValueKey('atelier-pages-rename-${page.id}'),
                    icon: LucideIcons.pencil,
                    label: 'Rename',
                    onTap: () => widget.onRenamePage!(page.id),
                  ),
                if (widget.onDuplicatePage != null)
                  _PageInlineActionChip(
                    key: ValueKey('atelier-pages-duplicate-${page.id}'),
                    icon: LucideIcons.copy,
                    label: 'Duplicate',
                    onTap: () => widget.onDuplicatePage!(page.id),
                  ),
                if (canArchive)
                  _PageInlineActionChip(
                    key: ValueKey('atelier-pages-archive-${page.id}'),
                    icon: LucideIcons.archive,
                    label: 'Archive',
                    onTap: () => widget.onArchivePage!(page.id),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final tabs = ref.watch(openDocumentTabsProvider);
    final activeTab = ref.watch(activeDocumentTabProvider);
    final nodes = ref.watch(documentNodesProvider);
    final q = _query.trim().toLowerCase();

    final documentEntries =
        <({AtelierDocumentRowData row, OpenDocumentTab tab})>[
          for (final tab in tabs)
            if (q.isEmpty ||
                (tab.name.isEmpty ? 'Untitled' : tab.name)
                    .toLowerCase()
                    .contains(q))
              (
                row: AtelierDocumentRowData(
                  id: tab.identity,
                  name: tab.name.isEmpty ? 'Untitled' : tab.name,
                  isActive: activeTab?.identity == tab.identity,
                  isNote: tab.isNote,
                ),
                tab: tab,
              ),
        ];

    final sections = [...widget.navigation.sections]
      ..sort((a, b) => a.order.compareTo(b.order));
    final sectionNameById = <String, String>{
      for (final section in sections) section.id: section.name,
    };

    final activePages = widget.navigation.pages
        .where((p) => !p.archived)
        .toList(growable: false);
    final activePageCount = activePages.length;

    final filteredPages = <AtelierPageRowData>[
      for (final page in activePages)
        if (q.isEmpty ||
            page.name.toLowerCase().contains(q) ||
            page.slug.toLowerCase().contains(q) ||
            page.title.toLowerCase().contains(q) ||
            (sectionNameById[page.sectionId]?.toLowerCase().contains(q) ??
                false))
          AtelierPageRowData(
            id: page.id,
            name: page.name.isEmpty ? 'Untitled page' : page.name,
            isActive: page.id == widget.navigation.activePageId,
            nodeCount: CanvasNavigationMath.nodesForPage(nodes, page.id).length,
            sectionId: page.sectionId,
            slug: page.slug,
            title: page.title,
            isUtility: page.isUtility,
            excludeFromSearch: page.excludeFromSearch,
          ),
    ];

    final utilityPages = filteredPages
        .where((p) => p.isUtility)
        .toList(growable: false);
    final regularPages = filteredPages
        .where((p) => !p.isUtility)
        .toList(growable: false);
    final ungroupedPages = regularPages
        .where(
          (p) =>
              p.sectionId == null || !sectionNameById.containsKey(p.sectionId),
        )
        .toList(growable: false);

    final frames = <AtelierPageRowData>[
      for (final node in nodes.where((n) => n.type == NodeType.frame))
        if (q.isEmpty || (node.name ?? 'Frame').toLowerCase().contains(q))
          AtelierPageRowData(
            id: node.id,
            name: node.name ?? 'Frame',
            isActive: false,
            nodeCount: 0,
            width: node.width,
          ),
    ];

    // Batch 12: the panel content is scrollable under the popover
    // max-height (360, design law). The Frames list grows with every
    // frame node on every page (each page now born with a 3-frame
    // skeleton), so an unbounded Column overflowed the follower.
    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 360),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const ValueKey('atelier-pages-search'),
            controller: _searchController,
            decoration: InputDecoration(
              isDense: true,
              hintText: 'Search pages and folders',
              prefixIcon: Icon(
                LucideIcons.search,
                size: 16,
                color: tokens.textMuted,
              ),
              suffixIcon: _query.isNotEmpty
                  ? InkWell(
                      onTap: () {
                        _searchController.clear();
                        setState(() => _query = '');
                      },
                      child: Icon(
                        LucideIcons.x,
                        size: AppIconSize.small,
                        color: tokens.textMuted,
                      ),
                    )
                  : null,
            ),
            onChanged: (v) => setState(() => _query = v.trim()),
          ),
          const SizedBox(height: AppSpacing.sm),
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xs,
                    children: [
                      _PageInlineActionChip(
                        key: const ValueKey('atelier-pages-open-cms'),
                        icon: LucideIcons.database,
                        label: 'CMS',
                        onTap: () {
                          if (widget.onOpenCms != null) {
                            widget.onOpenCms!();
                            return;
                          }
                          unawaited(
                            _showAtelierToolDialog(
                              context,
                              title: 'CMS Collections',
                              dialogKey: const ValueKey(
                                'atelier-cms-tool-dialog',
                              ),
                              child: AtelierCmsCollectionsPanel(
                                projectId: widget.projectId,
                                readOnly: widget.readOnly,
                              ),
                            ),
                          );
                        },
                      ),
                      _PageInlineActionChip(
                        key: const ValueKey('atelier-pages-open-forms'),
                        icon: LucideIcons.mail,
                        label: 'Forms',
                        onTap: () {
                          if (widget.onOpenFormsInbox != null) {
                            widget.onOpenFormsInbox!();
                            return;
                          }
                          unawaited(
                            _showAtelierToolDialog(
                              context,
                              title: 'Forms Inbox',
                              dialogKey: const ValueKey(
                                'atelier-forms-tool-dialog',
                              ),
                              child: AtelierFormsInboxPanel(
                                projectId: widget.projectId,
                                readOnly: widget.readOnly,
                              ),
                            ),
                          );
                        },
                      ),
                      _PageInlineActionChip(
                        key: const ValueKey('atelier-pages-open-publish'),
                        icon: LucideIcons.globe,
                        label: 'Publish',
                        onTap: () {
                          if (widget.onOpenSitePublish != null) {
                            widget.onOpenSitePublish!();
                            return;
                          }
                          unawaited(
                            _showAtelierToolDialog(
                              context,
                              title: 'Site Export & Deploy',
                              dialogKey: const ValueKey(
                                'atelier-publish-tool-dialog',
                              ),
                              child: AtelierSitePublishPanel(
                                projectId: widget.projectId,
                                readOnly: widget.readOnly,
                                pages: widget.navigation.pages,
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  const _PanelSectionLabel('Documents'),
                  if (documentEntries.isEmpty)
                    _PanelEmptyState(
                      icon: LucideIcons.files,
                      message: q.isNotEmpty
                          ? 'No documents match your search.'
                          : 'No other documents are open.',
                    )
                  else
                    for (final entry in documentEntries)
                      _PanelRow(
                        keyId: 'atelier-pages-doc-${entry.row.id}',
                        icon: entry.row.isNote
                            ? LucideIcons.fileText
                            : LucideIcons.layoutGrid,
                        label: entry.row.name,
                        trailing: entry.row.isActive
                            ? Icon(
                                LucideIcons.check,
                                size: AppIconSize.compact,
                                color: tokens.accent,
                              )
                            : null,
                        onTap: () => widget.onOpenDocument(entry.tab),
                      ),
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    children: [
                      const Expanded(child: _PanelSectionLabel('Pages')),
                      if (widget.onCreatePage != null)
                        _PanelRowAction(
                          keyId: 'atelier-pages-new',
                          icon: LucideIcons.plus,
                          tooltip: 'New page',
                          enabled: !widget.readOnly,
                          onTap: widget.onCreatePage!,
                        ),
                    ],
                  ),
                  if (filteredPages.isEmpty)
                    _PanelEmptyState(
                      icon: LucideIcons.fileText,
                      message: q.isNotEmpty
                          ? 'No pages match your search.'
                          : widget.readOnly
                          ? 'This document has no pages yet.'
                          : 'This document has no pages yet — add your first page with New page.',
                    )
                  else ...[
                    for (final page in ungroupedPages)
                      _buildPageEntry(
                        context,
                        tokens,
                        page,
                        activePageCount: activePageCount,
                      ),
                    for (final section in sections) ...[
                      if (regularPages.any(
                        (p) => p.sectionId == section.id,
                      )) ...[
                        const SizedBox(height: AppSpacing.xs),
                        _PanelSectionLabel(
                          section.name.isEmpty
                              ? 'Untitled section'
                              : section.name,
                        ),
                        for (final page in regularPages.where(
                          (p) => p.sectionId == section.id,
                        ))
                          _buildPageEntry(
                            context,
                            tokens,
                            page,
                            activePageCount: activePageCount,
                          ),
                      ],
                    ],
                    if (utilityPages.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.xs),
                      const _PanelSectionLabel('Utility pages'),
                      for (final page in utilityPages)
                        _buildPageEntry(
                          context,
                          tokens,
                          page,
                          activePageCount: activePageCount,
                        ),
                    ],
                  ],
                  const SizedBox(height: AppSpacing.sm),
                  const _PanelSectionLabel('Frames'),
                  if (frames.isEmpty)
                    _PanelEmptyState(
                      icon: LucideIcons.focus,
                      message: q.isNotEmpty
                          ? 'No frames match your search.'
                          : 'No frames on this canvas. Add one from Insert.',
                    )
                  else
                    for (final frame in frames)
                      _PanelRow(
                        keyId: 'atelier-pages-frame-${frame.id}',
                        icon: LucideIcons.focus,
                        label: frame.name,
                        trailing: _WidthBadge(width: frame.width),
                        onTap: () => widget.onFocusFrame(frame.id),
                      ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PageInlineActionChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _PageInlineActionChip({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Material(
      color: tokens.panel,
      borderRadius: BorderRadius.circular(AppRadius.control),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.control),
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.xs,
            vertical: AppSpacing.xxs,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.control),
            border: Border.all(
              color: tokens.panelBorder,
              width: AppBorder.thin,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: AppIconSize.small, color: tokens.textMuted),
              const SizedBox(width: AppSpacing.xxs),
              Text(
                label,
                style: TextStyle(
                  color: tokens.text,
                  fontSize: AppTypography.metadataSize,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Width readout for a frame row (tabular figures per the readout
/// rule): the frame's on-canvas width in px, e.g. `1440`.
class _WidthBadge extends StatelessWidget {
  final double width;

  const _WidthBadge({required this.width});

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    if (!width.isFinite || width <= 0) return const SizedBox.shrink();
    return Semantics(
      label: 'Frame width ${width.round()} pixels',
      child: Text(
        '${width.round()}px',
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

  /// Opens the component editor for the selected component node (surface dialog).
  final ValueChanged<String>? onEditSelectedComponent;

  /// Resets all overrides/props/variant on the selected component node.
  final ValueChanged<String>? onResetSelectedComponentProps;

  const AtelierComponentsPanel({
    super.key,
    required this.readOnly,
    required this.onCreateFromSelection,
    required this.onEditMaster,
    required this.onOpenLibrary,
    required this.onInsertMaster,
    this.onEditSelectedComponent,
    this.onResetSelectedComponentProps,
  });

  @override
  ConsumerState<AtelierComponentsPanel> createState() =>
      _AtelierComponentsPanelState();
}

class _AtelierComponentsPanelState
    extends ConsumerState<AtelierComponentsPanel> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  Widget _componentMasterRow(AtelierMasterInfo master, AppTokens tokens) {
    return _PanelRow(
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
      onTap: widget.readOnly ? null : () => widget.onInsertMaster(master.id),
    );
  }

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
    final selection = ref.watch(selectionProvider);
    final hasSelection = selection.isNotEmpty;
    CanvasNode? selectedComponentNode;
    if (selection.length == 1) {
      final selectedId = selection.first;
      for (final node in nodes) {
        if (node.id == selectedId &&
            node.type == NodeType.component &&
            node.payload is ComponentPayload) {
          selectedComponentNode = node;
          break;
        }
      }
    }
    final selectedPayload = selectedComponentNode?.payload as ComponentPayload?;
    final selectedVariant = selectedPayload?.resolveVariant();

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (selectedComponentNode != null && selectedPayload != null) ...[
          Container(
            key: const ValueKey('atelier-component-selected-card'),
            padding: const EdgeInsets.all(AppSpacing.sm),
            decoration: BoxDecoration(
              color: tokens.panelElevated,
              borderRadius: BorderRadius.circular(tokens.controlRadius),
              border: Border.all(color: tokens.panelBorder),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(
                      LucideIcons.component,
                      size: AppIconSize.regular,
                      color: tokens.accent,
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Expanded(
                      child: Text(
                        selectedPayload.componentName.isNotEmpty
                            ? selectedPayload.componentName
                            : (selectedComponentNode.name ?? 'Component'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: tokens.text,
                          fontSize: AppTypography.bodySmallSize,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (selectedVariant != null) ...[
                      const SizedBox(width: AppSpacing.xs),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.xs,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: tokens.accentSoft,
                          borderRadius: BorderRadius.circular(
                            tokens.controlRadius,
                          ),
                        ),
                        child: Text(
                          selectedVariant.name,
                          style: TextStyle(
                            color: tokens.accent,
                            fontSize: AppTypography.metadataSize,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Selected component',
                  style: TextStyle(
                    color: tokens.textMuted,
                    fontSize: AppTypography.metadataSize,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  children: [
                    UiButton(
                      key: const ValueKey('atelier-component-edit-selected'),
                      onPressed:
                          (!widget.readOnly &&
                              widget.onEditSelectedComponent != null)
                          ? () => widget.onEditSelectedComponent!(
                              selectedComponentNode!.id,
                            )
                          : null,
                      variant: UiButtonVariant.outline,
                      size: UiButtonSize.sm,
                      prefix: const Icon(
                        LucideIcons.slidersHorizontal,
                        size: 13,
                      ),
                      child: const Text('Edit props'),
                    ),
                    UiButton(
                      key: const ValueKey('atelier-component-reset-props'),
                      onPressed:
                          (!widget.readOnly &&
                              widget.onResetSelectedComponentProps != null &&
                              selectedPayload.hasCustomPropValues)
                          ? () => widget.onResetSelectedComponentProps!(
                              selectedComponentNode!.id,
                            )
                          : null,
                      variant: UiButtonVariant.ghost,
                      size: UiButtonSize.sm,
                      prefix: const Icon(LucideIcons.rotateCcw, size: 13),
                      child: const Text('Reset all props'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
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
                      'then create a component from them. '
                      'Shortcut: Ctrl+Shift+A'
                : 'No components match your search.',
          )
        else
          for (final master in filtered)
            // Drag source (merge plan, batch 8): dragging a master
            // onto the canvas spawns an instance at the drop
            // position on the active page; tap stays the fallback.
            // Security review (batch 8 follow-up): the drag source
            // is gated exactly like the tap — under readOnly the
            // row renders plain (no Draggable); the surface
            // re-vetoes at drop time as the second layer.
            if (widget.readOnly)
              _componentMasterRow(master, tokens)
            else
              Draggable<AtelierDragPayload>(
                data: AtelierDragPayload.master(master.id),
                dragAnchorStrategy: pointerDragAnchorStrategy,
                feedback: CanvasWindDragPreview(
                  offset: const Offset(-36, -18),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: tokens.panelElevated,
                      borderRadius: BorderRadius.circular(tokens.controlRadius),
                      border: Border.all(
                        color: tokens.accent.withValues(alpha: 0.6),
                        width: AppBorder.thin,
                      ),
                      boxShadow: AppShadows.popover(tokens),
                    ),
                    child: Container(
                      constraints: const BoxConstraints(maxWidth: 220),
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                        vertical: AppSpacing.sm,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            LucideIcons.component,
                            size: AppIconSize.regular,
                            color: tokens.accent,
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Flexible(
                            child: Text(
                              master.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: tokens.text,
                                fontSize: AppTypography.bodySmallSize,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                childWhenDragging: Opacity(
                  opacity: 0.4,
                  child: _componentMasterRow(master, tokens),
                ),
                child: _componentMasterRow(master, tokens),
              ),
        if (!widget.readOnly && filtered.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xs),
            child: Text(
              'Drag a component onto the page, or tap to insert it centered.',
              style: TextStyle(
                color: tokens.textMuted,
                fontSize: AppTypography.metadataSize,
              ),
            ),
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
        if (!widget.readOnly)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xxs),
            child: Text(
              'Shortcut: Ctrl+Shift+A',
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

enum _SelectorUsageFilter { all, used, unused }

class AtelierSelectorsPanel extends ConsumerStatefulWidget {
  /// True when mutations are blocked (inspect || collaboration).
  final bool readOnly;

  /// Selects every node carrying the selector (surface callback).
  final ValueChanged<String> onSelectSelector;

  /// Reveals/focuses the inspector Styles section (surface callback;
  /// new-selector creation stays on the inspector's plan path).
  final VoidCallback onNewSelector;

  /// Renames a selector across carrier nodes and the keep-list
  /// (surface callback, gated & transacted).
  final ValueChanged<String>? onRenameSelector;

  /// Applies the selector to currently selected element(s)
  /// (surface callback, gated & transacted).
  final ValueChanged<String>? onApplySelector;

  const AtelierSelectorsPanel({
    super.key,
    required this.readOnly,
    required this.onSelectSelector,
    required this.onNewSelector,
    this.onRenameSelector,
    this.onApplySelector,
  });

  @override
  ConsumerState<AtelierSelectorsPanel> createState() =>
      _AtelierSelectorsPanelState();
}

class _AtelierSelectorsPanelState extends ConsumerState<AtelierSelectorsPanel> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  _SelectorUsageFilter _filter = _SelectorUsageFilter.all;
  String? _cleanupFeedback;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final nodes = ref.watch(documentNodesProvider);
    final selectedCount = ref.watch(selectionProvider).length;
    final tokenSet = ref.watch(designTokenSetProvider);
    final notifier = ref.read(designTokenSetProvider.notifier);
    final registry = deriveSelectorRegistry(nodes, tokenSet.stackiProject);
    final usedSelectors = {for (final info in registry) info.selector};
    final unusedKeptSelectors = [
      for (final s in tokenSet.stackiProject.selectorKeepList)
        if (!usedSelectors.contains(s)) s,
    ]..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

    final allEntries = <AtelierSelectorInfo>[
      ...registry,
      for (final s in unusedKeptSelectors)
        AtelierSelectorInfo(selector: s, usageCount: 0, kept: true),
    ];
    final byFilter = switch (_filter) {
      _SelectorUsageFilter.all => allEntries,
      _SelectorUsageFilter.used =>
        allEntries.where((s) => s.usageCount > 0).toList(growable: false),
      _SelectorUsageFilter.unused =>
        allEntries.where((s) => s.usageCount == 0).toList(growable: false),
    };
    final filtered = _query.isEmpty
        ? byFilter
        : byFilter
              .where(
                (s) => s.selector.toLowerCase().contains(_query.toLowerCase()),
              )
              .toList(growable: false);

    return SingleChildScrollView(
      child: Column(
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
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xxs,
            children: [
              _PanelFilterPill(
                key: const ValueKey('atelier-selectors-filter-all'),
                label: 'All (${allEntries.length})',
                selected: _filter == _SelectorUsageFilter.all,
                onTap: () => setState(() => _filter = _SelectorUsageFilter.all),
              ),
              _PanelFilterPill(
                key: const ValueKey('atelier-selectors-filter-used'),
                label: 'Used (${registry.length})',
                selected: _filter == _SelectorUsageFilter.used,
                onTap: () =>
                    setState(() => _filter = _SelectorUsageFilter.used),
              ),
              _PanelFilterPill(
                key: const ValueKey('atelier-selectors-filter-unused'),
                label: 'Unused (${unusedKeptSelectors.length})',
                selected: _filter == _SelectorUsageFilter.unused,
                onTap: () =>
                    setState(() => _filter = _SelectorUsageFilter.unused),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          if (filtered.isEmpty)
            _PanelEmptyState(
              icon: LucideIcons.hash,
              message: allEntries.isEmpty
                  ? 'No selectors in this document yet. Select an '
                        'element and set its selector in the Style panel.'
                  : 'No selectors match this filter.',
            )
          else
            for (final info in filtered)
              _PanelRow(
                keyId: 'atelier-selectors-row-${info.selector}',
                icon: LucideIcons.hash,
                label: info.selector,
                monospace: true,
                trailing: _CountBadge(count: info.usageCount),
                trailingAction: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (widget.onApplySelector != null)
                      _PanelRowAction(
                        keyId: 'atelier-selectors-apply-${info.selector}',
                        icon: LucideIcons.wandSparkles,
                        tooltip: selectedCount > 0
                            ? 'Apply to selection'
                            : 'Select an element to apply',
                        enabled: !widget.readOnly && selectedCount > 0,
                        onTap: () => widget.onApplySelector!(info.selector),
                      ),
                    if (widget.onRenameSelector != null && info.usageCount > 0)
                      _PanelRowAction(
                        keyId: 'atelier-selectors-rename-${info.selector}',
                        icon: LucideIcons.pencil,
                        tooltip: 'Rename selector',
                        enabled: !widget.readOnly,
                        onTap: () => widget.onRenameSelector!(info.selector),
                      ),
                    _PanelRowAction(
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
                  ],
                ),
                onTap: info.usageCount > 0
                    ? () => widget.onSelectSelector(info.selector)
                    : null,
              ),
          const Divider(height: AppSpacing.lg),
          UiButton(
            key: const ValueKey('atelier-selectors-new'),
            onPressed: widget.readOnly ? null : widget.onNewSelector,
            variant: UiButtonVariant.outline,
            size: UiButtonSize.sm,
            child: const Text('New selector in Style panel'),
          ),
          const SizedBox(height: AppSpacing.xs),
          UiButton(
            key: const ValueKey('atelier-selectors-cleanup'),
            onPressed: (widget.readOnly || unusedKeptSelectors.isEmpty)
                ? null
                : () {
                    final count = unusedKeptSelectors.length;
                    for (final selector in unusedKeptSelectors) {
                      notifier.unkeepSelector(selector);
                    }
                    setState(() {
                      _cleanupFeedback =
                          'Removed $count unused selector(s) from keep-list.';
                    });
                  },
            variant: UiButtonVariant.outline,
            size: UiButtonSize.sm,
            prefix: const Icon(LucideIcons.eraser, size: 16),
            child: const Text('Clean up unused styles'),
          ),
          if (_cleanupFeedback != null)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xs),
              child: Text(
                _cleanupFeedback!,
                key: const ValueKey('atelier-selectors-cleanup-feedback'),
                style: TextStyle(
                  color: tokens.accent,
                  fontSize: AppTypography.metadataSize,
                ),
              ),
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
      ),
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

/// Shared filter pill used by Selectors & Audit panels.
class _PanelFilterPill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _PanelFilterPill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Material(
      color: selected ? tokens.accentSoft : tokens.panel,
      borderRadius: BorderRadius.circular(AppRadius.pill),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: AppSpacing.xxs,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.pill),
            border: Border.all(
              color: selected ? tokens.accent : tokens.panelBorder,
              width: AppBorder.thin,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? tokens.accent : tokens.textMuted,
              fontSize: AppTypography.metadataSize,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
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
  final String? subtitle;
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
    this.subtitle,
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
    final sub = subtitle?.trim();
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
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.xs,
              vertical: AppSpacing.xxs,
            ),
            child: Row(
              children: [
                Icon(
                  icon,
                  size: AppIconSize.regular,
                  color: selected ? tokens.accent : tokens.textMuted,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: labelColor,
                          fontSize: AppTypography.bodySmallSize,
                          fontWeight: selected
                              ? FontWeight.w600
                              : FontWeight.w500,
                          fontFamily: monospace ? 'monospace' : null,
                        ),
                      ),
                      if (sub != null && sub.isNotEmpty)
                        Text(
                          sub,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: tokens.textMuted,
                            fontSize: AppTypography.metadataSize,
                            height: 1.25,
                          ),
                        ),
                    ],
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

/// Assets follower (merge plan, batch 5): two tabs.
///
/// - **This document** — the durable manifest (`documentAssetsProvider`)
///   with usage counts derived from node references; rows insert a
///   clone via the mediated [AtelierAssetInsertRequest] door.
/// - **Library** — the reusable catalog hosted by the existing
///   [AssetLibraryCatalogPanel] dumb widget; insert/favorite/edit/
///   load-more go through the repository + the same mediated door.
///
/// Browse is always allowed; insert/favorite/edit/upload are
/// disabled under [readOnly]. No drag phase-1 (plan).
class AtelierAssetsPanel extends ConsumerStatefulWidget {
  /// True when mutations are blocked (inspect || collaboration).
  final bool readOnly;

  /// Project scope id for catalog queries.
  final String projectId;

  /// Mediated insert request (`itemId`, `fromDocument`).
  final void Function(String itemId, bool fromDocument) onInsertAsset;

  /// Uploads files to the catalog (surface-owned picker, gated).
  final VoidCallback onUpload;

  /// Opens the full asset-library dialog (surface-owned).
  final VoidCallback onOpenFullLibrary;

  const AtelierAssetsPanel({
    super.key,
    required this.readOnly,
    required this.projectId,
    required this.onInsertAsset,
    required this.onUpload,
    required this.onOpenFullLibrary,
  });

  @override
  ConsumerState<AtelierAssetsPanel> createState() => _AtelierAssetsPanelState();
}

enum _AssetDocSort { name, usage }

class _AtelierAssetsPanelState extends ConsumerState<AtelierAssetsPanel> {
  static const String _allFoldersFilter = '__all__';
  static const String _unfiledFilter = '__unfiled__';

  bool _libraryTab = false;
  String _folderFilter = _allFoldersFilter;
  final TextEditingController _docSearchController = TextEditingController();
  String _docQuery = '';
  _AssetDocSort _docSort = _AssetDocSort.name;
  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  int _catalogRequest = 0;
  List<AssetLibraryItem> _catalogItems = const [];
  String? _catalogCursor;
  String? _catalogError;
  bool _catalogLoading = false;
  bool _catalogOffline = false;
  bool _favoritesOnly = false;
  AssetLibrarySort _catalogSort = AssetLibrarySort.recent;

  @override
  void initState() {
    super.initState();
    _scheduleCatalogLoad();
  }

  @override
  void dispose() {
    _docSearchController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _scheduleCatalogLoad() {
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadCatalog());
  }

  Future<void> _loadCatalog({bool append = false}) async {
    final projectId = widget.projectId.trim();
    if (projectId.isEmpty) return;
    final repository = ref.read(assetLibraryRepositoryProvider(projectId));
    final request = ++_catalogRequest;
    if (append) {
      if (mounted) setState(() => _catalogLoading = true);
    } else {
      _catalogCursor = null;
      if (mounted) {
        setState(() {
          _catalogLoading = true;
          _catalogError = null;
        });
      }
    }
    try {
      final page = await repository.search(
        AssetLibraryQuery(
          scopeId: projectId,
          query: _query,
          favoritesOnly: _favoritesOnly,
          sort: _catalogSort,
          cursor: append ? _catalogCursor : null,
        ),
      );
      if (!mounted || request != _catalogRequest) return;
      setState(() {
        _catalogItems = append ? [..._catalogItems, ...page.items] : page.items;
        _catalogCursor = page.nextCursor;
        _catalogLoading = false;
        _catalogOffline = page.isOffline;
        _catalogError = null;
      });
    } catch (_) {
      if (!mounted || request != _catalogRequest) return;
      setState(() {
        _catalogLoading = false;
        _catalogOffline = false;
        _catalogError = 'Library could not be loaded.';
      });
    }
  }

  Future<void> _insertCatalogItem(AssetLibraryItem item) async {
    if (widget.readOnly) return;
    widget.onInsertAsset(item.id, false);
  }

  Future<void> _toggleCatalogFavorite(AssetLibraryItem item) async {
    if (widget.readOnly || item.source == AssetLibrarySource.bundled) {
      return;
    }
    final projectId = widget.projectId.trim();
    if (projectId.isEmpty) return;
    try {
      await ref
          .read(assetLibraryRepositoryProvider(projectId))
          .setFavorite(item.id, !item.favorite);
      await _loadCatalog();
    } catch (_) {
      if (mounted) {
        setState(() => _catalogError = 'Favorite could not be saved.');
      }
    }
  }

  void _editCatalogItem(AssetLibraryItem item) {
    // Renaming lives in the full asset library dialog; the
    // follower offers browse + insert + favorite only.
    if (widget.readOnly) return;
    widget.onOpenFullLibrary();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: UiButton(
                  key: const ValueKey('atelier-assets-tab-document'),
                  onPressed: () => setState(() => _libraryTab = false),
                  variant: _libraryTab
                      ? UiButtonVariant.ghost
                      : UiButtonVariant.primary,
                  size: UiButtonSize.sm,
                  child: const Text('This document'),
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: UiButton(
                  key: const ValueKey('atelier-assets-tab-library'),
                  onPressed: () => setState(() => _libraryTab = true),
                  variant: _libraryTab
                      ? UiButtonVariant.primary
                      : UiButtonVariant.ghost,
                  size: UiButtonSize.sm,
                  child: const Text('Library'),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          if (!_libraryTab)
            _buildDocumentTab(context)
          else
            _buildLibraryTab(context),
          const Divider(height: AppSpacing.lg),
          Row(
            children: [
              Expanded(
                child: UiButton(
                  key: const ValueKey('atelier-assets-upload'),
                  onPressed: widget.readOnly ? null : widget.onUpload,
                  variant: UiButtonVariant.outline,
                  size: UiButtonSize.sm,
                  prefix: const Icon(LucideIcons.upload, size: 16),
                  child: const Text('Upload'),
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: UiButton(
                  key: const ValueKey('atelier-assets-open-full'),
                  onPressed: widget.onOpenFullLibrary,
                  variant: UiButtonVariant.outline,
                  size: UiButtonSize.sm,
                  child: const Text('Open full library'),
                ),
              ),
            ],
          ),
          if (widget.readOnly)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xs),
              child: Text(
                'Inspecting — inserting and editing are disabled. '
                'Browsing stays available.',
                style: TextStyle(
                  color: tokens.textMuted,
                  fontSize: AppTypography.metadataSize,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _openAssetDetailsDialog(DocumentAsset asset) async {
    if (widget.readOnly) return;
    final result = await showUiDialog<({String alt, String folder})>(
      context: context,
      builder: (_) => _AssetDetailsDialog(asset: asset),
    );
    if (!mounted || widget.readOnly || result == null) return;
    final latest = ref.read(documentAssetsProvider)[asset.id];
    if (latest == null) return;
    final nextMetadata = Map<String, dynamic>.from(latest.metadata);
    if (result.alt.isEmpty) {
      nextMetadata.remove('alt');
    } else {
      nextMetadata['alt'] = result.alt;
    }
    ref
        .read(documentAssetsProvider.notifier)
        .upsert(
          latest.copyWith(
            folderId: result.folder.isEmpty ? null : result.folder,
            metadata: nextMetadata,
            updatedAt: DateTime.now().toUtc(),
          ),
        );
  }

  Widget _documentAssetRow(DocumentAsset asset, int usageCount) {
    final canInsert = !widget.readOnly && asset.hasDurableReference;
    return _PanelRow(
      keyId: 'atelier-assets-doc-${asset.id}',
      icon: _iconForDocumentKind(asset.kind),
      label: asset.name,
      trailing: _CountBadge(count: usageCount),
      enabled: canInsert,
      trailingAction: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _PanelRowAction(
            keyId: 'atelier-assets-edit-${asset.id}',
            icon: LucideIcons.pencil,
            tooltip: 'Edit details',
            enabled: !widget.readOnly,
            onTap: () => _openAssetDetailsDialog(asset),
          ),
          _PanelRowAction(
            keyId: 'atelier-assets-doc-insert-${asset.id}',
            icon: LucideIcons.plus,
            tooltip: asset.hasDurableReference
                ? 'Insert a copy'
                : 'Asset has no durable reference',
            enabled: canInsert,
            onTap: () => widget.onInsertAsset(asset.id, true),
          ),
        ],
      ),
      onTap: canInsert ? () => widget.onInsertAsset(asset.id, true) : null,
    );
  }

  Widget _buildDocumentTab(BuildContext context) {
    final tokens = context.appTokens;
    final manifest = ref.watch(documentAssetsProvider);
    final nodes = ref.watch(documentNodesProvider);
    final usage = <String, int>{};
    for (final node in nodes) {
      final assetId = _assetIdOf(node);
      if (assetId != null) {
        usage[assetId] = (usage[assetId] ?? 0) + 1;
      }
    }
    final allEntries = manifest.entries.values.toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    if (allEntries.isEmpty) {
      return const _PanelEmptyState(
        icon: LucideIcons.image,
        message:
            'No assets in this document yet. Insert from the Library '
            'tab or upload one below.',
      );
    }
    final folderIds = <String>{
      for (final asset in allEntries)
        if (asset.folderId != null && asset.folderId!.trim().isNotEmpty)
          asset.folderId!.trim(),
    }.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    final effectiveFilter =
        (_folderFilter == _allFoldersFilter ||
            _folderFilter == _unfiledFilter ||
            (_folderFilter.startsWith('folder:') &&
                folderIds.contains(_folderFilter.substring('folder:'.length))))
        ? _folderFilter
        : _allFoldersFilter;
    final selectedFolderName = effectiveFilter.startsWith('folder:')
        ? effectiveFilter.substring('folder:'.length)
        : null;
    final filterItems = <String, String>{
      'All folders': _allFoldersFilter,
      'Unfiled': _unfiledFilter,
      for (final folder in folderIds)
        (folder == 'All folders' || folder == 'Unfiled')
                ? 'Folder: $folder'
                : folder:
            'folder:$folder',
    };
    final validFilter = filterItems.values.contains(effectiveFilter)
        ? effectiveFilter
        : _allFoldersFilter;
    final folderFiltered = switch (validFilter) {
      _allFoldersFilter => allEntries,
      _unfiledFilter =>
        allEntries
            .where((a) => a.folderId == null || a.folderId!.trim().isEmpty)
            .toList(growable: false),
      _ =>
        allEntries
            .where((a) => a.folderId?.trim() == selectedFolderName)
            .toList(growable: false),
    };
    final q = _docQuery.toLowerCase();
    final entries =
        (q.isEmpty
                ? folderFiltered
                : folderFiltered
                      .where(
                        (a) =>
                            a.name.toLowerCase().contains(q) ||
                            (a.metadata['alt']
                                    ?.toString()
                                    .toLowerCase()
                                    .contains(q) ??
                                false),
                      )
                      .toList(growable: false))
            .toList();
    if (_docSort == _AssetDocSort.usage) {
      entries.sort((a, b) {
        final byCount = (usage[b.id] ?? 0).compareTo(usage[a.id] ?? 0);
        if (byCount != 0) return byCount;
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: const ValueKey('atelier-assets-doc-search'),
          controller: _docSearchController,
          decoration: const InputDecoration(
            isDense: true,
            hintText: 'Search document assets',
            prefixIcon: Icon(LucideIcons.search, size: 16),
          ),
          onChanged: (v) => setState(() => _docQuery = v.trim()),
        ),
        const SizedBox(height: AppSpacing.xs),
        Row(
          children: [
            Expanded(
              child: UiSelect<String>(
                key: const ValueKey('atelier-assets-folder-filter'),
                label: 'Folder',
                items: filterItems,
                value: validFilter,
                onChanged: (value) {
                  if (value == null) return;
                  setState(() => _folderFilter = value);
                },
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
            Expanded(
              child: UiSelect<_AssetDocSort>(
                key: const ValueKey('atelier-assets-doc-sort'),
                label: 'Sort',
                items: const {
                  'Name': _AssetDocSort.name,
                  'Most used': _AssetDocSort.usage,
                },
                value: _docSort,
                onChanged: (value) {
                  if (value == null) return;
                  setState(() => _docSort = value);
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        if (entries.isEmpty)
          _PanelEmptyState(
            icon: LucideIcons.folder,
            message: _docQuery.isNotEmpty
                ? 'No document assets match your search.'
                : 'No assets in this folder.',
          )
        else ...[
          for (final asset in entries)
            if (widget.readOnly || !asset.hasDurableReference)
              _documentAssetRow(asset, usage[asset.id] ?? 0)
            else
              Draggable<AtelierDragPayload>(
                data: AtelierDragPayload.asset(asset.id, fromDocument: true),
                dragAnchorStrategy: pointerDragAnchorStrategy,
                feedback: CanvasWindDragPreview(
                  offset: const Offset(-36, -18),
                  child: _assetDragFeedback(
                    tokens,
                    _iconForDocumentKind(asset.kind),
                    asset.name,
                  ),
                ),
                childWhenDragging: Opacity(
                  opacity: 0.4,
                  child: _documentAssetRow(asset, usage[asset.id] ?? 0),
                ),
                child: _documentAssetRow(asset, usage[asset.id] ?? 0),
              ),
          if (!widget.readOnly)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xs),
              child: Text(
                'Drag an asset onto the page, or tap to insert it centered.',
                style: TextStyle(
                  color: tokens.textMuted,
                  fontSize: AppTypography.metadataSize,
                ),
              ),
            ),
        ],
      ],
    );
  }

  Widget _assetDragFeedback(AppTokens tokens, IconData icon, String label) {
    return Material(
      color: tokens.panel,
      elevation: 6,
      borderRadius: BorderRadius.circular(tokens.controlRadius),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 220),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: AppIconSize.regular, color: tokens.accent),
            const SizedBox(width: AppSpacing.sm),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: tokens.text,
                  fontSize: AppTypography.bodySmallSize,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLibraryTab(BuildContext context) {
    final tokens = context.appTokens;
    return AssetLibraryCatalogPanel(
      items: _catalogItems,
      actions: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const ValueKey('atelier-assets-search'),
            controller: _searchController,
            decoration: const InputDecoration(
              isDense: true,
              hintText: 'Search library assets',
              prefixIcon: Icon(LucideIcons.search, size: 16),
            ),
            onChanged: (v) {
              setState(() => _query = v.trim());
              _scheduleCatalogLoad();
            },
          ),
          const SizedBox(height: AppSpacing.xs),
          Row(
            children: [
              Expanded(
                child: UiButton(
                  key: const ValueKey('atelier-assets-favorites'),
                  onPressed: () {
                    setState(() => _favoritesOnly = !_favoritesOnly);
                    _scheduleCatalogLoad();
                  },
                  variant: _favoritesOnly
                      ? UiButtonVariant.primary
                      : UiButtonVariant.ghost,
                  size: UiButtonSize.sm,
                  prefix: const Icon(LucideIcons.star, size: 16),
                  child: const Text('Favorites'),
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: UiSelect<AssetLibrarySort>(
                  label: 'Sort',
                  items: const {
                    'Recent': AssetLibrarySort.recent,
                    'Name': AssetLibrarySort.name,
                    'Most used': AssetLibrarySort.mostUsed,
                  },
                  value: _catalogSort,
                  onChanged: (value) {
                    if (value == null) return;
                    setState(() => _catalogSort = value);
                    _scheduleCatalogLoad();
                  },
                ),
              ),
            ],
          ),
        ],
      ),
      loading: _catalogLoading,
      offline: _catalogOffline,
      error: _catalogError,
      nextCursor: _catalogCursor,
      canInsert: !widget.readOnly,
      onInsert: _insertCatalogItem,
      onFavorite: (item) =>
          () => _toggleCatalogFavorite(item),
      onEdit: (item) =>
          () => _editCatalogItem(item),
      onLoadMore: () => _loadCatalog(append: true),
      itemWrapper: (item, card) {
        if (widget.readOnly || !item.isInsertable) return card;
        return Draggable<AtelierDragPayload>(
          data: AtelierDragPayload.asset(item.id, fromDocument: false),
          dragAnchorStrategy: pointerDragAnchorStrategy,
          feedback: CanvasWindDragPreview(
            offset: const Offset(-36, -18),
            child: _assetDragFeedback(
              tokens,
              _iconForLibraryKind(item.kind),
              item.name,
            ),
          ),
          childWhenDragging: Opacity(opacity: 0.4, child: card),
          child: card,
        );
      },
    );
  }

  static String? _assetIdOf(CanvasNode node) {
    final payload = node.payload;
    // Document-asset identity lives on the media payloads.
    final dynamic p = payload;
    try {
      final id = p.assetId;
      if (id is String && id.isNotEmpty) return id;
    } catch (_) {
      return null;
    }
    return null;
  }

  static IconData _iconForLibraryKind(AssetLibraryItemKind kind) =>
      switch (kind) {
        AssetLibraryItemKind.image => LucideIcons.image,
        AssetLibraryItemKind.graphic => LucideIcons.shapes,
        AssetLibraryItemKind.icon => LucideIcons.sparkles,
        AssetLibraryItemKind.illustration => LucideIcons.palette,
        AssetLibraryItemKind.video => LucideIcons.video,
        AssetLibraryItemKind.audio => LucideIcons.audioLines,
        AssetLibraryItemKind.model3d => LucideIcons.box,
        AssetLibraryItemKind.file => LucideIcons.fileText,
      };

  static IconData _iconForDocumentKind(DocumentAssetKind kind) =>
      switch (kind) {
        DocumentAssetKind.image => LucideIcons.image,
        DocumentAssetKind.video => LucideIcons.video,
        DocumentAssetKind.audio => LucideIcons.audioLines,
        DocumentAssetKind.model3d => LucideIcons.box,
        DocumentAssetKind.document => LucideIcons.fileText,
        DocumentAssetKind.drawing => LucideIcons.pencil,
        DocumentAssetKind.font => LucideIcons.type,
        DocumentAssetKind.other => LucideIcons.file,
      };
}

/// Interactions follower (merge plan, batch 5): list-only view of
/// the selection's [PrototypeInteraction]s. Editing opens the
/// existing `PrototypeInteractionEditorDialog` through the surface
/// (mediated, gated); this panel never writes nodes itself.
///
/// Honest scope header: supports tap, hover, press, drag, pageLoad,
/// and scrollIntoView triggers exported to web CSS & JS motion.
class AtelierInteractionsPanel extends ConsumerWidget {
  /// True when mutations are blocked (inspect || collaboration).
  final bool readOnly;

  /// Opens the prototype editor for [nodeId] (surface-mediated).
  final ValueChanged<String> onEditInteractions;

  /// Optional trigger-targeted editor entry.
  final void Function(String nodeId, PrototypeTrigger trigger)?
  onEditInteractionTrigger;

  /// Optional quick preset applier (e.g. Fade In on Load / Reveal on Scroll).
  final void Function(String nodeId, PrototypeInteraction preset)?
  onQuickAddInteraction;

  /// Optional toggle / remove callbacks for configured triggers.
  final void Function(String nodeId, String interactionId, bool enabled)?
  onToggleInteractionEnabled;
  final void Function(String nodeId, String interactionId)? onRemoveInteraction;

  const AtelierInteractionsPanel({
    super.key,
    required this.readOnly,
    required this.onEditInteractions,
    this.onEditInteractionTrigger,
    this.onQuickAddInteraction,
    this.onToggleInteractionEnabled,
    this.onRemoveInteraction,
  });

  static List<({String label, PrototypeInteraction preset})> _motionPresets() =>
      [
        (
          label: 'Fade In on Load',
          preset: PrototypeInteraction(
            id: 'preset-fade-load-${DateTime.now().microsecondsSinceEpoch}',
            trigger: PrototypeTrigger.pageLoad,
            action: PrototypeAction.setState,
            stateId: 'visible',
            transition: PrototypeTransition.dissolve,
            durationMs: 360,
          ),
        ),
        (
          label: 'Reveal on Scroll',
          preset: PrototypeInteraction(
            id: 'preset-reveal-scroll-${DateTime.now().microsecondsSinceEpoch}',
            trigger: PrototypeTrigger.scrollIntoView,
            action: PrototypeAction.setState,
            stateId: 'revealed',
            transition: PrototypeTransition.smartAnimate,
            durationMs: 420,
          ),
        ),
        (
          label: 'Hover Lift',
          preset: PrototypeInteraction(
            id: 'preset-hover-lift-${DateTime.now().microsecondsSinceEpoch}',
            trigger: PrototypeTrigger.hover,
            action: PrototypeAction.setState,
            stateId: 'elevated',
            transition: PrototypeTransition.smartAnimate,
            durationMs: 220,
          ),
        ),
      ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.appTokens;
    final nodes = ref.watch(documentNodesProvider);
    final selected = ref.watch(selectionProvider);
    final selectedNode = _singleSelected(selected, nodes);
    final canEditNode =
        selectedNode != null && !readOnly && !selectedNode.locked;

    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _PanelSectionLabel('Selection'),
          if (selectedNode == null)
            const _PanelEmptyState(
              icon: LucideIcons.mousePointerClick,
              message: 'Select one element to see its prototype interactions.',
            )
          else ...[
            _PanelRow(
              keyId: 'atelier-interactions-node-${selectedNode.id}',
              icon: LucideIcons.zap,
              label: selectedNode.name ?? 'Element',
              enabled: canEditNode,
              trailing: _CountBadge(
                count: selectedNode.prototypeInteractions.length,
              ),
              onTap: canEditNode
                  ? () => onEditInteractions(selectedNode.id)
                  : null,
            ),
            const SizedBox(height: AppSpacing.xs),
            const _PanelSectionLabel('Triggers'),
            if (selectedNode.prototypeInteractions.isEmpty)
              const _PanelEmptyState(
                icon: LucideIcons.zap,
                message:
                    'No triggers configured. Tap the element above or pick a '
                    'motion preset below.',
              )
            else
              for (
                var i = 0;
                i < selectedNode.prototypeInteractions.length;
                i++
              )
                _interactionRow(
                  selectedNode,
                  selectedNode.prototypeInteractions[i],
                  i,
                  canEditNode: canEditNode,
                ),
            if (onQuickAddInteraction != null) ...[
              const SizedBox(height: AppSpacing.xs),
              const _PanelSectionLabel('Quick motion presets'),
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: [
                  for (final entry in _motionPresets())
                    UiButton(
                      key: ValueKey(
                        'atelier-interactions-preset-${entry.preset.trigger.name}',
                      ),
                      variant: UiButtonVariant.outline,
                      size: UiButtonSize.sm,
                      prefix: const Icon(LucideIcons.sparkles, size: 14),
                      onPressed: canEditNode
                          ? () => onQuickAddInteraction!(
                              selectedNode.id,
                              entry.preset,
                            )
                          : null,
                      child: Text(entry.label),
                    ),
                ],
              ),
            ],
          ],
          const Divider(height: AppSpacing.lg),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
            child: Text(
              'Triggers: tap, hover, press, drag, page load, and scroll into view. '
              'Actions: navigate, overlay, set state, open URL, and back — '
              'exported to web CSS & JS motion.',
              style: TextStyle(
                color: tokens.textMuted,
                fontSize: AppTypography.metadataSize,
                height: 1.35,
              ),
            ),
          ),
          if (readOnly)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xs),
              child: Text(
                'Inspecting — editing is disabled.',
                style: TextStyle(
                  color: tokens.textMuted,
                  fontSize: AppTypography.metadataSize,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _interactionRow(
    CanvasNode node,
    PrototypeInteraction interaction,
    int index, {
    required bool canEditNode,
  }) {
    final valid = interaction.isValid;
    return _PanelRow(
      keyId: 'atelier-interactions-item-$index',
      icon: interaction.enabled ? LucideIcons.zap : LucideIcons.zapOff,
      label:
          '${interaction.trigger.name} → ${interaction.action.name}'
          '${valid ? '' : ' · incomplete'}',
      enabled: interaction.enabled,
      onTap: canEditNode
          ? () {
              if (onEditInteractionTrigger != null) {
                onEditInteractionTrigger!(node.id, interaction.trigger);
              } else {
                onEditInteractions(node.id);
              }
            }
          : null,
      trailingAction: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (onToggleInteractionEnabled != null)
            _PanelRowAction(
              keyId: 'atelier-interactions-toggle-$index',
              icon: interaction.enabled ? LucideIcons.eye : LucideIcons.eyeOff,
              tooltip: interaction.enabled
                  ? 'Disable trigger'
                  : 'Enable trigger',
              selected: interaction.enabled,
              enabled: canEditNode,
              onTap: () => onToggleInteractionEnabled!(
                node.id,
                interaction.id,
                !interaction.enabled,
              ),
            ),
          if (onRemoveInteraction != null)
            _PanelRowAction(
              keyId: 'atelier-interactions-remove-$index',
              icon: LucideIcons.trash2,
              tooltip: 'Remove trigger',
              enabled: canEditNode,
              onTap: () => onRemoveInteraction!(node.id, interaction.id),
            ),
        ],
      ),
    );
  }

  static CanvasNode? _singleSelected(
    Set<String> selected,
    List<CanvasNode> nodes,
  ) {
    if (selected.length != 1) return null;
    final id = selected.first;
    for (final node in nodes) {
      if (node.id == id) return node;
    }
    return null;
  }
}

/// Code & attributes follower (merge plan, batch 5): cross-links to
/// the AI panel and the inspector Settings tab, a mediated inert
/// code-block insert, and a live responsive HTML & CSS preview/copy
/// section for the active page.
class AtelierCodeAttributesPanel extends ConsumerStatefulWidget {
  /// True when mutations are blocked (inspect || collaboration).
  final bool readOnly;

  /// Whether the AI studio feature is enabled for this surface.
  final bool aiEnabled;

  /// Opens/focuses the AI composer (surface; honors enableAiStudio
  /// and the collaboration gate inside the surface).
  final VoidCallback onOpenAiPanel;

  /// Inserts an inert code block at the viewport centre (mediated).
  final VoidCallback onInsertCodeBlock;

  /// Reveals the inspector Style panel's Settings tab.
  final VoidCallback onOpenStyleSettings;

  /// Opens the HTML/CSS fragment import dialog.
  final VoidCallback? onImportHtmlCss;

  /// Optional override for the active page's nodes (when omitted,
  /// computed from [documentNodesProvider] filtered by [activePageId]).
  final List<CanvasNode>? activePageNodes;

  /// Optional override for motion timeline tracks (when omitted, watched from
  /// [motionTimelineProvider]).
  final Map<String, NodeMotionTrack>? motionTracks;

  /// Active page ID used to filter [documentNodesProvider] when
  /// [activePageNodes] is omitted.
  final String? activePageId;

  /// Page `<title>` emitted in the generated HTML document.
  final String? pageTitle;

  /// Whether the active page sets `<meta name="robots" content="noindex">`.
  final bool excludePageFromSearch;

  /// Optional `<meta name="description">` content for the active page.
  final String pageMetaDescription;

  /// Optional JSON-LD structured data emitted inside `<head>`.
  final String pageSchemaJsonLd;

  /// Optional custom markup emitted before `</head>`.
  final String pageHeadCode;

  /// Optional custom markup emitted before `</body>`.
  final String pageFooterCode;

  /// Optional project ID & site pages for CMS / Forms / Publish actions.
  final String? projectId;
  final List<CanvasPage>? sitePages;
  final VoidCallback? onOpenCms;
  final VoidCallback? onOpenFormsInbox;
  final VoidCallback? onOpenSitePublish;

  const AtelierCodeAttributesPanel({
    super.key,
    required this.readOnly,
    required this.aiEnabled,
    required this.onOpenAiPanel,
    required this.onInsertCodeBlock,
    required this.onOpenStyleSettings,
    this.onImportHtmlCss,
    this.activePageNodes,
    this.motionTracks,
    this.activePageId,
    this.pageTitle,
    this.excludePageFromSearch = false,
    this.pageMetaDescription = '',
    this.pageSchemaJsonLd = '',
    this.pageHeadCode = '',
    this.pageFooterCode = '',
    this.projectId,
    this.sitePages,
    this.onOpenCms,
    this.onOpenFormsInbox,
    this.onOpenSitePublish,
  });

  @override
  ConsumerState<AtelierCodeAttributesPanel> createState() =>
      _AtelierCodeAttributesPanelState();
}

class _AtelierCodeAttributesPanelState
    extends ConsumerState<AtelierCodeAttributesPanel> {
  bool _previewExpanded = true;
  bool _copied = false;
  String? _downloadMessage;
  Timer? _copiedResetTimer;

  @override
  void dispose() {
    _copiedResetTimer?.cancel();
    super.dispose();
  }

  void _copyHtmlCss(String code) {
    unawaited(Clipboard.setData(ClipboardData(text: code)));
    _copiedResetTimer?.cancel();
    setState(() {
      _copied = true;
      _downloadMessage = null;
    });
    _copiedResetTimer = Timer(const Duration(seconds: 2), () {
      if (!mounted) return;
      setState(() => _copied = false);
    });
  }

  Future<void> _downloadHtmlCss(String code) async {
    final base = (widget.pageTitle?.trim().isNotEmpty ?? false)
        ? widget.pageTitle!.trim().toLowerCase().replaceAll(
            RegExp(r'[^a-z0-9_-]+'),
            '-',
          )
        : 'atelier-page';
    final fileName = '${base.isEmpty ? 'atelier-page' : base}.html';
    try {
      final outcome = await ExportFileSaver().save(
        fileName: fileName,
        bytes: Uint8List.fromList(utf8.encode(code)),
        mimeType: 'text/html',
        dialogTitle: 'Export HTML & CSS',
      );
      if (!mounted) return;
      setState(() {
        _downloadMessage = switch (outcome) {
          ExportSaveOutcome.saved => 'Saved $fileName',
          ExportSaveOutcome.canceled => 'Export canceled',
          ExportSaveOutcome.failed => 'Could not save $fileName',
        };
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _downloadMessage = 'Could not save $fileName');
    }
  }

  Future<void> _openExpandedCodeDialog(String code) async {
    await showUiDialog<void>(
      context: context,
      builder: (_) => _ExpandedCodePreviewDialog(
        code: code,
        onCopy: () => _copyHtmlCss(code),
      ),
    );
  }

  Future<void> _openLiveHtmlPreviewDialog(String code) async {
    final title = (widget.pageTitle?.trim().isNotEmpty ?? false)
        ? widget.pageTitle!.trim()
        : 'Atelier Page';
    await showUiDialog<void>(
      context: context,
      builder: (_) => AtelierLivePreviewDialog(title: title, html: code),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final nodes = ref.watch(documentNodesProvider);
    final tokenSet = ref.watch(designTokenSetProvider);
    final assetManifest = ref.watch(documentAssetsProvider);
    final motionTracks =
        widget.motionTracks ?? ref.watch(motionTimelineProvider).tracks;
    final pageNodes =
        widget.activePageNodes ??
        CanvasNavigationMath.nodesForPage(nodes, widget.activePageId);
    final generatedHtmlCss = DevFrameworkCodegen.generateAtelierPageHtmlCss(
      nodes: pageNodes,
      tokenSet: tokenSet,
      assetManifest: assetManifest,
      motionTracks: motionTracks,
      pageTitle: (widget.pageTitle?.trim().isNotEmpty ?? false)
          ? widget.pageTitle!.trim()
          : 'Atelier Page',
      excludePageFromSearch: widget.excludePageFromSearch,
      metaDescription: widget.pageMetaDescription,
      schemaJsonLd: widget.pageSchemaJsonLd,
      headCode: widget.pageHeadCode,
      footerCode: widget.pageFooterCode,
    );
    final selected = ref.watch(selectionProvider);
    final selectedNode = AtelierInteractionsPanel._singleSelected(
      selected,
      nodes,
    );
    final attrs = selectedNode?.payload.effectiveStackiStyle.settingsAttributes;

    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _PanelSectionLabel('Ask'),
          Row(
            children: [
              Expanded(
                child: UiButton(
                  key: const ValueKey('atelier-code-open-ai'),
                  // Security review (Batch 5 follow-up): mirror the
                  // surface inspect gate — the composer mutates the
                  // canvas, so read-only/inspect disables the entry.
                  onPressed: widget.aiEnabled && !widget.readOnly
                      ? widget.onOpenAiPanel
                      : null,
                  variant: UiButtonVariant.primary,
                  size: UiButtonSize.sm,
                  prefix: const Icon(LucideIcons.sparkles, size: 16),
                  child: const Text('Open AI panel'),
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: UiButton(
                  key: const ValueKey('atelier-code-insert-block'),
                  onPressed: widget.readOnly ? null : widget.onInsertCodeBlock,
                  variant: UiButtonVariant.outline,
                  size: UiButtonSize.sm,
                  prefix: const Icon(LucideIcons.code, size: 16),
                  child: const Text('Insert code block'),
                ),
              ),
            ],
          ),
          if (!widget.aiEnabled)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xs),
              child: Text(
                'The AI panel is unavailable on this surface.',
                style: TextStyle(
                  color: tokens.textMuted,
                  fontSize: AppTypography.metadataSize,
                ),
              ),
            ),
          const Divider(height: AppSpacing.lg),
          _PanelSectionLabel('Custom attributes'),
          if (selectedNode == null)
            const _PanelEmptyState(
              icon: LucideIcons.code,
              message:
                  'Select one element to review its tag, class and '
                  'attributes.',
            )
          else if (attrs == null ||
              (attrs.tag.isEmpty &&
                  attrs.cssClass.isEmpty &&
                  attrs.attributes.isEmpty &&
                  attrs.inlineStyle.isEmpty))
            const _PanelEmptyState(
              icon: LucideIcons.code,
              message:
                  'No custom attributes yet. Edit them in the Style '
                  'panel Settings tab.',
            )
          else ...[
            if (attrs.tag.isNotEmpty)
              _PanelRow(
                keyId: 'atelier-code-tag',
                icon: LucideIcons.tag,
                label: '<${attrs.tag}>',
                monospace: true,
              ),
            if (attrs.cssClass.isNotEmpty)
              _PanelRow(
                keyId: 'atelier-code-class',
                icon: LucideIcons.hash,
                label: attrs.cssClass,
                monospace: true,
              ),
            for (var i = 0; i < attrs.attributes.length; i++)
              _PanelRow(
                keyId: 'atelier-code-attr-$i',
                icon: LucideIcons.listTree,
                label:
                    '${attrs.attributes[i].key}="${attrs.attributes[i].value}"',
                monospace: true,
              ),
          ],
          const SizedBox(height: AppSpacing.xs),
          Row(
            children: [
              Expanded(
                child: UiButton(
                  key: const ValueKey('atelier-code-open-settings'),
                  onPressed: widget.onOpenStyleSettings,
                  variant: UiButtonVariant.outline,
                  size: UiButtonSize.sm,
                  child: const Text('Edit in Style panel'),
                ),
              ),
            ],
          ),
          const Divider(height: AppSpacing.lg),
          InkWell(
            key: const ValueKey('atelier-code-preview-toggle'),
            borderRadius: BorderRadius.circular(tokens.controlRadius),
            onTap: () => setState(() => _previewExpanded = !_previewExpanded),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxs),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'GENERATED HTML & CSS',
                      style: TextStyle(
                        color: tokens.textMuted,
                        fontSize: AppTypography.metadataSize,
                        fontWeight: FontWeight.w600,
                        letterSpacing: AppTypography.menuSectionTracking,
                      ),
                    ),
                  ),
                  Icon(
                    _previewExpanded
                        ? LucideIcons.chevronDown
                        : LucideIcons.chevronRight,
                    size: AppIconSize.regular,
                    color: tokens.textMuted,
                  ),
                ],
              ),
            ),
          ),
          if (_previewExpanded) ...[
            const SizedBox(height: AppSpacing.xs),
            Container(
              key: const ValueKey('atelier-code-preview-html'),
              width: double.infinity,
              padding: const EdgeInsets.all(AppSpacing.xs),
              decoration: BoxDecoration(
                color: tokens.panel,
                borderRadius: BorderRadius.circular(tokens.controlRadius),
                border: Border.all(
                  color: tokens.panelBorder,
                  width: AppBorder.thin,
                ),
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 160),
                child: SingleChildScrollView(
                  child: SelectionArea(
                    child: Text(
                      generatedHtmlCss,
                      style: AppTypography.mono(
                        context,
                        fontSize: 10.5,
                        color: tokens.text,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Row(
              children: [
                Expanded(
                  child: UiButton(
                    key: const ValueKey('atelier-code-copy-html'),
                    onPressed: () => _copyHtmlCss(generatedHtmlCss),
                    variant: UiButtonVariant.outline,
                    size: UiButtonSize.sm,
                    prefix: const Icon(LucideIcons.copy, size: 16),
                    child: const Text('Copy HTML & CSS'),
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                UiButton(
                  key: const ValueKey('atelier-code-live-preview'),
                  onPressed: () => _openLiveHtmlPreviewDialog(generatedHtmlCss),
                  variant: UiButtonVariant.outline,
                  size: UiButtonSize.sm,
                  iconOnly: true,
                  semanticsLabel: 'Open live HTML preview',
                  child: const Icon(LucideIcons.globe, size: 16),
                ),
                const SizedBox(width: AppSpacing.xs),
                UiButton(
                  key: const ValueKey('atelier-code-expand-preview'),
                  onPressed: () => _openExpandedCodeDialog(generatedHtmlCss),
                  variant: UiButtonVariant.outline,
                  size: UiButtonSize.sm,
                  iconOnly: true,
                  semanticsLabel: 'Expand HTML & CSS preview',
                  child: const Icon(LucideIcons.maximize2, size: 16),
                ),
                const SizedBox(width: AppSpacing.xs),
                UiButton(
                  key: const ValueKey('atelier-code-download-html'),
                  onPressed: () => _downloadHtmlCss(generatedHtmlCss),
                  variant: UiButtonVariant.outline,
                  size: UiButtonSize.sm,
                  iconOnly: true,
                  semanticsLabel: 'Download HTML file',
                  child: const Icon(LucideIcons.download, size: 16),
                ),
              ],
            ),
            if (_copied || _downloadMessage != null)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.xxs),
                child: Text(
                  _copied ? 'Copied HTML & CSS' : (_downloadMessage ?? ''),
                  key: const ValueKey('atelier-code-action-feedback'),
                  style: TextStyle(
                    color: tokens.accent,
                    fontSize: AppTypography.metadataSize,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
          ],
          const SizedBox(height: AppSpacing.xs),
          Row(
            children: [
              Expanded(
                child: UiButton(
                  key: const ValueKey('atelier-import-html-btn'),
                  onPressed: widget.readOnly || widget.onImportHtmlCss == null
                      ? null
                      : widget.onImportHtmlCss,
                  variant: UiButtonVariant.outline,
                  size: UiButtonSize.sm,
                  prefix: const Icon(LucideIcons.fileCode2, size: 16),
                  child: const Text('Import HTML / CSS'),
                ),
              ),
            ],
          ),
          const Divider(height: AppSpacing.lg),
          const _PanelSectionLabel('Site tools'),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              UiButton(
                key: const ValueKey('atelier-code-open-cms'),
                onPressed: () {
                  if (widget.onOpenCms != null) {
                    widget.onOpenCms!();
                    return;
                  }
                  unawaited(
                    _showAtelierToolDialog(
                      context,
                      title: 'CMS Collections',
                      dialogKey: const ValueKey('atelier-cms-tool-dialog'),
                      child: AtelierCmsCollectionsPanel(
                        projectId: widget.projectId,
                        readOnly: widget.readOnly,
                      ),
                    ),
                  );
                },
                variant: UiButtonVariant.outline,
                size: UiButtonSize.sm,
                prefix: const Icon(LucideIcons.database, size: 14),
                child: const Text('CMS'),
              ),
              UiButton(
                key: const ValueKey('atelier-code-open-forms'),
                onPressed: () {
                  if (widget.onOpenFormsInbox != null) {
                    widget.onOpenFormsInbox!();
                    return;
                  }
                  unawaited(
                    _showAtelierToolDialog(
                      context,
                      title: 'Forms Inbox',
                      dialogKey: const ValueKey('atelier-forms-tool-dialog'),
                      child: AtelierFormsInboxPanel(
                        projectId: widget.projectId,
                        readOnly: widget.readOnly,
                      ),
                    ),
                  );
                },
                variant: UiButtonVariant.outline,
                size: UiButtonSize.sm,
                prefix: const Icon(LucideIcons.mail, size: 14),
                child: const Text('Forms'),
              ),
              UiButton(
                key: const ValueKey('atelier-code-open-publish'),
                onPressed: () {
                  if (widget.onOpenSitePublish != null) {
                    widget.onOpenSitePublish!();
                    return;
                  }
                  unawaited(
                    _showAtelierToolDialog(
                      context,
                      title: 'Site Export & Deploy',
                      dialogKey: const ValueKey('atelier-publish-tool-dialog'),
                      child: AtelierSitePublishPanel(
                        projectId: widget.projectId,
                        readOnly: widget.readOnly,
                        pages: widget.sitePages,
                        nodes: widget.activePageNodes,
                        motionTracks: widget.motionTracks,
                      ),
                    ),
                  );
                },
                variant: UiButtonVariant.outline,
                size: UiButtonSize.sm,
                prefix: const Icon(LucideIcons.globe, size: 14),
                child: const Text('Publish'),
              ),
            ],
          ),
          const Divider(height: AppSpacing.lg),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
            child: Text(
              'Code blocks are inserted as inert text — they do not '
              'execute. Custom attributes edit through the Style '
              'panel plan → Apply path.',
              style: TextStyle(
                color: tokens.textMuted,
                fontSize: AppTypography.metadataSize,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Project settings follower (merge plan, batch 5): stylesheet
/// variable import, breakpoint display config, selector keep-list,
/// and canvas chrome toggles.
///
/// Honest semantics: keep-list/import/breakpoint writes are direct
/// (same as the Variables dialog — global project config, not
/// document node edits, so there is no plan → Apply to preview).
/// Chrome toggles are ephemeral view state. Config writes disable
/// under [readOnly]; chrome toggles always work.
class AtelierProjectSettingsPanel extends ConsumerStatefulWidget {
  /// True when config writes are blocked (inspect || collaboration).
  final bool readOnly;

  const AtelierProjectSettingsPanel({super.key, required this.readOnly});

  @override
  ConsumerState<AtelierProjectSettingsPanel> createState() =>
      _AtelierProjectSettingsPanelState();
}

class _AtelierProjectSettingsPanelState
    extends ConsumerState<AtelierProjectSettingsPanel> {
  final TextEditingController _cssController = TextEditingController();
  final TextEditingController _labelController = TextEditingController();
  final TextEditingController _minController = TextEditingController();
  final TextEditingController _maxController = TextEditingController();
  final TextEditingController _fontFamilyController = TextEditingController();
  final TextEditingController _fontUrlController = TextEditingController();
  final TextEditingController _fontWeightController = TextEditingController(
    text: '400',
  );
  StackiBreakpointContext _breakpoint = StackiBreakpointContext.large;
  String? _importMessage;
  String? _fontError;

  @override
  void dispose() {
    _cssController.dispose();
    _labelController.dispose();
    _minController.dispose();
    _maxController.dispose();
    _fontFamilyController.dispose();
    _fontUrlController.dispose();
    _fontWeightController.dispose();
    super.dispose();
  }

  void _import() {
    if (widget.readOnly) return;
    final css = _cssController.text;
    final before = ref
        .read(designTokenSetProvider)
        .stackiProject
        .stylesheetVariables
        .length;
    ref.read(designTokenSetProvider.notifier).importStylesheetVariables(css);
    final after = ref
        .read(designTokenSetProvider)
        .stackiProject
        .stylesheetVariables
        .length;
    setState(() {
      _importMessage = after > before
          ? 'Imported ${after - before} variable(s).'
          : 'No new variables found in :root blocks.';
    });
  }

  void _saveBreakpoint() {
    if (widget.readOnly) return;
    final label = _labelController.text.trim();
    final min = double.tryParse(_minController.text.trim());
    final max = double.tryParse(_maxController.text.trim());
    ref
        .read(designTokenSetProvider.notifier)
        .upsertBreakpointConfig(
          StackiBreakpointConfigEntry(
            key: _breakpoint.name,
            label: label.isEmpty ? null : label,
            minWidthPx: min == null || !min.isFinite || min < 0 || min > 100000
                ? null
                : min,
            maxWidthPx: max == null || !max.isFinite || max < 0 || max > 100000
                ? null
                : max,
          ),
        );
  }

  void _addCustomFont() {
    if (widget.readOnly) return;
    final family = StackiCustomFont.sanitizeFamily(_fontFamilyController.text);
    if (family == null) {
      setState(() {
        _fontError =
            'Enter a valid font family (1–80 chars, no quotes, braces, or semicolons).';
      });
      return;
    }
    final sourceUrl = StackiCustomFont.sanitizeSourceUrl(
      _fontUrlController.text,
    );
    if (sourceUrl == null) {
      setState(() {
        _fontError =
            'Enter a valid https:// URL or /... path (no spaces or script schemes).';
      });
      return;
    }
    final rawWeight = _fontWeightController.text.trim();
    final weight = rawWeight.isEmpty
        ? '400'
        : StackiCustomFont.sanitizeWeight(rawWeight);
    if (weight == null) {
      setState(() {
        _fontError =
            'Weight must be 100–900, normal, bold, or a range like 100 900.';
      });
      return;
    }
    ref
        .read(designTokenSetProvider.notifier)
        .upsertCustomFont(
          StackiCustomFont(
            family: family,
            sourceUrl: sourceUrl,
            weight: weight,
          ),
        );
    _fontFamilyController.clear();
    _fontUrlController.clear();
    _fontWeightController.text = '400';
    setState(() => _fontError = null);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final tokenSet = ref.watch(designTokenSetProvider);
    final project = tokenSet.stackiProject;
    final notifier = ref.read(designTokenSetProvider.notifier);
    final guides = ref.watch(stackiGuidesVisibleProvider);
    final multiFrame = ref.watch(stackiMultiFrameProvider);

    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _PanelSectionLabel('Stylesheet variables'),
          TextField(
            key: const ValueKey('atelier-project-css-import'),
            controller: _cssController,
            enabled: !widget.readOnly,
            maxLines: 4,
            decoration: const InputDecoration(
              isDense: true,
              hintText: ':root { --brand: #3366FF; }',
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Row(
            children: [
              Expanded(
                child: UiButton(
                  key: const ValueKey('atelier-project-import'),
                  onPressed: widget.readOnly ? null : _import,
                  variant: UiButtonVariant.primary,
                  size: UiButtonSize.sm,
                  child: const Text('Import variables'),
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              _CountBadge(count: project.stylesheetVariables.length),
            ],
          ),
          if (_importMessage != null)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xs),
              child: Text(
                _importMessage!,
                style: TextStyle(
                  color: tokens.textMuted,
                  fontSize: AppTypography.metadataSize,
                ),
              ),
            ),
          if (project.stylesheetVariables.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xs),
            for (final entry in project.stylesheetVariables.entries.take(8))
              _PanelRow(
                keyId: 'atelier-project-var-${entry.key}',
                icon: LucideIcons.variable,
                label: '${entry.key}: ${entry.value}',
                monospace: true,
              ),
            if (project.stylesheetVariables.length > 8)
              Padding(
                padding: const EdgeInsets.only(
                  top: AppSpacing.xxs,
                  left: AppSpacing.xs,
                ),
                child: Text(
                  '+ ${project.stylesheetVariables.length - 8} more in Variables.',
                  style: TextStyle(
                    color: tokens.textMuted,
                    fontSize: AppTypography.metadataSize,
                  ),
                ),
              ),
          ],
          const Divider(height: AppSpacing.lg),
          _PanelSectionLabel('Breakpoints'),
          UiSelect<StackiBreakpointContext>(
            label: 'Breakpoint',
            items: {
              for (final bp in StackiBreakpointContext.values) bp.label: bp,
            },
            value: _breakpoint,
            onChanged: (value) {
              if (value == null) return;
              setState(() => _breakpoint = value);
              final existing = project.breakpointLabelOf(value.name);
              _labelController.text = existing ?? '';
              if (value.minWidthPx != null) {
                _minController.text = '${value.minWidthPx!.round()}';
              }
              if (value.maxWidthPx != null) {
                _maxController.text = '${value.maxWidthPx!.round()}';
              }
            },
          ),
          const SizedBox(height: AppSpacing.xs),
          TextField(
            key: const ValueKey('atelier-project-bp-label'),
            controller: _labelController,
            enabled: !widget.readOnly,
            decoration: const InputDecoration(
              isDense: true,
              hintText: 'Display label (optional)',
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: const ValueKey('atelier-project-bp-min'),
                  controller: _minController,
                  enabled: !widget.readOnly,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    isDense: true,
                    hintText: 'Min px',
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: TextField(
                  key: const ValueKey('atelier-project-bp-max'),
                  controller: _maxController,
                  enabled: !widget.readOnly,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    isDense: true,
                    hintText: 'Max px',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Row(
            children: [
              Expanded(
                child: UiButton(
                  key: const ValueKey('atelier-project-bp-save'),
                  onPressed: widget.readOnly ? null : _saveBreakpoint,
                  variant: UiButtonVariant.outline,
                  size: UiButtonSize.sm,
                  child: const Text('Save breakpoint display'),
                ),
              ),
            ],
          ),
          const Divider(height: AppSpacing.lg),
          _PanelSectionLabel('Kept selectors'),
          if (project.selectorKeepList.isEmpty)
            const _PanelEmptyState(
              icon: LucideIcons.pin,
              message:
                  'No selectors pinned yet. Pin them from the '
                  'Selectors panel.',
            )
          else
            for (final selector in project.selectorKeepList.take(12))
              _PanelRow(
                keyId: 'atelier-project-keep-$selector',
                icon: LucideIcons.pin,
                label: selector,
                monospace: true,
                trailingAction: _PanelRowAction(
                  keyId: 'atelier-project-unkeep-$selector',
                  icon: LucideIcons.pinOff,
                  tooltip: 'Unpin selector',
                  enabled: !widget.readOnly,
                  onTap: () => notifier.unkeepSelector(selector),
                ),
              ),
          const Divider(height: AppSpacing.lg),
          Column(
            key: const ValueKey('atelier-project-custom-fonts'),
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _PanelSectionLabel('Custom fonts'),
              UiTextField(
                key: const ValueKey('atelier-project-font-family'),
                controller: _fontFamilyController,
                enabled: !widget.readOnly,
                label: 'Font family',
                hint: 'e.g. Instrument Serif',
                onChanged: (_) {
                  if (_fontError != null) setState(() => _fontError = null);
                },
              ),
              const SizedBox(height: AppSpacing.xs),
              UiTextField(
                key: const ValueKey('atelier-project-font-url'),
                controller: _fontUrlController,
                enabled: !widget.readOnly,
                label: 'Font URL',
                hint: 'https://.../font.woff2 or /fonts/...',
                onChanged: (_) {
                  if (_fontError != null) setState(() => _fontError = null);
                },
              ),
              const SizedBox(height: AppSpacing.xs),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: UiTextField(
                      key: const ValueKey('atelier-project-font-weight'),
                      controller: _fontWeightController,
                      enabled: !widget.readOnly,
                      label: 'Weight',
                      hint: '400',
                      onChanged: (_) {
                        if (_fontError != null) {
                          setState(() => _fontError = null);
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  UiButton(
                    key: const ValueKey('atelier-project-font-add'),
                    onPressed: widget.readOnly ? null : _addCustomFont,
                    variant: UiButtonVariant.outline,
                    size: UiButtonSize.sm,
                    child: const Text('Add font'),
                  ),
                ],
              ),
              if (_fontError != null)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.xs),
                  child: Text(
                    _fontError!,
                    style: TextStyle(
                      color: tokens.danger,
                      fontSize: AppTypography.metadataSize,
                    ),
                  ),
                ),
              if (project.customFonts.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.xs),
                for (var i = 0; i < project.customFonts.length; i++)
                  _PanelRow(
                    keyId: 'atelier-project-font-row-$i',
                    icon: LucideIcons.type,
                    label:
                        '${project.customFonts[i].family} (${project.customFonts[i].weight})',
                    trailingAction: _PanelRowAction(
                      keyId: 'atelier-project-font-remove-$i',
                      icon: LucideIcons.trash2,
                      tooltip: 'Remove font',
                      enabled: !widget.readOnly,
                      onTap: () => notifier.removeCustomFont(
                        project.customFonts[i].family,
                        project.customFonts[i].weight,
                        project.customFonts[i].style,
                      ),
                    ),
                  ),
              ],
            ],
          ),
          const Divider(height: AppSpacing.lg),
          _PanelSectionLabel('Canvas chrome'),
          UiSwitch(
            key: const ValueKey('atelier-project-guides'),
            value: guides,
            enabled: true,
            semanticsLabel: 'Show column guides',
            label: const Text('Column guides'),
            onChange: (v) =>
                ref.read(stackiGuidesVisibleProvider.notifier).state = v,
          ),
          const SizedBox(height: AppSpacing.xs),
          UiSwitch(
            key: const ValueKey('atelier-project-multi-frame'),
            value: multiFrame,
            enabled: true,
            semanticsLabel: 'Multi-frame outlines',
            label: const Text('Multi-frame outlines'),
            onChange: (v) =>
                ref.read(stackiMultiFrameProvider.notifier).state = v,
          ),
          if (widget.readOnly)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xs),
              child: Text(
                'Inspecting — project config writes are disabled; '
                'chrome toggles still work.',
                style: TextStyle(
                  color: tokens.textMuted,
                  fontSize: AppTypography.metadataSize,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Audit follower (merge plan, batch 5): strictly read-only
/// [PageAudit] findings grouped by severity, then rule. Row tap on
/// a node-bound issue selects + zooms (surface callback).
class AtelierAuditPanel extends ConsumerStatefulWidget {
  /// Focuses the issue's node (surface: select + zoomToNode).
  final ValueChanged<String> onFocusNode;

  /// Active page for page-level SEO / JSON-LD audit rules (optional).
  final CanvasPage? activePage;

  const AtelierAuditPanel({
    super.key,
    required this.onFocusNode,
    this.activePage,
  });

  @override
  ConsumerState<AtelierAuditPanel> createState() => _AtelierAuditPanelState();
}

class _AtelierAuditPanelState extends ConsumerState<AtelierAuditPanel> {
  // Security review (Batch 5 follow-up): PageAudit.audit is an O(n)
  // scan over every node's stored CSS; recomputing it on every build
  // (hover, follower animation, parent rebuild) stalls the frame on
  // large documents. Memoize keyed on input IDENTITY — Riverpod
  // replaces the list/set/manifest instances on change, so identical
  // instances mean identical inputs.
  List<CanvasNode>? _cachedNodes;
  DesignTokenSet? _cachedTokenSet;
  DocumentAssetManifest? _cachedManifest;
  CanvasPage? _cachedActivePage;
  List<PageAuditIssue>? _cachedIssues;
  PageAuditSeverity? _severityFilter;

  List<PageAuditIssue> _issuesFor(
    List<CanvasNode> nodes,
    DesignTokenSet tokenSet,
    DocumentAssetManifest manifest,
    CanvasPage? activePage,
  ) {
    if (identical(_cachedNodes, nodes) &&
        identical(_cachedTokenSet, tokenSet) &&
        identical(_cachedManifest, manifest) &&
        identical(_cachedActivePage, activePage) &&
        _cachedIssues != null) {
      return _cachedIssues!;
    }
    final issues = PageAudit.audit(
      nodes: nodes,
      tokenSet: tokenSet,
      manifest: manifest,
      activePage: activePage,
    );
    _cachedNodes = nodes;
    _cachedTokenSet = tokenSet;
    _cachedManifest = manifest;
    _cachedActivePage = activePage;
    _cachedIssues = issues;
    return issues;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final nodes = ref.watch(documentNodesProvider);
    final tokenSet = ref.watch(designTokenSetProvider);
    final manifest = ref.watch(documentAssetsProvider);
    final issues = _issuesFor(nodes, tokenSet, manifest, widget.activePage);

    final errors = issues
        .where((i) => i.severity == PageAuditSeverity.error)
        .toList();
    final warnings = issues
        .where((i) => i.severity == PageAuditSeverity.warning)
        .toList();
    final infos = issues
        .where((i) => i.severity == PageAuditSeverity.info)
        .toList();

    Widget group(String title, List<PageAuditIssue> items) {
      if (items.isEmpty) return const SizedBox.shrink();
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _PanelSectionLabel('$title (${items.length})'),
          for (final issue in items)
            _PanelRow(
              keyId: 'atelier-audit-${issue.id}',
              icon: _iconForIssue(issue),
              label: issue.message,
              subtitle: issue.suggestion,
              enabled: issue.nodeId != null,
              onTap: issue.nodeId == null
                  ? null
                  : () => widget.onFocusNode(issue.nodeId!),
            ),
          const SizedBox(height: AppSpacing.sm),
        ],
      );
    }

    final showErrors =
        _severityFilter == null || _severityFilter == PageAuditSeverity.error;
    final showWarnings =
        _severityFilter == null || _severityFilter == PageAuditSeverity.warning;
    final showInfos =
        _severityFilter == null || _severityFilter == PageAuditSeverity.info;
    final hasFilteredIssues =
        (showErrors && errors.isNotEmpty) ||
        (showWarnings && warnings.isNotEmpty) ||
        (showInfos && infos.isNotEmpty);

    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${issues.length} finding(s)',
                  style: TextStyle(
                    color: tokens.text,
                    fontSize: AppTypography.bodySmallSize,
                    fontWeight: FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xxs,
            children: [
              _PanelFilterPill(
                key: const ValueKey('atelier-audit-filter-all'),
                label: 'All (${issues.length})',
                selected: _severityFilter == null,
                onTap: () => setState(() => _severityFilter = null),
              ),
              _PanelFilterPill(
                key: const ValueKey('atelier-audit-filter-error'),
                label: 'Errors (${errors.length})',
                selected: _severityFilter == PageAuditSeverity.error,
                onTap: () =>
                    setState(() => _severityFilter = PageAuditSeverity.error),
              ),
              _PanelFilterPill(
                key: const ValueKey('atelier-audit-filter-warning'),
                label: 'Warnings (${warnings.length})',
                selected: _severityFilter == PageAuditSeverity.warning,
                onTap: () =>
                    setState(() => _severityFilter = PageAuditSeverity.warning),
              ),
              _PanelFilterPill(
                key: const ValueKey('atelier-audit-filter-info'),
                label: 'Info (${infos.length})',
                selected: _severityFilter == PageAuditSeverity.info,
                onTap: () =>
                    setState(() => _severityFilter = PageAuditSeverity.info),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          if (!hasFilteredIssues)
            _PanelEmptyState(
              icon: LucideIcons.shieldCheck,
              message: issues.isEmpty
                  ? 'No findings. This page passes the audit checks.'
                  : 'No findings match this severity filter.',
            )
          else ...[
            if (showErrors) group('Errors', errors),
            if (showWarnings) group('Warnings', warnings),
            if (showInfos) group('Info', infos),
          ],
          const Divider(height: AppSpacing.lg),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
            child: Text(
              'Accessibility checks run on the same engine as the '
              'board checker. Tap a finding to select the element.',
              style: TextStyle(
                color: tokens.textMuted,
                fontSize: AppTypography.metadataSize,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }

  static IconData _iconForIssue(PageAuditIssue issue) =>
      switch (issue.severity) {
        PageAuditSeverity.error => LucideIcons.circleAlert,
        PageAuditSeverity.warning => LucideIcons.triangleAlert,
        PageAuditSeverity.info => LucideIcons.info,
      };
}

/// Help follower (merge plan, batch 5): Atelier shortcuts from the
/// command catalog (no fake chat) + the full shortcut dialog.
class AtelierHelpPanel extends ConsumerWidget {
  /// Opens the full keyboard-shortcut dialog (surface).
  final VoidCallback onOpenShortcutHelp;

  const AtelierHelpPanel({super.key, required this.onOpenShortcutHelp});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.appTokens;
    const rows = <({String label, String keys})>[
      (label: 'Open Insert panel', keys: '+'),
      (label: 'Open feature panel', keys: 'Dock buttons'),
      (label: 'Close panel', keys: 'Esc'),
      (label: 'Command palette', keys: 'F2 / Ctrl+E'),
      (label: 'Style tab', keys: 'S'),
      (label: 'Settings tab', keys: 'D'),
      (label: 'Interactions tab', keys: 'I'),
      (label: 'Create component', keys: 'Ctrl+Shift+A'),
      (label: 'Focus style panel', keys: 'Ctrl/Cmd+Enter'),
      (label: 'Device contexts', keys: '1–5'),
      (label: 'Toggle guides', keys: 'Shift+G'),
      (label: 'Reveal section', keys: 'Shift+Click element'),
    ];
    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _PanelSectionLabel('Atelier shortcuts'),
          for (final row in rows)
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.xs,
                vertical: AppSpacing.xxs,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      row.label,
                      style: TextStyle(
                        color: tokens.text,
                        fontSize: AppTypography.bodySmallSize,
                      ),
                    ),
                  ),
                  Text(
                    row.keys,
                    style: TextStyle(
                      color: tokens.textMuted,
                      fontSize: AppTypography.metadataSize,
                      fontWeight: FontWeight.w600,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
          const Divider(height: AppSpacing.lg),
          Row(
            children: [
              Expanded(
                child: UiButton(
                  key: const ValueKey('atelier-help-open-shortcuts'),
                  onPressed: onOpenShortcutHelp,
                  variant: UiButtonVariant.outline,
                  size: UiButtonSize.sm,
                  child: const Text('All keyboard shortcuts'),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
            child: Text(
              'Shortcuts work while the canvas has focus. Text '
              'fields keep their own keys.',
              style: TextStyle(
                color: tokens.textMuted,
                fontSize: AppTypography.metadataSize,
                height: 1.35,
              ),
            ),
          ),
        ],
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

class _AssetDetailsDialog extends StatefulWidget {
  final DocumentAsset asset;

  const _AssetDetailsDialog({required this.asset});

  @override
  State<_AssetDetailsDialog> createState() => _AssetDetailsDialogState();
}

class _AssetDetailsDialogState extends State<_AssetDetailsDialog> {
  late final TextEditingController _altController = TextEditingController(
    text: widget.asset.metadata['alt']?.toString() ?? '',
  );
  late final TextEditingController _folderController = TextEditingController(
    text: widget.asset.folderId ?? '',
  );

  @override
  void dispose() {
    _altController.dispose();
    _folderController.dispose();
    super.dispose();
  }

  void _save() {
    Navigator.of(context).pop((
      alt: _altController.text.trim(),
      folder: _folderController.text.trim(),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return UiDialog(
      key: const ValueKey('atelier-asset-details-dialog'),
      semanticsLabel: 'Asset details',
      constraints: const BoxConstraints(maxWidth: 400),
      builder: (dialogContext, style) => SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Asset details', style: style.titleTextStyle),
            const SizedBox(height: AppSpacing.xxs),
            Text(
              widget.asset.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: tokens.textMuted,
                fontSize: AppTypography.metadataSize,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            UiTextField(
              key: const ValueKey('atelier-asset-alt-input'),
              label: 'Alt text',
              hint: 'Describe this asset for screen readers',
              controller: _altController,
              onSubmitted: (_) => _save(),
            ),
            const SizedBox(height: AppSpacing.md),
            UiTextField(
              key: const ValueKey('atelier-asset-folder-input'),
              label: 'Folder',
              hint: 'e.g. Hero, Icons',
              controller: _folderController,
              onSubmitted: (_) => _save(),
            ),
            const SizedBox(height: AppSpacing.lg),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                UiButton(
                  key: const ValueKey('atelier-asset-details-cancel'),
                  variant: UiButtonVariant.ghost,
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('Cancel'),
                ),
                const SizedBox(width: AppSpacing.xs),
                UiButton(
                  key: const ValueKey('atelier-asset-details-save'),
                  variant: UiButtonVariant.primary,
                  onPressed: _save,
                  child: const Text('Save'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ExpandedCodePreviewDialog extends StatefulWidget {
  final String code;
  final VoidCallback onCopy;

  const _ExpandedCodePreviewDialog({required this.code, required this.onCopy});

  @override
  State<_ExpandedCodePreviewDialog> createState() =>
      _ExpandedCodePreviewDialogState();
}

class _ExpandedCodePreviewDialogState
    extends State<_ExpandedCodePreviewDialog> {
  int _tab = 0; // 0 = Full, 1 = HTML, 2 = CSS

  String get _displayCode {
    if (_tab == 0) return widget.code;
    final styleMatch = RegExp(
      r'<style[^>]*>([\s\S]*?)</style>',
    ).firstMatch(widget.code);
    if (_tab == 2) {
      return styleMatch?.group(1)?.trim() ?? '/* No embedded <style> block */';
    }
    return widget.code
        .replaceAll(RegExp(r'<style[^>]*>[\s\S]*?</style>'), '')
        .trim();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return UiDialog(
      key: const ValueKey('atelier-expanded-code-dialog'),
      semanticsLabel: 'Expanded HTML & CSS preview',
      constraints: const BoxConstraints(maxWidth: 720, maxHeight: 560),
      builder: (dialogContext, style) => Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'HTML & CSS Preview',
                    style: style.titleTextStyle,
                  ),
                ),
                UiButton(
                  key: const ValueKey('atelier-expanded-code-copy'),
                  variant: UiButtonVariant.outline,
                  size: UiButtonSize.sm,
                  prefix: const Icon(LucideIcons.copy, size: 14),
                  onPressed: widget.onCopy,
                  child: const Text('Copy all'),
                ),
                const SizedBox(width: AppSpacing.xs),
                UiButton(
                  key: const ValueKey('atelier-expanded-code-close'),
                  variant: UiButtonVariant.ghost,
                  size: UiButtonSize.sm,
                  iconOnly: true,
                  semanticsLabel: 'Close code preview',
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Icon(LucideIcons.x, size: 16),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.xs,
              children: [
                _PanelFilterPill(
                  key: const ValueKey('atelier-expanded-code-tab-full'),
                  label: 'Full Document',
                  selected: _tab == 0,
                  onTap: () => setState(() => _tab = 0),
                ),
                _PanelFilterPill(
                  key: const ValueKey('atelier-expanded-code-tab-html'),
                  label: 'HTML',
                  selected: _tab == 1,
                  onTap: () => setState(() => _tab = 1),
                ),
                _PanelFilterPill(
                  key: const ValueKey('atelier-expanded-code-tab-css'),
                  label: 'CSS',
                  selected: _tab == 2,
                  onTap: () => setState(() => _tab = 2),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(AppSpacing.sm),
                decoration: BoxDecoration(
                  color: tokens.panel,
                  borderRadius: BorderRadius.circular(tokens.controlRadius),
                  border: Border.all(
                    color: tokens.panelBorder,
                    width: AppBorder.thin,
                  ),
                ),
                child: SingleChildScrollView(
                  child: SelectionArea(
                    child: Text(
                      _displayCode,
                      style: AppTypography.mono(
                        context,
                        fontSize: 11.5,
                        color: tokens.text,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> _showAtelierToolDialog(
  BuildContext context, {
  required String title,
  required Key dialogKey,
  required Widget child,
}) {
  return showUiDialog<void>(
    context: context,
    builder: (dialogContext) => UiDialog(
      key: dialogKey,
      semanticsLabel: title,
      constraints: const BoxConstraints(maxWidth: 560, maxHeight: 620),
      builder: (innerContext, style) => Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text(title, style: style.titleTextStyle)),
                UiButton(
                  key: ValueKey('${dialogKey.toString()}-close'),
                  variant: UiButtonVariant.ghost,
                  size: UiButtonSize.sm,
                  iconOnly: true,
                  semanticsLabel: 'Close $title',
                  onPressed: () => Navigator.of(innerContext).pop(),
                  child: const Icon(LucideIcons.x, size: 16),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Flexible(child: child),
          ],
        ),
      ),
    ),
  );
}

String _resolveAtelierProjectId(WidgetRef ref, String? explicitProjectId) {
  final explicit = explicitProjectId?.trim();
  if (explicit != null && explicit.isNotEmpty) return explicit;
  final tabProject = ref.watch(activeDocumentTabProvider)?.projectId.trim();
  if (tabProject != null && tabProject.isNotEmpty) return tabProject;
  return 'local-atelier-project';
}

String _slugifyAtelierLabel(String raw) {
  return raw
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9_-]+'), '-')
      .replaceAll(RegExp(r'-{2,}'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
}

/// Atelier CMS Collections manager panel (`atelier-cms-panel`).
///
/// Lists, creates, edits, and deletes [VarianCollection] schemas and their
/// [VarianCollectionEntry] items (with Draft/Published toggle) backed by
/// [atelierCmsRepositoryProvider].
class AtelierCmsCollectionsPanel extends ConsumerStatefulWidget {
  final String? projectId;
  final bool readOnly;
  final VoidCallback? onDataChanged;

  const AtelierCmsCollectionsPanel({
    super.key,
    this.projectId,
    this.readOnly = false,
    this.onDataChanged,
  });

  @override
  ConsumerState<AtelierCmsCollectionsPanel> createState() =>
      _AtelierCmsCollectionsPanelState();
}

class _AtelierCmsCollectionsPanelState
    extends ConsumerState<AtelierCmsCollectionsPanel> {
  List<AtelierCmsCollectionRecord> _collections = const [];
  List<AtelierCmsItemRecord> _items = const [];
  String? _selectedCollectionId;
  bool _loadingCollections = false;
  bool _loadingItems = false;
  bool _saving = false;
  String? _error;
  String? _notice;

  // Collection editor state.
  bool _showCollectionForm = false;
  String? _editingCollectionId;
  bool _slugTouched = false;
  final TextEditingController _collectionTitleController =
      TextEditingController();
  final TextEditingController _collectionSlugController =
      TextEditingController();
  final TextEditingController _collectionFieldsController =
      TextEditingController(text: 'title, summary, body');

  // Item editor state.
  bool _showItemForm = false;
  String? _editingItemId;
  bool _itemSlugTouched = false;
  bool _itemPublished = true;
  final TextEditingController _itemSlugController = TextEditingController();
  final Map<String, TextEditingController> _itemFieldControllers = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_loadCollections());
    });
  }

  @override
  void dispose() {
    _collectionTitleController.dispose();
    _collectionSlugController.dispose();
    _collectionFieldsController.dispose();
    _itemSlugController.dispose();
    for (final ctrl in _itemFieldControllers.values) {
      ctrl.dispose();
    }
    super.dispose();
  }

  String _currentProjectId() {
    final explicit = widget.projectId?.trim();
    if (explicit != null && explicit.isNotEmpty) return explicit;
    final tabId = ref.read(activeDocumentTabProvider)?.projectId.trim();
    if (tabId != null && tabId.isNotEmpty) return tabId;
    return 'local-atelier-project';
  }

  AtelierCmsCollectionRecord? get _selectedCollection {
    for (final col in _collections) {
      if (col.id == _selectedCollectionId) return col;
    }
    return null;
  }

  void _syncItemFieldControllers(
    VarianCollection collection, {
    Map<String, dynamic> initialValues = const {},
  }) {
    final validNames = collection.fields.map((f) => f.name).toSet();
    final staleKeys = _itemFieldControllers.keys
        .where((k) => !validNames.contains(k))
        .toList(growable: false);
    for (final key in staleKeys) {
      _itemFieldControllers.remove(key)?.dispose();
    }
    for (final field in collection.fields) {
      final ctrl = _itemFieldControllers.putIfAbsent(
        field.name,
        TextEditingController.new,
      );
      ctrl.text = initialValues[field.name]?.toString() ?? '';
    }
  }

  Future<void> _loadCollections({String? selectId}) async {
    setState(() {
      _loadingCollections = true;
      _error = null;
    });
    try {
      final repo = ref.read(atelierCmsRepositoryProvider);
      final list = await repo.listCollections(_currentProjectId());
      if (!mounted) return;
      final nextSelected = selectId ?? _selectedCollectionId;
      final resolvedSelected = list.any((c) => c.id == nextSelected)
          ? nextSelected
          : list.firstOrNull?.id;
      setState(() {
        _collections = list;
        _selectedCollectionId = resolvedSelected;
        _loadingCollections = false;
      });
      if (resolvedSelected != null) {
        await _loadItems(resolvedSelected);
      } else if (mounted) {
        setState(() => _items = const []);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingCollections = false;
        _error = 'Failed to load CMS collections: $e';
      });
    }
  }

  Future<void> _loadItems(String collectionId) async {
    setState(() {
      _loadingItems = true;
      _error = null;
    });
    try {
      final repo = ref.read(atelierCmsRepositoryProvider);
      final items = await repo.listItems(
        projectId: _currentProjectId(),
        collectionId: collectionId,
      );
      if (!mounted) return;
      setState(() {
        _items = items;
        _loadingItems = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingItems = false;
        _error = 'Failed to load CMS items: $e';
      });
    }
  }

  void _openNewCollectionForm() {
    setState(() {
      _showCollectionForm = true;
      _editingCollectionId = null;
      _slugTouched = false;
      _collectionTitleController.clear();
      _collectionSlugController.clear();
      _collectionFieldsController.text = 'title, summary, body';
      _error = null;
    });
  }

  void _openEditCollectionForm(AtelierCmsCollectionRecord record) {
    setState(() {
      _showCollectionForm = true;
      _editingCollectionId = record.id;
      _slugTouched = true;
      _collectionTitleController.text = record.collection.title;
      _collectionSlugController.text = record.collection.slug;
      _collectionFieldsController.text = record.collection.fields
          .map((f) => f.name)
          .join(', ');
      _error = null;
    });
  }

  Future<void> _saveCollection() async {
    if (widget.readOnly || _saving) return;
    final title = _collectionTitleController.text.trim();
    final rawSlug = _collectionSlugController.text.trim();
    final slug = rawSlug.isNotEmpty ? rawSlug : _slugifyAtelierLabel(title);
    final rawFieldNames = _collectionFieldsController.text
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    if (rawFieldNames.isEmpty) {
      rawFieldNames.add('title');
    }
    final fields = <VarianCollectionField>[
      for (var i = 0; i < rawFieldNames.length; i++)
        VarianCollectionField(
          name: rawFieldNames[i],
          type: 'string',
          required: i == 0,
        ),
    ];
    final collection = VarianCollection(
      slug: slug,
      title: title,
      fields: fields,
      source: const VarianCollectionSource(
        kind: VarianCollectionSourceKind.local,
      ),
    );
    final errors = collection.validate();
    if (errors.isNotEmpty) {
      setState(() => _error = errors.first);
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final repo = ref.read(atelierCmsRepositoryProvider);
      final result = await repo.saveCollection(
        projectId: _currentProjectId(),
        id: _editingCollectionId,
        collection: collection,
      );
      if (!mounted) return;
      setState(() {
        _saving = false;
        _showCollectionForm = false;
        _editingCollectionId = null;
        _notice = result.notice ?? 'Saved collection "${collection.title}".';
      });
      widget.onDataChanged?.call();
      await _loadCollections(selectId: result.value.id);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Could not save collection: $e';
      });
    }
  }

  Future<void> _deleteCollection(AtelierCmsCollectionRecord record) async {
    if (widget.readOnly || _saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final repo = ref.read(atelierCmsRepositoryProvider);
      await repo.deleteCollection(
        projectId: _currentProjectId(),
        collectionId: record.id,
      );
      if (!mounted) return;
      setState(() {
        _saving = false;
        _notice = 'Deleted collection "${record.name}".';
      });
      widget.onDataChanged?.call();
      await _loadCollections();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Could not delete collection: $e';
      });
    }
  }

  void _openNewItemForm(AtelierCmsCollectionRecord collection) {
    _syncItemFieldControllers(collection.collection);
    setState(() {
      _showItemForm = true;
      _editingItemId = null;
      _itemSlugTouched = false;
      _itemPublished = true;
      _itemSlugController.clear();
      _error = null;
    });
  }

  void _openEditItemForm(
    AtelierCmsCollectionRecord collection,
    AtelierCmsItemRecord item,
  ) {
    _syncItemFieldControllers(
      collection.collection,
      initialValues: item.entry.values,
    );
    setState(() {
      _showItemForm = true;
      _editingItemId = item.id;
      _itemSlugTouched = true;
      _itemPublished = item.isPublished;
      _itemSlugController.text = item.slug;
      _error = null;
    });
  }

  Future<void> _saveItem() async {
    final collection = _selectedCollection;
    if (widget.readOnly || _saving || collection == null) return;
    final values = <String, dynamic>{};
    for (final field in collection.collection.fields) {
      values[field.name] = _itemFieldControllers[field.name]?.text.trim() ?? '';
    }
    final firstFieldValue = collection.collection.fields.isNotEmpty
        ? (values[collection.collection.fields.first.name]?.toString() ?? '')
        : '';
    final rawSlug = _itemSlugController.text.trim();
    final slug = rawSlug.isNotEmpty
        ? rawSlug
        : _slugifyAtelierLabel(firstFieldValue);
    if (slug.isEmpty) {
      setState(() => _error = 'Enter a valid item slug.');
      return;
    }
    final entry = VarianCollectionEntry(
      id: _editingItemId ?? slug,
      values: values,
      draft: !_itemPublished,
    );
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final repo = ref.read(atelierCmsRepositoryProvider);
      final result = await repo.saveItem(
        projectId: _currentProjectId(),
        collectionId: collection.id,
        id: _editingItemId,
        slug: slug,
        entry: entry,
        schema: collection.collection,
      );
      if (!mounted) return;
      setState(() {
        _saving = false;
        _showItemForm = false;
        _editingItemId = null;
        _notice =
            result.notice ??
            'Saved "$slug" (${_itemPublished ? 'Published' : 'Draft'}).';
      });
      widget.onDataChanged?.call();
      await _loadItems(collection.id);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Could not save CMS item: $e';
      });
    }
  }

  Future<void> _toggleItemPublished(AtelierCmsItemRecord item) async {
    final collection = _selectedCollection;
    if (widget.readOnly || _saving || collection == null) return;
    final nextEntry = VarianCollectionEntry(
      id: item.id,
      values: item.entry.values,
      draft: !item.entry.draft,
    );
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final repo = ref.read(atelierCmsRepositoryProvider);
      await repo.saveItem(
        projectId: _currentProjectId(),
        collectionId: collection.id,
        id: item.id,
        slug: item.slug,
        entry: nextEntry,
      );
      if (!mounted) return;
      setState(() {
        _saving = false;
        _notice = nextEntry.draft
            ? 'Moved "${item.slug}" to Draft.'
            : 'Published "${item.slug}".';
      });
      widget.onDataChanged?.call();
      await _loadItems(collection.id);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Could not update item status: $e';
      });
    }
  }

  Future<void> _deleteItem(AtelierCmsItemRecord item) async {
    final collection = _selectedCollection;
    if (widget.readOnly || _saving || collection == null) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final repo = ref.read(atelierCmsRepositoryProvider);
      await repo.deleteItem(
        projectId: _currentProjectId(),
        collectionId: collection.id,
        itemId: item.id,
      );
      if (!mounted) return;
      setState(() {
        _saving = false;
        _notice = 'Deleted "${item.slug}".';
      });
      widget.onDataChanged?.call();
      await _loadItems(collection.id);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Could not delete item: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final selected = _selectedCollection;
    _resolveAtelierProjectId(ref, widget.projectId);

    return SingleChildScrollView(
      key: const ValueKey('atelier-cms-panel'),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(child: _PanelSectionLabel('Collections')),
              _CountBadge(count: _collections.length),
              const SizedBox(width: AppSpacing.xs),
              UiButton(
                key: const ValueKey('atelier-cms-new-collection'),
                onPressed: widget.readOnly || _saving
                    ? null
                    : _openNewCollectionForm,
                variant: UiButtonVariant.primary,
                size: UiButtonSize.sm,
                prefix: const Icon(LucideIcons.plus, size: 14),
                child: const Text('New collection'),
              ),
            ],
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xs),
              child: Text(
                _error!,
                key: const ValueKey('atelier-cms-error'),
                style: TextStyle(
                  color: tokens.danger,
                  fontSize: AppTypography.metadataSize,
                ),
              ),
            ),
          if (_notice != null)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xs),
              child: Text(
                _notice!,
                key: const ValueKey('atelier-cms-notice'),
                style: TextStyle(
                  color: tokens.textMuted,
                  fontSize: AppTypography.metadataSize,
                ),
              ),
            ),
          if (_showCollectionForm) ...[
            const SizedBox(height: AppSpacing.sm),
            Container(
              key: const ValueKey('atelier-cms-collection-form'),
              padding: const EdgeInsets.all(AppSpacing.sm),
              decoration: BoxDecoration(
                color: tokens.panel,
                borderRadius: BorderRadius.circular(tokens.controlRadius),
                border: Border.all(
                  color: tokens.panelBorder,
                  width: AppBorder.thin,
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  UiTextField(
                    key: const ValueKey('atelier-cms-collection-title'),
                    controller: _collectionTitleController,
                    label: 'Collection title',
                    hint: 'e.g. Blog Posts',
                    enabled: !widget.readOnly && !_saving,
                    onChanged: (value) {
                      if (!_slugTouched) {
                        _collectionSlugController.text = _slugifyAtelierLabel(
                          value,
                        );
                      }
                    },
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  UiTextField(
                    key: const ValueKey('atelier-cms-collection-slug'),
                    controller: _collectionSlugController,
                    label: 'Slug',
                    hint: 'e.g. blog-posts',
                    enabled: !widget.readOnly && !_saving,
                    onChanged: (_) => _slugTouched = true,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  UiTextField(
                    key: const ValueKey('atelier-cms-collection-fields'),
                    controller: _collectionFieldsController,
                    label: 'Fields (comma-separated)',
                    hint: 'title, summary, body',
                    enabled: !widget.readOnly && !_saving,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      UiButton(
                        key: const ValueKey('atelier-cms-collection-cancel'),
                        variant: UiButtonVariant.ghost,
                        size: UiButtonSize.sm,
                        onPressed: () =>
                            setState(() => _showCollectionForm = false),
                        child: const Text('Cancel'),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      UiButton(
                        key: const ValueKey('atelier-cms-collection-save'),
                        variant: UiButtonVariant.primary,
                        size: UiButtonSize.sm,
                        onPressed: widget.readOnly || _saving
                            ? null
                            : _saveCollection,
                        child: Text(
                          _editingCollectionId == null
                              ? 'Create collection'
                              : 'Save collection',
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.xs),
          if (_loadingCollections)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
              child: Center(child: UiLinearProgressIndicator()),
            )
          else if (_collections.isEmpty)
            const _PanelEmptyState(
              icon: LucideIcons.database,
              message:
                  'No CMS collections yet. Create one to bind dynamic routes and collection lists.',
            )
          else
            for (final col in _collections)
              _PanelRow(
                keyId: 'atelier-cms-collection-${col.slug}',
                icon: LucideIcons.database,
                label: col.name,
                subtitle:
                    '/${col.slug} · ${col.collection.fields.length} field(s)',
                selected: col.id == _selectedCollectionId,
                onTap: () {
                  setState(() {
                    _selectedCollectionId = col.id;
                    _showItemForm = false;
                  });
                  unawaited(_loadItems(col.id));
                },
                trailingAction: widget.readOnly
                    ? null
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _PanelRowAction(
                            keyId: 'atelier-cms-collection-edit-${col.slug}',
                            icon: LucideIcons.pencil,
                            tooltip: 'Edit collection',
                            onTap: () => _openEditCollectionForm(col),
                          ),
                          _PanelRowAction(
                            keyId: 'atelier-cms-collection-delete-${col.slug}',
                            icon: LucideIcons.trash2,
                            tooltip: 'Delete collection',
                            onTap: () => _deleteCollection(col),
                          ),
                        ],
                      ),
              ),
          if (selected != null) ...[
            const Divider(height: AppSpacing.lg),
            Row(
              children: [
                Expanded(child: _PanelSectionLabel('${selected.name} items')),
                _CountBadge(count: _items.length),
                const SizedBox(width: AppSpacing.xs),
                UiButton(
                  key: const ValueKey('atelier-cms-new-item'),
                  onPressed: widget.readOnly || _saving
                      ? null
                      : () => _openNewItemForm(selected),
                  variant: UiButtonVariant.outline,
                  size: UiButtonSize.sm,
                  prefix: const Icon(LucideIcons.plus, size: 14),
                  child: const Text('New item'),
                ),
              ],
            ),
            if (_showItemForm) ...[
              const SizedBox(height: AppSpacing.sm),
              Container(
                key: const ValueKey('atelier-cms-item-form'),
                padding: const EdgeInsets.all(AppSpacing.sm),
                decoration: BoxDecoration(
                  color: tokens.panel,
                  borderRadius: BorderRadius.circular(tokens.controlRadius),
                  border: Border.all(
                    color: tokens.panelBorder,
                    width: AppBorder.thin,
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < selected.collection.fields.length; i++)
                      Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                        child: UiTextField(
                          key: ValueKey(
                            'atelier-cms-item-field-${selected.collection.fields[i].name}',
                          ),
                          controller: _itemFieldControllers.putIfAbsent(
                            selected.collection.fields[i].name,
                            TextEditingController.new,
                          ),
                          label: selected.collection.fields[i].name,
                          hint: selected.collection.fields[i].required
                              ? 'Required'
                              : 'Optional',
                          enabled: !widget.readOnly && !_saving,
                          onChanged: i == 0
                              ? (value) {
                                  if (!_itemSlugTouched) {
                                    _itemSlugController.text =
                                        _slugifyAtelierLabel(value);
                                  }
                                }
                              : null,
                        ),
                      ),
                    UiTextField(
                      key: const ValueKey('atelier-cms-item-slug'),
                      controller: _itemSlugController,
                      label: 'Item slug',
                      hint: 'e.g. hello-world',
                      enabled: !widget.readOnly && !_saving,
                      onChanged: (_) => _itemSlugTouched = true,
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    UiSwitch(
                      key: const ValueKey('atelier-cms-item-published'),
                      value: _itemPublished,
                      enabled: !widget.readOnly && !_saving,
                      semanticsLabel: 'Publish CMS item',
                      label: Text(_itemPublished ? 'Published' : 'Draft'),
                      onChange: (value) =>
                          setState(() => _itemPublished = value),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        UiButton(
                          key: const ValueKey('atelier-cms-item-cancel'),
                          variant: UiButtonVariant.ghost,
                          size: UiButtonSize.sm,
                          onPressed: () =>
                              setState(() => _showItemForm = false),
                          child: const Text('Cancel'),
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        UiButton(
                          key: const ValueKey('atelier-cms-item-save'),
                          variant: UiButtonVariant.primary,
                          size: UiButtonSize.sm,
                          onPressed: widget.readOnly || _saving
                              ? null
                              : _saveItem,
                          child: Text(
                            _editingItemId == null ? 'Add item' : 'Save item',
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.xs),
            if (_loadingItems)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: AppSpacing.sm),
                child: Center(child: UiLinearProgressIndicator()),
              )
            else if (_items.isEmpty)
              const _PanelEmptyState(
                icon: LucideIcons.fileText,
                message: 'No items in this collection yet.',
              )
            else
              for (final item in _items)
                _PanelRow(
                  keyId: 'atelier-cms-item-${item.slug}',
                  icon: LucideIcons.fileText,
                  label:
                      (item.entry.values['title']
                              ?.toString()
                              .trim()
                              .isNotEmpty ==
                          true)
                      ? item.entry.values['title'].toString().trim()
                      : item.slug,
                  subtitle: '/${selected.slug}/${item.slug}',
                  trailing: UiBadge(
                    item.isPublished ? 'Published' : 'Draft',
                    variant: item.isPublished
                        ? UiBadgeVariant.success
                        : UiBadgeVariant.outline,
                  ),
                  trailingAction: widget.readOnly
                      ? null
                      : Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _PanelRowAction(
                              keyId: 'atelier-cms-item-toggle-${item.slug}',
                              icon: item.isPublished
                                  ? LucideIcons.eye
                                  : LucideIcons.eyeOff,
                              tooltip: item.isPublished
                                  ? 'Move to draft'
                                  : 'Publish item',
                              selected: item.isPublished,
                              onTap: () => _toggleItemPublished(item),
                            ),
                            _PanelRowAction(
                              keyId: 'atelier-cms-item-edit-${item.slug}',
                              icon: LucideIcons.pencil,
                              tooltip: 'Edit item',
                              onTap: () => _openEditItemForm(selected, item),
                            ),
                            _PanelRowAction(
                              keyId: 'atelier-cms-item-delete-${item.slug}',
                              icon: LucideIcons.trash2,
                              tooltip: 'Delete item',
                              onTap: () => _deleteItem(item),
                            ),
                          ],
                        ),
                  onTap: widget.readOnly
                      ? null
                      : () => _openEditItemForm(selected, item),
                ),
          ],
        ],
      ),
    );
  }
}

/// Atelier Forms Inbox triage panel (`atelier-forms-inbox-panel`).
///
/// Views, filters (`new` / `read` / `archived` / `spam`), updates status, and
/// deletes form submissions backed by [atelierFormsRepositoryProvider].
class AtelierFormsInboxPanel extends ConsumerStatefulWidget {
  final String? projectId;
  final bool readOnly;
  final ExportFileSaver? fileSaver;
  final String? formSubmitEndpoint;

  const AtelierFormsInboxPanel({
    super.key,
    this.projectId,
    this.readOnly = false,
    this.fileSaver,
    this.formSubmitEndpoint,
  });

  @override
  ConsumerState<AtelierFormsInboxPanel> createState() =>
      _AtelierFormsInboxPanelState();
}

class _AtelierFormsInboxPanelState
    extends ConsumerState<AtelierFormsInboxPanel> {
  List<AtelierFormSubmission> _submissions = const [];
  AtelierFormSubmissionStatus? _statusFilter;
  bool _loading = false;
  bool _busy = false;
  String? _statusMessage;
  String? _error;

  String? get _resolvedFormEndpoint {
    final explicit = widget.formSubmitEndpoint?.trim();
    if (explicit != null && explicit.isNotEmpty) return explicit;
    return SupabaseAppConfig.atelierFormSubmitEndpoint;
  }

  Future<void> _copyEndpoint() async {
    final endpoint = _resolvedFormEndpoint;
    if (endpoint == null || endpoint.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: endpoint));
    if (!mounted) return;
    setState(() {
      _error = null;
      _statusMessage = 'Form endpoint copied to clipboard.';
    });
  }

  Future<void> _exportCsv(List<AtelierFormSubmission> items) async {
    if (items.isEmpty || _busy) return;
    try {
      final csv = AtelierFormsRepository.exportSubmissionsCsv(items);
      final bytes = Uint8List.fromList(utf8.encode(csv));
      final saver = widget.fileSaver ?? ExportFileSaver();
      final slug = _slugifyAtelierLabel(_currentProjectId());
      final fileName =
          '${slug.isEmpty ? 'atelier' : slug}-form-submissions.csv';
      final outcome = await saver.save(
        fileName: fileName,
        bytes: bytes,
        mimeType: 'text/csv',
        dialogTitle: 'Export Form Submissions CSV',
      );
      if (!mounted) return;
      setState(() {
        _error = null;
        _statusMessage = switch (outcome) {
          ExportSaveOutcome.saved =>
            'Exported ${items.length} submission(s) to $fileName.',
          ExportSaveOutcome.canceled => 'CSV export canceled.',
          ExportSaveOutcome.failed => 'Could not export CSV.',
        };
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'CSV export failed: $e');
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_loadSubmissions());
    });
  }

  String _currentProjectId() {
    final explicit = widget.projectId?.trim();
    if (explicit != null && explicit.isNotEmpty) return explicit;
    final tabId = ref.read(activeDocumentTabProvider)?.projectId.trim();
    if (tabId != null && tabId.isNotEmpty) return tabId;
    return 'local-atelier-project';
  }

  Future<void> _loadSubmissions() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final repo = ref.read(atelierFormsRepositoryProvider);
      final items = await repo.listSubmissions(_currentProjectId());
      if (!mounted) return;
      setState(() {
        _submissions = items;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Failed to load form submissions: $e';
      });
    }
  }

  Future<void> _updateStatus(
    AtelierFormSubmission submission,
    AtelierFormSubmissionStatus status,
  ) async {
    if (widget.readOnly || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final repo = ref.read(atelierFormsRepositoryProvider);
      await repo.updateStatus(
        projectId: _currentProjectId(),
        submissionId: submission.id,
        status: status,
      );
      if (!mounted) return;
      setState(() => _busy = false);
      await _loadSubmissions();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Could not update submission status: $e';
      });
    }
  }

  Future<void> _deleteSubmission(AtelierFormSubmission submission) async {
    if (widget.readOnly || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final repo = ref.read(atelierFormsRepositoryProvider);
      await repo.deleteSubmission(
        projectId: _currentProjectId(),
        submissionId: submission.id,
      );
      if (!mounted) return;
      setState(() => _busy = false);
      await _loadSubmissions();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Could not delete submission: $e';
      });
    }
  }

  UiBadgeVariant _badgeVariantForStatus(AtelierFormSubmissionStatus status) =>
      switch (status) {
        AtelierFormSubmissionStatus.newSubmission => UiBadgeVariant.info,
        AtelierFormSubmissionStatus.read => UiBadgeVariant.success,
        AtelierFormSubmissionStatus.archived => UiBadgeVariant.outline,
        AtelierFormSubmissionStatus.spam => UiBadgeVariant.warning,
      };

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    _resolveAtelierProjectId(ref, widget.projectId);

    int countFor(AtelierFormSubmissionStatus status) =>
        _submissions.where((s) => s.status == status).length;

    final filtered = _statusFilter == null
        ? _submissions
        : _submissions
              .where((s) => s.status == _statusFilter)
              .toList(growable: false);

    return SingleChildScrollView(
      key: const ValueKey('atelier-forms-inbox-panel'),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(child: _PanelSectionLabel('Form submissions')),
              _CountBadge(count: _submissions.length),
              const SizedBox(width: AppSpacing.xs),
              UiButton(
                key: const ValueKey('atelier-forms-export-csv'),
                onPressed: filtered.isEmpty || _busy
                    ? null
                    : () => unawaited(_exportCsv(filtered)),
                variant: UiButtonVariant.ghost,
                size: UiButtonSize.sm,
                iconOnly: true,
                semanticsLabel: 'Export submissions CSV',
                child: const Icon(LucideIcons.download, size: 16),
              ),
              UiButton(
                key: const ValueKey('atelier-forms-refresh'),
                onPressed: _loading ? null : _loadSubmissions,
                variant: UiButtonVariant.ghost,
                size: UiButtonSize.sm,
                iconOnly: true,
                semanticsLabel: 'Refresh submissions',
                child: const Icon(LucideIcons.refreshCw, size: 16),
              ),
            ],
          ),
          if (_resolvedFormEndpoint != null) ...[
            const SizedBox(height: AppSpacing.xs),
            Container(
              key: const ValueKey('atelier-forms-endpoint-bar'),
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.sm,
                vertical: AppSpacing.xs,
              ),
              decoration: BoxDecoration(
                color: tokens.panel,
                borderRadius: BorderRadius.circular(tokens.controlRadius),
                border: Border.all(
                  color: tokens.panelBorder,
                  width: AppBorder.thin,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    LucideIcons.webhook,
                    size: AppIconSize.small,
                    color: tokens.textMuted,
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: Text(
                      _resolvedFormEndpoint!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: tokens.textMuted,
                        fontSize: AppTypography.metadataSize,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ),
                  UiButton(
                    key: const ValueKey('atelier-forms-copy-endpoint'),
                    onPressed: () => unawaited(_copyEndpoint()),
                    variant: UiButtonVariant.ghost,
                    size: UiButtonSize.sm,
                    iconOnly: true,
                    semanticsLabel: 'Copy form endpoint URL',
                    child: const Icon(LucideIcons.copy, size: 14),
                  ),
                ],
              ),
            ),
          ],
          if (_statusMessage != null)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xs),
              child: Text(
                _statusMessage!,
                key: const ValueKey('atelier-forms-status'),
                style: TextStyle(
                  color: tokens.accent,
                  fontSize: AppTypography.metadataSize,
                ),
              ),
            ),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xxs,
            children: [
              _PanelFilterPill(
                key: const ValueKey('atelier-forms-filter-all'),
                label: 'All (${_submissions.length})',
                selected: _statusFilter == null,
                onTap: () => setState(() => _statusFilter = null),
              ),
              for (final status in AtelierFormSubmissionStatus.values)
                _PanelFilterPill(
                  key: ValueKey('atelier-forms-filter-${status.wireName}'),
                  label: '${status.label} (${countFor(status)})',
                  selected: _statusFilter == status,
                  onTap: () => setState(() => _statusFilter = status),
                ),
            ],
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xs),
              child: Text(
                _error!,
                key: const ValueKey('atelier-forms-error'),
                style: TextStyle(
                  color: tokens.danger,
                  fontSize: AppTypography.metadataSize,
                ),
              ),
            ),
          const SizedBox(height: AppSpacing.sm),
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
              child: Center(child: UiLinearProgressIndicator()),
            )
          else if (filtered.isEmpty)
            _PanelEmptyState(
              icon: LucideIcons.mail,
              message: _submissions.isEmpty
                  ? 'No form submissions yet. Published forms post to the Atelier forms endpoint.'
                  : 'No submissions match this status filter.',
            )
          else
            for (final sub in filtered)
              Container(
                key: ValueKey('atelier-forms-item-${sub.id}'),
                margin: const EdgeInsets.only(bottom: AppSpacing.xs),
                padding: const EdgeInsets.all(AppSpacing.sm),
                decoration: BoxDecoration(
                  color: tokens.panel,
                  borderRadius: BorderRadius.circular(tokens.controlRadius),
                  border: Border.all(
                    color: tokens.panelBorder,
                    width: AppBorder.thin,
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Icon(
                          LucideIcons.mail,
                          size: AppIconSize.regular,
                          color: tokens.textMuted,
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        Expanded(
                          child: Text(
                            sub.formName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: tokens.text,
                              fontSize: AppTypography.bodySmallSize,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        UiBadge(
                          sub.status.label,
                          variant: _badgeVariantForStatus(sub.status),
                        ),
                      ],
                    ),
                    if (sub.payload.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.xs),
                      for (final entry in sub.payload.entries.take(6))
                        Padding(
                          padding: const EdgeInsets.only(bottom: 2),
                          child: Text(
                            '${entry.key}: ${entry.value}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: tokens.textMuted,
                              fontSize: AppTypography.metadataSize,
                            ),
                          ),
                        ),
                    ],
                    const SizedBox(height: AppSpacing.xs),
                    Wrap(
                      spacing: AppSpacing.xs,
                      runSpacing: AppSpacing.xs,
                      children: [
                        if (sub.status != AtelierFormSubmissionStatus.read)
                          UiButton(
                            key: ValueKey('atelier-forms-mark-read-${sub.id}'),
                            variant: UiButtonVariant.outline,
                            size: UiButtonSize.sm,
                            prefix: const Icon(LucideIcons.check, size: 14),
                            onPressed: widget.readOnly || _busy
                                ? null
                                : () => _updateStatus(
                                    sub,
                                    AtelierFormSubmissionStatus.read,
                                  ),
                            child: const Text('Read'),
                          ),
                        if (sub.status != AtelierFormSubmissionStatus.archived)
                          UiButton(
                            key: ValueKey(
                              'atelier-forms-mark-archived-${sub.id}',
                            ),
                            variant: UiButtonVariant.outline,
                            size: UiButtonSize.sm,
                            prefix: const Icon(LucideIcons.archive, size: 14),
                            onPressed: widget.readOnly || _busy
                                ? null
                                : () => _updateStatus(
                                    sub,
                                    AtelierFormSubmissionStatus.archived,
                                  ),
                            child: const Text('Archive'),
                          ),
                        if (sub.status != AtelierFormSubmissionStatus.spam)
                          UiButton(
                            key: ValueKey('atelier-forms-mark-spam-${sub.id}'),
                            variant: UiButtonVariant.outline,
                            size: UiButtonSize.sm,
                            prefix: const Icon(
                              LucideIcons.triangleAlert,
                              size: 14,
                            ),
                            onPressed: widget.readOnly || _busy
                                ? null
                                : () => _updateStatus(
                                    sub,
                                    AtelierFormSubmissionStatus.spam,
                                  ),
                            child: const Text('Spam'),
                          ),
                        UiButton(
                          key: ValueKey('atelier-forms-delete-${sub.id}'),
                          variant: UiButtonVariant.ghost,
                          size: UiButtonSize.sm,
                          prefix: const Icon(LucideIcons.trash2, size: 14),
                          onPressed: widget.readOnly || _busy
                              ? null
                              : () => _deleteSubmission(sub),
                          child: const Text('Delete'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}

/// Atelier Multi-Page Site Export, Live Preview, & Hosting Deploy panel
/// (`atelier-site-publish-panel`).
///
/// Compiles the full multi-page site via [AtelierSiteCompiler.compileSite],
/// downloads `.zip` via [ExportFileSaver], launches Live HTML Preview via
/// [AtelierLivePreviewServer] + [BrowserLiveView], and deploys to Cloudflare
/// Pages or Vercel via [atelierHostingDeployServiceProvider] with an ephemeral
/// in-memory API bearer token that is never persisted to document metadata.
class AtelierSitePublishPanel extends ConsumerStatefulWidget {
  final String? projectId;
  final bool readOnly;
  final List<CanvasPage>? pages;
  final List<CanvasNode>? nodes;
  final Map<String, NodeMotionTrack>? motionTracks;
  final ExportFileSaver? fileSaver;
  final AtelierLivePreviewServer Function()? previewServerFactory;
  final Widget Function(
    BuildContext context,
    Uri previewUri,
    BrowserLiveController controller,
  )?
  previewViewBuilder;

  const AtelierSitePublishPanel({
    super.key,
    this.projectId,
    this.readOnly = false,
    this.pages,
    this.nodes,
    this.motionTracks,
    this.fileSaver,
    this.previewServerFactory,
    this.previewViewBuilder,
  });

  @override
  ConsumerState<AtelierSitePublishPanel> createState() =>
      _AtelierSitePublishPanelState();
}

class _AtelierSitePublishPanelState
    extends ConsumerState<AtelierSitePublishPanel> {
  final TextEditingController _baseUrlController = TextEditingController();
  final TextEditingController _localeController = TextEditingController(
    text: 'en',
  );
  final TextEditingController _formEndpointController = TextEditingController(
    text: SupabaseAppConfig.atelierFormSubmitEndpoint ?? '',
  );
  final TextEditingController _projectNameController = TextEditingController(
    text: 'atelier-site',
  );
  final TextEditingController _accountIdController = TextEditingController();
  final TextEditingController _teamIdController = TextEditingController();
  final TextEditingController _customDomainController = TextEditingController();

  /// Strictly ephemeral API token held only in controller memory for the
  /// lifetime of this panel; cleared on dispose and never persisted.
  final TextEditingController _tokenController = TextEditingController();

  AtelierHostingProvider _provider = AtelierHostingProvider.cloudflarePages;
  AtelierCompiledSite? _compiledSite;
  AtelierDeployReceipt? _deployReceipt;
  bool _compiling = false;
  bool _deploying = false;
  String? _statusMessage;
  String? _errorMessage;

  @override
  void dispose() {
    _baseUrlController.dispose();
    _localeController.dispose();
    _formEndpointController.dispose();
    _projectNameController.dispose();
    _accountIdController.dispose();
    _teamIdController.dispose();
    _customDomainController.dispose();
    _tokenController.clear();
    _tokenController.dispose();
    super.dispose();
  }

  String _currentProjectId() {
    final explicit = widget.projectId?.trim();
    if (explicit != null && explicit.isNotEmpty) return explicit;
    final tabId = ref.read(activeDocumentTabProvider)?.projectId.trim();
    if (tabId != null && tabId.isNotEmpty) return tabId;
    return 'local-atelier-project';
  }

  Future<AtelierCompiledSite> _compileSite() async {
    setState(() {
      _compiling = true;
      _errorMessage = null;
    });
    try {
      final projectId = _currentProjectId();
      final List<CanvasNode> nodes =
          widget.nodes ?? ref.read(documentNodesProvider);
      final tokenSet = ref.read(designTokenSetProvider);
      final assetManifest = ref.read(documentAssetsProvider);
      final motionTracks =
          widget.motionTracks ?? ref.read(motionTimelineProvider).tracks;
      Map<String, List<VarianCollectionEntry>> cmsData = const {};
      try {
        cmsData = await ref
            .read(atelierCmsRepositoryProvider)
            .loadSiteCmsData(projectId, publishedOnly: true);
      } catch (_) {
        cmsData = const {};
      }
      final pages =
          widget.pages ??
          const [CanvasPage(id: 'home', name: 'Home', slug: 'index', order: 0)];
      final formEndpoint = _formEndpointController.text.trim();
      final site = AtelierSiteCompiler.compileSite(
        pages: pages,
        nodes: nodes,
        tokenSet: tokenSet,
        assetManifest: assetManifest,
        motionTracks: motionTracks,
        cmsData: cmsData,
        options: AtelierSiteCompileOptions(
          baseUrl: _baseUrlController.text.trim(),
          defaultLocale: _localeController.text.trim().isEmpty
              ? 'en'
              : _localeController.text.trim(),
          formSubmitEndpoint: formEndpoint.isEmpty ? null : formEndpoint,
          projectId: projectId,
        ),
      );
      if (mounted) {
        setState(() {
          _compiledSite = site;
          _compiling = false;
          _statusMessage =
              'Compiled ${site.routes.length} route(s) (${site.files.length} files).';
        });
      }
      return site;
    } catch (e) {
      if (mounted) {
        setState(() {
          _compiling = false;
          _errorMessage = 'Compile failed: $e';
        });
      }
      rethrow;
    }
  }

  Future<void> _downloadZip() async {
    try {
      final site = _compiledSite ?? await _compileSite();
      final zipBytes = site.toZipBytes();
      final slug = _slugifyAtelierLabel(_projectNameController.text);
      final fileName = '${slug.isEmpty ? 'atelier-site' : slug}.zip';
      final saver = widget.fileSaver ?? ExportFileSaver();
      final outcome = await saver.save(
        fileName: fileName,
        bytes: zipBytes,
        mimeType: 'application/zip',
        dialogTitle: 'Export Multi-Page Site ZIP',
      );
      if (!mounted) return;
      setState(() {
        _errorMessage = null;
        _statusMessage = switch (outcome) {
          ExportSaveOutcome.saved =>
            'Saved $fileName (${(zipBytes.length / 1024).toStringAsFixed(1)} KB)',
          ExportSaveOutcome.canceled => 'ZIP export canceled',
          ExportSaveOutcome.failed => 'Could not save $fileName',
        };
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = 'ZIP export failed: $e');
    }
  }

  Future<void> _openLivePreview() async {
    try {
      final site = _compiledSite ?? await _compileSite();
      if (!mounted) return;
      await showUiDialog<void>(
        context: context,
        builder: (_) => AtelierLivePreviewDialog(
          title: _projectNameController.text.trim().isEmpty
              ? 'Atelier Live Preview'
              : _projectNameController.text.trim(),
          compiledSite: site,
          previewServerFactory: widget.previewServerFactory,
          previewViewBuilder: widget.previewViewBuilder,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = 'Could not launch live preview: $e');
    }
  }

  Future<void> _deploySite() async {
    if (widget.readOnly || _deploying) return;
    final token = _tokenController.text.trim();
    if (token.isEmpty) {
      setState(() => _errorMessage = 'Enter an API bearer token to deploy.');
      return;
    }
    final config = AtelierHostingConfig(
      provider: _provider,
      projectName: _projectNameController.text.trim(),
      accountId: _provider == AtelierHostingProvider.cloudflarePages
          ? _accountIdController.text.trim()
          : null,
      teamId:
          _provider == AtelierHostingProvider.vercel &&
              _teamIdController.text.trim().isNotEmpty
          ? _teamIdController.text.trim()
          : null,
      customDomain: _customDomainController.text.trim().isEmpty
          ? null
          : _customDomainController.text.trim(),
    );
    final configErrors = config.validate();
    if (configErrors.isNotEmpty) {
      setState(() => _errorMessage = configErrors.first);
      return;
    }

    setState(() {
      _deploying = true;
      _errorMessage = null;
    });
    try {
      final site = _compiledSite ?? await _compileSite();
      final service = ref.read(atelierHostingDeployServiceProvider);
      final receipt = await service.deploySite(
        config: config,
        files: site.files,
        bearerToken: token,
      );
      await _registerPublishedDestination(config: config, receipt: receipt);
      if (!mounted) return;
      setState(() {
        _deploying = false;
        _deployReceipt = receipt;
        _statusMessage =
            'Deployed ${receipt.fileCount} files to ${receipt.provider.label}.';
      });
    } on AtelierHostingDeployException catch (e) {
      if (!mounted) return;
      setState(() {
        _deploying = false;
        _errorMessage = e.message;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _deploying = false;
        _errorMessage = 'Deployment failed: $e';
      });
    }
  }

  Future<void> _registerPublishedDestination({
    required AtelierHostingConfig config,
    required AtelierDeployReceipt receipt,
  }) async {
    final client = ref.read(supabaseClientProvider);
    final user = client?.auth.currentUser;
    if (client == null || user == null || user.isAnonymous) return;
    final destinationId = _slugifyAtelierLabel(
      '${config.provider.wireName}-${config.projectName}',
    );
    if (destinationId.isEmpty) return;
    try {
      await client.rpc<dynamic>(
        'upsert_atelier_hosting_destination',
        params: {
          'p_project_id': _currentProjectId(),
          'p_destination_id': destinationId.length > 64
              ? destinationId.substring(0, 64)
              : destinationId,
          'p_display_name': config.projectName.trim(),
          'p_deploy_url': receipt.deployUrl,
          'p_hosting_provider': config.provider.wireName,
          if (config.customDomain != null &&
              config.customDomain!.trim().isNotEmpty)
            'p_custom_domain': config.customDomain!.trim().toLowerCase(),
        },
      );
    } catch (_) {
      // Best-effort destination registration; deployment itself succeeded.
    }
  }

  int _totalCompiledBytes(AtelierCompiledSite site) {
    var total = 0;
    for (final bytes in site.files.values) {
      total += bytes.length;
    }
    return total;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    _resolveAtelierProjectId(ref, widget.projectId);
    final site = _compiledSite;
    final receipt = _deployReceipt;

    return SingleChildScrollView(
      key: const ValueKey('atelier-site-publish-panel'),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _PanelSectionLabel('Multi-page site build'),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: UiTextField(
                  key: const ValueKey('atelier-publish-base-url'),
                  controller: _baseUrlController,
                  label: 'Base URL (optional)',
                  hint: 'https://example.com',
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: UiTextField(
                  key: const ValueKey('atelier-publish-locale'),
                  controller: _localeController,
                  label: 'Locale',
                  hint: 'en',
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          UiTextField(
            key: const ValueKey('atelier-publish-form-endpoint'),
            controller: _formEndpointController,
            label: 'Form endpoint (Atelier Forms)',
            hint: 'https://<project>.supabase.co/functions/v1/form-submit',
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              UiButton(
                key: const ValueKey('atelier-publish-compile'),
                onPressed: _compiling ? null : () => unawaited(_compileSite()),
                variant: UiButtonVariant.primary,
                size: UiButtonSize.sm,
                prefix: const Icon(LucideIcons.layers, size: 14),
                child: Text(_compiling ? 'Compiling…' : 'Compile site'),
              ),
              UiButton(
                key: const ValueKey('atelier-publish-live-preview'),
                onPressed: _compiling
                    ? null
                    : () => unawaited(_openLivePreview()),
                variant: UiButtonVariant.outline,
                size: UiButtonSize.sm,
                prefix: const Icon(LucideIcons.play, size: 14),
                child: const Text('Live Preview'),
              ),
              UiButton(
                key: const ValueKey('atelier-publish-download-zip'),
                onPressed: _compiling ? null : () => unawaited(_downloadZip()),
                variant: UiButtonVariant.outline,
                size: UiButtonSize.sm,
                prefix: const Icon(LucideIcons.download, size: 14),
                child: const Text('Download .zip'),
              ),
            ],
          ),
          if (site != null) ...[
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              children: [
                UiBadge(
                  '${site.routes.length} routes',
                  variant: UiBadgeVariant.secondary,
                ),
                UiBadge(
                  '${site.files.length} files',
                  variant: UiBadgeVariant.outline,
                ),
                UiBadge(
                  '${(_totalCompiledBytes(site) / 1024).toStringAsFixed(1)} KB',
                  variant: UiBadgeVariant.outline,
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            for (final route in site.routes.take(8))
              _PanelRow(
                keyId: 'atelier-publish-route-${route.filePath}',
                icon: LucideIcons.fileText,
                label: route.routePath,
                subtitle: route.filePath,
                monospace: true,
              ),
            if (site.warnings.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.xs),
                child: Text(
                  site.warnings.join('\n'),
                  style: TextStyle(
                    color: tokens.warning,
                    fontSize: AppTypography.metadataSize,
                  ),
                ),
              ),
          ],
          const Divider(height: AppSpacing.lg),
          const _PanelSectionLabel('Hosting deploy'),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              for (final provider in AtelierHostingProvider.values)
                _PanelFilterPill(
                  key: ValueKey(
                    'atelier-publish-provider-${provider.wireName}',
                  ),
                  label: provider.label,
                  selected: _provider == provider,
                  onTap: () => setState(() {
                    _provider = provider;
                    _errorMessage = null;
                  }),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          UiTextField(
            key: const ValueKey('atelier-publish-project-name'),
            controller: _projectNameController,
            label: 'Hosting project name',
            hint: 'my-atelier-site',
            enabled: !widget.readOnly && !_deploying,
          ),
          const SizedBox(height: AppSpacing.xs),
          if (_provider == AtelierHostingProvider.cloudflarePages)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.xs),
              child: UiTextField(
                key: const ValueKey('atelier-publish-account-id'),
                controller: _accountIdController,
                label: 'Cloudflare Account ID',
                hint: '32-char account identifier',
                enabled: !widget.readOnly && !_deploying,
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.xs),
              child: UiTextField(
                key: const ValueKey('atelier-publish-team-id'),
                controller: _teamIdController,
                label: 'Vercel Team ID (optional)',
                hint: 'team_...',
                enabled: !widget.readOnly && !_deploying,
              ),
            ),
          UiTextField(
            key: const ValueKey('atelier-publish-custom-domain'),
            controller: _customDomainController,
            label: 'Custom domain (optional)',
            hint: 'site.example.com',
            enabled: !widget.readOnly && !_deploying,
          ),
          const SizedBox(height: AppSpacing.xs),
          UiTextField(
            key: const ValueKey('atelier-publish-api-token'),
            controller: _tokenController,
            label: 'API Bearer Token (ephemeral)',
            hint: 'Session-only token — never saved to document',
            obscureText: true,
            autocorrect: false,
            enableSuggestions: false,
            enabled: !widget.readOnly && !_deploying,
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Expanded(
                child: UiButton(
                  key: const ValueKey('atelier-publish-deploy'),
                  onPressed: widget.readOnly || _deploying
                      ? null
                      : () => unawaited(_deploySite()),
                  variant: UiButtonVariant.primary,
                  size: UiButtonSize.sm,
                  prefix: const Icon(LucideIcons.upload, size: 14),
                  child: Text(
                    _deploying ? 'Deploying…' : 'Deploy to ${_provider.label}',
                  ),
                ),
              ),
            ],
          ),
          if (_statusMessage != null)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xs),
              child: Text(
                _statusMessage!,
                key: const ValueKey('atelier-publish-status'),
                style: TextStyle(
                  color: tokens.accent,
                  fontSize: AppTypography.metadataSize,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          if (_errorMessage != null)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xs),
              child: Text(
                _errorMessage!,
                key: const ValueKey('atelier-publish-error'),
                style: TextStyle(
                  color: tokens.danger,
                  fontSize: AppTypography.metadataSize,
                ),
              ),
            ),
          if (receipt != null) ...[
            const SizedBox(height: AppSpacing.sm),
            Container(
              key: const ValueKey('atelier-publish-receipt'),
              padding: const EdgeInsets.all(AppSpacing.sm),
              decoration: BoxDecoration(
                color: tokens.panel,
                borderRadius: BorderRadius.circular(tokens.controlRadius),
                border: Border.all(
                  color: tokens.panelBorder,
                  width: AppBorder.thin,
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          receipt.deployUrl,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.mono(
                            context,
                            fontSize: 11,
                            color: tokens.text,
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      UiBadge(receipt.status, variant: UiBadgeVariant.success),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xxs),
                  Text(
                    'ID: ${receipt.deploymentId} · ${receipt.fileCount} files',
                    style: TextStyle(
                      color: tokens.textMuted,
                      fontSize: AppTypography.metadataSize,
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.xs),
          Text(
            'API tokens remain strictly in memory for this session and are never persisted into document metadata.',
            style: TextStyle(
              color: tokens.textMuted,
              fontSize: AppTypography.metadataSize,
              height: 1.35,
            ),
          ),
        ],
      ),
    );
  }
}

/// Interactive Live HTML Preview dialog backed by [AtelierLivePreviewServer]
/// and [BrowserLiveView].
class AtelierLivePreviewDialog extends StatefulWidget {
  final String title;
  final AtelierCompiledSite? compiledSite;
  final String? html;
  final AtelierLivePreviewServer Function()? previewServerFactory;
  final Widget Function(
    BuildContext context,
    Uri previewUri,
    BrowserLiveController controller,
  )?
  previewViewBuilder;

  const AtelierLivePreviewDialog({
    super.key,
    required this.title,
    this.compiledSite,
    this.html,
    this.previewServerFactory,
    this.previewViewBuilder,
  });

  @override
  State<AtelierLivePreviewDialog> createState() =>
      _AtelierLivePreviewDialogState();
}

enum _PreviewViewportPreset {
  desktop('Desktop', 1200),
  tablet('Tablet', 768),
  mobile('Mobile', 390);

  final String label;
  final double maxWidth;

  const _PreviewViewportPreset(this.label, this.maxWidth);
}

class _AtelierLivePreviewDialogState extends State<AtelierLivePreviewDialog> {
  final BrowserLiveController _browserController = BrowserLiveController();
  late final AtelierLivePreviewServer _server =
      (widget.previewServerFactory ?? AtelierLivePreviewServer.new)();

  Uri? _activeUri;
  String _selectedFilePath = 'index.html';
  _PreviewViewportPreset _viewport = _PreviewViewportPreset.desktop;
  bool _showSource = false;
  bool _starting = true;
  bool _copiedUrl = false;
  String? _error;

  List<AtelierCompiledRoute> get _htmlRoutes {
    final site = widget.compiledSite;
    if (site == null) return const [];
    return site.routes
        .where((r) => r.filePath.endsWith('.html'))
        .toList(growable: false);
  }

  String get _currentHtml {
    final site = widget.compiledSite;
    if (site != null) {
      return site.readTextFile(_selectedFilePath) ??
          site.readTextFile('index.html') ??
          '';
    }
    return widget.html ?? _server.srcdocHtml ?? '';
  }

  @override
  void initState() {
    super.initState();
    unawaited(_startPreview());
  }

  @override
  void dispose() {
    _browserController.detach();
    unawaited(_server.close());
    super.dispose();
  }

  Future<void> _startPreview() async {
    try {
      final uri = await _server.start(
        files: widget.compiledSite?.files,
        html: widget.html,
      );
      if (!mounted) return;
      setState(() {
        _activeUri = uri;
        _starting = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _starting = false;
        _error = 'Could not start live preview server: $e';
      });
    }
  }

  Future<void> _selectRoute(String filePath) async {
    final nextUri = _server.uriForPath(filePath);
    setState(() {
      _selectedFilePath = filePath;
      if (nextUri != null) {
        _activeUri = nextUri;
      }
    });
    if (_server.isLoopbackServer && nextUri != null) {
      await _browserController.loadUrl(nextUri.toString());
    } else {
      await _browserController.loadHtml(
        _currentHtml,
        baseUrl: nextUri?.toString(),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final routes = _htmlRoutes;
    final activeUri = _activeUri;

    return UiDialog(
      key: const ValueKey('atelier-live-preview-dialog'),
      semanticsLabel: 'Atelier live HTML preview',
      constraints: const BoxConstraints(maxWidth: 960, maxHeight: 680),
      builder: (dialogContext, style) => Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  LucideIcons.globe,
                  size: AppIconSize.regular,
                  color: tokens.accent,
                ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Text(
                    'Live Preview — ${widget.title}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: style.titleTextStyle,
                  ),
                ),
                UiBadge(
                  _server.isLoopbackServer ? 'Loopback' : 'Srcdoc',
                  variant: UiBadgeVariant.secondary,
                ),
                const SizedBox(width: AppSpacing.xs),
                UiButton(
                  key: const ValueKey('atelier-live-preview-close'),
                  variant: UiButtonVariant.ghost,
                  size: UiButtonSize.sm,
                  iconOnly: true,
                  semanticsLabel: 'Close live preview',
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Icon(LucideIcons.x, size: 16),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final preset in _PreviewViewportPreset.values)
                  _PanelFilterPill(
                    key: ValueKey('atelier-preview-vp-${preset.name}'),
                    label: preset.label,
                    selected: _viewport == preset,
                    onTap: () => setState(() => _viewport = preset),
                  ),
                _PanelFilterPill(
                  key: const ValueKey('atelier-preview-toggle-source'),
                  label: _showSource ? 'Rendered' : 'HTML Source',
                  selected: _showSource,
                  onTap: () => setState(() => _showSource = !_showSource),
                ),
                if (activeUri != null)
                  UiButton(
                    key: const ValueKey('atelier-preview-copy-url'),
                    variant: UiButtonVariant.outline,
                    size: UiButtonSize.sm,
                    prefix: const Icon(LucideIcons.copy, size: 14),
                    onPressed: () {
                      unawaited(
                        Clipboard.setData(
                          ClipboardData(text: activeUri.toString()),
                        ),
                      );
                      setState(() => _copiedUrl = true);
                    },
                    child: Text(_copiedUrl ? 'Copied URL' : 'Copy URL'),
                  ),
              ],
            ),
            if (routes.length > 1) ...[
              const SizedBox(height: AppSpacing.xs),
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xxs,
                children: [
                  for (final route in routes.take(12))
                    _PanelFilterPill(
                      key: ValueKey('atelier-preview-route-${route.filePath}'),
                      label: route.routePath,
                      selected: _selectedFilePath == route.filePath,
                      onTap: () => unawaited(_selectRoute(route.filePath)),
                    ),
                ],
              ),
            ],
            if (activeUri != null)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.xs),
                child: Text(
                  activeUri.toString(),
                  key: const ValueKey('atelier-live-preview-url'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.mono(
                    context,
                    fontSize: 10.5,
                    color: tokens.textMuted,
                  ),
                ),
              ),
            const SizedBox(height: AppSpacing.sm),
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: tokens.panel,
                  borderRadius: BorderRadius.circular(tokens.controlRadius),
                  border: Border.all(
                    color: tokens.panelBorder,
                    width: AppBorder.thin,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: _starting
                    ? const Center(child: UiLinearProgressIndicator())
                    : _error != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.lg),
                          child: Text(
                            _error!,
                            style: TextStyle(color: tokens.danger),
                          ),
                        ),
                      )
                    : _showSource
                    ? SingleChildScrollView(
                        padding: const EdgeInsets.all(AppSpacing.sm),
                        child: SelectionArea(
                          child: Text(
                            _currentHtml,
                            style: AppTypography.mono(
                              context,
                              fontSize: 11,
                              color: tokens.text,
                            ),
                          ),
                        ),
                      )
                    : Center(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: _viewport.maxWidth,
                          ),
                          child: SizedBox.expand(
                            child: activeUri == null
                                ? const SizedBox.shrink()
                                : (widget.previewViewBuilder != null
                                      ? widget.previewViewBuilder!(
                                          context,
                                          activeUri,
                                          _browserController,
                                        )
                                      : BrowserLiveView(
                                          url: activeUri.toString(),
                                          controller: _browserController,
                                        )),
                          ),
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
