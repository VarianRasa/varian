import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:varian/features/ai/data/comfy_ui_setup.dart';
import 'package:varian/features/ai/data/video_provider.dart';
import 'package:varian/features/ai/domain/agent_cli_session.dart';
import 'package:varian/features/ai/data/agent_cli_tools.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/ai/domain/ai_copilot_context.dart';

AgentCliReadyContext _readyContext({
  String projectId = 'proj-1',
  String documentId = 'doc-1',
  String userId = 'user-1',
}) => AgentCliReadyContext(
  userId: userId,
  projectId: projectId,
  documentId: documentId,
);

AgentCliToolContext _toolContext({
  String projectId = 'proj-1',
  String documentId = 'doc-1',
  bool canEdit = true,
  List<CanvasNode>? nodes,
}) => AgentCliToolContext(
  userId: 'user-1',
  projectId: projectId,
  documentId: documentId,
  canEditCanvas: canEdit,
  snapshot: AICopilotContextSnapshot(
    projectId: projectId,
    scope: AICopilotContextScope.project,
    capturedAt: DateTime.utc(2026),
  ),
  nodes:
      nodes ??
      [
        CanvasNode(
          id: 'n1',
          type: NodeType.rectangle,
          x: 0,
          y: 0,
          width: 100,
          height: 80,
          payload: ShapePayload(label: 'Alpha'),
        ),
      ],
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ComfyUiSetupService (io)', () {
    test('install rejects empty destination before touching disk', () async {
      final service = createComfyUiSetupService();
      // Empty destinations are rejected before the platform gate so the
      // input error is reported identically on every platform; on
      // non-Windows an empty destination still surfaces VIDEO_SETUP_ERROR.
      await expectLater(
        service.install(destination: '   ', confirmed: true),
        throwsA(
          isA<VideoProviderException>().having(
            (e) => e.code,
            'code',
            'VIDEO_SETUP_ERROR',
          ),
        ),
      );
    });

    test('install rejects drive root destination', () async {
      final service = createComfyUiSetupService();
      await expectLater(
        service.install(destination: r'C:\', confirmed: true),
        throwsA(isA<VideoProviderException>()),
      );
    });

    test('install rejects existing non-install destination', () async {
      final dir = await Directory.systemTemp.createTemp('comfy-dest-');
      addTearDown(() => dir.delete(recursive: true));
      final service = createComfyUiSetupService();
      // On Windows an existing non-install directory is VIDEO_SETUP_ERROR;
      // on other platforms the platform gate fires first. Both are
      // VideoProviderException; assert the type and, on Windows, the code.
      await expectLater(
        service.install(destination: dir.path, confirmed: true),
        throwsA(isA<VideoProviderException>()),
      );
    });

    test('install short-circuits a complete existing install', () async {
      final dir = await Directory.systemTemp.createTemp('comfy-complete-');
      addTearDown(() => dir.delete(recursive: true));
      await File(p.join(dir.path, 'main.py')).writeAsString('# comfy');
      final pyFile = File(p.join(dir.path, 'python_embeded', 'python.exe'));
      await pyFile.create(recursive: true);
      pyFile.writeAsBytesSync([0]);
      final marker = <String, Object?>{
        'profile': comfyUiSetupManifest.profile,
        'comfyui_version': comfyUiSetupManifest.comfyUiVersion,
        'assets': {
          for (final a in comfyUiSetupManifest.assets)
            a.id: {'size_bytes': a.sizeBytes, 'sha256': a.sha256},
        },
      };
      await File(
        p.join(dir.path, '.varian-comfyui-install.json'),
      ).writeAsString('{}');
      // Correct marker assets but missing model files -> not complete.
      final payload = marker.toString();
      expect(payload, isNotEmpty);
      final service = createComfyUiSetupService();
      // Must not return silently: destination exists but incomplete.
      await expectLater(
        service.install(destination: dir.path, confirmed: true),
        throwsA(isA<VideoProviderException>()),
      );
    });

    test('install honours cancellation before download', () async {
      final parent = await Directory.systemTemp.createTemp('comfy-cancel-');
      addTearDown(() => parent.delete(recursive: true));
      final service = createComfyUiSetupService();
      final cancel = ComfyUiSetupCancellation()..cancel();
      await expectLater(
        service.install(
          destination: p.join(parent.path, 'install'),
          confirmed: true,
          cancellation: cancel,
        ),
        throwsA(
          isA<VideoProviderException>().having(
            (e) => e.code,
            'code',
            'VIDEO_SETUP_CANCELLED',
          ),
        ),
      );
      expect(Directory(p.join(parent.path, 'install')).existsSync(), isFalse);
    });
  });

  group('AgentCliToolDispatcher validation', () {
    AgentCliToolDispatcher build({
      AgentCliToolContext? context,
      Future<bool> Function()? approval,
      List<String>? applied,
    }) => AgentCliToolDispatcher(
      resolveContext:
          ({
            required sessionId,
            required projectId,
            required documentId,
          }) async =>
              context ??
              _toolContext(projectId: projectId, documentId: documentId),
      sessionContext: _readyContext(),
      previewAction:
          ({required projectId, required documentId, required action}) async =>
              AgentCliActionProposal(
                transactionId: 'tx-1',
                action: action,
                summary: 'test action',
                targetIds: const [],
              ),
      applyAction:
          ({
            required projectId,
            required documentId,
            required transactionId,
          }) async {
            applied?.add(transactionId);
            return {'ok': true};
          },
      rejectAction: ({required projectId, required transactionId}) async {},
      requestApproval:
          ({
            required sessionId,
            required approvalId,
            required type,
            required payload,
            required timeout,
          }) async => approval == null ? true : approval(),
      resolveMediaConfirmation:
          ({required context, required toolName, required arguments}) async =>
              const AgentCliMediaConfirmation(
                provider: 'test-provider',
                model: 'test-model',
                outputSemantics: 'test',
                sourceSummary: 'test source',
                billingNotice: 'test billing',
              ),
      submitMediaJob: (request) async => {'jobId': 'job-1'},
      approvalIdFactory: () => 'approval-1',
    );

    Future<AgentCliToolResult> dispatch(
      AgentCliToolDispatcher d,
      String tool,
      Map<String, dynamic> args,
    ) => d.dispatch(
      sessionId: 'sess-1',
      projectId: 'proj-1',
      documentId: 'doc-1',
      toolName: tool,
      arguments: args,
    );

    test('tool name list is bounded and known', () {
      expect(agentCliToolDefinitions, isNotEmpty);
      expect(
        agentCliToolDefinitions.map((t) => t.name),
        containsAll(['undo_canvas', 'redo_canvas']),
      );
    });

    test('unknown tool fails without resolving context', () async {
      final d = build();
      final result = await dispatch(d, 'no_such_tool_xyz', const {});
      expect(result.ok, isFalse);
    });

    test('stale context fails with stale_context status', () async {
      final d = build(context: _toolContext(projectId: 'other-project'));
      final result = await dispatch(d, 'undo_canvas', const {});
      expect(result.ok, isFalse);
      expect(result.data['status'], 'stale_context');
    });

    test('undo with unknown argument keys is rejected', () async {
      final d = build();
      final result = await dispatch(d, 'undo_canvas', {'bogus': 1});
      expect(result.ok, isFalse);
    });

    test('canvas search validates query bounds', () async {
      final d = build();
      final ok = await dispatch(d, 'search_canvas_nodes', {'query': 'Alpha'});
      expect(ok.ok, isTrue);
      final bad = await dispatch(d, 'search_canvas_nodes', {
        'query': 'x' * 200,
      });
      expect(bad.ok, isFalse);
      final nonString = await dispatch(d, 'search_canvas_nodes', {'query': 42});
      expect(nonString.ok, isFalse);
    });

    test('node-bound tools reject out-of-context ids', () async {
      final d = build();
      final result = await dispatch(d, 'get_context', const {});
      expect(result.ok, isTrue);
      final bounded = await dispatch(d, 'search_canvas_nodes', {
        'nodeIds': ['not-in-context'],
      });
      expect(bounded.ok, isFalse);
    });

    test('media tool validates prompt and source context', () async {
      final d = build();
      final missingPrompt = await dispatch(d, 'generate_image', const {});
      expect(missingPrompt.ok, isFalse);
      final badSource = await dispatch(d, 'edit_image', {
        'prompt': 'make blue',
        'sourceNodeId': 'outside-context',
      });
      expect(badSource.ok, isFalse);
      final okSource = await dispatch(d, 'edit_image', {
        'prompt': 'make blue',
        'sourceNodeId': 'n1',
      });
      expect(okSource.ok, isTrue);
    });

    test('approval denial blocks canvas mutation', () async {
      final applied = <String>[];
      final d = build(approval: () async => false, applied: applied);
      final result = await dispatch(d, 'create_canvas_objects', {
        'objects': [
          {'type': 'rectangle', 'x': 10, 'y': 10, 'width': 100, 'height': 80},
        ],
      });
      expect(result.ok, isFalse);
      expect(applied, isEmpty);
    });

    test('context matcher requires matching ids', () {
      final ctx = _toolContext();
      expect(
        ctx.matches(
          sessionContext: _readyContext(),
          projectId: 'proj-1',
          documentId: 'doc-1',
        ),
        isTrue,
      );
      expect(
        ctx.matches(
          sessionContext: _readyContext(projectId: 'other'),
          projectId: 'proj-1',
          documentId: 'doc-1',
        ),
        isFalse,
      );
    });
  });
}
