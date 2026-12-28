import 'package:flutter/material.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/component_payload.dart';
import 'package:varian/domain/models/drawing_payload.dart';
import 'package:varian/domain/models/model3d_payload.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/stacki_style.dart';
import 'package:varian/domain/models/universal_effect_layer.dart';
import 'package:varian/features/media/domain/media_color_filter_builder.dart';

import 'color_picker_dialog.dart';

const List<(String, String)> kFigmaBlendModes = [
  ('normal', 'Normal'),
  ('multiply', 'Multiply'),
  ('screen', 'Screen'),
  ('overlay', 'Overlay'),
  ('darken', 'Darken'),
  ('lighten', 'Lighten'),
  ('color-dodge', 'Color Dodge'),
  ('color-burn', 'Color Burn'),
  ('hard-light', 'Hard Light'),
  ('soft-light', 'Soft Light'),
  ('difference', 'Difference'),
  ('exclusion', 'Exclusion'),
  ('hue', 'Hue'),
  ('saturation', 'Saturation'),
  ('color', 'Color'),
  ('luminosity', 'Luminosity'),
];

const List<Color> kCompactStyleSwatches = [
  Color(0xFF0F172A),
  Color(0xFFFFFFFF),
  Color(0xFF2563EB),
  Color(0xFF7C3AED),
  Color(0xFF10B981),
  Color(0xFFF97316),
  Color(0xFFEF4444),
  Color(0xFFEC4899),
];

/// Compact collapsible sub-section accordion designed for 224-244px inspector
/// widths with zero horizontal overflow.
class _StyleAccordion extends StatefulWidget {
  final String title;
  final String? badge;
  final Key? toggleKey;
  final WidgetBuilder builder;

  const _StyleAccordion({
    required this.title,
    this.badge,
    this.toggleKey,
    required this.builder,
  });

  @override
  State<_StyleAccordion> createState() => _StyleAccordionState();
}

class _StyleAccordionState extends State<_StyleAccordion> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        UiPressable(
          key: widget.toggleKey,
          onTap: () => setState(() => _expanded = !_expanded),
          borderRadius: BorderRadius.circular(AppRadius.control),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
            child: Row(
              children: [
                Icon(
                  _expanded
                      ? LucideIcons.chevronDown
                      : LucideIcons.chevronRight,
                  size: 13,
                  color: tokens.textMuted,
                ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Text(
                    widget.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: tokens.textMuted,
                      fontSize: AppTypography.metadataSize,
                      fontWeight: FontWeight.w700,
                      letterSpacing:
                          AppTypography.inspectorSectionLabelTracking,
                    ),
                  ),
                ),
                if (widget.badge != null && widget.badge!.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: tokens.accentSoft,
                      borderRadius: BorderRadius.circular(AppRadius.control),
                    ),
                    child: Text(
                      widget.badge!,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: tokens.accent,
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        AnimatedSize(
          duration: AppMotion.durationFor(context, AppMotion.snappy),
          curve: AppMotion.settleCurve,
          alignment: Alignment.topCenter,
          child: !_expanded
              ? const SizedBox.shrink()
              : Padding(
                  padding: const EdgeInsets.only(
                    top: AppSpacing.xs,
                    bottom: AppSpacing.sm,
                  ),
                  child: widget.builder(context),
                ),
        ),
      ],
    );
  }
}

/// Universal Figma-style Blend Mode + Multi-Layer Effects Stack (Drop Shadow
/// with Spread, Inner Shadow, Layer Blur, Background Blur / Glass, Outline)
/// available on ALL 48 node types.
class UniversalEffectsAndBlendSection extends StatelessWidget {
  final CanvasNode node;
  final bool enabled;
  final ValueChanged<CanvasNode> onUpdateNode;

  const UniversalEffectsAndBlendSection({
    super.key,
    required this.node,
    required this.enabled,
    required this.onUpdateNode,
  });

