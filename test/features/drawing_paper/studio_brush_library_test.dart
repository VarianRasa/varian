import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/features/drawing_paper/domain/models/brush_engine_config.dart';
import 'package:varian/features/drawing_paper/presentation/studio/drawing_studio_screen.dart';

import '../../test_app.dart';

void main() {
  testWidgets(
    'Drawing Studio brush picker exposes unified category tabs across all engines',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 820);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final payload = DrawingPaperPayload(
        presetName: 'Brush Engine Studio QA',
        pixelWidth: 640,
        pixelHeight: 480,
      );
      await tester.pumpWidget(
        ProviderScope(
          child: testApp(
            DrawingStudioScreen(initialPayload: payload, onSaveAndExit: (_) {}),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Open the Drawing Studio brush picker popover.
      await tester.tap(
        find.byKey(const ValueKey('studio-brush-preview-trigger')),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('studio-brush-library-picker')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('canvas-brush-engine-select')),
        findsNothing,
      );
      final search = find.byKey(const ValueKey('canvas-brush-library-search'));
      expect(search, findsOneWidget);

      // Verify Hokusai preset is searchable and selectable inside Drawing Studio.
      final hkPreset = BrushStudioConfig.presetsForEngine(
        BrushEngineKind.hokusai,
      ).first;
      await tester.enterText(search, hkPreset.name);
      await tester.pumpAndSettle();
      final hkOption = find.byKey(
        ValueKey('canvas-brush-engine-option-${hkPreset.id}'),
      );
      expect(hkOption, findsOneWidget);
      await tester.tap(hkOption);
      await tester.pumpAndSettle();

      // Trigger label updates with active engine short tag.
      expect(find.text(BrushEngineKind.hokusai.shortTag), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
