import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:varian/features/governance/domain/team_administration.dart';
import 'package:varian/features/project_files/data/project_file_store.dart';
import 'package:varian/features/project_files/data/project_policy_client.dart';
import 'package:varian/features/project_files/domain/feature_registry.dart';
import 'package:varian/features/project_files/domain/roles_mirror_service.dart';

/// Counting client double: proves every refusal made ZERO write calls.
class CountingPolicyClient implements ProjectPolicyClient {
  final Map<WorkspaceRole, Set<String>> grants;
  int applyCalls = 0;
  int fetchCalls = 0;

  CountingPolicyClient(this.grants);

  @override
  Future<
    ({
      Map<WorkspaceRole, Set<String>> grants,
      ServerGrantsAttestation attestation,
    })
  >
  fetchServerGrants(String projectId) async {
    fetchCalls++;
    return (
      grants: grants,
      attestation: const ServerGrantsAttestation(
        ProjectPolicyVerification.verified,
      ),
    );
  }

  @override
  Future<ProjectPolicyApplyOutcome> applyGrants(
    String projectId,
    Map<WorkspaceRole, Set<String>> grants,
  ) async {
    applyCalls++;
    return ProjectPolicyApplyOutcome(
      status: ProjectPolicyApplyStatus.applied,
      reason: 'applied',
    );
  }
}

/// Store wrapper that swaps the roles file after a chosen read count,
/// so the file seen by apply diverges from the file seen by compare —
/// the classic TOCTOU race the reviewed-basis binding must catch.
class MutatingStore implements ProjectFileStore {
  final MemoryProjectFileStore inner;
  final String path;
  final String replacement;
  final int swapOnRead;
  int reads = 0;

  MutatingStore(this.inner, this.path, this.replacement, this.swapOnRead);

  @override
  Future<String?> read(String readPath) async {
    final value = await inner.read(readPath);
    reads++;
    if (readPath == path && reads == swapOnRead) {
      await inner.write(path, replacement);
    }
    return value;
  }

  @override
  Future<void> write(String path, String contents) =>
      inner.write(path, contents);

  @override
  Future<List<String>> list(String directory) => inner.list(directory);

  @override
  Future<bool> exists(String path) => inner.exists(path);

  @override
  Future<void> writeUndo(ProjectFileUndoRecord record) =>
      inner.writeUndo(record);

  @override
  Future<ProjectFileUndoRecord?> latestUndo(String path) =>
      inner.latestUndo(path);

  @override
  Future<void> deleteUndo(String journalId) => inner.deleteUndo(journalId);

  @override
  bool get isPersistentStore => false;

