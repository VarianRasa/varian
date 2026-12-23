import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image/image.dart' as img;
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:varian/app/responsive.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/features/drawing_paper/data/community_artwork_service.dart';
import 'package:varian/features/drawing_paper/domain/models/brush_engine_config.dart';
import 'package:varian/features/drawing_paper/domain/services/drawing_paper_renderer.dart';
import 'package:varian/features/drawing_paper/state/drawing_paper_provider.dart';

Future<void> showPublishArtworkDialog(
  BuildContext context, {
  required DrawingPaperPayload initialPayload,
}) {
  return showUiDialog<void>(
    context: context,
    useDock: false,
    builder: (_) => PublishArtworkDialog(initialPayload: initialPayload),
  );
}

class PublishArtworkDialog extends ConsumerStatefulWidget {
  final DrawingPaperPayload initialPayload;

  const PublishArtworkDialog({super.key, required this.initialPayload});

  @override
  ConsumerState<PublishArtworkDialog> createState() =>
      _PublishArtworkDialogState();
}

class _PublishArtworkDialogState extends ConsumerState<PublishArtworkDialog> {
  late final TextEditingController _titleController;
  final TextEditingController _descController = TextEditingController();
  final TextEditingController _tagsController = TextEditingController();
  final TextEditingController _priceController = TextEditingController(
    text: '10',
  );

  ArtworkCategory _category = ArtworkCategory.illustration;
  ArtworkLicenseType _license = ArtworkLicenseType.personal;
  ArtworkCurrency _currency = ArtworkCurrency.usd;
  bool _isPriced = false;
  bool _publishing = false;
  String? _statusMessage;
  bool _isError = false;
  Uint8List? _previewPng;
  List<String> _detectedEngines = const [];

  @override
  void initState() {
    super.initState();
    final state = ref.read(drawingStudioProviderFamily(widget.initialPayload));
    _titleController = TextEditingController(text: state.payload.presetName);
    _preparePreview(state.payload);
  }

  void _preparePreview(DrawingPaperPayload payload) {
    final preview = DrawingPaperRenderer.buildRasterPreview(
      payload,
      maxDimension: 1024,
    );
    final image = img.Image.fromBytes(
      width: preview.surface.width,
      height: preview.surface.height,
      bytes: preview.surface.pixels.buffer,
      numChannels: 4,
    );
    final engines = <String>{};
    for (final layer in payload.layers) {
      for (final stroke in layer.strokes) {
        final cfg = BrushStudioConfig.fromStoredStroke(stroke.engineConfigJson);
        if (cfg != null) {
          engines.add(cfg.engine.label);
        } else {
          engines.add('Krita');
        }
      }
    }
    _previewPng = Uint8List.fromList(img.encodePng(image));
    _detectedEngines = engines.toList(growable: false);
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descController.dispose();
    _tagsController.dispose();
    _priceController.dispose();
    super.dispose();
  }

  int _parsePriceCents() {
    if (!_isPriced) return 0;
    final cleaned = _priceController.text.replaceAll(',', '').trim();
    final value = double.tryParse(cleaned);
    if (value == null || value <= 0) return -1;
    return (value * _currency.minorUnitMultiplier).round();
  }

