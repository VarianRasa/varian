import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:varian/features/ai/data/ai_agent_runtime_io.dart';
import 'package:varian/features/ai/data/ai_agent_runtime_contract.dart';
import 'package:varian/features/ai/domain/ai_agent_registry.dart';

const _fakeAcpAgent = r'''
import json
import os
import pathlib
import sys
from urllib.request import Request, urlopen

canvas_summary = "No canvas context"
supports_boolean_config = False
pending_prompt_id = None
pending_session_id = None
config_options = [
    {
        "id": "model",
        "name": "Model",
        "category": "model",
        "type": "select",
        "currentValue": "model-1",
        "options": [
            {"value": "model-1", "name": "Model One"},
            {"value": "model-2", "name": "Model Two"},
        ],
    },
    {
        "id": "effort",
        "name": "Reasoning effort",
        "category": "thought_level",
        "type": "select",
        "currentValue": "medium",
        "options": [
            {
                "group": "standard",
                "name": "Standard",
                "options": [
                    {"value": "low", "name": "Low"},
                    {"value": "medium", "name": "Medium"},
                ],
            },
        ],
    },
    {
        "id": "mode",
        "name": "Mode",
        "category": "mode",
        "type": "select",
        "currentValue": "code",
        "options": [
            {"value": "plan", "name": "Plan"},
            {"value": "code", "name": "Code"},
        ],
    },
]

def emit(message):
    sys.stdout.write(json.dumps(message, separators=(",", ":")) + "\n")
    sys.stdout.flush()

def reply(request_id, result):
    emit({"jsonrpc": "2.0", "id": request_id, "result": result})

def mcp_request(server, request_id, method, params=None):
    headers = {"Content-Type": "application/json"}
    headers.update({item["name"]: item["value"] for item in server.get("headers", [])})
    body = {"jsonrpc": "2.0", "id": request_id, "method": method}
    if params is not None:
        body["params"] = params
    request = Request(server["url"], data=json.dumps(body).encode(), headers=headers, method="POST")
    with urlopen(request, timeout=5) as response:
        data = response.read()
    return json.loads(data.decode()) if data else None

for line in sys.stdin:
    try:
        message = json.loads(line)
        method = message.get("method")
        request_id = message.get("id")
        params = message.get("params") or {}
        if method == "initialize":
            client_capabilities = params.get("clientCapabilities", {})
            session_capabilities = client_capabilities.get("session", {})
            config_capabilities = session_capabilities.get("configOptions", {})
            supports_boolean_config = "boolean" in config_capabilities
            reply(request_id, {
                "protocolVersion": 1,
                "agentInfo": {"name": "fake-acp", "title": "Test Agent", "version": "0.1"},
                "agentCapabilities": {
                    "mcpCapabilities": {"http": True},
                    "promptCapabilities": {"image": True},
                    "auth": {"logout": {}},
                },
                "authMethods": [{"id": "local-login", "name": "Local sign in", "type": "agent"}],
            })
        elif method in ("authenticate", "logout"):
            reply(request_id, {})
        elif method == "session/new":
            server = params["mcpServers"][0]
            mcp_request(server, 0, "initialize", {"protocolVersion": "2025-03-26"})
            mcp_request(server, 1, "notifications/initialized")
            mcp_request(server, 2, "tools/list")
            result = mcp_request(server, 3, "tools/call", {
                "name": "get_context",
                "arguments": {},
            })
            canvas_summary = result["result"]["content"][0]["text"]
            session_options = list(config_options)
            if supports_boolean_config and not any(item["id"] == "fast_mode" for item in session_options):
                session_options.append({
                    "id": "fast_mode",
                    "name": "Fast mode",
                    "category": "model_config",
                    "type": "boolean",
                    "currentValue": False,
                })
            config_options = session_options
            reply(request_id, {
                "sessionId": "test-session",
                "configOptions": session_options,
            })
        elif method == "session/set_config_option":
            config_id = params["configId"]
            if config_id == "fast_mode" and params.get("type") != "boolean":
                raise ValueError("boolean config options need type=boolean")
            changed = False
            for option in config_options:
                if option["id"] == config_id:
                    option["currentValue"] = params["value"]
                    changed = True
            if config_id == "fast_mode" and supports_boolean_config:
                fast_option = {
                    "id": "fast_mode",
                    "name": "Fast mode",
                    "category": "model_config",
                    "type": "boolean",
                    "currentValue": params["value"],
                }
                current_options = [item for item in config_options if item["id"] != "fast_mode"]
                current_options.append(fast_option)
                reply(request_id, {"configOptions": current_options})
            elif changed:
                reply(request_id, {"configOptions": config_options})
            else:
                raise ValueError("unknown config option")
        elif method == "session/prompt":
            if any(part.get("text") == "__auth_required__" for part in params.get("prompt", []) if isinstance(part, dict)):
                emit({"jsonrpc": "2.0", "id": request_id, "error": {"code": "auth_required", "message": "Sign in to the configured provider."}})
                continue
            if os.environ.get("VARIAN_HOLD_PROMPT") == "1":
                pending_prompt_id = request_id
                pending_session_id = params["sessionId"]
                pathlib.Path(os.environ["VARIAN_PROMPT_MARKER"]).write_text("started")
                continue
            parsed = json.loads(canvas_summary)
            config_options[0]["currentValue"] = "model-1"
            emit({
                "jsonrpc": "2.0",
                "method": "session/update",
                "params": {
                    "sessionId": params["sessionId"],
                    "update": {
                        "sessionUpdate": "config_option_update",
                        "configOptions": config_options,
                    },
                },
            })
            emit({
                "jsonrpc": "2.0",
                "method": "session/update",
                "params": {
                    "sessionId": params["sessionId"],
                    "update": {
                        "sessionUpdate": "agent_message_chunk",
                        "content": {"type": "text", "text": "Canvas has " + str(parsed["nodeCount"]) + " nodes."},
                    },
                },
            })
            reply(request_id, {"stopReason": "end_turn"})
        elif method == "session/cancel":
            if pending_prompt_id is not None and params.get("sessionId") == pending_session_id:
                pathlib.Path(os.environ["VARIAN_CANCEL_MARKER"]).write_text(json.dumps(params))
                tool_result = mcp_request(server, 4, "tools/call", {
                    "name": "get_context",
                    "arguments": {},
                })
                pathlib.Path(os.environ["VARIAN_AFTER_CANCEL_TOOL_MARKER"]).write_text(json.dumps(tool_result))
                reply(pending_prompt_id, {"stopReason": "cancelled"})
                pending_prompt_id = None
                pending_session_id = None
        else:
            emit({"jsonrpc": "2.0", "id": request_id, "error": {"code": -32601, "message": "Unsupported"}})
    except Exception as error:
        emit({"jsonrpc": "2.0", "id": message.get("id"), "error": {"code": -32603, "message": str(error)}})
''';

