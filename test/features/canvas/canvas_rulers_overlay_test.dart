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

  testWidgets(
    'cursor crosshair tracks pointer, HUD switches architectural units/area, and corner menu builds structural grid',
    (tester) async {
      const projectId = 'ruler-arch-test';
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container
          .read(canvasPrecisionProvider(projectId).notifier)
          .setRulersVisible(true);

      final cursorNotifier = ValueNotifier<Offset?>(const Offset(260, 180));
      addTearDown(cursorNotifier.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: testApp(
            SizedBox(
              width: 900,
              height: 600,
              child: CanvasRulersAndGuidesOverlay(
                projectId: projectId,
                viewport: const canvas_model.Viewport(x: 0, y: 0, zoom: 1),
                canvasSize: const Size(900, 600),
                readOnly: false,
                topInset: 34.0,
                leftInset: 38.0,
                cursorScreenPositionListenable: cursorNotifier,
                selectionWorldBounds: const Rect.fromLTWH(0, 0, 400, 300),
                onOpenPrecisionSettings: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Top & left drag zones respect topInset (34) and leftInset (38) cleanly
      final topRect = tester.getRect(
        find.byKey(const ValueKey('canvas-top-ruler-drag-zone')),
      );
      final leftRect = tester.getRect(
        find.byKey(const ValueKey('canvas-left-ruler-drag-zone')),
      );
      expect(topRect.top, closeTo(34.0, 0.5));
      expect(leftRect.left, closeTo(38.0, 0.5));

      // Cursor crosshair painter is active and responds to pointer updates
      expect(
        find.byKey(const ValueKey('canvas-cursor-crosshair-paint')),
        findsOneWidget,
      );
      expect(find.text('X 260  Y 180 px'), findsOneWidget);
      cursorNotifier.value = const Offset(410, 290);
      await tester.pump();
      expect(find.text('X 410  Y 290 px'), findsOneWidget);

      // Switch to Meters 1:100 via HUD unit-scale menu -> updates cursor & selection m2
      await tester.tap(find.byKey(const ValueKey('canvas-ruler-unit-scale')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Meters (m)  1:100 Architectural'));
      await tester.pumpAndSettle();

      final precision = container.read(canvasPrecisionProvider(projectId));
      expect(precision.measurementUnit, CanvasMeasurementUnit.m);
      expect(precision.drawingScaleDenominator, 100);
      expect(find.text('X 4.10  Y 2.90 m'), findsOneWidget);
      expect(find.text('4.00 m x 3.00 m (12.00 m²)'), findsOneWidget);

      // Corner menu: toggle cursor crosshair off then add 4x3 structural bay grid
      await tester.tap(
        find.byKey(const ValueKey('canvas-ruler-corner-settings')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add Structural Bay Grid (4x3 @ 4m)'));
      await tester.pumpAndSettle();
      // 4 cols -> 5 vertical guides, 3 rows -> 4 horizontal guides = 9 axes
      expect(
        container.read(canvasPrecisionProvider(projectId)).guides,
        hasLength(9),
      );

      // Point-to-point Measure toggle activates caliper overlay
      await tester.tap(
        find.byKey(const ValueKey('canvas-ruler-measure-toggle')),
      );
      await tester.pump();
      expect(find.text('Measuring'), findsOneWidget);
    },
  );
}
