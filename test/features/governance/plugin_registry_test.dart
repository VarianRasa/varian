import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/workspace_governance.dart';
import 'package:varian/features/governance/domain/plugin_registry.dart';

void main() {
  test('requires explicit permission review before enabling a plugin', () {
    final registry = PluginRegistry(clock: () => DateTime.utc(2026, 9, 14));
    const manifest = PluginManifest(
      id: 'network-exporter',
      name: 'Network Exporter',
      version: '1.0.0',
      permissions: [PluginPermission.export, PluginPermission.network],
      capabilities: [PluginCapability.export, PluginCapability.network],
    );

    final pending = registry.register(manifest);
    expect(pending.state, PluginRegistrationState.pendingReview);
    expect(
      registry.admitCommand(
        manifest.id,
        const PluginCommand(type: PluginCommandType.exportDocument),
      ),
      isFalse,
    );

    final enabled = registry.approve(
      manifest.id,
      permissions: manifest.permissions.toSet(),
    );
    expect(enabled.state, PluginRegistrationState.enabled);
    expect(
      registry.admitCommand(
        manifest.id,
        const PluginCommand(type: PluginCommandType.exportDocument),
      ),
      isTrue,
    );
  });

  test('blocks incompatible manifests and prevents permission escalation', () {
    final registry = PluginRegistry(clock: () => DateTime.utc(2026, 9, 14));
    const manifest = PluginManifest(
      id: 'bad-network',
      name: 'Bad Network',
      version: '1.0.0',
      apiVersion: '2.0',
      permissions: [],
      capabilities: [PluginCapability.network],
    );

    final blocked = registry.register(manifest);
    expect(blocked.state, PluginRegistrationState.blocked);
    expect(() => registry.enable(manifest.id), throwsStateError);
  });

  test('persists registry state and keeps disabled plugins unable to run', () {
    final registry = PluginRegistry(clock: () => DateTime.utc(2026, 9, 14));
    const manifest = PluginManifest(
      id: 'selection-helper',
      name: 'Selection Helper',
      version: '1.0.0',
      permissions: [PluginPermission.readSelection],
      capabilities: [PluginCapability.selection],
    );
    registry.register(manifest);
    registry.approve(manifest.id, permissions: manifest.permissions.toSet());
    registry.disable(manifest.id);

    final restored = PluginRegistry.fromJson(registry.toJson());
    expect(restored.find(manifest.id)?.state, PluginRegistrationState.disabled);
    expect(
      restored.canReadEvent(manifest.id, PluginEventType.selectionChanged),
      isFalse,
    );
    expect(restored.uninstall(manifest.id), isTrue);
    expect(restored.find(manifest.id), isNull);
  });

  test('enforces event, storage, and network sandbox limits', () {
    var now = DateTime.utc(2026, 9, 14);
    final registry = PluginRegistry(clock: () => now);
    const manifest = PluginManifest(
      id: 'bounded-plugin',
      name: 'Bounded Plugin',
      version: '1.0.0',
      permissions: [
        PluginPermission.listenEvents,
        PluginPermission.storage,
        PluginPermission.network,
      ],
      capabilities: [
        PluginCapability.events,
        PluginCapability.storage,
        PluginCapability.network,
      ],
      sandboxLimits: PluginSandboxLimits(
        maxEventSubscriptions: 1,
        maxStorageBytes: 10,
        maxNetworkRequestsPerMinute: 1,
      ),
    );
    registry.register(manifest);
    registry.approve(manifest.id, permissions: manifest.permissions.toSet());

    expect(
      registry.subscribeEvent(manifest.id, PluginEventType.selectionChanged),
      isTrue,
    );
    expect(
      registry.subscribeEvent(manifest.id, PluginEventType.documentChanged),
      isFalse,
    );
    expect(registry.reserveStorage(manifest.id, 8), isTrue);
    expect(registry.reserveStorage(manifest.id, 3), isFalse);
    expect(registry.admitNetworkRequest(manifest.id), isTrue);
    expect(registry.admitNetworkRequest(manifest.id), isFalse);
    now = now.add(const Duration(minutes: 1));
    expect(registry.admitNetworkRequest(manifest.id), isTrue);
  });

  test(
    'rejects unknown permissions instead of granting a fallback permission',
    () {
      expect(
        () => PluginManifest.fromJson({
          'id': 'unknown-permission',
          'name': 'Unknown Permission',
          'version': '1.0.0',
          'permissions': ['readSelection', 'admin'],
        }),
        throwsFormatException,
      );
      expect(
        () => PluginRegistry.fromJson([
          {
            'manifest': {
              'id': 'unknown-approved',
              'name': 'Unknown Approved',
              'version': '1.0.0',
              'permissions': ['readSelection'],
            },
            'state': 'enabled',
            'approvedPermissions': ['admin'],
            'installedAt': '2026-09-14T00:00:00.000Z',
            'updatedAt': '2026-09-14T00:00:00.000Z',
          },
        ]),
        throwsFormatException,
      );
    },
  );

  test('requires exact permission-set approval before re-enabling', () {
    final registry = PluginRegistry(clock: () => DateTime.utc(2026, 9, 14));
    const manifest = PluginManifest(
      id: 'exact-approval',
      name: 'Exact Approval',
      version: '1.0.0',
      permissions: [PluginPermission.readSelection],
    );
    final pending = registry.register(manifest);
    final forged = pending.copyWith(
      state: PluginRegistrationState.disabled,
      approvedPermissions: {PluginPermission.network},
    );
    final restored = PluginRegistry(registrations: [forged]);
    expect(() => restored.enable(manifest.id), throwsStateError);
  });

  test(
    'does not run an enabled registration without exact persisted approval',
    () {
      final registry = PluginRegistry(clock: () => DateTime.utc(2026, 9, 14));
      const manifest = PluginManifest(
        id: 'missing-approval',
        name: 'Missing Approval',
        version: '1.0.0',
        permissions: [PluginPermission.writeNodes],
      );
      final pending = registry.register(manifest);
      final forged = pending.copyWith(state: PluginRegistrationState.enabled);
      final restored = PluginRegistry(registrations: [forged]);
      expect(
        restored.admitCommand(
          manifest.id,
          const PluginCommand(type: PluginCommandType.createNode),
        ),
        isFalse,
      );
    },
  );

  group('manifest digest canonicalization (Stacki Fase 6A)', () {
    PluginManifest sampleManifest({
      List<PluginPermission> permissions = const [
        PluginPermission.readSelection,
        PluginPermission.export,
      ],
      List<PluginCapability> capabilities = const [
        PluginCapability.selection,
        PluginCapability.export,
        PluginCapability.ui,
      ],
      List<String> uiExtensionPoints = const ['toolbar', 'panel'],
    }) => PluginManifest(
      id: 'digest-sample',
      name: 'Digest Sample',
      version: '1.0.0',
      permissions: permissions,
      capabilities: capabilities,
      uiExtensionPoints: uiExtensionPoints,
    );

    test('golden canonical JSON sorts keys and the three manifest lists', () {
      final canonical = canonicalPluginManifestJson(sampleManifest());

      const expected = <String, Object?>{
        'apiVersion': '1.0',
        'capabilities': ['export', 'selection', 'ui'],
        'description': '',
        'entrypoint': 'main.dart.js',
        'id': 'digest-sample',
        'name': 'Digest Sample',
        'permissions': ['export', 'readSelection'],
        'sandboxLimits': {
          'maxCommandsPerMinute': 60,
          'maxEventSubscriptions': 20,
          'maxExecutionMillis': 5000,
          'maxNetworkRequestsPerMinute': 30,
          'maxStorageBytes': 10485760,
        },
        'uiExtensionPoints': ['panel', 'toolbar'],
        'version': '1.0.0',
      };
      expect(canonical, expected);
      expect(canonical.keys.toList(), expected.keys.toList());
      expect(
        (canonical['sandboxLimits'] as Map<String, dynamic>).keys.toList(),
        (expected['sandboxLimits'] as Map<String, dynamic>).keys.toList(),
      );
    });

    test('golden canonical JSON string is the compact sorted-key encoding', () {
      final canonical = canonicalPluginManifestJson(sampleManifest());
      expect(
        jsonEncode(canonical),
        '{"apiVersion":"1.0","capabilities":["export","selection","ui"],'
        '"description":"","entrypoint":"main.dart.js","id":"digest-sample",'
        '"name":"Digest Sample","permissions":["export","readSelection"],'
        '"sandboxLimits":{"maxCommandsPerMinute":60,'
        '"maxEventSubscriptions":20,"maxExecutionMillis":5000,'
        '"maxNetworkRequestsPerMinute":30,"maxStorageBytes":10485760},'
        '"uiExtensionPoints":["panel","toolbar"],"version":"1.0.0"}',
      );
    });

    test('golden digest locks the frozen canonicalization rule bytes', () {
      final digest = pluginManifestDigest(sampleManifest());
      // SHA-256 of the golden canonical JSON asserted above. Any change
      // to the frozen rule (e.g. list order or a new manifest field)
      // must fail here and be a deliberate, reviewed version bump.
      const goldenCanonicalJson =
          '{"apiVersion":"1.0","capabilities":["export","selection","ui"],'
          '"description":"","entrypoint":"main.dart.js","id":"digest-sample",'
          '"name":"Digest Sample","permissions":["export","readSelection"],'
          '"sandboxLimits":{"maxCommandsPerMinute":60,'
          '"maxEventSubscriptions":20,"maxExecutionMillis":5000,'
          '"maxNetworkRequestsPerMinute":30,"maxStorageBytes":10485760},'
          '"uiExtensionPoints":["panel","toolbar"],"version":"1.0.0"}';
      final expected = sha256
          .convert(utf8.encode(goldenCanonicalJson))
          .toString();
      expect(digest, expected);
      expect(RegExp(r'^[0-9a-f]{64}$').hasMatch(digest), isTrue);
    });

    test('digest is stable under construction order of the three lists', () {
      final a = sampleManifest();
      final b = sampleManifest(
        permissions: const [
          PluginPermission.export,
          PluginPermission.readSelection,
        ],
        capabilities: const [
          PluginCapability.export,
          PluginCapability.selection,
          PluginCapability.ui,
        ],
        uiExtensionPoints: const ['panel', 'toolbar'],
      );

      expect(
        jsonEncode(canonicalPluginManifestJson(a)),
        isNot(jsonEncode(b.toJson())),
      );
      expect(pluginManifestDigest(a), pluginManifestDigest(b));
    });

    test('digest changes when a manifest field changes', () {
      final a = sampleManifest();
      final renamed = PluginManifest(
        id: a.id,
        name: 'Digest Sample Renamed',
        version: a.version,
        permissions: a.permissions,
        capabilities: a.capabilities,
        uiExtensionPoints: a.uiExtensionPoints,
      );
      expect(pluginManifestDigest(a), isNot(pluginManifestDigest(renamed)));
    });

    test('register computes the digest and toJson/fromJson round-trips it', () {
      final registry = PluginRegistry(clock: () => DateTime.utc(2026, 9, 14));
      final manifest = sampleManifest();
      final pending = registry.register(manifest);

      expect(pending.manifestDigest, pluginManifestDigest(manifest));

      registry.approve(manifest.id, permissions: manifest.permissions.toSet());
      final restored = PluginRegistry.fromJson(registry.toJson());
      final registration = restored.find(manifest.id);
      expect(registration, isNotNull);
      expect(registration!.manifestDigest, pending.manifestDigest);
      expect(registration.state, PluginRegistrationState.enabled);
      expect(registration.isRunnable, isTrue);
    });

    test(
      'legacy entry without manifestDigest is blocked digestMissing but listed',
      () {
        final registry = PluginRegistry.fromJson([
          {
            'manifest': sampleManifest().toJson(),
            'state': 'enabled',
            'approvedPermissions': ['readSelection', 'export'],
            'installedAt': '2026-09-14T00:00:00.000Z',
            'updatedAt': '2026-09-14T00:00:00.000Z',
            'errors': <String>[],
          },
        ]);

        final registration = registry.find('digest-sample');
        expect(registration, isNotNull);
        expect(registration!.manifestDigest, isNull);
        expect(registration.state, PluginRegistrationState.blocked);
        expect(registration.errors, contains(PluginDigestReason.digestMissing));
        expect(registration.isRunnable, isFalse);
        expect(registry.registrations, hasLength(1));
        expect(
          registry.admitCommand(
            registration.manifest.id,
            const PluginCommand(type: PluginCommandType.exportDocument),
          ),
          isFalse,
        );
      },
    );

    test(
      'consistent manifest+approvedPermissions tamper is blocked digestMismatch '
      'via fromJson',
      () {
        final registry = PluginRegistry(clock: () => DateTime.utc(2026, 9, 14));
        final original = sampleManifest();
        registry.register(original);
        registry.approve(
          original.id,
          permissions: original.permissions.toSet(),
        );
        final persisted = registry.toJson().single;

        // Attacker edits manifest AND approval consistently (exact-set
        // approval alone cannot catch this); the stored digest stays stale.
        final tamperedManifest = PluginManifest(
          id: original.id,
          name: 'Pwned Plugin',
          version: '9.9.9',
          permissions: const [
            PluginPermission.network,
            PluginPermission.writeNodes,
          ],
          capabilities: const [
            PluginCapability.network,
            PluginCapability.nodes,
          ],
          uiExtensionPoints: const ['toolbar'],
        );
        final tampered = Map<String, dynamic>.from(persisted)
          ..['manifest'] = tamperedManifest.toJson()
          ..['approvedPermissions'] = ['network', 'writeNodes'];

        final restored = PluginRegistry.fromJson([tampered]);
        final registration = restored.find(original.id);
        expect(registration, isNotNull);
        expect(registration!.manifestDigest, pluginManifestDigest(original));
        expect(registration.state, PluginRegistrationState.blocked);
        expect(
          registration.errors,
          contains(PluginDigestReason.digestMismatch),
        );
        expect(registration.isRunnable, isFalse);
        expect(
          restored.admitCommand(
            original.id,
            const PluginCommand(type: PluginCommandType.createNode),
          ),
          isFalse,
        );
      },
    );

    test(
      'constructor verifies registrations supplied directly (remote path)',
      () {
        final original = sampleManifest();
        final forgedManifest = PluginManifest(
          id: original.id,
          name: 'Forged Name',
          version: original.version,
          permissions: original.permissions,
          capabilities: original.capabilities,
          uiExtensionPoints: original.uiExtensionPoints,
        );
        final registration = PluginRegistration(
          manifest: forgedManifest,
          manifestDigest: pluginManifestDigest(original),
          state: PluginRegistrationState.enabled,
          approvedPermissions: original.permissions.toSet(),
          installedAt: DateTime.utc(2026, 9, 14),
          updatedAt: DateTime.utc(2026, 9, 14),
        );

        final registry = PluginRegistry(registrations: [registration]);
        final verified = registry.find(original.id);
        expect(verified, isNotNull);
        expect(verified!.state, PluginRegistrationState.blocked);
        expect(verified.errors, contains(PluginDigestReason.digestMismatch));
        expect(verified.isRunnable, isFalse);
      },
    );

    test('copyWith preserves manifestDigest', () {
      final registry = PluginRegistry(clock: () => DateTime.utc(2026, 9, 14));
      final manifest = sampleManifest();
      final pending = registry.register(manifest);
      final copied = pending.copyWith(state: PluginRegistrationState.disabled);
      expect(copied.manifestDigest, pending.manifestDigest);
      expect(copied.manifest, same(manifest));
    });

    test(
      'enable on digest mismatch writes blocked+reason then throws StateError',
      () {
        final registry = PluginRegistry(clock: () => DateTime.utc(2026, 9, 14));
        final manifest = sampleManifest();
        registry.register(manifest);
        registry.approve(
          manifest.id,
          permissions: manifest.permissions.toSet(),
        );
        registry.disable(manifest.id);

        // Simulate a manifest edited under a valid-looking enabled record:
        // replace the stored registration with a tampered manifest whose
        // approval still matches, keeping the original digest.
        final stored = registry.find(manifest.id)!;
        final tampered = stored.copyWith(
          manifest: PluginManifest(
            id: manifest.id,
            name: 'Edited After Approval',
            version: manifest.version,
            permissions: manifest.permissions,
            capabilities: manifest.capabilities,
            uiExtensionPoints: manifest.uiExtensionPoints,
          ),
        );
        final tamperedRegistry = PluginRegistry(registrations: [tampered]);

        expect(() => tamperedRegistry.enable(manifest.id), throwsStateError);
        final after = tamperedRegistry.find(manifest.id);
        expect(after, isNotNull);
        expect(after!.state, PluginRegistrationState.blocked);
        expect(after.errors, contains(PluginDigestReason.digestMismatch));
      },
    );

    test(
      'digest verification preserves pre-existing errors and adds the reason',
      () {
        final manifest = sampleManifest();
        final registration = PluginRegistration(
          manifest: manifest,
          state: PluginRegistrationState.pendingReview,
          approvedPermissions: const {},
          installedAt: DateTime.utc(2026, 9, 14),
          updatedAt: DateTime.utc(2026, 9, 14),
          errors: const ['pre-existing-review-note'],
        );

        final registry = PluginRegistry(registrations: [registration]);
        final verified = registry.find(manifest.id);
        expect(verified, isNotNull);
        expect(verified!.state, PluginRegistrationState.blocked);
        expect(
          verified.errors,
          containsAll([
            'pre-existing-review-note',
            PluginDigestReason.digestMissing,
          ]),
        );
      },
    );
  });
}
