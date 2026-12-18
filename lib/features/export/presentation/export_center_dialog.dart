import 'package:flutter/material.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:varian/app/responsive.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/domain/models/design_tokens.dart';
import 'package:varian/domain/models/document.dart';
import 'package:varian/domain/models/viewport.dart' as canvas_model;
import 'package:varian/features/canvas/domain/canvas_precision.dart';
import 'package:varian/features/canvas/presentation/painters/grid_painter.dart';
import 'package:varian/features/canvas/utils/canvas_image_cache.dart';

import '../../../app/widgets/ui_primitives.dart';
import '../data/export_file_saver.dart';
import '../domain/canvas_export_options.dart';
import '../export_presets.dart';
import 'canvas_export_preview.dart';
import 'export_preset_chooser.dart';

export '../data/export_file_saver.dart' show ExportSaveOutcome;
export '../domain/canvas_export_options.dart'
    show
        CanvasExportGeometry,
        CanvasExportOptions,
        ExportPositionTemplate,
        ExportSizeTemplate,
        ExportTarget;

/// Presents a live print-style preview, size and position templates, custom crop
/// coordinates, active canvas feature toggles, and format choices before export.
class ExportCenterDialog extends StatefulWidget {
  final ExportPreset initialPreset;
  final ExportTarget initialTarget;
  final bool hasSelection;
  final bool hasSelectedFrame;
  final Future<ExportSaveOutcome> Function(
    ExportTarget target,
    ExportPreset preset,
  )
  onExport;
  final Future<ExportSaveOutcome> Function(
    CanvasExportOptions options,
    ExportPreset preset,
  )?
  onExportConfigured;
  final CanvasDocument? previewDocument;
  final canvas_model.Viewport currentViewport;
  final Size viewportSize;
  final CanvasPrecisionState? precision;
  final CanvasRenderTokens? renderTokens;
  final DesignTokenSet? designTokens;
  final CanvasImageCache? imageCache;
  final Set<String> stackiFramedNodeIds;
  final bool showAllFrameGuides;
  final Rect? selectionBounds;
  final Rect? selectedFrameBounds;

  const ExportCenterDialog({
    required this.onExport,
    this.onExportConfigured,
    this.initialPreset = ExportPresetRegistry.png,
    this.initialTarget = ExportTarget.currentCanvas,
    this.hasSelection = false,
    this.hasSelectedFrame = false,
    this.previewDocument,
    this.currentViewport = const canvas_model.Viewport(),
    this.viewportSize = const Size(1280, 720),
    this.precision,
    this.renderTokens,
    this.designTokens,
    this.imageCache,
    this.stackiFramedNodeIds = const {},
    this.showAllFrameGuides = false,
    this.selectionBounds,
    this.selectedFrameBounds,
    super.key,
  });

  @override
  State<ExportCenterDialog> createState() => _ExportCenterDialogState();
}

class _ExportCenterDialogState extends State<ExportCenterDialog> {
  static const List<double> _paddingPresets = [0, 24, 40, 80];
  static const List<double> _scalePresets = [0.5, 1.0, 2.0, 3.0];

  late ExportPreset _selectedPreset;
  late CanvasExportOptions _options;
  late Rect _contentBounds;
  Rect? _viewportWorldBounds;
  bool _isSaving = false;
  String? _errorMessage;

  late final TextEditingController _xController;
  late final TextEditingController _yController;
  late final TextEditingController _widthController;
  late final TextEditingController _heightController;
  bool _syncingControllers = false;

