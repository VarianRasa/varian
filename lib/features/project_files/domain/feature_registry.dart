import '../../governance/domain/workspace_policy_engine.dart';
import '../../governance/domain/team_administration.dart';

/// Stable feature keys for `can(feature)` (spec §3.4). Each key maps to
/// exactly one [WorkspaceAction] so the existing policy engine remains
/// the Dart-side enforcer; the registry is the data-driven seam the
/// future server grants table mirrors.
abstract final class FeatureKey {
  static const String open = 'open';
  static const String edit = 'edit';
  static const String comment = 'comment';
  static const String inviteGuest = 'inviteGuest';
  static const String transferProject = 'transferProject';
  static const String exportData = 'exportData';
  static const String deleteData = 'deleteData';
  static const String purgeRetention = 'purgeRetention';
  static const String enablePlugin = 'enablePlugin';
  static const String consumeUsage = 'consumeUsage';

  /// All registered keys, in registry order.
  static const List<String> all = <String>[
    open,
    edit,
    comment,
    inviteGuest,
    transferProject,
    exportData,
    deleteData,
    purgeRetention,
    enablePlugin,
    consumeUsage,
  ];

  /// The `WorkspaceAction` a feature key delegates to, or null when the
  /// key is not registered (callers must deny, never guess).
  static WorkspaceAction? actionFor(String key) => switch (key) {
    open => WorkspaceAction.open,
    edit => WorkspaceAction.edit,
    comment => WorkspaceAction.comment,
    inviteGuest => WorkspaceAction.inviteGuest,
    transferProject => WorkspaceAction.transferProject,
    exportData => WorkspaceAction.exportData,
    deleteData => WorkspaceAction.deleteData,
    purgeRetention => WorkspaceAction.purgeRetention,
    enablePlugin => WorkspaceAction.enablePlugin,
    consumeUsage => WorkspaceAction.consumeUsage,
    _ => null,
  };

  static bool isRegistered(String key) => actionFor(key) != null;
}

/// Default role → feature grants for the read-only mirror (spec §3.4,
/// task 9). These mirror the engine's rank decisions today; they are a
/// projection for comparison with `roles.json`, NOT a second enforcer.
/// Server enforcement stays in RLS + the security-definer RPC (task 10,
/// gated). `admin` deliberately lacks `transferProject` grants beyond
/// what policy flags allow — the engine still owns that decision.
Map<WorkspaceRole, Set<String>> defaultRoleFeatureGrants() => {
  WorkspaceRole.owner: {...FeatureKey.all},
  WorkspaceRole.admin: {
    FeatureKey.open,
    FeatureKey.edit,
    FeatureKey.comment,
    FeatureKey.inviteGuest,
    FeatureKey.transferProject,
    FeatureKey.exportData,
    FeatureKey.deleteData,
    FeatureKey.purgeRetention,
    FeatureKey.enablePlugin,
    FeatureKey.consumeUsage,
  },
  WorkspaceRole.editor: {
    FeatureKey.open,
    FeatureKey.edit,
    FeatureKey.comment,
    FeatureKey.consumeUsage,
  },
  WorkspaceRole.commenter: {
    FeatureKey.open,
    FeatureKey.comment,
    FeatureKey.consumeUsage,
  },
  WorkspaceRole.viewer: {FeatureKey.open, FeatureKey.consumeUsage},
  WorkspaceRole.guest: {FeatureKey.open},
};

/// `can(feature)` over the existing engine (spec §3.4, task 8).
///
/// Context checks that are not the role's business — membership expiry,
/// SSO readiness, legal hold — run inside [WorkspacePolicyEngine.decide]
/// *before* any feature check and cannot be overridden by file data.
/// An unregistered feature key is denied by name.
WorkspacePolicyDecision canFeature(
  WorkspacePolicyEngine engine, {
  required String feature,
  required WorkspaceMembership membership,
  required DateTime now,
  String? projectId,
  bool targetWorkspaceExists = true,
}) {
  final action = FeatureKey.actionFor(feature);
  if (action == null) {
    return WorkspacePolicyDecision(
      allowed: false,
      reason: 'Unknown feature key: $feature.',
    );
  }
  return engine.decide(
    action: action,
    membership: membership,
    now: now,
    projectId: projectId,
    targetWorkspaceExists: targetWorkspaceExists,
  );
}
