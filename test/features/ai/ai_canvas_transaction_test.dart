import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/domain/models/ai_job.dart';
import 'package:varian/domain/models/connector_edge.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/ai/data/ai_canvas_actions.dart';
import 'package:varian/features/ai/domain/ai_canvas_transaction.dart';
import 'package:varian/features/ai/presentation/ai_canvas_transaction_review.dart';
import 'package:varian/features/ai/state/ai_canvas_transaction_provider.dart';
import 'package:varian/features/ai/state/ai_provider.dart';
import 'package:varian/features/canvas/state/document_edges_provider.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/data/local/local_storage_service.dart';
import 'package:varian/features/ai/presentation/ai_panel.dart';
import '../../test_app.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('preview plans a mutation without changing the canvas', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final nodes = container.read(documentNodesProvider.notifier);
    nodes.addNode(_rectangle('a', 0, 0));
    nodes.addNode(_rectangle('b', 300, 0));
    final notifier = container.read(
      aiCanvasTransactionProvider('project-1').notifier,
    );

    final entry = await notifier.previewAction(
      AICanvasAction.tidyNodes(selectionIds: const ['a', 'b']),
    );

    expect(entry, isNotNull);
    expect(entry!.phase, AICanvasTransactionPhase.preview);
    expect(entry.preview?.plannedNodes, hasLength(2));
    expect(container.read(documentNodesProvider).map((node) => node.x), [
      0,
      300,
    ]);
  });

  test(
    'agent-created canvas objects are previewed, applied, and undoable',
    () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(
        aiCanvasTransactionProvider('project-create-agent-objects').notifier,
      );
      final action = AICanvasAction.createCanvasObjects(
        objects: [
          AICanvasObjectSpec(
            type: 'sticky_note',
            text: 'First step',
            position: const Offset(120, 80),
          ),
          AICanvasObjectSpec(
            type: 'diamond',
            text: 'Approved?',
            position: const Offset(420, 80),
          ),
        ],
        description: 'Add workflow objects',
      );
      final entry = await notifier.previewAction(action);

      expect(entry?.preview?.plannedNodes, hasLength(2));
      expect(container.read(documentNodesProvider), isEmpty);
      expect(
        AICanvasAction.fromJson(
          action.toJson(),
        ).objectSpecs.map((spec) => spec.id),
        action.objectSpecs.map((spec) => spec.id),
      );

      final result = await notifier.apply(entry!.id);
      expect(result?.isSuccess, isTrue);
      expect(container.read(documentNodesProvider).map((node) => node.type), [
        NodeType.stickyNote,
        NodeType.diamond,
      ]);
      expect(await notifier.undo(entry.id), isTrue);
      expect(container.read(documentNodesProvider), isEmpty);
    },
  );

  test(
    'agent-created connections are previewed, applied, and undoable',
    () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final nodes = container.read(documentNodesProvider.notifier);
      nodes.addNode(_rectangle('connect-source', 0, 0));
      nodes.addNode(_rectangle('connect-target', 240, 0));
      final notifier = container.read(
        aiCanvasTransactionProvider('project-connect-agent-nodes').notifier,
      );
      final action = AICanvasAction.connectCanvasNodes(
        connections: [
          AICanvasConnectionSpec(
            sourceNodeId: 'connect-source',
            targetNodeId: 'connect-target',
            label: 'Next',
          ),
        ],
        description: 'Connect the workflow steps',
      );
      final entry = await notifier.previewAction(action);

      expect(entry?.preview?.plannedEdges, hasLength(1));
      expect(container.read(documentEdgesProvider), isEmpty);
      expect(
        AICanvasAction.fromJson(action.toJson()).connectionSpecs.single.id,
        action.connectionSpecs.single.id,
      );

      final result = await notifier.apply(entry!.id);
      expect(result?.isSuccess, isTrue);
      expect(container.read(documentEdgesProvider), hasLength(1));
      expect(container.read(documentEdgesProvider).single.label, 'Next');
      expect(await notifier.undo(entry.id), isTrue);
      expect(container.read(documentEdgesProvider), isEmpty);
      expect(container.read(documentNodesProvider), hasLength(2));
    },
  );

  test('agent cannot connect locked canvas objects', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final nodes = container.read(documentNodesProvider.notifier);
    nodes.addNode(_rectangle('connect-unlocked', 0, 0));
    nodes.addNode(_rectangle('connect-locked', 240, 0).copyWith(locked: true));
    final executor = AICanvasActionExecutor(
      nodesNotifier: container.read(documentNodesProvider.notifier),
      edgesNotifier: container.read(documentEdgesProvider.notifier),
    );
    final action = AICanvasAction.connectCanvasNodes(
      connections: [
        AICanvasConnectionSpec(
          sourceNodeId: 'connect-unlocked',
          targetNodeId: 'connect-locked',
        ),
      ],
    );

    final preview = await executor.preview(action);
    final result = await executor.execute(action, confirmed: true);

    expect(preview.status, AICanvasActionStatus.rejected);
    expect(result.status, AICanvasActionStatus.rejected);
    expect(container.read(documentEdgesProvider), isEmpty);
  });

  test('agent node moves keep edge-aware history and undo correctly', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final nodes = container.read(documentNodesProvider.notifier);
    nodes.addNode(_rectangle('move-a', 0, 0));
    nodes.addNode(_rectangle('move-b', 100, 0));
    final notifier = container.read(
      aiCanvasTransactionProvider('project-move-agent-objects').notifier,
    );
    final action = AICanvasAction.moveCanvasObjects(
      moves: [
        AICanvasNodeMove(nodeId: 'move-a', position: const Offset(40, 60)),
      ],
    );
    final entry = await notifier.previewAction(action);

    expect(entry?.preview?.plannedNodes.single.x, 40);
    expect(container.read(documentNodesProvider).first.x, 0);
    final result = await notifier.apply(entry!.id);
    expect(result?.isSuccess, isTrue);
    expect(container.read(documentNodesProvider).first.x, 40);
    expect(container.read(documentNodesProvider).first.y, 60);
    expect(await notifier.undo(entry.id), isTrue);
    expect(container.read(documentNodesProvider).first.x, 0);
    expect(container.read(documentNodesProvider).first.y, 0);
  });

  test(
    'agent deletions remove attached connectors and undo together',
    () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final nodes = container.read(documentNodesProvider.notifier);
      nodes.addNode(_rectangle('delete-a', 0, 0));
      nodes.addNode(_rectangle('delete-b', 120, 0));
      container
          .read(documentEdgesProvider.notifier)
          .addEdge(
            const CanvasEdge(
              id: 'delete-edge',
              sourceNodeId: 'delete-a',
              targetNodeId: 'delete-b',
            ),
          );
      final transactions = container.read(
        aiCanvasTransactionProvider('project-agent-delete').notifier,
      );
      final entry = await transactions.previewAction(
        AICanvasAction.deleteNodes(nodeIds: const ['delete-a']),
      );

      expect(entry?.preview?.text, contains('attached connectors'));
      expect(container.read(documentNodesProvider), hasLength(2));
      expect(container.read(documentEdgesProvider), hasLength(1));
      final result = await transactions.apply(entry!.id);

      expect(result?.isSuccess, isTrue);
      expect(container.read(documentNodesProvider).map((node) => node.id), [
        'delete-b',
      ]);
      expect(container.read(documentEdgesProvider), isEmpty);
      expect(await transactions.undo(entry.id), isTrue);
      expect(container.read(documentNodesProvider), hasLength(2));
      expect(container.read(documentEdgesProvider).single.id, 'delete-edge');
    },
  );

  test('agent duplication includes children and internal connectors', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final nodes = container.read(documentNodesProvider.notifier);
    nodes.addNode(
      CanvasNode(
        id: 'duplicate-group',
        type: NodeType.group,
        x: 0,
        y: 0,
        width: 240,
        height: 100,
        payload: GroupPayload(
          name: 'Flow',
          childNodeIds: const ['duplicate-child-a', 'duplicate-child-b'],
        ),
      ),
    );
    nodes.addNode(
      _rectangle(
        'duplicate-child-a',
        10,
        10,
      ).copyWith(parentId: 'duplicate-group'),
    );
    nodes.addNode(
      _rectangle(
        'duplicate-child-b',
        130,
        10,
      ).copyWith(parentId: 'duplicate-group'),
    );
    container
        .read(documentEdgesProvider.notifier)
        .addEdge(
          const CanvasEdge(
            id: 'duplicate-internal-edge',
            sourceNodeId: 'duplicate-child-a',
            targetNodeId: 'duplicate-child-b',
          ),
        );
    final transactions = container.read(
      aiCanvasTransactionProvider('project-agent-duplicate').notifier,
    );
    final action = AICanvasAction.duplicateNodes(
      nodeIds: const ['duplicate-group'],
    );
    final entry = await transactions.previewAction(action);

    expect(entry?.preview?.plannedNodes, isEmpty);
    expect(entry?.preview?.text, contains('3 canvas object(s)'));
    expect(container.read(documentNodesProvider), hasLength(3));
    final result = await transactions.apply(entry!.id);

    expect(result?.isSuccess, isTrue);
    final duplicatedGroup = container
        .read(documentNodesProvider)
        .where((node) => node.type == NodeType.group)
        .firstWhere((node) => node.id != 'duplicate-group');
    final duplicatedChildren = container
        .read(documentNodesProvider)
        .where((node) => node.parentId == duplicatedGroup.id)
        .toList();
    expect(duplicatedChildren, hasLength(2));
    expect(container.read(documentEdgesProvider), hasLength(2));
    final newEdge = container
        .read(documentEdgesProvider)
        .firstWhere((edge) => edge.id != 'duplicate-internal-edge');
    expect(
      duplicatedChildren.map((node) => node.id),
      containsAll([newEdge.sourceNodeId, newEdge.targetNodeId]),
    );

    expect(await transactions.undo(entry.id), isTrue);
    expect(container.read(documentNodesProvider), hasLength(3));
    expect(container.read(documentEdgesProvider), hasLength(1));
  });

  test('agent geometry and style edits are previewed and undoable', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final nodes = container.read(documentNodesProvider.notifier);
    nodes.addNode(_rectangle('transform-agent-node', 0, 0));
    final executor = AICanvasActionExecutor(
      nodesNotifier: nodes,
      edgesNotifier: container.read(documentEdgesProvider.notifier),
    );
    final transform = AICanvasAction.transformCanvasObjects(
      transforms: [
        AICanvasNodeTransform(
          nodeId: 'transform-agent-node',
          width: 240,
          height: 120,
          rotation: 1.5707963267948966,
        ),
      ],
    );
    final preview = await executor.preview(transform);
    expect(preview.plannedNodes.single.width, 240);
    expect(nodes.nodes.single.width, 100);
    expect(
      (await executor.executePreview(preview, confirmed: true)).isSuccess,
      isTrue,
    );
    expect(nodes.nodes.single.rotation, closeTo(1.5707963, 0.0001));

    final style = AICanvasAction.updateCanvasObjects(
      edits: [
        AICanvasNodePropertiesEdit(
          nodeId: 'transform-agent-node',
          name: 'Renamed flow',
          visible: false,
          opacity: 0.5,
          fillColor: 0xFF00FF00,
          strokeColor: 0xFF000000,
        ),
      ],
    );
    expect((await executor.execute(style, confirmed: true)).isSuccess, isTrue);
    final changed = nodes.nodes.single;
    expect(changed.name, 'Renamed flow');
    expect(changed.visible, isFalse);
    expect(changed.opacity, 0.5);
    expect((changed.payload as ShapePayload).fill.toARGB32(), 0xFF00FF00);
    nodes.undo();
    expect(nodes.nodes.single.name, isNull);
    expect(nodes.nodes.single.visible, isTrue);
    expect(
      (nodes.nodes.single.payload as ShapePayload).fill.toARGB32(),
      (ShapePayload().fill.toARGB32()),
    );
  });

  test('agent connector edits are one undoable history command', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final nodes = container.read(documentNodesProvider.notifier);
    nodes.addNode(_rectangle('edge-edit-a', 0, 0));
    nodes.addNode(_rectangle('edge-edit-b', 120, 0));
    container
        .read(documentEdgesProvider.notifier)
        .addEdge(
          const CanvasEdge(
            id: 'edge-edit-target',
            sourceNodeId: 'edge-edit-a',
            targetNodeId: 'edge-edit-b',
            label: 'Old',
          ),
        );
    final executor = AICanvasActionExecutor(
      nodesNotifier: nodes,
      edgesNotifier: container.read(documentEdgesProvider.notifier),
    );
    final action = AICanvasAction.updateCanvasConnectors(
      edits: [
        AICanvasConnectorEdit(
          edgeId: 'edge-edit-target',
          label: 'Approved',
          routing: 'curved',
          isAnimated: true,
        ),
      ],
    );

    final preview = await executor.preview(action);
    expect(preview.plannedEdges.single.label, 'Approved');
    expect(container.read(documentEdgesProvider).single.label, 'Old');
    expect(
      (await executor.executePreview(preview, confirmed: true)).isSuccess,
      isTrue,
    );
    expect(container.read(documentEdgesProvider).single.label, 'Approved');
    expect(
      container.read(documentEdgesProvider).single.routing,
      ConnectorRouting.curved,
    );
    expect(container.read(documentEdgesProvider).single.isAnimated, isTrue);
    nodes.undo();
    expect(container.read(documentEdgesProvider).single.label, 'Old');
    expect(
      container.read(documentEdgesProvider).single.routing,
      ConnectorRouting.orthogonal,
    );
  });

  test('agent cannot move locked canvas objects', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final locked = _rectangle(
      'locked-agent-node',
      10,
      20,
    ).copyWith(locked: true);
    container.read(documentNodesProvider.notifier).addNode(locked);
    final executor = AICanvasActionExecutor(
      nodesNotifier: container.read(documentNodesProvider.notifier),
      edgesNotifier: container.read(documentEdgesProvider.notifier),
    );
    final action = AICanvasAction.moveCanvasObjects(
      moves: [
        AICanvasNodeMove(nodeId: locked.id, position: const Offset(80, 90)),
      ],
    );

    final preview = await executor.preview(action);
    final result = await executor.execute(action, confirmed: true);

    expect(preview.status, AICanvasActionStatus.rejected);
    expect(result.status, AICanvasActionStatus.rejected);
    expect(container.read(documentNodesProvider).single.x, 10);
    expect(container.read(documentNodesProvider).single.y, 20);
  });

  test('agent text edits are previewed, applied, and undoable', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final nodes = container.read(documentNodesProvider.notifier);
    nodes.addNode(
      CanvasNode(
        id: 'agent-edit-note',
        type: NodeType.stickyNote,
        x: 20,
        y: 30,
        width: 220,
        height: 160,
        payload: StickyNotePayload(text: 'Draft'),
      ),
    );
    final notifier = container.read(
      aiCanvasTransactionProvider('project-edit-agent-text').notifier,
    );
    final action = AICanvasAction.updateCanvasText(
      edits: [AICanvasTextEdit(nodeId: 'agent-edit-note', text: 'Reviewed')],
    );
    final entry = await notifier.previewAction(action);

    expect(
      (entry?.preview?.plannedNodes.single.payload as StickyNotePayload).text,
      'Reviewed',
    );
    expect(
      (container.read(documentNodesProvider).single.payload
              as StickyNotePayload)
          .text,
      'Draft',
    );
    final result = await notifier.apply(entry!.id);
    expect(result?.isSuccess, isTrue);
    expect(
      (container.read(documentNodesProvider).single.payload
              as StickyNotePayload)
          .text,
      'Reviewed',
    );
    expect(await notifier.undo(entry.id), isTrue);
    expect(
      (container.read(documentNodesProvider).single.payload
              as StickyNotePayload)
          .text,
      'Draft',
    );
  });

  test('apply and undo keep one AI transaction in editor history', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final nodes = container.read(documentNodesProvider.notifier);
    nodes.addNode(_rectangle('a', 0, 0));
    nodes.addNode(_rectangle('b', 300, 0));
    final notifier = container.read(
      aiCanvasTransactionProvider('project-2').notifier,
    );
    final entry = await notifier.previewAction(
      AICanvasAction.tidyNodes(
        selectionIds: const ['a', 'b'],
        strategy: 'vertical',
        gap: 20,
      ),
    );

    final result = await notifier.apply(entry!.id);
    expect(result?.isSuccess, isTrue);
    expect(
      notifier.state.entries.first.phase,
      AICanvasTransactionPhase.applied,
    );
    expect(container.read(documentNodesProvider).last.y, greaterThan(0));

    expect(await notifier.undo(entry.id), isTrue);
    expect(notifier.state.entries.first.phase, AICanvasTransactionPhase.undone);
    expect(container.read(documentNodesProvider).map((node) => node.x), [
      0,
      300,
    ]);
  });

  test('stale previews are rejected and remain non-destructive', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final nodes = container.read(documentNodesProvider.notifier);
    nodes.addNode(_rectangle('a', 0, 0));
    nodes.addNode(_rectangle('b', 300, 0));
    final notifier = container.read(
      aiCanvasTransactionProvider('project-3').notifier,
    );
    final entry = await notifier.previewAction(
      AICanvasAction.tidyNodes(selectionIds: const ['a', 'b']),
    );
    nodes.updateTransientNode(_rectangle('a', 20, 0));

    final result = await notifier.apply(entry!.id);

    expect(result?.status, AICanvasActionStatus.rejected);
    expect(
      notifier.state.entries.first.phase,
      AICanvasTransactionPhase.rejected,
    );
    expect(container.read(documentNodesProvider).first.x, 20);
  });

  test('transaction history strips generated runtime URLs', () async {
    final now = DateTime.utc(2026, 9, 23);
    final job = AIJob(
      id: 'job-runtime-history',
      projectId: 'project-history',
      capability: AICapability.textToImage,
      prompt: 'generated',
      resultAssetUrl: 'https://cdn.example.test/out.png?token=secret',
      resultImageUrls: const ['blob:https://example.test/runtime'],
      createdAt: now,
      updatedAt: now,
    );
    final action = AICanvasAction.placeGeneratedOutput(job: job);
    final entry = AICanvasTransactionEntry(
      id: 'tx-runtime-history',
      projectId: 'project-history',
      action: action,
      createdAt: now,
      updatedAt: now,
    );
    final encoded = entry.toJson().toString();

    expect(encoded, isNot(contains('token=secret')));
    expect(encoded, isNot(contains('blob:')));
    expect(encoded, isNot(contains('out.png')));
  });

  test(
    'transaction history persists action state and can be reloaded',
    () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final nodes = container.read(documentNodesProvider.notifier);
      nodes.addNode(_rectangle('a', 0, 0));
      nodes.addNode(_rectangle('b', 100, 0));
      final notifier = container.read(
        aiCanvasTransactionProvider('project-4').notifier,
      );
      final entry = await notifier.previewAction(
        AICanvasAction.groupNodes(selectionIds: const ['a', 'b']),
      );
      await notifier.reject(entry!.id);

      final restored = await LocalStorageService().loadAICanvasTransactions(
        'project-4',
      );

      expect(restored, hasLength(1));
      expect(restored.single.action.type, AICanvasActionType.groupNodes);
      expect(restored.single.phase, AICanvasTransactionPhase.rejected);
    },
  );

  testWidgets('review card keeps mutation actions inside a compact surface', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var applied = 0;
    final now = DateTime.utc(2026, 9, 13);
    final action = AICanvasAction.groupNodes(selectionIds: const ['a', 'b']);
    final entry = AICanvasTransactionEntry(
      id: 'tx-1',
      projectId: 'project-5',
      action: action,
      preview: AICanvasActionPreview(
        action: action,
        status: AICanvasActionStatus.confirmationRequired,
        text: 'Group selected nodes.',
        documentFingerprint: 'fingerprint',
      ),
      createdAt: now,
      updatedAt: now,
    );

    await tester.pumpWidget(
      testApp(
        SizedBox(
          width: 288,
          child: AICanvasTransactionCard(
            entry: entry,
            onApply: () => applied++,
            onInsert: () {},
            onReplace: () {},
            onReject: () {},
          ),
        ),
      ),
    );

    final card = tester.getRect(find.byType(AICanvasTransactionCard));
    expect(card.left, greaterThanOrEqualTo(0));
    expect(card.right, lessThanOrEqualTo(320));
    expect(find.text('Group selected nodes.'), findsOneWidget);
    for (final label in ['Apply', 'Reject']) {
      final button = tester.getRect(find.text(label));
      expect(button.left, greaterThanOrEqualTo(card.left));
      expect(button.right, lessThanOrEqualTo(card.right));
      expect(button.top, greaterThanOrEqualTo(card.top));
      expect(button.bottom, lessThanOrEqualTo(card.bottom));
    }
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();
    expect(applied, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('keeps the full AI review summary at 200% text scale', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final summary = List.filled(
      4,
      'AI preview preserves selected nodes and connector relationships before changes are applied.',
    ).join(' ');
    final now = DateTime.utc(2026, 9, 13);
    final action = AICanvasAction.groupNodes(selectionIds: const ['a', 'b']);
    final entry = AICanvasTransactionEntry(
      id: 'tx-long-summary',
      projectId: 'project-long-summary',
      action: action,
      preview: AICanvasActionPreview(
        action: action,
        status: AICanvasActionStatus.confirmationRequired,
        text: summary,
        documentFingerprint: 'fingerprint',
      ),
      createdAt: now,
      updatedAt: now,
    );

    await tester.pumpWidget(
      testApp(
        MediaQuery(
          data: MediaQueryData.fromView(
            tester.view,
          ).copyWith(textScaler: const TextScaler.linear(2)),
          child: SingleChildScrollView(
            child: SizedBox(
              width: 288,
              child: AICanvasTransactionCard(
                entry: entry,
                onApply: () {},
                onReject: () {},
              ),
            ),
          ),
        ),
      ),
    );

    final summaryFinder = find.text(summary);
    expect(summaryFinder, findsOneWidget);
    final summaryText = tester.widget<Text>(summaryFinder);
    expect(summaryText.maxLines, isNull);
    expect(summaryText.overflow, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('transaction review host bounds a persisted local card', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final action = AICanvasAction.groupNodes(selectionIds: const ['a', 'b']);
    final now = DateTime.utc(2026, 9, 13);
    final entry = AICanvasTransactionEntry(
      id: 'local-review-entry',
      projectId: 'review-host',
      action: action,
      text: 'Group selected nodes.',
      createdAt: now,
      updatedAt: now,
    );
    await LocalStorageService().saveAICanvasTransactions('review-host', [
      entry,
    ]);

    await tester.pumpWidget(
      ProviderScope(
        child: testApp(
          const SingleChildScrollView(
            child: AICanvasTransactionReview(projectId: 'review-host'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final review = tester.getRect(find.byType(AICanvasTransactionReview));
    final card = tester.getRect(find.byType(AICanvasTransactionCard));
    expect(review.left, greaterThanOrEqualTo(0));
    expect(review.right, lessThanOrEqualTo(320));
    expect(card.left, greaterThanOrEqualTo(review.left));
    expect(card.right, lessThanOrEqualTo(review.right));
    expect(find.text('Group selected nodes.'), findsOneWidget);
    for (final label in ['Apply', 'Reject']) {
      final bounds = tester.getRect(find.text(label));
      expect(bounds.left, greaterThanOrEqualTo(card.left));
      expect(bounds.right, lessThanOrEqualTo(card.right));
      expect(bounds.top, greaterThanOrEqualTo(card.top));
      expect(bounds.bottom, lessThanOrEqualTo(card.bottom));
    }
    expect(tester.takeException(), isNull);
  });
  test('read-only transactions reject canvas mutations', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final nodes = container.read(documentNodesProvider.notifier);
    nodes.addNode(_rectangle('a', 0, 0));
    nodes.addNode(_rectangle('b', 300, 0));
    final executor = AICanvasActionExecutor(
      nodesNotifier: nodes,
      edgesNotifier: container.read(documentEdgesProvider.notifier),
      readOnly: true,
    );

    final preview = await executor.preview(
      AICanvasAction.tidyNodes(selectionIds: const ['a', 'b']),
    );
    final result = await executor.execute(
      AICanvasAction.tidyNodes(selectionIds: const ['a', 'b']),
      confirmed: true,
    );

    expect(preview.status, AICanvasActionStatus.rejected);
    expect(result.status, AICanvasActionStatus.rejected);
    expect(container.read(documentNodesProvider).map((node) => node.x), [
      0,
      300,
    ]);
  });

  test('rejects the legacy fabricated agentArrange proposal', () {
    expect(
      () => AICanvasAction.fromAssistant(
        const AIAssistantAction(
          actionType: 'agentArrange',
          payload: {'align': 'smart_grid'},
          description: 'Unverified layout suggestion.',
        ),
      ),
      throwsA(isA<AICanvasActionValidationException>()),
    );
  });

  testWidgets('Generate panel fits narrow view without review card', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(353, 768);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container
        .read(aiCreativeEngineProvider.notifier)
        .setCapability(AICapability.textToImage);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: testApp(const AIPanel(projectId: 'generate-panel')),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('OUTPUT SEMANTICS'), findsNothing);
    expect(find.byType(AICanvasTransactionReview), findsNothing);
    expect(find.byTooltip('Add or choose output'), findsOneWidget);
    expect(find.text('Generate'), findsOneWidget);
    expect(find.text('Enhance'), findsNothing);
    await tester.tap(find.byTooltip('Show options'));
    await tester.pumpAndSettle();
    expect(find.text('OUTPUT SEMANTICS'), findsOneWidget);

    final panelContext = tester.element(find.byType(AIPanel));
    ProviderScope.containerOf(panelContext)
        .read(aiCreativeEngineProvider.notifier)
        .setCategory(AICreativeCategory.aiAssistant);
    await tester.pumpAndSettle();

    // Assistant category header reads 'AI AGENT' (panel redesign); assert
    // that exact visible header instead of the former bare 'Agent' tab.
    expect(find.text('AI AGENT'), findsOneWidget);
    expect(find.text('OUTPUT SEMANTICS'), findsNothing);
    expect(find.byKey(const ValueKey('ai-composer-send')), findsOneWidget);
  });
}

CanvasNode _rectangle(String id, double x, double y) => CanvasNode(
  id: id,
  type: NodeType.rectangle,
  x: x,
  y: y,
  width: 100,
  height: 80,
  payload: ShapePayload(),
);
