import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/auth/state/auth_provider.dart';
import 'localization/app_localizations.dart';
import 'supabase_bootstrap.dart';

/// Keeps the local application shell usable while optional runtime services
/// finish initializing. Cloud readiness is visible but never gates local work.
class RuntimeBootstrap extends ConsumerStatefulWidget {
  final Future<void> initialization;
  final Widget child;
  final SupabaseBootstrapController? bootstrap;

  const RuntimeBootstrap({
    required this.initialization,
    required this.child,
    this.bootstrap,
    super.key,
  });

  @override
  ConsumerState<RuntimeBootstrap> createState() => _RuntimeBootstrapState();
}

class _RuntimeBootstrapState extends ConsumerState<RuntimeBootstrap> {
  Future<void>? _boundInitialization;
  VoidCallback? _bootstrapListener;
  bool _initializationFailed = false;

  @override
  void initState() {
    super.initState();
    _bindInitialization();
    _bindBootstrap();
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
  }

  void _bindBootstrap() {
    final bootstrap = widget.bootstrap;
    if (bootstrap == null) return;
    _bootstrapListener = () {
      if (!mounted) return;
      setState(() {});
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
        setState(() => _initializationFailed = false);
        _invalidateRuntimeProviders();
      },
      onError: (Object _, StackTrace __) {
        if (!mounted) return;
        setState(() => _initializationFailed = true);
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
    return Stack(
      alignment: Alignment.topLeft,
      fit: StackFit.expand,
      children: [
        widget.child,
        if (visibleState != null &&
            visibleState.status != SupabaseBootstrapStatus.ready)
          Positioned(
            left: 12,
            right: 12,
            bottom: 12,
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: _BootstrapStatusBanner(
                state: visibleState,
                onRetry: visibleState.canRetry ? _retryBootstrap : null,
              ),
            ),
          ),
      ],
    );
  }
}

class _BootstrapStatusBanner extends StatelessWidget {
  final SupabaseBootstrapState state;
  final VoidCallback? onRetry;

  const _BootstrapStatusBanner({required this.state, this.onRetry});

  @override
  Widget build(BuildContext context) {
    final locale =
        Localizations.maybeLocaleOf(context) ??
        WidgetsBinding.instance.platformDispatcher.locale;
    final copy = CreativeStudioLocalizations(locale);
    final isError =
        state.status == SupabaseBootstrapStatus.unavailable ||
        state.status == SupabaseBootstrapStatus.notConfigured;
    final color = isError
        ? Theme.of(context).colorScheme.error
        : Theme.of(context).colorScheme.primary;
    final label = switch (state.status) {
      SupabaseBootstrapStatus.deferred => copy.bootstrapDeferred,
      SupabaseBootstrapStatus.initializing => copy.bootstrapConnecting,
      SupabaseBootstrapStatus.ready => '',
      SupabaseBootstrapStatus.unavailable => copy.bootstrapUnavailable,
      SupabaseBootstrapStatus.notConfigured => copy.bootstrapNotConfigured,
    };
    if (label.isEmpty) return const SizedBox.shrink();
    return Material(
      color: Theme.of(context).colorScheme.surface,
      elevation: 4,
      borderRadius: BorderRadius.circular(10),
      child: Semantics(
        liveRegion: true,
        label: label,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Icon(
                isError ? Icons.cloud_off_outlined : Icons.cloud_queue_outlined,
                size: 18,
                color: color,
              ),
              const SizedBox(width: 8),
              Expanded(child: Text(label)),
              if (onRetry != null)
                TextButton(onPressed: onRetry, child: Text(copy.retry)),
            ],
          ),
        ),
      ),
    );
  }
}
