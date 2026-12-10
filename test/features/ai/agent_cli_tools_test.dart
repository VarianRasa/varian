import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/connector_edge.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/ai/data/agent_cli_tools.dart';
import 'package:varian/features/ai/data/ai_canvas_actions.dart';
import 'package:varian/features/ai/domain/agent_cli_session.dart';
import 'package:varian/features/ai/domain/ai_copilot_context.dart';

void main() {
  group('AgentCliToolDispatcher', () {
    test('reads only the current bounded canvas context', () async {
      final backend = _FakeBackend();
      final dispatcher = backend.dispatcher();

      final result = await dispatcher.dispatch(
        sessionId: 'session-1',
        projectId: 'project-1',
        documentId: 'document-1',
        toolName: 'get_context',
        arguments: const {},
      );

      expect(result.ok, isTrue);
      final context = result.data['context'] as Map<String, Object?>;
      expect(context['projectId'], 'project-1');
      expect(context['nodes'], hasLength(1));
    });

    test('paginates and searches the complete active canvas', () async {
      final backend = _FakeBackend();
      final nodes = List.generate(
        125,
        (index) => CanvasNode(
          id: 'node-$index',
          type: NodeType.rectangle,
          x: index.toDouble(),
          y: 0,
          width: 100,
          height: 80,
          name: 'Canvas item $index',
          payload: ShapePayload(label: 'Canvas item $index'),
        ),
      );
      backend.context = AgentCliToolContext(
        userId: 'user-1',
        projectId: 'project-1',
        documentId: 'document-1',
        canEditCanvas: true,
        snapshot: AICopilotContextSnapshot.fromCanvas(
          projectId: 'project-1',
          scope: AICopilotContextScope.project,
          allNodes: nodes.take(100),
        ),
        nodes: nodes,
        edges: const [
          CanvasEdge(
            id: 'edge-last-page',
            sourceNodeId: 'node-123',
            targetNodeId: 'node-124',
            label: 'Final connection',
          ),
        ],
      );
      final dispatcher = backend.dispatcher();

      final page = await dispatcher.dispatch(
        sessionId: 'session-1',
        projectId: 'project-1',
        documentId: 'document-1',
        toolName: 'get_context',
        arguments: const {'offset': 100, 'limit': 25},
      );
      final context = page.data['context'] as Map<String, Object?>;
      expect(context['totalNodes'], 125);
      expect(context['nodes'], hasLength(25));
      expect(context['hasMoreNodes'], isFalse);

      final search = await dispatcher.dispatch(
        sessionId: 'session-1',
        projectId: 'project-1',
        documentId: 'document-1',
        toolName: 'search_canvas_nodes',
        arguments: const {'query': 'node-124'},
      );
      final results = search.data['results'] as List<Object?>;
      expect(results, hasLength(1));
      expect((results.single as Map)['id'], 'node-124');

      final connectors = await dispatcher.dispatch(
        sessionId: 'session-1',
        projectId: 'project-1',
        documentId: 'document-1',
        toolName: 'search_canvas_connectors',
        arguments: const {'query': 'Final connection'},
      );
      expect(connectors.data['results'], hasLength(1));

      final proposal = await dispatcher.dispatch(
        sessionId: 'session-1',
        projectId: 'project-1',
        documentId: 'document-1',
        toolName: 'move_canvas_objects',
        arguments: const {
          'moves': [
            {'nodeId': 'node-124', 'x': 500, 'y': 500},
          ],
        },
      );
      expect(proposal.ok, isFalse); // The fake terminal denies the proposal.
      expect(backend.previewCount, 1);
      expect(backend.approvalCount, 1);
    });

    test('rejects an unknown tool name', () async {
      final result = await _FakeBackend().dispatcher().dispatch(
        sessionId: 'session-1',
        projectId: 'project-1',
        documentId: 'document-1',
        toolName: 'execute_shell',
        arguments: const {},
      );

      expect(result.ok, isFalse);
      expect(result.error, contains('Unknown'));
    });

    test(
      'registers native canvas edit tools and normalizes tool inputs',
      () async {
        final names = agentCliToolDefinitions.map((tool) => tool.name).toSet();
        expect(
          names,
          containsAll({
            'search_canvas_nodes',
            'search_canvas_connectors',
            'delete_canvas_objects',
            'duplicate_canvas_objects',
            'transform_canvas_objects',
            'update_canvas_objects',
            'reorder_canvas_layers',
            'ungroup_canvas_objects',
            'update_canvas_connectors',
            'delete_canvas_connectors',
            'undo_canvas',
            'redo_canvas',
          }),
        );

        final backend = _FakeBackend();
        final result = await backend.dispatcher().dispatch(
          sessionId: 'session-1',
          projectId: 'project-1',
          documentId: 'document-1',
          toolName: 'transform_canvas_objects',
          arguments: const {
            'transforms': [
              {'nodeId': 'note-1', 'width': 300, 'rotationDegrees': 90},
            ],
          },
        );

        expect(result.ok, isFalse); // The fake terminal denies the proposal.
        final action = backend.approvalPayloads.single['typedAction'] as Map;
        expect(action['actionType'], 'transformCanvasObjects');
        final payload = action['payload'] as Map;
        final transform = (payload['transforms'] as List).single as Map;
        expect(transform['rotation'], closeTo(1.5707963, 0.0001));
        expect(transform['width'], 300);
      },
    );

    test('undo and redo use reviewed, current canvas history', () async {
      final backend = _FakeBackend()..approve = (_) async => true;
      var approvalIndex = 0;
      final dispatcher = backend.dispatcher(
        approvalIdFactory: () => 'history-approval-${++approvalIndex}',
      );

      final undo = await dispatcher.dispatch(
        sessionId: 'session-1',
        projectId: 'project-1',
        documentId: 'document-1',
        toolName: 'undo_canvas',
        arguments: const {},
      );

      expect(undo.ok, isTrue);
      expect(undo.data['action'], 'undoCanvas');
      expect(backend.historyApplyCount, 1);
      expect(backend.lastHistoryRedo, isFalse);
      expect(backend.lastHistoryTransactionId, 'transaction-undo');
      expect(backend.approvalPayloads.single['action'], 'undoCanvas');
      expect(backend.approvalPayloads.single['targetIds'], ['note-1']);

      backend.history = AgentCliCanvasHistoryState(
        undoDepth: 0,
        redoDepth: 1,
        redoBoundary: Object(),
      );
      final redo = await dispatcher.dispatch(
        sessionId: 'session-1',
        projectId: 'project-1',
        documentId: 'document-1',
        toolName: 'redo_canvas',
        arguments: const {},
      );

      expect(redo.ok, isTrue);
      expect(redo.data['action'], 'redoCanvas');
      expect(backend.historyApplyCount, 2);
      expect(backend.lastHistoryRedo, isTrue);
      expect(backend.lastHistoryTransactionId, isNull);
      expect(backend.approvalPayloads.last['action'], 'redoCanvas');
    });

    test('does not apply history after its preview becomes stale', () async {
      final backend = _FakeBackend();
      backend.approve = (_) async {
        backend.history = AgentCliCanvasHistoryState(
          undoDepth: 1,
          redoDepth: 0,
          undoTransactionId: 'transaction-undo',
          undoBoundary: Object(),
        );
        return true;
      };

      final result = await backend.dispatcher().dispatch(
        sessionId: 'session-1',
        projectId: 'project-1',
        documentId: 'document-1',
        toolName: 'undo_canvas',
        arguments: const {},
      );

      expect(result.ok, isFalse);
      expect(result.data['status'], 'stale_history');
      expect(backend.historyApplyCount, 0);
    });

    test(
      'rejects a mutation that targets a node outside the snapshot',
      () async {
        final backend = _FakeBackend();
        final result = await backend.dispatcher().dispatch(
          sessionId: 'session-1',
          projectId: 'project-1',
          documentId: 'document-1',
          toolName: 'move_canvas_objects',
          arguments: const {
            'moves': [
              {'nodeId': 'outside-node', 'x': 20, 'y': 30},
            ],
          },
        );

        expect(result.ok, isFalse);
        expect(result.error, contains('outside'));
        expect(backend.previewCount, 0);
        expect(backend.approvalCount, 0);
      },
    );

    test('denies mutations when the current canvas is read-only', () async {
      final backend = _FakeBackend()
        ..context = _FakeBackend.contextValue(canEdit: false);
      final result = await backend.dispatcher().dispatch(
        sessionId: 'session-1',
        projectId: 'project-1',
        documentId: 'document-1',
        toolName: 'create_canvas_objects',
        arguments: const {
          'objects': [
            {'type': 'sticky_note', 'text': 'Hello', 'x': 1, 'y': 2},
          ],
        },
      );

      expect(result.ok, isFalse);
      expect(result.error, contains('permission'));
      expect(backend.previewCount, 0);
      expect(backend.approvalCount, 0);
    });

    test('rejects a mutation if terminal approval is unavailable', () async {
      final backend = _FakeBackend()..approve = null;
      final result = await backend.dispatcher().dispatch(
        sessionId: 'session-1',
        projectId: 'project-1',
        documentId: 'document-1',
        toolName: 'create_canvas_objects',
        arguments: const {
          'objects': [
            {'type': 'sticky_note', 'text': 'Hello', 'x': 1, 'y': 2},
          ],
        },
      );

      expect(result.ok, isFalse);
      expect(backend.applyCount, 0);
      expect(backend.rejectCount, 1);
    });

    test('applies an approved typed transaction exactly once', () async {
      final backend = _FakeBackend()..approve = (_) async => true;
      final result = await backend.dispatcher().dispatch(
        sessionId: 'session-1',
        projectId: 'project-1',
        documentId: 'document-1',
        toolName: 'create_canvas_objects',
        arguments: const {
          'objects': [
            {'type': 'sticky_note', 'text': 'Hello', 'x': 1, 'y': 2},
          ],
        },
      );

      expect(result.ok, isTrue);
      expect(result.data['status'], 'applied');
      expect(backend.approvalCount, 1);
      expect(backend.applyCount, 1);
      expect(backend.approvalPayloads.single['approvalId'], 'approval-1');
      expect(backend.approvalPayloads.single['action'], 'createCanvasObjects');
    });

    test('rejects a denied proposal without applying it', () async {
      final backend = _FakeBackend()..approve = (_) async => false;
      final result = await backend.dispatcher().dispatch(
        sessionId: 'session-1',
        projectId: 'project-1',
        documentId: 'document-1',
        toolName: 'create_canvas_objects',
        arguments: const {
          'objects': [
            {'type': 'sticky_note', 'text': 'Hello', 'x': 1, 'y': 2},
          ],
        },
      );

      expect(result.ok, isFalse);
      expect(result.data['status'], 'rejected');
      expect(backend.applyCount, 0);
      expect(backend.rejectCount, 1);
    });

    test(
      'rejects when the project or document changes during approval',
      () async {
        final backend = _FakeBackend();
        backend.approve = (_) async {
          backend.context = _FakeBackend.contextValue(documentId: 'document-2');
          return true;
        };
        final result = await backend.dispatcher().dispatch(
          sessionId: 'session-1',
          projectId: 'project-1',
          documentId: 'document-1',
          toolName: 'create_canvas_objects',
          arguments: const {
            'objects': [
              {'type': 'sticky_note', 'text': 'Hello', 'x': 1, 'y': 2},
            ],
          },
        );

        expect(result.ok, isFalse);
        expect(result.error, contains('changed'));
        expect(backend.applyCount, 0);
        expect(backend.rejectCount, 1);
      },
    );

    test('rechecks edit permission after terminal approval', () async {
      final backend = _FakeBackend();
      backend.approve = (_) async {
        backend.context = _FakeBackend.contextValue(canEdit: false);
        return true;
      };
      final result = await backend.dispatcher().dispatch(
        sessionId: 'session-1',
        projectId: 'project-1',
        documentId: 'document-1',
        toolName: 'create_canvas_objects',
        arguments: const {
          'objects': [
            {'type': 'sticky_note', 'text': 'Hello', 'x': 1, 'y': 2},
          ],
        },
      );

      expect(result.ok, isFalse);
      expect(result.error, contains('permission'));
      expect(backend.applyCount, 0);
      expect(backend.rejectCount, 1);
    });

    test('does not reuse an approval ID for a later proposal', () async {
      final backend = _FakeBackend()..approve = (_) async => false;
      final dispatcher = backend.dispatcher(
        approvalIdFactory: () => 'duplicate-approval',
      );
      final arguments = const {
        'objects': [
          {'type': 'sticky_note', 'text': 'Hello', 'x': 1, 'y': 2},
        ],
      };

      final first = await dispatcher.dispatch(
        sessionId: 'session-1',
        projectId: 'project-1',
        documentId: 'document-1',
        toolName: 'create_canvas_objects',
        arguments: arguments,
      );
      final second = await dispatcher.dispatch(
        sessionId: 'session-1',
        projectId: 'project-1',
        documentId: 'document-1',
        toolName: 'create_canvas_objects',
        arguments: arguments,
      );

      expect(first.ok, isFalse);
      expect(second.ok, isFalse);
      expect(backend.approvalCount, 1);
      expect(backend.applyCount, 0);
    });

    test('media denial submits no generation job', () async {
      final backend = _FakeBackend()..approve = (_) async => false;
      final result = await backend.dispatcher().dispatch(
        sessionId: 'session-1',
        projectId: 'project-1',
        documentId: 'document-1',
        toolName: 'generate_image',
        arguments: const {'prompt': 'A quiet blue room'},
      );

      expect(result.ok, isFalse);
      expect(backend.mediaSubmissionCount, 0);
      expect(backend.approvalPayloads.single['provider'], 'configured-image');
      expect(backend.approvalPayloads.single['model'], 'image-model');
      expect(backend.approvalPayloads.single['outputSemantics'], 'Insert');
      expect(
        backend.approvalPayloads.single.containsKey('estimatedCost'),
        isFalse,
      );
    });

    test('3D generation rejects a non-image source before approval', () async {
      final backend = _FakeBackend()..approve = (_) async => true;
      final result = await backend.dispatcher().dispatch(
        sessionId: 'session-1',
        projectId: 'project-1',
        documentId: 'document-1',
        toolName: 'generate_3d',
        arguments: const {
          'prompt': 'A small ceramic vase',
          'sourceNodeId': 'note-1',
        },
      );

      expect(result.ok, isFalse);
      expect(result.data['status'], 'invalid_source');
      expect(backend.approvalCount, 0);
      expect(backend.mediaSubmissionCount, 0);
    });

    test(
      'approved media continues after the CLI session disconnects',
      () async {
        final backend = _FakeBackend();
        backend.providerSettingsBinding = 'private-provider-route-binding';
        var terminalDisconnected = false;
        backend.approve = (_) async {
          terminalDisconnected = true;
          return true;
        };
        final dispatcher = backend.dispatcher(
          resolveContextOverride:
              ({
                required sessionId,
                required projectId,
                required documentId,
              }) async => terminalDisconnected ? null : backend.context,
          resolveApprovedMediaContext:
              ({
                required sessionId,
                required projectId,
                required documentId,
              }) async => backend.context,
        );

        final result = await dispatcher.dispatch(
          sessionId: 'session-1',
          projectId: 'project-1',
          documentId: 'document-1',
          toolName: 'generate_image',
          arguments: const {'prompt': 'A quiet blue room'},
        );

        expect(result.ok, isTrue);
        expect(backend.mediaSubmissionCount, 1);
        expect(backend.lastMediaRequest!.documentId, 'document-1');
        expect(
          backend.lastMediaRequest!.providerSettingsBinding,
          'private-provider-route-binding',
        );
        expect(
          backend.approvalPayloads.single.values,
          isNot(contains('private-provider-route-binding')),
        );
      },
    );

    test(
      'one media approval submits one job to the captured document',
      () async {
        final backend = _FakeBackend()..approve = (_) async => true;
        final result = await backend.dispatcher().dispatch(
          sessionId: 'session-1',
          projectId: 'project-1',
          documentId: 'document-1',
          toolName: 'generate_3d',
          arguments: const {'prompt': 'A small ceramic vase'},
        );

        expect(result.ok, isTrue);
        expect(backend.mediaSubmissionCount, 1);
        expect(backend.lastMediaRequest!.projectId, 'project-1');
        expect(backend.lastMediaRequest!.documentId, 'document-1');
        expect(backend.lastMediaRequest!.provider, 'configured-3d');
        expect(backend.lastMediaRequest!.model, 'model-3d');
      },
    );
  });
}

