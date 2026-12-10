import 'dart:convert';
import 'dart:io';

import 'package:varian/features/project_files/data/project_file_store.dart';
import 'package:varian/features/project_files/domain/canonical_json.dart';
import 'package:varian/features/project_files/domain/project_file_models.dart';
import 'package:varian/features/project_files/domain/project_file_service.dart';
import 'package:varian/features/settings/domain/settings_models.dart';

/// In-process CLI runner (spec §7 task 6): the same code path the real
/// `main` uses, testable without spawning a process. Subcommands:
/// `validate`, `show`, `diff`, `apply`, `undo`. Writing requires
/// `--apply`; `--yes` skips the (here: recorded) confirmation prompt
/// and is required together with `--apply` in non-interactive mode —
/// this runner is always non-interactive, so `--apply` alone is
/// refused by name. Exit codes follow the frozen table in
/// `project_file_service.dart` (0/1/2/3/4/5).
///
/// Security hardening (Fase 3 audit items 27-36):
/// - `--file` is validated in the runner before any store call
///   (item 28): only a direct `.varian/<kind>.json` child is admitted.
/// - `undo` requires the same dual `--apply --yes` gate as apply
///   (item 27); without both it is a pending-changes dry-run (5).
/// - `apply` branches on the build reason (item 31): invalid input
///   exits 2 without ever calling apply with a null plan.
/// - `diff` emits the expected revision + basis fingerprint and
///   `apply` accepts `--expected-revision`/`--basis-fingerprint`,
///   refusing stale bases with conflict exit 3 (item 32).
/// - Renames preserve stored settings (item 33).
/// - Human-rendered values are JSON-escaped (item 34); expected
///   failures are mapped to the frozen exit table, never thrown
///   (item 36).
class VarianCliExit {
  final int code;
  final String output;

  const VarianCliExit(this.code, this.output);
}

/// Named refusal when the runner is asked to write over a persistent
/// (disk) store without the journal-authentication secret wired in
/// (phase-3 wiring gate). The runner fails closed: exit 1 with this
/// named token, never an unauthenticated write. Read-only commands
/// (`validate`/`show`/`diff`) are unaffected.
const String journalSecretMissingOutput =
    'error: journalSecretMissing — journal authentication is not '
    'available; refusing to write.';

final class VarianCliRunner {
  final ProjectFileService _service;
  final ProjectFileStore _store;

  /// True when this runner fronts a persistent (disk) store: every
  /// confirmed write then requires a wired [journalSecret] (phase-3
  /// wiring gate), and a secret-less runner refuses writes by name
  /// with exit 1 instead of minting unauthenticated journals.
  final bool _requiresSecretForWrite;

  VarianCliRunner({
    required ProjectFileStore store,
    DateTime Function()? now,
    String? journalSecret,
    bool requireJournalSecret = false,
  }) : _store = store,
       // A disk store is persistent by construction, so a confirmed
       // write over it always requires the secret at the service
       // gate too (see `ProjectFileService._secretRequiredForWrite`).
       _requiresSecretForWrite =
           requireJournalSecret || store.isPersistentStore,
       _service = ProjectFileService(
         store: store,
         now: now,
         journalSecret: journalSecret,
         requireJournalSecret: requireJournalSecret,
       );

  /// Named gate for confirmed writes (phase-3 wiring gate): returns
  /// the refusal when a secret-required runner has no secret wired,
  /// else null. `validate`/`show`/`diff` never consult it.
  VarianCliExit? _secretGateForWrite() {
    // Effective secret mirrors the service: explicit runner secret,
    // else the store's own (a secret-bearing disk store must not be
    // refused for a secret the runner parameter simply omitted).
    final effectiveSecret = _service.journalSecret ?? _store.journalSecret;
    if (_requiresSecretForWrite && effectiveSecret == null) {
      return const VarianCliExit(
        generalFailureExitCode,
        journalSecretMissingOutput,
      );
    }
    return null;
  }

