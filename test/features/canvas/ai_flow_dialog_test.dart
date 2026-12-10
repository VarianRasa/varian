import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/domain/command_palette.dart';
import 'package:varian/features/canvas/presentation/widgets/ai_flow_node_dialog.dart';

void main() {
  group('AiFlowNodeDialog', () {
    testWidgets(
      'edits title, prompt, and output format; Save returns shouldRunNow: false',
      (tester) async {
        AiFlowDialogResult? dialogResult;
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: Scaffold(
                body: Builder(
                  builder: (context) => Center(
                    child: ElevatedButton(
                      onPressed: () async {
                        dialogResult = await showUiDialog<AiFlowDialogResult>(
                          context: context,
                          builder: (_) => AiFlowNodeDialog(
                            initialPayload: AiFlowNodePayload(
                              title: 'Initial Flow',
                              prompt: 'Initial prompt',
                              outputFormat: 'stickyNotes',
                              status: 'completed',
                              lastRunSummary: 'Processed 2 inputs -> 2 outputs',
                            ),
                            upstreamInputCount: 3,
                            canRun: true,
                          ),
                        );
                      },
                      child: const Text('Open Flow Dialog'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open Flow Dialog'));
        await tester.pumpAndSettle();

        expect(find.text('3 connected input(s)'), findsOneWidget);
        expect(find.text('Processed 2 inputs -> 2 outputs'), findsOneWidget);

        await tester.enterText(
          find.byKey(const ValueKey('ai-flow-title-field')),
          'Research Synthesizer',
        );
        await tester.enterText(
          find.byKey(const ValueKey('ai-flow-prompt-field')),
          'Extract top 3 user pain points',
        );

        await tester.tap(find.byKey(const ValueKey('ai-flow-output-format')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Document').last);
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('ai-flow-save')));
        await tester.pumpAndSettle();

        expect(dialogResult, isNotNull);
        expect(dialogResult!.shouldRunNow, isFalse);
        expect(dialogResult!.payload.title, 'Research Synthesizer');
        expect(dialogResult!.payload.prompt, 'Extract top 3 user pain points');
        expect(dialogResult!.payload.outputFormat, 'document');
      },
    );

    testWidgets(
      'Save & Run returns shouldRunNow: true with updated payload fields',
      (tester) async {
        AiFlowDialogResult? dialogResult;
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: Scaffold(
                body: Builder(
                  builder: (context) => Center(
                    child: ElevatedButton(
                      onPressed: () async {
                        dialogResult = await showUiDialog<AiFlowDialogResult>(
                          context: context,
                          builder: (_) => AiFlowNodeDialog(
                            initialPayload: AiFlowNodePayload(
                              title: 'AI Flow',
                              prompt: 'Summarize notes',
                              outputFormat: 'stickyNotes',
                            ),
                            upstreamInputCount: 1,
                            canRun: true,
                          ),
                        );
                      },
                      child: const Text('Open Flow Dialog'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open Flow Dialog'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const ValueKey('ai-flow-title-field')),
          'Executive Summary Flow',
        );
        await tester.enterText(
          find.byKey(const ValueKey('ai-flow-prompt-field')),
          'Write a crisp executive summary',
        );

        await tester.tap(find.byKey(const ValueKey('ai-flow-output-format')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Summary Card').last);
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('ai-flow-run')));
        await tester.pumpAndSettle();

        expect(dialogResult, isNotNull);
        expect(dialogResult!.shouldRunNow, isTrue);
        expect(dialogResult!.payload.title, 'Executive Summary Flow');
        expect(dialogResult!.payload.prompt, 'Write a crisp executive summary');
        expect(dialogResult!.payload.outputFormat, 'summary');
      },
    );

    testWidgets('disables Save & Run Flow when canRun is false (read-only)', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(
              body: Builder(
                builder: (context) => Center(
                  child: ElevatedButton(
                    onPressed: () {
                      showUiDialog<AiFlowDialogResult>(
                        context: context,
                        builder: (_) => AiFlowNodeDialog(
                          initialPayload: AiFlowNodePayload(),
                          upstreamInputCount: 0,
                          canRun: false,
                        ),
                      );
                    },
                    child: const Text('Open Flow Dialog'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Flow Dialog'));
      await tester.pumpAndSettle();

      expect(find.text('0 connected input(s)'), findsOneWidget);
      final runButton = tester.widget<UiButton>(
        find.byKey(const ValueKey('ai-flow-run')),
      );
      expect(runButton.onPressed, isNull);
    });
  });

  group('CanvasCommandCatalog ai.run_selected_flow', () {
    test(
      'is registered with expected metadata and gated by edit + selection',
      () {
        final editableWithSelection = CanvasCommandCatalog.core(
          readOnly: false,
          hasSelection: true,
        );
        final match = editableWithSelection.where(
          (cmd) => cmd.id == 'ai.run_selected_flow',
        );
        expect(match, hasLength(1));
        final descriptor = match.first;
        expect(descriptor.title, 'Run selected AI Flow node');
        expect(descriptor.category, CanvasCommandCategory.create);
        expect(descriptor.requiresEdit, isTrue);
        expect(descriptor.enabled, isTrue);
        expect(
          descriptor.keywords,
          containsAll(['ai', 'flow', 'run', 'workflow', 'generate']),
        );

        final readOnlyCatalog = CanvasCommandCatalog.core(
          readOnly: true,
          hasSelection: true,
        );
        final readOnlyCmd = readOnlyCatalog.firstWhere(
          (cmd) => cmd.id == 'ai.run_selected_flow',
        );
        expect(readOnlyCmd.enabled, isFalse);

        final noSelectionCatalog = CanvasCommandCatalog.core(
          readOnly: false,
          hasSelection: false,
        );
        final noSelectionCmd = noSelectionCatalog.firstWhere(
          (cmd) => cmd.id == 'ai.run_selected_flow',
        );
        expect(noSelectionCmd.enabled, isFalse);
      },
    );
  });
}
