import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import 'package:xml/xml.dart';

import '../../domain/models/document_asset.dart';
import '../../domain/models/document_package_archive.dart';
import '../../domain/models/node.dart';
import '../../domain/models/node_payload.dart';
import 'bounded_zip.dart';
import 'import_loss_report.dart';
import 'ppt_legacy_importer.dart';

class PptxEditableImportResult {
  final List<CanvasNode> nodes;
  final DocumentAssetManifest assets;
  final ImportLossReport lossReport;
  final Map<String, Uint8List> transientAssetBytes;

  const PptxEditableImportResult({
    required this.nodes,
    this.assets = const DocumentAssetManifest(),
    required this.lossReport,
    this.transientAssetBytes = const {},
  });
}

class PptxEditableImporter {
  static const double _emuPerInch = 914400.0;
  static const double _pixelsPerInch = 96.0;
  static const double _defaultSlideWidth = 1280.0;
  static const double _defaultSlideHeight = 720.0;

  static const int _maxSlides = 256;

  static PptxEditableImportResult? tryImport(Uint8List bytes) {
    if (PptLegacyImporter.looksLikeLegacyOle2(bytes)) {
      return PptLegacyImporter.tryImport(bytes);
    }
    try {
      final archive = BoundedZip.decode(bytes);
      final entries = <String, ArchiveFile>{
        for (final file in archive)
          if (file.isFile && _isSafeEntry(file.name)) file.name: file,
      };
      final slideNames =
          entries.keys
              .where(
                (name) => RegExp(r'^ppt/slides/slide\d+\.xml$').hasMatch(name),
              )
              .toList()
            ..sort(_slideNameCompare);
      if (slideNames.isEmpty || slideNames.length > _maxSlides) return null;

      final presentation = _parseDocument(entries['ppt/presentation.xml']);
      final slideSize = _slideSize(presentation);
      final themeColors = _parseThemeColors(entries);
      final nodes = <CanvasNode>[];
      var assets = const DocumentAssetManifest();
      final imageAssetIds = <String, String>{};
      final transientAssetBytes = <String, Uint8List>{};
      final lossy = <String>[
        'PPTX slide geometry, backgrounds, speaker notes, tables, charts, click builds, and text are mapped to editable canvas nodes.',
        'Complex master layouts and custom animation curves may be simplified.',
      ];
      final unsupported = <String>[];

      for (var index = 0; index < slideNames.length; index++) {
        final slideName = slideNames[index];
        final document = _parseDocument(entries[slideName]);
        if (document == null) continue;

        final relationships = _relationships(entries, slideName);
        final bgColor = _slideBackgroundColor(document, themeColors);
        final deckTransition = _slideTransition(document);
        final speakerNotes = _slideSpeakerNotes(relationships, entries);
        final buildStepsBySpId = _parseTimingBuildSteps(document);

        final frameId = const Uuid().v4();
        final frameX = 80.0 + (index % 2) * (slideSize.width + 80.0);
        final frameY = 80.0 + (index ~/ 2) * (slideSize.height + 80.0);
        nodes.add(
          CanvasNode(
            id: frameId,
            type: NodeType.frame,
            x: frameX,
            y: frameY,
            width: slideSize.width,
            height: slideSize.height,
            name: 'Slide ${index + 1}',
            payload: FramePayload(
              name: 'Slide ${index + 1}',
              background: bgColor ?? const Color(0xFFFFFFFF),
              isLandscape: slideSize.width >= slideSize.height,
              speakerNotes: speakerNotes,
              deckTransition: deckTransition,
            ),
          ),
        );

        _recordUnsupportedContent(document, unsupported);
        final shapes = document.descendants.whereType<XmlElement>().where(
          (element) => element.name.local == 'sp',
        );
        for (final shape in shapes) {
          final node = _shapeNode(
            shape,
            frameId: frameId,
            frameX: frameX,
            frameY: frameY,
            slideWidth: slideSize.width,
            slideHeight: slideSize.height,
            slideBackground: bgColor ?? const Color(0xFFFFFFFF),
            themeColors: themeColors,
            buildStepsBySpId: buildStepsBySpId,
            unsupported: unsupported,
          );
          if (node != null) nodes.add(node);
        }

        final connectors = document.descendants.whereType<XmlElement>().where(
          (element) => element.name.local == 'cxnSp',
        );
        for (final connector in connectors) {
          final connNode = _connectorNode(
            connector,
            frameId: frameId,
            frameX: frameX,
            frameY: frameY,
            slideWidth: slideSize.width,
            slideHeight: slideSize.height,
            themeColors: themeColors,
            buildStepsBySpId: buildStepsBySpId,
          );
          if (connNode != null) nodes.add(connNode);
        }

        final graphicFrames = document.descendants
            .whereType<XmlElement>()
            .where((element) => element.name.local == 'graphicFrame');
        for (final graphicFrame in graphicFrames) {
          final gfNode = _graphicFrameNode(
            graphicFrame,
            frameId: frameId,
            frameX: frameX,
            frameY: frameY,
            slideWidth: slideSize.width,
            slideHeight: slideSize.height,
            relationships: relationships,
            entries: entries,
            themeColors: themeColors,
            buildStepsBySpId: buildStepsBySpId,
            unsupported: unsupported,
          );
          if (gfNode != null) nodes.add(gfNode);
        }

        final pictures = document.descendants.whereType<XmlElement>().where(
          (element) => element.name.local == 'pic',
        );
        for (var imageIndex = 0; imageIndex < pictures.length; imageIndex++) {
          final pictureEl = pictures.elementAt(imageIndex);
          final placement = _imagePlacement(
            pictureEl,
            relationships,
            entries,
            unsupported,
          );
          if (placement == null) continue;
          final spId = _descendant(pictureEl, 'cNvPr')?.getAttribute('id');
          final buildStep = spId != null ? (buildStepsBySpId[spId] ?? 0) : 0;
          final assetId = imageAssetIds.putIfAbsent(placement.targetPath, () {
            final now = DateTime.now().toUtc();
            final asset = DocumentAsset(
              id: const Uuid().v4(),
              kind: DocumentAssetKind.image,
              storage: DocumentAssetStorage.embedded,
              name: placement.name,
              mimeType: placement.mimeType,
              sizeBytes: placement.bytes.length,
              checksum: DocumentPackageArchiveChecksum.sha256(placement.bytes),
              createdAt: now,
              updatedAt: now,
              metadata: {
                'source': 'pptx-media',
                'targetPath': placement.targetPath,
                'width': placement.pixelWidth,
                'height': placement.pixelHeight,
              },
            );
            assets = assets.upsert(asset);
            transientAssetBytes[asset.id] = placement.bytes;
            return asset.id;
          });
          nodes.add(
            CanvasNode(
              id: const Uuid().v4(),
              type: NodeType.image,
              x: frameX + placement.x,
              y: frameY + placement.y,
              width: placement.width,
              height: placement.height,
              rotation: placement.rotation,
              parentId: frameId,
              deckBuildStep: buildStep,
              name: 'Slide ${index + 1} image ${imageIndex + 1}',
              payload: ImagePayload(
                assetId: assetId,
                fit: 'contain',
                caption: placement.name,
              ),
            ),
          );
        }
      }

      if (nodes.isEmpty) return null;
      return PptxEditableImportResult(
        nodes: nodes,
        assets: assets,
        transientAssetBytes: transientAssetBytes,
        lossReport: ImportLossReport(
          format: ImportSourceFormat.pptx,
          preserved: [
            'Slide count and slide order',
            'Slide backgrounds, theme colors, speaker notes, and transitions',
            'Editable text boxes, shapes, connectors, tables, and charts',
            'Click-build reveal steps',
            'Embedded raster image assets',
          ],
          lossy: lossy,
          unsupported: _unique(unsupported),
        ),
      );
    } catch (_) {
      return null;
    }
  }

