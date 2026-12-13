import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/ai/data/agent_cli_host.dart';
import '../features/ai/data/agent_cli_session_executor.dart';
import '../features/ai/data/agent_cli_transport.dart';
import '../features/ai/domain/agent_cli_session.dart';
import '../data/local/local_storage_service.dart';
import '../features/auth/state/auth_provider.dart';
import '../features/canvas/state/autosave_controller.dart';
import '../features/canvas/state/open_document_tabs_provider.dart';
import '../features/collaboration/state/collaboration_session_provider.dart';

import 'responsive.dart';
import 'theme.dart';
import 'widgets/ui_primitives.dart';
import 'localization/app_localizations.dart';
import 'supabase_bootstrap.dart';

/// A safe root-level error surface for failures that occur before the normal
/// app shell can render. Flutter's default error widget includes exception
/// details, which may contain callback credentials or provider URLs.
class BootstrapFatalErrorSurface extends StatelessWidget {
  final FlutterErrorDetails? details;

  const BootstrapFatalErrorSurface({this.details, super.key});

  static String messageFor(
    FlutterErrorDetails details, {
    String languageCode = 'en',
  }) => languageCode.toLowerCase().startsWith('id')
      ? 'Muat ulang aplikasi untuk mencoba lagi. Pekerjaan lokal Anda tetap tersimpan.'
      : 'Reload the app to try again. Your local work is preserved.';

