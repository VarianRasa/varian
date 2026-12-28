import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../../../app/theme.dart';
import '../../../domain/models/node.dart';
import '../../../domain/models/node_payload.dart';
import '../../../domain/models/workspace_design_system.dart';
import '../../capture/domain/capture_item.dart';
import '../state/workspace_studio_provider.dart';
import 'deck_template_composer.dart';

/// Supported structural slide layouts synthesized by [DeckOutlineGenerator].
enum DeckOutlineSlideLayout { title, section, bullets, twoColumn, kpi, quote }

/// Structured specification for a single generated presentation slide.
@immutable
class DeckOutlineSlideSpec {
  final String title;
  final String? subtitle;
  final List<String> bullets;
  final List<({String metric, String label})> metrics;
  final String? quote;
  final String? quoteAttribution;
  final String speakerNotes;
  final DeckOutlineSlideLayout layout;
  final List<String> leftBullets;
  final List<String> rightBullets;

  const DeckOutlineSlideSpec({
    required this.title,
    this.subtitle,
    this.bullets = const [],
    this.metrics = const [],
    this.quote,
    this.quoteAttribution,
    this.speakerNotes = '',
    this.layout = DeckOutlineSlideLayout.bullets,
    this.leftBullets = const [],
    this.rightBullets = const [],
  });
}

/// Structured multi-slide deck specification ready for canvas composition.
@immutable
class DeckOutlineSpec {
  final String deckTitle;
  final String? subtitle;
  final List<DeckOutlineSlideSpec> slides;

  const DeckOutlineSpec({
    required this.deckTitle,
    this.subtitle,
    required this.slides,
  });
}

/// Pure-domain deck outline parser and multi-slide composer turning Markdown
/// notes, [CaptureItem] collections, or structured [DeckOutlineSpec] definitions
/// into Brand Kit-themed canvas slides with speaker notes.
class DeckOutlineGenerator {
  const DeckOutlineGenerator._();

  static final RegExp _kpiLinePattern = RegExp(
    r'^(?:\*\*)?([+\-$€£¥]?\d+(?:[.,]\d+)?(?:[%xXkKmMbB+]+)?)(?:\*\*)?\s*(?:[:|\-–—]\s*|\s+)(.+)$',
  );

