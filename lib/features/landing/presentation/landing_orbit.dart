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
  String? _hovered;
  String? _focused;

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
    // A shared controller can briefly report multiple clients during route
    // transitions; reading position/offset then throws. Degrade to hidden.
    final single =
        widget.scroll.hasClients && widget.scroll.positions.length == 1;
    final visible =
        !single ||
        !widget.scroll.position.hasViewportDimension ||
        widget.scroll.offset < widget.scroll.position.viewportDimension;
    if (_reduce || !visible || _hovered != null || _focused != null) {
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
    final selected = slug == _hovered || slug == _focused;
    void open() => context.go('/docs/$slug');
    void highlight(bool value, {required bool focus}) {
      if (!mounted || (!value && (focus ? _focused : _hovered) != slug)) return;
      setState(() {
        if (focus) {
          _focused = value ? slug : null;
        } else {
          _hovered = value ? slug : null;
        }
      });
      _sync();
    }

    return RepaintBoundary(
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        onShowHoverHighlight: (value) => highlight(value, focus: false),
        onShowFocusHighlight: (value) => highlight(value, focus: true),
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
            child: _TiltPreview(
              selected: selected,
              slug: slug,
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
                      Align(
                        alignment: Alignment.bottomCenter,
                        child: FractionallySizedBox(
                          widthFactor: 1,
                          heightFactor: .31,
                          child: AnimatedOpacity(
                            duration: AppMotion.durationFor(
                              context,
                              AppMotion.hover,
                            ),
                            opacity: selected ? 1 : 0,
                            child: ColoredBox(
                              color: AppTokens.exhibitInk.withValues(alpha: .8),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 5,
                                  vertical: 2,
                                ),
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
      final base = math.min(w * (mobile ? .217 : .104), h * .197);
      return Stack(
        alignment: Alignment.center,
        children: [
          _InteractiveLogo(width: logo, mobile: mobile, id: widget.id),
          for (int i = 0; i < _previews.length; i++)
            Positioned.fill(
              child: AnimatedBuilder(
                animation: _turn,
                child: Center(
                  child: SizedBox(
                    width: base,
                    height: base * .625,
                    child: _preview(i),
                  ),
                ),
                builder: (context, child) {
                  final a =
                      (i / _previews.length + _turn.value) * 2 * math.pi - .08;
                  final scale = 1 + .38 * math.cos(a - 1);
                  return Transform(
                    alignment: Alignment.center,
                    transform: Matrix4.identity()
                      ..translateByDouble(
                        w * (mobile ? .64 : .377) * math.cos(a),
                        h * .373 * math.sin(a),
                        0,
                        1,
                      )
                      ..rotateZ(-.082 * math.cos(a * 5))
                      ..scaleByDouble(scale, scale, 1, 1),
                    child: child,
                  );
                },
              ),
            ),
        ],
      );
    },
  );
}

class _TiltPreview extends StatefulWidget {
  const _TiltPreview({
    required this.selected,
    required this.slug,
    required this.child,
  });
  final bool selected;
  final String slug;
  final Widget child;
  @override
  State<_TiltPreview> createState() => _TiltPreviewState();
}

class _TiltPreviewState extends State<_TiltPreview> {
  Offset _target = Offset.zero;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    void press(bool value) {
      if (!reduce && _pressed != value) setState(() => _pressed = value);
    }

    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (_) => press(true),
      onPointerUp: (_) => press(false),
      onPointerCancel: (_) => press(false),
      child: MouseRegion(
        onHover: reduce
            ? null
            : (event) {
                final size = context.size!;
                final p = event.localPosition;
                setState(
                  () => _target = Offset(
                    2 * p.dx / size.width - 1,
                    2 * p.dy / size.height - 1,
                  ),
                );
              },
        onExit: (_) => setState(() => _target = Offset.zero),
        child: TweenAnimationBuilder<Offset>(
          duration: AppMotion.durationFor(context, AppMotion.hover),
          curve: const Cubic(.23, 1, .32, 1),
          tween: Tween(end: reduce ? Offset.zero : _target),
          child: AnimatedScale(
            duration: AppMotion.durationFor(context, AppMotion.standard),
            curve: Curves.easeOutCubic,
            scale: reduce
                ? 1
                : _pressed
                ? .97
                : widget.selected
                ? 1.23
                : 1,
            child: widget.child,
          ),
          builder: (context, p, child) => Transform(
            key: ValueKey('tilt-${widget.slug}'),
            alignment: Alignment.center,
            transformHitTests: false,
            transform: Matrix4.identity()
              ..setEntry(3, 2, -.002)
              ..rotateX(p.dy * .30)
              ..rotateY(-p.dx * .30),
            child: child,
          ),
        ),
      ),
    );
  }
}

class _InteractiveLogo extends StatefulWidget {
  const _InteractiveLogo({
    required this.width,
    required this.mobile,
    required this.id,
  });
  final double width;
  final bool mobile;
  final bool id;
  @override
  State<_InteractiveLogo> createState() => _InteractiveLogoState();
}

class _InteractiveLogoState extends State<_InteractiveLogo> {
  Offset _pointer = Offset.zero;
  bool _inside = false;

  @override
  Widget build(BuildContext context) {
    final w = widget.width;
    final reduce = MediaQuery.disableAnimationsOf(context);
    final height = w * .5 + 80;
    return SizedBox(
      width: w * 1.28,
      height: height,
      child: MouseRegion(
        onHover: reduce
            ? null
            : (e) {
                final relative =
                    e.localPosition - context.size!.center(Offset.zero);
                setState(() {
                  _pointer = relative * (707 / w);
                  _inside = true;
                });
              },
        onExit: (_) => setState(() => _inside = false),
        child: RepaintBoundary(
          child: TweenAnimationBuilder<Offset>(
            tween: Tween(end: _pointer),
            curve: Curves.easeOutCubic,
            duration: AppMotion.durationFor(context, AppMotion.hover),
            builder: (context, p, _) => TweenAnimationBuilder<double>(
              duration: AppMotion.durationFor(context, AppMotion.standard),
              tween: Tween(end: _inside && !reduce ? 1 : 0),
              builder: (context, amount, _) {
                final captionY = w * .113 + (widget.mobile ? 40 : 10);
                final near =
                    (1 -
                            (p * (w / 707) - Offset(0, captionY + 7)).distance /
                                115)
                        .clamp(0.0, 1.0) *
                    amount;
                return Stack(
                  alignment: Alignment.center,
                  clipBehavior: Clip.none,
                  children: [
                    SizedBox(
                      width: w,
                      child: Semantics(
                        label: 'Varian',
                        header: true,
                        child: AspectRatio(
                          aspectRatio: 6.6,
                          child: CustomPaint(
                            painter: _WordmarkPainter(
                              true,
                              pointer: p,
                              amount: amount,
                            ),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      top: height * .5 + captionY,
                      child: Transform.scale(
                        scale: 1 + .09 * near,
                        child: Text(
                          widget.id
                              ? 'Kanvas, diagram, dan catatan.'
                              : 'Canvas, diagrams and notes.',
                          style: TextStyle(
                            fontSize: 12,
                            color: Color.lerp(
                              AppTokens.exhibitInk,
                              AppTokens.exhibitBlue,
                              near,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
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
  const _WordmarkPainter(
    this.decorated, {
    this.pointer = Offset.zero,
    this.amount = 0,
  });
  final Offset pointer;
  final double amount;
  final bool decorated;

  @override
  void paint(Canvas c, Size size) {
    c.scale(size.width / 707, size.height / 100);
    final point = pointer + const Offset(353.5, 50);
    double proximity(Offset center, double range) {
      final t = (1 - (point - center).distance / range).clamp(0.0, 1.0);
      return amount * t * t * (3 - 2 * t);
    }

    final ink = Paint();
    void letter(Path path, Paint paint) {
      final center = path.getBounds().center;
      final lift = proximity(center, 128);
      c.save();
      c.translate(0, -12 * lift);
      paint.color = Color.lerp(
        AppTokens.exhibitInk,
        AppTokens.exhibitBlue,
        lift,
      )!;
      c.drawPath(path, paint);
      c.restore();
    }

    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    void line(Path p, int color, double thickness) {
      final pull = proximity(p.getBounds().center, 220);
      c.save();
      c.translate(pointer.dx * .026 * pull, pointer.dy * .075 * pull);
      c.drawPath(
        p,
        pen
          ..color = Color(color)
          ..strokeWidth = thickness * (1 + .32 * pull),
      );
      c.restore();
    }

    void star(double x, double y, double radius) {
      c.save();
      c.translate(x, y);
      final spin = proximity(Offset(x, y), 130);
      c.rotate(.19 + spin * 1.45);
      c.scale(1 + spin * .33);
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
    letter(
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
      letter(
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
    letter(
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
    letter(Path()..addRect(const Rect.fromLTWH(385, 0, 34, 100)), ink);
    a(425);
    letter(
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
  bool shouldRepaint(_WordmarkPainter old) =>
      old.decorated != decorated ||
      old.pointer != pointer ||
      old.amount != amount;
}
