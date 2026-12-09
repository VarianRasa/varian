import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/widgets/column_card_editor_modal.dart';

import '../../test_app.dart';

void main() {
  testWidgets('compact WIP summary wraps without hiding card counts', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final cards = List<ColumnCardItem>.generate(
      24,
      (index) => ColumnCardItem(
        id: 'card-$index',
        title: 'Card $index',
        isDone: index < 12,
      ),
    );
    final node = CanvasNode(
      id: 'compact-column',
      type: NodeType.columnContainer,
      x: 0,
      y: 0,
      width: 280,
      height: 420,
      payload: ColumnPayload(wipLimit: 999, cards: cards),
    );

    await tester.pumpWidget(
      ProviderScope(
        child: testApp(
          Builder(
            builder: (context) => UiButton(
              onPressed: () => ColumnCardEditorModal.show(
                context,
                node: node,
                onUpdate: (_) {},
              ),
              child: const Text('Open compact WIP summary'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open compact WIP summary'));
    await tester.pumpAndSettle();

    const summary = 'Cards: 24 / WIP Limit 999 • Completed: 12';
    final summaryFinder = find.text(summary);
    expect(summaryFinder, findsOneWidget);
    final summaryWidget = tester.widget<Text>(summaryFinder);
    expect(summaryWidget.maxLines, isNull);
    expect(summaryWidget.overflow, isNull);
    expect(tester.getSize(summaryFinder).height, greaterThan(24));
    expect(tester.takeException(), isNull);
  });

  testWidgets('compact batch add scrolls and saves non-empty card titles', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final node = CanvasNode(
      id: 'column',
      type: NodeType.columnContainer,
      x: 0,
      y: 0,
      width: 280,
      height: 420,
      payload: ColumnPayload(cards: const []),
    );
    CanvasNode? updated;

    await tester.pumpWidget(
      ProviderScope(
        child: testApp(
          Builder(
            builder: (context) => UiButton(
              onPressed: () => ColumnCardEditorModal.show(
                context,
                node: node,
                onUpdate: (value) => updated = value,
              ),
              child: const Text('Edit column'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Edit column'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    final filterScroller = find.ancestor(
      of: find.text('Batch Add'),
      matching: find.byType(SingleChildScrollView),
    );
    expect(
      tester.widget<SingleChildScrollView>(filterScroller).scrollDirection,
      Axis.horizontal,
    );
    await tester.drag(filterScroller, const Offset(-260, 0));
    await tester.pumpAndSettle();
    final batchAddRect = tester.getRect(find.text('Batch Add'));
    expect(batchAddRect.left, greaterThanOrEqualTo(0));
    expect(
      batchAddRect.right,
      lessThanOrEqualTo(tester.view.physicalSize.width),
    );
    await tester.tap(find.text('Batch Add'));
    await tester.pumpAndSettle();
    expect(find.text('Batch Add Cards'), findsOneWidget);
    expect(find.text('Add All Cards'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.enterText(
      find.byType(UiTextField).last,
      'First card\n  \nSecond card  ',
    );
    await tester.tap(find.text('Add All Cards'));
    await tester.pumpAndSettle();

    final updatedPayload = updated!.payload as ColumnPayload;
    expect(updatedPayload.cards.map((card) => card.title), [
      'First card',
      'Second card',
    ]);
    expect(find.text('Batch Add Cards'), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'card accent options keep 44px targets and save the selected color',
    (tester) async {
      final node = CanvasNode(
        id: 'column-with-card',
        type: NodeType.columnContainer,
        x: 0,
        y: 0,
        width: 280,
        height: 420,
        payload: ColumnPayload(
          cards: const [ColumnCardItem(id: 'card', title: 'Design card')],
        ),
      );
      CanvasNode? updated;

      await tester.pumpWidget(
        ProviderScope(
          child: testApp(
            Builder(
              builder: (context) => UiButton(
                onPressed: () => ColumnCardEditorModal.show(
                  context,
                  node: node,
                  onUpdate: (value) => updated = value,
                ),
                child: const Text('Edit card accents'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Edit card accents'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Design card'));
      await tester.pumpAndSettle();

      final blue = find.bySemanticsLabel('Card accent color: Blue');
      expect(
        tester.getSize(blue),
        const Size(
          AppControlSize.minimumHitTarget,
          AppControlSize.minimumHitTarget,
        ),
      );
      // Swatch may sit below the fold in the compact editor; scroll it
      // into view before tapping so the hit lands on the swatch.
      await tester.ensureVisible(blue);
      await tester.pumpAndSettle();
      await tester.tap(blue);
      await tester.pumpAndSettle();
      final selectedSwatch = tester.widget<Container>(
        find.descendant(
          of: blue,
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Container &&
                widget.decoration is BoxDecoration &&
                (widget.decoration as BoxDecoration).border != null,
          ),
        ),
      );
      final selectedBorder = selectedSwatch.decoration! as BoxDecoration;
      expect(selectedBorder.border!.top.width, AppBorder.focus);
      // Card editor footer reads 'Save details' (not 'Save Card').
      await tester.ensureVisible(find.text('Save details'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save details'));
      await tester.pumpAndSettle();

      final savedCard = (updated!.payload as ColumnPayload).cards.single;
      expect(savedCard.title, 'Design card');
      expect(savedCard.cardColor, const Color(0xFF3B82F6));
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('card surface and metadata wrap keep tokenized geometry', (
    tester,
  ) async {
    final card = const ColumnCardItem(
      id: 'measured-card',
      title: 'Local card title',
      description:
          'A long fixture description that remains available when this compact card preview is clipped.',
      tags: ['local-tag'],
      dueDate: 'Today',
      assignee: 'Local user',
      priority: ColumnCardPriority.high,
    );
    final node = CanvasNode(
      id: 'column-with-measured-card',
      type: NodeType.columnContainer,
      x: 0,
      y: 0,
      width: 280,
      height: 420,
      payload: ColumnPayload(cards: [card]),
    );

    await tester.pumpWidget(
      ProviderScope(
        child: testApp(
          Builder(
            builder: (context) => UiButton(
              onPressed: () => ColumnCardEditorModal.show(
                context,
                node: node,
                onUpdate: (_) {},
              ),
              child: const Text('Measure card chrome'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Measure card chrome'));
    await tester.pumpAndSettle();

    final cardFinder = find.byKey(const ValueKey('measured-card'));
    final cardSurface = tester.widget<Container>(cardFinder);
    final tokens = Theme.of(tester.element(cardFinder)).appTokens;
    final metadataWrap = tester.widget<Wrap>(
      find.descendant(of: cardFinder, matching: find.byType(Wrap)),
    );
    expect(
      cardSurface.padding,
      const EdgeInsets.all(AppSpacing.sm + AppSpacing.xxs),
    );
    expect(
      (cardSurface.decoration! as BoxDecoration).border!.top.width,
      AppBorder.thin,
    );
    expect(metadataWrap.spacing, AppSpacing.sm);
    expect(metadataWrap.runSpacing, AppSpacing.xs);
    final priorityBadge = tester.widget<Container>(
      find.byKey(ValueKey('column-card-priority-${card.id}')),
    );
    final priorityDecoration = priorityBadge.decoration! as BoxDecoration;
    expect(priorityDecoration.color, tokens.danger.withValues(alpha: 0.2));
    expect(
      priorityDecoration.borderRadius,
      BorderRadius.circular(AppRadius.control),
    );
    expect(priorityDecoration.border!.top.color, tokens.danger);
    expect(
      tester.widget<Text>(find.text('HIGH')).style!.fontSize,
      greaterThanOrEqualTo(11),
    );
    expect(
      tester.widget<Text>(find.text('Today')).style!.color,
      tokens.warning,
    );
    expect(
      tester.widget<Text>(find.text('Local user')).style!.color,
      tokens.accent,
    );
    expect(
      tester.widget<Text>(find.text('local-tag')).style!.color,
      tokens.text,
    );
    expect(find.text(card.title), findsOneWidget);
    expect(find.text(card.description), findsOneWidget);
    expect(find.byTooltip(card.description), findsOneWidget);
    expect(find.text('local-tag'), findsOneWidget);
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('Local user'), findsOneWidget);

    await tester.tap(find.text(card.title));
    await tester.pumpAndSettle();
    final prioritySelect = tester.widget<UiSelect<ColumnCardPriority>>(
      find.byWidgetPredicate(
        (widget) => widget is UiSelect<ColumnCardPriority>,
      ),
    );
    expect(prioritySelect.items.keys, ['None', 'Low', 'Medium', 'High']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('long card metadata wraps and exposes descriptive semantics', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final semantics = tester.ensureSemantics();

    const assignee =
        'A creative collaborator whose complete display name must stay visible';
    const tag = 'a-very-long-user-research-and-inspiration-tag';
    final node = CanvasNode(
      id: 'compact-long-metadata',
      type: NodeType.columnContainer,
      x: 0,
      y: 0,
      width: 280,
      height: 420,
      payload: ColumnPayload(
        cards: [
          const ColumnCardItem(
            id: 'long-metadata-card',
            title: 'Card with long metadata',
            tags: [tag],
            dueDate: 'Today',
            assignee: assignee,
          ),
        ],
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        child: testApp(
          Builder(
            builder: (context) => UiButton(
              onPressed: () => ColumnCardEditorModal.show(
                context,
                node: node,
                onUpdate: (_) {},
              ),
              child: const Text('Open long metadata fixture'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open long metadata fixture'));
    await tester.pumpAndSettle();

    for (final value in [assignee, tag]) {
      final text = tester.widget<Text>(find.text(value));
      expect(text.maxLines, isNull);
      expect(text.overflow, isNull);
      expect(tester.getSize(find.text(value)).height, greaterThan(14));
    }
    expect(find.bySemanticsLabel('Assignee: $assignee'), findsOneWidget);
    expect(find.bySemanticsLabel('Tag: $tag'), findsOneWidget);
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });
}
