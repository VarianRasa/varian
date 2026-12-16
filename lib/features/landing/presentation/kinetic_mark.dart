import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/localization/app_localizations.dart';
import 'package:varian/app/widgets/varian_logo.dart';

/// The orbit and the material share a coordinate system and camera. No
/// pointer or scroll event needs to rebuild the demo editor.
class KineticMark extends StatefulWidget {
  const KineticMark({
    super.key,
    required this.slide,
    required this.scroll,
    required this.label,
    required this.focusBottomInset,
  });
  final int slide;
  final ScrollController scroll;
  final String label;
  final double focusBottomInset;

  @override
  State<KineticMark> createState() => _KineticMarkState();
}

class _KineticMarkState extends State<KineticMark>
    with TickerProviderStateMixin {
  ui.FragmentShader? _shader;
  late final _spin = AnimationController.unbounded(vsync: this);
  late final _pitch = AnimationController.unbounded(vsync: this);
  late final _reveal = AnimationController(
    vsync: this,
    duration: AppMotion.settle,
  );
  double _angle = 0;
  bool _dragging = false;
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final program = await ui.FragmentProgram.fromAsset(
        'assets/shaders/varian.frag',
      );
      if (!mounted) return;
      setState(() => _shader = program.fragmentShader());
      _enter();
    } catch (error) {
      // The static brand mark stays available on renderers without shaders.
      debugPrint('Varian 3D preview unavailable: $error');
    }
  }

  void _enter() {
    if (MediaQuery.disableAnimationsOf(context)) {
      _reveal.value = 1;
    } else {
      _reveal.forward(from: 0);
    }
  }

  @override
  void didUpdateWidget(KineticMark oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.slide != widget.slide) {
      _angle = 0;
      _spin.value = 0;
      _pitch.value = 0;
      _enter();
    }
  }

  void _tilt(double x, double y) {
    if (_dragging || MediaQuery.disableAnimationsOf(context)) return;
    _spin.animateTo(
      _angle + x,
      duration: AppMotion.snappy,
      curve: AppMotion.smoothCurve,
    );
    _pitch.animateTo(
      y,
      duration: AppMotion.snappy,
      curve: AppMotion.smoothCurve,
    );
  }

  void _rotate(double delta) {
    _angle += delta;
    _spin.animateTo(
      _angle,
      duration: AppMotion.durationFor(context, AppMotion.snappy),
      curve: AppMotion.smoothCurve,
    );
  }

  @override
  void dispose() {
    _shader?.dispose();
    _spin.dispose();
    _pitch.dispose();
    _reveal.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    final shader = _shader;
    if (shader == null) {
      return const FractionallySizedBox(
        widthFactor: .42,
        heightFactor: .56,
        child: VarianBrandMark(),
      );
    }
    return Semantics(
      label: widget.label,
      onIncrease: () => _rotate(.45),
      onDecrease: () => _rotate(-.45),
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
              _rotate(-.45),
          const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
              _rotate(.45),
        },
        child: FocusableActionDetector(
          onShowFocusHighlight: (value) => setState(() => _focused = value),
          child: Stack(
            fit: StackFit.expand,
            children: [
              MouseRegion(
                cursor: _dragging
                    ? SystemMouseCursors.grabbing
                    : SystemMouseCursors.grab,
                onHover: (event) {
                  final size = context.size!;
                  _tilt(
                    (event.localPosition.dx / size.width - .5) * .74,
                    (event.localPosition.dy / size.height - .5) * .56,
                  );
                },
                onExit: (_) => _tilt(0, 0),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onHorizontalDragStart: (_) {
                    _spin.stop();
                    _angle = _spin.value;
                    setState(() => _dragging = true);
                  },
                  onHorizontalDragUpdate: (event) {
                    _angle +=
                        event.delta.dx * math.pi * 2 / context.size!.width;
                    _spin.value = _angle;
                  },
                  onHorizontalDragCancel: () =>
                      setState(() => _dragging = false),
                  onHorizontalDragEnd: (event) {
                    setState(() => _dragging = false);
                    if (!reduced) {
                      _rotate(
                        (event.velocity.pixelsPerSecond.dx * .00025).clamp(
                          -.65,
                          .65,
                        ),
                      );
                    }
                    _pitch.animateTo(
                      0,
                      duration: AppMotion.durationFor(
                        context,
                        AppMotion.standard,
                      ),
                    );
                  },
                  child: RepaintBoundary(
                    child: CustomPaint(
                      painter: _MarkPainter(
                        shader,
                        widget.slide,
                        _spin,
                        _pitch,
                        _reveal,
                        widget.scroll,
                        reduced,
                      ),
                    ),
                  ),
                ),
              ),
              if (_focused)
                IgnorePointer(
                  child: Container(
                    key: const ValueKey('tour-rotation-hint'),
                    margin: EdgeInsets.only(bottom: widget.focusBottomInset),
                    alignment: Alignment.bottomCenter,
                    decoration: BoxDecoration(
                      border: Border.all(
                        width: 2,
                        color: AppTokens.exhibitBlue,
                      ),
                    ),
                    child: ColoredBox(
                      color: AppTokens.exhibitPaper,
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        child: Text(
                          CreativeStudioLocalizations.of(context).isIndonesian
                              ? 'Gunakan panah kiri atau kanan untuk memutar'
                              : 'Use the left and right arrow keys to rotate',
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: AppTokens.exhibitInk),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MarkPainter extends CustomPainter {
  _MarkPainter(
    this.shader,
    this.slide,
    this.spin,
    this.pitch,
    this.reveal,
    this.scroll,
    this.reduced,
  ) : super(
        repaint: Listenable.merge([spin, pitch, reveal, if (!reduced) scroll]),
      );
  final ui.FragmentShader shader;
  final int slide;
  final Animation<double> spin, pitch, reveal;
  final ScrollController scroll;
  final bool reduced;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final progress =
        reduced || !scroll.hasClients || scroll.positions.length != 1
        ? 0.0
        : (scroll.offset / h).clamp(0.0, 1.0);
    if (progress == 1) return;
    final enter = reduced ? 1.0 : AppMotion.settleCurve.transform(reveal.value);
    final yaw = spin.value - .18 + progress * 1.45 + (1 - enter) * .95;
    final tilt = pitch.value + .08 + progress * .38;
    canvas.save();
    canvas.translate(w * .5, h * .5);
    final scale = (.91 + .09 * enter) * (1 - .32 * progress);
    canvas.scale(scale, scale);
    final shadow = Rect.fromCenter(
      center: Offset(0, h * .42),
      width: w * .59,
      height: h * .085,
    );
    canvas.drawOval(
      shadow,
      Paint()
        ..color = AppTokens.exhibitBlue.withValues(alpha: .24)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, h * .029),
    );
    canvas.drawOval(
      Rect.fromCenter(center: shadow.center, width: w * .35, height: h * .04),
      Paint()
        ..color = AppTokens.exhibitInk.withValues(alpha: .36)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, h * .015),
    );
    canvas.rotate(-.40 + .09 * math.sin(yaw));
    final path = Rect.fromCenter(
      center: Offset.zero,
      width: w * .965,
      height: h * (.258 + .07 * math.sin(tilt)),
    );
    void orbit(bool front) {
      final stroke = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.4, w * .0021);
      final start = front ? 0.0 : math.pi;
      final arc = Path()..addArc(path, start, math.pi);
      canvas.drawPath(arc, stroke..color = AppTokens.exhibitBlue);
      if (front) {
        canvas.drawPath(
          arc,
          stroke
            ..strokeWidth = math.max(.65, w * .0009)
            ..color = AppTokens.exhibitPaper,
        );
      }
      for (final fraction in [.1, .34, .75]) {
        final a = start + ((fraction + yaw * .065) % 1) * math.pi;
        final center = Offset(
          path.width / 2 * math.cos(a),
          path.height / 2 * math.sin(a),
        );
        final anchor = Rect.fromCenter(
          center: center,
          width: math.max(7, w * .014),
          height: math.max(7, w * .014),
        );
        canvas.drawRect(anchor, Paint()..color = AppTokens.exhibitPaper);
        canvas.drawRect(
          anchor,
          stroke
            ..strokeWidth = math.max(1.4, w * .0026)
            ..color = AppTokens.exhibitBlue,
        );
      }
    }

    orbit(false);
    canvas.rotate(.40 - .09 * math.sin(yaw));
    canvas.translate(-w * .5, -h * .5);
    shader
      ..setFloat(0, w)
      ..setFloat(1, h)
      ..setFloat(2, yaw)
      ..setFloat(3, tilt)
      ..setFloat(4, slide.toDouble());
    canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
    canvas.translate(w * .5, h * .5);
    canvas.rotate(-.40 + .09 * math.sin(yaw));
    orbit(true);
    canvas.rotate(.40 - .09 * math.sin(yaw));
    for (final (x, y, r) in [
      (-.425, .02, .05),
      (.082, -.306, .021),
      (.265, .287, .038),
    ]) {
      final center = Offset(
        w * (x + .026 * math.sin(yaw * 1.8)),
        h * (y + .035 * math.sin(tilt + yaw)),
      );
      final ball = Rect.fromCircle(center: center, radius: w * r);
      canvas.drawOval(
        ball,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomLeft,
            colors: [
              Colors.white,
              Colors.blueGrey,
              Colors.black,
              Colors.black,
              Colors.white,
              Colors.white,
              Colors.blueGrey,
            ],
            stops: [0, .2, .46, .53, .57, .8, 1],
          ).createShader(ball),
      );
      canvas.drawOval(
        ball,
        Paint()
          ..shader = RadialGradient(
            center: Alignment(x < 0 ? .60 : -.60, .14 * math.cos(yaw)),
            radius: .34,
            colors: [
              AppTokens.exhibitBlue,
              AppTokens.exhibitBlue.withValues(alpha: .0),
            ],
          ).createShader(ball),
      );
      canvas.drawOval(
        ball,
        Paint()
          ..shader = const RadialGradient(
            center: Alignment(-.16, -.17),
            radius: .60,
            colors: [
              Colors.white,
              Colors.transparent,
              Colors.transparent,
              Colors.black54,
              Colors.white,
              Colors.black54,
            ],
            stops: [0, .11, .48, .74, .91, 1],
          ).createShader(ball),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_MarkPainter old) =>
      old.slide != slide || old.reduced != reduced || old.shader != shader;
}
