import 'package:flutter/material.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/widgets/alignment_scale_inline_editor.dart';
import 'package:varian/features/canvas/presentation/widgets/sprint34_node_editors.dart';

import '../../test_app.dart';

Future<void> _pumpDialogHost<T>(
  WidgetTester tester, {
  required Widget Function() dialogBuilder,
  required ValueChanged<T?> onResult,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      child: testApp(
        Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: ElevatedButton(
                onPressed: () async {
                  final result = await showUiDialog<T>(
                    context: context,
                    builder: (_) => dialogBuilder(),
                  );
                  onResult(result);
                },
                child: const Text('Open Editor'),
              ),
            ),
          ),
        ),
        data: AppTheme.lightTheme,
      ),
    ),
  );

  await tester.tap(find.text('Open Editor'));
  await tester.pumpAndSettle();
}

void main() {
  group('CodeBlockEditorDialog', () {
    testWidgets(
      'edits title, language, showLineNumbers, and code; copies code and saves updated CodeBlockPayload',
      (tester) async {
        String? copiedClipboardText;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, (call) async {
              if (call.method == 'Clipboard.setData') {
                final args = call.arguments as Map<dynamic, dynamic>?;
                copiedClipboardText = args?['text'] as String?;
              }
              return null;
            });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(SystemChannels.platform, null);
        });

        CodeBlockPayload? result;
        await _pumpDialogHost<CodeBlockPayload>(
          tester,
          dialogBuilder: () => CodeBlockEditorDialog(
            initialPayload: CodeBlockPayload(
              title: 'Initial Snippet',
              language: 'dart',
              code: 'void main() {}',
              showLineNumbers: true,
            ),
          ),
          onResult: (value) => result = value,
        );

        await tester.enterText(
          find.byKey(const ValueKey('code-block-title-field')),
          'Query Helper',
        );
        await tester.enterText(
          find.byKey(const ValueKey('code-block-code-field')),
          'SELECT id, name FROM projects;',
        );

        await tester.tap(
          find.byKey(const ValueKey('code-block-language-select')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('SQL').last);
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const ValueKey('code-block-line-numbers-switch')),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('code-block-copy')));
        await tester.pumpAndSettle();
        expect(copiedClipboardText, 'SELECT id, name FROM projects;');
        expect(find.text('Copied'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('code-block-save')));
        await tester.pumpAndSettle();

        expect(result, isNotNull);
        expect(result!.title, 'Query Helper');
        expect(result!.language, 'sql');
        expect(result!.code, 'SELECT id, name FROM projects;');
        expect(result!.showLineNumbers, isFalse);
      },
    );
  });

  group('PollInlineEditor', () {
    testWidgets('edits question and options inline without a dialog shell', (
      tester,
    ) async {
      var payload = PollPayload(
        question: 'Team Poll',
        options: [PollOption(id: 'a', label: 'Option A')],
      );
      await tester.pumpWidget(
        ProviderScope(
          child: testApp(
            Scaffold(
              body: SizedBox(
                width: 420,
                height: 280,
                child: PollInlineEditor(
                  payload: payload,
                  onChanged: (value) => payload = value,
                  onSave: () {},
                  onCancel: () {},
                ),
              ),
            ),
            data: AppTheme.lightTheme,
          ),
        ),
      );
      await tester.enterText(
        find.byKey(const ValueKey('poll-inline-question')),
        'Updated poll',
      );
      await tester.pump();
      expect(payload.question, 'Updated poll');
      expect(find.byType(AlertDialog), findsNothing);
    });
  });

  group('PollInteractionDialog', () {
    testWidgets(
      'casts a vote on an option, adds a new option, toggles allowMultiple, and saves PollPayload',
      (tester) async {
        PollPayload? result;
        await _pumpDialogHost<PollPayload>(
          tester,
          dialogBuilder: () => PollInteractionDialog(
            currentUserId: 'user-42',
            initialPayload: PollPayload(
              question: 'Next Sprint Focus?',
              options: [
                PollOption(id: 'opt-1', label: 'Performance'),
                PollOption(id: 'opt-2', label: 'Collaboration'),
              ],
              allowMultiple: false,
            ),
          ),
          onResult: (value) => result = value,
        );

        // Cast vote on opt-1
        await tester.tap(find.byKey(const ValueKey('poll-option-vote-opt-1')));
        await tester.pumpAndSettle();
        expect(find.text('1 (100%)'), findsOneWidget);

        // Enable allowMultiple
        await tester.tap(
          find.byKey(const ValueKey('poll-allow-multiple-switch')),
        );
        await tester.pumpAndSettle();

        // Add a new option
        await tester.enterText(
          find.byKey(const ValueKey('poll-new-option-field')),
          'AI Workflows',
        );
        await tester.tap(find.byKey(const ValueKey('poll-add-option')));
        await tester.pumpAndSettle();

        // Update question
        await tester.enterText(
          find.byKey(const ValueKey('poll-question-field')),
          'Q4 Priorities',
        );

        await tester.tap(find.byKey(const ValueKey('poll-save')));
        await tester.pumpAndSettle();

        expect(result, isNotNull);
        expect(result!.question, 'Q4 Priorities');
        expect(result!.allowMultiple, isTrue);
        expect(result!.options, hasLength(3));
        expect(result!.options[0].voterIds, contains('user-42'));
        expect(result!.options[2].label, 'AI Workflows');
        expect(result!.totalVotes, 1);
      },
    );
  });

  group('AlignmentScaleInlineEditor', () {
    testWidgets('preserves spaces and caret while parent rebuilds on input', (
      tester,
    ) async {
      var payload = AlignmentScalePayload();
      await tester.pumpWidget(
        ProviderScope(
          child: testApp(
            Scaffold(
              body: StatefulBuilder(
                builder: (context, setState) => SizedBox(
                  width: 480,
                  height: 280,
                  child: AlignmentScaleInlineEditor(
                    payload: payload,
                    currentUserId: 'user-1',
                    onChanged: (value) => setState(() => payload = value),
                    onSave: () {},
                    onCancel: () {},
                  ),
                ),
              ),
            ),
            data: AppTheme.darkTheme,
          ),
        ),
      );

      await tester.enterText(
        find.byKey(const ValueKey('alignment-inline-title')),
        'Roadmap Alignment',
      );
      await tester.pump();

      final field = tester.widget<shadcn.TextField>(
        find.byType(shadcn.TextField).first,
      );
      expect(field.controller!.text, 'Roadmap Alignment');
      expect(
        field.controller!.selection.extentOffset,
        'Roadmap Alignment'.length,
      );
      expect(payload.title, 'Roadmap Alignment');
    });

    testWidgets('updates scale labels and the current user marker', (
      tester,
    ) async {
      AlignmentScalePayload? changed;
      await tester.pumpWidget(
        ProviderScope(
          child: testApp(
            Scaffold(
              body: StatefulBuilder(
                builder: (context, setState) => SizedBox(
                  width: 480,
                  height: 280,
                  child: AlignmentScaleInlineEditor(
                    payload: changed ?? AlignmentScalePayload(),
                    currentUserId: 'user-1',
                    onChanged: (value) => setState(() => changed = value),
                    onSave: () {},
                    onCancel: () {},
                  ),
                ),
              ),
            ),
            data: AppTheme.darkTheme,
          ),
        ),
      );
      await tester.enterText(
        find.byKey(const ValueKey('alignment-inline-title')),
        'Sprint Signals',
      );
      await tester.pump();
      expect(changed?.title, 'Sprint Signals');

      await tester.enterText(
        find.byKey(const ValueKey('alignment-inline-prompt-question-1')),
        'Team confidence?',
      );
      await tester.pump();
      expect(changed?.prompt, 'Team confidence?');

      await tester.tap(find.byKey(const ValueKey('alignment-add-question')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('alignment-inline-prompt-question-2')),
        findsOneWidget,
      );
      expect(changed?.questions, hasLength(2));
      expect(changed?.activeQuestionId, 'question-2');
      expect(changed?.prompt, 'New question');
      await tester.tap(
        find.byKey(const ValueKey('alignment-select-question-question-2')),
      );
      await tester.pump();
      await tester.enterText(
        find.byKey(const ValueKey('alignment-inline-prompt-question-2')),
        'Delivery confidence?',
      );
      await tester.pump();
      expect(changed?.questions.last.prompt, 'Delivery confidence?');
      expect(changed?.questions.first.prompt, 'Team confidence?');

      await tester.tap(
        find.byKey(const ValueKey('alignment-select-question-question-1')),
      );
      await tester.pump();
      expect(changed?.prompt, 'Team confidence?');

      await tester.ensureVisible(
        find.byKey(const ValueKey('alignment-inline-slider')),
      );
      await tester.drag(
        find.byKey(const ValueKey('alignment-inline-slider')),
        const Offset(120, 0),
      );
      await tester.pump();
      expect(changed?.markersByUser['user-1'], isNotNull);
    });
  });

  group('AlignmentScaleInteractionDialog', () {
    testWidgets(
      'moves slider to place user marker, updates average readout, and saves AlignmentScalePayload',
      (tester) async {
        AlignmentScalePayload? result;
        await _pumpDialogHost<AlignmentScalePayload>(
          tester,
          dialogBuilder: () => AlignmentScaleInteractionDialog(
            currentUserId: 'user-7',
            initialPayload: AlignmentScalePayload(
              prompt: 'Ready to ship?',
              minLabel: 'Not Ready',
              maxLabel: 'Ship It',
              markersByUser: const {'peer-1': 0.2},
            ),
          ),
          onResult: (value) => result = value,
        );

        expect(find.text('Average: 20% (1 response)'), findsOneWidget);

        final sliderFinder = find.byKey(const ValueKey('alignment-slider'));
        final sliderBox = tester.getRect(sliderFinder);
        // Tap near the right edge of the slider (~90%)
        await tester.tapAt(
          Offset(sliderBox.left + sliderBox.width * 0.9, sliderBox.center.dy),
        );
        await tester.pumpAndSettle();

        // Verify average readout updated to 2 responses
        expect(
          find.byKey(const ValueKey('alignment-average-readout')),
          findsOneWidget,
        );
        final readout = tester.widget<Text>(
          find.byKey(const ValueKey('alignment-average-readout')),
        );
        expect(readout.data, contains('2 responses'));

        await tester.enterText(
          find.byKey(const ValueKey('alignment-prompt-field')),
          'Release Confidence',
        );

        await tester.tap(find.byKey(const ValueKey('alignment-save')));
        await tester.pumpAndSettle();

        expect(result, isNotNull);
        expect(result!.prompt, 'Release Confidence');
        expect(result!.markersByUser['peer-1'], closeTo(0.2, 0.001));
        expect(result!.markersByUser['user-7'], isNotNull);
        expect(result!.markersByUser['user-7']!, greaterThan(0.7));
      },
    );
  });

  group('Matrix2x2EditorDialog', () {
    testWidgets(
      'updates title, axis labels, and all 4 quadrant labels and saves Matrix2x2Payload',
      (tester) async {
        Matrix2x2Payload? result;
        await _pumpDialogHost<Matrix2x2Payload>(
          tester,
          dialogBuilder: () =>
              Matrix2x2EditorDialog(initialPayload: Matrix2x2Payload()),
          onResult: (value) => result = value,
        );

        await tester.enterText(
          find.byKey(const ValueKey('matrix-title-field')),
          'Risk vs Reward',
        );
        await tester.enterText(
          find.byKey(const ValueKey('matrix-x-axis-field')),
          'Risk',
        );
        await tester.enterText(
          find.byKey(const ValueKey('matrix-y-axis-field')),
          'Reward',
        );
        await tester.enterText(
          find.byKey(const ValueKey('matrix-quadrant-0')),
          'Must Do',
        );
        await tester.enterText(
          find.byKey(const ValueKey('matrix-quadrant-1')),
          'Big Bets',
        );
        await tester.enterText(
          find.byKey(const ValueKey('matrix-quadrant-2')),
          'Low Priority',
        );
        await tester.enterText(
          find.byKey(const ValueKey('matrix-quadrant-3')),
          'Avoid',
        );

        await tester.tap(find.byKey(const ValueKey('matrix-save')));
        await tester.pumpAndSettle();

        expect(result, isNotNull);
        expect(result!.title, 'Risk vs Reward');
        expect(result!.xAxisLabel, 'Risk');
        expect(result!.yAxisLabel, 'Reward');
        expect(result!.quadrantLabels, [
          'Must Do',
          'Big Bets',
          'Low Priority',
          'Avoid',
        ]);
      },
    );
  });

  group('TimelineEditorDialog', () {
    testWidgets(
      'edits title, adds a new item, toggles milestone, and saves updated TimelinePayload',
      (tester) async {
        TimelinePayload? result;
        await _pumpDialogHost<TimelinePayload>(
          tester,
          dialogBuilder: () => TimelineEditorDialog(
            initialPayload: TimelinePayload(
              title: 'Initial Roadmap',
              items: [
                TimelineItem(
                  id: 'phase-1',
                  title: 'Discovery',
                  startFraction: 0.1,
                  endFraction: 0.3,
                  lane: 0,
                ),
              ],
            ),
          ),
          onResult: (value) => result = value,
        );

        await tester.enterText(
          find.byKey(const ValueKey('timeline-title-field')),
          '2027 Launch Plan',
        );

        await tester.tap(find.byKey(const ValueKey('timeline-add-item')));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const ValueKey('timeline-item-title-1')),
          'GA Release',
        );

        final milestoneSwitch = find.byKey(
          const ValueKey('timeline-item-milestone-1'),
        );
        await tester.ensureVisible(milestoneSwitch);
        await tester.tap(milestoneSwitch);
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('timeline-save')));
        await tester.pumpAndSettle();

        expect(result, isNotNull);
        expect(result!.title, '2027 Launch Plan');
        expect(result!.items, hasLength(2));
        expect(result!.items[0].title, 'Discovery');
        expect(result!.items[1].title, 'GA Release');
        expect(result!.items[1].isMilestone, isTrue);
        expect(
          result!.items[1].startFraction,
          closeTo(result!.items[1].endFraction, 0.0001),
        );
      },
    );
  });
}
