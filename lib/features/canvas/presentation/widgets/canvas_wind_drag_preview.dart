import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

/// Wraps a drag-and-drop `feedback` widget with damped pendulum physics so
/// carried shapes, notes, cards, and charts sway naturally in the wind as the
/// user moves the pointer across the canvas, then settle smoothly when paused.
///
/// Respects [MediaQuery.disableAnimationsOf] by keeping the preview static.
class CanvasWindDragPreview extends StatefulWidget {
  final Widget child;

  /// Anchor offset relative to the pointer position. Defaults to centering the
  /// top-middle of the carried item slightly beneath the cursor tip.
  final Offset offset;

  const CanvasWindDragPreview({
    super.key,
    required this.child,
    this.offset = Offset.zero,
  });

  @override
  State<CanvasWindDragPreview> createState() => _CanvasWindDragPreviewState();
}

class _CanvasWindDragPreviewState extends State<CanvasWindDragPreview>
    with SingleTickerProviderStateMixin {
  Ticker? _ticker;
  Duration _lastElapsed = Duration.zero;
  Offset? _lastPointerPos;
  Offset _accumulatedDelta = Offset.zero;

  // Damped pendulum state (roll around Z, pitch around X, subtle trailing lag).
  double _angleZ = 0.0;
  double _velZ = 0.0;
  double _angleX = 0.0;
  double _velX = 0.0;
  double _lagX = 0.0;
  double _lagY = 0.0;

  @override
  void initState() {
    super.initState();
    GestureBinding.instance.pointerRouter.addGlobalRoute(_handlePointerEvent);
    _ticker = createTicker(_onTick)..start();
  }

  void _handlePointerEvent(PointerEvent event) {
    if (event is PointerMoveEvent) {
      if (_lastPointerPos != null) {
        _accumulatedDelta += event.position - _lastPointerPos!;
      } else {
        _accumulatedDelta += event.delta;
      }
      _lastPointerPos = event.position;
    } else if (event is PointerHoverEvent) {
      _lastPointerPos = event.position;
    }
  }

  void _onTick(Duration elapsed) {
    if (!mounted) return;
    final dt = _lastElapsed == Duration.zero
        ? (1.0 / 60.0)
        : ((elapsed - _lastElapsed).inMicroseconds / 1000000.0).clamp(
            0.004,
            0.05,
          );
    _lastElapsed = elapsed;

    final delta = _accumulatedDelta;
    _accumulatedDelta = Offset.zero;

    if (MediaQuery.disableAnimationsOf(context)) {
      if (_angleZ != 0 || _angleX != 0 || _lagX != 0 || _lagY != 0) {
        setState(() {
          _angleZ = 0;
          _angleX = 0;
          _lagX = 0;
          _lagY = 0;
        });
      }
      return;
    }

    final vx = (delta.dx / dt).clamp(-2600.0, 2600.0);
    final vy = (delta.dy / dt).clamp(-2600.0, 2600.0);

    // Moving right pushes the bottom edge left (positive Z roll from top pivot),
    // mimicking paper/card inertia suspended from the pointer.
    final targetZ = (-vx * 0.00024).clamp(-0.34, 0.34);
    final targetX = (vy * 0.00018).clamp(-0.24, 0.24);
    final targetLagX = (-vx * 0.0045).clamp(-10.0, 10.0);
    final targetLagY = (-vy * 0.0038).clamp(-8.0, 8.0);

    const stiffness = 115.0;
    const damping = 12.5;

    final accelZ = stiffness * (targetZ - _angleZ) - damping * _velZ;
    _velZ += accelZ * dt;
    _angleZ += _velZ * dt;

    final accelX = stiffness * (targetX - _angleX) - damping * _velX;
    _velX += accelX * dt;
    _angleX += _velX * dt;

    final lagLerp = 1.0 - math.exp(-10.0 * dt);
    _lagX += (targetLagX - _lagX) * lagLerp;
    _lagY += (targetLagY - _lagY) * lagLerp;

    if (mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    GestureBinding.instance.pointerRouter.removeGlobalRoute(
      _handlePointerEvent,
    );
    _ticker?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final transform = Matrix4.identity()
      ..setEntry(3, 2, 0.0022)
      ..translateByDouble(
        widget.offset.dx + _lagX,
        widget.offset.dy + _lagY,
        0.0,
        1.0,
      )
      ..rotateZ(_angleZ)
      ..rotateX(_angleX);

    return IgnorePointer(
      child: Material(
        color: Colors.transparent,
        child: Transform(
          alignment: Alignment.topCenter,
          transform: transform,
          child: widget.child,
        ),
      ),
    );
  }
}
