import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:varian/app/responsive.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/features/drawing_paper/presentation/studio/widgets/studio_pressure_curve_editor.dart';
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
    final tokens = context.appTokens;

    final maxHeight = AppResponsive.dialogHeight(context, preferred: 520);
    return UiDialog(
      semanticsLabel: 'Canvas and view controls',
      constraints: AppResponsive.dialogConstraints(
        context,
        maxWidth: 560,
        maxHeight: maxHeight,
      ),
      builder: (context, style) => SizedBox(
        width: AppResponsive.dialogWidth(context, preferred: 560),
        height: maxHeight,
        child: SingleChildScrollView(
          padding: AppResponsive.dialogPadding(context),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppDialogHeader(
                title: 'Canvas & View Controls',
                icon: shadcn.LucideIcons.slidersHorizontal,
                closeTooltip: 'Close canvas controls',
                onClose: () => Navigator.pop(context),
              ),
              const SizedBox(height: AppSpacing.sm),
              UiSwitch(
                label: const Text('Show Grid (50px)'),
                semanticsLabel: 'Show grid',
                value: state.payload.showGrid,
                onChange: (_) => notifier.toggleGrid(),
              ),
              UiSwitch(
                label: const Text('Pixel Grid (Zoom In)'),
                semanticsLabel: 'Show pixel grid',
                value: state.payload.showPixelGrid,
                onChange: (_) => notifier.togglePixelGrid(),
              ),
              UiSwitch(
                label: const Text('Manga Safe Bleed Margin'),
                semanticsLabel: 'Show manga safe bleed margin',
                value: state.payload.showMangaBleed,
                onChange: (_) => notifier.toggleMangaBleed(),
              ),
              UiSwitch(
                label: const Text('Reference Window (PiP)'),
                semanticsLabel: 'Show reference window',
                value: state.payload.referenceConfig.visible,
                onChange: (value) => notifier.updateReferenceConfig(
                  state.payload.referenceConfig.copyWith(visible: value),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Divider(
                color: tokens.panelBorder,
                height: AppSpacing.md,
                thickness: AppBorder.thin,
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Canvas Rotation',
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall!.copyWith(color: tokens.textMuted),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${(state.viewRotation * 180 / 3.14159265).round()}°',
                        style:
                            AppTypography.mono(
                              context,
                              fontSize: AppTypography.labelSize,
                              color: tokens.text,
                              fontWeight: FontWeight.w500,
                            ).copyWith(
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                      ),
                      if (state.viewRotation.abs() > 0.01) ...[
                        const SizedBox(width: AppSpacing.xs),
                        UiButton(
                          size: UiButtonSize.xs,
                          variant: UiButtonVariant.ghost,
                          onPressed: () => notifier.setViewRotation(0.0),
                          child: const Text('Reset'),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
              UiSlider(
                value: ((state.viewRotation + 3.14159265) / (2 * 3.14159265))
                    .clamp(0.0, 1.0),
                onChanged: (value) => notifier.setViewRotation(
                  -3.14159265 + value * (2 * 3.14159265),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Container(height: AppBorder.thin, color: tokens.panelBorder),
              const SizedBox(height: AppSpacing.md),
              StudioPressureCurveEditor(initialPayload: initialPayload),
            ],
          ),
        ),
      ),
    );
  }
}
