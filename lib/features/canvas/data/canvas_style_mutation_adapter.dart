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
/// the payload-inclusive [MutationPlanFingerprints] basis, and enforces the
/// readOnly/locked gate. Apply re-reads the nodes, re-checks the gate,
/// recomputes every binding's fingerprint, and only then executes one
/// undoable command through the injected `executeCommand` — the exact
/// `DocumentNodesNotifier.executeCommand` seam. Nothing here writes outside
/// the existing command pattern.
abstract final class CanvasStyleMutationPlanner {
  static MutationPlanResult<MutationPlanNodeBinding> buildPlan({
    required List<CanvasNode> currentNodes,
    required List<CanvasNodePayloadChange> changes,
    bool readOnly = false,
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
      final currentPayload = node.payload;
      final nextPayload = change.applyPayload(currentPayload);
      if (nextPayload.runtimeType != currentPayload.runtimeType) {
        return MutationPlanRejected<MutationPlanNodeBinding>(
          MutationPlanRejectionReason.invalidPlanInput,
          detail: 'Change for node ${change.nodeId} replaces the payload type.',
        );
      }
      final beforeJson = currentPayload.toPersistenceJson();
      final afterJson = nextPayload.toPersistenceJson();
      final diffEntries = MutationDiff.derive(beforeJson, afterJson);
      if (diffEntries.isEmpty) continue;
      entries.addAll(diffEntries);
      bindings.add(
        MutationPlanNodeBinding(
          nodeId: node.id,
          beforeNodeJson: node.toPersistenceJson(),
          beforePayloadJson: beforeJson,
          afterPayloadJson: afterJson,
          basisFingerprint: MutationPlanFingerprints.canvasNode(node),
        ),
      );
    }

    if (bindings.isEmpty) {
      return const MutationPlanRejected<MutationPlanNodeBinding>(
        MutationPlanRejectionReason.noChanges,
      );
    }

    final fingerprint = bindings.map((b) => b.basisFingerprint).join('||');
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
}

/// Applies canvas style plans built by [CanvasStyleMutationPlanner].
///
/// Construction injects only the seams the panel already has: a reader for
/// the current node list and `DocumentNodesNotifier.executeCommand`.
@immutable
class CanvasStyleMutationApplier {
  /// Reads the current node list at apply time.
  final List<CanvasNode> Function() readNodes;

  /// Executes the built command; in production this is
  /// `documentNodesProvider.notifier.executeCommand`.
  final void Function(EditorCommand command) executeCommand;

  /// Whether the collaboration surface is currently read-only.
  final bool Function() isReadOnly;

  CanvasStyleMutationApplier({
    required this.readNodes,
    required this.executeCommand,
    bool Function()? isReadOnly,
  }) : isReadOnly = isReadOnly ?? (() => false);

  MutationApplyResult<MutationPlanNodeBinding, CanvasStyleMutationCommand>
  apply(MutationPlan<MutationPlanNodeBinding> plan) {
    if (isReadOnly()) {
      return const MutationApplyRejected<
        MutationPlanNodeBinding,
        CanvasStyleMutationCommand
      >(MutationPlanRejectionReason.gateBlocked);
    }
    final basis = plan.basisGuard;
    if (basis is! CanvasFingerprintBasis) {
      return const MutationApplyRejected<
        MutationPlanNodeBinding,
        CanvasStyleMutationCommand
      >(MutationPlanRejectionReason.invalidPlanInput);
    }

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
      if (MutationPlanFingerprints.canvasNode(current) !=
          binding.basisFingerprint) {
        return const MutationApplyRejected<
          MutationPlanNodeBinding,
          CanvasStyleMutationCommand
        >(MutationPlanRejectionReason.staleBasis);
      }
      final payload = CanvasNode.fromJson({
        'id': current.id,
        'type': current.type.name,
        'x': current.x,
        'y': current.y,
        'width': current.width,
        'height': current.height,
        'payload': binding.afterPayloadJson,
      }).payload;
      if (payload.runtimeType != current.payload.runtimeType) {
        return const MutationApplyRejected<
          MutationPlanNodeBinding,
          CanvasStyleMutationCommand
        >(MutationPlanRejectionReason.invalidPlanInput);
      }
      final afterNode = current.copyWith(payload: payload);
      commands.add(UpdateNodeCommand(oldNode: current, newNode: afterNode));
      canvasChanges.add(
        CanvasNodePayloadChange(
          nodeId: binding.nodeId,
          applyPayload: (_) => payload,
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
}

/// Convenience getters mirroring the plan's canvas subject ids.
extension MutationPlanCanvasAccess<T> on MutationPlan<T> {
  List<String> get affectedNodeIds => subjectIds;
}
