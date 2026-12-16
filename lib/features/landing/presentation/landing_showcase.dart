import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:varian/app/theme.dart';

import 'feature_guides.dart';
import 'landing_feature_video.dart';
import 'landing_save_data.dart';

/// Vertical travel is consumed by the outer scroll view. The stage moves by
/// the same amount inside its track, keeping it pinned without trapping input.
class LandingShowcase extends StatelessWidget {
  const LandingShowcase({
    super.key,
    required this.travel,
    required this.viewport,
    required this.id,
  });
  final ValueNotifier<double> travel;
  final Size viewport;
  final bool id;

  static final _clips = featureGuides.where((g) => g.hasVideo).toList()
    ..sort((a, b) => _rank(a).compareTo(_rank(b)));
  static int _rank(FeatureGuide guide) => switch (guide.slug) {
    'connectors' => -4,
    'canvas-search' => -3,
    'frames-layers' => -2,
    'model3d' => -1,
    _ => featureGuides.indexOf(guide),
  };

  @override
  Widget build(BuildContext context) {
    final step = (viewport.height * .85).clamp(420.0, 920.0);
    final height = math.max(380.0, viewport.height);
    final distance = step * (_clips.length - 1 + .5);
    return ColoredBox(
      color: AppTokens.exhibitPaper,
      child: SizedBox(
        key: const ValueKey('landing-feature-videos-section'),
        height: height + distance,
        child: ValueListenableBuilder<double>(
          valueListenable: travel,
          builder: (context, pixels, _) {
            if (pixels < 0) return const SizedBox.shrink();
            final pinned = pixels.clamp(0.0, distance);
            final cursor = (pinned / step - .25).clamp(
              0.0,
              _clips.length - 1.0,
            );
            return Stack(
              children: [
                Positioned(
                  top: pinned,
                  left: 0,
                  right: 0,
                  height: height,
                  child: MediaQuery.disableAnimationsOf(context)
                      ? _stage(context, cursor.roundToDouble(), height)
                      : _ScrollMotion(
                          cursor: cursor,
                          builder: (value) => _stage(context, value, height),
                        ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _stage(BuildContext context, double position, double height) {
    final compact = viewport.width < 760;
    final index = position.round();
    final width = viewport.width;
    final inset = compact ? 16.0 : width * .033;
    final cardWidth = math.min(
      width * (compact ? .84 : .53),
      (height - 295).clamp(142.0, 600.0) * 16 / 9,
    );
    final videoHeight = cardWidth * 9 / 16;
    final frontY = math.min(height * .56, height - 150 - videoHeight / 2);
    final rearY =
        math.min(106.0, height * .23) +
        (compact ? math.max(0.0, frontY - videoHeight / 2 - 235) * .4 : 0);
    final radiusY = (frontY - rearY) / 2;
    final radiusX = width * (compact ? .355 : .391);
    final slides = <_Slide>[];
    final last = landingSaveDataEnabled() ? index : _clips.length - 1;
    for (int n = position.floor(); n <= last; n++) {
      slides.add(
        _Slide.project(n, position, _clips.length, radiusX, radiusY, compact),
      );
    }
    // Paint the far side first so near frames naturally occlude it.
    slides.sort((a, b) => a.scale.compareTo(b.scale));
    const ink = AppTokens.exhibitInk;
    const small = TextStyle(
      color: ink,
      fontFamily: AppTypography.monoFamily,
      fontSize: 11,
    );
    String number(int n) => n.toString().padLeft(2, '0');
    return Stack(
      clipBehavior: Clip.hardEdge,
      children: [
        Positioned(
          left: inset,
          right: inset,
          top: 8,
          child: Row(
            children: [
              Expanded(
                child: Text(
                  id ? 'Jelajahi fitur' : 'Explore features',
                  style: TextStyle(
                    fontSize: compact ? 22 : 32,
                    letterSpacing: AppTypography.exhibitFeatureTracking,
                    fontWeight: FontWeight.w500,
                    color: ink,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: () => context.go('/docs'),
                style: TextButton.styleFrom(foregroundColor: ink),
                iconAlignment: IconAlignment.end,
                icon: const Icon(shadcn.LucideIcons.arrowUpRight, size: 16),
                label: Text(id ? 'Semua panduan' : 'All guides', style: small),
              ),
            ],
          ),
        ),
        for (final slide in slides)
          _card(context, slide, position, cardWidth, frontY, compact),
        Positioned(
          bottom: 12,
          left: inset,
          right: inset,
          child: Row(
            children: [
              Text(
                number(index + 1),
                key: const ValueKey('feature-position'),
                style: small.copyWith(fontSize: 20),
              ),
              const SizedBox(width: 12),
              SizedBox(
                width: compact ? 52 : 132,
                child: LinearProgressIndicator(
                  value: (position + 1) / _clips.length,
                  minHeight: 2,
                  color: ink,
                  backgroundColor: const Color(0xffdbdad5),
                ),
              ),
              const SizedBox(width: 12),
              Text(number(_clips.length), style: small),
              const Spacer(),
              Text(
                id ? 'Gulir untuk melihat' : 'Scroll to explore',
                style: small,
              ),
              const SizedBox(width: 10),
              const Icon(shadcn.LucideIcons.arrowDown, color: ink, size: 18),
              if (!compact) const Spacer(),
            ],
          ),
        ),
      ],
    );
  }

  Widget _card(
    BuildContext context,
    _Slide slide,
    double position,
    double width,
    double frontY,
    bool compact,
  ) {
    final active = slide.index == position.round();
    final guide = _clips[slide.index];
    final slug = guide.slug;
    final title = guide.title.localize(id);
    final halfHeight = width * 9 / 32;
    final transform = Matrix4.identity()
      ..translateByDouble(slide.offset.dx, slide.offset.dy, 0, 1)
      ..multiply(Matrix4.identity()..setEntry(3, 2, -.65 / width))
      ..rotateZ(slide.roll)
      ..rotateY(slide.yaw)
      ..scaleByDouble(slide.scale, slide.scale, 1, 1);
    return Positioned(
      key: ValueKey('landing-feature-video-card-$slug'),
      top: frontY - halfHeight,
      left: (viewport.width - width) / 2,
      width: width,
      child: Transform(
        origin: Offset(width / 2, halfHeight),
        transform: transform,
        child: !active
            ? _Poster(
                slug: slug,
                index: slide.index,
                tintAmount: ((slide.index - position - .5) * 2).clamp(0.0, 1.0),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  LandingFeatureVideo(
                    slug: slug,
                    title: title,
                    description: guide.summary.localize(id),
                    playLabel: id ? 'Putar $title' : 'Play $title',
                    pauseLabel: id ? 'Jeda $title' : 'Pause $title',
                    unavailableLabel: id
                        ? 'Rekaman tidak tersedia.'
                        : 'Recording unavailable.',
                    exhibitTheme: true,
                    showCaption: false,
                    preview: _Poster(
                      slug: slug,
                      index: slide.index,
                      tintAmount: 0,
                    ),
                  ),
                  TextButton(
                    onPressed: () => context.go('/docs/$slug'),
                    style: TextButton.styleFrom(
                      foregroundColor: AppTokens.exhibitInk,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      shape: const RoundedRectangleBorder(),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: compact ? 22 : 34,
                              letterSpacing: AppTypography.exhibitTitleTracking,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        const Icon(shadcn.LucideIcons.arrowUpRight, size: 24),
                      ],
                    ),
                  ),
                  Text(
                    guide.summary.localize(id),
                    maxLines: compact ? 3 : 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: AppTypography.monoFamily,
                      color: Color(0xff555550),
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

/// Settle on the nearest video without changing the outer scroll position.
/// After settling forward, the next small forward scroll may still be behind
/// the centered card. Only reverse direction when the user does.
class _ScrollMotion extends StatefulWidget {
  const _ScrollMotion({required this.cursor, required this.builder});
  final double cursor;
  final Widget Function(double) builder;

  @override
  State<_ScrollMotion> createState() => _ScrollMotionState();
}

class _ScrollMotionState extends State<_ScrollMotion> {
  late double _target = widget.cursor;

  @override
  void didUpdateWidget(_ScrollMotion oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.cursor > oldWidget.cursor) {
      _target = math.max(_target, widget.cursor);
    } else if (widget.cursor < oldWidget.cursor) {
      _target = math.min(_target, widget.cursor);
    }
  }

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    duration: AppMotion.durationFor(context, AppMotion.smooth),
    curve: Curves.easeOutCubic,
    tween: Tween(end: _target),
    onEnd: () {
      if (_target != _target.roundToDouble()) {
        setState(() => _target = _target.roundToDouble());
      }
    },
    builder: (_, value, _) => widget.builder(value),
  );
}

/// The waiting queue wraps around the back of a tilted ring. At the
/// front, each recording leaves on a tangent rather than wrapping around.
class _Slide {
  const _Slide(this.index, this.offset, this.scale, this.yaw, this.roll);

  final int index;
  final Offset offset;
  final double scale;
  final double yaw;
  final double roll;

  factory _Slide.project(
    int index,
    double position,
    int count,
    double rx,
    double ry,
    bool compact,
  ) {
    final delta = index - position;
    if (delta < 0) {
      final exit = -delta;
      return _Slide(
        index,
        Offset(-rx * 2.6 * exit, ry * .14 * exit),
        1 - .26 * exit,
        -exit * .44,
        -exit * .12,
      );
    }

    // Spread the remaining posters around the arc, leaving a gap at the
    // front. Keep the final few in order as the queue runs out.
    const start = 1.03;
    final u = math.max(0.0, delta - 1) / math.max(10.0, count - 2 - position);
    final angle = delta < 1
        ? delta * start
        : start + (2 * math.pi - 2 * start) * u;
    final side = math.sin(angle);
    final depth = (1 - math.cos(angle)) / 2;
    final startDepth = (1 - math.cos(start)) / 2;
    final nearScale = compact ? .33 : .37;
    final farScale = compact ? .19 : .118;
    final scale = delta < 1
        ? 1 - (1 - nearScale) * delta
        : nearScale +
              (farScale - nearScale) * (depth - startDepth) / (1 - startDepth);
    return _Slide(
      index,
      Offset(rx * side, -2 * ry * depth),
      scale,
      .94 * side,
      -.19 * math.sin(2 * angle),
    );
  }
}

class _Poster extends StatelessWidget {
  const _Poster({
    required this.slug,
    required this.index,
    required this.tintAmount,
  });
  final double tintAmount;
  final String slug;
  final int index;

  static const _paper = [
    Color(0xffbdd6ff),
    Color(0xffffceaa),
    Color(0xffc1eadc),
    Color(0xffd8caff),
    Color(0xffffe197),
    Color(0xffffc1c6),
  ];

  @override
  Widget build(BuildContext context) {
    final tint = Color.lerp(
      Colors.white,
      _paper[index % _paper.length],
      tintAmount,
    )!;
    return IgnorePointer(
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: DecoratedBox(
            decoration: const BoxDecoration(
              boxShadow: [
                BoxShadow(
                  color: Color(0x38000000),
                  blurRadius: 36,
                  offset: Offset(0, 16),
                ),
              ],
            ),
            child: AspectRatio(
              aspectRatio: 16 / 9,
              child: Image.network(
                'feature-videos/landing-$slug.webp',
                fit: BoxFit.cover,
                cacheWidth: 360,
                color: tint,
                colorBlendMode: BlendMode.modulate,
                errorBuilder: (_, _, _) => ColoredBox(
                  color: tint,
                  child: const Icon(
                    Icons.play_circle_outline,
                    size: 64,
                    color: AppTokens.exhibitInk,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
