import 'dart:async';

import '../../mutation_review/domain/mutation_plan.dart';
import '../../settings/domain/settings_models.dart';
import '../data/project_file_store.dart';
import 'canonical_json.dart';
import 'project_file_models.dart';
import 'strict_project_file_parser.dart';

/// CLI exit-code table (spec §3.3, frozen). MCP maps the same codes to
/// structured fields.
const int successExitCode = 0;
const int generalFailureExitCode = 1;
const int invalidInputExitCode = 2;
const int conflictExitCode = 3;
const int notAuthorizedExitCode = 4;
const int pendingChangesExitCode = 5;

/// One plan binding: the full envelope snapshot before/after for one
/// file. The generic plan carries these so apply can re-derive diffs.
class ProjectFilePlanBinding {
  final String path;
  final SettingsEnvelope<ProjectFileValue> before;
  final SettingsEnvelope<ProjectFileValue> after;
  final String basisFingerprint;

  const ProjectFilePlanBinding({
    required this.path,
    required this.before,
    required this.after,
    required this.basisFingerprint,
  });
}

enum ProjectFileApplyStatus { applied, dryRun, conflict, rejected }

class ProjectFileApplyOutcome {
  final ProjectFileApplyStatus status;
  final int exitCode;
  final String message;

  const ProjectFileApplyOutcome({
    required this.status,
    required this.exitCode,
    required this.message,
  });
}

enum ProjectFileUndoStatus { restored, conflict, none, failure }

class ProjectFileUndoOutcome {
  final ProjectFileUndoStatus status;
  final int exitCode;
  final String message;

  const ProjectFileUndoOutcome({
    required this.status,
    required this.exitCode,
    required this.message,
  });
}

enum ProjectFileShowStatus { valid, invalid, failure }

class ProjectFileShowOutcome {
  final ProjectFileShowStatus status;
  final int exitCode;
  final SettingsEnvelope<ProjectFileValue>? envelope;
  final ProjectFileRejection? rejection;
  final ProjectFileStoreFailureKind? failureKind;
  final String message;

  const ProjectFileShowOutcome({
    required this.status,
    required this.exitCode,
    this.envelope,
    this.rejection,
    this.failureKind,
    required this.message,
  });
}

/// One core plan/diff/apply/undo service over [ProjectFileStore]
/// (spec §6.3). Pure Dart: no `dart:io`, no network. Dry-run is the
/// default; a write happens only with `confirmed: true` (CLI
/// `--apply`, MCP `confirmed: true`). The generic Phase 2
/// [MutationPlan] carries entries + the mandatory basis guard, and
/// apply re-checks revision + canonical fingerprint before writing —
/// a changed file is a named conflict (exit 3), never an overwrite.
///
/// Security hardening (Fase 3 audit items 17-21, 29): plan input is
/// strictly validated before planning; apply re-derives the reviewed
/// diff from the binding before/after snapshots and refuses any
/// mismatch before writing; undo strictly re-parses the journaled
/// before-image and verifies its stored fingerprint; every path is
/// confined to a tracked `.varian/<kind>.json`; and the mutating
/// sections of plan/apply/undo are serialized by an async lock so a
/// fingerprint check and its write cannot interleave on this instance.
final class ProjectFileService {
  final ProjectFileStore _store;
  final DateTime Function() _now;
  int _journalCounter;

  /// Store-local journal HMAC secret (wave-final E4, option (a)), or
  /// null when the store carries no secret. When set, `undo`
  /// verifies the record's `journalMac` under it and refuses any
  /// record without a valid tag — a self-consistent attacker record
  /// (canonical beforeJson + matching fingerprintBefore + stolen
  /// fingerprintAfter + newest journalId) can no longer authenticate
  /// itself from its own contents. The secret must live OUTSIDE the
  /// repo-cloned content (app-data dir, not git-tracked); it is never
  /// written into `.varian/` journal files.
  final String? journalSecret;