  void _updateStyle(StackiStyle next) {
    if (!enabled) return;
    onUpdateNode(node.copyWith(payload: node.payload.withStackiStyle(next)));
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final style = node.payload.effectiveStackiStyle;
    final parsed = UniversalEffectLayer.fromStackiStyle(style);
    final layers = parsed.layers;
    final activeBlend = (style.blendModeCss?.trim().isNotEmpty ?? false)
        ? style.blendModeCss!.trim().toLowerCase()
        : 'normal';
    final badgeCount = layers.length + (activeBlend != 'normal' ? 1 : 0);

    return _StyleAccordion(
      title: 'EFFECTS & BLEND',
      toggleKey: const ValueKey('universal-effects-toggle'),
      badge: badgeCount > 0 ? '$badgeCount' : null,
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Text(
                'Blend',
                style: Theme.of(ctx).textTheme.labelSmall?.copyWith(
                  color: tokens.textMuted,
                  fontSize: AppTypography.metadataSize,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: UiSelect<String>(
                  key: const ValueKey('universal-blend-mode'),
                  value: kFigmaBlendModes.any((e) => e.$1 == activeBlend)
                      ? activeBlend
                      : 'normal',
                  enabled: enabled,
                  items: {
                    for (final entry in kFigmaBlendModes) entry.$2: entry.$1,
                  },
                  onChanged: (next) {
                    if (next == null) return;
                    _updateStyle(
                      style.copyWith(
                        blendModeCss: next == 'normal' ? null : next,
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              for (final kind in UniversalEffectKind.values)
                UiButton(
                  key: ValueKey('universal-add-effect-${kind.name}'),
                  variant: UiButtonVariant.outline,
                  size: UiButtonSize.sm,
                  onPressed: enabled
                      ? () {
                          final nextLayers = [
                            ...layers,
                            UniversalEffectLayer.defaultFor(kind),
                          ];
                          _updateStyle(
                            UniversalEffectLayer.applyToStackiStyle(
                              style,
                              nextLayers,
                              preservedShadows: parsed.preservedShadows,
                            ),
                          );
                        }
                      : null,
                  child: Text(
                    '+ ${kind.label}',
                    style: const TextStyle(fontSize: 10.5),
                  ),
                ),
            ],
          ),
          if (layers.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            for (var i = 0; i < layers.length; i++) ...[
              _EffectLayerCard(
                key: ValueKey('universal-effect-row-$i'),
                layer: layers[i],
                enabled: enabled,
                onChanged: (updated) {
                  final nextLayers = List<UniversalEffectLayer>.of(layers)
                    ..[i] = updated;
                  _updateStyle(
                    UniversalEffectLayer.applyToStackiStyle(
                      style,
                      nextLayers,
                      preservedShadows: parsed.preservedShadows,
                    ),
                  );
                },
                onRemove: () {
                  final nextLayers = List<UniversalEffectLayer>.of(layers)
                    ..removeAt(i);
                  _updateStyle(
                    UniversalEffectLayer.applyToStackiStyle(
                      style,
                      nextLayers,
                      preservedShadows: parsed.preservedShadows,
                    ),
                  );
                },
              ),
              if (i < layers.length - 1) const SizedBox(height: AppSpacing.xs),
            ],
          ],
        ],
      ),
    );
  }
}

class _EffectLayerCard extends StatelessWidget {
  final UniversalEffectLayer layer;
  final bool enabled;
  final ValueChanged<UniversalEffectLayer> onChanged;
  final VoidCallback onRemove;

  const _EffectLayerCard({
    super.key,
    required this.layer,
    required this.enabled,
    required this.onChanged,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final isShadow =
        layer.kind == UniversalEffectKind.dropShadow ||
        layer.kind == UniversalEffectKind.innerShadow;
    final isBlur =
        layer.kind == UniversalEffectKind.layerBlur ||
        layer.kind == UniversalEffectKind.backgroundBlur;

    return Container(
      padding: const EdgeInsets.all(AppSpacing.xs + 2),
      decoration: BoxDecoration(
        color: tokens.panel,
        borderRadius: BorderRadius.circular(AppRadius.control),
        border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              if (!isBlur) ...[
                _MiniColorDot(
                  color: layer.color,
                  enabled: enabled,
                  onPick: (c) => onChanged(layer.copyWith(color: c)),
                ),
                const SizedBox(width: AppSpacing.xs),
              ],
              Expanded(
                child: Text(
                  layer.kind.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: tokens.text,
                    fontWeight: FontWeight.w600,
                    fontSize: 11,
                  ),
                ),
              ),
              UiIconButton(
                icon: layer.visible ? LucideIcons.eye : LucideIcons.eyeOff,
                tooltip: layer.visible ? 'Hide effect' : 'Show effect',
                size: UiButtonSize.sm,
                onPressed: enabled
                    ? () => onChanged(layer.copyWith(visible: !layer.visible))
                    : null,
              ),
              UiIconButton(
                icon: LucideIcons.x,
                tooltip: 'Remove effect',
                size: UiButtonSize.sm,
                onPressed: enabled ? onRemove : null,
              ),
            ],
          ),
          if (isShadow) ...[
            _CompactSliderRow(
              label: 'X',
              value: layer.offsetX.clamp(-40.0, 40.0),
              min: -40.0,
              max: 40.0,
              readout: '${layer.offsetX.round()}',
              enabled: enabled,
              onChanged: (v) => onChanged(layer.copyWith(offsetX: v)),
            ),
            _CompactSliderRow(
              label: 'Y',
              value: layer.offsetY.clamp(-40.0, 40.0),
              min: -40.0,
              max: 40.0,
              readout: '${layer.offsetY.round()}',
              enabled: enabled,
              onChanged: (v) => onChanged(layer.copyWith(offsetY: v)),
            ),
            _CompactSliderRow(
              label: 'Blur',
              value: layer.blur.clamp(0.0, 64.0),
              min: 0.0,
              max: 64.0,
              readout: '${layer.blur.round()}',
              enabled: enabled,
              onChanged: (v) => onChanged(layer.copyWith(blur: v)),
            ),
            _CompactSliderRow(
              label: 'Spread',
              value: layer.spread.clamp(-24.0, 32.0),
              min: -24.0,
              max: 32.0,
              readout: '${layer.spread.round()}',
              enabled: enabled,
              onChanged: (v) => onChanged(layer.copyWith(spread: v)),
            ),
          ] else if (isBlur) ...[
            _CompactSliderRow(
              label: 'Radius',
              value: layer.blur.clamp(0.0, 48.0),
              min: 0.0,
              max: 48.0,
              readout: '${layer.blur.round()}px',
              enabled: enabled,
              onChanged: (v) => onChanged(layer.copyWith(blur: v)),
            ),
          ] else ...[
            _CompactSliderRow(
              label: 'Width',
              value: layer.blur.clamp(1.0, 24.0),
              min: 1.0,
              max: 24.0,
              readout: '${layer.blur.round()}px',
              enabled: enabled,
              onChanged: (v) => onChanged(layer.copyWith(blur: v)),
            ),
            _CompactSliderRow(
              label: 'Offset',
              value: layer.spread.clamp(-12.0, 24.0),
              min: -12.0,
              max: 24.0,
              readout: '${layer.spread.round()}px',
              enabled: enabled,
              onChanged: (v) => onChanged(layer.copyWith(spread: v)),
            ),
          ],
        ],
      ),
    );
  }
}

/// Universal Color Grading & Visual Filters section synced directly to native
/// fields on Image, AnnotatedImage, and Video, and to `StackiStyle.canvasGrading`
/// on every other node type.
class UniversalFiltersAndGradingSection extends StatelessWidget {
  final CanvasNode node;
  final bool enabled;
  final ValueChanged<CanvasNode> onUpdateNode;

  const UniversalFiltersAndGradingSection({
    super.key,
    required this.node,
    required this.enabled,
    required this.onUpdateNode,
  });

  static CanvasColorGrading readGrading(CanvasNode node) {
    final p = node.payload;
    if (p is VideoPayload) return p.grading;
    if (p is AnnotatedImagePayload) return p.grading;
    if (p is ImagePayload) {
      double adj(ImageAdjustmentType t, double fallback) {
        for (final item in p.adjustments) {
          if (item.enabled && item.type == t) return item.amount;
        }
        return fallback;
      }

      return CanvasColorGrading(
        brightness: p.brightness,
        contrast: p.contrast,
        saturation: adj(ImageAdjustmentType.saturation, 1.0),
        exposure: adj(ImageAdjustmentType.exposure, 0.0),
        temperature: adj(ImageAdjustmentType.temperature, 0.0),
        hue: adj(ImageAdjustmentType.hue, 0.0),
        sharpness: adj(ImageAdjustmentType.sharpness, 0.0),
        highlights: adj(ImageAdjustmentType.highlights, 0.0),
        shadows: adj(ImageAdjustmentType.shadows, 0.0),
        blur: p.blur,
        vignette: adj(ImageAdjustmentType.vignette, 0.0),
        grayscale: p.grayscale,
        sepia: p.sepia,
        invert: p.invert,
        tintColor: p.effectiveStackiStyle.canvasGrading?.tintColor,
        tintOpacity: p.effectiveStackiStyle.canvasGrading?.tintOpacity ?? 0.0,
        filterPresetId: p.filterPresetId,
      );
    }
    return p.effectiveStackiStyle.canvasGrading ?? CanvasColorGrading.identity;
  }

