import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import '../../domain/models/component_payload.dart';
import '../../domain/models/connector_edge.dart';
import '../../domain/models/document.dart';
import '../../domain/models/drawing_paper_payload.dart';
import '../../domain/models/drawing_payload.dart';
import '../../domain/models/model3d_payload.dart';
import '../drawing_paper/domain/services/drawing_paper_renderer.dart';
import '../../domain/models/node.dart';
import '../../domain/models/node_payload.dart';
import '../../domain/models/rich_text.dart';
import '../../domain/models/vector_path_payload.dart';
import '../canvas/utils/connector_router.dart';

class ExportService {
  static String exportNativeJson(CanvasDocument document) {
    return const JsonEncoder.withIndent('  ').convert(document.toJson());
  }

  static String exportMarkdown(CanvasDocument document) {
    final sb = StringBuffer();
    final nodes = document.nodes.where((n) => n.visible).toList()
      ..sort((a, b) => a.zIndex.compareTo(b.zIndex));

    for (final node in nodes) {
      final payload = node.payload;
      switch (payload) {
        case TextPayload p:
          if (p.isRichText) {
            for (final block in p.blocks!) {
              sb.writeln(_blockToMarkdown(block));
            }
          } else {
            sb.writeln(p.text);
          }
          sb.writeln();
          break;
        case StickyNotePayload p:
          sb.writeln('> ${p.text.replaceAll('\n', '\n> ')}');
          sb.writeln();
          break;
        case DocumentPayload p:
          sb.writeln('# ${p.title}');
          sb.writeln();
          for (final block in p.blocks) {
            sb.writeln(_blockToMarkdown(block));
          }
          sb.writeln();
          break;
        case LinkPayload p:
          sb.writeln('[${p.title}](${p.url})');
          if (p.description != null && p.description!.isNotEmpty) {
            sb.writeln('> ${p.description}');
          }
          sb.writeln();
          break;
        case FilePayload p:
          sb.writeln('[${p.fileName}](${p.localPath ?? ''})');
          sb.writeln();
          break;
        case Model3DPayload p:
          sb.writeln('**3D Model:** ${p.displayName} (${p.fileSizeText})');
          sb.writeln();
          break;
        case TodoListPayload p:
          sb.writeln('## ${p.title}');
          for (final item in p.items) {
            sb.writeln('- [${item.isDone ? 'x' : ' '}] ${item.text}');
          }
          sb.writeln();
          break;
        case TablePayload p:
          sb.writeln('| ${p.columns.join(' | ')} |');
          sb.writeln('| ${p.columns.map((_) => '---').join(' | ')} |');
          for (final row in p.rows) {
            sb.writeln('| ${row.join(' | ')} |');
          }
          sb.writeln();
          break;
        case ColumnPayload p:
          sb.writeln('## ${p.headerTitle}');
          for (final t in p.itemTitles) {
            sb.writeln('- $t');
          }
          sb.writeln();
          break;
        case ColorSwatchPayload p:
          sb.writeln('`${p.colorHex}` ${p.label}');
          sb.writeln();
          break;
        case VideoPayload p:
          sb.writeln('**Video:** ${p.title} (${p.durationText})');
          sb.writeln();
          break;
        case AudioPayload p:
          sb.writeln(
            '**Audio:** ${p.trackName} — ${p.artist} (${p.durationText})',
          );
          sb.writeln();
          break;
        case MapPayload p:
          sb.writeln(
            '**Location:** ${p.locationTitle} — ${p.address} (${p.latitude}, ${p.longitude}, zoom ${p.zoomLevel})',
          );
          sb.writeln();
          break;
        case EmbedPayload p:
          sb.writeln('**Embed:** ${p.provider} — ${p.title ?? p.url}');
          sb.writeln();
          break;
        case SketchCardPayload p:
          sb.writeln('**Sketch:** ${p.title}');
          sb.writeln();
          break;
        case FramePayload p:
          sb.writeln('## ${p.name}');
          sb.writeln();
          break;
        case GroupPayload p:
          sb.writeln('### ${p.name}');
          sb.writeln();
          break;
        case ComponentPayload p:
          sb.writeln('**Component:** ${p.componentName}');
          sb.writeln();
          break;
        default:
          break;
      }
    }

    return sb.toString().trimRight();
  }

  static String _blockToMarkdown(RichTextBlock block) {
    final text = block.plainText;
    switch (block.type) {
      case RichTextBlockType.heading:
        return '# $text';
      case RichTextBlockType.bullet:
        return '- $text';
      case RichTextBlockType.numbered:
        return '1. $text';
      case RichTextBlockType.quote:
        return '> $text';
      case RichTextBlockType.code:
        return '```\n$text\n```';
      case RichTextBlockType.paragraph:
        return text;
    }
  }