class _FakeBackend {
  AgentCliToolContext context = contextValue();
  AgentCliCanvasHistoryState history = AgentCliCanvasHistoryState(
    undoDepth: 1,
    redoDepth: 0,
    undoTransactionId: 'transaction-undo',
    undoSummary: 'Undo the most recent canvas change',
    undoTargetIds: const ['note-1'],
    undoBoundary: Object(),
  );
  Future<bool> Function(Map<String, Object?>)? approve = (_) async => false;
  int previewCount = 0;
  int applyCount = 0;
  int rejectCount = 0;
  int approvalCount = 0;
  int mediaSubmissionCount = 0;
  int historyApplyCount = 0;
  bool? lastHistoryRedo;
  String? lastHistoryTransactionId;
  AgentCliMediaJobRequest? lastMediaRequest;
  String? providerSettingsBinding;
  final approvalPayloads = <Map<String, Object?>>[];

  static AgentCliToolContext contextValue({
    String userId = 'user-1',
    String projectId = 'project-1',
    String documentId = 'document-1',
    bool canEdit = true,
  }) {
    final note = CanvasNode(
      id: 'note-1',
      type: NodeType.stickyNote,
      x: 10,
      y: 20,
      width: 220,
      height: 140,
      payload: StickyNotePayload(text: 'A bounded note'),
    );
    return AgentCliToolContext(
      userId: userId,
      projectId: projectId,
      documentId: documentId,
      canEditCanvas: canEdit,
      snapshot: AICopilotContextSnapshot.fromCanvas(
        projectId: projectId,
        scope: AICopilotContextScope.project,
        allNodes: [note],
        selectedNodeIds: const ['note-1'],
      ),
      nodes: [note],
    );
  }

