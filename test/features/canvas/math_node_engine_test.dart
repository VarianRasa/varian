import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/viewport.dart' as canvas_model;
import 'package:varian/features/canvas/domain/math_node_engine.dart';
import 'package:varian/features/canvas/presentation/widgets/math_node_overlay.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';

import '../../test_app.dart';

void main() {
  group('MathNodeEngine', () {
    test('evaluates all 5 math operations accurately', () {
      expect(
        MathNodeEngine.evaluateSingle(
          MathNodePayload(operation: MathNodeOperation.add),
          const [2, -1, 0],
        ),
        1,
      );
      expect(
        MathNodeEngine.evaluateSingle(
          MathNodePayload(operation: MathNodeOperation.subtract),
          const [10, 4],
        ),
        6,
      );
      expect(
        MathNodeEngine.evaluateSingle(
          MathNodePayload(operation: MathNodeOperation.multiply),
          const [3, 4, 2],
        ),
        24,
      );
      expect(
        MathNodeEngine.evaluateSingle(
          MathNodePayload(operation: MathNodeOperation.divide),
          const [15, 3],
        ),
        5,
      );
      expect(
        MathNodeEngine.evaluateSingle(
          MathNodePayload(operation: MathNodeOperation.divide),
          const [15, 0],
        ).isNaN,
        isTrue,
      );
      expect(
        MathNodeEngine.evaluateSingle(
          MathNodePayload(
            operation: MathNodeOperation.conditional,
            conditionOperator: '>',
          ),
          const [5, 2, 100, -1],
        ),
        100,
      );
    });

    test('evaluates chained Math workflow DAG in topological order', () {
      // Mirrors the user's tldraw screenshot:
      // Node 1: Add(2, -1, 0) = 1  -->  Node 2: Add(wired=1, 2, 0) = 3
      final node1 = CanvasNode(
        id: 'm1',
        type: NodeType.mathNode,
        x: 40,
        y: 80,
        width: 230,
        height: 200,
        payload: MathNodePayload(
          operation: MathNodeOperation.add,
          inputs: const [2, -1, 0],
        ),
      );
      final node2 = CanvasNode(
        id: 'm2',
        type: NodeType.mathNode,
        x: 340,
        y: 80,
        width: 230,
        height: 200,
        payload: MathNodePayload(
          operation: MathNodeOperation.add,
          inputs: const [0, 2, 0],
          wiredInputs: const {0: 'm1'},
        ),
      );

      final components = MathNodeEngine.connectedComponents([node2, node1]);
      expect(components, hasLength(1));
      expect(components.first.nodes, hasLength(2));

      final results = MathNodeEngine.evaluateNodes([node2, node1]);
      expect((results['m1']!.payload as MathNodePayload).lastOutput, 1);
      expect((results['m2']!.payload as MathNodePayload).lastOutput, 3);
    });
  });

  testWidgets(
    'MathNodeOverlay drags output wire to spawn connected node and runs workflow',
    (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final node1 = CanvasNode(
        id: 'math-1',
        type: NodeType.mathNode,
        x: 80,
        y: 100,
        width: 230,
        height: 200,
        payload: MathNodePayload(
          operation: MathNodeOperation.add,
          inputs: const [2, -1, 0],
        ),
      );
      container.read(documentNodesProvider.notifier).addNode(node1);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: testApp(
            const SizedBox(
              width: 900,
              height: 500,
              child: MathNodeOverlay(
                viewport: canvas_model.Viewport(x: 0, y: 0, zoom: 1),
                readOnly: false,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Drag from node1's output port onto empty canvas -> opens quick picker
      final outputPort = find.byKey(const ValueKey('math-output-port-math-1'));
      expect(outputPort, findsOneWidget);
      await tester.drag(outputPort, const Offset(160, 20));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('math-quick-node-picker')),
        findsOneWidget,
      );

      // Pick "Add" from the quick picker -> spawns & wires second Add node
      await tester.tap(find.byKey(const ValueKey('math-picker-op-add')));
      await tester.pumpAndSettle();

      final nodesAfterSpawn = container.read(documentNodesProvider);
      expect(nodesAfterSpawn, hasLength(2));
      final secondNode = nodesAfterSpawn.firstWhere((n) => n.id != 'math-1');
      final secondPayload = secondNode.payload as MathNodePayload;
      expect(secondPayload.wiredInputs[0], 'math-1');

      // Set second node's manual slot 1 to 2, then press Play button!
      container
          .read(documentNodesProvider.notifier)
          .updateNode(
            secondNode.copyWith(
              payload: secondPayload.copyWith(inputs: const [0, 2, 0]),
            ),
          );
      await tester.pumpAndSettle();

      final playButton = find.byKey(
        ValueKey(
          'math-workflow-play-${MathNodeEngine.connectedComponents(container.read(documentNodesProvider)).first.id}',
        ),
      );
      expect(playButton, findsOneWidget);
      await tester.tap(playButton);
      await tester.pumpAndSettle(const Duration(seconds: 1));

      final finalNodes = container.read(documentNodesProvider);
      final final1 = finalNodes.firstWhere((n) => n.id == 'math-1');
      final final2 = finalNodes.firstWhere((n) => n.id == secondNode.id);
      expect((final1.payload as MathNodePayload).lastOutput, 1);
      expect((final2.payload as MathNodePayload).lastOutput, 3);
      expect(
        find.byKey(ValueKey('math-node-output-${final2.id}')),
        findsOneWidget,
      );
      expect(find.text('3'), findsOneWidget);
    },
  );
}