  static CanvasNode? _shapeNode(
    XmlElement shape, {
    required String frameId,
    required double frameX,
    required double frameY,
    required double slideWidth,
    required double slideHeight,
    required Color slideBackground,
    required Map<String, Color> themeColors,
    required Map<String, int> buildStepsBySpId,
    required List<String> unsupported,
  }) {
    final spPr = _descendant(shape, 'spPr');
    final transform = _descendant(spPr ?? shape, 'xfrm');
    final offset = _descendant(transform, 'off');
    final extent = _descendant(transform, 'ext');
    final x = _emuToPixels(_number(offset?.getAttribute('x')) ?? 0);
    final y = _emuToPixels(_number(offset?.getAttribute('y')) ?? 0);
    final width = _safeDimension(
      _emuToPixels(_number(extent?.getAttribute('cx')) ?? 0),
      fallback: 180,
      max: slideWidth,
    );
    final height = _safeDimension(
      _emuToPixels(_number(extent?.getAttribute('cy')) ?? 0),
      fallback: 90,
      max: slideHeight,
    );
    final geometry = _descendant(
      spPr ?? shape,
      'prstGeom',
    )?.getAttribute('prst');
    final label = _shapeText(shape);
    final cNvPr = _descendant(shape, 'cNvPr');
    final name = cNvPr?.getAttribute('name');
    final spId = cNvPr?.getAttribute('id');
    final buildStep = spId != null ? (buildStepsBySpId[spId] ?? 0) : 0;
    final rotation = _rotationRadians(
      _number(_attributeByLocalName(transform, 'rot')) ?? 0,
    );

    if (geometry == 'line' || geometry == 'straightConnector1') {
      final lineEl = _descendant(spPr ?? shape, 'ln');
      final stroke =
          _colorFromElement(
            _descendant(lineEl, 'solidFill'),
            themeColors: themeColors,
          ) ??
          const Color(0xFF94A3B8);
      final tailEnd = _descendant(lineEl, 'tailEnd');
      final isArrow = tailEnd != null && tailEnd.getAttribute('type') != 'none';
      return CanvasNode(
        id: const Uuid().v4(),
        type: isArrow ? NodeType.arrow : NodeType.line,
        x: frameX + x,
        y: frameY + y,
        width: width,
        height: height,
        rotation: rotation,
        parentId: frameId,
        deckBuildStep: buildStep,
        name: name,
        payload: ShapePayload(
          stroke: stroke,
          strokeWidth: _strokeWidth(lineEl),
        ),
      );
    }

    final cNvSpPr = _descendant(shape, 'cNvSpPr');
    final isDeclaredTextBox = cNvSpPr?.getAttribute('txBox') == '1';
    final hasExplicitNoFill =
        spPr != null && _directChild(spPr, 'noFill') != null;
    final hasDirectShapeFill =
        spPr != null && _directChild(spPr, 'solidFill') != null;

    if ((isDeclaredTextBox || (hasExplicitNoFill && !hasDirectShapeFill)) &&
        label.isNotEmpty) {
      final defaultInk = slideBackground.computeLuminance() < 0.35
          ? const Color(0xFFF8FAFC)
          : const Color(0xFF0F172A);
      final textStyle = _shapeTextStyle(
        shape,
        fallbackColor: defaultInk,
        themeColors: themeColors,
      );
      return CanvasNode(
        id: const Uuid().v4(),
        type: NodeType.text,
        x: frameX + x,
        y: frameY + y,
        width: width,
        height: height,
        rotation: rotation,
        parentId: frameId,
        deckBuildStep: buildStep,
        name: name ?? 'Text',
        payload: TextPayload(
          text: label,
          fontFamily: textStyle.fontFamily ?? 'Inter',
          fontSize: textStyle.fontSize,
          fontWeight: textStyle.bold ? FontWeight.w700 : FontWeight.w400,
          fontStyle: textStyle.italic ? FontStyle.italic : FontStyle.normal,
          color: textStyle.color,
          textAlign: textStyle.textAlign,
        ),
      );
    }

    final type = _nodeTypeForGeometry(geometry, unsupported);
    final fillEl = spPr == null
        ? _descendant(shape, 'solidFill')
        : _directChild(spPr, 'solidFill');
    final fill = hasExplicitNoFill
        ? Colors.transparent
        : (_colorFromElement(fillEl, themeColors: themeColors) ??
              const Color(0xFF2563EB));
    final fillOpacity = hasExplicitNoFill
        ? 0.0
        : (_opacityFromElement(fillEl) ?? 1.0);
    final lineEl = _descendant(spPr ?? shape, 'ln');
    final lineHasNoFill =
        lineEl != null && _directChild(lineEl, 'noFill') != null;
    final stroke = lineHasNoFill
        ? Colors.transparent
        : (_colorFromElement(
                _descendant(lineEl, 'solidFill'),
                themeColors: themeColors,
              ) ??
              const Color(0xFF60A5FA));
    final textStyle = _shapeTextStyle(
      shape,
      fallbackColor: Colors.white,
      themeColors: themeColors,
    );

    return CanvasNode(
      id: const Uuid().v4(),
      type: type,
      x: frameX + x,
      y: frameY + y,
      width: width,
      height: height,
      rotation: rotation,
      parentId: frameId,
      deckBuildStep: buildStep,
      name: name,
      payload: ShapePayload(
        fill: fill,
        fillOpacity: fillOpacity,
        stroke: stroke,
        strokeWidth: lineHasNoFill ? 0.0 : _strokeWidth(lineEl),
        label: label,
        labelColor: textStyle.color,
        labelFontSize: textStyle.fontSize,
        labelFontFamily: textStyle.fontFamily ?? 'Inter',
        cornerRadius: geometry == 'roundRect' ? 12.0 : 4.0,
      ),
    );
  }

