import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/data/community_templates_service.dart';
import 'package:varian/features/canvas/domain/canva_template_catalog.dart';
import 'package:varian/features/canvas/presentation/painters/grid_painter.dart';
import 'package:varian/features/canvas/presentation/widgets/canva_template_browser.dart';
import 'package:varian/features/canvas/presentation/widgets/upcoming_studio_views.dart';
import 'package:varian/features/export/deck_export_service.dart';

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

  group('CommunityTemplatesService & Community/Upload UI', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test(
      'CommunityTemplatesService publishes canvas nodes, validates PPTX/JSON files, resolves nodes, and places them non-overlapping',
      () async {
        final service = CommunityTemplatesService(null);
        final sourceFrame = CanvasNode(
          id: 'src-frame',
          type: NodeType.frame,
          x: 200,
          y: 120,
          width: 960,
          height: 540,
          name: 'Community Hero Slide',
          payload: FramePayload(
            name: 'Community Hero Slide',
            background: const Color(0xFF0F172A),
          ),
        );
        final sourceText = CanvasNode(
          id: 'src-text',
          type: NodeType.text,
          x: 260,
          y: 180,
          width: 400,
          height: 60,
          parentId: 'src-frame',
          payload: TextPayload(text: 'Shared Vision'),
        );

        // Signed-out public community upload fails clearly instead of lying.
        await expectLater(
          () => service.publishCanvasNodes(
            sourceNodes: [sourceFrame, sourceText],
            title: 'Public Attempt',
            category: CanvaTemplateCategory.presentations,
            kind: CommunityTemplateKind.layout,
            shareToCommunity: true,
          ),
          throwsA(isA<StateError>()),
        );

        // Local personal publish succeeds and survives SharedPreferences reload.
        final saved = await service.publishCanvasNodes(
          sourceNodes: [sourceFrame, sourceText],
          title: 'My Custom Pitch',
          description: 'Reusable hero layout',
          category: CanvaTemplateCategory.presentations,
          kind: CommunityTemplateKind.layout,
          shareToCommunity: false,
        );
        expect(saved.category, CanvaTemplateCategory.presentations);
        expect(saved.kind, CommunityTemplateKind.layout);
        expect(saved.isLocalOnly, isTrue);

        final myUploads = await service.fetchMyUploads();
        expect(myUploads, hasLength(1));
        expect(myUploads.first.id, saved.id);

        final resolved = await service.resolveTemplateNodes(saved);
        expect(resolved, hasLength(2));
        expect(resolved.first.x, 0.0);

        // Prepare nodes beside existing frame so nothing overlaps.
        final placed = CommunityTemplatesService.prepareNodesForCanvasInsertion(
          templateNodes: resolved,
          existingFrames: [sourceFrame],
          fallbackCenterWorld: Offset.zero,
          pageId: 'page-2',
        );
        expect(placed, hasLength(2));
        expect(placed.first.x, greaterThan(sourceFrame.x));
        expect(placed.first.pageId, 'page-2');
        expect(placed[1].parentId, placed.first.id);

        // Upload valid exported .pptx bytes locally.
        final pptxBytes = await DeckExportService.exportDeckPptx(
          allPageNodes: [sourceFrame, sourceText],
          renderTokens: CanvasRenderTokens.light,
        );
        final pptxItem = await service.uploadTemplateFile(
          bytes: pptxBytes,
          filename: 'pitch-upload.pptx',
          title: 'Imported Pitch Deck',
          category: CanvaTemplateCategory.presentations,
          shareToCommunity: false,
        );
        expect(pptxItem.kind, CommunityTemplateKind.pptx);
        final pptxNodes = await service.resolveTemplateNodes(pptxItem);
        expect(pptxNodes.any((n) => n.type == NodeType.frame), isTrue);

        // Unsupported file extension rejected clearly.
        await expectLater(
          () => service.uploadTemplateFile(
            bytes: Uint8List.fromList(utf8.encode('<svg></svg>')),
            filename: 'bad.svg',
            title: 'Rejected SVG',
            category: CanvaTemplateCategory.logos,
            shareToCommunity: false,
          ),
          throwsA(isA<ArgumentError>()),
        );

        await service.deleteTemplate(saved);
        await service.deleteTemplate(pptxItem);
        expect(await service.fetchMyUploads(), isEmpty);
      },
    );

    testWidgets(
      'showCanvaStudioBrowser browses others Community uploads, updates category tag counts, publishes via Upload tab, and works on mobile',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final aliceFrame = CanvasNode(
          id: 'alice-f1',
          type: NodeType.frame,
          x: 0,
          y: 0,
          width: 960,
          height: 540,
          name: 'SaaS Metrics Deck',
          payload: FramePayload(
            name: 'SaaS Metrics Deck',
            background: const Color(0xFF0A2463),
          ),
        );
        final aliceTitle = CanvasNode(
          id: 'alice-t1',
          type: NodeType.text,
          x: 60,
          y: 80,
          width: 400,
          height: 60,
          parentId: 'alice-f1',
          payload: TextPayload(text: 'ARR Breakdown'),
        );

        final fakeService = _FakeCommunityTemplatesService(
          signedInUserId: 'user-me',
          signedInAuthor: 'Tester',
          initialPublic: [
            CommunityTemplateItem(
              id: 'comm-alice-1',
              ownerUserId: 'user-alice',
              title: 'SaaS Metrics Template',
              description: 'Clean executive board template',
              category: CanvaTemplateCategory.presentations,
              kind: CommunityTemplateKind.layout,
              slideCount: 1,
              widthPx: 960,
              heightPx: 540,
              fileName: 'saas-metrics.json',
              publicUrl: 'https://example.invalid/saas-metrics.json',
              localPayloadJson: jsonEncode({
                'nodes': [aliceFrame.toJson(), aliceTitle.toJson()],
              }),
              authorName: 'Alice Chen',
              isPublic: true,
              useCount: 12,
              createdAt: DateTime(2026, 12, 20),
              tags: const [
                kCommunityTemplateMarkerTag,
                'cat:presentations',
                'kind:layout',
                'slides:1',
                'dim:960x540',
              ],
            ),
          ],
        );

        CanvaStudioSelection? pickedSelection;

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.blueprintChromeTheme(Brightness.light),
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () async {
                    pickedSelection = await showCanvaStudioBrowser(
                      context,
                      canvasNodes: [aliceFrame, aliceTitle],
                      selectedNodeIds: {aliceFrame.id},
                      templatesService: fakeService,
                    );
                  },
                  child: const Text('Open Community Studio'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open Community Studio'));
        await tester.pumpAndSettle();

        // Switch to Community tab and inspect Alice's public upload + tag count badges.
        await tester.tap(
          find.byKey(const ValueKey('canva-browser-tab-community')),
        );
        await tester.pumpAndSettle();

        expect(find.text('SaaS Metrics Template'), findsOneWidget);
        expect(find.textContaining('by Alice Chen'), findsOneWidget);
        expect(find.text('Used 12x'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(
              const ValueKey('canva-category-count-presentations'),
            ),
            matching: find.text('1'),
          ),
          findsOneWidget,
        );

        // Open Upload tab and publish current active slide as a Community Poster template.
        await tester.tap(
          find.byKey(const ValueKey('canva-browser-tab-upload')),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('canva-upload-pane')), findsOneWidget);

        await tester.enterText(
          find.byKey(const ValueKey('canva-upload-title-input')),
          'Minimal Gallery Poster',
        );
        await tester.tap(
          find.byKey(const ValueKey('canva-upload-cat-posters')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('canva-upload-submit-btn')));
        await tester.pumpAndSettle();

        // Returns to Community tab showing newly published item and updated Poster tag count!
        expect(find.text('Minimal Gallery Poster'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('canva-category-count-posters')),
            matching: find.text('1'),
          ),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('canva-community-delete-fake-tpl-1')),
          findsOneWidget,
        );

        // Verify mobile viewport has 0 overflow on Community tab.
        tester.view.physicalSize = const Size(390, 844);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // Tap All category & click Alice's template card to insert it!
        await tester.tap(find.byKey(const ValueKey('canva-category-all')));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('canva-community-card-comm-alice-1')),
        );
        await tester.pumpAndSettle();

        expect(pickedSelection, isA<CanvaCommunityNodesSelection>());
        final selected = pickedSelection! as CanvaCommunityNodesSelection;
        expect(selected.item.id, 'comm-alice-1');
        expect(selected.nodes, hasLength(2));
      },
    );
  });
}

