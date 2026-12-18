import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/connector_edge.dart';
import 'package:varian/domain/models/document.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/viewport.dart' as canvas_model;
import 'package:varian/features/canvas/domain/canvas_precision.dart';
import 'package:varian/features/canvas/presentation/painters/grid_painter.dart';
import 'package:varian/features/export/domain/canvas_export_options.dart';
import 'package:varian/features/export/export_service.dart';

void main() {
  test('size and position templates resolve exact world regions', () {
    const contentBounds = Rect.fromLTWH(100, 200, 400, 300);
    const viewportBounds = Rect.fromLTWH(-50, -50, 1280, 720);

    final a4Landscape = CanvasExportGeometry.resolveRegion(
      sizeTemplate: ExportSizeTemplate.a4Landscape,
      positionTemplate: ExportPositionTemplate.centerOnContent,
      targetBounds: contentBounds,
      viewportBounds: viewportBounds,
      currentRegion: contentBounds,
    );
    expect(a4Landscape.size, const Size(1123, 794));
    expect(a4Landscape.center, contentBounds.center);

    final originAligned = CanvasExportGeometry.resolveRegion(
      sizeTemplate: ExportSizeTemplate.square1080,
      positionTemplate: ExportPositionTemplate.canvasOrigin,
      targetBounds: contentBounds,
      viewportBounds: viewportBounds,
      currentRegion: a4Landscape,
    );
    expect(originAligned, const Rect.fromLTWH(0, 0, 1080, 1080));

    final viewportRect = CanvasExportGeometry.resolveRegion(
      sizeTemplate: ExportSizeTemplate.currentViewport,
      positionTemplate: ExportPositionTemplate.currentViewportCenter,
      targetBounds: contentBounds,
      viewportBounds: viewportBounds,
      currentRegion: originAligned,
    );
    expect(viewportRect, viewportBounds);
  });

  test(
    'filterDocumentToRegion keeps only nodes intersecting custom bounds',
    () {
      final insideNode = CanvasNode(
        id: 'inside',
        type: NodeType.rectangle,
        x: 120,
        y: 120,
        width: 100,
        height: 80,
        payload: ShapePayload(label: 'Inside'),
      );
      final outsideNode = CanvasNode(
        id: 'outside',
        type: NodeType.rectangle,
        x: 900,
        y: 900,
        width: 100,
        height: 80,
        payload: ShapePayload(label: 'Outside'),
      );
      final doc = CanvasDocument(
        projectId: 'p1',
        canvasId: 'c1',
        updatedAt: DateTime(2026),
        nodes: [insideNode, outsideNode],
        edges: const <CanvasEdge>[],
        viewport: const canvas_model.Viewport(),
      );

      final cropped = CanvasExportGeometry.filterDocumentToRegion(
        doc,
        const Rect.fromLTWH(0, 0, 400, 300),
      );
      expect(cropped.nodes.map((n) => n.id), ['inside']);
    },
  );

  test(
    'SVG and JSON exports honor custom region and active grid/guides/rulers',
    () {
      final doc = CanvasDocument(
        projectId: 'p1',
        canvasId: 'c1',
        updatedAt: DateTime(2026),
        nodes: [
          CanvasNode(
            id: 'n1',
            type: NodeType.rectangle,
            x: 40,
            y: 40,
            width: 120,
            height: 80,
            payload: ShapePayload(label: 'Hero'),
          ),
        ],
        edges: const [],
      );
      const precision = CanvasPrecisionState(
        gridVisible: true,
        gridPreset: CanvasGridPreset.lines,
        gridSpacing: 24,
        rulersVisible: true,
        guidesVisible: true,
        guides: [
          CanvasGuide(id: 'g1', axis: CanvasGuideAxis.vertical, position: 100),
        ],
      );
      const options = CanvasExportOptions(
        target: ExportTarget.currentCanvas,
        sizeTemplate: ExportSizeTemplate.custom,
        positionTemplate: ExportPositionTemplate.custom,
        region: Rect.fromLTWH(-20, -10, 640, 480),
        scale: 2.0,
        includeBackground: true,
        includeGrid: true,
        includeGuides: true,
        includeRulers: true,
      );

      final svg = ExportService.exportVectorSvg(
        doc,
        options: options,
        precision: precision,
        renderTokens: CanvasRenderTokens.light,
      );
      expect(svg, contains('width="1280"'));
      expect(svg, contains('height="960"'));
      expect(svg, contains('viewBox="-20.0 -10.0 640.0 480.0"'));
      expect(svg, contains('<g id="canvas-grid"'));
      expect(svg, contains('<g id="canvas-guides"'));
      expect(svg, contains('<g id="canvas-rulers"'));

      final transparentSvg = ExportService.exportVectorSvg(
        doc,
        options: options.copyWith(includeBackground: false),
        precision: precision,
        renderTokens: CanvasRenderTokens.light,
      );
      expect(transparentSvg, isNot(contains('fill="#f5f5f5"')));

      final jsonText = ExportService.exportNativeJson(
        doc,
        options: options,
        precision: precision,
      );
      expect(jsonText, contains('"exportMetadata"'));
      expect(jsonText, contains('"gridPreset": "lines"'));
    },
  );
}
