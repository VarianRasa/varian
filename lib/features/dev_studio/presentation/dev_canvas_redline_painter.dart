import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../domain/models/node.dart';
import '../../../domain/models/node_payload.dart';
import '../domain/dev_qa_a11y_auditor.dart';
import '../domain/dev_studio_models.dart';

/// Paints Figma Dev Mode overlays directly inside [CanvasPainter]:
/// - Redline distance measurements to parent frame and hovered sibling/node
/// - CSS Box Model translucent padding tint
/// - Frame Dev Ready status pills (`Ready for Dev`, `In Progress`, `Shipped`, etc.)
/// - Keyboard Focus / Tab Order numbered badges
/// - Spec Annotation indicator pins
abstract final class DevCanvasRedlinePainter {
  static const Color _redlineColor = Color(0xFFF43F5E);
  static const Color _paddingTint = Color(0x2E10B981);
  static const Color _contentTint = Color(0x1E3B82F6);
  static const Color _focusBadgeBg = Color(0xFF2563EB);

  static void paint({
    required Canvas canvas,
    required List<CanvasNode> nodes,
    required Set<String> selectedNodeIds,
    required String? hoveredNodeId,
    required double zoom,
    required DevStudioDocumentMeta meta,
    required DevCodegenOptions codegenOptions,
    required bool showRedlines,
    required bool showBoxModel,
    required bool showFocusOrder,
    required bool showStatusBadges,
    bool rtl = false,
  }) {
    final safeZoom = zoom.clamp(0.15, 8.0);
    final byId = {
      for (final n in nodes)
        if (n.visible) n.id: n,
    };

    // 1. Frame Ready-for-Dev status badges above top-level frames.
    if (showStatusBadges) {
      for (final node in byId.values) {
        if (node.type != NodeType.frame) continue;
        final status = meta.statusOf(node.id);
        if (status == DevReadyStatus.none) continue;
        _drawStatusPill(canvas, node, status, safeZoom);
      }
    }

    // 2. Spec Annotation pins on nodes with active annotations.
    if (meta.annotations.isNotEmpty) {
      final countByNode = <String, int>{};
      for (final a in meta.annotations) {
        if (!a.resolved) {
          countByNode[a.nodeId] = (countByNode[a.nodeId] ?? 0) + 1;
        }
      }
      for (final entry in countByNode.entries) {
        final node = byId[entry.key];
        if (node == null) continue;
        _drawAnnotationBadge(canvas, node, entry.value, safeZoom);
      }
    }

    // 3. Focus/Tab Order overlay badges.
    if (showFocusOrder) {
      final order = DevQaA11yAuditor.computeFocusOrder(
        byId.values.toList(growable: false),
        rtl: rtl,
      );
      for (final entry in order) {
        _drawFocusBadge(canvas, entry.bounds, entry.index, safeZoom);
      }
    }

    if (selectedNodeIds.isEmpty) return;
    final selected = byId[selectedNodeIds.first];
    if (selected == null) return;

    // 4. CSS Box Model padding/content highlight on selected Frame.
    if (showBoxModel && selected.payload is FramePayload) {
      _drawBoxModelOverlay(
        canvas,
        selected,
        selected.payload as FramePayload,
        safeZoom,
      );
    }

    if (!showRedlines) return;

    // 5. Distance redlines from selected node to hovered target (or parent).
    final hovered = hoveredNodeId != null && hoveredNodeId != selected.id
        ? byId[hoveredNodeId]
        : null;
    if (hovered != null) {
      _drawNodeToNodeRedlines(
        canvas,
        selected,
        hovered,
        safeZoom,
        codegenOptions,
      );
    } else if (selected.parentId != null && byId[selected.parentId!] != null) {
      _drawParentInsetRedlines(
        canvas,
        selected,
        byId[selected.parentId!]!,
        safeZoom,
        codegenOptions,
      );
    }
  }

