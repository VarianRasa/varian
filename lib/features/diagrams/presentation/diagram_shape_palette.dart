import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/responsive.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_wind_drag_preview.dart';
import 'package:varian/features/canvas/state/tool_provider.dart';
import 'package:varian/features/diagrams/domain/diagram_shape_catalog.dart';

class DiagramShapePalette extends ConsumerStatefulWidget {
  final VoidCallback? onClose;
  final double? maxHeight;
  final bool showHeader;

  const DiagramShapePalette({
    this.onClose,
    this.maxHeight,
    this.showHeader = true,
    super.key,
  });

  @override
  ConsumerState<DiagramShapePalette> createState() =>
      _DiagramShapePaletteState();
}

class _DiagramShapePaletteState extends ConsumerState<DiagramShapePalette> {
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _categoryScrollController = ScrollController();
  final ScrollController _shapeScrollController = ScrollController();
  String _query = '';
  DiagramShapeCategory? _category;

  @override
  void dispose() {
    _searchController.dispose();
    _categoryScrollController.dispose();
    _shapeScrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final paletteWidth =
        (MediaQuery.sizeOf(context).width -
                AppResponsive.pagePadding(context).horizontal -
                72)
            .clamp(0.0, AppCanvasPaletteSize.diagramFlyoutMaxWidth)
            .toDouble();
    final preferredHeight =
        widget.maxHeight ??
        AppResponsive.dialogHeight(
          context,
          preferred: AppCanvasPaletteSize.diagramFlyoutPreferredHeight,
        );
    final tokens = context.appTokens;
    final selected = ref.watch(activeDiagramShapeProvider);
    final entries = DiagramShapeCatalog.entries
        .where((entry) {
          final categoryMatches =
              _category == null || entry.category == _category;
          final query = _query.trim().toLowerCase();
          final queryMatches =
              query.isEmpty ||
              entry.name.toLowerCase().contains(query) ||
              entry.id.toLowerCase().contains(query);
          return categoryMatches && queryMatches;
        })
        .toList(growable: false);

    return LayoutBuilder(
      builder: (context, constraints) {
        final paletteHeight = constraints.hasBoundedHeight
            ? math.min(constraints.maxHeight, preferredHeight)
            : preferredHeight;
        return SizedBox(
          width: paletteWidth,
          height: paletteHeight,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.showHeader)
                Row(
                  children: [
                    const Expanded(
                      child: UiSectionHeader(title: 'DIAGRAM SHAPES'),
                    ),
                    Text(
                      '${entries.length} shapes',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: tokens.textMuted,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              if (widget.showHeader) const SizedBox(height: AppSpacing.xs),
              UiTextField(
                controller: _searchController,
                label: 'Search shapes',
                hint: 'Search by name or shape ID',
                prefix: const Icon(LucideIcons.search, size: 15),
                clearable: true,
                onChanged: (value) => setState(() => _query = value),
              ),
              const SizedBox(height: AppSpacing.sm),
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 32),
                child: ScrollConfiguration(
                  behavior: ScrollConfiguration.of(
                    context,
                  ).copyWith(scrollbars: false),
                  child: SingleChildScrollView(
                    controller: _categoryScrollController,
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _CategoryChip(
                          label: 'All',
                          selected: _category == null,
                          onPressed: () => setState(() => _category = null),
                        ),
                        for (final category in DiagramShapeCategory.values) ...[
                          const SizedBox(width: AppSpacing.xs),
                          _CategoryChip(
                            label: _categoryLabel(category),
                            selected: _category == category,
                            onPressed: () =>
                                setState(() => _category = category),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Expanded(
                child: entries.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.pageWide),
                          child: Text(
                            'No diagram shapes found.',
                            style: Theme.of(context).textTheme.bodyMedium!
                                .copyWith(color: tokens.textMuted),
                          ),
                        ),
                      )
                    : LayoutBuilder(
                        builder: (context, gridConstraints) {
                          const itemSpacing = AppSpacing.sm;
                          const scrollbarGutter = AppSpacing.sm;
                          const maxTileWidth =
                              AppCanvasPaletteSize.diagramShapeTileMaxWidth;
                          final usableWidth = math.max(
                            0.0,
                            gridConstraints.maxWidth - scrollbarGutter,
                          );
                          final columnCount =
                              ((usableWidth + itemSpacing) /
                                      (maxTileWidth + itemSpacing))
                                  .ceil()
                                  .clamp(1, 4);
                          final tileWidth =
                              (usableWidth - itemSpacing * (columnCount - 1)) /
                              columnCount;

                          return ScrollConfiguration(
                            behavior: ScrollConfiguration.of(
                              context,
                            ).copyWith(scrollbars: false),
                            child: Scrollbar(
                              controller: _shapeScrollController,
                              thumbVisibility: true,
                              thickness: 3,
                              radius: const Radius.circular(
                                AppRadius.scrollbarThumb,
                              ),
                              child: SingleChildScrollView(
                                controller: _shapeScrollController,
                                padding: const EdgeInsets.only(
                                  right: scrollbarGutter,
                                  bottom: AppSpacing.xs,
                                ),
                                child: Wrap(
                                  spacing: itemSpacing,
                                  runSpacing: AppSpacing.sm,
                                  children: [
                                    for (final entry in entries)
                                      _ShapeButton(
                                        entry: entry,
                                        selected: selected.id == entry.id,
                                        width: tileWidth,
                                        onPressed: () {
                                          ref
                                                  .read(
                                                    activeDiagramShapeProvider
                                                        .notifier,
                                                  )
                                                  .state =
                                              entry;
                                          ref
                                              .read(activeToolProvider.notifier)
                                              .setTool(CanvasTool.diagramShape);
                                          widget.onClose?.call();
                                        },
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }

  String _categoryLabel(DiagramShapeCategory category) => switch (category) {
    DiagramShapeCategory.basic => 'Basic',
    DiagramShapeCategory.flowchart => 'Flowchart',
    DiagramShapeCategory.uml => 'UML',
    DiagramShapeCategory.bpmn => 'BPMN',
    DiagramShapeCategory.network => 'Network',
    DiagramShapeCategory.database => 'Data',
    DiagramShapeCategory.people => 'People',
    DiagramShapeCategory.container => 'Containers',
    DiagramShapeCategory.notes => 'Notes',
    DiagramShapeCategory.arrows => 'Arrows',
  };
}

class _ShapeButton extends StatelessWidget {
  final DiagramShapeDefinition entry;
  final bool selected;
  final double width;
  final VoidCallback onPressed;

  const _ShapeButton({
    required this.entry,
    required this.selected,
    required this.width,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final button = UiFollowerSafeTooltip(
      message: entry.name,
      child: Semantics(
        selected: selected,
        child: SizedBox(
          width: width,
          child: UiButton(
            onPressed: onPressed,
            semanticsLabel: entry.name,
            selected: selected,
            size: UiButtonSize.sm,
            mainAxisSize: MainAxisSize.max,
            variant: selected
                ? UiButtonVariant.primary
                : UiButtonVariant.outline,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight:
                    (AppCanvasPaletteSize.diagramShapeItemHeight - 6.0) +
                    ((MediaQuery.textScalerOf(
                              context,
                            ).scale(1).clamp(1.0, 2.0) -
                            1.0) *
                        24.0),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CustomPaint(
                    size: const Size(44, 22),
                    painter: _ShapePreviewPainter(entry, tokens, selected),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    entry.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: selected ? tokens.accentForeground : tokens.text,
                      fontSize: AppTypography.metadataSize,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                      height: 1.15,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    return Draggable<DiagramShapeDefinition>(
      data: entry,
      dragAnchorStrategy: pointerDragAnchorStrategy,
      maxSimultaneousDrags: 1,
      feedback: CanvasWindDragPreview(
        offset: const Offset(-48, -28),
        child: SizedBox(
          width: 96,
          height: 60,
          child: Center(
            child: CustomPaint(
              size: const Size(84, 52),
              painter: _ShapePreviewPainter(entry, tokens, true),
            ),
          ),
        ),
      ),
      childWhenDragging: Opacity(opacity: 0.45, child: button),
      child: button,
    );
  }
}

class _CategoryChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onPressed;

  const _CategoryChip({
    required this.label,
    required this.selected,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      child: UiButton(
        onPressed: onPressed,
        semanticsLabel: label,
        size: UiButtonSize.xs,
        variant: selected ? UiButtonVariant.primary : UiButtonVariant.outline,
        child: Text(label),
      ),
    );
  }
}

class _ShapePreviewPainter extends CustomPainter {
  final DiagramShapeDefinition entry;
  final AppTokens tokens;
  final bool selected;

  const _ShapePreviewPainter(this.entry, this.tokens, this.selected);

  @override
  void paint(Canvas canvas, Size size) {
    final path = entry.buildPath(size);
    final fill = Paint()
      ..color = selected
          ? tokens.accentForeground.withValues(alpha: 0.14)
          : tokens.accentSoft
      ..style = PaintingStyle.fill;
    final stroke = Paint()
      ..color = selected ? tokens.accentForeground : tokens.text
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.35
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(path, fill);
    canvas.drawPath(path, stroke);
  }

  @override
  bool shouldRepaint(covariant _ShapePreviewPainter oldDelegate) =>
      oldDelegate.entry.id != entry.id ||
      oldDelegate.selected != selected ||
      oldDelegate.tokens.accentSoft != tokens.accentSoft ||
      oldDelegate.tokens.text != tokens.text ||
      oldDelegate.tokens.accentForeground != tokens.accentForeground;
}
