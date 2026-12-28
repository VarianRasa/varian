import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/document.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/prototype_interaction.dart';
import 'package:varian/domain/models/vector_path_payload.dart';
import 'package:varian/features/canvas/domain/lottie_bodymovin_exporter.dart';
import 'package:varian/features/canvas/domain/motion_clip_exporter.dart';
import 'package:varian/features/canvas/domain/motion_timeline_engine.dart';
import 'package:varian/features/canvas/presentation/painters/canvas_painter.dart';
import 'package:varian/features/canvas/presentation/widgets/deck_present_overlay.dart';
import 'package:varian/features/canvas/presentation/widgets/motion_export_dialog.dart';
import 'package:varian/features/dev_studio/domain/dev_layout_ir.dart';
import 'package:varian/features/dev_studio/domain/dev_recursive_codegen.dart';
import 'package:varian/features/export/data/export_file_saver.dart';
import 'package:varian/features/export/video_export_worker.dart';
import 'package:varian/features/presentation/domain/prototype_interaction_engine.dart';
import 'package:varian/features/presentation/presentation_screen.dart';

import '../../test_app.dart';

class _CapturingFileSaver extends ExportFileSaver {
  String? savedFileName;
  String? savedMimeType;
  List<int>? savedBytes;

  @override
  Future<ExportSaveOutcome> save({
    required String fileName,
    required List<int> bytes,
    required String mimeType,
    String? dialogTitle,
  }) async {
    savedFileName = fileName;
    savedMimeType = mimeType;
    savedBytes = bytes;
    return ExportSaveOutcome.saved;
  }
}