  static String exportPlainText(CanvasDocument document) {
    final sb = StringBuffer();
    final nodes = document.nodes.where((n) => n.visible).toList()
      ..sort((a, b) => a.zIndex.compareTo(b.zIndex));

    for (final node in nodes) {
      final payload = node.payload;
      switch (payload) {
        case TextPayload p:
          if (p.isRichText) {
            for (final block in p.blocks!) {
              sb.writeln(block.plainText);
            }
          } else {
            sb.writeln(p.text);
          }
          sb.writeln();
          break;
        case StickyNotePayload p:
          sb.writeln(p.text);
          sb.writeln();
          break;
        case DocumentPayload p:
          sb.writeln(p.title.toUpperCase());
          sb.writeln();
          for (final block in p.blocks) {
            sb.writeln(block.plainText);
          }
          sb.writeln();
          break;
        case LinkPayload p:
          sb.writeln('${p.title} — ${p.url}');
          if (p.description != null && p.description!.isNotEmpty) {
            sb.writeln(p.description);
          }
          sb.writeln();
          break;
        case FilePayload p:
          sb.writeln(p.fileName);
          sb.writeln();
          break;
        case Model3DPayload p:
          sb.writeln('3D Model: ${p.displayName} (${p.fileSizeText})');
          sb.writeln();
          break;
        case TodoListPayload p:
          sb.writeln(p.title);
          for (final item in p.items) {
            sb.writeln('[${item.isDone ? 'x' : ' '}] ${item.text}');
          }
          sb.writeln();
          break;
        case TablePayload p:
          sb.writeln(p.columns.join('\t'));
          for (final row in p.rows) {
            sb.writeln(row.join('\t'));
          }
          sb.writeln();
          break;
        case ColumnPayload p:
          sb.writeln(p.headerTitle.toUpperCase());
          for (final t in p.itemTitles) {
            sb.writeln('- $t');
          }
          sb.writeln();
          break;
        case ColorSwatchPayload p:
          sb.writeln('${p.colorHex} ${p.label}');
          sb.writeln();
          break;
        case VideoPayload p:
          sb.writeln('Video: ${p.title} (${p.durationText})');
          sb.writeln();
          break;
        case AudioPayload p:
          sb.writeln('Audio: ${p.trackName} — ${p.artist} (${p.durationText})');
          sb.writeln();
          break;
        case MapPayload p:
          sb.writeln(
            'Location: ${p.locationTitle} — ${p.address} (${p.latitude}, ${p.longitude}, zoom ${p.zoomLevel})',
          );
          sb.writeln();
          break;
        case EmbedPayload p:
          sb.writeln('Embed: ${p.provider} — ${p.title ?? p.url}');
          sb.writeln();
          break;
        case SketchCardPayload p:
          sb.writeln('Sketch: ${p.title}');
          sb.writeln();
          break;
        case FramePayload p:
          sb.writeln(p.name.toUpperCase());
          sb.writeln();
          break;
        case GroupPayload p:
          sb.writeln(p.name);
          sb.writeln();
          break;
        case ComponentPayload p:
          sb.writeln('Component: ${p.componentName}');
          sb.writeln();
          break;
        default:
          break;
      }
    }

    return sb.toString().trimRight();
  }

  static Future<Uint8List?> capturePng(RenderRepaintBoundary boundary) async {
    try {
      final ui.Image image = await boundary.toImage(pixelRatio: 2.0);
      final ByteData? byteData = await image.toByteData(
        format: ui.ImageByteFormat.png,
      );
      return byteData?.buffer.asUint8List();
    } catch (_) {
      return null;
    }
  }

  static Future<Uint8List?> exportDrawingPaperPng(
    DrawingPaperPayload payload, {
    bool fullResolution = true,
  }) => DrawingPaperRenderer.renderPng(
    payload,
    maxDimension: fullResolution
        ? null
        : DrawingPaperRenderer.defaultPreviewMaxDimension,
  );

