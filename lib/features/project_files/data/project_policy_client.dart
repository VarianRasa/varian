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

/// Whether a [ProjectPolicyClient.fetchServerGrants] result is a
/// *verified* server projection, as opposed to an unverified stub
/// default (item 25). The stub marks itself
/// [ProjectPolicyVerification.notDeployed]; [RolesMirrorService] maps
/// that to a named failure — never a silent `inSync`.
enum ProjectPolicyVerification {
  /// Grants came from the reviewed server projection.
  verified,

  /// No reviewed RPC is deployed yet; grants are seed defaults only.
  notDeployed,
}

/// Attestation attached to a server-grants fetch (item 25): the mirror
/// service must refuse to call an unverified projection "in sync".
class ServerGrantsAttestation {
  final ProjectPolicyVerification verification;

  const ServerGrantsAttestation(this.verification);

  bool get isVerified => verification == ProjectPolicyVerification.verified;
}

/// Server policy boundary behind an injectable client (repo pattern):
/// reads project the current server grants; writes go through the
/// future RPC only. No service-role key ever lives in this client.
abstract interface class ProjectPolicyClient {
  /// Fetches the server grants projection for [projectId] together with
  /// its attestation (item 25). Implementations that cannot prove the
  /// projection (the not-yet-deployed stub) MUST attest
  /// [ProjectPolicyVerification.notDeployed].
  Future<
    ({
      Map<WorkspaceRole, Set<String>> grants,
      ServerGrantsAttestation attestation,
    })
  >
  fetchServerGrants(String projectId);

  Future<ProjectPolicyApplyOutcome> applyGrants(
    String projectId,
    Map<WorkspaceRole, Set<String>> grants,
  );
}

/// Named enforcing stub used until task 10 lands: the read projection
/// is the seeded default grants (the same values the gated migration
/// seeds from today's hardcoded `can_*` lists) *attested as
/// not-deployed* (item 25) — compare() can never report `inSync` from
/// it; apply is refused with `notAuthorized:RpcNotDeployed` — a named
/// stop, never a client-side bypass and never a silent write.
final class StubProjectPolicyClient implements ProjectPolicyClient {
  const StubProjectPolicyClient();

  @override
  Future<
    ({
      Map<WorkspaceRole, Set<String>> grants,
      ServerGrantsAttestation attestation,
    })
  >
  fetchServerGrants(String projectId) async => (
    grants: defaultRoleFeatureGrants(),
    attestation: const ServerGrantsAttestation(
      ProjectPolicyVerification.notDeployed,
    ),
  );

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