  static CanvasNode? _connectorNode(
    XmlElement connector, {
    required String frameId,
    required double frameX,
    required double frameY,
    required double slideWidth,
    required double slideHeight,
    required Map<String, Color> themeColors,
    required Map<String, int> buildStepsBySpId,
  }) {
    final spPr = _descendant(connector, 'spPr');
    final transform = _descendant(spPr ?? connector, 'xfrm');
    final offset = _descendant(transform, 'off');
    final extent = _descendant(transform, 'ext');
    final x = _emuToPixels(_number(offset?.getAttribute('x')) ?? 0);
    final y = _emuToPixels(_number(offset?.getAttribute('y')) ?? 0);
    final width = _safeDimension(
      _emuToPixels(_number(extent?.getAttribute('cx')) ?? 0),
      fallback: 120,
      max: slideWidth,
    );
    final height = math.max(
      4.0,
      math.min(
        slideHeight,
        _emuToPixels(_number(extent?.getAttribute('cy')) ?? 0),
      ),
    );
    final lineEl = _descendant(spPr ?? connector, 'ln');
    final stroke =
        _colorFromElement(
          _descendant(lineEl, 'solidFill'),
          themeColors: themeColors,
        ) ??
        const Color(0xFF94A3B8);
    final tailEnd = _descendant(lineEl, 'tailEnd');
    final isArrow = tailEnd != null && tailEnd.getAttribute('type') != 'none';
    final cNvPr = _descendant(connector, 'cNvPr');
    final spId = cNvPr?.getAttribute('id');
    final buildStep = spId != null ? (buildStepsBySpId[spId] ?? 0) : 0;
    return CanvasNode(
      id: const Uuid().v4(),
      type: isArrow ? NodeType.arrow : NodeType.line,
      x: frameX + x,
      y: frameY + y,
      width: width,
      height: height,
      rotation: _rotationRadians(
        _number(_attributeByLocalName(transform, 'rot')) ?? 0,
      ),
      parentId: frameId,
      deckBuildStep: buildStep,
      name: cNvPr?.getAttribute('name'),
      payload: ShapePayload(stroke: stroke, strokeWidth: _strokeWidth(lineEl)),
    );
  }

