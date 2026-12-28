import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/domain/models/design_tokens.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/ai/data/varian_mcp_server.dart';
import 'package:varian/features/ai/domain/mcp_tool_registry.dart';
import 'package:varian/features/ai/state/varian_mcp_server_provider.dart';
import 'package:varian/features/canvas/state/design_token_provider.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/selection_provider.dart';
import 'package:varian/features/canvas/state/workspace_studio_provider.dart';
import 'package:varian/features/dev_studio/domain/dev_assets_and_schemas.dart';

Future<({int statusCode, Map<String, dynamic>? jsonBody, HttpHeaders headers})>
_postMcp({
  required String url,
  String? bearerToken,
  Object? body,
  String method = 'POST',
}) async {
  final client = HttpClient();
  try {
    final uri = Uri.parse(url);
    final request = await client.openUrl(method, uri);
    request.headers.contentType = ContentType.json;
    if (bearerToken != null) {
      request.headers.set(
        HttpHeaders.authorizationHeader,
        'Bearer $bearerToken',
      );
    }
    if (body != null) {
      final raw = body is String ? body : jsonEncode(body);
      request.add(utf8.encode(raw));
    }
    final response = await request.close();
    final text = await utf8.decoder.bind(response).join();
    Map<String, dynamic>? decoded;
    if (text.trim().isNotEmpty) {
      decoded = jsonDecode(text) as Map<String, dynamic>;
    }
    return (
      statusCode: response.statusCode,
      jsonBody: decoded,
      headers: response.headers,
    );
  } finally {
    client.close(force: true);
  }
}

List<CanvasNode> _sampleNodes() {
  final frame = CanvasNode(
    id: 'hero-card',
    type: NodeType.frame,
    name: 'Hero Card',
    x: 24,
    y: 40,
    width: 360,
    height: 220,
    payload: FramePayload(
      name: 'Hero Card',
      background: const Color(0xFF10205F),
      borderColor: const Color(0xFFB6C2FF),
      borderWidth: 1,
      cornerRadius: 12,
      paddingLeft: 16,
      paddingTop: 16,
      paddingRight: 16,
      paddingBottom: 16,
    ),
  );
  final title = CanvasNode(
    id: 'hero-title',
    parentId: frame.id,
    type: NodeType.text,
    name: 'Hero Title',
    x: 40,
    y: 56,
    width: 280,
    height: 36,
    payload: TextPayload(
      text: 'Welcome to Varian',
      fontSize: 20,
      color: const Color(0xFF132263), // intentionally low contrast on #10205F
    ),
  );
  return [frame, title];
}

