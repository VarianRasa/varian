import 'dart:ui';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/utils/hit_tester.dart';

void main() {
  group('CanvasHitTester Tests', () {
    final node1 = CanvasNode(
      id: '1',
      type: NodeType.rectangle,
      x: 100,
      y: 100,
      width: 100,
      height: 100,
      zIndex: 1,
      payload: ShapePayload(),
    );

    final node2 = CanvasNode(
      id: '2',
      type: NodeType.rectangle,
      x: 150,
      y: 150,
      width: 100,
      height: 100,
      zIndex: 2,
      payload: ShapePayload(),
    );

    test('Hit test single point returns topmost z-index node', () {
      final hit = CanvasHitTester.hitTest([
        node1,
        node2,
      ], const Offset(160, 160));
      expect(hit, isNotNull);
      expect(hit!.id, '2');
    });

    test('Hit test outside returns null', () {
      final hit = CanvasHitTester.hitTest([
        node1,
        node2,
      ], const Offset(500, 500));
      expect(hit, isNull);
    });

    test('Hit test marquee selects intersecting nodes', () {
      final hits = CanvasHitTester.hitTestMarquee([
        node1,
        node2,
      ], const Rect.fromLTWH(50, 50, 250, 250));
      expect(hits.length, 2);
    });
  });
}