  /// True when this service fronts a PERSISTENT write surface (its
  /// store can restore journal bytes that outlive the process —
  /// every disk store, and any memory store the entrypoint opts in).
  /// A confirmed `apply`, and any `undo` that finds a journal to
  /// restore, then REQUIRE [journalSecret] and refuse by name
  /// (`journalSecretMissing`, exit 1) when it is absent (phase-3
  /// wiring gate). Ephemeral in-memory/test services leave this
  /// false: by construction they hold no disk journal they could
  /// restore, and undo still refuses every untagged record
  /// fail-closed via the MAC gate below.
  final bool requireJournalSecret;

  /// Tail of the async mutex serializing mutating sections (item 21).
  Future<void> _lockTail = Future<void>.value();

  /// Tracked file kinds the service will read or write (items 20/28).
  static const Set<String> _trackedKinds = {'project.json', 'roles.json'};

  ProjectFileService({
    required this._store,
    DateTime Function()? now,
    int journalCounterStart = 0,
    this.journalSecret,
    this.requireJournalSecret = false,
  }) : _now = now ?? DateTime.now,
       _journalCounter = journalCounterStart;

  /// True when this service's store is the disk store — the
  /// persistent surface whose journals outlive the process. Kept
  /// here (domain) via the store's own self-classification so the
  /// domain layer never imports the IO adapter.
  bool get _storeIsPersistent => _store.isPersistentStore;

  /// Phase-3 wiring gate for writes: a persistent surface
  /// (require-flag set, or a disk store by construction) must carry
  /// the journal secret before a confirmed apply writes anything.
  bool get _secretRequiredForWrite =>
      requireJournalSecret || _storeIsPersistent;

  /// Effective journal secret: the service's explicit secret when
  /// set, otherwise the secret the store itself carries. The disk
  /// store stamps/filters journals with its own secret, so pairing
  /// it with a secret-less service must still verify tags under the
  /// STORE's secret — an explicit service secret always wins when
  /// both are present (production wires the same value to both).
  String? get _effectiveJournalSecret => journalSecret ?? _store.journalSecret;

  /// Named refusal for a write attempted without the journal secret
  /// on a secret-required surface (CLI exit 1, MCP error result).
  ProjectFileApplyOutcome _secretMissingApplyOutcome() =>
      const ProjectFileApplyOutcome(
        status: ProjectFileApplyStatus.rejected,
        exitCode: generalFailureExitCode,
        message:
            'Journal authentication is not available '
            '(journalSecretMissing); refusing to write.',
      );

  ProjectFileUndoOutcome _secretMissingUndoOutcome() =>
      const ProjectFileUndoOutcome(
        status: ProjectFileUndoStatus.failure,
        exitCode: generalFailureExitCode,
        message:
            'Journal authentication is not available '
            '(journalSecretMissing); refusing to restore.',
      );

  /// Builds a plan for replacing the project value at [path].
  ///
  /// Returns a rejected `MutationPlanResult` when the stored file does
  /// not strict-parse (invalidPlanInput) or nothing would change
  /// (noChanges); the parser rejection itself is available via [show].
  Future<MutationPlanResult<ProjectFilePlanBinding>> planProject(
    String path,
    ProjectFileValue nextValue,
  ) => buildPlan(path, nextValue);

  Future<MutationPlanResult<ProjectFilePlanBinding>> buildPlan(
    String path,
    ProjectFileValue nextValue,
  ) => _serialized(() => _buildPlan(path, nextValue));

