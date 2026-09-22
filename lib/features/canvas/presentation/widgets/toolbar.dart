import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/forui_primitives.dart';
import 'package:varian/domain/models/drawing_payload.dart';
import 'package:varian/features/canvas/state/tool_provider.dart';

class ToolItem {
  final CanvasTool tool;
  final IconData icon;
  final String label;

  const ToolItem(this.tool, this.icon, this.label);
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

class CanvasToolbar extends ConsumerStatefulWidget {
  final bool aiActive;
  final VoidCallback? onAiPressed;
  final VoidCallback? onModel3dPressed;

  const CanvasToolbar({
    super.key,
    this.aiActive = false,
    this.onAiPressed,
    this.onModel3dPressed,
  });

  @override
  ConsumerState<CanvasToolbar> createState() => _CanvasToolbarState();
}

class _CanvasToolbarState extends ConsumerState<CanvasToolbar> {
  String? _expandedCategoryId;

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
      id: 'ai',
      title: 'AI Creative',
      defaultIcon: Icons.auto_awesome_outlined,
      items: [
        ToolItem(CanvasTool.select, Icons.auto_awesome, 'AI Creative Engine'),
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
        ToolItem(CanvasTool.document, Icons.description_outlined, 'Document'),
        ToolItem(
          CanvasTool.colorSwatch,
          Icons.palette_outlined,
          'Color Swatch',
        ),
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
      ],
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final activeTool = ref.watch(activeToolProvider);
    final brushConfig = ref.watch(activeBrushConfigProvider);
    final tokens = context.theme.appTokens;

