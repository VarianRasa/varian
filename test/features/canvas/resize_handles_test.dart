import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/vector_path_payload.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/utils/hit_tester.dart';

void main() {
  group('Interactive Resize Handles & Scaling Tests', () {
    test(
      'CanvasHitTester detects resize handles correctly on selected nodes',
      () {
        final node = CanvasNode(
          id: 'node_1',
          type: NodeType.rectangle,
          x: 100,
          y: 100,
          width: 200,
          height: 150,
          payload: ShapePayload(),
        );

        final nodes = [node];
        final selectedIds = {'node_1'};

        // Test topLeft handle at (100, 100)
        final hitTopLeft = CanvasHitTester.hitTestHandle(
          nodes,
          selectedIds,
          const Offset(102, 101),
          1.0,
        );
        expect(hitTopLeft, isNotNull);
        expect(hitTopLeft!.$1, 'node_1');
        expect(hitTopLeft.$2, ResizeHandle.topLeft);

        // Test bottomRight handle at (300, 250)
        final hitBottomRight = CanvasHitTester.hitTestHandle(
          nodes,
          selectedIds,
          const Offset(299, 249),
          1.0,
        );
        expect(hitBottomRight, isNotNull);
        expect(hitBottomRight!.$1, 'node_1');
        expect(hitBottomRight.$2, ResizeHandle.bottomRight);

        // Test middle of node (should not trigger handle)
        final hitCenter = CanvasHitTester.hitTestHandle(
          nodes,
          selectedIds,
          const Offset(200, 175),
          1.0,
        );
        expect(hitCenter, isNull);
      },
    );

    test('Resizing updates node dimensions and scales vector paths', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final initialVectorNode = CanvasNode(
        id: 'vec_1',
        type: NodeType.vectorPath,
        x: 100,
        y: 100,
        width: 100,
        height: 100,
        payload: VectorPathPayload(
          points: const [
            BezierPoint(point: Offset(0, 0)),
            BezierPoint(point: Offset(100, 100)),
          ],
        ),
      );

      container.read(documentNodesProvider.notifier).addNode(initialVectorNode);

      const double scaleX = 2.0; // W = 200
      const double scaleY = 2.0; // H = 200

      final vp = initialVectorNode.payload as VectorPathPayload;
      final scaledPoints = vp.points
          .map(
            (bp) => BezierPoint(
              point: Offset(bp.point.dx * scaleX, bp.point.dy * scaleY),
            ),
          )
          .toList();

      final updated = initialVectorNode.copyWith(
        width: 200,
        height: 200,
        payload: vp.copyWith(points: scaledPoints),
      );

      container.read(documentNodesProvider.notifier).updateNode(updated);

      final nodes = container.read(documentNodesProvider);
      expect(nodes.first.width, 200.0);
      expect(nodes.first.height, 200.0);
      final updatedPayload = nodes.first.payload as VectorPathPayload;
      expect(updatedPayload.points.last.point.dx, 200.0);
      expect(updatedPayload.points.last.point.dy, 200.0);
    });
  });
}