const _fakeHermesAcpAgent = r'''
import json
import os
import pathlib
import sys

def emit(message):
    sys.stdout.write(json.dumps(message, separators=(",", ":")) + "\n")
    sys.stdout.flush()

for line in sys.stdin:
    message = json.loads(line)
    if message.get("method") == "initialize":
        try:
            home = pathlib.Path(os.environ["HERMES_HOME"])
            config = (home / "config.yaml").read_text(encoding="utf-8")
            version = json.dumps({
                "p": home.parent.name == "profiles",
                "k": "OPENAI_API_KEY" not in os.environ,
                "w": bool(os.environ.get("HERMES_WRITE_SAFE_ROOT")),
                "a": "acp: []" in config,
                "t": "terminal" in config,
                "c": home.name == "canvas-agent",
            })
            emit({"jsonrpc":"2.0", "id":message["id"], "result":{
                "protocolVersion":1,
                "agentInfo":{"name":"fake-hermes","title":"Fake Hermes","version":version},
                "agentCapabilities":{"mcpCapabilities":{"http":True}},
            }})
        except Exception as error:
            emit({"jsonrpc":"2.0", "id":message["id"], "error":{"code":-32603, "message":repr(error)}})
    else:
        emit({"jsonrpc":"2.0", "id":message.get("id"), "result":{}})
''';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'ACP runtime connects, authenticates, and invokes scoped canvas tools',
    () async {
      final executable = Platform.isWindows ? 'python' : 'python3';
      final definition = aiAgentDefinitionById(customACPAgentId)!.copyWith(
        executable: executable,
        arguments: ['-u', '-c', _fakeAcpAgent],
        requiredSafeModeId: 'plan',
      );
      final runtime = createAIAgentRuntime();
      addTearDown(runtime.dispose);

      final connection = await runtime.connect(definition);
      expect(connection.agentName, 'Test Agent');
      expect(connection.authMethods.single.id, 'local-login');
      expect(connection.supportsCanvasTools, isTrue);
      expect(connection.supportsImagePrompts, isTrue);
      expect(connection.hasLogout, isTrue);

      await runtime.authenticate(customACPAgentId, 'local-login');
      await runtime.logout(customACPAgentId);

      final toolCalls = <String>[];
      Future<Map<String, dynamic>> canvasToolHandler(
        String toolName,
        Map<String, dynamic> arguments,
      ) async {
        toolCalls.add(toolName);
        expect(arguments, isEmpty);
        return {'ok': true, 'nodeCount': 3};
      }

      final options = await runtime.prepareSession(
        customACPAgentId,
        'runtime-test-project',
        canvasToolHandler: canvasToolHandler,
      );
      expect(
        options.map((option) => option.id),
        containsAll(['model', 'effort', 'mode', 'fast_mode']),
      );
      expect(options.first.currentLabel, 'Model One');
      expect(
        options.firstWhere((option) => option.id == 'mode').currentValue,
        'plan',
      );
      expect(
        options.firstWhere((option) => option.id == 'fast_mode').currentLabel,
        'Off',
      );

      final changedOptions = await runtime.setSessionConfigOption(
        customACPAgentId,
        'runtime-test-project',
        'model',
        'model-2',
        canvasToolHandler: canvasToolHandler,
      );
      expect(
        changedOptions
            .firstWhere((option) => option.id == 'model')
            .currentLabel,
        'Model Two',
      );
      final changedFastOptions = await runtime.setSessionConfigOption(
        customACPAgentId,
        'runtime-test-project',
        'fast_mode',
        true,
        canvasToolHandler: canvasToolHandler,
      );
      expect(
        changedFastOptions
            .firstWhere((option) => option.id == 'fast_mode')
            .currentLabel,
        'On',
      );
      await expectLater(
        runtime.setSessionConfigOption(
          customACPAgentId,
          'runtime-test-project',
          'mode',
          'code',
          canvasToolHandler: canvasToolHandler,
        ),
        throwsA(isA<AIAgentRuntimeException>()),
      );

      final response = await runtime.sendPrompt(
        agentId: customACPAgentId,
        projectId: 'runtime-test-project',
        prompt: 'Summarize this canvas.',
        canvasToolHandler: canvasToolHandler,
      );

      expect(toolCalls, ['get_context']);
      expect(response, 'Canvas has 3 nodes.');
      final refreshedOptions = await runtime.prepareSession(
        customACPAgentId,
        'runtime-test-project',
        canvasToolHandler: canvasToolHandler,
      );
      expect(
        refreshedOptions
            .firstWhere((option) => option.id == 'model')
            .currentLabel,
        'Model One',
      );
      expect(
        refreshedOptions
            .firstWhere((option) => option.id == 'fast_mode')
            .currentLabel,
        'On',
      );
      await runtime.disconnect(customACPAgentId);
    },
  );

  test(
    'ACP auth-required prompt errors reach the caller with a clear message',
    () async {
      final executable = Platform.isWindows ? 'python' : 'python3';
      final definition = aiAgentDefinitionById(customACPAgentId)!.copyWith(
        executable: executable,
        arguments: ['-u', '-c', _fakeAcpAgent],
      );
      final runtime = createAIAgentRuntime();
      addTearDown(runtime.dispose);

      await runtime.connect(definition);
      Future<Map<String, dynamic>> canvasToolHandler(
        String toolName,
        Map<String, dynamic> arguments,
      ) async => {'ok': true};

      await expectLater(
        runtime.sendPrompt(
          agentId: customACPAgentId,
          projectId: 'auth-required-project',
          prompt: '__auth_required__',
          canvasToolHandler: canvasToolHandler,
        ),
        throwsA(
          isA<AIAgentRuntimeException>().having(
            (error) => error.message,
            'message',
            'Authentication required: Sign in to the configured provider.',
          ),
        ),
      );
    },
  );

  test('ACP runtime cancels the active project prompt', () async {
    final markerDirectory = await Directory.systemTemp.createTemp(
      'varian-acp-cancel-test-',
    );
    addTearDown(() async {
      if (await markerDirectory.exists()) {
        await markerDirectory.delete(recursive: true);
      }
    });
    final promptMarker = File(
      '${markerDirectory.path}${Platform.pathSeparator}prompt-started',
    );
    final cancelMarker = File(
      '${markerDirectory.path}${Platform.pathSeparator}cancel-received.json',
    );
    final afterCancelToolMarker = File(
      '${markerDirectory.path}${Platform.pathSeparator}tool-after-cancel.json',
    );
    final executable = Platform.isWindows ? 'python' : 'python3';
    final definition = aiAgentDefinitionById(customACPAgentId)!.copyWith(
      executable: executable,
      arguments: ['-u', '-c', _fakeAcpAgent],
      requiredSafeModeId: 'plan',
    );
    final runtime = createAIAgentRuntime();
    addTearDown(runtime.dispose);
    await runtime.connect(
      definition,
      environment: {
        'VARIAN_HOLD_PROMPT': '1',
        'VARIAN_PROMPT_MARKER': promptMarker.path,
        'VARIAN_CANCEL_MARKER': cancelMarker.path,
        'VARIAN_AFTER_CANCEL_TOOL_MARKER': afterCancelToolMarker.path,
      },
    );
    await runtime.prepareSession(
      customACPAgentId,
      'runtime-cancel-project',
      canvasToolHandler: (_, _) async => {'ok': true},
    );

    final response = runtime.sendPrompt(
      agentId: customACPAgentId,
      projectId: 'runtime-cancel-project',
      prompt: 'This request will be canceled.',
      canvasToolHandler: (_, _) async => {'ok': true},
    );
    final deadline = DateTime.now().add(const Duration(seconds: 5));
    while (!await promptMarker.exists() && DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 25));
    }
    expect(await promptMarker.exists(), isTrue);

    await runtime.cancelPrompt(
      agentId: customACPAgentId,
      projectId: 'runtime-cancel-project',
    );
    await expectLater(response, throwsA(isA<AIAgentRuntimeException>()));
    expect(await cancelMarker.exists(), isTrue);
    expect(jsonDecode(await cancelMarker.readAsString()), {
      'sessionId': 'test-session',
    });
    final rejectedToolCall =
        jsonDecode(await afterCancelToolMarker.readAsString())
            as Map<String, dynamic>;
    expect(rejectedToolCall['result']['isError'], isTrue);
    expect(
      rejectedToolCall['result']['content'][0]['text'],
      contains('Canvas tools are not available'),
    );
  });

  test('Hermes ACP launches with its managed canvas-only profile', () async {
    final hermesRootDirectory = await Directory.systemTemp.createTemp(
      'varian-hermes-runtime-test-',
    );
    addTearDown(() async {
      if (await hermesRootDirectory.exists()) {
        await hermesRootDirectory.delete(recursive: true);
      }
    });

    final executable = Platform.isWindows ? 'python' : 'python3';
    final definition = aiAgentDefinitionById('hermes')!.copyWith(
      executable: executable,
      arguments: ['-u', '-c', _fakeHermesAcpAgent],
    );
    final runtime = createAIAgentRuntime(
      hermesRootDirectoryOverride: hermesRootDirectory,
    );
    addTearDown(runtime.dispose);

    final connection = await runtime.connect(definition);
    final runtimeState =
        jsonDecode(connection.agentVersion!) as Map<String, dynamic>;

    expect(connection.agentName, 'Fake Hermes');
    expect(connection.supportsCanvasTools, isTrue);
    expect(runtimeState['p'], isTrue);
    expect(runtimeState['k'], isTrue);
    expect(runtimeState['w'], isTrue);
    expect(runtimeState['a'], isTrue);
    expect(runtimeState['t'], isTrue);
    expect(runtimeState['c'], isTrue);
  });
}
