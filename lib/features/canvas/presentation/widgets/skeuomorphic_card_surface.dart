import 'package:flutter/material.dart';
import 'package:varian/app/theme.dart';

/// Adds live cursor-reactive 3D tilt, specular sheen sweep, dynamic elevation
/// shadow, and tactile press detent to interactive non-diagram canvas cards
/// (Link, Audio, Video, File, Map, Math).
///
/// Respects [MediaQuery.disableAnimationsOf] by disabling perspective motion.
class SkeuomorphicCardSurface extends StatefulWidget {
  final Widget child;
  final bool selected;
  final double borderRadius;
  final double maxTiltRadians;
  final bool enabled;

  const SkeuomorphicCardSurface({
    super.key,
    required this.child,
    this.selected = false,
    this.borderRadius = 12.0,
    this.maxTiltRadians = 0.085,
    this.enabled = true,
  });

  @override
  State<SkeuomorphicCardSurface> createState() =>
      _SkeuomorphicCardSurfaceState();
}

class _SkeuomorphicCardSurfaceState extends State<SkeuomorphicCardSurface> {
  bool _hovered = false;
  bool _pressed = false;
  Offset _normalizedPointer = Offset.zero;

  void _updatePointer(PointerEvent event) {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize || box.size.isEmpty) return;
    final local = box.globalToLocal(event.position);
    final nx = ((local.dx / box.size.width) * 2.0 - 1.0).clamp(-1.0, 1.0);
    final ny = ((local.dy / box.size.height) * 2.0 - 1.0).clamp(-1.0, 1.0);
    if ((nx - _normalizedPointer.dx).abs() > 0.02 ||
        (ny - _normalizedPointer.dy).abs() > 0.02) {
      setState(() => _normalizedPointer = Offset(nx, ny));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    final disableMotion = MediaQuery.disableAnimationsOf(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final tokens = context.appTokens;
    final duration = disableMotion
        ? Duration.zero
        : const Duration(milliseconds: 160);

    final tiltY = disableMotion || !_hovered
        ? 0.0
        : -_normalizedPointer.dx * widget.maxTiltRadians;
    final tiltX = disableMotion || !_hovered
        ? 0.0
        : _normalizedPointer.dy * widget.maxTiltRadians;
    final scale = disableMotion
        ? 1.0
        : _pressed
        ? 0.985
        : _hovered
        ? 1.018
        : 1.0;
    final liftY = disableMotion
        ? 0.0
        : _pressed
        ? 1.0
        : _hovered
        ? -2.5
        : 0.0;

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onHover: _updatePointer,
      onExit: (_) => setState(() {
        _hovered = false;
        _pressed = false;
        _normalizedPointer = Offset.zero;
      }),
      child: Listener(
        onPointerDown: (_) => setState(() => _pressed = true),
        onPointerUp: (_) => setState(() => _pressed = false),
        onPointerCancel: (_) => setState(() => _pressed = false),
        child: TweenAnimationBuilder<Offset>(
          tween: Tween<Offset>(end: Offset(tiltX, tiltY)),
          duration: duration,
          curve: Curves.easeOutCubic,
          builder: (context, angles, child) {
            return AnimatedContainer(
              duration: duration,
              curve: AppMotion.snappyCurve,
              transformAlignment: Alignment.center,
              transform: Matrix4.identity()
                ..setEntry(3, 2, 0.0016)
                ..translateByDouble(0.0, liftY, 0.0, 1.0)
                ..rotateX(angles.dx)
                ..rotateY(angles.dy)
                ..scaleByDouble(scale, scale, 1.0, 1.0),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(widget.borderRadius),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF060B16).withValues(
                      alpha: _hovered || widget.selected
                          ? (isDark ? 0.46 : 0.20)
                          : (isDark ? 0.30 : 0.10),
                    ),
                    blurRadius: _hovered
                        ? 22
                        : widget.selected
                        ? 16
                        : 10,
                    offset: Offset(
                      -angles.dy * 18.0,
                      _pressed
                          ? 2
                          : _hovered
                          ? 10
                          : 5,
                    ),
                  ),
                ],
              ),
              child: child,
            );
          },
          child: Stack(
            fit: StackFit.passthrough,
            children: [
              widget.child,
              // Subtle sliding specular highlight sheen responding to cursor angle.
              if (_hovered && !disableMotion)
                Positioned.fill(
                  child: IgnorePointer(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(widget.borderRadius),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: RadialGradient(
                            center: Alignment(
                              _normalizedPointer.dx * 0.7,
                              _normalizedPointer.dy * 0.7,
                            ),
                            radius: 0.95,
                            colors: [
                              (isDark ? tokens.text : Colors.white).withValues(
                                alpha: isDark ? 0.12 : 0.24,
                              ),
                              Colors.transparent,
                            ],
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
    );
  }
}
