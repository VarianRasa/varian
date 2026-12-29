import 'dart:math' as math;
import 'dart:ui';

import '../../../domain/models/node.dart';
import '../../../domain/models/node_payload.dart';
import '../../../domain/models/stacki_style.dart';
import '../domain/canvas_precision.dart';
import '../domain/stacki_layout_engine.dart';

class AutoLayoutDropZone {
  final String frameId;
  final int insertIndex;
  final Offset lineStart;
  final Offset lineEnd;

  const AutoLayoutDropZone({
    required this.frameId,
    required this.insertIndex,
    required this.lineStart,
    required this.lineEnd,
  });

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AutoLayoutDropZone &&
        other.frameId == frameId &&
        other.insertIndex == insertIndex &&
        other.lineStart == lineStart &&
        other.lineEnd == lineEnd;
  }

  @override
  int get hashCode => Object.hash(frameId, insertIndex, lineStart, lineEnd);
}

class AutoLayoutEngine {
  /// Finds the topmost visible unlocked auto-layout frame containing
  /// [dragWorldCenter], determines the insertion index among its non-dragged
  /// children, and returns the exact visual insertion guide segment.
  static AutoLayoutDropZone? resolveDropZone({
    required Offset dragWorldCenter,
    required List<CanvasNode> allNodes,
    Set<String> draggingNodeIds = const {},
  }) {
    final candidates = <CanvasNode>[];
    for (final node in allNodes) {
      if (node.type != NodeType.frame ||
          !node.visible ||
          node.locked ||
          draggingNodeIds.contains(node.id) ||
          node.payload is! FramePayload) {
        continue;
      }
      final payload = node.payload as FramePayload;
      final flow = payload.hasExplicitFlow
          ? payload.flow
          : switch (payload.layoutDirection) {
              AutoLayoutDirection.none => FrameFlow.freeform,
              AutoLayoutDirection.horizontal => FrameFlow.horizontal,
              AutoLayoutDirection.vertical => FrameFlow.vertical,
            };
      if (flow != FrameFlow.horizontal &&
          flow != FrameFlow.vertical &&
          flow != FrameFlow.grid) {
        continue;
      }
      if (node.bounds.contains(dragWorldCenter)) {
        candidates.add(node);
      }
    }

    if (candidates.isEmpty) return null;
    candidates.sort((a, b) => b.zIndex.compareTo(a.zIndex));
    final frame = candidates.first;
    final payload = frame.payload as FramePayload;
    final flow = payload.hasExplicitFlow
        ? payload.flow
        : switch (payload.layoutDirection) {
            AutoLayoutDirection.none => FrameFlow.freeform,
            AutoLayoutDirection.horizontal => FrameFlow.horizontal,
            AutoLayoutDirection.vertical => FrameFlow.vertical,
          };
    final isHorizontal = flow == FrameFlow.horizontal;
    final isGrid = flow == FrameFlow.grid;

    final children = allNodes
        .where(
          (n) =>
              n.parentId == frame.id &&
              n.visible &&
              !draggingNodeIds.contains(n.id),
        )
        .toList();
    if (isGrid) {
      children.sort((a, b) {
        final zOrder = a.zIndex.compareTo(b.zIndex);
        return zOrder != 0 ? zOrder : a.id.compareTo(b.id);
      });
    } else {
      children.sort(
        (a, b) => isHorizontal ? a.x.compareTo(b.x) : a.y.compareTo(b.y),
      );
    }

    final padL = payload.paddingLeft;
    final padT = payload.paddingTop;
    final padR = payload.paddingRight;
    final padB = payload.paddingBottom;

    if (children.isEmpty) {
      if (isHorizontal) {
        final x = (frame.x + padL).clamp(frame.x, frame.x + frame.width);
        final top = frame.y + padT;
        final bottom = math.max(top, frame.y + frame.height - padB);
        return AutoLayoutDropZone(
          frameId: frame.id,
          insertIndex: 0,
          lineStart: Offset(x, top),
          lineEnd: Offset(x, bottom),
        );
      } else {
        final y = (frame.y + padT).clamp(frame.y, frame.y + frame.height);
        final left = frame.x + padL;
        final right = math.max(left, frame.x + frame.width - padR);
        return AutoLayoutDropZone(
          frameId: frame.id,
          insertIndex: 0,
          lineStart: Offset(left, y),
          lineEnd: Offset(right, y),
        );
      }
    }

    int insertIndex = children.length;
    for (var i = 0; i < children.length; i++) {
      final center = children[i].bounds.center;
      final dragCoord = isHorizontal ? dragWorldCenter.dx : dragWorldCenter.dy;
      final childCoord = isHorizontal ? center.dx : center.dy;
      if (dragCoord < childCoord) {
        insertIndex = i;
        break;
      }
    }

    final halfGap = math.min(payload.itemSpacing / 2.0, 8.0);
    if (isHorizontal) {
      final double guideX;
      if (insertIndex == 0) {
        guideX = (children.first.x - halfGap).clamp(
          frame.x + 2.0,
          frame.x + frame.width - 2.0,
        );
      } else if (insertIndex == children.length) {
        guideX = (children.last.bounds.right + halfGap).clamp(
          frame.x + 2.0,
          frame.x + frame.width - 2.0,
        );
      } else {
        guideX =
            (children[insertIndex - 1].bounds.right + children[insertIndex].x) /
            2.0;
      }
      final top = frame.y + padT;
      final bottom = math.max(top, frame.y + frame.height - padB);
      return AutoLayoutDropZone(
        frameId: frame.id,
        insertIndex: insertIndex,
        lineStart: Offset(guideX, top),
        lineEnd: Offset(guideX, bottom),
      );
    } else {
      final double guideY;
      if (insertIndex == 0) {
        guideY = (children.first.y - halfGap).clamp(
          frame.y + 2.0,
          frame.y + frame.height - 2.0,
        );
      } else if (insertIndex == children.length) {
        guideY = (children.last.bounds.bottom + halfGap).clamp(
          frame.y + 2.0,
          frame.y + frame.height - 2.0,
        );
      } else {
        guideY =
            (children[insertIndex - 1].bounds.bottom +
                children[insertIndex].y) /
            2.0;
      }
      final left = frame.x + padL;
      final right = math.max(left, frame.x + frame.width - padR);
      return AutoLayoutDropZone(
        frameId: frame.id,
        insertIndex: insertIndex,
        lineStart: Offset(left, guideY),
        lineEnd: Offset(right, guideY),
      );
    }
  }

