import 'dart:async';

import 'package:flutter/services.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../../app/responsive.dart';
import '../../../../app/theme.dart';
import '../../../../app/widgets/ui_primitives.dart';
import '../../domain/canvas_precision.dart';
import '../../state/canvas_precision_provider.dart';
import '../painters/grid_painter.dart';

class CanvasPrecisionDialog extends ConsumerStatefulWidget {
  final String projectId;
  final bool embedded;
  final VoidCallback? onClose;

  const CanvasPrecisionDialog({
    super.key,
    required this.projectId,
    this.embedded = false,
    this.onClose,
  });

  @override
  ConsumerState<CanvasPrecisionDialog> createState() =>
      _CanvasPrecisionDialogState();
}

class _CanvasPrecisionDialogState extends ConsumerState<CanvasPrecisionDialog> {
  late final TextEditingController _gridSpacingController;
  late final TextEditingController _originXController;
  late final TextEditingController _originYController;
  late final TextEditingController _bayColsController;
  late final TextEditingController _bayRowsController;
  late final TextEditingController _bayWidthController;
  late final TextEditingController _bayDepthController;

  static String _formatGridSpacing(double value) =>
      value == value.roundToDouble()
      ? value.round().toString()
      : value.toString();

  @override
  void initState() {
    super.initState();
    final initial = ref.read(canvasPrecisionProvider(widget.projectId));
    _gridSpacingController = TextEditingController(
      text: _formatGridSpacing(initial.gridSpacing),
    );
    _originXController = TextEditingController(
      text: CanvasPrecisionMath.formatNumberForUnit(
        CanvasPrecisionMath.worldToDisplay(
          initial.rulerOriginX,
          unit: initial.measurementUnit,
          scaleDenominator: initial.drawingScaleDenominator,
        ),
        initial.measurementUnit,
      ),
    );
    _originYController = TextEditingController(
      text: CanvasPrecisionMath.formatNumberForUnit(
        CanvasPrecisionMath.worldToDisplay(
          initial.rulerOriginY,
          unit: initial.measurementUnit,
          scaleDenominator: initial.drawingScaleDenominator,
        ),
        initial.measurementUnit,
      ),
    );
    _bayColsController = TextEditingController(text: '4');
    _bayRowsController = TextEditingController(text: '3');
    _bayWidthController = TextEditingController(text: '4');
    _bayDepthController = TextEditingController(text: '4');
  }

