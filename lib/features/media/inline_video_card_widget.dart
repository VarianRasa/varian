import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/media_timeline.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/media/data/transient_media_source_resolver.dart';
import 'package:varian/features/media/data/transient_media_source_types.dart';
import 'package:varian/features/media/domain/media_color_filter_builder.dart';
import 'package:varian/features/media/video_web_style_sync.dart';
import 'package:varian/features/video_card/data/video_source_policy.dart';
import 'transient_video_bytes_source.dart';
import 'package:video_player/video_player.dart' as vp;
import 'video_file_source.dart';

class InlineVideoCardWidget extends StatefulWidget {
  final String sourcePath;
  final String? networkUrl;
  final String? storagePath;
  final String? artifactReference;
  final TransientMediaSourceResolver? sourceResolver;
  final VoidCallback? onOpenPlayer;
  final VoidCallback? onPickVideo;
  final VoidCallback? onDownload;
  final String? caption;
  final String? posterPath;
  final MediaTimeline? timeline;
  final ValueChanged<Offset>? onSecondaryTap;
  final ValueChanged<Offset>? onDragDelta;
  final bool loop;
  final ValueChanged<bool>? onLoopChanged;
  final bool selected;
  final double? externalPlayheadSeconds;
  final bool? externalPlaying;
  final String fit;
  final double cornerRadius;
  final bool frameless;
  final Color? borderColor;
  final double borderWidth;
  final bool hasShadow;
  final Color shadowColor;
  final double shadowBlur;
  final double shadowOffsetX;
  final double shadowOffsetY;
  final bool flipHorizontal;
  final bool flipVertical;
  final CanvasColorGrading grading;

  const InlineVideoCardWidget({
    super.key,
    required this.sourcePath,
    this.networkUrl,
    this.storagePath,
    this.artifactReference,
    this.sourceResolver,
    this.onOpenPlayer,
    this.onPickVideo,
    this.onDownload,
    this.caption,
    this.posterPath,
    this.timeline,
    this.onSecondaryTap,
    this.onDragDelta,
    this.loop = true,
    this.onLoopChanged,
    this.selected = false,
    this.externalPlayheadSeconds,
    this.externalPlaying,
    this.fit = 'cover',
    this.cornerRadius = 14.0,
    this.frameless = false,
    this.borderColor,
    this.borderWidth = 0.0,
    this.hasShadow = false,
    this.shadowColor = const Color(0x66000000),
    this.shadowBlur = 12.0,
    this.shadowOffsetX = 0.0,
    this.shadowOffsetY = 4.0,
    this.flipHorizontal = false,
    this.flipVertical = false,
    this.grading = CanvasColorGrading.identity,
  });

  @override
  State<InlineVideoCardWidget> createState() => _InlineVideoCardWidgetState();
}

class _InlineVideoCardWidgetState extends State<InlineVideoCardWidget> {
  vp.VideoPlayerController? _controller;
  Player? _player;
  VideoController? _videoController;
  StreamSubscription<Duration>? _positionSubscription;
  StreamSubscription<bool>? _playingSubscription;
  StreamSubscription<Duration>? _durationSubscription;
  StreamSubscription<double>? _volumeSubscription;
  bool _winPlaying = false;
  Duration _winPosition = Duration.zero;
  Duration _winDuration = Duration.zero;
  double _winVolume = 100.0;
  String? _error;
  TransientMediaSource? _resolvedSource;
  TransientVideoByteSource? _byteSource;
  int _initializationGeneration = 0;
  int _timelineGeneration = 0;
  bool _ready = false;
  bool _trimEnded = false;
  late bool _isLooping;
  bool _hovered = false;
  bool _controlsHidden = false;

  @override
  void initState() {
    super.initState();
    _isLooping = widget.loop;
    _initialize();
  }

