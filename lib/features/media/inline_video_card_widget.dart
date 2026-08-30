import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:forui/forui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/forui_primitives.dart';
import 'package:varian/features/video_card/data/video_source_policy.dart';
import 'package:video_player/video_player.dart' as vp;
import 'video_file_source.dart';

class InlineVideoCardWidget extends StatefulWidget {
  final String sourcePath;
  final String? networkUrl;
  final VoidCallback? onOpenPlayer;
  final VoidCallback? onDownload;
  final String? caption;
  final String? posterPath;
  final ValueChanged<Offset>? onSecondaryTap;
  final ValueChanged<Offset>? onDragDelta;

  const InlineVideoCardWidget({
    super.key,
    required this.sourcePath,
    this.networkUrl,
    this.onOpenPlayer,
    this.onDownload,
    this.caption,
    this.posterPath,
    this.onSecondaryTap,
    this.onDragDelta,
  });

  @override
  State<InlineVideoCardWidget> createState() => _InlineVideoCardWidgetState();
}

class _InlineVideoCardWidgetState extends State<InlineVideoCardWidget> {
  vp.VideoPlayerController? _controller;
  Player? _player;
  VideoController? _videoController;
  String? _error;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  Future<void> _initialize() async {
    final validation = VideoSourcePolicy.validate(
      path: widget.sourcePath,
      url: widget.networkUrl,
    );
    if (!validation.isValid) {
      setState(() => _error = validation.error);
      return;
    }
    final source = widget.networkUrl ?? widget.sourcePath;
    try {
      if (!validation.isNetwork && await isNativeVideoFileMissing(source)) {
        throw StateError('Video file is missing or empty.');
      }
      if (isWindowsVideoPlayback) {
        if (await isNativeVideoFileMissing(source)) {
          throw StateError('Video file is missing or empty.');
        }
        final player = Player();
        _player = player;
        _videoController = VideoController(player);
        await player.open(Media(source), play: false);
      } else {
        final controller = validation.isNetwork || kIsWeb
            ? vp.VideoPlayerController.networkUrl(Uri.parse(source))
            : createNativeVideoController(source);
        _controller = controller;
        await controller.initialize();
        await controller.setLooping(true);
      }
      if (mounted) setState(() => _ready = true);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Video preview could not be loaded.');
      }
    }
  }

  Widget _buildCompactWindowsControls(BuildContext context) {
    final player = _player!;
    final tokens = context.theme.appTokens;
    return DecoratedBox(
      decoration: BoxDecoration(color: tokens.text.withValues(alpha: 0.72)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          StreamBuilder<bool>(
            stream: player.stream.playing,
            initialData: false,
            builder: (context, snapshot) => UiIconButton(
              icon: snapshot.data == true ? Icons.pause : Icons.play_arrow,
              tooltip: snapshot.data == true ? 'Pause video' : 'Play video',
              size: FButtonSizeVariant.sm,
              onPressed: () =>
                  snapshot.data == true ? player.pause() : player.play(),
            ),
          ),
          StreamBuilder<double>(
            stream: player.stream.volume,
            initialData: 100,
            builder: (context, snapshot) {
              final volume = (snapshot.data ?? 100).clamp(0.0, 100.0);
              final muted = volume == 0;
              return Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  UiIconButton(
                    icon: muted ? Icons.volume_off : Icons.volume_up,
                    tooltip: muted ? 'Unmute video' : 'Mute video',
                    size: FButtonSizeVariant.sm,
                    onPressed: () => player.setVolume(muted ? 100 : 0),
                  ),
                  SizedBox(
                    width: 72,
                    child: FSlider(
                      control: FSliderControl.managedContinuous(
                        initial: FSliderValue(max: volume / 100),
                        onChange: (value) => player.setVolume(value.max * 100),
                      ),
                      tooltipControls: const FSliderTooltipControls.disabled(),
                    ),
                  ),
                ],
              );
            },
          ),
          UiIconButton(
            icon: Icons.download_outlined,
            tooltip: 'Download video',
            size: FButtonSizeVariant.sm,
            onPressed: widget.onDownload,
          ),
          UiIconButton(
            icon: Icons.open_in_full,
            tooltip: 'Open full player',
            size: FButtonSizeVariant.sm,
            onPressed: widget.onOpenPlayer,
          ),
        ],
      ),
    );
  }

  @override
  void didUpdateWidget(covariant InlineVideoCardWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.sourcePath != widget.sourcePath ||
        oldWidget.networkUrl != widget.networkUrl) {
      _player?.dispose();
      _player = null;
      _videoController = null;
      _ready = false;
      _error = null;
      _initialize();
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    _player?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.theme.appTokens;
    return GestureDetector(
      onDoubleTap: widget.onOpenPlayer,
      onPanUpdate: (details) => widget.onDragDelta?.call(details.delta),
      onSecondaryTapUp: widget.onSecondaryTap == null
          ? null
          : (details) => widget.onSecondaryTap!(details.globalPosition),
      child: DecoratedBox(
        decoration: BoxDecoration(color: tokens.videoBackground),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (_ready && _videoController != null)
              Stack(
                fit: StackFit.expand,
                children: [
                  Video(
                    controller: _videoController!,
                    controls: NoVideoControls,
                  ),
                  Positioned(
                    left: 6,
                    right: 6,
                    bottom: 6,
                    child: _buildCompactWindowsControls(context),
                  ),
                ],
              )
            else if (_ready && _controller != null)
              FittedBox(
                fit: BoxFit.contain,
                child: SizedBox(
                  width: _controller!.value.size.width,
                  height: _controller!.value.size.height,
                  child: vp.VideoPlayer(_controller!),
                ),
              )
            else if (_error != null)
              Center(
                child: Text(
                  _error!,
                  style: TextStyle(color: tokens.danger, fontSize: 11),
                ),
              )
            else
              const Center(child: FCircularProgress()),
            if (_ready && _controller != null && widget.onDownload != null)
              Positioned(
                top: 6,
                right: 6,
                child: UiIconButton(
                  icon: Icons.download_outlined,
                  tooltip: 'Download video',
                  onPressed: widget.onDownload,
                ),
              ),
            if (_ready && _controller != null)
              Positioned(
                left: 8,
                right: 8,
                bottom: 8,
                child: vp.VideoProgressIndicator(
                  _controller!,
                  allowScrubbing: true,
                  colors: vp.VideoProgressColors(
                    playedColor: tokens.accent,
                    bufferedColor: tokens.videoBuffered,
                    backgroundColor: tokens.panelBorder.withValues(alpha: 0.5),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
