import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/domain/dev_framework_codegen.dart';
import 'package:varian/features/canvas/domain/motion_timeline_engine.dart';
import 'package:varian/features/canvas/presentation/dialogs/frame_preset_dialog.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_services.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_surface.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_empty_context_menu.dart';
import 'package:varian/features/canvas/state/design_token_provider.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/selection_provider.dart';
import 'package:varian/features/canvas/state/stacki_preview_provider.dart';
import 'package:varian/features/canvas/state/workspace_studio_provider.dart';

import '../../test_app.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  Future<ProviderContainer> pumpAtelierSurface(
    WidgetTester tester, {
    List<CanvasNode> nodes = const [],
    bool enableAi = true,
  }) async {
    tester.view.physicalSize = const Size(1920, 1280);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(documentNodesProvider.notifier).setNodes(nodes);
    container.read(workspaceStudioModeProvider.notifier).state =
        WorkspaceStudioMode.atelier;
    container.read(stackiInteractModeProvider.notifier).state = true;

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: testApp(
          CanvasEditorSurface(
            projectId: 'atelier-landing-parity-test',
            services: CanvasEditorServices(
              showProjectHeader: true,
              showLayersByDefault: false,
              enableAutosave: false,
              enableCloudSync: false,
              enableCollaboration: false,
              enableAiStudio: enableAi,
              trackVideoObjectUrls: false,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return container;
  }

  Future<void> scrollAndTapPaletteTile(
    WidgetTester tester,
    Key tileKey, {
    bool layoutsTab = false,
  }) async {
    if (find.byKey(const ValueKey('stacki-insert-search')).evaluate().isEmpty) {
      await tester.tap(
        find.byKey(const ValueKey('canvas-toolbar-launcher-button')),
      );
      await tester.pumpAndSettle();
    }
    final tabKey = ValueKey(
      layoutsTab ? 'stacki-insert-tab-layouts' : 'stacki-insert-tab-elements',
    );
    if (find.byKey(tabKey).evaluate().isNotEmpty) {
      await tester.tap(find.byKey(tabKey));
      await tester.pumpAndSettle();
    }
    final finder = find.byKey(tileKey);
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'Every Elements & Layouts tile in Insert Element palette spawns cleanly inside active Page without overlap',
    (tester) async {
      final container = await pumpAtelierSurface(tester);

      // Open the Atelier '+' Insert element palette.
      await tester.tap(
        find.byKey(const ValueKey('canvas-toolbar-launcher-button')),
      );
      await tester.pumpAndSettle();

      // Switch to Layouts tab and seed Page structure (Body -> Header + Main).
      await scrollAndTapPaletteTile(
        tester,
        ValueKey(
          'stacki-insert-tile-${CanvasEmptyContextAction.insertPageStructure.name}',
        ),
        layoutsTab: true,
      );
      var nodes = container.read(documentNodesProvider);
      final body = nodes.lastWhere((n) => n.name == 'Body');
      final mainFrame = nodes.lastWhere((n) => n.name == 'Main');
      expect(body.parentId, isNull);
      expect(mainFrame.parentId, body.id);

      // Select Main so inserted page elements land inside Main dropzone.
      container.read(selectionProvider.notifier).select(mainFrame.id);
      await tester.pumpAndSettle();

      // Test Layouts -> Sections (Navbar, Hero Section, Feature Grid, Footer Section) stack without colliding.
      for (final layoutAction in const [
        CanvasEmptyContextAction.insertNavbarSection,
        CanvasEmptyContextAction.insertHeroSection,
        CanvasEmptyContextAction.insertFeatureGridSection,
        CanvasEmptyContextAction.insertFooterSection,
        CanvasEmptyContextAction.addHeaderBlock,
        CanvasEmptyContextAction.addMainBlock,
        CanvasEmptyContextAction.addFooterBlock,
      ]) {
        container.read(selectionProvider.notifier).select(mainFrame.id);
        await tester.pumpAndSettle();
        await scrollAndTapPaletteTile(
          tester,
          ValueKey('stacki-insert-tile-${layoutAction.name}'),
          layoutsTab: true,
        );
      }

      nodes = container.read(documentNodesProvider);
      final navbar = nodes.firstWhere((n) => n.name == 'Navbar');
      final hero = nodes.firstWhere((n) => n.name == 'Hero Section');
      final featureGrid = nodes.firstWhere((n) => n.name == 'Feature Grid');
      final footer = nodes.firstWhere((n) => n.name == 'Footer');
      expect(hero.y, greaterThan(navbar.y));
      expect(featureGrid.y, greaterThan(hero.y));
      expect(footer.y, greaterThan(featureGrid.y));

      // Test Starter flowchart layout preset as well (spawns nodes + edges safely).
      await scrollAndTapPaletteTile(
        tester,
        ValueKey(
          'stacki-insert-tile-${CanvasEmptyContextAction.insertFlowchartTemplate.name}',
        ),
        layoutsTab: true,
      );
      expect(
        container.read(documentNodesProvider).length,
        greaterThan(nodes.length),
      );

      // Switch to Elements tab and verify ALL 44 element tiles insert real nodes cleanly.
      if (find
          .byKey(const ValueKey('stacki-insert-search'))
          .evaluate()
          .isEmpty) {
        await tester.tap(
          find.byKey(const ValueKey('canvas-toolbar-launcher-button')),
        );
        await tester.pumpAndSettle();
      }
      await tester.tap(
        find.byKey(const ValueKey('stacki-insert-tab-elements')),
      );
      await tester.pumpAndSettle();

      // Test 'Add a section with AI' button activates AI panel cleanly.
      await tester.tap(find.byKey(const ValueKey('atelier-ai-section')));
      await tester.pumpAndSettle();

      const elementActions = <CanvasEmptyContextAction>[
        CanvasEmptyContextAction.addBox,
        CanvasEmptyContextAction.addQuickStack,
        CanvasEmptyContextAction.addPageSlot,
        CanvasEmptyContextAction.addHeading,
        CanvasEmptyContextAction.addText,
        CanvasEmptyContextAction.addParagraph,
        CanvasEmptyContextAction.addBlockQuote,
        CanvasEmptyContextAction.addRichText,
        CanvasEmptyContextAction.addLinkBlock,
        CanvasEmptyContextAction.addTextLink,
        CanvasEmptyContextAction.addButton,
        CanvasEmptyContextAction.addForm,
        CanvasEmptyContextAction.addTextInput,
        CanvasEmptyContextAction.addTextarea,
        CanvasEmptyContextAction.addSelect,
        CanvasEmptyContextAction.addTabs,
        CanvasEmptyContextAction.addDropdown,
        CanvasEmptyContextAction.addModal,
        CanvasEmptyContextAction.addCollectionList,
        CanvasEmptyContextAction.addSection,
        CanvasEmptyContextAction.addLinkCard,
        CanvasEmptyContextAction.addImage,
        CanvasEmptyContextAction.addVideo,
        CanvasEmptyContextAction.addAudio,
        CanvasEmptyContextAction.addMap,
        CanvasEmptyContextAction.addEmbed,
        CanvasEmptyContextAction.addTableGrid,
        CanvasEmptyContextAction.addChart,
        CanvasEmptyContextAction.addDrawingPaper,
        CanvasEmptyContextAction.addColorSwatch,
        CanvasEmptyContextAction.addFileCard,
        CanvasEmptyContextAction.addFrame,
        CanvasEmptyContextAction.addRectangle,
        CanvasEmptyContextAction.addEllipse,
        CanvasEmptyContextAction.addDiamond,
        CanvasEmptyContextAction.addCylinder,
        CanvasEmptyContextAction.addDiagramShape,
        CanvasEmptyContextAction.addMoodboard,
        CanvasEmptyContextAction.addColumnContainer,
        CanvasEmptyContextAction.addDocument,
        CanvasEmptyContextAction.addStickyNote,
        CanvasEmptyContextAction.addTodoList,
        CanvasEmptyContextAction.addCodeBlock,
        CanvasEmptyContextAction.addMathNode,
      ];

      for (final action in elementActions) {
        container.read(selectionProvider.notifier).select(mainFrame.id);
        await tester.pumpAndSettle();
        final beforeCount = container.read(documentNodesProvider).length;
        await scrollAndTapPaletteTile(
          tester,
          ValueKey('stacki-insert-tile-${action.name}'),
        );

        if (action == CanvasEmptyContextAction.addFrame) {
          // Pick the first preset inside FramePresetDialog.
          final presetDialog = find.byType(FramePresetDialog);
          expect(presetDialog, findsOneWidget);
          final firstPresetBtn = find.descendant(
            of: presetDialog,
            matching: find.textContaining('iPhone'),
          );
          if (firstPresetBtn.evaluate().isNotEmpty) {
            await tester.tap(firstPresetBtn.first);
            await tester.pumpAndSettle();
          } else {
            await tester.tapAt(const Offset(5, 5));
            await tester.pumpAndSettle();
          }
        }

        final afterCount = container.read(documentNodesProvider).length;
        expect(
          afterCount,
          greaterThan(beforeCount),
          reason: 'Expected ${action.name} to spawn element on page',
        );
      }

      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Full UI/UX Landing Page built with Elements & Layouts works across Style, Settings, Interactions, and HTML/CSS export',
    (tester) async {
      final container = await pumpAtelierSurface(tester);

      void dispatchInsert(CanvasEmptyContextAction action, int seq) {
        container.read(atelierInsertRequestProvider.notifier).state =
            AtelierInsertRequest(action.name, seq);
      }

      var seq = 1;
      dispatchInsert(CanvasEmptyContextAction.insertPageStructure, seq++);
      await tester.pumpAndSettle();
      final body = container
          .read(documentNodesProvider)
          .firstWhere((n) => n.name == 'Body');

      // Compose Landing Page using Layouts + Elements inside Body.
      for (final action in const [
        CanvasEmptyContextAction.insertNavbarSection,
        CanvasEmptyContextAction.insertHeroSection,
        CanvasEmptyContextAction.insertFeatureGridSection,
        CanvasEmptyContextAction.addQuickStack,
        CanvasEmptyContextAction.addTabs,
        CanvasEmptyContextAction.addCollectionList,
        CanvasEmptyContextAction.addChart,
        CanvasEmptyContextAction.addTableGrid,
        CanvasEmptyContextAction.addForm,
        CanvasEmptyContextAction.addVideo,
        CanvasEmptyContextAction.addAudio,
        CanvasEmptyContextAction.addMap,
        CanvasEmptyContextAction.addEmbed,
        CanvasEmptyContextAction.addModal,
        CanvasEmptyContextAction.addCodeBlock,
        CanvasEmptyContextAction.insertFooterSection,
      ]) {
        container.read(selectionProvider.notifier).select(body.id);
        await tester.pumpAndSettle();
        dispatchInsert(action, seq++);
        await tester.pumpAndSettle();
      }

      // Add Form children inside the Form node.
      final formNode = container
          .read(documentNodesProvider)
          .firstWhere((n) => n.name == 'Form');
      for (final fieldAction in const [
        CanvasEmptyContextAction.addTextInput,
        CanvasEmptyContextAction.addTextarea,
        CanvasEmptyContextAction.addSelect,
        CanvasEmptyContextAction.addButton,
      ]) {
        container.read(selectionProvider.notifier).select(formNode.id);
        await tester.pumpAndSettle();
        dispatchInsert(fieldAction, seq++);
        await tester.pumpAndSettle();
      }

      Future<void> tapTab(String label) async {
        final tabFinder = find.descendant(
          of: find.byKey(const ValueKey('stacki-panel-tabs')),
          matching: find.text(label),
        );
        await tester.tap(tabFinder);
        await tester.pumpAndSettle();
      }

      Future<void> enterSettings(Key fieldKey, String value) async {
        final input = find.descendant(
          of: find.byKey(fieldKey),
          matching: find.byType(EditableText),
        );
        await tester.ensureVisible(input);
        await tester.pumpAndSettle();
        await tester.enterText(input, value);
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();
      }

      // 1) Select Primary CTA (Button/LinkCard) -> Style (Opacity) + Settings (URL + new tab) + Interactions (Hover Lift).
      final primaryCta = container
          .read(documentNodesProvider)
          .firstWhere((n) => n.name == 'Primary CTA');
      container.read(selectionProvider.notifier).select(primaryCta.id);
      await tester.pumpAndSettle();

      await tapTab('Settings');
      await enterSettings(
        const ValueKey('stacki-settings-link-href'),
        '#pricing',
      );
      await tester.ensureVisible(
        find.byKey(const ValueKey('stacki-settings-link-newtab')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('stacki-settings-link-newtab')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('stacki2-review-apply')));
      await tester.pumpAndSettle();

      await tapTab('Interactions');
      await tester.tap(
        find.byKey(const ValueKey('stacki-motion-preset-hover')),
      );
      await tester.pumpAndSettle();

      // 2) Select Video -> Settings (Source URL + Controls switch) + Interactions (Fade In on Load).
      final videoNode = container
          .read(documentNodesProvider)
          .firstWhere((n) => n.type == NodeType.videoCard);
      container.read(selectionProvider.notifier).select(videoNode.id);
      await tester.pumpAndSettle();
      await tapTab('Settings');
      await enterSettings(
        const ValueKey('stacki-settings-video-src'),
        'https://cdn.varian.studio/tour.mp4',
      );
      final videoControlsSwitch = find.byKey(
        const ValueKey('stacki-settings-video-controls'),
      );
      await tester.ensureVisible(videoControlsSwitch);
      await tester.pumpAndSettle();
      await tester.tap(videoControlsSwitch);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('stacki2-review-apply')));
      await tester.pumpAndSettle();

      await tapTab('Interactions');
      await tester.tap(
        find.byKey(const ValueKey('stacki-motion-preset-pageLoad')),
      );
      await tester.pumpAndSettle();

      // 3) Select Audio, Map, Embed, Form, Tabs, Modal -> configure Settings cleanly.
      final audioNode = container
          .read(documentNodesProvider)
          .firstWhere((n) => n.type == NodeType.audioCard);
      container.read(selectionProvider.notifier).select(audioNode.id);
      await tester.pumpAndSettle();
      await tapTab('Settings');
      await enterSettings(
        const ValueKey('stacki-settings-audio-src'),
        'https://cdn.varian.studio/intro.mp3',
      );
      await tester.tap(find.byKey(const ValueKey('stacki2-review-apply')));
      await tester.pumpAndSettle();

      final mapNode = container
          .read(documentNodesProvider)
          .firstWhere((n) => n.type == NodeType.mapCard);
      container.read(selectionProvider.notifier).select(mapNode.id);
      await tester.pumpAndSettle();
      await tapTab('Settings');
      await enterSettings(
        const ValueKey('stacki-settings-map-location'),
        'Varian HQ',
      );
      await tester.tap(find.byKey(const ValueKey('stacki2-review-apply')));
      await tester.pumpAndSettle();

      final embedNode = container
          .read(documentNodesProvider)
          .firstWhere((n) => n.type == NodeType.embed);
      container.read(selectionProvider.notifier).select(embedNode.id);
      await tester.pumpAndSettle();
      await tapTab('Settings');
      await enterSettings(
        const ValueKey('stacki-settings-embed-src'),
        'https://www.youtube.com/embed/varian',
      );
      await tester.tap(find.byKey(const ValueKey('stacki2-review-apply')));
      await tester.pumpAndSettle();

      container.read(selectionProvider.notifier).select(formNode.id);
      await tester.pumpAndSettle();
      await tapTab('Settings');
      await enterSettings(
        const ValueKey('stacki-settings-form-action'),
        '/api/lead',
      );
      await tester.tap(find.byKey(const ValueKey('stacki2-review-apply')));
      await tester.pumpAndSettle();

      final tabsNode = container
          .read(documentNodesProvider)
          .firstWhere(
            (n) => n.payload.effectiveStackiStyle.settingsAttributes.attributes
                .any(
                  (e) => e.key == 'data-atelier-widget' && e.value == 'tabs',
                ),
          );
      container.read(selectionProvider.notifier).select(tabsNode.id);
      await tester.pumpAndSettle();
      await tapTab('Settings');
      await enterSettings(
        const ValueKey('stacki-settings-tabs-labels'),
        'Overview, Pricing, FAQ',
      );
      await tester.tap(find.byKey(const ValueKey('stacki2-review-apply')));
      await tester.pumpAndSettle();

      final modalNode = container
          .read(documentNodesProvider)
          .firstWhere(
            (n) =>
                n.payload.effectiveStackiStyle.settingsAttributes.tag ==
                'dialog',
          );
      container.read(selectionProvider.notifier).select(modalNode.id);
      await tester.pumpAndSettle();
      await tapTab('Settings');
      await enterSettings(
        const ValueKey('stacki-settings-modal-title'),
        'Book a Demo',
      );
      await tester.tap(find.byKey(const ValueKey('stacki2-review-apply')));
      await tester.pumpAndSettle();

      // 4) Select Hero Section -> Style (Padding/Margin + Apply) + Interactions (Reveal on Scroll).
      final heroNode = container
          .read(documentNodesProvider)
          .firstWhere((n) => n.name == 'Hero Section');
      container.read(selectionProvider.notifier).select(heroNode.id);
      await tester.pumpAndSettle();
      await tapTab('Style');
      await tester.enterText(
        find.byKey(const ValueKey('stacki-margin-top')),
        '24',
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('stacki2-review-apply')));
      await tester.pumpAndSettle();

      await tapTab('Interactions');
      await tester.tap(
        find.byKey(const ValueKey('stacki-motion-preset-scrollIntoView')),
      );
      await tester.pumpAndSettle();

      // 5) Assert stored attributes, interactions, and clean HTML/CSS/JS Landing Page output.
      final allNodes = container.read(documentNodesProvider);
      final updatedCta = allNodes.firstWhere((n) => n.id == primaryCta.id);
      expect(
        updatedCta
            .payload
            .effectiveStackiStyle
            .settingsAttributes
            .linkDestination,
        '#pricing',
      );
      expect(updatedCta.prototypeInteractions, hasLength(1));

      final html = DevFrameworkCodegen.generateAtelierPageHtmlCss(
        nodes: allNodes,
        tokenSet: container.read(designTokenSetProvider),
        motionTracks: const <String, NodeMotionTrack>{},
      );
      expect(html, contains('<nav'));
      expect(html, contains('<section'));
      expect(html, contains('<h1'));
      expect(html, contains('<form'));
      expect(html, contains('action="/api/lead"'));
      expect(html, contains('<input'));
      expect(html, contains('<textarea'));
      expect(html, contains('<select'));
      expect(html, contains('<dialog'));
      expect(html, contains('data-modal-title="Book a Demo"'));
      expect(html, contains('data-tab-labels="Overview, Pricing, FAQ"'));
      expect(html, contains('<video'));
      expect(html, contains('src="https://cdn.varian.studio/tour.mp4"'));
      expect(html, contains('controls'));
      expect(html, contains('<audio'));
      expect(html, contains('src="https://cdn.varian.studio/intro.mp3"'));
      expect(html, contains('<table'));
      expect(html, contains('data-location="Varian HQ"'));
      expect(
        html,
        contains('data-embed-src="https://www.youtube.com/embed/varian"'),
      );
      expect(html, contains('href="#pricing"'));
      expect(html, contains('<pre'));
      expect(html, contains('data-atelier-ix-id='));
      expect(tester.takeException(), isNull);
    },
  );
}
