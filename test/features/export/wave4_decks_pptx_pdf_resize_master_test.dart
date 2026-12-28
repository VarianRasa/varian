import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/workspace_design_system.dart';
import 'package:varian/features/canvas/domain/deck_outline_generator.dart';
import 'package:varian/features/canvas/domain/deck_template_composer.dart';
import 'package:varian/features/canvas/presentation/painters/grid_painter.dart';
import 'package:varian/features/canvas/state/workspace_studio_provider.dart';
import 'package:varian/features/capture/domain/capture_item.dart';
import 'package:varian/features/export/deck_export_service.dart';
import 'package:varian/features/export/deck_pptx_exporter.dart';
import 'package:varian/features/import/pptx_editable_importer.dart';

/// Minimal valid 1x1 opaque blue PNG bytes for image embedding tests.
final Uint8List _tinyPngBytes = Uint8List.fromList(
  base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
  ),
);

WorkspaceBrandKit _sampleBrandKit() => WorkspaceBrandKit(
  id: 'kit-acme-2026',
  name: 'Acme Studio',
  paletteArgb: const {
    'background': 0xFF0B1020,
    'surface': 0xFF172038,
    'accent': 0xFFF97316,
    'secondary': 0xFF38BDF8,
    'ink': 0xFFF8FAFC,
    'mutedInk': 0xFFCBD5E1,
  },
  displayFont: 'Space Grotesk',
  bodyFont: 'Plus Jakarta Sans',
  monoFont: 'JetBrains Mono',
  logoAssetRefs: const {
    'primary': DurableAssetReference(
      bucket: 'assets',
      path: 'design-systems/ds-1/acme-logo.png',
      mimeType: 'image/png',
    ),
  },
  updatedAt: DateTime.utc(2026, 12, 28),
);

