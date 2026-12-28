import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image/image.dart' as img;
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:varian/app/responsive.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/features/drawing_paper/domain/services/drawing_paper_renderer.dart';
import 'package:varian/features/drawing_paper/domain/services/raster_asset_store.dart';
import 'package:varian/features/drawing_paper/domain/services/timelapse_recorder.dart';
import 'package:varian/features/drawing_paper/state/drawing_paper_provider.dart';
import 'package:varian/features/export/data/export_file_saver.dart';
import 'package:varian/features/export/video_export_worker.dart';
import 'package:varian/features/settings/state/settings_controller.dart';

class TimelapsePlaybackDialog extends ConsumerStatefulWidget {
  final DrawingPaperPayload initialPayload;
  final VideoExportWorker? videoExportWorker;
  final ExportFileSaver? fileSaver;
  final RasterAssetStore? rasterAssetStore;

  const TimelapsePlaybackDialog({
    super.key,
    required this.initialPayload,
    this.videoExportWorker,
    this.fileSaver,
    this.rasterAssetStore,
  });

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

  VideoExportCapability? _videoCapability;
  bool _probingVideo = false;
  bool _didStartProbe = false;

  bool _exportingVideo = false;
  bool _exportCancelled = false;
  double _exportProgress = 0.0;
  String _exportStage = '';

  final Map<int, ui.Image> _persistedFrameImages = {};
  final Set<int> _loadingPersistedFrames = {};

