import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/stacki_style.dart';
import 'package:varian/features/canvas/presentation/painters/node_painter.dart';
import 'package:varian/features/canvas/presentation/painters/stacki_style_painter.dart';
import 'package:varian/features/canvas/utils/canvas_image_cache.dart';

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

    test('blendModeFor maps CSS keywords, normal/unknown are null', () {
      expect(
        StackiStylePainter.blendModeFor(
          const StackiStyle(blendModeCss: 'multiply'),
        ),
        BlendMode.multiply,
      );
      expect(
        StackiStylePainter.blendModeFor(
          const StackiStyle(blendModeCss: 'screen'),
        ),
        BlendMode.screen,
      );
      expect(
        StackiStylePainter.blendModeFor(
          const StackiStyle(blendModeCss: 'normal'),
        ),
        isNull,
      );
      expect(
        StackiStylePainter.blendModeFor(
          const StackiStyle(blendModeCss: 'bogus'),
        ),
        isNull,
      );
      expect(StackiStylePainter.blendModeFor(StackiStyle.empty), isNull);
    });

    test('transitionedStyle interpolates opacity and margins', () {
      const from = StackiStyle(opacity: 0, marginTop: 0);
      const to = StackiStyle(
        opacity: 1,
        marginTop: 40,
        transitionCss: 'opacity 200ms linear',
      );
      final mid = StackiStylePainter.transitionedStyle(from, to, 0.5);
      expect(mid.opacity, closeTo(0.5, 1e-9));
      expect(mid.marginTop, closeTo(20, 1e-9));
      expect(StackiStylePainter.transitionedStyle(from, to, 0).opacity, 0);
      expect(StackiStylePainter.transitionedStyle(from, to, 1).opacity, 1);
      // No transition declared: target wins immediately.
      const instant = StackiStyle(opacity: 1);
      expect(
        StackiStylePainter.transitionedStyle(from, instant, 0.5).opacity,
        1,
      );
    });

    test('parseCssColor handles hex/rgb/keywords', () {
      expect(
        StackiStylePainter.parseCssColor('#ff0000'),
        const Color(0xFFFF0000),
      );
      expect(
        StackiStylePainter.parseCssColor('rgb(0, 128, 255)'),
        const Color(0xFF0080FF),
      );
      expect(StackiStylePainter.parseCssColor('red'), const Color(0xFFFF0000));
      expect(StackiStylePainter.parseCssColor('bogus'), isNull);
    });

    test('hidesNode only for none; contents is separate', () {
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
        isFalse,
      );
      expect(
        StackiStylePainter.isContents(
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

    test('cubicBezierEasing matches CSS reference values', () {
      // CSS `ease` = cubic-bezier(0.25, 0.1, 0.25, 1.0): midpoint ~0.8024.
      expect(
        StackiStylePainter.cubicBezierEasing(0.25, 0.1, 0.25, 1.0, 0.5),
        closeTo(0.8024, 0.005),
      );
      // ease-in-out (0.42, 0, 0.58, 1) is symmetric: midpoint exactly 0.5.
      expect(
        StackiStylePainter.cubicBezierEasing(0.42, 0, 0.58, 1, 0.5),
        closeTo(0.5, 1e-6),
      );
      // Linear bezier (0,0,1,1) is the identity.
      expect(
        StackiStylePainter.cubicBezierEasing(0, 0, 1, 1, 0.37),
        closeTo(0.37, 1e-6),
      );
      expect(StackiStylePainter.cubicBezierEasing(0.25, 0.1, 0.25, 1, 0), 0);
      expect(StackiStylePainter.cubicBezierEasing(0.25, 0.1, 0.25, 1, 1), 1);
    });

    test('transitionedStyle uses cubic-bezier from transitionCss', () {
      const from = StackiStyle(opacity: 0);
      const to = StackiStyle(
        opacity: 1,
        transitionCss: 'opacity 200ms cubic-bezier(0.42, 0, 0.58, 1)',
      );
      final mid = StackiStylePainter.transitionedStyle(from, to, 0.5);
      expect(mid.opacity, closeTo(0.5, 1e-6));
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

  testWidgets('NodePainter paints shadow/gradient/blend without throwing', (
    tester,
  ) async {
    final node = _styledNode(
      const StackiStyle(
        backgroundLayers: [
          StackiBackgroundLayer(
            kind: 'gradient',
            cssText: 'linear-gradient(to right, #ff0000, #0000ff)',
          ),
        ],
        boxShadowCss: '0px 4px 12px 0px rgba(0,0,0,0.5)',
        blendModeCss: 'multiply',
        transitionCss: 'opacity 200ms ease',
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

  testWidgets('paintUnderlay with image cache paints without throwing', (
    tester,
  ) async {
    final cache = CanvasImageCache();
    addTearDown(cache.dispose);
    const style = StackiStyle(
      backgroundLayers: [
        StackiBackgroundLayer(kind: 'image', imageUrl: 'missing.png'),
        StackiBackgroundLayer(
          kind: 'gradient',
          cssText: 'radial-gradient(circle, #ffffff, #000000)',
        ),
      ],
      boxShadowCss: 'inset 0px 2px 4px #000000',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: CustomPaint(
          size: const Size(300, 200),
          painter: _UnderlayPainter(style, cache),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('deg gradient and contents paint without throwing', (
    tester,
  ) async {
    final node = _styledNode(
      const StackiStyle(
        backgroundLayers: [
          StackiBackgroundLayer(
            kind: 'gradient',
            cssText: 'linear-gradient(45deg, #ff0000 0%, #0000ff 100%)',
          ),
        ],
        transformCss: 'skewX(10deg) matrix(1, 0, 0, 1, 4, 0)',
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

    final contents = _styledNode(
      const StackiStyle(display: StackiDisplay.contents),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: CustomPaint(
          size: const Size(300, 200),
          painter: _RecordingNodePainter(contents),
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

class _UnderlayPainter extends CustomPainter {
  final StackiStyle style;
  final CanvasImageCache cache;

  const _UnderlayPainter(this.style, this.cache);

  @override
  void paint(Canvas canvas, Size size) {
    StackiStylePainter.paintUnderlay(
      canvas,
      style,
      const Size(200, 100),
      imageCache: cache,
    );
  }

  @override
  bool shouldRepaint(covariant _UnderlayPainter oldDelegate) =>
      oldDelegate.style != style;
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
