import 'package:flutter/foundation.dart';

/// A generically typed, reviewable mutation plan (Stacki phase 2).
///
/// A plan captures the *before*/*after* snapshots of one or more subjects,
/// the per-field diff derived from those snapshots, and a mandatory basis
/// guard. An adapter must revalidate the basis before applying; when the
/// basis moved underneath the review the apply is rejected as
/// [MutationPlanRejectionReason.staleBasis] instead of writing over newer
/// state. Expected rejection is a value, not an exception thrown through UI
/// or adapter layers.
///
/// The type deliberately stays parallel to the AI canvas transaction types
/// (`AICanvasActionPreview`, `AICanvasTransactionEntry`): those persisted
/// contracts keep their existing semantics and fingerprint while generic
/// style/settings mutations get a payload-aware basis guard here.
@immutable
class MutationPlan<T> {
  /// Stable identity of this plan inside the review surface.
  final String id;

  /// Human-readable summary shown above the diff (e.g. "Typography").
  final String label;

  /// When this plan was captured.
  final DateTime createdAt;

  /// Per-field diff derived from the before/after snapshots.
  final List<MutationDiffEntry> entries;

  /// Ids of every subject this plan touches.
  final List<String> subjectIds;

  /// Mandatory basis guard captured with the plan. A plan without a basis
  /// cannot be applied (see [MutationPlanBasis]).
  final MutationPlanBasis basisGuard;

  /// Canvas node ids touched by this plan (empty for other universes).
  ///
  /// Mirrors `AICanvasActionPreview.affectedNodeIds` so review surfaces can
  /// highlight affected subjects without knowing the binding type.
  List<String> get affectedNodeIds => bindings
      .whereType<MutationPlanNodeBinding>()
      .map((binding) => binding.nodeId)
      .toList(growable: false);

  /// Typed bindings of every touched subject.
  ///
  /// Canvas plans bind this to [MutationPlanNodeBinding] so the applier can
  /// build undoable editor commands from the before/after snapshots.
  final List<T> bindings;

  MutationPlan({
    required this.id,
    required this.label,
    required this.createdAt,
    required List<MutationDiffEntry> entries,
    required List<String> subjectIds,
    required this.basisGuard,
    required List<T> bindings,
  }) : entries = List<MutationDiffEntry>.unmodifiable(entries),
       subjectIds = List<String>.unmodifiable(subjectIds),
       bindings = List<T>.unmodifiable(bindings);

  bool get isEmpty => entries.isEmpty;
}

/// One per-field before/after change derived from JSON snapshots.
///
/// [path] is the dot-joined JSON key path inside the subject snapshot
/// (payload persistence JSON for canvas nodes, value JSON for settings).
/// [before] and [after] are the JSON values at that path; `null` values
/// mean the key was absent on that side.
@immutable
class MutationDiffEntry {
  final String path;
  final Object? before;
  final Object? after;

  const MutationDiffEntry({
    required this.path,
    required this.before,
    required this.after,
  });

  @override
  bool operator ==(Object other) =>
      other is MutationDiffEntry &&
      other.path == path &&
      other.before == before &&
      other.after == after;

  @override
  int get hashCode => Object.hash(path, before, after);

  @override
  String toString() => 'MutationDiffEntry($path: $before -> $after)';
}

/// Derives per-field diffs from before/after JSON snapshots.
///
/// The diff is always *derived* from snapshots, never hand-written by the
/// caller: only paths whose values differ are included, so an empty result
/// reliably means "nothing would change" and plans with an empty diff are
/// rejected as [MutationPlanRejectionReason.noChanges].
abstract final class MutationDiff {
  static List<MutationDiffEntry> derive(
    Map<String, dynamic> before,
    Map<String, dynamic> after,
  ) {
    final entries = <MutationDiffEntry>[];
    _collect('', before, after, entries);
    return List<MutationDiffEntry>.unmodifiable(entries);
  }