  @override
  void initState() {
    super.initState();
    _selectedPreset = widget.initialPreset;
    final initialTarget = _isTargetAvailable(widget.initialTarget)
        ? widget.initialTarget
        : ExportTarget.currentCanvas;
    final doc = widget.previewDocument;
    _contentBounds = doc != null
        ? CanvasExportGeometry.computeContentBounds(doc.nodes, doc.edges)
        : const Rect.fromLTWH(0, 0, 800, 600);
    _viewportWorldBounds = doc != null
        ? CanvasExportGeometry.computeViewportWorldBounds(
            widget.currentViewport,
            widget.viewportSize,
          )
        : null;

    final targetBounds = _boundsForTarget(initialTarget);
    const defaultPadding = 40.0;
    final initialRegion = CanvasExportGeometry.resolveRegion(
      sizeTemplate: ExportSizeTemplate.fitContent,
      positionTemplate: initialTarget == ExportTarget.currentCanvas
          ? ExportPositionTemplate.centerOnContent
          : ExportPositionTemplate.selectedTarget,
      targetBounds: targetBounds,
      viewportBounds: _viewportWorldBounds,
      currentRegion: targetBounds,
      padding: defaultPadding,
    );

    final precision = widget.precision;
    final hasActiveGrid =
        precision != null &&
        precision.gridVisible &&
        precision.gridPreset != CanvasGridPreset.none;
    final hasGuides =
        precision != null &&
        precision.guidesVisible &&
        precision.guides.isNotEmpty;

    _options = CanvasExportOptions(
      target: initialTarget,
      sizeTemplate: ExportSizeTemplate.fitContent,
      positionTemplate: initialTarget == ExportTarget.currentCanvas
          ? ExportPositionTemplate.centerOnContent
          : ExportPositionTemplate.selectedTarget,
      region: initialRegion,
      padding: defaultPadding,
      scale: 1.0,
      includeBackground: true,
      includeGrid: hasActiveGrid,
      includeGuides: hasGuides,
      includeRulers: precision?.rulersVisible ?? false,
      includeDimensions: precision?.showObjectDimensions ?? false,
      includeFrameGuides: widget.showAllFrameGuides,
    );

    _xController = TextEditingController();
    _yController = TextEditingController();
    _widthController = TextEditingController();
    _heightController = TextEditingController();
    _syncRegionControllers(_options.region);
  }

  @override
  void dispose() {
    _xController.dispose();
    _yController.dispose();
    _widthController.dispose();
    _heightController.dispose();
    super.dispose();
  }

  Rect _boundsForTarget(ExportTarget target) => switch (target) {
    ExportTarget.selection => widget.selectionBounds ?? _contentBounds,
    ExportTarget.selectedFrame => widget.selectedFrameBounds ?? _contentBounds,
    ExportTarget.currentCanvas => _contentBounds,
  };

  void _syncRegionControllers(Rect region) {
    _syncingControllers = true;
    String fmt(double v) =>
        v.roundToDouble() == v ? v.round().toString() : v.toStringAsFixed(1);
    _xController.text = fmt(region.left);
    _yController.text = fmt(region.top);
    _widthController.text = fmt(region.width);
    _heightController.text = fmt(region.height);
    _syncingControllers = false;
  }

  void _updateOptions(
    CanvasExportOptions next, {
    bool updateControllers = true,
  }) {
    setState(() {
      _options = next;
      _errorMessage = null;
    });
    if (updateControllers) {
      _syncRegionControllers(next.region);
    }
  }

  void _applyTemplates({
    ExportTarget? target,
    ExportSizeTemplate? sizeTemplate,
    ExportPositionTemplate? positionTemplate,
    double? padding,
  }) {
    final nextTarget = target ?? _options.target;
    final nextSize = sizeTemplate ?? _options.sizeTemplate;
    final nextPos = positionTemplate ?? _options.positionTemplate;
    final nextPad = padding ?? _options.padding;
    final targetBounds = _boundsForTarget(nextTarget);
    final nextRegion = CanvasExportGeometry.resolveRegion(
      sizeTemplate: nextSize,
      positionTemplate: nextPos,
      targetBounds: targetBounds,
      viewportBounds: _viewportWorldBounds,
      currentRegion: _options.region,
      padding: nextPad,
    );
    _updateOptions(
      _options.copyWith(
        target: nextTarget,
        sizeTemplate: nextSize,
        positionTemplate: nextPos,
        padding: nextPad,
        region: nextRegion,
      ),
    );
  }

