import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/domain/motion_clip_exporter.dart';
import 'package:varian/features/canvas/domain/motion_timeline_engine.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_services.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_surface.dart';
import 'package:varian/features/canvas/presentation/widgets/motion_export_dialog.dart';
import 'package:varian/features/canvas/presentation/widgets/upcoming_studio_views.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/motion_timeline_provider.dart';
import 'package:varian/features/canvas/state/selection_provider.dart';
import 'package:varian/features/canvas/state/workspace_studio_provider.dart';

import '../../test_app.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('MotionTimelineEngine & MotionTimelineNotifier', () {
    test(
      'interpolates position, scale, rotation, and opacity between keyframes',
      () {
        final baseNode = CanvasNode(
          id: 'box-1',
          type: NodeType.rectangle,
          x: 100,
          y: 100,
          width: 120,
          height: 80,
          payload: ShapePayload(),
        );
        const track = NodeMotionTrack(
          nodeId: 'box-1',
          keyframes: [
            MotionKeyframe(
              timeSeconds: 0.0,
              dx: 0,
              dy: 0,
              scale: 1.0,
              rotationDeg: 0,
              opacity: 0.2,
            ),
            MotionKeyframe(
              timeSeconds: 2.0,
              dx: 200,
              dy: 100,
              scale: 1.5,
              rotationDeg: 90,
              opacity: 1.0,
              easing: MotionEasing.linear,
            ),
          ],
        );
        final state = MotionTimelineState(
          durationSeconds: 6.0,
          playheadSeconds: 1.0,
          tracks: {'box-1': track},
        );

        final animated = MotionTimelineEngine.evaluateNodes([baseNode], state);
        expect(animated.length, 1);
        final evaluated = animated.first;
        // Midpoint at 1.0s with linear easing: dx=100, dy=50, scale=1.25
        expect(
          evaluated.bounds.center.dx,
          closeTo(baseNode.bounds.center.dx + 100, 0.5),
        );
        expect(
          evaluated.bounds.center.dy,
          closeTo(baseNode.bounds.center.dy + 50, 0.5),
        );
        expect(evaluated.width, closeTo(120 * 1.25, 0.5));
        expect(evaluated.rotation, closeTo(45 * math.pi / 180.0, 0.01));
        expect(evaluated.opacity, closeTo(0.6, 0.02));
      },
    );

    test(
      'recordDeltaFromBase auto-seeds 0s identity keyframe and captures transform delta',
      () {
        final container = ProviderContainer();
        addTearDown(container.dispose);
        final notifier = container.read(motionTimelineProvider.notifier);
        notifier.seekTo(1.5);
        final base = CanvasNode(
          id: 'shape-1',
          type: NodeType.ellipse,
          x: 200,
          y: 200,
          width: 100,
          height: 100,
          payload: ShapePayload(),
        );
        final moved = base.copyWith(x: 340, y: 260, width: 150, height: 150);
        notifier.recordDeltaFromBase(base, moved);

        final track = container.read(motionTimelineProvider).tracks['shape-1']!;
        expect(track.keyframes.length, 2);
        expect(track.keyframes.first.timeSeconds, 0.0);
        expect(track.keyframes.last.timeSeconds, 1.5);
        expect(track.keyframes.last.dx, closeTo(165.0, 0.5));
        expect(track.keyframes.last.dy, closeTo(85.0, 0.5));
        expect(track.keyframes.last.scale, closeTo(1.5, 0.01));
      },
    );

    test(
      'tickPlayback wraps when looping and pauses at end when loop is off',
      () {
        final container = ProviderContainer();
        addTearDown(container.dispose);
        final notifier = container.read(motionTimelineProvider.notifier);
        notifier.setDuration(3.0);
        notifier.togglePlay();
        notifier.tickPlayback(3.4);
        expect(container.read(motionTimelineProvider).isPlaying, isTrue);
        expect(
          container.read(motionTimelineProvider).playheadSeconds,
          closeTo(0.4, 0.01),
        );

        notifier.toggleLoop();
        notifier.tickPlayback(2.8);
        expect(container.read(motionTimelineProvider).isPlaying, isFalse);
        expect(
          container.read(motionTimelineProvider).playheadSeconds,
          closeTo(3.0, 0.01),
        );
      },
    );

    test(
      'supports clip in/out visibility, cel mode auto-clipping, step easing, solo/mute, undo/redo, and JSON persistence',
      () {
        final container = ProviderContainer();
        addTearDown(container.dispose);
        final notifier = container.read(motionTimelineProvider.notifier);

        final nodeA = CanvasNode(
          id: 'cel-1',
          type: NodeType.drawing,
          x: 50,
          y: 50,
          width: 80,
          height: 80,
          payload: ShapePayload(),
        );
        final nodeB = CanvasNode(
          id: 'cel-2',
          type: NodeType.rectangle,
          x: 200,
          y: 100,
          width: 100,
          height: 60,
          payload: ShapePayload(),
        );

        // Cel mode enables onion skin and clips newly drawn nodes to frame window.
        notifier.seekTo(1.0);
        notifier.toggleCelMode();
        expect(container.read(motionTimelineProvider).celModeEnabled, isTrue);
        expect(container.read(motionTimelineProvider).onionSkinEnabled, isTrue);

        notifier.registerNewNodeAtPlayhead(nodeA.id);
        final stateAfterCel = container.read(motionTimelineProvider);
        expect(stateAfterCel.tracks[nodeA.id]?.startTime, closeTo(1.0, 0.01));
        expect(stateAfterCel.tracks[nodeA.id]?.endTime, greaterThan(1.0));

        // Node A is hidden before 1.0s, visible at 1.02s, and hidden after endTime.
        expect(
          MotionTimelineEngine.evaluateNodes(
            [nodeA],
            stateAfterCel,
            overrideTimeSeconds: 0.5,
          ).first.visible,
          isFalse,
        );
        expect(
          MotionTimelineEngine.evaluateNodes(
            [nodeA],
            stateAfterCel,
            overrideTimeSeconds: 1.02,
          ).first.visible,
          isTrue,
        );
        expect(
          MotionTimelineEngine.evaluateNodes(
            [nodeA],
            stateAfterCel,
            overrideTimeSeconds: 2.0,
          ).first.visible,
          isFalse,
        );

        // Step/Hold easing holds pose until next keyframe.
        notifier.upsertKeyframe(
          nodeB.id,
          const MotionKeyframe(timeSeconds: 0.0, dx: 0),
        );
        notifier.upsertKeyframe(
          nodeB.id,
          const MotionKeyframe(
            timeSeconds: 2.0,
            dx: 120,
            easing: MotionEasing.step,
          ),
        );
        final holdMid = MotionTimelineEngine.evaluateSingleNode(
          nodeB,
          container.read(motionTimelineProvider),
          overrideTimeSeconds: 1.5,
        );
        expect(holdMid.x, closeTo(nodeB.x, 0.01));
        final holdEnd = MotionTimelineEngine.evaluateSingleNode(
          nodeB,
          container.read(motionTimelineProvider),
          overrideTimeSeconds: 2.0,
        );
        expect(holdEnd.x, closeTo(nodeB.x + 120, 0.5));

        // Motion paths compute trajectory samples for moving nodes.
        final paths = MotionTimelineEngine.computeMotionPaths(
          [nodeA, nodeB],
          container.read(motionTimelineProvider),
          selectedNodeIds: {nodeB.id},
        );
        expect(paths, hasLength(1));
        expect(paths.first.nodeId, nodeB.id);
        expect(paths.first.selected, isTrue);
        expect(paths.first.keyframePoints, hasLength(2));

        // Undo & Redo work cleanly.
        expect(notifier.canUndo, isTrue);
        notifier.moveKeyframe(nodeB.id, 2.0, 2.5);
        expect(
          container
              .read(motionTimelineProvider)
              .tracks[nodeB.id]!
              .keyframes
              .last
              .timeSeconds,
          closeTo(2.5, 0.01),
        );
        expect(notifier.undo(), isTrue);
        expect(
          container
              .read(motionTimelineProvider)
              .tracks[nodeB.id]!
              .keyframes
              .last
              .timeSeconds,
          closeTo(2.0, 0.01),
        );
        expect(notifier.redo(), isTrue);
        expect(
          container
              .read(motionTimelineProvider)
              .tracks[nodeB.id]!
              .keyframes
              .last
              .timeSeconds,
          closeTo(2.5, 0.01),
        );

        // Mute disables evaluation; Solo isolates track.
        notifier.toggleTrackMute(nodeB.id);
        expect(
          MotionTimelineEngine.evaluateSingleNode(
            nodeB,
            container.read(motionTimelineProvider),
            overrideTimeSeconds: 2.5,
          ).x,
          closeTo(nodeB.x, 0.01),
        );
        notifier.toggleTrackMute(nodeB.id);

        // Full JSON round-trip persistence.
        final savedJson = container.read(motionTimelineProvider).toJson();
        final restored = MotionTimelineState.fromJson(savedJson);
        expect(restored.tracks.keys, containsAll([nodeA.id, nodeB.id]));
        expect(restored.celModeEnabled, isTrue);
        expect(restored.onionSkinEnabled, isTrue);
        expect(
          restored.tracks[nodeB.id]!.keyframes.last.easing,
          MotionEasing.step,
        );
      },
    );

    test('renders valid PNG frame sequence ZIP bytes', () async {
      final baseNode = CanvasNode(
        id: 'rect-zip',
        type: NodeType.rectangle,
        x: 20,
        y: 20,
        width: 100,
        height: 60,
        payload: ShapePayload(fill: const Color(0xFF0F172A)),
      );
      final timeline = MotionTimelineState(
        durationSeconds: 0.5,
        tracks: {
          'rect-zip': MotionTimelineEngine.buildPresetTrack(
            'rect-zip',
            MotionPreset.fadeSlideUp,
            durationSeconds: 0.5,
          ),
        },
      );
      final zipBytes = await MotionClipExporter.renderPngSequenceZipBytes(
        baseNodes: [baseNode],
        edges: const [],
        timeline: timeline,
        exportFps: 4,
        maxWidth: 160,
        maxHeight: 120,
      );
      // ZIP local file header magic: PK\x03\x04
      expect(zipBytes.length, greaterThan(64));
      expect(zipBytes[0], 0x50);
      expect(zipBytes[1], 0x4B);
    });
  });

  group('MotionClipExporter', () {
    test('renders valid looping GIF bytes across keyframes', () async {
      final baseNode = CanvasNode(
        id: 'rect-gif',
        type: NodeType.rectangle,
        x: 40,
        y: 40,
        width: 160,
        height: 90,
        payload: ShapePayload(
          label: 'Motion',
          fill: const Color(0xFF2563EB),
          stroke: const Color(0xFF93C5FD),
        ),
      );
      final timeline = MotionTimelineState(
        durationSeconds: 1.0,
        tracks: {
          'rect-gif': MotionTimelineEngine.buildPresetTrack(
            'rect-gif',
            MotionPreset.driftHorizontal,
            durationSeconds: 1.0,
          ),
        },
      );

      final bounds = MotionClipExporter.computeAnimatedSceneBounds([
        baseNode,
      ], timeline);
      expect(bounds.width, greaterThan(baseNode.width));

      final bytes = await MotionClipExporter.renderAnimatedGifBytes(
        baseNodes: [baseNode],
        edges: const [],
        timeline: timeline,
        exportFps: 4,
        maxWidth: 240,
        maxHeight: 160,
      );
      expect(bytes.length, greaterThan(100));
      // GIF89a magic signature
      expect(String.fromCharCodes(bytes.take(3)), 'GIF');
    });
  });

  group('MotionTimelineDockStrip & CanvasEditorSurface integration', () {
    testWidgets(
      'applies preset, stamps keyframe, toggles record/loop, exports GIF, and ticks playback',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final node = CanvasNode(
          id: 'motion-box',
          type: NodeType.rectangle,
          name: 'Hero Card',
          x: 100,
          y: 100,
          width: 180,
          height: 110,
          payload: ShapePayload(),
        );
        final container = ProviderContainer();
        addTearDown(container.dispose);

        var exported = 0;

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
                    onExportGif: () => exported++,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Apply one-click Fade Up preset to selected node
        await tester.tap(
          find.byKey(const ValueKey('motion-timeline-preset-chip')),
        );
        await tester.pumpAndSettle();
        expect(
          container
              .read(motionTimelineProvider)
              .tracks[node.id]
              ?.keyframes
              .length,
          2,
        );
        expect(
          find.byKey(const ValueKey('motion-keyframe-motion-box-0')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('motion-keyframe-motion-box-1')),
          findsOneWidget,
        );

        // Seek by tapping second keyframe diamond -> moves playhead to 1.8s
        await tester.tap(
          find.byKey(const ValueKey('motion-keyframe-motion-box-1')),
        );
        await tester.pumpAndSettle();
        expect(
          container.read(motionTimelineProvider).playheadSeconds,
          closeTo(1.8, 0.05),
        );

        // Cycle duration 6s -> 12s -> 3s
        await tester.tap(
          find.byKey(const ValueKey('motion-timeline-duration-chip')),
        );
        await tester.pumpAndSettle();
        expect(container.read(motionTimelineProvider).durationSeconds, 12.0);

        // Toggle Record mode
        await tester.tap(
          find.byKey(const ValueKey('motion-timeline-record-toggle')),
        );
        await tester.pumpAndSettle();
        expect(container.read(motionTimelineProvider).isRecording, isTrue);

        // Toggle Playback and verify playhead advances across ticks
        await tester.tap(
          find.byKey(const ValueKey('motion-timeline-play-toggle')),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 120));
        expect(container.read(motionTimelineProvider).isPlaying, isTrue);
        expect(
          container.read(motionTimelineProvider).playheadSeconds,
          greaterThan(1.8),
        );

        // Stop playback before pumpAndSettle
        await tester.tap(
          find.byKey(const ValueKey('motion-timeline-play-toggle')),
        );
        await tester.pumpAndSettle();

        // Tap Export button
        await tester.tap(
          find.byKey(const ValueKey('motion-timeline-export-gif')),
        );
        await tester.pumpAndSettle();
        expect(exported, 1);

        // Selected keyframe inspector allows changing easing and deleting keyframe
        await tester.tap(
          find.byKey(const ValueKey('motion-keyframe-motion-box-1')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('motion-selected-keyframe-bar')),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const ValueKey('motion-easing-spring')));
        await tester.pumpAndSettle();
        expect(
          container
              .read(motionTimelineProvider)
              .tracks[node.id]!
              .keyframes
              .last
              .easing,
          MotionEasing.spring,
        );

        // Delete selected keyframe removes it cleanly
        await tester.tap(find.byKey(const ValueKey('motion-keyframe-delete')));
        await tester.pumpAndSettle();
        expect(
          container.read(motionTimelineProvider).tracks[node.id]!.keyframes,
          hasLength(1),
        );

        // Toggle Cel mode + step frame + Onion Skin + Motion Paths
        await tester.tap(
          find.byKey(const ValueKey('motion-timeline-cel-toggle')),
        );
        await tester.pumpAndSettle();
        expect(container.read(motionTimelineProvider).celModeEnabled, isTrue);
        expect(container.read(motionTimelineProvider).onionSkinEnabled, isTrue);

        await tester.tap(
          find.byKey(const ValueKey('motion-timeline-step-next')),
        );
        await tester.pumpAndSettle();
        expect(
          container.read(motionTimelineProvider).playheadSeconds,
          greaterThan(1.8),
        );
      },
    );

    testWidgets(
      'MotionExportDialog returns selected format, fps, and resolution',
      (tester) async {
        MotionExportConfig? result;
        await tester.pumpWidget(
          testApp(
            Builder(
              builder: (context) => Scaffold(
                body: ElevatedButton(
                  onPressed: () async {
                    result = await MotionExportDialog.show(
                      context,
                      timeline: const MotionTimelineState(durationSeconds: 3.0),
                    );
                  },
                  child: const Text('Open Export'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open Export'));
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const ValueKey('motion-export-format-pngSequenceZip')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('motion-export-confirm')));
        await tester.pumpAndSettle();

        expect(result, isNotNull);
        expect(result!.format, MotionExportFormat.pngSequenceZip);
      },
    );

    testWidgets(
      'CanvasEditorSurface displays Motion timeline with keyframe controls and pauses playback on exit',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final container = ProviderContainer();
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: testApp(
              const CanvasEditorSurface(
                projectId: 'motion-surface-test',
                services: CanvasEditorServices.embedded,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final testNode = CanvasNode(
          id: 'anim-node-1',
          type: NodeType.rectangle,
          name: 'Animated Box',
          x: 200,
          y: 200,
          width: 140,
          height: 100,
          payload: ShapePayload(),
        );
        container.read(documentNodesProvider.notifier).addNode(testNode);
        container.read(selectionProvider.notifier).select(testNode.id);

        container.read(workspaceStudioModeProvider.notifier).state =
            WorkspaceStudioMode.motion;
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('motion-timeline-export-gif')),
          findsOneWidget,
        );

        await tester.tap(
          find.byKey(const ValueKey('motion-timeline-preset-chip')),
        );
        await tester.pumpAndSettle();
        expect(
          container.read(motionTimelineProvider).tracks[testNode.id],
          isNotNull,
        );

        // Cel mode auto-clips newly added drawings/shapes to the current frame window.
        await tester.tap(
          find.byKey(const ValueKey('motion-timeline-cel-toggle')),
        );
        await tester.pumpAndSettle();
        container.read(motionTimelineProvider.notifier).seekTo(1.2);
        await tester.pump();
        final drawnNode = CanvasNode(
          id: 'cel-drawn-1',
          type: NodeType.rectangle,
          name: 'Frame 2 Stroke',
          x: 260,
          y: 220,
          width: 90,
          height: 90,
          payload: ShapePayload(),
        );
        container.read(documentNodesProvider.notifier).addNode(drawnNode);
        await tester.pump();
        final celTrack = container
            .read(motionTimelineProvider)
            .tracks[drawnNode.id];
        expect(celTrack, isNotNull);
        expect(celTrack!.startTime, closeTo(1.2, 0.02));
        expect(celTrack.endTime, greaterThan(1.2));

        await tester.tap(
          find.byKey(const ValueKey('motion-timeline-play-toggle')),
        );
        await tester.pump(const Duration(milliseconds: 50));
        expect(container.read(motionTimelineProvider).isPlaying, isTrue);

        // Exiting Motion mode cleanly pauses playback.
        container.read(workspaceStudioModeProvider.notifier).state =
            WorkspaceStudioMode.canvas;
        await tester.pumpAndSettle();
        expect(container.read(motionTimelineProvider).isPlaying, isFalse);
      },
    );
  });
}
