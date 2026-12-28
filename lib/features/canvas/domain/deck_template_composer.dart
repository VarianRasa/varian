import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../../../app/theme.dart';
import '../../../domain/models/node.dart';
import '../../../domain/models/node_payload.dart';
import '../../../domain/models/workspace_design_system.dart';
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

  /// Composes a ready-to-edit slide/artboard styled with [brandKit]'s palette,
  /// typography ([WorkspaceBrandKit.displayFont] / [WorkspaceBrandKit.bodyFont]),
  /// optional [masterId], and optional Brand Logo asset.
  static List<CanvasNode> composeWithBrandKit({
    required WorkspaceDeckFormat format,
    required WorkspaceDeckTemplate template,
    required WorkspaceBrandKit brandKit,
    required List<CanvasNode> existingFrames,
    required Offset fallbackCenterWorld,
    String? pageId,
    String Function()? generateId,
    bool includeLogo = true,
    String? masterId,
  }) {
    final nextId = generateId ?? const Uuid().v4;
    final resolved = _ResolvedBrandPalette.fromBrandKit(brandKit);
    final baseTheme = inferClosestTheme(resolved.background);
    final baseNodes = compose(
      format: format,
      template: template,
      theme: baseTheme,
      existingFrames: existingFrames,
      fallbackCenterWorld: fallbackCenterWorld,
      pageId: pageId,
      generateId: nextId,
    );
    if (baseNodes.isEmpty) return baseNodes;

    final styledMoves = buildBrandKitApplyMoves(
      targetFrames: [baseNodes.first],
      pageNodes: baseNodes,
      brandKit: brandKit,
    );
    final byId = {for (final n in styledMoves) n.id: n};
    final result = <CanvasNode>[for (final n in baseNodes) byId[n.id] ?? n];

    if (masterId != null && masterId.trim().isNotEmpty) {
      final first = result.first;
      final fp = first.payload as FramePayload;
      result[0] = first.copyWith(
        payload: fp.copyWith(masterId: masterId.trim()),
      );
    }

    final logoRef = resolved.primaryLogoRef;
    if (includeLogo && logoRef != null) {
      final frame = result.first;
      final padX = math.max(20.0, frame.width * 0.05);
      final padY = math.max(16.0, frame.height * 0.05);
      final logoW = (frame.width * 0.12).clamp(48.0, 120.0).toDouble();
      final logoH = (logoW * 0.42).clamp(24.0, 52.0).toDouble();
      result.add(
        CanvasNode(
          id: nextId(),
          type: NodeType.image,
          x: frame.x + frame.width - padX - logoW,
          y: frame.y + padY,
          width: logoW,
          height: logoH,
          parentId: frame.id,
          pageId: pageId,
          name: brandLogoNodeName,
          payload: ImagePayload(
            storagePath: logoRef.path,
            mimeType: logoRef.mimeType,
            fit: 'contain',
            aspectRatioLocked: true,
            caption: '${brandKit.name} Logo',
          ),
        ),
      );
    }

    return result;
  }

  /// Standard node name assigned to Brand Kit logo placements inside slides.
  static const String brandLogoNodeName = 'Brand Logo';

  /// Applies [brandKit]'s palette, typography, logo reference, and chart/table
  /// styling across [targetFrames] and their descendants while guaranteeing
  /// WCAG AA contrast.
  static List<CanvasNode> buildBrandKitApplyMoves({
    required List<CanvasNode> targetFrames,
    required List<CanvasNode> pageNodes,
    required WorkspaceBrandKit brandKit,
  }) {
    if (targetFrames.isEmpty) return const [];
    final childrenByParent = _groupChildrenByParent(pageNodes);
    final resolved = _ResolvedBrandPalette.fromBrandKit(brandKit);
    final bgColor = resolved.background;
    final surfaceColor = resolved.surface;
    final accentColor = resolved.accent;
    final inkColor = resolved.ink;
    final mutedColor = resolved.mutedInk;
    final displayFont = resolved.displayFont;
    final bodyFont = resolved.bodyFont;
    final logoRef = resolved.primaryLogoRef;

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
                fontFamily: isPrimaryText ? displayFont : bodyFont,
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
                labelFontFamily: bodyFont,
              ),
            ),
          );
        } else if (payload is TablePayload) {
          final zebra = Color.lerp(surfaceColor, bgColor, 0.35) ?? surfaceColor;
          updates.add(
            node.copyWith(
              payload: payload.copyWith(
                headerBgColor: accentColor,
                headerTextColor: ensureWcagTextContrast(inkColor, accentColor),
                backgroundColor: surfaceColor,
                zebraColor: zebra,
                borderColor: accentColor.withValues(alpha: 0.35),
              ),
            ),
          );
        } else if (payload is ChartPayload) {
          final chartPalette = resolved.chartColors;
          updates.add(
            node.copyWith(
              payload: payload.copyWith(
                colors: chartPalette,
                series: [
                  for (var i = 0; i < payload.series.length; i++)
                    payload.series[i].copyWith(
                      color: chartPalette[i % chartPalette.length],
                    ),
                ],
              ),
            ),
          );
        } else if (payload is ImagePayload &&
            node.name == brandLogoNodeName &&
            logoRef != null) {
          updates.add(
            node.copyWith(
              payload: payload.copyWith(
                storagePath: logoRef.path,
                mimeType: logoRef.mimeType,
                caption: '${brandKit.name} Logo',
              ),
            ),
          );
        }
      }
    }
    return updates;
  }

  /// Cascades header, footer, slide-number, theme, and optional Brand Kit
  /// updates from [masterFrame] to all linked slides whose
  /// `FramePayload.masterId == masterFrame.id`, resolving `{{slideNumber}}`
  /// and `{{slideCount}}` tokens.
  static List<CanvasNode> buildMasterCascadeMoves({
    required CanvasNode masterFrame,
    required List<CanvasNode> pageNodes,
    WorkspaceBrandKit? brandKit,
    String Function()? generateId,
  }) => DeckMasterSyncService.cascadeMaster(
    masterFrame: masterFrame,
    pageNodes: pageNodes,
    brandKit: brandKit,
    generateId: generateId,
  ).allUpserts;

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
    final fontScale = math.sqrt(scaleX * scaleY);
    final safeMarginX = math.max(16.0, targetWidth * 0.05);
    final safeMarginY = math.max(16.0, targetHeight * 0.05);
    final innerW = math.max(48.0, targetWidth - safeMarginX * 2);
    final innerH = math.max(48.0, targetHeight - safeMarginY * 2);
    final childrenByParent = _groupChildrenByParent(pageNodes);

    final updatesById = <String, CanvasNode>{};
    final fp = targetFrame.payload as FramePayload;
    final resizedFrame = targetFrame.copyWith(
      width: targetWidth,
      height: targetHeight,
      payload: fp.copyWith(isLandscape: isLandscape),
    );
    updatesById[targetFrame.id] = resizedFrame;

    final directChildren = List<CanvasNode>.from(
      childrenByParent[targetFrame.id] ?? const <CanvasNode>[],
    );

    final wasLandscape = oldW > oldH * 1.15;
    final nowPortrait = targetHeight > targetWidth * 1.15;
    final wasPortrait = oldH > oldW * 1.15;
    final nowLandscape = targetWidth > targetHeight * 1.15;

    final reflowHandledIds = <String>{};
    if (directChildren.length >= 2 && wasLandscape && nowPortrait) {
      _reflowLandscapeToPortrait(
        targetFrame: targetFrame,
        directChildren: directChildren,
        childrenByParent: childrenByParent,
        targetWidth: targetWidth,
        targetHeight: targetHeight,
        safeMarginX: safeMarginX,
        safeMarginY: safeMarginY,
        innerW: innerW,
        innerH: innerH,
        fontScale: fontScale,
        updatesById: updatesById,
        handledIds: reflowHandledIds,
      );
    } else if (directChildren.length >= 2 && wasPortrait && nowLandscape) {
      _reflowPortraitToLandscape(
        targetFrame: targetFrame,
        directChildren: directChildren,
        childrenByParent: childrenByParent,
        targetWidth: targetWidth,
        targetHeight: targetHeight,
        safeMarginX: safeMarginX,
        safeMarginY: safeMarginY,
        innerW: innerW,
        innerH: innerH,
        fontScale: fontScale,
        updatesById: updatesById,
        handledIds: reflowHandledIds,
      );
    }

    void scaleSubtree(String parentId, {required bool isDirectFrameChild}) {
      final kids = childrenByParent[parentId];
      if (kids == null) return;
      for (final kid in kids) {
        if (reflowHandledIds.contains(kid.id)) {
          continue;
        }
        if (!kid.locked) {
          final isFullBleed =
              isDirectFrameChild &&
              kid.width >= oldW * 0.96 &&
              kid.height >= oldH * 0.96 &&
              kid.type != NodeType.text;

          double nextX;
          double nextY;
          double nextW;
          double nextH;

          if (isFullBleed) {
            nextX = targetFrame.x;
            nextY = targetFrame.y;
            nextW = targetWidth;
            nextH = targetHeight;
          } else {
            final relX = kid.x - targetFrame.x;
            final relY = kid.y - targetFrame.y;
            final rawX = targetFrame.x + relX * scaleX;
            final rawY = targetFrame.y + relY * scaleY;
            final rawW = math.max(16.0, kid.width * scaleX);
            final rawH = math.max(16.0, kid.height * scaleY);

            if (_shouldPreserveAspectRatio(kid)) {
              final fitted = _fitPreservingAspect(
                originalWidth: kid.width,
                originalHeight: kid.height,
                boxX: rawX,
                boxY: rawY,
                boxWidth: math.min(rawW, innerW),
                boxHeight: math.min(rawH, innerH),
              );
              nextX = fitted.left;
              nextY = fitted.top;
              nextW = fitted.width;
              nextH = fitted.height;
            } else {
              nextX = rawX;
              nextY = rawY;
              nextW = rawW;
              nextH = rawH;
            }

            if (isDirectFrameChild) {
              final clamped = _clampToSafeMargins(
                frameX: targetFrame.x,
                frameY: targetFrame.y,
                frameWidth: targetWidth,
                frameHeight: targetHeight,
                safeMarginX: safeMarginX,
                safeMarginY: safeMarginY,
                x: nextX,
                y: nextY,
                width: nextW,
                height: nextH,
                preserveAspect: _shouldPreserveAspectRatio(kid),
                originalAspect: kid.width / math.max(1.0, kid.height),
              );
              nextX = clamped.left;
              nextY = clamped.top;
              nextW = clamped.width;
              nextH = clamped.height;
            }
          }

          updatesById[kid.id] = kid.copyWith(
            x: nextX,
            y: nextY,
            width: nextW,
            height: nextH,
            payload: _scaleNodeTypography(kid.payload, uniformScale, fontScale),
          );
        }
        scaleSubtree(kid.id, isDirectFrameChild: false);
      }
    }

    scaleSubtree(targetFrame.id, isDirectFrameChild: true);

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

  /// Generates sibling resized artboard copies of [sourceFrame] (and all its
  /// recursive descendants) for each target format in [targetFormats].
  static List<CanvasNode> buildBatchMultiSizeCopies({
    required CanvasNode sourceFrame,
    required List<CanvasNode> pageNodes,
    required List<WorkspaceDeckFormat> targetFormats,
    String Function()? generateId,
    double gap = slideGap,
  }) {
    if (sourceFrame.payload is! FramePayload || targetFormats.isEmpty) {
      return const [];
    }
    final nextId = generateId ?? const Uuid().v4;
    final sourceFp = sourceFrame.payload as FramePayload;
    final workingNodes = List<CanvasNode>.from(pageNodes);
    final created = <CanvasNode>[];

    for (final format in targetFormats) {
      final clonedSubtree = buildDuplicateSlide(
        sourceFrame,
        workingNodes,
        generateId: nextId,
        gap: gap,
      );
      if (clonedSubtree.isEmpty) continue;
      final copyName = '${sourceFp.name} - ${format.label}';
      final renamedFrame = clonedSubtree.first.copyWith(
        name: copyName,
        payload: (clonedSubtree.first.payload as FramePayload).copyWith(
          name: copyName,
        ),
      );
      final localTree = [renamedFrame, ...clonedSubtree.skip(1)];
      final resizeUpdates = buildMagicResizeMoves(
        targetFrame: renamedFrame,
        pageNodes: localTree,
        targetFormat: format,
        gap: gap,
      );
      final byId = {for (final n in resizeUpdates) n.id: n};
      final finalizedTree = [for (final n in localTree) byId[n.id] ?? n];
      created.addAll(finalizedTree);
      workingNodes.addAll(finalizedTree);
    }

    return created;
  }

  static bool _shouldPreserveAspectRatio(CanvasNode node) {
    if (node.type == NodeType.image || node.payload is ImagePayload) {
      return true;
    }
    if (node.type == NodeType.ellipse &&
        (node.width - node.height).abs() <= 2.0) {
      return true;
    }
    return false;
  }

  static Rect _fitPreservingAspect({
    required double originalWidth,
    required double originalHeight,
    required double boxX,
    required double boxY,
    required double boxWidth,
    required double boxHeight,
  }) {
    final safeOrigW = math.max(1.0, originalWidth);
    final safeOrigH = math.max(1.0, originalHeight);
    final aspect = safeOrigW / safeOrigH;
    final availW = math.max(16.0, boxWidth);
    final availH = math.max(16.0, boxHeight);

    var fittedW = availW;
    var fittedH = fittedW / aspect;
    if (fittedH > availH) {
      fittedH = availH;
      fittedW = fittedH * aspect;
    }
    fittedW = math.max(16.0, fittedW);
    fittedH = math.max(16.0, fittedH);
    final left = boxX + (availW - fittedW) * 0.5;
    final top = boxY + (availH - fittedH) * 0.5;
    return Rect.fromLTWH(left, top, fittedW, fittedH);
  }

  static Rect _clampToSafeMargins({
    required double frameX,
    required double frameY,
    required double frameWidth,
    required double frameHeight,
    required double safeMarginX,
    required double safeMarginY,
    required double x,
    required double y,
    required double width,
    required double height,
    required bool preserveAspect,
    required double originalAspect,
  }) {
    final maxW = math.max(16.0, frameWidth - safeMarginX * 2);
    final maxH = math.max(16.0, frameHeight - safeMarginY * 2);
    var nextW = width.clamp(16.0, maxW).toDouble();
    var nextH = height.clamp(16.0, maxH).toDouble();
    if (preserveAspect && originalAspect > 0) {
      if (nextW / nextH > originalAspect) {
        nextW = (nextH * originalAspect).clamp(16.0, maxW).toDouble();
      } else {
        nextH = (nextW / originalAspect).clamp(16.0, maxH).toDouble();
      }
    }
    final minX = frameX + safeMarginX;
    final maxX = math.max(minX, frameX + frameWidth - safeMarginX - nextW);
    final minY = frameY + safeMarginY;
    final maxY = math.max(minY, frameY + frameHeight - safeMarginY - nextH);
    final nextX = x.clamp(minX, maxX).toDouble();
    final nextY = y.clamp(minY, maxY).toDouble();
    return Rect.fromLTWH(nextX, nextY, nextW, nextH);
  }

  static NodePayload _scaleNodeTypography(
    NodePayload payload,
    double uniformScale,
    double fontScale,
  ) {
    final factor = math.min(uniformScale * 1.1, fontScale);
    if (payload is TextPayload) {
      final minLegible = payload.fontSize >= 24.0 ? 16.0 : 12.0;
      return payload.copyWith(
        fontSize: (payload.fontSize * factor)
            .clamp(minLegible, 96.0)
            .toDouble(),
      );
    }
    if (payload is ShapePayload && payload.label.trim().isNotEmpty) {
      return payload.copyWith(
        labelFontSize: (payload.labelFontSize * factor)
            .clamp(11.0, 64.0)
            .toDouble(),
      );
    }
    return payload;
  }

  /// Groups direct children into visual units (attaching enclosed satellite
  /// text/content nodes to their enclosing card shape) and reflows horizontal
  /// multi-column bands into a clean vertical stack for portrait artboards.
  static void _reflowLandscapeToPortrait({
    required CanvasNode targetFrame,
    required List<CanvasNode> directChildren,
    required Map<String, List<CanvasNode>> childrenByParent,
    required double targetWidth,
    required double targetHeight,
    required double safeMarginX,
    required double safeMarginY,
    required double innerW,
    required double innerH,
    required double fontScale,
    required Map<String, CanvasNode> updatesById,
    required Set<String> handledIds,
  }) {
    final unlocked = directChildren
        .where(
          (n) =>
              !n.locked &&
              !(n.width >= targetFrame.width * 0.96 &&
                  n.height >= targetFrame.height * 0.96 &&
                  n.type != NodeType.text),
        )
        .toList(growable: false);
    if (unlocked.length < 2) return;

    final units = _clusterDirectVisualUnits(unlocked);
    final bands = _groupIntoHorizontalBands(units);
    final hasMultiColumnBand = bands.any((band) => band.length >= 2);
    if (!hasMultiColumnBand) return;

    // Flatten each horizontal band into stacked vertical slots (left-to-right).
    final stackedUnits = <_VisualResizeUnit>[];
    for (final band in bands) {
      band.sort((a, b) => a.primary.x.compareTo(b.primary.x));
      stackedUnits.addAll(band);
    }

    final vGap = math.max(12.0, targetHeight * 0.018);
    final totalGaps = vGap * math.max(0, stackedUnits.length - 1);
    final usableH = math.max(64.0, innerH - totalGaps);

    // Assign desired heights proportionally while keeping headers compact and
    // preserving aspect ratios for image/circle units.
    final desiredHeights = <double>[];
    var totalWeight = 0.0;
    for (final unit in stackedUnits) {
      final p = unit.primary;
      double weight;
      if (p.type == NodeType.text) {
        weight = math.max(44.0, p.height);
      } else if (_shouldPreserveAspectRatio(p)) {
        final aspect = p.width / math.max(1.0, p.height);
        weight = (innerW / aspect).clamp(64.0, usableH * 0.42).toDouble();
      } else if (p.height <= 44.0) {
        weight = math.max(32.0, p.height);
      } else {
        weight = math.max(88.0, p.height);
      }
      desiredHeights.add(weight);
      totalWeight += weight;
    }

    final scaleH = totalWeight > 0 ? math.min(1.0, usableH / totalWeight) : 1.0;
    // Expand flex units if significant vertical space remains.
    final totalScaledH = totalWeight * scaleH;
    final extraSpace = math.max(0.0, usableH - totalScaledH);
    final flexIndices = <int>[
      for (var i = 0; i < stackedUnits.length; i++)
        if (stackedUnits[i].primary.height > 56.0 &&
            !_shouldPreserveAspectRatio(stackedUnits[i].primary))
          i,
    ];
    final extraPerFlex = flexIndices.isEmpty
        ? 0.0
        : (extraSpace / flexIndices.length).clamp(0.0, 140.0).toDouble();

    var cursorY = targetFrame.y + safeMarginY;
    for (var i = 0; i < stackedUnits.length; i++) {
      final unit = stackedUnits[i];
      final p = unit.primary;
      final baseSlotH = math.max(
        28.0,
        desiredHeights[i] * scaleH +
            (flexIndices.contains(i) ? extraPerFlex : 0.0),
      );
      final remainingH = math.max(
        28.0,
        targetFrame.y + targetHeight - safeMarginY - cursorY,
      );
      final slotH = math.min(baseSlotH, remainingH);

      final double newX;
      final double newY;
      final double newW;
      final double newH;
      if (_shouldPreserveAspectRatio(p)) {
        final fitted = _fitPreservingAspect(
          originalWidth: p.width,
          originalHeight: p.height,
          boxX: targetFrame.x + safeMarginX,
          boxY: cursorY,
          boxWidth: innerW,
          boxHeight: slotH,
        );
        newX = fitted.left;
        newY = fitted.top;
        newW = fitted.width;
        newH = fitted.height;
      } else if (p.height <= 44.0 && p.width < targetFrame.width * 0.45) {
        // Keep compact badges/pills proportional instead of stretching full width.
        newW = math.min(innerW, math.max(110.0, p.width)).toDouble();
        newH = math.min(slotH, math.max(28.0, p.height)).toDouble();
        newX = targetFrame.x + safeMarginX;
        newY = cursorY;
      } else {
        newX = targetFrame.x + safeMarginX;
        newY = cursorY;
        newW = innerW;
        newH = slotH;
      }

      final clampedPrimary = _clampToSafeMargins(
        frameX: targetFrame.x,
        frameY: targetFrame.y,
        frameWidth: targetWidth,
        frameHeight: targetHeight,
        safeMarginX: safeMarginX,
        safeMarginY: safeMarginY,
        x: newX,
        y: newY,
        width: newW,
        height: newH,
        preserveAspect: _shouldPreserveAspectRatio(p),
        originalAspect: p.width / math.max(1.0, p.height),
      );

      final localScale = math.min(
        clampedPrimary.width / math.max(1.0, p.width),
        clampedPrimary.height / math.max(1.0, p.height),
      );
      updatesById[p.id] = p.copyWith(
        x: clampedPrimary.left,
        y: clampedPrimary.top,
        width: clampedPrimary.width,
        height: clampedPrimary.height,
        payload: _scaleNodeTypography(p.payload, localScale, fontScale),
      );
      handledIds.add(p.id);

      // Position enclosed satellite nodes cleanly inside their parent card.
      for (final sat in unit.satellites) {
        final relLeft = (sat.x - p.x) / math.max(1.0, p.width);
        final relTop = (sat.y - p.y) / math.max(1.0, p.height);
        final relW = sat.width / math.max(1.0, p.width);
        final relH = sat.height / math.max(1.0, p.height);
        final pad = math.min(16.0, clampedPrimary.width * 0.06);
        final satW = (clampedPrimary.width * relW)
            .clamp(32.0, math.max(32.0, clampedPrimary.width - pad * 2))
            .toDouble();
        final satH = (clampedPrimary.height * relH)
            .clamp(24.0, math.max(24.0, clampedPrimary.height - pad * 2))
            .toDouble();
        final satX = (clampedPrimary.left + clampedPrimary.width * relLeft)
            .clamp(
              clampedPrimary.left + pad,
              math.max(
                clampedPrimary.left + pad,
                clampedPrimary.right - pad - satW,
              ),
            )
            .toDouble();
        final satY = (clampedPrimary.top + clampedPrimary.height * relTop)
            .clamp(
              clampedPrimary.top + pad,
              math.max(
                clampedPrimary.top + pad,
                clampedPrimary.bottom - pad - satH,
              ),
            )
            .toDouble();
        updatesById[sat.id] = sat.copyWith(
          x: satX,
          y: satY,
          width: satW,
          height: satH,
          payload: _scaleNodeTypography(sat.payload, localScale, fontScale),
        );
        handledIds.add(sat.id);
        _transformNestedChildren(
          parentOriginal: sat,
          parentUpdated: updatesById[sat.id]!,
          childrenByParent: childrenByParent,
          fontScale: fontScale,
          updatesById: updatesById,
          handledIds: handledIds,
        );
      }

      _transformNestedChildren(
        parentOriginal: p,
        parentUpdated: updatesById[p.id]!,
        childrenByParent: childrenByParent,
        fontScale: fontScale,
        updatesById: updatesById,
        handledIds: handledIds,
      );

      cursorY = clampedPrimary.bottom + vGap;
    }
  }

  /// Reflows vertically stacked card/image units from a portrait artboard into
  /// horizontal columns when resizing to a wide landscape artboard.
  static void _reflowPortraitToLandscape({
    required CanvasNode targetFrame,
    required List<CanvasNode> directChildren,
    required Map<String, List<CanvasNode>> childrenByParent,
    required double targetWidth,
    required double targetHeight,
    required double safeMarginX,
    required double safeMarginY,
    required double innerW,
    required double innerH,
    required double fontScale,
    required Map<String, CanvasNode> updatesById,
    required Set<String> handledIds,
  }) {
    final unlocked = directChildren
        .where(
          (n) =>
              !n.locked &&
              !(n.width >= targetFrame.width * 0.96 &&
                  n.height >= targetFrame.height * 0.96 &&
                  n.type != NodeType.text),
        )
        .toList(growable: false);
    if (unlocked.length < 2) return;

    final units = _clusterDirectVisualUnits(unlocked)
      ..sort((a, b) => a.primary.y.compareTo(b.primary.y));
    final headerUnits = <_VisualResizeUnit>[];
    final bodyUnits = <_VisualResizeUnit>[];
    for (final unit in units) {
      if (headerUnits.isEmpty &&
          bodyUnits.isEmpty &&
          (unit.primary.type == NodeType.text || unit.primary.height <= 64.0)) {
        headerUnits.add(unit);
      } else {
        bodyUnits.add(unit);
      }
    }
    if (bodyUnits.length < 2 || bodyUnits.length > 4) return;

    var bodyTop = targetFrame.y + safeMarginY;
    for (final header in headerUnits) {
      final p = header.primary;
      final h = math.min(innerH * 0.22, math.max(36.0, p.height));
      final clamped = _clampToSafeMargins(
        frameX: targetFrame.x,
        frameY: targetFrame.y,
        frameWidth: targetWidth,
        frameHeight: targetHeight,
        safeMarginX: safeMarginX,
        safeMarginY: safeMarginY,
        x: targetFrame.x + safeMarginX,
        y: bodyTop,
        width: innerW,
        height: h,
        preserveAspect: false,
        originalAspect: 1.0,
      );
      updatesById[p.id] = p.copyWith(
        x: clamped.left,
        y: clamped.top,
        width: clamped.width,
        height: clamped.height,
        payload: _scaleNodeTypography(p.payload, 1.0, fontScale),
      );
      handledIds.add(p.id);
      bodyTop = clamped.bottom + 14.0;
    }

    final hGap = math.max(14.0, targetWidth * 0.02);
    final colW = (innerW - hGap * (bodyUnits.length - 1)) / bodyUnits.length;
    final colH = math.max(
      48.0,
      targetFrame.y + targetHeight - safeMarginY - bodyTop,
    );

    for (var i = 0; i < bodyUnits.length; i++) {
      final unit = bodyUnits[i];
      final p = unit.primary;
      final colX = targetFrame.x + safeMarginX + i * (colW + hGap);
      final Rect slotRect;
      if (_shouldPreserveAspectRatio(p)) {
        slotRect = _fitPreservingAspect(
          originalWidth: p.width,
          originalHeight: p.height,
          boxX: colX,
          boxY: bodyTop,
          boxWidth: colW,
          boxHeight: colH,
        );
      } else {
        slotRect = Rect.fromLTWH(colX, bodyTop, colW, colH);
      }
      final clamped = _clampToSafeMargins(
        frameX: targetFrame.x,
        frameY: targetFrame.y,
        frameWidth: targetWidth,
        frameHeight: targetHeight,
        safeMarginX: safeMarginX,
        safeMarginY: safeMarginY,
        x: slotRect.left,
        y: slotRect.top,
        width: slotRect.width,
        height: slotRect.height,
        preserveAspect: _shouldPreserveAspectRatio(p),
        originalAspect: p.width / math.max(1.0, p.height),
      );
      final localScale = math.min(
        clamped.width / math.max(1.0, p.width),
        clamped.height / math.max(1.0, p.height),
      );
      updatesById[p.id] = p.copyWith(
        x: clamped.left,
        y: clamped.top,
        width: clamped.width,
        height: clamped.height,
        payload: _scaleNodeTypography(p.payload, localScale, fontScale),
      );
      handledIds.add(p.id);

      for (final sat in unit.satellites) {
        final pad = math.min(14.0, clamped.width * 0.06);
        final satW = math.max(32.0, clamped.width - pad * 2);
        final satH = math.max(24.0, clamped.height - pad * 2);
        updatesById[sat.id] = sat.copyWith(
          x: clamped.left + pad,
          y: clamped.top + pad,
          width: satW,
          height: satH,
          payload: _scaleNodeTypography(sat.payload, localScale, fontScale),
        );
        handledIds.add(sat.id);
      }
      _transformNestedChildren(
        parentOriginal: p,
        parentUpdated: updatesById[p.id]!,
        childrenByParent: childrenByParent,
        fontScale: fontScale,
        updatesById: updatesById,
        handledIds: handledIds,
      );
    }
  }

  static void _transformNestedChildren({
    required CanvasNode parentOriginal,
    required CanvasNode parentUpdated,
    required Map<String, List<CanvasNode>> childrenByParent,
    required double fontScale,
    required Map<String, CanvasNode> updatesById,
    required Set<String> handledIds,
  }) {
    final kids = childrenByParent[parentOriginal.id];
    if (kids == null || kids.isEmpty) return;
    final sx = parentUpdated.width / math.max(1.0, parentOriginal.width);
    final sy = parentUpdated.height / math.max(1.0, parentOriginal.height);
    final u = math.min(sx, sy);
    for (final kid in kids) {
      if (!kid.locked) {
        final next = kid.copyWith(
          x: parentUpdated.x + (kid.x - parentOriginal.x) * sx,
          y: parentUpdated.y + (kid.y - parentOriginal.y) * sy,
          width: math.max(16.0, kid.width * sx),
          height: math.max(16.0, kid.height * sy),
          payload: _scaleNodeTypography(kid.payload, u, fontScale),
        );
        updatesById[kid.id] = next;
        handledIds.add(kid.id);
        _transformNestedChildren(
          parentOriginal: kid,
          parentUpdated: next,
          childrenByParent: childrenByParent,
          fontScale: fontScale,
          updatesById: updatesById,
          handledIds: handledIds,
        );
      }
    }
  }

  static List<_VisualResizeUnit> _clusterDirectVisualUnits(
    List<CanvasNode> nodes,
  ) {
    final cardCandidates = nodes
        .where(
          (n) =>
              n.payload is ShapePayload &&
              n.type == NodeType.rectangle &&
              n.width >= 60.0 &&
              n.height >= 50.0,
        )
        .toList(growable: false);
    final assignedSatellites = <String, List<CanvasNode>>{};
    final satelliteIds = <String>{};

    for (final node in nodes) {
      CanvasNode? enclosing;
      for (final card in cardCandidates) {
        if (card.id == node.id) continue;
        if (card.bounds.contains(node.bounds.center) &&
            node.width <= card.width + 4.0 &&
            node.height <= card.height + 4.0 &&
            (node.width * node.height) < (card.width * card.height) * 0.98) {
          if (enclosing == null ||
              (card.width * card.height) <
                  (enclosing.width * enclosing.height)) {
            enclosing = card;
          }
        }
      }
      if (enclosing != null) {
        assignedSatellites.putIfAbsent(enclosing.id, () => []).add(node);
        satelliteIds.add(node.id);
      }
    }

    final units = <_VisualResizeUnit>[];
    for (final node in nodes) {
      if (satelliteIds.contains(node.id)) continue;
      units.add(
        _VisualResizeUnit(
          primary: node,
          satellites: assignedSatellites[node.id] ?? const [],
        ),
      );
    }
    return units;
  }

  static List<List<_VisualResizeUnit>> _groupIntoHorizontalBands(
    List<_VisualResizeUnit> units,
  ) {
    final sorted = List<_VisualResizeUnit>.from(units)
      ..sort((a, b) => a.primary.y.compareTo(b.primary.y));
    final bands = <List<_VisualResizeUnit>>[];
    for (final unit in sorted) {
      List<_VisualResizeUnit>? targetBand;
      for (final band in bands) {
        final ref = band.first.primary;
        final overlapTop = math.max(ref.y, unit.primary.y);
        final overlapBottom = math.min(
          ref.y + ref.height,
          unit.primary.y + unit.primary.height,
        );
        final overlap = overlapBottom - overlapTop;
        final minH = math.max(1.0, math.min(ref.height, unit.primary.height));
        if (overlap >= minH * 0.30) {
          targetBand = band;
          break;
        }
      }
      if (targetBand != null) {
        targetBand.add(unit);
      } else {
        bands.add([unit]);
      }
    }
    return bands;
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

class _VisualResizeUnit {
  final CanvasNode primary;
  final List<CanvasNode> satellites;

  const _VisualResizeUnit({required this.primary, required this.satellites});
}

class _ResolvedBrandPalette {
  final Color background;
  final Color surface;
  final Color accent;
  final Color ink;
  final Color mutedInk;
  final String displayFont;
  final String bodyFont;
  final String monoFont;
  final DurableAssetReference? primaryLogoRef;
  final List<Color> chartColors;

  const _ResolvedBrandPalette({
    required this.background,
    required this.surface,
    required this.accent,
    required this.ink,
    required this.mutedInk,
    required this.displayFont,
    required this.bodyFont,
    required this.monoFont,
    required this.primaryLogoRef,
    required this.chartColors,
  });

  factory _ResolvedBrandPalette.fromBrandKit(WorkspaceBrandKit kit) {
    final palette = kit.paletteArgb;
    final bgRaw =
        palette['background'] ??
        palette['bg'] ??
        palette['canvas'] ??
        WorkspaceDeckTheme.midnight.backgroundArgb;
    final bg = Color(bgRaw);
    final isLight = bg.computeLuminance() > 0.5;
    final surfaceRaw =
        palette['surface'] ??
        palette['card'] ??
        (isLight
            ? WorkspaceDeckTheme.paper.surfaceArgb
            : WorkspaceDeckTheme.midnight.surfaceArgb);
    final surface = Color(surfaceRaw);
    final accentRaw =
        palette['accent'] ??
        palette['primary'] ??
        palette['brand'] ??
        (isLight
            ? WorkspaceDeckTheme.paper.accentArgb
            : WorkspaceDeckTheme.midnight.accentArgb);
    final accent = Color(accentRaw);
    final inkRaw =
        palette['ink'] ??
        palette['text'] ??
        palette['foreground'] ??
        (isLight
            ? WorkspaceDeckTheme.paper.inkArgb
            : WorkspaceDeckTheme.midnight.inkArgb);
    final mutedRaw =
        palette['mutedInk'] ??
        palette['muted'] ??
        palette['secondaryText'] ??
        (isLight
            ? WorkspaceDeckTheme.paper.mutedInkArgb
            : WorkspaceDeckTheme.midnight.mutedInkArgb);

    final ink = ensureWcagTextContrast(Color(inkRaw), bg);
    final muted = ensureWcagTextContrast(Color(mutedRaw), bg);
    final displayFont = kit.displayFont.trim().isNotEmpty
        ? kit.displayFont.trim()
        : 'Inter';
    final bodyFont = kit.bodyFont.trim().isNotEmpty
        ? kit.bodyFont.trim()
        : displayFont;
    final monoFont = kit.monoFont.trim().isNotEmpty
        ? kit.monoFont.trim()
        : 'JetBrains Mono';
    final logoRef =
        kit.logoAssetRefs['primary'] ??
        kit.logoAssetRefs['mark'] ??
        (kit.logoAssetRefs.isEmpty ? null : kit.logoAssetRefs.values.first);

    final secondaryRaw = palette['secondary'] ?? palette['accent2'];
    final chartColors = <Color>[
      accent,
      if (secondaryRaw != null) Color(secondaryRaw),
      const Color(0xFF10B981),
      const Color(0xFFF59E0B),
      const Color(0xFFA78BFA),
      const Color(0xFFF43F5E),
    ];

    return _ResolvedBrandPalette(
      background: bg,
      surface: surface,
      accent: accent,
      ink: ink,
      mutedInk: muted,
      displayFont: displayFont,
      bodyFont: bodyFont,
      monoFont: monoFont,
      primaryLogoRef: logoRef,
      chartColors: chartColors,
    );
  }
}

/// Result of cascading a Slide Master's chrome and theme to linked slides.
@immutable
class DeckMasterCascadeResult {
  final List<CanvasNode> updatedNodes;
  final List<CanvasNode> createdNodes;
  final List<String> removedNodeIds;

  const DeckMasterCascadeResult({
    this.updatedNodes = const [],
    this.createdNodes = const [],
    this.removedNodeIds = const [],
  });

  /// Combined list of existing updated nodes and newly created master chrome
  /// nodes, suitable for upsert-by-ID workflows.
  List<CanvasNode> get allUpserts => [...updatedNodes, ...createdNodes];
}

/// Resolves master tokens (`{{slideNumber}}`, `{{slideCount}}`, `{{slideName}}`)
/// and cascades header, footer, slide-number, and theme updates from a Slide
/// Master frame to all linked slides.
class DeckMasterSyncService {
  const DeckMasterSyncService._();

  static const String headerSlotName = 'Master Header';
  static const String footerSlotName = 'Master Footer';
  static const String slideNumberSlotName = 'Master Slide Number';

  /// Replaces `{{slideNumber}}`, `{{slideCount}}`, and `{{slideName}}` tokens.
  static String resolveMasterTokens(
    String template, {
    required int slideNumber,
    required int slideCount,
    String? slideName,
  }) {
    if (template.isEmpty) return '';
    return template
        .replaceAll('{{slideNumber}}', '$slideNumber')
        .replaceAll('{{slideCount}}', '$slideCount')
        .replaceAll('{{slideName}}', slideName ?? '');
  }

  /// Cascades visual theme, header, footer, slide-number chrome, and token
  /// substitution from [masterFrame] to all slides with `masterId == masterFrame.id`.
  static DeckMasterCascadeResult cascadeMaster({
    required CanvasNode masterFrame,
    required List<CanvasNode> pageNodes,
    WorkspaceBrandKit? brandKit,
    String Function()? generateId,
  }) {
    if (masterFrame.payload is! FramePayload) {
      return const DeckMasterCascadeResult();
    }
    final nextId = generateId ?? const Uuid().v4;
    final masterFp = masterFrame.payload as FramePayload;
    final allFrames = DeckTemplateComposer.sortedSlideFrames(pageNodes);
    final contentSlides = allFrames
        .where((f) => !(f.payload as FramePayload).isSlideMaster)
        .toList(growable: false);
    final slideCount = math.max(1, contentSlides.length);

    final childrenByParent = <String, List<CanvasNode>>{};
    for (final node in pageNodes) {
      final pid = node.parentId;
      if (pid != null) {
        childrenByParent.putIfAbsent(pid, () => []).add(node);
      }
    }

    final resolvedBrand = brandKit != null
        ? _ResolvedBrandPalette.fromBrandKit(brandKit)
        : null;
    final effectiveBg = resolvedBrand?.background ?? masterFp.background;
    final effectiveBorder =
        resolvedBrand?.accent.withValues(alpha: 0.45) ?? masterFp.borderColor;
    final chromeColor = ensureWcagTextContrast(
      resolvedBrand?.mutedInk ??
          (effectiveBg.computeLuminance() > 0.5
              ? const Color(0xFF475569)
              : const Color(0xFF94A3B8)),
      effectiveBg,
    );
    final chromeFont = resolvedBrand?.bodyFont ?? 'Inter';

    final updatedById = <String, CanvasNode>{};
    final createdNodes = <CanvasNode>[];
    final removedNodeIds = <String>[];

    for (var i = 0; i < contentSlides.length; i++) {
      final slide = contentSlides[i];
      final slideFp = slide.payload as FramePayload;
      if (slide.locked || slideFp.masterId != masterFrame.id) continue;

      final slideNumber = i + 1;
      updatedById[slide.id] = slide.copyWith(
        payload: slideFp.copyWith(
          background: effectiveBg,
          backgroundGradientEnd: resolvedBrand != null
              ? null
              : masterFp.backgroundGradientEnd,
          clearGradient:
              resolvedBrand != null || masterFp.backgroundGradientEnd == null,
          fills: [
            FrameFill(
              color: effectiveBg,
              gradientEnd: resolvedBrand != null
                  ? null
                  : masterFp.backgroundGradientEnd,
            ),
          ],
          borderColor: effectiveBorder,
          borderWidth: masterFp.borderWidth,
          strokes: [
            FrameStroke(
              color: effectiveBorder,
              weight: masterFp.borderWidth > 0 ? masterFp.borderWidth : 1.5,
            ),
          ],
          masterHeader: masterFp.masterHeader,
          masterFooter: masterFp.masterFooter,
          showSlideNumber: masterFp.showSlideNumber,
        ),
      );

      if (brandKit != null) {
        final brandMoves = DeckTemplateComposer.buildBrandKitApplyMoves(
          targetFrames: [updatedById[slide.id]!],
          pageNodes: pageNodes,
          brandKit: brandKit,
        );
        for (final m in brandMoves) {
          if (m.id != slide.id) {
            updatedById[m.id] = m;
          }
        }
      }

      final directChildren = childrenByParent[slide.id] ?? const <CanvasNode>[];
      CanvasNode? findSlot(String slotName) {
        for (final child in directChildren) {
          if (child.name == slotName) return child;
        }
        return null;
      }

      final padX = math.max(20.0, slide.width * 0.05);
      final padY = math.max(12.0, slide.height * 0.04);

      void syncSlot({
        required String slotName,
        required String resolvedText,
        required double x,
        required double y,
        required double width,
        required double height,
        required TextAlign align,
      }) {
        final existing = findSlot(slotName);
        if (resolvedText.trim().isEmpty) {
          if (existing != null && !existing.locked) {
            removedNodeIds.add(existing.id);
            final existingPayload = existing.payload;
            updatedById[existing.id] = existing.copyWith(
              visible: false,
              payload: existingPayload is TextPayload
                  ? existingPayload.copyWith(text: '')
                  : existingPayload,
            );
          }
          return;
        }

        if (existing != null) {
          if (existing.locked) return;
          final basePayload = existing.payload is TextPayload
              ? existing.payload as TextPayload
              : TextPayload();
          updatedById[existing.id] = existing.copyWith(
            visible: true,
            x: x,
            y: y,
            width: width,
            height: height,
            payload: basePayload.copyWith(
              text: resolvedText,
              color: chromeColor,
              fontFamily: chromeFont,
              textAlign: align,
            ),
          );
        } else {
          createdNodes.add(
            CanvasNode(
              id: nextId(),
              type: NodeType.text,
              x: x,
              y: y,
              width: width,
              height: height,
              parentId: slide.id,
              pageId: slide.pageId,
              name: slotName,
              payload: TextPayload(
                text: resolvedText,
                fontSize: 12.0,
                fontFamily: chromeFont,
                color: chromeColor,
                textAlign: align,
              ),
            ),
          );
        }
      }

      syncSlot(
        slotName: headerSlotName,
        resolvedText: resolveMasterTokens(
          masterFp.masterHeader,
          slideNumber: slideNumber,
          slideCount: slideCount,
          slideName: slideFp.name,
        ),
        x: slide.x + padX,
        y: slide.y + padY * 0.5,
        width: math.max(80.0, slide.width - padX * 2),
        height: 22.0,
        align: TextAlign.left,
      );

      syncSlot(
        slotName: footerSlotName,
        resolvedText: resolveMasterTokens(
          masterFp.masterFooter,
          slideNumber: slideNumber,
          slideCount: slideCount,
          slideName: slideFp.name,
        ),
        x: slide.x + padX,
        y: slide.y + slide.height - padY * 0.5 - 22.0,
        width: math.max(80.0, (slide.width - padX * 2) * 0.72),
        height: 22.0,
        align: TextAlign.left,
      );

      syncSlot(
        slotName: slideNumberSlotName,
        resolvedText: masterFp.showSlideNumber
            ? '$slideNumber / $slideCount'
            : '',
        x: slide.x + slide.width - padX - 84.0,
        y: slide.y + slide.height - padY * 0.5 - 22.0,
        width: 84.0,
        height: 22.0,
        align: TextAlign.right,
      );

      // Also resolve {{slideNumber}} / {{slideCount}} tokens on any other
      // descendant text nodes on the linked slide.
      void resolveDescendantTokens(String parentId) {
        final kids = childrenByParent[parentId];
        if (kids == null) return;
        for (final kid in kids) {
          if (kid.name != headerSlotName &&
              kid.name != footerSlotName &&
              kid.name != slideNumberSlotName &&
              !kid.locked) {
            final current = updatedById[kid.id] ?? kid;
            final payload = current.payload;
            if (payload is TextPayload &&
                (payload.text.contains('{{slideNumber}}') ||
                    payload.text.contains('{{slideCount}}') ||
                    payload.text.contains('{{slideName}}'))) {
              updatedById[kid.id] = current.copyWith(
                payload: payload.copyWith(
                  text: resolveMasterTokens(
                    payload.text,
                    slideNumber: slideNumber,
                    slideCount: slideCount,
                    slideName: slideFp.name,
                  ),
                ),
              );
            }
          }
          resolveDescendantTokens(kid.id);
        }
      }

      resolveDescendantTokens(slide.id);
    }

    return DeckMasterCascadeResult(
      updatedNodes: updatedById.values.toList(growable: false),
      createdNodes: createdNodes,
      removedNodeIds: removedNodeIds,
    );
  }
}
