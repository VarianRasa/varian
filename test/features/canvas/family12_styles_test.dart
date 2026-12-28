import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/component_payload.dart';
import 'package:varian/domain/models/document_asset_dependencies.dart';
import 'package:varian/domain/models/drawing_payload.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/vector_path_payload.dart';
import 'package:varian/features/canvas/presentation/painters/node_painter.dart';

void main() {
  group('Family 1 & 2 Specialist Styles (Task 2)', () {
    test(
      'ShapePayload image fill strips runtime localPath/url and preserves durable artifact refs',
      () {
        final payload = ShapePayload(
          fillType: FillType.image,
          fillGradientAngle: 45,
          fillGradientMidColor: const Color(0xFF10B981),
          fillImageAssetId: 'asset-shape-img-1',
          fillImageArtifactReference: 'varian-image://a1b2c3d4e5f6',
          fillImageStoragePath: 'projects/p1/assets/shape.png',
          fillImageLocalPath: '/tmp/secret-local.png',
          fillImageUrl: 'https://example.com/transient.png',
          fillImageFit: 'contain',
          fillImageOpacity: 0.75,
          strokeAlign: FrameStrokePosition.inside,
          strokeCap: StrokeCap.square,
          strokeJoin: StrokeJoin.bevel,
          customDashPattern: const [8.0, 4.0],
          shadowSpread: 6.0,
          cornerSmoothing: 0.6,
          labelFontWeight: 700,
          labelLineHeight: 1.5,
          labelLetterSpacing: 1.2,
        );

        final json = payload.toJson();
        expect(json.containsKey('fillImageLocalPath'), isFalse);
        expect(json.containsKey('fillImageUrl'), isFalse);

        final decoded = ShapePayload.fromJson(json);
        expect(decoded.fillType, FillType.image);
        expect(decoded.fillGradientAngle, 45);
        expect(decoded.fillGradientMidColor, const Color(0xFF10B981));
        expect(decoded.fillImageAssetId, 'asset-shape-img-1');
        expect(
          decoded.fillImageArtifactReference,
          'varian-image://a1b2c3d4e5f6',
        );
        expect(decoded.fillImageStoragePath, 'projects/p1/assets/shape.png');
        expect(decoded.fillImageLocalPath, isNull);
        expect(decoded.fillImageUrl, isNull);
        expect(decoded.fillImageFit, 'contain');
        expect(decoded.fillImageOpacity, 0.75);
        expect(decoded.strokeAlign, FrameStrokePosition.inside);
        expect(decoded.strokeCap, StrokeCap.square);
        expect(decoded.strokeJoin, StrokeJoin.bevel);
        expect(decoded.customDashPattern, const [8.0, 4.0]);
        expect(decoded.shadowSpread, 6.0);
        expect(decoded.cornerSmoothing, 0.6);
        expect(decoded.labelFontWeight, 700);
        expect(decoded.labelLineHeight, 1.5);
        expect(decoded.labelLetterSpacing, 1.2);
      },
    );

    test(
      'collectDocumentAssetDependencies includes Shape, FrameFill, and VectorPath image fills',
      () {
        final nodes = <CanvasNode>[
          CanvasNode(
            id: 'shape-1',
            type: NodeType.rectangle,
            x: 0,
            y: 0,
            width: 120,
            height: 80,
            payload: ShapePayload(
              fillType: FillType.image,
              fillImageAssetId: 'img-shape',
              fillImageArtifactReference: 'varian-image://shape.png',
            ),
          ),
          CanvasNode(
            id: 'frame-1',
            type: NodeType.frame,
            x: 150,
            y: 0,
            width: 240,
            height: 160,
            payload: FramePayload(
              fills: const [
                FrameFill(
                  color: Color(0xFF111827),
                  imageAssetId: 'img-frame',
                  imageArtifactReference: 'varian-image://frame.png',
                ),
              ],
            ),
          ),
          CanvasNode(
            id: 'vec-1',
            type: NodeType.vectorPath,
            x: 420,
            y: 0,
            width: 100,
            height: 100,
            payload: VectorPathPayload(
              gradientType: FillType.image,
              fillImageAssetId: 'img-vec',
              fillImageArtifactReference: 'varian-image://vec.png',
            ),
          ),
        ];

        final closure = collectDocumentAssetDependencies(nodes);
        final ids = closure.dependencies.map((d) => d.assetId).toSet();
        expect(ids, containsAll(['img-shape', 'img-frame', 'img-vec']));
      },
    );

    test('NodePainter paints upgraded Family 1 & 2 nodes without errors', () {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      final nodes = <CanvasNode>[
        CanvasNode(
          id: 'rect-rich',
          type: NodeType.rectangle,
          x: 0,
          y: 0,
          width: 160,
          height: 100,
          payload: ShapePayload(
            fillType: FillType.linearGradient,
            fillGradientEnd: const Color(0xFF9333EA),
            fillGradientMidColor: const Color(0xFFEC4899),
            fillGradientAngle: 60,
            hasShadow: true,
            shadowSpread: 4,
            strokeAlign: FrameStrokePosition.outside,
            customDashPattern: const [6, 4],
            label: 'Rich Rect',
            labelFontWeight: 700,
          ),
        ),
        CanvasNode(
          id: 'draw-glow',
          type: NodeType.drawing,
          x: 200,
          y: 0,
          width: 120,
          height: 80,
          payload: DrawingPayload(
            points: const [Offset(10, 10), Offset(60, 40), Offset(110, 20)],
            hasGlow: true,
            glowBlur: 12,
            glowColor: const Color(0xFF22D3EE),
          ),
        ),
        CanvasNode(
          id: 'comp-rich',
          type: NodeType.component,
          x: 340,
          y: 0,
          width: 160,
          height: 120,
          payload: ComponentPayload(
            masterComponentId: 'comp-rich',
            componentName: 'Card',
            backgroundGradientEnd: const Color(0xFF312E81),
            hasShadow: true,
          ),
        ),
      ];
      for (final node in nodes) {
        NodePainter.paint(canvas, node);
      }
      recorder.endRecording().dispose();
    });
  });
}
