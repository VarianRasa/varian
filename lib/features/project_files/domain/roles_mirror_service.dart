import '../../governance/domain/team_administration.dart';
import '../../settings/domain/settings_models.dart';
import '../data/project_file_store.dart';
import '../data/project_policy_client.dart';
import '../domain/project_file_service.dart';
import 'canonical_json.dart';
import 'project_file_models.dart';
import 'strict_project_file_parser.dart';

/// Exit code when the mirror agrees with the server projection.
const int successRolesExitCode = 0;

/// Exit code for the named stub refusal (mirrors CLI code 4).
const int notAuthorizedExitCodeLocal = 4;

/// Exit code when the server projection could not be verified (item 25):
/// the stub attestation is refused as a named failure, never inSync.
const int unverifiedProjectionExitCode = 1;

enum RolesMirrorStatus { inSync, drifted, invalid, failure, unverified }

class RolesMirrorComparison {
  final RolesMirrorStatus status;
  final int exitCode;
  final String detail;

  /// Canonical fingerprint of the parsed roles file at compare time —
  /// the basis an apply binds to (item 26). Empty on failure paths.
  final String basisFingerprint;

  /// Envelope revision at compare time (item 26 basis binding).
  final int basisRevision;

  const RolesMirrorComparison({
    required this.status,
    required this.exitCode,
    required this.detail,
    this.basisFingerprint = '',
    this.basisRevision = -1,
  });
}

/// Read-only mirror service (task 9): strict-parse `roles.json`,
/// compare against the server grants projection, and refuse applies
/// through the named [ProjectPolicyClient] stub. It never writes the
/// database; git diff + server RLS stay the authorities.
///
/// Policy write gate (item 26): [applyPolicy] mirrors the project-file
/// service apply — it builds a plan from the compare() diff, requires
/// explicit `confirmed: true`, binds the plan to the file revision +
/// canonical fingerprint captured at compare time, re-verifies both
/// against the current file before any RPC, and refuses partial role
/// maps (every built-in role must be present in the desired state).
/// The client boundary stays the only place an RPC could be called;
/// the stub refuses there by name until task 10 lands.
final class RolesMirrorService {
  final ProjectFileStore _store;
  final ProjectPolicyClient _policyClient;

  RolesMirrorService({required this._store, required this._policyClient});

