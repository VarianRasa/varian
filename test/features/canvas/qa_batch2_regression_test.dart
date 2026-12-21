import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/domain/motion_clip_exporter.dart';
import 'package:varian/features/canvas/domain/motion_timeline_engine.dart';
import 'package:varian/features/canvas/domain/nodes/node_morpher.dart';
import 'package:varian/features/canvas/presentation/painters/grid_painter.dart';
import 'package:varian/features/canvas/presentation/painters/node_painter.dart';
import 'package:varian/features/canvas/presentation/widgets/column_card_editor_modal.dart';
import 'package:varian/features/canvas/presentation/widgets/sprint34_node_editors.dart';
import 'package:varian/features/drawing_paper/domain/services/drawing_paper_renderer.dart';

void main() {
  group('Batch 2 — 2x2 Matrix Swap Axes', () {
    test('withSwappedAxes transposes axis labels and TL/BR quadrants', () {
      final initial = Matrix2x2Payload(
        xAxisLabel: 'Effort',
        yAxisLabel: 'Impact',
      );
      final swapped = initial.withSwappedAxes();

      expect(swapped.xAxisLabel, 'Impact');
      expect(swapped.yAxisLabel, 'Effort');
      expect(swapped.quadrantLabels[0], 'Thankless Tasks');
      expect(swapped.quadrantLabels[1], 'Major Projects');
      expect(swapped.quadrantLabels[2], 'Fill-Ins');
      expect(swapped.quadrantLabels[3], 'Quick Wins');
      expect(
        swapped.quadrantColors[0],
        Matrix2x2Payload.defaultQuadrantColors[3],
      );
      expect(
        swapped.quadrantColors[3],
        Matrix2x2Payload.defaultQuadrantColors[0],
      );

      // Double swap returns to exact original.
      final roundTrip = swapped.withSwappedAxes();
      expect(roundTrip.xAxisLabel, 'Effort');
      expect(roundTrip.yAxisLabel, 'Impact');
      expect(roundTrip.quadrantLabels, initial.quadrantLabels);
      expect(roundTrip.quadrantColors, initial.quadrantColors);
    });
  });

  group('Batch 2 — Board Variant round-trip preservation', () {
    test(
      'Timeline (5 items + pink milestone) -> 2x2 -> Timeline preserves all metadata',
      () {
        final original = CanvasNode(
          id: 'tl-1',
          type: NodeType.timeline,
          x: 0,
          y: 0,
          width: 520,
          height: 260,
          payload: TimelinePayload(
            title: 'Roadmap',
            items: [
              TimelineItem(
                id: '1',
                title: 'Item 1',
                startFraction: 0.05,
                endFraction: 0.25,
                lane: 0,
              ),
              TimelineItem(
                id: '2',
                title: 'Item 2',
                startFraction: 0.20,
                endFraction: 0.45,
                lane: 1,
              ),
              TimelineItem(
                id: '3',
                title: 'Item 3',
                startFraction: 0.40,
                endFraction: 0.60,
                lane: 0,
              ),
              TimelineItem(
                id: '4',
                title: 'Item 4',
                startFraction: 0.60,
                endFraction: 0.85,
                lane: 2,
              ),
              TimelineItem(
                id: '5',
                title: 'Uji timeline',
                startFraction: 0.15,
                endFraction: 0.15,
                lane: 1,
                color: const Color(0xFFEC4899),
                isMilestone: true,
              ),
            ],
          ),
        );

        final asMatrix = NodeMorpher.morph(original, NodeType.matrix2x2);
        expect(asMatrix.type, NodeType.matrix2x2);

        // Swap axes on matrix, morph back to timeline, then back to matrix.
        final swappedMatrix = asMatrix.copyWith(
          payload: (asMatrix.payload as Matrix2x2Payload).withSwappedAxes(),
        );
        final reloaded = CanvasNode.fromJson(swappedMatrix.toJson());
        final backToTimeline = NodeMorpher.morph(reloaded, NodeType.timeline);
        final tlPayload = backToTimeline.payload as TimelinePayload;
        expect(tlPayload.items, hasLength(5));
        final milestone = tlPayload.items.singleWhere(
          (i) => i.title == 'Uji timeline',
        );
        expect(milestone.isMilestone, isTrue);
        expect(milestone.startFraction, closeTo(0.15, 0.001));
        expect(milestone.color, const Color(0xFFEC4899));

        final backToMatrix = NodeMorpher.morph(
          backToTimeline,
          NodeType.matrix2x2,
        );
        final mxPayload = backToMatrix.payload as Matrix2x2Payload;
        expect(mxPayload.xAxisLabel, 'Impact');
        expect(mxPayload.yAxisLabel, 'Effort');
      },
    );

    test('Timeline -> Table -> Timeline preserves exact spans and colors', () {
      final original = CanvasNode(
        id: 'tl-2',
        type: NodeType.timeline,
        x: 0,
        y: 0,
        width: 520,
        height: 260,
        payload: TimelinePayload(
          items: [
            TimelineItem(
              id: 'm1',
              title: 'Uji timeline',
              startFraction: 0.15,
              endFraction: 0.15,
              lane: 2,
              color: const Color(0xFFEC4899),
              isMilestone: true,
            ),
          ],
        ),
      );

      final asTable = NodeMorpher.morph(original, NodeType.tableGrid);
      final backToTimeline = NodeMorpher.morph(asTable, NodeType.timeline);
      final item = (backToTimeline.payload as TimelinePayload).items.single;
      expect(item.title, 'Uji timeline');
      expect(item.startFraction, closeTo(0.15, 0.001));
      expect(item.endFraction, closeTo(0.15, 0.001));
      expect(item.lane, 2);
      expect(item.color, const Color(0xFFEC4899));
      expect(item.isMilestone, isTrue);
    });
  });

  group('Batch 2 — Poll inline voting', () {
    testWidgets('PollInlineEditor vote buttons toggle vote count', (
      tester,
    ) async {
      var payload = PollPayload(
        question: 'Pick color',
        options: [
          PollOption(id: 'a', label: 'Option A'),
          PollOption(id: 'b', label: 'Option B'),
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.blueprintChromeTheme(Brightness.dark),
          home: StatefulBuilder(
            builder: (context, setState) => Scaffold(
              body: PollInlineEditor(
                payload: payload,
                currentUserId: 'user-1',
                onChanged: (next) => setState(() => payload = next),
                onSave: () {},
                onCancel: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('poll-inline-vote-a')));
      await tester.pump();
      expect(payload.options.first.voterIds, contains('user-1'));
      expect(find.text('1'), findsOneWidget);
    });
  });

  group('Batch 2 — Column card detail commit on Save', () {
    testWidgets(
      'Footer Save commits edited card title without clicking Save details',
      (tester) async {
        CanvasNode? updated;
        final node = CanvasNode(
          id: 'col-1',
          type: NodeType.columnContainer,
          x: 0,
          y: 0,
          width: 340,
          height: 480,
          payload: ColumnPayload(
            cards: const [ColumnCardItem(id: 'c4', title: 'Task 4')],
          ),
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.blueprintChromeTheme(Brightness.dark),
            home: Scaffold(
              body: ColumnCardEditorModal(
                node: node,
                embedded: true,
                onCancel: () {},
                onUpdate: (n) => updated = n,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Open edit details on Task 4.
        final editIcon = find.byTooltip('Edit Card Detail').first;
        await tester.tap(editIcon);
        await tester.pumpAndSettle();

        final titleField = find.byWidgetPredicate(
          (w) => w is EditableText && w.controller.text == 'Task 4',
        );
        expect(titleField, findsOneWidget);
        await tester.enterText(titleField, 'Uji kolom');
        await tester.pump();

        await tester.tap(find.text('Save').last);
        await tester.pumpAndSettle();

        expect(updated, isNotNull);
        final savedPayload = updated!.payload as ColumnPayload;
        expect(savedPayload.cards.single.title, 'Uji kolom');
      },
    );
  });

  group('Batch 2 — Small sticky note clipping', () {
    test(
      '92x46 sticky note does not paint text below its bottom edge',
      () async {
        final sticky = CanvasNode(
          id: 's1',
          type: NodeType.stickyNote,
          x: 0,
          y: 0,
          width: 92,
          height: 46,
          payload: StickyNotePayload(
            text: 'Uji: Kucing tidur di sofa.',
            backgroundColor: const Color(0xFFFEF08A),
            textColor: const Color(0xFF0F172A),
            fontSize: 16,
          ),
        );

        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder);
        NodePainter.paint(
          canvas,
          sticky,
          renderTokens: CanvasRenderTokens.light,
        );
        final image = await recorder.endRecording().toImage(120, 120);
        final bytes = (await image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        ))!;

        var darkPixelsBelowSticky = 0;
        for (var y = 52; y < 120; y++) {
          for (var x = 0; x < 120; x++) {
            final i = (y * 120 + x) * 4;
            final r = bytes.getUint8(i);
            final g = bytes.getUint8(i + 1);
            final b = bytes.getUint8(i + 2);
            final a = bytes.getUint8(i + 3);
            if (a > 200 && r < 40 && g < 40 && b < 60) {
              darkPixelsBelowSticky++;
            }
          }
        }
        expect(darkPixelsBelowSticky, 0);
      },
    );
  });

  group('Batch 2 — Motion GIF cancel & progress', () {
    test(
      'renderAnimatedGifBytes stops immediately when isCancelled is true',
      () async {
        final bytes = await MotionClipExporter.renderAnimatedGifBytes(
          baseNodes: [
            CanvasNode(
              id: 'r1',
              type: NodeType.rectangle,
              x: 0,
              y: 0,
              width: 80,
              height: 60,
              payload: ShapePayload(fill: const Color(0xFF3B82F6)),
            ),
          ],
          edges: const [],
          timeline: const MotionTimelineState(durationSeconds: 2.0),
          isCancelled: () => true,
        );
        expect(bytes, isEmpty);
      },
    );
  });

  group('Batch 2 — Drawing Paper PNG export', () {
    test(
      'DrawingPaperRenderer.renderPng returns non-empty PNG bytes',
      () async {
        final payload = DrawingPaperPayload();
        final bytes = await DrawingPaperRenderer.renderPng(
          payload,
          maxDimension: 256,
        );
        expect(bytes, isNotNull);
        expect(bytes!.length, greaterThan(100));
        // PNG magic bytes: 0x89 0x50 0x4E 0x47
        expect(bytes.sublist(0, 4), [0x89, 0x50, 0x4E, 0x47]);
      },
    );
  });
}
