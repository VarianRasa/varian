import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_panel_controller.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_services.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_surface.dart';
import 'package:varian/features/canvas/presentation/widgets/card_inline_editors.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/selection_provider.dart';
import 'package:varian/features/canvas/state/tool_provider.dart';
import 'package:varian/features/drawing_paper/presentation/studio/drawing_studio_screen.dart';

import '../../test_app.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<ProviderContainer> pumpCanvasSurface(
    WidgetTester tester, {
    List<CanvasNode> initialNodes = const [],
    Size viewportSize = const Size(1280, 800),
  }) async {
    tester.view.physicalSize = viewportSize;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final container = ProviderContainer(
      overrides: [
        documentNodesProvider.overrideWith(
          (ref) => DocumentNodesNotifier(ref, initialNodes: initialNodes),
        ),
      ],
    );
    addTearDown(container.dispose);

    final panelController = CanvasEditorPanelController(
      initialShowLayers: false,
      initialShowInspector: false,
    );
    addTearDown(panelController.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: testApp(
          CanvasEditorSurface(
            projectId: 'toolbar-dock-integration-test',
            services: CanvasEditorServices.embedded,
            panelController: panelController,
          ),
        ),
      ),
    );
    await tester.pump();
    return container;
  }

  Future<void> doubleTapNode(WidgetTester tester, String nodeId) async {
    final nodeLayer = find.byKey(ValueKey('canvas-node-layer-$nodeId'));
    expect(nodeLayer, findsOneWidget);
    final nodeCenter = tester.getRect(nodeLayer).center;
    await tester.tapAt(nodeCenter);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(nodeCenter);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'Mermaid tool spawn opens inline card editor directly with no docked popup',
    (tester) async {
      final container = await pumpCanvasSurface(tester);

      container.read(activeToolProvider.notifier).setTool(CanvasTool.mermaid);
      await tester.pump();

      await tester.tapAt(const Offset(640, 400));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('canvas-toolbar-editor-dock')),
        findsNothing,
      );
      expect(find.byType(MermaidInlineEditor), findsOneWidget);

      final createdNodes = container.read(documentNodesProvider);
      expect(createdNodes, hasLength(1));
      expect(createdNodes.single.type, NodeType.mermaid);
      final createdNodeId = createdNodes.single.id;
      expect(container.read(selectionProvider), contains(createdNodeId));

      await tester.tap(
        find.descendant(
          of: find.byType(MermaidInlineEditor),
          matching: find.text('Cancel'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(MermaidInlineEditor), findsNothing);
      expect(container.read(selectionProvider), contains(createdNodeId));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'double-clicking a CodeBlock node edits directly inline inside the card with no popup',
    (tester) async {
      final codeNode = CanvasNode(
        id: 'dock-code-node',
        type: NodeType.codeBlock,
        x: 120,
        y: 120,
        width: 360,
        height: 240,
        payload: CodeBlockPayload(
          title: 'Snippet',
          language: 'dart',
          code: 'void main() {}',
        ),
      );
      final container = await pumpCanvasSurface(
        tester,
        initialNodes: [codeNode],
      );

      await doubleTapNode(tester, 'dock-code-node');

      expect(
        find.byKey(const ValueKey('canvas-toolbar-editor-dock')),
        findsNothing,
      );
      expect(find.byType(CodeBlockInlineEditor), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('code-inline-title')),
        'Updated snippet',
      );
      await tester.enterText(
        find.byKey(const ValueKey('code-inline-body')),
        'void main() { print("Updated"); }',
      );
      await tester.tap(
        find.descendant(
          of: find.byType(CodeBlockInlineEditor),
          matching: find.text('Save'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(CodeBlockInlineEditor), findsNothing);
      final savedPayload =
          container.read(documentNodesProvider).single.payload
              as CodeBlockPayload;
      expect(savedPayload.title, 'Updated snippet');
      expect(savedPayload.code, 'void main() { print("Updated"); }');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Edit Code context action opens the inline code editor directly on the card',
    (tester) async {
      final codeNode = CanvasNode(
        id: 'toolbar-inline-code-node',
        type: NodeType.codeBlock,
        x: 120,
        y: 120,
        width: 360,
        height: 240,
        payload: CodeBlockPayload(code: 'final answer = 42;'),
      );
      final container = await pumpCanvasSurface(
        tester,
        initialNodes: [codeNode],
      );
      container.read(selectionProvider.notifier).select(codeNode.id);
      await tester.pumpAndSettle();
      final mouse = await tester.createGesture(
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      addTearDown(mouse.removePointer);
      await mouse.down(
        tester.getCenter(
          find.byKey(ValueKey('canvas-node-layer-${codeNode.id}')),
        ),
      );
      await mouse.up();
      await tester.pumpAndSettle();
      expect(find.text('Edit Code'), findsOneWidget);
      await tester.tap(find.text('Edit Code'));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('canvas-toolbar-editor-dock')),
        findsNothing,
      );
      expect(find.byType(CodeBlockInlineEditor), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: find.byType(CodeBlockInlineEditor),
          matching: find.text('Cancel'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(CodeBlockInlineEditor), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'double-clicking a DrawingPaper node shows Expand Full Screen and expands to DrawingStudioScreen',
    (tester) async {
      final paperNode = CanvasNode(
        id: 'dock-paper-node',
        type: NodeType.drawingPaper,
        x: 120,
        y: 120,
        width: 320,
        height: 240,
        payload: DrawingPaperPayload(),
      );
      await pumpCanvasSurface(tester, initialNodes: [paperNode]);

      await doubleTapNode(tester, 'dock-paper-node');

      final dockFinder = find.byKey(
        const ValueKey('canvas-toolbar-editor-dock'),
      );
      final expandFinder = find.byKey(
        const ValueKey('canvas-toolbar-editor-dock-expand'),
      );
      expect(dockFinder, findsOneWidget);
      expect(expandFinder, findsOneWidget);
      expect(
        find.descendant(
          of: dockFinder,
          matching: find.byType(DrawingStudioScreen),
        ),
        findsOneWidget,
      );
      expect(
        Navigator.of(tester.element(find.byType(CanvasEditorSurface))).canPop(),
        isFalse,
      );

      await tester.tap(expandFinder);
      await tester.pumpAndSettle();

      expect(dockFinder, findsNothing);
      expect(find.byType(DrawingStudioScreen), findsOneWidget);
      expect(
        Navigator.of(tester.element(find.byType(DrawingStudioScreen))).canPop(),
        isTrue,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'switching active tool away from select dismisses an open docked panel',
    (tester) async {
      final paperNode = CanvasNode(
        id: 'dock-tool-switch-node',
        type: NodeType.drawingPaper,
        x: 120,
        y: 120,
        width: 320,
        height: 240,
        payload: DrawingPaperPayload(),
      );
      final container = await pumpCanvasSurface(
        tester,
        initialNodes: [paperNode],
      );

      await doubleTapNode(tester, 'dock-tool-switch-node');

      final dockFinder = find.byKey(
        const ValueKey('canvas-toolbar-editor-dock'),
      );
      expect(dockFinder, findsOneWidget);

      container.read(activeToolProvider.notifier).setTool(CanvasTool.brush);
      await tester.pumpAndSettle();

      expect(dockFinder, findsNothing);
      expect(
        find.byKey(const ValueKey('canvas-toolbar-editor-dock-empty')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'double-tapping a locked CodeBlock node does not start inline editing',
    (tester) async {
      final lockedCodeNode = CanvasNode(
        id: 'dock-locked-code-node',
        type: NodeType.codeBlock,
        x: 120,
        y: 120,
        width: 320,
        height: 200,
        locked: true,
        payload: CodeBlockPayload(
          title: 'Locked Snippet',
          language: 'dart',
          code: 'void main() {}',
        ),
      );
      await pumpCanvasSurface(tester, initialNodes: [lockedCodeNode]);

      await doubleTapNode(tester, 'dock-locked-code-node');

      expect(
        find.byKey(const ValueKey('canvas-toolbar-editor-dock')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('canvas-toolbar-editor-dock-empty')),
        findsOneWidget,
      );
      expect(
        find.byKey(
          const ValueKey('code-block-inline-editor-dock-locked-code-node'),
        ),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'double-clicking a Document card edits inline on the card with no popup dock',
    (tester) async {
      final docNode = CanvasNode(
        id: 'dock-doc-node',
        type: NodeType.document,
        x: 120,
        y: 120,
        width: 320,
        height: 220,
        payload: DocumentPayload(title: 'Initial Draft'),
      );
      final container = await pumpCanvasSurface(
        tester,
        initialNodes: [docNode],
      );

      await doubleTapNode(tester, 'dock-doc-node');

      expect(
        find.byKey(const ValueKey('canvas-toolbar-editor-dock')),
        findsNothing,
      );
      expect(find.byType(DocumentInlineEditor), findsOneWidget);

      final titleField = find
          .descendant(
            of: find.byType(DocumentInlineEditor),
            matching: find.byType(TextField),
          )
          .first;
      await tester.enterText(titleField, 'Inline Draft Title');
      await tester.tap(
        find.descendant(
          of: find.byType(DocumentInlineEditor),
          matching: find.text('Save'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(DocumentInlineEditor), findsNothing);
      final updatedNode = container
          .read(documentNodesProvider)
          .firstWhere((n) => n.id == 'dock-doc-node');
      expect(
        (updatedNode.payload as DocumentPayload).title,
        'Inline Draft Title',
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'switching CodeBlock language replaces starter snippet and preserves custom code',
    (tester) async {
      final codeNode = CanvasNode(
        id: 'lang-switch-code-node',
        type: NodeType.codeBlock,
        x: 120,
        y: 120,
        width: 420,
        height: 280,
        payload: CodeBlockPayload(
          title: 'Snippet',
          language: 'dart',
          code: "void main() {\n  print('Hello Varian');\n}",
        ),
      );
      final container = await pumpCanvasSurface(
        tester,
        initialNodes: [codeNode],
      );

      await doubleTapNode(tester, 'lang-switch-code-node');

      // Switch DART -> TYPESCRIPT
      await tester.tap(find.byTooltip('Language'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('TYPESCRIPT'));
      await tester.pumpAndSettle();

      var body = tester.widget<TextField>(
        find.byKey(const ValueKey('code-inline-body')),
      );
      expect(body.controller!.text, contains('console.log'));

      // Switch TYPESCRIPT -> PYTHON
      await tester.tap(find.byTooltip('Language'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('PYTHON'));
      await tester.pumpAndSettle();

      body = tester.widget<TextField>(
        find.byKey(const ValueKey('code-inline-body')),
      );
      expect(body.controller!.text, contains('def main()'));

      // Write custom code and switch PYTHON -> SQL: custom code must be kept.
      await tester.enterText(
        find.byKey(const ValueKey('code-inline-body')),
        'custom_user_code = 123',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Language'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('SQL'));
      await tester.pumpAndSettle();

      body = tester.widget<TextField>(
        find.byKey(const ValueKey('code-inline-body')),
      );
      expect(body.controller!.text, 'custom_user_code = 123');

      await tester.tap(
        find.descendant(
          of: find.byType(CodeBlockInlineEditor),
          matching: find.text('Save'),
        ),
      );
      await tester.pumpAndSettle();

      final saved =
          container.read(documentNodesProvider).single.payload
              as CodeBlockPayload;
      expect(saved.language, 'sql');
      expect(saved.code, 'custom_user_code = 123');
      expect(tester.takeException(), isNull);
    },
  );
}
