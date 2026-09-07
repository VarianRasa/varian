import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/collaboration.dart';
import 'package:varian/domain/models/connector_edge.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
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

    test('converges concurrent drawing strokes on the same paper', () {
      final first = CrdtDocumentSession.fromDocument(
        _drawingDocument(),
        actorId: 'actor-a',
      );
      final second = CrdtDocumentSession.fromDocument(
        _drawingDocument(),
        actorId: 'actor-b',
      );
      final strokeA = _stroke('stroke-a', 10);
      final strokeB = _stroke('stroke-b', 40);
      final operationA = first.upsertStroke(
        nodeId: 'paper-node',
        pageId: 'root-page',
        layerId: 'layer-1',
        stroke: strokeA,
      );
      final operationB = second.upsertStroke(
        nodeId: 'paper-node',
        pageId: 'root-page',
        layerId: 'layer-1',
        stroke: strokeB,
      );

      second.applyRemote(operationA);
      first.applyRemote(operationB);

      final firstPayload =
          first.document.nodes.single.payload as DrawingPaperPayload;
      final secondPayload =
          second.document.nodes.single.payload as DrawingPaperPayload;
      expect(firstPayload.toJson(), equals(secondPayload.toJson()));
      expect(
        firstPayload.layers.single.strokes.map((s) => s.id),
        containsAll(<String>['stroke-a', 'stroke-b']),
      );
    });

    test('deletes a drawing stroke without deleting its paper node', () {
      final source = CrdtDocumentSession.fromDocument(
        _drawingDocument(strokes: [_stroke('stroke-a', 10)]),
        actorId: 'actor-a',
      );
      final target = CrdtDocumentSession.fromDocument(
        _drawingDocument(strokes: [_stroke('stroke-a', 10)]),
        actorId: 'actor-b',
      );

      final operation = source.deleteStroke(
        nodeId: 'paper-node',
        pageId: 'root-page',
        layerId: 'layer-1',
        strokeId: 'stroke-a',
      );
      target.applyRemote(operation);

      final payload =
          target.document.nodes.single.payload as DrawingPaperPayload;
      expect(target.document.nodes.single.id, equals('paper-node'));
      expect(payload.layers.single.strokes, isEmpty);
    });

    test('restores stroke dots and materialized strokes from a snapshot', () {
      final source = CrdtDocumentSession.fromDocument(
        _drawingDocument(),
        actorId: 'actor-a',
      );
      source.upsertStroke(
        nodeId: 'paper-node',
        pageId: 'root-page',
        layerId: 'layer-1',
        stroke: _stroke('stroke-a', 10),
      );

      final restored = CrdtDocumentSession.fromSnapshot(
        document: source.document,
        actorId: 'actor-b',
        version: source.version,
        state: source.snapshotState(),
      );

      expect(restored.document.toJson(), equals(source.document.toJson()));
      expect(restored.snapshotState()['strokeDots'], isNotEmpty);
      expect(restored.hasCausalBuffer, isFalse);
    });

    test('converges concurrent comment updates deterministically', () {
      final first = CrdtDocumentSession.fromDocument(
        _document(),
        actorId: 'actor-a',
      );
      final second = CrdtDocumentSession.fromDocument(
        _document(),
        actorId: 'actor-b',
      );
      final commentA = CanvasComment(
        id: 'comment-1',
        authorId: 'actor-a',
        authorName: 'A',
        text: 'from A',
        x: 10,
        y: 10,
        createdAt: DateTime.utc(2026, 1, 1),
      );
      final commentB = commentA.copyWith(text: 'from B');
      final operationA = first.upsertComment(commentA);
      final operationB = second.upsertComment(commentB);

      second.applyRemote(operationA);
      first.applyRemote(operationB);

      expect(first.comments.single.text, equals(second.comments.single.text));
      expect(first.comments.single.text, equals('from B'));
    });

    test('converges concurrent comment replies and reactions', () {
      final base = _comment('comment-1');
      final first = CrdtDocumentSession.fromDocument(
        _document(),
        actorId: 'actor-a',
      )..seedComments([base]);
      final second = CrdtDocumentSession.fromDocument(
        _document(),
        actorId: 'actor-b',
      )..seedComments([base]);

      final replyA = first.insertCommentReply(
        commentId: base.id,
        reply: _reply('reply-a', 'A'),
      );
      final replyB = second.insertCommentReply(
        commentId: base.id,
        reply: _reply('reply-b', 'B'),
      );
      final reactionA = first.setCommentReaction(
        commentId: base.id,
        userId: 'actor-a',
        emoji: '👍',
        active: true,
      );
      final reactionB = second.setCommentReaction(
        commentId: base.id,
        userId: 'actor-b',
        emoji: '❤️',
        active: true,
      );

      for (final operation in [replyB, reactionB]) {
        first.applyRemote(operation);
      }
      for (final operation in [replyA, reactionA]) {
        second.applyRemote(operation);
      }

      expect(
        first.comments.single.toJson(),
        equals(second.comments.single.toJson()),
      );
      expect(
        first.comments.single.replies.map((reply) => reply.id),
        containsAll(<String>['reply-a', 'reply-b']),
      );
      expect(first.comments.single.reactions, equals({'👍': 1, '❤️': 1}));
    });

    test('resolves and deletes comments as independent operations', () {
      final base = _comment('comment-1');
      final source = CrdtDocumentSession.fromDocument(
        _document(),
        actorId: 'actor-a',
      )..seedComments([base]);
      final target = CrdtDocumentSession.fromDocument(
        _document(),
        actorId: 'actor-b',
      )..seedComments([base]);

      target.applyRemote(
        source.setCommentResolved(commentId: base.id, resolved: true),
      );
      expect(target.comments.single.resolved, isTrue);

      target.applyRemote(source.deleteComment(base.id));
      expect(target.comments, isEmpty);
    });

    test('restores comment thread registers from a snapshot', () {
      final source = CrdtDocumentSession.fromDocument(
        _document(),
        actorId: 'actor-a',
      )..seedComments([_comment('comment-1')]);
      source.insertCommentReply(
        commentId: 'comment-1',
        reply: _reply('reply-a', 'actor-a'),
      );
      source.setCommentReaction(
        commentId: 'comment-1',
        userId: 'actor-a',
        emoji: '👍',
        active: true,
      );
      source.setCommentResolved(commentId: 'comment-1', resolved: true);

      final restored = CrdtDocumentSession.fromSnapshot(
        document: source.document,
        actorId: 'actor-b',
        version: source.version,
        state: source.snapshotState(),
        comments: source.comments,
      );

      expect(
        restored.comments.single.toJson(),
        equals(source.comments.single.toJson()),
      );
      expect(restored.snapshotState()['commentReactionRegisters'], isNotEmpty);
      expect(restored.snapshotState()['commentResolveRegisters'], isNotEmpty);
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

CanvasDocument _drawingDocument({List<DrawingStroke> strokes = const []}) {
  return CanvasDocument(
    projectId: 'project-1',
    updatedAt: DateTime.utc(2026, 1, 1),
    nodes: [
      CanvasNode(
        id: 'paper-node',
        type: NodeType.drawingPaper,
        x: 0,
        y: 0,
        width: 400,
        height: 400,
        payload: DrawingPaperPayload(
          layers: [DrawingLayer(id: 'layer-1', name: 'Ink', strokes: strokes)],
        ),
      ),
    ],
  );
}

CanvasComment _comment(String id) => CanvasComment(
  id: id,
  authorId: 'author-a',
  authorName: 'Author A',
  text: 'Comment',
  x: 10,
  y: 20,
  createdAt: DateTime.utc(2026, 1, 1),
);

CommentReply _reply(String id, String authorId) => CommentReply(
  id: id,
  authorId: authorId,
  authorName: authorId,
  text: 'Reply',
  createdAt: DateTime.utc(2026, 1, 2),
);

DrawingStroke _stroke(String id, double x) => DrawingStroke(
  id: id,
  brush: StudioBrushCategory.gPen,
  color: const Color(0xFF000000),
  size: 4,
  opacity: 1,
  points: [
    DrawingStrokePoint(x: x, y: 10),
    DrawingStrokePoint(x: x + 20, y: 20),
  ],
);
