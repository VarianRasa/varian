import 'package:flutter_test/flutter_test.dart';
import 'package:varian/features/governance/domain/team_administration.dart';
import 'package:varian/features/governance/domain/workspace_policy_engine.dart';
import 'package:varian/features/project_files/domain/feature_registry.dart';

void main() {
  final now = DateTime.utc(2026, 12, 11);

  WorkspaceMembership member(WorkspaceRole role, {DateTime? expiresAt}) =>
      WorkspaceMembership(
        userId: 'user',
        workspaceId: 'workspace',
        role: role,
        joinedAt: now,
        expiresAt: expiresAt,
      );

  group('FeatureKey registry', () {
    test('every registered key maps to exactly one action', () {
      for (final key in FeatureKey.all) {
        expect(FeatureKey.isRegistered(key), isTrue, reason: key);
        expect(FeatureKey.actionFor(key), isNotNull, reason: key);
      }
      expect(FeatureKey.all, hasLength(WorkspaceAction.values.length));
    });

    test('unregistered key is denied by name and never guessed', () {
      const engine = WorkspacePolicyEngine();
      final decision = canFeature(
        engine,
        feature: 'flyToMoon',
        membership: member(WorkspaceRole.owner),
        now: now,
      );
      expect(decision.allowed, isFalse);
      expect(decision.reason, contains('flyToMoon'));
    });
  });

  group('can(feature) parity with WorkspaceAction decisions', () {
    const engine = WorkspacePolicyEngine();

    test('edit gate: editor allowed, viewer/guest denied', () {
      expect(
        canFeature(
          engine,
          feature: FeatureKey.edit,
          membership: member(WorkspaceRole.editor),
          now: now,
        ).allowed,
        isTrue,
      );
      expect(
        canFeature(
          engine,
          feature: FeatureKey.edit,
          membership: member(WorkspaceRole.viewer),
          now: now,
        ).allowed,
        isFalse,
      );
      expect(
        canFeature(
          engine,
          feature: FeatureKey.edit,
          membership: member(WorkspaceRole.guest),
          now: now,
        ).allowed,
        isFalse,
      );
    });

    test('expired membership still precedes the feature check', () {
      final expired = member(
        WorkspaceRole.owner,
        expiresAt: now.subtract(const Duration(days: 1)),
      );
      final decision = canFeature(
        engine,
        feature: FeatureKey.edit,
        membership: expired,
        now: now,
      );
      expect(decision.allowed, isFalse);
      expect(decision.reason, contains('expired'));
    });

    test('legal hold still precedes destructive feature checks', () {
      final hold = LegalHold(
        id: 'hold',
        workspaceId: 'workspace',
        matter: 'matter',
        createdBy: 'owner',
        projectIds: ['project'],
        createdAt: now,
      );
      final gated = WorkspacePolicyEngine(legalHolds: [hold]);
      final decision = canFeature(
        gated,
        feature: FeatureKey.deleteData,
        membership: member(WorkspaceRole.owner),
        now: now,
        projectId: 'project',
      );
      expect(decision.allowed, isFalse);
      expect(decision.reason, contains('Legal hold'));
    });

    test('admin cannot transfer when policy disables it (engine owns it)', () {
      final disabled = WorkspacePolicyEngine(
        teamPolicy: const TeamAdministrationPolicy(allowProjectTransfer: false),
      );
      final decision = canFeature(
        disabled,
        feature: FeatureKey.transferProject,
        membership: member(WorkspaceRole.admin),
        now: now,
        targetWorkspaceExists: true,
      );
      expect(decision.allowed, isFalse);
    });
  });

  group('default role grants projection (mirror only)', () {
    test('guest is read-only minimal; admin lacks nothing owner-only '
        'beyond engine-flagged transfer', () {
      final grants = defaultRoleFeatureGrants();
      expect(grants[WorkspaceRole.guest], {FeatureKey.open});
      expect(grants[WorkspaceRole.admin], contains(FeatureKey.enablePlugin));
      expect(grants[WorkspaceRole.owner], containsAll(FeatureKey.all));
      expect(grants[WorkspaceRole.viewer], isNot(contains(FeatureKey.edit)));
    });

    test('role rank ladder has exactly one source and expected order', () {
      expect(workspaceRoleRank(WorkspaceRole.guest), 0);
      expect(workspaceRoleRank(WorkspaceRole.viewer), 1);
      expect(workspaceRoleRank(WorkspaceRole.commenter), 2);
      expect(workspaceRoleRank(WorkspaceRole.editor), 3);
      expect(workspaceRoleRank(WorkspaceRole.admin), 4);
      expect(workspaceRoleRank(WorkspaceRole.owner), 5);
    });
  });
}
