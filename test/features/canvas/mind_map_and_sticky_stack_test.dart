import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/connector_edge.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/domain/tool_registry.dart';
import 'package:varian/features/canvas/presentation/painters/node_painter.dart';
import 'package:varian/features/canvas/state/tool_provider.dart';
import 'package:varian/features/diagrams/domain/mind_map_layout_engine.dart';

void main() {
  group('MindMapNodePayload', () {
    test('serializes, deserializes, clones, and copies cleanly', () {
      final payload = MindMapNodePayload(
        text: 'Architecture',
        branchColor: const Color(0xFF10B981),
        depth: 2,
        side: MindMapSide.left,
        collapsed: true,
        parentMindMapNodeId: 'parent-1',
        rootMindMapNodeId: 'root-1',
        hotspotTargetFrameId: 'frame-9',
      );

      final node = CanvasNode(
        id: 'mm-node-1',
        type: NodeType.mindMapNode,
        x: 100,
        y: 200,
        width: 168,
        height: 48,
        payload: payload,
      );

      final roundTripped = CanvasNode.fromJson(node.toJson());
      expect(roundTripped.type, NodeType.mindMapNode);
      expect(roundTripped.payload, isA<MindMapNodePayload>());

      final restored = roundTripped.payload as MindMapNodePayload;
      expect(restored.text, 'Architecture');
      expect(restored.branchColor, const Color(0xFF10B981));
      expect(restored.depth, 2);
      expect(restored.side, MindMapSide.left);
      expect(restored.collapsed, isTrue);
      expect(restored.parentMindMapNodeId, 'parent-1');
      expect(restored.rootMindMapNodeId, 'root-1');
      expect(restored.hotspotTargetFrameId, 'frame-9');

      final cloned = payload.clone();
      expect(identical(cloned, payload), isFalse);
      expect(cloned.toJson(), equals(payload.toJson()));

      final edited = payload.copyWith(
        text: 'Updated',
        collapsed: false,
        parentMindMapNodeId: null,
      );
      expect(edited.text, 'Updated');
      expect(edited.collapsed, isFalse);
      expect(edited.parentMindMapNodeId, isNull);
      expect(edited.rootMindMapNodeId, 'root-1');
    });

    test('uses documented defaults when JSON omits optional fields', () {
      final restored =
          NodePayload.fromJson(NodeType.mindMapNode, const {})
              as MindMapNodePayload;
      expect(restored.text, 'Central Topic');
      expect(restored.branchColor, const Color(0xFF3B82F6));
      expect(restored.depth, 0);
      expect(restored.side, MindMapSide.root);
      expect(restored.collapsed, isFalse);
      expect(restored.parentMindMapNodeId, isNull);
      expect(restored.rootMindMapNodeId, isNull);
    });
  });

  group('StickyStackPayload', () {
    test('round-trips color, label, spawnCount, and clones cleanly', () {
      final payload = StickyStackPayload(
        color: const Color(0xFFFBCFE8),
        label: 'Sprint Ideas',
        spawnCount: 4,
      );

      final node = CanvasNode(
        id: 'stack-1',
        type: NodeType.stickyStack,
        x: 40,
        y: 60,
        width: 180,
        height: 120,
        payload: payload,
      );

      final restored =
          CanvasNode.fromJson(node.toJson()).payload as StickyStackPayload;
      expect(restored.color, const Color(0xFFFBCFE8));
      expect(restored.label, 'Sprint Ideas');
      expect(restored.spawnCount, 4);

      final cloned = payload.clone();
      expect(identical(cloned, payload), isFalse);
      expect(cloned.color, payload.color);
      expect(cloned.label, payload.label);
      expect(cloned.spawnCount, payload.spawnCount);

      final incremented = payload.copyWith(spawnCount: 5, label: 'Updated');
      expect(incremented.spawnCount, 5);
      expect(incremented.label, 'Updated');
      expect(incremented.color, payload.color);
    });

    test('uses defaults for empty JSON', () {
      final restored =
          NodePayload.fromJson(NodeType.stickyStack, const {})
              as StickyStackPayload;
      expect(restored.color, const Color(0xFFFEF08A));
      expect(restored.label, 'Sticky Stack');
      expect(restored.spawnCount, 0);
    });
  });

  group('MindMapLayoutEngine', () {
    CanvasNode makeRoot({bool collapsed = false}) => CanvasNode(
      id: 'root',
      type: NodeType.mindMapNode,
      x: 500,
      y: 400,
      width: 196,
      height: 58,
      payload: MindMapNodePayload(
        text: 'Central Topic',
        depth: 0,
        side: MindMapSide.root,
        collapsed: collapsed,
      ),
    );

    test('exposes 6 distinct branch palette colors', () {
      expect(MindMapLayoutEngine.branchPalette, hasLength(6));
      expect(MindMapLayoutEngine.branchPalette.toSet(), hasLength(6));
    });

    test(
      'alternates right/left sides for root children and wires curved edges',
      () {
        var seq = 0;
        String nextId() => 'id-${++seq}';

        final root = makeRoot();
        final nodes = <CanvasNode>[root];

        final first = MindMapLayoutEngine.createChildNode(
          parent: root,
          existingNodes: nodes,
          nextZIndex: 1,
          text: 'Branch 1',
          idGenerator: nextId,
        );
        nodes.add(first.node);

        final second = MindMapLayoutEngine.createChildNode(
          parent: root,
          existingNodes: nodes,
          nextZIndex: 2,
          text: 'Branch 2',
          idGenerator: nextId,
        );
        nodes.add(second.node);

        final third = MindMapLayoutEngine.createChildNode(
          parent: root,
          existingNodes: nodes,
          nextZIndex: 3,
          text: 'Branch 3',
          idGenerator: nextId,
        );
        nodes.add(third.node);

        final p1 = first.node.payload as MindMapNodePayload;
        final p2 = second.node.payload as MindMapNodePayload;
        final p3 = third.node.payload as MindMapNodePayload;

        expect(p1.side, MindMapSide.right);
        expect(p1.depth, 1);
        expect(p1.branchColor, MindMapLayoutEngine.branchPalette[0]);
        expect(first.edge.routing, ConnectorRouting.curved);
        expect(first.edge.sourceAnchor, AnchorPosition.right);
        expect(first.edge.targetAnchor, AnchorPosition.left);

        expect(p2.side, MindMapSide.left);
        expect(p2.depth, 1);
        expect(p2.branchColor, MindMapLayoutEngine.branchPalette[1]);
        expect(second.edge.routing, ConnectorRouting.curved);
        expect(second.edge.sourceAnchor, AnchorPosition.left);
        expect(second.edge.targetAnchor, AnchorPosition.right);

        expect(p3.side, MindMapSide.right);
        expect(p3.branchColor, MindMapLayoutEngine.branchPalette[2]);

        // Depth-2 child inherits parent's side and branchColor.
        final grandChild = MindMapLayoutEngine.createChildNode(
          parent: second.node,
          existingNodes: nodes,
          nextZIndex: 4,
          text: 'Sub-branch',
          idGenerator: nextId,
        );
        final gp = grandChild.node.payload as MindMapNodePayload;
        expect(gp.depth, 2);
        expect(gp.side, MindMapSide.left);
        expect(gp.branchColor, p2.branchColor);
        expect(gp.rootMindMapNodeId, root.id);
      },
    );

    test(
      'createSiblingNode delegates on root and attaches to parent on child',
      () {
        var seq = 0;
        String nextId() => 'sib-${++seq}';

        final root = makeRoot();
        final nodes = <CanvasNode>[root];

        final fromRoot = MindMapLayoutEngine.createSiblingNode(
          selected: root,
          existingNodes: nodes,
          nextZIndex: 1,
          text: 'First Branch',
          idGenerator: nextId,
        );
        expect(fromRoot, isNotNull);
        expect(
          (fromRoot!.node.payload as MindMapNodePayload).parentMindMapNodeId,
          root.id,
        );
        nodes.add(fromRoot.node);

        final sibling = MindMapLayoutEngine.createSiblingNode(
          selected: fromRoot.node,
          existingNodes: nodes,
          nextZIndex: 2,
          text: 'Second Branch',
          idGenerator: nextId,
        );
        expect(sibling, isNotNull);
        expect(
          (sibling!.node.payload as MindMapNodePayload).parentMindMapNodeId,
          root.id,
        );
        expect(
          (sibling.node.payload as MindMapNodePayload).side,
          MindMapSide.left,
        );
      },
    );

    test('computeTreeLayout produces non-overlapping balanced coordinates', () {
      var seq = 0;
      String nextId() => 'n-${++seq}';

      final root = makeRoot();
      final nodes = <CanvasNode>[root];

      // 4 depth-1 children (2 right, 2 left)
      final children = <CanvasNode>[];
      for (var i = 0; i < 4; i++) {
        final created = MindMapLayoutEngine.createChildNode(
          parent: root,
          existingNodes: nodes,
          nextZIndex: i + 1,
          text: 'Child $i',
          idGenerator: nextId,
        );
        nodes.add(created.node);
        children.add(created.node);
      }

      // 2 depth-2 children under first right child & 2 under first left child
      for (final parent in [children[0], children[1]]) {
        for (var j = 0; j < 2; j++) {
          final created = MindMapLayoutEngine.createChildNode(
            parent: parent,
            existingNodes: nodes,
            nextZIndex: nodes.length,
            text: 'Leaf $j',
            idGenerator: nextId,
          );
          nodes.add(created.node);
        }
      }

      final layout = MindMapLayoutEngine.computeTreeLayout(
        rootId: root.id,
        allNodes: nodes,
      );

      expect(layout.keys.toSet(), equals(nodes.map((n) => n.id).toSet()));
      expect(layout[root.id], Offset(root.x, root.y));

      // Verify left/right placement relative to root and zero overlaps.
      final rects = <Rect>[];
      for (final node in nodes) {
        final pos = layout[node.id]!;
        final rect = Rect.fromLTWH(pos.dx, pos.dy, node.width, node.height);
        final payload = node.payload as MindMapNodePayload;
        if (payload.side == MindMapSide.right) {
          expect(rect.left, greaterThan(root.x + root.width));
        } else if (payload.side == MindMapSide.left) {
          expect(rect.right, lessThan(root.x));
        }
        for (final other in rects) {
          expect(
            rect.overlaps(other),
            isFalse,
            reason: 'Node ${node.id} overlaps another node in tree layout',
          );
        }
        rects.add(rect);
      }
    });

    test(
      'hiddenDescendantIds and computeTreeLayout respect collapsed subtrees',
      () {
        var seq = 0;
        String nextId() => 'c-${++seq}';

        final root = makeRoot();
        final nodes = <CanvasNode>[root];

        final branch = MindMapLayoutEngine.createChildNode(
          parent: root,
          existingNodes: nodes,
          nextZIndex: 1,
          text: 'Collapsed Branch',
          idGenerator: nextId,
        ).node;
        final collapsedBranch = branch.copyWith(
          payload: (branch.payload as MindMapNodePayload).copyWith(
            collapsed: true,
          ),
        );
        nodes.add(collapsedBranch);

        final child1 = MindMapLayoutEngine.createChildNode(
          parent: collapsedBranch,
          existingNodes: nodes,
          nextZIndex: 2,
          text: 'Hidden Child',
          idGenerator: nextId,
        ).node;
        nodes.add(child1);

        final grandChild = MindMapLayoutEngine.createChildNode(
          parent: child1,
          existingNodes: nodes,
          nextZIndex: 3,
          text: 'Hidden Grandchild',
          idGenerator: nextId,
        ).node;
        nodes.add(grandChild);

        final hidden = MindMapLayoutEngine.hiddenDescendantIds(
          rootId: root.id,
          allNodes: nodes,
        );
        expect(hidden, equals({child1.id, grandChild.id}));

        final layout = MindMapLayoutEngine.computeTreeLayout(
          rootId: root.id,
          allNodes: nodes,
        );
        expect(layout.containsKey(root.id), isTrue);
        expect(layout.containsKey(collapsedBranch.id), isTrue);
        expect(layout.containsKey(child1.id), isFalse);
        expect(layout.containsKey(grandChild.id), isFalse);
      },
    );
  });

  group('NodePainter smoke tests', () {
    void paintNode(CanvasNode node) {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      NodePainter.paint(canvas, node);
      recorder.endRecording().dispose();
    }

    test(
      'paints mindMapNode root, child, and collapsed states without throwing',
      () {
        final root = CanvasNode(
          id: 'mm-root',
          type: NodeType.mindMapNode,
          x: 0,
          y: 0,
          width: 196,
          height: 58,
          payload: MindMapNodePayload(
            text: 'Central Topic',
            depth: 0,
            side: MindMapSide.root,
          ),
        );
        final rightChild = CanvasNode(
          id: 'mm-right',
          type: NodeType.mindMapNode,
          x: 260,
          y: 0,
          width: 168,
          height: 48,
          payload: MindMapNodePayload(
            text: 'Right Idea',
            branchColor: MindMapLayoutEngine.branchPalette[1],
            depth: 1,
            side: MindMapSide.right,
            parentMindMapNodeId: root.id,
            rootMindMapNodeId: root.id,
          ),
        );
        final collapsedLeft = CanvasNode(
          id: 'mm-left',
          type: NodeType.mindMapNode,
          x: -240,
          y: 0,
          width: 168,
          height: 48,
          payload: MindMapNodePayload(
            text: 'Collapsed Left',
            branchColor: MindMapLayoutEngine.branchPalette[2],
            depth: 1,
            side: MindMapSide.left,
            collapsed: true,
            parentMindMapNodeId: root.id,
            rootMindMapNodeId: root.id,
          ),
        );

        expect(() => paintNode(root), returnsNormally);
        expect(() => paintNode(rightChild), returnsNormally);
        expect(() => paintNode(collapsedLeft), returnsNormally);
      },
    );

    test(
      'paints stickyStack default and populated states without throwing',
      () {
        final defaultStack = CanvasNode(
          id: 'ss-default',
          type: NodeType.stickyStack,
          x: 0,
          y: 0,
          width: 180,
          height: 120,
          payload: StickyStackPayload(
            color: const Color(0xFFFEF08A),
            label: 'Sticky Stack',
            spawnCount: 3,
          ),
        );
        final populatedStack = CanvasNode(
          id: 'ss-populated',
          type: NodeType.stickyStack,
          x: 220,
          y: 0,
          width: 180,
          height: 120,
          payload: StickyStackPayload(
            items: const [
              StickyStackItem(id: 'i1', text: 'First Note'),
              StickyStackItem(id: 'i2', text: 'Second Note'),
            ],
          ),
        );

        expect(() => paintNode(defaultStack), returnsNormally);
        expect(() => paintNode(populatedStack), returnsNormally);
      },
    );
  });

  group('CanvasToolRegistry mindMap & stickyStack registration', () {
    test('registers mindMap in diagrams and stickyStack in text', () {
      final mindMap = CanvasToolRegistry.byTool(CanvasTool.mindMap);
      expect(mindMap, isNotNull);
      expect(mindMap!.categoryId, 'diagrams');
      expect(mindMap.categoryTitle, 'Diagrams');

      final stickyStack = CanvasToolRegistry.byTool(CanvasTool.stickyStack);
      expect(stickyStack, isNotNull);
      expect(stickyStack!.categoryId, 'text');
      expect(stickyStack.categoryTitle, 'Text & Notes');
    });
  });
}
