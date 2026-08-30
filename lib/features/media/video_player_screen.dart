import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:forui/forui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/forui_primitives.dart';
import 'package:varian/features/video_card/data/video_source_policy.dart';
import 'package:video_player/video_player.dart';
import 'video_file_source.dart';

class VideoPlayerScreen extends StatefulWidget {
  final String sourcePath;
  final String? networkUrl;
  final String? caption;
  final VoidCallback? onDownload;

  const VideoPlayerScreen({
    super.key,
    required this.sourcePath,
    this.networkUrl,
    this.caption,
    this.onDownload,
  });

  @override
  State<VideoPlayerScreen> createState() => _VideoPlayerScreenState();
}

class _VideoPlayerScreenState extends State<VideoPlayerScreen> {
  VideoPlayerController? _controller;
  Player? _mediaPlayer;
  VideoController? _mediaController;
  bool _mediaReady = false;
  bool _initialized = false;
  bool _looping = false;
  bool _muted = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final validation = VideoSourcePolicy.validate(
      path: widget.sourcePath,
      url: widget.networkUrl,
    );
    if (!validation.isValid) {
      if (mounted) setState(() => _error = validation.error);
      return;
    }

    setState(() {
      _error = null;
      _initialized = false;
    });
    await _controller?.dispose();
    _controller = null;

    try {
      final source = widget.networkUrl ?? widget.sourcePath;
      if (isWindowsVideoPlayback) {
        final player = Player();
        _mediaPlayer = player;
        _mediaController = VideoController(player);
        await player.open(Media(source), play: false);
        if (!mounted) return;
        setState(() {
          _mediaReady = true;
          _initialized = true;
        });
        return;
      }
      final controller = validation.isNetwork || kIsWeb
          ? VideoPlayerController.networkUrl(Uri.parse(source))
          : createNativeVideoController(source);
      _controller = controller;
      await controller.initialize();
      await controller.setLooping(_looping);
      await controller.setVolume(_muted ? 0 : 1);
      if (!mounted) return;
      setState(() => _initialized = true);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Video could not be loaded on this platform.');
      }
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    _mediaPlayer?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.theme.appTokens;
    final controller = _controller;
    final mediaController = _mediaController;
    return UiPageScaffold(
      title: const Text(
        'VIDEO PLAYER',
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
        if (widget.onDownload != null)
          UiIconButton(
            icon: Icons.download_outlined,
            tooltip: 'Download video',
            onPressed: widget.onDownload,
          ),
      ],
      child: Column(
        children: [
          Expanded(
            child: Center(
              child: _error != null
                  ? _buildError()
                  : _mediaReady && mediaController != null
                  ? Video(
                      controller: mediaController,
                      controls: AdaptiveVideoControls,
                    )
                  : !_initialized || controller == null
                  ? const FCircularProgress()
                  : AspectRatio(
                      aspectRatio: controller.value.aspectRatio,
                      child: VideoPlayer(controller),
                    ),
            ),
          ),
          if (_initialized && controller != null) _buildControls(controller),
          if (widget.caption != null && widget.caption!.isNotEmpty)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                widget.caption!,
                style: TextStyle(color: tokens.textMuted, fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildError() {
    final tokens = context.theme.appTokens;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.error_outline, color: tokens.danger, size: 36),
        const SizedBox(height: 8),
        Text(_error!, style: TextStyle(color: tokens.danger, fontSize: 13)),
        const SizedBox(height: 12),
        UiButton(
          onPressed: _init,
          variant: FButtonVariant.outline,
          child: const Text('Retry'),
        ),
      ],
    );
  }

  Widget _buildControls(VideoPlayerController controller) {
    final tokens = context.theme.appTokens;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        children: [
          Row(
            children: [
              UiIconButton(
                icon: controller.value.isPlaying
                    ? Icons.pause_circle_filled
                    : Icons.play_circle_filled,
                tooltip: controller.value.isPlaying
                    ? 'Pause video'
                    : 'Play video',
                size: FButtonSizeVariant.lg,
                onPressed: () => setState(() {
                  controller.value.isPlaying
                      ? controller.pause()
                      : controller.play();
                }),
              ),
              Expanded(
                child: VideoProgressIndicator(
                  controller,
                  allowScrubbing: true,
                  colors: VideoProgressColors(
                    playedColor: tokens.accent,
                    bufferedColor: tokens.videoBuffered,
                    backgroundColor: tokens.videoBackground,
                  ),
                ),
              ),
              Text(
                '${_format(controller.value.position)} / ${_format(controller.value.duration)}',
                style: TextStyle(
                  color: tokens.textMuted,
                  fontSize: 11,
                  fontFamily: 'monospace',
                ),
              ),
            ],
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (widget.onDownload != null)
                UiIconButton(
                  icon: Icons.download_outlined,
                  tooltip: 'Download video',
                  onPressed: widget.onDownload,
                ),

              UiIconButton(
                icon: _muted ? Icons.volume_off : Icons.volume_up,
                tooltip: _muted ? 'Unmute video' : 'Mute video',
                onPressed: () {
                  setState(() => _muted = !_muted);
                  controller.setVolume(_muted ? 0 : 1);
                },
              ),
              UiIconButton(
                icon: _looping ? Icons.repeat_one : Icons.repeat,
                tooltip: _looping ? 'Disable loop' : 'Enable loop',
                selected: _looping,
                onPressed: () {
                  setState(() => _looping = !_looping);
                  controller.setLooping(_looping);
                },
              ),
              UiMenuButton<double>(
                tooltip: 'Playback speed',
                icon: Icons.speed,
                items: const [
                  UiMenuAction(value: 0.5, icon: Icons.speed, label: '0.5x'),
                  UiMenuAction(value: 1.0, icon: Icons.speed, label: '1.0x'),
                  UiMenuAction(value: 1.5, icon: Icons.speed, label: '1.5x'),
                  UiMenuAction(value: 2.0, icon: Icons.speed, label: '2.0x'),
                ],
                onSelected: controller.setPlaybackSpeed,
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _format(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return h > 0 ? '$h:$m:$s' : '$m:$s';
  }
}
