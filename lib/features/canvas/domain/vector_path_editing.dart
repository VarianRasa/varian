import 'dart:math' as math;
import 'dart:ui';

import '../../../domain/models/vector_path_payload.dart';
import '../../../domain/models/node_payload.dart';

enum VectorBooleanOperation { union, intersect, difference, xor }

class VectorPathSplitResult {
  final VectorPathPayload first;
  final VectorPathPayload second;

  const VectorPathSplitResult({required this.first, required this.second});
}

class VectorPathEditing {
  const VectorPathEditing._();

  static VectorPathPayload updateAnchor(
    VectorPathPayload payload, {
    int subpathIndex = 0,
    required int pointIndex,
    Offset? point,
    Offset? handleIn,
    Offset? handleOut,
    PointType? type,
    double? cornerRadius,
  }) {
    final contours = _mutableContours(payload);
    final closed = _mutableClosed(payload, contours.length);
    _checkSubpath(contours, subpathIndex);
    final contour = contours[subpathIndex];
    if (pointIndex < 0 || pointIndex >= contour.length) {
      throw RangeError.index(pointIndex, contour, 'pointIndex');
    }
    final current = contour[pointIndex];
    var next = current.copyWith(
      point: point,
      handleIn: handleIn,
      handleOut: handleOut,
      type: type,
      cornerRadius: cornerRadius,
    );
    if (type == PointType.corner) {
      next = next.copyWith(handleIn: Offset.zero, handleOut: Offset.zero);
    } else if (type == PointType.mirrored) {
      final out = next.handleOut;
      final length = out.distance;
      if (length > 0 && next.handleIn.distance > 0) {
        final direction = -out / length;
        next = next.copyWith(handleIn: direction * next.handleIn.distance);
      }
    }
    contour[pointIndex] = next;
    return _withContours(payload, contours, closed);
  }

  static VectorPathPayload moveHandle(
    VectorPathPayload payload, {
    int subpathIndex = 0,
    required int pointIndex,
    required Offset handle,
    required bool incoming,
    bool preserveSymmetry = false,
  }) {
    final contours = _mutableContours(payload);
    final closed = _mutableClosed(payload, contours.length);
    _checkSubpath(contours, subpathIndex);
    final contour = contours[subpathIndex];
    if (pointIndex < 0 || pointIndex >= contour.length) {
      throw RangeError.index(pointIndex, contour, 'pointIndex');
    }
    final current = contour[pointIndex];
    var next = incoming
        ? current.copyWith(handleIn: handle)
        : current.copyWith(handleOut: handle);
    if (preserveSymmetry || current.type == PointType.mirrored) {
      final distance = handle.distance;
      if (distance > 0) {
        final direction = -handle / distance;
        final opposite =
            direction *
            (incoming ? current.handleOut.distance : current.handleIn.distance);
        next = incoming
            ? next.copyWith(handleOut: opposite)
            : next.copyWith(handleIn: opposite);
      }
    }
    contour[pointIndex] = next;
    return _withContours(payload, contours, closed);
  }

  static VectorPathPayload toggleSubpathClosed(
    VectorPathPayload payload, {
    int subpathIndex = 0,
    bool? closed,
  }) {
    final contours = _mutableContours(payload);
    final nextClosed = _mutableClosed(payload, contours.length);
    _checkSubpath(contours, subpathIndex);
    nextClosed[subpathIndex] = closed ?? !nextClosed[subpathIndex];
    return _withContours(payload, contours, nextClosed);
  }

  static VectorPathPayload reverseSubpath(
    VectorPathPayload payload, {
    int subpathIndex = 0,
  }) {
    final contours = _mutableContours(payload);
    final closed = _mutableClosed(payload, contours.length);
    _checkSubpath(contours, subpathIndex);
    contours[subpathIndex] = contours[subpathIndex].reversed
        .map(
          (point) => point.copyWith(
            handleIn: point.handleOut,
            handleOut: point.handleIn,
          ),
        )
        .toList(growable: false);
    return _withContours(payload, contours, closed);
  }

  static VectorPathPayload setAppearance(
    VectorPathPayload payload, {
    Color? fill,
    Color? stroke,
    double? strokeWidth,
    VectorStrokeCap? strokeCap,
    VectorStrokeJoin? strokeJoin,
    List<double>? dashPattern,
    double? dashOffset,
    bool? isGradientFill,
    FillType? gradientType,
    Color? gradientEndColor,
    Object? maskNodeId = _sentinel,
    VectorMaskMode? maskMode,
    List<VectorEffect>? effects,
  }) => payload.copyWith(
    fill: fill,
    stroke: stroke,
    strokeWidth: strokeWidth,
    strokeCap: strokeCap,
    strokeJoin: strokeJoin,
    dashPattern: dashPattern,
    dashOffset: dashOffset,
    isGradientFill: isGradientFill,
    gradientType: gradientType,
    gradientEndColor: gradientEndColor,
    maskNodeId: maskNodeId,
    maskMode: maskMode,
    effects: effects,
  );

  static const Object _sentinel = Object();

