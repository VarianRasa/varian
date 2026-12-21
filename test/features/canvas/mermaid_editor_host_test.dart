import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_services.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_panel_controller.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_surface.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';

import '../../test_app.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('opens and saves the Mermaid editor from a compact Canvas host', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    const originalSource = 'flowchart TD\n  A[Start] --> B[End]';
    final node = CanvasNode(
      id: 'host-mermaid',
      type: NodeType.mermaid,
      x: 0,
      y: 0,
      width: 320,
      height: 220,
      payload: MermaidPayload(source: originalSource, sourceRevision: 4),
    );
    final container = ProviderContainer(
      overrides: [
        documentNodesProvider.overrideWith(
          (ref) => DocumentNodesNotifier(ref, initialNodes: [node]),
        ),
      ],
    );
    addTearDown(container.dispose);
    final panelController = CanvasEditorPanelController(
      initialShowLayers: false,
      initialShowInspector: false,
    );
    addTearDown(panelController.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: testApp(
          CanvasEditorSurface(
            projectId: 'mermaid-host-test',
            services: CanvasEditorServices.embedded,
            panelController: panelController,
          ),
        ),
      ),
    );
    await tester.pump();

    final nodeLayer = find.byKey(
      const ValueKey('canvas-node-layer-host-mermaid'),
    );
    expect(nodeLayer, findsOneWidget);

    final nodeCenter = tester.getRect(nodeLayer).center;
    await tester.tapAt(nodeCenter);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(nodeCenter);
    await tester.pumpAndSettle();

    final editor = find.byKey(
      const ValueKey('mermaid-inline-editor-host-mermaid'),
    );
    expect(editor, findsOneWidget);
    final sourceField = find.descendant(
      of: editor,
      matching: find.byType(TextField),
    );
    expect(sourceField, findsOneWidget);
    expect(
      tester.widget<TextField>(sourceField).controller!.text,
      originalSource,
    );

    final viewport = const Rect.fromLTWH(0, 0, 390, 844);
    final dock = tester.getRect(editor);
    expect(dock.left, greaterThanOrEqualTo(viewport.left));
    expect(dock.top, greaterThanOrEqualTo(viewport.top));
    expect(dock.right, lessThanOrEqualTo(viewport.right));
    expect(dock.bottom, lessThanOrEqualTo(viewport.bottom));

    const updatedSource = 'flowchart LR\n  A[Start] --> C[Review]';
    await tester.enterText(sourceField, updatedSource);
    await tester.tap(find.descendant(of: editor, matching: find.text('Save')));
    await tester.pumpAndSettle();

    final updatedPayload =
        container.read(documentNodesProvider).single.payload as MermaidPayload;
    expect(updatedPayload.source, updatedSource);
    expect(updatedPayload.sourceRevision, 5);
    expect(find.byType(CanvasEditorSurface), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
