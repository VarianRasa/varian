import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/features/canvas/utils/mind_map_layout_engine.dart';

void main() {
  test('Tab creates a child and Enter creates a sibling action', () {
    expect(mindMapKeyAction(LogicalKeyboardKey.tab), MindMapKeyAction.addChild);
    expect(
      mindMapKeyAction(LogicalKeyboardKey.enter),
      MindMapKeyAction.addSibling,
    );
    expect(mindMapKeyAction(LogicalKeyboardKey.escape), isNull);
  });

  test('mind map payload round trips through the node contract', () {
    final node = CanvasNode(
      id: 'child',
      type: NodeType.mindMap,
      x: 0,
      y: 0,
      width: 140,
      height: 48,
      payload: MindMapPayload(text: 'Detail', parentNodeId: 'root', order: 2),
    );
    final restored = CanvasNode.fromJson(node.toJson());
    expect(restored.payload, isA<MindMapPayload>());
    expect((restored.payload as MindMapPayload).text, 'Detail');
    expect((restored.payload as MindMapPayload).parentNodeId, 'root');
    expect((restored.payload as MindMapPayload).order, 2);
  });

  test('malformed payload values fall back to safe defaults', () {
    final payload = MindMapPayload.fromJson({
      'text': 42,
      'parentNodeId': false,
      'order': 'second',
      'hotspotTargetFrameId': [],
    });

    expect(payload.text, isEmpty);
    expect(payload.parentNodeId, isNull);
    expect(payload.order, 0);
    expect(payload.hotspotTargetFrameId, isNull);
  });

  test(
    'layout places sibling branches deterministically and reflows on insert',
    () {
      CanvasNode node(String id, String? parent, int order) => CanvasNode(
        id: id,
        type: NodeType.mindMap,
        x: 0,
        y: 0,
        width: 140,
        height: 48,
        payload: MindMapPayload(text: id, parentNodeId: parent, order: order),
      );
      final engine = MindMapLayoutEngine();
      final initial = engine.layout([
        node('r', null, 0),
        node('a', 'r', 0),
        node('b', 'r', 1),
      ]);
      final inserted = engine.layout([
        node('r', null, 0),
        node('a', 'r', 0),
        node('b', 'r', 1),
        node('c', 'r', 2),
      ]);
      expect(initial['a']!.dy, lessThan(initial['b']!.dy));
      expect(inserted['a']!.dy, lessThan(initial['a']!.dy));
      expect(inserted['c']!.dx, inserted['a']!.dx);
      expect(
        engine.layout([
          node('r', null, 0),
          node('a', 'r', 0),
          node('b', 'r', 1),
        ]),
        initial,
      );
    },
  );

  test(
    'connectors preserve parent-child relationships with curved routing',
    () {
      final nodes = [
        CanvasNode(
          id: 'root',
          type: NodeType.mindMap,
          x: 0,
          y: 0,
          width: 100,
          height: 40,
          payload: MindMapPayload(text: 'Root'),
        ),
        CanvasNode(
          id: 'child',
          type: NodeType.mindMap,
          x: 0,
          y: 0,
          width: 100,
          height: 40,
          payload: MindMapPayload(text: 'Child', parentNodeId: 'root'),
        ),
      ];
      final edges = MindMapLayoutEngine().connectors(nodes);
      expect(edges.single.sourceNodeId, 'root');
      expect(edges.single.targetNodeId, 'child');
      expect(edges.single.routing.name, 'curved');
      expect(edges.single.endMarker.name, 'none');
    },
  );

  test('cycles and missing parents normalize to deterministic roots', () {
    CanvasNode node(String id, String? parent) => CanvasNode(
      id: id,
      type: NodeType.mindMap,
      x: 20,
      y: 30,
      width: 100,
      height: 40,
      payload: MindMapPayload(text: id, parentNodeId: parent),
    );

    final nodes = [
      node('a', 'b'),
      node('b', 'a'),
      node('child', 'a'),
      node('orphan', 'missing'),
      node('self', 'self'),
    ];
    final engine = MindMapLayoutEngine();
    final positions = engine.layout(nodes);
    final edges = engine.connectors(nodes);

    expect(positions.keys, containsAll(nodes.map((node) => node.id)));
    expect(engine.layout(nodes), positions);
    expect(edges.map((edge) => edge.id), ['mindmap:a:b', 'mindmap:a:child']);
    expect(
      edges.every(
        (edge) =>
            positions.containsKey(edge.sourceNodeId) &&
            positions.containsKey(edge.targetNodeId),
      ),
      isTrue,
    );
  });
}