  static void _drawBoxModelOverlay(
    Canvas canvas,
    CanvasNode node,
    FramePayload frame,
    double zoom,
  ) {
    final outer = node.bounds;
    final inner = Rect.fromLTRB(
      (outer.left + frame.paddingLeft).clamp(outer.left, outer.right),
      (outer.top + frame.paddingTop).clamp(outer.top, outer.bottom),
      (outer.right - frame.paddingRight).clamp(outer.left, outer.right),
      (outer.bottom - frame.paddingBottom).clamp(outer.top, outer.bottom),
    );
    final hasPadding =
        frame.paddingLeft > 0 ||
        frame.paddingTop > 0 ||
        frame.paddingRight > 0 ||
        frame.paddingBottom > 0;
    if (hasPadding) {
      final padPath = Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(outer)
        ..addRect(inner);
      canvas.drawPath(padPath, Paint()..color = _paddingTint);
    }
    canvas.drawRect(inner, Paint()..color = _contentTint);
    canvas.drawRect(
      inner,
      Paint()
        ..color = const Color(0x883B82F6)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0 / zoom,
    );
  }

  static void _drawParentInsetRedlines(
    Canvas canvas,
    CanvasNode child,
    CanvasNode parent,
    double zoom,
    DevCodegenOptions options,
  ) {
    final c = child.bounds;
    final p = parent.bounds;
    final midX = c.center.dx;
    final midY = c.center.dy;

    final left = c.left - p.left;
    final right = p.right - c.right;
    final top = c.top - p.top;
    final bottom = p.bottom - c.bottom;

    if (left > 0.5) {
      _drawMeasureLine(
        canvas,
        Offset(p.left, midY),
        Offset(c.left, midY),
        options.unit.format(
          left,
          remBase: options.remBase,
          scale: options.scale,
          parentExtent: p.width,
        ),
        zoom,
      );
    }
    if (right > 0.5) {
      _drawMeasureLine(
        canvas,
        Offset(c.right, midY),
        Offset(p.right, midY),
        options.unit.format(
          right,
          remBase: options.remBase,
          scale: options.scale,
          parentExtent: p.width,
        ),
        zoom,
      );
    }
    if (top > 0.5) {
      _drawMeasureLine(
        canvas,
        Offset(midX, p.top),
        Offset(midX, c.top),
        options.unit.format(
          top,
          remBase: options.remBase,
          scale: options.scale,
          parentExtent: p.height,
        ),
        zoom,
      );
    }
    if (bottom > 0.5) {
      _drawMeasureLine(
        canvas,
        Offset(midX, c.bottom),
        Offset(midX, p.bottom),
        options.unit.format(
          bottom,
          remBase: options.remBase,
          scale: options.scale,
          parentExtent: p.height,
        ),
        zoom,
      );
    }
  }

  static void _drawNodeToNodeRedlines(
    Canvas canvas,
    CanvasNode a,
    CanvasNode b,
    double zoom,
    DevCodegenOptions options,
  ) {
    final ra = a.bounds;
    final rb = b.bounds;

    // Highlight hovered target border subtly.
    canvas.drawRect(
      rb,
      Paint()
        ..color = _redlineColor.withValues(alpha: 0.75)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.25 / zoom,
    );

    // Horizontal gap
    if (rb.left >= ra.right) {
      final y = (math.max(ra.top, rb.top) + math.min(ra.bottom, rb.bottom)) / 2;
      final clampedY = ra.top <= rb.bottom && rb.top <= ra.bottom
          ? y
          : ra.center.dy;
      final gap = rb.left - ra.right;
      _drawMeasureLine(
        canvas,
        Offset(ra.right, clampedY),
        Offset(rb.left, clampedY),
        options.unit.format(
          gap,
          remBase: options.remBase,
          scale: options.scale,
        ),
        zoom,
      );
    } else if (ra.left >= rb.right) {
      final y = (math.max(ra.top, rb.top) + math.min(ra.bottom, rb.bottom)) / 2;
      final clampedY = ra.top <= rb.bottom && rb.top <= ra.bottom
          ? y
          : ra.center.dy;
      final gap = ra.left - rb.right;
      _drawMeasureLine(
        canvas,
        Offset(rb.right, clampedY),
        Offset(ra.left, clampedY),
        options.unit.format(
          gap,
          remBase: options.remBase,
          scale: options.scale,
        ),
        zoom,
      );
    }

    // Vertical gap
    if (rb.top >= ra.bottom) {
      final x = (math.max(ra.left, rb.left) + math.min(ra.right, rb.right)) / 2;
      final clampedX = ra.left <= rb.right && rb.left <= ra.right
          ? x
          : ra.center.dx;
      final gap = rb.top - ra.bottom;
      _drawMeasureLine(
        canvas,
        Offset(clampedX, ra.bottom),
        Offset(clampedX, rb.top),
        options.unit.format(
          gap,
          remBase: options.remBase,
          scale: options.scale,
        ),
        zoom,
      );
    } else if (ra.top >= rb.bottom) {
      final x = (math.max(ra.left, rb.left) + math.min(ra.right, rb.right)) / 2;
      final clampedX = ra.left <= rb.right && rb.left <= ra.right
          ? x
          : ra.center.dx;
      final gap = ra.top - rb.bottom;
      _drawMeasureLine(
        canvas,
        Offset(clampedX, rb.bottom),
        Offset(clampedX, ra.top),
        options.unit.format(
          gap,
          remBase: options.remBase,
          scale: options.scale,
        ),
        zoom,
      );
    }
  }

