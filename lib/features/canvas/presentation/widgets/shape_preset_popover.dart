import 'package:flutter/material.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;

import '../../../../app/theme.dart';
import '../../../../app/widgets/ui_primitives.dart';
import '../../../../domain/models/node.dart';
import '../../../../domain/models/node_payload.dart';
import '../../../diagrams/domain/diagram_shape_catalog.dart';

/// Resolves the canonical [DiagramShapeDefinition] for any shape [CanvasNode].
DiagramShapeDefinition resolveShapeDefinitionForNode(CanvasNode node) {
  final payload = node.payload;
  final shapeId = payload is ShapePayload ? payload.diagramShapeId : null;
  if (shapeId != null && shapeId.isNotEmpty) {
    return DiagramShapeCatalog.resolve(shapeId);
  }
  return switch (node.type) {
    NodeType.ellipse => DiagramShapeCatalog.resolve('ellipse'),
    NodeType.diamond => DiagramShapeCatalog.resolve('rhombus'),
    NodeType.cylinder => DiagramShapeCatalog.resolve('cylinder'),
    NodeType.parallelogram => DiagramShapeCatalog.resolve('parallelogram'),
    _ => DiagramShapeCatalog.resolve('rectangle'),
  };
}

/// Morphs a shape [CanvasNode] into [target] in-place while preserving label,
/// visual styling, transform, and any connected edges on [node.id].
CanvasNode morphShapeNode(CanvasNode node, DiagramShapeDefinition target) {
  final payload = node.payload;
  if (payload is! ShapePayload) return node;

  final nextType = switch (target.nodeKind) {
    DiagramShapeNodeKind.ellipse => NodeType.ellipse,
    DiagramShapeNodeKind.diamond => NodeType.diamond,
    DiagramShapeNodeKind.cylinder => NodeType.cylinder,
    DiagramShapeNodeKind.parallelogram => NodeType.parallelogram,
    DiagramShapeNodeKind.rectangle => NodeType.rectangle,
  };

  final nextCornerRadius = target.supportsCornerRadius
      ? (payload.cornerRadius > 0
            ? payload.cornerRadius
            : target.defaultCornerRadius)
      : payload.cornerRadius;

  return node.copyWith(
    type: nextType,
    payload: payload.copyWith(
      diagramShapeId: target.id,
      cornerRadius: nextCornerRadius,
    ),
  );
}

/// Live vector glyph preview for any [DiagramShapeDefinition].
class ShapeDefinitionPreviewGlyph extends StatelessWidget {
  final DiagramShapeDefinition shape;
  final Size size;
  final Color strokeColor;
  final Color? fillColor;
  final double strokeWidth;

  const ShapeDefinitionPreviewGlyph({
    required this.shape,
    this.size = const Size(24, 16),
    required this.strokeColor,
    this.fillColor,
    this.strokeWidth = 1.5,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: size,
      painter: _ShapeGlyphPainter(
        shape: shape,
        strokeColor: strokeColor,
        fillColor: fillColor,
        strokeWidth: strokeWidth,
      ),
    );
  }
}

class _ShapeGlyphPainter extends CustomPainter {
  final DiagramShapeDefinition shape;
  final Color strokeColor;
  final Color? fillColor;
  final double strokeWidth;

