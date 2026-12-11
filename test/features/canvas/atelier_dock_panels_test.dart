import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/domain/models/component_payload.dart';
import 'package:varian/domain/models/design_tokens.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/stacki_style.dart';
import 'package:varian/features/canvas/domain/canvas_navigation.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_services.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_surface.dart';
import 'package:varian/features/canvas/state/design_token_provider.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/selection_provider.dart';
import 'package:varian/features/canvas/state/stacki_preview_provider.dart';
import 'package:varian/features/canvas/state/workspace_studio_provider.dart';
import 'package:varian/features/canvas/presentation/widgets/atelier_dock_panels.dart';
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
    CanvasNavigationState navigation = const CanvasNavigationState(),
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
            services: const CanvasEditorServices(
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
    expect(container.read(stackiContextWidthProvider), 1440);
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
}
