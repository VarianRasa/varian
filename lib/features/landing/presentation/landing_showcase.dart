import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:varian/app/theme.dart';

import 'feature_guides.dart';
import 'landing_feature_video.dart';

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
            final pinned = pixels.clamp(0.0, distance);
            final cursor = (pinned / step - .25).clamp(
              0.0,
              _clips.length - 1.0,
            );
            // Follow each scroll update, then center the closest recording
            // when the last movement finishes. Never change the scroll offset.
            var target = cursor;
            return Stack(
              children: [
                Positioned(
                  top: pinned,
                  left: 0,
                  right: 0,
                  height: height,
                  child: MediaQuery.disableAnimationsOf(context)
                      ? _stage(context, cursor.roundToDouble(), height)
                      : StatefulBuilder(
                          builder: (context, settle) =>
                              TweenAnimationBuilder<double>(
                                duration: AppMotion.snappy,
                                curve: Curves.easeOutCubic,
                                tween: Tween(end: target),
                                onEnd: () {
                                  if (target != target.roundToDouble()) {
                                    settle(
                                      () => target = target.roundToDouble(),
                                    );
                                  }
                                },
                                builder: (context, t, _) =>
                                    _stage(context, t, height),
                              ),
                        ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _stage(BuildContext context, double t, double height) {
    final compact = viewport.width < 760;
    final reduce = MediaQuery.disableAnimationsOf(context);
    final index = t.round();
    final position = reduce ? index.toDouble() : t;
    final width = viewport.width;
    final inset = compact ? 16.0 : width * .033;
    final cardWidth = math.min(
      width * (compact ? .86 : .64),
      (height - 250) * 16 / 9,
    );
    final videoHeight = cardWidth * 9 / 16;
    final top = (height - videoHeight - 64) * .5;
    final neighbours = [
      if (index > 0) index - 1,
      if (index + 1 < _clips.length) index + 1,
      index,
    ];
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
                    letterSpacing: -1.2,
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
        if (!reduce)
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(painter: _Sketch(position)),
            ),
          ),
        for (final n in neighbours)
          _card(context, n, position, n == index, cardWidth, top, compact),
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
    int n,
    double position,
    bool active,
    double width,
    double top,
    bool compact,
  ) {
    final guide = _clips[n];
    final slug = guide.slug;
    final title = guide.title.localize(id);
    final delta = n - position;
    final depth = delta.abs().clamp(0.0, 1.0);
    final scale = 1 - .34 * depth;
    final spread = (compact ? .68 : .48) + .18 * math.sin(depth * math.pi);
    final x = viewport.width * (.5 + delta * spread);
    final angle = delta * .085;
    final y = top - math.min(width * .095, math.max(0.0, top - 102)) * depth;
    return Positioned(
      key: ValueKey('landing-feature-video-card-$slug'),
      top: y,
      left: x - width * .5,
      width: width,
      child: Transform.rotate(
        angle: angle,
        alignment: Alignment.topCenter,
        child: Transform.scale(
          scale: scale,
          alignment: Alignment.topCenter,
          child: !active
              ? ExcludeSemantics(
                  child: AspectRatio(
                    aspectRatio: 16 / 9,
                    child: Image.network(
                      'feature-videos/landing-$slug.webp',
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) =>
                          const ColoredBox(color: Color(0xffefefea)),
                    ),
                  ),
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
                                letterSpacing: -1.1,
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
      ),
    );
  }
}

class _Sketch extends CustomPainter {
  const _Sketch(this.position);
  final double position;
  @override
  void paint(Canvas canvas, Size size) {
    final phase = position % 1;
    final pulse = math.sin(phase * math.pi);
    if (pulse < .01) return;
    canvas.translate(size.width * .5, size.height * .45);
    canvas.rotate(phase * 1.6);
    final r = size.shortestSide * .112 * pulse;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 4
      ..color = const [
        Color(0xff7956ef),
        Color(0xff2774ff),
        Color(0xffff7917),
      ][position.floor() % 3];
    if (position.floor().isEven) {
      for (int i = 0; i < 4; i++) {
        canvas.drawLine(Offset(-r, 0), Offset(r, 0), paint);
        canvas.rotate(math.pi / 4);
      }
    } else {
      canvas.drawArc(
        Rect.fromCenter(center: Offset.zero, width: r, height: r * 2.3),
        0,
        5.7,
        false,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_Sketch old) => old.position != position;
}