  /// Runs [args] (without program name) and returns the exit code +
  /// printable output. Never throws for expected failures (item 36):
  /// store failures, filesystem errors and malformed-input exceptions
  /// are mapped to the frozen exit table with a sanitized message.
  ///
  /// Wave-final A6/A20/B9: `JsonUnsupportedObjectError`,
  /// `UnsupportedError`, `ArgumentError` and `TypeError` raised by
  /// the service on hostile in-memory values are Errors, not
  /// Exceptions — they previously escaped this runner (and the
  /// process `main`) entirely, breaking the frozen exit-1 contract.
  /// They are now named exit-1 results with a static message; the
  /// service itself rejects those values by name first, so this is
  /// the defense-in-depth boundary, never the primary gate.
  Future<VarianCliExit> run(List<String> args) async {
    try {
      return await _run(args);
    } on ProjectFileStoreFailure catch (failure) {
      return VarianCliExit(
        generalFailureExitCode,
        'error: ${failure.kind.name}',
      );
    } on FileSystemException {
      return const VarianCliExit(
        generalFailureExitCode,
        'error: filesystem failure',
      );
    } on FormatException {
      return const VarianCliExit(
        generalFailureExitCode,
        'error: malformed input',
      );
    } on UnsupportedError {
      return const VarianCliExit(
        generalFailureExitCode,
        'error: unsupported value',
      );
    } on ArgumentError {
      return const VarianCliExit(
        generalFailureExitCode,
        'error: invalid argument',
      );
    } on TypeError {
      return const VarianCliExit(
        generalFailureExitCode,
        'error: invalid value type',
      );
    } on Object {
      // Any remaining Error (JsonUnsupportedObjectError included) is
      // a named exit-1, never a stack escaping the CLI contract.
      return const VarianCliExit(
        generalFailureExitCode,
        'error: unsupported value',
      );
    }
  }

  Future<VarianCliExit> _run(List<String> args) async {
    if (args.isEmpty) {
      return const VarianCliExit(
        generalFailureExitCode,
        'usage: varian_cli <validate|show|diff|apply|undo> '
        '--file <path> [--apply] [--yes] [--name <value>] '
        '[--expected-revision <n>] [--basis-fingerprint <hex>]',
      );
    }
    final command = args.first;
    final options = _parseOptions(args.skip(1));
    final path = options['file'] ?? '.varian/project.json';
    // Item 28: validate --file in the runner (defense in depth — the
    // service and IO store enforce the same confinement).
    if (!ProjectFileService.isValidTrackedPath(path)) {
      return const VarianCliExit(
        invalidInputExitCode,
        'error: --file must be a tracked .varian/project.json or '
        '.varian/roles.json path',
      );
    }

    return switch (command) {
      'validate' || 'show' => _show(path),
      'diff' => _diff(path, options),
      'apply' => _apply(path, options),
      'undo' => _undo(path, options),
      _ => VarianCliExit(generalFailureExitCode, 'Unknown command: $command'),
    };
  }

  Future<VarianCliExit> _show(String path) async {
    final outcome = await _service.show(path);
    final buffer = StringBuffer(outcome.message);
    if (outcome.envelope != null) {
      buffer.write(
        '\n${canonicalJsonEncode(_envelopeJson(outcome.envelope!))}',
      );
    }
    if (outcome.rejection != null) {
      // Item 34: rejection detail is already sanitized at construction;
      // JSON-encode defensively before rendering.
      buffer.write(
        '\nrejection: ${outcome.rejection!.kind.name} '
        '(${jsonEncode(outcome.rejection!.detail ?? '')})',
      );
    }
    return VarianCliExit(outcome.exitCode, buffer.toString());
  }

  Future<VarianCliExit> _diff(String path, Map<String, String> options) async {
    final name = options['name'];
    if (name == null) {
      return const VarianCliExit(
        invalidInputExitCode,
        'diff requires --name <new name>.',
      );
    }
    final next = await _renamedValue(path, name);
    if (next == null) {
      return const VarianCliExit(
        invalidInputExitCode,
        'error: stored file is missing or invalid',
      );
    }
    final built = await _service.buildPlan(path, next);
    if (built.planOrNull == null) {
      return VarianCliExit(
        built.reasonOrNull?.name == 'noChanges'
            ? successExitCode
            : invalidInputExitCode,
        'No plan: ${built.reasonOrNull?.name}.',
      );
    }
    final plan = built.planOrNull!;
    final binding = plan.bindings.single;
    final lines = StringBuffer(
      plan.entries
          .map(
            (e) =>
                '${e.path}: ${_renderValue(e.before)} -> '
                '${_renderValue(e.after)}',
          )
          .join('\n'),
    );
    // Item 32: bind the reviewed diff to its basis so a later apply
    // can prove it is applying exactly what was reviewed.
    lines.write(
      '\nexpected-revision: ${binding.before.revision}\n'
      'basis-fingerprint: ${binding.basisFingerprint}',
    );
    return VarianCliExit(pendingChangesExitCode, lines.toString());
  }

