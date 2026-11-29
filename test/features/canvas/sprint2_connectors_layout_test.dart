import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/domain/models/connector_edge.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/viewport.dart' as model;
import 'package:varian/features/canvas/domain/command_palette.dart';
import 'package:varian/features/canvas/domain/semantic_positioning.dart';
import 'package:varian/features/canvas/presentation/painters/canvas_painter.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_command_palette.dart';
import 'package:varian/features/canvas/utils/auto_layout_engine.dart';
import 'package:varian/features/canvas/utils/connector_quick_create.dart';

CanvasNode _makeRect(
  String id, {
  double x = 0,
  double y = 0,
  double width = 100,
  double height = 60,
  int zIndex = 0,
  String? parentId,
  NodeType type = NodeType.rectangle,
  NodePayload? payload,
}) {
  return CanvasNode(
    id: id,
    type: type,
    x: x,
    y: y,
    width: width,
    height: height,
    zIndex: zIndex,
    parentId: parentId,
    payload: payload ?? ShapePayload(label: id),
  );
}

CanvasNode _makeAutoLayoutFrame(
  String id, {
  required AutoLayoutDirection direction,
  double x = 0,
  double y = 0,
  double width = 400,
  double height = 240,
  int zIndex = 0,
  double padding = 16,
  double itemSpacing = 12,
}) {
  return CanvasNode(
    id: id,
    type: NodeType.frame,
    x: x,
    y: y,
    width: width,
    height: height,
    zIndex: zIndex,
    payload: FramePayload(
      layoutDirection: direction,
      paddingTop: padding,
      paddingRight: padding,
      paddingBottom: padding,
      paddingLeft: padding,
      itemSpacing: itemSpacing,
    ),
  );
}

