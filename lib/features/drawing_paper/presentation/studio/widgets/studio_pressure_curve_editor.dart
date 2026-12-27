import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/features/drawing_paper/domain/models/brush_engine_config.dart';
import 'package:varian/features/drawing_paper/state/drawing_paper_provider.dart';

/// Interactive 4-point global stylus pressure response curve editor and tactile
/// gesture settings matching Procreate / Krita / Clip Studio Paint calibration.
class StudioPressureCurveEditor extends ConsumerStatefulWidget {
  final DrawingPaperPayload initialPayload;

  const StudioPressureCurveEditor({super.key, required this.initialPayload});

  @override
  ConsumerState<StudioPressureCurveEditor> createState() =>
      _StudioPressureCurveEditorState();
}

class _StudioPressureCurveEditorState
    extends ConsumerState<StudioPressureCurveEditor> {
  int? _draggingHandleIndex;

  List<Offset> _editablePointsFor(StudioStylusSettings settings) {
    if (settings.pressurePreset == StylusPressurePreset.custom &&
        settings.customPressurePoints.length >= 2) {
      return List<Offset>.from(settings.customPressurePoints);
    }
    final curve = settings.activeCurve;
    return [
      Offset(0.0, curve.evaluate(0.0)),
      Offset(0.33, curve.evaluate(0.33)),
      Offset(0.67, curve.evaluate(0.67)),
      Offset(1.0, curve.evaluate(1.0)),
    ];
  }

  void _updateHandle(
    Offset localPos,
    Size graphSize,
    StudioStylusSettings settings,
    DrawingStudioNotifier notifier,
  ) {
    if (_draggingHandleIndex == null) return;
    final pts = _editablePointsFor(settings);
    final idx = _draggingHandleIndex!.clamp(0, pts.length - 1);
    final nx = (localPos.dx / math.max(1.0, graphSize.width)).clamp(0.0, 1.0);
    final ny = (1.0 - (localPos.dy / math.max(1.0, graphSize.height))).clamp(
      0.0,
      1.0,
    );

    final minX = idx == 0 ? 0.0 : (pts[idx - 1].dx + 0.05).clamp(0.0, 0.95);
    final maxX = idx == pts.length - 1
        ? 1.0
        : (pts[idx + 1].dx - 0.05).clamp(0.05, 1.0);

    pts[idx] = Offset(
      idx == 0 ? 0.0 : (idx == pts.length - 1 ? 1.0 : nx.clamp(minX, maxX)),
      ny,
    );
    notifier.updateStylusSettings(
      settings.copyWith(
        pressurePreset: StylusPressurePreset.custom,
        customPressurePoints: pts,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(drawingStudioProviderFamily(widget.initialPayload));
    final notifier = ref.read(
      drawingStudioProviderFamily(widget.initialPayload).notifier,
    );
    final settings = state.stylusSettings;
    final tokens = context.appTokens;
    final colorScheme = shadcn.Theme.of(context).colorScheme;
    final points = _editablePointsFor(settings);

    return Column(
      key: const ValueKey('studio-pressure-curve-editor'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Icon(shadcn.LucideIcons.penTool, size: 14, color: tokens.accent),
            const SizedBox(width: AppSpacing.xs),
            Expanded(
              child: Text(
                'Stylus Pressure Curve',
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: tokens.text,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Text(
              settings.pressurePreset.name.toUpperCase(),
              style: AppTypography.mono(
                context,
                fontSize: 10.5,
                color: tokens.textMuted,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            for (final preset in const [
              (StylusPressurePreset.linear, 'Linear'),
              (StylusPressurePreset.soft, 'Light Hand'),
              (StylusPressurePreset.firm, 'Firm Hand'),
              (StylusPressurePreset.sCurve, 'S-Curve'),
              (StylusPressurePreset.custom, 'Custom'),
            ])
              UiButton(
                key: ValueKey('pressure-preset-${preset.$1.name}'),
                size: UiButtonSize.xs,
                variant: settings.pressurePreset == preset.$1
                    ? UiButtonVariant.primary
                    : UiButtonVariant.outline,
                onPressed: () => notifier.updateStylusSettings(
                  settings.copyWith(pressurePreset: preset.$1),
                ),
                child: Text(preset.$2),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        LayoutBuilder(
          builder: (context, constraints) {
            final graphSize = Size(
              math.min(constraints.maxWidth, 320.0),
              132.0,
            );
            return GestureDetector(
              key: const ValueKey('pressure-curve-canvas'),
              onPanStart: (details) {
                var bestIdx = 0;
                var bestDist = double.infinity;
                for (var i = 0; i < points.length; i++) {
                  final screenPt = Offset(
                    points[i].dx * graphSize.width,
                    (1.0 - points[i].dy) * graphSize.height,
                  );
                  final dist = (details.localPosition - screenPt).distance;
                  if (dist < bestDist) {
                    bestDist = dist;
                    bestIdx = i;
                  }
                }
                _draggingHandleIndex = bestIdx;
                _updateHandle(
                  details.localPosition,
                  graphSize,
                  settings,
                  notifier,
                );
              },
              onPanUpdate: (details) => _updateHandle(
                details.localPosition,
                graphSize,
                settings,
                notifier,
              ),
              onPanEnd: (_) => _draggingHandleIndex = null,
              child: Container(
                width: graphSize.width,
                height: graphSize.height,
                decoration: BoxDecoration(
                  color: colorScheme.muted,
                  borderRadius: BorderRadius.circular(AppRadius.control),
                  border: Border.all(
                    color: tokens.panelBorder,
                    width: AppBorder.thin,
                  ),
                ),
                child: CustomPaint(
                  size: graphSize,
                  painter: _PressureCurvePainter(
                    settings: settings,
                    handles: points,
                    accentColor: tokens.accent,
                    gridColor: tokens.panelBorder,
                    surfaceColor: tokens.panelElevated,
                  ),
                ),
              ),
            );
          },
        ),
        const SizedBox(height: AppSpacing.sm),
        UiSwitch(
          key: const ValueKey('studio-quickshape-toggle'),
          label: const Text('QuickShape (Draw & Hold to Snap)'),
          semanticsLabel: 'Toggle QuickShape draw and hold',
          value: state.quickShapeEnabled,
          onChange: (_) => notifier.toggleQuickShape(),
        ),
        UiSwitch(
          label: const Text('2-Finger Undo / 3-Finger Redo & Scrub Clear'),
          semanticsLabel: 'Toggle multi-touch undo gestures',
          value: settings.twoFingerUndoEnabled,
          onChange: (v) => notifier.updateStylusSettings(
            settings.copyWith(twoFingerUndoEnabled: v),
          ),
        ),
        UiSwitch(
          label: const Text('Palm Rejection (Stylus Only)'),
          semanticsLabel: 'Toggle palm rejection',
          value: settings.palmRejection,
          onChange: (v) => notifier.updateStylusSettings(
            settings.copyWith(palmRejection: v),
          ),
        ),
        UiSwitch(
          label: const Text('Inverted Stylus Auto-Eraser'),
          semanticsLabel: 'Toggle inverted stylus eraser',
          value: settings.invertedEraserAuto,
          onChange: (v) => notifier.updateStylusSettings(
            settings.copyWith(invertedEraserAuto: v),
          ),
        ),
      ],
    );
  }
}

class _PressureCurvePainter extends CustomPainter {
  final StudioStylusSettings settings;
  final List<Offset> handles;
  final Color accentColor;
  final Color gridColor;
  final Color surfaceColor;

  const _PressureCurvePainter({
    required this.settings,
    required this.handles,
    required this.accentColor,
    required this.gridColor,
    required this.surfaceColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1.0;

    // 4x4 grid + diagonal linear reference
    for (var i = 1; i < 4; i++) {
      final x = size.width * (i / 4);
      final y = size.height * (i / 4);
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }
    canvas.drawLine(
      Offset(0, size.height),
      Offset(size.width, 0),
      Paint()
        ..color = gridColor.withValues(alpha: 0.7)
        ..strokeWidth = 1.0,
    );

    // Evaluated response curve
    final curvePath = Path();
    const samples = 48;
    for (var i = 0; i <= samples; i++) {
      final t = i / samples;
      final y = settings.calibratePressure(t);
      final pt = Offset(t * size.width, (1.0 - y) * size.height);
      if (i == 0) {
        curvePath.moveTo(pt.dx, pt.dy);
      } else {
        curvePath.lineTo(pt.dx, pt.dy);
      }
    }
    canvas.drawPath(
      curvePath,
      Paint()
        ..color = accentColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round,
    );

    // Draggable control handles
    final fillPaint = Paint()..color = surfaceColor;
    final strokePaint = Paint()
      ..color = accentColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;

    for (final h in handles) {
      final pt = Offset(h.dx * size.width, (1.0 - h.dy) * size.height);
      canvas.drawCircle(pt, 5.5, fillPaint);
      canvas.drawCircle(pt, 5.5, strokePaint);
    }
  }

  @override
  bool shouldRepaint(covariant _PressureCurvePainter oldDelegate) =>
      oldDelegate.settings != settings ||
      oldDelegate.accentColor != accentColor ||
      oldDelegate.gridColor != gridColor;
}
