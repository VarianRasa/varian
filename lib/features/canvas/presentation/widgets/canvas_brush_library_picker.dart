import 'package:flutter/material.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;

import '../../../../app/theme.dart';
import '../../../../app/widgets/ui_primitives.dart';
import '../../../../domain/models/drawing_paper_payload.dart';
import '../../../../domain/models/drawing_payload.dart';
import '../../../drawing_paper/domain/models/brush_engine_config.dart';
import '../../../drawing_paper/domain/models/krita_brush_catalog.dart';
import '../../../drawing_paper/domain/services/brush_engines/unified_brush_engine.dart';
import '../../../drawing_paper/presentation/widgets/krita_brush_picker.dart';

class CanvasBrushLibraryEntry {
  final String id;
  final String label;
  final String source;
  final String group;
  final KritaBrushFamily family;
  final BrushType? canvasBrush;
  final StudioBrushCategory? studioBrush;
  final BrushStudioConfig? engineConfig;

  const CanvasBrushLibraryEntry({
    required this.id,
    required this.label,
    required this.source,
    required this.group,
    required this.family,
    this.canvasBrush,
    this.studioBrush,
    this.engineConfig,
  });

  String get searchableText =>
      '$label $source $group ${engineConfig?.engine.label ?? ''} ${family.label}'
          .toLowerCase();

  static List<CanvasBrushLibraryEntry> fromPresets({
    required Iterable<BrushStudioConfig> enginePresets,
    BrushStudioConfig? activeEnginePreset,
    bool includeStudioOnlyKrita = false,
  }) {
    final entries = <CanvasBrushLibraryEntry>[
      for (final preset in KritaBrushCatalog.presets)
        if (includeStudioOnlyKrita || preset.canvasBrush != null)
          CanvasBrushLibraryEntry(
            id: includeStudioOnlyKrita
                ? 'krita-${preset.studioBrush.name}'
                : 'krita-${preset.canvasBrush!.name}',
            label: preset.label,
            source: 'Krita',
            group: preset.kritaEngineTag,
            family: preset.family,
            canvasBrush: preset.canvasBrush,
            studioBrush: preset.studioBrush,
          ),
      for (final preset in enginePresets)
        CanvasBrushLibraryEntry(
          id: 'engine-${preset.id}',
          label: preset.name,
          source: sourceLabelForEngine(preset.engine),
          group: preset.category,
          family: familyForEnginePreset(preset),
          engineConfig: preset,
        ),
    ];
    if (activeEnginePreset != null &&
        !entries.any(
          (entry) => entry.engineConfig?.id == activeEnginePreset.id,
        )) {
      entries.add(
        CanvasBrushLibraryEntry(
          id: 'engine-${activeEnginePreset.id}',
          label: activeEnginePreset.name,
          source: sourceLabelForEngine(activeEnginePreset.engine),
          group: activeEnginePreset.category,
          family: familyForEnginePreset(activeEnginePreset),
          engineConfig: activeEnginePreset,
        ),
      );
    }
    return List.unmodifiable(entries);
  }

  static KritaBrushFamily familyForEnginePreset(BrushStudioConfig preset) {
    final text =
        '${preset.name} ${preset.category} ${preset.myPaint.group} '
                '${preset.p5.archetype.wireName}'
            .toLowerCase();
    if (_containsAny(text, const ['eraser'])) return KritaBrushFamily.eraser;
    if (_containsAny(text, const [
      'pencil',
      'graphite',
      'charcoal',
      'chalk',
      'crayon',
      'pastel',
    ])) {
      return KritaBrushFamily.pencil;
    }
    if (_containsAny(text, const ['ink', 'pen', 'calligraphy', 'rotring'])) {
      return KritaBrushFamily.ink;
    }
    if (_containsAny(text, const ['marker'])) return KritaBrushFamily.marker;
    if (_containsAny(text, const ['watercolor', 'wet', 'wash', 'glaze'])) {
      return KritaBrushFamily.wet;
    }
    if (_containsAny(text, const ['blend', 'smudge', 'mixing', 'knife'])) {
      return KritaBrushFamily.blender;
    }
    if (_containsAny(text, const ['oil', 'paint', 'bristle', 'gouache'])) {
      return KritaBrushFamily.bristle;
    }
    if (_containsAny(text, const ['spray', 'airbrush', 'scatter'])) {
      return KritaBrushFamily.fx;
    }
    if (_containsAny(text, const ['texture', 'grain', 'scumble', 'dual'])) {
      return KritaBrushFamily.texture;
    }
    return KritaBrushFamily.basic;
  }

