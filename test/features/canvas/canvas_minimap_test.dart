import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart' hide Viewport;
import 'package:forui/forui.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/viewport.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_minimap.dart';

void main() {
  CanvasNode node({String id = 'node'}) => CanvasNode(
    id: id,
    type: NodeType.rectangle,
    x: 100,
    y: 100,
    width: 120,
    height: 80,
    payload: ShapePayload(),
  );

  Widget host({
    required VoidCallback onFit,
    required ValueChanged<Offset> onCenter,
    bool collapsed = false,
  }) {
    return MaterialApp(
      home: FTheme(
        data: AppTheme.lightForui,
        child: Scaffold(
          body: SizedBox(
            width: 260,
            height: 200,
            child: CanvasMinimap(
              nodes: [node()],
              viewport: const Viewport(),
              canvasSize: const Size(800, 600),
              initiallyCollapsed: collapsed,
              onViewportCenterChanged: onCenter,
              onFit: onFit,
              onZoomIn: () {},
              onZoomOut: () {},
              onReset: () {},
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('renders minimap and exposes navigation semantics', (
    tester,
  ) async {
    Offset? center;
    await tester.pumpWidget(
      host(onFit: () {}, onCenter: (value) => center = value),
    );

    expect(find.text('MINIMAP'), findsOneWidget);
    expect(find.byTooltip('Zoom in canvas'), findsOneWidget);
    expect(find.byTooltip('Zoom out canvas'), findsOneWidget);

    await tester.tapAt(const Offset(220, 150));
    await tester.pump();
    expect(center, isNotNull);
  });

  testWidgets('fit control calls callback and collapse can expand', (
    tester,
  ) async {
    var fitCalls = 0;
    await tester.pumpWidget(host(onFit: () => fitCalls++, onCenter: (_) {}));

    await tester.tap(find.byTooltip('Fit canvas content'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(fitCalls, 1);

    await tester.tap(find.byTooltip('Collapse minimap'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byTooltip('Expand minimap'), findsOneWidget);

    await tester.tap(find.byTooltip('Expand minimap'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('MINIMAP'), findsOneWidget);
  });

  testWidgets('dragging viewport reports more than one center', (tester) async {
    final centers = <Offset>[];
    await tester.pumpWidget(host(onFit: () {}, onCenter: centers.add));

    final map = find.text('MINIMAP');
    final rect = tester.getRect(map);
    await tester.dragFrom(rect.center, rect.center + const Offset(20, 10));
    await tester.pump();

    expect(centers.length, greaterThanOrEqualTo(2));
  });
}
