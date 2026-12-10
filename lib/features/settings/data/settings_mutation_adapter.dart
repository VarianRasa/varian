import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../../mutation_review/domain/mutation_plan.dart';
import '../domain/settings_models.dart';
import 'settings_repository.dart';

/// Redaction contract for settings diff entries.
///
/// The settings repository accepts no secret material ([SettingsRepository]
/// documents that integrations keep credentials in secure/session stores),
/// but nothing in the repository stops a value JSON from *containing* a
/// field whose value must never be rendered. The planner therefore
/// substitutes [placeholder] for both sides of any entry whose path is
/// sensitive — before the entry reaches a review surface. This class owns
/// the placeholder text and the path-matching rule so presenters and tests
/// agree on exactly what "redacted" looks like.
abstract final class SettingsMutationRedaction {
  /// Replacement shown in place of a sensitive before/after value. Never
  /// `null` (in [MutationDiffEntry] that means "key absent") and never the
  /// raw value.
  static const String placeholder = '[redacted]';

  /// Path segments (lower-cased, dot-separated) that always redact. A path
  /// is sensitive when any of its segments contains one of these tokens, so
  /// `apiToken`, `auth.password`, and `credentials.secretKey` all redact
  /// without the caller enumerating every JSON key.
  static const List<String> sensitiveTokens = [
    'secret',
    'password',
    'passwd',
    'token',
    'credential',
    'apikey',
    'api_key',
    'privatekey',
    'private_key',
    'accesskey',
    'sessionkey',
    'authkey',
    'bearer',
  ];

  /// Whether a dot-joined JSON [path] must be redacted per [sensitiveTokens].
  static bool isSensitivePath(String path) {
    final lowered = path.toLowerCase();
    return sensitiveTokens.any(lowered.contains);
  }

  /// A path is redacted when the caller listed it explicitly in
  /// `redactedPaths` or when [isSensitivePath] matches it.
  static bool shouldRedact(String path, Set<String> explicitPaths) =>
      explicitPaths.contains(path) || isSensitivePath(path);
}

/// Typed before/after binding of one settings subject inside a plan.
///
/// Carries the typed values because apply writes [afterValue] (the exact
/// value the caller reviewed) while the plan's diff entries only *display*
/// the change — possibly redacted. Deriving the write payload back from
/// redacted display JSON would corrupt redacted fields, so the two never
/// meet: entries are for review, this binding is for the write.
///
/// [beforeRevision] is the envelope revision captured at plan time and must
/// equal the plan's [SettingsRevisionBasis] revision; the applier rejects
/// plans where the two disagree without writing.
///
/// [redactedPaths] records the caller-supplied explicit redaction paths the
/// planner applied, so apply can re-derive the exact reviewed entries
/// (token-sensitive paths always redact; explicit paths redact too).
@immutable
class SettingsMutationBinding<T> {
  final SettingsScope scope;
  final String subjectId;
  final String setting;
  final T beforeValue;
  final T afterValue;
  final int beforeRevision;
  final Set<String> redactedPaths;

  const SettingsMutationBinding({
    required this.scope,
    required this.subjectId,
    required this.setting,
    required this.beforeValue,
    required this.afterValue,
    required this.beforeRevision,
    this.redactedPaths = const {},
  });

  /// Repository storage key of this binding, used as the plan subject id.
  String keyFor(SettingsRepository repository) =>
      repository.key(scope: scope, subjectId: subjectId, setting: setting);
}