  static String exportVectorSvg(CanvasDocument document) {
    final nodes = document.nodes.where((n) => n.visible).toList();
    if (nodes.isEmpty) {
      return '<svg xmlns="http://www.w3.org/2000/svg" width="800" height="600" viewBox="0 0 800 600"></svg>';
    }

    double minX = double.infinity;
    double minY = double.infinity;
    double maxX = -double.infinity;
    double maxY = -double.infinity;

    for (final node in nodes) {
      if (node.x < minX) minX = node.x;
      if (node.y < minY) minY = node.y;
      if (node.x + node.width > maxX) maxX = node.x + node.width;
      if (node.y + node.height > maxY) maxY = node.y + node.height;
    }

    const padding = 40.0;
    minX -= padding;
    minY -= padding;
    maxX += padding;
    maxY += padding;

    final width = (maxX - minX).clamp(100.0, 10000.0);
    final height = (maxY - minY).clamp(100.0, 10000.0);

    final sb = StringBuffer();
    sb.writeln('<?xml version="1.0" encoding="UTF-8"?>');
    sb.writeln(
      '<svg xmlns="http://www.w3.org/2000/svg" width="${width.toStringAsFixed(0)}" height="${height.toStringAsFixed(0)}" viewBox="${minX.toStringAsFixed(1)} ${minY.toStringAsFixed(1)} ${width.toStringAsFixed(1)} ${height.toStringAsFixed(1)}">',
    );
    sb.writeln('  <defs>');
    sb.writeln(
      '    <marker id="arrow" viewBox="0 0 10 10" refX="5" refY="5" markerWidth="6" markerHeight="6" orient="auto-start-reverse">',
    );
    sb.writeln('      <path d="M 0 0 L 10 5 L 0 10 z" fill="#94A3B8" />');
    sb.writeln('    </marker>');
    sb.writeln('  </defs>');
    sb.writeln(
      '  <rect x="${minX.toStringAsFixed(1)}" y="${minY.toStringAsFixed(1)}" width="${width.toStringAsFixed(1)}" height="${height.toStringAsFixed(1)}" fill="#191A1E" />',
    );

    // Render Nodes
    for (final node in nodes) {
      sb.writeln(_nodeToSvg(node));
    }

    // Render Connector Edges
    for (final edge in document.edges) {
      final source = nodes.where((n) => n.id == edge.sourceNodeId).firstOrNull;
      final target = nodes.where((n) => n.id == edge.targetNodeId).firstOrNull;
      if (source != null && target != null) {
        final start = ConnectorRouter.getAnchorPoint(source, edge.sourceAnchor);
        final end = ConnectorRouter.getAnchorPoint(target, edge.targetAnchor);
        final colorHex = _colorToHex(edge.strokeColor);
        final dashAttr = edge.strokeStyle == StrokeStyle.dashed
            ? ' stroke-dasharray="6,4"'
            : edge.strokeStyle == StrokeStyle.dotted
            ? ' stroke-dasharray="2,3"'
            : '';

        final markerStart = edge.startMarker == LineMarker.arrow
            ? ' marker-start="url(#arrow)"'
            : '';
        final markerEnd = edge.endMarker == LineMarker.arrow
            ? ' marker-end="url(#arrow)"'
            : '';

        String pathD;
        if (edge.routing == ConnectorRouting.orthogonal) {
          final midX = (start.dx + end.dx) / 2;
          pathD =
              'M ${start.dx} ${start.dy} L $midX ${start.dy} L $midX ${end.dy} L ${end.dx} ${end.dy}';
        } else if (edge.routing == ConnectorRouting.curved) {
          final dx = (end.dx - start.dx).abs() * 0.5;
          final dy = (end.dy - start.dy).abs() * 0.5;
          double cp1x = start.dx, cp1y = start.dy;
          double cp2x = end.dx, cp2y = end.dy;
          if (edge.sourceAnchor == AnchorPosition.right) {
            cp1x += dx.clamp(30.0, 1000.0);
          }
          if (edge.sourceAnchor == AnchorPosition.left) {
            cp1x -= dx.clamp(30.0, 1000.0);
          }
          if (edge.sourceAnchor == AnchorPosition.bottom) {
            cp1y += dy.clamp(30.0, 1000.0);
          }
          if (edge.sourceAnchor == AnchorPosition.top) {
            cp1y -= dy.clamp(30.0, 1000.0);
          }
          if (edge.targetAnchor == AnchorPosition.left) {
            cp2x -= dx.clamp(30.0, 1000.0);
          }
          if (edge.targetAnchor == AnchorPosition.right) {
            cp2x += dx.clamp(30.0, 1000.0);
          }
          if (edge.targetAnchor == AnchorPosition.top) {
            cp2y -= dy.clamp(30.0, 1000.0);
          }
          if (edge.targetAnchor == AnchorPosition.bottom) {
            cp2y += dy.clamp(30.0, 1000.0);
          }
          pathD =
              'M ${start.dx} ${start.dy} C $cp1x $cp1y, $cp2x $cp2y, ${end.dx} ${end.dy}';
        } else {
          pathD = 'M ${start.dx} ${start.dy} L ${end.dx} ${end.dy}';
        }

        sb.writeln(
          '  <path d="$pathD" stroke="$colorHex" stroke-width="${edge.strokeWidth}" fill="none"$dashAttr$markerStart$markerEnd />',
        );
        if (edge.label != null && edge.label!.isNotEmpty) {
          final midX = (start.dx + end.dx) / 2;
          final midY = (start.dy + end.dy) / 2 - 8;
          sb.writeln(
            '  <text x="$midX" y="$midY" fill="#E2E8F0" font-size="11" text-anchor="middle" font-family="sans-serif">${_escapeXml(edge.label!)}</text>',
          );
        }
      }
    }

    sb.writeln('</svg>');
    return sb.toString();
  }

  /// Exports a specific Frame and its contained children to standalone SVG
  static String exportSingleFrameSvg(
    CanvasDocument document,
    CanvasNode frameNode,
  ) {
    final frameRect = Rect.fromLTWH(
      frameNode.x,
      frameNode.y,
      frameNode.width,
      frameNode.height,
    );
    final contained = document.nodes
        .where((n) {
          if (!n.visible) return false;
          if (n.id == frameNode.id) return true;
          final center = Offset(n.x + n.width / 2, n.y + n.height / 2);
          return frameRect.contains(center);
        })
        .map((n) {
          // Offset relative to frame top-left
          return n.copyWith(x: n.x - frameNode.x, y: n.y - frameNode.y);
        })
        .toList();

    final docSubset = CanvasDocument(
      projectId: document.projectId,
      canvasId: frameNode.name ?? 'frame_export',
      updatedAt: document.updatedAt,
      nodes: contained,
      edges: const [],
    );

    return exportVectorSvg(docSubset);
  }

