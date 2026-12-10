import 'dart:convert';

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

/// Well-formed reviewed-basis fingerprint: a SHA-256 hex digest
/// (64 lowercase hex chars), the only shape [canonicalFingerprint]
/// ever produces.
final RegExp _basisFingerprintPattern = RegExp(r'^[0-9a-f]{64}$');

/// Drops every unpaired surrogate code unit and control character
/// from a mirror-rendered detail (wave-final C): no string reaching
/// a log/UI surface through the mirror ever carries a lone
/// surrogate, whatever the underlying rejection key contained.
String _sanitizeMirrorDetail(String detail) {
  final units = detail.codeUnits;
  final out = <int>[];
  for (var i = 0; i < units.length; i++) {
    final unit = units[i];
    if (unit >= 0xD800 && unit <= 0xDBFF) {
      if (i + 1 < units.length &&
          units[i + 1] >= 0xDC00 &&
          units[i + 1] <= 0xDFFF) {
        out
          ..add(unit)
          ..add(units[i + 1]);
        i++;
      }
      // Unpaired high surrogate: dropped.
    } else if (unit < 0xDC00 || unit > 0xDFFF) {
      // Not a surrogate at all (paired lows were consumed above).
      if (unit >= 0x20 && unit != 0x7F) out.add(unit);
    }
    // Unpaired low surrogate: dropped with the high branch.
  }
  return String.fromCharCodes(out);
}

/// JSON-escapes a mirror detail fragment for interpolation into a
/// rendered line (wave-final C, item 34 parity with the CLI): the
/// result never contains a raw quote, backslash, control character
/// or lone surrogate.
String _escapeMirrorDetail(String detail) => jsonEncode(detail);

enum RolesMirrorStatus { inSync, drifted, invalid, failure, unverified }

class RolesMirrorComparison {
  final RolesMirrorStatus status;
  final int exitCode;

  /// Human-rendered comparison detail. Always sanitized at
  /// construction (wave-final C): every unpaired surrogate code unit
  /// is dropped and controls are stripped, so no caller can render a
  /// lone surrogate through this surface — detail construction sites
  /// additionally JSON-escape rejection details (item 34 parity).
  final String detail;

  /// Canonical fingerprint of the parsed roles file at compare time —
  /// the basis an apply binds to (item 26). Empty on failure paths.
  final String basisFingerprint;

  /// Envelope revision at compare time (item 26 basis binding).
  final int basisRevision;