void main() {
  group('Wave 4A: WorkspaceDeckFormat & Payload Models', () {
    test('WorkspaceDeckFormat includes social and video presets', () {
      expect(
        WorkspaceDeckFormat.instagramStory.label,
        'Instagram Story (9:16)',
      );
      expect(WorkspaceDeckFormat.instagramStory.dimensions, '1080 × 1920 px');
      expect(WorkspaceDeckFormat.instagramStory.widthPx, 1080);
      expect(WorkspaceDeckFormat.instagramStory.heightPx, 1920);

      expect(
        WorkspaceDeckFormat.linkedInCarousel.label,
        'LinkedIn Carousel (4:5)',
      );
      expect(WorkspaceDeckFormat.linkedInCarousel.dimensions, '1080 × 1350 px');
      expect(WorkspaceDeckFormat.linkedInCarousel.widthPx, 1080);
      expect(WorkspaceDeckFormat.linkedInCarousel.heightPx, 1350);

      expect(
        WorkspaceDeckFormat.youtubeThumbnail.label,
        'YouTube Thumbnail (16:9)',
      );
      expect(WorkspaceDeckFormat.youtubeThumbnail.dimensions, '1280 × 720 px');
      expect(WorkspaceDeckFormat.youtubeThumbnail.widthPx, 1280);
      expect(WorkspaceDeckFormat.youtubeThumbnail.heightPx, 720);
    });

    test(
      'FramePayload Slide Master fields round-trip JSON, clone, copyWith, and stay backward compatible',
      () {
        final legacy = FramePayload.fromJson({'name': 'Legacy Slide'});
        expect(legacy.masterId, isNull);
        expect(legacy.isSlideMaster, isFalse);
        expect(legacy.masterHeader, '');
        expect(legacy.masterFooter, '');
        expect(legacy.showSlideNumber, isFalse);
        expect(legacy.placeholderRole, isNull);
        expect(legacy.toJson().containsKey('masterId'), isFalse);
        expect(legacy.toJson().containsKey('isSlideMaster'), isFalse);

        final master = FramePayload(
          name: 'Corporate Master',
          masterId: 'master-1',
          isSlideMaster: true,
          masterHeader: 'ACME Q4 • Slide {{slideNumber}}',
          masterFooter: 'Confidential — {{slideNumber}} / {{slideCount}}',
          showSlideNumber: true,
          placeholderRole: 'title-body',
        );
        final decoded = FramePayload.fromJson(master.toJson());
        expect(decoded.masterId, 'master-1');
        expect(decoded.isSlideMaster, isTrue);
        expect(decoded.masterHeader, 'ACME Q4 • Slide {{slideNumber}}');
        expect(
          decoded.masterFooter,
          'Confidential — {{slideNumber}} / {{slideCount}}',
        );
        expect(decoded.showSlideNumber, isTrue);
        expect(decoded.placeholderRole, 'title-body');

        final cloned = decoded.clone();
        expect(cloned.masterId, 'master-1');
        expect(cloned.isSlideMaster, isTrue);
        expect(cloned.showSlideNumber, isTrue);

        final cleared = decoded.copyWith(
          clearMasterId: true,
          clearPlaceholderRole: true,
          isSlideMaster: false,
        );
        expect(cleared.masterId, isNull);
        expect(cleared.placeholderRole, isNull);
        expect(cleared.isSlideMaster, isFalse);
      },
    );

    test(
      'ImagePayload Canva shapeMask, filterPresetId, and mockupFrame round-trip JSON & clone',
      () {
        final legacy = ImagePayload.fromJson({'fit': 'cover'});
        expect(legacy.shapeMask, ImageShapeMask.none);
        expect(legacy.filterPresetId, isNull);
        expect(legacy.mockupFrame, ImageMockupFrame.none);
        expect(legacy.toJson().containsKey('shapeMask'), isFalse);
        expect(legacy.toJson().containsKey('filterPresetId'), isFalse);
        expect(legacy.toJson().containsKey('mockupFrame'), isFalse);

        for (final mask in ImageShapeMask.values) {
          for (final mockup in ImageMockupFrame.values) {
            final img = ImagePayload(
              shapeMask: mask,
              filterPresetId: 'cinematic-warm',
              mockupFrame: mockup,
            );
            final decoded = ImagePayload.fromJson(img.toJson());
            expect(decoded.shapeMask, mask);
            expect(decoded.filterPresetId, 'cinematic-warm');
            expect(decoded.mockupFrame, mockup);
            expect(decoded.clone().shapeMask, mask);
            expect(decoded.clone().mockupFrame, mockup);
          }
        }

        final cleared = ImagePayload(
          shapeMask: ImageShapeMask.arch,
          filterPresetId: 'nordic-matte',
          mockupFrame: ImageMockupFrame.phone,
        ).copyWith(clearFilterPresetId: true);
        expect(cleared.filterPresetId, isNull);
        expect(cleared.shapeMask, ImageShapeMask.arch);
        expect(cleared.mockupFrame, ImageMockupFrame.phone);
      },
    );
  });

  group('Wave 4A: Brand Kit Composer & Slide Master Sync', () {
    test(
      'composeWithBrandKit and buildBrandKitApplyMoves apply palette, fonts, WCAG contrast, and logo asset',
      () {
        var seq = 0;
        String nextId() => 'bk-${++seq}';
        final kit = _sampleBrandKit();

        final composed = DeckTemplateComposer.composeWithBrandKit(
          format: WorkspaceDeckFormat.slide16x9,
          template: WorkspaceDeckTemplate.titleHero,
          brandKit: kit,
          existingFrames: const [],
          fallbackCenterWorld: Offset.zero,
          masterId: 'master-01',
          generateId: nextId,
        );

        final frame = composed.first;
        final fp = frame.payload as FramePayload;
        expect(fp.background, const Color(0xFF0B1020));
        expect(fp.masterId, 'master-01');

        final texts = composed
            .where((n) => n.payload is TextPayload)
            .map((n) => n.payload as TextPayload)
            .toList();
        expect(
          texts.any((t) => t.fontFamily == 'Space Grotesk'),
          isTrue,
          reason: 'Headline should use Brand Kit displayFont',
        );
        expect(
          texts.any((t) => t.fontFamily == 'Plus Jakarta Sans'),
          isTrue,
          reason: 'Subtitle should use Brand Kit bodyFont',
        );
        for (final t in texts) {
          expect(
            wcagContrastRatio(t.color, fp.background),
            greaterThanOrEqualTo(4.5),
          );
        }

        final logoNode = composed.firstWhere(
          (n) => n.name == DeckTemplateComposer.brandLogoNodeName,
        );
        expect(logoNode.type, NodeType.image);
        final logoPayload = logoNode.payload as ImagePayload;
        expect(logoPayload.storagePath, 'design-systems/ds-1/acme-logo.png');

        // Apply a light Brand Kit to existing slide + table + chart.
        final lightKit = WorkspaceBrandKit(
          id: 'kit-paper',
          name: 'Editorial Light',
          paletteArgb: const {
            'background': 0xFFFFFFFF,
            'surface': 0xFFF1F5F9,
            'accent': 0xFF1D4ED8,
            'ink': 0xFF0F172A,
            'mutedInk': 0xFF475569,
          },
          displayFont: 'Playfair Display',
          bodyFont: 'Inter',
          logoAssetRefs: const {
            'primary': DurableAssetReference(
              bucket: 'assets',
              path: 'design-systems/ds-2/editorial-logo.png',
              mimeType: 'image/png',
            ),
          },
          updatedAt: DateTime.utc(2026, 12, 28),
        );

        final tableNode = CanvasNode(
          id: 'tbl-1',
          parentId: frame.id,
          type: NodeType.tableGrid,
          x: frame.x + 40,
          y: frame.y + 200,
          width: 300,
          height: 150,
          payload: TablePayload(
            columns: const ['Region', 'ARR'],
            rows: const [
              ['NA', '\$1.2M'],
            ],
          ),
        );
        final chartNode = CanvasNode(
          id: 'cht-1',
          parentId: frame.id,
          type: NodeType.chart,
          x: frame.x + 380,
          y: frame.y + 200,
          width: 300,
          height: 150,
          payload: ChartPayload(
            title: 'Growth',
            categories: const ['Q1', 'Q2'],
            series: [
              ChartSeries(name: 'Sales', values: const [10, 20]),
            ],
          ),
        );

        final applied = DeckTemplateComposer.buildBrandKitApplyMoves(
          targetFrames: [frame],
          pageNodes: [...composed, tableNode, chartNode],
          brandKit: lightKit,
        );
        final byId = {for (final n in applied) n.id: n};
        expect(
          (byId[frame.id]!.payload as FramePayload).background,
          Colors.white,
        );
        expect(
          (byId[logoNode.id]!.payload as ImagePayload).storagePath,
          'design-systems/ds-2/editorial-logo.png',
        );
        expect(
          (byId['tbl-1']!.payload as TablePayload).headerBgColor,
          const Color(0xFF1D4ED8),
        );
        expect(
          (byId['cht-1']!.payload as ChartPayload).series.first.color,
          const Color(0xFF1D4ED8),
        );
      },
    );

    test(
      'DeckMasterSyncService cascades theme, header, footer, slide numbers, and resolves {{slideNumber}}/{{slideCount}} idempotently',
      () {
        var seq = 0;
        String nextId() => 'ms-${++seq}';

        final master = CanvasNode(
          id: 'master-frame',
          type: NodeType.frame,
          x: -1100,
          y: 0,
          width: 960,
          height: 540,
          name: 'Master Layout',
          payload: FramePayload(
            name: 'Master Layout',
            background: const Color(0xFF111827),
            borderColor: const Color(0xFF38BDF8),
            isSlideMaster: true,
            masterHeader: 'Q4 BOARD DECK — {{slideName}}',
            masterFooter: 'Acme Corp • Page {{slideNumber}} of {{slideCount}}',
            showSlideNumber: true,
          ),
        );

        final slide1 = CanvasNode(
          id: 's1',
          type: NodeType.frame,
          x: 0,
          y: 0,
          width: 960,
          height: 540,
          name: 'Executive Summary',
          payload: FramePayload(
            name: 'Executive Summary',
            background: const Color(0xFFFFFFFF),
            masterId: master.id,
          ),
        );
        final slide1CustomToken = CanvasNode(
          id: 's1-token',
          parentId: slide1.id,
          type: NodeType.text,
          x: 40,
          y: 120,
          width: 300,
          height: 40,
          payload: TextPayload(
            text: 'Section {{slideNumber}} / {{slideCount}}',
          ),
        );
        final slide2 = CanvasNode(
          id: 's2',
          type: NodeType.frame,
          x: 1024,
          y: 0,
          width: 960,
          height: 540,
          name: 'Financials',
          payload: FramePayload(
            name: 'Financials',
            background: const Color(0xFFFFFFFF),
            masterId: master.id,
          ),
        );
        final unlinkedSlide = CanvasNode(
          id: 's3-unlinked',
          type: NodeType.frame,
          x: 2048,
          y: 0,
          width: 960,
          height: 540,
          name: 'Appendix',
          payload: FramePayload(
            name: 'Appendix',
            background: const Color(0xFFFEF3C7),
          ),
        );

        final initialNodes = [
          master,
          slide1,
          slide1CustomToken,
          slide2,
          unlinkedSlide,
        ];
        final cascade1 = DeckMasterSyncService.cascadeMaster(
          masterFrame: master,
          pageNodes: initialNodes,
          generateId: nextId,
        );

        // Unlinked slide is untouched, master frame is not counted in slideCount (3 content slides).
        expect(
          cascade1.allUpserts.any((n) => n.id == unlinkedSlide.id),
          isFalse,
        );
        final updatedS1 = cascade1.updatedNodes.firstWhere((n) => n.id == 's1');
        expect(
          (updatedS1.payload as FramePayload).background,
          const Color(0xFF111827),
        );
        expect(
          (cascade1.updatedNodes.firstWhere((n) => n.id == 's1-token').payload
                  as TextPayload)
              .text,
          'Section 1 / 3',
        );

        // Created header, footer, and slide-number nodes for both linked slides (6 created).
        expect(cascade1.createdNodes, hasLength(6));
        final s2Footer = cascade1.createdNodes.firstWhere(
          (n) =>
              n.parentId == 's2' &&
              n.name == DeckMasterSyncService.footerSlotName,
        );
        expect(
          (s2Footer.payload as TextPayload).text,
          'Acme Corp • Page 2 of 3',
        );
        final s2Num = cascade1.createdNodes.firstWhere(
          (n) =>
              n.parentId == 's2' &&
              n.name == DeckMasterSyncService.slideNumberSlotName,
        );
        expect((s2Num.payload as TextPayload).text, '2 / 3');

        // Apply cascade1 into pageNodes, edit master header to empty, and re-cascade via buildMasterCascadeMoves.
        final mergedMap = {for (final n in initialNodes) n.id: n};
        for (final n in cascade1.allUpserts) {
          mergedMap[n.id] = n;
        }
        final editedMaster = master.copyWith(
          payload: (master.payload as FramePayload).copyWith(
            masterHeader: '',
            masterFooter: 'Updated Footer {{slideNumber}}/{{slideCount}}',
          ),
        );
        mergedMap[master.id] = editedMaster;

        final cascade2 = DeckMasterSyncService.cascadeMaster(
          masterFrame: editedMaster,
          pageNodes: mergedMap.values.toList(),
          generateId: nextId,
        );
        // Should update existing slots in place with zero newly created duplicates.
        expect(cascade2.createdNodes, isEmpty);
        expect(cascade2.removedNodeIds, hasLength(2));
        final updatedS2Footer = cascade2.updatedNodes.firstWhere(
          (n) => n.id == s2Footer.id,
        );
        expect(
          (updatedS2Footer.payload as TextPayload).text,
          'Updated Footer 2/3',
        );

        // Convenience DeckTemplateComposer.buildMasterCascadeMoves returns all upserts.
        final moves = DeckTemplateComposer.buildMasterCascadeMoves(
          masterFrame: editedMaster,
          pageNodes: mergedMap.values.toList(),
          generateId: nextId,
        );
        expect(moves, isNotEmpty);
      },
    );
  });

  group('Wave 4A: Constraint-Aware Magic Resize & Batch Multi-Size Copies', () {
    test(
      'reflows 2-column landscape slide into vertical stack on portrait Instagram Story with safe margins & legible typography',
      () {
        var seq = 0;
        String nextId() => 'mr-${++seq}';
        final splitNodes = DeckTemplateComposer.compose(
          format: WorkspaceDeckFormat.slide16x9,
          template: WorkspaceDeckTemplate.twoColumnSplit,
          theme: WorkspaceDeckTheme.midnight,
          existingFrames: const [],
          fallbackCenterWorld: Offset.zero,
          generateId: nextId,
        );
        final frame = splitNodes.first;
        // Add a 16:9 image inside the frame to verify aspect-ratio preservation.
        final heroImg = CanvasNode(
          id: 'hero-img',
          parentId: frame.id,
          type: NodeType.image,
          x: frame.x + 60,
          y: frame.y + 420,
          width: 320,
          height: 160, // 2:1 aspect ratio
          name: 'Hero Photo',
          payload: ImagePayload(fit: 'cover', aspectRatioLocked: true),
        );
        final pageNodes = [...splitNodes, heroImg];

        final moves = DeckTemplateComposer.buildMagicResizeMoves(
          targetFrame: frame,
          pageNodes: pageNodes,
          targetFormat: WorkspaceDeckFormat.instagramStory,
        );
        final byId = {for (final n in moves) n.id: n};
        final resizedFrame = byId[frame.id]!;
        expect(resizedFrame.width, 540.0);
        expect(resizedFrame.height, 960.0);
        expect((resizedFrame.payload as FramePayload).isLandscape, isFalse);

        final leftPanel = byId.values.firstWhere((n) => n.name == 'Left Panel');
        final rightPanel = byId.values.firstWhere(
          (n) => n.name == 'Right Panel',
        );
        // Reflowed from horizontal columns into a vertical stack!
        expect(
          rightPanel.y,
          greaterThanOrEqualTo(leftPanel.y + leftPanel.height),
        );
        expect((leftPanel.x - rightPanel.x).abs(), lessThan(2.0));

        // Enclosed satellite copy stayed inside its respective card.
        final leftCopy = byId.values.firstWhere(
          (n) => n.name == 'Left Column Copy',
        );
        final rightCopy = byId.values.firstWhere(
          (n) => n.name == 'Right Column Copy',
        );
        expect(leftPanel.bounds.contains(leftCopy.bounds.center), isTrue);
        expect(rightPanel.bounds.contains(rightCopy.bounds.center), isTrue);

        // Every resized child stays clamped inside safe margins.
        final safeX = resizedFrame.width * 0.05;
        final safeY = resizedFrame.height * 0.05;
        for (final child in byId.values.where((n) => n.parentId == frame.id)) {
          expect(child.x, greaterThanOrEqualTo(resizedFrame.x + safeX - 0.5));
          expect(
            child.x + child.width,
            lessThanOrEqualTo(
              resizedFrame.x + resizedFrame.width - safeX + 0.5,
            ),
          );
          expect(child.y, greaterThanOrEqualTo(resizedFrame.y + safeY - 0.5));
          expect(
            child.y + child.height,
            lessThanOrEqualTo(
              resizedFrame.y + resizedFrame.height - safeY + 0.5,
            ),
          );
          if (child.payload is TextPayload) {
            final fs = (child.payload as TextPayload).fontSize;
            expect(fs, inInclusiveRange(12.0, 96.0));
          }
        }

        // Image preserved its 2:1 aspect ratio without stretching.
        final resizedImg = byId['hero-img']!;
        expect(resizedImg.width / resizedImg.height, closeTo(2.0, 0.05));
      },
    );

    test(
      'buildBatchMultiSizeCopies creates non-overlapping sibling artboards for multiple formats',
      () {
        var seq = 0;
        String nextId() => 'batch-${++seq}';
        final baseNodes = DeckTemplateComposer.compose(
          format: WorkspaceDeckFormat.slide16x9,
          template: WorkspaceDeckTemplate.metricDashboard,
          theme: WorkspaceDeckTheme.paper,
          existingFrames: const [],
          fallbackCenterWorld: Offset.zero,
          generateId: nextId,
        );

        final targetFormats = const [
          WorkspaceDeckFormat.instagramStory,
          WorkspaceDeckFormat.linkedInCarousel,
          WorkspaceDeckFormat.youtubeThumbnail,
        ];
        final created = DeckTemplateComposer.buildBatchMultiSizeCopies(
          sourceFrame: baseNodes.first,
          pageNodes: baseNodes,
          targetFormats: targetFormats,
          generateId: nextId,
        );

        final createdFrames = created
            .where((n) => n.type == NodeType.frame)
            .toList();
        expect(createdFrames, hasLength(3));
        expect(createdFrames[0].width, 540.0);
        expect(createdFrames[0].height, 960.0);
        expect(createdFrames[1].width, 540.0);
        expect(createdFrames[1].height, 675.0);
        expect(createdFrames[2].width, 640.0);
        expect(createdFrames[2].height, 360.0);

        // Non-overlapping horizontal layout.
        expect(
          createdFrames[0].x,
          baseNodes.first.x +
              baseNodes.first.width +
              DeckTemplateComposer.slideGap,
        );
        expect(
          createdFrames[1].x,
          createdFrames[0].x +
              createdFrames[0].width +
              DeckTemplateComposer.slideGap,
        );
        expect(
          createdFrames[2].x,
          createdFrames[1].x +
              createdFrames[1].width +
              DeckTemplateComposer.slideGap,
        );
      },
    );
  });

  group('Wave 4A: Native OpenXML PPTX Round-Trip (Tables, Charts, Timings, Theme)', () {
    test(
      'exports and re-imports native OpenXML table, chart, click-build timings, and Brand Kit theme1.xml',
      () async {
        final kit = _sampleBrandKit();
        const frameId = 'slide-1';
        final frame = CanvasNode(
          id: frameId,
          type: NodeType.frame,
          x: 0,
          y: 0,
          width: 960,
          height: 540,
          zIndex: 0,
          payload: FramePayload(
            name: 'Revenue Deep Dive',
            background: const Color(0xFF0B1020),
            speakerNotes: 'Highlight Q3 inflection.',
            deckTransition: DeckSlideTransition.fade,
          ),
        );
        final headline = CanvasNode(
          id: 'txt-1',
          parentId: frameId,
          type: NodeType.text,
          x: 48,
          y: 36,
          width: 640,
          height: 54,
          zIndex: 1,
          deckBuildStep: 1,
          payload: TextPayload(
            text: 'Quarterly Performance',
            fontSize: 32,
            fontWeight: FontWeight.w700,
            color: const Color(0xFFF8FAFC),
            fontFamily: 'Space Grotesk',
          ),
        );
        final tableNode = CanvasNode(
          id: 'tbl-1',
          parentId: frameId,
          type: NodeType.tableGrid,
          x: 48,
          y: 120,
          width: 400,
          height: 220,
          zIndex: 2,
          deckBuildStep: 2,
          name: 'ARR Breakdown',
          payload: TablePayload(
            name: 'ARR Breakdown',
            columns: const ['Segment', 'Q3', 'Q4'],
            rows: const [
              ['Enterprise', '\$2.4M', '\$3.1M'],
              ['Self-Serve', '\$1.1M', '\$1.6M'],
            ],
            headerBgColor: const Color(0xFFF97316),
            headerTextColor: const Color(0xFF0B1020),
            backgroundColor: const Color(0xFF172038),
            zebraColor: const Color(0xFF1E293B),
          ),
        );
        final chartNode = CanvasNode(
          id: 'cht-1',
          parentId: frameId,
          type: NodeType.chart,
          x: 488,
          y: 120,
          width: 420,
          height: 260,
          zIndex: 3,
          deckBuildStep: 3,
          name: 'ARR Trajectory',
          payload: ChartPayload(
            title: 'ARR Trajectory',
            chartType: ChartType.bar,
            barOrientation: ChartBarOrientation.horizontal,
            categories: const ['Q1', 'Q2', 'Q3', 'Q4'],
            series: [
              ChartSeries(
                name: 'ARR (\$M)',
                values: const [1.8, 2.5, 3.5, 4.7],
                color: const Color(0xFFF97316),
              ),
            ],
            showLegend: true,
          ),
        );

        final pptxBytes = await DeckPptxExporter.exportDeckPptx(
          allPageNodes: [frame, headline, tableNode, chartNode],
          renderTokens: CanvasRenderTokens.dark,
          brandKit: kit,
        );

        final archive = ZipDecoder().decodeBytes(pptxBytes);
        final files = {for (final f in archive) f.name: f};

        // Verify OpenXML package parts exist and have native markup (not raster PNGs!).
        expect(files.containsKey('ppt/charts/chart1.xml'), isTrue);
        expect(
          files.keys.any((k) => k.startsWith('ppt/media/')),
          isFalse,
          reason:
              'Tables and charts should be native OpenXML, not rasterized PNGs',
        );

        final contentTypes = utf8.decode(
          files['[Content_Types].xml']!.content as List<int>,
        );
        expect(contentTypes, contains('/ppt/charts/chart1.xml'));
        expect(contentTypes, contains('drawingml.chart+xml'));

        final slideXml = utf8.decode(
          files['ppt/slides/slide1.xml']!.content as List<int>,
        );
        expect(slideXml, contains('<a:tbl>'));
        expect(slideXml, contains('Enterprise'));
        expect(slideXml, contains('<c:chart'));
        expect(slideXml, contains('<p:timing>'));
        expect(slideXml, contains('mainSeq'));

        final slideRels = utf8.decode(
          files['ppt/slides/_rels/slide1.xml.rels']!.content as List<int>,
        );
        expect(slideRels, contains('../charts/chart1.xml'));

        final themeXml = utf8.decode(
          files['ppt/theme/theme1.xml']!.content as List<int>,
        );
        expect(themeXml, contains('F97316'));
        expect(themeXml, contains('Space Grotesk'));
        expect(themeXml, contains('Plus Jakarta Sans'));

        // Round-trip via PptxEditableImporter!
        final imported = PptxEditableImporter.tryImport(pptxBytes);
        expect(imported, isNotNull);
        expect(imported!.lossReport.unsupported, isEmpty);

        final importedText = imported.nodes.firstWhere(
          (n) => n.type == NodeType.text,
        );
        expect(
          (importedText.payload as TextPayload).text,
          'Quarterly Performance',
        );
        expect(importedText.deckBuildStep, 1);

        final importedTable = imported.nodes.firstWhere(
          (n) => n.type == NodeType.tableGrid,
        );
        final tp = importedTable.payload as TablePayload;
        expect(tp.columns, ['Segment', 'Q3', 'Q4']);
        expect(tp.rows, [
          ['Enterprise', '\$2.4M', '\$3.1M'],
          ['Self-Serve', '\$1.1M', '\$1.6M'],
        ]);
        expect(tp.headerBgColor, const Color(0xFFF97316));
        expect(importedTable.deckBuildStep, 2);

        final importedChart = imported.nodes.firstWhere(
          (n) => n.type == NodeType.chart,
        );
        final cp = importedChart.payload as ChartPayload;
        expect(cp.title, 'ARR Trajectory');
        expect(cp.chartType, ChartType.bar);
        expect(cp.barOrientation, ChartBarOrientation.horizontal);
        expect(cp.categories, ['Q1', 'Q2', 'Q3', 'Q4']);
        expect(cp.series, hasLength(1));
        expect(cp.series.first.values, [1.8, 2.5, 3.5, 4.7]);
        expect(cp.series.first.color, const Color(0xFFF97316));
        expect(importedChart.deckBuildStep, 3);
      },
    );

    test(
      'PptxEditableImporter resolves a:schemeClr colors from ppt/theme/theme1.xml',
      () {
        final source = Archive()
          ..addFile(
            ArchiveFile.string(
              'ppt/presentation.xml',
              '<p:presentation xmlns:p="p" xmlns:a="a"><p:sldSz cx="9144000" cy="5143500"/></p:presentation>',
            ),
          )
          ..addFile(
            ArchiveFile.string('ppt/theme/theme1.xml', '''
            <a:theme xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main">
              <a:themeElements>
                <a:clrScheme name="Custom">
                  <a:dk1><a:srgbClr val="101828"/></a:dk1>
                  <a:lt1><a:srgbClr val="F8FAFC"/></a:lt1>
                  <a:accent1><a:srgbClr val="EC4899"/></a:accent1>
                </a:clrScheme>
              </a:themeElements>
            </a:theme>
          '''),
          )
          ..addFile(
            ArchiveFile.string('ppt/slides/slide1.xml', '''
            <p:sld xmlns:p="p" xmlns:a="a">
              <p:cSld>
                <p:bg><p:bgPr><a:solidFill><a:schemeClr val="bg1"/></a:solidFill></p:bgPr></p:bg>
                <p:spTree>
                  <p:sp>
                    <p:nvSpPr><p:cNvPr id="2" name="Accent Box"/><p:cNvSpPr/></p:nvSpPr>
                    <p:spPr>
                      <a:xfrm><a:off x="914400" y="914400"/><a:ext cx="2743200" cy="914400"/></a:xfrm>
                      <a:prstGeom prst="rect"/>
                      <a:solidFill><a:schemeClr val="accent1"/></a:solidFill>
                    </p:spPr>
                    <p:txBody><a:p><a:r><a:rPr sz="1600"><a:solidFill><a:schemeClr val="tx1"/></a:solidFill></a:rPr><a:t>Themed</a:t></a:r></a:p></p:txBody>
                  </p:sp>
                </p:spTree>
              </p:cSld>
            </p:sld>
          '''),
          );
        final bytes = Uint8List.fromList(ZipEncoder().encode(source));
        final result = PptxEditableImporter.tryImport(bytes);
        expect(result, isNotNull);

        final frame = result!.nodes.firstWhere((n) => n.type == NodeType.frame);
        expect(
          (frame.payload as FramePayload).background,
          const Color(0xFFF8FAFC),
        );

        final rect = result.nodes.firstWhere(
          (n) => n.type == NodeType.rectangle,
        );
        final sp = rect.payload as ShapePayload;
        expect(sp.fill, const Color(0xFFEC4899));
        expect(sp.labelColor, const Color(0xFF101828));
      },
    );
  });

  group('Wave 4A: Vector Print PDF Export', () {
    test(
      'exportDeckVectorPdf emits selectable vector text, vector tables, images, expanded bleed MediaBox, and crop marks',
      () async {
        const slideId = 'pdf-s1';
        final slide = CanvasNode(
          id: slideId,
          type: NodeType.frame,
          x: 0,
          y: 0,
          width: 600,
          height: 400,
          payload: FramePayload(
            name: 'Print Flyer',
            background: const Color(0xFF0F172A),
          ),
        );
        final heading = CanvasNode(
          id: 'pdf-t1',
          parentId: slideId,
          type: NodeType.text,
          x: 40,
          y: 36,
          width: 480,
          height: 48,
          payload: TextPayload(
            text: 'PRINT READY VECTOR HEADLINE',
            fontSize: 28,
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        );
        final badge = CanvasNode(
          id: 'pdf-sh1',
          parentId: slideId,
          type: NodeType.rectangle,
          x: 40,
          y: 96,
          width: 180,
          height: 36,
          payload: ShapePayload(
            fill: const Color(0xFF38BDF8),
            label: 'EDITION 2026',
            labelColor: const Color(0xFF0F172A),
            cornerRadius: 12,
          ),
        );
        final table = CanvasNode(
          id: 'pdf-tbl1',
          parentId: slideId,
          type: NodeType.tableGrid,
          x: 40,
          y: 150,
          width: 300,
          height: 140,
          payload: TablePayload(
            columns: const ['Plan', 'Price'],
            rows: const [
              ['Pro', 'USD 49'],
            ],
          ),
        );
        final photo = CanvasNode(
          id: 'pdf-img1',
          parentId: slideId,
          type: NodeType.image,
          x: 370,
          y: 150,
          width: 180,
          height: 140,
          payload: ImagePayload(assetId: 'asset-photo-1', fit: 'contain'),
        );
        final allNodes = [slide, heading, badge, table, photo];

        // 1. Standard trim PDF (bleed = 0, no crop marks)
        final trimPdf = await DeckExportService.exportDeckVectorPdf(
          allPageNodes: allNodes,
          bleedPt: 0.0,
          includeCropMarks: false,
          imageBytesByAssetId: {'asset-photo-1': _tinyPngBytes},
          compress: false,
        );
        final trimRaw = latin1.decode(trimPdf);
        expect(trimRaw, startsWith('%PDF-'));
        expect(trimRaw, contains('/MediaBox[0 0 600 400]'));
        // Selectable vector text TJ operators in PDF stream!
        expect(trimRaw, contains('[(PRINT)]TJ'));
        expect(trimRaw, contains('[(HEADLINE)]TJ'));
        expect(trimRaw, contains('[(EDITION)]TJ'));
        expect(trimRaw, contains('[(Plan)]TJ'));
        expect(trimRaw, contains('[(49)]TJ'));
        expect(trimRaw, contains('/Subtype/Image'));

        // 2. Print PDF with 9pt bleed + crop marks expands page MediaBox and draws marks
        final bleedPdf = await DeckExportService.renderDeckVectorPdfBytes(
          allPageNodes: allNodes,
          bleedPt: 9.0,
          includeCropMarks: true,
          imageBytesByAssetId: {'asset-photo-1': _tinyPngBytes},
          compress: false,
        );
        final bleedRaw = latin1.decode(bleedPdf);
        expect(bleedRaw, startsWith('%PDF-'));
        // markMargin = max(18, 9 + 10) = 19 -> 600 + 38 = 638, 400 + 38 = 438
        expect(bleedRaw, contains('/MediaBox[0 0 638 438]'));
        expect(bleedRaw, contains('[(HEADLINE)]TJ'));
        // Crop mark hairline stroke width (0.5 w) and line segments emitted
        expect(bleedRaw, contains('0.5 w'));

        // 3. Compressed default PDF also builds cleanly
        final defaultCompressed = await DeckExportService.exportDeckVectorPdf(
          allPageNodes: allNodes,
          bleedPt: 9.0,
          imageBytesByAssetId: {'asset-photo-1': _tinyPngBytes},
        );
        expect(String.fromCharCodes(defaultCompressed.take(5)), '%PDF-');
        expect(defaultCompressed.length, greaterThan(400));
      },
    );
  });

  group('Wave 4A: AI Deck Outline Generator', () {
    test(
      'fromMarkdown parses headings, bullets, KPIs, quotes, and speaker notes into Brand Kit slides',
      () {
        final kit = _sampleBrandKit();
        const markdown = '''
# Product Strategy 2027
Scaling creative studios across Web and Desktop

## Key Traction Metrics
- **+64%** — Active Weekly Teams
- **3.8x** — Export Throughput
- **99.95%** — Sync Reliability
Notes: Emphasize enterprise conversion momentum here.

## Roadmap Pillars
- Native OpenXML PPTX round-trip
- Vector print PDF with bleed and crop marks
- Constraint-aware Magic Resize

## Customer Voice
> Varian replaced three separate deck and design tools for our launch team.
> — VP of Brand Design
''';

        final nodes = DeckOutlineGenerator.fromMarkdown(
          markdown,
          brandKit: kit,
          format: WorkspaceDeckFormat.slide16x9,
        );

        final frames = DeckTemplateComposer.sortedSlideFrames(nodes);
        expect(frames, hasLength(4));

        // Title slide
        final titleFp = frames[0].payload as FramePayload;
        expect(titleFp.name, 'Product Strategy 2027');
        expect(titleFp.background, const Color(0xFF0B1020));

        // KPI slide with explicit speaker notes
        final kpiFp = frames[1].payload as FramePayload;
        expect(kpiFp.name, 'Key Traction Metrics');
        expect(
          kpiFp.speakerNotes,
          'Emphasize enterprise conversion momentum here.',
        );
        final kpiTexts = nodes
            .where(
              (n) => n.parentId == frames[1].id && n.payload is TextPayload,
            )
            .map((n) => (n.payload as TextPayload).text)
            .join('\n');
        expect(kpiTexts, contains('+64%'));
        expect(kpiTexts, contains('3.8x'));

        // Bullets slide
        final bulletTexts = nodes
            .where(
              (n) => n.parentId == frames[2].id && n.payload is TextPayload,
            )
            .map((n) => (n.payload as TextPayload).text)
            .join('\n');
        expect(bulletTexts, contains('Native OpenXML PPTX round-trip'));

        // Quote slide
        final quoteTexts = nodes
            .where(
              (n) => n.parentId == frames[3].id && n.payload is TextPayload,
            )
            .map((n) => (n.payload as TextPayload).text)
            .join('\n');
        expect(quoteTexts, contains('Varian replaced three separate deck'));

        // Brand Kit fonts and logo applied
        expect(
          nodes.any(
            (n) =>
                n.payload is TextPayload &&
                (n.payload as TextPayload).fontFamily == 'Space Grotesk',
          ),
          isTrue,
        );
        expect(
          nodes.any((n) => n.name == DeckTemplateComposer.brandLogoNodeName),
          isTrue,
        );
      },
    );

    test(
      'fromCaptureItems converts research notes and links into structured deck slides and skips deleted items',
      () {
        final now = DateTime.utc(2026, 12, 28);
        final items = [
          CaptureItem(
            id: 'cap-1',
            kind: CaptureKind.text,
            createdAt: now,
            updatedAt: now,
            title: 'User Research Insights',
            text:
                '- Teams resize decks 4 times per campaign\n- Brand drift costs 3 hours/week',
          ),
          CaptureItem(
            id: 'cap-2',
            kind: CaptureKind.link,
            createdAt: now,
            updatedAt: now,
            sourceUri: 'https://example.com/design-ops-2026',
            linkMetadata: CaptureLinkMetadata(
              title: 'DesignOps Benchmark 2026',
              description:
                  'Survey of 500 creative teams adopting unified studios.',
              siteName: 'DesignOps Weekly',
            ),
          ),
          CaptureItem(
            id: 'cap-deleted',
            kind: CaptureKind.text,
            createdAt: now,
            updatedAt: now,
            title: 'Ignore Deleted Note',
            text: 'Should not appear',
            status: CaptureStatus.deleted,
          ),
        ];

        final nodes = DeckOutlineGenerator.fromCaptureItems(
          items,
          deckTitle: 'Q1 Discovery Synthesis',
          brandKit: _sampleBrandKit(),
        );
        final frames = DeckTemplateComposer.sortedSlideFrames(nodes);
        // Title slide + 2 active captures (deleted skipped).
        expect(frames, hasLength(3));
        expect(
          (frames[0].payload as FramePayload).name,
          'Q1 Discovery Synthesis',
        );
        expect(
          (frames[1].payload as FramePayload).name,
          'User Research Insights',
        );
        expect(
          (frames[2].payload as FramePayload).name,
          'DesignOps Benchmark 2026',
        );
        expect(
          (frames[2].payload as FramePayload).speakerNotes,
          contains('https://example.com/design-ops-2026'),
        );
        expect(
          nodes.any(
            (n) =>
                n.payload is FramePayload &&
                (n.payload as FramePayload).name == 'Ignore Deleted Note',
          ),
          isFalse,
        );
      },
    );

    test('fromOutline supports all 6 slide layouts cleanly', () {
      const spec = DeckOutlineSpec(
        deckTitle: 'Complete Layout Suite',
        subtitle: 'All 6 structural layouts',
        slides: [
          DeckOutlineSlideSpec(
            title: 'Complete Layout Suite',
            subtitle: 'Cover',
            layout: DeckOutlineSlideLayout.title,
          ),
          DeckOutlineSlideSpec(
            title: 'Part 1: Architecture',
            subtitle: 'Core engine overview',
            layout: DeckOutlineSlideLayout.section,
          ),
          DeckOutlineSlideSpec(
            title: 'Core Highlights',
            bullets: ['Fast rendering', 'Offline first'],
            layout: DeckOutlineSlideLayout.bullets,
          ),
          DeckOutlineSlideSpec(
            title: 'Before vs After',
            leftBullets: ['Manual resizing', 'Static PNGs'],
            rightBullets: ['Constraint reflow', 'Native OpenXML'],
            layout: DeckOutlineSlideLayout.twoColumn,
          ),
          DeckOutlineSlideSpec(
            title: 'Impact',
            metrics: [
              (metric: '2.4x', label: 'Faster Prep'),
              (metric: '100%', label: 'Vector Output'),
            ],
            layout: DeckOutlineSlideLayout.kpi,
          ),
          DeckOutlineSlideSpec(
            title: 'Design Team',
            quote: 'Ship decks straight from the infinite canvas.',
            quoteAttribution: 'Head of Product',
            layout: DeckOutlineSlideLayout.quote,
          ),
        ],
      );

      final nodes = DeckOutlineGenerator.fromOutline(
        spec,
        brandKit: _sampleBrandKit(),
        format: WorkspaceDeckFormat.linkedInCarousel,
      );
      final frames = DeckTemplateComposer.sortedSlideFrames(nodes);
      expect(frames, hasLength(6));
      for (final frame in frames) {
        expect(frame.width, 540.0);
        expect(frame.height, 675.0);
        expect((frame.payload as FramePayload).speakerNotes, isNotEmpty);
      }
    });
  });
}