  static void _collect(
    String prefix,
    Object? before,
    Object? after,
    List<MutationDiffEntry> entries,
  ) {
    if (before is Map && after is Map) {
      final keys = <String>{
        ...before.keys.map((key) => key.toString()),
        ...after.keys.map((key) => key.toString()),
      }.toList()..sort();
      for (final key in keys) {
        final path = prefix.isEmpty ? key : '$prefix.$key';
        _collect(path, before[key], after[key], entries);
      }
      return;
    }
    if (!_deepEquals(before, after)) {
      entries.add(
        MutationDiffEntry(path: prefix, before: before, after: after),
      );
    }
  }

  static bool _deepEquals(Object? a, Object? b) {
    if (identical(a, b)) return true;
    if (a is Map && b is Map) {
      if (a.length != b.length) return false;
      for (final key in a.keys) {
        if (!b.containsKey(key) || !_deepEquals(a[key], b[key])) return false;
      }
      return true;
    }
    if (a is List && b is List) {
      if (a.length != b.length) return false;
      for (var index = 0; index < a.length; index++) {
        if (!_deepEquals(a[index], b[index])) return false;
      }
      return true;
    }
    return a == b;
  }
}

/// Mandatory basis guard captured when a plan is built.
///
/// Apply is only allowed while the current basis still matches the captured
/// one. Sealed so new universes (canvas, settings, ...) extend the type
/// instead of smuggling unguarded plans through.
/// - [MutationPlanBasis.settingsRevision] is reserved for the settings
///   adapter (master spec §5.4) and becomes constructible with it.
sealed class MutationPlanBasis {
  const MutationPlanBasis();

  /// Canvas universe: fingerprint of the affected node snapshots.
  const factory MutationPlanBasis.canvasFingerprint(String fingerprint) =
      CanvasFingerprintBasis;

  /// Settings universe: revision captured at read time.
  const factory MutationPlanBasis.settingsRevision(int revision) =
      SettingsRevisionBasis;
}

final class CanvasFingerprintBasis extends MutationPlanBasis {
  final String fingerprint;

  const CanvasFingerprintBasis(this.fingerprint);

  @override
  bool operator ==(Object other) =>
      other is CanvasFingerprintBasis && other.fingerprint == fingerprint;

  @override
  int get hashCode => fingerprint.hashCode;
}

final class SettingsRevisionBasis extends MutationPlanBasis {
  final int revision;

  const SettingsRevisionBasis(this.revision);

  @override
  bool operator ==(Object other) =>
      other is SettingsRevisionBasis && other.revision == revision;

  @override
  int get hashCode => revision.hashCode;
}

/// Named, expected rejection of a plan at build or apply time.
///
/// Rejections are values: callers render them (or rebuild the plan) instead
/// of catching exceptions. Truly unexpected errors are not represented here
/// and keep propagating (repository convention).
enum MutationPlanRejectionReason {
  /// Basis guard no longer matches the current state (canvas fingerprint
  /// changed, or settings revision conflicted). Rebuild the plan.
  staleBasis,

  /// A touched subject is read-only or locked, at build or apply time.
  gateBlocked,

  /// The derived diff is empty; there is nothing to apply.
  noChanges,

  /// Plan input cannot form an honest diff (e.g. the requested change
  /// replaces the subject with a different subject type).
  invalidPlanInput,

  /// The write itself failed (settings persistence). Reserved for the
  /// settings adapter; canvas applies are in-memory and synchronous.
  applyFailed,
}

extension MutationPlanRejectionReasonMessage on MutationPlanRejectionReason {
  /// User-facing copy, consistent with the AI preview rejection wording
  /// (`'Canvas changed since this preview. Retry the action.'`).
  String get userMessage => switch (this) {
    MutationPlanRejectionReason.staleBasis =>
      'Canvas changed since this preview. Retry the action.',
    MutationPlanRejectionReason.gateBlocked =>
      'Node is locked or read-only and cannot be changed.',
    MutationPlanRejectionReason.noChanges => 'No changes to apply.',
    MutationPlanRejectionReason.invalidPlanInput =>
      'This change cannot be reviewed as planned. Please retry.',
    MutationPlanRejectionReason.applyFailed =>
      'The change could not be written. Please retry.',
  };
}

/// Result of building a plan: exactly one of [MutationPlanReady] or
/// [MutationPlanRejected].
sealed class MutationPlanResult<T> {
  const MutationPlanResult();