  Future<MutationPlanResult<ProjectFilePlanBinding>> _buildPlan(
    String path,
    ProjectFileValue nextValue,
  ) async {
    if (!isValidTrackedPath(path)) {
      return const MutationPlanRejected<ProjectFilePlanBinding>(
        MutationPlanRejectionReason.invalidPlanInput,
        detail: 'path is not a tracked .varian file',
      );
    }
    // Item 17: the write payload is validated *before* planning — a
    // value that cannot strict-parse (secret-motif key, control-char
    // name, unregistered settings key, non-finite number) must never
    // form a plan that a later apply could write.
    if (validateProjectValue(nextValue) != null) {
      return const MutationPlanRejected<ProjectFilePlanBinding>(
        MutationPlanRejectionReason.invalidPlanInput,
        detail: 'next value fails strict validation',
      );
    }
    final parsed = await _readParsed(path);
    if (parsed.envelope == null) {
      return const MutationPlanRejected<ProjectFilePlanBinding>(
        MutationPlanRejectionReason.invalidPlanInput,
        detail: 'stored file missing or invalid',
      );
    }
    final before = parsed.envelope!;
    // One timestamp per plan (item 18): the after-envelope's
    // updatedAt IS the plan's createdAt, so plan-integrity can bind
    // updatedAt to the reviewed plan instead of trusting the binding.
    final now = _now().toUtc();
    final after = before.copyWith(
      revision: before.revision + 1,
      updatedAt: now,
      value: nextValue,
    );

    final beforeJson = _envelopeJson(before);
    // Diff is derived from the `value` snapshots: revision/updatedAt are
    // bookkeeping the service owns, never user diff entries.
    final entries = MutationDiff.derive(
      before.value.toJson(),
      after.value.toJson(),
    );
    if (entries.isEmpty) {
      return const MutationPlanRejected<ProjectFilePlanBinding>(
        MutationPlanRejectionReason.noChanges,
      );
    }

    final binding = ProjectFilePlanBinding(
      path: path,
      before: before,
      after: after,
      basisFingerprint: canonicalFingerprint(beforeJson),
    );
    final plan = MutationPlan<ProjectFilePlanBinding>(
      id: 'project-file:$path',
      label: 'project.json',
      createdAt: now,
      entries: entries,
      subjectIds: [before.subjectId],
      basisGuard: MutationPlanBasis.settingsRevision(before.revision),
      bindings: [binding],
    );
    return MutationPlanReady<ProjectFilePlanBinding>(plan);
  }

  /// Validates a caller-supplied [ProjectFileValue] exactly as the
  /// strict parser would (item 17). Returns the named rejection —
  /// secret-motif keys and unknown settings keys (item 1) included —
  /// or null when the value is writable.
  ///
  /// The strict parser is the single authority: the probe envelope is
  /// serialized and re-parsed, so anything the file on disk would
  /// reject is refused here, before it can be planned or written.
  static ProjectFileRejection? validateProjectValue(ProjectFileValue value) =>
      StrictProjectFileValidation.validateValue(value);

  /// Applies [plan]. Without [confirmed] this is a pure dry-run: it
  /// reports pending changes (exit 5) and writes nothing. A null plan
  /// means "nothing to apply" (exit 0). Stale basis → conflict (3).
  ///
  /// Plan integrity (item 18): before any write, apply requires
  /// exactly one binding, re-derives the diff from the binding's
  /// before/after value snapshots and requires it to deep-equal
  /// [plan.entries], requires the after-revision to be exactly
  /// expected+1 with subject/scope/schema unchanged, and strict-parses
  /// the serialized after-envelope. Any mismatch is an
  /// `invalidPlanInput` rejection with no write (status rejected,
  /// exit [invalidInputExitCode]).
  Future<ProjectFileApplyOutcome> apply({
    required MutationPlan<ProjectFilePlanBinding>? plan,
    bool confirmed = false,
  }) => _serialized(() => _apply(plan, confirmed));