  static CanvasNode? _graphicFrameNode(
    XmlElement graphicFrame, {
    required String frameId,
    required double frameX,
    required double frameY,
    required double slideWidth,
    required double slideHeight,
    required Map<String, String> relationships,
    required Map<String, ArchiveFile> entries,
    required Map<String, Color> themeColors,
    required Map<String, int> buildStepsBySpId,
    required List<String> unsupported,
  }) {
    final transform = _descendant(graphicFrame, 'xfrm');
    final offset = _descendant(transform, 'off');
    final extent = _descendant(transform, 'ext');
    final x = _emuToPixels(_number(offset?.getAttribute('x')) ?? 0);
    final y = _emuToPixels(_number(offset?.getAttribute('y')) ?? 0);
    final width = _safeDimension(
      _emuToPixels(_number(extent?.getAttribute('cx')) ?? 0),
      fallback: 360,
      max: slideWidth,
    );
    final height = _safeDimension(
      _emuToPixels(_number(extent?.getAttribute('cy')) ?? 0),
      fallback: 220,
      max: slideHeight,
    );
    final cNvPr = _descendant(graphicFrame, 'cNvPr');
    final name = cNvPr?.getAttribute('name');
    final spId = cNvPr?.getAttribute('id');
    final buildStep = spId != null ? (buildStepsBySpId[spId] ?? 0) : 0;

    final tblEl = _descendant(graphicFrame, 'tbl');
    if (tblEl != null) {
      return _parseTableNode(
        tblEl,
        frameId: frameId,
        x: frameX + x,
        y: frameY + y,
        width: width,
        height: height,
        name: name ?? 'Table',
        deckBuildStep: buildStep,
        themeColors: themeColors,
      );
    }

    final chartRefEl = _descendant(graphicFrame, 'chart');
    if (chartRefEl != null) {
      final rId = _attributeByLocalName(chartRefEl, 'id');
      final chartPath = rId != null ? relationships[rId] : null;
      final chartDoc = chartPath != null
          ? _parseDocument(entries[chartPath])
          : null;
      if (chartDoc == null) {
        unsupported.add(
          'PPTX chart relationship ${rId ?? 'unknown'} could not be resolved.',
        );
        return null;
      }
      return _parseChartNode(
        chartDoc,
        frameId: frameId,
        x: frameX + x,
        y: frameY + y,
        width: width,
        height: height,
        name: name ?? 'Chart',
        deckBuildStep: buildStep,
        themeColors: themeColors,
      );
    }

    return null;
  }

  static CanvasNode? _parseTableNode(
    XmlElement tblEl, {
    required String frameId,
    required double x,
    required double y,
    required double width,
    required double height,
    required String name,
    required int deckBuildStep,
    required Map<String, Color> themeColors,
  }) {
    final trElements = tblEl.children
        .whereType<XmlElement>()
        .where((el) => el.name.local == 'tr')
        .toList(growable: false);
    if (trElements.isEmpty) return null;

    final allRows = <List<String>>[];
    Color? headerBg;
    Color? headerInk;
    Color? rowBg;
    Color? zebraBg;

    for (var r = 0; r < trElements.length; r++) {
      final cells = trElements[r].children
          .whereType<XmlElement>()
          .where((el) => el.name.local == 'tc')
          .toList(growable: false);
      final rowValues = <String>[];
      for (var c = 0; c < cells.length; c++) {
        final tc = cells[c];
        rowValues.add(_shapeText(tc));
        if (c == 0) {
          final tcPr = _descendant(tc, 'tcPr');
          final fillColor = _colorFromElement(
            tcPr != null ? _directChild(tcPr, 'solidFill') : null,
            themeColors: themeColors,
          );
          if (r == 0) {
            headerBg ??= fillColor;
            final rPr = _descendant(tc, 'rPr');
            headerInk ??= _colorFromElement(
              _descendant(rPr, 'solidFill'),
              themeColors: themeColors,
            );
          } else if (r == 1) {
            rowBg ??= fillColor;
          } else if (r == 2) {
            zebraBg ??= fillColor;
          }
        }
      }
      if (rowValues.isNotEmpty) {
        allRows.add(rowValues);
      }
    }

    if (allRows.isEmpty) return null;
    final colCount = allRows.fold<int>(
      1,
      (prev, row) => math.max(prev, row.length),
    );
    List<String> padRow(List<String> row) => [
      for (var i = 0; i < colCount; i++) i < row.length ? row[i] : '',
    ];

    final columns = padRow(allRows.first);
    final dataRows = allRows.skip(1).map(padRow).toList(growable: false);

    return CanvasNode(
      id: const Uuid().v4(),
      type: NodeType.tableGrid,
      x: x,
      y: y,
      width: width,
      height: height,
      parentId: frameId,
      deckBuildStep: deckBuildStep,
      name: name,
      payload: TablePayload(
        name: name,
        columns: columns,
        rows: dataRows,
        headerBgColor: headerBg ?? const Color(0xFF282B34),
        headerTextColor: headerInk ?? const Color(0xFFF97316),
        backgroundColor: rowBg ?? const Color(0xFF1E2026),
        zebraColor: zebraBg ?? rowBg ?? const Color(0xFF22252C),
      ),
    );
  }

