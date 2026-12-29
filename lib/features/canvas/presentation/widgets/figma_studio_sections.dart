import 'package:flutter/material.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;

import '../../../../app/theme.dart';
import '../../../../app/widgets/ui_primitives.dart';
import '../../../../domain/models/component_payload.dart';
import '../../../../domain/models/node.dart';
import '../../../../domain/models/node_payload.dart';
import '../../domain/canvas_precision.dart';
import '../../domain/vector_path_editing.dart';
import '../../utils/frame_presets.dart';
import 'frame_preset_thumbnail.dart';

/// Compact Figma-style clickable Frame Presets panel shown in the Right Style
/// Panel when the Frame tool (F) is active and nothing is selected.
class FigmaFramePresetsPanel extends StatefulWidget {
  final ValueChanged<FramePreset> onSpawnPreset;
  final bool initialLandscape;

  const FigmaFramePresetsPanel({
    super.key,
    required this.onSpawnPreset,
    this.initialLandscape = false,
  });

  @override
  State<FigmaFramePresetsPanel> createState() => _FigmaFramePresetsPanelState();
}

class _FigmaFramePresetsPanelState extends State<FigmaFramePresetsPanel> {
  static const List<FramePresetCategory> _categories = [
    FramePresetCategory.mobile,
    FramePresetCategory.desktop,
    FramePresetCategory.tablet,
    FramePresetCategory.social,
    FramePresetCategory.presentation,
  ];

  FramePresetCategory _activeCategory = FramePresetCategory.mobile;
  late bool _landscape;