  RolesMirrorComparison({
    required this.status,
    required this.exitCode,
    required String detail,
    this.basisFingerprint = '',
    this.basisRevision = -1,
  }) : detail = _sanitizeMirrorDetail(detail);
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
      return RolesMirrorComparison(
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
      // Wave-final C: the detail is JSON-escaped here exactly as the
      // CLI renders it (item 34) — never interpolated raw. Quote,
      // backslash, control and lone-surrogate bytes in a hostile key
      // (e.g. '\uD800key') become \uXXXX escapes, so the rendered
      // line carries no lone surrogate and no injection surface.
      return RolesMirrorComparison(
        status: RolesMirrorStatus.invalid,
        exitCode: 2,
        detail:
            'Rejected: ${parsed.rejection?.kind.name} '
            '(${jsonEncode(parsed.rejection?.detail ?? '')}).',
      );
    }
    final envelope = parsed.envelope!;
    final fileGrants = envelope.value.grantsByRole;
    final fetched = await _policyClient.fetchServerGrants(envelope.subjectId);
    // Item 25: an unverified (not-deployed) projection is a named
    // failure — NEVER inSync/0. The mirror cannot claim agreement
    // with a server it has never actually read.
    if (!fetched.attestation.isVerified) {
      return RolesMirrorComparison(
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
  /// the pending-diff detail AND the reviewed basis to confirm
  /// against) and makes ZERO write RPC calls. With confirmation, the
  /// plan is verified against the basis the caller reviewed: BOTH
  /// [basisRevision] and [basisFingerprint] are mandatory, well-formed
  /// (`revision >= 0`, 64 lowercase hex), and must still match the
  /// current file — a missing/malformed/stale basis is a fail-closed
  /// refusal with no RPC. There is no single-shot mode: falling back
  /// to this invocation's fresh [compare] basis would silently rebind
  /// the apply to whatever the file says now instead of what a human
  /// reviewed (CWE-367 TOCTOU). Partial role maps are refused before
  /// the client boundary is touched in all cases.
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
      return ProjectPolicyApplyOutcome(
        status: ProjectPolicyApplyStatus.notAuthorized,
        reason: 'notAuthorized:path is not a tracked roles file',
      );
    }
    final source = await _store.read(path);
    if (source == null) {
      return ProjectPolicyApplyOutcome(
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

    // Fail-closed reviewed basis (TOCTOU gate): a confirmed apply MUST
    // bind to the revision + fingerprint the caller actually reviewed
    // via an earlier compare(). Both fields are required and must be
    // well-formed (revision >= 0, 64-char lowercase-hex SHA-256);
    // anything missing or malformed stops here with ZERO RPC calls.
    // There is deliberately NO fallback to this invocation's own fresh
    // compare() basis — that would rebind the apply to whatever the
    // file says now, not to what a human reviewed (CWE-367).
    if (confirmed &&
        (basisRevision == null ||
            basisRevision < 0 ||
            basisFingerprint == null ||
            !_basisFingerprintPattern.hasMatch(basisFingerprint))) {
      return ProjectPolicyApplyOutcome(
        status: ProjectPolicyApplyStatus.notAuthorized,
        reason:
            'notAuthorized:missing/invalid reviewed basis — a confirmed '
            'policy apply requires basisRevision (>= 0) and '
            'basisFingerprint (64 lowercase hex) captured from compare(); '
            'run the dry-run compare first and supply exactly that basis.',
      );
    }

    // Require a plan: compare() binds revision + fingerprint and carries
    // the pending-diff detail; without confirmation we stop here having
    // made zero write RPC calls.
    final comparison = await compare(path);
    if (comparison.status == RolesMirrorStatus.unverified ||
        comparison.status == RolesMirrorStatus.failure ||
        comparison.status == RolesMirrorStatus.invalid) {
      // Wave-final C: comparison.detail is already sanitized at
      // construction; escape again at this render point so the
      // policy reason never carries raw interpolated detail bytes.
      return ProjectPolicyApplyOutcome(
        status: ProjectPolicyApplyStatus.notAuthorized,
        reason: 'notAuthorized:${_escapeMirrorDetail(comparison.detail)}',
      );
    }
    if (!confirmed) {
      // Dry-run surface (CLI/MCP parity): surface the compare() diff
      // detail AND the reviewed basis the caller must hand back when
      // confirming, so what is confirmed is exactly what was shown.
      // The detail is JSON-escaped (wave-final C); the basis literals
      // stay plain so callers can parse the reviewed basis verbatim.
      return ProjectPolicyApplyOutcome(
        status: ProjectPolicyApplyStatus.notAuthorized,
        reason:
            'notAuthorized:confirmation required — policy apply needs '
            'confirmed:true (CLI --apply / MCP confirmed). '
            'Pending diff: ${_escapeMirrorDetail(comparison.detail)} '
            'basisRevision=${comparison.basisRevision} '
            'basisFingerprint=${comparison.basisFingerprint}',
      );
    }

    // Re-verify the basis against the file *now*: any change since the
    // compare read (revision or fingerprint) is a stale refusal with
    // no RPC call (item 26 TOCTOU gate).
    final currentSource = await _store.read(path);
    if (currentSource == null) {
      return ProjectPolicyApplyOutcome(
        status: ProjectPolicyApplyStatus.notAuthorized,
        reason: 'notAuthorized:roles file missing',
      );
    }
    final currentParsed = StrictProjectFileParser.parseRoles(currentSource);
    if (!currentParsed.isValid) {
      ProjectPolicyApplyOutcome(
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
    // The reviewed basis is mandatory on this path (fail-closed gate
    // above proved both fields present and well-formed); there is no
    // single-shot fallback to this invocation's fresh compare basis.
    final expectedRevision = basisRevision!;
    final expectedFingerprint = basisFingerprint!;
    if (currentEnvelope.revision != expectedRevision ||
        currentFingerprint != expectedFingerprint) {
      return ProjectPolicyApplyOutcome(
        status: ProjectPolicyApplyStatus.notAuthorized,
        reason: 'notAuthorized:stale basis — roles file changed since compare',
      );
    }
    if (currentEnvelope.subjectId != envelope.subjectId) {
      return ProjectPolicyApplyOutcome(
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
      return ProjectPolicyApplyOutcome(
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