  static CanvasNode _parseChartNode(
    XmlDocument chartDoc, {
    required String frameId,
    required double x,
    required double y,
    required double width,
    required double height,
    required String name,
    required int deckBuildStep,
    required Map<String, Color> themeColors,
  }) {
    final titleEl = _descendant(chartDoc.rootElement, 'title');
    final titleText = titleEl != null ? _shapeText(titleEl) : '';
    final plotArea = _descendant(chartDoc.rootElement, 'plotArea');

    var chartType = ChartType.line;
    var barOrientation = ChartBarOrientation.vertical;
    var doughnutHoleRatio = 0.58;
    XmlElement? chartElement;

    if (plotArea != null) {
      for (final child in plotArea.children.whereType<XmlElement>()) {
        switch (child.name.local) {
          case 'barChart':
          case 'bar3DChart':
            chartType = ChartType.bar;
            chartElement = child;
            final barDir = _descendant(child, 'barDir')?.getAttribute('val');
            if (barDir == 'bar') {
              barOrientation = ChartBarOrientation.horizontal;
            }
          case 'lineChart':
          case 'line3DChart':
            chartType = ChartType.line;
            chartElement = child;
          case 'pieChart':
          case 'pie3DChart':
            chartType = ChartType.pie;
            chartElement = child;
          case 'doughnutChart':
            chartType = ChartType.doughnut;
            chartElement = child;
            final holeSize = _number(
              _descendant(child, 'holeSize')?.getAttribute('val'),
            );
            if (holeSize != null) {
              doughnutHoleRatio = (holeSize / 100.0).clamp(0.1, 0.9);
            }
          case 'radarChart':
            chartType = ChartType.radar;
            chartElement = child;
          case 'scatterChart':
            chartType = ChartType.scatter;
            chartElement = child;
        }
        if (chartElement != null) break;
      }
    }

    const defaultPalette = <Color>[
      Color(0xFFF97316),
      Color(0xFF38BDF8),
      Color(0xFF10B981),
      Color(0xFFA78BFA),
      Color(0xFFF43F5E),
      Color(0xFFEAB308),
    ];

    final categories = <String>[];
    final series = <ChartSeries>[];
    final serElements = (chartElement ?? plotArea ?? chartDoc.rootElement)
        .descendants
        .whereType<XmlElement>()
        .where((e) => e.name.local == 'ser')
        .toList(growable: false);

    for (var i = 0; i < serElements.length; i++) {
      final ser = serElements[i];
      final tx = _descendant(ser, 'tx');
      final serName =
          _descendant(tx, 'v')?.innerText.trim() ??
          (tx != null ? _shapeText(tx) : '');
      final serColor =
          _colorFromElement(
            _descendant(_descendant(ser, 'spPr'), 'solidFill'),
            themeColors: themeColors,
          ) ??
          defaultPalette[i % defaultPalette.length];

      if (categories.isEmpty) {
        final catEl = _descendant(ser, 'cat');
        categories.addAll(_readChartStringPoints(catEl));
      }

      if (chartType == ChartType.scatter) {
        final xs = _readChartNumericPoints(_descendant(ser, 'xVal'));
        final ys = _readChartNumericPoints(_descendant(ser, 'yVal'));
        final count = math.min(xs.length, ys.length);
        final points = [
          for (var p = 0; p < count; p++) ChartPoint(x: xs[p], y: ys[p]),
        ];
        series.add(
          ChartSeries(
            name: serName.isEmpty ? 'Series ${i + 1}' : serName,
            values: ys,
            points: points,
            color: serColor,
          ),
        );
      } else {
        final vals = _readChartNumericPoints(_descendant(ser, 'val'));
        series.add(
          ChartSeries(
            name: serName.isEmpty ? 'Series ${i + 1}' : serName,
            values: vals,
            color: serColor,
          ),
        );
      }
    }

    final showLegend = _descendant(chartDoc.rootElement, 'legend') != null;

    return CanvasNode(
      id: const Uuid().v4(),
      type: NodeType.chart,
      x: x,
      y: y,
      width: width,
      height: height,
      parentId: frameId,
      deckBuildStep: deckBuildStep,
      name: titleText.isNotEmpty ? titleText : name,
      payload: ChartPayload(
        title: titleText.isNotEmpty ? titleText : name,
        chartType: chartType,
        barOrientation: barOrientation,
        doughnutHoleRatio: doughnutHoleRatio,
        categories: categories.isNotEmpty ? categories : const ['A', 'B', 'C'],
        series: series.isNotEmpty
            ? series
            : [
                ChartSeries(name: 'Series 1', values: const [1, 2, 3]),
              ],
        colors: series.isNotEmpty
            ? [for (final s in series) s.color]
            : defaultPalette,
        showLegend: showLegend,
      ),
    );
  }

  static List<String> _readChartStringPoints(XmlElement? container) {
    if (container == null) return const [];
    final indexed = <({int idx, String value})>[];
    for (final pt in container.descendants.whereType<XmlElement>().where(
      (e) => e.name.local == 'pt',
    )) {
      final idx = int.tryParse(pt.getAttribute('idx') ?? '') ?? indexed.length;
      final v = _descendant(pt, 'v')?.innerText ?? '';
      indexed.add((idx: idx, value: v));
    }
    indexed.sort((a, b) => a.idx.compareTo(b.idx));
    return indexed.map((e) => e.value).toList(growable: false);
  }

  static List<double> _readChartNumericPoints(XmlElement? container) {
    if (container == null) return const [];
    final indexed = <({int idx, double value})>[];
    for (final pt in container.descendants.whereType<XmlElement>().where(
      (e) => e.name.local == 'pt',
    )) {
      final idx = int.tryParse(pt.getAttribute('idx') ?? '') ?? indexed.length;
      final v = _number(_descendant(pt, 'v')?.innerText) ?? 0.0;
      indexed.add((idx: idx, value: v));
    }
    indexed.sort((a, b) => a.idx.compareTo(b.idx));
    return indexed.map((e) => e.value).toList(growable: false);
  }

