import '../../governance/domain/team_administration.dart';
import '../domain/feature_registry.dart';

/// Named refusal of a server policy apply (spec §3.1/§6.4): the file is
/// a mirror/proposal; only the security-definer RPC (task 10, gated by
/// SQL review) may change grants, and it must refuse unauthorized
/// callers server-side. Until that RPC exists every apply stops here.
enum ProjectPolicyApplyStatus { notAuthorized, applied }

class ProjectPolicyApplyOutcome {
  final ProjectPolicyApplyStatus status;

  /// Named reason, e.g. `notAuthorized:RpcNotDeployed`.
  final String reason;

  /// CLI exit-code mapping (spec §3.3): 4 = not authorized per server.
  int get exitCode => switch (status) {
    ProjectPolicyApplyStatus.notAuthorized => 4,
    ProjectPolicyApplyStatus.applied => 0,
  };

  const ProjectPolicyApplyOutcome({required this.status, required this.reason});
}

/// Server policy boundary behind an injectable client (repo pattern):
/// reads project the current server grants; writes go through the
/// future RPC only. No service-role key ever lives in this client.
abstract interface class ProjectPolicyClient {
  Future<Map<WorkspaceRole, Set<String>>> fetchServerGrants(String projectId);

  Future<ProjectPolicyApplyOutcome> applyGrants(
    String projectId,
    Map<WorkspaceRole, Set<String>> grants,
  );
}

/// Named enforcing stub used until task 10 lands: read projection is
/// the seeded default grants (the same values the gated migration
/// seeds from today's hardcoded `can_*` lists); apply is refused with
/// `notAuthorized:RpcNotDeployed` — a named stop, never a client-side
/// bypass and never a silent write.
final class StubProjectPolicyClient implements ProjectPolicyClient {
  const StubProjectPolicyClient();

  @override
  Future<Map<WorkspaceRole, Set<String>>> fetchServerGrants(
    String projectId,
  ) async => defaultRoleFeatureGrants();

  @override
  Future<ProjectPolicyApplyOutcome> applyGrants(
    String projectId,
    Map<WorkspaceRole, Set<String>> grants,
  ) async => const ProjectPolicyApplyOutcome(
    status: ProjectPolicyApplyStatus.notAuthorized,
    reason:
        'notAuthorized:RpcNotDeployed — policy apply requires the '
        'reviewed security-definer RPC (task 10); roles.json stays '
        'read-only mirror until then.',
  );
}