  @override
  Widget build(BuildContext context) {
    final copy = CreativeStudioLocalizations.of(context);
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surface,
      child: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Semantics(
                scopesRoute: true,
                explicitChildNodes: true,
                namesRoute: true,
                label: copy.fatalBootstrapTitle,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      LucideIcons.circleAlert,
                      size: 40,
                      color: theme.colorScheme.error,
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    Text(
                      copy.fatalBootstrapTitle,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleLarge,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      copy.fatalBootstrapDescription,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Keeps the local application shell usable while optional runtime services
/// finish initializing. Cloud readiness is visible but never gates local work.
class RuntimeBootstrap extends ConsumerStatefulWidget {
  final Future<void> initialization;
  final Widget child;
  final SupabaseBootstrapController? bootstrap;
  final ValueListenable<RouteInformation>? routeInformation;

  const RuntimeBootstrap({
    required this.initialization,
    required this.child,
    this.bootstrap,
    this.routeInformation,
    super.key,
  });

  @override
  ConsumerState<RuntimeBootstrap> createState() => _RuntimeBootstrapState();
}

class _RuntimeBootstrapState extends ConsumerState<RuntimeBootstrap> {
  Future<void>? _boundInitialization;
  ValueListenable<RouteInformation>? _boundRouteInformation;
  VoidCallback? _routeInformationListener;
  VoidCallback? _bootstrapListener;
  bool _initializationFailed = false;
  bool _bootstrapBannerDismissed = false;
  AgentCliHost? _agentCliHost;

  @override
  void initState() {
    super.initState();
    _bindInitialization();
    _bindBootstrap();
    _bindRouteInformation();
    _startAgentCliHost();
  }

  void _startAgentCliHost() {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.windows) return;
    AgentCliSessionExecutor? executor;
    final host = AgentCliHost(
      onUserPrompt: (session, frame) => executor!.handlePrompt(session, frame),
      onCancelTurn: (session, _) => executor!.cancelTurn(session),
      onSessionEnded: (session, reason) =>
          executor!.endSession(session, reason),
      onError: (error, stackTrace) {
        debugPrint('[Agent CLI] Host error: $error');
      },
    );
    executor = AgentCliSessionExecutor(ref, host, _resolveAgentCliReadyContext);
    _agentCliHost = host;
    unawaited(
      host.start(
        transport: MethodChannelAgentCliTransport(),
        resolveReadyContext: _resolveAgentCliReadyContext,
      ),
    );
  }

  Future<AgentCliReadyContext?> _resolveAgentCliReadyContext() async {
    if (!mounted) return null;
    final user = ref.read(authUserProvider).asData?.value;
    if (user == null || user.isAnonymous) return null;

    final autosave = ref.read(autosaveControllerProvider);
    final projectId = autosave.activeProjectId;
    if (projectId == null) return null;
    final activeTab = ref.read(activeDocumentTabProvider);
    if (!agentCliCanvasMatchesActiveTab(
      projectId: projectId,
      activeTabIsCanvas: activeTab?.isCanvas,
      activeTabDocumentId: activeTab?.documentId,
    )) {
      return null;
    }

    final document = autosave.currentDocument();
    if (document.projectId != projectId) return null;

    final projects = await ref.read(localStorageServiceProvider).getProjects();
    final userAfterRead = ref.read(authUserProvider).asData?.value;
    if (!mounted ||
        userAfterRead?.id != user.id ||
        userAfterRead?.isAnonymous != false) {
      return null;
    }
    LocalProjectMetadata? metadata;
    for (final project in projects) {
      if (project.id == projectId) {
        metadata = project;
        break;
      }
    }
    if (metadata == null ||
        metadata.status != ProjectStatus.active ||
        metadata.cloudDeletionDetached ||
        (metadata.cloudAdoptionPendingAccountId != null &&
            metadata.cloudAdoptionPendingAccountId != user.id)) {
      return null;
    }

    if (metadata.isCollaborationRoom) {
      if (metadata.collaborationAccountId != user.id ||
          !ref.exists(collaborationSessionProvider(projectId)) ||
          !ref
              .read(collaborationSessionProvider(projectId).notifier)
              .canEditCanvas) {
        return null;
      }
    } else if (metadata.cloudOwnerId != null &&
        metadata.cloudOwnerId != user.id) {
      return null;
    }

    final confirmedUser = ref.read(authUserProvider).asData?.value;
    final confirmedTab = ref.read(activeDocumentTabProvider);
    if (confirmedUser?.id != user.id ||
        confirmedUser?.isAnonymous != false ||
        autosave.activeProjectId != projectId ||
        confirmedTab?.identity != activeTab?.identity) {
      return null;
    }
    return AgentCliReadyContext(
      userId: user.id,
      projectId: projectId,
      documentId: document.projectId,
      requiresCollaborationEditPermission: metadata.isCollaborationRoom,
    );
  }

  @override
  void didUpdateWidget(covariant RuntimeBootstrap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.initialization, widget.initialization)) {
      _bindInitialization();
    }
    if (!identical(oldWidget.bootstrap, widget.bootstrap)) {
      _unbindBootstrap(oldWidget.bootstrap);
      _bindBootstrap();
    }
    if (!identical(oldWidget.routeInformation, widget.routeInformation)) {
      _unbindRouteInformation();
      _bindRouteInformation();
    }
  }

  void _bindRouteInformation() {
    final routeInformation = widget.routeInformation;
    if (routeInformation == null) return;
    _boundRouteInformation = routeInformation;
    _routeInformationListener = () {
      if (mounted) setState(() {});
    };
    routeInformation.addListener(_routeInformationListener!);
  }

  void _unbindRouteInformation() {
    final routeInformation = _boundRouteInformation;
    final listener = _routeInformationListener;
    if (routeInformation != null && listener != null) {
      routeInformation.removeListener(listener);
    }
    _boundRouteInformation = null;
    _routeInformationListener = null;
  }

  void _bindBootstrap() {
    final bootstrap = widget.bootstrap;
    if (bootstrap == null) return;
    _bootstrapListener = () {
      if (!mounted) return;
      setState(() => _bootstrapBannerDismissed = false);
      _invalidateRuntimeProviders();
    };
    bootstrap.addListener(_bootstrapListener!);
  }

  void _unbindBootstrap(SupabaseBootstrapController? bootstrap) {
    final listener = _bootstrapListener;
    if (bootstrap != null && listener != null) {
      bootstrap.removeListener(listener);
    }
    _bootstrapListener = null;
  }

  void _bindInitialization() {
    final initialization = widget.initialization;
    if (identical(_boundInitialization, initialization)) return;
    _boundInitialization = initialization;
    initialization.then(
      (_) {
        if (!mounted) return;
        setState(() {
          _initializationFailed = false;
          _bootstrapBannerDismissed = false;
        });
        _invalidateRuntimeProviders();
      },
      onError: (Object _, StackTrace _) {
        if (!mounted) return;
        setState(() {
          _initializationFailed = true;
          _bootstrapBannerDismissed = false;
        });
        _invalidateRuntimeProviders();
      },
    );
  }

  void _invalidateRuntimeProviders() {
    invalidateAuthProviders(ref);
  }

  Future<void> _retryBootstrap() async {
    final bootstrap = widget.bootstrap;
    if (bootstrap == null) return;
    await bootstrap.retry();
  }

  @override
  void dispose() {
    _unbindBootstrap(widget.bootstrap);
    _unbindRouteInformation();
    unawaited(_agentCliHost?.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bootstrap = widget.bootstrap;
    final state = bootstrap?.state;
    final bootstrapStillStarting =
        state?.status == SupabaseBootstrapStatus.deferred ||
        state?.status == SupabaseBootstrapStatus.initializing;
    final visibleState =
        _initializationFailed && (state == null || bootstrapStillStarting)
        ? const SupabaseBootstrapState(
            status: SupabaseBootstrapStatus.unavailable,
            diagnostic: 'Cloud services are unavailable right now.',
          )
        : state;
    final routePath = widget.routeInformation?.value.uri.path;
    final isCanvasRoute =
        routePath == '/' ||
        routePath == '/plus' ||
        routePath?.startsWith('/project/') == true;
    final useCanvasSurfacePlacement = isCanvasRoute;
    // Public guides work offline and do not use a cloud session.
    final isGuide =
        routePath == '/docs' || routePath?.startsWith('/docs/') == true;
    final notice =
        isGuide ||
            visibleState == null ||
            visibleState.status == SupabaseBootstrapStatus.ready ||
            visibleState.status == SupabaseBootstrapStatus.deferred ||
            _bootstrapBannerDismissed
        ? null
        : RuntimeBootstrapNotice(
            state: visibleState,
            onRetry: visibleState.canRetry
                ? () => unawaited(_retryBootstrap())
                : null,
            onDismiss: () => setState(() => _bootstrapBannerDismissed = true),
          );
    return Stack(
      alignment: Alignment.topLeft,
      fit: StackFit.expand,
      children: [
        RuntimeBootstrapNoticeScope(
          notice: useCanvasSurfacePlacement ? notice : null,
          child: widget.child,
        ),
        if (notice != null && !useCanvasSurfacePlacement)
          Positioned(
            left: AppSpacing.md,
            right: AppSpacing.md,
            bottom: AppSpacing.md + MediaQuery.paddingOf(context).bottom,
            child: Align(
              alignment: Alignment.bottomCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: AppOverlaySize.statusNoticeMaxWidth,
                ),
                child: _BootstrapStatusBanner(
                  state: notice.state,
                  onRetry: notice.onRetry,
                  onDismiss: notice.onDismiss,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

@immutable
class RuntimeBootstrapNotice {
  final SupabaseBootstrapState state;
  final VoidCallback? onRetry;
  final VoidCallback onDismiss;

  const RuntimeBootstrapNotice({
    required this.state,
    required this.onDismiss,
    this.onRetry,
  });
}

class RuntimeBootstrapNoticeScope extends InheritedWidget {
  final RuntimeBootstrapNotice? notice;

  const RuntimeBootstrapNoticeScope({
    required this.notice,
    required super.child,
    super.key,
  });

  static RuntimeBootstrapNotice? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<RuntimeBootstrapNoticeScope>()
      ?.notice;

  @override
  bool updateShouldNotify(RuntimeBootstrapNoticeScope oldWidget) =>
      notice != oldWidget.notice;
}

/// Positions the global cloud notice inside the canvas viewport, clear of
/// whichever editor panel rails are currently visible.
class RuntimeBootstrapNoticeOverlay extends StatelessWidget {
  final double leftInset;
  final double rightInset;
  final double topInset;

  const RuntimeBootstrapNoticeOverlay({
    required this.leftInset,
    required this.rightInset,
    required this.topInset,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final notice = RuntimeBootstrapNoticeScope.maybeOf(context);
    if (notice == null) return const SizedBox.shrink();

    return Positioned(
      left: leftInset,
      right: rightInset,
      top: topInset,
      child: Align(
        alignment: Alignment.topCenter,
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: AppOverlaySize.statusNoticeMaxWidth,
          ),
          child: _BootstrapStatusBanner(
            state: notice.state,
            onRetry: notice.onRetry,
            onDismiss: notice.onDismiss,
          ),
        ),
      ),
    );
  }
}

class _BootstrapStatusBanner extends StatelessWidget {
  final SupabaseBootstrapState state;
  final VoidCallback? onRetry;
  final VoidCallback onDismiss;

  const _BootstrapStatusBanner({
    required this.state,
    required this.onDismiss,
    this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final copy = CreativeStudioLocalizations.of(context);
    final tokens = context.appTokens;
    final isError =
        state.status == SupabaseBootstrapStatus.unavailable ||
        state.status == SupabaseBootstrapStatus.notConfigured;
    final color = isError ? tokens.danger : tokens.accent;
    final label = switch (state.status) {
      SupabaseBootstrapStatus.deferred => copy.bootstrapDeferred,
      SupabaseBootstrapStatus.initializing => copy.bootstrapConnecting,
      SupabaseBootstrapStatus.ready => '',
      SupabaseBootstrapStatus.unavailable => copy.bootstrapUnavailable,
      SupabaseBootstrapStatus.notConfigured => copy.bootstrapNotConfigured,
    };
    final compactLabel = switch (state.status) {
      SupabaseBootstrapStatus.deferred => copy.bootstrapDeferred,
      SupabaseBootstrapStatus.initializing => copy.bootstrapConnectingShort,
      SupabaseBootstrapStatus.ready => '',
      SupabaseBootstrapStatus.unavailable => copy.bootstrapUnavailableShort,
      SupabaseBootstrapStatus.notConfigured => copy.bootstrapNotConfiguredShort,
    };
    if (label.isEmpty) return const SizedBox.shrink();
    final actions = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (onRetry != null)
          UiButton(
            onPressed: onRetry,
            variant: UiButtonVariant.ghost,
            size: UiButtonSize.xs,
            child: Text(copy.retry),
          ),
        UiButton(
          key: const ValueKey('dismiss-bootstrap-status'),
          onPressed: onDismiss,
          variant: UiButtonVariant.ghost,
          size: UiButtonSize.xs,
          semanticsLabel: copy.dismiss,
          iconOnly: true,
          child: const Icon(LucideIcons.x),
        ),
      ],
    );
    return UiSurface(
      color: Color.alphaBlend(color.withValues(alpha: 0.08), tokens.panel),
      borderColor: color.withValues(alpha: 0.42),
      borderRadius: BorderRadius.circular(tokens.panelRadius),
      borderWidth: AppBorder.thin,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isCompact = constraints.maxWidth < AppBreakpoints.compact;
          final isLargeText = MediaQuery.textScalerOf(context).scale(1) > 1.3;
          final useCompactLabel = isCompact && isLargeText;
          Widget visibleLabel = ExcludeSemantics(
            child: Text(
              useCompactLabel ? compactLabel : label,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium!.copyWith(color: tokens.text),
            ),
          );
          if (useCompactLabel && Overlay.maybeOf(context) != null) {
            visibleLabel = Tooltip(message: label, child: visibleLabel);
          }
          final message = Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ExcludeSemantics(
                child: Icon(
                  isError ? LucideIcons.cloud : LucideIcons.cloud,
                  size: 18,
                  color: color,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Semantics(
                  key: const ValueKey('runtime-bootstrap-status'),
                  container: true,
                  liveRegion: true,
                  label: label,
                  child: visibleLabel,
                ),
              ),
            ],
          );

          return isCompact
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    message,
                    const SizedBox(height: AppSpacing.xs),
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: actions,
                    ),
                  ],
                )
              : Row(
                  children: [
                    Expanded(child: message),
                    actions,
                  ],
                );
        },
      ),
    );
  }
}