  void _applyNumericField({
    double? x,
    double? y,
    double? width,
    double? height,
  }) {
    if (_syncingControllers) return;
    final cur = _options.region;
    final nextRect = CanvasExportGeometry.sanitizeRect(
      Rect.fromLTWH(
        x ?? cur.left,
        y ?? cur.top,
        width ?? cur.width,
        height ?? cur.height,
      ),
    );
    final posChanged = x != null || y != null;
    final sizeChanged = width != null || height != null;
    _updateOptions(
      _options.copyWith(
        sizeTemplate: sizeChanged
            ? ExportSizeTemplate.custom
            : _options.sizeTemplate,
        positionTemplate: posChanged
            ? ExportPositionTemplate.custom
            : _options.positionTemplate,
        region: nextRect,
      ),
      updateControllers: false,
    );
  }

  void _swapOrientation() {
    final cur = _options.region;
    final swapped = CanvasExportGeometry.sanitizeRect(
      Rect.fromCenter(center: cur.center, width: cur.height, height: cur.width),
    );
    final mappedTemplate = switch (_options.sizeTemplate) {
      ExportSizeTemplate.a4Portrait => ExportSizeTemplate.a4Landscape,
      ExportSizeTemplate.a4Landscape => ExportSizeTemplate.a4Portrait,
      _ => ExportSizeTemplate.custom,
    };
    _updateOptions(
      _options.copyWith(sizeTemplate: mappedTemplate, region: swapped),
    );
  }

