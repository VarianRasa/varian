import 'dart:ui';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/connector_edge.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/utils/connector_router.dart';
import 'package:varian/features/canvas/utils/snap_engine.dart';

void main() {
  group('Connector & Snapping Engine Tests', () {
    test('Anchor points calculated properly', () {
      final node = CanvasNode(
        id: 'test_node',
        type: NodeType.rectangle,
        x: 100,
        y: 100,
        width: 200,
        height: 100,
        payload: ShapePayload(),
      );

      expect(
        ConnectorRouter.getAnchorPoint(node, AnchorPosition.top),
        const Offset(200, 100),
      );
      expect(
        ConnectorRouter.getAnchorPoint(node, AnchorPosition.right),
        const Offset(300, 150),
      );
      expect(
        ConnectorRouter.getAnchorPoint(node, AnchorPosition.bottom),
        const Offset(200, 200),
      );
      expect(
        ConnectorRouter.getAnchorPoint(node, AnchorPosition.left),
        const Offset(100, 150),
      );
    });

    test('Magnetic snap detects aligned edges within threshold', () {
      final node1 = CanvasNode(
        id: 'node1',
        type: NodeType.rectangle,
        x: 100,
        y: 100,
        width: 100,
        height: 100,
        payload: ShapePayload(),
      );

      final snapResult = SnapEngine.calculateSnap(
        targetRect: const Rect.fromLTWH(103, 250, 100, 100),
        otherNodes: [node1],
      );

      expect(snapResult.dx, -3.0);
      expect(snapResult.guides.length, 1);
      expect(snapResult.guides.first.isVertical, true);
    });
  });
}