  static Map<String, int> _parseTimingBuildSteps(XmlDocument document) {
    final timing = _descendant(document.rootElement, 'timing');
    if (timing == null) return const {};

    XmlElement? mainSeq;
    for (final seq in timing.descendants.whereType<XmlElement>().where(
      (e) => e.name.local == 'seq',
    )) {
      final cTn = _directChild(seq, 'cTn');
      if (cTn?.getAttribute('nodeType') == 'mainSeq') {
        mainSeq = seq;
        break;
      }
      mainSeq ??= seq;
    }
    if (mainSeq == null) return const {};

    final seqCTn = _directChild(mainSeq, 'cTn');
    final childTnLst = seqCTn != null
        ? _directChild(seqCTn, 'childTnLst')
        : null;
    if (childTnLst == null) return const {};

    final stepsBySpId = <String, int>{};
    var stepIndex = 0;
    for (final stepPar in childTnLst.children.whereType<XmlElement>().where(
      (e) => e.name.local == 'par',
    )) {
      final targets = stepPar.descendants
          .whereType<XmlElement>()
          .where((e) => e.name.local == 'spTgt')
          .map((e) => e.getAttribute('spid'))
          .whereType<String>()
          .where((id) => id.isNotEmpty)
          .toList(growable: false);
      if (targets.isEmpty) continue;
      stepIndex++;
      final clampedStep = stepIndex.clamp(1, 99);
      for (final spid in targets) {
        stepsBySpId.putIfAbsent(spid, () => clampedStep);
      }
    }
    return stepsBySpId;
  }

  static Map<String, Color> _parseThemeColors(
    Map<String, ArchiveFile> entries,
  ) {
    String? themePath;
    if (entries.containsKey('ppt/theme/theme1.xml')) {
      themePath = 'ppt/theme/theme1.xml';
    } else {
      for (final key in entries.keys) {
        if (RegExp(r'^ppt/theme/theme\d+\.xml$').hasMatch(key)) {
          themePath = key;
          break;
        }
      }
    }
    if (themePath == null) return const {};
    final themeDoc = _parseDocument(entries[themePath]);
    if (themeDoc == null) return const {};
    final clrScheme = _descendant(themeDoc.rootElement, 'clrScheme');
    if (clrScheme == null) return const {};

    final colors = <String, Color>{};
    for (final slot in clrScheme.children.whereType<XmlElement>()) {
      final slotName = slot.name.local;
      final srgb = _descendant(slot, 'srgbClr')?.getAttribute('val');
      final sysClr = _descendant(slot, 'sysClr')?.getAttribute('lastClr');
      final raw = srgb ?? sysClr;
      if (raw != null && RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(raw)) {
        colors[slotName] = Color(int.parse('FF$raw', radix: 16));
      }
    }

    // Standard PresentationML clrMap defaults (override with slideMaster1 clrMap if present).
    final clrMapAliases = <String, String>{
      'bg1': 'lt1',
      'tx1': 'dk1',
      'bg2': 'lt2',
      'tx2': 'dk2',
    };
    final masterDoc = _parseDocument(
      entries['ppt/slideMasters/slideMaster1.xml'],
    );
    final clrMap = _descendant(masterDoc?.rootElement, 'clrMap');
    if (clrMap != null) {
      for (final attr in clrMap.attributes) {
        clrMapAliases[attr.name.local] = attr.value;
      }
    }
    for (final entry in clrMapAliases.entries) {
      final targetColor = colors[entry.value];
      if (targetColor != null) {
        colors.putIfAbsent(entry.key, () => targetColor);
      }
    }

    return colors;
  }

  static NodeType _nodeTypeForGeometry(
    String? geometry,
    List<String> unsupported,
  ) {
    switch (geometry) {
      case null:
      case 'rect':
      case 'roundRect':
        return NodeType.rectangle;
      case 'ellipse':
        return NodeType.ellipse;
      case 'diamond':
        return NodeType.diamond;
      case 'parallelogram':
        return NodeType.parallelogram;
      case 'cylinder':
        return NodeType.cylinder;
      default:
        unsupported.add('Unsupported PPTX geometry: $geometry');
        return NodeType.rectangle;
    }
  }

  static String _shapeText(XmlElement shape) {
    final text = <String>[];
    for (final paragraph in shape.descendants.whereType<XmlElement>().where(
      (element) => element.name.local == 'p',
    )) {
      final value = paragraph.descendants
          .whereType<XmlElement>()
          .where((element) => element.name.local == 't')
          .map((element) => element.innerText)
          .join();
      if (value.isNotEmpty) text.add(value);
    }
    return text.join('\n').trim();
  }

  static _PptxTextStyle _shapeTextStyle(
    XmlElement shape, {
    Color fallbackColor = Colors.white,
    Map<String, Color> themeColors = const {},
  }) {
    final runProperties =
        _descendant(shape, 'rPr') ?? _descendant(shape, 'defRPr');
    final pPr = _descendant(shape, 'pPr');
    final algn = pPr?.getAttribute('algn');
    final textAlign = switch (algn) {
      'ctr' => TextAlign.center,
      'r' => TextAlign.right,
      'just' => TextAlign.justify,
      _ => TextAlign.left,
    };
    final fontSize = _number(_attributeByLocalName(runProperties, 'sz'));
    final latin = _descendant(runProperties, 'latin');
    final fontFamily = latin?.getAttribute('typeface')?.trim();
    return _PptxTextStyle(
      color:
          _colorFromElement(
            _descendant(runProperties, 'solidFill'),
            themeColors: themeColors,
          ) ??
          fallbackColor,
      fontSize: fontSize == null
          ? 14.0
          : (fontSize / 100.0) * _pixelsPerInch / 72.0,
      bold: _attributeByLocalName(runProperties, 'b') == '1',
      italic: _attributeByLocalName(runProperties, 'i') == '1',
      textAlign: textAlign,
      fontFamily: (fontFamily == null || fontFamily.isEmpty)
          ? null
          : fontFamily,
    );
  }

  static Color? _slideBackgroundColor(
    XmlDocument document, [
    Map<String, Color> themeColors = const {},
  ]) {
    final bg = _descendant(document.rootElement, 'bg');
    final bgPr = _descendant(bg, 'bgPr');
    return _colorFromElement(
      _descendant(bgPr ?? bg, 'solidFill') ?? _descendant(bg, 'bgRef'),
      themeColors: themeColors,
    );
  }

