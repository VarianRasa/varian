import 'dart:math' as math;
import 'dart:ui';
import '../../../domain/models/node.dart';
import '../../../domain/models/node_payload.dart';
import 'hit_tester.dart';

class SnapResult {
  final double dx;
  final double dy;
  final List<SnapGuide> guides;

  const SnapResult({
    required this.dx,
    required this.dy,
    this.guides = const [],
  });
}

class ResizeSnapResult {
  final Rect rect;
  final List<SnapGuide> guides;

  const ResizeSnapResult({required this.rect, this.guides = const []});
}

class SnapGuide {
  final bool isVertical;
  final double position;

  /// Optional finite segment bounds along the guide axis (start..end).
  /// When null, the painter spans the visible viewport bounds.
  final double? start;
  final double? end;

  /// World-space alignment anchor intersections where crisp `x` markers render
  /// along the guide (matching Figma's frame & object smart guides).
  final List<Offset> markers;

  const SnapGuide({
    required this.isVertical,
    required this.position,
    this.start,
    this.end,
    this.markers = const [],
  });
}

class SnapEngine {
  static const double snapThreshold = 5.0;
  static const double _matchEpsilon = 0.6;

  static SnapResult calculateSnap({
    required Rect targetRect,
    required List<CanvasNode> otherNodes,
    double gridSpacing = 0.0,
    double threshold = snapThreshold,
  }) {
    final safeThreshold = threshold.clamp(1.0, 24.0);
    double? bestDx;
    double bestDxAbs = safeThreshold;
    double? bestDy;
    double bestDyAbs = safeThreshold;

    final tXEdges = [targetRect.left, targetRect.center.dx, targetRect.right];
    final tYEdges = [targetRect.top, targetRect.center.dy, targetRect.bottom];

    // Prioritize enclosing frames first so items inside a Frame snap cleanly
    // to frame boundaries and center axes just like Figma.
    final candidates = _prioritizedCandidates(targetRect, otherNodes);

    for (final node in candidates) {
      final o = node.bounds;
      final oXEdges = [o.left, o.center.dx, o.right];
      final oYEdges = [o.top, o.center.dy, o.bottom];

      for (final tx in tXEdges) {
        for (final ox in oXEdges) {
          final d = ox - tx;
          if (d.abs() < bestDxAbs) {
            bestDx = d;
            bestDxAbs = d.abs();
          }
        }
      }

      for (final ty in tYEdges) {
        for (final oy in oYEdges) {
          final d = oy - ty;
          if (d.abs() < bestDyAbs) {
            bestDy = d;
            bestDyAbs = d.abs();
          }
        }
      }
    }

    final sdx = bestDx ?? 0.0;
    final sdy = bestDy ?? 0.0;
    final snappedRect = targetRect.shift(Offset(sdx, sdy));
    final guides = collectAlignmentGuides(
      snappedRect: snappedRect,
      otherNodes: candidates,
      includeVertical: bestDx != null,
      includeHorizontal: bestDy != null,
    );

    return SnapResult(dx: sdx, dy: sdy, guides: guides);
  }

  /// Snaps active moving edge(s) during a resize or shape-creation gesture
  /// against enclosing Frame edges/center and nearby sibling nodes, emitting
  /// Figma-style bounded guides with `x` intersection markers.
  static ResizeSnapResult calculateResizeSnap({
    required Rect rect,
    required ResizeHandle handle,
    required List<CanvasNode> otherNodes,
    double threshold = snapThreshold,
    double minimumSize = 10.0,
  }) {
    final safeThreshold = threshold.clamp(1.0, 24.0);
    final movesLeft =
        handle == ResizeHandle.topLeft ||
        handle == ResizeHandle.centerLeft ||
        handle == ResizeHandle.bottomLeft;
    final movesRight =
        handle == ResizeHandle.topRight ||
        handle == ResizeHandle.centerRight ||
        handle == ResizeHandle.bottomRight;
    final movesTop =
        handle == ResizeHandle.topLeft ||
        handle == ResizeHandle.topCenter ||
        handle == ResizeHandle.topRight;
    final movesBottom =
        handle == ResizeHandle.bottomLeft ||
        handle == ResizeHandle.bottomCenter ||
        handle == ResizeHandle.bottomRight;

    final candidates = _prioritizedCandidates(rect, otherNodes);

    double left = rect.left;
    double right = rect.right;
    double top = rect.top;
    double bottom = rect.bottom;
    var snappedX = false;
    var snappedY = false;

    if (movesLeft || movesRight) {
      double? bestDelta;
      double bestAbs = safeThreshold;
      final activeEdge = movesLeft ? left : right;
      for (final node in candidates) {
        final o = node.bounds;
        for (final ox in [o.left, o.center.dx, o.right]) {
          final d = ox - activeEdge;
          if (d.abs() < bestAbs) {
            bestAbs = d.abs();
            bestDelta = d;
          }
        }
      }
      if (bestDelta != null) {
        if (movesLeft && (right - (left + bestDelta)) >= minimumSize) {
          left += bestDelta;
          snappedX = true;
        } else if (movesRight && ((right + bestDelta) - left) >= minimumSize) {
          right += bestDelta;
          snappedX = true;
        }
      }
    }

    if (movesTop || movesBottom) {
      double? bestDelta;
      double bestAbs = safeThreshold;
      final activeEdge = movesTop ? top : bottom;
      for (final node in candidates) {
        final o = node.bounds;
        for (final oy in [o.top, o.center.dy, o.bottom]) {
          final d = oy - activeEdge;
          if (d.abs() < bestAbs) {
            bestAbs = d.abs();
            bestDelta = d;
          }
        }
      }
      if (bestDelta != null) {
        if (movesTop && (bottom - (top + bestDelta)) >= minimumSize) {
          top += bestDelta;
          snappedY = true;
        } else if (movesBottom && ((bottom + bestDelta) - top) >= minimumSize) {
          bottom += bestDelta;
          snappedY = true;
        }
      }
    }

    final snappedRect = Rect.fromLTRB(left, top, right, bottom);
    final guides = collectAlignmentGuides(
      snappedRect: snappedRect,
      otherNodes: candidates,
      includeVertical: snappedX,
      includeHorizontal: snappedY,
    );
    return ResizeSnapResult(rect: snappedRect, guides: guides);
  }

