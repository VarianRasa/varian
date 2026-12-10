import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:varian/features/governance/domain/team_administration.dart';
import 'package:varian/features/project_files/data/project_file_store.dart';
import 'package:varian/features/project_files/data/project_policy_client.dart';
import 'package:varian/features/project_files/domain/feature_registry.dart';
import 'package:varian/features/project_files/domain/project_file_models.dart';
import 'package:varian/features/project_files/domain/roles_mirror_service.dart';
import 'package:varian/features/project_files/domain/strict_project_file_parser.dart';

Map<String, dynamic> rolesDoc({
  Map<String, List<String>>? grants,
  String scope = 'project',
}) => {
  'schemaVersion': 1,
  'scope': scope,
  'subjectId': 'proj-1',
  'revision': 1,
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

  group('StrictProjectFileParser roles.json', () {
    test('valid roles file parses with built-in roles only', () {
      final result = StrictProjectFileParser.parseRoles(jsonEncode(rolesDoc()));
      expect(result.isValid, isTrue);
      expect(
        result.envelope!.value.grantsByRole.keys,
        containsAll(<String>['owner', 'guest']),
      );
    });

    test('custom free-form role name is rejected (v1 built-ins only)', () {
      final doc = rolesDoc(
        grants: {
          ...defaultGrants(),
          'superuser': ['open'],
        },
      );
      final result = StrictProjectFileParser.parseRoles(jsonEncode(doc));
      expect(result.rejection?.kind, ProjectFileRejectionKind.unknownValueKey);
    });

    test('unknown feature key inside a role is rejected', () {
      final doc = rolesDoc(
        grants: {
          ...defaultGrants(),
          'viewer': ['open', 'teleport'],
        },
      );
      final result = StrictProjectFileParser.parseRoles(jsonEncode(doc));
      expect(result.rejection?.kind, ProjectFileRejectionKind.unknownValueKey);
    });

    test('membership-shaped fields are rejected as secretMotif/unknown', () {
      final doc = jsonDecode(jsonEncode(rolesDoc())) as Map<String, dynamic>;
      final value = (doc['value'] as Map).cast<String, dynamic>();
      value['members'] = ['a@b.c'];
      final result = StrictProjectFileParser.parseRoles(jsonEncode(doc));
      expect(result.isValid, isFalse);
    });
  });

  group('RolesMirrorService (cermin-baca)', () {
    test('matching file vs server projection reports inSync', () async {
      final store = MemoryProjectFileStore({path: jsonEncode(rolesDoc())});
      final service = RolesMirrorService(
        store: store,
        policyClient: const StubProjectPolicyClient(),
      );
      final comparison = await service.compare(path);
      expect(comparison.status, RolesMirrorStatus.inSync);
      expect(comparison.exitCode, successRolesExitCode);
    });

    test('drifted file vs projection is named, never applied', () async {
      final drifted = defaultGrants()..['viewer'] = ['open', 'edit'];
      final store = MemoryProjectFileStore({
        path: jsonEncode(rolesDoc(grants: drifted)),
      });
      final service = RolesMirrorService(
        store: store,
        policyClient: const StubProjectPolicyClient(),
      );
      final comparison = await service.compare(path);
      expect(comparison.status, RolesMirrorStatus.drifted);
      expect(comparison.detail, contains('viewer'));
      expect(comparison.detail, contains('edit'));
    });

    test('apply-policy always stops at named notAuthorized stub', () async {
      final store = MemoryProjectFileStore({path: jsonEncode(rolesDoc())});
      final service = RolesMirrorService(
        store: store,
        policyClient: const StubProjectPolicyClient(),
      );
      final outcome = await service.applyPolicy(path);
      expect(outcome.status, ProjectPolicyApplyStatus.notAuthorized);
      expect(outcome.exitCode, notAuthorizedExitCodeLocal);
      expect(outcome.reason, contains('RpcNotDeployed'));
    });
  });

  group('StubProjectPolicyClient', () {
    test(
      'projection reads back default grants; apply refuses by name',
      () async {
        const client = StubProjectPolicyClient();
        final projection = await client.fetchServerGrants('proj-1');
        expect(projection[WorkspaceRole.guest], {FeatureKey.open});
        final apply = await client.applyGrants('proj-1', projection);
        expect(apply.status, ProjectPolicyApplyStatus.notAuthorized);
        expect(apply.reason, contains('notAuthorized'));
      },
    );
  });
}
