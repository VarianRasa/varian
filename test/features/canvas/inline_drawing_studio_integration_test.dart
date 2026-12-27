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
    'Drawing Studio integrates cleanly into main Canvas Page (bottom dock Pro Tools, clean top, 4-tab Right Panel, left HUD, auto-sync to DrawingPaper)',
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
      // and mounts the integrated Pro Drawing Studio directly on the Canvas Page.
      await selectWorkspaceStudio(tester, WorkspaceStudioMode.drawing);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('drawing-studio-inline-canvas-workspace')),
        findsOneWidget,
      );
      // Clean canvas layout: no floating top bar, no left vertical tool rail,
      // and no redundant Fullscreen Paper Studio button.
      expect(
        find.byKey(const ValueKey('inline-drawing-studio-header-bar')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('inline-drawing-studio-tool-rail')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('draw-open-paper-studio')),
        findsNothing,
      );

      // Left slim Size & Opacity HUD stays visible, bottom dock Pro Tools
      // trigger is available, and Right Panel exposes all 4 studio tabs.
      expect(
        find.byKey(const ValueKey('studio-procreate-side-sliders')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('drawing-studio-pro-tools-button')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('right-drawing-studio-tabs')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('right-studio-tab-studio')),
        findsOneWidget,
      );

      final initialPapers = container
          .read(documentNodesProvider)
          .where((n) => n.type == NodeType.drawingPaper)
          .toList();
      expect(initialPapers, hasLength(1));
      final paperId = initialPapers.single.id;
      expect(container.read(activeDrawingStudioNodeIdProvider), paperId);

      // Open Bottom Dock Pro Tools popover -> pick Liquify -> contextual
      // controls appear cleanly inside the Right Panel.
      await tester.tap(
        find.byKey(const ValueKey('drawing-studio-pro-tools-button')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('drawing-studio-pro-tools-popover')),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const ValueKey('inline-studio-tool-liquify')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('inline-studio-contextual-tool-strip')),
        findsOneWidget,
      );
      expect(find.text('Push'), findsOneWidget);

      // Pick Gradient via the bottom dock Pro Tools popover.
      await tester.tap(
        find.byKey(const ValueKey('drawing-studio-pro-tools-button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('inline-studio-tool-gradient')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Linear'), findsOneWidget);
      expect(find.text('Radial'), findsOneWidget);

      // Right inspector unified tabs: switch to Layers tab and add a new layer.
      await tester.tap(find.byKey(const ValueKey('right-studio-tab-layers')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('drawing-studio-layer-panel-frame')),
        findsOneWidget,
      );
      await tester.tap(find.byTooltip('Add New Layer'));
      await tester.pumpAndSettle();

      // Switch to Color tab and verify Pro Color Studio renders cleanly.
      await tester.tap(find.byKey(const ValueKey('right-studio-tab-color')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('studio-color-hex-field')),
        findsOneWidget,
      );

      // Switch to Studio tab -> Paper info, Flip H, Filters, Symmetry, Export,
      // and View as Paper on Infinite Canvas all live here cleanly.
      await tester.tap(find.byKey(const ValueKey('right-studio-tab-studio')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('inline-drawing-studio-right-tab')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('inline-studio-symmetry-toggle')),
        findsOneWidget,
      );
      expect(find.text('PSD Layers'), findsOneWidget);

      final exitBtn = find.byKey(
        const ValueKey('inline-studio-view-on-canvas'),
      );
      await tester.ensureVisible(exitBtn);
      await tester.pumpAndSettle();
      await tester.tap(exitBtn);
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
