import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:archive/archive.dart';
import 'package:flutter/material.dart' hide Viewport;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../domain/models/connector_edge.dart';
import '../../domain/models/design_tokens.dart';
import '../../domain/models/node.dart';
import '../../domain/models/node_payload.dart';
import '../../domain/models/viewport.dart';
import '../../domain/models/workspace_design_system.dart';
import '../canvas/domain/deck_template_composer.dart';
import '../canvas/presentation/painters/canvas_painter.dart';
import '../canvas/presentation/painters/grid_painter.dart';
import '../canvas/utils/canvas_image_cache.dart';
import 'deck_pptx_exporter.dart';

/// Rasterized PNG representation of a single slide ready for PDF or ZIP bundling.
@immutable
class DeckExportedSlideImage {
  final String slideId;
  final String name;
  final Uint8List pngBytes;
  final double widthPt;
  final double heightPt;

  const DeckExportedSlideImage({
    required this.slideId,
    required this.name,
    required this.pngBytes,
    required this.widthPt,
    required this.heightPt,
  });
}

/// High-fidelity multi-slide export pipeline for Canva & Decks.
class DeckExportService {
  const DeckExportService._();

  static const double _maxRasterDimension = 2880.0;

  /// Collects [slide] and all nodes belonging to it without pulling neighboring
  /// sibling slide frames.
  static List<CanvasNode> nodesForSlide(
    CanvasNode slide,
    List<CanvasNode> allPageNodes,
    Set<String> topLevelSlideIds,
  ) {
    final nodeById = {for (final n in allPageNodes) n.id: n};
    final slideRect = slide.bounds;
    bool belongs(CanvasNode node) {
      if (node.id == slide.id) return true;
      var cursorId = node.parentId;
      var hops = 0;
      while (cursorId != null && hops < 32) {
        if (cursorId == slide.id) return true;
        if (topLevelSlideIds.contains(cursorId)) return false;
        cursorId = nodeById[cursorId]?.parentId;
        hops++;
      }
      if (node.type == NodeType.frame) return false;
      return slideRect.overlaps(node.bounds);
    }

    return allPageNodes.where(belongs).toList(growable: false);
  }

