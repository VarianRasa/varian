import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/drawing_payload.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/painters/node_painter.dart';
import 'package:varian/features/canvas/utils/brush_eraser_engine.dart';
import 'package:varian/features/canvas/utils/brush_path_smoother.dart';
import 'package:varian/features/drawing_paper/domain/models/brush_engine_config.dart';

void main() {
  group('BrushPathSmoother tests', () {
    test('buildSmoothPath handles empty, single, and multiple points', () {
      final emptyPath = BrushPathSmoother.buildSmoothPath([]);
      expect(emptyPath.getBounds(), Rect.zero);

      final singlePath = BrushPathSmoother.buildSmoothPath([
        const Offset(10, 10),
      ]);
      expect(singlePath.getBounds().isEmpty, false);

      final pts = [
        const Offset(0, 0),
        const Offset(10, 20),
        const Offset(20, 10),
        const Offset(30, 30),
      ];
      final smoothPath = BrushPathSmoother.buildSmoothPath(pts);
      final bounds = smoothPath.getBounds();
      expect(bounds.left, 0.0);
      expect(bounds.right, 30.0);
    });

    test('buildLinearPath creates straight segments', () {
      final pts = [const Offset(0, 0), const Offset(50, 50)];
      final linearPath = BrushPathSmoother.buildLinearPath(pts);
      expect(linearPath.getBounds(), const Rect.fromLTRB(0, 0, 50, 50));
    });

    test(
      'simplifyPoints collapses 1px mouse staircases while keeping corners',
      () {
        final staircase = [
          const Offset(0, 0),
          const Offset(1, 0),
          const Offset(1, 1),
          const Offset(2, 1),
          const Offset(2, 2),
          const Offset(3, 2),
          const Offset(40, 40),
          const Offset(40, 90),
        ];
        final simplified = BrushPathSmoother.simplifyPoints(
          staircase,
          tolerance: BrushPathSmoother.defaultToleranceForStroke(3.0),
        );
        expect(simplified.first, const Offset(0, 0));
        expect(simplified.last, const Offset(40, 90));
        expect(simplified, contains(const Offset(40, 40)));
        expect(simplified.length, lessThan(staircase.length));
      },
    );

    test('DrawingPayload JSON round-trips all BrushType presets', () {
      for (final brushType in BrushType.values) {
        final original = DrawingPayload(
          points: const [Offset(0, 0), Offset(24, 18)],
          brushType: brushType,
          strokeColor: Colors.teal,
          strokeWidth: 5.0,
        );
        final restored = DrawingPayload.fromJson(original.toJson());
        expect(restored.brushType, brushType);
        expect(brushType.displayLabel, isNotEmpty);
      }
    });

    test('DrawingPayload preserves unified engine and stylus samples', () {
      final preset = BrushStudioConfig.presetsForEngine(
        BrushEngineKind.capycanvas,
      ).first;
      final original = DrawingPayload(
        points: const [Offset(0, 0), Offset(24, 18)],
        inputPoints: const [
          CanvasBrushPoint(
            position: Offset(0, 0),
            pressure: 0.22,
            tilt: 0.31,
            azimuth: 1.2,
            speed: 0.08,
            tiltX: 12,
            tiltY: -8,
            timestamp: 17,
          ),
          CanvasBrushPoint(
            position: Offset(24, 18),
            pressure: 0.91,
            tilt: 0.52,
            azimuth: 1.7,
            speed: 0.14,
            tiltX: 18,
            tiltY: -13,
            timestamp: 33,
          ),
        ],
        engineConfigJson: preset.toJson(),
      );

      final restored = DrawingPayload.fromJson(original.toJson());

      expect(restored.engineConfigJson?['id'], preset.id);
      expect(restored.inputPoints, hasLength(2));
      expect(restored.inputPoints.first.position, const Offset(0, 0));
      expect(restored.inputPoints.first.pressure, 0.22);
      expect(restored.inputPoints.first.tilt, 0.31);
      expect(restored.inputPoints.first.azimuth, 1.2);
      expect(restored.inputPoints.last.pressure, 0.91);
      expect(restored.inputPoints.last.tiltX, 18);
      expect(restored.inputPoints.last.tiltY, -13);
      expect(restored.inputPoints.last.timestamp, 33);
    });

    test('all brush presets paint cleanly across normal and extreme zoom', () {
      for (final brushType in BrushType.values) {
        final node = CanvasNode(
          id: 'brush-${brushType.name}',
          type: NodeType.drawing,
          x: 0,
          y: 0,
          width: 120,
          height: 80,
          opacity: 0.9,
          payload: DrawingPayload(
            points: const [
              Offset(0, 0),
              Offset(30, 15),
              Offset(60, 55),
              Offset(120, 80),
            ],
            brushType: brushType,
            strokeColor: Colors.orange,
            strokeWidth: 4.0,
            cutouts: const [
              EraserCutout(position: Offset(45, 35), radius: 6.0),
            ],
          ),
        );
        for (final zoom in [1.0, 1.95, 2.72, 8.0, 256.0]) {
          final recorder = PictureRecorder();
          final canvas = Canvas(recorder);
          canvas.clipRect(const Rect.fromLTWH(0, 0, 1280, 900));
          canvas.scale(zoom, zoom);
          NodePainter.paint(canvas, node);
          final picture = recorder.endRecording();
          picture.dispose();
        }
      }
    });

    test('all unified Canvas brush engines render stored pressure strokes', () {
      const engines = [
        BrushEngineKind.libmypaint,
        BrushEngineKind.hokusai,
        BrushEngineKind.saier,
        BrushEngineKind.capycanvas,
        BrushEngineKind.p5brush,
      ];
      for (final engine in engines) {
        final preset = BrushStudioConfig.presetsForEngine(engine).first;
        final node = CanvasNode(
          id: 'canvas-engine-${engine.name}',
          type: NodeType.drawing,
          x: 0,
          y: 0,
          width: 100,
          height: 60,
          payload: DrawingPayload(
            points: const [Offset(4, 32), Offset(50, 8), Offset(96, 34)],
            inputPoints: const [
              CanvasBrushPoint(
                position: Offset(4, 32),
                pressure: 0.25,
                tilt: 0.2,
                azimuth: 0.3,
              ),
              CanvasBrushPoint(
                position: Offset(50, 8),
                pressure: 0.72,
                tilt: 0.42,
                azimuth: 0.9,
                speed: 0.12,
              ),
              CanvasBrushPoint(
                position: Offset(96, 34),
                pressure: 0.95,
                tilt: 0.61,
                azimuth: 1.4,
                speed: 0.08,
              ),
            ],
            engineConfigJson: preset.toJson(),
            strokeColor: Colors.deepOrange,
            strokeWidth: 8,
          ),
        );
        final recorder = PictureRecorder();
        final canvas = Canvas(recorder)
          ..clipRect(const Rect.fromLTWH(0, 0, 120, 80));

        NodePainter.paint(canvas, node);

        final picture = recorder.endRecording();
        picture.dispose();
      }
    });
  });

  group('BrushEraserEngine tests', () {
    test('intersectsDrawingNode detects intersection with line segments', () {
      final drawingNode = CanvasNode(
        id: 'stroke_1',
        type: NodeType.drawing,
        x: 100,
        y: 100,
        width: 100,
        height: 100,
        payload: DrawingPayload(
          points: [
            const Offset(0, 0),
            const Offset(50, 50),
            const Offset(100, 100),
          ],
          strokeWidth: 4.0,
        ),
      );

      // Hit directly near middle of stroke (World Pos: 150, 150)
      final hit = BrushEraserEngine.intersectsDrawingNode(
        drawingNode,
        const Offset(150, 150),
        8.0,
      );
      expect(hit, isTrue);

      // Far away point should not hit
      final miss = BrushEraserEngine.intersectsDrawingNode(
        drawingNode,
        const Offset(400, 400),
        8.0,
      );
      expect(miss, isFalse);
    });

    test('applyCutout adds precise circular cutout masks', () {
      final drawingNode = CanvasNode(
        id: 'stroke_cut',
        type: NodeType.drawing,
        x: 0,
        y: 0,
        width: 100,
        height: 10,
        payload: DrawingPayload(
          points: [
            const Offset(0, 0),
            const Offset(50, 0),
            const Offset(100, 0),
          ],
          strokeWidth: 2.0,
        ),
      );

      final result = BrushEraserEngine.applyCutout(
        drawingNode,
        const Offset(50, 0),
        4.0,
      );

      expect(result, isNotNull);
      final payload = result!.payload as DrawingPayload;
      expect(payload.cutouts.length, 1);
      expect(payload.cutouts.first.position, const Offset(50, 0));
      expect(payload.cutouts.first.radius, 4.0);
    });

    test(
      'single-point brush dots paint cleanly across all presets and zooms',
      () {
        for (final brushType in BrushType.values) {
          final dotNode = CanvasNode(
            id: 'dot-${brushType.name}',
            type: NodeType.drawing,
            x: 20,
            y: 20,
            width: 12,
            height: 12,
            payload: DrawingPayload(
              points: const [Offset(6, 6)],
              brushType: brushType,
              strokeColor: Colors.red,
              strokeWidth: 10.0,
              isSmoothed: false,
              cutouts: const [
                EraserCutout(position: Offset(2, 2), radius: 2.0),
              ],
            ),
          );
          for (final zoom in [0.5, 1.0, 4.0]) {
            final recorder = PictureRecorder();
            final canvas = Canvas(recorder);
            canvas.clipRect(const Rect.fromLTWH(0, 0, 400, 400));
            canvas.scale(zoom, zoom);
            NodePainter.paint(canvas, dotNode);
            final picture = recorder.endRecording();
            picture.dispose();
          }
        }
      },
    );

    test('intersectsSegment catches fast drags crossing a thin stroke', () {
      final stroke = CanvasNode(
        id: 'thin-vertical',
        type: NodeType.drawing,
        x: 100,
        y: 0,
        width: 4,
        height: 100,
        payload: DrawingPayload(
          points: const [Offset(0, 0), Offset(0, 100)],
          strokeWidth: 2.0,
        ),
      );

      // Fast horizontal swipe from x=20 to x=180 crosses x=100 at y=50,
      // even though both endpoints are 80px away from the stroke.
      expect(
        BrushEraserEngine.intersectsSegment(
          stroke,
          const Offset(20, 50),
          const Offset(180, 50),
          5.0,
        ),
        isTrue,
      );

      // Swipe below the stroke misses.
      expect(
        BrushEraserEngine.intersectsSegment(
          stroke,
          const Offset(20, 150),
          const Offset(180, 150),
          5.0,
        ),
        isFalse,
      );
    });

    test('applyCutoutSegment interpolates continuous cutouts without gaps', () {
      final stroke = CanvasNode(
        id: 'long-horizontal',
        type: NodeType.drawing,
        x: 0,
        y: 0,
        width: 200,
        height: 10,
        payload: DrawingPayload(
          points: const [Offset(0, 0), Offset(200, 0)],
          strokeWidth: 4.0,
        ),
      );

      final updated = BrushEraserEngine.applyCutoutSegment(
        stroke,
        const Offset(20, 0),
        const Offset(80, 0),
        6.0,
      );

      expect(updated, isNotNull);
      final cutouts = (updated!.payload as DrawingPayload).cutouts;
      expect(cutouts.length, greaterThan(10));
      expect(BrushEraserEngine.isFullyErased(updated), isFalse);
    });

    test(
      'applyCutoutSegment returns null when stroke or dot is fully erased',
      () {
        final shortStroke = CanvasNode(
          id: 'short-stroke',
          type: NodeType.drawing,
          x: 0,
          y: 0,
          width: 30,
          height: 4,
          payload: DrawingPayload(
            points: const [Offset(0, 0), Offset(30, 0)],
            strokeWidth: 4.0,
          ),
        );

        final fullyErased = BrushEraserEngine.applyCutoutSegment(
          shortStroke,
          const Offset(-5, 0),
          const Offset(35, 0),
          8.0,
        );
        expect(fullyErased, isNull);

        final singleDot = CanvasNode(
          id: 'single-dot',
          type: NodeType.drawing,
          x: 10,
          y: 10,
          width: 8,
          height: 8,
          payload: DrawingPayload(
            points: const [Offset(4, 4)],
            strokeWidth: 6.0,
          ),
        );
        final erasedDot = BrushEraserEngine.applyCutoutSegment(
          singleDot,
          const Offset(14, 14),
          const Offset(14, 14),
          10.0,
        );
        expect(erasedDot, isNull);
      },
    );
  });
}
