import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/features/canvas/domain/motion_clip_exporter.dart';
import 'package:varian/features/canvas/domain/motion_timeline_engine.dart';
import 'package:varian/features/export/video_export_worker.dart';
import 'package:varian/features/settings/state/settings_controller.dart';

/// User-selected configuration returned by [MotionExportDialog].
@immutable
class MotionExportConfig {
  final MotionExportFormat format;
  final int fps;
  final MotionExportResolution resolution;
  final bool transparentBackground;

  const MotionExportConfig({
    this.format = MotionExportFormat.gif,
    this.fps = 15,
    this.resolution = MotionExportResolution.hd720,
    this.transparentBackground = false,
  });
}

/// Dialog for configuring and launching Motion Studio exports (MP4, WebM, GIF,
/// PNG ZIP, JSON).
class MotionExportDialog extends StatefulWidget {
  final MotionTimelineState timeline;
  final VideoExportCapability? videoCapability;
  final Future<VideoExportCapability> Function()? probeVideoCapability;

  const MotionExportDialog({
    super.key,
    required this.timeline,
    this.videoCapability,
    this.probeVideoCapability,
  });

  static Future<MotionExportConfig?> show(
    BuildContext context, {
    required MotionTimelineState timeline,
    VideoExportCapability? videoCapability,
    Future<VideoExportCapability> Function()? probeVideoCapability,
  }) => showUiDialog<MotionExportConfig>(
    context: context,
    builder: (_) => MotionExportDialog(
      timeline: timeline,
      videoCapability: videoCapability,
      probeVideoCapability: probeVideoCapability,
    ),
  );

  @override
  State<MotionExportDialog> createState() => _MotionExportDialogState();
}

class _MotionExportDialogState extends State<MotionExportDialog> {
  MotionExportFormat _format = MotionExportFormat.gif;
  int _fps = 15;
  MotionExportResolution _resolution = MotionExportResolution.hd720;
  bool _transparentBackground = false;

  VideoExportCapability? _videoCapability;
  bool _probingVideo = false;
  bool _didStartProbe = false;

  @override
  void initState() {
    super.initState();
    _videoCapability = widget.videoCapability;
  }