  /// Parses structured or unstructured Markdown notes into a [DeckOutlineSpec].
  static DeckOutlineSpec parseMarkdown(String markdown) {
    final normalized = markdown.replaceAll('\r\n', '\n').trim();
    if (normalized.isEmpty) {
      return const DeckOutlineSpec(
        deckTitle: 'Untitled Presentation',
        subtitle: 'Generated deck outline',
        slides: [
          DeckOutlineSlideSpec(
            title: 'Untitled Presentation',
            subtitle: 'Add content to customize this slide.',
            speakerNotes: 'Introduce the presentation topic.',
            layout: DeckOutlineSlideLayout.title,
          ),
        ],
      );
    }

    final lines = normalized.split('\n');
    String? deckTitle;
    String? deckSubtitle;
    final slides = <DeckOutlineSlideSpec>[];

    String? currentTitle;
    String? currentSubtitle;
    final currentBullets = <String>[];
    final currentMetrics = <({String metric, String label})>[];
    final currentQuoteLines = <String>[];
    String? currentQuoteAttr;
    final currentNotes = <String>[];
    var currentIsSection = false;
    var hasDeckTitleSlide = false;

    void flushCurrentSlide() {
      if (currentTitle == null &&
          currentBullets.isEmpty &&
          currentMetrics.isEmpty &&
          currentQuoteLines.isEmpty) {
        return;
      }

      final title = (currentTitle ?? deckTitle ?? 'Key Point').trim();
      final quoteText = currentQuoteLines.join(' ').trim();
      final notes = currentNotes.join('\n').trim();

      final DeckOutlineSlideLayout layout;
      var leftBullets = const <String>[];
      var rightBullets = const <String>[];

      if (quoteText.isNotEmpty) {
        layout = DeckOutlineSlideLayout.quote;
      } else if (currentMetrics.length >= 2) {
        layout = DeckOutlineSlideLayout.kpi;
      } else if (currentIsSection &&
          currentBullets.isEmpty &&
          currentMetrics.isEmpty) {
        layout = DeckOutlineSlideLayout.section;
      } else if (currentBullets.length >= 6) {
        layout = DeckOutlineSlideLayout.twoColumn;
        final mid = (currentBullets.length / 2).ceil();
        leftBullets = List<String>.unmodifiable(currentBullets.sublist(0, mid));
        rightBullets = List<String>.unmodifiable(currentBullets.sublist(mid));
      } else {
        layout = DeckOutlineSlideLayout.bullets;
      }

      final allBullets = <String>[
        ...currentBullets,
        if (layout != DeckOutlineSlideLayout.kpi)
          for (final m in currentMetrics) '${m.metric} — ${m.label}',
      ];

      slides.add(
        DeckOutlineSlideSpec(
          title: title,
          subtitle: currentSubtitle,
          bullets: List<String>.unmodifiable(allBullets),
          metrics: layout == DeckOutlineSlideLayout.kpi
              ? List<({String metric, String label})>.unmodifiable(
                  currentMetrics.take(4),
                )
              : const [],
          quote: quoteText.isNotEmpty ? quoteText : null,
          quoteAttribution: currentQuoteAttr,
          speakerNotes: notes.isNotEmpty
              ? notes
              : _defaultNotesForSlide(
                  title: title,
                  bullets: allBullets,
                  quote: quoteText,
                ),
          layout: layout,
          leftBullets: leftBullets,
          rightBullets: rightBullets,
        ),
      );

      currentTitle = null;
      currentSubtitle = null;
      currentBullets.clear();
      currentMetrics.clear();
      currentQuoteLines.clear();
      currentQuoteAttr = null;
      currentNotes.clear();
      currentIsSection = false;
    }

    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;

      if (line == '---' || line == '***') {
        flushCurrentSlide();
        continue;
      }

      final commentNote = RegExp(
        r'^<!--\s*(?:notes?|speaker\s*notes?)\s*:\s*(.+?)\s*-->$',
        caseSensitive: false,
      ).firstMatch(line);
      if (commentNote != null) {
        currentNotes.add(commentNote.group(1)!.trim());
        continue;
      }

      final explicitNote = RegExp(
        r'^(?:speaker\s+notes?|notes?)\s*:\s*(.+)$',
        caseSensitive: false,
      ).firstMatch(line);
      if (explicitNote != null) {
        currentNotes.add(explicitNote.group(1)!.trim());
        continue;
      }

      if (line.startsWith('# ') && !line.startsWith('##')) {
        final heading = _stripMarkdownInline(line.substring(2));
        if (deckTitle == null) {
          deckTitle = heading;
          hasDeckTitleSlide = true;
        } else {
          flushCurrentSlide();
          currentTitle = heading;
          currentIsSection = true;
        }
        continue;
      }

      if (line.startsWith('## ') || line.startsWith('### ')) {
        flushCurrentSlide();
        final prefixLen = line.startsWith('### ') ? 4 : 3;
        currentTitle = _stripMarkdownInline(line.substring(prefixLen));
        continue;
      }

      if (line.startsWith('>')) {
        final quoteContent = _stripMarkdownInline(line.substring(1));
        if (quoteContent.isNotEmpty) {
          if (quoteContent.startsWith('—') ||
              quoteContent.startsWith('–') ||
              quoteContent.startsWith('- ')) {
            currentQuoteAttr = quoteContent
                .replaceFirst(RegExp(r'^[—–\-]\s*'), '')
                .trim();
          } else {
            currentQuoteLines.add(quoteContent);
          }
        }
        continue;
      }

      final bulletMatch = RegExp(
        r'^(?:[-*+]|\d+[.)])\s+(.+)$',
      ).firstMatch(line);
      if (bulletMatch != null) {
        final itemText = bulletMatch.group(1)!.trim();
        final kpiMatch = _kpiLinePattern.firstMatch(itemText);
        if (kpiMatch != null) {
          currentMetrics.add((
            metric: _stripMarkdownInline(kpiMatch.group(1)!),
            label: _stripMarkdownInline(kpiMatch.group(2)!),
          ));
        } else {
          currentBullets.add(_stripMarkdownInline(itemText));
        }
        continue;
      }

      final cleaned = _stripMarkdownInline(line);
      if (cleaned.isEmpty) continue;

      if (currentTitle == null &&
          slides.isEmpty &&
          hasDeckTitleSlide &&
          deckSubtitle == null) {
        deckSubtitle = cleaned;
      } else if (currentTitle == null) {
        currentTitle = cleaned;
      } else if (currentSubtitle == null &&
          currentBullets.isEmpty &&
          currentMetrics.isEmpty &&
          currentQuoteLines.isEmpty) {
        currentSubtitle = cleaned;
      } else {
        currentBullets.add(cleaned);
      }
    }

