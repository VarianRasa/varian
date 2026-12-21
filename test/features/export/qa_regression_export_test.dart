import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/connector_edge.dart';
import 'package:varian/domain/models/document.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/export/export_presets.dart';
import 'package:varian/features/export/export_service.dart';

void main() {
  CanvasNode labeledShape(
    String id,
    NodeType type,
    String label, {
    double x = 0,
    double y = 0,
    Color fill = const Color(0xFFFFFFFF),
    Color labelColor = const Color(0xFF0F172A),
  }) => CanvasNode(
    id: id,
    type: type,
    x: x,
    y: y,
    width: 160,
    height: 80,
    payload: ShapePayload(
      label: label,
      fill: fill,
      stroke: const Color(0xFF334155),
      labelColor: labelColor,
    ),
  );

  group('Export QA regressions', () {
    test(
      'SVG export preserves labels on rectangle, ellipse, diamond, and cylinder',
      () {
        final doc = CanvasDocument(
          projectId: 'p1',
          nodes: [
            labeledShape('r1', NodeType.rectangle, 'Uji bentuk'),
            labeledShape('e1', NodeType.ellipse, 'Oval label', x: 200),
            labeledShape('d1', NodeType.diamond, 'Decision?', x: 400),
            labeledShape('c1', NodeType.cylinder, 'Database', x: 600),
          ],
          updatedAt: DateTime(2026),
        );

        final svg = ExportService.exportVectorSvg(doc);
        expect(svg, contains('Uji bentuk'));
        expect(svg, contains('Oval label'));
        expect(svg, contains('Decision?'));
        expect(svg, contains('Database'));
      },
    );

    test('Selection SVG export preserves rectangle label', () async {
      final rect = labeledShape('r1', NodeType.rectangle, 'Uji bentuk');
      final doc = CanvasDocument(
        projectId: 'p1',
        nodes: [rect],
        updatedAt: DateTime(2026),
      );

      final result = await ExportPresetRegistry.svg.export(doc);
      expect(result, isNotNull);
      expect(result!.text, contains('<rect'));
      expect(result.text, contains('Uji bentuk'));
    });

    test(
      'Markdown export includes shape labels for canvas and selection',
      () async {
        final rect = labeledShape('r1', NodeType.rectangle, 'Uji bentuk');
        final doc = CanvasDocument(
          projectId: 'p1',
          nodes: [rect],
          updatedAt: DateTime(2026),
        );

        final md = ExportService.exportMarkdown(doc);
        expect(md, contains('Uji bentuk'));
        expect(md.trim(), isNotEmpty);

        final result = await ExportPresetRegistry.markdown.export(doc);
        expect(result, isNotNull);
        expect(result!.data, isNotEmpty);
        expect(result.text, contains('Uji bentuk'));
      },
    );

    test(
      'Mermaid export synthesizes valid flowchart when no MermaidPayload exists',
      () async {
        final a = labeledShape('r1', NodeType.rectangle, 'Uji bentuk');
        final b = labeledShape('d1', NodeType.diamond, 'Lanjut?', x: 240);
        final doc = CanvasDocument(
          projectId: 'p1',
          nodes: [a, b],
          edges: [
            CanvasEdge(
              id: 'e1',
              sourceNodeId: a.id,
              targetNodeId: b.id,
              label: 'ok',
            ),
          ],
          updatedAt: DateTime(2026),
        );

        final result = await ExportPresetRegistry.mermaid.export(doc);
        expect(result, isNotNull);
        expect(result!.data, isNotEmpty);
        expect(result.text, contains('flowchart TD'));
        expect(result.text, contains('Uji bentuk'));
        expect(result.text, contains('Lanjut?'));
        expect(result.text, contains('-->|"ok"|'));
      },
    );

    test(
      'Mermaid export on single selected rectangle produces non-empty output',
      () async {
        final rect = labeledShape('r1', NodeType.rectangle, 'Uji bentuk');
        final doc = CanvasDocument(
          projectId: 'p1',
          nodes: [rect],
          updatedAt: DateTime(2026),
        );

        final result = await ExportPresetRegistry.mermaid.export(doc);
        expect(result, isNotNull);
        expect(result!.data, isNotEmpty);
        expect(result.text, contains('flowchart TD'));
        expect(result.text, contains('Uji bentuk'));
      },
    );
  });
}
