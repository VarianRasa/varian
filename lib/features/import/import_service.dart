import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import '../../domain/models/connector_edge.dart';
import '../../domain/models/document.dart';
import '../../domain/models/node.dart';
import '../../domain/models/node_payload.dart';

class ImportResult {
  final List<CanvasNode> nodes;
  final List<CanvasEdge> edges;
  final String? error;

  ImportResult({this.nodes = const [], this.edges = const [], this.error});

  bool get isSuccess => error == null;
}

class ImportService {
  static ImportResult importFromJson(String rawJson) {
    try {
      final decoded = jsonDecode(rawJson) as Map<String, dynamic>;
      final doc = CanvasDocument.fromJson(decoded);
      return ImportResult(nodes: doc.nodes, edges: doc.edges);
    } catch (e) {
      return ImportResult(error: 'Invalid Canvas Document JSON: $e');
    }
  }

  static ImportResult importFromMermaid(String mermaidCode) {
    try {
      final lines = mermaidCode.split('\n');
      final Map<String, CanvasNode> nodeMap = {};
      final List<CanvasEdge> edges = [];

      int currentRow = 0;
      int currentCol = 0;
      const double startX = 80.0;
      const double startY = 80.0;
      const double colSpacing = 190.0;
      const double rowSpacing = 140.0;

      for (final rawLine in lines) {
        final line = rawLine.trim();
        if (line.isEmpty ||
            line.startsWith('graph') ||
            line.startsWith('flowchart') ||
            line.startsWith('%%')) {
          continue;
        }

        // Match arrows: A[Label] --> B{Label} or A -->|Text| B
        if (line.contains('-->') || line.contains('---')) {
          final edgeParts = _parseMermaidEdge(line);
          if (edgeParts != null) {
            final sourceNode = _getOrCreateNode(
              edgeParts.sourceId,
              edgeParts.sourceLabel,
              edgeParts.sourceType,
              nodeMap,
              startX + currentCol * colSpacing,
              startY + currentRow * rowSpacing,
            );

            final targetNode = _getOrCreateNode(
              edgeParts.targetId,
              edgeParts.targetLabel,
              edgeParts.targetType,
              nodeMap,
              startX + (currentCol + 1) * colSpacing,
              startY + (currentRow + 1) * rowSpacing,
            );

            edges.add(
              CanvasEdge(
                id: const Uuid().v4(),
                sourceNodeId: sourceNode.id,
                targetNodeId: targetNode.id,
                sourceAnchor: AnchorPosition.bottom,
                targetAnchor: AnchorPosition.top,
                label: edgeParts.edgeLabel,
              ),
            );

            currentRow++;
            if (currentRow > 4) {
              currentRow = 0;
              currentCol += 2;
            }
          }
        } else {
          // Standalone Node definition e.g. A[Start Step]
          final nodeInfo = _parseNodeDefinition(line);
          if (nodeInfo != null) {
            _getOrCreateNode(
              nodeInfo.id,
              nodeInfo.label,
              nodeInfo.type,
              nodeMap,
              startX + currentCol * colSpacing,
              startY + currentRow * rowSpacing,
            );
            currentRow++;
          }
        }
      }

      return ImportResult(nodes: nodeMap.values.toList(), edges: edges);
    } catch (e) {
      return ImportResult(error: 'Failed to parse Mermaid diagram: $e');
    }
  }

