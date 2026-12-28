import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/component_payload.dart';
import 'package:varian/domain/models/design_tokens.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/workspace_design_system.dart';
import 'package:varian/features/canvas/presentation/widgets/design_token_manager_dialog.dart';
import 'package:varian/features/canvas/state/design_token_provider.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/components/data/design_system_repository.dart';
import 'package:varian/features/components/domain/component_library.dart';
import 'package:varian/features/components/presentation/component_library_dialog.dart';
import 'package:varian/features/components/state/design_system_provider.dart';

import '../../test_app.dart';

class _InMemoryLocalStore implements DesignSystemLocalStore {
  final Map<String, List<WorkspaceDesignSystem>> systemsByScope = {};
  final Map<String, List<String>> linksByScope = {};

  @override
  Future<List<WorkspaceDesignSystem>> loadAll({
    required String scopeKey,
  }) async => List<WorkspaceDesignSystem>.unmodifiable(
    systemsByScope[scopeKey] ?? const [],
  );

  @override
  Future<void> saveAll(
    List<WorkspaceDesignSystem> systems, {
    required String scopeKey,
  }) async {
    systemsByScope[scopeKey] = List<WorkspaceDesignSystem>.unmodifiable(
      systems,
    );
  }

  @override
  Future<void> upsert(
    WorkspaceDesignSystem system, {
    required String scopeKey,
  }) async {
    final existing = systemsByScope[scopeKey] ?? const [];
    systemsByScope[scopeKey] = List<WorkspaceDesignSystem>.unmodifiable([
      system,
      for (final item in existing)
        if (item.id != system.id) item,
    ]);
  }

  @override
  Future<List<String>> loadProjectLinks(
    String projectId, {
    required String scopeKey,
  }) async => List<String>.unmodifiable(
    linksByScope['$scopeKey:$projectId'] ?? const [],
  );

  @override
  Future<void> saveProjectLinks(
    String projectId,
    List<String> designSystemIds, {
    required String scopeKey,
  }) async {
    linksByScope['$scopeKey:$projectId'] = List<String>.unmodifiable(
      designSystemIds,
    );
  }
}

class _FakeRemoteGateway implements DesignSystemRemoteGateway {
  @override
  bool isAuthenticated;

  @override
  String? currentUserId;

  final Map<String, WorkspaceDesignSystem> remoteSystems = {};
  final Map<String, List<String>> remoteLinks = {};

  _FakeRemoteGateway({
    this.isAuthenticated = true,
    this.currentUserId = 'user-1',
    List<WorkspaceDesignSystem> seedSystems = const [],
  }) {
    for (final system in seedSystems) {
      remoteSystems[system.id] = system;
    }
  }

  @override
  Future<List<WorkspaceDesignSystem>> listAccessible() async =>
      remoteSystems.values.toList(growable: false);

  @override
  Future<WorkspaceDesignSystem> upsertDesignSystem(
    WorkspaceDesignSystem system, {
    int? expectedVersion,
  }) async {
    final existing = remoteSystems[system.id];
    final nextVersion = existing == null ? 1 : existing.version + 1;
    final saved = system.copyWith(
      version: nextVersion,
      updatedAt: DateTime.utc(2026, 12, 28, 12, nextVersion),
    );
    remoteSystems[saved.id] = saved;
    return saved;
  }

  @override
  Future<void> linkToProject({
    required String projectId,
    required String designSystemId,
  }) async {
    final list = remoteLinks.putIfAbsent(projectId, () => <String>[]);
    if (!list.contains(designSystemId)) list.add(designSystemId);
  }

  @override
  Future<void> unlinkFromProject({
    required String projectId,
    required String designSystemId,
  }) async {
    remoteLinks[projectId]?.remove(designSystemId);
  }

  @override
  Future<List<String>> listLinkedDesignSystemIds(String projectId) async =>
      List<String>.unmodifiable(remoteLinks[projectId] ?? const []);
}

CanvasNode _masterButton({
  String id = 'master-btn-1',
  String componentId = 'comp-btn',
  String name = 'Team Button',
}) => CanvasNode(
  id: id,
  type: NodeType.component,
  x: 20,
  y: 20,
  width: 160,
  height: 48,
  name: name,
  payload: ComponentPayload(
    masterComponentId: componentId,
    componentName: name,
    description: 'Primary CTA button',
    isMaster: true,
  ),
);

