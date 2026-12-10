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
final class ProjectFileService {
  final ProjectFileStore _store;
  final DateTime Function() _now;
  int _journalCounter;

  ProjectFileService({
    required this._store,
    DateTime Function()? now,
    int journalCounterStart = 0,
  }) : _now = now ?? DateTime.now,
       _journalCounter = journalCounterStart;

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
  ) async {
    final parsed = await _readParsed(path);
    if (parsed.envelope == null) {
      return MutationPlanRejected<ProjectFilePlanBinding>(
        MutationPlanRejectionReason.invalidPlanInput,
        detail: 'stored file missing or invalid',
      );
    }
    final before = parsed.envelope!;
    final after = before.copyWith(
      revision: before.revision + 1,
      updatedAt: _now().toUtc(),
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
      return MutationPlanRejected<ProjectFilePlanBinding>(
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
      createdAt: _now().toUtc(),
      entries: entries,
      subjectIds: [before.subjectId],
      basisGuard: MutationPlanBasis.settingsRevision(before.revision),
      bindings: [binding],
    );
    return MutationPlanReady<ProjectFilePlanBinding>(plan);
  }

  /// Applies [plan]. Without [confirmed] this is a pure dry-run: it
  /// reports pending changes (exit 5) and writes nothing. A null plan
  /// means "nothing to apply" (exit 0). Stale basis → conflict (3).
  Future<ProjectFileApplyOutcome> apply({
    required MutationPlan<ProjectFilePlanBinding>? plan,
    bool confirmed = false,
  }) async {
    if (plan == null || plan.isEmpty) {
      return const ProjectFileApplyOutcome(
        status: ProjectFileApplyStatus.dryRun,
        exitCode: successExitCode,
        message: 'No changes to apply.',
      );
    }
    final binding = plan.bindings.single;

    if (!confirmed) {
      return ProjectFileApplyOutcome(
        status: ProjectFileApplyStatus.dryRun,
        exitCode: pendingChangesExitCode,
        message:
            '${plan.entries.length} change(s) pending. Pass --apply '
            '(CLI) or confirmed:true (MCP) to write.',
      );
    }

    final current = await _readParsed(binding.path, raw: true);
    final guard = plan.basisGuard;
    final expectedRevision = guard is SettingsRevisionBasis
        ? guard.revision
        : -1;
    if (current.raw == null ||
        current.envelope == null ||
        current.envelope!.revision != expectedRevision ||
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
    final record = ProjectFileUndoRecord(
      journalId: _nextJournalId(),
      path: binding.path,
      beforeJson: canonicalJsonEncode(current.envelopeJson),
      revisionBefore: current.envelope!.revision,
      revisionAfter: binding.after.revision,
      fingerprintAfter: canonicalFingerprint(afterJson),
    );
    await _store.writeUndo(record);
    await _store.write(binding.path, canonicalJsonEncode(afterJson));
    return ProjectFileApplyOutcome(
      status: ProjectFileApplyStatus.applied,
      exitCode: successExitCode,
      message: 'Applied ${plan.entries.length} change(s) to ${binding.path}.',
    );
  }

  /// Restores the latest journaled apply in one step, guarded by the
  /// post-apply fingerprint: a file changed again since the apply
  /// yields a named conflict instead of an overwrite (spec §3.3).
  Future<ProjectFileUndoOutcome> undo(String path) async {
    final record = await _store.latestUndo(path);
    if (record == null) {
      return const ProjectFileUndoOutcome(
        status: ProjectFileUndoStatus.none,
        exitCode: successExitCode,
        message: 'No undo journal entry for this file.',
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

  Future<_ReadParsed> _readParsed(String path, {bool raw = false}) async {
    final source = await _store.read(path);
    if (source == null) return const _ReadParsed(raw: null);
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