  Duration get _frameDelay =>
      Duration(milliseconds: (160 / _speed).round().clamp(30, 400));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_didStartProbe) {
      _didStartProbe = true;
      unawaited(_probeVideoCapability());
    }
  }

  @override
  void didUpdateWidget(covariant TimelapsePlaybackDialog oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.videoExportWorker != oldWidget.videoExportWorker) {
      _videoCapability = null;
      unawaited(_probeVideoCapability());
    }
  }

  @override
  void dispose() {
    _exportCancelled = true;
    for (final image in _persistedFrameImages.values) {
      image.dispose();
    }
    _persistedFrameImages.clear();
    super.dispose();
  }

  VideoExportWorker _resolveVideoWorker() =>
      widget.videoExportWorker ?? ref.read(videoExportWorkerProvider);

  String? _resolveConfiguredFfmpegPath() {
    try {
      return ref.read(configuredFfmpegExecutablePathProvider);
    } catch (_) {
      return null;
    }
  }

  Future<void> _probeVideoCapability() async {
    if (!mounted) return;
    setState(() => _probingVideo = true);
    try {
      final worker = _resolveVideoWorker();
      final configuredPath = _resolveConfiguredFfmpegPath();
      final capability = widget.videoExportWorker != null
          ? await worker.probeCapability(configuredFfmpegPath: configuredPath)
          : await Zone.root.run(
              () =>
                  worker.probeCapability(configuredFfmpegPath: configuredPath),
            );
      if (!mounted) return;
      setState(() {
        _videoCapability = capability;
        _probingVideo = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _videoCapability = VideoExportCapability(
          supportedFormats: const <VideoExportFormat>{},
          reason:
              'Video encoder unavailable ($error). Export GIF or Frame PNG instead.',
          recommendedFallback: 'gif',
        );
        _probingVideo = false;
      });
    }
  }

  void _ensurePersistedFrameDecoded(
    TimelapseRecorder recorder,
    int frameIndex,
  ) {
    if (frameIndex < 0 || frameIndex >= recorder.frameCount) return;
    final frame = recorder.frames[frameIndex];
    if (frame.rasterFrameRef == null ||
        _persistedFrameImages.containsKey(frameIndex) ||
        _loadingPersistedFrames.contains(frameIndex)) {
      return;
    }
    _loadingPersistedFrames.add(frameIndex);
    unawaited(() async {
      try {
        final pngBytes = await recorder.loadFrameBytes(
          frameIndex,
          store: widget.rasterAssetStore,
        );
        if (pngBytes == null || pngBytes.isEmpty || !mounted) return;
        final codec = await ui.instantiateImageCodec(pngBytes);
        final decoded = await codec.getNextFrame();
        if (!mounted) {
          decoded.image.dispose();
          return;
        }
        setState(() {
          _persistedFrameImages[frameIndex]?.dispose();
          _persistedFrameImages[frameIndex] = decoded.image;
        });
      } catch (_) {
        // Fall back to vector layer snapshot rendering.
      } finally {
        _loadingPersistedFrames.remove(frameIndex);
      }
    }());
  }

  Future<Uint8List> _renderFramePngBytes(
    DrawingPaperPayload basePayload,
    TimelapseRecorder recorder,
    int frameIndex, {
    int? targetWidth,
    int? targetHeight,
    double maxDimension = 1280.0,
  }) async {
    final persisted = await recorder.loadFrameBytes(
      frameIndex,
      store: widget.rasterAssetStore,
    );
    if (persisted != null && persisted.isNotEmpty) {
      if (targetWidth == null || targetHeight == null) {
        return persisted;
      }
      final decoded = img.decodePng(persisted);
      if (decoded != null) {
        if (decoded.width == targetWidth && decoded.height == targetHeight) {
          return persisted;
        }
        final resized = img.copyResize(
          decoded,
          width: targetWidth,
          height: targetHeight,
          interpolation: img.Interpolation.linear,
        );
        return Uint8List.fromList(img.encodePng(resized));
      }
    }

    final frame = recorder.frames[frameIndex.clamp(0, recorder.frameCount - 1)];
    final framePayload = basePayload.copyWith(layers: frame.layerSnapshot);
    final preview = DrawingPaperRenderer.buildRasterPreview(
      framePayload,
      maxDimension: maxDimension,
    );
    var image = img.Image.fromBytes(
      width: preview.surface.width,
      height: preview.surface.height,
      bytes: preview.surface.pixels.buffer,
      numChannels: 4,
    );
    if (targetWidth != null &&
        targetHeight != null &&
        (image.width != targetWidth || image.height != targetHeight)) {
      image = img.copyResize(
        image,
        width: targetWidth,
        height: targetHeight,
        interpolation: img.Interpolation.linear,
      );
    }
    return Uint8List.fromList(img.encodePng(image));
  }

  Future<void> _exportFramePng(DrawingPaperPayload payload) async {
    final recorder = ref
        .read(drawingStudioProviderFamily(widget.initialPayload).notifier)
        .timelapseRecorder;
    if (recorder.frameCount == 0) return;

    final pngBytes = await _renderFramePngBytes(
      payload,
      recorder,
      _currentFrame,
      maxDimension: 1280.0,
    );
    final saver = widget.fileSaver ?? ExportFileSaver();
    final outcome = await saver.save(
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

  Future<void> _exportGif(DrawingPaperPayload payload) async {
    final recorder = ref
        .read(drawingStudioProviderFamily(widget.initialPayload).notifier)
        .timelapseRecorder;
    if (recorder.frameCount == 0) return;

    setState(() {
      _exportingVideo = true;
      _exportCancelled = false;
      _exportProgress = 0.0;
      _exportStage = 'Encoding GIF...';
    });

    try {
      final fps = (6 * _speed).round().clamp(1, 30);
      final durationCentis = math.max(2, (100 / fps).round());
      final encoder = img.GifEncoder(repeat: 0);
      for (int i = 0; i < recorder.frameCount; i++) {
        if (_exportCancelled || !mounted) {
          if (mounted) {
            showUiToast(
              context,
              'GIF export canceled.',
              variant: UiToastVariant.info,
            );
          }
          return;
        }
        final pngBytes = await _renderFramePngBytes(
          payload,
          recorder,
          i,
          maxDimension: 720.0,
        );
        final decoded = img.decodePng(pngBytes);
        if (decoded != null) {
          encoder.addFrame(decoded, duration: durationCentis);
        }
        if (mounted) {
          setState(() {
            _exportProgress = (i + 1) / recorder.frameCount;
            _exportStage = 'Encoding GIF (${i + 1}/${recorder.frameCount})...';
          });
        }
      }

      final gifBytes = encoder.finish();
      if (!mounted) return;
      if (gifBytes == null || gifBytes.isEmpty) {
        showUiToast(
          context,
          'Could not encode time-lapse GIF.',
          variant: UiToastVariant.error,
        );
        return;
      }

      final saver = widget.fileSaver ?? ExportFileSaver();
      final outcome = await saver.save(
        fileName: 'drawing-timelapse.gif',
        bytes: gifBytes,
        mimeType: 'image/gif',
        dialogTitle: 'Export Time-lapse GIF',
      );
      if (!mounted) return;
      showUiToast(
        context,
        switch (outcome) {
          ExportSaveOutcome.saved =>
            'Saved drawing-timelapse.gif (${gifBytes.length} bytes).',
          ExportSaveOutcome.canceled => 'Export canceled.',
          ExportSaveOutcome.failed => 'Export failed.',
        },
        variant: outcome == ExportSaveOutcome.saved
            ? UiToastVariant.success
            : UiToastVariant.info,
      );
    } finally {
      if (mounted) {
        setState(() => _exportingVideo = false);
      }
    }
  }

  Future<void> _exportVideo(
    DrawingPaperPayload payload,
    VideoExportFormat format,
  ) async {
    final recorder = ref
        .read(drawingStudioProviderFamily(widget.initialPayload).notifier)
        .timelapseRecorder;
    if (recorder.frameCount == 0 || _exportingVideo) return;

    final capability = _videoCapability;
    if (capability != null && !capability.supports(format)) {
      final fallbackMsg = capability.reason.isNotEmpty
          ? capability.reason
          : '${format.label} is unavailable here. Export GIF or Frame PNG instead.';
      showUiToast(context, fallbackMsg, variant: UiToastVariant.info);
      return;
    }

    final largest = math.max(payload.pixelWidth, payload.pixelHeight);
    final scale = largest > 1280.0 ? 1280.0 / largest : 1.0;
    final evenW = clampEvenDimension((payload.pixelWidth * scale).round());
    final evenH = clampEvenDimension((payload.pixelHeight * scale).round());
    final fps = (6 * _speed).round().clamp(1, 60);

    setState(() {
      _isPlaying = false;
      _exportingVideo = true;
      _exportCancelled = false;
      _exportProgress = 0.0;
      _exportStage = 'Preparing ${format.label}...';
    });

    try {
      final worker = _resolveVideoWorker();
      final result = await worker.exportVideo(
        VideoExportRequest(
          width: evenW,
          height: evenH,
          fps: fps,
          frameCount: recorder.frameCount,
          format: format,
          configuredFfmpegPath: _resolveConfiguredFfmpegPath(),
          isCancelled: () => _exportCancelled || !mounted,
          onProgress: (progress, stage) {
            if (!mounted) return;
            setState(() {
              _exportProgress = progress.clamp(0.0, 1.0);
              _exportStage = stage;
            });
          },
          renderFramePng: (frameIndex) => _renderFramePngBytes(
            payload,
            recorder,
            frameIndex,
            targetWidth: evenW,
            targetHeight: evenH,
            maxDimension: 1280.0,
          ),
        ),
      );
      if (!mounted) return;

      if (result.cancelled) {
        showUiToast(
          context,
          'Video export canceled.',
          variant: UiToastVariant.info,
        );
        return;
      }
      if (result.unavailable) {
        showUiToast(
          context,
          result.errorMessage ??
              'Video encoder unavailable — export GIF or Frame PNG instead.',
          variant: UiToastVariant.info,
        );
        return;
      }
      if (!result.isSuccess) {
        showUiToast(
          context,
          result.errorMessage ?? 'Video export failed.',
          variant: UiToastVariant.error,
        );
        return;
      }

      final fileName = 'drawing-timelapse.${result.extension}';
      final saver = widget.fileSaver ?? ExportFileSaver();
      final outcome = await saver.save(
        fileName: fileName,
        bytes: result.bytes!,
        mimeType: result.mimeType,
        dialogTitle: 'Export Time-lapse ${format.label}',
      );
      if (!mounted) return;
      showUiToast(
        context,
        switch (outcome) {
          ExportSaveOutcome.saved =>
            'Saved $fileName (${result.bytes!.length} bytes).',
          ExportSaveOutcome.canceled => 'Export canceled.',
          ExportSaveOutcome.failed => 'Export failed.',
        },
        variant: outcome == ExportSaveOutcome.saved
            ? UiToastVariant.success
            : UiToastVariant.info,
      );
    } finally {
      if (mounted) {
        setState(() => _exportingVideo = false);
      }
    }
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
    final compactHeight = height < 340;
    final clampedFrame = totalFrames > 0
        ? _currentFrame.clamp(0, totalFrames - 1)
        : 0;
    final activeFrame = totalFrames > 0 ? recorder.frames[clampedFrame] : null;
    if (activeFrame != null) {
      _ensurePersistedFrameDecoded(recorder, clampedFrame);
    }

    final capability = _videoCapability;
    final supportsMp4 = capability?.supports(VideoExportFormat.mp4) ?? false;
    final supportsWebm = capability?.supports(VideoExportFormat.webm) ?? false;
    final videoUnavailable =
        !_probingVideo && capability != null && !capability.isAvailable;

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
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: style.titleTextStyle,
                    ),
                  ),
                  if (totalFrames > 0 && !compactHeight)
                    UiButton(
                      key: const ValueKey('timelapse-export-png-btn'),
                      size: UiButtonSize.sm,
                      variant: UiButtonVariant.outline,
                      prefix: const Icon(
                        shadcn.LucideIcons.arrowDownToLine,
                        size: 14,
                      ),
                      onPressed: _exportingVideo
                          ? null
                          : () => _exportFramePng(state.payload),
                      child: const Text('Export Frame'),
                    ),
                  const SizedBox(width: AppSpacing.xs),
                  UiIconButton(
                    icon: shadcn.LucideIcons.x,
                    tooltip: 'Close time-lapse playback',
                    size: UiButtonSize.sm,
                    onPressed: () {
                      _exportCancelled = true;
                      Navigator.pop(context);
                    },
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
                              persistedImage:
                                  _persistedFrameImages[clampedFrame],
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
              const SizedBox(height: AppSpacing.xs),
              if (_exportingVideo)
                Row(
                  key: const ValueKey('timelapse-export-progress-row'),
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '$_exportStage (${(_exportProgress * 100).round()}%)',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.bodySmall(
                              context,
                              color: tokens.text,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.xxs),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(
                              AppRadius.control,
                            ),
                            child: LinearProgressIndicator(
                              value: _exportProgress > 0
                                  ? _exportProgress
                                  : null,
                              minHeight: 5,
                              backgroundColor: tokens.panelBorder,
                              valueColor: AlwaysStoppedAnimation<Color>(
                                tokens.accent,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    UiButton(
                      key: const ValueKey('timelapse-export-cancel-btn'),
                      size: UiButtonSize.sm,
                      variant: UiButtonVariant.outline,
                      onPressed: () {
                        setState(() {
                          _exportCancelled = true;
                          _exportStage = 'Canceling...';
                        });
                      },
                      child: const Text('Cancel'),
                    ),
                  ],
                )
              else if (activeFrame != null) ...[
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Frame ${clampedFrame + 1} / $totalFrames',
                        style:
                            AppTypography.mono(
                              context,
                              fontSize: AppTypography.metadataSize,
                              color: tokens.text,
                            ).copyWith(
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 140),
                        child: Text(
                          activeFrame.action,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.bodySmall(
                            context,
                            color: tokens.textMuted,
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      for (final s in _speedOptions)
                        Padding(
                          padding: const EdgeInsets.only(right: 2),
                          child: UiButton(
                            size: UiButtonSize.sm,
                            variant: _speed == s
                                ? UiButtonVariant.primary
                                : UiButtonVariant.ghost,
                            onPressed: () => setState(() => _speed = s),
                            child: Text('${s}x'),
                          ),
                        ),
                      const SizedBox(width: AppSpacing.xs),
                      Tooltip(
                        message: supportsMp4
                            ? 'Export time-lapse as MP4 (H.264)'
                            : (capability?.reason ??
                                  'MP4 unavailable — export GIF or Frame PNG instead.'),
                        child: UiButton(
                          key: const ValueKey('timelapse-export-mp4-btn'),
                          size: UiButtonSize.sm,
                          variant: supportsMp4
                              ? UiButtonVariant.primary
                              : UiButtonVariant.outline,
                          prefix: const Icon(shadcn.LucideIcons.film, size: 13),
                          onPressed: _probingVideo
                              ? null
                              : () => _exportVideo(
                                  state.payload,
                                  VideoExportFormat.mp4,
                                ),
                          child: const Text('MP4'),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      Tooltip(
                        message: supportsWebm
                            ? 'Export time-lapse as WebM (VP9)'
                            : (capability?.reason ??
                                  'WebM unavailable — export GIF or Frame PNG instead.'),
                        child: UiButton(
                          key: const ValueKey('timelapse-export-webm-btn'),
                          size: UiButtonSize.sm,
                          variant: supportsWebm
                              ? UiButtonVariant.secondary
                              : UiButtonVariant.outline,
                          onPressed: _probingVideo
                              ? null
                              : () => _exportVideo(
                                  state.payload,
                                  VideoExportFormat.webm,
                                ),
                          child: const Text('WebM'),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      UiButton(
                        key: const ValueKey('timelapse-export-gif-btn'),
                        size: UiButtonSize.sm,
                        variant: UiButtonVariant.outline,
                        onPressed: () => _exportGif(state.payload),
                        child: const Text('GIF'),
                      ),
                    ],
                  ),
                ),
                if (videoUnavailable && !compactHeight) ...[
                  const SizedBox(height: AppSpacing.xs),
                  Row(
                    key: const ValueKey('timelapse-video-fallback-hint'),
                    children: [
                      Icon(
                        shadcn.LucideIcons.info,
                        size: 13,
                        color: tokens.warning,
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      Expanded(
                        child: Text(
                          '${capability.reason} Use GIF or Export Frame PNG as fallback.',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.bodySmall(
                            context,
                            color: tokens.textMuted,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
              const SizedBox(height: AppSpacing.xs),
              Row(
                children: [
                  UiIconButton(
                    icon: _isPlaying
                        ? shadcn.LucideIcons.pause
                        : shadcn.LucideIcons.play,
                    tooltip: _isPlaying ? 'Pause playback' : 'Play playback',
                    variant: UiButtonVariant.ghost,
                    onPressed: totalFrames > 0 && !_exportingVideo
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
                      onChanged: totalFrames > 0 && !_exportingVideo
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
  final ui.Image? persistedImage;

  const _TimelapseFramePainter({
    required this.payload,
    required this.layers,
    this.persistedImage,
  });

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

    if (persistedImage != null) {
      paintImage(
        canvas: canvas,
        rect: paperRect,
        image: persistedImage!,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
      );
      canvas.restore();
      return;
    }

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
      old.layers != layers ||
      old.payload != payload ||
      old.persistedImage != persistedImage;
}
