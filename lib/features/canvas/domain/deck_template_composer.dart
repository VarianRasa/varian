import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../../../domain/models/node.dart';
import '../../../domain/models/node_payload.dart';
import '../state/workspace_studio_provider.dart';

/// Composes ready-to-edit presentation slides, banners, and posters as a
/// parent [NodeType.frame] with nested [CanvasNode] children, and provides
/// tidy row alignment and full-subtree slide duplication helpers.
class DeckTemplateComposer {
  const DeckTemplateComposer._();

  static const double slideGap = 64.0;

  /// Computes a clean non-overlapping world origin for the next deck artboard.
  static Offset computeNextSlideOrigin(
    List<CanvasNode> existingFrames, {
    required Offset fallbackCenterWorld,
    required double frameWidth,
    required double frameHeight,
  }) {
    if (existingFrames.isEmpty) {
      return Offset(
        fallbackCenterWorld.dx - (frameWidth / 2),
        fallbackCenterWorld.dy - (frameHeight / 2),
      );
    }
    var rightmost = existingFrames.first;
    for (final frame in existingFrames) {
      if ((frame.x + frame.width) > (rightmost.x + rightmost.width)) {
        rightmost = frame;
      }
    }
    return Offset(rightmost.x + rightmost.width + slideGap, rightmost.y);
  }

