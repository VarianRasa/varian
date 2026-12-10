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
class VarianCliExit {
  final int code;
  final String output;

  const VarianCliExit(this.code, this.output);
}

final class VarianCliRunner {
  final ProjectFileService _service;
  final ProjectFileStore _store;

  VarianCliRunner({required ProjectFileStore store, DateTime Function()? now})
    : _store = store,
      _service = ProjectFileService(store: store, now: now);

  /// Runs [args] (without program name) and returns the exit code +
  /// printable output. Never throws for expected failures.
  Future<VarianCliExit> run(List<String> args) async {
    if (args.isEmpty) {
      return const VarianCliExit(
        generalFailureExitCode,
        'usage: varian_cli <validate|show|diff|apply|undo> '
        '--file <path> [--apply] [--yes] [--name <value>]',
      );
    }
    final command = args.first;
    final options = _parseOptions(args.skip(1));
    final path = options['file'] ?? '.varian/project.json';

    return switch (command) {
      'validate' || 'show' => _show(path),
      'diff' => _diff(path, options),
      'apply' => _apply(path, options),
      'undo' => _undo(path),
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
      buffer.write(
        '\nrejection: ${outcome.rejection!.kind.name} '
        '(${outcome.rejection!.detail ?? ''})',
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
    final built = await _service.buildPlan(path, ProjectFileValue(name: name));
    if (built.planOrNull == null) {
      return VarianCliExit(
        built.reasonOrNull?.name == 'noChanges'
            ? successExitCode
            : invalidInputExitCode,
        'No plan: ${built.reasonOrNull?.name}.',
      );
    }
    final plan = built.planOrNull!;
    final lines = plan.entries
        .map((e) => '${e.path}: ${e.before} -> ${e.after}')
        .join('\n');
    return VarianCliExit(pendingChangesExitCode, lines);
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
      final built = await _service.buildPlan(
        path,
        ProjectFileValue(name: name),
      );
      final confirmed = hasApply && hasYes;
      final outcome = await _service.apply(
        plan: built.planOrNull,
        confirmed: confirmed,
      );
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

  Future<VarianCliExit> _undo(String path) async {
    final outcome = await _service.undo(path);
    return VarianCliExit(outcome.exitCode, outcome.message);
  }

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
