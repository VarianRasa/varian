import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../../../app/theme.dart';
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

  /// Returns ordered top-level slide frames on a page (excluding hidden and
  /// nested child frames), sorted left-to-right then top-to-bottom.
  static List<CanvasNode> sortedSlideFrames(List<CanvasNode> pageNodes) {
    final allFrameIds = pageNodes
        .where(
          (node) =>
              node.visible &&
              node.type == NodeType.frame &&
              node.payload is FramePayload,
        )
        .map((node) => node.id)
        .toSet();
    final frames =
        pageNodes
            .where(
              (node) =>
                  node.visible &&
                  node.type == NodeType.frame &&
                  node.payload is FramePayload &&
                  (node.parentId == null ||
                      !allFrameIds.contains(node.parentId)),
            )
            .toList(growable: false)
          ..sort((a, b) {
            final cmpX = a.x.compareTo(b.x);
            return cmpX != 0 ? cmpX : a.y.compareTo(b.y);
          });
    return frames;
  }

  /// Re-lays out top-level slide frames and their recursive descendants along
  /// a tidy horizontal strip matching [orderedFrameIds].
  static List<CanvasNode> computeReorderMoves(
    List<CanvasNode> pageNodes,
    List<String> orderedFrameIds, {
    double gap = slideGap,
  }) {
    final currentFrames = sortedSlideFrames(pageNodes);
    if (currentFrames.length < 2) return const [];
    final frameById = {for (final f in currentFrames) f.id: f};
    final ordered = <CanvasNode>[];
    final seen = <String>{};
    for (final id in orderedFrameIds) {
      final frame = frameById[id];
      if (frame != null && seen.add(id)) {
        ordered.add(frame);
      }
    }
    for (final frame in currentFrames) {
      if (seen.add(frame.id)) {
        ordered.add(frame);
      }
    }

    var minX = currentFrames.first.x;
    var anchorY = currentFrames.first.y;
    for (final f in currentFrames) {
      if (f.x < minX) minX = f.x;
      if (f.y < anchorY) anchorY = f.y;
    }

    final childrenByParent = _groupChildrenByParent(pageNodes);
    final updates = <CanvasNode>[];
    var cursorX = minX;
    for (final frame in ordered) {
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

  /// Collects [targetFrame] and all of its recursive descendant IDs for deletion.
  static List<String> buildDeleteSlideIds(
    CanvasNode targetFrame,
    List<CanvasNode> pageNodes,
  ) {
    final childrenByParent = _groupChildrenByParent(pageNodes);
    final ids = <String>[targetFrame.id];
    void collect(String parentId) {
      final kids = childrenByParent[parentId];
      if (kids == null) return;
      for (final kid in kids) {
        ids.add(kid.id);
        collect(kid.id);
      }
    }

    collect(targetFrame.id);
    return ids;
  }

  /// Composes a new slide matching [referenceFrame]'s dimensions and palette
  /// placed cleanly after all existing frames.
  static List<CanvasNode> composeMatchingSlide({
    required CanvasNode referenceFrame,
    required WorkspaceDeckTemplate template,
    required List<CanvasNode> existingFrames,
    String? pageId,
    String Function()? generateId,
  }) {
    final refPayload = referenceFrame.payload as FramePayload;
    final matchingTheme = inferClosestTheme(refPayload.background);
    final format = WorkspaceDeckFormat.values.firstWhere(
      (f) =>
          (f.widthPx * 0.5 - referenceFrame.width).abs() < 2.0 &&
          (f.heightPx * 0.5 - referenceFrame.height).abs() < 2.0,
      orElse: () => WorkspaceDeckFormat.slide16x9,
    );
    final nodes = compose(
      format: format,
      template: template,
      theme: matchingTheme,
      existingFrames: existingFrames,
      fallbackCenterWorld: Offset(
        referenceFrame.x + referenceFrame.width + slideGap,
        referenceFrame.y,
      ),
      pageId: pageId,
      generateId: generateId,
    );
    if (nodes.isEmpty) return nodes;
    final first = nodes.first;
    final firstPayload = first.payload as FramePayload;
    if ((first.width - referenceFrame.width).abs() > 1.0 ||
        (first.height - referenceFrame.height).abs() > 1.0) {
      // Preserve custom reference frame dimensions when they differ from presets.
      final resized = buildMagicResizeMovesForFrameSize(
        targetFrame: first,
        pageNodes: nodes,
        targetWidth: referenceFrame.width,
        targetHeight: referenceFrame.height,
        isLandscape: refPayload.isLandscape,
      );
      if (resized.isNotEmpty) {
        final byId = {for (final n in resized) n.id: n};
        return [for (final n in nodes) byId[n.id] ?? n];
      }
    }
    if (firstPayload.background != refPayload.background) {
      return [
        first.copyWith(
          payload: firstPayload.copyWith(
            background: refPayload.background,
            fills: [FrameFill(color: refPayload.background)],
          ),
        ),
        ...nodes.skip(1),
      ];
    }
    return nodes;
  }

  /// Infers the nearest [WorkspaceDeckTheme] to [background] luminance/hue.
  static WorkspaceDeckTheme inferClosestTheme(Color background) {
    for (final theme in WorkspaceDeckTheme.values) {
      if (theme.backgroundArgb == background.toARGB32()) {
        return theme;
      }
    }
    return background.computeLuminance() > 0.5
        ? WorkspaceDeckTheme.paper
        : WorkspaceDeckTheme.midnight;
  }

  /// Re-themes [targetFrames] and their descendant text/shape nodes to [theme]
  /// while guaranteeing WCAG AA text contrast.
  static List<CanvasNode> buildThemeApplyMoves({
    required List<CanvasNode> targetFrames,
    required List<CanvasNode> pageNodes,
    required WorkspaceDeckTheme theme,
  }) {
    if (targetFrames.isEmpty) return const [];
    final childrenByParent = _groupChildrenByParent(pageNodes);
    final bgColor = Color(theme.backgroundArgb);
    final surfaceColor = Color(theme.surfaceArgb);
    final accentColor = Color(theme.accentArgb);
    final inkColor = ensureWcagTextContrast(Color(theme.inkArgb), bgColor);
    final mutedColor = ensureWcagTextContrast(
      Color(theme.mutedInkArgb),
      bgColor,
    );

    final updates = <CanvasNode>[];
    for (final frame in targetFrames) {
      if (frame.locked || frame.payload is! FramePayload) continue;
      final fp = frame.payload as FramePayload;
      updates.add(
        frame.copyWith(
          payload: fp.copyWith(
            background: bgColor,
            clearGradient: true,
            fills: [FrameFill(color: bgColor)],
            borderColor: accentColor.withValues(alpha: 0.45),
            strokes: [
              FrameStroke(
                color: accentColor.withValues(alpha: 0.45),
                weight: fp.borderWidth > 0 ? fp.borderWidth : 1.5,
              ),
            ],
          ),
        ),
      );

      final descendants = <CanvasNode>[];
      void collect(String parentId) {
        final kids = childrenByParent[parentId];
        if (kids == null) return;
        for (final kid in kids) {
          descendants.add(kid);
          collect(kid.id);
        }
      }

      collect(frame.id);

      for (final node in descendants) {
        if (node.locked) continue;
        final payload = node.payload;
        if (payload is TextPayload) {
          final isPrimaryText =
              payload.fontSize >= 20 || payload.fontWeight.value >= 600;
          updates.add(
            node.copyWith(
              payload: payload.copyWith(
                color: isPrimaryText ? inkColor : mutedColor,
              ),
            ),
          );
        } else if (payload is ShapePayload) {
          final isPill = payload.cornerRadius >= 100 && node.height <= 48;
          final isSolidCta =
              isPill &&
              payload.fillOpacity >= 0.85 &&
              payload.label.trim().isNotEmpty;
          final Color nextFill;
          final Color nextStroke;
          final Color nextLabelColor;
          if (isSolidCta) {
            nextFill = accentColor;
            nextStroke = accentColor;
            nextLabelColor = ensureWcagTextContrast(inkColor, accentColor);
          } else if (isPill) {
            nextFill = accentColor.withValues(alpha: 0.16);
            nextStroke = accentColor;
            final blended = Color.alphaBlend(nextFill, bgColor);
            nextLabelColor = ensureWcagTextContrast(accentColor, blended);
          } else {
            nextFill = surfaceColor;
            nextStroke = accentColor.withValues(alpha: 0.35);
            nextLabelColor = ensureWcagTextContrast(inkColor, surfaceColor);
          }
          updates.add(
            node.copyWith(
              payload: payload.copyWith(
                fill: nextFill,
                stroke: nextStroke,
                labelColor: nextLabelColor,
              ),
            ),
          );
        }
      }
    }
    return updates;
  }

  /// Resizes [targetFrame] to [targetFormat] while proportionally scaling all
  /// descendant positions, sizes, and text font sizes, and keeping sibling slides
  /// cleanly spaced without overlap.
  static List<CanvasNode> buildMagicResizeMoves({
    required CanvasNode targetFrame,
    required List<CanvasNode> pageNodes,
    required WorkspaceDeckFormat targetFormat,
    double gap = slideGap,
  }) {
    final targetW = targetFormat.widthPx.toDouble() * 0.5;
    final targetH = targetFormat.heightPx.toDouble() * 0.5;
    return buildMagicResizeMovesForFrameSize(
      targetFrame: targetFrame,
      pageNodes: pageNodes,
      targetWidth: targetW,
      targetHeight: targetH,
      isLandscape: targetFormat.widthPx >= targetFormat.heightPx,
      gap: gap,
    );
  }

  static List<CanvasNode> buildMagicResizeMovesForFrameSize({
    required CanvasNode targetFrame,
    required List<CanvasNode> pageNodes,
    required double targetWidth,
    required double targetHeight,
    required bool isLandscape,
    double gap = slideGap,
  }) {
    if (targetFrame.locked || targetFrame.payload is! FramePayload) {
      return const [];
    }
    final oldW = math.max(1.0, targetFrame.width);
    final oldH = math.max(1.0, targetFrame.height);
    final scaleX = targetWidth / oldW;
    final scaleY = targetHeight / oldH;
    final uniformScale = math.min(scaleX, scaleY);
    final childrenByParent = _groupChildrenByParent(pageNodes);

    final updatesById = <String, CanvasNode>{};
    final fp = targetFrame.payload as FramePayload;
    final resizedFrame = targetFrame.copyWith(
      width: targetWidth,
      height: targetHeight,
      payload: fp.copyWith(isLandscape: isLandscape),
    );
    updatesById[targetFrame.id] = resizedFrame;

    void scaleDescendants(String parentId) {
      final kids = childrenByParent[parentId];
      if (kids == null) return;
      for (final kid in kids) {
        if (!kid.locked) {
          final relX = kid.x - targetFrame.x;
          final relY = kid.y - targetFrame.y;
          var nextPayload = kid.payload;
          if (nextPayload is TextPayload) {
            nextPayload = nextPayload.copyWith(
              fontSize: (nextPayload.fontSize * uniformScale)
                  .clamp(11.0, 96.0)
                  .toDouble(),
            );
          }
          updatesById[kid.id] = kid.copyWith(
            x: targetFrame.x + relX * scaleX,
            y: targetFrame.y + relY * scaleY,
            width: math.max(16.0, kid.width * scaleX),
            height: math.max(16.0, kid.height * scaleY),
            payload: nextPayload,
          );
        }
        scaleDescendants(kid.id);
      }
    }

    scaleDescendants(targetFrame.id);

    // Re-flow subsequent horizontal frames if resizing widened/narrowed targetFrame.
    final sorted = sortedSlideFrames(pageNodes);
    final targetIdx = sorted.indexWhere((f) => f.id == targetFrame.id);
    if (targetIdx >= 0 && targetIdx < sorted.length - 1) {
      var cursorX = targetFrame.x + targetWidth + gap;
      for (var i = targetIdx + 1; i < sorted.length; i++) {
        final sibling = sorted[i];
        if (!sibling.locked) {
          final dx = cursorX - sibling.x;
          if (dx.abs() > 0.5) {
            updatesById[sibling.id] = sibling.copyWith(x: cursorX);
            final shifted = <CanvasNode>[];
            _collectShiftedDescendants(
              sibling.id,
              dx,
              0.0,
              childrenByParent,
              shifted,
            );
            for (final s in shifted) {
              updatesById[s.id] = s;
            }
          }
        }
        cursorX += sibling.width + gap;
      }
    }

    return updatesById.values.toList(growable: false);
  }

  /// Whether [frame] currently has a visible Decks safe-zone margin guide.
  static bool hasSafeZoneGuide(CanvasNode frame) {
    final payload = frame.payload;
    if (payload is! FramePayload) return false;
    return payload.effectiveLayoutGuides.any(
      (g) =>
          g.visible &&
          (g.type == FrameLayoutGridType.columns ||
              g.type == FrameLayoutGridType.rows) &&
          g.margin > 0,
    );
  }

  /// Toggles safe-zone margin/column & row guides on [targetFrames].
  static List<CanvasNode> buildToggleSafeZoneMoves({
    required List<CanvasNode> targetFrames,
    required bool enable,
  }) {
    final updates = <CanvasNode>[];
    for (final frame in targetFrames) {
      if (frame.locked || frame.payload is! FramePayload) continue;
      final fp = frame.payload as FramePayload;
      final margin = math.max(18.0, math.min(frame.width, frame.height) * 0.06);
      final nextGuides = enable
          ? <FrameLayoutGuide>[
              FrameLayoutGuide(
                type: FrameLayoutGridType.columns,
                visible: true,
                color: const Color(0xFF38BDF8),
                opacity: 0.14,
                count: 2,
                gutter: 16.0,
                margin: margin,
              ),
              FrameLayoutGuide(
                type: FrameLayoutGridType.rows,
                visible: true,
                color: const Color(0xFF38BDF8),
                opacity: 0.10,
                count: 1,
                gutter: 0.0,
                margin: margin,
              ),
            ]
          : const <FrameLayoutGuide>[];
      updates.add(
        frame.copyWith(
          payload: fp.copyWith(
            showLayoutGrid: enable,
            layoutGuides: nextGuides,
            clearLayoutGuides: !enable,
          ),
        ),
      );
    }
    return updates;
  }

  static Map<String, List<CanvasNode>> _groupChildrenByParent(
    List<CanvasNode> pageNodes,
  ) {
    final childrenByParent = <String, List<CanvasNode>>{};
    for (final node in pageNodes) {
      final pid = node.parentId;
      if (pid != null) {
        childrenByParent.putIfAbsent(pid, () => []).add(node);
      }
    }
    return childrenByParent;
  }

  /// Updates [DeckSlideTransition] on [targetFrames].
  static List<CanvasNode> buildSlideTransitionMoves({
    required List<CanvasNode> targetFrames,
    required DeckSlideTransition transition,
  }) {
    final updates = <CanvasNode>[];
    for (final frame in targetFrames) {
      if (frame.locked || frame.payload is! FramePayload) continue;
      final fp = frame.payload as FramePayload;
      if (fp.deckTransition == transition) continue;
      updates.add(
        frame.copyWith(payload: fp.copyWith(deckTransition: transition)),
      );
    }
    return updates;
  }

  /// Returns ordered build-step count (`max(deckBuildStep)`) on [slideFrame].
  static int maxBuildStepForSlide(
    CanvasNode slideFrame,
    List<CanvasNode> pageNodes,
  ) {
    final childrenByParent = _groupChildrenByParent(pageNodes);
    var maxStep = 0;
    void scan(String parentId) {
      final kids = childrenByParent[parentId];
      if (kids == null) return;
      for (final kid in kids) {
        if (kid.deckBuildStep > maxStep) {
          maxStep = kid.deckBuildStep;
        }
        scan(kid.id);
      }
    }

    scan(slideFrame.id);
    return maxStep;
  }

  /// Assigns sequential click-build steps (`1..N`) in top-to-bottom, left-to-right
  /// reading order to direct elements inside [slideFrame], or resets all to `0`
  /// when [reset] is true.
  static List<CanvasNode> buildAutoSequenceSteps({
    required CanvasNode slideFrame,
    required List<CanvasNode> pageNodes,
    bool reset = false,
  }) {
    final childrenByParent = _groupChildrenByParent(pageNodes);
    final direct =
        List<CanvasNode>.from(childrenByParent[slideFrame.id] ?? const [])
          ..sort((a, b) {
            final cmpY = (a.y / 36.0).floor().compareTo((b.y / 36.0).floor());
            return cmpY != 0 ? cmpY : a.x.compareTo(b.x);
          });
    final updates = <CanvasNode>[];
    for (var i = 0; i < direct.length; i++) {
      final child = direct[i];
      if (child.locked) continue;
      final nextStep = reset ? 0 : (i + 1).clamp(1, 99);
      if (child.deckBuildStep != nextStep) {
        updates.add(child.copyWith(deckBuildStep: nextStep));
      }
    }
    return updates;
  }
}
