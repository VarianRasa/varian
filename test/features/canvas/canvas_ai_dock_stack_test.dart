import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/ai_job.dart';
import 'package:varian/features/ai/state/ai_agent_provider.dart';
import 'package:varian/features/ai/state/ai_provider.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_ai_dock_stack.dart';

import '../../test_app.dart';

void main() {
  test(
    'AIAgentSettingsState defaults floating AI bar to hidden and toggles cleanly',
    () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(aiAgentSettingsProvider.notifier);
      await notifier.ready;
      expect(
        container.read(aiAgentSettingsProvider).showFloatingAiBar,
        isFalse,
      );

      await notifier.setShowFloatingAiBar(true);
      expect(container.read(aiAgentSettingsProvider).showFloatingAiBar, isTrue);

      await notifier.setShowFloatingAiBar(false);
      expect(
        container.read(aiAgentSettingsProvider).showFloatingAiBar,
        isFalse,
      );
    },
  );

  testWidgets(
    'CanvasAiDockStack renders floating AI bar without fanned cards and wires prompt submit',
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
                      bottomOffset: 102,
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

      // Fanned quick-action cards and fan toggle are removed.
      expect(
        find.byKey(const ValueKey('canvas-quick-action-fan')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('canvas-floating-ai-fan-toggle')),
        findsNothing,
      );

      // Mode toggle switches between Assistant and Image generation.
      await tester.tap(
        find.byKey(const ValueKey('canvas-floating-ai-mode-toggle')),
      );
      await tester.pumpAndSettle();
      expect(
        container.read(aiCreativeEngineProvider).activeCapability,
        AICapability.textToImage,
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
