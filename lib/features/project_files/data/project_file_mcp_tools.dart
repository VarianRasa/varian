import '../../mutation_review/domain/mutation_plan.dart';
import '../domain/project_file_models.dart';
import '../domain/project_file_service.dart';
import 'project_file_store.dart';

/// MCP tool definitions for the in-app project-file surface (spec §7
/// task 7). These join the existing `_AIAgentMcpServer` tool table;
/// server framework (ephemeral token/path, method allowlist, 256KB
/// bound) is untouched. Apply requires `confirmed: true`.
const List<Map<String, dynamic>> projectFileMcpTools = [
  {
    'name': 'varian_project_validate',
    'description':
        'Strict-validate .varian/project.json without writing. '
        'Returns a named rejection kind or the parsed revision.',
    'inputSchema': {
      'type': 'object',
      'properties': {
        'path': {'type': 'string', 'maxLength': 256},
      },
      'additionalProperties': false,
    },
  },
  {
    'name': 'varian_project_diff',
    'description':
        'Build a review plan for replacing the project value. '
        'Dry-run: never writes. Returns per-field entries.',
    'inputSchema': {
      'type': 'object',
      'properties': {
        'path': {'type': 'string', 'maxLength': 256},
        'name': {'type': 'string', 'maxLength': 200},
      },
      'required': ['name'],
      'additionalProperties': false,
    },
  },
  {
    'name': 'varian_project_apply',
    'description':
        'Apply a planned project change. Without confirmed:true this '
        'returns the plan and writes nothing (dry-run default). '
        'With confirmed:true BOTH expectedRevision and '
        'basisFingerprint from varian_project_diff are required.',
    'inputSchema': {
      'type': 'object',
      'properties': {
        'path': {'type': 'string', 'maxLength': 256},
        'name': {'type': 'string', 'maxLength': 200},
        'confirmed': {'type': 'boolean'},
        'expectedRevision': {'type': 'integer'},
        'basisFingerprint': {'type': 'string', 'maxLength': 64},
      },
      'required': ['name'],
      'additionalProperties': false,
    },
  },
];

/// Executes one project-file MCP tool against [service]. Returns the
/// structured result map the bridge wraps (`{ok, ...}`); exit codes
/// (§3.3) ride along as `exitCode` for parity with the CLI.
///
/// Rename semantics (item 33/CLI parity): a `--name`/tool rename
/// preserves the stored settings — only the name changes.
Future<Map<String, dynamic>> handleProjectFileMcpTool(
  ProjectFileService service,
  String toolName,
  Map<String, dynamic> arguments,
) async {
  final path = arguments['path']?.toString() ?? '.varian/project.json';
  try {
    return await _handleProjectFileMcpTool(service, toolName, arguments, path);
  } on ProjectFileStoreFailure catch (failure) {
    // Phase-3 wiring gate at the MCP boundary: a refused store write
    // (e.g. `journalSecretMissing` on a secret-required surface) is a
    // named error result, never a raw throw and never a fake success.
    return {
      'ok': false,
      'exitCode': generalFailureExitCode,
      'status': 'failure',
      'error': failure.kind.name,
      'message': 'Store failure: ${failure.kind.name}.',
    };
  }
}

