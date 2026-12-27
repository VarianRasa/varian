import 'dart:math' as math;

import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:varian/app/responsive.dart';
import 'package:flutter/material.dart';
import 'package:mix/mix.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_brush_library_picker.dart';
import 'package:varian/features/drawing_paper/domain/models/brush_engine_config.dart';
import 'package:varian/features/drawing_paper/domain/models/krita_brush_catalog.dart';
import 'package:varian/features/drawing_paper/domain/models/manga_frame.dart';
import 'package:varian/features/drawing_paper/domain/models/ruler_guide.dart';
import 'package:varian/features/drawing_paper/domain/models/selection_mask.dart';
import 'package:varian/features/drawing_paper/domain/services/brush_engines/native_bridge/native_engine_runtime.dart';
import 'package:varian/features/drawing_paper/domain/services/brush_engines/unified_brush_engine.dart';
import 'package:varian/features/drawing_paper/domain/services/transform_warp_service.dart';
import 'package:varian/features/drawing_paper/presentation/studio/widgets/brush_studio_dialog.dart';
import 'package:varian/features/drawing_paper/presentation/widgets/krita_brush_picker.dart';
import 'package:varian/features/drawing_paper/state/drawing_paper_provider.dart';

class StudioBrushSettingsBar extends ConsumerWidget {
  final DrawingPaperPayload initialPayload;

  const StudioBrushSettingsBar({super.key, required this.initialPayload});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(drawingStudioProviderFamily(initialPayload));
    final notifier = ref.read(
      drawingStudioProviderFamily(initialPayload).notifier,
    );
    final tokens = context.appTokens;
    final compact = AppResponsive.isCompact(context);
    final hasLabeledSelect =
        state.activeTool == StudioTool.shapes ||
        state.activeTool == StudioTool.selection ||
        state.activeTool == StudioTool.ruler ||
        state.activeTool == StudioTool.speechBalloon;

