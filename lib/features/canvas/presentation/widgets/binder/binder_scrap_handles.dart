import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/domain/models/binder_payload.dart';

import '../../../utils/hit_tester.dart';

const _anchors = {
  ResizeHandle.topLeft: Alignment.topLeft,
  ResizeHandle.topCenter: Alignment.topCenter,
  ResizeHandle.topRight: Alignment.topRight,
  ResizeHandle.centerRight: Alignment.centerRight,
  ResizeHandle.bottomRight: Alignment.bottomRight,
  ResizeHandle.bottomCenter: Alignment.bottomCenter,
  ResizeHandle.bottomLeft: Alignment.bottomLeft,
  ResizeHandle.centerLeft: Alignment.centerLeft,
  ResizeHandle.rotation: Alignment.topCenter,
};

Offset _rotate(Offset v, double angle) {
  final c = math.cos(angle);
  final s = math.sin(angle);
  return Offset(v.dx * c - v.dy * s, v.dx * s + v.dy * c);
}

/// The follower stays in spread coordinates, but can receive drags outside
/// the paper (for example, the rotation handle above an overhanging sticker).
class BinderScrapHandles extends StatefulWidget {
  const BinderScrapHandles({
    super.key,
    required this.link,
    required this.spreadKey,
    required this.page,
    required this.scrap,
    required this.zoom,
    required this.preview,
    required this.commit,
  });

  final LayerLink link;
  final GlobalKey spreadKey;
  final Size page;
  final BinderScrap scrap;
  final double zoom;
  final ValueChanged<BinderScrap?> preview;
  final ValueChanged<BinderScrap> commit;

  @override
  State<BinderScrapHandles> createState() => _BinderScrapHandlesState();
}

class _BinderScrapHandlesState extends State<BinderScrapHandles> {
  BinderScrap? _original;
  BinderScrap? _pending;
  Offset _start = Offset.zero;

  Offset _center(BinderScrap item) => Offset(
    (item.x + (item.side == BinderPageSide.right ? 1 : 0)) * widget.page.width,
    item.y * widget.page.height,
  );

  Offset _local(Offset global) =>
      (widget.spreadKey.currentContext!.findRenderObject() as RenderBox)
          .globalToLocal(global);

  void _update(ResizeHandle handle, Offset global) {
    final item = _original;
    if (item == null) return;
    final point = _local(global);
    final center = _center(item);
    if (handle == ResizeHandle.rotation) {
      final angle = (point - center).direction - (_start - center).direction;
      _pending = item.copyWith(
        rotation: item.rotation + math.atan2(math.sin(angle), math.cos(angle)),
      );
    } else {
      // Resize on the sticker's own axes, keeping the opposite anchor fixed.
      final a = _anchors[handle]!;
      final d = _rotate(point - _start, -item.rotation);
      final w = item.baseWidth * item.scale;
      final h = item.baseHeight * item.scale;
      var next = item;
      if (a.x != 0 && a.y != 0) {
        final ratio = 1 + (a.x * d.dx * w + a.y * d.dy * h) / (w * w + h * h);
        next = item.copyWith(scale: (item.scale * ratio).clamp(.4, 2.6));
      } else if (a.x != 0) {
        next = item.copyWith(
          baseWidth: ((w + a.x * d.dx) / item.scale).clamp(
            32.0,
            widget.page.width * 2,
          ),
        );
      } else {
        next = item.copyWith(
          baseHeight: ((h + a.y * d.dy) / item.scale).clamp(
            32.0,
            widget.page.height * 2,
          ),
        );
      }
      final shift = Offset(
        a.x * (next.baseWidth * next.scale - w) / 2,
        a.y * (next.baseHeight * next.scale - h) / 2,
      );
      final moved = center + _rotate(shift, item.rotation);
      final right = moved.dx >= widget.page.width;
      _pending = next.copyWith(
        side: right ? BinderPageSide.right : BinderPageSide.left,
        x: (moved.dx / widget.page.width - (right ? 1 : 0)).clamp(0.0, 1.0),
        y: (moved.dy / widget.page.height).clamp(0.0, 1.0),
      );
    }
    widget.preview(_pending);
  }

  void _finish(bool save) {
    if (_original == null) return;
    final result = _pending;
    _original = _pending = null;
    widget.preview(null);
    if (save && result != null) widget.commit(result);
  }

  @override
  Widget build(BuildContext context) {
    // The page stays light even when the canvas uses white blueprint ink.
    const palette = AppTokens.light;
    final item = widget.scrap;
    final unit = 1 / widget.zoom;
    final size = Size(
      item.baseWidth * item.scale,
      item.baseHeight * item.scale,
    );
    final stem = CanvasSelectionGeometry.rotationHandleDistance * unit;
    final pad = stem + 12 * unit;
    final rect = Offset(pad, pad) & size;
    final border = Border.all(
      color: palette.selection,
      width: CanvasSelectionGeometry.selectionOutlineStrokeWidth * unit,
    );

    Widget handle(ResizeHandle key, Alignment alignment) {
      final rotate = key == ResizeHandle.rotation;
      final location =
          alignment.withinRect(rect) - Offset(0, rotate ? stem : 0);
      final radius =
          (rotate
              ? CanvasSelectionGeometry.rotationHandleRadius
              : CanvasSelectionGeometry.selectionHandleRadius) *
          unit;
      final hit = rotate
          ? 24 * unit
          : math.min(22 * unit, math.max(radius * 2, size.shortestSide * .48));
      return Positioned.fromRect(
        rect: Rect.fromCenter(center: location, width: hit, height: hit),
        child: MouseRegion(
          cursor: CanvasHitTester.cursorForResizeHandle(
            key,
            rotationRadians: item.rotation,
          ),
          child: Listener(
            onPointerCancel: (_) => _finish(false),
            child: GestureDetector(
              key: ValueKey('binder-handle-${key.name}'),
              behavior: HitTestBehavior.opaque,
              dragStartBehavior: DragStartBehavior.down,
              onPanStart: (d) {
                _original = item;
                _start = _local(d.globalPosition);
              },
              onPanUpdate: (d) => _update(key, d.globalPosition),
              onPanEnd: (_) => _finish(true),
              onPanCancel: () => _finish(false),
              child: Center(
                child: Container(
                  width: radius * 2,
                  height: radius * 2,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: palette.handle,
                    border: Border.all(
                      color: palette.selection,
                      width:
                          CanvasSelectionGeometry.selectionHandleStrokeWidth *
                          unit,
                    ),
                  ),
                  child: rotate
                      ? Icon(
                          Icons.rotate_right,
                          size: radius * 1.6,
                          color: palette.selection,
                        )
                      : null,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Positioned(
      left: 0,
      top: 0,
      width: rect.right + pad,
      height: rect.bottom + pad,
      child: CompositedTransformFollower(
        link: widget.link,
        showWhenUnlinked: false,
        offset: _center(item) - rect.center,
        child: Transform.rotate(
          angle: item.rotation,
          child: Stack(
            children: [
              Positioned.fromRect(
                rect: rect,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(border: border),
                  ),
                ),
              ),
              Positioned(
                left: rect.center.dx - border.top.width / 2,
                top: rect.top - stem,
                width: border.top.width,
                height: stem,
                child: IgnorePointer(
                  child: ColoredBox(color: palette.selection),
                ),
              ),
              for (final entry in _anchors.entries)
                handle(entry.key, entry.value),
            ],
          ),
        ),
      ),
    );
  }
}
