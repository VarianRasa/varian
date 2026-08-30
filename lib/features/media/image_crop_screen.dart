import 'dart:typed_data';
import 'package:crop_your_image/crop_your_image.dart';
import 'package:flutter/material.dart';
import 'package:forui/forui.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/forui_primitives.dart';

class ImageCropScreen extends StatefulWidget {
  final Uint8List imageData;
  final void Function(Uint8List croppedBytes) onCropped;

  const ImageCropScreen({
    super.key,
    required this.imageData,
    required this.onCropped,
  });

  @override
  State<ImageCropScreen> createState() => _ImageCropScreenState();
}

class _ImageCropScreenState extends State<ImageCropScreen> {
  final CropController _controller = CropController();

  @override
  Widget build(BuildContext context) {
    final tokens = context.theme.appTokens;
    return UiPageScaffold(
      title: const Text(
        'CROP IMAGE',
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.bold,
          letterSpacing: 1.2,
        ),
      ),
      leading: UiIconButton(
        icon: Icons.arrow_back,
        tooltip: 'Back',
        onPressed: () => Navigator.of(context).maybePop(),
      ),
      actions: [
        UiIconButton(
          icon: Icons.undo,
          tooltip: 'Undo',
          onPressed: _controller.undo,
        ),
        UiButton(
          onPressed: _controller.crop,
          prefix: const Icon(Icons.crop, size: 16),
          child: const Text('CROP'),
        ),
      ],
      child: Crop(
        image: widget.imageData,
        controller: _controller,
        onCropped: (result) {
          switch (result) {
            case CropSuccess(:final croppedImage):
              widget.onCropped(croppedImage);
              Navigator.of(context).pop();
            case CropFailure():
              showUiToast(
                context,
                'Crop failed',
                variant: UiToastVariant.error,
              );
          }
        },
        baseColor: tokens.canvas,
        maskColor: Colors.black.withValues(alpha: 0.6),
        radius: 8,
        progressIndicator: const FCircularProgress(),
      ),
    );
  }
}