  static String sourceLabelForEngine(BrushEngineKind engine) =>
      switch (engine) {
        BrushEngineKind.krita => 'Krita',
        BrushEngineKind.libmypaint => 'MyPaint',
        BrushEngineKind.hokusai => 'Hokusai',
        BrushEngineKind.saier => 'Saier',
        BrushEngineKind.capycanvas => 'Capy',
        BrushEngineKind.p5brush => 'p5',
        BrushEngineKind.custom => 'Custom',
      };

  static bool _containsAny(String value, List<String> terms) =>
      terms.any(value.contains);
}

class CanvasBrushLibraryPicker extends StatefulWidget {
  final List<CanvasBrushLibraryEntry> entries;
  final BrushType activeBrush;
  final StudioBrushCategory? activeStudioBrush;
  final BrushStudioConfig? activeEngineConfig;
  final Color inkColor;
  final Color surfaceColor;
  final double strokeWidth;
  final ValueChanged<BrushType>? onSelectCanvasBrush;
  final ValueChanged<StudioBrushCategory>? onSelectStudioBrush;
  final ValueChanged<BrushStudioConfig> onSelectEnginePreset;
  final double maxGridHeight;
  final Widget? footer;

  const CanvasBrushLibraryPicker({
    super.key,
    required this.entries,
    this.activeBrush = BrushType.ink,
    this.activeStudioBrush,
    required this.activeEngineConfig,
    required this.inkColor,
    required this.surfaceColor,
    this.onSelectCanvasBrush,
    this.onSelectStudioBrush,
    required this.onSelectEnginePreset,
    this.strokeWidth = 4.2,
    this.maxGridHeight = 242,
    this.footer,
  });

  @override
  State<CanvasBrushLibraryPicker> createState() =>
      _CanvasBrushLibraryPickerState();
}