  /// Parses standard Draw.io XML or mxGraphModel XML into CanvasNodes & CanvasEdges
  static ImportResult importFromDrawioXml(String xmlString) {
    try {
      final List<CanvasNode> nodes = [];
      final List<CanvasEdge> edges = [];
      final Map<String, CanvasNode> nodeById = {};

      // Match mxCell elements with attributes
      // e.g. <mxCell id="2" value="Start" style="shape=ellipse;..." vertex="1" parent="1">
      //        <mxGeometry x="120" y="80" width="100" height="60" as="geometry"/>
      //      </mxCell>
      // or edge: <mxCell id="3" value="Label" edge="1" source="2" target="4" parent="1">...

      final cellRegex = RegExp(
        r'<mxCell\s+([^>]*?)(?:/>|>(.*?)</mxCell>)',
        dotAll: true,
      );
      final cellMatches = cellRegex.allMatches(xmlString);

      for (final match in cellMatches) {
        final attrStr = match.group(1) ?? '';
        final innerXml = match.group(2) ?? '';

        final id = _extractXmlAttr(attrStr, 'id');
        if (id == null || id == '0' || id == '1') {
          continue; // Root / Default parent layers
        }

        final value = _extractXmlAttr(attrStr, 'value') ?? '';
        final style = _extractXmlAttr(attrStr, 'style') ?? '';
        final isVertex =
            _extractXmlAttr(attrStr, 'vertex') == '1' ||
            attrStr.contains('vertex="1"');
        final isEdge =
            _extractXmlAttr(attrStr, 'edge') == '1' ||
            attrStr.contains('edge="1"');

        if (isVertex) {
          // Parse Geometry
          final geomRegex = RegExp(r'<mxGeometry\s+([^>]*?)/?>');
          final geomMatch = geomRegex.firstMatch(
            innerXml.isNotEmpty ? innerXml : attrStr,
          );
          final geomAttrs = geomMatch?.group(1) ?? '';

          final x =
              double.tryParse(_extractXmlAttr(geomAttrs, 'x') ?? '100') ??
              100.0;
          final y =
              double.tryParse(_extractXmlAttr(geomAttrs, 'y') ?? '100') ??
              100.0;
          final width =
              double.tryParse(_extractXmlAttr(geomAttrs, 'width') ?? '120') ??
              120.0;
          final height =
              double.tryParse(_extractXmlAttr(geomAttrs, 'height') ?? '60') ??
              60.0;

          NodeType nodeType = NodeType.rectangle;
          NodePayload payload;

          if (style.contains('rhombus') ||
              style.contains('shape=rhombus') ||
              style.contains('diamond')) {
            nodeType = NodeType.diamond;
            payload = ShapePayload(
              fill: const Color(0xFFD97706),
              stroke: const Color(0xFFFBBF24),
              strokeWidth: 2,
            );
          } else if (style.contains('ellipse') || style.contains('circle')) {
            nodeType = NodeType.ellipse;
            payload = ShapePayload(
              fill: const Color(0xFF10B981),
              stroke: const Color(0xFF34D399),
              strokeWidth: 2,
            );
          } else if (style.contains('cylinder')) {
            nodeType = NodeType.cylinder;
            payload = ShapePayload(
              fill: const Color(0xFF3B82F6),
              stroke: const Color(0xFF60A5FA),
              strokeWidth: 2,
            );
          } else if (style.contains('swimlane') || style.contains('frame')) {
            nodeType = NodeType.frame;
            payload = FramePayload(
              name: value.isNotEmpty ? value : 'Draw.io Frame',
            );
          } else if (style.contains('sticky') ||
              style.contains('note') ||
              style.contains('shape=note')) {
            nodeType = NodeType.stickyNote;
            payload = StickyNotePayload(
              text: value.isNotEmpty ? value : 'Note',
            );
          } else {
            nodeType = NodeType.rectangle;
            payload = TextPayload(
              text: value.isNotEmpty ? value : 'Process',
              fontSize: 13,
              color: Colors.white,
            );
          }

          final node = CanvasNode(
            id: id,
            type: nodeType,
            x: x,
            y: y,
            width: width,
            height: height,
            payload: payload,
          );

          nodes.add(node);
          nodeById[id] = node;
        } else if (isEdge) {
          final sourceId = _extractXmlAttr(attrStr, 'source');
          final targetId = _extractXmlAttr(attrStr, 'target');

          if (sourceId != null && targetId != null) {
            edges.add(
              CanvasEdge(
                id: id,
                sourceNodeId: sourceId,
                targetNodeId: targetId,
                sourceAnchor: AnchorPosition.right,
                targetAnchor: AnchorPosition.left,
                label: value.isNotEmpty ? value : null,
                strokeColor: const Color(0xFF94A3B8),
              ),
            );
          }
        }
      }

      if (nodes.isEmpty && edges.isEmpty) {
        return ImportResult(
          error: 'No valid Draw.io mxCell nodes found in XML.',
        );
      }

      return ImportResult(nodes: nodes, edges: edges);
    } catch (e) {
      return ImportResult(error: 'Failed to parse Draw.io XML: $e');
    }
  }