Future<Map<String, dynamic>> _handleProjectFileMcpTool(
  ProjectFileService service,
  String toolName,
  Map<String, dynamic> arguments,
  String path,
) async {
  switch (toolName) {
    case 'varian_project_validate':
      final outcome = await service.show(path);
      return {
        'ok': outcome.exitCode == 0,
        'exitCode': outcome.exitCode,
        'status': outcome.status.name,
        'message': outcome.message,
        if (outcome.rejection != null)
          'rejection': outcome.rejection!.kind.name,
        if (outcome.envelope != null) 'revision': outcome.envelope!.revision,
      };
    case 'varian_project_diff':
      final name = arguments['name']?.toString() ?? '';
      final next = await _renamedValue(service, path, name);
      if (next == null) {
        return {
          'ok': false,
          'exitCode': invalidInputExitCode,
          'reason': 'invalidPlanInput',
          'entries': <dynamic>[],
        };
      }
      final built = await service.buildPlan(path, next);
      final plan = built.planOrNull;
      if (plan == null) {
        return {
          'ok': false,
          'exitCode': built.reasonOrNull?.name == 'noChanges' ? 0 : 2,
          'reason': built.reasonOrNull?.name,
          'entries': <dynamic>[],
        };
      }
      return {
        'ok': true,
        'exitCode': pendingChangesExitCode,
        'entries': [
          for (final entry in plan.entries)
            {'path': entry.path, 'before': entry.before, 'after': entry.after},
        ],
        'basisRevision': (plan.basisGuard as SettingsRevisionBasis).revision,
        'basisFingerprint': plan.bindings.single.basisFingerprint,
      };
    case 'varian_project_apply':
      final name = arguments['name']?.toString() ?? '';
      // Wave-final J (MCP expectedRevision pecahan): the boundary
      // rejects every non-`int` revision — fractions (1.5/1.9),
      // negatives, strings, bools — BY NAME before any plan is built
      // or the service is called. Previously `num.toInt()` truncated
      // 1.5→1 and the apply sailed through with a correct
      // fingerprint. Same rule as the TOCTOU basis gate (int >= 0).
      // Absent (null) stays absent: the confirmed gate below refuses
      // a confirmed apply without a basis as a named conflict.
      final rawRevision = arguments['expectedRevision'];
      if (rawRevision != null && rawRevision is! int) {
        return {
          'ok': false,
          'exitCode': invalidInputExitCode,
          'status': ProjectFileApplyStatus.rejected.name,
          'message':
              'expectedRevision must be a non-negative integer '
              '(fractions and other types are refused).',
        };
      }
      if (rawRevision is int && rawRevision < 0) {
        return {
          'ok': false,
          'exitCode': invalidInputExitCode,
          'status': ProjectFileApplyStatus.rejected.name,
          'message': 'expectedRevision must be >= 0.',
        };
      }
      // Item 32 parity: when the caller supplies a basis, it must match
      // the freshly built plan or the apply is a named conflict (3).
      final expectedRevision = rawRevision;
      final basisFingerprint = arguments['basisFingerprint']?.toString();
      final next = await _renamedValue(service, path, name);
      if (next == null) {
        return {
          'ok': false,
          'exitCode': invalidInputExitCode,
          'status': ProjectFileApplyStatus.rejected.name,
          'message': 'Stored file is missing or invalid.',
        };
      }
      final built = await service.buildPlan(path, next);
      final plan = built.planOrNull;
      if (plan == null) {
        return {
          'ok': false,
          'exitCode': built.reasonOrNull?.name == 'noChanges'
              ? successExitCode
              : invalidInputExitCode,
          'status': ProjectFileApplyStatus.rejected.name,
          'message': 'No plan: ${built.reasonOrNull?.name}.',
        };
      }
      final basisRevision = (plan.basisGuard as SettingsRevisionBasis).revision;
      final confirmed = arguments['confirmed'] == true;
      // Item 32 (complete-basis gate): the previous condition only
      // checked the fingerprint when a revision was ALSO supplied —
      // a fingerprint-only caller was never checked at all, and a
      // revision-only caller let same-revision edits through. A
      // CONFIRMED apply now requires BOTH fields, exactly matching
      // the freshly built plan; anything missing/stale is a named
      // conflict (exit 3) with no write. Unconfirmed dry-runs write
      // nothing and need no basis.
      final suppliedRevision = expectedRevision is int
          ? expectedRevision
          : (expectedRevision is num ? expectedRevision.toInt() : null);
      if (confirmed &&
          (suppliedRevision == null ||
              suppliedRevision != basisRevision ||
              basisFingerprint == null ||
              basisFingerprint != plan.bindings.single.basisFingerprint)) {
        return {
          'ok': false,
          'exitCode': conflictExitCode,
          'status': ProjectFileApplyStatus.conflict.name,
          'message':
              'Missing/incomplete or stale basis: a confirmed apply '
              'requires both expectedRevision and basisFingerprint '
              'from diff.',
        };
      }
      if (!confirmed &&
          expectedRevision != null &&
          (expectedRevision != basisRevision ||
              (basisFingerprint != null &&
                  basisFingerprint != plan.bindings.single.basisFingerprint))) {
        return {
          'ok': false,
          'exitCode': conflictExitCode,
          'status': ProjectFileApplyStatus.conflict.name,
          'message': 'Stale basis: file changed since diff.',
        };
      }
      final outcome = await service.apply(plan: plan, confirmed: confirmed);
      return {
        'ok': outcome.exitCode == 0,
        'exitCode': outcome.exitCode,
        'status': outcome.status.name,
        'message': outcome.message,
      };
    default:
      return {'ok': false, 'exitCode': 1, 'error': 'Unknown project tool.'};
  }
}

/// Builds the rename value for [name] preserving the stored settings
/// (item 33). Returns null when the stored file cannot be shown
/// (missing/invalid) so callers refuse by name instead of planning a
/// settings-wiping write against a file they never read.
Future<ProjectFileValue?> _renamedValue(
  ProjectFileService service,
  String path,
  String name,
) async {
  final shown = await service.show(path);
  final envelope = shown.envelope;
  if (envelope == null) return null;
  return ProjectFileValue(
    name: name,
    settings: Map<String, dynamic>.from(envelope.value.settings),
  );
}