  static ({FramePayload framePayload, List<CanvasNode> children}) applyPreset({
    required CanvasNode frameNode,
    required List<CanvasNode> children,
    required CanvasLayoutPreset preset,
  }) {
    final payload = frameNode.payload;
    if (payload is! FramePayload) {
      return (
        framePayload: FramePayload(),
        children: List<CanvasNode>.from(children),
      );
    }

    switch (preset) {
      case CanvasLayoutPreset.freeform:
        return (
          framePayload: payload.copyWith(
            flow: FrameFlow.freeform,
            layoutDirection: AutoLayoutDirection.none,
          ),
          children: List<CanvasNode>.from(children),
        );
      case CanvasLayoutPreset.horizontal:
      case CanvasLayoutPreset.vertical:
        final nextPayload = payload.copyWith(
          flow: preset == CanvasLayoutPreset.horizontal
              ? FrameFlow.horizontal
              : FrameFlow.vertical,
          layoutDirection: preset == CanvasLayoutPreset.horizontal
              ? AutoLayoutDirection.horizontal
              : AutoLayoutDirection.vertical,
          layoutAlign: AutoLayoutAlign.start,
        );
        final (nextFrame, nextChildren) = applyLayout(
          frameNode: frameNode.copyWith(payload: nextPayload),
          children: children,
        );
        return (
          framePayload: nextFrame.payload as FramePayload,
          children: nextChildren,
        );
      case CanvasLayoutPreset.grid:
        final nextPayload = payload.copyWith(flow: FrameFlow.grid);
        final nextFrame = frameNode.copyWith(payload: nextPayload);
        return (
          framePayload: nextPayload,
          children: _applyFrameGridLayout(nextFrame, children, nextPayload),
        );
    }
  }

