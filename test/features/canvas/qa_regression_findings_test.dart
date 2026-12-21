import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/data/local/durable/durable_project_store.dart';
import 'package:varian/domain/models/connector_edge.dart';
import 'package:varian/domain/models/document.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/viewport.dart' as canvas_model;
import 'package:varian/features/canvas/domain/canvas_navigation.dart';
import 'package:varian/features/canvas/domain/dev_framework_codegen.dart';
import 'package:varian/features/canvas/domain/nodes/node_morpher.dart';
import 'package:varian/features/canvas/presentation/painters/canvas_painter.dart';
import 'package:varian/features/canvas/presentation/painters/grid_painter.dart';
import 'package:varian/features/canvas/presentation/widgets/bulk_sticky_dialog.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_surface.dart';
import 'package:varian/features/canvas/presentation/widgets/component_editor_modal.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/workspace_studio_provider.dart';
import 'package:varian/features/charts/presentation/chart_node_widget.dart';
import 'package:varian/features/mermaid/domain/mermaid_svg_sanitizer.dart';
import 'package:varian/domain/models/component_payload.dart';
import 'package:xml/xml.dart';

double _contrastRatio(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  group('Mermaid SVG normalization for Flutter', () {
    test(
      'flattens nested tspans, resolves em units, and materializes arrowheads',
      () {
        const raw = '''
<svg xmlns="http://www.w3.org/2000/svg" width="200" height="200" viewBox="0 0 200 200">
  <g>
    <marker id="arrowEnd" viewBox="0 0 10 10" refX="5" refY="5" markerUnits="userSpaceOnUse" markerWidth="8" markerHeight="8" orient="auto">
      <path d="M 0 0 L 10 5 L 0 10 z" />
    </marker>
    <path d="M 50 60 L 50 120" stroke="#333333" stroke-width="1" fill="none" marker-end="url(#arrowEnd)" />
    <g class="node" transform="translate(50, 30)">
      <g class="label" transform="translate(-17, -12)">
        <text y="-10.1" font-size="16px">
          <tspan class="text-outer-tspan" x="0" y="-0.1em" dy="1.1em">
            <tspan class="text-inner-tspan">Start</tspan>
          </tspan>
        </text>
      </g>
    </g>
  </g>
</svg>''';

        final normalized = MermaidSvgSanitizer.prepareForFlutterSvgWidget(raw);
        expect(normalized, isNot(contains('<tspan')));
        expect(normalized, isNot(contains('em"')));
        expect(normalized, isNot(contains('marker-end')));
        expect(normalized, contains('materialized-marker'));
        expect(normalized, contains('Start'));

        final doc = XmlDocument.parse(normalized);
        final textEl = doc.descendants.whereType<XmlElement>().singleWhere(
          (e) => e.name.local == 'text',
        );
        expect(double.parse(textEl.getAttribute('x')!), 0.0);
        // -0.1 * 16 + 1.1 * 16 = 16.0
        expect(double.parse(textEl.getAttribute('y')!), closeTo(16.0, 0.01));

        // Idempotent on second call (preview calls prepareForFlutterSvgWidget again).
        expect(
          MermaidSvgSanitizer.prepareForFlutterSvgWidget(normalized),
          equals(normalized),
        );
      },
    );

    test(
      'normalizes real probe_flowchart.svg fixture cleanly with arrowheads',
      () {
        final fixture = File(
          'test/features/mermaid/fixtures/probe_flowchart.svg',
        ).readAsStringSync();
        final normalized = MermaidSvgSanitizer.prepareForFlutterSvgWidget(
          fixture,
        );

        expect(normalized, isNot(contains('<tspan')));
        expect(normalized, isNot(contains('dominant-baseline="central"')));
        expect(normalized, isNot(contains('marker-end=')));
        expect(normalized, contains('materialized-marker'));
        expect(normalized, contains('Start'));
        expect(normalized, contains('End'));
      },
    );
  });

  group('Pages isolation & persistence', () {
    test('nodesForPage scopes null-pageId nodes to defaultPageId only', () {
      final nodes = [
        CanvasNode(
          id: 'legacy-p1',
          type: NodeType.mathNode,
          x: 0,
          y: 0,
          width: 100,
          height: 100,
          pageId: null,
          payload: ShapePayload(label: 'Legacy'),
        ),
        CanvasNode(
          id: 'p2-rect',
          type: NodeType.rectangle,
          x: 0,
          y: 0,
          width: 100,
          height: 100,
          pageId: 'page-2',
          payload: ShapePayload(label: 'On P2'),
        ),
      ];

      final p1 = CanvasNavigationMath.nodesForPage(
        nodes,
        'page-1',
        defaultPageId: 'page-1',
      );
      final p2 = CanvasNavigationMath.nodesForPage(
        nodes,
        'page-2',
        defaultPageId: 'page-1',
      );

      expect(p1.map((n) => n.id), ['legacy-p1']);
      expect(p2.map((n) => n.id), ['p2-rect']);
    });

    test(
      'saveCanvasDocument does not overwrite CanvasNavigationState in viewport slot',
      () async {
        final store = DurableProjectStore(
          database: ProjectDurableDatabase(NativeDatabase.memory()),
        );
        addTearDown(store.close);
        const projectId = 'guest-proj';
        final nav = const CanvasNavigationState(
          pages: [
            CanvasPage(id: 'page-1', name: 'Page 1', order: 0),
            CanvasPage(id: 'page-2', name: 'Page 2', order: 1),
          ],
          activePageId: 'page-2',
        );
        await store.writeViewport(
          projectId: projectId,
          viewportJson: jsonEncode(nav.toJson()),
        );

        final doc = CanvasDocument(
          projectId: projectId,
          nodes: [
            CanvasNode(
              id: 'n1',
              type: NodeType.rectangle,
              x: 10,
              y: 20,
              width: 100,
              height: 60,
              pageId: 'page-2',
              payload: ShapePayload(label: 'Saved'),
            ),
          ],
          updatedAt: DateTime(2026),
        );
        await store.saveCanvasDocument(doc);

        final rawViewport = await store.readViewport(projectId);
        expect(rawViewport, isNotNull);
        final decoded = jsonDecode(rawViewport!) as Map<String, dynamic>;
        expect(decoded.containsKey('pages'), isTrue);
        final restoredNav = CanvasNavigationState.fromJson(decoded);
        expect(restoredNav.pages.map((p) => p.id), ['page-1', 'page-2']);
        expect(restoredNav.activePageId, 'page-2');
      },
    );
  });

  group('Block Variant round-trip preservation', () {
    test(
      'Code -> Swatch -> Code restores original code, language, and title',
      () {
        const originalCode = 'void main() {\n  print("hello");\n}';
        final codeNode = CanvasNode(
          id: 'b1',
          type: NodeType.codeBlock,
          x: 0,
          y: 0,
          width: 300,
          height: 200,
          payload: CodeBlockPayload(
            title: 'Main Entry',
            language: 'dart',
            code: originalCode,
            showLineNumbers: false,
          ),
        );

        final asSwatch = NodeMorpher.morph(codeNode, NodeType.colorSwatch);
        expect(asSwatch.type, NodeType.colorSwatch);
        // JSON round-trip to verify durable persistence of snapshots.
        final reloaded = CanvasNode.fromJson(asSwatch.toJson());
        final backToCode = NodeMorpher.morph(reloaded, NodeType.codeBlock);
        expect(backToCode.type, NodeType.codeBlock);
        final restored = backToCode.payload as CodeBlockPayload;
        expect(restored.code, originalCode);
        expect(restored.title, 'Main Entry');
        expect(restored.language, 'dart');
        expect(restored.showLineNumbers, isFalse);
      },
    );

    test('Swatch -> Code -> Swatch restores original color and hex', () {
      final swatchNode = CanvasNode(
        id: 's1',
        type: NodeType.colorSwatch,
        x: 0,
        y: 0,
        width: 160,
        height: 120,
        payload: ColorSwatchPayload(
          label: 'Brand Coral',
          color: const Color(0xFFEF4444),
          colorHex: '#EF4444',
        ),
      );
      final asCode = NodeMorpher.morph(swatchNode, NodeType.codeBlock);
      final backToSwatch = NodeMorpher.morph(asCode, NodeType.colorSwatch);
      final restored = backToSwatch.payload as ColorSwatchPayload;
      expect(restored.label, 'Brand Coral');
      expect(restored.color, const Color(0xFFEF4444));
      expect(restored.colorHex, '#EF4444');
    });
  });

  group('Dev Studio Auth Form Card regressions', () {
    test(
      'addNode with adoptContainedNodes: false does not adopt existing nodes',
      () {
        final container = ProviderContainer();
        addTearDown(container.dispose);
        final notifier = container.read(documentNodesProvider.notifier);
        final existing = CanvasNode(
          id: 'existing-1',
          type: NodeType.component,
          x: 100,
          y: 100,
          width: 120,
          height: 80,
          payload: ComponentPayload(
            masterComponentId: 'existing-1',
            componentName: 'Existing',
          ),
        );
        notifier.addNode(existing);

        final blueprint = DevFrameworkCodegen.materializeBlueprint(
          framework: WorkspaceDevFramework.react,
          blueprint: DevUiBlueprint.authCard,
          centerWorld: const Offset(160, 140),
        );
        for (final node in blueprint) {
          notifier.addNode(node, adoptContainedNodes: false);
        }

        final afterExisting = container
            .read(documentNodesProvider)
            .singleWhere((n) => n.id == 'existing-1');
        expect(afterExisting.parentId, isNull);
      },
    );

    test(
      'REACT badge has high WCAG contrast independent of canvas backdrop',
      () {
        final nodes = DevFrameworkCodegen.materializeBlueprint(
          framework: WorkspaceDevFramework.react,
          blueprint: DevUiBlueprint.authCard,
          centerWorld: Offset.zero,
        );
        final badge = nodes.singleWhere((n) => n.name == 'React Tag');
        final payload = badge.payload as ShapePayload;
        expect(payload.fill.a, 1.0);
        expect(
          _contrastRatio(payload.labelColor, payload.fill),
          greaterThanOrEqualTo(4.5),
        );
      },
    );
  });

  group('Widget regressions', () {
    testWidgets('Bulk Sticky Enter inserts newline and keeps focus', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.blueprintChromeTheme(Brightness.dark),
          home: const Scaffold(body: BulkStickyDialog()),
        ),
      );
      await tester.pumpAndSettle();

      final fieldFinder = find.byKey(const ValueKey('bulk-sticky-input'));
      await tester.tap(fieldFinder);
      await tester.enterText(fieldFinder, 'First');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      final editable = tester.widget<EditableText>(
        find.descendant(of: fieldFinder, matching: find.byType(EditableText)),
      );
      expect(editable.focusNode.hasFocus, isTrue);
      expect(editable.textInputAction, TextInputAction.newline);
    });

    testWidgets(
      'ActionButtonInlineEditor handles label, dropdown, Cancel, and Save',
      (tester) async {
        ActionButtonPayload? saved;
        var canceled = false;
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.blueprintChromeTheme(Brightness.dark),
            home: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 300,
                  child: ActionButtonInlineEditor(
                    payload: ActionButtonPayload(label: 'Go'),
                    onSave: (p) => saved = p,
                    onCancel: () => canceled = true,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Cancel'), findsOneWidget);
        expect(find.text('Save'), findsOneWidget);
        await tester.tap(find.text('Cancel'));
        await tester.pump();
        expect(canceled, isTrue);

        await tester.tap(find.text('Save'));
        await tester.pump();
        expect(saved?.label, 'Go');
      },
    );

    testWidgets(
      'ComponentEditorModal name editing preserves typing order across parent rebuilds',
      (tester) async {
        var currentNode = CanvasNode(
          id: 'cmp-1',
          type: NodeType.component,
          x: 0,
          y: 0,
          width: 200,
          height: 120,
          payload: ComponentPayload(
            masterComponentId: 'cmp-1',
            componentName: 'OldName',
            isMaster: true,
          ),
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.blueprintChromeTheme(Brightness.dark),
            home: StatefulBuilder(
              builder: (context, setState) => Scaffold(
                body: SingleChildScrollView(
                  child: ComponentEditorModal(
                    node: currentNode,
                    inline: true,
                    showEditorActions: false,
                    onUpdate: (updated) =>
                        setState(() => currentNode = updated),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final nameField = find
            .descendant(
              of: find.byType(ComponentEditorModal),
              matching: find.byType(EditableText),
            )
            .first;
        await tester.tap(nameField);
        await tester.pump();

        final editable = tester.widget<EditableText>(nameField);
        editable.controller.selection = TextSelection(
          baseOffset: 0,
          extentOffset: editable.controller.text.length,
        );
        editable.controller.value = const TextEditingValue(
          text: 'A',
          selection: TextSelection.collapsed(offset: 1),
        );
        await tester.pump();
        expect(editable.controller.text, 'A');
        expect(editable.controller.selection.baseOffset, 1);

        editable.controller.value = const TextEditingValue(
          text: 'AB',
          selection: TextSelection.collapsed(offset: 2),
        );
        await tester.pump();
        expect(editable.controller.text, 'AB');
        expect((currentNode.payload as ComponentPayload).componentName, 'AB');
      },
    );

    testWidgets('ChartNodeWidget LineChart does not repeat X-axis categories', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.blueprintChromeTheme(Brightness.dark),
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 360,
                height: 240,
                child: ChartNodeWidget(
                  payload: ChartPayload(
                    title: 'Sales',
                    chartType: ChartType.line,
                    categories: const ['A', 'B', 'C', 'D'],
                    series: [
                      ChartSeries(name: 'S1', values: const [4, 7, 5, 9]),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      for (final label in const ['A', 'B', 'C', 'D']) {
        expect(find.text(label), findsOneWidget);
      }
    });
  });

  group('Clean Paper contained edge layer & editor guides', () {
    test(
      'contained edge paints in renderContainedEdgesOnly pass above opaque frame',
      () async {
        final frame = CanvasNode(
          id: 'slide-1',
          type: NodeType.frame,
          x: 0,
          y: 0,
          width: 400,
          height: 240,
          payload: FramePayload(
            name: 'Clean Paper',
            background: const Color(0xFFFFFFFF),
          ),
        );
        final a = CanvasNode(
          id: 'rect-a',
          type: NodeType.rectangle,
          x: 40,
          y: 80,
          width: 80,
          height: 60,
          parentId: 'slide-1',
          payload: ShapePayload(fill: const Color(0xFFFFFFFF)),
        );
        final b = CanvasNode(
          id: 'rect-b',
          type: NodeType.rectangle,
          x: 260,
          y: 80,
          width: 80,
          height: 60,
          parentId: 'slide-1',
          payload: ShapePayload(fill: const Color(0xFFFFFFFF)),
        );
        final edge = CanvasEdge(
          id: 'edge-ab',
          sourceNodeId: a.id,
          targetNodeId: b.id,
          parentId: 'slide-1',
          strokeColor: const Color(0xFFEF4444),
          strokeWidth: 4,
        );

        Future<int> countRedPixels({
          required bool topLevelOnly,
          required bool containedOnly,
        }) async {
          final recorder = ui.PictureRecorder();
          final canvas = Canvas(recorder);
          CanvasPainter(
            nodes: [frame, a, b],
            edges: [edge],
            viewport: const canvas_model.Viewport(x: 0, y: 0, zoom: 1.0),
            selectedNodeIds: const {},
            renderTokens: CanvasRenderTokens.light,
            renderEdges: true,
            renderNodes: false,
            renderForeground: false,
            renderTopLevelEdgesOnly: topLevelOnly,
            renderContainedEdgesOnly: containedOnly,
          ).paint(canvas, const Size(400, 240));
          final image = await recorder.endRecording().toImage(400, 240);
          final bytes = (await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          ))!;
          var red = 0;
          for (var i = 0; i < bytes.lengthInBytes; i += 4) {
            if (bytes.getUint8(i) > 200 && bytes.getUint8(i + 1) < 80) red++;
          }
          return red;
        }

        final topRed = await countRedPixels(
          topLevelOnly: true,
          containedOnly: false,
        );
        final containedRed = await countRedPixels(
          topLevelOnly: false,
          containedOnly: true,
        );
        expect(topRed, 0);
        expect(containedRed, greaterThan(50));
      },
    );
  });
}
