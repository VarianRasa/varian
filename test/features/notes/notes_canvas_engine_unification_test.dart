import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/domain/models/connector_edge.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/auth/state/auth_provider.dart';
import 'package:varian/features/canvas/presentation/painters/canvas_painter.dart';
import 'package:varian/features/canvas/state/document_edges_provider.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/collaboration/domain/crdt_primitives.dart';
import 'package:varian/features/notes/data/local_notes_canvas_repository.dart';
import 'package:varian/features/notes/data/local_notes_vault_repository.dart';
import 'package:varian/features/notes/data/notes_canvas_repository.dart';
import 'package:varian/features/notes/domain/notes_canvas_board_state.dart';
import 'package:varian/features/notes/domain/notes_canvas_document.dart';
import 'package:varian/features/notes/domain/notes_canvas_engine_adapter.dart';
import 'package:varian/features/notes/domain/notes_canvas_operation.dart';
import 'package:varian/features/notes/domain/workspace_note.dart';
import 'package:varian/features/notes/presentation/notes_canvas_screen.dart';
import 'package:varian/features/notes/state/notes_canvas_provider.dart';
import 'package:varian/features/notes/state/notes_offline_provider.dart';
import 'package:varian/features/notes/state/workspace_notes_provider.dart';

class _StubWorkspaceNotes extends WorkspaceNotesNotifier {
  _StubWorkspaceNotes(List<WorkspaceNote> notes) : super(null, null) {
    state = WorkspaceNotesState(
      accountId: localNotesGuestAccountId,
      notes: notes,
    );
  }

  @override
  Future<void> load() async {}

  @override
  Future<void> hydrateAllNoteBodies({Iterable<String>? noteIds}) async {}
}

