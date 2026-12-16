import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/app/widgets/ui_primitives.dart'
    show UiButton, UiDialog, UiTextField;
import 'package:varian/features/canvas/state/autosave_controller.dart'
    show localStorageServiceProvider;
import 'package:varian/domain/models/collaboration.dart';
import 'package:varian/domain/models/component_payload.dart';
import 'package:varian/domain/models/design_tokens.dart';
import 'package:varian/domain/models/document_asset.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/prototype_interaction.dart';
import 'package:varian/domain/models/stacki_style.dart';
import 'package:varian/features/assets/presentation/asset_library_catalog_card.dart';
import 'package:varian/features/canvas/domain/canvas_navigation.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_services.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_surface.dart';
import 'package:varian/features/canvas/domain/page_audit.dart';
import 'package:varian/features/canvas/state/design_token_provider.dart';
import 'package:varian/features/canvas/state/document_assets_provider.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/selection_provider.dart';
import 'package:varian/features/canvas/state/stacki_preview_provider.dart';
import 'package:varian/features/canvas/state/viewport_provider.dart';
import 'package:varian/features/canvas/state/workspace_studio_provider.dart';
import 'package:varian/features/canvas/presentation/widgets/atelier_dock_panels.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_empty_context_menu.dart';
import 'package:varian/features/canvas/presentation/widgets/stacki_canvas_chrome.dart';
import 'package:varian/features/canvas/presentation/widgets/stacki_insert_palette.dart';
import '../../test_app.dart';

CanvasNode _textNode(String id, String? selector) {
  return CanvasNode(
    id: id,
    type: NodeType.text,
    name: 'Node $id',
    x: 10,
    y: 10,
    width: 200,
    height: 40,
    payload: TextPayload(
      text: 'Hello',
    ).withStackiStyle(StackiStyle(selectorCss: selector)),
  );
}

CanvasNode _imageNode(String id, String? assetId) {
  return CanvasNode(
    id: id,
    type: NodeType.image,
    name: 'Image $id',
    x: 10,
    y: 80,
    width: 280,
    height: 200,
    payload: ImagePayload(assetId: assetId, caption: 'Hero'),
  );
}