  Future<ProjectFileApplyOutcome> _apply(
    MutationPlan<ProjectFilePlanBinding>? plan,
    bool confirmed,
  ) async {
    if (plan == null || plan.isEmpty) {
      return const ProjectFileApplyOutcome(
        status: ProjectFileApplyStatus.dryRun,
        exitCode: successExitCode,
        message: 'No changes to apply.',
      );
    }
    if (plan.bindings.length != 1) {
      return const ProjectFileApplyOutcome(
        status: ProjectFileApplyStatus.rejected,
        exitCode: invalidInputExitCode,
        message: 'Plan must carry exactly one binding.',
      );
    }
    final binding = plan.bindings.single;
    if (!isValidTrackedPath(binding.path)) {
      return const ProjectFileApplyOutcome(
        status: ProjectFileApplyStatus.rejected,
        exitCode: invalidInputExitCode,
        message: 'Path is not a tracked .varian file.',
      );
    }
    final guard = plan.basisGuard;
    final expectedRevision = guard is SettingsRevisionBasis
        ? guard.revision
        : -1;

    // Item 18: plan-integrity re-verification before any write.
    final integrity = _verifyPlanIntegrity(plan, binding, expectedRevision);
    if (integrity != null) {
      return ProjectFileApplyOutcome(
        status: ProjectFileApplyStatus.rejected,
        exitCode: invalidInputExitCode,
        message: integrity,
      );
    }

    if (!confirmed) {
      return ProjectFileApplyOutcome(
        status: ProjectFileApplyStatus.dryRun,
        exitCode: pendingChangesExitCode,
        message:
            '${plan.entries.length} change(s) pending. Pass --apply '
            '(CLI) or confirmed:true (MCP) to write.',
      );
    }

    // Phase-3 wiring gate (fail-closed): a confirmed write on a
    // persistent surface REQUIRES the journal-authentication secret.
    // A caller that wired the service over a disk store without a
    // secret (secret unavailable at the entrypoint) is refused by
    // name BEFORE any journal or file write — never allowed to mint
    // an unauthenticated journal. Dry-runs above write nothing and
    // stay secret-free.
    if (_secretRequiredForWrite && _effectiveJournalSecret == null) {
      return _secretMissingApplyOutcome();
    }

    final current = await _readParsed(binding.path, raw: true);
    if (current.raw == null ||
        current.envelope == null ||
        current.envelope!.revision != expectedRevision ||
        current.envelope!.subjectId != binding.before.subjectId ||
        canonicalFingerprint(current.envelopeJson) !=
            binding.basisFingerprint) {
      return const ProjectFileApplyOutcome(
        status: ProjectFileApplyStatus.conflict,
        exitCode: conflictExitCode,
        message:
            'File changed since the plan was built. Re-run diff '
            'before applying.',
      );
    }

    final afterJson = _envelopeJson(binding.after);
    // Item 17: the serialized after-envelope must round-trip the
    // strict parser for this file kind before anything is written.
    if (!isValidSerializedEnvelope(
      binding.path,
      canonicalJsonEncode(afterJson),
    )) {
      return const ProjectFileApplyOutcome(
        status: ProjectFileApplyStatus.rejected,
        exitCode: invalidInputExitCode,
        message: 'Planned content fails strict validation.',
      );
    }
    final record = ProjectFileUndoRecord(
      journalId: _nextJournalId(),
      path: binding.path,
      beforeJson: canonicalJsonEncode(current.envelopeJson),
      revisionBefore: current.envelope!.revision,
      revisionAfter: binding.after.revision,
      fingerprintAfter: canonicalFingerprint(afterJson),
      fingerprintBefore: canonicalFingerprint(current.envelopeJson),
    );
    await _store.writeUndo(record);
    await _store.write(binding.path, canonicalJsonEncode(afterJson));
    return ProjectFileApplyOutcome(
      status: ProjectFileApplyStatus.applied,
      exitCode: successExitCode,
      message: 'Applied ${plan.entries.length} change(s) to ${binding.path}.',
    );
  }

