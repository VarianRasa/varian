import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart' hide Viewport;
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/domain/models/connector_edge.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/viewport.dart';
import 'package:varian/features/canvas/domain/canvas_node_hit_geometry.dart';
import 'package:varian/features/canvas/presentation/painters/canvas_painter.dart';
import 'package:varian/features/canvas/presentation/painters/grid_painter.dart';
import 'package:varian/features/canvas/presentation/painters/node_painter.dart';
import 'package:varian/features/canvas/utils/connector_quick_create.dart';
import 'package:varian/features/canvas/utils/hit_tester.dart';

Future<ByteData> _renderSelectionOnly(CanvasNode node) async {
  final painter = CanvasPainter(
    nodes: [node],
    viewport: const Viewport(),
    selectedNodeIds: {node.id},
    renderEdges: false,
    renderNodes: false,
    renderForeground: true,
    showRotationHandle: false,
    showObjectDimensions: false,
    showQuickCreateHandles: false,
    renderTokens: CanvasRenderTokens.dark,
  );
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  painter.paint(canvas, const Size(260, 220));
  final picture = recorder.endRecording();
  final image = await picture.toImage(260, 220);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  image.dispose();
  picture.dispose();
  return bytes!;
}

int _alphaAt(ByteData rgba, int x, int y, {int width = 260}) {
  final offset = (y * width + x) * 4;
  return rgba.getUint8(offset + 3);
}

bool _hasVisiblePixelNear(
  ByteData rgba,
  int cx,
  int cy, {
  int radius = 2,
  int minAlpha = 32,
}) {
  for (var dy = -radius; dy <= radius; dy++) {
    for (var dx = -radius; dx <= radius; dx++) {
      if (_alphaAt(rgba, cx + dx, cy + dy) >= minAlpha) {
        return true;
      }
    }
  }
  return false;
}