  /// Collects ALL simultaneously aligned vertical & horizontal snap guides for
  /// [snappedRect] against [otherNodes] (e.g. left edge + center + right edge
  /// inside a parent Frame at the same time), with bounded span and `x` markers.
  static List<SnapGuide> collectAlignmentGuides({
    required Rect snappedRect,
    required List<CanvasNode> otherNodes,
    bool includeVertical = true,
    bool includeHorizontal = true,
  }) {
    final guides = <SnapGuide>[];

    if (includeVertical) {
      final verticalBuckets = <double, _GuideAccumulator>{};
      final tXAnchors = <(double, bool)>[
        (snappedRect.left, false),
        (snappedRect.center.dx, true),
        (snappedRect.right, false),
      ];

      for (final (tx, tIsCenter) in tXAnchors) {
        for (final node in otherNodes) {
          if (!node.visible) continue;
          final o = node.bounds;
          final oXAnchors = <(double, bool)>[
            (o.left, false),
            (o.center.dx, true),
            (o.right, false),
          ];
          for (final (ox, oIsCenter) in oXAnchors) {
            if ((ox - tx).abs() > _matchEpsilon) continue;
            final key = _bucketKey(verticalBuckets, ox);
            final acc = verticalBuckets.putIfAbsent(
              key,
              () => _GuideAccumulator(ox),
            );
            acc.expandSpan(snappedRect.top, snappedRect.bottom);
            acc.expandSpan(o.top, o.bottom);

            // Target item intersections
            if (tIsCenter) {
              acc.addMarker(Offset(ox, snappedRect.center.dy));
            } else {
              acc.addMarker(Offset(ox, snappedRect.top));
              acc.addMarker(Offset(ox, snappedRect.bottom));
            }
            // Reference node / parent frame intersections
            acc.addMarker(Offset(ox, o.top));
            acc.addMarker(Offset(ox, o.bottom));
            if (oIsCenter && !tIsCenter) {
              acc.addMarker(Offset(ox, o.center.dy));
            }
          }
        }
      }

      for (final acc in verticalBuckets.values) {
        guides.add(
          SnapGuide(
            isVertical: true,
            position: acc.position,
            start: acc.minSpan,
            end: acc.maxSpan,
            markers: acc.markers,
          ),
        );
      }
    }

    if (includeHorizontal) {
      final horizontalBuckets = <double, _GuideAccumulator>{};
      final tYAnchors = <(double, bool)>[
        (snappedRect.top, false),
        (snappedRect.center.dy, true),
        (snappedRect.bottom, false),
      ];

      for (final (ty, tIsCenter) in tYAnchors) {
        for (final node in otherNodes) {
          if (!node.visible) continue;
          final o = node.bounds;
          final oYAnchors = <(double, bool)>[
            (o.top, false),
            (o.center.dy, true),
            (o.bottom, false),
          ];
          for (final (oy, oIsCenter) in oYAnchors) {
            if ((oy - ty).abs() > _matchEpsilon) continue;
            final key = _bucketKey(horizontalBuckets, oy);
            final acc = horizontalBuckets.putIfAbsent(
              key,
              () => _GuideAccumulator(oy),
            );
            acc.expandSpan(snappedRect.left, snappedRect.right);
            acc.expandSpan(o.left, o.right);

            if (tIsCenter) {
              acc.addMarker(Offset(snappedRect.center.dx, oy));
            } else {
              acc.addMarker(Offset(snappedRect.left, oy));
              acc.addMarker(Offset(snappedRect.right, oy));
            }
            acc.addMarker(Offset(o.left, oy));
            acc.addMarker(Offset(o.right, oy));
            if (oIsCenter && !tIsCenter) {
              acc.addMarker(Offset(o.center.dx, oy));
            }
          }
        }
      }

      for (final acc in horizontalBuckets.values) {
        guides.add(
          SnapGuide(
            isVertical: false,
            position: acc.position,
            start: acc.minSpan,
            end: acc.maxSpan,
            markers: acc.markers,
          ),
        );
      }
    }

    return guides;
  }