  Future<void> _initialize() async {
    final generation = ++_initializationGeneration;
    _timelineGeneration++;
    final previousSource = _resolvedSource;
    _resolvedSource = null;
    final previousByteSource = _byteSource;
    _byteSource = null;
    final previousController = _controller;
    _controller = null;
    previousController?.removeListener(_handleVideoTick);
    final previousPlayer = _player;
    _player = null;
    final previousSubscription = _positionSubscription;
    _positionSubscription = null;
    final previousPlayingSubscription = _playingSubscription;
    _playingSubscription = null;
    final previousDurationSubscription = _durationSubscription;
    _durationSubscription = null;
    final previousVolumeSubscription = _volumeSubscription;
    _volumeSubscription = null;
    _videoController = null;
    if (mounted) {
      setState(() {
        _ready = false;
        _error = null;
        _trimEnded = false;
        _winPlaying = false;
        _winPosition = Duration.zero;
        _winDuration = Duration.zero;
        _winVolume = 100.0;
      });
    }

    await _disposeRuntime(
      controller: previousController,
      player: previousPlayer,
      positionSubscription: previousSubscription,
      playingSubscription: previousPlayingSubscription,
      durationSubscription: previousDurationSubscription,
      volumeSubscription: previousVolumeSubscription,
      source: previousSource,
      byteSource: previousByteSource,
    );
    if (!mounted || generation != _initializationGeneration) return;

    TransientMediaSource? resolved;
    TransientVideoByteSource? materializedByteSource;
    Player? createdPlayer;
    VideoController? createdVideoController;
    vp.VideoPlayerController? createdController;
    try {
      resolved = widget.sourceResolver == null
          ? null
          : await widget.sourceResolver!.resolveVideo(
              VideoPayload(
                storagePath: widget.storagePath,
                videoPath: widget.sourcePath,
                videoUrl: widget.networkUrl,
                videoArtifactReference: widget.artifactReference,
                title: widget.caption ?? 'Video',
                caption: widget.caption,
                mediaTimeline: widget.timeline,
              ),
            );
      if (!mounted || generation != _initializationGeneration) {
        await resolved?.dispose();
        return;
      }
      var resolvedPath =
          resolved?.path ??
          (widget.sourceResolver == null
              ? safeTransientMediaSource(widget.sourcePath)
              : null);
      var resolvedUrl =
          resolved?.uri?.toString() ??
          (widget.sourceResolver == null
              ? safeTransientMediaSource(widget.networkUrl)
              : null);
      final resolvedBytes = await resolved?.readBytes();
      if (resolvedBytes != null && resolvedBytes.isNotEmpty) {
        materializedByteSource = await materializeTransientVideoBytes(
          resolvedBytes,
          mimeType:
              resolved?.mimeType ??
              transientVideoMimeType(
                widget.sourcePath.isNotEmpty
                    ? widget.sourcePath
                    : widget.storagePath,
              ),
        );
        if (!mounted || generation != _initializationGeneration) {
          await materializedByteSource?.dispose();
          await resolved?.dispose();
          return;
        }
        final materialized = materializedByteSource?.source;
        if (materialized != null && materialized.isNotEmpty) {
          if (transientVideoSourceIsUrl(materialized)) {
            resolvedUrl = materialized;
            resolvedPath = null;
          } else {
            resolvedPath = materialized;
            resolvedUrl = null;
          }
        }
      }
      final validation = VideoSourcePolicy.validate(
        path: resolvedPath,
        url: resolvedUrl,
      );
      if (!validation.isValid) {
        await _disposeRuntime(
          source: resolved,
          byteSource: materializedByteSource,
        );
        if (mounted && generation == _initializationGeneration) {
          setState(() => _error = validation.error);
        }
        return;
      }
      final source = resolvedUrl ?? resolvedPath;
      if (source == null || source.trim().isEmpty) {
        throw StateError('Video source is missing.');
      }
      if (isWindowsVideoPlayback) {
        if (!validation.isNetwork && await isNativeVideoFileMissing(source)) {
          throw StateError('Video file is missing or empty.');
        }
        final player = Player();
        final videoController = VideoController(
          player,
          configuration: const VideoControllerConfiguration(
            enableHardwareAcceleration: false,
          ),
        );
        createdPlayer = player;
        createdVideoController = videoController;
        await player.open(Media(source), play: false);
        await player.setPlaylistMode(
          _isLooping ? PlaylistMode.single : PlaylistMode.none,
        );
        await _applyWindowsTimelineSettings(
          player,
          isCurrent: () => mounted && generation == _initializationGeneration,
        );
        if (!mounted || generation != _initializationGeneration) {
          await _disposeRuntime(
            player: createdPlayer,
            source: resolved,
            byteSource: materializedByteSource,
          );
          return;
        }
      } else {
        final controller = validation.isNetwork || kIsWeb
            ? vp.VideoPlayerController.networkUrl(Uri.parse(source))
            : createNativeVideoController(source);
        createdController = controller;
        await controller.initialize();
        if (!mounted || generation != _initializationGeneration) {
          await _disposeRuntime(
            controller: controller,
            source: resolved,
            byteSource: materializedByteSource,
          );
          return;
        }
        await controller.setLooping(_isLooping);
        await _applyVideoTimelineSettings(
          controller,
          isCurrent: () => mounted && generation == _initializationGeneration,
        );
        if (!mounted || generation != _initializationGeneration) {
          await _disposeRuntime(
            controller: controller,
            source: resolved,
            byteSource: materializedByteSource,
          );
          return;
        }
      }
      if (!mounted || generation != _initializationGeneration) {
        await _disposeRuntime(
          controller: createdController,
          player: createdPlayer,
          source: resolved,
          byteSource: materializedByteSource,
        );
        return;
      }
      _resolvedSource = resolved;
      _byteSource = materializedByteSource;
      _player = createdPlayer;
      _videoController = createdVideoController;
      _controller = createdController;
      if (createdPlayer != null) {
        _winPlaying = createdPlayer.state.playing;
        _winPosition = createdPlayer.state.position;
        _winDuration = createdPlayer.state.duration;
        _winVolume = createdPlayer.state.volume.clamp(0.0, 100.0);
        _positionSubscription = createdPlayer.stream.position.listen((pos) {
          _enforceTrim(pos);
          if (mounted && _winPosition != pos) {
            setState(() => _winPosition = pos);
          }
        });
        _playingSubscription = createdPlayer.stream.playing.listen((playing) {
          if (mounted && _winPlaying != playing) {
            setState(() => _winPlaying = playing);
          }
        });
        _durationSubscription = createdPlayer.stream.duration.listen((dur) {
          if (mounted && _winDuration != dur) {
            setState(() => _winDuration = dur);
          }
        });
        _volumeSubscription = createdPlayer.stream.volume.listen((vol) {
          final clamped = vol.clamp(0.0, 100.0);
          if (mounted && _winVolume != clamped) {
            setState(() => _winVolume = clamped);
          }
        });
      }
      createdController?.addListener(_handleVideoTick);
      setState(() => _ready = true);
      unawaited(_syncExternalPlayback(forceSeek: true));
    } catch (_) {
      await _disposeRuntime(
        controller: createdController,
        player: createdPlayer,
        source: resolved,
        byteSource: materializedByteSource,
      );
      if (mounted && generation == _initializationGeneration) {
        setState(() => _error = 'Video preview could not be loaded.');
      }
    }
  }

