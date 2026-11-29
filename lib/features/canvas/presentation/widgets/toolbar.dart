import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_colorpicker/flutter_colorpicker.dart';
import 'package:varian/app/responsive.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/drawing_payload.dart';
import 'package:varian/features/canvas/presentation/widgets/color_picker_dialog.dart';
import 'package:varian/features/canvas/presentation/widgets/tool_launcher_popover.dart';
import 'package:varian/features/canvas/state/tool_provider.dart';
import 'package:varian/features/charts/presentation/chart_palette.dart';
import 'package:varian/features/diagrams/presentation/diagram_shape_palette.dart';

class ToolItem {
  final CanvasTool tool;
  final IconData icon;
  final String label;
  final String? sectionTitle;

  const ToolItem(this.tool, this.icon, this.label, {this.sectionTitle});
}

class ToolCategory {
  final String id;
  final String title;
  final IconData defaultIcon;
  final List<ToolItem> items;

  const ToolCategory({
    required this.id,
    required this.title,
    required this.defaultIcon,
    required this.items,
  });
}

class _BrushWidthField extends StatefulWidget {
  final double value;
  final ValueChanged<double> onChanged;

  const _BrushWidthField({required this.value, required this.onChanged});

  @override
  State<_BrushWidthField> createState() => _BrushWidthFieldState();
}

class _BrushWidthFieldState extends State<_BrushWidthField> {
  late final TextEditingController _controller;
  late final FocusNode _focusNode;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: _format(widget.value));
    _focusNode = FocusNode()..addListener(_handleFocusChange);
  }

  @override
  void didUpdateWidget(covariant _BrushWidthField oldWidget) {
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

  static String _format(double value) =>
      value % 1 == 0 ? value.toInt().toString() : value.toString();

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
  Widget build(BuildContext context) => SizedBox(
    width: 62,
    height: AppControlSize.minimumHitTarget,
    child: Semantics(
      textField: true,
      label: 'Custom brush width',
      hint: 'Enter a width from $minBrushWidth to $maxBrushWidth',
      child: UiTextField(
        key: const ValueKey('custom-brush-width'),
        controller: _controller,
        focusNode: _focusNode,
        label: 'Custom',
        hint: '1–100',
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        textInputAction: TextInputAction.done,
        textAlign: TextAlign.center,
        onSubmitted: (_) => _commit(),
        onEditingComplete: _commit,
      ),
    ),
  );
}

class CanvasToolbar extends ConsumerStatefulWidget {
  final bool aiActive;
  final bool showCollaborationTools;
  final bool coveredByCompactPanel;
  final double panelTopInset;
  final VoidCallback? onModel3dPressed;
  final VoidCallback? onBulkStickyPressed;

  const CanvasToolbar({
    super.key,
    this.aiActive = false,
    this.showCollaborationTools = true,
    this.coveredByCompactPanel = false,
    this.panelTopInset = AppSpacing.md,
    this.onModel3dPressed,
    this.onBulkStickyPressed,
  });

  @override
  ConsumerState<CanvasToolbar> createState() => _CanvasToolbarState();
}

class _CanvasToolbarState extends ConsumerState<CanvasToolbar> {
  String? _expandedCategoryId;
  String? _flyoutAnchorCategoryId;
  final Map<String, LayerLink> _categoryLinks = {};

