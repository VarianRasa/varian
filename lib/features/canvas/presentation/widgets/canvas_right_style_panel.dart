import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;

import '../../../../app/theme.dart';
import '../../../../app/widgets/ui_primitives.dart';
import '../../../../domain/models/component_payload.dart';
import '../../../../domain/models/connector_edge.dart';
import '../../../../domain/models/drawing_paper_payload.dart';
import '../../../../domain/models/drawing_payload.dart';
import '../../../../domain/models/model3d_payload.dart';
import '../../../../domain/models/node.dart';
import '../../../../domain/models/node_payload.dart';
import '../../../../domain/models/vector_path_payload.dart';
import '../../../media/media_size_presets.dart';
import 'package:varian/domain/models/media_timeline.dart';
import '../../../drawing_paper/domain/models/krita_brush_catalog.dart';
import '../../../drawing_paper/domain/models/brush_engine_config.dart';
import '../../../drawing_paper/domain/services/brush_engines/unified_brush_engine.dart';
import '../../../drawing_paper/presentation/studio/widgets/brush_studio_dialog.dart';
import '../../../drawing_paper/presentation/studio/widgets/feather_3d_paint_brush_picker.dart';
import '../../../drawing_paper/presentation/studio/widgets/studio_color_panel.dart';
import '../../../drawing_paper/presentation/studio/widgets/studio_inline_chrome.dart';
import '../../../drawing_paper/presentation/studio/widgets/studio_layer_panel.dart';
import '../../../drawing_paper/presentation/widgets/krita_brush_picker.dart';
import '../../../drawing_paper/state/drawing_paper_provider.dart';
import '../../state/workspace_studio_provider.dart';
import '../../../media/universal_media_classifier.dart';
import '../../../model3d/presentation/model3d_external_controls_bar.dart';
import '../../../model3d/presentation/model3d_inspector.dart';
import '../../../notes/domain/notes_canvas_bridge.dart';
import '../../domain/font_catalog.dart';
import 'planner_card.dart';
import '../../domain/math_node_engine.dart';
import '../../domain/nodes/node_morpher.dart';
import '../../domain/shape_boolean_engine.dart';
import '../../domain/tool_registry.dart';
import '../../domain/vector_path_editing.dart';
import '../../state/document_nodes_provider.dart';
import '../../state/tool_provider.dart';
import '../../utils/align_engine.dart';
import '../../utils/frame_presets.dart';
import '../dialogs/frame_preset_dialog.dart';
import 'canvas_bezel_chrome.dart';
import 'canvas_brush_library_picker.dart';
import 'canvas_node_context_menu.dart' show CanvasNodeToolMetadata;
import 'canvas_tool_artwork.dart';
import 'color_picker_dialog.dart';
import 'figma_studio_sections.dart';
import 'floating_appearance_popover.dart'
    show FloatingPopoverTrigger, NodeAppearanceAdapter;
import 'object_context_toolbar.dart' show LineMarkerGlyph;
import 'shape_preset_popover.dart';
import 'universal_style_sections.dart';

final myPaintBrushPresetsProvider = sharedMyPaintBrushPresetsProvider;

/// Docked right-hand Tool & Style Panel inspired by tldraw & Excalidraw and
/// styled with Varian's Neutral Precision Studio design tokens.
class CanvasRightStylePanel extends ConsumerWidget {
  final CanvasTool activeTool;
  final List<CanvasNode> selectedNodes;
  final CanvasEdge? selectedEdge;
  final bool readOnly;
  final bool canComment;
  final bool collapsed;
  final bool bezelMode;
  final VoidCallback onToggleCollapsed;
  final ValueChanged<CanvasNode> onUpdateNode;
  final ValueChanged<CanvasEdge> onUpdateEdge;
  final VoidCallback? onDuplicateSelection;
  final VoidCallback? onDeleteSelection;
  final VoidCallback? onGroupSelection;
  final VoidCallback? onSendToNote;
  final VoidCallback? onOpenLinkedNote;
  final VoidCallback? onEditEdgeLabel;
  final VoidCallback? onDuplicateEdge;
  final VoidCallback? onDeleteEdge;
  final ValueChanged<CanvasNode>? onPrimaryEditNode;
  final void Function(CanvasNode node, Model3DCameraAction action)?
  onModel3dCameraAction;
  final bool model3dPinned;
  final ValueChanged<CanvasNode>? onToggleModel3dPinned;
  final ValueChanged<CanvasNode>? onResetModel3d;
  final ValueChanged<CanvasNode>? onRetryModel3d;
  final Future<void> Function(CanvasNode node)? onReplaceModel3d;
  final ValueChanged<CanvasNode>? onAddComment;
  final ValueChanged<CanvasNode>? onToggleLock;
  final ValueChanged<CanvasNode>? onToggleVisibility;
  final ValueChanged<CanvasNode>? onBringToFront;
  final ValueChanged<CanvasNode>? onBringForward;
  final ValueChanged<CanvasNode>? onSendBackward;
  final ValueChanged<CanvasNode>? onSendToBack;
  final ValueChanged<CanvasNode>? onEditUrl;
  final ValueChanged<CanvasNode>? onEnableMediaPreview;
  final ValueChanged<CanvasNode>? onUploadUniversalFile;
  final ValueChanged<CanvasNode>? onToggleMediaViewMode;
  final ValueChanged<CanvasNode>? onExportDocument;
  final ValueChanged<CanvasNode>? onDocumentPageSettings;
  final ValueChanged<CanvasNode>? onPresentFrame;
  final ValueChanged<CanvasNode>? onRunAiFlow;
  final ValueChanged<CanvasNode>? onExecuteActionButton;
  final ValueChanged<CanvasNode>? onCreateComponentInstance;
  final ValueChanged<CanvasNode>? onGoToMainComponent;
  final ValueChanged<CanvasNode>? onDetachComponentInstance;
  final ValueChanged<CanvasNode>? onResetComponentOverrides;
  final ValueChanged<CanvasNode>? onPushComponentOverridesToMain;
  final ValueChanged<FramePreset>? onSpawnFramePreset;
  final VoidCallback? onFrameSelection;
  final VoidCallback? onToggleAutoLayout;
  final VoidCallback? onCreateComponent;
  final ValueChanged<CanvasNode>? onResizeFrameToFit;
  final ValueChanged<CanvasNode>? onUngroupFrame;
  final ValueChanged<VectorBooleanOperation>? onBooleanOperation;
  final VoidCallback? onFlattenToVector;
  final VoidCallback? onOpenDrawingStudio;
  final DrawingPaperPayload? activeDrawingPaperPayload;
  final VoidCallback? onExitDrawingStudioToCanvas;
  final List<InlineDrawingPaperOption> availableDrawingPapers;
  final String? activeDrawingPaperNodeId;
  final ValueChanged<String>? onSelectDrawingPaperNode;
  final VoidCallback? onCreateDrawingPaperNode;
  final VoidCallback? onOpenThemePicker;
  final VoidCallback? onOpenExportCenter;
  final VoidCallback? onToggleFocusMode;
  final bool stickersOpen;
  final VoidCallback? onToggleStickers;
  final Widget Function(BuildContext context, double panelWidth)?
  stickersPanelBuilder;
  final bool browserOpen;
  final bool browserExpanded;
  final double? browserPanelWidth;
  final VoidCallback? onToggleBrowser;
  final Widget Function(BuildContext context, double panelWidth)?
  browserPanelBuilder;
  final void Function(BuildContext anchorContext)? onOpenNavigationMenu;
  final void Function(BuildContext anchorContext)? onOpenCollaborationHub;
  final Widget Function(BuildContext context, VoidCallback close)?
  allPropertiesPopoverBuilder;
  final WidgetBuilder? allPropertiesInlineBuilder;

  const CanvasRightStylePanel({
    super.key,
    required this.activeTool,
    required this.selectedNodes,
    this.selectedEdge,
    this.readOnly = false,
    this.canComment = false,
    this.collapsed = false,
    this.bezelMode = false,
    required this.onToggleCollapsed,
    required this.onUpdateNode,
    required this.onUpdateEdge,
    this.onDuplicateSelection,
    this.onDeleteSelection,
    this.onGroupSelection,
    this.onSendToNote,
    this.onOpenLinkedNote,
    this.onEditEdgeLabel,
    this.onDuplicateEdge,
    this.onDeleteEdge,
    this.onPrimaryEditNode,
    this.onModel3dCameraAction,
    this.model3dPinned = false,
    this.onToggleModel3dPinned,
    this.onResetModel3d,
    this.onRetryModel3d,
    this.onReplaceModel3d,
    this.onAddComment,
    this.onToggleLock,
    this.onToggleVisibility,
    this.onBringToFront,
    this.onBringForward,
    this.onSendBackward,
    this.onSendToBack,
    this.onEditUrl,
    this.onEnableMediaPreview,
    this.onUploadUniversalFile,
    this.onToggleMediaViewMode,
    this.onExportDocument,
    this.onDocumentPageSettings,
    this.onPresentFrame,
    this.onRunAiFlow,
    this.onExecuteActionButton,
    this.onCreateComponentInstance,
    this.onGoToMainComponent,
    this.onDetachComponentInstance,
    this.onResetComponentOverrides,
    this.onPushComponentOverridesToMain,
    this.onSpawnFramePreset,
    this.onFrameSelection,
    this.onToggleAutoLayout,
    this.onCreateComponent,
    this.onResizeFrameToFit,
    this.onUngroupFrame,
    this.onBooleanOperation,
    this.onFlattenToVector,
    this.onOpenDrawingStudio,
    this.activeDrawingPaperPayload,
    this.onExitDrawingStudioToCanvas,
    this.availableDrawingPapers = const [],
    this.activeDrawingPaperNodeId,
    this.onSelectDrawingPaperNode,
    this.onCreateDrawingPaperNode,
    this.onOpenThemePicker,
    this.onOpenExportCenter,
    this.onToggleFocusMode,
    this.stickersOpen = false,
    this.onToggleStickers,
    this.stickersPanelBuilder,
    this.browserOpen = false,
    this.browserExpanded = false,
    this.browserPanelWidth,
    this.onToggleBrowser,
    this.browserPanelBuilder,
    this.onOpenNavigationMenu,
    this.onOpenCollaborationHub,
    this.allPropertiesPopoverBuilder,
    this.allPropertiesInlineBuilder,
  });

  static const List<Color> _strokeSwatches = <Color>[
    Color(0xFF0F172A),
    Color(0xFF64748B),
    Color(0xFF2563EB),
    Color(0xFF0D9488),
    Color(0xFFF97316),
    Color(0xFFDC2626),
  ];

  static const List<Color> _fillSwatches = <Color>[
    Color(0xFFFEF08A),
    Color(0xFFDBEAFE),
    Color(0xFFDCFCE7),
    Color(0xFFFCE7F3),
    Color(0xFFFED7AA),
  ];

