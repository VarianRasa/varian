import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:varian/features/governance/domain/team_administration.dart';
import 'package:varian/features/project_files/data/project_file_store.dart';
import 'package:varian/features/project_files/data/project_policy_client.dart';
import 'package:varian/features/project_files/domain/feature_registry.dart';
import 'package:varian/features/project_files/domain/roles_mirror_service.dart';

/// Test double: a REAL deployed client (injected) proving compare() can
/// reach inSync only through verified grants.
class VerifiedPolicyClient implements ProjectPolicyClient {
  final Map<WorkspaceRole, Set<String>> grants;
  int applyCalls = 0;

  VerifiedPolicyClient(this.grants);

  @override
  Future<
    ({
      Map<WorkspaceRole, Set<String>> grants,
      ServerGrantsAttestation attestation,
    })
  >
  fetchServerGrants(String projectId) async => (
    grants: grants,
    attestation: const ServerGrantsAttestation(
      ProjectPolicyVerification.verified,
    ),
  );

  @override
  Future<ProjectPolicyApplyOutcome> applyGrants(
    String projectId,
    Map<WorkspaceRole, Set<String>> grants,
  ) async {
    applyCalls++;
    return const ProjectPolicyApplyOutcome(
      status: ProjectPolicyApplyStatus.applied,
      reason: 'applied',
    );
  }
}

Map<String, dynamic> rolesDoc({
  Map<String, List<String>>? grants,
  int revision = 1,
}) => {
  'schemaVersion': 1,
  'scope': 'project',
  'subjectId': 'proj-1',
  'revision': revision,
  'updatedAt': '2026-12-10T00:00:00.000Z',
  'value': {
    'roles': {
      for (final entry in (grants ?? defaultGrants()).entries)
        entry.key: {'features': entry.value},
    },
  },
  'extensions': <String, dynamic>{},
};

Map<String, List<String>> defaultGrants() => {
  for (final entry in defaultRoleFeatureGrants().entries)
    entry.key.name: entry.value.toList()..sort(),
};

void main() {
  const path = '.varian/roles.json';

  group('policy gate security regression (items 25-26)', () {
    test(
      'item25: stub compare is NEVER inSync (exit 1, named failure)',
      () async {
        final store = MemoryProjectFileStore({path: jsonEncode(rolesDoc())});
        final service = RolesMirrorService(
          store: store,
          policyClient: const StubProjectPolicyClient(),
        );
        final comparison = await service.compare(path);
        expect(comparison.status, isNot(RolesMirrorStatus.inSync));
        expect(comparison.exitCode, 1);
        expect(comparison.detail, contains('notDeployed'));
      },
    );

    test('item25: verified client CAN report inSync', () async {
      final store = MemoryProjectFileStore({path: jsonEncode(rolesDoc())});
      final service = RolesMirrorService(
        store: store,
        policyClient: VerifiedPolicyClient(defaultRoleFeatureGrants()),
      );
      final comparison = await service.compare(path);
      expect(comparison.status, RolesMirrorStatus.inSync);
      expect(comparison.exitCode, successRolesExitCode);
    });

    test(
      'item26: applyPolicy without confirmed makes zero RPC calls',
      () async {
        final store = MemoryProjectFileStore({path: jsonEncode(rolesDoc())});
        final client = VerifiedPolicyClient(defaultRoleFeatureGrants());
        final service = RolesMirrorService(store: store, policyClient: client);
        final outcome = await service.applyPolicy(path);
        expect(client.applyCalls, 0);
        expect(outcome.status, isNot(ProjectPolicyApplyStatus.applied));
      },
    );

    test(
      'item26: stale fingerprint refusal (file changed since compare)',
      () async {
        final store = MemoryProjectFileStore({path: jsonEncode(rolesDoc())});
        final client = VerifiedPolicyClient(defaultRoleFeatureGrants());
        final service = RolesMirrorService(store: store, policyClient: client);
        // Why the basis must be *supplied*: a one-invocation re-compare
        // would silently rebind to the changed file. The reviewed basis
        // from compare() is what apply is held to.
        final comparison = await service.compare(path);
        expect(comparison.status, RolesMirrorStatus.inSync);
        // File changes before apply.
        await store.write(path, jsonEncode(rolesDoc(revision: 7)));
        final outcome = await service.applyPolicy(
          path,
          confirmed: true,
          basisRevision: comparison.basisRevision,
          basisFingerprint: comparison.basisFingerprint,
        );
        expect(client.applyCalls, 0);
        expect(outcome.status, isNot(ProjectPolicyApplyStatus.applied));
      },
    );

    test('item26: partial role map is refused before RPC', () async {
      final partial = defaultGrants()..remove('guest');
      final store = MemoryProjectFileStore({
        path: jsonEncode(rolesDoc(grants: partial)),
      });
      final client = VerifiedPolicyClient(defaultRoleFeatureGrants());
      final service = RolesMirrorService(store: store, policyClient: client);
      // Supply the genuine reviewed basis so the refusal proven here is
      // the partial-map gate, not the (also fail-closed) basis gate.
      final comparison = await service.compare(path);
      final outcome = await service.applyPolicy(
        path,
        confirmed: true,
        basisRevision: comparison.basisRevision,
        basisFingerprint: comparison.basisFingerprint,
      );
      expect(client.applyCalls, 0);
      expect(outcome.status, isNot(ProjectPolicyApplyStatus.applied));
      expect(outcome.reason, contains('partial role map'));
    });

    test('item26: confirmed full-map apply reaches RPC exactly once', () async {
      // Drift the file so apply has something to write.
      final drifted = defaultGrants()..['viewer'] = ['open', 'edit'];
      final store = MemoryProjectFileStore({
        path: jsonEncode(rolesDoc(grants: drifted)),
      });
      final client = VerifiedPolicyClient(defaultRoleFeatureGrants());
      final service = RolesMirrorService(store: store, policyClient: client);
      // Fail-closed basis: the caller must hand back the exact basis
      // captured from a prior compare() (no single-shot fallback).
      final comparison = await service.compare(path);
      final outcome = await service.applyPolicy(
        path,
        confirmed: true,
        basisRevision: comparison.basisRevision,
        basisFingerprint: comparison.basisFingerprint,
      );
      expect(client.applyCalls, 1);
      expect(outcome.status, ProjectPolicyApplyStatus.applied);
    });
  });
}