  Future<void> _disposeRuntime({
    vp.VideoPlayerController? controller,
    Player? player,
    StreamSubscription<Duration>? positionSubscription,
    StreamSubscription<bool>? playingSubscription,
    StreamSubscription<Duration>? durationSubscription,
    StreamSubscription<double>? volumeSubscription,
    TransientMediaSource? source,
    TransientVideoByteSource? byteSource,
  }) async {
    controller?.removeListener(_handleVideoTick);
    await positionSubscription?.cancel();
    await playingSubscription?.cancel();
    await durationSubscription?.cancel();
    await volumeSubscription?.cancel();
    await controller?.dispose();
    await player?.dispose();
    await source?.dispose();
    await byteSource?.dispose();
  }

  Widget _buildPlayerControls(vp.VideoPlayerController controller) =>
      ValueListenableBuilder<vp.VideoPlayerValue>(
        valueListenable: controller,
        builder: (context, value, _) => InlineVideoControlsBar(
          playing: value.isPlaying,
          onPlayPause: () =>
              value.isPlaying ? controller.pause() : controller.play(),
          position: value.position,
          duration: value.duration,
          onSeek: controller.seekTo,
          volume: value.volume * 100,
          onVolumeChanged: (volume) => controller.setVolume(volume / 100),
          isLooping: _isLooping,
          onToggleLoop: _toggleLoop,
          onDownload: widget.onDownload,
          onOpenPlayer: widget.onOpenPlayer,
          onHideControls: () => setState(() => _controlsHidden = true),
        ),
      );