DesignTokenSet _sampleTokens() {
  final now = DateTime.utc(2026, 12, 28);
  return DesignTokenSet(
    entries: {
      'surface-brand': DesignToken(
        id: 'surface-brand',
        name: 'color/surface-brand',
        type: DesignTokenType.color,
        value: '#10205F',
        collectionId: 'semantic',
        updatedAt: now,
      ),
    },
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // Restore real loopback HttpClient for local 127.0.0.1 MCP server tests.
  HttpOverrides.global = null;
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('McpToolRegistry & VarianMcpServer loopback bridge', () {
    test(
      'lists real Dev Studio tools, omits projectFileMcpTools externally, and executes inspect/export/audit/tokens',
      () async {
        final nodes = _sampleNodes();
        final tokens = _sampleTokens();
        final registry = McpToolRegistry([
          McpToolRegistry.devStudioModule(
            readContext: () => DevStudioMcpContextSnapshot(
              nodes: nodes,
              selectedNodeIds: const {'hero-card'},
              tokenSet: tokens,
              defaultFramework: WorkspaceDevFramework.flutter,
            ),
          ),
          McpToolRegistry.canvasModule(
            handler: (tool, args) async => {'ok': true, 'tool': tool},
          ),
          McpToolRegistry.projectFilesModule(
            handler: (tool, args) async => {'ok': true, 'tool': tool},
          ),
        ]);

        final server = await VarianMcpServer.start(
          registry: registry,
          externalIde: true,
          allowWrites: false,
        );
        addTearDown(server.close);

        expect(server.endpointUrl, startsWith('http://127.0.0.1:'));
        expect(server.endpointUrl, isNot(contains(':48271')));

        // Initialize handshake
        final initResp = await _postMcp(
          url: server.endpointUrl,
          bearerToken: server.token,
          body: {
            'jsonrpc': '2.0',
            'id': 1,
            'method': 'initialize',
            'params': {'protocolVersion': '2025-11-25'},
          },
        );
        expect(initResp.statusCode, HttpStatus.ok);
        expect(initResp.headers.value('MCP-Protocol-Version'), '2025-11-25');

        // tools/list: includes real Dev Studio tools and omits projectFiles + write tools
        final listResp = await _postMcp(
          url: server.endpointUrl,
          bearerToken: server.token,
          body: {'jsonrpc': '2.0', 'id': 2, 'method': 'tools/list'},
        );
        expect(listResp.statusCode, HttpStatus.ok);
        final listedTools = (listResp.jsonBody!['result']['tools'] as List)
            .cast<Map<String, dynamic>>();
        final listedNames = listedTools.map((t) => t['name'] as String).toSet();

        expect(
          listedNames,
          containsAll(<String>[
            'varian_canvas_inspect',
            'varian_canvas_export_code',
            'varian_canvas_audit_selection',
            'varian_canvas_export_tokens',
            'get_context',
          ]),
        );
        expect(listedNames, isNot(contains('varian_project_validate')));
        expect(listedNames, isNot(contains('varian_project_diff')));
        expect(listedNames, isNot(contains('varian_project_apply')));
        expect(listedNames, isNot(contains('move_canvas_objects')));

        // 1. varian_canvas_inspect + alias inspect_ir
        for (final toolName in const ['varian_canvas_inspect', 'inspect_ir']) {
          final inspectResp = await _postMcp(
            url: server.endpointUrl,
            bearerToken: server.token,
            body: {
              'jsonrpc': '2.0',
              'id': 3,
              'method': 'tools/call',
              'params': {'name': toolName, 'arguments': {}},
            },
          );
          expect(inspectResp.statusCode, HttpStatus.ok);
          final payload =
              jsonDecode(
                    inspectResp.jsonBody!['result']['content'][0]['text']
                        as String,
                  )
                  as Map<String, dynamic>;
          expect(payload['ok'], isTrue);
          expect(payload['rootNodeId'], 'hero-card');
          final ir = payload['ir'] as Map<String, dynamic>;
          expect(ir['name'], 'Hero Card');
          expect(ir['backgroundColor'], '#10205F');
          expect(ir['backgroundTokenName'], 'color/surface-brand');
          expect((ir['children'] as List).length, 1);
        }

        // 2. varian_canvas_export_code + alias export_code
        for (final toolName in const [
          'varian_canvas_export_code',
          'export_code',
        ]) {
          final codeResp = await _postMcp(
            url: server.endpointUrl,
            bearerToken: server.token,
            body: {
              'jsonrpc': '2.0',
              'id': 4,
              'method': 'tools/call',
              'params': {
                'name': toolName,
                'arguments': {'framework': 'flutter', 'includeSpec': true},
              },
            },
          );
          expect(codeResp.statusCode, HttpStatus.ok);
          final payload =
              jsonDecode(
                    codeResp.jsonBody!['result']['content'][0]['text']
                        as String,
                  )
                  as Map<String, dynamic>;
          expect(payload['ok'], isTrue);
          expect(payload['framework'], 'flutter');
          expect(payload['code'] as String, contains('HeroCard'));
          expect(payload['specMarkdown'] as String, contains('Hero Card'));
        }

        // 3. varian_canvas_audit_selection detects real WCAG contrast finding
        final auditResp = await _postMcp(
          url: server.endpointUrl,
          bearerToken: server.token,
          body: {
            'jsonrpc': '2.0',
            'id': 5,
            'method': 'tools/call',
            'params': {
              'name': 'varian_canvas_audit_selection',
              'arguments': {},
            },
          },
        );
        final auditPayload =
            jsonDecode(
                  auditResp.jsonBody!['result']['content'][0]['text'] as String,
                )
                as Map<String, dynamic>;
        expect(auditPayload['ok'], isTrue);
        expect(auditPayload['auditedNodeCount'], 2);
        expect(
          (auditPayload['findings'] as List).any(
            (f) => (f as Map)['category'] == 'contrast',
          ),
          isTrue,
        );

        // 4. varian_canvas_export_tokens emits real CSS variables
        final tokensResp = await _postMcp(
          url: server.endpointUrl,
          bearerToken: server.token,
          body: {
            'jsonrpc': '2.0',
            'id': 6,
            'method': 'tools/call',
            'params': {
              'name': 'varian_canvas_export_tokens',
              'arguments': {'format': 'css'},
            },
          },
        );
        final tokensPayload =
            jsonDecode(
                  tokensResp.jsonBody!['result']['content'][0]['text']
                      as String,
                )
                as Map<String, dynamic>;
        expect(tokensPayload['ok'], isTrue);
        expect(
          tokensPayload['output'] as String,
          contains('--color-surface-brand'),
        );
        expect(tokensPayload['output'] as String, contains('#10205F'));
      },
    );

    test(
      'blocks write tools centrally in read-only mode before handler runs, and allows them when enabled',
      () async {
        var handlerInvocations = 0;
        final registry = McpToolRegistry([
          McpToolRegistry.canvasModule(
            handler: (toolName, arguments) async {
              handlerInvocations++;
              return {'ok': true, 'executed': toolName, 'args': arguments};
            },
          ),
        ]);

        final server = await VarianMcpServer.start(
          registry: registry,
          externalIde: true,
          allowWrites: false,
        );
        addTearDown(server.close);

        // Attempt a write tool while read-only
        final blockedResp = await _postMcp(
          url: server.endpointUrl,
          bearerToken: server.token,
          body: {
            'jsonrpc': '2.0',
            'id': 10,
            'method': 'tools/call',
            'params': {
              'name': 'move_canvas_objects',
              'arguments': {
                'moves': [
                  {'nodeId': 'hero-card', 'x': 100, 'y': 200},
                ],
              },
            },
          },
        );
        expect(blockedResp.statusCode, HttpStatus.ok);
        expect(handlerInvocations, 0);
        expect(blockedResp.jsonBody!['error'], isA<Map>());
        expect(blockedResp.jsonBody!['error']['code'], -32001);
        expect(
          blockedResp.jsonBody!['error']['message'].toString().toLowerCase(),
          contains('read-only'),
        );

        // Enable external canvas writes -> write now reaches handler
        server.setAllowWrites(true);
        final allowedResp = await _postMcp(
          url: server.endpointUrl,
          bearerToken: server.token,
          body: {
            'jsonrpc': '2.0',
            'id': 11,
            'method': 'tools/call',
            'params': {
              'name': 'move_canvas_objects',
              'arguments': {
                'moves': [
                  {'nodeId': 'hero-card', 'x': 100, 'y': 200},
                ],
              },
            },
          },
        );
        expect(allowedResp.statusCode, HttpStatus.ok);
        expect(handlerInvocations, 1);
        final toolResult =
            jsonDecode(
                  allowedResp.jsonBody!['result']['content'][0]['text']
                      as String,
                )
                as Map<String, dynamic>;
        expect(toolResult['ok'], isTrue);
        expect(toolResult['executed'], 'move_canvas_objects');
      },
    );

    test(
      'rotateToken invalidates previous bearer token and mints a new live credential',
      () async {
        final container = ProviderContainer();
        addTearDown(container.dispose);

        container.read(documentNodesProvider.notifier).setNodes(_sampleNodes());
        container.read(selectionProvider.notifier).select('hero-card');
        container.read(designTokenSetProvider.notifier).setSet(_sampleTokens());

        final notifier = container.read(varianMcpServerProvider.notifier);
        expect(container.read(varianMcpServerProvider).isStopped, isTrue);

        await notifier.start();
        final firstState = container.read(varianMcpServerProvider);
        expect(firstState.isRunning, isTrue);
        final firstConfig =
            jsonDecode(notifier.buildClientConfig(DevMcpClientPreset.cursor))
                as Map<String, dynamic>;
        final firstServerCfg =
            firstConfig['mcpServers']['varian_canvas'] as Map<String, dynamic>;
        final firstUrl = firstServerCfg['url'] as String;
        final firstAuth =
            (firstServerCfg['headers'] as Map<String, dynamic>)['Authorization']
                as String;
        final firstToken = firstAuth.replaceFirst('Bearer ', '');

        final ping1 = await _postMcp(
          url: firstUrl,
          bearerToken: firstToken,
          body: {'jsonrpc': '2.0', 'id': 1, 'method': 'ping'},
        );
        expect(ping1.statusCode, HttpStatus.ok);

        await notifier.rotateToken();
        final secondState = container.read(varianMcpServerProvider);
        expect(secondState.isRunning, isTrue);

        final secondConfig =
            jsonDecode(notifier.buildClientConfig(DevMcpClientPreset.cursor))
                as Map<String, dynamic>;
        final secondServerCfg =
            secondConfig['mcpServers']['varian_canvas'] as Map<String, dynamic>;
        final secondUrl = secondServerCfg['url'] as String;
        final secondToken =
            ((secondServerCfg['headers']
                        as Map<String, dynamic>)['Authorization']
                    as String)
                .replaceFirst('Bearer ', '');

        expect(secondUrl, isNot(firstUrl));
        expect(secondToken, isNot(firstToken));

        // Old token against new endpoint is rejected with 401 Unauthorized.
        final rejected = await _postMcp(
          url: secondUrl,
          bearerToken: firstToken,
          body: {'jsonrpc': '2.0', 'id': 2, 'method': 'ping'},
        );
        expect(rejected.statusCode, HttpStatus.unauthorized);

        // New token against new endpoint succeeds.
        final accepted = await _postMcp(
          url: secondUrl,
          bearerToken: secondToken,
          body: {'jsonrpc': '2.0', 'id': 3, 'method': 'ping'},
        );
        expect(accepted.statusCode, HttpStatus.ok);

        await notifier.stop();
        expect(container.read(varianMcpServerProvider).isStopped, isTrue);
      },
    );

    test('enforces HTTP security invariants (404, 405, 401, 413)', () async {
      final server = await VarianMcpServer.start(
        registry: McpToolRegistry([McpToolRegistry.canvasModule()]),
        externalIde: true,
        allowWrites: false,
      );
      addTearDown(server.close);

      final wrongPath = await _postMcp(
        url: 'http://127.0.0.1:${server.port}/mcp/wrong',
        bearerToken: server.token,
        body: {'jsonrpc': '2.0', 'id': 1, 'method': 'ping'},
      );
      expect(wrongPath.statusCode, HttpStatus.notFound);

      final wrongMethod = await _postMcp(
        url: server.endpointUrl,
        bearerToken: server.token,
        method: 'GET',
      );
      expect(wrongMethod.statusCode, HttpStatus.methodNotAllowed);

      final missingAuth = await _postMcp(
        url: server.endpointUrl,
        body: {'jsonrpc': '2.0', 'id': 1, 'method': 'ping'},
      );
      expect(missingAuth.statusCode, HttpStatus.unauthorized);

      final oversized = await _postMcp(
        url: server.endpointUrl,
        bearerToken: server.token,
        body: 'x' * (VarianMcpServer.maxRequestBytes + 16),
      );
      expect(oversized.statusCode, HttpStatus.requestEntityTooLarge);
    });

    test(
      'internal session includes projectFiles module while external session hides it',
      () {
        final registry = McpToolRegistry([
          McpToolRegistry.canvasModule(),
          McpToolRegistry.projectFilesModule(),
          McpToolRegistry.devStudioModule(
            readContext: () => const DevStudioMcpContextSnapshot(),
          ),
        ]);

        final internalNames = registry
            .listTools(externalIde: false, allowWrites: true)
            .map((t) => t.name)
            .toSet();
        final externalNames = registry
            .listTools(externalIde: true, allowWrites: true)
            .map((t) => t.name)
            .toSet();

        expect(internalNames, contains('varian_project_validate'));
        expect(internalNames, contains('varian_project_apply'));
        expect(externalNames, isNot(contains('varian_project_validate')));
        expect(externalNames, isNot(contains('varian_project_apply')));
        expect(externalNames, contains('varian_canvas_inspect'));
      },
    );

    test(
      'reports unsupportedOnWeb cleanly when platform lacks IO server',
      () async {
        final registry = McpToolRegistry([
          McpToolRegistry.devStudioModule(
            readContext: () => const DevStudioMcpContextSnapshot(),
          ),
        ]);
        final notifier = VarianMcpServerNotifier(
          registry: registry,
          isSupportedOnPlatform: false,
        );
        addTearDown(notifier.dispose);

        expect(notifier.state.status, McpServerSessionStatus.unsupportedOnWeb);
        await notifier.start();
        expect(notifier.state.status, McpServerSessionStatus.unsupportedOnWeb);
        expect(notifier.state.endpointUrl, isNull);
      },
    );

    test(
      'default external canvas handler executes live canvas writes when toggle is enabled and resolves Dev Studio short aliases',
      () async {
        final container = ProviderContainer();
        addTearDown(container.dispose);

        container.read(documentNodesProvider.notifier).setNodes(_sampleNodes());
        container.read(selectionProvider.notifier).select('hero-card');
        container.read(designTokenSetProvider.notifier).setSet(_sampleTokens());

        final notifier = container.read(varianMcpServerProvider.notifier);
        await notifier.start();
        notifier.setAllowExternalCanvasWrites(true);

        final cfg =
            jsonDecode(notifier.buildClientConfig(DevMcpClientPreset.cursor))
                as Map<String, dynamic>;
        final serverCfg =
            cfg['mcpServers']['varian_canvas'] as Map<String, dynamic>;
        final url = serverCfg['url'] as String;
        final token =
            ((serverCfg['headers'] as Map<String, dynamic>)['Authorization']
                    as String)
                .replaceFirst('Bearer ', '');

        final createResp = await _postMcp(
          url: url,
          bearerToken: token,
          body: {
            'jsonrpc': '2.0',
            'id': 30,
            'method': 'tools/call',
            'params': {
              'name': 'create_canvas_objects',
              'arguments': {
                'objects': [
                  {
                    'type': 'sticky_note',
                    'text': 'Created by External MCP',
                    'x': 40,
                    'y': 60,
                  },
                ],
              },
            },
          },
        );
        expect(createResp.statusCode, HttpStatus.ok);
        final createPayload =
            jsonDecode(
                  createResp.jsonBody!['result']['content'][0]['text']
                      as String,
                )
                as Map<String, dynamic>;
        expect(createPayload['ok'], isTrue);
        expect(
          container.read(documentNodesProvider).length,
          greaterThan(_sampleNodes().length),
        );

        final auditAliasResp = await _postMcp(
          url: url,
          bearerToken: token,
          body: {
            'jsonrpc': '2.0',
            'id': 31,
            'method': 'tools/call',
            'params': {'name': 'audit_selection', 'arguments': {}},
          },
        );
        expect(auditAliasResp.statusCode, HttpStatus.ok);
        final auditAliasPayload =
            jsonDecode(
                  auditAliasResp.jsonBody!['result']['content'][0]['text']
                      as String,
                )
                as Map<String, dynamic>;
        expect(auditAliasPayload['ok'], isTrue);

        final tokensAliasResp = await _postMcp(
          url: url,
          bearerToken: token,
          body: {
            'jsonrpc': '2.0',
            'id': 32,
            'method': 'tools/call',
            'params': {'name': 'export_tokens', 'arguments': {}},
          },
        );
        expect(tokensAliasResp.statusCode, HttpStatus.ok);
        final tokensAliasPayload =
            jsonDecode(
                  tokensAliasResp.jsonBody!['result']['content'][0]['text']
                      as String,
                )
                as Map<String, dynamic>;
        expect(tokensAliasPayload['ok'], isTrue);
      },
    );
  });
}
