import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/domain/canva_template_catalog.dart';
import 'package:varian/features/canvas/presentation/widgets/canva_template_browser.dart';
import 'package:varian/features/canvas/presentation/widgets/upcoming_studio_views.dart';

void main() {
  group('CanvaTemplateCatalog', () {
    test('defines all 12 categories and populates every category', () {
      expect(CanvaTemplateCategory.values.length, 12);
      for (final category in CanvaTemplateCategory.values) {
        final items = CanvaTemplateCatalog.filter(category: category);
        expect(
          items,
          isNotEmpty,
          reason:
              'Category ${category.label} should have at least one template',
        );
      }
    });

    test('filters by category and search query across title and keywords', () {
      final all = CanvaTemplateCatalog.filter(
        category: CanvaTemplateCategory.all,
      );
      expect(all.length, CanvaTemplateCatalog.all.length);

      final resumes = CanvaTemplateCatalog.filter(
        category: CanvaTemplateCategory.resumes,
      );
      expect(resumes, isNotEmpty);
      expect(
        resumes.every((t) => t.category == CanvaTemplateCategory.resumes),
        isTrue,
      );

      final logoSearch = CanvaTemplateCatalog.filter(
        category: CanvaTemplateCategory.all,
        query: 'logo',
      );
      expect(logoSearch, isNotEmpty);
      expect(
        logoSearch.any((t) => t.category == CanvaTemplateCategory.logos),
        isTrue,
      );

      final empty = CanvaTemplateCatalog.filter(
        category: CanvaTemplateCategory.all,
        query: 'zz-no-such-template-99',
      );
      expect(empty, isEmpty);
    });

    test(
      'compose creates editable parent frame and child nodes with palette override',
      () {
        final spec = CanvaTemplateCatalog.all.first;
        int seq = 0;
        final nodes = CanvaTemplateCatalog.compose(
          spec: spec,
          paletteOverride: CanvaTemplatePalette.forest,
          existingFrames: const [],
          fallbackCenterWorld: const Offset(200, 150),
          pageId: 'page-1',
          generateId: () => 'id-${seq++}',
        );

        expect(nodes.length, greaterThan(1));
        final frame = nodes.first;
        expect(frame.type, NodeType.frame);
        expect(frame.pageId, 'page-1');
        final framePayload = frame.payload as FramePayload;
        expect(framePayload.background, CanvaTemplatePalette.forest.background);

        final children = nodes.skip(1).toList();
        expect(children.every((n) => n.parentId == frame.id), isTrue);
        expect(children.every((n) => n.pageId == 'page-1'), isTrue);
      },
    );

    test('all layout kinds compose without error', () {
      final seenLayouts = <CanvaLayoutKind>{};
      for (final spec in CanvaTemplateCatalog.all) {
        seenLayouts.add(spec.layout);
        int seq = 0;
        final nodes = CanvaTemplateCatalog.compose(
          spec: spec,
          existingFrames: const [],
          fallbackCenterWorld: Offset.zero,
          generateId: () => 'n-${spec.id}-${seq++}',
        );
        expect(nodes.first.type, NodeType.frame);
        expect(nodes.length, greaterThanOrEqualTo(2));
      }
      expect(seenLayouts, isNotEmpty);
    });
  });

  group('showCanvaTemplateBrowser', () {
    testWidgets(
      'filters by category, overrides palette, and returns selection',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        ({CanvaTemplateSpec spec, CanvaTemplatePalette palette})? result;

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.blueprintChromeTheme(Brightness.light),
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () async {
                    result = await showCanvaTemplateBrowser(context);
                  },
                  child: const Text('Open Templates'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open Templates'));
        await tester.pumpAndSettle();

        expect(find.text('Templates'), findsOneWidget);
        expect(find.text('Palette:'), findsOneWidget);
        expect(find.text('Resumes'), findsOneWidget);

        // Filter to Resumes category
        await tester.tap(find.text('Resumes'));
        await tester.pumpAndSettle();
        final resumeCount = CanvaTemplateCatalog.filter(
          category: CanvaTemplateCategory.resumes,
        ).length;
        expect(
          find.textContaining('$resumeCount editable layouts'),
          findsOneWidget,
        );

        // Apply Sage Forest palette override
        await tester.tap(find.byTooltip('Sage Forest'));
        await tester.pumpAndSettle();

        // Search inside Resumes
        final firstResume = CanvaTemplateCatalog.filter(
          category: CanvaTemplateCategory.resumes,
        ).first;
        await tester.enterText(find.byType(TextField), firstResume.title);
        await tester.pumpAndSettle();

        await tester.tap(
          find.descendant(
            of: find.byType(GridView),
            matching: find.text(firstResume.title),
          ),
        );
        await tester.pumpAndSettle();

        expect(result, isNotNull);
        expect(result!.spec.id, firstResume.id);
        expect(result!.palette.id, CanvaTemplatePalette.forest.id);
      },
    );

    testWidgets('DecksFormatToolbarStrip opens Templates gallery and inserts', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      CanvaTemplateSpec? insertedSpec;
      CanvaTemplatePalette? insertedPalette;

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.blueprintChromeTheme(Brightness.light),
            home: Scaffold(
              body: Align(
                alignment: Alignment.bottomCenter,
                child: DecksFormatToolbarStrip(
                  nodes: const [],
                  selectedNodeIds: const {},
                  onInsertDeckFrame: (_) {},
                  onInsertCanvaTemplate: (spec, palette) {
                    insertedSpec = spec;
                    insertedPalette = palette;
                  },
                ),
              ),
            ),
          ),
        ),
      );

      final chip = find.byKey(
        const ValueKey('decks-studio-templates-gallery-chip'),
      );
      expect(chip, findsOneWidget);
      await tester.tap(chip);
      await tester.pumpAndSettle();

      final first = CanvaTemplateCatalog.all.first;
      await tester.tap(
        find.descendant(
          of: find.byType(GridView),
          matching: find.text(first.title),
        ),
      );
      await tester.pumpAndSettle();

      expect(insertedSpec?.id, first.id);
      expect(insertedPalette?.id, first.palette.id);
    });

    test(
      'CanvaTemplateCatalog.composePack creates cohesive multi-slide decks',
      () {
        for (final pack in CanvaTemplateCatalog.deckPacks) {
          var seq = 0;
          final nodes = CanvaTemplateCatalog.composePack(
            pack: pack,
            existingFrames: const [],
            fallbackCenterWorld: Offset.zero,
            generateId: () => 'pack-${pack.id}-${++seq}',
          );
          final frames = nodes.where((n) => n.type == NodeType.frame).toList();
          expect(frames.length, pack.slides.length);
          for (var i = 1; i < frames.length; i++) {
            expect(frames[i].x, greaterThan(frames[i - 1].x));
          }
        }
      },
    );

    testWidgets(
      'DecksFormatToolbarStrip supports selecting a multi-slide Deck Pack from showCanvaStudioBrowser',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        CanvaDeckPackSpec? insertedPack;
        CanvaTemplatePalette? insertedPalette;

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: AppTheme.blueprintChromeTheme(Brightness.light),
              home: Scaffold(
                body: Align(
                  alignment: Alignment.bottomCenter,
                  child: DecksFormatToolbarStrip(
                    nodes: const [],
                    selectedNodeIds: const {},
                    onInsertDeckFrame: (_) {},
                    onInsertCanvaDeckPack: (pack, palette) {
                      insertedPack = pack;
                      insertedPalette = palette;
                    },
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(
          find.byKey(const ValueKey('decks-studio-templates-gallery-chip')),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('canva-browser-tab-packs')));
        await tester.pumpAndSettle();

        final firstPack = CanvaTemplateCatalog.deckPacks.first;
        await tester.tap(
          find.byKey(ValueKey('canva-deck-pack-${firstPack.id}')),
        );
        await tester.pumpAndSettle();

        expect(insertedPack?.id, firstPack.id);
        expect(insertedPalette?.id, firstPack.palette.id);
      },
    );

    test(
      'every category tag has rich templates (>= 8 layouts and >= 3 deck packs) with unique IDs and accurate categoryCounts',
      () {
        final layoutIds = <String>{};
        for (final spec in CanvaTemplateCatalog.all) {
          expect(
            layoutIds.add(spec.id),
            isTrue,
            reason: 'Duplicate template ID: ${spec.id}',
          );
        }
        final packIds = <String>{};
        for (final pack in CanvaTemplateCatalog.deckPacks) {
          expect(
            packIds.add(pack.id),
            isTrue,
            reason: 'Duplicate pack ID: ${pack.id}',
          );
          expect(pack.slides.length, greaterThanOrEqualTo(3));
        }

        final layoutCounts = CanvaTemplateCatalog.categoryCounts(
          deckPacksMode: false,
        );
        final packCounts = CanvaTemplateCatalog.categoryCounts(
          deckPacksMode: true,
        );

        expect(
          layoutCounts[CanvaTemplateCategory.all],
          CanvaTemplateCatalog.all.length,
        );
        expect(
          packCounts[CanvaTemplateCategory.all],
          CanvaTemplateCatalog.deckPacks.length,
        );

        for (final cat in CanvaTemplateCategory.values) {
          if (cat == CanvaTemplateCategory.all) continue;
          expect(
            layoutCounts[cat] ?? 0,
            greaterThanOrEqualTo(8),
            reason: '${cat.label} should have at least 8 single layouts',
          );
          expect(
            packCounts[cat] ?? 0,
            greaterThanOrEqualTo(3),
            reason:
                '${cat.label} should have at least 3 multi-slide deck packs',
          );
        }
      },
    );

    testWidgets(
      'showCanvaStudioBrowser displays live template counts per category tag on desktop & mobile',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.blueprintChromeTheme(Brightness.light),
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () {
                    showCanvaStudioBrowser(context);
                  },
                  child: const Text('Open Gallery'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open Gallery'));
        await tester.pumpAndSettle();

        // Check visible category count badges on Layouts tab.
        final allLayoutBadge = find.byKey(
          const ValueKey('canva-category-count-all'),
        );
        expect(
          find.descendant(
            of: allLayoutBadge,
            matching: find.text('${CanvaTemplateCatalog.all.length}'),
          ),
          findsOneWidget,
        );
        final presLayouts = CanvaTemplateCatalog.filter(
          category: CanvaTemplateCategory.presentations,
        ).length;
        expect(
          find.descendant(
            of: find.byKey(
              const ValueKey('canva-category-count-presentations'),
            ),
            matching: find.text('$presLayouts'),
          ),
          findsOneWidget,
        );

        // Switch to Deck Packs tab and verify every visible tag updates cleanly to pack counts.
        await tester.tap(find.byKey(const ValueKey('canva-browser-tab-packs')));
        await tester.pumpAndSettle();
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('canva-category-count-all')),
            matching: find.text('${CanvaTemplateCatalog.deckPacks.length}'),
          ),
          findsOneWidget,
        );
        final presPacks = CanvaTemplateCatalog.filterDeckPacks(
          category: CanvaTemplateCategory.presentations,
        ).length;
        expect(
          find.descendant(
            of: find.byKey(
              const ValueKey('canva-category-count-presentations'),
            ),
            matching: find.text('$presPacks'),
          ),
          findsOneWidget,
        );

        // Verify narrow mobile viewport has zero header or pill overflow.
        tester.view.physicalSize = const Size(390, 844);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );
  });
}
