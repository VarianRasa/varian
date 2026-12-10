import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../domain/models/node_payload.dart';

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
/// mean the key was absent on that side. [nodeId] attributes the entry to
/// one canvas subject (`null` for non-canvas universes) so a multi-node
/// plan's diff can be re-derived and compared per binding at apply time.
@immutable
class MutationDiffEntry {
  final String? nodeId;
  final String path;
  final Object? before;
  final Object? after;

  const MutationDiffEntry({
    this.nodeId,
    required this.path,
    required this.before,
    required this.after,
  });

  MutationDiffEntry copyWith({
    Object? nodeId = _unset,
    String? path,
    Object? before = _unset,
    Object? after = _unset,
  }) {
    return MutationDiffEntry(
      nodeId: nodeId == _unset ? this.nodeId : nodeId as String?,
      path: path ?? this.path,
      before: before == _unset ? this.before : before,
      after: after == _unset ? this.after : after,
    );
  }

  static const Object _unset = Object();

  @override
  bool operator ==(Object other) =>
      other is MutationDiffEntry &&
      other.nodeId == nodeId &&
      other.path == path &&
      _deepEquals(other.before, before) &&
      _deepEquals(other.after, after);

  @override
  int get hashCode =>
      Object.hash(nodeId, path, _deepHash(before), _deepHash(after));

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

  static int _deepHash(Object? value) {
    if (value is Map) {
      return Object.hashAllUnordered([
        for (final entry in value.entries)
          Object.hash(entry.key.toString(), _deepHash(entry.value)),
      ]);
    }
    if (value is List) {
      return Object.hashAll([for (final item in value) _deepHash(item)]);
    }
    return value.hashCode;
  }

