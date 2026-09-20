import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../app/localization/app_localizations.dart';
import '../../../app/supabase_bootstrap.dart';
import '../../../app/theme.dart';
import '../../../app/widgets/forui_primitives.dart';
import '../../../data/local/account_scoped_local_storage.dart';
import '../../../data/local/local_storage_service.dart';
import '../../../data/remote/supabase_service.dart';
import '../../../domain/models/collaboration.dart';
import '../../../domain/models/document.dart';
import '../../../domain/models/design_tokens.dart';
import '../../auth/state/auth_provider.dart';
import '../../canvas/presentation/canvas_screen.dart';
import '../../canvas/state/autosave_controller.dart';
import '../../canvas/state/design_token_provider.dart';
import '../../canvas/state/document_assets_provider.dart';
import '../../canvas/state/document_edges_provider.dart';
import '../../canvas/state/document_nodes_provider.dart';
import '../../canvas/state/open_document_tabs_provider.dart';
import '../../canvas/state/viewport_provider.dart';
import '../../collaboration/state/collaboration_session_provider.dart';
import '../state/home_provider.dart';

/// Owns loading for the canonical `/project/:projectId` route.
///
/// Local metadata and documents are loaded before the editor is built, so a
/// direct route or browser refresh does not depend on an authenticated cloud
/// session. A cloud snapshot is only attempted when a local project is not
/// present and an authenticated client is already available.
class ProjectRouteScreen extends ConsumerStatefulWidget {
  const ProjectRouteScreen({
    required this.projectId,
    this.collaborationRole,
    this.editorBuilder,
    super.key,
  });

  final String projectId;
  final CollaborationRole? collaborationRole;
  final Widget Function(
    String projectId,
    String projectName,
    CollaborationRole? role,
  )?
  editorBuilder;

  @override
  ConsumerState<ProjectRouteScreen> createState() => _ProjectRouteScreenState();
}

