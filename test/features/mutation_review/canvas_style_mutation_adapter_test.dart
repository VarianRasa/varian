import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/commands/editor_commands.dart';
import 'package:varian/features/canvas/data/canvas_style_mutation_adapter.dart';
import 'package:varian/features/mutation_review/domain/mutation_plan.dart';
import 'package:varian/features/mutation_review/domain/mutation_plan_fingerprint.dart';

CanvasNode _textNode({
  String id = 'node-1',
  double fontSize = 18,
  Color color = const Color(0xFF111827),
  bool locked = false,
}) {
  return CanvasNode(
    id: id,
    type: NodeType.text,
    name: 'Headline',
    x: 24,
    y: 32,
    width: 320,
    height: 48,
    locked: locked,
    payload: TextPayload(text: 'Halo Stacki', fontSize: fontSize, color: color),
  );
}

void main() {
  group('plan fingerprint', () {
    test('perubahan payload-only membalik fingerprint plan', () {
      final before = _textNode();
      final payloadChanged = before.copyWith(
        payload: (before.payload as TextPayload).copyWith(fontSize: 24),
      );
      expect(
        MutationPlanFingerprints.canvasNode(payloadChanged),
        isNot(MutationPlanFingerprints.canvasNode(before)),
      );
    });

    test('urutan kunci JSON yang berbeda tidak membalik fingerprint plan', () {
      final canonical = MutationPlanFingerprints.canonicalJson({
        'b': 2,
        'a': {'d': 4, 'c': 3},
      });
      final reordered = MutationPlanFingerprints.canonicalJson({
        'a': {'c': 3, 'd': 4},
        'b': 2,
      });
      expect(reordered, canonical);
      expect(canonical, '{"a":{"c":3,"d":4},"b":2}');
    });

    test('node yang sama menghasilkan fingerprint yang sama', () {
      final node = _textNode();
      expect(
        MutationPlanFingerprints.canvasNode(node),
        MutationPlanFingerprints.canvasNode(_textNode()),
      );
    });
  });

  group('diff derivation', () {
    test('fontSize berubah menghasilkan satu entri diff', () {
      final before = _textNode();
      final after = before.copyWith(
        payload: (before.payload as TextPayload).copyWith(
          fontSize: 24,
          fontWeight: FontWeight.bold,
        ),
      );

      final entries = MutationDiff.derive(
        before.payload.toPersistenceJson(),
        after.payload.toPersistenceJson(),
      );

      expect(entries, hasLength(2));
      final byPath = {for (final entry in entries) entry.path: entry};
      expect(byPath.keys, containsAll(<String>['fontSize', 'fontWeight']));
      expect(byPath['fontSize']!.before, 18.0);
      expect(byPath['fontSize']!.after, 24.0);
    });

    test('nilai identik menghasilkan diff kosong', () {
      final before = _textNode();
      expect(
        MutationDiff.derive(
          before.payload.toPersistenceJson(),
          before.payload.toPersistenceJson(),
        ),
        isEmpty,
      );
    });
  });

  group('CanvasStyleMutationPlanner', () {
    test('membangun plan bertanda canvas dengan basis fingerprint', () {
      final node = _textNode();
      final result = CanvasStyleMutationPlanner.buildPlan(
        currentNodes: [node],
        changes: [
          CanvasNodePayloadChange(
            nodeId: node.id,
            applyPayload: (payload) =>
                (payload as TextPayload).copyWith(fontSize: 24),
          ),
        ],
      );

      expect(result, isA<MutationPlanReady<MutationPlanNodeBinding>>());
      final plan = result.plan;
      expect(plan.affectedNodeIds, [node.id]);
      expect(plan.entries.map((entry) => entry.path), ['fontSize']);
      expect(plan.bindings, hasLength(1));
      final binding = plan.bindings.single;
      expect(binding.nodeId, node.id);
      expect(binding.beforePayloadJson, node.payload.toPersistenceJson());
      expect(
        plan.basisGuard,
        MutationPlanBasis.canvasFingerprint(
          MutationPlanFingerprints.canvasNode(node),
        ),
      );
    });

    test('node locked ditolak sebagai gateBlocked sebelum plan dibuat', () {
      final node = _textNode(locked: true);
      final result = CanvasStyleMutationPlanner.buildPlan(
        currentNodes: [node],
        changes: [
          CanvasNodePayloadChange(
            nodeId: node.id,
            applyPayload: (payload) =>
                (payload as TextPayload).copyWith(fontSize: 24),
          ),
        ],
      );

      expect(result, isA<MutationPlanRejected<MutationPlanNodeBinding>>());
      expect(result.reason, MutationPlanRejectionReason.gateBlocked);
    });

    test('readOnly ditolak sebagai gateBlocked', () {
      final node = _textNode();
      final result = CanvasStyleMutationPlanner.buildPlan(
        currentNodes: [node],
        readOnly: true,
        changes: [
          CanvasNodePayloadChange(
            nodeId: node.id,
            applyPayload: (payload) =>
                (payload as TextPayload).copyWith(fontSize: 24),
          ),
        ],
      );

      expect(result.reason, MutationPlanRejectionReason.gateBlocked);
    });

    test('node hilang ditolak sebagai gateBlocked', () {
      final result = CanvasStyleMutationPlanner.buildPlan(
        currentNodes: [_textNode()],
        changes: [
          CanvasNodePayloadChange(
            nodeId: 'hilang',
            applyPayload: (payload) => payload,
          ),
        ],
      );

      expect(result.reason, MutationPlanRejectionReason.gateBlocked);
    });

    test('input berubah yang tidak mengubah payload adalah noChanges', () {
      final node = _textNode();
      final result = CanvasStyleMutationPlanner.buildPlan(
        currentNodes: [node],
        changes: [
          CanvasNodePayloadChange(
            nodeId: node.id,
            applyPayload: (payload) => payload,
          ),
        ],
      );

      expect(result.reason, MutationPlanRejectionReason.noChanges);
    });

    test('payload hasil apply bertipe lain adalah invalidPlanInput', () {
      final node = _textNode();
      final result = CanvasStyleMutationPlanner.buildPlan(
        currentNodes: [node],
        changes: [
          CanvasNodePayloadChange(
            nodeId: node.id,
            applyPayload: (_) => StickyNotePayload(text: 'bukan teks'),
          ),
        ],
      );

      expect(result, isA<MutationPlanRejected<MutationPlanNodeBinding>>());
      expect(result.reason, MutationPlanRejectionReason.invalidPlanInput);
    });

    test('plan multi-node mengikat semua node terpengaruh', () {
      final first = _textNode(id: 'node-1');
      final second = _textNode(id: 'node-2', fontSize: 16);
      final result = CanvasStyleMutationPlanner.buildPlan(
        currentNodes: [first, second],
        changes: [
          CanvasNodePayloadChange(
            nodeId: first.id,
            applyPayload: (payload) =>
                (payload as TextPayload).copyWith(fontSize: 20),
          ),
          CanvasNodePayloadChange(
            nodeId: second.id,
            applyPayload: (payload) =>
                (payload as TextPayload).copyWith(fontSize: 22),
          ),
        ],
      );

      expect(result, isA<MutationPlanReady<MutationPlanNodeBinding>>());
      expect(result.plan.affectedNodeIds, ['node-1', 'node-2']);
      expect(result.plan.entries, hasLength(2));
    });
  });

  group('CanvasStyleMutationApplier', () {
    CanvasStyleMutationApplier applierFor(
      List<CanvasNode> Function() readNodes, {
      void Function(CanvasNode newNode)? onExecute,
    }) {
      return CanvasStyleMutationApplier(
        readNodes: readNodes,
        executeCommand: (command) {
          final updates = switch (command) {
            UpdateNodeCommand update => [update],
            CompositeEditorCommand composite =>
              composite.commands.whereType<UpdateNodeCommand>().toList(),
            _ => const <UpdateNodeCommand>[],
          };
          for (final update in updates) {
            onExecute?.call(update.newNode);
          }
        },
      );
    }

    MutationPlan<MutationPlanNodeBinding> planFor(List<CanvasNode> nodes) {
      final result = CanvasStyleMutationPlanner.buildPlan(
        currentNodes: nodes,
        changes: [
          CanvasNodePayloadChange(
            nodeId: nodes.first.id,
            applyPayload: (payload) =>
                (payload as TextPayload).copyWith(fontSize: 24),
          ),
        ],
      );
      return result.plan;
    }

    test('apply terhadap basis yang sama mengeksekusi command', () {
      final node = _textNode();
      final plan = planFor([node]);
      final executed = <CanvasNode>[];
      final applier = applierFor(() => [node], onExecute: executed.add);

      final result = applier.apply(plan);

      expect(
        result,
        isA<
          MutationApplyApplied<
            MutationPlanNodeBinding,
            CanvasStyleMutationCommand
          >
        >(),
      );
      expect(result.command!.canvasChanges, hasLength(1));
      expect(executed.single.id, node.id);
      expect(
        (executed.single.payload as TextPayload).fontSize,
        24,
        reason: 'command yang dieksekusi harus membawa payload after',
      );
    });

    test('edit eksternal payload-only membuat apply staleBasis', () {
      final node = _textNode();
      final plan = planFor([node]);
      final externallyChanged = node.copyWith(
        payload: (node.payload as TextPayload).copyWith(fontSize: 20),
      );
      final applier = applierFor(() => [externallyChanged]);

      final result = applier.apply(plan);

      expect(
        result,
        isA<
          MutationApplyRejected<
            MutationPlanNodeBinding,
            CanvasStyleMutationCommand
          >
        >(),
      );
      expect(result.reason, MutationPlanRejectionReason.staleBasis);
      expect(result.command, isNull);
    });

    test('node dikunci setelah plan dibuat menggagalkan apply', () {
      final node = _textNode();
      final plan = planFor([node]);
      final lockedNow = node.copyWith(locked: true);
      final applier = applierFor(() => [lockedNow]);

      final result = applier.apply(plan);

      expect(
        result,
        isA<
          MutationApplyRejected<
            MutationPlanNodeBinding,
            CanvasStyleMutationCommand
          >
        >(),
      );
      expect(result.reason, MutationPlanRejectionReason.gateBlocked);
      expect(result.command, isNull);
    });

    test('readOnly saat apply menghasilkan gateBlocked', () {
      final node = _textNode();
      final plan = planFor([node]);
      final applier = CanvasStyleMutationApplier(
        readNodes: () => [node],
        executeCommand: (_) {},
        isReadOnly: () => true,
      );

      final result = applier.apply(plan);

      expect(result.reason, MutationPlanRejectionReason.gateBlocked);
      expect(result.command, isNull);
    });

    test('node yang hilang saat apply menghasilkan staleBasis', () {
      final node = _textNode();
      final plan = planFor([node]);
      final applier = applierFor(() => const []);

      final result = applier.apply(plan);

      expect(result.reason, MutationPlanRejectionReason.staleBasis);
    });

    test('multi-node: satu node berubah membuat seluruh plan staleBasis', () {
      final first = _textNode(id: 'node-1');
      final second = _textNode(id: 'node-2', fontSize: 16);
      final result = CanvasStyleMutationPlanner.buildPlan(
        currentNodes: [first, second],
        changes: [
          CanvasNodePayloadChange(
            nodeId: first.id,
            applyPayload: (payload) =>
                (payload as TextPayload).copyWith(fontSize: 20),
          ),
          CanvasNodePayloadChange(
            nodeId: second.id,
            applyPayload: (payload) =>
                (payload as TextPayload).copyWith(fontSize: 22),
          ),
        ],
      );
      final plan = result.plan;
      final changedSecond = second.copyWith(
        payload: (second.payload as TextPayload).copyWith(fontSize: 99),
      );
      final applier = applierFor(() => [first, changedSecond]);

      final applyResult = applier.apply(plan);

      expect(applyResult.reason, MutationPlanRejectionReason.staleBasis);
      expect(applyResult.command, isNull);
    });
  });
}
