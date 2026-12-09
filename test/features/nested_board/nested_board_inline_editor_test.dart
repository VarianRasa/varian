import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/drawing_payload.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/painters/node_painter.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_panel_controller.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_services.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_surface.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_toolbar_editor_dock.dart';
import 'package:varian/features/canvas/presentation/widgets/nested_board_editor_host.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/selection_provider.dart';
import 'package:varian/features/canvas/state/tool_provider.dart';
import 'package:varian/features/canvas/state/viewport_provider.dart';

import '../../test_app.dart';

void main() {
  testWidgets(
    'NestedBoardMetadataInlineEditor draws brush strokes directly and supports undo',
    (tester) async {
      NodePayload? savedPayload;
      final boardNode = CanvasNode(
        id: 'board-brush-test',
        type: NodeType.nestedBoard,
        x: 0,
        y: 0,
        width: 420,
        height: 360,
        payload: NestedBoardPayload(boardName: 'Sketch Board'),
      );

      await tester.pumpWidget(
        testApp(
          SizedBox(
            width: 420,
            height: 360,
            child: NestedBoardMetadataInlineEditor(
              node: boardNode,
              onOpenWorkspace: (_) {},
              onSave: (payload) => savedPayload = payload,
              onCancel: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final canvasFinder = find.byKey(const ValueKey('nested-mini-canvas'));
      expect(canvasFinder, findsOneWidget);
      final canvasCenter = tester.getCenter(canvasFinder);

      await tester.dragFrom(
        canvasCenter - const Offset(40, 20),
        const Offset(80, 40),
      );
      await tester.pumpAndSettle();

      expect(find.text('1'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('nested-mini-undo')));
      await tester.pumpAndSettle();
      expect(find.text('0'), findsOneWidget);

      await tester.dragFrom(
        canvasCenter - const Offset(30, 10),
        const Offset(60, 25),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(savedPayload, isA<NestedBoardPayload>());
      final nested = savedPayload! as NestedBoardPayload;
      expect(nested.subNodes, hasLength(1));
      expect(nested.subNodes.single.type, NodeType.drawing);
      expect(nested.subNodes.single.payload, isA<DrawingPayload>());
      expect(nested.childNodeCount, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'NestedBoardMetadataInlineEditor supports Sticky Note, Shape, Text, and Eraser',
    (tester) async {
      NodePayload? savedPayload;
      final boardNode = CanvasNode(
        id: 'board-tools-test',
        type: NodeType.nestedBoard,
        x: 0,
        y: 0,
        width: 460,
        height: 400,
        payload: NestedBoardPayload(boardName: 'Mixed Board'),
      );

      await tester.pumpWidget(
        testApp(
          SizedBox(
            width: 460,
            height: 400,
            child: NestedBoardMetadataInlineEditor(
              node: boardNode,
              onOpenWorkspace: (_) {},
              onSave: (payload) => savedPayload = payload,
              onCancel: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final canvasFinder = find.byKey(const ValueKey('nested-mini-canvas'));
      final canvasRect = tester.getRect(canvasFinder);

      // Add Sticky Note + edit inline text
      await tester.tap(find.byKey(const ValueKey('nested-mini-tool-sticky')));
      await tester.pumpAndSettle();
      await tester.tapAt(canvasRect.topLeft + const Offset(80, 60));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('nested-mini-node-text-input')),
        'Moodboard idea',
      );
      await tester.tap(
        find.byKey(const ValueKey('nested-mini-node-text-done')),
      );
      await tester.pumpAndSettle();

      // Add Shape
      await tester.tap(find.byKey(const ValueKey('nested-mini-tool-shape')));
      await tester.pumpAndSettle();
      await tester.tapAt(canvasRect.topLeft + const Offset(220, 60));
      await tester.pumpAndSettle();

      // Add Text
      await tester.tap(find.byKey(const ValueKey('nested-mini-tool-text')));
      await tester.pumpAndSettle();
      await tester.tapAt(canvasRect.topLeft + const Offset(320, 60));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('nested-mini-node-text-input')),
        'Heading',
      );
      await tester.tap(
        find.byKey(const ValueKey('nested-mini-node-text-done')),
      );
      await tester.pumpAndSettle();

      expect(find.text('3'), findsOneWidget);

      // Erase the text node
      await tester.tap(find.byKey(const ValueKey('nested-mini-tool-eraser')));
      await tester.pumpAndSettle();
      await tester.tapAt(canvasRect.topLeft + const Offset(320, 60));
      await tester.pumpAndSettle();
      expect(find.text('2'), findsOneWidget);

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      final nested = savedPayload! as NestedBoardPayload;
      expect(nested.subNodes, hasLength(2));
      expect(nested.subNodes[0].type, NodeType.stickyNote);
      expect(
        (nested.subNodes[0].payload as StickyNotePayload).text,
        'Moodboard idea',
      );
      expect(nested.subNodes[1].type, NodeType.rectangle);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'NestedBoard creation starts at 0 items and Open actions launch full route without docked panel',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final container = ProviderContainer();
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
              projectId: 'nested-open-test',
              panelController: panelController,
              services: CanvasEditorServices.embedded,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      container
          .read(activeToolProvider.notifier)
          .setTool(CanvasTool.nestedBoard);
      await tester.pump();

      final pointerSurface = tester.getRect(
        find.byKey(const ValueKey('canvas-pointer-surface')),
      );
      // Flush the 400ms double-tap deadline so the tap recognizer fires;
      // pumpAndSettle alone stops short of the pending tap timer.
      await tester.tapAt(pointerSurface.topLeft + const Offset(280, 220));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();

      final created = container.read(documentNodesProvider).single;
      expect(created.type, NodeType.nestedBoard);
      final createdPayload = created.payload as NestedBoardPayload;
      expect(createdPayload.childNodeCount, 0);
      expect(createdPayload.subNodes, isEmpty);

      // Select tool active -> click "Open ↗" in bottom-right corner of card
      container.read(activeToolProvider.notifier).setTool(CanvasTool.select);
      container.read(selectionProvider.notifier).select(created.id);
      await tester.pump();

      final bottomRightOpenTap =
          pointerSurface.topLeft +
          container
              .read(viewportProvider.notifier)
              .toScreen(
                Offset(
                  created.x + created.width - 32,
                  created.y + created.height - 16,
                ),
              );
      await tester.tapAt(bottomRightOpenTap, kind: PointerDeviceKind.mouse);
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();

      expect(find.byType(NestedBoardEditorHost), findsOneWidget);
      final dock = tester.widget<CanvasToolbarEditorDock>(
        find.byType(CanvasToolbarEditorDock),
      );
      expect(dock.entry, isNull);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('NodePainter renders NestedBoard with real sub-nodes cleanly', (
    tester,
  ) async {
    final board = CanvasNode(
      id: 'painted-board',
      type: NodeType.nestedBoard,
      x: 0,
      y: 0,
      width: 320,
      height: 220,
      payload: NestedBoardPayload(
        boardName: 'Painted Board',
        subNodes: [
          CanvasNode(
            id: 'stroke-1',
            type: NodeType.drawing,
            x: 10,
            y: 10,
            width: 80,
            height: 40,
            payload: DrawingPayload(
              points: const [Offset(0, 0), Offset(40, 20), Offset(80, 40)],
              strokeColor: const Color(0xFF3B82F6),
              strokeWidth: 4.0,
            ),
          ),
          CanvasNode(
            id: 'sticky-1',
            type: NodeType.stickyNote,
            x: 120,
            y: 20,
            width: 120,
            height: 80,
            payload: StickyNotePayload(text: 'Preview Note'),
          ),
        ],
      ),
    );

    await tester.pumpWidget(
      testApp(
        CustomPaint(
          size: const Size(320, 220),
          painter: _PreviewPainter(board),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(CustomPaint), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}

class _PreviewPainter extends CustomPainter {
  final CanvasNode node;
  const _PreviewPainter(this.node);

  @override
  void paint(Canvas canvas, Size size) {
    NodePainter.paint(canvas, node);
  }

  @override
  bool shouldRepaint(covariant _PreviewPainter oldDelegate) => true;
}