  static bool toolHasStyleSettings(CanvasTool tool) => switch (tool) {
    CanvasTool.select || CanvasTool.hand || CanvasTool.zoom => false,
    _ => true,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hasSelection = selectedNodes.isNotEmpty || selectedEdge != null;
    final hasInlineDrawingStudio =
        activeDrawingPaperPayload != null && !hasSelection;
    final hasToolDefaults =
        toolHasStyleSettings(activeTool) || hasInlineDrawingStudio;
    final activeDrawingTab = hasInlineDrawingStudio
        ? ref.watch(drawingRightInspectorTabProvider)
        : DrawingRightInspectorTab.brush;

    // Stay out of the user's way when nothing is selected & pointer/hand tool is active.
    if (!bezelMode && !hasSelection && !hasToolDefaults && collapsed) {
      return const SizedBox.shrink();
    }
    final showStickers = stickersOpen && stickersPanelBuilder != null;
    final showBrowser =
        !showStickers && browserOpen && browserPanelBuilder != null;
    if (collapsed && !showStickers && !showBrowser) {
      return bezelMode
          ? _buildBezelHandle(context)
          : _buildCollapsedPill(context);
    }
    if (!bezelMode &&
        !showStickers &&
        !showBrowser &&
        !hasSelection &&
        !hasToolDefaults) {
      return _buildCollapsedPill(context);
    }

    final tokens = context.appTokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final viewportWidth = MediaQuery.sizeOf(context).width;
    final basePanelWidth = showBrowser
        ? (browserPanelWidth ?? (browserExpanded ? 540.0 : 340.0))
        : (viewportWidth < 720 ? 224.0 : 244.0);
    final rawPanelWidth = basePanelWidth;
    final panelWidth = bezelMode
        ? math.min(
            rawPanelWidth,
            math.max(
              160.0,
              viewportWidth -
                  CanvasBezelMetrics.sidePocketWidthFor(
                    CanvasBezelMetrics.scaleOf(context),
                  ) -
                  24.0,
            ),
          )
        : rawPanelWidth;
    final panelRadius = BorderRadius.circular(
      bezelMode ? AppRadius.panel - 2 : AppRadius.panel,
    );
    final header = _buildPanelHeader(context, tokens);
    final divider = Divider(
      height: AppBorder.thin,
      thickness: AppBorder.thin,
      color: tokens.panelBorder,
    );
    final body = (!hasSelection && !hasToolDefaults)
        ? _buildEmptyStateBody(context, tokens)
        : hasInlineDrawingStudio
        ? _buildDrawingStudioTabbedBody(
            context,
            ref,
            tokens,
            activeTab: activeDrawingTab,
            payload: activeDrawingPaperPayload!,
          )
        : _buildBody(context, ref, tokens);

    final Widget panel = showBrowser
        ? Semantics(
            container: true,
            label: 'Built-in browser panel',
            child: Material(
              color: Colors.transparent,
              child: ClipRRect(
                borderRadius: panelRadius,
                child: browserPanelBuilder!(context, panelWidth),
              ),
            ),
          )
        : showStickers
        ? Semantics(
            container: true,
            label: 'Global stickers and community elements panel',
            child: Material(
              color: Colors.transparent,
              child: ClipRRect(
                borderRadius: panelRadius,
                child: stickersPanelBuilder!(context, panelWidth),
              ),
            ),
          )
        : Semantics(
            container: true,
            label: 'Tool and style settings panel',
            child: Material(
              color: Colors.transparent,
              child: Container(
                key: const ValueKey('canvas-right-style-panel'),
                width: panelWidth,
                decoration: BoxDecoration(
                  color: tokens.panelElevated.withValues(
                    alpha: bezelMode ? 0.98 : 0.96,
                  ),
                  borderRadius: panelRadius,
                  boxShadow: bezelMode
                      ? const []
                      : AppShadows.dock(tokens, dark: isDark),
                ),
                child: ClipRRect(
                  borderRadius: panelRadius,
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      // A pinned header can consume the entire short viewport.
                      final scrollHeader = constraints.maxHeight < 110;
                      final content = Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          header,
                          divider,
                          if (scrollHeader)
                            body
                          else
                            Flexible(child: _RightStyleScrollBody(child: body)),
                        ],
                      );
                      return scrollHeader
                          ? _RightStyleScrollBody(child: content)
                          : content;
                    },
                  ),
                ),
              ),
            ),
          );
    if (!bezelMode) return panel;
    return LayoutBuilder(
      builder: (context, constraints) {
        final railButtons = _buildBezelPocketChildren(
          context,
          maxHeight: constraints.maxHeight,
          isExpanded: true,
        );
        final emergingPanel = TweenAnimationBuilder<double>(
          tween: Tween<double>(begin: 0, end: 1),
          duration: AppMotion.durationFor(context, AppMotion.snappy),
          curve: AppMotion.settleCurve,
          builder: (context, progress, child) => ClipRect(
            child: Align(
              alignment: Alignment.topRight,
              widthFactor: progress.clamp(0.08, 1.0),
              child: Opacity(opacity: progress.clamp(0.0, 1.0), child: child),
            ),
          ),
          child: panel,
        );
        return CanvasBezelMergedSidePanel(
          side: SidebarPanelSide.right,
          railChildren: railButtons,
          panel: emergingPanel,
        );
      },
    );
  }

  List<Widget> _buildBezelPocketChildren(
    BuildContext context, {
    required double maxHeight,
    required bool isExpanded,
  }) {
    final canFitSecondary = maxHeight >= 150;
    final canFitTertiary = maxHeight >= 220;
    final canFitExtra = maxHeight >= 290;
    final uiScale = CanvasBezelMetrics.scaleOf(context);
    final baseItemHeight = CanvasBezelMetrics.pocketButtonHeightFor(uiScale);
    final itemHeight = maxHeight >= 340
        ? baseItemHeight
        : math.min(baseItemHeight, 26.0);
    return [
      CanvasBezelPocketButton(
        key: const ValueKey('canvas-right-style-panel-toggle'),
        side: SidebarPanelSide.right,
        tooltip: (isExpanded && !stickersOpen && !browserOpen)
            ? 'Collapse Style panel'
            : 'Pull out Style panel',
        semanticsLabel: (isExpanded && !stickersOpen && !browserOpen)
            ? 'Hide Style panel'
            : 'Show Style panel',
        selected: isExpanded && !stickersOpen && !browserOpen,
        icon: const Icon(LucideIcons.slidersHorizontal),
        visualHeight: itemHeight,
        onPressed: onToggleCollapsed,
      ),
      if (onToggleStickers != null)
        CanvasBezelPocketButton(
          key: const ValueKey('canvas-bezel-stickers-button'),
          side: SidebarPanelSide.right,
          tooltip: stickersOpen
              ? 'Close Stickers & Elements'
              : 'Stickers & Elements',
          semanticsLabel: stickersOpen
              ? 'Close Stickers and Elements library'
              : 'Open Stickers and Elements library',
          selected: stickersOpen,
          icon: const Icon(LucideIcons.sticker),
          visualHeight: itemHeight,
          onPressed: onToggleStickers,
        ),
      if (onToggleBrowser != null)
        CanvasBezelPocketButton(
          key: const ValueKey('canvas-bezel-browser-button'),
          side: SidebarPanelSide.right,
          tooltip: browserOpen ? 'Close Browser' : 'Built-in Browser',
          semanticsLabel: browserOpen
              ? 'Close built-in Browser'
              : 'Open built-in Browser',
          selected: browserOpen,
          icon: const Icon(LucideIcons.globe),
          visualHeight: itemHeight,
          onPressed: onToggleBrowser,
        ),
      if (canFitSecondary && onOpenNavigationMenu != null)
        Builder(
          builder: (navCtx) => CanvasBezelPocketButton(
            key: const ValueKey('canvas-bezel-navigation-button'),
            side: SidebarPanelSide.right,
            tooltip: 'Pages & navigation',
            semanticsLabel: 'Open pages and canvas navigation',
            icon: const Icon(LucideIcons.compass),
            visualHeight: itemHeight,
            onPressed: () => onOpenNavigationMenu!(navCtx),
          ),
        ),
      if (canFitExtra && onOpenCollaborationHub != null)
        Builder(
          builder: (collabCtx) => CanvasBezelPocketButton(
            key: const ValueKey('canvas-bezel-collab-button'),
            side: SidebarPanelSide.right,
            tooltip: 'Collaboration & inbox',
            semanticsLabel: 'Open collaboration tools and notifications',
            icon: const Icon(LucideIcons.users),
            visualHeight: itemHeight,
            onPressed: () => onOpenCollaborationHub!(collabCtx),
          ),
        ),
      if (canFitSecondary && onOpenThemePicker != null)
        CanvasBezelPocketButton(
          key: const ValueKey('canvas-bezel-theme-button'),
          side: SidebarPanelSide.right,
          tooltip: 'Canvas theme',
          semanticsLabel: 'Change canvas color theme',
          icon: const Icon(LucideIcons.palette),
          visualHeight: itemHeight,
          onPressed: onOpenThemePicker,
        ),
      if (canFitTertiary && onOpenExportCenter != null)
        CanvasBezelPocketButton(
          key: const ValueKey('canvas-bezel-export-button'),
          side: SidebarPanelSide.right,
          tooltip: 'Export canvas',
          semanticsLabel: 'Open Export Center',
          icon: const Icon(LucideIcons.arrowDownToLine),
          visualHeight: itemHeight,
          onPressed: onOpenExportCenter,
        ),
      if (canFitTertiary && onToggleFocusMode != null)
        CanvasBezelPocketButton(
          key: const ValueKey('canvas-bezel-focus-button'),
          side: SidebarPanelSide.right,
          tooltip: 'Focus mode',
          semanticsLabel: 'Toggle focus mode',
          icon: const Icon(LucideIcons.maximize2),
          visualHeight: itemHeight,
          onPressed: onToggleFocusMode,
        ),
    ];
  }

  Widget _buildBezelHandle(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxH = constraints.maxHeight;
        final canFitSecondary = maxH >= 150;
        final canFitTertiary = maxH >= 220;
        final canFitExtra = maxH >= 290;
        final count =
            1 +
            (onToggleStickers != null ? 1 : 0) +
            (onToggleBrowser != null ? 1 : 0) +
            (canFitSecondary && onOpenNavigationMenu != null ? 1 : 0) +
            (canFitExtra && onOpenCollaborationHub != null ? 1 : 0) +
            (canFitSecondary && onOpenThemePicker != null ? 1 : 0) +
            (canFitTertiary && onOpenExportCenter != null ? 1 : 0) +
            (canFitTertiary && onToggleFocusMode != null ? 1 : 0);
        return CanvasBezelLiquidReveal(
          key: const ValueKey('canvas-bezel-reveal-right'),
          anchor: CanvasBezelEdgeAnchor.right,
          cornerAlignment: Alignment.topRight,
          silhouetteLabel: 'STYLE',
          featureTickCount: count.clamp(1, 5),
          child: CanvasBezelConcaveSidePocket(
            side: SidebarPanelSide.right,
            children: _buildBezelPocketChildren(
              context,
              maxHeight: maxH,
              isExpanded: false,
            ),
          ),
        );
      },
    );
  }

  Widget _buildEmptyStateBody(BuildContext context, AppTokens tokens) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        vertical: AppSpacing.md,
        horizontal: AppSpacing.xs,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                LucideIcons.slidersHorizontal,
                size: AppIconSize.regular,
                color: tokens.textMuted,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  'No style target',
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: tokens.text,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Select an element on the canvas or pick a drawing, shape, or text tool from the dock to adjust styles.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: tokens.textMuted,
              height: 1.38,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCollapsedPill(BuildContext context) {
    final tokens = context.appTokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color: Colors.transparent,
      child: UiPressable(
        key: const ValueKey('canvas-right-style-panel-toggle'),
        onTap: onToggleCollapsed,
        borderRadius: BorderRadius.circular(AppRadius.panel),
        child: Container(
          height: 34,
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
          decoration: BoxDecoration(
            color: tokens.panelElevated.withValues(alpha: 0.95),
            borderRadius: BorderRadius.circular(AppRadius.panel),
            boxShadow: AppShadows.dock(tokens, dark: isDark),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                LucideIcons.slidersHorizontal,
                size: 14,
                color: tokens.accent,
              ),
              const SizedBox(width: AppSpacing.sm),
              Text(
                'Style',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: tokens.text,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPanelHeader(BuildContext context, AppTokens tokens) {
    final IconData icon;
    final String title;
    final String? badgeText;

    if (selectedNodes.length > 1) {
      icon = LucideIcons.layers;
      title = '${selectedNodes.length} selected';
      badgeText = 'Multi';
    } else if (selectedNodes.length == 1) {
      final node = selectedNodes.single;
      icon = CanvasNodeToolMetadata.iconForNode(node);
      title = node.name?.trim().isNotEmpty == true
          ? node.name!.trim()
          : CanvasNodeToolMetadata.labelForNode(node);
      badgeText = '${node.width.round()}×${node.height.round()}';
    } else if (selectedEdge != null) {
      icon = LucideIcons.moveUpRight;
      title =
          (selectedEdge!.sourceNodeId != null ||
              selectedEdge!.targetNodeId != null)
          ? 'Smart Connector'
          : 'Arrow';
      badgeText = '${selectedEdge!.strokeWidth.round()}px';
    } else {
      icon = CanvasToolArtwork.iconFor(activeTool);
      title = CanvasToolRegistry.byTool(activeTool)?.label ?? activeTool.name;
      badgeText = 'Tool';
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.xs + 2,
        AppSpacing.xs,
        AppSpacing.xs + 2,
      ),
      child: Row(
        children: [
          Icon(icon, size: 14, color: tokens.accent),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: tokens.text,
              ),
            ),
          ),
          if (badgeText.isNotEmpty) ...[
            const SizedBox(width: AppSpacing.xs),
            Text(
              badgeText,
              style: AppTypography.mono(
                context,
                color: tokens.textMuted,
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
              ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
            ),
          ],
          UiIconButton(
            key: const ValueKey('canvas-right-style-panel-collapse'),
            icon: LucideIcons.chevronRight,
            tooltip: 'Collapse Style Panel',
            size: UiButtonSize.sm,
            onPressed: onToggleCollapsed,
          ),
        ],
      ),
    );
  }

  Widget _buildDrawingStudioTabbedBody(
    BuildContext context,
    WidgetRef ref,
    AppTokens tokens, {
    required DrawingRightInspectorTab activeTab,
    required DrawingPaperPayload payload,
  }) {
    final colorScheme = shadcn.Theme.of(context).colorScheme;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          key: const ValueKey('right-drawing-studio-tabs'),
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: colorScheme.muted,
            borderRadius: BorderRadius.circular(AppRadius.control),
            border: Border.all(
              color: tokens.panelBorder,
              width: AppBorder.thin,
            ),
          ),
          child: Row(
            children: [
              for (final tab in DrawingRightInspectorTab.values)
                Expanded(
                  child: Tooltip(
                    message: '${tab.label} panel',
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        key: ValueKey('right-studio-tab-${tab.name}'),
                        borderRadius: BorderRadius.circular(
                          AppRadius.control - 2,
                        ),
                        onTap: () =>
                            ref
                                    .read(
                                      drawingRightInspectorTabProvider.notifier,
                                    )
                                    .state =
                                tab,
                        child: AnimatedContainer(
                          duration: disableAnimations
                              ? Duration.zero
                              : AppMotion.short,
                          curve: AppMotion.smoothCurve,
                          padding: const EdgeInsets.symmetric(
                            vertical: AppSpacing.xs,
                          ),
                          decoration: BoxDecoration(
                            color: activeTab == tab
                                ? tokens.panelElevated
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(
                              AppRadius.control - 2,
                            ),
                            border: activeTab == tab
                                ? Border.all(
                                    color: tokens.panelBorder,
                                    width: AppBorder.thin,
                                  )
                                : null,
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                switch (tab) {
                                  DrawingRightInspectorTab.brush =>
                                    LucideIcons.brush,
                                  DrawingRightInspectorTab.layers =>
                                    LucideIcons.layers,
                                  DrawingRightInspectorTab.color =>
                                    LucideIcons.palette,
                                  DrawingRightInspectorTab.studio =>
                                    LucideIcons.slidersHorizontal,
                                },
                                size: 13,
                                color: activeTab == tab
                                    ? tokens.text
                                    : tokens.textMuted,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                tab.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(
                                      fontSize: 10.5,
                                      color: activeTab == tab
                                          ? tokens.text
                                          : tokens.textMuted,
                                      fontWeight: activeTab == tab
                                          ? FontWeight.w600
                                          : FontWeight.w500,
                                    ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        switch (activeTab) {
          DrawingRightInspectorTab.brush => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              StudioInline3DPaintStyleSection(initialPayload: payload),
              StudioContextualToolStrip(initialPayload: payload),
              _buildBody(context, ref, tokens),
            ],
          ),
          DrawingRightInspectorTab.layers => StudioLayerPanel(
            initialPayload: payload,
            embeddedInInspector: true,
          ),
          DrawingRightInspectorTab.color => StudioColorPanel(
            initialPayload: payload,
            embeddedInInspector: true,
          ),
          DrawingRightInspectorTab.studio => StudioInlineRightStudioTab(
            initialPayload: payload,
            onExitToInfiniteCanvas: onExitDrawingStudioToCanvas,
            availablePapers: availableDrawingPapers,
            activePaperNodeId: activeDrawingPaperNodeId,
            onSelectPaperNode: onSelectDrawingPaperNode,
            onCreatePaperNode: onCreateDrawingPaperNode,
          ),
        },
      ],
    );
  }

  Widget _buildBody(BuildContext context, WidgetRef ref, AppTokens tokens) {
    if (selectedNodes.length > 1) {
      return _buildMultiSelectionBody(context, ref, tokens);
    }
    if (selectedNodes.length == 1) {
      return _buildSingleNodeBody(context, ref, tokens, selectedNodes.single);
    }
    if (selectedEdge != null) {
      return _buildEdgeBody(context, ref, tokens, selectedEdge!);
    }
    return _buildActiveToolDefaultsBody(context, ref, tokens);
  }

  // ---------------------------------------------------------------------------
  // 1. Selected CanvasEdge (Arrow / Smart Connector)
  // ---------------------------------------------------------------------------
  Widget _buildEdgeBody(
    BuildContext context,
    WidgetRef ref,
    AppTokens tokens,
    CanvasEdge edge,
  ) {
    final canEdit = !readOnly;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _sectionLabel(context, tokens, 'Stroke'),
        const SizedBox(height: AppSpacing.xs),
        _colorRow(
          context,
          tokens,
          colors: _strokeSwatches,
          selected: edge.strokeColor,
          allowTransparent: false,
          onPick: canEdit
              ? (c) => onUpdateEdge(edge.copyWith(strokeColor: c))
              : null,
        ),
        _sectionDivider(tokens),
        _sectionLabel(
          context,
          tokens,
          'Stroke width',
          trailing: '${edge.strokeWidth.round()} px',
        ),
        const SizedBox(height: AppSpacing.xs),
        _segmentedRow<double>(
          context,
          tokens,
          value: _closestWidthBucket(edge.strokeWidth),
          items: const [
            (1.5, 'S', null),
            (2.5, 'M', null),
            (4.0, 'L', null),
            (7.0, 'XL', null),
          ],
          onSelected: canEdit
              ? (w) => onUpdateEdge(edge.copyWith(strokeWidth: w))
              : null,
        ),
        const SizedBox(height: AppSpacing.xs),
        UiSlider(
          value: edge.strokeWidth.clamp(1.0, 24.0),
          min: 1.0,
          max: 24.0,
          onChanged: canEdit
              ? (w) => onUpdateEdge(edge.copyWith(strokeWidth: w))
              : null,
        ),
        _sectionDivider(tokens),
        _sectionLabel(context, tokens, 'Stroke style'),
        const SizedBox(height: AppSpacing.xs),
        _strokeStyleRow(
          context,
          tokens,
          active: edge.strokeStyle,
          keyPrefix: 'right-style-edge-style',
          onChanged: canEdit
              ? (s) => onUpdateEdge(edge.copyWith(strokeStyle: s))
              : null,
        ),
        _sectionDivider(tokens),
        _sectionLabel(context, tokens, 'Routing'),
        const SizedBox(height: AppSpacing.xs),
        _routingRow(
          context,
          tokens,
          key: const ValueKey('right-style-edge-routing'),
          active: edge.routing,
          onChanged: canEdit
              ? (r) => onUpdateEdge(edge.copyWith(routing: r))
              : null,
        ),
        _sectionDivider(tokens),
        _sectionLabel(context, tokens, 'Arrowheads'),
        const SizedBox(height: AppSpacing.xs),
        Row(
          children: [
            Expanded(
              child: _markerCycleButton(
                context,
                tokens,
                key: const ValueKey('right-style-edge-start-marker'),
                marker: edge.startMarker,
                isStart: true,
                tooltip: 'Start Head: ${edge.startMarker.name}',
                onTap: canEdit
                    ? () {
                        const vals = LineMarker.values;
                        final next =
                            vals[(vals.indexOf(edge.startMarker) + 1) %
                                vals.length];
                        onUpdateEdge(edge.copyWith(startMarker: next));
                      }
                    : null,
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
            UiIconButton(
              key: const ValueKey('right-style-edge-flip'),
              icon: LucideIcons.arrowLeftRight,
              tooltip: 'Flip Direction',
              size: UiButtonSize.sm,
              onPressed: canEdit
                  ? () => onUpdateEdge(
                      edge.copyWith(
                        sourceNodeId: edge.targetNodeId,
                        sourceAnchor: edge.targetAnchor,
                        sourceNormalizedAnchor: edge.targetNormalizedAnchor,
                        sourcePoint: edge.targetPoint,
                        targetNodeId: edge.sourceNodeId,
                        targetAnchor: edge.sourceAnchor,
                        targetNormalizedAnchor: edge.sourceNormalizedAnchor,
                        targetPoint: edge.sourcePoint,
                        waypoints: edge.waypoints.reversed.toList(
                          growable: false,
                        ),
                      ),
                    )
                  : null,
            ),
            const SizedBox(width: AppSpacing.xs),
            Expanded(
              child: _markerCycleButton(
                context,
                tokens,
                key: const ValueKey('right-style-edge-end-marker'),
                marker: edge.endMarker,
                isStart: false,
                tooltip: 'End Head: ${edge.endMarker.name}',
                onTap: canEdit
                    ? () {
                        const vals = LineMarker.values;
                        final next =
                            vals[(vals.indexOf(edge.endMarker) + 1) %
                                vals.length];
                        onUpdateEdge(edge.copyWith(endMarker: next));
                      }
                    : null,
              ),
            ),
          ],
        ),
        _sectionDivider(tokens),
        _sectionLabel(context, tokens, 'Actions'),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            if (canEdit && onEditEdgeLabel != null)
              _actionTile(
                context,
                tokens,
                key: const ValueKey('right-style-edge-label'),
                icon: LucideIcons.pencil,
                label: edge.label?.isNotEmpty == true ? 'Edit Label' : 'Label',
                onTap: onEditEdgeLabel!,
              ),
            if (canEdit && onDuplicateEdge != null)
              _actionTile(
                context,
                tokens,
                icon: LucideIcons.copy,
                tooltip: 'Duplicate',
                onTap: onDuplicateEdge!,
              ),
            if (canEdit && onDeleteEdge != null)
              _actionTile(
                context,
                tokens,
                key: const ValueKey('right-style-edge-delete'),
                icon: LucideIcons.trash2,
                tooltip: 'Delete Arrow',
                destructive: true,
                onTap: onDeleteEdge!,
              ),
          ],
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // 2. Multi-Selection Body
  // ---------------------------------------------------------------------------
  Widget _buildMultiSelectionBody(
    BuildContext context,
    WidgetRef ref,
    AppTokens tokens,
  ) {
    final notifier = ref.read(documentNodesProvider.notifier);
    final ids = selectedNodes.map((n) => n.id).toList(growable: false);
    final allLocked = selectedNodes.every((n) => n.locked);
    final canEdit = !readOnly;
    final avgOpacity =
        selectedNodes.fold<double>(0.0, (sum, n) => sum + n.opacity) /
        selectedNodes.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _sectionLabel(context, tokens, 'Align'),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: 4,
          runSpacing: 4,
          children: [
            UiIconButton(
              key: const ValueKey('right-multi-align-left'),
              icon: LucideIcons.arrowLeftToLine,
              tooltip: 'Align Left',
              size: UiButtonSize.sm,
              onPressed: canEdit
                  ? () => notifier.alignNodes(ids, AlignmentType.left)
                  : null,
            ),
            UiIconButton(
              key: const ValueKey('right-multi-align-center'),
              icon: LucideIcons.arrowLeftRight,
              tooltip: 'Align Horizontal Center',
              size: UiButtonSize.sm,
              onPressed: canEdit
                  ? () => notifier.alignNodes(ids, AlignmentType.center)
                  : null,
            ),
            UiIconButton(
              key: const ValueKey('right-multi-align-right'),
              icon: LucideIcons.arrowRightToLine,
              tooltip: 'Align Right',
              size: UiButtonSize.sm,
              onPressed: canEdit
                  ? () => notifier.alignNodes(ids, AlignmentType.right)
                  : null,
            ),
            UiIconButton(
              key: const ValueKey('right-multi-align-top'),
              icon: LucideIcons.arrowUpToLine,
              tooltip: 'Align Top',
              size: UiButtonSize.sm,
              onPressed: canEdit
                  ? () => notifier.alignNodes(ids, AlignmentType.top)
                  : null,
            ),
            UiIconButton(
              key: const ValueKey('right-multi-align-middle'),
              icon: LucideIcons.arrowUpDown,
              tooltip: 'Align Vertical Middle',
              size: UiButtonSize.sm,
              onPressed: canEdit
                  ? () => notifier.alignNodes(ids, AlignmentType.middle)
                  : null,
            ),
            UiIconButton(
              key: const ValueKey('right-multi-align-bottom'),
              icon: LucideIcons.arrowDownToLine,
              tooltip: 'Align Bottom',
              size: UiButtonSize.sm,
              onPressed: canEdit
                  ? () => notifier.alignNodes(ids, AlignmentType.bottom)
                  : null,
            ),
          ],
        ),
        if (selectedNodes.length >= 3) ...[
          const SizedBox(height: AppSpacing.xs),
          Row(
            children: [
              Expanded(
                child: _actionTile(
                  context,
                  tokens,
                  key: const ValueKey('right-multi-distribute-h'),
                  icon: LucideIcons.columns3,
                  label: 'Distribute H',
                  onTap: () => notifier.distributeNodes(
                    ids,
                    DistributionType.horizontal,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: _actionTile(
                  context,
                  tokens,
                  key: const ValueKey('right-multi-distribute-v'),
                  icon: LucideIcons.rows3,
                  label: 'Distribute V',
                  onTap: () =>
                      notifier.distributeNodes(ids, DistributionType.vertical),
                ),
              ),
            ],
          ),
        ],
        _sectionDivider(tokens),
        FigmaMultiSelectActionsBar(
          enabled: canEdit,
          supportsBoolean:
              selectedNodes.length >= 2 &&
              selectedNodes.every(ShapeBooleanEngine.supportsBooleanNode),
          onFrameSelection: onFrameSelection,
          onAddAutoLayout: onToggleAutoLayout,
          onCreateComponent: onCreateComponent,
          onBooleanOp: onBooleanOperation,
          onFlattenToVector: onFlattenToVector,
        ),
        _sectionDivider(tokens),
        _sectionLabel(context, tokens, 'Batch Fill'),
        const SizedBox(height: AppSpacing.xs),
        _colorRow(
          context,
          tokens,
          colors: _fillSwatches,
          selected: null,
          allowTransparent: true,
          onPick: canEdit
              ? (c) => notifier.updateNodes([
                  for (final n in selectedNodes)
                    NodeAppearanceAdapter(n).withFillColor(c),
                ], historyName: 'Batch fill')
              : null,
        ),
        _sectionDivider(tokens),
        _sectionLabel(context, tokens, 'Batch Stroke'),
        const SizedBox(height: AppSpacing.xs),
        _colorRow(
          context,
          tokens,
          colors: _strokeSwatches,
          selected: null,
          allowTransparent: false,
          onPick: canEdit
              ? (c) => notifier.updateNodes([
                  for (final n in selectedNodes)
                    NodeAppearanceAdapter(n).withStrokeColor(c),
                ], historyName: 'Batch stroke')
              : null,
        ),
        _sectionDivider(tokens),
        _sectionLabel(
          context,
          tokens,
          'Opacity',
          trailing: '${(avgOpacity * 100).round()}%',
        ),
        UiSlider(
          key: const ValueKey('right-multi-opacity-slider'),
          value: avgOpacity.clamp(0.05, 1.0),
          min: 0.05,
          max: 1.0,
          onChanged: canEdit
              ? (v) => notifier.updateNodes([
                  for (final n in selectedNodes) n.copyWith(opacity: v),
                ], historyName: 'Batch opacity')
              : null,
        ),
        _sectionDivider(tokens),
        _sectionLabel(context, tokens, 'Actions'),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            if (canEdit && onGroupSelection != null)
              _actionTile(
                context,
                tokens,
                key: const ValueKey('right-multi-group'),
                icon: LucideIcons.layers,
                label: 'Group',
                onTap: onGroupSelection!,
              ),
            if (canEdit && onSendToNote != null)
              _actionTile(
                context,
                tokens,
                key: const ValueKey('canvas-send-selection-to-note'),
                icon: LucideIcons.squarePen,
                label: 'To Note',
                onTap: onSendToNote!,
              ),
            if (canEdit)
              _actionTile(
                context,
                tokens,
                icon: allLocked ? LucideIcons.lock : LucideIcons.lockOpen,
                tooltip: allLocked ? 'Unlock All' : 'Lock All',
                selected: allLocked,
                onTap: () => notifier.updateNodes([
                  for (final n in selectedNodes) n.copyWith(locked: !allLocked),
                ], historyName: 'Toggle lock'),
              ),
            if (canEdit && onDuplicateSelection != null)
              _actionTile(
                context,
                tokens,
                icon: LucideIcons.files,
                tooltip: 'Duplicate Selected',
                onTap: onDuplicateSelection!,
              ),
            if (canEdit && onDeleteSelection != null)
              _actionTile(
                context,
                tokens,
                icon: LucideIcons.trash2,
                tooltip: 'Delete Selected',
                destructive: true,
                onTap: onDeleteSelection!,
              ),
          ],
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // 3. Single Node Body (Tailored per Tool Type + Universal Style/Layers)
  // ---------------------------------------------------------------------------
  Widget _buildSingleNodeBody(
    BuildContext context,
    WidgetRef ref,
    AppTokens tokens,
    CanvasNode node,
  ) {
    final canEdit = !readOnly && !node.locked;
    final adapter = NodeAppearanceAdapter(node);
    final payload = node.payload;
    final morphVariants =
        payload is TodoListPayload && payload.plannerView != null
        ? const <NodeMorphVariant>[]
        : NodeMorpher.variantsFor(node.type);

    final toolSpecificSections = _buildToolSectionsForNode(
      context,
      ref,
      tokens,
      node,
      canEdit: canEdit,
    );

    final showShapeOrColor =
        adapter.supportsStroke ||
        adapter.supportsFill ||
        adapter.supportsStrokeWidth ||
        adapter.supportsCornerRadius ||
        adapter.supportsShadow;

    final showTypography =
        adapter.supportsTypography ||
        (payload is ShapePayload &&
            node.type != NodeType.line &&
            node.type != NodeType.arrow);

    final allNodes = ref.watch(documentNodesProvider);
    final parentFrame = node.parentId == null
        ? null
        : allNodes
              .where(
                (n) =>
                    n.id == node.parentId &&
                    n.type == NodeType.frame &&
                    n.payload is FramePayload &&
                    (n.payload as FramePayload).effectiveFlow !=
                        FrameFlow.freeform,
              )
              .firstOrNull;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (parentFrame != null) ...[
          FigmaChildAutoLayoutSizingBar(
            node: node,
            enabled: canEdit,
            onUpdateNode: onUpdateNode,
          ),
          _sectionDivider(tokens),
        ],
        if (morphVariants.isNotEmpty && canEdit) ...[
          _sectionLabel(context, tokens, NodeMorpher.familyLabelFor(node.type)),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              for (final variant in morphVariants)
                _actionTile(
                  context,
                  tokens,
                  key: ValueKey('right-style-morph-${variant.targetType.name}'),
                  icon: variant.icon,
                  label: variant.label,
                  selected: variant.targetType == node.type,
                  onTap: () =>
                      onUpdateNode(NodeMorpher.morph(node, variant.targetType)),
                ),
            ],
          ),
          _sectionDivider(tokens),
        ],
        if (toolSpecificSections.isNotEmpty) ...[
          ...toolSpecificSections,
          _sectionDivider(tokens),
        ],
        if (adapter.supportsStroke) ...[
          _sectionLabel(context, tokens, 'Stroke'),
          const SizedBox(height: AppSpacing.xs),
          _colorRow(
            context,
            tokens,
            colors: _strokeSwatches,
            selected: adapter.strokeColor,
            allowTransparent: false,
            onPick: canEdit
                ? (c) => onUpdateNode(adapter.withStrokeColor(c))
                : null,
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
        if (adapter.supportsFill) ...[
          _sectionLabel(context, tokens, 'Background'),
          const SizedBox(height: AppSpacing.xs),
          _colorRow(
            context,
            tokens,
            colors: _fillSwatches,
            selected: adapter.fillColor,
            allowTransparent:
                payload is ShapePayload || payload is VectorPathPayload,
            onPick: canEdit
                ? (c) => onUpdateNode(adapter.withFillColor(c))
                : null,
          ),
          if (payload is ShapePayload &&
              node.type != NodeType.line &&
              node.type != NodeType.arrow) ...[
            const SizedBox(height: AppSpacing.xs),
            _fillModeRow(
              context,
              tokens,
              node: node,
              payload: payload,
              canEdit: canEdit,
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
        ],
        if (adapter.supportsStrokeWidth) ...[
          _sectionLabel(
            context,
            tokens,
            'Stroke width',
            trailing: '${(adapter.strokeWidth ?? 2).round()} px',
          ),
          const SizedBox(height: AppSpacing.xs),
          _segmentedRow<double>(
            context,
            tokens,
            value: _closestWidthBucket(adapter.strokeWidth ?? 2.0),
            items: const [
              (1.5, 'S', null),
              (2.5, 'M', null),
              (4.0, 'L', null),
              (7.0, 'XL', null),
            ],
            onSelected: canEdit
                ? (w) => onUpdateNode(adapter.withStrokeWidth(w))
                : null,
          ),
          const SizedBox(height: AppSpacing.xs),
        ],
        if (payload is ShapePayload) ...[
          _sectionLabel(context, tokens, 'Stroke style'),
          const SizedBox(height: AppSpacing.xs),
          _strokeStyleRow(
            context,
            tokens,
            active: payload.strokeStyle,
            keyPrefix: 'right-style-shape-style',
            onChanged: canEdit
                ? (s) => onUpdateNode(
                    node.copyWith(payload: payload.copyWith(strokeStyle: s)),
                  )
                : null,
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
        if (adapter.supportsCornerRadius) ...[
          _sectionLabel(
            context,
            tokens,
            'Edges',
            trailing: '${(adapter.cornerRadius ?? 0).round()}px',
          ),
          const SizedBox(height: AppSpacing.xs),
          Row(
            children: [
              Expanded(
                child: _edgeCornerButton(
                  context,
                  tokens,
                  rounded: false,
                  selected: (adapter.cornerRadius ?? 0) < 1.0,
                  onTap: canEdit
                      ? () => onUpdateNode(adapter.withCornerRadius(0))
                      : null,
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: _edgeCornerButton(
                  context,
                  tokens,
                  rounded: true,
                  selected: (adapter.cornerRadius ?? 0) >= 1.0,
                  onTap: canEdit
                      ? () => onUpdateNode(
                          adapter.withCornerRadius(
                            (adapter.cornerRadius ?? 0) >= 1.0 ? 14 : 14,
                          ),
                        )
                      : null,
                ),
              ),
              if (adapter.supportsShadow) ...[
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  flex: 2,
                  child: _actionTile(
                    context,
                    tokens,
                    key: const ValueKey('right-style-shadow-toggle'),
                    icon: LucideIcons.layers,
                    label: 'Shadow',
                    selected: adapter.hasShadow,
                    onTap: canEdit
                        ? () => onUpdateNode(
                            adapter.withShadow(hasShadow: !adapter.hasShadow),
                          )
                        : null,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
        ] else if (adapter.supportsShadow) ...[
          _actionTile(
            context,
            tokens,
            key: const ValueKey('right-style-shadow-toggle'),
            icon: LucideIcons.layers,
            label: 'Drop Shadow',
            selected: adapter.hasShadow,
            onTap: canEdit
                ? () => onUpdateNode(
                    adapter.withShadow(hasShadow: !adapter.hasShadow),
                  )
                : null,
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
        if (showTypography) ...[
          if (showShapeOrColor) _sectionDivider(tokens),
          ..._buildTypographyControls(
            context,
            tokens,
            node: node,
            adapter: adapter,
            canEdit: canEdit,
          ),
        ],
        if (showShapeOrColor || showTypography) _sectionDivider(tokens),
        _sectionLabel(
          context,
          tokens,
          'Opacity',
          trailing: '${(node.opacity * 100).round()}%',
        ),
        UiSlider(
          key: const ValueKey('right-style-opacity-slider'),
          value: node.opacity.clamp(0.05, 1.0),
          min: 0.05,
          max: 1.0,
          onChanged: canEdit
              ? (v) => onUpdateNode(node.copyWith(opacity: v))
              : null,
        ),
        _sectionDivider(tokens),
        _sectionLabel(context, tokens, 'Layers'),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: 4,
          runSpacing: 4,
          children: [
            UiIconButton(
              icon: LucideIcons.arrowDownToLine,
              tooltip: 'Send to Back',
              size: UiButtonSize.sm,
              onPressed: !readOnly && onSendToBack != null
                  ? () => onSendToBack!(node)
                  : null,
            ),
            UiIconButton(
              icon: LucideIcons.arrowDown,
              tooltip: 'Send Backward',
              size: UiButtonSize.sm,
              onPressed: !readOnly && onSendBackward != null
                  ? () => onSendBackward!(node)
                  : null,
            ),
            UiIconButton(
              icon: LucideIcons.arrowUp,
              tooltip: 'Bring Forward',
              size: UiButtonSize.sm,
              onPressed: !readOnly && onBringForward != null
                  ? () => onBringForward!(node)
                  : null,
            ),
            UiIconButton(
              icon: LucideIcons.arrowUpToLine,
              tooltip: 'Bring to Front',
              size: UiButtonSize.sm,
              onPressed: !readOnly && onBringToFront != null
                  ? () => onBringToFront!(node)
                  : null,
            ),
          ],
        ),
        _sectionDivider(tokens),
        _sectionLabel(context, tokens, 'Actions'),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            if (!readOnly && onSendToNote != null)
              UiIconButton(
                key: const ValueKey('canvas-send-selection-to-note'),
                icon: LucideIcons.squarePen,
                tooltip: 'Send Selection to Note',
                size: UiButtonSize.sm,
                onPressed: onSendToNote,
              ),
            if (canComment && !readOnly && onAddComment != null)
              UiIconButton(
                key: const ValueKey('right-style-comment'),
                icon: LucideIcons.messageSquare,
                tooltip: 'Add Comment',
                size: UiButtonSize.sm,
                onPressed: () => onAddComment!(node),
              ),
            if (!readOnly && onToggleVisibility != null)
              UiIconButton(
                key: const ValueKey('right-style-visibility'),
                icon: node.visible ? LucideIcons.eye : LucideIcons.eyeOff,
                tooltip: node.visible ? 'Hide' : 'Show',
                size: UiButtonSize.sm,
                selected: !node.visible,
                onPressed: () => onToggleVisibility!(node),
              ),
            if (!readOnly && onToggleLock != null)
              UiIconButton(
                key: const ValueKey('right-style-lock'),
                icon: node.locked ? LucideIcons.lock : LucideIcons.lockOpen,
                tooltip: node.locked ? 'Unlock' : 'Lock',
                size: UiButtonSize.sm,
                selected: node.locked,
                onPressed: () => onToggleLock!(node),
              ),
            if (canEdit && onDuplicateSelection != null)
              UiIconButton(
                key: const ValueKey('right-style-duplicate'),
                icon: LucideIcons.copy,
                tooltip: 'Duplicate',
                size: UiButtonSize.sm,
                onPressed: onDuplicateSelection,
              ),
            if (!readOnly && !node.locked && onDeleteSelection != null)
              UiIconButton(
                key: const ValueKey('right-style-delete'),
                icon: LucideIcons.trash2,
                tooltip: 'Delete',
                size: UiButtonSize.sm,
                color: tokens.danger,
                onPressed: onDeleteSelection,
              ),
          ],
        ),
        if (payload is Model3DPayload) ...[
          _sectionDivider(tokens),
          _InlineShowMoreSection(
            key: ValueKey('right-style-model3d-advanced-${node.id}'),
            toggleKey: const ValueKey('right-style-model3d-show-more'),
            transformKeyPrefix: 'right-style-model3d',
            minExtent: 24.0,
            node: node,
            canEdit: canEdit,
            onUpdateNode: onUpdateNode,
            advancedBuilder: (_) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Model3DInspectorControls(
                  node: node,
                  payload: payload,
                  embedded: true,
                  onReset: onResetModel3d == null
                      ? null
                      : () => onResetModel3d!(node),
                  onRetry: onRetryModel3d == null
                      ? null
                      : () => onRetryModel3d!(node),
                  onReplace: onReplaceModel3d == null
                      ? null
                      : () => onReplaceModel3d!(node),
                ),
                Divider(
                  color: tokens.panelBorder,
                  height: AppSpacing.lg,
                  thickness: AppBorder.thin,
                ),
                SpecialistPayloadStyleSection(
                  node: node,
                  enabled: canEdit,
                  onUpdateNode: onUpdateNode,
                ),
                const SizedBox(height: AppSpacing.sm),
                UniversalEffectsAndBlendSection(
                  node: node,
                  enabled: canEdit,
                  onUpdateNode: onUpdateNode,
                ),
                const SizedBox(height: AppSpacing.sm),
                UniversalFiltersAndGradingSection(
                  node: node,
                  enabled: canEdit,
                  onUpdateNode: onUpdateNode,
                ),
                const SizedBox(height: AppSpacing.sm),
                UniversalSurfaceAndClipSection(
                  node: node,
                  enabled: canEdit,
                  onUpdateNode: onUpdateNode,
                ),
              ],
            ),
          ),
        ] else if (allPropertiesInlineBuilder != null ||
            allPropertiesPopoverBuilder != null) ...[
          _sectionDivider(tokens),
          _InlineShowMoreSection(
            key: ValueKey('right-style-show-more-section-${node.id}'),
            toggleKey: const ValueKey('right-style-show-more'),
            transformKeyPrefix: 'right-style-transform',
            minExtent: 1.0,
            node: node,
            canEdit: canEdit,
            onUpdateNode: onUpdateNode,
            advancedBuilder: (inlineCtx) => IgnorePointer(
              ignoring: !canEdit,
              child: Opacity(
                opacity: canEdit ? 1.0 : AppOpacity.disabled,
                child:
                    allPropertiesInlineBuilder?.call(inlineCtx) ??
                    allPropertiesPopoverBuilder!(inlineCtx, () {}),
              ),
            ),
          ),
        ],
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // 4. Active Tool Defaults Body (Before Drawing / Placing Objects)
  // ---------------------------------------------------------------------------
  Widget _buildActiveToolDefaultsBody(
    BuildContext context,
    WidgetRef ref,
    AppTokens tokens,
  ) {
    final defaults = ref.watch(canvasToolDefaultsProvider);
    final notifier = ref.read(canvasToolDefaultsProvider.notifier);

    if (activeTool == CanvasTool.brush ||
        activeTool == CanvasTool.highlight ||
        activeTool == CanvasTool.pen ||
        activeTool == CanvasTool.eraser ||
        activeTool == CanvasTool.annotate ||
        activeTool == CanvasTool.sketchCard ||
        activeTool == CanvasTool.laser) {
      final brush = ref.watch(activeBrushConfigProvider);
      final brushNotifier = ref.read(activeBrushConfigProvider.notifier);
      final autoSnap = ref.watch(drawAutoSnapShapeProvider);
      final opacityPct = (brush.opacity * 100).round();
      final myPaintCatalog = ref.watch(myPaintBrushPresetsProvider);
      final enginePresets = <BrushStudioConfig>[
        ...BrushStudioConfig.builtInPresets,
        ...?myPaintCatalog.valueOrNull,
      ];
      final brushLibraryEntries = CanvasBrushLibraryEntry.fromPresets(
        enginePresets: enginePresets,
        activeEnginePreset: brush.engineConfig,
      );
      final drawingState = activeDrawingPaperPayload != null
          ? ref.watch(drawingStudioProviderFamily(activeDrawingPaperPayload!))
          : null;
      final is3DSceneActive =
          drawingState != null && drawingState.payload.scene3d.enabled;
      final isPaint3DActive = is3DSceneActive && drawingState.paint3DModeActive;
      final isCanvasPaintActive =
          !is3DSceneActive &&
          activeTool == CanvasTool.brush &&
          brush.paintModeActive;
      final isPaintActive = isPaint3DActive || isCanvasPaintActive;
      const opacityLevels = <double>[1.0, 0.75, 0.45, 0.25];
      final colorScheme = shadcn.Theme.of(context).colorScheme;
      final disableAnimations = MediaQuery.disableAnimationsOf(context);
      Widget buildDrawPaintSwitcher() {
        Widget segment({
          required Key key,
          required IconData icon,
          required String label,
          required bool active,
          required VoidCallback onTap,
        }) {
          return Expanded(
            child: Semantics(
              button: true,
              selected: active,
              label: label,
              child: UiPressable(
                key: key,
                borderRadius: BorderRadius.circular(AppRadius.control - 2),
                onTap: onTap,
                child: AnimatedContainer(
                  duration: disableAnimations ? Duration.zero : AppMotion.short,
                  curve: AppMotion.smoothCurve,
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.xs,
                    vertical: AppSpacing.xs,
                  ),
                  decoration: BoxDecoration(
                    color: active ? tokens.panelElevated : Colors.transparent,
                    borderRadius: BorderRadius.circular(AppRadius.control - 2),
                    border: active
                        ? Border.all(
                            color: tokens.panelBorder,
                            width: AppBorder.thin,
                          )
                        : null,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        icon,
                        size: 13,
                        color: active ? tokens.accent : tokens.textMuted,
                      ),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                color: active ? tokens.text : tokens.textMuted,
                                fontWeight: active
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                              ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }

        return Container(
          key: const ValueKey('style-panel-draw-paint-switcher'),
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: colorScheme.muted,
            borderRadius: BorderRadius.circular(AppRadius.control),
            border: Border.all(
              color: tokens.panelBorder,
              width: AppBorder.thin,
            ),
          ),
          child: Row(
            children: [
              segment(
                key: const ValueKey('canvas-draw-mode-btn'),
                icon: LucideIcons.pen,
                label: 'Draw Brush',
                active: !brush.paintModeActive,
                onTap: () => brushNotifier.setPaintModeActive(false),
              ),
              segment(
                key: const ValueKey('canvas-paint-mode-btn'),
                icon: LucideIcons.paintbrush,
                label: 'Paint Brush',
                active: brush.paintModeActive,
                onTap: () => brushNotifier.setPaintModeActive(true),
              ),
            ],
          ),
        );
      }

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (activeTool == CanvasTool.brush && !is3DSceneActive) ...[
            buildDrawPaintSwitcher(),
            if (isCanvasPaintActive) ...[
              const SizedBox(height: AppSpacing.sm),
              Feather3DPaintBrushPicker(
                activeMode: brush.paintMode,
                activeBlendMode: brush.paintBlendMode,
                activeGrain: brush.paintGrain,
                paintColor: brush.color,
                strokeWidth: brush.strokeWidth,
                opacity: brush.opacity,
                show3DControls: false,
                onSelectMode: brushNotifier.setPaintMode,
                onSelectBlendMode: brushNotifier.setPaintBlendMode,
                onSelectGrain: brushNotifier.setPaintGrain,
              ),
            ],
            _sectionDivider(tokens),
          ],
          if (activeTool == CanvasTool.eraser) ...[
            _sectionLabel(context, tokens, 'Eraser mode'),
            const SizedBox(height: AppSpacing.xs),
            _segmentedRow<EraserMode>(
              context,
              tokens,
              value: brush.eraserMode,
              items: const [
                (EraserMode.stroke, 'Stroke', null),
                (EraserMode.segment, 'Segment', null),
              ],
              onSelected: brushNotifier.setEraserMode,
            ),
            _sectionDivider(tokens),
            _sectionLabel(
              context,
              tokens,
              'Eraser size',
              trailing: '${brush.strokeWidth.round()} px',
            ),
            const SizedBox(height: AppSpacing.xs),
            Row(
              children: [
                Expanded(
                  child: UiSlider(
                    key: const ValueKey('brush-width-slider'),
                    value: brush.strokeWidth
                        .clamp(minBrushWidth, maxBrushWidth)
                        .toDouble(),
                    min: minBrushWidth,
                    max: maxBrushWidth,
                    onChanged: (value) =>
                        brushNotifier.setStrokeWidth(value.roundToDouble()),
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                _RightBrushWidthField(
                  value: brush.strokeWidth,
                  onChanged: brushNotifier.setStrokeWidth,
                ),
              ],
            ),
          ] else ...[
            _sectionLabel(
              context,
              tokens,
              isPaintActive ? 'Paint color' : 'Ink color',
            ),
            const SizedBox(height: AppSpacing.xs),
            _colorRow(
              context,
              tokens,
              colors: _strokeSwatches,
              selected: brush.color,
              allowTransparent: false,
              swatchKeyPrefix: 'brush-quick-swatch',
              customColorKey: const ValueKey('brush-color-swatch-target'),
              customColorSemanticLabel: 'Pick brush color',
              onPick: brushNotifier.setColor,
            ),
            _sectionDivider(tokens),
            _sectionLabel(
              context,
              tokens,
              isPaintActive ? 'Paint size' : 'Brush size',
              trailing: '${brush.strokeWidth.round()} px',
            ),
            const SizedBox(height: AppSpacing.xs),
            Row(
              children: [
                Expanded(
                  child: UiSlider(
                    key: const ValueKey('brush-width-slider'),
                    value: brush.strokeWidth
                        .clamp(minBrushWidth, maxBrushWidth)
                        .toDouble(),
                    min: minBrushWidth,
                    max: maxBrushWidth,
                    onChanged: (value) =>
                        brushNotifier.setStrokeWidth(value.roundToDouble()),
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                _RightBrushWidthField(
                  value: brush.strokeWidth,
                  onChanged: brushNotifier.setStrokeWidth,
                ),
              ],
            ),
            if (!isPaintActive) _sectionDivider(tokens),
            if ((activeTool == CanvasTool.brush ||
                    activeTool == CanvasTool.highlight) &&
                !isPaintActive) ...[
              _sectionLabel(
                context,
                tokens,
                'Brush library',
                trailing:
                    brush.engineConfig?.name ?? brush.brushType.displayLabel,
              ),
              const SizedBox(height: AppSpacing.xs),
              SizedBox(
                key: const ValueKey('brush-stroke-preview'),
                height: 30,
                child: CustomPaint(
                  painter: brush.engineConfig == null
                      ? KritaBrushStrokePreviewPainter(
                          brush: KritaBrushCatalog.toStudioBrush(
                            brush.brushType,
                          ),
                          color: brush.color.withValues(
                            alpha: brush.opacity.clamp(0.3, 1.0),
                          ),
                          strokeWidth: brush.strokeWidth.clamp(1.8, 7.5),
                        )
                      : UnifiedCanvasBrushPreviewPainter(
                          config: brush.engineConfig,
                          color: brush.color.withValues(
                            alpha: brush.opacity.clamp(0.3, 1.0),
                          ),
                          paperColor: tokens.panel,
                          strokeWidth: brush.strokeWidth.clamp(2.0, 7.5),
                        ),
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              CanvasBrushLibraryPicker(
                key: const ValueKey('canvas-brush-library-picker'),
                entries: brushLibraryEntries,
                activeBrush: brush.brushType,
                activeEngineConfig: brush.engineConfig,
                inkColor: brush.color.withValues(
                  alpha: brush.opacity.clamp(0.3, 1.0),
                ),
                surfaceColor: tokens.panel,
                strokeWidth: brush.strokeWidth.clamp(2.2, 6.2).toDouble(),
                onSelectCanvasBrush: brushNotifier.setBrushType,
                onSelectEnginePreset: brushNotifier.setBrushEngineConfig,
              ),
              const SizedBox(height: AppSpacing.xs),
              UiButton(
                key: const ValueKey('canvas-brush-studio-open'),
                size: UiButtonSize.sm,
                variant: UiButtonVariant.outline,
                mainAxisSize: MainAxisSize.max,
                semanticsLabel: 'Open Brush Studio',
                prefix: Icon(
                  LucideIcons.slidersHorizontal,
                  size: AppIconSize.compact,
                ),
                onPressed: () async {
                  final payload = DrawingPaperPayload(
                    presetName: 'Brush Studio Settings',
                    pixelWidth: 384,
                    pixelHeight: 384,
                  );
                  final studioProvider = drawingStudioProviderFamily(payload);
                  final keepAlive = ref.listenManual(studioProvider, (_, _) {});
                  try {
                    final initialConfig =
                        brush.engineConfig ??
                        BrushStudioConfig.presetsForEngine(
                          BrushEngineKind.libmypaint,
                        ).first;
                    ref
                        .read(studioProvider.notifier)
                        .setEngineConfig(initialConfig);
                    await showBrushStudioDialog(
                      context,
                      initialPayload: payload,
                    );
                    if (!context.mounted) return;
                    final updatedConfig = ref
                        .read(studioProvider)
                        .activeEngineConfig;
                    if (updatedConfig != null &&
                        (brush.engineConfig != null ||
                            !identical(updatedConfig, initialConfig))) {
                      brushNotifier.setBrushEngineConfig(updatedConfig);
                    }
                  } finally {
                    keepAlive.close();
                  }
                },
                child: const Text('Brush Studio'),
              ),
              if (myPaintCatalog.isLoading) ...[
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Loading MyPaint brush pack…',
                  style: Theme.of(
                    context,
                  ).textTheme.labelSmall?.copyWith(color: tokens.textMuted),
                ),
              ],
              if (myPaintCatalog.hasError) ...[
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'MyPaint brush pack could not be loaded.',
                  style: Theme.of(
                    context,
                  ).textTheme.labelSmall?.copyWith(color: tokens.danger),
                ),
              ],
            ] else if (!isPaintActive) ...[
              _sectionLabel(
                context,
                tokens,
                'Krita brush presets',
                trailing: brush.brushType.displayLabel,
              ),
              const SizedBox(height: AppSpacing.xs),
              SizedBox(
                key: const ValueKey('brush-stroke-preview'),
                height: 22,
                child: CustomPaint(
                  painter: KritaBrushStrokePreviewPainter(
                    brush: KritaBrushCatalog.toStudioBrush(brush.brushType),
                    color: brush.color.withValues(
                      alpha: brush.opacity.clamp(0.3, 1.0),
                    ),
                    strokeWidth: brush.strokeWidth.clamp(1.8, 7.5),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              KritaBrushPicker(
                presets: [
                  for (final preset in KritaBrushCatalog.presets)
                    if (preset.canvasBrush != null) preset,
                ],
                families: KritaBrushCatalog.canvasFamilies,
                activeBrush: KritaBrushCatalog.toStudioBrush(brush.brushType),
                inkColor: brush.color,
                surfaceColor: tokens.panel,
                maxListHeight: 240,
                columns: 2,
                strokeWidth: brush.strokeWidth.clamp(2.2, 6.2).toDouble(),
                itemKeyName: (b) => 'canvas-brush-option-${b.name}',
                onSelected: (preset) {
                  final canvasBrush = preset.canvasBrush;
                  if (canvasBrush != null) {
                    brushNotifier.setBrushType(canvasBrush);
                  }
                },
              ),
            ],
            _sectionDivider(tokens),
            _sectionLabel(context, tokens, 'Opacity', trailing: '$opacityPct%'),
            Row(
              children: [
                Expanded(
                  child: UiSlider(
                    value: brush.opacity.clamp(0.1, 1.0),
                    min: 0.1,
                    max: 1.0,
                    onChanged: brushNotifier.setOpacity,
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                _actionTile(
                  context,
                  tokens,
                  key: const ValueKey('brush-opacity-toggle'),
                  label: '$opacityPct%',
                  selected: brush.opacity < 0.99,
                  onTap: () {
                    var idx = opacityLevels.indexWhere(
                      (v) => (v - brush.opacity).abs() < 0.08,
                    );
                    if (idx < 0) idx = 0;
                    brushNotifier.setOpacity(
                      opacityLevels[(idx + 1) % opacityLevels.length],
                    );
                  },
                ),
              ],
            ),
            _sectionDivider(tokens),
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              children: [
                _actionTile(
                  context,
                  tokens,
                  icon: LucideIcons.spline,
                  label: 'Smooth',
                  selected: brush.smoothCurves,
                  onTap: () =>
                      brushNotifier.setSmoothCurves(!brush.smoothCurves),
                ),
                _actionTile(
                  context,
                  tokens,
                  key: const ValueKey('brush-shape-snap-toggle'),
                  icon: LucideIcons.sparkles,
                  label: 'Auto-Snap',
                  selected: autoSnap,
                  onTap: () =>
                      ref.read(drawAutoSnapShapeProvider.notifier).state =
                          !autoSnap,
                ),
              ],
            ),
          ],
          if (onOpenDrawingStudio != null &&
              activeDrawingPaperPayload == null) ...[
            _sectionDivider(tokens),
            _actionTile(
              context,
              tokens,
              key: const ValueKey('draw-open-paper-studio'),
              icon: LucideIcons.paintbrush,
              label: 'Open Paper Studio',
              onTap: onOpenDrawingStudio!,
            ),
            const SizedBox(height: 120),
          ],
        ],
      );
    }

    if (activeTool == CanvasTool.drawingPaper) {
      final activePreset = ref.watch(activeDrawingPaperPresetProvider);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          _sectionLabel(
            context,
            tokens,
            'Paper preset',
            trailing: activePreset.name,
          ),
          const SizedBox(height: AppSpacing.xxs),
          Text(
            'Choose a preset, then click the canvas to place it.',
            style: Theme.of(
              context,
            ).textTheme.labelSmall?.copyWith(color: tokens.textMuted),
          ),
          const SizedBox(height: AppSpacing.xs),
          for (var i = 0; i < PaperPresetSpec.presets.length; i++) ...[
            if (i > 0) const SizedBox(height: AppSpacing.xs),
            Builder(
              builder: (context) {
                final preset = PaperPresetSpec.presets[i];
                final isSelected = preset.name == activePreset.name;
                return Semantics(
                  button: true,
                  selected: isSelected,
                  label:
                      '${preset.name}, ${preset.pixelWidth} by ${preset.pixelHeight} pixels, ${preset.defaultDpi.toInt()} DPI',
                  child: UiPressable(
                    key: ValueKey('right-style-paper-preset-${preset.name}'),
                    onTap: () =>
                        ref
                                .read(activeDrawingPaperPresetProvider.notifier)
                                .state =
                            preset,
                    borderRadius: BorderRadius.circular(AppRadius.control),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm,
                        vertical: AppSpacing.xs + 2,
                      ),
                      decoration: BoxDecoration(
                        color: isSelected ? tokens.accentSoft : tokens.panel,
                        borderRadius: BorderRadius.circular(AppRadius.control),
                        border: Border.all(
                          color: isSelected
                              ? tokens.accent
                              : tokens.panelBorder,
                          width: AppBorder.thin,
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  preset.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.labelSmall
                                      ?.copyWith(
                                        color: isSelected
                                            ? tokens.accent
                                            : tokens.text,
                                        fontWeight: FontWeight.w600,
                                      ),
                                ),
                                Text(
                                  '${preset.pixelWidth} × ${preset.pixelHeight} px · ${preset.defaultDpi.toInt()} DPI',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.labelSmall
                                      ?.copyWith(
                                        color: tokens.textMuted,
                                        fontSize: AppTypography.metadataSize,
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                ),
                              ],
                            ),
                          ),
                          if (isSelected)
                            Icon(
                              LucideIcons.check,
                              size: 14,
                              color: tokens.accent,
                            ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
          if (onOpenDrawingStudio != null) ...[
            _sectionDivider(tokens),
            _actionTile(
              context,
              tokens,
              key: const ValueKey('draw-open-paper-studio'),
              icon: LucideIcons.paintbrush,
              label: 'Open Paper Studio',
              onTap: onOpenDrawingStudio!,
            ),
          ],
        ],
      );
    }

    if (activeTool == CanvasTool.frame && onSpawnFramePreset != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          FigmaFramePresetsPanel(onSpawnPreset: onSpawnFramePreset!),
          _sectionDivider(tokens),
          _sectionLabel(context, tokens, 'Fill'),
          const SizedBox(height: AppSpacing.xs),
          _colorRow(
            context,
            tokens,
            colors: _fillSwatches,
            selected: defaults.fillColor,
            allowTransparent: true,
            onPick: (c) => notifier.state = defaults.copyWith(fillColor: c),
          ),
        ],
      );
    }

    if (activeTool == CanvasTool.arrow ||
        activeTool == CanvasTool.line ||
        activeTool == CanvasTool.connector) {
      final activeRouting = defaults.edgeRouting ?? ConnectorRouting.curved;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          _sectionLabel(context, tokens, 'Stroke'),
          const SizedBox(height: AppSpacing.xs),
          _colorRow(
            context,
            tokens,
            colors: _strokeSwatches,
            selected: defaults.strokeColor,
            allowTransparent: false,
            onPick: (c) => notifier.state = defaults.copyWith(strokeColor: c),
          ),
          _sectionDivider(tokens),
          _sectionLabel(
            context,
            tokens,
            'Stroke width',
            trailing: '${defaults.strokeWidth.round()} px',
          ),
          const SizedBox(height: AppSpacing.xs),
          _segmentedRow<double>(
            context,
            tokens,
            value: _closestWidthBucket(defaults.strokeWidth),
            items: const [
              (1.5, 'S', null),
              (2.5, 'M', null),
              (4.0, 'L', null),
              (7.0, 'XL', null),
            ],
            onSelected: (w) =>
                notifier.state = defaults.copyWith(strokeWidth: w),
          ),
          _sectionDivider(tokens),
          _sectionLabel(context, tokens, 'Stroke style'),
          const SizedBox(height: AppSpacing.xs),
          _strokeStyleRow(
            context,
            tokens,
            active: defaults.strokeStyle,
            onChanged: (s) =>
                notifier.state = defaults.copyWith(strokeStyle: s),
          ),
          _sectionDivider(tokens),
          _sectionLabel(context, tokens, 'Routing'),
          const SizedBox(height: AppSpacing.xs),
          _routingRow(
            context,
            tokens,
            active: activeRouting,
            onChanged: (r) =>
                notifier.state = defaults.copyWith(edgeRouting: r),
          ),
          _sectionDivider(tokens),
          _sectionLabel(context, tokens, 'Arrowheads'),
          const SizedBox(height: AppSpacing.xs),
          Row(
            children: [
              Expanded(
                child: _markerCycleButton(
                  context,
                  tokens,
                  marker: defaults.startMarker,
                  isStart: true,
                  tooltip: 'Default Start Head: ${defaults.startMarker.name}',
                  onTap: () {
                    const vals = LineMarker.values;
                    final next =
                        vals[(vals.indexOf(defaults.startMarker) + 1) %
                            vals.length];
                    notifier.state = defaults.copyWith(startMarker: next);
                  },
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: _markerCycleButton(
                  context,
                  tokens,
                  marker: defaults.endMarker,
                  isStart: false,
                  tooltip: 'Default End Head: ${defaults.endMarker.name}',
                  onTap: () {
                    const vals = LineMarker.values;
                    final next =
                        vals[(vals.indexOf(defaults.endMarker) + 1) %
                            vals.length];
                    notifier.state = defaults.copyWith(endMarker: next);
                  },
                ),
              ),
            ],
          ),
          _sectionDivider(tokens),
          _sectionLabel(
            context,
            tokens,
            'Opacity',
            trailing: '${(defaults.opacity * 100).round()}%',
          ),
          UiSlider(
            value: defaults.opacity.clamp(0.1, 1.0),
            min: 0.1,
            max: 1.0,
            onChanged: (v) => notifier.state = defaults.copyWith(opacity: v),
          ),
        ],
      );
    }

    if (activeTool == CanvasTool.text ||
        activeTool == CanvasTool.stickyNote ||
        activeTool == CanvasTool.stickyStack ||
        activeTool == CanvasTool.flipCard ||
        activeTool == CanvasTool.document ||
        activeTool == CanvasTool.codeBlock) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (activeTool != CanvasTool.text) ...[
            _sectionLabel(
              context,
              tokens,
              activeTool == CanvasTool.stickyNote ||
                      activeTool == CanvasTool.stickyStack
                  ? 'Note color'
                  : 'Surface color',
            ),
            const SizedBox(height: AppSpacing.xs),
            _colorRow(
              context,
              tokens,
              colors: _fillSwatches,
              selected:
                  activeTool == CanvasTool.stickyNote ||
                      activeTool == CanvasTool.stickyStack
                  ? defaults.stickyBackground
                  : defaults.fillColor,
              allowTransparent: false,
              onPick: (c) => notifier.state =
                  activeTool == CanvasTool.stickyNote ||
                      activeTool == CanvasTool.stickyStack
                  ? defaults.copyWith(stickyBackground: c)
                  : defaults.copyWith(fillColor: c),
            ),
            _sectionDivider(tokens),
          ],
          _sectionLabel(context, tokens, 'Text color'),
          const SizedBox(height: AppSpacing.xs),
          _colorRow(
            context,
            tokens,
            colors: _strokeSwatches,
            selected: defaults.strokeColor,
            allowTransparent: false,
            onPick: (c) => notifier.state = defaults.copyWith(strokeColor: c),
          ),
          _sectionDivider(tokens),
          _sectionLabel(context, tokens, 'Font'),
          const SizedBox(height: AppSpacing.xs),
          _fontGrid(
            context,
            tokens,
            selectedFamily: defaults.fontFamily,
            onPick: (f) => notifier.state = defaults.copyWith(fontFamily: f),
          ),
          const SizedBox(height: AppSpacing.sm),
          _sectionLabel(
            context,
            tokens,
            'Text size',
            trailing: '${defaults.fontSize.round()} px',
          ),
          const SizedBox(height: AppSpacing.xs),
          _segmentedRow<double>(
            context,
            tokens,
            value: _closestFontSizeBucket(defaults.fontSize),
            items: const [
              (12.0, 'S', null),
              (16.0, 'M', null),
              (22.0, 'L', null),
              (30.0, 'XL', null),
            ],
            onSelected: (sz) =>
                notifier.state = defaults.copyWith(fontSize: sz),
          ),
          const SizedBox(height: AppSpacing.sm),
          _sectionLabel(context, tokens, 'Align'),
          const SizedBox(height: AppSpacing.xs),
          _alignRow(
            context,
            tokens,
            selected: defaults.textAlign,
            onPick: (a) => notifier.state = defaults.copyWith(textAlign: a),
          ),
          if (activeTool != CanvasTool.text) ...[
            _sectionDivider(tokens),
            _sectionLabel(
              context,
              tokens,
              'Opacity',
              trailing: '${(defaults.opacity * 100).round()}%',
            ),
            UiSlider(
              value: defaults.opacity.clamp(0.1, 1.0),
              min: 0.1,
              max: 1.0,
              onChanged: (v) => notifier.state = defaults.copyWith(opacity: v),
            ),
          ],
        ],
      );
    }

    if (activeTool == CanvasTool.chart) {
      final activeChart = ref.watch(activeChartTypeProvider);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          _sectionLabel(context, tokens, 'Chart Type'),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              for (final ct in ChartType.values)
                _actionTile(
                  context,
                  tokens,
                  label: ct.name.toUpperCase(),
                  selected: activeChart == ct,
                  onTap: () =>
                      ref.read(activeChartTypeProvider.notifier).state = ct,
                ),
            ],
          ),
          _sectionDivider(tokens),
          _sectionLabel(context, tokens, 'Accent / Stroke'),
          const SizedBox(height: AppSpacing.xs),
          _colorRow(
            context,
            tokens,
            colors: _strokeSwatches,
            selected: defaults.strokeColor,
            allowTransparent: false,
            onPick: (c) => notifier.state = defaults.copyWith(strokeColor: c),
          ),
          _sectionDivider(tokens),
          _sectionLabel(context, tokens, 'Background'),
          const SizedBox(height: AppSpacing.xs),
          _colorRow(
            context,
            tokens,
            colors: _fillSwatches,
            selected: defaults.fillColor,
            allowTransparent: true,
            onPick: (c) => notifier.state = defaults.copyWith(fillColor: c),
          ),
          _sectionDivider(tokens),
          _sectionLabel(
            context,
            tokens,
            'Opacity',
            trailing: '${(defaults.opacity * 100).round()}%',
          ),
          UiSlider(
            value: defaults.opacity.clamp(0.1, 1.0),
            min: 0.1,
            max: 1.0,
            onChanged: (v) => notifier.state = defaults.copyWith(opacity: v),
          ),
        ],
      );
    }

    final activeDiagramShape = activeTool == CanvasTool.diagramShape
        ? ref.watch(activeDiagramShapeProvider)
        : null;

    // Default for shapes, frames, diagram shapes, diagrams, media, and widgets
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (activeDiagramShape != null) ...[
          _sectionLabel(context, tokens, 'Shape'),
          const SizedBox(height: AppSpacing.xs),
          FloatingPopoverTrigger(
            selectionKey: 'tool-default-diagram-shape',
            builder: (ctx, isOpen, toggle) => UiPressable(
              key: const ValueKey('right-style-tool-diagram-shape-trigger'),
              onTap: toggle,
              borderRadius: BorderRadius.circular(AppRadius.control),
              child: Container(
                height: 30,
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
                decoration: BoxDecoration(
                  color: isOpen ? tokens.accentSoft : tokens.panel,
                  borderRadius: BorderRadius.circular(AppRadius.control),
                  border: Border.all(
                    color: isOpen
                        ? tokens.accent.withValues(alpha: 0.45)
                        : tokens.panelBorder,
                  ),
                ),
                child: Row(
                  children: [
                    ShapeDefinitionPreviewGlyph(
                      shape: activeDiagramShape,
                      size: const Size(16, 12),
                      strokeColor: isOpen ? tokens.accent : tokens.text,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        activeDiagramShape.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(ctx).textTheme.labelSmall?.copyWith(
                          color: isOpen ? tokens.accent : tokens.text,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Icon(
                      LucideIcons.chevronDown,
                      size: 13,
                      color: tokens.textMuted,
                    ),
                  ],
                ),
              ),
            ),
            popoverBuilder: (overlayCtx, close) => ShapePresetPopover(
              activeShape: activeDiagramShape,
              onSelectShape: (preset) =>
                  ref.read(activeDiagramShapeProvider.notifier).state = preset,
              onClose: close,
            ),
          ),
          _sectionDivider(tokens),
        ],
        _sectionLabel(context, tokens, 'Stroke'),
        const SizedBox(height: AppSpacing.xs),
        _colorRow(
          context,
          tokens,
          colors: _strokeSwatches,
          selected: defaults.strokeColor,
          allowTransparent: false,
          onPick: (c) => notifier.state = defaults.copyWith(strokeColor: c),
        ),
        _sectionDivider(tokens),
        _sectionLabel(context, tokens, 'Background'),
        const SizedBox(height: AppSpacing.xs),
        _colorRow(
          context,
          tokens,
          colors: _fillSwatches,
          selected: defaults.fillColor,
          allowTransparent: true,
          onPick: (c) => notifier.state = defaults.copyWith(fillColor: c),
        ),
        _sectionDivider(tokens),
        _sectionLabel(
          context,
          tokens,
          'Stroke width',
          trailing: '${defaults.strokeWidth.round()} px',
        ),
        const SizedBox(height: AppSpacing.xs),
        _segmentedRow<double>(
          context,
          tokens,
          value: _closestWidthBucket(defaults.strokeWidth),
          items: const [
            (1.5, 'S', null),
            (2.5, 'M', null),
            (4.0, 'L', null),
            (7.0, 'XL', null),
          ],
          onSelected: (w) => notifier.state = defaults.copyWith(strokeWidth: w),
        ),
        _sectionDivider(tokens),
        _sectionLabel(context, tokens, 'Stroke style'),
        const SizedBox(height: AppSpacing.xs),
        _strokeStyleRow(
          context,
          tokens,
          active: defaults.strokeStyle,
          onChanged: (s) => notifier.state = defaults.copyWith(strokeStyle: s),
        ),
        _sectionDivider(tokens),
        _sectionLabel(
          context,
          tokens,
          'Corner radius',
          trailing: '${defaults.cornerRadius.round()} px',
        ),
        UiSlider(
          value: defaults.cornerRadius.clamp(0.0, 32.0),
          min: 0.0,
          max: 32.0,
          onChanged: (v) => notifier.state = defaults.copyWith(cornerRadius: v),
        ),
        _sectionDivider(tokens),
        _sectionLabel(
          context,
          tokens,
          'Opacity',
          trailing: '${(defaults.opacity * 100).round()}%',
        ),
        UiSlider(
          value: defaults.opacity.clamp(0.1, 1.0),
          min: 0.1,
          max: 1.0,
          onChanged: (v) => notifier.state = defaults.copyWith(opacity: v),
        ),
        _sectionDivider(tokens),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            _actionTile(
              context,
              tokens,
              icon: LucideIcons.hash,
              label: 'Hatch Fill',
              selected: defaults.patternFill,
              onTap: () => notifier.state = defaults.copyWith(
                patternFill: !defaults.patternFill,
              ),
            ),
            _actionTile(
              context,
              tokens,
              icon: LucideIcons.layers,
              label: 'Shadow',
              selected: defaults.hasShadow,
              onTap: () => notifier.state = defaults.copyWith(
                hasShadow: !defaults.hasShadow,
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Tool-Specific Sections inside Single Node Mode
  // ---------------------------------------------------------------------------
  List<Widget> _buildToolSectionsForNode(
    BuildContext context,
    WidgetRef ref,
    AppTokens tokens,
    CanvasNode node, {
    required bool canEdit,
  }) {
    final p = node.payload;
    final items = <Widget>[];

    if (p is ShapePayload) {
      if (node.type == NodeType.line || node.type == NodeType.arrow) {
        final routing = switch (p.lineRouting) {
          LineRouting.straight => ConnectorRouting.straight,
          LineRouting.orthogonal => ConnectorRouting.orthogonal,
          LineRouting.curved => ConnectorRouting.curved,
        };
        items.addAll([
          _sectionLabel(context, tokens, 'Routing'),
          const SizedBox(height: AppSpacing.xs),
          _routingRow(
            context,
            tokens,
            key: const ValueKey('right-style-line-routing'),
            active: routing,
            onChanged: canEdit
                ? (r) {
                    final lr = switch (r) {
                      ConnectorRouting.straight => LineRouting.straight,
                      ConnectorRouting.orthogonal => LineRouting.orthogonal,
                      ConnectorRouting.curved => LineRouting.curved,
                    };
                    onUpdateNode(
                      node.copyWith(payload: p.copyWith(lineRouting: lr)),
                    );
                  }
                : null,
          ),
          const SizedBox(height: AppSpacing.sm),
          _sectionLabel(context, tokens, 'Arrowheads'),
          const SizedBox(height: AppSpacing.xs),
          Row(
            children: [
              Expanded(
                child: _markerCycleButton(
                  context,
                  tokens,
                  key: const ValueKey('right-style-line-start-marker'),
                  marker: p.startMarker,
                  isStart: true,
                  tooltip: 'Start Head: ${p.startMarker.name}',
                  onTap: canEdit
                      ? () {
                          const vals = LineMarker.values;
                          final next =
                              vals[(vals.indexOf(p.startMarker) + 1) %
                                  vals.length];
                          onUpdateNode(
                            node.copyWith(
                              payload: p.copyWith(startMarker: next),
                            ),
                          );
                        }
                      : null,
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: _markerCycleButton(
                  context,
                  tokens,
                  key: const ValueKey('right-style-line-end-marker'),
                  marker: p.endMarker,
                  isStart: false,
                  tooltip: 'End Head: ${p.endMarker.name}',
                  onTap: canEdit
                      ? () {
                          const vals = LineMarker.values;
                          final next =
                              vals[(vals.indexOf(p.endMarker) + 1) %
                                  vals.length];
                          onUpdateNode(
                            node.copyWith(payload: p.copyWith(endMarker: next)),
                          );
                        }
                      : null,
                ),
              ),
            ],
          ),
        ]);
      } else {
        final activeShape = resolveShapeDefinitionForNode(node);
        items.addAll([
          _sectionLabel(context, tokens, 'Shape'),
          const SizedBox(height: AppSpacing.xs),
          FloatingPopoverTrigger(
            selectionKey: node.id,
            builder: (ctx, isOpen, toggle) => UiPressable(
              key: const ValueKey('right-style-shape-type-trigger'),
              onTap: canEdit ? toggle : null,
              borderRadius: BorderRadius.circular(AppRadius.control),
              child: Container(
                height: 30,
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
                decoration: BoxDecoration(
                  color: isOpen ? tokens.accentSoft : tokens.panel,
                  borderRadius: BorderRadius.circular(AppRadius.control),
                  border: Border.all(
                    color: isOpen
                        ? tokens.accent.withValues(alpha: 0.45)
                        : tokens.panelBorder,
                  ),
                ),
                child: Row(
                  children: [
                    ShapeDefinitionPreviewGlyph(
                      shape: activeShape,
                      size: const Size(16, 12),
                      strokeColor: isOpen ? tokens.accent : tokens.text,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        activeShape.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(ctx).textTheme.labelSmall?.copyWith(
                          color: isOpen ? tokens.accent : tokens.text,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Icon(
                      LucideIcons.chevronDown,
                      size: 13,
                      color: tokens.textMuted,
                    ),
                  ],
                ),
              ),
            ),
            popoverBuilder: (overlayCtx, close) => ShapePresetPopover(
              activeShape: activeShape,
              onSelectShape: (preset) =>
                  onUpdateNode(morphShapeNode(node, preset)),
              onClose: close,
            ),
          ),
          if (activeShape.id == 'polygon' || activeShape.id == 'star') ...[
            const SizedBox(height: AppSpacing.xs),
            _stepperRow(
              context,
              tokens,
              label: activeShape.id == 'polygon' ? 'Sides' : 'Points',
              value: activeShape.id == 'polygon'
                  ? p.polygonSides
                  : p.starPointCount,
              onDec: canEdit
                  ? () => onUpdateNode(
                      node.copyWith(
                        payload: activeShape.id == 'polygon'
                            ? p.copyWith(
                                polygonSides: (p.polygonSides - 1).clamp(3, 12),
                              )
                            : p.copyWith(
                                starPointCount: (p.starPointCount - 1).clamp(
                                  3,
                                  12,
                                ),
                              ),
                      ),
                    )
                  : null,
              onInc: canEdit
                  ? () => onUpdateNode(
                      node.copyWith(
                        payload: activeShape.id == 'polygon'
                            ? p.copyWith(
                                polygonSides: (p.polygonSides + 1).clamp(3, 12),
                              )
                            : p.copyWith(
                                starPointCount: (p.starPointCount + 1).clamp(
                                  3,
                                  12,
                                ),
                              ),
                      ),
                    )
                  : null,
            ),
          ],
          if (onPrimaryEditNode != null && canEdit) ...[
            const SizedBox(height: AppSpacing.xs),
            _actionTile(
              context,
              tokens,
              icon: LucideIcons.pencil,
              label: p.label.isEmpty ? 'Add Label' : 'Edit Label',
              onTap: () => onPrimaryEditNode!(node),
            ),
          ],
        ]);
      }
      return items;
    }

    if (p is DrawingPayload) {
      items.addAll([
        _sectionLabel(context, tokens, 'Brush style'),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            for (final bt in const [
              BrushType.ink,
              BrushType.gPen,
              BrushType.marker,
              BrushType.highlighter,
              BrushType.pencil,
              BrushType.calligraphy,
              BrushType.watercolor,
            ])
              _actionTile(
                context,
                tokens,
                label: bt.displayLabel,
                selected: p.brushType == bt,
                onTap: canEdit
                    ? () => onUpdateNode(
                        node.copyWith(payload: p.copyWith(brushType: bt)),
                      )
                    : null,
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        _actionTile(
          context,
          tokens,
          key: const ValueKey('right-style-drawing-smooth'),
          icon: LucideIcons.spline,
          label: 'Smooth Curves',
          selected: p.isSmoothed,
          onTap: canEdit
              ? () => onUpdateNode(
                  node.copyWith(payload: p.copyWith(isSmoothed: !p.isSmoothed)),
                )
              : null,
        ),
      ]);
      return items;
    }

    if (p is VectorPathPayload) {
      final hasFill = p.fill.a > 0.01;
      items.addAll([
        _sectionLabel(context, tokens, 'Vector Path'),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            _actionTile(
              context,
              tokens,
              key: const ValueKey('right-style-vector-closed'),
              icon: LucideIcons.spline,
              label: p.isClosed ? 'Closed' : 'Open',
              selected: p.isClosed,
              onTap: canEdit
                  ? () => onUpdateNode(
                      node.copyWith(payload: p.copyWith(isClosed: !p.isClosed)),
                    )
                  : null,
            ),
            _actionTile(
              context,
              tokens,
              key: const ValueKey('right-style-vector-fill'),
              icon: LucideIcons.paintBucket,
              label: hasFill ? 'Filled' : 'No Fill',
              selected: hasFill,
              onTap: canEdit
                  ? () => onUpdateNode(
                      node.copyWith(
                        payload: p.copyWith(
                          fill: hasFill
                              ? Colors.transparent
                              : p.stroke.withValues(alpha: 0.16),
                        ),
                      ),
                    )
                  : null,
            ),
          ],
        ),
      ]);
      return items;
    }

    if (p is FramePayload) {
      final activePreset = FramePresetsCatalog.findById(p.presetId);
      items.addAll([
        _sectionLabel(context, tokens, 'Frame'),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            _actionTile(
              context,
              tokens,
              key: const ValueKey('right-style-frame-preset'),
              icon: LucideIcons.laptop,
              label: activePreset?.name ?? 'Preset',
              onTap: canEdit
                  ? () => showUiDialog(
                      context: context,
                      builder: (_) => FramePresetDialog(
                        currentPreset: activePreset,
                        isLandscape: p.isLandscape,
                        onSelectPreset: (preset, isLandscape) {
                          onUpdateNode(
                            node.copyWith(
                              width: preset.getWidth(isLandscape),
                              height: preset.getHeight(isLandscape),
                              payload: p.copyWith(
                                name: preset.name,
                                presetId: preset.id,
                                isLandscape: isLandscape,
                              ),
                            ),
                          );
                        },
                      ),
                    )
                  : null,
            ),
            _actionTile(
              context,
              tokens,
              key: const ValueKey('right-style-frame-orientation'),
              icon: LucideIcons.smartphone,
              label: p.isLandscape ? 'Landscape' : 'Portrait',
              onTap: canEdit
                  ? () => onUpdateNode(
                      node.copyWith(
                        width: node.height,
                        height: node.width,
                        payload: p.copyWith(isLandscape: !p.isLandscape),
                      ),
                    )
                  : null,
            ),
            _actionTile(
              context,
              tokens,
              icon: LucideIcons.crop,
              label: 'Clip Content',
              selected: p.clipContent,
              onTap: canEdit
                  ? () => onUpdateNode(
                      node.copyWith(
                        payload: p.copyWith(clipContent: !p.clipContent),
                      ),
                    )
                  : null,
            ),
            if (onPresentFrame != null)
              _actionTile(
                context,
                tokens,
                icon: LucideIcons.play,
                label: 'Present',
                onTap: () => onPresentFrame!(node),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        FigmaAutoLayoutControls(
          node: node,
          payload: p,
          hasChildren: ref
              .watch(documentNodesProvider)
              .any((candidate) => candidate.parentId == node.id),
          enabled: canEdit,
          onUpdateNode: onUpdateNode,
          onResizeToFit: onResizeFrameToFit == null
              ? null
              : () => onResizeFrameToFit!(node),
          onUngroupFrame: onUngroupFrame == null
              ? null
              : () => onUngroupFrame!(node),
        ),
      ]);
      return items;
    }

    if (p is DocumentPayload) {
      final linkedNoteId = NotesCanvasBridge.extractLinkedNoteIdFromNode(node);
      items.addAll([
        _sectionLabel(context, tokens, 'Document'),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            if (onPrimaryEditNode != null && canEdit)
              _actionTile(
                context,
                tokens,
                icon: LucideIcons.fileText,
                label: 'Edit Doc',
                onTap: () => onPrimaryEditNode!(node),
              ),
            if (linkedNoteId != null && onOpenLinkedNote != null)
              _actionTile(
                context,
                tokens,
                key: const ValueKey('right-style-document-open-note'),
                icon: LucideIcons.bookOpen,
                label: 'Open in Notes Vault',
                onTap: onOpenLinkedNote!,
              ),
            if (onExportDocument != null)
              _actionTile(
                context,
                tokens,
                icon: LucideIcons.download,
                label: 'Export PDF',
                onTap: () => onExportDocument!(node),
              ),
            if (onDocumentPageSettings != null && canEdit)
              _actionTile(
                context,
                tokens,
                icon: LucideIcons.rectangleHorizontal,
                label: 'Page',
                onTap: () => onDocumentPageSettings!(node),
              ),
          ],
        ),
      ]);
      return items;
    }

    if (p is ChartPayload) {
      items.addAll([
        _sectionLabel(context, tokens, 'Chart'),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            for (final ct in ChartType.values)
              _actionTile(
                context,
                tokens,
                key: ValueKey('right-style-chart-${ct.name}'),
                label: ct.name.toUpperCase(),
                selected: p.chartType == ct,
                onTap: canEdit
                    ? () => onUpdateNode(
                        node.copyWith(payload: p.copyWith(chartType: ct)),
                      )
                    : null,
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            _actionTile(
              context,
              tokens,
              icon: LucideIcons.list,
              label: 'Legend',
              selected: p.showLegend,
              onTap: canEdit
                  ? () => onUpdateNode(
                      node.copyWith(
                        payload: p.copyWith(showLegend: !p.showLegend),
                      ),
                    )
                  : null,
            ),
            _actionTile(
              context,
              tokens,
              icon: LucideIcons.pin,
              label: 'Values',
              selected: p.showValues,
              onTap: canEdit
                  ? () => onUpdateNode(
                      node.copyWith(
                        payload: p.copyWith(showValues: !p.showValues),
                      ),
                    )
                  : null,
            ),
            if (onPrimaryEditNode != null && canEdit)
              _actionTile(
                context,
                tokens,
                icon: LucideIcons.pencil,
                label: 'Edit Data',
                onTap: () => onPrimaryEditNode!(node),
              ),
          ],
        ),
      ]);
      return items;
    }

    if (p is TablePayload) {
      items.addAll([
        _sectionLabel(context, tokens, 'Table Matrix'),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            _actionTile(
              context,
              tokens,
              key: const ValueKey('right-style-table-add-row'),
              icon: LucideIcons.table,
              label: '+ Row',
              onTap: canEdit
                  ? () => onUpdateNode(
                      node.copyWith(
                        payload: p.copyWith(
                          rows: [
                            ...p.rows,
                            List<String>.filled(
                              p.columns.length,
                              '',
                              growable: false,
                            ),
                          ],
                        ),
                      ),
                    )
                  : null,
            ),
            _actionTile(
              context,
              tokens,
              key: const ValueKey('right-style-table-add-col'),
              icon: LucideIcons.columns3,
              label: '+ Col',
              onTap: canEdit
                  ? () => onUpdateNode(
                      node.copyWith(
                        payload: p.copyWith(
                          columns: [
                            ...p.columns,
                            'Col ${p.columns.length + 1}',
                          ],
                          rows: [
                            for (final r in p.rows) [...r, ''],
                          ],
                        ),
                      ),
                    )
                  : null,
            ),
            _actionTile(
              context,
              tokens,
              icon: LucideIcons.sigma,
              label: 'Summary',
              selected: p.showSummaryRow,
              onTap: canEdit
                  ? () => onUpdateNode(
                      node.copyWith(
                        payload: p.copyWith(showSummaryRow: !p.showSummaryRow),
                      ),
                    )
                  : null,
            ),
            if (onPrimaryEditNode != null && canEdit)
              _actionTile(
                context,
                tokens,
                icon: LucideIcons.pencil,
                label: 'Edit',
                onTap: () => onPrimaryEditNode!(node),
              ),
          ],
        ),
      ]);
      return items;
    }

    if (p is TodoListPayload) {
      if (p.plannerView != null) {
        return [
          PlannerNode(
            key: ValueKey('planner-settings-${node.id}'),
            panel: true,
            node: node,
            editable: canEdit,
          ),
        ];
      }
      items.addAll([
        _sectionLabel(context, tokens, 'To-do List'),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            _actionTile(
              context,
              tokens,
              key: const ValueKey('right-style-todo-add'),
              icon: LucideIcons.plus,
              label: '+ Task',
              onTap: canEdit
                  ? () => onUpdateNode(
                      node.copyWith(
                        payload: p.copyWith(
                          items: [
                            ...p.items,
                            TodoItem(
                              id: 'todo_${DateTime.now().microsecondsSinceEpoch}',
                              text: 'New task ${p.items.length + 1}',
                            ),
                          ],
                        ),
                      ),
                    )
                  : null,
            ),
            _actionTile(
              context,
              tokens,
              icon: LucideIcons.slidersHorizontal,
              label: 'Progress',
              selected: p.showProgressBar,
              onTap: canEdit
                  ? () => onUpdateNode(
                      node.copyWith(
                        payload: p.copyWith(
                          showProgressBar: !p.showProgressBar,
                        ),
                      ),
                    )
                  : null,
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        _segmentedRow<String>(
          context,
          tokens,
          value: p.filterMode,
          items: const [
            ('all', 'All', null),
            ('active', 'Active', null),
            ('completed', 'Done', null),
          ],
          onSelected: canEdit
              ? (f) => onUpdateNode(
                  node.copyWith(payload: p.copyWith(filterMode: f)),
                )
              : null,
        ),
      ]);
      return items;
    }

    if (p is ColumnPayload) {
      items.addAll([
        _sectionLabel(context, tokens, 'Kanban Column'),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            _actionTile(
              context,
              tokens,
              key: const ValueKey('right-style-column-add-card'),
              icon: LucideIcons.plus,
              label: '+ Card',
              onTap: canEdit
                  ? () => onUpdateNode(
                      node.copyWith(
                        payload: p.copyWith(
                          cards: [
                            ...p.cards,
                            ColumnCardItem(
                              id: 'card_${DateTime.now().microsecondsSinceEpoch}',
                              title: 'Task ${p.cards.length + 1}',
                            ),
                          ],
                        ),
                      ),
                    )
                  : null,
            ),
            _actionTile(
              context,
              tokens,
              icon: p.isCollapsed
                  ? LucideIcons.chevronsUpDown
                  : LucideIcons.chevronDown,
              label: p.isCollapsed ? 'Expand' : 'Collapse',
              selected: p.isCollapsed,
              onTap: canEdit
                  ? () => onUpdateNode(
                      node.copyWith(
                        payload: p.copyWith(isCollapsed: !p.isCollapsed),
                      ),
                    )
                  : null,
            ),
          ],
        ),
      ]);
      return items;
    }

    if (p is FlipCardPayload) {
      items.addAll([
        _sectionLabel(context, tokens, 'Flip Card'),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            _actionTile(
              context,
              tokens,
              icon: LucideIcons.arrowLeftRight,
              label: p.isFlipped ? 'Show Front' : 'Show Back',
              onTap: canEdit
                  ? () => onUpdateNode(
                      node.copyWith(
                        payload: p.copyWith(isFlipped: !p.isFlipped),
                      ),
                    )
                  : null,
            ),
            if (onPrimaryEditNode != null && canEdit)
              _actionTile(
                context,
                tokens,
                icon: LucideIcons.pencil,
                label: 'Edit Text',
                onTap: () => onPrimaryEditNode!(node),
              ),
          ],
        ),
      ]);
      return items;
    }

    if (p is SpinnerWheelPayload) {
      items.addAll([
        _sectionLabel(context, tokens, 'Spinner Wheel'),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            _actionTile(
              context,
              tokens,
              icon: LucideIcons.refreshCw,
              label: 'Spin',
              onTap: canEdit
                  ? () {
                      final seed =
                          DateTime.now().microsecondsSinceEpoch ^
                          node.id.hashCode ^
                          (p.selectedIndex ?? 0);
                      onUpdateNode(
                        node.copyWith(payload: p.spinDeterministic(seed)),
                      );
                    }
                  : null,
            ),
            _actionTile(
              context,
              tokens,
              icon: LucideIcons.plus,
              label: '+ Slice',
              onTap: canEdit && p.segments.length < 24
                  ? () => onUpdateNode(
                      node.copyWith(
                        payload: p.copyWith(
                          segments: [
                            ...p.segments,
                            'Option ${p.segments.length + 1}',
                          ],
                          clearSelectedIndex: true,
                        ),
                      ),
                    )
                  : null,
            ),
          ],
        ),
      ]);
      return items;
    }

    if (p is CodeBlockPayload) {
      items.addAll([
        _sectionLabel(context, tokens, 'Code Block'),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            for (final lang in const [
              'dart',
              'typescript',
              'python',
              'json',
              'sql',
              'bash',
            ])
              _actionTile(
                context,
                tokens,
                label: lang.toUpperCase(),
                selected: p.language == lang,
                onTap: canEdit
                    ? () => onUpdateNode(
                        node.copyWith(payload: p.copyWith(language: lang)),
                      )
                    : null,
              ),
            _actionTile(
              context,
              tokens,
              icon: LucideIcons.listOrdered,
              label: 'Lines',
              selected: p.showLineNumbers,
              onTap: canEdit
                  ? () => onUpdateNode(
                      node.copyWith(
                        payload: p.copyWith(
                          showLineNumbers: !p.showLineNumbers,
                        ),
                      ),
                    )
                  : null,
            ),
            if (onPrimaryEditNode != null && canEdit)
              _actionTile(
                context,
                tokens,
                icon: LucideIcons.pencil,
                label: 'Edit',
                onTap: () => onPrimaryEditNode!(node),
              ),
          ],
        ),
      ]);
      return items;
    }

    if (p is MathNodePayload) {
      items.addAll([
        _sectionLabel(context, tokens, 'Math Card'),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            if (p.mode == MathNodeMode.formula) ...[
              if (onPrimaryEditNode != null && canEdit)
                _actionTile(
                  context,
                  tokens,
                  icon: LucideIcons.pencil,
                  label: 'Edit Formula',
                  onTap: () => onPrimaryEditNode!(node),
                ),
              _actionTile(
                context,
                tokens,
                icon: LucideIcons.equal,
                label: p.showEvaluation ? 'Eval On' : 'Eval Off',
                selected: p.showEvaluation,
                onTap: canEdit
                    ? () => onUpdateNode(
                        node.copyWith(
                          payload: p.copyWith(
                            showEvaluation: !p.showEvaluation,
                          ),
                        ),
                      )
                    : null,
              ),
              _actionTile(
                context,
                tokens,
                icon: LucideIcons.gitBranch,
                label: 'Workflow',
                onTap: canEdit
                    ? () {
                        final next = p.copyWith(mode: MathNodeMode.workflow);
                        onUpdateNode(
                          node.copyWith(
                            width: 230,
                            height: MathNodeEngine.recommendedHeightFor(next),
                            payload: next,
                          ),
                        );
                      }
                    : null,
              ),
            ] else ...[
              _actionTile(
                context,
                tokens,
                icon: LucideIcons.play,
                label: 'Run',
                onTap: canEdit
                    ? () => onUpdateNode(
                        node.copyWith(
                          payload: p.copyWith(
                            lastOutput: MathNodeEngine.evaluateSingle(
                              p,
                              p.inputs,
                            ),
                            hasRun: true,
                          ),
                        ),
                      )
                    : null,
              ),
              _actionTile(
                context,
                tokens,
                icon: LucideIcons.squareFunction,
                label: 'Formula',
                onTap: canEdit
                    ? () => onUpdateNode(
                        node.copyWith(
                          width: 340,
                          height: 120,
                          payload: p.copyWith(
                            mode: MathNodeMode.formula,
                            expression: p.expression.isNotEmpty
                                ? p.expression
                                : 'x = (-b +- sqrt(b^2 - 4ac))/(2a)',
                          ),
                        ),
                      )
                    : null,
              ),
            ],
          ],
        ),
      ]);
      return items;
    }

    if (p is ColorSwatchPayload) {
      items.addAll([
        _sectionLabel(context, tokens, 'Color Swatch'),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            if (onPrimaryEditNode != null && canEdit)
              _actionTile(
                context,
                tokens,
                icon: LucideIcons.pipette,
                label: 'Pick Color',
                onTap: () => onPrimaryEditNode!(node),
              ),
            _actionTile(
              context,
              tokens,
              icon: LucideIcons.copy,
              label: p.colorHex,
              onTap: () {
                unawaited(Clipboard.setData(ClipboardData(text: p.colorHex)));
                showUiToast(context, 'Copied ${p.colorHex}');
              },
            ),
          ],
        ),
      ]);
      return items;
    }

    if (p is DrawingPaperPayload) {
      items.addAll([
        _sectionLabel(context, tokens, 'Drawing Paper'),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            if (onPrimaryEditNode != null && canEdit)
              _actionTile(
                context,
                tokens,
                icon: LucideIcons.paintbrush,
                label: 'Focus Studio',
                onTap: () => onPrimaryEditNode!(node),
              ),
            _actionTile(
              context,
              tokens,
              icon: LucideIcons.grid3x3,
              label: 'Grid',
              selected: p.showGrid,
              onTap: canEdit
                  ? () => onUpdateNode(
                      node.copyWith(payload: p.copyWith(showGrid: !p.showGrid)),
                    )
                  : null,
            ),
          ],
        ),
      ]);
      return items;
    }

    if (p is ImagePayload ||
        p is VideoPayload ||
        p is AudioPayload ||
        p is LinkPayload ||
        p is FilePayload ||
        p is EmbedPayload ||
        p is MapPayload ||
        p is Model3DPayload) {
      final activePreset = MediaSizePresetsCatalog.matchBySize(
        node.width,
        node.height,
      );
      final timeline = switch (p) {
        VideoPayload() => p.mediaTimeline ?? const MediaTimeline(),
        AudioPayload() =>
          p.mediaTimeline ?? MediaTimeline(playbackSpeed: p.playbackSpeed),
        _ => null,
      };
      items.addAll([
        _sectionLabel(context, tokens, 'Media & Card'),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            if (canEdit &&
                p is FilePayload &&
                onEnableMediaPreview != null &&
                classifyUploadedFile(fileName: p.fileName) !=
                    UniversalFileKind.file)
              _actionTile(
                context,
                tokens,
                icon: LucideIcons.eye,
                label: 'Enable preview',
                onTap: () => onEnableMediaPreview!(node),
              ),
            if (canEdit &&
                onPrimaryEditNode != null &&
                (p is VideoPayload ||
                    p is AudioPayload ||
                    p is Model3DPayload ||
                    p is FilePayload))
              _actionTile(
                context,
                tokens,
                icon: p is Model3DPayload
                    ? LucideIcons.refreshCw
                    : LucideIcons.eye,
                label: p is Model3DPayload ? 'Reset view' : 'Preview',
                onTap: () => onPrimaryEditNode!(node),
              ),
            if (onUploadUniversalFile != null &&
                canEdit &&
                (p is ImagePayload ||
                    p is VideoPayload ||
                    p is AudioPayload ||
                    p is FilePayload ||
                    p is Model3DPayload))
              _actionTile(
                context,
                tokens,
                icon: LucideIcons.upload,
                label: 'Replace File',
                onTap: () => onUploadUniversalFile!(node),
              ),
            if (onEditUrl != null &&
                canEdit &&
                (p is LinkPayload || p is EmbedPayload || p is FilePayload))
              _actionTile(
                context,
                tokens,
                icon: LucideIcons.link,
                label: 'Edit URL',
                onTap: () => onEditUrl!(node),
              ),
            if (onToggleMediaViewMode != null &&
                canEdit &&
                (p is LinkPayload || p is EmbedPayload))
              _actionTile(
                context,
                tokens,
                icon: LucideIcons.globe,
                label: p is LinkPayload ? 'Live Web' : 'Bookmark',
                onTap: () => onToggleMediaViewMode!(node),
              ),
            _actionTile(
              context,
              tokens,
              icon: LucideIcons.scaling,
              label: activePreset?.name ?? 'Size Preset',
              onTap: canEdit
                  ? () => showUiDialog(
                      context: context,
                      builder: (_) => MediaSizePresetDialog(
                        currentPreset: activePreset,
                        initialCategory:
                            MediaSizePresetsCatalog.defaultCategoryForPayload(
                              p,
                            ),
                        onSelectPreset: (_, newW, newH) {
                          onUpdateNode(
                            node.copyWith(width: newW, height: newH),
                          );
                        },
                      ),
                    )
                  : null,
            ),
            if (timeline != null)
              _actionTile(
                context,
                tokens,
                icon: timeline.muted
                    ? LucideIcons.volumeX
                    : LucideIcons.volume2,
                label: timeline.muted ? 'Unmute' : 'Mute',
                selected: timeline.muted,
                onTap: canEdit
                    ? () {
                        final next = timeline.copyWith(muted: !timeline.muted);
                        onUpdateNode(
                          node.copyWith(
                            payload: p is AudioPayload
                                ? p.copyWith(mediaTimeline: next)
                                : (p as VideoPayload).copyWith(
                                    mediaTimeline: next,
                                  ),
                          ),
                        );
                      }
                    : null,
              ),
            if (p is ImagePayload) ...[
              if (onPrimaryEditNode != null && canEdit)
                _actionTile(
                  context,
                  tokens,
                  icon: LucideIcons.crop,
                  label: 'Crop',
                  onTap: () => onPrimaryEditNode!(node),
                ),
            ],
            if (p
                case VideoPayload(:final isLooping) ||
                    AudioPayload(:final isLooping))
              _actionTile(
                context,
                tokens,
                icon: LucideIcons.repeat,
                label: 'Loop',
                selected: isLooping,
                onTap: canEdit
                    ? () => onUpdateNode(
                        node.copyWith(
                          payload: p is VideoPayload
                              ? p.copyWith(isLooping: !isLooping)
                              : (p as AudioPayload).copyWith(
                                  isLooping: !isLooping,
                                ),
                        ),
                      )
                    : null,
              ),
            if (p is AudioPayload)
              _actionTile(
                context,
                tokens,
                icon: LucideIcons.gauge,
                label: '${p.playbackSpeed}x',
                onTap: canEdit
                    ? () {
                        final next = p.playbackSpeed < 1.2
                            ? 1.25
                            : (p.playbackSpeed < 1.5
                                  ? 1.5
                                  : (p.playbackSpeed < 2.0 ? 2.0 : 1.0));
                        onUpdateNode(
                          node.copyWith(
                            payload: p.copyWith(
                              playbackSpeed: next,
                              mediaTimeline: p.mediaTimeline?.copyWith(
                                playbackSpeed: next,
                              ),
                            ),
                          ),
                        );
                      }
                    : null,
              ),
            if (p is Model3DPayload) ...[
              _actionTile(
                context,
                tokens,
                icon: LucideIcons.refreshCw,
                label: 'Auto-Rotate',
                selected: p.autoRotate,
                onTap: canEdit
                    ? () => onUpdateNode(
                        node.copyWith(
                          payload: p.copyWith(autoRotate: !p.autoRotate),
                        ),
                      )
                    : null,
              ),
              _actionTile(
                context,
                tokens,
                icon: LucideIcons.grid3x3,
                label: 'Wireframe',
                selected: p.geometryMode == Model3DGeometryMode.wireframe,
                onTap: canEdit
                    ? () => onUpdateNode(
                        node.copyWith(
                          payload: p.copyWith(
                            geometryMode:
                                p.geometryMode == Model3DGeometryMode.wireframe
                                ? Model3DGeometryMode.none
                                : Model3DGeometryMode.wireframe,
                          ),
                        ),
                      )
                    : null,
              ),
              _actionTile(
                context,
                tokens,
                key: const ValueKey('right-style-model3d-show-toolbar'),
                icon: LucideIcons.slidersHorizontal,
                label: 'Show Toolbar',
                tooltip: p.showToolbar
                    ? 'Hide floating toolbar below model'
                    : 'Show floating toolbar below model',
                selected: p.showToolbar,
                onTap: canEdit
                    ? () => onUpdateNode(
                        node.copyWith(
                          payload: p.copyWith(showToolbar: !p.showToolbar),
                        ),
                      )
                    : null,
              ),
              if (onToggleModel3dPinned != null)
                _actionTile(
                  context,
                  tokens,
                  key: const ValueKey('right-style-model3d-pin-orbit'),
                  icon: LucideIcons.pin,
                  label: model3dPinned ? 'Pinned (Orbit)' : 'Pin to Orbit',
                  tooltip: model3dPinned
                      ? 'Unpin model to move it on canvas'
                      : 'Pin model in place to rotate it without moving the card',
                  selected: model3dPinned,
                  onTap: () => onToggleModel3dPinned!(node),
                ),
            ],
            if (p is MapPayload)
              _actionTile(
                context,
                tokens,
                icon: LucideIcons.layers,
                label: p.mapStyle[0].toUpperCase() + p.mapStyle.substring(1),
                onTap: canEdit
                    ? () {
                        const styles = ['street', 'satellite', 'terrain'];
                        final idx = styles.indexOf(p.mapStyle);
                        final next = styles[(idx + 1) % styles.length];
                        onUpdateNode(
                          node.copyWith(payload: p.copyWith(mapStyle: next)),
                        );
                      }
                    : null,
              ),
            if (p is FilePayload)
              _actionTile(
                context,
                tokens,
                icon: LucideIcons.pin,
                label: p.isPinned ? 'Unpin File' : 'Pin File',
                selected: p.isPinned,
                onTap: !readOnly
                    ? () => onUpdateNode(
                        node.copyWith(
                          payload: p.copyWith(isPinned: !p.isPinned),
                        ),
                      )
                    : null,
              ),
          ],
        ),
      ]);
      if (p is Model3DPayload) {
        items.addAll([
          const SizedBox(height: AppSpacing.md),
          _sectionLabel(context, tokens, 'Camera & View'),
          const SizedBox(height: AppSpacing.xxs),
          Text(
            '${p.displayName} • ${p.fileSizeText}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(
              context,
            ).textTheme.labelSmall?.copyWith(color: tokens.textMuted),
          ),
          const SizedBox(height: AppSpacing.xxs),
          Text(
            model3dPinned
                ? 'Pinned: drag model to orbit. Double-click or press Esc to unpin.'
                : 'Double-click model to pin in place for orbiting.',
            style: Theme.of(
              context,
            ).textTheme.labelSmall?.copyWith(color: tokens.textMuted),
          ),
          if (onModel3dCameraAction != null) ...[
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              children: [
                _actionTile(
                  context,
                  tokens,
                  key: const ValueKey('right-style-model3d-orbit-left'),
                  icon: LucideIcons.rotateCcw,
                  tooltip: 'Orbit left',
                  onTap: () => onModel3dCameraAction!(
                    node,
                    Model3DCameraAction.rotateLeft,
                  ),
                ),
                _actionTile(
                  context,
                  tokens,
                  key: const ValueKey('right-style-model3d-orbit-right'),
                  icon: LucideIcons.rotateCw,
                  tooltip: 'Orbit right',
                  onTap: () => onModel3dCameraAction!(
                    node,
                    Model3DCameraAction.rotateRight,
                  ),
                ),
                _actionTile(
                  context,
                  tokens,
                  key: const ValueKey('right-style-model3d-orbit-up'),
                  icon: LucideIcons.chevronUp,
                  tooltip: 'Orbit up',
                  onTap: () => onModel3dCameraAction!(
                    node,
                    Model3DCameraAction.rotateUp,
                  ),
                ),
                _actionTile(
                  context,
                  tokens,
                  key: const ValueKey('right-style-model3d-orbit-down'),
                  icon: LucideIcons.chevronDown,
                  tooltip: 'Orbit down',
                  onTap: () => onModel3dCameraAction!(
                    node,
                    Model3DCameraAction.rotateDown,
                  ),
                ),
                _actionTile(
                  context,
                  tokens,
                  key: const ValueKey('right-style-model3d-pan-left'),
                  icon: LucideIcons.chevronLeft,
                  tooltip: 'Pan left',
                  onTap: () =>
                      onModel3dCameraAction!(node, Model3DCameraAction.panLeft),
                ),
                _actionTile(
                  context,
                  tokens,
                  key: const ValueKey('right-style-model3d-pan-right'),
                  icon: LucideIcons.chevronRight,
                  tooltip: 'Pan right',
                  onTap: () => onModel3dCameraAction!(
                    node,
                    Model3DCameraAction.panRight,
                  ),
                ),
                _actionTile(
                  context,
                  tokens,
                  key: const ValueKey('right-style-model3d-pan-up'),
                  icon: LucideIcons.arrowUp,
                  tooltip: 'Pan up',
                  onTap: () =>
                      onModel3dCameraAction!(node, Model3DCameraAction.panUp),
                ),
                _actionTile(
                  context,
                  tokens,
                  key: const ValueKey('right-style-model3d-pan-down'),
                  icon: LucideIcons.arrowDown,
                  tooltip: 'Pan down',
                  onTap: () =>
                      onModel3dCameraAction!(node, Model3DCameraAction.panDown),
                ),
                _actionTile(
                  context,
                  tokens,
                  key: const ValueKey('right-style-model3d-zoom-out'),
                  icon: LucideIcons.zoomOut,
                  tooltip: 'Zoom out',
                  onTap: () =>
                      onModel3dCameraAction!(node, Model3DCameraAction.zoomOut),
                ),
                _actionTile(
                  context,
                  tokens,
                  key: const ValueKey('right-style-model3d-zoom-in'),
                  icon: LucideIcons.zoomIn,
                  tooltip: 'Zoom in',
                  onTap: () =>
                      onModel3dCameraAction!(node, Model3DCameraAction.zoomIn),
                ),
                if (canEdit) ...[
                  _actionTile(
                    context,
                    tokens,
                    key: const ValueKey('right-style-model3d-bookmark'),
                    icon: LucideIcons.bookmark,
                    label: 'Save View',
                    onTap: () => onModel3dCameraAction!(
                      node,
                      Model3DCameraAction.captureBookmark,
                    ),
                  ),
                  _actionTile(
                    context,
                    tokens,
                    key: const ValueKey('right-style-model3d-snapshot'),
                    icon: LucideIcons.camera,
                    label: 'Snapshot',
                    onTap: () => onModel3dCameraAction!(
                      node,
                      Model3DCameraAction.captureSnapshot,
                    ),
                  ),
                ],
              ],
            ),
          ],
        ]);
      }
      if (isUniversalMediaNode(node) || p is MapPayload) {
        final desc = p is MapPayload
            ? UniversalDescriptionSnapshot(
                text: p.description,
                show: p.showDescription,
                placement: 'inside',
              )
            : extractUniversalDescription(p);
        items.addAll([
          const SizedBox(height: AppSpacing.xs),
          _RightStyleCaptionSection(
            nodeId: node.id,
            snapshot: desc,
            supportsPlacement: p is! MapPayload,
            canEdit: canEdit,
            tokens: tokens,
            onUpdateSnapshot: (next) {
              final nextPayload = p is MapPayload
                  ? p.copyWith(
                      description: next.text,
                      clearDescription: next.text == null,
                      showDescription: next.show,
                    )
                  : applyUniversalDescription(p, next);
              onUpdateNode(node.copyWith(payload: nextPayload));
            },
          ),
        ]);
      }
      return items;
    }

    if (p is ComponentPayload) {
      items.add(
        FigmaComponentLifecycleCard(
          node: node,
          payload: p,
          enabled: canEdit,
          onEditComponent: onPrimaryEditNode == null
              ? null
              : () => onPrimaryEditNode!(node),
          onCreateInstance: onCreateComponentInstance == null
              ? null
              : () => onCreateComponentInstance!(node),
          onGoToMain: onGoToMainComponent == null
              ? null
              : () => onGoToMainComponent!(node),
          onDetachInstance: onDetachComponentInstance == null
              ? null
              : () => onDetachComponentInstance!(node),
          onResetOverrides: onResetComponentOverrides == null
              ? null
              : () => onResetComponentOverrides!(node),
          onPushToMain: onPushComponentOverridesToMain == null
              ? null
              : () => onPushComponentOverridesToMain!(node),
          onSelectVariant: canEdit
              ? (variantId) => onUpdateNode(
                  node.copyWith(
                    payload: ComponentInstanceFactory.setVariant(p, variantId),
                  ),
                )
              : null,
        ),
      );
      return items;
    }

    if (p is ActionButtonPayload) {
      items.addAll([
        _sectionLabel(context, tokens, 'Button Action'),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            if (onExecuteActionButton != null)
              _actionTile(
                context,
                tokens,
                icon: LucideIcons.play,
                label: 'Run',
                onTap: () => onExecuteActionButton!(node),
              ),
            if (onPrimaryEditNode != null && canEdit)
              _actionTile(
                context,
                tokens,
                icon: LucideIcons.pencil,
                label: 'Configure',
                onTap: () => onPrimaryEditNode!(node),
              ),
          ],
        ),
      ]);
      return items;
    }

    if (p is AiFlowNodePayload) {
      items.addAll([
        _sectionLabel(context, tokens, 'AI Flow'),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            if (onRunAiFlow != null)
              _actionTile(
                context,
                tokens,
                icon: LucideIcons.sparkles,
                label: 'Run AI Flow',
                onTap: () => onRunAiFlow!(node),
              ),
            if (onPrimaryEditNode != null && canEdit)
              _actionTile(
                context,
                tokens,
                icon: LucideIcons.pencil,
                label: 'Edit Prompt',
                onTap: () => onPrimaryEditNode!(node),
              ),
          ],
        ),
      ]);
      return items;
    }

    if (p is Matrix2x2Payload) {
      items.addAll([
        _sectionLabel(context, tokens, '2×2 Matrix'),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            _actionTile(
              context,
              tokens,
              icon: LucideIcons.arrowLeftRight,
              label: 'Swap Axes',
              onTap: canEdit
                  ? () => onUpdateNode(
                      node.copyWith(payload: p.withSwappedAxes()),
                    )
                  : null,
            ),
            if (onPrimaryEditNode != null && canEdit)
              _actionTile(
                context,
                tokens,
                icon: LucideIcons.pencil,
                label: 'Edit',
                onTap: () => onPrimaryEditNode!(node),
              ),
          ],
        ),
      ]);
      return items;
    }

    if (p is MermaidPayload) {
      final isLR = RegExp(r'\b(flowchart|graph)\s+LR\b').hasMatch(p.source);
      items.addAll([
        _sectionLabel(context, tokens, 'Mermaid Diagram'),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            _actionTile(
              context,
              tokens,
              icon: LucideIcons.arrowLeftRight,
              label: isLR ? 'Flow: LR' : 'Flow: TD',
              onTap: canEdit
                  ? () => onUpdateNode(
                      node.copyWith(
                        payload: p.copyWith(
                          source: isLR
                              ? p.source.replaceFirst(
                                  RegExp(r'\b(flowchart|graph)\s+LR\b'),
                                  'flowchart TD',
                                )
                              : p.source.replaceFirst(
                                  RegExp(r'\b(flowchart|graph)\s+(TD|TB)\b'),
                                  'flowchart LR',
                                ),
                        ),
                      ),
                    )
                  : null,
            ),
            if (onPrimaryEditNode != null && canEdit)
              _actionTile(
                context,
                tokens,
                icon: LucideIcons.pencil,
                label: 'Edit Source',
                onTap: () => onPrimaryEditNode!(node),
              ),
          ],
        ),
      ]);
      return items;
    }

    if (p is PollPayload) {
      items.addAll([
        _sectionLabel(context, tokens, 'Poll'),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            _actionTile(
              context,
              tokens,
              icon: LucideIcons.plus,
              label: '+ Option',
              onTap: canEdit
                  ? () => onUpdateNode(
                      node.copyWith(
                        payload: p.copyWith(
                          options: [
                            ...p.options,
                            PollOption(
                              id: 'opt_${DateTime.now().microsecondsSinceEpoch}',
                              label: 'Option ${p.options.length + 1}',
                            ),
                          ],
                        ),
                      ),
                    )
                  : null,
            ),
            _actionTile(
              context,
              tokens,
              icon: LucideIcons.eyeOff,
              label: 'Anonymous',
              selected: p.isAnonymous,
              onTap: canEdit
                  ? () => onUpdateNode(
                      node.copyWith(
                        payload: p.copyWith(isAnonymous: !p.isAnonymous),
                      ),
                    )
                  : null,
            ),
            _actionTile(
              context,
              tokens,
              icon: LucideIcons.squareCheck,
              label: 'Multi',
              selected: p.allowMultiple,
              onTap: canEdit
                  ? () => onUpdateNode(
                      node.copyWith(
                        payload: p.copyWith(allowMultiple: !p.allowMultiple),
                      ),
                    )
                  : null,
            ),
          ],
        ),
      ]);
      return items;
    }

    if (onPrimaryEditNode != null &&
        canEdit &&
        ((p is NestedBoardPayload && !p.isMoodboard) ||
            p is TimelinePayload ||
            p is SketchCardPayload ||
            p is MindMapNodePayload ||
            p is MindMapPayload ||
            p is StickyStackPayload ||
            p is AlignmentScalePayload ||
            p is AnnotatedImagePayload)) {
      items.add(
        _actionTile(
          context,
          tokens,
          icon: LucideIcons.pencil,
          label: 'Edit ${CanvasNodeToolMetadata.labelForNode(node)}',
          onTap: () => onPrimaryEditNode!(node),
        ),
      );
    }

    return items;
  }

  // ---------------------------------------------------------------------------
  // Shared Compact Design Controls (tldraw + Excalidraw Precision Controls)
  // ---------------------------------------------------------------------------
  List<Widget> _buildTypographyControls(
    BuildContext context,
    AppTokens tokens, {
    required CanvasNode node,
    required NodeAppearanceAdapter adapter,
    required bool canEdit,
  }) {
    final p = node.payload;
    final family = adapter.fontFamily ?? 'Inter';
    final size = adapter.fontSize ?? 16.0;
    final align = adapter.textAlign ?? TextAlign.left;

    return [
      _sectionLabel(context, tokens, 'Font'),
      const SizedBox(height: AppSpacing.xs),
      _fontGrid(
        context,
        tokens,
        selectedFamily: family,
        onPick: canEdit
            ? (f) => onUpdateNode(adapter.withTypography(fontFamily: f))
            : null,
      ),
      const SizedBox(height: AppSpacing.sm),
      _sectionLabel(
        context,
        tokens,
        'Text size',
        trailing: '${size.round()} px',
      ),
      const SizedBox(height: AppSpacing.xs),
      _segmentedRow<double>(
        context,
        tokens,
        value: _closestFontSizeBucket(size),
        items: const [
          (12.0, 'S', null),
          (16.0, 'M', null),
          (22.0, 'L', null),
          (30.0, 'XL', null),
        ],
        onSelected: canEdit
            ? (sz) => onUpdateNode(adapter.withTypography(fontSize: sz))
            : null,
      ),
      if (p is TextPayload) ...[
        const SizedBox(height: AppSpacing.xs),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            UiIconButton(
              icon: LucideIcons.bold,
              tooltip: 'Bold',
              size: UiButtonSize.sm,
              selected:
                  p.fontWeight == FontWeight.bold ||
                  p.fontWeight == FontWeight.w900,
              onPressed: canEdit
                  ? () {
                      final isBold =
                          p.fontWeight == FontWeight.bold ||
                          p.fontWeight == FontWeight.w900;
                      onUpdateNode(
                        node.copyWith(
                          payload: p.copyWith(
                            fontWeight: isBold
                                ? FontWeight.normal
                                : FontWeight.bold,
                          ),
                        ),
                      );
                    }
                  : null,
            ),
            UiIconButton(
              icon: LucideIcons.italic,
              tooltip: 'Italic',
              size: UiButtonSize.sm,
              selected: p.fontStyle == FontStyle.italic,
              onPressed: canEdit
                  ? () => onUpdateNode(
                      node.copyWith(
                        payload: p.copyWith(
                          fontStyle: p.fontStyle == FontStyle.italic
                              ? FontStyle.normal
                              : FontStyle.italic,
                        ),
                      ),
                    )
                  : null,
            ),
            UiIconButton(
              icon: LucideIcons.underline,
              tooltip: 'Underline',
              size: UiButtonSize.sm,
              selected: p.underline,
              onPressed: canEdit
                  ? () => onUpdateNode(
                      node.copyWith(
                        payload: p.copyWith(underline: !p.underline),
                      ),
                    )
                  : null,
            ),
            UiIconButton(
              icon: LucideIcons.strikethrough,
              tooltip: 'Strikethrough',
              size: UiButtonSize.sm,
              selected: p.strikethrough,
              onPressed: canEdit
                  ? () => onUpdateNode(
                      node.copyWith(
                        payload: p.copyWith(strikethrough: !p.strikethrough),
                      ),
                    )
                  : null,
            ),
          ],
        ),
      ],
      const SizedBox(height: AppSpacing.xs),
      _alignRow(
        context,
        tokens,
        selected: align,
        onPick: canEdit
            ? (a) => onUpdateNode(adapter.withTypography(textAlign: a))
            : null,
      ),
    ];
  }

  Widget _sectionLabel(
    BuildContext context,
    AppTokens tokens,
    String title, {
    String? trailing,
  }) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: tokens.textMuted,
              letterSpacing: AppTypography.inspectorSectionLabelTracking,
            ),
          ),
        ),
        if (trailing != null)
          Flexible(
            child: Text(
              trailing,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.end,
              style: AppTypography.mono(
                context,
                color: tokens.textMuted,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
            ),
          ),
      ],
    );
  }

  Widget _sectionDivider(AppTokens tokens) => Padding(
    padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
    child: Divider(
      height: AppBorder.thin,
      thickness: AppBorder.thin,
      color: tokens.panelBorder,
    ),
  );

  Widget _colorRow(
    BuildContext context,
    AppTokens tokens, {
    required List<Color> colors,
    required Color? selected,
    required bool allowTransparent,
    required ValueChanged<Color>? onPick,
    String? swatchKeyPrefix,
    Key? customColorKey,
    String? customColorSemanticLabel,
  }) {
    final activeColor = selected ?? tokens.text;
    final customPickerButton = Tooltip(
      message: customColorSemanticLabel ?? 'Custom color',
      waitDuration: const Duration(milliseconds: 350),
      child: UiPressable(
        key: customColorKey,
        onTap: onPick == null
            ? null
            : () => showUiDialog<void>(
                context: context,
                builder: (dialogCtx) => ColorPickerDialog(
                  dialogContext: dialogCtx,
                  dialogLabel: customColorSemanticLabel ?? 'Pick color',
                  title: customColorSemanticLabel ?? 'Pick color',
                  currentColor: activeColor,
                  onColorChanged: onPick,
                ),
              ),
        borderRadius: BorderRadius.circular(AppRadius.control),
        child: Container(
          width: 22,
          height: 22,
          decoration: BoxDecoration(
            color: activeColor.a < 0.02 ? tokens.panel : activeColor,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: tokens.panelBorder,
              width: AppBorder.thin,
            ),
          ),
          child: Icon(
            LucideIcons.pipette,
            size: 11,
            color: activeColor.a < 0.02
                ? tokens.textMuted
                : (activeColor.computeLuminance() > 0.55
                      ? const Color(0xFF0F172A)
                      : Colors.white),
          ),
        ),
      ),
    );
    return Wrap(
      spacing: 4,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (allowTransparent)
          _swatchButton(
            context,
            tokens,
            color: Colors.transparent,
            isTransparent: true,
            selected: selected != null && selected.a < 0.02,
            onTap: onPick != null ? () => onPick(Colors.transparent) : null,
          ),
        for (var i = 0; i < colors.length; i++)
          _swatchButton(
            context,
            tokens,
            key: swatchKeyPrefix != null
                ? ValueKey('$swatchKeyPrefix-$i')
                : null,
            color: colors[i],
            selected:
                selected != null &&
                selected.a >= 0.02 &&
                selected.toARGB32() == colors[i].toARGB32(),
            onTap: onPick != null ? () => onPick(colors[i]) : null,
          ),
        if (customColorSemanticLabel != null)
          Semantics(
            button: true,
            label: customColorSemanticLabel,
            child: customPickerButton,
          )
        else
          customPickerButton,
      ],
    );
  }

  Widget _swatchButton(
    BuildContext context,
    AppTokens tokens, {
    Key? key,
    required Color color,
    required bool selected,
    bool isTransparent = false,
    VoidCallback? onTap,
  }) {
    return UiPressable(
      key: key,
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        width: 22,
        height: 22,
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: selected ? tokens.accent : Colors.transparent,
            width: 1.5,
          ),
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: isTransparent ? tokens.panel : color,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(
              color: tokens.panelBorder,
              width: AppBorder.thin,
            ),
          ),
          child: isTransparent
              ? CustomPaint(
                  painter: _DiagonalSlashPainter(
                    color: tokens.textMuted.withValues(alpha: 0.65),
                  ),
                )
              : null,
        ),
      ),
    );
  }

  Widget _fillModeRow(
    BuildContext context,
    AppTokens tokens, {
    required CanvasNode node,
    required ShapePayload payload,
    required bool canEdit,
  }) {
    final isNone = !payload.patternFill && payload.fillOpacity <= 0.02;
    final isSoft =
        !payload.patternFill &&
        payload.fillOpacity > 0.02 &&
        payload.fillOpacity < 0.6;
    final isSolid = !payload.patternFill && payload.fillOpacity >= 0.6;
    final isHatch = payload.patternFill;
    return Row(
      children: [
        Expanded(
          child: _tileOption(
            context,
            tokens,
            label: 'None',
            selected: isNone,
            onTap: canEdit
                ? () => onUpdateNode(
                    node.copyWith(
                      payload: payload.copyWith(
                        patternFill: false,
                        fillOpacity: 0.0,
                      ),
                    ),
                  )
                : null,
          ),
        ),
        const SizedBox(width: 4),
        Expanded(
          child: _tileOption(
            context,
            tokens,
            label: 'Soft',
            selected: isSoft,
            onTap: canEdit
                ? () => onUpdateNode(
                    node.copyWith(
                      payload: payload.copyWith(
                        patternFill: false,
                        fillOpacity: 0.28,
                      ),
                    ),
                  )
                : null,
          ),
        ),
        const SizedBox(width: 4),
        Expanded(
          child: _tileOption(
            context,
            tokens,
            label: 'Solid',
            selected: isSolid,
            onTap: canEdit
                ? () => onUpdateNode(
                    node.copyWith(
                      payload: payload.copyWith(
                        patternFill: false,
                        fillOpacity: 1.0,
                      ),
                    ),
                  )
                : null,
          ),
        ),
        const SizedBox(width: 4),
        Expanded(
          child: _tileOption(
            context,
            tokens,
            key: const ValueKey('right-style-shape-pattern'),
            label: 'Hatch',
            selected: isHatch,
            onTap: canEdit
                ? () => onUpdateNode(
                    node.copyWith(
                      payload: payload.copyWith(
                        patternFill: !payload.patternFill,
                      ),
                    ),
                  )
                : null,
          ),
        ),
      ],
    );
  }

  Widget _strokeStyleRow(
    BuildContext context,
    AppTokens tokens, {
    required StrokeStyle active,
    required ValueChanged<StrokeStyle>? onChanged,
    String? keyPrefix,
  }) {
    return Row(
      children: [
        for (var i = 0; i < StrokeStyle.values.length; i++) ...[
          if (i > 0) const SizedBox(width: 4),
          Expanded(
            child: Tooltip(
              message:
                  StrokeStyle.values[i].name[0].toUpperCase() +
                  StrokeStyle.values[i].name.substring(1),
              waitDuration: const Duration(milliseconds: 350),
              child: UiPressable(
                key: keyPrefix != null
                    ? ValueKey('$keyPrefix-${StrokeStyle.values[i].name}')
                    : null,
                onTap: onChanged != null
                    ? () => onChanged(StrokeStyle.values[i])
                    : null,
                borderRadius: BorderRadius.circular(AppRadius.control),
                child: Container(
                  height: 28,
                  decoration: BoxDecoration(
                    color: active == StrokeStyle.values[i]
                        ? tokens.accentSoft
                        : tokens.panel,
                    borderRadius: BorderRadius.circular(AppRadius.control),
                    border: Border.all(
                      color: active == StrokeStyle.values[i]
                          ? tokens.accent
                          : tokens.panelBorder,
                      width: AppBorder.thin,
                    ),
                  ),
                  child: Center(
                    child: CustomPaint(
                      size: const Size(24, 10),
                      painter: _StrokeDashGlyphPainter(
                        style: StrokeStyle.values[i],
                        color: active == StrokeStyle.values[i]
                            ? tokens.accent
                            : tokens.text,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _routingRow(
    BuildContext context,
    AppTokens tokens, {
    Key? key,
    required ConnectorRouting active,
    required ValueChanged<ConnectorRouting>? onChanged,
  }) {
    final opts = const [
      (ConnectorRouting.straight, 'Straight'),
      (ConnectorRouting.orthogonal, 'Elbow'),
      (ConnectorRouting.curved, 'Curved'),
    ];
    return Row(
      key: key,
      children: [
        for (var i = 0; i < opts.length; i++) ...[
          if (i > 0) const SizedBox(width: 4),
          Expanded(
            child: Tooltip(
              message: opts[i].$2,
              waitDuration: const Duration(milliseconds: 350),
              child: UiPressable(
                key: ValueKey('right-style-routing-${opts[i].$1.name}'),
                onTap: onChanged != null ? () => onChanged(opts[i].$1) : null,
                borderRadius: BorderRadius.circular(AppRadius.control),
                child: Container(
                  height: 28,
                  decoration: BoxDecoration(
                    color: active == opts[i].$1
                        ? tokens.accentSoft
                        : tokens.panel,
                    borderRadius: BorderRadius.circular(AppRadius.control),
                    border: Border.all(
                      color: active == opts[i].$1
                          ? tokens.accent
                          : tokens.panelBorder,
                      width: AppBorder.thin,
                    ),
                  ),
                  child: Center(
                    child: CustomPaint(
                      size: const Size(22, 12),
                      painter: _RoutingGlyphPainter(
                        routing: opts[i].$1,
                        color: active == opts[i].$1
                            ? tokens.accent
                            : tokens.text,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _edgeCornerButton(
    BuildContext context,
    AppTokens tokens, {
    required bool rounded,
    required bool selected,
    required VoidCallback? onTap,
  }) {
    return Tooltip(
      message: rounded ? 'Rounded Corners' : 'Sharp Corners',
      waitDuration: const Duration(milliseconds: 350),
      child: UiPressable(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.control),
        child: Container(
          height: 28,
          decoration: BoxDecoration(
            color: selected ? tokens.accentSoft : tokens.panel,
            borderRadius: BorderRadius.circular(AppRadius.control),
            border: Border.all(
              color: selected ? tokens.accent : tokens.panelBorder,
              width: AppBorder.thin,
            ),
          ),
          child: Center(
            child: Container(
              width: 14,
              height: 14,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(rounded ? 4.5 : 0),
                border: Border.all(
                  color: selected ? tokens.accent : tokens.text,
                  width: 1.5,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _markerCycleButton(
    BuildContext context,
    AppTokens tokens, {
    Key? key,
    required LineMarker marker,
    required bool isStart,
    required String tooltip,
    required VoidCallback? onTap,
  }) {
    final active = marker != LineMarker.none;
    return Tooltip(
      message: tooltip,
      waitDuration: const Duration(milliseconds: 350),
      child: UiPressable(
        key: key,
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.control),
        child: Container(
          height: 28,
          decoration: BoxDecoration(
            color: active ? tokens.accentSoft : tokens.panel,
            borderRadius: BorderRadius.circular(AppRadius.control),
            border: Border.all(
              color: active ? tokens.accent : tokens.panelBorder,
              width: AppBorder.thin,
            ),
          ),
          child: Center(
            child: IconTheme(
              data: IconThemeData(color: active ? tokens.accent : tokens.text),
              child: LineMarkerGlyph(marker: marker, isStart: isStart),
            ),
          ),
        ),
      ),
    );
  }

  Widget _fontGrid(
    BuildContext context,
    AppTokens tokens, {
    required String selectedFamily,
    required ValueChanged<String>? onPick,
  }) {
    final entries = kFontCatalog.take(4).toList(growable: false);
    return Row(
      children: [
        for (var i = 0; i < entries.length; i++) ...[
          if (i > 0) const SizedBox(width: 4),
          Expanded(
            child: Tooltip(
              message: entries[i].label,
              waitDuration: const Duration(milliseconds: 350),
              child: UiPressable(
                onTap: onPick != null ? () => onPick(entries[i].family) : null,
                borderRadius: BorderRadius.circular(AppRadius.control),
                child: Container(
                  height: 28,
                  decoration: BoxDecoration(
                    color: selectedFamily == entries[i].family
                        ? tokens.accentSoft
                        : tokens.panel,
                    borderRadius: BorderRadius.circular(AppRadius.control),
                    border: Border.all(
                      color: selectedFamily == entries[i].family
                          ? tokens.accent
                          : tokens.panelBorder,
                      width: AppBorder.thin,
                    ),
                  ),
                  child: Center(
                    child: Text(
                      'Aa',
                      style: TextStyle(
                        fontFamily: entries[i].family,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: selectedFamily == entries[i].family
                            ? tokens.accent
                            : tokens.text,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _alignRow(
    BuildContext context,
    AppTokens tokens, {
    required TextAlign selected,
    required ValueChanged<TextAlign>? onPick,
  }) {
    const items = [
      (TextAlign.left, LucideIcons.alignLeft, 'Align Left'),
      (TextAlign.center, LucideIcons.alignCenter, 'Align Center'),
      (TextAlign.right, LucideIcons.alignRight, 'Align Right'),
    ];
    return Row(
      children: [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0) const SizedBox(width: 4),
          Expanded(
            child: Tooltip(
              message: items[i].$3,
              waitDuration: const Duration(milliseconds: 350),
              child: UiPressable(
                onTap: onPick != null ? () => onPick(items[i].$1) : null,
                borderRadius: BorderRadius.circular(AppRadius.control),
                child: Container(
                  height: 28,
                  decoration: BoxDecoration(
                    color: selected == items[i].$1
                        ? tokens.accentSoft
                        : tokens.panel,
                    borderRadius: BorderRadius.circular(AppRadius.control),
                    border: Border.all(
                      color: selected == items[i].$1
                          ? tokens.accent
                          : tokens.panelBorder,
                      width: AppBorder.thin,
                    ),
                  ),
                  child: Center(
                    child: Icon(
                      items[i].$2,
                      size: 14,
                      color: selected == items[i].$1
                          ? tokens.accent
                          : tokens.text,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _segmentedRow<T>(
    BuildContext context,
    AppTokens tokens, {
    required T value,
    required List<(T, String, IconData?)> items,
    required ValueChanged<T>? onSelected,
  }) {
    return Row(
      children: [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0) const SizedBox(width: 4),
          Expanded(
            child: _tileOption(
              context,
              tokens,
              label: items[i].$2,
              icon: items[i].$3,
              selected: items[i].$1 == value,
              onTap: onSelected != null ? () => onSelected(items[i].$1) : null,
            ),
          ),
        ],
      ],
    );
  }

  Widget _tileOption(
    BuildContext context,
    AppTokens tokens, {
    Key? key,
    required String label,
    IconData? icon,
    required bool selected,
    required VoidCallback? onTap,
  }) {
    return UiPressable(
      key: key,
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.control),
      child: Container(
        height: 28,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: BoxDecoration(
          color: selected ? tokens.accentSoft : tokens.panel,
          borderRadius: BorderRadius.circular(AppRadius.control),
          border: Border.all(
            color: selected ? tokens.accent : tokens.panelBorder,
            width: AppBorder.thin,
          ),
        ),
        child: Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(
                  icon,
                  size: 12,
                  color: selected ? tokens.accent : tokens.textMuted,
                ),
                const SizedBox(width: 4),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: selected ? tokens.accent : tokens.text,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _actionTile(
    BuildContext context,
    AppTokens tokens, {
    Key? key,
    IconData? icon,
    String? label,
    String? tooltip,
    bool selected = false,
    bool destructive = false,
    required VoidCallback? onTap,
  }) {
    final fg = destructive
        ? tokens.danger
        : selected
        ? tokens.accent
        : tokens.text;
    final bg = destructive
        ? tokens.danger.withValues(alpha: 0.1)
        : selected
        ? tokens.accentSoft
        : tokens.panel;
    final border = destructive
        ? tokens.danger.withValues(alpha: 0.35)
        : selected
        ? tokens.accent
        : tokens.panelBorder;
    final child = UiPressable(
      key: key,
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.control),
      child: Container(
        height: 28,
        padding: EdgeInsets.symmetric(horizontal: label != null ? 8 : 7),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(AppRadius.control),
          border: Border.all(color: border, width: AppBorder.thin),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon != null) Icon(icon, size: 13, color: fg),
            if (icon != null && label != null) const SizedBox(width: 4),
            if (label != null)
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: fg,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
    if (tooltip != null) {
      return Tooltip(
        message: tooltip,
        waitDuration: const Duration(milliseconds: 350),
        child: child,
      );
    }
    return child;
  }

  Widget _stepperRow(
    BuildContext context,
    AppTokens tokens, {
    required String label,
    required int value,
    required VoidCallback? onDec,
    required VoidCallback? onInc,
  }) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              fontSize: 11.5,
              color: tokens.textMuted,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        UiIconButton(
          icon: LucideIcons.minus,
          tooltip: 'Decrease $label',
          size: UiButtonSize.sm,
          onPressed: onDec,
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Text(
            '$value',
            style: AppTypography.mono(
              context,
              color: tokens.text,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
          ),
        ),
        UiIconButton(
          icon: LucideIcons.plus,
          tooltip: 'Increase $label',
          size: UiButtonSize.sm,
          onPressed: onInc,
        ),
      ],
    );
  }

  double _closestWidthBucket(double w) {
    const buckets = [1.5, 2.5, 4.0, 7.0];
    var best = buckets.first;
    var bestDiff = (w - best).abs();
    for (final b in buckets.skip(1)) {
      final d = (w - b).abs();
      if (d < bestDiff) {
        best = b;
        bestDiff = d;
      }
    }
    return best;
  }

  double _closestFontSizeBucket(double sz) {
    const buckets = [12.0, 16.0, 22.0, 30.0];
    var best = buckets.first;
    var bestDiff = (sz - best).abs();
    for (final b in buckets.skip(1)) {
      final d = (sz - b).abs();
      if (d < bestDiff) {
        best = b;
        bestDiff = d;
      }
    }
    return best;
  }
}

class UnifiedCanvasBrushPreviewPainter extends CustomPainter {
  final BrushStudioConfig? config;
  final Color color;
  final Color paperColor;
  final double strokeWidth;

  const UnifiedCanvasBrushPreviewPainter({
    required this.config,
    required this.color,
    required this.paperColor,
    required this.strokeWidth,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final brush = config;
    if (brush == null || size.isEmpty) return;
    UnifiedBrushEngine.paintPreviewCurve(
      canvas,
      size,
      config: brush,
      color: color,
      paperColor: paperColor,
      strokeWidth: strokeWidth,
    );
  }

  @override
  bool shouldRepaint(covariant UnifiedCanvasBrushPreviewPainter oldDelegate) =>
      config != oldDelegate.config ||
      color != oldDelegate.color ||
      paperColor != oldDelegate.paperColor ||
      strokeWidth != oldDelegate.strokeWidth;
}

class _DiagonalSlashPainter extends CustomPainter {
  final Color color;

  const _DiagonalSlashPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawLine(
      Offset(2, size.height - 2),
      Offset(size.width - 2, 2),
      Paint()
        ..color = color
        ..strokeWidth = 1.4
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _DiagonalSlashPainter old) => old.color != color;
}

class _StrokeDashGlyphPainter extends CustomPainter {
  final StrokeStyle style;
  final Color color;

  const _StrokeDashGlyphPainter({required this.style, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;

    switch (style) {
      case StrokeStyle.solid:
        canvas.drawLine(Offset(1, y), Offset(size.width - 1, y), p);
      case StrokeStyle.dashed:
        canvas.drawLine(Offset(1, y), Offset(7, y), p);
        canvas.drawLine(Offset(10, y), Offset(16, y), p);
        canvas.drawLine(Offset(19, y), Offset(size.width - 1, y), p);
      case StrokeStyle.dotted:
        for (double x = 2; x <= size.width - 2; x += 4.5) {
          canvas.drawCircle(Offset(x, y), 1.1, p..style = PaintingStyle.fill);
        }
      case StrokeStyle.draw:
        final path = Path()
          ..moveTo(1, y + 1.5)
          ..quadraticBezierTo(6, y - 3.0, 12, y)
          ..quadraticBezierTo(18, y + 3.0, size.width - 1, y - 1.5);
        canvas.drawPath(path, p);
    }
  }

  @override
  bool shouldRepaint(covariant _StrokeDashGlyphPainter old) =>
      old.style != style || old.color != color;
}

class _RoutingGlyphPainter extends CustomPainter {
  final ConnectorRouting routing;
  final Color color;

  const _RoutingGlyphPainter({required this.routing, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.7
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final path = Path();
    switch (routing) {
      case ConnectorRouting.straight:
        path
          ..moveTo(2, size.height - 2)
          ..lineTo(size.width - 2, 2);
      case ConnectorRouting.orthogonal:
        path
          ..moveTo(2, size.height - 2)
          ..lineTo(size.width * 0.5, size.height - 2)
          ..lineTo(size.width * 0.5, 2)
          ..lineTo(size.width - 2, 2);
      case ConnectorRouting.curved:
        path
          ..moveTo(2, size.height - 2)
          ..cubicTo(
            size.width * 0.45,
            size.height - 2,
            size.width * 0.55,
            2,
            size.width - 2,
            2,
          );
    }
    canvas.drawPath(path, p);
  }

  @override
  bool shouldRepaint(covariant _RoutingGlyphPainter old) =>
      old.routing != routing || old.color != color;
}

class _RightStyleCaptionSection extends StatefulWidget {
  final String nodeId;
  final UniversalDescriptionSnapshot snapshot;
  final bool supportsPlacement;
  final bool canEdit;
  final AppTokens tokens;
  final ValueChanged<UniversalDescriptionSnapshot> onUpdateSnapshot;

  const _RightStyleCaptionSection({
    required this.nodeId,
    required this.snapshot,
    required this.supportsPlacement,
    required this.canEdit,
    required this.tokens,
    required this.onUpdateSnapshot,
  });

  @override
  State<_RightStyleCaptionSection> createState() =>
      _RightStyleCaptionSectionState();
}

class _RightStyleCaptionSectionState extends State<_RightStyleCaptionSection> {
  late final TextEditingController _controller;
  late final FocusNode _focusNode;
  bool _syncing = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.snapshot.text ?? '');
    _focusNode = FocusNode(debugLabel: 'Right style panel caption')
      ..addListener(_syncWhenUnfocused);
  }

  @override
  void didUpdateWidget(covariant _RightStyleCaptionSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.nodeId != widget.nodeId) {
      _syncController(widget.snapshot.text ?? '');
    } else {
      _syncWhenUnfocused();
    }
  }

  void _syncWhenUnfocused() {
    if (_focusNode.hasFocus) return;
    _syncController(widget.snapshot.text ?? '');
  }

  void _syncController(String nextText) {
    if (_controller.text == nextText) return;
    _syncing = true;
    try {
      _controller.value = TextEditingValue(
        text: nextText,
        selection: TextSelection.collapsed(offset: nextText.length),
      );
    } finally {
      _syncing = false;
    }
  }

  void _toggleShow() {
    final nextShow = !widget.snapshot.show;
    widget.onUpdateSnapshot(widget.snapshot.copyWith(show: nextShow));
    if (nextShow) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focusNode.requestFocus();
      });
    }
  }

  @override
  void dispose() {
    _focusNode
      ..removeListener(_syncWhenUnfocused)
      ..dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = widget.tokens;
    final desc = widget.snapshot;
    final isInside = desc.placement == 'inside';
    final showInput =
        desc.show || (desc.text != null && desc.text!.trim().isNotEmpty);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            _buildTile(
              context,
              key: const ValueKey('right-style-caption-toggle'),
              icon: LucideIcons.fileText,
              label: desc.show ? 'Hide Caption' : 'Show Caption',
              selected: desc.show,
              onTap: widget.canEdit ? _toggleShow : null,
            ),
            if (widget.supportsPlacement && desc.show)
              _buildTile(
                context,
                key: const ValueKey('right-style-caption-placement'),
                icon: isInside
                    ? LucideIcons.arrowDownToLine
                    : LucideIcons.arrowUpRight,
                label: isInside ? 'Inside' : 'Outside',
                selected: isInside,
                onTap: widget.canEdit
                    ? () => widget.onUpdateSnapshot(
                        desc.copyWith(
                          placement: isInside ? 'outside' : 'inside',
                        ),
                      )
                    : null,
              ),
          ],
        ),
        if (showInput) ...[
          const SizedBox(height: AppSpacing.xs),
          UiTextField(
            key: const ValueKey('right-style-caption-input'),
            controller: _controller,
            focusNode: _focusNode,
            hint: 'Add caption...',
            enabled: widget.canEdit,
            minLines: 1,
            maxLines: 3,
            keyboardType: TextInputType.multiline,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm,
              vertical: AppSpacing.xs,
            ),
            textStyle: Theme.of(
              context,
            ).textTheme.labelSmall?.copyWith(color: tokens.text),
            onChanged: (value) {
              if (_syncing) return;
              final cleared = value.isEmpty;
              widget.onUpdateSnapshot(
                desc.copyWith(
                  text: cleared ? null : value,
                  clearText: cleared,
                  show: cleared ? desc.show : true,
                ),
              );
            },
          ),
        ],
      ],
    );
  }

  Widget _buildTile(
    BuildContext context, {
    required Key key,
    required IconData icon,
    required String label,
    required bool selected,
    required VoidCallback? onTap,
  }) {
    final tokens = widget.tokens;
    final fg = selected ? tokens.accent : tokens.text;
    final bg = selected ? tokens.accentSoft : tokens.panel;
    final border = selected ? tokens.accent : tokens.panelBorder;
    return UiPressable(
      key: key,
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.control),
      child: Container(
        height: 28,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(AppRadius.control),
          border: Border.all(color: border, width: AppBorder.thin),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: fg),
            const SizedBox(width: 4),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: fg,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RightStyleScrollBody extends StatefulWidget {
  final Widget child;

  const _RightStyleScrollBody({required this.child});

  @override
  State<_RightStyleScrollBody> createState() => _RightStyleScrollBodyState();
}

class _RightStyleScrollBodyState extends State<_RightStyleScrollBody> {
  final ScrollController _controller = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scrollbar(
      controller: _controller,
      child: SingleChildScrollView(
        controller: _controller,
        padding: const EdgeInsets.all(AppSpacing.md),
        child: widget.child,
      ),
    );
  }
}

class _RightBrushWidthField extends StatefulWidget {
  final double value;
  final ValueChanged<double> onChanged;

  const _RightBrushWidthField({required this.value, required this.onChanged});

  @override
  State<_RightBrushWidthField> createState() => _RightBrushWidthFieldState();
}

class _RightBrushWidthFieldState extends State<_RightBrushWidthField> {
  late final TextEditingController _controller;
  late final FocusNode _focusNode;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: _format(widget.value));
    _focusNode = FocusNode()..addListener(_handleFocusChange);
  }

  @override
  void didUpdateWidget(covariant _RightBrushWidthField oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncController();
  }

  @override
  void dispose() {
    _focusNode
      ..removeListener(_handleFocusChange)
      ..dispose();
    _controller.dispose();
    super.dispose();
  }

  static String _format(double value) {
    final rounded = (value * 10).round() / 10;
    return rounded % 1 == 0
        ? rounded.toInt().toString()
        : rounded.toStringAsFixed(1);
  }

  void _syncController({bool force = false}) {
    if (_focusNode.hasFocus && !force) return;
    final text = _format(widget.value);
    if (_controller.text == text) return;
    _controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  void _handleFocusChange() {
    if (mounted) setState(() {});
    if (!_focusNode.hasFocus) _commit();
  }

  void _commit() {
    final parsed = double.tryParse(_controller.text.trim());
    if (parsed == null || !parsed.isFinite) {
      _syncController(force: true);
      return;
    }
    final next = parsed.clamp(minBrushWidth, maxBrushWidth).toDouble();
    widget.onChanged(next);
    final text = _format(next);
    if (_controller.text == text) return;
    _controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final hasFocus = _focusNode.hasFocus;
    return SizedBox(
      width: 64,
      height: AppControlSize.minimumHitTarget,
      child: Semantics(
        textField: true,
        label: 'Custom brush width',
        hint: 'Enter a width from $minBrushWidth to $maxBrushWidth',
        child: Stack(
          alignment: Alignment.center,
          children: [
            AnimatedContainer(
              key: const ValueKey('custom-brush-width-box'),
              duration: AppMotion.short,
              width: 64,
              height: AppControlSize.compact,
              decoration: BoxDecoration(
                color: tokens.panel,
                borderRadius: BorderRadius.circular(tokens.controlRadius),
                border: Border.all(
                  color: hasFocus ? tokens.accent : tokens.panelBorder,
                  width: hasFocus ? AppBorder.focus : AppBorder.thin,
                ),
              ),
            ),
            Theme(
              data: Theme.of(context).copyWith(
                inputDecorationTheme: const InputDecorationTheme(
                  border: OutlineInputBorder(
                    borderSide: BorderSide.none,
                    gapPadding: 0,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderSide: BorderSide.none,
                    gapPadding: 0,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderSide: BorderSide.none,
                    gapPadding: 0,
                  ),
                  disabledBorder: OutlineInputBorder(
                    borderSide: BorderSide.none,
                    gapPadding: 0,
                  ),
                  errorBorder: OutlineInputBorder(
                    borderSide: BorderSide.none,
                    gapPadding: 0,
                  ),
                  focusedErrorBorder: OutlineInputBorder(
                    borderSide: BorderSide.none,
                    gapPadding: 0,
                  ),
                  filled: false,
                  isDense: true,
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              child: TextField(
                key: const ValueKey('custom-brush-width'),
                controller: _controller,
                focusNode: _focusNode,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                textInputAction: TextInputAction.done,
                textAlign: TextAlign.center,
                textAlignVertical: TextAlignVertical.center,
                cursorColor: tokens.accent,
                maxLines: 1,
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                ],
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: tokens.text,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  height: 1.0,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
                decoration: const InputDecoration(
                  border: OutlineInputBorder(
                    borderSide: BorderSide.none,
                    gapPadding: 0,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderSide: BorderSide.none,
                    gapPadding: 0,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderSide: BorderSide.none,
                    gapPadding: 0,
                  ),
                  disabledBorder: OutlineInputBorder(
                    borderSide: BorderSide.none,
                    gapPadding: 0,
                  ),
                  errorBorder: OutlineInputBorder(
                    borderSide: BorderSide.none,
                    gapPadding: 0,
                  ),
                  focusedErrorBorder: OutlineInputBorder(
                    borderSide: BorderSide.none,
                    gapPadding: 0,
                  ),
                  filled: false,
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(vertical: 19.5),
                ),
                onSubmitted: (_) => _commit(),
                onEditingComplete: _commit,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InlineShowMoreSection extends StatefulWidget {
  final Key toggleKey;
  final String transformKeyPrefix;
  final double minExtent;
  final CanvasNode node;
  final bool canEdit;
  final ValueChanged<CanvasNode> onUpdateNode;
  final WidgetBuilder advancedBuilder;

  const _InlineShowMoreSection({
    super.key,
    required this.toggleKey,
    required this.transformKeyPrefix,
    required this.minExtent,
    required this.node,
    required this.canEdit,
    required this.onUpdateNode,
    required this.advancedBuilder,
  });

  @override
  State<_InlineShowMoreSection> createState() => _InlineShowMoreSectionState();
}

class _InlineShowMoreSectionState extends State<_InlineShowMoreSection> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final node = widget.node;
    final canEdit = widget.canEdit;
    final keyPrefix = widget.transformKeyPrefix;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedSize(
          duration: AppMotion.durationFor(context, AppMotion.snappy),
          curve: AppMotion.settleCurve,
          alignment: Alignment.topCenter,
          child: !_expanded
              ? const SizedBox.shrink()
              : Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const UiSectionHeader(title: 'TRANSFORM'),
                      const SizedBox(height: AppSpacing.sm),
                      Row(
                        children: [
                          Expanded(
                            child: _CompactTransformField(
                              key: ValueKey('$keyPrefix-x'),
                              prefix: 'X',
                              value: node.x,
                              enabled: canEdit,
                              onCommit: (val) =>
                                  widget.onUpdateNode(node.copyWith(x: val)),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: _CompactTransformField(
                              key: ValueKey('$keyPrefix-y'),
                              prefix: 'Y',
                              value: node.y,
                              enabled: canEdit,
                              onCommit: (val) =>
                                  widget.onUpdateNode(node.copyWith(y: val)),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Row(
                        children: [
                          Expanded(
                            child: _CompactTransformField(
                              key: ValueKey('$keyPrefix-w'),
                              prefix: 'W',
                              value: node.width,
                              enabled: canEdit,
                              onCommit: (val) => widget.onUpdateNode(
                                node.copyWith(
                                  width: math
                                      .max(widget.minExtent, val)
                                      .toDouble(),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: _CompactTransformField(
                              key: ValueKey('$keyPrefix-h'),
                              prefix: 'H',
                              value: node.height,
                              enabled: canEdit,
                              onCommit: (val) => widget.onUpdateNode(
                                node.copyWith(
                                  height: math
                                      .max(widget.minExtent, val)
                                      .toDouble(),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Row(
                        children: [
                          Expanded(
                            child: _CompactTransformField(
                              key: ValueKey('$keyPrefix-rotation'),
                              prefix: 'R°',
                              value: node.rotation * 180 / math.pi,
                              enabled: canEdit,
                              onCommit: (val) => widget.onUpdateNode(
                                node.copyWith(rotation: val * math.pi / 180),
                              ),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.xs),
                          UiIconButton(
                            key: ValueKey('$keyPrefix-rotate-90'),
                            icon: LucideIcons.rotateCw,
                            tooltip: 'Rotate 90°',
                            size: UiButtonSize.sm,
                            onPressed: canEdit
                                ? () => widget.onUpdateNode(
                                    node.copyWith(
                                      rotation:
                                          (node.rotation + (math.pi / 2)) %
                                          (2 * math.pi),
                                    ),
                                  )
                                : null,
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Divider(height: 1, color: tokens.panelBorder),
                      const SizedBox(height: AppSpacing.md),
                      widget.advancedBuilder(context),
                    ],
                  ),
                ),
        ),
        SizedBox(
          width: double.infinity,
          child: UiButton(
            key: widget.toggleKey,
            variant: UiButtonVariant.ghost,
            size: UiButtonSize.sm,
            mainAxisSize: MainAxisSize.max,
            suffix: Icon(
              _expanded ? LucideIcons.chevronUp : LucideIcons.chevronDown,
              size: 14,
              color: tokens.textMuted,
            ),
            onPressed: () => setState(() => _expanded = !_expanded),
            child: Text(
              _expanded ? 'Show less' : 'Show more',
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: tokens.text,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _CompactTransformField extends StatefulWidget {
  final String prefix;
  final double value;
  final bool enabled;
  final ValueChanged<double> onCommit;

  const _CompactTransformField({
    super.key,
    required this.prefix,
    required this.value,
    required this.enabled,
    required this.onCommit,
  });

  @override
  State<_CompactTransformField> createState() => _CompactTransformFieldState();
}

class _CompactTransformFieldState extends State<_CompactTransformField> {
  late final TextEditingController _controller;
  late final FocusNode _focusNode;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: _format(widget.value));
    _focusNode = FocusNode()..addListener(_handleFocusChange);
  }

  @override
  void didUpdateWidget(covariant _CompactTransformField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_focusNode.hasFocus && oldWidget.value != widget.value) {
      _controller.text = _format(widget.value);
    }
  }

  @override
  void dispose() {
    _focusNode
      ..removeListener(_handleFocusChange)
      ..dispose();
    _controller.dispose();
    super.dispose();
  }

  String _format(double value) {
    if (!value.isFinite) return '0';
    final rounded = (value * 10).round() / 10;
    return rounded == rounded.roundToDouble()
        ? rounded.round().toString()
        : rounded.toStringAsFixed(1);
  }

  void _handleFocusChange() {
    if (!_focusNode.hasFocus) {
      _commit();
    }
  }

  void _commit() {
    if (!widget.enabled) return;
    final parsed = double.tryParse(_controller.text.trim());
    if (parsed == null || !parsed.isFinite) {
      _controller.text = _format(widget.value);
      return;
    }
    if ((parsed - widget.value).abs() > 0.01) {
      widget.onCommit(parsed);
    }
    _controller.text = _format(parsed);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return UiTextField(
      controller: _controller,
      focusNode: _focusNode,
      enabled: widget.enabled,
      keyboardType: const TextInputType.numberWithOptions(
        signed: true,
        decimal: true,
      ),
      textInputAction: TextInputAction.done,
      textStyle: Theme.of(context).textTheme.labelMedium?.copyWith(
        color: tokens.text,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
      prefix: Padding(
        padding: const EdgeInsets.only(right: AppSpacing.xs),
        child: Text(
          widget.prefix,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: tokens.textMuted,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xs,
      ),
      onSubmitted: (_) => _commit(),
      onEditingComplete: _commit,
    );
  }
}
