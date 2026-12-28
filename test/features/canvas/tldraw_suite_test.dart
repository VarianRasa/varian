import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/drawing_payload.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/domain/tldraw_editor_api.dart';
import 'package:varian/features/canvas/domain/tool_registry.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_services.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_surface.dart';
import 'package:varian/features/canvas/presentation/widgets/inspector_panel.dart';
import 'package:varian/features/canvas/presentation/widgets/toolbar.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/selection_provider.dart';
import 'package:varian/features/canvas/state/tool_provider.dart';
import 'package:varian/features/canvas/state/viewport_provider.dart';
import 'package:varian/features/diagrams/domain/diagram_shape_catalog.dart';

import '../../test_app.dart';

void main() {
  group('tldraw catalog, Geo shapes & registry', () {
    test('registers all 20 tldraw Geo shapes with valid non-empty paths', () {
      const geoIds = [
        'rectangle',
        'ellipse',
        'triangle',
        'rhombus',
        'oval',
        'pentagon',
        'hexagon',
        'octagon',
        'star',
        'parallelogram',
        'rhombusLeft',
        'trapezoid',
        'arrowUp',
        'arrowDown',
        'arrowLeft',
        'arrowRight',
        'cloud',
        'heart',
        'xBox',
        'checkBox',
      ];
      for (final id in geoIds) {
        final def = DiagramShapeCatalog.resolve(id);
        expect(
          def.id,
          id,
          reason: 'Expected exact resolution for geo shape $id',
        );
        final path = def.buildPath(const Size(120, 90));
        expect(path.getBounds().isEmpty, isFalse);
      }
    });

    test(
      'CanvasToolRegistry separates drawing studio and unifies canvas tools',
      () {
        expect(
          CanvasToolRegistry.byTool(CanvasTool.eraser)?.categoryId,
          'drawing_studio',
        );
        expect(
          CanvasToolRegistry.byTool(CanvasTool.highlight)?.categoryId,
          'drawing_studio',
        );
        expect(
          CanvasToolRegistry.byTool(CanvasTool.laser)?.categoryId,
          'canvas',
        );
        expect(
          CanvasToolRegistry.byTool(CanvasTool.zoom)?.categoryId,
          'pointer',
        );
        expect(
          CanvasToolRegistry.search(
            'laser',
          ).any((d) => d.tool == CanvasTool.laser),
          isTrue,
        );
      },
    );
  });

  group('CanvasToolbar unified dock, Studio Switcher & Tool Lock', () {
    testWidgets(
      'exposes 1-category dock with WorkspaceStudioSwitcher and Tool Lock',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final container = ProviderContainer();
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: testApp(
              const Stack(
                children: [
                  Positioned.fill(child: SizedBox.shrink()),
                  CanvasToolbar(showCollaborationTools: true),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Dedicated tldraw mode & separate 5-category dock filters are removed
        expect(
          find.byKey(const ValueKey('canvas-toolbar-mode-target-tldraw')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('workspace-studio-switcher')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('workspace-studio-drum-menu')),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const ValueKey('workspace-studio-drum-menu')),
        );
        await tester.pumpAndSettle();
        expect(find.text('Drawing Studio'), findsOneWidget);
        await tester.tapAt(const Offset(20, 40));
        await tester.pumpAndSettle();

        // Tool lock toggle button updates isToolLockedProvider globally
        expect(container.read(isToolLockedProvider), isFalse);
        await tester.tap(
          find.byKey(const ValueKey('canvas-toolbar-tool-lock')),
        );
        await tester.pumpAndSettle();
        expect(container.read(isToolLockedProvider), isTrue);
      },
    );
  });

  group('CanvasEditorSurface tldraw basic interactions', () {
    Future<Offset> mountCanvas(
      WidgetTester tester,
      ProviderContainer container,
    ) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: testApp(
            const CanvasEditorSurface(
              projectId: 'tldraw-basic-qa',
              services: CanvasEditorServices.embedded,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return tester
          .getRect(find.byKey(const ValueKey('canvas-pointer-surface')))
          .center;
    }

    testWidgets(
      'Tool Lock (Q) keeps active shape tool locked across placements',
      (tester) async {
        final container = ProviderContainer();
        addTearDown(container.dispose);
        final center = await mountCanvas(tester, container);

        // Focus canvas & press Q to enable Tool Lock
        await tester.tapAt(center);
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.keyQ);
        await tester.pump();
        expect(container.read(isToolLockedProvider), isTrue);

        container
            .read(activeToolProvider.notifier)
            .setTool(CanvasTool.rectangle);
        await tester.pump();
        await tester.dragFrom(
          center - const Offset(200, 100),
          const Offset(80, 60),
        );
        await tester.pump();
        expect(container.read(documentNodesProvider), hasLength(1));
        expect(container.read(activeToolProvider), CanvasTool.rectangle);

        await tester.dragFrom(
          center + const Offset(40, 40),
          const Offset(90, 60),
        );
        await tester.pump();
        expect(container.read(documentNodesProvider), hasLength(2));
        expect(container.read(activeToolProvider), CanvasTool.rectangle);

        // Unlock with Q -> next creation returns to Select
        await tester.sendKeyEvent(LogicalKeyboardKey.keyQ);
        await tester.pump();
        expect(container.read(isToolLockedProvider), isFalse);
        await tester.dragFrom(
          center + const Offset(160, 40),
          const Offset(80, 60),
        );
        await tester.pumpAndSettle();
        expect(container.read(documentNodesProvider), hasLength(3));
        expect(container.read(activeToolProvider), CanvasTool.select);
      },
    );

    testWidgets('Highlight creates translucent highlighter drawing strokes', (
      tester,
    ) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final center = await mountCanvas(tester, container);

      container.read(activeToolProvider.notifier).setTool(CanvasTool.highlight);
      await tester.pump();
      await tester.dragFrom(
        center - const Offset(120, 0),
        const Offset(200, 30),
      );
      await tester.pumpAndSettle();

      final nodes = container.read(documentNodesProvider);
      expect(nodes, hasLength(1));
      expect(nodes.first.type, NodeType.drawing);
      final payload = nodes.first.payload as DrawingPayload;
      expect(payload.brushType, BrushType.highlighter);
      expect(payload.opacity, lessThan(0.6));
      expect(payload.strokeWidth, greaterThanOrEqualTo(16.0));
    });

    testWidgets('Eraser sweeps and taps to erase shapes', (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final center = await mountCanvas(tester, container);

      // Draw a filled/bordered rectangle right at center
      container.read(activeToolProvider.notifier).setTool(CanvasTool.rectangle);
      await tester.pump();
      await tester.dragFrom(
        center - const Offset(50, 35),
        const Offset(100, 70),
      );
      await tester.pumpAndSettle();
      expect(container.read(documentNodesProvider), hasLength(1));

      // Single click on border edge erases shape
      container.read(activeToolProvider.notifier).setTool(CanvasTool.eraser);
      await tester.pump();
      await tester.tapAt(center - const Offset(50, 0));
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(container.read(documentNodesProvider), isEmpty);

      // Draw a highlighter stroke and sweep-erase across it
      container.read(activeToolProvider.notifier).setTool(CanvasTool.highlight);
      await tester.pump();
      await tester.dragFrom(center - const Offset(80, 0), const Offset(160, 0));
      await tester.pumpAndSettle();
      expect(container.read(documentNodesProvider), hasLength(1));

      container.read(activeToolProvider.notifier).setTool(CanvasTool.eraser);
      await tester.pump();
      await tester.dragFrom(center - const Offset(0, 60), const Offset(0, 120));
      await tester.pumpAndSettle();
      expect(container.read(documentNodesProvider), isEmpty);
    });

    testWidgets('Laser leaves no persistent nodes and fades cleanly', (
      tester,
    ) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final center = await mountCanvas(tester, container);

      container.read(activeToolProvider.notifier).setTool(CanvasTool.laser);
      await tester.pump();
      expect(
        find.byKey(const ValueKey('canvas-laser-overlay')),
        findsOneWidget,
      );
      await tester.dragFrom(
        center - const Offset(80, 40),
        const Offset(160, 80),
      );
      await tester.pump(const Duration(milliseconds: 200));

      expect(container.read(documentNodesProvider), isEmpty);
      await tester.pump(const Duration(milliseconds: 1400));
      expect(tester.takeException(), isNull);
    });

    testWidgets('Zoom tool zooms on click and fits dragged box', (
      tester,
    ) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final center = await mountCanvas(tester, container);

      container.read(activeToolProvider.notifier).setTool(CanvasTool.zoom);
      await tester.pump();
      expect(container.read(viewportProvider).zoom, 1.0);

      await tester.tapAt(center);
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(container.read(viewportProvider).zoom, greaterThan(1.1));

      await tester.dragFrom(
        center - const Offset(100, 60),
        const Offset(200, 120),
      );
      await tester.pumpAndSettle();
      expect(container.read(viewportProvider).zoom, greaterThan(1.5));
    });
  });

  group('tldraw Editor API, Styles, Draw Dash & Pattern Fill', () {
    test(
      'ShapePayload preserves draw dash, patternFill, font & align in JSON',
      () {
        final original = ShapePayload(
          fill: Color(0xFF3B82F6),
          fillOpacity: 0.45,
          patternFill: true,
          stroke: Color(0xFF1D4ED8),
          strokeWidth: 3.5,
          strokeStyle: StrokeStyle.draw,
          label: 'Sketch Box',
          labelFontSize: 18.0,
          labelFontFamily: 'Caveat',
          labelTextAlign: TextAlign.left,
        );
        final roundTripped = ShapePayload.fromJson(original.toJson());
        expect(roundTripped.strokeStyle, StrokeStyle.draw);
        expect(roundTripped.patternFill, isTrue);
        expect(roundTripped.labelFontFamily, 'Caveat');
        expect(roundTripped.labelTextAlign, TextAlign.left);
        expect(roundTripped.label, 'Sketch Box');
      },
    );

    testWidgets(
      'TldrawEditorApi creates, auto-grows labels, rotates, selects & styles',
      (tester) async {
        final container = ProviderContainer();
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: testApp(const SizedBox.shrink()),
          ),
        );

        final api = container.read(tldrawEditorApiProvider);
        final created = api.createGeoShape(
          id: 'geo-api-1',
          x: 100,
          y: 120,
          width: 140,
          height: 60,
          label: 'Hello',
          dash: StrokeStyle.draw,
          fill: TldrawFillStyle.pattern,
        );
        expect(created.height, 60);

        // Multi-line label triggers automatic vertical growY expansion
        api.updateShape('geo-api-1', (current) {
          final p = current.payload as ShapePayload;
          return current.copyWith(
            payload: p.copyWith(
              label:
                  'Line 1\nLine 2\nLine 3\nLine 4\nLine 5\nLine 6 with wrapping text',
            ),
          );
        });
        final grown = api.getShape('geo-api-1')!;
        expect(grown.height, greaterThan(60));

        // Rotate, select, batch style & zoomToFit
        api.select('geo-api-1');
        expect(container.read(selectionProvider), {'geo-api-1'});
        api.rotateShapesBy(['geo-api-1'], 0.25);
        expect(api.getShape('geo-api-1')!.rotation, closeTo(0.25, 1e-6));

        api.setStyleForNextShapes(
          (s) => s.copyWith(
            color: TldrawStyleState.palette[3],
            font: TldrawFontPreset.mono,
          ),
        );
        api.setStyleForSelectedShapes(
          (s) =>
              s.copyWith(dashStyle: StrokeStyle.dashed, align: TextAlign.right),
        );
        final styledPayload =
            api.getShape('geo-api-1')!.payload as ShapePayload;
        expect(styledPayload.strokeStyle, StrokeStyle.dashed);
        expect(styledPayload.labelFontFamily, 'Fira Code');
        expect(styledPayload.labelTextAlign, TextAlign.right);

        api.zoomToFit(const Size(1280, 800));
        expect(container.read(viewportProvider).zoom, isNot(equals(1.0)));

        api.selectAll();
        expect(api.getSelectedShapeIds(), {'geo-api-1'});
        api.selectNone();
        expect(api.getSelectedShapeIds(), isEmpty);
        api.deleteShapes(['geo-api-1']);
        expect(api.getCurrentPageShapes(), isEmpty);
      },
    );

    testWidgets(
      'ObjectContextToolbar & InspectorPanel expose Pattern Fill, Draw Stroke, Label Font & Align',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final container = ProviderContainer();
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: testApp(
              const CanvasEditorSurface(
                projectId: 'integrated-shape-styles-qa',
                services: CanvasEditorServices.embedded,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Draw a geo rectangle on canvas and type a label
        final center = tester
            .getRect(find.byKey(const ValueKey('canvas-pointer-surface')))
            .center;
        container
            .read(activeToolProvider.notifier)
            .setTool(CanvasTool.rectangle);
        await tester.pump();
        await tester.dragFrom(
          center - const Offset(140, 80),
          const Offset(120, 80),
        );
        await tester.pumpAndSettle();

        final nodes = container.read(documentNodesProvider);
        expect(nodes, hasLength(1));
        final firstId = nodes.first.id;
        expect(container.read(selectionProvider), {firstId});

        // Right Style Panel exposes Pattern Hatch Fill toggle & Draw dash style
        final patternButton = find.byKey(
          const ValueKey('right-style-shape-pattern'),
        );
        expect(patternButton, findsOneWidget);
        await tester.ensureVisible(patternButton);
        await tester.tap(patternButton);
        await tester.pump();
        final drawStyleButton = find.byKey(
          const ValueKey('right-style-shape-style-draw'),
        );
        await tester.ensureVisible(drawStyleButton);
        await tester.tap(drawStyleButton);
        await tester.pumpAndSettle();

        final afterContext =
            container.read(documentNodesProvider).first.payload as ShapePayload;
        expect(afterContext.patternFill, isTrue);
        expect(afterContext.strokeStyle, StrokeStyle.draw);

        // Add label via Editor API so Inspector label typography section appears
        container.read(tldrawEditorApiProvider).updateShape(firstId, (current) {
          final p = current.payload as ShapePayload;
          return current.copyWith(payload: p.copyWith(label: 'Sketch Note'));
        });
        await tester.pumpAndSettle();

        // Header popover button is removed; Show more expands Transform & Inspector inline
        expect(find.byType(InspectorPanel), findsNothing);
        expect(
          find.byKey(const ValueKey('right-style-all-properties-trigger')),
          findsNothing,
        );
        expect(find.text('TRANSFORM'), findsNothing);
        expect(find.text('Show more'), findsOneWidget);

        final showMore = find.byKey(const ValueKey('right-style-show-more'));
        await tester.ensureVisible(showMore);
        await tester.tap(showMore);
        await tester.pumpAndSettle();

        final panel = find.byKey(const ValueKey('canvas-right-style-panel'));
        expect(panel, findsOneWidget);
        expect(find.text('Show less'), findsOneWidget);
        expect(
          find.descendant(of: panel, matching: find.text('TRANSFORM')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: panel, matching: find.text('PROPERTIES')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: panel, matching: find.text('Pattern Hatch Fill')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: panel, matching: find.text('Label Font')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: panel, matching: find.text('Label Align')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );
  });
}
