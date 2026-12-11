import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/stacki_style.dart';
import 'package:varian/features/canvas/presentation/painters/node_painter.dart';

/// Stacki painter goldens (batch 9, §5.4): the general canvas
/// goldens live in `canvas_golden_test.dart`; these pin the Stacki
/// CSS replay layer itself (background layers, shadows, transforms,
/// clips, hidden layers) so painter regressions surface as image
/// diffs instead of silent visual drift. Boundaries are pinned with
/// RepaintBoundary + a 560x360 harness mirroring the canvas goldens.
void main() {
  testWidgets('Stacki gradient + shadow + radius render stable', (
    tester,
  ) async {
    final node = _styledNode(
      const StackiStyle(
        backgroundLayers: [
          StackiBackgroundLayer(
            kind: 'gradient-linear',
            cssText: 'linear-gradient(180deg, #2563EB, #9333EA)',
          ),
        ],
        borderRadius: 18,
        boxShadowCss: '12px 16px 24px rgba(0, 0, 0, 0.45)',
      ),
    );
    await _pumpNode(tester, node);
    await expectLater(
      find.byKey(_boundaryKey),
      matchesGoldenFile('goldens/stacki_gradient_shadow_radius.png'),
    );
  });

  testWidgets('Stacki hidden background layer does not paint', (tester) async {
    // Same node as above but the only layer is hidden: the underlay
    // must fall back to the payload fill, proving `visible` gates
    // the paint (batch 9) deterministically.
    final node = _styledNode(
      const StackiStyle(
        backgroundLayers: [
          StackiBackgroundLayer(
            kind: 'gradient-linear',
            cssText: 'linear-gradient(180deg, #2563EB, #9333EA)',
            visible: false,
          ),
        ],
      ),
    );
    await _pumpNode(tester, node);
    await expectLater(
      find.byKey(_boundaryKey),
      matchesGoldenFile('goldens/stacki_hidden_layer_fallback.png'),
    );
  });

  testWidgets('Stacki transform + clip render stable', (tester) async {
    final node = _styledNode(
      const StackiStyle(
        clipMode: StackiClipMode.circle,
        clipRadius: 42,
        filterCss: 'saturate(1.5)',
        transformCss: 'rotate(12deg) scale(1.1)',
      ),
    );
    await _pumpNode(tester, node);
    await expectLater(
      find.byKey(_boundaryKey),
      matchesGoldenFile('goldens/stacki_transform_clip.png'),
    );
  });
}

const _boundaryKey = ValueKey<String>('stacki-golden');

CanvasNode _styledNode(StackiStyle style) => CanvasNode(
  id: 'stacki-golden-node',
  type: NodeType.rectangle,
  x: 120,
  y: 80,
  width: 320,
  height: 200,
  payload: ShapePayload(
    fill: const Color(0xFF3366FF),
    stroke: const Color(0xFF1E3A8A),
    cornerRadius: 8,
    stackiStyle: style,
  ),
);

Future<void> _pumpNode(WidgetTester tester, CanvasNode node) async {
  await tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: 560,
          height: 360,
          child: RepaintBoundary(
            key: _boundaryKey,
            child: ColoredBox(
              color: const Color(0xFF111827),
              child: CustomPaint(
                painter: _NodeRecordingPainter(node),
                size: Size.infinite,
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

class _NodeRecordingPainter extends CustomPainter {
  final CanvasNode node;

  const _NodeRecordingPainter(this.node);

  @override
  void paint(Canvas canvas, Size size) {
    NodePainter.paint(canvas, node);
  }

  @override
  bool shouldRepaint(covariant _NodeRecordingPainter oldDelegate) =>
      oldDelegate.node != node;
}