  static DeckSlideTransition _slideTransition(XmlDocument document) {
    final transition = _descendant(document.rootElement, 'transition');
    if (transition == null) return DeckSlideTransition.slide;
    if (_descendant(transition, 'fade') != null) {
      return DeckSlideTransition.fade;
    }
    if (_descendant(transition, 'zoom') != null) {
      return DeckSlideTransition.zoom;
    }
    if (_descendant(transition, 'cut') != null) {
      return DeckSlideTransition.none;
    }
    return DeckSlideTransition.slide;
  }

  static String _slideSpeakerNotes(
    Map<String, String> relationships,
    Map<String, ArchiveFile> entries,
  ) {
    final notesPath = relationships.values
        .where((p) => p.contains('notesSlide'))
        .firstOrNull;
    if (notesPath == null) return '';
    final doc = _parseDocument(entries[notesPath]);
    if (doc == null) return '';
    final lines = <String>[];
    for (final sp in doc.descendants.whereType<XmlElement>().where(
      (e) => e.name.local == 'sp',
    )) {
      final ph = _descendant(sp, 'ph');
      if (ph?.getAttribute('type') == 'sldNum') continue;
      final t = _shapeText(sp);
      if (t.isNotEmpty) lines.add(t);
    }
    return lines.join('\n').trim();
  }

  static double? _opacityFromElement(XmlElement? element) {
    final alphaEl = _descendant(element, 'alpha');
    final val = _number(alphaEl?.getAttribute('val'));
    if (val == null) return null;
    return (val / 100000.0).clamp(0.0, 1.0);
  }

  static XmlElement? _directChild(XmlElement parent, String localName) {
    for (final child in parent.children.whereType<XmlElement>()) {
      if (child.name.local == localName) return child;
    }
    return null;
  }

  static double _strokeWidth(XmlElement? line) {
    final emu = _number(_attributeByLocalName(line, 'w'));
    if (emu == null || emu <= 0) return 2.0;
    return _emuToPixels(emu);
  }

  static double _rotationRadians(double value) =>
      value / 60000.0 * math.pi / 180.0;

  static void _recordUnsupportedContent(
    XmlDocument document,
    List<String> unsupported,
  ) {
    final elements = document.descendants.whereType<XmlElement>();
    if (elements.any((element) => element.name.local == 'oleObj')) {
      unsupported.add('Embedded OLE objects are not imported.');
    }
  }

  static Map<String, String> _relationships(
    Map<String, ArchiveFile> entries,
    String slideName,
  ) {
    final slash = slideName.lastIndexOf('/');
    if (slash < 0) return const {};
    final baseName = slideName.substring(slash + 1);
    final relationshipPath =
        '${slideName.substring(0, slash)}/_rels/$baseName.rels';
    final document = _parseDocument(entries[relationshipPath]);
    if (document == null) return const {};
    return {
      for (final element in document.descendants.whereType<XmlElement>().where(
        (element) => element.name.local == 'Relationship',
      ))
        if (_attributeByLocalName(element, 'Id') != null &&
            _attributeByLocalName(element, 'Target') != null)
          _attributeByLocalName(element, 'Id')!: _resolveArchivePath(
            slideName,
            _attributeByLocalName(element, 'Target')!,
          ),
    };
  }

  static _PptxImagePlacement? _imagePlacement(
    XmlElement picture,
    Map<String, String> relationships,
    Map<String, ArchiveFile> entries,
    List<String> unsupported,
  ) {
    final blip = _descendant(picture, 'blip');
    final relationshipId =
        _attributeByLocalName(blip, 'embed') ??
        _attributeByLocalName(blip, 'link');
    if (relationshipId == null) {
      unsupported.add('PPTX image has no resolvable relationship ID.');
      return null;
    }
    final targetPath = relationships[relationshipId];
    if (targetPath == null) {
      unsupported.add('PPTX image relationship $relationshipId is missing.');
      return null;
    }
    final file = entries[targetPath];
    if (file == null) {
      unsupported.add('PPTX image target $targetPath is missing.');
      return null;
    }
    final extension = _fileExtension(targetPath);
    final mimeType = _imageMimeType(extension);
    if (mimeType == null) {
      unsupported.add('PPTX image format .$extension is not supported.');
      return null;
    }
    final imageBytes = BoundedZip.readEntry(file);
    if (imageBytes == null) {
      unsupported.add('PPTX image $targetPath failed size verification.');
      return null;
    }
    final transform = _descendant(picture, 'xfrm');
    final offset = _descendant(transform, 'off');
    final extent = _descendant(transform, 'ext');
    final name =
        _descendant(picture, 'cNvPr')?.getAttribute('name') ??
        targetPath.split('/').last;
    return _PptxImagePlacement(
      targetPath: targetPath,
      name: name,
      mimeType: mimeType,
      bytes: imageBytes,
      pixelWidth: _number(_attributeByLocalName(extent, 'cx'))?.round() ?? 1,
      pixelHeight: _number(_attributeByLocalName(extent, 'cy'))?.round() ?? 1,
      x: _emuToPixels(_number(_attributeByLocalName(offset, 'x')) ?? 0),
      y: _emuToPixels(_number(_attributeByLocalName(offset, 'y')) ?? 0),
      rotation: _rotationRadians(
        _number(_attributeByLocalName(transform, 'rot')) ?? 0,
      ),
      width: _safeDimension(
        _emuToPixels(_number(_attributeByLocalName(extent, 'cx')) ?? 0),
        fallback: 180,
        max: double.maxFinite,
      ),
      height: _safeDimension(
        _emuToPixels(_number(_attributeByLocalName(extent, 'cy')) ?? 0),
        fallback: 90,
        max: double.maxFinite,
      ),
    );
  }

