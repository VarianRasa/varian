import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/design_tokens.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/prototype_interaction.dart';
import 'package:varian/domain/models/stacki_style.dart';
import 'package:varian/features/canvas/presentation/widgets/stacki_style_panel2.dart';
import 'package:varian/features/canvas/state/design_token_provider.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/stacki_preview_provider.dart';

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
  testWidgets('reuse class copies responsive styles without copying identity', (
    tester,
  ) async {
    final node = _textNode();
    final source = node.copyWith(
      id: 'source',
      payload: TextPayload(
        text: 'Original',
        stackiStyle: const StackiStyle(
          selectorCss: '.hero',
          marginTop: 20,
          selectorPinned: true,
          settingsAttributes: StackiSettingsAttributes(htmlId: 'original'),
          contextOverrides: {'medium': StackiStyle(marginTop: 10)},
        ),
      ),
    );
    final container = _container(node);
    container.read(documentNodesProvider.notifier).setNodes([node, source]);
    await tester.pumpWidget(_app(container, node));
    await tester.pumpAndSettle();
    final reuse = find.byKey(const ValueKey('stacki-reuse-class'));
    await tester.ensureVisible(reuse);
    await tester.pumpAndSettle();
    await tester.tap(reuse);
    await tester.pumpAndSettle();
    await tester.tap(find.text('.hero').last);
    await tester.pumpAndSettle();
    final apply = find.byKey(const ValueKey('stacki2-review-apply'));
    await tester.ensureVisible(apply);
    await tester.pumpAndSettle();
    await tester.tap(apply);
    await tester.pumpAndSettle();
    final actual = container
        .read(documentNodesProvider)
        .first
        .payload
        .effectiveStackiStyle;
    expect(actual.selectorCss, '.hero');
    expect(actual.marginTop, 20);
    expect(actual.effectiveAt(width: 820).marginTop, 10);
    expect(actual.selectorPinned, isFalse);
    expect(actual.settingsAttributes.htmlId, isNot('original'));
  });

  testWidgets('shared class edits honor the breakpoint and undo together', (
    tester,
  ) async {
    final node = _textNode().copyWith(
      payload: TextPayload(
        text: 'One',
        stackiStyle: const StackiStyle(
          selectorCss: '.card',
          contextOverrides: {'medium': StackiStyle(widthCss: '90px')},
        ),
      ),
    );
    final peer = node.copyWith(
      id: 'peer',
      payload: TextPayload(
        text: 'Two',
        stackiStyle: const StackiStyle(
          selectorCss: '.card',
          heightCss: '45px',
          contextOverrides: {'tiny': StackiStyle(paddingTop: 8)},
        ),
      ),
    );
    final unrelated = node.copyWith(
      id: 'third',
      payload: TextPayload(
        text: 'Three',
        stackiStyle: const StackiStyle(selectorCss: '.card.featured'),
      ),
    );
    final container = _container(node);
    container.read(documentNodesProvider.notifier).setNodes([
      node,
      peer,
      unrelated,
    ]);
    container.read(stackiContextWidthProvider.notifier).state = 375;
    await tester.pumpWidget(_app(container, node));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('stacki-reuse-class')), findsOneWidget);
    final margin = find.byKey(const ValueKey('stacki-margin-top'));
    await tester.ensureVisible(margin);
    await tester.pumpAndSettle();
    await tester.enterText(margin, '12');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    final apply = find.byKey(const ValueKey('stacki2-review-apply'));
    await tester.ensureVisible(apply);
    await tester.pumpAndSettle();
    await tester.tap(apply);
    await tester.pumpAndSettle();
    StackiStyle current(int i) =>
        container.read(documentNodesProvider)[i].payload.effectiveStackiStyle;
    expect(current(0).contextOverrides['tiny']!.widthCss, isNull);
    expect(current(0).effectiveAt(width: 375).widthCss, '90px');
    expect(current(0).effectiveAt(width: 375).marginTop, 12);
    expect(current(1).effectiveAt(width: 375).marginTop, 12);
    expect(current(1).effectiveAt(width: 375).paddingTop, 8);
    expect(current(1).heightCss, '45px');
    expect(current(1).marginTop, 0);
    expect(current(2).effectiveAt(width: 375).marginTop, 0);
    container.read(documentNodesProvider.notifier).undo();
    expect(current(0).effectiveAt(width: 375).marginTop, 0);
    expect(current(1).effectiveAt(width: 375).marginTop, 0);
  });

  testWidgets('Style follows custom widths and can pin a breakpoint', (
    tester,
  ) async {
    final node = _frameNode();
    final container = _container(node);
    final width = container.read(stackiContextWidthProvider.notifier);
    width.state = 400;
    await tester.pumpWidget(_app(container, node));
    await tester.pumpAndSettle();
    StackiBreakpointContext? selected() => tester
        .widget<UiSelect<StackiBreakpointContext>>(
          find.byKey(const ValueKey('stacki-context-breakpoint')),
        )
        .value;
    expect(selected(), StackiBreakpointContext.tiny);
    width.state = 680;
    await tester.pumpAndSettle();
    expect(selected(), StackiBreakpointContext.small);
    await tester.tap(find.byKey(const ValueKey('stacki-context-follow')));
    await tester.pumpAndSettle();
    width.state = 1920;
    await tester.pumpAndSettle();
    expect(selected(), StackiBreakpointContext.small);
  });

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
    await tester.pumpAndSettle();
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

  testWidgets('spacing rings + margin link mirrors sides into one plan', (
    tester,
  ) async {
    final node = _textNode();
    final container = _container(node);
    await tester.pumpWidget(_app(container, node));
    await tester.pumpAndSettle();

    // Visual nested rings render (batch 6, W1).
    expect(find.byKey(const ValueKey('stacki-spacing-rings')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('stacki-spacing-margin-link')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('stacki-spacing-padding-link')),
      findsOneWidget,
    );

    // Link margins, then edit top: all four sides mirror in one plan.
    await tester.ensureVisible(
      find.byKey(const ValueKey('stacki-spacing-margin-link')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('stacki-spacing-margin-link')));
    await tester.pumpAndSettle();

    final marginTop = find.byKey(const ValueKey('stacki-margin-top'));
    await tester.ensureVisible(marginTop);
    await tester.pumpAndSettle();
    await tester.enterText(marginTop, '16');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    final applyButton = find.byKey(const ValueKey('stacki2-review-apply'));
    expect(applyButton, findsOneWidget, reason: 'review plan must open');
    await tester.ensureVisible(applyButton);
    await tester.pumpAndSettle();
    await tester.tap(applyButton);
    await tester.pumpAndSettle();

    final stored = container.read(documentNodesProvider).single;
    final style = stored.payload.effectiveStackiStyle;
    expect(style.marginTop, 16);
    expect(style.marginRight, 16);
    expect(style.marginBottom, 16);
    expect(style.marginLeft, 16);
    expect(style.paddingTop, 0);
    expect(container.read(historyProvider).undoStack, hasLength(1));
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
    expect(container.read(stackiPanelTabProvider), 1);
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

  testWidgets('Position pictograms + object focus presets (batch 9)', (
    tester,
  ) async {
    final node = _textNode();
    final container = _container(node);
    await tester.pumpWidget(_app(container, node));
    await tester.pumpAndSettle();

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

    // Position mode glyph (absolute) via miniKey.
    final absolute = find.byKey(const ValueKey('stacki-position-absolute'));
    await tester.ensureVisible(absolute);
    await tester.pumpAndSettle();
    await tester.tap(absolute);
    await tester.pumpAndSettle();
    await applyPending();
    var style = container
        .read(documentNodesProvider)
        .single
        .payload
        .effectiveStackiStyle;
    expect(style.position, StackiPositionMode.absolute);

    // Object focus preset (bottom-right keyword form).
    final focus = find.byKey(
      const ValueKey('stacki-object-focus-bottom-right'),
    );
    await tester.ensureVisible(focus);
    await tester.pumpAndSettle();
    await tester.tap(focus);
    await tester.pumpAndSettle();
    await applyPending();
    style = container
        .read(documentNodesProvider)
        .single
        .payload
        .effectiveStackiStyle;
    expect(style.objectPositionCss, 'right bottom');
    expect(tester.takeException(), isNull);
  });

  testWidgets('Typography pictograms: align + decor (batch 9)', (tester) async {
    final node = _textNode();
    final container = _container(node);
    await tester.pumpWidget(_app(container, node));
    await tester.pumpAndSettle();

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

    final center = find.byKey(const ValueKey('stacki-text-align-center'));
    await tester.ensureVisible(center);
    await tester.pumpAndSettle();
    await tester.tap(center);
    await tester.pumpAndSettle();
    await applyPending();
    var style = container
        .read(documentNodesProvider)
        .single
        .payload
        .effectiveStackiStyle;
    expect(style.textAlign, StackiTextAlignMode.center);

    final underline = find.byKey(
      const ValueKey('stacki-text-decoration-underline'),
    );
    await tester.ensureVisible(underline);
    await tester.pumpAndSettle();
    await tester.tap(underline);
    await tester.pumpAndSettle();
    await applyPending();
    style = container
        .read(documentNodesProvider)
        .single
        .payload
        .effectiveStackiStyle;
    expect(style.textDecoration, StackiTextDecorationMode.underline);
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
    // store still reads null while the panel immediately previews the
    // staged transition fields before Apply commits.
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
      findsOneWidget,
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

  testWidgets('background layer: hide eye-toggle + move up/down (batch 9)', (
    tester,
  ) async {
    final node = _textNode().copyWith(
      payload: TextPayload(
        text: 'Halo Stacki',
        stackiStyle: const StackiStyle(
          backgroundLayers: [
            StackiBackgroundLayer(
              kind: 'gradient-linear',
              cssText: 'linear-gradient(180deg, #111111, #222222)',
            ),
            StackiBackgroundLayer(
              kind: 'gradient-radial',
              cssText: 'radial-gradient(#333333, #444444)',
            ),
          ],
        ),
      ),
    );
    final container = _container(node);
    await tester.pumpWidget(_app(container, node));
    await tester.pumpAndSettle();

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

    // Eye-toggle hides layer 0 (data kept, visible=false).
    final eye = find.byKey(const ValueKey('stacki-bg-layer-0-toggle-visible'));
    await tester.ensureVisible(eye);
    await tester.pumpAndSettle();
    await tester.tap(eye);
    await tester.pumpAndSettle();
    await applyPending();
    var layers = container
        .read(documentNodesProvider)
        .single
        .payload
        .effectiveStackiStyle
        .backgroundLayers;
    expect(layers, hasLength(2));
    expect(layers[0].visible, isFalse);
    expect(layers[1].visible, isTrue);

    // Move-down on layer 0 swaps it after layer 1.
    final down = find.byKey(const ValueKey('stacki-bg-layer-0-move-down'));
    await tester.ensureVisible(down);
    await tester.pumpAndSettle();
    await tester.tap(down);
    await tester.pumpAndSettle();
    await applyPending();
    layers = container
        .read(documentNodesProvider)
        .single
        .payload
        .effectiveStackiStyle
        .backgroundLayers;
    expect(layers, hasLength(2));
    expect(layers[0].kind, 'gradient-radial');
    expect(layers[1].kind, 'gradient-linear');
    expect(layers[1].visible, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'background layer drag-reorder moves layer (batch 9 completion)',
    (tester) async {
      final node = _textNode().copyWith(
        payload: TextPayload(
          text: 'Halo Stacki',
          stackiStyle: const StackiStyle(
            backgroundLayers: [
              StackiBackgroundLayer(
                kind: 'gradient-linear',
                cssText: 'linear-gradient(180deg, #111111, #222222)',
              ),
              StackiBackgroundLayer(
                kind: 'gradient-radial',
                cssText: 'radial-gradient(#333333, #444444)',
              ),
              StackiBackgroundLayer(kind: 'color', cssText: '#555555'),
            ],
          ),
        ),
      );
      final container = _container(node);
      await tester.pumpWidget(_app(container, node));
      await tester.pumpAndSettle();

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

      final handle0 = find.byKey(
        const ValueKey('stacki-bg-layer-0-drag-handle'),
      );
      await tester.ensureVisible(handle0);
      await tester.pumpAndSettle();
      expect(handle0, findsOneWidget);

      final target2 = find.byKey(const ValueKey('stacki-bg-layer-2-drop'));
      await tester.ensureVisible(target2);
      await tester.pumpAndSettle();

      // The handle may sit off-screen after scrolling to the target;
      // bring it back into the viewport before grabbing.
      await tester.ensureVisible(handle0);
      await tester.pumpAndSettle();

      // Short drag: down, tiny move (starts the draggable), then
      // move onto layer 2 and drop.
      final gesture = await tester.startGesture(tester.getCenter(handle0));
      await tester.pump(const Duration(milliseconds: 100));
      await gesture.moveBy(const Offset(24, 8));
      await tester.pump(const Duration(milliseconds: 100));
      final toPoint = tester.getCenter(target2) + const Offset(0, -40);
      await gesture.moveTo(toPoint);
      await tester.pump(const Duration(milliseconds: 300));
      await gesture.up();
      await tester.pumpAndSettle();

      await applyPending();
      final layers = container
          .read(documentNodesProvider)
          .single
          .payload
          .effectiveStackiStyle
          .backgroundLayers;
      expect(layers, hasLength(3));
      expect(layers[2].kind, 'gradient-linear');
      expect(layers[0].kind, 'gradient-radial');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('selector chips + hide filters (batch 9)', (tester) async {
    final node = _textNode().copyWith(
      payload: TextPayload(
        text: 'Halo Stacki',
        stackiStyle: const StackiStyle(
          selectorCss: '.hero-card',
          selectorActive: true,
          contextOverrides: {
            'small': StackiStyle(
              selectorCss: '.hero-card--small',
              selectorActive: true,
              opacity: 0.5,
            ),
          },
        ),
      ),
    );
    final container = _container(node);
    await tester.pumpWidget(_app(container, node));
    await tester.pumpAndSettle();

    // Chips render the active selector; counts annotate the filters.
    expect(find.byKey(const ValueKey('stacki-selector-chips')), findsWidgets);
    expect(find.text('.hero-card'), findsWidgets);
    expect(find.text('Hide global selectors (1)'), findsWidgets);
    expect(find.text('Hide inherited styles (1)'), findsWidgets);

    // Hide-globals collapses the chips row.
    final hideGlobals = find.byKey(
      const ValueKey('stacki-hide-global-selectors'),
    );
    await tester.ensureVisible(hideGlobals);
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: hideGlobals, matching: find.byType(UiSwitch)),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('stacki-selector-chips')), findsNothing);

    // Reset the filter, then delete the chip: selector clears.
    await tester.ensureVisible(hideGlobals);
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: hideGlobals, matching: find.byType(UiSwitch)),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('stacki-selector-chips')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    final chipsWrap = find.byKey(const ValueKey('stacki-selector-chips'));
    expect(chipsWrap, findsWidgets);
    final chipText = find.descendant(
      of: chipsWrap.first,
      matching: find.text('.hero-card'),
    );
    expect(chipText, findsOneWidget);
    await tester.ensureVisible(chipText);
    await tester.pumpAndSettle();
    final deleteIcon = find.descendant(
      of: chipsWrap.first,
      matching: find.byIcon(LucideIcons.x),
    );
    expect(deleteIcon, findsOneWidget);
    await tester.tap(deleteIcon);
    await tester.pumpAndSettle();

    final apply = find.byKey(const ValueKey('stacki2-review-apply'));
    expect(apply, findsOneWidget);
    await tester.ensureVisible(apply);
    await tester.pumpAndSettle();
    await tester.tap(apply);
    await tester.pumpAndSettle();

    final stored = container.read(documentNodesProvider).single;
    final style = stored.payload.effectiveStackiStyle;
    expect(style.selectorCss, isNull);
    expect(style.selectorActive, isFalse);
    // Context overrides survive the chip deletion.
    expect(style.contextOverrides, contains('small'));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'selector pin survives hide-globals + embed persists (batch 9 completion)',
    (tester) async {
      final node = _textNode().copyWith(
        payload: TextPayload(
          text: 'Halo Stacki',
          stackiStyle: const StackiStyle(
            selectorCss: '.hero-card',
            selectorActive: true,
            selectorPinned: true,
          ),
        ),
      );
      final container = _container(node);
      await tester.pumpWidget(_app(container, node));
      await tester.pumpAndSettle();

      // Save-status dot renders clean (no pending plan yet).
      expect(
        find.byKey(const ValueKey('stacki-selector-save-status')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('stacki-selector-pin')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('stacki-selector-embed')),
        findsOneWidget,
      );

      // Hide-globals ON: pinned selector chip STAYS visible.
      final hideGlobals = find.byKey(
        const ValueKey('stacki-hide-global-selectors'),
      );
      await tester.ensureVisible(hideGlobals);
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(of: hideGlobals, matching: find.byType(UiSwitch)),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('stacki-selector-chips')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('stacki-selector-chips')), findsWidgets);

      // Unpin -> committed style flips after Apply; THEN the chip
      // collapses under hide-globals (review-before-write: the tap
      // only stages the plan, the panel still renders the committed
      // pinned style until Apply).
      final pin = find.byKey(const ValueKey('stacki-selector-pin'));
      await tester.ensureVisible(pin);
      await tester.pumpAndSettle();
      await tester.tap(pin);
      await tester.pumpAndSettle();
      final applyPin = find.byKey(const ValueKey('stacki2-review-apply'));
      expect(applyPin, findsOneWidget);
      await tester.ensureVisible(applyPin);
      await tester.pumpAndSettle();
      await tester.tap(applyPin);
      await tester.pumpAndSettle();
      final afterUnpin = container.read(documentNodesProvider).single;
      await tester.pumpWidget(_app(container, afterUnpin));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('stacki-selector-chips')), findsNothing);

      // Embed text round-trips through Apply.
      final embed = find.byKey(const ValueKey('stacki-selector-embed'));
      await tester.ensureVisible(embed);
      await tester.pumpAndSettle();
      await tester.enterText(embed, 'a.css');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();

      final apply = find.byKey(const ValueKey('stacki2-review-apply'));
      expect(apply, findsOneWidget);
      await tester.ensureVisible(apply);
      await tester.pumpAndSettle();
      await tester.tap(apply);
      await tester.pumpAndSettle();

      final style = container
          .read(documentNodesProvider)
          .single
          .payload
          .effectiveStackiStyle;
      expect(style.selectorPinned, isFalse);
      expect(style.embedCss, contains('a.css'));
      expect(style.selectorCss, '.hero-card');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'provenance dot opens contributors popover (batch 9 completion)',
    (tester) async {
      final node = _textNode().copyWith(
        payload: TextPayload(
          text: 'Halo Stacki',
          stackiStyle: const StackiStyle(
            widthCss: '120px',
            contextOverrides: {'large': StackiStyle(widthCss: '240px')},
          ),
        ),
      );
      final container = _container(node);
      container.read(stackiContextWidthProvider.notifier).state = 1280;
      await tester.pumpWidget(_app(container, node));
      await tester.pumpAndSettle();

      final dot = find.byKey(const ValueKey('stacki-provenance-widthCss'));
      await tester.ensureVisible(dot);
      await tester.pumpAndSettle();
      expect(dot, findsOneWidget);
      await tester.tap(dot);
      await tester.pumpAndSettle();

      // Popover lists base + applying layer with formatted values.
      expect(find.text('widthCss'), findsWidgets);
      expect(find.text('Base'), findsWidgets);
      expect(find.text('large'), findsWidgets);
      expect(find.text('240px'), findsWidgets);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('font catalog picker + custom hatch (batch 9)', (tester) async {
    final node = _textNode();
    final container = _container(node);
    await tester.pumpWidget(_app(container, node));
    await tester.pumpAndSettle();

    final picker = find.byKey(const ValueKey('stacki-font-picker'));
    await tester.ensureVisible(picker);
    await tester.pumpAndSettle();
    expect(picker, findsOneWidget);

    // Open the menu and pick Playfair Display (Serif (Playfair)).
    await tester.tap(picker);
    await tester.pumpAndSettle();
    final serif = find.text('Serif (Playfair)');
    expect(serif, findsWidgets);
    await tester.tap(serif.last);
    await tester.pumpAndSettle();

    final apply = find.byKey(const ValueKey('stacki2-review-apply'));
    expect(apply, findsOneWidget);
    await tester.ensureVisible(apply);
    await tester.pumpAndSettle();
    await tester.tap(apply);
    await tester.pumpAndSettle();

    final stored = container.read(documentNodesProvider).single;
    expect(
      stored.payload.effectiveStackiStyle.fontFamilyCss,
      'Playfair Display',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('pictograms: Display glyphs + blend + opacity (batch 9)', (
    tester,
  ) async {
    final node = _textNode();
    final container = _container(node);
    await tester.pumpWidget(_app(container, node));
    await tester.pumpAndSettle();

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

    // Display pictograms live in the Layout section; tap the Flex
    // glyph (tooltip 'Flex') inside the row.
    final displayRow = find.byKey(const ValueKey('stacki-display-main'));
    expect(displayRow, findsOneWidget);
    await tester.ensureVisible(displayRow);
    await tester.pumpAndSettle();
    final flexGlyph = find.descendant(
      of: displayRow,
      matching: find.byIcon(LucideIcons.columns2),
    );
    expect(flexGlyph, findsOneWidget);
    await tester.tap(flexGlyph);
    await tester.pumpAndSettle();
    await applyPending();
    var style = container
        .read(documentNodesProvider)
        .single
        .payload
        .effectiveStackiStyle;
    expect(style.display, StackiDisplay.flex);

    // Blend picker: open the UiSelect and choose multiply.
    final blend = find.byKey(const ValueKey('stacki-blend'));
    await tester.ensureVisible(blend);
    await tester.pumpAndSettle();
    await tester.tap(blend);
    await tester.pumpAndSettle();
    final multiply = find.text('Multiply');
    expect(multiply, findsWidgets);
    await tester.tap(multiply.last);
    await tester.pumpAndSettle();
    await applyPending();
    style = container
        .read(documentNodesProvider)
        .single
        .payload
        .effectiveStackiStyle;
    expect(style.blendModeCss, 'multiply');

    // Opacity number row writes through the same plan path.
    final opacity = find.byKey(const ValueKey('stacki-opacity'));
    await tester.scrollUntilVisible(
      opacity,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.enterText(opacity, '0.4');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await applyPending();
    style = container
        .read(documentNodesProvider)
        .single
        .payload
        .effectiveStackiStyle;
    expect(style.opacity, closeTo(0.4, 0.001));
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

  // Batch 10 (merge plan): Settings tab mirrors the studied
  // right-panel Settings — ID field, Tag dropdown with per-tag
  // descriptions, Visible/Hidden, Advanced flags. Writes flow
  // through the same plan->Apply path; visibility goes through
  // the surface-owned toggle.
  testWidgets('Settings tab: ID/tag dropdown/visibility/advanced (batch 10)', (
    tester,
  ) async {
    final node = _frameNode();
    final container = _container(node);
    var toggledTo = <bool>[];
    await tester.pumpWidget(
      testApp(
        UncontrolledProviderScope(
          container: container,
          child: StackiStylePanel2(
            selectedNode: node,
            onToggleNodeVisible: toggledTo.add,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings').last);
    await tester.pumpAndSettle();

    // ID field with the in-page-linking hint.
    expect(find.byKey(const ValueKey('stacki-settings-id')), findsOneWidget);
    expect(find.text('For in-page linking'), findsOneWidget);
    // Tag dropdown exists (not bare free text).
    expect(find.byKey(const ValueKey('stacki-settings-tag')), findsOneWidget);
    // Visibility select + Advanced flags.
    expect(
      find.byKey(const ValueKey('stacki-settings-visibility')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('stacki-settings-keep-in-html')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('stacki-settings-allow-edit')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('stacki-settings-exclude-search')),
      findsOneWidget,
    );

    // Visibility writes go through the surface-owned toggle only.
    final visibility = find.byKey(const ValueKey('stacki-settings-visibility'));
    await tester.ensureVisible(visibility);
    await tester.tap(visibility);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hidden').last);
    await tester.pumpAndSettle();
    expect(toggledTo, [false]);

    // Advanced flag write via plan->Apply.
    final keepRow = find.byKey(const ValueKey('stacki-settings-keep-in-html'));
    await tester.ensureVisible(keepRow);
    await tester.tap(keepRow);
    await tester.pumpAndSettle();
    final apply = find.byKey(const ValueKey('stacki2-review-apply'));
    expect(apply, findsOneWidget);
    await tester.ensureVisible(apply);
    await tester.pumpAndSettle();
    await tester.tap(apply);
    await tester.pumpAndSettle();
    final stored = container.read(documentNodesProvider).single;
    expect(
      stored.payload.effectiveStackiStyle.settingsAttributes.keepInHtml,
      isTrue,
    );
    expect(tester.takeException(), isNull);
  });

  // Batch 10 model: htmlId sanitization + mutual exclusion with
  // the generic attributes list, JSON round-trip, legacy default
  // for allowEditInEditor.
  test(
    'settingsAttributes htmlId/advanced sanitize + round-trip (batch 10)',
    () {
      const base = StackiSettingsAttributes();
      expect(base.allowEditInEditor, isTrue);
      expect(base.keepInHtml, isFalse);
      expect(base.excludeFromSearch, isFalse);

      final withId = base.copyWith(
        htmlId: ' hero-main ',
        attributes: const [MapEntry('id', 'stale'), MapEntry('data-x', '1')],
      );
      expect(withId.htmlId, 'hero-main');
      expect(withId.attributes.map((e) => e.key), ['data-x']);

      final invalid = base.copyWith(htmlId: 'bad id!<script>');
      expect(invalid.htmlId, '');

      final restored = StackiSettingsAttributes.fromJson(withId.toJson());
      expect(restored.htmlId, 'hero-main');
      expect(restored.allowEditInEditor, isTrue);

      // Legacy JSON without the new keys keeps builder defaults.
      final legacy = StackiSettingsAttributes.fromJson(const {});
      expect(legacy.htmlId, '');
      expect(legacy.allowEditInEditor, isTrue);
      expect(legacy.keepInHtml, isFalse);
    },
  );

  // Batch 11 (hands-on study, webflow-pages-deep-study.md §2.2): a
  // body-tagged node's Settings tab shows ONLY Custom attributes
  // (plus our Comment row) — no ID/Tag/Visibility/Advanced, exactly
  // like the studied builder's Body Settings observed live.
  testWidgets(
    'Settings tab: body tag hides ID/tag/visibility/advanced (batch 11)',
    (tester) async {
      final node = CanvasNode(
        id: 'stacki2-body-1',
        type: NodeType.frame,
        name: 'Body',
        x: 0,
        y: 0,
        width: 1440,
        height: 816,
        payload: FramePayload(name: 'Body').withStackiStyle(
          const StackiStyle(
            settingsAttributes: StackiSettingsAttributes(tag: 'body'),
          ),
        ),
      );
      final container = _container(node);
      await tester.pumpWidget(
        testApp(
          UncontrolledProviderScope(
            container: container,
            child: StackiStylePanel2(
              selectedNode: node,
              onToggleNodeVisible: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Settings').last);
      await tester.pumpAndSettle();

      // Hidden for Body: ID, Tag, Visibility, Advanced rows.
      expect(find.byKey(const ValueKey('stacki-settings-id')), findsNothing);
      expect(find.byKey(const ValueKey('stacki-settings-tag')), findsNothing);
      expect(
        find.byKey(const ValueKey('stacki-settings-visibility')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('stacki-settings-keep-in-html')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('stacki-settings-allow-edit')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('stacki-settings-exclude-search')),
        findsNothing,
      );
      // Kept for Body: Custom attributes (add button is the telltale).
      expect(
        find.byKey(const ValueKey('stacki-add-attribute')),
        findsOneWidget,
      );
      expect(find.text('Attributes'), findsWidgets);
      expect(tester.takeException(), isNull);
    },
  );

  // Batch 11: tag descriptions are the studied builder's verbatim
  // hover-footer texts (webflow-pages-deep-study.md §5) — no trailing
  // period, exact MDN-style wording for nav/address/figure.
  testWidgets('Settings tab: verbatim tag descriptions (batch 11)', (
    tester,
  ) async {
    final node = CanvasNode(
      id: 'stacki2-header-1',
      type: NodeType.frame,
      name: 'Header',
      x: 0,
      y: 0,
      width: 1440,
      height: 96,
      payload: FramePayload(name: 'Header').withStackiStyle(
        const StackiStyle(
          settingsAttributes: StackiSettingsAttributes(tag: 'header'),
        ),
      ),
    );
    final container = _container(node);
    await tester.pumpWidget(
      testApp(
        UncontrolledProviderScope(
          container: container,
          child: StackiStylePanel2(
            selectedNode: node,
            onToggleNodeVisible: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings').last);
    await tester.pumpAndSettle();

    // Non-body tags keep the full row set.
    expect(find.byKey(const ValueKey('stacki-settings-id')), findsOneWidget);
    expect(find.byKey(const ValueKey('stacki-settings-tag')), findsOneWidget);
    // Verbatim description (no trailing period).
    expect(
      find.text('Specifies a header for a document or section'),
      findsOneWidget,
    );
    expect(
      find.text('Specifies a header for a document or section.'),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Interactions tab renders triggers and invokes onEditInteractions',
    (tester) async {
      final node = _frameNode().copyWith(
        prototypeInteractions: const [
          PrototypeInteraction(
            id: 'i-1',
            trigger: PrototypeTrigger.tap,
            action: PrototypeAction.navigate,
            targetFrameId: 'frame-2',
          ),
          PrototypeInteraction(
            id: 'i-2',
            trigger: PrototypeTrigger.hover,
            action: PrototypeAction.openUrl,
            url: '',
            enabled: false,
          ),
        ],
      );
      final container = _container(node);
      var editCalls = 0;
      await tester.pumpWidget(
        testApp(
          UncontrolledProviderScope(
            container: container,
            child: StackiStylePanel2(
              selectedNode: node,
              onEditInteractions: () => editCalls++,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Interactions'));
      await tester.pumpAndSettle();

      expect(container.read(stackiPanelTabProvider), 2);
      expect(find.text('Add interactive triggers'), findsOneWidget);
      expect(find.text('Tap / Click → Navigate'), findsOneWidget);
      expect(find.text('Hover → Open URL'), findsOneWidget);
      expect(find.text('Valid'), findsOneWidget);
      expect(find.text('Incomplete'), findsOneWidget);
      expect(find.text('Tap / Click'), findsOneWidget);
      expect(find.text('Hover'), findsOneWidget);
      expect(find.text('Press'), findsOneWidget);
      expect(find.text('Drag'), findsOneWidget);
      expect(find.text('Page load'), findsOneWidget);
      expect(find.text('Scroll into view'), findsOneWidget);
      expect(
        find.textContaining(
          'Supports tap, hover, press, drag, page load, and scroll-into-view triggers; exported to web CSS & JS motion.',
        ),
        findsOneWidget,
      );

      final triggerRow = find.byKey(
        const ValueKey('stacki-interaction-trigger-press'),
      );
      await tester.ensureVisible(triggerRow);
      await tester.tap(triggerRow);
      await tester.pumpAndSettle();
      expect(editCalls, 1);

      final editButton = find.byKey(const ValueKey('stacki-interactions-edit'));
      await tester.ensureVisible(editButton);
      await tester.tap(editButton);
      await tester.pumpAndSettle();
      expect(editCalls, 2);

      // Locked or readOnly disables editing callbacks.
      await tester.pumpWidget(
        testApp(
          UncontrolledProviderScope(
            container: container,
            child: StackiStylePanel2(
              selectedNode: node,
              readOnly: true,
              onEditInteractions: () => editCalls++,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(editButton);
      await tester.pumpAndSettle();
      expect(editCalls, 2);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Settings segmented visibility, page settings, ID connect, and tag menu descriptions',
    (tester) async {
      final node = _frameNode();
      final container = _container(node);
      container
          .read(designTokenSetProvider.notifier)
          .upsert(
            DesignToken(
              id: 'tok-id',
              name: 'sectionAnchor',
              type: DesignTokenType.string,
              value: 'hero',
              updatedAt: DateTime.utc(2026),
            ),
          );
      final toggledTo = <bool>[];
      var pageSettingsCalls = 0;
      await tester.pumpWidget(
        testApp(
          UncontrolledProviderScope(
            container: container,
            child: StackiStylePanel2(
              selectedNode: node,
              onToggleNodeVisible: toggledTo.add,
              onOpenPageSettings: () => pageSettingsCalls++,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Settings').last);
      await tester.pumpAndSettle();

      // Segmented Visible | Hidden control.
      final hiddenSeg = find.byKey(
        const ValueKey('stacki-settings-vis-hidden'),
      );
      final visibleSeg = find.byKey(
        const ValueKey('stacki-settings-vis-visible'),
      );
      expect(hiddenSeg, findsOneWidget);
      expect(visibleSeg, findsOneWidget);
      await tester.tap(hiddenSeg);
      await tester.pumpAndSettle();
      expect(toggledTo, [false]);

      // Tapping Page settings invokes callback.
      final pageSettingsBtn = find.byKey(
        const ValueKey('stacki-settings-open-page-settings'),
      );
      await tester.ensureVisible(pageSettingsBtn);
      await tester.tap(pageSettingsBtn);
      await tester.pumpAndSettle();
      expect(pageSettingsCalls, 1);

      // ID field exposes connect-to-variable button.
      final connectId = find.byKey(
        const ValueKey('stacki-connect-settingsAttributes.htmlId'),
      );
      await tester.ensureVisible(connectId);
      await tester.tap(connectId);
      await tester.pumpAndSettle();
      await tester.tap(find.text('sectionAnchor').last);
      await tester.pumpAndSettle();
      final apply = find.byKey(const ValueKey('stacki2-review-apply'));
      await tester.ensureVisible(apply);
      await tester.tap(apply);
      await tester.pumpAndSettle();
      final stored = container.read(documentNodesProvider).single;
      expect(
        stored
            .payload
            .effectiveStackiStyle
            .variableBindings['settingsAttributes.htmlId']
            ?.tokenId,
        'tok-id',
      );

      // Tag dropdown menu displays semantic tag descriptions inside options.
      final tagPicker = find.byKey(const ValueKey('stacki-settings-tag'));
      await tester.ensureVisible(tagPicker);
      await tester.tap(tagPicker);
      await tester.pumpAndSettle();
      expect(find.text('The default, non-semantic tag'), findsOneWidget);
      expect(
        find.text('Specifies a header for a document or section'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Style tab variable modes strip invokes onOpenVariables', (
    tester,
  ) async {
    final node = _textNode();
    final container = _container(node);
    container
        .read(designTokenSetProvider.notifier)
        .upsert(
          DesignToken(
            id: 'tok-1',
            name: 'brand',
            type: DesignTokenType.color,
            value: '#112233',
            updatedAt: DateTime.utc(2026),
          ),
        );
    var opened = 0;
    await tester.pumpWidget(
      testApp(
        UncontrolledProviderScope(
          container: container,
          child: StackiStylePanel2(
            selectedNode: node,
            onOpenVariables: () => opened++,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('1 variable · 1 mode'), findsOneWidget);
    final btn = find.byKey(const ValueKey('stacki-variable-modes-open'));
    await tester.ensureVisible(btn);
    await tester.tap(btn);
    await tester.pumpAndSettle();
    expect(opened, 1);

    // Disabled when onOpenVariables is null.
    await tester.pumpWidget(
      testApp(
        UncontrolledProviderScope(
          container: container,
          child: StackiStylePanel2(selectedNode: node, onOpenVariables: null),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(btn);
    await tester.pumpAndSettle();
    expect(opened, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Borders mini-diagram switches borderSide and radius slider updates borderRadius',
    (tester) async {
      final node = _textNode();
      final container = _container(node);
      await tester.pumpWidget(_app(container, node));
      await tester.pumpAndSettle();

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

      expect(
        find.byKey(const ValueKey('stacki-border-side-diagram')),
        findsOneWidget,
      );
      final topSide = find.byKey(const ValueKey('stacki-border-side-top'));
      await tester.scrollUntilVisible(
        topSide,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(topSide);
      await tester.pumpAndSettle();
      await applyPending();
      var style = container
          .read(documentNodesProvider)
          .single
          .payload
          .effectiveStackiStyle;
      expect(style.borderSide, StackiBorderSideMode.top);

      final allSide = find.byKey(const ValueKey('stacki-border-side-all'));
      await tester.ensureVisible(allSide);
      await tester.tap(allSide);
      await tester.pumpAndSettle();
      await applyPending();
      style = container
          .read(documentNodesProvider)
          .single
          .payload
          .effectiveStackiStyle;
      expect(style.borderSide, StackiBorderSideMode.all);

      final slider = find.byKey(const ValueKey('stacki-border-radius-slider'));
      await tester.ensureVisible(slider);
      await tester.pumpAndSettle();
      // Tap near center of slider (~32px).
      await tester.tap(slider);
      await tester.pumpAndSettle();
      await applyPending();
      style = container
          .read(documentNodesProvider)
          .single
          .payload
          .effectiveStackiStyle;
      expect(style.borderRadius, greaterThan(0));
      expect(style.borderRadius, lessThanOrEqualTo(64));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Progressive disclosures collapse secondary Size, Position, and Typography rows until expanded',
    (tester) async {
      final node = _textNode();
      final container = _container(node);
      await tester.pumpWidget(_app(container, node));
      await tester.pumpAndSettle();

      // Primary controls remain immediately visible.
      expect(find.byKey(const ValueKey('stacki-width')), findsOneWidget);
      expect(find.byKey(const ValueKey('stacki-overflow')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('stacki-object-focus-bottom-right')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('stacki-position-custom')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('stacki-font-weight-custom')),
        findsOneWidget,
      );

      // Secondary controls are collapsed initially.
      expect(find.byKey(const ValueKey('stacki-min-width')), findsNothing);
      expect(find.byKey(const ValueKey('stacki-float')), findsNothing);
      expect(find.byKey(const ValueKey('stacki-letter-spacing')), findsNothing);

      // Expand More size options.
      final sizeDisc = find.byKey(
        const ValueKey('stacki-disclosure-More size options'),
      );
      await tester.scrollUntilVisible(
        sizeDisc,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(sizeDisc);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('stacki-min-width')), findsOneWidget);
      expect(find.byKey(const ValueKey('stacki-overflow-x')), findsOneWidget);

      // Expand Float and clear.
      final floatDisc = find.byKey(
        const ValueKey('stacki-disclosure-Float and clear'),
      );
      await tester.scrollUntilVisible(
        floatDisc,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(floatDisc);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('stacki-float')), findsOneWidget);
      expect(find.byKey(const ValueKey('stacki-clear')), findsOneWidget);

      // Expand More type options.
      final typeDisc = find.byKey(
        const ValueKey('stacki-disclosure-More type options'),
      );
      await tester.scrollUntilVisible(
        typeDisc,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(typeDisc);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('stacki-letter-spacing')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('stacki-stroke-width')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Inspector header shows node name and tag, and Per-corner radius disclosure expands and edits',
    (tester) async {
      final node = _frameNode();
      final container = _container(node);
      await tester.pumpWidget(_app(container, node));
      await tester.pumpAndSettle();

      // Header displays node name, icon, and type/tag badge above tabs.
      expect(find.text('Hero'), findsWidgets);
      expect(find.widgetWithText(UiBadge, 'frame'), findsOneWidget);
      expect(find.byIcon(LucideIcons.frame), findsOneWidget);

      // Per-corner radius rows start collapsed until expanded.
      expect(find.byKey(const ValueKey('stacki-radius-tl')), findsNothing);
      final radiusDisc = find.byKey(
        const ValueKey('stacki-disclosure-Per-corner radius'),
      );
      await tester.scrollUntilVisible(
        radiusDisc,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(radiusDisc);
      await tester.pumpAndSettle();

      final tlField = find.byKey(const ValueKey('stacki-radius-tl'));
      expect(tlField, findsOneWidget);
      await tester.ensureVisible(tlField);
      await tester.pumpAndSettle();
      await tester.enterText(tlField, '12');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      final apply = find.byKey(const ValueKey('stacki2-review-apply'));
      expect(apply, findsOneWidget);
      await tester.ensureVisible(apply);
      await tester.pumpAndSettle();
      await tester.tap(apply);
      await tester.pumpAndSettle();

      final stored = container.read(documentNodesProvider).single;
      expect(stored.payload.effectiveStackiStyle.borderRadiusTopLeft, 12);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Pictogram buttons immediately highlight the clicked option before Apply and revert cleanly',
    (tester) async {
      final node = _frameNode();
      final container = _container(node);
      await tester.pumpWidget(_app(container, node));
      await tester.pumpAndSettle();

      bool isSelectedByTooltip(String tooltip) {
        final tooltipFinder = find.byTooltip(tooltip);
        expect(tooltipFinder, findsOneWidget);
        final semantics = tester.widget<Semantics>(
          find
              .ancestor(of: tooltipFinder, matching: find.byType(Semantics))
              .first,
        );
        return semantics.properties.selected == true;
      }

      // Scroll to Flex/Grid Child Sizing pictogram row.
      final growFinder = find.byTooltip('Grow if possible');
      await tester.scrollUntilVisible(
        growFinder,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      expect(isSelectedByTooltip('Shrink if needed'), isTrue);
      expect(isSelectedByTooltip('Grow if possible'), isFalse);

      // Tap "Grow if possible": active highlight moves immediately before Apply.
      await tester.tap(growFinder);
      await tester.pumpAndSettle();
      expect(isSelectedByTooltip('Shrink if needed'), isFalse);
      expect(isSelectedByTooltip('Grow if possible'), isTrue);
      expect(
        find.byKey(const ValueKey('stacki2-review-apply')),
        findsOneWidget,
      );

      // Tap back to original committed option: pending plan clears cleanly.
      await tester.tap(find.byTooltip('Shrink if needed'));
      await tester.pumpAndSettle();
      expect(isSelectedByTooltip('Shrink if needed'), isTrue);
      expect(isSelectedByTooltip('Grow if possible'), isFalse);
      expect(find.byKey(const ValueKey('stacki2-review-apply')), findsNothing);

      // Tap "Don't shrink or grow", then Apply and verify committed store.
      await tester.tap(find.byTooltip("Don't shrink or grow"));
      await tester.pumpAndSettle();
      expect(isSelectedByTooltip("Don't shrink or grow"), isTrue);
      final apply = find.byKey(const ValueKey('stacki2-review-apply'));
      await tester.ensureVisible(apply);
      await tester.pumpAndSettle();
      await tester.tap(apply);
      await tester.pumpAndSettle();

      final stored = container.read(documentNodesProvider).single;
      expect(
        stored.payload.effectiveStackiStyle.flexChildSizing,
        StackiFlexSizingMode.dontShrinkOrGrow,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Spacing link toggle mirrors margin across all sides and variable connect prioritizes matching token type',
    (tester) async {
      final node = _frameNode();
      final container = _container(node);
      container.read(designTokenSetProvider.notifier)
        ..upsert(
          DesignToken(
            id: 'space-md',
            name: 'Space MD',
            type: DesignTokenType.size,
            value: 24,
            unit: 'px',
            updatedAt: DateTime.utc(2026),
          ),
        )
        ..upsert(
          DesignToken(
            id: 'brand-blue',
            name: 'Brand Blue',
            type: DesignTokenType.color,
            value: '#0099FF',
            updatedAt: DateTime.utc(2026),
          ),
        );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: testApp(
            Scaffold(
              body: Consumer(
                builder: (context, ref, _) {
                  final current = ref.watch(documentNodesProvider).single;
                  return StackiStylePanel2(selectedNode: current);
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Enable link margins toggle, edit Top Margin to 20 -> all 4 sides plan 20.
      final linkToggle = find.byKey(
        const ValueKey('stacki-spacing-margin-link'),
      );
      await tester.ensureVisible(linkToggle);
      await tester.tap(linkToggle);
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('stacki-margin-top')),
        '20',
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      final applyBtn = find.byKey(const ValueKey('stacki2-review-apply'));
      await tester.ensureVisible(applyBtn);
      await tester.pumpAndSettle();
      await tester.tap(applyBtn);
      await tester.pumpAndSettle();

      final updated = container.read(documentNodesProvider).single;
      final style = updated.payload.effectiveStackiStyle.effectiveAt(
        width: container.read(stackiContextWidthProvider),
      );
      expect(style.marginTop, 20);
      expect(style.marginRight, 20);
      expect(style.marginBottom, 20);
      expect(style.marginLeft, 20);

      // Type-filtered Variable Connect menu prioritizes MATCHING tokens.
      final widthConnect = find.byKey(
        const ValueKey('stacki-connect-widthCss'),
      );
      await tester.ensureVisible(widthConnect);
      await tester.pumpAndSettle();
      await tester.tap(widthConnect);
      await tester.pumpAndSettle();

      expect(find.text('MATCHING'), findsOneWidget);
      expect(find.text('Space MD'), findsOneWidget);
      expect(find.text('24px'), findsOneWidget);
    },
  );

  testWidgets(
    'Settings tab renders element-specific controls for form, input, tabs, dropdown, and modal',
    (tester) async {
      Future<void> pumpTagNode(String tag, {String? widgetKind}) async {
        final node = CanvasNode(
          id: 'el-$tag-${widgetKind ?? "base"}',
          type: NodeType.frame,
          name: tag.toUpperCase(),
          x: 0,
          y: 0,
          width: 320,
          height: 120,
          payload: FramePayload(name: tag).withStackiStyle(
            StackiStyle(
              settingsAttributes: StackiSettingsAttributes(
                tag: tag,
                attributes: widgetKind == null
                    ? const []
                    : [MapEntry('data-atelier-widget', widgetKind)],
              ),
            ),
          ),
        );
        final container = _container(node);
        addTearDown(container.dispose);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: testApp(
              Scaffold(body: StackiStylePanel2(selectedNode: node)),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Settings'));
        await tester.pumpAndSettle();
      }

      await pumpTagNode('form');
      expect(
        find.byKey(const ValueKey('stacki-settings-form-action')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('stacki-settings-form-method')),
        findsOneWidget,
      );

      await pumpTagNode('input');
      expect(
        find.byKey(const ValueKey('stacki-settings-input-type')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('stacki-settings-input-required')),
        findsOneWidget,
      );

      await pumpTagNode('div', widgetKind: 'tabs');
      expect(
        find.byKey(const ValueKey('stacki-settings-tabs-labels')),
        findsOneWidget,
      );

      await pumpTagNode('div', widgetKind: 'dropdown');
      expect(
        find.byKey(const ValueKey('stacki-settings-dropdown-label')),
        findsOneWidget,
      );

      await pumpTagNode('dialog', widgetKind: 'modal');
      expect(
        find.byKey(const ValueKey('stacki-settings-modal-title')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('stacki-settings-modal-open')),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'Style tab renders single Decor label, sticky Review bar, single-row Align/Justify self, and Settings commits on blur',
    (tester) async {
      final node = _frameNode();
      final container = _container(node);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: testApp(
            Scaffold(
              body: Consumer(
                builder: (context, ref, _) {
                  final current = ref.watch(documentNodesProvider).single;
                  return StackiStylePanel2(selectedNode: current);
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Decor row has exactly one "Decor" label (no duplicate label).
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('stacki-text-decoration-underline')),
        200,
        scrollable: find
            .byWidgetPredicate(
              (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
            )
            .first,
      );
      await tester.pumpAndSettle();
      expect(find.text('Decor'), findsOneWidget);

      // Tap underline -> sticky Apply button is immediately visible without scrolling.
      await tester.tap(
        find.byKey(const ValueKey('stacki-text-decoration-underline')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('stacki2-review-apply')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('stacki2-review-apply')));
      await tester.pumpAndSettle();

      // Verify Single-line Align self (all 6 buttons at same top coordinate) in Flex/Grid Child.
      await tester.scrollUntilVisible(
        find.text('Align self'),
        200,
        scrollable: find
            .byWidgetPredicate(
              (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
            )
            .first,
      );
      await tester.pumpAndSettle();
      final alignSelfRow = find.ancestor(
        of: find.text('Align self'),
        matching: find.byWidgetPredicate(
          (w) => w.runtimeType.toString().startsWith('StackiPictogramRow'),
        ),
      );
      final baselineY = tester
          .getCenter(
            find.descendant(
              of: alignSelfRow,
              matching: find.byTooltip('Baseline'),
            ),
          )
          .dy;
      final autoAlignY = tester
          .getCenter(
            find.descendant(of: alignSelfRow, matching: find.byTooltip('Auto')),
          )
          .dy;
      expect((baselineY - autoAlignY).abs(), lessThan(4.0));

      // Switch to Settings tab and verify ID + class commit on blur (without Enter).
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();

      final idField = find.descendant(
        of: find.byKey(const ValueKey('stacki-settings-id')),
        matching: find.byType(EditableText),
      );
      await tester.enterText(idField, 'hero-banner');
      await tester.pumpAndSettle();

      final classField = find.descendant(
        of: find.byKey(const ValueKey('stacki-settings-class')),
        matching: find.byType(EditableText),
      );
      await tester.enterText(classField, 'lead-section');
      await tester.pumpAndSettle();

      // Blur by unfocusing primary focus, then tap docked Apply.
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('stacki2-review-apply')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('stacki2-review-apply')));
      await tester.pumpAndSettle();

      final stored = container.read(documentNodesProvider).single;
      final attrs = stored.payload.effectiveStackiStyle.settingsAttributes;
      expect(attrs.htmlId, 'hero-banner');
      expect(attrs.cssClass, 'lead-section');

      // Insert data opens empty-state hint instead of being dead when 0 tokens.
      await tester.ensureVisible(
        find.byKey(const ValueKey('stacki-attr-insert-ID')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('stacki-attr-insert-ID')));
      await tester.pumpAndSettle();
      expect(find.textContaining('No variables defined yet'), findsOneWidget);
      // Dismiss dialog
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();

      // Toggle Tag expression mode renders editable expression input.
      await tester.ensureVisible(
        find.byKey(const ValueKey('stacki-attr-fx-Tag')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('stacki-attr-fx-Tag')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('stacki-settings-tag-expr')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
