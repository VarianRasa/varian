import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../../../domain/models/node.dart';
import '../../../domain/models/node_payload.dart';
import '../../../features/mutation_review/domain/mutation_plan.dart';
import '../../../features/mutation_review/domain/mutation_plan_fingerprint.dart';
import '../commands/editor_commands.dart';

/// One requested payload change for one node, in planner terms.
///
/// [applyPayload] receives the node's *current* payload (re-read at plan
/// time, never a build-time snapshot) and returns the desired payload. The
/// result must keep the same runtime type as the current payload; style
/// edits via `copyWith` satisfy that by construction.
@immutable
class CanvasNodePayloadChange {
  final String nodeId;
  final NodePayload Function(NodePayload current) applyPayload;

  const CanvasNodePayloadChange({
    required this.nodeId,
    required this.applyPayload,
  });
}

/// The canvas payload of an applied plan: one undoable command step.
///
/// [command] is the single `EditorCommand` executed for the whole plan — a
/// `CompositeEditorCommand` for multi-node plans, an `UpdateNodeCommand`
/// for single-node plans — so one undo restores every *before* value at
/// once. [canvasChanges] are the typed bindings that produced it.
@immutable
class CanvasStyleMutationCommand {
  final EditorCommand command;
  final List<CanvasNodePayloadChange> canvasChanges;

  CanvasStyleMutationCommand({
    required this.command,
    required List<CanvasNodePayloadChange> canvasChanges,
  }) : canvasChanges = List<CanvasNodePayloadChange>.unmodifiable(
         canvasChanges,
       );
}

/// Builds canvas style plans, and applies them, per master spec §5.3.
///
/// Plan building re-reads the current nodes (the caller passes the live
/// provider state, mirroring `StackiStylePanel._updatePayload`), derives
/// the per-field diff from before/after payload persistence JSON, captures
/// the live [MutationPlanFingerprints] basis, and enforces the readOnly/
/// locked gate. Apply re-reads the nodes, re-checks the gate, re-derives
/// every binding's diff and fingerprint, and only then executes one
/// undoable command through the injected `executeCommand` — the exact
/// `DocumentNodesNotifier.executeCommand` seam. Nothing here writes outside
/// the existing command pattern.
///
/// Security contract (2026-12-10 review, findings #1–#6): the plan's
/// `basisGuard`, `subjectIds`, `entries`, and `bindings` must all agree
/// with each other before anything executes — see
/// [CanvasStyleMutationApplier.apply].
abstract final class CanvasStyleMutationPlanner {
  /// Separator joining per-binding fingerprints into the plan-level
  /// [MutationPlanBasis.canvasFingerprint] guard, in binding order.
  static const String fingerprintSeparator = '||';