    final expandedCategory = _categories
        .where((c) => c.id == _expandedCategoryId)
        .firstOrNull;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // 1. Compact Main Folder Sidebar (Only 7 slots)
        UiSurface(
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
          color: tokens.panelElevated.withValues(alpha: 0.96),
          borderRadius: BorderRadius.circular(tokens.controlRadius),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: _categories.map((cat) {
              final activeToolInCategory = cat.id == 'ai'
                  ? null
                  : cat.items.where((it) => it.tool == activeTool).firstOrNull;
              final isCategoryActive = cat.id == 'ai'
                  ? widget.aiActive
                  : activeToolInCategory != null;
              final isExpanded = _expandedCategoryId == cat.id;

              // Display active item icon if selected, otherwise category default icon
              final displayIcon = activeToolInCategory?.icon ?? cat.defaultIcon;

              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 2.0),
                child: Tooltip(
                  message: '${cat.title} (Click to open)',
                  preferBelow: false,
                  child: GestureDetector(
                    onTap: () {
                      if (cat.id == 'ai') {
                        setState(() => _expandedCategoryId = null);
                        widget.onAiPressed?.call();
                        return;
                      }
                      setState(() {
                        if (_expandedCategoryId == cat.id) {
                          _expandedCategoryId = null;
                        } else {
                          _expandedCategoryId = cat.id;
                          // If category has only 1 item (e.g. comment), activate directly
                          if (cat.items.length == 1) {
                            ref
                                .read(activeToolProvider.notifier)
                                .setTool(cat.items.first.tool);
                          }
                        }
                      });
                    },
                    child: Semantics(
                      button: true,
                      label: '${cat.title} tools',
                      child: Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: isCategoryActive
                              ? tokens.accent
                              : isExpanded
                              ? tokens.accentSoft
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(4),
                          border: isCategoryActive
                              ? Border.all(
                                  color: tokens.accentForeground.withValues(
                                    alpha: 0.2,
                                  ),
                                  width: 1,
                                )
                              : isExpanded
                              ? Border.all(color: tokens.panelBorder)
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
                            if (cat.items.length > 1)
                              Positioned(
                                right: 2,
                                bottom: 2,
                                child: Icon(
                                  Icons.arrow_right,
                                  size: 10,
                                  color: isCategoryActive
                                      ? tokens.accentForeground.withValues(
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
              );
            }).toList(),
          ),
        ),

        // 2. Flyout Sub-menu Drawer Panel
        if (expandedCategory != null && expandedCategory.items.length > 1) ...[
          const SizedBox(width: 8),
          UiSurface(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
            color: tokens.panelElevated.withValues(alpha: 0.96),
            borderRadius: BorderRadius.circular(tokens.controlRadius),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 4,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        expandedCategory.title.toUpperCase(),
                        style: TextStyle(
                          color: tokens.textMuted,
                          fontSize: 9,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 1.1,
                        ),
                      ),
                      const SizedBox(width: 16),
                      UiIconButton(
                        tooltip: 'Close ${expandedCategory.title} tools',
                        icon: Icons.close,
                        onPressed: () =>
                            setState(() => _expandedCategoryId = null),
                        variant: FButtonVariant.ghost,
                        size: FButtonSizeVariant.sm,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                ...expandedCategory.items.map((item) {
                  final isItemActive = activeTool == item.tool;
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 1.5),
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        ref
                            .read(activeToolProvider.notifier)
                            .setTool(item.tool);
                        setState(() {
                          _expandedCategoryId = null;
                        });
                        if (item.tool == CanvasTool.model3d) {
                          widget.onModel3dPressed?.call();
                        }
                      },
                      child: Semantics(
                        button: true,
                        label: item.label,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: isItemActive
                                ? tokens.accent.withValues(alpha: 0.2)
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(4),
                            border: isItemActive
                                ? Border.all(
                                    color: tokens.accent.withValues(alpha: 0.5),
                                  )
                                : null,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                item.icon,
                                size: 16,
                                color: isItemActive
                                    ? tokens.accent
                                    : tokens.textMuted,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                item.label,
                                style: TextStyle(
                                  color: isItemActive
                                      ? tokens.text
                                      : tokens.textMuted,
                                  fontSize: 12,
                                  fontWeight: isItemActive
                                      ? FontWeight.bold
                                      : FontWeight.normal,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              ],
            ),
          ),
        ],

        // 3. Contextual Brush Preset Panel
        if (activeTool == CanvasTool.brush) ...[
          const SizedBox(width: 8),
          UiSurface(
            padding: const EdgeInsets.all(8),
            color: tokens.panelElevated.withValues(alpha: 0.96),
            borderRadius: BorderRadius.circular(tokens.controlRadius),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'BRUSH PRESET',
                  style: TextStyle(
                    color: tokens.textMuted,
                    fontSize: 9,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.1,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: BrushType.values.map((b) {
                    final isSel = brushConfig.brushType == b;
                    final isEraser = b == BrushType.eraser;
                    return Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => ref
                            .read(activeBrushConfigProvider.notifier)
                            .setBrushType(b),
                        child: Semantics(
                          button: true,
                          label: 'Brush type ${b.name}',
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: isSel
                                  ? (isEraser ? tokens.danger : tokens.accent)
                                  : tokens.panelElevated,
                              borderRadius: BorderRadius.circular(3),
                              border: Border.all(
                                color: isSel
                                    ? (isEraser ? tokens.danger : tokens.accent)
                                    : tokens.panelBorder,
                              ),
                            ),
                            child: Text(
                              b.name.toUpperCase(),
                              style: TextStyle(
                                color: isSel
                                    ? tokens.accentForeground
                                    : tokens.textMuted,
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Width: ',
                      style: TextStyle(color: tokens.textMuted, fontSize: 10),
                    ),
                    ...[2.0, 4.0, 8.0, 16.0, 24.0].map((w) {
                      final isW = brushConfig.strokeWidth == w;
                      return Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => ref
                              .read(activeBrushConfigProvider.notifier)
                              .setStrokeWidth(w),
                          child: Semantics(
                            button: true,
                            label: 'Brush width ${w.toInt()}',
                            child: Container(
                              width: 26,
                              height: 20,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: isW
                                    ? tokens.accent
                                    : tokens.panelElevated,
                                borderRadius: BorderRadius.circular(3),
                              ),
                              child: Text(
                                '${w.toInt()}',
                                style: TextStyle(
                                  color: isW
                                      ? tokens.accentForeground
                                      : tokens.textMuted,
                                  fontSize: 10,
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    }),
                    if (brushConfig.brushType == BrushType.eraser) ...[
                      const SizedBox(width: 8),
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          final nextMode =
                              brushConfig.eraserMode == EraserMode.stroke
                              ? EraserMode.segment
                              : EraserMode.stroke;
                          ref
                              .read(activeBrushConfigProvider.notifier)
                              .setEraserMode(nextMode);
                        },
                        child: Semantics(
                          button: true,
                          label: 'Eraser mode',
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: tokens.panel,
                              borderRadius: BorderRadius.circular(3),
                              border: Border.all(color: tokens.panelBorder),
                            ),
                            child: Text(
                              brushConfig.eraserMode == EraserMode.stroke
                                  ? 'MODE: STROKE'
                                  : 'MODE: PARTIAL',
                              style: TextStyle(
                                color: tokens.danger,
                                fontSize: 9,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ] else ...[
                      const SizedBox(width: 8),
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => ref
                            .read(activeBrushConfigProvider.notifier)
                            .setSmoothCurves(!brushConfig.smoothCurves),
                        child: Semantics(
                          button: true,
                          label: 'Smooth curves',
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: brushConfig.smoothCurves
                                  ? tokens.accent.withValues(alpha: 0.2)
                                  : tokens.panelElevated,
                              borderRadius: BorderRadius.circular(3),
                              border: Border.all(
                                color: brushConfig.smoothCurves
                                    ? tokens.accent
                                    : tokens.panelBorder,
                              ),
                            ),
                            child: Text(
                              brushConfig.smoothCurves
                                  ? 'SMOOTH: ON'
                                  : 'SMOOTH: OFF',
                              style: TextStyle(
                                color: brushConfig.smoothCurves
                                    ? tokens.accent
                                    : tokens.textMuted,
                                fontSize: 9,
                                fontWeight: FontWeight.bold,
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
        ],
      ],
    );
  }
}
