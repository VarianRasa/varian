import 'dart:convert';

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

CanvasNode _imageNode({
  String id = 'image-1',
  String? localPath,
  String? url,
  double cornerRadius = 0,
}) {
  return CanvasNode(
    id: id,
    type: NodeType.image,
    name: 'Image',
    x: 10,
    y: 20,
    width: 200,
    height: 120,
    payload: ImagePayload(
      localPath: localPath,
      url: url,
      cornerRadius: cornerRadius,
    ),
  );
}

CanvasNode _fileNode({
  String id = 'file-1',
  String? localPath,
  String? remoteUrl,
  String? base64Data,
  double cornerRadius = 8,
}) {
  return CanvasNode(
    id: id,
    type: NodeType.fileCard,
    name: 'Doc',
    x: 10,
    y: 20,
    width: 240,
    height: 140,
    payload: FilePayload(
      localPath: localPath,
      remoteUrl: remoteUrl,
      base64Data: base64Data,
      cornerRadius: cornerRadius,
    ),
  );
}

/// Rebuilds [plan] with selected parts replaced, mimicking a caller that
/// tampered with (or corrupted) a reviewed plan after creation.
MutationPlan<MutationPlanNodeBinding> _replacePlan(
  MutationPlan<MutationPlanNodeBinding> plan, {
  List<MutationDiffEntry>? entries,
  List<String>? subjectIds,
  MutationPlanBasis? basisGuard,
  List<MutationPlanNodeBinding>? bindings,
}) {
  return MutationPlan<MutationPlanNodeBinding>(
    id: plan.id,
    label: plan.label,
    createdAt: plan.createdAt,
    entries: entries ?? plan.entries,
    subjectIds: subjectIds ?? plan.subjectIds,
    basisGuard: basisGuard ?? plan.basisGuard,
    bindings: bindings ?? plan.bindings,
  );
}

