import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:varian/app/responsive.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/features/drawing_paper/domain/services/studio_filter_service.dart';
import 'package:varian/features/drawing_paper/state/drawing_paper_provider.dart';

Future<void> showStudioFilterDialog(
  BuildContext context, {
  required DrawingPaperPayload initialPayload,
}) {
  return showUiDialog<void>(
    context: context,
    useDock: false,
    builder: (_) => StudioFilterDialog(initialPayload: initialPayload),
  );
}

class StudioFilterDialog extends ConsumerStatefulWidget {
  final DrawingPaperPayload initialPayload;

  const StudioFilterDialog({super.key, required this.initialPayload});

  @override
  ConsumerState<StudioFilterDialog> createState() => _StudioFilterDialogState();
}

class _StudioFilterDialogState extends ConsumerState<StudioFilterDialog> {
  StudioRasterFilterKind _selected = StudioRasterFilterKind.gaussianBlur;
  double _strength = 0.55;
  double _radius = 4.0;
  double _angleDeg = 0.0;

  @override
  Widget build(BuildContext context) {
    final notifier = ref.read(
      drawingStudioProviderFamily(widget.initialPayload).notifier,
    );
    final tokens = context.appTokens;
    final width = AppResponsive.dialogWidth(context, preferred: 460);

    return UiDialog(
      semanticsLabel: 'Raster Filters and Liquify',
      constraints: BoxConstraints(maxWidth: width),
      builder: (dialogContext, style) => Padding(
        padding: AppResponsive.dialogPadding(dialogContext),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppDialogHeader(
              title: 'Filters & Liquify',
              icon: shadcn.LucideIcons.slidersHorizontal,
              closeTooltip: 'Close filters',
              onClose: () => Navigator.pop(dialogContext),
            ),
            const SizedBox(height: AppSpacing.md),
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              children: StudioRasterFilterKind.values
                  .map(
                    (kind) => UiButton(
                      key: ValueKey('studio-filter-kind-${kind.name}'),
                      size: UiButtonSize.sm,
                      variant: kind == _selected
                          ? UiButtonVariant.primary
                          : UiButtonVariant.outline,
                      onPressed: () => setState(() => _selected = kind),
                      child: Text(kind.label),
                    ),
                  )
                  .toList(growable: false),
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                SizedBox(
                  width: 68,
                  child: Text(
                    'Strength',
                    style: Theme.of(
                      context,
                    ).textTheme.labelSmall!.copyWith(color: tokens.textMuted),
                  ),
                ),
                Expanded(
                  child: UiSlider(
                    value: _strength,
                    onChanged: (v) => setState(() => _strength = v),
                  ),
                ),
                SizedBox(
                  width: 42,
                  child: Text(
                    '${(_strength * 100).round()}%',
                    textAlign: TextAlign.right,
                    style:
                        AppTypography.mono(
                          context,
                          fontSize: AppTypography.metadataSize,
                          color: tokens.text,
                        ).copyWith(
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                  ),
                ),
              ],
            ),
            Row(
              children: [
                SizedBox(
                  width: 68,
                  child: Text(
                    'Radius',
                    style: Theme.of(
                      context,
                    ).textTheme.labelSmall!.copyWith(color: tokens.textMuted),
                  ),
                ),
                Expanded(
                  child: UiSlider(
                    value: ((_radius - 1.0) / 17.0).clamp(0.0, 1.0),
                    onChanged: (v) => setState(() => _radius = 1.0 + v * 17.0),
                  ),
                ),
                SizedBox(
                  width: 42,
                  child: Text(
                    '${_radius.round()}px',
                    textAlign: TextAlign.right,
                    style:
                        AppTypography.mono(
                          context,
                          fontSize: AppTypography.metadataSize,
                          color: tokens.text,
                        ).copyWith(
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                  ),
                ),
              ],
            ),
            if (_selected == StudioRasterFilterKind.motionBlur)
              Row(
                children: [
                  SizedBox(
                    width: 68,
                    child: Text(
                      'Angle',
                      style: Theme.of(
                        context,
                      ).textTheme.labelSmall!.copyWith(color: tokens.textMuted),
                    ),
                  ),
                  Expanded(
                    child: UiSlider(
                      value: (_angleDeg / 360.0).clamp(0.0, 1.0),
                      onChanged: (v) => setState(() => _angleDeg = v * 360.0),
                    ),
                  ),
                  SizedBox(
                    width: 42,
                    child: Text(
                      '${_angleDeg.round()}°',
                      textAlign: TextAlign.right,
                      style:
                          AppTypography.mono(
                            context,
                            fontSize: AppTypography.metadataSize,
                            color: tokens.text,
                          ).copyWith(
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                    ),
                  ),
                ],
              ),
            const SizedBox(height: AppSpacing.md),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                UiButton(
                  variant: UiButtonVariant.ghost,
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Cancel'),
                ),
                const SizedBox(width: AppSpacing.sm),
                UiButton(
                  key: const ValueKey('studio-apply-filter-btn'),
                  variant: UiButtonVariant.primary,
                  onPressed: () {
                    notifier.applyRasterFilter(
                      _selected,
                      strength: _strength,
                      radius: _radius,
                      angleDeg: _angleDeg,
                    );
                    Navigator.pop(dialogContext);
                    showUiToast(
                      context,
                      'Applied ${_selected.label}.',
                      variant: UiToastVariant.success,
                    );
                  },
                  child: Text('Apply ${_selected.label}'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
