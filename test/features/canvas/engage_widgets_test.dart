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

  group('PollPayload', () {
    test('provides defaults and round-trips through JSON', () {
      final defaults = PollPayload();
      expect(defaults.question, 'Team Poll');
      expect(defaults.options.length, 3);
      expect(defaults.isAnonymous, isFalse);
      expect(defaults.allowMultiple, isFalse);
      expect(defaults.totalVotes, 0);

      final custom = PollPayload(
        question: 'Sprint retrospective focus?',
        options: [
          PollOption(id: 'o1', label: 'Velocity', voterIds: const ['u1', 'u2']),
          PollOption(id: 'o2', label: 'Quality', voterIds: const ['u3']),
        ],
        isAnonymous: true,
        allowMultiple: true,
        hotspotTargetFrameId: 'frame-poll',
      );

      final decoded = NodePayload.fromJson(NodeType.poll, custom.toJson());
      expect(decoded, isA<PollPayload>());
      final roundTrip = decoded as PollPayload;

      expect(roundTrip.question, 'Sprint retrospective focus?');
      expect(roundTrip.options.length, 2);
      expect(roundTrip.options[0].id, 'o1');
      expect(roundTrip.options[0].label, 'Velocity');
      expect(roundTrip.options[0].voterIds, equals(['u1', 'u2']));
      expect(roundTrip.options[1].voterIds, equals(['u3']));
      expect(roundTrip.isAnonymous, isTrue);
      expect(roundTrip.allowMultiple, isTrue);
      expect(roundTrip.totalVotes, 3);
      expect(roundTrip.hotspotTargetFrameId, 'frame-poll');
    });

    test('clone() creates independent copies of options and voter lists', () {
      final original = PollPayload(
        options: [
          PollOption(id: 'a', label: 'Alpha', voterIds: const ['u1']),
          PollOption(id: 'b', label: 'Beta'),
        ],
      );
      final cloned = original.clone();

      expect(cloned.question, original.question);
      expect(cloned.options.length, 2);
      expect(cloned.options[0].voterIds, equals(['u1']));
      expect(identical(cloned.options, original.options), isFalse);
      expect(
        identical(cloned.options[0].voterIds, original.options[0].voterIds),
        isFalse,
      );
    });

    test('withVote enforces single-choice switching and toggle-off', () {
      final initial = PollPayload(allowMultiple: false);

      final votedA = initial.withVote('opt-1', 'alice');
      expect(initial.totalVotes, 0); // original remains immutable
      expect(votedA.totalVotes, 1);
      expect(votedA.options[0].voterIds, equals(['alice']));

      // Switching to opt-2 removes alice from opt-1
      final switchedB = votedA.withVote('opt-2', 'alice');
      expect(switchedB.totalVotes, 1);
      expect(switchedB.options[0].voterIds, isEmpty);
      expect(switchedB.options[1].voterIds, equals(['alice']));

      // Second user votes for opt-2
      final bobVotedB = switchedB.withVote('opt-2', 'bob');
      expect(bobVotedB.totalVotes, 2);
      expect(bobVotedB.options[1].voterIds, equals(['alice', 'bob']));

      // Clicking same option again toggles alice off
      final toggledOff = bobVotedB.withVote('opt-2', 'alice');
      expect(toggledOff.totalVotes, 1);
      expect(toggledOff.options[1].voterIds, equals(['bob']));
    });

    test('withVote supports multi-choice toggling across options', () {
      final initial = PollPayload(allowMultiple: true);

      final v1 = initial.withVote('opt-1', 'alice');
      final v2 = v1.withVote('opt-2', 'alice');
      expect(v2.totalVotes, 2);
      expect(v2.options[0].voterIds, equals(['alice']));
      expect(v2.options[1].voterIds, equals(['alice']));

      final v3 = v2.withVote('opt-1', 'alice');
      expect(v3.totalVotes, 1);
      expect(v3.options[0].voterIds, isEmpty);
      expect(v3.options[1].voterIds, equals(['alice']));
    });
  });

  group('AlignmentScalePayload', () {
    test('provides defaults and round-trips through JSON', () {
      final defaults = AlignmentScalePayload();
      expect(defaults.title, 'Alignment Scale');
      expect(defaults.prompt, 'How aligned are we?');
      expect(defaults.minLabel, 'Strongly Disagree');
      expect(defaults.maxLabel, 'Strongly Agree');
      expect(defaults.markersByUser, isEmpty);
      expect(defaults.averagePosition, isNull);

      final custom = AlignmentScalePayload(
        title: 'Q4 Alignment',
        prompt: 'Confidence in Q4 launch?',
        minLabel: 'Low',
        maxLabel: 'High',
        markersByUser: const {'u1': 0.25, 'u2': 0.75},
        hotspotTargetFrameId: 'frame-align',
      );

      final decoded = NodePayload.fromJson(
        NodeType.alignmentScale,
        custom.toJson(),
      );
      expect(decoded, isA<AlignmentScalePayload>());
      final roundTrip = decoded as AlignmentScalePayload;

      expect(roundTrip.title, 'Q4 Alignment');
      expect(roundTrip.prompt, 'Confidence in Q4 launch?');
      expect(roundTrip.minLabel, 'Low');
      expect(roundTrip.maxLabel, 'High');
      expect(roundTrip.markersByUser, equals({'u1': 0.25, 'u2': 0.75}));
      expect(roundTrip.averagePosition, closeTo(0.5, 1e-9));
      expect(roundTrip.hotspotTargetFrameId, 'frame-align');
    });

    test('clamps markers to [0.0, 1.0] and computes averagePosition', () {
      final initial = AlignmentScalePayload();
      final p1 = initial.withMarker('alice', -0.4);
      final p2 = p1.withMarker('bob', 1.8);
      final p3 = p2.withMarker('carol', 0.5);

      expect(initial.markersByUser, isEmpty);
      expect(p3.markersByUser['alice'], 0.0);
      expect(p3.markersByUser['bob'], 1.0);
      expect(p3.markersByUser['carol'], 0.5);
      expect(p3.averagePosition, closeTo(0.5, 1e-9));

      // Updating existing user replaces their marker
      final p4 = p3.withMarker('alice', 0.9);
      expect(p4.markersByUser['alice'], 0.9);
      expect(p4.averagePosition, closeTo((0.9 + 1.0 + 0.5) / 3, 1e-9));

      // Non-finite values are clamped safely to 0.5
      final pNaN = p4.withMarker('dave', double.nan);
      expect(pNaN.markersByUser['dave'], 0.5);
    });

    test('supports adding and removing independent scale questions', () {
      final first = AlignmentScalePayload(
        prompt: 'Team confidence?',
      ).withMarker('alice', 0.25);
      final multi = first.addQuestion(
        id: 'q2',
        prompt: 'Delivery confidence?',
        minLabel: 'Low',
        maxLabel: 'High',
      );

      expect(multi.questions, hasLength(2));
      expect(multi.activeQuestionId, 'q2');
      expect(multi.prompt, 'Delivery confidence?');
      expect(multi.markersByUser, isEmpty);
      expect(
        multi.setActiveQuestion('question-1').markersByUser['alice'],
        0.25,
      );

      final roundTrip = AlignmentScalePayload.fromJson(multi.toJson());
      expect(roundTrip.questions, hasLength(2));
      expect(roundTrip.activeQuestionId, 'q2');
      expect(
        roundTrip.setActiveQuestion('question-1').markersByUser['alice'],
        0.25,
      );
      expect(roundTrip.removeQuestion('q2').questions, hasLength(1));
    });

    test('clone() produces an independent copy', () {
      final original = AlignmentScalePayload(markersByUser: const {'u1': 0.6});
      final cloned = original.clone();
      expect(cloned.markersByUser, equals(original.markersByUser));
      expect(identical(cloned.markersByUser, original.markersByUser), isFalse);
    });
  });

  group('SpinnerWheelPayload', () {
    test('provides defaults and round-trips through JSON', () {
      final defaults = SpinnerWheelPayload();
      expect(defaults.title, 'Spinner Wheel');
      expect(defaults.segments.length, 6);
      expect(defaults.selectedIndex, isNull);
      expect(defaults.spinAngleRadians, 0.0);

      final custom = SpinnerWheelPayload(
        title: 'Standup Leader',
        segments: const ['Alice', 'Bob', 'Carol', 'Dave'],
        selectedIndex: 2,
        spinAngleRadians: 3.14,
        hotspotTargetFrameId: 'frame-spin',
      );

      final decoded = NodePayload.fromJson(
        NodeType.spinnerWheel,
        custom.toJson(),
      );
      expect(decoded, isA<SpinnerWheelPayload>());
      final roundTrip = decoded as SpinnerWheelPayload;

      expect(roundTrip.title, 'Standup Leader');
      expect(roundTrip.segments, equals(['Alice', 'Bob', 'Carol', 'Dave']));
      expect(roundTrip.selectedIndex, 2);
      expect(roundTrip.spinAngleRadians, closeTo(3.14, 1e-9));
      expect(roundTrip.hotspotTargetFrameId, 'frame-spin');
    });

    test('spinDeterministic returns deterministic valid selectedIndex', () {
      final wheel = SpinnerWheelPayload(
        segments: const ['Red', 'Blue', 'Green', 'Yellow', 'Purple'],
      );

      final runA1 = wheel.spinDeterministic(42);
      final runA2 = wheel.spinDeterministic(42);

      expect(runA1.selectedIndex, isNotNull);
      expect(
        runA1.selectedIndex,
        inInclusiveRange(0, wheel.segments.length - 1),
      );
      expect(runA1.selectedIndex, equals(runA2.selectedIndex));
      expect(runA1.spinAngleRadians, equals(runA2.spinAngleRadians));
      expect(runA1.spinAngleRadians.isFinite, isTrue);

      // Original remains unchanged
      expect(wheel.selectedIndex, isNull);
    });

    test('clone() produces an independent copy', () {
      final original = SpinnerWheelPayload(
        segments: const ['One', 'Two'],
        selectedIndex: 1,
      );
      final cloned = original.clone();
      expect(cloned.segments, equals(original.segments));
      expect(cloned.selectedIndex, 1);
      expect(identical(cloned.segments, original.segments), isFalse);
    });
  });

  group('Engage Widgets Tool Registry', () {
    test('registers poll, alignmentScale, and spinnerWheel in collab', () {
      for (final tool in const [
        CanvasTool.poll,
        CanvasTool.alignmentScale,
        CanvasTool.spinnerWheel,
      ]) {
        final descriptor = CanvasToolRegistry.byTool(tool);
        expect(descriptor, isNotNull);
        expect(descriptor!.categoryId, 'collab');
        expect(descriptor.categoryTitle, 'Feedback');
      }
    });
  });

  group('NodePainter engage widgets smoke tests', () {
    test('paints poll node with and without votes without throwing', () {
      final emptyPoll = CanvasNode(
        id: 'poll-empty',
        type: NodeType.poll,
        x: 0,
        y: 0,
        width: 340,
        height: 260,
        payload: PollPayload(),
      );
      expect(() => _paintNode(emptyPoll), returnsNormally);

      final votedPoll = CanvasNode(
        id: 'poll-voted',
        type: NodeType.poll,
        x: 0,
        y: 0,
        width: 340,
        height: 260,
        payload: PollPayload(
          question: 'Pick a release date',
          options: [
            PollOption(id: 'o1', label: 'Friday', voterIds: const ['u1', 'u2']),
            PollOption(id: 'o2', label: 'Monday', voterIds: const ['u3']),
            PollOption(id: 'o3', label: 'Next Sprint'),
          ],
        ),
      );
      expect(() => _paintNode(votedPoll), returnsNormally);
    });

    test(
      'paints alignmentScale node with and without markers without throwing',
      () {
        final emptyScale = CanvasNode(
          id: 'align-empty',
          type: NodeType.alignmentScale,
          x: 0,
          y: 0,
          width: 420,
          height: 180,
          payload: AlignmentScalePayload(),
        );
        expect(() => _paintNode(emptyScale), returnsNormally);

        final populatedScale = CanvasNode(
          id: 'align-populated',
          type: NodeType.alignmentScale,
          x: 0,
          y: 0,
          width: 420,
          height: 180,
          payload: AlignmentScalePayload(
            markersByUser: const {'u1': 0.2, 'u2': 0.75, 'u3': 0.9},
          ),
        );
        expect(() => _paintNode(populatedScale), returnsNormally);

        final multiScale = CanvasNode(
          id: 'align-multi',
          type: NodeType.alignmentScale,
          x: 0,
          y: 0,
          width: 420,
          height: 260,
          payload: populatedScale.payload is AlignmentScalePayload
              ? (populatedScale.payload as AlignmentScalePayload).addQuestion(
                  id: 'q2',
                  prompt: 'How prepared are we?',
                  minLabel: 'Not yet',
                  maxLabel: 'Ready',
                )
              : AlignmentScalePayload(),
        );
        expect(() => _paintNode(multiScale), returnsNormally);
      },
    );

    test('paints spinnerWheel node before and after spin without throwing', () {
      final idleWheel = CanvasNode(
        id: 'spin-idle',
        type: NodeType.spinnerWheel,
        x: 0,
        y: 0,
        width: 320,
        height: 360,
        payload: SpinnerWheelPayload(),
      );
      expect(() => _paintNode(idleWheel), returnsNormally);

      final spunWheel = CanvasNode(
        id: 'spin-winner',
        type: NodeType.spinnerWheel,
        x: 0,
        y: 0,
        width: 320,
        height: 360,
        payload: SpinnerWheelPayload().spinDeterministic(12345),
      );
      expect(() => _paintNode(spunWheel), returnsNormally);
    });
  });
}
