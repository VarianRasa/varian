import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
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

CanvasNode _frameNode(String id, FramePayload payload) => CanvasNode(
  id: id,
  type: NodeType.frame,
  x: 0,
  y: 0,
  width: 360,
  height: 260,
  payload: payload,
);

FramePayload _payload(ProviderContainer container, String id) =>
    _current(container, id).payload as FramePayload;

void main() {
  testWidgets('frame fill visibility opacity remove and gradient end', (
    tester,
  ) async {
    final node = _frameNode(
      'fr1',
      FramePayload(
        fills: const [
          FrameFill(color: Color(0xFF112233), gradientEnd: Color(0xFF445566)),
          FrameFill(color: Color(0xFF778899)),
        ],
      ),
    );
    final container = await _pump(tester, [node], 'fr1');
    await _scrollTo(tester, find.text('SURFACE & APPEARANCE'));
    expect(find.text('Fill 1 Color'), findsOneWidget);
    await _scrollTo(tester, find.byTooltip('Remove Gradient'));
    expect(find.byTooltip('Remove Gradient'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('frame-fill-visible-fr1-0')));
    await tester.pumpAndSettle();
    expect(_payload(container, 'fr1').fills!.first.visible, isFalse);

    await _scrollTo(
      tester,
      find.byKey(const ValueKey('frame-fill-remove-fr1-1')),
    );
    await tester.tap(find.byKey(const ValueKey('frame-fill-remove-fr1-1')));
    await tester.pumpAndSettle();
    expect(_payload(container, 'fr1').fills, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('frame corner radius uniform and independent fields', (
    tester,
  ) async {
    final node = _frameNode('fr2', FramePayload(cornerRadius: 6));
    final container = await _pump(tester, [node], 'fr2');
    await _scrollTo(tester, find.text('Corner Radius'));
    await _enterLabeled(tester, 'Corner Radius', '18');
    expect(_payload(container, 'fr2').cornerRadius, 18);
    expect(_payload(container, 'fr2').cornerRadii?.topLeft, 18);
    expect(tester.takeException(), isNull);
  });

  testWidgets('frame stroke add visibility weight and remove', (tester) async {
    // First stroke uses the legacy border fields; a second stroke renders
    // the indexed Stroke N controls.
    final node = _frameNode(
      'fr3',
      FramePayload(
        strokes: [
          FrameStroke(color: const Color(0xFF000000), weight: 2),
          FrameStroke(color: const Color(0xFF111111), weight: 3),
        ],
      ),
    );
    final container = await _pump(tester, [node], 'fr3');
    await _scrollTo(tester, find.text('Stroke 2 Color'));
    expect(find.text('Stroke 2 Color'), findsWidgets);

    await _enterLabeled(tester, 'Stroke 2 Weight', '5');
    expect(_payload(container, 'fr3').strokes![1].weight, 5);

    await _scrollTo(
      tester,
      find.byKey(const ValueKey('frame-stroke-visible-fr3-1')),
    );
    await tester.tap(find.byKey(const ValueKey('frame-stroke-visible-fr3-1')));
    await tester.pumpAndSettle();
    expect(_payload(container, 'fr3').strokes![1].visible, isFalse);

    await _scrollTo(
      tester,
      find.byKey(const ValueKey('frame-stroke-remove-fr3-1')),
    );
    await tester.tap(find.byKey(const ValueKey('frame-stroke-remove-fr3-1')));
    await tester.pumpAndSettle();
    expect(_payload(container, 'fr3').strokes, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('frame effects add blur edit move and remove', (tester) async {
    final node = _frameNode(
      'fr4',
      FramePayload(
        effects: [
          FrameEffect(type: FrameEffectType.dropShadow, blurRadius: 6),
          FrameEffect(type: FrameEffectType.innerShadow, blurRadius: 3),
        ],
      ),
    );
    final container = await _pump(tester, [node], 'fr4');
    await _scrollTo(tester, find.text('EFFECTS'));
    expect(find.byKey(const ValueKey('frame-effect-add-fr4')), findsOneWidget);

    await _enterLabeled(tester, 'Effect 1 blur', '14');
    expect(_payload(container, 'fr4').effects!.first.blurRadius, 14);

    await _scrollTo(tester, find.bySemanticsLabel('Move effect 1 down'));
    await tester.tap(find.bySemanticsLabel('Move effect 1 down'));
    await tester.pumpAndSettle();
    expect(
      _payload(container, 'fr4').effects!.first.type,
      FrameEffectType.innerShadow,
    );

    await _scrollTo(
      tester,
      find.byKey(const ValueKey('frame-effect-remove-fr4-0')),
    );
    await tester.tap(find.byKey(const ValueKey('frame-effect-remove-fr4-0')));
    await tester.pumpAndSettle();
    expect(_payload(container, 'fr4').effects, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('frame layout grid toggle and guide add toggle', (tester) async {
    final node = _frameNode(
      'fr5',
      FramePayload(
        showLayoutGrid: false,
        layoutGuides: const [FrameLayoutGuide()],
      ),
    );
    final container = await _pump(tester, [node], 'fr5');
    await _scrollTo(tester, find.text('LAYOUT GRID'));
    expect(find.text('Show layout grid'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Show frame layout grid'));
    await tester.pumpAndSettle();
    expect(_payload(container, 'fr5').showLayoutGrid, isTrue);

    await _scrollTo(tester, find.text('LAYOUT GUIDES'));
    expect(find.text('1 guides'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('frame-layout-guide-add-fr5')));
    await tester.pumpAndSettle();
    expect(_payload(container, 'fr5').layoutGuides, hasLength(2));
    expect(find.text('2 guides'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('frame shader preset row renders', (tester) async {
    final node = _frameNode('fr6', FramePayload());
    await _pump(tester, [node], 'fr6');
    await _scrollTo(tester, find.text('SHADER'));
    expect(find.text('SHADER'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('frame-shader-preset-fr6')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('frame auto-layout flow buttons and grid columns', (
    tester,
  ) async {
    final node = _frameNode('fr7', FramePayload());
    final container = await _pump(tester, [node], 'fr7');
    await _scrollTo(tester, find.text('AUTO-LAYOUT ENGINE'));
    final horizontal = find.byKey(const ValueKey('frame-flow-horizontal-fr7'));
    expect(horizontal, findsOneWidget);
    await tester.tap(horizontal);
    await tester.pumpAndSettle();
    expect(_payload(container, 'fr7').flow, FrameFlow.horizontal);

    final grid = find.byKey(const ValueKey('frame-flow-grid-fr7'));
    await tester.tap(grid);
    await tester.pumpAndSettle();
    expect(_payload(container, 'fr7').flow, FrameFlow.grid);
    await _enterLabeled(tester, 'Columns', '4');
    expect(_payload(container, 'fr7').gridColumnCount, 4);
    expect(tester.takeException(), isNull);
  });

  testWidgets('frame preset swap orientation button', (tester) async {
    final node = _frameNode('fr8', FramePayload(isLandscape: false));
    final container = await _pump(tester, [node], 'fr8');
    await _scrollTo(tester, find.text('FRAME PRESET & SIZE'));
    await _scrollTo(tester, find.byTooltip('Swap Orientation (Portrait)'));
    await tester.tap(find.byTooltip('Swap Orientation (Portrait)'));
    await tester.pumpAndSettle();
    expect(_payload(container, 'fr8').isLandscape, isTrue);
    expect(_current(container, 'fr8').payload, isA<FramePayload>());
    expect(tester.takeException(), isNull);
  });
}
