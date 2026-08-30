import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:varian/domain/models/connector_edge.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/state/document_edges_provider.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';

void main() {
  group('Command History & Undo/Redo Tests', () {
    test('Add node, move node, undo and redo cycle', () {
      final container = ProviderContainer();
      final notifier = container.read(documentNodesProvider.notifier);

      final node = CanvasNode(
        id: 'node_test_1',
        type: NodeType.rectangle,
        x: 50,
        y: 50,
        width: 100,
        height: 100,
        payload: ShapePayload(),
      );

      notifier.addNode(node);
      expect(container.read(documentNodesProvider).length, 1);

      notifier.moveNodes(['node_test_1'], 20, 30);
      expect(container.read(documentNodesProvider).first.x, 70);
      expect(container.read(documentNodesProvider).first.y, 80);

      // Undo Move
      notifier.undo();
      expect(container.read(documentNodesProvider).first.x, 50);
      expect(container.read(documentNodesProvider).first.y, 50);

      // Undo Add
      notifier.undo();
      expect(container.read(documentNodesProvider).isEmpty, true);

      // Redo Add
      notifier.redo();
      expect(container.read(documentNodesProvider).length, 1);

      // Redo Move
      notifier.redo();
      expect(container.read(documentNodesProvider).first.x, 70);
      expect(container.read(documentNodesProvider).first.y, 80);
    });

    test(
      'deleting nodes removes connected edges and restores them with history',
      () {
        final container = ProviderContainer();
        addTearDown(container.dispose);
        final nodes = container.read(documentNodesProvider.notifier);
        final edges = container.read(documentEdgesProvider.notifier);

        final source = CanvasNode(
          id: 'source',
          type: NodeType.rectangle,
          x: 0,
          y: 0,
          width: 100,
          height: 80,
          payload: ShapePayload(),
        );
        final target = CanvasNode(
          id: 'target',
          type: NodeType.rectangle,
          x: 180,
          y: 0,
          width: 100,
          height: 80,
          payload: ShapePayload(),
        );
        final edge = CanvasEdge(
          id: 'edge',
          sourceNodeId: source.id,
          targetNodeId: target.id,
        );

        nodes.setNodes([source, target]);
        edges.setEdges([edge]);
        nodes.deleteNodes([source.id]);

        expect(container.read(documentNodesProvider), [target]);
        expect(container.read(documentEdgesProvider), isEmpty);

        nodes.undo();
        expect(container.read(documentNodesProvider), [target, source]);
        expect(container.read(documentEdgesProvider), [edge]);

        nodes.redo();
        expect(container.read(documentNodesProvider), [target]);
        expect(container.read(documentEdgesProvider), isEmpty);

        nodes.undo();
        nodes.deleteEdges([edge.id]);
        expect(container.read(documentEdgesProvider), isEmpty);
        nodes.undo();
        expect(container.read(documentEdgesProvider), [edge]);
        nodes.redo();
        expect(container.read(documentEdgesProvider), isEmpty);
      },
    );
  });
}