/// Builds settings plans, and applies them, per master spec §5.4.
///
/// Plan building reads the current envelope, captures its revision as the
/// [MutationPlanBasis.settingsRevision] guard, and derives the per-field
/// diff from the before/after value JSON (`codec.encode`). Entries on
/// sensitive paths ([SettingsMutationRedaction]) are substituted with a
/// placeholder so raw secret material never reaches a review surface;
/// the typed binding still carries the real values for the write.
///
/// Apply goes through [SettingsRepository.write] with `expectedRevision`
/// always filled from the plan basis — the repository's serial write queue
/// re-reads and guards inside the queue, so the guard is authoritative and
/// [SettingsConflictException] becomes the named `staleBasis` rejection.
/// Nothing here mutates consumer state optimistically: a rejected apply
/// has written nothing.
abstract final class SettingsMutationPlanner {
  static Future<MutationPlanResult<SettingsMutationBinding<T>>> buildPlan<T>({
    required SettingsRepository repository,
    required SettingsScope scope,
    required String subjectId,
    required T fallback,
    required SettingsCodec<T> codec,
    required T Function(T current) after,
    String setting = 'default',
    String label = 'Settings change',
    Set<String> redactedPaths = const {},
    String? planId,
    DateTime? createdAt,
  }) async {
    final SettingsEnvelope<T> current;
    try {
      current = await repository.read<T>(
        scope: scope,
        subjectId: subjectId,
        fallback: fallback,
        codec: codec,
        setting: setting,
      );
    } on ArgumentError {
      return MutationPlanRejected<SettingsMutationBinding<T>>(
        MutationPlanRejectionReason.invalidPlanInput,
        detail: 'Subject id must not be empty.',
      );
    }

    final afterValue = after(current.value);
    final beforeJson = _asJsonMap(codec.encode(current.value));
    final afterJson = _asJsonMap(codec.encode(afterValue));
    if (beforeJson == null ||
        afterJson == null ||
        !_isEncodableFiniteJson(beforeJson) ||
        !_isEncodableFiniteJson(afterJson)) {
      return MutationPlanRejected<SettingsMutationBinding<T>>(
        MutationPlanRejectionReason.invalidPlanInput,
        detail:
            'Settings value cannot form a reviewable JSON diff '
            '(non-object, unencodable, or non-finite).',
      );
    }

    final rawEntries = MutationDiff.derive(beforeJson, afterJson);
    if (rawEntries.isEmpty) {
      return MutationPlanRejected<SettingsMutationBinding<T>>(
        MutationPlanRejectionReason.noChanges,
      );
    }
    final entries = [
      for (final entry in rawEntries)
        SettingsMutationRedaction.shouldRedact(entry.path, redactedPaths)
            ? entry.copyWith(
                before: SettingsMutationRedaction.placeholder,
                after: SettingsMutationRedaction.placeholder,
              )
            : entry,
    ];

    final binding = SettingsMutationBinding<T>(
      scope: scope,
      subjectId: subjectId.trim(),
      setting: setting,
      beforeValue: current.value,
      afterValue: afterValue,
      beforeRevision: current.revision,
      redactedPaths: Set<String>.unmodifiable(redactedPaths),
    );
    return MutationPlanReady<SettingsMutationBinding<T>>(
      MutationPlan<SettingsMutationBinding<T>>(
        id: planId ?? const Uuid().v4(),
        label: label,
        createdAt: createdAt ?? DateTime.now(),
        entries: entries,
        subjectIds: [binding.keyFor(repository)],
        basisGuard: MutationPlanBasis.settingsRevision(current.revision),
        bindings: [binding],
      ),
    );
  }

  /// Normalizes an encoded settings value to a JSON object snapshot.
  ///
  /// A value codec may legally encode to a scalar or a list; such payloads
  /// cannot form per-field paths with [MutationDiff.derive], which needs
  /// object snapshots, so they reject as `invalidPlanInput` rather than
  /// being wrapped and silently mis-diffed.
  static Map<String, dynamic>? _asJsonMap(Object? encoded) {
    if (encoded is Map<String, dynamic>) return encoded;
    if (encoded is Map) {
      return {
        for (final entry in encoded.entries) entry.key.toString(): entry.value,
      };
    }
    return null;
  }

  /// True when [value] survives `jsonEncode` and holds no non-finite
  /// doubles (NaN/infinity cannot be persisted by the repository either).
  static bool _isEncodableFiniteJson(Object? value) {
    try {
      jsonEncode(value);
    } on Object {
      return false;
    }
    return _isFiniteJson(value);
  }

  static bool _isFiniteJson(Object? value) {
    return switch (value) {
      double number => number.isFinite,
      Map map => map.values.every(_isFiniteJson),
      List list => list.every(_isFiniteJson),
      _ => true,
    };
  }
}