  static List<CanvasNode> _prioritizedCandidates(
    Rect targetRect,
    List<CanvasNode> otherNodes,
  ) {
    final visible = otherNodes.where((n) => n.visible).toList(growable: false);
    final enclosingFrames = <CanvasNode>[];
    final rest = <CanvasNode>[];
    for (final node in visible) {
      if (node.type == NodeType.frame &&
          node.payload is FramePayload &&
          node.bounds.inflate(snapThreshold * 2).overlaps(targetRect)) {
        enclosingFrames.add(node);
      } else {
        rest.add(node);
      }
    }
    enclosingFrames.sort(
      (a, b) => (a.width * a.height).compareTo(b.width * b.height),
    );
    return [...enclosingFrames, ...rest];
  }

  static double _bucketKey(Map<double, _GuideAccumulator> buckets, double pos) {
    for (final existing in buckets.keys) {
      if ((existing - pos).abs() <= _matchEpsilon) return existing;
    }
    return pos;
  }
}

class _GuideAccumulator {
  final double position;
  double minSpan = double.infinity;
  double maxSpan = double.negativeInfinity;
  final List<Offset> markers = [];

  _GuideAccumulator(this.position);

  void expandSpan(double a, double b) {
    final lo = math.min(a, b);
    final hi = math.max(a, b);
    if (lo < minSpan) minSpan = lo;
    if (hi > maxSpan) maxSpan = hi;
  }

  void addMarker(Offset point) {
    for (final existing in markers) {
      if ((existing - point).distance <= 1.2) return;
    }
    markers.add(point);
  }
}

class SpacingMeasurement {
  final bool isVertical;
  final Offset a;
  final Offset b;
  final double distance;

  const SpacingMeasurement({
    required this.isVertical,
    required this.a,
    required this.b,
    required this.distance,
  });
}

class SpacingEngine {
  static const double alignTolerance = 3.0;
  static const double gapTolerance = 1.0;
  static const double snapThreshold = 8.0;

  static List<SpacingMeasurement> calculateMeasurements({
    required Rect targetRect,
    required List<CanvasNode> otherNodes,
    bool altHeld = false,
  }) {
    if (!altHeld || otherNodes.isEmpty) return const [];
    final ms = <SpacingMeasurement>[];
    for (final n in otherNodes) {
      if (!n.visible) continue;
      final o = n.bounds;
      if ((o.center.dy - targetRect.center.dy).abs() < 100) {
        if (o.right < targetRect.left) {
          ms.add(
            SpacingMeasurement(
              isVertical: false,
              a: Offset(o.right, targetRect.center.dy),
              b: Offset(targetRect.left, targetRect.center.dy),
              distance: targetRect.left - o.right,
            ),
          );
        } else if (targetRect.right < o.left) {
          ms.add(
            SpacingMeasurement(
              isVertical: false,
              a: Offset(targetRect.right, targetRect.center.dy),
              b: Offset(o.left, targetRect.center.dy),
              distance: o.left - targetRect.right,
            ),
          );
        }
      }
    }
    return ms;
  }

