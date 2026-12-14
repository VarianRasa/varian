import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:varian/app/theme.dart';

/// Close over the old section, switch underneath, then reveal the new one.
/// The overlay owns its animation so a route change can dispose the landing.
void revealLandingDestination(BuildContext context, VoidCallback navigate) {
  final duration = AppMotion.durationFor(context, AppMotion.settle);
  if (duration == Duration.zero) {
    navigate();
    return;
  }
  late final OverlayEntry entry;
  var switched = false;
  entry = OverlayEntry(
    builder: (_) => Positioned.fill(
      child: AbsorbPointer(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: duration * 2,
          onEnd: () {
            entry.remove();
            entry.dispose();
          },
          builder: (context, t, _) {
            if (!switched && t >= .44) {
              switched = true;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                navigate();
              });
            }
            final opening = ((t - .5).abs() - .075).clamp(0.0, .425) / .425;
            return CustomPaint(
              painter: _Iris(Curves.easeInOutSine.transform(opening)),
            );
          },
        ),
      ),
    ),
  );
  Overlay.of(context, rootOverlay: true).insert(entry);
}

class _Iris extends CustomPainter {
  const _Iris(this.opening);
  final double opening;
  @override
  void paint(Canvas canvas, Size size) {
    final hole = Rect.fromCenter(
      center: size.center(Offset.zero),
      width: size.longestSide * 1.55 * opening,
      height: size.longestSide * 1.32 * opening,
    );
    final mask = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addOval(hole);
    canvas.drawPath(mask, Paint()..color = const Color(0xff161616));
    if (opening > 0) {
      canvas.drawOval(
        hole,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 7
          ..color = const Color(0xff636363),
      );
    }
  }

  @override
  bool shouldRepaint(_Iris old) => old.opening != opening;
}

class LandingTrail extends StatefulWidget {
  const LandingTrail({super.key, required this.child});
  final Widget child;
  @override
  State<LandingTrail> createState() => _LandingTrailState();
}

class _LandingTrailState extends State<LandingTrail>
    with SingleTickerProviderStateMixin {
  static const _lifetime = Duration(milliseconds: 1000);
  final _points = <(Offset, int)>[];
  final _clock = Stopwatch()..start();
  late final AnimationController _fade;

  @override
  void initState() {
    super.initState();
    _fade = AnimationController(vsync: this, duration: _lifetime);
  }

  void _move(PointerHoverEvent event) {
    final now = _clock.elapsedMilliseconds;
    _points.removeWhere((p) => now - p.$2 >= _lifetime.inMilliseconds);
    if (_points.isNotEmpty &&
        (event.localPosition - _points.last.$1).distance > 180) {
      _points.clear();
    }
    // Sample fast mice by time so the tail lasts equally long across devices.
    if (_points.length > 1 && now - _points[_points.length - 2].$2 < 6) {
      _points.removeLast();
    }
    if (_points.length >= 180) _points.removeAt(0);
    _points.add((event.localPosition, now));
    _fade.forward(from: 0);
  }

  @override
  void dispose() {
    _fade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return widget.child;
    return MouseRegion(
      onHover: _move,
      onExit: (_) => _points.clear(),
      child: Stack(
        fit: StackFit.expand,
        children: [
          widget.child,
          IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: _TrailPainter(_points, _clock, _fade),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TrailPainter extends CustomPainter {
  _TrailPainter(this.points, this.clock, Animation<double> fade)
    : super(repaint: fade);
  final List<(Offset, int)> points;
  final Stopwatch clock;
  static const colors = [
    Color(0xff2774ff),
    Color(0xff7956ef),
    Color(0xffff7917),
    Color(0xffffd51c),
    Color(0xff2774ff),
  ];
  @override
  void paint(Canvas canvas, Size size) {
    final now = clock.elapsedMilliseconds;
    final paint = Paint()..strokeCap = StrokeCap.round;
    for (int i = 1; i < points.length; i++) {
      final (point, time) = points[i];
      final strength =
          1 - (now - time) / _LandingTrailState._lifetime.inMilliseconds;
      if (strength <= 0) continue;
      final hue = time / 135 % 4;
      final color = Color.lerp(
        colors[hue.floor()],
        colors[hue.ceil()],
        hue % 1,
      )!;
      paint
        ..color = color.withValues(alpha: math.min(1, strength * 1.25))
        ..strokeWidth = 1 + 3 * strength;
      canvas.drawLine(points[i - 1].$1, point, paint);
    }
  }

  @override
  bool shouldRepaint(_TrailPainter old) => old.points != points;
}