  static VectorPathPayload insertAnchor(
    VectorPathPayload payload, {
    int subpathIndex = 0,
    required int segmentIndex,
    double t = 0.5,
  }) {
    final contours = _mutableContours(payload);
    final closed = _mutableClosed(payload, contours.length);
    _checkSubpath(contours, subpathIndex);
    final contour = contours[subpathIndex];
    if (contour.length < 2) {
      throw ArgumentError('A path needs at least two anchors.');
    }
    final isWrapSegment =
        closed[subpathIndex] && segmentIndex == contour.length - 1;
    if (segmentIndex < 0 ||
        segmentIndex >= contour.length - (isWrapSegment ? 0 : 1)) {
      throw RangeError.index(segmentIndex, contour, 'segmentIndex');
    }

    final nextIndex = isWrapSegment ? 0 : segmentIndex + 1;
    final from = contour[segmentIndex];
    final to = contour[nextIndex];
    final split = _splitCubic(from, to, t.clamp(0.0, 1.0).toDouble());
    contour[segmentIndex] = from.copyWith(handleOut: split.leftHandleOut);
    contour[nextIndex] = to.copyWith(handleIn: split.rightHandleIn);
    final inserted = BezierPoint(
      point: split.point,
      handleIn: split.handleIn,
      handleOut: split.handleOut,
      type: from.type == PointType.corner && to.type == PointType.corner
          ? PointType.corner
          : PointType.disconnected,
    );
    if (isWrapSegment) {
      contour.add(inserted);
    } else {
      contour.insert(nextIndex, inserted);
    }
    return _withContours(payload, contours, closed);
  }

  static VectorPathPayload removeAnchor(
    VectorPathPayload payload, {
    int subpathIndex = 0,
    required int pointIndex,
  }) {
    final contours = _mutableContours(payload);
    final closed = _mutableClosed(payload, contours.length);
    _checkSubpath(contours, subpathIndex);
    final contour = contours[subpathIndex];
    final minimum = closed[subpathIndex] ? 3 : 2;
    if (contour.length <= minimum) {
      throw StateError('Cannot remove an anchor from the minimum path.');
    }
    if (pointIndex < 0 || pointIndex >= contour.length) {
      throw RangeError.index(pointIndex, contour, 'pointIndex');
    }
    contour.removeAt(pointIndex);
    return _withContours(payload, contours, closed);
  }

  static VectorPathSplitResult splitSubpath(
    VectorPathPayload payload, {
    int subpathIndex = 0,
    required int pointIndex,
  }) {
    final contours = _mutableContours(payload);
    _checkSubpath(contours, subpathIndex);
    final contour = contours[subpathIndex];
    if (pointIndex <= 0 || pointIndex >= contour.length - 1) {
      throw RangeError('pointIndex must split an interior anchor.');
    }
    final firstPoints = contour.sublist(0, pointIndex + 1);
    final secondPoints = contour.sublist(pointIndex);
    final firstContours = [...contours]..[subpathIndex] = firstPoints;
    final secondContours = [...contours]..[subpathIndex] = secondPoints;
    final closed = List<bool>.filled(contours.length, false);
    return VectorPathSplitResult(
      first: _withContours(payload, firstContours, closed),
      second: _withContours(payload, secondContours, closed),
    );
  }

  static VectorPathPayload joinSubpaths(
    VectorPathPayload payload, {
    required int firstSubpathIndex,
    required int secondSubpathIndex,
    bool closeResult = false,
  }) {
    final contours = _mutableContours(payload);
    final closed = _mutableClosed(payload, contours.length);
    _checkSubpath(contours, firstSubpathIndex);
    _checkSubpath(contours, secondSubpathIndex);
    if (firstSubpathIndex == secondSubpathIndex) {
      throw ArgumentError('Joining requires two different subpaths.');
    }
    final first = contours[firstSubpathIndex];
    final second = contours[secondSubpathIndex];
    final merged = <BezierPoint>[...first];
    if (merged.isNotEmpty &&
        second.isNotEmpty &&
        merged.last.point == second.first.point) {
      merged.addAll(second.skip(1));
    } else {
      merged.addAll(second);
    }
    final keepIndex = firstSubpathIndex < secondSubpathIndex
        ? firstSubpathIndex
        : secondSubpathIndex;
    final removeIndex = firstSubpathIndex < secondSubpathIndex
        ? secondSubpathIndex
        : firstSubpathIndex;
    contours[keepIndex] = merged;
    contours.removeAt(removeIndex);
    closed.removeAt(removeIndex);
    closed[keepIndex] = closeResult;
    return _withContours(payload, contours, closed);
  }

  static VectorPathPayload booleanCombine(
    VectorPathPayload first,
    VectorPathPayload second,
    VectorBooleanOperation operation, {
    double sampleSpacing = 8.0,
    double curveTolerance = 1.25,
    double cornerAngleDegrees = 35.0,
  }) {
    final path = Path.combine(
      _pathOperation(operation),
      first.toPath(closeOpenSubpaths: true),
      second.toPath(closeOpenSubpaths: true),
    );
    final contours = _fitPathContours(
      path,
      sampleSpacing: sampleSpacing,
      curveTolerance: curveTolerance,
      cornerAngleDegrees: cornerAngleDegrees,
    );
    if (contours.isEmpty) {
      return first.copyWith(
        points: const [],
        isClosed: true,
        subpaths: const [],
        subpathClosed: const [],
      );
    }
    return first.copyWith(
      points: contours.first,
      isClosed: true,
      subpaths: contours,
      subpathClosed: List<bool>.filled(contours.length, true),
    );
  }

