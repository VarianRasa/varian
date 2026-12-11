import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/stacki_style.dart';
import 'package:varian/features/canvas/presentation/widgets/stacki_style_panel2.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';

import '../../test_app.dart';

CanvasNode _frameNode() {
  return CanvasNode(
    id: 'stacki2-frame-1',
    type: NodeType.frame,
    name: 'Hero',
    x: 0,
    y: 0,
    width: 640,
    height: 400,
    payload: FramePayload(name: 'Hero'),
  );
}

CanvasNode _textNode() {
  return CanvasNode(
    id: 'stacki2-text-1',
    type: NodeType.text,
    name: 'Headline',
    x: 24,
    y: 32,
    width: 320,
    height: 48,
    payload: TextPayload(text: 'Halo Stacki'),
  );
}

ProviderContainer _container(CanvasNode node) {
  final container = ProviderContainer(
    overrides: [
      documentNodesProvider.overrideWith(
        (ref) => DocumentNodesNotifier(ref, initialNodes: [node]),
      ),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

Widget _app(ProviderContainer container, CanvasNode node) => testApp(
  UncontrolledProviderScope(
    container: container,
    child: StackiStylePanel2(selectedNode: node),
  ),
);

void main() {
  testWidgets('tanpa seleksi menampilkan empty state', (tester) async {
    // The panel is a ConsumerStatefulWidget (tab sync watches
    // stackiPanelTabProvider even in the empty state), so it needs a
    // ProviderScope — same as every other test here.
    await tester.pumpWidget(
      testApp(
        const ProviderScope(child: StackiStylePanel2(selectedNode: null)),
      ),
    );
    // Default test locale is en (batch 8 l10n); the Indonesian string
    // is covered by the localization unit itself.
    expect(find.textContaining('Select a node'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('panel menampilkan semua section Style', (tester) async {
    final node = _textNode();
    final container = _container(node);
    await tester.pumpWidget(_app(container, node));
    await tester.pumpAndSettle();

    expect(find.text('Base'), findsWidgets);
    expect(find.text('CSS Code'), findsOneWidget);
    expect(find.text('Flex/Grid Child'), findsOneWidget);
    expect(find.text('Layout'), findsOneWidget);
    expect(find.text('Spacing'), findsWidgets);
    expect(find.text('Size'), findsWidgets);
    expect(find.text('Position'), findsWidgets);
    expect(find.text('Typography'), findsWidgets);
    expect(find.text('Backgrounds'), findsWidgets);
    expect(find.text('Borders'), findsWidgets);
    expect(find.text('Effects'), findsWidgets);
    expect(find.text('Other properties'), findsWidgets);
    expect(find.text('Style'), findsOneWidget);
    expect(find.text('Settings'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('margin edit membangun review plan dan Apply menulis store', (
    tester,
  ) async {
    final node = _textNode();
    final container = _container(node);
    await tester.pumpWidget(_app(container, node));
    await tester.pumpAndSettle();

    final marginTop = find.byKey(const ValueKey('stacki-margin-top'));
    expect(marginTop, findsOneWidget);
    await tester.ensureVisible(marginTop);
    await tester.enterText(marginTop, '12');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    // Sebelum Apply store belum berubah.
    var stored = container.read(documentNodesProvider).single;
    expect(stored.payload.effectiveStackiStyle.marginTop, 0);
    expect(find.byKey(const ValueKey('stacki2-review-panel')), findsOneWidget);

    final applyButton = find.byKey(const ValueKey('stacki2-review-apply'));
    await tester.ensureVisible(applyButton);
    await tester.pumpAndSettle();
    await tester.tap(applyButton);
    await tester.pumpAndSettle();

    stored = container.read(documentNodesProvider).single;
    expect(stored.payload.effectiveStackiStyle.marginTop, 12);
    expect(
      container.read(historyProvider).undoStack,
      hasLength(1),
      reason: 'satu edit style harus satu langkah undo',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Batal membuang plan style dan canvas tidak tersentuh', (
    tester,
  ) async {
    final node = _textNode();
    final container = _container(node);
    await tester.pumpWidget(_app(container, node));
    await tester.pumpAndSettle();

    final marginTop = find.byKey(const ValueKey('stacki-margin-top'));
    await tester.ensureVisible(marginTop);
    await tester.enterText(marginTop, '12');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('stacki2-review-panel')), findsOneWidget);

    final cancelButton = find.byKey(const ValueKey('stacki2-review-cancel'));
    await tester.ensureVisible(cancelButton);
    await tester.pumpAndSettle();
    await tester.tap(cancelButton);
    await tester.pumpAndSettle();

    final stored = container.read(documentNodesProvider).single;
    expect(stored.payload.effectiveStackiStyle.marginTop, 0);
    expect(container.read(historyProvider).undoStack, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tab Settings menampilkan Tag/class/style/Attributes/Comment', (
    tester,
  ) async {
    final node = _textNode();
    final container = _container(node);
    await tester.pumpWidget(_app(container, node));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('stacki-panel-tabs')));
    await tester.pumpAndSettle();
    // Tap the Settings tab label inside UiTabs.
    await tester.tap(find.text('Settings').last);
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('stacki-settings-tag')), findsWidgets);
    expect(find.text('Attributes'), findsWidgets);
    expect(find.text('Comment'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Settings attributes: inline edit + duplicate guard', (
    tester,
  ) async {
    final node = _textNode().copyWith(
      payload: TextPayload(
        text: 'Halo Stacki',
        stackiStyle: const StackiStyle(
          settingsAttributes: StackiSettingsAttributes(
            attributes: [
              MapEntry('data-id', '1'),
              MapEntry('data-role', 'hero'),
            ],
          ),
        ),
      ),
    );
    final container = _container(node);
    await tester.pumpWidget(_app(container, node));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Settings').last);
    await tester.pumpAndSettle();

    // Inline key edit commits through the review path.
    final keyField = find.byKey(const ValueKey('stacki-attr-key-0'));
    await tester.ensureVisible(keyField);
    await tester.pumpAndSettle();
    await tester.enterText(keyField, 'data-uid');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    final applyRename = find.byKey(const ValueKey('stacki2-review-apply'));
    expect(applyRename, findsOneWidget);
    await tester.ensureVisible(applyRename);
    await tester.tap(applyRename);
    await tester.pumpAndSettle();
    var stored = container.read(documentNodesProvider).single;
    expect(
      stored.payload.effectiveStackiStyle.settingsAttributes.attributes[0].key,
      'data-uid',
    );

    // Rebuild from committed state, then try a duplicate key: refused.
    await tester.pumpWidget(_app(container, stored));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings').last);
    await tester.pumpAndSettle();
    final dupField = find.byKey(const ValueKey('stacki-attr-key-1'));
    await tester.ensureVisible(dupField);
    await tester.pumpAndSettle();
    await tester.enterText(dupField, 'data-uid');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    expect(find.textContaining('already exists'), findsOneWidget);
    stored = container.read(documentNodesProvider).single;
    expect(
      stored.payload.effectiveStackiStyle.settingsAttributes.attributes[1].key,
      'data-role',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('readOnly menonaktifkan edit style', (tester) async {
    final node = _frameNode();
    final container = _container(node);
    await tester.pumpWidget(
      testApp(
        UncontrolledProviderScope(
          container: container,
          child: StackiStylePanel2(selectedNode: node, readOnly: true),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('stacki2-review-panel')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('typography bridge: Size menulis payload native + store', (
    tester,
  ) async {
    final node = _textNode();
    final container = _container(node);
    await tester.pumpWidget(_app(container, node));
    await tester.pumpAndSettle();

    final sizeField = find.byKey(const ValueKey('stacki-font-size'));
    expect(sizeField, findsOneWidget);
    await tester.ensureVisible(sizeField);
    await tester.enterText(sizeField, '24');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('stacki2-review-panel')), findsOneWidget);

    final applyButton = find.byKey(const ValueKey('stacki2-review-apply'));
    await tester.ensureVisible(applyButton);
    await tester.pumpAndSettle();
    await tester.tap(applyButton);
    await tester.pumpAndSettle();

    final stored = container.read(documentNodesProvider).single;
    expect(stored.payload, isA<TextPayload>());
    expect((stored.payload as TextPayload).fontSize, 24);
    expect(stored.payload.effectiveStackiStyle.fontSizeCss, 24);
    expect(container.read(historyProvider).undoStack, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Custom position + custom font weight menulis store', (
    tester,
  ) async {
    final node = _textNode();
    final container = _container(node);
    await tester.pumpWidget(_app(container, node));
    await tester.pumpAndSettle();

    final positionCustom = find.byKey(const ValueKey('stacki-position-custom'));
    expect(positionCustom, findsOneWidget);
    await tester.ensureVisible(positionCustom);
    await tester.pumpAndSettle();
    await tester.enterText(positionCustom, 'sticky');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('stacki2-review-panel')), findsOneWidget);

    var applyButton = find.byKey(const ValueKey('stacki2-review-apply'));
    await tester.ensureVisible(applyButton);
    await tester.pumpAndSettle();
    await tester.tap(applyButton);
    await tester.pumpAndSettle();
    var stored = container.read(documentNodesProvider).single;
    expect(stored.payload.effectiveStackiStyle.positionCustomCss, 'sticky');

    final weightCustom = find.byKey(
      const ValueKey('stacki-font-weight-custom'),
    );
    expect(weightCustom, findsOneWidget);
    await tester.ensureVisible(weightCustom);
    await tester.pumpAndSettle();
    await tester.enterText(weightCustom, '650');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('stacki2-review-panel')), findsOneWidget);

    applyButton = find.byKey(const ValueKey('stacki2-review-apply'));
    await tester.ensureVisible(applyButton);
    await tester.pumpAndSettle();
    await tester.tap(applyButton);
    await tester.pumpAndSettle();
    stored = container.read(documentNodesProvider).single;
    expect(stored.payload.effectiveStackiStyle.fontWeightCustomCss, '650');
    expect(tester.takeException(), isNull);
  });

  testWidgets('Clip editor: Polygon mode + vertex + Add filter', (
    tester,
  ) async {
    final node = _textNode();
    final container = _container(node);
    await tester.pumpWidget(_app(container, node));
    await tester.pumpAndSettle();

    final clipSelect = find.byKey(const ValueKey('stacki-clip-select'));
    await tester.ensureVisible(clipSelect);
    await tester.pumpAndSettle();
    await tester.tap(clipSelect);
    await tester.pumpAndSettle();
    final polygonItem = find.text('Polygon').last;
    await tester.ensureVisible(polygonItem);
    await tester.pumpAndSettle();
    await tester.tap(polygonItem);
    await tester.pumpAndSettle();
    // Review-before-write: Apply the clip-mode plan, then the panel
    // rebuilds (as the editor surface does) showing vertex tools.
    final applyClip = find.byKey(const ValueKey('stacki2-review-apply'));
    expect(applyClip, findsOneWidget);
    await tester.ensureVisible(applyClip);
    await tester.pumpAndSettle();
    await tester.tap(applyClip);
    await tester.pumpAndSettle();
    final appliedText = container.read(documentNodesProvider).single;
    expect(
      appliedText.payload.effectiveStackiStyle.clipMode,
      StackiClipMode.polygon,
    );
    await tester.pumpWidget(_app(container, appliedText));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('stacki-clip-add-vertex')),
      findsOneWidget,
    );

    final addFilter = find.byKey(const ValueKey('stacki-add-filter-Filter'));
    await tester.ensureVisible(addFilter);
    await tester.pumpAndSettle();
    await tester.tap(addFilter);
    await tester.pumpAndSettle();
    final applyFilter = find.byKey(const ValueKey('stacki2-review-apply'));
    await tester.ensureVisible(applyFilter);
    await tester.pumpAndSettle();
    await tester.tap(applyFilter);
    await tester.pumpAndSettle();
    final appliedFilter = container.read(documentNodesProvider).single;
    await tester.pumpWidget(_app(container, appliedFilter));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('stacki-filter-row-Filter-0')),
      findsOneWidget,
    );
    expect(
      appliedFilter.payload.effectiveStackiStyle.filterFunctions,
      hasLength(1),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Configure grid: Custom tracks + area painting', (tester) async {
    final frame = _frameNode().copyWith(
      payload: FramePayload(
        name: 'Hero',
        stackiStyle: const StackiStyle(display: StackiDisplay.grid),
      ),
    );
    final container = _container(frame);
    await tester.pumpWidget(_app(container, frame));
    await tester.pumpAndSettle();

    // Grid settings disclosure is collapsed by default; expand it.
    final gridDisclosure = find.text('Grid settings').first;
    await tester.ensureVisible(gridDisclosure);
    await tester.pumpAndSettle();
    await tester.tap(gridDisclosure);
    await tester.pumpAndSettle();

    final configure = find.byKey(const ValueKey('stacki-configure-grid'));
    await tester.ensureVisible(configure);
    await tester.pumpAndSettle();
    await tester.tap(configure);
    await tester.pumpAndSettle();

    expect(find.text('Grid settings'), findsWidgets);
    expect(find.byKey(const ValueKey('stacki-add-area')), findsOneWidget);
    expect(find.byKey(const ValueKey('stacki-area-cell-0-0')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('stacki-area-cell-0-0')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Close').last);
    await tester.pumpAndSettle();

    // Review-before-write: Apply persists the painted area cells.
    final applyAreas = find.byKey(const ValueKey('stacki2-review-apply'));
    expect(applyAreas, findsOneWidget);
    await tester.ensureVisible(applyAreas);
    await tester.pumpAndSettle();
    await tester.tap(applyAreas);
    await tester.pumpAndSettle();
    final storedFrame = container.read(documentNodesProvider).single;
    expect(
      storedFrame.payload.effectiveStackiStyle.gridAreaCells.where(
        (c) => !c.isEmpty,
      ),
      isNotEmpty,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('structured effect editors: add transform/shadow lalu Apply', (
    tester,
  ) async {
    final node = _textNode();
    final container = _container(node);
    await tester.pumpWidget(_app(container, node));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Effects').first,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    final addTransform = find.byKey(const ValueKey('stacki-add-transform'));
    await tester.scrollUntilVisible(
      addTransform,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(addTransform);
    await tester.pumpAndSettle();

    // Review-before-write: the tap stages a pending plan only. Apply
    // commits the default CSS text, then the structured fields render
    // and Scale X can be edited in a second plan.
    expect(find.byKey(const ValueKey('stacki2-review-panel')), findsOneWidget);
    var applyNow = find.byKey(const ValueKey('stacki2-review-apply'));
    await tester.scrollUntilVisible(
      applyNow,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(applyNow);
    await tester.pumpAndSettle();

    var storedNow = container.read(documentNodesProvider).single;
    expect(
      storedNow.payload.effectiveStackiStyle.transformCss,
      'translate3d(0rem, 0rem, 0rem)',
    );
    await tester.pumpWidget(_app(container, storedNow));
    await tester.pumpAndSettle();

    final scaleX = find.byKey(const ValueKey('stacki-transform-sx'));
    expect(scaleX, findsOneWidget);
    await tester.scrollUntilVisible(
      scaleX,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.enterText(scaleX, '2');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('stacki2-review-apply')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('stacki2-review-apply')));
    await tester.pumpAndSettle();
    storedNow = container.read(documentNodesProvider).single;
    await tester.pumpWidget(_app(container, storedNow));
    await tester.pumpAndSettle();

    final addShadow = find.byKey(const ValueKey('stacki-add-box-shadow'));
    expect(addShadow, findsOneWidget);
    await tester.scrollUntilVisible(
      addShadow,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(addShadow);
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('stacki2-review-panel')), findsOneWidget);
    applyNow = find.byKey(const ValueKey('stacki2-review-apply'));
    await tester.scrollUntilVisible(
      applyNow,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(applyNow);
    await tester.pumpAndSettle();

    final stored = container.read(documentNodesProvider).single;
    expect(stored.payload.effectiveStackiStyle.transformCss, 'scale(2, 1)');
    expect(
      stored.payload.effectiveStackiStyle.boxShadowCss,
      '0px 2px 5px 0px rgba(0, 0, 0, 0.2)',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('transition editor: add lalu edit duration', (tester) async {
    final node = _textNode();
    final container = _container(node);
    await tester.pumpWidget(_app(container, node));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Effects').first,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    final applyButton = find.byKey(const ValueKey('stacki2-review-apply'));
    expect(applyButton, findsNothing);

    final addTransition = find.byKey(const ValueKey('stacki-add-transition'));
    expect(addTransition, findsOneWidget);
    await tester.scrollUntilVisible(
      addTransition,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(addTransition);
    await tester.pumpAndSettle();

    // Review-before-write: tap "Add" only stages a pending plan; the
    // store still reads null and the structured fields stay hidden
    // until Apply commits the CSS text.
    expect(
      container
          .read(documentNodesProvider)
          .single
          .payload
          .effectiveStackiStyle
          .transitionCss,
      isNull,
      reason: 'review-before-write: belum Apply, store belum berubah',
    );
    expect(
      find.byKey(const ValueKey('stacki-transition-duration')),
      findsNothing,
    );
    expect(find.byKey(const ValueKey('stacki2-review-panel')), findsOneWidget);

    await tester.scrollUntilVisible(
      applyButton,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(applyButton);
    await tester.pumpAndSettle();

    // After one Apply the CSS text is committed and the structured
    // editor renders its fields.
    var stored = container.read(documentNodesProvider).single;
    expect(
      stored.payload.effectiveStackiStyle.transitionCss,
      'opacity 200ms ease',
    );
    await tester.pumpWidget(_app(container, stored));
    await tester.pumpAndSettle();

    final duration = find.byKey(const ValueKey('stacki-transition-duration'));
    expect(duration, findsOneWidget);
    await tester.scrollUntilVisible(
      duration,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.enterText(duration, '350');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    final applyDuration = find.byKey(const ValueKey('stacki2-review-apply'));
    expect(applyDuration, findsOneWidget);
    await tester.scrollUntilVisible(
      applyDuration,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(applyDuration);
    await tester.pumpAndSettle();

    stored = container.read(documentNodesProvider).single;
    expect(
      stored.payload.effectiveStackiStyle.transitionCss,
      'opacity 350ms ease',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('CSS Code editable: apply parsed declarations', (tester) async {
    final node = _textNode();
    final container = _container(node);
    await tester.pumpWidget(_app(container, node));
    await tester.pumpAndSettle();

    // Expand the CSS Code disclosure.
    final cssHeader = find.byKey(const ValueKey('stacki-disclosure-CSS Code'));
    await tester.ensureVisible(cssHeader);
    await tester.pumpAndSettle();
    await tester.tap(cssHeader);
    await tester.pumpAndSettle();

    final field = find.byKey(const ValueKey('stacki-css-code-field'));
    expect(field, findsOneWidget);

    // Malformed text refuses inline and never stages a plan.
    await tester.enterText(field, 'margin-top 12px');
    await tester.pumpAndSettle();
    final applyCss = find.byKey(const ValueKey('stacki-css-apply'));
    await tester.ensureVisible(applyCss);
    await tester.pumpAndSettle();
    await tester.tap(applyCss);
    await tester.pumpAndSettle();
    expect(find.textContaining('Missing colon'), findsOneWidget);
    expect(find.byKey(const ValueKey('stacki2-review-panel')), findsNothing);

    // Valid text parses into typed fields and stages a review plan.
    await tester.enterText(
      field,
      'display: flex; margin-top: 9px; opacity: 0.5; acme-unknown: 3px;',
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(applyCss);
    await tester.tap(applyCss);
    await tester.pumpAndSettle();
    expect(find.textContaining('Unknown properties'), findsOneWidget);
    final applyButton = find.byKey(const ValueKey('stacki2-review-apply'));
    expect(applyButton, findsOneWidget);
    await tester.ensureVisible(applyButton);
    await tester.tap(applyButton);
    await tester.pumpAndSettle();

    final stored = container.read(documentNodesProvider).single;
    expect(stored.payload.effectiveStackiStyle.marginTop, 9);
    expect(stored.payload.effectiveStackiStyle.opacity, 0.5);
    expect(stored.payload.effectiveStackiStyle.display, StackiDisplay.flex);
    expect(
      stored.payload.effectiveStackiStyle.customProperties.single.name,
      'acme-unknown',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('background layer editor: add gradient + image URL', (
    tester,
  ) async {
    final node = _textNode();
    final container = _container(node);
    await tester.pumpWidget(_app(container, node));
    await tester.pumpAndSettle();

    final addLinear = find.byKey(
      const ValueKey('stacki-add-bg-gradient-linear'),
    );
    await tester.ensureVisible(addLinear);
    await tester.pumpAndSettle();
    await tester.tap(addLinear);
    await tester.pumpAndSettle();

    // Each Add tap stages its own review plan from the *committed*
    // store (review-before-write), so apply after every tap before
    // adding the next layer — the second tap would otherwise build
    // its plan from the uncommitted first layer and lose it.
    Future<void> applyPending() async {
      final apply = find.byKey(const ValueKey('stacki2-review-apply'));
      expect(apply, findsOneWidget);
      await tester.ensureVisible(apply);
      await tester.pumpAndSettle();
      await tester.tap(apply);
      await tester.pumpAndSettle();
      final applied = container.read(documentNodesProvider).single;
      await tester.pumpWidget(_app(container, applied));
      await tester.pumpAndSettle();
    }

    await applyPending();

    final addImage = find.byKey(const ValueKey('stacki-add-bg-layer'));
    await tester.ensureVisible(addImage);
    await tester.pumpAndSettle();
    await tester.tap(addImage);
    await tester.pumpAndSettle();

    await applyPending();

    // Committed layers render their per-kind editors.
    final committed = container.read(documentNodesProvider).single;
    expect(
      committed.payload.effectiveStackiStyle.backgroundLayers,
      hasLength(2),
    );
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('stacki-bg-layer-0-css')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('stacki-bg-layer-0-css')), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('stacki-bg-layer-1-url')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('stacki-bg-layer-1-url')), findsOneWidget);

    // Edit the linear gradient cssText, then commit via Apply.
    final cssField = find.byKey(const ValueKey('stacki-bg-layer-0-css'));
    await tester.pumpAndSettle();
    await tester.enterText(
      cssField,
      'linear-gradient(180deg, #ffffff, #000000)',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    // Focus lost (done): the layer change is staged for review.
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();

    final applyButton = find.byKey(const ValueKey('stacki2-review-apply'));
    expect(applyButton, findsOneWidget);
    await tester.ensureVisible(applyButton);
    await tester.tap(applyButton);
    await tester.pumpAndSettle();

    final stored = container.read(documentNodesProvider).single;
    final layers = stored.payload.effectiveStackiStyle.backgroundLayers;
    expect(layers, hasLength(2));
    expect(layers[0].kind, 'gradient-linear');
    expect(layers[0].cssText, contains('linear-gradient'));
    expect(layers[1].kind, 'image');
    expect(tester.takeException(), isNull);
  });

  test('style store pada FramePayload round-trip via node JSON', () {
    final node = _frameNode().copyWith(
      payload: FramePayload(
        name: 'Hero',
        stackiStyle: const StackiStyle(
          display: StackiDisplay.grid,
          gridColumns: 3,
          gridGap: 8,
        ),
      ),
    );
    final restored = CanvasNode.fromJson(node.toPersistenceJson());
    expect(restored.payload.effectiveStackiStyle.display, StackiDisplay.grid);
    expect(restored.payload.effectiveStackiStyle.gridColumns, 3);
    expect(restored.payload.effectiveStackiStyle.gridGap, 8);
  });
}
