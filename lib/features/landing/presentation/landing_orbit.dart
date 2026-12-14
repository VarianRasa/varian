import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:varian/app/theme.dart';

import 'feature_guides.dart';
import 'landing_save_data.dart';

/// Only posters travel around the wordmark. The selected guide opens
/// its video using the same playback policy as the full gallery.
class LandingOrbit extends StatefulWidget {
  const LandingOrbit({super.key, required this.scroll, required this.id});
  final ScrollController scroll;
  final bool id;

  @override
  State<LandingOrbit> createState() => _LandingOrbitState();
}

class _LandingOrbitState extends State<LandingOrbit>
    with SingleTickerProviderStateMixin {
  static const _previews = [
    ('engage-activities', 0xffffb18c),
    ('embed-map', 0xffb9dafa),
    ('asset-library-local', 0xfff8d96d),
    ('charts', 0xffb8eafd),
    ('model3d', 0xffa5eaca),
    ('planning-nodes', 0xffffabab),
    ('media-cards', 0xffbdd6ff),
    ('freehand-drawing', 0xfffbea93),
    ('connectors', 0xffaeead8),
    ('drawing-studio', 0xffcebaff),
    ('frames-layers', 0xffffcf88),
    ('math-swatches', 0xffebbbef),
  ];
  late final _turn = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 90),
  );
  final _saveData = landingSaveDataEnabled();
  bool _reduce = true;
  String? _active;

  @override
  void initState() {
    super.initState();
    widget.scroll.addListener(_sync);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduce = !kIsWeb || _saveData || MediaQuery.disableAnimationsOf(context);
    _sync();
  }

  void _sync() {
    final visible =
        !widget.scroll.hasClients ||
        !widget.scroll.position.hasViewportDimension ||
        widget.scroll.offset < widget.scroll.position.viewportDimension;
    if (_reduce || !visible || _active != null) {
      _turn.stop();
    } else if (!_turn.isAnimating) {
      _turn.repeat();
    }
  }

  @override
  void dispose() {
    widget.scroll.removeListener(_sync);
    _turn.dispose();
    super.dispose();
  }

  Widget _preview(int index) {
    final (slug, tint) = _previews[index];
    final guide = featureGuides.firstWhere((g) => g.slug == slug);
    final title = guide.title.localize(widget.id);
    final selected = slug == _active;
    void open() => context.go('/docs/$slug');
    void highlight(bool value) {
      if (!value && !selected) return;
      setState(() => _active = value ? slug : null);
      _sync();
    }

    return RepaintBoundary(
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        onShowHoverHighlight: highlight,
        onShowFocusHighlight: highlight,
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              open();
              return null;
            },
          ),
        },
        child: GestureDetector(
          key: ValueKey('orbit-$slug'),
          onTap: open,
          child: Semantics(
            button: true,
            label: title,
            child: AnimatedScale(
              duration: AppMotion.durationFor(context, AppMotion.standard),
              scale: selected ? 1.23 : 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Color(tint),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x25000000),
                      offset: Offset(0, 10),
                      blurRadius: 20,
                    ),
                  ],
                ),
                child: ClipRect(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (kIsWeb && !_saveData)
                        Transform.scale(
                          scale: 1.85,
                          child: Image.network(
                            'feature-videos/landing-$slug.webp',
                            fit: BoxFit.cover,
                            color: Color(tint),
                            colorBlendMode: BlendMode.modulate,
                            errorBuilder: (_, _, _) => const Icon(
                              Icons.play_circle_outline,
                              color: AppTokens.exhibitInk,
                              size: 16,
                            ),
                          ),
                        )
                      else
                        const Icon(
                          Icons.play_circle_outline,
                          color: AppTokens.exhibitInk,
                          size: 16,
                        ),
                      if (selected)
                        ColoredBox(
                          color: AppTokens.exhibitInk.withValues(alpha: .8),
                          child: Padding(
                            padding: const EdgeInsets.all(6),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                '$title ↗',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 16,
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
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final w = box.maxWidth, h = box.maxHeight;
      final mobile = w < 720;
      final logo = math.min(w * (mobile ? .90 : .49), h * 1.24);
      return Stack(
        alignment: Alignment.center,
        children: [
          SizedBox(width: logo, child: const VarianWordmark(decorated: true)),
          Positioned(
            top: h * .5 + logo * .113 + (mobile ? 40 : 10),
            child: Text(
              widget.id
                  ? 'Kanvas, diagram, dan catatan.'
                  : 'Canvas, diagrams and notes.',
              style: const TextStyle(fontSize: 12, color: AppTokens.exhibitInk),
            ),
          ),
          for (int i = 0; i < _previews.length; i++)
            AnimatedBuilder(
              animation: _turn,
              child: _preview(i),
              builder: (context, child) {
                final a =
                    (i / _previews.length + _turn.value) * 2 * math.pi - .08;
                final depth = math.cos(a - 1);
                final size =
                    math.min(w * (mobile ? .217 : .104), h * .197) *
                    (1 + .38 * depth);
                final x = w * (.5 + (mobile ? .64 : .377) * math.cos(a));
                final y = h * (.5 + .373 * math.sin(a));
                return Positioned(
                  left: x - size / 2,
                  top: y - size * .3125,
                  width: size,
                  height: size * .625,
                  child: Transform.rotate(
                    angle: -.082 * math.cos(a * 5),
                    child: child,
                  ),
                );
              },
            ),
        ],
      );
    },
  );
}