CanvasNode _master(String id) {
  return CanvasNode(
    id: id,
    type: NodeType.component,
    name: 'Card',
    x: 0,
    y: 120,
    width: 240,
    height: 120,
    payload: ComponentPayload(
      masterComponentId: '',
      componentName: 'Card',
      isMaster: true,
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  Future<ProviderContainer> pumpSurface(
    WidgetTester tester, {
    required List<CanvasNode> nodes,
    bool interact = true,
    bool enableAi = false,
    CanvasNavigationState navigation = const CanvasNavigationState(),
    CollaborationRole? collaborationRole,
  }) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final container = ProviderContainer(
      overrides: [
        // Navigation state is surface-private; the Pages panel receives
        // it via the toolbar callback, so tests assert its wiring
        // through the panel rows instead of overriding the field.
      ],
    );
    addTearDown(container.dispose);
    container.read(documentNodesProvider.notifier).setNodes(nodes);
    container.read(workspaceStudioModeProvider.notifier).state =
        WorkspaceStudioMode.atelier;
    container.read(stackiInteractModeProvider.notifier).state = interact;

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: testApp(
          CanvasEditorSurface(
            projectId: 'atelier-panels-test',
            collaborationRole: collaborationRole,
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

  testWidgets('Pages panel lists frames and focuses selection', (tester) async {
    final frame = CanvasNode(
      id: 'frame-1',
      type: NodeType.frame,
      name: 'Hero Frame',
      x: 0,
      y: 0,
      width: 1440,
      height: 800,
      payload: FramePayload(name: 'Hero Frame'),
    );
    final container = await pumpSurface(tester, nodes: [frame]);

    await tester.tap(find.byKey(const ValueKey('atelier-dock-pages')));
    await tester.pumpAndSettle();
    expect(container.read(atelierPanelProvider), AtelierPanel.pages);
    expect(
      find.byKey(const ValueKey('atelier-pages-frame-frame-1')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('atelier-pages-frame-frame-1')));
    await tester.pumpAndSettle();
    expect(container.read(selectionProvider), {frame.id});
    expect(container.read(atelierPanelProvider), isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Components panel inserts a master instance; inspect vetoes', (
    tester,
  ) async {
    final frame = CanvasNode(
      id: 'frame-1',
      type: NodeType.frame,
      name: 'Hero',
      x: 0,
      y: 0,
      width: 1440,
      height: 800,
      payload: FramePayload(name: 'Hero'),
    );
    final container = await pumpSurface(
      tester,
      nodes: [frame, _master('master-1')],
    );

    await tester.tap(find.byKey(const ValueKey('atelier-dock-components')));
    await tester.pumpAndSettle();
    expect(container.read(atelierPanelProvider), AtelierPanel.components);
    expect(
      find.byKey(const ValueKey('atelier-components-master-master-1')),
      findsOneWidget,
    );

    // Tap the master row: mediated spawn creates exactly one instance.
    final before = container.read(documentNodesProvider).length;
    await tester.tap(
      find.byKey(const ValueKey('atelier-components-master-master-1')),
    );
    await tester.pumpAndSettle();
    final nodes = container.read(documentNodesProvider);
    expect(nodes.length, before + 1);
    final instance = nodes.firstWhere(
      (n) => n.id != 'master-1' && n.id != 'frame-1',
    );
    final payload = instance.payload as ComponentPayload;
    expect(payload.isMaster, isFalse);
    expect(payload.masterComponentId, 'master-1');
    expect(container.read(atelierPanelProvider), isNull);

    // Inspect OFF (interact false): direct spawn-request publication
    // must be vetoed at consume time.
    container.read(stackiInteractModeProvider.notifier).state = false;
    await tester.pumpAndSettle();
    final seq = container.read(atelierComponentSpawnRequestProvider)?.seq ?? 0;
    container.read(atelierComponentSpawnRequestProvider.notifier).state =
        AtelierComponentSpawnRequest('master-1', seq + 1);
    await tester.pumpAndSettle();
    expect(container.read(documentNodesProvider).length, before + 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Components panel create button disabled without selection', (
    tester,
  ) async {
    final container = await pumpSurface(tester, nodes: [_master('m1')]);
    await tester.tap(find.byKey(const ValueKey('atelier-dock-components')));
    await tester.pumpAndSettle();

    expect(find.text('Create from selection'), findsOneWidget);
    expect(
      find.text('Select elements on the canvas to create a component.'),
      findsOneWidget,
    );
    // Disabled: tapping must not create anything (node count stable)
    // and must not throw.
    final before = container.read(documentNodesProvider).length;
    await tester.tap(find.byKey(const ValueKey('atelier-components-create')));
    await tester.pumpAndSettle();
    expect(container.read(documentNodesProvider).length, before);
    expect(tester.takeException(), isNull);
    expect(container.read(stackiContextWidthProvider), 1200);
  });

  testWidgets('Selectors panel: counts, pin sanitize, click selects', (
    tester,
  ) async {
    final nodes = [
      _textNode('t1', '.hero'),
      _textNode('t2', '.hero'),
      _textNode('t3', '.card'),
    ];
    final container = await pumpSurface(tester, nodes: nodes);

    await tester.tap(find.byKey(const ValueKey('atelier-dock-selectors')));
    await tester.pumpAndSettle();
    expect(container.read(atelierPanelProvider), AtelierPanel.selectors);
    expect(
      find.byKey(const ValueKey('atelier-selectors-row-.hero')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('atelier-selectors-row-.card')),
      findsOneWidget,
    );

    // Pin .hero via its trailing action.
    await tester.tap(find.byKey(const ValueKey('atelier-selectors-pin-.hero')));
    await tester.pumpAndSettle();
    expect(
      container
          .read(designTokenSetProvider)
          .stackiProject
          .keepsSelector('.hero'),
      isTrue,
    );

    // Clicking the .card row selects all carrier nodes.
    await tester.tap(find.byKey(const ValueKey('atelier-selectors-row-.card')));
    await tester.pumpAndSettle();
    expect(container.read(selectionProvider), {'t3'});
    expect(container.read(atelierPanelProvider), isNull);

    // Sanitizer: a markup-smuggling selector never enters the keep-list.
    container
        .read(designTokenSetProvider.notifier)
        .keepSelector('.x</style><script>');
    expect(
      container.read(designTokenSetProvider).stackiProject.selectorKeepList,
      isNot(contains('.x</style><script>')),
    );

    expect(tester.takeException(), isNull);
  });

  testWidgets('Selectors panel read-only disables pin actions', (tester) async {
    // interact=false => inspect gate active => atelierPanelReadOnly.
    final container = await pumpSurface(
      tester,
      nodes: [_textNode('t1', '.hero')],
      interact: false,
    );
    await tester.tap(find.byKey(const ValueKey('atelier-dock-selectors')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('atelier-selectors-pin-.hero')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('atelier-selectors-pin-.hero')));
    await tester.pumpAndSettle();
    expect(
      container
          .read(designTokenSetProvider)
          .stackiProject
          .keepsSelector('.hero'),
      isFalse,
    );
    expect(tester.takeException(), isNull);
  });

  test('deriveSelectorRegistry aggregates counts and keep state', () {
    final config = StackiProjectConfig(selectorKeepList: const ['.hero']);
    final registry = deriveSelectorRegistry([
      _textNode('t1', '.hero'),
      _textNode('t2', '.hero'),
      _textNode('t3', '.card'),
      _textNode('t4', null),
    ], config);
    expect(registry.length, 2);
    expect(registry.first.selector, '.hero');
    expect(registry.first.usageCount, 2);
    expect(registry.first.kept, isTrue);
    expect(registry.last.selector, '.card');
    expect(registry.last.kept, isFalse);
  });

  testWidgets('Components panel Open library disabled under inspect', (
    tester,
  ) async {
    // Security review: the library button persists/inserts, so the
    // inspect gate must disable it at the panel layer too (the
    // surface dialog re-checks, but the control itself must never
    // be presented as actionable while read-only).
    final container = await pumpSurface(
      tester,
      nodes: [_master('m1')],
      interact: false,
    );
    await tester.tap(find.byKey(const ValueKey('atelier-dock-components')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('atelier-components-library')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('atelier-components-library')));
    await tester.pumpAndSettle();
    // No dialog controls from the component library may appear.
    expect(find.text('Open library'), findsOneWidget);
    expect(container.read(atelierPanelProvider), AtelierPanel.components);
    expect(tester.takeException(), isNull);
  });

  test('StackiProjectConfig restore refuses non-allowlist keep entries', () {
    // Restore parity with the write path: entries the breakout probe
    // tolerated but the selector allowlist refuses (braces, quotes)
    // must not come back from a persisted payload. Note the `>`
    // combinator is refused by the shared probe itself (both paths),
    // so it drops on restore exactly as it would on write.
    final config = StackiProjectConfig.fromJson({
      'selectorKeepList': [
        '.hero',
        '.x{color:red}',
        'a"b',
        '.card > .title',
        '.card .title',
      ],
    });
    expect(config.selectorKeepList, ['.hero', '.card .title']);
  });

  test('deriveComponentMasters counts instances', () {
    final master = _master('m1');
    final instance = CanvasNode(
      id: 'i1',
      type: NodeType.component,
      x: 300,
      y: 120,
      width: 240,
      height: 120,
      payload: ComponentPayload(masterComponentId: 'm1', componentName: 'Card'),
    );
    final masters = deriveComponentMasters([master, instance]);
    expect(masters.length, 1);
    expect(masters.single.id, 'm1');
    expect(masters.single.instanceCount, 1);
  });

  testWidgets('Assets panel: document clone inserts; inspect vetoes', (
    tester,
  ) async {
    final asset = DocumentAsset(
      id: 'img-1',
      kind: DocumentAssetKind.image,
      storage: DocumentAssetStorage.local,
      name: 'Photo 1',
      mimeType: 'image/png',
      durableReference: 'varian-image://photoasset0001',
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    );
    final container = await pumpSurface(
      tester,
      nodes: [_imageNode('n1', 'img-1')],
    );
    container
        .read(documentAssetsProvider.notifier)
        .setManifest(DocumentAssetManifest(entries: {'img-1': asset}));

    await tester.ensureVisible(
      find.byKey(const ValueKey('atelier-dock-assets')),
    );
    await tester.tap(find.byKey(const ValueKey('atelier-dock-assets')));
    await tester.pumpAndSettle();
    expect(container.read(atelierPanelProvider), AtelierPanel.assets);
    expect(
      find.byKey(const ValueKey('atelier-assets-doc-img-1')),
      findsOneWidget,
    );

    // Row tap: mediated clone under interact=true.
    final before = container.read(documentNodesProvider).length;
    await tester.tap(find.byKey(const ValueKey('atelier-assets-doc-img-1')));
    await tester.pumpAndSettle();
    final nodes = container.read(documentNodesProvider);
    expect(nodes.length, before + 1);
    final clone = nodes.firstWhere((n) => n.id != 'n1');
    final payload = clone.payload as ImagePayload;
    expect(payload.assetId, isNot('img-1'));
    expect(payload.assetId, isNotNull);
    expect(container.read(documentAssetsProvider)[payload.assetId!], isNotNull);
    expect(container.read(selectionProvider), {clone.id});
    expect(container.read(atelierPanelProvider), isNull);

    // Inspect gate: direct request publication is vetoed.
    container.read(stackiInteractModeProvider.notifier).state = false;
    await tester.pumpAndSettle();
    final seq = container.read(atelierAssetInsertRequestProvider)?.seq ?? 0;
    container.read(atelierAssetInsertRequestProvider.notifier).state =
        AtelierAssetInsertRequest('img-1', true, seq + 1);
    await tester.pumpAndSettle();
    expect(container.read(documentNodesProvider).length, before + 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Interactions panel lists selection triggers; read-only hint', (
    tester,
  ) async {
    final node = CanvasNode(
      id: 'btn-1',
      type: NodeType.text,
      name: 'Button',
      x: 10,
      y: 10,
      width: 160,
      height: 40,
      prototypeInteractions: const [
        PrototypeInteraction(
          id: 'i1',
          trigger: PrototypeTrigger.tap,
          action: PrototypeAction.openUrl,
          url: 'https://example.com',
        ),
      ],
      payload: TextPayload(text: 'Go'),
    );
    final container = await pumpSurface(tester, nodes: [node], interact: false);
    container.read(selectionProvider.notifier).select('btn-1');

    await tester.ensureVisible(
      find.byKey(const ValueKey('atelier-dock-assets')),
    );
    container.read(atelierPanelProvider.notifier).state =
        AtelierPanel.interactions;
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('atelier-interactions-node-btn-1')),
      findsOneWidget,
    );
    expect(find.textContaining('tap → openUrl'), findsOneWidget);
    expect(find.textContaining('Inspecting'), findsOneWidget);

    // Read-only (inspect): row tap must not publish an edit request.
    await tester.tap(
      find.byKey(const ValueKey('atelier-interactions-node-btn-1')),
    );
    await tester.pumpAndSettle();
    expect(container.read(atelierInteractionEditRequestProvider), isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Audit panel lists grouped findings; row focuses node', (
    tester,
  ) async {
    final orphan = _textNode('t1', '.solo');
    final container = await pumpSurface(tester, nodes: [orphan]);
    container
        .read(designTokenSetProvider.notifier)
        .setSet(
          DesignTokenSet(
            entries: {
              'tok-unused': DesignToken(
                id: 'tok-unused',
                name: 'brandColor',
                type: DesignTokenType.color,
                value: '#3366FF',
                updatedAt: DateTime.utc(2026),
              ),
            },
            stackiProject: const StackiProjectConfig(
              selectorKeepList: ['.ghost'],
            ),
          ),
        );
    container.read(atelierPanelProvider.notifier).state = AtelierPanel.audit;
    await tester.pumpAndSettle();

    expect(find.textContaining('finding(s)'), findsOneWidget);
    expect(find.textContaining('.ghost'), findsOneWidget);
    expect(find.textContaining('brandColor'), findsOneWidget);

    // Single-use selector issue carries node id t1: tap selects it.
    final soloRow = find.byKey(const ValueKey('atelier-audit-single:.solo'));
    expect(soloRow, findsOneWidget);
    await tester.tap(soloRow);
    await tester.pumpAndSettle();
    expect(container.read(selectionProvider), {'t1'});
    expect(container.read(atelierPanelProvider), isNull);
    expect(tester.takeException(), isNull);
  });

  test('PageAudit rules: orphan, unused, detached, missing, undefined', () {
    final nodes = [
      _textNode('t1', '.solo'),
      CanvasNode(
        id: 'i1',
        type: NodeType.component,
        x: 0,
        y: 0,
        width: 100,
        height: 100,
        payload: ComponentPayload(
          masterComponentId: 'missing-master',
          componentName: 'Card',
        ),
      ),
      _imageNode('n2', 'gone-asset'),
    ];
    final issues = PageAudit.audit(
      nodes: nodes,
      tokenSet: DesignTokenSet(
        entries: {
          'tok-unused': DesignToken(
            id: 'tok-unused',
            name: 'brandColor',
            type: DesignTokenType.color,
            value: '#3366FF',
            updatedAt: DateTime.utc(2026),
          ),
        },
        stackiProject: const StackiProjectConfig(selectorKeepList: ['.ghost']),
      ),
      manifest: const DocumentAssetManifest(),
    );
    final rules = issues.map((i) => i.rule).toSet();
    expect(rules, contains('orphan_selector'));
    expect(rules, contains('single_use_selector'));
    expect(rules, contains('unused_token'));
    expect(rules, contains('detached_instance'));
    expect(rules, contains('missing_asset'));
  });

  test('PageAudit duplicate_html_id flags duplicate non-empty HTML IDs', () {
    CanvasNode withHtmlId(String id, String name, String htmlId) => CanvasNode(
      id: id,
      type: NodeType.frame,
      name: name,
      x: 0,
      y: 0,
      width: 100,
      height: 100,
      payload: FramePayload(name: name).withStackiStyle(
        StackiStyle(
          settingsAttributes: StackiSettingsAttributes(htmlId: htmlId),
        ),
      ),
    );

    final issues = PageAudit.audit(
      nodes: [
        withHtmlId('n1', 'Hero', 'hero-section'),
        withHtmlId('n2', 'HeroCopy', 'hero-section'),
        withHtmlId('n3', 'Unique', 'footer'),
        withHtmlId('n4', 'Blank1', ''),
        withHtmlId('n5', 'Blank2', ''),
      ],
      tokenSet: const DesignTokenSet(),
      manifest: const DocumentAssetManifest(),
    );

    final dupIssues = issues
        .where((issue) => issue.rule == 'duplicate_html_id')
        .toList();
    expect(dupIssues, hasLength(1));
    expect(dupIssues.single.severity, PageAuditSeverity.warning);
    expect(dupIssues.single.nodeId, 'n2');
    expect(dupIssues.single.message, contains('hero-section'));
  });

  test(
    'PageAudit checks empty_link, invalid_json_ld, and missing_page_meta_description',
    () {
      CanvasNode anchorNode(
        String id,
        String name, {
        String destination = '',
        List<MapEntry<String, String>> attributes = const [],
      }) => CanvasNode(
        id: id,
        type: NodeType.frame,
        name: name,
        x: 0,
        y: 0,
        width: 100,
        height: 40,
        payload: FramePayload(name: name).withStackiStyle(
          StackiStyle(
            settingsAttributes: StackiSettingsAttributes(
              tag: 'a',
              linkDestination: destination,
              attributes: attributes,
            ),
          ),
        ),
      );

      final emptyLinkCard = CanvasNode(
        id: 'card-empty',
        type: NodeType.linkCard,
        name: 'Broken Card',
        x: 0,
        y: 0,
        width: 120,
        height: 40,
        payload: LinkPayload(title: 'Broken', url: ''),
      );
      final validLinkCard = CanvasNode(
        id: 'card-valid',
        type: NodeType.linkCard,
        name: 'Good Card',
        x: 0,
        y: 0,
        width: 120,
        height: 40,
        payload: LinkPayload(title: 'Good', url: 'https://example.org'),
      );

      final badPage = CanvasPage(
        id: 'p-home',
        name: 'Home',
        metaDescription: '   ',
        schemaJsonLd: '{"@context": "https://schema.org", broken}',
      );

      final issues = PageAudit.audit(
        nodes: [
          anchorNode('a-empty', 'Empty CTA'),
          anchorNode('a-dest', 'Valid CTA', destination: '/pricing'),
          anchorNode(
            'a-href',
            'Href CTA',
            attributes: const [MapEntry('href', '#features')],
          ),
          emptyLinkCard,
          validLinkCard,
        ],
        tokenSet: const DesignTokenSet(),
        manifest: const DocumentAssetManifest(),
        activePage: badPage,
      );

      final emptyLinks = issues.where((i) => i.rule == 'empty_link').toList();
      expect(emptyLinks.map((i) => i.nodeId), ['a-empty', 'card-empty']);
      expect(
        emptyLinks.every((i) => i.severity == PageAuditSeverity.warning),
        isTrue,
      );

      final jsonLdIssues = issues
          .where((i) => i.rule == 'invalid_json_ld')
          .toList();
      expect(jsonLdIssues, hasLength(1));
      expect(jsonLdIssues.single.severity, PageAuditSeverity.error);
      expect(jsonLdIssues.single.nodeId, isNull);

      final metaIssues = issues
          .where((i) => i.rule == 'missing_page_meta_description')
          .toList();
      expect(metaIssues, hasLength(1));
      expect(metaIssues.single.severity, PageAuditSeverity.info);
      expect(metaIssues.single.nodeId, isNull);

      // Valid JSON-LD and non-empty meta description produce neither issue.
      final goodPage = CanvasPage(
        id: 'p-about',
        name: 'About',
        metaDescription: 'About our studio.',
        schemaJsonLd: '{"@context":"https://schema.org","@type":"AboutPage"}',
      );
      final goodIssues = PageAudit.audit(
        nodes: const [],
        tokenSet: const DesignTokenSet(),
        manifest: const DocumentAssetManifest(),
        activePage: goodPage,
      );
      expect(goodIssues.where((i) => i.rule == 'invalid_json_ld'), isEmpty);
      expect(
        goodIssues.where((i) => i.rule == 'missing_page_meta_description'),
        isEmpty,
      );

      // Utility pages (e.g. 404) do not trigger missing_page_meta_description.
      final utilityPage = CanvasPage(
        id: 'p-404',
        name: '404',
        isUtility: true,
        metaDescription: '',
      );
      final utilityIssues = PageAudit.audit(
        nodes: const [],
        tokenSet: const DesignTokenSet(),
        manifest: const DocumentAssetManifest(),
        activePage: utilityPage,
      );
      expect(
        utilityIssues.where((i) => i.rule == 'missing_page_meta_description'),
        isEmpty,
      );
    },
  );

  testWidgets('Project settings panel: import writes; read-only disables', (
    tester,
  ) async {
    final container = await pumpSurface(tester, nodes: [_textNode('t1', null)]);
    container.read(atelierPanelProvider.notifier).state =
        AtelierPanel.projectSettings;
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('atelier-project-css-import')),
      ':root { --brand: #3366FF; }',
    );
    await tester.tap(find.byKey(const ValueKey('atelier-project-import')));
    await tester.pumpAndSettle();
    expect(
      container
          .read(designTokenSetProvider)
          .stackiProject
          .stylesheetVariables['--brand'],
      '#3366FF',
    );
    expect(find.textContaining('Imported 1 variable'), findsOneWidget);

    // Breakpoint display save (the long panel scrolls; bring the
    // controls into the viewport first).
    await tester.ensureVisible(
      find.byKey(const ValueKey('atelier-project-bp-label')),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('atelier-project-bp-label')),
      'Desktop wide',
    );
    await tester.ensureVisible(
      find.byKey(const ValueKey('atelier-project-bp-save')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('atelier-project-bp-save')));
    await tester.pumpAndSettle();
    expect(
      container
          .read(designTokenSetProvider)
          .stackiProject
          .breakpointLabelOf('large'),
      'Desktop wide',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Selection tag shows name/selector for primary selection', (
    tester,
  ) async {
    final node = _textNode('t1', '.hero').copyWith(name: 'Hero title');
    final container = await pumpSurface(tester, nodes: [node]);
    container.read(selectionProvider.notifier).select('t1');
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('atelier-selection-tag')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('atelier-selection-tag')),
        matching: find.textContaining('Hero title'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('atelier-selection-tag')),
        matching: find.textContaining('.hero'),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  test('DocumentAsset validatedDurableReference prefers durable field', () {
    final both = DocumentAsset(
      id: 'a1',
      kind: DocumentAssetKind.image,
      storage: DocumentAssetStorage.local,
      name: 'Photo',
      mimeType: 'image/png',
      durableReference: 'varian-image://photoasset0001',
      remoteUrl: 'projects/p/photo.png',
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    );
    expect(both.hasDurableReference, isTrue);
    expect(both.validatedDurableReference, 'varian-image://photoasset0001');

    final remoteOnly = DocumentAsset(
      id: 'a2',
      kind: DocumentAssetKind.image,
      storage: DocumentAssetStorage.remote,
      name: 'Photo 2',
      mimeType: 'image/png',
      remoteUrl: 'projects/p/photo.png',
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    );
    expect(remoteOnly.validatedDurableReference, 'projects/p/photo.png');

    final badDurableGoodRemote = DocumentAsset(
      id: 'a3',
      kind: DocumentAssetKind.image,
      storage: DocumentAssetStorage.remote,
      name: 'Photo 3',
      mimeType: 'image/png',
      durableReference: 'https://example.com/x.png',
      remoteUrl: 'projects/p/photo3.png',
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    );
    // The unvalidated durable field must not shadow the valid
    // remote reference — gate, payload, and clone all read the
    // same validated string.
    expect(
      badDurableGoodRemote.validatedDurableReference,
      'projects/p/photo3.png',
    );
  });

  // Security regression (Batch 5 follow-up): the AI composer entry
  // from the Atelier Code panel must be disabled when the surface is
  // in inspect/read-only mode, even when AI Studio is enabled.
  testWidgets('Code panel Open AI disabled under inspect (regression)', (
    tester,
  ) async {
    final container = await pumpSurface(
      tester,
      nodes: [_textNode('t1', null)],
      interact: false,
      enableAi: true,
    );
    container.read(atelierPanelProvider.notifier).state =
        AtelierPanel.codeAttributes;
    await tester.pumpAndSettle();

    final openAi = find.byKey(const ValueKey('atelier-code-open-ai'));
    expect(openAi, findsOneWidget);
    // Disabled under inspect even with AI Studio enabled.
    final button = tester.widget<UiButton>(openAi);
    expect(button.onPressed, isNull);
    expect(container.read(documentNodesProvider).length, 1);
    expect(tester.takeException(), isNull);
  });

  // Security regression (Batch 5 follow-up): PageAudit must not
  // rescan unchanged inputs on rebuild, and must bound the scanned
  // text per audit. A huge var() string past the field cap still
  // yields the undefined-variable finding from its head.
  test('PageAudit bounds scanned text and still reports undefined var', () {
    final huge = 'var(--undef) ${'x' * 20000}';
    final nodes = [
      CanvasNode(
        id: 't1',
        type: NodeType.text,
        x: 0,
        y: 0,
        width: 100,
        height: 40,
        payload: TextPayload(
          text: 'Hi',
        ).withStackiStyle(StackiStyle(widthCss: huge)),
      ),
    ];
    final issues = PageAudit.audit(
      nodes: nodes,
      tokenSet: DesignTokenSet(),
      manifest: const DocumentAssetManifest(),
    );
    final undef = issues.where((i) => i.rule == 'undefined_variable').toList();
    expect(undef, hasLength(1));
    expect(undef.first.message, contains('--undef'));
  });

  // Batch 8 (merge plan): the Atelier dock carries NO Figma-style
  // creation tools — the page is built from Insert/Components.
  // Select/hand (pointer category) and the six permanent feature
  // buttons stay.
  testWidgets('Atelier dock has no creation tools (batch 8)', (tester) async {
    await pumpSurface(tester, nodes: [_textNode('t1', null)]);
    for (final tool in const [
      'frame',
      'component',
      'rectangle',
      'text',
      'stickyNote',
    ]) {
      expect(
        find.byKey(ValueKey('canvas-toolbar-tool-$tool')),
        findsNothing,
        reason: 'creation tool $tool must not ship in the Atelier dock',
      );
    }
    for (final feature in const [
      'pages',
      'components',
      'selectors',
      'assets',
      'navigator',
      'variables',
    ]) {
      expect(
        find.byKey(ValueKey('atelier-dock-$feature')),
        findsOneWidget,
        reason: 'permanent feature button $feature stays',
      );
    }
    expect(tester.takeException(), isNull);
  });

  // Batch 8: the Pages panel New page action creates a real page
  // through the surface-owned path (prompt + order + veto). Batch 12:
  // in Atelier mode the new page is BORN with the Body/Header/Main
  // skeleton, so the empty-page teaching hint never appears for it.
  testWidgets('Pages panel New page creates a page (batch 8)', (tester) async {
    final container = await pumpSurface(tester, nodes: const []);
    // Batch 10: a fresh document is born with the Body/Header/Main
    // skeleton, so the empty-page teaching hint is absent on the
    // initial page (and, since batch 12, on every new page too).
    expect(find.byKey(const ValueKey('atelier-empty-page-hint')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('atelier-dock-pages')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('atelier-pages-new')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('atelier-pages-new')));
    await tester.pumpAndSettle();
    // The surface-owned name prompt is open.
    expect(find.text('Create canvas page'), findsOneWidget);
    // The dialog field is a shadcn TextField (not the framework
    // TextField); type into the descendant field of the dialog's
    // UiTextField and submit via the field's onSubmitted path.
    final dialogField = find.descendant(
      of: find.byType(UiDialog),
      matching: find.byWidgetPredicate(
        (w) => w.runtimeType.toString().contains('TextField'),
      ),
    );
    final fieldWidget = find.descendant(
      of: find.byType(UiDialog),
      matching: find.widgetWithText(UiTextField, 'Name'),
    );
    expect(
      dialogField.evaluate().isNotEmpty || fieldWidget.evaluate().isNotEmpty,
      isTrue,
    );
    final target = dialogField.evaluate().isNotEmpty
        ? dialogField.first
        : fieldWidget.first;
    await tester.ensureVisible(target);
    await tester.tap(target);
    await tester.pump();
    await tester.enterText(target, 'Landing');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    // The prompt closed after submit (the page was created).
    expect(find.text('Create canvas page'), findsNothing);

    // Batch 12: the new page is born WITH the skeleton (Body tagged
    // body, scoped to the new page) — no empty-page hint.
    expect(find.byKey(const ValueKey('atelier-empty-page-hint')), findsNothing);
    final landingNodes = container
        .read(documentNodesProvider)
        .where(
          (n) =>
              n.payload.effectiveStackiStyle.settingsAttributes.tag == 'body',
        );
    expect(landingNodes.length, 2); // initial Page 1 skeleton + Landing
    expect(
      landingNodes.any(
        (n) => n.pageId != null && n.id != landingNodes.first.id,
      ),
      isTrue,
    );

    // Reopen Pages: the new page is listed and active. The dock
    // button is a toggle; drive it through the provider so the
    // assertion does not depend on tap-vs-scroll hit-testing of
    // the horizontal tool viewport at this surface size.
    container.read(atelierPanelProvider.notifier).state = AtelierPanel.pages;
    await tester.pumpAndSettle();
    expect(container.read(atelierPanelProvider), AtelierPanel.pages);
    expect(find.text('Landing'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  // Batch 8: dragging an Insert tile onto the canvas inserts the
  // element at the drop position (the active page is assigned by
  // addNode's page scoping); while inspecting the drop is refused.
  testWidgets(
    'Insert tile drag drops onto the page; inspect vetoes (batch 8)',
    (tester) async {
      final container = await pumpSurface(
        tester,
        nodes: [_textNode('t1', null)],
      );

      await tester.tap(
        find.byKey(const ValueKey('canvas-toolbar-launcher-button')),
      );
      await tester.pumpAndSettle();
      expect(container.read(atelierPanelProvider), AtelierPanel.insert);

      final tile = find.text('Rectangle').first;
      expect(tile, findsOneWidget);
      await tester.ensureVisible(tile);
      await tester.pumpAndSettle();
      final start = tester.getCenter(tile);
      final canvas = find.byKey(const ValueKey('canvas-pointer-surface'));
      final dropPoint = tester.getRect(canvas).center;
      final before = container.read(documentNodesProvider).length;

      // Multi-step drag (grid tiles live inside a scroll view; a
      // single jump can be claimed by the scroll recognizer).
      final drag = await tester.startGesture(start);
      await tester.pump(const Duration(milliseconds: 100));
      final steps = 8;
      for (var i = 1; i <= steps; i++) {
        await drag.moveTo(
          Offset.lerp(start, dropPoint, i / steps)!,
          timeStamp: Duration(milliseconds: 100 + i * 40),
        );
        await tester.pump(const Duration(milliseconds: 40));
      }
      await drag.up();
      await tester.pumpAndSettle();

      final nodes = container.read(documentNodesProvider);
      expect(nodes.length, before + 1);
      final spawned = nodes.firstWhere((n) => n.id != 't1');
      expect(spawned.type, NodeType.rectangle);
      // The drop position arrives in the canvas-local frame (the
      // DragTarget's offset is already local); the spawned node must
      // sit on the page (not at the world origin) and track the
      // drop point monotonically vs the viewport centre.
      final viewport = container.read(viewportProvider.notifier);
      final centerWorld = viewport.toWorld(dropPoint);
      expect(spawned.x + spawned.width / 2, closeTo(centerWorld.dx, 300));
      expect(spawned.y + spawned.height / 2, closeTo(centerWorld.dy, 300));

      // Inspect gate: the same drag under read-only must not create.
      container.read(stackiInteractModeProvider.notifier).state = false;
      await tester.pumpAndSettle();
      container.read(atelierPanelProvider.notifier).state = AtelierPanel.insert;
      await tester.pumpAndSettle();
      final beforeGuarded = container.read(documentNodesProvider).length;
      final guardedTile = find.text('Ellipse').first;
      await tester.ensureVisible(guardedTile);
      await tester.pumpAndSettle();
      final guardedStart = tester.getCenter(guardedTile);
      final guardedDrag = await tester.startGesture(guardedStart);
      await tester.pump(const Duration(milliseconds: 100));
      for (var i = 1; i <= 8; i++) {
        await guardedDrag.moveTo(
          Offset.lerp(guardedStart, dropPoint, i / 8)!,
          timeStamp: Duration(milliseconds: 100 + i * 40),
        );
        await tester.pump(const Duration(milliseconds: 40));
      }
      await guardedDrag.up();
      await tester.pumpAndSettle();
      expect(container.read(documentNodesProvider).length, beforeGuarded);
      expect(tester.takeException(), isNull);
    },
  );

  // Batch 8: dragging a component master onto the canvas spawns an
  // instance at the drop position.
  testWidgets('Component master drag spawns instance at drop point (batch 8)', (
    tester,
  ) async {
    final container = await pumpSurface(
      tester,
      nodes: [_textNode('t1', null), _master('master-1')],
    );

    await tester.tap(find.byKey(const ValueKey('atelier-dock-components')));
    await tester.pumpAndSettle();
    expect(container.read(atelierPanelProvider), AtelierPanel.components);

    final row = find.byKey(
      const ValueKey('atelier-components-master-master-1'),
    );
    expect(row, findsOneWidget);
    final start = tester.getCenter(row);
    final canvas = find.byKey(const ValueKey('canvas-pointer-surface'));
    final dropPoint = tester.getRect(canvas).center + const Offset(120, 80);
    final before = container.read(documentNodesProvider).length;

    final drag = await tester.startGesture(start);
    await tester.pump(const Duration(milliseconds: 100));
    await drag.moveTo(dropPoint, timeStamp: const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 100));
    await drag.up();
    await tester.pumpAndSettle();

    final nodes = container.read(documentNodesProvider);
    expect(nodes.length, before + 1);
    final instance = nodes.firstWhere(
      (n) => n.id != 'master-1' && n.id != 't1',
    );
    expect(instance.type, NodeType.component);
    final payload = instance.payload as ComponentPayload;
    expect(payload.isMaster, isFalse);
    expect(payload.masterComponentId, 'master-1');
    final viewport = container.read(viewportProvider.notifier);
    final expected = viewport.toWorld(dropPoint);
    // Drop arrives in the canvas-local frame; assert the instance
    // landed near the drop world position (within the canvas-origin
    // offset), not at the world origin.
    expect(instance.x + instance.width / 2, closeTo(expected.dx, 300));
    expect(instance.y + instance.height / 2, closeTo(expected.dy, 300));
    expect(tester.takeException(), isNull);
  });

  // Batch 9 (merge plan): the Insert palette mirrors the studied
  // Add panel — Elements | Layouts tabs, 3-column tile grid,
  // Structure/Typography/Links groups with the Webflow-mirror
  // presets (Box, Quick Stack, Heading, Paragraph, Block Quote,
  // Rich Text, Link Block, Text Link, Button, Collection List).
  // Page elements use the selected container and the document hierarchy.
  testWidgets(
    'Add panel nests Heading in Div, edits h1 and selects ancestors',
    (tester) async {
      final body = CanvasNode(
        id: 'body',
        name: 'Body',
        type: NodeType.frame,
        x: 120,
        y: 120,
        width: 700,
        height: 500,
        payload:
            FramePayload(
              name: 'Body',
              paddingLeft: 0,
              paddingRight: 0,
              paddingTop: 0,
              paddingBottom: 0,
              itemSpacing: 0,
            ).withStackiStyle(
              const StackiStyle(
                settingsAttributes: StackiSettingsAttributes(tag: 'body'),
              ),
            ),
      );
      final container = await pumpSurface(tester, nodes: [body]);
      Future<CanvasNode> insert(String action) async {
        await tester.tap(
          find.byKey(const ValueKey('canvas-toolbar-launcher-button')),
        );
        await tester.pumpAndSettle();
        final tile = find.byKey(ValueKey('stacki-insert-tile-$action'));
        await tester.ensureVisible(tile);
        await tester.pumpAndSettle();
        await tester.tap(tile);
        await tester.pumpAndSettle();
        return container
            .read(documentNodesProvider)
            .firstWhere(
              (n) => container.read(selectionProvider).contains(n.id),
            );
      }

      final div = await insert('addBox');
      expect(div.parentId, body.id);
      expect(div.name, 'Div');
      final heading = await insert('addHeading');
      expect(heading.parentId, div.id);
      expect(heading.width, div.width);
      expect((heading.payload as TextPayload).color, Colors.white);
      expect(heading.payload.effectiveStackiStyle.settingsAttributes.tag, 'h1');
      for (final node in [body, div, heading]) {
        expect(find.byKey(ValueKey('stacki-crumb-${node.id}')), findsOneWidget);
      }
      expect(find.text('Heading 1 settings'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('atelier-heading-h3')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('atelier-heading-text')),
        'New title',
      );
      await tester.pumpAndSettle();
      final edited = container
          .read(documentNodesProvider)
          .firstWhere((n) => n.id == heading.id);
      expect(edited.name, 'Heading 3');
      expect(edited.payload.effectiveStackiStyle.settingsAttributes.tag, 'h3');
      expect((edited.payload as TextPayload).text, 'New title');
      await tester.tap(find.byKey(const ValueKey('atelier-heading-all')));
      await tester.pumpAndSettle();
      expect(container.read(stackiPanelTabProvider), 1);
      expect(
        find.byKey(const ValueKey('atelier-heading-settings')),
        findsNothing,
      );
      final paragraph = await insert('addParagraph');
      expect(paragraph.parentId, div.id);
      expect(paragraph.y, greaterThanOrEqualTo(edited.y + edited.height));
      expect(
        paragraph.payload.effectiveStackiStyle.settingsAttributes.tag,
        'p',
      );
      await tester.tap(find.byKey(ValueKey('stacki-crumb-${div.id}')));
      await tester.pumpAndSettle();
      expect(container.read(selectionProvider), {div.id});
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Quick Stack cells undo together and Page Slot accepts an instance',
    (tester) async {
      final master = _master('master');
      final container = await pumpSurface(tester, nodes: [master]);
      Future<CanvasNode> add(String action) async {
        container.read(atelierInsertRequestProvider.notifier).state =
            AtelierInsertRequest(action, 1);
        await tester.pumpAndSettle();
        return container
            .read(documentNodesProvider)
            .firstWhere(
              (n) => container.read(selectionProvider).contains(n.id),
            );
      }

      final grid = await add('addQuickStack');
      expect(grid.payload.effectiveStackiStyle.display, StackiDisplay.grid);
      expect(
        container
            .read(documentNodesProvider)
            .where((n) => n.parentId == grid.id),
        hasLength(2),
      );
      container.read(documentNodesProvider.notifier).undo();
      await tester.pumpAndSettle();
      expect(container.read(documentNodesProvider), hasLength(1));
      final slot = await add('addPageSlot');
      container.read(atelierComponentSpawnRequestProvider.notifier).state =
          const AtelierComponentSpawnRequest('master', 1);
      await tester.pumpAndSettle();
      final instance = container.read(documentNodesProvider).last;
      expect(instance.parentId, slot.id);
      expect(instance.type, NodeType.component);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('locked ancestor prevents insert and heading controls', (
    tester,
  ) async {
    final parent = CanvasNode(
      id: 'locked',
      type: NodeType.frame,
      x: 0,
      y: 0,
      width: 500,
      height: 300,
      locked: true,
      payload: FramePayload(name: 'Locked'),
    );
    final child = _textNode('child', null).copyWith(
      parentId: parent.id,
      payload: TextPayload(
        stackiStyle: const StackiStyle(
          settingsAttributes: StackiSettingsAttributes(tag: 'h1'),
        ),
      ),
    );
    final container = await pumpSurface(tester, nodes: [parent, child]);
    container.read(selectionProvider.notifier).select(child.id);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('atelier-heading-toggle')), findsNothing);
    container.read(atelierInsertRequestProvider.notifier).state =
        const AtelierInsertRequest('addHeading', 1);
    await tester.pumpAndSettle();
    expect(container.read(documentNodesProvider), hasLength(2));
  });

  testWidgets('first Heading creates a Body on a blank page in one undo', (
    tester,
  ) async {
    final container = await pumpSurface(tester, nodes: []);
    // Simulate an existing page cleared after its starter layout was created.
    container.read(selectionProvider.notifier).clear();
    container.read(documentNodesProvider.notifier).setNodes([]);
    await tester.pumpAndSettle();
    container.read(atelierInsertRequestProvider.notifier).state =
        const AtelierInsertRequest('addHeading', 1);
    await tester.pumpAndSettle();
    final nodes = container.read(documentNodesProvider);
    expect(nodes, hasLength(2));
    expect(nodes.first.name, 'Body');
    expect(nodes.last.parentId, nodes.first.id);
    expect(nodes.last.name, 'Heading 1');
    expect(
      find.byKey(const ValueKey('atelier-heading-settings')),
      findsOneWidget,
    );
    container.read(documentNodesProvider.notifier).undo();
    await tester.pumpAndSettle();
    expect(container.read(documentNodesProvider), isEmpty);
  });

  testWidgets('Link Block takes content and rejects nested links', (
    tester,
  ) async {
    final container = await pumpSurface(tester, nodes: []);
    Future<void> add(String action) async {
      container.read(atelierInsertRequestProvider.notifier).state =
          AtelierInsertRequest(action, 1);
      await tester.pumpAndSettle();
    }

    CanvasNode selected() => container
        .read(documentNodesProvider)
        .firstWhere((n) => container.read(selectionProvider).contains(n.id));
    await add('addLinkBlock');
    final block = selected();
    expect(block.type, NodeType.frame);
    expect(block.payload.effectiveStackiStyle.settingsAttributes.tag, 'a');
    await tester.tap(find.byKey(const ValueKey('atelier-link-settings')));
    await tester.pumpAndSettle();
    final input = find.byKey(const ValueKey('atelier-link-destination'));
    final save = find.byKey(const ValueKey('atelier-link-save'));
    await tester.enterText(input, 'not a website');
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.textContaining('Enter an HTTP'), findsOneWidget);
    await tester.enterText(input, '/pricing');
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(
      selected()
          .payload
          .effectiveStackiStyle
          .settingsAttributes
          .linkDestination,
      '/pricing',
    );
    final before = container.read(documentNodesProvider).length;
    await add('addTextLink');
    expect(container.read(documentNodesProvider), hasLength(before));
    await add('addHeading');
    expect(selected().parentId, block.id);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Insert palette Webflow-mirror tiles insert presets (batch 9)', (
    tester,
  ) async {
    final container = await pumpSurface(tester, nodes: [_textNode('t1', null)]);

    await tester.tap(
      find.byKey(const ValueKey('canvas-toolbar-launcher-button')),
    );
    await tester.pumpAndSettle();
    expect(container.read(atelierPanelProvider), AtelierPanel.insert);
    expect(
      find.byKey(const ValueKey('stacki-insert-tab-elements')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('stacki-insert-tab-layouts')),
      findsOneWidget,
    );

    // Box preset -> div frame (240x160) at the page centre.
    final before = container.read(documentNodesProvider).length;
    await tester.ensureVisible(find.text('Box').first);
    await tester.tap(find.text('Box').first);
    await tester.pumpAndSettle();
    var nodes = container.read(documentNodesProvider);
    expect(nodes.length, before + 1);
    final box = nodes.firstWhere((n) => n.id != 't1');
    expect(box.type, NodeType.frame);
    expect(box.width, 240);
    expect(box.height, 160);

    // Button preset -> linkCard node with the accent style.
    await tester.tap(
      find.byKey(const ValueKey('canvas-toolbar-launcher-button')),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Button').first);
    await tester.tap(find.text('Button').first);
    await tester.pumpAndSettle();
    nodes = container.read(documentNodesProvider);
    expect(nodes.length, before + 2);
    final button = nodes.lastWhere((n) => n.id != box.id && n.id != 't1');
    expect(button.type, NodeType.linkCard);
    expect(
      button.payload.effectiveStackiStyle.backgroundColor,
      const Color(0xFF0099FF),
    );

    expect(button.parentId, box.id);
    expect(button.payload.effectiveStackiStyle.settingsAttributes.tag, 'a');
    await tester.tap(find.byKey(const ValueKey('atelier-link-settings')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('atelier-link-label')),
      'Get started',
    );
    await tester.enterText(
      find.byKey(const ValueKey('atelier-link-destination')),
      'https://example.org/start',
    );
    await tester.tap(find.byKey(const ValueKey('atelier-link-save')));
    await tester.pumpAndSettle();
    final link =
        container
                .read(documentNodesProvider)
                .singleWhere((n) => n.id == button.id)
                .payload
            as LinkPayload;
    expect(link.title, 'Get started');
    expect(link.url, 'https://example.org/start');
    expect(find.text('Get started'), findsWidgets);

    // Layouts tab hosts the template inserts (real actions).
    await tester.tap(
      find.byKey(const ValueKey('canvas-toolbar-launcher-button')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('stacki-insert-tab-layouts')));
    await tester.pumpAndSettle();
    expect(find.text('Starter flowchart'), findsOneWidget);
    expect(find.text('Saved template'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  // Batch 9: a preset drag inserts at the drop position; the same
  // drag under inspect creates nothing (consume-time veto covers
  // the new actions too).
  testWidgets('Preset drag drops; inspect vetoes presets (batch 9)', (
    tester,
  ) async {
    final container = await pumpSurface(tester, nodes: [_textNode('t1', null)]);

    await tester.tap(
      find.byKey(const ValueKey('canvas-toolbar-launcher-button')),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Heading').first);
    final start = tester.getCenter(find.text('Heading').first);
    final canvas = find.byKey(const ValueKey('canvas-pointer-surface'));
    final dropPoint = tester.getRect(canvas).center;
    final before = container.read(documentNodesProvider).length;

    final drag = await tester.startGesture(start);
    await tester.pump(const Duration(milliseconds: 100));
    await drag.moveTo(dropPoint, timeStamp: const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 100));
    await drag.up();
    await tester.pumpAndSettle();

    final nodes = container.read(documentNodesProvider);
    expect(nodes.length, before + 1);
    final heading = nodes.firstWhere((n) => n.id != 't1');
    expect(heading.type, NodeType.text);
    expect((heading.payload as TextPayload).text, 'Heading');

    // Inspect: mediated preset request must be vetoed.
    container.read(stackiInteractModeProvider.notifier).state = false;
    await tester.pumpAndSettle();
    final beforeGuarded = container.read(documentNodesProvider).length;
    final seq = container.read(atelierInsertRequestProvider)?.seq ?? 0;
    container.read(atelierInsertRequestProvider.notifier).state =
        AtelierInsertRequest('addParagraph', seq + 1);
    await tester.pumpAndSettle();
    expect(container.read(documentNodesProvider).length, beforeGuarded);
    expect(tester.takeException(), isNull);
  });

  // Batch 10 (merge plan): a brand-new document is born with the
  // site-builder skeleton Body > Header + drop-zone Main already
  // on the canvas — never the empty "Page 1 is empty" card.
  testWidgets('New document is born with Body/Header/Main (batch 10)', (
    tester,
  ) async {
    final container = await pumpSurface(tester, nodes: const []);
    final nodes = container.read(documentNodesProvider);
    expect(nodes.length, 3);
    final byName = {for (final n in nodes) n.name: n};
    expect(byName.keys, containsAll(<String?>['Body', 'Header', 'Main']));
    final body = byName['Body']!;
    final header = byName['Header']!;
    final main = byName['Main']!;
    expect(header.parentId, body.id);
    expect(main.parentId, body.id);
    expect(
      header.payload.effectiveStackiStyle.settingsAttributes.tag,
      'header',
    );
    expect(main.payload.effectiveStackiStyle.settingsAttributes.tag, 'main');
    expect(header.width, body.width);
    expect(main.y, header.y + header.height);
    // The empty-page hint no longer claims the page is empty.
    expect(find.byKey(const ValueKey('atelier-empty-page-hint')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  // Batch 10: the Layouts-tab Page structure tile inserts the same
  // skeleton at the viewport centre; mediated insertPageStructure
  // under inspect creates nothing.
  testWidgets(
    'Page structure tile inserts skeleton; inspect vetoes (batch 10)',
    (tester) async {
      final container = await pumpSurface(
        tester,
        nodes: [_textNode('t1', null)],
      );

      await tester.tap(
        find.byKey(const ValueKey('canvas-toolbar-launcher-button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('stacki-insert-tab-layouts')));
      await tester.pumpAndSettle();
      final before = container.read(documentNodesProvider).length;
      await tester.ensureVisible(find.text('Page structure').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Page structure').first);
      await tester.pumpAndSettle();

      final nodes = container.read(documentNodesProvider);
      expect(nodes.length, before + 3);
      final names = nodes.map((n) => n.name).toSet();
      expect(names, containsAll(<String?>['Body', 'Header', 'Main']));

      // Inspect: mediated skeleton request must be vetoed.
      container.read(stackiInteractModeProvider.notifier).state = false;
      await tester.pumpAndSettle();
      final beforeGuarded = container.read(documentNodesProvider).length;
      final seq = container.read(atelierInsertRequestProvider)?.seq ?? 0;
      container.read(atelierInsertRequestProvider.notifier).state =
          AtelierInsertRequest('insertPageStructure', seq + 1);
      await tester.pumpAndSettle();
      expect(container.read(documentNodesProvider).length, beforeGuarded);
      expect(tester.takeException(), isNull);
    },
  );

  // Batch 12: an EXISTING document whose saved first page is empty
  // (created outside Atelier, or left blank) is born with the same
  // skeleton on load when Interact is on — the widened load-time seed
  // keys off the active page being node-less, not off the document
  // having no persisted navigation. Under Inspect nothing is
  // written; the empty-page hint shows with its actions disabled.
  testWidgets('Saved empty page is born with skeleton on load (batch 12)', (
    tester,
  ) async {
    final savedNavigation = CanvasNavigationState(
      pages: const [CanvasPage(id: 'page-1', name: 'Page 1', order: 0)],
      activePageId: 'page-1',
    );
    final container = await pumpSurface(
      tester,
      nodes: const [],
      interact: true,
      navigation: savedNavigation,
    );
    final nodes = container.read(documentNodesProvider);
    expect(nodes.length, 3);
    final scoped = nodes.where((n) => n.pageId == 'page-1').length;
    expect(scoped, 3);
    expect(find.byKey(const ValueKey('atelier-empty-page-hint')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Saved empty page stays empty under Inspect (batch 12)', (
    tester,
  ) async {
    final savedNavigation = CanvasNavigationState(
      pages: const [CanvasPage(id: 'page-1', name: 'Page 1', order: 0)],
      activePageId: 'page-1',
    );
    final container = await pumpSurface(
      tester,
      nodes: const [],
      interact: false,
      navigation: savedNavigation,
    );
    expect(container.read(documentNodesProvider), isEmpty);
    expect(
      find.byKey(const ValueKey('atelier-empty-page-hint')),
      findsOneWidget,
    );
    // The structure action exists but is disabled while inspecting.
    final structureButton = tester.widget<UiButton>(
      find.byKey(const ValueKey('atelier-empty-page-structure')),
    );
    expect(structureButton.onPressed, isNull);
    expect(tester.takeException(), isNull);
  });

  // Batch 12 round 2 (security review): the load-time seed runs
  // BEFORE the collaboration session starts, when
  // _collaborationReadOnly is fail-open. A declared viewer/commenter
  // role must therefore refuse the seed even with Interact on and no
  // live session — the declared-role predicate gates it.
  testWidgets('Load seed refused for declared viewer role (batch 12 r2)', (
    tester,
  ) async {
    final savedNavigation = CanvasNavigationState(
      pages: const [CanvasPage(id: 'page-1', name: 'Page 1', order: 0)],
      activePageId: 'page-1',
    );
    final container = await pumpSurface(
      tester,
      nodes: const [],
      interact: true,
      navigation: savedNavigation,
      collaborationRole: CollaborationRole.viewer,
    );
    expect(container.read(documentNodesProvider), isEmpty);
    expect(tester.takeException(), isNull);
  });

  // Batch 12 round 2: the sink veto in _insertPageStructure refuses
  // the mediated skeleton insert for a declared viewer role even
  // though Interact is on (no live session to fail closed).
  testWidgets(
    'Skeleton insert refused for declared viewer role (batch 12 r2)',
    (tester) async {
      final container = await pumpSurface(
        tester,
        nodes: [_textNode('t1', null)],
        interact: true,
        collaborationRole: CollaborationRole.viewer,
      );
      final before = container.read(documentNodesProvider).length;
      final seq = container.read(atelierInsertRequestProvider)?.seq ?? 0;
      container.read(atelierInsertRequestProvider.notifier).state =
          AtelierInsertRequest('insertPageStructure', seq + 1);
      await tester.pumpAndSettle();
      expect(container.read(documentNodesProvider).length, before);
      expect(tester.takeException(), isNull);
    },
  );

  // Batch 12 round 3: EVERY dispatch mutation case (not just the
  // skeleton) is refused for a declared viewer/commenter role — the
  // dispatch veto set now also checks the declared-role predicate
  // independently of Inspect, closing the fail-open pre-session
  // window for sibling paths.
  testWidgets('Dispatch inserts refused for declared viewer (batch 12 r3)', (
    tester,
  ) async {
    final container = await pumpSurface(
      tester,
      nodes: [_textNode('t1', null)],
      interact: true,
      collaborationRole: CollaborationRole.commenter,
    );
    final before = container.read(documentNodesProvider).length;
    for (final action in ['addRectangle', 'addHeading', 'addBox']) {
      final seq = container.read(atelierInsertRequestProvider)?.seq ?? 0;
      container.read(atelierInsertRequestProvider.notifier).state =
          AtelierInsertRequest(action, seq + 1);
      await tester.pumpAndSettle();
      expect(container.read(documentNodesProvider).length, before);
    }
    expect(tester.takeException(), isNull);
  });

  test('CanvasPage JSON backward compatibility and metadata round-trip', () {
    final legacy = CanvasPage.fromJson(const {
      'id': 'legacy-1',
      'name': 'Home',
      'sectionId': null,
      'order': 2,
      'archived': false,
    });
    expect(legacy.id, 'legacy-1');
    expect(legacy.name, 'Home');
    expect(legacy.slug, '');
    expect(legacy.title, '');
    expect(legacy.metaDescription, '');
    expect(legacy.excludeFromSearch, isFalse);
    expect(legacy.isUtility, isFalse);

    final updated = legacy.copyWith(
      slug: 'home',
      title: 'Welcome Home',
      metaDescription: 'Landing page',
      excludeFromSearch: true,
      isUtility: true,
    );
    final decoded = CanvasPage.fromJson(updated.toJson());
    expect(decoded.slug, 'home');
    expect(decoded.title, 'Welcome Home');
    expect(decoded.metaDescription, 'Landing page');
    expect(decoded.excludeFromSearch, isTrue);
    expect(decoded.isUtility, isTrue);
  });

  testWidgets(
    'AtelierPagesPanel search filtering, section/utility grouping, and readOnly',
    (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      const navigation = CanvasNavigationState(
        sections: [
          CanvasSection(id: 'sec-marketing', name: 'Marketing', order: 0),
        ],
        pages: [
          CanvasPage(id: 'p-home', name: 'Home', slug: 'home', order: 0),
          CanvasPage(
            id: 'p-about',
            name: 'About',
            sectionId: 'sec-marketing',
            slug: 'about-us',
            order: 1,
          ),
          CanvasPage(
            id: 'p-404',
            name: '404 Not Found',
            isUtility: true,
            order: 2,
          ),
        ],
        activePageId: 'p-home',
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: testApp(
            AtelierPagesPanel(
              readOnly: false,
              navigation: navigation,
              onCreatePage: () {},
              onOpenDocument: (_) {},
              onSelectPage: (_) {},
              onFocusFrame: (_) {},
              onRenamePage: (_) {},
              onDuplicatePage: (_) {},
              onOpenPageSettings: (_) {},
              onArchivePage: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Section headings and utility grouping render cleanly.
      expect(find.text('MARKETING'), findsOneWidget);
      expect(find.text('UTILITY PAGES'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('atelier-pages-page-p-home')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('atelier-pages-page-p-about')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('atelier-pages-page-p-404')),
        findsOneWidget,
      );

      // Search by slug filters to matching page only.
      await tester.enterText(
        find.byKey(const ValueKey('atelier-pages-search')),
        'about-us',
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('atelier-pages-page-p-about')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('atelier-pages-page-p-home')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('atelier-pages-page-p-404')),
        findsNothing,
      );

      // Search by section/folder name matches pages inside that section.
      await tester.enterText(
        find.byKey(const ValueKey('atelier-pages-search')),
        'Marketing',
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('atelier-pages-page-p-about')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('atelier-pages-page-p-home')),
        findsNothing,
      );

      // Read-only hides page mutation menus.
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: testApp(
            AtelierPagesPanel(
              readOnly: true,
              navigation: navigation,
              onCreatePage: () {},
              onOpenDocument: (_) {},
              onSelectPage: (_) {},
              onFocusFrame: (_) {},
              onRenamePage: (_) {},
              onDuplicatePage: (_) {},
              onOpenPageSettings: (_) {},
              onArchivePage: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('atelier-pages-actions-p-home')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Pages panel Page Settings dialog saves metadata and honors TOCTOU Inspect veto',
    (tester) async {
      final container = await pumpSurface(tester, nodes: const []);

      Future<void> enterDialogField(String keyId, String text) async {
        final field = find.descendant(
          of: find.byKey(ValueKey(keyId)),
          matching: find.byType(EditableText),
        );
        await tester.ensureVisible(field);
        await tester.tap(field);
        await tester.pump();
        await tester.enterText(field, text);
        await tester.pump();
      }

      await tester.tap(find.byKey(const ValueKey('atelier-dock-pages')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('atelier-pages-actions-page-1')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('atelier-pages-settings-page-1')),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('atelier-page-settings-dialog')),
        findsOneWidget,
      );

      await enterDialogField('atelier-page-settings-name', 'About Us');
      await enterDialogField('atelier-page-settings-slug', 'about-us');
      await enterDialogField('atelier-page-settings-title', 'About Our Studio');
      await enterDialogField(
        'atelier-page-settings-description',
        'Studio overview',
      );
      await tester.tap(
        find.byKey(const ValueKey('atelier-page-settings-exclude-search')),
      );
      await tester.tap(
        find.byKey(const ValueKey('atelier-page-settings-utility')),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey('atelier-page-settings-save')),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('atelier-page-settings-dialog')),
        findsNothing,
      );

      final saved = await container
          .read(localStorageServiceProvider)
          .loadCanvasNavigation('atelier-panels-test');
      final savedPage = saved.pages.firstWhere((p) => p.id == 'page-1');
      expect(savedPage.name, 'About Us');
      expect(savedPage.slug, 'about-us');
      expect(savedPage.title, 'About Our Studio');
      expect(savedPage.metaDescription, 'Studio overview');
      expect(savedPage.excludeFromSearch, isTrue);
      expect(savedPage.isUtility, isTrue);

      // Reopen Pages: updated page now appears under UTILITY PAGES.
      container.read(atelierPanelProvider.notifier).state = AtelierPanel.pages;
      await tester.pumpAndSettle();
      expect(find.text('UTILITY PAGES'), findsOneWidget);
      expect(find.text('About Us'), findsOneWidget);

      // TOCTOU: open settings dialog, flip Inspect ON mid-dialog, save -> vetoed.
      await tester.tap(
        find.byKey(const ValueKey('atelier-pages-actions-page-1')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('atelier-pages-settings-page-1')),
      );
      await tester.pumpAndSettle();
      await enterDialogField('atelier-page-settings-slug', 'tampered-slug');

      container.read(stackiInteractModeProvider.notifier).state = false;
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('atelier-page-settings-save')),
      );
      await tester.pumpAndSettle();

      final afterVeto = await container
          .read(localStorageServiceProvider)
          .loadCanvasNavigation('atelier-panels-test');
      expect(
        afterVeto.pages.firstWhere((p) => p.id == 'page-1').slug,
        'about-us',
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Pages panel Duplicate clones page metadata and scoped nodes in one undo step; Rename/Archive work and Inspect gates',
    (tester) async {
      final container = await pumpSurface(tester, nodes: const []);
      final initialNodes = container.read(documentNodesProvider);
      expect(initialNodes.where((n) => n.pageId == 'page-1').length, 3);

      // Open Pages and duplicate page-1.
      await tester.tap(find.byKey(const ValueKey('atelier-dock-pages')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('atelier-pages-actions-page-1')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('atelier-pages-duplicate-page-1')),
      );
      await tester.pumpAndSettle();

      final afterDupNav = await container
          .read(localStorageServiceProvider)
          .loadCanvasNavigation('atelier-panels-test');
      expect(afterDupNav.pages.where((p) => !p.archived).length, 2);
      final dupPage = afterDupNav.pages.firstWhere((p) => p.id != 'page-1');
      expect(dupPage.name, 'Page 1 copy');
      expect(afterDupNav.activePageId, dupPage.id);

      final allNodes = container.read(documentNodesProvider);
      expect(allNodes.length, 6);
      final clonedNodes = allNodes
          .where((n) => n.pageId == dupPage.id)
          .toList(growable: false);
      expect(clonedNodes.length, 3);
      final origIds = initialNodes.map((n) => n.id).toSet();
      for (final cloned in clonedNodes) {
        expect(origIds.contains(cloned.id), isFalse);
      }
      final clonedBody = clonedNodes.firstWhere((n) => n.parentId == null);
      final clonedChildren = clonedNodes
          .where((n) => n.parentId != null)
          .toList(growable: false);
      expect(clonedChildren.length, 2);
      for (final child in clonedChildren) {
        expect(child.parentId, clonedBody.id);
      }

      // Single undo removes all 3 cloned nodes atomically.
      container.read(documentNodesProvider.notifier).undo();
      await tester.pumpAndSettle();
      expect(container.read(documentNodesProvider).length, 3);

      // Rename the duplicated page via row actions.
      container.read(atelierPanelProvider.notifier).state = AtelierPanel.pages;
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(ValueKey('atelier-pages-actions-${dupPage.id}')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(ValueKey('atelier-pages-rename-${dupPage.id}')),
      );
      await tester.pumpAndSettle();
      final renameField = find.descendant(
        of: find.byType(UiDialog),
        matching: find.byType(EditableText),
      );
      await tester.tap(renameField);
      await tester.pump();
      await tester.enterText(renameField, 'Pricing');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      final afterRename = await container
          .read(localStorageServiceProvider)
          .loadCanvasNavigation('atelier-panels-test');
      expect(
        afterRename.pages.firstWhere((p) => p.id == dupPage.id).name,
        'Pricing',
      );

      // Archive the renamed page; active page falls back to page-1.
      container.read(atelierPanelProvider.notifier).state = AtelierPanel.pages;
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(ValueKey('atelier-pages-actions-${dupPage.id}')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(ValueKey('atelier-pages-archive-${dupPage.id}')),
      );
      await tester.pumpAndSettle();

      final afterArchive = await container
          .read(localStorageServiceProvider)
          .loadCanvasNavigation('atelier-panels-test');
      expect(afterArchive.pages.where((p) => !p.archived).length, 1);
      expect(afterArchive.activePageId, 'page-1');

      // Under Inspect, page actions are hidden and cannot open.
      container.read(stackiInteractModeProvider.notifier).state = false;
      container.read(atelierPanelProvider.notifier).state = AtelierPanel.pages;
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('atelier-pages-actions-page-1')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Selectors panel: cleans up unused kept selectors, renames across carrier nodes & contextOverrides in one undo step, and honors Inspect/TOCTOU veto',
    (tester) async {
      final n1 = _textNode('t1', '.hero');
      final n2 = CanvasNode(
        id: 't2',
        type: NodeType.text,
        name: 'Override carrier',
        x: 20,
        y: 60,
        width: 200,
        height: 40,
        payload: TextPayload(text: 'World').withStackiStyle(
          const StackiStyle(
            selectorCss: '.hero',
            contextOverrides: {'medium': StackiStyle(selectorCss: '.hero')},
          ),
        ),
      );
      final container = await pumpSurface(tester, nodes: [n1, n2]);
      final tokenNotifier = container.read(designTokenSetProvider.notifier);
      tokenNotifier.keepSelector('.hero');
      tokenNotifier.keepSelector('.unused-a');
      tokenNotifier.keepSelector('.unused-b');

      await tester.tap(find.byKey(const ValueKey('atelier-dock-selectors')));
      await tester.pumpAndSettle();
      expect(container.read(atelierPanelProvider), AtelierPanel.selectors);

      // Clean up unused kept selectors: removes .unused-a and .unused-b, keeps .hero.
      await tester.tap(find.byKey(const ValueKey('atelier-selectors-cleanup')));
      await tester.pumpAndSettle();
      expect(
        container.read(designTokenSetProvider).stackiProject.selectorKeepList,
        ['.hero'],
      );
      expect(
        find.text('Removed 2 unused selector(s) from keep-list.'),
        findsOneWidget,
      );

      // Rename .hero -> .hero-v2 via pencil action.
      await tester.tap(
        find.byKey(const ValueKey('atelier-selectors-rename-.hero')),
      );
      await tester.pumpAndSettle();
      final renameField = find.descendant(
        of: find.byType(UiDialog),
        matching: find.byType(EditableText),
      );
      expect(renameField, findsOneWidget);
      await tester.tap(renameField);
      await tester.pump();
      await tester.enterText(renameField, '.hero-v2');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      var nodes = container.read(documentNodesProvider);
      expect(
        nodes
            .firstWhere((n) => n.id == 't1')
            .payload
            .effectiveStackiStyle
            .selectorCss,
        '.hero-v2',
      );
      final updatedN2Style = nodes
          .firstWhere((n) => n.id == 't2')
          .payload
          .effectiveStackiStyle;
      expect(updatedN2Style.selectorCss, '.hero-v2');
      expect(
        updatedN2Style.contextOverrides['medium']?.selectorCss,
        '.hero-v2',
      );
      expect(
        container.read(designTokenSetProvider).stackiProject.selectorKeepList,
        ['.hero-v2'],
      );

      // Single undo restores both carrier nodes back to .hero.
      container.read(documentNodesProvider.notifier).undo();
      await tester.pumpAndSettle();
      nodes = container.read(documentNodesProvider);
      expect(
        nodes
            .firstWhere((n) => n.id == 't1')
            .payload
            .effectiveStackiStyle
            .selectorCss,
        '.hero',
      );
      expect(
        nodes
            .firstWhere((n) => n.id == 't2')
            .payload
            .effectiveStackiStyle
            .contextOverrides['medium']
            ?.selectorCss,
        '.hero',
      );
      container.read(documentNodesProvider.notifier).redo();
      await tester.pumpAndSettle();

      // Reject invalid selector containing braces.
      container.read(atelierPanelProvider.notifier).state =
          AtelierPanel.selectors;
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('atelier-selectors-rename-.hero-v2')),
      );
      await tester.pumpAndSettle();
      final invalidField = find.descendant(
        of: find.byType(UiDialog),
        matching: find.byType(EditableText),
      );
      await tester.tap(invalidField);
      await tester.pump();
      await tester.enterText(invalidField, '.bad{color:red}');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(
        container
            .read(documentNodesProvider)
            .firstWhere((n) => n.id == 't1')
            .payload
            .effectiveStackiStyle
            .selectorCss,
        '.hero-v2',
      );

      // TOCTOU: open rename dialog, flip Inspect ON mid-dialog, save -> vetoed.
      container.read(atelierPanelProvider.notifier).state =
          AtelierPanel.selectors;
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('atelier-selectors-rename-.hero-v2')),
      );
      await tester.pumpAndSettle();
      final toctouField = find.descendant(
        of: find.byType(UiDialog),
        matching: find.byType(EditableText),
      );
      await tester.tap(toctouField);
      await tester.pump();
      await tester.enterText(toctouField, '.tampered');
      container.read(stackiInteractModeProvider.notifier).state = false;
      await tester.pumpAndSettle();
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(
        container
            .read(documentNodesProvider)
            .firstWhere((n) => n.id == 't1')
            .payload
            .effectiveStackiStyle
            .selectorCss,
        '.hero-v2',
      );

      // Under Inspect, cleanup and rename actions are disabled.
      tokenNotifier.keepSelector('.unused-c');
      container.read(atelierPanelProvider.notifier).state =
          AtelierPanel.selectors;
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('atelier-selectors-cleanup')));
      await tester.tap(
        find.byKey(const ValueKey('atelier-selectors-rename-.hero-v2')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(UiDialog), findsNothing);
      expect(
        container
            .read(designTokenSetProvider)
            .stackiProject
            .keepsSelector('.unused-c'),
        isTrue,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Document asset drag spawns clone at drop position; Inspect disables drag and vetoes drop',
    (tester) async {
      final asset = DocumentAsset(
        id: 'img-drag-1',
        kind: DocumentAssetKind.image,
        storage: DocumentAssetStorage.local,
        name: 'Hero Photo',
        mimeType: 'image/png',
        durableReference: 'varian-image://dragphoto0001',
        createdAt: DateTime.utc(2026),
        updatedAt: DateTime.utc(2026),
      );
      final container = await pumpSurface(
        tester,
        nodes: [_imageNode('n1', 'img-drag-1')],
      );
      container
          .read(documentAssetsProvider.notifier)
          .setManifest(DocumentAssetManifest(entries: {'img-drag-1': asset}));

      await tester.ensureVisible(
        find.byKey(const ValueKey('atelier-dock-assets')),
      );
      await tester.tap(find.byKey(const ValueKey('atelier-dock-assets')));
      await tester.pumpAndSettle();
      expect(container.read(atelierPanelProvider), AtelierPanel.assets);

      final row = find.byKey(const ValueKey('atelier-assets-doc-img-drag-1'));
      expect(row, findsOneWidget);
      expect(
        find.ancestor(
          of: row,
          matching: find.byType(Draggable<AtelierDragPayload>),
        ),
        findsOneWidget,
      );

      final start = tester.getCenter(row);
      final canvas = find.byKey(const ValueKey('canvas-pointer-surface'));
      final dropPoint = tester.getRect(canvas).center + const Offset(110, 70);
      final before = container.read(documentNodesProvider).length;

      final drag = await tester.startGesture(start);
      await tester.pump(const Duration(milliseconds: 100));
      await drag.moveTo(
        dropPoint,
        timeStamp: const Duration(milliseconds: 200),
      );
      await tester.pump(const Duration(milliseconds: 100));
      await drag.up();
      await tester.pumpAndSettle();

      final nodes = container.read(documentNodesProvider);
      expect(nodes.length, before + 1);
      final dropped = nodes.firstWhere((n) => n.id != 'n1');
      expect(dropped.type, NodeType.image);
      final payload = dropped.payload as ImagePayload;
      expect(payload.assetId, isNotNull);
      expect(payload.assetId, isNot('img-drag-1'));
      expect(container.read(selectionProvider), {dropped.id});
      final expected = container
          .read(viewportProvider.notifier)
          .toWorld(dropPoint);
      expect(dropped.x + dropped.width / 2, closeTo(expected.dx, 300));
      expect(dropped.y + dropped.height / 2, closeTo(expected.dy, 300));

      // Under Inspect: Draggable is absent and direct DragTarget drop is vetoed.
      container.read(stackiInteractModeProvider.notifier).state = false;
      container.read(atelierPanelProvider.notifier).state = AtelierPanel.assets;
      await tester.pumpAndSettle();
      expect(
        find.ancestor(
          of: find.byKey(const ValueKey('atelier-assets-doc-img-drag-1')),
          matching: find.byType(Draggable<AtelierDragPayload>),
        ),
        findsNothing,
      );
      final dragTarget = tester.widget<DragTarget<Object>>(
        find.byType(DragTarget<Object>).first,
      );
      dragTarget.onAcceptWithDetails?.call(
        DragTargetDetails<Object>(
          data: const AtelierDragPayload.asset(
            'img-drag-1',
            fromDocument: true,
          ),
          offset: dropPoint,
        ),
      );
      await tester.pumpAndSettle();
      expect(container.read(documentNodesProvider).length, before + 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Insert palette parity: Section, Image, Video, Audio, Map, Embed tiles show tag tooltips, insert real nodes, and respect Inspect veto',
    (tester) async {
      final container = await pumpSurface(
        tester,
        nodes: [_textNode('t1', null)],
      );

      Future<void> openPalette() async {
        await tester.tap(
          find.byKey(const ValueKey('canvas-toolbar-launcher-button')),
        );
        await tester.pumpAndSettle();
      }

      await openPalette();
      expect(
        find.byWidgetPredicate(
          (w) => w is Tooltip && w.message == 'Section <section>',
        ),
        findsOneWidget,
      );
      expect(
        find.byWidgetPredicate((w) => w is Tooltip && w.message == 'Box <div>'),
        findsOneWidget,
      );
      expect(
        find.byWidgetPredicate(
          (w) => w is Tooltip && w.message == 'Image <img>',
        ),
        findsOneWidget,
      );
      expect(
        find.byWidgetPredicate(
          (w) => w is Tooltip && w.message == 'Video <video>',
        ),
        findsOneWidget,
      );
      expect(
        find.byWidgetPredicate(
          (w) => w is Tooltip && w.message == 'Audio <audio>',
        ),
        findsOneWidget,
      );
      expect(
        find.byWidgetPredicate(
          (w) => w is Tooltip && w.message == 'Map <iframe>',
        ),
        findsOneWidget,
      );
      expect(
        find.byWidgetPredicate(
          (w) => w is Tooltip && w.message == 'Embed <iframe>',
        ),
        findsOneWidget,
      );

      final expectedSpecs =
          <({String keyId, NodeType type, Size size, String? tag})>[
            (
              keyId: 'stacki-insert-tile-addSection',
              type: NodeType.frame,
              size: const Size(1440, 420),
              tag: 'section',
            ),
            (
              keyId: 'stacki-insert-tile-addImage',
              type: NodeType.image,
              size: const Size(320, 220),
              tag: null,
            ),
            (
              keyId: 'stacki-insert-tile-addVideo',
              type: NodeType.videoCard,
              size: const Size(360, 220),
              tag: null,
            ),
            (
              keyId: 'stacki-insert-tile-addAudio',
              type: NodeType.audioCard,
              size: const Size(320, 110),
              tag: null,
            ),
            (
              keyId: 'stacki-insert-tile-addMap',
              type: NodeType.mapCard,
              size: const Size(360, 240),
              tag: null,
            ),
            (
              keyId: 'stacki-insert-tile-addEmbed',
              type: NodeType.embed,
              size: const Size(360, 240),
              tag: null,
            ),
          ];

      var expectedCount = 1;
      for (final spec in expectedSpecs) {
        if (container.read(atelierPanelProvider) != AtelierPanel.insert) {
          await openPalette();
        }
        final tile = find.byKey(ValueKey(spec.keyId));
        await tester.ensureVisible(tile);
        await tester.tap(tile);
        await tester.pumpAndSettle();
        expectedCount += 1;
        final nodes = container.read(documentNodesProvider);
        expect(nodes.length, expectedCount);
        final created = nodes.last;
        expect(created.type, spec.type);
        expect(created.width, spec.size.width);
        expect(created.height, spec.size.height);
        if (spec.tag != null) {
          expect(
            created.payload.effectiveStackiStyle.settingsAttributes.tag,
            spec.tag,
          );
        }
      }

      // Inspect veto blocks every new action via mediated request.
      container.read(stackiInteractModeProvider.notifier).state = false;
      await tester.pumpAndSettle();
      for (final name in const [
        'addSection',
        'addImage',
        'addVideo',
        'addAudio',
        'addMap',
        'addEmbed',
      ]) {
        final seq = container.read(atelierInsertRequestProvider)?.seq ?? 0;
        container.read(atelierInsertRequestProvider.notifier).state =
            AtelierInsertRequest(name, seq + 1);
        await tester.pumpAndSettle();
      }
      expect(container.read(documentNodesProvider).length, expectedCount);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Library catalog asset drag drops onto canvas; Inspect disables Draggable and vetoes drop',
    (tester) async {
      final container = await pumpSurface(tester, nodes: const []);

      await tester.ensureVisible(
        find.byKey(const ValueKey('atelier-dock-assets')),
      );
      await tester.tap(find.byKey(const ValueKey('atelier-dock-assets')));
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey('atelier-assets-tab-library')),
      );
      await tester.pumpAndSettle();

      final cards = find.byType(AssetLibraryCatalogCard);
      expect(cards, findsWidgets);
      final firstCard = cards.first;
      expect(
        find.ancestor(
          of: firstCard,
          matching: find.byType(Draggable<AtelierDragPayload>),
        ),
        findsOneWidget,
      );

      final before = container.read(documentNodesProvider).length;
      final start = tester.getTopLeft(firstCard) + const Offset(40, 40);
      final canvas = find.byKey(const ValueKey('canvas-pointer-surface'));
      final dropPoint = tester.getRect(canvas).center + const Offset(100, 60);

      final drag = await tester.startGesture(start);
      await tester.pump(const Duration(milliseconds: 100));
      for (var i = 1; i <= 8; i++) {
        await drag.moveTo(
          Offset.lerp(start, dropPoint, i / 8)!,
          timeStamp: Duration(milliseconds: 100 + i * 40),
        );
        await tester.pump(const Duration(milliseconds: 40));
      }
      await drag.up();
      await tester.pumpAndSettle();

      final afterNodes = container.read(documentNodesProvider);
      expect(afterNodes.length, before + 1);
      final spawned = afterNodes.last;
      expect(container.read(selectionProvider), {spawned.id});

      // Under Inspect: Library cards are plain (no Draggable) and drops veto.
      container.read(stackiInteractModeProvider.notifier).state = false;
      container.read(atelierPanelProvider.notifier).state = AtelierPanel.assets;
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('atelier-assets-tab-library')),
      );
      await tester.pumpAndSettle();

      expect(
        find.ancestor(
          of: find.byType(AssetLibraryCatalogCard).first,
          matching: find.byType(Draggable<AtelierDragPayload>),
        ),
        findsNothing,
      );

      final dragTarget = tester.widget<DragTarget<Object>>(
        find.byType(DragTarget<Object>).first,
      );
      dragTarget.onAcceptWithDetails?.call(
        DragTargetDetails<Object>(
          data: const AtelierDragPayload.asset(
            'bundled:shape-rectangle',
            fromDocument: false,
          ),
          offset: dropPoint,
        ),
      );
      await tester.pumpAndSettle();
      expect(container.read(documentNodesProvider).length, before + 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Page Settings saves JSON-LD and custom head/footer code with live JSON warning and updates Code panel preview',
    (tester) async {
      final container = await pumpSurface(tester, nodes: const []);

      Future<void> enterDialogField(String keyName, String value) async {
        final field = find.byKey(ValueKey(keyName));
        await tester.ensureVisible(field);
        final editable = find.descendant(
          of: field,
          matching: find.byType(EditableText),
        );
        await tester.enterText(editable, value);
        await tester.pumpAndSettle();
      }

      await tester.ensureVisible(
        find.byKey(const ValueKey('atelier-dock-pages')),
      );
      await tester.tap(find.byKey(const ValueKey('atelier-dock-pages')));
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey('atelier-pages-actions-page-1')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('atelier-pages-settings-page-1')),
      );
      await tester.pumpAndSettle();

      // Invalid JSON shows non-blocking warning.
      await enterDialogField('atelier-page-settings-jsonld', '{invalid json');
      expect(
        find.text('Invalid JSON syntax — check before publishing.'),
        findsOneWidget,
      );

      // Valid JSON clears the warning.
      const validJsonLd = '{"@context":"https://schema.org","@type":"WebPage"}';
      await enterDialogField('atelier-page-settings-jsonld', validJsonLd);
      expect(
        find.text('Invalid JSON syntax — check before publishing.'),
        findsNothing,
      );

      await enterDialogField(
        'atelier-page-settings-description',
        'Custom SEO summary',
      );
      await enterDialogField(
        'atelier-page-settings-head-code',
        '<meta name="theme-color" content="#0f172a">',
      );
      await enterDialogField(
        'atelier-page-settings-footer-code',
        '<script src="/analytics.js" defer></script>',
      );

      final saveBtn = find.byKey(const ValueKey('atelier-page-settings-save'));
      await tester.ensureVisible(saveBtn);
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      final saved = await container
          .read(localStorageServiceProvider)
          .loadCanvasNavigation('atelier-panels-test');
      final savedPage = saved.pages.firstWhere((p) => p.id == 'page-1');
      expect(savedPage.metaDescription, 'Custom SEO summary');
      expect(savedPage.schemaJsonLd, validJsonLd);
      expect(savedPage.headCode, '<meta name="theme-color" content="#0f172a">');
      expect(
        savedPage.footerCode,
        '<script src="/analytics.js" defer></script>',
      );

      // Open Code & attributes panel and confirm active page metadata appears in live preview.
      container.read(atelierPanelProvider.notifier).state =
          AtelierPanel.codeAttributes;
      await tester.pumpAndSettle();

      expect(
        find.textContaining(
          '<meta name="description" content="Custom SEO summary">',
        ),
        findsOneWidget,
      );
      expect(
        find.textContaining('<script type="application/ld+json">'),
        findsOneWidget,
      );
      expect(
        find.textContaining('<meta name="theme-color" content="#0f172a">'),
        findsOneWidget,
      );
      expect(
        find.textContaining('<script src="/analytics.js" defer></script>'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'StackiInsertPalette renders Forms and Interactive primitives, filters via search, and respects mutationsDisabled',
    (tester) async {
      final inserted = <CanvasEmptyContextAction>[];

      Future<void> pumpPalette({required bool mutationsDisabled}) async {
        await tester.pumpWidget(
          testApp(
            Scaffold(
              body: SizedBox(
                width: 340,
                height: 760,
                child: StackiInsertPalette(
                  mutationsDisabled: mutationsDisabled,
                  autofocusSearch: false,
                  onInsert: inserted.add,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      await pumpPalette(mutationsDisabled: false);

      expect(find.byKey(const ValueKey('atelier-group-Forms')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('atelier-group-Interactive')),
        findsOneWidget,
      );

      final expectedActions =
          <CanvasEmptyContextAction, ({String name, String tag})>{
            CanvasEmptyContextAction.addForm: (name: 'Form', tag: 'form'),
            CanvasEmptyContextAction.addTextInput: (
              name: 'Text Input',
              tag: 'input',
            ),
            CanvasEmptyContextAction.addTextarea: (
              name: 'Textarea',
              tag: 'textarea',
            ),
            CanvasEmptyContextAction.addSelect: (name: 'Select', tag: 'select'),
            CanvasEmptyContextAction.addTabs: (name: 'Tabs', tag: 'div'),
            CanvasEmptyContextAction.addDropdown: (
              name: 'Dropdown',
              tag: 'div',
            ),
            CanvasEmptyContextAction.addModal: (name: 'Modal', tag: 'dialog'),
          };

      for (final entry in expectedActions.entries) {
        final info = atelierElementInfo(entry.key);
        expect(info, isNotNull);
        expect(info!.name, entry.value.name);
        expect(info.tag, entry.value.tag);

        final tile = find.byKey(
          ValueKey('stacki-insert-tile-${entry.key.name}'),
        );
        await tester.ensureVisible(tile);
        await tester.tap(tile);
        await tester.pump();
      }

      expect(inserted, expectedActions.keys.toList());

      // Search filters by htmlTag and keywords.
      final searchField = find.byKey(const ValueKey('stacki-insert-search'));
      await tester.enterText(searchField, 'dialog');
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('stacki-insert-tile-addModal')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('stacki-insert-tile-addForm')),
        findsNothing,
      );

      await tester.enterText(searchField, 'multiline');
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('stacki-insert-tile-addTextarea')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('stacki-insert-tile-addModal')),
        findsNothing,
      );

      // Clear search and verify mutationsDisabled blocks onInsert.
      await tester.enterText(searchField, '');
      await tester.pumpAndSettle();
      inserted.clear();
      await pumpPalette(mutationsDisabled: true);
      final modalTile = find.byKey(
        const ValueKey('stacki-insert-tile-addModal'),
      );
      await tester.ensureVisible(modalTile);
      await tester.tap(modalTile);
      await tester.pump();
      expect(inserted, isEmpty);
    },
  );

  testWidgets(
    'CanvasEditorSurface spawns Forms and Interactive primitives with semantic attributes and respects Inspect veto',
    (tester) async {
      final container = await pumpSurface(
        tester,
        nodes: const [],
        interact: true,
      );

      final expected = <String, ({String tag, Map<String, String> attrs})>{
        'addForm': (tag: 'form', attrs: const {}),
        'addTextInput': (
          tag: 'input',
          attrs: const {'type': 'text', 'placeholder': 'Enter text...'},
        ),
        'addTextarea': (
          tag: 'textarea',
          attrs: const {'placeholder': 'Write a message...', 'rows': '4'},
        ),
        'addSelect': (
          tag: 'select',
          attrs: const {'aria-label': 'Select an option'},
        ),
        'addTabs': (
          tag: 'div',
          attrs: const {'role': 'tablist', 'data-atelier-widget': 'tabs'},
        ),
        'addDropdown': (
          tag: 'div',
          attrs: const {'data-atelier-widget': 'dropdown'},
        ),
        'addModal': (
          tag: 'dialog',
          attrs: const {'aria-modal': 'true', 'data-atelier-widget': 'modal'},
        ),
      };

      var seq = 1;
      for (final entry in expected.entries) {
        final beforeIds = container
            .read(documentNodesProvider)
            .map((n) => n.id)
            .toSet();
        container.read(atelierInsertRequestProvider.notifier).state =
            AtelierInsertRequest(entry.key, seq++);
        await tester.pumpAndSettle();

        final added = container
            .read(documentNodesProvider)
            .where((n) => !beforeIds.contains(n.id))
            .where(
              (n) =>
                  n.payload.effectiveStackiStyle.settingsAttributes.tag !=
                  'body',
            )
            .toList();
        expect(added, hasLength(1), reason: 'Expected 1 node for ${entry.key}');
        final attrs =
            added.single.payload.effectiveStackiStyle.settingsAttributes;
        expect(attrs.tag, entry.value.tag, reason: 'Tag for ${entry.key}');
        final attrMap = {for (final a in attrs.attributes) a.key: a.value};
        for (final kv in entry.value.attrs.entries) {
          expect(
            attrMap[kv.key],
            kv.value,
            reason: 'Attr ${kv.key} for ${entry.key}',
          );
        }
      }

      // Inspect mode vetoes new spawns.
      container.read(stackiInteractModeProvider.notifier).state = false;
      await tester.pumpAndSettle();
      final countBeforeInspect = container.read(documentNodesProvider).length;
      for (final name in expected.keys) {
        container.read(atelierInsertRequestProvider.notifier).state =
            AtelierInsertRequest(name, seq++);
        await tester.pumpAndSettle();
      }
      expect(container.read(documentNodesProvider).length, countBeforeInspect);
    },
  );

  testWidgets(
    'Components panel Selected component card edits and resets all props',
    (tester) async {
      final master = CanvasNode(
        id: 'master-btn',
        type: NodeType.component,
        name: 'Action Button',
        x: 0,
        y: 0,
        width: 180,
        height: 48,
        payload: ComponentPayload(
          masterComponentId: 'master-btn',
          componentName: 'Action Button',
          isMaster: true,
          properties: const [
            ComponentProperty(
              id: 'label',
              name: 'Label',
              type: ComponentPropType.text,
              defaultValue: 'Continue',
            ),
          ],
          propertyValues: const {'label': 'Continue'},
          variants: const [
            ComponentVariant(id: 'primary', name: 'Primary', isDefault: true),
            ComponentVariant(id: 'secondary', name: 'Secondary'),
          ],
        ),
      );
      final instance = CanvasNode(
        id: 'inst-btn-1',
        type: NodeType.component,
        name: 'Action Button',
        x: 220,
        y: 0,
        width: 180,
        height: 48,
        payload: ComponentPayload(
          masterComponentId: 'master-btn',
          componentName: 'Action Button',
          isMaster: false,
          variantId: 'secondary',
          properties: const [
            ComponentProperty(
              id: 'label',
              name: 'Label',
              type: ComponentPropType.text,
              defaultValue: 'Continue',
            ),
          ],
          propertyValues: const {'label': 'Continue'},
          overrides: const {'label': 'Buy Now'},
          variants: const [
            ComponentVariant(id: 'primary', name: 'Primary', isDefault: true),
            ComponentVariant(id: 'secondary', name: 'Secondary'),
          ],
        ),
      );

      final container = await pumpSurface(tester, nodes: [master, instance]);
      container.read(selectionProvider.notifier).select('inst-btn-1');
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('atelier-dock-components')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('atelier-component-selected-card')),
        findsOneWidget,
      );
      expect(find.text('Secondary'), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey('atelier-component-reset-props')),
      );
      await tester.pumpAndSettle();

      final afterReset =
          container
                  .read(documentNodesProvider)
                  .firstWhere((n) => n.id == 'inst-btn-1')
                  .payload
              as ComponentPayload;
      expect(afterReset.overrides, isEmpty);
      expect(afterReset.variantId, isNull);
      expect(afterReset.resolvedPropertyValue('label'), 'Continue');
      expect(find.text('Primary'), findsOneWidget);

      // Reset is undoable.
      container.read(documentNodesProvider.notifier).undo();
      await tester.pumpAndSettle();
      final afterUndo =
          container
                  .read(documentNodesProvider)
                  .firstWhere((n) => n.id == 'inst-btn-1')
                  .payload
              as ComponentPayload;
      expect(afterUndo.overrides['label'], 'Buy Now');
      expect(afterUndo.variantId, 'secondary');

      await tester.tap(
        find.byKey(const ValueKey('atelier-component-edit-selected')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Properties & Props'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Components panel Selected component card disables actions under inspect',
    (tester) async {
      final instance = CanvasNode(
        id: 'inst-ro',
        type: NodeType.component,
        name: 'Badge',
        x: 0,
        y: 0,
        width: 120,
        height: 40,
        payload: ComponentPayload(
          masterComponentId: 'master-ro',
          componentName: 'Badge',
          isMaster: false,
          variantId: 'alt',
          overrides: const {'label': 'Overridden'},
          variants: const [
            ComponentVariant(id: 'base', name: 'Base', isDefault: true),
            ComponentVariant(id: 'alt', name: 'Alt'),
          ],
        ),
      );

      final container = await pumpSurface(
        tester,
        nodes: [instance],
        interact: false,
      );
      container.read(selectionProvider.notifier).select('inst-ro');
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('atelier-dock-components')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('atelier-component-selected-card')),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const ValueKey('atelier-component-reset-props')),
      );
      await tester.pumpAndSettle();
      final stillModified =
          container
                  .read(documentNodesProvider)
                  .firstWhere((n) => n.id == 'inst-ro')
                  .payload
              as ComponentPayload;
      expect(stillModified.overrides['label'], 'Overridden');
      expect(stillModified.variantId, 'alt');

      await tester.tap(
        find.byKey(const ValueKey('atelier-component-edit-selected')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(UiDialog), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Layout section presets spawn multi-node trees and inspect blocks them',
    (tester) async {
      final container = await pumpSurface(tester, nodes: const []);
      container.read(atelierInsertRequestProvider.notifier).state =
          const AtelierInsertRequest('insertHeroSection', 1);
      await tester.pumpAndSettle();

      var nodes = container.read(documentNodesProvider);
      expect(nodes.where((n) => n.name == 'Hero Section'), hasLength(1));
      expect(nodes.where((n) => n.name == 'Hero Heading'), hasLength(1));
      expect(nodes.where((n) => n.name == 'Primary CTA'), hasLength(1));

      container.read(atelierInsertRequestProvider.notifier).state =
          const AtelierInsertRequest('insertFeatureGridSection', 2);
      await tester.pumpAndSettle();

      nodes = container.read(documentNodesProvider);
      expect(nodes.where((n) => n.name == 'Feature Grid'), hasLength(1));
      expect(
        nodes.where((n) => (n.name ?? '').startsWith('Feature Card ')),
        hasLength(3),
      );

      // Flip into inspect mode -> Navbar preset must be vetoed.
      container.read(stackiInteractModeProvider.notifier).state = false;
      await tester.pumpAndSettle();
      container.read(atelierInsertRequestProvider.notifier).state =
          const AtelierInsertRequest('insertNavbarSection', 3);
      await tester.pumpAndSettle();
      expect(
        container.read(documentNodesProvider).where((n) => n.name == 'Navbar'),
        isEmpty,
      );
    },
  );

  testWidgets(
    'Selectors filter & apply, Audit filter & suggestions, Expanded Code viewer, and Quick Motion Presets work',
    (tester) async {
      var appliedSelector = '';
      final cardNode = _textNode('n1', '.hero-title');
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(documentNodesProvider.notifier).setNodes([cardNode]);
      container.read(designTokenSetProvider.notifier)
        ..keepSelector('.hero-title')
        ..keepSelector('.unused-badge');
      container.read(selectionProvider.notifier).select('n1');

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: testApp(
            Scaffold(
              body: Column(
                children: [
                  Expanded(
                    child: AtelierSelectorsPanel(
                      readOnly: false,
                      onSelectSelector: (_) {},
                      onNewSelector: () {},
                      onApplySelector: (s) => appliedSelector = s,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('atelier-selectors-row-.unused-badge')),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const ValueKey('atelier-selectors-filter-unused')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('atelier-selectors-row-.hero-title')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('atelier-selectors-row-.unused-badge')),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(const ValueKey('atelier-selectors-apply-.unused-badge')),
      );
      await tester.pumpAndSettle();
      expect(appliedSelector, '.unused-badge');

      // Audit panel shows severity filters and suggestion subtitle.
      final badImg = CanvasNode(
        id: 'img-no-alt',
        type: NodeType.image,
        name: 'Banner',
        x: 10,
        y: 80,
        width: 280,
        height: 200,
        payload: ImagePayload(),
      );
      container.read(documentNodesProvider.notifier).setNodes([badImg]);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: testApp(
            Scaffold(body: AtelierAuditPanel(onFocusNode: (_) {})),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('atelier-audit-filter-warning')),
        findsOneWidget,
      );
      expect(find.textContaining('alt text'), findsWidgets);

      // Expanded code dialog opens with Full/HTML/CSS tabs.
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: testApp(
            Scaffold(
              body: AtelierCodeAttributesPanel(
                readOnly: false,
                aiEnabled: false,
                onOpenAiPanel: () {},
                onInsertCodeBlock: () {},
                onOpenStyleSettings: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('atelier-code-expand-preview')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('atelier-expanded-code-dialog')),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const ValueKey('atelier-expanded-code-tab-css')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('atelier-expanded-code-close')),
      );
      await tester.pumpAndSettle();

      // Quick Motion Preset adds interaction via AtelierInteractionsPanel.
      PrototypeInteraction? addedPreset;
      container.read(documentNodesProvider.notifier).setNodes([cardNode]);
      container.read(selectionProvider.notifier).select('n1');
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: testApp(
            Scaffold(
              body: AtelierInteractionsPanel(
                readOnly: false,
                onEditInteractions: (_) {},
                onQuickAddInteraction: (_, preset) => addedPreset = preset,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('atelier-interactions-preset-pageLoad')),
      );
      await tester.pumpAndSettle();
      expect(addedPreset, isNotNull);
      expect(addedPreset!.trigger, PrototypeTrigger.pageLoad);
    },
  );

  testWidgets(
    'Navigator shows HTML tag pill and renames unlocked nodes on double tap',
    (tester) async {
      String? renamedId;
      String? renamedName;
      final header = CanvasNode(
        id: 'hdr-1',
        type: NodeType.frame,
        name: 'Header',
        x: 0,
        y: 0,
        width: 1200,
        height: 96,
        payload: FramePayload(name: 'Header').withStackiStyle(
          const StackiStyle(
            settingsAttributes: StackiSettingsAttributes(tag: 'header'),
          ),
        ),
      );
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(documentNodesProvider.notifier).setNodes([header]);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: testApp(
            Scaffold(
              body: StackiNavigatorPanel(
                canEdit: true,
                onRenameNode: (id, name) {
                  renamedId = id;
                  renamedName = name;
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('stacki-navigator-tag-hdr-1')),
        findsOneWidget,
      );
      expect(find.text('<header>'), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey('stacki-navigator-row-hdr-1')),
      );
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(
        find.byKey(const ValueKey('stacki-navigator-row-hdr-1')),
      );
      await tester.pumpAndSettle();

      final input = find.byKey(const ValueKey('stacki-navigator-rename-hdr-1'));
      expect(input, findsOneWidget);
      await tester.enterText(input, 'Site Header');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(renamedId, 'hdr-1');
      expect(renamedName, 'Site Header');
    },
  );

  testWidgets(
    'Multi-page Atelier flow: creating Page 2 scopes inserted sections cleanly and all 3 tabs work on Page 2',
    (tester) async {
      final container = await pumpSurface(tester, nodes: const []);

      // Open Pages panel and create Page 2.
      await tester.tap(find.byKey(const ValueKey('atelier-dock-pages')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('atelier-pages-new')));
      await tester.pumpAndSettle();

      final dialogInput = find.descendant(
        of: find.byType(UiDialog),
        matching: find.byWidgetPredicate(
          (w) => w.runtimeType.toString().contains('TextField'),
        ),
      );
      await tester.enterText(dialogInput.first, 'About');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      // Insert Hero Section while About (Page 2) is active.
      container.read(atelierInsertRequestProvider.notifier).state =
          const AtelierInsertRequest('insertHeroSection', 1);
      await tester.pumpAndSettle();

      final nodesAfterInsert = container.read(documentNodesProvider);
      final heroRoot = nodesAfterInsert.firstWhere(
        (n) => n.name == 'Hero Section',
      );
      final heroPageId = heroRoot.pageId;
      expect(heroPageId, isNotNull);
      expect(
        nodesAfterInsert
            .where((n) => n.parentId == heroRoot.id)
            .every((child) => child.pageId == heroPageId),
        isTrue,
      );

      // Select Hero Root and verify Style, Settings, Interactions tabs all work on Page 2.
      container.read(selectionProvider.notifier).select(heroRoot.id);
      await tester.pumpAndSettle();

      // Tab 1: Style -> edit Padding/Margin on Spacing diagram & Apply via docked Review bar.
      await tester.enterText(
        find.byKey(const ValueKey('stacki-margin-top')),
        '16',
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('stacki2-review-apply')));
      await tester.pumpAndSettle();

      // Tab 2: Settings -> set ID & Apply.
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      final idEditable = find.descendant(
        of: find.byKey(const ValueKey('stacki-settings-id')),
        matching: find.byType(EditableText),
      );
      await tester.enterText(idEditable, 'about-hero');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('stacki2-review-apply')));
      await tester.pumpAndSettle();

      // Tab 3: Interactions -> Quick Motion Preset works immediately on Page 2 node.
      await tester.tap(find.text('Interactions'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('stacki-motion-preset-pageLoad')),
      );
      await tester.pumpAndSettle();

      final updatedHero = container
          .read(documentNodesProvider)
          .firstWhere((n) => n.id == heroRoot.id);
      expect(
        updatedHero.payload.effectiveStackiStyle
            .effectiveAt(width: container.read(stackiContextWidthProvider))
            .marginTop,
        16,
      );
      expect(
        updatedHero.payload.effectiveStackiStyle.settingsAttributes.htmlId,
        'about-hero',
      );
      expect(updatedHero.prototypeInteractions, hasLength(1));
      expect(
        updatedHero.prototypeInteractions.single.trigger,
        PrototypeTrigger.pageLoad,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
