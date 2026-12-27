import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_services.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_surface.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/workspace_studio_provider.dart';

import '../../test_app.dart';
import 'select_workspace_studio.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });
  testWidgets(
    'Drawing Studio mounts full Paper Studio inline on main Canvas Page, syncs layers to DrawingPaper on mode exit, and resumes seamlessly on return',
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
              projectId: 'inline-drawing-studio-lifecycle-test',
              services: CanvasEditorServices.embedded,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Initially in Canvas mode: no inline Drawing Studio mounted.
      expect(
        find.byKey(const ValueKey('drawing-studio-inline-canvas-workspace')),
        findsNothing,
      );

      // Switch to Drawing Studio category -> auto-creates a DrawingPaper node
      // and mounts the unified inline Pro Drawing Studio directly on the Canvas Page.
      await selectWorkspaceStudio(tester, WorkspaceStudioMode.drawing);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('drawing-studio-inline-canvas-workspace')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('inline-drawing-studio-header-bar')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('inline-drawing-studio-tool-rail')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('right-drawing-studio-tabs')),
        findsOneWidget,
      );

      final initialPapers = container
          .read(documentNodesProvider)
          .where((n) => n.type == NodeType.drawingPaper)
          .toList();
      expect(initialPapers, hasLength(1));
      final paperId = initialPapers.single.id;
      expect(container.read(activeDrawingStudioNodeIdProvider), paperId);

      // Progressive-disclosure contextual header adapts when switching tools
      // from the floating Pro Tool Rail.
      await tester.tap(
        find.byKey(const ValueKey('inline-studio-tool-liquify')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Push'), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey('inline-studio-tool-gradient')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Linear'), findsOneWidget);
      expect(find.text('Radial'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('inline-studio-tool-brush')));
      await tester.pumpAndSettle();

      // Right inspector unified tabs: switch to Layers tab and add a new layer.
      await tester.tap(find.byKey(const ValueKey('right-studio-tab-layers')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('drawing-studio-layer-panel-frame')),
        findsOneWidget,
      );
      await tester.tap(find.byTooltip('Add New Layer'));
      await tester.pumpAndSettle();

      // Switch to Color tab and verify Pro Color Studio renders cleanly inside
      // the unified right panel with zero overflow.
      await tester.tap(find.byKey(const ValueKey('right-studio-tab-color')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('studio-color-hex-field')),
        findsOneWidget,
      );

      // Switch back to Brush tab.
      await tester.tap(find.byKey(const ValueKey('right-studio-tab-brush')));
      await tester.pumpAndSettle();
      expect(find.text('Brush library'), findsOneWidget);

      // Leaving Drawing Studio (via the Canvas Paper pill) automatically saves
      // the 2 layers back to the DrawingPaper node on the infinite canvas.
      await tester.tap(
        find.byKey(const ValueKey('inline-studio-view-on-canvas')),
      );
      await tester.pumpAndSettle();

      expect(
        container.read(workspaceStudioModeProvider),
        WorkspaceStudioMode.canvas,
      );
      expect(
        find.byKey(const ValueKey('drawing-studio-inline-canvas-workspace')),
        findsNothing,
      );

      final savedPaper = container
          .read(documentNodesProvider)
          .singleWhere((n) => n.id == paperId);
      final savedPayload = savedPaper.payload as DrawingPaperPayload;
      expect(savedPayload.layers, hasLength(2));

      // Returning back to Drawing Studio automatically resumes that exact paper
      // without duplicating nodes and preserves both layers.
      await selectWorkspaceStudio(tester, WorkspaceStudioMode.drawing);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('drawing-studio-inline-canvas-workspace')),
        findsOneWidget,
      );
      final papersAfterReturn = container
          .read(documentNodesProvider)
          .where((n) => n.type == NodeType.drawingPaper)
          .toList();
      expect(papersAfterReturn, hasLength(1));
      expect(papersAfterReturn.single.id, paperId);

      await tester.tap(find.byKey(const ValueKey('right-studio-tab-layers')));
      await tester.pumpAndSettle();
      expect(
        find.byWidgetPredicate(
          (w) =>
              w.key is ValueKey<String> &&
              (w.key! as ValueKey<String>).value.startsWith(
                'drawing-layer-row-',
              ),
        ),
        findsNWidgets(2),
      );
      expect(tester.takeException(), isNull);
    },
  );
}