    flushCurrentSlide();

    final resolvedDeckTitle =
        deckTitle ?? (slides.isNotEmpty ? slides.first.title : 'Deck Outline');
    final finalSlides = <DeckOutlineSlideSpec>[
      DeckOutlineSlideSpec(
        title: resolvedDeckTitle,
        subtitle:
            deckSubtitle ??
            '${slides.length} key section${slides.length == 1 ? '' : 's'}',
        speakerNotes:
            'Welcome the audience and frame "$resolvedDeckTitle"${deckSubtitle != null ? ': $deckSubtitle' : '.'}',
        layout: DeckOutlineSlideLayout.title,
      ),
      ...slides,
    ];

    return DeckOutlineSpec(
      deckTitle: resolvedDeckTitle,
      subtitle: deckSubtitle,
      slides: List<DeckOutlineSlideSpec>.unmodifiable(finalSlides),
    );
  }

  /// Generates a complete Brand Kit-styled multi-slide deck from Markdown notes.
  static List<CanvasNode> fromMarkdown(
    String markdown, {
    WorkspaceBrandKit? brandKit,
    WorkspaceDeckFormat format = WorkspaceDeckFormat.slide16x9,
    List<CanvasNode> existingFrames = const [],
    Offset fallbackCenterWorld = Offset.zero,
    String? pageId,
    String Function()? generateId,
  }) {
    final spec = parseMarkdown(markdown);
    return fromOutline(
      spec,
      brandKit: brandKit,
      format: format,
      existingFrames: existingFrames,
      fallbackCenterWorld: fallbackCenterWorld,
      pageId: pageId,
      generateId: generateId,
    );
  }

  /// Synthesizes a multi-slide deck from captured research notes, links, and
  /// media [items].
  static List<CanvasNode> fromCaptureItems(
    List<CaptureItem> items, {
    String? deckTitle,
    WorkspaceBrandKit? brandKit,
    WorkspaceDeckFormat format = WorkspaceDeckFormat.slide16x9,
    List<CanvasNode> existingFrames = const [],
    Offset fallbackCenterWorld = Offset.zero,
    String? pageId,
    String Function()? generateId,
  }) {
    final activeItems = items
        .where((item) => item.status != CaptureStatus.deleted)
        .toList(growable: false);

    final resolvedTitle = (deckTitle?.trim().isNotEmpty == true
        ? deckTitle!.trim()
        : activeItems
                  .map((item) => item.title ?? item.linkMetadata?.title)
                  .whereType<String>()
                  .map((s) => s.trim())
                  .where((s) => s.isNotEmpty)
                  .firstOrNull ??
              'Captured Research Deck');

    final slides = <DeckOutlineSlideSpec>[
      DeckOutlineSlideSpec(
        title: resolvedTitle,
        subtitle:
            'Synthesized from ${activeItems.length} capture${activeItems.length == 1 ? '' : 's'}',
        speakerNotes:
            'Walk through the ${activeItems.length} captured insights collected for $resolvedTitle.',
        layout: DeckOutlineSlideLayout.title,
      ),
    ];

    for (var i = 0; i < activeItems.length; i++) {
      final item = activeItems[i];
      final slideTitle = (item.title?.trim().isNotEmpty == true
          ? item.title!.trim()
          : item.linkMetadata?.title?.trim().isNotEmpty == true
          ? item.linkMetadata!.title!.trim()
          : 'Insight ${i + 1}');
      final bodySource = [
        item.text,
        item.extractedText,
        item.linkMetadata?.description,
      ].whereType<String>().map((s) => s.trim()).where((s) => s.isNotEmpty);
      final combinedBody = bodySource.join('\n');

      final bullets = <String>[];
      final metrics = <({String metric, String label})>[];
      String? quote;

      if (combinedBody.isNotEmpty) {
        for (final rawLine in combinedBody.split('\n')) {
          final line = rawLine.trim();
          if (line.isEmpty) continue;
          if (line.startsWith('>')) {
            quote = _stripMarkdownInline(line.substring(1));
            continue;
          }
          final cleanedLine = _stripMarkdownInline(
            line.replaceFirst(RegExp(r'^(?:[-*+]|\d+[.)])\s+'), ''),
          );
          final kpi = _kpiLinePattern.firstMatch(cleanedLine);
          if (kpi != null) {
            metrics.add((
              metric: kpi.group(1)!.trim(),
              label: kpi.group(2)!.trim(),
            ));
          } else if (cleanedLine.isNotEmpty) {
            bullets.add(cleanedLine);
          }
        }
      }
      if (bullets.isEmpty && metrics.isEmpty && quote == null) {
        bullets.add(
          item.sourceUri != null
              ? 'Reference: ${item.sourceUri}'
              : 'Captured ${item.kind.name} artifact',
        );
      }

      final notesParts = <String>[
        'Source capture (${item.kind.name}): $slideTitle.',
        if (item.sourceUri != null && item.sourceUri!.isNotEmpty)
          'URL: ${item.sourceUri}',
        if (item.linkMetadata?.siteName != null &&
            item.linkMetadata!.siteName!.isNotEmpty)
          'Publisher: ${item.linkMetadata!.siteName}',
      ];

      final DeckOutlineSlideLayout layout;
      if (quote != null && quote.isNotEmpty) {
        layout = DeckOutlineSlideLayout.quote;
      } else if (metrics.length >= 2) {
        layout = DeckOutlineSlideLayout.kpi;
      } else {
        layout = DeckOutlineSlideLayout.bullets;
      }

      slides.add(
        DeckOutlineSlideSpec(
          title: slideTitle,
          subtitle: item.linkMetadata?.siteName,
          bullets: bullets.take(6).toList(growable: false),
          metrics: metrics.take(4).toList(growable: false),
          quote: quote,
          speakerNotes: notesParts.join(' '),
          layout: layout,
        ),
      );
    }

    return fromOutline(
      DeckOutlineSpec(
        deckTitle: resolvedTitle,
        subtitle: 'Synthesized from ${activeItems.length} captures',
        slides: slides,
      ),
      brandKit: brandKit,
      format: format,
      existingFrames: existingFrames,
      fallbackCenterWorld: fallbackCenterWorld,
      pageId: pageId,
      generateId: generateId,
    );
  }

  /// Composes structured [CanvasNode] slides from [spec] styled with [brandKit].
  static List<CanvasNode> fromOutline(
    DeckOutlineSpec spec, {
    WorkspaceBrandKit? brandKit,
    WorkspaceDeckFormat format = WorkspaceDeckFormat.slide16x9,
    List<CanvasNode> existingFrames = const [],
    Offset fallbackCenterWorld = Offset.zero,
    String? pageId,
    String Function()? generateId,
  }) {
    final nextId = generateId ?? const Uuid().v4;
    final activeKit =
        brandKit ??
        WorkspaceBrandKit.fromDeckTheme(WorkspaceDeckTheme.midnight);
    final palette = _OutlinePalette.fromBrandKit(activeKit);

    final frameW = format.widthPx.toDouble() * 0.5;
    final frameH = format.heightPx.toDouble() * 0.5;
    final padX = math.max(24.0, frameW * 0.065);
    final padY = math.max(20.0, frameH * 0.085);
    final contentW = math.max(120.0, frameW - padX * 2);
    final contentH = math.max(96.0, frameH - padY * 2);
    final titleFontSize = (math.min(frameW, frameH) * 0.072).clamp(20.0, 44.0);
    final headingFontSize = (titleFontSize * 0.78).clamp(18.0, 34.0);
    final bodyFontSize = (math.min(frameW, frameH) * 0.032).clamp(13.0, 19.0);

    final slidesToBuild = spec.slides.isEmpty
        ? [
            DeckOutlineSlideSpec(
              title: spec.deckTitle,
              subtitle: spec.subtitle,
              speakerNotes: 'Present ${spec.deckTitle}.',
              layout: DeckOutlineSlideLayout.title,
            ),
          ]
        : spec.slides;

    final workingFrames = List<CanvasNode>.from(existingFrames);
    final allNodes = <CanvasNode>[];

    for (var idx = 0; idx < slidesToBuild.length; idx++) {
      final slideSpec = slidesToBuild[idx];
      final slideNumber = idx + 1;
      final origin = DeckTemplateComposer.computeNextSlideOrigin(
        workingFrames,
        fallbackCenterWorld: fallbackCenterWorld,
        frameWidth: frameW,
        frameHeight: frameH,
      );
      final frameId = nextId();
      final frame = CanvasNode(
        id: frameId,
        type: NodeType.frame,
        x: origin.dx,
        y: origin.dy,
        width: frameW,
        height: frameH,
        pageId: pageId,
        name: slideSpec.title,
        payload: FramePayload(
          name: slideSpec.title,
          background: palette.background,
          fills: [FrameFill(color: palette.background)],
          borderColor: palette.accent.withValues(alpha: 0.45),
          borderWidth: 1.5,
          strokes: [
            FrameStroke(
              color: palette.accent.withValues(alpha: 0.45),
              weight: 1.5,
            ),
          ],
          cornerRadius: 12.0,
          isLandscape: format.widthPx >= format.heightPx,
          speakerNotes: slideSpec.speakerNotes.isNotEmpty
              ? slideSpec.speakerNotes
              : _defaultNotesForSlide(
                  title: slideSpec.title,
                  bullets: slideSpec.bullets,
                  quote: slideSpec.quote ?? '',
                ),
          deckTransition: idx == 0
              ? DeckSlideTransition.fade
              : DeckSlideTransition.slide,
        ),
      );
      allNodes.add(frame);
      workingFrames.add(frame);

      final children = <CanvasNode>[];
      switch (slideSpec.layout) {
        case DeckOutlineSlideLayout.title:
          final pillW = math.min(contentW * 0.45, 200.0);
          children.add(
            CanvasNode(
              id: nextId(),
              type: NodeType.rectangle,
              x: origin.dx + padX,
              y: origin.dy + padY,
              width: pillW,
              height: 30.0,
              parentId: frameId,
              pageId: pageId,
              name: 'Deck Eyebrow',
              payload: ShapePayload(
                label: activeKit.name.toUpperCase(),
                fill: palette.accent.withValues(alpha: 0.16),
                stroke: palette.accent,
                strokeWidth: 1.2,
                cornerRadius: 999.0,
                labelColor: ensureWcagTextContrast(
                  palette.accent,
                  Color.alphaBlend(
                    palette.accent.withValues(alpha: 0.16),
                    palette.background,
                  ),
                ),
                labelFontFamily: palette.bodyFont,
              ),
            ),
          );
          final titleTop = origin.dy + padY + 52.0;
          final titleH = math.min(contentH * 0.46, titleFontSize * 2.8);
          children.add(
            CanvasNode(
              id: nextId(),
              type: NodeType.text,
              x: origin.dx + padX,
              y: titleTop,
              width: contentW * 0.9,
              height: titleH,
              parentId: frameId,
              pageId: pageId,
              name: 'Title Headline',
              payload: TextPayload(
                text: slideSpec.title,
                fontSize: titleFontSize,
                fontWeight: FontWeight.w700,
                fontFamily: palette.displayFont,
                color: palette.ink,
                lineHeight: 1.15,
              ),
            ),
          );
          if (slideSpec.subtitle != null &&
              slideSpec.subtitle!.trim().isNotEmpty) {
            final subTop = math.min(
              origin.dy + frameH - padY - 36.0,
              titleTop + titleH + 12.0,
            );
            children.add(
              CanvasNode(
                id: nextId(),
                type: NodeType.text,
                x: origin.dx + padX,
                y: subTop,
                width: contentW * 0.8,
                height: math.max(32.0, origin.dy + frameH - padY - subTop),
                parentId: frameId,
                pageId: pageId,
                name: 'Title Subtitle',
                payload: TextPayload(
                  text: slideSpec.subtitle!.trim(),
                  fontSize: bodyFontSize,
                  fontFamily: palette.bodyFont,
                  color: palette.mutedInk,
                  lineHeight: 1.35,
                ),
              ),
            );
          }
          final logoRef = palette.primaryLogoRef;
          if (logoRef != null) {
            final logoW = (frameW * 0.12).clamp(48.0, 120.0).toDouble();
            final logoH = (logoW * 0.42).clamp(24.0, 52.0).toDouble();
            children.add(
              CanvasNode(
                id: nextId(),
                type: NodeType.image,
                x: origin.dx + frameW - padX - logoW,
                y: origin.dy + padY,
                width: logoW,
                height: logoH,
                parentId: frameId,
                pageId: pageId,
                name: DeckTemplateComposer.brandLogoNodeName,
                payload: ImagePayload(
                  storagePath: logoRef.path,
                  mimeType: logoRef.mimeType,
                  fit: 'contain',
                  aspectRatioLocked: true,
                  caption: '${activeKit.name} Logo',
                ),
              ),
            );
          }

        case DeckOutlineSlideLayout.section:
          children.add(
            CanvasNode(
              id: nextId(),
              type: NodeType.rectangle,
              x: origin.dx + padX,
              y: origin.dy + padY + contentH * 0.25,
              width: 72.0,
              height: 6.0,
              parentId: frameId,
              pageId: pageId,
              name: 'Section Accent Bar',
              payload: ShapePayload(
                fill: palette.accent,
                stroke: palette.accent,
                strokeWidth: 0.0,
                cornerRadius: 999.0,
              ),
            ),
          );
          children.add(
            CanvasNode(
              id: nextId(),
              type: NodeType.text,
              x: origin.dx + padX,
              y: origin.dy + padY + contentH * 0.30,
              width: contentW * 0.9,
              height: math.max(52.0, contentH * 0.34),
              parentId: frameId,
              pageId: pageId,
              name: 'Section Heading',
              payload: TextPayload(
                text: slideSpec.title,
                fontSize: titleFontSize,
                fontWeight: FontWeight.w700,
                fontFamily: palette.displayFont,
                color: palette.ink,
                lineHeight: 1.15,
              ),
            ),
          );
          if (slideSpec.subtitle != null &&
              slideSpec.subtitle!.trim().isNotEmpty) {
            children.add(
              CanvasNode(
                id: nextId(),
                type: NodeType.text,
                x: origin.dx + padX,
                y: origin.dy + padY + contentH * 0.66,
                width: contentW * 0.78,
                height: math.max(32.0, contentH * 0.22),
                parentId: frameId,
                pageId: pageId,
                name: 'Section Subtitle',
                payload: TextPayload(
                  text: slideSpec.subtitle!.trim(),
                  fontSize: bodyFontSize,
                  fontFamily: palette.bodyFont,
                  color: palette.mutedInk,
                  lineHeight: 1.35,
                ),
              ),
            );
          }

        case DeckOutlineSlideLayout.bullets:
          final headerH = math.min(54.0, contentH * 0.22);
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
              name: 'Slide Heading',
              payload: TextPayload(
                text: slideSpec.title,
                fontSize: headingFontSize,
                fontWeight: FontWeight.w700,
                fontFamily: palette.displayFont,
                color: palette.ink,
              ),
            ),
          );
          final cardTop = origin.dy + padY + headerH + 14.0;
          final cardH = math.max(72.0, origin.dy + frameH - padY - cardTop);
          children.add(
            CanvasNode(
              id: nextId(),
              type: NodeType.rectangle,
              x: origin.dx + padX,
              y: cardTop,
              width: contentW,
              height: cardH,
              parentId: frameId,
              pageId: pageId,
              name: 'Content Surface',
              payload: ShapePayload(
                fill: palette.surface,
                stroke: palette.accent.withValues(alpha: 0.30),
                strokeWidth: 1.0,
                cornerRadius: 12.0,
              ),
            ),
          );
          final bulletBody = slideSpec.bullets.isNotEmpty
              ? slideSpec.bullets.map((b) => '- $b').join('\n')
              : (slideSpec.subtitle ?? 'Key takeaways for slide $slideNumber');
          children.add(
            CanvasNode(
              id: nextId(),
              type: NodeType.text,
              x: origin.dx + padX + 20.0,
              y: cardTop + 18.0,
              width: math.max(60.0, contentW - 40.0),
              height: math.max(40.0, cardH - 36.0),
              parentId: frameId,
              pageId: pageId,
              name: 'Bullet Points',
              deckBuildStep: 1,
              payload: TextPayload(
                text: bulletBody,
                fontSize: bodyFontSize,
                fontFamily: palette.bodyFont,
                color: ensureWcagTextContrast(palette.ink, palette.surface),
                lineHeight: 1.5,
              ),
            ),
          );

        case DeckOutlineSlideLayout.twoColumn:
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
              name: 'Split Heading',
              payload: TextPayload(
                text: slideSpec.title,
                fontSize: headingFontSize,
                fontWeight: FontWeight.w700,
                fontFamily: palette.displayFont,
                color: palette.ink,
              ),
            ),
          );
          final gap = math.max(16.0, frameW * 0.03);
          final colW = (contentW - gap) / 2;
          final colTop = origin.dy + padY + headerH + 14.0;
          final colH = math.max(72.0, origin.dy + frameH - padY - colTop);
          final leftItems = slideSpec.leftBullets.isNotEmpty
              ? slideSpec.leftBullets
              : slideSpec.bullets
                    .take((slideSpec.bullets.length / 2).ceil())
                    .toList();
          final rightItems = slideSpec.rightBullets.isNotEmpty
              ? slideSpec.rightBullets
              : slideSpec.bullets.skip(leftItems.length).toList();
          final surfaceInk = ensureWcagTextContrast(
            palette.ink,
            palette.surface,
          );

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
              name: 'Left Column Panel',
              payload: ShapePayload(
                fill: palette.surface,
                stroke: palette.accent.withValues(alpha: 0.30),
                strokeWidth: 1.0,
                cornerRadius: 12.0,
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
              name: 'Left Column Text',
              deckBuildStep: 1,
              payload: TextPayload(
                text: leftItems.map((b) => '- $b').join('\n'),
                fontSize: bodyFontSize,
                fontFamily: palette.bodyFont,
                color: surfaceInk,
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
              name: 'Right Column Panel',
              payload: ShapePayload(
                fill: palette.accent.withValues(alpha: 0.12),
                stroke: palette.accent,
                strokeWidth: 1.2,
                cornerRadius: 12.0,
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
              name: 'Right Column Text',
              deckBuildStep: 2,
              payload: TextPayload(
                text: rightItems.map((b) => '- $b').join('\n'),
                fontSize: bodyFontSize,
                fontFamily: palette.bodyFont,
                color: palette.ink,
                lineHeight: 1.45,
              ),
            ),
          );

        case DeckOutlineSlideLayout.kpi:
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
                text: slideSpec.title,
                fontSize: headingFontSize,
                fontWeight: FontWeight.w700,
                fontFamily: palette.displayFont,
                color: palette.ink,
              ),
            ),
          );
          final kpis = slideSpec.metrics.isNotEmpty
              ? slideSpec.metrics
              : const <({String metric, String label})>[
                  (metric: '+42%', label: 'Growth'),
                  (metric: '3.2x', label: 'Efficiency'),
                ];
          final cardGap = math.max(14.0, frameW * 0.025);
          final cardW = (contentW - cardGap * (kpis.length - 1)) / kpis.length;
          final cardTop = origin.dy + padY + headerH + 14.0;
          final cardH = math.max(72.0, origin.dy + frameH - padY - cardTop);
          final surfaceInk = ensureWcagTextContrast(
            palette.ink,
            palette.surface,
          );
          final accentOnSurface = ensureWcagTextContrast(
            palette.accent,
            palette.surface,
          );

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
                deckBuildStep: i + 1,
                payload: ShapePayload(
                  fill: palette.surface,
                  stroke: palette.accent.withValues(alpha: 0.35),
                  strokeWidth: 1.0,
                  cornerRadius: 12.0,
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
                deckBuildStep: i + 1,
                payload: TextPayload(
                  text: '${kpis[i].metric}\n${kpis[i].label}',
                  fontSize: (bodyFontSize * 1.15).clamp(14.0, 24.0),
                  fontWeight: FontWeight.w700,
                  fontFamily: palette.displayFont,
                  color: i == 0 ? accentOnSurface : surfaceInk,
                  lineHeight: 1.35,
                ),
              ),
            );
          }

        case DeckOutlineSlideLayout.quote:
          final quoteBody = slideSpec.quote ?? slideSpec.title;
          final quoteH = contentH * 0.56;
          final quoteTop = origin.dy + padY + contentH * 0.12;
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
              name: 'Quote Statement',
              payload: TextPayload(
                text: '"$quoteBody"',
                fontSize: titleFontSize * 0.92,
                fontWeight: FontWeight.w700,
                fontStyle: FontStyle.italic,
                fontFamily: palette.displayFont,
                textAlign: TextAlign.center,
                color: palette.ink,
                lineHeight: 1.22,
              ),
            ),
          );
          final attr = slideSpec.quoteAttribution ?? slideSpec.title;
          if (attr.trim().isNotEmpty) {
            final pillW = math.min(contentW * 0.65, 280.0);
            children.add(
              CanvasNode(
                id: nextId(),
                type: NodeType.rectangle,
                x: origin.dx + (frameW - pillW) / 2,
                y: math.min(
                  origin.dy + frameH - padY - 38.0,
                  quoteTop + quoteH + 12.0,
                ),
                width: pillW,
                height: 36.0,
                parentId: frameId,
                pageId: pageId,
                name: 'Quote Attribution',
                payload: ShapePayload(
                  label: attr.trim(),
                  fill: palette.accent,
                  stroke: palette.accent,
                  strokeWidth: 1.0,
                  cornerRadius: 999.0,
                  labelColor: ensureWcagTextContrast(
                    palette.ink,
                    palette.accent,
                  ),
                  labelFontFamily: palette.bodyFont,
                ),
              ),
            );
          }
      }

      allNodes.addAll(children);
    }

    return allNodes;
  }

  static String _stripMarkdownInline(String raw) => raw
      .trim()
      .replaceAll(RegExp(r'\*\*(.+?)\*\*'), r'$1')
      .replaceAll(RegExp(r'__(.+?)__'), r'$1')
      .replaceAll(RegExp(r'`(.+?)`'), r'$1')
      .trim();

  static String _defaultNotesForSlide({
    required String title,
    required List<String> bullets,
    required String quote,
  }) {
    if (quote.isNotEmpty) {
      return 'Pause on the quote for "$title" to reinforce the key takeaway.';
    }
    if (bullets.isNotEmpty) {
      return 'Cover "$title" focusing on: ${bullets.take(3).join('; ')}.';
    }
    return 'Introduce "$title" clearly before transitioning to the next slide.';
  }
}

