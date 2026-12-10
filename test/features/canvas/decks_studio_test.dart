import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/domain/deck_template_composer.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_services.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_surface.dart';
import 'package:varian/features/canvas/presentation/widgets/deck_present_overlay.dart';
import 'package:varian/features/canvas/presentation/widgets/upcoming_studio_views.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/workspace_studio_provider.dart';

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

        await tester.tap(
          find.byKey(const ValueKey('decks-studio-template-chip')),
        );
        await tester.pumpAndSettle();
        expect(
          container.read(workspaceDeckTemplateProvider),
          WorkspaceDeckTemplate.twoColumnSplit,
        );

        await tester.tap(find.byKey(const ValueKey('decks-studio-theme-chip')));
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

        await tester.tap(
          find.byKey(const ValueKey('workspace-studio-tab-decks')),
        );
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
  });
}
