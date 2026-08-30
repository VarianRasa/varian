import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/connector_edge.dart';
import 'package:varian/domain/models/document.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/utils/hit_tester.dart';
import 'package:varian/features/export/export_service.dart';

void main() {
  group('Smart Connector Edge Selection and Advanced Styling Tests', () {
    test('serializes strokeStyle, markers, isAnimated, and routing', () {
      const edge = CanvasEdge(
        id: 'edge-123',
        sourceNodeId: 'node-1',
        sourceAnchor: AnchorPosition.right,
        targetNodeId: 'node-2',
        targetAnchor: AnchorPosition.left,
        routing: ConnectorRouting.curved,
        strokeColor: Color(0xFF10B981),
        strokeWidth: 3.5,
        strokeStyle: StrokeStyle.dashed,
        startMarker: LineMarker.circle,
        endMarker: LineMarker.diamond,
        isAnimated: true,
        label: 'HTTP Payload',
      );

      final json = edge.toJson();
      final restored = CanvasEdge.fromJson(json);

      expect(restored.id, 'edge-123');
      expect(restored.sourceNodeId, 'node-1');
      expect(restored.targetNodeId, 'node-2');
      expect(restored.routing, ConnectorRouting.curved);
      expect(restored.strokeColor, const Color(0xFF10B981));
      expect(restored.strokeWidth, 3.5);
      expect(restored.strokeStyle, StrokeStyle.dashed);
      expect(restored.startMarker, LineMarker.circle);
      expect(restored.endMarker, LineMarker.diamond);
      expect(restored.isAnimated, isTrue);
      expect(restored.label, 'HTTP Payload');
    });

    test('hits test edge successfully when clicking on its routed path', () {
      final node1 = CanvasNode(
        id: 'n1',
        type: NodeType.rectangle,
        x: 100,
        y: 100,
        width: 100,
        height: 100,
        payload: ShapePayload(),
      );
      final node2 = CanvasNode(
        id: 'n2',
        type: NodeType.rectangle,
        x: 400,
        y: 100,
        width: 100,
        height: 100,
        payload: ShapePayload(),
      );

      // Start is at right anchor (200, 150), End is at left anchor (400, 150)
      const edge = CanvasEdge(
        id: 'e1',
        sourceNodeId: 'n1',
        sourceAnchor: AnchorPosition.right,
        targetNodeId: 'n2',
        targetAnchor: AnchorPosition.left,
        routing: ConnectorRouting.straight,
      );

      final nodeMap = {'n1': node1, 'n2': node2};

      // Click exactly at the middle of the edge (300, 150)
      final hit = CanvasHitTester.hitTestEdge(
        [edge],
        nodeMap,
        const Offset(300, 150),
        tolerance: 8.0,
      );
      expect(hit, isNotNull);
      expect(hit!.id, 'e1');

      // Click far away
      final miss = CanvasHitTester.hitTestEdge(
        [edge],
        nodeMap,
        const Offset(300, 400),
        tolerance: 8.0,
      );
      expect(miss, isNull);
    });

    test('exports edge with accurate routing and dashed style in SVG', () {
      final node1 = CanvasNode(
        id: 'n1',
        type: NodeType.rectangle,
        x: 0,
        y: 0,
        width: 100,
        height: 100,
        payload: ShapePayload(),
      );
      final node2 = CanvasNode(
        id: 'n2',
        type: NodeType.rectangle,
        x: 300,
        y: 200,
        width: 100,
        height: 100,
        payload: ShapePayload(),
      );

      const edge = CanvasEdge(
        id: 'e1',
        sourceNodeId: 'n1',
        sourceAnchor: AnchorPosition.bottom, // (50, 100)
        targetNodeId: 'n2',
        targetAnchor: AnchorPosition.top, // (350, 200)
        routing: ConnectorRouting.orthogonal,
        strokeStyle: StrokeStyle.dashed,
        strokeWidth: 2.0,
        endMarker: LineMarker.arrow,
        label: 'Connects',
      );

      final doc = CanvasDocument(
        projectId: 'edge-svg-test',
        updatedAt: DateTime(2026),
        nodes: [node1, node2],
        edges: [edge],
      );

      final svg = ExportService.exportVectorSvg(doc);

      expect(svg, contains('stroke-dasharray="6,4"'));
      expect(svg, contains('marker-end="url(#arrow)"'));
      expect(svg, contains('Connects'));
    });
  });
}
