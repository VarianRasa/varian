import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/ai/domain/mcp_tool_registry.dart';
import 'package:varian/features/ai/state/varian_mcp_server_provider.dart';
import 'package:varian/features/canvas/state/workspace_studio_provider.dart';
import 'package:varian/features/dev_studio/presentation/dev_studio_tabs_secondary.dart';

import '../../test_app.dart';

CanvasNode _heroFrame() => CanvasNode(
  id: 'frame-1',
  type: NodeType.frame,
  name: 'Hero Banner',
  x: 0,
  y: 0,
  width: 360,
  height: 200,
  payload: FramePayload(
    name: 'Hero Banner',
    background: const Color(0xFF0F172A),
  ),
);

void main() {
  group('DevAuditAndMcpTabView live MCP bridge UI', () {
    testWidgets(
      'starts stopped without hardcoded port 48271, supports Start / Rotate / Toggle Writes / Copy / Stop',
      (tester) async {
        tester.view.physicalSize = const Size(1024, 1400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        String? copiedClipboard;
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async {
            if (call.method == 'Clipboard.setData') {
              copiedClipboard = (call.arguments as Map)['text'] as String?;
            }
            return null;
          },
        );
        addTearDown(() {
          tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            null,
          );
        });

        final container = ProviderContainer();
        addTearDown(container.dispose);

        final node = _heroFrame();
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: testApp(
              Scaffold(
                body: SingleChildScrollView(
                  child: SizedBox(
                    width: 340,
                    child: DevAuditAndMcpTabView(
                      nodes: [node],
                      inspectTarget: node,
                      framework: WorkspaceDevFramework.react,
                      generatedCode: 'export function HeroBanner() {}',
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Stopped by default, no fake 48271 endpoint
        expect(
          find.byKey(const ValueKey('dev-mcp-status-badge')),
          findsOneWidget,
        );
        expect(find.text('Stopped'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('dev-mcp-start-button')),
          findsOneWidget,
        );
        expect(find.textContaining('48271'), findsNothing);
        expect(find.text('varian_canvas_inspect'), findsOneWidget);
        expect(find.text('varian_canvas_export_code'), findsOneWidget);
        expect(find.text('varian_project_apply'), findsNothing);

        final initialToolCount = container
            .read(varianMcpServerProvider)
            .registeredTools
            .length;

        // Start live server (uses real dart:io loopback socket)
        await tester.ensureVisible(
          find.byKey(const ValueKey('dev-mcp-start-button')),
        );
        await tester.tap(find.byKey(const ValueKey('dev-mcp-start-button')));
        await tester.runAsync(() async {
          final deadline = DateTime.now().add(const Duration(seconds: 5));
          while (!container.read(varianMcpServerProvider).isRunning &&
              DateTime.now().isBefore(deadline)) {
            await Future<void>.delayed(const Duration(milliseconds: 10));
          }
        });
        await tester.pumpAndSettle();

        expect(find.text('Running'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('dev-mcp-stop-button')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('dev-mcp-rotate-token-button')),
          findsOneWidget,
        );
        final firstEndpoint = container
            .read(varianMcpServerProvider)
            .endpointUrl;
        expect(firstEndpoint, isNotNull);
        expect(firstEndpoint, startsWith('http://127.0.0.1:'));
        expect(firstEndpoint, isNot(contains(':48271')));

        // Copy live config copies real URL and real bearer token
        await tester.ensureVisible(
          find.byKey(const ValueKey('dev-copy-mcp-config')),
        );
        await tester.tap(find.byKey(const ValueKey('dev-copy-mcp-config')));
        await tester.pumpAndSettle();
        expect(copiedClipboard, isNotNull);
        final decoded = jsonDecode(copiedClipboard!) as Map<String, dynamic>;
        final cfg =
            decoded['mcpServers']['varian_canvas'] as Map<String, dynamic>;
        expect(cfg['url'], firstEndpoint);
        expect(
          (cfg['headers'] as Map<String, dynamic>)['Authorization'].toString(),
          isNot(contains('<START_SERVER')),
        );

        // Toggle Allow Canvas Edits expands registered tool count
        await tester.ensureVisible(
          find.byKey(const ValueKey('dev-mcp-allow-writes-toggle')),
        );
        await tester.tap(
          find.byKey(const ValueKey('dev-mcp-allow-writes-toggle')),
        );
        await tester.pumpAndSettle();
        expect(
          container.read(varianMcpServerProvider).allowExternalCanvasWrites,
          isTrue,
        );
        expect(
          container.read(varianMcpServerProvider).registeredTools.length,
          greaterThan(initialToolCount),
        );
        expect(find.text('Read + Write'), findsOneWidget);

        // Rotate token mints a new endpoint
        await tester.ensureVisible(
          find.byKey(const ValueKey('dev-mcp-rotate-token-button')),
        );
        await tester.tap(
          find.byKey(const ValueKey('dev-mcp-rotate-token-button')),
        );
        await tester.runAsync(() async {
          final deadline = DateTime.now().add(const Duration(seconds: 5));
          while (container.read(varianMcpServerProvider).endpointUrl ==
                  firstEndpoint &&
              DateTime.now().isBefore(deadline)) {
            await Future<void>.delayed(const Duration(milliseconds: 10));
          }
        });
        await tester.pumpAndSettle();
        expect(
          container.read(varianMcpServerProvider).endpointUrl,
          isNot(firstEndpoint),
        );

        // Stop server returns to Stopped state
        await tester.ensureVisible(
          find.byKey(const ValueKey('dev-mcp-stop-button')),
        );
        await tester.tap(find.byKey(const ValueKey('dev-mcp-stop-button')));
        await tester.runAsync(() async {
          final deadline = DateTime.now().add(const Duration(seconds: 5));
          while (!container.read(varianMcpServerProvider).isStopped &&
              DateTime.now().isBefore(deadline)) {
            await Future<void>.delayed(const Duration(milliseconds: 10));
          }
        });
        await tester.pumpAndSettle();
        expect(find.text('Stopped'), findsOneWidget);
        expect(container.read(varianMcpServerProvider).isStopped, isTrue);
      },
    );

    testWidgets(
      'shows honest Web unsupported banner and hides Start/fake config when status is unsupportedOnWeb',
      (tester) async {
        tester.view.physicalSize = const Size(1024, 1200);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final container = ProviderContainer(
          overrides: [
            varianMcpServerProvider.overrideWith(
              (ref) => VarianMcpServerNotifier(
                registry: McpToolRegistry([
                  McpToolRegistry.devStudioModule(
                    readContext: () => const DevStudioMcpContextSnapshot(),
                  ),
                ]),
                isSupportedOnPlatform: false,
              ),
            ),
          ],
        );
        addTearDown(container.dispose);

        final node = _heroFrame();
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: testApp(
              Scaffold(
                body: SingleChildScrollView(
                  child: SizedBox(
                    width: 340,
                    child: DevAuditAndMcpTabView(
                      nodes: [node],
                      inspectTarget: node,
                      framework: WorkspaceDevFramework.react,
                      generatedCode: 'export function HeroBanner() {}',
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Desktop only'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('dev-mcp-web-unsupported-banner')),
          findsOneWidget,
        );
        expect(
          find.textContaining('requires Varian Desktop'),
          findsAtLeastNWidgets(1),
        );
        expect(
          find.byKey(const ValueKey('dev-mcp-start-button')),
          findsNothing,
        );
        expect(find.textContaining('48271'), findsNothing);
      },
    );
  });
}
