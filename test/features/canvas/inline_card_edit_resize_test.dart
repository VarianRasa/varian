import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart'
    show PointerDeviceKind, PointerScrollEvent;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_panel_controller.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_services.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_surface.dart';
import 'package:varian/features/canvas/presentation/widgets/nested_board_editor_host.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/selection_provider.dart';
import 'package:varian/features/canvas/state/viewport_provider.dart';
import 'package:varian/features/canvas/utils/hit_tester.dart';

import '../../test_app.dart';

void main() {
  final fixedSizeCases =
      <
        ({
          String label,
          CanvasNode Function() createNode,
          String editorKey,
          Size expectedSize,
        })
      >[
        (
          label: 'To-do List',
          createNode: () => CanvasNode(
            id: 'fixed-todo',
            type: NodeType.todoList,
            x: 120,
            y: 80,
            width: 200,
            height: 160,
            payload: TodoListPayload(
              title: 'Checklist',
              items: [
                TodoItem(id: 'contrast', text: 'Color contrast check'),
                TodoItem(id: 'type', text: 'Typography hierarchy'),
                TodoItem(id: 'touch', text: 'Touch targets'),
              ],
            ),
          ),
          editorKey: 'todo-inline-editor-fixed-todo',
          expectedSize: const Size(200, 160),
        ),
        (
          label: 'Table Matrix',
          createNode: () => CanvasNode(
            id: 'fixed-table',
            type: NodeType.tableGrid,
            x: 120,
            y: 80,
            width: 280,
            height: 130,
            payload: TablePayload(
              columns: ['Module', 'Effort', 'Lead'],
              rows: [
                ['Canvas', '3 days', 'Alex'],
              ],
            ),
          ),
          editorKey: 'table-inline-editor-fixed-table',
          expectedSize: const Size(280, 130),
        ),
        (
          label: 'Column Card',
          createNode: () => CanvasNode(
            id: 'fixed-column',
            type: NodeType.columnContainer,
            x: 120,
            y: 80,
            width: 220,
            height: 240,
            payload: ColumnPayload(
              headerTitle: 'Backlog',
              cards: const [
                ColumnCardItem(id: 'first', title: 'First card'),
                ColumnCardItem(id: 'second', title: 'Second card'),
              ],
            ),
          ),
          editorKey: 'column-inline-editor-fixed-column',
          expectedSize: const Size(220, 240),
        ),
        (
          label: 'Nested Board',
          createNode: () => CanvasNode(
            id: 'fixed-board',
            type: NodeType.nestedBoard,
            x: 120,
            y: 80,
            width: 250,
            height: 160,
            payload: NestedBoardPayload(boardName: 'Board'),
          ),
          editorKey: 'nested-board-inline-editor-fixed-board',
          expectedSize: const Size(250, 160),
        ),
      ];

  testWidgets('To-do editor remains open while its card is resized', (
    tester,
  ) async {
    const editorKey = 'todo-inline-editor-resize-todo';
    final node = CanvasNode(
      id: 'resize-todo',
      type: NodeType.todoList,
      x: 120,
      y: 100,
      width: 300,
      height: 270,
      payload: TodoListPayload(
        title: 'Checklist',
        items: [],
        showProgressBar: false,
      ),
    );
    final container = await _pumpInlineEditor(
      tester,
      node: node,
      editorKey: editorKey,
    );

    final after = await _resizeInlineNode(
      tester,
      container,
      node.id,
      editorKey,
    );

    expect(after.width, greaterThan(node.width));
    expect(after.height, greaterThan(node.height));
    expect(find.byKey(const ValueKey(editorKey)), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('To-do editor remains open when canvas selection changes', (
    tester,
  ) async {
    const editorKey = 'todo-inline-editor-selection-todo';
    final node = CanvasNode(
      id: 'selection-todo',
      type: NodeType.todoList,
      x: 120,
      y: 100,
      width: 300,
      height: 270,
      payload: TodoListPayload(
        title: 'Checklist',
        items: [],
        showProgressBar: false,
      ),
    );
    final container = await _pumpInlineEditor(
      tester,
      node: node,
      editorKey: editorKey,
    );
    final otherNode = node.copyWith(id: 'selection-target', x: 520);
    container.read(documentNodesProvider.notifier).addNode(otherNode);
    await tester.pumpAndSettle();

    final titleField = find.byKey(const ValueKey('todo-inline-title'));
    await tester.enterText(titleField, 'Draft while selecting');
    await tester.pump();

    final targetRect = tester.getRect(
      find.byKey(ValueKey('canvas-node-layer-${otherNode.id}')),
    );
    final surfaceRect = tester.getRect(
      find.byKey(const ValueKey('canvas-pointer-surface')),
    );
    expect(surfaceRect.contains(targetRect.center), isTrue);
    final targetWorldPosition = container
        .read(viewportProvider.notifier)
        .toWorld(targetRect.center - surfaceRect.topLeft);
    expect(
      CanvasHitTester.hitTest(
        container.read(documentNodesProvider),
        targetWorldPosition,
        zoom: container.read(viewportProvider).zoom,
      )?.id,
      otherNode.id,
    );

    await tester.tapAt(targetRect.center);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();

    expect(container.read(selectionProvider), {otherNode.id});
    expect(find.byKey(const ValueKey(editorKey)), findsOneWidget);
    expect(
      tester.widget<EditableText>(_editableField(titleField)).controller.text,
      'Draft while selecting',
    );
    expect(
      (container
                  .read(documentNodesProvider)
                  .firstWhere((candidate) => candidate.id == node.id)
                  .payload
              as TodoListPayload)
          .title,
      'Checklist',
    );
    expect(tester.takeException(), isNull);
  });

  for (final testCase in fixedSizeCases) {
    testWidgets(
      '${testCase.label} editor scrolls within the existing card size',
      (tester) async {
        final node = testCase.createNode();
        final container = await _pumpInlineEditor(
          tester,
          node: node,
          editorKey: testCase.editorKey,
        );

        final current = container.read(documentNodesProvider).single;
        expect(Size(current.width, current.height), testCase.expectedSize);
        expect(tester.takeException(), isNull);

        await tester.drag(
          find.byKey(ValueKey(testCase.editorKey)),
          const Offset(0, -500),
        );
        await tester.pumpAndSettle();

        final save = find.widgetWithText(UiButton, 'Save');
        final cancel = find.widgetWithText(UiButton, 'Cancel');
        expect(save, findsOneWidget);
        expect(cancel, findsOneWidget);

        await tester.ensureVisible(save);
        await tester.pumpAndSettle();
        expect(
          tester
              .getRect(save)
              .overlaps(
                tester.getRect(find.byKey(ValueKey(testCase.editorKey))),
              ),
          isTrue,
        );
        await tester.ensureVisible(cancel);
        await tester.pumpAndSettle();
        expect(
          tester
              .getRect(cancel)
              .overlaps(
                tester.getRect(find.byKey(ValueKey(testCase.editorKey))),
              ),
          isTrue,
        );

        final resized = await _resizeInlineNode(
          tester,
          container,
          node.id,
          testCase.editorKey,
        );
        expect(resized.width, greaterThan(node.width));
        expect(resized.height, greaterThan(node.height));
        expect(find.byKey(ValueKey(testCase.editorKey)), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('Nested Board mouse-wheel scrolling uses its editor controller', (
    tester,
  ) async {
    const editorKey = 'nested-board-inline-editor-fixed-board';
    final container = await _pumpInlineEditor(
      tester,
      node: fixedSizeCases[3].createNode(),
      editorKey: editorKey,
    );
    final editor = find.byKey(const ValueKey(editorKey));
    final scrollBar = find.descendant(
      of: editor,
      matching: find.byType(Scrollbar),
    );
    expect(scrollBar, findsOneWidget);
    expect(tester.widget<Scrollbar>(scrollBar).controller, isNotNull);

    final scrollableFinder = find
        .descendant(of: editor, matching: find.byType(Scrollable))
        .first;
    final scrollable = tester.state<ScrollableState>(scrollableFinder);
    final before = scrollable.position.pixels;
    final scrollPosition = tester.getRect(editor).center;
    await tester.sendEventToBinding(
      PointerScrollEvent(
        viewId: tester.view.viewId,
        timeStamp: Duration.zero,
        kind: PointerDeviceKind.mouse,
        device: 42,
        position: scrollPosition,
        scrollDelta: const Offset(0, 120),
      ),
    );
    await tester.pumpAndSettle();

    expect(scrollable.position.pixels, greaterThan(before));
    expect(container.read(documentNodesProvider).single.id, 'fixed-board');
    expect(tester.takeException(), isNull);
  });

  testWidgets('Nested Board editor scroll works with a mouse wheel', (
    tester,
  ) async {
    const editorKey = 'nested-board-inline-editor-fixed-board';
    final container = await _pumpInlineEditor(
      tester,
      node: fixedSizeCases[3].createNode(),
      editorKey: editorKey,
    );
    final scrollPosition = tester
        .getRect(find.byKey(ValueKey(editorKey)))
        .center;

    await tester.sendEventToBinding(
      PointerScrollEvent(
        viewId: tester.view.viewId,
        timeStamp: Duration.zero,
        kind: PointerDeviceKind.mouse,
        device: 42,
        position: scrollPosition,
        scrollDelta: const Offset(0, 120),
      ),
    );
    await tester.pumpAndSettle();

    expect(container.read(documentNodesProvider).single.id, 'fixed-board');
    expect(tester.takeException(), isNull);
  });

  testWidgets('embedded Column Card keeps its draft until Save', (
    tester,
  ) async {
    const editorKey = 'column-inline-editor-resize-column-save';
    final node = _columnNode('resize-column-save');
    final container = await _pumpInlineEditor(
      tester,
      node: node,
      editorKey: editorKey,
    );

    final titleField = _columnTitleInput(editorKey);
    await tester.enterText(titleField, 'Sprint Ready');
    await tester.pump();

    expect(find.byKey(const ValueKey(editorKey)), findsOneWidget);
    expect(
      (container.read(documentNodesProvider).single.payload as ColumnPayload)
          .headerTitle,
      'Backlog',
    );

    final resized = await _resizeInlineNode(
      tester,
      container,
      node.id,
      editorKey,
    );
    expect(
      tester.widget<EditableText>(titleField).controller.text,
      'Sprint Ready',
    );

    await tester.tap(find.widgetWithText(UiButton, 'Save'));
    await tester.pumpAndSettle();

    final saved = container.read(documentNodesProvider).single;
    expect((saved.payload as ColumnPayload).headerTitle, 'Sprint Ready');
    expect(saved.width, resized.width);
    expect(saved.height, resized.height);
    expect(find.byKey(const ValueKey(editorKey)), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('embedded Column Card Cancel discards draft and resize', (
    tester,
  ) async {
    const editorKey = 'column-inline-editor-resize-column-cancel';
    final node = _columnNode('resize-column-cancel');
    final container = await _pumpInlineEditor(
      tester,
      node: node,
      editorKey: editorKey,
    );

    await tester.enterText(_columnTitleInput(editorKey), 'Sprint Ready');
    await tester.pump();
    expect(find.byKey(const ValueKey(editorKey)), findsOneWidget);

    await _resizeInlineNode(tester, container, node.id, editorKey);
    await tester.tap(find.widgetWithText(UiButton, 'Cancel'));
    await tester.pumpAndSettle();

    final restored = container.read(documentNodesProvider).single;
    expect((restored.payload as ColumnPayload).headerTitle, 'Backlog');
    expect(restored.width, node.width);
    expect(restored.height, node.height);
    expect(find.byKey(const ValueKey(editorKey)), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('To-do Save commits draft and resized bounds', (tester) async {
    final node = fixedSizeCases[0].createNode();
    const editorKey = 'todo-inline-editor-fixed-todo';
    final container = await _pumpInlineEditor(
      tester,
      node: node,
      editorKey: editorKey,
    );

    final title = _editableField(
      find.byKey(const ValueKey('todo-inline-title')),
    );
    await tester.enterText(title, 'Release checklist');
    await tester.pump();
    expect(
      (container.read(documentNodesProvider).single.payload as TodoListPayload)
          .title,
      'Checklist',
    );

    final resized = await _resizeInlineNode(
      tester,
      container,
      node.id,
      editorKey,
    );
    await _scrollEditorToBottom(tester, editorKey);
    await tester.tap(find.widgetWithText(UiButton, 'Save'));
    await tester.pumpAndSettle();

    final saved = container.read(documentNodesProvider).single;
    expect((saved.payload as TodoListPayload).title, 'Release checklist');
    expect(saved.width, resized.width);
    expect(saved.height, resized.height);
    expect(find.byKey(const ValueKey(editorKey)), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('To-do Cancel restores draft and resized bounds', (tester) async {
    final node = fixedSizeCases[0].createNode();
    const editorKey = 'todo-inline-editor-fixed-todo';
    final container = await _pumpInlineEditor(
      tester,
      node: node,
      editorKey: editorKey,
    );

    await tester.enterText(
      _editableField(find.byKey(const ValueKey('todo-inline-title'))),
      'Discarded checklist',
    );
    await tester.pump();
    final resized = await _resizeInlineNode(
      tester,
      container,
      node.id,
      editorKey,
    );
    expect(resized.width, greaterThan(node.width));
    await _scrollEditorToBottom(tester, editorKey);
    await tester.tap(find.widgetWithText(UiButton, 'Cancel'));
    await tester.pumpAndSettle();

    final restored = container.read(documentNodesProvider).single;
    expect((restored.payload as TodoListPayload).title, 'Checklist');
    expect(restored.width, node.width);
    expect(restored.height, node.height);
    expect(find.byKey(const ValueKey(editorKey)), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Table Save commits draft and resized bounds', (tester) async {
    final node = fixedSizeCases[1].createNode();
    const editorKey = 'table-inline-editor-fixed-table';
    final container = await _pumpInlineEditor(
      tester,
      node: node,
      editorKey: editorKey,
    );
    final title = _editableField(
      find.byWidgetPredicate(
        (widget) => widget is UiTextField && widget.hint == 'Table Title...',
      ),
    );
    await tester.enterText(title, 'Release roadmap');
    await tester.pump();
    expect(
      (container.read(documentNodesProvider).single.payload as TablePayload)
          .name,
      isNot('Release roadmap'),
    );

    final resized = await _resizeInlineNode(
      tester,
      container,
      node.id,
      editorKey,
    );
    await tester.tap(find.widgetWithText(UiButton, 'Save'));
    await tester.pumpAndSettle();

    final saved = container.read(documentNodesProvider).single;
    expect((saved.payload as TablePayload).name, 'Release roadmap');
    expect(saved.width, resized.width);
    expect(saved.height, resized.height);
    expect(find.byKey(const ValueKey(editorKey)), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Table Cancel restores draft and resized bounds', (tester) async {
    final node = fixedSizeCases[1].createNode();
    const editorKey = 'table-inline-editor-fixed-table';
    final container = await _pumpInlineEditor(
      tester,
      node: node,
      editorKey: editorKey,
    );
    final originalName = (node.payload as TablePayload).name;
    await tester.enterText(
      _editableField(
        find.byWidgetPredicate(
          (widget) => widget is UiTextField && widget.hint == 'Table Title...',
        ),
      ),
      'Discarded roadmap',
    );
    await tester.pump();
    final resized = await _resizeInlineNode(
      tester,
      container,
      node.id,
      editorKey,
    );
    expect(resized.width, greaterThan(node.width));
    await tester.tap(find.widgetWithText(UiButton, 'Cancel'));
    await tester.pumpAndSettle();

    final restored = container.read(documentNodesProvider).single;
    expect((restored.payload as TablePayload).name, originalName);
    expect(restored.width, node.width);
    expect(restored.height, node.height);
    expect(find.byKey(const ValueKey(editorKey)), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Nested Board Save commits metadata and resized bounds', (
    tester,
  ) async {
    final node = fixedSizeCases[3].createNode();
    const editorKey = 'nested-board-inline-editor-fixed-board';
    final container = await _pumpInlineEditor(
      tester,
      node: node,
      editorKey: editorKey,
    );
    await tester.enterText(
      _editableField(
        find.byWidgetPredicate(
          (widget) => widget is UiTextField && widget.label == 'Board name',
        ),
      ),
      'Launch board',
    );
    await tester.pump();
    expect(
      (container.read(documentNodesProvider).single.payload
              as NestedBoardPayload)
          .boardName,
      'Board',
    );

    final resized = await _resizeInlineNode(
      tester,
      container,
      node.id,
      editorKey,
    );
    await _scrollEditorToBottom(tester, editorKey);
    await tester.tap(find.widgetWithText(UiButton, 'Save'));
    await tester.pumpAndSettle();

    final saved = container.read(documentNodesProvider).single;
    expect((saved.payload as NestedBoardPayload).boardName, 'Launch board');
    expect(saved.width, resized.width);
    expect(saved.height, resized.height);
    expect(find.byKey(const ValueKey(editorKey)), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Nested Board Cancel restores metadata and resized bounds', (
    tester,
  ) async {
    final node = fixedSizeCases[3].createNode();
    const editorKey = 'nested-board-inline-editor-fixed-board';
    final container = await _pumpInlineEditor(
      tester,
      node: node,
      editorKey: editorKey,
    );
    await tester.enterText(
      _editableField(
        find.byWidgetPredicate(
          (widget) => widget is UiTextField && widget.label == 'Board name',
        ),
      ),
      'Discarded board',
    );
    await tester.pump();
    final resized = await _resizeInlineNode(
      tester,
      container,
      node.id,
      editorKey,
    );
    expect(resized.width, greaterThan(node.width));
    await _scrollEditorToBottom(tester, editorKey);
    await tester.tap(find.widgetWithText(UiButton, 'Cancel'));
    await tester.pumpAndSettle();

    final restored = container.read(documentNodesProvider).single;
    expect((restored.payload as NestedBoardPayload).boardName, 'Board');
    expect(restored.width, node.width);
    expect(restored.height, node.height);
    expect(find.byKey(const ValueKey(editorKey)), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Open workspace saves Nested Board metadata first', (
    tester,
  ) async {
    final node = fixedSizeCases[3].createNode();
    const editorKey = 'nested-board-inline-editor-fixed-board';
    final container = await _pumpInlineEditor(
      tester,
      node: node,
      editorKey: editorKey,
    );
    await tester.enterText(
      _editableField(
        find.byWidgetPredicate(
          (widget) => widget is UiTextField && widget.label == 'Board name',
        ),
      ),
      'Saved before open',
    );
    await tester.pump();
    final resized = await _resizeInlineNode(
      tester,
      container,
      node.id,
      editorKey,
    );
    await _scrollEditorToBottom(tester, editorKey);
    await tester.tap(find.widgetWithText(UiButton, 'Open workspace'));
    await tester.pumpAndSettle();

    final saved = container.read(documentNodesProvider).single;
    expect(
      (saved.payload as NestedBoardPayload).boardName,
      'Saved before open',
    );
    expect(saved.width, resized.width);
    expect(saved.height, resized.height);
    expect(find.byType(NestedBoardEditorHost), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

CanvasNode _columnNode(String id) => CanvasNode(
  id: id,
  type: NodeType.columnContainer,
  x: 120,
  y: 80,
  width: 420,
  height: 480,
  payload: ColumnPayload(
    headerTitle: 'Backlog',
    cards: const [ColumnCardItem(id: 'card-1', title: 'First card')],
  ),
);

Finder _columnTitleInput(String editorKey) {
  final header = find.descendant(
    of: find.byKey(ValueKey(editorKey)),
    matching: find.byWidgetPredicate(
      (widget) =>
          widget is UiTextField && widget.hint == 'Column / Stage Title...',
    ),
  );
  return find.descendant(of: header, matching: find.byType(EditableText));
}

Finder _editableField(Finder field) =>
    find.descendant(of: field, matching: find.byType(EditableText)).first;

Future<void> _scrollEditorToBottom(
  WidgetTester tester,
  String editorKey,
) async {
  await tester.drag(find.byKey(ValueKey(editorKey)), const Offset(0, -500));
  await tester.pumpAndSettle();
}

Future<ProviderContainer> _pumpInlineEditor(
  WidgetTester tester, {
  required CanvasNode node,
  required String editorKey,
}) async {
  tester.view.physicalSize = const Size(1200, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final container = ProviderContainer();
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
          projectId: 'inline-card-resize-test',
          panelController: panelController,
          services: CanvasEditorServices.embedded,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();

  container.read(documentNodesProvider.notifier).addNode(node);
  container.read(selectionProvider.notifier).select(node.id);
  await tester.pumpAndSettle();

  final nodeLayer = find.byKey(ValueKey('canvas-node-layer-${node.id}'));
  final editPoint = tester.getRect(nodeLayer).center;
  await tester.tapAt(editPoint);
  await tester.pump(const Duration(milliseconds: 100));
  await tester.tapAt(editPoint);
  await tester.pumpAndSettle();
  expect(find.byKey(ValueKey(editorKey)), findsOneWidget);

  return container;
}

Future<CanvasNode> _resizeInlineNode(
  WidgetTester tester,
  ProviderContainer container,
  String nodeId,
  String editorKey,
) async {
  final before = container
      .read(documentNodesProvider)
      .singleWhere((candidate) => candidate.id == nodeId);
  final editorRect = tester.getRect(find.byKey(ValueKey(editorKey)));
  final surface = tester.getRect(
    find.byKey(const ValueKey('canvas-pointer-surface')),
  );
  final bottomRight =
      surface.topLeft +
      container
          .read(viewportProvider.notifier)
          .toScreen(Offset(before.x + before.width, before.y + before.height));
  final resizeStart = bottomRight + const Offset(4, 4);
  expect(surface.contains(resizeStart), isTrue);
  expect(editorRect.contains(resizeStart), isFalse);
  final viewport = container.read(viewportProvider);
  final resizeWorldPosition = container
      .read(viewportProvider.notifier)
      .toWorld(resizeStart - surface.topLeft);
  expect(
    CanvasHitTester.hitTestHandle(
      [before],
      {nodeId},
      resizeWorldPosition,
      viewport.zoom,
    )?.$2,
    ResizeHandle.bottomRight,
  );
  final gesture = await tester.startGesture(
    resizeStart,
    kind: PointerDeviceKind.mouse,
  );
  await tester.pump();
  await gesture.moveBy(const Offset(5, 5));
  await tester.pump();
  await gesture.moveBy(const Offset(48, 36));
  await tester.pump();
  await gesture.up();
  await tester.pumpAndSettle();

  final after = container
      .read(documentNodesProvider)
      .singleWhere((candidate) => candidate.id == nodeId);
  expect(find.byKey(ValueKey(editorKey)), findsOneWidget);
  return after;
}