  /// Parses PlantUML activity / state diagram into CanvasNodes & CanvasEdges
  static ImportResult importFromPlantUml(String pumlCode) {
    try {
      final lines = pumlCode.split('\n');
      final Map<String, CanvasNode> nodeMap = {};
      final List<CanvasEdge> edges = [];

      int row = 0;
      int col = 0;
      const double startX = 100.0;
      const double startY = 100.0;
      const double colSpacing = 200.0;
      const double rowSpacing = 140.0;

      for (final rawLine in lines) {
        final line = rawLine.trim();
        if (line.isEmpty ||
            line.startsWith('@start') ||
            line.startsWith('@end') ||
            line.startsWith("'")) {
          continue;
        }

        // Match arrows: node1 -> node2 : label or node1 --> node2
        final arrowRegex = RegExp(
          r'^([a-zA-Z0-9_]+)\s*(?:->|-->)\s*([a-zA-Z0-9_]+)(?:\s*:\s*(.*))?$',
        );
        final arrowMatch = arrowRegex.firstMatch(line);
        if (arrowMatch != null) {
          final srcId = arrowMatch.group(1)!;
          final tgtId = arrowMatch.group(2)!;
          final label = arrowMatch.group(3)?.trim();

          final srcNode = _getOrCreateNode(
            srcId,
            srcId,
            NodeType.rectangle,
            nodeMap,
            startX + col * colSpacing,
            startY + row * rowSpacing,
          );

          final tgtNode = _getOrCreateNode(
            tgtId,
            tgtId,
            NodeType.rectangle,
            nodeMap,
            startX + (col + 1) * colSpacing,
            startY + (row + 1) * rowSpacing,
          );

          edges.add(
            CanvasEdge(
              id: const Uuid().v4(),
              sourceNodeId: srcNode.id,
              targetNodeId: tgtNode.id,
              sourceAnchor: AnchorPosition.bottom,
              targetAnchor: AnchorPosition.top,
              label: (label != null && label.isNotEmpty) ? label : null,
            ),
          );

          row++;
          if (row > 5) {
            row = 0;
            col += 2;
          }
        } else {
          // Match state/class/component e.g. state "State Name" as S1 or class ClassName
          final declRegex = RegExp(
            r'^(?:state|class|node|participant|component)\s+"?(.*?)"?\s+as\s+([a-zA-Z0-9_]+)$',
          );
          final declMatch = declRegex.firstMatch(line);
          if (declMatch != null) {
            final label = declMatch.group(1)!;
            final id = declMatch.group(2)!;
            _getOrCreateNode(
              id,
              label,
              NodeType.rectangle,
              nodeMap,
              startX + col * colSpacing,
              startY + row * rowSpacing,
            );
            row++;
          }
        }
      }

      if (nodeMap.isEmpty) {
        return ImportResult(error: 'No valid PlantUML elements identified.');
      }

      return ImportResult(nodes: nodeMap.values.toList(), edges: edges);
    } catch (e) {
      return ImportResult(error: 'Failed to parse PlantUML: $e');
    }
  }

  static String? _extractXmlAttr(String attrStr, String attrName) {
    final regex = RegExp('$attrName="([^"]*)"');
    final match = regex.firstMatch(attrStr);
    return match?.group(1);
  }

