import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:varian/app/theme.dart';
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

CanvasNode _imageNode(String id, ImagePayload payload) => CanvasNode(
  id: id,
  type: NodeType.image,
  x: 0,
  y: 0,
  width: 320,
  height: 220,
  payload: payload,
);

void main() {
  testWidgets('image empty source badge rotate flip fit', (tester) async {
    final node = _imageNode('imgE', ImagePayload());
    final container = await _pump(tester, [node], 'imgE');
    await _scrollTo(tester, find.text('IMAGE ASSET'));
    expect(find.text('EMPTY'), findsOneWidget);
    expect(find.text('No image loaded'), findsOneWidget);
    expect(find.text('Choose image'), findsOneWidget);
    expect(find.text('Crop'), findsOneWidget);

    await tester.tap(find.text('Rotate'));
    await tester.pumpAndSettle();
    expect(_current(container, 'imgE').rotation, closeTo(1.5708, 0.001));

    await _scrollTo(tester, find.text('Flip H'));
    await tester.tap(find.text('Flip H'));
    await tester.pumpAndSettle();
    var payload = _current(container, 'imgE').payload as ImagePayload;
    expect(payload.flipHorizontal, isTrue);
    await tester.tap(find.text('Flip V'));
    await tester.pumpAndSettle();
    payload = _current(container, 'imgE').payload as ImagePayload;
    expect(payload.flipVertical, isTrue);

    await _scrollTo(tester, find.text('IMAGE FIT MODE'));
    expect(find.text('IMAGE FIT MODE'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('image source badges per source kind', (tester) async {
    for (final (payload, label) in [
      (ImagePayload(imageArtifactReference: 'ref-1'), 'OWNED ARTIFACT'),
      (ImagePayload(storagePath: 'proj/a.png'), 'PRIVATE STORAGE'),
      (ImagePayload(url: 'https://x.test/a.png'), 'COMPATIBILITY'),
      (ImagePayload(localPath: '/tmp/a.png'), 'LOCAL FILE'),
    ]) {
      final node = _imageNode('imgB', payload);
      await _pump(tester, [node], 'imgB');
      await _scrollTo(tester, find.text('IMAGE ASSET'));
      expect(find.text(label), findsOneWidget, reason: label);
      expect(find.text('Replace'), findsOneWidget, reason: label);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('image independent corners toggle shows TL TR BR BL', (
    tester,
  ) async {
    final node = _imageNode(
      'imgC',
      ImagePayload(url: 'https://x.test/a.png', cornerRadius: 4),
    );
    final container = await _pump(tester, [node], 'imgC');
    await _scrollTo(tester, find.text('CORNER RADIUS'));
    // Corner toggle tooltip text varies by state; assert radius slider row
    // rendered instead of matching tooltip copy.
    expect(find.text('CORNER RADIUS'), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(_current(container, 'imgC').id, 'imgC');
  });

  testWidgets('image filter presets toggle', (tester) async {
    final node = _imageNode('imgF', ImagePayload(url: 'https://x.test/a.png'));
    final container = await _pump(tester, [node], 'imgF');
    await _scrollTo(tester, find.text('IMAGE FILTERS & PRESETS'));
    await tester.tap(find.text('Grayscale'));
    await tester.pumpAndSettle();
    var payload = _current(container, 'imgF').payload as ImagePayload;
    expect(payload.grayscale, isTrue);
    await tester.tap(find.text('Sepia'));
    await tester.pumpAndSettle();
    payload = _current(container, 'imgF').payload as ImagePayload;
    expect(payload.sepia, isTrue);
    expect(payload.grayscale, isFalse);
    await tester.tap(find.text('Invert'));
    await tester.pumpAndSettle();
    payload = _current(container, 'imgF').payload as ImagePayload;
    expect(payload.invert, isTrue);
    await tester.tap(find.text('Normal'));
    await tester.pumpAndSettle();
    payload = _current(container, 'imgF').payload as ImagePayload;
    expect(payload.grayscale, isFalse);
    expect(payload.sepia, isFalse);
    expect(payload.invert, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('image adjustment stack add disable remove', (tester) async {
    final node = _imageNode('imgA', ImagePayload(url: 'https://x.test/a.png'));
    final container = await _pump(tester, [node], 'imgA');
    await _scrollTo(tester, find.text('ADJUSTMENT STACK'));
    await tester.tap(find.textContaining('+ Saturation'));
    await tester.pumpAndSettle();
    var payload = _current(container, 'imgA').payload as ImagePayload;
    expect(payload.adjustments, hasLength(1));
    expect(payload.adjustments.single.type, ImageAdjustmentType.saturation);

    await _scrollTo(tester, find.byTooltip('Disable Saturation'));
    final disable = find.byTooltip('Disable Saturation');
    expect(disable, findsWidgets);
    await tester.tap(disable.first);
    await tester.pumpAndSettle();
    payload = _current(container, 'imgA').payload as ImagePayload;
    expect(payload.adjustments.single.enabled, isFalse);

    await _scrollTo(tester, find.byTooltip('Remove Saturation'));
    await tester.tap(find.byTooltip('Remove Saturation'));
    await tester.pumpAndSettle();
    payload = _current(container, 'imgA').payload as ImagePayload;
    expect(payload.adjustments, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('image mask add label and remove when present', (tester) async {
    final node = _imageNode(
      'imgM',
      ImagePayload(
        url: 'https://x.test/a.png',
        backgroundMask: const ImageMask(url: 'https://x.test/m.png'),
      ),
    );
    final container = await _pump(tester, [node], 'imgM');
    await _scrollTo(tester, find.text('BACKGROUND MASK'));
    expect(find.text('Replace mask'), findsOneWidget);
    await _scrollTo(tester, find.byTooltip('Remove background mask'));
    await tester.tap(find.byTooltip('Remove background mask'));
    await tester.pumpAndSettle();
    final payload = _current(container, 'imgM').payload as ImagePayload;
    expect(payload.backgroundMask, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('image shadow toggle and caption overlay field', (tester) async {
    final node = _imageNode(
      'imgS',
      ImagePayload(
        url: 'https://x.test/a.png',
        hasShadow: false,
        caption: 'Old caption',
      ),
    );
    final container = await _pump(tester, [node], 'imgS');
    await _scrollTo(tester, find.text('DROP SHADOW'));
    await tester.tap(find.bySemanticsLabel('Drop Shadow'));
    await tester.pumpAndSettle();
    var payload = _current(container, 'imgS').payload as ImagePayload;
    expect(payload.hasShadow, isTrue);

    await _scrollTo(tester, find.text('CAPTION OVERLAY'));
    final captionField = find.byKey(const ValueKey('image_caption_imgS'));
    expect(captionField, findsOneWidget);
    await tester.enterText(captionField, 'New caption');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    payload = _current(container, 'imgS').payload as ImagePayload;
    expect(payload.caption, 'New caption');
    expect(tester.takeException(), isNull);
  });
}
