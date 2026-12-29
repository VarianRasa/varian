import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/viewport.dart' as canvas_vp;
import 'package:varian/features/canvas/presentation/painters/canvas_painter.dart';
import 'package:varian/features/canvas/utils/hit_tester.dart';
import 'package:varian/features/canvas/utils/snap_engine.dart';

void main() {
  group('Figma Frame Smart Snap Guides & X Markers', () {
    test(
      'item aligned inside Frame emits simultaneous Left, Center, and Right guides with bounded spans and X markers',
      () {
        final frame = CanvasNode(
          id: 'frame-1',
          type: NodeType.frame,
          x: 100,
          y: 100,
          width: 400,
          height: 300,
          payload: FramePayload(name: 'Frame 1'),
        );
        // Full-width top-half rectangle slightly offset by 2px (within snap threshold)
        const draggedRect = Rect.fromLTWH(102, 101.5, 400, 150);

        final result = SnapEngine.calculateSnap(
          targetRect: draggedRect,
          otherNodes: [frame],
        );

        expect(result.dx, closeTo(-2.0, 0.01));
        expect(result.dy, closeTo(-1.5, 0.01));

        final verticalGuides = result.guides
            .where((g) => g.isVertical)
            .toList();
        final horizontalGuides = result.guides
            .where((g) => !g.isVertical)
            .toList();

        // Simultaneously aligns to Left (100), Center (300), and Right (500)!
        final vPositions = verticalGuides.map((g) => g.position).toList()
          ..sort();
        expect(vPositions.length, 3);
        expect(vPositions[0], closeTo(100.0, 0.1));
        expect(vPositions[1], closeTo(300.0, 0.1));
        expect(vPositions[2], closeTo(500.0, 0.1));

        // Each vertical guide spans the frame height (100..400) and carries X markers
        for (final g in verticalGuides) {
          expect(g.start, closeTo(100.0, 0.1));
          expect(g.end, closeTo(400.0, 0.1));
          expect(g.markers.length, greaterThanOrEqualTo(3));
        }

        // Top edge (100) and Bottom-to-Center (250) align horizontally too
        expect(
          horizontalGuides.any((g) => (g.position - 100.0).abs() < 0.1),
          isTrue,
        );
        expect(
          horizontalGuides.any((g) => (g.position - 250.0).abs() < 0.1),
          isTrue,
        );
      },
    );

    test(
      'calculateResizeSnap snaps moving right/bottom edges to parent Frame edges & center',
      () {
        final frame = CanvasNode(
          id: 'frame-1',
          type: NodeType.frame,
          x: 0,
          y: 0,
          width: 400,
          height: 300,
          payload: FramePayload(name: 'Frame 1'),
        );

        // Resizing bottom-right corner near Frame right (398) and Frame vertical center (152)
        final res = SnapEngine.calculateResizeSnap(
          rect: const Rect.fromLTWH(0, 0, 398, 152),
          handle: ResizeHandle.bottomRight,
          otherNodes: [frame],
        );

        expect(res.rect.right, closeTo(400.0, 0.01));
        expect(res.rect.bottom, closeTo(150.0, 0.01));
        expect(res.guides.where((g) => g.isVertical).length, 3);
        expect(
          res.guides.any(
            (g) => !g.isVertical && (g.position - 150.0).abs() < 0.1,
          ),
          isTrue,
        );
      },
    );

    test('CanvasPainter paints bounded snap guides and X markers cleanly', () {
      final frame = CanvasNode(
        id: 'frame-1',
        type: NodeType.frame,
        x: 100,
        y: 100,
        width: 400,
        height: 300,
        payload: FramePayload(name: 'Frame 1'),
      );
      final snap = SnapEngine.calculateSnap(
        targetRect: const Rect.fromLTWH(100, 100, 400, 150),
        otherNodes: [frame],
      );

      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      final painter = CanvasPainter(
        viewport: const canvas_vp.Viewport(x: 0, y: 0, zoom: 1.0),
        nodes: [frame],
        edges: const [],
        selectedNodeIds: const {},
        snapGuides: snap.guides,
      );
      painter.paint(canvas, const Size(800, 600));
      final picture = recorder.endRecording();
      expect(picture, isNotNull);
    });
  });
}