  @override
  String? get journalSecret => inner.journalSecret;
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

/// A full role map differing from the server projection (viewer gains
/// `edit`) — the drift an apply would actually push.
Map<String, List<String>> driftedGrants() =>
    defaultGrants()..['viewer'] = ['edit', 'open'];

void main() {
  const path = '.varian/roles.json';

  group('applyPolicy fail-closed reviewed basis (TOCTOU, CWE-367)', () {
    test(
      '(a) confirmed apply without any basis is refused, zero writes',
      () async {
        final store = MemoryProjectFileStore({
          path: jsonEncode(rolesDoc(grants: driftedGrants())),
        });
        final client = CountingPolicyClient(defaultRoleFeatureGrants());
        final service = RolesMirrorService(store: store, policyClient: client);
        final outcome = await service.applyPolicy(path, confirmed: true);
        expect(outcome.status, ProjectPolicyApplyStatus.notAuthorized);
        expect(outcome.reason, contains('basis'));
        expect(client.applyCalls, 0);
      },
    );

    test('(b1) confirmed apply with only basisRevision is refused', () async {
      final store = MemoryProjectFileStore({
        path: jsonEncode(rolesDoc(grants: driftedGrants())),
      });
      final client = CountingPolicyClient(defaultRoleFeatureGrants());
      final service = RolesMirrorService(store: store, policyClient: client);
      final outcome = await service.applyPolicy(
        path,
        confirmed: true,
        basisRevision: 1,
      );
      expect(outcome.status, ProjectPolicyApplyStatus.notAuthorized);
      expect(outcome.reason, contains('basis'));
      expect(client.applyCalls, 0);
    });

    test(
      '(b2) confirmed apply with only basisFingerprint is refused',
      () async {
        final store = MemoryProjectFileStore({
          path: jsonEncode(rolesDoc(grants: driftedGrants())),
        });
        final client = CountingPolicyClient(defaultRoleFeatureGrants());
        final service = RolesMirrorService(store: store, policyClient: client);
        final comparison = await service.compare(path);
        expect(comparison.status, RolesMirrorStatus.drifted);
        final outcome = await service.applyPolicy(
          path,
          confirmed: true,
          basisFingerprint: comparison.basisFingerprint,
        );
        expect(outcome.status, ProjectPolicyApplyStatus.notAuthorized);
        expect(outcome.reason, contains('basis'));
        expect(client.applyCalls, 0);
      },
    );

    test('(b3) malformed basis is refused before any write', () async {
      final store = MemoryProjectFileStore({
        path: jsonEncode(rolesDoc(grants: driftedGrants())),
      });
      final client = CountingPolicyClient(defaultRoleFeatureGrants());
      final service = RolesMirrorService(store: store, policyClient: client);
      final cases = <({int? revision, String? fingerprint})>[
        (revision: -1, fingerprint: '0' * 64),
        (revision: 1, fingerprint: ''),
        (revision: 1, fingerprint: 'xyz'),
        (revision: 1, fingerprint: 'A' * 64),
        (revision: 1, fingerprint: '0' * 63),
      ];
      for (final c in cases) {
        final outcome = await service.applyPolicy(
          path,
          confirmed: true,
          basisRevision: c.revision,
          basisFingerprint: c.fingerprint,
        );
        expect(
          outcome.status,
          ProjectPolicyApplyStatus.notAuthorized,
          reason: 'case: revision=${c.revision} fp=${c.fingerprint}',
        );
        expect(client.applyCalls, 0);
      }
    });

    test(
      '(c1) stale basis: revision matches, fingerprint does not -> refused',
      () async {
        final store = MemoryProjectFileStore({
          path: jsonEncode(rolesDoc(grants: driftedGrants())),
        });
        final client = CountingPolicyClient(defaultRoleFeatureGrants());
        final service = RolesMirrorService(store: store, policyClient: client);
        final comparison = await service.compare(path);
        expect(comparison.status, RolesMirrorStatus.drifted);
        String wrongFingerprint = '0' * 64;
        if (wrongFingerprint == comparison.basisFingerprint) {
          wrongFingerprint = '1' * 64;
        }
        final outcome = await service.applyPolicy(
          path,
          confirmed: true,
          basisRevision: comparison.basisRevision,
          basisFingerprint: wrongFingerprint,
        );
        expect(outcome.status, ProjectPolicyApplyStatus.notAuthorized);
        expect(client.applyCalls, 0);
      },
    );

    test(
      '(c2) stale basis: fingerprint matches, revision does not -> refused',
      () async {
        final store = MemoryProjectFileStore({
          path: jsonEncode(rolesDoc(grants: driftedGrants())),
        });
        final client = CountingPolicyClient(defaultRoleFeatureGrants());
        final service = RolesMirrorService(store: store, policyClient: client);
        final comparison = await service.compare(path);
        expect(comparison.status, RolesMirrorStatus.drifted);
        final outcome = await service.applyPolicy(
          path,
          confirmed: true,
          basisRevision: comparison.basisRevision + 1,
          basisFingerprint: comparison.basisFingerprint,
        );
        expect(outcome.status, ProjectPolicyApplyStatus.notAuthorized);
        expect(client.applyCalls, 0);
      },
    );

    test(
      '(c3) file swapped between compare and apply -> stale refusal, no write',
      () async {
        final inner = MemoryProjectFileStore({
          path: jsonEncode(rolesDoc(grants: driftedGrants())),
        });
        final client = CountingPolicyClient(defaultRoleFeatureGrants());
        // applyPolicy reads: 1=preliminary parse, 2=compare(), 3=basis
        // re-read. Swap to a same-revision different-grants file right
        // after the compare read, so only the CURRENT re-read differs
        // from the reviewed basis.
        final evil = defaultGrants()..['guest'] = ['comment', 'open'];
        final store = MutatingStore(
          inner,
          path,
          jsonEncode(rolesDoc(grants: evil)),
          2,
        );
        final service = RolesMirrorService(store: store, policyClient: client);
        final comparison = await service.compare(path);
        expect(comparison.status, RolesMirrorStatus.drifted);
        store.reads = 0;
        final outcome = await service.applyPolicy(
          path,
          confirmed: true,
          basisRevision: comparison.basisRevision,
          basisFingerprint: comparison.basisFingerprint,
        );
        expect(outcome.status, ProjectPolicyApplyStatus.notAuthorized);
        expect(outcome.reason, contains('stale'));
        expect(client.applyCalls, 0);
      },
    );

    test(
      '(d) legitimate path: compare -> supply its basis -> applied',
      () async {
        final store = MemoryProjectFileStore({
          path: jsonEncode(rolesDoc(grants: driftedGrants())),
        });
        final client = CountingPolicyClient(defaultRoleFeatureGrants());
        final service = RolesMirrorService(store: store, policyClient: client);
        final comparison = await service.compare(path);
        expect(comparison.status, RolesMirrorStatus.drifted);
        expect(
          RegExp(r'^[0-9a-f]{64}$').hasMatch(comparison.basisFingerprint),
          isTrue,
        );
        final outcome = await service.applyPolicy(
          path,
          confirmed: true,
          basisRevision: comparison.basisRevision,
          basisFingerprint: comparison.basisFingerprint,
        );
        expect(outcome.status, ProjectPolicyApplyStatus.applied);
        expect(client.applyCalls, 1);
      },
    );

    test(
      'dry-run surface: unconfirmed apply carries the compare detail',
      () async {
        final store = MemoryProjectFileStore({
          path: jsonEncode(rolesDoc(grants: driftedGrants())),
        });
        final client = CountingPolicyClient(defaultRoleFeatureGrants());
        final service = RolesMirrorService(store: store, policyClient: client);
        final comparison = await service.compare(path);
        expect(comparison.status, RolesMirrorStatus.drifted);
        final outcome = await service.applyPolicy(path);
        expect(outcome.status, ProjectPolicyApplyStatus.notAuthorized);
        // The reviewer must see WHAT they are confirming: the pending
        // diff detail and the basis to hand back on confirm.
        expect(outcome.reason, contains('viewer'));
        expect(outcome.reason, contains('edit'));
        expect(outcome.reason, contains('basisFingerprint'));
        expect(outcome.reason, contains(comparison.basisFingerprint));
        expect(outcome.reason, contains('basisRevision'));
        expect(client.applyCalls, 0);
      },
    );

    test(
      'dry-run surface: in-sync unconfirmed apply still shows the basis',
      () async {
        final store = MemoryProjectFileStore({path: jsonEncode(rolesDoc())});
        final client = CountingPolicyClient(defaultRoleFeatureGrants());
        final service = RolesMirrorService(store: store, policyClient: client);
        final comparison = await service.compare(path);
        expect(comparison.status, RolesMirrorStatus.inSync);
        final outcome = await service.applyPolicy(path);
        expect(outcome.status, ProjectPolicyApplyStatus.notAuthorized);
        expect(outcome.reason, contains(comparison.basisFingerprint));
        expect(client.applyCalls, 0);
      },
    );
  });
}
