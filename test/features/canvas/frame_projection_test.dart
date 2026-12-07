import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart' hide Viewport;
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/viewport.dart' as canvas_model;
import 'package:varian/features/canvas/domain/canvas_node_hit_geometry.dart';
import 'package:varian/features/canvas/domain/frame_projection.dart';
import 'package:varian/features/canvas/presentation/painters/canvas_painter.dart';
import 'package:varian/features/canvas/domain/canvas_selection.dart';

void main() {
  group('FrameProjection', () {
    final frame = CanvasNode(
      id: 'frame-projection',
      type: NodeType.frame,
      x: 100,
      y: 80,
      width: 120,
      height: 80,
      rotation: 0,
      payload: FramePayload(
        transform3d: const Frame3DTransform(),
        cornerRadius: 0,
      ),
    );

    test('identity projection matches the untransformed Frame bounds', () {
      final polygon = FrameProjection.projectPolygon(
        frame,
        const [],
        const Frame3DTransform(),
      );

      expect(polygon, const [
        Offset(100, 80),
        Offset(220, 80),
        Offset(220, 160),
        Offset(100, 160),
      ]);
      expect(FrameProjection.bounds(polygon), frame.bounds);
      expect(FrameProjection.projectNodePolygon(frame, const []), polygon);
    });

    test('projected point round-trips through the inverse transform', () {
      final transform = Frame3DTransform(
        rotationX: 0.25,
        rotationY: -0.3,
        perspective: 0.001,
      );
      const local = Offset(35, 24);
      final world = FrameProjection.projectPoint(
        local,
        frame,
        const [],
        transform,
      );

      expect(world, isNotNull);
      final restored = FrameProjection.unprojectPoint(
        world!,
        frame,
        const [],
        transform,
      );
      expect(restored, isNotNull);
      expect(restored!.dx, closeTo(local.dx, 1e-8));
      expect(restored.dy, closeTo(local.dy, 1e-8));
    });

    test('perspective projects around the fixed frame center pivot', () {
      final transformed = Frame3DTransform(rotationY: 0.6, perspective: 0.001);
      final polygon = FrameProjection.projectPolygon(
        frame,
        const [],
        transformed,
      );
      final bounds = FrameProjection.bounds(polygon);

      expect(bounds.center.dx.isFinite, isTrue);
      expect(bounds.center.dx, closeTo(frame.bounds.center.dx, 2));
      expect(polygon[0].dx, greaterThan(frame.x));
      expect(polygon[1].dx, lessThan(frame.x + frame.width));
    });

    test(
      'nested ancestors compose transforms without reapplying translation',
      () {
        final ancestor = CanvasNode(
          id: 'outer',
          type: NodeType.frame,
          x: -200,
          y: 40,
          width: 400,
          height: 300,
          rotation: 0.2,
          payload: FramePayload(
            transform3d: const Frame3DTransform(
              rotationX: 0.2,
              perspective: 0.0005,
            ),
          ),
        );
        final polygon = FrameProjection.projectPolygon(frame, [
          ancestor,
        ], const Frame3DTransform(rotationY: -0.15, perspective: 0.001));

        expect(polygon, hasLength(4));
        expect(
          polygon.every((point) => point.dx.isFinite && point.dy.isFinite),
          isTrue,
        );
        expect(FrameProjection.bounds(polygon).isEmpty, isFalse);
      },
    );

    test('near-plane crossing clips to finite projected polygon', () {
      final polygon = FrameProjection.projectPolygon(
        frame,
        const [],
        const Frame3DTransform(rotationY: 1.2, perspective: 0.01),
      );

      expect(polygon.length, greaterThanOrEqualTo(3));
      expect(
        polygon.every((point) => point.dx.isFinite && point.dy.isFinite),
        isTrue,
      );
      expect(FrameProjection.bounds(polygon).isFinite, isTrue);
    });

    test('near-plane singular inverse returns no hit', () {
      expect(
        FrameProjection.unprojectPoint(
          const Offset(100000000, -100000000),
          frame,
          const [],
          const Frame3DTransform(perspective: 0.01),
        ),
        isNull,
      );
    });

    test(
      'hit geometry rejects points inside projection AABB but outside polygon',
      () {
        final transformed = frame.copyWith(
          payload: FramePayload(
            transform3d: const Frame3DTransform(
              rotationY: 0.7,
              perspective: 0.003,
            ),
            cornerRadius: 0,
          ),
        );
        final polygon = FrameProjection.projectPolygon(
          transformed,
          const [],
          (transformed.payload as FramePayload).transform3d!,
        );
        final bounds = FrameProjection.bounds(polygon);
        Offset? outsidePoint;
        for (var row = 0; row <= 20 && outsidePoint == null; row++) {
          for (var column = 0; column <= 20; column++) {
            final candidate = Offset(
              bounds.left + bounds.width * column / 20,
              bounds.top + bounds.height * row / 20,
            );
            if (!FrameProjection.containsPoint(polygon, candidate)) {
              outsidePoint = candidate;
              break;
            }
          }
        }
        expect(outsidePoint, isNotNull);
        expect(bounds.contains(outsidePoint!), isTrue);
        expect(
          CanvasNodeHitGeometry.contains(transformed, outsidePoint),
          isFalse,
        );
      },
    );

    test('selection clipping uses the projected frame polygon', () {
      final transformed = frame.copyWith(
        payload: FramePayload(
          clipContent: true,
          transform3d: const Frame3DTransform(
            rotationY: 0.65,
            perspective: 0.002,
          ),
          cornerRadius: 0,
        ),
      );
      final child = CanvasNode(
        id: 'child',
        type: NodeType.rectangle,
        x: 130,
        y: 110,
        width: 15,
        height: 15,
        parentId: transformed.id,
        payload: ShapePayload(),
      );
      final nodes = {transformed.id: transformed, child.id: child};
      final polygon = FrameProjection.projectPolygon(
        transformed,
        const [],
        (transformed.payload as FramePayload).transform3d!,
      );
      final outsidePoint = Offset(
        FrameProjection.bounds(polygon).right,
        FrameProjection.bounds(polygon).top,
      );

      expect(
        CanvasSelectionMath.isVisibleThroughClippingFrames(
          child,
          nodes,
          outsidePoint,
          parentIds: {child.id: transformed.id},
        ),
        isFalse,
      );
    });

    test('CanvasPainter visibly applies the Frame 3D transform', () async {
      final transformed = frame.copyWith(
        payload: FramePayload(
          fills: const [FrameFill(color: Color(0xFFFF0000))],
          strokes: const [],
          transform3d: const Frame3DTransform(rotationY: 0.65),
        ),
      );
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      CanvasPainter(
        nodes: [transformed],
        viewport: const canvas_model.Viewport(x: 0, y: 0, zoom: 1),
        selectedNodeIds: const {},
        renderEdges: false,
        renderForeground: false,
      ).paint(canvas, const Size(320, 240));
      final picture = recorder.endRecording();
      final image = await picture.toImage(320, 240);
      picture.dispose();
      try {
        final bytes = await image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        );
        expect(bytes, isNotNull);
        var identityEdgeAlpha = 0;
        var projectedEdgeAlpha = 0;
        for (var y = 80; y < 160; y++) {
          for (var x = 100; x < 220; x++) {
            final alpha = bytes!.getUint8((y * 320 + x) * 4 + 3);
            if (alpha > 0) {
              if (identityEdgeAlpha == 0) identityEdgeAlpha = x;
              projectedEdgeAlpha = math.max(projectedEdgeAlpha, x);
            }
          }
        }
        expect(identityEdgeAlpha, greaterThan(100));
        expect(projectedEdgeAlpha, lessThan(220));
      } finally {
        image.dispose();
      }
    });

    test(
      'projection returns exact identity when 3D and Z rotation are zero',
      () {
        expect(
          FrameProjection.projectPoint(
            const Offset(20, 30),
            frame,
            const [],
            const Frame3DTransform(),
          ),
          const Offset(120, 110),
        );

        final rotated = frame.copyWith(rotation: math.pi / 2);
        final rotatedPoint = FrameProjection.projectPoint(
          const Offset(20, 30),
          rotated,
          const [],
          const Frame3DTransform(),
        );
        expect(rotatedPoint, isNotNull);
        expect(rotatedPoint!.dx, closeTo(170, 1e-8));
        expect(rotatedPoint.dy, closeTo(80, 1e-8));
      },
    );
  });
}
