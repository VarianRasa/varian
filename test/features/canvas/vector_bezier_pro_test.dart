import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/vector_path_payload.dart';
import 'package:varian/domain/models/viewport.dart' as model;
import 'package:varian/features/canvas/domain/vector_path_editing.dart';
import 'package:varian/features/canvas/presentation/painters/canvas_painter.dart';
import 'package:varian/features/canvas/presentation/widgets/vector_path_tools_dialog.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/utils/hit_tester.dart';

import '../../test_app.dart';

VectorPathPayload _rectPath({
  double left = 0,
  double top = 0,
  double width = 100,
  double height = 100,
}) {
  return VectorPathPayload(
    points: [
      BezierPoint(point: Offset(left, top), type: PointType.corner),
      BezierPoint(point: Offset(left + width, top), type: PointType.corner),
      BezierPoint(
        point: Offset(left + width, top + height),
        type: PointType.corner,
      ),
      BezierPoint(point: Offset(left, top + height), type: PointType.corner),
    ],
    isClosed: true,
  );
}

VectorPathPayload _circlePath({
  required Offset center,
  required double radius,
}) {
  const k = 0.5522847498307936;
  final h = radius * k;
  return VectorPathPayload(
    points: [
      BezierPoint(
        point: Offset(center.dx, center.dy - radius),
        handleIn: Offset(-h, 0),
        handleOut: Offset(h, 0),
        type: PointType.mirrored,
      ),
      BezierPoint(
        point: Offset(center.dx + radius, center.dy),
        handleIn: Offset(0, -h),
        handleOut: Offset(0, h),
        type: PointType.mirrored,
      ),
      BezierPoint(
        point: Offset(center.dx, center.dy + radius),
        handleIn: Offset(h, 0),
        handleOut: Offset(-h, 0),
        type: PointType.mirrored,
      ),
      BezierPoint(
        point: Offset(center.dx - radius, center.dy),
        handleIn: Offset(0, h),
        handleOut: Offset(0, -h),
        type: PointType.mirrored,
      ),
    ],
    isClosed: true,
  );
}

