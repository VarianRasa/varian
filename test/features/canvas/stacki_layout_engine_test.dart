import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/stacki_style.dart';
import 'package:varian/features/canvas/domain/canvas_node_hit_geometry.dart';
import 'package:varian/features/canvas/domain/stacki_layout_engine.dart';
import 'package:varian/features/canvas/presentation/widgets/stacki_style_panel2.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';

import '../../test_app.dart';

CanvasNode _frame(
  StackiStyle style, {
  double width = 640,
  double height = 400,
}) {
  return CanvasNode(
    id: 'frame-1',
    type: NodeType.frame,
    x: 0,
    y: 0,
    width: width,
    height: height,
    payload: FramePayload(
      name: 'Hero',
      paddingLeft: 0,
      paddingTop: 0,
      paddingRight: 0,
      paddingBottom: 0,
      itemSpacing: 0,
      stackiStyle: style,
    ),
  );
}

CanvasNode _text(
  String id, {
  double x = 0,
  double y = 0,
  double width = 100,
  double height = 40,
  StackiStyle style = StackiStyle.empty,
}) {
  return CanvasNode(
    id: id,
    type: NodeType.text,
    x: x,
    y: y,
    width: width,
    height: height,
    parentId: 'frame-1',
    payload: TextPayload(text: id, stackiStyle: style),
  );
}

CanvasNode _byId(List<CanvasNode> nodes, String id) =>
    nodes.firstWhere((n) => n.id == id);