/// Applies settings plans built by [SettingsMutationPlanner].
///
/// Construction injects only the repository seam. [apply] verifies the plan
/// is internally consistent (settings-revision basis, single binding, basis
/// revision equals the binding's captured revision, `subjectIds` equals the
/// binding's storage key, and `entries` equals the redacted diff re-derived
/// from the binding's before/after values) before writing anything;
/// malformed plans reject as `invalidPlanInput` without a write. A valid
/// plan writes via [SettingsRepository.write] with `expectedRevision` taken
/// from the basis: a conflict is the named `staleBasis` rejection, any other
/// persistence failure is `applyFailed` carrying the diagnostic detail.
@immutable
class SettingsMutationApplier {
  final SettingsRepository repository;

  const SettingsMutationApplier({required this.repository});

  Future<MutationApplyResult<SettingsMutationBinding<T>, SettingsEnvelope<T>>>
  apply<T>(
    MutationPlan<SettingsMutationBinding<T>> plan, {
    required SettingsCodec<T> codec,
  }) async {
    final basis = plan.basisGuard;
    if (basis is! SettingsRevisionBasis) {
      return _rejected<T>(
        MutationPlanRejectionReason.invalidPlanInput,
        detail: 'basis guard is not a settings revision',
      );
    }
    if (plan.bindings.length != 1) {
      return _rejected<T>(
        MutationPlanRejectionReason.invalidPlanInput,
        detail: 'settings plan must carry exactly one binding',
      );
    }
    final binding = plan.bindings.single;
    if (binding.beforeRevision != basis.revision) {
      return _rejected<T>(
        MutationPlanRejectionReason.invalidPlanInput,
        detail: 'basis revision does not match binding revision',
      );
    }
    if (!_listEquals(plan.subjectIds, [binding.keyFor(repository)])) {
      return _rejected<T>(
        MutationPlanRejectionReason.invalidPlanInput,
        detail: 'subjectIds do not match the binding key',
      );
    }
    final expectedEntries = _expectedEntries(binding, codec);
    if (expectedEntries == null ||
        !_listEquals(plan.entries, expectedEntries)) {
      return _rejected<T>(
        MutationPlanRejectionReason.invalidPlanInput,
        detail: 'plan entries do not match the re-derived diff',
      );
    }

    try {
      final written = await repository.write<T>(
        envelope: SettingsEnvelope<T>(
          schemaVersion: SettingsRepository.schemaVersion,
          scope: binding.scope,
          subjectId: binding.subjectId,
          revision: basis.revision,
          updatedAt: DateTime.now().toUtc(),
          value: binding.afterValue,
        ),
        codec: codec,
        expectedRevision: basis.revision,
        setting: binding.setting,
      );
      return MutationApplyApplied<
        SettingsMutationBinding<T>,
        SettingsEnvelope<T>
      >(written);
    } on SettingsConflictException {
      return _rejected<T>(MutationPlanRejectionReason.staleBasis);
    } on Object catch (error) {
      return _rejected<T>(
        MutationPlanRejectionReason.applyFailed,
        detail: '$error',
      );
    }
  }

