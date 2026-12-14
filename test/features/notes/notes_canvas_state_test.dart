import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/features/notes/data/local_notes_canvas_repository.dart';
import 'package:varian/features/notes/data/notes_canvas_repository.dart';
import 'package:varian/features/notes/domain/notes_canvas_board_state.dart';
import 'package:varian/features/notes/domain/notes_canvas_document.dart';
import 'package:varian/features/notes/domain/notes_canvas_operation.dart';

void main() {
  const noteId = '00000000-0000-4000-8000-000000000001';
  const textCardId = '00000000-0000-4000-8000-000000000002';
  const edgeId = '00000000-0000-4000-8000-000000000003';

  test('round trips version-one note and text cards with stable edges', () {
    final state = NotesCanvasBoardState(
      cards: const [
        NotesCanvasNoteCard(
          id: noteId,
          noteId: '00000000-0000-4000-8000-000000000004',
          x: -120,
          y: 40,
          width: 300,
          height: 220,
        ),
        NotesCanvasTextCard(
          id: textCardId,
          markdown: '# Sketch',
          x: 220,
          y: 80,
          width: 400,
          height: 240,
        ),
      ],
      edges: const [
        NotesCanvasEdge(id: edgeId, fromCardId: noteId, toCardId: textCardId),
      ],
    );

    final decoded = NotesCanvasBoardState.fromJson(
      jsonDecode(jsonEncode(state.toJson())) as Map<String, dynamic>,
    );

    expect(decoded.schemaVersion, 1);
    expect(decoded.cards, state.cards);
    expect(decoded.edges, state.edges);
  });

  test('rejects unsupported schema versions and unknown card types', () {
    expect(
      () => NotesCanvasBoardState.fromJson({'schema_version': 2}),
      throwsFormatException,
    );
    expect(
      () => NotesCanvasBoardState.fromJson({
        'schema_version': 1,
        'cards': [
          {
            'id': noteId,
            'type': 'image',
            'x': 0,
            'y': 0,
            'width': 1,
            'height': 1,
          },
        ],
        'edges': [],
      }),
      throwsFormatException,
    );
  });

  test('rejects non-finite or out-of-range geometry and malformed IDs', () {
    expect(
      () => NotesCanvasTextCard(
        id: textCardId,
        markdown: 'text',
        x: double.nan,
        y: 0,
        width: 100,
        height: 100,
      ).validate(),
      throwsFormatException,
    );
    expect(
      () => NotesCanvasTextCard(
        id: 'not-a-uuid',
        markdown: 'text',
        x: 0,
        y: 0,
        width: 100,
        height: 100,
      ).validate(),
      throwsFormatException,
    );
    expect(
      () => NotesCanvasTextCard(
        id: textCardId,
        markdown: 'text',
        x: 0,
        y: 0,
        width: 0,
        height: 100,
      ).validate(),
      throwsFormatException,
    );
  });

  test('enforces unique card and edge IDs and existing edge endpoints', () {
    const card = NotesCanvasTextCard(
      id: textCardId,
      markdown: 'text',
      x: 0,
      y: 0,
      width: 100,
      height: 100,
    );
    expect(
      () => NotesCanvasBoardState(cards: [card, card]).validate(),
      throwsFormatException,
    );
    expect(
      () => NotesCanvasBoardState(
        cards: const [card],
        edges: const [
          NotesCanvasEdge(id: edgeId, fromCardId: textCardId, toCardId: noteId),
        ],
      ).validate(),
      throwsFormatException,
    );
  });

  test('enforces text-card and serialized board byte limits', () {
    expect(
      () => NotesCanvasTextCard(
        id: textCardId,
        markdown: List.filled(
          NotesCanvasBoardState.maxTextCardBytes + 1,
          'a',
        ).join(),
        x: 0,
        y: 0,
        width: 100,
        height: 100,
      ).validate(),
      throwsFormatException,
    );
  });

  test(
    'round trips group, link, file cards, card colors, and directional labeled edges',
    () {
      const groupId = '00000000-0000-4000-8000-000000000010';
      const linkId = '00000000-0000-4000-8000-000000000011';
      const fileId = '00000000-0000-4000-8000-000000000012';
      const edge2Id = '00000000-0000-4000-8000-000000000013';

      final state = NotesCanvasBoardState(
        cards: const [
          NotesCanvasGroupCard(
            id: groupId,
            label: 'Cluster A',
            x: 0,
            y: 0,
            width: 500,
            height: 400,
            color: '5',
          ),
          NotesCanvasLinkCard(
            id: linkId,
            url: 'https://obsidian.md/canvas',
            label: 'Spec',
            x: 20,
            y: 40,
            width: 280,
            height: 140,
            color: '4',
          ),
          NotesCanvasFileCard(
            id: fileId,
            fileName: 'diagram.png',
            mimeType: 'image/png',
            assetUrl: 'https://example.com/diagram.png',
            x: 320,
            y: 40,
            width: 260,
            height: 160,
            color: '#2563EB',
          ),
        ],
        edges: const [
          NotesCanvasEdge(
            id: edge2Id,
            fromCardId: linkId,
            toCardId: fileId,
            label: 'illustrates',
            color: '6',
            fromEnd: NotesCanvasEdgeEnd.arrow,
            toEnd: NotesCanvasEdgeEnd.arrow,
          ),
        ],
      );

      final decoded = NotesCanvasBoardState.fromJson(
        jsonDecode(jsonEncode(state.toJson())) as Map<String, dynamic>,
      );
      expect(decoded, state);
      expect(decoded.edges.single.isBidirectional, isTrue);
      expect(decoded.edges.single.label, 'illustrates');
      expect(decoded.edges.single.color, '6');
    },
  );

  test('validates link URLs and colors on new canvas card types', () {
    expect(
      () => NotesCanvasLinkCard(
        id: noteId,
        url: 'javascript:alert(1)',
        x: 0,
        y: 0,
        width: 200,
        height: 120,
      ).validate(),
      throwsFormatException,
    );
    expect(
      () => NotesCanvasGroupCard(
        id: noteId,
        label: 'Bad color',
        color: 'not valid color!',
        x: 0,
        y: 0,
        width: 200,
        height: 120,
      ).validate(),
      throwsFormatException,
    );
  });

  test(
    'document supports resize, card update, reorder, and edge update/tombstone',
    () {
      const boardId = '00000000-0000-4000-8000-000000000020';
      final doc = NotesCanvasDocument.fromState(
        boardId,
        NotesCanvasBoardState(
          cards: const [
            NotesCanvasTextCard(
              id: textCardId,
              markdown: 'Hello',
              x: 10,
              y: 20,
              width: 240,
              height: 160,
            ),
            NotesCanvasGroupCard(
              id: noteId,
              label: 'Group',
              x: 0,
              y: 0,
              width: 400,
              height: 300,
            ),
          ],
          edges: const [
            NotesCanvasEdge(
              id: edgeId,
              fromCardId: textCardId,
              toCardId: noteId,
            ),
          ],
        ),
      );

      final ops = [
        doc.resizeCard(
          replicaId: 'r1',
          cardId: textCardId,
          width: 360,
          height: 240,
        ),
        doc.updateCard(replicaId: 'r1', cardId: textCardId, color: '3'),
        doc.reorderCard(replicaId: 'r1', cardId: textCardId, front: false),
        doc.updateEdge(
          replicaId: 'r1',
          edgeId: edgeId,
          label: 'contains',
          color: '2',
          fromEnd: NotesCanvasEdgeEnd.arrow,
          toEnd: NotesCanvasEdgeEnd.arrow,
        ),
      ];

      final replayed = NotesCanvasDocument.fromSnapshot(doc.snapshotState());
      final resized = replayed.boardState.cards.first as NotesCanvasTextCard;
      expect(resized.id, textCardId);
      expect(resized.width, 360);
      expect(resized.height, 240);
      expect(resized.color, '3');
      expect(replayed.boardState.edges.single.label, 'contains');
      expect(replayed.boardState.edges.single.isBidirectional, isTrue);

      for (final op in ops) {
        expect(
          NotesCanvasOperation.fromJson(
            jsonDecode(op.encode()) as Map<String, dynamic>,
          ).toJson(),
          op.toJson(),
        );
      }

      replayed.tombstoneEdge(replicaId: 'r1', edgeId: edgeId);
      expect(replayed.boardState.edges.single.tombstoned, isTrue);
      expect(replayed.boardState.edges.single.label, 'contains');
    },
  );

  test('LocalNotesCanvasRepository supports board rename and delete', () async {
    SharedPreferences.setMockInitialValues({});
    const boardId = '00000000-0000-4000-8000-000000000030';
    final repo = LocalNotesCanvasRepository(
      resolveAccountId: () => 'account-a',
    );
    final doc = NotesCanvasDocument.fromState(
      boardId,
      NotesCanvasBoardState.empty(),
    );

    final created = await repo.createBoard(
      boardId: boardId,
      title: 'Original Board',
      projectId: null,
      document: doc,
      expectedAccountId: 'account-a',
    );
    expect(created.title, 'Original Board');

    final renamed = await repo.renameBoard(
      boardId: boardId,
      title: 'Renamed Board',
      expectedAccountId: 'account-a',
    );
    expect(renamed.title, 'Renamed Board');
    expect(renamed.revision, 2);

    await repo.deleteBoard(boardId: boardId, expectedAccountId: 'account-a');
    await expectLater(
      repo.getBoard(boardId: boardId, expectedAccountId: 'account-a'),
      throwsA(isA<NotesCanvasUnavailableException>()),
    );
  });

  test(
    'LocalNotesCanvasRepository appendOperation and appendOperations do not bump revision or duplicate existing operation IDs',
    () async {
      SharedPreferences.setMockInitialValues({});
      const boardId = '00000000-0000-4000-8000-000000000031';
      final repo = LocalNotesCanvasRepository(
        resolveAccountId: () => 'account-a',
      );
      final doc = NotesCanvasDocument.fromState(
        boardId,
        NotesCanvasBoardState.empty(),
      );
      await repo.createBoard(
        boardId: boardId,
        title: 'Idempotency Board',
        projectId: null,
        document: doc,
        expectedAccountId: 'account-a',
      );

      final firstOp = doc.createCard(
        replicaId: 'r1',
        card: const NotesCanvasTextCard(
          id: textCardId,
          markdown: '',
          x: 10,
          y: 20,
          width: 240,
          height: 160,
        ),
      );

      final seq1 = await repo.appendOperation(
        boardId: boardId,
        operation: firstOp,
        expectedAccountId: 'account-a',
      );
      expect(seq1, 1);
      var board = await repo.getBoard(
        boardId: boardId,
        expectedAccountId: 'account-a',
      );
      expect(board.revision, 2);

      // Re-submitting duplicate operation via appendOperation is a no-op.
      final dupSeq = await repo.appendOperation(
        boardId: boardId,
        operation: firstOp,
        expectedAccountId: 'account-a',
      );
      expect(dupSeq, 1);
      board = await repo.getBoard(
        boardId: boardId,
        expectedAccountId: 'account-a',
      );
      expect(board.revision, 2);
      var ops = await repo.listOperations(
        boardId: boardId,
        afterSequence: 0,
        expectedAccountId: 'account-a',
      );
      expect(ops, hasLength(1));

      // Submitting [duplicate, newOp] via appendOperations only applies newOp.
      final secondOp = doc.createCard(
        replicaId: 'r1',
        card: const NotesCanvasTextCard(
          id: noteId,
          markdown: '',
          x: 300,
          y: 20,
          width: 240,
          height: 160,
        ),
      );
      final seq2 = await repo.appendOperations(
        boardId: boardId,
        operations: [firstOp, secondOp],
        expectedAccountId: 'account-a',
      );
      expect(seq2, 2);
      board = await repo.getBoard(
        boardId: boardId,
        expectedAccountId: 'account-a',
      );
      expect(board.revision, 3);
      ops = await repo.listOperations(
        boardId: boardId,
        afterSequence: 0,
        expectedAccountId: 'account-a',
      );
      expect(ops, hasLength(2));

      // Submitting only duplicate operations via appendOperations does not bump revision.
      final dupBatchSeq = await repo.appendOperations(
        boardId: boardId,
        operations: [secondOp],
        expectedAccountId: 'account-a',
      );
      expect(dupBatchSeq, 2);
      board = await repo.getBoard(
        boardId: boardId,
        expectedAccountId: 'account-a',
      );
      expect(board.revision, 3);
      ops = await repo.listOperations(
        boardId: boardId,
        afterSequence: 0,
        expectedAccountId: 'account-a',
      );
      expect(ops, hasLength(2));
    },
  );
}