  /// Non-null only for [MutationPlanReady].
  MutationPlan<T>? get planOrNull;

  /// Non-null only for [MutationPlanRejected].
  MutationPlanRejectionReason? get reasonOrNull;
}

final class MutationPlanReady<T> extends MutationPlanResult<T> {
  final MutationPlan<T> plan;

  const MutationPlanReady(this.plan);

  @override
  MutationPlan<T>? get planOrNull => plan;

  @override
  MutationPlanRejectionReason? get reasonOrNull => null;
}

final class MutationPlanRejected<T> extends MutationPlanResult<T> {
  final MutationPlanRejectionReason reason;

  /// Optional diagnostic detail for the caller/log; never rendered raw to
  /// users when it may contain subject data.
  final String? detail;

  const MutationPlanRejected(this.reason, {this.detail});

  @override
  MutationPlan<T>? get planOrNull => null;

  @override
  MutationPlanRejectionReason? get reasonOrNull => reason;
}

extension MutationPlanResultAccess<T> on MutationPlanResult<T> {
  /// The ready plan, or throws when this result is a rejection.
  ///
  /// Intended for call sites that already handled the rejection branch;
  /// misuse is a programming error, so it stays an exception by design.
  MutationPlan<T> get plan => switch (this) {
    MutationPlanReady<T> ready => ready.plan,
    MutationPlanRejected<T> rejected => throw StateError(
      'Mutation plan was rejected (${rejected.reason.name}).',
    ),
  };

  /// The rejection reason, or null when ready.
  MutationPlanRejectionReason? get reason => reasonOrNull;
}

/// Result of applying a plan: exactly one of [MutationApplyApplied] or
/// [MutationApplyRejected]. The applied variant carries the executed
/// payload so presenters can report what ran; for canvas plans that payload
/// is [CanvasStyleMutationCommand] (the adapter's single undo step).
sealed class MutationApplyResult<T, C> {
  const MutationApplyResult();

  /// The executed command/write payload, or null when rejected.
  C? get commandOrNull;

  /// The rejection reason, or null when applied.
  MutationPlanRejectionReason? get reasonOrNull;
}

final class MutationApplyApplied<T, C> extends MutationApplyResult<T, C> {
  final C command;

  const MutationApplyApplied(this.command);

  @override
  C? get commandOrNull => command;

  @override
  MutationPlanRejectionReason? get reasonOrNull => null;
}

final class MutationApplyRejected<T, C> extends MutationApplyResult<T, C> {
  final MutationPlanRejectionReason reason;

  const MutationApplyRejected(this.reason);

  @override
  C? get commandOrNull => null;

  @override
  MutationPlanRejectionReason? get reasonOrNull => reason;
}

extension MutationApplyResultAccess<T, C> on MutationApplyResult<T, C> {
  /// The executed payload, or null when rejected.
  C? get command => commandOrNull;

  /// The rejection reason, or null when applied.
  MutationPlanRejectionReason? get reason => reasonOrNull;
}

/// Typed before/after binding of one canvas node inside a plan.
///
/// Kept in the domain layer as plain data (no Flutter, no providers) so the
/// canvas adapter can turn bindings into [EditorCommand]s at apply time.
/// `node_payload.dart` types are domain payloads, safe to reference here.
@immutable
class MutationPlanNodeBinding {
  final String nodeId;

  /// Canonical JSON of the node envelope at plan time (identity/geometric
  /// components plus `payload.toPersistenceJson()`).
  final Map<String, dynamic> beforeNodeJson;

  /// Canonical JSON of the payload at plan time.
  final Map<String, dynamic> beforePayloadJson;

  /// Canonical JSON of the payload after the requested change.
  final Map<String, dynamic> afterPayloadJson;

  /// Per-node fingerprint captured at plan time — this node's slice of the
  /// plan basis guard.
  final String basisFingerprint;

  const MutationPlanNodeBinding({
    required this.nodeId,
    required this.beforeNodeJson,
    required this.beforePayloadJson,
    required this.afterPayloadJson,
    required this.basisFingerprint,
  });
}