  static VectorPathPayload translate(VectorPathPayload payload, Offset offset) {
    final contours = payload.allSubpaths
        .map(
          (contour) => contour
              .map((point) => point.copyWith(point: point.point + offset))
              .toList(growable: false),
        )
        .toList(growable: false);
    return _withContours(
      payload,
      contours,
      _mutableClosed(payload, contours.length),
    );
  }

  static List<List<BezierPoint>> _mutableContours(VectorPathPayload payload) =>
      payload.allSubpaths
          .map((contour) => List<BezierPoint>.of(contour))
          .toList();

  static List<bool> _mutableClosed(VectorPathPayload payload, int count) {
    final source = payload.allSubpathClosed;
    return List<bool>.generate(
      count,
      (index) => index < source.length ? source[index] : payload.isClosed,
    );
  }

  static void _checkSubpath(List<List<BezierPoint>> contours, int index) {
    if (index < 0 || index >= contours.length) {
      throw RangeError.index(index, contours, 'subpathIndex');
    }
  }

  static VectorPathPayload _withContours(
    VectorPathPayload source,
    List<List<BezierPoint>> contours,
    List<bool> closed,
  ) {
    final simple = source.subpaths.isEmpty && contours.length == 1;
    return source.copyWith(
      points: contours.expand((contour) => contour).toList(growable: false),
      isClosed: closed.isNotEmpty && closed.first,
      subpaths: simple ? const [] : contours,
      subpathClosed: simple ? const [] : closed,
    );
  }

  static _CubicSplit _splitCubic(BezierPoint from, BezierPoint to, double t) {
    Offset lerp(Offset a, Offset b) => a + (b - a) * t;
    final p0 = from.point;
    final p1 = from.point + from.handleOut;
    final p2 = to.point + to.handleIn;
    final p3 = to.point;
    final q0 = lerp(p0, p1);
    final q1 = lerp(p1, p2);
    final q2 = lerp(p2, p3);
    final r0 = lerp(q0, q1);
    final r1 = lerp(q1, q2);
    final point = lerp(r0, r1);
    return _CubicSplit(
      point: point,
      leftHandleOut: q0 - p0,
      handleIn: r0 - point,
      handleOut: r1 - point,
      rightHandleIn: q2 - p3,
    );
  }

  static PathOperation _pathOperation(VectorBooleanOperation operation) {
    return switch (operation) {
      VectorBooleanOperation.union => PathOperation.union,
      VectorBooleanOperation.intersect => PathOperation.intersect,
      VectorBooleanOperation.difference => PathOperation.difference,
      VectorBooleanOperation.xor => PathOperation.xor,
    };
  }

  static const int _maxBooleanTotalPoints = 4096;

  static List<List<BezierPoint>> _fitPathContours(
    Path path, {
    required double sampleSpacing,
    required double curveTolerance,
    required double cornerAngleDegrees,
  }) {
    final safeSpacing = sampleSpacing.isFinite && sampleSpacing > 0
        ? sampleSpacing.clamp(0.5, 100.0).toDouble()
        : 8.0;
    final safeTol = curveTolerance.isFinite && curveTolerance > 0
        ? curveTolerance.clamp(0.15, 25.0).toDouble()
        : 1.25;
    final cornerAngleRad =
        (cornerAngleDegrees.isFinite ? cornerAngleDegrees : 35.0).clamp(
          10.0,
          150.0,
        ) *
        math.pi /
        180.0;

    final result = <List<BezierPoint>>[];
    var totalPoints = 0;

    for (final metric in path.computeMetrics(forceClosed: true)) {
      if (totalPoints >= _maxBooleanTotalPoints) break;
      final length = metric.length;
      if (!length.isFinite || length <= 1e-3) continue;

      final remainingBudget = _maxBooleanTotalPoints - totalPoints;
      if (remainingBudget < 3) break;

      final contour = _fitSingleClosedMetric(
        metric,
        sampleSpacing: safeSpacing,
        curveTolerance: safeTol,
        cornerAngleRad: cornerAngleRad,
        pointBudget: remainingBudget,
      );
      if (contour.length >= 2) {
        result.add(contour);
        totalPoints += contour.length;
      }
    }
    return result;
  }