  static MutationPlanResult<MutationPlanNodeBinding> buildPlan({
    required List<CanvasNode> currentNodes,
    required List<CanvasNodePayloadChange> changes,
    required bool readOnly,
    String label = 'Style change',
    String? planId,
    DateTime? createdAt,
  }) {
    if (changes.isEmpty) {
      return const MutationPlanRejected<MutationPlanNodeBinding>(
        MutationPlanRejectionReason.noChanges,
      );
    }
    if (readOnly) {
      return const MutationPlanRejected<MutationPlanNodeBinding>(
        MutationPlanRejectionReason.gateBlocked,
        detail: 'Plan requested while the surface is read-only.',
      );
    }

    final nodesById = {for (final node in currentNodes) node.id: node};
    final bindings = <MutationPlanNodeBinding>[];
    final entries = <MutationDiffEntry>[];
    final seenIds = <String>{};
    for (final change in changes) {
      if (!seenIds.add(change.nodeId)) {
        return MutationPlanRejected<MutationPlanNodeBinding>(
          MutationPlanRejectionReason.invalidPlanInput,
          detail: 'Duplicate change for node ${change.nodeId}.',
        );
      }
      final node = nodesById[change.nodeId];
      if (node == null || node.locked) {
        return MutationPlanRejected<MutationPlanNodeBinding>(
          MutationPlanRejectionReason.gateBlocked,
          detail: 'Node ${change.nodeId} is missing or locked.',
        );
      }
      // Finding #7: non-finite numerics cannot be JSON-encoded for the
      // fingerprint/diff. Reject named before any encoding happens
      // instead of crashing the commit with JsonUnsupportedObjectError.
      if (!_isFiniteNode(node)) {
        return MutationPlanRejected<MutationPlanNodeBinding>(
          MutationPlanRejectionReason.invalidPlanInput,
          detail: 'Node ${change.nodeId} has non-finite numeric values.',
        );
      }
      final currentPayload = node.payload;
      NodePayload nextPayload;
      try {
        nextPayload = change.applyPayload(currentPayload);
      } on TypeError {
        // Finding #8 (defense in depth): a panel closure casting the
        // provider payload must not crash the commit when the payload
        // type changed between build and commit. The panel type-guards
        // its closures; the planner still converts any residual cast
        // failure into a named rejection.
        return MutationPlanRejected<MutationPlanNodeBinding>(
          MutationPlanRejectionReason.invalidPlanInput,
          detail: 'Payload type changed for node ${change.nodeId}.',
        );
      }
      if (nextPayload.runtimeType != currentPayload.runtimeType) {
        return MutationPlanRejected<MutationPlanNodeBinding>(
          MutationPlanRejectionReason.invalidPlanInput,
          detail: 'Change for node ${change.nodeId} replaces the payload type.',
        );
      }
      if (!_isFiniteJson(nextPayload.toPersistenceJson())) {
        return MutationPlanRejected<MutationPlanNodeBinding>(
          MutationPlanRejectionReason.invalidPlanInput,
          detail:
              'Change for node ${change.nodeId} produces non-finite values.',
        );
      }
      final beforeJson = currentPayload.toPersistenceJson();
      final afterJson = nextPayload.toPersistenceJson();
      final diffEntries = MutationDiff.derive(
        beforeJson,
        afterJson,
        nodeId: node.id,
      );
      if (diffEntries.isEmpty) continue;
      entries.addAll(diffEntries);
      bindings.add(
        MutationPlanNodeBinding(
          nodeId: node.id,
          beforeNodeJson: node.toPersistenceJson(),
          beforePayloadJson: beforeJson,
          afterPayloadJson: afterJson,
          basisFingerprint: MutationPlanFingerprints.canvasNode(node),
          // Typed clone (finding #2): apply writes this payload directly,
          // so runtime-only fields (localPath, url, ...) that the
          // persistence projection drops survive the review round-trip.
          afterPayload: nextPayload.clone(),
        ),
      );
    }

    if (bindings.isEmpty) {
      return const MutationPlanRejected<MutationPlanNodeBinding>(
        MutationPlanRejectionReason.noChanges,
      );
    }

    final fingerprint = bindings
        .map((binding) => binding.basisFingerprint)
        .join(fingerprintSeparator);
    return MutationPlanReady<MutationPlanNodeBinding>(
      MutationPlan<MutationPlanNodeBinding>(
        id: planId ?? const Uuid().v4(),
        label: label,
        createdAt: createdAt ?? DateTime.now(),
        entries: entries,
        subjectIds: [for (final binding in bindings) binding.nodeId],
        basisGuard: MutationPlanBasis.canvasFingerprint(fingerprint),
        bindings: bindings,
      ),
    );
  }

  /// True when every numeric field of [node]'s live JSON is finite.
  ///
  /// Inspects the encoded form (the same representation the fingerprint
  /// and diff consume) so nested payload numerics are covered too.
  static bool _isFiniteNode(CanvasNode node) => _isFiniteJson(node.toJson());

  /// Recursively checks that no `double` in [value] is NaN or infinite.
  static bool _isFiniteJson(Object? value) {
    return switch (value) {
      double number => number.isFinite,
      Map map => map.values.every(_isFiniteJson),
      List list => list.every(_isFiniteJson),
      _ => true,
    };
  }
}

/// Applies canvas style plans built by [CanvasStyleMutationPlanner].
///
/// Construction injects only the seams the panel already has: a reader for
/// the current node list and `DocumentNodesNotifier.executeCommand`.
/// [isReadOnly] is required (finding #3): there is no fail-open default —
/// omitting the gate is a compile error, never a silent `false`.
///
/// Apply contract (finding #1): before executing anything, the applier
/// verifies the whole plan is internally consistent — the basis guard is
/// the `||`-join of the per-binding fingerprints, `subjectIds` equals the
/// binding node ids in order, bindings are non-empty and duplicate-free,
/// and `plan.entries` equals the diff re-derived per binding from its
/// before/after persistence JSON (including each entry's `nodeId`). Only
/// then does it re-check the live gate/basis per node and build commands.
/// Malformed input anywhere along that path (unencodable JSON, wrong leaf
/// types, ...) rejects as `invalidPlanInput` instead of throwing
/// (finding #4).
@immutable
class CanvasStyleMutationApplier {
  /// Reads the current node list at apply time.
  final List<CanvasNode> Function() readNodes;

