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
  group('Per-axis gaps (batch 9 completion)', () {
    test('gridGapX/gridGapY space columns/rows independently', () {
      final frame = _frame(
        const StackiStyle(
          display: StackiDisplay.grid,
          gridColumns: 2,
          gridRows: 2,
          gridGapX: 10,
          gridGapY: 30,
        ),
        width: 640,
        height: 400,
      );
      final nodes = StackiLayoutEngine.layoutFrame(
        frame: frame,
        children: [_text('a'), _text('b'), _text('c'), _text('d')],
      );
      final a = _byId(nodes, 'a');
      final b = _byId(nodes, 'b');
      final c = _byId(nodes, 'c');
      // Column gap 10: second column starts one track + gap in.
      // (track = (640 - 10) / 2 = 315; b.x - a.x = 315 + 10 = 325)
      expect(b.x - a.x, closeTo(325, 0.5));
      // Row gap 30: track = (400 - 30) / 2 = 185; delta 215 > 185.
      expect(c.y - a.y, closeTo(215, 0.5));
      // The whole point: the axes differ (30 vs 10), unlike unified.
      expect((c.y - a.y) - (b.x - a.x), closeTo(-110, 1));
    });

    test('unified gridGap still drives both axes when axes are null', () {
      final frame = _frame(
        const StackiStyle(
          display: StackiDisplay.grid,
          gridColumns: 2,
          gridRows: 2,
          gridGap: 20,
        ),
        width: 640,
        height: 400,
      );
      final nodes = StackiLayoutEngine.layoutFrame(
        frame: frame,
        children: [_text('a'), _text('b'), _text('c')],
      );
      final a = _byId(nodes, 'a');
      final b = _byId(nodes, 'b');
      final c = _byId(nodes, 'c');
      // Tracks differ by content size (640 vs 400) but both deltas
      // exceed their track by the same 20px gap: (b.x-a.x) - trackX
      // == (c.y-a.y) - trackY. trackX = (640-20)/2, trackY = (400-20)/2.
      final gapImpliedX = (b.x - a.x) - (640 - 20) / 2;
      final gapImpliedY = (c.y - a.y) - (400 - 20) / 2;
      expect(gapImpliedX, closeTo(20, 0.5));
      expect(gapImpliedY, closeTo(20, 0.5));
    });
  });

  group('Span, subgrid, contents', () {
    test('column span via span keyword occupies multiple tracks', () {
      final frame = _frame(
        const StackiStyle(
          display: StackiDisplay.grid,
          gridColumns: 3,
          gridRows: 1,
          gridGap: 0,
        ),
        width: 300,
        height: 100,
      );
      final wide = _text(
        'w',
        style: const StackiStyle(columnStart: '1', columnEnd: 'span 2'),
      );
      final next = _text('n');
      final out = StackiLayoutEngine.layoutFrame(
        frame: frame,
        children: [wide, next],
      );
      expect(_byId(out, 'w').x, 0);
      // Next auto child lands in track 3 (x=200), past the 2-track span.
      expect(_byId(out, 'n').x, 200);
    });

    test('absolute end line gives span = end - start', () {
      final frame = _frame(
        const StackiStyle(
          display: StackiDisplay.grid,
          gridColumns: 3,
          gridRows: 1,
          gridGap: 0,
          gridJustifyContent: StackiJustifyContentMode.end,
        ),
        width: 300,
        height: 100,
      );
      // Child width 100, cell width 300 (span 3): justify end pushes
      // it to x = 200 only when the span covers all three tracks.
      final wide = _text(
        'w',
        style: const StackiStyle(columnStart: '1', columnEnd: '4'),
      );
      final out = StackiLayoutEngine.layoutFrame(
        frame: frame,
        children: [wide],
      );
      expect(_byId(out, 'w').x, 200);
    });

    test('subgrid inherits parent tracks through layoutAll', () {
      final parent = CanvasNode(
        id: 'frame-1',
        type: NodeType.frame,
        x: 0,
        y: 0,
        width: 400,
        height: 100,
        payload: FramePayload(
          name: 'Parent',
          paddingLeft: 0,
          paddingTop: 0,
          paddingRight: 0,
          paddingBottom: 0,
          itemSpacing: 0,
          stackiStyle: const StackiStyle(
            display: StackiDisplay.grid,
            gridColumnsMode: StackiGridTrackMode.custom,
            gridColumnTracks: ['1fr', '3fr'],
            gridRows: 1,
            gridGap: 0,
          ),
        ),
      );
      final sub = CanvasNode(
        id: 'sub',
        type: NodeType.frame,
        x: 0,
        y: 0,
        width: 400,
        height: 100,
        parentId: 'frame-1',
        payload: FramePayload(
          name: 'Sub',
          paddingLeft: 0,
          paddingTop: 0,
          paddingRight: 0,
          paddingBottom: 0,
          itemSpacing: 0,
          stackiStyle: const StackiStyle(
            display: StackiDisplay.grid,
            gridColumnsMode: StackiGridTrackMode.subgrid,
            gridRows: 1,
            gridGap: 0,
          ),
        ),
      );
      final a = _text('a', width: 100).copyWith(parentId: 'sub');
      final b = _text('b', width: 100).copyWith(parentId: 'sub');
      final out = StackiLayoutEngine.layoutAll([parent, sub, a, b]);
      // Inherited 1fr/3fr of 400: second track starts at 100.
      expect(_byId(out, 'a').x, 0);
      expect(_byId(out, 'b').x, 100);
    });

    test('contentsChildren promotes children of contents containers', () {
      final wrapper = _text(
        'wrap',
        style: const StackiStyle(display: StackiDisplay.contents),
      );
      final inner = _text('inner').copyWith(parentId: 'wrap');
      // A child of a non-contents parent is not promoted.
      final nested = _text('nested').copyWith(parentId: 'other-frame');
      final promoted = StackiLayoutEngine.contentsChildren([
        wrapper,
        inner,
        nested,
      ]);
      expect(promoted.map((n) => n.id), contains('inner'));
      expect(promoted.map((n) => n.id), isNot(contains('wrap')));
      expect(promoted.map((n) => n.id), isNot(contains('nested')));
    });
  });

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

    test('flex container justify/align-items drive child geometry', () {
      final frame = _frame(
        const StackiStyle(
          display: StackiDisplay.flex,
          flexJustifyContent: StackiFlexJustifyContentMode.center,
          flexAlignItems: StackiFlexAlignItemsMode.center,
        ),
        width: 400,
        height: 200,
      );
      final a = _text('a', width: 100, height: 50);
      final out = StackiLayoutEngine.layoutFrame(frame: frame, children: [a]);
      // Main axis centered: (400 - 100) / 2 = 150.
      expect(_byId(out, 'a').x, 150);
      // Cross axis centered: (200 - 50) / 2 = 75.
      expect(_byId(out, 'a').y, 75);
    });

    test('flex column stacks vertically; row-reverse mirrors order', () {
      final column = _frame(
        const StackiStyle(
          display: StackiDisplay.flex,
          flexDirection: StackiFlexDirectionMode.column,
          gridGap: 0,
        ),
      );
      final a = _text('a');
      final b = _text('b');
      final outCol = StackiLayoutEngine.layoutFrame(
        frame: column,
        children: [a, b],
      );
      expect(_byId(outCol, 'a').y, 0);
      expect(_byId(outCol, 'b').y, 40);

      final reversed = _frame(
        const StackiStyle(
          display: StackiDisplay.flex,
          flexDirection: StackiFlexDirectionMode.rowReverse,
          gridGap: 0,
        ),
      );
      final outRev = StackiLayoutEngine.layoutFrame(
        frame: reversed,
        children: [a, b],
      );
      expect(_byId(outRev, 'b').x, 0);
      expect(_byId(outRev, 'a').x, 100);
    });

    test('pinTo presets anchor absolute children in the content box', () {
      final frame = _frame(StackiStyle.empty, width: 200, height: 100);
      CanvasNode positioned(StackiPinToMode pin, {String id = 'p'}) => _text(
        id,
        width: 50,
        height: 40,
        style: StackiStyle(position: StackiPositionMode.absolute, pinTo: pin),
      );
      final outCorners = StackiLayoutEngine.layoutFrame(
        frame: frame,
        children: [
          positioned(StackiPinToMode.bottomRight, id: 'br'),
          positioned(StackiPinToMode.topLeft, id: 'tl'),
        ],
      );
      expect(_byId(outCorners, 'br').x, 150);
      expect(_byId(outCorners, 'br').y, 60);
      expect(_byId(outCorners, 'tl').x, 0);
      expect(_byId(outCorners, 'tl').y, 0);

      final outFill = StackiLayoutEngine.layoutFrame(
        frame: frame,
        children: [positioned(StackiPinToMode.fill, id: 'f')],
      );
      expect(_byId(outFill, 'f').width, 200);
      expect(_byId(outFill, 'f').height, 100);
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

    test('repeat() and minmax() custom tracks resolve', () {
      final frame = _frame(
        const StackiStyle(
          display: StackiDisplay.grid,
          gridColumnsMode: StackiGridTrackMode.custom,
          gridColumnTracks: ['repeat(2, 1fr)', 'minmax(120px, 1fr)'],
          gridRows: 1,
          gridGap: 0,
        ),
        width: 600,
        height: 100,
      );
      final out = StackiLayoutEngine.layoutFrame(
        frame: frame,
        children: [_text('a'), _text('b'), _text('c')],
      );
      // 3 equal fr tracks of 200; minmax floor (120) below share.
      expect(_byId(out, 'a').x, 0);
      expect(_byId(out, 'b').x, 200);
      expect(_byId(out, 'c').x, 400);
    });

    test('repeat expansion respects the cumulative track budget', () {
      // 40 tokens × repeat(4, 1fr) = 160 tracks requested; the budget
      // (64) refuses the whole list and falls back to count tracks,
      // so layout stays bounded instead of materializing 160 cells.
      final frame = _frame(
        StackiStyle(
          display: StackiDisplay.grid,
          gridColumnsMode: StackiGridTrackMode.custom,
          gridColumnTracks: List.filled(40, 'repeat(4, 1fr)'),
          gridColumns: 2,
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
      expect(_byId(out, 'b').x, 200);
    });

    test('hostile track counts stay bounded in count mode too', () {
      // gridColumns far above the budget must clamp, not allocate.
      final frame = _frame(
        const StackiStyle(
          display: StackiDisplay.grid,
          gridColumns: 100000000,
          gridRows: 1,
          gridGap: 0,
        ),
        width: 640,
        height: 100,
      );
      final out = StackiLayoutEngine.layoutFrame(
        frame: frame,
        children: [_text('a'), _text('b')],
      );
      // Clamped to 64 tracks of 10px: b lands at x=10, not x=6.4.
      expect(_byId(out, 'b').x, 10);
    });

    test('fromJson clamps grid track counts at the boundary', () {
      final decoded = StackiStyle.fromJson({
        'display': 'grid',
        'gridColumns': 100000000,
        'gridRows': 65,
      });
      expect(decoded.gridColumns, 64);
      expect(decoded.gridRows, 64);
    });

    test('auto track sizes to the largest child on the track', () {
      final frame = _frame(
        const StackiStyle(
          display: StackiDisplay.grid,
          gridColumnsMode: StackiGridTrackMode.custom,
          gridColumnTracks: ['auto', '1fr'],
          gridRows: 1,
          gridGap: 0,
        ),
        width: 400,
        height: 100,
      );
      final out = StackiLayoutEngine.layoutFrame(
        frame: frame,
        children: [_text('a', width: 137), _text('b', width: 50)],
      );
      // auto column = 137 (largest child), 1fr takes the rest.
      expect(_byId(out, 'b').x, 137);
    });
  });

  group('StackiLayoutEngine flex fidelity (batch 7)', () {
    test('flex-wrap wraps overflowing items onto a new line', () {
      final frame = _frame(
        const StackiStyle(
          display: StackiDisplay.flex,
          flexWrap: StackiFlexWrapMode.wrap,
          gridGap: 0,
        ),
        width: 250,
        height: 100,
      );
      final out = StackiLayoutEngine.layoutFrame(
        frame: frame,
        children: [
          _text('a', width: 100, height: 40),
          _text('b', width: 100, height: 40),
          _text('c', width: 100, height: 40),
        ],
      );
      expect(_byId(out, 'a').x, 0);
      expect(_byId(out, 'a').y, 0);
      expect(_byId(out, 'b').x, 100);
      // Third item wraps below the first line. Line 1 cross = 40 (the
      // tallest item); align-content defaults to stretch in the store,
      // so the two lines share the 100px cross (50 each) and line 2
      // starts at y=50. The key assertion is the wrap itself: c is on
      // a new line at x=0 below a/b, not overflowing at x=200.
      expect(_byId(out, 'c').x, 0);
      expect(_byId(out, 'c').y, greaterThan(_byId(out, 'a').y + 30));
    });

    test('nowrap shrink distributes overflow, dontShrinkOrGrow exempt', () {
      final frame = _frame(
        const StackiStyle(display: StackiDisplay.flex, gridGap: 0),
        width: 200,
        height: 100,
      );
      final out = StackiLayoutEngine.layoutFrame(
        frame: frame,
        children: [
          _text('a', width: 150, height: 40),
          _text(
            'b',
            width: 150,
            height: 40,
            style: const StackiStyle(
              flexChildCustomize: true,
              flexChildSizing: StackiFlexSizingMode.dontShrinkOrGrow,
            ),
          ),
        ],
      );
      // Overflow 100 all lands on the shrinkable item.
      expect(_byId(out, 'a').width, 50);
      expect(_byId(out, 'b').width, 150);
    });

    test('cross stretch resizes items to the line cross', () {
      final frame = _frame(
        const StackiStyle(
          display: StackiDisplay.flex,
          flexAlignItems: StackiFlexAlignItemsMode.stretch,
          gridGap: 0,
        ),
        width: 300,
        height: 120,
      );
      final out = StackiLayoutEngine.layoutFrame(
        frame: frame,
        children: [_text('a', width: 100, height: 40)],
      );
      expect(_byId(out, 'a').height, 120);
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

    test('display:contents never hit-tests itself (children do)', () {
      final node = _text(
        'a',
        x: 0,
        y: 0,
        style: const StackiStyle(display: StackiDisplay.contents),
      );
      expect(
        CanvasNodeHitGeometry.contains(node, const Offset(50, 20)),
        isFalse,
      );
    });

    test('skewX transform inverts for hit-testing', () {
      // 200x100 box at origin, center (100, 50). skewX(45deg) paints
      // x' = x + (y - 50) * tan(45°) = x + (y - 50) about the center.
      // Local point (10, 90) paints to world (10 + 40, 90) = (50, 90).
      final node = _text(
        'a',
        x: 0,
        y: 0,
        width: 200,
        height: 100,
        style: const StackiStyle(transformCss: 'skewX(45deg)'),
      );
      expect(
        CanvasNodeHitGeometry.contains(node, const Offset(50, 90)),
        isTrue,
      );
      // Unskewed corner (10, 90) is now outside the painted quad.
      expect(
        CanvasNodeHitGeometry.contains(node, const Offset(10, 90)),
        isFalse,
      );
    });

    test('matrix transform inverts for hit-testing', () {
      // matrix(2,0,0,2,0,0) scales 2x about its own origin (0,0 in
      // local space before the center translate composition in paint:
      // paint does translate(center) then the matrix). The painted
      // point for local (25, 10) with center (50, 20): center +
      // 2*(p-center) = (0, 0)... use a pure translate matrix instead
      // for an unambiguous expectation: matrix(1,0,0,1,50,0).
      final node = _text(
        'a',
        x: 0,
        y: 0,
        width: 100,
        height: 40,
        style: const StackiStyle(transformCss: 'matrix(1, 0, 0, 1, 50, 0)'),
      );
      expect(
        CanvasNodeHitGeometry.contains(node, const Offset(120, 20)),
        isTrue,
      );
      expect(
        CanvasNodeHitGeometry.contains(node, const Offset(10, 20)),
        isFalse,
      );
    });

    test('matrix3d perspective inverts fully (not 2D part only)', () {
      // 200x100 box at origin, center (100, 50). matrix3d with a
      // y-perspective term m[11] = 0.01 (column-major): w = 1 + 0.01*y
      // in matrix-local coords. Paint composition is
      // T(center) · M · T(-center). Local point (150, 100):
      //   q = p - center = (50, 50); M·(q,1): x=50, y=50, w=1+0.5=1.5
      //   world = center + (50/1.5, 50/1.5) ≈ (133.3, 83.3) — inside.
      // The old 2D-only inverse would test (133.3, 83.3) as local and
      // still hit, so also assert the outside corner: local (10, 90)
      // paints to q=(-90, 40), w=1.4, world=(100-64.3, 50+28.6)=
      // (35.7, 78.6). World (10, 90) must NOT hit under the full
      // inverse (it maps back outside y>100), while a 2D-only inverse
      // would wrongly report exactly that point as inside.
      final node = _text(
        'a',
        x: 0,
        y: 0,
        width: 200,
        height: 100,
        style: const StackiStyle(
          transformCss:
              'matrix3d(1, 0, 0, 0, 0, 1, 0, 0.01, 0, 0, 1, 0, 0, 0, 0, 1)',
        ),
      );
      expect(
        CanvasNodeHitGeometry.contains(node, const Offset(133.3, 83.3)),
        isTrue,
      );
      expect(
        CanvasNodeHitGeometry.contains(node, const Offset(10, 90)),
        isFalse,
      );
    });

    test('matrix3d 2D translate behaves like matrix (regression)', () {
      final node = _text(
        'a',
        x: 0,
        y: 0,
        width: 100,
        height: 40,
        style: const StackiStyle(
          transformCss:
              'matrix3d(1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 50, 0, 0, 1)',
        ),
      );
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