  static List<CanvasNode> _applyFrameGridLayout(
    CanvasNode frameNode,
    List<CanvasNode> children,
    FramePayload payload,
  ) {
    final sorted = List<CanvasNode>.from(children)
      ..sort((a, b) {
        final zOrder = a.zIndex.compareTo(b.zIndex);
        return zOrder != 0 ? zOrder : a.id.compareTo(b.id);
      });
    final columns = payload.gridColumnCount.clamp(1, 24);
    final trackWidth = sorted
        .map((node) => node.width)
        .fold<double>(0, math.max);
    final trackHeight = sorted
        .map((node) => node.height)
        .fold<double>(0, math.max);
    final positioned = <CanvasNode>[];
    for (var index = 0; index < sorted.length; index++) {
      final row = index ~/ columns;
      final column = index % columns;
      final child = sorted[index];
      final x =
          frameNode.x +
          payload.paddingLeft +
          column * (trackWidth + payload.itemSpacing) +
          (trackWidth - child.width) / 2;
      final y =
          frameNode.y +
          payload.paddingTop +
          row * (trackHeight + payload.itemSpacing) +
          (trackHeight - child.height) / 2;
      positioned.add(child.copyWith(x: x, y: y));
    }
    return positioned;
  }

  /// Recalculates child positions and updates frame dimensions if auto-layout is enabled.
  static (CanvasNode frameNode, List<CanvasNode> children) applyLayout({
    required CanvasNode frameNode,
    required List<CanvasNode> children,
  }) {
    if (frameNode.type != NodeType.frame ||
        frameNode.payload is! FramePayload) {
      return (frameNode, children);
    }

    final payload = frameNode.payload as FramePayload;
    final flow = payload.hasExplicitFlow
        ? payload.flow
        : switch (payload.layoutDirection) {
            AutoLayoutDirection.none => FrameFlow.freeform,
            AutoLayoutDirection.horizontal => FrameFlow.horizontal,
            AutoLayoutDirection.vertical => FrameFlow.vertical,
          };
    if (children.isEmpty) {
      return (frameNode, children);
    }

    // Stacki CSS store routing (single owner of flow geometry): when
    // the frame or any child carries Stacki style, the CSS engine
    // owns layout — margins reserve space, flex/grid follows tracks
    // and named areas, absolute children leave the flow. Native
    // frames without any Stacki style keep the legacy native layout
    // below. Never run both: the engine writes final x/y, so a
    // second pass would double-count margins.
    final stacki = payload.effectiveStackiStyle;
    final hasStackiStyle =
        stacki != StackiStyle.empty ||
        children.any(
          (child) => child.payload.effectiveStackiStyle != StackiStyle.empty,
        );
    if (hasStackiStyle) {
      return (
        frameNode,
        StackiLayoutEngine.layoutFrame(frame: frameNode, children: children),
      );
    }

    if (flow == FrameFlow.freeform) {
      return (frameNode, children);
    }

    if (flow == FrameFlow.grid) {
      return (frameNode, _applyFrameGridLayout(frameNode, children, payload));
    }

    final isHorizontal = flow == FrameFlow.horizontal;
    final padL = payload.paddingLeft;
    final padT = payload.paddingTop;
    final padR = payload.paddingRight;
    final padB = payload.paddingBottom;
    final spacing = payload.itemSpacing;
    final wrapGap = payload.crossAxisSpacing ?? spacing;
    final hugPrimary =
        payload.primaryAxisSizingMode == AutoLayoutSizingMode.hug;
    final hugCounter =
        payload.counterAxisSizingMode == AutoLayoutSizingMode.hug;

    final sortedChildren = List<CanvasNode>.from(children)
      ..sort((a, b) {
        final zOrder = a.zIndex.compareTo(b.zIndex);
        if (zOrder != 0) return zOrder;
        if (isHorizontal) {
          final xOrder = a.x.compareTo(b.x);
          return xOrder != 0 ? xOrder : a.id.compareTo(b.id);
        }
        final yOrder = a.y.compareTo(b.y);
        return yOrder != 0 ? yOrder : a.id.compareTo(b.id);
      });

    // Resolve effective counter alignment: if counterAxisAlign was left at
    // default `start` while legacy callers set `layoutAlign` to center/end,
    // preserve backward-compatible cross-axis centering/end alignment when
    // counterAxisAlign == start and neither wrap nor explicit counter alignment
    // differs; otherwise honor counterAxisAlign explicitly.
    final AutoLayoutAlign effectiveCounterAlign =
        payload.counterAxisAlign != AutoLayoutAlign.start
        ? payload.counterAxisAlign
        : ((payload.layoutAlign == AutoLayoutAlign.center ||
                  payload.layoutAlign == AutoLayoutAlign.end) &&
              !payload.layoutWrap)
        ? payload.layoutAlign
        : AutoLayoutAlign.start;

    if (payload.layoutWrap && !hugPrimary) {
      return _applyWrappedLayout(
        frameNode: frameNode,
        payload: payload,
        sortedChildren: sortedChildren,
        isHorizontal: isHorizontal,
        spacing: spacing,
        wrapGap: wrapGap,
        hugCounter: hugCounter,
        counterAlign: effectiveCounterAlign,
      );
    }

    final int childCount = sortedChildren.length;
    final double totalAvailablePrimary = math.max(
      0.0,
      isHorizontal
          ? (frameNode.width - padL - padR)
          : (frameNode.height - padT - padB),
    );
    final double totalAvailableCross = math.max(
      0.0,
      isHorizontal
          ? (frameNode.height - padT - padB)
          : (frameNode.width - padL - padR),
    );

    // 1. Apply Fill Container sizing on children when frame axis is Fixed.
    final sizedChildren = List<CanvasNode>.from(sortedChildren);
    if (!hugPrimary) {
      int fillPrimaryCount = 0;
      double fixedPrimaryTotal = 0.0;
      for (final child in sizedChildren) {
        final fillsPrimary = isHorizontal
            ? (child.constraints?.fillHorizontal ?? false)
            : (child.constraints?.fillVertical ?? false);
        if (fillsPrimary) {
          fillPrimaryCount++;
        } else {
          fixedPrimaryTotal += isHorizontal ? child.width : child.height;
        }
      }
      if (fillPrimaryCount > 0) {
        final totalGap = childCount > 1 ? (childCount - 1) * spacing : 0.0;
        final share = math.max(
          16.0,
          (totalAvailablePrimary - fixedPrimaryTotal - totalGap) /
              fillPrimaryCount,
        );
        for (var i = 0; i < sizedChildren.length; i++) {
          final child = sizedChildren[i];
          final fillsPrimary = isHorizontal
              ? (child.constraints?.fillHorizontal ?? false)
              : (child.constraints?.fillVertical ?? false);
          if (fillsPrimary) {
            sizedChildren[i] = isHorizontal
                ? child.copyWith(width: share)
                : child.copyWith(height: share);
          }
        }
      }
    }

    if (!hugCounter && totalAvailableCross >= 16.0) {
      for (var i = 0; i < sizedChildren.length; i++) {
        final child = sizedChildren[i];
        final fillsCross = isHorizontal
            ? (child.constraints?.fillVertical ?? false)
            : (child.constraints?.fillHorizontal ?? false);
        if (fillsCross) {
          sizedChildren[i] = isHorizontal
              ? child.copyWith(height: totalAvailableCross)
              : child.copyWith(width: totalAvailableCross);
        }
      }
    }

    // 2. Measure total primary span and max cross span after Fill adjustments.
    double totalChildrenPrimarySize = 0.0;
    double maxCrossSize = 0.0;
    for (final child in sizedChildren) {
      totalChildrenPrimarySize += isHorizontal ? child.width : child.height;
      final cross = isHorizontal ? child.height : child.width;
      if (cross > maxCrossSize) maxCrossSize = cross;
    }

    // 3. Apply Hug Contents to frame dimensions when enabled.
    final totalGaps = childCount > 1 ? (childCount - 1) * spacing : 0.0;
    double nextFrameWidth = frameNode.width;
    double nextFrameHeight = frameNode.height;
    if (isHorizontal) {
      if (hugPrimary) {
        nextFrameWidth = math.max(
          24.0,
          padL + totalChildrenPrimarySize + totalGaps + padR,
        );
      }
      if (hugCounter) {
        nextFrameHeight = math.max(24.0, padT + maxCrossSize + padB);
      }
    } else {
      if (hugPrimary) {
        nextFrameHeight = math.max(
          24.0,
          padT + totalChildrenPrimarySize + totalGaps + padB,
        );
      }
      if (hugCounter) {
        nextFrameWidth = math.max(24.0, padL + maxCrossSize + padR);
      }
    }
    final nextFrame = frameNode.copyWith(
      width: nextFrameWidth,
      height: nextFrameHeight,
    );

    final double effectiveAvailablePrimary = isHorizontal
        ? (nextFrame.width - padL - padR)
        : (nextFrame.height - padT - padB);
    final double effectiveAvailableCross = isHorizontal
        ? (nextFrame.height - padT - padB)
        : (nextFrame.width - padL - padR);

    double effectiveSpacing = spacing;
    double startPrimaryOffset = isHorizontal
        ? (nextFrame.x + padL)
        : (nextFrame.y + padT);

    if (payload.layoutAlign == AutoLayoutAlign.spaceBetween && childCount > 1) {
      final freeSpace = effectiveAvailablePrimary - totalChildrenPrimarySize;
      effectiveSpacing = freeSpace > 0 ? (freeSpace / (childCount - 1)) : 0.0;
    } else if (payload.layoutAlign == AutoLayoutAlign.center) {
      final totalLayoutSpan = totalChildrenPrimarySize + totalGaps;
      final freeSpace = effectiveAvailablePrimary - totalLayoutSpan;
      if (freeSpace > 0) {
        startPrimaryOffset += freeSpace / 2;
      }
    } else if (payload.layoutAlign == AutoLayoutAlign.end) {
      final totalLayoutSpan = totalChildrenPrimarySize + totalGaps;
      final freeSpace = effectiveAvailablePrimary - totalLayoutSpan;
      if (freeSpace > 0) {
        startPrimaryOffset += freeSpace;
      }
    }

    double currentOffset = startPrimaryOffset;
    final updatedChildren = <CanvasNode>[];

    for (final child in sizedChildren) {
      double childX = child.x;
      double childY = child.y;

      if (isHorizontal) {
        childX = currentOffset;
        switch (effectiveCounterAlign) {
          case AutoLayoutAlign.start:
          case AutoLayoutAlign.spaceBetween:
            childY = nextFrame.y + padT;
            break;
          case AutoLayoutAlign.center:
            childY =
                nextFrame.y +
                padT +
                (effectiveAvailableCross - child.height) / 2;
            break;
          case AutoLayoutAlign.end:
            childY = nextFrame.y + nextFrame.height - padB - child.height;
            break;
        }
        currentOffset += child.width + effectiveSpacing;
      } else {
        childY = currentOffset;
        switch (effectiveCounterAlign) {
          case AutoLayoutAlign.start:
          case AutoLayoutAlign.spaceBetween:
            childX = nextFrame.x + padL;
            break;
          case AutoLayoutAlign.center:
            childX =
                nextFrame.x +
                padL +
                (effectiveAvailableCross - child.width) / 2;
            break;
          case AutoLayoutAlign.end:
            childX = nextFrame.x + nextFrame.width - padR - child.width;
            break;
        }
        currentOffset += child.height + effectiveSpacing;
      }

      updatedChildren.add(child.copyWith(x: childX, y: childY));
    }

    return (nextFrame, updatedChildren);
  }

