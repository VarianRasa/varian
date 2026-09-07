import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/connector_edge.dart';
import 'package:varian/domain/models/document.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/collaboration/domain/crdt_engine.dart';

void main() {
  group('CrdtDocumentSession', () {
    test(
      'converges when concurrent nodes and edges arrive in opposite order',
      () {
        final initial = _document();
        final first = CrdtDocumentSession.fromDocument(
          initial,
          actorId: 'actor-a',
        );
        final second = CrdtDocumentSession.fromDocument(
          initial,
          actorId: 'actor-b',
        );

        final node = CanvasNode(
          id: 'node-b',
          type: NodeType.rectangle,
          x: 80,
          y: 90,
          width: 100,
          height: 60,
          payload: ShapePayload(),
        );
        final edge = _edge('edge-a');
        final nodeOperation = first.upsertNode(node);
        final edgeOperation = second.upsertEdge(edge);

        second.applyRemote(nodeOperation);
        first.applyRemote(edgeOperation);

        expect(first.document.toJson(), equals(second.document.toJson()));
        expect(
          first.document.nodes.any((value) => value.id == 'node-b'),
          isTrue,
        );
        expect(
          first.document.edges.any((value) => value.id == 'edge-a'),
          isTrue,
        );
      },
    );

    test('preserves concurrent inserts at the same text position', () {
      final initial = _document(text: 'hello');
      final first = CrdtDocumentSession.fromDocument(
        initial,
        actorId: 'actor-a',
      );
      final second = CrdtDocumentSession.fromDocument(
        initial,
        actorId: 'actor-b',
      );

      final firstOperation = first.replaceText(
        nodeId: 'text-node',
        field: 'payload.text',
        value: 'hello A',
      );
      final secondOperation = second.replaceText(
        nodeId: 'text-node',
        field: 'payload.text',
        value: 'hello B',
      );

      for (final operation in secondOperation) {
        first.applyRemote(operation);
      }
      for (final operation in firstOperation) {
        second.applyRemote(operation);
      }

      final firstText =
          (first.document.nodes.single.payload as TextPayload).text;
      final secondText =
          (second.document.nodes.single.payload as TextPayload).text;
      expect(firstText, equals(secondText));
      expect(firstText, contains('A'));
      expect(firstText, contains('B'));
    });

    test('buffers causally dependent operations and drains them later', () {
      final initial = _document(text: 'hello');
      final source = CrdtDocumentSession.fromDocument(
        initial,
        actorId: 'actor-a',
      );
      final target = CrdtDocumentSession.fromDocument(
        initial,
        actorId: 'actor-b',
      );

      final first = source.replaceText(
        nodeId: 'text-node',
        field: 'payload.text',
        value: 'hello one',
      );
      for (final operation in first) {
        expect(target.applyRemote(operation), CrdtApplyStatus.applied);
      }

      final second = source.replaceText(
        nodeId: 'text-node',
        field: 'payload.text',
        value: 'hello one two',
      );
      expect(target.applyRemote(second.last), CrdtApplyStatus.buffered);
      expect(
        (target.document.nodes.single.payload as TextPayload).text,
        'hello one',
      );

      for (final operation in second.take(second.length - 1)) {
        target.applyRemote(operation);
      }

      expect(
        (target.document.nodes.single.payload as TextPayload).text,
        'hello one two',
      );
    });

    test('duplicate delivery is idempotent', () {
      final session = CrdtDocumentSession.fromDocument(
        _document(),
        actorId: 'actor-a',
      );
      final operation = session.setNodeField(
        nodeId: 'text-node',
        field: 'x',
        value: 44,
      );
      final before = session.document.toJson();

      expect(session.applyRemote(operation), CrdtApplyStatus.duplicate);
      expect(session.document.toJson(), equals(before));
    });

    test(
      'restores text atoms and field registers from a compacted snapshot',
      () {
        final source = CrdtDocumentSession.fromDocument(
          _document(),
          actorId: 'actor-a',
        );
        source.setNodeField(nodeId: 'text-node', field: 'x', value: 44);
        source.replaceText(
          nodeId: 'text-node',
          field: 'payload.text',
          value: 'hello snapshot',
        );

        final restored = CrdtDocumentSession.fromSnapshot(
          document: source.document,
          actorId: 'actor-b',
          version: source.version,
          state: source.snapshotState(),
        );

        expect(restored.document.toJson(), equals(source.document.toJson()));
        expect(restored.version, equals(source.version));
        expect(restored.hasCausalBuffer, isFalse);
      },
    );
  });
}

CanvasDocument _document({String text = 'hello'}) {
  return CanvasDocument(
    projectId: 'project-1',
    updatedAt: DateTime.utc(2026, 1, 1),
    nodes: [
      CanvasNode(
        id: 'text-node',
        type: NodeType.text,
        x: 0,
        y: 0,
        width: 200,
        height: 80,
        payload: TextPayload(text: text),
      ),
    ],
  );
}

CanvasEdge _edge(String id) =>
    CanvasEdge(id: id, sourceNodeId: 'text-node', targetNodeId: 'text-node');