class _CanvasBrushLibraryPickerState extends State<CanvasBrushLibraryPicker> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  KritaBrushFamily? _selectedFamily;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final families =
        (widget.activeStudioBrush != null
                ? KritaBrushCatalog.studioFamilies
                : KritaBrushCatalog.canvasFamilies)
            .where(
              (family) => widget.entries.any((entry) => entry.family == family),
            )
            .toList(growable: false);
    final filtered = widget.entries
        .where(
          (entry) =>
              (_selectedFamily == null || entry.family == _selectedFamily) &&
              (_query.isEmpty || entry.searchableText.contains(_query)),
        )
        .toList(growable: false);
    final activeId = widget.activeEngineConfig != null
        ? 'engine-${widget.activeEngineConfig!.id}'
        : (widget.activeStudioBrush != null
              ? 'krita-${widget.activeStudioBrush!.name}'
              : 'krita-${widget.activeBrush.name}');

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        UiTextField(
          key: const ValueKey('canvas-brush-library-search'),
          controller: _searchController,
          hint: 'Search ${widget.entries.length} brushes',
          clearable: _query.isNotEmpty,
          textStyle: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(fontSize: 12),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm,
          ),
          prefix: Icon(
            LucideIcons.search,
            size: AppIconSize.compact,
            color: tokens.textMuted,
          ),
          onChanged: (value) =>
              setState(() => _query = value.trim().toLowerCase()),
        ),
        const SizedBox(height: AppSpacing.xs),
        if (families.isNotEmpty)
          SizedBox(
            height: 44,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _BrushCategoryTab(
                    label: 'All ${widget.entries.length}',
                    selected: _selectedFamily == null,
                    onTap: () => setState(() => _selectedFamily = null),
                  ),
                  for (final family in families)
                    _BrushCategoryTab(
                      label:
                          '${family.label} ${widget.entries.where((entry) => entry.family == family).length}',
                      selected: _selectedFamily == family,
                      onTap: () => setState(() => _selectedFamily = family),
                    ),
                ],
              ),
            ),
          ),
        const SizedBox(height: AppSpacing.xs),
        ConstrainedBox(
          constraints: BoxConstraints(maxHeight: widget.maxGridHeight),
          child: filtered.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
                  child: Text(
                    'No brushes match “$_query”',
                    textAlign: TextAlign.center,
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: tokens.textMuted),
                  ),
                )
              : GridView.builder(
                  key: const ValueKey('canvas-brush-library-grid'),
                  shrinkWrap: true,
                  primary: false,
                  padding: EdgeInsets.zero,
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisExtent: 62,
                    mainAxisSpacing: 5,
                    crossAxisSpacing: 5,
                  ),
                  itemCount: filtered.length,
                  itemBuilder: (context, index) {
                    final entry = filtered[index];
                    final selected = entry.id == activeId;
                    final danger = entry.family == KritaBrushFamily.eraser;
                    final accent = danger ? tokens.danger : tokens.accent;
                    return Semantics(
                      button: true,
                      selected: selected,
                      label: '${entry.label}, ${entry.source}',
                      child: UiPressable(
                        key: ValueKey(
                          entry.engineConfig == null
                              ? (widget.activeStudioBrush != null
                                    ? 'studio-brush-option-${entry.studioBrush!.name}'
                                    : 'canvas-brush-option-${entry.canvasBrush!.name}')
                              : 'canvas-brush-engine-option-${entry.engineConfig!.id}',
                        ),
                        borderRadius: BorderRadius.circular(
                          tokens.controlRadius,
                        ),
                        onTap: () {
                          final engineConfig = entry.engineConfig;
                          if (engineConfig != null) {
                            widget.onSelectEnginePreset(engineConfig);
                          } else if (widget.onSelectStudioBrush != null &&
                              entry.studioBrush != null) {
                            widget.onSelectStudioBrush!(entry.studioBrush!);
                          } else if (widget.onSelectCanvasBrush != null &&
                              entry.canvasBrush != null) {
                            widget.onSelectCanvasBrush!(entry.canvasBrush!);
                          }
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.sm,
                            vertical: AppSpacing.xs,
                          ),
                          decoration: BoxDecoration(
                            color: selected
                                ? accent.withValues(alpha: 0.13)
                                : tokens.panel,
                            borderRadius: BorderRadius.circular(
                              tokens.controlRadius,
                            ),
                            border: Border.all(
                              color: selected ? accent : tokens.panelBorder,
                              width: AppBorder.thin,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(
                                child: CustomPaint(
                                  painter: entry.engineConfig == null
                                      ? KritaBrushStrokePreviewPainter(
                                          brush: entry.studioBrush!,
                                          color: widget.inkColor,
                                          strokeWidth: widget.strokeWidth,
                                        )
                                      : _EngineBrushPreviewPainter(
                                          config: entry.engineConfig!,
                                          color: widget.inkColor,
                                          paperColor: widget.surfaceColor,
                                          strokeWidth: widget.strokeWidth,
                                        ),
                                  child: const SizedBox.expand(),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Row(
                                children: [
                                  if (selected) ...[
                                    Icon(
                                      LucideIcons.check,
                                      size: 10,
                                      color: accent,
                                    ),
                                    const SizedBox(width: 3),
                                  ],
                                  Expanded(
                                    child: Text(
                                      entry.label,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall
                                          ?.copyWith(
                                            fontSize: 10.5,
                                            fontWeight: selected
                                                ? FontWeight.w600
                                                : FontWeight.w500,
                                            color: selected
                                                ? tokens.text
                                                : tokens.textMuted,
                                          ),
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      maxWidth: 44,
                                    ),
                                    child: Text(
                                      entry.source,
                                      textAlign: TextAlign.end,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall
                                          ?.copyWith(
                                            fontSize: 8.5,
                                            color: tokens.textMuted,
                                          ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
        if (widget.footer != null) ...[
          const SizedBox(height: AppSpacing.xs),
          Divider(
            color: tokens.panelBorder,
            height: 1,
            thickness: AppBorder.thin,
          ),
          const SizedBox(height: AppSpacing.xs),
          widget.footer!,
        ],
      ],
    );
  }
}

class _BrushCategoryTab extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _BrushCategoryTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          margin: const EdgeInsets.only(right: AppSpacing.md),
          padding: const EdgeInsets.only(top: AppSpacing.sm),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: selected ? tokens.accent : Colors.transparent,
                width: 2,
              ),
            ),
          ),
          child: Text(
            label,
            maxLines: 1,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: selected ? tokens.text : tokens.textMuted,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              fontSize: 10.5,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ),
    );
  }
}

class _EngineBrushPreviewPainter extends CustomPainter {
  final BrushStudioConfig config;
  final Color color;
  final Color paperColor;
  final double strokeWidth;

  const _EngineBrushPreviewPainter({
    required this.config,
    required this.color,
    required this.paperColor,
    required this.strokeWidth,
  });

  @override
  void paint(Canvas canvas, Size size) {
    UnifiedBrushEngine.paintPreviewCurve(
      canvas,
      size,
      config: config,
      color: color,
      paperColor: paperColor,
      strokeWidth: strokeWidth,
    );
  }

  @override
  bool shouldRepaint(covariant _EngineBrushPreviewPainter oldDelegate) =>
      config != oldDelegate.config ||
      color != oldDelegate.color ||
      paperColor != oldDelegate.paperColor ||
      strokeWidth != oldDelegate.strokeWidth;
}
