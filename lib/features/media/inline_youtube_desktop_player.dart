import 'dart:async';

import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:url_launcher/url_launcher.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/features/media/youtube_stream_service.dart';

/// Plays a YouTube video inline inside a canvas card on desktop platforms
/// using `media_kit` + [YouTubeStreamService].
class InlineYouTubeDesktopPlayer extends StatefulWidget {
  final String videoId;
  final String originalUrl;

  const InlineYouTubeDesktopPlayer({
    super.key,
    required this.videoId,
    required this.originalUrl,
  });

  @override
  State<InlineYouTubeDesktopPlayer> createState() =>
      _InlineYouTubeDesktopPlayerState();
}

class _InlineYouTubeDesktopPlayerState
    extends State<InlineYouTubeDesktopPlayer> {
  final YouTubeStreamService _streamService = YouTubeStreamService();
  Player? _player;
  VideoController? _videoController;
  StreamSubscription<bool>? _playingSub;
  bool _loading = true;
  bool _playing = false;
  bool _muted = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_initStream());
  }

  @override
  void didUpdateWidget(covariant InlineYouTubeDesktopPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.videoId != widget.videoId) {
      unawaited(_initStream());
    }
  }

  @override
  void dispose() {
    unawaited(_playingSub?.cancel());
    unawaited(_player?.dispose());
    super.dispose();
  }

  Future<void> _initStream() async {
    await _playingSub?.cancel();
    _playingSub = null;
    final oldPlayer = _player;
    _player = null;
    _videoController = null;
    if (oldPlayer != null) {
      await oldPlayer.dispose();
    }
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
      _playing = false;
    });

    final info = await _streamService.resolveStream(widget.videoId);
    if (!mounted) return;
    if (info == null) {
      setState(() {
        _loading = false;
        _error = 'Unable to stream this YouTube video inline.';
      });
      return;
    }

    try {
      final player = Player();
      final controller = VideoController(
        player,
        configuration: const VideoControllerConfiguration(
          enableHardwareAcceleration: false,
        ),
      );
      _player = player;
      _videoController = controller;
      _playingSub = player.stream.playing.listen((playing) {
        if (mounted) setState(() => _playing = playing);
      });
      await player.open(
        Media(info.streamUrl, httpHeaders: info.httpHeaders),
        play: true,
      );
      if (!mounted) return;
      setState(() {
        _loading = false;
        _playing = true;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Video playback failed.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    if (_loading) {
      return ColoredBox(
        color: Colors.black,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const UiProgressIndicator(
                semanticsLabel: 'Loading YouTube video',
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Loading YouTube...',
                style: Theme.of(
                  context,
                ).textTheme.labelSmall?.copyWith(color: Colors.white70),
              ),
            ],
          ),
        ),
      );
    }

    if (_error != null || _videoController == null) {
      return ColoredBox(
        color: tokens.canvas,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.sm),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(LucideIcons.circleAlert, size: 22, color: tokens.warning),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  _error ?? 'Playback unavailable',
                  textAlign: TextAlign.center,
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: tokens.textMuted),
                ),
                const SizedBox(height: AppSpacing.xs),
                UiButton(
                  size: UiButtonSize.sm,
                  variant: UiButtonVariant.outline,
                  onPressed: () {
                    final uri = Uri.tryParse(widget.originalUrl);
                    if (uri != null) {
                      unawaited(
                        launchUrl(uri, mode: LaunchMode.externalApplication),
                      );
                    }
                  },
                  child: const Text('Open in Browser'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        Video(
          controller: _videoController!,
          controls: (_) => const SizedBox.shrink(),
        ),
        Positioned(
          left: AppSpacing.xs,
          right: AppSpacing.xs,
          bottom: AppSpacing.xs,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.72),
              borderRadius: BorderRadius.circular(AppRadius.pill),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                UiIconButton(
                  icon: _playing ? LucideIcons.pause : LucideIcons.play,
                  tooltip: _playing ? 'Pause' : 'Play',
                  size: UiButtonSize.sm,
                  color: Colors.white,
                  onPressed: () => unawaited(_player?.playOrPause()),
                ),
                UiIconButton(
                  icon: _muted ? LucideIcons.volumeX : LucideIcons.volume2,
                  tooltip: _muted ? 'Unmute' : 'Mute',
                  size: UiButtonSize.sm,
                  color: Colors.white,
                  onPressed: () {
                    final nextMuted = !_muted;
                    setState(() => _muted = nextMuted);
                    unawaited(_player?.setVolume(nextMuted ? 0.0 : 100.0));
                  },
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