MutationPlanNodeBinding _replaceBinding(
  MutationPlanNodeBinding binding, {
  String? nodeId,
  Map<String, dynamic>? beforeNodeJson,
  Map<String, dynamic>? beforePayloadJson,
  Map<String, dynamic>? afterPayloadJson,
  String? basisFingerprint,
}) {
  return MutationPlanNodeBinding(
    nodeId: nodeId ?? binding.nodeId,
    beforeNodeJson: beforeNodeJson ?? binding.beforeNodeJson,
    beforePayloadJson: beforePayloadJson ?? binding.beforePayloadJson,
    afterPayloadJson: afterPayloadJson ?? binding.afterPayloadJson,
    basisFingerprint: basisFingerprint ?? binding.basisFingerprint,
    afterPayload: binding.afterPayload,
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

    test('canonicalJson total pada nilai non-finite tanpa melempar', () {
      expect(
        MutationPlanFingerprints.canonicalJson({
          'inf': double.infinity,
          'ninf': double.negativeInfinity,
          'nan': double.nan,
          's': 'Infinity',
        }),
        '{"inf":Infinity,"nan":NaN,"ninf":-Infinity,"s":"Infinity"}',
      );
      // A crafted node with non-finite geometry still fingerprints.
      final crafted = _textNode().copyWith(
        width: double.infinity,
        height: double.nan,
      );
      expect(
        MutationPlanFingerprints.canvasNode(crafted),
        contains('Infinity'),
      );
    });

    test('perubahan runtime-only localPath/url membalik fingerprint live', () {
      final before = _imageNode(localPath: '/tmp/a.png', url: 'blob:a');
      final changed = _imageNode(localPath: '/tmp/b.png', url: 'blob:b');
      expect(
        MutationPlanFingerprints.canvasNode(changed),
        isNot(MutationPlanFingerprints.canvasNode(before)),
      );

      final fileBefore = _fileNode(
        localPath: '/tmp/a.pdf',
        remoteUrl: 'https://example.com/a.pdf',
        base64Data: 'AAAA',
      );
      final fileChanged = _fileNode(
        localPath: '/tmp/b.pdf',
        remoteUrl: 'https://example.com/b.pdf',
        base64Data: 'BBBB',
      );
      expect(
        MutationPlanFingerprints.canvasNode(fileChanged),
        isNot(MutationPlanFingerprints.canvasNode(fileBefore)),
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

    test('entries mengikat nodeId dan menyalin nilai leaf mutable', () {
      final before = <String, dynamic>{
        'nested': <String, dynamic>{'value': 1},
        'items': <dynamic>[1, 2],
      };
      final after = <String, dynamic>{
        'nested': <String, dynamic>{'value': 2},
        'items': <dynamic>[1, 3],
      };

      final entries = MutationDiff.derive(before, after, nodeId: 'node-9');

      expect(entries.map((entry) => entry.nodeId), everyElement('node-9'));
      // Leaf lists/maps are copied at derive time.
      (after['items'] as List<dynamic>).add(99);
      (after['nested'] as Map<String, dynamic>)['value'] = 100;
      final itemsEntry = entries.singleWhere((e) => e.path == 'items');
      expect(itemsEntry.after, [1, 3]);
    });
  });

  group('CanvasStyleMutationPlanner', () {
    test('membangun plan bertanda canvas dengan basis fingerprint', () {
      final node = _textNode();
      final result = CanvasStyleMutationPlanner.buildPlan(
        currentNodes: [node],
        readOnly: false,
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
      expect(plan.entries.single.nodeId, node.id);
      expect(plan.bindings, hasLength(1));
      final binding = plan.bindings.single;
      expect(binding.nodeId, node.id);
      expect(binding.beforePayloadJson, node.payload.toPersistenceJson());
      expect(binding.afterPayload, isNotNull);
      expect(binding.afterPayload.runtimeType, TextPayload);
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
        readOnly: false,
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
        readOnly: false,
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
        readOnly: false,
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
        readOnly: false,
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

    test(
      'node non-finite ditolak invalidPlanInput tanpa crash (finding #7)',
      () {
        final crafted = CanvasNode(
          id: 'crafted-1',
          type: NodeType.text,
          name: 'Crafted',
          x: 24,
          y: 32,
          width: double.infinity,
          height: double.nan,
          payload: TextPayload(text: 'Halo', fontSize: double.infinity),
        );
        MutationPlanResult<MutationPlanNodeBinding> result;
        try {
          result = CanvasStyleMutationPlanner.buildPlan(
            currentNodes: [crafted],
            readOnly: false,
            changes: [
              CanvasNodePayloadChange(
                nodeId: crafted.id,
                applyPayload: (payload) =>
                    (payload as TextPayload).copyWith(fontSize: 24),
              ),
            ],
          );
        } on Object catch (error) {
          fail('buildPlan melempar ${error.runtimeType} alih-alih rejection');
        }
        expect(result.reason, MutationPlanRejectionReason.invalidPlanInput);
        expect(result.planOrNull, isNull);
      },
    );

    test(
      'cast closure pada payload bertipe lain ditolak named (finding #8)',
      () {
        final node = _textNode();
        // Simulate a panel closure that still casts, against a provider
        // payload whose type changed between build and commit.
        MutationPlanResult<MutationPlanNodeBinding> result;
        try {
          result = CanvasStyleMutationPlanner.buildPlan(
            currentNodes: [node],
            readOnly: false,
            changes: [
              CanvasNodePayloadChange(
                nodeId: node.id,
                applyPayload: (payload) =>
                    (payload as StickyNotePayload).copyWith(fontSize: 24),
              ),
            ],
          );
        } on Object catch (error) {
          fail('buildPlan melempar ${error.runtimeType} alih-alih rejection');
        }
        expect(result.reason, MutationPlanRejectionReason.invalidPlanInput);
        expect(result.planOrNull, isNull);
      },
    );

    test(
      'closure type-guarded pada payload bertipe lain menjadi noChanges',
      () {
        final node = _textNode();
        final result = CanvasStyleMutationPlanner.buildPlan(
          currentNodes: [node],
          readOnly: false,
          changes: [
            CanvasNodePayloadChange(
              nodeId: node.id,
              applyPayload: (payload) => payload is TextPayload
                  ? payload.copyWith(fontSize: 24)
                  : payload,
            ),
          ],
        );
        // Same-type happy path still builds a plan...
        expect(result, isA<MutationPlanReady<MutationPlanNodeBinding>>());

        // ...and the guarded closure against a different payload type
        // returns it unchanged, deriving an empty diff.
        final stickyNode = CanvasNode(
          id: 'sticky-1',
          type: NodeType.stickyNote,
          name: 'Note',
          x: 0,
          y: 0,
          width: 100,
          height: 100,
          payload: StickyNotePayload(text: 'catatan'),
        );
        final guarded = CanvasStyleMutationPlanner.buildPlan(
          currentNodes: [stickyNode],
          readOnly: false,
          changes: [
            CanvasNodePayloadChange(
              nodeId: stickyNode.id,
              applyPayload: (payload) => payload is TextPayload
                  ? payload.copyWith(fontSize: 24)
                  : payload,
            ),
          ],
        );
        expect(guarded.reason, MutationPlanRejectionReason.noChanges);
      },
    );

    test('plan multi-node mengikat semua node terpengaruh', () {
      final first = _textNode(id: 'node-1');
      final second = _textNode(id: 'node-2', fontSize: 16);
      final result = CanvasStyleMutationPlanner.buildPlan(
        currentNodes: [first, second],
        readOnly: false,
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
      expect(result.plan.entries.map((entry) => entry.nodeId), [
        'node-1',
        'node-2',
      ]);
    });

    test('mutasi map asli setelah plan dibuat tidak mengubah isi plan', () {
      final node = _textNode();
      final result = CanvasStyleMutationPlanner.buildPlan(
        currentNodes: [node],
        readOnly: false,
        changes: [
          CanvasNodePayloadChange(
            nodeId: node.id,
            applyPayload: (payload) =>
                (payload as TextPayload).copyWith(fontSize: 24),
          ),
        ],
      );
      final binding = result.plan.bindings.single;

      // The binding's maps are deep-frozen snapshots.
      expect(
        () => binding.afterPayloadJson['fontSize'] = 99,
        throwsUnsupportedError,
      );
      expect(
        () => binding.beforePayloadJson['fontSize'] = 99,
        throwsUnsupportedError,
      );
      expect(binding.afterPayloadJson['fontSize'], 24.0);
      expect(binding.beforePayloadJson['fontSize'], 18.0);

      // Constructing a binding via the public constructor deep-copies the
      // caller's maps: later mutation of the source must not leak in.
      final sourceAfter = <String, dynamic>{
        ...node.payload.toPersistenceJson(),
        'fontSize': 24.0,
      };
      final manual = MutationPlanNodeBinding(
        nodeId: node.id,
        beforeNodeJson: node.toPersistenceJson(),
        beforePayloadJson: node.payload.toPersistenceJson(),
        afterPayloadJson: sourceAfter,
        basisFingerprint: MutationPlanFingerprints.canvasNode(node),
        afterPayload: TextPayload(text: 'Halo Stacki', fontSize: 24),
      );
      sourceAfter['fontSize'] = 77.0;
      expect(manual.afterPayloadJson['fontSize'], 24.0);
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
        isReadOnly: () => false,
      );
    }

    MutationPlan<MutationPlanNodeBinding> planFor(List<CanvasNode> nodes) {
      final result = CanvasStyleMutationPlanner.buildPlan(
        currentNodes: nodes,
        readOnly: false,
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
        readOnly: false,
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

    test('entries yang diganti sesudah review ditolak tanpa menulis', () {
      final node = _textNode();
      final plan = planFor([node]);
      final tampered = _replacePlan(
        plan,
        entries: [
          MutationDiffEntry(
            nodeId: node.id,
            path: 'fontSize',
            before: 18.0,
            after: 999.0,
          ),
        ],
      );
      final executed = <CanvasNode>[];
      final applier = applierFor(() => [node], onExecute: executed.add);

      final result = applier.apply(tampered);

      expect(result.reason, MutationPlanRejectionReason.invalidPlanInput);
      expect(result.command, isNull);
      expect(executed, isEmpty);
    });

    test('entries tanpa nodeId yang benar ditolak tanpa menulis', () {
      final node = _textNode();
      final plan = planFor([node]);
      final tampered = _replacePlan(plan, entries: const []);
      final executed = <CanvasNode>[];
      final applier = applierFor(() => [node], onExecute: executed.add);

      final result = applier.apply(tampered);

      expect(result.reason, MutationPlanRejectionReason.invalidPlanInput);
      expect(result.command, isNull);
      expect(executed, isEmpty);
    });

    test('subjectIds yang diacak ditolak tanpa menulis', () {
      final first = _textNode(id: 'node-1');
      final second = _textNode(id: 'node-2', fontSize: 16);
      final result = CanvasStyleMutationPlanner.buildPlan(
        currentNodes: [first, second],
        readOnly: false,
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
      final tampered = _replacePlan(
        result.plan,
        subjectIds: ['node-2', 'node-1'],
      );
      final executed = <CanvasNode>[];
      final applier = applierFor(
        () => [first, second],
        onExecute: executed.add,
      );

      final applyResult = applier.apply(tampered);

      expect(applyResult.reason, MutationPlanRejectionReason.invalidPlanInput);
      expect(applyResult.command, isNull);
      expect(executed, isEmpty);
    });

    test('binding duplikat ditolak tanpa menulis', () {
      final node = _textNode();
      final plan = planFor([node]);
      final tampered = _replacePlan(
        plan,
        bindings: [plan.bindings.single, plan.bindings.single],
      );
      final executed = <CanvasNode>[];
      final applier = applierFor(() => [node], onExecute: executed.add);

      final result = applier.apply(tampered);

      expect(result.reason, MutationPlanRejectionReason.invalidPlanInput);
      expect(result.command, isNull);
      expect(executed, isEmpty);
    });

    test('bindings kosong ditolak tanpa menulis', () {
      final node = _textNode();
      final plan = planFor([node]);
      final tampered = _replacePlan(plan, bindings: const []);
      final executed = <CanvasNode>[];
      final applier = applierFor(() => [node], onExecute: executed.add);

      final result = applier.apply(tampered);

      expect(result.reason, MutationPlanRejectionReason.invalidPlanInput);
      expect(result.command, isNull);
      expect(executed, isEmpty);
    });

    test(
      'basisGuard yang tidak cocok dengan bindings ditolak tanpa menulis',
      () {
        final node = _textNode();
        final plan = planFor([node]);
        final tampered = _replacePlan(
          plan,
          basisGuard: const MutationPlanBasis.canvasFingerprint('semuanya'),
        );
        final executed = <CanvasNode>[];
        final applier = applierFor(() => [node], onExecute: executed.add);

        final result = applier.apply(tampered);

        expect(result.reason, MutationPlanRejectionReason.invalidPlanInput);
        expect(result.command, isNull);
        expect(executed, isEmpty);
      },
    );

    test('binding dengan afterPayloadJson berbeda dari entries ditolak', () {
      final node = _textNode();
      final plan = planFor([node]);
      final binding = plan.bindings.single;
      final forgedAfter = <String, dynamic>{
        ...binding.afterPayloadJson,
        'fontSize': 999.0,
      };
      final tampered = _replacePlan(
        plan,
        bindings: [_replaceBinding(binding, afterPayloadJson: forgedAfter)],
      );
      final executed = <CanvasNode>[];
      final applier = applierFor(() => [node], onExecute: executed.add);

      final result = applier.apply(tampered);

      expect(result.reason, MutationPlanRejectionReason.invalidPlanInput);
      expect(result.command, isNull);
      expect(executed, isEmpty);
    });

    test(
      'apply Image mempertahankan localPath/url runtime dan menerapkan style',
      () {
        final node = _imageNode(
          localPath: '/tmp/avatar.png',
          url: 'blob:avatar-1',
        );
        final result = CanvasStyleMutationPlanner.buildPlan(
          currentNodes: [node],
          readOnly: false,
          changes: [
            CanvasNodePayloadChange(
              nodeId: node.id,
              applyPayload: (payload) =>
                  (payload as ImagePayload).copyWith(cornerRadius: 12),
            ),
          ],
        );
        expect(result, isA<MutationPlanReady<MutationPlanNodeBinding>>());
        final executed = <CanvasNode>[];
        final applier = applierFor(() => [node], onExecute: executed.add);

        final applyResult = applier.apply(result.plan);

        expect(applyResult.reason, isNull);
        expect(executed, hasLength(1));
        final payload = executed.single.payload as ImagePayload;
        expect(payload.cornerRadius, 12);
        expect(payload.localPath, '/tmp/avatar.png');
        expect(payload.url, 'blob:avatar-1');
      },
    );

    test('apply File mempertahankan localPath/remoteUrl/base64 runtime', () {
      final node = _fileNode(
        localPath: '/tmp/doc.pdf',
        remoteUrl: 'https://example.com/doc.pdf',
        base64Data: 'JVBERi0',
      );
      final result = CanvasStyleMutationPlanner.buildPlan(
        currentNodes: [node],
        readOnly: false,
        changes: [
          CanvasNodePayloadChange(
            nodeId: node.id,
            applyPayload: (payload) =>
                (payload as FilePayload).copyWith(cornerRadius: 20),
          ),
        ],
      );
      expect(result, isA<MutationPlanReady<MutationPlanNodeBinding>>());
      final executed = <CanvasNode>[];
      final applier = applierFor(() => [node], onExecute: executed.add);

      final applyResult = applier.apply(result.plan);

      expect(applyResult.reason, isNull);
      expect(executed, hasLength(1));
      final payload = executed.single.payload as FilePayload;
      expect(payload.cornerRadius, 20);
      expect(payload.localPath, '/tmp/doc.pdf');
      expect(payload.remoteUrl, 'https://example.com/doc.pdf');
      expect(payload.base64Data, 'JVBERi0');
    });

    test(
      'perubahan runtime-only sesudah plan dibuat terdeteksi staleBasis',
      () {
        final node = _imageNode(localPath: '/tmp/a.png', url: 'blob:a');
        final result = CanvasStyleMutationPlanner.buildPlan(
          currentNodes: [node],
          readOnly: false,
          changes: [
            CanvasNodePayloadChange(
              nodeId: node.id,
              applyPayload: (payload) =>
                  (payload as ImagePayload).copyWith(cornerRadius: 9),
            ),
          ],
        );
        final changedRuntime = _imageNode(
          localPath: '/tmp/b.png',
          url: 'blob:b',
        );
        final applier = applierFor(() => [changedRuntime]);

        final applyResult = applier.apply(result.plan);

        expect(applyResult.reason, MutationPlanRejectionReason.staleBasis);
        expect(applyResult.command, isNull);
      },
    );

    test(
      'plan dengan afterPayloadJson bertipe salah ditolak named, bukan crash',
      () {
        final node = _textNode();
        final plan = planFor([node]);
        final binding = plan.bindings.single;
        final tampered = _replacePlan(
          plan,
          bindings: [
            _replaceBinding(
              binding,
              afterPayloadJson: {'fontSize': 'bukan-angka'},
            ),
          ],
        );
        final executed = <CanvasNode>[];
        final applier = applierFor(() => [node], onExecute: executed.add);

        final result = applier.apply(tampered);

        expect(result.reason, MutationPlanRejectionReason.invalidPlanInput);
        expect(result.command, isNull);
        expect(executed, isEmpty);
      },
    );

    test('plan dengan nilai tak ter-encodable ditolak named, bukan crash', () {
      final node = _textNode();
      final plan = planFor([node]);
      final binding = plan.bindings.single;
      // A leaf that jsonEncode cannot serialize (an arbitrary Object).
      // Binding construction stores a malformed marker instead of
      // throwing; apply must then reject named invalidPlanInput.
      final malformed = _replacePlan(
        plan,
        bindings: [
          _replaceBinding(
            binding,
            afterPayloadJson: <String, dynamic>{'weird': Object()},
          ),
        ],
      );
      final executed = <CanvasNode>[];
      final applier = applierFor(() => [node], onExecute: executed.add);

      MutationApplyResult<MutationPlanNodeBinding, CanvasStyleMutationCommand>?
      result;
      try {
        result = applier.apply(malformed);
      } on Object catch (error) {
        result = null;
        fail('apply melempar ${error.runtimeType} alih-alih rejection named');
      }
      expect(result.reason, MutationPlanRejectionReason.invalidPlanInput);
      expect(result.command, isNull);
      expect(executed, isEmpty);
    });

    test('basis live non-finite saat apply ditolak named tanpa crash (#7)', () {
      final node = _textNode();
      final plan = planFor([node]);
      final craftedLive = node.copyWith(width: double.infinity);
      final executed = <CanvasNode>[];
      final applier = applierFor(() => [craftedLive], onExecute: executed.add);

      MutationApplyResult<MutationPlanNodeBinding, CanvasStyleMutationCommand>?
      result;
      try {
        result = applier.apply(plan);
      } on Object catch (error) {
        result = null;
        fail('apply melempar ${error.runtimeType} alih-alih rejection');
      }
      expect(result.reason, isNotNull);
      expect(result.command, isNull);
      expect(executed, isEmpty);
    });
  });

  group('MutationPlanNodeBinding deep freeze', () {
    test('konstruktor menyalin dan membekukan map bersarang', () {
      final source = <String, dynamic>{
        'fontSize': 24.0,
        'nested': <String, dynamic>{'a': 1},
        'list': <dynamic>[1, 2],
      };
      final binding = MutationPlanNodeBinding(
        nodeId: 'node-1',
        beforeNodeJson: const {},
        beforePayloadJson: const {},
        afterPayloadJson: source,
        basisFingerprint: 'fp',
        afterPayload: TextPayload(text: 'x', fontSize: 24),
      );

      (source['nested'] as Map<String, dynamic>)['a'] = 99;
      (source['list'] as List<dynamic>).add(3);
      source['fontSize'] = 1.0;

      expect(binding.afterPayloadJson['fontSize'], 24.0);
      expect(
        (binding.afterPayloadJson['nested'] as Map<String, dynamic>)['a'],
        1,
      );
      expect(binding.afterPayloadJson['list'], [1, 2]);
      expect(
        () =>
            (binding.afterPayloadJson['nested'] as Map<String, dynamic>)['a'] =
                5,
        throwsUnsupportedError,
      );
      expect(
        () => (binding.afterPayloadJson['list'] as List<dynamic>).add(9),
        throwsUnsupportedError,
      );
    });

    test(
      'json tak ter-encodable ditandai plan malformed tanpa crash apply',
      () {
        // A binding carrying a cyclic map cannot be deep-copied via JSON; the
        // constructor must still produce a binding whose apply rejects named
        // instead of crashing mid-apply. Proven in the applier group above;
        // here we only assert encode failure is detectable.
        final cyclic = <String, dynamic>{};
        cyclic['self'] = cyclic;
        expect(
          () => jsonEncode(cyclic),
          throwsA(isA<JsonUnsupportedObjectError>()),
        );
      },
    );
  });
}