  /// Best-effort undo of an applied plan: writes the binding's
  /// [SettingsMutationBinding.beforeValue] back with
  /// `expectedRevision` set to the applied envelope's revision.
  ///
  /// This is **not** atomic with any canvas undo and is not a single
  /// HistoryNotifier step: settings live in the persisted repository, so
  /// undo is a fresh guarded write that restores the reviewed before-value
  /// when nothing else touched the subject in the meantime. If the subject
  /// moved on, the guard rejects it as `staleBasis` and nothing changes;
  /// other persistence failures reject as `applyFailed`.
  Future<MutationApplyResult<SettingsMutationBinding<T>, SettingsEnvelope<T>>>
  undo<T>({
    required MutationPlan<SettingsMutationBinding<T>> plan,
    required SettingsCodec<T> codec,
    required SettingsEnvelope<T> appliedEnvelope,
  }) async {
    final basis = plan.basisGuard;
    if (basis is! SettingsRevisionBasis || plan.bindings.length != 1) {
      return _rejected<T>(
        MutationPlanRejectionReason.invalidPlanInput,
        detail: 'plan is not a single-binding settings plan',
      );
    }
    final binding = plan.bindings.single;
    if (binding.beforeRevision != basis.revision ||
        !_listEquals(plan.subjectIds, [binding.keyFor(repository)])) {
      return _rejected<T>(
        MutationPlanRejectionReason.invalidPlanInput,
        detail: 'plan binding does not match its basis guard',
      );
    }
    if (appliedEnvelope.scope != binding.scope ||
        appliedEnvelope.subjectId.trim() != binding.subjectId ||
        appliedEnvelope.revision <= basis.revision) {
      return _rejected<T>(
        MutationPlanRejectionReason.invalidPlanInput,
        detail: 'applied envelope does not belong to this plan',
      );
    }

    try {
      final written = await repository.write<T>(
        envelope: SettingsEnvelope<T>(
          schemaVersion: SettingsRepository.schemaVersion,
          scope: binding.scope,
          subjectId: binding.subjectId,
          revision: appliedEnvelope.revision,
          updatedAt: DateTime.now().toUtc(),
          value: binding.beforeValue,
        ),
        codec: codec,
        expectedRevision: appliedEnvelope.revision,
        setting: binding.setting,
      );
      return MutationApplyApplied<
        SettingsMutationBinding<T>,
        SettingsEnvelope<T>
      >(written);
    } on SettingsConflictException {
      return _rejected<T>(MutationPlanRejectionReason.staleBasis);
    } on Object catch (error) {
      return _rejected<T>(
        MutationPlanRejectionReason.applyFailed,
        detail: '$error',
      );
    }
  }

  /// The redacted diff a faithful planner would have produced for
  /// [binding], or null when its values cannot form one. Re-deriving at
  /// apply time proves the reviewed entries still describe the write.
  List<MutationDiffEntry>? _expectedEntries<T>(
    SettingsMutationBinding<T> binding,
    SettingsCodec<T> codec,
  ) {
    try {
      final beforeJson = SettingsMutationPlanner._asJsonMap(
        codec.encode(binding.beforeValue),
      );
      final afterJson = SettingsMutationPlanner._asJsonMap(
        codec.encode(binding.afterValue),
      );
      if (beforeJson == null ||
          afterJson == null ||
          !SettingsMutationPlanner._isEncodableFiniteJson(beforeJson) ||
          !SettingsMutationPlanner._isEncodableFiniteJson(afterJson)) {
        return null;
      }
      final derived = MutationDiff.derive(beforeJson, afterJson);
      // Re-derive with the planner's exact rule: token-sensitive paths and
      // the binding's recorded explicit paths redact. A tampered binding
      // that *adds* a path to widen redaction can only hide a reviewed
      // change from display — the typed write payload is unchanged — and
      // a binding that drops a path re-derives with the raw value, which
      // cannot match placeholder entries, so both directions fail closed
      // against entries that were reviewed with more redaction than this.
      final redacted = [
        for (final entry in derived)
          SettingsMutationRedaction.shouldRedact(
                entry.path,
                binding.redactedPaths,
              )
              ? entry.copyWith(
                  before: SettingsMutationRedaction.placeholder,
                  after: SettingsMutationRedaction.placeholder,
                )
              : entry,
      ];
      return redacted;
    } on Object {
      return null;
    }
  }

  MutationApplyResult<SettingsMutationBinding<T>, SettingsEnvelope<T>>
  _rejected<T>(MutationPlanRejectionReason reason, {String? detail}) {
    return MutationApplyRejected<
      SettingsMutationBinding<T>,
      SettingsEnvelope<T>
    >(reason, detail: detail);
  }

  static bool _listEquals<T>(List<T> a, List<T> b) {
    if (a.length != b.length) return false;
    for (var index = 0; index < a.length; index++) {
      if (a[index] != b[index]) return false;
    }
    return true;
  }
}