  static List<BezierPoint> _fitSingleClosedMetric(
    PathMetric metric, {
    required double sampleSpacing,
    required double curveTolerance,
    required double cornerAngleRad,
    required int pointBudget,
  }) {
    final length = metric.length;
    final step = math
        .min(sampleSpacing * 0.25, math.max(0.5, length / 256.0))
        .clamp(0.5, 4.0)
        .toDouble();

    final cornerOffsets = _detectCornerOffsets(
      metric,
      step: step,
      cornerAngleRad: cornerAngleRad,
    );

    final List<double> anchorOffsets;
    final List<Offset> anchorPositions;

    if (cornerOffsets.length >= 2) {
      anchorOffsets = cornerOffsets;
      anchorPositions = [
        for (final offset in anchorOffsets)
          _exactCornerPosition(metric, offset, length: length, step: step),
      ];
    } else if (cornerOffsets.length == 1) {
      final start = cornerOffsets.first;
      anchorOffsets = [
        start,
        (start + length / 3.0) % length,
        (start + 2.0 * length / 3.0) % length,
      ];
      anchorPositions = [
        _exactCornerPosition(metric, start, length: length, step: step),
        metric.getTangentForOffset(anchorOffsets[1])?.position ?? Offset.zero,
        metric.getTangentForOffset(anchorOffsets[2])?.position ?? Offset.zero,
      ];
    } else {
      anchorOffsets = [0.0, length * 0.25, length * 0.5, length * 0.75];
      anchorPositions = [
        for (final offset in anchorOffsets)
          metric.getTangentForOffset(offset)?.position ?? Offset.zero,
      ];
    }

    final straightTolerance = math.max(0.25, curveTolerance * 0.25);
    final segments = <_FittedSegment>[];
    final anchorCount = anchorOffsets.length;

    for (var i = 0; i < anchorCount; i++) {
      final startOffset = anchorOffsets[i];
      final endOffset = anchorOffsets[(i + 1) % anchorCount];
      final spanLength = (endOffset - startOffset + length) % length;
      final effectiveSpan = spanLength <= 1e-4 ? length : spanLength;
      final startPos = anchorPositions[i];
      final endPos = anchorPositions[(i + 1) % anchorCount];

      if (effectiveSpan <= 1e-3 && (endPos - startPos).distance <= 1e-3) {
        continue;
      }

      final sampleCount = (effectiveSpan / math.max(0.5, step * 0.75))
          .ceil()
          .clamp(6, 192);
      final spanPoints = <Offset>[startPos];
      for (var s = 1; s < sampleCount; s++) {
        final d = (startOffset + effectiveSpan * s / sampleCount) % length;
        final pos = metric.getTangentForOffset(d)?.position;
        if (pos != null && (pos - spanPoints.last).distance > 1e-4) {
          spanPoints.add(pos);
        }
      }
      if ((endPos - spanPoints.last).distance > 1e-4) {
        spanPoints.add(endPos);
      } else if (spanPoints.length >= 2) {
        spanPoints[spanPoints.length - 1] = endPos;
      }

      if (spanPoints.length < 2) continue;

      if (_maxDistanceFromLine(spanPoints, startPos, endPos) <=
              straightTolerance &&
          (endPos - startPos).distance > 1e-3) {
        segments.add(_FittedSegment.line(startPos, endPos));
        continue;
      }

      // Split curved spans at X/Y tangent extrema (monotonic segments so
      // control points never bulge outside the tight curve bounds, matching
      // Illustrator/Figma extreme-point geometry), and ensure no sub-span
      // turns more than ~95°.
      final splitFractions = _findCurvedSpanSplitFractions(
        metric,
        startOffset: startOffset,
        spanLength: effectiveSpan,
        totalLength: length,
        step: step,
        spanPoints: spanPoints,
      );

      for (var sub = 0; sub < splitFractions.length - 1; sub++) {
        final subStartFrac = splitFractions[sub];
        final subEndFrac = splitFractions[sub + 1];
        final subStartOffset =
            (startOffset + effectiveSpan * subStartFrac) % length;
        final subEndOffset =
            (startOffset + effectiveSpan * subEndFrac) % length;
        final subSpanLen = effectiveSpan * (subEndFrac - subStartFrac);
        if (subSpanLen <= 1e-4) continue;
        final subStartPos = sub == 0
            ? startPos
            : (metric.getTangentForOffset(subStartOffset)?.position ??
                  startPos);
        final subEndPos = sub == splitFractions.length - 2
            ? endPos
            : (metric.getTangentForOffset(subEndOffset)?.position ?? endPos);

        final subSamples = (subSpanLen / math.max(0.5, step * 0.75))
            .ceil()
            .clamp(6, 96);
        final subPoints = <Offset>[subStartPos];
        for (var s = 1; s < subSamples; s++) {
          final d = (subStartOffset + subSpanLen * s / subSamples) % length;
          final pos = metric.getTangentForOffset(d)?.position;
          if (pos != null && (pos - subPoints.last).distance > 1e-4) {
            subPoints.add(pos);
          }
        }
        if ((subEndPos - subPoints.last).distance > 1e-4) {
          subPoints.add(subEndPos);
        } else if (subPoints.length >= 2) {
          subPoints[subPoints.length - 1] = subEndPos;
        }
        if (subPoints.length < 2) continue;

        final eps = math
            .min(0.25, math.min(subSpanLen * 0.05, step * 0.5))
            .clamp(0.01, 0.25)
            .toDouble();
        final rawLeft = metric
            .getTangentForOffset((subStartOffset + eps) % length)
            ?.vector;
        final rawRight = metric
            .getTangentForOffset((subEndOffset - eps + length) % length)
            ?.vector;
        var tHat1 = rawLeft != null ? _unit(rawLeft) : Offset.zero;
        var tHat2 = rawRight != null ? _unit(-rawRight) : Offset.zero;
        if (tHat1 == Offset.zero) {
          tHat1 = _unit(subPoints[1] - subPoints.first);
        }
        if (tHat2 == Offset.zero) {
          tHat2 = _unit(subPoints[subPoints.length - 2] - subPoints.last);
        }

        final fitted = _fitCubicSpan(
          subPoints,
          tHat1,
          tHat2,
          maxError: curveTolerance,
          depth: 0,
          maxDepth: 8,
        );
        segments.addAll(fitted);
      }
    }

    if (segments.isEmpty) return const [];

    // Enforce point budget by merging adjacent segments if necessary.
    var activeSegments = segments;
    if (activeSegments.length > pointBudget) {
      final stride = (activeSegments.length / pointBudget).ceil();
      final reduced = <_FittedSegment>[];
      for (var i = 0; i < activeSegments.length; i += stride) {
        final endIdx = math.min(i + stride - 1, activeSegments.length - 1);
        final firstSeg = activeSegments[i];
        final lastSeg = activeSegments[endIdx];
        reduced.add(
          _FittedSegment(
            p0: firstSeg.p0,
            c1: firstSeg.c1,
            c2: lastSeg.c2,
            p3: lastSeg.p3,
            isLine: firstSeg.isLine && lastSeg.isLine,
          ),
        );
      }
      activeSegments = reduced;
    }

    final segCount = activeSegments.length;
    if (segCount < 2) return const [];
    final smoothCosThreshold = math.cos(12.0 * math.pi / 180.0);
    final points = <BezierPoint>[];

    for (var i = 0; i < segCount; i++) {
      final prev = activeSegments[(i - 1 + segCount) % segCount];
      final next = activeSegments[i];
      final anchor = next.p0;
      var handleIn = prev.isLine ? Offset.zero : (prev.c2 - prev.p3);
      var handleOut = next.isLine ? Offset.zero : (next.c1 - next.p0);
      if (handleIn.distance < 1e-3) handleIn = Offset.zero;
      if (handleOut.distance < 1e-3) handleOut = Offset.zero;

      final PointType type;
      if (handleIn == Offset.zero && handleOut == Offset.zero) {
        type = PointType.corner;
      } else if (handleIn != Offset.zero && handleOut != Offset.zero) {
        final dot = _dot(_unit(-handleIn), _unit(handleOut));
        type = dot >= smoothCosThreshold
            ? PointType.mirrored
            : PointType.disconnected;
      } else {
        type = PointType.disconnected;
      }

      points.add(
        BezierPoint(
          point: anchor,
          handleIn: handleIn,
          handleOut: handleOut,
          type: type,
        ),
      );
    }

    return points;
  }