  Future<void> _submit() async {
    final png = _previewPng;
    if (png == null || png.isEmpty) return;
    final title = _titleController.text.trim();
    if (title.isEmpty) {
      setState(() {
        _statusMessage = 'Enter an artwork title before publishing.';
        _isError = true;
      });
      return;
    }
    final priceCents = _parsePriceCents();
    if (_isPriced && priceCents <= 0) {
      setState(() {
        _statusMessage = 'Enter a valid positive price.';
        _isError = true;
      });
      return;
    }

    setState(() {
      _publishing = true;
      _statusMessage = null;
      _isError = false;
    });

    final state = ref.read(drawingStudioProviderFamily(widget.initialPayload));
    final service = ref.read(communityArtworkServiceProvider);
    final result = await service.publishArtwork(
      pngBytes: png,
      title: title,
      description: _descController.text,
      category: _category,
      licenseType: _license,
      priceCents: priceCents,
      currency: _currency,
      tags: _tagsController.text
          .split(',')
          .map((t) => t.trim())
          .where((t) => t.isNotEmpty)
          .toList(growable: false),
      brushEngines: _detectedEngines,
      widthPx: state.payload.pixelWidth.round(),
      heightPx: state.payload.pixelHeight.round(),
      dpi: state.payload.dpi,
    );

    if (!mounted) return;
    setState(() => _publishing = false);
    if (result.item != null) {
      Navigator.pop(context);
      showUiToast(
        context,
        result.error ??
            'Published "${result.item!.title}" (${result.item!.formattedPrice}).',
        variant: result.error == null
            ? UiToastVariant.success
            : UiToastVariant.info,
      );
    } else {
      setState(() {
        _statusMessage = result.error ?? 'Publish failed.';
        _isError = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final state = ref.watch(drawingStudioProviderFamily(widget.initialPayload));
    final maxW = AppResponsive.dialogWidth(context, preferred: 640);
    final maxH = AppResponsive.dialogHeight(context, preferred: 640);

    return UiDialog(
      semanticsLabel: 'Publish Artwork to Community',
      constraints: BoxConstraints(maxWidth: maxW, maxHeight: maxH),
      builder: (dialogContext, style) => SizedBox(
        width: maxW,
        height: maxH,
        child: Padding(
          padding: AppResponsive.dialogPadding(dialogContext),
          child: Column(
            children: [
              AppDialogHeader(
                title: 'Publish Artwork to Community',
                icon: shadcn.LucideIcons.globe,
                closeTooltip: 'Close publish dialog',
                onClose: () => Navigator.pop(dialogContext),
              ),
              const SizedBox(height: AppSpacing.sm),
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (_previewPng != null)
                        Container(
                          width: double.infinity,
                          height: 180,
                          decoration: BoxDecoration(
                            color: tokens.panelElevated,
                            borderRadius: BorderRadius.circular(
                              AppRadius.control,
                            ),
                            border: Border.all(
                              color: tokens.panelBorder,
                              width: AppBorder.thin,
                            ),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Image.memory(
                            _previewPng!,
                            fit: BoxFit.contain,
                          ),
                        ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        '${state.payload.pixelWidth.toInt()} x ${state.payload.pixelHeight.toInt()} px · '
                        '${state.payload.dpi.toInt()} DPI'
                        '${_detectedEngines.isEmpty ? '' : ' · ${_detectedEngines.join(', ')}'}',
                        style:
                            AppTypography.mono(
                              context,
                              fontSize: AppTypography.metadataSize,
                              color: tokens.textMuted,
                            ).copyWith(
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Text(
                        'Title',
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                      const SizedBox(height: 4),
                      UiTextField(
                        key: const ValueKey('publish-artwork-title'),
                        controller: _titleController,
                        hint: 'Artwork title',
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        'Description',
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                      const SizedBox(height: 4),
                      UiTextField(
                        controller: _descController,
                        hint: 'Story, process notes, or license terms',
                        maxLines: 2,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        'Category',
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 4,
                        runSpacing: 4,
                        children: ArtworkCategory.values
                            .where((c) => c != ArtworkCategory.all)
                            .map(
                              (c) => UiButton(
                                size: UiButtonSize.sm,
                                variant: _category == c
                                    ? UiButtonVariant.primary
                                    : UiButtonVariant.outline,
                                onPressed: () => setState(() => _category = c),
                                child: Text(c.label),
                              ),
                            )
                            .toList(growable: false),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        'License',
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 4,
                        runSpacing: 4,
                        children: ArtworkLicenseType.values
                            .map(
                              (l) => UiButton(
                                size: UiButtonSize.sm,
                                variant: _license == l
                                    ? UiButtonVariant.primary
                                    : UiButtonVariant.outline,
                                onPressed: () => setState(() => _license = l),
                                child: Text(l.label),
                              ),
                            )
                            .toList(growable: false),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        'Pricing',
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          UiButton(
                            key: const ValueKey('publish-price-free'),
                            size: UiButtonSize.sm,
                            variant: !_isPriced
                                ? UiButtonVariant.primary
                                : UiButtonVariant.outline,
                            onPressed: () => setState(() => _isPriced = false),
                            child: const Text('Free'),
                          ),
                          const SizedBox(width: AppSpacing.xs),
                          UiButton(
                            key: const ValueKey('publish-price-paid'),
                            size: UiButtonSize.sm,
                            variant: _isPriced
                                ? UiButtonVariant.primary
                                : UiButtonVariant.outline,
                            onPressed: () => setState(() => _isPriced = true),
                            child: const Text('Set Price'),
                          ),
                          if (_isPriced) ...[
                            const SizedBox(width: AppSpacing.sm),
                            for (final cur in ArtworkCurrency.values)
                              Padding(
                                padding: const EdgeInsets.only(right: 4),
                                child: UiButton(
                                  size: UiButtonSize.sm,
                                  variant: _currency == cur
                                      ? UiButtonVariant.secondary
                                      : UiButtonVariant.ghost,
                                  onPressed: () =>
                                      setState(() => _currency = cur),
                                  child: Text(cur.code),
                                ),
                              ),
                          ],
                        ],
                      ),
                      if (_isPriced) ...[
                        const SizedBox(height: AppSpacing.xs),
                        UiTextField(
                          key: const ValueKey('publish-price-input'),
                          controller: _priceController,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          hint:
                              'Price in ${_currency.code} (e.g. ${_currency == ArtworkCurrency.idr ? '150000' : '25'})',
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Direct payment checkout is not enabled yet. Your price is displayed publicly with a license inquiry button.',
                          style: Theme.of(context).textTheme.bodySmall!
                              .copyWith(color: tokens.textMuted),
                        ),
                      ],
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        'Tags (comma separated)',
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                      const SizedBox(height: 4),
                      UiTextField(
                        controller: _tagsController,
                        hint: 'watercolor, fantasy, portrait',
                      ),
                      if (_statusMessage != null) ...[
                        const SizedBox(height: AppSpacing.sm),
                        Text(
                          _statusMessage!,
                          style: Theme.of(context).textTheme.bodySmall!
                              .copyWith(
                                color: _isError ? tokens.danger : tokens.text,
                              ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  UiButton(
                    variant: UiButtonVariant.ghost,
                    onPressed: _publishing
                        ? null
                        : () => Navigator.pop(dialogContext),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  UiButton(
                    key: const ValueKey('publish-artwork-submit'),
                    variant: UiButtonVariant.primary,
                    onPressed: _publishing ? null : _submit,
                    child: Text(
                      _publishing ? 'Publishing...' : 'Publish Artwork',
                    ),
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
