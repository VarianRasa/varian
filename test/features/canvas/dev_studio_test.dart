import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/domain/dev_framework_codegen.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_services.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_surface.dart';
import 'package:varian/features/canvas/presentation/widgets/upcoming_studio_views.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/workspace_studio_provider.dart';

import '../../test_app.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('DevFrameworkCodegen', () {
    test(
      'generates idiomatic multi-framework code reflecting node properties and children',
      () {
        final frame = CanvasNode(
          id: 'card-frame',
          type: NodeType.frame,
          name: 'Checkout Card',
          x: 0,
          y: 0,
          width: 420,
          height: 260,
          payload: FramePayload(
            name: 'Checkout Card',
            background: const Color(0xFF0F172A),
            borderColor: const Color(0xFF38BDF8),
            cornerRadius: 16,
            layoutDirection: AutoLayoutDirection.vertical,
            itemSpacing: 14,
          ),
        );
        final childText = CanvasNode(
          id: 'child-title',
          type: NodeType.text,
          parentId: frame.id,
          x: 16,
          y: 16,
          width: 240,
          height: 32,
          payload: TextPayload(text: 'Order Summary'),
        );

        for (final fw in WorkspaceDevFramework.values) {
          final code = DevFrameworkCodegen.generateCode(
            fw,
            frame,
            allNodes: [frame, childText],
          );
          expect(code, contains('Order Summary'));
          expect(code, contains('420'));
          expect(code, contains('260'));
        }

        expect(
          DevFrameworkCodegen.generateCode(
            WorkspaceDevFramework.swiftui,
            frame,
            allNodes: [frame, childText],
          ),
          contains('import SwiftUI'),
        );
        expect(
          DevFrameworkCodegen.generateCode(
            WorkspaceDevFramework.flutter,
            frame,
            allNodes: [frame, childText],
          ),
          contains('StatelessWidget'),
        );
        expect(
          DevFrameworkCodegen.generateCode(
            WorkspaceDevFramework.tailwind,
            frame,
            allNodes: [frame, childText],
          ),
          contains('w-[420px]'),
        );
      },
    );

    test(
      'materializeBlueprint and parseCodeToCanvasNodes build grouped Frame + children + CodeBlock',
      () {
        var seq = 0;
        String nextId() => 'dev-${++seq}';

        final blueprintNodes = DevFrameworkCodegen.materializeBlueprint(
          framework: WorkspaceDevFramework.react,
          blueprint: DevUiBlueprint.authCard,
          centerWorld: const Offset(400, 300),
          generateId: nextId,
        );
        final bpFrame = blueprintNodes.first;
        expect(bpFrame.type, NodeType.frame);
        final codeSibling = blueprintNodes.last;
        expect(codeSibling.type, NodeType.codeBlock);
        expect((codeSibling.payload as CodeBlockPayload).language, 'tsx');
        for (final child in blueprintNodes.sublist(
          1,
          blueprintNodes.length - 1,
        )) {
          expect(child.parentId, bpFrame.id);
        }

        final parsedNodes = DevFrameworkCodegen.parseCodeToCanvasNodes(
          framework: WorkspaceDevFramework.nextjs,
          sourceCode: '''export default function HeroTile() {
          return (
            <section style={{ width: 480, height: 220, backgroundColor: '#1E293B', borderRadius: 16 }}>
              <h1>Ship Faster</h1>
              <p>Built straight from Next.js code</p>
              <button>Deploy</button>
            </section>
          );
        }''',
          centerWorld: const Offset(200, 200),
          generateId: nextId,
        );
        final parsedFrame = parsedNodes.first;
        expect(parsedFrame.width, 480);
        expect(parsedFrame.height, 220);
        expect(
          (parsedFrame.payload as FramePayload).name,
          contains('HeroTile'),
        );
        expect((parsedFrame.payload as FramePayload).cornerRadius, 16);
        expect(
          parsedNodes.any(
            (n) =>
                n.payload is TextPayload &&
                (n.payload as TextPayload).text == 'Ship Faster',
          ),
          isTrue,
        );
        expect(parsedNodes.last.type, NodeType.codeBlock);
      },
    );

    test(
      'generateCssTokens includes canvas, panel, and accent CSS custom properties',
      () {
        const appTokens = AppTokens.dark;
        final css = DevFrameworkCodegen.generateCssTokens(appTokens);
        expect(css, contains(':root {'));
        expect(css, contains('--color-canvas:'));
        expect(css, contains('--color-accent:'));
      },
    );
  });

  group('DevInspectorRailPanel & CanvasEditorSurface integration', () {
    testWidgets(
      'switches Inspect/Build/Tokens tabs, swaps frameworks, and invokes Blueprint, Render, and Export callbacks',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final node = CanvasNode(
          id: 'inspect-box',
          type: NodeType.rectangle,
          name: 'Action Pill',
          x: 20,
          y: 40,
          width: 240,
          height: 64,
          payload: ShapePayload(label: 'Get Started'),
        );
        final container = ProviderContainer();
        addTearDown(container.dispose);

        WorkspaceDevFramework? insertedFw;
        DevUiBlueprint? insertedBp;
        String? renderedCode;
        WorkspaceDevFramework? exportedFw;

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: testApp(
              Scaffold(
                body: Align(
                  alignment: Alignment.centerRight,
                  child: DevInspectorRailPanel(
                    nodes: [node],
                    selectedNodeIds: {node.id},
                    onInsertBlueprint: (fw, bp) {
                      insertedFw = fw;
                      insertedBp = bp;
                    },
                    onRenderCodeToCanvas: (_, code) => renderedCode = code,
                    onExportCode: (fw, _) => exportedFw = fw,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Action Pill'), findsOneWidget);

        // Export code in Inspect tab
        await tester.tap(
          find.byKey(const ValueKey('dev-inspector-export-code')),
        );
        await tester.pumpAndSettle();
        expect(exportedFw, WorkspaceDevFramework.flutter);

        // Switch to Build tab
        await tester.tap(find.byKey(const ValueKey('dev-inspector-tab-build')));
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const ValueKey('dev-studio-framework-swiftui')),
        );
        await tester.pumpAndSettle();
        expect(
          container.read(workspaceDevFrameworkProvider),
          WorkspaceDevFramework.swiftui,
        );

        await tester.tap(find.byKey(const ValueKey('dev-blueprint-authCard')));
        await tester.pumpAndSettle();
        expect(insertedFw, WorkspaceDevFramework.swiftui);
        expect(insertedBp, DevUiBlueprint.authCard);

        await tester.enterText(
          find.byKey(const ValueKey('dev-code-to-canvas-input')),
          'VStack { Text("SwiftUI Card") }',
        );
        await tester.tap(
          find.byKey(const ValueKey('dev-render-code-to-canvas')),
        );
        await tester.pumpAndSettle();
        expect(renderedCode, contains('SwiftUI Card'));

        // Switch to Tokens tab
        await tester.tap(
          find.byKey(const ValueKey('dev-inspector-tab-tokens')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('dev-inspector-copy-tokens')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'CanvasEditorSurface materializes framework UI component from Dev Mode onto live Canvas',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final container = ProviderContainer();
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: testApp(
              const CanvasEditorSurface(
                projectId: 'dev-mode-surface-test',
                services: CanvasEditorServices.embedded,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const ValueKey('workspace-studio-tab-dev')),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('dev-inspector-tab-build')));
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const ValueKey('dev-studio-framework-nextjs')),
        );
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const ValueKey('dev-blueprint-heroSection')),
        );
        await tester.pumpAndSettle();

        final nodes = container.read(documentNodesProvider);
        expect(nodes.any((n) => n.type == NodeType.frame), isTrue);
        expect(nodes.any((n) => n.type == NodeType.codeBlock), isTrue);
        expect(
          nodes.any(
            (n) =>
                n.payload is CodeBlockPayload &&
                (n.payload as CodeBlockPayload).title.contains('Next.js'),
          ),
          isTrue,
        );
      },
    );
  });
}