  /// Generates a parent [NodeType.frame] and any nested template elements.
  static List<CanvasNode> compose({
    required WorkspaceDeckFormat format,
    required WorkspaceDeckTemplate template,
    required WorkspaceDeckTheme theme,
    required List<CanvasNode> existingFrames,
    required Offset fallbackCenterWorld,
    String? pageId,
    String Function()? generateId,
  }) {
    final nextId = generateId ?? const Uuid().v4;
    final frameW = format.widthPx.toDouble() * 0.5;
    final frameH = format.heightPx.toDouble() * 0.5;
    final origin = computeNextSlideOrigin(
      existingFrames,
      fallbackCenterWorld: fallbackCenterWorld,
      frameWidth: frameW,
      frameHeight: frameH,
    );

    final bgColor = Color(theme.backgroundArgb);
    final surfaceColor = Color(theme.surfaceArgb);
    final accentColor = Color(theme.accentArgb);
    final inkColor = Color(theme.inkArgb);
    final mutedColor = Color(theme.mutedInkArgb);

    final slideNumber = existingFrames.length + 1;
    final frameId = nextId();
    final frameNode = CanvasNode(
      id: frameId,
      type: NodeType.frame,
      x: origin.dx,
      y: origin.dy,
      width: frameW,
      height: frameH,
      pageId: pageId,
      name: '${format.label} #$slideNumber',
      payload: FramePayload(
        name: '${format.label} #$slideNumber',
        background: bgColor,
        borderColor: accentColor.withValues(alpha: 0.45),
        borderWidth: 1.5,
        cornerRadius: 12.0,
        isLandscape: format.widthPx >= format.heightPx,
      ),
    );

    if (template == WorkspaceDeckTemplate.blank) {
      return [frameNode];
    }

    final padX = math.max(24.0, frameW * 0.065);
    final padY = math.max(20.0, frameH * 0.09);
    final contentW = math.max(120.0, frameW - padX * 2);
    final contentH = math.max(96.0, frameH - padY * 2);
    final titleFontSize = (math.min(frameW, frameH) * 0.072).clamp(20.0, 46.0);
    final bodyFontSize = (math.min(frameW, frameH) * 0.032).clamp(13.0, 20.0);
    final isCompactBanner = frameH < 300.0;

    final children = <CanvasNode>[];

    switch (template) {
      case WorkspaceDeckTemplate.blank:
        break;
      case WorkspaceDeckTemplate.titleHero:
        final pillW = math.min(contentW * 0.45, 190.0);
        children.add(
          CanvasNode(
            id: nextId(),
            type: NodeType.rectangle,
            x: origin.dx + padX,
            y: origin.dy + padY,
            width: pillW,
            height: 30,
            parentId: frameId,
            pageId: pageId,
            name: 'Eyebrow Badge',
            payload: ShapePayload(
              label: 'SLIDE $slideNumber',
              fill: accentColor.withValues(alpha: 0.16),
              stroke: accentColor,
              strokeWidth: 1.2,
              cornerRadius: 999.0,
              labelColor: accentColor,
            ),
          ),
        );
        final titleTop = origin.dy + padY + (isCompactBanner ? 38.0 : 54.0);
        final titleH = math.min(contentH * 0.46, titleFontSize * 2.8);
        children.add(
          CanvasNode(
            id: nextId(),
            type: NodeType.text,
            x: origin.dx + padX,
            y: titleTop,
            width: contentW * 0.88,
            height: titleH,
            parentId: frameId,
            pageId: pageId,
            name: 'Deck Headline',
            payload: TextPayload(
              text: 'Key Story & Visual Direction',
              fontSize: titleFontSize,
              fontWeight: FontWeight.w700,
              color: inkColor,
              lineHeight: 1.15,
            ),
          ),
        );
        final subTop = math.min(
          origin.dy + frameH - padY - 36.0,
          titleTop + titleH + (isCompactBanner ? 6.0 : 12.0),
        );
        children.add(
          CanvasNode(
            id: nextId(),
            type: NodeType.text,
            x: origin.dx + padX,
            y: subTop,
            width: contentW * 0.78,
            height: math.max(32.0, origin.dy + frameH - padY - subTop),
            parentId: frameId,
            pageId: pageId,
            name: 'Deck Subtitle',
            payload: TextPayload(
              text:
                  'Double-click any block to edit copy, swap palette, or present live.',
              fontSize: bodyFontSize,
              color: mutedColor,
              lineHeight: 1.35,
            ),
          ),
        );
      case WorkspaceDeckTemplate.twoColumnSplit:
        final headerH = math.min(54.0, contentH * 0.2);
        children.add(
          CanvasNode(
            id: nextId(),
            type: NodeType.text,
            x: origin.dx + padX,
            y: origin.dy + padY,
            width: contentW,
            height: headerH,
            parentId: frameId,
            pageId: pageId,
            name: 'Split Header',
            payload: TextPayload(
              text: 'Comparison & Structure',
              fontSize: (titleFontSize * 0.78).clamp(18.0, 34.0),
              fontWeight: FontWeight.w700,
              color: inkColor,
            ),
          ),
        );
        final gap = math.max(16.0, frameW * 0.03);
        final colW = (contentW - gap) / 2;
        final colTop = origin.dy + padY + headerH + 12.0;
        final colH = math.max(72.0, origin.dy + frameH - padY - colTop);

        children.add(
          CanvasNode(
            id: nextId(),
            type: NodeType.rectangle,
            x: origin.dx + padX,
            y: colTop,
            width: colW,
            height: colH,
            parentId: frameId,
            pageId: pageId,
            name: 'Left Panel',
            payload: ShapePayload(
              label: '',
              fill: surfaceColor,
              stroke: accentColor.withValues(alpha: 0.35),
              strokeWidth: 1.0,
              cornerRadius: 12.0,
              labelColor: inkColor,
            ),
          ),
        );
        children.add(
          CanvasNode(
            id: nextId(),
            type: NodeType.text,
            x: origin.dx + padX + 18.0,
            y: colTop + 18.0,
            width: math.max(60.0, colW - 36.0),
            height: math.max(40.0, colH - 36.0),
            parentId: frameId,
            pageId: pageId,
            name: 'Left Column Copy',
            payload: TextPayload(
              text:
                  'Current Challenge\n- Fragmented decks & assets\n- Manual resizing across channels',
              fontSize: bodyFontSize,
              color: inkColor,
              lineHeight: 1.45,
            ),
          ),
        );
        final rightX = origin.dx + padX + colW + gap;
        children.add(
          CanvasNode(
            id: nextId(),
            type: NodeType.rectangle,
            x: rightX,
            y: colTop,
            width: colW,
            height: colH,
            parentId: frameId,
            pageId: pageId,
            name: 'Right Panel',
            payload: ShapePayload(
              label: '',
              fill: accentColor.withValues(alpha: 0.12),
              stroke: accentColor,
              strokeWidth: 1.2,
              cornerRadius: 12.0,
              labelColor: inkColor,
            ),
          ),
        );
        children.add(
          CanvasNode(
            id: nextId(),
            type: NodeType.text,
            x: rightX + 18.0,
            y: colTop + 18.0,
            width: math.max(60.0, colW - 36.0),
            height: math.max(40.0, colH - 36.0),
            parentId: frameId,
            pageId: pageId,
            name: 'Right Column Copy',
            payload: TextPayload(
              text:
                  'Unified Solution\n- Live multi-format slides\n- Instant Present mode on canvas',
              fontSize: bodyFontSize,
              color: inkColor,
              lineHeight: 1.45,
            ),
          ),
        );
      case WorkspaceDeckTemplate.metricDashboard:
        final headerH = math.min(50.0, contentH * 0.22);
        children.add(
          CanvasNode(
            id: nextId(),
            type: NodeType.text,
            x: origin.dx + padX,
            y: origin.dy + padY,
            width: contentW,
            height: headerH,
            parentId: frameId,
            pageId: pageId,
            name: 'KPI Heading',
            payload: TextPayload(
              text: 'Quarter Highlights',
              fontSize: (titleFontSize * 0.78).clamp(18.0, 34.0),
              fontWeight: FontWeight.w700,
              color: inkColor,
            ),
          ),
        );
        final cardGap = math.max(14.0, frameW * 0.025);
        final cardW = (contentW - cardGap * 2) / 3;
        final cardTop = origin.dy + padY + headerH + 14.0;
        final cardH = math.max(72.0, origin.dy + frameH - padY - cardTop);
        const kpis = <({String metric, String caption})>[
          (metric: '+42%', caption: 'Deck Velocity'),
          (metric: '3.2x', caption: 'Campaign Reach'),
          (metric: '99.4%', caption: 'Brand Consistency'),
        ];
        for (var i = 0; i < kpis.length; i++) {
          final cx = origin.dx + padX + i * (cardW + cardGap);
          children.add(
            CanvasNode(
              id: nextId(),
              type: NodeType.rectangle,
              x: cx,
              y: cardTop,
              width: cardW,
              height: cardH,
              parentId: frameId,
              pageId: pageId,
              name: 'KPI Card ${i + 1}',
              payload: ShapePayload(
                label: '',
                fill: surfaceColor,
                stroke: accentColor.withValues(alpha: 0.35),
                strokeWidth: 1.0,
                cornerRadius: 12.0,
                labelColor: inkColor,
              ),
            ),
          );
          children.add(
            CanvasNode(
              id: nextId(),
              type: NodeType.text,
              x: cx + 14.0,
              y: cardTop + 18.0,
              width: math.max(48.0, cardW - 28.0),
              height: math.max(36.0, cardH - 36.0),
              parentId: frameId,
              pageId: pageId,
              name: 'KPI Metric ${i + 1}',
              payload: TextPayload(
                text: '${kpis[i].metric}\n${kpis[i].caption}',
                fontSize: (bodyFontSize * 1.15).clamp(14.0, 24.0),
                fontWeight: FontWeight.w700,
                color: i == 0 ? accentColor : inkColor,
                lineHeight: 1.35,
              ),
            ),
          );
        }
      case WorkspaceDeckTemplate.quotePoster:
        final quoteH = contentH * 0.54;
        final quoteTop = origin.dy + padY + contentH * 0.14;
        children.add(
          CanvasNode(
            id: nextId(),
            type: NodeType.text,
            x: origin.dx + padX,
            y: quoteTop,
            width: contentW,
            height: math.max(48.0, quoteH),
            parentId: frameId,
            pageId: pageId,
            name: 'Poster Statement',
            payload: TextPayload(
              text:
                  '"Design once on canvas. Ship as a deck, banner, or poster."',
              fontSize: titleFontSize,
              fontWeight: FontWeight.w700,
              textAlign: TextAlign.center,
              color: inkColor,
              lineHeight: 1.2,
            ),
          ),
        );
        final ctaW = math.min(contentW * 0.6, 220.0);
        children.add(
          CanvasNode(
            id: nextId(),
            type: NodeType.rectangle,
            x: origin.dx + (frameW - ctaW) / 2,
            y: math.min(
              origin.dy + frameH - padY - 38.0,
              quoteTop + quoteH + 12.0,
            ),
            width: ctaW,
            height: 36.0,
            parentId: frameId,
            pageId: pageId,
            name: 'Poster CTA Pill',
            payload: ShapePayload(
              label: 'LAUNCH CAMPAIGN',
              fill: accentColor,
              stroke: accentColor,
              strokeWidth: 1.0,
              cornerRadius: 999.0,
              labelColor: theme == WorkspaceDeckTheme.paper
                  ? Colors.white
                  : const Color(0xFF0F172A),
            ),
          ),
        );
    }

    return [frameNode, ...children];
  }

