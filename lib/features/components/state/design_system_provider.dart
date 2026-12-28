import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/remote/supabase_service.dart';
import '../../../domain/models/workspace_design_system.dart';
import '../../auth/state/auth_provider.dart';
import '../../canvas/state/autosave_controller.dart';
import '../../canvas/state/workspace_studio_provider.dart';
import '../data/design_system_repository.dart';

/// Root repository provider for Workspace Design Systems (Supabase + local
/// offline/guest cache fallback).
final designSystemRepositoryProvider = Provider<DesignSystemRepository>((ref) {
  final client = ref.watch(supabaseClientProvider);
  // React to auth transitions so account-scoped caches and auth status refresh.
  ref.watch(authUserProvider);
  return DesignSystemRepository(
    remoteGateway: SupabaseDesignSystemRemoteGateway(client),
    localStorageService: ref.watch(localStorageServiceProvider),
  );
});

/// Optional explicitly selected Brand Kit ID across studios (Canvas, Decks,
/// Atelier, Dev Studio). When `null`, [activeBrandKitProvider] falls back to
/// the active loaded design system's Brand Kit or the current
/// [workspaceDeckThemeProvider] starter kit.
final selectedBrandKitIdProvider = StateProvider<String?>((ref) => null);

/// Loads and mutates accessible [WorkspaceDesignSystem]s for the current user
/// (or guest local workspace).
final workspaceDesignSystemsProvider =
    StateNotifierProvider<
      WorkspaceDesignSystemsNotifier,
      AsyncValue<List<WorkspaceDesignSystem>>
    >((ref) {
      final repository = ref.watch(designSystemRepositoryProvider);
      final notifier = WorkspaceDesignSystemsNotifier(repository);
      unawaited(notifier.refresh());
      return notifier;
    });

class WorkspaceDesignSystemsNotifier
    extends StateNotifier<AsyncValue<List<WorkspaceDesignSystem>>> {
  final DesignSystemRepository _repository;
  int _generation = 0;

  WorkspaceDesignSystemsNotifier(this._repository)
    : super(const AsyncValue.loading());

  Future<void> refresh() async {
    final generation = ++_generation;
    try {
      final systems = await _repository.listAccessible();
      if (!mounted || generation != _generation) return;
      state = AsyncValue.data(systems);
    } catch (error, stackTrace) {
      if (!mounted || generation != _generation) return;
      state = AsyncValue.error(error, stackTrace);
    }
  }

  Future<DesignSystemPublishResult> publish(
    WorkspaceDesignSystem system, {
    int? expectedVersion,
  }) async {
    final result = await _repository.publish(
      system,
      expectedVersion: expectedVersion,
    );
    if (!mounted) return result;
    final current = state.valueOrNull ?? const <WorkspaceDesignSystem>[];
    final next = <WorkspaceDesignSystem>[
      result.designSystem,
      for (final item in current)
        if (item.id != result.designSystem.id) item,
    ];
    state = AsyncValue.data(List<WorkspaceDesignSystem>.unmodifiable(next));
    return result;
  }

  Future<void> linkToProject(String projectId, String designSystemId) =>
      _repository.linkToProject(projectId, designSystemId);

  Future<void> unlinkFromProject(String projectId, String designSystemId) =>
      _repository.unlinkFromProject(projectId, designSystemId);

  Future<List<DesignSystemUpdateAvailability>> checkUpdates(
    List<DesignSystemSubscription> subscriptions,
  ) => _repository.checkUpdates(subscriptions);
}

/// Active [WorkspaceBrandKit] consumed by Canvas tokens, Decks theme picker,
/// Atelier variables, and Dev Studio token export.
///
/// Precedence:
/// 1. Explicit [selectedBrandKitIdProvider] matching a kit in loaded
///    [workspaceDesignSystemsProvider] or a built-in starter kit.
/// 2. First loaded [WorkspaceDesignSystem.activeBrandKit].
/// 3. Built-in starter kit matching [workspaceDeckThemeProvider].
final activeBrandKitProvider = Provider<WorkspaceBrandKit>((ref) {
  final selectedId = ref.watch(selectedBrandKitIdProvider)?.trim();
  final systems =
      ref.watch(workspaceDesignSystemsProvider).valueOrNull ??
      const <WorkspaceDesignSystem>[];
  final deckTheme = ref.watch(workspaceDeckThemeProvider);

  if (selectedId != null && selectedId.isNotEmpty) {
    for (final system in systems) {
      for (final kit in system.brandKits) {
        if (kit.id == selectedId) return kit;
      }
    }
    final starter = WorkspaceBrandKit.starterById(selectedId);
    if (starter != null) return starter;
  }

  for (final system in systems) {
    final kit = system.activeBrandKit;
    if (kit != null) return kit;
  }

  return WorkspaceBrandKit.fromDeckTheme(deckTheme);
});