void main() {
  group('ConnectorQuickCreateEngine', () {
    test('supportsQuickCreate matches diagram, sticky, and mindMap nodes', () {
      final supportedTypes = [
        NodeType.rectangle,
        NodeType.ellipse,
        NodeType.diamond,
        NodeType.cylinder,
        NodeType.parallelogram,
        NodeType.stickyNote,
        NodeType.mindMapNode,
      ];
      for (final type in supportedTypes) {
        final node = _makeRect('n-${type.name}', type: type);
        expect(
          ConnectorQuickCreateEngine.supportsQuickCreate(node),
          isTrue,
          reason: '${type.name} should support quick-create',
        );
      }

      for (final unsupported in [
        NodeType.frame,
        NodeType.text,
        NodeType.image,
      ]) {
        final node = _makeRect(
          'u-${unsupported.name}',
          type: unsupported,
          payload: unsupported == NodeType.frame
              ? FramePayload()
              : unsupported == NodeType.text
              ? TextPayload(text: 'hi')
              : ImagePayload(url: ''),
        );
        expect(
          ConnectorQuickCreateEngine.supportsQuickCreate(node),
          isFalse,
          reason: '${unsupported.name} should not support quick-create',
        );
      }
    });

    test('handlesForNode returns 4 directional handles at offset', () {
      final node = _makeRect('n1', x: 100, y: 200, width: 120, height: 80);
      final handles = ConnectorQuickCreateEngine.handlesForNode(
        node,
        offset: 28.0,
      );
      expect(handles, hasLength(4));

      final byAnchor = {for (final h in handles) h.anchor: h.worldCenter};
      expect(byAnchor[AnchorPosition.top], const Offset(160, 172));
      expect(byAnchor[AnchorPosition.right], const Offset(248, 240));
      expect(byAnchor[AnchorPosition.bottom], const Offset(160, 308));
      expect(byAnchor[AnchorPosition.left], const Offset(72, 240));
    });

    test(
      'hitTestHandle detects handles within hitRadius and misses outside',
      () {
        final node = _makeRect('n1', x: 100, y: 200, width: 120, height: 80);
        expect(
          ConnectorQuickCreateEngine.hitTestHandle(
            node,
            const Offset(250, 242),
            offset: 28.0,
            hitRadius: 14.0,
          ),
          AnchorPosition.right,
        );
        expect(
          ConnectorQuickCreateEngine.hitTestHandle(
            node,
            const Offset(160, 175),
            offset: 28.0,
            hitRadius: 14.0,
          ),
          AnchorPosition.top,
        );
        expect(
          ConnectorQuickCreateEngine.hitTestHandle(
            node,
            const Offset(160, 240),
            offset: 28.0,
            hitRadius: 14.0,
          ),
          isNull,
        );

        final frame = _makeAutoLayoutFrame(
          'f1',
          direction: AutoLayoutDirection.horizontal,
        );
        expect(
          ConnectorQuickCreateEngine.hitTestHandle(
            frame,
            const Offset(428, 120),
          ),
          isNull,
        );
      },
    );

    test(
      'buildConnectedNode places sibling and links edge in all 4 directions',
      () {
        final source = _makeRect('src', x: 100, y: 200, width: 120, height: 80);
        var counter = 0;
        String nextId() => 'gen-${++counter}';

        final right = ConnectorQuickCreateEngine.buildConnectedNode(
          source: source,
          direction: AnchorPosition.right,
          nextZIndex: 5,
          gap: 80.0,
          idGenerator: nextId,
        );
        expect(right.node.x, 300);
        expect(right.node.y, 200);
        expect(right.node.zIndex, 5);
        expect(right.node.type, source.type);
        expect(right.edge.sourceNodeId, 'src');
        expect(right.edge.sourceAnchor, AnchorPosition.right);
        expect(right.edge.targetNodeId, right.node.id);
        expect(right.edge.targetAnchor, AnchorPosition.left);

        final left = ConnectorQuickCreateEngine.buildConnectedNode(
          source: source,
          direction: AnchorPosition.left,
          nextZIndex: 6,
          gap: 80.0,
          idGenerator: nextId,
        );
        expect(left.node.x, -100);
        expect(left.node.y, 200);
        expect(left.edge.targetAnchor, AnchorPosition.right);

        final bottom = ConnectorQuickCreateEngine.buildConnectedNode(
          source: source,
          direction: AnchorPosition.bottom,
          nextZIndex: 7,
          gap: 80.0,
          idGenerator: nextId,
        );
        expect(bottom.node.x, 100);
        expect(bottom.node.y, 360);
        expect(bottom.edge.targetAnchor, AnchorPosition.top);

        final top = ConnectorQuickCreateEngine.buildConnectedNode(
          source: source,
          direction: AnchorPosition.top,
          nextZIndex: 8,
          gap: 80.0,
          idGenerator: nextId,
        );
        expect(top.node.x, 100);
        expect(top.node.y, 40);
        expect(top.edge.targetAnchor, AnchorPosition.bottom);
      },
    );
  });

  group('SemanticPositioningEngine', () {
    test(
      'positionRelativeTo computes exact positions for all 4 directions',
      () {
        final anchor = _makeRect('a', x: 200, y: 200, width: 100, height: 80);
        final moving = _makeRect('m', x: 0, y: 0, width: 60, height: 40);

        expect(
          SemanticPositioningEngine.positionRelativeTo(
            moving: moving,
            anchor: anchor,
            direction: SemanticDirection.above,
            gap: 32,
          ),
          const Offset(220, 128),
        );
        expect(
          SemanticPositioningEngine.positionRelativeTo(
            moving: moving,
            anchor: anchor,
            direction: SemanticDirection.below,
            gap: 32,
          ),
          const Offset(220, 312),
        );
        expect(
          SemanticPositioningEngine.positionRelativeTo(
            moving: moving,
            anchor: anchor,
            direction: SemanticDirection.left,
            gap: 32,
          ),
          const Offset(108, 220),
        );
        expect(
          SemanticPositioningEngine.positionRelativeTo(
            moving: moving,
            anchor: anchor,
            direction: SemanticDirection.right,
            gap: 32,
          ),
          const Offset(332, 220),
        );
      },
    );

    test('swapNodesPreservingConnectors swaps centers and keeps node IDs', () {
      final a = _makeRect('node-a', x: 0, y: 0, width: 100, height: 60);
      final b = _makeRect('node-b', x: 300, y: 200, width: 140, height: 100);

      final centerABefore = a.bounds.center; // (50, 30)
      final centerBBefore = b.bounds.center; // (370, 250)

      final swapped = SemanticPositioningEngine.swapNodesPreservingConnectors(
        a,
        b,
      );
      expect(swapped.updatedA.id, 'node-a');
      expect(swapped.updatedB.id, 'node-b');
      expect(swapped.updatedA.bounds.center, centerBBefore);
      expect(swapped.updatedB.bounds.center, centerABefore);
      expect(swapped.updatedA.width, a.width);
      expect(swapped.updatedB.width, b.width);
    });

    test('computeLayeredDiagramLayout arranges DAG left-to-right', () {
      final a = _makeRect('A', x: 10, y: 10, width: 100, height: 60);
      final b = _makeRect('B', x: 10, y: 20, width: 100, height: 60);
      final c = _makeRect('C', x: 10, y: 30, width: 100, height: 60);
      final d = _makeRect('D', x: 10, y: 40, width: 100, height: 60);
      final edges = [
        const CanvasEdge(id: 'e1', sourceNodeId: 'A', targetNodeId: 'B'),
        const CanvasEdge(id: 'e2', sourceNodeId: 'A', targetNodeId: 'C'),
        const CanvasEdge(id: 'e3', sourceNodeId: 'B', targetNodeId: 'D'),
        const CanvasEdge(id: 'e4', sourceNodeId: 'C', targetNodeId: 'D'),
      ];

      final positions = SemanticPositioningEngine.computeLayeredDiagramLayout(
        nodes: [a, b, c, d],
        edges: edges,
        layerGap: 120,
        siblingGap: 40,
      );

      expect(positions.keys, containsAll(['A', 'B', 'C', 'D']));
      // Layer 0: A, Layer 1: B & C, Layer 2: D
      expect(
        positions['B']!.dx,
        greaterThanOrEqualTo(positions['A']!.dx + 100 + 120),
      );
      expect(positions['C']!.dx, positions['B']!.dx);
      expect(
        positions['D']!.dx,
        greaterThanOrEqualTo(positions['B']!.dx + 100 + 120),
      );
      expect((positions['C']!.dy - positions['B']!.dy).abs(), 100);
    });

    test(
      'computeLayeredDiagramLayout handles cycles safely without looping',
      () {
        final a = _makeRect('A', x: 0, y: 0, width: 80, height: 50);
        final b = _makeRect('B', x: 20, y: 0, width: 80, height: 50);
        final c = _makeRect('C', x: 40, y: 0, width: 80, height: 50);
        final edges = [
          const CanvasEdge(id: 'e1', sourceNodeId: 'A', targetNodeId: 'B'),
          const CanvasEdge(id: 'e2', sourceNodeId: 'B', targetNodeId: 'C'),
          const CanvasEdge(id: 'e3', sourceNodeId: 'C', targetNodeId: 'A'),
        ];

        final positions = SemanticPositioningEngine.computeLayeredDiagramLayout(
          nodes: [a, b, c],
          edges: edges,
        );

        expect(positions.length, 3);
        for (final pos in positions.values) {
          expect(pos.dx.isFinite, isTrue);
          expect(pos.dy.isFinite, isTrue);
        }
        expect(positions['B']!.dx, greaterThan(positions['A']!.dx));
        expect(positions['C']!.dx, greaterThan(positions['B']!.dx));
      },
    );
  });

  group('AutoLayoutEngine.resolveDropZone', () {
    test('resolves empty, start, middle, and end in horizontal frame', () {
      final frame = _makeAutoLayoutFrame(
        'f-h',
        direction: AutoLayoutDirection.horizontal,
        x: 0,
        y: 0,
        width: 400,
        height: 200,
      );

      // Empty frame
      final emptyDrop = AutoLayoutEngine.resolveDropZone(
        dragWorldCenter: const Offset(100, 100),
        allNodes: [frame],
      );
      expect(emptyDrop, isNotNull);
      expect(emptyDrop!.frameId, 'f-h');
      expect(emptyDrop.insertIndex, 0);
      expect(emptyDrop.lineStart.dx, emptyDrop.lineEnd.dx); // Vertical guide

      final c1 = _makeRect(
        'c1',
        x: 20,
        y: 20,
        width: 80,
        height: 60,
        parentId: 'f-h',
      );
      final c2 = _makeRect(
        'c2',
        x: 140,
        y: 20,
        width: 80,
        height: 60,
        parentId: 'f-h',
      );

      // Start (before c1 center at x=60)
      final startDrop = AutoLayoutEngine.resolveDropZone(
        dragWorldCenter: const Offset(30, 50),
        allNodes: [frame, c1, c2],
      );
      expect(startDrop!.insertIndex, 0);

      // Middle (between c1 center 60 and c2 center 180)
      final midDrop = AutoLayoutEngine.resolveDropZone(
        dragWorldCenter: const Offset(120, 50),
        allNodes: [frame, c1, c2],
      );
      expect(midDrop!.insertIndex, 1);
      expect(midDrop.lineStart.dx, closeTo(120, 0.01));

      // End (after c2 center 180)
      final endDrop = AutoLayoutEngine.resolveDropZone(
        dragWorldCenter: const Offset(260, 50),
        allNodes: [frame, c1, c2],
      );
      expect(endDrop!.insertIndex, 2);
    });

    test('resolves empty, start, middle, and end in vertical frame', () {
      final frame = _makeAutoLayoutFrame(
        'f-v',
        direction: AutoLayoutDirection.vertical,
        x: 0,
        y: 0,
        width: 240,
        height: 400,
      );

      final emptyDrop = AutoLayoutEngine.resolveDropZone(
        dragWorldCenter: const Offset(100, 100),
        allNodes: [frame],
      );
      expect(emptyDrop, isNotNull);
      expect(emptyDrop!.insertIndex, 0);
      expect(emptyDrop.lineStart.dy, emptyDrop.lineEnd.dy); // Horizontal guide

      final c1 = _makeRect(
        'c1',
        x: 20,
        y: 20,
        width: 100,
        height: 60,
        parentId: 'f-v',
      );
      final c2 = _makeRect(
        'c2',
        x: 20,
        y: 120,
        width: 100,
        height: 60,
        parentId: 'f-v',
      );

      expect(
        AutoLayoutEngine.resolveDropZone(
          dragWorldCenter: const Offset(80, 30),
          allNodes: [frame, c1, c2],
        )!.insertIndex,
        0,
      );
      final mid = AutoLayoutEngine.resolveDropZone(
        dragWorldCenter: const Offset(80, 100),
        allNodes: [frame, c1, c2],
      )!;
      expect(mid.insertIndex, 1);
      expect(mid.lineStart.dy, closeTo(100, 0.01));
      expect(
        AutoLayoutEngine.resolveDropZone(
          dragWorldCenter: const Offset(80, 260),
          allNodes: [frame, c1, c2],
        )!.insertIndex,
        2,
      );
    });

    test('ignores freeform frames and draggingNodeIds', () {
      final freeform = _makeAutoLayoutFrame(
        'free',
        direction: AutoLayoutDirection.none,
        x: 0,
        y: 0,
        width: 300,
        height: 300,
      );
      expect(
        AutoLayoutEngine.resolveDropZone(
          dragWorldCenter: const Offset(50, 50),
          allNodes: [freeform],
        ),
        isNull,
      );

      final autoFrame = _makeAutoLayoutFrame(
        'auto',
        direction: AutoLayoutDirection.horizontal,
        x: 0,
        y: 0,
        width: 300,
        height: 300,
      );
      expect(
        AutoLayoutEngine.resolveDropZone(
          dragWorldCenter: const Offset(50, 50),
          allNodes: [autoFrame],
          draggingNodeIds: {'auto'},
        ),
        isNull,
      );
    });
  });

  group('CanvasCommandCatalog & CanvasCommandPalette multi-step', () {
    test('registers diagram_auto_layout, swap_nodes, and semantic_move', () {
      final withSelection = CanvasCommandCatalog.core(
        readOnly: false,
        hasSelection: true,
      );
      final byId = {for (final cmd in withSelection) cmd.id: cmd};

      expect(byId['arrange.diagram_auto_layout']?.title, 'Auto-layout diagram');
      expect(
        byId['arrange.diagram_auto_layout']?.category,
        CanvasCommandCategory.arrange,
      );
      expect(byId['arrange.diagram_auto_layout']?.requiresEdit, isTrue);
      expect(byId['arrange.diagram_auto_layout']?.enabled, isTrue);

      expect(
        byId['arrange.swap_nodes']?.title,
        'Swap two selected nodes (preserve connectors)',
      );
      expect(byId['arrange.swap_nodes']?.enabled, isTrue);

      expect(
        byId['arrange.semantic_move']?.title,
        'Move selection relative to target...',
      );
      expect(byId['arrange.semantic_move']?.enabled, isTrue);

      final withoutSelection = CanvasCommandCatalog.core(
        readOnly: false,
        hasSelection: false,
      );
      final noSelMap = {for (final cmd in withoutSelection) cmd.id: cmd};
      expect(noSelMap['arrange.swap_nodes']?.enabled, isFalse);
      expect(noSelMap['arrange.semantic_move']?.enabled, isFalse);
    });

    testWidgets(
      'multi-step prompt filters options, selects, and handles Escape',
      (tester) async {
        String? pickedOption;
        var backCalled = false;

        const prompt = CanvasMultiStepPrompt(
          commandId: 'arrange.semantic_move',
          stepTitle: 'Choose relative direction',
          options: [
            CanvasMultiStepOption(
              id: 'above',
              label: 'Above target',
              subtitle: 'Place directly above',
            ),
            CanvasMultiStepOption(
              id: 'below',
              label: 'Below target',
              subtitle: 'Place directly below',
            ),
            CanvasMultiStepOption(
              id: 'right',
              label: 'Right of target',
              subtitle: 'Place to the right',
            ),
          ],
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(
              body: CanvasCommandPalette(
                commands: const [],
                onSelected: (_) {},
                activeMultiStep: prompt,
                onMultiStepSelected: (id) => pickedOption = id,
                onMultiStepBack: () => backCalled = true,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Choose relative direction'), findsOneWidget);
        expect(find.text('Above target'), findsOneWidget);
        expect(find.text('Below target'), findsOneWidget);
        expect(find.text('Right of target'), findsOneWidget);

        // Filter to "below"
        await tester.enterText(find.byType(TextField), 'below');
        await tester.pumpAndSettle();

        expect(find.text('Below target'), findsOneWidget);
        expect(find.text('Above target'), findsNothing);
        expect(find.text('Right of target'), findsNothing);

        // Tap filtered option
        await tester.tap(find.text('Below target'));
        await tester.pumpAndSettle();
        expect(pickedOption, 'below');

        // Press Escape to go back
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(backCalled, isTrue);
      },
    );

    test(
      'CanvasPainter paints activeDropZone and quick-create handles cleanly',
      () {
        final node = _makeRect('n1', x: 100, y: 100, width: 120, height: 80);
        final painter = CanvasPainter(
          nodes: [node],
          viewport: const model.Viewport(x: 0, y: 0, zoom: 1.0),
          selectedNodeIds: const {'n1'},
          activeDropZone: const AutoLayoutDropZone(
            frameId: 'f1',
            insertIndex: 1,
            lineStart: Offset(200, 50),
            lineEnd: Offset(200, 250),
          ),
          showQuickCreateHandles: true,
        );

        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder);
        expect(
          () => painter.paint(canvas, const Size(800, 600)),
          returnsNormally,
        );
        recorder.endRecording();
      },
    );
  });
}
