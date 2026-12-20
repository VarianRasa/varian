import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_services.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_surface.dart';
import 'package:varian/features/canvas/state/document_edges_provider.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/selection_provider.dart';
import 'package:varian/features/canvas/state/tool_provider.dart';
import 'package:varian/features/canvas/state/viewport_provider.dart';
import 'package:varian/features/canvas/utils/canvas_image_cache.dart';

import '../../test_app.dart';

class _PathProvider extends PathProviderPlatform {
  final String supportPath;
  _PathProvider(this.supportPath);
  @override
  Future<String?> getApplicationSupportPath() async => supportPath;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    final original = PathProviderPlatform.instance;
    final dir = await Directory.systemTemp.createTemp('varian-surface-cov-');
    PathProviderPlatform.instance = _PathProvider(dir.path);
    addTearDown(() async {
      PathProviderPlatform.instance = original;
      if (await dir.exists()) await dir.delete(recursive: true);
    });
    SharedPreferences.setMockInitialValues({});
    CanvasImageCache.instance.clear();
  });

  Future<ProviderContainer> pumpSurface(
    WidgetTester tester,
    List<CanvasNode> nodes, {
    CanvasTool tool = CanvasTool.select,
    bool lockedTool = false,
  }) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(documentNodesProvider.notifier).setNodes(nodes);
    container.read(activeToolProvider.notifier).setTool(tool);
    if (lockedTool) {
      container.read(isToolLockedProvider.notifier).state = true;
    }
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: testApp(
          const CanvasEditorSurface(
            projectId: 'surface-cov-test',
            services: CanvasEditorServices.embedded,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    return container;
  }

  Future<Offset> canvasPoint(WidgetTester tester, Offset world) async {
    final viewport = tester.getRect(
      find.byKey(const ValueKey('canvas-pointer-surface')),
    );
    // viewportProvider default at origin with zoom 1 in these tests.
    return viewport.topLeft + world;
  }

  Future<void> tapAt(WidgetTester tester, Offset screen) async {
    // GestureDetector also registers onDoubleTap, delaying tap recognition
    // by the double-tap timeout; flush it explicitly.
    final gesture = await tester.startGesture(screen);
    await tester.pump();
    await gesture.up();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
  }

  Future<void> dragCreate(
    WidgetTester tester,
    Offset fromScreen,
    Offset delta,
  ) async {
    // Pointer-down first so _pointerDownLocalPosition is recorded, then
    // drag in two moves so pan-start preview and pan-update both fire.
    final gesture = await tester.startGesture(fromScreen);
    await tester.pump();
    await gesture.moveBy(delta / 2);
    await tester.pump();
    await gesture.moveBy(delta / 2);
    await tester.pump();
    await gesture.up();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
  }

  testWidgets('place planners by tap and drag and edit a selected card', (
    tester,
  ) async {
    for (final tool in [
      CanvasTool.calendar,
      CanvasTool.kanban,
      CanvasTool.agenda,
      CanvasTool.checklist,
      CanvasTool.focusTimer,
    ]) {
      final c = await pumpSurface(tester, const [], tool: tool);
      final point = await canvasPoint(tester, const Offset(510, 400));
      if (tool == CanvasTool.agenda) {
        await dragCreate(tester, point, const Offset(340, 280));
      } else {
        await tapAt(tester, point);
      }
      final node = c.read(documentNodesProvider).single;
      expect((node.payload as TodoListPayload).plannerView, tool.plannerView);
      final planner = find.byKey(ValueKey('planner-${node.id}'));
      expect(planner, findsOneWidget);
      final addFinder = tool == CanvasTool.kanban
          ? find.descendant(
              of: planner,
              matching: find.byTooltip('Add to To-do'),
            )
          : find.descendant(of: planner, matching: find.byTooltip('Add task'));
      await tester.tap(addFinder);
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      final titleField = find.descendant(
        of: planner,
        matching: find.widgetWithText(TextField, 'Task title'),
      );
      await tester.ensureVisible(titleField);
      await tester.pumpAndSettle();
      await tester.enterText(titleField, tool.name);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(
        (c.read(documentNodesProvider).single.payload as TodoListPayload)
            .items
            .single
            .text,
        tool.name,
      );
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('spawn rectangle ellipse diamond cylinder via tap tool', (
    tester,
  ) async {
    final cases = <(CanvasTool, NodeType)>[
      (CanvasTool.rectangle, NodeType.rectangle),
      (CanvasTool.ellipse, NodeType.ellipse),
      (CanvasTool.diamond, NodeType.diamond),
      (CanvasTool.cylinder, NodeType.cylinder),
      (CanvasTool.parallelogram, NodeType.parallelogram),
    ];
    for (final (tool, expectedType) in cases) {
      final container = await pumpSurface(tester, const [], tool: tool);
      final point = await canvasPoint(tester, const Offset(400, 350));
      await dragCreate(tester, point, const Offset(140, 100));
      final nodes = container.read(documentNodesProvider);
      expect(nodes, hasLength(1), reason: tool.name);
      expect(nodes.single.type, expectedType, reason: tool.name);
      expect(container.read(activeToolProvider), CanvasTool.select);
      expect(tester.takeException(), isNull, reason: tool.name);
    }
  });

  testWidgets('spawn sticky code flip action matrix timeline poll family', (
    tester,
  ) async {
    final tools = [
      CanvasTool.stickyNote,
      CanvasTool.stickyStack,
      CanvasTool.codeBlock,
      CanvasTool.flipCard,
      CanvasTool.actionButton,
      CanvasTool.matrix2x2,
      CanvasTool.timeline,
      CanvasTool.poll,
      CanvasTool.alignmentScale,
      CanvasTool.spinnerWheel,
      CanvasTool.aiFlowNode,
    ];
    for (final tool in tools) {
      final container = await pumpSurface(tester, const [], tool: tool);
      final point = await canvasPoint(tester, const Offset(500, 400));
      await dragCreate(tester, point, const Offset(120, 90));
      expect(
        container.read(documentNodesProvider),
        hasLength(1),
        reason: tool.name,
      );
      expect(tester.takeException(), isNull, reason: tool.name);
    }
  });

  testWidgets('spawn text frame component todo table column nested', (
    tester,
  ) async {
    final tools = [
      CanvasTool.text,
      CanvasTool.frame,
      CanvasTool.component,
      CanvasTool.todoList,
      CanvasTool.tableGrid,
      CanvasTool.columnContainer,
      CanvasTool.nestedBoard,
    ];
    for (final tool in tools) {
      final container = await pumpSurface(tester, const [], tool: tool);
      final point = await canvasPoint(tester, const Offset(450, 380));
      await dragCreate(tester, point, const Offset(120, 90));
      expect(
        container.read(documentNodesProvider),
        hasLength(1),
        reason: tool.name,
      );
      expect(tester.takeException(), isNull, reason: tool.name);
    }
  });

  testWidgets('spawn chart mindmap diagram shape line arrow', (tester) async {
    final tools = [
      CanvasTool.chart,
      CanvasTool.mindMap,
      CanvasTool.diagramShape,
      CanvasTool.line,
      CanvasTool.arrow,
    ];
    for (final tool in tools) {
      final container = await pumpSurface(tester, const [], tool: tool);
      final point = await canvasPoint(tester, const Offset(480, 390));
      await dragCreate(tester, point, const Offset(120, 90));
      expect(
        container.read(documentNodesProvider),
        hasLength(1),
        reason: tool.name,
      );
      expect(tester.takeException(), isNull, reason: tool.name);
    }
  });

  testWidgets('spawn media family tools', (tester) async {
    final tools = [
      CanvasTool.linkCard,
      CanvasTool.videoCard,
      CanvasTool.audioCard,
      CanvasTool.mapCard,
      CanvasTool.colorSwatch,
      CanvasTool.document,
      CanvasTool.embed,
      CanvasTool.mermaid,
      CanvasTool.sketchCard,
      CanvasTool.mathNode,
    ];
    for (final tool in tools) {
      final container = await pumpSurface(tester, const [], tool: tool);
      final point = await canvasPoint(tester, const Offset(520, 420));
      await tapAt(tester, point);
      expect(
        container.read(documentNodesProvider),
        hasLength(1),
        reason: tool.name,
      );
      expect(tester.takeException(), isNull, reason: tool.name);
    }
  });

  testWidgets('locked tool stays active after spawn', (tester) async {
    final container = await pumpSurface(
      tester,
      const [],
      tool: CanvasTool.rectangle,
      lockedTool: true,
    );
    final point = await canvasPoint(tester, const Offset(400, 350));
    await dragCreate(tester, point, const Offset(140, 100));
    expect(container.read(documentNodesProvider), hasLength(1));
    expect(container.read(activeToolProvider), CanvasTool.rectangle);
    expect(tester.takeException(), isNull);
  });

  testWidgets('pen tool adds points and closes path near first point', (
    tester,
  ) async {
    final container = await pumpSurface(tester, const [], tool: CanvasTool.pen);
    final p1 = await canvasPoint(tester, const Offset(300, 300));
    final p2 = await canvasPoint(tester, const Offset(430, 300));
    final p3 = await canvasPoint(tester, const Offset(430, 420));
    await tapAt(tester, p1);
    await tapAt(tester, p2);
    await tapAt(tester, p3);
    expect(container.read(documentNodesProvider), isEmpty);
    await tapAt(tester, p1);
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      container
          .read(documentNodesProvider)
          .where((n) => n.type == NodeType.vectorPath),
      hasLength(1),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('connector tool links two nodes', (tester) async {
    final a = CanvasNode(
      id: 'node-a',
      type: NodeType.rectangle,
      x: 200,
      y: 250,
      width: 120,
      height: 80,
      payload: ShapePayload(),
    );
    final b = CanvasNode(
      id: 'node-b',
      type: NodeType.rectangle,
      x: 560,
      y: 250,
      width: 120,
      height: 80,
      payload: ShapePayload(),
    );
    final container = await pumpSurface(tester, [
      a,
      b,
    ], tool: CanvasTool.connector);
    await tapAt(tester, await canvasPoint(tester, const Offset(260, 290)));
    await tester.pump(const Duration(milliseconds: 200));
    await tapAt(tester, await canvasPoint(tester, const Offset(620, 290)));
    expect(container.read(documentEdgesProvider), hasLength(1));
    expect(container.read(documentEdgesProvider).single.sourceNodeId, 'node-a');
    expect(container.read(documentEdgesProvider).single.targetNodeId, 'node-b');
    expect(tester.takeException(), isNull);
  });

  testWidgets('eraser tool deletes tapped node but not frame', (tester) async {
    final rect = CanvasNode(
      id: 'del-me',
      type: NodeType.rectangle,
      x: 250,
      y: 280,
      width: 120,
      height: 80,
      payload: ShapePayload(),
    );
    final frame = CanvasNode(
      id: 'keep-frame',
      type: NodeType.frame,
      x: 600,
      y: 250,
      width: 160,
      height: 120,
      payload: FramePayload(),
    );
    final container = await pumpSurface(tester, [
      rect,
      frame,
    ], tool: CanvasTool.eraser);
    await tapAt(tester, await canvasPoint(tester, const Offset(310, 320)));
    expect(
      container.read(documentNodesProvider).any((n) => n.id == 'del-me'),
      isFalse,
    );
    await tapAt(tester, await canvasPoint(tester, const Offset(680, 310)));
    expect(
      container.read(documentNodesProvider).any((n) => n.id == 'keep-frame'),
      isTrue,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('zoom tool tap zooms viewport in', (tester) async {
    final container = await pumpSurface(
      tester,
      const [],
      tool: CanvasTool.zoom,
    );
    final before = container.read(viewportProvider).zoom;
    final point = await canvasPoint(tester, const Offset(500, 400));
    await tapAt(tester, point);
    expect(container.read(viewportProvider).zoom, greaterThan(before));
    expect(tester.takeException(), isNull);
  });

  testWidgets('select tap on todo checkbox toggles item', (tester) async {
    final node = CanvasNode(
      id: 'todo-tap',
      type: NodeType.todoList,
      x: 200,
      y: 200,
      width: 300,
      height: 200,
      payload: TodoListPayload(
        title: 'Tasks',
        showProgressBar: true,
        items: [
          TodoItem(id: 'i1', text: 'First'),
          TodoItem(id: 'i2', text: 'Second'),
        ],
      ),
    );
    final container = await pumpSurface(tester, [node]);
    // headerOffset 42 with progress; first row spans y 42..66, x 8..34.
    await tapAt(tester, await canvasPoint(tester, const Offset(220, 254)));
    final payload = _currentPayload(container, 'todo-tap') as TodoListPayload;
    expect(payload.items.first.isDone, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('select tap clears selection on empty canvas', (tester) async {
    final node = CanvasNode(
      id: 'sel-1',
      type: NodeType.rectangle,
      x: 200,
      y: 200,
      width: 120,
      height: 80,
      payload: ShapePayload(),
    );
    final container = await pumpSurface(tester, [node]);
    container.read(selectionProvider.notifier).select('sel-1');
    await tester.pump();
    // The right edge is covered by the style panel while a node is selected.
    final surface = find.byKey(const ValueKey('canvas-pointer-surface'));
    await tapAt(tester, tester.getCenter(surface));
    expect(container.read(selectionProvider), isEmpty);
    expect(tester.takeException(), isNull);
  });
}

NodePayload _currentPayload(ProviderContainer container, String id) =>
    container.read(documentNodesProvider).firstWhere((n) => n.id == id).payload;
