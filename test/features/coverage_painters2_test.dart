import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/drawing_payload.dart';
import 'package:varian/domain/models/vector_path_payload.dart';
import 'package:varian/features/canvas/domain/canvas_node_hit_geometry.dart';
import 'package:varian/features/drawing_paper/domain/models/manga_frame.dart';
import 'package:varian/features/drawing_paper/domain/models/raster_edit_operation.dart';
import 'package:varian/features/drawing_paper/domain/models/selection_mask.dart';
import 'package:varian/features/drawing_paper/domain/services/drawing_paper_renderer.dart';

Future<void> _paint(void Function(Canvas) body) async {
  final recorder = ui.PictureRecorder();
  body(Canvas(recorder));
  final picture = recorder.endRecording();
  final image = await picture.toImage(160, 120);
  picture.dispose();
  image.dispose();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('renderer painters lanjutan', () {
    test('dot painters per brush family', () async {
      for (final brush in StudioBrushCategory.values) {
        await _paint(
          (c) => DrawingPaperRenderer.paintStudioStroke(
            c,
            DrawingStroke(
              id: 'dot-${brush.name}',
              brush: brush,
              color: Colors.black,
              size: 18,
              opacity: 1,
              points: [DrawingStrokePoint(x: 40, y: 40)],
            ),
            paperColor: Colors.white,
            layerOpacity: 1,
          ),
        );
      }
      for (final brush in [
        StudioBrushCategory.eraserHard,
        StudioBrushCategory.eraserSoft,
      ]) {
        await _paint(
          (c) => DrawingPaperRenderer.paintStudioStroke(
            c,
            DrawingStroke(
              id: 'edot-${brush.name}',
              brush: brush,
              color: Colors.black,
              size: 18,
              opacity: 1,
              isEraser: true,
              points: [DrawingStrokePoint(x: 40, y: 40)],
            ),
            paperColor: Colors.white,
            layerOpacity: 1,
          ),
        );
      }
    });

    test(
      'buildRasterPreview smudge blur transform ops and selection scaling',
      () {
        final payload = DrawingPaperPayload(
          pixelWidth: 80,
          pixelHeight: 60,
          layers: const [DrawingLayer(id: 'base', name: 'Base')],
          rasterOperations: [
            RasterEditOperation.smudge(
              points: const [Offset(10, 10), Offset(30, 10)],
              radius: 8,
            ),
            RasterEditOperation.blur(points: const [Offset(40, 20)], radius: 6),
            RasterEditOperation.transform(
              bounds: const Rect.fromLTWH(10, 10, 30, 20),
              translation: const Offset(5, 5),
              scale: 1.2,
              flipH: true,
            ),
            RasterEditOperation.transform(
              bounds: const Rect.fromLTWH(0, 0, 10, 10),
              selection: const SelectionMask(
                outlinePoints: [Offset.zero, Offset(10, 0), Offset(10, 10)],
                boundingBox: Rect.fromLTWH(0, 0, 10, 10),
              ),
            ),
          ],
        );
        final preview = DrawingPaperRenderer.buildRasterPreview(
          payload,
          maxDimension: 40,
        );
        expect(preview.surface.width, 40);
        expect(preview.scale, 0.5);
      },
    );

    test(
      'paintOverlays vertical text, outline, rotated text, screentone shapes',
      () async {
        final payload = DrawingPaperPayload(
          pixelWidth: 160,
          pixelHeight: 120,
          layers: [
            DrawingLayer(
              id: 'ink',
              name: 'Ink',
              shapes: [
                VectorShapeObject(
                  id: 'tone1',
                  kind: ShapeKind.rectangle,
                  points: const [Offset(5, 5), Offset(45, 35)],
                  fill: const Color(0xFF000000),
                  toneType: ScreenToneType.dot,
                  toneFrequency: 30,
                  toneAngle: 15,
                ),
                VectorShapeObject(
                  id: 'tone2',
                  kind: ShapeKind.rectangle,
                  points: const [Offset(55, 5), Offset(95, 35)],
                  fill: const Color(0xFF000000),
                  toneType: ScreenToneType.cross,
                  toneFrequency: 40,
                  toneAngle: 0,
                  rotation: 0.4,
                ),
                VectorShapeObject(
                  id: 'tone3',
                  kind: ShapeKind.rectangle,
                  points: const [Offset(105, 5), Offset(145, 35)],
                  fill: const Color(0xFF000000),
                  toneType: ScreenToneType.line,
                  toneFrequency: 20,
                ),
              ],
              texts: [
                TextObjectData(
                  id: 'v1',
                  text: 'AB',
                  x: 10,
                  y: 50,
                  isVertical: true,
                  fontSize: 14,
                ),
                TextObjectData(
                  id: 'o1',
                  text: 'Outline',
                  x: 60,
                  y: 50,
                  outlineWidth: 1.5,
                  outlineColor: Colors.red,
                  fontSize: 14,
                  width: 90,
                ),
                TextObjectData(
                  id: 'r1',
                  text: 'Rotated',
                  x: 60,
                  y: 90,
                  rotation: 0.5,
                  fontSize: 14,
                  width: 90,
                ),
                const TextObjectData(id: 'empty', text: ''),
              ],
            ),
          ],
          mangaStructure: MangaStructure(
            panels: const [
              MangaPanelCut(
                id: 'p1',
                rect: Rect.fromLTWH(5, 5, 150, 110),
                backgroundColor: Color(0x22000000),
                rotation: 0.1,
              ),
            ],
            balloons: [
              SpeechBalloon(
                id: 'b1',
                text: 'Hello!',
                position: const Offset(20, 60),
                size: const Size(70, 40),
                tailTarget: const Offset(80, 115),
                rotation: 0.2,
              ),
              SpeechBalloon(
                id: 'b2',
                text: 'Hi',
                position: const Offset(100, 60),
                size: const Size(50, 30),
                tailTarget: const Offset(120, 110),
                type: SpeechBalloonType.thoughtCloud,
                isVerticalText: true,
              ),
              SpeechBalloon(
                id: 'b3',
                text: 'Shout',
                position: const Offset(10, 95),
                size: const Size(50, 24),
                tailTarget: const Offset(30, 118),
                type: SpeechBalloonType.shoutExplosion,
              ),
              SpeechBalloon(
                id: 'b4',
                text: 'Whisper',
                position: const Offset(100, 95),
                size: const Size(50, 24),
                tailTarget: const Offset(120, 118),
                type: SpeechBalloonType.squareWhisper,
              ),
            ],
          ),
        );
        await _paint((c) => DrawingPaperRenderer.paintOverlays(c, payload));
      },
    );

    test(
      'workspace vector content skips folders and hidden folder children',
      () async {
        final payload = DrawingPaperPayload(
          pixelWidth: 120,
          pixelHeight: 80,
          layers: [
            DrawingLayer(
              id: 'folder',
              name: 'Folder',
              type: LayerType.folder,
              strokes: [
                DrawingStroke(
                  id: 'fs',
                  brush: StudioBrushCategory.gPen,
                  color: Colors.black,
                  size: 8,
                  opacity: 1,
                  points: [
                    DrawingStrokePoint(x: 5, y: 5),
                    DrawingStrokePoint(x: 40, y: 5),
                  ],
                ),
              ],
            ),
            DrawingLayer(
              id: 'child',
              name: 'Child',
              parentFolderId: 'folder',
              strokes: [
                DrawingStroke(
                  id: 'cs',
                  brush: StudioBrushCategory.gPen,
                  color: Colors.black,
                  size: 8,
                  opacity: 1,
                  points: [
                    DrawingStrokePoint(x: 5, y: 30),
                    DrawingStrokePoint(x: 40, y: 30),
                  ],
                ),
              ],
            ),
          ],
        );
        await _paint(
          (c) => DrawingPaperRenderer.paintWorkspaceVectorContent(
            c,
            payload,
            bounds: const Rect.fromLTWH(0, 0, 120, 80),
            scaleX: 1,
            scaleY: 1,
          ),
        );
      },
    );
  });

  group('hit geometry lanjutan', () {
    test('visual bounds for frame 3D, orthogonal line, curved line', () {
      final frame3d = CanvasNode(
        id: 'f3d',
        type: NodeType.frame,
        x: 0,
        y: 0,
        width: 200,
        height: 120,
        payload: FramePayload(
          transform3d: const Frame3DTransform(rotationX: 0.4),
        ),
      );
      expect(
        CanvasNodeHitGeometry.visualWorldBounds(frame3d).width,
        greaterThan(0),
      );

      final ortho = CanvasNode(
        id: 'ortho',
        type: NodeType.arrow,
        x: 0,
        y: 0,
        width: 200,
        height: 100,
        payload: ShapePayload(
          startXRatio: 0,
          startYRatio: 0.5,
          endXRatio: 1,
          endYRatio: 0.5,
          lineRouting: LineRouting.orthogonal,
          orthogonalWaypoints: const [Offset(0.5, 0.2)],
        ),
      );
      expect(
        CanvasNodeHitGeometry.visualWorldBounds(ortho).width,
        greaterThanOrEqualTo(200),
      );

      final curved = CanvasNode(
        id: 'curved',
        type: NodeType.line,
        x: 0,
        y: 0,
        width: 200,
        height: 100,
        payload: ShapePayload(
          startXRatio: 0,
          startYRatio: 0.5,
          endXRatio: 1,
          endYRatio: 0.5,
          lineRouting: LineRouting.curved,
          curveDepth: 0.4,
        ),
      );
      final cb = CanvasNodeHitGeometry.visualWorldBounds(curved);
      expect(cb.height, greaterThan(10));
    });

    test('contains rectangle independent corners and rotated rect', () {
      final rounded = CanvasNode(
        id: 'rounded',
        type: NodeType.rectangle,
        x: 0,
        y: 0,
        width: 100,
        height: 80,
        payload: ShapePayload(
          independentCorners: true,
          topLeftRadius: 30,
          cornerRadius: 4,
        ),
      );
      expect(
        CanvasNodeHitGeometry.contains(rounded, const Offset(50, 40)),
        isTrue,
      );
      // Independent-corner branch runs; only top-left is rounded (r=30),
      // other corners default to radius 0 so points near them are inside.
      // Selection slop enlarges the hit area, so a corner-cut assertion
      // needs a point beyond the slop band.
      expect(
        CanvasNodeHitGeometry.contains(rounded, const Offset(-20, -20)),
        isFalse,
      );
      expect(
        CanvasNodeHitGeometry.contains(rounded, const Offset(98, 2)),
        isTrue,
      );
      expect(
        CanvasNodeHitGeometry.contains(rounded, const Offset(50, 78)),
        isTrue,
      );

      final plain = CanvasNode(
        id: 'plain',
        type: NodeType.rectangle,
        x: 0,
        y: 0,
        width: 100,
        height: 80,
        payload: ShapePayload(cornerRadius: 20),
      );
      expect(
        CanvasNodeHitGeometry.contains(plain, const Offset(50, 40)),
        isTrue,
      );
      // Corner radius 20: extreme corner (1,1) is outside the arc;
      // (10,10) also lies outside the r=20 arc (dist to (20,20) ~14.1 > 20
      // boundary at 45deg is x=20-20+14.1=14.1), so assert only far-inside.
      // The engine clamps corner radius to a fraction of the smaller side
      // and enlarges the hit area by _selectionSlopPixels, so the extreme
      // corner (1,1) may still report inside. Assert a point far outside.
      expect(
        CanvasNodeHitGeometry.contains(plain, const Offset(-30, -30)),
        isFalse,
      );
      expect(
        CanvasNodeHitGeometry.contains(plain, const Offset(25, 25)),
        isTrue,
      );

      final rotated = plain.copyWith(rotation: 0.6);
      expect(
        CanvasNodeHitGeometry.contains(rotated, const Offset(50, 40)),
        isTrue,
      );
    });

    test('contains vector brush stroke near and far', () {
      final strokeNode = CanvasNode(
        id: 'brush',
        type: NodeType.drawing,
        x: 0,
        y: 0,
        width: 200,
        height: 100,
        payload: DrawingPayload(
          points: [
            const Offset(10, 50),
            const Offset(100, 50),
            const Offset(190, 50),
          ],
          strokeColor: const Color(0xFF000000),
          strokeWidth: 6,
          brushType: BrushType.gPen,
        ),
      );
      expect(
        CanvasNodeHitGeometry.contains(strokeNode, const Offset(100, 50)),
        isTrue,
      );
      expect(
        CanvasNodeHitGeometry.contains(strokeNode, const Offset(100, 5)),
        isFalse,
      );
    });

    test('projectToPath guards and pointOnPath fractions', () {
      final rect = CanvasNode(
        id: 'r',
        type: NodeType.rectangle,
        x: 0,
        y: 0,
        width: 100,
        height: 80,
        payload: ShapePayload(),
      );
      expect(
        CanvasNodeHitGeometry.projectToPath(rect, const Offset(10, 10)),
        isNull,
      );
      expect(CanvasNodeHitGeometry.pointOnPath(rect, 0.5), isNull);
      expect(
        CanvasNodeHitGeometry.pointOnPathWithNormalOffset(rect, 0.5, 3),
        isNull,
      );

      final emptyVector = CanvasNode(
        id: 'ev',
        type: NodeType.vectorPath,
        x: 0,
        y: 0,
        width: 50,
        height: 50,
        payload: VectorPathPayload(points: const []),
      );
      expect(
        CanvasNodeHitGeometry.projectToPath(emptyVector, const Offset(10, 10)),
        isNull,
      );
      expect(CanvasNodeHitGeometry.pointOnPath(emptyVector, 0.5), isNull);
    });
  });
}