CanvasNode _masterChild({
  String id = 'master-btn-label',
  String parentId = 'master-btn-1',
}) => CanvasNode(
  id: id,
  type: NodeType.text,
  x: 32,
  y: 30,
  width: 120,
  height: 24,
  parentId: parentId,
  payload: TextPayload(text: 'Click me'),
);

WorkspaceDesignSystem _teamSystem({
  String id = '550e8400-e29b-41d4-a716-446655440010',
  String name = 'Acme Design System',
  int version = 2,
  String primaryHex = '#2563EB',
  String secondaryHex = '#10B981',
}) {
  final t = DateTime.utc(2026, 12, 28, 10, 0);
  final master = _masterButton(
    id: 'remote-master-btn',
    componentId: 'acme-button',
    name: 'Acme Button',
  );
  return WorkspaceDesignSystem(
    id: id,
    ownerId: 'user-1',
    sourceProjectId: 'proj-source',
    name: name,
    version: version,
    tokens: DesignTokenSet(
      version: version,
      modes: const ['base', 'dark'],
      entries: {
        'color.primary': DesignToken(
          id: 'color.primary',
          name: 'Primary',
          type: DesignTokenType.color,
          value: primaryHex,
          updatedAt: t,
        ),
        'color.secondary': DesignToken(
          id: 'color.secondary',
          name: 'Secondary',
          type: DesignTokenType.color,
          value: secondaryHex,
          updatedAt: t,
        ),
      },
    ),
    components: ComponentLibrary(
      entries: {
        'acme-button': ComponentLibraryEntry(
          id: 'acme-button',
          sourceNodeId: master.id,
          name: 'Acme Button',
          description: 'Shared CTA button',
          published: true,
          updatedAt: t,
        ),
      },
    ),
    componentMasterSubtrees: {
      'acme-button': [master],
    },
    updatedAt: t,
  );
}

