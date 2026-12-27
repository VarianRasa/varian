import 'dart:convert';
import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/gestures.dart' show kPrimaryButton;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/features/drawing_paper/domain/models/brush_engine_config.dart';
import 'package:varian/features/drawing_paper/domain/services/brush_engines/brush_format_importer.dart';
import 'package:varian/features/drawing_paper/domain/services/brush_engines/native_bridge/native_engine_runtime.dart';
import 'package:varian/features/drawing_paper/domain/services/brush_engines/saier_capy_engine.dart';
import 'package:varian/features/drawing_paper/domain/services/brush_engines/saier_brush_package_codec.dart';
import 'package:varian/features/drawing_paper/domain/services/brush_engines/unified_brush_engine.dart';
import 'package:varian/features/drawing_paper/domain/services/stylus_input_engine.dart';
import 'package:varian/features/drawing_paper/state/drawing_paper_provider.dart';

enum _StudioSection {
  presets('Presets'),
  stroke('Stroke Path'),
  stabilize('Stabilization'),
  taper('Taper'),
  shape('Shape'),
  grain('Grain'),
  render('Rendering'),
  wetMix('Wet Mix'),
  color('Color Dynamics'),
  dynamics('MyPaint Curves'),
  dual('Dual Brush'),
  p5('p5.brush'),
  stylus('Stylus & Touch'),
  io('Import / Export');

  final String label;

  const _StudioSection(this.label);
}

/// Opens the unified Brush Studio dialog covering libmypaint, Hokusai, Saier,
/// CapyCanvas, p5.brush, live stroke testing, stylus calibration, and I/O.
Future<void> showBrushStudioDialog(
  BuildContext context, {
  required DrawingPaperPayload initialPayload,
}) {
  return showUiDialog<void>(
    context: context,
    useDock: false,
    builder: (dialogContext) {
      final screenSize = MediaQuery.sizeOf(dialogContext);
      final maxW = math.min(screenSize.width - 24.0, 960.0);
      final maxH = math.min(screenSize.height - 24.0, 740.0);
      return UiDialog(
        semanticsLabel: 'Brush Studio',
        constraints: BoxConstraints(maxWidth: maxW, maxHeight: maxH),
        builder: (_, _) => BrushStudioDialog(initialPayload: initialPayload),
      );
    },
  );
}

class BrushStudioDialog extends ConsumerStatefulWidget {
  final DrawingPaperPayload initialPayload;

  const BrushStudioDialog({super.key, required this.initialPayload});

  @override
  ConsumerState<BrushStudioDialog> createState() => _BrushStudioDialogState();
}

class _BrushStudioDialogState extends ConsumerState<BrushStudioDialog> {
  _StudioSection _section = _StudioSection.presets;
  late BrushStudioConfig _draft;
  late TextEditingController _nameController;
  final TextEditingController _ioController = TextEditingController();
  final StylusInputEngine _padInput = StylusInputEngine();
  final List<DrawingStroke> _testStrokes = [];
  List<DrawingStrokePoint> _activeTestPoints = [];
  int? _padPointer;
  String? _padStrokeId;
  StylusSample? _lastSample;
  bool _darkPad = false;
  String? _ioStatus;
  bool _ioError = false;
  MyPaintSetting _selectedCurveSetting = MyPaintSetting.radiusLogarithmic;
  MyPaintInput _selectedCurveInput = MyPaintInput.pressure;
  BrushEngineKind? _presetEngineFilter;

  @override
  void initState() {
    super.initState();
    final state = ref.read(drawingStudioProviderFamily(widget.initialPayload));
    _draft = state.activeEngineConfig ?? BrushStudioConfig.builtInPresets.first;
    _nameController = TextEditingController(text: _draft.name);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _ioController.dispose();
    super.dispose();
  }

  void _updateDraft(BrushStudioConfig next) {
    setState(() => _draft = next);
    ref
        .read(drawingStudioProviderFamily(widget.initialPayload).notifier)
        .setEngineConfig(next);
  }

  void _selectPreset(BrushStudioConfig preset) {
    _nameController.text = preset.name;
    _updateDraft(preset);
  }

  void _saveAsCustom() {
    final trimmed = _nameController.text.trim();
    final name = trimmed.isEmpty ? _draft.name : trimmed;
    final id = _draft.id.startsWith('custom_')
        ? _draft.id
        : 'custom_${DateTime.now().microsecondsSinceEpoch}';
    final saved = _draft.copyWith(id: id, name: name, category: 'Custom');
    ref
        .read(drawingStudioProviderFamily(widget.initialPayload).notifier)
        .saveCustomBrushPreset(saved);
    setState(() {
      _draft = saved;
      _ioStatus = 'Saved preset "${saved.name}".';
      _ioError = false;
    });
  }

  Future<void> _setExportText(String text, String label) async {
    _ioController.text = text;
    var copied = true;
    try {
      await Clipboard.setData(ClipboardData(text: text));
    } on PlatformException {
      copied = false;
    }
    if (!mounted) return;
    setState(() {
      _ioStatus = copied
          ? 'Copied $label.'
          : 'Select and copy the preset text.';
      _ioError = !copied;
    });
  }