  @override
  void dispose() {
    _gridSpacingController.dispose();
    _originXController.dispose();
    _originYController.dispose();
    _bayColsController.dispose();
    _bayRowsController.dispose();
    _bayWidthController.dispose();
    _bayDepthController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(canvasPrecisionProvider(widget.projectId));
    final notifier = ref.read(
      canvasPrecisionProvider(widget.projectId).notifier,
    );
    ref.listen<double>(
      canvasPrecisionProvider(widget.projectId).select((s) => s.gridSpacing),
      (_, next) {
        final formatted = _formatGridSpacing(next);
        if (_gridSpacingController.text != formatted) {
          _gridSpacingController.text = formatted;
        }
      },
    );
    final maxHeight = AppResponsive.dialogHeight(context, preferred: 620);

    Widget buildBody(BuildContext hostContext) => Padding(
      padding: widget.embedded
          ? const EdgeInsets.all(AppSpacing.lg)
          : AppResponsive.dialogPadding(context),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppDialogHeader(
            title: 'Precision settings',
            icon: LucideIcons.grid3x3,
            closeTooltip: 'Close precision settings',
            onClose: widget.onClose ?? () => Navigator.of(hostContext).pop(),
          ),
          const SizedBox(height: AppSpacing.md),
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  UiSwitch(
                    label: const Text('Show grid'),
                    value: state.gridVisible,
                    onChange: notifier.setGridVisible,
                  ),
                  UiSelect<CanvasGridPreset>(
                    label: 'Grid preset',
                    items: {
                      for (final preset in CanvasGridPreset.values)
                        preset.label: preset,
                    },
                    value: state.gridPreset,
                    onChanged: (value) {
                      if (value != null) notifier.setGridPreset(value);
                    },
                  ),
                  UiTextField(
                    controller: _gridSpacingController,
                    label: 'Grid spacing',
                    hint: 'Pixels',
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    onSubmitted: (value) {
                      final spacing = double.tryParse(value);
                      if (spacing != null) notifier.setGridSpacing(spacing);
                    },
                  ),
                  UiSelect<CanvasSnapMode>(
                    label: 'Snap mode',
                    items: {
                      for (final mode in CanvasSnapMode.values)
                        _precisionLabel(mode.name): mode,
                    },
                    value: state.snapMode,
                    onChanged: (value) {
                      if (value != null) notifier.setSnapMode(value);
                    },
                  ),
                  UiSwitch(
                    label: const Text('Show rulers'),
                    value: state.rulersVisible,
                    onChange: notifier.setRulersVisible,
                  ),
                  UiSwitch(
                    label: const Text('Cursor crosshair guides'),
                    value: state.cursorGuidesEnabled,
                    onChange: notifier.setCursorGuidesEnabled,
                  ),
                  UiSelect<CanvasMeasurementUnit>(
                    label: 'Measurement unit',
                    items: const {
                      'Pixels (px)': CanvasMeasurementUnit.px,
                      'Millimeters (mm)': CanvasMeasurementUnit.mm,
                      'Centimeters (cm)': CanvasMeasurementUnit.cm,
                      'Meters (m)': CanvasMeasurementUnit.m,
                      'Feet (ft)': CanvasMeasurementUnit.ft,
                    },
                    value: state.measurementUnit,
                    onChanged: (value) {
                      if (value != null) notifier.setMeasurementUnit(value);
                    },
                  ),
                  if (state.measurementUnit.usesArchitecturalScale)
                    UiSelect<int>(
                      label: 'Architectural scale',
                      items: {
                        for (final scale
                            in CanvasPrecisionMath.architecturalScalePresets)
                          '1:$scale': scale,
                      },
                      value:
                          CanvasPrecisionMath.architecturalScalePresets
                              .contains(state.drawingScaleDenominator)
                          ? state.drawingScaleDenominator
                          : 100,
                      onChanged: (value) {
                        if (value != null) {
                          notifier.setDrawingScaleDenominator(value);
                        }
                      },
                    ),
                  const SizedBox(height: AppSpacing.xs),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final originXField = UiTextField(
                        controller: _originXController,
                        label: 'Origin X (${state.measurementUnit.shortLabel})',
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                          signed: true,
                        ),
                        onSubmitted: (_) => _applyOrigin(state, notifier),
                      );
                      final originYField = UiTextField(
                        controller: _originYController,
                        label: 'Origin Y (${state.measurementUnit.shortLabel})',
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                          signed: true,
                        ),
                        onSubmitted: (_) => _applyOrigin(state, notifier),
                      );
                      final resetButton = UiButton(
                        variant: UiButtonVariant.ghost,
                        onPressed: () {
                          notifier.resetRulerOrigin();
                          _originXController.text = '0';
                          _originYController.text = '0';
                        },
                        child: const Text('Reset 0,0'),
                      );
                      if (constraints.maxWidth < 380) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Expanded(child: originXField),
                                const SizedBox(width: AppSpacing.sm),
                                Expanded(child: originYField),
                              ],
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            Align(
                              alignment: Alignment.centerRight,
                              child: resetButton,
                            ),
                          ],
                        );
                      }
                      return Row(
                        children: [
                          Expanded(child: originXField),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(child: originYField),
                          const SizedBox(width: AppSpacing.xs),
                          Padding(
                            padding: const EdgeInsets.only(top: 18),
                            child: resetButton,
                          ),
                        ],
                      );
                    },
                  ),
                  UiSwitch(
                    label: const Text('Show guides'),
                    value: state.guidesVisible,
                    onChange: notifier.setGuidesVisible,
                  ),
                  UiSwitch(
                    label: const Text('Smart guides'),
                    value: state.smartGuidesEnabled,
                    onChange: notifier.setSmartGuidesEnabled,
                  ),
                  UiSwitch(
                    label: const Text('Spacing measurements'),
                    value: state.measurementsVisible,
                    onChange: notifier.setMeasurementsVisible,
                  ),
                  const Divider(),
                  UiSelect<CanvasNavigationMode>(
                    label: 'Navigation mode',
                    items: {
                      for (final mode in CanvasNavigationMode.values)
                        _precisionLabel(mode.name): mode,
                    },
                    value: state.navigationMode,
                    onChanged: (value) {
                      if (value != null) notifier.setNavigationMode(value);
                    },
                  ),
                  UiSwitch(
                    label: const Text('Show object dimensions'),
                    value: state.showObjectDimensions,
                    onChange: notifier.setShowObjectDimensions,
                  ),
                  UiSwitch(
                    label: const Text('Auto-switch tool by stylus/input'),
                    value: state.switchToolByInputType,
                    onChange: notifier.setSwitchToolByInputType,
                  ),
                  UiSwitch(
                    label: const Text('Single-character shortcuts'),
                    value: state.singleCharacterShortcutsEnabled,
                    onChange: notifier.setSingleCharacterShortcutsEnabled,
                  ),
                  const Divider(),
                  Text(
                    'Guides',
                    style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  if (state.guides.isEmpty)
                    Text(
                      'No guides added.',
                      style: TextStyle(color: context.appTokens.textMuted),
                    )
                  else
                    for (final guide in state.guides)
                      Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                        child: UiSurface(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.md - AppSpacing.xxs,
                            vertical: AppSpacing.xs + AppSpacing.xxs,
                          ),
                          child: Row(
                            children: [
                              Icon(
                                guide.axis == CanvasGuideAxis.vertical
                                    ? LucideIcons.arrowUpDown
                                    : LucideIcons.minus,
                              ),
                              const SizedBox(
                                width: AppSpacing.md - AppSpacing.xxs,
                              ),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${_precisionLabel(guide.axis.name)} · ${guide.position.toStringAsFixed(1)}',
                                    ),
                                    if (guide.label != null)
                                      Tooltip(
                                        message: guide.label!,
                                        child: Text(
                                          guide.label!,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: context.appTokens.textMuted,
                                            fontSize:
                                                AppTypography.metadataSize,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              UiIconButton(
                                icon: LucideIcons.trash2,
                                tooltip: 'Remove guide',
                                onPressed: guide.locked
                                    ? null
                                    : () => notifier.removeGuide(guide.id),
                              ),
                            ],
                          ),
                        ),
                      ),
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.sm,
                    children: [
                      UiButton(
                        variant: UiButtonVariant.ghost,
                        onPressed: () => _addGuide(hostContext, notifier),
                        prefix: const Icon(LucideIcons.plus, size: 16),
                        child: const Text('Add guide'),
                      ),
                      UiButton(
                        variant: UiButtonVariant.ghost,
                        onPressed: () {
                          final cols =
                              int.tryParse(_bayColsController.text) ?? 4;
                          final rows =
                              int.tryParse(_bayRowsController.text) ?? 3;
                          final w =
                              double.tryParse(_bayWidthController.text) ?? 4.0;
                          final d =
                              double.tryParse(_bayDepthController.text) ?? 4.0;
                          notifier.addStructuralGrid(
                            columns: cols,
                            rows: rows,
                            bayWidthDisplay: w,
                            bayDepthDisplay: d,
                          );
                        },
                        prefix: const Icon(LucideIcons.grid3x3, size: 16),
                        child: const Text('Place structural grid'),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final colsField = UiTextField(
                        controller: _bayColsController,
                        label: 'X bays',
                        keyboardType: TextInputType.number,
                      );
                      final widthField = UiTextField(
                        controller: _bayWidthController,
                        label: 'Width (${state.measurementUnit.shortLabel})',
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                      );
                      final rowsField = UiTextField(
                        controller: _bayRowsController,
                        label: 'Y bays',
                        keyboardType: TextInputType.number,
                      );
                      final depthField = UiTextField(
                        controller: _bayDepthController,
                        label: 'Depth (${state.measurementUnit.shortLabel})',
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                      );
                      if (constraints.maxWidth < 500) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Expanded(child: colsField),
                                const SizedBox(width: AppSpacing.sm),
                                Expanded(child: widthField),
                              ],
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            Row(
                              children: [
                                Expanded(child: rowsField),
                                const SizedBox(width: AppSpacing.sm),
                                Expanded(child: depthField),
                              ],
                            ),
                          ],
                        );
                      }
                      return Row(
                        children: [
                          Expanded(child: colsField),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(child: widthField),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(child: rowsField),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(child: depthField),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Align(
            alignment: Alignment.centerRight,
            child: UiButton(
              variant: UiButtonVariant.ghost,
              onPressed:
                  widget.onClose ?? () => Navigator.of(hostContext).pop(),
              child: const Text('Done'),
            ),
          ),
        ],
      ),
    );

    if (widget.embedded) {
      return buildBody(context);
    }

    return UiDialog(
      semanticsLabel: 'Canvas precision settings',
      constraints: AppResponsive.dialogConstraints(
        context,
        maxWidth: 560,
        maxHeight: maxHeight,
      ),
      builder: (dialogContext, style) => ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 560, maxHeight: maxHeight),
        child: buildBody(dialogContext),
      ),
    );
  }

  void _applyOrigin(
    CanvasPrecisionState state,
    CanvasPrecisionNotifier notifier,
  ) {
    final dx = double.tryParse(_originXController.text) ?? 0.0;
    final dy = double.tryParse(_originYController.text) ?? 0.0;
    notifier.setRulerOrigin(
      Offset(
        CanvasPrecisionMath.displayToWorld(
          dx,
          unit: state.measurementUnit,
          scaleDenominator: state.drawingScaleDenominator,
        ),
        CanvasPrecisionMath.displayToWorld(
          dy,
          unit: state.measurementUnit,
          scaleDenominator: state.drawingScaleDenominator,
        ),
      ),
    );
  }

  Future<void> _addGuide(
    BuildContext context,
    CanvasPrecisionNotifier notifier,
  ) async {
    final result =
        await showUiDialog<({CanvasGuideAxis axis, double position})>(
          context: context,
          builder: (_) => const _CanvasGuideEditorDialog(),
        );
    if (result == null) return;
    notifier.addGuide(
      CanvasGuide(
        id: const Uuid().v4(),
        axis: result.axis,
        position: result.position,
      ),
    );
  }
}