  static (CanvasNode, List<CanvasNode>) _applyWrappedLayout({
    required CanvasNode frameNode,
    required FramePayload payload,
    required List<CanvasNode> sortedChildren,
    required bool isHorizontal,
    required double spacing,
    required double wrapGap,
    required bool hugCounter,
    required AutoLayoutAlign counterAlign,
  }) {
    final padL = payload.paddingLeft;
    final padT = payload.paddingTop;
    final padR = payload.paddingRight;
    final padB = payload.paddingBottom;
    final maxPrimary = math.max(
      24.0,
      isHorizontal
          ? (frameNode.width - padL - padR)
          : (frameNode.height - padT - padB),
    );

    final lines = <List<CanvasNode>>[];
    var currentLine = <CanvasNode>[];
    var linePrimary = 0.0;

    for (final child in sortedChildren) {
      final itemPrimary = isHorizontal ? child.width : child.height;
      final needed = currentLine.isEmpty
          ? itemPrimary
          : linePrimary + spacing + itemPrimary;
      if (currentLine.isNotEmpty && needed > maxPrimary + 0.5) {
        lines.add(currentLine);
        currentLine = [child];
        linePrimary = itemPrimary;
      } else {
        currentLine.add(child);
        linePrimary = needed;
      }
    }
    if (currentLine.isNotEmpty) lines.add(currentLine);

    final lineCrossSizes = <double>[
      for (final line in lines)
        line.fold<double>(
          0.0,
          (acc, c) => math.max(acc, isHorizontal ? c.height : c.width),
        ),
    ];
    final totalCrossSpan =
        lineCrossSizes.fold<double>(0.0, (a, b) => a + b) +
        (lines.length > 1 ? (lines.length - 1) * wrapGap : 0.0);

    CanvasNode nextFrame = frameNode;
    if (hugCounter) {
      nextFrame = isHorizontal
          ? frameNode.copyWith(
              height: math.max(24.0, padT + totalCrossSpan + padB),
            )
          : frameNode.copyWith(
              width: math.max(24.0, padL + totalCrossSpan + padR),
            );
    }

    final updatedChildren = <CanvasNode>[];
    var crossCursor = isHorizontal
        ? (nextFrame.y + padT)
        : (nextFrame.x + padL);

    for (var li = 0; li < lines.length; li++) {
      final line = lines[li];
      final lineCross = lineCrossSizes[li];
      final itemsPrimary = line.fold<double>(
        0.0,
        (acc, c) => acc + (isHorizontal ? c.width : c.height),
      );
      final baseGaps = line.length > 1 ? (line.length - 1) * spacing : 0.0;
      double effectiveGap = spacing;
      double primaryCursor = isHorizontal
          ? (nextFrame.x + padL)
          : (nextFrame.y + padT);

      if (payload.layoutAlign == AutoLayoutAlign.spaceBetween &&
          line.length > 1) {
        final free = maxPrimary - itemsPrimary;
        effectiveGap = free > 0 ? free / (line.length - 1) : 0.0;
      } else if (payload.layoutAlign == AutoLayoutAlign.center) {
        final free = maxPrimary - (itemsPrimary + baseGaps);
        if (free > 0) primaryCursor += free / 2;
      } else if (payload.layoutAlign == AutoLayoutAlign.end) {
        final free = maxPrimary - (itemsPrimary + baseGaps);
        if (free > 0) primaryCursor += free;
      }

      for (final child in line) {
        final childCross = isHorizontal ? child.height : child.width;
        final crossOffset = switch (counterAlign) {
          AutoLayoutAlign.center => (lineCross - childCross) / 2,
          AutoLayoutAlign.end => lineCross - childCross,
          _ => 0.0,
        };
        if (isHorizontal) {
          updatedChildren.add(
            child.copyWith(x: primaryCursor, y: crossCursor + crossOffset),
          );
          primaryCursor += child.width + effectiveGap;
        } else {
          updatedChildren.add(
            child.copyWith(x: crossCursor + crossOffset, y: primaryCursor),
          );
          primaryCursor += child.height + effectiveGap;
        }
      }
      crossCursor += lineCross + wrapGap;
    }

    return (nextFrame, updatedChildren);
  }

