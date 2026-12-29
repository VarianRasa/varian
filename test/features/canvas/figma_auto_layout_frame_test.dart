import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/domain/canvas_precision.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/utils/auto_layout_engine.dart';

void main() {
  group('Figma Frame & Auto Layout Engine (Pillar 2)', () {
    test(
      'FramePayload and CanvasNodeConstraints round-trip new auto-layout fields',
      () {
        final fp = FramePayload(
          name: 'Card Row',
          layoutDirection: AutoLayoutDirection.horizontal,
          layoutAlign: AutoLayoutAlign.center,
          counterAxisAlign: AutoLayoutAlign.end,
          primaryAxisSizingMode: AutoLayoutSizingMode.hug,
          counterAxisSizingMode: AutoLayoutSizingMode.hug,
          layoutWrap: true,
          crossAxisSpacing: 20.0,
        );
        final restored = FramePayload.fromJson(fp.toJson());
        expect(restored.counterAxisAlign, AutoLayoutAlign.end);
        expect(restored.primaryAxisSizingMode, AutoLayoutSizingMode.hug);
        expect(restored.counterAxisSizingMode, AutoLayoutSizingMode.hug);
        expect(restored.layoutWrap, isTrue);
        expect(restored.crossAxisSpacing, 20.0);

        const c = CanvasNodeConstraints(
          horizontal: CanvasHorizontalConstraint.leftRight,
          vertical: CanvasVerticalConstraint.top,
          fillHorizontal: true,
          fillVertical: true,
        );
        final restoredC = CanvasNodeConstraints.fromJson(c.toJson());
        expect(restoredC.fillHorizontal, isTrue);
        expect(restoredC.fillVertical, isTrue);
      },
    );

    test(
      'Hug Contents resizes frame tightly around laid-out children + padding',
      () {
        final frame = CanvasNode(
          id: 'f1',
          type: NodeType.frame,
          x: 100,
          y: 100,
          width: 500,
          height: 400,
          payload: FramePayload(
            layoutDirection: AutoLayoutDirection.horizontal,
            itemSpacing: 10,
            paddingLeft: 16,
            paddingRight: 16,
            paddingTop: 12,
            paddingBottom: 12,
            primaryAxisSizingMode: AutoLayoutSizingMode.hug,
            counterAxisSizingMode: AutoLayoutSizingMode.hug,
          ),
        );
        final children = [
          CanvasNode(
            id: 'c1',
            type: NodeType.rectangle,
            parentId: 'f1',
            x: 0,
            y: 0,
            width: 80,
            height: 40,
            zIndex: 1,
            payload: ShapePayload(),
          ),
          CanvasNode(
            id: 'c2',
            type: NodeType.rectangle,
            parentId: 'f1',
            x: 0,
            y: 0,
            width: 60,
            height: 70,
            zIndex: 2,
            payload: ShapePayload(),
          ),
        ];

        final (nextFrame, nextChildren) = AutoLayoutEngine.applyLayout(
          frameNode: frame,
          children: children,
        );

        // width = 16 + 80 + 10 + 60 + 16 = 182; height = 12 + 70 + 12 = 94
        expect(nextFrame.width, closeTo(182.0, 0.01));
        expect(nextFrame.height, closeTo(94.0, 0.01));
        expect(nextChildren[0].x, closeTo(116.0, 0.01));
        expect(nextChildren[1].x, closeTo(206.0, 0.01));
      },
    );

    test(
      'Fill Container divides remaining main-axis space and stretches cross axis',
      () {
        final frame = CanvasNode(
          id: 'f2',
          type: NodeType.frame,
          x: 0,
          y: 0,
          width: 300,
          height: 120,
          payload: FramePayload(
            layoutDirection: AutoLayoutDirection.horizontal,
            itemSpacing: 10,
            paddingLeft: 20,
            paddingRight: 20,
            paddingTop: 10,
            paddingBottom: 10,
          ),
        );
        final fixedChild = CanvasNode(
          id: 'a',
          type: NodeType.rectangle,
          parentId: 'f2',
          x: 0,
          y: 0,
          width: 50,
          height: 40,
          zIndex: 1,
          payload: ShapePayload(),
        );
        final fillChild = CanvasNode(
          id: 'b',
          type: NodeType.rectangle,
          parentId: 'f2',
          x: 0,
          y: 0,
          width: 50,
          height: 40,
          zIndex: 2,
          constraints: const CanvasNodeConstraints(
            fillHorizontal: true,
            fillVertical: true,
          ),
          payload: ShapePayload(),
        );

        final (_, nextChildren) = AutoLayoutEngine.applyLayout(
          frameNode: frame,
          children: [fixedChild, fillChild],
        );

        // Inner width = 260; fixed = 50; gap = 10 -> fill gets 200; inner height = 100
        expect(nextChildren[1].width, closeTo(200.0, 0.01));
        expect(nextChildren[1].height, closeTo(100.0, 0.01));
      },
    );

    test(
      'Auto Layout Wrap wraps overflowing items to next line with crossAxisSpacing',
      () {
        final frame = CanvasNode(
          id: 'fw',
          type: NodeType.frame,
          x: 0,
          y: 0,
          width: 200,
          height: 200,
          payload: FramePayload(
            layoutDirection: AutoLayoutDirection.horizontal,
            itemSpacing: 10,
            crossAxisSpacing: 14,
            paddingLeft: 10,
            paddingRight: 10,
            paddingTop: 10,
            paddingBottom: 10,
            layoutWrap: true,
            counterAxisSizingMode: AutoLayoutSizingMode.hug,
          ),
        );
        final children = [
          for (var i = 0; i < 3; i++)
            CanvasNode(
              id: 'w$i',
              type: NodeType.rectangle,
              parentId: 'fw',
              x: 0,
              y: 0,
              width: 80,
              height: 30,
              zIndex: i,
              payload: ShapePayload(),
            ),
        ];

        final (nextFrame, nextChildren) = AutoLayoutEngine.applyLayout(
          frameNode: frame,
          children: children,
        );

        // Line 1: w0 (x=10), w1 (x=100, right=180 <= 190). Line 2: w2 (x=10, y=10+30+14=54).
        expect(nextChildren[0].y, closeTo(10.0, 0.01));
        expect(nextChildren[1].y, closeTo(10.0, 0.01));
        expect(nextChildren[2].x, closeTo(10.0, 0.01));
        expect(nextChildren[2].y, closeTo(54.0, 0.01));
        // Hug height = 10 + 30 + 14 + 30 + 10 = 94
        expect(nextFrame.height, closeTo(94.0, 0.01));
      },
    );

    test(
      'DocumentNodesNotifier wrapSelectionInFrame, toggleAutoLayoutOnSelection, resizeFrameToFit, ungroupFrame',
      () {
        final container = ProviderContainer();
        addTearDown(container.dispose);
        final notifier = container.read(documentNodesProvider.notifier);

        final n1 = CanvasNode(
          id: 'r1',
          type: NodeType.rectangle,
          x: 20,
          y: 40,
          width: 80,
          height: 40,
          zIndex: 1,
          payload: ShapePayload(),
        );
        final n2 = CanvasNode(
          id: 'r2',
          type: NodeType.rectangle,
          x: 124,
          y: 40,
          width: 80,
          height: 40,
          zIndex: 2,
          payload: ShapePayload(),
        );
        notifier.setNodes([n1, n2]);

        // Shift+A on multi-selection wraps in Auto Layout Frame (horizontal, gap 24)
        final selectedAfterAuto = notifier.toggleAutoLayoutOnSelection([
          'r1',
          'r2',
        ]);
        expect(selectedAfterAuto.length, 1);
        final frameId = selectedAfterAuto.first;
        final frame = container
            .read(documentNodesProvider)
            .firstWhere((n) => n.id == frameId);
        expect(frame.type, NodeType.frame);
        final fp = frame.payload as FramePayload;
        expect(fp.layoutDirection, AutoLayoutDirection.horizontal);
        expect(fp.itemSpacing, closeTo(24.0, 0.01));
        expect(fp.primaryAxisSizingMode, AutoLayoutSizingMode.hug);

        // Shift+A again on the same Frame toggles Auto Layout OFF
        notifier.toggleAutoLayoutOnSelection([frameId]);
        final frameOff = container
            .read(documentNodesProvider)
            .firstWhere((n) => n.id == frameId);
        expect(
          (frameOff.payload as FramePayload).effectiveFlow,
          FrameFlow.freeform,
        );

        // Expand frame manually, then Resize to Fit snaps tightly back
        notifier.updateNode(frameOff.copyWith(width: 900, height: 700));
        notifier.resizeFrameToFit(frameId);
        final fitted = container
            .read(documentNodesProvider)
            .firstWhere((n) => n.id == frameId);
        expect(fitted.width, lessThan(220.0));
        expect(fitted.height, lessThan(100.0));

        // Ctrl+Shift+G ungroups Frame and lifts children back to root
        final lifted = notifier.ungroupFrame(frameId);
        expect(lifted, containsAll(['r1', 'r2']));
        final remaining = container.read(documentNodesProvider);
        expect(remaining.any((n) => n.id == frameId), isFalse);
        expect(remaining.every((n) => n.parentId == null), isTrue);
      },
    );
  });
}
