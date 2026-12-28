import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/data/remote/supabase_storage_path_resolver.dart';
import 'package:varian/domain/models/design_tokens.dart';
import 'package:varian/domain/models/workspace_design_system.dart';
import 'package:varian/features/canvas/state/workspace_studio_provider.dart';
import 'package:varian/features/components/data/design_system_repository.dart';
import 'package:varian/features/components/state/design_system_provider.dart';

class _FakeRemoteGateway implements DesignSystemRemoteGateway {
  @override
  bool isAuthenticated;

  @override
  String? currentUserId;

  bool throwTransientOffline = false;
  bool throwAccessDenied = false;

  final Map<String, WorkspaceDesignSystem> remoteSystems = {};
  final Map<String, List<String>> remoteLinks = {};

  _FakeRemoteGateway({
    this.isAuthenticated = true,
    this.currentUserId = 'user-1',
  });

  @override
  Future<List<WorkspaceDesignSystem>> listAccessible() async {
    if (throwAccessDenied) {
      throw const DesignSystemAccessException(
        code: '42501',
        message: 'Access denied',
      );
    }
    if (throwTransientOffline) {
      throw Exception('Network unreachable');
    }
    return remoteSystems.values.toList(growable: false);
  }

  @override
  Future<WorkspaceDesignSystem> upsertDesignSystem(
    WorkspaceDesignSystem system, {
    int? expectedVersion,
  }) async {
    if (throwAccessDenied) {
      throw const DesignSystemAccessException(
        code: '42501',
        message: 'Access denied',
      );
    }
    if (throwTransientOffline) {
      throw Exception('Network unreachable');
    }
    final existing = remoteSystems[system.id];
    if (existing != null) {
      if (expectedVersion == null || existing.version != expectedVersion) {
        throw DesignSystemVersionConflictException(
          designSystemId: system.id,
          expectedVersion: expectedVersion,
          currentVersion: existing.version,
          message:
              'Version conflict: expected $expectedVersion, got ${existing.version}',
        );
      }
      final next = system.copyWith(
        version: existing.version + 1,
        updatedAt: DateTime.utc(2026, 12, 28, 12, existing.version + 1),
      );
      remoteSystems[system.id] = next;
      return next;
    }
    if (expectedVersion != null && expectedVersion != 0) {
      throw DesignSystemVersionConflictException(
        designSystemId: system.id,
        expectedVersion: expectedVersion,
        currentVersion: null,
        message: 'Missing design system for expected version $expectedVersion',
      );
    }
    final created = system.copyWith(
      version: 1,
      updatedAt: DateTime.utc(2026, 12, 28, 12, 0),
    );
    remoteSystems[system.id] = created;
    return created;
  }

  @override
  Future<void> linkToProject({
    required String projectId,
    required String designSystemId,
  }) async {
    if (throwTransientOffline) throw Exception('Offline');
    final list = remoteLinks.putIfAbsent(projectId, () => <String>[]);
    if (!list.contains(designSystemId)) list.add(designSystemId);
  }

  @override
  Future<void> unlinkFromProject({
    required String projectId,
    required String designSystemId,
  }) async {
    if (throwTransientOffline) throw Exception('Offline');
    remoteLinks[projectId]?.remove(designSystemId);
  }

  @override
  Future<List<String>> listLinkedDesignSystemIds(String projectId) async {
    if (throwTransientOffline) throw Exception('Offline');
    return List<String>.unmodifiable(remoteLinks[projectId] ?? const []);
  }
}

