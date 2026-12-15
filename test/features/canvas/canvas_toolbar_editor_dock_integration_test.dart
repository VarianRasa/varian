import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_panel_controller.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_services.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_surface.dart';
import 'package:varian/features/canvas/presentation/widgets/sprint34_node_editors.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/selection_provider.dart';
import 'package:varian/features/canvas/state/tool_provider.dart';
import 'package:varian/features/document/presentation/document_editor_screen.dart';
import 'package:varian/features/drawing_paper/presentation/studio/drawing_studio_screen.dart';
import 'package:varian/features/mermaid/presentation/mermaid_editor_dialog.dart';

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
    'Mermaid tool spawn auto-opens docked editor and Escape closes dock while keeping node selected',
    (tester) async {
      final container = await pumpCanvasSurface(tester);

      container.read(activeToolProvider.notifier).setTool(CanvasTool.mermaid);
      await tester.pump();

      // Tap the canvas center: (500, 320) lands on the bottom toolbar dock
      // strip at the default 1280x800 viewport and never reaches _spawnNodeAt.
      // The 400ms pump flushes the GestureDetector double-tap deadline so
      // the tap recognizer fires (pumpAndSettle alone stops at pending timers).
      await tester.tapAt(const Offset(640, 400));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();

      final dockFinder = find.byKey(
        const ValueKey('canvas-toolbar-editor-dock'),
      );
      expect(dockFinder, findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('canvas-toolbar-editor-dock-header')),
          matching: find.text('Mermaid Diagram'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: dockFinder,
          matching: find.byType(MermaidEditorDialog),
        ),
        findsOneWidget,
      );
      expect(
        UiDockedPanelScope.isDockedOf(
          tester.element(find.byType(MermaidEditorDialog)),
        ),
        isTrue,
      );
      expect(
        Navigator.of(tester.element(find.byType(CanvasEditorSurface))).canPop(),
        isFalse,
      );

      final createdNodes = container.read(documentNodesProvider);
      expect(createdNodes, hasLength(1));
      expect(createdNodes.single.type, NodeType.mermaid);
      final createdNodeId = createdNodes.single.id;
      expect(container.read(selectionProvider), contains(createdNodeId));

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      expect(dockFinder, findsNothing);
      expect(
        find.byKey(const ValueKey('canvas-toolbar-editor-dock-empty')),
        findsOneWidget,
      );
      expect(container.read(selectionProvider), contains(createdNodeId));
      expect(tester.takeException(), isNull);
    },
  );

  // Production opens CodeBlock edits in the docked CodeBlockEditorDialog
  // (_openCodeBlockEditorDialog via _openDockedEditorPanel) from both
  // double-tap and the Edit Code context action. No inline card editor
  // (code-block-inline-editor-*) exists in lib; the toolbar's
  // isCodeBlockEditing/Cancel Code Edit affordances are never wired.
  // Assert the actual docked-editor contract instead of the missing keys.
  testWidgets('double-clicking a CodeBlock node opens the docked code editor', (
    tester,
  ) async {
    final codeNode = CanvasNode(
      id: 'dock-code-node',
      type: NodeType.codeBlock,
      x: 120,
      y: 120,
      width: 320,
      height: 200,
      payload: CodeBlockPayload(
        title: 'Snippet',
        language: 'dart',
        code: 'void main() {}',
      ),
    );
    final container = await pumpCanvasSurface(tester, initialNodes: [codeNode]);

    await doubleTapNode(tester, 'dock-code-node');

    expect(find.byType(CodeBlockEditorDialog), findsOneWidget);
    expect(
      find.byKey(const ValueKey('canvas-toolbar-editor-dock')),
      findsOneWidget,
    );
    await tester.enterText(
      find.byKey(const ValueKey('code-block-title-field')),
      'Updated snippet',
    );
    await tester.enterText(
      find.byKey(const ValueKey('code-block-code-field')),
      'void main() { print("Updated"); }',
    );
    await tester.tap(find.byKey(const ValueKey('code-block-save')));
    await tester.pumpAndSettle();

    expect(find.byType(CodeBlockEditorDialog), findsNothing);
    final savedPayload =
        container.read(documentNodesProvider).single.payload
            as CodeBlockPayload;
    expect(savedPayload.title, 'Updated snippet');
    expect(savedPayload.code, 'void main() { print("Updated"); }');
    expect(tester.takeException(), isNull);
  });

  testWidgets('Edit Code context action opens the docked code editor', (
    tester,
  ) async {
    final codeNode = CanvasNode(
      id: 'toolbar-inline-code-node',
      type: NodeType.codeBlock,
      x: 120,
      y: 120,
      width: 320,
      height: 200,
      payload: CodeBlockPayload(code: 'final answer = 42;'),
    );
    final container = await pumpCanvasSurface(tester, initialNodes: [codeNode]);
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

    expect(find.byType(CodeBlockEditorDialog), findsOneWidget);
    expect(
      find.byKey(const ValueKey('canvas-toolbar-editor-dock')),
      findsOneWidget,
    );
    // Close without saving via the dock close affordance.
    await tester.tap(
      find.byKey(const ValueKey('canvas-toolbar-editor-dock-close')),
    );
    await tester.pumpAndSettle();
    expect(find.byType(CodeBlockEditorDialog), findsNothing);
    expect(tester.takeException(), isNull);
  });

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
    'expanding docked DocumentEditorScreen flushes uncommitted edits to full-screen route',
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
          matching: find.byType(DocumentEditorScreen),
        ),
        findsOneWidget,
      );

      // Edit the document title without clicking Save (uncommitted draft).
      final titleField = find
          .descendant(of: dockFinder, matching: find.byType(UiTextField))
          .first;
      await tester.enterText(titleField, 'Flushed Draft Title');
      await tester.pump();

      // Expand to full screen; uncommitted edits must be flushed first.
      await tester.tap(expandFinder);
      await tester.pumpAndSettle();

      expect(dockFinder, findsNothing);
      final fullScreenEditor = find.byType(DocumentEditorScreen);
      expect(fullScreenEditor, findsOneWidget);
      final editorWidget = tester.widget<DocumentEditorScreen>(
        fullScreenEditor,
      );
      expect(editorWidget.initialPayload.title, 'Flushed Draft Title');

      final updatedNode = container
          .read(documentNodesProvider)
          .firstWhere((n) => n.id == 'dock-doc-node');
      expect(
        (updatedNode.payload as DocumentPayload).title,
        'Flushed Draft Title',
      );
      expect(tester.takeException(), isNull);
    },
  );
}
