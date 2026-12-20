import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/ai_job.dart';
import 'package:varian/features/ai/state/ai_provider.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_ai_dock_stack.dart';
import 'package:varian/features/canvas/state/tool_provider.dart';

import '../../test_app.dart';

void main() {
  testWidgets(
    'CanvasAiDockStack renders fanned quick cards and floating AI bar with real tool and prompt wiring',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final container = ProviderContainer();
      addTearDown(container.dispose);

      var openPanelCalls = 0;
      var submitCalls = 0;

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: testApp(
            Scaffold(
              body: Stack(
                children: [
                  Positioned.fill(
                    child: CanvasAiDockStack(
                      bottomOffset: 68,
                      visible: true,
                      aiEnabled: true,
                      onOpenAiPanel: () => openPanelCalls++,
                      onSubmitPrompt: () => submitCalls++,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // All 5 fanned cards render on desktop width.
      for (final cardId in const [
        'frame',
        'stickyNote',
        'aiImage',
        'text',
        'arrow',
      ]) {
        expect(find.byKey(ValueKey('canvas-fan-card-$cardId')), findsOneWidget);
      }

      // Tapping Add Note selects the sticky note tool.
      await tester.tap(
        find.byKey(const ValueKey('canvas-fan-card-stickyNote')),
      );
      await tester.pumpAndSettle();
      expect(container.read(activeToolProvider), CanvasTool.stickyNote);

      // Tapping Create Image switches AI capability to textToImage.
      await tester.tap(find.byKey(const ValueKey('canvas-fan-card-aiImage')));
      await tester.pumpAndSettle();
      expect(
        container.read(aiCreativeEngineProvider).activeCapability,
        AICapability.textToImage,
      );

      // Tapping fan toggle collapses and re-expands the card deck.
      final fanToggle = find.byKey(
        const ValueKey('canvas-floating-ai-fan-toggle'),
      );
      await tester.tap(fanToggle);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('canvas-quick-action-fan')),
        findsNothing,
      );
      await tester.tap(fanToggle);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('canvas-quick-action-fan')),
        findsOneWidget,
      );

      // Entering prompt text and pressing send syncs provider and requests submission.
      await tester.enterText(
        find.byKey(const ValueKey('canvas-floating-ai-input')),
        'Create a calm studio floorplan',
      );
      await tester.pumpAndSettle();
      expect(
        container.read(aiCreativeEngineProvider).prompt,
        'Create a calm studio floorplan',
      );

      await tester.tap(find.byKey(const ValueKey('canvas-floating-ai-send')));
      await tester.pumpAndSettle();
      expect(submitCalls, 1);
      expect(container.read(aiPendingQuickSubmitProvider), isTrue);
      expect(container.read(aiQuickSubmitSeqProvider), 1);

      // Opening the AI panel button triggers callback.
      await tester.tap(
        find.byKey(const ValueKey('canvas-floating-ai-open-panel')),
      );
      await tester.pumpAndSettle();
      expect(openPanelCalls, 1);
    },
  );
}