  @override
  void didUpdateWidget(covariant MotionExportDialog oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.videoCapability != oldWidget.videoCapability &&
        widget.videoCapability != null) {
      _videoCapability = widget.videoCapability;
      _probingVideo = false;
      _ensureSelectedFormatSupported();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_videoCapability == null && !_didStartProbe) {
      _didStartProbe = true;
      unawaited(_probeVideoAvailability());
    }
  }

  Future<void> _probeVideoAvailability() async {
    Future<VideoExportCapability>? probeFuture;
    if (widget.probeVideoCapability != null) {
      probeFuture = widget.probeVideoCapability!();
    } else {
      ProviderContainer? container;
      try {
        container = ProviderScope.containerOf(context, listen: false);
      } catch (_) {
        container = null;
      }
      if (container != null) {
        final worker = container.read(videoExportWorkerProvider);
        final configuredPath = container.read(
          configuredFfmpegExecutablePathProvider,
        );
        probeFuture = worker.probeCapability(
          configuredFfmpegPath: configuredPath,
        );
      } else {
        if (!mounted) return;
        setState(() {
          _videoCapability = const VideoExportCapability(
            supportedFormats: <VideoExportFormat>{},
            reason:
                'Video encoder unavailable in this environment — export GIF or PNG ZIP instead.',
            recommendedFallback: 'gif',
          );
          _probingVideo = false;
          _ensureSelectedFormatSupported();
        });
        return;
      }
    }

    if (!mounted) return;
    setState(() => _probingVideo = true);
    try {
      final capability = await probeFuture;
      if (!mounted) return;
      setState(() {
        _videoCapability = capability;
        _probingVideo = false;
        _ensureSelectedFormatSupported();
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _videoCapability = VideoExportCapability(
          supportedFormats: const <VideoExportFormat>{},
          reason:
              'Could not probe video encoder ($error). Export GIF or PNG ZIP instead.',
          recommendedFallback: 'gif',
        );
        _probingVideo = false;
        _ensureSelectedFormatSupported();
      });
    }
  }

  void _ensureSelectedFormatSupported() {
    if (!_isFormatSupported(_format)) {
      _format = MotionExportFormat.gif;
    }
  }

  bool _isFormatSupported(MotionExportFormat format) {
    final videoFormat = format.videoFormat;
    if (videoFormat == null) return true;
    if (_probingVideo) return false;
    return _videoCapability?.supports(videoFormat) ?? false;
  }

  String _disabledFormatTooltip(MotionExportFormat format) {
    if (_probingVideo) {
      return 'Checking video encoder availability…';
    }
    final capability = _videoCapability;
    if (capability == null) {
      return '${format.label} is unavailable. Export GIF or PNG ZIP instead.';
    }
    if (format == MotionExportFormat.mp4 &&
        capability.supports(VideoExportFormat.webm)) {
      return 'MP4 is unavailable in this environment. Use WebM, GIF, or PNG ZIP instead.';
    }
    if (format == MotionExportFormat.webm &&
        capability.supports(VideoExportFormat.mp4)) {
      return 'WebM is unavailable in this environment. Use MP4, GIF, or PNG ZIP instead.';
    }
    return capability.reason;
  }

  String _formatShortLabel(MotionExportFormat format) => switch (format) {
    MotionExportFormat.mp4 => 'MP4',
    MotionExportFormat.webm => 'WebM',
    MotionExportFormat.gif => 'GIF',
    MotionExportFormat.pngSequenceZip => 'PNG ZIP',
    MotionExportFormat.lottieJson => 'Lottie',
    MotionExportFormat.jsonSpec => 'JSON',
  };

  ({String label, UiBadgeVariant variant})? _videoStatusBadge() {
    if (_probingVideo) {
      return (label: 'Checking video…', variant: UiBadgeVariant.info);
    }
    final capability = _videoCapability;
    if (capability == null) return null;
    final hasMp4 = capability.supports(VideoExportFormat.mp4);
    final hasWebm = capability.supports(VideoExportFormat.webm);
    if (hasMp4 && hasWebm) {
      return (label: 'MP4 & WebM ready', variant: UiBadgeVariant.success);
    }
    if (hasWebm) {
      return (
        label: 'WebM ready · MP4 unavailable',
        variant: UiBadgeVariant.warning,
      );
    }
    if (hasMp4) {
      return (
        label: 'MP4 ready · WebM unavailable',
        variant: UiBadgeVariant.warning,
      );
    }
    return (label: 'Video unavailable', variant: UiBadgeVariant.warning);
  }

  String _fallbackHintText(VideoExportCapability capability) {
    final hasMp4 = capability.supports(VideoExportFormat.mp4);
    final hasWebm = capability.supports(VideoExportFormat.webm);
    final baseReason = capability.reason.trim();
    final mentionsFallback =
        baseReason.toLowerCase().contains('gif') &&
        baseReason.toLowerCase().contains('png');
    if (mentionsFallback) {
      return baseReason;
    }
    if (!hasMp4 && hasWebm) {
      return baseReason.isEmpty
          ? 'MP4 is unavailable in this browser. Export WebM, GIF, or PNG ZIP instead.'
          : '$baseReason MP4 is unavailable here — export WebM, GIF, or PNG ZIP instead.';
    }
    if (hasMp4 && !hasWebm) {
      return baseReason.isEmpty
          ? 'WebM is unavailable in this environment. Export MP4, GIF, or PNG ZIP instead.'
          : '$baseReason WebM is unavailable here — export MP4, GIF, or PNG ZIP instead.';
    }
    return baseReason.isEmpty
        ? 'Video export is unavailable. Export GIF or PNG ZIP instead.'
        : '$baseReason Export GIF or PNG ZIP instead.';
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final maxFrames = switch (_format) {
      MotionExportFormat.mp4 || MotionExportFormat.webm => 360,
      MotionExportFormat.pngSequenceZip => 180,
      MotionExportFormat.gif ||
      MotionExportFormat.lottieJson ||
      MotionExportFormat.jsonSpec => 120,
    };
    final estimatedFrames = MotionClipExporter.computeSampleTimestamps(
      durationSeconds: widget.timeline.durationSeconds,
      fps: _fps,
      maxFrames: maxFrames,
    ).length;
    final capability = _videoCapability;
    final statusBadge = _videoStatusBadge();
    final hasMissingVideoFormat =
        !_probingVideo &&
        capability != null &&
        (!capability.supports(VideoExportFormat.mp4) ||
            !capability.supports(VideoExportFormat.webm));
    final canConfirm = _isFormatSupported(_format);

    return UiDialog(
      semanticsLabel: 'Export Motion',
      constraints: const BoxConstraints(maxWidth: 460),
      builder: (dialogContext, style) => Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Export Motion', style: style.titleTextStyle),
            const SizedBox(height: AppSpacing.xxs),
            Text(
              '${widget.timeline.durationSeconds.toStringAsFixed(1)}s timeline · ${widget.timeline.tracks.length} animated layer(s)',
              style: AppTypography.bodySmall(
                dialogContext,
                color: tokens.textMuted,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Row(
              children: [
                const Expanded(child: UiSectionHeader(title: 'FORMAT')),
                if (statusBadge != null)
                  UiBadge(
                    statusBadge.label,
                    key: const ValueKey('motion-export-video-status-badge'),
                    variant: statusBadge.variant,
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              children: [
                for (final fmt in MotionExportFormat.values)
                  _buildFormatChip(fmt),
              ],
            ),
            if (hasMissingVideoFormat) ...[
              const SizedBox(height: AppSpacing.md),
              Container(
                key: const ValueKey('motion-export-video-fallback-hint'),
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: tokens.panelElevated,
                  borderRadius: BorderRadius.circular(AppRadius.control),
                  border: Border.all(
                    color: tokens.warning.withValues(alpha: 0.45),
                    width: AppBorder.thin,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: AppSpacing.xxs),
                          child: Icon(
                            LucideIcons.circleAlert,
                            size: AppIconSize.compact,
                            color: tokens.warning,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Text(
                            _fallbackHintText(capability),
                            style: AppTypography.bodySmall(
                              dialogContext,
                              color: tokens.text,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Wrap(
                      spacing: AppSpacing.xs,
                      runSpacing: AppSpacing.xs,
                      children: [
                        if (capability.supports(VideoExportFormat.webm))
                          UiButton(
                            key: const ValueKey('motion-export-fallback-webm'),
                            variant: _format == MotionExportFormat.webm
                                ? UiButtonVariant.secondary
                                : UiButtonVariant.outline,
                            size: UiButtonSize.xs,
                            onPressed: () => setState(
                              () => _format = MotionExportFormat.webm,
                            ),
                            child: const Text('Use WebM'),
                          ),
                        UiButton(
                          key: const ValueKey('motion-export-fallback-gif'),
                          variant: _format == MotionExportFormat.gif
                              ? UiButtonVariant.secondary
                              : UiButtonVariant.outline,
                          size: UiButtonSize.xs,
                          onPressed: () =>
                              setState(() => _format = MotionExportFormat.gif),
                          child: const Text('Use GIF'),
                        ),
                        UiButton(
                          key: const ValueKey(
                            'motion-export-fallback-pngSequenceZip',
                          ),
                          variant: _format == MotionExportFormat.pngSequenceZip
                              ? UiButtonVariant.secondary
                              : UiButtonVariant.outline,
                          size: UiButtonSize.xs,
                          onPressed: () => setState(
                            () => _format = MotionExportFormat.pngSequenceZip,
                          ),
                          child: const Text('Use PNG ZIP'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
            if (_format != MotionExportFormat.jsonSpec &&
                _format != MotionExportFormat.lottieJson) ...[
              const SizedBox(height: AppSpacing.lg),
              Divider(height: 1, color: tokens.panelBorder),
              const SizedBox(height: AppSpacing.lg),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const UiSectionHeader(title: 'FRAME RATE'),
                        const SizedBox(height: AppSpacing.xs),
                        UiSelect<int>(
                          value: _fps,
                          items: const {
                            '12 FPS': 12,
                            '15 FPS': 15,
                            '24 FPS': 24,
                            '30 FPS': 30,
                          },
                          onChanged: (value) {
                            if (value != null) setState(() => _fps = value);
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const UiSectionHeader(title: 'RESOLUTION'),
                        const SizedBox(height: AppSpacing.xs),
                        UiSelect<MotionExportResolution>(
                          value: _resolution,
                          items: {
                            for (final res in MotionExportResolution.values)
                              res.label: res,
                          },
                          onChanged: (value) {
                            if (value != null) {
                              setState(() => _resolution = value);
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (_format == MotionExportFormat.pngSequenceZip) ...[
                const SizedBox(height: AppSpacing.md),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Transparent background',
                        style: Theme.of(
                          dialogContext,
                        ).textTheme.labelMedium?.copyWith(color: tokens.text),
                      ),
                    ),
                    UiSwitch(
                      value: _transparentBackground,
                      semanticsLabel: 'Transparent background',
                      onChange: (value) =>
                          setState(() => _transparentBackground = value),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: AppSpacing.md),
              Text(
                'Renders $estimatedFrames frames at $_fps FPS (${_resolution.maxWidth}x${_resolution.maxHeight} max).',
                style: AppTypography.bodySmall(
                  dialogContext,
                  color: tokens.textMuted,
                ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
              ),
            ] else ...[
              const SizedBox(height: AppSpacing.md),
              Text(
                _format == MotionExportFormat.lottieJson
                    ? 'Exports a Bodymovin v5.7+ Lottie JSON animation with shapes, vector paths, trim paths, parenting, and bezier keyframe curves.'
                    : 'Exports all tracks, keyframes, easing curves, and clip in/out timing as portable JSON.',
                style: AppTypography.bodySmall(
                  dialogContext,
                  color: tokens.textMuted,
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.xl),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                UiButton(
                  variant: UiButtonVariant.ghost,
                  size: UiButtonSize.sm,
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('Cancel'),
                ),
                const SizedBox(width: AppSpacing.sm),
                UiButton(
                  key: const ValueKey('motion-export-confirm'),
                  variant: UiButtonVariant.primary,
                  size: UiButtonSize.sm,
                  prefix: const Icon(
                    LucideIcons.download,
                    size: AppIconSize.compact,
                  ),
                  onPressed: canConfirm
                      ? () => Navigator.of(dialogContext).pop(
                          MotionExportConfig(
                            format: _format,
                            fps: _fps,
                            resolution: _resolution,
                            transparentBackground: _transparentBackground,
                          ),
                        )
                      : null,
                  child: Text('Export ${_format.extension.toUpperCase()}'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFormatChip(MotionExportFormat fmt) {
    final supported = _isFormatSupported(fmt);
    final button = UiButton(
      key: ValueKey('motion-export-format-${fmt.name}'),
      variant: _format == fmt
          ? UiButtonVariant.primary
          : UiButtonVariant.outline,
      size: UiButtonSize.sm,
      onPressed: supported ? () => setState(() => _format = fmt) : null,
      child: Text(_formatShortLabel(fmt), maxLines: 1),
    );
    if (supported) {
      return button;
    }
    return Tooltip(
      key: ValueKey('motion-export-format-tooltip-${fmt.name}'),
      message: _disabledFormatTooltip(fmt),
      child: button,
    );
  }
}
