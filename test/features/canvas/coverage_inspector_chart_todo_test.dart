import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:varian/app/theme.dart';
import 'package:varian/domain/models/connector_edge.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/widgets/inspector_panel.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/selection_provider.dart';

MaterialApp _app({required Widget child}) => MaterialApp(
  theme: AppTheme.darkTheme,
  localizationsDelegates: const [
    shadcn.ShadcnLocalizations.delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
  ],
  supportedLocales: const [Locale('en', 'US')],
  home: AppThemeScope(data: AppTheme.darkTheme, child: child),
);

Future<ProviderContainer> _pump(
  WidgetTester tester,
  List<CanvasNode> nodes,
  String selectedId,
) async {
  tester.view.physicalSize = const Size(1400, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final container = ProviderContainer();
  addTearDown(container.dispose);
  container.read(documentNodesProvider.notifier).setNodes(nodes);
  container.read(selectionProvider.notifier).select(selectedId);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: _app(
        child: const Align(
          alignment: Alignment.topLeft,
          child: InspectorPanel(width: 420),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

Future<void> _scrollTo(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    300,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
}

CanvasNode _current(ProviderContainer container, String id) =>
    container.read(documentNodesProvider).firstWhere((n) => n.id == id);

void main() {
  testWidgets('chart title categories series and axis range', (tester) async {
    final node = CanvasNode(
      id: 'chart1',
      type: NodeType.chart,
      x: 0,
      y: 0,
      width: 420,
      height: 300,
      payload: ChartPayload(
        title: 'Sales',
        categories: const ['Q1', 'Q2'],
        series: [
          ChartSeries(name: 'Rev', values: const [3, 7]),
        ],
      ),
    );
    final container = await _pump(tester, [node], 'chart1');
    await _scrollTo(tester, find.text('CHART').first);
    expect(find.text('Chart Type'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('chart_title_chart1')),
      'Revenue',
    );
    await tester.pumpAndSettle();
    var payload = _current(container, 'chart1').payload as ChartPayload;
    expect(payload.title, 'Revenue');

    await tester.enterText(
      find.byKey(const ValueKey('chart_categories_chart1')),
      'Jan, Feb, Mar',
    );
    await tester.pumpAndSettle();
    payload = _current(container, 'chart1').payload as ChartPayload;
    expect(payload.categories, ['Jan', 'Feb', 'Mar']);

    await _scrollTo(tester, find.text('SERIES DATA'));
    expect(find.text('Series Color'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('chart doughnut hole ratio field', (tester) async {
    final node = CanvasNode(
      id: 'chart2',
      type: NodeType.chart,
      x: 0,
      y: 0,
      width: 420,
      height: 300,
      payload: ChartPayload(
        title: 'Share',
        chartType: ChartType.doughnut,
        categories: const ['A', 'B'],
        series: [
          ChartSeries(name: 'S', values: const [2, 5]),
        ],
      ),
    );
    final container = await _pump(tester, [node], 'chart2');
    await _scrollTo(tester, find.text('Hole Ratio'));
    expect(find.text('Hole Ratio'), findsOneWidget);
    final payload = _current(container, 'chart2').payload as ChartPayload;
    expect(payload.chartType, ChartType.doughnut);
    expect(tester.takeException(), isNull);
  });

  testWidgets('todo checklist title progress filter and toggle item', (
    tester,
  ) async {
    final node = CanvasNode(
      id: 'todo1',
      type: NodeType.todoList,
      x: 0,
      y: 0,
      width: 360,
      height: 260,
      payload: TodoListPayload(
        title: 'Sprint',
        items: [
          TodoItem(id: 't1', text: 'Write tests', isDone: true),
          TodoItem(id: 't2', text: 'Ship it'),
        ],
      ),
    );
    final container = await _pump(tester, [node], 'todo1');
    await _scrollTo(tester, find.text('1 of 2 tasks complete'));
    expect(find.text('CHECKLIST'), findsOneWidget);
    expect(find.text('Write tests'), findsWidgets);

    await tester.enterText(
      find.byKey(const ValueKey('inspector-checklist-title-todo1')),
      'Launch',
    );
    await tester.pumpAndSettle();
    var payload = _current(container, 'todo1').payload as TodoListPayload;
    expect(payload.title, 'Launch');

    await _scrollTo(tester, find.text('Ship it'));
    await tester.tap(find.bySemanticsLabel('Mark task done').last);
    await tester.pumpAndSettle();
    payload = _current(container, 'todo1').payload as TodoListPayload;
    expect(payload.items.last.isDone, isTrue);
    expect(find.text('2 of 2 tasks complete'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('nested board name description and open button', (tester) async {
    final child = CanvasNode(
      id: 'sub1',
      type: NodeType.rectangle,
      x: 0,
      y: 0,
      width: 50,
      height: 50,
      payload: ShapePayload(),
    );
    final node = CanvasNode(
      id: 'nest1',
      type: NodeType.nestedBoard,
      x: 0,
      y: 0,
      width: 360,
      height: 260,
      payload: NestedBoardPayload(
        boardName: 'Moodboard',
        description: 'Refs',
        subCanvasId: 'sub-canvas',
        subNodes: [child],
        subEdges: const <CanvasEdge>[],
      ),
    );
    final container = await _pump(tester, [node], 'nest1');
    await _scrollTo(tester, find.text('NESTED BOARD'));
    expect(find.text('Contains 1 canvas items'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('nested-board-name-nest1')),
      'Archive',
    );
    await tester.pumpAndSettle();
    var payload = _current(container, 'nest1').payload as NestedBoardPayload;
    expect(payload.boardName, 'Archive');

    await tester.enterText(
      find.byKey(const ValueKey('nested-board-description-nest1')),
      'Old refs',
    );
    await tester.pumpAndSettle();
    payload = _current(container, 'nest1').payload as NestedBoardPayload;
    expect(payload.description, 'Old refs');
    expect(tester.takeException(), isNull);
  });
}
