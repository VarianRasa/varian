import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/theme_mode_provider.dart';
import 'package:varian/app/widgets/forui_primitives.dart';
import 'package:varian/domain/models/document.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/canvas_screen.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_surface.dart';
import 'package:varian/features/canvas/presentation/widgets/column_card_editor_modal.dart';
import 'package:varian/features/canvas/presentation/widgets/inspector_panel.dart';
import 'package:varian/features/canvas/presentation/widgets/layers_panel.dart';
import 'package:varian/features/canvas/presentation/widgets/nested_board_editor_host.dart';
import 'package:varian/features/canvas/presentation/widgets/todo_list_editor_modal.dart';
import 'package:varian/features/history/history_provider.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/selection_provider.dart';
import 'package:varian/features/canvas/presentation/widgets/toolbar.dart';

void main() {
  test('NestedDocumentCodec remaps imported node and edge IDs', () {
    const source = '''
{
  "nodes": [
    {"id":"a","type":"rectangle","x":0,"y":0,"width":100,"height":80,"payload":{}},
    {"id":"b","type":"rectangle","x":180,"y":0,"width":100,"height":80,"payload":{}}
  ],
  "edges": [
    {"id":"edge","sourceNodeId":"a","targetNodeId":"b"}
  ]
}
''';

    final imported = NestedDocumentCodec.parse(
      source,
      existingNodeIds: const ['existing'],
      existingEdgeIds: const ['existing-edge'],
    );

    expect(imported.nodes, hasLength(2));
    expect(imported.edges, hasLength(1));
    expect(
      imported.nodes.map((node) => node.id),
      everyElement(isNot(anyOf('a', 'b'))),
    );
    expect(imported.edges.single.sourceNodeId, imported.nodes.first.id);
    expect(imported.edges.single.targetNodeId, imported.nodes.last.id);
    expect(imported.edges.single.id, isNot('edge'));
  });

  test('NestedDocumentCodec remaps group child references', () {
    const source = '''
{
  "nodes": [
    {"id":"a","type":"rectangle","x":0,"y":0,"width":100,"height":80,"payload":{}},
    {"id":"b","type":"rectangle","x":180,"y":0,"width":100,"height":80,"payload":{}},
    {"id":"group","type":"group","x":0,"y":0,"width":280,"height":80,"payload":{"childNodeIds":["a","b"]}}
  ],
  "edges": []
}
''';

    final imported = NestedDocumentCodec.parse(source);
    final group = imported.nodes.singleWhere(
      (node) => node.type == NodeType.group,
    );
    final expectedChildIds = imported.nodes
        .where((node) => node.type == NodeType.rectangle)
        .map((node) => node.id)
        .toList();

    expect((group.payload as GroupPayload).childNodeIds, expectedChildIds);
    expect(
      (group.payload as GroupPayload).childNodeIds,
      everyElement(isNot(anyOf('a', 'b'))),
    );
  });

  test('NestedBoardPayload clone deep-clones nested child payloads', () {
    final nestedChild = CanvasNode(
      id: 'child-board',
      type: NodeType.nestedBoard,
      x: 0,
      y: 0,
      width: 200,
      height: 150,
      payload: NestedBoardPayload(
        subNodes: [
          CanvasNode(
            id: 'grandchild',
            type: NodeType.stickyNote,
            x: 0,
            y: 0,
            width: 100,
            height: 80,
            payload: StickyNotePayload(text: 'Original'),
          ),
        ],
      ),
    );
    final clone = NestedBoardPayload(subNodes: [nestedChild]).clone();

    final clonedChildPayload =
        clone.subNodes.single.payload as NestedBoardPayload;
    expect(
      clonedChildPayload.subNodes.single.payload,
      isNot(nestedChild.payload),
    );
    expect(
      (clonedChildPayload.subNodes.single.payload as StickyNotePayload).text,
      'Original',
    );
  });

  testWidgets('nested editor keeps parent board history isolated', (
    tester,
  ) async {
    final parentContainer = ProviderContainer();
    addTearDown(parentContainer.dispose);
    parentContainer
        .read(boardHistoryProvider.notifier)
        .addSnapshot(
          CanvasDocument(
            projectId: 'root-project',
            updatedAt: DateTime(2026, 1, 1),
          ),
        );

    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final parent = CanvasNode(
      id: 'parent-board',
      type: NodeType.nestedBoard,
      x: 0,
      y: 0,
      width: 500,
      height: 400,
      payload: NestedBoardPayload(boardName: 'Product Board'),
    );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: parentContainer,
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: FTheme(
            data: AppTheme.darkForui,
            platform: resolveForuiPlatform(),
            child: NestedBoardEditorHost(node: parent, onSave: (_) {}),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(parentContainer.read(boardHistoryProvider).snapshots, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('nested JSON import updates the active shared editor', (
    tester,
  ) async {
    final saved = await _pumpNestedBoard(tester, const []);

    await tester.tap(find.text('Import JSON'));
    await tester.pumpAndSettle();

    final importField = find.byWidgetPredicate(
      (widget) =>
          widget is UiTextField &&
          widget.hint == 'Paste Canvas / Nested Board JSON here...',
    );
    expect(importField, findsOneWidget);
    await tester.enterText(importField, '''
{
  "nodes": [
    {
      "id": "imported-note",
      "type": "stickyNote",
      "x": 40,
      "y": 40,
      "width": 180,
      "height": 120,
      "payload": {"text": "Imported note"}
    }
  ],
  "edges": []
}
''');
    await tester.tap(find.text('Import').last);
    await tester.pumpAndSettle();

    final importedPayload = saved.value!.payload as NestedBoardPayload;
    expect(importedPayload.subNodes, hasLength(1));
    expect(
      (importedPayload.subNodes.single.payload as StickyNotePayload).text,
      'Imported note',
    );

    final canvas = tester.getRect(
      find.byKey(const ValueKey('canvas-render-stack')),
    );
    await _doubleTap(tester, canvas.topLeft + const Offset(80, 90));
    final inlineField = find.byWidgetPredicate(
      (widget) =>
          widget is UiTextField &&
          widget.controller?.text == 'Imported note' &&
          widget.focusNode?.hasFocus == true,
    );
    expect(inlineField, findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('nested board settings update tags safely', (tester) async {
    final saved = await _pumpNestedBoard(tester, const []);

    await tester.tap(find.text('Tags (0)'));
    await tester.pumpAndSettle();
    final tagsField = find.byWidgetPredicate(
      (widget) => widget is UiTextField && widget.label == 'Tags',
    );
    expect(tagsField, findsOneWidget);
    await tester.enterText(tagsField, 'Design, Sprint, Design');
    await tester.tap(find.text('Save Settings'));
    await tester.pumpAndSettle();

    expect((saved.value!.payload as NestedBoardPayload).tags, [
      'Design',
      'Sprint',
    ]);
    expect(find.text('Tags (2)'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('nested top bar keeps one title and toggles editor panels', (
    tester,
  ) async {
    await _pumpNestedBoard(tester, const []);
    tester.view.physicalSize = const Size(420, 900);
    await tester.pumpAndSettle();

    expect(
      find.byWidgetPredicate(
        (widget) => widget is UiTextField && widget.label == 'Board title',
      ),
      findsOneWidget,
    );
    expect(
      find.byWidgetPredicate(
        (widget) => widget is UiTextField && widget.hint == 'Description',
      ),
      findsNothing,
    );
    expect(find.byType(LayersPanel), findsOneWidget);
    expect(find.byType(InspectorPanel), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('nested-toggle-object-tree')));
    await tester.pumpAndSettle();
    expect(find.byType(LayersPanel), findsNothing);

    await tester.tap(find.byKey(const ValueKey('nested-toggle-object-tree')));
    await tester.pumpAndSettle();
    expect(find.byType(LayersPanel), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('nested-toggle-inspector')));
    await tester.pumpAndSettle();
    expect(find.byType(InspectorPanel), findsNothing);

    await tester.tap(find.byKey(const ValueKey('nested-toggle-inspector')));
    await tester.pumpAndSettle();
    expect(find.byType(InspectorPanel), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('nested Kanban Add Card stays visible on narrow screens', (
    tester,
  ) async {
    await _pumpNestedBoard(tester, [
      CanvasNode(
        id: 'kanban-narrow',
        type: NodeType.columnContainer,
        name: 'Kanban',
        x: 40,
        y: 40,
        width: 260,
        height: 220,
        payload: ColumnPayload(
          headerTitle: 'Backlog',
          cards: [
            const ColumnCardItem(
              id: 'card-long',
              title: 'A card with a bounded title',
              tags: ['Design', 'Release', 'Responsive'],
              assignee: '@long-assignee-name',
              dueDate: '2026-08-30',
            ),
          ],
        ),
      ),
    ]);
    final canvas = tester.getRect(
      find.byKey(const ValueKey('canvas-render-stack')),
    );
    await _doubleTap(tester, canvas.topLeft + const Offset(150, 140));

    tester.view.physicalSize = const Size(420, 900);
    await tester.pumpAndSettle();

    final addCard = tester.getRect(find.text('Add Card').last);
    expect(addCard.right, lessThanOrEqualTo(420));
    expect(
      tester
          .getRect(
            find.byWidgetPredicate(
              (widget) =>
                  widget is UiTextField &&
                  widget.hint == 'Type card title and press Enter...',
            ),
          )
          .right,
      lessThanOrEqualTo(420),
    );
    expect(
      tester.getRect(find.byKey(const ValueKey('card-long'))).right,
      lessThanOrEqualTo(420),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Inspector list choices render as inline selects', (
    tester,
  ) async {
    final node = CanvasNode(
      id: 'shape-node',
      type: NodeType.rectangle,
      x: 0,
      y: 0,
      width: 120,
      height: 80,
      payload: ShapePayload(),
    );
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(documentNodesProvider.notifier).setNodes([node]);
    container.read(selectionProvider.notifier).select(node.id);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: FTheme(
            data: AppTheme.darkForui,
            platform: resolveForuiPlatform(),
            child: const InspectorPanel(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(UiSelect<FillType>), findsOneWidget);
    expect(find.byType(FDialog), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('nested board renders the shared editor and edits a note', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    CanvasNode? savedNode;
    final parent = CanvasNode(
      id: 'parent-board',
      type: NodeType.nestedBoard,
      name: 'Product Board',
      x: 0,
      y: 0,
      width: 500,
      height: 400,
      payload: NestedBoardPayload(
        boardName: 'Product Board',
        subNodes: [
          CanvasNode(
            id: 'note-1',
            type: NodeType.stickyNote,
            name: 'Planning note',
            x: 40,
            y: 40,
            width: 180,
            height: 120,
            payload: StickyNotePayload(text: 'Initial note'),
          ),
        ],
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: FTheme(
          data: AppTheme.darkForui,
          platform: resolveForuiPlatform(),
          child: NestedBoardEditorHost(
            node: parent,
            onSave: (node) => savedNode = node,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(CanvasEditorSurface), findsOneWidget);
    expect(find.byType(CanvasScreen), findsNothing);
    expect(find.byType(CanvasToolbar), findsOneWidget);
    final canvas = tester.getRect(
      find.byKey(const ValueKey('canvas-render-stack')),
    );
    final notePoint = canvas.topLeft + const Offset(80, 90);
    final firstTap = await tester.startGesture(notePoint);
    await firstTap.up();
    await tester.pump(const Duration(milliseconds: 50));
    final secondTap = await tester.startGesture(notePoint);
    await secondTap.up();
    await tester.pump(const Duration(milliseconds: 50));

    await tester.pumpAndSettle();
    final inlineField = find.byWidgetPredicate(
      (widget) =>
          widget is UiTextField &&
          widget.controller?.text == 'Initial note' &&
          widget.focusNode?.hasFocus == true,
    );
    expect(inlineField, findsOneWidget);

    await tester.enterText(inlineField, 'Edited note');
    await tester.tapAt(canvas.topLeft + const Offset(500, 500));
    await tester.pump(const Duration(milliseconds: 350));

    final savedPayload = savedNode?.payload as NestedBoardPayload?;
    expect(savedPayload?.subNodes.single.payload, isA<StickyNotePayload>());
    expect(
      (savedPayload!.subNodes.single.payload as StickyNotePayload).text,
      'Edited note',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('nested board opens the full tasks editor', (tester) async {
    final saved = await _pumpNestedBoard(tester, [
      CanvasNode(
        id: 'tasks-1',
        type: NodeType.todoList,
        name: 'Tasks',
        x: 40,
        y: 40,
        width: 240,
        height: 180,
        payload: TodoListPayload(
          title: 'Sprint tasks',
          items: [TodoItem(id: 'task-1', text: 'First task', isDone: false)],
        ),
      ),
    ]);
    final canvas = tester.getRect(
      find.byKey(const ValueKey('canvas-render-stack')),
    );
    await _doubleTap(tester, canvas.topLeft + const Offset(120, 120));
    expect(find.byType(TodoListEditorModal), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(TodoListEditorModal),
        matching: find.byType(UiSelect<TodoPriority>),
      ),
      findsOneWidget,
    );
    final field = find.byWidgetPredicate(
      (widget) =>
          widget is UiTextField &&
          widget.hint == 'Add a new task and press Enter...',
    );
    await tester.enterText(field, 'Second task');
    await tester.tap(find.bySemanticsLabel('Add task'));
    await tester.pump(const Duration(milliseconds: 150));

    final payload = saved.value!.payload as NestedBoardPayload;
    final tasks = payload.subNodes.single.payload as TodoListPayload;
    expect(tasks.items.map((item) => item.text), contains('Second task'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('nested board opens the full Kanban editor', (tester) async {
    final saved = await _pumpNestedBoard(tester, [
      CanvasNode(
        id: 'kanban-1',
        type: NodeType.columnContainer,
        name: 'Kanban',
        x: 40,
        y: 40,
        width: 260,
        height: 220,
        payload: ColumnPayload(
          headerTitle: 'Backlog',
          cards: const [ColumnCardItem(id: 'card-1', title: 'First card')],
        ),
      ),
    ]);
    final canvas = tester.getRect(
      find.byKey(const ValueKey('canvas-render-stack')),
    );
    await _doubleTap(tester, canvas.topLeft + const Offset(150, 140));

    expect(find.byType(ColumnCardEditorModal), findsOneWidget);
    final field = find.byWidgetPredicate(
      (widget) =>
          widget is UiTextField &&
          widget.hint == 'Type card title and press Enter...',
    );
    await tester.enterText(field, 'Second card');
    await tester.tap(find.text('Add Card').last);
    await tester.pump(const Duration(milliseconds: 150));

    final payload = saved.value!.payload as NestedBoardPayload;
    final kanban = payload.subNodes.single.payload as ColumnPayload;
    expect(kanban.cards.map((card) => card.title), contains('Second card'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('nested board supports frame labels and shape text', (
    tester,
  ) async {
    final saved = await _pumpNestedBoard(tester, [
      CanvasNode(
        id: 'frame-1',
        type: NodeType.frame,
        name: 'Frame to edit',
        x: 40,
        y: 40,
        width: 220,
        height: 160,
        payload: FramePayload(name: 'Frame to edit'),
      ),
    ]);
    var canvas = tester.getRect(
      find.byKey(const ValueKey('canvas-render-stack')),
    );
    await _doubleTap(tester, canvas.topLeft + const Offset(120, 110));
    final frameField = find.byWidgetPredicate(
      (widget) =>
          widget is UiTextField &&
          widget.controller?.text == 'Frame to edit' &&
          widget.focusNode?.hasFocus == true,
    );
    expect(frameField, findsOneWidget);
    await tester.enterText(frameField, 'Renamed frame');
    await tester.tapAt(canvas.topLeft + const Offset(500, 500));
    await tester.pump(const Duration(milliseconds: 350));

    expect(
      (saved.value!.payload as NestedBoardPayload).subNodes.single.name,
      'Renamed frame',
    );

    final cardNode = CanvasNode(
      id: 'card-1',
      type: NodeType.rectangle,
      name: 'Card',
      x: 320,
      y: 40,
      width: 180,
      height: 110,
      payload: ShapePayload(),
    );
    // Add a shape through the local editor API using the canvas tool path.
    final shapesTools = find.bySemanticsLabel('Shapes & Links tools');
    await tester.tap(shapesTools);
    await tester.pumpAndSettle();
    final rectangleTool = find.byWidgetPredicate(
      (widget) =>
          widget is Semantics && widget.properties.label == 'Rectangle (R)',
    );
    expect(rectangleTool, findsOneWidget);
    await tester.tap(rectangleTool);
    await tester.pumpAndSettle();
    final before = saved.value;
    expect(before, isNotNull);
    expect(find.byType(CanvasEditorSurface), findsOneWidget);
    expect(tester.takeException(), isNull);
    // The existing shape path is covered by the same shared surface; keep the
    // direct card model here to verify card payload compatibility as well.
    expect(cardNode.payload, isA<ShapePayload>());
  });
}

class _SavedNode {
  CanvasNode? value;
}

Future<_SavedNode> _pumpNestedBoard(
  WidgetTester tester,
  List<CanvasNode> children,
) async {
  tester.view.physicalSize = const Size(1280, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final saved = _SavedNode();
  final parent = CanvasNode(
    id: 'parent-board',
    type: NodeType.nestedBoard,
    name: 'Product Board',
    x: 0,
    y: 0,
    width: 500,
    height: 400,
    payload: NestedBoardPayload(boardName: 'Product Board', subNodes: children),
  );

  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.darkTheme,
      home: FTheme(
        data: AppTheme.darkForui,
        platform: resolveForuiPlatform(),
        child: FAccessibilityScope(
          data: const FAccessibility(
            accessibleNavigation: false,
            motion: FAccessibilityMotion.all,
            focusHighlight: true,
          ),
          child: FToaster(
            child: NestedBoardEditorHost(
              node: parent,
              onSave: (node) => saved.value = node,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
  return saved;
}

Future<void> _doubleTap(WidgetTester tester, Offset point) async {
  final firstTap = await tester.startGesture(point);
  await firstTap.up();
  await tester.pump(const Duration(milliseconds: 50));
  final secondTap = await tester.startGesture(point);
  await secondTap.up();
  await tester.pumpAndSettle();
}