  /// Aligns all frames on a page cleanly into a horizontal presentation strip
  /// while moving each frame's nested descendants along with it.
  static List<CanvasNode> computeTidyMoves(
    List<CanvasNode> pageNodes, {
    double gap = slideGap,
  }) {
    final frames = pageNodes
        .where(
          (n) =>
              n.type == NodeType.frame &&
              n.payload is FramePayload &&
              n.parentId == null,
        )
        .toList(growable: false);
    if (frames.length < 2) return const [];

    final sorted = [...frames]
      ..sort((a, b) {
        final cmpX = a.x.compareTo(b.x);
        return cmpX != 0 ? cmpX : a.y.compareTo(b.y);
      });

    final anchorY = sorted.first.y;
    var cursorX = sorted.first.x;
    final childrenByParent = <String, List<CanvasNode>>{};
    for (final node in pageNodes) {
      final pid = node.parentId;
      if (pid != null) {
        childrenByParent.putIfAbsent(pid, () => []).add(node);
      }
    }

    final updates = <CanvasNode>[];
    for (final frame in sorted) {
      if (!frame.locked) {
        final dx = cursorX - frame.x;
        final dy = anchorY - frame.y;
        if (dx.abs() > 0.5 || dy.abs() > 0.5) {
          updates.add(frame.copyWith(x: cursorX, y: anchorY));
          _collectShiftedDescendants(
            frame.id,
            dx,
            dy,
            childrenByParent,
            updates,
          );
        }
      }
      cursorX += frame.width + gap;
    }
    return updates;
  }

