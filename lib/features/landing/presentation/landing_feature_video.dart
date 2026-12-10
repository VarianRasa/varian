import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:video_player/video_player.dart';

import 'package:varian/app/theme.dart';

/// Autoplaying feature clip for the landing page.
///
/// The clip is a same-origin static under `web/feature-videos/`, so it
/// bypasses [VideoSourcePolicy] (which rejects relative URLs by design):
/// these are first-party marketing assets bundled with the site, not
/// user-supplied sources. Clips are muted and loop, so browsers allow
/// them to start on their own as soon as the page opens; the poster
/// stays mounted behind the video element until the first frame is
/// ready, so the card never flashes blank. When reduced motion is
/// requested the clip does not autoplay — the poster and its controls
/// simply wait for an explicit tap. Non-web targets (Windows desktop)
/// keep the poster and label only.
///
/// The play/pause control fades in only while the pointer hovers the
/// video; tapping anywhere on the video toggles playback for touch
/// users. A thin progress bar under the video shows position within
/// the clip while it plays.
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
  bool _hovered = false;
  double _progress = 0;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !kIsWeb) return;
      if (MediaQuery.disableAnimationsOf(context)) return;
      _startPlayback();
    });
  }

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
        _progress = 0;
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
    final value = controller.value;
    final playing = value.isPlaying;
    final total = value.duration.inMilliseconds;
    final nextProgress = total > 0
        ? (value.position.inMilliseconds / total).clamp(0.0, 1.0)
        : 0.0;
    if (playing != _playing || (nextProgress - _progress).abs() > 0.01) {
      setState(() {
        _playing = playing;
        _progress = nextProgress;
      });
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
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final initialized = controller != null && controller.value.isInitialized;
    // The control is hover-driven once the clip runs; before that (poster
    // state, failure, reduced motion) it must stay visible so the clip
    // remains reachable without a hover.
    final showControl = _hovered || disableAnimations || !initialized;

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
              child: MouseRegion(
                onEnter: (_) => setState(() => _hovered = true),
                onExit: (_) => setState(() => _hovered = false),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    // Once initialized, the video element stays mounted so
                    // pausing freezes the current frame instead of snapping
                    // back to the poster; position is retained by the
                    // controller either way.
                    if (initialized)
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
                    // Tap anywhere on the video to pause/resume — the touch
                    // equivalent of the hover-revealed control below.
                    if (kIsWeb && !_starting)
                      Positioned.fill(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: _togglePlayback,
                          child: const SizedBox.expand(),
                        ),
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
                    if (kIsWeb)
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: IgnorePointer(
                          ignoring: !showControl,
                          child: AnimatedOpacity(
                            opacity: showControl ? 1 : 0,
                            duration: AppMotion.durationFor(
                              context,
                              AppMotion.hover,
                            ),
                            curve: AppMotion.smoothCurve,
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
                        ),
                      ),
                    if (initialized)
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: ExcludeSemantics(
                          child: SizedBox(
                            height: 4,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                ColoredBox(color: tokens.panelBorder),
                                FractionallySizedBox(
                                  alignment: Alignment.centerLeft,
                                  widthFactor: _progress,
                                  child: ColoredBox(color: tokens.text),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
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