  Future<VarianCliExit> _apply(String path, Map<String, String> options) async {
    final hasApply = options.containsKey('apply');
    final hasYes = options.containsKey('yes');
    final name = options['name'];
    if (name == null && hasApply) {
      return const VarianCliExit(
        invalidInputExitCode,
        'apply requires --name <new name>.',
      );
    }
    if (name != null) {
      final next = await _renamedValue(path, name);
      if (next == null) {
        return const VarianCliExit(
          invalidInputExitCode,
          'error: stored file is missing or invalid',
        );
      }
      final built = await _service.buildPlan(path, next);
      // Item 31: branch on the build reason BEFORE apply. A rejected
      // plan (invalidPlanInput) exits 2 — apply(plan: null) reporting
      // success 0 was the fail-open bug.
      final plan = built.planOrNull;
      if (plan == null) {
        return VarianCliExit(
          built.reasonOrNull?.name == 'noChanges'
              ? successExitCode
              : invalidInputExitCode,
          'No plan: ${built.reasonOrNull?.name}.',
        );
      }
      // Item 32 (complete-basis gate, parity with the TOCTOU fix): a
      // CONFIRMED apply must carry the COMPLETE reviewed basis —
      // BOTH --expected-revision AND --basis-fingerprint copied from
      // `diff`. A partial basis (only one flag) is refused by name
      // with conflict exit 3 and no write: revision-only would let a
      // same-revision change through unreviewed, and fingerprint-only
      // never proved the revision. Unconfirmed (dry-run) applies do
      // not need the basis — they write nothing either way.
      final expectedRevision = options['expected-revision'];
      final basisFingerprint = options['basis-fingerprint'];
      final binding = plan.bindings.single;
      if (hasApply && hasYes) {
        final suppliedRevision = expectedRevision == null
            ? null
            : int.tryParse(expectedRevision);
        if (suppliedRevision == null ||
            suppliedRevision != binding.before.revision ||
            basisFingerprint == null ||
            basisFingerprint != binding.basisFingerprint) {
          return const VarianCliExit(
            conflictExitCode,
            'error: missing/incomplete or stale basis — a confirmed '
            'apply requires BOTH --expected-revision and '
            '--basis-fingerprint from diff; re-run diff',
          );
        }
      } else if (expectedRevision != null || basisFingerprint != null) {
        // Dry-run with flags supplied: still validate completeness so
        // the user learns their basis is wrong before the real apply.
        final suppliedRevision = expectedRevision == null
            ? null
            : int.tryParse(expectedRevision);
        if ((expectedRevision != null &&
                suppliedRevision != binding.before.revision) ||
            (basisFingerprint != null &&
                basisFingerprint != binding.basisFingerprint)) {
          return const VarianCliExit(
            conflictExitCode,
            'error: stale basis — file changed since diff; re-run diff',
          );
        }
      }
      final confirmed = hasApply && hasYes;
      if (confirmed) {
        final gate = _secretGateForWrite();
        if (gate != null) return gate;
      }
      final outcome = await _service.apply(plan: plan, confirmed: confirmed);
      return VarianCliExit(outcome.exitCode, outcome.message);
    }
    // No --name: apply the stored value as-is is a no-op dry-run that
    // still reports state honestly.
    final outcome = await _service.apply(
      plan: null,
      confirmed: hasApply && hasYes,
    );
    return VarianCliExit(outcome.exitCode, outcome.message);
  }

  Future<VarianCliExit> _undo(String path, Map<String, String> options) async {
    // Item 27: undo carries the same dual-flag gate as apply.
    final confirmed =
        options.containsKey('apply') && options.containsKey('yes');
    if (!confirmed) {
      return const VarianCliExit(
        pendingChangesExitCode,
        'undo pending: pass --apply --yes to restore the last apply.',
      );
    }
    // Phase-3 wiring gate: a confirmed undo over a persistent store
    // requires the journal secret (service enforces the same rule;
    // this runner-level gate names it even when no journal exists).
    final gate = _secretGateForWrite();
    if (gate != null) return gate;
    final outcome = await _service.undo(path);
    return VarianCliExit(outcome.exitCode, outcome.message);
  }

  /// Rename transform (item 33): keep the stored settings, change only
  /// the name. Null when the stored file cannot be shown.
  Future<ProjectFileValue?> _renamedValue(String path, String name) async {
    final shown = await _service.show(path);
    final envelope = shown.envelope;
    if (envelope == null) return null;
    return ProjectFileValue(
      name: name,
      settings: Map<String, dynamic>.from(envelope.value.settings),
    );
  }

  /// Item 34: human-rendered diff values are JSON-encoded so control
  /// characters (LF/CR/ESC/C0/C1) can never inject terminal/log lines.
  static String _renderValue(Object? value) => jsonEncode(value);

  Map<String, dynamic> _envelopeJson(
    SettingsEnvelope<ProjectFileValue> envelope,
  ) => envelope.toJson((value) => value.toJson());

  Map<String, String> _parseOptions(Iterable<String> tokens) {
    final options = <String, String>{};
    final list = tokens.toList();
    for (var i = 0; i < list.length; i++) {
      final token = list[i];
      if (!token.startsWith('--')) continue;
      final key = token.substring(2);
      if (key == 'apply' || key == 'yes') {
        options[key] = 'true';
      } else if (i + 1 < list.length && !list[i + 1].startsWith('--')) {
        options[key] = list[++i];
      } else {
        options[key] = 'true';
      }
    }
    return options;
  }

  /// Exposed for tests: current stored contents at [path].
  Future<String?> readForTest(String path) => _store.read(path);
}
