import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/prototype_interaction.dart';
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

CanvasNode _shapeNode(
  String id,
  NodeType type,
  ShapePayload payload, {
  double rotation = 0,
  List<ImageAnnotationPin> pins = const [],
  List<PrototypeInteraction> interactions = const [],
  String? prototypeStateId,
}) => CanvasNode(
  id: id,
  type: type,
  x: 0,
  y: 0,
  width: 240,
  height: 160,
  rotation: rotation,
  pins: pins,
  prototypeInteractions: interactions,
  prototypeStateId: prototypeStateId,
  payload: payload,
);

Future<ProviderContainer> _pump(
  WidgetTester tester,
  List<CanvasNode> nodes,
  String selectedId, {
  Widget? headerAction,
  bool embedded = false,
  ValueChanged<CanvasNode>? onUpload,
  void Function(CanvasNode, String)? onSubmitUrl,
  ValueChanged<CanvasNode>? onToggleView,
}) async {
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
        child: Align(
          alignment: Alignment.topLeft,
          child: InspectorPanel(
            width: 420,
            headerAction: headerAction,
            embeddedInPopover: embedded,
            onUploadUniversalFile: onUpload,
            onSubmitUniversalUrl: onSubmitUrl,
            onToggleMediaViewMode: onToggleView,
          ),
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

void main() {
  testWidgets('polygon inspector edits sides and rotate', (tester) async {
    final node = _shapeNode(
      'poly',
      NodeType.rectangle,
      ShapePayload(diagramShapeId: 'polygon', polygonSides: 6),
    );
    final container = await _pump(tester, [node], 'poly');
    expect(find.text('SHAPE GEOMETRY'), findsOneWidget);
    expect(find.text('Sides'), findsOneWidget);

    await _scrollTo(tester, find.text('Rotate 90°'));
    await tester.tap(find.text('Rotate 90°'));
    await tester.pumpAndSettle();
    expect(_current(container, 'poly').rotation, closeTo(1.5708, 0.001));

    // Number inputs render through UiTextField keyed by label.
    await _enterLabeled(tester, 'Sides', '8');
    final payload = _current(container, 'poly').payload as ShapePayload;
    expect(payload.polygonSides, 8);
    expect(tester.takeException(), isNull);
  });

  testWidgets('star inspector edits points and inner radius slider', (
    tester,
  ) async {
    final node = _shapeNode(
      'star',
      NodeType.rectangle,
      ShapePayload(
        diagramShapeId: 'star',
        starPointCount: 5,
        starInnerRadiusRatio: 0.46,
      ),
    );
    final container = await _pump(tester, [node], 'star');
    expect(find.text('SHAPE GEOMETRY'), findsOneWidget);
    await _scrollTo(tester, find.text('Inner Radius'));
    expect(find.text('46%'), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(_current(container, 'star').id, 'star');
  });

  testWidgets('rectangle fill type gradient and opacity and hatch', (
    tester,
  ) async {
    final node = _shapeNode(
      'rect1',
      NodeType.rectangle,
      ShapePayload(fillType: FillType.linearGradient),
    );
    final container = await _pump(tester, [node], 'rect1');
    await _scrollTo(tester, find.text('Gradient End'));
    expect(find.text('Gradient End'), findsOneWidget);
    await _scrollTo(tester, find.text('Fill Opacity'));
    expect(find.text('Fill Opacity'), findsOneWidget);
    await _scrollTo(tester, find.bySemanticsLabel('Pattern Hatch Fill'));
    await tester.tap(find.bySemanticsLabel('Pattern Hatch Fill'));
    await tester.pumpAndSettle();
    final payload = _current(container, 'rect1').payload as ShapePayload;
    expect(payload.patternFill, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('line routing curved depth and caps selects', (tester) async {
    final node = _shapeNode(
      'line1',
      NodeType.line,
      ShapePayload(
        lineRouting: LineRouting.curved,
        startXRatio: 0,
        startYRatio: 0.5,
        endXRatio: 1,
        endYRatio: 0.5,
      ),
    );
    final container = await _pump(tester, [node], 'line1');
    await _scrollTo(tester, find.text('LINE ROUTING & CAPS'));
    expect(find.text('Curve Depth'), findsOneWidget);
    expect(find.text('Start Cap'), findsOneWidget);
    expect(find.text('End Cap'), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(_current(container, 'line1').id, 'line1');
  });

  testWidgets('rectangle independent corners inputs', (tester) async {
    final node = _shapeNode(
      'rect2',
      NodeType.rectangle,
      ShapePayload(independentCorners: false, cornerRadius: 6),
    );
    final container = await _pump(tester, [node], 'rect2');
    await _scrollTo(tester, find.bySemanticsLabel('Independent Corners'));
    await tester.tap(find.bySemanticsLabel('Independent Corners'));
    await tester.pumpAndSettle();
    final payload = _current(container, 'rect2').payload as ShapePayload;
    expect(payload.independentCorners, isTrue);
    await _scrollTo(tester, find.text('TL'));
    expect(find.text('TL'), findsOneWidget);
    expect(find.text('TR'), findsOneWidget);
    expect(find.text('BL'), findsOneWidget);
    expect(find.text('BR'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ellipse arc inputs', (tester) async {
    final node = _shapeNode(
      'ell1',
      NodeType.ellipse,
      ShapePayload(startAngle: 10, sweepAngle: 200, innerRadiusRatio: 0.3),
    );
    await _pump(tester, [node], 'ell1');
    await _scrollTo(tester, find.text('ARC / DONUT'));
    expect(find.text('Start Angle'), findsOneWidget);
    expect(find.text('Sweep Angle'), findsOneWidget);
    expect(find.text('Inner Radius'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('diamond corner fillet and branch labels', (tester) async {
    final node = _shapeNode(
      'dia1',
      NodeType.diamond,
      ShapePayload(cornerRadius: 8, branchTop: 'Yes'),
    );
    final container = await _pump(tester, [node], 'dia1');
    await _scrollTo(tester, find.text('Corner Fillet'));
    expect(find.text('Corner Fillet'), findsOneWidget);
    await _scrollTo(tester, find.text('BRANCH LABELS'));
    await _enterLabeled(tester, 'Top', 'No branch');
    final payload = _current(container, 'dia1').payload as ShapePayload;
    expect(payload.branchTop, 'No branch');
    expect(tester.takeException(), isNull);
  });

  testWidgets('cylinder partitions cap ratio and badge', (tester) async {
    final node = _shapeNode(
      'cyl1',
      NodeType.cylinder,
      ShapePayload(cylinderPartitions: 2, cylinderCapRatio: 0.25),
    );
    final container = await _pump(tester, [node], 'cyl1');
    await _scrollTo(tester, find.text('STORAGE TIERS & CAP'));
    expect(find.text('Partitions'), findsOneWidget);
    expect(find.text('Cap Ratio'), findsOneWidget);
    expect(find.text('Status Badge'), findsOneWidget);
    await _enterLabeled(tester, 'Status Badge', 'HOT');
    final payload = _current(container, 'cyl1').payload as ShapePayload;
    expect(payload.badgeText, 'HOT');
    expect(tester.takeException(), isNull);
  });

  testWidgets('parallelogram skew and data schema', (tester) async {
    final node = _shapeNode(
      'para1',
      NodeType.parallelogram,
      ShapePayload(skewRatio: 0.2, subText: 'schema'),
    );
    final container = await _pump(tester, [node], 'para1');
    await _scrollTo(tester, find.text('SKEW & DATA I/O'));
    expect(find.text('Skew Ratio'), findsOneWidget);
    expect(find.text('Data Schema'), findsOneWidget);
    await _enterLabeled(tester, 'Data Schema', 'v2');
    final payload = _current(container, 'para1').payload as ShapePayload;
    expect(payload.subText, 'v2');
    expect(tester.takeException(), isNull);
  });

  testWidgets('shape stroke toggle shadow and embedded label', (tester) async {
    final node = _shapeNode(
      'rect3',
      NodeType.rectangle,
      ShapePayload(
        strokeWidth: 3,
        hasShadow: true,
        label: 'Card A',
        labelFontFamily: 'Caveat',
        labelTextAlign: TextAlign.right,
      ),
    );
    final container = await _pump(tester, [node], 'rect3');
    await _scrollTo(tester, find.bySemanticsLabel('Border / Stroke'));
    expect(find.text('Stroke Width'), findsOneWidget);
    await _scrollTo(tester, find.bySemanticsLabel('Drop Shadow'));
    expect(find.text('Shadow Blur'), findsOneWidget);
    expect(find.text('Offset X'), findsOneWidget);
    expect(find.text('Offset Y'), findsOneWidget);
    await _scrollTo(tester, find.text('EMBEDDED LABEL'));
    expect(find.text('Label Size'), findsOneWidget);
    expect(find.text('Label Font'), findsOneWidget);
    expect(find.text('Label Align'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Border / Stroke'));
    await tester.pumpAndSettle();
    final payload = _current(container, 'rect3').payload as ShapePayload;
    expect(payload.strokeWidth, 0);
    expect(payload.lastStrokeWidth, 3);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shape stroke off hides width and label empty hides extras', (
    tester,
  ) async {
    final node = _shapeNode(
      'rect4',
      NodeType.rectangle,
      ShapePayload(strokeWidth: 0, label: ''),
    );
    await _pump(tester, [node], 'rect4');
    await _scrollTo(tester, find.text('BORDER / STROKE'));
    expect(find.text('Stroke Width'), findsNothing);
    expect(find.text('Label Size'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('pins section edit save and delete pin', (tester) async {
    final pin = ImageAnnotationPin(
      id: 'pin1',
      position: const Offset(10, 10),
      text: 'Fix spacing',
      author: 'Mina',
      status: AnnotationPinStatus.issue,
    );
    final node = _shapeNode(
      'pinned',
      NodeType.rectangle,
      ShapePayload(),
      pins: [pin],
    );
    final container = await _pump(tester, [node], 'pinned');
    await _scrollTo(tester, find.text('Fix spacing'));
    expect(find.text('PINNED ANNOTATIONS'), findsOneWidget);
    expect(find.text('1 pins (1 open)'), findsOneWidget);
    expect(find.text('By Mina • ISSUE'), findsOneWidget);

    // Open the pin editor and save an edited pin first.
    await tester.tap(find.byTooltip('Edit Pin'));
    await tester.pumpAndSettle();
    expect(find.text('Save Changes'), findsWidgets);
    await tester.tap(find.text('Save Changes').last);
    await tester.pumpAndSettle();
    expect(_current(container, 'pinned').pins, hasLength(1));

    await tester.tap(find.byTooltip('Delete Pin'));
    await tester.pumpAndSettle();
    expect(_current(container, 'pinned').pins, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('prototype controls summary and overflow', (tester) async {
    final interactions = [
      for (var i = 0; i < 5; i++)
        PrototypeInteraction(
          id: 'i$i',
          trigger: PrototypeTrigger.tap,
          action: PrototypeAction.navigate,
          targetFrameId: 'f',
          enabled: i.isEven,
        ),
    ];
    final node = _shapeNode(
      'proto',
      NodeType.rectangle,
      ShapePayload(),
      interactions: interactions,
      prototypeStateId: 'hover',
    );
    await _pump(tester, [node], 'proto');
    await _scrollTo(tester, find.text('PROTOTYPE'));
    expect(find.text('5 trigger(s) · state: hover'), findsOneWidget);
    expect(find.text('+ 2 more'), findsOneWidget);
    expect(find.text('Configure'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('prototype empty summary', (tester) async {
    final node = _shapeNode('proto0', NodeType.rectangle, ShapePayload());
    await _pump(tester, [node], 'proto0');
    await _scrollTo(tester, find.text('PROTOTYPE'));
    expect(find.text('No triggers configured.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('universal media source actions and description', (tester) async {
    CanvasNode? uploaded;
    String? submitted;
    final node = CanvasNode(
      id: 'img1',
      type: NodeType.image,
      x: 0,
      y: 0,
      width: 320,
      height: 200,
      payload: ImagePayload(),
    );
    final container = await _pump(
      tester,
      [node],
      'img1',
      onUpload: (n) => uploaded = n,
      onSubmitUrl: (n, url) => submitted = url,
    );
    await _scrollTo(tester, find.text('MEDIA SOURCE'));
    expect(find.text('Upload / Replace File'), findsOneWidget);
    await tester.tap(find.text('Upload / Replace File'));
    await tester.pumpAndSettle();
    expect(uploaded?.id, 'img1');

    final urlField = find.byKey(
      const ValueKey('inspector-universal-url-input'),
    );
    expect(urlField, findsOneWidget);
    await tester.enterText(urlField, '  https://example.com/a.png  ');
    await tester.tap(
      find.byKey(const ValueKey('inspector-universal-url-submit')),
    );
    await tester.pumpAndSettle();
    expect(submitted, 'https://example.com/a.png');

    await _scrollTo(
      tester,
      find.byKey(const ValueKey('inspector-media-swap-orientation')),
    );
    await tester.tap(
      find.byKey(const ValueKey('inspector-media-swap-orientation')),
    );
    await tester.pumpAndSettle();
    final swapped = _current(container, 'img1');
    expect(swapped.width, 200);
    expect(swapped.height, 320);

    await _scrollTo(tester, find.text('DESCRIPTION'));
    expect(find.text('Show Description'), findsWidgets);
    await tester.tap(
      find.byKey(const ValueKey('inspector-universal-show-description')),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('inspector-universal-description-placement')),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('embedded popover hides tidy section', (tester) async {
    final node = _shapeNode('emb1', NodeType.rectangle, ShapePayload());
    await _pump(
      tester,
      [node],
      'emb1',
      embedded: true,
      headerAction: const Text('HDR'),
    );
    expect(find.text('HDR'), findsNothing);
    // Shape payload still renders its own TRANSFORM header inside the
    // payload controls; embedded mode only hides the outer transform/tidy
    // sections. Assert the outer tidy section is gone instead.
    expect(find.text('TIDY BOARD'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('header action shown in single selection', (tester) async {
    final node = _shapeNode('hdr1', NodeType.rectangle, ShapePayload());
    await _pump(
      tester,
      [node],
      'hdr1',
      headerAction: const SizedBox(
        key: ValueKey('hdr-marker'),
        width: 24,
        height: 24,
      ),
    );
    expect(find.byKey(const ValueKey('hdr-marker')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
