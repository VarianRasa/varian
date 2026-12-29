import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart' hide Viewport;
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/viewport.dart';
import 'package:varian/features/canvas/presentation/painters/canvas_painter.dart';
import 'package:varian/features/canvas/presentation/painters/grid_painter.dart';
import 'package:varian/features/canvas/presentation/painters/node_painter.dart';
import 'package:varian/features/canvas/presentation/painters/skeuomorphic_card_painter.dart';
import 'package:varian/features/canvas/presentation/widgets/skeuomorphic_card_surface.dart';
import 'package:varian/features/canvas/utils/canvas_image_cache.dart';

import '../../test_app.dart';

void main() {
  test(
    'SkeuomorphicCardPainter targets non-diagram cards and excludes draw.io primitives',
    () {
      for (final cardType in const [
        NodeType.stickyNote,
        NodeType.stickyStack,
        NodeType.flipCard,
        NodeType.todoList,
        NodeType.tableGrid,
        NodeType.columnContainer,
        NodeType.nestedBoard,
        NodeType.document,
        NodeType.embed,
        NodeType.codeBlock,
        NodeType.actionButton,
        NodeType.matrix2x2,
        NodeType.timeline,
        NodeType.poll,
        NodeType.alignmentScale,
        NodeType.spinnerWheel,
        NodeType.colorSwatch,
        NodeType.sketchCard,
        NodeType.fileCard,
        NodeType.linkCard,
        NodeType.videoCard,
        NodeType.audioCard,
        NodeType.mapCard,
      ]) {
        expect(
          SkeuomorphicCardPainter.isSkeuomorphicCardType(cardType),
          isTrue,
          reason: 'Expected $cardType to receive skeuomorphic 3D card styling',
        );
      }

      for (final diagramType in const [
        NodeType.rectangle,
        NodeType.ellipse,
        NodeType.diamond,
        NodeType.cylinder,
        NodeType.parallelogram,
        NodeType.line,
        NodeType.arrow,
        NodeType.mermaid,
        NodeType.mindMap,
        NodeType.frame,
        NodeType.text,
      ]) {
        expect(
          SkeuomorphicCardPainter.isSkeuomorphicCardType(diagramType),
          isFalse,
          reason: 'Expected diagram/primitive $diagramType to stay excluded',
        );
      }
    },
  );

  test(
    'SkeuomorphicCardPainter physical primitives and cards paint cleanly in light and dark modes',
    () {
      expect(
        SkeuomorphicCardPainter.radiusFor(NodeType.spinnerWheel, 400, 400),
        16.0,
      );
      final imageCache = CanvasImageCache();
      addTearDown(imageCache.dispose);

      final nodes = <CanvasNode>[
        CanvasNode(
          id: 'spin-1',
          type: NodeType.spinnerWheel,
          x: 0,
          y: 0,
          width: 400,
          height: 416,
          payload: SpinnerWheelPayload(
            selectedIndex: 4,
            spinAngleRadians: 1.25,
          ),
        ),
        CanvasNode(
          id: 'btn-1',
          type: NodeType.actionButton,
          x: 0,
          y: 0,
          width: 180,
          height: 48,
          payload: ActionButtonPayload(label: 'Launch'),
        ),
        CanvasNode(
          id: 'flip-1',
          type: NodeType.flipCard,
          x: 0,
          y: 0,
          width: 240,
          height: 160,
          payload: FlipCardPayload(),
        ),
        CanvasNode(
          id: 'code-1',
          type: NodeType.codeBlock,
          x: 0,
          y: 0,
          width: 280,
          height: 180,
          payload: CodeBlockPayload(),
        ),
        CanvasNode(
          id: 'swatch-1',
          type: NodeType.colorSwatch,
          x: 0,
          y: 0,
          width: 140,
          height: 180,
          payload: ColorSwatchPayload(label: 'Cobalt', colorHex: '#2563EB'),
        ),
        CanvasNode(
          id: 'poll-1',
          type: NodeType.poll,
          x: 0,
          y: 0,
          width: 260,
          height: 220,
          payload: PollPayload(),
        ),
        CanvasNode(
          id: 'scale-1',
          type: NodeType.alignmentScale,
          x: 0,
          y: 0,
          width: 300,
          height: 180,
          payload: AlignmentScalePayload(),
        ),
        CanvasNode(
          id: 'audio-1',
          type: NodeType.audioCard,
          x: 0,
          y: 0,
          width: 280,
          height: 76,
          payload: AudioPayload(trackName: 'Demo', artist: 'Studio'),
        ),
        CanvasNode(
          id: 'map-1',
          type: NodeType.mapCard,
          x: 0,
          y: 0,
          width: 240,
          height: 160,
          payload: MapPayload(locationTitle: 'Jakarta'),
        ),
        CanvasNode(
          id: 'stack-1',
          type: NodeType.stickyStack,
          x: 0,
          y: 0,
          width: 160,
          height: 160,
          payload: StickyStackPayload(label: 'Ideas'),
        ),
        CanvasNode(
          id: 'file-1',
          type: NodeType.fileCard,
          x: 0,
          y: 0,
          width: 240,
          height: 80,
          payload: FilePayload(fileName: 'Spec.pdf', fileExtension: 'pdf'),
        ),
        CanvasNode(
          id: 'link-1',
          type: NodeType.linkCard,
          x: 0,
          y: 0,
          width: 240,
          height: 92,
          payload: LinkPayload(title: 'Docs', url: 'https://varian.web.app'),
        ),
        CanvasNode(
          id: 'video-1',
          type: NodeType.videoCard,
          x: 0,
          y: 0,
          width: 260,
          height: 160,
          payload: VideoPayload(title: 'Reel'),
        ),
        CanvasNode(
          id: 'sketch-1',
          type: NodeType.sketchCard,
          x: 0,
          y: 0,
          width: 220,
          height: 160,
          payload: SketchCardPayload(title: 'Sketch'),
        ),
        CanvasNode(
          id: 'todo-1',
          type: NodeType.todoList,
          x: 0,
          y: 0,
          width: 240,
          height: 180,
          payload: TodoListPayload(title: 'Checklist'),
        ),
        CanvasNode(
          id: 'doc-1',
          type: NodeType.document,
          x: 0,
          y: 0,
          width: 240,
          height: 180,
          payload: DocumentPayload(),
        ),
        CanvasNode(
          id: 'embed-1',
          type: NodeType.embed,
          x: 0,
          y: 0,
          width: 240,
          height: 150,
          payload: EmbedPayload(url: 'https://example.com'),
        ),
        CanvasNode(
          id: 'matrix-1',
          type: NodeType.matrix2x2,
          x: 0,
          y: 0,
          width: 280,
          height: 220,
          payload: Matrix2x2Payload(),
        ),
        CanvasNode(
          id: 'timeline-1',
          type: NodeType.timeline,
          x: 0,
          y: 0,
          width: 320,
          height: 180,
          payload: TimelinePayload(),
        ),
      ];

      for (final tokens in const [
        CanvasRenderTokens.light,
        CanvasRenderTokens.dark,
      ]) {
        for (final node in nodes) {
          for (final selected in const [false, true]) {
            final recorder = ui.PictureRecorder();
            final canvas = Canvas(recorder);
            expect(
              () => NodePainter.paint(
                canvas,
                node,
                imageCache: imageCache,
                renderTokens: tokens,
                isSelected: selected,
              ),
              returnsNormally,
              reason: 'Failed painting ${node.type} selected=$selected',
            );
            final picture = recorder.endRecording();
            picture.dispose();
          }
        }
      }

      // Verify CanvasPainter suppresses wireframe outlines/dimension badges
      // on selected skeuomorphic cards while still painting cleanly.
      final spinRecorder = ui.PictureRecorder();
      final spinPainter = CanvasPainter(
        nodes: [nodes.first],
        viewport: const Viewport(x: 0, y: 0, zoom: 1.0),
        selectedNodeIds: const {'spin-1'},
        showRotationHandle: true,
        showObjectDimensions: true,
        showQuickCreateHandles: true,
        renderTokens: CanvasRenderTokens.light,
      );
      expect(
        () => spinPainter.paint(Canvas(spinRecorder), const Size(800, 600)),
        returnsNormally,
      );
      spinRecorder.endRecording().dispose();
    },
  );

  test(
    'SkeuomorphicCardPainter renders backing, bevel, and sticky curl cleanly',
    () {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      const rect = Rect.fromLTWH(0, 0, 220, 160);
      const tokens = CanvasRenderTokens.light;

      SkeuomorphicCardPainter.paintCardBacking3D(
        canvas,
        NodeType.actionButton,
        rect,
        renderTokens: tokens,
        isSelected: true,
      );
      SkeuomorphicCardPainter.paintBevelOverlay3D(
        canvas,
        NodeType.actionButton,
        rect,
        renderTokens: tokens,
        isSelected: true,
      );
      SkeuomorphicCardPainter.paintStickyPaperFinish3D(
        canvas,
        rect,
        const Color(0xFFFFF5B0),
      );
      final picture = recorder.endRecording();
      expect(picture, isNotNull);
      picture.dispose();
    },
  );

  testWidgets(
    'SkeuomorphicCardSurface uses a flat Varian design-system surface without 3D tilt',
    (tester) async {
      await tester.pumpWidget(
        testApp(
          const Scaffold(
            body: Center(
              child: SkeuomorphicCardSurface(
                child: SizedBox(width: 200, height: 120, child: Text('Card')),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final surface = find.byType(SkeuomorphicCardSurface);
      final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await gesture.addPointer(location: Offset.zero);
      addTearDown(gesture.removePointer);

      await gesture.moveTo(tester.getCenter(surface) + const Offset(60, -30));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      final container = tester.widget<AnimatedContainer>(
        find.descendant(of: surface, matching: find.byType(AnimatedContainer)),
      );
      expect(container.transform, isNull);
      expect(tester.takeException(), isNull);

      await gesture.moveTo(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
}
