import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/domain/models/collaboration.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/domain/models/drawing_payload.dart';
import 'package:varian/domain/models/model3d_payload.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/stacki_style.dart';
import 'package:varian/features/canvas/presentation/painters/canvas_painter.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_services.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_surface.dart';
import 'package:varian/features/canvas/presentation/widgets/inspector_panel.dart';
import 'package:varian/features/canvas/presentation/widgets/stacki_canvas_chrome.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/selection_provider.dart';
import 'package:varian/features/canvas/state/stacki_preview_provider.dart';
import 'package:varian/features/canvas/state/workspace_studio_provider.dart';
import 'package:varian/features/canvas/state/tool_provider.dart';
import 'package:varian/features/canvas/state/viewport_provider.dart';
import 'package:varian/features/model3d/presentation/model3d_node_widget.dart';
import 'package:varian/features/canvas/utils/canvas_image_cache.dart';
import 'package:varian/features/drawing_paper/domain/models/raster_edit_operation.dart';
import 'package:varian/features/drawing_paper/domain/models/brush_engine_config.dart';
import 'package:varian/features/drawing_paper/domain/services/drawing_paper_persistence.dart';
import '../../test_app.dart';
import 'select_workspace_studio.dart';

class _TestPathProvider extends PathProviderPlatform {
  final String supportPath;

  _TestPathProvider(this.supportPath);