void main() {
  group('Curve-preserving Bezier booleans', () {
    test(
      'rectangle intersection preserves exact sharp corners without polygon soup',
      () {
        final result = VectorPathEditing.booleanCombine(
          _rectPath(left: 0, top: 0, width: 100, height: 100),
          _rectPath(left: 40, top: 30, width: 100, height: 100),
          VectorBooleanOperation.intersect,
        );

        expect(result.allSubpaths, hasLength(1));
        final contour = result.allSubpaths.single;
        // Exact rectangle has 4 corner anchors (not 35+ sampled 8px segments).
        expect(contour.length, 4);
        expect(contour.every((p) => p.type == PointType.corner), isTrue);
        expect(
          contour.every(
            (p) => p.handleIn == Offset.zero && p.handleOut == Offset.zero,
          ),
          isTrue,
        );

        final bounds = result.toPath().getBounds();
        expect(bounds.left, closeTo(40, 0.5));
        expect(bounds.top, closeTo(30, 0.5));
        expect(bounds.right, closeTo(100, 0.5));
        expect(bounds.bottom, closeTo(100, 0.5));
      },
    );

    test(
      'circle union fits smooth cubic Beziers with real handles and cusp corners',
      () {
        final c1 = _circlePath(center: const Offset(50, 50), radius: 50);
        final c2 = _circlePath(center: const Offset(100, 50), radius: 50);

        final result = VectorPathEditing.booleanCombine(
          c1,
          c2,
          VectorBooleanOperation.union,
        );

        expect(result.allSubpaths, hasLength(1));
        final contour = result.allSubpaths.single;
        expect(contour.length, lessThanOrEqualTo(24));
        expect(contour.length, greaterThanOrEqualTo(4));

        final curvedPoints = contour.where(
          (p) => p.handleIn != Offset.zero || p.handleOut != Offset.zero,
        );
        expect(curvedPoints, isNotEmpty);

        // Should have disconnected cusps where the two circles intersect.
        expect(contour.any((p) => p.type == PointType.disconnected), isTrue);

        final bounds = result.toPath().getBounds();
        expect(bounds.left, closeTo(0, 1.5));
        expect(bounds.top, closeTo(0, 1.5));
        expect(bounds.right, closeTo(150, 1.5));
        expect(bounds.bottom, closeTo(100, 1.5));

        final restored = VectorPathPayload.fromJson(result.toJson());
        expect(restored.allSubpaths.single.length, contour.length);
      },
    );

    test('smooth closed circle union preserves mirrored cubic handles', () {
      final outer = _circlePath(center: const Offset(60, 60), radius: 60);
      final inner = _circlePath(center: const Offset(60, 60), radius: 25);

      final result = VectorPathEditing.booleanCombine(
        outer,
        inner,
        VectorBooleanOperation.union,
      );

      final contour = result.allSubpaths.single;
      expect(contour.length, lessThanOrEqualTo(8));
      expect(
        contour.every(
          (p) => p.handleIn != Offset.zero && p.handleOut != Offset.zero,
        ),
        isTrue,
      );
      expect(contour.any((p) => p.type == PointType.mirrored), isTrue);

      final bounds = result.toPath().getBounds();
      expect(bounds.width, closeTo(120, 2.0));
      expect(bounds.height, closeTo(120, 2.0));
    });

    test(
      'circle minus rectangle preserves mixed straight and curved segments within point cap',
      () {
        final circle = _circlePath(center: const Offset(60, 60), radius: 50);
        final cutout = _rectPath(left: 60, top: 0, width: 80, height: 120);

        final result = VectorPathEditing.booleanCombine(
          circle,
          cutout,
          VectorBooleanOperation.difference,
        );

        expect(result.allSubpaths, isNotEmpty);
        final totalPoints = result.allSubpaths.fold<int>(
          0,
          (sum, c) => sum + c.length,
        );
        expect(totalPoints, lessThanOrEqualTo(4096));
        final contour = result.allSubpaths.single;
        // Contains at least one curved handle AND at least one straight-to-curve junction.
        expect(
          contour.any(
            (p) => p.handleIn != Offset.zero || p.handleOut != Offset.zero,
          ),
          isTrue,
        );
        expect(contour.any((p) => p.type == PointType.disconnected), isTrue);
        final bounds = result.toPath().getBounds();
        expect(bounds.left, closeTo(10, 1.5));
        expect(bounds.right, closeTo(60, 1.5));
        expect(bounds.top, closeTo(10, 1.5));
        expect(bounds.bottom, closeTo(110, 1.5));
      },
    );

    test('xor produces multi-subpath compound contours', () {
      final a = _rectPath(left: 0, top: 0, width: 100, height: 100);
      final b = _rectPath(left: 25, top: 25, width: 50, height: 50);

      final result = VectorPathEditing.booleanCombine(
        a,
        b,
        VectorBooleanOperation.xor,
      );

      expect(result.allSubpaths.length, 2);
      expect(result.allSubpathClosed, everyElement(isTrue));
      expect(VectorPathPayload.fromJson(result.toJson()).subpaths.length, 2);
    });
  });

  group('Multi-subpath HitTester', () {
    test(
      'identifies subpathIndex, pointIndex, and handleKind across contours',
      () {
        final payload = VectorPathPayload(
          subpaths: [
            [
              const BezierPoint(
                point: Offset(10, 10),
                handleOut: Offset(20, 0),
                type: PointType.disconnected,
              ),
              const BezierPoint(point: Offset(60, 10), type: PointType.corner),
            ],
            [
              const BezierPoint(
                point: Offset(10, 80),
                handleIn: Offset(0, -18),
                handleOut: Offset(0, 18),
                type: PointType.mirrored,
              ),
              const BezierPoint(point: Offset(80, 80), type: PointType.corner),
            ],
          ],
          subpathClosed: const [false, false],
          isClosed: false,
        );
        final node = CanvasNode(
          id: 'vec-multi',
          type: NodeType.vectorPath,
          x: 100,
          y: 200,
          width: 100,
          height: 100,
          payload: payload,
        );

        // Subpath 0 handleOut at (100+10+20, 200+10) = (130, 210)
        final hitOut = CanvasHitTester.hitTestVectorControl(
          node,
          const Offset(130, 210),
          zoom: 1.0,
        );
        expect(hitOut, isNotNull);
        expect(hitOut!.subpathIndex, 0);
        expect(hitOut.pointIndex, 0);
        expect(hitOut.handleKind, ResizeHandle.vectorHandleOut);

        // Subpath 1 handleIn at (100+10, 200+80-18) = (110, 262)
        final hitIn = CanvasHitTester.hitTestVectorControl(
          node,
          const Offset(110, 262),
          zoom: 1.0,
        );
        expect(hitIn, isNotNull);
        expect(hitIn!.subpathIndex, 1);
        expect(hitIn.pointIndex, 0);
        expect(hitIn.handleKind, ResizeHandle.vectorHandleIn);

        // Subpath 1 anchor 1 at (100+80, 200+80) = (180, 280)
        final hitAnchor = CanvasHitTester.hitTestVectorControl(
          node,
          const Offset(180, 280),
          zoom: 1.0,
        );
        expect(hitAnchor, isNotNull);
        expect(hitAnchor!.subpathIndex, 1);
        expect(hitAnchor.pointIndex, 1);
        expect(hitAnchor.handleKind, ResizeHandle.vectorAnchor);

        // Backward-compatible hitTestHandle still returns (nodeId, handleKind).
        final compat = CanvasHitTester.hitTestHandle(
          [node],
          {'vec-multi'},
          const Offset(180, 280),
          1.0,
        );
        expect(compat, ('vec-multi', ResizeHandle.vectorAnchor));
      },
    );

    test('supports rotated vector path nodes', () {
      final node = CanvasNode(
        id: 'vec-rot',
        type: NodeType.vectorPath,
        x: 0,
        y: 0,
        width: 100,
        height: 100,
        rotation: math.pi / 2,
        payload: VectorPathPayload(
          points: const [
            BezierPoint(point: Offset(100, 50), type: PointType.corner),
            BezierPoint(point: Offset(50, 50), type: PointType.corner),
          ],
          isClosed: false,
        ),
      );
      // Center is (50, 50); (100, 50) rotated +90 deg around (50, 50) lands at (50, 100).
      final hit = CanvasHitTester.hitTestVectorControl(
        node,
        const Offset(50, 100),
        zoom: 1.0,
      );
      expect(hit, isNotNull);
      expect(hit!.subpathIndex, 0);
      expect(hit.pointIndex, 0);
      expect(hit.handleKind, ResizeHandle.vectorAnchor);
    });
  });

  group('Selected anchor highlighting & single-transaction drag', () {
    test(
      'CanvasPainter highlights selectedVectorAnchor on second subpath',
      () async {
        final node = CanvasNode(
          id: 'vec-highlight',
          type: NodeType.vectorPath,
          x: 0,
          y: 0,
          width: 120,
          height: 120,
          payload: VectorPathPayload(
            subpaths: [
              [
                const BezierPoint(
                  point: Offset(20, 20),
                  type: PointType.corner,
                ),
                const BezierPoint(
                  point: Offset(100, 20),
                  type: PointType.corner,
                ),
                const BezierPoint(
                  point: Offset(100, 40),
                  type: PointType.corner,
                ),
              ],
              [
                const BezierPoint(
                  point: Offset(20, 80),
                  type: PointType.corner,
                ),
                const BezierPoint(
                  point: Offset(100, 80),
                  type: PointType.corner,
                ),
                const BezierPoint(
                  point: Offset(60, 110),
                  type: PointType.corner,
                ),
              ],
            ],
            subpathClosed: const [true, true],
          ),
        );

        Future<ui.Image> paintWithAnchor(
          ({int subpathIndex, int pointIndex})? anchor,
        ) async {
          final recorder = ui.PictureRecorder();
          final canvas = Canvas(recorder);
          CanvasPainter(
            nodes: [node],
            viewport: const model.Viewport(),
            selectedNodeIds: {'vec-highlight'},
            selectedVectorAnchor: anchor,
            renderEdges: false,
          ).paint(canvas, const Size(120, 120));
          final pic = recorder.endRecording();
          final img = await pic.toImage(120, 120);
          pic.dispose();
          return img;
        }

        final withoutHighlight = await paintWithAnchor(null);
        final withHighlight = await paintWithAnchor((
          subpathIndex: 1,
          pointIndex: 2,
        ));
        final aBytes = await withoutHighlight.toByteData();
        final bBytes = await withHighlight.toByteData();
        expect(aBytes, isNotNull);
        expect(bBytes, isNotNull);
        expect(
          aBytes!.buffer.asUint8List(),
          isNot(equals(bBytes!.buffer.asUint8List())),
        );
        withoutHighlight.dispose();
        withHighlight.dispose();
      },
    );

    test('multi-step transient anchor drag commits a single undo entry', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final initialPayload = VectorPathPayload(
        subpaths: [
          [
            const BezierPoint(point: Offset(0, 0), type: PointType.corner),
            const BezierPoint(point: Offset(50, 0), type: PointType.corner),
          ],
          [
            const BezierPoint(point: Offset(0, 50), type: PointType.corner),
            const BezierPoint(point: Offset(50, 50), type: PointType.corner),
          ],
        ],
        subpathClosed: const [false, false],
        isClosed: false,
      );
      final initialNode = CanvasNode(
        id: 'vec-tx',
        type: NodeType.vectorPath,
        x: 10,
        y: 10,
        width: 100,
        height: 100,
        payload: initialPayload,
      );

      final notifier = container.read(documentNodesProvider.notifier);
      notifier.setNodes([initialNode], clearSelection: false);
      expect(container.read(historyProvider).undoStack, isEmpty);

      notifier.beginTransaction(name: 'Move vector anchor');
      var latest = initialNode;
      for (var step = 1; step <= 10; step++) {
        latest = latest.copyWith(
          payload: VectorPathEditing.updateAnchor(
            latest.payload as VectorPathPayload,
            subpathIndex: 1,
            pointIndex: 1,
            point: Offset(50.0 + step * 3.0, 50.0 + step * 2.0),
          ),
        );
        notifier.updateTransientNode(latest);
      }
      // Still zero undo entries during live transient drag.
      expect(container.read(historyProvider).undoStack, isEmpty);

      notifier.updateNode(latest, historyFrom: initialNode);
      notifier.commitTransaction();

      expect(container.read(historyProvider).undoStack, hasLength(1));
      final afterDrag =
          container.read(documentNodesProvider).single.payload
              as VectorPathPayload;
      expect(afterDrag.allSubpaths[1][1].point, const Offset(80, 70));

      notifier.undo();
      final afterUndo =
          container.read(documentNodesProvider).single.payload
              as VectorPathPayload;
      expect(afterUndo.allSubpaths[1][1].point, const Offset(50, 50));
    });
  });

  group('VectorPathToolsDialog multi-subpath target selection', () {
    testWidgets(
      'uses initial anchor and lets user change contour & anchor target',
      (tester) async {
        final payload = VectorPathPayload(
          subpaths: [
            [
              const BezierPoint(point: Offset(0, 0), type: PointType.corner),
              const BezierPoint(point: Offset(40, 0), type: PointType.corner),
              const BezierPoint(point: Offset(40, 40), type: PointType.corner),
              const BezierPoint(point: Offset(0, 40), type: PointType.corner),
            ],
            [
              const BezierPoint(point: Offset(60, 0), type: PointType.corner),
              const BezierPoint(point: Offset(100, 0), type: PointType.corner),
              const BezierPoint(point: Offset(100, 40), type: PointType.corner),
              const BezierPoint(point: Offset(60, 40), type: PointType.corner),
            ],
          ],
          subpathClosed: const [true, true],
        );

        VectorPathToolTarget? capturedTarget;
        VectorPathToolAction? capturedAction;

        await tester.pumpWidget(
          ProviderScope(
            child: testApp(
              Builder(
                builder: (context) => UiButton(
                  onPressed: () async {
                    capturedAction = await showUiDialog<VectorPathToolAction>(
                      context: context,
                      builder: (_) => VectorPathToolsDialog(
                        payload: payload,
                        hasBooleanTarget: false,
                        initialSubpathIndex: 1,
                        initialPointIndex: 2,
                        onTargetSelected: (target) => capturedTarget = target,
                      ),
                    );
                  },
                  child: const Text('Open tools'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open tools'));
        await tester.pumpAndSettle();

        expect(
          tester
              .widget<Text>(find.byKey(const Key('vector-tools-subpath-value')))
              .data,
          '2 / 2',
        );
        expect(
          tester
              .widget<Text>(find.byKey(const Key('vector-tools-anchor-value')))
              .data,
          '3 / 4',
        );

        // Step anchor back to #2 (index 1)
        await tester.tap(find.byKey(const Key('vector-tools-anchor-prev')));
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<Text>(find.byKey(const Key('vector-tools-anchor-value')))
              .data,
          '2 / 4',
        );

        await tester.tap(find.text('Remove anchor #2'));
        await tester.pumpAndSettle();

        expect(capturedAction, VectorPathToolAction.removeAnchor);
        expect(capturedTarget, isNotNull);
        expect(capturedTarget!.subpathIndex, 1);
        expect(capturedTarget!.pointIndex, 1);
      },
    );
  });
}