  Widget _buildCompactWindowsControls(BuildContext context) {
    final player = _player!;
    return InlineVideoControlsBar(
      playing: _winPlaying,
      onPlayPause: () {
        final nextPlaying = !_winPlaying;
        setState(() => _winPlaying = nextPlaying);
        unawaited(nextPlaying ? player.play() : player.pause());
      },
      position: _winPosition,
      duration: _winDuration,
      onSeek: (target) {
        setState(() => _winPosition = target);
        unawaited(player.seek(target));
      },
      volume: _winVolume,
      onVolumeChanged: (nextVolume) {
        final clamped = nextVolume.clamp(0.0, 100.0);
        setState(() => _winVolume = clamped);
        unawaited(player.setVolume(clamped));
      },
      isLooping: _isLooping,
      onToggleLoop: _toggleLoop,
      onDownload: widget.onDownload,
      onOpenPlayer: widget.onOpenPlayer,
      onHideControls: () => setState(() => _controlsHidden = true),
    );
  }

  Future<void> _toggleLoop() async {
    final next = !_isLooping;
    setState(() => _isLooping = next);
    if (_player != null) {
      await _player!.setPlaylistMode(
        next ? PlaylistMode.single : PlaylistMode.none,
      );
    }
    if (_controller != null) {
      await _controller!.setLooping(next);
    }
    widget.onLoopChanged?.call(next);
  }