  @override
  Future<String?> getApplicationSupportPath() async => supportPath;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    final originalPathProvider = PathProviderPlatform.instance;
    final supportDirectory = await Directory.systemTemp.createTemp(
      'varian-preview-test-',
    );
    PathProviderPlatform.instance = _TestPathProvider(supportDirectory.path);
    addTearDown(() async {
      PathProviderPlatform.instance = originalPathProvider;
      if (await supportDirectory.exists()) {
        await supportDirectory.delete(recursive: true);
      }
    });
    SharedPreferences.setMockInitialValues({});
    CanvasImageCache.instance.clear();
  });

  testWidgets(
    'opens floating settings bar without right Inspector sidebar on selection',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final node = CanvasNode(
        id: 'auto-inspector-shape',
        type: NodeType.rectangle,
        x: 240,
        y: 240,
        width: 120,
        height: 80,
        payload: ShapePayload(),
      );
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(documentNodesProvider.notifier).setNodes([node]);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: testApp(
            CanvasEditorSurface(
              projectId: 'auto-inspector-selection-test',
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
      await tester.pump();

      expect(find.byType(InspectorPanel), findsNothing);
      container.read(selectionProvider.notifier).select(node.id);
      await tester.pumpAndSettle();

      // Floating bar is replaced by Right Style Panel & inline Show more section
      expect(find.byType(InspectorPanel), findsNothing);
      expect(
        find.byKey(const ValueKey('canvas-right-style-panel')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('context-bar-appearance-trigger')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('right-style-all-properties-trigger')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('right-style-show-more')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Canvas stores stylus pressure with the selected brush engine', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(activeToolProvider.notifier).setTool(CanvasTool.brush);
    final preset = BrushStudioConfig.presetsForEngine(
      BrushEngineKind.hokusai,
    ).first;
    container
        .read(activeBrushConfigProvider.notifier)
        .setBrushEngineConfig(preset);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: testApp(
          const CanvasEditorSurface(
            projectId: 'canvas-unified-brush-stylus-test',
            services: CanvasEditorServices.embedded,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final canvas = tester.getRect(
      find.byKey(const ValueKey('canvas-pointer-surface')),
    );
    final start = canvas.center - const Offset(48, 16);
    final end = canvas.center + const Offset(48, 16);
    const pointer = 31;
    await tester.sendEventToBinding(
      PointerDownEvent(
        pointer: pointer,
        kind: PointerDeviceKind.stylus,
        position: start,
        buttons: kPrimaryButton,
        pressure: 0.2,
        pressureMin: 0,
        pressureMax: 1,
        tilt: 0.35,
        orientation: 0.6,
      ),
    );
    await tester.pump();
    await tester.sendEventToBinding(
      PointerMoveEvent(
        pointer: pointer,
        kind: PointerDeviceKind.stylus,
        position: end,
        delta: end - start,
        buttons: kPrimaryButton,
        pressure: 0.88,
        pressureMin: 0,
        pressureMax: 1,
        tilt: 0.62,
        orientation: 1.1,
        timeStamp: const Duration(milliseconds: 24),
      ),
    );
    await tester.pump();
    await tester.sendEventToBinding(
      PointerUpEvent(
        pointer: pointer,
        kind: PointerDeviceKind.stylus,
        position: end,
      ),
    );
    await tester.pumpAndSettle();

    final drawing = container
        .read(documentNodesProvider)
        .where((node) => node.payload is DrawingPayload)
        .single;
    final stroke = drawing.payload as DrawingPayload;
    expect(stroke.engineConfigJson?['id'], preset.id);
    expect(stroke.inputPoints.length, greaterThanOrEqualTo(2));
    expect(
      stroke.inputPoints.first.pressure,
      lessThan(stroke.inputPoints.last.pressure),
    );
    expect(stroke.inputPoints.last.tilt, greaterThan(0));
    expect(stroke.inputPoints.last.azimuth, isNot(0));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Canvas prepares a missing Drawing Paper preview from raster edits',
    (tester) async {
      final payload = DrawingPaperPayload(
        pixelWidth: 10,
        pixelHeight: 10,
        paperColor: Colors.white,
        layers: const [DrawingLayer(id: 'root', name: 'Root')],
        rasterOperations: const [
          RasterEditOperation(
            id: 'fill',
            kind: RasterEditKind.bucketFill,
            seedPoint: Offset(2, 2),
            color: Colors.blue,
          ),
        ],
      );
      final node = CanvasNode(
        id: 'paper',
        type: NodeType.drawingPaper,
        x: 0,
        y: 0,
        width: 10,
        height: 10,
        payload: payload,
      );
      final expectedReference =
          DrawingPaperPersistence.previewReferenceForPayload(
            payload,
            nodeId: node.id,
          );
      addTearDown(CanvasImageCache.instance.clear);

      await tester.runAsync(() async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              documentNodesProvider.overrideWith(
                (ref) => DocumentNodesNotifier(ref, initialNodes: [node]),
              ),
            ],
            child: testApp(
              const CanvasEditorSurface(
                projectId: 'preview-test',
                services: CanvasEditorServices.embedded,
              ),
            ),
          ),
        );
        await tester.pump();
        await Future<void>.delayed(const Duration(seconds: 1));
      });
      await tester.pump();

      expect(
        find.byKey(const ValueKey('canvas-node-layer-paper')),
        findsOneWidget,
      );
      final surfaceState = tester.state(find.byType(CanvasEditorSurface));
      final preview =
          (surfaceState as dynamic).debugImageCache.getImage(expectedReference)
              as ui.Image?;
      expect(preview, isNotNull);
      final previewColor = await tester.runAsync(() async {
        final raw = await preview!.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        );
        return _pixel(raw!, preview.width, 2, 2);
      });
      expect(previewColor?.toARGB32(), Colors.blue.toARGB32());
    },
  );

  testWidgets('Canvas creates a real preview widget for every visible GLB', (
    tester,
  ) async {
    final nodes = [
      CanvasNode(
        id: 'model-a',
        type: NodeType.model3d,
        x: 80,
        y: 80,
        width: 240,
        height: 180,
        payload: Model3DPayload(fileName: 'model-a.glb'),
      ),
      CanvasNode(
        id: 'model-b',
        type: NodeType.model3d,
        x: 360,
        y: 80,
        width: 240,
        height: 180,
        payload: Model3DPayload(fileName: 'model-b.glb'),
      ),
    ];
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(documentNodesProvider.notifier).setNodes(nodes);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: testApp(
          const CanvasEditorSurface(
            projectId: 'model-preview-test',
            services: CanvasEditorServices.embedded,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(find.byType(Model3DNodeWidget), findsNWidgets(2));
    expect(
      find.byKey(const ValueKey('canvas-node-layer-model-a')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('canvas-node-layer-model-b')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);

    final firstLayer = find.byKey(const ValueKey('canvas-node-layer-model-a'));
    final initialPosition = container.read(documentNodesProvider).first;
    final gesture = await tester.startGesture(
      tester.getRect(firstLayer).center,
    );
    await tester.pump();
    await gesture.moveBy(const Offset(80, 20));
    await tester.pump();
    await gesture.up();
    await tester.pump(const Duration(milliseconds: 400));

    expect(container.read(documentNodesProvider).first.x, initialPosition.x);
    expect(container.read(documentNodesProvider).first.y, initialPosition.y);
    expect(tester.takeException(), isNull);
  });

  testWidgets('selected GLB wheel does not zoom the canvas viewport', (
    tester,
  ) async {
    final node = CanvasNode(
      id: 'selected-model',
      type: NodeType.model3d,
      x: 80,
      y: 80,
      width: 240,
      height: 180,
      payload: Model3DPayload(fileName: 'selected-model.glb'),
    );
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(documentNodesProvider.notifier).setNodes([node]);
    container.read(selectionProvider.notifier).select(node.id);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: testApp(
          const CanvasEditorSurface(
            projectId: 'selected-model-wheel-test',
            services: CanvasEditorServices.embedded,
          ),
        ),
      ),
    );
    await tester.pump();

    final layer = find.byKey(
      const ValueKey('canvas-node-layer-selected-model'),
    );
    final initialZoom = container.read(viewportProvider).zoom;
    await tester.sendEventToBinding(
      PointerScrollEvent(
        position: tester.getRect(layer).center,
        scrollDelta: const Offset(0, -100),
      ),
    );
    await tester.pump();

    expect(container.read(viewportProvider).zoom, initialZoom);
    expect(tester.takeException(), isNull);
  });

  testWidgets('scales the GLB layer once with the canvas viewport', (
    tester,
  ) async {
    final node = CanvasNode(
      id: 'scaled-model',
      type: NodeType.model3d,
      x: 80,
      y: 80,
      width: 240,
      height: 180,
      payload: Model3DPayload(fileName: 'scaled-model.glb'),
    );
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(documentNodesProvider.notifier).setNodes([node]);
    container.read(viewportProvider.notifier).setZoom(1.5);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: testApp(
          const CanvasEditorSurface(
            projectId: 'scaled-model-test',
            services: CanvasEditorServices.embedded,
          ),
        ),
      ),
    );
    await tester.pump();

    final layer = find.byKey(const ValueKey('canvas-node-layer-scaled-model'));
    final modelWidget = find.byType(Model3DNodeWidget);
    expect(tester.getSize(layer), const Size(360, 270));
    expect(tester.getSize(modelWidget), const Size(240, 180));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Ctrl + scroll zooms canvas in and out while plain scroll pans', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: testApp(
          const CanvasEditorSurface(
            projectId: 'ctrl-scroll-zoom-test',
            services: CanvasEditorServices.embedded,
          ),
        ),
      ),
    );
    await tester.pump();

    final canvasRect = tester.getRect(
      find.byKey(const ValueKey('canvas-pointer-surface')),
    );
    final pointerPos = canvasRect.center;
    final initialViewport = container.read(viewportProvider);

    // Plain scroll without Ctrl pans without changing zoom.
    await tester.sendEventToBinding(
      PointerScrollEvent(
        position: pointerPos,
        scrollDelta: const Offset(0, 60),
      ),
    );
    await tester.pump();
    final afterPlainScroll = container.read(viewportProvider);
    expect(afterPlainScroll.zoom, initialViewport.zoom);
    expect(afterPlainScroll.y, lessThan(initialViewport.y));

    // Ctrl + scroll forward zooms in.
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    addTearDown(() async {
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    });
    await tester.sendEventToBinding(
      PointerScrollEvent(
        position: pointerPos,
        scrollDelta: const Offset(0, -100),
      ),
    );
    await tester.pump();
    final afterZoomIn = container.read(viewportProvider);
    expect(afterZoomIn.zoom, greaterThan(afterPlainScroll.zoom));

    // Ctrl + scroll backward zooms back out.
    await tester.sendEventToBinding(
      PointerScrollEvent(
        position: pointerPos,
        scrollDelta: const Offset(0, 100),
      ),
    );
    await tester.pump();
    final afterZoomOut = container.read(viewportProvider);
    expect(afterZoomOut.zoom, lessThan(afterZoomIn.zoom));
    expect(afterZoomOut.zoom, closeTo(afterPlainScroll.zoom, 0.001));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);

    // Web Ctrl + wheel / pinch PointerScaleEvent also zooms in and out.
    await tester.sendEventToBinding(
      PointerScaleEvent(position: pointerPos, scale: 1.2),
    );
    await tester.pump();
    expect(
      container.read(viewportProvider).zoom,
      closeTo(afterZoomOut.zoom * 1.2, 0.001),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('middle and right mouse drag pan the canvas like the hand tool', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: testApp(
          const CanvasEditorSurface(
            projectId: 'mouse-button-pan-test',
            services: CanvasEditorServices.embedded,
          ),
        ),
      ),
    );
    await tester.pump();

    final canvasCenter = tester
        .getRect(find.byKey(const ValueKey('canvas-pointer-surface')))
        .center;

    // Middle mouse button drag pans the canvas.
    final middleDrag = await tester.startGesture(
      canvasCenter,
      kind: PointerDeviceKind.mouse,
      buttons: kMiddleMouseButton,
    );
    await middleDrag.moveBy(const Offset(80, 45));
    await tester.pump();
    await middleDrag.up();
    await tester.pump();
    expect(container.read(viewportProvider).x, closeTo(80, 0.01));
    expect(container.read(viewportProvider).y, closeTo(45, 0.01));

    // Right mouse button drag pans the canvas without opening a context menu.
    final rightDrag = await tester.startGesture(
      canvasCenter,
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryMouseButton,
    );
    await rightDrag.moveBy(const Offset(-30, 25));
    await tester.pump();
    await rightDrag.up();
    await tester.pumpAndSettle();
    expect(container.read(viewportProvider).x, closeTo(50, 0.01));
    expect(container.read(viewportProvider).y, closeTo(70, 0.01));
    expect(find.text('Paste'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('unselected brush strokes stay visible when zooming past 272%', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final brushNode = CanvasNode(
      id: 'brush-stroke',
      type: NodeType.drawing,
      x: 560,
      y: 360,
      width: 120,
      height: 110,
      payload: DrawingPayload(
        points: const [
          Offset(0, 0),
          Offset(40, 35),
          Offset(20, 65),
          Offset(120, 110),
        ],
        brushType: BrushType.ink,
        strokeColor: Colors.orange,
        strokeWidth: 4.0,
      ),
    );
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(documentNodesProvider.notifier).setNodes([brushNode]);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: testApp(
          const CanvasEditorSurface(
            projectId: 'brush-high-zoom-visibility-test',
            services: CanvasEditorServices.embedded,
          ),
        ),
      ),
    );
    await tester.pump();

    const focalPoint = Offset(600, 400);
    for (final targetZoom in [1.0, 1.95, 2.72, 8.0, 256.0]) {
      final currentZoom = container.read(viewportProvider).zoom;
      container
          .read(viewportProvider.notifier)
          .zoomBy(targetZoom / currentZoom, focalPoint);
      await tester.pump();

      expect(
        find.byKey(const ValueKey('canvas-node-layer-brush-stroke')),
        findsOneWidget,
        reason:
            'Brush node must remain visible at ${(targetZoom * 100).round()}% zoom',
      );
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('newly drawn canvas elements default to crisp white blueprint ink', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: testApp(
          const CanvasEditorSurface(
            projectId: 'blueprint-defaults-test',
            services: CanvasEditorServices.embedded,
          ),
        ),
      ),
    );
    await tester.pump();

    final canvasCenter = tester
        .getRect(find.byKey(const ValueKey('canvas-pointer-surface')))
        .center;

    // Draw a rectangle by drag. Each drag flushes the 400ms double-tap
    // deadline after pointer-down so the pan recognizer (not the tap
    // fallback) owns the gesture; single-step moveBy without the flush
    // collapses to the default-size tap spawn (see _handlePanEnd).
    container.read(activeToolProvider.notifier).setTool(CanvasTool.rectangle);
    await tester.pump();
    final rectDrag = await tester.startGesture(
      canvasCenter - const Offset(120, 60),
    );
    await tester.pump(const Duration(milliseconds: 400));
    await rectDrag.moveBy(const Offset(50, 35));
    await tester.pump();
    await rectDrag.moveBy(const Offset(50, 35));
    await tester.pump();
    await rectDrag.up();
    await tester.pump();

    // Draw an arrow by drag.
    container.read(activeToolProvider.notifier).setTool(CanvasTool.arrow);
    await tester.pump();
    final arrowDrag = await tester.startGesture(
      canvasCenter + const Offset(20, -40),
    );
    await tester.pump(const Duration(milliseconds: 400));
    await arrowDrag.moveBy(const Offset(55, 0));
    await tester.pump();
    await arrowDrag.moveBy(const Offset(55, 0));
    await tester.pump();
    await arrowDrag.up();
    await tester.pump();

    // Create a frame node by drag.
    container.read(activeToolProvider.notifier).setTool(CanvasTool.frame);
    await tester.pump();
    final frameDrag = await tester.startGesture(
      canvasCenter + const Offset(0, 60),
    );
    await tester.pump(const Duration(milliseconds: 400));
    await frameDrag.moveBy(const Offset(70, 40));
    await tester.pump();
    await frameDrag.moveBy(const Offset(70, 40));
    await tester.pump();
    await frameDrag.up();
    await tester.pump();

    // Drag each card tool to set its dimensions, then tap-place defaults.
    container.read(activeToolProvider.notifier).setTool(CanvasTool.todoList);
    await tester.pump();
    final todoDrag = await tester.startGesture(
      canvasCenter + const Offset(-100, -80),
    );
    await tester.pump(const Duration(milliseconds: 400));
    await todoDrag.moveBy(const Offset(150, 95));
    await tester.pump();
    await todoDrag.moveBy(const Offset(150, 95));
    await tester.pump();
    await todoDrag.up();
    await tester.pump();

    container.read(activeToolProvider.notifier).setTool(CanvasTool.tableGrid);
    await tester.pump();
    final tableDrag = await tester.startGesture(
      canvasCenter + const Offset(-110, 70),
    );
    await tester.pump(const Duration(milliseconds: 400));
    await tableDrag.moveBy(const Offset(165, 120));
    await tester.pump();
    await tableDrag.moveBy(const Offset(165, 120));
    await tester.pump();
    await tableDrag.up();
    await tester.pump();

    container
        .read(activeToolProvider.notifier)
        .setTool(CanvasTool.columnContainer);
    await tester.pump();
    final columnDrag = await tester.startGesture(
      canvasCenter + const Offset(170, 220),
    );
    await tester.pump(const Duration(milliseconds: 400));
    await columnDrag.moveBy(const Offset(-150, -110));
    await tester.pump();
    await columnDrag.moveBy(const Offset(-150, -110));
    await tester.pump();
    await columnDrag.up();
    await tester.pump();

    // Tap-place blueprint cards & structural items.
    for (final (tool, offset) in const [
      (CanvasTool.tableGrid, Offset(-160, -120)),
      (CanvasTool.todoList, Offset(160, -120)),
      (CanvasTool.columnContainer, Offset(-160, 120)),
      (CanvasTool.document, Offset(160, 120)),
    ]) {
      container.read(activeToolProvider.notifier).setTool(tool);
      await tester.pump();
      await tester.tapAt(canvasCenter + offset);
      await tester.pump(const Duration(milliseconds: 350));
    }
    await tester.pumpAndSettle();

    final nodes = container.read(documentNodesProvider);
    final rectNode = nodes.firstWhere((n) => n.type == NodeType.rectangle);
    final arrowNode = nodes.firstWhere((n) => n.type == NodeType.arrow);
    final frameNode = nodes.firstWhere((n) => n.type == NodeType.frame);
    final tableNodes = nodes
        .where((n) => n.type == NodeType.tableGrid)
        .toList();
    final tableNode = tableNodes.first;
    final todoNode = nodes.firstWhere((n) => n.type == NodeType.todoList);
    final columnNodes = nodes
        .where((n) => n.type == NodeType.columnContainer)
        .toList();
    final columnNode = columnNodes.first;
    final docNode = nodes.firstWhere((n) => n.type == NodeType.document);

    final rectPayload = rectNode.payload as ShapePayload;
    final arrowPayload = arrowNode.payload as ShapePayload;
    final framePayload = frameNode.payload as FramePayload;
    final tablePayload = tableNode.payload as TablePayload;
    final todoNodes = nodes.where((n) => n.type == NodeType.todoList).toList();
    expect(todoNodes, hasLength(2), reason: '$todoNodes');
    expect(
      todoNodes.any((node) => node.width > 200 && node.height > 160),
      isTrue,
      reason:
          '${todoNodes.map((node) => '${node.x},${node.y} ${node.width}x${node.height}').toList()}',
    );
    expect(
      todoNodes.any((node) => node.width == 200 && node.height == 160),
      isTrue,
    );
    expect(tableNodes, hasLength(2));
    expect(
      tableNodes.any((node) => node.width == 330 && node.height == 240),
      isTrue,
      reason:
          '${tableNodes.map((node) => '${node.x},${node.y} ${node.width}x${node.height}').toList()}',
    );
    expect(
      tableNodes.any((node) => node.width == 280 && node.height == 130),
      isTrue,
    );
    expect(columnNodes, hasLength(2));
    expect(
      columnNodes.any((node) => node.width == 300 && node.height == 220),
      isTrue,
      reason:
          '${columnNodes.map((node) => '${node.x},${node.y} ${node.width}x${node.height}').toList()}',
    );
    expect(
      columnNodes.any((node) => node.width == 220 && node.height == 240),
      isTrue,
    );
    final todoPayload = todoNode.payload as TodoListPayload;
    final columnPayload = columnNode.payload as ColumnPayload;
    final docPayload = docNode.payload as DocumentPayload;

    expect(rectPayload.stroke, CanvasBlueprintDefaults.shapeStroke);
    expect(rectPayload.fill, CanvasBlueprintDefaults.shapeFill);
    expect(rectPayload.fill.a, 1.0);
    expect(rectPayload.fillOpacity, 1.0);
    expect(rectPayload.labelColor, CanvasBlueprintDefaults.shapeLabelInk);
    expect(arrowPayload.stroke, CanvasBlueprintDefaults.ink);
    expect(framePayload.borderColor, CanvasBlueprintDefaults.frameBorder);
    expect(framePayload.background, CanvasBlueprintDefaults.frameBackground);
    expect(framePayload.background.a, 1.0);
    expect(tablePayload.headerTextColor, CanvasBlueprintDefaults.ink);
    expect(tablePayload.backgroundColor.a, 1.0);
    expect(tablePayload.headerBgColor.a, 1.0);
    expect(tablePayload.zebraColor.a, 1.0);
    expect(todoPayload.accentColor, CanvasBlueprintDefaults.ink);
    expect(todoPayload.borderColor, CanvasBlueprintDefaults.ink);
    expect(todoPayload.backgroundColor.a, 1.0);
    expect(columnPayload.headerColor, CanvasBlueprintDefaults.ink);
    expect(columnPayload.borderColor, CanvasBlueprintDefaults.ink);
    expect(columnPayload.backgroundColor.a, 1.0);
    expect(docPayload.borderColor, CanvasBlueprintDefaults.ink);
    expect(docPayload.backgroundColor.a, 1.0);
    expect(CanvasBlueprintDefaults.shapeFillElevated.a, 1.0);
    expect(CanvasBlueprintDefaults.vectorFill.a, 1.0);
    expect(CanvasBlueprintDefaults.stickyNoteBackground.a, 1.0);
    expect(TextPayload().color, CanvasBlueprintDefaults.ink);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Stacki mode: toolbar, device switch, guides toggle, navigator', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final frame = CanvasNode(
      id: 'stacki-chrome-frame',
      type: NodeType.frame,
      name: 'Hero',
      x: 0,
      y: 0,
      width: 1440,
      height: 800,
      payload: FramePayload(name: 'Hero'),
    );
    final child = CanvasNode(
      id: 'stacki-chrome-text',
      type: NodeType.text,
      name: 'Headline',
      parentId: 'stacki-chrome-frame',
      x: 24,
      y: 32,
      width: 320,
      height: 48,
      payload: TextPayload(text: 'Halo'),
    );
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(documentNodesProvider.notifier).setNodes([frame, child]);
    container.read(workspaceStudioModeProvider.notifier).state =
        WorkspaceStudioMode.atelier;
    container.read(selectionProvider.notifier).select(child.id);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: testApp(
          const CanvasEditorSurface(
            projectId: 'stacki-chrome-test',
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

    // 44px preview toolbar with breadcrumb to the selected child.
    expect(find.byKey(const ValueKey('stacki-canvas-toolbar')), findsOneWidget);
    expect(find.byKey(const ValueKey('stacki-breadcrumb')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('stacki-crumb-stacki-chrome-text')),
      findsOneWidget,
    );
    // Width field shows the frame width; Desktop preset active.
    expect(find.byKey(const ValueKey('stacki-canvas-width')), findsOneWidget);
    expect(find.byKey(const ValueKey('stacki-device-main')), findsOneWidget);
    expect(find.byKey(const ValueKey('stacki-canvas-fit')), findsOneWidget);

    // Tablet device switch resizes the frame + pins context width.
    await tester.tap(find.byKey(const ValueKey('stacki-device-medium')));
    await tester.pumpAndSettle();
    final resized = container
        .read(documentNodesProvider)
        .firstWhere((n) => n.id == frame.id);
    expect(resized.width, 820);
    expect(container.read(stackiContextWidthProvider), 820);

    // Column-guide toggle flips the provider.
    expect(container.read(stackiGuidesVisibleProvider), isFalse);
    await tester.tap(find.byKey(const ValueKey('stacki-toggle-guides')));
    await tester.pumpAndSettle();
    expect(container.read(stackiGuidesVisibleProvider), isTrue);

    // Navigator rows single-select the node, without overlapping the floating
    // Show studio panel toggle button when the studio rail is collapsed.
    await tester.tap(find.byKey(const ValueKey('stacki-toggle-navigator')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('stacki-navigator')), findsOneWidget);
    final navRect = tester.getRect(
      find.byKey(const ValueKey('stacki-navigator')),
    );
    final studioToggleRect = tester.getRect(
      find.byKey(const ValueKey('canvas-panel-toggle-layers')),
    );
    expect(navRect.overlaps(studioToggleRect), isFalse);
    expect(studioToggleRect.left, greaterThanOrEqualTo(navRect.right));
    expect(
      find.byKey(const ValueKey('stacki-navigator-row-stacki-chrome-frame')),
      findsOneWidget,
    );
    await tester.tap(
      find.byKey(const ValueKey('stacki-navigator-row-stacki-chrome-frame')),
    );
    await tester.pumpAndSettle();
    expect(container.read(selectionProvider), {frame.id});

    // Width steppers nudge the frame width through the gated path.
    await tester.tap(find.byKey(const ValueKey('stacki-width-step-down')));
    await tester.pumpAndSettle();
    final stepped = container
        .read(documentNodesProvider)
        .firstWhere((n) => n.id == frame.id);
    expect(stepped.width, 780);
    expect(container.read(stackiContextWidthProvider), 780);
    await tester.tap(find.byKey(const ValueKey('stacki-width-step-up')));
    await tester.pumpAndSettle();
    expect(
      container
          .read(documentNodesProvider)
          .firstWhere((n) => n.id == frame.id)
          .width,
      820,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Atelier dock: feature buttons open one panel at a time', (
    tester,
  ) async {
    // Wide viewport so all 11 dock items (5 tools + 6 features) are
    // visible in the scrolling tool viewport without scrolling.
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final frame = CanvasNode(
      id: 'atelier-dock-frame',
      type: NodeType.frame,
      name: 'Hero',
      x: 0,
      y: 0,
      width: 1440,
      height: 800,
      payload: FramePayload(name: 'Hero'),
    );
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(documentNodesProvider.notifier).setNodes([frame]);
    container.read(workspaceStudioModeProvider.notifier).state =
        WorkspaceStudioMode.atelier;
    container.read(selectionProvider.notifier).select(frame.id);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: testApp(
          const CanvasEditorSurface(
            projectId: 'atelier-dock-test',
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

    // All six permanent Atelier feature buttons are in the dock.
    for (final id in [
      'atelier-dock-pages',
      'atelier-dock-components',
      'atelier-dock-selectors',
      'atelier-dock-assets',
      'atelier-dock-navigator',
      'atelier-dock-variables',
    ]) {
      expect(find.byKey(ValueKey(id)), findsOneWidget, reason: id);
    }
    expect(container.read(atelierPanelProvider), isNull);

    // Tapping Pages opens its follower panel above the toolbar.
    await tester.tap(find.byKey(const ValueKey('atelier-dock-pages')));
    await tester.pumpAndSettle();
    expect(container.read(atelierPanelProvider), AtelierPanel.pages);
    expect(
      find.byKey(const ValueKey('atelier-panel-flyout-pages')),
      findsOneWidget,
    );

    // Tapping Components switches the single open panel (single-open).
    await tester.tap(find.byKey(const ValueKey('atelier-dock-components')));
    await tester.pumpAndSettle();
    expect(container.read(atelierPanelProvider), AtelierPanel.components);
    expect(
      find.byKey(const ValueKey('atelier-panel-flyout-pages')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('atelier-panel-flyout-components')),
      findsOneWidget,
    );

    // Escape closes the panel (and consumes the key). The surface's own
    // key handler dispatches it, same as the S/D shortcut test below.
    expect(container.read(atelierPanelProvider), AtelierPanel.components);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(container.read(atelierPanelProvider), isNull);
    expect(
      find.byKey(const ValueKey('atelier-panel-flyout-components')),
      findsNothing,
    );

    // Switching studio away clears any open panel.
    container.read(atelierPanelProvider.notifier).state = AtelierPanel.pages;
    await tester.pumpAndSettle();
    await selectWorkspaceStudio(tester, WorkspaceStudioMode.canvas);
    expect(container.read(atelierPanelProvider), isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Atelier insert: + opens Insert panel, tile inserts at centre, '
      'inspect gate vetoes', (tester) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final frame = CanvasNode(
      id: 'atelier-insert-frame',
      type: NodeType.frame,
      name: 'Hero',
      x: 0,
      y: 0,
      width: 1440,
      height: 800,
      payload: FramePayload(name: 'Hero'),
    );
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(documentNodesProvider.notifier).setNodes([frame]);
    container.read(workspaceStudioModeProvider.notifier).state =
        WorkspaceStudioMode.atelier;
    // Interact ON so creation is allowed in Atelier mode.
    container.read(stackiInteractModeProvider.notifier).state = true;

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: testApp(
          const CanvasEditorSurface(
            projectId: 'atelier-insert-test',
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

    // '+' opens the Insert panel in Atelier mode (not the launcher).
    await tester.tap(
      find.byKey(const ValueKey('canvas-toolbar-launcher-button')),
    );
    await tester.pumpAndSettle();
    expect(container.read(atelierPanelProvider), AtelierPanel.insert);
    expect(
      find.byKey(const ValueKey('atelier-insert-palette')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('canvas-toolbar-launcher-flyout')),
      findsNothing,
    );

    // Footer shortcut switches the open panel.
    expect(
      find.byKey(const ValueKey('stacki-insert-footer-audit')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('stacki-insert-footer-audit')));
    await tester.pumpAndSettle();
    expect(container.read(atelierPanelProvider), AtelierPanel.audit);
    expect(
      find.byKey(const ValueKey('atelier-panel-flyout-audit')),
      findsOneWidget,
    );

    // Back to Insert, then tap the Rectangle tile: exactly one node
    // is created (viewport-centre mediated insert) and the panel
    // closes.
    await tester.tap(
      find.byKey(const ValueKey('canvas-toolbar-launcher-button')),
    );
    await tester.pumpAndSettle();
    expect(container.read(atelierPanelProvider), AtelierPanel.insert);
    final before = container.read(documentNodesProvider).length;
    // Batch 9: palette tiles now live in a 3-column scroll grid;
    // scroll the Rectangle tile into view before tapping.
    final rectangleTile = find.text('Rectangle').first;
    await tester.ensureVisible(rectangleTile);
    await tester.pumpAndSettle();
    await tester.tap(rectangleTile);
    await tester.pumpAndSettle();
    expect(container.read(documentNodesProvider).length, before + 1);
    expect(container.read(atelierPanelProvider), isNull);

    // Inspect gate (interact OFF): a mediated request must NOT
    // create a node even if published directly (consume-time veto).
    container.read(stackiInteractModeProvider.notifier).state = false;
    await tester.pumpAndSettle();
    final seq = container.read(atelierInsertRequestProvider)?.seq ?? 0;
    container.read(atelierInsertRequestProvider.notifier).state =
        AtelierInsertRequest('addRectangle', seq + 1);
    await tester.pumpAndSettle();
    expect(container.read(documentNodesProvider).length, before + 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Stacki interact gate: creation blocked while inspecting', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final frame = CanvasNode(
      id: 'stacki-interact-frame',
      type: NodeType.frame,
      name: 'Hero',
      x: 0,
      y: 0,
      width: 800,
      height: 600,
      payload: FramePayload(name: 'Hero'),
    );
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(documentNodesProvider.notifier).setNodes([frame]);
    container.read(workspaceStudioModeProvider.notifier).state =
        WorkspaceStudioMode.atelier;
    container.read(activeToolProvider.notifier).setTool(CanvasTool.rectangle);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: testApp(
          const CanvasEditorSurface(
            projectId: 'stacki-interact-test',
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

    final canvas = find.byKey(const ValueKey('canvas-pointer-surface'));
    expect(canvas, findsOneWidget);
    final center = tester.getCenter(canvas);
    final before = container.read(documentNodesProvider).length;

    Future<void> dragCreate() async {
      final drag = await tester.startGesture(center - const Offset(60, 30));
      await tester.pump(const Duration(milliseconds: 400));
      await drag.moveBy(const Offset(60, 40));
      await tester.pump();
      await drag.moveBy(const Offset(60, 40));
      await tester.pump();
      await drag.up();
      await tester.pump();
    }

    // Interact on by default: toggle Inspect on (false) and verify
    // rectangle drag creates nothing — the gate coerces to hand.
    expect(container.read(stackiInteractModeProvider), isTrue);
    await tester.tap(find.byKey(const ValueKey('stacki-toggle-interact')));
    await tester.pumpAndSettle();
    expect(container.read(stackiInteractModeProvider), isFalse);
    await dragCreate();
    expect(container.read(documentNodesProvider), hasLength(before));

    // Toggle Interact back on (true): the same drag creates the rectangle.
    await tester.tap(find.byKey(const ValueKey('stacki-toggle-interact')));
    await tester.pumpAndSettle();
    expect(container.read(stackiInteractModeProvider), isTrue);
    await dragCreate();
    expect(container.read(documentNodesProvider), hasLength(before + 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Stacki mode: bare S/D tabs, Shift+G, digit devices', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final frame = CanvasNode(
      id: 'stacki-keys-frame',
      type: NodeType.frame,
      name: 'Hero',
      x: 0,
      y: 0,
      width: 1440,
      height: 800,
      payload: FramePayload(name: 'Hero'),
    );
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(documentNodesProvider.notifier).setNodes([frame]);
    container.read(workspaceStudioModeProvider.notifier).state =
        WorkspaceStudioMode.atelier;

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: testApp(
          const CanvasEditorSurface(
            projectId: 'stacki-keys-test',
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

    Future<void> key(
      LogicalKeyboardKey logicalKey, {
      bool shift = false,
    }) async {
      await tester.sendKeyDownEvent(
        logicalKey,
        character: shift ? null : logicalKey.keyLabel.toLowerCase(),
      );
      if (shift) {
        await tester.sendKeyDownEvent(
          LogicalKeyboardKey.shiftLeft,
          character: null,
        );
      }
      await tester.pump();
      await tester.sendKeyUpEvent(logicalKey);
      if (shift) {
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      }
      await tester.pumpAndSettle();
    }

    // D → Settings tab, I → Interactions tab, S → Style tab.
    await key(LogicalKeyboardKey.keyD);
    expect(container.read(stackiPanelTabProvider), 1);
    await key(LogicalKeyboardKey.keyI);
    expect(container.read(stackiPanelTabProvider), 2);
    await key(LogicalKeyboardKey.keyS);
    expect(container.read(stackiPanelTabProvider), 0);

    // Shift+G toggles the column-guide overlay.
    expect(container.read(stackiGuidesVisibleProvider), isFalse);
    await tester.sendKeyDownEvent(
      LogicalKeyboardKey.shiftLeft,
      character: null,
    );
    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyG, character: 'G');
    await tester.pump();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.keyG);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pumpAndSettle();
    expect(container.read(stackiGuidesVisibleProvider), isTrue);

    // Digit 3 → Tablet preset (820px frame + context width).
    await key(LogicalKeyboardKey.digit3);
    final resized = container
        .read(documentNodesProvider)
        .firstWhere((n) => n.id == frame.id);
    expect(resized.width, 820);
    expect(container.read(stackiContextWidthProvider), 820);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Atelier mode switch on empty page auto-seeds Body > Header + Main '
    'with white frame and drop cue',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(workspaceStudioModeProvider.notifier).state =
          WorkspaceStudioMode.canvas;

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: testApp(
            const CanvasEditorSurface(
              projectId: 'atelier-switch-seed-editable',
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
      expect(container.read(documentNodesProvider), isEmpty);

      await selectWorkspaceStudio(tester, WorkspaceStudioMode.atelier);

      final seeded = container.read(documentNodesProvider);
      expect(seeded, hasLength(3));
      final byName = {for (final n in seeded) n.name: n};
      final body = byName['Body']!;
      final header = byName['Header']!;
      final main = byName['Main']!;
      expect(
        body.payload.effectiveStackiStyle.backgroundColor,
        const Color(0xFFFFFFFF),
      );
      expect(
        body.payload.effectiveStackiStyle.overflow,
        StackiOverflow.visible,
      );
      expect(header.payload.effectiveStackiStyle.minHeightCss, '96px');
      expect(main.payload.effectiveStackiStyle.minHeightCss, '720px');
      expect(header.parentId, body.id);
      expect(main.parentId, body.id);
      expect(container.read(selectionProvider), {body.id});
      expect(find.text('Drop elements here'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Atelier mode switch on empty page stays empty under Inspect gate',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final inspectContainer = ProviderContainer();
      addTearDown(inspectContainer.dispose);
      inspectContainer.read(workspaceStudioModeProvider.notifier).state =
          WorkspaceStudioMode.canvas;
      inspectContainer.read(stackiInteractModeProvider.notifier).state = false;

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: inspectContainer,
          child: testApp(
            const CanvasEditorSurface(
              projectId: 'atelier-switch-seed-inspect',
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
      await selectWorkspaceStudio(tester, WorkspaceStudioMode.atelier);
      expect(inspectContainer.read(documentNodesProvider), isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Atelier mode switch on empty page stays empty for viewer role', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final viewerContainer = ProviderContainer();
    addTearDown(viewerContainer.dispose);
    viewerContainer.read(workspaceStudioModeProvider.notifier).state =
        WorkspaceStudioMode.canvas;

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: viewerContainer,
        child: testApp(
          const CanvasEditorSurface(
            projectId: 'atelier-switch-seed-viewer',
            collaborationRole: CollaborationRole.viewer,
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
    await selectWorkspaceStudio(tester, WorkspaceStudioMode.atelier);
    expect(viewerContainer.read(documentNodesProvider), isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Atelier mode: Body-tagged frame cannot be drag-moved on canvas',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final body = CanvasNode(
        id: 'atelier-body-root',
        type: NodeType.frame,
        name: 'Body',
        x: 100,
        y: 80,
        width: 1440,
        height: 816,
        payload: FramePayload(name: 'Body').withStackiStyle(
          const StackiStyle(
            backgroundColor: Color(0xFFFFFFFF),
            settingsAttributes: StackiSettingsAttributes(tag: 'body'),
          ),
        ),
      );
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(documentNodesProvider.notifier).setNodes([body]);
      container.read(workspaceStudioModeProvider.notifier).state =
          WorkspaceStudioMode.atelier;

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: testApp(
            const CanvasEditorSurface(
              projectId: 'atelier-body-protect-test',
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

      final canvas = find.byKey(const ValueKey('canvas-pointer-surface'));
      final center = tester.getCenter(canvas);
      final drag = await tester.startGesture(center);
      await tester.pump(const Duration(milliseconds: 50));
      await drag.moveBy(const Offset(120, 90));
      await tester.pump();
      await drag.moveBy(const Offset(60, 40));
      await tester.pump();
      await drag.up();
      await tester.pumpAndSettle();

      final afterDrag = container
          .read(documentNodesProvider)
          .firstWhere((n) => n.id == body.id);
      expect(afterDrag.x, 100);
      expect(afterDrag.y, 80);
      expect(container.read(selectionProvider), contains(body.id));

      // Device-bar width resize still works on the Body frame.
      await tester.tap(find.byKey(const ValueKey('stacki-device-medium')));
      await tester.pumpAndSettle();
      final resized = container
          .read(documentNodesProvider)
          .firstWhere((n) => n.id == body.id);
      expect(resized.width, 820);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('StackiCanvasToolbar and Navigator use LucideIcons', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final lockedFrame = CanvasNode(
      id: 'lucide-check-frame',
      type: NodeType.frame,
      name: 'Body',
      x: 0,
      y: 0,
      width: 1440,
      height: 800,
      locked: true,
      payload: FramePayload(name: 'Body'),
    );
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(documentNodesProvider.notifier).setNodes([lockedFrame]);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: testApp(
          Column(
            children: [
              StackiCanvasToolbar(frameNode: lockedFrame, canEdit: true),
              const Expanded(child: StackiNavigatorPanel()),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final toolbarIcons = tester.widgetList<Icon>(
      find.descendant(
        of: find.byType(StackiCanvasToolbar),
        matching: find.byType(Icon),
      ),
    );
    expect(toolbarIcons, isNotEmpty);
    for (final icon in toolbarIcons) {
      expect(icon.icon, isNotNull);
      expect(icon.icon!.fontFamily, isNot('MaterialIcons'));
    }
    expect(
      toolbarIcons.map((i) => i.icon),
      containsAll([
        LucideIcons.columns2,
        LucideIcons.listTree,
        LucideIcons.mousePointerClick,
        LucideIcons.minus,
        LucideIcons.plus,
      ]),
    );

    final navigatorIcons = tester.widgetList<Icon>(
      find.descendant(
        of: find.byType(StackiNavigatorPanel),
        matching: find.byType(Icon),
      ),
    );
    expect(
      navigatorIcons.map((i) => i.icon),
      containsAll([LucideIcons.listTree, LucideIcons.crop, LucideIcons.lock]),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'StackiNavigatorPanel filters by page, searches name/type/tag, collapses/expands, toggles vis/lock, and handles arrow keys',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final p1Frame = CanvasNode(
        id: 'p1-frame',
        type: NodeType.frame,
        name: 'Hero Section',
        pageId: 'page-1',
        x: 0,
        y: 0,
        width: 1440,
        height: 800,
        payload: FramePayload(name: 'Hero Section'),
      );
      final p1Child = CanvasNode(
        id: 'p1-child',
        type: NodeType.text,
        name: 'Headline',
        parentId: 'p1-frame',
        pageId: 'page-1',
        x: 24,
        y: 32,
        width: 320,
        height: 48,
        payload: TextPayload(text: 'Welcome').withStackiStyle(
          const StackiStyle(
            settingsAttributes: StackiSettingsAttributes(tag: 'h1'),
          ),
        ),
      );
      final p2Frame = CanvasNode(
        id: 'p2-frame',
        type: NodeType.frame,
        name: 'Contact Page Frame',
        pageId: 'page-2',
        x: 0,
        y: 0,
        width: 1440,
        height: 800,
        payload: FramePayload(name: 'Contact Page Frame'),
      );

      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(documentNodesProvider.notifier).setNodes([
        p1Frame,
        p1Child,
        p2Frame,
      ]);

      var closed = false;
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: testApp(
            Row(
              children: [
                StackiNavigatorPanel(
                  activePageId: 'page-1',
                  canEdit: true,
                  onClose: () => closed = true,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Page scoping: page-1 nodes visible, page-2 node filtered out.
      expect(
        find.byKey(const ValueKey('stacki-navigator-row-p1-frame')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('stacki-navigator-row-p1-child')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('stacki-navigator-row-p2-frame')),
        findsNothing,
      );

      // Search by semantic tag ('h1') matches p1-child only.
      await tester.enterText(
        find.byKey(const ValueKey('stacki-navigator-search')),
        'h1',
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('stacki-navigator-row-p1-child')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('stacki-navigator-row-p1-frame')),
        findsNothing,
      );

      // Search by type ('frame') matches p1-frame only (p2-frame stays excluded).
      await tester.enterText(
        find.byKey(const ValueKey('stacki-navigator-search')),
        'frame',
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('stacki-navigator-row-p1-frame')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('stacki-navigator-row-p1-child')),
        findsNothing,
      );

      // Clear search -> both page-1 nodes return.
      await tester.enterText(
        find.byKey(const ValueKey('stacki-navigator-search')),
        '',
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('stacki-navigator-row-p1-child')),
        findsOneWidget,
      );

      // Collapse and expand p1-frame via per-node chevron.
      await tester.tap(
        find.byKey(const ValueKey('stacki-navigator-toggle-p1-frame')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('stacki-navigator-row-p1-child')),
        findsNothing,
      );
      await tester.tap(
        find.byKey(const ValueKey('stacki-navigator-toggle-p1-frame')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('stacki-navigator-row-p1-child')),
        findsOneWidget,
      );

      // Expand/collapse all button toggles container collapse state.
      await tester.tap(
        find.byKey(const ValueKey('stacki-navigator-expand-all')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('stacki-navigator-row-p1-child')),
        findsNothing,
      );
      await tester.tap(
        find.byKey(const ValueKey('stacki-navigator-expand-all')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('stacki-navigator-row-p1-child')),
        findsOneWidget,
      );

      // Visibility toggle hides node in document but keeps row in tree with eyeOff.
      await tester.tap(
        find.byKey(const ValueKey('stacki-navigator-vis-p1-child')),
      );
      await tester.pumpAndSettle();
      expect(
        container
            .read(documentNodesProvider)
            .firstWhere((n) => n.id == 'p1-child')
            .visible,
        isFalse,
      );
      expect(
        find.byKey(const ValueKey('stacki-navigator-row-p1-child')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('stacki-navigator-vis-p1-child')),
          matching: find.byIcon(LucideIcons.eyeOff),
        ),
        findsOneWidget,
      );

      // Hidden lock button on unselected row ignores pointer events and semantics.
      final lockButtonFinder = find.byKey(
        const ValueKey('stacki-navigator-lock-p1-child'),
      );
      final lockIgnorePointer = tester.widget<IgnorePointer>(
        find
            .ancestor(
              of: lockButtonFinder,
              matching: find.byType(IgnorePointer),
            )
            .first,
      );
      final lockExcludeSemantics = tester.widget<ExcludeSemantics>(
        find
            .ancestor(
              of: lockButtonFinder,
              matching: find.byType(ExcludeSemantics),
            )
            .first,
      );
      expect(lockIgnorePointer.ignoring, isTrue);
      expect(lockExcludeSemantics.excluding, isTrue);

      await tester.tap(lockButtonFinder, warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(
        container
            .read(documentNodesProvider)
            .firstWhere((n) => n.id == 'p1-child')
            .locked,
        isFalse,
      );

      // Selecting the row reveals the lock toggle so tapping it locks the node.
      await tester.tap(
        find.byKey(const ValueKey('stacki-navigator-row-p1-child')),
      );
      await tester.pumpAndSettle();
      await tester.tap(lockButtonFinder);
      await tester.pumpAndSettle();
      expect(
        container
            .read(documentNodesProvider)
            .firstWhere((n) => n.id == 'p1-child')
            .locked,
        isTrue,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('stacki-navigator-lock-p1-child')),
          matching: find.byIcon(LucideIcons.lock),
        ),
        findsOneWidget,
      );

      // Keyboard navigation: tap p1-frame to focus tree, ArrowDown selects child,
      // ArrowUp returns to frame, ArrowLeft collapses, ArrowRight expands.
      await tester.tap(
        find.byKey(const ValueKey('stacki-navigator-row-p1-frame')),
      );
      await tester.pumpAndSettle();
      expect(container.read(selectionProvider), {'p1-frame'});

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(container.read(selectionProvider), {'p1-child'});

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pumpAndSettle();
      expect(container.read(selectionProvider), {'p1-frame'});

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('stacki-navigator-row-p1-child')),
        findsNothing,
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('stacki-navigator-row-p1-child')),
        findsOneWidget,
      );

      // Close button invokes onClose.
      await tester.tap(find.byKey(const ValueKey('stacki-navigator-close')));
      await tester.pumpAndSettle();
      expect(closed, isTrue);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'CanvasEditorSurface Navigator close button and Inspect veto on visibility and lock toggles',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final frame = CanvasNode(
        id: 'nav-veto-frame',
        type: NodeType.frame,
        name: 'Body',
        x: 0,
        y: 0,
        width: 1440,
        height: 800,
        payload: FramePayload(name: 'Body'),
      );
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(documentNodesProvider.notifier).setNodes([frame]);
      container.read(workspaceStudioModeProvider.notifier).state =
          WorkspaceStudioMode.atelier;
      container.read(stackiInteractModeProvider.notifier).state = true;

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: testApp(
            const CanvasEditorSurface(
              projectId: 'nav-veto-test',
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

      // Open Navigator and close via header close button.
      await tester.tap(find.byKey(const ValueKey('stacki-toggle-navigator')));
      await tester.pumpAndSettle();
      expect(container.read(stackiNavigatorVisibleProvider), isTrue);
      await tester.tap(find.byKey(const ValueKey('stacki-navigator-close')));
      await tester.pumpAndSettle();
      expect(container.read(stackiNavigatorVisibleProvider), isFalse);

      // Reopen Navigator and turn Inspect ON (interact false).
      await tester.tap(find.byKey(const ValueKey('stacki-toggle-navigator')));
      await tester.pumpAndSettle();
      container.read(stackiInteractModeProvider.notifier).state = false;
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey('stacki-navigator-vis-nav-veto-frame')),
      );
      await tester.tap(
        find.byKey(const ValueKey('stacki-navigator-row-nav-veto-frame')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('stacki-navigator-lock-nav-veto-frame')),
      );
      await tester.pumpAndSettle();

      final unchanged = container
          .read(documentNodesProvider)
          .firstWhere((n) => n.id == 'nav-veto-frame');
      expect(unchanged.visible, isTrue);
      expect(unchanged.locked, isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Atelier mode: Ctrl+Shift+A creates a component from selection and is vetoed under Inspect',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final rect = CanvasNode(
        id: 'comp-src-1',
        type: NodeType.rectangle,
        name: 'Card Base',
        x: 100,
        y: 120,
        width: 240,
        height: 120,
        payload: ShapePayload(
          fill: const Color(0xFF1F2937),
          stroke: const Color(0xFF94A3B8),
        ),
      );
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(documentNodesProvider.notifier).setNodes([rect]);
      container.read(workspaceStudioModeProvider.notifier).state =
          WorkspaceStudioMode.atelier;
      container.read(stackiInteractModeProvider.notifier).state = true;
      container.read(selectionProvider.notifier).select(rect.id);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: testApp(
            const CanvasEditorSurface(
              projectId: 'atelier-shortcut-comp-test',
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

      Future<void> sendCtrlShiftA() async {
        await tester.sendKeyDownEvent(
          LogicalKeyboardKey.controlLeft,
          character: null,
        );
        await tester.sendKeyDownEvent(
          LogicalKeyboardKey.shiftLeft,
          character: null,
        );
        await tester.sendKeyDownEvent(LogicalKeyboardKey.keyA, character: null);
        await tester.pump();
        await tester.sendKeyUpEvent(LogicalKeyboardKey.keyA);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pumpAndSettle();
      }

      // Inspect ON -> vetoed: selection stays a standalone rectangle.
      container.read(stackiInteractModeProvider.notifier).state = false;
      await tester.pumpAndSettle();
      await sendCtrlShiftA();
      expect(
        container.read(documentNodesProvider).single.type,
        NodeType.rectangle,
      );

      // Inspect OFF -> Ctrl+Shift+A converts selection into a component.
      container.read(stackiInteractModeProvider.notifier).state = true;
      await tester.pumpAndSettle();
      await sendCtrlShiftA();
      final nodes = container.read(documentNodesProvider);
      expect(nodes.any((n) => n.type == NodeType.component), isTrue);
      expect(nodes.any((n) => n.id == 'comp-src-1'), isFalse);

      // Components panel displays the Ctrl+Shift+A hint.
      await tester.tap(find.byKey(const ValueKey('atelier-dock-components')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Shortcut: Ctrl+Shift+A'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Atelier Canvas Settings popover toggles X-ray, spacing, empty elements, text zoom, and Reset (including under Inspect)',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final body = CanvasNode(
        id: 'cs-body',
        type: NodeType.frame,
        name: 'Body',
        x: 0,
        y: 0,
        width: 1440,
        height: 800,
        payload: FramePayload(name: 'Body', background: Colors.transparent)
            .withStackiStyle(
              const StackiStyle(
                backgroundColor: Color(0xFFFFFFFF),
                settingsAttributes: StackiSettingsAttributes(tag: 'body'),
              ),
            ),
      );
      final main = CanvasNode(
        id: 'cs-main',
        type: NodeType.frame,
        name: 'Main',
        parentId: 'cs-body',
        x: 0,
        y: 80,
        width: 1440,
        height: 400,
        payload: FramePayload(name: 'Main', background: Colors.transparent)
            .withStackiStyle(
              const StackiStyle(
                paddingTop: 16,
                paddingRight: 16,
                paddingBottom: 16,
                paddingLeft: 16,
                marginTop: 8,
                settingsAttributes: StackiSettingsAttributes(tag: 'main'),
              ),
            ),
      );

      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(documentNodesProvider.notifier).setNodes([body, main]);
      container.read(workspaceStudioModeProvider.notifier).state =
          WorkspaceStudioMode.atelier;
      container.read(selectionProvider.notifier).select(main.id);
      // Verify toggles stay usable even while Inspect/read-only is active.
      container.read(stackiInteractModeProvider.notifier).state = false;

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: testApp(
            const CanvasEditorSurface(
              projectId: 'atelier-canvas-settings-test',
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

      // Empty container cue is visible initially.
      expect(find.text('Drop elements here'), findsOneWidget);

      // Canvas Settings button uses LucideIcons.slidersHorizontal.
      final settingsBtn = find.byKey(
        const ValueKey('atelier-canvas-settings-btn'),
      );
      expect(settingsBtn, findsOneWidget);
      final btnIcon = tester.widget<Icon>(
        find.descendant(of: settingsBtn, matching: find.byType(Icon)),
      );
      expect(btnIcon.icon, LucideIcons.slidersHorizontal);

      // Open popover.
      await tester.tap(settingsBtn);
      await tester.pumpAndSettle();
      final popover = find.byKey(
        const ValueKey('atelier-canvas-settings-popover'),
      );
      expect(popover, findsOneWidget);

      // Zero Stacki/Webflow in user-visible popover copy.
      final popoverTexts = tester
          .widgetList<Text>(
            find.descendant(of: popover, matching: find.byType(Text)),
          )
          .map((t) => t.data ?? '')
          .join(' ');
      expect(popoverTexts.toLowerCase(), isNot(contains('stacki')));
      expect(popoverTexts.toLowerCase(), isNot(contains('webflow')));

      // Toggle X-ray mode on.
      await tester.tap(find.byKey(const ValueKey('atelier-cs-xray')));
      await tester.pumpAndSettle();
      expect(container.read(atelierXrayModeProvider), isTrue);

      // Toggle Spacing on canvas on.
      await tester.tap(find.byKey(const ValueKey('atelier-cs-spacing')));
      await tester.pumpAndSettle();
      expect(container.read(atelierShowSpacingOverlayProvider), isTrue);

      // Toggle Show empty elements off -> cue hides.
      await tester.tap(find.byKey(const ValueKey('atelier-cs-empty')));
      await tester.pumpAndSettle();
      expect(container.read(atelierShowEmptyElementsProvider), isFalse);
      expect(find.text('Drop elements here'), findsNothing);

      // Select Text zoom 125%.
      await tester.tap(find.text('125%'));
      await tester.pumpAndSettle();
      expect(container.read(atelierTextZoomScaleProvider), 1.25);

      // Verify CanvasPainter received the Atelier view flags.
      final foregroundPainter = tester
          .widgetList<CustomPaint>(
            find.descendant(
              of: find.byKey(const ValueKey('canvas-render-stack')),
              matching: find.byType(CustomPaint),
            ),
          )
          .map((cp) => cp.painter)
          .whereType<CanvasPainter>()
          .last;
      expect(foregroundPainter.atelierXrayMode, isTrue);
      expect(foregroundPainter.atelierShowSpacingOverlay, isTrue);
      expect(foregroundPainter.atelierShowEmptyElements, isFalse);
      expect(foregroundPainter.atelierTextZoomScale, 1.25);

      // Switching to non-Atelier Canvas mode keeps CanvasPainter neutral.
      container.read(workspaceStudioModeProvider.notifier).state =
          WorkspaceStudioMode.canvas;
      await tester.pumpAndSettle();
      final canvasModePainter = tester
          .widgetList<CustomPaint>(
            find.descendant(
              of: find.byKey(const ValueKey('canvas-render-stack')),
              matching: find.byType(CustomPaint),
            ),
          )
          .map((cp) => cp.painter)
          .whereType<CanvasPainter>()
          .last;
      expect(canvasModePainter.atelierShowEdges, isFalse);
      expect(canvasModePainter.atelierXrayMode, isFalse);
      expect(canvasModePainter.atelierShowSpacingOverlay, isFalse);
      expect(canvasModePainter.atelierTextZoomScale, 1.0);
      expect(canvasModePainter.styleOverrides, isNull);

      // Switch back to Atelier mode, reopen popover, and press Reset.
      container.read(workspaceStudioModeProvider.notifier).state =
          WorkspaceStudioMode.atelier;
      await tester.pumpAndSettle();
      await tester.tap(settingsBtn);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('atelier-cs-reset')));
      await tester.pumpAndSettle();

      expect(container.read(atelierShowEdgesProvider), isTrue);
      expect(container.read(atelierShowEmptyElementsProvider), isTrue);
      expect(container.read(atelierXrayModeProvider), isFalse);
      expect(container.read(atelierShowSpacingOverlayProvider), isFalse);
      expect(container.read(stackiGuidesVisibleProvider), isFalse);
      expect(container.read(stackiMultiFrameProvider), isFalse);
      expect(container.read(atelierTextZoomScaleProvider), 1.0);
      expect(find.text('Drop elements here'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Atelier mode: live :hover and :active pseudo-state styles render on canvas pointer hover/press and revert on exit',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      const restingColor = Color(0xFF1E293B);
      const hoverColor = Color(0xFFEF4444);
      const activeColor = Color(0xFF22C55E);

      final card = CanvasNode(
        id: 'hover-card-1',
        type: NodeType.rectangle,
        name: 'Hover Card',
        x: 200,
        y: 200,
        width: 240,
        height: 140,
        payload:
            ShapePayload(
              fill: Colors.transparent,
              stroke: Colors.transparent,
              strokeWidth: 0,
            ).withStackiStyle(
              const StackiStyle(
                backgroundColor: restingColor,
                contextOverrides: {
                  'main|hover': StackiStyle(backgroundColor: hoverColor),
                  'main|active': StackiStyle(backgroundColor: activeColor),
                },
              ),
            ),
      );

      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(documentNodesProvider.notifier).setNodes([card]);
      container.read(workspaceStudioModeProvider.notifier).state =
          WorkspaceStudioMode.atelier;
      container.read(stackiInteractModeProvider.notifier).state = true;

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: testApp(
            const CanvasEditorSurface(
              projectId: 'atelier-live-hover-test',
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

      final cardFinder = find.byKey(
        const ValueKey('canvas-node-layer-hover-card-1'),
      );
      expect(cardFinder, findsOneWidget);
      final cardCenter = tester.getCenter(cardFinder);

      Future<Color> sampleCardCenterPixel() async {
        final boundaryFinder = find.ancestor(
          of: find.byKey(const ValueKey('canvas-render-stack')),
          matching: find.byType(RepaintBoundary),
        );
        final boundary =
            tester.renderObject(boundaryFinder.first) as RenderRepaintBoundary;
        final boundaryOrigin = boundary.localToGlobal(Offset.zero);
        final localPt = cardCenter - boundaryOrigin;
        final color = await tester.runAsync(() async {
          final image = await boundary.toImage(pixelRatio: 1.0);
          final data = await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          );
          final px = _pixel(
            data!,
            image.width,
            localPt.dx.round(),
            localPt.dy.round(),
          );
          image.dispose();
          return px;
        });
        return color!;
      }

      // 1. Resting state.
      expect(container.read(atelierHoveredNodeIdProvider), isNull);
      expect(container.read(atelierPressedNodeIdProvider), isNull);
      expect(
        (await sampleCardCenterPixel()).toARGB32(),
        restingColor.toARGB32(),
      );

      // 2. Pointer hover over node -> :hover style applies live.
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: const Offset(10, 10));
      addTearDown(mouse.removePointer);
      await tester.pump();

      await mouse.moveTo(cardCenter);
      await tester.pumpAndSettle();
      expect(container.read(atelierHoveredNodeIdProvider), card.id);
      expect((await sampleCardCenterPixel()).toARGB32(), hoverColor.toARGB32());

      // 3. Pointer down on node -> :active style takes precedence over :hover.
      await mouse.down(cardCenter);
      await tester.pumpAndSettle();
      expect(container.read(atelierPressedNodeIdProvider), card.id);
      expect(
        (await sampleCardCenterPixel()).toARGB32(),
        activeColor.toARGB32(),
      );

      // 4. Pointer up -> reverts to :hover.
      await mouse.up();
      await tester.pumpAndSettle();
      expect(container.read(atelierPressedNodeIdProvider), isNull);
      expect((await sampleCardCenterPixel()).toARGB32(), hoverColor.toARGB32());

      // 5. Pointer moves away -> reverts to resting style.
      await mouse.moveTo(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(container.read(atelierHoveredNodeIdProvider), isNull);
      expect(
        (await sampleCardCenterPixel()).toARGB32(),
        restingColor.toARGB32(),
      );
      expect(tester.takeException(), isNull);
    },
  );
}

Color _pixel(ByteData data, int width, int x, int y) {
  final offset = (y * width + x) * 4;
  return Color.fromARGB(
    data.getUint8(offset + 3),
    data.getUint8(offset),
    data.getUint8(offset + 1),
    data.getUint8(offset + 2),
  );
}
