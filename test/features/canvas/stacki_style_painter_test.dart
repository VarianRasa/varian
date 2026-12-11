import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/stacki_style.dart';
import 'package:varian/features/canvas/presentation/painters/node_painter.dart';
import 'package:varian/features/canvas/presentation/painters/stacki_style_painter.dart';

CanvasNode _styledNode(StackiStyle style) => CanvasNode(
  id: 'styled-1',
  type: NodeType.rectangle,
  x: 0,
  y: 0,
  width: 200,
  height: 100,
  payload: ShapePayload(fill: const Color(0xFF3366FF), stackiStyle: style),
);

void main() {
  group('StackiStylePainter helpers', () {
    test('parseLength handles px/rem/%/bare/auto', () {
      expect(StackiStylePainter.parseLength('12px', 100), 12);
      expect(StackiStylePainter.parseLength('2rem', 100), 32);
      expect(StackiStylePainter.parseLength('50%', 200), 100);
      expect(StackiStylePainter.parseLength('12', 100), 12);
      expect(StackiStylePainter.parseLength('auto', 100), isNull);
      expect(StackiStylePainter.parseLength('none', 100), isNull);
      expect(StackiStylePainter.parseLength('bogus', 100), isNull);
      expect(StackiStylePainter.parseLength(null, 100), isNull);
    });

    test('positionOffset respects static vs relative and custom CSS', () {
      const box = Size(200, 100);
      const staticStyle = StackiStyle(insetLeftCss: '10px');
      expect(StackiStylePainter.positionOffset(staticStyle, box), Offset.zero);
      const rel = StackiStyle(
        position: StackiPositionMode.relative,
        insetLeftCss: '10px',
        insetTopCss: '2rem',
        insetRightCss: '4px',
      );
      expect(StackiStylePainter.positionOffset(rel, box), const Offset(6, 32));
      const custom = StackiStyle(
        positionCustomCss: 'absolute',
        insetBottomCss: '10%',
      );
      expect(
        StackiStylePainter.positionOffset(custom, box),
        const Offset(0, -10),
      );
    });

    test('clipPathFor builds polygon/inset/circle/ellipse', () {
      const box = Size(200, 100);
      const polygon = StackiStyle(
        clipMode: StackiClipMode.polygon,
        clipPolygonPoints: [0, 0, 100, 0, 50, 100],
      );
      final polyPath = StackiStylePainter.clipPathFor(polygon, box);
      expect(polyPath, isNotNull);
      expect(polyPath!.contains(Offset(100, 90)), isTrue);
      expect(polyPath.contains(Offset(10, 90)), isFalse);

      const inset = StackiStyle(
        clipMode: StackiClipMode.inset,
        clipInsetLeft: 25,
        clipInsetTop: 10,
        clipInsetRight: 25,
        clipInsetBottom: 10,
      );
      final insetPath = StackiStylePainter.clipPathFor(inset, box);
      expect(insetPath!.contains(const Offset(100, 50)), isTrue);
      expect(insetPath.contains(const Offset(10, 50)), isFalse);

      const circle = StackiStyle(
        clipMode: StackiClipMode.circle,
        clipRadius: 50,
      );
      final circlePath = StackiStylePainter.clipPathFor(circle, box);
      expect(circlePath!.contains(const Offset(100, 50)), isTrue);
      expect(circlePath.contains(const Offset(5, 5)), isFalse);

      const none = StackiStyle();
      expect(StackiStylePainter.clipPathFor(none, box), isNull);
    });

    test('filterFor maps blur and empty set', () {
      const empty = StackiStyle();
      expect(StackiStylePainter.filterFor(empty), isNull);
      const blurred = StackiStyle(
        filterFunctions: [
          StackiFilterFunction(function: 'blur', amount: 4, unit: 'px'),
        ],
      );
      expect(StackiStylePainter.filterFor(blurred), isNotNull);
    });

    test('hidesNode only for none/contents display', () {
      expect(
        StackiStylePainter.hidesNode(
          const StackiStyle(display: StackiDisplay.none),
        ),
        isTrue,
      );
      expect(
        StackiStylePainter.hidesNode(
          const StackiStyle(display: StackiDisplay.contents),
        ),
        isTrue,
      );
      expect(
        StackiStylePainter.hidesNode(
          const StackiStyle(display: StackiDisplay.block),
        ),
        isFalse,
      );
    });
  });

  testWidgets('NodePainter paints styled node without throwing', (
    tester,
  ) async {
    final node = _styledNode(
      const StackiStyle(
        opacity: 0.6,
        marginLeft: 8,
        marginTop: 4,
        position: StackiPositionMode.relative,
        insetLeftCss: '6px',
        backgroundColor: Color(0x22000000),
        borderStyle: StackiBorderStyleMode.solid,
        borderWidthAll: 2,
        borderColor: Color(0xFF000000),
        borderRadius: 8,
        clipMode: StackiClipMode.circle,
        clipRadius: 50,
        filterFunctions: [
          StackiFilterFunction(function: 'blur', amount: 1, unit: 'px'),
        ],
        transformCss: 'translateX(4px) scale(1)',
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: CustomPaint(
          size: const Size(300, 200),
          painter: _RecordingNodePainter(node),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('NodePainter hidden display paints nothing', (tester) async {
    final node = _styledNode(const StackiStyle(display: StackiDisplay.none));
    await tester.pumpWidget(
      MaterialApp(
        home: CustomPaint(
          size: const Size(300, 200),
          painter: _RecordingNodePainter(node),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });
}

class _RecordingNodePainter extends CustomPainter {
  final CanvasNode node;

  const _RecordingNodePainter(this.node);

  @override
  void paint(Canvas canvas, Size size) {
    NodePainter.paint(canvas, node);
  }

  @override
  bool shouldRepaint(covariant _RecordingNodePainter oldDelegate) =>
      oldDelegate.node != node;
}
