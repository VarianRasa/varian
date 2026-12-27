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

  /// Exports all ordered top-level slides on [allPageNodes] as an editable
  /// OpenXML PowerPoint (`.pptx`) deck including shapes, text, media,
  /// slide transitions, and speaker notes.
  static Future<Uint8List> exportDeckPptx({
    required List<CanvasNode> allPageNodes,
    required CanvasRenderTokens renderTokens,
    DesignTokenSet? designTokens,
    CanvasImageCache? imageCache,
  }) => DeckPptxExporter.exportDeckPptx(
    allPageNodes: allPageNodes,
    renderTokens: renderTokens,
    designTokens: designTokens,
    imageCache: imageCache,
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
