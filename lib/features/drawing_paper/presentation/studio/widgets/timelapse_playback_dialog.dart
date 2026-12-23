import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image/image.dart' as img;
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:varian/app/responsive.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/features/drawing_paper/domain/services/drawing_paper_renderer.dart';
import 'package:varian/features/drawing_paper/state/drawing_paper_provider.dart';
import 'package:varian/features/export/data/export_file_saver.dart';

class TimelapsePlaybackDialog extends ConsumerStatefulWidget {
  final DrawingPaperPayload initialPayload;

  const TimelapsePlaybackDialog({super.key, required this.initialPayload});

  @override
  ConsumerState<TimelapsePlaybackDialog> createState() =>
      _TimelapsePlaybackDialogState();
}

class _TimelapsePlaybackDialogState
    extends ConsumerState<TimelapsePlaybackDialog> {
  static const List<double> _speedOptions = [0.5, 1.0, 2.0, 4.0];

  int _currentFrame = 0;
  bool _isPlaying = false;
  double _speed = 1.0;

  Duration get _frameDelay =>
      Duration(milliseconds: (160 / _speed).round().clamp(30, 400));

  Future<void> _exportFramePng(DrawingPaperPayload payload) async {
    final framePayload = _payloadForFrame(payload);
    final preview = DrawingPaperRenderer.buildRasterPreview(
      framePayload,
      maxDimension: 1280,
    );
    final image = img.Image.fromBytes(
      width: preview.surface.width,
      height: preview.surface.height,
      bytes: preview.surface.pixels.buffer,
      numChannels: 4,
    );
    final pngBytes = Uint8List.fromList(img.encodePng(image));
    final outcome = await ExportFileSaver().save(
      fileName: 'timelapse-frame-${_currentFrame + 1}.png',
      bytes: pngBytes,
      mimeType: 'image/png',
      dialogTitle: 'Export Time-lapse Frame',
    );
    if (!mounted) return;
    showUiToast(
      context,
      switch (outcome) {
        ExportSaveOutcome.saved =>
          'Exported frame ${_currentFrame + 1} (${pngBytes.length} bytes).',
        ExportSaveOutcome.canceled => 'Export canceled.',
        ExportSaveOutcome.failed => 'Export failed.',
      },
      variant: outcome == ExportSaveOutcome.saved
          ? UiToastVariant.success
          : UiToastVariant.info,
    );
  }

  DrawingPaperPayload _payloadForFrame(DrawingPaperPayload base) {
    final recorder = ref
        .read(drawingStudioProviderFamily(widget.initialPayload).notifier)
        .timelapseRecorder;
    if (recorder.frameCount == 0) return base;
    final frame =
        recorder.frames[_currentFrame.clamp(0, recorder.frameCount - 1)];
    return base.copyWith(layers: frame.layerSnapshot);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(drawingStudioProviderFamily(widget.initialPayload));
    final notifier = ref.read(
      drawingStudioProviderFamily(widget.initialPayload).notifier,
    );
    final recorder = notifier.timelapseRecorder;
    final totalFrames = recorder.frameCount;
    final tokens = context.appTokens;
    final width = AppResponsive.dialogWidth(context, preferred: 680);
    final height = AppResponsive.dialogHeight(context, preferred: 520);
    final activeFrame = totalFrames > 0
        ? recorder.frames[_currentFrame.clamp(0, totalFrames - 1)]
        : null;

    return UiDialog(
      semanticsLabel: 'Drawing time-lapse playback',
      constraints: AppResponsive.dialogConstraints(
        context,
        maxWidth: 680,
        maxHeight: 520,
      ),
      builder: (context, style) => SizedBox(
        width: width,
        height: height,
        child: Padding(
          padding: AppResponsive.dialogPadding(context),
          child: Column(
            children: [
              Row(
                children: [
                  Icon(
                    shadcn.LucideIcons.circlePlay,
                    color: tokens.accent,
                    size: 20,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      'Drawing Time-lapse Playback',
                      style: style.titleTextStyle,
                    ),
                  ),
                  if (totalFrames > 0)
                    UiButton(
                      size: UiButtonSize.sm,
                      variant: UiButtonVariant.outline,
                      prefix: const Icon(
                        shadcn.LucideIcons.arrowDownToLine,
                        size: 14,
                      ),
                      onPressed: () => _exportFramePng(state.payload),
                      child: const Text('Export Frame'),
                    ),
                  const SizedBox(width: AppSpacing.xs),
                  UiIconButton(
                    icon: shadcn.LucideIcons.x,
                    tooltip: 'Close time-lapse playback',
                    size: UiButtonSize.sm,
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              Divider(color: tokens.panelBorder, thickness: AppBorder.thin),
              Expanded(
                child: UiSurface(
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  color: tokens.panelElevated,
                  borderRadius: BorderRadius.circular(tokens.controlRadius),
                  child: totalFrames > 0 && activeFrame != null
                      ? ClipRRect(
                          borderRadius: BorderRadius.circular(
                            AppRadius.control,
                          ),
                          child: CustomPaint(
                            key: const ValueKey('timelapse-canvas-preview'),
                            size: Size.infinite,
                            painter: _TimelapseFramePainter(
                              payload: state.payload,
                              layers: activeFrame.layerSnapshot,
                            ),
                          ),
                        )
                      : Center(
                          child: Text(
                            'No timelapse steps recorded yet.',
                            style: Theme.of(context).textTheme.bodySmall!
                                .copyWith(color: tokens.textMuted),
                          ),
                        ),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              if (activeFrame != null)
                Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: 2,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      'Frame ${_currentFrame + 1} / $totalFrames',
                      style:
                          AppTypography.mono(
                            context,
                            fontSize: AppTypography.metadataSize,
                            color: tokens.text,
                          ).copyWith(
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                    ),
                    Text(
                      activeFrame.action,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.bodySmall(
                        context,
                        color: tokens.textMuted,
                      ),
                    ),
                    for (final s in _speedOptions)
                      UiButton(
                        size: UiButtonSize.sm,
                        variant: _speed == s
                            ? UiButtonVariant.primary
                            : UiButtonVariant.ghost,
                        onPressed: () => setState(() => _speed = s),
                        child: Text('${s}x'),
                      ),
                  ],
                ),
              const SizedBox(height: AppSpacing.xs),
              Row(
                children: [
                  UiIconButton(
                    icon: _isPlaying
                        ? shadcn.LucideIcons.pause
                        : shadcn.LucideIcons.play,
                    tooltip: _isPlaying ? 'Pause playback' : 'Play playback',
                    variant: UiButtonVariant.ghost,
                    onPressed: totalFrames > 0
                        ? () async {
                            final shouldPlay = !_isPlaying;
                            setState(() => _isPlaying = shouldPlay);
                            if (!shouldPlay) return;

                            while (mounted && _isPlaying) {
                              await Future<void>.delayed(_frameDelay);
                              if (!mounted || !_isPlaying) break;
                              setState(() {
                                _currentFrame =
                                    (_currentFrame + 1) % totalFrames;
                              });
                            }
                          }
                        : null,
                  ),
                  Expanded(
                    child: UiSlider(
                      key: const ValueKey('timelapse-frame-slider'),
                      semanticsLabel: 'Time-lapse frame',
                      semanticValueFormatterCallback: (value) {
                        final frame = (value * (totalFrames - 1)).round() + 1;
                        return 'Frame $frame of $totalFrames';
                      },
                      value: totalFrames > 1
                          ? (_currentFrame / (totalFrames - 1)).clamp(0.0, 1.0)
                          : 0.0,
                      divisions: totalFrames > 1 ? totalFrames - 1 : null,
                      onChanged: totalFrames > 0
                          ? (value) => setState(
                              () => _currentFrame = (value * (totalFrames - 1))
                                  .round(),
                            )
                          : null,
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

class _TimelapseFramePainter extends CustomPainter {
  final DrawingPaperPayload payload;
  final List<DrawingLayer> layers;

  const _TimelapseFramePainter({required this.payload, required this.layers});

  @override
  void paint(Canvas canvas, Size size) {
    final docW = payload.pixelWidth <= 0 ? 1.0 : payload.pixelWidth;
    final docH = payload.pixelHeight <= 0 ? 1.0 : payload.pixelHeight;
    final scale = (size.width / docW) < (size.height / docH)
        ? (size.width / docW)
        : (size.height / docH);
    final drawW = docW * scale;
    final drawH = docH * scale;
    final offsetX = (size.width - drawW) / 2.0;
    final offsetY = (size.height - drawH) / 2.0;

    canvas.save();
    canvas.translate(offsetX, offsetY);
    canvas.scale(scale, scale);

    final paperRect = Rect.fromLTWH(0, 0, docW, docH);
    canvas.drawRect(paperRect, Paint()..color = payload.paperColor);
    canvas.clipRect(paperRect);

    for (int i = layers.length - 1; i >= 0; i--) {
      final layer = layers[i];
      if (!layer.visible || layer.type == LayerType.folder) continue;
      if (layer.type == LayerType.adjustment) continue;
      for (final stroke in layer.strokes) {
        DrawingPaperRenderer.paintStudioStroke(
          canvas,
          stroke,
          paperColor: payload.paperColor,
          layerOpacity: layer.opacity,
        );
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _TimelapseFramePainter old) =>
      old.layers != layers || old.payload != payload;
}
