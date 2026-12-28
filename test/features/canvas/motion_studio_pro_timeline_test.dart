import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/vector_path_payload.dart';
import 'package:varian/features/canvas/domain/motion_timeline_engine.dart';
import 'package:varian/features/canvas/presentation/widgets/motion_timeline_dock.dart';
import 'package:varian/features/canvas/state/motion_timeline_provider.dart';
import 'package:varian/features/media/inline_audio_card_widget.dart';
import 'package:varian/features/media/inline_video_card_widget.dart';

import '../../test_app.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('MotionCubicBezier & MotionSpringParams', () {
    test(
      'MotionCubicBezier accurately evaluates curves and round-trips JSON',
      () {
        expect(MotionCubicBezier.linear.evaluate(0.0), 0.0);
        expect(MotionCubicBezier.linear.evaluate(0.5), closeTo(0.5, 1e-4));
        expect(MotionCubicBezier.linear.evaluate(1.0), 1.0);

        // Ease-in is slower than linear at t=0.5; ease-out is faster than linear.
        expect(MotionCubicBezier.easeIn.evaluate(0.5), lessThan(0.5));
        expect(MotionCubicBezier.easeOut.evaluate(0.5), greaterThan(0.5));

        // Overshoot curve (y2 > 1) exceeds 1.0 mid-flight.
        const overshoot = MotionCubicBezier(0.175, 0.885, 0.32, 1.45);
        expect(overshoot.evaluate(0.65), greaterThan(1.0));
        expect(overshoot.evaluate(1.0), 1.0);

        final decoded = MotionCubicBezier.fromJson(overshoot.toJson());
        expect(decoded, overshoot);
      },
    );

    test(
      'MotionSpringParams evaluates underdamped, critical, and overdamped regimes',
      () {
        const underdamped = MotionSpringParams(
          mass: 1.0,
          stiffness: 240.0,
          damping: 8.0,
        );
        expect(underdamped.evaluate(0.0), 0.0);
        expect(underdamped.evaluate(1.0), 1.0);
        final samples = [
          for (var i = 1; i < 20; i++) underdamped.evaluate(i / 20.0),
        ];
        expect(samples.any((v) => v > 1.02), isTrue);

        // Critically damped (zeta == 1 => c = 2 * sqrt(k * m) = 2 * sqrt(100) = 20)
        const critical = MotionSpringParams(
          mass: 1.0,
          stiffness: 100.0,
          damping: 20.0,
        );
        expect(critical.evaluate(0.3), inInclusiveRange(0.0, 1.0));
        expect(critical.evaluate(0.7), greaterThan(critical.evaluate(0.3)));

        // Overdamped (zeta > 1)
        const overdamped = MotionSpringParams(
          mass: 1.0,
          stiffness: 100.0,
          damping: 40.0,
        );
        expect(overdamped.evaluate(0.4), inInclusiveRange(0.0, 1.0));
        expect(overdamped.evaluate(0.8), greaterThan(overdamped.evaluate(0.4)));

        final decoded = MotionSpringParams.fromJson(underdamped.toJson());
        expect(decoded, underdamped);
      },
    );

    test('MotionEasing.cubicBezier and custom springParams drive sampleAt', () {
      const track = NodeMotionTrack(
        nodeId: 'n1',
        keyframes: [
          MotionKeyframe(timeSeconds: 0.0, dx: 0.0),
          MotionKeyframe(
            timeSeconds: 1.0,
            dx: 100.0,
            easing: MotionEasing.cubicBezier,
            cubicBezier: MotionCubicBezier(0.0, 0.0, 0.2, 1.0),
          ),
        ],
      );
      final mid = track.sampleAt(0.5);
      // Fast ease-out cubic bezier covers well over 50% by t=0.5.
      expect(mid.dx, greaterThan(70.0));
      expect(mid.dx, lessThan(100.0));
    });
  });

  group('Extended MotionKeyframe & MotionTimelineEngine evaluation', () {
    test('compact JSON omits defaults and round-trips all extended fields', () {
      const minimal = MotionKeyframe(timeSeconds: 1.0, dx: 12.0);
      final minJson = minimal.toJson();
      expect(minJson.containsKey('scaleX'), isFalse);
      expect(minJson.containsKey('skewX'), isFalse);
      expect(minJson.containsKey('pivotX'), isFalse);
      expect(minJson.containsKey('fillColorArgb'), isFalse);
      expect(minJson.containsKey('trimStart'), isFalse);
      expect(minJson.containsKey('trimEnd'), isFalse);
      expect(minJson.containsKey('cubicBezier'), isFalse);

      const full = MotionKeyframe(
        timeSeconds: 2.0,
        dx: 24.0,
        dy: -16.0,
        scale: 1.2,
        scaleX: 1.8,
        scaleY: 0.6,
        skewX: 15.0,
        skewY: -10.0,
        pivotX: 0.0,
        pivotY: 1.0,
        rotationDeg: 45.0,
        opacity: 0.75,
        fillColorArgb: 0xFFFF0000,
        strokeColorArgb: 0xFF00FF00,
        cornerRadius: 18.0,
        blurSigma: 6.5,
        trimStart: 0.1,
        trimEnd: 0.85,
        easing: MotionEasing.cubicBezier,
        cubicBezier: MotionCubicBezier(0.2, 0.8, 0.3, 1.1),
        springParams: MotionSpringParams(
          mass: 1.5,
          stiffness: 220.0,
          damping: 14.0,
        ),
      );
      final restored = MotionKeyframe.fromJson(full.toJson());
      expect(restored.scaleX, closeTo(1.8, 0.01));
      expect(restored.scaleY, closeTo(0.6, 0.01));
      expect(restored.skewX, closeTo(15.0, 0.05));
      expect(restored.skewY, closeTo(-10.0, 0.05));
      expect(restored.pivotX, closeTo(0.0, 0.01));
      expect(restored.pivotY, closeTo(1.0, 0.01));
      expect(restored.fillColorArgb, 0xFFFF0000);
      expect(restored.strokeColorArgb, 0xFF00FF00);
      expect(restored.cornerRadius, closeTo(18.0, 0.05));
      expect(restored.blurSigma, closeTo(6.5, 0.05));
      expect(restored.trimStart, closeTo(0.1, 0.005));
      expect(restored.trimEnd, closeTo(0.85, 0.005));
      expect(restored.easing, MotionEasing.cubicBezier);
      expect(restored.cubicBezier, full.cubicBezier);
      expect(restored.springParams, full.springParams);
    });

    test(
      'evaluates non-uniform scale, top-left pivot, color lerp, and cornerRadius on ShapePayload',
      () {
        final base = CanvasNode(
          id: 'shape-pro',
          type: NodeType.rectangle,
          x: 100,
          y: 100,
          width: 100,
          height: 80,
          payload: ShapePayload(
            fill: const Color(0xFFFF0000),
            stroke: const Color(0xFF0000FF),
            cornerRadius: 4.0,
          ),
        );
        const track = NodeMotionTrack(
          nodeId: 'shape-pro',
          keyframes: [
            MotionKeyframe(
              timeSeconds: 0.0,
              scaleX: 1.0,
              scaleY: 1.0,
              pivotX: 0.0,
              pivotY: 0.0,
              fillColorArgb: 0xFFFF0000,
              strokeColorArgb: 0xFF0000FF,
              cornerRadius: 0.0,
            ),
            MotionKeyframe(
              timeSeconds: 2.0,
              scaleX: 3.0,
              scaleY: 1.5,
              pivotX: 0.0,
              pivotY: 0.0,
              fillColorArgb: 0xFF0000FF,
              strokeColorArgb: 0xFF00FF00,
              cornerRadius: 24.0,
              easing: MotionEasing.linear,
            ),
          ],
        );
        final state = MotionTimelineState(
          durationSeconds: 6.0,
          playheadSeconds: 1.0,
          tracks: {'shape-pro': track},
        );

        final out = MotionTimelineEngine.evaluateSingleNode(base, state);
        // At t=1.0: scaleX=2.0, scaleY=1.25 around top-left pivot (100, 100)
        expect(out.width, closeTo(200.0, 0.5));
        expect(out.height, closeTo(100.0, 0.5));
        expect(out.x, closeTo(100.0, 0.5));
        expect(out.y, closeTo(100.0, 0.5));

        final payload = out.payload as ShapePayload;
        expect(payload.cornerRadius, closeTo(12.0, 0.2));
        final expectedFill = Color.lerp(
          const Color(0xFFFF0000),
          const Color(0xFF0000FF),
          0.5,
        )!;
        expect(payload.fill.toARGB32(), expectedFill.toARGB32());
      },
    );

    test(
      'evaluates VectorPathPayload path trimStart..trimEnd, skew, color, and blur',
      () {
        final base = CanvasNode(
          id: 'vec-1',
          type: NodeType.vectorPath,
          x: 0,
          y: 0,
          width: 200,
          height: 100,
          payload: VectorPathPayload(
            points: const [
              BezierPoint(point: Offset(0, 50), type: PointType.corner),
              BezierPoint(point: Offset(200, 50), type: PointType.corner),
            ],
            isClosed: false,
            stroke: const Color(0xFFFFFFFF),
          ),
        );
        const track = NodeMotionTrack(
          nodeId: 'vec-1',
          keyframes: [
            MotionKeyframe(
              timeSeconds: 0.0,
              trimStart: 0.0,
              trimEnd: 0.0,
              blurSigma: 0.0,
              strokeColorArgb: 0xFFFF0000,
            ),
            MotionKeyframe(
              timeSeconds: 2.0,
              trimStart: 0.2,
              trimEnd: 0.8,
              blurSigma: 8.0,
              skewX: 10.0,
              strokeColorArgb: 0xFF00FF00,
              easing: MotionEasing.linear,
            ),
          ],
        );
        final state = MotionTimelineState(
          durationSeconds: 4.0,
          playheadSeconds: 2.0,
          tracks: {'vec-1': track},
        );

        final out = MotionTimelineEngine.evaluateSingleNode(base, state);
        final vec = out.payload as VectorPathPayload;
        expect(vec.isClosed, isFalse);
        expect(vec.points.length, greaterThanOrEqualTo(2));
        // Original line spanned x=0..200; trim [0.2, 0.8] spans x=40..160 (length 120)
        expect(vec.points.first.point.dx, closeTo(40.0, 1.0));
        expect(vec.points.last.point.dx, closeTo(160.0, 1.0));
        expect(vec.stroke.toARGB32(), 0xFF00FF00);
        expect(
          vec.effects.any(
            (e) =>
                e.type == VectorEffectType.blur &&
                (e.blurRadius - 8.0).abs() < 0.1,
          ),
          isTrue,
        );
      },
    );
  });

  group('Audio tracks, state ranges, single-step drag undo, and multi-select', () {
    test(
      'MotionAudioTrack & MotionStateRange JSON round-trip and persistenceSignature',
      () {
        const initial = MotionTimelineState();
        expect(initial.hasPersistedContent, isFalse);

        final state = initial.copyWith(
          audioTracks: const [
            MotionAudioTrack(
              id: 'aud-1',
              name: 'Synth Lead',
              nodeId: 'audio-node-1',
              artifactRef: 'art://audio/1',
              startTime: 0.5,
              durationSeconds: 4.5,
              trimStartSeconds: 0.25,
              volume: 0.8,
              muted: false,
              waveformSamples: [0.2, 0.6, 0.9, 0.4],
              beatMarkers: [1.0, 2.0, 3.0],
            ),
          ],
          stateRanges: const [
            MotionStateRange(
              id: 'st-intro',
              name: 'Intro',
              startSeconds: 0.0,
              endSeconds: 1.5,
              loop: false,
              nextStateId: 'st-idle',
            ),
            MotionStateRange(
              id: 'st-idle',
              name: 'Idle',
              startSeconds: 1.5,
              endSeconds: 3.5,
              loop: true,
            ),
          ],
        );

        expect(state.hasPersistedContent, isTrue);
        expect(
          state.persistenceSignature(),
          isNot(initial.persistenceSignature()),
        );

        final restored = MotionTimelineState.fromJson(state.toJson());
        expect(restored.audioTracks, hasLength(1));
        expect(restored.audioTracks.first.name, 'Synth Lead');
        expect(restored.audioTracks.first.beatMarkers, [1.0, 2.0, 3.0]);
        expect(restored.audioTracks.first.waveformSamples, hasLength(4));
        expect(restored.stateRanges, hasLength(2));
        expect(restored.stateRanges.first.nextStateId, 'st-idle');
        expect(restored.stateRanges.last.loop, isTrue);
      },
    );

    test(
      'single-step drag undo: 10 drag updates collapse into 1 undo step',
      () {
        final container = ProviderContainer();
        addTearDown(container.dispose);
        final notifier = container.read(motionTimelineProvider.notifier);

        notifier.upsertKeyframe(
          'node-a',
          const MotionKeyframe(timeSeconds: 0.0, dx: 0),
        );
        notifier.upsertKeyframe(
          'node-a',
          const MotionKeyframe(timeSeconds: 1.0, dx: 100),
        );

        // Simulate 10 drag updates moving keyframe from 1.0s -> 2.0s.
        notifier.beginGestureEdit();
        var current = 1.0;
        for (var step = 1; step <= 10; step++) {
          final next = 1.0 + step * 0.1;
          notifier.moveKeyframe('node-a', current, next, recordUndo: false);
          current = next;
        }
        notifier.commitGestureEdit();

        expect(
          container
              .read(motionTimelineProvider)
              .tracks['node-a']!
              .keyframes
              .last
              .timeSeconds,
          closeTo(2.0, 0.01),
        );

        // Exactly 1 undo restores the original 1.0s timestamp!
        expect(notifier.undo(), isTrue);
        expect(
          container
              .read(motionTimelineProvider)
              .tracks['node-a']!
              .keyframes
              .last
              .timeSeconds,
          closeTo(1.0, 0.01),
        );

        // Also verify single-step undo on clip trim drags.
        notifier.setTrackClipRange('node-a', startTime: 0.5, endTime: 4.0);
        notifier.beginGestureEdit();
        for (var step = 1; step <= 10; step++) {
          notifier.setTrackClipRange(
            'node-a',
            startTime: 0.5 + step * 0.1,
            recordUndo: false,
          );
        }
        notifier.commitGestureEdit();
        expect(
          container.read(motionTimelineProvider).tracks['node-a']!.startTime,
          closeTo(1.5, 0.01),
        );
        expect(notifier.undo(), isTrue);
        expect(
          container.read(motionTimelineProvider).tracks['node-a']!.startTime,
          closeTo(0.5, 0.01),
        );
      },
    );

    test('multi-select staggerSelectedKeyframes & offsetSelectedKeyframes', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(motionTimelineProvider.notifier);

      notifier.upsertKeyframe(
        'n1',
        const MotionKeyframe(timeSeconds: 1.0, dx: 40),
        ensureInitialKeyframe: false,
      );
      notifier.upsertKeyframe(
        'n2',
        const MotionKeyframe(timeSeconds: 1.0, dx: 80),
        ensureInitialKeyframe: false,
      );
      notifier.upsertKeyframe(
        'n3',
        const MotionKeyframe(timeSeconds: 1.0, dx: 120),
        ensureInitialKeyframe: false,
      );

      notifier.clearMultiSelection();
      notifier.toggleKeyframeInSelection('n1', 1.0);
      notifier.toggleKeyframeInSelection('n2', 1.0);
      notifier.toggleKeyframeInSelection('n3', 1.0);
      expect(
        container.read(motionTimelineProvider).selectedKeyframes,
        hasLength(3),
      );

      notifier.staggerSelectedKeyframes(0.25);
      final afterStagger = container.read(motionTimelineProvider);
      expect(
        afterStagger.tracks['n1']!.keyframes.first.timeSeconds,
        closeTo(1.0, 0.01),
      );
      expect(
        afterStagger.tracks['n2']!.keyframes.first.timeSeconds,
        closeTo(1.25, 0.01),
      );
      expect(
        afterStagger.tracks['n3']!.keyframes.first.timeSeconds,
        closeTo(1.5, 0.01),
      );

      notifier.offsetSelectedKeyframes(0.5);
      final afterOffset = container.read(motionTimelineProvider);
      expect(
        afterOffset.tracks['n1']!.keyframes.first.timeSeconds,
        closeTo(1.5, 0.01),
      );
      expect(
        afterOffset.tracks['n2']!.keyframes.first.timeSeconds,
        closeTo(1.75, 0.01),
      );
      expect(
        afterOffset.tracks['n3']!.keyframes.first.timeSeconds,
        closeTo(2.0, 0.01),
      );

      // Single undo reverts offset cleanly.
      expect(notifier.undo(), isTrue);
      expect(
        container
            .read(motionTimelineProvider)
            .tracks['n3']!
            .keyframes
            .first
            .timeSeconds,
        closeTo(1.5, 0.01),
      );
    });

    test(
      'audio track CRUD, beat markers, and state range chained playback',
      () {
        final container = ProviderContainer();
        addTearDown(container.dispose);
        final notifier = container.read(motionTimelineProvider.notifier);

        notifier.upsertAudioTrack(
          const MotionAudioTrack(id: 'a1', name: 'Beat', durationSeconds: 4.0),
        );
        notifier.addBeatMarker('a1', 1.25);
        notifier.addBeatMarker('a1', 2.5);
        expect(
          container.read(motionTimelineProvider).audioTracks.first.beatMarkers,
          [1.25, 2.5],
        );
        notifier.toggleAudioTrackMute('a1');
        expect(
          container.read(motionTimelineProvider).audioTracks.first.muted,
          isTrue,
        );
        notifier.removeBeatMarker('a1', 1.25);
        expect(
          container.read(motionTimelineProvider).audioTracks.first.beatMarkers,
          [2.5],
        );
        notifier.removeAudioTrack('a1');
        expect(container.read(motionTimelineProvider).audioTracks, isEmpty);

        // State range chaining: intro (0..1s -> idle), idle (1..2s, loop: true)
        notifier.upsertStateRange(
          const MotionStateRange(
            id: 'intro',
            name: 'Intro',
            startSeconds: 0.0,
            endSeconds: 1.0,
            nextStateId: 'idle',
          ),
        );
        notifier.upsertStateRange(
          const MotionStateRange(
            id: 'idle',
            name: 'Idle',
            startSeconds: 1.0,
            endSeconds: 2.0,
            loop: true,
          ),
        );
        notifier.playStateRange('intro');
        expect(
          container.read(motionTimelineProvider).activeStateRangeId,
          'intro',
        );
        expect(container.read(motionTimelineProvider).isPlaying, isTrue);

        notifier.tickPlayback(1.1);
        expect(
          container.read(motionTimelineProvider).activeStateRangeId,
          'idle',
        );
        expect(
          container.read(motionTimelineProvider).playheadSeconds,
          closeTo(1.0, 0.02),
        );

        notifier.tickPlayback(1.3);
        expect(
          container.read(motionTimelineProvider).activeStateRangeId,
          'idle',
        );
        expect(
          container.read(motionTimelineProvider).playheadSeconds,
          closeTo(1.3, 0.02),
        );
      },
    );
  });

  group('MotionTimelineDockStrip Wave 3A widgets', () {
    CanvasNode makeBox() => CanvasNode(
      id: 'hero-box',
      type: NodeType.rectangle,
      name: 'Hero Card',
      x: 100,
      y: 100,
      width: 160,
      height: 100,
      payload: ShapePayload(),
    );

    testWidgets(
      'renders at timelineZoom 3.0 with zero overflow and accurate scroll scrub',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final node = makeBox();
        final container = ProviderContainer();
        addTearDown(container.dispose);
        final notifier = container.read(motionTimelineProvider.notifier);
        notifier.applyPreset(node.id, MotionPreset.fadeSlideUp);
        notifier.setTimelineZoom(3.0);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: testApp(
              Scaffold(
                body: Align(
                  alignment: Alignment.bottomCenter,
                  child: MotionTimelineDockStrip(
                    nodes: [node],
                    selectedNodeIds: {node.id},
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Zero RenderFlex overflow exceptions when zoomed to 3.0x!
        expect(tester.takeException(), isNull);
        expect(
          find.byKey(const ValueKey('motion-timeline-scroll-view')),
          findsOneWidget,
        );

        // Scroll the shared horizontal timeline view and tap ruler to verify scrub accuracy.
        final scrollFinder = find.byKey(
          const ValueKey('motion-timeline-scroll-view'),
        );
        final scrollable = tester.widget<SingleChildScrollView>(scrollFinder);
        scrollable.controller!.jumpTo(400.0);
        await tester.pumpAndSettle();

        final scrubberRect = tester.getRect(scrollFinder);
        await tester.tapAt(
          Offset(scrubberRect.left + 80, scrubberRect.top + 12),
        );
        await tester.pumpAndSettle();
        expect(
          container.read(motionTimelineProvider).playheadSeconds,
          greaterThan(0.5),
        );
      },
    );

    testWidgets(
      'supports Copy/Paste keyframe button, onion-skin stepper, sub-tracks, Graph Editor, and Audio Waveform lane',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final node = makeBox();
        final container = ProviderContainer();
        addTearDown(container.dispose);
        final notifier = container.read(motionTimelineProvider.notifier);
        notifier.applyPreset(node.id, MotionPreset.fadeSlideUp);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: testApp(
              Scaffold(
                body: Align(
                  alignment: Alignment.bottomCenter,
                  child: MotionTimelineDockStrip(
                    nodes: [node],
                    selectedNodeIds: {node.id},
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Copy & Paste keyframe via toolbar buttons
        await tester.tap(
          find.byKey(const ValueKey('motion-keyframe-hero-box-1')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('motion-timeline-copy-kf-btn')),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const ValueKey('motion-timeline-copy-kf-btn')),
        );
        await tester.pumpAndSettle();
        expect(
          container.read(motionTimelineProvider).clipboardKeyframe,
          isNotNull,
        );

        notifier.seekTo(3.2);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('motion-keyframe-paste')),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const ValueKey('motion-keyframe-paste')));
        await tester.pumpAndSettle();
        expect(
          container.read(motionTimelineProvider).tracks[node.id]!.keyframes,
          hasLength(3),
        );

        // 2. Onion-skin frame count stepper (1..5)
        await tester.tap(
          find.byKey(const ValueKey('motion-timeline-onion-toggle')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('motion-timeline-onion-frames-stepper')),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const ValueKey('motion-timeline-onion-frames-inc')),
        );
        await tester.pumpAndSettle();
        expect(container.read(motionTimelineProvider).onionSkinFrames, 3);
        await tester.tap(
          find.byKey(const ValueKey('motion-timeline-onion-frames-dec')),
        );
        await tester.pumpAndSettle();
        expect(container.read(motionTimelineProvider).onionSkinFrames, 2);

        // 3. Expandable per-property sub-tracks
        await tester.tap(
          find.byKey(const ValueKey('motion-layer-expand-hero-box')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('motion-subtrack-hero-box-position')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('motion-subtrack-hero-box-styleTrim')),
          findsOneWidget,
        );

        // 4. Graph Editor toggle + curve canvas + spring sliders
        await tester.tap(
          find.byKey(const ValueKey('motion-graph-editor-toggle')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('motion-graph-editor-panel')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('motion-graph-editor-canvas')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('motion-graph-handle-p1')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('motion-graph-handle-p2')),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const ValueKey('motion-graph-mode-spring')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('motion-graph-spring-stiffness')),
          findsOneWidget,
        );

        // 5. Audio Waveform lane & Beat Marker stamp
        await tester.tap(
          find.byKey(const ValueKey('motion-timeline-add-audio')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('motion-audio-waveform-lane')),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const ValueKey('motion-timeline-stamp-beat')),
        );
        await tester.pumpAndSettle();
        expect(
          container.read(motionTimelineProvider).audioTracks.first.beatMarkers,
          hasLength(1),
        );
        expect(tester.takeException(), isNull);
      },
    );

    test(
      'InlineAudioCardWidget & InlineVideoCardWidget accept external playhead sync params',
      () {
        const audioWidget = InlineAudioCardWidget(
          title: 'Demo Track',
          artist: 'Varian',
          description: 'Synced audio card',
          durationText: '0:06',
          externalPlayheadSeconds: 1.5,
          externalPlaying: true,
        );
        expect(audioWidget.externalPlayheadSeconds, 1.5);
        expect(audioWidget.externalPlaying, isTrue);

        const videoWidget = InlineVideoCardWidget(
          sourcePath: '',
          externalPlayheadSeconds: 2.25,
          externalPlaying: false,
        );
        expect(videoWidget.externalPlayheadSeconds, 2.25);
        expect(videoWidget.externalPlaying, isFalse);
      },
    );
  });
}