  Widget _buildPreviewAndGeometryPane(
    BuildContext context, {
    required CanvasRenderTokens renderTokens,
    required bool jpegMode,
    required double previewHeight,
  }) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      CanvasExportPreview(
        options: _options,
        onOptionsChanged: (next) => _updateOptions(next),
        document: widget.previewDocument,
        renderTokens: renderTokens,
        designTokens: widget.designTokens,
        imageCache: widget.imageCache,
        precision: widget.precision,
        stackiFramedNodeIds: widget.stackiFramedNodeIds,
        showAllFrameGuides: widget.showAllFrameGuides,
        forceOpaqueBackground: jpegMode,
        contentBounds: _contentBounds,
        viewportWorldBounds: _viewportWorldBounds,
        previewHeight: previewHeight,
      ),
      const AppDivider(padding: EdgeInsets.symmetric(vertical: AppSpacing.sm)),
      const UiSectionHeader(title: 'Size & position templates'),
      const SizedBox(height: AppSpacing.xs),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: UiSelect<ExportSizeTemplate>(
              key: const ValueKey('export-size-template-select'),
              label: 'Size template',
              items: {
                for (final item in ExportSizeTemplate.values)
                  if (item != ExportSizeTemplate.currentViewport ||
                      _viewportWorldBounds != null)
                    item.label: item,
              },
              value: _options.sizeTemplate,
              enabled: !_isSaving,
              onChanged: (tpl) {
                if (tpl == null) return;
                _applyTemplates(sizeTemplate: tpl);
              },
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          Padding(
            padding: const EdgeInsets.only(top: 18),
            child: UiIconButton(
              key: const ValueKey('export-swap-orientation'),
              icon: LucideIcons.arrowLeftRight,
              tooltip: 'Swap width & height',
              onPressed: _isSaving ? null : _swapOrientation,
            ),
          ),
        ],
      ),
      const SizedBox(height: AppSpacing.xs),
      UiSelect<ExportPositionTemplate>(
        key: const ValueKey('export-position-template-select'),
        label: 'Position preset',
        items: {
          for (final item in ExportPositionTemplate.values)
            if (item != ExportPositionTemplate.currentViewportCenter ||
                _viewportWorldBounds != null)
              item.label: item,
        },
        value: _options.positionTemplate,
        enabled: !_isSaving,
        onChanged: (pos) {
          if (pos == null) return;
          _applyTemplates(positionTemplate: pos);
        },
      ),
      const SizedBox(height: AppSpacing.xs),
      Row(
        children: [
          Expanded(
            child: UiTextField(
              key: const ValueKey('export-region-x-field'),
              controller: _xController,
              label: 'X position',
              enabled: !_isSaving,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
                signed: true,
              ),
              onChanged: (v) {
                final parsed = double.tryParse(v.trim());
                if (parsed != null) _applyNumericField(x: parsed);
              },
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: UiTextField(
              key: const ValueKey('export-region-y-field'),
              controller: _yController,
              label: 'Y position',
              enabled: !_isSaving,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
                signed: true,
              ),
              onChanged: (v) {
                final parsed = double.tryParse(v.trim());
                if (parsed != null) _applyNumericField(y: parsed);
              },
            ),
          ),
        ],
      ),
      const SizedBox(height: AppSpacing.xs),
      Row(
        children: [
          Expanded(
            child: UiTextField(
              key: const ValueKey('export-region-width-field'),
              controller: _widthController,
              label: 'Width (px)',
              enabled: !_isSaving,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              onChanged: (v) {
                final parsed = double.tryParse(v.trim());
                if (parsed != null && parsed > 0) {
                  _applyNumericField(width: parsed);
                }
              },
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: UiTextField(
              key: const ValueKey('export-region-height-field'),
              controller: _heightController,
              label: 'Height (px)',
              enabled: !_isSaving,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              onChanged: (v) {
                final parsed = double.tryParse(v.trim());
                if (parsed != null && parsed > 0) {
                  _applyNumericField(height: parsed);
                }
              },
            ),
          ),
        ],
      ),
      const SizedBox(height: AppSpacing.sm),
      Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: AppSpacing.xs,
        runSpacing: AppSpacing.xs,
        children: [
          Text('Margin', style: AppTypography.overline(context)),
          for (final pad in _paddingPresets)
            UiButton(
              key: ValueKey('export-padding-${pad.round()}'),
              size: UiButtonSize.xs,
              variant: _options.padding.round() == pad.round()
                  ? UiButtonVariant.primary
                  : UiButtonVariant.outline,
              onPressed: _isSaving ? null : () => _applyTemplates(padding: pad),
              child: Text('${pad.round()}'),
            ),
        ],
      ),
      const SizedBox(height: AppSpacing.xs),
      Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: AppSpacing.xs,
        runSpacing: AppSpacing.xs,
        children: [
          Text('Scale', style: AppTypography.overline(context)),
          for (final sc in _scalePresets)
            UiButton(
              key: ValueKey('export-scale-$sc'),
              size: UiButtonSize.xs,
              variant: (_options.scale - sc).abs() < 0.05
                  ? UiButtonVariant.primary
                  : UiButtonVariant.outline,
              onPressed: _isSaving
                  ? null
                  : () => _updateOptions(
                      _options.copyWith(scale: sc),
                      updateControllers: false,
                    ),
              child: Text(
                sc == sc.roundToDouble() ? '${sc.round()}x' : '${sc}x',
              ),
            ),
        ],
      ),
    ],
  );

  Widget _buildTargetAndFormatPane(
    BuildContext context, {
    required bool jpegMode,
    required String gridLabel,
  }) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const UiSectionHeader(title: 'Export target'),
      const SizedBox(height: AppSpacing.sm),
      _TargetOption(
        target: ExportTarget.currentCanvas,
        label: 'Current canvas',
        description: 'Export the chosen canvas area or view.',
        selected: _options.target,
        enabled: !_isSaving,
        onChanged: _selectTarget,
      ),
      _TargetOption(
        target: ExportTarget.selection,
        label: 'Selection',
        description: widget.hasSelection
            ? 'Export the selected canvas objects.'
            : 'No canvas selection is available.',
        selected: _options.target,
        enabled: widget.hasSelection && !_isSaving,
        onChanged: _selectTarget,
      ),
      _TargetOption(
        target: ExportTarget.selectedFrame,
        label: 'Selected frame',
        description: widget.hasSelectedFrame
            ? 'Export the selected frame.'
            : 'No frame is selected.',
        selected: _options.target,
        enabled: widget.hasSelectedFrame && !_isSaving,
        onChanged: _selectTarget,
      ),
      const SizedBox(height: AppSpacing.sm),
      ExportPresetChooser(
        selected: _selectedPreset,
        label: 'Export format',
        hint: 'Choose a format',
        enabled: !_isSaving,
        onChanged: (preset) => setState(() {
          _selectedPreset = preset;
          _errorMessage = null;
        }),
      ),
      const AppDivider(padding: EdgeInsets.symmetric(vertical: AppSpacing.sm)),
      const UiSectionHeader(title: 'Canvas features in export'),
      const SizedBox(height: AppSpacing.xs),
      UiSwitch(
        key: const ValueKey('export-include-grid-switch'),
        label: Text(gridLabel),
        value: _options.includeGrid,
        enabled: !_isSaving,
        onChange: (v) => _updateOptions(
          _options.copyWith(includeGrid: v),
          updateControllers: false,
        ),
      ),
      UiSwitch(
        key: const ValueKey('export-include-guides-switch'),
        label: const Text('Guides & structural lines'),
        value: _options.includeGuides,
        enabled: !_isSaving,
        onChange: (v) => _updateOptions(
          _options.copyWith(includeGuides: v),
          updateControllers: false,
        ),
      ),
      UiSwitch(
        key: const ValueKey('export-include-rulers-switch'),
        label: const Text('Rulers'),
        value: _options.includeRulers,
        enabled: !_isSaving,
        onChange: (v) => _updateOptions(
          _options.copyWith(includeRulers: v),
          updateControllers: false,
        ),
      ),
      UiSwitch(
        key: const ValueKey('export-include-background-switch'),
        label: Text(
          jpegMode
              ? 'Canvas background (required for JPEG)'
              : 'Canvas background',
        ),
        value: jpegMode ? true : _options.includeBackground,
        enabled: !_isSaving && !jpegMode,
        onChange: (v) => _updateOptions(
          _options.copyWith(includeBackground: v),
          updateControllers: false,
        ),
      ),
      UiSwitch(
        key: const ValueKey('export-include-dimensions-switch'),
        label: const Text('Object dimensions'),
        value: _options.includeDimensions,
        enabled: !_isSaving,
        onChange: (v) => _updateOptions(
          _options.copyWith(includeDimensions: v),
          updateControllers: false,
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final renderTokens =
        widget.renderTokens ?? CanvasRenderTokens.fromAppTokens(tokens);
    final viewportSize = MediaQuery.sizeOf(context);
    final twoColumns = viewportSize.width >= 660;
    final maxWidth = twoColumns ? 656.0 : 560.0;
    final maxHeight = AppResponsive.dialogHeight(context, preferred: 680);
    final compactViewport = viewportSize.height < 580;
    final jpegMode = _selectedPreset.format == ExportPresetFormat.jpeg;
    final activePrecision = widget.precision;
    final gridLabel =
        activePrecision != null &&
            activePrecision.gridPreset != CanvasGridPreset.none
        ? 'Grid (${activePrecision.gridPreset.label} · ${activePrecision.gridSpacing.round()} px)'
        : 'Canvas grid overlay';

    return UiDialog(
      semanticsLabel: 'Export canvas',
      constraints: AppResponsive.dialogConstraints(
        context,
        maxWidth: maxWidth,
        maxHeight: maxHeight,
      ),
      builder: (dialogContext, style) => Padding(
        padding: AppResponsive.dialogPadding(dialogContext),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: AppPageHeader(
                    title: 'EXPORT CENTER',
                    subtitle:
                        'Preview, crop, and configure templates before saving.',
                  ),
                ),
                UiIconButton(
                  icon: LucideIcons.x,
                  tooltip: 'Close export center',
                  onPressed: _isSaving
                      ? null
                      : () => Navigator.pop(dialogContext),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            Flexible(
              child: twoColumns
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.only(
                              right: AppSpacing.sm,
                            ),
                            child: _buildPreviewAndGeometryPane(
                              dialogContext,
                              renderTokens: renderTokens,
                              jpegMode: jpegMode,
                              previewHeight: compactViewport ? 148 : 204,
                            ),
                          ),
                        ),
                        VerticalDivider(
                          width: AppSpacing.md,
                          thickness: AppBorder.thin,
                          color: tokens.panelBorder,
                        ),
                        Expanded(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.only(left: AppSpacing.sm),
                            child: _buildTargetAndFormatPane(
                              dialogContext,
                              jpegMode: jpegMode,
                              gridLabel: gridLabel,
                            ),
                          ),
                        ),
                      ],
                    )
                  : SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _buildTargetAndFormatPane(
                            dialogContext,
                            jpegMode: jpegMode,
                            gridLabel: gridLabel,
                          ),
                          const AppDivider(
                            padding: EdgeInsets.symmetric(
                              vertical: AppSpacing.md,
                            ),
                          ),
                          _buildPreviewAndGeometryPane(
                            dialogContext,
                            renderTokens: renderTokens,
                            jpegMode: jpegMode,
                            previewHeight: 140,
                          ),
                        ],
                      ),
                    ),
            ),
            if (_errorMessage case final message?) ...[
              const SizedBox(height: AppSpacing.sm),
              Semantics(
                liveRegion: true,
                child: Text(
                  message,
                  style: Theme.of(
                    context,
                  ).textTheme.bodyMedium?.copyWith(color: tokens.danger),
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.md),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                UiButton(
                  onPressed: _isSaving
                      ? null
                      : () => Navigator.pop(
                          dialogContext,
                          ExportSaveOutcome.canceled,
                        ),
                  variant: UiButtonVariant.ghost,
                  semanticsLabel: 'Cancel export',
                  child: const Text('Cancel'),
                ),
                UiButton(
                  onPressed: _isSaving ? null : _handleExport,
                  prefix: _isSaving
                      ? const UiProgressIndicator(
                          semanticsLabel: 'Saving export',
                        )
                      : const Icon(LucideIcons.save),
                  semanticsLabel: _isSaving ? 'Saving export' : 'Save export',
                  child: Text(_isSaving ? 'Saving...' : 'Save'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  bool _isTargetAvailable(ExportTarget target) => switch (target) {
    ExportTarget.currentCanvas => true,
    ExportTarget.selection => widget.hasSelection,
    ExportTarget.selectedFrame => widget.hasSelectedFrame,
  };

  void _selectTarget(ExportTarget target) {
    if (!_isTargetAvailable(target) || _isSaving) return;
    _applyTemplates(
      target: target,
      sizeTemplate: target == ExportTarget.currentCanvas
          ? _options.sizeTemplate
          : ExportSizeTemplate.fitContent,
      positionTemplate: target == ExportTarget.currentCanvas
          ? _options.positionTemplate
          : ExportPositionTemplate.selectedTarget,
    );
  }

  Future<void> _handleExport() async {
    if (_isSaving) return;
    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    try {
      final outcome = widget.onExportConfigured != null
          ? await widget.onExportConfigured!(_options, _selectedPreset)
          : await widget.onExport(_options.target, _selectedPreset);
      if (!mounted) return;
      if (outcome == ExportSaveOutcome.failed) {
        setState(() => _errorMessage = 'Export failed. Please try again.');
      } else {
        Navigator.pop(context, outcome);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _errorMessage = 'Export failed. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }
}

class _TargetOption extends StatelessWidget {
  final ExportTarget target;
  final String label;
  final String description;
  final ExportTarget selected;
  final bool enabled;
  final ValueChanged<ExportTarget> onChanged;

  const _TargetOption({
    required this.target,
    required this.label,
    required this.description,
    required this.selected,
    required this.enabled,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
    child: UiRadioChoice(
      value: selected == target,
      enabled: enabled,
      semanticsLabel: label,
      label: Text(label),
      description: Text(description),
      onChange: (_) => onChanged(target),
    ),
  );
}
