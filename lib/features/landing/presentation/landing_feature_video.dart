import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:video_player/video_player.dart';

import 'package:varian/app/theme.dart';

/// Click-to-play feature clip for the landing page.
///
/// The clip is a same-origin static under `web/feature-videos/`, so it
/// bypasses [VideoSourcePolicy] (which rejects relative URLs by design):
/// these are first-party marketing assets bundled with the site, not
/// user-supplied sources. The video is never auto-created — the poster
/// renders first and the controller only initializes after an explicit
/// tap, so the landing page costs nothing until a visitor asks to watch.
/// Non-web targets (Windows desktop) keep the poster and label only.
class LandingFeatureVideo extends StatefulWidget {
  const LandingFeatureVideo({
    super.key,
    required this.slug,
    required this.title,
    required this.description,
    required this.playLabel,
    required this.pauseLabel,
    required this.unavailableLabel,
  });

  /// Asset stem, e.g. `canvas-basics` for
  /// `feature-videos/landing-canvas-basics.mp4`.
  final String slug;
  final String title;
  final String description;
  final String playLabel;
  final String pauseLabel;

  /// Shown when the clip or its poster cannot load, so the card keeps a
  /// distinct failure state instead of silently rendering nothing.
  final String unavailableLabel;

  @override
  State<LandingFeatureVideo> createState() => _LandingFeatureVideoState();
}

class _LandingFeatureVideoState extends State<LandingFeatureVideo> {
  VideoPlayerController? _controller;
  bool _starting = false;
  bool _playing = false;
  bool _failed = false;
  bool _posterFailed = false;
  int _generation = 0;

  @override
  void dispose() {
    _generation++;
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _startPlayback() async {
    if (!kIsWeb || _starting || _playing) return;
    final generation = ++_generation;
    setState(() {
      _starting = true;
      _failed = false;
    });
    final controller = VideoPlayerController.networkUrl(
      Uri.parse('feature-videos/landing-${widget.slug}.mp4'),
    );
    try {
      await controller.initialize();
      if (!mounted || generation != _generation) {
        await controller.dispose();
        return;
      }
      await controller.setLooping(true);
      await controller.setVolume(0);
      if (!mounted || generation != _generation) {
        await controller.dispose();
        return;
      }
      _controller = controller;
      controller.addListener(_handleTick);
      setState(() {
        _starting = false;
        _playing = true;
      });
      await controller.play();
    } catch (_) {
      await controller.dispose();
      if (mounted && generation == _generation) {
        setState(() {
          _starting = false;
          _failed = true;
        });
      }
    }
  }

  void _handleTick() {
    final controller = _controller;
    if (controller == null || !mounted) return;
    final playing = controller.value.isPlaying;
    if (playing != _playing) {
      setState(() => _playing = playing);
    }
  }

  Future<void> _togglePlayback() async {
    final controller = _controller;
    if (controller == null) {
      await _startPlayback();
      return;
    }
    if (controller.value.isPlaying) {
      await controller.pause();
    } else {
      await controller.play();
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final controller = _controller;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AspectRatio(
          aspectRatio: 16 / 9,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(tokens.panelRadius),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: tokens.canvas,
                border: Border.all(color: tokens.panelBorder),
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // Once initialized, the video element stays mounted so
                  // pausing freezes the current frame instead of snapping
                  // back to the poster; position is retained by the
                  // controller either way.
                  if (controller != null && controller.value.isInitialized)
                    ExcludeSemantics(
                      child: FittedBox(
                        fit: BoxFit.cover,
                        child: SizedBox(
                          width: controller.value.size.width,
                          height: controller.value.size.height,
                          child: VideoPlayer(controller),
                        ),
                      ),
                    )
                  else
                    // The poster stays mounted even when it fails to load
                    // (the errorBuilder renders empty); the unavailable
                    // label below is the distinct failure state layered
                    // over it, so a broken asset never reads as a blank.
                    Image.network(
                      'feature-videos/landing-${widget.slug}.webp',
                      key: ValueKey('landing-feature-video-${widget.slug}'),
                      semanticLabel: widget.title,
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stackTrace) {
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (mounted && !_posterFailed) {
                            setState(() => _posterFailed = true);
                          }
                        });
                        return const SizedBox.shrink();
                      },
                    ),
                  if (_failed || _posterFailed)
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.lg),
                        child: Text(
                          widget.unavailableLabel,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: tokens.textMuted),
                        ),
                      ),
                    ),
                  if (_starting)
                    const Center(child: CircularProgressIndicator()),
                  if (!_starting && kIsWeb)
                    Align(
                      alignment: Alignment.bottomRight,
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        child: Semantics(
                          button: true,
                          label: _playing
                              ? widget.pauseLabel
                              : widget.playLabel,
                          child: Material(
                            color: tokens.panel,
                            shape: CircleBorder(
                              side: BorderSide(color: tokens.panelBorder),
                            ),
                            child: InkWell(
                              key: ValueKey(
                                'landing-feature-video-play-${widget.slug}',
                              ),
                              customBorder: const CircleBorder(),
                              onTap: _togglePlayback,
                              child: SizedBox(
                                width: 44,
                                height: 44,
                                child: Icon(
                                  _playing
                                      ? shadcn.LucideIcons.pause
                                      : shadcn.LucideIcons.play,
                                  size: AppIconSize.large,
                                  color: tokens.text,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Text(
          widget.title,
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
            color: tokens.text,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          widget.description,
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: tokens.textMuted),
        ),
      ],
    );
  }
}