  static List<double> _detectCornerOffsets(
    PathMetric metric, {
    required double step,
    required double cornerAngleRad,
  }) {
    final length = metric.length;
    final sampleCount = (length / step).ceil().clamp(16, 1024);
    final offsets = List<double>.generate(
      sampleCount,
      (i) => length * i / sampleCount,
      growable: false,
    );
    final tangents = List<Offset>.generate(sampleCount, (i) {
      final vector = metric.getTangentForOffset(offsets[i])?.vector;
      return vector == null ? Offset.zero : _unit(vector);
    }, growable: false);

    final rawCorners = <double>[];
    final triggerAngle = cornerAngleRad * 0.55;
    final probe = math.min(step * 0.45, length * 0.01).clamp(0.02, 1.5);

    for (var i = 0; i < sampleCount; i++) {
      final next = (i + 1) % sampleCount;
      final tA = tangents[i];
      final tB = tangents[next];
      if (tA == Offset.zero || tB == Offset.zero) continue;
      if (_angleBetween(tA, tB) < triggerAngle) continue;

      var lo = offsets[i];
      var hi = i + 1 < sampleCount ? offsets[next] : length;
      for (var iter = 0; iter < 10; iter++) {
        final mid = (lo + hi) * 0.5;
        final tLo = _unit(
          metric.getTangentForOffset(lo % length)?.vector ?? tA,
        );
        final tMid = _unit(
          metric.getTangentForOffset(mid % length)?.vector ?? tA,
        );
        final tHi = _unit(
          metric.getTangentForOffset(hi % length)?.vector ?? tB,
        );
        if (_angleBetween(tLo, tMid) >= _angleBetween(tMid, tHi)) {
          hi = mid;
        } else {
          lo = mid;
        }
      }
      final candidate = ((lo + hi) * 0.5) % length;
      final beforeVec = metric
          .getTangentForOffset((candidate - probe + length) % length)
          ?.vector;
      final afterVec = metric
          .getTangentForOffset((candidate + probe) % length)
          ?.vector;
      if (beforeVec == null || afterVec == null) continue;
      final localAngle = _angleBetween(_unit(beforeVec), _unit(afterVec));
      if (localAngle >= cornerAngleRad) {
        rawCorners.add(candidate);
      }
    }

    if (rawCorners.isEmpty) return const [];
    rawCorners.sort();
    final minGap = math.max(0.75, step * 0.75);
    final deduped = <double>[rawCorners.first];
    for (var i = 1; i < rawCorners.length; i++) {
      if (rawCorners[i] - deduped.last >= minGap) {
        deduped.add(rawCorners[i]);
      }
    }
    if (deduped.length > 1 &&
        (length - deduped.last + deduped.first) < minGap) {
      deduped.removeLast();
    }
    return deduped;
  }

