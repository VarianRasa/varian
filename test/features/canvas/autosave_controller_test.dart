import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/features/canvas/state/autosave_controller.dart';
import 'package:varian/features/canvas/state/document_edges_provider.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/viewport_provider.dart';
import 'package:varian/domain/models/document.dart';
import 'package:varian/domain/models/viewport.dart' as canvas_viewport;
import 'package:varian/features/canvas/presentation/canvas_screen.dart';
import 'package:varian/domain/models/connector_edge.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import '../../test_app.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  ProviderContainer createContainer() {
    final container = ProviderContainer();
    final keepAlive = container.listen(autosaveControllerProvider, (_, __) {});
    addTearDown(() {
      keepAlive.close();
      container.dispose();
    });
    return container;
  }

  CanvasNode testNode(String id) => CanvasNode(
    id: id,
    type: NodeType.rectangle,
    x: 100,
    y: 100,
    width: 120,
    height: 80,
    payload: ShapePayload(),
  );

  test('canvas changes are autosaved and survive document reload', () async {
    final container = createContainer();
    final autosave = container.read(autosaveControllerProvider);
    autosave.init('project_1');

    container.read(documentNodesProvider.notifier).addNode(testNode('tool_1'));

    await Future<void>.delayed(const Duration(milliseconds: 900));

    final saved = await container
        .read(localStorageServiceProvider)
        .loadDocument('project_1');
    expect(saved?.nodes.map((node) => node.id), contains('tool_1'));
  });

  test('pending canvas changes are flushed immediately on exit', () async {
    final container = createContainer();
    final autosave = container.read(autosaveControllerProvider);
    autosave.init('project_2');

    container.read(documentNodesProvider.notifier).addNode(testNode('tool_2'));
    container
        .read(documentEdgesProvider.notifier)
        .addEdge(
          const CanvasEdge(
            id: 'edge_2',
            sourceNodeId: 'tool_2',
            targetNodeId: 'tool_2',
          ),
        );
    container.read(viewportProvider.notifier).setPosition(40, 60);
    container.read(viewportProvider.notifier).setZoom(1.5);
    await autosave.saveImmediately();

    final saved = await container
        .read(localStorageServiceProvider)
        .loadDocument('project_2');
    expect(saved?.nodes.map((node) => node.id), contains('tool_2'));
    expect(saved?.edges.map((edge) => edge.id), contains('edge_2'));
    expect(saved?.viewport.x, 40);
    expect(saved?.viewport.y, 60);
    expect(saved?.viewport.zoom, 1.5);
  });

  test('restoring a snapshot replaces canvas state and persists it', () async {
    final container = createContainer();
    final autosave = container.read(autosaveControllerProvider);
    autosave.init('project_restore');
    container
        .read(documentNodesProvider.notifier)
        .addNode(testNode('old_node'));
    await autosave.saveImmediately();

    final restored = CanvasDocument(
      projectId: 'project_restore',
      nodes: [testNode('restored_node')],
      edges: const [
        CanvasEdge(
          id: 'restored_edge',
          sourceNodeId: 'restored_node',
          targetNodeId: 'restored_node',
        ),
      ],
      viewport: const canvas_viewport.Viewport(x: 12, y: 24, zoom: 1.25),
      updatedAt: DateTime.now(),
    );
    await autosave.restoreDocument(restored);

    expect(
      container.read(documentNodesProvider).map((node) => node.id),
      contains('restored_node'),
    );
    expect(
      container.read(documentNodesProvider).map((node) => node.id),
      isNot(contains('old_node')),
    );
    final saved = await container
        .read(localStorageServiceProvider)
        .loadDocument('project_restore');
    expect(saved?.nodes.map((node) => node.id), contains('restored_node'));
    expect(saved?.edges.map((edge) => edge.id), contains('restored_edge'));
    expect(saved?.viewport.zoom, 1.25);
    expect(container.read(historyProvider).canUndo, isFalse);
  });

  testWidgets('CanvasScreen flushes changes when the document is popped', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: testForuiApp(const CanvasScreen(projectId: 'project_3')),
      ),
    );
    await tester.pump();
    await tester.pump();

    container.read(documentNodesProvider.notifier).addNode(testNode('tool_3'));
    await tester.pump();
    await tester.pumpWidget(const SizedBox());
    await tester.pump();

    final saved = await container
        .read(localStorageServiceProvider)
        .loadDocument('project_3');
    expect(saved?.nodes.map((node) => node.id), contains('tool_3'));
  });

  testWidgets(
    'CanvasScreen renders video cards without an audio payload cast',
    (tester) async {
      tester.view.physicalSize = const Size(1920, 1080);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final container = ProviderContainer();
      addTearDown(container.dispose);
      container
          .read(documentNodesProvider.notifier)
          .addNode(
            CanvasNode(
              id: 'video-card-1',
              type: NodeType.videoCard,
              x: 100,
              y: 100,
              width: 240,
              height: 150,
              payload: VideoPayload(),
            ),
          );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: testForuiApp(const CanvasScreen(projectId: 'project_5')),
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('read-only CanvasScreen does not autosave local changes', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: testForuiApp(
          const CanvasScreen(projectId: 'project_4', readOnly: true),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    container.read(documentNodesProvider.notifier).addNode(testNode('tool_4'));
    await tester.pumpWidget(const SizedBox());
    await tester.pump();

    final saved = await container
        .read(localStorageServiceProvider)
        .loadDocument('project_4');
    expect(saved, isNull);
  });
}