  /// Exports Frame nodes as a multi-page PDF document / single document PDF
  static Uint8List exportMultiPagePdf(CanvasDocument document) {
    // Generate valid standalone PDF 1.4 binary data containing document / frame pages
    final frameNodes = document.nodes
        .where((n) => n.type == NodeType.frame && n.visible)
        .toList();
    final List<List<CanvasNode>> pages = [];

    if (frameNodes.isNotEmpty) {
      // Sort frames left-to-right, top-to-bottom
      frameNodes.sort((a, b) {
        final cmpY = (a.y / 200).floor().compareTo((b.y / 200).floor());
        if (cmpY != 0) return cmpY;
        return a.x.compareTo(b.x);
      });

      for (final frame in frameNodes) {
        final frameRect = Rect.fromLTWH(
          frame.x,
          frame.y,
          frame.width,
          frame.height,
        );
        final containedNodes = document.nodes.where((n) {
          if (!n.visible) return false;
          if (n.id == frame.id) return true;
          final center = Offset(n.x + n.width / 2, n.y + n.height / 2);
          return frameRect.contains(center);
        }).toList();
        pages.add(containedNodes);
      }
    } else {
      // Single Page fallback with all visible nodes
      final allNodes = document.nodes.where((n) => n.visible).toList();
      pages.add(
        allNodes.isNotEmpty
            ? allNodes
            : [
                CanvasNode(
                  id: 'placeholder',
                  type: NodeType.rectangle,
                  x: 50,
                  y: 50,
                  width: 500,
                  height: 300,
                  payload: TextPayload(
                    text: 'Creative Canvas Studio Document',
                    fontSize: 16,
                  ),
                ),
              ],
      );
    }

    final pdfBuffer = StringBuffer();
    pdfBuffer.write('%PDF-1.4\n');
    final offsets = <int>[];

    void writeObj(int objNum, String content) {
      offsets.add(pdfBuffer.length);
      pdfBuffer.write('$objNum 0 obj\n$content\nendobj\n');
    }

    // 1: Catalog
    writeObj(1, '<< /Type /Catalog /Pages 2 0 R >>');

    // 2: Pages
    final pageObjIds = <int>[];
    int currentObj = 3;
    for (int i = 0; i < pages.length; i++) {
      pageObjIds.add(currentObj);
      currentObj += 2; // Each page uses 1 Page obj + 1 Content stream obj
    }

    final kidsStr = pageObjIds.map((id) => '$id 0 R').join(' ');
    writeObj(2, '<< /Type /Pages /Kids [ $kidsStr ] /Count ${pages.length} >>');

    for (int i = 0; i < pages.length; i++) {
      final pageObjId = pageObjIds[i];
      final contentObjId = pageObjId + 1;
      final pageNodes = pages[i];

      // Page Node
      writeObj(
        pageObjId,
        '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Contents $contentObjId 0 R /Resources << /Font << /F1 << /Type /Font /Subtype /Type1 /BaseFont /Helvetica >> >> >> >>',
      );

      // Content stream
      final streamContent = _generatePdfPageStream(pageNodes);
      final streamLength = utf8.encode(streamContent).length;
      writeObj(
        contentObjId,
        '<< /Length $streamLength >>\nstream\n$streamContent\nendstream',
      );
    }

    // XRef table
    final xrefOffset = pdfBuffer.length;
    pdfBuffer.write('xref\n0 $currentObj\n');
    pdfBuffer.write('0000000000 65535 f \n');
    for (final offset in offsets) {
      pdfBuffer.write('${offset.toString().padLeft(10, '0')} 00000 n \n');
    }

    // Trailer
    pdfBuffer.write('trailer\n<< /Size $currentObj /Root 1 0 R >>\n');
    pdfBuffer.write('startxref\n$xrefOffset\n%%EOF');

    return Uint8List.fromList(utf8.encode(pdfBuffer.toString()));
  }

  static String _generatePdfPageStream(List<CanvasNode> nodes) {
    final sb = StringBuffer();
    // Background
    sb.writeln('q');
    sb.writeln('0.098 0.102 0.118 rg'); // #191A1E
    sb.writeln('0 0 612 792 re');
    sb.writeln('f');
    sb.writeln('Q');

    // Title / Header
    sb.writeln('BT');
    sb.writeln('/F1 14 Tf');
    sb.writeln('0.976 0.451 0.086 rg'); // #F97316
    sb.writeln('36 756 Td');
    sb.writeln('(Creative Canvas Studio - Exported Page) Tj');
    sb.writeln('ET');

    // Draw elements
    for (final node in nodes) {
      final pdfY = 700.0 - (node.y.clamp(0.0, 600.0));
      final pdfX = (node.x + 36).clamp(36.0, 540.0);
      final pdfW = node.width.clamp(20.0, 500.0);
      final pdfH = node.height.clamp(20.0, 400.0);

      sb.writeln('q');
      if (node.type == NodeType.frame) {
        sb.writeln('0.145 0.153 0.180 rg'); // #25272E
        sb.writeln('$pdfX $pdfY $pdfW $pdfH re f');
        sb.writeln('0.216 0.227 0.267 RG 1 w');
        sb.writeln('$pdfX $pdfY $pdfW $pdfH re S');
      } else {
        sb.writeln('0.188 0.200 0.239 rg');
        sb.writeln('$pdfX $pdfY $pdfW $pdfH re f');
        sb.writeln('0.376 0.412 0.490 RG 1 w');
        sb.writeln('$pdfX $pdfY $pdfW $pdfH re S');
      }
      sb.writeln('Q');

      // Text label if present
      String? text;
      if (node.payload is TextPayload) {
        text = (node.payload as TextPayload).text;
      } else if (node.payload is StickyNotePayload) {
        text = (node.payload as StickyNotePayload).text;
      } else if (node.payload is FramePayload) {
        text = (node.payload as FramePayload).title;
      } else if (node.payload is Model3DPayload) {
        text = (node.payload as Model3DPayload).displayName;
      }

      if (text != null && text.isNotEmpty) {
        final sanitized = text.replaceAll('(', '\\(').replaceAll(')', '\\)');
        sb.writeln('BT');
        sb.writeln('/F1 10 Tf');
        sb.writeln('0.95 0.95 0.95 rg');
        sb.writeln('${pdfX + 8} ${pdfY + pdfH - 16} Td');
        sb.writeln('($sanitized) Tj');
        sb.writeln('ET');
      }
    }

    return sb.toString();
  }