  @override
  void initState() {
    super.initState();
    _landscape = widget.initialLandscape;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final filtered = FramePresetsCatalog.presets
        .where((p) => p.category == _activeCategory)
        .toList(growable: false);

    return Column(
      key: const ValueKey('figma-frame-presets-panel'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'FRAME PRESETS',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: tokens.textMuted,
                  fontSize: AppTypography.metadataSize,
                  fontWeight: FontWeight.w700,
                  letterSpacing: AppTypography.inspectorSectionLabelTracking,
                ),
              ),
            ),
            UiIconButton(
              key: const ValueKey('figma-frame-preset-orientation'),
              icon: _landscape
                  ? LucideIcons.rectangleHorizontal
                  : LucideIcons.rectangleVertical,
              tooltip: _landscape ? 'Landscape' : 'Portrait',
              size: UiButtonSize.sm,
              selected: _landscape,
              onPressed: () => setState(() => _landscape = !_landscape),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: 4,
          runSpacing: 4,
          children: [
            for (final cat in _categories)
              UiButton(
                key: ValueKey('figma-frame-cat-${cat.name}'),
                variant: _activeCategory == cat
                    ? UiButtonVariant.primary
                    : UiButtonVariant.outline,
                size: UiButtonSize.sm,
                onPressed: () => setState(() => _activeCategory = cat),
                child: Text(cat.label, style: const TextStyle(fontSize: 10.5)),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        for (final preset in filtered)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: UiPressable(
              key: ValueKey('figma-frame-preset-${preset.id}'),
              borderRadius: BorderRadius.circular(AppRadius.control),
              onTap: () {
                final w = preset.getWidth(_landscape);
                final h = preset.getHeight(_landscape);
                widget.onSpawnPreset(
                  FramePreset(
                    id: preset.id,
                    name: preset.name,
                    category: preset.category,
                    width: w,
                    height: h,
                    icon: preset.icon,
                    description: preset.description,
                  ),
                );
              },
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: tokens.panel,
                  borderRadius: BorderRadius.circular(AppRadius.control),
                  border: Border.all(
                    color: tokens.panelBorder,
                    width: AppBorder.thin,
                  ),
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: 24,
                      height: 20,
                      child: FramePresetThumbnail(
                        preset: preset,
                        isLandscape: _landscape,
                        compact: true,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Expanded(
                      child: Text(
                        preset.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: tokens.text,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Text(
                      '${preset.getWidth(_landscape).round()}x${preset.getHeight(_landscape).round()}',
                      style: TextStyle(
                        fontSize: 10,
                        fontFamily: 'monospace',
                        color: tokens.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Compact Figma-grade Auto Layout & Frame controls for a selected Frame node:
/// Flow (Free/Row/Col/Wrap/Grid), Primary/Counter sizing (Fixed/Hug), 9-point
/// alignment grid, Gap, Padding, Clip Content, Resize to Fit, and Ungroup.
class FigmaAutoLayoutControls extends StatelessWidget {
  final CanvasNode node;
  final FramePayload payload;
  final bool hasChildren;
  final bool enabled;
  final ValueChanged<CanvasNode> onUpdateNode;
  final VoidCallback? onResizeToFit;
  final VoidCallback? onUngroupFrame;

  const FigmaAutoLayoutControls({
    super.key,
    required this.node,
    required this.payload,
    required this.hasChildren,
    required this.enabled,
    required this.onUpdateNode,
    this.onResizeToFit,
    this.onUngroupFrame,
  });

  String get _activeFlowKey {
    final flow = payload.effectiveFlow;
    if (flow == FrameFlow.grid) return 'grid';
    if (flow == FrameFlow.horizontal && payload.layoutWrap) return 'wrap';
    if (flow == FrameFlow.horizontal) return 'row';
    if (flow == FrameFlow.vertical) return 'col';
    return 'free';
  }

  void _setFlow(String key) {
    final FramePayload next = switch (key) {
      'row' => payload.copyWith(
        layoutDirection: AutoLayoutDirection.horizontal,
        flow: FrameFlow.horizontal,
        hasExplicitFlow: true,
        layoutWrap: false,
      ),
      'col' => payload.copyWith(
        layoutDirection: AutoLayoutDirection.vertical,
        flow: FrameFlow.vertical,
        hasExplicitFlow: true,
        layoutWrap: false,
      ),
      'wrap' => payload.copyWith(
        layoutDirection: AutoLayoutDirection.horizontal,
        flow: FrameFlow.horizontal,
        hasExplicitFlow: true,
        layoutWrap: true,
      ),
      'grid' => payload.copyWith(
        layoutDirection: AutoLayoutDirection.none,
        flow: FrameFlow.grid,
        hasExplicitFlow: true,
        layoutWrap: false,
      ),
      _ => payload.copyWith(
        layoutDirection: AutoLayoutDirection.none,
        flow: FrameFlow.freeform,
        hasExplicitFlow: true,
        layoutWrap: false,
      ),
    };
    onUpdateNode(node.copyWith(payload: next));
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final activeFlow = _activeFlowKey;
    final isFlex =
        activeFlow == 'row' || activeFlow == 'col' || activeFlow == 'wrap';
    final isHorizontal = activeFlow != 'col';

    return Column(
      key: const ValueKey('figma-auto-layout-controls'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'AUTO LAYOUT',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: tokens.textMuted,
                  fontSize: AppTypography.metadataSize,
                  fontWeight: FontWeight.w700,
                  letterSpacing: AppTypography.inspectorSectionLabelTracking,
                ),
              ),
            ),
            if (isFlex)
              Text(
                'Shift+A',
                style: TextStyle(
                  fontSize: 9.5,
                  fontFamily: 'monospace',
                  color: tokens.textMuted,
                ),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: 4,
          runSpacing: 4,
          children: [
            for (final entry in const [
              ('free', 'Free'),
              ('row', 'Row'),
              ('col', 'Col'),
              ('wrap', 'Wrap'),
              ('grid', 'Grid'),
            ])
              UiButton(
                key: ValueKey('figma-al-flow-${entry.$1}'),
                variant: activeFlow == entry.$1
                    ? UiButtonVariant.primary
                    : UiButtonVariant.outline,
                size: UiButtonSize.sm,
                onPressed: enabled ? () => _setFlow(entry.$1) : null,
                child: Text(entry.$2, style: const TextStyle(fontSize: 10.5)),
              ),
          ],
        ),
        if (isFlex) ...[
          const SizedBox(height: AppSpacing.sm),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 3x3 Figma Alignment Matrix
              _AlignmentMatrix3x3(
                primaryAlign: payload.layoutAlign,
                counterAlign: payload.counterAxisAlign,
                isHorizontal: isHorizontal,
                enabled: enabled,
                onSelected: (primary, counter) {
                  onUpdateNode(
                    node.copyWith(
                      payload: payload.copyWith(
                        layoutAlign: primary,
                        counterAxisAlign: counter,
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _SizingToggleRow(
                      keyPrefix: 'figma-al-w',
                      label: 'W',
                      isHug: isHorizontal
                          ? payload.primaryAxisSizingMode ==
                                AutoLayoutSizingMode.hug
                          : payload.counterAxisSizingMode ==
                                AutoLayoutSizingMode.hug,
                      enabled: enabled && !(isHorizontal && payload.layoutWrap),
                      onToggle: (hug) {
                        final mode = hug
                            ? AutoLayoutSizingMode.hug
                            : AutoLayoutSizingMode.fixed;
                        onUpdateNode(
                          node.copyWith(
                            payload: isHorizontal
                                ? payload.copyWith(primaryAxisSizingMode: mode)
                                : payload.copyWith(counterAxisSizingMode: mode),
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 4),
                    _SizingToggleRow(
                      keyPrefix: 'figma-al-h',
                      label: 'H',
                      isHug: isHorizontal
                          ? payload.counterAxisSizingMode ==
                                AutoLayoutSizingMode.hug
                          : payload.primaryAxisSizingMode ==
                                AutoLayoutSizingMode.hug,
                      enabled: enabled,
                      onToggle: (hug) {
                        final mode = hug
                            ? AutoLayoutSizingMode.hug
                            : AutoLayoutSizingMode.fixed;
                        onUpdateNode(
                          node.copyWith(
                            payload: isHorizontal
                                ? payload.copyWith(counterAxisSizingMode: mode)
                                : payload.copyWith(primaryAxisSizingMode: mode),
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 4),
                    UiButton(
                      key: const ValueKey('figma-al-space-between'),
                      variant:
                          payload.layoutAlign == AutoLayoutAlign.spaceBetween
                          ? UiButtonVariant.primary
                          : UiButtonVariant.outline,
                      size: UiButtonSize.sm,
                      onPressed: enabled
                          ? () => onUpdateNode(
                              node.copyWith(
                                payload: payload.copyWith(
                                  layoutAlign:
                                      payload.layoutAlign ==
                                          AutoLayoutAlign.spaceBetween
                                      ? AutoLayoutAlign.start
                                      : AutoLayoutAlign.spaceBetween,
                                ),
                              ),
                            )
                          : null,
                      child: const Text(
                        'Space Between',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 10),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          _CompactStepperSlider(
            sliderKey: const ValueKey('figma-al-gap'),
            label: 'Gap',
            value: payload.itemSpacing.clamp(0.0, 96.0),
            max: 96.0,
            enabled: enabled,
            onChanged: (v) => onUpdateNode(
              node.copyWith(
                payload: payload.copyWith(itemSpacing: v.roundToDouble()),
              ),
            ),
          ),
          _CompactStepperSlider(
            sliderKey: const ValueKey('figma-al-pad-x'),
            label: 'Pad X',
            value: payload.paddingLeft.clamp(0.0, 96.0),
            max: 96.0,
            enabled: enabled,
            onChanged: (v) {
              final r = v.roundToDouble();
              onUpdateNode(
                node.copyWith(
                  payload: payload.copyWith(paddingLeft: r, paddingRight: r),
                ),
              );
            },
          ),
          _CompactStepperSlider(
            sliderKey: const ValueKey('figma-al-pad-y'),
            label: 'Pad Y',
            value: payload.paddingTop.clamp(0.0, 96.0),
            max: 96.0,
            enabled: enabled,
            onChanged: (v) {
              final r = v.roundToDouble();
              onUpdateNode(
                node.copyWith(
                  payload: payload.copyWith(paddingTop: r, paddingBottom: r),
                ),
              );
            },
          ),
        ],
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: 4,
          runSpacing: 4,
          children: [
            if (hasChildren && onResizeToFit != null)
              UiButton(
                key: const ValueKey('figma-frame-resize-to-fit'),
                variant: UiButtonVariant.outline,
                size: UiButtonSize.sm,
                prefix: const Icon(LucideIcons.minimize2, size: 12),
                onPressed: enabled ? onResizeToFit : null,
                child: const Text(
                  'Resize to Fit',
                  style: TextStyle(fontSize: 10.5),
                ),
              ),
            if (onUngroupFrame != null)
              UiButton(
                key: const ValueKey('figma-frame-ungroup'),
                variant: UiButtonVariant.outline,
                size: UiButtonSize.sm,
                prefix: const Icon(LucideIcons.ungroup, size: 12),
                onPressed: enabled ? onUngroupFrame : null,
                child: const Text('Ungroup', style: TextStyle(fontSize: 10.5)),
              ),
          ],
        ),
      ],
    );
  }
}

/// Compact bar shown when a selected child lives inside an Auto Layout Frame
/// so the user can toggle Fill Container width/height just like Figma.
class FigmaChildAutoLayoutSizingBar extends StatelessWidget {
  final CanvasNode node;
  final bool enabled;
  final ValueChanged<CanvasNode> onUpdateNode;

  const FigmaChildAutoLayoutSizingBar({
    super.key,
    required this.node,
    required this.enabled,
    required this.onUpdateNode,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final c = node.constraints;
    final fillW = c?.fillHorizontal ?? false;
    final fillH = c?.fillVertical ?? false;

    return Column(
      key: const ValueKey('figma-child-al-sizing'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'AUTO LAYOUT CHILD',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: tokens.textMuted,
            fontSize: AppTypography.metadataSize,
            fontWeight: FontWeight.w700,
            letterSpacing: AppTypography.inspectorSectionLabelTracking,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Row(
          children: [
            Expanded(
              child: UiButton(
                key: const ValueKey('figma-child-fill-w'),
                variant: fillW
                    ? UiButtonVariant.primary
                    : UiButtonVariant.outline,
                size: UiButtonSize.sm,
                onPressed: enabled
                    ? () => onUpdateNode(
                        node.copyWith(
                          constraints: (c ?? const CanvasNodeConstraints())
                              .copyWith(fillHorizontal: !fillW),
                        ),
                      )
                    : null,
                child: Text(
                  fillW ? 'W: Fill' : 'W: Fixed',
                  style: const TextStyle(fontSize: 10.5),
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
            Expanded(
              child: UiButton(
                key: const ValueKey('figma-child-fill-h'),
                variant: fillH
                    ? UiButtonVariant.primary
                    : UiButtonVariant.outline,
                size: UiButtonSize.sm,
                onPressed: enabled
                    ? () => onUpdateNode(
                        node.copyWith(
                          constraints: (c ?? const CanvasNodeConstraints())
                              .copyWith(fillVertical: !fillH),
                        ),
                      )
                    : null,
                child: Text(
                  fillH ? 'H: Fill' : 'H: Fixed',
                  style: const TextStyle(fontSize: 10.5),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Figma-style multi-selection bar: Frame Selection, Auto Layout, Create
/// Component, and Boolean Operations (Union, Subtract, Intersect, Exclude)
/// whenever 2+ shapes or vectors are selected.
class FigmaMultiSelectActionsBar extends StatelessWidget {
  final bool enabled;
  final bool supportsBoolean;
  final VoidCallback? onFrameSelection;
  final VoidCallback? onAddAutoLayout;
  final VoidCallback? onCreateComponent;
  final ValueChanged<VectorBooleanOperation>? onBooleanOp;
  final VoidCallback? onFlattenToVector;

  const FigmaMultiSelectActionsBar({
    super.key,
    required this.enabled,
    required this.supportsBoolean,
    this.onFrameSelection,
    this.onAddAutoLayout,
    this.onCreateComponent,
    this.onBooleanOp,
    this.onFlattenToVector,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Column(
      key: const ValueKey('figma-multi-select-actions'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'STRUCTURE & COMBINE',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: tokens.textMuted,
            fontSize: AppTypography.metadataSize,
            fontWeight: FontWeight.w700,
            letterSpacing: AppTypography.inspectorSectionLabelTracking,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: 4,
          runSpacing: 4,
          children: [
            if (onFrameSelection != null)
              UiButton(
                key: const ValueKey('figma-multi-frame-selection'),
                variant: UiButtonVariant.outline,
                size: UiButtonSize.sm,
                prefix: const Icon(LucideIcons.frame, size: 12),
                onPressed: enabled ? onFrameSelection : null,
                child: const Text('Frame', style: TextStyle(fontSize: 10.5)),
              ),
            if (onAddAutoLayout != null)
              UiButton(
                key: const ValueKey('figma-multi-auto-layout'),
                variant: UiButtonVariant.outline,
                size: UiButtonSize.sm,
                prefix: const Icon(LucideIcons.layoutList, size: 12),
                onPressed: enabled ? onAddAutoLayout : null,
                child: const Text(
                  'Auto Layout',
                  style: TextStyle(fontSize: 10.5),
                ),
              ),
            if (onCreateComponent != null)
              UiButton(
                key: const ValueKey('figma-multi-create-component'),
                variant: UiButtonVariant.outline,
                size: UiButtonSize.sm,
                prefix: const Icon(LucideIcons.component, size: 12),
                onPressed: enabled ? onCreateComponent : null,
                child: const Text(
                  'Component',
                  style: TextStyle(fontSize: 10.5),
                ),
              ),
          ],
        ),
        if (supportsBoolean && onBooleanOp != null) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(
            'BOOLEAN GROUPS',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: tokens.textMuted,
              fontSize: AppTypography.metadataSize,
              fontWeight: FontWeight.w700,
              letterSpacing: AppTypography.inspectorSectionLabelTracking,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              for (final op in const [
                (VectorBooleanOperation.union, 'Union', 'union'),
                (VectorBooleanOperation.difference, 'Subtract', 'subtract'),
                (VectorBooleanOperation.intersect, 'Intersect', 'intersect'),
                (VectorBooleanOperation.xor, 'Exclude', 'exclude'),
              ])
                UiButton(
                  key: ValueKey('figma-boolean-${op.$3}'),
                  variant: UiButtonVariant.outline,
                  size: UiButtonSize.sm,
                  onPressed: enabled ? () => onBooleanOp!(op.$1) : null,
                  child: Text(op.$2, style: const TextStyle(fontSize: 10.5)),
                ),
              if (onFlattenToVector != null)
                UiButton(
                  key: const ValueKey('figma-boolean-flatten'),
                  variant: UiButtonVariant.outline,
                  size: UiButtonSize.sm,
                  onPressed: enabled ? onFlattenToVector : null,
                  child: const Text(
                    'Flatten',
                    style: TextStyle(fontSize: 10.5),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

/// Figma-style Component Master & Instance lifecycle card for the Right Style
/// Panel with purple diamond identity badge, variant selector, Create Instance,
/// Go to Main, Detach Instance (Ctrl+Alt+B), Reset Overrides, and Push to Main.
class FigmaComponentLifecycleCard extends StatelessWidget {
  final CanvasNode node;
  final ComponentPayload payload;
  final bool enabled;
  final VoidCallback? onEditComponent;
  final VoidCallback? onCreateInstance;
  final VoidCallback? onGoToMain;
  final VoidCallback? onDetachInstance;
  final VoidCallback? onResetOverrides;
  final VoidCallback? onPushToMain;
  final ValueChanged<String>? onSelectVariant;

  const FigmaComponentLifecycleCard({
    super.key,
    required this.node,
    required this.payload,
    required this.enabled,
    this.onEditComponent,
    this.onCreateInstance,
    this.onGoToMain,
    this.onDetachInstance,
    this.onResetOverrides,
    this.onPushToMain,
    this.onSelectVariant,
  });

  static const Color _componentPurple = Color(0xFF9333EA);

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final activeVariantId =
        payload.variantId ??
        payload.resolveVariant()?.id ??
        (payload.variants.isNotEmpty ? payload.variants.first.id : null);

    return Container(
      key: const ValueKey('figma-component-lifecycle-card'),
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: _componentPurple.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(AppRadius.control),
        border: Border.all(
          color: _componentPurple.withValues(alpha: 0.28),
          width: AppBorder.thin,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(
                payload.isMaster ? LucideIcons.component : LucideIcons.diamond,
                size: 13,
                color: _componentPurple,
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text(
                  payload.componentName.isNotEmpty
                      ? payload.componentName
                      : 'Component',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: tokens.text,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                decoration: BoxDecoration(
                  color: _componentPurple.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  payload.isMaster ? 'MAIN' : 'INSTANCE',
                  style: const TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
                    color: _componentPurple,
                    letterSpacing: 0.4,
                  ),
                ),
              ),
            ],
          ),
          if (payload.variants.isNotEmpty && onSelectVariant != null) ...[
            const SizedBox(height: AppSpacing.xs),
            Row(
              children: [
                Text(
                  'Variant',
                  style: TextStyle(fontSize: 10.5, color: tokens.textMuted),
                ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: UiSelect<String>(
                    key: const ValueKey('figma-component-variant-select'),
                    value: activeVariantId,
                    enabled: enabled,
                    items: {for (final v in payload.variants) v.name: v.id},
                    onChanged: (next) {
                      if (next != null) onSelectVariant!(next);
                    },
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              if (onEditComponent != null)
                UiButton(
                  key: const ValueKey('figma-component-edit'),
                  variant: UiButtonVariant.outline,
                  size: UiButtonSize.sm,
                  prefix: const Icon(LucideIcons.slidersHorizontal, size: 12),
                  onPressed: enabled ? onEditComponent : null,
                  child: const Text('Props', style: TextStyle(fontSize: 10.5)),
                ),
              if (payload.isMaster && onCreateInstance != null)
                UiButton(
                  key: const ValueKey('figma-component-create-instance'),
                  variant: UiButtonVariant.primary,
                  size: UiButtonSize.sm,
                  prefix: const Icon(LucideIcons.copy, size: 12),
                  onPressed: enabled ? onCreateInstance : null,
                  child: const Text(
                    'Create Instance',
                    style: TextStyle(fontSize: 10.5),
                  ),
                ),
              if (!payload.isMaster && onGoToMain != null)
                UiButton(
                  key: const ValueKey('figma-component-go-to-main'),
                  variant: UiButtonVariant.outline,
                  size: UiButtonSize.sm,
                  prefix: const Icon(LucideIcons.externalLink, size: 12),
                  onPressed: onGoToMain,
                  child: const Text(
                    'Go to Main',
                    style: TextStyle(fontSize: 10.5),
                  ),
                ),
              if (!payload.isMaster && onDetachInstance != null)
                UiButton(
                  key: const ValueKey('figma-component-detach'),
                  variant: UiButtonVariant.outline,
                  size: UiButtonSize.sm,
                  prefix: const Icon(LucideIcons.unlink, size: 12),
                  onPressed: enabled ? onDetachInstance : null,
                  child: const Text('Detach', style: TextStyle(fontSize: 10.5)),
                ),
              if (!payload.isMaster && onResetOverrides != null)
                UiButton(
                  key: const ValueKey('figma-component-reset'),
                  variant: UiButtonVariant.outline,
                  size: UiButtonSize.sm,
                  prefix: const Icon(LucideIcons.rotateCcw, size: 12),
                  onPressed: enabled ? onResetOverrides : null,
                  child: const Text('Reset', style: TextStyle(fontSize: 10.5)),
                ),
              if (!payload.isMaster && onPushToMain != null)
                UiButton(
                  key: const ValueKey('figma-component-push-main'),
                  variant: UiButtonVariant.outline,
                  size: UiButtonSize.sm,
                  prefix: const Icon(LucideIcons.arrowUpRight, size: 12),
                  onPressed: enabled ? onPushToMain : null,
                  child: const Text(
                    'Push to Main',
                    style: TextStyle(fontSize: 10.5),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AlignmentMatrix3x3 extends StatelessWidget {
  final AutoLayoutAlign primaryAlign;
  final AutoLayoutAlign counterAlign;
  final bool isHorizontal;
  final bool enabled;
  final void Function(AutoLayoutAlign primary, AutoLayoutAlign counter)
  onSelected;

  const _AlignmentMatrix3x3({
    required this.primaryAlign,
    required this.counterAlign,
    required this.isHorizontal,
    required this.enabled,
    required this.onSelected,
  });

  static const List<AutoLayoutAlign> _stops = [
    AutoLayoutAlign.start,
    AutoLayoutAlign.center,
    AutoLayoutAlign.end,
  ];

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Container(
      width: 66,
      height: 66,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: tokens.panel,
        borderRadius: BorderRadius.circular(AppRadius.control),
        border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          for (var row = 0; row < 3; row++)
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (var col = 0; col < 3; col++)
                  _buildCell(context, tokens, row: row, col: col),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildCell(
    BuildContext context,
    AppTokens tokens, {
    required int row,
    required int col,
  }) {
    final primary = isHorizontal ? _stops[col] : _stops[row];
    final counter = isHorizontal ? _stops[row] : _stops[col];
    final active = primaryAlign == primary && counterAlign == counter;
    return UiPressable(
      key: ValueKey('figma-al-align-$row-$col'),
      borderRadius: BorderRadius.circular(3),
      onTap: enabled ? () => onSelected(primary, counter) : null,
      child: Container(
        width: 17,
        height: 17,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active
              ? tokens.accent.withValues(alpha: 0.16)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(3),
        ),
        child: Container(
          width: active ? 7 : 4,
          height: active ? 7 : 4,
          decoration: BoxDecoration(
            color: active
                ? tokens.accent
                : tokens.textMuted.withValues(alpha: 0.55),
            borderRadius: BorderRadius.circular(active ? 2 : 99),
          ),
        ),
      ),
    );
  }
}

class _SizingToggleRow extends StatelessWidget {
  final String keyPrefix;
  final String label;
  final bool isHug;
  final bool enabled;
  final ValueChanged<bool> onToggle;

  const _SizingToggleRow({
    required this.keyPrefix,
    required this.label,
    required this.isHug,
    required this.enabled,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Row(
      children: [
        SizedBox(
          width: 14,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: tokens.textMuted,
            ),
          ),
        ),
        const SizedBox(width: 4),
        Expanded(
          child: UiButton(
            key: ValueKey('$keyPrefix-toggle'),
            variant: isHug ? UiButtonVariant.primary : UiButtonVariant.outline,
            size: UiButtonSize.sm,
            onPressed: enabled ? () => onToggle(!isHug) : null,
            child: Text(
              isHug ? 'Hug' : 'Fixed',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 10),
            ),
          ),
        ),
      ],
    );
  }
}

class _CompactStepperSlider extends StatelessWidget {
  final Key sliderKey;
  final String label;
  final double value;
  final double max;
  final bool enabled;
  final ValueChanged<double> onChanged;

  const _CompactStepperSlider({
    required this.sliderKey,
    required this.label,
    required this.value,
    required this.max,
    required this.enabled,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Row(
        children: [
          SizedBox(
            width: 38,
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 10.5, color: tokens.textMuted),
            ),
          ),
          Expanded(
            child: UiSlider(
              key: sliderKey,
              value: value.clamp(0.0, max),
              min: 0.0,
              max: max,
              onChanged: enabled ? onChanged : null,
            ),
          ),
          SizedBox(
            width: 28,
            child: Text(
              '${value.round()}',
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 10,
                fontFamily: 'monospace',
                color: tokens.textMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