  const _ShapeGlyphPainter({
    required this.shape,
    required this.strokeColor,
    required this.fillColor,
    required this.strokeWidth,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final path = shape.buildPath(size);
    if (fillColor != null) {
      canvas.drawPath(
        path,
        Paint()
          ..color = fillColor!
          ..style = PaintingStyle.fill,
      );
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = strokeColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _ShapeGlyphPainter oldDelegate) =>
      oldDelegate.shape.id != shape.id ||
      oldDelegate.strokeColor != strokeColor ||
      oldDelegate.fillColor != fillColor ||
      oldDelegate.strokeWidth != strokeWidth;
}

/// Floating popover launched from a selected shape's settings bar to morph its
/// Figma primitive or Draw.io diagram shape preset cleanly in-place.
class ShapePresetPopover extends StatefulWidget {
  final DiagramShapeDefinition activeShape;
  final ValueChanged<DiagramShapeDefinition> onSelectShape;
  final VoidCallback onClose;

  const ShapePresetPopover({
    required this.activeShape,
    required this.onSelectShape,
    required this.onClose,
    super.key,
  });

  @override
  State<ShapePresetPopover> createState() => _ShapePresetPopoverState();
}

class _ShapePresetPopoverState extends State<ShapePresetPopover> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  DiagramShapeCategory? _category;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String _categoryLabel(DiagramShapeCategory category) => switch (category) {
    DiagramShapeCategory.basic => 'Basic',
    DiagramShapeCategory.flowchart => 'Flowchart',
    DiagramShapeCategory.uml => 'UML',
    DiagramShapeCategory.bpmn => 'BPMN',
    DiagramShapeCategory.network => 'Network',
    DiagramShapeCategory.database => 'Database',
    DiagramShapeCategory.people => 'People',
    DiagramShapeCategory.container => 'Container',
    DiagramShapeCategory.notes => 'Notes',
    DiagramShapeCategory.arrows => 'Arrows',
  };

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final query = _query.trim().toLowerCase();
    final filtered = DiagramShapeCatalog.entries
        .where((entry) {
          final matchesCategory =
              _category == null || entry.category == _category;
          final matchesQuery =
              query.isEmpty ||
              entry.name.toLowerCase().contains(query) ||
              entry.id.toLowerCase().contains(query);
          return matchesCategory && matchesQuery;
        })
        .toList(growable: false);

    return Material(
      color: Colors.transparent,
      child: ConstrainedBox(
        key: const ValueKey('shape-preset-morpher-popover'),
        constraints: const BoxConstraints(
          minWidth: 312,
          maxWidth: 344,
          maxHeight: 380,
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: tokens.panelElevated,
            borderRadius: BorderRadius.circular(tokens.panelRadius),
            border: Border.all(
              color: tokens.panelBorder,
              width: AppBorder.thin,
            ),
            boxShadow: AppShadows.popover(tokens, dark: isDark),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(tokens.panelRadius),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.md,
                    AppSpacing.sm,
                    AppSpacing.xs,
                    AppSpacing.xs,
                  ),
                  child: Row(
                    children: [
                      ShapeDefinitionPreviewGlyph(
                        shape: widget.activeShape,
                        size: const Size(18, 12),
                        strokeColor: tokens.accent,
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text(
                          'Shape Type',
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(
                                color: tokens.text,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                      ),
                      Text(
                        '${filtered.length}',
                        style: AppTypography.mono(
                          context,
                          color: tokens.textMuted,
                          fontSize: 11,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      UiIconButton(
                        key: const ValueKey('shape-morpher-close'),
                        icon: LucideIcons.x,
                        tooltip: 'Close shape picker',
                        size: UiButtonSize.sm,
                        onPressed: widget.onClose,
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                  ),
                  child: UiTextField(
                    key: const ValueKey('shape-morpher-search'),
                    controller: _searchController,
                    hint: 'Search shapes & diagram stencils...',
                    prefix: const Icon(LucideIcons.search, size: 14),
                    clearable: true,
                    onChanged: (value) => setState(() => _query = value),
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                SizedBox(
                  height: 30,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                    ),
                    children: [
                      _FilterPill(
                        label: 'All',
                        selected: _category == null,
                        onTap: () => setState(() => _category = null),
                      ),
                      for (final cat in DiagramShapeCategory.values) ...[
                        const SizedBox(width: AppSpacing.xs),
                        _FilterPill(
                          label: _categoryLabel(cat),
                          selected: _category == cat,
                          onTap: () => setState(() => _category = cat),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                const AppDivider(),
                Flexible(
                  child: filtered.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.all(AppSpacing.xl),
                          child: Center(
                            child: Text(
                              'No shapes match "$_query"',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: tokens.textMuted),
                            ),
                          ),
                        )
                      : GridView.builder(
                          padding: const EdgeInsets.all(AppSpacing.sm),
                          shrinkWrap: true,
                          itemCount: filtered.length,
                          gridDelegate:
                              const SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 3,
                                mainAxisSpacing: AppSpacing.xs,
                                crossAxisSpacing: AppSpacing.xs,
                                childAspectRatio: 1.48,
                              ),
                          itemBuilder: (context, index) {
                            final item = filtered[index];
                            final selected = item.id == widget.activeShape.id;
                            return _ShapeGridOption(
                              shape: item,
                              selected: selected,
                              onTap: () {
                                widget.onSelectShape(item);
                                widget.onClose();
                              },
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FilterPill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _FilterPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return UiPressable(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.pill),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm,
          vertical: 4,
        ),
        decoration: BoxDecoration(
          color: selected ? tokens.accent : tokens.panel,
          borderRadius: BorderRadius.circular(AppRadius.pill),
          border: Border.all(
            color: selected ? tokens.accent : tokens.panelBorder,
            width: AppBorder.thin,
          ),
        ),
        child: Center(
          child: Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: selected ? tokens.accentForeground : tokens.textMuted,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              fontSize: 11,
            ),
          ),
        ),
      ),
    );
  }
}

class _ShapeGridOption extends StatelessWidget {
  final DiagramShapeDefinition shape;
  final bool selected;
  final VoidCallback onTap;

  const _ShapeGridOption({
    required this.shape,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Semantics(
      button: true,
      selected: selected,
      label: shape.name,
      child: UiPressable(
        key: ValueKey('shape-morpher-option-${shape.id}'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(tokens.controlRadius),
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.xs,
            vertical: AppSpacing.xs,
          ),
          decoration: BoxDecoration(
            color: selected ? tokens.accentSoft : tokens.panel,
            borderRadius: BorderRadius.circular(tokens.controlRadius),
            border: Border.all(
              color: selected ? tokens.accent : tokens.panelBorder,
              width: AppBorder.thin,
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              ShapeDefinitionPreviewGlyph(
                shape: shape,
                size: const Size(26, 17),
                strokeColor: selected ? tokens.accent : tokens.text,
                fillColor: selected
                    ? tokens.accent.withValues(alpha: 0.16)
                    : tokens.panelElevated,
              ),
              const SizedBox(height: AppSpacing.xxs + 2),
              Text(
                shape.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  fontSize: 10.5,
                  color: selected ? tokens.accent : tokens.text,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