  /// Item 18 integrity check. Returns a static refusal message, or
  /// null when the binding faithfully carries the reviewed plan.
  ///
  /// Wave-final A6/A20/B9: the after-value payload gate runs FIRST —
  /// before any `canonicalFingerprint`/`canonicalJsonEncode` touches
  /// forged bytes — and every remaining canonical step is wrapped so
  /// a forged binding carrying `Object()`/lone-surrogate leaves is a
  /// named `invalidPlanInput` rejection, never a thrown
  /// `ArgumentError`/`FormatException`/`JsonUnsupportedObjectError`
  /// escaping `apply`.
  String? _verifyPlanIntegrity(
    MutationPlan<ProjectFilePlanBinding> plan,
    ProjectFilePlanBinding binding,
    int expectedRevision,
  ) {
    if (expectedRevision < 0) {
      return 'Plan basis guard is not a settings revision.';
    }
    // Wave-final A6/A20/B9 (ordering): validate the after-value
    // BEFORE any fingerprint/encode of the binding. Previously the
    // fingerprint (line below) and the derivation compares ran on
    // forged bytes first, so a lone-surrogate/Object() after-value
    // threw out of canonicalJsonEncode instead of being rejected.
    // validateProjectValue is itself total (see
    // StrictProjectFileValidation) — it returns a named rejection
    // for every non-encodable leaf instead of throwing.
    if (validateProjectValue(binding.after.value) != null) {
      return 'Plan after-value fails strict validation.';
    }
    try {
      if (binding.before.revision != expectedRevision ||
          binding.basisFingerprint !=
              canonicalFingerprint(_envelopeJson(binding.before))) {
        return 'Plan binding basis does not match its guard.';
      }
      if (binding.after.revision != expectedRevision + 1) {
        return 'Plan after-revision must be expected revision + 1.';
      }
      if (binding.after.subjectId != binding.before.subjectId ||
          binding.after.scope != binding.before.scope ||
          binding.after.schemaVersion != binding.before.schemaVersion) {
        return 'Plan after-envelope changed identity fields.';
      }
      if (plan.subjectIds.length != 1 ||
          plan.subjectIds.single != binding.before.subjectId) {
        return 'Plan subject does not match its binding.';
      }
      final reDerived = MutationDiff.derive(
        binding.before.value.toJson(),
        binding.after.value.toJson(),
      );
      if (!_entriesEqual(reDerived, plan.entries)) {
        return 'Plan entries do not match the re-derived diff.';
      }
      // Item 18 (extensions/updatedAt binding): the reviewed plan is
      // built by copyWith(revision+1, updatedAt: plan.createdAt, value)
      // over the before-envelope — extensions are carried over
      // untouched. A forged binding that changes ONLY extensions or
      // ONLY updatedAt changed nothing the diff check above can see,
      // yet apply would write it. Re-derive the exact expected
      // after-envelope from before + reviewed value + plan.createdAt
      // and require deep equality of the WHOLE envelope JSON; the
      // explicit updatedAt-vs-createdAt check names the failure.
      if (binding.after.updatedAt != plan.createdAt) {
        return 'Plan after-envelope updatedAt does not match the review time.';
      }
      final expectedAfterJson = _envelopeJson(
        binding.before.copyWith(
          revision: expectedRevision + 1,
          updatedAt: plan.createdAt,
          value: binding.after.value,
        ),
      );
      final actualAfterJson = _envelopeJson(binding.after);
      if (canonicalJsonEncode(expectedAfterJson) !=
          canonicalJsonEncode(actualAfterJson)) {
        return 'Plan after-envelope does not match the reviewed derivation.';
      }
      return null;
    } on FormatException {
      return 'Plan binding fails canonical validation.';
    } on ArgumentError {
      return 'Plan binding fails canonical validation.';
    } on UnsupportedError {
      return 'Plan binding fails canonical validation.';
    } on Object {
      // JsonUnsupportedObjectError and any other Error from the
      // canonical path: a forged binding is a named rejection,
      // never an uncaught throw out of apply (wave-final A6/B9).
      return 'Plan binding fails canonical validation.';
    }
  }