  /// Infers Figma-like Auto Layout direction, average gap, and padded bounds
  /// from an arbitrary selection of nodes (used by Shift+A).
  static ({
    AutoLayoutDirection direction,
    double itemSpacing,
    double paddingHorizontal,
    double paddingVertical,
    Rect bounds,
  })
  inferFromSelection(List<CanvasNode> nodes) {
    if (nodes.isEmpty) {
      return (
        direction: AutoLayoutDirection.horizontal,
        itemSpacing: 12.0,
        paddingHorizontal: 16.0,
        paddingVertical: 16.0,
        bounds: const Rect.fromLTWH(0, 0, 120, 80),
      );
    }

    double minX = nodes.first.x;
    double minY = nodes.first.y;
    double maxX = nodes.first.x + nodes.first.width;
    double maxY = nodes.first.y + nodes.first.height;
    for (final n in nodes) {
      if (n.x < minX) minX = n.x;
      if (n.y < minY) minY = n.y;
      if (n.x + n.width > maxX) maxX = n.x + n.width;
      if (n.y + n.height > maxY) maxY = n.y + n.height;
    }

    if (nodes.length == 1) {
      const pad = 16.0;
      return (
        direction: AutoLayoutDirection.horizontal,
        itemSpacing: 12.0,
        paddingHorizontal: pad,
        paddingVertical: pad,
        bounds: Rect.fromLTRB(minX - pad, minY - pad, maxX + pad, maxY + pad),
      );
    }

    final spanX = maxX - minX;
    final spanY = maxY - minY;
    final isHorizontal = spanX >= spanY;
    final sorted = List<CanvasNode>.from(nodes)
      ..sort((a, b) => isHorizontal ? a.x.compareTo(b.x) : a.y.compareTo(b.y));

    final gaps = <double>[];
    for (var i = 1; i < sorted.length; i++) {
      final prev = sorted[i - 1];
      final curr = sorted[i];
      final gap = isHorizontal
          ? curr.x - (prev.x + prev.width)
          : curr.y - (prev.y + prev.height);
      if (gap >= 0) gaps.add(gap);
    }
    final avgGap = gaps.isEmpty
        ? 12.0
        : (gaps.reduce((a, b) => a + b) / gaps.length)
              .clamp(0.0, 120.0)
              .roundToDouble();

    const pad = 16.0;
    return (
      direction: isHorizontal
          ? AutoLayoutDirection.horizontal
          : AutoLayoutDirection.vertical,
      itemSpacing: avgGap,
      paddingHorizontal: pad,
      paddingVertical: pad,
      bounds: Rect.fromLTRB(minX - pad, minY - pad, maxX + pad, maxY + pad),
    );
  }

