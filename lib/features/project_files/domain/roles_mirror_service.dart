import '../../governance/domain/team_administration.dart';
import '../data/project_file_store.dart';
import '../data/project_policy_client.dart';
import 'strict_project_file_parser.dart';

/// Exit code when the mirror agrees with the server projection.
const int successRolesExitCode = 0;

/// Exit code for the named stub refusal (mirrors CLI code 4).
const int notAuthorizedExitCodeLocal = 4;

enum RolesMirrorStatus { inSync, drifted, invalid, failure }

class RolesMirrorComparison {
  final RolesMirrorStatus status;
  final int exitCode;
  final String detail;

  const RolesMirrorComparison({
    required this.status,
    required this.exitCode,
    required this.detail,
  });
}

/// Read-only mirror service (task 9): strict-parse `roles.json`,
/// compare against the server grants projection, and refuse applies
/// through the named [ProjectPolicyClient] stub. It never writes the
/// database; git diff + server RLS stay the authorities.
final class RolesMirrorService {
  final ProjectFileStore _store;
  final ProjectPolicyClient _policyClient;

  RolesMirrorService({required this._store, required this._policyClient});

  Future<RolesMirrorComparison> compare(String path) async {
    final source = await _store.read(path);
    if (source == null) {
      return RolesMirrorComparison(
        status: RolesMirrorStatus.failure,
        exitCode: 1,
        detail: 'No roles file at $path.',
      );
    }
    final parsed = StrictProjectFileParser.parseRoles(source);
    if (!parsed.isValid) {
      return RolesMirrorComparison(
        status: RolesMirrorStatus.invalid,
        exitCode: 2,
        detail:
            'Rejected: ${parsed.rejection?.kind.name} '
            '(${parsed.rejection?.detail ?? ''}).',
      );
    }
    final envelope = parsed.envelope!;
    final fileGrants = envelope.value.grantsByRole;
    final serverGrants = await _policyClient.fetchServerGrants(
      envelope.subjectId,
    );

    final drifts = <String>[];
    final roleNames = <String>{
      ...fileGrants.keys,
      ...serverGrants.keys.map((role) => role.name),
    };
    for (final roleName in roleNames) {
      final fileFeatures = (fileGrants[roleName] ?? const []).toSet();
      final serverFeatures =
          serverGrants.entries
              .where((entry) => entry.key.name == roleName)
              .map((entry) => entry.value)
              .firstOrNull ??
          const <String>{};
      // (firstOrNull is from dart:core Iterable extension in SDK 3.x)
      final added = fileFeatures.difference(serverFeatures);
      final removed = serverFeatures.difference(fileFeatures);
      if (added.isNotEmpty) {
        drifts.add('$roleName: file grants ${added.join(',')} not on server');
      }
      if (removed.isNotEmpty) {
        drifts.add(
          '$roleName: server grants ${removed.join(',')} missing from file',
        );
      }
    }

    if (drifts.isEmpty) {
      return const RolesMirrorComparison(
        status: RolesMirrorStatus.inSync,
        exitCode: successRolesExitCode,
        detail: 'roles.json matches the server grants projection.',
      );
    }
    return RolesMirrorComparison(
      status: RolesMirrorStatus.drifted,
      exitCode: 5,
      detail: drifts.join('; '),
    );
  }

  /// Always stops at the named stub refusal until task 10's reviewed
  /// RPC exists; kept as a typed value so CLI/MCP can surface code 4.
  Future<ProjectPolicyApplyOutcome> applyPolicy(String path) async {
    final source = await _store.read(path);
    if (source == null) {
      return const ProjectPolicyApplyOutcome(
        status: ProjectPolicyApplyStatus.notAuthorized,
        reason: 'notAuthorized:roles file missing',
      );
    }
    final parsed = StrictProjectFileParser.parseRoles(source);
    if (!parsed.isValid) {
      return ProjectPolicyApplyOutcome(
        status: ProjectPolicyApplyStatus.notAuthorized,
        reason: 'notAuthorized:${parsed.rejection?.kind.name}',
      );
    }
    final envelope = parsed.envelope!;
    // Route through the client boundary with the parsed grants; the
    // stub refuses by name (see client docs). Role names were already
    // validated against the built-in set by the strict parser.
    return _policyClient.applyGrants(envelope.subjectId, {
      for (final entry in envelope.value.grantsByRole.entries)
        WorkspaceRole.values.firstWhere((role) => role.name == entry.key): entry
            .value
            .toSet(),
    });
  }
}