  static Offset _exactCornerPosition(
    PathMetric metric,
    double offset, {
    required double length,
    required double step,
  }) {
    final normalized = ((offset % length) + length) % length;
    final eps = math
        .min(0.25, math.min(step * 0.25, length * 0.005))
        .clamp(0.01, 0.25)
        .toDouble();
    final tBefore = metric.getTangentForOffset(
      (normalized - eps + length) % length,
    );
    final tAfter = metric.getTangentForOffset((normalized + eps) % length);
    final tAt = metric.getTangentForOffset(normalized);
    if (tBefore != null && tAfter != null) {
      final v1 = _unit(tBefore.vector);
      final v2 = _unit(tAfter.vector);
      final cross = v1.dx * v2.dy - v1.dy * v2.dx;
      if (cross.abs() > 1e-4) {
        final delta = tAfter.position - tBefore.position;
        final s = (delta.dx * v2.dy - delta.dy * v2.dx) / cross;
        final intersection = tBefore.position + v1 * s;
        final refPos = tAt?.position ?? tBefore.position;
        if (intersection.dx.isFinite &&
            intersection.dy.isFinite &&
            (intersection - refPos).distance <= step * 1.5) {
          return intersection;
        }
      }
    }
    return tAt?.position ??
        tBefore?.position ??
        tAfter?.position ??
        Offset.zero;
  }

  static List<_FittedSegment> _fitCubicSpan(
    List<Offset> points,
    Offset tHat1,
    Offset tHat2, {
    required double maxError,
    required int depth,
    required int maxDepth,
  }) {
    final n = points.length;
    if (n <= 2) {
      final p0 = points.first;
      final p3 = points.last;
      final dist = (p3 - p0).distance / 3.0;
      if (dist <= 1e-4) return [_FittedSegment.line(p0, p3)];
      return [
        _FittedSegment(
          p0: p0,
          c1: p0 + tHat1 * dist,
          c2: p3 + tHat2 * dist,
          p3: p3,
          isLine: false,
        ),
      ];
    }

    var u = _chordLengthParameterize(points);
    var cubic = _generateCubic(points, u, tHat1, tHat2);
    var errorResult = _computeMaxCubicError(points, cubic, u);
    final maxErrorSq = maxError * maxError;

    if (errorResult.maxDistSq <= maxErrorSq) {
      return [cubic];
    }

    if (errorResult.maxDistSq < maxErrorSq * 4.0) {
      for (var iter = 0; iter < 4; iter++) {
        u = _reparameterizeCubic(points, u, cubic);
        cubic = _generateCubic(points, u, tHat1, tHat2);
        errorResult = _computeMaxCubicError(points, cubic, u);
        if (errorResult.maxDistSq <= maxErrorSq) {
          return [cubic];
        }
      }
    }

    final splitIndex = errorResult.splitIndex;
    if (depth >= maxDepth || splitIndex <= 1 || splitIndex >= n - 1) {
      return [cubic];
    }

    var tHatCenter = _unit(points[splitIndex - 1] - points[splitIndex + 1]);
    if (tHatCenter == Offset.zero) {
      tHatCenter = _unit(points[splitIndex] - points[splitIndex + 1]);
    }
    final left = _fitCubicSpan(
      points.sublist(0, splitIndex + 1),
      tHat1,
      tHatCenter,
      maxError: maxError,
      depth: depth + 1,
      maxDepth: maxDepth,
    );
    final right = _fitCubicSpan(
      points.sublist(splitIndex),
      -tHatCenter,
      tHat2,
      maxError: maxError,
      depth: depth + 1,
      maxDepth: maxDepth,
    );
    return [...left, ...right];
  }

  static List<double> _chordLengthParameterize(List<Offset> points) {
    final n = points.length;
    final u = List<double>.filled(n, 0.0);
    for (var i = 1; i < n; i++) {
      u[i] = u[i - 1] + (points[i] - points[i - 1]).distance;
    }
    final total = u.last;
    if (total > 1e-9) {
      for (var i = 1; i < n; i++) {
        u[i] /= total;
      }
    } else {
      for (var i = 1; i < n; i++) {
        u[i] = i / (n - 1);
      }
    }
    u[n - 1] = 1.0;
    return u;
  }