  static bool _entriesEqual(
    List<MutationDiffEntry> a,
    List<MutationDiffEntry> b,
  ) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  /// Restores the latest journaled apply in one step, guarded by the
  /// post-apply fingerprint: a file changed again since the apply
  /// yields a named conflict instead of an overwrite (spec §3.3).
  ///
  /// Items 9/19/29: the journal is untrusted input. Before any write,
  /// undo validates the journal id format, requires the record path to
  /// be the tracked path being undone, strict-parses [beforeJson] for
  /// that file kind, requires its envelope revision to equal
  /// `revisionBefore`, requires the canonical encoding of the parsed
  /// before-image to match `beforeJson` verbatim, and requires the
  /// stored `fingerprintBefore` to be present and match it (empty is
  /// refused — item 19 fail-closed).
  ///
  /// Wave-final E4: self-consistency is NOT authentication. When the
  /// service/store carries a `journalSecret`, undo additionally
  /// requires the record's HMAC `journalMac` to verify under it —
  /// records without valid authentication are refused fail-closed
  /// (see the gate in `_undo` and `computeJournalMac`).
  Future<ProjectFileUndoOutcome> undo(String path) =>
      _serialized(() => _undo(path));

  Future<ProjectFileUndoOutcome> _undo(String path) async {
    if (!isValidTrackedPath(path)) {
      return const ProjectFileUndoOutcome(
        status: ProjectFileUndoStatus.failure,
        exitCode: invalidInputExitCode,
        message: 'Path is not a tracked .varian file.',
      );
    }
    final record = await _store.latestUndo(path);
    if (record == null) {
      // Phase-3 wiring gate: on a secret-required surface an empty
      // scan is only trustworthy when unauthenticated records were
      // actually filtered by a secret-bearing store. A secret-less
      // disk store's null could mean "the genuine journal was
      // filtered/forged away" — report the named refusal instead of
      // a silent success that implies nothing was there.
      if (_secretRequiredForWrite && _effectiveJournalSecret == null) {
        return _secretMissingUndoOutcome();
      }
      return const ProjectFileUndoOutcome(
        status: ProjectFileUndoStatus.none,
        exitCode: successExitCode,
        message: 'No undo journal entry for this file.',
      );
    }
    // Phase-3 wiring gate (fail-closed, evaluated before any content
    // check): restoring a PERSISTENT journal without the secret is
    // refused by name. Ephemeral surfaces (no flag, non-persistent
    // store) never restore disk journals by construction and fall
    // through to the verification gates below, which still refuse
    // every untagged/mismatched record.
    if (_secretRequiredForWrite && _effectiveJournalSecret == null) {
      return _secretMissingUndoOutcome();
    }
    if (!isValidJournalId(record.journalId) || record.path != path) {
      return const ProjectFileUndoOutcome(
        status: ProjectFileUndoStatus.failure,
        exitCode: generalFailureExitCode,
        message: 'Undo journal entry is not trusted.',
      );
    }
    // Item 29: strict-parse the before-image for the target file kind
    // and bind it to the record's revision + fingerprints. The parser
    // for `path` decides the kind, so a roles.json journal image can
    // never be restored over project.json (or vice versa).
    final beforeParsed = StrictProjectFileParser.parseForPath(
      path,
      record.beforeJson,
    );
    if (!beforeParsed.isValid) {
      return const ProjectFileUndoOutcome(
        status: ProjectFileUndoStatus.failure,
        exitCode: generalFailureExitCode,
        message: 'Undo journal content fails strict validation.',
      );
    }
    final beforeEnvelope = beforeParsed.envelope!;
    if (beforeEnvelope.revision != record.revisionBefore) {
      return const ProjectFileUndoOutcome(
        status: ProjectFileUndoStatus.failure,
        exitCode: generalFailureExitCode,
        message: 'Undo journal revision does not match its record.',
      );
    }
    final beforeJsonMap = _envelopeJsonLoose(beforeEnvelope);
    if (canonicalJsonEncode(beforeJsonMap) != record.beforeJson) {
      return const ProjectFileUndoOutcome(
        status: ProjectFileUndoStatus.failure,
        exitCode: generalFailureExitCode,
        message: 'Undo journal content is not in canonical form.',
      );
    }
    // Item 19 (fail-closed): fingerprintBefore is MANDATORY. An empty
    // or missing stored fingerprint previously skipped this gate
    // entirely, letting an attacker-planted self-consistent journal
    // (valid beforeJson of their choosing + fingerprintBefore='')
    // restore arbitrary content. Absent or mismatched now refuses.
    // Boundary: an attacker who can also write the target file can
    // forge further — outside this journal threat model; the gate
    // closes foreign-journal planting.
    if (record.fingerprintBefore.isEmpty ||
        record.fingerprintBefore != canonicalFingerprint(beforeJsonMap)) {
      return const ProjectFileUndoOutcome(
        status: ProjectFileUndoStatus.failure,
        exitCode: generalFailureExitCode,
        message: 'Undo journal fingerprint does not match its content.',
      );
    }
    // Wave-final E4 (option (a) — journal authentication): the checks
    // above prove only SELF-consistency, which an attacker who can
    // write the journal directory can always fabricate (canonical
    // beforeJson of their choosing + matching fingerprintBefore +
    // stolen fingerprintAfter + newest journalId). Authentication
    // therefore comes from keys held OUTSIDE the journal content:
    // when this service carries a `journalSecret`, the record's
    // HMAC tag MUST verify under it — a missing/empty/malformed tag
    // or a tag computed under a different secret is refused here,
    // before the target file is even read. Secret-bearing stores
    // additionally filter unverifiable records in `latestUndo`.
    // Residual threat model (stated honestly): an attacker who can
    // ALSO write the target file, or who can read/replace the secret
    // location, is outside this model — with target-file write they
    // need no journal at all.
    final secret = _effectiveJournalSecret;
    if (secret != null && !verifyJournalMac(record, secret)) {
      return const ProjectFileUndoOutcome(
        status: ProjectFileUndoStatus.failure,
        exitCode: generalFailureExitCode,
        message: 'Undo journal entry is not trusted.',
      );
    }
    final current = await _readParsed(path, raw: true);
    if (current.envelope == null ||
        current.envelope!.revision != record.revisionAfter ||
        canonicalFingerprint(current.envelopeJson) != record.fingerprintAfter) {
      return const ProjectFileUndoOutcome(
        status: ProjectFileUndoStatus.conflict,
        exitCode: conflictExitCode,
        message:
            'File changed after the last apply. Undo refused; '
            'use git to review.',
      );
    }
    await _store.write(path, record.beforeJson);
    await _store.deleteUndo(record.journalId);
    return ProjectFileUndoOutcome(
      status: ProjectFileUndoStatus.restored,
      exitCode: successExitCode,
      message: 'Restored ${record.journalId}.',
    );
  }

