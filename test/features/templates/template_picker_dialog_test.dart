import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/domain/models/viewport.dart' as canvas_model;
import 'package:varian/features/templates/data/diagram_templates.dart';
import 'package:varian/features/templates/presentation/template_picker_dialog.dart';

import '../../test_app.dart';

void main() {
  testWidgets('renders starter templates without material or overflow errors', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(child: testApp(const _DialogLauncher())),
    );
    await tester.tap(find.text('Open template picker'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('TEMPLATES'), findsOneWidget);
    expect(find.text('FROM VARIAN'), findsOneWidget);
    expect(find.text('Flowchart'), findsOneWidget);
    expect(find.text('Mind Map'), findsOneWidget);
    // Each visible bundled card renders its real canvas preview.
    expect(
      find.byKey(const ValueKey('template-preview-flowchart')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('template-preview-mind-map')),
      findsOneWidget,
    );
    final cards = tester.widgetList<Ink>(
      find.byKey(const ValueKey('template-picker-card-surface')),
    );
    expect(cards, isNotEmpty);
    for (final card in cards) {
      final cardBorder = (card.decoration! as BoxDecoration).border! as Border;
      expect(cardBorder.top.width, AppBorder.thin);
      // Live theme panelBorder (shadcn-derived), not legacy AppTokens.dark.
      final cardContext = tester.element(
        find.byKey(const ValueKey('template-picker-card-surface')).first,
      );
      expect(cardBorder.top.color, cardContext.appTokens.panelBorder);
    }

    final dialogRect = tester.getRect(find.byType(UiDialog).last);
    expect(dialogRect.left, greaterThanOrEqualTo(0));
    expect(dialogRect.right, lessThanOrEqualTo(390));
    expect(dialogRect.top, greaterThanOrEqualTo(0));
    expect(dialogRect.bottom, lessThanOrEqualTo(844));
    // Only the visible (From Varian) grid is built at the top of the list;
    // the Community/Yours grids mount after scrolling (asserted below).
    final grids = tester.widgetList<GridView>(find.byType(GridView)).toList();
    expect(grids, isNotEmpty);
    for (final grid in grids) {
      final delegate =
          grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
      expect(delegate.crossAxisCount, 1);
    }
    final firstCard = tester.getRect(
      find.byKey(const ValueKey('template-picker-card-surface')).first,
    );
    expect(firstCard.left, greaterThanOrEqualTo(dialogRect.left));
    expect(firstCard.right, lessThanOrEqualTo(dialogRect.right));
    expect(firstCard.top, greaterThanOrEqualTo(dialogRect.top));
    expect(firstCard.bottom, lessThanOrEqualTo(dialogRect.bottom));

    // Coming-soon sections live below the fold: scrolling the picker list
    // brings their headers and disabled placeholder cards into view.
    var scrollAttempts = 0;
    while (find.text('COMMUNITY').evaluate().isEmpty && scrollAttempts < 16) {
      await tester.drag(find.byType(ListView).first, const Offset(0, -400));
      await tester.pumpAndSettle();
      scrollAttempts++;
    }
    expect(find.text('COMMUNITY'), findsOneWidget);
    await tester.ensureVisible(
      find.byKey(const ValueKey('template-coming-soon-card-surface')).first,
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('template-coming-soon-card-surface')),
      findsWidgets,
    );
    expect(find.text('Coming soon'), findsWidgets);
  });

  testWidgets(
    'template descriptions remain available when cards truncate them',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final semantics = tester.ensureSemantics();

      await tester.pumpWidget(
        ProviderScope(child: testApp(const _DialogLauncher())),
      );
      await tester.tap(find.text('Open template picker'));
      await tester.pumpAndSettle();

      final template = DiagramTemplates.listTemplates().firstWhere(
        (item) => !item.isKit,
      );
      final firstCard = find
          .byKey(const ValueKey('template-picker-card-surface'))
          .first;
      final semanticsLabel = tester.getSemantics(firstCard).label;

      expect(find.byTooltip(template.description), findsOneWidget);
      expect(semanticsLabel, contains(template.name));
      expect(semanticsLabel, contains(template.description));
      semantics.dispose();
      expect(tester.takeException(), isNull);
    },
  );

  for (final width in [600.0, 1440.0]) {
    testWidgets('template cards follow the two-column grid at width $width', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(child: testApp(const _DialogLauncher())),
      );
      await tester.tap(find.text('Open template picker'));
      await tester.pumpAndSettle();

      final dialogRect = tester.getRect(find.byType(UiDialog).last);
      final grid = tester.widget<GridView>(find.byType(GridView).first);
      final delegate =
          grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
      expect(delegate.crossAxisCount, 2);
      final cardFinder = find.byKey(
        const ValueKey('template-picker-card-surface'),
      );
      final cardRects = List.generate(
        4,
        (index) => tester.getRect(cardFinder.at(index)),
      );
      // Grid scrolls inside its capped viewport; the second row may extend
      // past the dialog bottom until scrolled. Assert horizontal bounds
      // for all cards and full bounds for the first (visible) row.
      for (final rect in cardRects) {
        expect(rect.left, greaterThanOrEqualTo(dialogRect.left));
        expect(rect.right, lessThanOrEqualTo(dialogRect.right));
        expect(rect.top, greaterThanOrEqualTo(dialogRect.top));
      }
      for (final rect in cardRects.take(2)) {
        expect(rect.bottom, lessThanOrEqualTo(dialogRect.bottom));
      }
      expect(cardRects[1].top, cardRects[0].top);
      expect(cardRects[1].left - cardRects[0].right, AppSpacing.md);
      expect(cardRects[3].top, greaterThan(cardRects[1].top));
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets(
    'selecting a template returns its metadata and closes the dialog',
    (tester) async {
      DiagramTemplateMetadata? selected;
      await tester.pumpWidget(
        ProviderScope(
          child: testApp(
            _DialogLauncher(
              onSelected: (template) => selected = template,
              onOpenWizard: () {},
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open template picker'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Flowchart'));
      await tester.pumpAndSettle();

      expect(selected?.id, 'flowchart');
      expect(selected?.name, 'Flowchart');
      expect(find.text('TEMPLATES'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('coming-soon cards do not insert and catalog groups by source', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(600, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final entries = templateCatalogEntries(
      communityTitle: 'Community templates',
      communityDescription: 'Shared templates',
      yoursTitle: 'Your templates',
      yoursDescription: 'Saved templates',
    );
    expect(
      entries.where((entry) => entry.isCustom).length,
      DiagramTemplates.listTemplates()
          .where((template) => !template.isKit)
          .length,
    );
    expect(entries.last.source, TemplateSource.yours);
    expect(entries[entries.length - 2].source, TemplateSource.community);

    DiagramTemplateMetadata? selected;
    await tester.pumpWidget(
      ProviderScope(
        child: testApp(
          _DialogLauncher(onSelected: (template) => selected = template),
        ),
      ),
    );
    await tester.tap(find.text('Open template picker'));
    await tester.pumpAndSettle();

    // Tapping a coming-soon card keeps the dialog open and selects nothing.
    // The placeholder lives far below the fold, so scroll the list down
    // until it mounts, then scroll it into the viewport before tapping.
    final comingSoon = find.byKey(
      const ValueKey('template-coming-soon-card-surface'),
    );
    var attempts = 0;
    while (comingSoon.evaluate().isEmpty && attempts < 12) {
      await tester.drag(find.byType(ListView).first, const Offset(0, -400));
      await tester.pumpAndSettle();
      attempts++;
    }
    expect(comingSoon, findsWidgets);
    await tester.ensureVisible(comingSoon.first);
    await tester.pumpAndSettle();
    // The disabled surface does not participate in hit testing.
    await tester.tapAt(tester.getCenter(comingSoon.first));
    await tester.pumpAndSettle();
    expect(selected, isNull);
    expect(find.text('TEMPLATES'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test(
    'preview source keeps original ids and preview viewport fits bounds',
    () {
      for (final template in DiagramTemplates.listTemplates().where(
        (item) => !item.isKit,
      )) {
        final preview = DiagramTemplates.previewSource(template.id);
        final instantiated = DiagramTemplates.instantiate(template.id);
        expect(
          preview.nodes.length,
          instantiated.nodes.length,
          reason: template.id,
        );
        expect(
          preview.edges.length,
          instantiated.edges.length,
          reason: template.id,
        );
        // Raw source ids are the stable authored ids, never fresh UUIDs.
        expect(
          preview.nodes.every((node) => !node.id.contains('-')),
          isTrue,
          reason: template.id,
        );
        final bounds = templatePreviewBounds(preview);
        expect(bounds.isEmpty, isFalse, reason: template.id);
        expect(bounds.width, greaterThan(0), reason: template.id);
        expect(bounds.height, greaterThan(0), reason: template.id);
        for (final size in [const Size(320, 176), const Size(160, 88)]) {
          final viewport = templatePreviewViewport(bounds, size);
          expect(viewport.zoom, greaterThan(0), reason: template.id);
          expect(viewport.zoom, lessThanOrEqualTo(1.0), reason: template.id);
          final fittedWidth = bounds.width * viewport.zoom;
          final fittedHeight = bounds.height * viewport.zoom;
          expect(
            fittedWidth,
            lessThanOrEqualTo(size.width + 0.01),
            reason: template.id,
          );
          expect(
            fittedHeight,
            lessThanOrEqualTo(size.height + 0.01),
            reason: template.id,
          );
        }
      }
      expect(
        templatePreviewBounds(
          const DiagramTemplateInstance(nodes: [], edges: []),
        ),
        Rect.zero,
      );
      expect(
        templatePreviewViewport(Rect.zero, const Size(100, 100)),
        const canvas_model.Viewport(),
      );
    },
  );

  testWidgets('advanced wizard closes the picker and calls its callback', (
    tester,
  ) async {
    var wizardCalls = 0;
    await tester.pumpWidget(
      ProviderScope(
        child: testApp(
          _DialogLauncher(
            onSelected: (_) {},
            onOpenWizard: () => wizardCalls++,
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open template picker'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Advanced wizard'));
    await tester.pumpAndSettle();

    expect(wizardCalls, 1);
    expect(find.text('TEMPLATES'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

class _DialogLauncher extends StatelessWidget {
  const _DialogLauncher({this.onSelected = _ignoreTemplate, this.onOpenWizard});

  final ValueChanged<DiagramTemplateMetadata> onSelected;
  final VoidCallback? onOpenWizard;

  static void _ignoreTemplate(DiagramTemplateMetadata template) {}

  @override
  Widget build(BuildContext context) => UiButton(
    onPressed: () => showUiDialog<void>(
      context: context,
      builder: (_) => TemplatePickerDialog(
        onSelected: onSelected,
        onOpenWizard: onOpenWizard,
      ),
    ),
    child: const Text('Open template picker'),
  );
}