  void _importFromText() {
    final raw = _ioController.text.trim();
    if (raw.isEmpty) {
      setState(() {
        _ioStatus = 'Paste preset JSON or a Varian preset code first.';
        _ioError = true;
      });
      return;
    }
    try {
      List<BrushStudioConfig> imported = [];
      if (raw.startsWith('{')) {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          if (decoded['format'] == SaierBrushPackageCodec.format) {
            imported = SaierBrushPackageCodec.decodeAll(raw);
          } else {
            imported = [BrushStudioConfig.fromAnyJson(decoded)];
          }
        }
      } else {
        final decoded = SaierStrokeCodec.decodeShareCardPayload(raw);
        if (decoded != null) imported = [decoded];
      }
      if (imported.isEmpty) {
        throw const FormatException('Unrecognized preset schema');
      }
      final notifier = ref.read(
        drawingStudioProviderFamily(widget.initialPayload).notifier,
      );
      final importStamp = DateTime.now().microsecondsSinceEpoch;
      final saved = [
        for (int i = 0; i < imported.length; i++)
          imported[i].copyWith(
            id: 'custom_import_${importStamp}_$i',
            category: 'Imported',
          ),
      ];
      for (final preset in saved) {
        notifier.saveCustomBrushPreset(preset);
      }
      _selectPreset(saved.first);
      setState(() {
        _ioStatus = imported.length == 1
            ? 'Imported "${saved.first.name}" (${saved.first.engine.label}).'
            : 'Imported ${imported.length} presets from the Saier package.';
        _ioError = false;
      });
    } catch (err) {
      setState(() {
        _ioStatus = 'Import failed: ${err.toString()}';
        _ioError = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final state = ref.watch(drawingStudioProviderFamily(widget.initialPayload));
    final screenSize = MediaQuery.sizeOf(context);
    final isCompact = screenSize.width < 760;
    final maxW = math.min(screenSize.width - 24.0, 960.0);
    final maxH = math.min(screenSize.height - 24.0, 740.0);

    return UiDialog(
      semanticsLabel: 'Brush Studio',
      constraints: BoxConstraints(maxWidth: maxW, maxHeight: maxH),
      builder: (dialogContext, style) {
        return SizedBox(
          width: maxW,
          height: maxH,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.lg,
                  vertical: AppSpacing.md,
                ),
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(
                      color: tokens.panelBorder,
                      width: AppBorder.thin,
                    ),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      LucideIcons.slidersHorizontal,
                      size: AppIconSize.regular,
                      color: tokens.accent,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Row(
                        children: [
                          Flexible(
                            child: Text(
                              'Brush Studio',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(dialogContext)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(
                                    color: tokens.text,
                                    fontWeight: FontWeight.w600,
                                  ),
                            ),
                          ),
                          if (!isCompact) ...[
                            const SizedBox(width: AppSpacing.sm),
                            UiBadge(
                              _draft.engine.label,
                              variant: UiBadgeVariant.secondary,
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Text(
                              NativeBrushEngineRuntime.backendFor(
                                _draft.engine,
                              ).label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(dialogContext)
                                  .textTheme
                                  .labelSmall
                                  ?.copyWith(color: tokens.textMuted),
                            ),
                          ],
                        ],
                      ),
                    ),
                    UiButton(
                      key: const ValueKey('brush-studio-save-preset'),
                      size: UiButtonSize.sm,
                      variant: UiButtonVariant.outline,
                      onPressed: _saveAsCustom,
                      child: const Text('Save Preset'),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    UiIconButton(
                      key: const ValueKey('brush-studio-close'),
                      icon: LucideIcons.x,
                      tooltip: 'Close Brush Studio',
                      onPressed: () => Navigator.of(dialogContext).pop(),
                    ),
                  ],
                ),
              ),

              // Body
              Expanded(
                child: isCompact
                    ? _buildCompactBody(dialogContext, tokens, state)
                    : _buildDesktopBody(dialogContext, tokens, state),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildDesktopBody(
    BuildContext context,
    AppTokens tokens,
    DrawingStudioState state,
  ) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Left navigation rail
        Container(
          width: 164,
          decoration: BoxDecoration(
            border: Border(
              right: BorderSide(
                color: tokens.panelBorder,
                width: AppBorder.thin,
              ),
            ),
          ),
          child: ListView(
            padding: const EdgeInsets.symmetric(
              vertical: AppSpacing.sm,
              horizontal: AppSpacing.xs,
            ),
            children: [
              for (final sec in _StudioSection.values)
                _SectionNavTile(
                  label: sec.label,
                  selected: _section == sec,
                  tokens: tokens,
                  onTap: () => setState(() => _section = sec),
                ),
            ],
          ),
        ),

        // Right workspace: live preview pad + section inspector
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildTestPad(context, tokens, state, height: 146),
              Divider(
                height: 1,
                thickness: AppBorder.thin,
                color: tokens.panelBorder,
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: _buildSectionBody(context, tokens, state),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildCompactBody(
    BuildContext context,
    AppTokens tokens,
    DrawingStudioState state,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 44,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.xs,
            ),
            itemCount: _StudioSection.values.length,
            separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.xs),
            itemBuilder: (context, index) {
              final sec = _StudioSection.values[index];
              final selected = _section == sec;
              return UiPressable(
                borderRadius: BorderRadius.circular(tokens.controlRadius),
                onTap: () => setState(() => _section = sec),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: selected
                        ? tokens.accent.withValues(alpha: 0.14)
                        : tokens.panel,
                    borderRadius: BorderRadius.circular(tokens.controlRadius),
                    border: Border.all(
                      color: selected ? tokens.accent : tokens.panelBorder,
                      width: AppBorder.thin,
                    ),
                  ),
                  child: Text(
                    sec.label,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: selected ? tokens.text : tokens.textMuted,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        _buildTestPad(context, tokens, state, height: 112),
        Divider(
          height: 1,
          thickness: AppBorder.thin,
          color: tokens.panelBorder,
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: _buildSectionBody(context, tokens, state),
          ),
        ),
      ],
    );
  }

  Widget _buildTestPad(
    BuildContext context,
    AppTokens tokens,
    DrawingStudioState state, {
    required double height,
  }) {
    final padBg = _darkPad
        ? Theme.of(context).colorScheme.surfaceContainerLowest
        : Colors.white;
    final inkColor = _darkPad && state.primaryColor.computeLuminance() < 0.08
        ? Colors.white
        : state.primaryColor;
    final sample = _lastSample;

    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.md,
        AppSpacing.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  sample == null
                      ? 'Test pad: draw with mouse, touch, or stylus'
                      : 'P ${(sample.calibratedPressure * 100).round()}%  Tilt ${sample.tiltDegrees.round()}deg  Az ${(sample.azimuth * 180 / math.pi).round()}deg  ${sample.deviceKind.name}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: tokens.textMuted,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              UiIconButton(
                icon: _darkPad ? LucideIcons.sun : LucideIcons.moon,
                tooltip: 'Toggle test pad background',
                size: UiButtonSize.xs,
                onPressed: () => setState(() => _darkPad = !_darkPad),
              ),
              const SizedBox(width: AppSpacing.xs),
              UiButton(
                key: const ValueKey('brush-studio-clear-pad'),
                size: UiButtonSize.xs,
                variant: UiButtonVariant.ghost,
                onPressed: () => setState(() {
                  _testStrokes.clear();
                  _activeTestPoints = [];
                }),
                child: const Text('Clear'),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          ClipRRect(
            borderRadius: BorderRadius.circular(tokens.controlRadius),
            child: Listener(
              onPointerDown: (e) {
                if (_padPointer != null ||
                    e.buttons != kPrimaryButton ||
                    !StylusInputEngine.canDrawWithDevice(
                      e.kind,
                      state.stylusSettings,
                    )) {
                  return;
                }
                _padInput.resetStroke();
                final s = _padInput.capture(e, settings: state.stylusSettings);
                setState(() {
                  _padPointer = e.pointer;
                  _padStrokeId = 'pad_${DateTime.now().microsecondsSinceEpoch}';
                  _lastSample = s;
                  _activeTestPoints = [s.toStrokePoint(e.localPosition)];
                });
              },
              onPointerMove: (e) {
                if (_padPointer != e.pointer) return;
                final s = _padInput.capture(e, settings: state.stylusSettings);
                setState(() {
                  _lastSample = s;
                  _activeTestPoints.add(s.toStrokePoint(e.localPosition));
                });
              },
              onPointerUp: (e) {
                if (_padPointer != e.pointer) return;
                setState(() {
                  if (_activeTestPoints.isNotEmpty) {
                    _testStrokes.add(
                      DrawingStroke(
                        id: _padStrokeId!,
                        brush: state.activeBrush,
                        color: inkColor,
                        size: state.brushSize,
                        opacity: state.brushOpacity,
                        points: _activeTestPoints,
                        engineConfigJson: _draft.toJson(),
                      ),
                    );
                  }
                  _padPointer = null;
                  _padStrokeId = null;
                  _activeTestPoints = [];
                });
              },
              onPointerCancel: (e) {
                if (_padPointer != e.pointer) return;
                setState(() {
                  _padPointer = null;
                  _padStrokeId = null;
                  _activeTestPoints = [];
                });
              },
              child: Container(
                key: const ValueKey('brush-studio-test-pad'),
                height: height,
                decoration: BoxDecoration(
                  color: padBg,
                  borderRadius: BorderRadius.circular(tokens.controlRadius),
                  border: Border.all(
                    color: tokens.panelBorder,
                    width: AppBorder.thin,
                  ),
                ),
                child: CustomPaint(
                  painter: _TestPadPainter(
                    config: _draft,
                    strokes: _testStrokes,
                    activePoints: _activeTestPoints,
                    inkColor: inkColor,
                    paperColor: padBg,
                    liveStrokeId: _padStrokeId,
                    brushSize: state.brushSize,
                    opacity: state.brushOpacity,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionBody(
    BuildContext context,
    AppTokens tokens,
    DrawingStudioState state,
  ) {
    return switch (_section) {
      _StudioSection.presets => _buildPresetsSection(context, tokens, state),
      _StudioSection.stroke => _buildStrokeSection(context, tokens),
      _StudioSection.stabilize => _buildStabilizeSection(context, tokens),
      _StudioSection.taper => _buildTaperSection(context, tokens),
      _StudioSection.shape => _buildShapeSection(context, tokens),
      _StudioSection.grain => _buildGrainSection(context, tokens),
      _StudioSection.render => _buildRenderSection(context, tokens),
      _StudioSection.wetMix => _buildWetMixSection(context, tokens),
      _StudioSection.color => _buildColorSection(context, tokens),
      _StudioSection.dynamics => _buildDynamicsSection(context, tokens),
      _StudioSection.dual => _buildDualBrushSection(context, tokens),
      _StudioSection.p5 => _buildP5Section(context, tokens),
      _StudioSection.stylus => _buildStylusSection(context, tokens, state),
      _StudioSection.io => _buildIoSection(context, tokens),
    };
  }

  Widget _buildPresetsSection(
    BuildContext context,
    AppTokens tokens,
    DrawingStudioState state,
  ) {
    final allPresets = [
      ...state.customBrushPresets,
      ...BrushStudioConfig.builtInPresets,
    ];
    final filtered = _presetEngineFilter == null
        ? allPresets
        : _presetEngineFilter == BrushEngineKind.custom
        ? state.customBrushPresets
        : allPresets.where((p) => p.engine == _presetEngineFilter).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        UiTextField(
          key: const ValueKey('brush-studio-name-field'),
          controller: _nameController,
          hint: 'Preset name',
          onChanged: (v) => setState(() => _draft = _draft.copyWith(name: v)),
        ),
        const SizedBox(height: AppSpacing.md),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            _FilterChip(
              label: 'All brushes',
              selected: _presetEngineFilter == null,
              tokens: tokens,
              onTap: () => setState(() => _presetEngineFilter = null),
            ),
            for (final eng in const [
              BrushEngineKind.libmypaint,
              BrushEngineKind.hokusai,
              BrushEngineKind.saier,
              BrushEngineKind.capycanvas,
              BrushEngineKind.p5brush,
              BrushEngineKind.custom,
            ])
              _FilterChip(
                label: eng.label,
                selected: _presetEngineFilter == eng,
                tokens: tokens,
                onTap: () => setState(
                  () => _presetEngineFilter = _presetEngineFilter == eng
                      ? null
                      : eng,
                ),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        if (filtered.isEmpty)
          UiEmptyState(
            icon: LucideIcons.brush,
            title: 'No presets for ${_presetEngineFilter?.label ?? "filter"}',
            message: 'Save a custom brush to keep it in this list.',
          )
        else
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = (constraints.maxWidth / 154).floor().clamp(1, 5);
              final tileWidth =
                  (constraints.maxWidth - (columns - 1) * AppSpacing.sm) /
                  columns;
              return Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: [
                  for (final preset in filtered)
                    SizedBox(
                      width: tileWidth,
                      child: _PresetTile(
                        preset: preset,
                        selected: preset.id == _draft.id,
                        tokens: tokens,
                        onTap: () => _selectPreset(preset),
                        onDelete: preset.id.startsWith('custom_')
                            ? () => ref
                                  .read(
                                    drawingStudioProviderFamily(
                                      widget.initialPayload,
                                    ).notifier,
                                  )
                                  .deleteCustomBrushPreset(preset.id)
                            : null,
                      ),
                    ),
                ],
              );
            },
          ),
      ],
    );
  }

  Widget _buildStrokeSection(BuildContext context, AppTokens tokens) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const UiSectionHeader(title: 'STROKE PATH'),
        const SizedBox(height: AppSpacing.sm),
        _ParamSlider(
          label: 'Spacing',
          valueLabel: '${(_draft.spacing * 100).round()}%',
          value: _draft.spacing,
          min: 0.04,
          max: 1.5,
          onChanged: (v) => _updateDraft(_draft.copyWith(spacing: v)),
        ),
        _ParamSlider(
          label: 'Scatter',
          valueLabel: '${(_draft.scatter * 100).round()}%',
          value: _draft.scatter,
          min: 0.0,
          max: 2.0,
          onChanged: (v) => _updateDraft(
            _draft.copyWith(
              scatter: v,
              saier: _draft.saier.copyWith(scatter: v),
            ),
          ),
        ),
        _ParamSlider(
          label: 'Position Jitter',
          valueLabel: '${(_draft.jitter * 100).round()}%',
          value: _draft.jitter,
          min: 0.0,
          max: 2.0,
          onChanged: (v) => _updateDraft(
            _draft.copyWith(
              jitter: v,
              saier: _draft.saier.copyWith(positionJitter: v),
            ),
          ),
        ),
        _ParamSlider(
          label: 'Speed to width (Saier)',
          valueLabel: _draft.saier.speedWidthInfluence.toStringAsFixed(2),
          value: _draft.saier.speedWidthInfluence,
          min: -1.0,
          max: 1.0,
          onChanged: (v) => _updateDraft(
            _draft.copyWith(
              saier: _draft.saier.copyWith(speedWidthInfluence: v),
            ),
          ),
        ),
        _ParamSlider(
          label: 'Dabs per Radius (MyPaint)',
          valueLabel: _draft.myPaint
              .valueOf(MyPaintSetting.dabsPerActualRadius)
              .toStringAsFixed(1),
          value: _draft.myPaint.valueOf(MyPaintSetting.dabsPerActualRadius),
          min: 0.5,
          max: 6.0,
          onChanged: (v) => _updateDraft(
            _draft.copyWith(
              myPaint: _draft.myPaint.withBaseValue(
                MyPaintSetting.dabsPerActualRadius,
                v,
              ),
            ),
          ),
        ),
        _ParamSlider(
          label: 'Offset Random (MyPaint)',
          valueLabel: _draft.myPaint
              .valueOf(MyPaintSetting.offsetByRandom)
              .toStringAsFixed(2),
          value: _draft.myPaint.valueOf(MyPaintSetting.offsetByRandom),
          min: 0.0,
          max: 4.0,
          onChanged: (v) => _updateDraft(
            _draft.copyWith(
              myPaint: _draft.myPaint.withBaseValue(
                MyPaintSetting.offsetByRandom,
                v,
              ),
            ),
          ),
        ),
        UiSwitch(
          label: const Text('Document-space coordinate lock (Saier)'),
          value: _draft.saier.documentSpaceLock,
          onChange: (v) => _updateDraft(
            _draft.copyWith(saier: _draft.saier.copyWith(documentSpaceLock: v)),
          ),
        ),
      ],
    );
  }

  Widget _buildStabilizeSection(BuildContext context, AppTokens tokens) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const UiSectionHeader(title: 'STABILIZATION & TRACKING'),
        const SizedBox(height: AppSpacing.sm),
        _ParamSlider(
          label: 'Streamline',
          valueLabel: '${(_draft.streamline * 100).round()}%',
          value: _draft.streamline,
          min: 0.0,
          max: 1.0,
          onChanged: (v) => _updateDraft(_draft.copyWith(streamline: v)),
        ),
        _ParamSlider(
          label: 'Slow Tracking (MyPaint)',
          valueLabel: _draft.myPaint
              .valueOf(MyPaintSetting.slowTracking)
              .toStringAsFixed(1),
          value: _draft.myPaint.valueOf(MyPaintSetting.slowTracking),
          min: 0.0,
          max: 10.0,
          onChanged: (v) => _updateDraft(
            _draft.copyWith(
              myPaint: _draft.myPaint.withBaseValue(
                MyPaintSetting.slowTracking,
                v,
              ),
            ),
          ),
        ),
        _ParamSlider(
          label: 'Tracking Noise (MyPaint)',
          valueLabel: _draft.myPaint
              .valueOf(MyPaintSetting.trackingNoise)
              .toStringAsFixed(2),
          value: _draft.myPaint.valueOf(MyPaintSetting.trackingNoise),
          min: 0.0,
          max: 6.0,
          onChanged: (v) => _updateDraft(
            _draft.copyWith(
              myPaint: _draft.myPaint.withBaseValue(
                MyPaintSetting.trackingNoise,
                v,
              ),
            ),
          ),
        ),
        _ParamSlider(
          label: 'Direction Filter',
          valueLabel: _draft.myPaint
              .valueOf(MyPaintSetting.directionFilter)
              .toStringAsFixed(1),
          value: _draft.myPaint.valueOf(MyPaintSetting.directionFilter),
          min: 0.0,
          max: 10.0,
          onChanged: (v) => _updateDraft(
            _draft.copyWith(
              myPaint: _draft.myPaint.withBaseValue(
                MyPaintSetting.directionFilter,
                v,
              ),
            ),
          ),
        ),
        _ParamSlider(
          label: 'Spline Tightness (p5.brush)',
          valueLabel: _draft.p5.splineTightness.toStringAsFixed(2),
          value: _draft.p5.splineTightness,
          min: 0.0,
          max: 1.0,
          onChanged: (v) => _updateDraft(
            _draft.copyWith(p5: _draft.p5.copyWith(splineTightness: v)),
          ),
        ),
      ],
    );
  }

  Widget _buildTaperSection(BuildContext context, AppTokens tokens) {
    final cc = _draft.capy;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const UiSectionHeader(title: 'UNIVERSAL TAPER (CAPYCANVAS & SAIER)'),
        const SizedBox(height: AppSpacing.sm),
        UiSwitch(
          label: const Text('Pressure-free taper (for mouse and finger)'),
          value: cc.taperPressureFree,
          onChange: (v) => _updateDraft(
            _draft.copyWith(capy: cc.copyWith(taperPressureFree: v)),
          ),
        ),
        _ParamSlider(
          label: 'Start Taper Length',
          valueLabel: '${(cc.taperStartLength * 100).round()}%',
          value: cc.taperStartLength,
          min: 0.0,
          max: 0.45,
          onChanged: (v) => _updateDraft(
            _draft.copyWith(
              capy: cc.copyWith(taperStartLength: v),
              saier: _draft.saier.copyWith(startTaper: v),
            ),
          ),
        ),
        _ParamSlider(
          label: 'End Taper Length',
          valueLabel: '${(cc.taperEndLength * 100).round()}%',
          value: cc.taperEndLength,
          min: 0.0,
          max: 0.45,
          onChanged: (v) => _updateDraft(
            _draft.copyWith(
              capy: cc.copyWith(taperEndLength: v),
              saier: _draft.saier.copyWith(endTaper: v),
            ),
          ),
        ),
        _ParamSlider(
          label: 'Tip Scale',
          valueLabel: '${(cc.taperTipScale * 100).round()}%',
          value: cc.taperTipScale,
          min: 0.02,
          max: 1.0,
          onChanged: (v) => _updateDraft(
            _draft.copyWith(capy: cc.copyWith(taperTipScale: v)),
          ),
        ),
        _ParamSlider(
          label: 'Taper Opacity Fade',
          valueLabel: '${(cc.taperOpacity * 100).round()}%',
          value: cc.taperOpacity,
          min: 0.0,
          max: 1.0,
          onChanged: (v) =>
              _updateDraft(_draft.copyWith(capy: cc.copyWith(taperOpacity: v))),
        ),
      ],
    );
  }

  Widget _buildShapeSection(BuildContext context, AppTokens tokens) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const UiSectionHeader(title: 'TIP SHAPE & ORIENTATION'),
        const SizedBox(height: AppSpacing.sm),
        _ParamSlider(
          label: 'Hardness',
          valueLabel: '${(_draft.hardness * 100).round()}%',
          value: _draft.hardness,
          min: 0.05,
          max: 1.0,
          onChanged: (v) => _updateDraft(
            _draft.copyWith(
              hardness: v,
              myPaint: _draft.myPaint.withBaseValue(MyPaintSetting.hardness, v),
            ),
          ),
        ),
        _ParamSlider(
          label: 'Roundness',
          valueLabel: '${(_draft.roundness * 100).round()}%',
          value: _draft.roundness,
          min: 0.1,
          max: 1.0,
          onChanged: (v) => _updateDraft(
            _draft.copyWith(
              roundness: v,
              saier: _draft.saier.copyWith(roundness: v),
              capy: _draft.capy.copyWith(ellipseAxisRatio: v),
            ),
          ),
        ),
        _ParamSlider(
          label: 'Tip Angle',
          valueLabel: '${_draft.angle.round()}deg',
          value: _draft.angle,
          min: 0.0,
          max: 180.0,
          onChanged: (v) => _updateDraft(
            _draft.copyWith(
              angle: v,
              saier: _draft.saier.copyWith(angle: v),
            ),
          ),
        ),
        _ParamSlider(
          label: 'Pixel Feather (Anti-aliasing)',
          valueLabel: _draft.myPaint
              .valueOf(MyPaintSetting.antiAliasing)
              .toStringAsFixed(1),
          value: _draft.myPaint.valueOf(MyPaintSetting.antiAliasing),
          min: 0.0,
          max: 5.0,
          onChanged: (v) => _updateDraft(
            _draft.copyWith(
              myPaint: _draft.myPaint.withBaseValue(
                MyPaintSetting.antiAliasing,
                v,
              ),
            ),
          ),
        ),
        UiSwitch(
          label: const Text('Follow stroke direction / stylus azimuth'),
          value: _draft.azimuthFollow,
          onChange: (v) => _updateDraft(
            _draft.copyWith(
              azimuthFollow: v,
              saier: _draft.saier.copyWith(followDirection: v),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildGrainSection(BuildContext context, AppTokens tokens) {
    final items = {for (final t in CapyPaperTexture.values) t.label: t};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const UiSectionHeader(title: 'PAPER TOOTH (38 CAPYCANVAS TEXTURES)'),
        const SizedBox(height: AppSpacing.sm),
        UiSelect<CapyPaperTexture>(
          label: 'Paper Texture',
          value: _draft.capy.paperTexture,
          items: items,
          onChanged: (tex) {
            if (tex == null) return;
            _updateDraft(
              _draft.copyWith(
                capy: _draft.capy.copyWith(paperTexture: tex),
                saier: _draft.saier.copyWith(paperTexture: tex),
              ),
            );
          },
        ),
        if (_draft.saier.textureAssets.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.sm),
          UiSelect<String>(
            label: 'Imported paper texture asset',
            value: _draft.capy.textureAsset?.id ?? 'procedural',
            items: {
              'Procedural texture': 'procedural',
              for (final asset in _draft.saier.textureAssets)
                '${asset.name} (${asset.id})': asset.id,
            },
            onChanged: (id) {
              if (id == null) return;
              final asset = _draft.saier.textureAssets
                  .where((candidate) => candidate.id == id)
                  .firstOrNull;
              _updateDraft(
                _draft.copyWith(
                  capy: _draft.capy.copyWith(
                    textureAsset: asset,
                    clearTextureAsset: id == 'procedural',
                  ),
                ),
              );
            },
          ),
        ],
        const SizedBox(height: AppSpacing.sm),
        _ParamSlider(
          label: 'Grain Depth',
          valueLabel: '${(_draft.capy.textureDepth * 100).round()}%',
          value: _draft.capy.textureDepth,
          min: 0.0,
          max: 1.0,
          onChanged: (v) => _updateDraft(
            _draft.copyWith(
              capy: _draft.capy.copyWith(textureDepth: v),
              saier: _draft.saier.copyWith(paperTextureStrength: v),
            ),
          ),
        ),
        _ParamSlider(
          label: 'Grain Scale',
          valueLabel: '${_draft.capy.textureScale.toStringAsFixed(2)}x',
          value: _draft.capy.textureScale,
          min: 0.25,
          max: 4.0,
          onChanged: (v) => _updateDraft(
            _draft.copyWith(capy: _draft.capy.copyWith(textureScale: v)),
          ),
        ),
        _ParamSlider(
          label: 'Tilt Shading',
          valueLabel: '${(_draft.capy.tiltShading * 100).round()}%',
          value: _draft.capy.tiltShading,
          min: 0.0,
          max: 1.0,
          onChanged: (v) => _updateDraft(
            _draft.copyWith(capy: _draft.capy.copyWith(tiltShading: v)),
          ),
        ),
      ],
    );
  }

  Widget _buildRenderSection(BuildContext context, AppTokens tokens) {
    final modes = {
      for (final m in const [
        BlendMode.srcOver,
        BlendMode.multiply,
        BlendMode.screen,
        BlendMode.overlay,
        BlendMode.darken,
        BlendMode.lighten,
        BlendMode.colorBurn,
        BlendMode.colorDodge,
        BlendMode.softLight,
      ])
        m.name: m.name,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const UiSectionHeader(title: 'RENDERING & HOKUSAI FIX15'),
        const SizedBox(height: AppSpacing.sm),
        UiSelect<String>(
          label: 'Blend Mode',
          value: _draft.blendModeName,
          items: modes,
          onChanged: (v) {
            if (v != null) _updateDraft(_draft.copyWith(blendModeName: v));
          },
        ),
        const SizedBox(height: AppSpacing.sm),
        _ParamSlider(
          label: 'Flow',
          valueLabel: '${(_draft.flow * 100).round()}%',
          value: _draft.flow,
          min: 0.05,
          max: 1.0,
          onChanged: (v) => _updateDraft(_draft.copyWith(flow: v)),
        ),
        _ParamSlider(
          label: 'Linearize Opacity (MyPaint)',
          valueLabel: _draft.myPaint
              .valueOf(MyPaintSetting.opaqueLinearize)
              .toStringAsFixed(2),
          value: _draft.myPaint.valueOf(MyPaintSetting.opaqueLinearize),
          min: 0.0,
          max: 3.0,
          onChanged: (v) => _updateDraft(
            _draft.copyWith(
              myPaint: _draft.myPaint.withBaseValue(
                MyPaintSetting.opaqueLinearize,
                v,
              ),
            ),
          ),
        ),
        UiSwitch(
          label: const Text('Hokusai fix15 fixed-point math (64x64 tiles)'),
          value: _draft.myPaint.useFix15Math,
          onChange: (v) => _updateDraft(
            _draft.copyWith(
              engine: v ? BrushEngineKind.hokusai : _draft.engine,
              myPaint: _draft.myPaint.copyWith(useFix15Math: v),
            ),
          ),
        ),
        UiSwitch(
          label: const Text('Snap to pixel (woodblock crisp edges)'),
          value: _draft.myPaint.valueOf(MyPaintSetting.snapToPixel) > 0.5,
          onChange: (v) => _updateDraft(
            _draft.copyWith(
              myPaint: _draft.myPaint.withBaseValue(
                MyPaintSetting.snapToPixel,
                v ? 1.0 : 0.0,
              ),
            ),
          ),
        ),
        UiSwitch(
          label: const Text('Lock Alpha'),
          value: _draft.lockAlpha,
          onChange: (v) => _updateDraft(
            _draft.copyWith(
              lockAlpha: v,
              saier: _draft.saier.copyWith(lockAlpha: v),
              myPaint: _draft.myPaint.withBaseValue(
                MyPaintSetting.lockAlpha,
                v ? 1.0 : 0.0,
              ),
            ),
          ),
        ),
        UiSwitch(
          label: const Text('Clipping Mask (Saier)'),
          value: _draft.saier.clippingMask,
          onChange: (v) => _updateDraft(
            _draft.copyWith(saier: _draft.saier.copyWith(clippingMask: v)),
          ),
        ),
        UiSwitch(
          label: const Text('Luminance Mask (Saier)'),
          value: _draft.saier.luminanceMask,
          onChange: (v) => _updateDraft(
            _draft.copyWith(saier: _draft.saier.copyWith(luminanceMask: v)),
          ),
        ),
      ],
    );
  }

  Widget _buildWetMixSection(BuildContext context, AppTokens tokens) {
    final cc = _draft.capy;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const UiSectionHeader(title: 'WATERCOLOR, OIL & SMUDGE'),
        const SizedBox(height: AppSpacing.sm),
        UiSwitch(
          label: const Text('Close a near-loop and fill the watercolor gap'),
          value: cc.gapCloseFill,
          onChange: (v) =>
              _updateDraft(_draft.copyWith(capy: cc.copyWith(gapCloseFill: v))),
        ),
        UiSwitch(
          label: const Text('Spectral RYB pigment mixing'),
          value: cc.spectralMix,
          onChange: (v) =>
              _updateDraft(_draft.copyWith(capy: cc.copyWith(spectralMix: v))),
        ),
        _ParamSlider(
          label: 'Wetness (Watercolor)',
          valueLabel: '${(cc.wetness * 100).round()}%',
          value: cc.wetness,
          min: 0.0,
          max: 1.0,
          onChanged: (v) =>
              _updateDraft(_draft.copyWith(capy: cc.copyWith(wetness: v))),
        ),
        _ParamSlider(
          label: 'Bleed',
          valueLabel: '${(cc.bleed * 100).round()}%',
          value: cc.bleed,
          min: 0.0,
          max: 1.0,
          onChanged: (v) =>
              _updateDraft(_draft.copyWith(capy: cc.copyWith(bleed: v))),
        ),
        _ParamSlider(
          label: 'Edge Darkening',
          valueLabel: '${(cc.edgeDarkening * 100).round()}%',
          value: cc.edgeDarkening,
          min: 0.0,
          max: 1.0,
          onChanged: (v) => _updateDraft(
            _draft.copyWith(capy: cc.copyWith(edgeDarkening: v)),
          ),
        ),
        _ParamSlider(
          label: 'Pigment Lift',
          valueLabel: '${(cc.pigmentLift * 100).round()}%',
          value: cc.pigmentLift,
          min: 0.0,
          max: 1.0,
          onChanged: (v) =>
              _updateDraft(_draft.copyWith(capy: cc.copyWith(pigmentLift: v))),
        ),
        _ParamSlider(
          label: 'Oil Paint Load',
          valueLabel: '${(cc.paintLoad * 100).round()}%',
          value: cc.paintLoad,
          min: 0.0,
          max: 1.0,
          onChanged: (v) =>
              _updateDraft(_draft.copyWith(capy: cc.copyWith(paintLoad: v))),
        ),
        _ParamSlider(
          label: 'Color Pickup',
          valueLabel: '${(cc.colorPickup * 100).round()}%',
          value: cc.colorPickup,
          min: 0.0,
          max: 1.0,
          onChanged: (v) =>
              _updateDraft(_draft.copyWith(capy: cc.copyWith(colorPickup: v))),
        ),
        _ParamSlider(
          label: 'Impasto Depth',
          valueLabel: '${(cc.impastoDepth * 100).round()}%',
          value: cc.impastoDepth,
          min: 0.0,
          max: 1.0,
          onChanged: (v) =>
              _updateDraft(_draft.copyWith(capy: cc.copyWith(impastoDepth: v))),
        ),
        _ParamSlider(
          label: 'Smudge (MyPaint)',
          valueLabel:
              '${(_draft.myPaint.valueOf(MyPaintSetting.smudge) * 100).round()}%',
          value: _draft.myPaint.valueOf(MyPaintSetting.smudge),
          min: 0.0,
          max: 1.0,
          onChanged: (v) => _updateDraft(
            _draft.copyWith(
              myPaint: _draft.myPaint.withBaseValue(MyPaintSetting.smudge, v),
            ),
          ),
        ),
        _ParamSlider(
          label: 'Smudge Length',
          valueLabel:
              '${(_draft.myPaint.valueOf(MyPaintSetting.smudgeLength) * 100).round()}%',
          value: _draft.myPaint.valueOf(MyPaintSetting.smudgeLength),
          min: 0.0,
          max: 1.0,
          onChanged: (v) => _updateDraft(
            _draft.copyWith(
              myPaint: _draft.myPaint.withBaseValue(
                MyPaintSetting.smudgeLength,
                v,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildColorSection(BuildContext context, AppTokens tokens) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const UiSectionHeader(title: 'COLOR & DUAL-MIX DYNAMICS'),
        const SizedBox(height: AppSpacing.sm),
        _ParamSlider(
          label: 'Hue Jitter',
          valueLabel: '${(_draft.hueJitter * 100).round()}%',
          value: _draft.hueJitter,
          min: 0.0,
          max: 1.0,
          onChanged: (v) => _updateDraft(_draft.copyWith(hueJitter: v)),
        ),
        _ParamSlider(
          label: 'Saturation Jitter',
          valueLabel: '${(_draft.saturationJitter * 100).round()}%',
          value: _draft.saturationJitter,
          min: 0.0,
          max: 1.0,
          onChanged: (v) => _updateDraft(_draft.copyWith(saturationJitter: v)),
        ),
        _ParamSlider(
          label: 'Lightness Jitter',
          valueLabel: '${(_draft.lightnessJitter * 100).round()}%',
          value: _draft.lightnessJitter,
          min: 0.0,
          max: 1.0,
          onChanged: (v) => _updateDraft(_draft.copyWith(lightnessJitter: v)),
        ),
        _ParamSlider(
          label: 'Dual-Color Mix (Saier)',
          valueLabel: '${(_draft.saier.dualColorMix * 100).round()}%',
          value: _draft.saier.dualColorMix,
          min: 0.0,
          max: 1.0,
          onChanged: (v) => _updateDraft(
            _draft.copyWith(saier: _draft.saier.copyWith(dualColorMix: v)),
          ),
        ),
        _ParamSlider(
          label: 'Size Jitter',
          valueLabel: '${(_draft.saier.sizeJitter * 100).round()}%',
          value: _draft.saier.sizeJitter,
          min: 0.0,
          max: 1.0,
          onChanged: (v) => _updateDraft(
            _draft.copyWith(saier: _draft.saier.copyWith(sizeJitter: v)),
          ),
        ),
        _ParamSlider(
          label: 'Opacity Jitter',
          valueLabel: '${(_draft.saier.opacityJitter * 100).round()}%',
          value: _draft.saier.opacityJitter,
          min: 0.0,
          max: 1.0,
          onChanged: (v) => _updateDraft(
            _draft.copyWith(saier: _draft.saier.copyWith(opacityJitter: v)),
          ),
        ),
      ],
    );
  }

  Widget _buildDynamicsSection(BuildContext context, AppTokens tokens) {
    final activeCurve =
        _draft.myPaint.curvesFor(_selectedCurveSetting)[_selectedCurveInput] ??
        DynamicsCurve.linear;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const UiSectionHeader(title: 'LIBMYPAINT & HOKUSAI INPUT CURVES'),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            Expanded(
              child: UiSelect<MyPaintSetting>(
                label: 'Setting',
                value: _selectedCurveSetting,
                items: {for (final s in MyPaintSetting.values) s.label: s},
                onChanged: (s) {
                  if (s != null) setState(() => _selectedCurveSetting = s);
                },
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: UiSelect<MyPaintInput>(
                label: 'Input',
                value: _selectedCurveInput,
                items: {for (final inp in MyPaintInput.values) inp.label: inp},
                onChanged: (inp) {
                  if (inp != null) setState(() => _selectedCurveInput = inp);
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        _CurveEditorPad(
          points: activeCurve.points,
          tokens: tokens,
          onChanged: (pts) => _updateDraft(
            _draft.copyWith(
              myPaint: _draft.myPaint.withCurve(
                _selectedCurveSetting,
                _selectedCurveInput,
                DynamicsCurve(points: pts),
              ),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        _ParamSlider(
          label: '${_selectedCurveSetting.label} base value',
          valueLabel: _draft.myPaint
              .valueOf(_selectedCurveSetting)
              .toStringAsFixed(2),
          value: _draft.myPaint.valueOf(_selectedCurveSetting),
          min: _selectedCurveSetting.min,
          max: _selectedCurveSetting.max,
          onChanged: (value) => _updateDraft(
            _draft.copyWith(
              myPaint: _draft.myPaint.withBaseValue(
                _selectedCurveSetting,
                value,
              ),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            UiButton(
              size: UiButtonSize.xs,
              variant: UiButtonVariant.outline,
              onPressed: () => _updateDraft(
                _draft.copyWith(
                  myPaint: _draft.myPaint.withCurve(
                    _selectedCurveSetting,
                    _selectedCurveInput,
                    DynamicsCurve.linear,
                  ),
                ),
              ),
              child: const Text('Linear'),
            ),
            const SizedBox(width: AppSpacing.xs),
            UiButton(
              size: UiButtonSize.xs,
              variant: UiButtonVariant.ghost,
              onPressed: () => _updateDraft(
                _draft.copyWith(
                  myPaint: _draft.myPaint.withCurve(
                    _selectedCurveSetting,
                    _selectedCurveInput,
                    null,
                  ),
                ),
              ),
              child: const Text('Clear Mapping'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildP5Section(BuildContext context, AppTokens tokens) {
    final p5 = _draft.p5;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const UiSectionHeader(title: 'P5.BRUSH NATURAL MEDIA & FIELDS'),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            Expanded(
              child: UiSelect<P5BrushArchetype>(
                label: 'Archetype',
                value: p5.archetype,
                items: {for (final a in P5BrushArchetype.values) a.wireName: a},
                onChanged: (v) {
                  if (v == null) return;
                  _updateDraft(
                    _draft.copyWith(
                      engine: BrushEngineKind.p5brush,
                      p5: p5.withArchetypePreset(v),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: UiSelect<P5TipType>(
                label: 'Tip Type',
                value: p5.tipType,
                items: {for (final t in P5TipType.values) t.wireName: t},
                onChanged: (v) {
                  if (v == null) return;
                  _updateDraft(
                    _draft.copyWith(
                      engine: BrushEngineKind.p5brush,
                      p5: p5.copyWith(tipType: v),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
        if (_draft.saier.tipAssets.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.sm),
          UiSelect<String>(
            label: 'Imported custom tip',
            value: p5.tipAsset?.id ?? 'none',
            items: {
              'Built-in tip': 'none',
              for (final asset in _draft.saier.tipAssets)
                '${asset.name} (${asset.id})': asset.id,
            },
            onChanged: (id) {
              if (id == null) return;
              final asset = _draft.saier.tipAssets
                  .where((candidate) => candidate.id == id)
                  .firstOrNull;
              _updateDraft(
                _draft.copyWith(
                  engine: BrushEngineKind.p5brush,
                  p5: p5.copyWith(
                    tipAsset: asset,
                    tipType: asset == null
                        ? P5TipType.defaultTip
                        : P5TipType.custom,
                    clearTipAsset: asset == null,
                  ),
                ),
              );
            },
          ),
        ],
        const SizedBox(height: AppSpacing.sm),
        _ParamSlider(
          label: 'Weight',
          valueLabel: p5.weight.toStringAsFixed(1),
          value: p5.weight,
          min: 0.2,
          max: 8.0,
          onChanged: (v) => _updateDraft(
            _draft.copyWith(
              engine: BrushEngineKind.p5brush,
              p5: p5.copyWith(weight: v),
            ),
          ),
        ),
        _ParamSlider(
          label: 'Vibration',
          valueLabel: p5.vibration.toStringAsFixed(2),
          value: p5.vibration,
          min: 0.0,
          max: 8.0,
          onChanged: (v) => _updateDraft(
            _draft.copyWith(
              engine: BrushEngineKind.p5brush,
              p5: p5.copyWith(vibration: v),
            ),
          ),
        ),
        _ParamSlider(
          label: 'Definition',
          valueLabel: p5.definition.toStringAsFixed(2),
          value: p5.definition,
          min: 0.05,
          max: 1.0,
          onChanged: (v) => _updateDraft(
            _draft.copyWith(
              engine: BrushEngineKind.p5brush,
              p5: p5.copyWith(definition: v),
            ),
          ),
        ),
        _ParamSlider(
          label: 'Quality / grain density',
          valueLabel: p5.quality.round().toString(),
          value: p5.quality,
          min: 1,
          max: 24,
          onChanged: (v) =>
              _updateDraft(_draft.copyWith(p5: p5.copyWith(quality: v))),
        ),
        _ParamSlider(
          label: 'Opacity',
          valueLabel: '${(p5.opacity / 255 * 100).round()}%',
          value: p5.opacity,
          min: 5,
          max: 255,
          onChanged: (v) =>
              _updateDraft(_draft.copyWith(p5: p5.copyWith(opacity: v))),
        ),
        _ParamSlider(
          label: 'Stamp spacing',
          valueLabel: p5.spacing.toStringAsFixed(2),
          value: p5.spacing,
          min: 0.05,
          max: 3.0,
          onChanged: (v) =>
              _updateDraft(_draft.copyWith(p5: p5.copyWith(spacing: v))),
        ),
        _ParamSlider(
          label: 'Spline tightness',
          valueLabel: p5.splineTightness.toStringAsFixed(2),
          value: p5.splineTightness,
          min: 0.0,
          max: 1.0,
          onChanged: (v) => _updateDraft(
            _draft.copyWith(p5: p5.copyWith(splineTightness: v)),
          ),
        ),
        UiSwitch(
          label: const Text('Blend marker strokes'),
          value: p5.blend,
          onChange: (v) =>
              _updateDraft(_draft.copyWith(p5: p5.copyWith(blend: v))),
        ),
        if (p5.tipType == P5TipType.marker ||
            p5.tipType == P5TipType.custom ||
            p5.tipType == P5TipType.image)
          UiSwitch(
            label: const Text('Use a flat marker nib'),
            value: p5.markerTip,
            onChange: (v) =>
                _updateDraft(_draft.copyWith(p5: p5.copyWith(markerTip: v))),
          ),
        if (p5.tipType == P5TipType.marker) ...[
          _ParamSlider(
            label: 'Chisel nib angle',
            valueLabel: '${p5.nibAngle.round()}deg',
            value: p5.nibAngle,
            min: -180.0,
            max: 180.0,
            onChanged: (v) =>
                _updateDraft(_draft.copyWith(p5: p5.copyWith(nibAngle: v))),
          ),
          _ParamSlider(
            label: 'Chisel nib thickness',
            valueLabel: '${(p5.nibThickness * 100).round()}%',
            value: p5.nibThickness,
            min: 0.05,
            max: 1.0,
            onChanged: (v) =>
                _updateDraft(_draft.copyWith(p5: p5.copyWith(nibThickness: v))),
          ),
        ],
        _ParamSlider(
          label: 'Organic noise',
          valueLabel: '${(p5.noise * 100).round()}%',
          value: p5.noise,
          min: 0.0,
          max: 1.0,
          onChanged: (v) =>
              _updateDraft(_draft.copyWith(p5: p5.copyWith(noise: v))),
        ),
        const SizedBox(height: AppSpacing.sm),
        UiSelect<String>(
          label: 'Pressure response',
          value: p5.pressureMode,
          items: const {
            'Standard curve': 'standard',
            'Gaussian': 'gaussian',
            'Custom curve': 'custom',
          },
          onChanged: (mode) {
            if (mode != null) {
              _updateDraft(
                _draft.copyWith(p5: p5.copyWith(pressureMode: mode)),
              );
            }
          },
        ),
        _ParamSlider(
          label: 'Pressure curve start',
          valueLabel: p5.pressureCurveStart.toStringAsFixed(2),
          value: p5.pressureCurveStart,
          min: 0.0,
          max: 2.0,
          onChanged: (v) => _updateDraft(
            _draft.copyWith(p5: p5.copyWith(pressureCurveStart: v)),
          ),
        ),
        if (p5.pressureMode == 'custom')
          _ParamSlider(
            label: 'Pressure curve middle',
            valueLabel: p5.pressureCurveMiddle.toStringAsFixed(2),
            value: p5.pressureCurveMiddle,
            min: 0.0,
            max: 2.0,
            onChanged: (v) => _updateDraft(
              _draft.copyWith(p5: p5.copyWith(pressureCurveMiddle: v)),
            ),
          ),
        _ParamSlider(
          label: 'Pressure curve end',
          valueLabel: p5.pressureCurveEnd.toStringAsFixed(2),
          value: p5.pressureCurveEnd,
          min: 0.0,
          max: 2.0,
          onChanged: (v) => _updateDraft(
            _draft.copyWith(p5: p5.copyWith(pressureCurveEnd: v)),
          ),
        ),
        UiSelect<String>(
          label: 'Tip rotation',
          value: p5.rotateMode,
          items: const {
            'Follow stroke': 'natural',
            'Fixed': 'none',
            'Random': 'random',
          },
          onChanged: (mode) {
            if (mode != null) {
              _updateDraft(_draft.copyWith(p5: p5.copyWith(rotateMode: mode)));
            }
          },
        ),
        const SizedBox(height: AppSpacing.md),
        const UiSectionHeader(title: 'VECTOR FLOW FIELD'),
        const SizedBox(height: AppSpacing.sm),
        UiSelect<P5VectorFieldType>(
          label: 'Field',
          value: p5.fieldType,
          items: {for (final f in P5VectorFieldType.values) f.label: f},
          onChanged: (v) {
            if (v == null) return;
            _updateDraft(
              _draft.copyWith(
                engine: BrushEngineKind.p5brush,
                p5: p5.copyWith(fieldType: v),
              ),
            );
          },
        ),
        _ParamSlider(
          label: 'Field Strength',
          valueLabel: p5.fieldStrength.toStringAsFixed(2),
          value: p5.fieldStrength,
          min: 0.0,
          max: 2.0,
          onChanged: (v) =>
              _updateDraft(_draft.copyWith(p5: p5.copyWith(fieldStrength: v))),
        ),
        _ParamSlider(
          label: 'Field Scale',
          valueLabel: '${p5.fieldScale.toStringAsFixed(2)}x',
          value: p5.fieldScale,
          min: 0.2,
          max: 4.0,
          onChanged: (v) =>
              _updateDraft(_draft.copyWith(p5: p5.copyWith(fieldScale: v))),
        ),
        const SizedBox(height: AppSpacing.md),
        const UiSectionHeader(title: 'WATERCOLOR FILL & HATCHING'),
        UiSwitch(
          label: const Text('Watercolor Bleed Fill'),
          value: p5.fillEnabled,
          onChange: (v) => _updateDraft(
            _draft.copyWith(
              engine: BrushEngineKind.p5brush,
              p5: p5.copyWith(fillEnabled: v),
            ),
          ),
        ),
        if (p5.fillEnabled) ...[
          UiSwitch(
            label: const Text('Transparent wash only'),
            value: p5.washOnly,
            onChange: (v) =>
                _updateDraft(_draft.copyWith(p5: p5.copyWith(washOnly: v))),
          ),
          UiSelect<String>(
            label: 'Bleed direction',
            value: p5.fillBleedDirection,
            items: const {'Outward': 'out', 'Inward': 'in'},
            onChanged: (direction) {
              if (direction != null) {
                _updateDraft(
                  _draft.copyWith(
                    p5: p5.copyWith(fillBleedDirection: direction),
                  ),
                );
              }
            },
          ),
          _ParamSlider(
            label: 'Bleed Strength',
            valueLabel: '${(p5.fillBleedStrength * 100).round()}%',
            value: p5.fillBleedStrength,
            min: 0.0,
            max: 1.0,
            onChanged: (v) => _updateDraft(
              _draft.copyWith(p5: p5.copyWith(fillBleedStrength: v)),
            ),
          ),
          _ParamSlider(
            label: 'Border Pooling',
            valueLabel: '${(p5.fillBorder * 100).round()}%',
            value: p5.fillBorder,
            min: 0.0,
            max: 1.0,
            onChanged: (v) =>
                _updateDraft(_draft.copyWith(p5: p5.copyWith(fillBorder: v))),
          ),
          _ParamSlider(
            label: 'Fill softness',
            valueLabel: '${(p5.fillSoftness * 100).round()}%',
            value: p5.fillSoftness,
            min: 0.0,
            max: 1.0,
            onChanged: (v) =>
                _updateDraft(_draft.copyWith(p5: p5.copyWith(fillSoftness: v))),
          ),
          _ParamSlider(
            label: 'Fill texture',
            valueLabel: '${(p5.fillTexture * 100).round()}%',
            value: p5.fillTexture,
            min: 0.0,
            max: 1.0,
            onChanged: (v) =>
                _updateDraft(_draft.copyWith(p5: p5.copyWith(fillTexture: v))),
          ),
          _ParamSlider(
            label: 'Pigment scatter',
            valueLabel: '${(p5.fillScatter * 100).round()}%',
            value: p5.fillScatter,
            min: 0.0,
            max: 1.0,
            onChanged: (v) =>
                _updateDraft(_draft.copyWith(p5: p5.copyWith(fillScatter: v))),
          ),
        ],
        UiSwitch(
          label: const Text('Massing fill'),
          value: p5.massEnabled,
          onChange: (v) => _updateDraft(
            _draft.copyWith(
              engine: BrushEngineKind.p5brush,
              p5: p5.copyWith(massEnabled: v),
            ),
          ),
        ),
        if (p5.massEnabled) ...[
          UiSelect<String>(
            label: 'Massing style',
            value: p5.massStyle,
            items: const {'Arcs': 'arcs', 'Scribble': 'scribble'},
            onChanged: (style) {
              if (style != null) {
                _updateDraft(
                  _draft.copyWith(p5: p5.copyWith(massStyle: style)),
                );
              }
            },
          ),
          _ParamSlider(
            label: 'Massing precision',
            valueLabel: '${(p5.massPrecision * 100).round()}%',
            value: p5.massPrecision,
            min: 0.0,
            max: 1.0,
            onChanged: (v) => _updateDraft(
              _draft.copyWith(p5: p5.copyWith(massPrecision: v)),
            ),
          ),
          _ParamSlider(
            label: 'Massing strength',
            valueLabel: '${(p5.massStrength * 100).round()}%',
            value: p5.massStrength,
            min: 0.0,
            max: 1.0,
            onChanged: (v) =>
                _updateDraft(_draft.copyWith(p5: p5.copyWith(massStrength: v))),
          ),
          _ParamSlider(
            label: 'Massing gradient',
            valueLabel: '${(p5.massGradient * 100).round()}%',
            value: p5.massGradient,
            min: 0.0,
            max: 1.0,
            onChanged: (v) =>
                _updateDraft(_draft.copyWith(p5: p5.copyWith(massGradient: v))),
          ),
          UiSwitch(
            label: const Text('Outline mass fill'),
            value: p5.massOutline,
            onChange: (v) =>
                _updateDraft(_draft.copyWith(p5: p5.copyWith(massOutline: v))),
          ),
        ],
        UiSwitch(
          label: const Text('Hatching Fill'),
          value: p5.hatchEnabled,
          onChange: (v) => _updateDraft(
            _draft.copyWith(
              engine: BrushEngineKind.p5brush,
              p5: p5.copyWith(hatchEnabled: v),
            ),
          ),
        ),
        if (p5.hatchEnabled) ...[
          _ParamSlider(
            label: 'Hatch Distance',
            valueLabel: '${p5.hatchDistance.round()}px',
            value: p5.hatchDistance,
            min: 3.0,
            max: 32.0,
            onChanged: (v) => _updateDraft(
              _draft.copyWith(p5: p5.copyWith(hatchDistance: v)),
            ),
          ),
          _ParamSlider(
            label: 'Hatch Angle',
            valueLabel: '${p5.hatchAngle.round()}deg',
            value: p5.hatchAngle,
            min: -90.0,
            max: 90.0,
            onChanged: (v) =>
                _updateDraft(_draft.copyWith(p5: p5.copyWith(hatchAngle: v))),
          ),
          UiSwitch(
            label: const Text('Cross-Hatch'),
            value: p5.hatchCross,
            onChange: (v) =>
                _updateDraft(_draft.copyWith(p5: p5.copyWith(hatchCross: v))),
          ),
          UiSwitch(
            label: const Text('Continuous hatch flow'),
            value: p5.hatchContinuous,
            onChange: (v) => _updateDraft(
              _draft.copyWith(p5: p5.copyWith(hatchContinuous: v)),
            ),
          ),
          _ParamSlider(
            label: 'Hatch variation',
            valueLabel: '${(p5.hatchRand * 100).round()}%',
            value: p5.hatchRand,
            min: 0.0,
            max: 1.0,
            onChanged: (v) =>
                _updateDraft(_draft.copyWith(p5: p5.copyWith(hatchRand: v))),
          ),
          _ParamSlider(
            label: 'Hatch gradient',
            valueLabel: '${(p5.hatchGradient * 100).round()}%',
            value: p5.hatchGradient,
            min: 0.0,
            max: 1.0,
            onChanged: (v) => _updateDraft(
              _draft.copyWith(p5: p5.copyWith(hatchGradient: v)),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildStylusSection(
    BuildContext context,
    AppTokens tokens,
    DrawingStudioState state,
  ) {
    final s = state.stylusSettings;
    final notifier = ref.read(
      drawingStudioProviderFamily(widget.initialPayload).notifier,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const UiSectionHeader(title: 'STYLUS PRESSURE CALIBRATION'),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            for (final preset in StylusPressurePreset.values)
              _FilterChip(
                label: preset.label,
                selected: s.pressurePreset == preset,
                tokens: tokens,
                onTap: () => notifier.updateStylusSettings(
                  s.copyWith(pressurePreset: preset),
                ),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        _CurveEditorPad(
          points: s.activeCurve.points,
          tokens: tokens,
          onChanged: (pts) => notifier.updateStylusSettings(
            s.copyWith(
              pressurePreset: StylusPressurePreset.custom,
              customPressurePoints: pts,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        const UiSectionHeader(title: 'MOBILE TOUCH & HARDWARE STYLUS'),
        UiSwitch(
          label: const Text('Touch to draw (single finger)'),
          value: s.touchToDraw,
          onChange: (v) =>
              notifier.updateStylusSettings(s.copyWith(touchToDraw: v)),
        ),
        UiSwitch(
          label: const Text('Palm rejection (stylus only draw)'),
          value: s.palmRejection,
          onChange: (v) =>
              notifier.updateStylusSettings(s.copyWith(palmRejection: v)),
        ),
        UiSwitch(
          label: const Text('Auto-erase on inverted stylus / barrel button'),
          value: s.invertedEraserAuto,
          onChange: (v) =>
              notifier.updateStylusSettings(s.copyWith(invertedEraserAuto: v)),
        ),
        UiSwitch(
          label: const Text('Stylus hover cursor preview'),
          value: s.hoverCursorEnabled,
          onChange: (v) =>
              notifier.updateStylusSettings(s.copyWith(hoverCursorEnabled: v)),
        ),
        UiSwitch(
          label: const Text('Two-finger tap Undo / three-finger tap Redo'),
          value: s.twoFingerUndoEnabled,
          onChange: (v) => notifier.updateStylusSettings(
            s.copyWith(twoFingerUndoEnabled: v),
          ),
        ),
      ],
    );
  }

  Future<void> _importFromFile() async {
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const [
          'myb',
          'json',
          'kpp',
          'abr',
          'brush',
          'brushset',
          'saierbrush',
          'varianbrush',
        ],
      );
      if (files.isEmpty) return;
      final file = files.first;
      final bytes = await file.readAsBytes();
      if (bytes.isEmpty) {
        setState(() {
          _ioStatus = 'Could not read bytes from ${file.name}.';
          _ioError = true;
        });
        return;
      }
      final report = BrushFormatImporter.importBytes(
        bytes,
        fileName: file.name,
      );
      final notifier = ref.read(
        drawingStudioProviderFamily(widget.initialPayload).notifier,
      );
      for (final preset in report.presets) {
        notifier.saveCustomBrushPreset(preset);
      }
      if (report.presets.isNotEmpty) {
        _selectPreset(report.presets.first);
      }
      setState(() {
        _ioStatus =
            'Imported ${report.presets.length} preset(s) from ${report.format}.'
            '${report.notes.isEmpty ? '' : ' ${report.notes.first}'}';
        _ioError = false;
      });
    } catch (err) {
      setState(() {
        _ioStatus = 'File import failed: $err';
        _ioError = true;
      });
    }
  }

  Widget _buildDualBrushSection(BuildContext context, AppTokens tokens) {
    final dual = _draft.dualBrush;
    final secondaryOptions = <String, String>{
      for (final p in BrushStudioConfig.builtInPresets.take(40))
        '${p.name} (${p.engine.label})': p.id,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const UiSectionHeader(title: 'DUAL / MASKED BRUSH'),
        const SizedBox(height: AppSpacing.xs),
        Text(
          'Combine a secondary brush tip with the primary stroke using multiply, mask clipping, or overlay compositing.',
          style: Theme.of(
            context,
          ).textTheme.bodySmall!.copyWith(color: tokens.textMuted),
        ),
        const SizedBox(height: AppSpacing.sm),
        UiSwitch(
          key: const ValueKey('brush-studio-dual-enabled'),
          label: const Text('Enable Dual Brush pass'),
          value: dual.enabled,
          onChange: (value) => _updateDraft(
            _draft.copyWith(dualBrush: dual.copyWith(enabled: value)),
          ),
        ),
        if (dual.enabled) ...[
          const SizedBox(height: AppSpacing.sm),
          UiSelect<String>(
            label: 'SECONDARY TIP',
            items: secondaryOptions,
            value: secondaryOptions.containsValue(dual.secondaryPresetId)
                ? dual.secondaryPresetId
                : secondaryOptions.values.first,
            onChanged: (id) {
              if (id != null) {
                _updateDraft(
                  _draft.copyWith(
                    dualBrush: dual.copyWith(secondaryPresetId: id),
                  ),
                );
              }
            },
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: DualBrushCombineMode.values
                .map(
                  (mode) => UiButton(
                    size: UiButtonSize.sm,
                    variant: dual.combineMode == mode
                        ? UiButtonVariant.primary
                        : UiButtonVariant.outline,
                    onPressed: () => _updateDraft(
                      _draft.copyWith(
                        dualBrush: dual.copyWith(combineMode: mode),
                      ),
                    ),
                    child: Text(mode.label),
                  ),
                )
                .toList(growable: false),
          ),
          const SizedBox(height: AppSpacing.sm),
          _dualSlider(
            context,
            label: 'Size Scale',
            valueLabel: '${(dual.sizeScale * 100).round()}%',
            value: dual.sizeScale,
            min: 0.25,
            max: 2.0,
            onChanged: (v) => _updateDraft(
              _draft.copyWith(dualBrush: dual.copyWith(sizeScale: v)),
            ),
          ),
          _dualSlider(
            context,
            label: 'Opacity',
            valueLabel: '${(dual.opacity * 100).round()}%',
            value: dual.opacity,
            min: 0.05,
            max: 1.0,
            onChanged: (v) => _updateDraft(
              _draft.copyWith(dualBrush: dual.copyWith(opacity: v)),
            ),
          ),
          _dualSlider(
            context,
            label: 'Spacing Scale',
            valueLabel: '${dual.spacingScale.toStringAsFixed(2)}x',
            value: dual.spacingScale,
            min: 0.4,
            max: 2.5,
            onChanged: (v) => _updateDraft(
              _draft.copyWith(dualBrush: dual.copyWith(spacingScale: v)),
            ),
          ),
        ],
      ],
    );
  }

  Widget _dualSlider(
    BuildContext context, {
    required String label,
    required String valueLabel,
    required double value,
    required double min,
    required double max,
    required ValueChanged<double> onChanged,
  }) {
    final tokens = context.appTokens;
    final norm = ((value.clamp(min, max) - min) / (max - min)).clamp(0.0, 1.0);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: tokens.text),
                ),
              ),
              Text(
                valueLabel,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: tokens.textMuted,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          UiSlider(
            semanticsLabel: label,
            semanticValueFormatterCallback: (_) => valueLabel,
            value: norm,
            onChanged: (next) => onChanged(min + next * (max - min)),
          ),
        ],
      ),
    );
  }

  Widget _buildIoSection(BuildContext context, AppTokens tokens) {
    final state = ref.watch(drawingStudioProviderFamily(widget.initialPayload));
    final saierPresetsById = <String, BrushStudioConfig>{
      for (final preset in BrushStudioConfig.builtInPresets)
        if (preset.engine == BrushEngineKind.saier) preset.id: preset,
      for (final preset in state.customBrushPresets)
        if (preset.engine == BrushEngineKind.saier) preset.id: preset,
    };
    final saierPresets = saierPresetsById.values.toList(growable: false);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const UiSectionHeader(title: 'EXPORT PRESET FORMATS'),
        const SizedBox(height: AppSpacing.sm),
        UiButton(
          key: const ValueKey('brush-studio-import-file'),
          size: UiButtonSize.sm,
          variant: UiButtonVariant.secondary,
          prefix: const Icon(LucideIcons.upload, size: 14),
          onPressed: _importFromFile,
          child: const Text(
            'Import Brush File (.myb, .kpp, .abr, .brush, .brushset)',
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            if (_draft.engine == BrushEngineKind.saier)
              UiButton(
                size: UiButtonSize.sm,
                variant: UiButtonVariant.outline,
                onPressed: () => _setExportText(
                  SaierBrushPackageCodec.encode(_draft),
                  '.saierbrush package',
                ),
                child: const Text('Export .saierbrush'),
              ),
            if (saierPresets.length > 1)
              UiButton(
                size: UiButtonSize.sm,
                variant: UiButtonVariant.outline,
                onPressed: () => _setExportText(
                  SaierBrushPackageCodec.encodeMany(saierPresets),
                  'Saier brush library',
                ),
                child: Text('Export Saier library (${saierPresets.length})'),
              ),
            UiButton(
              size: UiButtonSize.sm,
              variant: UiButtonVariant.outline,
              onPressed: () => _setExportText(
                const JsonEncoder.withIndent('  ').convert(_draft.toJson()),
                '.varianbrush JSON',
              ),
              child: const Text('Export .varianbrush'),
            ),
            if (_draft.engine == BrushEngineKind.libmypaint ||
                _draft.engine == BrushEngineKind.hokusai)
              UiButton(
                size: UiButtonSize.sm,
                variant: UiButtonVariant.outline,
                onPressed: () => _setExportText(
                  const JsonEncoder.withIndent(
                    '  ',
                  ).convert(_draft.myPaint.toMybJson(description: _draft.name)),
                  '.myb JSON',
                ),
                child: const Text('Export .myb'),
              ),
            if (_draft.engine == BrushEngineKind.p5brush &&
                _draft.p5.canExportP5AddCode)
              UiButton(
                size: UiButtonSize.sm,
                variant: UiButtonVariant.outline,
                onPressed: () => _setExportText(
                  _draft.p5.toP5SetupCode(_draft.name),
                  'p5.brush setup',
                ),
                child: const Text('Copy p5.brush setup code'),
              ),
            if (_draft.engine == BrushEngineKind.p5brush &&
                _draft.p5.fieldType != P5VectorFieldType.none)
              UiButton(
                size: UiButtonSize.sm,
                variant: UiButtonVariant.outline,
                onPressed: () => _setExportText(
                  _draft.p5.toP5AddFieldCode('${_draft.name} Field'),
                  'p5.brush vector field code',
                ),
                child: const Text('Copy p5.brush field code'),
              ),
            UiButton(
              size: UiButtonSize.sm,
              variant: UiButtonVariant.outline,
              onPressed: () => _setExportText(
                SaierStrokeCodec.encodeShareCardPayload(_draft),
                'Varian preset code',
              ),
              child: const Text('Copy preset code'),
            ),
          ],
        ),
        if (_draft.engine == BrushEngineKind.saier)
          UiSwitch(
            label: const Text('Store replayable Saier stroke events'),
            value: _draft.saier.recordSemanticStroke,
            onChange: (value) => _updateDraft(
              _draft.copyWith(
                saier: _draft.saier.copyWith(recordSemanticStroke: value),
              ),
            ),
          ),
        const SizedBox(height: AppSpacing.md),
        const UiSectionHeader(title: 'IMPORT PRESET'),
        const SizedBox(height: AppSpacing.xs),
        UiTextField(
          key: const ValueKey('brush-studio-io-field'),
          controller: _ioController,
          maxLines: 6,
          hint: 'Paste .saierbrush, MyPaint v3 JSON, or a Varian preset',
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            UiButton(
              key: const ValueKey('brush-studio-import-btn'),
              size: UiButtonSize.sm,
              onPressed: _importFromText,
              child: const Text('Import Preset'),
            ),
            if (_ioStatus != null) ...[
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Text(
                  _ioStatus!,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: _ioError ? tokens.danger : tokens.success,
                  ),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

class _SectionNavTile extends StatelessWidget {
  final String label;
  final bool selected;
  final AppTokens tokens;
  final VoidCallback onTap;

  const _SectionNavTile({
    required this.label,
    required this.selected,
    required this.tokens,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: UiPressable(
        borderRadius: BorderRadius.circular(tokens.controlRadius),
        onTap: onTap,
        child: Container(
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
          alignment: Alignment.centerLeft,
          decoration: BoxDecoration(
            color: selected
                ? tokens.accent.withValues(alpha: 0.14)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(tokens.controlRadius),
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: selected ? tokens.text : tokens.textMuted,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final AppTokens tokens;
  final VoidCallback onTap;

  const _FilterChip({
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
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: selected
              ? tokens.accent.withValues(alpha: 0.14)
              : tokens.panel,
          borderRadius: BorderRadius.circular(tokens.controlRadius),
          border: Border.all(
            color: selected ? tokens.accent : tokens.panelBorder,
            width: AppBorder.thin,
          ),
        ),
        child: SizedBox(
          height: AppControlSize.minimumHitTarget,
          child: Center(
            widthFactor: 1,
            child: Text(
              label,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: selected ? tokens.text : tokens.textMuted,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PresetTile extends StatelessWidget {
  final BrushStudioConfig preset;
  final bool selected;
  final AppTokens tokens;
  final VoidCallback onTap;
  final VoidCallback? onDelete;

  const _PresetTile({
    required this.preset,
    required this.selected,
    required this.tokens,
    required this.onTap,
    this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return UiPressable(
      key: ValueKey('brush-studio-preset-${preset.id}'),
      borderRadius: BorderRadius.circular(tokens.controlRadius),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.sm),
        decoration: BoxDecoration(
          color: selected
              ? tokens.accent.withValues(alpha: 0.14)
              : tokens.panel,
          borderRadius: BorderRadius.circular(tokens.controlRadius),
          border: Border.all(
            color: selected ? tokens.accent : tokens.panelBorder,
            width: AppBorder.thin,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 28,
              child: CustomPaint(
                painter: _PresetCurvePainter(
                  config: preset,
                  color: tokens.text,
                  paperColor: tokens.panel,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Row(
              children: [
                Expanded(
                  child: Text(
                    preset.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: tokens.text,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Text(
                  preset.engine.shortTag,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: tokens.textMuted,
                    fontSize: 10,
                  ),
                ),
                if (onDelete != null) ...[
                  const SizedBox(width: 2),
                  GestureDetector(
                    onTap: onDelete,
                    child: Icon(
                      LucideIcons.trash2,
                      size: 12,
                      color: tokens.danger,
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ParamSlider extends StatelessWidget {
  final String label;
  final String valueLabel;
  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;

  const _ParamSlider({
    required this.label,
    required this.valueLabel,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final norm = max == min
        ? 0.0
        : ((value.clamp(min, max) - min) / (max - min));
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: tokens.text),
                ),
              ),
              Text(
                valueLabel,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: tokens.textMuted,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          UiSlider(
            semanticsLabel: label,
            semanticValueFormatterCallback: (_) => valueLabel,
            value: norm,
            onChanged: (next) => onChanged(min + next * (max - min)),
          ),
        ],
      ),
    );
  }
}

class _CurveEditorPad extends StatefulWidget {
  final List<Offset> points;
  final AppTokens tokens;
  final ValueChanged<List<Offset>> onChanged;

  const _CurveEditorPad({
    required this.points,
    required this.tokens,
    required this.onChanged,
  });

  @override
  State<_CurveEditorPad> createState() => _CurveEditorPadState();
}

class _CurveEditorPadState extends State<_CurveEditorPad> {
  int? _draggingIndex;

  void _updatePoint(Offset localPos, Size size, {bool createIfFar = false}) {
    final nx = (localPos.dx / math.max(1.0, size.width)).clamp(0.0, 1.0);
    final ny = (1.0 - localPos.dy / math.max(1.0, size.height)).clamp(0.0, 1.0);
    final next = List<Offset>.from(widget.points)
      ..sort((a, b) => a.dx.compareTo(b.dx));

    if (_draggingIndex == null) {
      int? closest;
      double bestDist = 0.14;
      for (int i = 0; i < next.length; i++) {
        final d = (Offset(nx, ny) - next[i]).distance;
        if (d < bestDist) {
          bestDist = d;
          closest = i;
        }
      }
      if (closest != null) {
        _draggingIndex = closest;
      } else if (createIfFar && next.length < 6) {
        next.add(Offset(nx, ny));
        next.sort((a, b) => a.dx.compareTo(b.dx));
        _draggingIndex = next.indexWhere(
          (p) => (p.dx - nx).abs() < 1e-4 && (p.dy - ny).abs() < 1e-4,
        );
      } else {
        return;
      }
    }

    if (_draggingIndex != null && _draggingIndex! < next.length) {
      next[_draggingIndex!] = Offset(nx, ny);
      widget.onChanged(next);
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = math.min(constraints.maxWidth, 340.0);
        const height = 140.0;
        final padSize = Size(width, height);
        return GestureDetector(
          onPanStart: (d) =>
              _updatePoint(d.localPosition, padSize, createIfFar: true),
          onPanUpdate: (d) => _updatePoint(d.localPosition, padSize),
          onPanEnd: (_) => _draggingIndex = null,
          child: Container(
            width: width,
            height: height,
            decoration: BoxDecoration(
              color: widget.tokens.panel,
              borderRadius: BorderRadius.circular(widget.tokens.controlRadius),
              border: Border.all(
                color: widget.tokens.panelBorder,
                width: AppBorder.thin,
              ),
            ),
            child: CustomPaint(
              painter: _CurvePainter(
                points: widget.points,
                accent: widget.tokens.accent,
                gridColor: widget.tokens.panelBorder,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _CurvePainter extends CustomPainter {
  final List<Offset> points;
  final Color accent;
  final Color gridColor;

  _CurvePainter({
    required this.points,
    required this.accent,
    required this.gridColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = gridColor.withValues(alpha: 0.45)
      ..strokeWidth = 1.0;
    for (int i = 1; i < 4; i++) {
      final gx = size.width * (i / 4);
      final gy = size.height * (i / 4);
      canvas.drawLine(Offset(gx, 0), Offset(gx, size.height), gridPaint);
      canvas.drawLine(Offset(0, gy), Offset(size.width, gy), gridPaint);
    }

    final sorted = List<Offset>.from(points)
      ..sort((a, b) => a.dx.compareTo(b.dx));
    if (sorted.isEmpty) return;

    final path = Path();
    for (int i = 0; i < sorted.length; i++) {
      final px = sorted[i].dx.clamp(0.0, 1.0) * size.width;
      final py = (1.0 - sorted[i].dy.clamp(0.0, 1.0)) * size.height;
      if (i == 0) {
        path.moveTo(px, py);
      } else {
        path.lineTo(px, py);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );

    final handlePaint = Paint()..color = accent;
    for (final p in sorted) {
      final px = p.dx.clamp(0.0, 1.0) * size.width;
      final py = (1.0 - p.dy.clamp(0.0, 1.0)) * size.height;
      canvas.drawCircle(Offset(px, py), 5.0, handlePaint);
    }
  }

  @override
  bool shouldRepaint(covariant _CurvePainter oldDelegate) =>
      oldDelegate.points != points || oldDelegate.accent != accent;
}

class _PresetCurvePainter extends CustomPainter {
  final BrushStudioConfig config;
  final Color color;
  final Color paperColor;

  const _PresetCurvePainter({
    required this.config,
    required this.color,
    required this.paperColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    UnifiedBrushEngine.paintPreviewCurve(
      canvas,
      size,
      config: config,
      color: color,
      paperColor: paperColor,
      strokeWidth: 7.0,
    );
  }

  @override
  bool shouldRepaint(covariant _PresetCurvePainter oldDelegate) =>
      oldDelegate.config != config || oldDelegate.color != color;
}

class _TestPadPainter extends CustomPainter {
  final BrushStudioConfig config;
  final List<DrawingStroke> strokes;
  final List<DrawingStrokePoint> activePoints;
  final String? liveStrokeId;
  final Color inkColor;
  final Color paperColor;
  final double brushSize;
  final double opacity;

  const _TestPadPainter({
    required this.config,
    required this.strokes,
    required this.activePoints,
    required this.liveStrokeId,
    required this.inkColor,
    required this.paperColor,
    required this.brushSize,
    required this.opacity,
  });

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    for (final stroke in strokes) {
      UnifiedBrushEngine.paintStroke(
        canvas,
        stroke,
        BrushStudioConfig.fromJson(stroke.engineConfigJson!),
        paperColor: paperColor,
        layerOpacity: 1.0,
      );
    }
    if (activePoints.isNotEmpty) {
      UnifiedBrushEngine.paintStroke(
        canvas,
        DrawingStroke(
          id: liveStrokeId!,
          brush: StudioBrushCategory.gPen,
          color: inkColor,
          size: brushSize,
          opacity: opacity,
          points: activePoints,
        ),
        config,
        paperColor: paperColor,
        layerOpacity: 1.0,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _TestPadPainter oldDelegate) => true;
}