  @override
  void didUpdateWidget(covariant CanvasToolbar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.coveredByCompactPanel && widget.coveredByCompactPanel) {
      _expandedCategoryId = null;
    }
  }

  LayerLink _categoryLink(String categoryId) =>
      _categoryLinks.putIfAbsent(categoryId, LayerLink.new);

  Future<void> _openToolLauncher(
    BuildContext context, {
    required Set<String> visibleCategoryIds,
  }) {
    setState(() => _expandedCategoryId = null);
    return showUiDialog<void>(
      context: context,
      builder: (dialogContext) => CanvasToolLauncherPopover(
        showCollaborationTools: widget.showCollaborationTools,
        onClose: () => Navigator.of(dialogContext).pop(),
        onToolSelected: (tool) {
          ref.read(activeToolProvider.notifier).setTool(tool);
          if (tool == CanvasTool.diagramShape &&
              visibleCategoryIds.contains('diagrams')) {
            setState(() {
              _expandedCategoryId = 'diagrams';
              _flyoutAnchorCategoryId = 'diagrams';
            });
          } else if (tool == CanvasTool.chart &&
              visibleCategoryIds.contains('charts')) {
            setState(() {
              _expandedCategoryId = 'charts';
              _flyoutAnchorCategoryId = 'charts';
            });
          } else if (tool == CanvasTool.model3d) {
            widget.onModel3dPressed?.call();
          }
        },
      ),
    );
  }

  static const List<ToolCategory> _categories = [
    ToolCategory(
      id: 'pointer',
      title: 'Navigation',
      defaultIcon: Icons.near_me_outlined,
      items: [
        ToolItem(CanvasTool.select, Icons.near_me_outlined, 'Select (V)'),
        ToolItem(CanvasTool.hand, Icons.pan_tool_outlined, 'Hand / Pan (H)'),
      ],
    ),
    ToolCategory(
      id: 'shapes',
      title: 'Shapes & Links',
      defaultIcon: Icons.crop_square,
      items: [
        ToolItem(CanvasTool.frame, Icons.crop_free, 'Frame Container (F)'),
        ToolItem(CanvasTool.rectangle, Icons.crop_square, 'Rectangle (R)'),
        ToolItem(CanvasTool.ellipse, Icons.circle_outlined, 'Ellipse (O)'),
        ToolItem(
          CanvasTool.diamond,
          Icons.change_history,
          'Diamond (Decision)',
        ),
        ToolItem(
          CanvasTool.cylinder,
          Icons.storage_outlined,
          'Cylinder (Database)',
        ),
        ToolItem(
          CanvasTool.parallelogram,
          Icons.view_sidebar_outlined,
          'Data / IO',
        ),
        ToolItem(CanvasTool.line, Icons.horizontal_rule, 'Line (L)'),
        ToolItem(CanvasTool.arrow, Icons.arrow_right_alt, 'Arrow (A)'),
        ToolItem(
          CanvasTool.connector,
          Icons.hub_outlined,
          'Smart Connector (C)',
        ),
      ],
    ),
    ToolCategory(
      id: 'diagrams',
      title: 'Diagrams',
      defaultIcon: Icons.account_tree_outlined,
      items: [
        ToolItem(
          CanvasTool.diagramShape,
          Icons.category_outlined,
          'Native diagram shapes',
        ),
        ToolItem(CanvasTool.mindMap, Icons.account_tree, 'Mind map'),
        ToolItem(
          CanvasTool.mermaid,
          Icons.account_tree_outlined,
          'Mermaid source',
        ),
        ToolItem(CanvasTool.aiFlowNode, Icons.auto_awesome, 'AI Flow'),
      ],
    ),
    ToolCategory(
      id: 'charts',
      title: 'Charts',
      defaultIcon: Icons.bar_chart,
      items: [ToolItem(CanvasTool.chart, Icons.bar_chart, 'Chart types')],
    ),
    ToolCategory(
      id: 'creative',
      title: 'Draw & Vector',
      defaultIcon: Icons.draw_outlined,
      items: [
        ToolItem(
          CanvasTool.drawingPaper,
          Icons.note_add_outlined,
          'Drawing Paper Studio',
        ),
        ToolItem(CanvasTool.brush, Icons.draw_outlined, 'Brush / Freehand (B)'),
        ToolItem(CanvasTool.pen, Icons.colorize, 'Vector Pen Tool (P)'),
        ToolItem(CanvasTool.sketchCard, Icons.gesture_outlined, 'Sketch Card'),
        ToolItem(
          CanvasTool.annotate,
          Icons.push_pin_outlined,
          'Annotate Image',
        ),
      ],
    ),
    ToolCategory(
      id: 'text',
      title: 'Text & Notes',
      defaultIcon: Icons.title,
      items: [
        ToolItem(CanvasTool.text, Icons.title, 'Text (T)'),
        ToolItem(
          CanvasTool.stickyNote,
          Icons.sticky_note_2_outlined,
          'Sticky Note (N)',
        ),
        ToolItem(CanvasTool.stickyStack, Icons.sticky_note_2, 'Sticky Stack'),
        ToolItem(CanvasTool.document, Icons.description_outlined, 'Document'),
        ToolItem(
          CanvasTool.colorSwatch,
          Icons.palette_outlined,
          'Color Swatch',
        ),
        ToolItem(CanvasTool.codeBlock, Icons.code, 'Code Block'),
        ToolItem(CanvasTool.flipCard, Icons.flip, 'Flip Card'),
      ],
    ),
    ToolCategory(
      id: 'org',
      title: 'Structure',
      defaultIcon: Icons.table_chart_outlined,
      items: [
        ToolItem(
          CanvasTool.todoList,
          Icons.checklist_outlined,
          'To-do List (X)',
        ),
        ToolItem(
          CanvasTool.tableGrid,
          Icons.table_chart_outlined,
          'Table Matrix (G)',
        ),
        ToolItem(
          CanvasTool.columnContainer,
          Icons.view_column_outlined,
          'Column Card (U)',
        ),
        ToolItem(
          CanvasTool.nestedBoard,
          Icons.dashboard_customize_outlined,
          'Nested Board',
        ),
        ToolItem(CanvasTool.component, Icons.widgets_outlined, 'Component (K)'),
        ToolItem(
          CanvasTool.actionButton,
          Icons.smart_button_outlined,
          'Action Button',
        ),
        ToolItem(CanvasTool.matrix2x2, Icons.grid_view_outlined, '2×2 Matrix'),
        ToolItem(CanvasTool.timeline, Icons.timeline_outlined, 'Timeline'),
      ],
    ),
    ToolCategory(
      id: 'media',
      title: 'Media & Cards',
      defaultIcon: Icons.perm_media_outlined,
      items: [
        ToolItem(CanvasTool.image, Icons.image_outlined, 'Image Asset (I)'),
        ToolItem(
          CanvasTool.fileCard,
          Icons.insert_drive_file_outlined,
          'File Card',
        ),
        ToolItem(
          CanvasTool.model3d,
          Icons.view_in_ar_outlined,
          '3D Model (GLB)',
        ),
        ToolItem(CanvasTool.linkCard, Icons.link_outlined, 'Link Card'),
        ToolItem(CanvasTool.videoCard, Icons.videocam_outlined, 'Video Card'),
        ToolItem(CanvasTool.audioCard, Icons.audiotrack_outlined, 'Audio Card'),
        ToolItem(CanvasTool.mapCard, Icons.map_outlined, 'Map Location'),
        ToolItem(CanvasTool.embed, Icons.smart_display_outlined, 'Embed Media'),
      ],
    ),
    ToolCategory(
      id: 'collab',
      title: 'Feedback',
      defaultIcon: Icons.chat_bubble_outline,
      items: [
        ToolItem(CanvasTool.comment, Icons.chat_bubble_outline, 'Comment (M)'),
        ToolItem(CanvasTool.poll, Icons.poll_outlined, 'Poll'),
        ToolItem(
          CanvasTool.alignmentScale,
          Icons.linear_scale_outlined,
          'Alignment Scale',
        ),
        ToolItem(
          CanvasTool.spinnerWheel,
          Icons.casino_outlined,
          'Spinner Wheel',
        ),
      ],
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final activeTool = ref.watch(activeToolProvider);
    final brushConfig = ref.watch(activeBrushConfigProvider);
    final tokens = context.appTokens;

    final navigationCategory = _categories.firstWhere(
      (category) => category.id == 'pointer',
    );
    final allVisibleCategories = _categories
        .where(
          (category) =>
              category.id != 'pointer' &&
              (widget.showCollaborationTools || category.id != 'collab'),
        )
        .toList(growable: false);

    return LayoutBuilder(
      builder: (context, constraints) {
        final dockPadding = AppSpacing.xxs * 4;
        final separatorWidth = (AppSpacing.xxs * 2) + AppBorder.thin;
        final canvasInsets = AppResponsive.pagePadding(context);
        final safeBottomInset = MediaQuery.paddingOf(context).bottom;
        final dockBottomInset = canvasInsets.bottom + safeBottomInset;
        final maxDockWidth = math.max(
          0.0,
          constraints.maxWidth - canvasInsets.horizontal,
        );
        final maxDockTargets =
            ((maxDockWidth - dockPadding - separatorWidth) /
                    AppControlSize.minimumHitTarget)
                .floor()
                .clamp(1, 100)
                .toInt();
        final navigationInFlyout = maxDockTargets < 8;
        final dockNavigationTools = navigationInFlyout
            ? const <ToolItem>[]
            : navigationCategory.items;
        final categoriesForDock = <ToolCategory>[
          if (navigationInFlyout) navigationCategory,
          ...allVisibleCategories,
        ];
        final needsMoreCategory =
            dockNavigationTools.length + categoriesForDock.length >
            maxDockTargets;
        final showLauncherInDock =
            !needsMoreCategory &&
            (dockNavigationTools.length + categoriesForDock.length + 1 <=
                maxDockTargets);
        final launcherTargetCount = showLauncherInDock ? 1 : 0;
        final primaryCategoryCount = needsMoreCategory
            ? (maxDockTargets - dockNavigationTools.length - 1)
                  .clamp(0, categoriesForDock.length)
                  .toInt()
            : categoriesForDock.length;
        final visibleCategories = <ToolCategory>[
          ...categoriesForDock.take(primaryCategoryCount),
          if (needsMoreCategory)
            ToolCategory(
              id: 'more',
              title: 'More Tools',
              defaultIcon: Icons.more_horiz,
              items: [
                for (final category in categoriesForDock.skip(
                  primaryCategoryCount,
                ))
                  for (final item in category.items)
                    ToolItem(
                      item.tool,
                      item.icon,
                      item.label,
                      sectionTitle: category.title,
                    ),
              ],
            ),
        ];
        final expandedCategory = visibleCategories
            .where((category) => category.id == _expandedCategoryId)
            .firstOrNull;
        final dockWidth = math.min(
          maxDockWidth,
          ((visibleCategories.length +
                      dockNavigationTools.length +
                      launcherTargetCount) *
                  AppControlSize.minimumHitTarget) +
              dockPadding +
              separatorWidth,
        );
        final maxToolbarHeight = math.max(
          0.0,
          constraints.maxHeight -
              widget.panelTopInset -
              AppControlSize.minimumHitTarget -
              dockBottomInset,
        );
        final maxPopoverHeight = math.min(
          maxToolbarHeight,
          AppOverlaySize.menuMaxHeight,
        );
        const flyoutPadding = AppSpacing.xs + AppSpacing.xxs;
        final flyoutContentHeight = math.max(
          0.0,
          maxPopoverHeight - (flyoutPadding * 2) - (AppBorder.thin * 2),
        );
        final brushContentHeight = math.max(
          0.0,
          maxPopoverHeight - (AppSpacing.sm * 2) - (AppBorder.thin * 2),
        );
        final hasFlyoutCategory =
            expandedCategory != null &&
            (expandedCategory.items.length > 1 ||
                expandedCategory.id == 'charts');
        final flyoutCategory = hasFlyoutCategory ? expandedCategory : null;
        final diagramVisibleItems = flyoutCategory?.id == 'diagrams'
            ? math.min(flyoutCategory!.items.length, 3)
            : 0;
        final diagramPaletteChromeHeight = flyoutCategory?.id == 'diagrams'
            ? AppControlSize.minimumHitTarget +
                  (AppSpacing.xxs * 2) +
                  AppSpacing.xs +
                  (diagramVisibleItems * AppControlSize.minimumHitTarget) +
                  ((diagramVisibleItems - 1) * AppSpacing.xxs) +
                  AppSpacing.xs
            : 0.0;
        final diagramPaletteHeight = math.max(
          (AppControlSize.minimumHitTarget * 2) +
              (AppSpacing.md * 2) +
              AppSpacing.lg,
          flyoutContentHeight - diagramPaletteChromeHeight,
        );
        final showBrushPanel =
            activeTool == CanvasTool.brush &&
            !widget.aiActive &&
            expandedCategory == null;
        final brushAnchorCategoryId =
            visibleCategories.any((category) => category.id == 'creative')
            ? 'creative'
            : visibleCategories.first.id;
        final panelAnchorCategoryId = hasFlyoutCategory
            ? expandedCategory.id
            : showBrushPanel
            ? brushAnchorCategoryId
            : _flyoutAnchorCategoryId ?? visibleCategories.first.id;
        final dockTargetCount =
            visibleCategories.length +
            dockNavigationTools.length +
            launcherTargetCount;
        final panelAnchorTargetIndex =
            dockNavigationTools.length +
            math.max(
              0,
              visibleCategories.indexWhere(
                (category) => category.id == panelAnchorCategoryId,
              ),
            );
        final isRtl = Directionality.of(context) == TextDirection.rtl;
        final panelAnchorVisualIndex = isRtl
            ? dockTargetCount - 1 - panelAnchorTargetIndex
            : panelAnchorTargetIndex;
        final compactPanelAlignsRight =
            constraints.maxWidth < 760 &&
            hasFlyoutCategory &&
            panelAnchorVisualIndex >= (dockTargetCount - 1) / 2;
        final centerCompactPalette =
            constraints.maxWidth < 760 &&
            (flyoutCategory?.id == 'diagrams' ||
                flyoutCategory?.id == 'charts');
        final panelAnchorCategoryIndex = math.max(
          0,
          visibleCategories.indexWhere(
            (category) => category.id == panelAnchorCategoryId,
          ),
        );
        final dockLeft = (constraints.maxWidth - dockWidth) / 2;
        final compactPaletteAnchorCenterX = isRtl
            ? dockLeft +
                  dockWidth -
                  AppSpacing.xxs -
                  (dockNavigationTools.length *
                      AppControlSize.minimumHitTarget) -
                  separatorWidth -
                  (panelAnchorCategoryIndex * AppControlSize.minimumHitTarget) -
                  (AppControlSize.minimumHitTarget / 2)
            : dockLeft +
                  AppSpacing.xxs +
                  (dockNavigationTools.length *
                      AppControlSize.minimumHitTarget) +
                  separatorWidth +
                  (panelAnchorCategoryIndex * AppControlSize.minimumHitTarget) +
                  (AppControlSize.minimumHitTarget / 2);
        final compactPaletteHorizontalOffset = centerCompactPalette
            ? (constraints.maxWidth / 2) - compactPaletteAnchorCenterX
            : 0.0;
        final panelKey = hasFlyoutCategory
            ? ValueKey<String>('category-${expandedCategory.id}')
            : const ValueKey<String>('brush-settings');

        return Stack(
          clipBehavior: Clip.none,
          children: [
            // Compact horizontal tool dock, centered along the canvas bottom.
            Positioned(
              left: (constraints.maxWidth - dockWidth) / 2,
              bottom: dockBottomInset,
              width: dockWidth,
              height: AppControlSize.minimumHitTarget,
              child: AppFloatingBar(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxs),
                child: SingleChildScrollView(
                  key: const ValueKey('canvas-toolbar-sidebar-scroll'),
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ...dockNavigationTools.map((item) {
                        final isActive = activeTool == item.tool;
                        final toolKey = item.tool == CanvasTool.select
                            ? 'pointer'
                            : 'hand';

                        return Tooltip(
                          message: item.label,
                          preferBelow: false,
                          excludeFromSemantics: true,
                          child: Semantics(
                            button: true,
                            label: item.label,
                            selected: isActive,
                            child: Material(
                              color: Colors.transparent,
                              child: InkWell(
                                borderRadius: BorderRadius.circular(
                                  AppRadius.pill,
                                ),
                                onTap: () {
                                  ref
                                      .read(activeToolProvider.notifier)
                                      .setTool(item.tool);
                                  setState(() => _expandedCategoryId = null);
                                },
                                child: SizedBox(
                                  key: ValueKey(
                                    'canvas-toolbar-category-target-$toolKey',
                                  ),
                                  width: AppControlSize.minimumHitTarget,
                                  height: AppControlSize.minimumHitTarget,
                                  child: Center(
                                    child: AnimatedContainer(
                                      key: ValueKey(
                                        'canvas-toolbar-category-visual-$toolKey',
                                      ),
                                      duration: AppMotion.durationFor(
                                        context,
                                        AppMotion.hover,
                                      ),
                                      curve: AppMotion.snappyCurve,
                                      width: AppControlSize.regular,
                                      height: AppControlSize.regular,
                                      decoration: BoxDecoration(
                                        color: isActive
                                            ? tokens.accent
                                            : Colors.transparent,
                                        borderRadius: BorderRadius.circular(
                                          AppRadius.pill,
                                        ),
                                        border: isActive
                                            ? Border.all(
                                                color: tokens.accentForeground
                                                    .withValues(alpha: 0.16),
                                                width: AppBorder.thin,
                                              )
                                            : null,
                                      ),
                                      child: Icon(
                                        item.icon,
                                        size: 19,
                                        color: isActive
                                            ? tokens.accentForeground
                                            : tokens.textMuted,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      }),
                      Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: AppSpacing.xxs,
                        ),
                        child: SizedBox(
                          width: AppBorder.thin,
                          height: 22,
                          child: ColoredBox(color: tokens.panelBorder),
                        ),
                      ),
                      ...visibleCategories.map((cat) {
                        final activeToolInCategory = cat.items
                            .where((it) => it.tool == activeTool)
                            .firstOrNull;
                        final isCategoryActive = activeToolInCategory != null;
                        final isExpanded = _expandedCategoryId == cat.id;

                        // Display active item icon if selected, otherwise category default icon
                        final displayIcon =
                            activeToolInCategory?.icon ?? cat.defaultIcon;

                        final categoryTooltip = '${cat.title} (Click to open)';

                        final categoryButton = Semantics(
                          button: true,
                          label: '${cat.title} tools',
                          selected: isCategoryActive,
                          expanded: isExpanded,
                          child: Material(
                            color: Colors.transparent,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(
                                AppRadius.pill,
                              ),
                              onTap: () {
                                setState(() {
                                  _flyoutAnchorCategoryId = cat.id;
                                  if (_expandedCategoryId == cat.id) {
                                    _expandedCategoryId = null;
                                  } else {
                                    _expandedCategoryId = cat.id;
                                    // Single-item palettes such as Charts open without
                                    // activating their creation tool.
                                    if (cat.items.length == 1 &&
                                        cat.id != 'charts') {
                                      ref
                                          .read(activeToolProvider.notifier)
                                          .setTool(cat.items.first.tool);
                                    }
                                  }
                                });
                              },
                              child: SizedBox(
                                key: ValueKey(
                                  'canvas-toolbar-category-target-${cat.id}',
                                ),
                                width: AppControlSize.minimumHitTarget,
                                height: AppControlSize.minimumHitTarget,
                                child: CompositedTransformTarget(
                                  link: _categoryLink(cat.id),
                                  child: Center(
                                    child: AnimatedScale(
                                      scale: isExpanded ? 1.08 : 1,
                                      duration: AppMotion.durationFor(
                                        context,
                                        AppMotion.settle,
                                      ),
                                      curve: AppMotion.settleCurve,
                                      child: AnimatedContainer(
                                        key: ValueKey(
                                          'canvas-toolbar-category-visual-${cat.id}',
                                        ),
                                        duration: AppMotion.durationFor(
                                          context,
                                          AppMotion.hover,
                                        ),
                                        curve: AppMotion.snappyCurve,
                                        width: AppControlSize.regular,
                                        height: AppControlSize.regular,
                                        decoration: BoxDecoration(
                                          color: isCategoryActive
                                              ? tokens.accent
                                              : isExpanded
                                              ? tokens.accentSoft
                                              : Colors.transparent,
                                          borderRadius: BorderRadius.circular(
                                            14,
                                          ),
                                          border: isCategoryActive
                                              ? Border.all(
                                                  color: tokens.accentForeground
                                                      .withValues(alpha: 0.16),
                                                  width: AppBorder.thin,
                                                )
                                              : isExpanded
                                              ? Border.all(
                                                  color: tokens.panelBorder,
                                                  width: AppBorder.thin,
                                                )
                                              : null,
                                        ),
                                        child: Stack(
                                          alignment: Alignment.center,
                                          children: [
                                            Icon(
                                              displayIcon,
                                              size: 19,
                                              color: isCategoryActive
                                                  ? tokens.accentForeground
                                                  : tokens.textMuted,
                                            ),
                                            if (cat.items.length > 1 ||
                                                cat.id == 'charts')
                                              Positioned(
                                                right: 2,
                                                bottom: 2,
                                                child: Icon(
                                                  Icons.arrow_right,
                                                  size: 10,
                                                  color: isCategoryActive
                                                      ? tokens.accentForeground
                                                            .withValues(
                                                              alpha: 0.72,
                                                            )
                                                      : tokens.textMuted,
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
                        );
                        return isExpanded
                            ? categoryButton
                            : Tooltip(
                                message: categoryTooltip,
                                preferBelow: false,
                                excludeFromSemantics: true,
                                child: categoryButton,
                              );
                      }),
                      if (showLauncherInDock)
                        Tooltip(
                          message: 'Tools & Search (+)',
                          preferBelow: false,
                          excludeFromSemantics: true,
                          child: Semantics(
                            button: true,
                            label: 'Tools & Search (+)',
                            child: Material(
                              color: Colors.transparent,
                              child: InkWell(
                                borderRadius: BorderRadius.circular(
                                  AppRadius.pill,
                                ),
                                onTap: () => _openToolLauncher(
                                  context,
                                  visibleCategoryIds: {
                                    for (final c in visibleCategories) c.id,
                                  },
                                ),
                                child: SizedBox(
                                  key: const ValueKey(
                                    'canvas-toolbar-launcher-button',
                                  ),
                                  width: AppControlSize.minimumHitTarget,
                                  height: AppControlSize.minimumHitTarget,
                                  child: Center(
                                    child: Container(
                                      width: AppControlSize.regular,
                                      height: AppControlSize.regular,
                                      decoration: BoxDecoration(
                                        color: tokens.accentSoft,
                                        borderRadius: BorderRadius.circular(
                                          AppRadius.pill,
                                        ),
                                        border: Border.all(
                                          color: tokens.panelBorder,
                                          width: AppBorder.thin,
                                        ),
                                      ),
                                      child: Icon(
                                        Icons.add,
                                        size: 19,
                                        color: tokens.text,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            // Tool panels emerge from their category button above the dock.
            Positioned(
              left: 0,
              top: 0,
              child: CompositedTransformFollower(
                link: _categoryLink(panelAnchorCategoryId),
                showWhenUnlinked: false,
                targetAnchor:
                    constraints.maxWidth >= 760 ||
                        !hasFlyoutCategory ||
                        centerCompactPalette
                    ? Alignment.topCenter
                    : compactPanelAlignsRight
                    ? Alignment.topRight
                    : Alignment.topLeft,
                followerAnchor:
                    constraints.maxWidth >= 760 ||
                        !hasFlyoutCategory ||
                        centerCompactPalette
                    ? Alignment.bottomCenter
                    : compactPanelAlignsRight
                    ? Alignment.bottomRight
                    : Alignment.bottomLeft,
                offset: Offset(compactPaletteHorizontalOffset, -AppSpacing.xs),
                child: LayoutBuilder(
                  builder: (context, panelConstraints) {
                    final panels = Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Category flyout panel.
                        if (flyoutCategory != null)
                          AppFloatingBar(
                            elevated: true,
                            padding: const EdgeInsets.all(
                              AppSpacing.xs + AppSpacing.xxs,
                            ),
                            child: ConstrainedBox(
                              constraints: BoxConstraints(
                                maxHeight: flyoutContentHeight,
                              ),
                              child: SingleChildScrollView(
                                key: const ValueKey(
                                  'canvas-toolbar-flyout-scroll',
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal:
                                            AppSpacing.xs + AppSpacing.xxs,
                                        vertical: AppSpacing.xs,
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            flyoutCategory.title.toUpperCase(),
                                            style: Theme.of(context)
                                                .textTheme
                                                .labelSmall!
                                                .copyWith(
                                                  color: tokens.textMuted,
                                                  fontWeight: FontWeight.w600,
                                                  letterSpacing: AppTypography
                                                      .overlineTracking,
                                                ),
                                          ),
                                          const SizedBox(width: AppSpacing.lg),
                                          if (flyoutCategory.id == 'more' &&
                                              !showLauncherInDock) ...[
                                            UiIconButton(
                                              key: const ValueKey(
                                                'canvas-toolbar-launcher-button',
                                              ),
                                              tooltip: 'Tools & Search (+)',
                                              icon: Icons.add,
                                              onPressed: () =>
                                                  _openToolLauncher(
                                                    context,
                                                    visibleCategoryIds: {
                                                      for (final c
                                                          in visibleCategories)
                                                        c.id,
                                                    },
                                                  ),
                                              variant: UiButtonVariant.ghost,
                                              size: UiButtonSize.sm,
                                            ),
                                            const SizedBox(
                                              width: AppSpacing.xxs,
                                            ),
                                          ],
                                          UiIconButton(
                                            tooltip:
                                                'Close ${flyoutCategory.title} tools',
                                            icon: Icons.close,
                                            onPressed: () => setState(
                                              () => _expandedCategoryId = null,
                                            ),
                                            variant: UiButtonVariant.ghost,
                                            size: UiButtonSize.sm,
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: AppSpacing.xs),
                                    ...flyoutCategory.items.indexed.expand((
                                      entry,
                                    ) {
                                      final index = entry.$1;
                                      final item = entry.$2;
                                      final previousSectionTitle = index == 0
                                          ? null
                                          : flyoutCategory
                                                .items[index - 1]
                                                .sectionTitle;
                                      final isItemActive =
                                          activeTool == item.tool;
                                      void activateTool() {
                                        ref
                                            .read(activeToolProvider.notifier)
                                            .setTool(item.tool);
                                        if (item.tool ==
                                                CanvasTool.diagramShape ||
                                            item.tool == CanvasTool.chart) {
                                          return;
                                        }
                                        setState(() {
                                          _expandedCategoryId = null;
                                        });
                                        if (item.tool == CanvasTool.model3d) {
                                          widget.onModel3dPressed?.call();
                                        }
                                      }

                                      final itemRow = Padding(
                                        padding: flyoutCategory.id == 'diagrams'
                                            ? EdgeInsets.zero
                                            : const EdgeInsets.symmetric(
                                                vertical: 1.5,
                                              ),
                                        child: Semantics(
                                          label: item.label,
                                          button: true,
                                          key: ValueKey(
                                            'canvas-toolbar-tool-${item.tool.name}',
                                          ),
                                          selected: isItemActive,
                                          child: Material(
                                            color: Colors.transparent,
                                            child: InkWell(
                                              borderRadius:
                                                  BorderRadius.circular(
                                                    tokens.controlRadius,
                                                  ),
                                              onTap: activateTool,
                                              child: ExcludeSemantics(
                                                child: ConstrainedBox(
                                                  constraints:
                                                      const BoxConstraints(
                                                        minHeight: AppControlSize
                                                            .minimumHitTarget,
                                                      ),
                                                  child: Container(
                                                    alignment:
                                                        Alignment.centerLeft,
                                                    padding:
                                                        const EdgeInsets.symmetric(
                                                          horizontal:
                                                              AppSpacing.sm,
                                                          vertical:
                                                              AppSpacing.xs +
                                                              AppSpacing.xxs,
                                                        ),
                                                    decoration: BoxDecoration(
                                                      color: isItemActive
                                                          ? tokens.accentSoft
                                                          : Colors.transparent,
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                            tokens
                                                                .controlRadius,
                                                          ),
                                                      border: isItemActive
                                                          ? Border.all(
                                                              color: tokens
                                                                  .panelBorder,
                                                              width: AppBorder
                                                                  .thin,
                                                            )
                                                          : null,
                                                    ),
                                                    child: Row(
                                                      mainAxisSize:
                                                          MainAxisSize.min,
                                                      children: [
                                                        Icon(
                                                          item.icon,
                                                          size: 16,
                                                          color: isItemActive
                                                              ? tokens.text
                                                              : tokens
                                                                    .textMuted,
                                                        ),
                                                        const SizedBox(
                                                          width: AppSpacing.sm,
                                                        ),
                                                        Text(
                                                          item.label,
                                                          style: Theme.of(context)
                                                              .textTheme
                                                              .labelMedium!
                                                              .copyWith(
                                                                color:
                                                                    isItemActive
                                                                    ? tokens
                                                                          .text
                                                                    : tokens
                                                                          .textMuted,
                                                                fontWeight:
                                                                    isItemActive
                                                                    ? FontWeight
                                                                          .w600
                                                                    : FontWeight
                                                                          .w400,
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
                                      );
                                      final sectionTitle = item.sectionTitle;
                                      return [
                                        if (sectionTitle != null &&
                                            sectionTitle !=
                                                previousSectionTitle)
                                          Padding(
                                            padding: const EdgeInsets.only(
                                              left: AppSpacing.sm,
                                              top: AppSpacing.xs,
                                              bottom: AppSpacing.xxs,
                                            ),
                                            child: Text(
                                              sectionTitle.toUpperCase(),
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .labelSmall!
                                                  .copyWith(
                                                    color: tokens.textMuted,
                                                    fontWeight: FontWeight.w600,
                                                    letterSpacing: AppTypography
                                                        .overlineTracking,
                                                  ),
                                            ),
                                          ),
                                        itemRow,
                                        if (flyoutCategory.id == 'diagrams' &&
                                            item.tool ==
                                                CanvasTool.diagramShape) ...[
                                          const SizedBox(height: AppSpacing.xs),
                                          DiagramShapePalette(
                                            maxHeight: diagramPaletteHeight,
                                            showHeader: false,
                                            onClose: () => setState(
                                              () => _expandedCategoryId = null,
                                            ),
                                          ),
                                          const SizedBox(height: AppSpacing.xs),
                                        ] else if (flyoutCategory.id ==
                                                'diagrams' &&
                                            index <
                                                flyoutCategory.items.length - 1)
                                          const SizedBox(
                                            height: AppSpacing.xxs,
                                          ),
                                      ];
                                    }),
                                    if (flyoutCategory.id == 'charts') ...[
                                      const SizedBox(height: AppSpacing.sm),
                                      ChartPalette(
                                        onClose: () => setState(
                                          () => _expandedCategoryId = null,
                                        ),
                                      ),
                                    ],
                                    if (flyoutCategory.id == 'text' &&
                                        widget.onBulkStickyPressed != null) ...[
                                      const SizedBox(height: AppSpacing.xs),
                                      Semantics(
                                        label: 'Bulk Create Stickies',
                                        button: true,
                                        key: const ValueKey(
                                          'canvas-toolbar-bulk-sticky',
                                        ),
                                        child: Material(
                                          color: Colors.transparent,
                                          child: InkWell(
                                            borderRadius: BorderRadius.circular(
                                              tokens.controlRadius,
                                            ),
                                            onTap: () {
                                              setState(() {
                                                _expandedCategoryId = null;
                                              });
                                              widget.onBulkStickyPressed!();
                                            },
                                            child: ExcludeSemantics(
                                              child: ConstrainedBox(
                                                constraints:
                                                    const BoxConstraints(
                                                      minHeight: AppControlSize
                                                          .minimumHitTarget,
                                                    ),
                                                child: Container(
                                                  alignment:
                                                      Alignment.centerLeft,
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal:
                                                            AppSpacing.sm,
                                                        vertical:
                                                            AppSpacing.xs +
                                                            AppSpacing.xxs,
                                                      ),
                                                  child: Row(
                                                    mainAxisSize:
                                                        MainAxisSize.min,
                                                    children: [
                                                      Icon(
                                                        Icons
                                                            .library_add_outlined,
                                                        size: 16,
                                                        color: tokens.textMuted,
                                                      ),
                                                      const SizedBox(
                                                        width: AppSpacing.sm,
                                                      ),
                                                      Text(
                                                        'Bulk Create Stickies',
                                                        style: Theme.of(context)
                                                            .textTheme
                                                            .labelMedium!
                                                            .copyWith(
                                                              color: tokens
                                                                  .textMuted,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w400,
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
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          ),
                        // Contextual brush settings panel.
                        if (showBrushPanel)
                          UiSurface(
                            padding: const EdgeInsets.all(AppSpacing.sm),
                            color: tokens.panelElevated.withValues(alpha: 0.94),
                            borderRadius: BorderRadius.circular(
                              tokens.controlRadius,
                            ),
                            child: ConstrainedBox(
                              constraints: BoxConstraints(
                                maxHeight: brushContentHeight,
                              ),
                              child: SingleChildScrollView(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'BRUSH PRESET',
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall!
                                          .copyWith(
                                            color: tokens.textMuted,
                                            fontWeight: FontWeight.w600,
                                            letterSpacing:
                                                AppTypography.overlineTracking,
                                          ),
                                    ),
                                    const SizedBox(
                                      height: AppSpacing.xs + AppSpacing.xxs,
                                    ),
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: BrushType.values.map((b) {
                                        final isSel =
                                            brushConfig.brushType == b;
                                        final isEraser = b == BrushType.eraser;
                                        return Padding(
                                          padding: const EdgeInsets.only(
                                            right: AppSpacing.xs,
                                          ),
                                          child: Semantics(
                                            button: true,
                                            label: 'Brush type ${b.name}',
                                            selected: isSel,
                                            child: Material(
                                              color: Colors.transparent,
                                              child: InkWell(
                                                borderRadius:
                                                    BorderRadius.circular(
                                                      tokens.controlRadius,
                                                    ),
                                                onTap: () => ref
                                                    .read(
                                                      activeBrushConfigProvider
                                                          .notifier,
                                                    )
                                                    .setBrushType(b),
                                                child: ConstrainedBox(
                                                  constraints:
                                                      const BoxConstraints(
                                                        minWidth: AppControlSize
                                                            .minimumHitTarget,
                                                        minHeight: AppControlSize
                                                            .minimumHitTarget,
                                                      ),
                                                  child: Center(
                                                    child: Container(
                                                      padding:
                                                          const EdgeInsets.symmetric(
                                                            horizontal:
                                                                AppSpacing.xs +
                                                                AppSpacing.xxs,
                                                            vertical: 3,
                                                          ),
                                                      decoration: BoxDecoration(
                                                        color: isSel
                                                            ? (isEraser
                                                                  ? tokens
                                                                        .danger
                                                                  : tokens
                                                                        .accent)
                                                            : tokens
                                                                  .panelElevated,
                                                        borderRadius:
                                                            BorderRadius.circular(
                                                              tokens
                                                                  .controlRadius,
                                                            ),
                                                        border: Border.all(
                                                          color: isSel
                                                              ? (isEraser
                                                                    ? tokens
                                                                          .danger
                                                                    : tokens
                                                                          .accent)
                                                              : tokens
                                                                    .panelBorder,
                                                          width: AppBorder.thin,
                                                        ),
                                                      ),
                                                      child: Text(
                                                        b.name.toUpperCase(),
                                                        style: Theme.of(context)
                                                            .textTheme
                                                            .labelSmall!
                                                            .copyWith(
                                                              color: isSel
                                                                  ? tokens
                                                                        .accentForeground
                                                                  : tokens
                                                                        .textMuted,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w600,
                                                            ),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        );
                                      }).toList(),
                                    ),
                                    const SizedBox(height: AppSpacing.sm),
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          'Color: ',
                                          style: Theme.of(context)
                                              .textTheme
                                              .labelSmall!
                                              .copyWith(
                                                color: tokens.textMuted,
                                              ),
                                        ),
                                        UiButton(
                                          semanticsLabel: 'Pick brush color',
                                          onPressed:
                                              brushConfig.brushType ==
                                                  BrushType.eraser
                                              ? null
                                              : () {
                                                  showUiDialog<void>(
                                                    context: context,
                                                    builder: (dialogContext) =>
                                                        ColorPickerDialog(
                                                          dialogContext:
                                                              dialogContext,
                                                          dialogLabel:
                                                              'Pick brush color',
                                                          title: 'Brush Color',
                                                          currentColor:
                                                              brushConfig.color,
                                                          onColorChanged:
                                                              (color) => ref
                                                                  .read(
                                                                    activeBrushConfigProvider
                                                                        .notifier,
                                                                  )
                                                                  .setColor(
                                                                    color,
                                                                  ),
                                                        ),
                                                  );
                                                },
                                          variant: UiButtonVariant.outline,
                                          size: UiButtonSize.sm,
                                          prefix: DecoratedBox(
                                            decoration: BoxDecoration(
                                              color: brushConfig.color,
                                              borderRadius:
                                                  BorderRadius.circular(
                                                    AppRadius.control,
                                                  ),
                                              border: Border.all(
                                                color: tokens.panelBorder,
                                                width: AppBorder.thin,
                                              ),
                                            ),
                                            child: const SizedBox(
                                              width: 16,
                                              height: 16,
                                            ),
                                          ),
                                          child: Text(
                                            colorToHex(
                                              brushConfig.color,
                                              includeHashSign: true,
                                              enableAlpha: true,
                                            ),
                                            style: AppTypography.mono(
                                              context,
                                              color: tokens.text,
                                              fontSize:
                                                  AppTypography.metadataSize,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: AppSpacing.sm),
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          'Width: ',
                                          style: Theme.of(context)
                                              .textTheme
                                              .labelSmall!
                                              .copyWith(
                                                color: tokens.textMuted,
                                              ),
                                        ),
                                        ...[2.0, 4.0, 8.0, 16.0, 24.0].map((w) {
                                          final isW =
                                              brushConfig.strokeWidth == w;
                                          return Padding(
                                            padding: const EdgeInsets.only(
                                              right: AppSpacing.xs,
                                            ),
                                            child: Semantics(
                                              button: true,
                                              label: 'Brush width ${w.toInt()}',
                                              selected: isW,
                                              child: Material(
                                                color: Colors.transparent,
                                                child: InkWell(
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                        tokens.controlRadius,
                                                      ),
                                                  onTap: () => ref
                                                      .read(
                                                        activeBrushConfigProvider
                                                            .notifier,
                                                      )
                                                      .setStrokeWidth(w),
                                                  child: SizedBox(
                                                    key: ValueKey(
                                                      'canvas-brush-width-target-${w.toInt()}',
                                                    ),
                                                    width: AppControlSize
                                                        .minimumHitTarget,
                                                    height: AppControlSize
                                                        .minimumHitTarget,
                                                    child: Center(
                                                      child: Container(
                                                        width: 26,
                                                        height: 20,
                                                        alignment:
                                                            Alignment.center,
                                                        decoration: BoxDecoration(
                                                          color: isW
                                                              ? tokens.accent
                                                              : tokens
                                                                    .panelElevated,
                                                          borderRadius:
                                                              BorderRadius.circular(
                                                                tokens
                                                                    .controlRadius,
                                                              ),
                                                        ),
                                                        child: Text(
                                                          '${w.toInt()}',
                                                          style: Theme.of(context)
                                                              .textTheme
                                                              .labelSmall!
                                                              .copyWith(
                                                                color: isW
                                                                    ? tokens
                                                                          .accentForeground
                                                                    : tokens
                                                                          .textMuted,
                                                              ),
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          );
                                        }),
                                        const SizedBox(width: AppSpacing.xs),
                                        _BrushWidthField(
                                          value: brushConfig.strokeWidth,
                                          onChanged: (width) => ref
                                              .read(
                                                activeBrushConfigProvider
                                                    .notifier,
                                              )
                                              .setStrokeWidth(width),
                                        ),
                                        if (brushConfig.brushType ==
                                            BrushType.eraser) ...[
                                          const SizedBox(width: AppSpacing.sm),
                                          Semantics(
                                            button: true,
                                            label: 'Eraser mode',
                                            value:
                                                brushConfig.eraserMode ==
                                                    EraserMode.stroke
                                                ? 'Stroke'
                                                : 'Partial',
                                            child: Material(
                                              color: Colors.transparent,
                                              child: InkWell(
                                                borderRadius:
                                                    BorderRadius.circular(
                                                      tokens.controlRadius,
                                                    ),
                                                onTap: () {
                                                  final nextMode =
                                                      brushConfig.eraserMode ==
                                                          EraserMode.stroke
                                                      ? EraserMode.segment
                                                      : EraserMode.stroke;
                                                  ref
                                                      .read(
                                                        activeBrushConfigProvider
                                                            .notifier,
                                                      )
                                                      .setEraserMode(nextMode);
                                                },
                                                child: ConstrainedBox(
                                                  constraints:
                                                      const BoxConstraints(
                                                        minHeight: AppControlSize
                                                            .minimumHitTarget,
                                                      ),
                                                  child: Center(
                                                    child: Container(
                                                      padding:
                                                          const EdgeInsets.symmetric(
                                                            horizontal:
                                                                AppSpacing.xs +
                                                                AppSpacing.xxs,
                                                            vertical:
                                                                AppSpacing.xxs,
                                                          ),
                                                      decoration: BoxDecoration(
                                                        color: tokens.panel,
                                                        borderRadius:
                                                            BorderRadius.circular(
                                                              tokens
                                                                  .controlRadius,
                                                            ),
                                                        border: Border.all(
                                                          color: tokens
                                                              .panelBorder,
                                                          width: AppBorder.thin,
                                                        ),
                                                      ),
                                                      child: Text(
                                                        brushConfig.eraserMode ==
                                                                EraserMode
                                                                    .stroke
                                                            ? 'MODE: STROKE'
                                                            : 'MODE: PARTIAL',
                                                        style: Theme.of(context)
                                                            .textTheme
                                                            .labelSmall!
                                                            .copyWith(
                                                              color:
                                                                  tokens.danger,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .bold,
                                                            ),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ] else ...[
                                          const SizedBox(width: AppSpacing.sm),
                                          Semantics(
                                            button: true,
                                            label: 'Smooth curves',
                                            toggled: brushConfig.smoothCurves,
                                            child: Material(
                                              color: Colors.transparent,
                                              child: InkWell(
                                                borderRadius:
                                                    BorderRadius.circular(
                                                      tokens.controlRadius,
                                                    ),
                                                onTap: () => ref
                                                    .read(
                                                      activeBrushConfigProvider
                                                          .notifier,
                                                    )
                                                    .setSmoothCurves(
                                                      !brushConfig.smoothCurves,
                                                    ),
                                                child: ConstrainedBox(
                                                  constraints:
                                                      const BoxConstraints(
                                                        minHeight: AppControlSize
                                                            .minimumHitTarget,
                                                      ),
                                                  child: Center(
                                                    child: Container(
                                                      padding:
                                                          const EdgeInsets.symmetric(
                                                            horizontal:
                                                                AppSpacing.xs +
                                                                AppSpacing.xxs,
                                                            vertical:
                                                                AppSpacing.xxs,
                                                          ),
                                                      decoration: BoxDecoration(
                                                        color:
                                                            brushConfig
                                                                .smoothCurves
                                                            ? tokens.accent
                                                                  .withValues(
                                                                    alpha: 0.2,
                                                                  )
                                                            : tokens
                                                                  .panelElevated,
                                                        borderRadius:
                                                            BorderRadius.circular(
                                                              tokens
                                                                  .controlRadius,
                                                            ),
                                                        border: Border.all(
                                                          color:
                                                              brushConfig
                                                                  .smoothCurves
                                                              ? tokens.accent
                                                              : tokens
                                                                    .panelBorder,
                                                          width: AppBorder.thin,
                                                        ),
                                                      ),
                                                      child: Text(
                                                        brushConfig.smoothCurves
                                                            ? 'SMOOTH: ON'
                                                            : 'SMOOTH: OFF',
                                                        style: Theme.of(context)
                                                            .textTheme
                                                            .labelSmall!
                                                            .copyWith(
                                                              color:
                                                                  brushConfig
                                                                      .smoothCurves
                                                                  ? tokens
                                                                        .accent
                                                                  : tokens
                                                                        .textMuted,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .bold,
                                                            ),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                    );

                    final panelContent = hasFlyoutCategory || showBrushPanel
                        ? KeyedSubtree(key: panelKey, child: panels)
                        : const SizedBox.shrink(
                            key: ValueKey('canvas-toolbar-flyout-empty'),
                          );
                    final animatedPanels = AnimatedSwitcher(
                      duration: AppMotion.durationFor(
                        context,
                        AppMotion.settle,
                      ),
                      reverseDuration: AppMotion.durationFor(
                        context,
                        AppMotion.settle,
                      ),
                      switchInCurve: AppMotion.settleCurve,
                      switchOutCurve: AppMotion.easeInCurve,
                      layoutBuilder: (currentChild, previousChildren) => Stack(
                        alignment: Alignment.bottomCenter,
                        clipBehavior: Clip.none,
                        children: [...previousChildren, ?currentChild],
                      ),
                      transitionBuilder: (child, animation) {
                        final scale = Tween<double>(
                          begin: 0.94,
                          end: 1,
                        ).animate(animation);
                        final slide = Tween<Offset>(
                          begin: const Offset(0, 0.06),
                          end: Offset.zero,
                        ).animate(animation);
                        return FadeTransition(
                          opacity: animation,
                          child: SlideTransition(
                            position: slide,
                            child: ScaleTransition(
                              scale: scale,
                              alignment: Alignment.bottomCenter,
                              child: child,
                            ),
                          ),
                        );
                      },
                      child: panelContent,
                    );

                    if (panelConstraints.maxWidth < 760) {
                      final maxPanelWidth = math.max(
                        0.0,
                        panelConstraints.maxWidth - (AppSpacing.md * 2),
                      );
                      if (showBrushPanel) {
                        return SizedBox(
                          width: maxPanelWidth,
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            hitTestBehavior: HitTestBehavior.deferToChild,
                            child: animatedPanels,
                          ),
                        );
                      }
                      return ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: maxPanelWidth),
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          hitTestBehavior: HitTestBehavior.deferToChild,
                          child: animatedPanels,
                        ),
                      );
                    }
                    return animatedPanels;
                  },
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