  static CanvasNode _getOrCreateNode(
    String id,
    String? label,
    NodeType type,
    Map<String, CanvasNode> map,
    double x,
    double y,
  ) {
    if (map.containsKey(id)) return map[id]!;

    final actualLabel = (label == null || label.isEmpty) ? id : label;
    CanvasNode node;

    switch (type) {
      case NodeType.diamond:
        node = CanvasNode(
          id: id,
          type: NodeType.diamond,
          x: x,
          y: y,
          width: 140,
          height: 90,
          payload: ShapePayload(
            fill: const Color(0xFFD97706),
            stroke: const Color(0xFFFBBF24),
          ),
        );
        break;

      case NodeType.ellipse:
        node = CanvasNode(
          id: id,
          type: NodeType.ellipse,
          x: x,
          y: y,
          width: 130,
          height: 65,
          payload: ShapePayload(
            fill: const Color(0xFF10B981),
            stroke: const Color(0xFF34D399),
          ),
        );
        break;

      default:
        node = CanvasNode(
          id: id,
          type: NodeType.rectangle,
          x: x,
          y: y,
          width: 140,
          height: 70,
          payload: TextPayload(
            text: actualLabel,
            fontSize: 13,
            color: Colors.white,
          ),
        );
        break;
    }

    map[id] = node;
    return node;
  }

  static _MermaidEdgeInfo? _parseMermaidEdge(String line) {
    final arrowRegex = RegExp(r'(.*?)(?:-->|---)(?:\|(.*?)\|)?(.*)');
    final match = arrowRegex.firstMatch(line);
    if (match == null) return null;

    final rawLeft = match.group(1)?.trim() ?? '';
    final edgeLabel = match.group(2)?.trim();
    final rawRight = match.group(3)?.trim() ?? '';

    final leftNode = _parseNodeDefinition(rawLeft);
    final rightNode = _parseNodeDefinition(rawRight);

    if (leftNode == null || rightNode == null) return null;

    return _MermaidEdgeInfo(
      sourceId: leftNode.id,
      sourceLabel: leftNode.label,
      sourceType: leftNode.type,
      targetId: rightNode.id,
      targetLabel: rightNode.label,
      targetType: rightNode.type,
      edgeLabel: edgeLabel,
    );
  }

  static _MermaidNodeInfo? _parseNodeDefinition(String str) {
    final s = str.trim();
    if (s.isEmpty) return null;

    // Diamond: id{Label}
    final diamondMatch = RegExp(r'^([a-zA-Z0-9_]+)\{(.*?)\}$').firstMatch(s);
    if (diamondMatch != null) {
      return _MermaidNodeInfo(
        id: diamondMatch.group(1)!,
        label: diamondMatch.group(2)!,
        type: NodeType.diamond,
      );
    }

    // Circle/Rounded: id(Label)
    final circleMatch = RegExp(r'^([a-zA-Z0-9_]+)\((.*?)\)$').firstMatch(s);
    if (circleMatch != null) {
      return _MermaidNodeInfo(
        id: circleMatch.group(1)!,
        label: circleMatch.group(2)!,
        type: NodeType.ellipse,
      );
    }

    // Square: id[Label]
    final squareMatch = RegExp(r'^([a-zA-Z0-9_]+)\[(.*?)\]$').firstMatch(s);
    if (squareMatch != null) {
      return _MermaidNodeInfo(
        id: squareMatch.group(1)!,
        label: squareMatch.group(2)!,
        type: NodeType.rectangle,
      );
    }

    // Plain ID
    final plainId = RegExp(r'^[a-zA-Z0-9_]+$').firstMatch(s);
    if (plainId != null) {
      return _MermaidNodeInfo(id: s, label: s, type: NodeType.rectangle);
    }

    return null;
  }
}

class _MermaidNodeInfo {
  final String id;
  final String label;
  final NodeType type;

  _MermaidNodeInfo({required this.id, required this.label, required this.type});
}

class _MermaidEdgeInfo {
  final String sourceId;
  final String? sourceLabel;
  final NodeType sourceType;
  final String targetId;
  final String? targetLabel;
  final NodeType targetType;
  final String? edgeLabel;

  _MermaidEdgeInfo({
    required this.sourceId,
    this.sourceLabel,
    required this.sourceType,
    required this.targetId,
    this.targetLabel,
    required this.targetType,
    this.edgeLabel,
  });
}
