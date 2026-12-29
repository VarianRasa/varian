import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/vector_path_payload.dart';
import 'package:varian/features/canvas/domain/shape_boolean_engine.dart';
import 'package:varian/features/canvas/domain/vector_path_editing.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';

void main() {
  group('Figma Shape-to-Vector & Boolean Engine (Pillar 3)', () {
    test(
      'supportsBooleanNode accepts closed shapes & vectors and rejects lines/frames/text',
      () {
        final rect = CanvasNode(
          id: 'r',
          type: NodeType.rectangle,
          x: 0,
          y: 0,
          width: 100,
          height: 100,
          payload: ShapePayload(),
        );
        final ellipse = CanvasNode(
          id: 'e',
          type: NodeType.ellipse,
          x: 0,
          y: 0,
          width: 100,
          height: 100,
          payload: ShapePayload(),
        );
        final line = CanvasNode(
          id: 'l',
          type: NodeType.line,
          x: 0,
          y: 0,
          width: 100,
          height: 10,
          payload: ShapePayload(),
        );
        final frame = CanvasNode(
          id: 'f',
          type: NodeType.frame,
          x: 0,
          y: 0,
          width: 200,
          height: 200,
          payload: FramePayload(),
        );
        expect(ShapeBooleanEngine.supportsBooleanNode(rect), isTrue);
        expect(ShapeBooleanEngine.supportsBooleanNode(ellipse), isTrue);
        expect(ShapeBooleanEngine.supportsBooleanNode(line), isFalse);
        expect(ShapeBooleanEngine.supportsBooleanNode(frame), isFalse);
      },
    );

    test('flattenToVectorNode converts rounded and rotated shapes cleanly', () {
      final rect = CanvasNode(
        id: 'r1',
        type: NodeType.rectangle,
        x: 50,
        y: 60,
        width: 120,
        height: 80,
        rotation: math.pi / 4,
        payload: ShapePayload(
          fill: const Color(0xFF2563EB),
          stroke: const Color(0xFF0F172A),
          strokeWidth: 3,
          cornerRadius: 12,
        ),
      );

      final vec = ShapeBooleanEngine.flattenToVectorNode(rect);
      expect(vec, isNotNull);
      expect(vec!.type, NodeType.vectorPath);
      expect(vec.rotation, 0.0);
      expect(vec.width, greaterThan(120.0));
      final vp = vec.payload as VectorPathPayload;
      expect(vp.fill.toARGB32(), const Color(0xFF2563EB).toARGB32());
      expect(vp.strokeWidth, 3.0);
      expect(vp.points.length, greaterThanOrEqualTo(4));
    });

    test(
      'booleanCombineNodes supports Union, Subtract, Intersect, Exclude across 2+ shapes',
      () {
        final rect = CanvasNode(
          id: 's1',
          type: NodeType.rectangle,
          x: 0,
          y: 0,
          width: 100,
          height: 100,
          zIndex: 1,
          payload: ShapePayload(fill: const Color(0xFF2563EB)),
        );
        final circle = CanvasNode(
          id: 's2',
          type: NodeType.ellipse,
          x: 50,
          y: 0,
          width: 100,
          height: 100,
          zIndex: 2,
          payload: ShapePayload(fill: const Color(0xFF10B981)),
        );
        final diamond = CanvasNode(
          id: 's3',
          type: NodeType.diamond,
          x: 25,
          y: 50,
          width: 100,
          height: 100,
          zIndex: 3,
          payload: ShapePayload(fill: const Color(0xFFF59E0B)),
        );

        // Union spans 0..150 x 0..100
        final unionNode = ShapeBooleanEngine.booleanCombineNodes([
          rect,
          circle,
        ], VectorBooleanOperation.union);
        expect(unionNode, isNotNull);
        expect(unionNode!.width, closeTo(150.0, 2.0));
        expect(unionNode.height, closeTo(100.0, 2.0));

        // Intersect spans 50..100 x 0..100
        final intersectNode = ShapeBooleanEngine.booleanCombineNodes([
          rect,
          circle,
        ], VectorBooleanOperation.intersect);
        expect(intersectNode, isNotNull);
        expect(intersectNode!.x, closeTo(50.0, 2.0));
        expect(intersectNode.width, closeTo(50.0, 2.0));

        // Subtract cuts circle out of rect -> inherits base rect fill
        final subNode = ShapeBooleanEngine.booleanCombineNodes([
          rect,
          circle,
        ], VectorBooleanOperation.difference);
        expect(subNode, isNotNull);
        expect(
          (subNode!.payload as VectorPathPayload).fill.toARGB32(),
          const Color(0xFF2563EB).toARGB32(),
        );

        // Exclude produces multi-contour or combined bounds 0..150
        final xorNode = ShapeBooleanEngine.booleanCombineNodes([
          rect,
          circle,
        ], VectorBooleanOperation.xor);
        expect(xorNode, isNotNull);
        expect(xorNode!.width, closeTo(150.0, 2.0));

        // 3-shape Union spans 0..150 x 0..150
        final tripleUnion = ShapeBooleanEngine.booleanCombineNodes([
          rect,
          circle,
          diamond,
        ], VectorBooleanOperation.union);
        expect(tripleUnion, isNotNull);
        expect(tripleUnion!.height, closeTo(150.0, 2.0));

        // Non-overlapping Intersect returns null
        final farRect = rect.copyWith(id: 'far', x: 500, y: 500);
        expect(
          ShapeBooleanEngine.booleanCombineNodes([
            rect,
            farRect,
          ], VectorBooleanOperation.intersect),
          isNull,
        );
      },
    );

    test(
      'DocumentNodesNotifier booleanCombineShapeNodes and flattenShapesToVector work atomically',
      () {
        final container = ProviderContainer();
        addTearDown(container.dispose);
        final notifier = container.read(documentNodesProvider.notifier);

        final rect = CanvasNode(
          id: 'b1',
          type: NodeType.rectangle,
          x: 0,
          y: 0,
          width: 100,
          height: 100,
          zIndex: 1,
          payload: ShapePayload(fill: const Color(0xFF2563EB)),
        );
        final circle = CanvasNode(
          id: 'b2',
          type: NodeType.ellipse,
          x: 40,
          y: 0,
          width: 100,
          height: 100,
          zIndex: 2,
          payload: ShapePayload(fill: const Color(0xFFEC4899)),
        );
        notifier.setNodes([rect, circle]);

        final newId = notifier.booleanCombineShapeNodes([
          'b1',
          'b2',
        ], VectorBooleanOperation.union);
        expect(newId, isNotNull);
        final nodes = container.read(documentNodesProvider);
        expect(nodes.length, 1);
        expect(nodes.single.type, NodeType.vectorPath);

        // Flatten a single shape
        notifier.setNodes([rect]);
        final flattenedIds = notifier.flattenShapesToVector(['b1']);
        expect(flattenedIds, ['b1']);
        expect(
          container.read(documentNodesProvider).single.type,
          NodeType.vectorPath,
        );
      },
    );
  });
}