class _OutlinePalette {
  final Color background;
  final Color surface;
  final Color accent;
  final Color ink;
  final Color mutedInk;
  final String displayFont;
  final String bodyFont;
  final DurableAssetReference? primaryLogoRef;

  const _OutlinePalette({
    required this.background,
    required this.surface,
    required this.accent,
    required this.ink,
    required this.mutedInk,
    required this.displayFont,
    required this.bodyFont,
    required this.primaryLogoRef,
  });

  factory _OutlinePalette.fromBrandKit(WorkspaceBrandKit kit) {
    final p = kit.paletteArgb;
    final bg = Color(
      p['background'] ?? p['bg'] ?? WorkspaceDeckTheme.midnight.backgroundArgb,
    );
    final isLight = bg.computeLuminance() > 0.5;
    final surface = Color(
      p['surface'] ??
          p['card'] ??
          (isLight
              ? WorkspaceDeckTheme.paper.surfaceArgb
              : WorkspaceDeckTheme.midnight.surfaceArgb),
    );
    final accent = Color(
      p['accent'] ??
          p['primary'] ??
          (isLight
              ? WorkspaceDeckTheme.paper.accentArgb
              : WorkspaceDeckTheme.midnight.accentArgb),
    );
    final ink = ensureWcagTextContrast(
      Color(
        p['ink'] ??
            p['text'] ??
            (isLight
                ? WorkspaceDeckTheme.paper.inkArgb
                : WorkspaceDeckTheme.midnight.inkArgb),
      ),
      bg,
    );
    final muted = ensureWcagTextContrast(
      Color(
        p['mutedInk'] ??
            p['muted'] ??
            (isLight
                ? WorkspaceDeckTheme.paper.mutedInkArgb
                : WorkspaceDeckTheme.midnight.mutedInkArgb),
      ),
      bg,
    );
    final displayFont = kit.displayFont.trim().isNotEmpty
        ? kit.displayFont.trim()
        : 'Inter';
    final bodyFont = kit.bodyFont.trim().isNotEmpty
        ? kit.bodyFont.trim()
        : displayFont;
    final logoRef =
        kit.logoAssetRefs['primary'] ??
        kit.logoAssetRefs['mark'] ??
        (kit.logoAssetRefs.isEmpty ? null : kit.logoAssetRefs.values.first);

    return _OutlinePalette(
      background: bg,
      surface: surface,
      accent: accent,
      ink: ink,
      mutedInk: muted,
      displayFont: displayFont,
      bodyFont: bodyFont,
      primaryLogoRef: logoRef,
    );
  }
}
