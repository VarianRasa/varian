import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/data/local/durable/durable_project_store.dart';
import 'package:varian/data/local/durable/project_session.dart';
import 'package:varian/data/remote/supabase_service.dart';
import 'package:varian/domain/models/collaboration.dart';
import 'package:varian/domain/models/connector_edge.dart';
import 'package:varian/domain/models/design_tokens.dart';
import 'package:varian/domain/models/document.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/collaboration/domain/crdt_engine.dart';
import 'package:varian/features/collaboration/state/collaboration_session_provider.dart';

CanvasDocument _initialDocument({String projectId = 'actor-undo-project'}) =>
    CanvasDocument(
      projectId: projectId,
      nodes: [
        CanvasNode(
          id: 'node-1',
          type: NodeType.rectangle,
          x: 10,
          y: 20,
          width: 120,
          height: 80,
          payload: ShapePayload(fill: const Color(0xFF00AA00)),
        ),
        CanvasNode(
          id: 'node-3',
          type: NodeType.text,
          x: 200,
          y: 40,
          width: 160,
          height: 60,
          payload: TextPayload(text: 'Hello'),
        ),
      ],
      updatedAt: DateTime.utc(2026, 12, 28),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('CrdtActorUndoJournal & CrdtDocumentSession per-actor undo', () {
    test(
      'actor A undo reverts only actor A changes while preserving actor B edits',
      () {
        final doc = _initialDocument();
        final actorA = CrdtDocumentSession.fromDocument(
          doc,
          actorId: 'actor-a',
        );
        final actorB = CrdtDocumentSession.fromDocument(
          doc,
          actorId: 'actor-b',
        );

        // Actor A moves node-1.
        final moveA = actorA.upsertNode(
          actorA.document.nodes
              .firstWhere((n) => n.id == 'node-1')
              .copyWith(x: 350, y: 400),
        );
        expect(actorB.applyRemote(moveA), CrdtApplyStatus.applied);

        // Actor B adds node-2 and edits node-3.
        final node2 = CanvasNode(
          id: 'node-2',
          type: NodeType.rectangle,
          x: 500,
          y: 500,
          width: 80,
          height: 80,
          payload: ShapePayload(fill: const Color(0xFF112233)),
        );
        final addNode2 = actorB.upsertNode(node2);
        final editNode3 = actorB.upsertNode(
          actorB.document.nodes
              .firstWhere((n) => n.id == 'node-3')
              .copyWith(x: 999),
        );
        expect(actorA.applyRemote(addNode2), CrdtApplyStatus.applied);
        expect(actorA.applyRemote(editNode3), CrdtApplyStatus.applied);

        // Actor A calls undoLocal() and syncs compensating ops to Actor B.
        expect(actorA.canUndoLocal, isTrue);
        final undoResult = actorA.undoLocal();
        expect(undoResult.hadConflicts, isFalse);
        expect(undoResult.operations, hasLength(1));
        for (final op in undoResult.operations) {
          expect(actorB.applyRemote(op), CrdtApplyStatus.applied);
        }

        // Node 1 reverts on both peers; Node 2 and Node 3 stay intact.
        for (final session in [actorA, actorB]) {
          final byId = {for (final n in session.document.nodes) n.id: n};
          expect(byId['node-1']?.x, 10);
          expect(byId['node-1']?.y, 20);
          expect(byId['node-2'], isNotNull);
          expect(byId['node-2']?.x, 500);
          expect(byId['node-3']?.x, 999);
        }
      },
    );

    test(
      'actor A undo skips field overwritten by newer remote dot and reports conflict',
      () {
        final doc = _initialDocument();
        final actorA = CrdtDocumentSession.fromDocument(
          doc,
          actorId: 'actor-a',
        );
        final actorB = CrdtDocumentSession.fromDocument(
          doc,
          actorId: 'actor-b',
        );

        const redArgb = 0xFFFF0000;
        const blueArgb = 0xFF0000FF;

        // Actor A sets node-1 fill to red via nodeFieldSet.
        final setRed = actorA.setNodeField(
          nodeId: 'node-1',
          field: 'payload.fill',
          value: redArgb,
        );
        expect(actorB.applyRemote(setRed), CrdtApplyStatus.applied);

        // Actor B subsequently overwrites node-1 fill to blue (newer CrdtDot).
        final setBlue = actorB.setNodeField(
          nodeId: 'node-1',
          field: 'payload.fill',
          value: blueArgb,
        );
        expect(actorA.applyRemote(setBlue), CrdtApplyStatus.applied);

        // Actor A calls undoLocal() -> must NOT clobber Actor B's blue fill.
        final undoResult = actorA.undoLocal();
        expect(undoResult.hadConflicts, isTrue);
        expect(undoResult.operations, isEmpty);
        expect(
          undoResult.skippedConflictTargets,
          contains('node-1.payload.fill'),
        );

        final node1 = actorA.document.nodes.firstWhere((n) => n.id == 'node-1');
        expect((node1.payload as ShapePayload).fill.toARGB32(), blueArgb);
      },
    );

    test(
      'grouped undo skips conflicted node while cleanly reverting unconflicted sibling node',
      () {
        final doc = _initialDocument();
        final actorA = CrdtDocumentSession.fromDocument(
          doc,
          actorId: 'actor-a',
        );
        final actorB = CrdtDocumentSession.fromDocument(
          doc,
          actorId: 'actor-b',
        );

        actorA.beginLocalUndoGroup();
        final op1 = actorA.upsertNode(
          actorA.document.nodes
              .firstWhere((n) => n.id == 'node-1')
              .copyWith(payload: ShapePayload(fill: const Color(0xFFFF0000))),
        );
        final op2 = actorA.upsertNode(
          actorA.document.nodes
              .firstWhere((n) => n.id == 'node-3')
              .copyWith(y: 777),
        );
        actorA.endLocalUndoGroup();

        expect(actorB.applyRemote(op1), CrdtApplyStatus.applied);
        expect(actorB.applyRemote(op2), CrdtApplyStatus.applied);

        // Actor B overwrites ONLY node-1 with blue fill.
        final remoteBlue = actorB.upsertNode(
          actorB.document.nodes
              .firstWhere((n) => n.id == 'node-1')
              .copyWith(payload: ShapePayload(fill: const Color(0xFF0000FF))),
        );
        expect(actorA.applyRemote(remoteBlue), CrdtApplyStatus.applied);

        // Actor A undoes the group: node-1 is skipped, node-3 reverts to y=40.
        final result = actorA.undoLocal();
        expect(result.hadConflicts, isTrue);
        expect(result.skippedConflictTargets, contains('node-1'));
        expect(result.operations, hasLength(1));
        expect(result.operations.single.targetId, 'node-3');

        for (final op in result.operations) {
          expect(actorB.applyRemote(op), CrdtApplyStatus.applied);
        }

        final aNode1 = actorA.document.nodes.firstWhere(
          (n) => n.id == 'node-1',
        );
        final aNode3 = actorA.document.nodes.firstWhere(
          (n) => n.id == 'node-3',
        );
        expect((aNode1.payload as ShapePayload).fill.toARGB32(), 0xFF0000FF);
        expect(aNode3.y, 40);
      },
    );

    test(
      'redo reapplies undone local transaction with strictly greater Lamport dots',
      () {
        final doc = _initialDocument();
        final actorA = CrdtDocumentSession.fromDocument(
          doc,
          actorId: 'actor-a',
        );
        final actorB = CrdtDocumentSession.fromDocument(
          doc,
          actorId: 'actor-b',
        );

        final initialOp = actorA.setNodeField(
          nodeId: 'node-1',
          field: 'x',
          value: 250.0,
        );
        expect(actorB.applyRemote(initialOp), CrdtApplyStatus.applied);

        final undoResult = actorA.undoLocal();
        expect(undoResult.operations, hasLength(1));
        final undoDot = undoResult.operations.single.dot;
        expect(undoDot.counter, greaterThan(initialOp.dot.counter));
        expect(
          actorB.applyRemote(undoResult.operations.single),
          CrdtApplyStatus.applied,
        );
        expect(actorB.document.nodes.firstWhere((n) => n.id == 'node-1').x, 10);

        expect(actorA.canRedoLocal, isTrue);
        final redoResult = actorA.redoLocal();
        expect(redoResult.hadConflicts, isFalse);
        expect(redoResult.operations, hasLength(1));
        final redoDot = redoResult.operations.single.dot;
        expect(redoDot.counter, greaterThan(undoDot.counter));

        expect(
          actorB.applyRemote(redoResult.operations.single),
          CrdtApplyStatus.applied,
        );
        expect(
          actorA.document.nodes.firstWhere((n) => n.id == 'node-1').x,
          250,
        );
        expect(
          actorB.document.nodes.firstWhere((n) => n.id == 'node-1').x,
          250,
        );

        // Undo works again after redo.
        expect(actorA.canUndoLocal, isTrue);
        final secondUndo = actorA.undoLocal();
        expect(secondUndo.hadConflicts, isFalse);
        expect(secondUndo.operations, hasLength(1));
        expect(actorA.document.nodes.firstWhere((n) => n.id == 'node-1').x, 10);
      },
    );

    test('undo journal is bounded to 100 transactions', () {
      final doc = _initialDocument();
      final session = CrdtDocumentSession.fromDocument(doc, actorId: 'actor-a');

      for (var i = 1; i <= 120; i++) {
        session.setNodeField(nodeId: 'node-1', field: 'x', value: i.toDouble());
      }

      expect(
        session.localUndoCount,
        CrdtActorUndoJournal.defaultMaxTransactions,
      );
      expect(session.localUndoCount, 100);
    });

    test(
      'covers text, edges, tokens, shared metadata/navigation while excluding motionTimeline and strokes',
      () {
        final paperDoc = CanvasDocument(
          projectId: 'scope-project',
          nodes: [
            CanvasNode(
              id: 'text-1',
              type: NodeType.text,
              x: 0,
              y: 0,
              width: 100,
              height: 40,
              payload: TextPayload(text: 'Draft'),
            ),
            CanvasNode(
              id: 'paper-1',
              type: NodeType.drawingPaper,
              x: 0,
              y: 0,
              width: 200,
              height: 200,
              payload: DrawingPaperPayload(
                layers: const [DrawingLayer(id: 'layer-1', name: 'Ink')],
              ),
            ),
          ],
          updatedAt: DateTime.utc(2026, 12, 28),
        );
        final session = CrdtDocumentSession.fromDocument(
          paperDoc,
          actorId: 'actor-a',
        );

        // Excluded from canvas CRDT undo journal: motionTimeline & strokes.
        session.setMetadataEntry('motionTimeline', {'fps': 60});
        session.upsertStroke(
          nodeId: 'paper-1',
          pageId: 'root-page',
          layerId: 'layer-1',
          stroke: const DrawingStroke(
            id: 's-1',
            brush: StudioBrushCategory.inkPen,
            color: Colors.black,
            size: 4.0,
            opacity: 1.0,
            points: [DrawingStrokePoint(x: 1, y: 1)],
          ),
        );
        expect(session.canUndoLocal, isFalse);

        // Included: text, edge, token, tokenCollection, devStudio, navigation pages.
        session.replaceText(
          nodeId: 'text-1',
          field: 'payload.text',
          value: 'Published',
        );
        expect(
          (session.document.nodes.firstWhere((n) => n.id == 'text-1').payload
                  as TextPayload)
              .text,
          'Published',
        );
        session.undoLocal();
        expect(
          (session.document.nodes.firstWhere((n) => n.id == 'text-1').payload
                  as TextPayload)
              .text,
          'Draft',
        );

        session.upsertEdge(
          const CanvasEdge(
            id: 'e-1',
            sourceNodeId: 'text-1',
            targetNodeId: 'paper-1',
          ),
        );
        expect(session.document.edges, hasLength(1));
        session.undoLocal();
        expect(session.document.edges, isEmpty);

        session.upsertToken(
          DesignToken(
            id: 't-1',
            name: 'Accent',
            type: DesignTokenType.color,
            value: '#ff0000',
            updatedAt: DateTime.utc(2026, 12, 28),
          ),
        );
        expect(session.document.tokens['t-1'], isNotNull);
        session.undoLocal();
        expect(session.document.tokens['t-1'], isNull);

        session.setMetadataEntry('devStudio', {
          'issueReferences': {'text-1': 'VAR-9'},
        });
        expect(session.document.metadata['devStudio'], isNotNull);
        session.undoLocal();
        expect(session.document.metadata.containsKey('devStudio'), isFalse);

        session.setNavigationEntry('pages', [
          {'id': 'p-1', 'name': 'Intro', 'order': 0},
        ]);
        expect(session.document.navigation['pages'], isNotNull);
        session.undoLocal();
        expect(session.document.navigation.containsKey('pages'), isFalse);
      },
    );

    test(
      'CollaborationSessionController undoLocalCrdt/redoLocalCrdt surfaces non-destructive conflict notice',
      () async {
        final store = DurableProjectStore(
          database: ProjectDurableDatabase(NativeDatabase.memory()),
        );
        final container = ProviderContainer(
          overrides: [
            supabaseClientProvider.overrideWithValue(null),
            durableProjectStoreProvider.overrideWithValue(store),
            collaborationVerifiedRoleForTestingProvider.overrideWithValue(
              CollaborationRole.owner,
            ),
          ],
        );
        addTearDown(() async {
          container.dispose();
          await store.close();
        });

        final doc = _initialDocument(projectId: 'controller-undo-project');
        container.read(documentNodesProvider.notifier).setNodes(doc.nodes);
        final controller = container.read(
          collaborationSessionProvider(doc.projectId).notifier,
        );
        await controller.start(
          initialDocument: doc,
          userId: 'actor-a',
          userName: 'Actor A',
          userColor: Colors.blue,
        );

        // Local move on node-1.
        final moved = doc.nodes.first.copyWith(x: 333);
        container.read(documentNodesProvider.notifier).setNodes([
          moved,
          doc.nodes[1],
        ]);
        expect(controller.canUndoLocalCrdt, isTrue);

        // Undo reverts node-1 locally and queues compensating op.
        final undoResult = controller.undoLocalCrdt();
        expect(undoResult.hadConflicts, isFalse);
        expect(
          container
              .read(documentNodesProvider)
              .firstWhere((n) => n.id == 'node-1')
              .x,
          10,
        );
        expect(controller.canRedoLocalCrdt, isTrue);

        // Redo restores x=333.
        final redoResult = controller.redoLocalCrdt();
        expect(redoResult.hadConflicts, isFalse);
        expect(
          container
              .read(documentNodesProvider)
              .firstWhere((n) => n.id == 'node-1')
              .x,
          333,
        );

        // Remote peer overwrites node-1 with a strictly newer dot.
        final remoteUpdate = CrdtOperation.create(
          projectId: doc.projectId,
          dot: const CrdtDot(actorId: 'actor-b', counter: 10),
          dependencies: CrdtVersionVector(),
          kind: CrdtOperationKind.nodeUpsert,
          targetId: 'node-1',
          value: {
            'node': doc.nodes.first
                .copyWith(payload: ShapePayload(fill: const Color(0xFF0000FF)))
                .toPersistenceJson(),
          },
        );
        controller.applyRemoteOperation(remoteUpdate);

        // Local undo now skips node-1 and surfaces a non-destructive notice.
        final conflictUndo = controller.undoLocalCrdt();
        expect(conflictUndo.hadConflicts, isTrue);
        expect(conflictUndo.skippedConflictTargets, contains('node-1'));
        final sessionState = container.read(
          collaborationSessionProvider(doc.projectId),
        );
        expect(sessionState.undoConflictNotice, isNotNull);
        expect(sessionState.undoConflictNotice, contains('node-1'));
        expect(
          (container
                      .read(documentNodesProvider)
                      .firstWhere((n) => n.id == 'node-1')
                      .payload
                  as ShapePayload)
              .fill
              .toARGB32(),
          0xFF0000FF,
        );
      },
    );
  });
}
