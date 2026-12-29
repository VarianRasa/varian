import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_services.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_surface.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_tool_cursor.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/selection_provider.dart';
import 'package:varian/features/canvas/state/tool_provider.dart';
import 'package:varian/features/canvas/state/viewport_provider.dart';
import 'package:varian/features/canvas/utils/hit_tester.dart';
import 'package:varian/features/drawing_paper/state/drawing_paper_provider.dart';

import '../../test_app.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('CanvasCursorResolver.resolveCanvas', () {
    test(
      'maps Vector Pen, Hand, Text, Zoom, and creation tools accurately',
      () {
        final penSpec = CanvasCursorResolver.resolveCanvas(
          activeTool: CanvasTool.pen,
        );
        expect(penSpec.systemCursor, SystemMouseCursors.none);
        expect(penSpec.customKind, CanvasCustomCursorKind.vectorPen);

        final penCloseSpec = CanvasCursorResolver.resolveCanvas(
          activeTool: CanvasTool.pen,
          isPenClosingPath: true,
        );
        expect(penCloseSpec.systemCursor, SystemMouseCursors.none);
        expect(penCloseSpec.customKind, CanvasCustomCursorKind.vectorPenClose);

        expect(
          CanvasCursorResolver.resolveCanvas(
            activeTool: CanvasTool.hand,
          ).systemCursor,
          SystemMouseCursors.grab,
        );
        expect(
          CanvasCursorResolver.resolveCanvas(
            activeTool: CanvasTool.hand,
            isHandPanning: true,
          ).systemCursor,
          SystemMouseCursors.grabbing,
        );
        expect(
          CanvasCursorResolver.resolveCanvas(
            activeTool: CanvasTool.select,
            isMousePanning: true,
          ).systemCursor,
          SystemMouseCursors.grabbing,
        );

        expect(
          CanvasCursorResolver.resolveCanvas(
            activeTool: CanvasTool.text,
          ).systemCursor,
          SystemMouseCursors.text,
        );
        expect(
          CanvasCursorResolver.resolveCanvas(
            activeTool: CanvasTool.zoom,
          ).systemCursor,
          SystemMouseCursors.zoomIn,
        );
        expect(
          CanvasCursorResolver.resolveCanvas(
            activeTool: CanvasTool.zoom,
            isAltPressed: true,
          ).systemCursor,
          SystemMouseCursors.zoomOut,
        );

        for (final tool in const [
          CanvasTool.frame,
          CanvasTool.rectangle,
          CanvasTool.ellipse,
          CanvasTool.line,
          CanvasTool.arrow,
          CanvasTool.connector,
          CanvasTool.component,
          CanvasTool.stickyNote,
        ]) {
          final spec = CanvasCursorResolver.resolveCanvas(activeTool: tool);
          expect(spec.systemCursor, SystemMouseCursors.precise);
          expect(spec.usesCustomOverlay, isFalse);
        }

        expect(
          CanvasCursorResolver.resolveCanvas(
            activeTool: CanvasTool.colorSwatch,
          ).customKind,
          CanvasCustomCursorKind.eyedropper,
        );
        expect(
          CanvasCursorResolver.resolveCanvas(
            activeTool: CanvasTool.laser,
          ).customKind,
          CanvasCustomCursorKind.laser,
        );
        expect(
          CanvasCursorResolver.resolveCanvas(
            activeTool: CanvasTool.comment,
          ).customKind,
          CanvasCustomCursorKind.comment,
        );
        expect(
          CanvasCursorResolver.resolveCanvas(
            activeTool: CanvasTool.annotate,
          ).customKind,
          CanvasCustomCursorKind.annotate,
        );
      },
    );

    test('maps resize, rotation, node move, Alt-copy, and marquee states', () {
      expect(
        CanvasCursorResolver.resolveCanvas(
          activeTool: CanvasTool.select,
          activeResizeHandle: ResizeHandle.topCenter,
        ).systemCursor,
        SystemMouseCursors.resizeUpDown,
      );
      expect(
        CanvasCursorResolver.resolveCanvas(
          activeTool: CanvasTool.select,
          activeResizeHandle: ResizeHandle.topCenter,
          activeResizeRotation: math.pi / 2,
        ).systemCursor,
        SystemMouseCursors.resizeLeftRight,
      );

      final rotateHover = CanvasCursorResolver.resolveCanvas(
        activeTool: CanvasTool.select,
        hoverHandle: ResizeHandle.rotation,
        hoverHandleRotation: 0.4,
      );
      expect(rotateHover.systemCursor, SystemMouseCursors.none);
      expect(rotateHover.customKind, CanvasCustomCursorKind.rotate);
      expect(rotateHover.rotationRadians, closeTo(0.4, 0.001));

      expect(
        CanvasCursorResolver.resolveCanvas(
          activeTool: CanvasTool.select,
          isDraggingNodes: true,
        ).systemCursor,
        SystemMouseCursors.move,
      );
      expect(
        CanvasCursorResolver.resolveCanvas(
          activeTool: CanvasTool.select,
          isDraggingNodes: true,
          isAltPressed: true,
        ).systemCursor,
        SystemMouseCursors.copy,
      );
      expect(
        CanvasCursorResolver.resolveCanvas(
          activeTool: CanvasTool.select,
          isMarqueeSelecting: true,
        ).systemCursor,
        SystemMouseCursors.precise,
      );
      expect(
        CanvasCursorResolver.resolveCanvas(
          activeTool: CanvasTool.select,
        ).systemCursor,
        MouseCursor.defer,
      );
    });
  });

  group('CanvasCursorResolver.resolveDrawingStudio', () {
    test('maps Hand, Text, Eyedropper, Selection, Transform, and Brush', () {
      expect(
        CanvasCursorResolver.resolveDrawingStudio(
          activeTool: StudioTool.hand,
          transformMode: StudioTransformMode.free,
          usesCustomBrushCursor: false,
        ),
        SystemMouseCursors.grab,
      );
      expect(
        CanvasCursorResolver.resolveDrawingStudio(
          activeTool: StudioTool.hand,
          transformMode: StudioTransformMode.free,
          usesCustomBrushCursor: false,
          isPanning: true,
        ),
        SystemMouseCursors.grabbing,
      );
      expect(
        CanvasCursorResolver.resolveDrawingStudio(
          activeTool: StudioTool.text,
          transformMode: StudioTransformMode.free,
          usesCustomBrushCursor: false,
        ),
        SystemMouseCursors.text,
      );
      expect(
        CanvasCursorResolver.resolveDrawingStudio(
          activeTool: StudioTool.eyedropper,
          transformMode: StudioTransformMode.free,
          usesCustomBrushCursor: false,
        ),
        SystemMouseCursors.precise,
      );
      expect(
        CanvasCursorResolver.resolveDrawingStudio(
          activeTool: StudioTool.transform,
          transformMode: StudioTransformMode.scale,
          usesCustomBrushCursor: false,
        ),
        SystemMouseCursors.resizeUpLeftDownRight,
      );
      expect(
        CanvasCursorResolver.resolveDrawingStudio(
          activeTool: StudioTool.brush,
          transformMode: StudioTransformMode.free,
          usesCustomBrushCursor: true,
        ),
        SystemMouseCursors.none,
      );
    });
  });

  group('CanvasToolCursorPainter', () {
    test('paints every custom cursor kind cleanly', () {
      final position = ValueNotifier<Offset?>(const Offset(40, 40));
      addTearDown(position.dispose);

      for (final kind in CanvasCustomCursorKind.values) {
        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder);
        final painter = CanvasToolCursorPainter(
          positionListenable: position,
          kind: kind,
          rotationRadians: 0.35,
          inkColor: Colors.black,
          haloColor: Colors.white,
          accentColor: Colors.blue,
          dangerColor: Colors.red,
        );
        painter.paint(canvas, const Size(200, 200));
        final picture = recorder.endRecording();
        picture.dispose();
      }
    });
  });

  testWidgets(
    'CanvasEditorSurface switches OS and custom vector cursors dynamically per tool',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: testApp(
            const CanvasEditorSurface(
              projectId: 'adaptive-cursor-surface-test',
              services: CanvasEditorServices.embedded,
            ),
          ),
        ),
      );
      await tester.pump();

      MouseRegion currentRegion() => tester.widget<MouseRegion>(
        find.byKey(const ValueKey('canvas-mouse-region')),
      );

      // Vector Pen -> hidden OS cursor + custom vector pen nib overlay.
      container.read(activeToolProvider.notifier).setTool(CanvasTool.pen);
      await tester.pump();
      expect(currentRegion().cursor, SystemMouseCursors.none);
      expect(
        find.byKey(const ValueKey('canvas-custom-cursor-vectorPen')),
        findsOneWidget,
      );

      // Hand -> grab cursor, no custom overlay.
      container.read(activeToolProvider.notifier).setTool(CanvasTool.hand);
      await tester.pump();
      expect(currentRegion().cursor, SystemMouseCursors.grab);
      expect(
        find.byKey(const ValueKey('canvas-custom-cursor-vectorPen')),
        findsNothing,
      );

      // Text -> text I-beam cursor.
      container.read(activeToolProvider.notifier).setTool(CanvasTool.text);
      await tester.pump();
      expect(currentRegion().cursor, SystemMouseCursors.text);

      // Zoom -> zoomIn cursor.
      container.read(activeToolProvider.notifier).setTool(CanvasTool.zoom);
      await tester.pump();
      expect(currentRegion().cursor, SystemMouseCursors.zoomIn);

      // Rectangle & Frame -> precision crosshair cursor.
      container.read(activeToolProvider.notifier).setTool(CanvasTool.rectangle);
      await tester.pump();
      expect(currentRegion().cursor, SystemMouseCursors.precise);

      container.read(activeToolProvider.notifier).setTool(CanvasTool.frame);
      await tester.pump();
      expect(currentRegion().cursor, SystemMouseCursors.precise);

      // Hovering a selected node's rotation handle shows custom rotate cursor.
      final rect = CanvasNode(
        id: 'rotate_cursor_node',
        type: NodeType.rectangle,
        x: 200,
        y: 200,
        width: 200,
        height: 140,
        payload: ShapePayload(),
      );
      container.read(documentNodesProvider.notifier).addNode(rect);
      container.read(selectionProvider.notifier).select(rect.id);
      container.read(activeToolProvider.notifier).setTool(CanvasTool.select);
      await tester.pump();

      final surfaceTopLeft = tester.getTopLeft(
        find.byKey(const ValueKey('canvas-pointer-surface')),
      );
      final viewportNotifier = container.read(viewportProvider.notifier);
      Offset toGlobal(Offset world) =>
          surfaceTopLeft + viewportNotifier.toScreen(world);

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      // Rotation handle sits centered 28px above the top edge (x: 300, y: 172).
      await mouse.addPointer(location: toGlobal(const Offset(300, 172)));
      await mouse.moveTo(toGlobal(const Offset(300, 172)));
      await tester.pump();

      expect(currentRegion().cursor, SystemMouseCursors.none);
      expect(
        find.byKey(const ValueKey('canvas-custom-cursor-rotate')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
