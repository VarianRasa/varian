import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/remote/supabase_app_config.dart';

/// Safe lifecycle states for optional cloud startup.
enum SupabaseBootstrapStatus {
  deferred,
  initializing,
  ready,
  unavailable,
  notConfigured,
}

class SupabaseBootstrapState {
  final SupabaseBootstrapStatus status;
  final String? diagnostic;

  const SupabaseBootstrapState({
    this.status = SupabaseBootstrapStatus.deferred,
    this.diagnostic,
  });

  bool get isReady => status == SupabaseBootstrapStatus.ready;

  bool get canRetry =>
      status == SupabaseBootstrapStatus.unavailable ||
      status == SupabaseBootstrapStatus.notConfigured;

  bool get canAttempt =>
      status == SupabaseBootstrapStatus.deferred ||
      status == SupabaseBootstrapStatus.initializing ||
      status == SupabaseBootstrapStatus.ready;
}

/// Initializes Supabase once, after the local first frame or when cloud/auth
/// work explicitly requests it. Failures remain visible but never block local
/// project actions.
class SupabaseBootstrapController extends ChangeNotifier {
  SupabaseBootstrapState _state = const SupabaseBootstrapState();
  Future<void>? _initialization;
  bool _deferredPending = false;
  bool _deferredCancelled = false;
  bool _disposed = false;

  SupabaseBootstrapState get state => _state;

  Future<void> get ready => _initialization ?? Future<void>.value();

  Future<void> beginAfterFirstFrame({
    Duration quietPeriod = const Duration(seconds: 1),
  }) {
    final existing = _initialization;
    if (existing != null) return existing;
    _deferredPending = true;
    _deferredCancelled = false;
    final future = _initializeAfterFirstFrame(quietPeriod);
    _initialization = future;
    return future;
  }

  Future<void> _initializeAfterFirstFrame(Duration quietPeriod) async {
    try {
      await WidgetsBinding.instance.endOfFrame;
      if (quietPeriod > Duration.zero) {
        await Future<void>.delayed(quietPeriod);
      }
      if (_deferredCancelled) return;
      await _initialize();
    } finally {
      _deferredPending = false;
    }
  }

  Future<void> ensureReady({bool explicit = false}) {
    final existing = _initialization;
    if (_state.status == SupabaseBootstrapStatus.initializing &&
        existing != null) {
      return existing;
    }
    final canRestart =
        _state.status == SupabaseBootstrapStatus.unavailable ||
        _state.status == SupabaseBootstrapStatus.notConfigured;
    if (explicit && (_deferredPending || canRestart)) {
      _deferredCancelled = true;
      _deferredPending = false;
      _initialization = null;
      final future = _initialize();
      _initialization = future;
      return future;
    }
    if (existing != null) return existing;
    final future = _initialize();
    _initialization = future;
    return future;
  }

  Future<void> retry() async {
    if (_state.status == SupabaseBootstrapStatus.initializing) {
      return ensureReady();
    }
    _initialization = null;
    _deferredPending = false;
    _deferredCancelled = false;
    _setState(const SupabaseBootstrapState());
    await ensureReady(explicit: true);
  }

  /// Lets a backend settings action publish the result of an explicit config
  /// initialization without starting a second concurrent initialization.
  void markReady() {
    _deferredCancelled = true;
    _deferredPending = false;
    _initialization ??= Future<void>.value();
    _setState(
      const SupabaseBootstrapState(status: SupabaseBootstrapStatus.ready),
    );
  }

  void markUnavailable({String? diagnostic}) {
    _setState(
      SupabaseBootstrapState(
        status: SupabaseBootstrapStatus.unavailable,
        diagnostic: diagnostic,
      ),
    );
  }

  Future<void> _initialize() async {
    _setState(
      const SupabaseBootstrapState(
        status: SupabaseBootstrapStatus.initializing,
      ),
    );
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedUrl = prefs.getString('cfg_supabase_url') ?? '';
      final savedKey = prefs.getString('cfg_supabase_anon_key') ?? '';
      const useSavedSupabaseConfig =
          kDebugMode || SupabaseAppConfig.allowRuntimeConfiguration;
      final url = SupabaseAppConfig.url.trim().isNotEmpty
          ? SupabaseAppConfig.url.trim()
          : useSavedSupabaseConfig
          ? savedUrl.trim()
          : '';
      final publishableKey = SupabaseAppConfig.publishableKey.trim().isNotEmpty
          ? SupabaseAppConfig.publishableKey.trim()
          : useSavedSupabaseConfig
          ? savedKey.trim()
          : '';

      if (url.isEmpty || publishableKey.isEmpty) {
        _setState(
          const SupabaseBootstrapState(
            status: SupabaseBootstrapStatus.notConfigured,
            diagnostic:
                'Cloud authentication is not configured for this build.',
          ),
        );
        return;
      }

      await Supabase.initialize(
        url: url,
        publishableKey: publishableKey,
        authOptions: const FlutterAuthClientOptions(
          authFlowType: AuthFlowType.pkce,
          detectSessionInUri: false,
        ),
      );
      _setState(
        const SupabaseBootstrapState(status: SupabaseBootstrapStatus.ready),
      );
    } catch (_) {
      // Deliberately omit the provider exception and all URL/config values.
      _setState(
        const SupabaseBootstrapState(
          status: SupabaseBootstrapStatus.unavailable,
          diagnostic: 'Cloud services are unavailable right now.',
        ),
      );
    }
  }

  void _setState(SupabaseBootstrapState next) {
    if (_disposed ||
        (_state.status == next.status &&
            _state.diagnostic == next.diagnostic)) {
      return;
    }
    _state = next;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

final defaultSupabaseBootstrap = SupabaseBootstrapController();
