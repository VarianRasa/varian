import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/remote/supabase_service.dart';
import '../features/auth/state/auth_provider.dart';

/// Keeps the local application shell usable while optional runtime services
/// finish initializing.
class RuntimeBootstrap extends ConsumerStatefulWidget {
  final Future<void> initialization;
  final Widget child;

  const RuntimeBootstrap({
    required this.initialization,
    required this.child,
    super.key,
  });

  @override
  ConsumerState<RuntimeBootstrap> createState() => _RuntimeBootstrapState();
}

class _RuntimeBootstrapState extends ConsumerState<RuntimeBootstrap> {
  Future<void>? _boundInitialization;

  @override
  void initState() {
    super.initState();
    _bindInitialization();
  }

  @override
  void didUpdateWidget(covariant RuntimeBootstrap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.initialization, widget.initialization)) {
      _bindInitialization();
    }
  }

  void _bindInitialization() {
    final initialization = widget.initialization;
    if (identical(_boundInitialization, initialization)) return;
    _boundInitialization = initialization;
    initialization.then(
      (_) {
        if (!mounted) return;
        ref.invalidate(supabaseClientProvider);
        ref.invalidate(authUserProvider);
      },
      onError: (Object error, StackTrace stackTrace) {
        debugPrint('[Bootstrap] Runtime initialization failed.');
        if (!mounted) return;
        ref.invalidate(supabaseClientProvider);
        ref.invalidate(authUserProvider);
      },
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