void main() {
  group('NodePainter.buildShapeOutlinePath', () {
    test('returns contour paths for primitive and catalog shapes', () {
      final triangle = CanvasNode(
        id: 'tri',
        type: NodeType.rectangle,
        x: 0,
        y: 0,
        width: 160,
        height: 120,
        payload: ShapePayload(diagramShapeId: 'triangle'),
      );
      final triPath = NodePainter.buildShapeOutlinePath(triangle);
      expect(triPath, isNotNull);
      expect(triPath!.contains(const Offset(6, 6)), isFalse);
      expect(triPath.contains(const Offset(154, 6)), isFalse);
      expect(triPath.contains(const Offset(80, 90)), isTrue);

      final star = CanvasNode(
        id: 'star',
        type: NodeType.rectangle,
        x: 0,
        y: 0,
        width: 160,
        height: 160,
        payload: ShapePayload(diagramShapeId: 'star', starPointCount: 5),
      );
      final starPath = NodePainter.buildShapeOutlinePath(star);
      expect(starPath, isNotNull);
      expect(starPath!.contains(const Offset(6, 6)), isFalse);
      expect(starPath.contains(const Offset(80, 80)), isTrue);

      final roundedRect = CanvasNode(
        id: 'rrect',
        type: NodeType.rectangle,
        x: 0,
        y: 0,
        width: 160,
        height: 100,
        payload: ShapePayload(cornerRadius: 28),
      );
      final rrectPath = NodePainter.buildShapeOutlinePath(roundedRect);
      expect(rrectPath, isNotNull);
      expect(rrectPath!.contains(const Offset(2, 2)), isFalse);
      expect(rrectPath.contains(const Offset(80, 50)), isTrue);

      final ellipse = CanvasNode(
        id: 'ell',
        type: NodeType.ellipse,
        x: 0,
        y: 0,
        width: 160,
        height: 120,
        payload: ShapePayload(),
      );
      final ellipsePath = NodePainter.buildShapeOutlinePath(ellipse);
      expect(ellipsePath, isNotNull);
      expect(ellipsePath!.contains(const Offset(6, 6)), isFalse);
      expect(ellipsePath.contains(const Offset(80, 60)), isTrue);

      final donutArc = CanvasNode(
        id: 'donut',
        type: NodeType.ellipse,
        x: 0,
        y: 0,
        width: 160,
        height: 160,
        payload: ShapePayload(
          startAngle: 0,
          sweepAngle: 180,
          innerRadiusRatio: 0.5,
        ),
      );
      final donutPath = NodePainter.buildShapeOutlinePath(donutArc);
      expect(donutPath, isNotNull);
      expect(donutPath!.contains(const Offset(80, 80)), isFalse);
      expect(donutPath.contains(const Offset(40, 80)), isFalse);
      expect(donutPath.contains(const Offset(140, 80)), isTrue);

      final diamond = CanvasNode(
        id: 'dia',
        type: NodeType.diamond,
        x: 0,
        y: 0,
        width: 160,
        height: 120,
        payload: ShapePayload(),
      );
      final diamondPath = NodePainter.buildShapeOutlinePath(diamond);
      expect(diamondPath, isNotNull);
      expect(diamondPath!.contains(const Offset(10, 10)), isFalse);
      expect(diamondPath.contains(const Offset(80, 60)), isTrue);

      final cylinder = CanvasNode(
        id: 'cyl',
        type: NodeType.cylinder,
        x: 0,
        y: 0,
        width: 120,
        height: 140,
        payload: ShapePayload(),
      );
      final cylinderPath = NodePainter.buildShapeOutlinePath(cylinder);
      expect(cylinderPath, isNotNull);
      expect(cylinderPath!.contains(const Offset(2, 2)), isFalse);
      expect(cylinderPath.contains(const Offset(60, 70)), isTrue);

      final parallelogram = CanvasNode(
        id: 'para',
        type: NodeType.parallelogram,
        x: 0,
        y: 0,
        width: 160,
        height: 100,
        payload: ShapePayload(),
      );
      final paraPath = NodePainter.buildShapeOutlinePath(parallelogram);
      expect(paraPath, isNotNull);
      expect(paraPath!.contains(const Offset(2, 2)), isFalse);
      expect(paraPath.contains(const Offset(80, 50)), isTrue);
    });

    test(
      'normalizes polygon and star shapes edge-to-edge without extra spacing',
      () {
        for (final shapeId in const [
          'triangle',
          'invertedTriangle',
          'polygon',
          'hexagon',
          'pentagon',
          'octagon',
          'star',
          'star4',
          'star6',
        ]) {
          final node = CanvasNode(
            id: 'shape-$shapeId',
            type: NodeType.rectangle,
            x: 20,
            y: 30,
            width: 156,
            height: 130,
            payload: ShapePayload(diagramShapeId: shapeId),
          );
          final bounds = CanvasNodeHitGeometry.shapeSelectionLocalBounds(node);
          expect(bounds.left, closeTo(0, 0.5), reason: shapeId);
          expect(bounds.top, closeTo(0, 0.5), reason: shapeId);
          expect(bounds.right, closeTo(156, 0.5), reason: shapeId);
          expect(bounds.bottom, closeTo(130, 0.5), reason: shapeId);
        }
      },
    );

    test(
      'tightens selection bounds, handles, and quick-create buttons on inset stencils',
      () {
        final actor = CanvasNode(
          id: 'actor-tight',
          type: NodeType.rectangle,
          x: 100,
          y: 100,
          width: 200,
          height: 120,
          payload: ShapePayload(diagramShapeId: 'uml.actor'),
        );
        final tight = CanvasNodeHitGeometry.shapeSelectionLocalBounds(actor);
        expect(tight.left, greaterThan(10));
        expect(tight.right, lessThan(190));

        final hitTopLeft = CanvasHitTester.hitTestHandle(
          [actor],
          {'actor-tight'},
          Offset(actor.x + tight.left, actor.y + tight.top),
          1.0,
        );
        expect(hitTopLeft, ('actor-tight', ResizeHandle.topLeft));

        final quickHandles = ConnectorQuickCreateEngine.handlesForNode(
          actor,
          offset: 28,
        );
        final leftHandle = quickHandles.firstWhere(
          (h) => h.anchor == AnchorPosition.left,
        );
        expect(
          leftHandle.worldCenter.dx,
          closeTo(actor.x + tight.left - 28, 0.5),
        );
      },
    );

    test('returns null for non-shape nodes', () {
      final sticky = CanvasNode(
        id: 'sticky',
        type: NodeType.stickyNote,
        x: 0,
        y: 0,
        width: 120,
        height: 120,
        payload: StickyNotePayload(),
      );
      final frame = CanvasNode(
        id: 'frame',
        type: NodeType.frame,
        x: 0,
        y: 0,
        width: 200,
        height: 160,
        payload: FramePayload(name: 'Frame'),
      );
      expect(NodePainter.buildShapeOutlinePath(sticky), isNull);
      expect(NodePainter.buildShapeOutlinePath(frame), isNull);
    });
  });

  group('CanvasPainter shape selection outline rendering', () {
    test(
      'triangle selection outline hugs triangle edges without bounding box',
      () async {
        final triangle = CanvasNode(
          id: 'tri-sel',
          type: NodeType.rectangle,
          x: 40,
          y: 40,
          width: 160,
          height: 120,
          payload: ShapePayload(diagramShapeId: 'triangle'),
        );
        final rgba = await _renderSelectionOnly(triangle);

        // Top bounding box edges away from apex & top corners should be empty.
        expect(_hasVisiblePixelNear(rgba, 75, 40), isFalse);
        expect(_hasVisiblePixelNear(rgba, 165, 40), isFalse);

        // Full-height edge-to-edge triangle sides and bottom base should be stroked.
        expect(_hasVisiblePixelNear(rgba, 80, 100), isTrue);
        expect(_hasVisiblePixelNear(rgba, 160, 100), isTrue);
        expect(_hasVisiblePixelNear(rgba, 120, 160), isTrue);
      },
    );

    test(
      'star selection outline hugs star contour without bounding box',
      () async {
        final star = CanvasNode(
          id: 'star-sel',
          type: NodeType.rectangle,
          x: 40,
          y: 40,
          width: 160,
          height: 160,
          payload: ShapePayload(diagramShapeId: 'star', starPointCount: 5),
        );
        final rgba = await _renderSelectionOnly(star);

        // Bounding box edges away from top apex & corner handles remain empty.
        expect(_hasVisiblePixelNear(rgba, 75, 40), isFalse);
        expect(_hasVisiblePixelNear(rgba, 165, 40), isFalse);

        // Top apex of 5-point star is stroked.
        expect(_hasVisiblePixelNear(rgba, 120, 40), isTrue);
      },
    );

    test(
      'diamond selection outline hugs diagonal edges without bounding box',
      () async {
        final diamond = CanvasNode(
          id: 'dia-sel',
          type: NodeType.diamond,
          x: 40,
          y: 40,
          width: 160,
          height: 120,
          payload: ShapePayload(),
        );
        final rgba = await _renderSelectionOnly(diamond);

        // Bounding box edges away from handles/vertices remain empty.
        expect(_hasVisiblePixelNear(rgba, 65, 40), isFalse);
        expect(_hasVisiblePixelNear(rgba, 40, 65), isFalse);

        // Diamond diagonal edge midpoints are stroked.
        expect(_hasVisiblePixelNear(rgba, 80, 70), isTrue);
        expect(_hasVisiblePixelNear(rgba, 160, 70), isTrue);
        expect(_hasVisiblePixelNear(rgba, 80, 130), isTrue);
      },
    );

    test('frame keeps rectangular bounding outline', () async {
      final frame = CanvasNode(
        id: 'frame-sel',
        type: NodeType.frame,
        x: 40,
        y: 40,
        width: 160,
        height: 120,
        payload: FramePayload(name: 'Frame'),
      );
      final rgba = await _renderSelectionOnly(frame);

      expect(_hasVisiblePixelNear(rgba, 75, 40), isTrue);
      expect(_hasVisiblePixelNear(rgba, 40, 80), isTrue);
    });

    test(
      'renders hairline selection border and contrasting hollow corner handles across light and dark shadcn palettes',
      () async {
        Color rgbaColorAt(ByteData rgba, int x, int y, {int width = 260}) {
          final offset = (y * width + x) * 4;
          return Color.fromARGB(
            rgba.getUint8(offset + 3),
            rgba.getUint8(offset),
            rgba.getUint8(offset + 1),
            rgba.getUint8(offset + 2),
          );
        }

        final frame = CanvasNode(
          id: 'frame-hairline',
          type: NodeType.frame,
          x: 40,
          y: 40,
          width: 160,
          height: 120,
          payload: FramePayload(name: 'Frame'),
        );

        for (final appTokens in [
          AppTokens.forPalette(
            AppColorTheme.slate,
            brightness: Brightness.light,
          ),
          AppTokens.forPalette(
            AppColorTheme.slate,
            brightness: Brightness.dark,
          ),
          AppTokens.forPalette(
            AppColorTheme.blue,
            brightness: Brightness.light,
          ),
        ]) {
          final tokens = CanvasRenderTokens.fromAppTokens(appTokens);
          expect(tokens.handle, isNot(tokens.selection));
          expect(
            wcagContrastRatio(tokens.selection, tokens.handle),
            greaterThanOrEqualTo(3.0),
          );

          final painter = CanvasPainter(
            nodes: [frame],
            viewport: const Viewport(),
            selectedNodeIds: {frame.id},
            renderEdges: false,
            renderNodes: false,
            renderForeground: true,
            showRotationHandle: true,
            showObjectDimensions: false,
            showQuickCreateHandles: false,
            renderTokens: tokens,
          );
          final recorder = ui.PictureRecorder();
          final canvas = Canvas(recorder);
          painter.paint(canvas, const Size(260, 220));
          final picture = recorder.endRecording();
          final image = await picture.toImage(260, 220);
          final rgba = (await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          ))!;
          image.dispose();
          picture.dispose();

          // Hairline border strokes on y=39..40 without bleeding 2px outward.
          expect(_alphaAt(rgba, 90, 40), greaterThan(80));
          expect(
            _alphaAt(rgba, 90, 39) + _alphaAt(rgba, 90, 40),
            greaterThan(150),
          );
          expect(_alphaAt(rgba, 90, 38), 0);
          expect(_alphaAt(rgba, 90, 42), 0);

          // Top-left corner handle (40, 40) center has handle fill, not solid ring ink.
          final centerColor = rgbaColorAt(rgba, 40, 40);
          expect(centerColor, tokens.handle);

          // Compact handle radius stops before 5px outside the vertex.
          expect(_alphaAt(rgba, 34, 40), 0);
        }
      },
    );
  });
}
