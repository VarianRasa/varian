import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:varian/features/ai/data/ai_agent_mcp_stdio_bridge.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'stdio bridge forwards only MCP requests to its loopback endpoint',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final received = <Map<String, dynamic>>[];
      final serverSubscription = server.listen((request) async {
        expect(request.connectionInfo?.remoteAddress.isLoopback, isTrue);
        expect(
          request.headers.value(HttpHeaders.authorizationHeader),
          'Bearer test-token',
        );
        final message =
            jsonDecode(await utf8.decoder.bind(request).join())
                as Map<String, dynamic>;
        received.add(message);
        final method = message['method'];
        final result = switch (method) {
          'initialize' => {
            'protocolVersion':
                (message['params'] as Map<String, dynamic>)['protocolVersion'],
            'capabilities': {
              'tools': {'listChanged': false},
            },
            'serverInfo': {'name': 'test-canvas', 'version': '1.0'},
          },
          'tools/list' => {
            'tools': [
              {'name': 'get_context'},
            ],
          },
          'tools/call' => {
            'content': [
              {'type': 'text', 'text': '{"ok":true}'},
            ],
            'isError': false,
          },
          'ping' => <String, dynamic>{},
          _ => <String, dynamic>{},
        };
        request.response.statusCode = HttpStatus.ok;
        request.response.headers.contentType = ContentType.json;
        request.response.headers.set('MCP-Protocol-Version', '2025-03-26');
        request.response.write(
          jsonEncode({'jsonrpc': '2.0', 'id': message['id'], 'result': result}),
        );
        await request.response.close();
      });

      final pythonExecutable = Platform.isWindows ? 'python' : 'python3';
      final config = aiAgentMcpStdioConfiguration(
        command: pythonExecutable,
        url: 'http://${server.address.address}:${server.port}/mcp/test',
        token: 'test-token',
      );
      final env = (config['env'] as List).cast<Map<String, String>>();
      final process = await Process.start(
        pythonExecutable,
        ['-u', '-c', aiAgentMcpStdioBridgeScript],
        environment: {
          'VARIAN_CANVAS_MCP_URL':
              'http://${server.address.address}:${server.port}/mcp/test',
          'VARIAN_CANVAS_MCP_TOKEN': 'test-token',
        },
        includeParentEnvironment: true,
      );
      final errors = StringBuffer();
      final stderrSubscription = process.stderr
          .transform(utf8.decoder)
          .listen(errors.write);
      final output = StreamIterator<String>(
        process.stdout.transform(utf8.decoder).transform(const LineSplitter()),
      );

      Future<Map<String, dynamic>> send(Map<String, Object?> message) async {
        process.stdin.writeln(jsonEncode(message));
        await process.stdin.flush();
        expect(
          await output.moveNext().timeout(const Duration(seconds: 5)),
          isTrue,
        );
        return jsonDecode(output.current) as Map<String, dynamic>;
      }

      try {
        final initialize = await send({
          'jsonrpc': '2.0',
          'id': 0,
          'method': 'initialize',
          'params': {'protocolVersion': '2025-03-26'},
        });
        expect(initialize['id'], 0);
        expect(
          (initialize['result'] as Map<String, dynamic>)['protocolVersion'],
          '2025-03-26',
        );
        process.stdin.writeln(
          jsonEncode({'jsonrpc': '2.0', 'method': 'notifications/initialized'}),
        );
        await process.stdin.flush();

        final tools = await send({
          'jsonrpc': '2.0',
          'id': 1,
          'method': 'tools/list',
        });
        expect(tools['id'], 1);
        expect(
          ((tools['result'] as Map<String, dynamic>)['tools'] as List).single,
          {'name': 'get_context'},
        );
        final call = await send({
          'jsonrpc': '2.0',
          'id': 2,
          'method': 'tools/call',
          'params': {'name': 'get_context', 'arguments': <String, dynamic>{}},
        });
        expect(call['id'], 2);
        expect((call['result'] as Map<String, dynamic>)['isError'], isFalse);
        final ping = await send({'jsonrpc': '2.0', 'id': 3, 'method': 'ping'});
        expect(ping['result'], isEmpty);
        final unsupported = await send({
          'jsonrpc': '2.0',
          'id': 4,
          'method': 'resources/list',
        });
        expect((unsupported['error'] as Map<String, dynamic>)['code'], -32601);
        expect(received.map((request) => request['method']), [
          'initialize',
          'tools/list',
          'tools/call',
          'ping',
        ]);
        expect(config['command'], pythonExecutable);
        expect((config['args'] as List).contains('test-token'), isFalse);
        expect(env.map((item) => item['name']), [
          'VARIAN_CANVAS_MCP_URL',
          'VARIAN_CANVAS_MCP_TOKEN',
        ]);
        expect(errors.toString(), isEmpty);
      } finally {
        await process.stdin.close();
        expect(
          await process.exitCode.timeout(const Duration(seconds: 5)),
          0,
          reason: errors.toString(),
        );
        await output.cancel();
        await stderrSubscription.cancel();
        await serverSubscription.cancel();
        await server.close(force: true);
      }
    },
  );
}
