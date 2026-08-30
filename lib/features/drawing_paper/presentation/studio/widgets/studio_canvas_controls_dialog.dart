import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/forui_primitives.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/features/drawing_paper/state/drawing_paper_provider.dart';

class StudioCanvasControlsDialog extends ConsumerWidget {
  final DrawingPaperPayload initialPayload;

  const StudioCanvasControlsDialog({super.key, required this.initialPayload});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(drawingStudioProviderFamily(initialPayload));
    final notifier = ref.read(
      drawingStudioProviderFamily(initialPayload).notifier,
    );
    final tokens = context.theme.appTokens;

    return FDialog(
      semanticsLabel: 'Canvas and view controls',
      constraints: BoxConstraints(
        minWidth: 280,
        maxWidth: (MediaQuery.sizeOf(context).width - 32).clamp(280.0, 560.0),
      ),
      builder: (context, style) => Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.tune, color: tokens.accent, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Canvas & View Controls',
                    style: style.titleTextStyle,
                  ),
                ),
                UiIconButton(
                  icon: Icons.close,
                  tooltip: 'Close canvas controls',
                  size: FButtonSizeVariant.sm,
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            Divider(color: tokens.panelBorder),
            FSwitch(
              label: const Text('Show Grid (50px)'),
              semanticsLabel: 'Show grid',
              value: state.payload.showGrid,
              onChange: (_) => notifier.toggleGrid(),
            ),
            FSwitch(
              label: const Text('Pixel Grid (Zoom In)'),
              semanticsLabel: 'Show pixel grid',
              value: state.payload.showPixelGrid,
              onChange: (_) => notifier.togglePixelGrid(),
            ),
            FSwitch(
              label: const Text('Manga Safe Bleed Margin'),
              semanticsLabel: 'Show manga safe bleed margin',
              value: state.payload.showMangaBleed,
              onChange: (_) => notifier.toggleMangaBleed(),
            ),
            FSwitch(
              label: const Text('Reference Window (PiP)'),
              semanticsLabel: 'Show reference window',
              value: state.payload.referenceConfig.visible,
              onChange: (value) => notifier.updateReferenceConfig(
                state.payload.referenceConfig.copyWith(visible: value),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Canvas Rotation',
                  style: TextStyle(color: tokens.textMuted, fontSize: 12),
                ),
                Text(
                  '${(state.viewRotation * 180 / 3.14159265).toInt()}°',
                  style: TextStyle(
                    color: tokens.text,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            FSlider(
              control: FSliderControl.managedContinuous(
                initial: FSliderValue(
                  max: ((state.viewRotation + 3.14159265) / (2 * 3.14159265))
                      .clamp(0.0, 1.0),
                ),
                onChange: (value) => notifier.setViewRotation(
                  -3.14159265 + value.max * (2 * 3.14159265),
                ),
              ),
              tooltipControls: const FSliderTooltipControls.disabled(),
            ),
          ],
        ),
      ),
    );
  }
}
