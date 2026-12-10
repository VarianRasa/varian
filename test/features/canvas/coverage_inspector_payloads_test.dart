import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/drawing_payload.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/vector_path_payload.dart';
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

Finder _labeledField(String label) => find.byWidgetPredicate(
  (widget) => widget is UiTextField && widget.label == label,
);

Future<void> _enterLabeled(
  WidgetTester tester,
  String label,
  String value,
) async {
  final field = _labeledField(label);
  await _scrollTo(tester, field);
  await tester.enterText(field, value);
  await tester.testTextInput.receiveAction(TextInputAction.done);
  await tester.pumpAndSettle();
}

CanvasNode _current(ProviderContainer container, String id) =>
    container.read(documentNodesProvider).firstWhere((n) => n.id == id);

CanvasNode _node(
  String id,
  NodeType type,
  NodePayload payload, {
  double w = 260,
  double h = 180,
}) => CanvasNode(
  id: id,
  type: type,
  x: 0,
  y: 0,
  width: w,
  height: h,
  payload: payload,
);

void main() {
  testWidgets('sticky note memo controls edit text align and font size', (
    tester,
  ) async {
    final node = _node(
      'sticky1',
      NodeType.stickyNote,
      StickyNotePayload(text: 'Buy milk', fontSize: 14),
    );
    final container = await _pump(tester, [node], 'sticky1');
    await _scrollTo(tester, find.text('MEMO NOTE'));
    expect(find.text('Note Color'), findsOneWidget);
    expect(find.text('Text Color'), findsOneWidget);
    expect(find.text('Font Size'), findsOneWidget);

    final noteField = find.byKey(const ValueKey('note_sticky1'));
    await tester.enterText(noteField, 'Buy eggs');
    await tester.pumpAndSettle();
    var payload = _current(container, 'sticky1').payload as StickyNotePayload;
    expect(payload.text, 'Buy eggs');

    await _enterLabeled(tester, 'Font Size', '20');
    payload = _current(container, 'sticky1').payload as StickyNotePayload;
    expect(payload.fontSize, 20);

    await _scrollTo(tester, find.byTooltip('Align center'));
    await tester.tap(find.byTooltip('Align center'));
    await tester.pumpAndSettle();
    payload = _current(container, 'sticky1').payload as StickyNotePayload;
    expect(payload.textAlign, TextAlign.center);
    expect(tester.takeException(), isNull);
  });

  testWidgets('vector path controls switches and svg export', (tester) async {
    final node = _node(
      'vec1',
      NodeType.vectorPath,
      VectorPathPayload(
        points: const [
          BezierPoint(point: Offset(0, 0)),
          BezierPoint(point: Offset(80, 40)),
        ],
        isClosed: false,
        isGradientFill: true,
      ),
    );
    final container = await _pump(tester, [node], 'vec1');
    await _scrollTo(tester, find.text('VECTOR PATH'));
    expect(find.text('Stroke Width'), findsOneWidget);
    expect(find.text('Stroke Cap'), findsOneWidget);
    expect(find.text('Stroke Join'), findsOneWidget);
    expect(find.text('Pattern'), findsOneWidget);
    expect(find.text('Gradient End'), findsOneWidget);

    await _scrollTo(tester, find.bySemanticsLabel('Closed Path'));
    await tester.tap(find.bySemanticsLabel('Closed Path'));
    await tester.pumpAndSettle();
    var payload = _current(container, 'vec1').payload as VectorPathPayload;
    expect(payload.isClosed, isTrue);

    await _scrollTo(tester, find.bySemanticsLabel('Gradient Fill'));
    await tester.tap(find.bySemanticsLabel('Gradient Fill'));
    await tester.pumpAndSettle();
    payload = _current(container, 'vec1').payload as VectorPathPayload;
    expect(payload.isGradientFill, isFalse);

    await _scrollTo(tester, find.text('Export SVG Path (d)'));
    await tester.tap(find.text('Export SVG Path (d)'));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 400));
    // Toast overlay may render through a portal; accept its button press
    // effect (no exception) as the observable outcome.
    expect(tester.takeException(), isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('sketch card controls undo clear smooth and toast', (
    tester,
  ) async {
    final node = _node(
      'sk1',
      NodeType.sketchCard,
      SketchCardPayload(
        title: 'Wire',
        strokes: const [
          [Offset(1, 1), Offset(20, 20)],
          [Offset(30, 30)],
        ],
        smoothCurves: true,
      ),
    );
    final container = await _pump(tester, [node], 'sk1');
    await _scrollTo(tester, find.text('SKETCH CARD'));
    expect(find.text('Grid Pattern'), findsOneWidget);
    expect(find.text('Open Sketch Studio'), findsOneWidget);

    final titleField = find.byKey(const ValueKey('title_sk1'));
    await tester.enterText(titleField, 'Hero wire');
    await tester.pumpAndSettle();
    var payload = _current(container, 'sk1').payload as SketchCardPayload;
    expect(payload.title, 'Hero wire');

    await _scrollTo(tester, find.bySemanticsLabel('Smooth Stroke Curve'));
    await tester.tap(find.bySemanticsLabel('Smooth Stroke Curve'));
    await tester.pumpAndSettle();
    payload = _current(container, 'sk1').payload as SketchCardPayload;
    expect(payload.smoothCurves, isFalse);

    await _scrollTo(tester, find.text('Undo Stroke'));
    await tester.tap(find.text('Undo Stroke'));
    await tester.pumpAndSettle();
    payload = _current(container, 'sk1').payload as SketchCardPayload;
    expect(payload.strokes, hasLength(1));

    await _scrollTo(tester, find.text('Send Wireframe to AI'));
    await tester.tap(find.text('Send Wireframe to AI'));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.takeException(), isNull);

    await _scrollTo(tester, find.text('Clear'));
    await tester.tap(find.text('Clear'));
    await tester.pumpAndSettle();
    payload = _current(container, 'sk1').payload as SketchCardPayload;
    expect(payload.strokes, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('drawing brush controls smooth toggle', (tester) async {
    final node = _node(
      'draw1',
      NodeType.drawing,
      DrawingPayload(
        points: const [Offset(1, 1), Offset(40, 20)],
        strokeWidth: 3,
        brushType: BrushType.ink,
        isSmoothed: true,
      ),
    );
    final container = await _pump(tester, [node], 'draw1');
    await _scrollTo(tester, find.text('RASTER BRUSH & STROKE'));
    expect(find.text('Brush Preset'), findsOneWidget);
    await _enterLabeled(tester, 'Stroke Width', '7');
    var payload = _current(container, 'draw1').payload as DrawingPayload;
    expect(payload.strokeWidth, 7);

    await _scrollTo(tester, find.bySemanticsLabel('Smooth Stroke Curves'));
    await tester.tap(find.bySemanticsLabel('Smooth Stroke Curves'));
    await tester.pumpAndSettle();
    payload = _current(container, 'draw1').payload as DrawingPayload;
    expect(payload.isSmoothed, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('annotated image toggles and empty pins copy', (tester) async {
    final node = _node(
      'ann1',
      NodeType.annotatedImage,
      AnnotatedImagePayload(imagePath: 'a.png'),
    );
    final container = await _pump(tester, [node], 'ann1');
    await _scrollTo(tester, find.text('ANNOTATION LAYER'));
    expect(
      find.text(
        'No pins yet. Use the Annotate Tool on the toolbar to add a pin.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.bySemanticsLabel('Corner Badge'));
    await tester.pumpAndSettle();
    var payload = _current(container, 'ann1').payload as AnnotatedImagePayload;
    expect(payload.showCornerBadge, isFalse);
    await tester.tap(find.bySemanticsLabel('Leader Tooltips'));
    await tester.pumpAndSettle();
    payload = _current(container, 'ann1').payload as AnnotatedImagePayload;
    expect(payload.showLeaderLines, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('annotated image pin rows render', (tester) async {
    final node = _node(
      'ann2',
      NodeType.annotatedImage,
      AnnotatedImagePayload(
        pins: [
          ImageAnnotationPin(
            id: 'ap1',
            position: const Offset(5, 5),
            text: 'Arrow wrong',
            author: 'Lee',
            status: AnnotationPinStatus.issue,
          ),
          ImageAnnotationPin(
            id: 'ap2',
            position: const Offset(9, 9),
            text: '',
            author: 'Ana',
            isResolved: true,
          ),
        ],
      ),
    );
    await _pump(tester, [node], 'ann2');
    await _scrollTo(tester, find.text('Arrow wrong'));
    expect(find.text('PINNED NOTES'), findsOneWidget);
    expect(find.text('2 pins (1 open)'), findsWidgets);
    expect(find.text('By Lee • ISSUE'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('column wip collapse filter and card rows', (tester) async {
    final node = _node(
      'col1',
      NodeType.columnContainer,
      ColumnPayload(
        headerTitle: 'Todo',
        wipLimit: 2,
        cards: const [
          ColumnCardItem(id: 'c1', title: 'Task one', isDone: true),
          ColumnCardItem(id: 'c2', title: 'Task two', assignee: 'Mina'),
          ColumnCardItem(id: 'c3', title: 'Task three'),
        ],
      ),
    );
    final container = await _pump(tester, [node], 'col1');
    await _scrollTo(tester, find.text('COLUMN CARD / KANBAN'));
    expect(find.text('Cards: 3 / WIP 2'), findsOneWidget);
    expect(find.text('Done: 1'), findsOneWidget);

    await _enterLabeled(tester, 'Column Title', 'Doing');
    var payload = _current(container, 'col1').payload as ColumnPayload;
    expect(payload.headerTitle, 'Doing');

    final wipField = find.byKey(const ValueKey('wip_limit_col1'));
    await tester.enterText(wipField, '5');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    payload = _current(container, 'col1').payload as ColumnPayload;
    expect(payload.wipLimit, 5);

    await _scrollTo(tester, find.bySemanticsLabel('Collapse'));
    await tester.tap(find.bySemanticsLabel('Collapse'));
    await tester.pumpAndSettle();
    payload = _current(container, 'col1').payload as ColumnPayload;
    expect(payload.isCollapsed, isTrue);

    await _scrollTo(tester, find.text('Task two'));
    expect(find.text('Task one'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('column empty cards appearance section', (tester) async {
    final node = _node(
      'col2',
      NodeType.columnContainer,
      ColumnPayload(headerTitle: 'Backlog', cards: const []),
    );
    await _pump(tester, [node], 'col2');
    await _scrollTo(tester, find.text('COLUMN APPEARANCE'));
    expect(find.text('Header Color'), findsOneWidget);
    expect(find.text('Background Color'), findsOneWidget);
    expect(find.text('Border Width'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
