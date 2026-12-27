import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:varian/app/theme.dart';

/// Visual connector style for the Object Tree hierarchy, mirroring
/// `shadcn_flutter`'s `BranchLine` variants (`path`, `line`, and `none`).
enum ObjectTreeBranchStyle {
  /// Connected vertical rails with curved L/T elbow connectors.
  path,

  /// Clean vertical indentation guide rails without horizontal elbows.
  line,

  /// Pure structural indentation without visible connector strokes.
  none,
}

/// Paints hierarchical branch connector lines beside a nested Object Tree row.
///
/// Designed to span the full intrinsic height of a row so vertical rails join
/// seamlessly across siblings and subtrees without visual gaps.
class ObjectTreeBranchGuide extends StatelessWidget {
  static const int maxRenderedDepth = 6;

  final String nodeId;
  final int depth;
  final ObjectTreeBranchStyle style;
  final List<bool> ancestorHasNextSibling;
  final List<bool> ancestorIsActive;
  final bool isLastChild;
  final bool isActiveBranch;
  final bool hasVisibleChildren;
  final double indentWidth;

  const ObjectTreeBranchGuide({
    super.key,
    required this.nodeId,
    required this.depth,
    required this.style,
    required this.ancestorHasNextSibling,
    required this.ancestorIsActive,
    required this.isLastChild,
    required this.isActiveBranch,
    this.hasVisibleChildren = false,
    this.indentWidth = 16,
  });

  @override
  Widget build(BuildContext context) {
    final showParentStem =
        hasVisibleChildren &&
        style == ObjectTreeBranchStyle.path &&
        depth < maxRenderedDepth;
    if (depth <= 0 && !showParentStem) return const SizedBox.shrink();
    final renderedDepth = math.min(depth, maxRenderedDepth);
    final totalWidth = (renderedDepth + (showParentStem ? 1 : 0)) * indentWidth;

    if (style == ObjectTreeBranchStyle.none) {
      return SizedBox(width: renderedDepth * indentWidth);
    }

    final tokens = context.appTokens;
    final colorScheme = shadcn.Theme.of(context).colorScheme;
    final isHighContrast = MediaQuery.highContrastOf(context);
    final baseLineColor = isHighContrast
        ? tokens.text.withValues(alpha: 0.7)
        : Color.lerp(colorScheme.border, colorScheme.mutedForeground, 0.22)!;
    final activeLineColor = isHighContrast
        ? tokens.accent
        : tokens.accent.withValues(alpha: 0.72);

    return SizedBox(
      width: totalWidth,
      child: CustomPaint(
        key: ValueKey('object-tree-guide-$nodeId'),
        painter: ObjectTreeBranchPainter(
          depth: renderedDepth,
          clamped: depth > maxRenderedDepth,
          style: style,
          ancestorHasNextSibling: ancestorHasNextSibling,
          ancestorIsActive: ancestorIsActive,
          isLastChild: isLastChild,
          isActiveBranch: isActiveBranch,
          hasVisibleChildren: showParentStem,
          indentWidth: indentWidth,
          lineColor: baseLineColor,
          activeLineColor: activeLineColor,
        ),
      ),
    );
  }
}

/// Custom painter rendering crisp `shadcn_flutter`-inspired tree guide paths.
class ObjectTreeBranchPainter extends CustomPainter {
  final int depth;
  final bool clamped;
  final ObjectTreeBranchStyle style;
  final List<bool> ancestorHasNextSibling;
  final List<bool> ancestorIsActive;
  final bool isLastChild;
  final bool isActiveBranch;
  final bool hasVisibleChildren;
  final double indentWidth;
  final Color lineColor;
  final Color activeLineColor;

