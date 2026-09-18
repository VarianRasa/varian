import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../app/supabase_bootstrap.dart';
import '../../../data/remote/supabase_app_config.dart';
import '../../../data/remote/supabase_service.dart';
import 'auth_recovery.dart';

final authUserProvider = StreamProvider<User?>((ref) {
  final client = ref.watch(supabaseClientProvider);
  if (client == null) return Stream<User?>.value(null);
  return (() async* {
    yield client.auth.currentSession?.user ?? client.auth.currentUser;
    yield* client.auth.onAuthStateChange
        .map((change) => change.session?.user)
        .handleError((_) {});
  })();
});

final authServiceProvider = Provider<AuthService>((ref) {
  return AuthService.lazy(
    () => ref.read(supabaseClientProvider),
    bootstrap: defaultSupabaseBootstrap,
  );
});

final authCallbackCoordinatorProvider =
    StateNotifierProvider<AuthCallbackCoordinator, AuthCallbackSnapshot>((ref) {
      final coordinator = AuthCallbackCoordinator(
        () => ref.read(supabaseClientProvider),
        ensureReady: () => defaultSupabaseBootstrap.ensureReady(explicit: true),
      );
      unawaited(coordinator.start());
      return coordinator;
    });

class AuthService {
  final SupabaseClient? _client;
  final SupabaseClient? Function()? _clientProvider;
  final SupabaseBootstrapController? _bootstrap;

  const AuthService(this._client, {this._bootstrap}) : _clientProvider = null;

  const AuthService.lazy(this._clientProvider, {this._bootstrap})
    : _client = null;

  SupabaseClient? get _currentClient => _clientProvider?.call() ?? _client;

  User? get currentUser => _currentClient?.auth.currentUser;

  bool get isConfigured => _currentClient != null;

  bool get canAttempt =>
      isConfigured ||
      _bootstrap?.state.status == SupabaseBootstrapStatus.deferred ||
      _bootstrap?.state.status == SupabaseBootstrapStatus.initializing;

  Future<void> signIn({required String email, required String password}) async {
    final client = await _requireClient();
    await client.auth.signInWithPassword(
      email: email.trim(),
      password: password,
    );
  }

  Future<bool> signUp({required String email, required String password}) async {
    final client = await _requireClient();
    final response = await client.auth.signUp(
      email: email.trim(),
      password: password,
    );
    return response.session != null;
  }

  Future<void> sendPasswordReset(String email) async {
    final client = await _requireClient();
    await client.auth.resetPasswordForEmail(
      email.trim(),
      redirectTo: SupabaseAppConfig.oauthRedirectUrl,
    );
  }

  Future<void> updatePassword(String password) async {
    final client = await _requireClient();
    await client.auth.updateUser(UserAttributes(password: password));
  }

  Future<bool> signInWithGoogle() async {
    final client = await _requireClient();
    return client.auth.signInWithOAuth(
      OAuthProvider.google,
      redirectTo: SupabaseAppConfig.oauthRedirectUrl,
      authScreenLaunchMode: kIsWeb
          ? LaunchMode.platformDefault
          : LaunchMode.externalApplication,
    );
  }

  static String friendlyError(Object error) {
    final message = error is AuthException
        ? error.message.toLowerCase()
        : error.toString().toLowerCase();
    if (message.contains('invalid login credentials') ||
        message.contains('invalid credentials')) {
      return 'Incorrect email or password.';
    }
    if (message.contains('email not confirmed')) {
      return 'Confirm your email address before signing in.';
    }
    if (message.contains('user already registered') ||
        message.contains('already been registered')) {
      return 'That email is already registered. Sign in instead.';
    }
    if (message.contains('password should be at least') ||
        message.contains('password')) {
      return 'The password does not meet the requirements.';
    }
    if (message.contains('rate limit') || message.contains('too many')) {
      return 'Too many attempts. Try again in a moment.';
    }
    if (message.contains('network') || message.contains('connection')) {
      return 'Connection problem. Check your internet and try again.';
    }
    if (message.contains('expired') || message.contains('invalid link')) {
      return 'This link is expired or invalid. Request a new one.';
    }
    return 'Authentication failed. Check your details and try again.';
  }

  Future<void> signOut() async {
    final client = _currentClient;
    if (client == null) return;
    await client.auth.signOut();
  }

  Future<SupabaseClient> _requireClient() async {
    var client = _currentClient;
    if (client == null && _bootstrap != null) {
      await _bootstrap.ensureReady(explicit: true);
      client = _currentClient;
    }
    if (client == null) {
      throw const AuthException('Authentication is unavailable right now.');
    }
    return client;
  }
}

/// Keep provider invalidation deterministic after a deferred bootstrap.
void invalidateAuthProviders(WidgetRef ref) {
  ref.invalidate(supabaseClientProvider);
  ref.invalidate(authUserProvider);
}