  static _FittedSegment _generateCubic(
    List<Offset> points,
    List<double> u,
    Offset tHat1,
    Offset tHat2,
  ) {
    final p0 = points.first;
    final p3 = points.last;
    var c00 = 0.0;
    var c01 = 0.0;
    var c11 = 0.0;
    var x0 = 0.0;
    var x1 = 0.0;

    for (var i = 0; i < points.length; i++) {
      final t = u[i];
      final mt = 1.0 - t;
      final b0 = mt * mt * mt;
      final b1 = 3.0 * mt * mt * t;
      final b2 = 3.0 * mt * t * t;
      final b3 = t * t * t;

      final a0 = tHat1 * b1;
      final a1 = tHat2 * b2;

      c00 += _dot(a0, a0);
      c01 += _dot(a0, a1);
      c11 += _dot(a1, a1);

      final tmp = points[i] - (p0 * (b0 + b1) + p3 * (b2 + b3));
      x0 += _dot(a0, tmp);
      x1 += _dot(a1, tmp);
    }

    final detC0C1 = c00 * c11 - c01 * c01;
    final detC0X = c00 * x1 - c01 * x0;
    final detXC1 = x0 * c11 - x1 * c01;

    var alphaL = detC0C1.abs() < 1e-9 ? 0.0 : detXC1 / detC0C1;
    var alphaR = detC0C1.abs() < 1e-9 ? 0.0 : detC0X / detC0C1;

    final segLength = (p3 - p0).distance;
    var arcLength = 0.0;
    for (var i = 1; i < points.length; i++) {
      arcLength += (points[i] - points[i - 1]).distance;
    }
    final epsilon = 1e-6 * math.max(segLength, 1.0);
    final maxAlpha = math.max(arcLength, segLength) * 1.25;

    if (!alphaL.isFinite ||
        !alphaR.isFinite ||
        alphaL < epsilon ||
        alphaR < epsilon ||
        alphaL > maxAlpha ||
        alphaR > maxAlpha) {
      final fallback = math.max(segLength, arcLength * 0.75) / 3.0;
      alphaL = fallback;
      alphaR = fallback;
    }

    return _FittedSegment(
      p0: p0,
      c1: p0 + tHat1 * alphaL,
      c2: p3 + tHat2 * alphaR,
      p3: p3,
      isLine: false,
    );
  }

  static List<double> _reparameterizeCubic(
    List<Offset> points,
    List<double> u,
    _FittedSegment cubic,
  ) {
    final result = List<double>.of(u);
    for (var i = 1; i < points.length - 1; i++) {
      final t = u[i];
      final q = cubic.evaluate(t);
      final q1 = cubic.firstDerivative(t);
      final q2 = cubic.secondDerivative(t);
      final diff = q - points[i];
      final numerator = _dot(diff, q1);
      final denominator = _dot(q1, q1) + _dot(diff, q2);
      if (denominator.abs() > 1e-9) {
        final next = (t - numerator / denominator).clamp(0.0, 1.0);
        if (next.isFinite) {
          result[i] = next;
        }
      }
    }
    result[0] = 0.0;
    result[result.length - 1] = 1.0;
    return result;
  }

  static ({double maxDistSq, int splitIndex}) _computeMaxCubicError(
    List<Offset> points,
    _FittedSegment cubic,
    List<double> u,
  ) {
    var maxDistSq = 0.0;
    var splitIndex = points.length ~/ 2;
    for (var i = 1; i < points.length - 1; i++) {
      final diff = cubic.evaluate(u[i]) - points[i];
      final distSq = diff.dx * diff.dx + diff.dy * diff.dy;
      if (distSq > maxDistSq) {
        maxDistSq = distSq;
        splitIndex = i;
      }
    }
    return (maxDistSq: maxDistSq, splitIndex: splitIndex);
  }

  static double _maxDistanceFromLine(
    List<Offset> points,
    Offset start,
    Offset end,
  ) {
    final line = end - start;
    final lenSq = line.dx * line.dx + line.dy * line.dy;
    var maxDist = 0.0;
    for (var i = 1; i < points.length - 1; i++) {
      final p = points[i];
      final double dist;
      if (lenSq <= 1e-9) {
        dist = (p - start).distance;
      } else {
        final t = (_dot(p - start, line) / lenSq).clamp(0.0, 1.0);
        final proj = start + line * t;
        dist = (p - proj).distance;
      }
      if (dist > maxDist) maxDist = dist;
    }
    return maxDist;
  }

