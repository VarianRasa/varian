import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/features/drawing_paper/domain/models/krita_brush_catalog.dart';
import 'package:varian/features/drawing_paper/domain/services/krita_brush_engine.dart';

/// Shared live S-curve stroke swatch painter powered by [KritaBrushEngine].
class KritaBrushStrokePreviewPainter extends CustomPainter {
  final StudioBrushCategory brush;
  final Color color;
  final double strokeWidth;

  const KritaBrushStrokePreviewPainter({
    required this.brush,
    required this.color,
    this.strokeWidth = 4.2,
  });

  @override
  void paint(Canvas canvas, Size size) {
    KritaBrushEngine.paintPreviewCurve(
      canvas,
      size,
      brush: brush,
      color: color,
      strokeWidth: strokeWidth,
    );
  }

  @override
  bool shouldRepaint(covariant KritaBrushStrokePreviewPainter oldDelegate) =>
      oldDelegate.brush != brush ||
      oldDelegate.color != color ||
      oldDelegate.strokeWidth != strokeWidth;
}

/// Searchable, family-categorized Krita brush selector shared across
/// Canvas Freehand and Paper Studio surfaces.
class KritaBrushPicker extends StatefulWidget {
  final List<KritaBrushPreset> presets;
  final List<KritaBrushFamily> families;
  final StudioBrushCategory activeBrush;
  final Color inkColor;
  final Color surfaceColor;
  final double maxListHeight;
  final int columns;
  final String Function(StudioBrushCategory) itemKeyName;
  final ValueChanged<KritaBrushPreset> onSelected;
  final double strokeWidth;

  const KritaBrushPicker({
    super.key,
    required this.presets,
    required this.families,
    required this.activeBrush,
    required this.inkColor,
    required this.surfaceColor,
    required this.onSelected,
    this.maxListHeight = 260,
    this.columns = 2,
    this.itemKeyName = _defaultKeyName,
    this.strokeWidth = 4.2,
  });

  static String _defaultKeyName(StudioBrushCategory brush) =>
      'krita-brush-${brush.name}';

  @override
  State<KritaBrushPicker> createState() => _KritaBrushPickerState();
}