class _FakeCommunityTemplatesService extends CommunityTemplatesService {
  final String signedInUserId;
  final String signedInAuthor;
  final List<CommunityTemplateItem> _public;
  int _seq = 0;

  _FakeCommunityTemplatesService({
    required this.signedInUserId,
    required this.signedInAuthor,
    required List<CommunityTemplateItem> initialPublic,
  }) : _public = List<CommunityTemplateItem>.from(initialPublic),
       super(null);

  @override
  bool get isConfigured => true;

  @override
  bool get isSignedIn => true;

  @override
  String get currentUserId => signedInUserId;

  @override
  String get currentAuthorLabel => signedInAuthor;

  @override
  Future<CommunityTemplatesResult> fetchCommunityTemplates({
    String query = '',
    int limit = 120,
  }) async {
    return CommunityTemplatesResult(items: List.unmodifiable(_public));
  }

  @override
  Future<List<CommunityTemplateItem>> fetchMyUploads() async {
    return _public
        .where((e) => e.ownerUserId == signedInUserId)
        .toList(growable: false);
  }

  @override
  Future<CommunityTemplateItem> publishCanvasNodes({
    required List<CanvasNode> sourceNodes,
    required String title,
    String description = '',
    required CanvaTemplateCategory category,
    required CommunityTemplateKind kind,
    bool shareToCommunity = true,
  }) async {
    final created = CommunityTemplateItem(
      id: 'fake-tpl-${++_seq}',
      ownerUserId: signedInUserId,
      title: title.trim(),
      description: description.trim(),
      category: category,
      kind: kind,
      slideCount: 1,
      widthPx: 960,
      heightPx: 540,
      fileName: 'uploaded.json',
      publicUrl: 'https://example.invalid/uploaded-$_seq.json',
      localPayloadJson: jsonEncode({
        'nodes': sourceNodes.map((n) => n.toJson()).toList(growable: false),
      }),
      authorName: signedInAuthor,
      isPublic: shareToCommunity,
      createdAt: DateTime.now(),
      tags: [kCommunityTemplateMarkerTag, 'cat:${category.name}'],
    );
    _public.insert(0, created);
    return created;
  }

  @override
  Future<void> deleteTemplate(CommunityTemplateItem item) async {
    _public.removeWhere((e) => e.id == item.id);
  }
}
