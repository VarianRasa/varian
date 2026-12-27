import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/features/drawing_paper/state/drawing_paper_provider.dart';

Future<void> showStudioCanvasResizeDialog(
  BuildContext context, {
  required DrawingPaperPayload initialPayload,
}) {
  return showUiDialog<void>(
    context: context,
    builder: (_) => StudioCanvasResizeDialog(initialPayload: initialPayload),
  );
}

class StudioCanvasResizeDialog extends ConsumerStatefulWidget {
  final DrawingPaperPayload initialPayload;

  const StudioCanvasResizeDialog({super.key, required this.initialPayload});

  @override
  ConsumerState<StudioCanvasResizeDialog> createState() =>
      _StudioCanvasResizeDialogState();
}

class _StudioCanvasResizeDialogState
    extends ConsumerState<StudioCanvasResizeDialog> {
  late final TextEditingController _widthCtrl;
  late final TextEditingController _heightCtrl;
  late final TextEditingController _dpiCtrl;
  bool _resample = false;
  Alignment _anchor = Alignment.center;
  String? _selectedPresetName;

  static const _anchors = <Alignment>[
    Alignment.topLeft,
    Alignment.topCenter,
    Alignment.topRight,
    Alignment.centerLeft,
    Alignment.center,
    Alignment.centerRight,
    Alignment.bottomLeft,
    Alignment.bottomCenter,
    Alignment.bottomRight,
  ];

  @override
  void initState() {
    super.initState();
    final current = ref
        .read(drawingStudioProviderFamily(widget.initialPayload))
        .payload;
    _widthCtrl = TextEditingController(
      text: current.pixelWidth.round().toString(),
    );
    _heightCtrl = TextEditingController(
      text: current.pixelHeight.round().toString(),
    );
    _dpiCtrl = TextEditingController(text: current.dpi.round().toString());
    _selectedPresetName = current.presetName;
  }

  @override
  void dispose() {
    _widthCtrl.dispose();
    _heightCtrl.dispose();
    _dpiCtrl.dispose();
    super.dispose();
  }

  void _applyPreset(PaperPresetSpec preset) {
    setState(() {
      _selectedPresetName = preset.name;
      _widthCtrl.text = preset.pixelWidth.toString();
      _heightCtrl.text = preset.pixelHeight.toString();
      _dpiCtrl.text = preset.defaultDpi.round().toString();
    });
  }

  void _submit() {
    final width = double.tryParse(_widthCtrl.text.trim());
    final height = double.tryParse(_heightCtrl.text.trim());
    final dpi = double.tryParse(_dpiCtrl.text.trim());
    if (width == null || height == null || width < 64 || height < 64) {
      showUiToast(
        context,
        'Enter valid width and height (minimum 64 px).',
        variant: UiToastVariant.error,
      );
      return;
    }
    ref
        .read(drawingStudioProviderFamily(widget.initialPayload).notifier)
        .resizeCanvas(
          width: width.clamp(64.0, 8192.0),
          height: height.clamp(64.0, 8192.0),
          dpi: dpi?.clamp(72.0, 1200.0),
          presetName: _selectedPresetName ?? 'Custom',
          resample: _resample,
          anchor: _anchor,
        );
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
    showUiToast(
      context,
      'Canvas resized to ${width.round()}×${height.round()} px.',
      variant: UiToastVariant.success,
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(drawingStudioProviderFamily(widget.initialPayload));
    final tokens = context.appTokens;
    return UiDialog(
      key: const ValueKey('studio-canvas-resize-dialog'),
      semanticsLabel: 'Crop and resize canvas',
      constraints: const BoxConstraints(maxWidth: 460),
      builder: (ctx, style) => Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(shadcn.LucideIcons.crop, size: 18, color: tokens.accent),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: Text(
                      'Crop & Resize Canvas',
                      style: style.titleTextStyle,
                    ),
                  ),
                  UiIconButton(
                    icon: shadcn.LucideIcons.x,
                    tooltip: 'Close dialog',
                    size: UiButtonSize.sm,
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Change dimensions with full Undo support. Crop/Extend keeps artwork scale; Resample scales all strokes and shapes.',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: tokens.textMuted),
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                'PRESETS',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: tokens.textMuted,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: [
                  for (final preset in PaperPresetSpec.presets.take(6))
                    UiButton(
                      size: UiButtonSize.xs,
                      variant: _selectedPresetName == preset.name
                          ? UiButtonVariant.primary
                          : UiButtonVariant.outline,
                      onPressed: () => _applyPreset(preset),
                      child: Text(preset.name),
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Width (px)',
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(color: tokens.textMuted),
                        ),
                        const SizedBox(height: 4),
                        UiTextField(
                          key: const ValueKey('resize-width-field'),
                          controller: _widthCtrl,
                          keyboardType: TextInputType.number,
                          onChanged: (_) => _selectedPresetName = 'Custom',
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Height (px)',
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(color: tokens.textMuted),
                        ),
                        const SizedBox(height: 4),
                        UiTextField(
                          key: const ValueKey('resize-height-field'),
                          controller: _heightCtrl,
                          keyboardType: TextInputType.number,
                          onChanged: (_) => _selectedPresetName = 'Custom',
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  SizedBox(
                    width: 84,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'DPI',
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(color: tokens.textMuted),
                        ),
                        const SizedBox(height: 4),
                        UiTextField(
                          key: const ValueKey('resize-dpi-field'),
                          controller: _dpiCtrl,
                          keyboardType: TextInputType.number,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  Expanded(
                    child: UiButton(
                      key: const ValueKey('resize-mode-crop'),
                      size: UiButtonSize.sm,
                      variant: !_resample
                          ? UiButtonVariant.primary
                          : UiButtonVariant.outline,
                      onPressed: () => setState(() => _resample = false),
                      child: const Text('Crop / Extend'),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: UiButton(
                      key: const ValueKey('resize-mode-resample'),
                      size: UiButtonSize.sm,
                      variant: _resample
                          ? UiButtonVariant.primary
                          : UiButtonVariant.outline,
                      onPressed: () => setState(() => _resample = true),
                      child: const Text('Resample Scale'),
                    ),
                  ),
                ],
              ),
              if (!_resample) ...[
                const SizedBox(height: AppSpacing.md),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Anchor Position',
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(
                                  color: tokens.text,
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Choose where existing artwork stays anchored when cropping or extending the paper.',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: tokens.textMuted),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    SizedBox(
                      width: 84,
                      height: 84,
                      child: GridView.count(
                        crossAxisCount: 3,
                        mainAxisSpacing: 4,
                        crossAxisSpacing: 4,
                        physics: const NeverScrollableScrollPhysics(),
                        children: [
                          for (final align in _anchors)
                            InkWell(
                              borderRadius: BorderRadius.circular(4),
                              onTap: () => setState(() => _anchor = align),
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: _anchor == align
                                      ? tokens.accent
                                      : tokens.panelElevated,
                                  borderRadius: BorderRadius.circular(4),
                                  border: Border.all(
                                    color: _anchor == align
                                        ? tokens.accent
                                        : tokens.panelBorder,
                                    width: AppBorder.thin,
                                  ),
                                ),
                                child: Center(
                                  child: Container(
                                    width: 6,
                                    height: 6,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: _anchor == align
                                          ? tokens.accentForeground
                                          : tokens.textMuted,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: AppSpacing.lg),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  UiButton(
                    variant: UiButtonVariant.ghost,
                    onPressed: () => Navigator.of(ctx).pop(),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  UiButton(
                    key: const ValueKey('resize-apply-button'),
                    variant: UiButtonVariant.primary,
                    onPressed: _submit,
                    child: const Text('Apply Resize'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