void main() {
  testWidgets(
    'publishes current tokens, brand kit, and master subtrees to Workspace Library',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final gateway = _FakeRemoteGateway(isAuthenticated: true);
      final repo = DesignSystemRepository(
        remoteGateway: gateway,
        localStore: _InMemoryLocalStore(),
      );
      final container = ProviderContainer(
        overrides: [designSystemRepositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(container.dispose);

      container
          .read(designTokenSetProvider.notifier)
          .upsert(
            DesignToken(
              id: 'color.brand',
              name: 'Brand',
              type: DesignTokenType.color,
              value: '#7C3AED',
              updatedAt: DateTime.utc(2026, 12, 28),
            ),
          );

      final master = _masterButton();
      final child = _masterChild(parentId: master.id);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: testApp(
            ComponentLibraryDialog(
              nodes: [master, child],
              projectId: 'proj-current',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey('component-library-tab-team')),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('team-library-publish-name')),
        'Varian Core UI',
      );
      await tester.tap(
        find.byKey(const ValueKey('team-library-publish-button')),
      );
      await tester.pumpAndSettle();

      expect(gateway.remoteSystems.values, hasLength(1));
      final published = gateway.remoteSystems.values.single;
      expect(published.name, 'Varian Core UI');
      expect(published.sourceProjectId, 'proj-current');
      expect(published.tokens['color.brand']?.value, '#7C3AED');
      expect(published.brandKits, isNotEmpty);
      expect(published.activeBrandKitId, isNotNull);
      expect(published.components.entries['comp-btn']?.published, isTrue);
      expect(published.componentMasterSubtrees['comp-btn'], hasLength(2));
      expect(
        find.byKey(const ValueKey('team-library-sync-notice')),
        findsOneWidget,
      );
      expect(find.text('Synced'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('shows guest sync notice when unauthenticated', (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final repo = DesignSystemRepository(
      remoteGateway: _FakeRemoteGateway(
        isAuthenticated: false,
        currentUserId: null,
      ),
      localStore: _InMemoryLocalStore(),
    );
    final container = ProviderContainer(
      overrides: [designSystemRepositoryProvider.overrideWithValue(repo)],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: testApp(
          ComponentLibraryDialog(
            nodes: [_masterButton()],
            projectId: 'proj-guest',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('component-library-tab-team')));
    await tester.pumpAndSettle();

    expect(find.text(DesignSystemRepository.guestSyncNotice), findsOneWidget);
    expect(find.text('Local only'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'links/unlinks team library, pulls updates preserving or resetting overrides, and inserts cached master + instance',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final teamSys = _teamSystem(version: 2);
      final gateway = _FakeRemoteGateway(seedSystems: [teamSys]);
      gateway.remoteLinks['proj-consumer'] = [teamSys.id];
      final repo = DesignSystemRepository(
        remoteGateway: gateway,
        localStore: _InMemoryLocalStore(),
      );
      final container = ProviderContainer(
        overrides: [designSystemRepositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(container.dispose);

      // Seed local tokens: color.primary was edited locally AFTER syncedAt;
      // color.secondary is still at old v1 synced timestamp.
      final syncedAt = DateTime.utc(2026, 12, 28, 9, 0);
      container
          .read(designTokenSetProvider.notifier)
          .setSet(
            DesignTokenSet(
              version: 1,
              entries: {
                'color.primary': DesignToken(
                  id: 'color.primary',
                  name: 'Primary',
                  type: DesignTokenType.color,
                  value: '#FF00AA', // local user override
                  updatedAt: DateTime.utc(2026, 12, 28, 9, 30),
                ),
                'color.secondary': DesignToken(
                  id: 'color.secondary',
                  name: 'Secondary',
                  type: DesignTokenType.color,
                  value: '#64748B', // untouched since v1 sync
                  updatedAt: DateTime.utc(2026, 12, 28, 8, 0),
                ),
              },
            ),
          );

      final initialSub = DesignSystemSubscription(
        designSystemId: teamSys.id,
        name: teamSys.name,
        syncedVersion: 1,
        syncedAt: syncedAt,
      );
      final metadata = <String, dynamic>{
        DesignSystemSubscription.metadataKey:
            DesignSystemSubscription.toMetadataEntry([initialSub]),
      };

      List<DesignSystemSubscription>? lastSubscriptions;
      DesignTokenSet? lastPulledTokens;
      List<CanvasNode>? insertedNodes;

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: testApp(
            ComponentLibraryDialog(
              nodes: const [],
              projectId: 'proj-consumer',
              documentMetadata: metadata,
              onSubscriptionsChanged: (subs) => lastSubscriptions = subs,
              onTokensPulled: (tokens, subs) {
                lastPulledTokens = tokens;
                lastSubscriptions = subs;
              },
              onInsertNodes: (nodes) => insertedNodes = nodes,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey('component-library-tab-team')),
      );
      await tester.pumpAndSettle();

      // Updates available banner shows v1 -> v2.
      expect(
        find.byKey(const ValueKey('team-library-updates-banner')),
        findsOneWidget,
      );
      expect(find.textContaining('v1 -> v2'), findsAtLeastNWidgets(1));

      // Pull Updates with default "Reset local overrides" OFF -> preserves color.primary, updates color.secondary.
      await tester.tap(
        find.byKey(const ValueKey('team-library-pull-updates-button')),
      );
      await tester.pumpAndSettle();

      expect(lastPulledTokens?['color.primary']?.value, '#FF00AA');
      expect(lastPulledTokens?['color.secondary']?.value, '#10B981');
      expect(lastSubscriptions?.single.syncedVersion, 2);
      expect(
        find.byKey(const ValueKey('team-library-updates-banner')),
        findsNothing,
      );

      // Unlink then re-link library.
      await tester.tap(
        find.byKey(ValueKey('team-library-unlink-${teamSys.id}')),
      );
      await tester.pumpAndSettle();
      expect(lastSubscriptions, isEmpty);
      expect(gateway.remoteLinks['proj-consumer'], isEmpty);

      await tester.tap(find.byKey(ValueKey('team-library-link-${teamSys.id}')));
      await tester.pumpAndSettle();
      expect(lastSubscriptions?.single.designSystemId, teamSys.id);
      expect(gateway.remoteLinks['proj-consumer'], contains(teamSys.id));

      // Insert Team Component produces cached master + linked instance with ComponentLibrarySourceRef.
      final insertBtn = find.byKey(
        ValueKey('team-component-insert-${teamSys.id}-acme-button'),
      );
      await tester.ensureVisible(insertBtn);
      await tester.tap(insertBtn);
      await tester.pumpAndSettle();

      expect(insertedNodes, isNotNull);
      expect(insertedNodes, hasLength(2));
      final masterPayload = insertedNodes![0].payload as ComponentPayload;
      final instancePayload = insertedNodes![1].payload as ComponentPayload;
      expect(masterPayload.isMaster, isTrue);
      expect(instancePayload.isMaster, isFalse);
      expect(masterPayload.librarySourceRef?.designSystemId, teamSys.id);
      expect(masterPayload.librarySourceRef?.componentId, 'acme-button');
      expect(instancePayload.librarySourceRef?.syncedVersion, 2);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'resets local overrides when checkbox is enabled and falls back to documentNodesProvider on insert',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final teamSys = _teamSystem(version: 3, primaryHex: '#0EA5E9');
      final repo = DesignSystemRepository(
        remoteGateway: _FakeRemoteGateway(seedSystems: [teamSys]),
        localStore: _InMemoryLocalStore(),
      );
      final container = ProviderContainer(
        overrides: [designSystemRepositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(container.dispose);

      container
          .read(designTokenSetProvider.notifier)
          .upsert(
            DesignToken(
              id: 'color.primary',
              name: 'Primary',
              type: DesignTokenType.color,
              value: '#111111',
              updatedAt: DateTime.utc(2026, 12, 28, 12, 0),
            ),
          );

      final metadata = <String, dynamic>{
        DesignSystemSubscription.metadataKey:
            DesignSystemSubscription.toMetadataEntry([
              DesignSystemSubscription(
                designSystemId: teamSys.id,
                name: teamSys.name,
                syncedVersion: 1,
                syncedAt: DateTime.utc(2026, 12, 28, 8, 0),
              ),
            ]),
      };

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: testApp(
            ComponentLibraryDialog(nodes: const [], documentMetadata: metadata),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey('component-library-tab-team')),
      );
      await tester.pumpAndSettle();

      // Enable "Reset local overrides" checkbox.
      await tester.tap(
        find.byKey(const ValueKey('team-library-reset-overrides-checkbox')),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey('team-library-pull-updates-button')),
      );
      await tester.pumpAndSettle();

      expect(
        container.read(designTokenSetProvider)['color.primary']?.value,
        '#0EA5E9',
      );

      // Insert Team Component without onInsertNodes -> inserts via documentNodesProvider.notifier transaction.
      final insertBtn = find.byKey(
        ValueKey('team-component-insert-${teamSys.id}-acme-button'),
      );
      await tester.ensureVisible(insertBtn);
      await tester.tap(insertBtn);
      await tester.pumpAndSettle();

      final canvasNodes = container.read(documentNodesProvider);
      expect(canvasNodes, hasLength(2));
      expect((canvasNodes[0].payload as ComponentPayload).isMaster, isTrue);
      expect((canvasNodes[1].payload as ComponentPayload).isMaster, isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'DesignTokenManagerDialog shows Team Libraries banner and pulls token updates with 1 click',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final teamSys = _teamSystem(version: 2, primaryHex: '#2563EB');
      final repo = DesignSystemRepository(
        remoteGateway: _FakeRemoteGateway(seedSystems: [teamSys]),
        localStore: _InMemoryLocalStore(),
      );
      final container = ProviderContainer(
        overrides: [designSystemRepositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(container.dispose);

      container
          .read(designTokenSetProvider.notifier)
          .upsert(
            DesignToken(
              id: 'color.primary',
              name: 'Primary',
              type: DesignTokenType.color,
              value: '#94A3B8',
              updatedAt: DateTime.utc(2026, 12, 28, 8, 0),
            ),
          );

      final metadata = <String, dynamic>{
        DesignSystemSubscription.metadataKey:
            DesignSystemSubscription.toMetadataEntry([
              DesignSystemSubscription(
                designSystemId: teamSys.id,
                name: teamSys.name,
                syncedVersion: 1,
                syncedAt: DateTime.utc(2026, 12, 28, 9, 0),
              ),
            ]),
      };

      DesignTokenSet? pulled;
      List<DesignSystemSubscription>? updatedSubs;

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: testApp(
            DesignTokenManagerDialog(
              documentMetadata: metadata,
              onTokensPulled: (tokens, subs) {
                pulled = tokens;
                updatedSubs = subs;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('token-manager-team-updates-banner')),
        findsOneWidget,
      );
      expect(find.textContaining('v1 -> v2'), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey('token-manager-pull-updates-button')),
      );
      await tester.pumpAndSettle();

      expect(
        container.read(designTokenSetProvider)['color.primary']?.value,
        '#2563EB',
      );
      expect(
        container.read(designTokenSetProvider)['color.secondary']?.value,
        '#10B981',
      );
      expect(pulled?['color.primary']?.value, '#2563EB');
      expect(updatedSubs?.single.syncedVersion, 2);
      expect(
        find.byKey(const ValueKey('token-manager-team-updates-banner')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
