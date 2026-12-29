import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/features/drawing_paper/state/drawing_paper_provider.dart';

/// Procreate-style slim vertical Brush Size & Opacity HUD docked along the left
/// edge of the canvas for fast one-handed adjustments while painting.
class StudioCanvasSideSliders extends ConsumerWidget {
  final DrawingPaperPayload initialPayload;

  const StudioCanvasSideSliders({super.key, required this.initialPayload});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(drawingStudioProviderFamily(initialPayload));
    final notifier = ref.read(
      drawingStudioProviderFamily(initialPayload).notifier,
    );
    if (!state.showSideSliders) return const SizedBox.shrink();

    final tokens = context.appTokens;
    final edgeBorder = BorderSide(
      color: tokens.panelBorder,
      width: AppBorder.thin,
    );
    return DecoratedBox(
      key: const ValueKey('studio-procreate-side-sliders'),
      decoration: BoxDecoration(
        color: tokens.panelElevated.withValues(alpha: 0.96),
        borderRadius: const BorderRadius.horizontal(
          left: Radius.zero,
          right: Radius.circular(14),
        ),
        border: Border(top: edgeBorder, right: edgeBorder, bottom: edgeBorder),
        boxShadow: AppShadows.dock(tokens),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.xs + 1,
          AppSpacing.sm,
          AppSpacing.xs + 2,
          AppSpacing.sm,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Tooltip(
              message: 'ColorDrop: Drag swatch onto paper to fill',
              child: Draggable<Color>(
                key: const ValueKey('studio-colordrop-swatch'),
                data: state.primaryColor,
                feedback: Material(
                  color: Colors.transparent,
                  child: Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: state.primaryColor,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 2.5),
                      boxShadow: AppShadows.dock(tokens),
                    ),
                  ),
                ),
                child: Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: state.primaryColor,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: tokens.text.withValues(alpha: 0.45),
                      width: 1.5,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            _VerticalHudSlider(
              key: const ValueKey('studio-side-size-slider'),
              label: 'SIZE',
              valueLabel: '${state.brushSize.round()}',
              normalizedValue: ((state.brushSize - 1.0) / 119.0).clamp(
                0.0,
                1.0,
              ),
              accentColor: tokens.accent,
              trackColor: tokens.panelBorder,
              textColor: tokens.text,
              mutedColor: tokens.textMuted,
              onChanged: (norm) => notifier.setBrushSize(1.0 + norm * 119.0),
            ),
            const SizedBox(height: AppSpacing.md),
            _VerticalHudSlider(
              key: const ValueKey('studio-side-opacity-slider'),
              label: 'OPAC',
              valueLabel: '${(state.brushOpacity * 100).round()}%',
              normalizedValue: ((state.brushOpacity - 0.05) / 0.95).clamp(
                0.0,
                1.0,
              ),
              accentColor: tokens.accent,
              trackColor: tokens.panelBorder,
              textColor: tokens.text,
              mutedColor: tokens.textMuted,
              onChanged: (norm) => notifier.setBrushOpacity(0.05 + norm * 0.95),
            ),
          ],
        ),
      ),
    );
  }
}

class _VerticalHudSlider extends StatelessWidget {
  final String label;
  final String valueLabel;
  final double normalizedValue;
  final Color accentColor;
  final Color trackColor;
  final Color textColor;
  final Color mutedColor;
  final ValueChanged<double> onChanged;

  const _VerticalHudSlider({
    super.key,
    required this.label,
    required this.valueLabel,
    required this.normalizedValue,
    required this.accentColor,
    required this.trackColor,
    required this.textColor,
    required this.mutedColor,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    const trackHeight = 96.0;

    void handleLocal(double dy) {
      final norm = (1.0 - (dy / trackHeight)).clamp(0.0, 1.0);
      onChanged(norm);
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          valueLabel,
          style: AppTypography.mono(
            context,
            fontSize: 10,
            color: textColor,
            fontWeight: FontWeight.w600,
          ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
        ),
        const SizedBox(height: 4),
        Semantics(
          slider: true,
          label: label,
          value: valueLabel,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onVerticalDragDown: (d) => handleLocal(d.localPosition.dy),
            onVerticalDragUpdate: (d) => handleLocal(d.localPosition.dy),
            onTapDown: (d) => handleLocal(d.localPosition.dy),
            child: SizedBox(
              width: 30,
              height: trackHeight,
              child: CustomPaint(
                painter: _VerticalTrackPainter(
                  value: normalizedValue,
                  accentColor: accentColor,
                  trackColor: trackColor,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 3),
        Text(
          label,
          style: Theme.of(
            context,
          ).textTheme.labelSmall!.copyWith(fontSize: 9, color: mutedColor),
        ),
      ],
    );
  }
}

class _VerticalTrackPainter extends CustomPainter {
  final double value;
  final Color accentColor;
  final Color trackColor;

  const _VerticalTrackPainter({
    required this.value,
    required this.accentColor,
    required this.trackColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final trackRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(cx, size.height / 2),
        width: 6,
        height: size.height,
      ),
      const Radius.circular(3),
    );
    canvas.drawRRect(trackRect, Paint()..color = trackColor);

    final fillTop = size.height * (1.0 - value.clamp(0.0, 1.0));
    final fillRect = RRect.fromRectAndRadius(
      Rect.fromLTRB(cx - 3, fillTop, cx + 3, size.height),
      const Radius.circular(3),
    );
    canvas.drawRRect(fillRect, Paint()..color = accentColor);

    canvas.drawCircle(Offset(cx, fillTop), 7, Paint()..color = accentColor);
    canvas.drawCircle(
      Offset(cx, fillTop),
      3.5,
      Paint()..color = const Color(0xFFFFFFFF),
    );
  }

  @override
  bool shouldRepaint(covariant _VerticalTrackPainter old) =>
      old.value != value ||
      old.accentColor != accentColor ||
      old.trackColor != trackColor;
}