  @override
  void didUpdateWidget(covariant InlineVideoCardWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.loop != widget.loop && widget.loop != _isLooping) {
      _isLooping = widget.loop;
      if (_player != null) {
        unawaited(
          _player!.setPlaylistMode(
            _isLooping ? PlaylistMode.single : PlaylistMode.none,
          ),
        );
      }
      if (_controller != null) {
        unawaited(_controller!.setLooping(_isLooping));
      }
    }
    if (oldWidget.sourcePath != widget.sourcePath ||
        oldWidget.networkUrl != widget.networkUrl ||
        oldWidget.storagePath != widget.storagePath ||
        oldWidget.artifactReference != widget.artifactReference ||
        oldWidget.sourceResolver != widget.sourceResolver) {
      _initialize();
    } else if (oldWidget.timeline != widget.timeline) {
      final generation = _initializationGeneration;
      final timelineGeneration = ++_timelineGeneration;
      final player = _player;
      final controller = _controller;
      final timeline = widget.timeline;
      if (player != null) {
        unawaited(
          _applyWindowsTimelineSettings(
            player,
            timeline: timeline,
            isCurrent: () =>
                mounted &&
                generation == _initializationGeneration &&
                timelineGeneration == _timelineGeneration &&
                identical(player, _player),
          ),
        );
      }
      if (controller != null) {
        unawaited(
          _applyVideoTimelineSettings(
            controller,
            timeline: timeline,
            isCurrent: () =>
                mounted &&
                generation == _initializationGeneration &&
                timelineGeneration == _timelineGeneration &&
                identical(controller, _controller),
          ),
        );
      }
    }
    if (oldWidget.externalPlayheadSeconds != widget.externalPlayheadSeconds ||
        oldWidget.externalPlaying != widget.externalPlaying) {
      unawaited(_syncExternalPlayback());
    }
  }

  Future<void> _syncExternalPlayback({bool forceSeek = false}) async {
    if (!_ready || _error != null) return;
    final extPlayhead = widget.externalPlayheadSeconds;
    final extPlaying = widget.externalPlaying;
    if (extPlayhead == null && extPlaying == null) return;

    final trimStartMs = widget.timeline?.trimStartMs ?? 0;
    final trimEndMs = widget.timeline?.trimEndMs ?? 0;
    final driftThresholdMs = extPlaying == true ? 120 : 30;

    Duration clampTarget(int rawMs, Duration totalDuration) {
      final totalMs = totalDuration.inMilliseconds;
      final upperMs = trimEndMs > 0
          ? (totalMs > 0 && trimEndMs > totalMs ? totalMs : trimEndMs)
          : totalMs;
      if (upperMs > 0) {
        return Duration(milliseconds: rawMs.clamp(0, upperMs));
      }
      return Duration(milliseconds: rawMs < 0 ? 0 : rawMs);
    }

    try {
      final player = _player;
      if (player != null) {
        if (extPlayhead != null && extPlayhead.isFinite) {
          final rawMs = (extPlayhead * 1000).round() + trimStartMs;
          final target = clampTarget(rawMs, _winDuration);
          if (forceSeek ||
              (_winPosition.inMilliseconds - target.inMilliseconds).abs() >
                  driftThresholdMs) {
            await player.seek(target);
          }
        }
        if (extPlaying != null) {
          if (extPlaying && !_winPlaying) {
            await player.play();
          } else if (!extPlaying && _winPlaying) {
            await player.pause();
          }
        }
        return;
      }

      final controller = _controller;
      if (controller != null && controller.value.isInitialized) {
        if (extPlayhead != null && extPlayhead.isFinite) {
          final rawMs = (extPlayhead * 1000).round() + trimStartMs;
          final target = clampTarget(rawMs, controller.value.duration);
          if (forceSeek ||
              (controller.value.position.inMilliseconds - target.inMilliseconds)
                      .abs() >
                  driftThresholdMs) {
            await controller.seekTo(target);
          }
        }
        if (extPlaying != null) {
          if (extPlaying && !controller.value.isPlaying) {
            await controller.play();
          } else if (!extPlaying && controller.value.isPlaying) {
            await controller.pause();
          }
        }
      }
    } catch (_) {
      // Ignore transient platform video sync errors when disposing or switching sources.
    }
  }

  @override
  void dispose() {
    _initializationGeneration++;
    unawaited(
      _disposeRuntime(
        controller: _controller,
        player: _player,
        positionSubscription: _positionSubscription,
        playingSubscription: _playingSubscription,
        durationSubscription: _durationSubscription,
        volumeSubscription: _volumeSubscription,
        source: _resolvedSource,
        byteSource: _byteSource,
      ),
    );
    super.dispose();
  }

  Future<void> _applyVideoTimelineSettings(
    vp.VideoPlayerController controller, {
    MediaTimeline? timeline,
    bool Function()? isCurrent,
  }) async {
    timeline ??= widget.timeline;
    if (isCurrent?.call() == false) return;
    await controller.setPlaybackSpeed(
      (timeline?.playbackSpeed ?? 1.0).clamp(0.25, 4.0).toDouble(),
    );
    if (isCurrent?.call() == false) return;
    await controller.setVolume(
      timeline?.muted == true
          ? 0
          : (timeline?.volume ?? 1.0).clamp(0.0, 1.0).toDouble(),
    );
    final startMs = timeline?.trimStartMs ?? 0;
    if (startMs > 0) {
      if (isCurrent?.call() == false) return;
      await controller.seekTo(Duration(milliseconds: startMs));
    }
  }

  Future<void> _applyWindowsTimelineSettings(
    Player player, {
    MediaTimeline? timeline,
    bool Function()? isCurrent,
  }) async {
    timeline ??= widget.timeline;
    if (isCurrent?.call() == false) return;
    await player.setRate(
      (timeline?.playbackSpeed ?? 1.0).clamp(0.25, 4.0).toDouble(),
    );
    if (isCurrent?.call() == false) return;
    await player.setVolume(
      timeline?.muted == true
          ? 0
          : ((timeline?.volume ?? 1.0) * 100).clamp(0.0, 100.0).toDouble(),
    );
    final startMs = timeline?.trimStartMs ?? 0;
    if (startMs > 0) {
      if (isCurrent?.call() == false) return;
      await player.seek(Duration(milliseconds: startMs));
    }
  }

  void _handleVideoTick() {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    _enforceTrim(controller.value.position);
  }

  void _enforceTrim(Duration position) {
    final endMs = widget.timeline?.trimEndMs ?? 0;
    if (endMs <= 0 || position.inMilliseconds < endMs) {
      _trimEnded = false;
      return;
    }
    if (_trimEnded) return;
    _trimEnded = true;
    final startMs = widget.timeline?.trimStartMs ?? 0;
    if (_isLooping) {
      _trimEnded = false;
      if (_player != null) {
        unawaited(_player!.seek(Duration(milliseconds: startMs)));
        unawaited(_player!.play());
      } else if (_controller != null) {
        unawaited(_controller!.seekTo(Duration(milliseconds: startMs)));
        unawaited(_controller!.play());
      }
      return;
    }
    if (_player != null) {
      unawaited(_player!.pause());
      unawaited(_player!.seek(Duration(milliseconds: startMs)));
    } else if (_controller != null) {
      unawaited(_controller!.pause());
      unawaited(_controller!.seekTo(Duration(milliseconds: startMs)));
    }
  }

  BoxFit _boxFitForVideo() => switch (widget.fit) {
    'contain' => BoxFit.contain,
    'fill' => BoxFit.fill,
    _ => BoxFit.cover,
  };

  void _syncWebVideoStyles() {
    if (!kIsWeb) return;
    final src = _controller?.dataSource;
    if (src == null || src.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      syncWebVideoElementStyle(
        sourceUrl: src,
        cssFilter: MediaColorFilterBuilder.buildCssFilter(widget.grading),
        objectFit: widget.fit,
        flipHorizontal: widget.flipHorizontal,
        flipVertical: widget.flipVertical,
        borderRadius: widget.cornerRadius,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final showControls = widget.selected || _hovered;
    _syncWebVideoStyles();

    Widget videoSurface = _ready && _videoController != null
        ? Video(
            controller: _videoController!,
            fit: _boxFitForVideo(),
            controls: (_) => const SizedBox.shrink(),
          )
        : _ready && _controller != null
        ? FittedBox(
            fit: _boxFitForVideo(),
            clipBehavior: Clip.hardEdge,
            child: SizedBox(
              width: _controller!.value.size.width,
              height: _controller!.value.size.height,
              child: vp.VideoPlayer(_controller!),
            ),
          )
        : _error != null
        ? Center(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.sm),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (widget.onPickVideo != null) ...[
                      Icon(
                        LucideIcons.video,
                        size: 20,
                        color: tokens.textMuted,
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      UiButton(
                        key: const ValueKey('video-card-choose-file'),
                        variant: UiButtonVariant.outline,
                        size: UiButtonSize.sm,
                        prefix: const Icon(LucideIcons.folderOpen, size: 13),
                        onPressed: widget.onPickVideo,
                        child: const Text('Choose Video File'),
                      ),
                    ] else
                      Text(
                        _error!,
                        textAlign: TextAlign.center,
                        style: Theme.of(
                          context,
                        ).textTheme.labelSmall!.copyWith(color: tokens.danger),
                      ),
                  ],
                ),
              ),
            ),
          )
        : const Center(
            child: UiProgressIndicator(semanticsLabel: 'Loading video'),
          );

    if (!kIsWeb) {
      if (widget.flipHorizontal || widget.flipVertical) {
        videoSurface = Transform.scale(
          scaleX: widget.flipHorizontal ? -1.0 : 1.0,
          scaleY: widget.flipVertical ? -1.0 : 1.0,
          child: videoSurface,
        );
      }
      final filter = MediaColorFilterBuilder.buildImageFilter(widget.grading);
      if (filter != null) {
        videoSurface = ImageFiltered(imageFilter: filter, child: videoSurface);
      }
    }

    final radius = BorderRadius.circular(widget.cornerRadius);

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: widget.frameless ? Colors.transparent : tokens.videoBackground,
          borderRadius: radius,
          border: widget.borderWidth > 0
              ? Border.all(
                  color: widget.borderColor ?? tokens.panelBorder,
                  width: widget.borderWidth,
                )
              : null,
          boxShadow: widget.hasShadow
              ? [
                  BoxShadow(
                    color: widget.shadowColor,
                    blurRadius: widget.shadowBlur,
                    offset: Offset(widget.shadowOffsetX, widget.shadowOffsetY),
                  ),
                ]
              : null,
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onDoubleTap: _error != null
                      ? null
                      : (widget.onPickVideo ?? widget.onOpenPlayer),
                  onPanUpdate: (details) =>
                      widget.onDragDelta?.call(details.delta),
                  onSecondaryTapUp: widget.onSecondaryTap == null
                      ? null
                      : (details) =>
                            widget.onSecondaryTap!(details.globalPosition),
                  child: videoSurface,
                ),
              ),
              if (widget.grading.hasOverlay)
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(
                      painter: _VideoGradingOverlayPainter(widget.grading),
                    ),
                  ),
                ),
              if (_ready &&
                  (_videoController != null || _controller != null) &&
                  !_controlsHidden)
                Positioned(
                  left: AppSpacing.xs + AppSpacing.xxs,
                  right: AppSpacing.xs + AppSpacing.xxs,
                  bottom: AppSpacing.xs + AppSpacing.xxs,
                  child: IgnorePointer(
                    ignoring: !showControls,
                    child: AnimatedOpacity(
                      opacity: showControls ? 1.0 : 0.0,
                      duration: AppMotion.hover,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {},
                        onPanUpdate: (_) {},
                        child: LayoutBuilder(
                          builder: (context, box) => FittedBox(
                            fit: BoxFit.scaleDown,
                            child: SizedBox(
                              width: box.maxWidth.clamp(320.0, double.infinity),
                              child: _controller == null
                                  ? _buildCompactWindowsControls(context)
                                  : _buildPlayerControls(_controller!),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                )
              else if (_ready &&
                  (_videoController != null || _controller != null) &&
                  _controlsHidden)
                Positioned(
                  right: AppSpacing.xs + AppSpacing.xxs,
                  bottom: AppSpacing.xs + AppSpacing.xxs,
                  child: IgnorePointer(
                    ignoring: !showControls,
                    child: AnimatedOpacity(
                      opacity: showControls ? 1.0 : 0.0,
                      duration: AppMotion.hover,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: tokens.panelElevated.withValues(alpha: 0.88),
                          borderRadius: BorderRadius.circular(
                            AppRadius.control,
                          ),
                          border: Border.all(color: tokens.panelBorder),
                        ),
                        child: UiIconButton(
                          key: const ValueKey('video-card-show-controls'),
                          icon: LucideIcons.eye,
                          tooltip: 'Show controls',
                          size: UiButtonSize.sm,
                          onPressed: () =>
                              setState(() => _controlsHidden = false),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _VideoGradingOverlayPainter extends CustomPainter {
  final CanvasColorGrading grading;

  const _VideoGradingOverlayPainter(this.grading);

  @override
  void paint(Canvas canvas, Size size) {
    MediaColorFilterBuilder.paintOverlays(canvas, Offset.zero & size, grading);
  }

  @override
  bool shouldRepaint(covariant _VideoGradingOverlayPainter oldDelegate) =>
      oldDelegate.grading != grading;
}

/// Compact inline video control bar with slidable duration scrubber and hide toggle.
class InlineVideoControlsBar extends StatelessWidget {
  final bool playing;
  final VoidCallback onPlayPause;
  final Duration position;
  final Duration duration;
  final ValueChanged<Duration> onSeek;
  final double volume;
  final ValueChanged<double> onVolumeChanged;
  final bool isLooping;
  final VoidCallback onToggleLoop;
  final VoidCallback? onDownload;
  final VoidCallback? onOpenPlayer;
  final VoidCallback? onHideControls;

  const InlineVideoControlsBar({
    super.key,
    required this.playing,
    required this.onPlayPause,
    required this.position,
    required this.duration,
    required this.onSeek,
    required this.volume,
    required this.onVolumeChanged,
    required this.isLooping,
    required this.onToggleLoop,
    this.onDownload,
    this.onOpenPlayer,
    this.onHideControls,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final totalMs = duration.inMilliseconds;
    final clampedPosMs = totalMs > 0
        ? position.inMilliseconds.clamp(0, totalMs)
        : 0;
    final progress = totalMs > 0 ? clampedPosMs / totalMs : 0.0;
    final muted = volume <= 0;
    final timeStyle = Theme.of(context).textTheme.labelSmall!.copyWith(
      color: tokens.textMuted,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    return DecoratedBox(
      decoration: BoxDecoration(
        color: tokens.panelElevated.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(AppRadius.control),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.xs,
          vertical: AppSpacing.xxs,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Text(
                  _formatVideoDuration(Duration(milliseconds: clampedPosMs)),
                  style: timeStyle,
                ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: UiSlider(
                    key: const ValueKey('video-card-seek-slider'),
                    value: progress.clamp(0.0, 1.0),
                    onChanged: totalMs > 0
                        ? (value) => onSeek(
                            Duration(milliseconds: (value * totalMs).round()),
                          )
                        : null,
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                Text(_formatVideoDuration(duration), style: timeStyle),
              ],
            ),
            Row(
              children: [
                UiIconButton(
                  key: const ValueKey('video-card-play-pause'),
                  icon: playing ? LucideIcons.pause : LucideIcons.play,
                  tooltip: playing ? 'Pause video' : 'Play video',
                  size: UiButtonSize.sm,
                  onPressed: onPlayPause,
                ),
                UiIconButton(
                  icon: muted ? LucideIcons.volumeX : LucideIcons.volume2,
                  tooltip: muted ? 'Unmute video' : 'Mute video',
                  size: UiButtonSize.sm,
                  onPressed: () => onVolumeChanged(muted ? 100 : 0),
                ),
                SizedBox(
                  width: 72,
                  child: UiSlider(
                    value: (volume / 100).clamp(0.0, 1.0),
                    onChanged: (value) => onVolumeChanged(value * 100),
                  ),
                ),
                const Spacer(),
                UiIconButton(
                  key: const ValueKey('video-card-loop-toggle'),
                  icon: LucideIcons.repeat,
                  tooltip: isLooping ? 'Disable Loop' : 'Loop Video',
                  size: UiButtonSize.sm,
                  selected: isLooping,
                  onPressed: onToggleLoop,
                ),
                if (onDownload != null)
                  UiIconButton(
                    icon: LucideIcons.arrowDownToLine,
                    tooltip: 'Download video',
                    size: UiButtonSize.sm,
                    onPressed: onDownload,
                  ),
                if (onOpenPlayer != null)
                  UiIconButton(
                    icon: LucideIcons.maximize2,
                    tooltip: 'Open full player',
                    size: UiButtonSize.sm,
                    onPressed: onOpenPlayer,
                  ),
                if (onHideControls != null)
                  UiIconButton(
                    key: const ValueKey('video-card-hide-controls'),
                    icon: LucideIcons.eyeOff,
                    tooltip: 'Hide controls',
                    size: UiButtonSize.sm,
                    onPressed: onHideControls,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

String _formatVideoDuration(Duration duration) {
  final totalSeconds = duration.inSeconds.clamp(0, 359999);
  final hours = totalSeconds ~/ 3600;
  final minutes = (totalSeconds % 3600) ~/ 60;
  final seconds = totalSeconds % 60;
  final mm = minutes.toString().padLeft(2, '0');
  final ss = seconds.toString().padLeft(2, '0');
  if (hours > 0) {
    return '$hours:$mm:$ss';
  }
  return '$mm:$ss';
}
