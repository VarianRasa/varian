import 'package:flutter/foundation.dart';

/// Public Supabase connection settings supplied by the app publisher at build
/// time. Never put a service-role key or a user password in these values.
class SupabaseAppConfig {
  const SupabaseAppConfig._();

  // These values are intentionally public client defaults. Supabase publishable
  // keys are protected by RLS, while service-role keys must never ship here.
  static const _defaultUrl = 'https://jnpxpylzzskaukgwhuzg.supabase.co';
  static const _defaultPublishableKey =
      'sb_publishable_fJBXPqePIUuveNl2POVLCw_7dLztK5G';

  static const url = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: _defaultUrl,
  );
  static const publishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
    defaultValue: String.fromEnvironment(
      'SUPABASE_ANON_KEY',
      defaultValue: _defaultPublishableKey,
    ),
  );
  static const authRedirectUrl = String.fromEnvironment(
    'SUPABASE_AUTH_REDIRECT_URL',
  );
  static const allowRuntimeConfiguration = bool.fromEnvironment(
    'ALLOW_RUNTIME_SUPABASE_CONFIG',
    defaultValue: false,
  );
  static const assetLibraryProviderProxyEnabled = bool.fromEnvironment(
    'ASSET_LIBRARY_PROVIDER_PROXY',
    defaultValue: false,
  );
  static const assetLibraryProviderProxyUrl = String.fromEnvironment(
    'ASSET_LIBRARY_PROVIDER_URL',
  );

  static Uri? get assetLibraryProviderBaseUri {
    final configured = assetLibraryProviderProxyUrl.trim();
    if (configured.isNotEmpty) {
      if (_hasUnsafeUrlCharacters(assetLibraryProviderProxyUrl)) return null;
      final uri = Uri.tryParse(configured);
      if (uri != null &&
          uri.scheme.toLowerCase() == 'https' &&
          uri.host.isNotEmpty &&
          uri.userInfo.isEmpty &&
          uri.port == 443 &&
          uri.query.isEmpty &&
          uri.fragment.isEmpty) {
        final path = uri.path.endsWith('/') ? uri.path : '${uri.path}/';
        return uri.replace(path: path);
      }
      return null;
    }
    if (!assetLibraryProviderProxyEnabled || !isConfigured) return null;
    if (_hasUnsafeUrlCharacters(url)) return null;
    final base = url.trim().replaceFirst(RegExp(r'/+$'), '');
    final uri = Uri.tryParse('$base/functions/v1/asset-library/');
    return uri?.scheme.toLowerCase() == 'https' &&
            uri?.host.isNotEmpty == true &&
            uri?.userInfo.isEmpty == true &&
            uri?.port == 443 &&
            uri?.query.isEmpty == true &&
            uri?.fragment.isEmpty == true
        ? uri
        : null;
  }

  static bool _hasUnsafeUrlCharacters(String value) =>
      value.codeUnits.any((code) => code <= 0x20 || code == 0x7f);

  static bool get isConfigured =>
      url.trim().isNotEmpty && publishableKey.trim().isNotEmpty;

  /// Resolves the hosted `form-submit` Edge Function URI for published Atelier
  /// forms. Accepts HTTPS URLs (or loopback HTTP for local QA) and rejects
  /// URLs with control characters or embedded credentials.
  static Uri? resolveAtelierFormSubmitUri({String supabaseUrl = url}) {
    final trimmed = supabaseUrl.trim();
    if (trimmed.isEmpty || _hasUnsafeUrlCharacters(supabaseUrl)) return null;
    final base = trimmed.replaceFirst(RegExp(r'/+$'), '');
    final uri = Uri.tryParse('$base/functions/v1/form-submit');
    if (uri == null || uri.host.isEmpty || uri.userInfo.isNotEmpty) {
      return null;
    }
    final scheme = uri.scheme.toLowerCase();
    final host = uri.host.toLowerCase();
    final isLoopback =
        host == 'localhost' || host == '127.0.0.1' || host == '::1';
    if (scheme != 'https' && !(scheme == 'http' && isLoopback)) {
      return null;
    }
    if (uri.query.isNotEmpty || uri.fragment.isNotEmpty) return null;
    return uri;
  }

  static String? get atelierFormSubmitEndpoint =>
      resolveAtelierFormSubmitUri()?.toString();

  static String? get oauthRedirectUrl => resolveOAuthRedirectUrl(
    configuredOverride: authRedirectUrl,
    isWeb: kIsWeb,
    baseUri: kIsWeb ? Uri.base : null,
  );

  /// Resolves the canonical redirect URL for OAuth, email confirmation, and
  /// password recovery links.
  ///
  /// On web this guarantees an HTTPS origin (or loopback HTTP for local QA)
  /// with a normalized trailing `/` so GoTrue matches both exact root entries
  /// and `/**` allowlist patterns instead of falling back to `localhost:3000`.
  static String? resolveOAuthRedirectUrl({
    String configuredOverride = authRedirectUrl,
    bool isWeb = kIsWeb,
    Uri? baseUri,
  }) {
    final configured = configuredOverride.trim();
    if (configured.isNotEmpty) {
      if (_hasUnsafeUrlCharacters(configured)) return null;
      return configured;
    }
    if (isWeb) {
      final candidate = baseUri ?? Uri.base;
      final scheme = candidate.scheme.toLowerCase();
      final host = candidate.host.toLowerCase();
      if (host.isEmpty || !candidate.hasAuthority) return null;
      final isLoopback =
          host == 'localhost' || host == '127.0.0.1' || host == '::1';
      if (scheme != 'https' && !(scheme == 'http' && isLoopback)) {
        return null;
      }
      final origin = candidate.origin;
      if (origin == 'null' || origin.isEmpty) return null;
      return origin.endsWith('/') ? origin : '$origin/';
    }
    return 'io.canvascreative://auth/callback';
  }
}