  static String _nodeToSvg(CanvasNode node) {
    final x = node.x;
    final y = node.y;
    final w = node.width;
    final h = node.height;
    final opacity = node.opacity.clamp(0.0, 1.0);

    switch (node.type) {
      case NodeType.rectangle:
        final p = node.payload is ShapePayload
            ? node.payload as ShapePayload
            : ShapePayload();
        final dashAttr = p.strokeStyle == StrokeStyle.dashed
            ? ' stroke-dasharray="6 4"'
            : p.strokeStyle == StrokeStyle.dotted
            ? ' stroke-dasharray="2 3"'
            : '';
        return '  <rect x="$x" y="$y" width="$w" height="$h" rx="${p.cornerRadius}" fill="${_colorToHex(p.fill)}" stroke="${_colorToHex(p.stroke)}" stroke-width="${p.strokeWidth}"$dashAttr opacity="$opacity" />';

      case NodeType.ellipse:
        final p = node.payload is ShapePayload
            ? node.payload as ShapePayload
            : ShapePayload();
        final cx = x + w / 2;
        final cy = y + h / 2;
        final rx = w / 2;
        final ry = h / 2;
        final dashAttr = p.strokeStyle == StrokeStyle.dashed
            ? ' stroke-dasharray="6 4"'
            : p.strokeStyle == StrokeStyle.dotted
            ? ' stroke-dasharray="2 3"'
            : '';
        if (p.sweepAngle >= 359.999 && p.innerRadiusRatio <= 0) {
          return '  <ellipse cx="$cx" cy="$cy" rx="$rx" ry="$ry" fill="${_colorToHex(p.fill)}" fill-opacity="${p.fillOpacity}" stroke="${_colorToHex(p.stroke)}" stroke-width="${p.strokeWidth}"$dashAttr opacity="$opacity" />';
        }
        Offset point(double angle, double ratio) {
          final radians = (angle - 90.0) * math.pi / 180.0;
          return Offset(
            cx + math.cos(radians) * rx * ratio,
            cy + math.sin(radians) * ry * ratio,
          );
        }
        final startPoint = point(p.startAngle, 1.0);
        final endPoint = point(p.startAngle + p.sweepAngle, 1.0);
        final largeArc = p.sweepAngle > 180 ? 1 : 0;
        final pathData = p.innerRadiusRatio <= 0
            ? 'M $cx $cy L ${startPoint.dx} ${startPoint.dy} A $rx $ry 0 $largeArc 1 ${endPoint.dx} ${endPoint.dy} Z'
            : () {
                final innerEnd = point(
                  p.startAngle + p.sweepAngle,
                  p.innerRadiusRatio,
                );
                final innerStart = point(p.startAngle, p.innerRadiusRatio);
                return 'M ${startPoint.dx} ${startPoint.dy} A $rx $ry 0 $largeArc 1 ${endPoint.dx} ${endPoint.dy} L ${innerEnd.dx} ${innerEnd.dy} A ${rx * p.innerRadiusRatio} ${ry * p.innerRadiusRatio} 0 $largeArc 0 ${innerStart.dx} ${innerStart.dy} Z';
              }();
        return '  <path d="$pathData" fill="${_colorToHex(p.fill)}" fill-opacity="${p.fillOpacity}" stroke="${_colorToHex(p.stroke)}" stroke-width="${p.strokeWidth}"$dashAttr opacity="$opacity" />';

      case NodeType.diamond:
        final p = node.payload is ShapePayload
            ? node.payload as ShapePayload
            : ShapePayload();
        final points =
            '${x + w / 2},$y ${x + w},${y + h / 2} ${x + w / 2},${y + h} $x,${y + h / 2}';
        final dashAttr = p.strokeStyle == StrokeStyle.dashed
            ? ' stroke-dasharray="6 4"'
            : p.strokeStyle == StrokeStyle.dotted
            ? ' stroke-dasharray="2 3"'
            : '';
        return '  <polygon points="$points" fill="${_colorToHex(p.fill)}" fill-opacity="${p.fillOpacity}" stroke="${_colorToHex(p.stroke)}" stroke-width="${p.strokeWidth}"$dashAttr opacity="$opacity" />';

      case NodeType.cylinder:
        final p = node.payload is ShapePayload
            ? node.payload as ShapePayload
            : ShapePayload();
        final capRatio = p.cylinderCapRatio.clamp(0.1, 0.5);
        final ch = (h * capRatio).clamp(8.0, h * 0.45);
        final rx = w / 2;
        final ry = ch / 2;
        final cx = x + rx;
        final topCy = y + ry;
        final botCy = y + h - ry;
        final dashAttr = p.strokeStyle == StrokeStyle.dashed
            ? ' stroke-dasharray="6 4"'
            : p.strokeStyle == StrokeStyle.dotted
            ? ' stroke-dasharray="2 3"'
            : '';
        final bodyPath =
            'M $x $topCy L $x $botCy A $rx $ry 0 0 0 ${x + w} $botCy L ${x + w} $topCy Z';
        return '  <g opacity="$opacity"><path d="$bodyPath" fill="${_colorToHex(p.fill)}" fill-opacity="${p.fillOpacity}" stroke="${_colorToHex(p.stroke)}" stroke-width="${p.strokeWidth}"$dashAttr /><ellipse cx="$cx" cy="$topCy" rx="$rx" ry="$ry" fill="${_colorToHex(p.fill)}" fill-opacity="${p.fillOpacity}" stroke="${_colorToHex(p.stroke)}" stroke-width="${p.strokeWidth}" /></g>';

      case NodeType.parallelogram:
        final p = node.payload is ShapePayload
            ? node.payload as ShapePayload
            : ShapePayload();
        final skew = (p.skewRatio * w).clamp(-w * 0.45, w * 0.45);
        final p1x = x + (skew >= 0 ? skew : 0.0);
        final p1y = y;
        final p2x = x + (skew >= 0 ? w : w + skew);
        final p2y = y;
        final p3x = x + (skew >= 0 ? w - skew : w);
        final p3y = y + h;
        final p4x = x + (skew >= 0 ? 0.0 : -skew);
        final p4y = y + h;

        final dashAttr = p.strokeStyle == StrokeStyle.dashed
            ? ' stroke-dasharray="6,4"'
            : p.strokeStyle == StrokeStyle.dotted
            ? ' stroke-dasharray="2,3"'
            : '';

        final polyPoints = '$p1x,$p1y $p2x,$p2y $p3x,$p3y $p4x,$p4y';

        final labelEl = p.label.isNotEmpty
            ? '<text x="${x + w / 2}" y="${y + h / 2}" fill="${_colorToHex(p.labelColor)}" font-size="${p.labelFontSize}" font-family="sans-serif" font-weight="600" text-anchor="middle" dominant-baseline="middle">${_escapeXml(p.label)}</text>'
            : '';

        return '  <g opacity="$opacity"><polygon points="$polyPoints" fill="${_colorToHex(p.fill)}" fill-opacity="${p.fillOpacity}" stroke="${_colorToHex(p.stroke)}" stroke-width="${p.strokeWidth}"$dashAttr />$labelEl</g>';

      case NodeType.line:
      case NodeType.arrow:
        final p = node.payload is ShapePayload
            ? node.payload as ShapePayload
            : ShapePayload();
        final x1 = x + p.startXRatio * w;
        final y1 = y + p.startYRatio * h;
        final x2 = x + p.endXRatio * w;
        final y2 = y + p.endYRatio * h;

        final dashAttr = p.strokeStyle == StrokeStyle.dashed
            ? ' stroke-dasharray="6,4"'
            : p.strokeStyle == StrokeStyle.dotted
            ? ' stroke-dasharray="2,3"'
            : '';

        final isArrow =
            node.type == NodeType.arrow || p.endMarker == LineMarker.arrow;
        final markerEnd = isArrow ? ' marker-end="url(#arrow)"' : '';
        final markerStart = p.startMarker == LineMarker.arrow
            ? ' marker-start="url(#arrow)"'
            : '';

        String lineContent;
        if (p.lineRouting == LineRouting.orthogonal) {
          final midX = (x1 + x2) / 2;
          lineContent =
              '<path d="M $x1 $y1 L $midX $y1 L $midX $y2 L $x2 $y2" fill="none" stroke="${_colorToHex(p.stroke)}" stroke-width="${p.strokeWidth}"$dashAttr$markerStart$markerEnd />';
        } else if (p.lineRouting == LineRouting.curved) {
          final midX = (x1 + x2) / 2;
          final midY = (y1 + y2) / 2;
          final dx = x2 - x1;
          final dy = y2 - y1;
          final depth = p.curveDepth;
          final cx = midX - dy * depth;
          final cy = midY + dx * depth;
          lineContent =
              '<path d="M $x1 $y1 Q $cx $cy $x2 $y2" fill="none" stroke="${_colorToHex(p.stroke)}" stroke-width="${p.strokeWidth}"$dashAttr$markerStart$markerEnd />';
        } else {
          lineContent =
              '<line x1="$x1" y1="$y1" x2="$x2" y2="$y2" stroke="${_colorToHex(p.stroke)}" stroke-width="${p.strokeWidth}"$dashAttr$markerStart$markerEnd />';
        }

        final labelEl = p.label.isNotEmpty
            ? '<text x="${(x1 + x2) / 2}" y="${(y1 + y2) / 2 - 6}" fill="${_colorToHex(p.labelColor)}" font-size="${p.labelFontSize}" font-family="sans-serif" font-weight="600" text-anchor="middle">${_escapeXml(p.label)}</text>'
            : '';

        return '  <g opacity="$opacity">$lineContent$labelEl</g>';

      case NodeType.text:
        final p = node.payload is TextPayload
            ? node.payload as TextPayload
            : TextPayload();
        return '  <text x="$x" y="${y + p.fontSize}" fill="${_colorToHex(p.color)}" font-size="${p.fontSize}" font-family="sans-serif" opacity="$opacity">${_escapeXml(p.text)}</text>';

      case NodeType.stickyNote:
        final p = node.payload is StickyNotePayload
            ? node.payload as StickyNotePayload
            : StickyNotePayload();
        return '  <g opacity="$opacity"><rect x="$x" y="$y" width="$w" height="$h" rx="4" fill="${_colorToHex(p.backgroundColor)}" /><text x="${x + 10}" y="${y + 24}" fill="${_colorToHex(p.textColor)}" font-size="13" font-family="sans-serif">${_escapeXml(p.text)}</text></g>';

      case NodeType.frame:
        final p = node.payload is FramePayload
            ? node.payload as FramePayload
            : FramePayload();
        return '  <rect x="$x" y="$y" width="$w" height="$h" rx="6" fill="${_colorToHex(p.background)}" stroke="#373A44" stroke-width="1.5" opacity="$opacity" />';

      case NodeType.vectorPath:
        final p = node.payload is VectorPathPayload
            ? node.payload as VectorPathPayload
            : VectorPathPayload();
        if (p.points.isEmpty) return '';
        final pathD = StringBuffer(
          'M ${x + p.points.first.point.dx} ${y + p.points.first.point.dy} ',
        );
        for (int i = 0; i < p.points.length - 1; i++) {
          final p1 = p.points[i];
          final p2 = p.points[i + 1];
          final cp1 = p1.point + p1.handleOut;
          final cp2 = p2.point + p2.handleIn;
          pathD.write(
            'C ${x + cp1.dx} ${y + cp1.dy}, ${x + cp2.dx} ${y + cp2.dy}, ${x + p2.point.dx} ${y + p2.point.dy} ',
          );
        }
        if (p.isClosed && p.points.length > 2) {
          final last = p.points.last;
          final first = p.points.first;
          final cp1 = last.point + last.handleOut;
          final cp2 = first.point + first.handleIn;
          pathD.write(
            'C ${x + cp1.dx} ${y + cp1.dy}, ${x + cp2.dx} ${y + cp2.dy}, ${x + first.point.dx} ${y + first.point.dy} Z',
          );
        }
        final capStr = p.strokeCap.name;
        final joinStr = p.strokeJoin.name;
        final dashStr = p.dashPattern.isNotEmpty
            ? ' stroke-dasharray="${p.dashPattern.join(',')}"'
            : '';
        final fillVal = p.isClosed ? _colorToHex(p.fill) : 'none';
        return '  <path d="$pathD" fill="$fillVal" stroke="${_colorToHex(p.stroke)}" stroke-width="${p.strokeWidth}" stroke-linecap="$capStr" stroke-linejoin="$joinStr"$dashStr opacity="$opacity" />';

      case NodeType.drawing:
        final p = node.payload is DrawingPayload
            ? node.payload as DrawingPayload
            : DrawingPayload();
        if (p.points.length < 2) return '';
        final pathD = StringBuffer(
          'M ${x + p.points.first.dx} ${y + p.points.first.dy} ',
        );
        if (p.isSmoothed && p.points.length > 2) {
          for (int i = 1; i < p.points.length - 1; i++) {
            final p0 = p.points[i];
            final p1 = p.points[i + 1];
            final midX = x + (p0.dx + p1.dx) / 2.0;
            final midY = y + (p0.dy + p1.dy) / 2.0;
            pathD.write('Q ${x + p0.dx} ${y + p0.dy} $midX $midY ');
          }
          final last = p.points.last;
          pathD.write('L ${x + last.dx} ${y + last.dy} ');
        } else {
          for (int i = 1; i < p.points.length; i++) {
            pathD.write('L ${x + p.points[i].dx} ${y + p.points[i].dy} ');
          }
        }
        final strokeCap =
            p.brushType == BrushType.marker ||
                p.brushType == BrushType.highlighter
            ? 'square'
            : 'round';
        final effectiveWidth = p.brushType == BrushType.highlighter
            ? p.strokeWidth * 2.5
            : p.strokeWidth;
        final effectiveAlpha =
            p.brushType == BrushType.highlighter ||
                p.brushType == BrushType.airbrush
            ? opacity * 0.45
            : opacity;
        if (p.cutouts.isNotEmpty) {
          final maskId = 'mask_${node.id}';
          final maskDef = StringBuffer(
            '<mask id="$maskId"><rect width="100%" height="100%" fill="white" />',
          );
          for (final cut in p.cutouts) {
            maskDef.write(
              '<circle cx="${x + cut.position.dx}" cy="${y + cut.position.dy}" r="${cut.radius}" fill="black" />',
            );
          }
          maskDef.write('</mask>');
          return '  <defs>$maskDef</defs><path d="$pathD" fill="none" stroke="${_colorToHex(p.strokeColor)}" stroke-width="$effectiveWidth" stroke-linecap="$strokeCap" opacity="$effectiveAlpha" mask="url(#$maskId)" />';
        }
        return '  <path d="$pathD" fill="none" stroke="${_colorToHex(p.strokeColor)}" stroke-width="$effectiveWidth" stroke-linecap="$strokeCap" opacity="$effectiveAlpha" />';

      case NodeType.sketchCard:
        final sp = node.payload is SketchCardPayload
            ? node.payload as SketchCardPayload
            : SketchCardPayload();
        final cardBuf = StringBuffer();
        cardBuf.write(
          '  <rect x="$x" y="$y" width="$w" height="$h" rx="8" fill="${_colorToHex(sp.backgroundColor)}" stroke="${_colorToHex(sp.strokeColor)}" stroke-width="1.4" opacity="$opacity" />',
        );
        cardBuf.write(
          '  <text x="${x + 10}" y="${y + 18}" fill="${_colorToHex(sp.strokeColor)}" font-size="11" font-weight="bold" font-family="sans-serif">✏ ${_escapeXml(sp.title)}</text>',
        );
        for (final stroke in sp.strokes) {
          if (stroke.isEmpty) continue;
          final pathD = StringBuffer(
            'M ${x + stroke.first.dx} ${y + stroke.first.dy} ',
          );
          for (int i = 1; i < stroke.length; i++) {
            pathD.write('L ${x + stroke[i].dx} ${y + stroke[i].dy} ');
          }
          cardBuf.write(
            '  <path d="$pathD" fill="none" stroke="${_colorToHex(sp.strokeColor)}" stroke-width="${sp.strokeWidth}" stroke-linecap="round" stroke-linejoin="round" opacity="$opacity" />',
          );
        }
        return cardBuf.toString();

      case NodeType.drawingPaper:
        return '  <rect x="$x" y="$y" width="$w" height="$h" rx="0" fill="#FFFFFF" stroke="#94A3B8" stroke-width="1.5" opacity="$opacity" /><text x="${x + 8}" y="${y + 16}" fill="#64748B" font-size="10" font-family="sans-serif">Drawing Paper Studio</text>';

      case NodeType.component:
        final p = node.payload is ComponentPayload
            ? node.payload as ComponentPayload
            : ComponentPayload(
                masterComponentId: node.id,
                componentName: 'Component',
              );
        return '  <rect x="$x" y="$y" width="$w" height="$h" rx="4" fill="#2563EB" stroke="#60A5FA" stroke-width="1.5" opacity="$opacity" /><text x="${x + w / 2}" y="${y + h / 2 + 4}" fill="#FFFFFF" font-size="12" text-anchor="middle" font-family="sans-serif">${_escapeXml(p.componentName)}</text>';

      case NodeType.group:
        final p = node.payload is GroupPayload
            ? node.payload as GroupPayload
            : GroupPayload();
        return '  <rect x="$x" y="$y" width="$w" height="$h" rx="2" fill="none" stroke="#D97706" stroke-width="1" stroke-dasharray="4,4" opacity="$opacity" /><text x="${x + 6}" y="${y - 4}" fill="#D97706" font-size="10" font-family="sans-serif">${_escapeXml(p.name)}</text>';

      case NodeType.model3d:
        final p = node.payload is Model3DPayload
            ? node.payload as Model3DPayload
            : Model3DPayload();
        return '  <g opacity="$opacity"><rect x="$x" y="$y" width="$w" height="$h" rx="8" fill="#151B2B" stroke="#475569" stroke-width="1" /><path d="M ${x + w / 2} ${y + 28} l 28 16 v 32 l -28 16 l -28 -16 v -32 z" fill="none" stroke="#60A5FA" stroke-width="2" /><text x="${x + w / 2}" y="${y + h - 28}" fill="#E2E8F0" font-size="11" text-anchor="middle" font-family="sans-serif">${_escapeXml(p.displayName)}</text><text x="${x + w / 2}" y="${y + h - 12}" fill="#94A3B8" font-size="9" text-anchor="middle" font-family="sans-serif">${_escapeXml(p.fileSizeText)}</text></g>';

      case NodeType.image:
        return '  <rect x="$x" y="$y" width="$w" height="$h" rx="4" fill="#2B2E36" stroke="#373A44" stroke-width="1" opacity="$opacity" /><text x="${x + w / 2}" y="${y + h / 2 + 4}" fill="#9CA3AF" font-size="11" text-anchor="middle" font-family="sans-serif">Image Asset</text>';

      case NodeType.annotatedImage:
        final ap = node.payload is AnnotatedImagePayload
            ? node.payload as AnnotatedImagePayload
            : null;
        final buffer = StringBuffer(
          '  <rect x="$x" y="$y" width="$w" height="$h" rx="4" fill="#1E293B" stroke="#64748B" stroke-width="1" opacity="$opacity" />',
        );
        if (ap != null) {
          // Corner badge placed outside top-right corner
          if (ap.showCornerBadge && ap.pins.isNotEmpty) {
            final unresCount = ap.pins.where((p) => !p.isResolved).length;
            final badgeBg = unresCount > 0 ? '#EC4899' : '#10B981';
            final badgeW = unresCount > 9 ? 48 : 40;
            final bx = x + w - badgeW;
            final by = y - 28;
            buffer.write(
              '  <rect x="$bx" y="$by" width="$badgeW" height="22" rx="11" fill="$badgeBg" />',
            );
            buffer.write(
              '  <text x="${bx + badgeW / 2}" y="${by + 14}" fill="#FFFFFF" font-size="10" font-weight="bold" text-anchor="middle" font-family="sans-serif">${unresCount > 0 ? "PIN $unresCount" : "DONE"}</text>',
            );
          }

          for (int i = 0; i < ap.pins.length; i++) {
            final pin = ap.pins[i];
            final px = x + pin.position.dx;
            final py = y + pin.position.dy;
            final pinHex = pin.isResolved
                ? '#10B981'
                : (pin.status == AnnotationPinStatus.issue
                      ? '#EF4444'
                      : _colorToHex(pin.color));
            buffer.write(
              '  <circle cx="$px" cy="$py" r="12" fill="$pinHex" stroke="#FFFFFF" stroke-width="1.8" />',
            );
            buffer.write(
              '  <text x="$px" y="${py + 4}" fill="#FFFFFF" font-size="11" font-weight="bold" text-anchor="middle" font-family="sans-serif">${pin.isResolved ? "✓" : "${i + 1}"}</text>',
            );
          }
        }
        return buffer.toString();

      default:
        return '  <rect x="$x" y="$y" width="$w" height="$h" rx="4" fill="#22242A" stroke="#373A44" stroke-width="1" opacity="$opacity" /><text x="${x + w / 2}" y="${y + h / 2 + 4}" fill="#E2E8F0" font-size="11" text-anchor="middle" font-family="sans-serif">${node.type.name.toUpperCase()}</text>';
    }
  }

  static String _colorToHex(Color color) {
    return '#${color.toARGB32().toRadixString(16).padLeft(8, '0').substring(2)}';
  }

  static String _escapeXml(String input) {
    return input
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&apos;');
  }
}