  /// Executes the built command; in production this is
  /// `documentNodesProvider.notifier.executeCommand`.
  final void Function(EditorCommand command) executeCommand;

  /// Whether the collaboration surface is currently read-only.
  final bool Function() isReadOnly;

  const CanvasStyleMutationApplier({
    required this.readNodes,
    required this.executeCommand,
    required this.isReadOnly,
  });

  MutationApplyResult<MutationPlanNodeBinding, CanvasStyleMutationCommand>
  apply(MutationPlan<MutationPlanNodeBinding> plan) {
    try {
      return _applyVerified(plan);
    } on FormatException catch (error) {
      return _invalid(error.message);
    } on TypeError catch (error) {
      return _invalid('$error');
    } on JsonUnsupportedObjectError catch (error) {
      return _invalid('$error');
    } on UnsupportedError catch (error) {
      return _invalid('$error');
    }
  }

  MutationApplyResult<MutationPlanNodeBinding, CanvasStyleMutationCommand>
  _invalid(String detail) =>
      const MutationApplyRejected<
        MutationPlanNodeBinding,
        CanvasStyleMutationCommand
      >(MutationPlanRejectionReason.invalidPlanInput);

  MutationApplyResult<MutationPlanNodeBinding, CanvasStyleMutationCommand>
  _applyVerified(MutationPlan<MutationPlanNodeBinding> plan) {
    if (isReadOnly()) {
      return const MutationApplyRejected<
        MutationPlanNodeBinding,
        CanvasStyleMutationCommand
      >(MutationPlanRejectionReason.gateBlocked);
    }
    final basis = plan.basisGuard;
    if (basis is! CanvasFingerprintBasis) {
      return _invalid('basis guard is not a canvas fingerprint');
    }

    // --- Finding #1: verify the plan is internally consistent. ---
    if (plan.bindings.isEmpty) {
      return _invalid('plan has no bindings');
    }
    final bindingNodeIds = [
      for (final binding in plan.bindings) binding.nodeId,
    ];
    if (bindingNodeIds.toSet().length != bindingNodeIds.length) {
      return _invalid('plan has duplicate bindings');
    }
    if (!_listEquals(plan.subjectIds, bindingNodeIds)) {
      return _invalid('subjectIds do not match binding node ids');
    }
    final expectedGuard = plan.bindings
        .map((binding) => binding.basisFingerprint)
        .join(CanvasStyleMutationPlanner.fingerprintSeparator);
    if (basis.fingerprint != expectedGuard) {
      return _invalid('basis guard does not match binding fingerprints');
    }

    final derivedEntries = <MutationDiffEntry>[];
    for (final binding in plan.bindings) {
      if (binding.isMalformed) {
        return _invalid('binding ${binding.nodeId} is malformed');
      }
      // Findings #4/#7: encodability and finiteness are verified before
      // any fingerprint/diff computation consumes these snapshots, so a
      // malformed or non-finite plan rejects named instead of throwing.
      if (!_isEncodableJson(binding.beforePayloadJson) ||
          !_isEncodableJson(binding.afterPayloadJson) ||
          !_isFiniteJson(binding.beforePayloadJson) ||
          !_isFiniteJson(binding.afterPayloadJson)) {
        return _invalid('binding ${binding.nodeId} is not encodable/finite');
      }
      // Cross-check the typed payload against its reviewed JSON snapshot:
      // the typed clone is what apply writes, so its persistence
      // projection must equal the after-JSON the diff was derived from.
      final typedAfterJson = binding.afterPayload.toPersistenceJson();
      if (!_deepJsonEquals(typedAfterJson, binding.afterPayloadJson)) {
        return _invalid(
          'typed payload disagrees with after snapshot for ${binding.nodeId}',
        );
      }
      derivedEntries.addAll(
        MutationDiff.derive(
          binding.beforePayloadJson,
          binding.afterPayloadJson,
          nodeId: binding.nodeId,
        ),
      );
    }
    if (!_listEquals(plan.entries, derivedEntries)) {
      return _invalid('plan entries do not match re-derived diff');
    }

    // --- Live revalidation: gate + basis per node, then typed write. ---
    final nodesById = {for (final node in readNodes()) node.id: node};
    final commands = <EditorCommand>[];
    final canvasChanges = <CanvasNodePayloadChange>[];
    for (final binding in plan.bindings) {
      final current = nodesById[binding.nodeId];
      if (current == null) {
        return const MutationApplyRejected<
          MutationPlanNodeBinding,
          CanvasStyleMutationCommand
        >(MutationPlanRejectionReason.staleBasis);
      }
      if (current.locked) {
        return const MutationApplyRejected<
          MutationPlanNodeBinding,
          CanvasStyleMutationCommand
        >(MutationPlanRejectionReason.gateBlocked);
      }
      // Finding #7: a basis node with non-finite numerics can never match
      // a finite reviewed fingerprint; reject named before fingerprinting
      // instead of letting the encoder throw.
      if (!_isFiniteJson(current.toJson())) {
        return _invalid('live node ${binding.nodeId} is non-finite');
      }
      if (MutationPlanFingerprints.canvasNode(current) !=
          binding.basisFingerprint) {
        return const MutationApplyRejected<
          MutationPlanNodeBinding,
          CanvasStyleMutationCommand
        >(MutationPlanRejectionReason.staleBasis);
      }
      // Finding #2: write the planner's typed clone via copyWith — never
      // rebuild the payload from persistence JSON (that round-trip drops
      // runtime fields such as localPath/url). The live node's runtime
      // fields are identical to the reviewed ones: the fingerprint above
      // covers them, so this cannot silently overwrite a newer handle.
      final typedNext = binding.afterPayload;
      if (typedNext.runtimeType != current.payload.runtimeType) {
        return _invalid('payload type changed for ${binding.nodeId}');
      }
      final afterNode = current.copyWith(payload: typedNext);
      commands.add(UpdateNodeCommand(oldNode: current, newNode: afterNode));
      canvasChanges.add(
        CanvasNodePayloadChange(
          nodeId: binding.nodeId,
          applyPayload: (_) => typedNext,
        ),
      );
    }

    final command = commands.length == 1
        ? commands.single
        : CompositeEditorCommand(label: plan.label, commands: commands);
    executeCommand(command);
    return MutationApplyApplied<
      MutationPlanNodeBinding,
      CanvasStyleMutationCommand
    >(
      CanvasStyleMutationCommand(
        command: command,
        canvasChanges: canvasChanges,
      ),
    );
  }

