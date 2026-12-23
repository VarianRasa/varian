import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/domain/canva_template_catalog.dart';
import 'package:varian/features/canvas/domain/deck_template_composer.dart';
import 'package:varian/features/canvas/presentation/painters/grid_painter.dart';
import 'package:varian/features/canvas/presentation/painters/node_painter.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_services.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_surface.dart';
import 'package:varian/features/canvas/presentation/widgets/deck_present_overlay.dart';
import 'package:varian/features/canvas/presentation/widgets/upcoming_studio_views.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/selection_provider.dart';
import 'package:varian/features/canvas/state/viewport_provider.dart';
import 'package:varian/features/canvas/state/workspace_studio_provider.dart';
import 'package:varian/features/export/deck_export_service.dart';
import 'package:varian/features/import/pptx_editable_importer.dart';

import '../../test_app.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('DeckTemplateComposer', () {
    test(
      'composes all layout templates with child elements bounded inside the parent frame',
      () {
        for (final template in WorkspaceDeckTemplate.values) {
          final nodes = DeckTemplateComposer.compose(
            format: WorkspaceDeckFormat.slide16x9,
            template: template,
            theme: WorkspaceDeckTheme.paper,
            existingFrames: const [],
            fallbackCenterWorld: const Offset(500, 300),
            pageId: 'page-1',
          );
          final frame = nodes.first;
          expect(frame.type, NodeType.frame);
          final framePayload = frame.payload as FramePayload;
          expect(
            framePayload.background,
            Color(WorkspaceDeckTheme.paper.backgroundArgb),
          );
          if (template == WorkspaceDeckTemplate.blank) {
            expect(nodes.length, 1);
          } else {
            expect(nodes.length, greaterThan(1));
            for (final child in nodes.skip(1)) {
              expect(child.parentId, frame.id);
              expect(frame.bounds.contains(child.bounds.center), isTrue);
            }
          }
        }
      },
    );

    test(
      'buildDuplicateSlide clones frame + children non-overlapping and computeTidyMoves aligns scattered frames',
      () {
        var seq = 0;
        String nextId() => 'n-${++seq}';

        final slide1Group = DeckTemplateComposer.compose(
          format: WorkspaceDeckFormat.slide16x9,
          template: WorkspaceDeckTemplate.titleHero,
          theme: WorkspaceDeckTheme.midnight,
          existingFrames: const [],
          fallbackCenterWorld: const Offset(0, 0),
          generateId: nextId,
        );
        final slide1 = slide1Group.first;
        // Scatter slide2 manually at awkward coordinates.
        final slide2 = slide1.copyWith(
          id: 'slide-2',
          x: slide1.x + 2500,
          y: slide1.y + 420,
          payload: (slide1.payload as FramePayload).copyWith(name: 'Slide #2'),
        );
        final slide2Child = CanvasNode(
          id: 'slide-2-child',
          type: NodeType.text,
          x: slide2.x + 40,
          y: slide2.y + 40,
          width: 200,
          height: 40,
          parentId: slide2.id,
          payload: TextPayload(text: 'Child'),
        );

        final pageNodes = [...slide1Group, slide2, slide2Child];

        final clones = DeckTemplateComposer.buildDuplicateSlide(
          slide1,
          pageNodes,
          generateId: nextId,
        );
        expect(clones.length, slide1Group.length);
        final duplicatedFrame = clones.first;
        expect(duplicatedFrame.id, isNot(slide1.id));
        expect(
          duplicatedFrame.x,
          slide2.x + slide2.width + DeckTemplateComposer.slideGap,
        );
        for (final childClone in clones.skip(1)) {
          expect(childClone.parentId, duplicatedFrame.id);
        }

        final tidyUpdates = DeckTemplateComposer.computeTidyMoves(pageNodes);
        final movedSlide2 = tidyUpdates.firstWhere((n) => n.id == slide2.id);
        final movedChild = tidyUpdates.firstWhere(
          (n) => n.id == slide2Child.id,
        );
        expect(
          movedSlide2.x,
          slide1.x + slide1.width + DeckTemplateComposer.slideGap,
        );
        expect(movedSlide2.y, slide1.y);
        expect(movedChild.x, movedSlide2.x + 40);
        expect(movedChild.y, movedSlide2.y + 40);
      },
    );
  });

  group('DecksFormatToolbarStrip & DeckPresentOverlay', () {
    testWidgets(
      'Decks strip exposes template/theme cyclers, slide navigation, duplicate, tidy, and present button',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final slide1 = DeckTemplateComposer.compose(
          format: WorkspaceDeckFormat.slide16x9,
          template: WorkspaceDeckTemplate.titleHero,
          theme: WorkspaceDeckTheme.midnight,
          existingFrames: const [],
          fallbackCenterWorld: Offset.zero,
        ).first;
        final slide2 = slide1.copyWith(
          id: 'slide-2',
          x: slide1.x + slide1.width + 64,
          payload: (slide1.payload as FramePayload).copyWith(name: 'Slide #2'),
        );

        final container = ProviderContainer();
        addTearDown(container.dispose);

        var duplicated = 0;
        var tidied = 0;
        var presented = 0;
        CanvasNode? focused;

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: testApp(
              Scaffold(
                body: Align(
                  alignment: Alignment.bottomCenter,
                  child: DecksFormatToolbarStrip(
                    nodes: [slide1, slide2],
                    selectedNodeIds: {slide1.id},
                    onInsertDeckFrame: (_) {},
                    onFocusFrame: (n) => focused = n,
                    onDuplicateSelectedFrame: () => duplicated++,
                    onTidyDeckFrames: () => tidied++,
                    onStartPresentation: () => presented++,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('2 slides'), findsOneWidget);

        // Open Layout template dropdown list and select Split 2-Col.
        await tester.tap(
          find.byKey(const ValueKey('decks-studio-template-chip')),
        );
        await tester.pumpAndSettle();
        for (final tpl in WorkspaceDeckTemplate.values) {
          expect(
            find.byKey(ValueKey('decks-studio-template-${tpl.name}')),
            findsOneWidget,
          );
        }
        await tester.tap(
          find.byKey(const ValueKey('decks-studio-template-twoColumnSplit')),
        );
        await tester.pumpAndSettle();
        expect(
          container.read(workspaceDeckTemplateProvider),
          WorkspaceDeckTemplate.twoColumnSplit,
        );

        // Open Deck theme dropdown list and select Clean Paper.
        await tester.tap(find.byKey(const ValueKey('decks-studio-theme-chip')));
        await tester.pumpAndSettle();
        for (final theme in WorkspaceDeckTheme.values) {
          expect(
            find.byKey(ValueKey('decks-studio-theme-${theme.name}')),
            findsOneWidget,
          );
        }
        await tester.tap(
          find.byKey(const ValueKey('decks-studio-theme-paper')),
        );
        await tester.pumpAndSettle();
        expect(
          container.read(workspaceDeckThemeProvider),
          WorkspaceDeckTheme.paper,
        );

        await tester.tap(find.byKey(const ValueKey('decks-studio-next-slide')));
        await tester.pumpAndSettle();
        expect(focused?.id, slide2.id);

        await tester.tap(
          find.byKey(const ValueKey('decks-studio-duplicate-slide')),
        );
        await tester.pumpAndSettle();
        expect(duplicated, 1);

        await tester.tap(find.byKey(const ValueKey('decks-studio-tidy-deck')));
        await tester.pumpAndSettle();
        expect(tidied, 1);

        await tester.tap(
          find.byKey(const ValueKey('decks-studio-present-button')),
        );
        await tester.pumpAndSettle();
        expect(presented, 1);
      },
    );

    testWidgets(
      'DeckPresentOverlay steps through slides by button and keyboard and closes on Escape',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 720);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final slide1Group = DeckTemplateComposer.compose(
          format: WorkspaceDeckFormat.slide16x9,
          template: WorkspaceDeckTemplate.titleHero,
          theme: WorkspaceDeckTheme.midnight,
          existingFrames: const [],
          fallbackCenterWorld: Offset.zero,
        );
        final slide1 = slide1Group.first;
        final slide2 = slide1.copyWith(
          id: 'slide-2',
          x: slide1.x + slide1.width + 64,
          payload: (slide1.payload as FramePayload).copyWith(name: 'Slide 2'),
        );

        var closed = 0;

        await tester.pumpWidget(
          testApp(
            DeckPresentOverlay(
              allPageNodes: [...slide1Group, slide2],
              slides: [slide1, slide2],
              onClose: () => closed++,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('deck-present-overlay')),
          findsOneWidget,
        );
        expect(find.text('1 / 2'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('deck-present-next-btn')));
        await tester.pumpAndSettle();
        expect(find.text('2 / 2'), findsOneWidget);

        await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
        await tester.pumpAndSettle();
        expect(find.text('1 / 2'), findsOneWidget);

        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(closed, 1);
      },
    );

    testWidgets(
      'CanvasEditorSurface inserts templated deck slides, duplicates slide subtree, and opens Present overlay',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final container = ProviderContainer();
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: testApp(
              const CanvasEditorSurface(
                projectId: 'decks-studio-integration-test',
                services: CanvasEditorServices.embedded,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        container.read(workspaceStudioModeProvider.notifier).state =
            WorkspaceStudioMode.decks;
        await tester.pumpAndSettle();

        // Insert a Title Hero 16:9 slide.
        await tester.tap(
          find.byKey(const ValueKey('decks-studio-format-slide16x9')),
        );
        await tester.pumpAndSettle();

        expect(find.text('1 slides'), findsOneWidget);
        final nodesAfterFirst = container.read(documentNodesProvider);
        expect(nodesAfterFirst.length, greaterThan(1));

        // Duplicate slide cleanly to 2 slides.
        await tester.tap(
          find.byKey(const ValueKey('decks-studio-duplicate-slide')),
        );
        await tester.pumpAndSettle();
        expect(find.text('2 slides'), findsOneWidget);

        // Enter fullscreen Present mode directly from the Decks strip.
        await tester.tap(
          find.byKey(const ValueKey('decks-studio-present-button')),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('deck-present-overlay')),
          findsOneWidget,
        );
        expect(find.text('2 / 2'), findsOneWidget);

        // Close Present overlay via close button.
        await tester.tap(find.byKey(const ValueKey('deck-present-close-btn')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('deck-present-overlay')),
          findsNothing,
        );
      },
    );

    test(
      'resolves dark Midnight slide backdrop for PITCH 2026 and SLIDE 2 badges so text stays readable in light app mode',
      () {
        final pitchSpec = CanvaTemplateCatalog.all.firstWhere(
          (spec) => spec.id == 'pres-pitch-deck',
        );
        final pitchNodes = CanvaTemplateCatalog.compose(
          spec: pitchSpec,
          paletteOverride: CanvaTemplatePalette.midnight,
          existingFrames: const [],
          fallbackCenterWorld: Offset.zero,
        );
        final pitchMap = {for (final n in pitchNodes) n.id: n};
        final pitchBadge = pitchNodes.firstWhere(
          (n) =>
              n.payload is ShapePayload &&
              (n.payload as ShapePayload).label == 'PITCH 2026',
        );
        final pitchBackdrop = NodePainter.resolveBackdropColor(
          pitchBadge,
          pitchMap,
          fallbackCanvasColor: const Color(0xFFFFFFFF),
        );
        expect(pitchBackdrop, CanvaTemplatePalette.midnight.background);
        final pitchShape = pitchBadge.payload as ShapePayload;
        final pitchPillBg = Color.alphaBlend(
          pitchShape.fill.withValues(
            alpha: pitchShape.fill.a * pitchShape.fillOpacity,
          ),
          pitchBackdrop,
        );
        final pitchInk = ensureWcagTextContrast(
          pitchShape.labelColor,
          pitchPillBg,
        );
        expect(
          wcagContrastRatio(pitchInk, pitchPillBg),
          greaterThanOrEqualTo(4.5),
        );
        expect(pitchInk.computeLuminance(), greaterThan(0.3));

        final slide1 = DeckTemplateComposer.compose(
          format: WorkspaceDeckFormat.slide16x9,
          template: WorkspaceDeckTemplate.titleHero,
          theme: WorkspaceDeckTheme.midnight,
          existingFrames: const [],
          fallbackCenterWorld: Offset.zero,
        );
        final slide2Nodes = DeckTemplateComposer.compose(
          format: WorkspaceDeckFormat.slide16x9,
          template: WorkspaceDeckTemplate.titleHero,
          theme: WorkspaceDeckTheme.midnight,
          existingFrames: [slide1.first],
          fallbackCenterWorld: Offset.zero,
        );
        final slide2Map = {for (final n in slide2Nodes) n.id: n};
        final slide2Badge = slide2Nodes.firstWhere(
          (n) =>
              n.payload is ShapePayload &&
              (n.payload as ShapePayload).label == 'SLIDE 2',
        );
        final slide2Backdrop = NodePainter.resolveBackdropColor(
          slide2Badge,
          slide2Map,
          fallbackCanvasColor: const Color(0xFFFFFFFF),
        );
        expect(
          slide2Backdrop,
          Color(WorkspaceDeckTheme.midnight.backgroundArgb),
        );
        final slide2Shape = slide2Badge.payload as ShapePayload;
        final slide2PillBg = Color.alphaBlend(
          slide2Shape.fill.withValues(
            alpha: slide2Shape.fill.a * slide2Shape.fillOpacity,
          ),
          slide2Backdrop,
        );
        final slide2Ink = ensureWcagTextContrast(
          slide2Shape.labelColor,
          slide2PillBg,
        );
        expect(
          wcagContrastRatio(slide2Ink, slide2PillBg),
          greaterThanOrEqualTo(4.5),
        );
        expect(slide2Ink.computeLuminance(), greaterThan(0.3));
      },
    );

    testWidgets(
      'editing white title on dark Midnight slide keeps text, caret, and selection visible without altering saved color',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final container = ProviderContainer();
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: testApp(
              const CanvasEditorSurface(
                projectId: 'decks-midnight-edit-test',
                services: CanvasEditorServices.embedded,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final pitchSpec = CanvaTemplateCatalog.all.firstWhere(
          (spec) => spec.id == 'pres-pitch-deck',
        );
        final pitchNodes = CanvaTemplateCatalog.compose(
          spec: pitchSpec,
          paletteOverride: CanvaTemplatePalette.midnight,
          existingFrames: const [],
          fallbackCenterWorld: const Offset(400, 300),
        );
        final nodesNotifier = container.read(documentNodesProvider.notifier);
        for (final node in pitchNodes) {
          nodesNotifier.addNode(node);
        }
        final titleNode = pitchNodes.firstWhere((n) => n.type == NodeType.text);
        final originalColor = (titleNode.payload as TextPayload).color;

        // Focus viewport directly on the title node and double-click to edit.
        container
            .read(viewportProvider.notifier)
            .setViewport(
              container
                  .read(viewportProvider)
                  .copyWith(x: 200, y: 120, zoom: 1.0),
            );
        await tester.pumpAndSettle();
        final titleScreenCenter = container
            .read(viewportProvider.notifier)
            .toScreen(titleNode.bounds.center);
        await tester.tapAt(titleScreenCenter);
        await tester.pump(const Duration(milliseconds: 50));
        await tester.tapAt(titleScreenCenter);
        await tester.pumpAndSettle();

        final fieldFinder = find.byKey(
          ValueKey('inline-text-field-${titleNode.id}'),
        );
        expect(fieldFinder, findsOneWidget);
        final field = tester.widget<TextField>(fieldFinder);
        expect(
          wcagContrastRatio(
            field.style!.color!,
            CanvaTemplatePalette.midnight.background,
          ),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          wcagContrastRatio(
            field.cursorColor!,
            CanvaTemplatePalette.midnight.background,
          ),
          greaterThanOrEqualTo(4.5),
        );

        final selectionTheme = tester.widget<TextSelectionTheme>(
          find
              .ancestor(
                of: fieldFinder,
                matching: find.byType(TextSelectionTheme),
              )
              .first,
        );
        expect(selectionTheme.data.selectionColor, isNotNull);
        expect(selectionTheme.data.selectionColor!.a, greaterThan(0.2));

        // Blur/commit preserves original saved text color unchanged.
        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();
        final committed = container
            .read(documentNodesProvider)
            .firstWhere((n) => n.id == titleNode.id);
        expect((committed.payload as TextPayload).color, originalColor);
      },
    );

    testWidgets(
      'CanvasEditorSurface with project header keeps DeckPresentOverlay Edit Slide and Close buttons right-aligned and clickable',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 760);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final container = ProviderContainer();
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: testApp(
              const CanvasEditorSurface(
                projectId: 'decks-header-overlay-hit-test',
                services: CanvasEditorServices(
                  showProjectHeader: true,
                  showLayersByDefault: false,
                  enableAutosave: false,
                  enableCloudSync: false,
                  enableCollaboration: false,
                  enableAiStudio: false,
                  trackVideoObjectUrls: false,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        container.read(workspaceStudioModeProvider.notifier).state =
            WorkspaceStudioMode.decks;
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const ValueKey('decks-studio-format-slide16x9')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('decks-studio-duplicate-slide')),
        );
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const ValueKey('decks-studio-present-button')),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('deck-present-overlay')),
          findsOneWidget,
        );
        // Editor bezel header must not cover or remain active above Present mode.
        expect(find.byKey(const ValueKey('ui-page-header')), findsNothing);

        final editBtn = find.byKey(const ValueKey('deck-present-edit-btn'));
        final closeBtn = find.byKey(const ValueKey('deck-present-close-btn'));
        expect(editBtn, findsOneWidget);
        expect(closeBtn, findsOneWidget);

        // Close button must be anchored near the right edge, not stranded mid-bar.
        final closeRect = tester.getRect(closeBtn);
        expect(closeRect.right, greaterThan(1180.0));
        expect(tester.getRect(editBtn).right, lessThan(closeRect.left));

        // Tapping Close must actually close Present mode.
        await tester.tap(closeBtn);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('deck-present-overlay')),
          findsNothing,
        );

        // Re-open Present mode and verify Edit Slide focuses the slide & closes overlay.
        await tester.tap(
          find.byKey(const ValueKey('decks-studio-present-button')),
        );
        await tester.pumpAndSettle();
        await tester.tap(editBtn);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('deck-present-overlay')),
          findsNothing,
        );
        expect(container.read(selectionProvider), isNotEmpty);
      },
    );

    testWidgets(
      'DeckPresentOverlay supports laser pointer, pen/highlighter ink, spotlight, blackout, slide grid, shortcuts modal, and mobile layout',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 760);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final slide1Group = DeckTemplateComposer.compose(
          format: WorkspaceDeckFormat.slide16x9,
          template: WorkspaceDeckTemplate.titleHero,
          theme: WorkspaceDeckTheme.midnight,
          existingFrames: const [],
          fallbackCenterWorld: Offset.zero,
        );
        final slide1 = slide1Group.first;
        final slide2 = slide1.copyWith(
          id: 'slide-2',
          x: slide1.x + slide1.width + 64,
          payload: (slide1.payload as FramePayload).copyWith(name: 'Slide 2'),
        );
        // Nested child frame inside slide1 must not be treated as a separate slide.
        final nestedChildFrame = CanvasNode(
          id: 'nested-card-frame',
          type: NodeType.frame,
          x: slide1.x + 40,
          y: slide1.y + 40,
          width: 240,
          height: 140,
          parentId: slide1.id,
          payload: FramePayload(name: 'Nested Card'),
        );

        var closed = 0;

        await tester.pumpWidget(
          testApp(
            DeckPresentOverlay(
              allPageNodes: [...slide1Group, nestedChildFrame, slide2],
              slides: [slide1, slide2],
              onFocusOnCanvas: (_) {},
              onClose: () => closed++,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Activate Laser Pointer tool & drag across slide without advancing slide.
        await tester.tap(find.byKey(const ValueKey('deck-present-tool-laser')));
        await tester.pump();
        expect(
          find.byKey(const ValueKey('deck-present-laser-layer')),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const ValueKey('deck-present-laser-color-1')),
        );
        await tester.pump();
        await tester.drag(
          find.byKey(const ValueKey('deck-present-laser-layer')),
          const Offset(80, 40),
        );
        await tester.pump(const Duration(milliseconds: 50));
        expect(find.text('1 / 2'), findsOneWidget);
        // Advance past laser trail lifetime so the ticker stops cleanly before pumpAndSettle.
        await tester.pump(const Duration(milliseconds: 800));
        await tester.pumpAndSettle();

        // 2. Pen annotation + Undo + Clear.
        await tester.tap(find.byKey(const ValueKey('deck-present-tool-pen')));
        await tester.pumpAndSettle();
        await tester.dragFrom(const Offset(500, 320), const Offset(120, 60));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('deck-present-ink-layer')),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const ValueKey('deck-present-ink-undo-btn')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('deck-present-ink-layer')),
          findsNothing,
        );

        // Highlighter + Clear.
        await tester.tap(
          find.byKey(const ValueKey('deck-present-tool-highlighter')),
        );
        await tester.pumpAndSettle();
        await tester.dragFrom(const Offset(480, 300), const Offset(140, 20));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('deck-present-ink-layer')),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const ValueKey('deck-present-ink-clear-btn')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('deck-present-ink-layer')),
          findsNothing,
        );

        // 3. Spotlight Focus mode.
        await tester.tap(
          find.byKey(const ValueKey('deck-present-tool-spotlight')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('deck-present-spotlight-layer')),
          findsOneWidget,
        );

        // 4. Blackout curtain & Resume.
        await tester.tap(
          find.byKey(const ValueKey('deck-present-blackout-btn')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('deck-present-blackout-curtain')),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const ValueKey('deck-present-blackout-resume-btn')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('deck-present-blackout-curtain')),
          findsNothing,
        );

        // 5. Slide Overview Grid jumps directly to slide 2.
        await tester.tap(find.byKey(const ValueKey('deck-present-grid-btn')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('deck-present-grid-modal')),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const ValueKey('deck-present-grid-item-1')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('deck-present-grid-modal')),
          findsNothing,
        );
        expect(find.text('2 / 2'), findsOneWidget);

        // 6. Shortcuts Help modal opens & closes with Escape without closing overlay.
        await tester.tap(find.byKey(const ValueKey('deck-present-help-btn')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('deck-present-help-modal')),
          findsOneWidget,
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('deck-present-help-modal')),
          findsNothing,
        );
        expect(closed, 0);

        // 7. Narrow mobile viewport renders cleanly without overflow and keeps Close clickable.
        tester.view.physicalSize = const Size(390, 844);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(
          find.byKey(const ValueKey('deck-present-edit-btn')),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const ValueKey('deck-present-close-btn')));
        await tester.pumpAndSettle();
        expect(closed, 1);
      },
    );

    test(
      'FramePayload speakerNotes round-trip and DeckTemplateComposer reorder, delete, theme apply, magic resize, and safe-zone guides work cleanly',
      () {
        var seq = 0;
        String nextId() => 'suite-${++seq}';

        final raw = FramePayload(
          name: 'Pitch Cover',
          speakerNotes: 'Introduce company mission in 30 seconds.',
        );
        final restored = FramePayload.fromJson(raw.toJson());
        expect(restored.speakerNotes, raw.speakerNotes);
        expect(restored.clone().speakerNotes, raw.speakerNotes);

        final slide1Group = DeckTemplateComposer.compose(
          format: WorkspaceDeckFormat.slide16x9,
          template: WorkspaceDeckTemplate.titleHero,
          theme: WorkspaceDeckTheme.midnight,
          existingFrames: const [],
          fallbackCenterWorld: Offset.zero,
          generateId: nextId,
        );
        final slide2Group = DeckTemplateComposer.compose(
          format: WorkspaceDeckFormat.slide16x9,
          template: WorkspaceDeckTemplate.metricDashboard,
          theme: WorkspaceDeckTheme.midnight,
          existingFrames: [slide1Group.first],
          fallbackCenterWorld: Offset.zero,
          generateId: nextId,
        );
        final slide1 = slide1Group.first;
        final slide2 = slide2Group.first;
        final allNodes = [...slide1Group, ...slide2Group];

        // Reorder [slide2, slide1] moves slide2 left and shifts children with it.
        final reorderMoves = DeckTemplateComposer.computeReorderMoves(
          allNodes,
          [slide2.id, slide1.id],
        );
        expect(reorderMoves, isNotEmpty);
        final movedSlide2 = reorderMoves.firstWhere((n) => n.id == slide2.id);
        final movedSlide1 = reorderMoves.firstWhere((n) => n.id == slide1.id);
        expect(movedSlide2.x, lessThan(movedSlide1.x));

        // Apply Clean Paper theme to all slides with WCAG AA contrast.
        final themeMoves = DeckTemplateComposer.buildThemeApplyMoves(
          targetFrames: [slide1, slide2],
          pageNodes: allNodes,
          theme: WorkspaceDeckTheme.paper,
        );
        final rethemedFrame = themeMoves.firstWhere((n) => n.id == slide1.id);
        expect(
          (rethemedFrame.payload as FramePayload).background,
          Color(WorkspaceDeckTheme.paper.backgroundArgb),
        );
        for (final updated in themeMoves.where(
          (n) => n.payload is TextPayload,
        )) {
          final text = updated.payload as TextPayload;
          expect(
            wcagContrastRatio(
              text.color,
              Color(WorkspaceDeckTheme.paper.backgroundArgb),
            ),
            greaterThanOrEqualTo(4.5),
          );
        }

        // Magic Resize slide1 from 16:9 (960x540) to Social Square (540x540)
        // shifts slide2 cleanly so frames remain separated by slideGap.
        final resizeMoves = DeckTemplateComposer.buildMagicResizeMoves(
          targetFrame: slide1,
          pageNodes: allNodes,
          targetFormat: WorkspaceDeckFormat.socialSquare,
        );
        final resized1 = resizeMoves.firstWhere((n) => n.id == slide1.id);
        final shifted2 = resizeMoves.firstWhere((n) => n.id == slide2.id);
        expect(resized1.width, 540.0);
        expect(resized1.height, 540.0);
        expect(
          shifted2.x,
          resized1.x + resized1.width + DeckTemplateComposer.slideGap,
        );

        // Safe-zone guide toggle sets & clears layoutGuides.
        final guideOnMoves = DeckTemplateComposer.buildToggleSafeZoneMoves(
          targetFrames: [slide1],
          enable: true,
        );
        expect(
          DeckTemplateComposer.hasSafeZoneGuide(guideOnMoves.first),
          isTrue,
        );
        final guideOffMoves = DeckTemplateComposer.buildToggleSafeZoneMoves(
          targetFrames: guideOnMoves,
          enable: false,
        );
        expect(
          DeckTemplateComposer.hasSafeZoneGuide(guideOffMoves.first),
          isFalse,
        );

        // Delete subtree collects frame and all children.
        final deleteIds = DeckTemplateComposer.buildDeleteSlideIds(
          slide1,
          allNodes,
        );
        expect(deleteIds.length, slide1Group.length);
        expect(deleteIds, contains(slide1.id));
      },
    );

    test(
      'DeckExportService rasterizes multi-slide deck and builds multi-page PDF and PNG ZIP archive',
      () async {
        var seq = 0;
        String nextId() => 'exp-${++seq}';
        final slide1Group = DeckTemplateComposer.compose(
          format: WorkspaceDeckFormat.slide16x9,
          template: WorkspaceDeckTemplate.titleHero,
          theme: WorkspaceDeckTheme.midnight,
          existingFrames: const [],
          fallbackCenterWorld: Offset.zero,
          generateId: nextId,
        );
        final slide2Group = DeckTemplateComposer.compose(
          format: WorkspaceDeckFormat.socialSquare,
          template: WorkspaceDeckTemplate.quotePoster,
          theme: WorkspaceDeckTheme.paper,
          existingFrames: [slide1Group.first],
          fallbackCenterWorld: Offset.zero,
          generateId: nextId,
        );
        final allNodes = [...slide1Group, ...slide2Group];

        final rasterized = await DeckExportService.rasterizeDeck(
          allPageNodes: allNodes,
          renderTokens: CanvasRenderTokens.dark,
          pixelRatio: 0.5,
        );
        expect(rasterized.length, 2);
        for (final slide in rasterized) {
          // PNG magic signature
          expect(slide.pngBytes.take(4).toList(), [0x89, 0x50, 0x4E, 0x47]);
        }

        final pdfBytes = await DeckExportService.exportDeckPdfFromSlideImages(
          rasterized,
        );
        expect(String.fromCharCodes(pdfBytes.take(5)), '%PDF-');
        expect(pdfBytes.length, greaterThan(500));

        final zipBytes = DeckExportService.exportDeckPngZipFromSlideImages(
          rasterized,
        );
        final decoded = ZipDecoder().decodeBytes(zipBytes);
        expect(decoded.files.length, 2);
        expect(decoded.files[0].name, startsWith('01-'));
        expect(decoded.files[0].name, endsWith('.png'));
        expect(decoded.files[1].name, startsWith('02-'));
      },
    );

    testWidgets(
      'Decks workflow inside CanvasEditorSurface supports slide sorter, speaker notes + Present drawer, theme apply, magic resize, safe-zone guides, and mobile layout',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final container = ProviderContainer();
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: testApp(
              const CanvasEditorSurface(
                projectId: 'decks-full-suite-test',
                services: CanvasEditorServices(
                  showProjectHeader: false,
                  showLayersByDefault: false,
                  enableAutosave: false,
                  enableCloudSync: false,
                  enableCollaboration: false,
                  enableAiStudio: false,
                  trackVideoObjectUrls: false,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        container.read(workspaceStudioModeProvider.notifier).state =
            WorkspaceStudioMode.decks;
        await tester.pumpAndSettle();

        // Insert a slide and open Slide Sorter filmstrip.
        await tester.tap(
          find.byKey(const ValueKey('decks-studio-format-slide16x9')),
        );
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const ValueKey('decks-studio-sorter-toggle')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('decks-slide-sorter-strip')),
          findsOneWidget,
        );

        // Add a matching slide directly from the sorter strip.
        await tester.tap(
          find.byKey(const ValueKey('decks-sorter-add-slide-btn')),
        );
        await tester.pumpAndSettle();
        expect(find.text('2 slides'), findsOneWidget);

        // Reorder slide 0 -> right.
        await tester.tap(
          find.byKey(const ValueKey('decks-sorter-move-right-0')),
        );
        await tester.pumpAndSettle();
        final sortedAfterMove = DeckTemplateComposer.sortedSlideFrames(
          container.read(documentNodesProvider),
        );
        expect(
          (sortedAfterMove.first.payload as FramePayload).name,
          contains('#2'),
        );

        // Rename slide 0.
        await tester.tap(find.byKey(const ValueKey('decks-sorter-rename-0')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const ValueKey('decks-rename-slide-input')),
          'Opening Cover',
        );
        await tester.tap(
          find.byKey(const ValueKey('decks-rename-slide-confirm')),
        );
        await tester.pumpAndSettle();
        expect(find.text('Opening Cover'), findsWidgets);

        // Open Speaker Notes drawer and write notes for the active slide.
        await tester.tap(
          find.byKey(const ValueKey('decks-studio-notes-toggle')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('decks-speaker-notes-drawer')),
          findsOneWidget,
        );
        await tester.enterText(
          find.byKey(const ValueKey('decks-speaker-notes-input')),
          'Highlight quarterly traction first.',
        );
        await tester.pumpAndSettle();

        // Apply Clean Paper theme to all slides.
        container.read(workspaceDeckThemeProvider.notifier).state =
            WorkspaceDeckTheme.paper;
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('decks-studio-apply-theme-btn')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('decks-studio-apply-theme-all')),
        );
        await tester.pumpAndSettle();
        final slidesAfterTheme = DeckTemplateComposer.sortedSlideFrames(
          container.read(documentNodesProvider),
        );
        expect(
          (slidesAfterTheme.first.payload as FramePayload).background,
          Color(WorkspaceDeckTheme.paper.backgroundArgb),
        );

        // Magic Resize selected slide to Social Square (1:1).
        await tester.tap(find.byKey(const ValueKey('decks-studio-resize-btn')));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('decks-studio-resize-socialSquare')),
        );
        await tester.pumpAndSettle();
        final resizedSlide = DeckTemplateComposer.sortedSlideFrames(
          container.read(documentNodesProvider),
        ).first;
        expect(resizedSlide.width, 540.0);
        expect(resizedSlide.height, 540.0);

        // Toggle Safe-Zone guides on.
        await tester.tap(
          find.byKey(const ValueKey('decks-studio-safezone-btn')),
        );
        await tester.pumpAndSettle();
        expect(
          DeckTemplateComposer.hasSafeZoneGuide(
            DeckTemplateComposer.sortedSlideFrames(
              container.read(documentNodesProvider),
            ).first,
          ),
          isTrue,
        );

        // Launch Present mode and verify Speaker Notes panel shows saved notes.
        await tester.tap(
          find.byKey(const ValueKey('decks-studio-present-button')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('deck-present-notes-btn')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('deck-present-notes-panel')),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('deck-present-notes-panel')),
            matching: find.text('Highlight quarterly traction first.'),
          ),
          findsOneWidget,
        );

        // Close Present mode, collapse left Layers rail, and verify narrow mobile viewport has zero overflow.
        await tester.tap(find.byKey(const ValueKey('deck-present-close-btn')));
        await tester.pumpAndSettle();
        final layersToggle = find.byKey(
          const ValueKey('canvas-panel-toggle-layers'),
        );
        if (layersToggle.evaluate().isNotEmpty) {
          await tester.tap(layersToggle);
          await tester.pumpAndSettle();
        }
        tester.view.physicalSize = const Size(390, 844);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // Delete slide 1 from sorter strip (scrolling it into view on mobile).
        final deleteSlide1 = find.byKey(
          const ValueKey('decks-sorter-delete-1'),
        );
        await tester.ensureVisible(deleteSlide1);
        await tester.pumpAndSettle();
        await tester.tap(deleteSlide1);
        await tester.pumpAndSettle();
        expect(
          DeckTemplateComposer.sortedSlideFrames(
            container.read(documentNodesProvider),
          ).length,
          1,
        );
      },
    );
  });

  group('Advanced Decks: PPTX Export, Transitions/Builds, Presenter Console', () {
    test(
      'CanvasNode.deckBuildStep and FramePayload.deckTransition round-trip JSON and copy cleanly',
      () {
        final node = CanvasNode(
          id: 'b1',
          type: NodeType.text,
          x: 20,
          y: 30,
          width: 120,
          height: 40,
          deckBuildStep: 3,
          payload: TextPayload(text: 'Point 3'),
        );
        final decodedNode = CanvasNode.fromJson(node.toJson());
        expect(decodedNode.deckBuildStep, 3);
        expect(decodedNode.copyWith(deckBuildStep: 1).deckBuildStep, 1);

        final defaultNodeJson = CanvasNode(
          id: 'b0',
          type: NodeType.text,
          x: 0,
          y: 0,
          width: 100,
          height: 30,
          payload: TextPayload(text: 'Immediate'),
        ).toJson();
        expect(defaultNodeJson.containsKey('deckBuildStep'), isFalse);

        final frame = FramePayload(
          name: 'Slide 1',
          deckTransition: DeckSlideTransition.zoom,
          speakerNotes: 'Open with the KPI story.',
        );
        final decodedFrame = FramePayload.fromJson(frame.toJson());
        expect(decodedFrame.deckTransition, DeckSlideTransition.zoom);
        expect(decodedFrame.clone().deckTransition, DeckSlideTransition.zoom);
        expect(
          decodedFrame
              .copyWith(deckTransition: DeckSlideTransition.fade)
              .deckTransition,
          DeckSlideTransition.fade,
        );
      },
    );

    test(
      'DeckExportService.exportDeckPptx builds valid OpenXML with notes, transitions, and editable shapes that round-trip via PptxEditableImporter',
      () async {
        final frameId = 'slide-1';
        final slideFrame = CanvasNode(
          id: frameId,
          type: NodeType.frame,
          x: 0,
          y: 0,
          width: 960,
          height: 540,
          zIndex: 0,
          payload: FramePayload(
            name: 'Opening Slide',
            background: const Color(0xFF0F172A),
            speakerNotes: 'Emphasize 3x conversion growth.',
            deckTransition: DeckSlideTransition.fade,
          ),
        );
        final titleNode = CanvasNode(
          id: 'title-1',
          parentId: frameId,
          type: NodeType.text,
          x: 80,
          y: 90,
          width: 600,
          height: 70,
          zIndex: 1,
          deckBuildStep: 1,
          payload: TextPayload(
            text: 'Series A Growth Plan',
            fontSize: 36,
            color: const Color(0xFFFFFFFF),
            fontWeight: FontWeight.w700,
          ),
        );
        final badgeNode = CanvasNode(
          id: 'shape-1',
          parentId: frameId,
          type: NodeType.rectangle,
          x: 80,
          y: 200,
          width: 240,
          height: 56,
          zIndex: 2,
          payload: ShapePayload(
            fill: const Color(0xFF38BDF8),
            label: 'KEY METRIC',
            labelColor: const Color(0xFF0F172A),
            cornerRadius: 12,
          ),
        );
        final stickyNode = CanvasNode(
          id: 'sticky-1',
          parentId: frameId,
          type: NodeType.stickyNote,
          x: 360,
          y: 200,
          width: 200,
          height: 140,
          zIndex: 3,
          payload: StickyNotePayload(text: 'Focus on Enterprise retention'),
        );
        final arrowNode = CanvasNode(
          id: 'arrow-1',
          parentId: frameId,
          type: NodeType.arrow,
          x: 80,
          y: 300,
          width: 180,
          height: 4,
          zIndex: 4,
          payload: ShapePayload(
            stroke: const Color(0xFF38BDF8),
            strokeWidth: 3,
          ),
        );

        final pptxBytes = await DeckExportService.exportDeckPptx(
          allPageNodes: [
            slideFrame,
            titleNode,
            badgeNode,
            stickyNode,
            arrowNode,
          ],
          renderTokens: CanvasRenderTokens.light,
        );

        final archive = ZipDecoder().decodeBytes(pptxBytes);
        final filesByName = {for (final f in archive) f.name: f};
        expect(filesByName.containsKey('[Content_Types].xml'), isTrue);
        expect(filesByName.containsKey('ppt/presentation.xml'), isTrue);
        expect(filesByName.containsKey('ppt/slides/slide1.xml'), isTrue);
        expect(
          filesByName.containsKey('ppt/notesSlides/notesSlide1.xml'),
          isTrue,
        );

        final slideXml = utf8.decode(
          filesByName['ppt/slides/slide1.xml']!.content as List<int>,
        );
        expect(slideXml, contains('Series A Growth Plan'));
        expect(slideXml, contains('KEY METRIC'));
        expect(slideXml, contains('Focus on Enterprise retention'));
        expect(slideXml, contains('<p:transition'));
        expect(slideXml, contains('<p:fade/>'));

        final notesXml = utf8.decode(
          filesByName['ppt/notesSlides/notesSlide1.xml']!.content as List<int>,
        );
        expect(notesXml, contains('Emphasize 3x conversion growth.'));

        // Verify the generated .pptx cleanly round-trips through PptxEditableImporter.
        final reimported = PptxEditableImporter.tryImport(pptxBytes);
        expect(reimported, isNotNull);
        expect(
          reimported!.nodes.where((n) => n.type == NodeType.frame),
          hasLength(1),
        );
        expect(
          reimported.nodes.any(
            (n) =>
                (n.payload is TextPayload &&
                    (n.payload as TextPayload).text.contains(
                      'Series A Growth Plan',
                    )) ||
                (n.payload is ShapePayload &&
                    (n.payload as ShapePayload).label.contains(
                      'Series A Growth Plan',
                    )),
          ),
          isTrue,
        );
      },
    );

    test(
      'DeckTemplateComposer auto-sequences click builds and updates slide transitions',
      () {
        final frame = CanvasNode(
          id: 's1',
          type: NodeType.frame,
          x: 0,
          y: 0,
          width: 960,
          height: 540,
          payload: FramePayload(name: 'Slide 1'),
        );
        final bottom = CanvasNode(
          id: 'bottom',
          parentId: 's1',
          type: NodeType.text,
          x: 80,
          y: 300,
          width: 200,
          height: 40,
          payload: TextPayload(text: 'Second'),
        );
        final top = CanvasNode(
          id: 'top',
          parentId: 's1',
          type: NodeType.text,
          x: 80,
          y: 80,
          width: 200,
          height: 40,
          payload: TextPayload(text: 'First'),
        );
        final all = [frame, bottom, top];

        final transitionMoves = DeckTemplateComposer.buildSlideTransitionMoves(
          targetFrames: [frame],
          transition: DeckSlideTransition.zoom,
        );
        expect(transitionMoves, hasLength(1));
        expect(
          (transitionMoves.first.payload as FramePayload).deckTransition,
          DeckSlideTransition.zoom,
        );

        final buildMoves = DeckTemplateComposer.buildAutoSequenceSteps(
          slideFrame: frame,
          pageNodes: all,
        );
        final byId = {for (final n in buildMoves) n.id: n};
        expect(byId['top']!.deckBuildStep, 1);
        expect(byId['bottom']!.deckBuildStep, 2);

        final updatedAll = [frame, byId['bottom']!, byId['top']!];
        expect(DeckTemplateComposer.maxBuildStepForSlide(frame, updatedAll), 2);
      },
    );

    testWidgets(
      'DeckPresentOverlay steps through click-build elements and toggles Presenter Console cleanly on desktop & mobile',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 760);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final s1 = CanvasNode(
          id: 'slide-1',
          type: NodeType.frame,
          x: 0,
          y: 0,
          width: 960,
          height: 540,
          payload: FramePayload(
            name: 'Intro',
            speakerNotes: 'Pause after step 1 before advancing.',
            deckTransition: DeckSlideTransition.fade,
          ),
        );
        final s1Base = CanvasNode(
          id: 's1-base',
          parentId: 'slide-1',
          type: NodeType.text,
          x: 80,
          y: 80,
          width: 320,
          height: 48,
          deckBuildStep: 0,
          payload: TextPayload(text: 'Immediate Header'),
        );
        final s1Step1 = CanvasNode(
          id: 's1-step1',
          parentId: 'slide-1',
          type: NodeType.text,
          x: 80,
          y: 160,
          width: 320,
          height: 48,
          deckBuildStep: 1,
          payload: TextPayload(text: 'Reveal Point 1'),
        );
        final s2 = CanvasNode(
          id: 'slide-2',
          type: NodeType.frame,
          x: 1120,
          y: 0,
          width: 960,
          height: 540,
          payload: FramePayload(
            name: 'Next Up',
            deckTransition: DeckSlideTransition.zoom,
          ),
        );

        await tester.pumpWidget(
          testApp(
            DeckPresentOverlay(
              allPageNodes: [s1, s1Base, s1Step1, s2],
              slides: [s1, s2],
              initialIndex: 0,
              onClose: () {},
              onFocusOnCanvas: (_) {},
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Starts on slide 1 step 0/1: slide counter reads '1 / 2' and step badge 'Step 0/1'.
        expect(find.text('1 / 2'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('deck-present-step-counter')),
          findsOneWidget,
        );
        expect(find.text('Step 0/1'), findsOneWidget);

        // Next advances build step 0 -> 1 on slide 1 before changing slides.
        await tester.tap(find.byKey(const ValueKey('deck-present-next-btn')));
        await tester.pumpAndSettle();
        expect(find.text('1 / 2'), findsOneWidget);
        expect(find.text('Step 1/1'), findsOneWidget);

        // Next again moves to slide 2.
        await tester.tap(find.byKey(const ValueKey('deck-present-next-btn')));
        await tester.pumpAndSettle();
        expect(find.text('2 / 2'), findsOneWidget);

        // Previous moves back to slide 1 (restoring its final build step 1).
        await tester.tap(find.byKey(const ValueKey('deck-present-prev-btn')));
        await tester.pumpAndSettle();
        expect(find.text('1 / 2'), findsOneWidget);
        expect(find.text('Step 1/1'), findsOneWidget);

        // Toggle Presenter Console and verify Next Preview + Notes Font controls work.
        await tester.tap(
          find.byKey(const ValueKey('deck-present-console-btn')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('deck-present-console-panel')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('deck-present-next-preview')),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('deck-present-console-panel')),
            matching: find.text('Pause after step 1 before advancing.'),
          ),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const ValueKey('deck-present-notes-font-inc')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('deck-present-notes-font-dec')),
        );
        await tester.pumpAndSettle();

        // Mobile viewport with Presenter Console open renders without overflow.
        tester.view.physicalSize = const Size(390, 844);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'CanvasEditorSurface transition & click-build controls update slide transition and sorter step badges',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 760);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final container = ProviderContainer();
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: testApp(
              const CanvasEditorSurface(
                projectId: 'decks-advanced-controls-test',
                services: CanvasEditorServices(
                  showProjectHeader: false,
                  showLayersByDefault: false,
                  enableAutosave: false,
                  enableCloudSync: false,
                  enableCollaboration: false,
                  enableAiStudio: false,
                  trackVideoObjectUrls: false,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        container.read(workspaceStudioModeProvider.notifier).state =
            WorkspaceStudioMode.decks;
        await tester.pumpAndSettle();

        // Insert a Hero slide and open Slide Sorter strip.
        await tester.tap(
          find.byKey(const ValueKey('decks-studio-format-slide16x9')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('decks-studio-sorter-toggle')),
        );
        await tester.pumpAndSettle();

        // Change slide transition to Zoom.
        await tester.tap(
          find.byKey(const ValueKey('decks-studio-transition-btn')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('decks-studio-transition-zoom')),
        );
        await tester.pumpAndSettle();

        final slideAfterTransition = DeckTemplateComposer.sortedSlideFrames(
          container.read(documentNodesProvider),
        ).first;
        expect(
          (slideAfterTransition.payload as FramePayload).deckTransition,
          DeckSlideTransition.zoom,
        );

        // Auto-sequence click builds on the slide and verify step badge updates.
        await tester.tap(
          find.byKey(const ValueKey('decks-studio-build-step-btn')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('decks-studio-build-auto')));
        await tester.pumpAndSettle();

        final maxStep = DeckTemplateComposer.maxBuildStepForSlide(
          slideAfterTransition,
          container.read(documentNodesProvider),
        );
        expect(maxStep, greaterThan(0));
        expect(find.text('$maxStep steps'), findsOneWidget);
      },
    );

    testWidgets(
      'CanvasEditorSurface direct Import PPTX opens external PowerPoint slides immediately as editable Decks & Canva boards',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 760);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final container = ProviderContainer();
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: testApp(
              const CanvasEditorSurface(
                projectId: 'decks-pptx-direct-import-test',
                services: CanvasEditorServices(
                  showProjectHeader: false,
                  showLayersByDefault: false,
                  enableAutosave: false,
                  enableCloudSync: false,
                  enableCollaboration: false,
                  enableAiStudio: false,
                  trackVideoObjectUrls: false,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        container.read(workspaceStudioModeProvider.notifier).state =
            WorkspaceStudioMode.decks;
        await tester.pumpAndSettle();

        // Direct Import PPTX button is visible right inside the Decks toolbar.
        expect(
          find.byKey(const ValueKey('decks-studio-import-pptx-btn')),
          findsOneWidget,
        );

        // Export a 2-slide deck with dark background, transition, speaker notes, and editable text/shapes,
        // then import it directly onto the active Decks & Canva board!
        final s1Frame = CanvasNode(
          id: 'src-s1',
          type: NodeType.frame,
          x: 0,
          y: 0,
          width: 960,
          height: 540,
          payload: FramePayload(
            name: 'External Cover',
            background: const Color(0xFF0F172A),
            speakerNotes: 'Introduce Q4 goals here.',
            deckTransition: DeckSlideTransition.fade,
          ),
        );
        final s1Title = CanvasNode(
          id: 'src-s1-title',
          parentId: 'src-s1',
          type: NodeType.text,
          x: 80,
          y: 90,
          width: 600,
          height: 80,
          payload: TextPayload(
            text: 'Imported Headline',
            fontSize: 34,
            color: const Color(0xFFFFFFFF),
            fontWeight: FontWeight.w700,
          ),
        );
        final s2Frame = CanvasNode(
          id: 'src-s2',
          type: NodeType.frame,
          x: 1024,
          y: 0,
          width: 960,
          height: 540,
          payload: FramePayload(
            name: 'External Metrics',
            background: const Color(0xFFFFFFFF),
            deckTransition: DeckSlideTransition.zoom,
          ),
        );
        final s2Card = CanvasNode(
          id: 'src-s2-card',
          parentId: 'src-s2',
          type: NodeType.rectangle,
          x: 1104,
          y: 120,
          width: 280,
          height: 120,
          payload: ShapePayload(
            fill: const Color(0xFF2563EB),
            label: '99.9% Uptime',
          ),
        );
        final pptxBytes = await DeckExportService.exportDeckPptx(
          allPageNodes: [s1Frame, s1Title, s2Frame, s2Card],
          renderTokens: CanvasRenderTokens.light,
        );

        final dynamic state = tester.state(find.byType(CanvasEditorSurface));
        await (state.debugImportPowerPointToDeck(
              pptxBytes,
              'external-deck.pptx',
            )
            as Future<void>);
        await tester.pumpAndSettle();

        final nodes = container.read(documentNodesProvider);
        final importedFrames = DeckTemplateComposer.sortedSlideFrames(nodes);
        expect(importedFrames, hasLength(2));
        // Arranged horizontally along the Decks row (non-overlapping).
        expect(importedFrames[1].x, greaterThan(importedFrames[0].x));
        expect(importedFrames[1].y, importedFrames[0].y);
        // Preserves background, speaker notes, transition, and editable text!
        final firstPayload = importedFrames[0].payload as FramePayload;
        expect(firstPayload.background, const Color(0xFF0F172A));
        expect(firstPayload.deckTransition, DeckSlideTransition.fade);
        expect(firstPayload.speakerNotes, 'Introduce Q4 goals here.');
        expect(
          nodes.any(
            (n) =>
                n.type == NodeType.text &&
                (n.payload as TextPayload).text.contains('Imported Headline'),
          ),
          isTrue,
        );
        // Slide Sorter opens automatically and displays the imported slides ready for editing.
        expect(
          find.byKey(const ValueKey('decks-slide-sorter-strip')),
          findsOneWidget,
        );
        expect(find.text('2 slides'), findsOneWidget);
      },
    );
  });
}
