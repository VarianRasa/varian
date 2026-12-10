import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/data/local/local_storage_service.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_services.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_surface.dart';
import 'package:varian/features/canvas/state/autosave_controller.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/selection_provider.dart';
import 'package:varian/features/templates/domain/project_template.dart';

import '../../test_app.dart';

const _headerOnlyCanvasServices = CanvasEditorServices(
  showProjectHeader: true,
  showLayersByDefault: true,
  enableAutosave: false,
  enableCloudSync: false,
  enableCollaboration: false,
  enableAiStudio: false,
  trackVideoObjectUrls: false,
  enableExport: false,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('Canvas opens and inserts a saved local template', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    const projectId = 'saved-template-canvas-host';
    final storage = LocalStorageService();
    await storage.saveProjectTemplates(
      projectId,
      ProjectTemplateCatalog(
        templates: [
          ProjectTemplate(
            id: 'personal:welcome-kit',
            name: 'Welcome kit',
            description: 'A local canvas starter',
            scope: ProjectTemplateScope.personal,
            diagramTemplateId: 'flowchart',
            createdAt: DateTime.utc(2026, 11, 27),
            updatedAt: DateTime.utc(2026, 11, 27),
          ),
        ],
      ),
    );
    final container = ProviderContainer(
      overrides: [localStorageServiceProvider.overrideWithValue(storage)],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: testApp(
          const CanvasEditorSurface(
            projectId: projectId,
            services: CanvasEditorServices.embedded,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final pointerSurface = find.byKey(const ValueKey('canvas-pointer-surface'));
    expect(pointerSurface, findsOneWidget);
    final rightClick = await tester.startGesture(
      tester.getRect(pointerSurface).center,
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryMouseButton,
    );
    await rightClick.up();
    await tester.pumpAndSettle();

    // Empty-canvas menu nests Insert Saved Template under the Templates
    // submenu (hover/tap the Templates row to drill in).
    expect(find.text('Templates'), findsOneWidget);
    await tester.tap(find.text('Templates'));
    await tester.pumpAndSettle();
    expect(find.text('Insert Saved Template'), findsOneWidget);
    await tester.tap(find.text('Insert Saved Template'));
    await tester.pumpAndSettle();

    expect(find.text('INSERT SAVED TEMPLATE'), findsOneWidget);
    expect(find.text('Welcome kit'), findsOneWidget);
    // Picker renders as UiDialog (shadcn SurfaceCard), not a Material Dialog.
    final dialog = tester.getRect(find.byType(UiDialog).first);
    expect(dialog.left, greaterThanOrEqualTo(0));
    expect(dialog.top, greaterThanOrEqualTo(0));
    expect(dialog.right, lessThanOrEqualTo(1280));
    expect(dialog.bottom, lessThanOrEqualTo(900));

    await tester.tap(find.text('Welcome kit'));
    await tester.pumpAndSettle();

    expect(container.read(documentNodesProvider), isNotEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Canvas saves a selected node as a local template', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    const projectId = 'save-template-canvas-host';
    const nodeId = 'selected-template-node';
    final storage = LocalStorageService();
    final node = CanvasNode(
      id: nodeId,
      type: NodeType.rectangle,
      x: 40,
      y: 50,
      width: 120,
      height: 80,
      payload: ShapePayload(label: 'Selected shape'),
    );
    final container = ProviderContainer(
      overrides: [
        localStorageServiceProvider.overrideWithValue(storage),
        documentNodesProvider.overrideWith(
          (ref) => DocumentNodesNotifier(ref, initialNodes: [node]),
        ),
        selectionProvider.overrideWith((ref) {
          return SelectionNotifier()..select(nodeId);
        }),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: testApp(
          const CanvasEditorSurface(
            projectId: projectId,
            services: _headerOnlyCanvasServices,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('canvas-settings-menu')));
    await tester.pumpAndSettle();
    final saveTemplateAction = find.text('Save Selection as Template');
    await tester.ensureVisible(saveTemplateAction);
    await tester.pumpAndSettle();
    await tester.tap(saveTemplateAction);
    await tester.pumpAndSettle();

    final nameField = find.byWidgetPredicate(
      (widget) => widget is UiTextField && widget.label == 'Template name',
    );
    expect(nameField, findsOneWidget);
    await tester.enterText(nameField, 'Canvas Library');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save template'));
    await tester.pumpAndSettle();

    final saved = (await storage.loadProjectTemplates(
      projectId,
    )).templates.where((template) => template.name == 'Canvas Library').single;
    expect(saved.selectionNodes.map((item) => item.id), [nodeId]);
    expect(tester.takeException(), isNull);
  });
}
