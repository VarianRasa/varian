import 'dart:math' as math;
import 'dart:ui';

import '../../../domain/models/node.dart';
import '../../../domain/models/node_payload.dart';
import '../domain/canvas_precision.dart';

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
      if (payload.layoutDirection != AutoLayoutDirection.horizontal &&
          payload.layoutDirection != AutoLayoutDirection.vertical) {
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
    final isHorizontal =
        payload.layoutDirection == AutoLayoutDirection.horizontal;

    final children = allNodes
        .where(
          (n) =>
              n.parentId == frame.id &&
              n.visible &&
              !draggingNodeIds.contains(n.id),
        )
        .toList();
    children.sort(
      (a, b) => isHorizontal ? a.x.compareTo(b.x) : a.y.compareTo(b.y),
    );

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
            layoutDirection: AutoLayoutDirection.none,
          ),
          children: List<CanvasNode>.from(children),
        );
      case CanvasLayoutPreset.horizontal:
      case CanvasLayoutPreset.vertical:
        final nextPayload = payload.copyWith(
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
        final columns = children.isEmpty
            ? 1
            : math.sqrt(children.length.toDouble()).ceil();
        final innerWidth =
            (frameNode.width - payload.paddingLeft - payload.paddingRight)
                .clamp(1.0, double.infinity);
        final innerHeight =
            (frameNode.height - payload.paddingTop - payload.paddingBottom)
                .clamp(1.0, double.infinity);
        final cellWidth = innerWidth / columns;
        final rows = (children.length / columns).ceil();
        final cellHeight = innerHeight / rows;
        final positioned = <CanvasNode>[];
        for (var index = 0; index < children.length; index++) {
          final row = index ~/ columns;
          final column = index % columns;
          final child = children[index];
          final x = frameNode.x + payload.paddingLeft + column * cellWidth;
          final y = frameNode.y + payload.paddingTop + row * cellHeight;
          positioned.add(
            child.copyWith(
              x: x + (cellWidth - child.width).clamp(0.0, double.infinity) / 2,
              y:
                  y +
                  (cellHeight - child.height).clamp(0.0, double.infinity) / 2,
            ),
          );
        }
        return (
          framePayload: payload.copyWith(
            layoutDirection: AutoLayoutDirection.none,
          ),
          children: positioned,
        );
    }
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
    if (payload.layoutDirection == AutoLayoutDirection.none ||
        children.isEmpty) {
      return (frameNode, children);
    }

    final isHorizontal =
        payload.layoutDirection == AutoLayoutDirection.horizontal;
    final padL = payload.paddingLeft;
    final padT = payload.paddingTop;
    final padR = payload.paddingRight;
    final padB = payload.paddingBottom;
    final spacing = payload.itemSpacing;

    final sortedChildren = List<CanvasNode>.from(children)
      ..sort((a, b) => isHorizontal ? a.x.compareTo(b.x) : a.y.compareTo(b.y));

    // Calculate total primary size of all children
    double totalChildrenPrimarySize = 0.0;
    for (final child in sortedChildren) {
      totalChildrenPrimarySize += isHorizontal ? child.width : child.height;
    }

    final int childCount = sortedChildren.length;
    final double totalAvailablePrimary = isHorizontal
        ? (frameNode.width - padL - padR)
        : (frameNode.height - padT - padB);

    double effectiveSpacing = spacing;
    double startPrimaryOffset = isHorizontal
        ? (frameNode.x + padL)
        : (frameNode.y + padT);

    if (payload.layoutAlign == AutoLayoutAlign.spaceBetween && childCount > 1) {
      final freeSpace = totalAvailablePrimary - totalChildrenPrimarySize;
      effectiveSpacing = freeSpace > 0 ? (freeSpace / (childCount - 1)) : 0.0;
    } else if (payload.layoutAlign == AutoLayoutAlign.center) {
      final totalLayoutSpan =
          totalChildrenPrimarySize +
          (childCount > 1 ? (childCount - 1) * spacing : 0.0);
      final freeSpace = totalAvailablePrimary - totalLayoutSpan;
      if (freeSpace > 0) {
        startPrimaryOffset += freeSpace / 2;
      }
    } else if (payload.layoutAlign == AutoLayoutAlign.end) {
      final totalLayoutSpan =
          totalChildrenPrimarySize +
          (childCount > 1 ? (childCount - 1) * spacing : 0.0);
      final freeSpace = totalAvailablePrimary - totalLayoutSpan;
      if (freeSpace > 0) {
        startPrimaryOffset += freeSpace;
      }
    }

    double currentOffset = startPrimaryOffset;
    double maxCrossSize = 0.0;
    final updatedChildren = <CanvasNode>[];

    for (final child in sortedChildren) {
      double childX = child.x;
      double childY = child.y;

      if (isHorizontal) {
        childX = currentOffset;
        switch (payload.layoutAlign) {
          case AutoLayoutAlign.start:
          case AutoLayoutAlign.spaceBetween:
            childY = frameNode.y + padT;
            break;
          case AutoLayoutAlign.center:
            final crossAvailable = frameNode.height - padT - padB;
            childY = frameNode.y + padT + (crossAvailable - child.height) / 2;
            break;
          case AutoLayoutAlign.end:
            childY = frameNode.y + frameNode.height - padB - child.height;
            break;
        }

        currentOffset += child.width + effectiveSpacing;
        if (child.height > maxCrossSize) maxCrossSize = child.height;
      } else {
        childY = currentOffset;
        switch (payload.layoutAlign) {
          case AutoLayoutAlign.start:
          case AutoLayoutAlign.spaceBetween:
            childX = frameNode.x + padL;
            break;
          case AutoLayoutAlign.center:
            final crossAvailable = frameNode.width - padL - padR;
            childX = frameNode.x + padL + (crossAvailable - child.width) / 2;
            break;
          case AutoLayoutAlign.end:
            childX = frameNode.x + frameNode.width - padR - child.width;
            break;
        }

        currentOffset += child.height + effectiveSpacing;
        if (child.width > maxCrossSize) maxCrossSize = child.width;
      }

      updatedChildren.add(child.copyWith(x: childX, y: childY));
    }

    return (frameNode, updatedChildren);
  }
}