  static void _drawMeasureLine(
    Canvas canvas,
    Offset start,
    Offset end,
    String label,
    double zoom,
  ) {
    final linePaint = Paint()
      ..color = _redlineColor
      ..strokeWidth = 1.25 / zoom
      ..style = PaintingStyle.stroke;
    canvas.drawLine(start, end, linePaint);

    // End ticks
    final isHorizontal = (start.dy - end.dy).abs() < (start.dx - end.dx).abs();
    final tick = 4.0 / zoom;
    if (isHorizontal) {
      canvas.drawLine(
        Offset(start.dx, start.dy - tick),
        Offset(start.dx, start.dy + tick),
        linePaint,
      );
      canvas.drawLine(
        Offset(end.dx, end.dy - tick),
        Offset(end.dx, end.dy + tick),
        linePaint,
      );
    } else {
      canvas.drawLine(
        Offset(start.dx - tick, start.dy),
        Offset(start.dx + tick, start.dy),
        linePaint,
      );
      canvas.drawLine(
        Offset(end.dx - tick, end.dy),
        Offset(end.dx + tick, end.dy),
        linePaint,
      );
    }

    final mid = Offset((start.dx + end.dx) / 2, (start.dy + end.dy) / 2);
    _drawPillLabel(canvas, mid, label, _redlineColor, Colors.white, zoom);
  }

  static void _drawStatusPill(
    Canvas canvas,
    CanvasNode frame,
    DevReadyStatus status,
    double zoom,
  ) {
    final bg = switch (status) {
      DevReadyStatus.readyForDev => const Color(0xFF059669),
      DevReadyStatus.inProgress => const Color(0xFF2563EB),
      DevReadyStatus.inReview => const Color(0xFF7C3AED),
      DevReadyStatus.shipped => const Color(0xFF0F766E),
      DevReadyStatus.changedSinceHandoff => const Color(0xFFD97706),
      _ => const Color(0xFF475569),
    };
    final anchor = Offset(frame.x + (56 / zoom), frame.y - (14 / zoom));
    _drawPillLabel(
      canvas,
      anchor,
      status.label.toUpperCase(),
      bg,
      Colors.white,
      zoom,
    );
  }

  static void _drawFocusBadge(
    Canvas canvas,
    Rect bounds,
    int index,
    double zoom,
  ) {
    final center = Offset(bounds.left + (10 / zoom), bounds.top - (8 / zoom));
    _drawPillLabel(canvas, center, '$index', _focusBadgeBg, Colors.white, zoom);
  }

  static void _drawAnnotationBadge(
    Canvas canvas,
    CanvasNode node,
    int count,
    double zoom,
  ) {
    final anchor = Offset(
      node.x + node.width - (10 / zoom),
      node.y - (8 / zoom),
    );
    _drawPillLabel(
      canvas,
      anchor,
      'SPEC $count',
      const Color(0xFF0EA5E9),
      const Color(0xFF0F172A),
      zoom,
    );
  }

  static void _drawPillLabel(
    Canvas canvas,
    Offset center,
    String text,
    Color bg,
    Color fg,
    double zoom,
  ) {
    final fontSize = 10.5 / zoom;
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: fg,
          fontSize: fontSize,
          fontWeight: FontWeight.w700,
          fontFamily: 'Inter',
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    final padH = 5.0 / zoom;
    final padV = 2.0 / zoom;
    final rect = Rect.fromCenter(
      center: center,
      width: tp.width + padH * 2,
      height: tp.height + padV * 2,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(4.0 / zoom)),
      Paint()..color = bg,
    );
    tp.paint(canvas, Offset(rect.left + padH, rect.top + padV));
  }
}