void main() {
  group('StackiLayoutEngine block flow', () {
    test('marginTop reflows later siblings (stored positions)', () {
      final frame = _frame(StackiStyle.empty);
      final a = _text(
        'a',
        x: 10,
        y: 20,
        style: const StackiStyle(marginTop: 30),
      );
      final b = _text('b', x: 10, y: 200);
      final out = StackiLayoutEngine.layoutFrame(
        frame: frame,
        children: [a, b],
      );
      // First child: frame content edge (0) + marginTop (30).
      expect(_byId(out, 'a').y, 30);
      // Second child pushed below a's margin box: 30 + 40 + gap 0.
      expect(_byId(out, 'b').y, 70);
    });

    test('marginBottom reserves space before the next sibling', () {
      final frame = _frame(StackiStyle.empty);
      final a = _text('a', style: const StackiStyle(marginBottom: 50));
      final b = _text('b', y: 300);
      final out = StackiLayoutEngine.layoutFrame(
        frame: frame,
        children: [a, b],
      );
      expect(_byId(out, 'a').y, 0);
      expect(_byId(out, 'b').y, 90); // 0 + 40 + marginBottom 50
    });

    test('marginBox expands the border box by margins', () {
      final child = _text(
        'a',
        x: 100,
        y: 100,
        style: const StackiStyle(
          marginLeft: 10,
          marginTop: 20,
          marginRight: 30,
          marginBottom: 40,
        ),
      );
      final box = StackiLayoutEngine.marginBox(child);
      expect(box.left, 90);
      expect(box.top, 80);
      expect(box.width, 100 + 10 + 30);
      expect(box.height, 40 + 20 + 40);
    });
  });

  group('StackiLayoutEngine flex', () {
    test('row places children left-to-right honoring margins and gap', () {
      final frame = _frame(
        const StackiStyle(display: StackiDisplay.flex, gridGap: 10),
      );
      final a = _text('a', style: const StackiStyle(marginLeft: 5));
      final b = _text('b');
      final out = StackiLayoutEngine.layoutFrame(
        frame: frame,
        children: [a, b],
      );
      expect(_byId(out, 'a').x, 5);
      // b starts after a's margin box (5 + 100) plus gap 10.
      expect(_byId(out, 'b').x, 115);
    });

    test('order first/last re-sequences placement', () {
      final frame = _frame(const StackiStyle(display: StackiDisplay.flex));
      final a = _text('a');
      final b = _text(
        'b',
        style: const StackiStyle(order: StackiOrderMode.first),
      );
      final out = StackiLayoutEngine.layoutFrame(
        frame: frame,
        children: [a, b],
      );
      expect(_byId(out, 'b').x, 0);
      expect(_byId(out, 'a').x, 100);
    });
  });

  group('StackiLayoutEngine grid', () {
    test('count tracks place children in row-major cells', () {
      final frame = _frame(
        const StackiStyle(
          display: StackiDisplay.grid,
          gridColumns: 2,
          gridRows: 2,
          gridGap: 0,
        ),
        width: 200,
        height: 200,
      );
      final out = StackiLayoutEngine.layoutFrame(
        frame: frame,
        children: [_text('a'), _text('b'), _text('c')],
      );
      // 2x2 cells of 100x100; default justify/align = stretch (start).
      expect(_byId(out, 'a').x, 0);
      expect(_byId(out, 'a').y, 0);
      expect(_byId(out, 'b').x, 100);
      expect(_byId(out, 'b').y, 0);
      expect(_byId(out, 'c').x, 0);
      expect(_byId(out, 'c').y, 100);
    });

    test('custom fr tracks split the content width', () {
      final frame = _frame(
        const StackiStyle(
          display: StackiDisplay.grid,
          gridColumnsMode: StackiGridTrackMode.custom,
          gridColumnTracks: ['1fr', '3fr'],
          gridRows: 1,
          gridGap: 0,
        ),
        width: 400,
        height: 100,
      );
      final out = StackiLayoutEngine.layoutFrame(
        frame: frame,
        children: [_text('a'), _text('b')],
      );
      expect(_byId(out, 'a').x, 0);
      expect(_byId(out, 'b').x, 100); // 1fr of 400
    });

    test('named areas place children by area name', () {
      final frame = _frame(
        StackiStyle(
          display: StackiDisplay.grid,
          gridColumns: 2,
          gridRows: 2,
          gridGap: 0,
          gridAreaCells: const [
            StackiGridAreaCell(name: 'head'),
            StackiGridAreaCell(name: 'head'),
            StackiGridAreaCell(name: 'side'),
            StackiGridAreaCell(name: 'main'),
          ],
        ),
        width: 200,
        height: 200,
      );
      final head = _text(
        'h',
        style: const StackiStyle(
          settingsAttributes: StackiSettingsAttributes(
            attributes: [MapEntry('data-area', 'head')],
          ),
        ),
      );
      final main = _text(
        'm',
        style: const StackiStyle(
          settingsAttributes: StackiSettingsAttributes(
            attributes: [MapEntry('data-area', 'main')],
          ),
        ),
      );
      final out = StackiLayoutEngine.layoutFrame(
        frame: frame,
        children: [head, main],
      );
      expect(_byId(out, 'h').x, 0);
      expect(_byId(out, 'h').y, 0);
      expect(_byId(out, 'm').x, 100);
      expect(_byId(out, 'm').y, 100);
    });

    test('columnStart/rowStart place explicitly (1-based CSS lines)', () {
      final frame = _frame(
        const StackiStyle(
          display: StackiDisplay.grid,
          gridColumns: 2,
          gridRows: 2,
          gridGap: 0,
        ),
        width: 200,
        height: 200,
      );
      final placed = _text(
        'p',
        style: const StackiStyle(columnStart: '2', rowStart: '2'),
      );
      final out = StackiLayoutEngine.layoutFrame(
        frame: frame,
        children: [placed],
      );
      expect(_byId(out, 'p').x, 100);
      expect(_byId(out, 'p').y, 100);
    });
  });

  group('Provider reflow integration', () {
    testWidgets('margin edit via panel reflows stored sibling positions', (
      tester,
    ) async {
      final frame = CanvasNode(
        id: 'frame-1',
        type: NodeType.frame,
        x: 0,
        y: 0,
        width: 640,
        height: 400,
        payload: FramePayload(
          name: 'Hero',
          paddingLeft: 0,
          paddingTop: 0,
          paddingRight: 0,
          paddingBottom: 0,
          itemSpacing: 0,
        ),
      );
      final a = _text('a', x: 10, y: 0);
      final b = _text('b', x: 10, y: 500);
      final container = ProviderContainer(
        overrides: [
          documentNodesProvider.overrideWith(
            (ref) => DocumentNodesNotifier(ref, initialNodes: [frame, a, b]),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        testApp(
          UncontrolledProviderScope(
            container: container,
            child: StackiStylePanel2(selectedNode: a),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final marginTop = find.byKey(const ValueKey('stacki-margin-top'));
      expect(marginTop, findsOneWidget);
      await tester.ensureVisible(marginTop);
      await tester.enterText(marginTop, '30');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      final apply = find.byKey(const ValueKey('stacki2-review-apply'));
      await tester.ensureVisible(apply);
      await tester.pumpAndSettle();
      await tester.tap(apply);
      await tester.pumpAndSettle();

      final stored = container.read(documentNodesProvider);
      expect(_byId(stored, 'a').payload.effectiveStackiStyle.marginTop, 30);
      // Reflow persisted: a sits at its margin edge, b below a's box.
      expect(_byId(stored, 'a').y, 30);
      expect(_byId(stored, 'b').y, 70);
      expect(tester.takeException(), isNull);
    });
  });

  group('Hit geometry', () {
    test('hidden display never hit-tests', () {
      final node = _text(
        'a',
        x: 0,
        y: 0,
        style: const StackiStyle(display: StackiDisplay.none),
      );
      expect(
        CanvasNodeHitGeometry.contains(node, const Offset(50, 20)),
        isFalse,
      );
    });

    test('clip path restricts hits to the clipped region', () {
      final node = _text(
        'a',
        x: 0,
        y: 0,
        width: 200,
        height: 100,
        style: const StackiStyle(
          clipMode: StackiClipMode.circle,
          clipRadius: 50,
        ),
      );
      // Center is inside the circle; a corner is clipped out.
      expect(
        CanvasNodeHitGeometry.contains(node, const Offset(100, 50)),
        isTrue,
      );
      expect(CanvasNodeHitGeometry.contains(node, const Offset(5, 5)), isFalse);
    });

    test('CSS translate transform moves the hit region', () {
      final node = _text(
        'a',
        x: 0,
        y: 0,
        width: 100,
        height: 40,
        style: const StackiStyle(transformCss: 'translateX(50px)'),
      );
      // Painted box spans x 50..150 in world space.
      expect(
        CanvasNodeHitGeometry.contains(node, const Offset(120, 20)),
        isTrue,
      );
      expect(
        CanvasNodeHitGeometry.contains(node, const Offset(10, 20)),
        isFalse,
      );
    });
  });
}