  /// Parses and reports the stored file without building a write plan
  /// (CLI `validate`/`show`, spec §6.3).
  Future<ProjectFileShowOutcome> show(String path) async {
    if (!isValidTrackedPath(path)) {
      return const ProjectFileShowOutcome(
        status: ProjectFileShowStatus.invalid,
        exitCode: invalidInputExitCode,
        message: 'Path is not a tracked .varian file.',
      );
    }
    final read = await _readParsed(path, raw: true);
    if (read.raw == null) {
      return ProjectFileShowOutcome(
        status: ProjectFileShowStatus.failure,
        exitCode: generalFailureExitCode,
        failureKind: ProjectFileStoreFailureKind.notFound,
        message: 'No project file at $path.',
      );
    }
    if (read.envelope == null) {
      return ProjectFileShowOutcome(
        status: ProjectFileShowStatus.invalid,
        exitCode: invalidInputExitCode,
        rejection: read.rejection,
        message: 'Rejected: ${read.rejection?.kind.name}.',
      );
    }
    return ProjectFileShowOutcome(
      status: ProjectFileShowStatus.valid,
      exitCode: successExitCode,
      envelope: read.envelope,
      message: 'Valid project file (revision ${read.envelope!.revision}).',
    );
  }

  String _nextJournalId() {
    _journalCounter += 1;
    final stamp = _now().toUtc().millisecondsSinceEpoch.toString();
    final ordinal = _journalCounter.toString().padLeft(4, '0');
    return 'journal-$stamp-$ordinal';
  }