class VarianWordmark extends StatelessWidget {
  const VarianWordmark({super.key, this.decorated = false});
  final bool decorated;
  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Varian',
    header: decorated,
    child: AspectRatio(
      aspectRatio: 6.6,
      child: CustomPaint(painter: _WordmarkPainter(decorated)),
    ),
  );
}

class _WordmarkPainter extends CustomPainter {
  const _WordmarkPainter(this.decorated);
  final bool decorated;

  @override
  void paint(Canvas c, Size size) {
    c.scale(size.width / 707, size.height / 100);
    final ink = Paint()..color = AppTokens.exhibitInk;
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    void line(Path p, int color, double thickness) {
      c.drawPath(
        p,
        pen
          ..color = Color(color)
          ..strokeWidth = thickness,
      );
    }

    void star(double x, double y, double radius) {
      c.save();
      c.translate(x, y);
      c.rotate(.19);
      for (int i = 0; i < 3; i++) {
        c.rotate(math.pi / 3);
        line(
          Path()
            ..moveTo(-radius, 0)
            ..lineTo(radius, 0),
          0xff7956ef,
          radius * .46,
        );
      }
      c.restore();
    }

    if (decorated) {
      star(351, -55, 25);
      star(196, 164, 17);
      line(
        Path()
          ..moveTo(445, 143)
          ..cubicTo(512, 175, 554, 50, 512, 89)
          ..cubicTo(483, 132, 677, 44, 644, -68),
        0xffff7917,
        7,
      );
      line(
        Path()
          ..moveTo(510, 109)
          ..quadraticBezierTo(580, 115, 687, 108),
        0xffffd51c,
        6,
      );
    }
    c.drawPath(
      Path()
        ..moveTo(0, 0)
        ..lineTo(38, 0)
        ..lineTo(69, 70)
        ..lineTo(101, 0)
        ..lineTo(138, 0)
        ..lineTo(89, 100)
        ..lineTo(49, 100)
        ..close(),
      ink,
    );
    void a(double x) {
      c.drawPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..moveTo(x, 100)
          ..relativeLineTo(50, -100)
          ..relativeLineTo(43, 0)
          ..relativeLineTo(50, 100)
          ..relativeLineTo(-37, 0)
          ..relativeLineTo(-8, -17)
          ..relativeLineTo(-54, 0)
          ..relativeLineTo(-8, 17)
          ..close()
          ..moveTo(x + 55, 60)
          ..lineTo(x + 71, 25)
          ..lineTo(x + 87, 60)
          ..close(),
        ink,
      );
    }

    a(100);
    c.drawPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..moveTo(248, 100)
        ..lineTo(248, 0)
        ..lineTo(333, 0)
        ..cubicTo(385, 0, 380, 58, 351, 64)
        ..lineTo(379, 100)
        ..lineTo(338, 100)
        ..lineTo(315, 69)
        ..lineTo(282, 69)
        ..lineTo(282, 100)
        ..close()
        ..moveTo(282, 23)
        ..lineTo(324, 23)
        ..cubicTo(344, 23, 344, 46, 324, 46)
        ..lineTo(282, 46)
        ..close(),
      ink,
    );
    c.drawRect(const Rect.fromLTWH(385, 0, 34, 100), ink);
    a(425);
    c.drawPath(
      Path()
        ..moveTo(573, 100)
        ..lineTo(573, 0)
        ..lineTo(610, 0)
        ..lineTo(673, 59)
        ..lineTo(673, 0)
        ..lineTo(707, 0)
        ..lineTo(707, 100)
        ..lineTo(671, 100)
        ..lineTo(607, 42)
        ..lineTo(607, 100)
        ..close(),
      ink,
    );
    if (decorated) {
      line(
        Path()
          ..moveTo(196, 0)
          ..cubicTo(238, -102, 155, -123, 91, 39)
          ..cubicTo(50, 151, 105, 186, 151, 132),
        0xff2375f6,
        8,
      );
      line(
        Path()
          ..moveTo(-64, 156)
          ..quadraticBezierTo(78, 118, 266, 107)
          ..quadraticBezierTo(104, 116, -49, 167),
        0xffffd51c,
        7,
      );
    }
  }

  @override
  bool shouldRepaint(_WordmarkPainter old) => old.decorated != decorated;
}