    return MixScope.inherit(
      colors: AppMixTokens.colors(tokens),
      child: SizedBox(
        height: hasLabeledSelect ? 72 : 60,
        child: Box(
          style: BoxStyler()
              .color(AppMixTokens.panelElevated())
              .borderBottom(color: tokens.panelBorder, width: AppBorder.thin),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            child: Row(
              children: [
                _StudioBrushPreviewPicker(
                  activeBrush: state.activeBrush,
                  activeEngineConfig: state.activeEngineConfig,
                  customPresets: state.customBrushPresets,
                  inkColor: state.primaryColor,
                  brushSize: state.brushSize,
                  width: compact ? 136 : 164,
                  onSelected: notifier.setBrush,
                  onSelectEnginePreset: notifier.setEngineConfig,
                ),
                const SizedBox(width: AppSpacing.xs),
                UiButton(
                  key: const ValueKey('studio-open-brush-studio'),
                  size: UiButtonSize.sm,
                  variant: state.activeEngineConfig != null
                      ? UiButtonVariant.primary
                      : UiButtonVariant.outline,
                  prefix: const Icon(
                    shadcn.LucideIcons.slidersHorizontal,
                    size: 14,
                  ),
                  onPressed: () => showBrushStudioDialog(
                    context,
                    initialPayload: initialPayload,
                  ),
                  child: Text(compact ? 'Studio' : 'Brush Studio'),
                ),
                const SizedBox(width: AppSpacing.xs),
                UiIconButton(
                  key: const ValueKey('studio-toggle-palm-rejection'),
                  icon: state.stylusSettings.palmRejection
                      ? shadcn.LucideIcons.penTool
                      : shadcn.LucideIcons.hand,
                  tooltip: state.stylusSettings.palmRejection
                      ? 'Stylus-only mode (palm rejection ON)'
                      : 'Touch & stylus draw enabled',
                  onPressed: () => notifier.updateStylusSettings(
                    state.stylusSettings.copyWith(
                      palmRejection: !state.stylusSettings.palmRejection,
                    ),
                  ),
                ),
                _StudioDivider(color: tokens.panelBorder),
                if (state.activeTool == StudioTool.shapes) ...[
                  SizedBox(
                    width: compact ? 128 : 150,
                    child: UiSelect<ShapeKind>(
                      items: const {
                        'Line': ShapeKind.line,
                        'Rectangle': ShapeKind.rectangle,
                        'Rounded Rectangle': ShapeKind.roundedRectangle,
                        'Ellipse': ShapeKind.ellipse,
                        'Polygon': ShapeKind.polygon,
                        'Star': ShapeKind.star,
                        'Arrow': ShapeKind.arrow,
                      },
                      value: state.activeShapeKind,
                      label: 'SHAPE',
                      onChanged: (kind) {
                        if (kind != null) notifier.setShapeKind(kind);
                      },
                    ),
                  ),
                  _StudioDivider(color: tokens.panelBorder),
                ],
                if (state.activeTool == StudioTool.selection) ...[
                  SizedBox(
                    width: compact ? 108 : 132,
                    child: UiSelect<SelectionToolType>(
                      items: const {
                        'Rectangle': SelectionToolType.rectangle,
                        'Ellipse': SelectionToolType.ellipse,
                        'Lasso': SelectionToolType.lasso,
                        'Magic Wand': SelectionToolType.magicWand,
                      },
                      value: state.activeSelectionTool,
                      label: 'SELECT',
                      onChanged: (tool) {
                        if (tool != null) notifier.setSelectionTool(tool);
                      },
                    ),
                  ),
                  SizedBox(
                    width: compact ? 96 : 110,
                    child: UiSelect<SelectionOperation>(
                      items: const {
                        'Replace': SelectionOperation.replace,
                        'Add': SelectionOperation.add,
                        'Subtract': SelectionOperation.subtract,
                        'Intersect': SelectionOperation.intersect,
                      },
                      value: state.activeSelectionOp,
                      label: 'MODE',
                      onChanged: (mode) {
                        if (mode != null) notifier.setSelectionOperation(mode);
                      },
                    ),
                  ),
                  if (state.activeSelectionTool == SelectionToolType.magicWand)
                    _StudioSlider(
                      label: 'Tol',
                      valueLabel: '${state.selectionTolerance.round()}',
                      value: state.selectionTolerance,
                      min: 1,
                      max: 160,
                      color: tokens.accent,
                      width: 68,
                      onChanged: notifier.setSelectionTolerance,
                    ),
                  if (state.selection != null &&
                      state.selection!.isNotEmpty) ...[
                    UiButton(
                      key: const ValueKey('studio-fill-selection-btn'),
                      size: UiButtonSize.sm,
                      variant: UiButtonVariant.secondary,
                      onPressed: notifier.fillActiveSelection,
                      child: const Text('Fill'),
                    ),
                    UiButton(
                      key: const ValueKey('studio-expand-selection-btn'),
                      size: UiButtonSize.sm,
                      variant: UiButtonVariant.outline,
                      onPressed: () => notifier.expandSelection(4.0),
                      child: const Text('+4px'),
                    ),
                    UiButton(
                      key: const ValueKey('studio-contract-selection-btn'),
                      size: UiButtonSize.sm,
                      variant: UiButtonVariant.outline,
                      onPressed: () => notifier.contractSelection(4.0),
                      child: const Text('-4px'),
                    ),
                    _StudioSlider(
                      label: 'Feather',
                      valueLabel: '${state.selection!.featherRadius.round()}px',
                      value: state.selection!.featherRadius.clamp(0.0, 24.0),
                      min: 0,
                      max: 24,
                      color: tokens.accent,
                      width: 68,
                      onChanged: notifier.setSelectionFeather,
                    ),
                    UiButton(
                      size: UiButtonSize.sm,
                      variant: UiButtonVariant.ghost,
                      onPressed: notifier.invertSelection,
                      child: const Text('Invert'),
                    ),
                    UiButton(
                      size: UiButtonSize.sm,
                      variant: UiButtonVariant.ghost,
                      onPressed: notifier.clearSelection,
                      child: const Text('Clear'),
                    ),
                  ],
                  _StudioDivider(color: tokens.panelBorder),
                ],
                if (state.activeTool == StudioTool.bucketFill) ...[
                  _StudioSlider(
                    label: 'Tol',
                    valueLabel: '${state.selectionTolerance.round()}',
                    value: state.selectionTolerance,
                    min: 1,
                    max: 160,
                    color: tokens.accent,
                    width: 72,
                    onChanged: notifier.setSelectionTolerance,
                  ),
                  _StudioDivider(color: tokens.panelBorder),
                ],
                if (state.activeTool == StudioTool.gradient) ...[
                  UiButton(
                    size: UiButtonSize.sm,
                    variant: !state.gradientRadial
                        ? UiButtonVariant.primary
                        : UiButtonVariant.outline,
                    onPressed: () => notifier.setGradientRadial(false),
                    child: const Text('Linear'),
                  ),
                  const SizedBox(width: 4),
                  UiButton(
                    size: UiButtonSize.sm,
                    variant: state.gradientRadial
                        ? UiButtonVariant.primary
                        : UiButtonVariant.outline,
                    onPressed: () => notifier.setGradientRadial(true),
                    child: const Text('Radial'),
                  ),
                  const SizedBox(width: 4),
                  UiButton(
                    size: UiButtonSize.sm,
                    variant: state.gradientToTransparent
                        ? UiButtonVariant.primary
                        : UiButtonVariant.outline,
                    onPressed: () => notifier.setGradientToTransparent(
                      !state.gradientToTransparent,
                    ),
                    child: Text(
                      state.gradientToTransparent ? 'To Clear' : '2-Color',
                    ),
                  ),
                  _StudioDivider(color: tokens.panelBorder),
                ],
                if (state.activeTool == StudioTool.liquify) ...[
                  for (final mode in LiquifyBrushMode.values)
                    Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: UiButton(
                        key: ValueKey('liquify-mode-${mode.name}'),
                        size: UiButtonSize.sm,
                        variant: state.liquifyMode == mode
                            ? UiButtonVariant.primary
                            : UiButtonVariant.outline,
                        onPressed: () => notifier.setLiquifyMode(mode),
                        child: Text(mode.label),
                      ),
                    ),
                  _StudioSlider(
                    label: 'Power',
                    valueLabel: '${(state.liquifyStrength * 100).round()}%',
                    value: state.liquifyStrength,
                    min: 0.1,
                    max: 1.0,
                    color: tokens.accent,
                    width: 72,
                    onChanged: notifier.setLiquifyStrength,
                  ),
                  _StudioDivider(color: tokens.panelBorder),
                ],
                if (state.activeTool == StudioTool.transform) ...[
                  for (final (mode, label) in const [
                    (StudioTransformMode.free, 'Free'),
                    (StudioTransformMode.perspective, 'Perspective'),
                    (StudioTransformMode.meshWarp, 'Mesh Warp'),
                  ])
                    Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: UiButton(
                        key: ValueKey('transform-mode-${mode.name}'),
                        size: UiButtonSize.sm,
                        variant: state.transformMode == mode
                            ? UiButtonVariant.primary
                            : UiButtonVariant.outline,
                        onPressed: () => notifier.setTransformMode(mode),
                        child: Text(label),
                      ),
                    ),
                  UiIconButton(
                    icon: shadcn.LucideIcons.flipHorizontal2,
                    tooltip: 'Flip active layer horizontally',
                    size: UiButtonSize.sm,
                    onPressed: () => notifier.flipActiveLayer(horizontal: true),
                  ),
                  UiIconButton(
                    icon: shadcn.LucideIcons.flipVertical2,
                    tooltip: 'Flip active layer vertically',
                    size: UiButtonSize.sm,
                    onPressed: () =>
                        notifier.flipActiveLayer(horizontal: false),
                  ),
                  _StudioDivider(color: tokens.panelBorder),
                ],
                if (state.activeTool == StudioTool.itemSelection) ...[
                  UiIconButton(
                    icon: shadcn.LucideIcons.crosshair,
                    tooltip: 'Select all items',
                    onPressed: notifier.selectAllItems,
                  ),
                  UiIconButton(
                    icon: shadcn.LucideIcons.copy,
                    tooltip: 'Copy selected items',
                    onPressed: notifier.copySelectedItems,
                  ),
                  UiIconButton(
                    icon: shadcn.LucideIcons.scissors,
                    tooltip: 'Cut selected items',
                    onPressed: notifier.cutSelectedItems,
                  ),
                  UiIconButton(
                    icon: shadcn.LucideIcons.chevronUp,
                    tooltip: 'Duplicate selected items',
                    onPressed: notifier.duplicateSelectedItems,
                  ),
                  UiIconButton(
                    icon: shadcn.LucideIcons.clipboard,
                    tooltip: 'Paste items',
                    onPressed: state.itemClipboard.isEmpty
                        ? null
                        : notifier.pasteSelectedItems,
                  ),
                  UiIconButton(
                    icon: shadcn.LucideIcons.trash2,
                    tooltip: 'Delete selected items',
                    onPressed: notifier.deleteSelectedItems,
                  ),
                  _StudioDivider(color: tokens.panelBorder),
                ],
                if (state.activeTool == StudioTool.ruler) ...[
                  SizedBox(
                    width: compact ? 128 : 150,
                    child: UiSelect<RulerType>(
                      items: const {
                        'Straight': RulerType.straight,
                        'Circular': RulerType.circular,
                        'Radial Focus': RulerType.radialFocus,
                        'Symmetry': RulerType.symmetryMirror,
                        '1-Point Perspective': RulerType.perspective1Point,
                        '2-Point Perspective': RulerType.perspective2Point,
                        '3-Point Perspective': RulerType.perspective3Point,
                      },
                      value: state.activeRulerType,
                      label: 'RULER',
                      onChanged: (type) {
                        if (type != null) notifier.setRulerType(type);
                      },
                    ),
                  ),
                  if (state.activeRulerType == RulerType.symmetryMirror) ...[
                    const SizedBox(width: AppSpacing.xs),
                    for (final slices in const [2, 4, 6, 8, 12, 16])
                      Padding(
                        padding: const EdgeInsets.only(right: 2),
                        child: UiButton(
                          size: UiButtonSize.sm,
                          variant: state.symmetrySlices == slices
                              ? UiButtonVariant.primary
                              : UiButtonVariant.outline,
                          onPressed: () =>
                              notifier.updateSymmetrySlices(slices),
                          child: Text('$slices'),
                        ),
                      ),
                  ],
                  if (state.rulers.isNotEmpty) ...[
                    const SizedBox(width: AppSpacing.xs),
                    UiButton(
                      size: UiButtonSize.sm,
                      variant: UiButtonVariant.ghost,
                      onPressed: notifier.clearRulers,
                      child: const Text('Clear'),
                    ),
                  ],
                  _StudioDivider(color: tokens.panelBorder),
                ],
                if (state.activeTool == StudioTool.speechBalloon) ...[
                  SizedBox(
                    width: compact ? 116 : 135,
                    child: UiSelect<SpeechBalloonType>(
                      items: const {
                        'Speech Oval': SpeechBalloonType.speechOval,
                        'Thought Cloud': SpeechBalloonType.thoughtCloud,
                        'Shout': SpeechBalloonType.shoutExplosion,
                        'Whisper': SpeechBalloonType.squareWhisper,
                      },
                      value: state.activeBalloonType,
                      label: 'BALLOON',
                      onChanged: (type) {
                        if (type != null) notifier.setBalloonType(type);
                      },
                    ),
                  ),
                  _StudioDivider(color: tokens.panelBorder),
                ],
                _StudioSlider(
                  label: 'Size',
                  valueLabel: '${state.brushSize.toInt()}px',
                  value: state.brushSize,
                  min: 1,
                  max: 120,
                  color: tokens.accent,
                  width: compact ? 84 : 100,
                  onChanged: notifier.setBrushSize,
                ),
                _StudioSlider(
                  label: 'Opacity',
                  valueLabel: '${(state.brushOpacity * 100).toInt()}%',
                  value: state.brushOpacity,
                  min: 0.05,
                  max: 1,
                  color: tokens.accent,
                  width: compact ? 68 : 80,
                  onChanged: notifier.setBrushOpacity,
                ),
                _StudioSlider(
                  label: 'Stabilizer',
                  valueLabel: '${(state.stabilizer * 100).toInt()}%',
                  value: state.stabilizer,
                  min: 0,
                  max: 1,
                  color: tokens.info,
                  width: compact ? 68 : 80,
                  onChanged: notifier.setStabilizer,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StudioDivider extends StatelessWidget {
  final Color color;

  const _StudioDivider({required this.color});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(
      horizontal: AppSpacing.sm + AppSpacing.xxs,
    ),
    child: SizedBox(
      height: AppSpacing.xl,
      child: VerticalDivider(color: color, thickness: AppBorder.thin),
    ),
  );
}

class _StudioSlider extends StatelessWidget {
  final String label;
  final String valueLabel;
  final double value;
  final double min;
  final double max;
  final Color color;
  final double width;
  final ValueChanged<double> onChanged;

  const _StudioSlider({
    required this.label,
    required this.valueLabel,
    required this.value,
    required this.min,
    required this.max,
    required this.color,
    required this.width,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Padding(
      padding: const EdgeInsets.only(right: AppSpacing.md),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$label:',
            style: Theme.of(
              context,
            ).textTheme.labelSmall!.copyWith(color: tokens.textMuted),
          ),
          SizedBox(
            width: width,
            child: UiSlider(
              semanticsLabel: label,
              semanticValueFormatterCallback: (_) => valueLabel,
              value: max == min
                  ? 0.0
                  : ((value.clamp(min, max) - min) / (max - min)),
              onChanged: (next) => onChanged(min + next * (max - min)),
            ),
          ),
          Text(
            valueLabel,
            style: Theme.of(context).textTheme.labelSmall!.copyWith(
              color: color,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _StudioBrushPreviewPicker extends ConsumerStatefulWidget {
  final StudioBrushCategory activeBrush;
  final BrushStudioConfig? activeEngineConfig;
  final List<BrushStudioConfig> customPresets;
  final Color inkColor;
  final double brushSize;
  final double width;
  final ValueChanged<StudioBrushCategory> onSelected;
  final ValueChanged<BrushStudioConfig> onSelectEnginePreset;

  const _StudioBrushPreviewPicker({
    required this.activeBrush,
    this.activeEngineConfig,
    this.customPresets = const [],
    required this.inkColor,
    required this.brushSize,
    required this.width,
    required this.onSelected,
    required this.onSelectEnginePreset,
  });

  static String labelFor(StudioBrushCategory brush) =>
      KritaBrushCatalog.studioLabel(brush);

  static bool isEraserBrush(StudioBrushCategory brush) =>
      KritaBrushCatalog.isStudioEraser(brush);

  @override
  ConsumerState<_StudioBrushPreviewPicker> createState() =>
      _StudioBrushPreviewPickerState();
}

class _StudioBrushPreviewPickerState
    extends ConsumerState<_StudioBrushPreviewPicker> {
  final OverlayPortalController _overlayController = OverlayPortalController();
  final LayerLink _layerLink = LayerLink();

  Color _resolvePreviewColor(Color ink, Color background, Color fallback) {
    final bgLum = background.computeLuminance();
    final inkLum = ink.computeLuminance();
    final contrast =
        (math.max(bgLum, inkLum) + 0.05) / (math.min(bgLum, inkLum) + 0.05);
    return contrast >= 2.2 ? ink : fallback;
  }

  void _toggleMenu() {
    setState(() {
      if (_overlayController.isShowing) {
        _overlayController.hide();
      } else {
        _overlayController.show();
      }
    });
  }

  void _closeMenu() {
    if (!_overlayController.isShowing) return;
    setState(() => _overlayController.hide());
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final isOpen = _overlayController.isShowing;
    final previewColor = _resolvePreviewColor(
      widget.inkColor,
      tokens.panel,
      tokens.text,
    );
    final activeLabel =
        widget.activeEngineConfig?.name ??
        _StudioBrushPreviewPicker.labelFor(widget.activeBrush);
    final myPaintCatalog = ref.watch(sharedMyPaintBrushPresetsProvider);
    final enginePresets = <BrushStudioConfig>[
      ...widget.customPresets,
      ...BrushStudioConfig.builtInPresets,
      ...?myPaintCatalog.valueOrNull,
    ];
    final entries = CanvasBrushLibraryEntry.fromPresets(
      enginePresets: enginePresets,
      activeEnginePreset: widget.activeEngineConfig,
      includeStudioOnlyKrita: true,
    );
    final activeEngine = widget.activeEngineConfig?.engine;
    final activeBackend = activeEngine == null
        ? null
        : NativeBrushEngineRuntime.backendFor(activeEngine);

    return OverlayPortal(
      controller: _overlayController,
      overlayChildBuilder: (overlayContext) {
        final overlayTokens = overlayContext.appTokens;
        final isDark = Theme.of(overlayContext).brightness == Brightness.dark;
        final menuColor = _resolvePreviewColor(
          widget.inkColor,
          overlayTokens.panelElevated,
          overlayTokens.text,
        );
        return Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: _closeMenu,
              ),
            ),
            CompositedTransformFollower(
              link: _layerLink,
              showWhenUnlinked: false,
              targetAnchor: Alignment.bottomLeft,
              followerAnchor: Alignment.topLeft,
              offset: const Offset(0, 6),
              child: UiFollowerSafeScope(
                child: Material(
                  color: Colors.transparent,
                  child: Container(
                    key: const ValueKey('studio-brush-preview-popover'),
                    width: 316,
                    constraints: const BoxConstraints(maxHeight: 460),
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: overlayTokens.panelElevated,
                      borderRadius: BorderRadius.circular(
                        overlayTokens.panelRadius,
                      ),
                      boxShadow: AppShadows.dock(overlayTokens, dark: isDark),
                    ),
                    child: CanvasBrushLibraryPicker(
                      key: const ValueKey('studio-brush-library-picker'),
                      entries: entries,
                      activeStudioBrush: widget.activeBrush,
                      activeEngineConfig: widget.activeEngineConfig,
                      inkColor: menuColor,
                      surfaceColor: overlayTokens.panelElevated,
                      maxGridHeight: 286,
                      strokeWidth: 4.5,
                      onSelectStudioBrush: (brush) {
                        widget.onSelected(brush);
                        _closeMenu();
                      },
                      onSelectEnginePreset: (preset) {
                        widget.onSelectEnginePreset(preset);
                        _closeMenu();
                      },
                      footer: Row(
                        children: [
                          Expanded(
                            child: Text(
                              activeEngine == null
                                  ? 'Krita preset'
                                  : '${activeEngine.label}: ${activeBackend!.label}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(overlayContext)
                                  .textTheme
                                  .labelSmall
                                  ?.copyWith(
                                    color: overlayTokens.textMuted,
                                    fontSize: 10.5,
                                  ),
                            ),
                          ),
                          if (myPaintCatalog.isLoading)
                            Text(
                              'Loading pack…',
                              style: Theme.of(overlayContext)
                                  .textTheme
                                  .labelSmall
                                  ?.copyWith(
                                    color: overlayTokens.textMuted,
                                    fontSize: 10,
                                  ),
                            )
                          else
                            Text(
                              '${entries.length} brushes',
                              style: Theme.of(overlayContext)
                                  .textTheme
                                  .labelSmall
                                  ?.copyWith(
                                    color: overlayTokens.textMuted,
                                    fontSize: 10,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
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
        );
      },
      child: CompositedTransformTarget(
        link: _layerLink,
        child: Tooltip(
          message: activeLabel,
          child: Semantics(
            button: true,
            label: 'Brush: $activeLabel',
            child: UiPressable(
              key: const ValueKey('studio-brush-preview-trigger'),
              borderRadius: BorderRadius.circular(tokens.controlRadius),
              onTap: _toggleMenu,
              child: Container(
                width: widget.width,
                height: 36,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: tokens.panel,
                  borderRadius: BorderRadius.circular(tokens.controlRadius),
                  border: Border.all(
                    color: isOpen ? tokens.accent : tokens.panelBorder,
                    width: AppBorder.thin,
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 24,
                        child: CustomPaint(
                          painter: widget.activeEngineConfig == null
                              ? KritaBrushStrokePreviewPainter(
                                  brush: widget.activeBrush,
                                  color:
                                      _StudioBrushPreviewPicker.isEraserBrush(
                                        widget.activeBrush,
                                      )
                                      ? tokens.danger
                                      : previewColor,
                                  strokeWidth: widget.brushSize.clamp(2.5, 9.0),
                                )
                              : _StudioEngineStrokePreviewPainter(
                                  config: widget.activeEngineConfig!,
                                  color: previewColor,
                                  paperColor: tokens.panel,
                                  strokeWidth: widget.brushSize.clamp(2.5, 9.0),
                                ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    if (widget.activeEngineConfig != null) ...[
                      Text(
                        widget.activeEngineConfig!.engine.shortTag,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: tokens.accent,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(width: 4),
                    ],
                    Icon(
                      isOpen
                          ? shadcn.LucideIcons.chevronUp
                          : shadcn.LucideIcons.chevronDown,
                      size: 16,
                      color: tokens.textMuted,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StudioEngineStrokePreviewPainter extends CustomPainter {
  final BrushStudioConfig config;
  final Color color;
  final Color paperColor;
  final double strokeWidth;

  const _StudioEngineStrokePreviewPainter({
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
  bool shouldRepaint(covariant _StudioEngineStrokePreviewPainter oldDelegate) =>
      config != oldDelegate.config ||
      color != oldDelegate.color ||
      paperColor != oldDelegate.paperColor ||
      strokeWidth != oldDelegate.strokeWidth;
}
