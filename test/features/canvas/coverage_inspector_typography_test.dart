import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/rich_text.dart';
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

CanvasNode _textNode(String id, TextPayload payload) => CanvasNode(
  id: id,
  type: NodeType.text,
  x: 0,
  y: 0,
  width: 320,
  height: 220,
  payload: payload,
);

void main() {
  testWidgets('typography size axes locale spellcheck toggles', (tester) async {
    final node = _textNode(
      'txt1',
      TextPayload(
        text: 'Hello',
        fontSize: 18,
        spellCheckEnabled: false,
        localeTag: 'en-US',
      ),
    );
    final container = await _pump(tester, [node], 'txt1');
    await _scrollTo(tester, _labeledField('Text Content'));
    await _enterLabeled(tester, 'Size', '24');
    var payload = _current(container, 'txt1').payload as TextPayload;
    expect(payload.fontSize, 24);

    await _enterLabeled(tester, 'Weight Axis', '700');
    payload = _current(container, 'txt1').payload as TextPayload;
    expect(payload.fontAxes['wght'], 700);

    await _enterLabeled(tester, 'Width Axis', '80');
    payload = _current(container, 'txt1').payload as TextPayload;
    expect(payload.fontAxes['wdth'], 80);

    await _enterLabeled(tester, 'Locale fallback', 'id-ID');
    payload = _current(container, 'txt1').payload as TextPayload;
    expect(payload.localeTag, 'id-ID');

    await _enterLabeled(tester, 'Line Height', '1.5');
    payload = _current(container, 'txt1').payload as TextPayload;
    expect(payload.lineHeight, 1.5);

    await _enterLabeled(tester, 'Letter Space', '2');
    payload = _current(container, 'txt1').payload as TextPayload;
    expect(payload.letterSpacing, 2);

    await _scrollTo(tester, find.bySemanticsLabel('Spellcheck / IME fallback'));
    await tester.tap(find.bySemanticsLabel('Spellcheck / IME fallback'));
    await tester.pumpAndSettle();
    payload = _current(container, 'txt1').payload as TextPayload;
    expect(payload.spellCheckEnabled, isTrue);

    // Style toggles B/I/U/S near the top of typography section.
    await _scrollTo(tester, find.bySemanticsLabel('Toggle B formatting'));
    await tester.tap(find.bySemanticsLabel('Toggle B formatting'));
    await tester.pumpAndSettle();
    payload = _current(container, 'txt1').payload as TextPayload;
    expect(payload.fontWeight, FontWeight.bold);
    expect(tester.takeException(), isNull);
  });

  testWidgets('typography outline shadow badge background fields', (
    tester,
  ) async {
    final node = _textNode(
      'txt2',
      TextPayload(text: 'Styled', strokeWidth: 1, shadowBlurRadius: 4),
    );
    final container = await _pump(tester, [node], 'txt2');
    await _scrollTo(tester, find.text('Outline Color'));
    expect(find.text('Shadow Color'), findsOneWidget);
    expect(find.text('Background Badge'), findsOneWidget);
    await _enterLabeled(tester, 'Badge Radius', '10');
    var payload = _current(container, 'txt2').payload as TextPayload;
    expect(payload.backgroundRadius, 10);
    await _enterLabeled(tester, 'Badge Padding', '16');
    payload = _current(container, 'txt2').payload as TextPayload;
    expect(payload.backgroundPadding, 16);
    await _enterLabeled(tester, 'Shadow Blur', '9');
    payload = _current(container, 'txt2').payload as TextPayload;
    expect(payload.shadowBlurRadius, 9);
    expect(tester.takeException(), isNull);
  });

  testWidgets('markdown mode label switches text field label', (tester) async {
    final node = _textNode(
      'txt3',
      TextPayload(text: '# Title', renderMode: TextRenderMode.markdown),
    );
    await _pump(tester, [node], 'txt3');
    await _scrollTo(tester, _labeledField('Markdown Text'));
    expect(_labeledField('Markdown Text'), findsOneWidget);
    expect(_labeledField('Text Content'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('text on path controls when path node exists', (tester) async {
    final pathNode = CanvasNode(
      id: 'pathcurve',
      type: NodeType.vectorPath,
      x: 0,
      y: 0,
      width: 200,
      height: 120,
      name: 'Curve A',
      payload: VectorPathPayload(
        points: const [BezierPoint(point: Offset(0, 0))],
      ),
    );
    final node = _textNode(
      'txt4',
      TextPayload(text: 'On path', textPathNodeId: 'pathcurve'),
    );
    final container = await _pump(tester, [pathNode, node], 'txt4');
    await _scrollTo(tester, find.text('Text on Path'));
    expect(find.text('Path Offset'), findsOneWidget);
    await _enterLabeled(tester, 'Path Offset', '12');
    var payload = _current(container, 'txt4').payload as TextPayload;
    expect(payload.textPathOffset, 12);
    await _scrollTo(tester, find.bySemanticsLabel('Reverse path direction'));
    await tester.tap(find.bySemanticsLabel('Reverse path direction'));
    await tester.pumpAndSettle();
    payload = _current(container, 'txt4').payload as TextPayload;
    expect(payload.textPathReversed, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('rich text editor block toggles and delete', (tester) async {
    final node = _textNode(
      'txt5',
      TextPayload(
        text: 'Rich',
        renderMode: TextRenderMode.rich,
        blocks: const [
          RichTextBlock(
            type: RichTextBlockType.paragraph,
            spans: [RichTextSpan(text: 'First block')],
          ),
        ],
      ),
    );
    final container = await _pump(tester, [node], 'txt5');
    await _scrollTo(
      tester,
      find.byKey(const ValueKey('inspector-rich-text-block-0')),
    );
    expect(find.text('PARAGRAPH'), findsWidgets);

    final blockField = find.byKey(const ValueKey('rich_block_0'));
    await tester.enterText(blockField, 'Edited block');
    await tester.pumpAndSettle();
    var payload = _current(container, 'txt5').payload as TextPayload;
    expect(payload.blocks!.single.plainText, 'Edited block');

    await _scrollTo(tester, find.bySemanticsLabel('Toggle B formatting').last);
    await tester.tap(find.bySemanticsLabel('Toggle B formatting').last);
    await tester.pumpAndSettle();
    payload = _current(container, 'txt5').payload as TextPayload;
    expect(payload.blocks!.single.spans.single.bold, isTrue);

    await _scrollTo(tester, find.byTooltip('Delete rich text block'));
    await tester.tap(find.byTooltip('Delete rich text block'));
    await tester.pumpAndSettle();
    payload = _current(container, 'txt5').payload as TextPayload;
    expect(payload.blocks, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('object history button opens empty history copy', (tester) async {
    final node = CanvasNode(
      id: 'hist1',
      type: NodeType.rectangle,
      x: 0,
      y: 0,
      width: 200,
      height: 120,
      payload: ShapePayload(),
    );
    await _pump(tester, [node], 'hist1');
    await tester.tap(find.byTooltip('Object History'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Object history'), findsWidgets);
    expect(find.textContaining('No history recorded yet.'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