  Map<String, dynamic> _envelopeJson(
    SettingsEnvelope<ProjectFileValue> envelope,
  ) => envelope.toJson((value) => value.toJson());

  Map<String, dynamic> _envelopeJsonLoose(SettingsEnvelope<dynamic> envelope) =>
      envelope.toJson((value) {
        if (value is ProjectFileValue) return value.toJson();
        if (value is RolesFileValue) return value.toJson();
        return value;
      });

  /// True when [source] strict-parses with the parser for the file
  /// kind [path] names (item 17 round-trip gate).
  static bool isValidSerializedEnvelope(String path, String source) =>
      StrictProjectFileParser.parseForPath(path, source).isValid;

  Future<_ReadParsed> _readParsed(String path, {bool raw = false}) async {
    final source = await _store.read(path);
    if (source == null) return const _ReadParsed(raw: null);
    // The service's public surface is project.json-typed; the roles
    // kind is only ever *validated* by path (undo/apply gates), never
    // planned here — so this read always uses the project parser.
    final parsed = StrictProjectFileParser.parseProject(source);
    if (!parsed.isValid) {
      return _ReadParsed(raw: source, rejection: parsed.rejection);
    }
    final envelope = parsed.envelope!;
    // Canonical envelope JSON of the *parsed* value: the fingerprint
    // basis is over parsed values, never raw bytes (spec §3.2).
    final envelopeJson = _envelopeJson(envelope);
    return _ReadParsed(
      raw: source,
      envelope: envelope,
      envelopeJson: envelopeJson,
    );
  }

  /// Runs [operation] holding the service mutation lock (item 21), so
  /// a plan→apply or apply→undo sequence on this instance cannot
  /// interleave its fingerprint check with another mutation's write.
  /// Cross-process exclusion is the store's atomic write (temp+rename
  /// with fingerprint re-verification under the IO lock).
  Future<T> _serialized<T>(Future<T> Function() operation) {
    final previous = _lockTail;
    final completer = Completer<T>();
    _lockTail = previous.then((_) async {
      try {
        final result = await operation();
        if (!completer.isCompleted) completer.complete(result);
      } catch (error, stackTrace) {
        if (!completer.isCompleted) {
          completer.completeError(error, stackTrace);
        }
      }
    });
    return completer.future;
  }

  /// Item 20: a path the service will touch must be a tracked
  /// `.varian/<kind>.json` directly under the project root — relative,
  /// forward-slash, no `..`, no absolute/rooted/drive/UNC/backslash
  /// tricks, no nested directories.
  static bool isValidTrackedPath(String path) {
    if (path.contains('\\') || path.contains(':')) return false;
    if (path.startsWith('/')) return false;
    final segments = path.split('/');
    if (segments.length != 2) return false;
    if (segments[0] != '.varian') return false;
    if (!_trackedKinds.contains(segments[1])) return false;
    if (segments.any((s) => s.isEmpty || s == '.' || s == '..')) return false;
    return true;
  }

  /// Item 8/30: journal ids generated by this service
  /// (`journal-<msEpoch>-<ordinal>`); any other shape is untrusted.
  static bool isValidJournalId(String journalId) =>
      RegExp(r'^journal-[A-Za-z0-9][A-Za-z0-9_-]*$').hasMatch(journalId);
}

class _ReadParsed {
  final String? raw;
  final SettingsEnvelope<ProjectFileValue>? envelope;
  final Map<String, dynamic> envelopeJson;
  final ProjectFileRejection? rejection;

  const _ReadParsed({
    required this.raw,
    this.envelope,
    this.envelopeJson = const {},
    this.rejection,
  });
}