class _ProjectRouteScreenState extends ConsumerState<ProjectRouteScreen> {
  LocalProjectMetadata? _metadata;
  String? _loadedCloudAccountId;
  String? _loadingCloudAccountId;
  Object? _loadError;
  bool _loading = true;
  bool _requiresCloudAuth = false;
  int _loadGeneration = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_loadProject());
  }

  @override
  void didUpdateWidget(covariant ProjectRouteScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.projectId != widget.projectId ||
        oldWidget.collaborationRole != widget.collaborationRole) {
      unawaited(_loadProject());
    }
  }

  Future<void> _loadProject() async {
    final generation = ++_loadGeneration;
    final client = ref.read(supabaseClientProvider);
    _loadingCloudAccountId =
        client?.auth.currentUser?.id ??
        client?.auth.currentSession?.user.id ??
        ref.read(authUserProvider).value?.id;
    if (mounted) {
      setState(() {
        _loading = true;
        _loadError = null;
        _metadata = null;
        _loadedCloudAccountId = null;
        _requiresCloudAuth = false;
      });
    }

    try {
      final projectId = widget.projectId.trim();
      if (projectId.isEmpty || _hasUnsafeProjectId(projectId)) {
        throw const _ProjectNotFoundException();
      }
      final storage = ref.read(localStorageServiceProvider);
      final projects = await storage.getProjects();
      var metadata = projects.cast<LocalProjectMetadata?>().firstWhere(
        (project) => project?.id == projectId,
        orElse: () => null,
      );
      if (await storage.requiresAccountScopedCollaborationRejoin(projectId)) {
        throw const _ProjectMembershipRequiredException();
      }
      CanvasDocument? document;
      final localCollaborationProject = metadata?.isCollaborationRoom == true;
      final cloudProject =
          widget.collaborationRole != null || localCollaborationProject;
      if (generation != _loadGeneration) return;
      _requiresCloudAuth = cloudProject;
      String? expectedCloudAccountId;

      if (metadata != null) {
        final authState = ref.read(authUserProvider);
        if (cloudProject && authState.hasValue && authState.value == null) {
          throw const _ProjectAuthRequiredException();
        }
        expectedCloudAccountId = authState.value?.id;
        if (!cloudProject) {
          document = await storage.loadDocument(projectId);
        } else {
          var client = ref.read(supabaseClientProvider);
          if (client == null) {
            await defaultSupabaseBootstrap.ensureReady(explicit: true);
            ref.invalidate(supabaseClientProvider);
            client = ref.read(supabaseClientProvider);
          }
          expectedCloudAccountId ??= client?.auth.currentUser?.id;
          if (client?.auth.currentUser == null) {
            throw const _ProjectAuthRequiredException();
          }
          if (!_cloudAccountIsCurrent(expectedCloudAccountId)) {
            throw const _ProjectAuthRequiredException();
          }
          try {
            document = await _fetchCloudDocument(projectId);
          } catch (_) {
            throw const _ProjectUnavailableException();
          }
          if (!_cloudAccountIsCurrent(expectedCloudAccountId)) {
            throw const _ProjectAuthRequiredException();
          }
          if (document == null) {
            throw const _ProjectUnavailableException();
          }
        }
      } else {
        var client = ref.read(supabaseClientProvider);
        if (widget.collaborationRole != null && client == null) {
          await defaultSupabaseBootstrap.ensureReady(explicit: true);
          ref.invalidate(supabaseClientProvider);
          client = ref.read(supabaseClientProvider);
        }
        expectedCloudAccountId ??= client?.auth.currentUser?.id;
        if (widget.collaborationRole != null &&
            client?.auth.currentUser == null) {
          throw const _ProjectAuthRequiredException();
        }
        if (client?.auth.currentUser != null) {
          if (!_cloudAccountIsCurrent(expectedCloudAccountId)) {
            throw const _ProjectAuthRequiredException();
          }
          try {
            document = await _fetchCloudDocument(projectId);
          } catch (_) {
            throw const _ProjectUnavailableException();
          }
          if (!_cloudAccountIsCurrent(expectedCloudAccountId)) {
            throw const _ProjectAuthRequiredException();
          }
          if (document != null) {
            final now = DateTime.now();
            metadata = LocalProjectMetadata(
              id: projectId,
              name: 'Untitled Project',
              createdAt: now,
              updatedAt: now,
            );
          }
        }
      }

      if (metadata == null) throw const _ProjectNotFoundException();
      final resolvedAuth = ref.read(authUserProvider);
      if (_requiresCloudAuth &&
          (resolvedAuth.hasValue && resolvedAuth.value == null ||
              !_cloudAccountIsCurrent(expectedCloudAccountId))) {
        throw const _ProjectAuthRequiredException();
      }
      if (!mounted || generation != _loadGeneration) return;
      _applyDocument(document);
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _metadata = metadata;
        _loadedCloudAccountId = expectedCloudAccountId;
        _loadingCloudAccountId = null;
        _loading = false;
      });
    } on _ProjectMembershipRequiredException catch (error) {
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _loadError = error;
        _loading = false;
      });
    } on _ProjectAuthRequiredException catch (error) {
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _loadError = error;
        _loading = false;
      });
    } on _ProjectNotFoundException catch (error) {
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _loadError = error;
        _loading = false;
      });
    } on _ProjectUnavailableException catch (error) {
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _loadError = error;
        _loading = false;
      });
    } on LocalStorageException catch (error) {
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _loadError = error;
        _loading = false;
      });
    } catch (_) {
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _loadError = const _ProjectUnavailableException();
        _loading = false;
      });
    }
  }

  bool _cloudAccountIsCurrent(String? expectedAccountId) {
    if (expectedAccountId == null) return false;
    final client = ref.read(supabaseClientProvider);
    final currentAccountId =
        client?.auth.currentUser?.id ?? client?.auth.currentSession?.user.id;
    return currentAccountId == expectedAccountId;
  }

  Future<CanvasDocument?> _fetchCloudDocument(String projectId) async {
    final sync = ref.read(supabaseSyncServiceProvider);
    final snapshot = await sync.fetchDocumentSnapshot(projectId);
    if (snapshot != null) return snapshot;
    return sync.fetchCollaborationSnapshot(projectId);
  }

  void _applyDocument(CanvasDocument? document) {
    final nodes = ref.read(documentNodesProvider.notifier);
    final edges = ref.read(documentEdgesProvider.notifier);
    final assets = ref.read(documentAssetsProvider.notifier);
    final tokens = ref.read(designTokenSetProvider.notifier);
    final viewport = ref.read(viewportProvider.notifier);
    if (document == null) {
      nodes.setNodes(const []);
      edges.setEdges(const []);
      assets.clear();
      tokens.setSet(const DesignTokenSet());
      viewport.reset();
      return;
    }
    nodes.setNodes(document.nodes);
    edges.setEdges(document.edges);
    assets.setManifest(document.assets);
    tokens.setSet(document.tokens);
    viewport.setPosition(document.viewport.x, document.viewport.y);
    viewport.setZoom(document.viewport.zoom);
  }

  Future<void> _createProject(BuildContext context) async {
    try {
      final metadata = await ref
          .read(homeProjectsProvider.notifier)
          .createProject('Untitled Doc');
      if (context.mounted) {
        context.push(_projectPath(metadata.id));
      }
    } catch (_) {
      if (context.mounted) {
        showUiToast(
          context,
          CreativeStudioLocalizations.of(context).projectActionUnavailable,
          variant: UiToastVariant.error,
        );
      }
    }
  }

  Future<void> _selectProject(BuildContext context, OpenDocumentTab tab) async {
    if (!context.mounted) return;
    context.go(_projectPath(tab.projectId));
  }

  Future<void> _closeProject(
    BuildContext context,
    OpenDocumentTab tab,
    OpenDocumentTab? replacement,
    bool active,
  ) async {
    await ref.read(openDocumentTabsProvider.notifier).close(tab.projectId);
    if (!active || !context.mounted) return;
    if (replacement == null) {
      context.go('/');
    } else {
      context.go(_projectPath(replacement.projectId));
    }
  }

  String _projectPath(String projectId, {CollaborationRole? role}) {
    final query = role == null ? null : {'role': role.wireName};
    return Uri(
      path: '/project/${Uri.encodeComponent(projectId)}',
      queryParameters: query,
    ).toString();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<User?>>(authUserProvider, (_, next) {
      if (!_requiresCloudAuth || !next.hasValue) return;
      final observedAccountId = _loadedCloudAccountId ?? _loadingCloudAccountId;
      final accountChanged =
          next.value != null &&
          observedAccountId != null &&
          next.value!.id != observedAccountId;
      if (accountChanged || next.value == null) {
        unawaited(
          ref
              .read(collaborationSessionProvider(widget.projectId).notifier)
              .discardCloudStateOnDispose(),
        );
        ref.invalidate(collaborationSessionProvider(widget.projectId));
        ref.invalidate(autosaveControllerProvider);
        _applyDocument(null);
        if (!mounted) return;
        setState(() {
          _metadata = null;
          _loadedCloudAccountId = null;
          _loadError = const _ProjectAuthRequiredException();
          _loading = false;
        });
        if (accountChanged) {
          unawaited(_loadProject());
        }
      } else if (_loadError is _ProjectAuthRequiredException) {
        unawaited(_loadProject());
      }
    });
    if (_loading) {
      return UiPageScaffold(
        title: Text(CreativeStudioLocalizations.of(context).projectLoading),
        child: const Center(child: UiLoadingState()),
      );
    }

    final error = _loadError;
    if (error != null) {
      final copy = CreativeStudioLocalizations.of(context);
      final notFound = error is _ProjectNotFoundException;
      final authRequired = error is _ProjectAuthRequiredException;
      final membershipRequired = error is _ProjectMembershipRequiredException;
      final title = membershipRequired
          ? copy.projectMembershipRequired
          : authRequired
          ? copy.projectAuthRequired
          : notFound
          ? copy.projectNotFound
          : copy.projectUnavailable;
      return UiPageScaffold(
        title: Text(title),
        child: Center(
          child: UiSurface(
            key: ValueKey(
              membershipRequired
                  ? 'project-route-membership-required'
                  : authRequired
                  ? 'project-route-auth-required'
                  : notFound
                  ? 'project-route-not-found'
                  : 'project-route-error',
            ),
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  membershipRequired || authRequired
                      ? Icons.lock_outline
                      : notFound
                      ? Icons.description_outlined
                      : Icons.cloud_off_outlined,
                  size: 36,
                  color: context.theme.appTokens.danger,
                ),
                const SizedBox(height: 12),
                Text(
                  title,
                  style: context.theme.typography.body.md.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  membershipRequired
                      ? copy.projectMembershipRequiredDescription
                      : authRequired
                      ? copy.projectAuthRequiredDescription
                      : notFound
                      ? copy.projectNotFoundDescription
                      : copy.projectUnavailableDescription,
                  textAlign: TextAlign.center,
                  style: context.theme.typography.body.sm.copyWith(
                    color: context.theme.appTokens.textMuted,
                  ),
                ),
                const SizedBox(height: 18),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    UiButton(
                      onPressed: membershipRequired
                          ? () => context.go('/join')
                          : authRequired
                          ? () => context.go(
                              Uri(
                                path: '/auth',
                                queryParameters: {
                                  'returnTo': _projectPath(
                                    widget.projectId,
                                    role: widget.collaborationRole,
                                  ),
                                },
                              ).toString(),
                            )
                          : _loadProject,
                      prefix: Icon(
                        membershipRequired || authRequired
                            ? Icons.login_outlined
                            : Icons.refresh_outlined,
                      ),
                      child: Text(
                        membershipRequired
                            ? copy.projectRejoinAction
                            : authRequired
                            ? copy.authSignInAction
                            : copy.retry,
                      ),
                    ),
                    UiButton(
                      onPressed: () => context.go('/'),
                      variant: FButtonVariant.outline,
                      child: Text(copy.authBackToCanvas),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    }

    final metadata = _metadata!;
    final role =
        widget.collaborationRole ??
        (metadata.collaborationRole == null
            ? null
            : CollaborationRole.fromWire(metadata.collaborationRole));
    final editor = widget.editorBuilder?.call(metadata.id, metadata.name, role);
    return KeyedSubtree(
      key: const ValueKey('project-route-editor'),
      child:
          editor ??
          CanvasScreen(
            projectId: metadata.id,
            projectName: metadata.name,
            collaborationRole: role,
            onProjectNameChanged: metadata.collaborationRole == null
                ? (name) => ref
                      .read(homeProjectsProvider.notifier)
                      .renameProject(metadata.id, name)
                : null,
            onCreateProject: _createProject,
            onSelectDocument: _selectProject,
            onCloseDocument: _closeProject,
          ),
    );
  }

  static bool _hasUnsafeProjectId(String value) =>
      value.codeUnits.any((unit) => unit <= 0x20 || unit == 0x7f);
}

class _ProjectMembershipRequiredException implements Exception {
  const _ProjectMembershipRequiredException();
}

class _ProjectAuthRequiredException implements Exception {
  const _ProjectAuthRequiredException();
}

class _ProjectNotFoundException implements Exception {
  const _ProjectNotFoundException();
}

class _ProjectUnavailableException implements Exception {
  const _ProjectUnavailableException();
}