class _KritaBrushPickerState extends State<KritaBrushPicker> {
  final TextEditingController _searchController = TextEditingController();
  KritaBrushFamily? _selectedFamily;
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Color _resolvePreviewColor(AppTokens tokens, bool isEraser) {
    if (isEraser) return tokens.danger;
    final bgLum = widget.surfaceColor.computeLuminance();
    final inkLum = widget.inkColor.computeLuminance();
    final contrast =
        (math.max(bgLum, inkLum) + 0.05) / (math.min(bgLum, inkLum) + 0.05);
    return contrast >= 2.2 ? widget.inkColor : tokens.text;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final filtered = widget.presets
        .where((preset) {
          if (_selectedFamily != null && preset.family != _selectedFamily) {
            return false;
          }
          return preset.matchesQuery(_query);
        })
        .toList(growable: false);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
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
              Icon(LucideIcons.search, size: 13, color: tokens.textMuted),
              const SizedBox(width: 6),
              Expanded(
                child: TextField(
                  controller: _searchController,
                  style: TextStyle(color: tokens.text, fontSize: 11.5),
                  decoration: InputDecoration(
                    isDense: true,
                    border: InputBorder.none,
                    contentPadding: EdgeInsets.zero,
                    hintText: 'Search ${widget.presets.length} Krita brushes',
                    hintStyle: TextStyle(
                      color: tokens.textMuted,
                      fontSize: 11.5,
                    ),
                  ),
                  onChanged: (value) => setState(() => _query = value.trim()),
                ),
              ),
              if (_query.isNotEmpty)
                UiPressable(
                  borderRadius: BorderRadius.circular(tokens.controlRadius),
                  onTap: () {
                    _searchController.clear();
                    setState(() => _query = '');
                  },
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(
                      LucideIcons.x,
                      size: 12,
                      color: tokens.textMuted,
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        SizedBox(
          height: 28,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _FamilyChip(
                  label: 'All (${widget.presets.length})',
                  selected: _selectedFamily == null,
                  tokens: tokens,
                  onTap: () => setState(() => _selectedFamily = null),
                ),
                for (final family in widget.families) ...[
                  const SizedBox(width: 4),
                  _FamilyChip(
                    label: family.label,
                    selected: _selectedFamily == family,
                    tokens: tokens,
                    onTap: () => setState(
                      () => _selectedFamily = _selectedFamily == family
                          ? null
                          : family,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        ConstrainedBox(
          constraints: BoxConstraints(maxHeight: widget.maxListHeight),
          child: filtered.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
                  child: Text(
                    'No brush presets match "$_query"',
                    textAlign: TextAlign.center,
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall!.copyWith(color: tokens.textMuted),
                  ),
                )
              : GridView.builder(
                  shrinkWrap: true,
                  padding: EdgeInsets.zero,
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: math.max(1, widget.columns),
                    mainAxisExtent: 52,
                    mainAxisSpacing: 4,
                    crossAxisSpacing: 4,
                  ),
                  itemCount: filtered.length,
                  itemBuilder: (itemContext, index) {
                    final preset = filtered[index];
                    final isSelected = preset.studioBrush == widget.activeBrush;
                    final isEraser = preset.family == KritaBrushFamily.eraser;
                    final accent = isEraser ? tokens.danger : tokens.accent;
                    final strokeColor = _resolvePreviewColor(tokens, isEraser);
                    return UiFollowerSafeTooltip(
                      message: '${preset.label} (${preset.kritaEngineTag})',
                      waitDuration: const Duration(milliseconds: 280),
                      child: Semantics(
                        button: true,
                        selected: isSelected,
                        label: preset.label,
                        child: UiPressable(
                          key: ValueKey(widget.itemKeyName(preset.studioBrush)),
                          borderRadius: BorderRadius.circular(
                            tokens.controlRadius,
                          ),
                          onTap: () => widget.onSelected(preset),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? accent.withValues(alpha: 0.14)
                                  : tokens.panel,
                              borderRadius: BorderRadius.circular(
                                tokens.controlRadius,
                              ),
                              border: Border.all(
                                color: isSelected
                                    ? accent
                                    : tokens.panelBorder.withValues(
                                        alpha: 0.65,
                                      ),
                                width: AppBorder.thin,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                SizedBox(
                                  height: 20,
                                  child: CustomPaint(
                                    painter: KritaBrushStrokePreviewPainter(
                                      brush: preset.studioBrush,
                                      color: strokeColor,
                                      strokeWidth: widget.strokeWidth,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Row(
                                  children: [
                                    if (isSelected) ...[
                                      Icon(
                                        LucideIcons.check,
                                        size: 11,
                                        color: accent,
                                      ),
                                      const SizedBox(width: 3),
                                    ],
                                    Expanded(
                                      child: Text(
                                        preset.label,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(itemContext)
                                            .textTheme
                                            .labelSmall!
                                            .copyWith(
                                              fontSize: 10.5,
                                              color: isEraser
                                                  ? tokens.danger
                                                  : (isSelected
                                                        ? tokens.text
                                                        : tokens.textMuted),
                                              fontWeight: isSelected
                                                  ? FontWeight.w600
                                                  : FontWeight.w500,
                                            ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _FamilyChip extends StatelessWidget {
  final String label;
  final bool selected;
  final AppTokens tokens;
  final VoidCallback onTap;

  const _FamilyChip({
    required this.label,
    required this.selected,
    required this.tokens,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return UiPressable(
      borderRadius: BorderRadius.circular(tokens.controlRadius),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? tokens.accentSoft : Colors.transparent,
          borderRadius: BorderRadius.circular(tokens.controlRadius),
          border: Border.all(
            color: selected ? tokens.accent : tokens.panelBorder,
            width: AppBorder.thin,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? tokens.accent : tokens.textMuted,
            fontSize: 10.5,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
          ),
        ),
      ),
    );
  }
}
