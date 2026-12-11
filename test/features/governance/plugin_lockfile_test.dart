import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/workspace_governance.dart';
import 'package:varian/features/governance/domain/plugin_lockfile.dart';
import 'package:varian/features/governance/domain/plugin_registry.dart';

PluginManifest manifest({
  String id = 'acme.reviewer',
  String version = '1.0.0',
  List<PluginPermission> permissions = const [PluginPermission.readSelection],
}) => PluginManifest(
  id: id,
  name: 'Reviewer',
  version: version,
  permissions: permissions,
);

PluginRegistry approvedRegistry() {
  final registry = PluginRegistry(clock: () => DateTime.utc(2026, 12, 11));
  registry.register(manifest());
  registry.approve(
    'acme.reviewer',
    permissions: {PluginPermission.readSelection},
  );
  return registry;
}

void main() {
  test('lockfile from an approved registry verifies clean', () {
    final registry = approvedRegistry();
    final lockfile = PluginLockfile.fromRegistrations(registry.registrations);
    expect(lockfile.verify(registry), isEmpty);
    expect(lockfile.entries.single.version, '1.0.0');
    expect(lockfile.entries.single.digest.length, 64);
  });

  test('removed plugin drifts as missing', () {
    final registry = approvedRegistry();
    final lockfile = PluginLockfile.fromRegistrations(registry.registrations);
    final emptied = PluginRegistry(clock: () => DateTime.utc(2026, 12, 11));
    final drift = lockfile.verify(emptied);
    expect(drift.single.kind, 'missing');
    expect(drift.single.pluginId, 'acme.reviewer');
  });

  test('version bump drifts as versionChanged + digestChanged', () {
    final registry = approvedRegistry();
    final lockfile = PluginLockfile.fromRegistrations(registry.registrations);

    final bumped = PluginRegistry(clock: () => DateTime.utc(2026, 12, 11));
    bumped.register(manifest(version: '1.1.0'));
    bumped.approve(
      'acme.reviewer',
      permissions: {PluginPermission.readSelection},
    );
    final kinds = lockfile.verify(bumped).map((d) => d.kind).toSet();
    expect(kinds, containsAll(['versionChanged', 'digestChanged']));
  });

  test('permission change drifts as permissionChanged', () {
    final registry = approvedRegistry();
    final lockfile = PluginLockfile.fromRegistrations(registry.registrations);

    final wider = PluginRegistry(clock: () => DateTime.utc(2026, 12, 11));
    wider.register(
      manifest(
        permissions: const [
          PluginPermission.readSelection,
          PluginPermission.network,
        ],
      ),
    );
    wider.approve(
      'acme.reviewer',
      permissions: {PluginPermission.readSelection, PluginPermission.network},
    );
    final kinds = lockfile.verify(wider).map((d) => d.kind).toSet();
    expect(kinds, contains('permissionChanged'));
  });

  test('enabled but unlocked plugin drifts as unexpected', () {
    final registry = approvedRegistry();
    registry.register(
      (PluginManifest(
        id: 'acme.extra',
        name: 'Extra',
        version: '0.1.0',
        permissions: const [],
      )),
    );
    // Permissionless + compatible registers as enabled.
    final lockfile = PluginLockfile(const []);
    final drift = lockfile.verify(registry);
    expect(drift.map((d) => d.pluginId), contains('acme.extra'));
    expect(
      drift.firstWhere((d) => d.pluginId == 'acme.extra').kind,
      'unexpected',
    );
  });

  test('pendingReview plugin is not drift (not approved yet)', () {
    final registry = PluginRegistry(clock: () => DateTime.utc(2026, 12, 11));
    registry.register(manifest()); // pendingReview (has permissions)
    final lockfile = PluginLockfile(const []);
    expect(lockfile.verify(registry), isEmpty);
  });

  test('lockfile json round-trips and fingerprint is stable', () {
    final registry = approvedRegistry();
    final lockfile = PluginLockfile.fromRegistrations(registry.registrations);
    final restored = PluginLockfile.fromJson(lockfile.toJson());
    expect(restored.fingerprint, lockfile.fingerprint);
    expect(restored.verify(registry), isEmpty);
    expect(restored.entries.single.approvedPermissions, {
      PluginPermission.readSelection,
    });
  });
}