void main() {
  group('LottieBodymovinExporter (Bodymovin v5.7+)', () {
    test(
      'emits valid v5.7.14 schema with shapes, vector trim, solid frame, group parenting, bezier handles, and step hold',
      () {
        final frameNode = CanvasNode(
          id: 'frame-1',
          type: NodeType.frame,
          x: 0,
          y: 0,
          width: 400,
          height: 300,
          zIndex: 0,
          payload: FramePayload(
            name: 'Hero Frame',
            background: const Color(0xFF0F172A),
          ),
        );
        final groupNode = CanvasNode(
          id: 'group-1',
          type: NodeType.group,
          x: 50,
          y: 50,
          width: 200,
          height: 120,
          zIndex: 1,
          parentId: 'frame-1',
          payload: GroupPayload(
            name: 'Card Group',
            childNodeIds: const ['rect-1', 'ellipse-1'],
          ),
        );
        final rectNode = CanvasNode(
          id: 'rect-1',
          type: NodeType.rectangle,
          x: 60,
          y: 60,
          width: 100,
          height: 60,
          zIndex: 2,
          name: 'Primary Pill',
          payload: ShapePayload(
            fill: const Color(0xFF3B82F6),
            stroke: const Color(0xFF93C5FD),
            strokeWidth: 3.0,
            cornerRadius: 12.0,
          ),
        );
        final ellipseNode = CanvasNode(
          id: 'ellipse-1',
          type: NodeType.ellipse,
          x: 180,
          y: 70,
          width: 48,
          height: 48,
          zIndex: 3,
          name: 'Dot',
          payload: ShapePayload(
            fill: const Color(0xFF10B981),
            stroke: Colors.transparent,
            strokeWidth: 0.0,
          ),
        );
        final vectorNode = CanvasNode(
          id: 'vec-1',
          type: NodeType.vectorPath,
          x: 20,
          y: 180,
          width: 140,
          height: 60,
          zIndex: 4,
          name: 'Signature Path',
          payload: VectorPathPayload(
            isClosed: false,
            fill: Colors.transparent,
            stroke: const Color(0xFFF97316),
            strokeWidth: 4.0,
            points: const [
              BezierPoint(point: Offset(0, 30), handleOut: Offset(25, -20)),
              BezierPoint(point: Offset(140, 30), handleIn: Offset(-25, 20)),
            ],
          ),
        );

        final customBezier = const MotionCubicBezier(0.2, 0.85, 0.3, 1.0);
        final timeline = MotionTimelineState(
          durationSeconds: 4.0,
          fps: 30,
          tracks: {
            'rect-1': NodeMotionTrack(
              nodeId: 'rect-1',
              startTime: 0.5,
              endTime: 3.5,
              keyframes: [
                const MotionKeyframe(
                  timeSeconds: 0.5,
                  dx: 0,
                  dy: 20,
                  scaleX: 0.8,
                  scaleY: 1.2,
                  skewX: -6.0,
                  pivotX: 0.25,
                  pivotY: 0.75,
                  rotationDeg: 0,
                  opacity: 0.2,
                  cornerRadius: 8.0,
                ),
                MotionKeyframe(
                  timeSeconds: 1.5,
                  dx: 40,
                  dy: 0,
                  scaleX: 1.25,
                  scaleY: 0.9,
                  skewX: 10.0,
                  pivotX: 0.5,
                  pivotY: 0.5,
                  rotationDeg: 45,
                  opacity: 1.0,
                  cornerRadius: 24.0,
                  easing: MotionEasing.cubicBezier,
                  cubicBezier: customBezier,
                ),
                const MotionKeyframe(
                  timeSeconds: 2.5,
                  dx: 80,
                  dy: -10,
                  scaleX: 1.0,
                  scaleY: 1.0,
                  skewX: 0.0,
                  pivotX: 0.5,
                  pivotY: 0.5,
                  rotationDeg: 90,
                  opacity: 0.5,
                  cornerRadius: 4.0,
                  easing: MotionEasing.step,
                ),
              ],
            ),
            'vec-1': const NodeMotionTrack(
              nodeId: 'vec-1',
              keyframes: [
                MotionKeyframe(timeSeconds: 0.0, trimStart: 0.0, trimEnd: 0.0),
                MotionKeyframe(
                  timeSeconds: 2.0,
                  trimStart: 0.1,
                  trimEnd: 1.0,
                  easing: MotionEasing.easeOut,
                ),
              ],
            ),
          },
        );

        final jsonString = LottieBodymovinExporter.exportJson(
          baseNodes: [frameNode, groupNode, rectNode, ellipseNode, vectorNode],
          timeline: timeline,
          compositionName: 'Hero Demo',
        );
        final decoded = jsonDecode(jsonString) as Map<String, dynamic>;

        expect(decoded['v'], '5.7.14');
        expect(decoded['fr'], 30);
        expect(decoded['ip'], 0);
        expect(decoded['op'], 120);
        expect(decoded['nm'], 'Hero Demo');
        expect(decoded['ddd'], 0);
        expect(decoded['assets'], isA<List>());
        expect((decoded['w'] as num).toInt(), greaterThan(0));
        expect((decoded['h'] as num).toInt(), greaterThan(0));

        final layers = (decoded['layers'] as List).cast<Map<String, dynamic>>();
        expect(layers.length, 5);

        Map<String, dynamic> layerByName(String nm) =>
            layers.firstWhere((l) => l['nm'] == nm);

        final frameLayer = layerByName('Hero Frame');
        expect(frameLayer['ty'], 1);
        expect(frameLayer['sc'], '#0f172a');
        expect(frameLayer['sw'], 400);
        expect(frameLayer['sh'], 300);

        final groupLayer = layerByName('Card Group');
        expect(groupLayer['ty'], 3);
        expect(groupLayer['parent'], frameLayer['ind']);

        final rectLayer = layerByName('Primary Pill');
        expect(rectLayer['ty'], 4);
        expect(rectLayer['parent'], groupLayer['ind']);
        expect(rectLayer['ip'], 15); // 0.5s * 30fps
        expect(rectLayer['op'], 105); // 3.5s * 30fps

        // Verify ks keyframed properties: p, s (non-uniform), r, o, a, sk + bezier + step hold.
        final ks = rectLayer['ks'] as Map<String, dynamic>;
        final posProp = ks['p'] as Map<String, dynamic>;
        expect(posProp['a'], 1);
        final posFrames = (posProp['k'] as List).cast<Map<String, dynamic>>();
        expect(posFrames.length, 3);
        // Segment 0 -> 1 uses customBezier (0.2, 0.85, 0.3, 1.0)
        expect((posFrames[0]['o'] as Map)['x'], [0.2, 0.2, 0.2]);
        expect((posFrames[0]['o'] as Map)['y'], [0.85, 0.85, 0.85]);
        expect((posFrames[0]['i'] as Map)['x'], [0.3, 0.3, 0.3]);
        expect((posFrames[0]['i'] as Map)['y'], [1.0, 1.0, 1.0]);
        // Segment 1 -> 2 uses MotionEasing.step => hold keyframe h: 1
        expect(posFrames[1]['h'], 1);

        final scaleProp = ks['s'] as Map<String, dynamic>;
        expect(scaleProp['a'], 1);
        final scaleFrames = (scaleProp['k'] as List)
            .cast<Map<String, dynamic>>();
        expect(scaleFrames[0]['s'], [80.0, 120.0, 100]);
        expect(scaleFrames[1]['s'], [125.0, 90.0, 100]);

        expect((ks['r'] as Map)['a'], 1);
        expect((ks['o'] as Map)['a'], 1);
        expect((ks['a'] as Map)['a'], 1);
        expect((ks['sk'] as Map)['a'], 1);

        // Verify shape group contains rc, fl, st.
        final rectGroup = ((rectLayer['shapes'] as List).first as Map);
        final rectItems = (rectGroup['it'] as List)
            .cast<Map<String, dynamic>>();
        expect(rectItems.any((it) => it['ty'] == 'rc'), isTrue);
        expect(rectItems.any((it) => it['ty'] == 'fl'), isTrue);
        expect(rectItems.any((it) => it['ty'] == 'st'), isTrue);

        // Verify ellipse shape uses 'el'.
        final ellipseLayer = layerByName('Dot');
        expect(ellipseLayer['ty'], 4);
        expect(ellipseLayer['parent'], groupLayer['ind']);
        final ellipseItems =
            (((ellipseLayer['shapes'] as List).first as Map)['it'] as List)
                .cast<Map<String, dynamic>>();
        expect(ellipseItems.any((it) => it['ty'] == 'el'), isTrue);

        // Verify vector path uses 'sh' with v/i/o/c + 'tm' trim path.
        final vecLayer = layerByName('Signature Path');
        expect(vecLayer['ty'], 4);
        final vecItems =
            (((vecLayer['shapes'] as List).first as Map)['it'] as List)
                .cast<Map<String, dynamic>>();
        final shItem = vecItems.firstWhere((it) => it['ty'] == 'sh');
        final pathData = (shItem['ks'] as Map)['k'] as Map<String, dynamic>;
        expect(pathData['c'], isFalse);
        expect((pathData['v'] as List).length, 2);
        expect((pathData['o'] as List).first, [25.0, -20.0]);
        expect((pathData['i'] as List).last, [-25.0, 20.0]);

        final tmItem = vecItems.firstWhere((it) => it['ty'] == 'tm');
        expect((tmItem['s'] as Map)['a'], 1);
        expect((tmItem['e'] as Map)['a'], 1);
      },
    );

    test(
      'MotionClipExporter.exportLottieJson saves Bodymovin JSON with lottieJson format',
      () async {
        final saver = _CapturingFileSaver();
        final node = CanvasNode(
          id: 'box',
          type: NodeType.rectangle,
          x: 0,
          y: 0,
          width: 100,
          height: 80,
          payload: ShapePayload(),
        );
        const timeline = MotionTimelineState(durationSeconds: 2.0, fps: 24);
        final result = await MotionClipExporter.exportLottieJson(
          baseNodes: [node],
          timeline: timeline,
          fileSaver: saver,
        );
        expect(result.outcome, ExportSaveOutcome.saved);
        expect(result.format, MotionExportFormat.lottieJson);
        expect(result.frameCount, 48);
        expect(result.byteLength, greaterThan(0));
        expect(saver.savedFileName, 'varian-motion.lottie.json');
        expect(saver.savedMimeType, 'application/json');
        final parsed =
            jsonDecode(utf8.decode(saver.savedBytes!)) as Map<String, dynamic>;
        expect(parsed['v'], '5.7.14');
      },
    );

    testWidgets('MotionExportDialog exposes and selects Lottie format', (
      tester,
    ) async {
      MotionExportConfig? chosen;
      await tester.pumpWidget(
        testApp(
          Builder(
            builder: (context) => ElevatedButton(
              onPressed: () async {
                chosen = await MotionExportDialog.show(
                  context,
                  timeline: const MotionTimelineState(durationSeconds: 3.0),
                  videoCapability: const VideoExportCapability(
                    supportedFormats: <VideoExportFormat>{
                      VideoExportFormat.mp4,
                      VideoExportFormat.webm,
                    },
                    reason: 'Ready',
                  ),
                );
              },
              child: const Text('Open Export'),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Export'));
      await tester.pumpAndSettle();

      final lottieChip = find.byKey(
        const ValueKey('motion-export-format-lottieJson'),
      );
      expect(lottieChip, findsOneWidget);
      await tester.tap(lottieChip);
      await tester.pumpAndSettle();

      expect(find.textContaining('Bodymovin v5.7+'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('motion-export-confirm')));
      await tester.pumpAndSettle();

      expect(chosen, isNotNull);
      expect(chosen!.format, MotionExportFormat.lottieJson);
    });
  });

  group('Multi-Keyframe Codegen (all 5 frameworks)', () {
    DevIrNode buildMultiKeyframeIr() {
      final node = CanvasNode(
        id: 'card-anim',
        type: NodeType.rectangle,
        x: 0,
        y: 0,
        width: 240,
        height: 120,
        name: 'Hero Card',
        payload: ShapePayload(cornerRadius: 12),
      );
      final keyframes = <MotionKeyframe>[
        const MotionKeyframe(
          timeSeconds: 0.0,
          dx: 0,
          dy: 40,
          scaleX: 0.80,
          scaleY: 0.90,
          skewX: -4.0,
          rotationDeg: -10,
          opacity: 0.0,
          blurSigma: 6.0,
        ),
        const MotionKeyframe(
          timeSeconds: 0.5,
          dx: 35,
          dy: -12,
          scaleX: 1.15,
          scaleY: 0.95,
          skewX: 6.0,
          rotationDeg: 15,
          opacity: 0.70,
          blurSigma: 2.0,
          easing: MotionEasing.cubicBezier,
          cubicBezier: MotionCubicBezier(0.22, 1.0, 0.36, 1.0),
        ),
        const MotionKeyframe(
          timeSeconds: 1.2,
          dx: -18,
          dy: 6,
          scaleX: 0.92,
          scaleY: 1.08,
          skewX: -2.0,
          rotationDeg: -5,
          opacity: 0.90,
          blurSigma: 0.0,
          easing: MotionEasing.spring,
          springParams: MotionSpringParams(
            mass: 1.2,
            stiffness: 240.0,
            damping: 16.0,
          ),
        ),
        const MotionKeyframe(
          timeSeconds: 2.0,
          dx: 0,
          dy: 0,
          scaleX: 1.00,
          scaleY: 1.00,
          skewX: 0.0,
          rotationDeg: 0,
          opacity: 1.0,
          blurSigma: 0.0,
          easing: MotionEasing.linear,
        ),
      ];
      return DevLayoutIrBuilder.build(
        root: node,
        allNodes: [node],
        motionTimeline: MotionTimelineState(
          durationSeconds: 2.0,
          tracks: {
            node.id: NodeMotionTrack(nodeId: node.id, keyframes: keyframes),
          },
        ),
      );
    }

    test(
      'CSS emits every keyframe stop, per-stop timing-function, and extended transforms',
      () {
        final code = DevRecursiveCodegen.generateMotionCode(
          buildMultiKeyframeIr(),
          DevMotionTarget.css,
        );
        expect(code, contains('0% {'));
        expect(code, contains('25% {'));
        expect(code, contains('60% {'));
        expect(code, contains('100% {'));
        expect(
          code,
          contains(
            'animation-timing-function: cubic-bezier(0.220, 1.000, 0.360, 1.000)',
          ),
        );
        expect(code, contains('animation-timing-function: linear'));
        expect(code, contains('scaleX(1.15) scaleY(0.95)'));
        expect(code, contains('skewX(6.0deg)'));
        expect(code, contains('filter: blur(6.0px)'));
      },
    );

    test(
      'Framer Motion emits full keyframe arrays, times, and per-segment ease',
      () {
        final code = DevRecursiveCodegen.generateMotionCode(
          buildMultiKeyframeIr(),
          DevMotionTarget.framerMotion,
        );
        expect(code, contains('x: [0, 35, -18, 0]'));
        expect(code, contains('y: [40, -12, 6, 0]'));
        expect(code, contains('scaleX: [0.80, 1.15, 0.92, 1.00]'));
        expect(code, contains('scaleY: [0.90, 0.95, 1.08, 1.00]'));
        expect(code, contains('rotate: [-10, 15, -5, 0]'));
        expect(code, contains('opacity: [0.00, 0.70, 0.90, 1.00]'));
        expect(code, contains('times: [0.000, 0.250, 0.600, 1.000]'));
        expect(code, contains('[0.220, 1.000, 0.360, 1.000]'));
        expect(code, contains("'linear'"));
      },
    );

    test(
      'GSAP emits gsap.timeline() with chained .to() calls for all segments',
      () {
        final code = DevRecursiveCodegen.generateMotionCode(
          buildMultiKeyframeIr(),
          DevMotionTarget.gsap,
        );
        expect(code, contains('gsap.timeline()'));
        expect(code, contains('tl.set(target'));
        expect('tl.to(target'.allMatches(code).length, 3);
        expect(code, contains('duration: 0.500'));
        expect(code, contains('duration: 0.700'));
        expect(code, contains('duration: 0.800'));
        expect(
          code,
          contains("ease: 'cubic-bezier(0.220, 1.000, 0.360, 1.000)'"),
        );
        expect(code, contains("ease: 'none'"));
        expect(code, contains('x: 35'));
        expect(code, contains('x: -18'));
      },
    );

    test(
      'Flutter emits TweenSequence with TweenSequenceItem per segment and Cubic curve',
      () {
        final code = DevRecursiveCodegen.generateMotionCode(
          buildMultiKeyframeIr(),
          DevMotionTarget.flutterAnimate,
        );
        expect(code, contains('TweenSequence<double>'));
        expect(code, contains('TweenSequenceItem<double>'));
        expect(code, contains('const Cubic(0.220, 1.000, 0.360, 1.000)'));
        expect(code, contains('Curves.easeOutBack'));
        expect(code, contains('Curves.linear'));
        expect(code, contains('begin: 0.000, end: 35.000'));
        expect(code, contains('begin: 35.000, end: -18.000'));
        expect(code, contains('begin: -18.000, end: 0.000'));
      },
    );

    test(
      'SwiftUI emits KeyframeAnimator with KeyframeTracks and Cubic/Spring/Linear keyframes',
      () {
        final code = DevRecursiveCodegen.generateMotionCode(
          buildMultiKeyframeIr(),
          DevMotionTarget.swiftUi,
        );
        expect(code, contains('KeyframeAnimator('));
        expect(code, contains(r'KeyframeTrack(\.dx)'));
        expect(code, contains(r'KeyframeTrack(\.scaleX)'));
        expect(code, contains('CubicKeyframe(35.000, duration: 0.500)'));
        expect(
          code,
          contains(
            'SpringKeyframe(-18.000, duration: 0.700, spring: Spring(mass: 1.20, stiffness: 240.0, damping: 16.00))',
          ),
        );
        expect(code, contains('LinearKeyframe(0.000, duration: 0.800)'));
      },
    );
  });

  group('Prototype State Machine & PresentationScreen MotionStateRange bridge', () {
    test(
      'PrototypeAction.playMotionState serializes cleanly and validates via PrototypeInteractionEngine',
      () {
        const ix = PrototypeInteraction(
          id: 'ix-motion',
          trigger: PrototypeTrigger.tap,
          action: PrototypeAction.playMotionState,
          motionStateId: 'expand-card',
        );
        expect(ix.isValid, isTrue);
        final roundTripped = PrototypeInteraction.fromJson(ix.toJson());
        expect(roundTripped.action, PrototypeAction.playMotionState);
        expect(roundTripped.motionStateId, 'expand-card');

        final buttonNode = CanvasNode(
          id: 'btn-1',
          type: NodeType.rectangle,
          x: 20,
          y: 20,
          width: 120,
          height: 48,
          payload: ShapePayload(),
          prototypeInteractions: const [ix],
        );
        final exec = PrototypeInteractionEngine([
          buttonNode,
        ]).resolve(nodeId: 'btn-1', trigger: PrototypeTrigger.tap);
        expect(exec.applied, isTrue);
        expect(exec.action, PrototypeAction.playMotionState);
        expect(exec.motionStateId, 'expand-card');
      },
    );

    testWidgets(
      'PresentationScreen plays MotionStateRange via playMotionState interaction',
      (tester) async {
        final frame = CanvasNode(
          id: 'frame-main',
          type: NodeType.frame,
          x: 0,
          y: 0,
          width: 800,
          height: 600,
          payload: FramePayload(name: 'Interactive'),
        );
        final triggerButton = CanvasNode(
          id: 'btn-trigger',
          type: NodeType.rectangle,
          x: 40,
          y: 40,
          width: 240,
          height: 120,
          parentId: 'frame-main',
          name: 'Play Expand',
          payload: ShapePayload(fill: const Color(0xFF2563EB)),
          prototypeInteractions: const [
            PrototypeInteraction(
              id: 'ix-play',
              trigger: PrototypeTrigger.tap,
              action: PrototypeAction.playMotionState,
              motionStateId: 'expand',
            ),
          ],
        );
        final doc = CanvasDocument(
          projectId: 'doc-proto-motion',
          updatedAt: DateTime.utc(2026, 12, 28),
          nodes: [frame, triggerButton],
        );
        final motionTimeline = MotionTimelineState(
          durationSeconds: 3.0,
          fps: 30,
          stateRanges: const [
            MotionStateRange(
              id: 'expand',
              name: 'Expand',
              startSeconds: 0.0,
              endSeconds: 0.4,
            ),
          ],
          tracks: {
            'btn-trigger': const NodeMotionTrack(
              nodeId: 'btn-trigger',
              keyframes: [
                MotionKeyframe(timeSeconds: 0.0, dx: 0),
                MotionKeyframe(
                  timeSeconds: 0.4,
                  dx: 160,
                  easing: MotionEasing.linear,
                ),
              ],
            ),
          },
        );

        await tester.pumpWidget(
          testApp(
            PresentationScreen(document: doc, motionTimeline: motionTimeline),
          ),
        );
        await tester.pumpAndSettle();

        // Trigger the semantic hotspot button for 'Play Expand'.
        final hotspot = find.semantics.byLabel('Play Expand');
        expect(hotspot, findsOneWidget);
        tester.semantics.tap(hotspot);
        await tester.pump();
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 50));
        }

        expect(find.text('STATE expand'), findsOneWidget);

        // Verify the rendered CanvasPainter received the evaluated translated node.
        final customPaints = tester
            .widgetList<CustomPaint>(find.byType(CustomPaint))
            .where((cp) => cp.painter is CanvasPainter);
        final painter = customPaints.first.painter! as CanvasPainter;
        final evaluatedBtn = painter.nodes.firstWhere(
          (n) => n.id == 'btn-trigger',
        );
        expect(evaluatedBtn.x, closeTo(200.0, 0.5));
      },
    );

    testWidgets(
      'PresentationScreen also plays matching MotionStateRange when PrototypeAction.setState fires',
      (tester) async {
        final frame = CanvasNode(
          id: 'frame-set-state',
          type: NodeType.frame,
          x: 0,
          y: 0,
          width: 800,
          height: 600,
          payload: FramePayload(name: 'SetState Motion'),
        );
        final triggerButton = CanvasNode(
          id: 'btn-state',
          type: NodeType.rectangle,
          x: 40,
          y: 40,
          width: 240,
          height: 120,
          parentId: 'frame-set-state',
          name: 'Activate Glow',
          payload: ShapePayload(fill: const Color(0xFF10B981)),
          prototypeInteractions: const [
            PrototypeInteraction(
              id: 'ix-state',
              trigger: PrototypeTrigger.tap,
              action: PrototypeAction.setState,
              stateId: 'glow-state',
            ),
          ],
        );
        final doc = CanvasDocument(
          projectId: 'doc-set-state-motion',
          updatedAt: DateTime.utc(2026, 12, 28),
          nodes: [frame, triggerButton],
        );
        final motionTimeline = MotionTimelineState(
          durationSeconds: 2.0,
          fps: 30,
          stateRanges: const [
            MotionStateRange(
              id: 'glow-state',
              name: 'Glow',
              startSeconds: 0.0,
              endSeconds: 0.3,
            ),
          ],
          tracks: {
            'btn-state': const NodeMotionTrack(
              nodeId: 'btn-state',
              keyframes: [
                MotionKeyframe(timeSeconds: 0.0, dy: 0),
                MotionKeyframe(
                  timeSeconds: 0.3,
                  dy: 120,
                  easing: MotionEasing.linear,
                ),
              ],
            ),
          },
        );

        await tester.pumpWidget(
          testApp(
            PresentationScreen(document: doc, motionTimeline: motionTimeline),
          ),
        );
        await tester.pumpAndSettle();

        final hotspot = find.semantics.byLabel('Activate Glow');
        expect(hotspot, findsOneWidget);
        tester.semantics.tap(hotspot);
        await tester.pump();
        for (var i = 0; i < 8; i++) {
          await tester.pump(const Duration(milliseconds: 50));
        }

        expect(find.text('STATE glow-state'), findsOneWidget);
        final customPaints = tester
            .widgetList<CustomPaint>(find.byType(CustomPaint))
            .where((cp) => cp.painter is CanvasPainter);
        final painter = customPaints.first.painter! as CanvasPainter;
        final evaluatedBtn = painter.nodes.firstWhere(
          (n) => n.id == 'btn-state',
        );
        expect(evaluatedBtn.y, closeTo(160.0, 0.5));
      },
    );
  });

  group('Decks Live Slide Motion (DeckPresentOverlay)', () {
    List<CanvasNode> buildDeckNodes() => [
      CanvasNode(
        id: 'slide-1',
        type: NodeType.frame,
        x: 0,
        y: 0,
        width: 960,
        height: 540,
        payload: FramePayload(
          name: 'Slide 1',
          deckTransition: DeckSlideTransition.none,
        ),
      ),
      CanvasNode(
        id: 'slide-1-box',
        type: NodeType.rectangle,
        x: 100,
        y: 120,
        width: 120,
        height: 80,
        parentId: 'slide-1',
        payload: ShapePayload(fill: const Color(0xFF3B82F6)),
      ),
      CanvasNode(
        id: 'slide-2',
        type: NodeType.frame,
        x: 1100,
        y: 0,
        width: 960,
        height: 540,
        payload: FramePayload(
          name: 'Slide 2',
          deckTransition: DeckSlideTransition.none,
        ),
      ),
      CanvasNode(
        id: 'slide-2-box',
        type: NodeType.rectangle,
        x: 1200,
        y: 120,
        width: 120,
        height: 80,
        parentId: 'slide-2',
        payload: ShapePayload(fill: const Color(0xFF10B981)),
      ),
    ];

    MotionTimelineState buildDeckMotion() => MotionTimelineState(
      durationSeconds: 1.0,
      fps: 30,
      isLooping: false,
      tracks: {
        'slide-1-box': const NodeMotionTrack(
          nodeId: 'slide-1-box',
          keyframes: [
            MotionKeyframe(timeSeconds: 0.0, dx: 0),
            MotionKeyframe(
              timeSeconds: 0.5,
              dx: 200,
              easing: MotionEasing.linear,
            ),
          ],
        ),
        'slide-2-box': const NodeMotionTrack(
          nodeId: 'slide-2-box',
          keyframes: [
            MotionKeyframe(timeSeconds: 0.0, dx: 0),
            MotionKeyframe(
              timeSeconds: 0.5,
              dx: 180,
              easing: MotionEasing.linear,
            ),
          ],
        ),
      },
    );

    CanvasNode? paintedNodeById(WidgetTester tester, String id) {
      for (final cp in tester.widgetList<CustomPaint>(
        find.byType(CustomPaint),
      )) {
        final painter = cp.painter;
        if (painter is CanvasPainter) {
          for (final n in painter.nodes) {
            if (n.id == id) return n;
          }
        }
      }
      return null;
    }

    testWidgets(
      'animates slide nodes via MotionTimelineEngine and resets on slide navigation',
      (tester) async {
        final nodes = buildDeckNodes();
        final slides = [nodes[0], nodes[2]];

        await tester.pumpWidget(
          testApp(
            DeckPresentOverlay(
              allPageNodes: nodes,
              slides: slides,
              motionTimeline: buildDeckMotion(),
              onClose: () {},
            ),
          ),
        );

        await tester.pump();
        final initialBox = paintedNodeById(tester, 'slide-1-box');
        expect(initialBox, isNotNull);
        expect(initialBox!.x, closeTo(100.0, 1.0));

        // Advance ticker 300ms -> slide-1-box moves smoothly rightwards.
        await tester.pump(const Duration(milliseconds: 50));
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pump(const Duration(milliseconds: 100));

        final animatedBox = paintedNodeById(tester, 'slide-1-box');
        expect(animatedBox, isNotNull);
        expect(animatedBox!.x, greaterThan(180.0));

        // Navigate to Slide 2 -> ticker resets to 0s, then animates slide-2-box.
        await tester.tap(find.byKey(const ValueKey('deck-present-next-btn')));
        await tester.pump();
        final slide2Initial = paintedNodeById(tester, 'slide-2-box');
        expect(slide2Initial, isNotNull);
        expect(slide2Initial!.x, closeTo(1200.0, 1.0));

        await tester.pump(const Duration(milliseconds: 50));
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pump(const Duration(milliseconds: 100));
        final slide2Animated = paintedNodeById(tester, 'slide-2-box');
        expect(slide2Animated, isNotNull);
        expect(slide2Animated!.x, greaterThan(1240.0));
      },
    );

    testWidgets(
      'skips live slide motion ticker when MediaQuery.disableAnimationsOf is true',
      (tester) async {
        final nodes = buildDeckNodes();
        final slides = [nodes[0]];

        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(
              size: Size(1280, 800),
              disableAnimations: true,
            ),
            child: testApp(
              DeckPresentOverlay(
                allPageNodes: nodes,
                slides: slides,
                motionTimeline: buildDeckMotion(),
                onClose: () {},
              ),
            ),
          ),
        );

        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pump(const Duration(milliseconds: 200));

        final box = paintedNodeById(tester, 'slide-1-box');
        expect(box, isNotNull);
        expect(box!.x, closeTo(100.0, 0.5));
      },
    );
  });
}