  static bool _listEquals<T>(List<T> a, List<T> b) {
    if (a.length != b.length) return false;
    for (var index = 0; index < a.length; index++) {
      if (a[index] != b[index]) return false;
    }
    return true;
  }

  static bool _deepJsonEquals(Object? a, Object? b) {
    if (identical(a, b)) return true;
    if (a is Map && b is Map) {
      if (a.length != b.length) return false;
      for (final key in a.keys) {
        if (!b.containsKey(key) || !_deepJsonEquals(a[key], b[key])) {
          return false;
        }
      }
      return true;
    }
    if (a is List && b is List) {
      if (a.length != b.length) return false;
      for (var index = 0; index < a.length; index++) {
        if (!_deepJsonEquals(a[index], b[index])) return false;
      }
      return true;
    }
    return a == b;
  }

  /// Recursively checks that no `double` in [value] is NaN or infinite
  /// (finding #7 mirror of the planner's guard).
  static bool _isFiniteJson(Object? value) {
    return switch (value) {
      double number => number.isFinite,
      Map map => map.values.every(_isFiniteJson),
      List list => list.every(_isFiniteJson),
      _ => true,
    };
  }

  /// True when [value] survives `jsonEncode` (finding #4): cycles and
  /// arbitrary objects throw [JsonUnsupportedObjectError] there.
  static bool _isEncodableJson(Object? value) {
    try {
      jsonEncode(value);
      return true;
    } on Object {
      return false;
    }
  }
}

/// Convenience getters mirroring the plan's canvas subject ids.
extension MutationPlanCanvasAccess<T> on MutationPlan<T> {
  List<String> get affectedNodeIds => subjectIds;
}