  @override
  String toString() => 'MutationDiffEntry($nodeId:$path: $before -> $after)';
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
    Map<String, dynamic> after, {
    String? nodeId,
  }) {
    final entries = <MutationDiffEntry>[];
    _collect('', before, after, nodeId, entries);
    return List<MutationDiffEntry>.unmodifiable(entries);
  }

  static void _collect(
    String prefix,
    Object? before,
    Object? after,
    String? nodeId,
    List<MutationDiffEntry> entries,
  ) {
    if (before is Map && after is Map) {
      final keys = <String>{
        ...before.keys.map((key) => key.toString()),
        ...after.keys.map((key) => key.toString()),
      }.toList()..sort();
      for (final key in keys) {
        final path = prefix.isEmpty ? key : '$prefix.$key';
        _collect(path, before[key], after[key], nodeId, entries);
      }
      return;
    }
    if (!_deepEquals(before, after)) {
      entries.add(
        MutationDiffEntry(
          nodeId: nodeId,
          path: prefix,
          before: _copyValue(before),
          after: _copyValue(after),
        ),
      );
    }
  }

  /// Deep-copies a leaf JSON value so later mutation of the source
  /// snapshots cannot rewrite a derived diff (security finding #5).
  static Object? _copyValue(Object? value) {
    if (value is Map) {
      return Map<String, dynamic>.unmodifiable({
        for (final entry in value.entries)
          entry.key.toString(): _copyValue(entry.value),
      });
    }
    if (value is List) {
      return List<dynamic>.unmodifiable([
        for (final item in value) _copyValue(item),
      ]);
    }
    return value;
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

/// Rejection of applying a plan. Carries an optional diagnostic [detail]
/// for the caller/log; never rendered raw to users when it may contain
/// subject data. The settings adapter uses it to surface the underlying
/// write failure alongside the named `applyFailed` reason.
final class MutationApplyRejected<T, C> extends MutationApplyResult<T, C> {
  final MutationPlanRejectionReason reason;

  final String? detail;

  const MutationApplyRejected(this.reason, {this.detail});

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
///
/// The JSON snapshots are deep-copied and deep-frozen at construction so a
/// caller mutating the maps it passed in cannot rewrite a reviewed plan
/// (security finding #5). A snapshot that cannot survive a JSON round-trip
/// (cyclic maps, `Object()` leaves, non-string keys) is kept verbatim but
/// flagged [isMalformed]; the applier rejects such plans as
/// `invalidPlanInput` instead of crashing (finding #4).
///
/// [afterPayload] is the typed `clone()` result captured by the planner —
/// the value apply actually writes. It is never rebuilt from persistence
/// JSON, so runtime-only fields it carries (e.g. `ImagePayload.localPath`)
/// survive apply (finding #2). The applier cross-checks that its
/// persistence projection equals [afterPayloadJson].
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
  /// plan basis guard. See `MutationPlanFingerprints.canvasNode` for the
  /// exact (live) representation it hashes.
  final String basisFingerprint;

  /// Typed payload after the requested change, cloned by the planner from
  /// the live payload. Apply writes this (via `copyWith`) directly.
  final NodePayload afterPayload;

  /// True when any JSON snapshot in this binding failed the encode/decode
  /// round-trip used for deep-copying. Malformed bindings are rejected at
  /// apply time with `invalidPlanInput`; they never execute.
  final bool isMalformed;

  MutationPlanNodeBinding({
    required this.nodeId,
    required Map<String, dynamic> beforeNodeJson,
    required Map<String, dynamic> beforePayloadJson,
    required Map<String, dynamic> afterPayloadJson,
    required this.basisFingerprint,
    required this.afterPayload,
  }) : beforeNodeJson = _freeze(beforeNodeJson).snapshot,
       beforePayloadJson = _freeze(beforePayloadJson).snapshot,
       afterPayloadJson = _freeze(afterPayloadJson).snapshot,
       isMalformed =
           !_freeze(beforeNodeJson).roundTripOk ||
           !_freeze(beforePayloadJson).roundTripOk ||
           !_freeze(afterPayloadJson).roundTripOk;

  /// Deep-copies [source] through JSON and deep-freezes the result.
  ///
  /// Returns the frozen copy plus whether the round-trip succeeded. On
  /// failure the source is deep-frozen structurally (non-cyclic inputs) so
  /// the binding still holds an immutable snapshot, and `roundTripOk` is
  /// `false` so the binding is flagged malformed for the applier.
  static ({Map<String, dynamic> snapshot, bool roundTripOk}) _freeze(
    Map<String, dynamic> source,
  ) {
    try {
      final decoded = jsonDecode(jsonEncode(source)) as Map<String, dynamic>;
      return (
        snapshot: _deepFreeze(decoded) as Map<String, dynamic>,
        roundTripOk: true,
      );
    } on Object {
      return (
        snapshot: _deepFreezeLenient(source, <int>{}),
        roundTripOk: false,
      );
    }
  }

  static Object? _deepFreeze(Object? value) {
    if (value is Map) {
      return Map<String, dynamic>.unmodifiable({
        for (final entry in value.entries)
          entry.key.toString(): _deepFreeze(entry.value),
      });
    }
    if (value is List) {
      return List<dynamic>.unmodifiable([
        for (final item in value) _deepFreeze(item),
      ]);
    }
    return value;
  }

  /// Structural deep-freeze for values JSON cannot encode. Cycles are cut
  /// with a `null` placeholder (identity-tracked); the binding is already
  /// flagged malformed, so apply rejects it before these values matter.
  static Map<String, dynamic> _deepFreezeLenient(
    Map<String, dynamic> source,
    Set<int> seen,
  ) {
    return Map<String, dynamic>.unmodifiable({
      for (final entry in source.entries)
        entry.key: _freezeValue(entry.value, seen),
    });
  }

  static Object? _freezeValue(Object? value, Set<int> seen) {
    if (value is Map) {
      if (!seen.add(identityHashCode(value))) return null;
      final frozen = Map<String, dynamic>.unmodifiable({
        for (final entry in value.entries)
          entry.key.toString(): _freezeValue(entry.value, seen),
      });
      seen.remove(identityHashCode(value));
      return frozen;
    }
    if (value is List) {
      if (!seen.add(identityHashCode(value))) return null;
      final frozen = List<dynamic>.unmodifiable([
        for (final item in value) _freezeValue(item, seen),
      ]);
      seen.remove(identityHashCode(value));
      return frozen;
    }
    return value;
  }
}