  AgentCliToolDispatcher dispatcher({
    String Function()? approvalIdFactory,
    AgentCliResolveToolContext? resolveContextOverride,
    AgentCliResolveToolContext? resolveApprovedMediaContext,
  }) => AgentCliToolDispatcher(
    sessionContext: const AgentCliReadyContext(
      userId: 'user-1',
      projectId: 'project-1',
      documentId: 'document-1',
    ),
    resolveContext:
        resolveContextOverride ??
        ({required sessionId, required projectId, required documentId}) async =>
            context,
    resolveApprovedMediaContext: resolveApprovedMediaContext,
    previewAction:
        ({required projectId, required documentId, required action}) async {
          previewCount++;
          return AgentCliActionProposal(
            transactionId: 'transaction-$previewCount',
            action: action,
            summary: 'Apply ${action.type.wireName}',
            previewText: 'A bounded canvas change',
          );
        },
    applyAction:
        ({
          required projectId,
          required documentId,
          required transactionId,
        }) async {
          applyCount++;
          return {
            'ok': true,
            'status': 'applied',
            'transactionId': transactionId,
          };
        },
    rejectAction: ({required projectId, required transactionId}) async {
      rejectCount++;
    },
    resolveCanvasHistory: ({required projectId, required documentId}) async =>
        history,
    applyCanvasHistoryAction:
        ({
          required projectId,
          required documentId,
          required redo,
          transactionId,
        }) async {
          historyApplyCount++;
          lastHistoryRedo = redo;
          lastHistoryTransactionId = transactionId;
          return true;
        },
    requestApproval:
        ({
          required sessionId,
          required approvalId,
          required type,
          required payload,
          required timeout,
        }) async {
          approvalCount++;
          approvalPayloads.add(payload);
          return approve?.call(payload) ?? false;
        },
    resolveMediaConfirmation:
        ({required context, required toolName, required arguments}) async =>
            AgentCliMediaConfirmation(
              provider: toolName == 'generate_3d'
                  ? 'configured-3d'
                  : 'configured-image',
              model: toolName == 'generate_3d' ? 'model-3d' : 'image-model',
              outputSemantics: 'Insert',
              sourceSummary: 'No source image',
              billingNotice: 'Provider charges may apply.',
              providerSettingsBinding: providerSettingsBinding,
            ),
    submitMediaJob: (request) async {
      mediaSubmissionCount++;
      lastMediaRequest = request;
      return {'ok': true, 'status': 'submitted', 'jobId': 'job-1'};
    },
    approvalIdFactory: approvalIdFactory ?? () => 'approval-$previewCount',
  );
}