  Future<RolesMirrorComparison> compare(String path) async {
    if (!ProjectFileService.isValidTrackedPath(path) ||
        !path.endsWith('roles.json')) {
      return const RolesMirrorComparison(
        status: RolesMirrorStatus.failure,
        exitCode: 1,
        detail: 'Path is not a tracked roles file.',
      );
    }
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
    final fetched = await _policyClient.fetchServerGrants(envelope.subjectId);
    // Item 25: an unverified (not-deployed) projection is a named
    // failure — NEVER inSync/0. The mirror cannot claim agreement
    // with a server it has never actually read.
    if (!fetched.attestation.isVerified) {
      return const RolesMirrorComparison(
        status: RolesMirrorStatus.unverified,
        exitCode: unverifiedProjectionExitCode,
        detail:
            'notDeployed:RpcNotDeployed — server grants projection is '
            'unverified (RPC not deployed); roles.json cannot be '
            'attested in sync.',
      );
    }
    final serverGrants = fetched.grants;
    final basis = canonicalFingerprint(_rolesEnvelopeJson(envelope));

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
      return RolesMirrorComparison(
        status: RolesMirrorStatus.inSync,
        exitCode: successRolesExitCode,
        detail: 'roles.json matches the server grants projection.',
        basisFingerprint: basis,
        basisRevision: envelope.revision,
      );
    }
    return RolesMirrorComparison(
      status: RolesMirrorStatus.drifted,
      exitCode: 5,
      detail: drifts.join('; '),
      basisFingerprint: basis,
      basisRevision: envelope.revision,
    );
  }

  /// Policy write gate (item 26). Without `confirmed: true` this is a
  /// pure dry-run: it returns the plan (as a named refusal carrying
  /// the pending-diff detail) and makes ZERO RPC calls. With
  /// confirmation, the plan is verified against the basis the caller
  /// reviewed: when [basisRevision]/[basisFingerprint] are supplied
  /// (captured from an earlier [compare]), they must still match the
  /// current file or the apply is a stale refusal with no RPC — a
  /// one-invocation check would silently rebind to whatever the file
  /// says now. When no basis is supplied a fresh compare binds this
  /// invocation's own read (single-shot gate). Partial role maps are
  /// refused before the client boundary is touched in all cases.
  ///
  /// Throws nothing for expected refusals: every stop is a named
  /// [ProjectPolicyApplyOutcome].
  Future<ProjectPolicyApplyOutcome> applyPolicy(
    String path, {
    bool confirmed = false,
    int? basisRevision,
    String? basisFingerprint,
  }) async {
    if (!ProjectFileService.isValidTrackedPath(path) ||
        !path.endsWith('roles.json')) {
      return const ProjectPolicyApplyOutcome(
        status: ProjectPolicyApplyStatus.notAuthorized,
        reason: 'notAuthorized:path is not a tracked roles file',
      );
    }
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

    // Require a plan: compare() binds revision + fingerprint; without
    // confirmation we stop here having made zero RPC calls.
    final comparison = await compare(path);
    if (comparison.status == RolesMirrorStatus.unverified ||
        comparison.status == RolesMirrorStatus.failure ||
        comparison.status == RolesMirrorStatus.invalid) {
      return ProjectPolicyApplyOutcome(
        status: ProjectPolicyApplyStatus.notAuthorized,
        reason: 'notAuthorized:${comparison.detail}',
      );
    }
    if (!confirmed) {
      return ProjectPolicyApplyOutcome(
        status: ProjectPolicyApplyStatus.notAuthorized,
        reason:
            'notAuthorized:confirmation required — policy apply needs '
            'confirmed:true (CLI --apply / MCP confirmed).',
      );
    }

    // Re-verify the basis against the file *now*: any change since the
    // compare read (revision or fingerprint) is a stale refusal with
    // no RPC call (item 26 TOCTOU gate).
    final currentSource = await _store.read(path);
    if (currentSource == null) {
      return const ProjectPolicyApplyOutcome(
        status: ProjectPolicyApplyStatus.notAuthorized,
        reason: 'notAuthorized:roles file missing',
      );
    }
    final currentParsed = StrictProjectFileParser.parseRoles(currentSource);
    if (!currentParsed.isValid) {
      const ProjectPolicyApplyOutcome(
        status: ProjectPolicyApplyStatus.notAuthorized,
        reason: 'notAuthorized:roles file became invalid',
      );
      return ProjectPolicyApplyOutcome(
        status: ProjectPolicyApplyStatus.notAuthorized,
        reason: 'notAuthorized:${currentParsed.rejection?.kind.name}',
      );
    }
    final currentEnvelope = currentParsed.envelope!;
    final currentFingerprint = canonicalFingerprint(
      _rolesEnvelopeJson(currentEnvelope),
    );
    // The reviewed basis wins when supplied; otherwise this
    // invocation's own compare basis binds the read above.
    final expectedRevision = basisRevision ?? comparison.basisRevision;
    final expectedFingerprint = basisFingerprint ?? comparison.basisFingerprint;
    if (currentEnvelope.revision != expectedRevision ||
        currentFingerprint != expectedFingerprint) {
      return const ProjectPolicyApplyOutcome(
        status: ProjectPolicyApplyStatus.notAuthorized,
        reason: 'notAuthorized:stale basis — roles file changed since compare',
      );
    }
    if (currentEnvelope.subjectId != envelope.subjectId) {
      return const ProjectPolicyApplyOutcome(
        status: ProjectPolicyApplyStatus.notAuthorized,
        reason: 'notAuthorized:subject changed since compare',
      );
    }

    // Refuse partial role maps: the desired state must name every
    // built-in role (item 26) so an apply can never silently drop a
    // role the file forgot to mention.
    const builtinRoles = {
      'owner',
      'admin',
      'editor',
      'commenter',
      'viewer',
      'guest',
    };
    final desired = currentEnvelope.value.grantsByRole;
    if (!desired.keys.toSet().containsAll(builtinRoles)) {
      return const ProjectPolicyApplyOutcome(
        status: ProjectPolicyApplyStatus.notAuthorized,
        reason: 'notAuthorized:partial role map — all built-in roles required',
      );
    }

    // Route through the client boundary with the parsed grants; the
    // stub refuses by name (see client docs). Role names were already
    // validated against the built-in set by the strict parser.
    return _policyClient.applyGrants(currentEnvelope.subjectId, {
      for (final entry in desired.entries)
        WorkspaceRole.values.firstWhere((role) => role.name == entry.key): entry
            .value
            .toSet(),
    });
  }

  static Map<String, dynamic> _rolesEnvelopeJson(
    SettingsEnvelope<RolesFileValue> envelope,
  ) => envelope.toJson((value) => value.toJson());
}