  /// Renders [slide] offscreen via [CanvasPainter] (with editor guides and
  /// selection handles disabled) to PNG bytes.
  static Future<DeckExportedSlideImage> rasterizeSlideToPng({
    required CanvasNode slide,
    required List<CanvasNode> allPageNodes,
    List<CanvasEdge> edges = const [],
    required Set<String> topLevelSlideIds,
    required CanvasRenderTokens renderTokens,
    DesignTokenSet? designTokens,
    CanvasImageCache? imageCache,
    double pixelRatio = 2.0,
  }) async {
    final rawW = math.max(1.0, slide.width * pixelRatio);
    final rawH = math.max(1.0, slide.height * pixelRatio);
    final clampScale = math.min(
      1.0,
      _maxRasterDimension / math.max(rawW, rawH),
    );
    final targetW = math.max(1, (rawW * clampScale).round());
    final targetH = math.max(1, (rawH * clampScale).round());
    final zoom = targetW / math.max(1.0, slide.width);

    final slideNodes = nodesForSlide(slide, allPageNodes, topLevelSlideIds);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(
      recorder,
      Rect.fromLTWH(0, 0, targetW.toDouble(), targetH.toDouble()),
    );
    CanvasPainter(
      nodes: slideNodes,
      edges: edges,
      viewport: Viewport(x: -slide.x * zoom, y: -slide.y * zoom, zoom: zoom),
      selectedNodeIds: const <String>{},
      renderTokens: renderTokens,
      designTokens: designTokens,
      renderEdges: true,
      renderNodes: true,
      renderForeground: false,
      showQuickCreateHandles: false,
      showEditorGuides: false,
      imageCache: imageCache,
    ).paint(canvas, Size(targetW.toDouble(), targetH.toDouble()));

    final picture = recorder.endRecording();
    final image = await picture.toImage(targetW, targetH);
    try {
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) {
        throw StateError('Failed to encode slide "${slide.id}" to PNG.');
      }
      final title = slide.payload is FramePayload
          ? (slide.payload as FramePayload).name
          : 'Slide';
      return DeckExportedSlideImage(
        slideId: slide.id,
        name: title,
        pngBytes: byteData.buffer.asUint8List(),
        widthPt: slide.width.clamp(144.0, 4000.0).toDouble(),
        heightPt: slide.height.clamp(144.0, 4000.0).toDouble(),
      );
    } finally {
      image.dispose();
      picture.dispose();
    }
  }

  /// Rasterizes all ordered top-level deck slides on a page.
  static Future<List<DeckExportedSlideImage>> rasterizeDeck({
    required List<CanvasNode> allPageNodes,
    List<CanvasEdge> edges = const [],
    required CanvasRenderTokens renderTokens,
    DesignTokenSet? designTokens,
    CanvasImageCache? imageCache,
    double pixelRatio = 2.0,
  }) async {
    final slides = DeckTemplateComposer.sortedSlideFrames(allPageNodes);
    final topIds = slides.map((s) => s.id).toSet();
    final results = <DeckExportedSlideImage>[];
    for (final slide in slides) {
      results.add(
        await rasterizeSlideToPng(
          slide: slide,
          allPageNodes: allPageNodes,
          edges: edges,
          topLevelSlideIds: topIds,
          renderTokens: renderTokens,
          designTokens: designTokens,
          imageCache: imageCache,
          pixelRatio: pixelRatio,
        ),
      );
    }
    return results;
  }

  /// Packages rasterized slides into a multi-page PDF matching each slide's
  /// exact aspect ratio.
  static Future<Uint8List> exportDeckPdfFromSlideImages(
    List<DeckExportedSlideImage> slides,
  ) async {
    if (slides.isEmpty) {
      throw ArgumentError.value(slides, 'slides', 'Deck has no slides.');
    }
    final pdf = pw.Document();
    for (final slide in slides) {
      final imageProvider = pw.MemoryImage(slide.pngBytes);
      pdf.addPage(
        pw.Page(
          pageFormat: PdfPageFormat(slide.widthPt, slide.heightPt),
          margin: pw.EdgeInsets.zero,
          build: (_) => pw.FullPage(
            ignoreMargins: true,
            child: pw.Image(imageProvider, fit: pw.BoxFit.contain),
          ),
        ),
      );
    }
    return pdf.save();
  }

  /// Bundles rasterized slide PNGs into a numbered `.zip` archive.
  static Uint8List exportDeckPngZipFromSlideImages(
    List<DeckExportedSlideImage> slides,
  ) {
    if (slides.isEmpty) {
      throw ArgumentError.value(slides, 'slides', 'Deck has no slides.');
    }
    final archive = Archive();
    for (var i = 0; i < slides.length; i++) {
      final slide = slides[i];
      final slug = _sanitizeFileSegment(slide.name);
      final prefix = (i + 1).toString().padLeft(2, '0');
      final fileName = '$prefix-$slug.png';
      archive.addFile(
        ArchiveFile(fileName, slide.pngBytes.length, slide.pngBytes),
      );
    }
    final encoded = ZipEncoder().encode(archive);
    return Uint8List.fromList(encoded);
  }

  /// Exports all ordered top-level slides on [allPageNodes] as a print-ready
  /// vector PDF with selectable [pw.Text], vector shapes, vector [pw.Table],
  /// embedded images, optional [bleedPt] expansion, and optional trim/crop marks.
  static Future<Uint8List> exportDeckVectorPdf({
    required List<CanvasNode> allPageNodes,
    double bleedPt = 0.0,
    bool? includeCropMarks,
    Map<String, Uint8List> imageBytesByAssetId = const {},
    double scale = 1.0,
    bool compress = true,
  }) => renderDeckVectorPdfBytes(
    allPageNodes: allPageNodes,
    bleedPt: bleedPt,
    includeCropMarks: includeCropMarks,
    imageBytesByAssetId: imageBytesByAssetId,
    scale: scale,
    compress: compress,
  );

  /// Renders ordered top-level slides on [allPageNodes] into vector PDF bytes.
  static Future<Uint8List> renderDeckVectorPdfBytes({
    required List<CanvasNode> allPageNodes,
    double bleedPt = 0.0,
    bool? includeCropMarks,
    Map<String, Uint8List> imageBytesByAssetId = const {},
    double scale = 1.0,
    bool compress = true,
  }) async {
    final slides = DeckTemplateComposer.sortedSlideFrames(allPageNodes);
    if (slides.isEmpty) {
      throw ArgumentError.value(
        allPageNodes,
        'allPageNodes',
        'Deck has no slides.',
      );
    }

    final topIds = slides.map((s) => s.id).toSet();
    final safeBleed = bleedPt.isFinite
        ? bleedPt.clamp(0.0, 72.0).toDouble()
        : 0.0;
    final drawCropMarks = includeCropMarks ?? (safeBleed > 0.0);
    final safeScale = scale.isFinite && scale > 0 ? scale : 1.0;

    final pdf = pw.Document(compress: compress);
    final fontRegular = pw.Font.helvetica();
    final fontBold = pw.Font.helveticaBold();
    final fontItalic = pw.Font.helveticaOblique();
    final fontBoldItalic = pw.Font.helveticaBoldOblique();
    final fontMono = pw.Font.courier();

    pw.Font resolveFont(String family, FontWeight weight, FontStyle style) {
      final lower = family.toLowerCase();
      if (lower.contains('mono') ||
          lower.contains('code') ||
          lower.contains('courier')) {
        return fontMono;
      }
      final isBold = weight.value >= 600;
      final isItalic = style == FontStyle.italic;
      if (isBold && isItalic) return fontBoldItalic;
      if (isBold) return fontBold;
      if (isItalic) return fontItalic;
      return fontRegular;
    }

    for (final slide in slides) {
      final fp = slide.payload as FramePayload;
      final trimW = (slide.width * safeScale).clamp(72.0, 4000.0).toDouble();
      final trimH = (slide.height * safeScale).clamp(72.0, 4000.0).toDouble();
      final sx = trimW / math.max(1.0, slide.width);
      final sy = trimH / math.max(1.0, slide.height);
      final uScale = math.min(sx, sy);

      final markMargin = drawCropMarks
          ? math.max(18.0, safeBleed + 10.0)
          : safeBleed;
      final pageW = trimW + markMargin * 2;
      final pageH = trimH + markMargin * 2;

      final slideNodes =
          nodesForSlide(
              slide,
              allPageNodes,
              topIds,
            ).where((n) => n.id != slide.id && n.visible).toList()
            ..sort((a, b) => a.zIndex.compareTo(b.zIndex));

      final positionedChildren = <pw.Widget>[];
      for (final node in slideNodes) {
        final left = (node.x - slide.x) * sx;
        final top = (node.y - slide.y) * sy;
        final width = math.max(2.0, node.width * sx);
        final height = math.max(2.0, node.height * sy);
        final widget = _buildVectorNodeWidget(
          node: node,
          width: width,
          height: height,
          uScale: uScale,
          resolveFont: resolveFont,
          imageBytesByAssetId: imageBytesByAssetId,
        );
        if (widget == null) continue;
        final childWidget = node.opacity < 0.999
            ? pw.Opacity(opacity: node.opacity.clamp(0.0, 1.0), child: widget)
            : widget;
        positionedChildren.add(
          pw.Positioned(
            left: left,
            top: top,
            child: pw.SizedBox(
              width: width,
              height: height,
              child: childWidget,
            ),
          ),
        );
      }

      pdf.addPage(
        pw.Page(
          pageFormat: PdfPageFormat(pageW, pageH),
          margin: pw.EdgeInsets.zero,
          build: (_) {
            final bgPdfColor = _toPdfColor(fp.background);
            return pw.FullPage(
              ignoreMargins: true,
              child: pw.Stack(
                children: [
                  // Bleed background covering the trim box + bleed expansion.
                  pw.Positioned(
                    left: markMargin - safeBleed,
                    top: markMargin - safeBleed,
                    child: pw.Container(
                      width: trimW + safeBleed * 2,
                      height: trimH + safeBleed * 2,
                      color: bgPdfColor,
                    ),
                  ),
                  // Slide vector content clipped to trim + bleed box.
                  pw.Positioned(
                    left: markMargin,
                    top: markMargin,
                    child: pw.SizedBox(
                      width: trimW,
                      height: trimH,
                      child: pw.Stack(children: positionedChildren),
                    ),
                  ),
                  if (drawCropMarks)
                    pw.Positioned.fill(
                      child: pw.CustomPaint(
                        size: PdfPoint(pageW, pageH),
                        painter: (PdfGraphics canvas, PdfPoint size) {
                          _paintVectorCropMarks(
                            canvas: canvas,
                            pageSize: size,
                            trimLeft: markMargin,
                            trimBottom: markMargin,
                            trimWidth: trimW,
                            trimHeight: trimH,
                            bleedOffset: math.max(3.0, safeBleed * 0.45),
                          );
                        },
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      );
    }

    return pdf.save();
  }

  static pw.Widget? _buildVectorNodeWidget({
    required CanvasNode node,
    required double width,
    required double height,
    required double uScale,
    required pw.Font Function(String family, FontWeight weight, FontStyle style)
    resolveFont,
    required Map<String, Uint8List> imageBytesByAssetId,
  }) {
    final payload = node.payload;
    if (node.type == NodeType.text && payload is TextPayload) {
      final font = resolveFont(
        payload.fontFamily,
        payload.fontWeight,
        payload.fontStyle,
      );
      final align = switch (payload.textAlign) {
        TextAlign.center => pw.TextAlign.center,
        TextAlign.right || TextAlign.end => pw.TextAlign.right,
        TextAlign.justify => pw.TextAlign.justify,
        _ => pw.TextAlign.left,
      };
      return pw.Container(
        decoration: payload.backgroundColor != null
            ? pw.BoxDecoration(
                color: _toPdfColor(payload.backgroundColor!),
                borderRadius: pw.BorderRadius.circular(
                  payload.backgroundRadius * uScale,
                ),
              )
            : null,
        padding: payload.backgroundColor != null
            ? pw.EdgeInsets.all(payload.backgroundPadding * uScale)
            : pw.EdgeInsets.zero,
        child: pw.Text(
          _sanitizePdfText(payload.text),
          textAlign: align,
          style: pw.TextStyle(
            font: font,
            fontSize: (payload.fontSize * uScale * 0.75).clamp(6.0, 144.0),
            color: _toPdfColor(payload.color),
            lineSpacing: math.max(0.0, (payload.lineHeight - 1.0) * 6.0),
          ),
        ),
      );
    }

    if (node.type == NodeType.line || node.type == NodeType.arrow) {
      final strokeColor = payload is ShapePayload
          ? _toPdfColor(payload.stroke)
          : PdfColors.grey600;
      final strokeW = payload is ShapePayload
          ? math.max(0.5, payload.strokeWidth * uScale)
          : 1.5;
      final isArrow = node.type == NodeType.arrow;
      return pw.CustomPaint(
        size: PdfPoint(width, height),
        painter: (PdfGraphics canvas, PdfPoint size) {
          final midY = size.y * 0.5;
          canvas
            ..setStrokeColor(strokeColor)
            ..setLineWidth(strokeW)
            ..moveTo(0, midY)
            ..lineTo(size.x, midY)
            ..strokePath();
          if (isArrow) {
            final head = math.min(10.0, size.x * 0.25);
            canvas
              ..setFillColor(strokeColor)
              ..moveTo(size.x, midY)
              ..lineTo(size.x - head, midY + head * 0.5)
              ..lineTo(size.x - head, midY - head * 0.5)
              ..closePath()
              ..fillPath();
          }
        },
      );
    }

    if (payload is ShapePayload) {
      final fillAlpha = payload.fill.a * payload.fillOpacity;
      final hasFill = fillAlpha > 0.01;
      final hasStroke = payload.strokeWidth > 0 && payload.stroke.a > 0.01;
      final fillColor = _toPdfColor(
        payload.fill.withValues(alpha: fillAlpha.clamp(0.0, 1.0)),
      );
      final strokeColor = _toPdfColor(payload.stroke);
      final label = payload.label.trim();
      final labelWidget = label.isNotEmpty
          ? pw.Center(
              child: pw.Padding(
                padding: const pw.EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 4,
                ),
                child: pw.Text(
                  _sanitizePdfText(label),
                  textAlign: pw.TextAlign.center,
                  style: pw.TextStyle(
                    font: resolveFont(
                      payload.labelFontFamily,
                      FontWeight.w600,
                      FontStyle.normal,
                    ),
                    fontSize: (payload.labelFontSize * uScale * 0.75).clamp(
                      6.0,
                      72.0,
                    ),
                    color: _toPdfColor(payload.labelColor),
                  ),
                ),
              ),
            )
          : null;

      if (node.type == NodeType.ellipse) {
        return pw.Stack(
          children: [
            pw.CustomPaint(
              size: PdfPoint(width, height),
              painter: (PdfGraphics canvas, PdfPoint size) {
                canvas.drawEllipse(
                  size.x * 0.5,
                  size.y * 0.5,
                  size.x * 0.5,
                  size.y * 0.5,
                );
                if (hasFill && hasStroke) {
                  canvas
                    ..setFillColor(fillColor)
                    ..setStrokeColor(strokeColor)
                    ..setLineWidth(math.max(0.5, payload.strokeWidth * uScale))
                    ..fillAndStrokePath();
                } else if (hasFill) {
                  canvas
                    ..setFillColor(fillColor)
                    ..fillPath();
                } else if (hasStroke) {
                  canvas
                    ..setStrokeColor(strokeColor)
                    ..setLineWidth(math.max(0.5, payload.strokeWidth * uScale))
                    ..strokePath();
                }
              },
            ),
            if (labelWidget != null) pw.Positioned.fill(child: labelWidget),
          ],
        );
      }

      if (node.type == NodeType.diamond) {
        return pw.Stack(
          children: [
            pw.CustomPaint(
              size: PdfPoint(width, height),
              painter: (PdfGraphics canvas, PdfPoint size) {
                canvas
                  ..moveTo(size.x * 0.5, size.y)
                  ..lineTo(size.x, size.y * 0.5)
                  ..lineTo(size.x * 0.5, 0)
                  ..lineTo(0, size.y * 0.5)
                  ..closePath();
                if (hasFill && hasStroke) {
                  canvas
                    ..setFillColor(fillColor)
                    ..setStrokeColor(strokeColor)
                    ..setLineWidth(math.max(0.5, payload.strokeWidth * uScale))
                    ..fillAndStrokePath();
                } else if (hasFill) {
                  canvas
                    ..setFillColor(fillColor)
                    ..fillPath();
                } else if (hasStroke) {
                  canvas
                    ..setStrokeColor(strokeColor)
                    ..setLineWidth(math.max(0.5, payload.strokeWidth * uScale))
                    ..strokePath();
                }
              },
            ),
            if (labelWidget != null) pw.Positioned.fill(child: labelWidget),
          ],
        );
      }

      final clampedRadius = math.min(
        payload.cornerRadius * uScale,
        math.min(width, height) * 0.5,
      );
      return pw.Container(
        decoration: pw.BoxDecoration(
          color: hasFill ? fillColor : null,
          border: hasStroke
              ? pw.Border.all(
                  color: strokeColor,
                  width: math.max(0.5, payload.strokeWidth * uScale),
                )
              : null,
          borderRadius: clampedRadius > 0
              ? pw.BorderRadius.circular(clampedRadius)
              : null,
        ),
        child: labelWidget,
      );
    }

    if (payload is StickyNotePayload) {
      return pw.Container(
        padding: const pw.EdgeInsets.all(8),
        decoration: pw.BoxDecoration(
          color: _toPdfColor(payload.backgroundColor),
          borderRadius: pw.BorderRadius.circular(6),
        ),
        child: pw.Text(
          _sanitizePdfText(payload.text),
          style: pw.TextStyle(
            font: resolveFont(
              payload.fontFamily,
              FontWeight.w400,
              FontStyle.normal,
            ),
            fontSize: (payload.fontSize * uScale * 0.75).clamp(7.0, 48.0),
            color: _toPdfColor(payload.textColor),
          ),
        ),
      );
    }

    if (payload is TablePayload) {
      final cols = payload.columns.isNotEmpty
          ? payload.columns
          : const <String>['Column 1'];
      final borderColor = _toPdfColor(payload.borderColor);
      final headerBg = _toPdfColor(payload.headerBgColor);
      final headerInk = _toPdfColor(payload.headerTextColor);
      final rowBg = _toPdfColor(payload.backgroundColor);
      final zebraBg = _toPdfColor(payload.zebraColor);
      final bodyInk = payload.backgroundColor.computeLuminance() > 0.5
          ? PdfColors.grey900
          : PdfColors.white;
      final fontSize = (10.0 * uScale).clamp(7.0, 18.0);

      final tableRows = <pw.TableRow>[
        pw.TableRow(
          decoration: pw.BoxDecoration(color: headerBg),
          children: [
            for (final col in cols)
              pw.Padding(
                padding: const pw.EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 4,
                ),
                child: pw.Text(
                  _sanitizePdfText(col),
                  style: pw.TextStyle(
                    font: resolveFont(
                      'Inter',
                      FontWeight.w700,
                      FontStyle.normal,
                    ),
                    fontSize: fontSize,
                    color: headerInk,
                  ),
                ),
              ),
          ],
        ),
        for (var r = 0; r < payload.rows.length; r++)
          pw.TableRow(
            decoration: pw.BoxDecoration(color: r.isOdd ? zebraBg : rowBg),
            children: [
              for (var c = 0; c < cols.length; c++)
                pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 4,
                  ),
                  child: pw.Text(
                    _sanitizePdfText(
                      c < payload.rows[r].length ? payload.rows[r][c] : '',
                    ),
                    style: pw.TextStyle(
                      font: resolveFont(
                        'Inter',
                        FontWeight.w400,
                        FontStyle.normal,
                      ),
                      fontSize: fontSize,
                      color: bodyInk,
                    ),
                  ),
                ),
            ],
          ),
      ];

      return pw.Table(
        border: pw.TableBorder.all(
          color: borderColor,
          width: math.max(0.5, payload.borderWidth * uScale * 0.75),
        ),
        children: tableRows,
      );
    }

    if (payload is ChartPayload) {
      final firstValues = payload.series.isNotEmpty
          ? payload.series.first.values
          : const <double>[1, 2, 3];
      final maxVal = firstValues.fold<double>(
        1.0,
        (prev, v) => math.max(prev, v.abs()),
      );
      final seriesColor = payload.series.isNotEmpty
          ? _toPdfColor(payload.series.first.color)
          : PdfColors.blue500;
      return pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            _sanitizePdfText(payload.title),
            style: pw.TextStyle(
              font: resolveFont('Inter', FontWeight.w700, FontStyle.normal),
              fontSize: (12.0 * uScale).clamp(8.0, 20.0),
              color: PdfColors.grey800,
            ),
          ),
          pw.SizedBox(height: 4),
          pw.Expanded(
            child: pw.CustomPaint(
              size: PdfPoint(width, math.max(24.0, height - 24.0)),
              painter: (PdfGraphics canvas, PdfPoint size) {
                canvas
                  ..setStrokeColor(PdfColors.grey500)
                  ..setLineWidth(0.75)
                  ..moveTo(0, 0)
                  ..lineTo(size.x, 0)
                  ..moveTo(0, 0)
                  ..lineTo(0, size.y)
                  ..strokePath();
                if (firstValues.isEmpty) return;
                final slotW = size.x / firstValues.length;
                final barW = math.max(4.0, slotW * 0.6);
                canvas.setFillColor(seriesColor);
                for (var i = 0; i < firstValues.length; i++) {
                  final barH = (firstValues[i].abs() / maxVal) * size.y * 0.88;
                  canvas
                    ..drawRect(i * slotW + (slotW - barW) * 0.5, 0, barW, barH)
                    ..fillPath();
                }
              },
            ),
          ),
        ],
      );
    }

    if (payload is ImagePayload) {
      final bytes =
          (payload.assetId != null
              ? imageBytesByAssetId[payload.assetId!]
              : null) ??
          imageBytesByAssetId[node.id];
      if (bytes != null && bytes.isNotEmpty) {
        final fit = switch (payload.fit) {
          'contain' => pw.BoxFit.contain,
          'fill' => pw.BoxFit.fill,
          'fitWidth' => pw.BoxFit.fitWidth,
          'fitHeight' => pw.BoxFit.fitHeight,
          _ => pw.BoxFit.cover,
        };
        return pw.Image(pw.MemoryImage(bytes), fit: fit);
      }
      return pw.Container(
        decoration: pw.BoxDecoration(
          border: pw.Border.all(color: PdfColors.grey400, width: 0.75),
          color: PdfColors.grey200,
        ),
        child: payload.caption != null && payload.caption!.trim().isNotEmpty
            ? pw.Center(
                child: pw.Text(
                  _sanitizePdfText(payload.caption!),
                  style: pw.TextStyle(
                    font: resolveFont(
                      'Inter',
                      FontWeight.w400,
                      FontStyle.normal,
                    ),
                    fontSize: 9,
                    color: PdfColors.grey700,
                  ),
                ),
              )
            : null,
      );
    }

    return null;
  }

  static void _paintVectorCropMarks({
    required PdfGraphics canvas,
    required PdfPoint pageSize,
    required double trimLeft,
    required double trimBottom,
    required double trimWidth,
    required double trimHeight,
    required double bleedOffset,
  }) {
    final markLen = math.max(6.0, math.min(12.0, trimLeft - bleedOffset - 1.5));
    final trimRight = trimLeft + trimWidth;
    final trimTop = trimBottom + trimHeight;

    canvas
      ..setStrokeColor(PdfColors.black)
      ..setLineWidth(0.5);

    // Bottom-left corner
    canvas
      ..moveTo(trimLeft - bleedOffset - markLen, trimBottom)
      ..lineTo(trimLeft - bleedOffset, trimBottom)
      ..moveTo(trimLeft, trimBottom - bleedOffset - markLen)
      ..lineTo(trimLeft, trimBottom - bleedOffset);

    // Bottom-right corner
    canvas
      ..moveTo(trimRight + bleedOffset, trimBottom)
      ..lineTo(trimRight + bleedOffset + markLen, trimBottom)
      ..moveTo(trimRight, trimBottom - bleedOffset - markLen)
      ..lineTo(trimRight, trimBottom - bleedOffset);

    // Top-left corner
    canvas
      ..moveTo(trimLeft - bleedOffset - markLen, trimTop)
      ..lineTo(trimLeft - bleedOffset, trimTop)
      ..moveTo(trimLeft, trimTop + bleedOffset)
      ..lineTo(trimLeft, trimTop + bleedOffset + markLen);

    // Top-right corner
    canvas
      ..moveTo(trimRight + bleedOffset, trimTop)
      ..lineTo(trimRight + bleedOffset + markLen, trimTop)
      ..moveTo(trimRight, trimTop + bleedOffset)
      ..lineTo(trimRight, trimTop + bleedOffset + markLen);

    canvas.strokePath();
  }

  static PdfColor _toPdfColor(Color c) => PdfColor(c.r, c.g, c.b, c.a);

  static String _sanitizePdfText(String raw) {
    final normalized = raw
        .replaceAll('—', '-')
        .replaceAll('–', '-')
        .replaceAll('“', '"')
        .replaceAll('”', '"')
        .replaceAll('‘', "'")
        .replaceAll('’', "'")
        .replaceAll('•', '*')
        .replaceAll('×', 'x')
        .replaceAll('→', '->')
        .replaceAll('←', '<-')
        .replaceAll('…', '...');
    final out = StringBuffer();
    for (final code in normalized.runes) {
      if (code == 0x0A ||
          code == 0x0D ||
          code == 0x09 ||
          (code >= 0x20 && code <= 0xFF)) {
        out.writeCharCode(code);
      } else {
        out.write(' ');
      }
    }
    return out.toString();
  }

  /// Exports all ordered top-level slides on [allPageNodes] as an editable
  /// OpenXML PowerPoint (`.pptx`) deck including shapes, text, native tables,
  /// native charts, click-build timings, media, slide transitions, and speaker notes.
  static Future<Uint8List> exportDeckPptx({
    required List<CanvasNode> allPageNodes,
    required CanvasRenderTokens renderTokens,
    DesignTokenSet? designTokens,
    CanvasImageCache? imageCache,
    WorkspaceBrandKit? brandKit,
  }) => DeckPptxExporter.exportDeckPptx(
    allPageNodes: allPageNodes,
    renderTokens: renderTokens,
    designTokens: designTokens,
    imageCache: imageCache,
    brandKit: brandKit,
  );

  static String _sanitizeFileSegment(String raw) {
    final cleaned = raw
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    return cleaned.isEmpty ? 'slide' : cleaned;
  }
}
