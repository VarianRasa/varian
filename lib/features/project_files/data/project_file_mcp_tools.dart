import '../../mutation_review/domain/mutation_plan.dart';
import '../domain/project_file_models.dart';
import '../domain/project_file_service.dart';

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
        'returns the plan and writes nothing (dry-run default).',
    'inputSchema': {
      'type': 'object',
      'properties': {
        'path': {'type': 'string', 'maxLength': 256},
        'name': {'type': 'string', 'maxLength': 200},
        'confirmed': {'type': 'boolean'},
      },
      'required': ['name'],
      'additionalProperties': false,
    },
  },
];

/// Executes one project-file MCP tool against [service]. Returns the
/// structured result map the bridge wraps (`{ok, ...}`); exit codes
/// (§3.3) ride along as `exitCode` for parity with the CLI.
Future<Map<String, dynamic>> handleProjectFileMcpTool(
  ProjectFileService service,
  String toolName,
  Map<String, dynamic> arguments,
) async {
  final path = arguments['path']?.toString() ?? '.varian/project.json';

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
      final built = await service.buildPlan(path, ProjectFileValue(name: name));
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
      };
    case 'varian_project_apply':
      final name = arguments['name']?.toString() ?? '';
      final built = await service.buildPlan(path, ProjectFileValue(name: name));
      final confirmed = arguments['confirmed'] == true;
      final outcome = await service.apply(
        plan: built.planOrNull,
        confirmed: confirmed,
      );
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
