import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/domain/models/viewport.dart' as canvas_model;
import 'package:varian/features/canvas/domain/canvas_precision.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_rulers_overlay.dart';
import 'package:varian/features/canvas/state/canvas_precision_provider.dart';

import '../../test_app.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
    'dragging from top and left rulers creates horizontal and vertical guides',
    (tester) async {
      const projectId = 'ruler-test-project';
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container
          .read(canvasPrecisionProvider(projectId).notifier)
          .setRulersVisible(true);

      var openedSettings = false;
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: testApp(
            SizedBox(
              width: 600,
              height: 400,
              child: CanvasRulersAndGuidesOverlay(
                projectId: projectId,
                viewport: const canvas_model.Viewport(x: 0, y: 0, zoom: 1),
                canvasSize: const Size(600, 400),
                readOnly: false,
                onOpenPrecisionSettings: () => openedSettings = true,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Drag down from top ruler -> creates a horizontal guide
      final topRuler = find.byKey(const ValueKey('canvas-top-ruler-drag-zone'));
      expect(topRuler, findsOneWidget);
      await tester.drag(topRuler, const Offset(0, 120));
      await tester.pumpAndSettle();

      var state = container.read(canvasPrecisionProvider(projectId));
      expect(state.guides, hasLength(1));
      expect(state.guides.first.axis, CanvasGuideAxis.horizontal);
      expect(state.guides.first.position, greaterThan(80));

      // Drag right from left ruler -> creates a vertical guide
      final leftRuler = find.byKey(
        const ValueKey('canvas-left-ruler-drag-zone'),
      );
      expect(leftRuler, findsOneWidget);
      await tester.drag(leftRuler, const Offset(160, 0));
      await tester.pumpAndSettle();

      state = container.read(canvasPrecisionProvider(projectId));
      expect(state.guides, hasLength(2));
      expect(state.guides.last.axis, CanvasGuideAxis.vertical);
      expect(state.guides.last.position, greaterThan(100));

      // Corner settings menu clears guides and opens precision settings
      await tester.tap(
        find.byKey(const ValueKey('canvas-ruler-corner-settings')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Clear Guides (2)'));
      await tester.pumpAndSettle();
      expect(
        container.read(canvasPrecisionProvider(projectId)).guides,
        isEmpty,
      );

      await tester.tap(
        find.byKey(const ValueKey('canvas-ruler-corner-settings')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rulers & Grid Settings...'));
      await tester.pumpAndSettle();
      expect(openedSettings, isTrue);
    },
  );
}
