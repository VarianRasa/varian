import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/domain/models/connector_edge.dart';
import 'package:varian/domain/models/document.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/domain/canvas_navigation.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_services.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_surface.dart';
import 'package:varian/features/canvas/state/document_edges_provider.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/selection_provider.dart';
import '../../test_app.dart';

void main() {
  testWidgets(
    'Tab adds a child and Enter adds a sibling without losing canvas focus',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final root = CanvasNode(
        id: 'root',
        type: NodeType.mindMap,
        x: 100,
        y: 100,
        width: 160,
        height: 56,
        payload: MindMapPayload(text: 'Root'),
      );
      container.read(documentNodesProvider.notifier).setNodes([root]);
      container.read(selectionProvider.notifier).select(root.id);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: testApp(
            CanvasEditorSurface(
              projectId: 'mind-map-keyboard-test',
              services: const CanvasEditorServices(
                showProjectHeader: true,
                showLayersByDefault: false,
                enableAutosave: false,
                enableCloudSync: false,
                enableCollaboration: false,
                enableAiStudio: false,
                trackVideoObjectUrls: false,
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      final focus = tester
          .widgetList<Focus>(find.byType(Focus))
          .firstWhere(
            (widget) =>
                widget.focusNode?.debugLabel == 'Canvas editor shortcuts',
          )
          .focusNode!;
      focus.requestFocus();
      await tester.pump();

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      var nodes = container
          .read(documentNodesProvider)
          .where((node) => node.type == NodeType.mindMap)
          .toList();
      expect(nodes, hasLength(2));
      final child = nodes.singleWhere((node) => node.id != root.id);
      expect((child.payload as MindMapPayload).parentNodeId, root.id);
      expect(container.read(documentEdgesProvider), hasLength(1));
      expect(FocusManager.instance.primaryFocus, same(focus));

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      nodes = container
          .read(documentNodesProvider)
          .where((node) => node.type == NodeType.mindMap)
          .toList();
      expect(nodes, hasLength(3));
      final sibling = nodes.singleWhere(
        (node) => node.id != root.id && node.id != child.id,
      );
      expect((sibling.payload as MindMapPayload).parentNodeId, root.id);
      expect(container.read(documentEdgesProvider), hasLength(2));
      expect(FocusManager.instance.primaryFocus, same(focus));

      container.read(documentNodesProvider.notifier).undo();
      await tester.pump();
      expect(
        container
            .read(documentNodesProvider)
            .where((node) => node.type == NodeType.mindMap),
        hasLength(2),
      );
      expect(container.read(documentEdgesProvider), hasLength(1));

      container.read(documentNodesProvider.notifier).redo();
      await tester.pump();
      expect(
        container
            .read(documentNodesProvider)
            .where((node) => node.type == NodeType.mindMap),
        hasLength(3),
      );
      expect(container.read(documentEdgesProvider), hasLength(2));

      container.read(selectionProvider.notifier).select(root.id);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      nodes = container
          .read(documentNodesProvider)
          .where((node) => node.type == NodeType.mindMap)
          .toList();
      final rootSibling = nodes.singleWhere(
        (node) =>
            node.id != root.id &&
            (node.payload as MindMapPayload).parentNodeId == null,
      );
      expect(rootSibling.y, greaterThan(root.y));
      expect(container.read(documentEdgesProvider), hasLength(2));

      container.read(selectionProvider.notifier).select(child.id);
      await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
      await tester.pump();
      expect(
        container
            .read(documentNodesProvider)
            .where((node) => node.type == NodeType.mindMap),
        hasLength(3),
      );
      expect(container.read(documentEdgesProvider), hasLength(1));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('read-only and locked mind-map nodes ignore Tab and Enter', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final root = CanvasNode(
      id: 'readonly-root',
      type: NodeType.mindMap,
      x: 100,
      y: 100,
      width: 160,
      height: 56,
      payload: MindMapPayload(text: 'Root'),
    );
    final document = CanvasDocument(
      projectId: 'mind-map-readonly-test',
      nodes: [root],
      updatedAt: DateTime.utc(2026),
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: testApp(
          CanvasEditorSurface(
            projectId: document.projectId,
            initialDocument: document,
            readOnly: true,
            services: const CanvasEditorServices(
              showProjectHeader: true,
              showLayersByDefault: false,
              enableAutosave: false,
              enableCloudSync: false,
              enableCollaboration: false,
              enableAiStudio: false,
              trackVideoObjectUrls: false,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    container.read(selectionProvider.notifier).select(root.id);
    final focus = tester
        .widgetList<Focus>(find.byType(Focus))
        .firstWhere(
          (widget) => widget.focusNode?.debugLabel == 'Canvas editor shortcuts',
        )
        .focusNode!;
    focus.requestFocus();
    await tester.pump();

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    // Tab can move focus to a link. Test Enter on the editor itself.
    await tester.pump();
    focus.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();

    expect(container.read(documentNodesProvider), hasLength(1));

    final lockedRoot = root.copyWith(locked: true);
    final lockedDocument = document.copyWith(nodes: [lockedRoot]);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: testApp(
          CanvasEditorSurface(
            key: const ValueKey('locked-mind-map-test'),
            projectId: lockedDocument.projectId,
            initialDocument: lockedDocument,
            services: const CanvasEditorServices(
              showProjectHeader: true,
              showLayersByDefault: false,
              enableAutosave: false,
              enableCloudSync: false,
              enableCollaboration: false,
              enableAiStudio: false,
              trackVideoObjectUrls: false,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    container.read(selectionProvider.notifier).select(root.id);
    final lockedFocus = tester
        .widgetList<Focus>(find.byType(Focus))
        .firstWhere(
          (widget) => widget.focusNode?.debugLabel == 'Canvas editor shortcuts',
        )
        .focusNode!;
    lockedFocus.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(container.read(documentNodesProvider), hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('mind-map reflow and connectors stay on the active page', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final container = ProviderContainer();
    addTearDown(container.dispose);
    CanvasNode node(String id, String pageId, double x, {String? parentId}) =>
        CanvasNode(
          id: id,
          type: NodeType.mindMap,
          x: x,
          y: 100,
          width: 160,
          height: 56,
          pageId: pageId,
          payload: MindMapPayload(text: id, parentNodeId: parentId),
        );
    final pageBRoot = node('page-b-root', 'page-b', 600);
    final pageBChild = node(
      'page-b-child',
      'page-b',
      832,
      parentId: pageBRoot.id,
    );
    final document = CanvasDocument(
      projectId: 'mind-map-page-scope-test',
      nodes: [node('page-a-root', 'page-a', 100), pageBRoot, pageBChild],
      edges: [
        CanvasEdge(
          id: 'mindmap:page-b-root:page-b-child',
          sourceNodeId: pageBRoot.id,
          targetNodeId: pageBChild.id,
          routing: ConnectorRouting.curved,
          endMarker: LineMarker.none,
        ),
      ],
      navigation: CanvasNavigationState(
        pages: const [
          CanvasPage(id: 'page-a', name: 'Page A'),
          CanvasPage(id: 'page-b', name: 'Page B'),
        ],
        activePageId: 'page-a',
      ).toJson(),
      updatedAt: DateTime.utc(2026),
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: testApp(
          CanvasEditorSurface(
            projectId: document.projectId,
            initialDocument: document,
            services: const CanvasEditorServices(
              showProjectHeader: true,
              showLayersByDefault: false,
              enableAutosave: false,
              enableCloudSync: false,
              enableCollaboration: false,
              enableAiStudio: false,
              trackVideoObjectUrls: false,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    container.read(selectionProvider.notifier).select('page-a-root');
    final focus = tester
        .widgetList<Focus>(find.byType(Focus))
        .firstWhere(
          (widget) => widget.focusNode?.debugLabel == 'Canvas editor shortcuts',
        )
        .focusNode!;
    focus.requestFocus();
    await tester.pump();

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();

    final nodes = container.read(documentNodesProvider);
    expect(nodes.singleWhere((node) => node.id == 'page-b-root').x, 600);
    expect(nodes.singleWhere((node) => node.id == 'page-b-child').x, 832);
    expect(
      container.read(documentEdgesProvider).map((edge) => edge.id),
      containsAll([
        'mindmap:page-b-root:page-b-child',
        'mindmap:page-a-root:${container.read(selectionProvider).single}',
      ]),
    );
    expect(tester.takeException(), isNull);
  });
}
