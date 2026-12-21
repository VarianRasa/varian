import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/domain/models/drawing_payload.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/vector_path_payload.dart';
import 'package:varian/features/canvas/domain/motion_clip_exporter.dart';
import 'package:varian/features/canvas/domain/motion_timeline_engine.dart';
import 'package:varian/features/canvas/presentation/painters/canvas_painter.dart';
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

  group('Grouped brush strokes & direct brush stroke Motion regression', () {
    CanvasNode makeBrushStroke({
      required String id,
      required double x,
      required double y,
      required double width,
      required double height,
      String? parentId,
      Color color = const Color(0xFF111827),
      double strokeWidth = 6.0,
      List<EraserCutout> cutouts = const [],
    }) {
      return CanvasNode(
        id: id,
        type: NodeType.drawing,
        x: x,
        y: y,
        width: width,
        height: height,
        parentId: parentId,
        payload: DrawingPayload(
          points: [
            const Offset(0, 0),
            Offset(width * 0.5, height * 0.8),
            Offset(width, height * 0.2),
          ],
          strokeColor: color,
          strokeWidth: strokeWidth,
          cutouts: cutouts,
        ),
      );
    }

    test(
      'grouped brush strokes follow group Float preset during scrub and playback',
      () {
        final strokeEar = makeBrushStroke(
          id: 'cat-ear',
          x: 110,
          y: 110,
          width: 40,
          height: 30,
          parentId: 'cat-group',
        );
        final strokeBody = makeBrushStroke(
          id: 'cat-body',
          x: 130,
          y: 140,
          width: 90,
          height: 70,
          parentId: 'cat-group',
        );
        final catGroup = CanvasNode(
          id: 'cat-group',
          type: NodeType.group,
          x: 110,
          y: 110,
          width: 110,
          height: 100,
          payload: GroupPayload(
            name: 'Cat',
            childNodeIds: const ['cat-ear', 'cat-body'],
          ),
        );

        final track = MotionTimelineEngine.buildPresetTrack(
          'cat-group',
          MotionPreset.floatBob,
          durationSeconds: 6.0,
        );
        final timeline = MotionTimelineState(
          durationSeconds: 6.0,
          playheadSeconds: 0.9, // peak dy = -24.0
          tracks: {'cat-group': track},
        );

        final evaluatedAtPeak = MotionTimelineEngine.evaluateNodes([
          strokeEar,
          strokeBody,
          catGroup,
        ], timeline);
        final byIdPeak = {for (final n in evaluatedAtPeak) n.id: n};

        expect(byIdPeak['cat-group']!.y, closeTo(110.0 - 24.0, 0.2));
        expect(byIdPeak['cat-ear']!.y, closeTo(110.0 - 24.0, 0.2));
        expect(byIdPeak['cat-body']!.y, closeTo(140.0 - 24.0, 0.2));
        expect(byIdPeak['cat-ear']!.x, closeTo(110.0, 0.2));
        expect(byIdPeak['cat-body']!.x, closeTo(130.0, 0.2));

        // Returns to initial position at end of Float cycle (1.8s).
        final evaluatedAtEnd = MotionTimelineEngine.evaluateNodes(
          [strokeEar, strokeBody, catGroup],
          timeline,
          overrideTimeSeconds: 1.8,
        );
        final byIdEnd = {for (final n in evaluatedAtEnd) n.id: n};
        expect(byIdEnd['cat-ear']!.y, closeTo(110.0, 0.2));
        expect(byIdEnd['cat-body']!.y, closeTo(140.0, 0.2));

        // Also works via GroupPayload.childNodeIds fallback when parentId is null.
        final legacyStroke = strokeEar.copyWith(parentId: null);
        final legacyEvaluated = MotionTimelineEngine.evaluateNodes([
          legacyStroke,
          catGroup,
        ], timeline);
        expect(legacyEvaluated.first.y, closeTo(110.0 - 24.0, 0.2));
      },
    );

    test(
      'group scale, rotation, opacity, clip bounds, solo/mute, and nested groups compose accurately on member strokes',
      () {
        final stroke = makeBrushStroke(
          id: 'dog-tail',
          x: 200,
          y: 120,
          width: 40,
          height: 20,
          parentId: 'inner-group',
          strokeWidth: 4.0,
          cutouts: const [EraserCutout(position: Offset(10, 8), radius: 3.0)],
        );
        final innerGroup = CanvasNode(
          id: 'inner-group',
          type: NodeType.group,
          x: 160,
          y: 100,
          width: 100,
          height: 100,
          parentId: 'outer-group',
          payload: GroupPayload(name: 'Tail', childNodeIds: const ['dog-tail']),
        );
        final outerGroup = CanvasNode(
          id: 'outer-group',
          type: NodeType.group,
          x: 100,
          y: 100,
          width: 200,
          height: 200,
          payload: GroupPayload(
            name: 'Dog',
            childNodeIds: const ['inner-group'],
          ),
        );

        // Outer group translates (+30, -20), scales 1.5x, rotates +90 deg, fades to 0.5 around center (200, 200).
        // Inner group translates (+10, 0) locally in its own space.
        final timeline = MotionTimelineState(
          durationSeconds: 4.0,
          playheadSeconds: 1.0,
          tracks: {
            'outer-group': const NodeMotionTrack(
              nodeId: 'outer-group',
              startTime: 0.5,
              endTime: 2.5,
              keyframes: [
                MotionKeyframe(timeSeconds: 0.0),
                MotionKeyframe(
                  timeSeconds: 1.0,
                  dx: 30,
                  dy: -20,
                  scale: 1.5,
                  rotationDeg: 90,
                  opacity: 0.5,
                  easing: MotionEasing.linear,
                ),
              ],
            ),
            'inner-group': const NodeMotionTrack(
              nodeId: 'inner-group',
              keyframes: [
                MotionKeyframe(timeSeconds: 0.0),
                MotionKeyframe(
                  timeSeconds: 1.0,
                  dx: 10,
                  dy: 0,
                  easing: MotionEasing.linear,
                ),
              ],
            ),
          },
        );

        // Outside clip window -> outer group, inner group, and member stroke all hide.
        final beforeClip = MotionTimelineEngine.evaluateNodes(
          [stroke, innerGroup, outerGroup],
          timeline,
          overrideTimeSeconds: 0.2,
        );
        expect(beforeClip.every((n) => !n.visible), isTrue);

        // Inside clip window at t = 1.0s:
        // Stroke base center = (220, 130).
        // After inner group (+10, 0) -> (230, 130).
        // Relative to outer center (200, 200): (+30, -70).
        // Scale 1.5x -> (+45, -105). Rotate +90 deg (x'=-y, y'=x) -> (+105, +45).
        // Translate to outer animated center (230, 180) -> (335, 225).
        final atOne = MotionTimelineEngine.evaluateNodes(
          [stroke, innerGroup, outerGroup],
          timeline,
          overrideTimeSeconds: 1.0,
        );
        final evaluatedStroke = atOne.firstWhere((n) => n.id == 'dog-tail');
        expect(evaluatedStroke.visible, isTrue);
        expect(evaluatedStroke.bounds.center.dx, closeTo(335.0, 0.25));
        expect(evaluatedStroke.bounds.center.dy, closeTo(225.0, 0.25));
        expect(evaluatedStroke.width, closeTo(40.0 * 1.5, 0.1));
        expect(evaluatedStroke.height, closeTo(20.0 * 1.5, 0.1));
        expect(evaluatedStroke.rotation, closeTo(math.pi / 2, 0.01));
        expect(evaluatedStroke.opacity, closeTo(0.5, 0.01));

        final scaledDrawing = evaluatedStroke.payload as DrawingPayload;
        expect(scaledDrawing.points.last.dx, closeTo(40.0 * 1.5, 0.1));
        expect(scaledDrawing.points.last.dy, closeTo(20.0 * 0.2 * 1.5, 0.1));
        expect(scaledDrawing.strokeWidth, closeTo(4.0 * 1.5, 0.05));
        expect(scaledDrawing.cutouts.first.position.dx, closeTo(15.0, 0.1));
        expect(scaledDrawing.cutouts.first.radius, closeTo(4.5, 0.05));

        // Muting outer-group stops outer transforms on children while preserving inner-group.
        final mutedTimeline = timeline.copyWith(
          tracks: {
            ...timeline.tracks,
            'outer-group': timeline.tracks['outer-group']!.copyWith(
              muted: true,
            ),
          },
        );
        final mutedStroke = MotionTimelineEngine.evaluateNodes(
          [stroke, innerGroup, outerGroup],
          mutedTimeline,
          overrideTimeSeconds: 1.0,
        ).firstWhere((n) => n.id == 'dog-tail');
        expect(mutedStroke.bounds.center.dx, closeTo(230.0, 0.2));
        expect(mutedStroke.bounds.center.dy, closeTo(130.0, 0.2));

        // Cycle guard: cyclic parent references never loop infinitely.
        final cycleA = outerGroup.copyWith(parentId: 'inner-group');
        final cycleEval = MotionTimelineEngine.evaluateNodes([
          cycleA,
          innerGroup,
        ], timeline);
        expect(cycleEval, hasLength(2));
      },
    );

    test(
      'direct animation on standalone brush stroke and vector path scales geometry and records deltas',
      () {
        final standaloneStroke = makeBrushStroke(
          id: 'solo-brush',
          x: 80,
          y: 90,
          width: 60,
          height: 40,
          strokeWidth: 5.0,
          cutouts: const [EraserCutout(position: Offset(20, 10), radius: 4.0)],
        );
        final vectorNode = CanvasNode(
          id: 'solo-vector',
          type: NodeType.vectorPath,
          x: 200,
          y: 100,
          width: 80,
          height: 60,
          payload: VectorPathPayload(
            strokeWidth: 2.0,
            subpaths: const [
              [
                BezierPoint(
                  point: Offset(0, 0),
                  handleOut: Offset(10, 5),
                  cornerRadius: 2.0,
                ),
                BezierPoint(point: Offset(80, 60), handleIn: Offset(-10, -5)),
              ],
            ],
            subpathClosed: const [false],
          ),
        );

        final container = ProviderContainer();
        addTearDown(container.dispose);
        final notifier = container.read(motionTimelineProvider.notifier);

        // Apply Pop In preset directly to brush stroke (scale 0.6 -> 1.0, opacity 0.15 -> 1.0)
        notifier.applyPreset(standaloneStroke.id, MotionPreset.bouncePop);
        final atStart = MotionTimelineEngine.evaluateNodes(
          [standaloneStroke],
          container.read(motionTimelineProvider),
          overrideTimeSeconds: 0.0,
        ).first;
        expect(atStart.width, closeTo(60.0 * 0.6, 0.1));
        expect(atStart.height, closeTo(40.0 * 0.6, 0.1));
        expect(atStart.opacity, closeTo(0.15, 0.01));
        final startDrawing = atStart.payload as DrawingPayload;
        expect(startDrawing.points[1].dx, closeTo(30.0 * 0.6, 0.1));
        expect(startDrawing.points[1].dy, closeTo(32.0 * 0.6, 0.1));
        expect(startDrawing.strokeWidth, closeTo(5.0 * 0.6, 0.05));
        expect(startDrawing.cutouts.first.position.dx, closeTo(12.0, 0.1));
        expect(startDrawing.cutouts.first.radius, closeTo(2.4, 0.05));

        // Direct recordDeltaFromBase on vertical/tall stroke resized vertically
        final verticalStroke = makeBrushStroke(
          id: 'vert-brush',
          x: 50,
          y: 50,
          width: 4,
          height: 100,
        );
        notifier.seekTo(1.0);
        notifier.recordDeltaFromBase(
          verticalStroke,
          verticalStroke.copyWith(y: 20, height: 150),
        );
        final vertTrack = container
            .read(motionTimelineProvider)
            .tracks[verticalStroke.id]!;
        expect(vertTrack.keyframes.last.scale, closeTo(1.5, 0.05));

        // VectorPathPayload scaling scales subpaths and strokeWidth
        notifier.upsertKeyframe(
          vectorNode.id,
          const MotionKeyframe(timeSeconds: 0.0, scale: 1.5),
          ensureInitialKeyframe: false,
        );
        final evalVector = MotionTimelineEngine.evaluateNodes(
          [vectorNode],
          container.read(motionTimelineProvider),
          overrideTimeSeconds: 0.0,
        ).first;
        final vp = evalVector.payload as VectorPathPayload;
        expect(vp.subpaths.first.last.point.dx, closeTo(120.0, 0.1));
        expect(vp.subpaths.first.last.point.dy, closeTo(90.0, 0.1));
        expect(vp.strokeWidth, closeTo(3.0, 0.05));
      },
    );

    test(
      'exporting grouped brush strokes renders moved stroke pixels in PNG sequence ZIP and GIF',
      () async {
        final strokeA = makeBrushStroke(
          id: 'cat-stroke-1',
          x: 100,
          y: 180,
          width: 80,
          height: 40,
          parentId: 'cat-grp',
          color: const Color(0xFFEF4444),
          strokeWidth: 10.0,
        );
        final strokeB = makeBrushStroke(
          id: 'cat-stroke-2',
          x: 150,
          y: 190,
          width: 70,
          height: 50,
          parentId: 'cat-grp',
          color: const Color(0xFF2563EB),
          strokeWidth: 10.0,
        );
        final group = CanvasNode(
          id: 'cat-grp',
          type: NodeType.group,
          x: 100,
          y: 180,
          width: 120,
          height: 60,
          payload: GroupPayload(
            name: 'Cat',
            childNodeIds: const ['cat-stroke-1', 'cat-stroke-2'],
          ),
        );

        final timeline = MotionTimelineState(
          durationSeconds: 1.0,
          tracks: {
            'cat-grp': const NodeMotionTrack(
              nodeId: 'cat-grp',
              keyframes: [
                MotionKeyframe(timeSeconds: 0.0, dy: 0.0),
                MotionKeyframe(
                  timeSeconds: 1.0,
                  dy: -80.0,
                  easing: MotionEasing.linear,
                ),
              ],
            ),
          },
        );

        final bounds = MotionClipExporter.computeAnimatedSceneBounds([
          strokeA,
          strokeB,
          group,
        ], timeline);
        // Bounds must include the -80px upward float of the grouped strokes.
        expect(bounds.top, lessThan(100.0));

        final zipBytes = await MotionClipExporter.renderPngSequenceZipBytes(
          baseNodes: [strokeA, strokeB, group],
          edges: const [],
          timeline: timeline,
          exportFps: 3,
          maxWidth: 240,
          maxHeight: 200,
          transparentBackground: true,
        );
        final archive = ZipDecoder().decodeBytes(zipBytes);
        final pngFiles =
            archive.files.where((f) => f.name.endsWith('.png')).toList()
              ..sort((a, b) => a.name.compareTo(b.name));
        expect(pngFiles.length, greaterThanOrEqualTo(3));

        double opaqueCentroidY(img.Image frame) {
          var sumY = 0.0;
          var count = 0;
          for (var y = 0; y < frame.height; y++) {
            for (var x = 0; x < frame.width; x++) {
              final pixel = frame.getPixel(x, y);
              if (pixel.a > 20) {
                sumY += y;
                count++;
              }
            }
          }
          expect(count, greaterThan(20));
          return sumY / count;
        }

        final firstFrame = img.decodePng(
          Uint8List.fromList(pngFiles.first.content as List<int>),
        )!;
        final lastFrame = img.decodePng(
          Uint8List.fromList(pngFiles.last.content as List<int>),
        )!;
        final firstCentroidY = opaqueCentroidY(firstFrame);
        final lastCentroidY = opaqueCentroidY(lastFrame);
        // Strokes visibly moved upward in the exported frames.
        expect(lastCentroidY, lessThan(firstCentroidY - 12.0));

        final gifBytes = await MotionClipExporter.renderAnimatedGifBytes(
          baseNodes: [strokeA, strokeB, group],
          edges: const [],
          timeline: timeline,
          exportFps: 3,
          maxWidth: 200,
          maxHeight: 160,
        );
        expect(String.fromCharCodes(gifBytes.take(3)), 'GIF');
      },
    );

    testWidgets(
      'CanvasEditorSurface renders grouped brush strokes transformed when scrubbing group Float track',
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
                projectId: 'motion-group-brush-test',
                services: CanvasEditorServices.embedded,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final stroke1 = makeBrushStroke(
          id: 'cat-s1',
          x: 200,
          y: 220,
          width: 60,
          height: 40,
        );
        final stroke2 = makeBrushStroke(
          id: 'cat-s2',
          x: 250,
          y: 240,
          width: 70,
          height: 50,
        );
        final nodesNotifier = container.read(documentNodesProvider.notifier);
        nodesNotifier.addNode(stroke1);
        nodesNotifier.addNode(stroke2);
        final groupId = nodesNotifier.groupNodes([stroke1.id, stroke2.id])!;
        container.read(selectionProvider.notifier).select(groupId);
        container.read(workspaceStudioModeProvider.notifier).state =
            WorkspaceStudioMode.motion;
        container
            .read(motionTimelineProvider.notifier)
            .applyPreset(groupId, MotionPreset.floatBob);
        container.read(motionTimelineProvider.notifier).seekTo(0.9);
        await tester.pumpAndSettle();

        final canvasPainters = tester
            .widgetList<CustomPaint>(find.byType(CustomPaint))
            .map((w) => w.painter)
            .whereType<CanvasPainter>()
            .where((p) => p.renderForeground)
            .toList();
        expect(canvasPainters, isNotEmpty);

        final paintedNodes = {
          for (final n in canvasPainters.first.nodes) n.id: n,
        };
        expect(paintedNodes[groupId]!.y, closeTo(220.0 - 24.0, 0.25));
        expect(paintedNodes['cat-s1']!.y, closeTo(220.0 - 24.0, 0.25));
        expect(paintedNodes['cat-s2']!.y, closeTo(240.0 - 24.0, 0.25));

        // Verify live stroke layer widgets actually move on screen when scrubbed.
        final s1LayerAtPeak = tester.widget<Positioned>(
          find.byKey(const ValueKey('canvas-node-layer-cat-s1')),
        );
        final s2LayerAtPeak = tester.widget<Positioned>(
          find.byKey(const ValueKey('canvas-node-layer-cat-s2')),
        );
        container.read(motionTimelineProvider.notifier).seekTo(0.0);
        await tester.pumpAndSettle();
        final s1LayerAtStart = tester.widget<Positioned>(
          find.byKey(const ValueKey('canvas-node-layer-cat-s1')),
        );
        final s2LayerAtStart = tester.widget<Positioned>(
          find.byKey(const ValueKey('canvas-node-layer-cat-s2')),
        );
        expect(s1LayerAtPeak.top!, lessThan(s1LayerAtStart.top! - 10.0));
        expect(s2LayerAtPeak.top!, lessThan(s2LayerAtStart.top! - 10.0));
      },
    );
  });
}