  static String _resolveArchivePath(String sourcePath, String target) {
    final parts = sourcePath.split('/')..removeLast();
    for (final part in target.replaceAll('\\', '/').split('/')) {
      if (part.isEmpty || part == '.') continue;
      if (part == '..') {
        if (parts.isNotEmpty) parts.removeLast();
      } else {
        parts.add(part);
      }
    }
    return parts.join('/');
  }

  static String? _attributeByLocalName(XmlNode? node, String name) {
    if (node is! XmlElement) return null;
    for (final attribute in node.attributes) {
      if (attribute.name.local == name) return attribute.value;
    }
    return null;
  }

  static String _fileExtension(String path) {
    final name = path.split('/').last;
    final dot = name.lastIndexOf('.');
    return dot < 0 ? '' : name.substring(dot + 1).toLowerCase();
  }

  static String? _imageMimeType(String extension) => switch (extension) {
    'png' => 'image/png',
    'jpg' || 'jpeg' => 'image/jpeg',
    'gif' => 'image/gif',
    'webp' => 'image/webp',
    _ => null,
  };

  static XmlDocument? _parseDocument(ArchiveFile? file) {
    if (file == null) return null;
    final bytes = BoundedZip.readEntry(file);
    if (bytes == null || bytes.isEmpty) return null;
    return XmlDocument.parse(utf8.decode(bytes, allowMalformed: true));
  }

  static Size _slideSize(XmlDocument? presentation) {
    final element = _descendant(presentation, 'sldSz');
    final width = _emuToPixels(_number(element?.getAttribute('cx')) ?? 0);
    final height = _emuToPixels(_number(element?.getAttribute('cy')) ?? 0);
    return Size(
      width > 0 ? width : _defaultSlideWidth,
      height > 0 ? height : _defaultSlideHeight,
    );
  }

  static Color? _colorFromElement(
    XmlElement? element, {
    Map<String, Color> themeColors = const {},
  }) {
    if (element == null) return null;
    final color = _descendant(element, 'srgbClr');
    final raw = color?.getAttribute('val');
    if (raw != null && RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(raw)) {
      return Color(int.parse('FF$raw', radix: 16));
    }
    final schemeClr = _descendant(element, 'schemeClr');
    final schemeVal = schemeClr?.getAttribute('val');
    if (schemeVal != null) {
      final resolved = themeColors[schemeVal];
      if (resolved != null) {
        final lumMod = _number(
          _descendant(schemeClr, 'lumMod')?.getAttribute('val'),
        );
        final lumOff = _number(
          _descendant(schemeClr, 'lumOff')?.getAttribute('val'),
        );
        if (lumMod == null && lumOff == null) return resolved;
        final hsl = HSLColor.fromColor(resolved);
        final mod = (lumMod ?? 100000.0) / 100000.0;
        final off = (lumOff ?? 0.0) / 100000.0;
        final nextL = (hsl.lightness * mod + off).clamp(0.0, 1.0);
        return hsl.withLightness(nextL).toColor();
      }
    }
    return null;
  }

  static XmlElement? _descendant(XmlNode? node, String localName) {
    if (node == null) return null;
    for (final element in node.descendants.whereType<XmlElement>()) {
      if (element.name.local == localName) return element;
    }
    return null;
  }

  static double? _number(String? value) {
    final parsed = double.tryParse(value ?? '');
    return parsed != null && parsed.isFinite ? parsed : null;
  }

  static double _emuToPixels(double value) =>
      value / _emuPerInch * _pixelsPerInch;

  static double _safeDimension(
    double value, {
    required double fallback,
    required double max,
  }) {
    if (value <= 0 || !value.isFinite) return fallback;
    return math.min(value, math.max(max, fallback));
  }

  static bool _isSafeEntry(String path) {
    final normalized = path.replaceAll('\\', '/');
    return normalized.isNotEmpty &&
        !normalized.startsWith('/') &&
        !normalized.split('/').contains('..');
  }

  static int _slideNameCompare(String left, String right) {
    final leftNumber =
        int.tryParse(RegExp(r'\d+').firstMatch(left)?.group(0) ?? '') ?? 0;
    final rightNumber =
        int.tryParse(RegExp(r'\d+').firstMatch(right)?.group(0) ?? '') ?? 0;
    return leftNumber.compareTo(rightNumber);
  }

  static List<String> _unique(Iterable<String> values) =>
      values.toSet().toList();
}

class _PptxImagePlacement {
  final String targetPath;
  final String name;
  final String mimeType;
  final Uint8List bytes;
  final int pixelWidth;
  final int pixelHeight;
  final double x;
  final double y;
  final double rotation;
  final double width;
  final double height;

  const _PptxImagePlacement({
    required this.targetPath,
    required this.name,
    required this.mimeType,
    required this.bytes,
    required this.pixelWidth,
    required this.pixelHeight,
    required this.x,
    required this.y,
    required this.rotation,
    required this.width,
    required this.height,
  });
}

class _PptxTextStyle {
  final Color color;
  final double fontSize;
  final bool bold;
  final bool italic;
  final TextAlign textAlign;
  final String? fontFamily;

  const _PptxTextStyle({
    required this.color,
    required this.fontSize,
    this.bold = false,
    this.italic = false,
    this.textAlign = TextAlign.left,
    this.fontFamily,
  });
}
