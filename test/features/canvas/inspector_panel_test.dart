import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:varian/app/widgets/forui_primitives.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/theme_mode_provider.dart';
import 'package:varian/domain/models/model3d_payload.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/widgets/color_picker_primitives.dart';
import 'package:varian/features/canvas/presentation/widgets/inspector_panel.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/selection_provider.dart';

void main() {
  testWidgets('InspectorPanel ignores a selection missing from the document', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          selectionProvider.overrideWith(
            (ref) => SelectionNotifier()..select('missing-node'),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: FTheme(
            data: AppTheme.darkForui,
            platform: resolveForuiPlatform(),
            child: const InspectorPanel(),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(find.text('NO SELECTION'), findsOneWidget);
  });

  testWidgets(
    'InspectorPanel does not update a provider while syncing fields',
    (tester) async {
      final node = CanvasNode(
        id: 'node-1',
        type: NodeType.rectangle,
        x: 0,
        y: 0,
        width: 120,
        height: 80,
        payload: ShapePayload(),
      );
      final container = ProviderContainer();
      addTearDown(container.dispose);

      container.read(documentNodesProvider.notifier).setNodes([node]);
      container.read(selectionProvider.notifier).select(node.id);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            home: FTheme(
              data: AppTheme.darkForui,
              platform: resolveForuiPlatform(),
              child: const InspectorPanel(),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);

      container
          .read(documentNodesProvider.notifier)
          .updateNode(node.copyWith(x: 120));
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(container.read(documentNodesProvider).single.x, 120);
    },
  );

  testWidgets('model inspector exposes preview actions and metadata', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final node = CanvasNode(
      id: 'model-node',
      type: NodeType.model3d,
      x: 0,
      y: 0,
      width: 320,
      height: 240,
      payload: Model3DPayload(
        fileName: 'chair.glb',
        fileSizeText: '24 B',
        artifactReference: 'varian-model3d://model-1',
      ),
    );
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(documentNodesProvider.notifier).setNodes([node]);
    container.read(selectionProvider.notifier).select(node.id);

    var resetCount = 0;
    var retryCount = 0;
    var replaceCount = 0;
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: FTheme(
            data: AppTheme.darkForui,
            platform: resolveForuiPlatform(),
            child: InspectorPanel(
              width: 240,
              onResetModel3d: (_) => resetCount++,
              onRetryModel3d: (_) => retryCount++,
              onReplaceModel3d: (_) async => replaceCount++,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('GLB MODEL'), findsOneWidget);
    expect(find.text('chair.glb'), findsOneWidget);
    expect(find.text('Reset view'), findsOneWidget);
    expect(find.text('Retry preview'), findsOneWidget);

    await tester.tap(find.text('Reset view'));
    await tester.tap(find.text('Retry preview'));
    await tester.tap(find.text('Replace GLB'));
    await tester.pump(const Duration(milliseconds: 200));

    expect(resetCount, 1);
    expect(retryCount, 1);
    expect(replaceCount, 1);
  });

  testWidgets('model inspector exposes Sketchfab display controls', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final node = CanvasNode(
      id: 'model-controls',
      type: NodeType.model3d,
      x: 0,
      y: 0,
      width: 320,
      height: 240,
      payload: Model3DPayload(
        fileName: 'car.glb',
        artifactReference: 'varian-model3d://model-controls',
      ),
    );
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(documentNodesProvider.notifier).setNodes([node]);
    container.read(selectionProvider.notifier).select(node.id);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: FTheme(
            data: AppTheme.darkForui,
            platform: resolveForuiPlatform(),
            child: const InspectorPanel(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    for (final label in [
      'WIREFRAME (5)',
      'Single Sided',
      'VIEWPORT',
      '3D',
      '3D + 2D',
      '2D',
      'Transparent background',
      'RENDER (1)',
      'Final Render',
      'No Post-Processing',
      'MATERIAL CHANNELS (2)',
      'Base Color',
      'Metalness',
      'Roughness',
      'Normal Map',
      'AO map',
      'Cavity',
      'Opacity',
      'Specular F0',
      'Clear Coat',
      'Clear Coat Roughness',
      'Clear Coat Normal Map',
      'GEOMETRY (3)',
      'Matcap',
      'Matcap+Surface',
      'Wireframe',
      'Vertex Normals',
      'UV (4)',
      'UV Checker',
    ]) {
      expect(
        find.text(label),
        label == 'Opacity' ? findsWidgets : findsOneWidget,
        reason: label,
      );
    }

    Future<void> tapLabel(String label) async {
      final finder = find.text(label).last;
      await tester.ensureVisible(finder);
      await tester.tap(finder);
      await tester.pump(const Duration(milliseconds: 150));
    }

    await tapLabel('3D + 2D');
    await tapLabel('No Post-Processing');
    var updated =
        container.read(documentNodesProvider).single.payload as Model3DPayload;
    expect(
      updated.inspectorSelection,
      Model3DInspectorSelection.noPostProcessing,
    );
    expect(updated.renderMode, Model3DRenderMode.noPostProcessing);
    expect(updated.materialChannel, Model3DMaterialChannel.baseColor);
    expect(updated.geometryMode, Model3DGeometryMode.none);
    expect(updated.uvChecker, isFalse);

    await tapLabel('Metalness');
    updated =
        container.read(documentNodesProvider).single.payload as Model3DPayload;
    expect(updated.inspectorSelection, Model3DInspectorSelection.metalness);
    expect(updated.renderMode, Model3DRenderMode.finalRender);
    expect(updated.materialChannel, Model3DMaterialChannel.metalness);
    expect(updated.geometryMode, Model3DGeometryMode.none);
    expect(updated.uvChecker, isFalse);

    await tapLabel('Vertex Normals');
    updated =
        container.read(documentNodesProvider).single.payload as Model3DPayload;
    expect(updated.inspectorSelection, Model3DInspectorSelection.vertexNormals);
    expect(updated.renderMode, Model3DRenderMode.finalRender);
    expect(updated.materialChannel, Model3DMaterialChannel.baseColor);
    expect(updated.geometryMode, Model3DGeometryMode.vertexNormals);
    expect(updated.uvChecker, isFalse);

    await tapLabel('Wireframe');
    updated =
        container.read(documentNodesProvider).single.payload as Model3DPayload;
    expect(updated.inspectorSelection, Model3DInspectorSelection.wireframe);
    expect(updated.geometryMode, Model3DGeometryMode.wireframe);
    expect(updated.uvChecker, isFalse);

    final disableWireframe = find.bySemanticsLabel('Disable wireframe');
    await tester.drag(find.byType(ListView).last, const Offset(0, 500));
    await tester.pump();
    await tester.ensureVisible(disableWireframe);
    await tester.tap(disableWireframe);
    await tester.pump(const Duration(milliseconds: 150));
    updated =
        container.read(documentNodesProvider).single.payload as Model3DPayload;
    expect(updated.inspectorSelection, Model3DInspectorSelection.finalRender);
    expect(updated.geometryMode, Model3DGeometryMode.none);

    await tester.drag(find.byType(ListView).last, const Offset(0, -500));
    await tester.pump();
    await tapLabel('UV Checker');

    final switches = find.byType(FSwitch);
    await tester.ensureVisible(switches.at(2));
    await tester.tap(switches.at(2));
    await tester.pump(const Duration(milliseconds: 150));

    updated =
        container.read(documentNodesProvider).single.payload as Model3DPayload;
    expect(updated.viewportMode, Model3DViewportMode.threeDAndTwoD);
    expect(updated.inspectorSelection, Model3DInspectorSelection.uvChecker);
    expect(updated.renderMode, Model3DRenderMode.finalRender);
    expect(updated.materialChannel, Model3DMaterialChannel.baseColor);
    expect(updated.geometryMode, Model3DGeometryMode.none);
    expect(updated.uvChecker, isTrue);
    expect(updated.transparentBackground, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('board inspector controls stay within the panel width', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final payloads = <NodePayload>[
      TodoListPayload(
        title: 'Design Review Checklist',
        items: [
          TodoItem(id: 'todo-1', text: 'Color contrast check', isDone: true),
          TodoItem(id: 'todo-2', text: 'Typography hierarchy', isDone: true),
          TodoItem(id: 'todo-3', text: 'QA and release'),
        ],
      ),
      ColumnPayload(
        headerTitle: 'Sprint Backlog',
        cards: [
          const ColumnCardItem(id: 'card-1', title: 'Implement Canvas'),
          const ColumnCardItem(id: 'card-2', title: 'Add Color Palette'),
          const ColumnCardItem(id: 'card-3', title: 'QA & Release'),
        ],
      ),
    ];

    for (final payload in payloads) {
      final node = CanvasNode(
        id: 'board-node',
        type: payload is TodoListPayload
            ? NodeType.todoList
            : NodeType.columnContainer,
        x: 0,
        y: 0,
        width: 120,
        height: 80,
        payload: payload,
      );
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(documentNodesProvider.notifier).setNodes([node]);
      container.read(selectionProvider.notifier).select(node.id);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            home: FTheme(
              data: AppTheme.darkForui,
              platform: resolveForuiPlatform(),
              child: const InspectorPanel(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('custom color picker dialog renders and stays bounded', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1024, 768);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final node = CanvasNode(
      id: 'color-node',
      type: NodeType.rectangle,
      x: 0,
      y: 0,
      width: 120,
      height: 80,
      payload: ShapePayload(),
    );
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(documentNodesProvider.notifier).setNodes([node]);
    container.read(selectionProvider.notifier).select(node.id);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: FTheme(
            data: AppTheme.darkForui,
            platform: resolveForuiPlatform(),
            child: const InspectorPanel(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('Pick Fill Color'));
    await tester.pumpAndSettle();

    expect(find.byType(InspectorColorPickerArea), findsOneWidget);
    expect(find.byType(InspectorColorPickerSlider), findsNWidgets(2));
    expect(find.text('RGB'), findsOneWidget);
    expect(find.text('HSV'), findsOneWidget);
    expect(find.text('HEX'), findsOneWidget);
    expect(find.text('Done'), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(
      tester.getRect(find.byType(InspectorColorPickerArea)).right,
      lessThanOrEqualTo(1024),
    );
  });

  testWidgets('color picker HEX input ignores incomplete colors', (
    tester,
  ) async {
    final node = CanvasNode(
      id: 'color-node',
      type: NodeType.rectangle,
      x: 0,
      y: 0,
      width: 120,
      height: 80,
      payload: ShapePayload(),
    );
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(documentNodesProvider.notifier).setNodes([node]);
    container.read(selectionProvider.notifier).select(node.id);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: FTheme(
            data: AppTheme.darkForui,
            platform: resolveForuiPlatform(),
            child: const InspectorPanel(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Pick Fill Color'));
    await tester.pumpAndSettle();

    final hexField = find.byKey(const ValueKey('color-picker-hex'));
    await tester.enterText(hexField, '#00ff00');
    await tester.pump();
    expect(
      (container.read(documentNodesProvider).single.payload as ShapePayload)
          .fill,
      const Color(0xFF00FF00),
    );

    await tester.enterText(hexField, '#12');
    await tester.pump();
    expect(
      (container.read(documentNodesProvider).single.payload as ShapePayload)
          .fill,
      const Color(0xFF00FF00),
    );
    expect(find.text('Use 3, 6, or 8 hexadecimal digits.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('color picker RGB and HSV fields update color', (tester) async {
    final node = CanvasNode(
      id: 'color-node',
      type: NodeType.rectangle,
      x: 0,
      y: 0,
      width: 120,
      height: 80,
      payload: ShapePayload(),
    );
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(documentNodesProvider.notifier).setNodes([node]);
    container.read(selectionProvider.notifier).select(node.id);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: FTheme(
            data: AppTheme.darkForui,
            platform: resolveForuiPlatform(),
            child: const InspectorPanel(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Pick Fill Color'));
    await tester.pumpAndSettle();

    Future<void> enterChannel(String channel, String value) async {
      await tester.enterText(
        find.byKey(ValueKey('color-picker-$channel')),
        value,
      );
      await tester.pump();
    }

    await enterChannel('r', '255');
    await enterChannel('g', '128');
    await enterChannel('b', '64');
    var color =
        (container.read(documentNodesProvider).single.payload as ShapePayload)
            .fill;
    expect(color.r, closeTo(1, 0.01));
    expect(color.g, closeTo(128 / 255, 0.01));
    expect(color.b, closeTo(64 / 255, 0.01));

    await enterChannel('h', '120');
    await enterChannel('s', '50');
    await enterChannel('v', '75');
    color =
        (container.read(documentNodesProvider).single.payload as ShapePayload)
            .fill;
    final hsv = HSVColor.fromColor(color);
    expect(hsv.hue, closeTo(120, 1));
    expect(hsv.saturation, closeTo(0.5, 0.01));
    expect(hsv.value, closeTo(0.75, 0.01));

    await enterChannel('s', '120');
    color =
        (container.read(documentNodesProvider).single.payload as ShapePayload)
            .fill;
    expect(HSVColor.fromColor(color).saturation, 1);
    expect(
      tester
          .widget<UiTextField>(find.byKey(const ValueKey('color-picker-s')))
          .controller!
          .text,
      '100',
    );

    await tester.enterText(
      find.byKey(const ValueKey('color-picker-hex')),
      '#FF0000',
    );
    await tester.pump();
    expect(
      tester
          .widget<UiTextField>(find.byKey(const ValueKey('color-picker-r')))
          .controller!
          .text,
      '255',
    );
    expect(
      tester
          .widget<UiTextField>(find.byKey(const ValueKey('color-picker-g')))
          .controller!
          .text,
      '0',
    );
    expect(
      tester
          .widget<UiTextField>(find.byKey(const ValueKey('color-picker-h')))
          .controller!
          .text,
      '0',
    );
  });

  testWidgets('color picker area keeps drag gestures alive', (tester) async {
    final node = CanvasNode(
      id: 'color-node',
      type: NodeType.rectangle,
      x: 0,
      y: 0,
      width: 120,
      height: 80,
      payload: ShapePayload(),
    );
    final initialColor = (node.payload as ShapePayload).fill;
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(documentNodesProvider.notifier).setNodes([node]);
    container.read(selectionProvider.notifier).select(node.id);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: FTheme(
            data: AppTheme.darkForui,
            platform: resolveForuiPlatform(),
            child: const InspectorPanel(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Pick Fill Color'));
    await tester.pumpAndSettle();

    final area = tester.getRect(find.byType(InspectorColorPickerArea));
    final gesture = await tester.startGesture(
      Offset(area.left + area.width * 0.2, area.top + area.height * 0.2),
    );
    await tester.pump();
    final firstColor =
        (container.read(documentNodesProvider).single.payload as ShapePayload)
            .fill;

    await gesture.moveTo(
      Offset(area.left + area.width * 0.8, area.top + area.height * 0.8),
    );
    await tester.pump();
    final secondColor =
        (container.read(documentNodesProvider).single.payload as ShapePayload)
            .fill;
    await gesture.up();

    expect(firstColor, isNot(initialColor));
    expect(secondColor, isNot(firstColor));
    expect(tester.takeException(), isNull);
  });

  testWidgets('color picker dialog fits a 320px viewport', (tester) async {
    tester.view.physicalSize = const Size(320, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final node = CanvasNode(
      id: 'color-node',
      type: NodeType.rectangle,
      x: 0,
      y: 0,
      width: 120,
      height: 80,
      payload: ShapePayload(),
    );
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(documentNodesProvider.notifier).setNodes([node]);
    container.read(selectionProvider.notifier).select(node.id);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: FTheme(
            data: AppTheme.darkForui,
            platform: resolveForuiPlatform(),
            child: const InspectorPanel(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Pick Fill Color'));
    await tester.pumpAndSettle();

    final dialogRect = tester.getRect(find.byType(FDialog));
    expect(dialogRect.left, greaterThanOrEqualTo(0));
    expect(dialogRect.right, lessThanOrEqualTo(320));
    expect(dialogRect.top, greaterThanOrEqualTo(0));
    expect(dialogRect.bottom, lessThanOrEqualTo(600));
    expect(tester.takeException(), isNull);
  });

  testWidgets('InspectorPanel applies tidy alignment to multiple nodes', (
    tester,
  ) async {
    final nodes = [
      CanvasNode(
        id: 'node-1',
        type: NodeType.rectangle,
        x: 0,
        y: 0,
        width: 120,
        height: 80,
        payload: ShapePayload(),
      ),
      CanvasNode(
        id: 'node-2',
        type: NodeType.rectangle,
        x: 240,
        y: 100,
        width: 80,
        height: 60,
        payload: ShapePayload(),
      ),
    ];
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(documentNodesProvider.notifier).setNodes(nodes);
    container
        .read(selectionProvider.notifier)
        .selectAll(nodes.map((node) => node.id).toList());

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: FTheme(
            data: AppTheme.darkForui,
            platform: resolveForuiPlatform(),
            child: const InspectorPanel(),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);

    await tester.tap(find.bySemanticsLabel('Align Left'));
    await tester.pump(const Duration(milliseconds: 100));

    final aligned = container.read(documentNodesProvider);
    expect(aligned.map((node) => node.x), everyElement(0));
  });

  group('accessibility', () {
    testWidgets('color picker controls expose clear semantics labels', (
      tester,
    ) async {
      final semanticsHandle = tester.ensureSemantics();

      final node = CanvasNode(
        id: 'color-node',
        type: NodeType.rectangle,
        x: 0,
        y: 0,
        width: 120,
        height: 80,
        payload: ShapePayload(),
      );
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(documentNodesProvider.notifier).setNodes([node]);
      container.read(selectionProvider.notifier).select(node.id);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            home: FTheme(
              data: AppTheme.darkForui,
              platform: resolveForuiPlatform(),
              child: const InspectorPanel(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Pick Fill Color'));
      await tester.pumpAndSettle();

      for (final label in [
        'Color area',
        'Hue',
        'Alpha',
        'HEX color input',
        'Done',
      ]) {
        expect(find.bySemanticsLabel(label), findsOneWidget);
      }

      final beforeIncrease =
          (container.read(documentNodesProvider).single.payload as ShapePayload)
              .fill;
      tester.semantics.performAction(
        find.semantics.byLabel('Color area'),
        SemanticsAction.increase,
      );
      await tester.pump();
      final afterIncrease =
          (container.read(documentNodesProvider).single.payload as ShapePayload)
              .fill;
      expect(afterIncrease, isNot(beforeIncrease));

      semanticsHandle.dispose();
      expect(tester.takeException(), isNull);
    });
  });
}