  const ObjectTreeBranchPainter({
    required this.depth,
    required this.clamped,
    required this.style,
    required this.ancestorHasNextSibling,
    required this.ancestorIsActive,
    required this.isLastChild,
    required this.isActiveBranch,
    this.hasVisibleChildren = false,
    required this.indentWidth,
    required this.lineColor,
    required this.activeLineColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if ((depth <= 0 && !hasVisibleChildren) ||
        size.height <= 0 ||
        size.width <= 0) {
      return;
    }

    final basePaint = Paint()
      ..color = lineColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final activePaint = Paint()
      ..color = activeLineColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.25
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // Subtle bridge stem beneath an expanded parent row so the vertical trunk
    // meets the first child row seamlessly without a margin gap.
    if (hasVisibleChildren && style == ObjectTreeBranchStyle.path) {
      final stemX =
          (depth * indentWidth + indentWidth / 2).floorToDouble() + 0.5;
      canvas.drawLine(
        Offset(stemX, math.max(0, size.height - 2.0)),
        Offset(stemX, size.height),
        isActiveBranch ? activePaint : basePaint,
      );
    }

    if (depth <= 0) return;

    final midY = (size.height / 2).roundToDouble() + 0.5;
    final ancestorLevels = depth - 1;

    // 1. Draw ancestor vertical continuation rails.
    for (var level = 0; level < ancestorLevels; level++) {
      final hasContinuation = style == ObjectTreeBranchStyle.line
          ? true
          : (level < ancestorHasNextSibling.length &&
                ancestorHasNextSibling[level]);
      if (!hasContinuation) continue;

      final isActive =
          level < ancestorIsActive.length && ancestorIsActive[level];
      final x = (level * indentWidth + indentWidth / 2).floorToDouble() + 0.5;
      canvas.drawLine(
        Offset(x, 0),
        Offset(x, size.height),
        isActive ? activePaint : basePaint,
      );
    }

    // 2. Draw current node connector in the final indent column.
    final currentLevel = depth - 1;
    final cx =
        (currentLevel * indentWidth + indentWidth / 2).floorToDouble() + 0.5;
    final endX = depth * indentWidth - 1.5;
    final paint = isActiveBranch ? activePaint : basePaint;

    if (style == ObjectTreeBranchStyle.line) {
      canvas.drawLine(Offset(cx, 0), Offset(cx, size.height), paint);
      return;
    }

    // Connected path style: curved L-elbow for last child, T-branch otherwise.
    final cornerRadius = math.min(4.0, math.min(indentWidth * 0.3, midY));
    if (isLastChild) {
      final elbowPath = Path()
        ..moveTo(cx, 0)
        ..lineTo(cx, math.max(0, midY - cornerRadius))
        ..quadraticBezierTo(cx, midY, math.min(endX, cx + cornerRadius), midY)
        ..lineTo(endX, midY);
      canvas.drawPath(elbowPath, paint);
    } else {
      // Continuous vertical trunk for following siblings.
      canvas.drawLine(Offset(cx, 0), Offset(cx, size.height), paint);
      // Curved shoulder branching into the current row.
      final branchPath = Path()
        ..moveTo(cx, math.max(0, midY - cornerRadius))
        ..quadraticBezierTo(cx, midY, math.min(endX, cx + cornerRadius), midY)
        ..lineTo(endX, midY);
      canvas.drawPath(branchPath, paint);
    }

    // Subtle double-rail cue on leftmost edge when depth exceeds maxRenderedDepth.
    if (clamped) {
      final clampX = (indentWidth * 0.25).floorToDouble() + 0.5;
      canvas.drawLine(
        Offset(clampX, 2),
        Offset(clampX, size.height - 2),
        basePaint..color = lineColor.withValues(alpha: 0.45),
      );
    }
  }

  @override
  bool shouldRepaint(covariant ObjectTreeBranchPainter oldDelegate) {
    return oldDelegate.depth != depth ||
        oldDelegate.clamped != clamped ||
        oldDelegate.style != style ||
        oldDelegate.isLastChild != isLastChild ||
        oldDelegate.isActiveBranch != isActiveBranch ||
        oldDelegate.hasVisibleChildren != hasVisibleChildren ||
        oldDelegate.indentWidth != indentWidth ||
        oldDelegate.lineColor != lineColor ||
        oldDelegate.activeLineColor != activeLineColor ||
        !listEquals(
          oldDelegate.ancestorHasNextSibling,
          ancestorHasNextSibling,
        ) ||
        !listEquals(oldDelegate.ancestorIsActive, ancestorIsActive);
  }
}
