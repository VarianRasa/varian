import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:archive/archive.dart';
import 'package:flutter/material.dart' hide Viewport;

import '../../domain/models/design_tokens.dart';
import '../../domain/models/node.dart';
import '../../domain/models/node_payload.dart';
import '../../domain/models/viewport.dart';
import '../canvas/domain/deck_template_composer.dart';
import '../canvas/presentation/painters/canvas_painter.dart';
import '../canvas/presentation/painters/grid_painter.dart';
import '../canvas/utils/canvas_image_cache.dart';
import 'deck_export_service.dart';

/// Builds a valid, editable OpenXML `.pptx` presentation package from
/// Canva & Decks slides (editable text boxes, AutoShapes, lines/arrows,
/// embedded media/chart raster fallback, slide transitions, and speaker notes).
class DeckPptxExporter {
  const DeckPptxExporter._();

  static const int _emuPerPx = 9525; // 914400 EMU/inch / 96 px/inch

  /// Exports all ordered top-level slides on [allPageNodes] as `.pptx` bytes.
  static Future<Uint8List> exportDeckPptx({
    required List<CanvasNode> allPageNodes,
    required CanvasRenderTokens renderTokens,
    DesignTokenSet? designTokens,
    CanvasImageCache? imageCache,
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
    final refW = math.max(120.0, slides.first.width);
    final refH = math.max(120.0, slides.first.height);
    final slideCx = (refW * _emuPerPx).round();
    final slideCy = (refH * _emuPerPx).round();

    final archive = Archive();
    void addTextFile(String path, String content) {
      final bytes = utf8.encode(content);
      archive.addFile(ArchiveFile(path, bytes.length, bytes));
    }

    void addBinaryFile(String path, Uint8List bytes) {
      archive.addFile(ArchiveFile(path, bytes.length, bytes));
    }

    final mediaFiles = <({String name, Uint8List bytes})>[];
    final slideHasNotes = <bool>[];
    var mediaCounter = 0;

    for (var sIdx = 0; sIdx < slides.length; sIdx++) {
      final slide = slides[sIdx];
      final slideNum = sIdx + 1;
      final fp = slide.payload as FramePayload;
      final notesText = fp.speakerNotes.trim();
      final hasNotes = notesText.isNotEmpty;
      slideHasNotes.add(hasNotes);

      final slideNodes =
          DeckExportService.nodesForSlide(
              slide,
              allPageNodes,
              topIds,
            ).where((n) => n.id != slide.id && n.visible).toList()
            ..sort((a, b) => a.zIndex.compareTo(b.zIndex));

      final scaleX = refW / math.max(1.0, slide.width);
      final scaleY = refH / math.max(1.0, slide.height);
      final uniformScale = math.min(scaleX, scaleY);

      final relEntries = <String>[
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideLayout" Target="../slideLayouts/slideLayout1.xml"/>',
      ];
      var nextRelId = 2;
      if (hasNotes) {
        relEntries.add(
          '<Relationship Id="rId$nextRelId" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/notesSlide" Target="../notesSlides/notesSlide$slideNum.xml"/>',
        );
        nextRelId++;
      }

      final shapeXml = StringBuffer();
      var spId = 2;
      for (final node in slideNodes) {
        final relX = (node.x - slide.x) * scaleX;
        final relY = (node.y - slide.y) * scaleY;
        final w = math.max(4.0, node.width * scaleX);
        final h = math.max(4.0, node.height * scaleY);
        final xEmu = (relX * _emuPerPx).round();
        final yEmu = (relY * _emuPerPx).round();
        final wEmu = math.max(1, (w * _emuPerPx).round());
        final hEmu = math.max(1, (h * _emuPerPx).round());
        final rotUnits = ((node.rotation * 180.0 / math.pi) * 60000).round();

        final payload = node.payload;
        if (node.type == NodeType.text && payload is TextPayload) {
          shapeXml.writeln(
            _buildTextBoxXml(
              id: spId++,
              name: node.name ?? 'Text',
              xEmu: xEmu,
              yEmu: yEmu,
              wEmu: wEmu,
              hEmu: hEmu,
              rotUnits: rotUnits,
              payload: payload,
              fontScale: uniformScale,
              opacity: node.opacity,
            ),
          );
        } else if (node.type == NodeType.line || node.type == NodeType.arrow) {
          final isArrow = node.type == NodeType.arrow;
          final Color strokeColor;
          final double strokeWidth;
          if (payload is ShapePayload) {
            strokeColor = payload.stroke;
            strokeWidth = payload.strokeWidth;
          } else {
            strokeColor = const Color(0xFF94A3B8);
            strokeWidth = 2.0;
          }
          shapeXml.writeln(
            _buildConnectorXml(
              id: spId++,
              name: node.name ?? (isArrow ? 'Arrow' : 'Line'),
              xEmu: xEmu,
              yEmu: yEmu,
              wEmu: wEmu,
              hEmu: hEmu,
              strokeColor: strokeColor,
              strokeWidthPx: strokeWidth * uniformScale,
              arrowEnd: isArrow,
            ),
          );
        } else if (payload is ShapePayload) {
          shapeXml.writeln(
            _buildShapeXml(
              id: spId++,
              name: node.name ?? 'Shape',
              type: node.type,
              xEmu: xEmu,
              yEmu: yEmu,
              wEmu: wEmu,
              hEmu: hEmu,
              rotUnits: rotUnits,
              payload: payload,
              fontScale: uniformScale,
              opacity: node.opacity,
            ),
          );
        } else if (payload is StickyNotePayload) {
          shapeXml.writeln(
            _buildStickyNoteXml(
              id: spId++,
              name: node.name ?? 'Sticky Note',
              xEmu: xEmu,
              yEmu: yEmu,
              wEmu: wEmu,
              hEmu: hEmu,
              rotUnits: rotUnits,
              payload: payload,
              fontScale: uniformScale,
              opacity: node.opacity,
            ),
          );
        } else if (node.type != NodeType.frame) {
          // Complex nodes (images, charts, cards, drawings, mermaid) rasterize cleanly as embedded PNGs.
          final png = await _rasterizeSingleNodeToPng(
            node: node,
            renderTokens: renderTokens,
            designTokens: designTokens,
            imageCache: imageCache,
          );
          if (png != null) {
            final mediaName = 'image${++mediaCounter}.png';
            mediaFiles.add((name: mediaName, bytes: png));
            final rId = 'rId${nextRelId++}';
            relEntries.add(
              '<Relationship Id="$rId" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="../media/$mediaName"/>',
            );
            shapeXml.writeln(
              _buildPictureXml(
                id: spId++,
                name: node.name ?? 'Media',
                rId: rId,
                xEmu: xEmu,
                yEmu: yEmu,
                wEmu: wEmu,
                hEmu: hEmu,
                rotUnits: rotUnits,
              ),
            );
          }
        }
      }

      final bgHex = _hexRgb(fp.background);
      final transitionXml = _transitionXmlFor(fp.deckTransition);

      addTextFile(
        'ppt/slides/slide$slideNum.xml',
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
            '<p:sld xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
            'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" '
            'xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main">'
            '<p:cSld name="${_esc(fp.name)}">'
            '<p:bg><p:bgPr><a:solidFill><a:srgbClr val="$bgHex"/></a:solidFill><a:effectLst/></p:bgPr></p:bg>'
            '<p:spTree>'
            '<p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr>'
            '<p:grpSpPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/><a:chOff x="0" y="0"/><a:chExt cx="0" cy="0"/></a:xfrm></p:grpSpPr>'
            '${shapeXml.toString()}'
            '</p:spTree>'
            '</p:cSld>'
            '<p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr>'
            '$transitionXml'
            '</p:sld>',
      );
      addTextFile(
        'ppt/slides/_rels/slide$slideNum.xml.rels',
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
            '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
            '${relEntries.join()}'
            '</Relationships>',
      );

      if (hasNotes) {
        addTextFile(
          'ppt/notesSlides/notesSlide$slideNum.xml',
          _buildNotesSlideXml(notesText),
        );
        addTextFile(
          'ppt/notesSlides/_rels/notesSlide$slideNum.xml.rels',
          '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
              '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
              '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/notesMaster" Target="../notesMasters/notesMaster1.xml"/>'
              '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slide" Target="../slides/slide$slideNum.xml"/>'
              '</Relationships>',
        );
      }
    }

    for (final media in mediaFiles) {
      addBinaryFile('ppt/media/${media.name}', media.bytes);
    }

    final hasAnyNotes = slideHasNotes.any((has) => has);
    addTextFile(
      '[Content_Types].xml',
      _buildContentTypesXml(
        slideCount: slides.length,
        slideHasNotes: slideHasNotes,
        hasPng: mediaFiles.isNotEmpty,
      ),
    );
    addTextFile(
      '_rels/.rels',
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
          '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
          '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="ppt/presentation.xml"/>'
          '</Relationships>',
    );
    addTextFile(
      'ppt/presentation.xml',
      _buildPresentationXml(slides.length, slideCx, slideCy),
    );
    addTextFile(
      'ppt/_rels/presentation.xml.rels',
      _buildPresentationRelsXml(slides.length, hasAnyNotes: hasAnyNotes),
    );
    addTextFile('ppt/theme/theme1.xml', _themeXml);
    addTextFile('ppt/slideMasters/slideMaster1.xml', _slideMasterXml);
    addTextFile(
      'ppt/slideMasters/_rels/slideMaster1.xml.rels',
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
          '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
          '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideLayout" Target="../slideLayouts/slideLayout1.xml"/>'
          '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/theme" Target="../theme/theme1.xml"/>'
          '</Relationships>',
    );
    addTextFile('ppt/slideLayouts/slideLayout1.xml', _slideLayoutXml);
    addTextFile(
      'ppt/slideLayouts/_rels/slideLayout1.xml.rels',
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
          '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
          '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideMaster" Target="../slideMasters/slideMaster1.xml"/>'
          '</Relationships>',
    );
    addTextFile(
      'ppt/presProps.xml',
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
          '<p:presProps xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
          'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" '
          'xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main"/>',
    );
    addTextFile(
      'ppt/viewProps.xml',
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
          '<p:viewProps xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
          'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" '
          'xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main"/>',
    );
    addTextFile(
      'ppt/tableStyles.xml',
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
          '<a:tblStyleLst xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" def="{5C22544A-7EE6-4342-B048-85BDC9FD1C3A}"/>',
    );

    if (hasAnyNotes) {
      addTextFile('ppt/notesMasters/notesMaster1.xml', _notesMasterXml);
      addTextFile(
        'ppt/notesMasters/_rels/notesMaster1.xml.rels',
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
            '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
            '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/theme" Target="../theme/theme1.xml"/>'
            '</Relationships>',
      );
    }

    final encoded = ZipEncoder().encode(archive);
    return Uint8List.fromList(encoded);
  }

  static Future<Uint8List?> _rasterizeSingleNodeToPng({
    required CanvasNode node,
    required CanvasRenderTokens renderTokens,
    DesignTokenSet? designTokens,
    CanvasImageCache? imageCache,
  }) async {
    try {
      final w = math.max(1, (node.width * 2.0).round().clamp(1, 2048));
      final h = math.max(1, (node.height * 2.0).round().clamp(1, 2048));
      final zoom = w / math.max(1.0, node.width);
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(
        recorder,
        Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
      );
      CanvasPainter(
        nodes: [node],
        edges: const [],
        viewport: Viewport(x: -node.x * zoom, y: -node.y * zoom, zoom: zoom),
        selectedNodeIds: const <String>{},
        renderTokens: renderTokens,
        designTokens: designTokens,
        renderEdges: false,
        renderNodes: true,
        renderForeground: false,
        showQuickCreateHandles: false,
        showEditorGuides: false,
        imageCache: imageCache,
      ).paint(canvas, Size(w.toDouble(), h.toDouble()));
      final picture = recorder.endRecording();
      final image = await picture.toImage(w, h);
      try {
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        return data?.buffer.asUint8List();
      } finally {
        image.dispose();
        picture.dispose();
      }
    } catch (_) {
      return null;
    }
  }

  static String _buildTextBoxXml({
    required int id,
    required String name,
    required int xEmu,
    required int yEmu,
    required int wEmu,
    required int hEmu,
    required int rotUnits,
    required TextPayload payload,
    required double fontScale,
    required double opacity,
  }) {
    final algn = switch (payload.textAlign) {
      TextAlign.center => 'ctr',
      TextAlign.right || TextAlign.end => 'r',
      _ => 'l',
    };
    final fontSizePt100 =
        ((payload.fontSize * fontScale * 0.75).clamp(8.0, 144.0) * 100).round();
    final isBold = payload.fontWeight.value >= 600 ? '1' : '0';
    final isItalic = payload.fontStyle == FontStyle.italic ? '1' : '0';
    final colorHex = _hexRgb(payload.color);
    final alphaVal = ((payload.color.a * opacity).clamp(0.0, 1.0) * 100000)
        .round();
    final lines = payload.text.split('\n');
    final paragraphs = lines
        .map(
          (line) =>
              '<a:p><a:pPr algn="$algn"/>'
              '<a:r><a:rPr lang="en-US" sz="$fontSizePt100" b="$isBold" i="$isItalic">'
              '<a:solidFill><a:srgbClr val="$colorHex"><a:alpha val="$alphaVal"/></a:srgbClr></a:solidFill>'
              '<a:latin typeface="${_esc(payload.fontFamily)}"/>'
              '</a:rPr><a:t>${_esc(line)}</a:t></a:r></a:p>',
        )
        .join();

    return '<p:sp>'
        '<p:nvSpPr><p:cNvPr id="$id" name="${_esc(name)}"/><p:cNvSpPr txBox="1"/><p:nvPr/></p:nvSpPr>'
        '<p:spPr>'
        '<a:xfrm rot="$rotUnits"><a:off x="$xEmu" y="$yEmu"/><a:ext cx="$wEmu" cy="$hEmu"/></a:xfrm>'
        '<a:prstGeom prst="rect"><a:avLst/></a:prstGeom>'
        '<a:noFill/>'
        '<a:ln><a:noFill/></a:ln>'
        '</p:spPr>'
        '<p:txBody><a:bodyPr wrap="square" lIns="0" tIns="0" rIns="0" bIns="0"/><a:lstStyle/>$paragraphs</p:txBody>'
        '</p:sp>';
  }

  static String _buildShapeXml({
    required int id,
    required String name,
    required NodeType type,
    required int xEmu,
    required int yEmu,
    required int wEmu,
    required int hEmu,
    required int rotUnits,
    required ShapePayload payload,
    required double fontScale,
    required double opacity,
  }) {
    final prst = switch (type) {
      NodeType.ellipse => 'ellipse',
      NodeType.diamond => 'diamond',
      NodeType.cylinder => 'can',
      NodeType.parallelogram => 'parallelogram',
      _ => payload.cornerRadius > 0 ? 'roundRect' : 'rect',
    };
    final fillAlpha =
        ((payload.fill.a * payload.fillOpacity * opacity).clamp(0.0, 1.0) *
                100000)
            .round();
    final fillXml = fillAlpha > 0
        ? '<a:solidFill><a:srgbClr val="${_hexRgb(payload.fill)}"><a:alpha val="$fillAlpha"/></a:srgbClr></a:solidFill>'
        : '<a:noFill/>';
    final strokeW = (payload.strokeWidth * fontScale * 12700).round();
    final lnXml = payload.strokeWidth > 0 && payload.stroke.a > 0
        ? '<a:ln w="$strokeW"><a:solidFill><a:srgbClr val="${_hexRgb(payload.stroke)}"/></a:solidFill></a:ln>'
        : '<a:ln><a:noFill/></a:ln>';

    final label = payload.label.trim();
    final labelSz =
        ((payload.labelFontSize * fontScale * 0.75).clamp(8.0, 72.0) * 100)
            .round();
    final txBody = label.isEmpty
        ? '<p:txBody><a:bodyPr anchor="ctr"/><a:lstStyle/><a:p><a:endParaRPr lang="en-US"/></a:p></p:txBody>'
        : '<p:txBody><a:bodyPr anchor="ctr" lIns="68580" tIns="45720" rIns="68580" bIns="45720"/><a:lstStyle/>'
              '${label.split('\n').map((line) => '<a:p><a:pPr algn="ctr"/><a:r><a:rPr lang="en-US" sz="$labelSz"><a:solidFill><a:srgbClr val="${_hexRgb(payload.labelColor)}"/></a:solidFill><a:latin typeface="${_esc(payload.labelFontFamily)}"/></a:rPr><a:t>${_esc(line)}</a:t></a:r></a:p>').join()}'
              '</p:txBody>';

    return '<p:sp>'
        '<p:nvSpPr><p:cNvPr id="$id" name="${_esc(name)}"/><p:cNvSpPr/><p:nvPr/></p:nvSpPr>'
        '<p:spPr>'
        '<a:xfrm rot="$rotUnits"><a:off x="$xEmu" y="$yEmu"/><a:ext cx="$wEmu" cy="$hEmu"/></a:xfrm>'
        '<a:prstGeom prst="$prst"><a:avLst/></a:prstGeom>'
        '$fillXml$lnXml'
        '</p:spPr>'
        '$txBody'
        '</p:sp>';
  }

  static String _buildStickyNoteXml({
    required int id,
    required String name,
    required int xEmu,
    required int yEmu,
    required int wEmu,
    required int hEmu,
    required int rotUnits,
    required StickyNotePayload payload,
    required double fontScale,
    required double opacity,
  }) {
    final fillAlpha =
        ((payload.backgroundColor.a * opacity).clamp(0.0, 1.0) * 100000)
            .round();
    final fontSizePt100 =
        ((payload.fontSize * fontScale * 0.75).clamp(8.0, 48.0) * 100).round();
    final paragraphs = payload.text
        .split('\n')
        .map(
          (line) =>
              '<a:p><a:r><a:rPr lang="en-US" sz="$fontSizePt100"><a:solidFill><a:srgbClr val="${_hexRgb(payload.textColor)}"/></a:solidFill></a:rPr><a:t>${_esc(line)}</a:t></a:r></a:p>',
        )
        .join();
    return '<p:sp>'
        '<p:nvSpPr><p:cNvPr id="$id" name="${_esc(name)}"/><p:cNvSpPr/><p:nvPr/></p:nvSpPr>'
        '<p:spPr>'
        '<a:xfrm rot="$rotUnits"><a:off x="$xEmu" y="$yEmu"/><a:ext cx="$wEmu" cy="$hEmu"/></a:xfrm>'
        '<a:prstGeom prst="roundRect"><a:avLst/></a:prstGeom>'
        '<a:solidFill><a:srgbClr val="${_hexRgb(payload.backgroundColor)}"><a:alpha val="$fillAlpha"/></a:srgbClr></a:solidFill>'
        '<a:ln><a:noFill/></a:ln>'
        '</p:spPr>'
        '<p:txBody><a:bodyPr wrap="square" lIns="91440" tIns="91440" rIns="91440" bIns="91440"/><a:lstStyle/>$paragraphs</p:txBody>'
        '</p:sp>';
  }

  static String _buildConnectorXml({
    required int id,
    required String name,
    required int xEmu,
    required int yEmu,
    required int wEmu,
    required int hEmu,
    required Color strokeColor,
    required double strokeWidthPx,
    required bool arrowEnd,
  }) {
    final w = math.max(12700, (strokeWidthPx * 12700).round());
    final tailEnd = arrowEnd ? '<a:tailEnd type="triangle"/>' : '';
    return '<p:cxnSp>'
        '<p:nvCxnSpPr><p:cNvPr id="$id" name="${_esc(name)}"/><p:cNvCxnSpPr/><p:nvPr/></p:nvCxnSpPr>'
        '<p:spPr>'
        '<a:xfrm><a:off x="$xEmu" y="$yEmu"/><a:ext cx="$wEmu" cy="$hEmu"/></a:xfrm>'
        '<a:prstGeom prst="straightConnector1"><a:avLst/></a:prstGeom>'
        '<a:ln w="$w"><a:solidFill><a:srgbClr val="${_hexRgb(strokeColor)}"/></a:solidFill>$tailEnd</a:ln>'
        '</p:spPr>'
        '</p:cxnSp>';
  }

  static String _buildPictureXml({
    required int id,
    required String name,
    required String rId,
    required int xEmu,
    required int yEmu,
    required int wEmu,
    required int hEmu,
    required int rotUnits,
  }) {
    return '<p:pic>'
        '<p:nvPicPr><p:cNvPr id="$id" name="${_esc(name)}"/><p:cNvPicPr><a:picLocks noChangeAspect="1"/></p:cNvPicPr><p:nvPr/></p:nvPicPr>'
        '<p:blipFill><a:blip r:embed="$rId"/><a:stretch><a:fillRect/></a:stretch></p:blipFill>'
        '<p:spPr>'
        '<a:xfrm rot="$rotUnits"><a:off x="$xEmu" y="$yEmu"/><a:ext cx="$wEmu" cy="$hEmu"/></a:xfrm>'
        '<a:prstGeom prst="rect"><a:avLst/></a:prstGeom>'
        '</p:spPr>'
        '</p:pic>';
  }

  static String _transitionXmlFor(DeckSlideTransition transition) =>
      switch (transition) {
        DeckSlideTransition.none => '',
        DeckSlideTransition.fade =>
          '<p:transition spd="med"><p:fade/></p:transition>',
        DeckSlideTransition.slide =>
          '<p:transition spd="med"><p:push dir="l"/></p:transition>',
        DeckSlideTransition.zoom =>
          '<p:transition spd="med"><p:zoom dir="in"/></p:transition>',
      };

  static String _buildNotesSlideXml(String notes) {
    final paragraphs = notes
        .split('\n')
        .map(
          (line) =>
              '<a:p><a:r><a:rPr lang="en-US"/><a:t>${_esc(line)}</a:t></a:r></a:p>',
        )
        .join();
    return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<p:notes xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
        'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" '
        'xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main">'
        '<p:cSld><p:spTree>'
        '<p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr>'
        '<p:grpSpPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/><a:chOff x="0" y="0"/><a:chExt cx="0" cy="0"/></a:xfrm></p:grpSpPr>'
        '<p:sp>'
        '<p:nvSpPr><p:cNvPr id="2" name="Notes Placeholder 1"/><p:cNvSpPr><a:spLocks noGrp="1"/></p:cNvSpPr><p:nvPr><p:ph type="body" idx="1"/></p:nvPr></p:nvSpPr>'
        '<p:spPr/>'
        '<p:txBody><a:bodyPr/><a:lstStyle/>$paragraphs</p:txBody>'
        '</p:sp>'
        '</p:spTree></p:cSld>'
        '</p:notes>';
  }

  static String _buildContentTypesXml({
    required int slideCount,
    required List<bool> slideHasNotes,
    required bool hasPng,
  }) {
    final buf = StringBuffer()
      ..write('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>')
      ..write(
        '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">',
      )
      ..write(
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>',
      )
      ..write('<Default Extension="xml" ContentType="application/xml"/>');
    if (hasPng) {
      buf.write('<Default Extension="png" ContentType="image/png"/>');
    }
    buf.write(
      '<Override PartName="/ppt/presentation.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.presentation.main+xml"/>',
    );
    buf.write(
      '<Override PartName="/ppt/slideMasters/slideMaster1.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slideMaster+xml"/>',
    );
    buf.write(
      '<Override PartName="/ppt/slideLayouts/slideLayout1.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slideLayout+xml"/>',
    );
    buf.write(
      '<Override PartName="/ppt/theme/theme1.xml" ContentType="application/vnd.openxmlformats-officedocument.theme+xml"/>',
    );
    buf.write(
      '<Override PartName="/ppt/presProps.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.presProps+xml"/>',
    );
    buf.write(
      '<Override PartName="/ppt/viewProps.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.viewProps+xml"/>',
    );
    buf.write(
      '<Override PartName="/ppt/tableStyles.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.tableStyles+xml"/>',
    );
    for (var i = 0; i < slideCount; i++) {
      final n = i + 1;
      buf.write(
        '<Override PartName="/ppt/slides/slide$n.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slide+xml"/>',
      );
      if (slideHasNotes[i]) {
        buf.write(
          '<Override PartName="/ppt/notesSlides/notesSlide$n.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.notesSlide+xml"/>',
        );
      }
    }
    if (slideHasNotes.any((e) => e)) {
      buf.write(
        '<Override PartName="/ppt/notesMasters/notesMaster1.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.notesMaster+xml"/>',
      );
    }
    buf.write('</Types>');
    return buf.toString();
  }

  static String _buildPresentationXml(
    int slideCount,
    int slideCx,
    int slideCy,
  ) {
    final sldIds = StringBuffer();
    for (var i = 0; i < slideCount; i++) {
      final sldId = 256 + i;
      final rId = 'rId${i + 2}';
      sldIds.write('<p:sldId id="$sldId" r:id="$rId"/>');
    }
    return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<p:presentation xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
        'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" '
        'xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main">'
        '<p:sldMasterIdLst><p:sldMasterId id="2147483648" r:id="rId1"/></p:sldMasterIdLst>'
        '<p:sldIdLst>${sldIds.toString()}</p:sldIdLst>'
        '<p:sldSz cx="$slideCx" cy="$slideCy" type="custom"/>'
        '<p:notesSz cx="6858000" cy="9144000"/>'
        '</p:presentation>';
  }

  static String _buildPresentationRelsXml(
    int slideCount, {
    required bool hasAnyNotes,
  }) {
    final buf = StringBuffer()
      ..write('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>')
      ..write(
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">',
      )
      ..write(
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideMaster" Target="slideMasters/slideMaster1.xml"/>',
      );
    var nextId = 2;
    for (var i = 1; i <= slideCount; i++) {
      buf.write(
        '<Relationship Id="rId${nextId++}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slide" Target="slides/slide$i.xml"/>',
      );
    }
    buf.write(
      '<Relationship Id="rId${nextId++}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/presProps" Target="presProps.xml"/>',
    );
    buf.write(
      '<Relationship Id="rId${nextId++}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/viewProps" Target="viewProps.xml"/>',
    );
    buf.write(
      '<Relationship Id="rId${nextId++}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/theme" Target="theme/theme1.xml"/>',
    );
    buf.write(
      '<Relationship Id="rId${nextId++}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/tableStyles" Target="tableStyles.xml"/>',
    );
    if (hasAnyNotes) {
      buf.write(
        '<Relationship Id="rId${nextId++}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/notesMaster" Target="notesMasters/notesMaster1.xml"/>',
      );
    }
    buf.write('</Relationships>');
    return buf.toString();
  }

  static String _hexRgb(Color c) {
    final argb = c.toARGB32() & 0xFFFFFF;
    return argb.toRadixString(16).padLeft(6, '0').toUpperCase();
  }

  static String _esc(String raw) => raw
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&apos;');

  static const String _slideMasterXml =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<p:sldMaster xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
      'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" '
      'xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main">'
      '<p:cSld><p:bg><p:bgRef idx="1001"><a:schemeClr val="bg1"/></p:bgRef></p:bg>'
      '<p:spTree><p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr>'
      '<p:grpSpPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/><a:chOff x="0" y="0"/><a:chExt cx="0" cy="0"/></a:xfrm></p:grpSpPr>'
      '</p:spTree></p:cSld>'
      '<p:clrMap bg1="lt1" tx1="dk1" bg2="lt2" tx2="dk2" accent1="accent1" accent2="accent2" accent3="accent3" accent4="accent4" accent5="accent5" accent6="accent6" hlink="hlink" folHlink="folHlink"/>'
      '<p:sldLayoutIdLst><p:sldLayoutId id="2147483649" r:id="rId1"/></p:sldLayoutIdLst>'
      '</p:sldMaster>';

  static const String _slideLayoutXml =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<p:sldLayout xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
      'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" '
      'xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main" type="blank" preserve="1">'
      '<p:cSld name="Blank"><p:spTree><p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr>'
      '<p:grpSpPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/><a:chOff x="0" y="0"/><a:chExt cx="0" cy="0"/></a:xfrm></p:grpSpPr>'
      '</p:spTree></p:cSld><p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr>'
      '</p:sldLayout>';

  static const String _notesMasterXml =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<p:notesMaster xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
      'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" '
      'xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main">'
      '<p:cSld><p:spTree><p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr>'
      '<p:grpSpPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/><a:chOff x="0" y="0"/><a:chExt cx="0" cy="0"/></a:xfrm></p:grpSpPr>'
      '</p:spTree></p:cSld>'
      '<p:clrMap bg1="lt1" tx1="dk1" bg2="lt2" tx2="dk2" accent1="accent1" accent2="accent2" accent3="accent3" accent4="accent4" accent5="accent5" accent6="accent6" hlink="hlink" folHlink="folHlink"/>'
      '</p:notesMaster>';

  static const String _themeXml =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<a:theme xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" name="Varian Theme">'
      '<a:themeElements>'
      '<a:clrScheme name="Varian">'
      '<a:dk1><a:srgbClr val="0F172A"/></a:dk1>'
      '<a:lt1><a:srgbClr val="FFFFFF"/></a:lt1>'
      '<a:dk2><a:srgbClr val="1E293B"/></a:dk2>'
      '<a:lt2><a:srgbClr val="F1F5F9"/></a:lt2>'
      '<a:accent1><a:srgbClr val="38BDF8"/></a:accent1>'
      '<a:accent2><a:srgbClr val="2563EB"/></a:accent2>'
      '<a:accent3><a:srgbClr val="10B981"/></a:accent3>'
      '<a:accent4><a:srgbClr val="F59E0B"/></a:accent4>'
      '<a:accent5><a:srgbClr val="EF4444"/></a:accent5>'
      '<a:accent6><a:srgbClr val="8B5CF6"/></a:accent6>'
      '<a:hlink><a:srgbClr val="2563EB"/></a:hlink>'
      '<a:folHlink><a:srgbClr val="7C3AED"/></a:folHlink>'
      '</a:clrScheme>'
      '<a:fontScheme name="Varian"><a:majorFont><a:latin typeface="Inter"/></a:majorFont><a:minorFont><a:latin typeface="Inter"/></a:minorFont></a:fontScheme>'
      '<a:fmtScheme name="Varian"><a:fillStyleLst><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:fillStyleLst><a:lnStyleLst><a:ln w="9525"><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:ln></a:lnStyleLst><a:effectStyleLst><a:effectStyle><a:effectLst/></a:effectStyle></a:effectStyleLst><a:bgFillStyleLst><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:bgFillStyleLst></a:fmtScheme>'
      '</a:themeElements></a:theme>';
}
