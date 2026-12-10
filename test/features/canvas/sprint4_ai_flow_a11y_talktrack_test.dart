import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/connector_edge.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/viewport.dart' as canvas_model;
import 'package:varian/features/ai/domain/ai_flow_graph_runner.dart';
import 'package:varian/features/canvas/domain/board_a11y_checker.dart';
import 'package:varian/features/canvas/domain/command_palette.dart';
import 'package:varian/features/canvas/presentation/painters/node_painter.dart';
import 'package:varian/features/canvas/presentation/widgets/board_a11y_dialog.dart';
import 'package:varian/features/presentation/domain/talktrack_recording.dart';

import '../../test_app.dart';

void main() {
  group('A13: Visual AI Flow Node & AiFlowGraphRunner', () {
    test('AiFlowNodePayload JSON round-trip and normalization', () {
      final original = AiFlowNodePayload(
        title: 'Research Synthesizer',
        prompt: 'Extract top 3 user pain points',
        outputFormat: 'document',
        status: 'completed',
        lastRunSummary: 'Processed 2 inputs -> 1 output',
        lastOutputNodeIds: const ['out-1', 'out-2'],
        hotspotTargetFrameId: 'frame-1',
      );

      final json = original.toJson();
      final decoded =
          NodePayload.fromJson(NodeType.aiFlowNode, json) as AiFlowNodePayload;

      expect(decoded.title, 'Research Synthesizer');
      expect(decoded.prompt, 'Extract top 3 user pain points');
      expect(decoded.outputFormat, 'document');
      expect(decoded.status, 'completed');
      expect(decoded.lastRunSummary, 'Processed 2 inputs -> 1 output');
      expect(decoded.lastOutputNodeIds, ['out-1', 'out-2']);
      expect(decoded.hotspotTargetFrameId, 'frame-1');

      final cloned = decoded.clone();
      expect(cloned.toJson(), equals(original.toJson()));

      // Invalid format/status normalize safely.
      final normalized = AiFlowNodePayload.fromJson({
        'outputFormat': 'unknown_format',
        'status': 'bogus',
      });
      expect(normalized.outputFormat, 'stickyNotes');
      expect(normalized.status, 'idle');
    });

    test('collectUpstreamInputs returns unique incoming connected nodes', () {
      final flowNode = CanvasNode(
        id: 'flow-1',
        type: NodeType.aiFlowNode,
        x: 400,
        y: 100,
        width: 320,
        height: 200,
        payload: AiFlowNodePayload(),
      );
      final noteA = CanvasNode(
        id: 'note-a',
        type: NodeType.stickyNote,
        x: 0,
        y: 0,
        width: 180,
        height: 120,
        payload: StickyNotePayload(text: 'Users struggle with onboarding'),
      );
      final noteB = CanvasNode(
        id: 'note-b',
        type: NodeType.text,
        x: 0,
        y: 160,
        width: 180,
        height: 80,
        payload: TextPayload(text: 'Export speed needs improvement'),
      );
      final unrelated = CanvasNode(
        id: 'other',
        type: NodeType.stickyNote,
        x: 800,
        y: 0,
        width: 180,
        height: 120,
        payload: StickyNotePayload(text: 'Unrelated'),
      );

      final edges = [
        const CanvasEdge(
          id: 'e1',
          sourceNodeId: 'note-a',
          targetNodeId: 'flow-1',
        ),
        const CanvasEdge(
          id: 'e2',
          sourceNodeId: 'note-b',
          targetNodeId: 'flow-1',
        ),
        // Duplicate incoming edge should not duplicate upstream node.
        const CanvasEdge(
          id: 'e3',
          sourceNodeId: 'note-a',
          targetNodeId: 'flow-1',
        ),
        // Outgoing edge from flowNode should be ignored.
        const CanvasEdge(
          id: 'e4',
          sourceNodeId: 'flow-1',
          targetNodeId: 'other',
        ),
      ];

      final upstream = AiFlowGraphRunner.collectUpstreamInputs(
        flowNodeId: flowNode.id,
        allNodes: [flowNode, noteA, noteB, unrelated],
        allEdges: edges,
      );

      expect(upstream.map((n) => n.id).toList(), ['note-a', 'note-b']);
    });

    test(
      'runFlow uses deterministic local fallback and creates outgoing edges',
      () async {
        final flowNode = CanvasNode(
          id: 'flow-1',
          type: NodeType.aiFlowNode,
          x: 300,
          y: 120,
          width: 320,
          height: 200,
          payload: AiFlowNodePayload(
            title: 'Cluster Ideas',
            prompt: 'Summarize user feedback',
            outputFormat: 'stickyNotes',
          ),
        );
        final input1 = CanvasNode(
          id: 'n1',
          type: NodeType.stickyNote,
          x: 0,
          y: 100,
          width: 180,
          height: 120,
          payload: StickyNotePayload(text: 'Add keyboard shortcuts'),
        );
        final input2 = CanvasNode(
          id: 'n2',
          type: NodeType.stickyNote,
          x: 0,
          y: 260,
          width: 180,
          height: 120,
          payload: StickyNotePayload(text: 'Improve dark mode contrast'),
        );
        final edges = [
          const CanvasEdge(
            id: 'e1',
            sourceNodeId: 'n1',
            targetNodeId: 'flow-1',
          ),
          const CanvasEdge(
            id: 'e2',
            sourceNodeId: 'n2',
            targetNodeId: 'flow-1',
          ),
        ];

        var nextId = 0;
        final result = await AiFlowGraphRunner.runFlow(
          flowNode: flowNode,
          allNodes: [flowNode, input1, input2],
          allEdges: edges,
          nextZIndex: 10,
          idGenerator: () => 'gen-${++nextId}',
        );

        expect(result.updatedFlowPayload.status, 'completed');
        expect(result.createdNodes, isNotEmpty);
        expect(result.createdEdges.length, result.createdNodes.length);
        for (final node in result.createdNodes) {
          expect(node.type, NodeType.stickyNote);
          expect(node.x, greaterThan(flowNode.x + flowNode.width));
        }
        for (var i = 0; i < result.createdEdges.length; i++) {
          expect(result.createdEdges[i].sourceNodeId, flowNode.id);
          expect(
            result.createdEdges[i].targetNodeId,
            result.createdNodes[i].id,
          );
        }
        expect(
          result.updatedFlowPayload.lastOutputNodeIds,
          result.createdNodes.map((n) => n.id).toList(),
        );
      },
    );

    test(
      'runFlow supports custom async executor and document output',
      () async {
        final flowNode = CanvasNode(
          id: 'flow-doc',
          type: NodeType.aiFlowNode,
          x: 100,
          y: 50,
          width: 320,
          height: 200,
          payload: AiFlowNodePayload(
            title: 'Spec Writer',
            prompt: 'Draft a short product brief',
            outputFormat: 'document',
          ),
        );
        final input = CanvasNode(
          id: 'in-1',
          type: NodeType.text,
          x: -200,
          y: 50,
          width: 200,
          height: 80,
          payload: TextPayload(text: 'Offline-first sync'),
        );

        String? capturedPrompt;
        List<String>? capturedInputs;
        final result = await AiFlowGraphRunner.runFlow(
          flowNode: flowNode,
          allNodes: [flowNode, input],
          allEdges: const [
            CanvasEdge(
              id: 'e1',
              sourceNodeId: 'in-1',
              targetNodeId: 'flow-doc',
            ),
          ],
          nextZIndex: 5,
          executor: (prompt, inputTexts) async {
            capturedPrompt = prompt;
            capturedInputs = inputTexts;
            return 'Goal: Reliable offline sync\nScope: Local queue + merge';
          },
        );

        expect(capturedPrompt, 'Draft a short product brief');
        expect(capturedInputs, ['Offline-first sync']);
        expect(result.updatedFlowPayload.status, 'completed');
        expect(result.createdNodes.length, 1);
        expect(result.createdNodes.first.type, NodeType.document);
        final docPayload = result.createdNodes.first.payload as DocumentPayload;
        expect(docPayload.blocks.length, 2);
        expect(result.createdEdges.length, 1);
        expect(result.createdEdges.first.sourceNodeId, 'flow-doc');
        expect(
          result.createdEdges.first.targetNodeId,
          result.createdNodes.first.id,
        );
      },
    );

    test('NodePainter paints NodeType.aiFlowNode without throwing', () {
      for (final status in const ['idle', 'running', 'completed', 'error']) {
        final node = CanvasNode(
          id: 'flow-$status',
          type: NodeType.aiFlowNode,
          x: 0,
          y: 0,
          width: 320,
          height: 200,
          payload: AiFlowNodePayload(
            title: 'AI Flow ($status)',
            prompt: 'Synthesize connected research notes',
            outputFormat: 'stickyNotes',
            status: status,
          ),
        );

        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder);
        expect(() => NodePainter.paint(canvas, node), returnsNormally);
        recorder.endRecording().dispose();
      }
    });
  });

  group('A14: Board Accessibility Checker & Dialog', () {
    test('contrastRatio matches WCAG 2.1 formula (black on white = 21.0)', () {
      final bw = BoardA11yChecker.contrastRatio(Colors.black, Colors.white);
      expect(bw, closeTo(21.0, 0.01));

      final same = BoardA11yChecker.contrastRatio(Colors.white, Colors.white);
      expect(same, closeTo(1.0, 0.001));
    });

    test(
      'audit flags low contrast, tiny font, missing image alt-text, and untitled frames',
      () {
        final nodes = [
          CanvasNode(
            id: 'low-contrast-text',
            type: NodeType.text,
            x: 0,
            y: 0,
            width: 200,
            height: 60,
            payload: TextPayload(
              text: 'Hard to read',
              color: const Color(0xFFCCCCCC),
              fontSize: 14,
            ),
          ),
          CanvasNode(
            id: 'tiny-sticky',
            type: NodeType.stickyNote,
            x: 240,
            y: 0,
            width: 180,
            height: 120,
            payload: StickyNotePayload(
              text: 'Too small',
              backgroundColor: const Color(0xFFFEF08A),
              textColor: const Color(0xFF0F172A),
              fontSize: 8.5,
            ),
          ),
          CanvasNode(
            id: 'no-alt-image',
            type: NodeType.image,
            x: 0,
            y: 160,
            width: 200,
            height: 150,
            payload: ImagePayload(),
          ),
          CanvasNode(
            id: 'untitled-frame',
            type: NodeType.frame,
            x: 300,
            y: 160,
            width: 400,
            height: 300,
            payload: FramePayload(name: '   '),
          ),
        ];

        final issues = BoardA11yChecker.audit(nodes);

        expect(
          issues.any(
            (i) => i.nodeId == 'low-contrast-text' && i.code == 'low_contrast',
          ),
          isTrue,
        );
        expect(
          issues.any((i) => i.nodeId == 'tiny-sticky' && i.code == 'tiny_font'),
          isTrue,
        );
        expect(
          issues.any(
            (i) => i.nodeId == 'no-alt-image' && i.code == 'missing_alt_text',
          ),
          isTrue,
        );
        expect(
          issues.any(
            (i) => i.nodeId == 'untitled-frame' && i.code == 'untitled_frame',
          ),
          isTrue,
        );
      },
    );

    test('audit returns empty list for an accessible board', () {
      final cleanNodes = [
        CanvasNode(
          id: 'good-text',
          type: NodeType.text,
          x: 0,
          y: 0,
          width: 240,
          height: 60,
          payload: TextPayload(
            text: 'Clear heading',
            color: const Color(0xFF0F172A),
            fontSize: 20,
          ),
        ),
        CanvasNode(
          id: 'good-sticky',
          type: NodeType.stickyNote,
          x: 260,
          y: 0,
          width: 180,
          height: 120,
          payload: StickyNotePayload(
            text: 'High contrast note',
            backgroundColor: const Color(0xFFFEF08A),
            textColor: const Color(0xFF0F172A),
            fontSize: 14,
          ),
        ),
        CanvasNode(
          id: 'good-image',
          type: NodeType.image,
          x: 0,
          y: 120,
          width: 200,
          height: 140,
          name: 'System architecture diagram',
          payload: ImagePayload(),
        ),
        CanvasNode(
          id: 'good-frame',
          type: NodeType.frame,
          x: 260,
          y: 120,
          width: 400,
          height: 300,
          payload: FramePayload(name: 'Q4 Architecture'),
        ),
      ];

      expect(BoardA11yChecker.audit(cleanNodes), isEmpty);
    });

    test('CanvasCommandCatalog registers review.a11y_checker', () {
      final commands = CanvasCommandCatalog.core();
      final match = commands.where((c) => c.id == 'review.a11y_checker');
      expect(match, hasLength(1));
      expect(match.first.title, 'Run accessibility checker');
      expect(match.first.category, CanvasCommandCategory.review);
    });

    testWidgets(
      'BoardA11yDialog renders issues and tapping invokes onFocusNode',
      (tester) async {
        String? focusedNodeId;
        const issues = [
          BoardA11yIssue(
            id: 'n1:low_contrast',
            nodeId: 'n1',
            severity: BoardA11ySeverity.error,
            code: 'low_contrast',
            message: 'Text contrast ratio is 1.60:1 (WCAG AA requires 4.5:1).',
            suggestion: 'Use darker text color.',
          ),
          BoardA11yIssue(
            id: 'n2:untitled_frame',
            nodeId: 'n2',
            severity: BoardA11ySeverity.warning,
            code: 'untitled_frame',
            message: 'Frame has an empty title.',
            suggestion: 'Add a clear heading.',
          ),
        ];

        // BoardA11yDialog requires AppTokens (UiDialog); use testApp harness
        // instead of a bare MaterialApp.
        await tester.pumpWidget(
          testApp(
            Scaffold(
              body: BoardA11yDialog(
                issues: issues,
                totalNodesAudited: 4,
                onFocusNode: (id) => focusedNodeId = id,
              ),
            ),
          ),
        );

        expect(find.text('Board Accessibility Checker'), findsOneWidget);
        expect(find.text('1 Errors'), findsOneWidget);
        expect(find.text('1 Warnings'), findsOneWidget);
        expect(find.text('2 Passed'), findsOneWidget);
        expect(
          find.text('Text contrast ratio is 1.60:1 (WCAG AA requires 4.5:1).'),
          findsOneWidget,
        );

        await tester.tap(
          find.byKey(const ValueKey('a11y-issue-n1:low_contrast')),
        );
        await tester.pumpAndSettle();

        expect(focusedNodeId, 'n1');
      },
    );
  });

  group('B9: Async Talktrack Walkthrough', () {
    test(
      'TalktrackRecording JSON round-trip preserves metadata and keyframes',
      () {
        final createdAt = DateTime.utc(2026, 11, 29, 12, 0, 0);
        final recording = TalktrackRecording(
          id: 'tt-1',
          title: 'Sprint 4 Demo Walkthrough',
          createdAt: createdAt,
          durationMs: 4000,
          audioAssetRef: 'audio/demo.m4a',
          keyframes: const [
            TalktrackKeyframe(
              timestampMs: 0,
              viewport: canvas_model.Viewport(x: 0, y: 0, zoom: 1.0),
              frameId: 'frame-1',
              caption: 'Overview',
            ),
            TalktrackKeyframe(
              timestampMs: 4000,
              viewport: canvas_model.Viewport(x: 400, y: -200, zoom: 2.0),
              frameId: 'frame-2',
              caption: 'Deep dive',
            ),
          ],
        );

        final decoded = TalktrackRecording.fromJson(recording.toJson());
        expect(decoded.id, 'tt-1');
        expect(decoded.title, 'Sprint 4 Demo Walkthrough');
        expect(decoded.createdAt, createdAt);
        expect(decoded.durationMs, 4000);
        expect(decoded.audioAssetRef, 'audio/demo.m4a');
        expect(decoded.keyframes, hasLength(2));
        expect(decoded.keyframes.first.frameId, 'frame-1');
        expect(decoded.keyframes.last.caption, 'Deep dive');
        expect(decoded.keyframes.last.viewport.zoom, 2.0);
      },
    );

    test(
      'TalktrackRecorderController captures keyframes and viewportAt interpolates accurately',
      () {
        var nowMs = 1000;
        final controller = TalktrackRecorderController(clockMs: () => nowMs);

        expect(controller.isRecording, isFalse);
        controller.start(
          initialViewport: const canvas_model.Viewport(x: 0, y: 0, zoom: 1.0),
          frameId: 'f1',
          caption: 'Start',
        );
        expect(controller.isRecording, isTrue);

        nowMs = 3000; // +2000ms
        controller.recordViewport(
          const canvas_model.Viewport(x: 200, y: 100, zoom: 2.0),
          frameId: 'f2',
          caption: 'Mid',
        );

        nowMs = 5000; // +4000ms
        controller.recordViewport(
          const canvas_model.Viewport(x: 600, y: 100, zoom: 1.0),
          frameId: 'f3',
          caption: 'End',
        );
        controller.stop();
        expect(controller.isRecording, isFalse);

        final recording = controller.buildRecording(
          id: 'rec-1',
          title: 'Walkthrough',
          createdAt: DateTime.utc(2026, 11, 29),
        );

        expect(recording.durationMs, 4000);
        expect(recording.keyframes, hasLength(3));

        // Start boundary
        final atStart = recording.viewportAt(0)!;
        expect(atStart.x, closeTo(0.0, 0.001));
        expect(atStart.y, closeTo(0.0, 0.001));
        expect(atStart.zoom, closeTo(1.0, 0.001));

        // Midpoint between 0ms and 2000ms -> t = 0.5
        final atMid1 = recording.viewportAt(1000)!;
        expect(atMid1.x, closeTo(100.0, 0.001));
        expect(atMid1.y, closeTo(50.0, 0.001));
        expect(atMid1.zoom, closeTo(1.5, 0.001));

        // Midpoint between 2000ms and 4000ms -> t = 0.5
        final atMid2 = recording.viewportAt(3000)!;
        expect(atMid2.x, closeTo(400.0, 0.001));
        expect(atMid2.y, closeTo(100.0, 0.001));
        expect(atMid2.zoom, closeTo(1.5, 0.001));

        // Past end boundary clamps to last keyframe
        final atEnd = recording.viewportAt(9999)!;
        expect(atEnd.x, closeTo(600.0, 0.001));
        expect(atEnd.y, closeTo(100.0, 0.001));
        expect(atEnd.zoom, closeTo(1.0, 0.001));

        // Empty recording returns null
        final empty = TalktrackRecording(
          id: 'empty',
          title: 'Empty',
          createdAt: DateTime.utc(2026, 11, 29),
          durationMs: 0,
          keyframes: const [],
        );
        expect(empty.viewportAt(500), isNull);
      },
    );
  });
}
