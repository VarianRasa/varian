import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/domain/models/drawing_payload.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_services.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_surface.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/tool_provider.dart';
import 'package:varian/features/drawing_paper/domain/models/brush_engine_config.dart';

import '../../test_app.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
    'single click/tap with mouse, touch, and stylus commits visible brush dot nodes on Canvas',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 820);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: testApp(
            const CanvasEditorSurface(
              projectId: 'single-tap-dot-test',
              services: CanvasEditorServices.embedded,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      container.read(activeToolProvider.notifier).setTool(CanvasTool.brush);
      await tester.pumpAndSettle();

      final initialCount = container.read(documentNodesProvider).length;

      // 1. Single left-click with mouse (default Krita brush)
      final mouse = await tester.createGesture(
        kind: PointerDeviceKind.mouse,
        buttons: kPrimaryMouseButton,
      );
      await mouse.down(const Offset(520, 380));
      await mouse.up();
      await tester.pumpAndSettle();

      // 2. Single tap with finger (touch) using CapyCanvas tapered G-Pen
      container
          .read(activeBrushConfigProvider.notifier)
          .setBrushEngineConfig(BrushStudioConfig.presetById('cc-g-pen')!);
      await tester.pump();
      final touch = await tester.createGesture(kind: PointerDeviceKind.touch);
      await touch.down(const Offset(580, 380));
      await touch.up();
      await tester.pumpAndSettle();

      // 3. Single tap with generic stylus (0.0 initial pressure) using Hokusai
      container
          .read(activeBrushConfigProvider.notifier)
          .setBrushEngineConfig(
            BrushStudioConfig.presetsForEngine(BrushEngineKind.hokusai).first,
          );
      await tester.pump();
      final stylus = await tester.createGesture(kind: PointerDeviceKind.stylus);
      await stylus.down(const Offset(640, 380));
      await stylus.up();
      await tester.pumpAndSettle();

      final nodes = container.read(documentNodesProvider);
      expect(nodes.length, initialCount + 3);
      final dots = nodes.sublist(initialCount);

      for (final node in dots) {
        expect(node.type, NodeType.drawing);
        final payload = node.payload as DrawingPayload;
        expect(payload.points, hasLength(1));
        expect(node.width, greaterThanOrEqualTo(4.0));
        expect(node.height, greaterThanOrEqualTo(4.0));
      }
      expect(
        (dots[1].payload as DrawingPayload).engineConfigJson?['id'],
        'cc-g-pen',
      );
      expect(
        (dots[2].payload as DrawingPayload).engineConfigJson?['engine'],
        BrushEngineKind.hokusai.name,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