  /// Shrinks or expands [frame] tightly around its direct [children] plus
  /// frame padding when Auto Layout is active, matching Figma's Resize to Fit.
  static CanvasNode resizeFrameToFit({
    required CanvasNode frame,
    required List<CanvasNode> children,
  }) {
    if (frame.type != NodeType.frame ||
        frame.payload is! FramePayload ||
        children.isEmpty) {
      return frame;
    }
    final payload = frame.payload as FramePayload;
    final hasAutoLayout = payload.effectiveFlow != FrameFlow.freeform;
    final padL = hasAutoLayout ? payload.paddingLeft : 0.0;
    final padT = hasAutoLayout ? payload.paddingTop : 0.0;
    final padR = hasAutoLayout ? payload.paddingRight : 0.0;
    final padB = hasAutoLayout ? payload.paddingBottom : 0.0;

    double minX = children.first.x;
    double minY = children.first.y;
    double maxX = children.first.x + children.first.width;
    double maxY = children.first.y + children.first.height;
    for (final c in children) {
      if (c.x < minX) minX = c.x;
      if (c.y < minY) minY = c.y;
      if (c.x + c.width > maxX) maxX = c.x + c.width;
      if (c.y + c.height > maxY) maxY = c.y + c.height;
    }

    final nextX = minX - padL;
    final nextY = minY - padT;
    final nextW = math.max(24.0, (maxX - minX) + padL + padR);
    final nextH = math.max(24.0, (maxY - minY) + padT + padB);
    return frame.copyWith(x: nextX, y: nextY, width: nextW, height: nextH);
  }
}