class _CanvasGuideEditorDialog extends StatefulWidget {
  const _CanvasGuideEditorDialog();

  @override
  State<_CanvasGuideEditorDialog> createState() =>
      _CanvasGuideEditorDialogState();
}

class _CanvasGuideEditorDialogState extends State<_CanvasGuideEditorDialog> {
  final _positionController = TextEditingController(text: '0');
  CanvasGuideAxis _axis = CanvasGuideAxis.vertical;

  @override
  void dispose() {
    _positionController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => UiDialog(
    semanticsLabel: 'Add guide',
    constraints: AppResponsive.dialogConstraints(
      context,
      maxWidth: 420,
      maxHeight: 320,
    ),
    builder: (dialogContext, style) => Padding(
      padding: AppResponsive.dialogPadding(context),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text('Add guide', style: style.titleTextStyle)),
                UiIconButton(
                  icon: LucideIcons.x,
                  tooltip: 'Close add guide',
                  onPressed: () => Navigator.of(dialogContext).pop(),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            UiSelect<CanvasGuideAxis>(
              label: 'Axis',
              items: {
                for (final value in CanvasGuideAxis.values)
                  _precisionLabel(value.name): value,
              },
              value: _axis,
              onChanged: (value) {
                if (value != null) setState(() => _axis = value);
              },
            ),
            UiTextField(
              controller: _positionController,
              label: 'World position',
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                UiButton(
                  variant: UiButtonVariant.ghost,
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('Cancel'),
                ),
                UiButton(
                  onPressed: () {
                    final position = double.tryParse(_positionController.text);
                    if (position == null) return;
                    Navigator.of(
                      dialogContext,
                    ).pop((axis: _axis, position: position));
                  },
                  prefix: const Icon(LucideIcons.plus, size: 16),
                  child: const Text('Add'),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

class CanvasGridOptionsDialog extends ConsumerStatefulWidget {
  final String projectId;

  const CanvasGridOptionsDialog({super.key, required this.projectId});

  @override
  ConsumerState<CanvasGridOptionsDialog> createState() =>
      _CanvasGridOptionsDialogState();
}

class _CanvasGridOptionsDialogState
    extends ConsumerState<CanvasGridOptionsDialog> {
  static const List<CanvasGridPreset> _selectablePresets = <CanvasGridPreset>[
    CanvasGridPreset.square,
    CanvasGridPreset.lines,
    CanvasGridPreset.dots,
    CanvasGridPreset.crosshair,
    CanvasGridPreset.majorMinor,
    CanvasGridPreset.isometric,
    CanvasGridPreset.pixel,
  ];

  static const List<int> _spacingPresets = <int>[12, 16, 24, 32, 48];

  bool _showPrecision = false;

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(canvasPrecisionProvider(widget.projectId));
    final notifier = ref.read(
      canvasPrecisionProvider(widget.projectId).notifier,
    );
    final tokens = context.appTokens;
    final spacingEnabled =
        state.gridPreset != CanvasGridPreset.pixel &&
        state.gridPreset != CanvasGridPreset.none;
    final maxHeight = AppResponsive.dialogHeight(context, preferred: 580);
    final viewportWidth = MediaQuery.sizeOf(context).width;
    final sideBySide = _showPrecision && viewportWidth >= 760;

    Widget buildGridOptionsColumn(BuildContext dialogContext) => Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppDialogHeader(
            title: 'Canvas grid',
            icon: LucideIcons.grid3x3,
            closeTooltip: 'Close grid options',
            onClose: () => Navigator.of(dialogContext).pop(),
          ),
          const SizedBox(height: AppSpacing.md),
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  UiSwitch(
                    key: const ValueKey('grid-options-visible-switch'),
                    label: const Text('Show grid'),
                    value: state.gridVisible,
                    onChange: notifier.setGridVisible,
                  ),
                  const SizedBox(height: AppSpacing.xxs),
                  Text(
                    'Visual guide only · movement stays smooth.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      fontSize: AppTypography.metadataSize,
                      color: tokens.textMuted,
                    ),
                  ),
                  const AppDivider(
                    padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
                  ),
                  Text('GRID STYLE', style: AppTypography.overline(context)),
                  const SizedBox(height: AppSpacing.sm),
                  LayoutBuilder(
                    builder: (gridCtx, constraints) {
                      const gap = AppSpacing.sm;
                      final columns = constraints.maxWidth >= 240 ? 2 : 1;
                      final tileWidth =
                          (constraints.maxWidth - gap * (columns - 1)) /
                          columns;
                      return Wrap(
                        spacing: gap,
                        runSpacing: gap,
                        children: [
                          for (final preset in _selectablePresets)
                            SizedBox(
                              width: tileWidth,
                              child: _GridPresetTile(
                                key: ValueKey(
                                  'grid-preset-tile-${preset.name}',
                                ),
                                preset: preset,
                                selected:
                                    state.gridVisible &&
                                    state.gridPreset == preset,
                                onTap: () => notifier.setGridPreset(preset),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                  const AppDivider(
                    padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'SPACING',
                          style: AppTypography.overline(context),
                        ),
                      ),
                      Text(
                        spacingEnabled
                            ? '${state.gridSpacing.round()} px'
                            : '1 px (800%+)',
                        style: AppTypography.mono(
                          context,
                          fontSize: AppTypography.metadataSize,
                          color: tokens.textMuted,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xs,
                    children: [
                      for (final sp in _spacingPresets)
                        UiButton(
                          key: ValueKey('grid-spacing-chip-$sp'),
                          size: UiButtonSize.xs,
                          variant:
                              spacingEnabled && state.gridSpacing.round() == sp
                              ? UiButtonVariant.primary
                              : UiButtonVariant.outline,
                          onPressed: spacingEnabled
                              ? () => notifier.setGridSpacing(sp.toDouble())
                              : null,
                          child: Text(
                            '$sp px',
                            style: const TextStyle(
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ),
                    ],
                  ),
                  const AppDivider(
                    padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
                  ),
                  UiButton(
                    key: const ValueKey('grid-options-open-precision'),
                    variant: _showPrecision
                        ? UiButtonVariant.secondary
                        : UiButtonVariant.outline,
                    size: UiButtonSize.sm,
                    selected: _showPrecision,
                    prefix: const Icon(
                      LucideIcons.slidersHorizontal,
                      size: AppIconSize.compact,
                    ),
                    onPressed: () =>
                        setState(() => _showPrecision = !_showPrecision),
                    child: const Text('All precision settings'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );

    return UiDialog(
      key: const ValueKey('canvas-grid-options-dialog'),
      semanticsLabel: 'Canvas grid options',
      constraints: AppResponsive.dialogConstraints(
        context,
        maxWidth: sideBySide ? (viewportWidth >= 820 ? 800 : 740) : 336,
        maxHeight: maxHeight,
      ),
      builder: (dialogContext, style) {
        if (sideBySide) {
          return SizedBox(
            height: maxHeight,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 336,
                  child: buildGridOptionsColumn(dialogContext),
                ),
                VerticalDivider(
                  width: AppBorder.thin,
                  thickness: AppBorder.thin,
                  color: tokens.panelBorder,
                ),
                Expanded(
                  child: CanvasPrecisionDialog(
                    key: const ValueKey('canvas-grid-embedded-precision'),
                    projectId: widget.projectId,
                    embedded: true,
                    onClose: () => setState(() => _showPrecision = false),
                  ),
                ),
              ],
            ),
          );
        }
        if (_showPrecision) {
          return SizedBox(
            height: maxHeight,
            child: CanvasPrecisionDialog(
              key: const ValueKey('canvas-grid-embedded-precision'),
              projectId: widget.projectId,
              embedded: true,
              onClose: () => setState(() => _showPrecision = false),
            ),
          );
        }
        return buildGridOptionsColumn(dialogContext);
      },
    );
  }
}

class _GridPresetTile extends StatefulWidget {
  final CanvasGridPreset preset;
  final bool selected;
  final VoidCallback onTap;

  const _GridPresetTile({
    super.key,
    required this.preset,
    required this.selected,
    required this.onTap,
  });

  @override
  State<_GridPresetTile> createState() => _GridPresetTileState();
}

class _GridPresetTileState extends State<_GridPresetTile> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final radius = BorderRadius.circular(tokens.controlRadius);
    final duration = AppMotion.durationFor(context, AppMotion.hover);
    final bg = widget.selected
        ? tokens.accentSoft
        : _hovered
        ? tokens.panel
        : tokens.panelElevated;

    return Semantics(
      button: true,
      selected: widget.selected,
      label: '${widget.preset.label} grid',
      onTap: widget.onTap,
      excludeSemantics: true,
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        onShowHoverHighlight: (hovered) {
          if (_hovered != hovered) setState(() => _hovered = hovered);
        },
        onShowFocusHighlight: (focused) {
          if (_focused != focused) setState(() => _focused = focused);
        },
        shortcuts: const <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        },
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onTap();
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: AppControlSize.minimumHitTarget,
            ),
            child: AnimatedContainer(
              duration: duration,
              curve: AppMotion.smoothCurve,
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm,
              ),
              foregroundDecoration: _focused
                  ? BoxDecoration(
                      borderRadius: radius,
                      border: Border.all(
                        color: tokens.accent,
                        width: AppBorder.focus,
                      ),
                    )
                  : null,
              decoration: BoxDecoration(
                color: bg,
                borderRadius: radius,
                border: Border.all(
                  color: widget.selected
                      ? tokens.selection
                      : tokens.panelBorder,
                  width: widget.selected ? 1.5 : AppBorder.thin,
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 34,
                    height: 26,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(
                        color: tokens.panelBorder.withValues(alpha: 0.7),
                        width: AppBorder.thin,
                      ),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: CustomPaint(
                        painter: GridPainter(
                          panX: 0,
                          panY: 0,
                          zoom: widget.preset == CanvasGridPreset.pixel
                              ? 8.0
                              : 1.0,
                          gridVisible: true,
                          gridPreset: widget.preset,
                          gridSpacing: 9,
                          gridSubdivisions: 3,
                          tokens: CanvasRenderTokens.fromAppTokens(tokens),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      widget.preset.label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: tokens.text,
                        fontWeight: widget.selected
                            ? FontWeight.w600
                            : FontWeight.w500,
                      ),
                    ),
                  ),
                  if (widget.selected) ...[
                    const SizedBox(width: AppSpacing.xs),
                    Icon(
                      LucideIcons.check,
                      size: AppIconSize.compact,
                      color: tokens.accent,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

String _precisionLabel(String value) => value
    .replaceAllMapped(
      RegExp(r'([a-z])([A-Z])'),
      (match) => '${match.group(1)} ${match.group(2)}',
    )
    .replaceAll('_', ' ')
    .split(' ')
    .map(
      (word) =>
          word.isEmpty ? word : '${word[0].toUpperCase()}${word.substring(1)}',
    )
    .join(' ');