void main() {
  final t0 = DateTime.utc(2026, 12, 28, 9, 0, 0);
  const dsUuid = '550e8400-e29b-41d4-a716-446655440000';

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('DesignSystemRepository', () {
    test('supports guest local round-trip without throwing', () async {
      final repo = DesignSystemRepository(
        remoteGateway: _FakeRemoteGateway(
          isAuthenticated: false,
          currentUserId: null,
        ),
      );

      expect(repo.isAuthenticated, isFalse);
      expect(repo.statusNotice, DesignSystemRepository.guestSyncNotice);
      expect(await repo.listAccessible(), isEmpty);

      final draft = WorkspaceDesignSystem(
        id: dsUuid,
        ownerId: 'guest',
        name: 'Guest System',
        tokens: DesignTokenSet(
          entries: {
            'brand.accent': DesignToken(
              id: 'brand.accent',
              name: 'brand.accent',
              type: DesignTokenType.color,
              value: '#2563EB',
              updatedAt: t0,
            ),
          },
        ),
        updatedAt: t0,
      );

      final published = await repo.publish(draft);
      expect(published.syncStatus, DesignSystemSyncStatus.localOnlyGuest);
      expect(published.notice, DesignSystemRepository.guestSyncNotice);
      expect(published.designSystem.version, 1);

      final listed = await repo.listAccessible();
      expect(listed, hasLength(1));
      expect(listed.single.name, 'Guest System');
      expect(listed.single.tokens['brand.accent']?.value, '#2563EB');

      await repo.linkToProject('proj-1', dsUuid);
      expect(await repo.listLinkedDesignSystemIds('proj-1'), [dsUuid]);

      await repo.unlinkFromProject('proj-1', dsUuid);
      expect(await repo.listLinkedDesignSystemIds('proj-1'), isEmpty);
    });

    test(
      'syncs authenticated publish to remote, mirrors cache, and falls back offline',
      () async {
        final remote = _FakeRemoteGateway(
          isAuthenticated: true,
          currentUserId: 'user-42',
        );
        final repo = DesignSystemRepository(remoteGateway: remote);

        final v1 = await repo.publish(
          WorkspaceDesignSystem(
            id: dsUuid,
            ownerId: 'user-42',
            name: 'Team System',
            updatedAt: t0,
          ),
        );
        expect(v1.syncStatus, DesignSystemSyncStatus.synced);
        expect(v1.designSystem.version, 1);
        expect(remote.remoteSystems[dsUuid]?.version, 1);

        // Go offline -> listAccessible falls back cleanly to local mirror.
        remote.throwTransientOffline = true;
        final cached = await repo.listAccessible();
        expect(cached, hasLength(1));
        expect(cached.single.id, dsUuid);

        // Publish while offline falls back cleanly with localOnlyOffline status.
        final offlineSave = await repo.publish(
          v1.designSystem.copyWith(name: 'Team System Offline Edit'),
          expectedVersion: 1,
        );
        expect(offlineSave.syncStatus, DesignSystemSyncStatus.localOnlyOffline);
        expect(offlineSave.designSystem.version, 2);
      },
    );

    test(
      'propagates optimistic version conflicts instead of swallowing them',
      () async {
        final remote = _FakeRemoteGateway(
          isAuthenticated: true,
          currentUserId: 'user-42',
        );
        final repo = DesignSystemRepository(remoteGateway: remote);

        final v1 = await repo.publish(
          WorkspaceDesignSystem(
            id: dsUuid,
            ownerId: 'user-42',
            name: 'Core DS',
            updatedAt: t0,
          ),
        );
        expect(v1.designSystem.version, 1);

        final v2 = await repo.publish(
          v1.designSystem.copyWith(name: 'Core DS v2'),
          expectedVersion: 1,
        );
        expect(v2.designSystem.version, 2);

        // Stale expectedVersion=1 must throw DesignSystemVersionConflictException.
        await expectLater(
          () => repo.publish(
            v1.designSystem.copyWith(name: 'Stale Write'),
            expectedVersion: 1,
          ),
          throwsA(isA<DesignSystemVersionConflictException>()),
        );
      },
    );

    test('rejects invalid names and payloads exceeding 2 MiB', () async {
      final repo = DesignSystemRepository();

      await expectLater(
        () => repo.publish(
          WorkspaceDesignSystem(
            id: dsUuid,
            ownerId: 'guest',
            name: '   ',
            updatedAt: t0,
          ),
        ),
        throwsArgumentError,
      );

      final hugeValue = 'x' * (WorkspaceDesignSystem.maxPayloadBytes + 1024);
      await expectLater(
        () => repo.publish(
          WorkspaceDesignSystem(
            id: dsUuid,
            ownerId: 'guest',
            name: 'Too Large',
            tokens: DesignTokenSet(
              entries: {
                'huge': DesignToken(
                  id: 'huge',
                  name: 'huge',
                  type: DesignTokenType.string,
                  value: hugeValue,
                  updatedAt: t0,
                ),
              },
            ),
            updatedAt: t0,
          ),
        ),
        throwsArgumentError,
      );
    });

    test('checkUpdates reports newer versions in subscription order', () async {
      final remote = _FakeRemoteGateway();
      const dsA = '550e8400-e29b-41d4-a716-446655440001';
      const dsB = '550e8400-e29b-41d4-a716-446655440002';
      remote.remoteSystems[dsA] = WorkspaceDesignSystem(
        id: dsA,
        ownerId: 'user-1',
        name: 'System A',
        version: 4,
        updatedAt: t0,
      );
      remote.remoteSystems[dsB] = WorkspaceDesignSystem(
        id: dsB,
        ownerId: 'user-1',
        name: 'System B',
        version: 2,
        updatedAt: t0,
      );

      final repo = DesignSystemRepository(remoteGateway: remote);
      final updates = await repo.checkUpdates([
        DesignSystemSubscription(
          designSystemId: dsB,
          name: 'System B',
          syncedVersion: 2,
          syncedAt: t0,
        ),
        DesignSystemSubscription(
          designSystemId: dsA,
          name: 'System A',
          syncedVersion: 3,
          syncedAt: t0,
        ),
      ]);

      expect(updates, hasLength(1));
      expect(updates.single.designSystemId, dsA);
      expect(updates.single.syncedVersion, 3);
      expect(updates.single.latestVersion, 4);
      expect(updates.single.hasUpdate, isTrue);
    });
  });

  group('Riverpod design system providers', () {
    test(
      'activeBrandKitProvider falls back to deck theme and respects loaded/selected kit',
      () async {
        final remote = _FakeRemoteGateway(
          isAuthenticated: false,
          currentUserId: null,
        );
        final repo = DesignSystemRepository(remoteGateway: remote);

        final container = ProviderContainer(
          overrides: [designSystemRepositoryProvider.overrideWithValue(repo)],
        );
        addTearDown(container.dispose);

        // Default falls back to WorkspaceDeckTheme.midnight starter kit.
        expect(
          container.read(activeBrandKitProvider).id,
          WorkspaceBrandKit.starterIdForDeckTheme(WorkspaceDeckTheme.midnight),
        );

        container.read(workspaceDeckThemeProvider.notifier).state =
            WorkspaceDeckTheme.coral;
        expect(
          container.read(activeBrandKitProvider).id,
          WorkspaceBrandKit.starterIdForDeckTheme(WorkspaceDeckTheme.coral),
        );

        // Publish a custom kit into workspaceDesignSystemsProvider.
        final customKit = WorkspaceBrandKit(
          id: 'kit-custom',
          name: 'Custom Brand',
          paletteArgb: const {'accent': 0xFF123456},
          updatedAt: t0,
        );
        await container
            .read(workspaceDesignSystemsProvider.notifier)
            .publish(
              WorkspaceDesignSystem(
                id: dsUuid,
                ownerId: 'guest',
                name: 'Custom DS',
                brandKits: [customKit],
                activeBrandKitId: 'kit-custom',
                updatedAt: t0,
              ),
            );

        expect(container.read(activeBrandKitProvider).id, 'kit-custom');

        // Explicit starter selection overrides default active kit.
        container.read(selectedBrandKitIdProvider.notifier).state = 'paper';
        expect(
          container.read(activeBrandKitProvider).id,
          WorkspaceBrandKit.starterIdForDeckTheme(WorkspaceDeckTheme.paper),
        );
      },
    );
  });

  group('SupabaseStoragePathResolver design-systems namespace', () {
    test(
      'resolves design-systems/<uuid>/... paths without weakening project guards',
      () async {
        var signedPaths = <String>[];
        final resolver = SupabaseStoragePathResolver(
          currentUserId: () => 'user-1',
          signedUrlLoader:
              ({
                required bucket,
                required path,
                required expiresIn,
                expectedUserId,
              }) async {
                signedPaths.add('$bucket:$path');
                return 'https://storage.example.test/signed/$path';
              },
        );
        addTearDown(resolver.dispose);

        const validPath =
            'design-systems/550e8400-e29b-41d4-a716-446655440000/logos/mark.png';
        final ref = StorageAssetReference.parse(
          bucket: 'assets',
          path: validPath,
          projectId: 'project-1',
        );
        expect(ref.isDesignSystemAsset, isTrue);
        expect(ref.designSystemId, '550e8400-e29b-41d4-a716-446655440000');

        final resolved = await resolver.resolve(
          projectId: 'project-1',
          source: validPath,
          expectedUserId: 'user-1',
        );
        expect(resolved?.isPrivateStorage, isTrue);
        expect(resolved?.uri, 'https://storage.example.test/signed/$validPath');
        expect(signedPaths, ['assets:$validPath']);

        // Invalid design-systems paths and foreign project paths are rejected.
        for (final invalid in [
          'design-systems/not-a-uuid/logos/mark.png',
          'design-systems/550e8400-e29b-41d4-a716-446655440000',
          'design-systems/550e8400-e29b-41d4-a716-446655440000/../secret.png',
          'project-2/library/object.png',
        ]) {
          expect(
            StorageAssetReference.tryParse(
              bucket: 'assets',
              path: invalid,
              projectId: 'project-1',
            ),
            isNull,
            reason: 'Should reject $invalid',
          );
        }

        // Optional allowedDesignSystemIds fence blocks unsubscribed design systems.
        expect(
          StorageAssetReference.tryParse(
            bucket: 'assets',
            path: validPath,
            projectId: 'project-1',
            allowedDesignSystemIds: const {
              '11111111-1111-4111-8111-111111111111',
            },
          ),
          isNull,
        );
      },
    );
  });
}