  static void _collectShiftedDescendants(
    String parentId,
    double dx,
    double dy,
    Map<String, List<CanvasNode>> childrenByParent,
    List<CanvasNode> out,
  ) {
    final kids = childrenByParent[parentId];
    if (kids == null) return;
    for (final kid in kids) {
      out.add(kid.copyWith(x: kid.x + dx, y: kid.y + dy));
      _collectShiftedDescendants(kid.id, dx, dy, childrenByParent, out);
    }
  }

  /// Duplicates [sourceFrame] and all of its nested descendant nodes to the
  /// right of all existing frames so slides never stack on top of each other.
  static List<CanvasNode> buildDuplicateSlide(
    CanvasNode sourceFrame,
    List<CanvasNode> pageNodes, {
    String Function()? generateId,
    double gap = slideGap,
  }) {
    final nextId = generateId ?? const Uuid().v4;
    final existingFrames = pageNodes
        .where((n) => n.type == NodeType.frame && n.payload is FramePayload)
        .toList(growable: false);
    final origin = computeNextSlideOrigin(
      existingFrames,
      fallbackCenterWorld: Offset(
        sourceFrame.x + sourceFrame.width + gap + sourceFrame.width / 2,
        sourceFrame.y + sourceFrame.height / 2,
      ),
      frameWidth: sourceFrame.width,
      frameHeight: sourceFrame.height,
    );
    final dx = origin.dx - sourceFrame.x;
    final dy = origin.dy - sourceFrame.y;

    final childrenByParent = <String, List<CanvasNode>>{};
    for (final node in pageNodes) {
      final pid = node.parentId;
      if (pid != null) {
        childrenByParent.putIfAbsent(pid, () => []).add(node);
      }
    }

    final clonedFrameId = nextId();
    final sourcePayload = sourceFrame.payload as FramePayload;
    final copyName = '${sourcePayload.name} Copy';
    final clonedFrame = sourceFrame.copyWith(
      id: clonedFrameId,
      x: origin.dx,
      y: origin.dy,
      name: copyName,
      payload: sourcePayload.copyWith(name: copyName),
    );

    final clones = <CanvasNode>[clonedFrame];
    void cloneKids(String oldParentId, String newParentId) {
      final kids = childrenByParent[oldParentId];
      if (kids == null) return;
      for (final kid in kids) {
        final newKidId = nextId();
        clones.add(
          kid.copyWith(
            id: newKidId,
            parentId: newParentId,
            x: kid.x + dx,
            y: kid.y + dy,
          ),
        );
        cloneKids(kid.id, newKidId);
      }
    }

    cloneKids(sourceFrame.id, clonedFrameId);
    return clones;
  }
}