  static CanvasNode writeGrading(CanvasNode node, CanvasColorGrading next) {
    final p = node.payload;
    if (p is VideoPayload) {
      return node.copyWith(payload: p.copyWith(grading: next));
    }
    if (p is AnnotatedImagePayload) {
      return node.copyWith(payload: p.copyWith(grading: next));
    }
    if (p is ImagePayload) {
      final managed = <ImageAdjustmentType>{
        ImageAdjustmentType.saturation,
        ImageAdjustmentType.exposure,
        ImageAdjustmentType.temperature,
        ImageAdjustmentType.hue,
        ImageAdjustmentType.sharpness,
        ImageAdjustmentType.highlights,
        ImageAdjustmentType.shadows,
        ImageAdjustmentType.vignette,
      };
      final kept = p.adjustments
          .where((a) => !managed.contains(a.type))
          .toList();
      void addIfActive(ImageAdjustmentType t, double v, double identity) {
        if ((v - identity).abs() >= 0.005) {
          kept.add(
            ImageAdjustment(id: 'grading-${t.name}', type: t, amount: v),
          );
        }
      }

      addIfActive(ImageAdjustmentType.saturation, next.saturation, 1.0);
      addIfActive(ImageAdjustmentType.exposure, next.exposure, 0.0);
      addIfActive(ImageAdjustmentType.temperature, next.temperature, 0.0);
      addIfActive(ImageAdjustmentType.hue, next.hue, 0.0);
      addIfActive(ImageAdjustmentType.sharpness, next.sharpness, 0.0);
      addIfActive(ImageAdjustmentType.highlights, next.highlights, 0.0);
      addIfActive(ImageAdjustmentType.shadows, next.shadows, 0.0);
      addIfActive(ImageAdjustmentType.vignette, next.vignette, 0.0);

      final overlayGrading =
          next.vignette > 0.001 ||
              (next.tintColor != null && next.tintOpacity > 0.001)
          ? CanvasColorGrading(
              vignette: next.vignette,
              tintColor: next.tintColor,
              tintOpacity: next.tintOpacity,
            )
          : null;
      final nextStyle = p.effectiveStackiStyle.copyWith(
        canvasGrading: overlayGrading,
      );
      return node.copyWith(
        payload: p.copyWith(
          brightness: next.brightness,
          contrast: next.contrast,
          blur: next.blur,
          grayscale: next.grayscale,
          sepia: next.sepia,
          invert: next.invert,
          filterPresetId: next.filterPresetId,
          clearFilterPresetId: next.filterPresetId == null,
          adjustments: kept,
          stackiStyle: nextStyle,
        ),
      );
    }
    final nextStyle = p.effectiveStackiStyle.copyWith(
      canvasGrading: next.isIdentity ? null : next,
    );
    return node.copyWith(payload: p.withStackiStyle(nextStyle));
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final grading = readGrading(node);

    void commit(CanvasColorGrading next) {
      if (!enabled) return;
      onUpdateNode(writeGrading(node, next));
    }

    return _StyleAccordion(
      title: 'FILTERS & GRADING',
      toggleKey: const ValueKey('universal-filters-toggle'),
      badge: grading.isIdentity ? null : 'Active',
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              for (final preset in MediaColorFilterBuilder.presets)
                UiButton(
                  key: ValueKey('universal-filter-preset-${preset.id}'),
                  variant: (grading.filterPresetId ?? 'normal') == preset.id
                      ? UiButtonVariant.primary
                      : UiButtonVariant.outline,
                  size: UiButtonSize.sm,
                  onPressed: enabled ? () => commit(preset.grading) : null,
                  child: Text(
                    preset.label,
                    style: const TextStyle(fontSize: 10.5),
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          _CompactSliderRow(
            sliderKey: const ValueKey('universal-filter-brightness'),
            label: 'Bright',
            value: grading.brightness,
            min: -1.0,
            max: 1.0,
            readout: '${(grading.brightness * 100).round()}%',
            enabled: enabled,
            onChanged: (v) => commit(
              grading.copyWith(brightness: v, clearFilterPresetId: true),
            ),
          ),
          _CompactSliderRow(
            sliderKey: const ValueKey('universal-filter-contrast'),
            label: 'Contrast',
            value: grading.contrast,
            min: 0.0,
            max: 2.0,
            readout: '${(grading.contrast * 100).round()}%',
            enabled: enabled,
            onChanged: (v) => commit(
              grading.copyWith(contrast: v, clearFilterPresetId: true),
            ),
          ),
          _CompactSliderRow(
            sliderKey: const ValueKey('universal-filter-saturation'),
            label: 'Saturate',
            value: grading.saturation,
            min: 0.0,
            max: 2.0,
            readout: '${(grading.saturation * 100).round()}%',
            enabled: enabled,
            onChanged: (v) => commit(
              grading.copyWith(saturation: v, clearFilterPresetId: true),
            ),
          ),
          _CompactSliderRow(
            sliderKey: const ValueKey('universal-filter-sharpness'),
            label: 'Sharp',
            value: grading.sharpness,
            min: 0.0,
            max: 2.0,
            readout: '${(grading.sharpness * 100).round()}%',
            enabled: enabled,
            onChanged: (v) => commit(
              grading.copyWith(sharpness: v, clearFilterPresetId: true),
            ),
          ),
          _CompactSliderRow(
            sliderKey: const ValueKey('universal-filter-exposure'),
            label: 'Expose',
            value: grading.exposure,
            min: -2.0,
            max: 2.0,
            readout: grading.exposure.toStringAsFixed(1),
            enabled: enabled,
            onChanged: (v) => commit(
              grading.copyWith(exposure: v, clearFilterPresetId: true),
            ),
          ),
          _CompactSliderRow(
            sliderKey: const ValueKey('universal-filter-temperature'),
            label: 'Temp',
            value: grading.temperature,
            min: -1.0,
            max: 1.0,
            readout: '${(grading.temperature * 100).round()}',
            enabled: enabled,
            onChanged: (v) => commit(
              grading.copyWith(temperature: v, clearFilterPresetId: true),
            ),
          ),
          _CompactSliderRow(
            sliderKey: const ValueKey('universal-filter-hue'),
            label: 'Hue',
            value: grading.hue,
            min: -180.0,
            max: 180.0,
            readout: '${grading.hue.round()}°',
            enabled: enabled,
            onChanged: (v) =>
                commit(grading.copyWith(hue: v, clearFilterPresetId: true)),
          ),
          _CompactSliderRow(
            sliderKey: const ValueKey('universal-filter-blur'),
            label: 'Blur',
            value: grading.blur,
            min: 0.0,
            max: 20.0,
            readout: '${grading.blur.toStringAsFixed(1)}px',
            enabled: enabled,
            onChanged: (v) =>
                commit(grading.copyWith(blur: v, clearFilterPresetId: true)),
          ),
          _CompactSliderRow(
            sliderKey: const ValueKey('universal-filter-vignette'),
            label: 'Vignette',
            value: grading.vignette,
            min: 0.0,
            max: 1.0,
            readout: '${(grading.vignette * 100).round()}%',
            enabled: enabled,
            onChanged: (v) => commit(
              grading.copyWith(vignette: v, clearFilterPresetId: true),
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Row(
            children: [
              Text(
                'Tint',
                style: Theme.of(ctx).textTheme.labelSmall?.copyWith(
                  color: tokens.textMuted,
                  fontSize: 11,
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              _MiniColorDot(
                color: grading.tintColor ?? Colors.transparent,
                enabled: enabled,
                onPick: (c) => commit(
                  grading.copyWith(
                    tintColor: c,
                    tintOpacity: grading.tintOpacity <= 0.01
                        ? 0.28
                        : grading.tintOpacity,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: UiSlider(
                  value: grading.tintOpacity,
                  min: 0.0,
                  max: 1.0,
                  onChanged: enabled
                      ? (v) => commit(
                          grading.copyWith(
                            tintColor: grading.tintColor ?? tokens.accent,
                            tintOpacity: v,
                          ),
                        )
                      : null,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              UiButton(
                variant: grading.grayscale
                    ? UiButtonVariant.primary
                    : UiButtonVariant.outline,
                size: UiButtonSize.sm,
                onPressed: enabled
                    ? () => commit(
                        grading.copyWith(grayscale: !grading.grayscale),
                      )
                    : null,
                child: const Text('B&W', style: TextStyle(fontSize: 10.5)),
              ),
              UiButton(
                variant: grading.sepia
                    ? UiButtonVariant.primary
                    : UiButtonVariant.outline,
                size: UiButtonSize.sm,
                onPressed: enabled
                    ? () => commit(grading.copyWith(sepia: !grading.sepia))
                    : null,
                child: const Text('Sepia', style: TextStyle(fontSize: 10.5)),
              ),
              UiButton(
                variant: grading.invert
                    ? UiButtonVariant.primary
                    : UiButtonVariant.outline,
                size: UiButtonSize.sm,
                onPressed: enabled
                    ? () => commit(grading.copyWith(invert: !grading.invert))
                    : null,
                child: const Text('Invert', style: TextStyle(fontSize: 10.5)),
              ),
              if (!grading.isIdentity)
                UiButton(
                  key: const ValueKey('universal-filter-reset'),
                  variant: UiButtonVariant.ghost,
                  size: UiButtonSize.sm,
                  onPressed: enabled
                      ? () => commit(CanvasColorGrading.identity)
                      : null,
                  child: const Text('Reset', style: TextStyle(fontSize: 10.5)),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Universal Surface, Border, and Clip/Mask shape section for ALL 48 node types.
class UniversalSurfaceAndClipSection extends StatelessWidget {
  final CanvasNode node;
  final bool enabled;
  final ValueChanged<CanvasNode> onUpdateNode;

  const UniversalSurfaceAndClipSection({
    super.key,
    required this.node,
    required this.enabled,
    required this.onUpdateNode,
  });

  void _updateStyle(StackiStyle next) {
    if (!enabled) return;
    onUpdateNode(node.copyWith(payload: node.payload.withStackiStyle(next)));
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final style = node.payload.effectiveStackiStyle;
    final hasClip = style.clipMode != StackiClipMode.none;
    final hasCustomSurface =
        style.backgroundColor != null ||
        style.borderWidthAll > 0 ||
        style.borderRadius > 0;

    return _StyleAccordion(
      title: 'SURFACE & CLIP',
      toggleKey: const ValueKey('universal-surface-toggle'),
      badge: (hasClip || hasCustomSurface) ? 'Custom' : null,
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Mask / Clip Shape',
            style: Theme.of(ctx).textTheme.labelSmall?.copyWith(
              color: tokens.textMuted,
              fontSize: 11,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              for (final entry in const [
                ('None', StackiClipMode.none, <double>[]),
                ('Circle', StackiClipMode.circle, <double>[]),
                ('Ellipse', StackiClipMode.ellipse, <double>[]),
                (
                  'Diamond',
                  StackiClipMode.polygon,
                  <double>[50, 0, 100, 50, 50, 100, 0, 50],
                ),
                (
                  'Hexagon',
                  StackiClipMode.polygon,
                  <double>[25, 0, 75, 0, 100, 50, 75, 100, 25, 100, 0, 50],
                ),
                ('Inset', StackiClipMode.inset, <double>[]),
              ])
                UiButton(
                  key: ValueKey('universal-clip-${entry.$1.toLowerCase()}'),
                  variant:
                      style.clipMode == entry.$2 &&
                          (entry.$2 != StackiClipMode.polygon ||
                              style.clipPolygonPoints.length == entry.$3.length)
                      ? UiButtonVariant.primary
                      : UiButtonVariant.outline,
                  size: UiButtonSize.sm,
                  onPressed: enabled
                      ? () => _updateStyle(
                          style.copyWith(
                            clipMode: entry.$2,
                            clipPolygonPoints: entry.$3,
                            clipInsetTop: entry.$2 == StackiClipMode.inset
                                ? 6
                                : 0,
                            clipInsetRight: entry.$2 == StackiClipMode.inset
                                ? 6
                                : 0,
                            clipInsetBottom: entry.$2 == StackiClipMode.inset
                                ? 6
                                : 0,
                            clipInsetLeft: entry.$2 == StackiClipMode.inset
                                ? 6
                                : 0,
                          ),
                        )
                      : null,
                  child: Text(entry.$1, style: const TextStyle(fontSize: 10.5)),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Text(
                'Backdrop',
                style: Theme.of(ctx).textTheme.labelSmall?.copyWith(
                  color: tokens.textMuted,
                  fontSize: 11,
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              _MiniColorDot(
                color: style.backgroundColor ?? Colors.transparent,
                enabled: enabled,
                onPick: (c) => _updateStyle(style.copyWith(backgroundColor: c)),
              ),
              if (style.backgroundColor != null) ...[
                const SizedBox(width: AppSpacing.xs),
                UiIconButton(
                  icon: LucideIcons.x,
                  tooltip: 'Clear backdrop',
                  size: UiButtonSize.sm,
                  onPressed: enabled
                      ? () =>
                            _updateStyle(style.copyWith(backgroundColor: null))
                      : null,
                ),
              ],
              const Spacer(),
              Text(
                'Border',
                style: Theme.of(ctx).textTheme.labelSmall?.copyWith(
                  color: tokens.textMuted,
                  fontSize: 11,
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              _MiniColorDot(
                color: style.borderColor ?? tokens.panelBorder,
                enabled: enabled,
                onPick: (c) => _updateStyle(
                  style.copyWith(
                    borderColor: c,
                    borderStyle: StackiBorderStyleMode.solid,
                    borderWidthAll: style.borderWidthAll <= 0
                        ? 1.5
                        : style.borderWidthAll,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          _CompactSliderRow(
            label: 'Border',
            value: style.borderWidthAll.clamp(0.0, 16.0),
            min: 0.0,
            max: 16.0,
            readout: '${style.borderWidthAll.round()}px',
            enabled: enabled,
            onChanged: (v) => _updateStyle(
              style.copyWith(
                borderWidthAll: v,
                borderStyle: v > 0
                    ? StackiBorderStyleMode.solid
                    : StackiBorderStyleMode.none,
                borderColor: style.borderColor ?? tokens.accent,
              ),
            ),
          ),
          _CompactSliderRow(
            label: 'Radius',
            value: style.borderRadius.clamp(0.0, 64.0),
            min: 0.0,
            max: 64.0,
            readout: '${style.borderRadius.round()}px',
            enabled: enabled,
            onChanged: (v) => _updateStyle(style.copyWith(borderRadius: v)),
          ),
        ],
      ),
    );
  }
}

/// Specialist native styling controls for tool families whose payload gained
/// rich visual properties (Video, Audio, AnnotatedImage, Sticker, Model3D,
/// Drawing Glow, Text Gradient, StickyNote, CodeBlock, FlipCard, ActionButton,
/// SpinnerWheel, Embed, ColorSwatch, Component, NestedBoard).
class SpecialistPayloadStyleSection extends StatelessWidget {
  final CanvasNode node;
  final bool enabled;
  final ValueChanged<CanvasNode> onUpdateNode;

  const SpecialistPayloadStyleSection({
    super.key,
    required this.node,
    required this.enabled,
    required this.onUpdateNode,
  });

  @override
  Widget build(BuildContext context) {
    final p = node.payload;
    if (p is VideoPayload) return _buildVideoStyle(context, p);
    if (p is AudioPayload) return _buildAudioStyle(context, p);
    if (p is AnnotatedImagePayload) return _buildAnnotatedStyle(context, p);
    if (p is StickerPayload) return _buildStickerStyle(context, p);
    if (p is Model3DPayload) return _buildModel3DCardStyle(context, p);
    if (p is DrawingPayload) return _buildDrawingGlowStyle(context, p);
    if (p is TextPayload) return _buildTextGradientStyle(context, p);
    if (p is StickyNotePayload) return _buildStickyStyle(context, p);
    if (p is CodeBlockPayload) return _buildCodeBlockStyle(context, p);
    if (p is FlipCardPayload) return _buildFlipCardStyle(context, p);
    if (p is ActionButtonPayload) return _buildActionButtonStyle(context, p);
    if (p is SpinnerWheelPayload) return _buildSpinnerStyle(context, p);
    if (p is EmbedPayload) return _buildEmbedStyle(context, p);
    if (p is ColorSwatchPayload) return _buildColorSwatchStyle(context, p);
    if (p is ComponentPayload) return _buildComponentCardStyle(context, p);
    if (p is NestedBoardPayload) return _buildNestedBoardStyle(context, p);
    return const SizedBox.shrink();
  }

  Widget _buildVideoStyle(BuildContext context, VideoPayload p) {
    final tokens = context.appTokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _header(context, 'VIDEO APPEARANCE'),
        const SizedBox(height: AppSpacing.xs),
        _switchRow(
          context,
          key: const ValueKey('specialist-video-frameless'),
          label: 'Frameless (Hide Bezel)',
          value: p.frameless,
          onChanged: (v) =>
              onUpdateNode(node.copyWith(payload: p.copyWith(frameless: v))),
        ),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            for (final mode in const ['cover', 'contain', 'fill'])
              UiButton(
                key: ValueKey('specialist-video-fit-$mode'),
                variant: p.fit == mode
                    ? UiButtonVariant.primary
                    : UiButtonVariant.outline,
                size: UiButtonSize.sm,
                onPressed: enabled
                    ? () => onUpdateNode(
                        node.copyWith(payload: p.copyWith(fit: mode)),
                      )
                    : null,
                child: Text(
                  mode[0].toUpperCase() + mode.substring(1),
                  style: const TextStyle(fontSize: 10.5),
                ),
              ),
            UiButton(
              key: const ValueKey('specialist-video-flip-h'),
              variant: p.flipHorizontal
                  ? UiButtonVariant.primary
                  : UiButtonVariant.outline,
              size: UiButtonSize.sm,
              onPressed: enabled
                  ? () => onUpdateNode(
                      node.copyWith(
                        payload: p.copyWith(flipHorizontal: !p.flipHorizontal),
                      ),
                    )
                  : null,
              child: const Text('Flip H', style: TextStyle(fontSize: 10.5)),
            ),
            UiButton(
              key: const ValueKey('specialist-video-flip-v'),
              variant: p.flipVertical
                  ? UiButtonVariant.primary
                  : UiButtonVariant.outline,
              size: UiButtonSize.sm,
              onPressed: enabled
                  ? () => onUpdateNode(
                      node.copyWith(
                        payload: p.copyWith(flipVertical: !p.flipVertical),
                      ),
                    )
                  : null,
              child: const Text('Flip V', style: TextStyle(fontSize: 10.5)),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        _CompactSliderRow(
          sliderKey: const ValueKey('specialist-video-radius'),
          label: 'Radius',
          value: p.cornerRadius.clamp(0.0, 48.0),
          min: 0.0,
          max: 48.0,
          readout: '${p.cornerRadius.round()}px',
          enabled: enabled,
          onChanged: (v) =>
              onUpdateNode(node.copyWith(payload: p.copyWith(cornerRadius: v))),
        ),
        _CompactSliderRow(
          label: 'Border',
          value: p.borderWidth.clamp(0.0, 12.0),
          min: 0.0,
          max: 12.0,
          readout: '${p.borderWidth.round()}px',
          enabled: enabled,
          onChanged: (v) => onUpdateNode(
            node.copyWith(
              payload: p.copyWith(
                borderWidth: v,
                borderColor: p.borderColor ?? tokens.accent,
              ),
            ),
          ),
        ),
        _colorRow(
          context,
          label: 'Border Color',
          color: p.borderColor ?? tokens.panelBorder,
          onPick: (c) => onUpdateNode(
            node.copyWith(
              payload: p.copyWith(
                borderColor: c,
                borderWidth: p.borderWidth <= 0 ? 1.5 : p.borderWidth,
              ),
            ),
          ),
        ),
        _switchRow(
          context,
          label: 'Drop Shadow',
          value: p.hasShadow,
          onChanged: (v) =>
              onUpdateNode(node.copyWith(payload: p.copyWith(hasShadow: v))),
        ),
      ],
    );
  }

  Widget _buildAudioStyle(BuildContext context, AudioPayload p) {
    final tokens = context.appTokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _header(context, 'AUDIO APPEARANCE'),
        const SizedBox(height: AppSpacing.xs),
        _switchRow(
          context,
          label: 'Frameless Card',
          value: p.frameless,
          onChanged: (v) =>
              onUpdateNode(node.copyWith(payload: p.copyWith(frameless: v))),
        ),
        _colorRow(
          context,
          label: 'Card Fill',
          color: p.backgroundColor ?? const Color(0xFF1E222A),
          onPick: (c) => onUpdateNode(
            node.copyWith(payload: p.copyWith(backgroundColor: c)),
          ),
        ),
        _colorRow(
          context,
          label: 'Waveform',
          color: p.waveformColor ?? p.accentColor ?? const Color(0xFF10B981),
          onPick: (c) => onUpdateNode(
            node.copyWith(payload: p.copyWith(waveformColor: c)),
          ),
        ),
        _colorRow(
          context,
          label: 'Accent',
          color: p.accentColor ?? const Color(0xFF10B981),
          onPick: (c) =>
              onUpdateNode(node.copyWith(payload: p.copyWith(accentColor: c))),
        ),
        _CompactSliderRow(
          label: 'Radius',
          value: p.cornerRadius.clamp(0.0, 32.0),
          min: 0.0,
          max: 32.0,
          readout: '${p.cornerRadius.round()}px',
          enabled: enabled,
          onChanged: (v) =>
              onUpdateNode(node.copyWith(payload: p.copyWith(cornerRadius: v))),
        ),
        _CompactSliderRow(
          label: 'Border',
          value: p.borderWidth.clamp(0.0, 8.0),
          min: 0.0,
          max: 8.0,
          readout: '${p.borderWidth.round()}px',
          enabled: enabled,
          onChanged: (v) => onUpdateNode(
            node.copyWith(
              payload: p.copyWith(
                borderWidth: v,
                borderColor: p.borderColor ?? tokens.accent,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildAnnotatedStyle(BuildContext context, AnnotatedImagePayload p) {
    final tokens = context.appTokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _header(context, 'IMAGE STYLE'),
        const SizedBox(height: AppSpacing.xs),
        _CompactSliderRow(
          label: 'Radius',
          value: p.cornerRadius.clamp(0.0, 48.0),
          min: 0.0,
          max: 48.0,
          readout: '${p.cornerRadius.round()}px',
          enabled: enabled,
          onChanged: (v) =>
              onUpdateNode(node.copyWith(payload: p.copyWith(cornerRadius: v))),
        ),
        _CompactSliderRow(
          label: 'Border',
          value: p.strokeWidth.clamp(0.0, 12.0),
          min: 0.0,
          max: 12.0,
          readout: '${p.strokeWidth.round()}px',
          enabled: enabled,
          onChanged: (v) => onUpdateNode(
            node.copyWith(
              payload: p.copyWith(
                strokeWidth: v,
                strokeColor: p.strokeColor ?? tokens.panelBorder,
              ),
            ),
          ),
        ),
        _switchRow(
          context,
          label: 'Drop Shadow',
          value: p.hasShadow,
          onChanged: (v) =>
              onUpdateNode(node.copyWith(payload: p.copyWith(hasShadow: v))),
        ),
      ],
    );
  }

  Widget _buildStickerStyle(BuildContext context, StickerPayload p) {
    final tokens = context.appTokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _header(context, 'STICKER STYLE'),
        const SizedBox(height: AppSpacing.xs),
        _CompactSliderRow(
          label: 'Outline',
          value: p.outlineWidth.clamp(0.0, 16.0),
          min: 0.0,
          max: 16.0,
          readout: '${p.outlineWidth.round()}px',
          enabled: enabled,
          onChanged: (v) =>
              onUpdateNode(node.copyWith(payload: p.copyWith(outlineWidth: v))),
        ),
        _colorRow(
          context,
          label: 'Outline Color',
          color: Color(p.outlineColor),
          onPick: (c) => onUpdateNode(
            node.copyWith(payload: p.copyWith(outlineColor: c.toARGB32())),
          ),
        ),
        _switchRow(
          context,
          label: 'Sticker Shadow',
          value: p.shadowEnabled,
          onChanged: (v) => onUpdateNode(
            node.copyWith(payload: p.copyWith(shadowEnabled: v)),
          ),
        ),
        if (p.shadowEnabled)
          _CompactSliderRow(
            label: 'Blur',
            value: p.shadowBlur.clamp(0.0, 32.0),
            min: 0.0,
            max: 32.0,
            readout: '${p.shadowBlur.round()}px',
            enabled: enabled,
            onChanged: (v) =>
                onUpdateNode(node.copyWith(payload: p.copyWith(shadowBlur: v))),
          ),
        _colorRow(
          context,
          label: 'Tint Overlay',
          color: p.tintColor != null ? Color(p.tintColor!) : tokens.accent,
          onPick: (c) => onUpdateNode(
            node.copyWith(
              payload: p.copyWith(
                tintColor: c.toARGB32(),
                tintOpacity: p.tintOpacity <= 0.01 ? 0.35 : p.tintOpacity,
              ),
            ),
          ),
        ),
        _CompactSliderRow(
          label: 'Tint %',
          value: p.tintOpacity.clamp(0.0, 1.0),
          min: 0.0,
          max: 1.0,
          readout: '${(p.tintOpacity * 100).round()}%',
          enabled: enabled,
          onChanged: (v) =>
              onUpdateNode(node.copyWith(payload: p.copyWith(tintOpacity: v))),
        ),
      ],
    );
  }

  Widget _buildModel3DCardStyle(BuildContext context, Model3DPayload p) {
    final tokens = context.appTokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _header(context, 'CARD CONTAINER'),
        const SizedBox(height: AppSpacing.xs),
        _CompactSliderRow(
          label: 'Radius',
          value: p.cornerRadius.clamp(0.0, 32.0),
          min: 0.0,
          max: 32.0,
          readout: '${p.cornerRadius.round()}px',
          enabled: enabled,
          onChanged: (v) =>
              onUpdateNode(node.copyWith(payload: p.copyWith(cornerRadius: v))),
        ),
        _colorRow(
          context,
          label: 'Card Fill',
          color: p.backgroundColor != null
              ? Color(p.backgroundColor!)
              : tokens.panelElevated,
          onPick: (c) => onUpdateNode(
            node.copyWith(payload: p.copyWith(backgroundColor: c.toARGB32())),
          ),
        ),
        _switchRow(
          context,
          label: 'Card Shadow',
          value: p.hasShadow,
          onChanged: (v) =>
              onUpdateNode(node.copyWith(payload: p.copyWith(hasShadow: v))),
        ),
      ],
    );
  }

  Widget _buildDrawingGlowStyle(BuildContext context, DrawingPayload p) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _header(context, 'STROKE GLOW'),
        const SizedBox(height: AppSpacing.xs),
        _switchRow(
          context,
          key: const ValueKey('specialist-drawing-glow'),
          label: 'Neon Glow',
          value: p.hasGlow,
          onChanged: (v) =>
              onUpdateNode(node.copyWith(payload: p.copyWith(hasGlow: v))),
        ),
        if (p.hasGlow) ...[
          _colorRow(
            context,
            label: 'Glow Color',
            color: p.glowColor ?? p.strokeColor,
            onPick: (c) =>
                onUpdateNode(node.copyWith(payload: p.copyWith(glowColor: c))),
          ),
          _CompactSliderRow(
            label: 'Blur',
            value: p.glowBlur.clamp(2.0, 36.0),
            min: 2.0,
            max: 36.0,
            readout: '${p.glowBlur.round()}px',
            enabled: enabled,
            onChanged: (v) =>
                onUpdateNode(node.copyWith(payload: p.copyWith(glowBlur: v))),
          ),
        ],
      ],
    );
  }

  Widget _buildTextGradientStyle(BuildContext context, TextPayload p) {
    final tokens = context.appTokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _header(context, 'TEXT GRADIENT'),
        const SizedBox(height: AppSpacing.xs),
        _switchRow(
          context,
          key: const ValueKey('specialist-text-gradient'),
          label: 'Gradient Fill',
          value: p.gradientEndColor != null,
          onChanged: (v) => onUpdateNode(
            node.copyWith(
              payload: v
                  ? p.copyWith(gradientEndColor: tokens.accent)
                  : p.copyWith(clearGradientEndColor: true),
            ),
          ),
        ),
        if (p.gradientEndColor != null) ...[
          _colorRow(
            context,
            label: 'End Color',
            color: p.gradientEndColor!,
            onPick: (c) => onUpdateNode(
              node.copyWith(payload: p.copyWith(gradientEndColor: c)),
            ),
          ),
          _CompactSliderRow(
            label: 'Angle',
            value: p.gradientAngle.clamp(0.0, 360.0),
            min: 0.0,
            max: 360.0,
            readout: '${p.gradientAngle.round()}°',
            enabled: enabled,
            onChanged: (v) => onUpdateNode(
              node.copyWith(payload: p.copyWith(gradientAngle: v)),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildStickyStyle(BuildContext context, StickyNotePayload p) {
    final tokens = context.appTokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _header(context, 'NOTE SURFACE'),
        const SizedBox(height: AppSpacing.xs),
        _CompactSliderRow(
          label: 'Radius',
          value: p.cornerRadius.clamp(0.0, 32.0),
          min: 0.0,
          max: 32.0,
          readout: '${p.cornerRadius.round()}px',
          enabled: enabled,
          onChanged: (v) =>
              onUpdateNode(node.copyWith(payload: p.copyWith(cornerRadius: v))),
        ),
        _CompactSliderRow(
          label: 'Border',
          value: p.borderWidth.clamp(0.0, 8.0),
          min: 0.0,
          max: 8.0,
          readout: '${p.borderWidth.round()}px',
          enabled: enabled,
          onChanged: (v) => onUpdateNode(
            node.copyWith(
              payload: p.copyWith(
                borderWidth: v,
                borderColor: p.borderColor ?? tokens.panelBorder,
              ),
            ),
          ),
        ),
        _switchRow(
          context,
          label: 'Paper Shadow',
          value: p.hasShadow,
          onChanged: (v) =>
              onUpdateNode(node.copyWith(payload: p.copyWith(hasShadow: v))),
        ),
      ],
    );
  }

  Widget _buildCodeBlockStyle(BuildContext context, CodeBlockPayload p) {
    const themes = [
      ('dark', 'Dark'),
      ('light', 'Light'),
      ('nord', 'Nord'),
      ('dracula', 'Dracula'),
      ('monokai', 'Monokai'),
      ('blueprint', 'Blueprint'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _header(context, 'CODE THEME & STYLE'),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            for (final t in themes)
              UiButton(
                key: ValueKey('specialist-code-theme-${t.$1}'),
                variant: p.codeTheme == t.$1
                    ? UiButtonVariant.primary
                    : UiButtonVariant.outline,
                size: UiButtonSize.sm,
                onPressed: enabled
                    ? () => onUpdateNode(
                        node.copyWith(payload: p.copyWith(codeTheme: t.$1)),
                      )
                    : null,
                child: Text(t.$2, style: const TextStyle(fontSize: 10.5)),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        _CompactSliderRow(
          label: 'Font',
          value: p.fontSize.clamp(8.0, 24.0),
          min: 8.0,
          max: 24.0,
          readout: '${p.fontSize.round()}px',
          enabled: enabled,
          onChanged: (v) =>
              onUpdateNode(node.copyWith(payload: p.copyWith(fontSize: v))),
        ),
        _CompactSliderRow(
          label: 'Radius',
          value: p.cornerRadius.clamp(0.0, 32.0),
          min: 0.0,
          max: 32.0,
          readout: '${p.cornerRadius.round()}px',
          enabled: enabled,
          onChanged: (v) =>
              onUpdateNode(node.copyWith(payload: p.copyWith(cornerRadius: v))),
        ),
      ],
    );
  }

  Widget _buildFlipCardStyle(BuildContext context, FlipCardPayload p) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _header(context, 'CARD STYLE'),
        const SizedBox(height: AppSpacing.xs),
        _colorRow(
          context,
          label: 'Front Fill',
          color: p.frontColor,
          onPick: (c) =>
              onUpdateNode(node.copyWith(payload: p.copyWith(frontColor: c))),
        ),
        _colorRow(
          context,
          label: 'Back Fill',
          color: p.backColor,
          onPick: (c) =>
              onUpdateNode(node.copyWith(payload: p.copyWith(backColor: c))),
        ),
        _CompactSliderRow(
          label: 'Radius',
          value: p.cornerRadius.clamp(0.0, 32.0),
          min: 0.0,
          max: 32.0,
          readout: '${p.cornerRadius.round()}px',
          enabled: enabled,
          onChanged: (v) =>
              onUpdateNode(node.copyWith(payload: p.copyWith(cornerRadius: v))),
        ),
        _CompactSliderRow(
          label: 'Font',
          value: p.fontSize.clamp(10.0, 32.0),
          min: 10.0,
          max: 32.0,
          readout: '${p.fontSize.round()}px',
          enabled: enabled,
          onChanged: (v) =>
              onUpdateNode(node.copyWith(payload: p.copyWith(fontSize: v))),
        ),
      ],
    );
  }

  Widget _buildActionButtonStyle(BuildContext context, ActionButtonPayload p) {
    final tokens = context.appTokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _header(context, 'BUTTON STYLE'),
        const SizedBox(height: AppSpacing.xs),
        _colorRow(
          context,
          label: 'Fill Color',
          color: p.accentColor,
          onPick: (c) =>
              onUpdateNode(node.copyWith(payload: p.copyWith(accentColor: c))),
        ),
        _switchRow(
          context,
          label: 'Gradient Fill',
          value: p.gradientEndColor != null,
          onChanged: (v) => onUpdateNode(
            node.copyWith(
              payload: v
                  ? p.copyWith(gradientEndColor: const Color(0xFF7C3AED))
                  : p.copyWith(clearGradientEndColor: true),
            ),
          ),
        ),
        if (p.gradientEndColor != null)
          _colorRow(
            context,
            label: 'Gradient End',
            color: p.gradientEndColor!,
            onPick: (c) => onUpdateNode(
              node.copyWith(payload: p.copyWith(gradientEndColor: c)),
            ),
          ),
        _colorRow(
          context,
          label: 'Label Color',
          color: p.textColor ?? Colors.white,
          onPick: (c) =>
              onUpdateNode(node.copyWith(payload: p.copyWith(textColor: c))),
        ),
        _CompactSliderRow(
          label: 'Radius',
          value: p.cornerRadius.clamp(0.0, 32.0),
          min: 0.0,
          max: 32.0,
          readout: '${p.cornerRadius.round()}px',
          enabled: enabled,
          onChanged: (v) =>
              onUpdateNode(node.copyWith(payload: p.copyWith(cornerRadius: v))),
        ),
        _CompactSliderRow(
          label: 'Border',
          value: p.borderWidth.clamp(0.0, 6.0),
          min: 0.0,
          max: 6.0,
          readout: '${p.borderWidth.round()}px',
          enabled: enabled,
          onChanged: (v) => onUpdateNode(
            node.copyWith(
              payload: p.copyWith(
                borderWidth: v,
                borderColor: p.borderColor ?? tokens.panelBorder,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSpinnerStyle(BuildContext context, SpinnerWheelPayload p) {
    const palettes = <(String, List<Color>)>[
      (
        'Classic',
        [
          Color(0xFF334155),
          Color(0xFF1E3A5F),
          Color(0xFF0F766E),
          Color(0xFFD97706),
          Color(0xFFBE123C),
          Color(0xFF7C3AED),
        ],
      ),
      (
        'Vibrant',
        [
          Color(0xFFEF4444),
          Color(0xFFF97316),
          Color(0xFFEAB308),
          Color(0xFF22C55E),
          Color(0xFF3B82F6),
          Color(0xFFA855F7),
        ],
      ),
      (
        'Ocean',
        [
          Color(0xFF0EA5E9),
          Color(0xFF06B6D4),
          Color(0xFF14B8A6),
          Color(0xFF2563EB),
          Color(0xFF4F46E5),
          Color(0xFF0F766E),
        ],
      ),
      (
        'Pastel',
        [
          Color(0xFFFDA4AF),
          Color(0xFFFDE047),
          Color(0xFF86EFAC),
          Color(0xFF93C5FD),
          Color(0xFFD8B4FE),
          Color(0xFFFDBA74),
        ],
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _header(context, 'WHEEL PALETTE'),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            for (final pal in palettes)
              UiButton(
                key: ValueKey(
                  'specialist-spinner-palette-${pal.$1.toLowerCase()}',
                ),
                variant: UiButtonVariant.outline,
                size: UiButtonSize.sm,
                onPressed: enabled
                    ? () => onUpdateNode(
                        node.copyWith(
                          payload: p.copyWith(segmentColors: pal.$2),
                        ),
                      )
                    : null,
                child: Text(pal.$1, style: const TextStyle(fontSize: 10.5)),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        _colorRow(
          context,
          label: 'Casing',
          color: p.backgroundColor ?? const Color(0xFF1B2330),
          onPick: (c) => onUpdateNode(
            node.copyWith(payload: p.copyWith(backgroundColor: c)),
          ),
        ),
      ],
    );
  }

  Widget _buildEmbedStyle(BuildContext context, EmbedPayload p) {
    final tokens = context.appTokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _header(context, 'EMBED CONTAINER'),
        const SizedBox(height: AppSpacing.xs),
        _switchRow(
          context,
          label: 'Frameless Mode',
          value: p.frameless,
          onChanged: (v) =>
              onUpdateNode(node.copyWith(payload: p.copyWith(frameless: v))),
        ),
        _CompactSliderRow(
          label: 'Radius',
          value: p.cornerRadius.clamp(0.0, 32.0),
          min: 0.0,
          max: 32.0,
          readout: '${p.cornerRadius.round()}px',
          enabled: enabled,
          onChanged: (v) =>
              onUpdateNode(node.copyWith(payload: p.copyWith(cornerRadius: v))),
        ),
        _CompactSliderRow(
          label: 'Border',
          value: p.borderWidth.clamp(0.0, 8.0),
          min: 0.0,
          max: 8.0,
          readout: '${p.borderWidth.round()}px',
          enabled: enabled,
          onChanged: (v) => onUpdateNode(
            node.copyWith(
              payload: p.copyWith(
                borderWidth: v,
                borderColor: p.borderColor ?? tokens.panelBorder,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildColorSwatchStyle(BuildContext context, ColorSwatchPayload p) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _header(context, 'SWATCH STYLE'),
        const SizedBox(height: AppSpacing.xs),
        _CompactSliderRow(
          label: 'Radius',
          value: p.cornerRadius.clamp(0.0, 32.0),
          min: 0.0,
          max: 32.0,
          readout: '${p.cornerRadius.round()}px',
          enabled: enabled,
          onChanged: (v) =>
              onUpdateNode(node.copyWith(payload: p.copyWith(cornerRadius: v))),
        ),
        _switchRow(
          context,
          label: 'Show Hex Label',
          value: p.showHexLabel,
          onChanged: (v) =>
              onUpdateNode(node.copyWith(payload: p.copyWith(showHexLabel: v))),
        ),
      ],
    );
  }

  Widget _buildComponentCardStyle(BuildContext context, ComponentPayload p) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _header(context, 'COMPONENT SURFACE'),
        const SizedBox(height: AppSpacing.xs),
        _colorRow(
          context,
          label: 'Background',
          color: p.backgroundColor,
          onPick: (c) => onUpdateNode(
            node.copyWith(payload: p.copyWith(backgroundColor: c)),
          ),
        ),
        _colorRow(
          context,
          label: 'Gradient End',
          color: p.backgroundGradientEnd ?? p.backgroundColor,
          onPick: (c) => onUpdateNode(
            node.copyWith(payload: p.copyWith(backgroundGradientEnd: c)),
          ),
        ),
        _switchRow(
          context,
          label: 'Drop Shadow',
          value: p.hasShadow,
          onChanged: (v) =>
              onUpdateNode(node.copyWith(payload: p.copyWith(hasShadow: v))),
        ),
      ],
    );
  }

  Widget _buildNestedBoardStyle(BuildContext context, NestedBoardPayload p) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _header(context, 'BOARD SURFACE'),
        const SizedBox(height: AppSpacing.xs),
        _colorRow(
          context,
          label: 'Gradient End',
          color: p.backgroundGradientEnd ?? p.backgroundColor,
          onPick: (c) => onUpdateNode(
            node.copyWith(payload: p.copyWith(backgroundGradientEnd: c)),
          ),
        ),
        _switchRow(
          context,
          label: 'Drop Shadow',
          value: p.hasShadow,
          onChanged: (v) =>
              onUpdateNode(node.copyWith(payload: p.copyWith(hasShadow: v))),
        ),
      ],
    );
  }

  Widget _header(BuildContext context, String text) {
    final tokens = context.appTokens;
    return Text(
      text,
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
        color: tokens.textMuted,
        fontSize: AppTypography.metadataSize,
        fontWeight: FontWeight.w700,
        letterSpacing: AppTypography.inspectorSectionLabelTracking,
      ),
    );
  }

  Widget _switchRow(
    BuildContext context, {
    Key? key,
    required String label,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    final tokens = context.appTokens;
    return Row(
      children: [
        Expanded(
          child: ExcludeSemantics(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: tokens.text,
                fontSize: 11.5,
              ),
            ),
          ),
        ),
        UiSwitch(
          key: key,
          semanticsLabel: label,
          value: value,
          onChange: enabled ? onChanged : null,
        ),
      ],
    );
  }

  Widget _colorRow(
    BuildContext context, {
    required String label,
    required Color color,
    required ValueChanged<Color> onPick,
  }) {
    final tokens = context.appTokens;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: tokens.textMuted,
                fontSize: 11,
              ),
            ),
          ),
          _MiniColorDot(color: color, enabled: enabled, onPick: onPick),
        ],
      ),
    );
  }
}

class _CompactSliderRow extends StatelessWidget {
  final Key? sliderKey;
  final String label;
  final double value;
  final double min;
  final double max;
  final String readout;
  final bool enabled;
  final ValueChanged<double> onChanged;

  const _CompactSliderRow({
    this.sliderKey,
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.readout,
    required this.enabled,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Row(
      children: [
        SizedBox(
          width: 48,
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: tokens.textMuted,
              fontSize: 10.5,
            ),
          ),
        ),
        Expanded(
          child: UiSlider(
            key: sliderKey,
            value: value.clamp(min, max),
            min: min,
            max: max,
            onChanged: enabled ? onChanged : null,
          ),
        ),
        SizedBox(
          width: 36,
          child: Text(
            readout,
            textAlign: TextAlign.right,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.mono(
              context,
              color: tokens.textMuted,
              fontSize: 10,
            ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
          ),
        ),
      ],
    );
  }
}

class _MiniColorDot extends StatelessWidget {
  final Color color;
  final bool enabled;
  final ValueChanged<Color> onPick;

  const _MiniColorDot({
    required this.color,
    required this.enabled,
    required this.onPick,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return UiPressable(
      onTap: enabled
          ? () => showDialog<Color>(
              context: context,
              builder: (dialogCtx) => ColorPickerDialog(
                dialogContext: dialogCtx,
                dialogLabel: 'Pick color',
                title: 'Pick Color',
                currentColor: color.a == 0 ? tokens.accent : color,
                onColorChanged: onPick,
              ),
            )
          : null,
      borderRadius: BorderRadius.circular(AppRadius.control),
      child: Container(
        width: 20,
        height: 20,
        decoration: BoxDecoration(
          color: color.a == 0 ? tokens.panel : color,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
        ),
        child: color.a == 0
            ? Icon(LucideIcons.slash, size: 11, color: tokens.textMuted)
            : null,
      ),
    );
  }
}