  static List<double> _findCurvedSpanSplitFractions(
    PathMetric metric, {
    required double startOffset,
    required double spanLength,
    required double totalLength,
    required double step,
    required List<Offset> spanPoints,
  }) {
    final samples = (spanLength / math.max(0.5, step)).ceil().clamp(16, 128);
    final rawFractions = <double>[];
    final minMargin = math.min(0.08, (step * 1.5) / math.max(spanLength, 1.0));

    double? lastDx;
    double lastDxFrac = 0.0;
    double? lastDy;
    double lastDyFrac = 0.0;

    for (var i = 0; i <= samples; i++) {
      final frac = i / samples;
      final d = (startOffset + spanLength * frac) % totalLength;
      final vec = metric.getTangentForOffset(d)?.vector;
      if (vec == null) continue;
      final tan = _unit(vec);
      if (tan == Offset.zero) continue;

      if (tan.dx.abs() <= 1e-4) {
        if (frac > minMargin && frac < 1.0 - minMargin) {
          rawFractions.add(frac);
        }
      } else {
        if (lastDx != null && (lastDx < 0) != (tan.dx < 0)) {
          final root = _bisectTangentZero(
            metric,
            startOffset: startOffset,
            spanLength: spanLength,
            totalLength: totalLength,
            loFrac: lastDxFrac,
            hiFrac: frac,
            checkX: true,
          );
          if (root > minMargin && root < 1.0 - minMargin) {
            rawFractions.add(root);
          }
        }
        lastDx = tan.dx;
        lastDxFrac = frac;
      }

      if (tan.dy.abs() <= 1e-4) {
        if (frac > minMargin && frac < 1.0 - minMargin) {
          rawFractions.add(frac);
        }
      } else {
        if (lastDy != null && (lastDy < 0) != (tan.dy < 0)) {
          final root = _bisectTangentZero(
            metric,
            startOffset: startOffset,
            spanLength: spanLength,
            totalLength: totalLength,
            loFrac: lastDyFrac,
            hiFrac: frac,
            checkX: false,
          );
          if (root > minMargin && root < 1.0 - minMargin) {
            rawFractions.add(root);
          }
        }
        lastDy = tan.dy;
        lastDyFrac = frac;
      }
    }

    if (rawFractions.isEmpty) {
      final totalTurn = _totalTurningAngle(spanPoints);
      if (totalTurn > math.pi * 0.53) {
        final count = math.max(2, (totalTurn / (math.pi * 0.5)).ceil());
        return List<double>.generate(
          count + 1,
          (i) => i / count,
          growable: false,
        );
      }
      return const [0.0, 1.0];
    }

    rawFractions.sort();
    final deduped = <double>[0.0];
    for (final frac in rawFractions) {
      if (frac - deduped.last >= minMargin && 1.0 - frac >= minMargin) {
        deduped.add(frac);
      }
    }
    deduped.add(1.0);
    return deduped;
  }

  static double _bisectTangentZero(
    PathMetric metric, {
    required double startOffset,
    required double spanLength,
    required double totalLength,
    required double loFrac,
    required double hiFrac,
    required bool checkX,
  }) {
    double componentAt(double frac) {
      final d = (startOffset + spanLength * frac) % totalLength;
      final v = metric.getTangentForOffset(d)?.vector ?? Offset.zero;
      return checkX ? v.dx : v.dy;
    }

    var lo = loFrac;
    var hi = hiFrac;
    final loVal = componentAt(lo);
    for (var iter = 0; iter < 8; iter++) {
      final mid = (lo + hi) * 0.5;
      final midVal = componentAt(mid);
      if ((loVal < 0 && midVal < 0) || (loVal > 0 && midVal > 0)) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    return (lo + hi) * 0.5;
  }

  static double _totalTurningAngle(List<Offset> points) {
    if (points.length < 3) return 0.0;
    var total = 0.0;
    Offset? prevDir;
    for (var i = 1; i < points.length; i++) {
      final dir = _unit(points[i] - points[i - 1]);
      if (dir == Offset.zero) continue;
      if (prevDir != null) {
        total += _angleBetween(prevDir, dir);
      }
      prevDir = dir;
    }
    return total;
  }

  static Offset _unit(Offset v) {
    final len = v.distance;
    if (!len.isFinite || len <= 1e-9) return Offset.zero;
    return Offset(v.dx / len, v.dy / len);
  }

  static double _dot(Offset a, Offset b) => a.dx * b.dx + a.dy * b.dy;

  static double _angleBetween(Offset unitA, Offset unitB) =>
      math.acos(_dot(unitA, unitB).clamp(-1.0, 1.0));
}

class _FittedSegment {
  final Offset p0;
  final Offset c1;
  final Offset c2;
  final Offset p3;
  final bool isLine;

  const _FittedSegment({
    required this.p0,
    required this.c1,
    required this.c2,
    required this.p3,
    required this.isLine,
  });

  factory _FittedSegment.line(Offset p0, Offset p3) =>
      _FittedSegment(p0: p0, c1: p0, c2: p3, p3: p3, isLine: true);

  Offset evaluate(double t) {
    final mt = 1.0 - t;
    final mt2 = mt * mt;
    final t2 = t * t;
    return p0 * (mt2 * mt) +
        c1 * (3.0 * mt2 * t) +
        c2 * (3.0 * mt * t2) +
        p3 * (t2 * t);
  }

  Offset firstDerivative(double t) {
    final mt = 1.0 - t;
    return (c1 - p0) * (3.0 * mt * mt) +
        (c2 - c1) * (6.0 * mt * t) +
        (p3 - c2) * (3.0 * t * t);
  }

  Offset secondDerivative(double t) {
    final mt = 1.0 - t;
    return (c2 - c1 * 2.0 + p0) * (6.0 * mt) + (p3 - c2 * 2.0 + c1) * (6.0 * t);
  }
}

class _CubicSplit {
  final Offset point;
  final Offset leftHandleOut;
  final Offset handleIn;
  final Offset handleOut;
  final Offset rightHandleIn;

  const _CubicSplit({
    required this.point,
    required this.leftHandleOut,
    required this.handleIn,
    required this.handleOut,
    required this.rightHandleIn,
  });
}