  static ({
    double dx,
    double dy,
    bool snappedX,
    bool snappedY,
    List<SpacingMeasurement> measurements,
  })
  calculateSpacingSnap({
    required Rect targetRect,
    required List<CanvasNode> otherNodes,
  }) {
    double dx = 0.0;
    double dy = 0.0;
    bool snappedX = false;
    bool snappedY = false;
    final ms = <SpacingMeasurement>[];

    final row = <Rect>[];
    for (final n in otherNodes) {
      if (n.visible &&
          (n.bounds.center.dy - targetRect.center.dy).abs() < alignTolerance) {
        row.add(n.bounds);
      }
    }
    if (row.length >= 2) {
      final (corr, l, r, gap) = _facingGapCorrection(
        row,
        targetRect,
        horizontal: true,
      );
      if (corr.abs() >= 0.001) {
        snappedX = true;
        dx = corr;
        final y = targetRect.center.dy;
        final left = targetRect.left + corr;
        final right = targetRect.right + corr;
        if (l != null && l < left) {
          ms.add(
            SpacingMeasurement(
              isVertical: false,
              a: Offset(l, y),
              b: Offset(left, y),
              distance: (left - l).abs(),
            ),
          );
        }
        if (r != null && right < r) {
          ms.add(
            SpacingMeasurement(
              isVertical: false,
              a: Offset(right, y),
              b: Offset(r, y),
              distance: (r - right).abs(),
            ),
          );
        }
      }
    }

    final column = <Rect>[];
    for (final n in otherNodes) {
      if (n.visible &&
          (n.bounds.center.dx - targetRect.center.dx).abs() < alignTolerance) {
        column.add(n.bounds);
      }
    }
    if (column.length >= 2) {
      final (corr, t, b, gap) = _facingGapCorrection(
        column,
        targetRect,
        horizontal: false,
      );
      if (corr.abs() >= 0.001) {
        snappedY = true;
        dy = corr;
        final x = targetRect.center.dx;
        final top = targetRect.top + corr;
        final bottom = targetRect.bottom + corr;
        if (t != null && t < top) {
          ms.add(
            SpacingMeasurement(
              isVertical: true,
              a: Offset(x, t),
              b: Offset(x, top),
              distance: (top - t).abs(),
            ),
          );
        }
        if (b != null && bottom < b) {
          ms.add(
            SpacingMeasurement(
              isVertical: true,
              a: Offset(x, bottom),
              b: Offset(x, b),
              distance: (b - bottom).abs(),
            ),
          );
        }
      }
    }

    return (
      dx: dx,
      dy: dy,
      snappedX: snappedX,
      snappedY: snappedY,
      measurements: ms,
    );
  }

  static (double corr, double? prevEdge, double? nextEdge, double gap)
  _facingGapCorrection(
    List<Rect> neighbors,
    Rect target, {
    required bool horizontal,
  }) {
    if (horizontal) {
      neighbors.sort((a, b) => a.left.compareTo(b.left));
      final gaps = <double>[];
      for (var i = 0; i < neighbors.length - 1; i++) {
        final g = neighbors[i + 1].left - neighbors[i].right;
        if (g > 0) gaps.add(g);
      }
      if (gaps.isEmpty) return (0.0, null, null, 0.0);
      final refGap = gaps.first;

      Rect? leftNeighbor;
      Rect? rightNeighbor;
      for (final n in neighbors) {
        if (n.right <= target.left + snapThreshold) leftNeighbor = n;
        if (n.left >= target.right - snapThreshold && rightNeighbor == null) {
          rightNeighbor = n;
        }
      }

      if (leftNeighbor != null) {
        final expectedLeft = leftNeighbor.right + refGap;
        final d = expectedLeft - target.left;
        if (d.abs() <= snapThreshold) {
          return (d, leftNeighbor.right, rightNeighbor?.left, refGap);
        }
      }
      if (rightNeighbor != null) {
        final expectedRight = rightNeighbor.left - refGap;
        final d = expectedRight - target.right;
        if (d.abs() <= snapThreshold) {
          return (d, leftNeighbor?.right, rightNeighbor.left, refGap);
        }
      }
    } else {
      neighbors.sort((a, b) => a.top.compareTo(b.top));
      final gaps = <double>[];
      for (var i = 0; i < neighbors.length - 1; i++) {
        final g = neighbors[i + 1].top - neighbors[i].bottom;
        if (g > 0) gaps.add(g);
      }
      if (gaps.isEmpty) return (0.0, null, null, 0.0);
      final refGap = gaps.first;

      Rect? topNeighbor;
      Rect? bottomNeighbor;
      for (final n in neighbors) {
        if (n.bottom <= target.top + snapThreshold) topNeighbor = n;
        if (n.top >= target.bottom - snapThreshold && bottomNeighbor == null) {
          bottomNeighbor = n;
        }
      }

      if (topNeighbor != null) {
        final expectedTop = topNeighbor.bottom + refGap;
        final d = expectedTop - target.top;
        if (d.abs() <= snapThreshold) {
          return (d, topNeighbor.bottom, bottomNeighbor?.top, refGap);
        }
      }
      if (bottomNeighbor != null) {
        final expectedBottom = bottomNeighbor.top - refGap;
        final d = expectedBottom - target.bottom;
        if (d.abs() <= snapThreshold) {
          return (d, topNeighbor?.bottom, bottomNeighbor.top, refGap);
        }
      }
    }

    return (0.0, null, null, 0.0);
  }
}
