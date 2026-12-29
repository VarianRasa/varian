import 'package:flutter/material.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/features/drawing_paper/domain/models/feather_3d_scene.dart';
import 'package:varian/features/drawing_paper/domain/services/feather_3d_adjustment_service.dart';
import 'package:varian/features/drawing_paper/domain/services/feather_3d_primitives_service.dart';
import 'package:varian/features/drawing_paper/domain/services/feather_3d_sculpt_engine.dart';

/// Compact floating bar for 3D Mesh Sculpting, Extrude Shell, and 3D Lattice Warp.
class Feather3DSculptBar extends StatelessWidget {
  final Feather3DSculptMode activeMode;
  final double strength;
  final bool invert;
  final ValueChanged<Feather3DSculptMode> onModeChanged;
  final ValueChanged<double> onStrengthChanged;
  final ValueChanged<bool> onInvertChanged;
  final VoidCallback onExtrudeShell;
  final ValueChanged<Feather3DLatticeMode> onApplyLattice;
  final VoidCallback onSubdivide;
  final VoidCallback onDone;

  const Feather3DSculptBar({
    super.key,
    required this.activeMode,
    required this.strength,
    required this.invert,
    required this.onModeChanged,
    required this.onStrengthChanged,
    required this.onInvertChanged,
    required this.onExtrudeShell,
    required this.onApplyLattice,
    required this.onSubdivide,
    required this.onDone,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Material(
      color: Colors.transparent,
      child: Container(
        key: const ValueKey('feather-3d-sculpt-bar'),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: tokens.panelElevated.withValues(alpha: 0.96),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
          boxShadow: AppShadows.ambient(tokens),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    shadcn.LucideIcons.hammer,
                    size: 13,
                    color: tokens.accent,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '3D Sculpt',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: tokens.text,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 8),
                  for (final m in Feather3DSculptMode.values) ...[
                    UiButton(
                      key: ValueKey('feather-3d-sculpt-${m.name}'),
                      size: UiButtonSize.xs,
                      variant: activeMode == m
                          ? UiButtonVariant.primary
                          : UiButtonVariant.ghost,
                      onPressed: () => onModeChanged(m),
                      child: Text(m.label),
                    ),
                    const SizedBox(width: 2),
                  ],
                  const SizedBox(width: 6),
                  UiButton(
                    key: const ValueKey('feather-3d-sculpt-invert-btn'),
                    size: UiButtonSize.xs,
                    variant: invert
                        ? UiButtonVariant.primary
                        : UiButtonVariant.outline,
                    onPressed: () => onInvertChanged(!invert),
                    child: Text(invert ? 'Carve -' : 'Build +'),
                  ),
                  const SizedBox(width: 6),
                  UiButton(
                    size: UiButtonSize.xs,
                    variant: UiButtonVariant.ghost,
                    onPressed: onDone,
                    child: const Text('Done'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Str ${(strength * 100).round()}%',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: tokens.textMuted,
                      fontSize: 10.5,
                    ),
                  ),
                  SizedBox(
                    width: 88,
                    child: UiSlider(
                      value: strength,
                      min: 0.1,
                      max: 1.0,
                      onChanged: onStrengthChanged,
                    ),
                  ),
                  const SizedBox(width: 8),
                  UiButton(
                    key: const ValueKey('feather-3d-extrude-shell-btn'),
                    size: UiButtonSize.xs,
                    variant: UiButtonVariant.outline,
                    onPressed: onExtrudeShell,
                    child: const Text('Extrude Shell'),
                  ),
                  const SizedBox(width: 4),
                  UiButton(
                    size: UiButtonSize.xs,
                    variant: UiButtonVariant.outline,
                    onPressed: onSubdivide,
                    child: const Text('Subdivide'),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Warp:',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: tokens.textMuted,
                      fontSize: 10.5,
                    ),
                  ),
                  const SizedBox(width: 4),
                  for (final lm in Feather3DLatticeMode.values) ...[
                    UiButton(
                      key: ValueKey('feather-3d-lattice-${lm.name}'),
                      size: UiButtonSize.xs,
                      variant: UiButtonVariant.ghost,
                      onPressed: () => onApplyLattice(lm),
                      child: Text(lm.label),
                    ),
                    const SizedBox(width: 2),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Krita / Procreate-style 3D Color Grading dialog (HSL, Color Balance, Curves,
/// Gradient Map) that grades 3D stroke points and mesh vertex colors directly.
Future<Feather3DSceneData?> showFeather3DAdjustmentsDialog(
  BuildContext context, {
  required Feather3DSceneData scene,
  Set<String>? visibleLayerIds,
  Set<String> selectedStrokeIds = const {},
  Set<String> selectedMeshIds = const {},
}) {
  return showUiDialog<Feather3DSceneData>(
    context: context,
    useDock: false,
    builder: (_) => _Feather3DAdjustmentsDialog(
      scene: scene,
      visibleLayerIds: visibleLayerIds,
      selectedStrokeIds: selectedStrokeIds,
      selectedMeshIds: selectedMeshIds,
    ),
  );
}

enum _AdjTab { hsl, balance, curves, gradientMap }

class _Feather3DAdjustmentsDialog extends StatefulWidget {
  final Feather3DSceneData scene;
  final Set<String>? visibleLayerIds;
  final Set<String> selectedStrokeIds;
  final Set<String> selectedMeshIds;

  const _Feather3DAdjustmentsDialog({
    required this.scene,
    this.visibleLayerIds,
    required this.selectedStrokeIds,
    required this.selectedMeshIds,
  });

  @override
  State<_Feather3DAdjustmentsDialog> createState() =>
      _Feather3DAdjustmentsDialogState();
}

class _Feather3DAdjustmentsDialogState
    extends State<_Feather3DAdjustmentsDialog> {
  _AdjTab _tab = _AdjTab.hsl;
  double _hue = 0.0;
  double _sat = 0.0;
  double _light = 0.0;
  double _red = 0.0;
  double _green = 0.0;
  double _blue = 0.0;
  double _contrast = 0.15;
  double _gamma = 1.0;
  int _gradientPreset = 0;

  static const _gradientRamps = [
    ('Sunset', Color(0xFF1E1B4B), Color(0xFFE11D48), Color(0xFFFDE047)),
    ('Cyber', Color(0xFF090D1C), Color(0xFF2563EB), Color(0xFF22D3EE)),
    ('Sepia', Color(0xFF2B1D14), Color(0xFF9C6644), Color(0xFFF6E7CB)),
    ('Emerald', Color(0xFF052E16), Color(0xFF10B981), Color(0xFFD9F99D)),
  ];

  Feather3DSceneData _apply() {
    return switch (_tab) {
      _AdjTab.hsl => Feather3DAdjustmentService.applyHsl(
        widget.scene,
        hueShiftDeg: _hue,
        saturationDelta: _sat,
        lightnessDelta: _light,
        visibleLayerIds: widget.visibleLayerIds,
        selectedStrokeIds: widget.selectedStrokeIds,
        selectedMeshIds: widget.selectedMeshIds,
      ),
      _AdjTab.balance => Feather3DAdjustmentService.applyColorBalance(
        widget.scene,
        redShift: _red,
        greenShift: _green,
        blueShift: _blue,
        visibleLayerIds: widget.visibleLayerIds,
        selectedStrokeIds: widget.selectedStrokeIds,
        selectedMeshIds: widget.selectedMeshIds,
      ),
      _AdjTab.curves => Feather3DAdjustmentService.applyCurves(
        widget.scene,
        contrast: _contrast,
        gamma: _gamma,
        visibleLayerIds: widget.visibleLayerIds,
        selectedStrokeIds: widget.selectedStrokeIds,
        selectedMeshIds: widget.selectedMeshIds,
      ),
      _AdjTab.gradientMap => Feather3DAdjustmentService.applyGradientMap(
        widget.scene,
        shadowColor: _gradientRamps[_gradientPreset].$2,
        midtoneColor: _gradientRamps[_gradientPreset].$3,
        highlightColor: _gradientRamps[_gradientPreset].$4,
        visibleLayerIds: widget.visibleLayerIds,
        selectedStrokeIds: widget.selectedStrokeIds,
        selectedMeshIds: widget.selectedMeshIds,
      ),
    };
  }

  Widget _sliderRow(
    BuildContext context,
    String label,
    double value,
    double min,
    double max,
    String readout,
    ValueChanged<double> onChanged,
  ) {
    final tokens = context.appTokens;
    return Row(
      children: [
        SizedBox(
          width: 78,
          child: Text(
            label,
            style: Theme.of(
              context,
            ).textTheme.labelSmall?.copyWith(color: tokens.textMuted),
          ),
        ),
        Expanded(
          child: UiSlider(
            value: value,
            min: min,
            max: max,
            onChanged: onChanged,
          ),
        ),
        SizedBox(
          width: 48,
          child: Text(
            readout,
            textAlign: TextAlign.right,
            style: Theme.of(
              context,
            ).textTheme.labelSmall?.copyWith(color: tokens.text),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return UiDialog(
      key: const ValueKey('feather-3d-adjustments-dialog'),
      semanticsLabel: '3D Color Adjustments',
      constraints: const BoxConstraints(maxWidth: 440),
      builder: (ctx, _) => Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppDialogHeader(
              title: '3D Color Adjustments',
              icon: shadcn.LucideIcons.slidersHorizontal,
              closeTooltip: 'Close adjustments',
              onClose: () => Navigator.pop(ctx),
            ),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [
                for (final entry in const [
                  (_AdjTab.hsl, 'HSL'),
                  (_AdjTab.balance, 'Color Balance'),
                  (_AdjTab.curves, 'Curves'),
                  (_AdjTab.gradientMap, 'Gradient Map'),
                ])
                  UiButton(
                    key: ValueKey('feather-3d-adj-tab-${entry.$1.name}'),
                    size: UiButtonSize.xs,
                    variant: _tab == entry.$1
                        ? UiButtonVariant.primary
                        : UiButtonVariant.outline,
                    onPressed: () => setState(() => _tab = entry.$1),
                    child: Text(entry.$2),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            if (_tab == _AdjTab.hsl) ...[
              _sliderRow(
                context,
                'Hue',
                _hue,
                -180,
                180,
                '${_hue.round()}°',
                (v) => setState(() => _hue = v),
              ),
              _sliderRow(
                context,
                'Saturation',
                _sat,
                -0.8,
                0.8,
                '${(_sat * 100).round()}%',
                (v) => setState(() => _sat = v),
              ),
              _sliderRow(
                context,
                'Brightness',
                _light,
                -0.6,
                0.6,
                '${(_light * 100).round()}%',
                (v) => setState(() => _light = v),
              ),
            ] else if (_tab == _AdjTab.balance) ...[
              _sliderRow(
                context,
                'Red / Cyan',
                _red,
                -0.5,
                0.5,
                '${(_red * 100).round()}%',
                (v) => setState(() => _red = v),
              ),
              _sliderRow(
                context,
                'Green / Mag',
                _green,
                -0.5,
                0.5,
                '${(_green * 100).round()}%',
                (v) => setState(() => _green = v),
              ),
              _sliderRow(
                context,
                'Blue / Yel',
                _blue,
                -0.5,
                0.5,
                '${(_blue * 100).round()}%',
                (v) => setState(() => _blue = v),
              ),
            ] else if (_tab == _AdjTab.curves) ...[
              _sliderRow(
                context,
                'Contrast',
                _contrast,
                -0.6,
                0.9,
                '${(_contrast * 100).round()}%',
                (v) => setState(() => _contrast = v),
              ),
              _sliderRow(
                context,
                'Gamma',
                _gamma,
                0.4,
                2.2,
                _gamma.toStringAsFixed(2),
                (v) => setState(() => _gamma = v),
              ),
            ] else ...[
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (var i = 0; i < _gradientRamps.length; i++)
                    UiButton(
                      size: UiButtonSize.xs,
                      variant: _gradientPreset == i
                          ? UiButtonVariant.primary
                          : UiButtonVariant.outline,
                      onPressed: () => setState(() => _gradientPreset = i),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 24,
                            height: 10,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(4),
                              gradient: LinearGradient(
                                colors: [
                                  _gradientRamps[i].$2,
                                  _gradientRamps[i].$3,
                                  _gradientRamps[i].$4,
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(_gradientRamps[i].$1),
                        ],
                      ),
                    ),
                ],
              ),
            ],
            const SizedBox(height: AppSpacing.md),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                UiButton(
                  size: UiButtonSize.sm,
                  variant: UiButtonVariant.ghost,
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancel'),
                ),
                const SizedBox(width: AppSpacing.xs),
                UiButton(
                  key: const ValueKey('feather-3d-adj-apply-btn'),
                  size: UiButtonSize.sm,
                  variant: UiButtonVariant.primary,
                  onPressed: () => Navigator.pop(ctx, _apply()),
                  child: const Text('Apply to 3D Scene'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Poseable 3D Mannequin generator dialog for character underdrawing blockout.
Future<Feather3DMeshSurface?> showFeather3DMannequinDialog(
  BuildContext context, {
  required String layerId,
  required Feather3DMaterialKind material,
}) {
  return showUiDialog<Feather3DMeshSurface>(
    context: context,
    useDock: false,
    builder: (_) =>
        _Feather3DMannequinDialog(layerId: layerId, material: material),
  );
}

class _Feather3DMannequinDialog extends StatefulWidget {
  final String layerId;
  final Feather3DMaterialKind material;

  const _Feather3DMannequinDialog({
    required this.layerId,
    required this.material,
  });

  @override
  State<_Feather3DMannequinDialog> createState() =>
      _Feather3DMannequinDialogState();
}

class _Feather3DMannequinDialogState extends State<_Feather3DMannequinDialog> {
  Feather3DMannequinPreset _preset = Feather3DMannequinPreset.standingFigure;
  double _headYaw = 0.0;
  double _leftArm = 15.0;
  double _rightArm = -15.0;
  double _twist = 0.0;

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return UiDialog(
      key: const ValueKey('feather-3d-mannequin-dialog'),
      semanticsLabel: 'Poseable 3D Mannequin',
      constraints: const BoxConstraints(maxWidth: 420),
      builder: (ctx, _) => Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppDialogHeader(
              title: '3D Poseable Mannequin',
              icon: shadcn.LucideIcons.user,
              closeTooltip: 'Close mannequin dialog',
              onClose: () => Navigator.pop(ctx),
            ),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [
                for (final p in Feather3DMannequinPreset.values)
                  UiButton(
                    key: ValueKey('feather-3d-mannequin-${p.name}'),
                    size: UiButtonSize.xs,
                    variant: _preset == p
                        ? UiButtonVariant.primary
                        : UiButtonVariant.outline,
                    onPressed: () => setState(() => _preset = p),
                    child: Text(p.label),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            for (final item in [
              ('Head Yaw', _headYaw, -60.0, 60.0, (double v) => _headYaw = v),
              (
                _preset == Feather3DMannequinPreset.articulatedHand
                    ? 'Finger Curl'
                    : 'Left Arm',
                _leftArm,
                -90.0,
                90.0,
                (double v) => _leftArm = v,
              ),
              (
                'Right Arm',
                _rightArm,
                -90.0,
                90.0,
                (double v) => _rightArm = v,
              ),
              ('Torso Twist', _twist, -45.0, 45.0, (double v) => _twist = v),
            ])
              Row(
                children: [
                  SizedBox(
                    width: 82,
                    child: Text(
                      item.$1,
                      style: Theme.of(
                        context,
                      ).textTheme.labelSmall?.copyWith(color: tokens.textMuted),
                    ),
                  ),
                  Expanded(
                    child: UiSlider(
                      value: item.$2,
                      min: item.$3,
                      max: item.$4,
                      onChanged: (v) => setState(() => item.$5(v)),
                    ),
                  ),
                  SizedBox(
                    width: 40,
                    child: Text(
                      '${item.$2.round()}°',
                      textAlign: TextAlign.right,
                      style: Theme.of(
                        context,
                      ).textTheme.labelSmall?.copyWith(color: tokens.text),
                    ),
                  ),
                ],
              ),
            const SizedBox(height: AppSpacing.md),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                UiButton(
                  size: UiButtonSize.sm,
                  variant: UiButtonVariant.ghost,
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancel'),
                ),
                const SizedBox(width: AppSpacing.xs),
                UiButton(
                  key: const ValueKey('feather-3d-mannequin-insert-btn'),
                  size: UiButtonSize.sm,
                  variant: UiButtonVariant.primary,
                  onPressed: () => Navigator.pop(
                    ctx,
                    Feather3DPrimitivesService.createMannequin(
                      _preset,
                      layerId: widget.layerId,
                      material: widget.material,
                      headYawDeg: _headYaw,
                      leftArmPitchDeg: _leftArm,
                      rightArmPitchDeg: _rightArm,
                      torsoTwistDeg: _twist,
                    ),
                  ),
                  child: const Text('Insert Mannequin'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Dialog for creating a 3D Text label or Comic Speech Balloon at a 3D point.
Future<({String text, bool isSpeechBalloon, double fontSize})?>
showFeather3DTextDialog(
  BuildContext context, {
  bool initialSpeechBalloon = false,
}) {
  return showUiDialog<({String text, bool isSpeechBalloon, double fontSize})>(
    context: context,
    useDock: false,
    builder: (_) =>
        _Feather3DTextDialog(initialSpeechBalloon: initialSpeechBalloon),
  );
}

class _Feather3DTextDialog extends StatefulWidget {
  final bool initialSpeechBalloon;
  const _Feather3DTextDialog({required this.initialSpeechBalloon});

  @override
  State<_Feather3DTextDialog> createState() => _Feather3DTextDialogState();
}

class _Feather3DTextDialogState extends State<_Feather3DTextDialog> {
  final _ctrl = TextEditingController();
  late bool _balloon = widget.initialSpeechBalloon;
  double _fontSize = 18.0;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return UiDialog(
      key: const ValueKey('feather-3d-text-dialog'),
      semanticsLabel: 'Add 3D Text or Speech Balloon',
      constraints: const BoxConstraints(maxWidth: 380),
      builder: (ctx, _) => Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppDialogHeader(
              title: _balloon ? '3D Speech Balloon' : '3D Text Label',
              icon: shadcn.LucideIcons.messageSquare,
              closeTooltip: 'Close text dialog',
              onClose: () => Navigator.pop(ctx),
            ),
            const SizedBox(height: AppSpacing.sm),
            TextField(
              key: const ValueKey('feather-3d-text-input'),
              controller: _ctrl,
              autofocus: true,
              decoration: const InputDecoration(
                hintText: 'Type 3D caption or dialogue...',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              onSubmitted: (_) => _submit(ctx),
            ),
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: [
                UiButton(
                  size: UiButtonSize.xs,
                  variant: !_balloon
                      ? UiButtonVariant.primary
                      : UiButtonVariant.outline,
                  onPressed: () => setState(() => _balloon = false),
                  child: const Text('3D Text'),
                ),
                const SizedBox(width: 6),
                UiButton(
                  size: UiButtonSize.xs,
                  variant: _balloon
                      ? UiButtonVariant.primary
                      : UiButtonVariant.outline,
                  onPressed: () => setState(() => _balloon = true),
                  child: const Text('Speech Balloon'),
                ),
                const Spacer(),
                Text('${_fontSize.round()}pt'),
                SizedBox(
                  width: 96,
                  child: UiSlider(
                    value: _fontSize,
                    min: 12,
                    max: 42,
                    onChanged: (v) => setState(() => _fontSize = v),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                UiButton(
                  size: UiButtonSize.sm,
                  variant: UiButtonVariant.ghost,
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancel'),
                ),
                const SizedBox(width: AppSpacing.xs),
                UiButton(
                  key: const ValueKey('feather-3d-text-submit-btn'),
                  size: UiButtonSize.sm,
                  variant: UiButtonVariant.primary,
                  onPressed: () => _submit(ctx),
                  child: const Text('Place in 3D'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _submit(BuildContext ctx) {
    final text = _ctrl.text.trim();
    if (text.isEmpty) return;
    Navigator.pop(ctx, (
      text: text,
      isSpeechBalloon: _balloon,
      fontSize: _fontSize,
    ));
  }
}