void main() {
  const boardId = '71000000-0000-4000-8000-000000000001';
  const noteCardId = '71000000-0000-4000-8000-000000000011';
  const noteId = '71000000-0000-4000-8000-000000000099';
  const textCardId = '71000000-0000-4000-8000-000000000012';
  const linkCardId = '71000000-0000-4000-8000-000000000013';
  const groupCardId = '71000000-0000-4000-8000-000000000014';
  const edgeId = '71000000-0000-4000-8000-000000000021';
  const newEdgeId = '71000000-0000-4000-8000-000000000022';

  NotesCanvasBoardState sampleBoardState() => NotesCanvasBoardState(
    cards: const [
      NotesCanvasGroupCard(
        id: groupCardId,
        label: 'Research Cluster',
        x: 40,
        y: 40,
        width: 500,
        height: 360,
        color: '5',
      ),
      NotesCanvasNoteCard(
        id: noteCardId,
        noteId: noteId,
        x: 80,
        y: 90,
        width: 240,
        height: 160,
        color: '6',
      ),
      NotesCanvasTextCard(
        id: textCardId,
        markdown: 'Initial hypothesis',
        x: 420,
        y: 120,
        width: 220,
        height: 140,
        color: '3',
      ),
      NotesCanvasLinkCard(
        id: linkCardId,
        url: 'https://varian.design/docs',
        label: 'Varian Docs',
        x: 420,
        y: 320,
        width: 220,
        height: 120,
        color: '4',
      ),
    ],
    edges: const [
      NotesCanvasEdge(
        id: edgeId,
        fromCardId: noteCardId,
        toCardId: textCardId,
        label: 'supports',
        color: '2',
        fromEnd: NotesCanvasEdgeEnd.none,
        toEnd: NotesCanvasEdgeEnd.arrow,
      ),
    ],
  );

  group('NotesCanvasEngineAdapter', () {
    test(
      'projects all card kinds and edges with stable IDs and preserved metadata',
      () {
        final state = sampleBoardState();
        final linkedNote = WorkspaceNote(
          id: noteId,
          ownerUserId: localNotesGuestAccountId,
          title: 'Architecture Spec',
          markdownContent: 'Key invariants for the shared spine.',
          createdAt: DateTime.utc(2026, 12, 28),
          updatedAt: DateTime.utc(2026, 12, 28),
        );

        final projection = NotesCanvasEngineAdapter.toCanvasDocumentProjection(
          state,
          projectId: 'proj-notes',
          notesById: {noteId: linkedNote},
        );

        expect(projection.nodes, hasLength(4));
        expect(projection.edges, hasLength(1));

        final byId = {for (final n in projection.nodes) n.id: n};
        expect(
          byId.keys,
          containsAll([groupCardId, noteCardId, textCardId, linkCardId]),
        );

        final groupNode = byId[groupCardId]!;
        expect(groupNode.type, NodeType.frame);
        expect(NotesCanvasEngineAdapter.cardKindForNode(groupNode), 'group');
        expect((groupNode.payload as FramePayload).name, 'Research Cluster');
        expect(
          NotesCanvasEngineAdapter.encodeCardColor(
            Color(groupNode.layerColor!),
          ),
          '5',
        );

        final noteNode = byId[noteCardId]!;
        expect(noteNode.type, NodeType.document);
        expect(NotesCanvasEngineAdapter.cardKindForNode(noteNode), 'note');
        expect(NotesCanvasEngineAdapter.linkedNoteIdForNode(noteNode), noteId);
        expect(
          (noteNode.payload as DocumentPayload).title,
          'Architecture Spec',
        );

        final textNode = byId[textCardId]!;
        expect(textNode.type, NodeType.stickyNote);
        expect(NotesCanvasEngineAdapter.cardKindForNode(textNode), 'text');
        expect(
          (textNode.payload as StickyNotePayload).text,
          'Initial hypothesis',
        );

        final linkNode = byId[linkCardId]!;
        expect(linkNode.type, NodeType.linkCard);
        expect(NotesCanvasEngineAdapter.cardKindForNode(linkNode), 'link');
        expect(
          (linkNode.payload as LinkPayload).url,
          'https://varian.design/docs',
        );
        expect((linkNode.payload as LinkPayload).title, 'Varian Docs');

        final edge = projection.edges.single;
        expect(edge.id, edgeId);
        expect(edge.sourceNodeId, noteCardId);
        expect(edge.targetNodeId, textCardId);
        expect(edge.label, 'supports');
        expect(edge.startMarker, LineMarker.none);
        expect(edge.endMarker, LineMarker.arrow);
      },
    );

    test(
      'diffs move, resize, text/title edits, card delete, and edge add/delete into valid CRDT ops',
      () {
        final before = sampleBoardState();
        final doc = NotesCanvasDocument.fromState(boardId, before);
        final projected = NotesCanvasEngineAdapter.toCanvasDocumentProjection(
          before,
          projectId: 'proj-notes',
        );

        // Apply mutations on projected main-engine nodes/edges:
        // 1. Move + resize + edit text card.
        // 2. Rename group card.
        // 3. Delete link card.
        // 4. Delete existing edge and add a new edge from group -> text.
        final afterNodes = <CanvasNode>[
          for (final node in projected.nodes)
            if (node.id == textCardId)
              node.copyWith(
                x: node.x + 60,
                y: node.y - 20,
                width: 300,
                height: 180,
                payload: (node.payload as StickyNotePayload).copyWith(
                  text: 'Updated hypothesis!',
                ),
              )
            else if (node.id == groupCardId)
              node.copyWith(
                name: 'Validated Cluster',
                payload: (node.payload as FramePayload).copyWith(
                  name: 'Validated Cluster',
                ),
              )
            else if (node.id == linkCardId)
              // Deleted!
              ...const <CanvasNode>[]
            else
              node,
        ];

        final afterEdges = <CanvasEdge>[
          const CanvasEdge(
            id: newEdgeId,
            sourceNodeId: groupCardId,
            targetNodeId: textCardId,
            label: 'contains',
            startMarker: LineMarker.arrow,
            endMarker: LineMarker.arrow,
          ),
        ];

        final ops = NotesCanvasEngineAdapter.diffCanvasChangesToOperations(
          before: doc.boardState,
          afterNodes: afterNodes,
          afterEdges: afterEdges,
          actorId: 'replica-1',
          boardId: boardId,
          sourceDocument: doc,
        );

        expect(ops.whereType<NotesCanvasCardMoveOperation>(), hasLength(1));
        expect(ops.whereType<NotesCanvasCardResizeOperation>(), hasLength(1));
        expect(ops.whereType<NotesCanvasTextDeleteOperation>(), isNotEmpty);
        expect(ops.whereType<NotesCanvasTextInsertOperation>(), isNotEmpty);
        expect(ops.whereType<NotesCanvasCardUpdateOperation>(), hasLength(1));
        expect(
          ops.whereType<NotesCanvasCardTombstoneOperation>(),
          hasLength(1),
        );
        expect(
          ops.whereType<NotesCanvasEdgeTombstoneOperation>(),
          hasLength(1),
        );
        expect(ops.whereType<NotesCanvasEdgeCreateOperation>(), hasLength(1));

        // Applying every emitted op back to the live CRDT document must succeed cleanly.
        for (final op in ops) {
          expect(doc.applyRemoteOperation(op), CrdtApplyStatus.applied);
        }

        final next = doc.boardState;
        final nextText = next.cards
            .whereType<NotesCanvasTextCard>()
            .singleWhere((c) => c.id == textCardId);
        expect(nextText.x, 480);
        expect(nextText.y, 100);
        expect(nextText.width, 300);
        expect(nextText.height, 180);
        expect(nextText.markdown, 'Updated hypothesis!');

        final nextGroup = next.cards
            .whereType<NotesCanvasGroupCard>()
            .singleWhere((c) => c.id == groupCardId);
        expect(nextGroup.label, 'Validated Cluster');

        final deletedLink = next.cards.singleWhere((c) => c.id == linkCardId);
        expect(deletedLink.tombstoned, isTrue);

        final oldEdge = next.edges.singleWhere((e) => e.id == edgeId);
        expect(oldEdge.tombstoned, isTrue);

        final createdEdge = next.edges.singleWhere((e) => e.id == newEdgeId);
        expect(createdEdge.tombstoned, isFalse);
        expect(createdEdge.fromCardId, groupCardId);
        expect(createdEdge.toCardId, textCardId);
        expect(createdEdge.label, 'contains');
        expect(createdEdge.isBidirectional, isTrue);
      },
    );
  });

  group('NotesCanvasScreen Unified Canvas Engine mode', () {
    testWidgets(
      'toggles unified CanvasPainter engine, selects and drags card committing CRDT move, and syncs to Main Canvas',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 840);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        SharedPreferences.setMockInitialValues({});
        final repository = LocalNotesCanvasRepository(
          resolveAccountId: () => localNotesGuestAccountId,
        );
        final seedDoc = NotesCanvasDocument.fromState(
          boardId,
          NotesCanvasBoardState(
            cards: const [
              NotesCanvasTextCard(
                id: textCardId,
                markdown: 'Engine card',
                x: 100,
                y: 100,
                width: 220,
                height: 140,
                color: '3',
              ),
              NotesCanvasGroupCard(
                id: groupCardId,
                label: 'Group A',
                x: 420,
                y: 100,
                width: 260,
                height: 180,
                color: '5',
              ),
            ],
            edges: const [
              NotesCanvasEdge(
                id: edgeId,
                fromCardId: textCardId,
                toCardId: groupCardId,
                label: 'links',
              ),
            ],
          ),
        );
        await repository.createBoard(
          boardId: boardId,
          title: 'Unified Board',
          projectId: null,
          document: seedDoc,
          expectedAccountId: localNotesGuestAccountId,
        );

        final authController = StreamController<User?>.broadcast();
        addTearDown(authController.close);

        final container = ProviderContainer(
          overrides: [
            authUserProvider.overrideWith((ref) => authController.stream),
            notesCanvasRepositoryProvider.overrideWithValue(repository),
            notesCanvasSyncRepositoryProvider.overrideWithValue(null),
            notesOfflineServiceProvider.overrideWithValue(null),
            workspaceNotesProvider.overrideWith(
              (ref) => _StubWorkspaceNotes(const []),
            ),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const NotesCanvasScreen(boardId: boardId),
            ),
          ),
        );
        authController.add(null);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pumpAndSettle();

        // Classic board is default.
        expect(find.text('Unified Board'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('notes-unified-canvas-paint')),
          findsNothing,
        );

        // Toggle Unified Canvas Engine ON.
        await tester.tap(
          find.byKey(const ValueKey('notes-canvas-unified-engine-toggle')),
        );
        await tester.pumpAndSettle();

        final paintFinder = find.byKey(
          const ValueKey('notes-unified-canvas-paint'),
        );
        expect(paintFinder, findsOneWidget);
        expect(
          find.byKey(const ValueKey('notes-unified-engine-toolbar')),
          findsOneWidget,
        );

        CanvasPainter currentPainter() =>
            tester.widget<CustomPaint>(paintFinder).painter! as CanvasPainter;

        expect(currentPainter().nodes, hasLength(2));
        expect(currentPainter().edges, hasLength(1));

        // Click-select the text card (viewport starts at (40, 40), card at (100, 100) -> screen local ~(200, 180)).
        final surfaceOrigin = tester.getTopLeft(
          find.byKey(const ValueKey('notes-unified-engine-surface')),
        );
        final cardCenterGlobal =
            surfaceOrigin + const Offset(40 + 180, 40 + 150);
        await tester.tapAt(cardCenterGlobal);
        await tester.pumpAndSettle();

        expect(currentPainter().selectedNodeIds, contains(textCardId));

        // Drag the selected card by (+80, +40) -> commits real NotesCanvasCardMoveOperation.
        await tester.dragFrom(cardCenterGlobal, const Offset(80, 40));
        await tester.pumpAndSettle();

        final reloaded = await repository.getBoard(
          boardId: boardId,
          expectedAccountId: localNotesGuestAccountId,
        );
        final movedCard = reloaded.state.cards.singleWhere(
          (c) => c.id == textCardId,
        );
        expect(movedCard.x, closeTo(180, 2.0));
        expect(movedCard.y, closeTo(140, 2.0));

        // Zoom controls update CanvasPainter viewport zoom.
        await tester.tap(find.byKey(const ValueKey('notes-engine-zoom-in')));
        await tester.pumpAndSettle();
        expect(currentPainter().viewport.zoom, greaterThan(1.0));

        await tester.tap(find.byKey(const ValueKey('notes-engine-zoom-reset')));
        await tester.pumpAndSettle();
        expect(currentPainter().viewport.zoom, closeTo(1.0, 0.001));

        // "Open in Main Canvas" syncs projected nodes & edges into main Canvas providers.
        await tester.tap(
          find.byKey(const ValueKey('notes-engine-open-main-canvas')),
        );
        await tester.pumpAndSettle();

        expect(container.read(documentNodesProvider), hasLength(2));
        expect(container.read(documentEdgesProvider), hasLength(1));
        expect(tester.takeException(), isNull);
      },
    );
  });
}
