import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/domain/tool_registry.dart';
import 'package:varian/features/canvas/presentation/painters/node_painter.dart';
import 'package:varian/features/canvas/state/tool_provider.dart';

void _paintNode(CanvasNode node, {Size size = const Size(800, 600)}) {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder, Offset.zero & size);
  NodePainter.paint(canvas, node);
  final picture = recorder.endRecording();
  picture.dispose();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Matrix2x2Payload', () {
    test('provides expected defaults and round-trips through JSON', () {
      final original = Matrix2x2Payload(
        title: 'Q3 Feature Bets',
        xAxisLabel: 'Engineering Effort',
        yAxisLabel: 'User Value',
        quadrantLabels: const [
          'Ship Now',
          'Plan Carefully',
          'Easy Adds',
          'Skip',
        ],
        quadrantColors: const [
          Color(0xFFD1FAE5),
          Color(0xFFE0E7FF),
          Color(0xFFFEF3C7),
          Color(0xFFFCE7F3),
        ],
        hotspotTargetFrameId: 'frame-1',
      );

      final decoded = NodePayload.fromJson(
        NodeType.matrix2x2,
        original.toJson(),
      );
      expect(decoded, isA<Matrix2x2Payload>());
      final roundTrip = decoded as Matrix2x2Payload;

      expect(roundTrip.title, 'Q3 Feature Bets');
      expect(roundTrip.xAxisLabel, 'Engineering Effort');
      expect(roundTrip.yAxisLabel, 'User Value');
      expect(
        roundTrip.quadrantLabels,
        equals(['Ship Now', 'Plan Carefully', 'Easy Adds', 'Skip']),
      );
      expect(roundTrip.quadrantColors.length, 4);
      expect(
        roundTrip.quadrantColors.map((c) => c.toARGB32()),
        equals(original.quadrantColors.map((c) => c.toARGB32())),
      );
      expect(roundTrip.hotspotTargetFrameId, 'frame-1');
    });

    test('normalizes missing or malformed JSON fields to 4 defaults', () {
      final decoded = Matrix2x2Payload.fromJson({
        'title': 123,
        'quadrantLabels': ['Only One'],
        'quadrantColors': ['not-a-color', 0xFF112233],
      });

      expect(decoded.title, 'Prioritization Matrix');
      expect(decoded.xAxisLabel, 'Effort');
      expect(decoded.yAxisLabel, 'Impact');
      expect(decoded.quadrantLabels.length, 4);
      expect(decoded.quadrantLabels[0], 'Only One');
      expect(decoded.quadrantLabels[1], 'Major Projects');
      expect(decoded.quadrantColors.length, 4);
      expect(decoded.quadrantColors[1].toARGB32(), 0xFF112233);
    });

    test(
      'clone() and copyWith() preserve values and keep independent copies',
      () {
        final original = Matrix2x2Payload();
        final cloned = original.clone();
        final updated = original.copyWith(
          title: 'Updated Matrix',
          xAxisLabel: 'Cost',
        );

        expect(cloned.title, original.title);
        expect(cloned.quadrantLabels, equals(original.quadrantLabels));
        expect(
          identical(cloned.quadrantLabels, original.quadrantLabels),
          isFalse,
        );
        expect(updated.title, 'Updated Matrix');
        expect(updated.xAxisLabel, 'Cost');
        expect(updated.yAxisLabel, 'Impact');
      },
    );

    test('quadrantIndexForPoint maps all 4 quadrants accurately', () {
      const bounds = Rect.fromLTWH(100, 200, 400, 300);
      // Center is (300, 350)
      expect(
        Matrix2x2Payload.quadrantIndexForPoint(bounds, const Offset(150, 250)),
        0, // top-left
      );
      expect(
        Matrix2x2Payload.quadrantIndexForPoint(bounds, const Offset(450, 250)),
        1, // top-right
      );
      expect(
        Matrix2x2Payload.quadrantIndexForPoint(bounds, const Offset(150, 450)),
        2, // bottom-left
      );
      expect(
        Matrix2x2Payload.quadrantIndexForPoint(bounds, const Offset(450, 450)),
        3, // bottom-right
      );
      // Exact center falls into bottom-right (>= center on both axes)
      expect(Matrix2x2Payload.quadrantIndexForPoint(bounds, bounds.center), 3);
    });
  });

  group('TimelineItem & TimelinePayload', () {
    test('TimelineItem clamps fractions to [0.0, 1.0] with end >= start', () {
      final outOfRange = TimelineItem(
        id: 't1',
        title: 'Clamped',
        startFraction: -0.5,
        endFraction: 1.8,
        lane: -3,
      );
      expect(outOfRange.startFraction, 0.0);
      expect(outOfRange.endFraction, 1.0);
      expect(outOfRange.lane, 0);

      final inverted = TimelineItem(
        id: 't2',
        title: 'Inverted',
        startFraction: 0.7,
        endFraction: 0.2,
      );
      expect(inverted.startFraction, 0.7);
      expect(inverted.endFraction, 0.7);

      final nonFinite = TimelineItem(
        id: 't3',
        title: 'NaN',
        startFraction: double.nan,
        endFraction: double.infinity,
      );
      expect(nonFinite.startFraction, 0.0);
      expect(nonFinite.endFraction, 0.0);

      final copied = inverted.copyWith(startFraction: 0.9, endFraction: 0.4);
      expect(copied.startFraction, 0.9);
      expect(copied.endFraction, 0.9);
    });

    test('TimelineItem round-trips through JSON', () {
      final item = TimelineItem(
        id: 'beta',
        title: 'Public Beta',
        startFraction: 0.35,
        endFraction: 0.65,
        lane: 2,
        color: const Color(0xFF7C3AED),
        isMilestone: true,
        dependsOnIds: const ['alpha', 'qa'],
      );

      final decoded = TimelineItem.fromJson(item.toJson());
      expect(decoded.id, 'beta');
      expect(decoded.title, 'Public Beta');
      expect(decoded.startFraction, closeTo(0.35, 1e-9));
      expect(decoded.endFraction, closeTo(0.65, 1e-9));
      expect(decoded.lane, 2);
      expect(decoded.color.toARGB32(), const Color(0xFF7C3AED).toARGB32());
      expect(decoded.isMilestone, isTrue);
      expect(decoded.dependsOnIds, equals(['alpha', 'qa']));
    });

    test('TimelinePayload defaults, JSON round-trip, and clone()', () {
      final starter = TimelinePayload();
      expect(starter.title, 'Project Roadmap');
      expect(starter.periodLabels, equals(['Q1', 'Q2', 'Q3', 'Q4']));
      expect(starter.items.length, 3);
      expect(starter.items.any((i) => i.isMilestone), isTrue);
      expect(starter.items.any((i) => i.dependsOnIds.isNotEmpty), isTrue);

      final decoded = NodePayload.fromJson(NodeType.timeline, starter.toJson());
      expect(decoded, isA<TimelinePayload>());
      final roundTrip = decoded as TimelinePayload;
      expect(roundTrip.title, starter.title);
      expect(roundTrip.periodLabels, equals(starter.periodLabels));
      expect(roundTrip.items.length, starter.items.length);
      expect(roundTrip.items[1].dependsOnIds, equals(['discovery']));

      final cloned = starter.clone();
      expect(cloned.items.length, starter.items.length);
      expect(identical(cloned.items, starter.items), isFalse);
      expect(identical(cloned.items.first, starter.items.first), isFalse);

      // Explicitly empty items list round-trips as empty
      final emptyPayload = TimelinePayload(
        title: 'Blank Roadmap',
        periodLabels: const ['Jan', 'Feb', 'Mar'],
        items: const [],
      );
      final emptyRoundTrip = TimelinePayload.fromJson(emptyPayload.toJson());
      expect(emptyRoundTrip.title, 'Blank Roadmap');
      expect(emptyRoundTrip.periodLabels, equals(['Jan', 'Feb', 'Mar']));
      expect(emptyRoundTrip.items, isEmpty);
    });
  });

  group('NodePainter smoke tests', () {
    test('paints NodeType.matrix2x2 with default and compact bounds', () {
      final node = CanvasNode(
        id: 'matrix-1',
        type: NodeType.matrix2x2,
        x: 0,
        y: 0,
        width: 560,
        height: 440,
        payload: Matrix2x2Payload(),
      );
      expect(() => _paintNode(node), returnsNormally);

      final tinyNode = node.copyWith(width: 40, height: 32);
      expect(() => _paintNode(tinyNode), returnsNormally);
    });

    test(
      'paints NodeType.timeline with bars, milestones, and dependency links',
      () {
        final node = CanvasNode(
          id: 'timeline-1',
          type: NodeType.timeline,
          x: 0,
          y: 0,
          width: 640,
          height: 320,
          payload: TimelinePayload(
            title: '2026 Delivery Plan',
            periodLabels: const ['Q1', 'Q2', 'Q3', 'Q4'],
            items: [
              TimelineItem(
                id: 'a',
                title: 'Research',
                startFraction: 0.05,
                endFraction: 0.25,
                lane: 0,
                color: const Color(0xFF2563EB),
              ),
              TimelineItem(
                id: 'b',
                title: 'Implementation',
                startFraction: 0.28,
                endFraction: 0.7,
                lane: 1,
                color: const Color(0xFF10B981),
                dependsOnIds: const ['a'],
              ),
              TimelineItem(
                id: 'c',
                title: 'GA Launch',
                startFraction: 0.85,
                endFraction: 0.85,
                lane: 2,
                color: const Color(0xFFF59E0B),
                isMilestone: true,
                dependsOnIds: const ['b'],
              ),
            ],
          ),
        );
        expect(() => _paintNode(node), returnsNormally);

        final emptyTimeline = node.copyWith(
          payload: TimelinePayload(items: const []),
        );
        expect(() => _paintNode(emptyTimeline), returnsNormally);

        final tinyTimeline = node.copyWith(width: 48, height: 36);
        expect(() => _paintNode(tinyTimeline), returnsNormally);
      },
    );
  });

  group('Tool registry integration', () {
    test('registers matrix2x2 and timeline under org Structure category', () {
      final matrixDesc = CanvasToolRegistry.byTool(CanvasTool.matrix2x2);
      final timelineDesc = CanvasToolRegistry.byTool(CanvasTool.timeline);

      expect(matrixDesc, isNotNull);
      expect(matrixDesc!.categoryId, 'org');
      expect(matrixDesc.categoryTitle, 'Structure');

      expect(timelineDesc, isNotNull);
      expect(timelineDesc!.categoryId, 'org');
      expect(timelineDesc.categoryTitle, 'Structure');

      expect(
        CanvasToolRegistry.search(
          'quadrant',
        ).any((d) => d.tool == CanvasTool.matrix2x2),
        isTrue,
      );
      expect(
        CanvasToolRegistry.search(
          'roadmap',
        ).any((d) => d.tool == CanvasTool.timeline),
        isTrue,
      );
    });
  });
}
